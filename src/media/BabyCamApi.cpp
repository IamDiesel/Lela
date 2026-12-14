// ==============================================================================
// BabyCamApi - Steuerung der Kamera-App
// ==============================================================================
// Alle Befehle laufen ueber eine Warteschlange und werden im Hintergrundtask
// ausgefuehrt. Frueher wurden sie direkt aus den LVGL-Callbacks gerufen - ein
// synchroner HTTP-Request mit 1,5 s Timeout, waehrend der Main-Loop den
// LVGL-Lock hielt. Die Oberflaeche stand dabei still.
//
// Ausnahme: die beiden Audio-Umschaltbefehle bleiben synchron. Sie werden aus
// dem Audio-Besitzer-Task gerufen, wo die Reihenfolge gegenueber der
// I2S-Umschaltung zaehlt.
//
// Endpunkte nach api_RE.md.
// ==============================================================================

#include "BabyCamApi.h"
#include "SharedData.h"
#include <WiFi.h>
#include <HTTPClient.h>
#include <ArduinoJson.h>
#include <string.h>

volatile bool isBabyApiActive = false;
volatile bool isBabyRemoteStartAllowed = false;

static TaskHandle_t  s_task   = nullptr;
static QueueHandle_t s_cmdQ   = nullptr;
static uint32_t s_lastHeartbeat  = 0;
static uint32_t s_lastStatusPoll = 0;

static const uint16_t HTTP_TIMEOUT_MS = 1500;

// Abstand der Anmeldung (Heartbeat). api_RE.md verlangt hoechstens 10 s.
static const uint32_t HEARTBEAT_INTERVAL_MS = 8000;

// Fernstart der Kamera-Ansicht (requestCameraMode): Port des kleinen Servers,
// den die Kamera-App im Hauptmenue betreibt, Abstand zwischen zwei Versuchen
// und die Zeit, die die App danach bis zum laufenden Kamera-Server braucht.
static const uint16_t REMOTE_START_PORT     = 8081;
static const uint32_t REMOTE_START_RETRY_MS = 10000;
static const uint32_t CAMERA_BOOT_MS        = 3000;
static const uint32_t APP_LAUNCH_RETRY_MS   = 15000;
static const uint32_t APP_BOOT_MS           = 3500;

static portMUX_TYPE s_starterMux = portMUX_INITIALIZER_UNLOCKED;
static int  s_starterPort        = CAM_STARTER_PORT_DEFAULT;
static char s_starterToken[96]   = {0};

// ------------------------------------------------------------------------------
// V-05: Zwischenspeicher fuer die Statusantwort
// ------------------------------------------------------------------------------
// `camStatus`, `currentCamRes` und `camResolutions[]` sind Arduino-Strings und
// werden von der Oberflaeche gelesen. Wuerde dieser Task sie direkt
// beschreiben, gaebe eine Zuweisung den alten Puffer frei, waehrend ein
// GUI-Task noch darauf zeigt - ein Use-after-free, der sich als beliebiger
// Absturz zeigt und nie reproduzierbar ist.
//
// Deshalb schreibt der Task nur in feste Zeichenpuffer (keine Freigabe, keine
// Umlagerung) und setzt ein Flag. Die Strings selbst fuellt
// `BabyCamApi_Update()`, das aus der Hauptschleife gerufen wird - demselben
// Kontext, aus dem die Oberflaeche sie liest.
//
// Die Puffer sind so bemessen, dass das letzte Byte nie beschrieben wird und
// dauerhaft '\0' bleibt. Liest die Oberflaeche mitten in eine Aktualisierung
// hinein, bekommt sie dadurch schlimmstenfalls einen unvollstaendigen, aber
// immer terminierten Text - nie einen Ueberlauf.
#define CAM_TEXT_LEN 24
#define CAM_RES_MAX  10

static char s_stgStatus[CAM_TEXT_LEN]   = {0};
static char s_stgRes[CAM_TEXT_LEN]      = {0};
static char s_stgResList[CAM_RES_MAX][CAM_TEXT_LEN] = {{0}};
static volatile int  s_stgResCount = 0;
static volatile bool s_stgDirty    = false;

