#pragma GCC optimize ("O2")
// ==============================================================================
// VideoLogic - Steuerung der Videowiedergabe
// ==============================================================================
// Aufbau (siehe doc/video_refactoring.md, 2.18):
//
//   [VideoNet]  HTTP/MJPEG lesen  ->  Eingabeslot  ->  Warteschlange
//                                                          |
//   [VideoDec]  <---------------------------------------- Slot
//               dekodieren (VideoDecoder) -> anzeigen -> Slot zurueckgeben
//
// Die Trennung ist der Grund fuer die Bildrate: frueher lag der Decoder
// waehrend des Downloads still und der Socket waehrend der Dekodierung.
// Gemessen waren 167 ms Download und 12 ms Verarbeitung je Bild - sequenziell
// 179 ms (5,5 fps), ueberlappt nur noch das Maximum der beiden.
//
// Der Anzeigepfad kommt ohne PPA aus: das Bild wird in Originalgroesse mittig
// ausgegeben. Wird die Kamera erfolgreich auf die Panelaufloesung gezogen,
// fuellt es den Schirm ohnehin 1:1.
// ==============================================================================

#include <Arduino.h>
#include <WiFi.h>
#include <HTTPClient.h>
#include <lwip/sockets.h>     // select() - siehe waitForData()
#include <ArduinoJson.h>
#include <M5Unified.hpp>
#include <lvgl.h>
#include <esp_heap_caps.h>

// DebugFlags zuerst: VIDEO_USE_PPA entscheidet ueber den PPA-Header. Stuende
// die Bedingung davor, waere das Makro dort noch nicht definiert - der Header
// fiele aus, der spaetere Code waere aber trotzdem aktiv.
#include "DebugFlags.h"

#if VIDEO_USE_PPA
  #include <LGFX_PPA.hpp>
#endif

#include "VideoLogic.h"
#include "I18n.h"
#include "VideoDecoder.h"
#include "VideoOverlay.h"
#include "PpaGeometry.h"
#include "DisplayOrientation.h"
#include "SharedData.h"
#include "Dma2dGuard.h"
#include "HangGuard.h"
#include "BabyCamApi.h"
#include "CameraProfiles.h"
#include "JpegEndFinder.h"
#include "VideoFrameFetch.h"
#include "VideoTestPattern.h"
#include "ViewBaby.h"

extern bool lvgl_port_lock(uint32_t timeout_ms);
extern void lvgl_port_unlock(void);

// ------------------------------------------------------------------------------
// Abstimmung
// ------------------------------------------------------------------------------
// Panelaufloesung - Ziel der Aushandlung mit der Kamera.
static const int PANEL_W = 1280;
static const int PANEL_H = 720;

// Die Kamera braucht nach dem GET bis zu 3 s, bis der Encoder laeuft.
// api_RE.md verlangt deshalb ausdruecklich mehr als 5000 ms.
static const uint16_t HTTP_STREAM_TIMEOUT_MS = 8000;
static const uint16_t HTTP_CTRL_TIMEOUT_MS   = 2500;

// ACHTUNG: WiFiClient::setTimeout() erwartet SEKUNDEN, nicht Millisekunden -
// es ueberschreibt Stream::setTimeout(ms) mit einer anderen Einheit. Ein hier
// gut gemeintes "50" haette den Socket 50 Sekunden blockieren lassen und jede
// Stall-Erkennung ausgehebelt.
static const uint32_t STREAM_READ_TIMEOUT_S = 1;


// Kein Bild mehr innerhalb dieser Zeit => Verbindung gilt als tot.
static const uint32_t STREAM_STALL_MS = 8000;

// Wartezeiten zwischen Verbindungsversuchen (Backoff).
static const uint32_t RECONNECT_MIN_MS = 1000;
static const uint32_t RECONNECT_MAX_MS = 8000;

// So viele Kopfzeilen ohne Content-Length gelten als Synchronisationsverlust.
static const int MAX_GARBAGE_LINES = 40;

// Obergrenze fuer eine einzelne Wartepause in select(). 20 ms ist der Wert,
// mit dem der Videopfad lange stabil gelaufen ist. select() kehrt ohnehin
// sofort zurueck, sobald ein Byte eintrifft.
static const uint32_t IDLE_WAIT_MS = 20;

// Normale Blockgroesse der Kamera. Groessere Bloecke werden angenommen, aber
// einmal gemeldet - sie erklaeren eine niedrige Bildrate.
static const int CAM_BLOCK_NORMAL = 81920;

// ------------------------------------------------------------------------------
// Fristen
// ------------------------------------------------------------------------------
// millis() laeuft nach 49,7 Tagen ueber. Ein direkter Vergleich
// `millis() > deadline` schlaegt dann dauerhaft an und reisst bei jedem Bild
// die Verbindung ab - bei einem Geraet, das monatelang durchlaeuft, ist das
// kein theoretischer Fall. Die Differenz in einem vorzeichenbehafteten Typ
// ueberlebt den Ueberlauf.
static inline bool deadlineReached(uint32_t deadlineMs) {
    return (int32_t)(millis() - deadlineMs) > 0;
}

// ------------------------------------------------------------------------------
// Slotverwaltung
// ------------------------------------------------------------------------------
struct FrameRef {
    uint8_t  slot;
    uint32_t size;
};

static QueueHandle_t s_freeQ = nullptr;   // Slots, die der Netzpfad fuellen darf
static QueueHandle_t s_fullQ = nullptr;   // gefuellte Slots fuer den Decoder

static TaskHandle_t s_netTask = nullptr;
static TaskHandle_t s_decTask = nullptr;

static volatile bool s_running = false;   // Laufzeitflag beider Tasks
static volatile uint32_t s_profileGen = 0; // Zaehler fuer sofortigen Abbruch bei Profilwechsel

// Ziel der dekodierten Bilder. Geschrieben vom BabyService (loopTask), gelesen
// vom Decoder-Task; ein einzelnes Byte, also ohne Sperre konsistent.
static volatile VideoOutput s_output = VideoOutput::None;

// Wie der Netz-Task die Bilder holt (VideoLogic_SetFetchMode). Aendert sich
// der Wert, beendet sich die laufende Sitzung selbst; die naechste beginnt
// mit dem neuen. Nicht gespeichert: nach dem Einschalten gilt der Einzelabruf.
static volatile VideoFetchMode s_fetchMode = VideoFetchMode::SingleFrame;
// true, solange der Netz-Task einen kontinuierlichen MJPEG-Strom liest (fuer PiP-Drosselung und [VideoProf]).
static volatile bool s_streamingPipThrottle = false;

// Kurze Abrufpause im Einzelabruf (z.B. waehrend eines Aufloesungswechsels
// der Kamera). Spinlock schuetzt gegen gleichzeitigen Zugriff von loopTask
// (Core 1) und videoNetTask (Core 0) sowie gegen 24,8-Tage-Ueberlauf.
static portMUX_TYPE s_fetchHoldMux     = portMUX_INITIALIZER_UNLOCKED;
static uint32_t     s_fetchHoldUntilMs = 0;
static bool         s_fetchHoldActive  = false;

static bool isFetchHeld() {
    taskENTER_CRITICAL(&s_fetchHoldMux);
    bool held = s_fetchHoldActive;
    if (held && deadlineReached(s_fetchHoldUntilMs)) {
        s_fetchHoldActive = false;
        held = false;
    }
    taskEXIT_CRITICAL(&s_fetchHoldMux);
    return held;
}

// Testbild statt Kamerabild (VideoLogic_SetTestPattern). Der Schalter wird in
// der Hauptschleife gesetzt und vom Decoder-Task je Bild gelesen. Den Zaehler
// fuehrt der Decoder-Task (noteTestPatternFrame); die Hauptschleife setzt ihn
// nur beim Einschalten auf 0 - dann zaehlt der Decoder gerade nicht.
static volatile bool     s_testPattern       = false;
static volatile uint32_t s_testPatternFrames = 0;

// Puffer des Testbilds: eigener Speicher, in dem nie ein Kamerabild stand.
// Beim ersten Einschalten fuer die groesste Aufloesung angelegt und bis zum
// Neustart behalten - LVGL kann noch darauf zeigen, wenn das Testbild laengst
// wieder aus ist. Inhalt und Groesse fasst nur der Decoder-Task an.
static uint16_t* s_patternBuf   = nullptr;
static uint16_t  s_patternW     = 0;
static uint16_t  s_patternH     = 0;
static bool      s_patternSwapped  = false;   // Byte-Reihenfolge des Bilds im Puffer (PPA-Weg: vertauscht)
static bool      s_patternOverlaid = false;   // Einblendung des Vollbilds steht im Puffer

// Video-Overlay. Das Rechteck wird unter der LVGL-Sperre geschrieben und unter
// ihr gelesen (renderFrame) - so sieht der Decoder nie ein halb gesetztes.
struct PipRect { int16_t x, y, w, h; };
static PipRect s_pipRect = { 0, 0, 0, 0 };
static volatile uint16_t s_pipIntervalMs   = 200;   // 1000 / fps
static volatile uint32_t s_pipLastDecodeMs = 0;
static volatile uint32_t s_pipLastFrameMs  = 0;     // 0 = noch nie gezeichnet

// Von der Kamera tatsaechlich geliefert (nicht das, was wir angefordert haben).
static volatile int s_actualW = 0;
static volatile int s_actualH = 0;

// LVGL-Bilddeskriptoren, einer je Ausgabeslot.
static lv_img_dsc_t s_imgDsc[VIDEO_OUT_SLOTS] = {};

// ------------------------------------------------------------------------------
// Messwerte
// ------------------------------------------------------------------------------
static volatile uint32_t s_statDownloadUs = 0;
static volatile uint32_t s_statDecodeUs   = 0;
static volatile uint32_t s_statRenderUs   = 0;
static volatile uint32_t s_statBytes      = 0;
static volatile uint32_t s_statFrames     = 0;
static volatile uint32_t s_statDropped    = 0;
static volatile uint32_t s_statWaitUs     = 0;   // Warten auf den Kopf des naechsten Bildes
static volatile uint32_t s_statRecvUs     = 0;   // reines Empfangen der Bilddaten
static volatile uint32_t s_statIdleUs     = 0;   // davon reine Wartezeit ohne Daten
static volatile uint32_t s_statIdleMaxUs  = 0;   // laengste Einzelpause im Fenster
static volatile uint32_t s_statWaitCnt    = 0;   // wie oft je Bild auf Daten gewartet wurde
static volatile uint32_t s_statLockUs     = 0;
static volatile uint32_t s_statPushUs     = 0;

// Die Zaehler werden vom Netz- und vom Decoder-Task beschrieben. `volatile`
// haelt sie aus den Registern heraus, `++` ist darauf aber seit C++20
// abgekuendigt (der Standard laesst die Reihenfolge von Lesen und Schreiben
// offen). Ein ausgeschriebenes Lesen-Rechnen-Schreiben tut dasselbe und ist
// eindeutig. Genauigkeit spielt hier ohnehin keine Rolle: es sind reine
// Diagnosewerte, keine Steuergroessen.
static inline void statInc(volatile uint32_t& v) { v = v + 1; }

// Wartet, laesst sich aber vom Stopp-Wunsch unterbrechen.
//
// Die Backoff-Pausen sind bis zu 8 s lang. Wer in dieser Zeit auf Pause und
// sofort wieder auf Play tippt, wartet sonst, bis der alte Task seinen
// gesamten Verbindungsaufbau abgearbeitet hat - VideoLogic_Start() legt
// naemlich erst dann einen neuen Task an, wenn der alte verschwunden ist.
// Rueckgabe: false, wenn abgebrochen werden soll.
static bool waitInterruptible(uint32_t ms, uint32_t profGen) {
    const uint32_t deadline = millis() + ms;
    while (s_running && s_profileGen == profGen && !deadlineReached(deadline)) {
        vTaskDelay(pdMS_TO_TICKS(50));
    }
    return s_running && (s_profileGen == profGen);
}

static bool waitInterruptible(uint32_t ms) {
    return waitInterruptible(ms, s_profileGen);
}

// ------------------------------------------------------------------------------
// Statusanzeige - immer ueber den LVGL-Lock
// ------------------------------------------------------------------------------
static void setStatus(const char* msg) {
    if (lvgl_port_lock(100)) {
        ViewBaby_SetStatus(msg);
        lvgl_port_unlock();
    }
}

// ==============================================================================
// Kamera-Steuerung
// ==============================================================================

