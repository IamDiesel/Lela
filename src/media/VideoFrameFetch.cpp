// ==============================================================================
// VideoFrameFetch - Implementierung (siehe VideoFrameFetch.h)
// ==============================================================================
#include "VideoFrameFetch.h"

#include <Arduino.h>
#include <WiFi.h>
#include <lwip/sockets.h>   // select()

#include "JpegEndFinder.h"

namespace {

// Verbindungsaufbau im eigenen Netz: laenger wartet nur, wer nicht erreichbar ist.
const int32_t CONNECT_TIMEOUT_MS = 4000;

// Obergrenze je Warten auf Daten - nur eine Notbremse, select() kehrt mit dem
// ersten Byte zurueck (siehe waitForData in VideoLogic.cpp).
const uint32_t IDLE_WAIT_MS = 20;

// So viele Bytes duerfen vor dem Bild stehen (HTTP-Antwort und Kopfzeilen des
// ersten Multipart-Teils, real rund 200). Mehr heisst: da kommt kein Bild.
const size_t MAX_HEAD_BYTES = 2048;

// "HTTP/1.x NNN" - so viel muss da sein, um den Statuscode zu lesen.
const size_t STATUS_LINE_BYTES = 12;

const size_t NOT_FOUND = (size_t)-1;

// Wartet, bis am Socket Daten anliegen (hoechstens maxMs).
void waitReadable(int fd, uint32_t maxMs) {
    if (fd < 0) { vTaskDelay(1); return; }

    fd_set readable;
    FD_ZERO(&readable);
    FD_SET(fd, &readable);

    struct timeval tv;
    tv.tv_sec  = 0;
    tv.tv_usec = (suseconds_t)(maxMs * 1000);
    select(fd + 1, &readable, NULL, NULL, &tv);
}

// Statuscode aus "HTTP/1.x NNN ..."; 0, wenn data nicht so beginnt.
int parseHttpStatus(const uint8_t* data, size_t len) {
    if (len < STATUS_LINE_BYTES || memcmp(data, "HTTP/1.", 7) != 0 || data[8] != ' ') return 0;
    int code = 0;
    for (size_t i = 9; i < 12; i++) {
        if (data[i] < '0' || data[i] > '9') return 0;
        code = code * 10 + (data[i] - '0');
    }
    return code;
}

// Anfang des Bildes: FF D8 FF. In den Kopfzeilen davor (reiner Text) kommt
// die Folge nicht vor.
size_t findJpegStart(const uint8_t* data, size_t len) {
    for (size_t i = 0; i + 2 < len; i++) {
        if (data[i] == 0xFF && data[i + 1] == 0xD8 && data[i + 2] == 0xFF) return i;
    }
    return NOT_FOUND;
}

inline bool timeIsUp(uint32_t deadlineMs) {
    return (int32_t)(millis() - deadlineMs) > 0;
}

} // namespace