// Zaehlt die Sitzungen (jede neue Anmeldung +1). Eine Statusantwort traegt die
// Nummer der Sitzung, in der sie abgefragt wurde. So erkennt der BabyService,
// ob die gemeldete Aufloesung schon aus der laufenden Sitzung stammt - oder
// noch aus einer frueheren, nach der die Kamera-App neu gestartet sein kann.
static volatile uint32_t s_sessionId     = 0;   // API-Task
static volatile uint32_t s_stgSessionId  = 0;   // API-Task, mit dem Status
static uint32_t          s_statusSession = 0;   // Hauptschleife

static volatile uint32_t s_resetReq       = 0;  // Hauptschleife erhoeht bei Profil-/IP-Wechsel
static volatile uint32_t s_stgResetGen    = 0;  // API-Task, mit dem Status
static uint32_t          s_statusResetGen = 0;  // Hauptschleife

// Kurze Nachabfrage nach explizitem Kamera-Ein/Aus-Befehl (nur API-Task).
static bool     s_fastPollPending = false;
static uint32_t s_fastPollAtMs    = 0;

// Erkennung "Kamera-Ansicht am Handy per Zurueck beendet -> Hauptmenue (8081)"
static volatile bool     s_remoteStopPending = false;
static volatile uint32_t s_remoteStopGen     = 0;

static void stageText(char* dst, const char* src) {
    snprintf(dst, CAM_TEXT_LEN - 1, "%s", src ? src : "");
    dst[CAM_TEXT_LEN - 1] = '\0';
}

static void clearStagedStatus() {
    s_stgStatus[0] = '\0';
    s_stgRes[0]    = '\0';
    s_stgResCount  = 0;
}

// ------------------------------------------------------------------------------
// Kommandos
// ------------------------------------------------------------------------------
enum ApiOp : uint8_t {
    OP_QUALITY = 1, OP_SPEED, OP_ZOOM, OP_EXPOSURE, OP_RESOLUTION,
    OP_FLASH, OP_SCRFLASH, OP_LENSE, OP_SCREEN, OP_CAMERA_TOGGLE,
    OP_CAMERA_ON, OP_CAMERA_OFF, OP_POWEROFF, OP_RECORD,
};

struct ApiCmd { uint8_t op; int32_t a; int32_t b; };

static void enqueue(ApiOp op, int32_t a = 0, int32_t b = 0) {
    if (!s_cmdQ) return;
    ApiCmd c = { (uint8_t)op, a, b };
    xQueueSend(s_cmdQ, &c, 0);
}

// ------------------------------------------------------------------------------
// HTTP-Bausteine
// ------------------------------------------------------------------------------
// Rueckgabe: HTTP-Statuscode, negativ bei Verbindungsfehler, -1000 ohne WLAN.
static int sendPost(const char* endpoint, const char* payload) {
    if (WiFi.status() != WL_CONNECTED) return -1000;

    HTTPClient http;
    http.setReuse(false);
    http.setTimeout(HTTP_TIMEOUT_MS);
    http.setConnectTimeout(HTTP_TIMEOUT_MS);

    char url[160];
    snprintf(url, sizeof(url), "http://%s:8080%s", streamIp.c_str(), endpoint);
    if (!http.begin(url)) return -1001;

    http.addHeader("Content-Type", "application/json");
    http.addHeader("uuid", camUuid);
    http.addHeader("versionApp", "2.48");
    const int code = http.POST(payload);
    http.end();
    return code;
}

static void sendGet(const char* endpoint) {
    if (WiFi.status() != WL_CONNECTED) return;

    HTTPClient http;
    http.setReuse(false);
    http.setTimeout(HTTP_TIMEOUT_MS);
    http.setConnectTimeout(HTTP_TIMEOUT_MS);

    char url[160];
    snprintf(url, sizeof(url), "http://%s:8080%s", streamIp.c_str(), endpoint);
    if (!http.begin(url)) return;

    http.addHeader("uuid", camUuid);
    http.addHeader("versionApp", "2.48");
    http.GET();
    http.end();
}