// Kleiner HTTP-GET, der den Rumpf als String zurueckgibt. Bewusst begrenzt.
static bool httpGetString(const String& url, String& out, uint16_t timeoutMs) {
    if (WiFi.status() != WL_CONNECTED) return false;

    HTTPClient http;
    http.setReuse(false);
    http.setTimeout(timeoutMs);
    http.setConnectTimeout(timeoutMs);
    if (!http.begin(url)) return false;

    http.addHeader("uuid", camUuid);
    http.addHeader("versionApp", "2.48");

    const int code = http.GET();
    bool ok = false;
    if (code == HTTP_CODE_OK) {
        out = http.getString();
        ok = true;
    }
    http.end();
    return ok;
}

static bool httpPostJson(const String& url, const String& body, uint16_t timeoutMs) {
    if (WiFi.status() != WL_CONNECTED) return false;

    HTTPClient http;
    http.setReuse(false);
    http.setTimeout(timeoutMs);
    http.setConnectTimeout(timeoutMs);
    if (!http.begin(url)) return false;

    http.addHeader("Content-Type", "application/json");
    http.addHeader("uuid", camUuid);
    http.addHeader("versionApp", "2.48");

    const int code = http.POST(body);
    http.end();
    return (code == HTTP_CODE_OK);
}

static String camBase() {
    return "http://" + streamIp + ":8080";
}

// Health-Check. Billig und schnell, verhindert lange Timeouts im Stream-GET.
static bool camPing() {
    String v;
    return httpGetString(camBase() + "/cgi/version", v, HTTP_CTRL_TIMEOUT_MS);
}

// Client anmelden. Muss laut api_RE.md alle 10 s wiederholt werden - das
// erledigt BabyCamApi::apiTask im Hintergrund.
static bool camLogin() {
    // Derselbe Geraetename wie im Heartbeat von BabyCamApi. Zwei Namen unter
    // derselben uuidClient sahen fuer die Kamera nach zwei Anmeldungen aus.
    String body = String("{\"deviceName\":\"Lela OS\",\"ip\":\"") +
                  WiFi.localIP().toString() +
                  "\",\"uuidClient\":\"" + camUuid + "\"}";
    return httpPostJson(camBase() + "/api/v1/client/online", body, HTTP_CTRL_TIMEOUT_MS);
}

// Liest die TATSAECHLICH eingestellte Aufloesung aus dem Statusobjekt.
// Frueher wurde nur gesendet und nie geprueft - die Kamera darf eine
// Anforderung aber ablehnen.
static bool camReadResolution(int* w, int* h) {
    String body;
    if (!httpGetString(camBase() + "/api/v1/status?fast=true", body, HTTP_CTRL_TIMEOUT_MS)) {
        return false;
    }

    JsonDocument doc;
    if (deserializeJson(doc, body) != DeserializationError::Ok) return false;

    const char* res = doc["resolution"];
    if (!res) return false;

    const String r(res);
    const int x = r.indexOf('x');
    if (x <= 0) return false;

    *w = r.substring(0, x).toInt();
    *h = r.substring(x + 1).toInt();
    return (*w > 0 && *h > 0);
}

// Liest die eingestellte Aufloesung - und AENDERT SIE NICHT.
//
// Frueher hat diese Funktion bei jedem Verbindungsaufbau 1280x720 mit
// forceChangeResolution erzwungen. Das war falsch in zwei Richtungen: es hat
// die Auswahl des Benutzers in den Einstellungen bei jedem Reconnect wieder
// ueberschrieben (die Auflösung liess sich dadurch ueberhaupt nicht mehr
// umstellen), und es hat auch dann die volle Bandbreite gezogen, wenn im
// Fenstermodus eine kleinere Aufloesung voellig ausgereicht haette.
//
// Die Aufloesung gehoert dem Benutzer. Hier wird sie nur noch festgestellt,
// damit die Anzeige weiss, was sie bekommt.
static void camReadActualResolution() {
    int w = 0, h = 0;
    if (camReadResolution(&w, &h)) {
        s_actualW = w; s_actualH = h;
        Serial.printf("[Video] Kamera liefert %dx%d.\n", w, h);
    }
}

// Stream-URL fuer ein konkretes Profil.
static String streamUrlForProfile(const CameraProfile& prof) {
    if (prof.type != CameraType::BabyCam) {
        return String(prof.videoUrl);
    }
    const char* ip = prof.babyIp[0] ? prof.babyIp : streamIp.c_str();
    if (!useCustomUrls && ip[0]) {
        return String("http://") + ip + ":8080/api-stream/v1/video?id=lela-os-stream&uuid=" +
               camUuid + "&quality=" + String(camQuality);
    }
    if (prof.videoUrl[0]) return String(prof.videoUrl);
    String url = camEntity;
    if (url.startsWith("http")) return url;
    if (url.length() == 0 || url.startsWith("/local/")) {
        return camBase() + "/api-stream/v1/video?id=lela-os-stream&uuid=" +
               camUuid + "&quality=" + String(camQuality);
    }
    return camBase() + url;
}

// Einzelbild-URL fuer Einzelabruf (BabyCam /api-stream/v1/photo) bzw. Snapshot-Profil.
static String singleFrameUrlForProfile(const CameraProfile& prof) {
    if (prof.type == CameraType::HttpSnapshot) {
        return String(prof.videoUrl);
    }
    const char* ip = prof.babyIp[0] ? prof.babyIp : streamIp.c_str();
    if (prof.type == CameraType::BabyCam && !useCustomUrls && ip[0]) {
        return String("http://") + ip + ":8080/api-stream/v1/photo?id=lela-os-frame&uuid=" +
               camUuid + "&quality=" + String(camQuality);
    }
    return streamUrlForProfile(prof);
}

// ==============================================================================
// MJPEG-Parser
// ==============================================================================

// ------------------------------------------------------------------------------
// Eine Kopfzeile lesen - vollstaendig oder gar nicht
// ------------------------------------------------------------------------------
// Ersetzt Stream::readBytesUntil(). Der Unterschied ist kein Stilfrage, er ist
// ein Fehler gewesen:
//
// readBytesUntil() gibt bei Zeitablauf zurueck, was es bis dahin hat - eine
// halbe Zeile gilt ihm als Ergebnis. Stand "Content-Length: 81920" gerade erst
// als "Content-Length: 819" im Puffer, wurde daraus die Laenge 819. Der Rumpf
// war dann um 81101 Bytes zu kurz, das Bild unbrauchbar, der Bytestrom
// ausser Tritt - und die naechsten Kopfzeilen bestanden aus Bilddaten.
// Im Protokoll steht das als "Bild verworfen: 819 Bytes, Anfang FF D8".
//
// Diese Fassung liefert eine Zeile erst, wenn das '\n' wirklich da war, und
// gibt sonst -1 zurueck (Deadline oder Verbindung hin). Dazwischen schlaeft
// sie in select() statt in vTaskDelay() - der Task wacht auf, sobald ein Byte
// eintrifft, nicht erst zum naechsten Systemtick.
//
// Rueckgabe: Zeichen in der Zeile (ohne CR/LF), oder -1.
static void waitForData(WiFiClient* s, uint32_t maxMs);   // weiter unten definiert

// Puffernder Socket-Leser fuer MJPEG-Stroeme (mit und ohne Content-Length).
// Wenn beim Lesen ohne Content-Length hinter EOI (FF D9) schon Bytes des
// naechsten Multipart-Kopfes (\r\n--boundary...) mitgelesen wurden, landen sie
// per pushBack() wieder am Leseanfang, statt verloren zu gehen.
struct BufferedStreamReader {
    WiFiClient* client = nullptr;
    uint8_t     buf[4096];
    size_t      head = 0;
    size_t      tail = 0;

    void reset(WiFiClient* c) {
        client = c;
        head = 0;
        tail = 0;
    }

    size_t buffered() const { return tail - head; }

    int readByte(uint32_t deadlineMs, uint32_t profGen) {
        if (head < tail) return buf[head++];
        head = tail = 0;
        while (s_running && s_profileGen == profGen && client && client->connected()) {
            if (deadlineReached(deadlineMs)) return -1;
            const int c = client->read();
            if (c >= 0) return c;
            waitForData(client, IDLE_WAIT_MS);
        }
        return -1;
    }

    bool pushBack(const uint8_t* data, size_t len) {
        if (len == 0) return true;
        const size_t avail = buffered();
        if (len + avail > sizeof(buf)) return false;
        if (avail > 0) memmove(buf + len, buf + head, avail);
        memcpy(buf, data, len);
        head = 0;
        tail = len + avail;
        return true;
    }

    size_t readChunk(uint8_t* dst, size_t want, uint32_t deadlineMs, bool trackIdle, uint32_t profGen) {
        if (want == 0) return 0;
        const size_t availBuf = buffered();
        if (availBuf > 0) {
            const size_t take = (availBuf < want) ? availBuf : want;
            memcpy(dst, buf + head, take);
            head += take;
            if (head == tail) head = tail = 0;
            return take;
        }
        while (s_running && s_profileGen == profGen && client && client->connected()) {
            if (deadlineReached(deadlineMs)) return 0;
            const int avail = client->available();
            if (avail > 0) {
                const size_t take = ((size_t)avail < want) ? (size_t)avail : want;
                const int n = client->read(dst, take);
                if (n > 0) return (size_t)n;
            } else {
                if (trackIdle) {
                    const uint32_t tIdle = micros();
                    waitForData(client, IDLE_WAIT_MS);
                    const uint32_t dIdle = micros() - tIdle;
                    s_statIdleUs += dIdle;
                    if (dIdle > s_statIdleMaxUs) s_statIdleMaxUs = dIdle;
                    statInc(s_statWaitCnt);
                } else {
                    waitForData(client, IDLE_WAIT_MS);
                }
            }
        }
        return 0;
    }
};

static int readHeaderLine(BufferedStreamReader* r, char* out, int maxLen,
                          uint32_t deadlineMs, uint32_t profGen) {
    int n = 0;
    while (s_running && s_profileGen == profGen && r->client &&
           (r->client->connected() || r->buffered() > 0)) {
        if (deadlineReached(deadlineMs)) return -1;

        const int c = r->readByte(deadlineMs, profGen);
        if (c < 0) return -1;
        if (c == '\n') { out[n] = '\0'; return n; }
        if (c == '\r') continue;
        if (n < maxLen - 1) out[n++] = (char)c;
        // Laengere Zeilen werden abgeschnitten, aber weiter bis zum '\n'
        // gelesen. So bleibt der Bytestrom in jedem Fall synchron.
    }
    return -1;
}

// Kopfzeilen-Vergleich ohne strncasecmp().
//
// Bei ASCII-Buchstaben unterscheidet sich Gross- von Kleinschreibung in genau
// einem Bit (0x20). Ein ODER darauf macht aus jedem Buchstaben den
// Kleinbuchstaben - ein Takt je Zeichen, ohne Funktionsaufruf, ohne
// locale-Behandlung. `key` muss deshalb kleingeschrieben uebergeben werden.
static inline bool headerIs(const char* line, int lineLen, const char* key, int keyLen) {
    if (lineLen < keyLen) return false;
    for (int i = 0; i < keyLen; i++) {
        if ((line[i] | 0x20) != key[i]) return false;
    }
    return true;
}

// Vorzeichenlose Dezimalzahl ohne atoi().
//
// Die Multiplikation mit 10 steht als (v<<3)+(v<<1) da: zwei Schiebe- und eine
// Addierbefehl statt eines Multiplizierers. Der Vergleich auf Ziffer ist als
// einzelne vorzeichenlose Subtraktion formuliert - ein Vergleich statt zwei.
static inline int parseUInt(const char* p) {
    while (*p == ' ' || *p == '\t') p++;
    int v = 0;
    while ((uint8_t)(*p - '0') <= 9u) {
        v = (v << 3) + (v << 1) + (*p - '0');
        p++;
    }
    return v;
}

