#include "LelaRemoteClient.h"
#include "HaWebsocketLogic.h"
#include "HaPsramAllocator.h"
#include "RemoteBgService.h"
#include <WiFi.h>
#include <WiFiUdp.h>
#include <LittleFS.h>
#include <ArduinoJson.h>

static constexpr const char* TARGETS_PATH     = "/remote_targets.json";
static constexpr const char* TARGETS_TMP_PATH = "/remote_targets.tmp";

struct TargetEntry {
    RemoteTargetProfile prof;
    uint32_t            lastPongMs = 0;
    char                pongName[32] = {0};
};

static TargetEntry          s_targets[MAX_REMOTE_TARGETS];
static uint8_t              s_count = 0;
static RemoteDiscoveredPeer s_disc[MAX_DISCOVERED_PEERS];
static uint8_t              s_discCount = 0;
static WiFiUDP              s_udp;
static bool                 s_udpStarted = false;

static void setDefaults() {
    s_count = 2;
    memset(s_targets, 0, sizeof(s_targets));

    strlcpy(s_targets[0].prof.name, "Windows PC", sizeof(s_targets[0].prof.name));
    s_targets[0].prof.port   = LELA_REMOTE_DEFAULT_PORT;
    s_targets[0].prof.osType = 0;

    strlcpy(s_targets[1].prof.name, "Android TV", sizeof(s_targets[1].prof.name));
    s_targets[1].prof.port   = LELA_REMOTE_DEFAULT_PORT;
    s_targets[1].prof.osType = 1;
}

static bool saveAll() {
    if (!LittleFS.begin(false)) return false;
    JsonDocument doc(HaPsramAlloc());
    JsonArray arr = doc["targets"].to<JsonArray>();
    for (uint8_t i = 0; i < s_count; i++) {
        JsonObject o = arr.add<JsonObject>();
        o["name"] = s_targets[i].prof.name;
        o["host"] = s_targets[i].prof.host;
        o["port"] = s_targets[i].prof.port;
        o["tok"]  = s_targets[i].prof.token;
        o["os"]   = s_targets[i].prof.osType;
        o["ha"]   = s_targets[i].prof.haEntity;
    }

    File f = LittleFS.open(TARGETS_TMP_PATH, "w");
    if (!f) return false;
    const size_t n = serializeJson(doc, f);
    f.close();
    if (n == 0) {
        LittleFS.remove(TARGETS_TMP_PATH);
        return false;
    }
    LittleFS.remove(TARGETS_PATH);
    return LittleFS.rename(TARGETS_TMP_PATH, TARGETS_PATH);
}

static void loadAll() {
    setDefaults();
    if (!LittleFS.begin(false) || !LittleFS.exists(TARGETS_PATH)) return;
    File f = LittleFS.open(TARGETS_PATH, "r");
    if (!f) return;

    JsonDocument doc(HaPsramAlloc());
    const DeserializationError err = deserializeJson(doc, f);
    f.close();
    if (err || !doc["targets"].is<JsonArray>()) return;

    JsonArray arr = doc["targets"].as<JsonArray>();
    uint8_t idx = 0;
    memset(s_targets, 0, sizeof(s_targets));
    for (JsonObject o : arr) {
        if (idx >= MAX_REMOTE_TARGETS) break;
        RemoteTargetProfile& p = s_targets[idx].prof;
        strlcpy(p.name,     o["name"] | "Gerät", sizeof(p.name));
        strlcpy(p.host,     o["host"] | "",      sizeof(p.host));
        p.port   = o["port"] | LELA_REMOTE_DEFAULT_PORT;
        if (p.port == 0) p.port = LELA_REMOTE_DEFAULT_PORT;
        strlcpy(p.token,    o["tok"]  | "",      sizeof(p.token));
        p.osType = o["os"]   | 0;
        strlcpy(p.haEntity, o["ha"]   | "",      sizeof(p.haEntity));
        idx++;
    }
    if (idx > 0) s_count = idx;
    else setDefaults();
}