// Startet die Kamera-Ansicht der App aus der Ferne.
//
// Solange in der Kamera-App nur das Hauptmenue offen ist, laeuft dort statt des
// Kamera-Servers (Port 8080) ein kleiner Server auf Port 8081. Sein Endpunkt
// /cgi/initServer oeffnet die Kamera-Ansicht und antwortet mit "OK" - so
// startet auch die Eltern-App eine Kamera (api_RE.md, Abschnitt 13).
// Ist die App gar nicht offen, antwortet niemand: das kostet einen
// abgelehnten Verbindungsversuch.
//
// Rueckgabe: true, wenn die App den Start bestaetigt hat.
static bool requestCameraMode() {
    if (WiFi.status() != WL_CONNECTED) return false;

    HTTPClient http;
    http.setReuse(false);
    http.setTimeout(HTTP_TIMEOUT_MS);
    http.setConnectTimeout(HTTP_TIMEOUT_MS);

    char url[96];
    snprintf(url, sizeof(url), "http://%s:%u/cgi/initServer", streamIp.c_str(), (unsigned)REMOTE_START_PORT);
    if (!http.begin(url)) return false;

    http.addHeader("uuid", camUuid);
    http.addHeader("versionApp", "2.48");
    const int  code    = http.GET();
    const bool started = (code == HTTP_CODE_OK) && http.getString().startsWith("OK");
    http.end();
    return started;
}

// Nur lesende Pruefung, ob das BabyCam-Hauptmenue (Port 8081) offen ist.
// Im Gegensatz zu requestCameraMode() wird KEIN /cgi/initServer gesendet.
static bool probeMainMenu() {
    if (WiFi.status() != WL_CONNECTED || streamIp.length() == 0) return false;

    HTTPClient http;
    http.setReuse(false);
    http.setTimeout(HTTP_TIMEOUT_MS);
    http.setConnectTimeout(HTTP_TIMEOUT_MS);

    char url[96];
    snprintf(url, sizeof(url), "http://%s:%u/cgi/version", streamIp.c_str(), (unsigned)REMOTE_START_PORT);
    if (!http.begin(url)) return false;

    http.addHeader("uuid", camUuid);
    http.addHeader("versionApp", "2.48");
    const int code = http.GET();
    http.end();
    return code == HTTP_CODE_OK;
}

// Zweite Stufe des Fernstarts: Oeffnet die BabyCam-App selbst ueber die
// Hilfsapp "BabyCam-Starter" auf dem Kamera-Handy (POST /launch).
static bool requestAppLaunch() {
    int  port = 0;
    char token[96] = {0};
    portENTER_CRITICAL(&s_starterMux);
    port = s_starterPort;
    snprintf(token, sizeof(token), "%s", s_starterToken);
    portEXIT_CRITICAL(&s_starterMux);

    if (port <= 0 || WiFi.status() != WL_CONNECTED || streamIp.length() == 0) {
        return false;
    }

    HTTPClient http;
    http.setReuse(false);
    http.setTimeout(HTTP_TIMEOUT_MS);
    http.setConnectTimeout(HTTP_TIMEOUT_MS);

    char url[96];
    snprintf(url, sizeof(url), "http://%s:%d/launch", streamIp.c_str(), port);
    if (!http.begin(url)) return false;

    if (token[0] != '\0') {
        http.addHeader("X-Token", token);
    }
    const int code = http.POST("");
    http.end();

    if (code == HTTP_CODE_OK) return true;
    if (code > 0) {
        Serial.printf("[BabyCamApi] BabyCam-Starter lehnte ab: HTTP %d\n", code);
    }
    return false;
}