// Liest die Multipart-Kopfzeilen.
// Rueckgabe:
//   >0 : Content-Length des naechsten Bildes (*haveContentLength = true)
//    0 : Multipart-Kopfzeilen beendet, aber ohne Content-Length (*haveContentLength = false)
//   -1 : Verbindung unbrauchbar / Profil gewechselt / gestoppt.
static int readFrameHeader(BufferedStreamReader* r, bool* haveContentLength,
                           uint32_t deadlineMs, uint32_t profGen) {
    static const char KEY_LENGTH[] = "content-length:";   // 15 Zeichen
    static const char KEY_TYPE[]   = "content-type:";     // 13 Zeichen

    char line[160];
    int contentLength = 0;
    bool sawBoundary = false;
    bool sawPartHeader = false;
    int garbage = 0;

    while (s_running && s_profileGen == profGen) {
        const int n = readHeaderLine(r, line, sizeof(line), deadlineMs, profGen);
        if (n < 0) return -1;

        // Leerzeile nach den Kopfzeilen => Bilddaten folgen.
        if (n == 0) {
            if (contentLength > 0) {
                *haveContentLength = true;
                return contentLength;
            }
            if (sawBoundary || sawPartHeader) {
                *haveContentLength = false;
                return 0;
            }
            continue;
        }

        if (headerIs(line, n, KEY_LENGTH, 15)) {
            contentLength = parseUInt(line + 15);
            sawPartHeader = true;
            garbage = 0;
        } else if (headerIs(line, n, KEY_TYPE, 13)) {
            sawPartHeader = true;
            garbage = 0;
        } else if (line[0] == '-' && n >= 2 && line[1] == '-') {
            sawBoundary = true;
            garbage = 0;
        } else if (strchr(line, ':') != nullptr) {
            // Weitere Kamera-Kopfzeilen (z.B. X-Timestamp, Date) tolerieren.
            sawPartHeader = true;
            garbage = 0;
        } else if (++garbage > MAX_GARBAGE_LINES) {
            return -1;     // Synchronisation verloren
        }
    }
    return -1;
}

// Wartet, bis am Socket Daten anliegen - und wacht sofort auf, wenn sie kommen.
//
// Das ersetzt ein `vTaskDelay(1)`. Der Unterschied ist gemessen und gross:
// `vTaskDelay(1)` schlaeft eine ganze Systemtick-Periode, unabhaengig davon,
// ob die Daten schon nach 50 Mikrosekunden eintreffen. Bei rund hundert
// Leerlaeufen je Bild waren das 120 der 160 Millisekunden, die als "Empfang"
// gemessen wurden - also mehr als drei Viertel der vermeintlichen Netzzeit.
//
// `select()` blockiert den Task ebenfalls (kein Leerlaufkreisen, der
// Watchdog bleibt zufrieden), gibt ihn aber frei, sobald das erste Byte da
// ist. Die Obergrenze ist nur eine Notbremse.
static void waitForData(WiFiClient* s, uint32_t maxMs) {
    const int fd = s->fd();
    if (fd < 0) { vTaskDelay(1); return; }

    fd_set rfds;
    FD_ZERO(&rfds);
    FD_SET(fd, &rfds);

    struct timeval tv;
    tv.tv_sec  = 0;
    tv.tv_usec = (suseconds_t)(maxMs * 1000);

    select(fd + 1, &rfds, NULL, NULL, &tv);
}

// Liest genau len Bytes. Rueckgabe: true bei Erfolg.
//
// Die Form dieser Schleife ist wichtiger, als sie aussieht. Erst `available()`
// fragen und nur das Vorhandene holen - nicht das ganze Bild anfordern und bei
// Rueckgabe 0 schlafen legen.
//
// Der Unterschied: Wer 80 KB am Stueck anfordert, bekommt zurueck, was gerade
// da ist, und landet danach im Schlaf. Bei Dutzenden Leerlaeufen je Bild summiert
// sich das auf hundert Millisekunden - die in der Messung als "Empfang"
// erscheinen und damit wie ein Netzproblem aussehen, obwohl es Wartezeit in
// dieser Schleife ist. Die Vorgaengerfassung des Projekts hat es richtig gemacht;
// beim Umbau ist diese Eigenschaft verloren gegangen.
//
// s_statIdleUs misst genau diesen Anteil mit, damit die Frage nie wieder
// geraten werden muss.
static bool readFrameBody(BufferedStreamReader* r, uint8_t* dst, size_t len,
                          uint32_t deadlineMs, uint32_t profGen) {
    size_t got = 0;
    while (got < len && s_running && s_profileGen == profGen && r->client &&
           (r->client->connected() || r->buffered() > 0)) {
        if (deadlineReached(deadlineMs)) return false;
        const size_t n = r->readChunk(dst + got, len - got, deadlineMs, true, profGen);
        if (n == 0) return false;
        got += n;
    }
    return (got == len);
}

static bool skipFrameBody(BufferedStreamReader* r, size_t len,
                          uint32_t deadlineMs, uint32_t profGen) {
    static uint8_t scratch[4096];
    while (len > 0) {
        const size_t chunk = (len < sizeof(scratch)) ? len : sizeof(scratch);
        if (!readFrameBody(r, scratch, chunk, deadlineMs, profGen)) return false;
        len -= chunk;
    }
    return true;
}

enum class FrameEoiResult : uint8_t { Ok, BadJpeg, TooLarge, ReadError };

// Liest ein MJPEG-Teilbild ohne Content-Length bis zum JPEG-EOI (FF D9) und
// schiebt eventuell dahinter mitgelesene Boundary-Bytes per pushBack() zurueck.
static FrameEoiResult readFrameUntilEoi(BufferedStreamReader* r, uint8_t* dst, size_t cap,
                                        size_t* outLen, uint32_t deadlineMs, uint32_t profGen) {
    static const size_t PRE_SOI_MAX  = 64;
    static const size_t CHUNK_MAX    = 4096;

    JpegEndFinder finder;
    JpegEndFinder_Reset(&finder);
    size_t filled = 0;
    bool started = false;

    while (s_running && s_profileGen == profGen && r->client &&
           (r->client->connected() || r->buffered() > 0)) {
        if (deadlineReached(deadlineMs)) return FrameEoiResult::ReadError;
        if (filled >= cap) return started ? FrameEoiResult::TooLarge : FrameEoiResult::BadJpeg;

        size_t want = cap - filled;
        if (want > CHUNK_MAX) want = CHUNK_MAX;
        const size_t got = r->readChunk(dst + filled, want, deadlineMs, true, profGen);
        if (got == 0) return FrameEoiResult::ReadError;
        filled += got;

        if (!started) {
            size_t soi = (size_t)-1;
            for (size_t i = 0; i + 1 < filled; i++) {
                if (dst[i] == 0xFF && dst[i + 1] == 0xD8) { soi = i; break; }
            }
            if (soi == (size_t)-1) {
                if (filled > PRE_SOI_MAX) return FrameEoiResult::BadJpeg;
                continue;
            }
            if (soi > 0) {
                memmove(dst, dst + soi, filled - soi);
                filled -= soi;
            }
            started = true;
        }

        const size_t end = JpegEndFinder_Scan(&finder, dst, filled);
        if (end == JPEG_END_INVALID) return FrameEoiResult::BadJpeg;
        if (end > 0) {
            const size_t leftover = filled - end;
            if (leftover > 0 && !r->pushBack(dst + end, leftover)) {
                return FrameEoiResult::ReadError;
            }
            *outLen = end;
            return FrameEoiResult::Ok;
        }
    }
    return FrameEoiResult::ReadError;
}

// Verwirft ein Bild ohne Content-Length anhand seiner JPEG-Struktur (ohne APP1-
// Vorschaubilder mit dem echten EOI zu verwechseln) und schiebt Restbytes zurueck.
static bool skipFrameUntilEoi(BufferedStreamReader* r, uint32_t deadlineMs, uint32_t profGen) {
    enum SkipState : uint8_t { S_SOI0, S_SOI1, S_MRK0, S_MRK1, S_LEN0, S_LEN1, S_SKIP, S_SCAN, S_SCAN_FF };
    static uint8_t scratch[2048];
    SkipState st = S_SOI0;
    uint8_t preSoi = 0;
    uint8_t lenHi = 0;
    bool nextIsScan = false;
    size_t skipRem = 0;

    while (s_running && s_profileGen == profGen && r->client &&
           (r->client->connected() || r->buffered() > 0)) {
        if (deadlineReached(deadlineMs)) return false;
        const size_t got = r->readChunk(scratch, sizeof(scratch), deadlineMs, false, profGen);
        if (got == 0) return false;

        for (size_t i = 0; i < got; i++) {
            const uint8_t b = scratch[i];
            switch (st) {
            case S_SOI0:
                if (b == 0xFF) st = S_SOI1;
                else if (++preSoi > 64) return false;
                break;
            case S_SOI1:
                if (b == 0xD8) st = S_MRK0;
                else { st = S_SOI0; if (++preSoi > 64) return false; }
                break;
            case S_MRK0:
                if (b == 0xFF) st = S_MRK1;
                else return false;
                break;
            case S_MRK1:
            handle_mrk1:
                if (b == 0xFF) break;
                if (b == 0xD9) {
                    const size_t rem = got - (i + 1);
                    return (rem == 0) || r->pushBack(scratch + i + 1, rem);
                }
                if (b == 0x00 || b == 0xD8) return false;
                if ((b >= 0xD0 && b <= 0xD7) || b == 0x01) { st = S_MRK0; break; }
                nextIsScan = (b == 0xDA);
                st = S_LEN0;
                break;
            case S_LEN0:
                lenHi = b;
                st = S_LEN1;
                break;
            case S_LEN1: {
                const size_t segLen = ((size_t)lenHi << 8) | b;
                if (segLen < 2) return false;
                skipRem = segLen - 2;
                if (skipRem == 0) st = nextIsScan ? S_SCAN : S_MRK0;
                else st = S_SKIP;
                break;
            }
            case S_SKIP: {
                const size_t availHere = got - i;
                const size_t take = (skipRem < availHere) ? skipRem : availHere;
                skipRem -= take;
                i += take - 1;
                if (skipRem == 0) st = nextIsScan ? S_SCAN : S_MRK0;
                break;
            }
            case S_SCAN: {
                const uint8_t* hit = (const uint8_t*)memchr(scratch + i, 0xFF, got - i);
                if (!hit) { i = got - 1; break; }
                i = (size_t)(hit - scratch);
                st = S_SCAN_FF;
                break;
            }
            case S_SCAN_FF:
                if (b == 0xFF) break;
                if (b == 0x00 || (b >= 0xD0 && b <= 0xD7)) { st = S_SCAN; break; }
                if (b == 0xD9) {
                    const size_t rem = got - (i + 1);
                    return (rem == 0) || r->pushBack(scratch + i + 1, rem);
                }
                st = S_MRK1;
                goto handle_mrk1;
            }
        }
    }
    return false;
}

// Meldet hoechstens alle 5 s, dass Bilder uebersprungen werden, weil der
// Decoder keinen Puffer freigibt. Im Normalbetrieb kommt das nicht vor: der
// Decoder gibt jeden Puffer direkt nach dem Dekodieren zurueck.
static void logNoFreeSlot() {
    static uint32_t lastLog = 0;
    const uint32_t now = millis();
    if (lastLog != 0 && now - lastLog < 5000) return;
    lastLog = now;
    Serial.println("[Video] Decoder nimmt keine Bilder ab - Bild uebersprungen, Verbindung bleibt.");
}

// Plausibilitaet UND wahre Bildlaenge.
//
// Die Content-Length der Kamera ist NICHT die Laenge des JPEG: hinter dem
// EOI-Marker (FF D9) folgen noch Zeilenumbrueche und der Anfang der naechsten
// Multipart-Grenze. Wer ein Bild deshalb daran erkennen will, dass die letzten
// beiden Bytes FF D9 sind, verwirft jedes einzelne Bild - lautlos, ohne
// Logzeile. Sichtbar wird das nur als "Keine Bilder mehr", also als
// Netzwerkproblem, das keines ist. Genau dieser Fehler hat den ersten Anlauf
// des Umbaus lahmgelegt; der Vorgaengercode hat den Marker immer rueckwaerts
// gesucht.
//
// Rueckgabe: Laenge bis einschliesslich EOI, oder 0 wenn es kein JPEG ist.
static size_t jpegLength(const uint8_t* b, size_t len) {
    if (len < 512 || b[0] != 0xFF || b[1] != 0xD8) return 0;

    // Rueckwaerts: im Normalfall steht der Marker in den letzten Bytes, die
    // Schleife bricht also sofort ab.
    for (size_t i = len - 1; i >= 1; i--) {
        if (b[i] == 0xD9 && b[i - 1] == 0xFF) return i + 1;
    }
    return 0;
}

