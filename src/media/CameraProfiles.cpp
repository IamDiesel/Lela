#include "CameraProfiles.h"
#include "SharedData.h"
#include "secrets.h"
#include <Preferences.h>
#include <freertos/FreeRTOS.h>
#include <freertos/portmacro.h>
#include <string.h>
#include <stdio.h>

#ifndef SECRET_CAM_STARTER_PORT
#define SECRET_CAM_STARTER_PORT CAM_STARTER_PORT_DEFAULT
#endif
#ifndef SECRET_CAM_STARTER_TOKEN
#define SECRET_CAM_STARTER_TOKEN ""
#endif

namespace {

constexpr const char* NVS_NS      = "camprof";
constexpr const char* KEY_CNT     = "cnt";
constexpr const char* KEY_ACT     = "act";
constexpr uint32_t    PROF_MAGIC  = 0x4C454350u;   // "LECP"
constexpr uint16_t    PROF_VER    = 1;

struct StoredProfileV1 {
    uint32_t      magic;
    uint16_t      version;
    uint16_t      reserved;
    CameraProfile prof;
};

portMUX_TYPE  s_mux = portMUX_INITIALIZER_UNLOCKED;
CameraProfile s_profiles[MAX_CAMERA_PROFILES];
uint8_t       s_count  = 0;
uint8_t       s_active = 0;
bool          s_inited = false;

template <size_t N>
void copyStr(char (&dst)[N], const char* src) {
    if (!src) { dst[0] = '\0'; return; }
    strncpy(dst, src, N - 1);
    dst[N - 1] = '\0';
}

void keyForIndex(uint8_t idx, char* out, size_t len) {
    snprintf(out, len, "p%u", (unsigned)idx);
}

void sanitizeProfile(CameraProfile* p, uint8_t fallbackIdx) {
    if (!p) return;
    p->name[sizeof(p->name) - 1]                 = '\0';
    p->babyIp[sizeof(p->babyIp) - 1]             = '\0';
    p->starterToken[sizeof(p->starterToken) - 1] = '\0';
    p->videoUrl[sizeof(p->videoUrl) - 1]         = '\0';
    p->authUser[sizeof(p->authUser) - 1]         = '\0';
    p->authPass[sizeof(p->authPass) - 1]         = '\0';
    p->audioUrl[sizeof(p->audioUrl) - 1]         = '\0';

    if ((uint8_t)p->type > (uint8_t)CameraType::HttpSnapshot) {
        p->type = CameraType::BabyCam;
    }
    if (p->name[0] == '\0') {
        snprintf(p->name, sizeof(p->name),
                 p->type == CameraType::BabyCam ? "BabyCam" : "Kamera %u",
                 (unsigned)(fallbackIdx + 1));
    }
    if (p->snapshotMaxFps < 1 || p->snapshotMaxFps > 20) {
        p->snapshotMaxFps = 10;
    }
    if ((uint8_t)p->audioMode > (uint8_t)ProfileAudioMode::HttpAac) {
        p->audioMode = ProfileAudioMode::None;
    }
    if (p->type != CameraType::BabyCam && p->audioMode == ProfileAudioMode::BabyCamUdp) {
        p->audioMode = (p->audioUrl[0] != '\0') ? ProfileAudioMode::HttpPcm : ProfileAudioMode::None;
    }
    if (p->audioPcmRate < 8000 || p->audioPcmRate > 48000) {
        p->audioPcmRate = AUDIO_PCM_RATE_DEFAULT;
    }
    if (p->audioPcmChannels != 2) {
        p->audioPcmChannels = 1;
    }
    if (p->audioUdpPortIn == 0)  p->audioUdpPortIn  = AUDIO_UDP_PORT_IN_DEFAULT;
    if (p->audioUdpPortOut == 0) p->audioUdpPortOut = AUDIO_UDP_PORT_OUT_DEFAULT;
    p->pttMode = (p->type == CameraType::BabyCam && p->audioMode == ProfileAudioMode::BabyCamUdp)
                     ? ProfilePttMode::BabyCamUdp
                     : ProfilePttMode::None;
}

void writeSlotNvs(Preferences& p, uint8_t idx, const CameraProfile& prof) {
    StoredProfileV1 rec = {};
    rec.magic   = PROF_MAGIC;
    rec.version = PROF_VER;
    rec.prof    = prof;
    char key[8];
    keyForIndex(idx, key, sizeof(key));
    p.putBytes(key, &rec, sizeof(rec));
}

bool readSlotNvs(Preferences& p, uint8_t idx, CameraProfile* out) {
    char key[8];
    keyForIndex(idx, key, sizeof(key));
    if (!p.isKey(key)) return false;
    StoredProfileV1 rec = {};
    if (p.getBytes(key, &rec, sizeof(rec)) != sizeof(rec)) return false;
    if (rec.magic != PROF_MAGIC || rec.version != PROF_VER) return false;
    *out = rec.prof;
    sanitizeProfile(out, idx);
    return true;
}

void persistAllNvs() {
    Preferences p;
    if (!p.begin(NVS_NS, false)) return;
    p.putUChar(KEY_CNT, s_count);
    p.putUChar(KEY_ACT, s_active);
    for (uint8_t i = 0; i < s_count; i++) {
        writeSlotNvs(p, i, s_profiles[i]);
    }
    p.end();
}

// Aktives Profil in historische SharedData-Variablen und "catmat"-NVS spiegeln,
// damit bestehende Aufrufer (z.B. CameraScanner/BabyCamApi) konsistent bleiben.
void syncActiveToLegacy(bool writeNvs) {
    CameraProfile prof;
    CameraProfiles_GetActiveCopy(&prof);

    const bool isBaby = (prof.type == CameraType::BabyCam);
    useCustomUrls = !isBaby;
    if (prof.babyIp[0] != '\0') streamIp = prof.babyIp;
    else if (isBaby)            streamIp = SECRET_STREAM_IP;
    camStarterPort  = prof.starterPort;
    camStarterToken = prof.starterToken;
    camEntity       = (prof.videoUrl[0] != '\0') ? String(prof.videoUrl) : String(SECRET_CAM_SNAPSHOT_PATH);

    if (prof.audioMode == ProfileAudioMode::BabyCamUdp) {
        audioSource = AUDIO_SRC_BABYCAM_UDP;
    } else if (prof.audioMode == ProfileAudioMode::HttpAac) {
        audioSource = AUDIO_SRC_HTTP;
        audioFormat = AUDIO_FMT_AAC;
    } else if (prof.audioMode == ProfileAudioMode::HttpPcm) {
        audioSource = AUDIO_SRC_HTTP;
        audioFormat = AUDIO_FMT_PCM16;
    } else {
        audioSource = isBaby ? AUDIO_SRC_BABYCAM_UDP : AUDIO_SRC_HTTP;
    }
    audioPcmRate     = prof.audioPcmRate;
    audioPcmChannels = prof.audioPcmChannels;
    audioUdpPortIn   = prof.audioUdpPortIn;
    audioUdpPortOut  = prof.audioUdpPortOut;
    babyStreamUrl    = (prof.audioUrl[0] != '\0') ? String(prof.audioUrl) : String(SECRET_BABY_STREAM_URL);

    if (!writeNvs) return;
    Preferences prefs;
    if (!prefs.begin("catmat", false)) return;
    prefs.putBool("useCstUrl", useCustomUrls);
    if (prof.babyIp[0] != '\0') prefs.putString("strIp", prof.babyIp);
    prefs.putInt("camStPort", camStarterPort);
    if (prof.starterToken[0] != '\0') prefs.putString("camStTok", prof.starterToken);
    else if (prefs.isKey("camStTok")) prefs.remove("camStTok");
    if (prof.videoUrl[0] != '\0') prefs.putString("camEntity", prof.videoUrl);
    else if (prefs.isKey("camEntity")) prefs.remove("camEntity");

    prefs.putInt("audSrc", audioSource);
    prefs.putInt("audioFmt", audioFormat);
    prefs.putInt("audRate", audioPcmRate);
    prefs.putInt("audCh", audioPcmChannels);
    prefs.putInt("audPIn", audioUdpPortIn);
    prefs.putInt("audPOut", audioUdpPortOut);
    if (prof.audioUrl[0] != '\0') prefs.putString("babyUrl", prof.audioUrl);
    else if (prefs.isKey("babyUrl")) prefs.remove("babyUrl");
    prefs.end();
}

CameraProfile buildMigratedProfile() {
    CameraProfile p;
    CameraProfiles_SetDefaults(&p, useCustomUrls ? CameraType::HttpMjpeg : CameraType::BabyCam);
    copyStr(p.name, useCustomUrls ? "Kamera 1" : "BabyCam");
    copyStr(p.babyIp, streamIp.c_str());
    p.starterPort = (uint16_t)camStarterPort;
    copyStr(p.starterToken, camStarterToken.c_str());
    copyStr(p.videoUrl, camEntity.c_str());
    copyStr(p.audioUrl, babyStreamUrl.c_str());
    p.audioPcmRate     = (uint32_t)audioPcmRate;
    p.audioPcmChannels = (uint8_t)audioPcmChannels;
    p.audioUdpPortIn   = (uint16_t)audioUdpPortIn;
    p.audioUdpPortOut  = (uint16_t)audioUdpPortOut;
    if (audioSource == AUDIO_SRC_BABYCAM_UDP && p.type == CameraType::BabyCam) {
        p.audioMode = ProfileAudioMode::BabyCamUdp;
    } else if (audioSource == AUDIO_SRC_HTTP) {
        p.audioMode = (audioFormat == AUDIO_FMT_AAC) ? ProfileAudioMode::HttpAac : ProfileAudioMode::HttpPcm;
    } else {
        p.audioMode = ProfileAudioMode::None;
    }
    sanitizeProfile(&p, 0);
    return p;
}

} // namespace

