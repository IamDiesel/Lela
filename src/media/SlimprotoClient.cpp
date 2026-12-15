#include "SlimprotoClient.h"
#include "AudioStreamLogic.h"
#include "AacStreamDecoder.h"
#include "AudioSourceTypes.h"
#include "SharedData.h"
#include <WiFi.h>
#include <WiFiUdp.h>
#include <Preferences.h>
#include "esp_heap_caps.h"

namespace {

static constexpr uint16_t SLIM_PORT = 3483;
static constexpr const char* NVS_NS      = "catmat";
static constexpr const char* NVS_EN      = "spkEn";
static constexpr const char* NVS_NAME    = "spkName";
static constexpr const char* NVS_HOST    = "spkHost";

static volatile bool s_enabled        = false;
static volatile bool s_stopPlayReq    = false;
static volatile bool s_reconnectReq   = false;
static volatile bool s_nameDirty      = false;
static volatile SlimState s_state     = SlimState::Off;
static String s_playerName            = "Lela Tab5";
static String s_serverIp              = "";
static String s_connectedIp           = "";
static portMUX_TYPE s_cfgMux          = portMUX_INITIALIZER_UNLOCKED;

static TaskHandle_t s_task            = nullptr;

enum WavParseState : uint8_t {
    WAV_PROBE = 0,
    WAV_RIFF_HDR,
    WAV_CHUNK_HDR,
    WAV_FMT_BODY,
    WAV_SKIP_BODY,
    WAV_DATA,
};

// Streaming-Zustand im Task
static WiFiClient    s_ctrl;
static WiFiClient    s_http;
static bool          s_streamOpen     = false;
static bool          s_httpEof        = false;
static uint32_t      s_eofWaitMs      = 0;
static bool          s_paused         = false;
static bool          s_wasPreempted   = false;
static bool          s_musicStarted   = false;
static char          s_fmt            = 'p';   // 'p'=PCM, 'a'=AAC
static uint32_t      s_sampleRate     = 44100;
static uint8_t       s_channels       = 2;
static uint8_t       s_sampleBytes    = 2;     // 1=8bit, 2=16bit, 3=24bit, 4=32bit
static bool          s_bigEndian      = false;
static WavParseState s_wavState       = WAV_PROBE;
static uint8_t       s_wavBuf[40];
static size_t        s_wavLen         = 0;
static size_t        s_wavNeed        = 4;
static uint32_t      s_chunkRem       = 0;
static uint32_t      s_chunkPad       = 0;
static uint8_t       s_pcmCarry[12];
static size_t        s_pcmCarryLen    = 0;
static uint64_t      s_bytesRx        = 0;
static uint32_t      s_playStartMs    = 0;
static uint32_t      s_serverTs       = 0;
static bool          s_sentStms       = false;

static AacStreamDecoder s_aac;
static bool       s_aacOpen           = false;

static uint16_t rdBe16(const uint8_t* p) {
    return ((uint16_t)p[0] << 8) | p[1];
}
static uint32_t rdBe32(const uint8_t* p) {
    return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | p[3];
}
static uint32_t rdLe32(const uint8_t* p) {
    return ((uint32_t)p[3] << 24) | ((uint32_t)p[2] << 16) | ((uint32_t)p[1] << 8) | p[0];
}
static uint16_t rdLe16(const uint8_t* p) {
    return ((uint16_t)p[1] << 8) | p[0];
}
static void wrBe16(uint8_t* p, uint16_t v) {
    p[0] = (uint8_t)(v >> 8);
    p[1] = (uint8_t)(v & 0xFF);
}
static void wrBe32(uint8_t* p, uint32_t v) {
    p[0] = (uint8_t)(v >> 24);
    p[1] = (uint8_t)(v >> 16);
    p[2] = (uint8_t)(v >> 8);
    p[3] = (uint8_t)(v & 0xFF);
}
static void wrBe64(uint8_t* p, uint64_t v) {
    wrBe32(p, (uint32_t)(v >> 32));
    wrBe32(p + 4, (uint32_t)(v & 0xFFFFFFFFULL));
}

static void sendFrame(const char tag[4], const uint8_t* payload, uint32_t len) {
    if (!s_ctrl.connected()) return;
    uint8_t hdr[8];
    memcpy(hdr, tag, 4);
    wrBe32(hdr + 4, len);
    s_ctrl.write(hdr, 8);
    if (len > 0 && payload) s_ctrl.write(payload, len);
}

static void sendStat(const char ev[4], uint32_t tsEcho = 0) {
    uint8_t p[53];
    memset(p, 0, sizeof(p));
    memcpy(p, ev, 4);
    wrBe32(p + 7,  (uint32_t)AudioStreamLogic_MusicBufferSize());
    wrBe32(p + 11, (uint32_t)AudioStreamLogic_MusicBufferUsed());
    wrBe64(p + 15, s_bytesRx);
    wrBe16(p + 23, (uint16_t)(WiFi.status() == WL_CONNECTED ? (100 + WiFi.RSSI()) : 0));
    wrBe32(p + 25, (uint32_t)millis());
    wrBe32(p + 29, 8192);
    wrBe32(p + 33, 0);
    const uint32_t elMs = (s_playStartMs > 0) ? (millis() - s_playStartMs) : 0;
    wrBe32(p + 37, elMs / 1000);
    wrBe16(p + 41, 0);
    wrBe32(p + 43, elMs);
    wrBe32(p + 47, tsEcho ? tsEcho : s_serverTs);
    sendFrame("STAT", p, sizeof(p));
}

static void sendSetdName(const String& name) {
    const size_t nlen = name.length();
    uint8_t buf[96];
    const size_t cp = (nlen > 90) ? 90 : nlen;
    buf[0] = 0x00;
    memcpy(buf + 1, name.c_str(), cp);
    buf[1 + cp] = '\0';
    sendFrame("SETD", buf, (uint32_t)(cp + 2));
}

static void sendHelo() {
    static const char* CAPS = "Model=squeezelite,AccuratePlayPoints=0,HasDigitalOut=0,MaxSampleRate=48000,pcm,aac";
    uint8_t mac[6] = {0};
    WiFi.macAddress(mac);

    uint8_t buf[160];
    memset(buf, 0, sizeof(buf));
    buf[0] = 12; // Squeezelite device ID
    buf[1] = 0;  // revision
    memcpy(buf + 2, mac, 6);
    // Deterministische 16-Byte-UUID
    memcpy(buf + 8, "LELATAB5", 8);
    memcpy(buf + 16, mac, 6);
    buf[22] = 0xAA; buf[23] = 0x55;
    buf[34] = 'E'; buf[35] = 'N';
    const size_t clen = strlen(CAPS);
    memcpy(buf + 36, CAPS, clen);
    sendFrame("HELO", buf, (uint32_t)(36 + clen));
}

static void closeHttpStream() {
    if (s_http.connected()) s_http.stop();
    if (s_aacOpen) { s_aac.end(); s_aacOpen = false; }
    s_streamOpen = false;
    s_httpEof = false;
    s_eofWaitMs = 0;
    s_paused = false;
    s_wasPreempted = false;
    s_musicStarted = false;
    s_sentStms = false;
    s_playStartMs = 0;
    s_pcmCarryLen = 0;
    s_wavState = WAV_PROBE;
    s_wavLen = 0;
    s_wavNeed = 4;
    s_chunkRem = 0;
    s_chunkPad = 0;
    AudioStreamLogic_MusicStop();
}

static void aacSinkWrite(const int16_t* mono, size_t samples) {
    AudioStreamLogic_MusicWrite(mono, samples);
}
static void aacSinkRate(uint32_t hz) {
    AudioStreamLogic_MusicStart(hz);
}
static bool aacSinkRunning() {
    return s_enabled && s_streamOpen && !s_paused && !AudioStreamLogic_IsMusicPreempted();
}
static const AudioSink s_aacSink = { aacSinkWrite, aacSinkRate, aacSinkRunning };

static uint32_t decodeRateCode(uint8_t code) {
    switch (code) {
        case '0': return 11025;
        case '1': return 22050;
        case '2': return 32000;
        case '3': return 44100;
        case '4': return 48000;
        case '5': return 8000;
        case '6': return 12000;
        case '7': return 16000;
        case '8': return 24000;
        case '9': return 96000;
        default:  return 44100;
    }
}

static void startHttpStream(const uint8_t* strm, size_t len, const IPAddress& ctrlIp) {
    closeHttpStream();

    s_fmt = (char)strm[2];
    const uint8_t szCode = strm[3];
    const uint8_t rtCode = strm[4];
    const uint8_t chCode = strm[5];
    const uint8_t enCode = strm[6];

    s_sampleBytes  = (szCode == '0') ? 1 : (szCode == '2' ? 3 : (szCode == '3' ? 4 : 2));
    s_sampleRate   = decodeRateCode(rtCode);
    s_channels     = (chCode == '1') ? 1 : 2;
    s_bigEndian    = (enCode == '0');
    s_wavState     = WAV_PROBE;
    s_wavLen       = 0;
    s_wavNeed      = 4;
    s_chunkRem     = 0;
    s_chunkPad     = 0;
    s_pcmCarryLen  = 0;
    s_musicStarted = false;
    s_httpEof      = false;
    s_eofWaitMs    = 0;
    s_wasPreempted = AudioStreamLogic_IsMusicPreempted();

    uint16_t port = rdBe16(strm + 18);
    if (port == 0) port = 9000;
    uint32_t ipRaw = rdBe32(strm + 20);
    IPAddress streamHost = (ipRaw == 0) ? ctrlIp : IPAddress((ipRaw >> 24) & 0xFF, (ipRaw >> 16) & 0xFF, (ipRaw >> 8) & 0xFF, ipRaw & 0xFF);

    String req;
    if (len > 24) {
        req.reserve(len - 24);
        for (size_t i = 24; i < len; i++) req += (char)strm[i];
    } else {
        req = "GET /stream.mp3 HTTP/1.0\r\n\r\n";
    }

    if (!s_http.connect(streamHost, port, 4000)) {
        Serial.printf("[Slimproto] Stream-Verbindung fehlgeschlagen (%s:%u).\n", streamHost.toString().c_str(), port);
        sendStat("STMn");
        return;
    }
    s_http.setNoDelay(true);
    s_http.print(req);
    s_bytesRx = 0;
    s_paused = false;
    s_sentStms = false;
    s_streamOpen = true;
    sendStat("STMc");

    // HTTP Response-Header bis \r\n\r\n einlesen
    String hdr;
    const uint32_t deadline = millis() + 4000;
    while (s_http.connected() && millis() < deadline) {
        if (s_http.available()) {
            char ch = (char)s_http.read();
            hdr += ch;
            if (hdr.endsWith("\r\n\r\n")) break;
            if (hdr.length() > 2048) break;
        } else {
            vTaskDelay(pdMS_TO_TICKS(5));
        }
    }

    if (s_fmt == 'a') {
        if (!s_aac.begin()) {
            Serial.println("[Slimproto] AAC-Decoder PSRAM fehlgeschlagen.");
            closeHttpStream();
            sendStat("STMn");
            return;
        }
        s_aacOpen = true;
    }
}

static inline int32_t decodePcmSample(const uint8_t* b, uint8_t sampleBytes, bool bigEndian) {
    if (sampleBytes == 2) {
        return (int32_t)(bigEndian ? (int16_t)rdBe16(b) : (int16_t)rdLe16(b));
    }
    if (sampleBytes == 3) {
        return bigEndian
            ? (((int32_t)(int8_t)b[0] << 8) | b[1])
            : (((int32_t)(int8_t)b[2] << 8) | b[1]);
    }
    if (sampleBytes == 4) {
        return (int32_t)(bigEndian
            ? (int16_t)(((uint16_t)b[0] << 8) | b[1])
            : (int16_t)(((uint16_t)b[3] << 8) | b[2]));
    }
    return ((int32_t)b[0] - 128) << 8;
}

static inline int16_t decodePcmFrameMono(const uint8_t* f) {
    int32_t s = decodePcmSample(f, s_sampleBytes, s_bigEndian);
    if (s_channels >= 2) {
        s = (s + decodePcmSample(f + s_sampleBytes, s_sampleBytes, s_bigEndian)) / 2;
    }
    return (int16_t)s;
}

static void pumpStreamAudio() {
    if (!s_streamOpen) return;

    const bool pre = AudioStreamLogic_IsMusicPreempted();
    if (pre != s_wasPreempted) {
        s_wasPreempted = pre;
        AudioStreamLogic_MusicSetPaused(pre || s_paused);
    }

    if (pre || s_paused) {
        vTaskDelay(pdMS_TO_TICKS(20));
        return;
    }

    if (s_httpEof) {
        if (AudioStreamLogic_MusicBufferUsed() == 0 || (millis() - s_eofWaitMs > 3500)) {
            Serial.println("[Slimproto] HTTP-Stream beendet.");
            closeHttpStream();
            sendStat("STMu");
        } else {
            vTaskDelay(pdMS_TO_TICKS(15));
        }
        return;
    }

    if (!s_http.connected() && s_http.available() <= 0) {
        s_httpEof = true;
        s_eofWaitMs = millis();
        s_http.stop();
        AudioStreamLogic_MusicMarkEof();
        sendStat("STMd");
        if (AudioStreamLogic_MusicBufferUsed() == 0) {
            Serial.println("[Slimproto] HTTP-Stream beendet (leer).");
            closeHttpStream();
            sendStat("STMu");
        }
        return;
    }

    static uint8_t* s_netBuf = nullptr;
    static int16_t* s_monoBuf = nullptr;
    if (!s_netBuf)  s_netBuf  = (uint8_t*)heap_caps_malloc(4096, MALLOC_CAP_SPIRAM);
    if (!s_monoBuf) s_monoBuf = (int16_t*)heap_caps_malloc(2048 * sizeof(int16_t), MALLOC_CAP_SPIRAM);
    if (!s_netBuf || !s_monoBuf) { closeHttpStream(); return; }

    const int avail = s_http.available();
    if (avail <= 0) {
        vTaskDelay(pdMS_TO_TICKS(4));
        return;
    }
    const int n = s_http.read(s_netBuf, min(avail, 4096));
    if (n <= 0) return;

    s_bytesRx += (uint64_t)n;
    if (!s_sentStms) {
        s_sentStms = true;
        s_playStartMs = millis();
        sendStat("STMs");
    }

    if (s_fmt == 'a' && s_aacOpen) {
        s_aac.feed(s_netBuf, (size_t)n, s_aacSink);
        return;
    }

    const uint8_t* pcmPtr = s_netBuf;
    size_t pcmLen = (size_t)n;

    // Streaming RIFF/WAV-Parser (auch fuer LIST/INFO/JUNK-Chunks > 44 Bytes)
    while (pcmLen > 0 && s_wavState != WAV_DATA) {
        if (s_wavState == WAV_SKIP_BODY) {
            const size_t skip = min(pcmLen, (size_t)s_chunkRem);
            pcmPtr += skip;
            pcmLen -= skip;
            s_chunkRem -= (uint32_t)skip;
            if (s_chunkRem == 0) {
                s_wavState = WAV_CHUNK_HDR;
                s_wavLen = 0;
                s_wavNeed = 8;
            }
            continue;
        }

        const size_t take = min(pcmLen, s_wavNeed - s_wavLen);
        memcpy(s_wavBuf + s_wavLen, pcmPtr, take);
        s_wavLen += take;
        pcmPtr += take;
        pcmLen -= take;
        if (s_wavLen < s_wavNeed) break;

        if (s_wavState == WAV_PROBE) {
            if (memcmp(s_wavBuf, "RIFF", 4) == 0) {
                s_wavState = WAV_RIFF_HDR;
                s_wavLen = 0;
                s_wavNeed = 8;
            } else {
                memcpy(s_pcmCarry, s_wavBuf, 4);
                s_pcmCarryLen = 4;
                s_wavState = WAV_DATA;
            }
        } else if (s_wavState == WAV_RIFF_HDR) {
            if (memcmp(s_wavBuf + 4, "WAVE", 4) == 0) {
                s_wavState = WAV_CHUNK_HDR;
                s_wavLen = 0;
                s_wavNeed = 8;
            } else {
                s_wavState = WAV_DATA;
            }
        } else if (s_wavState == WAV_CHUNK_HDR) {
            const uint32_t csz = rdLe32(s_wavBuf + 4);
            const uint32_t pad = csz & 1u;
            if (memcmp(s_wavBuf, "fmt ", 4) == 0 && csz >= 16) {
                const uint32_t rdNow = min(csz, (uint32_t)sizeof(s_wavBuf));
                s_chunkRem = (csz + pad) - rdNow;
                s_wavState = WAV_FMT_BODY;
                s_wavLen = 0;
                s_wavNeed = rdNow;
            } else if (memcmp(s_wavBuf, "data", 4) == 0) {
                s_wavState = WAV_DATA;
            } else {
                s_chunkRem = csz + pad;
                if (s_chunkRem == 0) {
                    s_wavLen = 0;
                    s_wavNeed = 8;
                } else {
                    s_wavState = WAV_SKIP_BODY;
                }
            }
        } else if (s_wavState == WAV_FMT_BODY) {
            s_channels    = (uint8_t)max(1, min(2, (int)rdLe16(s_wavBuf + 2)));
            s_sampleRate  = rdLe32(s_wavBuf + 4);
            const uint16_t bits = rdLe16(s_wavBuf + 14);
            s_sampleBytes = (uint8_t)max(1, min(4, (int)(bits / 8)));
            s_bigEndian   = false;
            if (s_chunkRem > 0) {
                s_wavState = WAV_SKIP_BODY;
            } else {
                s_wavState = WAV_CHUNK_HDR;
                s_wavLen = 0;
                s_wavNeed = 8;
            }
        }
    }

    if (s_wavState != WAV_DATA) return;

    if (!s_musicStarted) {
        AudioStreamLogic_MusicStart(s_sampleRate);
        s_musicStarted = true;
    }

    // In Mono int16 konvertieren (Carry-Puffer fuer TCP-Fragmentierung)
    const size_t frameBytes = (size_t)s_channels * s_sampleBytes;
    if (frameBytes == 0 || frameBytes > sizeof(s_pcmCarry)) return;

    size_t outIdx = 0;
    if (s_pcmCarryLen > 0) {
        const size_t need = frameBytes - s_pcmCarryLen;
        if (pcmLen < need) {
            memcpy(s_pcmCarry + s_pcmCarryLen, pcmPtr, pcmLen);
            s_pcmCarryLen += pcmLen;
            return;
        }
        memcpy(s_pcmCarry + s_pcmCarryLen, pcmPtr, need);
        pcmPtr += need;
        pcmLen -= need;
        s_pcmCarryLen = 0;
        s_monoBuf[outIdx++] = decodePcmFrameMono(s_pcmCarry);
    }

    const size_t frames = pcmLen / frameBytes;
    for (size_t i = 0; i < frames; i++) {
        s_monoBuf[outIdx++] = decodePcmFrameMono(pcmPtr + i * frameBytes);
        if (outIdx >= 2048) {
            AudioStreamLogic_MusicWrite(s_monoBuf, outIdx);
            outIdx = 0;
        }
    }
    if (outIdx > 0) AudioStreamLogic_MusicWrite(s_monoBuf, outIdx);

    const size_t rem = pcmLen % frameBytes;
    if (rem > 0) {
        memcpy(s_pcmCarry, pcmPtr + frames * frameBytes, rem);
        s_pcmCarryLen = rem;
    }
}

static bool discoverServer(String& outIp) {
    WiFiUDP udp;
    if (!udp.begin(0)) return false;
    const uint8_t pkt[] = { 'e','I','P','A','D',0,'N','A','M','E',0,'J','S','O','N',0 };
    udp.beginPacket(IPAddress(255, 255, 255, 255), SLIM_PORT);
    udp.write(pkt, sizeof(pkt));
    udp.endPacket();

    const uint32_t deadline = millis() + 1200;
    while (millis() < deadline && s_enabled) {
        const int len = udp.parsePacket();
        if (len > 0) {
            uint8_t rx[64];
            udp.read(rx, min((int)sizeof(rx), len));
            outIp = udp.remoteIP().toString();
            udp.stop();
            return true;
        }
        vTaskDelay(pdMS_TO_TICKS(25));
    }
    udp.stop();
    return false;
}

static bool readExact(WiFiClient& c, uint8_t* dst, size_t len, uint32_t timeoutMs) {
    size_t got = 0;
    const uint32_t deadline = millis() + timeoutMs;
    while (got < len && c.connected() && millis() < deadline && s_enabled) {
        const int a = c.available();
        if (a > 0) {
            const int r = c.read(dst + got, (int)(len - got));
            if (r > 0) got += (size_t)r;
        } else {
            vTaskDelay(pdMS_TO_TICKS(5));
        }
    }
    return got == len;
}

static void handleControlCmd(const char op[4], const uint8_t* p, size_t len, const IPAddress& ctrlIp, const String& pName) {
    if (memcmp(op, "strm", 4) == 0 && len >= 24) {
        const char sub = (char)p[0];
        if (sub == 's') {
            startHttpStream(p, len, ctrlIp);
        } else if (sub == 'q' || sub == 'f') {
            closeHttpStream();
            sendStat("STMf");
        } else if (sub == 'p') {
            s_paused = true;
            AudioStreamLogic_MusicSetPaused(true);
            sendStat("STMp");
        } else if (sub == 'u') {
            s_paused = false;
            AudioStreamLogic_MusicSetPaused(AudioStreamLogic_IsMusicPreempted());
            sendStat("STMr");
        } else if (sub == 't') {
            s_serverTs = rdBe32(p + 14);
            sendStat("STMt", s_serverTs);
        }
    } else if (memcmp(op, "audg", 4) == 0 && len >= 18) {
        const uint32_t g32 = rdBe32(p + 10);
        const uint32_t mapped = (g32 * 255ULL) / 65536ULL;
        AudioStreamLogic_MusicSetGain((uint8_t)(mapped > 255 ? 255 : mapped));
    } else if (memcmp(op, "setd", 4) == 0 && len >= 1) {
        if (p[0] == 0x00) {
            if (len > 1) {
                String newName;
                for (size_t i = 1; i < len && p[i] != '\0'; i++) newName += (char)p[i];
                if (newName.length() > 0) Slimproto_SetPlayerName(newName);
            } else {
                sendSetdName(pName);
            }
        }
    }
}

static void slimTask(void*) {
    uint8_t* rxPay = (uint8_t*)heap_caps_malloc(2048, MALLOC_CAP_SPIRAM);
    uint32_t lastDiscMs = 0;

    while (true) {
        if (!s_enabled) {
            closeHttpStream();
            if (s_ctrl.connected()) s_ctrl.stop();
            s_connectedIp = "";
            s_state = SlimState::Off;
            vTaskDelay(pdMS_TO_TICKS(150));
            continue;
        }

        if (WiFi.status() != WL_CONNECTED) {
            closeHttpStream();
            if (s_ctrl.connected()) s_ctrl.stop();
            s_state = SlimState::Searching;
            vTaskDelay(pdMS_TO_TICKS(300));
            continue;
        }

        if (s_reconnectReq) {
            s_reconnectReq = false;
            closeHttpStream();
            if (s_ctrl.connected()) s_ctrl.stop();
        }

        if (s_stopPlayReq) {
            s_stopPlayReq = false;
            closeHttpStream();
            sendStat("STMf");
        }

        String targetHost;
        String pName;
        taskENTER_CRITICAL(&s_cfgMux);
        targetHost = s_serverIp;
        pName = s_playerName;
        taskEXIT_CRITICAL(&s_cfgMux);

        if (s_nameDirty && s_ctrl.connected()) {
            s_nameDirty = false;
            sendSetdName(pName);
        }

        if (!s_ctrl.connected()) {
            closeHttpStream();
            s_connectedIp = "";
            s_state = SlimState::Searching;

            String ip = targetHost;
            if (ip.length() == 0) {
                if (millis() - lastDiscMs < 3000) {
                    vTaskDelay(pdMS_TO_TICKS(100));
                    continue;
                }
                lastDiscMs = millis();
                if (!discoverServer(ip)) {
                    vTaskDelay(pdMS_TO_TICKS(200));
                    continue;
                }
            }

            if (!s_ctrl.connect(ip.c_str(), SLIM_PORT, 3000)) {
                vTaskDelay(pdMS_TO_TICKS(1500));
                continue;
            }
            s_ctrl.setNoDelay(true);
            s_connectedIp = ip;
            sendHelo();
            sendSetdName(pName);
            s_state = SlimState::Connected;
            Serial.printf("[Slimproto] Verbunden mit %s:%u als '%s'\n", ip.c_str(), SLIM_PORT, pName.c_str());
        }

        // Eingehende Steuerpakete lesen
        while (s_ctrl.connected() && s_ctrl.available() >= 2) {
            uint8_t hdr[6];
            if (!readExact(s_ctrl, hdr, 2, 500)) break;
            const uint16_t frameLen = rdBe16(hdr);
            if (frameLen < 4 || frameLen > 2048) { s_ctrl.stop(); break; }
            if (!readExact(s_ctrl, hdr, 4, 500)) { s_ctrl.stop(); break; }
            const size_t payLen = frameLen - 4;
            if (payLen > 0 && !readExact(s_ctrl, rxPay, payLen, 1000)) { s_ctrl.stop(); break; }
            handleControlCmd((const char*)hdr, rxPay, payLen, s_ctrl.remoteIP(), pName);
        }

        pumpStreamAudio();

        if (AudioStreamLogic_IsMusicPreempted() && s_streamOpen) {
            s_state = SlimState::Preempted;
        } else if (s_streamOpen) {
            s_state = s_paused ? SlimState::Paused : SlimState::Playing;
        } else if (s_ctrl.connected()) {
            s_state = SlimState::Connected;
        }

        if (!s_streamOpen) vTaskDelay(pdMS_TO_TICKS(15));
    }
}

} // namespace