// ------------------------------------------------------------------------------
// Diagnose: was steckt wirklich in einem Block?
// ------------------------------------------------------------------------------
// Die Profilzeile meldet in JEDER Auflaesung 80 KB je Bild - bei 320x240
// genauso wie bei 1280x720. Das kann nicht beides stimmen: ein JPEG mit
// 320x240 bei Qualitaet 50 wiegt rund 10 KB. Der Wert stammt aus der
// Content-Length der Kamera, und fuer die gibt es genau zwei Erklaerungen:
//
//   (a) Die Kamera sendet wirklich 81920 Bytes je Bild und fuellt den Rest
//       hinter dem EOI-Marker mit Nullen auf. Dann kostet jedes angezeigte
//       Bild 80 KB Leitung, unabhaengig von Aufloesung und Qualitaet - und
//       die Bildrate haengt einzig am Durchsatz.
//
//   (b) Die Content-Length luegt und die Kamera schickt kurze Bilder dicht
//       hintereinander. Dann verschlucken wir mit einem 81920-Byte-Lesen
//       mehrere Bilder auf einmal, zeigen davon nur das letzte an und
//       verschenken den Rest. Die Bildrate waere dann sofort um den Faktor
//       der verschluckten Bilder hoeher zu haben.
//
// Zwischen (a) und (b) entscheidet genau eine Beobachtung: wie viele
// SOI-Marker (FF D8) stehen in dem Block? Einer bedeutet (a), mehrere
// bedeuten (b). Dazu der Fuellanteil hinter dem EOI.
//
// Kostet einen Durchlauf ueber 80 KB - deshalb hoechstens alle 5 Sekunden.
#if VIDEO_PROFILE
static void diagFrame(const uint8_t* b, size_t len, size_t jlen) {
    static uint32_t lastLog = 0;
    const uint32_t now = millis();
    if (now - lastLog < 5000) return;
    lastLog = now;

    // SOI-Marker zaehlen. Wortweise waere schneller, aber der Marker darf an
    // ungerader Adresse stehen - und einmal alle 5 s ist das gleichgueltig.
    uint32_t soi = 0;
    for (size_t i = 0; i + 1 < len; i++) {
        if (b[i] == 0xFF && b[i + 1] == 0xD8) soi++;
    }

    // Wie viel vom Schwanz hinter dem EOI ist Fuellmaterial (Null)?
    uint32_t zeros = 0;
    for (size_t i = jlen; i < len; i++) {
        if (b[i] == 0x00) zeros++;
    }

    Serial.printf("[VideoDiag] Content-Length %u | echtes JPEG %u | SOI im Block %lu | "
                  "Schwanz %u Bytes, davon %lu Null\n",
                  (unsigned)len, (unsigned)jlen, (unsigned long)soi,
                  (unsigned)(len - jlen), (unsigned long)zeros);
}
#endif

// Ein verworfenes Bild darf nie stumm bleiben - siehe oben, das kostet sonst
// einen Abend Fehlersuche. Hoechstens alle 5 s, damit die Konsole nutzbar
// bleibt.
static void logBadFrame(const uint8_t* b, size_t len) {
    static uint32_t lastLog = 0;
    const uint32_t now = millis();
    if (now - lastLog < 5000) return;
    lastLog = now;

    Serial.printf("[Video] Bild verworfen: %u Bytes, Anfang %02X %02X, Ende %02X %02X\n",
                  (unsigned)len, b[0], b[1],
                  (len >= 2) ? b[len - 2] : 0, (len >= 1) ? b[len - 1] : 0);
}

// ==============================================================================
// Netzwerk-Task
// ==============================================================================
// ------------------------------------------------------------------------------
// Einzelabruf (Messaufbau 13.12.2026, siehe VideoFrameFetch.h)
// ------------------------------------------------------------------------------
// Holt Bild um Bild mit je einer eigenen Anfrage, solange der Einzelabruf
// gewaehlt ist. Slots, Warteschlangen und Messwerte sind dieselben wie beim
// Strom - der Decoder merkt keinen Unterschied.
//
// Messwerte in [VideoProf]: "Warten" = Verbinden bis zum ersten Bildbyte,
// "Empfang" = erstes Bildbyte bis Endmarke, "KB/Bild" = alles, was je Bild
// vom Socket kam (Kopfzeilen, Bild und mitgelesene Fuellbytes).
//
// Rueckgabe: true, wenn das Ende gewollt war (Umschalten, Stopp, WLAN weg);
// false, wenn die Kamera nicht mehr antwortet - der Aufrufer meldet sich dann
// neu an. backoff wird mit dem ersten gelungenen Bild zurueckgesetzt.
static bool runSingleFrameSession(uint32_t& backoff, const CameraProfile& prof, uint32_t profGen) {
    // So viele Fehlschlaege in Folge gelten als "Kamera antwortet nicht mehr".
    static const uint8_t  MAX_FAILURES_IN_ROW  = 3;
    static const uint32_t FAILURE_PAUSE_MS     = 200;
    static const uint32_t HTTP500_PAUSE_MS     = 500;
    // Zeigt niemand ein Bild, wird gar nichts geholt. Beim Strom laeuft der
    // Empfang in dieser Zeit weiter; hier kostet das Warten keine Funkzeit.
    static const uint32_t NO_OUTPUT_POLL_MS    = 50;
    static const uint32_t PACE_SLICE_MS        = 20;
    // ~30 fps Obergrenze in der Baby-Ansicht gegen unnoetige Mehrfachabrufe
    // desselben Kamerabildes (wird durch camSpeed weiter gedrosselt).
    static const uint32_t BABY_MIN_INTERVAL_MS = 33;

    const bool isBabyCam  = (prof.type == CameraType::BabyCam);
    s_streamingPipThrottle = false;
    const char* uuidHdr   = isBabyCam ? camUuid.c_str() : "";
    auto stayInSession = [&]() -> bool {
        if (!s_running || s_profileGen != profGen || WiFi.status() != WL_CONNECTED) return false;
        return !isBabyCam || (s_fetchMode == VideoFetchMode::SingleFrame);
    };

    static HttpUrlParts target;
    target = {};
    int         targetQuality = -1;            // camQuality, fuer die target gebaut wurde
    bool        targetBuilt   = false;
    bool        targetCustom  = useCustomUrls; // Expertenmodus bei Zielbau
    uint8_t     failures      = 0;
    VideoOutput lastOut       = VideoOutput::None;
    uint32_t    lastFetchStartMs = 0;
    bool        haveLastFetch    = false;

    Serial.printf("[Video] Einzelabruf laeuft (%s).\n",
                  (isBabyCam && !useCustomUrls && (prof.babyIp[0] || streamIp.length() > 0))
                      ? "/api-stream/v1/photo"
                      : (isBabyCam ? "je Bild eine Anfrage" : "HTTP Snapshot"));

    while (stayInSession()) {
        if (s_output == VideoOutput::None) {
            lastOut       = VideoOutput::None;
            haveLastFetch = false;
            const uint32_t deadline = millis() + NO_OUTPUT_POLL_MS;
            while (stayInSession() &&
                   s_output == VideoOutput::None && !deadlineReached(deadline)) {
                vTaskDelay(pdMS_TO_TICKS(PACE_SLICE_MS));
            }
            continue;
        }

        if (isBabyCam && isFetchHeld()) {
            // Waehrend eines Aufloesungswechsels nicht abrufen; danach sofort
            // ein frisches Bild holen.
            haveLastFetch = false;
            vTaskDelay(pdMS_TO_TICKS(PACE_SLICE_MS));
            continue;
        }

        const VideoOutput curOut = s_output;
        if (curOut != lastOut) {
            // Beim Wechsel in ein Ziel (z.B. None/BabyView <-> Pip) sofort ein
            // aktuelles Bild holen statt auf ein altes Intervall zu warten.
            lastOut       = curOut;
            haveLastFetch = false;
        }

        // Quellseitiges Pacing vor Slot-Belegung und Zeitmessung (damit [VideoProf]
        // die Wartezeit nicht als Download zaehlt und kein Slot blockiert wird).
        if (haveLastFetch) {
            uint32_t targetIntervalMs = BABY_MIN_INTERVAL_MS;
            if (!isBabyCam) {
                const uint8_t snapFps = (prof.snapshotMaxFps < 1) ? 1 : ((prof.snapshotMaxFps > 20) ? 20 : prof.snapshotMaxFps);
                targetIntervalMs = 1000UL / snapFps;
                if (curOut == VideoOutput::Pip && s_pipIntervalMs > targetIntervalMs) {
                    targetIntervalMs = s_pipIntervalMs;
                }
            } else if (curOut == VideoOutput::Pip) {
                targetIntervalMs = s_pipIntervalMs;
            } else if (camSpeed > 0) {
                const uint32_t ecoMs = (uint32_t)camSpeed * 10UL;
                if (ecoMs > targetIntervalMs) targetIntervalMs = ecoMs;
            }
            const uint32_t nextFetchMs = lastFetchStartMs + targetIntervalMs;
            while (stayInSession() &&
                   s_output == curOut && !(isBabyCam && isFetchHeld()) &&
                   (int32_t)(nextFetchMs - millis()) > 0) {
                const uint32_t rem = (uint32_t)(nextFetchMs - millis());
                const uint32_t step = (rem > PACE_SLICE_MS) ? PACE_SLICE_MS : rem;
                const TickType_t ticks = pdMS_TO_TICKS(step);
                vTaskDelay(ticks > 0 ? ticks : 1);
            }
            if (!stayInSession()) break;
            if (s_output != curOut || (isBabyCam && isFetchHeld())) continue;
        }

        // BabyCam-URL haengt an camQuality; Fremd-Snapshot baut die URL einmalig.
        if (!targetBuilt || (isBabyCam && (targetQuality != camQuality || targetCustom != useCustomUrls))) {
            targetBuilt   = true;
            targetQuality = camQuality;
            targetCustom  = useCustomUrls;
            const String url = singleFrameUrlForProfile(prof);
            if (!HttpUrl_Split(url.c_str(), &target)) {
                if (isBabyCam) {
                    Serial.printf("[Video] Einzelabruf mit dieser Adresse nicht moeglich (%s) - zurueck zum Strom.\n",
                                  url.c_str());
                    s_fetchMode = VideoFetchMode::Stream;
                    return true;
                }
                Serial.printf("[Video] Snapshot-Adresse ungueltig (%s).\n", url.c_str());
                return false;
            }
        }

        // Freien Slot holen - Rueckstaufuehrung wie beim Strom.
        uint8_t slot;
        if (xQueueReceive(s_freeQ, &slot, pdMS_TO_TICKS(1000)) != pdTRUE) {
            statInc(s_statDropped);
            logNoFreeSlot();
            continue;
        }

        size_t cap = 0;
        uint8_t* buf = VideoDecoder_GetInputBuffer(slot, &cap);
        if (!buf) {
            xQueueSend(s_freeQ, &slot, 0);
            statInc(s_statDropped);
            if (!waitInterruptible(FAILURE_PAUSE_MS, profGen)) break;
            continue;
        }

        lastFetchStartMs = millis();
        haveLastFetch    = true;
        const uint32_t t0 = micros();
        VideoFetchResult res;
        const VideoFetchStatus st = VideoFrameFetch_Get(target, uuidHdr, buf, cap,
                                                        STREAM_STALL_MS, &s_running, &res,
                                                        prof.authUser, prof.authPass);
        if (!stayInSession()) {
            xQueueSend(s_freeQ, &slot, 0);
            break;
        }
        if (st != VideoFetchStatus::Ok) {
            xQueueSend(s_freeQ, &slot, 0);
            if (st == VideoFetchStatus::Aborted) break;

            statInc(s_statDropped);
            Serial.printf("[Video] Einzelabruf: %s (HTTP %d, %u Bytes empfangen).\n",
                          VideoFrameFetch_StatusText(st), res.httpStatus, (unsigned)res.receivedBytes);
            if (++failures >= MAX_FAILURES_IN_ROW) return false;
            const uint32_t pauseMs = (res.httpStatus == 500) ? HTTP500_PAUSE_MS : FAILURE_PAUSE_MS;
            if (!waitInterruptible(pauseMs, profGen)) break;
            continue;
        }
        failures = 0;
        backoff  = RECONNECT_MIN_MS;   // die Kamera antwortet

        s_statWaitUs     += res.waitUs;
        s_statRecvUs     += res.recvUs;
        s_statDownloadUs += (micros() - t0);
        s_statBytes      += (uint32_t)res.receivedBytes;

        FrameRef ref = { slot, (uint32_t)res.jpegBytes };
        if (xQueueSend(s_fullQ, &ref, pdMS_TO_TICKS(200)) != pdTRUE) {
            xQueueSend(s_freeQ, &slot, 0);
            statInc(s_statDropped);
        }
    }
    return true;
}

