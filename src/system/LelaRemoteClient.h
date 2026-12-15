#pragma once
// ==============================================================================
// LelaRemoteClient - UDP-Client fuer Touchmaus, Air-Mouse & Fernbedienung
// ==============================================================================
// Verwaltet bis zu 6 Zielgeraete (/remote_targets.json in LittleFS) und sendet
// Maus-, Scroll-, Text-, HID- und Tastenbefehle per UDP an LelaRemote-Companions
// (Windows / Android TV), optional mit Fallback auf Home Assistant remote.*.
// ==============================================================================

#include <Arduino.h>

struct AirTapDiag;

struct RemoteTargetProfile {
    char     name[32];
    char     host[64];
    uint16_t port;
    char     token[48];
    uint8_t  osType;      // 0 = Windows, 1 = Android TV
    char     haEntity[64];
};

struct RemoteDiscoveredPeer {
    char     ip[24];
    char     name[32];
    uint16_t port;
    uint8_t  osType;      // 0 = Windows, 1 = Android TV
    bool     authRequired;
    uint32_t lastSeenMs;
};

static constexpr uint8_t MAX_REMOTE_TARGETS = 6;
static constexpr uint8_t MAX_DISCOVERED_PEERS = 8;
static constexpr uint16_t LELA_REMOTE_DEFAULT_PORT = 8765;
static constexpr uint16_t LELA_REMOTE_DISCOVERY_PORT = 8766;

void LelaRemote_Init();
void LelaRemote_Update();

uint8_t LelaRemote_Count();
bool    LelaRemote_GetCopy(uint8_t idx, RemoteTargetProfile* out);
bool    LelaRemote_SaveProfile(uint8_t idx, const RemoteTargetProfile& prof);
int     LelaRemote_AddProfile(const RemoteTargetProfile& prof);
bool    LelaRemote_DeleteProfile(uint8_t idx);
int     LelaRemote_ResolveIndex(const String& idOrName);

void    LelaRemote_DiscoverBroadcast(uint16_t port = LELA_REMOTE_DEFAULT_PORT);
uint8_t LelaRemote_DiscoveredCount();
bool    LelaRemote_GetDiscovered(uint8_t idx, RemoteDiscoveredPeer* out);
int     LelaRemote_AdoptDiscovered(uint8_t discIdx);

bool    LelaRemote_IsOnline(uint8_t idx);
bool    LelaRemote_AnyOnline();
String  LelaRemote_LastPongName(uint8_t idx);

void LelaRemote_Ping(uint8_t idx);
void LelaRemote_SendMove(uint8_t idx, int dx, int dy);
void LelaRemote_SendClick(uint8_t idx, uint8_t btn, uint8_t act);
void LelaRemote_SendScroll(uint8_t idx, int dx, int dy);
void LelaRemote_SendText(uint8_t idx, const char* utf8);
void LelaRemote_SendHid(uint8_t idx, uint8_t mod, uint8_t hidKey);
void LelaRemote_SendKey(uint8_t idx, const char* keyName);
void LelaRemote_SendTapDiag(uint8_t idx, const AirTapDiag& d, float effThresh, bool calibrated);