void CameraProfiles_SetDefaults(CameraProfile* out, CameraType type) {
    if (!out) return;
    memset(out, 0, sizeof(*out));
    out->type = type;
    copyStr(out->name, type == CameraType::BabyCam ? "BabyCam" : "Kamera");
    copyStr(out->babyIp, SECRET_STREAM_IP);
    out->starterPort = SECRET_CAM_STARTER_PORT;
    copyStr(out->starterToken, SECRET_CAM_STARTER_TOKEN);
    out->snapshotMaxFps   = 10;
    out->audioMode        = (type == CameraType::BabyCam) ? ProfileAudioMode::BabyCamUdp : ProfileAudioMode::None;
    out->audioPcmRate     = AUDIO_PCM_RATE_DEFAULT;
    out->audioPcmChannels = 1;
    out->audioUdpPortIn   = AUDIO_UDP_PORT_IN_DEFAULT;
    out->audioUdpPortOut  = AUDIO_UDP_PORT_OUT_DEFAULT;
    out->pttMode          = (type == CameraType::BabyCam) ? ProfilePttMode::BabyCamUdp : ProfilePttMode::None;
}

void CameraProfiles_Init() {
    Preferences p;
    bool loaded = false;
    if (p.begin(NVS_NS, true)) {
        if (p.isKey(KEY_CNT)) {
            uint8_t cnt = p.getUChar(KEY_CNT, 0);
            uint8_t act = p.getUChar(KEY_ACT, 0);
            if (cnt >= 1 && cnt <= MAX_CAMERA_PROFILES) {
                bool ok = true;
                portENTER_CRITICAL(&s_mux);
                for (uint8_t i = 0; i < cnt; i++) {
                    if (!readSlotNvs(p, i, &s_profiles[i])) {
                        ok = false;
                        break;
                    }
                }
                if (ok) {
                    s_count  = cnt;
                    s_active = (act < cnt) ? act : 0;
                    loaded   = true;
                }
                portEXIT_CRITICAL(&s_mux);
            }
        }
        p.end();
    }

    if (!loaded) {
        CameraProfile migrated = buildMigratedProfile();
        portENTER_CRITICAL(&s_mux);
        s_profiles[0] = migrated;
        s_count       = 1;
        s_active      = 0;
        portEXIT_CRITICAL(&s_mux);
        persistAllNvs();
        Serial.printf("[Profiles] Aus Legacy-Einstellungen migriert: '%s' (Typ %u).\n",
                      migrated.name, (unsigned)migrated.type);
    }

    s_inited = true;
    syncActiveToLegacy(false);
}