// ------------------------------------------------------------------------------
// Task: WLAN abwarten, Kamera suchen, anmelden, Bilder holen (Strom oder einzeln)
// ------------------------------------------------------------------------------
static void videoNetTask(void*) {
    uint32_t backoff = RECONNECT_MIN_MS;

    while (s_running) {
        const uint32_t profGen = s_profileGen;
        static CameraProfile prof;
        prof = {};
        CameraProfiles_GetActiveCopy(&prof);

        if (WiFi.status() != WL_CONNECTED) {
            setStatus(tr(StrId::VidWaitWlan));
            if (!waitInterruptible(500, profGen)) {
                if (s_running && s_profileGen != profGen) continue;
                break;
            }
            continue;
        }

        const bool isBabyCam = (prof.type == CameraType::BabyCam);
        const String url = streamUrlForProfile(prof);

        if (!isBabyCam) {
            camBatteryPercent = -1;
            s_actualW = 0;
            s_actualH = 0;

            if (HttpUrl_IsHttps(url.c_str())) {
                setStatus(tr(StrId::VidHttpsNotSupported));
                waitInterruptible(1500, profGen);
                continue;
            }

            if (prof.type == CameraType::HttpSnapshot) {
                setStatus(tr(StrId::VidConnecting));
                if (!runSingleFrameSession(backoff, prof, profGen) && s_running && s_profileGen == profGen) {
                    setStatus(tr(StrId::VidConnLostRetry));
                    waitInterruptible(backoff, profGen);
                    backoff = (backoff * 2 > RECONNECT_MAX_MS) ? RECONNECT_MAX_MS : backoff * 2;
                }
                continue;
            }
        } else {
            // --- Verbindungsaufbau (BabyCam App-API) ------------------------------
            setStatus(tr(StrId::VidSearchCam));
            if (!camPing()) {
                if (!s_running || s_profileGen != profGen) continue;
                setStatus(tr(StrId::VidCamUnreachable));
                waitInterruptible(backoff, profGen);
                backoff = (backoff * 2 > RECONNECT_MAX_MS) ? RECONNECT_MAX_MS : backoff * 2;
                continue;
            }

            if (!s_running || s_profileGen != profGen) continue;

            setStatus(tr(StrId::VidLoggingIn));
            if (!camLogin()) {
                if (!s_running || s_profileGen != profGen) continue;
                setStatus(tr(StrId::VidLoginRejected));
                waitInterruptible(backoff, profGen);
                backoff = (backoff * 2 > RECONNECT_MAX_MS) ? RECONNECT_MAX_MS : backoff * 2;
                continue;
            }

            camReadActualResolution();
            if (!s_running || s_profileGen != profGen) continue;

            BabyCamApi_SetSpeed(camSpeed);
            BabyCamApi_SetQuality(camQuality);

            // --- Einzelabruf statt Strom (Messaufbau, siehe VideoFrameFetch.h) ----
            if (s_fetchMode == VideoFetchMode::SingleFrame) {
                setStatus(tr(StrId::VidConnecting));
                if (!runSingleFrameSession(backoff, prof, profGen) && s_running && s_profileGen == profGen) {
                    setStatus(tr(StrId::VidConnLostRetry));
                    waitInterruptible(backoff, profGen);
                    backoff = (backoff * 2 > RECONNECT_MAX_MS) ? RECONNECT_MAX_MS : backoff * 2;
                }
                continue;
            }
        }

        // --- Stream oeffnen (BabyCam-MJPEG oder HttpMjpeg) --------------------
        setStatus(tr(StrId::VidConnecting));

        static HttpUrlParts parts;
        parts = {};
        if (!HttpUrl_Split(url.c_str(), &parts)) {
            setStatus(tr(StrId::VidStreamUnavailable));
            waitInterruptible(backoff, profGen);
            backoff = (backoff * 2 > RECONNECT_MAX_MS) ? RECONNECT_MAX_MS : backoff * 2;
            continue;
        }
        const String cleanUrl = String("http://") + parts.host + ":" + String(parts.port) + parts.path;

        HTTPClient http;
        if (!isBabyCam) http.useHTTP10(true);
        http.setReuse(false);
        http.setTimeout(HTTP_STREAM_TIMEOUT_MS);
        http.setConnectTimeout(HTTP_STREAM_TIMEOUT_MS);

        if (!http.begin(cleanUrl)) {
            http.end();
            waitInterruptible(backoff, profGen);
            continue;
        }
        if (isBabyCam) {
            http.addHeader("uuid", camUuid);
            http.addHeader("versionApp", "2.48");
        }
        const char* effUser = prof.authUser[0] ? prof.authUser : parts.user;
        const char* effPass = prof.authUser[0] ? prof.authPass : parts.pass;
        if (effUser[0]) {
            http.setAuthorization(effUser, effPass);
        }

        const int code = http.GET();
        if (code != HTTP_CODE_OK) {
            Serial.printf("[Video] Stream-GET fehlgeschlagen: %d\n", code);
            setStatus(tr(StrId::VidStreamUnavailable));
            http.end();
            waitInterruptible(backoff, profGen);
            backoff = (backoff * 2 > RECONNECT_MAX_MS) ? RECONNECT_MAX_MS : backoff * 2;
            continue;
        }

        WiFiClient* stream = http.getStreamPtr();
        if (!stream) {
            http.end();
            waitInterruptible(backoff, profGen);
            continue;
        }

        stream->setNoDelay(true);
        stream->setTimeout(STREAM_READ_TIMEOUT_S);   // Sekunden!

        {
            const int fd = stream->fd();
            if (fd >= 0) {
                const int on = 1, idle = 5, intvl = 2, cnt = 3;
                setsockopt(fd, SOL_SOCKET,  SO_KEEPALIVE,  &on,    sizeof(on));
                setsockopt(fd, IPPROTO_TCP, TCP_KEEPIDLE,  &idle,  sizeof(idle));
                setsockopt(fd, IPPROTO_TCP, TCP_KEEPINTVL, &intvl, sizeof(intvl));
                setsockopt(fd, IPPROTO_TCP, TCP_KEEPCNT,   &cnt,   sizeof(cnt));
            }
        }

        backoff = RECONNECT_MIN_MS;   // Verbindung steht
        s_streamingPipThrottle = true;
        Serial.printf("[Video] Stream laeuft (%s).\n", prof.name);

        // --- Bilder lesen (mit oder ohne Content-Length) ----------------------
        static BufferedStreamReader reader;
        reader.reset(stream);
        uint32_t lastFrameMs = millis();

        while (s_running && s_profileGen == profGen &&
               (stream->connected() || reader.buffered() > 0) &&
               (!isBabyCam || s_fetchMode == VideoFetchMode::Stream)) {
            if (millis() - lastFrameMs > STREAM_STALL_MS) {
                Serial.println("[Video] Keine Bilder mehr - Verbindung wird erneuert.");
                break;
            }

            const uint32_t t0 = micros();
            const uint32_t deadline = millis() + STREAM_STALL_MS;

            const uint32_t tWait = micros();
            bool haveContentLength = false;
            const int len = readFrameHeader(&reader, &haveContentLength, deadline, profGen);
            s_statWaitUs += (micros() - tWait);
            if (len < 0) break;

            if (haveContentLength && len > (int)VIDEO_MAX_JPEG_BYTES) {
                Serial.printf("[Video] Unplausible Blocklaenge %d - Verbindung wird erneuert.\n", len);
                statInc(s_statDropped);
                break;
            }

            if (haveContentLength && len > CAM_BLOCK_NORMAL) {
                static uint32_t lastBigLog = 0;
                const uint32_t nowMs = millis();
                if (lastBigLog == 0 || nowMs - lastBigLog > 60000) {
                    lastBigLog = nowMs;
                    Serial.printf("[Video] Kamera sendet %d-Byte-Bloecke statt %d - "
                                  "Bildrate sinkt entsprechend.\n", len, CAM_BLOCK_NORMAL);
                }
            }

            if (s_output == VideoOutput::None) {
                const bool skipped = haveContentLength
                    ? skipFrameBody(&reader, (size_t)len, deadline, profGen)
                    : skipFrameUntilEoi(&reader, deadline, profGen);
                if (!skipped) break;
                lastFrameMs = millis();   // der Strom lebt (Stall-Frist)
                continue;
            }

            uint8_t slot;
            if (xQueueReceive(s_freeQ, &slot, pdMS_TO_TICKS(1000)) != pdTRUE) {
                statInc(s_statDropped);
                logNoFreeSlot();
                const bool skipped = haveContentLength
                    ? skipFrameBody(&reader, (size_t)len, deadline, profGen)
                    : skipFrameUntilEoi(&reader, deadline, profGen);
                if (!skipped) break;
                lastFrameMs = millis();
                continue;
            }

            size_t cap = 0;
            uint8_t* buf = VideoDecoder_GetInputBuffer(slot, &cap);
            if (!buf || (haveContentLength && (size_t)len > cap)) {
                xQueueSend(s_freeQ, &slot, 0);
                statInc(s_statDropped);
                const bool skipped = haveContentLength
                    ? skipFrameBody(&reader, (size_t)len, deadline, profGen)
                    : skipFrameUntilEoi(&reader, deadline, profGen);
                if (!skipped) break;
                lastFrameMs = millis();
                continue;
            }

            size_t jlen = 0;
            size_t rawBytes = 0;
            if (haveContentLength) {
                const uint32_t tRecv = micros();
                const bool bodyOk = readFrameBody(&reader, buf, (size_t)len, deadline, profGen);
                s_statRecvUs += (micros() - tRecv);

                if (!bodyOk) {
                    xQueueSend(s_freeQ, &slot, 0);
                    break;   // Verbindung unbrauchbar
                }

                jlen = jpegLength(buf, (size_t)len);
                rawBytes = (size_t)len;
                if (jlen == 0) {
                    logBadFrame(buf, (size_t)len);
                    xQueueSend(s_freeQ, &slot, 0);
                    statInc(s_statDropped);
                    continue;
                }
#if VIDEO_PROFILE
                diagFrame(buf, (size_t)len, jlen);
#endif
            } else {
                const uint32_t tRecv = micros();
                const FrameEoiResult eoi = readFrameUntilEoi(&reader, buf, cap, &jlen, deadline, profGen);
                s_statRecvUs += (micros() - tRecv);

                if (eoi != FrameEoiResult::Ok) {
                    if (eoi == FrameEoiResult::BadJpeg) logBadFrame(buf, jlen);
                    xQueueSend(s_freeQ, &slot, 0);
                    statInc(s_statDropped);
                    break;   // Ohne Content-Length bei Strukturfehler sauber neu verbinden
                }
                rawBytes = jlen;
            }

            s_statDownloadUs += (micros() - t0);
            s_statBytes      += (uint32_t)rawBytes;
            lastFrameMs = millis();

            FrameRef ref = { slot, (uint32_t)jlen };
            if (xQueueSend(s_fullQ, &ref, pdMS_TO_TICKS(200)) != pdTRUE) {
                xQueueSend(s_freeQ, &slot, 0);
                statInc(s_statDropped);
            }
        }

        http.end();

        // Ein Wechsel zum Einzelabruf oder Profilwechsel ist kein Verbindungsverlust.
        if (s_running && s_profileGen == profGen &&
            (!isBabyCam || s_fetchMode == VideoFetchMode::Stream)) {
            setStatus(tr(StrId::VidConnLostRetry));
            waitInterruptible(backoff, profGen);
        }
    }

    // Die Abmeldung (api_RE.md Schritt 3) erledigt BabyCamApi, sobald die
    // Kamerasitzung insgesamt endet. Hier waere sie falsch: der Heartbeat des
    // API-Tasks meldet uns 8 s spaeter ohnehin wieder an - und vor allem darf
    // das Beenden des Videos das noch laufende Babyphone-Audio nicht kappen.
    Serial.println("[Video] Netzwerk-Task beendet.");
    s_netTask = nullptr;
    vTaskDelete(NULL);
}