// ------------------------------------------------------------------------------
// Ausfuehrung eines Kommandos
// ------------------------------------------------------------------------------
static void execute(const ApiCmd& c) {
    char payload[144];

    switch ((ApiOp)c.op) {

    case OP_QUALITY:
        snprintf(payload, sizeof(payload), "{\"level\":%ld,\"uuid\":\"%s\"}",
                 (long)c.a, camUuid.c_str());
        sendPost("/api/v1/camera/quality", payload);
        break;

    case OP_SPEED:
        snprintf(payload, sizeof(payload), "{\"level\":%ld,\"uuid\":\"%s\"}",
                 (long)c.a, camUuid.c_str());
        sendPost("/api/v1/camera/speed", payload);
        break;

    case OP_ZOOM:
        snprintf(payload, sizeof(payload), "{\"percentage\":%ld}", (long)c.a);
        sendPost("/api/v1/camera/zoom", payload);
        break;

    case OP_EXPOSURE:
        snprintf(payload, sizeof(payload), "{\"percentage\":%ld,\"uuid\":\"%s\"}",
                 (long)c.a, camUuid.c_str());
        sendPost("/api/v1/camera/exposure", payload);
        break;

    case OP_RESOLUTION:
        // forceChangeResolution bewusst true: mit false darf die Kamera
        // ablehnen, was sie nachweislich getan hat.
        snprintf(payload, sizeof(payload),
                 "{\"forceChangeResolution\":true,\"width\":%ld,\"height\":%ld}",
                 (long)c.a, (long)c.b);
        sendPost("/api/v1/camera/change-resolution", payload);
        s_fastPollPending = true;
        s_fastPollAtMs    = millis() + 2500;
        break;

    case OP_RECORD:      sendPost("/api/v1/camera/record-video", "{}");   break;
    case OP_FLASH:       sendGet("/api/v1/camera/flash");                 break;
    case OP_SCRFLASH:    sendGet("/api/v1/camera/flash-screen");
                         camScrFlash = !camScrFlash;                      break;
    case OP_LENSE:       sendGet("/api/v1/camera/switch");                break;
    case OP_SCREEN:      sendGet("/api/v1/screen/on-off");                break;
    case OP_POWEROFF:    sendGet("/api/v1/camera/power-off");             break;

    case OP_CAMERA_TOGGLE:
        // Bewusst der Zwischenspeicher und nicht `camStatus`: dieser Task darf
        // die String-Objekte der Oberflaeche nicht einmal lesen.
        if (strcmp(s_stgStatus, "PLAY") == 0) sendGet("/api/v1/camera/off");
        else                                  sendGet("/api/v1/camera/on");
        s_fastPollPending = true;
        s_fastPollAtMs    = millis() + 800;
        break;

    case OP_CAMERA_ON:
        sendGet("/api/v1/camera/on");
        s_fastPollPending = true;
        s_fastPollAtMs    = millis() + 800;
        break;

    case OP_CAMERA_OFF:
        sendGet("/api/v1/camera/off");
        s_fastPollPending = true;
        s_fastPollAtMs    = millis() + 800;
        break;
    }
}

// ------------------------------------------------------------------------------
// Statusabfrage
// ------------------------------------------------------------------------------
static int pollStatus(uint32_t resetGen) {
    if (WiFi.status() != WL_CONNECTED) return -1000;

    HTTPClient http;
    http.setReuse(false);
    http.setTimeout(2000);
    http.setConnectTimeout(2000);

    char url[160];
    snprintf(url, sizeof(url), "http://%s:8080/api/v1/status?fast=true", streamIp.c_str());
    if (!http.begin(url)) return -1001;

    http.addHeader("uuid", camUuid);
    http.addHeader("versionApp", "2.48");

    const int code = http.GET();
    if (code == HTTP_CODE_OK) {
        // ArduinoJson 7: JsonDocument waechst bei Bedarf, ein zu kleiner
        // fester Puffer verschluckte frueher die ganze Antwort.
        JsonDocument doc;
        if (deserializeJson(doc, http.getStream()) == DeserializationError::Ok) {
            camBatteryPercent = doc["batteryLevel"] | camBatteryPercent;
            camScreenOn       = doc["screenOn"]     | camScreenOn;
            camFlash          = doc["flash"]        | camFlash;
            camZoom           = doc["zoom"]         | camZoom;

            // Audio-Ports der Kamera (api_RE.md, Abschnitt 4). Haben Vorrang
            // vor der Einstellung, siehe camAudioPortIn in SharedData.h.
            // Plain int: ein Schreiber (dieser Task), Leser vertragen einen
            // um eine Abfrage veralteten Wert.
            if (doc["audioBabyRecorderPort"].is<int>()) camAudioPortIn  = doc["audioBabyRecorderPort"].as<int>();
            if (doc["audioParentPlayerPort"].is<int>()) camAudioPortOut = doc["audioParentPlayerPort"].as<int>();

            stageText(s_stgStatus, doc["cameraStatus"].is<const char*>() ? (const char*)doc["cameraStatus"] : "");
            // Tatsaechlich eingestellte Aufloesung mitfuehren - die Kamera darf
            // von der angeforderten abweichen. Solange sie noch startet ("0x0"
            // oder leer), zeitnah nachfragen, statt 5 s zu warten.
            stageText(s_stgRes, doc["resolution"].is<const char*>() ? (const char*)doc["resolution"] : "");
            if (s_stgRes[0] == '\0' || strcmp(s_stgRes, "0x0") == 0) {
                s_fastPollPending = true;
                s_fastPollAtMs    = millis() + 1000;
            }
            if (doc["resolutions"].is<JsonArray>()) {
                JsonArray arr = doc["resolutions"];
                int n = 0;
                for (JsonVariant v : arr) {
                    if (n < CAM_RES_MAX) stageText(s_stgResList[n++], v.as<const char*>());
                }
                s_stgResCount = n;
            }

            // Erst ganz zum Schluss freigeben: die Hauptschleife soll nie eine
            // halb gefuellte Liste uebernehmen.
            s_stgSessionId = s_sessionId;
            s_stgResetGen  = resetGen;
            s_stgDirty = true;
        }
    }
    http.end();
    return code;
}