uint8_t CameraProfiles_Count() {
    portENTER_CRITICAL(&s_mux);
    uint8_t c = s_count;
    portEXIT_CRITICAL(&s_mux);
    return c;
}

uint8_t CameraProfiles_GetActiveIndex() {
    portENTER_CRITICAL(&s_mux);
    uint8_t a = s_active;
    portEXIT_CRITICAL(&s_mux);
    return a;
}

bool CameraProfiles_SetActive(uint8_t idx) {
    portENTER_CRITICAL(&s_mux);
    if (idx >= s_count) {
        portEXIT_CRITICAL(&s_mux);
        return false;
    }
    s_active = idx;
    portEXIT_CRITICAL(&s_mux);

    Preferences p;
    if (p.begin(NVS_NS, false)) {
        p.putUChar(KEY_ACT, idx);
        p.end();
    }
    syncActiveToLegacy(true);
    return true;
}

bool CameraProfiles_GetCopy(uint8_t idx, CameraProfile* out) {
    if (!out) return false;
    portENTER_CRITICAL(&s_mux);
    if (idx >= s_count) {
        portEXIT_CRITICAL(&s_mux);
        return false;
    }
    *out = s_profiles[idx];
    portEXIT_CRITICAL(&s_mux);
    return true;
}

void CameraProfiles_GetActiveCopy(CameraProfile* out) {
    if (!out) return;
    if (!s_inited) {
        CameraProfiles_SetDefaults(out, CameraType::BabyCam);
        return;
    }
    portENTER_CRITICAL(&s_mux);
    const uint8_t idx = (s_active < s_count) ? s_active : 0;
    if (s_count > 0) *out = s_profiles[idx];
    else             CameraProfiles_SetDefaults(out, CameraType::BabyCam);
    portEXIT_CRITICAL(&s_mux);
}