// ==============================================================================
// Dekodier- und Anzeige-Task
// ==============================================================================
// ------------------------------------------------------------------------------
// Schneller Bildtransfer ins Panel
// ------------------------------------------------------------------------------
// M5GFX kennt in Panel_FrameBufferBase::writeImage() genau einen schnellen Weg:
// ist `no_convert` gesetzt, kopiert es zeilenweise per memcpy. Andernfalls geht
// JEDES Pixel einzeln ueber einen Funktionszeiger - bei 1280x720 sind das
// 921600 Aufrufe je Bild. Genau das sieht man auf dem Schirm als Zeilenlauf von
// links nach rechts.
//
// Der uebliche Aufruf `pushImage(x, y, w, h, (uint16_t*)daten)` kommt auf
// diesen Weg NIE:
//   * `create_pc(const uint16_t*)` deutet die Daten ohne `setSwapBytes(true)`
//     als `swap565_t` - das Panel will aber `rgb565_nonswapped`,
//   * und `create_pc<T>()` setzt `no_convert` fuer 16-Bit-Typen zusaetzlich
//     ausdruecklich auf false, weil `pushImage` auch skalieren koennen muss.
//
// Deshalb bauen wir den Kopierauftrag selbst: Quelle und Ziel sind beide
// natives RGB565, also darf memcpy laufen.
#if VIDEO_USE_PPA
// Der PPA dreht und skaliert per DMA direkt in den DSI-Framebuffer und ist
// damit der einzige Weg, der die Panel-Rotation nicht Pixel fuer Pixel
// bezahlen muss.
//
// Bewusst OHNE startWrite()/endWrite() darum herum (Hebel 1, siehe 2.8): der
// PPA braucht M5GFX' Schreibtransaktion nicht, und die Klammer machte das
// Display frueher zu einem zweiten DMA2D-Nutzer in derselben Runde.
static lgfx::PPASrm* s_ppa = nullptr;

// ------------------------------------------------------------------------------
// Geometrie eines PPA-Auftrags
// ------------------------------------------------------------------------------
// Ausschnitt, Faktor und Zielgroesse kommen aus PpaGeometry: Der PPA skaliert
// in Schritten von 1/16 (abgerundet - das Bild wird nie groesser als sein
// Feld), und am Bildrand soll keine winzige Rest-Kachel entstehen - an einer
// solchen kann ein Auftrag haengen bleiben (PpaGeometry.h, Befund 15.11.2026).
//
// Gerechnet wird nur, wenn sich Bild oder Feld aendern. Je Ausgabeweg ein
// eigener Merker, weil Vollbild und Overlay verschiedene Felder haben.
struct PpaFitCache {
    uint16_t srcW = 0, srcH = 0, boxW = 0, boxH = 0;
    PpaFit   fit;
};

// Fuer den HangGuard-Bericht (hangContext): der letzte PPA-Auftrag.
static volatile uint16_t s_hangPpaOutW = 0, s_hangPpaOutH = 0;
static volatile uint32_t s_hangPpaTailBits = 0;

static const PpaFit& ppaFitFor(PpaFitCache& cache, const char* target,
                               const DecodedFrame& f, int boxW, int boxH) {
    if (cache.srcW != f.width || cache.srcH != f.height ||
        cache.boxW != (uint16_t)boxW || cache.boxH != (uint16_t)boxH) {
        cache.srcW = f.width;
        cache.srcH = f.height;
        cache.boxW = (uint16_t)boxW;
        cache.boxH = (uint16_t)boxH;
        cache.fit  = PpaGeometry_Fit(f.width, f.height, (uint16_t)boxW, (uint16_t)boxH,
                                     VIDEO_PPA_SAFE_FIT != 0);

        // Neue Geometrie einmal melden - hoechstens alle 2 s, damit das
        // Ziehen am Overlay-Rahmen die Konsole nicht flutet.
        static uint32_t lastLog = 0;
        const uint32_t now = millis();
        const PpaFit& fit = cache.fit;
        if (fit.valid && (lastLog == 0 || now - lastLog > 2000)) {
            lastLog = now;
            Serial.printf("[Video] PPA %s: %ux%u -> Ausschnitt %ux%u, Faktor %u/16, Ziel %ux%u, "
                          "Rest-Kachel %lu Bit%s\n",
                          target, (unsigned)f.width, (unsigned)f.height,
                          (unsigned)fit.srcW, (unsigned)fit.srcH, (unsigned)fit.scale16,
                          (unsigned)fit.outW, (unsigned)fit.outH, (unsigned long)fit.tailBits,
                          fit.adjusted ? " (angepasst)"
                                       : (fit.tailBits < PPA_SAFE_TAIL_BITS ? " (klein!)" : ""));
        }
    }
    return cache.fit;
}

// Uebergibt den Auftrag. Zielposition in Querformat-Koordinaten (dstX, dstY).
//
// Ausschnitt: LGFX_PPA beschreibt ihn ueber Anfang (src_x, src_y) und Ende
// (src_w, src_h) - die Blockgroesse ist die Differenz, und src_w gilt zugleich
// als Zeilenlaenge des Puffers. Deshalb bleibt src_w die volle Bildbreite.
//
// Zielposition: LGFX_PPA rechnet die Querformat-Koordinaten bei gedrehtem
// Panel nur durch VERTAUSCHEN von x und y in den hochkant liegenden
// Bildspeicher um - die Spiegelung der y-Achse fehlt. Ohne Ausgleich landete
// ein Bild fuer unten rechts oben rechts (gemessen am Geraet). Den Ausgleich
// rechnet DisplayOrientation_PpaPos fuer beide Lagen des Displays.
static void ppaPush(const DecodedFrame& f, const PpaFit& fit, int dstX, int dstY) {
    int ppaX = 0, ppaY = 0;
    DisplayOrientation_PpaPos(dstX, dstY, (int)fit.outW, (int)fit.outH, &ppaX, &ppaY);
    if (ppaX < 0 || ppaY < 0) return;

    s_hangPpaOutW     = fit.outW;
    s_hangPpaOutH     = fit.outH;
    s_hangPpaTailBits = fit.tailBits;

    const float z = (float)fit.scale16 / 16.0f;   // Sechzehntel: exakt darstellbar
    s_ppa->pushImageSRM(ppaX, ppaY, fit.srcX, fit.srcY, 0, z, z,
                        f.width, (uint32_t)fit.srcY + fit.srcH, (uint16_t*)f.pixels);
}

// Vollbild: so gross wie moeglich, Seitenverhaeltnis erhalten, mittig. Die
// Raender bleiben schwarz (renderFrame loescht den Schirm beim Eintritt).
static void pushFramePPA(const DecodedFrame& f) {
    if (!s_ppa) s_ppa = new lgfx::PPASrm(&M5.Display, false);
    if (!s_ppa) return;

    static PpaFitCache cache;
    const PpaFit& fit = ppaFitFor(cache, "Vollbild", f, PANEL_W, PANEL_H);
    if (!fit.valid) return;

    ppaPush(f, fit, (PANEL_W - (int)fit.outW) / 2, (PANEL_H - (int)fit.outH) / 2);
}

// Video-Overlay: das Bild in das Zielrechteck einpassen.
//
// Was das Bild kleiner bleibt als das Rechteck, wird schwarz gefuellt: LVGL
// zeichnet in dieser Flaeche nicht (Lvgl_SetReservedArea), dort stuende sonst
// Altes.
static void pushFramePip(const DecodedFrame& f, const PipRect& r) {
    if (!s_ppa) s_ppa = new lgfx::PPASrm(&M5.Display, false);
    if (!s_ppa) return;

    static PpaFitCache cache;
    const PpaFit& fit = ppaFitFor(cache, "Overlay", f, r.w, r.h);
    if (!fit.valid) return;   // Rechteck kleiner als 1/16 des Bildes - unsinnig

    const int dw = (int)fit.outW;
    const int dh = (int)fit.outH;
    const int dx = r.x + (r.w - dw) / 2;
    const int dy = r.y + (r.h - dh) / 2;

    // Raender (nur wenn das Seitenverhaeltnis nicht genau passt)
    if (dy > r.y)              M5.Display.fillRect(r.x, r.y, r.w, dy - r.y, TFT_BLACK);
    if (dy + dh < r.y + r.h)   M5.Display.fillRect(r.x, dy + dh, r.w, r.y + r.h - (dy + dh), TFT_BLACK);
    if (dx > r.x)              M5.Display.fillRect(r.x, dy, dx - r.x, dh, TFT_BLACK);
    if (dx + dw < r.x + r.w)   M5.Display.fillRect(dx + dw, dy, r.x + r.w - (dx + dw), dh, TFT_BLACK);

    ppaPush(f, fit, dx, dy);
}
#endif

// PPASrm merkt sich die Drehung beim Anlegen: nach einer Drehung neu anlegen (beim naechsten
// Bild). Es arbeitet blockierend und nur unter der LVGL-Sperre, ist hier also in Ruhe.
void VideoLogic_OnDisplayTurned() {
#if VIDEO_USE_PPA
    delete s_ppa;
    s_ppa = nullptr;
#endif
}

static void pushFrameFast(int x, int y, int w, int h, const uint8_t* pixels) {
    lgfx::pixelcopy_t pc(pixels,
                         lgfx::color_depth_t::rgb565_nonswapped,   // Ziel: DSI-Framebuffer
                         lgfx::color_depth_t::rgb565_nonswapped,   // Quelle: JPEG-Decoder
                         false);
    pc.no_convert = true;
    M5.Display.pushImage(x, y, w, h, &pc);
}

// V-02: M5.Display wird von zwei Tasks bespielt - vom LVGL-Flush und von hier.
// Beide gehen ueber denselben MIPI-DSI-Bus. Ohne Serialisierung koennen sich
// zwei Transfers ueberlappen; sichtbar wird das als Flackern oder versetzte
// Bildhaelften. Der LVGL-Lock ist bereits die Klammer um jeden Displayzugriff
// der Oberflaeche, also nutzen wir ihn auch hier.
//
// Bewusst NICHT unter dem Lock: die Dekodierung. Sie dauert ~12 ms und wuerde
// die Oberflaeche in genau dem Mass ausbremsen (siehe 2.18, Hebel 2).
// Overlay-Zweig von renderFrame(). Rechteck und Ziel werden unter der Sperre
// gelesen: blendet die Oberflaeche das Overlay gerade aus (Dialog, Alarm),
// darf kein Bild mehr ueber sie gemalt werden.
// Rueckgabe: true, wenn das Bild gezeichnet wurde.
static bool renderPip(const DecodedFrame& f) {
#if VIDEO_USE_PPA
    const uint32_t tLock = micros();
    HangGuard_Activity(HangSlot::VideoDecoder, "LVGL-Sperre (Overlay)");
    if (!lvgl_port_lock(100)) {
        s_statLockUs += (micros() - tLock);
        return false;
    }
    s_statLockUs += (micros() - tLock);

    bool shown = false;
    const PipRect r = s_pipRect;
    if (s_output == VideoOutput::Pip && r.w > 0 && r.h > 0) {
        shown = true;
        const uint32_t tPush = micros();
        HangGuard_Activity(HangSlot::VideoDecoder, "PPA (Overlay)");
        pushFramePip(f, r);
        s_statPushUs += (micros() - tPush);
        const uint32_t now = millis();
        s_pipLastFrameMs = now ? now : 1;   // 0 bedeutet "noch nie"
    }
    lvgl_port_unlock();
    return shown;
#else
    // Ohne PPA gibt es kein Overlay: der Weg ueber M5GFX ist auf dem
    // gedrehten Panel zu langsam (siehe VIDEO_USE_PPA in DebugFlags.h).
    (void)f;
    return false;
#endif
}

// Fuehrt den Zaehler fuer VideoLogic_GetTestPatternFrames(). Nach jedem Bild
// im Decoder-Task rufen: `pattern` sagt, ob es ein Testbild war, `shown`, ob
// der Anzeigeweg es angenommen hat (verworfene Bilder zaehlen nicht - von
// ihnen steht nichts auf dem Schirm). Ein Kamerabild oder ein Wechsel von
// Ausgabeweg oder Vollbild beginnt die Zaehlung neu; das Bild des Wechsels
// selbst zaehlt nicht mit, weil offen ist, auf welchem Weg es gezeichnet wurde.
static void noteTestPatternFrame(bool pattern, bool shown) {
    static VideoOutput lastOutput = VideoOutput::None;
    static bool        lastFs     = false;

    if (!shown) return;

    const VideoOutput output = s_output;
    const bool        fs     = vidFSMode;
    if (!pattern || output != lastOutput || fs != lastFs) s_testPatternFrames = 0;
    else                                                  s_testPatternFrames = s_testPatternFrames + 1;
    lastOutput = output;
    lastFs     = fs;
}