// ------------------------------------------------------------------------------
// Abmeldung (api_RE.md Schritt 3)
// ------------------------------------------------------------------------------
// Bewusst hier und nicht im Video-Task: dieser Task haelt die Sitzung mit
// seinem Heartbeat am Leben, also muss er sie auch beenden. Eine Abmeldung aus
// dem Video-Task waere 8 s spaeter durch den naechsten Heartbeat widerrufen -
// und wuerde nebenbei das noch laufende Babyphone-Audio kappen.
// volatile: geschrieben vom API-Task, gelesen ueber BabyCamApi_IsSessionReady()
// aus der Hauptschleife.
static volatile bool s_registered = false;

static void sendOffline() {
    char payload[96];
    snprintf(payload, sizeof(payload), "{\"uuidClient\":\"%s\"}", camUuid.c_str());
    sendPost("/api/v1/client/offline", payload);
}

// ------------------------------------------------------------------------------
// Hintergrundtask
// ------------------------------------------------------------------------------
static void apiTask(void*) {
    static uint32_t lastRemoteStart = 0;
    static uint32_t lastAppLaunch   = 0;
    static uint8_t  menuRetriesLeft = 0;
    uint32_t        handledReset    = s_resetReq;
    bool            prevRemoteStartAllowed = false;

    while (true) {
        const uint32_t req = s_resetReq;
        if (handledReset != req) {
            handledReset      = req;
            s_registered      = false;
            s_lastHeartbeat   = 0;
            s_lastStatusPoll  = 0;
            s_fastPollPending = false;
            lastRemoteStart   = 0;
            lastAppLaunch     = 0;
            menuRetriesLeft   = 0;
            s_remoteStopPending    = false;
            prevRemoteStartAllowed = false;
            clearStagedStatus();
            ApiCmd drop;
            while (xQueueReceive(s_cmdQ, &drop, 0) == pdTRUE) {}
        }

        const bool online = isBabyApiActive && wifiStarted &&
                            WiFi.status() == WL_CONNECTED;

        if (!online) {
            // Waren wir angemeldet, sauber abmelden - aber nur, wenn das
            // Netz noch steht. Ohne WLAN ist ohnehin nichts zuzustellen, und
            // die Kamera raeumt die Sitzung dann selbst ab.
            if (s_registered) {
                if (WiFi.status() == WL_CONNECTED) sendOffline();
                s_registered = false;
            }

            s_lastHeartbeat   = 0;
            s_lastStatusPoll  = 0;
            s_fastPollPending = false;
            lastRemoteStart   = 0;
            lastAppLaunch     = 0;
            menuRetriesLeft   = 0;
            s_remoteStopPending    = false;
            prevRemoteStartAllowed = false;
            clearStagedStatus();
            // Anstehende Kommandos verwerfen, sie waeren ohnehin nicht zustellbar.
            ApiCmd drop;
            while (xQueueReceive(s_cmdQ, &drop, 0) == pdTRUE) {}
            vTaskDelay(pdMS_TO_TICKS(250));
            continue;
        }

        const bool allowStart = isBabyRemoteStartAllowed;
        if (allowStart && !prevRemoteStartAllowed) {
            lastRemoteStart = 0;
            lastAppLaunch   = 0;
            menuRetriesLeft = 0;
            if (!s_registered) {
                s_lastHeartbeat = 0;
            }
        }
        prevRemoteStartAllowed = allowStart;

        const uint32_t now = millis();

        // Heartbeat ZUERST. api_RE.md: zwingend alle 10 s, sonst schliesst die
        // Kamera Video- und Audio-Sockets.
        //
        // Er stand frueher hinter der Kommandoabarbeitung. Ein Schieberegler
        // fuellt die Warteschlange aber im Handumdrehen mit einem Dutzend
        // Befehlen, und jeder darf bis zu 1,5 s brauchen - der Heartbeat waere
        // dann bis zu 18 s ausgeblieben und die Kamera haette mitten in der
        // Bedienung den Stream gekappt. Ein einzelner POST vor den Kommandos
        // kostet dagegen nichts Spuerbares.
        // `s_lastHeartbeat == 0` heisst: noch nie angemeldet. Dann SOFORT.
        //
        // Ohne diese Bedingung schlug erst die Differenz `now - 0 > 8000` zu,
        // die Anmeldung kam also fruehestens 8 s nach dem Start. Die
        // Statusabfrage darunter feuerte aber schon nach 5 s - die Kamera sah
        // damit eine unangemeldete HTTP-Anfrage und zeigte sie als
        // "Babycam Web" an, so wie einen Browser. Erst mit dem ersten
        // Heartbeat wurde daraus "Lela OS".
        if (s_lastHeartbeat == 0 || now - s_lastHeartbeat > HEARTBEAT_INTERVAL_MS) {
            s_lastHeartbeat = now;
            char payload[144];
            snprintf(payload, sizeof(payload),
                     "{\"deviceName\":\"Lela OS\",\"ip\":\"%s\",\"uuidClient\":\"%s\"}",
                     WiFi.localIP().toString().c_str(), camUuid.c_str());
            const int code = sendPost("/api/v1/client/online", payload);

            // Kamera-Server nicht erreichbar (negativer Code = keine Verbindung):
            // Stufe 1: Vielleicht steht BabyCam im Hauptmenue (Port 8081).
            // Stufe 2: Falls auch 8081 zu ist, BabyCam-Starter auf dem Handy
            //          aufrufen, damit sich BabyCam ins Hauptmenue oeffnet.
            if (code >= 0) {
                menuRetriesLeft = 0;
                // Nur die erste Anmeldung einer Sitzung melden, nicht jeden Heartbeat.
                if (!s_registered) {
                    Serial.printf("[BabyCamApi] Sitzung bei der Kamera angemeldet: HTTP %d\n", code);
                    s_sessionId = s_sessionId + 1;
                }
                s_registered = true;
                continue;
            }

            if (s_registered) {
                if (probeMainMenu()) {
                    Serial.println("[BabyCamApi] Kamera-Ansicht am Handy beendet (Hauptmenue aktiv) - Stream wird pausiert.");
                    s_registered        = false;
                    s_lastStatusPoll    = 0;
                    clearStagedStatus();
                    s_remoteStopGen     = handledReset;
                    s_remoteStopPending = true;
                }
                continue;
            }

            if (!allowStart) {
                continue;
            }

            if (menuRetriesLeft > 0 || lastRemoteStart == 0 || (now - lastRemoteStart) > REMOTE_START_RETRY_MS) {
                lastRemoteStart = now;
                if (requestCameraMode()) {
                    menuRetriesLeft = 0;
                    Serial.println("[BabyCamApi] Kamera-App stand im Hauptmenue - Kamera-Ansicht aus der Ferne gestartet.");
                    // Neue Sitzung, sobald der Kamera-Server laeuft - nicht erst
                    // mit dem naechsten regulaeren Heartbeat.
                    s_registered     = false;
                    s_lastStatusPoll = 0;
                    clearStagedStatus();
                    s_lastHeartbeat  = now - HEARTBEAT_INTERVAL_MS + CAMERA_BOOT_MS;
                    continue;
                }
                if (menuRetriesLeft > 0) {
                    menuRetriesLeft--;
                    if (menuRetriesLeft > 0) {
                        s_registered    = false;
                        s_lastHeartbeat = now - HEARTBEAT_INTERVAL_MS + APP_BOOT_MS;
                        continue;
                    }
                }
            }

            if (menuRetriesLeft == 0 && (lastAppLaunch == 0 || (now - lastAppLaunch) > APP_LAUNCH_RETRY_MS)) {
                lastAppLaunch = now;
                if (requestAppLaunch()) {
                    Serial.println("[BabyCamApi] Kamera-App war aus - ueber BabyCam-Starter geoeffnet.");
                    menuRetriesLeft  = 2;
                    s_registered     = false;
                    s_lastStatusPoll = 0;
                    clearStagedStatus();
                    s_lastHeartbeat  = now - HEARTBEAT_INTERVAL_MS + APP_BOOT_MS;
                    continue;
                }
            }
            continue;
        }

        // Danach die Bedienung: sie kommt vom Benutzer und soll sich sofort
        // auswirken.
        ApiCmd c;
        if (xQueueReceive(s_cmdQ, &c, pdMS_TO_TICKS(100)) == pdTRUE) {
            execute(c);
            continue;
        }

#if NET_QUIET_DURING_VIDEO
        if (isStreamActive) { vTaskDelay(pdMS_TO_TICKS(200)); continue; }
#endif

        // api_RE.md nennt 3 bis 5 Sekunden. Bewusst das obere Ende: jede
        // Abfrage ist eine eigene TCP-Verbindung zur selben Kamera und
        // konkurriert waehrend der Wiedergabe mit dem Videostrom um dieselbe
        // Leitung. Fuer Akkustand und Aufloesung reichen 5 s vollkommen.
        // Erst abfragen, wenn die Sitzung steht. Eine Abfrage vor der
        // Anmeldung ist fuer die Kamera ein fremder Web-Client.
        const bool pollDue = (s_lastStatusPoll == 0) ||
                             (now - s_lastStatusPoll > 5000) ||
                             (s_fastPollPending && (int32_t)(now - s_fastPollAtMs) >= 0);
        if (s_registered && pollDue) {
            s_lastStatusPoll  = now;
            s_fastPollPending = false;
            const int code = pollStatus(handledReset);
            if (code < 0 && probeMainMenu()) {
                Serial.println("[BabyCamApi] Kamera-Ansicht am Handy beendet (Hauptmenue aktiv) - Stream wird pausiert.");
                s_registered        = false;
                s_lastStatusPoll    = 0;
                clearStagedStatus();
                s_remoteStopGen     = handledReset;
                s_remoteStopPending = true;
            }
        }

        vTaskDelay(pdMS_TO_TICKS(100));
    }
}