void Slimproto_Init() {
    Preferences p;
    if (p.begin(NVS_NS, true)) {
        s_enabled    = p.getBool(NVS_EN, false);
        s_playerName = p.getString(NVS_NAME, "Lela Tab5");
        s_serverIp   = p.getString(NVS_HOST, "");
        p.end();
    }
    if (s_playerName.length() == 0) s_playerName = "Lela Tab5";

    xTaskCreatePinnedToCore(slimTask, "Slimproto", 6144, NULL, 8, &s_task, 0);
    Serial.printf("[Slimproto] Init (%s, Name='%s', Server='%s')\n",
                  s_enabled ? "aktiv" : "aus", s_playerName.c_str(),
                  s_serverIp.length() ? s_serverIp.c_str() : "Auto");
}

bool Slimproto_IsEnabled() { return s_enabled; }
void Slimproto_SetEnabled(bool on) {
    s_enabled = on;
    Preferences p;
    if (p.begin(NVS_NS, false)) { p.putBool(NVS_EN, on); p.end(); }
    if (!on) AudioStreamLogic_MusicStop();
}

String Slimproto_GetPlayerName() {
    taskENTER_CRITICAL(&s_cfgMux);
    String r = s_playerName;
    taskEXIT_CRITICAL(&s_cfgMux);
    return r;
}
void Slimproto_SetPlayerName(const String& name) {
    String clean = name; clean.trim();
    if (clean.length() == 0) clean = "Lela Tab5";
    taskENTER_CRITICAL(&s_cfgMux);
    s_playerName = clean;
    taskEXIT_CRITICAL(&s_cfgMux);
    Preferences p;
    if (p.begin(NVS_NS, false)) { p.putString(NVS_NAME, clean); p.end(); }
    s_nameDirty = true;
}

String Slimproto_GetServerIp() {
    taskENTER_CRITICAL(&s_cfgMux);
    String r = s_serverIp;
    taskEXIT_CRITICAL(&s_cfgMux);
    return r;
}
void Slimproto_SetServerIp(const String& ip) {
    String clean = ip; clean.trim();
    taskENTER_CRITICAL(&s_cfgMux);
    s_serverIp = clean;
    taskEXIT_CRITICAL(&s_cfgMux);
    Preferences p;
    if (p.begin(NVS_NS, false)) { p.putString(NVS_HOST, clean); p.end(); }
    s_reconnectReq = true;
}

SlimState Slimproto_GetState() { return s_state; }
String Slimproto_GetConnectedServer() { return s_connectedIp; }
void Slimproto_StopPlayback() { s_stopPlayReq = true; }