// Stellt im Testbild-Betrieb das anzuzeigende Bild bereit - OHNE das Kamerabild
// zu dekodieren: aus dem JPEG werden nur Breite und Hoehe gelesen, damit die
// Oberflaeche dieselbe Geometrie bekommt wie im Betrieb.
//
// Warum nicht dekodieren und uebermalen (erster Versuch, 14.12.2026): Verwirft
// der Anzeigeweg Bilder, dekodiert der Decoder irgendwann in den Puffer, den
// LVGL noch anzeigt. LVGL las ihn, waehrend das Uebermalen erst halb durch war -
// im Bildschirmfoto stand ein Streifen Kamerabild. Hier gibt es keinen Puffer
// mehr, in dem Kamerapixel stehen koennten.
// swapBytes: Byte-Reihenfolge fuer den Anzeigeweg, siehe VideoTestPattern.h.
static bool makeTestPatternFrame(const uint8_t* jpeg, size_t len, bool swapBytes, DecodedFrame* out) {
    uint16_t w = 0, h = 0;
    if (!s_patternBuf || !VideoDecoder_Probe(jpeg, len, &w, &h)) return false;
    if ((size_t)w * h > (size_t)VIDEO_MAX_WIDTH * VIDEO_MAX_HEIGHT) return false;

    // Das Bild steht fest und wird nur bei anderer Groesse oder anderem
    // Anzeigeweg (Wechsel Fenster/Vollbild) neu gemalt. Das
    // ganze Bild je Bild neu zu fuellen waere reine Rechenzeit (ueber 150 ms bei
    // 1280x720) in einem Task, der Vorrang vor der Hauptschleife hat - die kam
    // dann nicht mehr an die LVGL-Sperre, HangGuard hat neu gestartet (14.12.2026).
    if (w != s_patternW || h != s_patternH || swapBytes != s_patternSwapped) {
        VideoTestPattern_Fill(s_patternBuf, w, h, swapBytes);
        s_patternW        = w;
        s_patternH        = h;
        s_patternSwapped  = swapBytes;
        s_patternOverlaid = false;
    }
    // Die Einblendung des Vollbilds (VideoOverlay, ohne Hintergrund) steht vom
    // letzten Bild noch im Puffer: nur ihren Streifen wiederherstellen, sonst
    // ueberlagern sich die Ziffern.
    if (s_patternOverlaid) {
        VideoTestPattern_FillRows(s_patternBuf, w, h, swapBytes, OVERLAY_MARGIN, OVERLAY_HEIGHT);
        s_patternOverlaid = false;
    }

    out->pixels = (uint8_t*)s_patternBuf;
    out->width  = w;
    out->height = h;
    out->slot   = 0;   // nur der Index der LVGL-Bildbeschreibung (s_imgDsc)
    return true;
}

// Rueckgabe: true, wenn das Bild an die Anzeige ging (gezeichnet oder LVGL
// als Bildquelle uebergeben); false, wenn es verworfen wurde.
static bool renderFrame(const DecodedFrame& f) {
    static bool lastFS = false;

    if (s_output == VideoOutput::Pip) {
        return renderPip(f);
    }

    if (vidFSMode) {
        // Das Zeichnen ins Bild selbst braucht kein Display - es geht in den
        // PSRAM-Puffer. Also vor dem Lock, damit der kurz bleibt.
        if (showFps) {
            const int shownCamBat = CameraProfiles_ActiveCaps().hasBattery ? camBatteryPercent : -1;
            VideoOverlay_Draw((uint16_t*)f.pixels, f.width, f.height,
                              currentFps, shownCamBat, batteryPercent);
        }

        const uint32_t tLock = micros();
        HangGuard_Activity(HangSlot::VideoDecoder, "LVGL-Sperre (Vollbild)");
        if (!lvgl_port_lock(100)) {         // Bild verwerfen statt kollidieren
            s_statLockUs += (micros() - tLock);
            return false;
        }
        s_statLockUs += (micros() - tLock);

        // Unter der Sperre erneut pruefen: zwischen der Abfrage oben und dem
        // Lock kann die Baby-Ansicht verlassen worden sein (z.B. Alarm). Ein
        // Vollbild-Transfer wuerde dann direkt ueber die neue Ansicht malen.
        if (!vidFSMode || s_output != VideoOutput::BabyView) {
            lvgl_port_unlock();
            return false;
        }

        if (!lastFS) {
            M5.Display.clear(TFT_BLACK);
            lastFS = true;
        }

        // Ohne PPA: Originalgroesse, mittig. Liefert die Kamera die
        // Panelaufloesung, fuellt das Bild den Schirm ohnehin genau aus.
        const int x = (PANEL_W - (int)f.width) / 2;
        const int y = (PANEL_H - (int)f.height) / 2;

        const uint32_t tPush = micros();
#if VIDEO_USE_PPA
        (void)x; (void)y;
        HangGuard_Activity(HangSlot::VideoDecoder, "PPA (Vollbild)");
        pushFramePPA(f);
#else
        HangGuard_Activity(HangSlot::VideoDecoder, "M5GFX (Vollbild)");
        pushFrameFast(x < 0 ? 0 : x, y < 0 ? 0 : y, f.width, f.height, f.pixels);
#endif
        s_statPushUs += (micros() - tPush);

        lvgl_port_unlock();
        return true;
    }

    if (lastFS) {
        lastFS = false;
        if (lvgl_port_lock(100)) {
            lv_obj_invalidate(lv_scr_act());
            lvgl_port_unlock();
        }
    }

    const uint32_t tLockW = micros();
    HangGuard_Activity(HangSlot::VideoDecoder, "LVGL-Sperre (Fenster)");
    const bool gotLock = lvgl_port_lock(50);
    s_statLockUs += (micros() - tLockW);

    if (gotLock) {
        const uint32_t tPushW = micros();
        HangGuard_Activity(HangSlot::VideoDecoder, "Bild an LVGL (Fenster)");
        lv_img_dsc_t* d = &s_imgDsc[f.slot];
        d->header.w  = f.width;
        d->header.h  = f.height;
        d->header.cf = LV_IMG_CF_TRUE_COLOR;
        d->data      = f.pixels;
        d->data_size = (uint32_t)f.width * f.height * 2;
        ViewBaby_SetImage(d);
        lvgl_port_unlock();
        s_statPushUs += (micros() - tPushW);
    }
    return gotLock;
}

// Fuer den HangGuard-Bericht (hangContext): welches Bild war in Arbeit?
static volatile uint32_t s_hangJpegBytes = 0;
static volatile uint16_t s_hangLastW = 0, s_hangLastH = 0;

static void videoDecodeTask(void*) {
    // Zwei Fenster: die Bildrate fuer das Overlay soll mitlaufen, die
    // Profilzeile aber nicht die Konsole fluten.
    uint32_t fpsStart      = millis();
    uint32_t fpsFrames     = 0;
    uint32_t profStart     = millis();
    uint32_t profFrames    = 0;

    while (s_running) {
        // Wartet auf ein Bild - das darf dauern (HangGuard: keine Taetigkeit).
        HangGuard_Activity(HangSlot::VideoDecoder, nullptr);

        FrameRef ref;
        if (xQueueReceive(s_fullQ, &ref, pdMS_TO_TICKS(200)) != pdTRUE) {
            // Ohne Abnehmer verwirft schon der Netz-Task die Bilder (Nebenweg
            // dort), hier kommt also nichts an. Die Bildrate gilt dann als 0 -
            // sonst stuende im Overlay oder in der Baby-Ansicht beim
            // Zurueckkehren ein veralteter Wert.
            if (s_output == VideoOutput::None) {
                currentFps = 0;
                fpsStart   = millis();
                fpsFrames  = 0;
            }
            continue;
        }

        // Niemand will ein Bild, aber eines war schon unterwegs (Wechsel der
        // Ausgabe waehrend des Empfangs): Slot zurueck, nicht dekodieren.
        if (s_output == VideoOutput::None) {
            xQueueSend(s_freeQ, &ref.slot, 0);
            currentFps = 0;
            fpsStart   = millis();
            fpsFrames  = 0;
            continue;
        }

        // Latenzmodus: Steht mehr als ein Bild an, ist das aelteste schon
        // ueberholt. Wir geben seinen Slot zurueck und nehmen das neueste -
        // das kostet Bilder, aber die Anzeige haengt der Realitaet nicht
        // hinterher. Ohne das waechst der Rueckstand, solange der Zulieferer
        // schneller ist als die Anzeige.
        if (videoLowLatency) {
            FrameRef newer;
            while (xQueueReceive(s_fullQ, &newer, 0) == pdTRUE) {
                xQueueSend(s_freeQ, &ref.slot, 0);
                statInc(s_statDropped);
                ref = newer;
            }
        }

        // Overlay im Strom-Modus: gedrosselt dekodieren. Erst NACH dem
        // Latenzmodus, damit das dekodierte Bild das neueste ist. Im
        // Einzelabruf taktet bereits runSingleFrameSession() quellseitig -
        // zweimaliges Drosseln wuerde die Bildrate bei Jitter halbieren.
        if (s_output == VideoOutput::Pip && s_streamingPipThrottle) {
            const uint32_t nowMs = millis();
            if (nowMs - s_pipLastDecodeMs < s_pipIntervalMs) {
                xQueueSend(s_freeQ, &ref.slot, 0);
                continue;
            }
            s_pipLastDecodeMs = nowMs;
        }

        // Byte-Reihenfolge zum Ausgabeweg passend waehlen: der PPA schreibt
        // unveraendert in den Framebuffer (RGB), der Weg ueber M5GFX/LVGL
        // erwartet BGR. Muss VOR dem Dekodieren stehen.
#if VIDEO_USE_PPA
        // BGR nur fuer den LVGL-Weg (Baby-Ansicht im Fenster). Vollbild und
        // Overlay laufen ueber den PPA.
        const bool lvglPath = (s_output == VideoOutput::BabyView && !vidFSMode);
#else
        const bool lvglPath = true;
#endif
        VideoDecoder_SetBgrOrder(lvglPath);

        size_t cap = 0;
        const uint8_t* jpeg = VideoDecoder_GetInputBuffer(ref.slot, &cap);

        DecodedFrame frame;
        const uint32_t t0 = micros();
        HangGuard_Activity(HangSlot::VideoDecoder, "JPEG-Decoder");
        s_hangJpegBytes = ref.size;
        // Testbild-Betrieb: das Kamerabild wird gar nicht erst dekodiert. Den
        // Schalter nur EINMAL lesen, damit Bild und Zaehlung zusammenpassen.
        const bool testPattern = s_testPattern;
        const bool ok = jpeg && (testPattern ? makeTestPatternFrame(jpeg, ref.size, !lvglPath, &frame)
                                             : VideoDecoder_Decode(jpeg, ref.size, &frame));
        if (ok) { s_hangLastW = frame.width; s_hangLastH = frame.height; }
        const uint32_t t1 = micros();

        // Slot sofort zurueckgeben: der Netzpfad soll nicht auf die Anzeige warten.
        xQueueSend(s_freeQ, &ref.slot, 0);

        if (!ok) {
            statInc(s_statDropped);
            continue;
        }

        const bool shown = renderFrame(frame);
        noteTestPatternFrame(testPattern, shown);
        if (testPattern) {
            // Im Vollbild malt renderFrame die Einblendung ins Bild selbst.
            if (vidFSMode) s_patternOverlaid = true;
            // Ohne Dekodieren fehlt die Wartezeit auf den Hardware-Decoder, in
            // der sonst die Hauptschleife (niedrigerer Vorrang, derselbe Kern)
            // an die Reihe kommt. Ihr hier ausdruecklich Zeit lassen.
            vTaskDelay(1);
        }
        const uint32_t t2 = micros();

        s_statDecodeUs += (t1 - t0);
        s_statRenderUs += (t2 - t1);
        statInc(s_statFrames);
        fpsFrames++;
        profFrames++;

        // --- Bildrate: kurzes Fenster, damit das Overlay nicht nachhinkt ------
        const uint32_t now = millis();
        const uint32_t fpsElapsed = now - fpsStart;
        if (fpsElapsed >= 1000) {
            currentFps = (int)((fpsFrames * 1000UL) / fpsElapsed);
            fpsStart  = now;
            fpsFrames = 0;
        }

        // --- Profilfenster ----------------------------------------------------
        const uint32_t elapsed = now - profStart;
        if (elapsed >= 5000) {
#if VIDEO_PROFILE
            const uint32_t n = s_statFrames ? s_statFrames : 1;
            // Nur ausgeben, wenn wirklich ein USB-Host lauscht. Die HWCDC des
            // P4 loest beim Abziehen des Kabels mitten in einem Schreibvorgang
            // einen Store-Fehler in ihrem eigenen ISR aus (MTVAL 0x500D2000,
            // hw_cdc_isr_handler) - genau das hat den letzten Absturz erzeugt,
            // und zwar mitten in dieser Zeile ("[VideoPr" im Protokoll).
            if (Serial)
            Serial.printf("[VideoProf] %ux%u | Abruf %s | %lu Bilder in %lu ms = %d fps | je Bild: "
                          "Download %.1f ms, Decode %.1f ms, Anzeige %.1f ms | "
                          "(Warten %.1f ms, Empfang %.1f ms, davon Leerlauf %.1f ms in %.0f Pausen "
                          "= %.1f KB je Schub, laengste %.1f ms) | "
                          "(Anzeige: Sperre %.1f ms, Transfer %.1f ms) | "
                          "%.0f KB/Bild = %.1f Mbit/s | verworfen %lu | Fehler %lu/%lu"
                          " | DMA2D-Rettungen %lu (max %lu Zyklen) | RSSI %d dBm\n",
                          (unsigned)frame.width, (unsigned)frame.height,
                          s_streamingPipThrottle ? "Strom" : "einzeln",
                          (unsigned long)profFrames, (unsigned long)elapsed, currentFps,
                          s_statDownloadUs / 1000.0f / n,
                          s_statDecodeUs   / 1000.0f / n,
                          s_statRenderUs   / 1000.0f / n,
                          s_statWaitUs     / 1000.0f / n,
                          s_statRecvUs     / 1000.0f / n,
                          s_statIdleUs     / 1000.0f / n,
                          (float)s_statWaitCnt / n,
                          (s_statWaitCnt ? (s_statBytes / 1024.0f / s_statWaitCnt) : 0.0f),
                          s_statIdleMaxUs  / 1000.0f,
                          s_statLockUs     / 1000.0f / n,
                          s_statPushUs     / 1000.0f / n,
                          s_statBytes / 1024.0f / n,
                          (s_statBytes * 8.0f) / (elapsed * 1000.0f),
                          (unsigned long)s_statDropped,
                          (unsigned long)VideoDecoder_GetErrorCount(),
                          (unsigned long)VideoDecoder_GetRejectCount(),
                          (unsigned long)(g_dma2dGuardTxTimeouts + g_dma2dGuardRxTimeouts),
                          (unsigned long)g_dma2dGuardMaxCycles,
                          // Funkstaerke mitschreiben. Die Einbrueche auf
                          // 0,5 KB je Schub und 3 s je Bild sehen nach einer
                          // zusammengebrochenen Funkstrecke aus, nicht nach
                          // einem Fensterproblem - ohne diesen Wert laesst
                          // sich das eine nicht vom anderen trennen.
                          (int)WiFi.RSSI());
#endif

            profStart        = now;
            profFrames       = 0;
            s_statDownloadUs = 0;
            s_statDecodeUs   = 0;
            s_statRenderUs   = 0;
            s_statWaitUs     = 0;
            s_statRecvUs     = 0;
            s_statIdleUs     = 0;
            s_statIdleMaxUs  = 0;
            s_statWaitCnt    = 0;
            s_statLockUs     = 0;
            s_statPushUs     = 0;
            s_statBytes      = 0;
            s_statFrames     = 0;
            s_statDropped    = 0;
        }
    }

    HangGuard_Activity(HangSlot::VideoDecoder, nullptr);
    Serial.println("[Video] Decoder-Task beendet.");
    s_decTask = nullptr;
    vTaskDelete(NULL);
}