bool CameraProfiles_SaveProfile(uint8_t idx, const CameraProfile& profile) {
    CameraProfile clean = profile;
    sanitizeProfile(&clean, idx);

    portENTER_CRITICAL(&s_mux);
    if (idx >= s_count) {
        portEXIT_CRITICAL(&s_mux);
        return false;
    }
    s_profiles[idx] = clean;
    const bool wasActive = (idx == s_active);
    portEXIT_CRITICAL(&s_mux);

    Preferences p;
    if (p.begin(NVS_NS, false)) {
        writeSlotNvs(p, idx, clean);
        p.end();
    }
    if (wasActive) syncActiveToLegacy(true);
    return true;
}

int CameraProfiles_AddProfile(const CameraProfile& profile) {
    portENTER_CRITICAL(&s_mux);
    if (s_count >= MAX_CAMERA_PROFILES) {
        portEXIT_CRITICAL(&s_mux);
        return -1;
    }
    const uint8_t idx = s_count;
    CameraProfile clean = profile;
    sanitizeProfile(&clean, idx);
    s_profiles[idx] = clean;
    s_count++;
    portEXIT_CRITICAL(&s_mux);

    Preferences p;
    if (p.begin(NVS_NS, false)) {
        p.putUChar(KEY_CNT, s_count);
        writeSlotNvs(p, idx, clean);
        p.end();
    }
    return (int)idx;
}

bool CameraProfiles_DeleteProfile(uint8_t idx) {
    portENTER_CRITICAL(&s_mux);
    if (s_count <= 1 || idx >= s_count) {
        portEXIT_CRITICAL(&s_mux);
        return false;
    }
    for (uint8_t i = idx; i + 1 < s_count; i++) {
        s_profiles[i] = s_profiles[i + 1];
    }
    s_count--;
    if (s_active == idx)      s_active = 0;
    else if (s_active > idx)  s_active--;
    portEXIT_CRITICAL(&s_mux);

    persistAllNvs();
    Preferences p;
    if (p.begin(NVS_NS, false)) {
        char key[8];
        keyForIndex(s_count, key, sizeof(key));
        if (p.isKey(key)) p.remove(key);
        p.end();
    }
    syncActiveToLegacy(true);
    return true;
}

CameraCapabilities CameraProfiles_GetCaps(const CameraProfile& profile) {
    CameraCapabilities caps = {};
    const bool isBaby = (profile.type == CameraType::BabyCam);
    caps.hasBabyCamApi    = isBaby;
    caps.hasBattery       = isBaby;
    caps.hasResolutionApi = isBaby;
    caps.hasStarter       = isBaby && (profile.starterPort > 0);
    caps.hasAudio         = (profile.audioMode != ProfileAudioMode::None);
    caps.hasPtt           = isBaby && (profile.audioMode == ProfileAudioMode::BabyCamUdp);
    return caps;
}

CameraCapabilities CameraProfiles_ActiveCaps() {
    CameraProfile active;
    CameraProfiles_GetActiveCopy(&active);
    return CameraProfiles_GetCaps(active);
}