void BabyCamApi_SetStarterConfig(int port, const char* token) {
    const int validPort = (port >= 1024 && port <= 65535) ? port : 0;
    portENTER_CRITICAL(&s_starterMux);
    s_starterPort = validPort;
    snprintf(s_starterToken, sizeof(s_starterToken), "%s", token ? token : "");
    portEXIT_CRITICAL(&s_starterMux);
}

void BabyCamApi_Init() {
    BabyCamApi_SetStarterConfig(camStarterPort, camStarterToken.c_str());
    if (s_task) return;

    s_cmdQ = xQueueCreate(12, sizeof(ApiCmd));
    if (!s_cmdQ) {
        Serial.println("[BabyCamApi] FEHLER: Kommando-Queue fehlt, Kamerasteuerung bleibt aus.");
        return;
    }

    if (xTaskCreatePinnedToCore(apiTask, "ApiTask", 6144, NULL, 2, &s_task, 0) != pdPASS) {
        Serial.println("[BabyCamApi] FEHLER: Task laesst sich nicht anlegen.");
        vQueueDelete(s_cmdQ);
        s_cmdQ = nullptr;
        s_task = nullptr;
    }
}

// ------------------------------------------------------------------------------
// Oeffentliche Schnittstelle - kehrt sofort zurueck
// ------------------------------------------------------------------------------
void BabyCamApi_SetQuality(int qual) { camQuality = qual; enqueue(OP_QUALITY, qual); }
void BabyCamApi_SetSpeed(int speed)  { camSpeed   = speed; enqueue(OP_SPEED, speed); }
void BabyCamApi_SetZoom(int zoom)    { camZoom    = zoom;  enqueue(OP_ZOOM, zoom); }
void BabyCamApi_SetExposure(int pct) { enqueue(OP_EXPOSURE, pct); }
void BabyCamApi_SetResolution(int w, int h) { enqueue(OP_RESOLUTION, w, h); }
void BabyCamApi_RecordVideo()        { enqueue(OP_RECORD); }
void BabyCamApi_ToggleFlash()        { enqueue(OP_FLASH); }
void BabyCamApi_ToggleScrFlash()     { enqueue(OP_SCRFLASH); }
void BabyCamApi_ToggleLense()        { enqueue(OP_LENSE); }
void BabyCamApi_ToggleScreen()       { enqueue(OP_SCREEN); }
void BabyCamApi_ToggleCamera()       { enqueue(OP_CAMERA_TOGGLE); }
void BabyCamApi_SetCameraActive(bool on) { enqueue(on ? OP_CAMERA_ON : OP_CAMERA_OFF); }
void BabyCamApi_PowerOff()           { enqueue(OP_POWEROFF); }