static void ensureUdp() {
    if (!s_udpStarted && WiFi.status() == WL_CONNECTED) {
        if (s_udp.begin(LELA_REMOTE_DISCOVERY_PORT)) s_udpStarted = true;
    }
}

static bool sendJson(uint8_t idx, const char* jsonNoTokenPrefix, bool closeBrace = true) {
    if (idx >= s_count) return false;
    const RemoteTargetProfile& p = s_targets[idx].prof;
    if (p.host[0] == '\0' || WiFi.status() != WL_CONNECTED) return false;
    ensureUdp();
    if (!s_udpStarted) return false;

    String msg(jsonNoTokenPrefix);
    if (p.token[0] != '\0') {
        msg += ",\"t\":\"";
        for (const char* s = p.token; *s; ++s) {
            if (*s == '"' || *s == '\\') msg += '\\';
            msg += *s;
        }
        msg += "\"";
    }
    if (closeBrace) msg += "}";

    if (!s_udp.beginPacket(p.host, p.port ? p.port : LELA_REMOTE_DEFAULT_PORT)) return false;
    s_udp.write((const uint8_t*)msg.c_str(), msg.length());
    return s_udp.endPacket() == 1;
}

static const char* mapHaRemoteCmd(const char* keyName) {
    if (!keyName) return nullptr;
    if (strcmp(keyName, "up") == 0)         return "DPAD_UP";
    if (strcmp(keyName, "down") == 0)       return "DPAD_DOWN";
    if (strcmp(keyName, "left") == 0)       return "DPAD_LEFT";
    if (strcmp(keyName, "right") == 0)      return "DPAD_RIGHT";
    if (strcmp(keyName, "ok") == 0 || strcmp(keyName, "enter") == 0) return "DPAD_CENTER";
    if (strcmp(keyName, "back") == 0 || strcmp(keyName, "esc") == 0)  return "BACK";
    if (strcmp(keyName, "home") == 0)       return "HOME";
    if (strcmp(keyName, "menu") == 0)       return "MENU";
    if (strcmp(keyName, "vol_up") == 0)     return "VOLUME_UP";
    if (strcmp(keyName, "vol_down") == 0)   return "VOLUME_DOWN";
    if (strcmp(keyName, "mute") == 0)       return "MUTE";
    if (strcmp(keyName, "play_pause") == 0) return "MEDIA_PLAY_PAUSE";
    if (strcmp(keyName, "next") == 0)       return "MEDIA_NEXT";
    if (strcmp(keyName, "prev") == 0)       return "MEDIA_PREVIOUS";
    return nullptr;
}

void LelaRemote_Init() {
    loadAll();
    ensureUdp();
    Serial.printf("[LelaRemote] %u Zielgeraet(e) geladen.\n", (unsigned)s_count);
}

