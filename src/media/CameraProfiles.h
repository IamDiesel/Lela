#pragma once
#include <stdint.h>
#include <stddef.h>

// ==============================================================================
// CameraProfiles - Verwaltung mehrerer Kamera- und Tonprofile (bis zu 6)
// ==============================================================================
// Jedes Profil buendelt Videoquelle (BabyCam-App oder HTTP-Stream/Snapshot),
// optional Basic Auth sowie die gekoppelte Tonquelle. Persistiert im NVS-
// Namensraum "camprof" (unabhaengig von LittleFS, laedt synchron in Data_Init).
// ==============================================================================

static constexpr uint8_t MAX_CAMERA_PROFILES = 6;

enum class CameraType : uint8_t {
    BabyCam      = 0,
    HttpMjpeg    = 1,
    HttpSnapshot = 2,
};

enum class ProfileAudioMode : uint8_t {
    None       = 0,
    BabyCamUdp = 1,   // Nur fuer CameraType::BabyCam
    HttpPcm    = 2,
    HttpAac    = 3,
};

enum class ProfilePttMode : uint8_t {
    None       = 0,
    BabyCamUdp = 1,   // Platzhalter fuer spaetere PTT-Erweiterung auf Fremdkameras
};

struct CameraProfile {
    char             name[32];
    CameraType       type;
    char             babyIp[48];
    uint16_t         starterPort;
    char             starterToken[64];
    char             videoUrl[192];
    char             authUser[48];
    char             authPass[64];
    uint8_t          snapshotMaxFps;   // 1..20 (nur HttpSnapshot)
    ProfileAudioMode audioMode;
    char             audioUrl[192];
    uint32_t         audioPcmRate;
    uint8_t          audioPcmChannels;
    uint16_t         audioUdpPortIn;
    uint16_t         audioUdpPortOut;
    ProfilePttMode   pttMode;
};

struct CameraCapabilities {
    bool hasBabyCamApi;
    bool hasBattery;
    bool hasResolutionApi;
    bool hasStarter;
    bool hasPtt;
    bool hasAudio;
};

// Initialisiert den Profilspeicher (migriert beim ersten Start aus "catmat").
// In Data_Init() nach loadAudioSourceSettings() aufrufen.
void CameraProfiles_Init();

uint8_t CameraProfiles_Count();
uint8_t CameraProfiles_GetActiveIndex();
bool    CameraProfiles_SetActive(uint8_t idx);

bool CameraProfiles_GetCopy(uint8_t idx, CameraProfile* out);
void CameraProfiles_GetActiveCopy(CameraProfile* out);

bool CameraProfiles_SaveProfile(uint8_t idx, const CameraProfile& profile);
int  CameraProfiles_AddProfile(const CameraProfile& profile);
bool CameraProfiles_DeleteProfile(uint8_t idx);

CameraCapabilities CameraProfiles_GetCaps(const CameraProfile& profile);
CameraCapabilities CameraProfiles_ActiveCaps();

// Setzt vernuenftige Standardwerte fuer ein leeres Profil.
void CameraProfiles_SetDefaults(CameraProfile* out, CameraType type = CameraType::BabyCam);