// ------------------------------------------------------------------------------
// Uebernahme in die Oberflaeche - MUSS aus der Hauptschleife gerufen werden
// ------------------------------------------------------------------------------
bool BabyCamApi_IsSessionReady() {
    return isBabyApiActive && s_registered;
}

bool BabyCamApi_HasSessionStatus() {
    return BabyCamApi_IsSessionReady() &&
           s_statusSession == s_sessionId &&
           s_statusResetGen == s_resetReq;
}

void BabyCamApi_ResetSession() {
    s_resetReq      = s_resetReq + 1;
    s_statusSession = 0;
    camStatus       = "";
}

bool BabyCamApi_ConsumeRemoteStop() {
    if (!s_remoteStopPending) return false;
    s_remoteStopPending = false;
    return s_remoteStopGen == s_resetReq;
}

void BabyCamApi_Update() {
    if (!s_stgDirty) return;
    s_stgDirty = false;
    if (s_stgResetGen != s_resetReq) return;

    camStatus        = s_stgStatus;
    currentCamRes    = s_stgRes;
    s_statusSession  = s_stgSessionId;
    s_statusResetGen = s_stgResetGen;

    const int n = s_stgResCount;
    for (int i = 0; i < n && i < CAM_RES_MAX; i++) {
        camResolutions[i] = s_stgResList[i];
    }
    camResCount = (n > CAM_RES_MAX) ? CAM_RES_MAX : n;
}

