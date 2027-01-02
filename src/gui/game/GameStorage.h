#pragma once
// ==============================================================================
// GameStorage - Dual-Storage (microSD via SDMMC Slot 0 + LittleFS Fallback)
//               + NVS-Highscores pro Spiel-ID
// ==============================================================================

#include <stddef.h>
#include <stdint.h>
#include <vector>

enum class GameSource : uint8_t {
    Builtin  = 0,
    SdCard   = 1,
    LittleFs = 2,
};

struct GameEntry {
    char       id[40];
    char       title[48];
    char       subtitle[80];
    char       author[32];
    char       version[16];
    char       controls[16];   // "platformer", "dpad", "tap", "none"
    char       basePath[96];   // "/sdcard/games/<id>" oder "/games/<id>" (LittleFS)
    uint32_t   accentHex;
    GameSource source;
    bool       hasIcon;
};

// Mountet/Unmounted die Tab5 microSD-Karte ueber ESP-IDF SDMMC Slot 0 (GPIO 39..44,
// LDO Kanal 4). Kollidiert NICHT mit ESP32-C6 WLAN auf Slot 1.
bool GameStorage_MountSD();
void GameStorage_UnmountSD();
bool GameStorage_IsSdMounted();
bool GameStorage_GetSdSpace(uint64_t* totalBytes, uint64_t* freeBytes);

// True, wenn auf SD oder LittleFS geschrieben werden kann (`*outIsSd` zeigt Ziel).
bool GameStorage_HasWritableTarget(bool* outIsSd);

// Scannt Built-in ("builtin_lola") + /sdcard/games/* + LittleFS /games/*.
void GameStorage_Scan(std::vector<GameEntry>& out);

// Prueft ID (nur [a-zA-Z0-9_-], max 36 Zeichen) und relativen Pfad (kein "..", kein "\").
bool GameStorage_ValidId(const char* id);
bool GameStorage_SafeRelPath(const char* relPath, char* outClean, size_t outSize);

// Liest eine Datei eines Spiels in einen PSRAM-Puffer (Aufrufer gibt mit free() frei).
//! Liest eine Datei in Bloecken gerader Laenge, ohne sie ganz in den Speicher zu holen. onBlock: false bricht ab.
typedef bool (*GameStorageBlockFn)(void* ctx, const uint8_t* data, size_t len);
bool GameStorage_StreamFile(const GameEntry& entry, const char* relPath, GameStorageBlockFn onBlock, void* ctx);

bool GameStorage_ReadFile(const GameEntry& entry, const char* relPath,
                          uint8_t** outBuf, size_t* outSize,
                          size_t maxBytes = 2u * 1024u * 1024u);

// Schreibt oder haengt eine Spieledatei per WLAN-Upload an (SD bevorzugt, sonst LittleFS).
bool GameStorage_WriteGameFile(const char* gameId, const char* relPath,
                               const uint8_t* data, size_t len, bool append,
                               bool* outToSd = nullptr);

// Loescht einen kompletten Spieleordner (Builtin wird abgewiesen).
bool GameStorage_DeleteGame(const char* gameId, GameSource source);

// NVS-Highscores je Spiel-ID ("builtin_lola" liest/schreibt kompatibel zu lola_game/hi).
int  GameStorage_LoadHighScore(const char* gameId);
void GameStorage_SaveHighScore(const char* gameId, int score);