void LelaRemote_Update() {
    if (WiFi.status() != WL_CONNECTED) {
        if (s_udpStarted) { s_udp.stop(); s_udpStarted = false; }
        return;
    }
    ensureUdp();
    if (!s_udpStarted) return;

    int pktLen = 0;
    while ((pktLen = s_udp.parsePacket()) > 0) {
        char buf[256];
        const int n = s_udp.read((uint8_t*)buf, min((int)sizeof(buf) - 1, pktLen));
        if (n <= 0) continue;
        buf[n] = '\0';

        JsonDocument doc;
        if (deserializeJson(doc, buf) != DeserializationError::Ok) continue;
        const String cmd = String(doc["c"] | "");
        if (cmd == "settapcal") {
            const IPAddress fromIp = s_udp.remoteIP();
            const uint16_t fromPort = s_udp.remotePort();
            const String fromStr = fromIp.toString();
            bool authOk = true;
            const char* rxTok = doc["t"] | "";
            for (uint8_t i = 0; i < s_count; i++) {
                if (s_targets[i].prof.host[0] == '\0') continue;
                IPAddress parsedHost;
                if (fromStr == s_targets[i].prof.host ||
                    (parsedHost.fromString(s_targets[i].prof.host) && parsedHost == fromIp)) {
                    if (s_targets[i].prof.token[0] != '\0' && strcmp(rxTok, s_targets[i].prof.token) != 0) {
                        authOk = false;
                    }
                    break;
                }
            }
            if (authOk) {
                if ((doc["reset"] | 0) != 0) {
                    RemoteBg_Engine().resetTapCalibration();
                } else {
                    const float med = doc["med"] | 0.85f;
                    const float th  = doc["th"]  | 0.46f;
                    const float ax  = doc["ax"]  | 1.0f;
                    const float ay  = doc["ay"]  | 0.0f;
                    const float az  = doc["az"]  | 0.0f;
                    RemoteBg_Engine().applyTapCalibration(med, th, ax, ay, az);
                }
                static constexpr const char* ACK = "{\"c\":\"tapcal_ack\",\"ok\":1}";
                if (s_udp.beginPacket(fromIp, fromPort)) {
                    s_udp.write((const uint8_t*)ACK, strlen(ACK));
                    s_udp.endPacket();
                }
            }
            continue;
        }
        if (cmd != "pong" && cmd != "beacon") continue;

        const IPAddress fromIp = s_udp.remoteIP();
        const String fromStr = fromIp.toString();
        const char* rname = doc["name"] | "";
        const char* osStr = doc["os"] | "";
        const uint8_t osType = (strcmp(osStr, "atv") == 0) ? 1 : 0;
        uint16_t peerPort = doc["port"] | LELA_REMOTE_DEFAULT_PORT;
        if (peerPort == 0) peerPort = LELA_REMOTE_DEFAULT_PORT;
        const bool authReq = doc["auth"] | false;
        const uint32_t nowMs = millis();

        // Discovered-Peers-Liste aktualisieren (nach IP dedupliziert)
        bool foundDisc = false;
        for (uint8_t d = 0; d < s_discCount; d++) {
            if (fromStr == s_disc[d].ip) {
                strlcpy(s_disc[d].name, rname[0] ? rname : fromStr.c_str(), sizeof(s_disc[d].name));
                s_disc[d].port = peerPort;
                s_disc[d].osType = osType;
                s_disc[d].authRequired = authReq;
                s_disc[d].lastSeenMs = nowMs;
                foundDisc = true;
                break;
            }
        }
        if (!foundDisc && s_discCount < MAX_DISCOVERED_PEERS) {
            RemoteDiscoveredPeer& dp = s_disc[s_discCount++];
            memset(&dp, 0, sizeof(dp));
            strlcpy(dp.ip, fromStr.c_str(), sizeof(dp.ip));
            strlcpy(dp.name, rname[0] ? rname : fromStr.c_str(), sizeof(dp.name));
            dp.port = peerPort;
            dp.osType = osType;
            dp.authRequired = authReq;
            dp.lastSeenMs = nowMs;
            Serial.printf("[LelaRemote] Entdeckt: %s (%s:%u, %s)\n",
                          dp.name, dp.ip, (unsigned)dp.port, osType == 1 ? "atv" : "win");
        }

        bool matchedTarget = false;
        for (uint8_t i = 0; i < s_count; i++) {
            if (s_targets[i].prof.host[0] == '\0') continue;
            IPAddress parsedHost;
            if (fromStr == s_targets[i].prof.host ||
                (parsedHost.fromString(s_targets[i].prof.host) && parsedHost == fromIp)) {
                s_targets[i].lastPongMs = nowMs;
                strlcpy(s_targets[i].pongName, rname, sizeof(s_targets[i].pongName));
                if (s_targets[i].prof.port != peerPort) {
                    s_targets[i].prof.port = peerPort;
                    saveAll();
                }
                matchedTarget = true;
            }
        }

        // Unkonfiguriertes Standard-Profil passenden Typs automatisch binden
        if (!matchedTarget) {
            for (uint8_t i = 0; i < s_count; i++) {
                if (s_targets[i].prof.host[0] == '\0' && s_targets[i].prof.osType == osType) {
                    strlcpy(s_targets[i].prof.host, fromStr.c_str(), sizeof(s_targets[i].prof.host));
                    s_targets[i].prof.port = peerPort;
                    if (rname[0]) strlcpy(s_targets[i].prof.name, rname, sizeof(s_targets[i].prof.name));
                    s_targets[i].lastPongMs = nowMs;
                    strlcpy(s_targets[i].pongName, rname, sizeof(s_targets[i].pongName));
                    saveAll();
                    Serial.printf("[LelaRemote] Auto-Ziel gebunden: %s (%s:%u)\n",
                                  s_targets[i].prof.name, s_targets[i].prof.host, (unsigned)peerPort);
                    break;
                }
            }
        }
    }
}