// ------------------------------------------------------------------------------
// Audio-Umschaltung: bewusst synchron, siehe Kopf der Datei
// ------------------------------------------------------------------------------
void BabyCamApi_SetBabyAudio(bool play) {
    char payload[160];
    snprintf(payload, sizeof(payload),
             "{\"audioBabyCompressed\":false,\"ip\":\"%s\",\"status\":\"%s\"}",
             WiFi.localIP().toString().c_str(), play ? "PLAY" : "STOP");
    const int code = sendPost("/api/v1/audio/baby/start-stop", payload);

    // Eine Zeile je Umschaltung. Ohne sie ist "kein Ton" nicht von "Kamera
    // hat den Befehl abgelehnt" zu unterscheiden.
    Serial.printf("[BabyCamApi] Babyphone-Ton %s an %s: HTTP %d\n",
                  play ? "PLAY" : "STOP", WiFi.localIP().toString().c_str(), code);
}

void BabyCamApi_SetParentAudio(bool play) {
    char payload[160];
    snprintf(payload, sizeof(payload), "{\"ip\":\"%s\",\"status\":\"%s\"}",
             WiFi.localIP().toString().c_str(), play ? "PLAY" : "STOP");
    const int code = sendPost("/api/v1/audio/parents/start-stop", payload);
    Serial.printf("[BabyCamApi] Gegensprechen %s: HTTP %d\n", play ? "PLAY" : "STOP", code);
}