VideoFetchStatus VideoFrameFetch_Get(const HttpUrlParts& target, const char* uuid,
                                     uint8_t* dst, size_t capacity, uint32_t timeoutMs,
                                     const volatile bool* running, VideoFetchResult* result,
                                     const char* authUser, const char* authPass) {
    *result = VideoFetchResult();

    const uint32_t startUs  = micros();
    const uint32_t deadline = millis() + timeoutMs;

    WiFiClient client;
    if (!client.connect(target.host, target.port, CONNECT_TIMEOUT_MS)) {
        return VideoFetchStatus::ConnectFailed;
    }
    client.setNoDelay(true);

    // HTTP/1.0 mit "Connection: close": die Antwort kommt ohne Chunked-
    // Kodierung, die Bilddaten stehen also unverpackt im Strom.
    char request[640];
    int requestLen = snprintf(request, sizeof(request),
                              "GET %s HTTP/1.0\r\n"
                              "Host: %s:%u\r\n",
                              target.path, target.host, (unsigned)target.port);
    if (requestLen > 0 && (size_t)requestLen < sizeof(request) && uuid && uuid[0]) {
        const int n = snprintf(request + requestLen, sizeof(request) - (size_t)requestLen,
                               "uuid: %s\r\nversionApp: 2.48\r\n", uuid);
        requestLen = (n > 0) ? (requestLen + n) : (int)sizeof(request);
    }
    const char* effUser = (authUser && authUser[0]) ? authUser : target.user;
    const char* effPass = (authUser && authUser[0]) ? (authPass ? authPass : "") : target.pass;
    if (requestLen > 0 && (size_t)requestLen < sizeof(request) && effUser && effUser[0]) {
        char b64[180];
        if (HttpUrl_BuildBasicAuth(effUser, effPass, b64, sizeof(b64))) {
            const int n = snprintf(request + requestLen, sizeof(request) - (size_t)requestLen,
                                   "Authorization: %s\r\n", b64);
            requestLen = (n > 0) ? (requestLen + n) : (int)sizeof(request);
        }
    }
    if (requestLen > 0 && (size_t)requestLen < sizeof(request)) {
        const int n = snprintf(request + requestLen, sizeof(request) - (size_t)requestLen,
                               "Connection: close\r\n\r\n");
        requestLen = (n > 0) ? (requestLen + n) : (int)sizeof(request);
    }
    if (requestLen <= 0 || (size_t)requestLen >= sizeof(request) ||
        client.write((const uint8_t*)request, (size_t)requestLen) != (size_t)requestLen) {
        client.stop();
        return VideoFetchStatus::ConnectFailed;
    }

    JpegEndFinder finder;
    JpegEndFinder_Reset(&finder);

    size_t   filled       = 0;       // gueltige Bytes in dst
    bool     started      = false;   // dst[0] ist das erste Byte des Bildes
    uint32_t firstByteUs  = 0;
    VideoFetchStatus status = VideoFetchStatus::Timeout;

    for (;;) {
        if (running && !*running)  { status = VideoFetchStatus::Aborted; break; }
        if (timeIsUp(deadline))    { status = VideoFetchStatus::Timeout; break; }
        if (filled >= capacity) {
            status = started ? VideoFetchStatus::TooLarge : VideoFetchStatus::BadResponse;
            break;
        }

        const int avail = client.available();
        if (avail <= 0) {
            if (!client.connected()) { status = VideoFetchStatus::Closed; break; }
            waitReadable(client.fd(), IDLE_WAIT_MS);
            continue;
        }

        size_t want = capacity - filled;
        if ((size_t)avail < want) want = (size_t)avail;
        const int got = client.read(dst + filled, want);
        if (got <= 0) continue;
        filled                += (size_t)got;
        result->receivedBytes += (size_t)got;

        if (!started) {
            // Statuscode pruefen, sobald er vollstaendig da ist.
            if (result->httpStatus == 0 && filled >= STATUS_LINE_BYTES) {
                result->httpStatus = parseHttpStatus(dst, filled);
                if (result->httpStatus != 200) { status = VideoFetchStatus::BadResponse; break; }
            }

            const size_t at = findJpegStart(dst, filled);
            if (at == NOT_FOUND) {
                if (filled > MAX_HEAD_BYTES) { status = VideoFetchStatus::BadResponse; break; }
                continue;
            }
            // Kopfzeilen verwerfen: das Bild beginnt am Anfang des Puffers.
            memmove(dst, dst + at, filled - at);
            filled      -= at;
            started      = true;
            firstByteUs  = micros();
            result->waitUs = firstByteUs - startUs;
        }

        const size_t end = JpegEndFinder_Scan(&finder, dst, filled);
        if (end == JPEG_END_INVALID) { status = VideoFetchStatus::BadJpeg; break; }
        if (end > 0) {
            result->jpegBytes = end;
            result->recvUs    = micros() - firstByteUs;
            status = VideoFetchStatus::Ok;
            break;
        }
    }

    // Trennen, ohne auf den Rest zu warten - siehe Kopf von VideoFrameFetch.h.
    client.stop();
    return status;
}

const char* VideoFrameFetch_StatusText(VideoFetchStatus status) {
    switch (status) {
    case VideoFetchStatus::Ok:            return "ok";
    case VideoFetchStatus::Aborted:       return "abgebrochen";
    case VideoFetchStatus::ConnectFailed: return "keine Verbindung";
    case VideoFetchStatus::BadResponse:   return "keine Bildantwort";
    case VideoFetchStatus::BadJpeg:       return "Bilddaten unstimmig";
    case VideoFetchStatus::TooLarge:      return "Bild zu gross";
    case VideoFetchStatus::Timeout:       return "Zeit abgelaufen";
    case VideoFetchStatus::Closed:        return "Kamera hat getrennt";
    }
    return "?";
}