// ==============================================================================
// Oeffentliche Schnittstelle
// ==============================================================================
// Zusatzangaben fuer den HangGuard-Bericht. Laeuft im Waechter-Task: nur lesen.
// "JPEG" = Groesse des Bildes, das gerade bzw. zuletzt in den Decoder ging;
// "zuletzt" = Masse des letzten erfolgreich dekodierten Bildes; Fehler =
// Decoder-Fehler/abgelehnte Bilder; DMA2D = erzwungene Kanal-Resets (Dma2dGuard).
static void hangContext(char* buf, size_t len) {
    int n = snprintf(buf, len, "%d fps, JPEG %lu B, zuletzt %ux%u, Fehler %lu/%lu, DMA2D %lu", currentFps,
                     (unsigned long)s_hangJpegBytes, (unsigned)s_hangLastW, (unsigned)s_hangLastH,
                     (unsigned long)VideoDecoder_GetErrorCount(),
                     (unsigned long)VideoDecoder_GetRejectCount(),
                     (unsigned long)(g_dma2dGuardTxTimeouts + g_dma2dGuardRxTimeouts));
#if VIDEO_USE_PPA
    // Letzter PPA-Auftrag: Zielgroesse und Rest-Kachel (PpaGeometry.h).
    if (n > 0 && (size_t)n < len && s_hangPpaOutW != 0) {
        snprintf(buf + n, len - n, ", PPA %ux%u Rest %lu",
                 (unsigned)s_hangPpaOutW, (unsigned)s_hangPpaOutH, (unsigned long)s_hangPpaTailBits);
    }
#else
    (void)n;
#endif
}

void VideoLogic_Init() {
    HangGuard_SetContext(HangSlot::VideoDecoder, hangContext);
    if (!VideoDecoder_Init()) {
        Serial.println("[Video] Decoder nicht verfuegbar - Video bleibt aus.");
        return;
    }

    s_freeQ = xQueueCreate(VideoDecoder_InputSlotCount(), sizeof(uint8_t));
    s_fullQ = xQueueCreate(VideoDecoder_InputSlotCount(), sizeof(FrameRef));

    if (!s_freeQ || !s_fullQ) {
        Serial.println("[Video] FEHLER: Warteschlangen konnten nicht angelegt werden.");
        return;
    }

    Serial.println("[Video] Bereit.");
}

// Idempotent: legt nur dann Tasks an, wenn keine laufen. Darf in jedem
// Durchlauf gerufen werden - so holt sich der Start automatisch nach, sobald
// ein auslaufender Vorgaenger weg ist.
void VideoLogic_Start() {
    if (!VideoDecoder_IsReady() || !s_freeQ || !s_fullQ) return;
    if (s_netTask || s_decTask) return;

    // Slots zuruecksetzen: alle frei, keine gefuellt.
    xQueueReset(s_freeQ);
    xQueueReset(s_fullQ);
    for (uint8_t i = 0; i < VideoDecoder_InputSlotCount(); i++) {
        xQueueSend(s_freeQ, &i, 0);
    }

    s_running = true;

    // Der Decoder laeuft auf Core 1 knapp unter dem Netzpfad; beide deutlich
    // unter der lwIP-Task (Prioritaet 18), sonst blockierten sie ihren eigenen
    // Netzwerkstack.
    if (xTaskCreatePinnedToCore(videoDecodeTask, "VideoDec", 8192, NULL, 4, &s_decTask, 1) != pdPASS) {
        Serial.println("[Video] FEHLER: Decoder-Task laesst sich nicht anlegen.");
        s_decTask = nullptr;
        s_running = false;
        return;
    }

    if (xTaskCreatePinnedToCore(videoNetTask, "VideoNet", 12288, NULL, 5, &s_netTask, 0) != pdPASS) {
        Serial.println("[Video] FEHLER: Netzwerk-Task laesst sich nicht anlegen.");
        s_netTask = nullptr;
        // Der Decoder-Task beendet sich selbst, sobald er s_running == false sieht.
        s_running = false;
        return;
    }
}

// Setzt nur das Laufzeitflag. Die Zustandsflags (isStreamActive) gehoeren dem
// BabyService - frueher setzte diese Funktion sie als Nebenwirkung zurueck,
// und wer Video stoppte, aenderte damit unbemerkt den Babyphone-Modus.
void VideoLogic_Stop() {
    if (!s_running) return;
    s_running = false;

    // Die Tasks beenden sich selbst; sie pruefen s_running in jeder Schleife.
    // Die Abmeldung bei der Kamera erledigt BabyCamApi, sobald die Sitzung
    // endet - hier waere sie ein synchroner HTTP-POST in der Loop-Task und
    // wuerde die Oberflaeche bis zu 2,5 s blockieren.
}

bool VideoLogic_IsRunning() {
    return s_netTask != nullptr || s_decTask != nullptr;
}

void VideoLogic_SetOutput(VideoOutput out) {
    if (out == VideoOutput::Pip && s_output != VideoOutput::Pip) {
        // Beim Einblenden sofort ein Bild zeigen, nicht erst nach dem
        // Drosselintervall - und die Anzeige "Verbindung ..." neu beginnen.
        s_pipLastDecodeMs = millis() - s_pipIntervalMs;
        s_pipLastFrameMs  = 0;
    }
    s_output = out;
}

VideoOutput VideoLogic_GetOutput() {
    return s_output;
}

void VideoLogic_SetPipRect(int x, int y, int w, int h) {
    // Sperre: der Decoder liest das Rechteck unter ihr (renderPip). Aus der
    // Hauptschleife gerufen, die die rekursive Sperre ggf. schon haelt.
    if (!lvgl_port_lock(portMAX_DELAY)) return;
    const PipRect r = { (int16_t)x, (int16_t)y, (int16_t)w, (int16_t)h };
    if (r.x != s_pipRect.x || r.y != s_pipRect.y || r.w != s_pipRect.w || r.h != s_pipRect.h) {
        // Neues Ziel: "noch kein Bild dort". Sonst gaebe die Oberflaeche die
        // neue Flaeche frei (Aussparung), bevor der PPA sie bemalt hat.
        s_pipLastFrameMs = 0;
    }
    s_pipRect = r;
    lvgl_port_unlock();
}

void VideoLogic_SetPipFps(int fps) {
    if (fps < 1)  fps = 1;
    if (fps > 30) fps = 30;
    s_pipIntervalMs = (uint16_t)(1000 / fps);
}

uint32_t VideoLogic_MsSinceLastPipFrame() {
    const uint32_t last = s_pipLastFrameMs;
    if (last == 0) return UINT32_MAX;
    return millis() - last;
}

void VideoLogic_SetFetchMode(VideoFetchMode mode) {
    if (s_fetchMode == mode) return;
    s_fetchMode = mode;   // der Netz-Task bemerkt den Wechsel beim naechsten Bild
    Serial.printf("[Video] Bildabruf umgestellt: %s.\n",
                  (mode == VideoFetchMode::SingleFrame) ? "Einzelabruf" : "Strom");
}

VideoFetchMode VideoLogic_GetFetchMode() {
    return s_fetchMode;
}

void VideoLogic_HoldFetch(uint32_t durationMs) {
    if (durationMs == 0) return;
    const uint32_t until = millis() + durationMs;
    taskENTER_CRITICAL(&s_fetchHoldMux);
    if (!s_fetchHoldActive || (int32_t)(until - s_fetchHoldUntilMs) > 0) {
        s_fetchHoldUntilMs = until;
        s_fetchHoldActive  = true;
    }
    taskEXIT_CRITICAL(&s_fetchHoldMux);
}

bool VideoLogic_SetTestPattern(bool on) {
    if (on == s_testPattern) return true;
    if (on) {
        // Nur ohne sichtbares Video: sonst stuende bis zum naechsten Bild noch
        // ein Kamerabild auf dem Schirm, waehrend das Testbild schon als "ein" gilt.
        if (s_output != VideoOutput::None) return false;

        if (!s_patternBuf) {
            // Wie die Decoderpuffer: PSRAM, auf Cache-Zeilen ausgerichtet (der
            // PPA liest den Puffer per DMA).
            const size_t CACHE_LINE = 64;
            const size_t bytes = ((size_t)VIDEO_MAX_WIDTH * VIDEO_MAX_HEIGHT * VIDEO_BYTES_PER_PX + CACHE_LINE - 1)
                                 / CACHE_LINE * CACHE_LINE;
            s_patternBuf = (uint16_t*)heap_caps_aligned_alloc(CACHE_LINE, bytes, MALLOC_CAP_SPIRAM);
            if (!s_patternBuf) return false;
        }
        s_patternW          = 0;   // erzwingt das Fuellen beim ersten Bild
        s_patternH          = 0;
        s_testPatternFrames = 0;
    }
    s_testPattern = on;
    Serial.printf("[Video] Testbild statt Kamerabild: %s.\n", on ? "ein" : "aus");
    return true;
}

bool VideoLogic_GetTestPattern() {
    return s_testPattern;
}

uint32_t VideoLogic_GetTestPatternFrames() {
    return s_testPattern ? s_testPatternFrames : 0;
}

void VideoLogic_OnProfileChanged() {
    s_profileGen = s_profileGen + 1;
}

void VideoLogic_GetLastFrameSize(uint16_t* w, uint16_t* h) {
    if (w) *w = s_hangLastW;
    if (h) *h = s_hangLastH;
}

void VideoLogic_ResetLastFrameSize() {
    s_hangLastW = 0;
    s_hangLastH = 0;
}