void LelaRemote_DiscoverBroadcast(uint16_t port) {
    // Abgelaufene Eintraege (> 20s) entfernen, aktive Beacons behalten
    const uint32_t nowMs = millis();
    uint8_t keep = 0;
    for (uint8_t d = 0; d < s_discCount; d++) {
        if (nowMs - s_disc[d].lastSeenMs < 20000UL) {
            if (keep != d) s_disc[keep] = s_disc[d];
            keep++;
        }
    }
    s_discCount = keep;

    if (WiFi.status() != WL_CONNECTED) return;
    ensureUdp();
    if (!s_udpStarted) return;
    if (port == 0) port = LELA_REMOTE_DEFAULT_PORT;

    static constexpr const char* DISCOVER_MSG = "{\"c\":\"ping\",\"discover\":1}";
    const IPAddress subBcast = WiFi.broadcastIP();
    if (subBcast != IPAddress(0, 0, 0, 0) && subBcast != IPAddress(255, 255, 255, 255)) {
        if (s_udp.beginPacket(subBcast, port)) {
            s_udp.write((const uint8_t*)DISCOVER_MSG, strlen(DISCOVER_MSG));
            s_udp.endPacket();
        }
    }
    if (s_udp.beginPacket(IPAddress(255, 255, 255, 255), port)) {
        s_udp.write((const uint8_t*)DISCOVER_MSG, strlen(DISCOVER_MSG));
        s_udp.endPacket();
    }
}

uint8_t LelaRemote_DiscoveredCount() { return s_discCount; }

bool LelaRemote_GetDiscovered(uint8_t idx, RemoteDiscoveredPeer* out) {
    if (idx >= s_discCount || !out) return false;
    *out = s_disc[idx];
    return true;
}

int LelaRemote_AdoptDiscovered(uint8_t discIdx) {
    if (discIdx >= s_discCount) return -1;
    const RemoteDiscoveredPeer& dp = s_disc[discIdx];

    for (uint8_t i = 0; i < s_count; i++) {
        if (strcmp(s_targets[i].prof.host, dp.ip) == 0) {
            s_targets[i].lastPongMs = millis();
            strlcpy(s_targets[i].pongName, dp.name, sizeof(s_targets[i].pongName));
            return (int)i;
        }
    }
    for (uint8_t i = 0; i < s_count; i++) {
        if (s_targets[i].prof.host[0] == '\0' && s_targets[i].prof.osType == dp.osType) {
            strlcpy(s_targets[i].prof.host, dp.ip, sizeof(s_targets[i].prof.host));
            s_targets[i].prof.port = dp.port ? dp.port : LELA_REMOTE_DEFAULT_PORT;
            if (dp.name[0]) strlcpy(s_targets[i].prof.name, dp.name, sizeof(s_targets[i].prof.name));
            s_targets[i].lastPongMs = millis();
            strlcpy(s_targets[i].pongName, dp.name, sizeof(s_targets[i].pongName));
            saveAll();
            return (int)i;
        }
    }
    RemoteTargetProfile np = {};
    strlcpy(np.name, dp.name[0] ? dp.name : dp.ip, sizeof(np.name));
    strlcpy(np.host, dp.ip, sizeof(np.host));
    np.port = dp.port ? dp.port : LELA_REMOTE_DEFAULT_PORT;
    np.osType = dp.osType;
    const int idx = LelaRemote_AddProfile(np);
    if (idx >= 0) {
        s_targets[idx].lastPongMs = millis();
        strlcpy(s_targets[idx].pongName, dp.name, sizeof(s_targets[idx].pongName));
    }
    return idx;
}

uint8_t LelaRemote_Count() { return s_count; }

bool LelaRemote_GetCopy(uint8_t idx, RemoteTargetProfile* out) {
    if (idx >= s_count || !out) return false;
    *out = s_targets[idx].prof;
    return true;
}

bool LelaRemote_SaveProfile(uint8_t idx, const RemoteTargetProfile& prof) {
    if (idx >= s_count) return false;
    s_targets[idx].prof = prof;
    if (s_targets[idx].prof.port == 0) s_targets[idx].prof.port = LELA_REMOTE_DEFAULT_PORT;
    s_targets[idx].lastPongMs = 0;
    return saveAll();
}

int LelaRemote_AddProfile(const RemoteTargetProfile& prof) {
    if (s_count >= MAX_REMOTE_TARGETS) return -1;
    const uint8_t idx = s_count++;
    memset(&s_targets[idx], 0, sizeof(TargetEntry));
    s_targets[idx].prof = prof;
    if (s_targets[idx].prof.port == 0) s_targets[idx].prof.port = LELA_REMOTE_DEFAULT_PORT;
    saveAll();
    return (int)idx;
}

bool LelaRemote_DeleteProfile(uint8_t idx) {
    if (s_count <= 1 || idx >= s_count) return false;
    for (uint8_t i = idx; i + 1 < s_count; i++) {
        s_targets[i] = s_targets[i + 1];
    }
    s_count--;
    memset(&s_targets[s_count], 0, sizeof(TargetEntry));
    return saveAll();
}

int LelaRemote_ResolveIndex(const String& idOrName) {
    if (idOrName.length() == 0) return 0;
    bool numeric = true;
    for (size_t i = 0; i < idOrName.length(); i++) {
        if (!isdigit((unsigned char)idOrName[i])) { numeric = false; break; }
    }
    if (numeric) {
        const int v = idOrName.toInt();
        return (v >= 0 && v < (int)s_count) ? v : 0;
    }
    for (uint8_t i = 0; i < s_count; i++) {
        if (idOrName.equalsIgnoreCase(s_targets[i].prof.name)) return (int)i;
    }
    return 0;
}

bool LelaRemote_IsOnline(uint8_t idx) {
    if (idx >= s_count || s_targets[idx].lastPongMs == 0) return false;
    return (millis() - s_targets[idx].lastPongMs) < 15000UL;
}

bool LelaRemote_AnyOnline() {
    for (uint8_t i = 0; i < s_count; i++) {
        if (LelaRemote_IsOnline(i)) return true;
    }
    const uint32_t nowMs = millis();
    for (uint8_t d = 0; d < s_discCount; d++) {
        if (nowMs - s_disc[d].lastSeenMs < 12000UL) return true;
    }
    return false;
}

String LelaRemote_LastPongName(uint8_t idx) {
    if (idx >= s_count) return "";
    return String(s_targets[idx].pongName);
}

void LelaRemote_Ping(uint8_t idx) {
    sendJson(idx, "{\"c\":\"ping\"");
}

void LelaRemote_SendMove(uint8_t idx, int dx, int dy) {
    if (dx == 0 && dy == 0) return;
    char buf[64];
    snprintf(buf, sizeof(buf), "{\"c\":\"move\",\"dx\":%d,\"dy\":%d", dx, dy);
    sendJson(idx, buf);
}

void LelaRemote_SendClick(uint8_t idx, uint8_t btn, uint8_t act) {
    char buf[64];
    snprintf(buf, sizeof(buf), "{\"c\":\"click\",\"b\":%u,\"a\":%u", (unsigned)btn, (unsigned)act);
    sendJson(idx, buf);
}

void LelaRemote_SendScroll(uint8_t idx, int dx, int dy) {
    if (dx == 0 && dy == 0) return;
    char buf[64];
    snprintf(buf, sizeof(buf), "{\"c\":\"scroll\",\"dx\":%d,\"dy\":%d", dx, dy);
    sendJson(idx, buf);
}

void LelaRemote_SendText(uint8_t idx, const char* utf8) {
    if (!utf8 || !utf8[0]) return;
    JsonDocument doc;
    doc["c"] = "text";
    doc["s"] = utf8;
    if (idx < s_count && s_targets[idx].prof.token[0] != '\0') {
        doc["t"] = s_targets[idx].prof.token;
    }
    String out;
    serializeJson(doc, out);
    if (idx < s_count && s_targets[idx].prof.host[0] != '\0' && WiFi.status() == WL_CONNECTED) {
        ensureUdp();
        if (s_udpStarted && s_udp.beginPacket(s_targets[idx].prof.host, s_targets[idx].prof.port)) {
            s_udp.write((const uint8_t*)out.c_str(), out.length());
            s_udp.endPacket();
        }
    }
}

void LelaRemote_SendHid(uint8_t idx, uint8_t mod, uint8_t hidKey) {
    char buf[64];
    snprintf(buf, sizeof(buf), "{\"c\":\"hid\",\"m\":%u,\"k\":%u", (unsigned)mod, (unsigned)hidKey);
    sendJson(idx, buf);
}

void LelaRemote_SendKey(uint8_t idx, const char* keyName) {
    if (!keyName || !keyName[0] || idx >= s_count) return;
    char buf[72];
    snprintf(buf, sizeof(buf), "{\"c\":\"key\",\"n\":\"%s\"", keyName);
    const bool sentUdp = sendJson(idx, buf);
    // HA Fallback falls kein Companion-Host gesetzt ist (oder offenes Android-TV remote.*)
    if ((!sentUdp || !LelaRemote_IsOnline(idx)) && s_targets[idx].prof.haEntity[0] != '\0') {
        const char* haCmd = mapHaRemoteCmd(keyName);
        if (haCmd) {
            char dataJson[96];
            snprintf(dataJson, sizeof(dataJson), "{\"command\":\"%s\"}", haCmd);
            HaWebsocketLogic_CallServiceWithData("remote", "send_command", s_targets[idx].prof.haEntity, dataJson);
        }
    }
}

void LelaRemote_SendTapDiag(uint8_t idx, const AirTapDiag& d, float effThresh, bool calibrated) {
    char buf[224];
    snprintf(buf, sizeof(buf),
             "{\"c\":\"tapdiag\",\"sh\":%.3f,\"pw\":%.1f,\"pow\":%.1f,\"ma\":%.3f,"
             "\"gd\":%.4f,\"ax\":%.2f,\"ok\":%d,\"rsn\":\"%s\",\"th\":%.3f,"
             "\"cal\":%d,\"hx\":%.3f,\"hy\":%.3f,\"hz\":%.3f",
             d.peakSh, d.preWMed, d.postWMax, d.minPreA, d.gdCross, d.axisDot,
             d.passed ? 1 : 0, d.reason, effThresh, calibrated ? 1 : 0,
             d.hpN[0], d.hpN[1], d.hpN[2]);
    sendJson(idx, buf);
}
