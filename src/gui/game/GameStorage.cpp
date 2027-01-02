#include "GameStorage.h"
#include "SdReadCache.h"

#include <Arduino.h>
#include <ArduinoJson.h>
#include <LittleFS.h>
#include <Preferences.h>
#include <dirent.h>
#include <esp_heap_caps.h>
#include <esp_littlefs.h>
#include <esp_vfs_fat.h>
#include <driver/sdmmc_host.h>
#include <sdmmc_cmd.h>
#include <sd_pwr_ctrl_by_on_chip_ldo.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

namespace {

static constexpr const char* SD_MOUNT_POINT = "/sdcard";
static constexpr const char* SD_GAMES_DIR   = "/sdcard/games";
static constexpr const char* LFS_PART_LABEL = "spiffs";
static constexpr const char* LFS_GAMES_DIR  = "/games";
static constexpr size_t      LFS_GAME_CAP   = 512u * 1024u; // Max 512 KB auf internem Flash

static sdmmc_card_t*          s_card    = nullptr;
static sd_pwr_ctrl_handle_t   s_pwrCtrl = nullptr;
static volatile bool            s_mounted    = false;
static volatile bool            s_spaceValid = false;
static volatile bool            s_spaceBusy  = false;
static uint64_t               s_sdTot      = 0;
static uint64_t               s_sdFre      = 0;

static bool isLittleFsReady() {
    return esp_littlefs_mounted(LFS_PART_LABEL);
}

static bool ensurePosixDir(const char* path) {
    struct stat st;
    if (stat(path, &st) == 0) return S_ISDIR(st.st_mode);
    return mkdir(path, 0775) == 0;
}

static void removePosixTree(const char* path) {
    struct stat st;
    if (stat(path, &st) != 0) return;
    if (!S_ISDIR(st.st_mode)) {
        unlink(path);
        return;
    }
    DIR* dir = opendir(path);
    if (dir) {
        struct dirent* ent;
        while ((ent = readdir(dir)) != nullptr) {
            if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
            char sub[256];
            snprintf(sub, sizeof(sub), "%s/%s", path, ent->d_name);
            removePosixTree(sub);
        }
        closedir(dir);
    }
    rmdir(path);
}

static void removeLfsTree(const char* path) {
    File f = LittleFS.open(path, "r");
    if (!f) return;
    const bool isDir = f.isDirectory();
    if (!isDir) {
        f.close();
        LittleFS.remove(path);
        return;
    }
    std::vector<String> children;
    while (true) {
        File ch = f.openNextFile();
        if (!ch) break;
        children.push_back(String(ch.path()));
        ch.close();
    }
    f.close();
    for (const String& c : children) {
        removeLfsTree(c.c_str());
    }
    LittleFS.rmdir(path);
}

static size_t measureLfsDirBytes(const char* path) {
    File d = LittleFS.open(path, "r");
    if (!d) return 0;
    if (!d.isDirectory()) {
        const size_t sz = (size_t)d.size();
        d.close();
        return sz;
    }
    size_t sum = 0;
    while (true) {
        File ch = d.openNextFile();
        if (!ch) break;
        const bool sub = ch.isDirectory();
        const size_t sz = (size_t)ch.size();
        String p = String(ch.path());
        ch.close();
        sum += sub ? measureLfsDirBytes(p.c_str()) : sz;
    }
    d.close();
    return sum;
}

static uint32_t parseAccent(const char* s, uint32_t defVal) {
    if (!s || !*s) return defVal;
    if (s[0] == '#') s++;
    else if (s[0] == '0' && (s[1] == 'x' || s[1] == 'X')) s += 2;
    char* end = nullptr;
    const unsigned long v = strtoul(s, &end, 16);
    if (end == s) return defVal;
    return (uint32_t)(v & 0xFFFFFFu);
}

static void makeNvsKey(const char* gameId, char outKey[16]) {
    uint32_t h = 2166136261u;
    for (const char* p = gameId; p && *p; p++) {
        h ^= (uint8_t)*p;
        h *= 16777619u;
    }
    snprintf(outKey, 16, "s_%08lx", (unsigned long)h);
}

static bool posixExists(const char* path) {
    struct stat st;
    return stat(path, &st) == 0;
}

static void parseEntryCommon(GameEntry& e, const uint8_t* jsonBytes, size_t jsonLen) {
    if (!jsonBytes || jsonLen == 0) return;
    JsonDocument doc;
    if (deserializeJson(doc, jsonBytes, jsonLen) != DeserializationError::Ok) return;
    const char* t = doc["title"] | "";
    const char* s = doc["subtitle"] | "";
    const char* a = doc["author"] | "";
    const char* v = doc["version"] | "";
    const char* c = doc["controls"] | "";
    const char* col = doc["color"] | "";
    if (*t) snprintf(e.title, sizeof(e.title), "%s", t);
    if (*s) snprintf(e.subtitle, sizeof(e.subtitle), "%s", s);
    if (*a) snprintf(e.author, sizeof(e.author), "%s", a);
    if (*v) snprintf(e.version, sizeof(e.version), "%s", v);
    if (*c) snprintf(e.controls, sizeof(e.controls), "%s", c);
    if (*col) e.accentHex = parseAccent(col, e.accentHex);
}

static void scanPosixDir(std::vector<GameEntry>& out, const char* rootDir) {
    DIR* dir = opendir(rootDir);
    if (!dir) return;
    struct dirent* ent;
    while ((ent = readdir(dir)) != nullptr) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        if (!GameStorage_ValidId(ent->d_name)) continue;

        char base[96];
        snprintf(base, sizeof(base), "%s/%s", rootDir, ent->d_name);
        struct stat st;
        if (stat(base, &st) != 0 || !S_ISDIR(st.st_mode)) continue;

        char mainLua[128];
        snprintf(mainLua, sizeof(mainLua), "%s/main.lua", base);
        if (!posixExists(mainLua)) continue;

        GameEntry e = {};
        snprintf(e.id, sizeof(e.id), "%s", ent->d_name);
        snprintf(e.title, sizeof(e.title), "%s", ent->d_name);
        snprintf(e.subtitle, sizeof(e.subtitle), "Lua-Spiel von SD-Karte");
        snprintf(e.author, sizeof(e.author), "SD-Karte");
        snprintf(e.version, sizeof(e.version), "1.0");
        snprintf(e.controls, sizeof(e.controls), "platformer");
        snprintf(e.basePath, sizeof(e.basePath), "%s", base);
        e.accentHex = 0x10B981;
        e.source = GameSource::SdCard;

        char iconPath[128];
        snprintf(iconPath, sizeof(iconPath), "%s/icon.png", base);
        e.hasIcon = posixExists(iconPath);

        uint8_t* jbuf = nullptr;
        size_t jlen = 0;
        if (GameStorage_ReadFile(e, "game.json", &jbuf, &jlen, 16 * 1024)) {
            parseEntryCommon(e, jbuf, jlen);
            free(jbuf);
        }
        out.push_back(e);
    }
    closedir(dir);
}

static void scanLittleFsDir(std::vector<GameEntry>& out, const char* rootDir) {
    if (!isLittleFsReady() || !LittleFS.exists(rootDir)) return;
    File dir = LittleFS.open(rootDir, "r");
    if (!dir || !dir.isDirectory()) {
        if (dir) dir.close();
        return;
    }
    while (true) {
        File sub = dir.openNextFile();
        if (!sub) break;
        const bool isDir = sub.isDirectory();
        String nameStr = String(sub.name());
        sub.close();
        if (!isDir) continue;

        int slash = nameStr.lastIndexOf('/');
        String idStr = (slash >= 0) ? nameStr.substring(slash + 1) : nameStr;
        if (!GameStorage_ValidId(idStr.c_str())) continue;

        char base[96];
        snprintf(base, sizeof(base), "%s/%s", rootDir, idStr.c_str());
        char mainLua[128];
        snprintf(mainLua, sizeof(mainLua), "%s/main.lua", base);
        if (!LittleFS.exists(mainLua)) continue;

        GameEntry e = {};
        snprintf(e.id, sizeof(e.id), "%s", idStr.c_str());
        snprintf(e.title, sizeof(e.title), "%s", idStr.c_str());
        snprintf(e.subtitle, sizeof(e.subtitle), "Lua-Spiel im internen Speicher");
        snprintf(e.author, sizeof(e.author), "WLAN-Upload");
        snprintf(e.version, sizeof(e.version), "1.0");
        snprintf(e.controls, sizeof(e.controls), "platformer");
        snprintf(e.basePath, sizeof(e.basePath), "%s", base);
        e.accentHex = 0xF59E0B;
        e.source = GameSource::LittleFs;

        char iconPath[128];
        snprintf(iconPath, sizeof(iconPath), "%s/icon.png", base);
        e.hasIcon = LittleFS.exists(iconPath);

        uint8_t* jbuf = nullptr;
        size_t jlen = 0;
        if (GameStorage_ReadFile(e, "game.json", &jbuf, &jlen, 16 * 1024)) {
            parseEntryCommon(e, jbuf, jlen);
            free(jbuf);
        }
        out.push_back(e);
    }
    dir.close();
}

} // namespace

bool GameStorage_MountSD() {
    if (s_mounted && s_card) return true;

    if (!s_pwrCtrl) {
        sd_pwr_ctrl_ldo_config_t ldoCfg = { .ldo_chan_id = 4 };
        const esp_err_t pe = sd_pwr_ctrl_new_on_chip_ldo(&ldoCfg, &s_pwrCtrl);
        if (pe != ESP_OK) {
            Serial.printf("[GameSD] LDO Kanal 4 Hinweis: 0x%x\n", (unsigned)pe);
            s_pwrCtrl = nullptr;
        }
    }

    const esp_vfs_fat_mount_config_t mountCfg = {
        .format_if_mount_failed = false,
        .max_files              = 6,
        .allocation_unit_size   = 16 * 1024,
        .disk_status_check_enable = false,
    };

    // Tab5 microSD liegt physisch auf SDMMC_HOST_SLOT_0 (WLAN ist auf Slot 1!)
    for (int width : { 4, 1 }) {
        sdmmc_host_t host = SDMMC_HOST_DEFAULT();
        host.slot = SDMMC_HOST_SLOT_0;
        host.max_freq_khz = (width == 4) ? SDMMC_FREQ_HIGHSPEED : SDMMC_FREQ_DEFAULT;
        host.flags = (width == 4)
            ? (SDMMC_HOST_FLAG_4BIT | SDMMC_HOST_FLAG_DEINIT_ARG)
            : (SDMMC_HOST_FLAG_1BIT | SDMMC_HOST_FLAG_DEINIT_ARG);
        host.pwr_ctrl_handle = s_pwrCtrl;

        sdmmc_slot_config_t slot = SDMMC_SLOT_CONFIG_DEFAULT();
        slot.clk   = GPIO_NUM_43;
        slot.cmd   = GPIO_NUM_44;
        slot.d0    = GPIO_NUM_39;
        slot.d1    = (width == 4) ? GPIO_NUM_40 : GPIO_NUM_NC;
        slot.d2    = (width == 4) ? GPIO_NUM_41 : GPIO_NUM_NC;
        slot.d3    = (width == 4) ? GPIO_NUM_42 : GPIO_NUM_NC;
        slot.width = (uint8_t)width;
        slot.flags = SDMMC_SLOT_FLAG_INTERNAL_PULLUP;

        const esp_err_t err = esp_vfs_fat_sdmmc_mount(SD_MOUNT_POINT, &host, &slot, &mountCfg, &s_card);
        if (err == ESP_OK) {
            SdReadCache::install(s_card);
            s_mounted = true;
            ensurePosixDir(SD_GAMES_DIR);
            s_sdTot = (uint64_t)s_card->csd.capacity * s_card->csd.sector_size;
            s_sdFre = 0;
            s_spaceValid = false;
            if (!s_spaceBusy) {
                s_spaceBusy = true;
                xTaskCreate([](void*) {
                    uint64_t tot = 0, fre = 0;
                    if (s_mounted && esp_vfs_fat_info(SD_MOUNT_POINT, &tot, &fre) == ESP_OK) {
                        s_sdTot = tot;
                        s_sdFre = fre;
                        s_spaceValid = true;
                    }
                    s_spaceBusy = false;
                    vTaskDelete(nullptr);
                }, "sdSpace", 4096, nullptr, 1, nullptr);
            }
            Serial.printf("[GameSD] microSD gemountet (%d-Bit Slot 0, %.1f MB)\n",
                          width, (double)s_sdTot / (1024.0 * 1024.0));
            return true;
        }
        s_card = nullptr;
    }

    if (s_pwrCtrl) {
        sd_pwr_ctrl_del_on_chip_ldo(s_pwrCtrl);
        s_pwrCtrl = nullptr;
    }
    s_mounted = false;
    Serial.println("[GameSD] Keine microSD-Karte gefunden (Fallback auf internen Speicher / Built-in).");
    return false;
}

void GameStorage_UnmountSD() {
    while (s_spaceBusy) delay(5);
    s_spaceValid = false;
    s_sdTot = s_sdFre = 0;
    if (s_mounted && s_card) {
        esp_vfs_fat_sdcard_unmount(SD_MOUNT_POINT, s_card);
        s_card = nullptr;
    }
    s_mounted = false;
    if (s_pwrCtrl) {
        sd_pwr_ctrl_del_on_chip_ldo(s_pwrCtrl);
        s_pwrCtrl = nullptr;
    }
}

bool GameStorage_IsSdMounted() {
    return s_mounted && (s_card != nullptr);
}

bool GameStorage_GetSdSpace(uint64_t* totalBytes, uint64_t* freeBytes) {
    if (!GameStorage_IsSdMounted()) return false;
    if (totalBytes) *totalBytes = s_sdTot;
    if (freeBytes)  *freeBytes  = s_spaceValid ? s_sdFre : 0;
    return true;
}

bool GameStorage_HasWritableTarget(bool* outIsSd) {
    if (GameStorage_IsSdMounted()) {
        if (outIsSd) *outIsSd = true;
        return true;
    }
    if (outIsSd) *outIsSd = false;
    return isLittleFsReady();
}

void GameStorage_Scan(std::vector<GameEntry>& out) {
    out.clear();

    // 1) Eingebautes Standardspiel immer zuerst
    GameEntry def = {};
    snprintf(def.id,       sizeof(def.id),       "builtin_lola");
    snprintf(def.title,    sizeof(def.title),    "Lolas großer Tag");
    snprintf(def.subtitle, sizeof(def.subtitle), "Das Original-Abenteuer mit Garten, Lachs, CatMat & Baby");
    snprintf(def.author,   sizeof(def.author),   "Lela OS (Standard)");
    snprintf(def.version,  sizeof(def.version),  "1.0");
    snprintf(def.controls, sizeof(def.controls), "platformer");
    snprintf(def.basePath, sizeof(def.basePath), "builtin");
    def.accentHex = 0x38BDF8;
    def.source    = GameSource::Builtin;
    def.hasIcon   = true;
    out.push_back(def);

    // 2) SD-Karte (/sdcard/games/*)
    if (GameStorage_IsSdMounted()) {
        scanPosixDir(out, SD_GAMES_DIR);
    }

    // 3) Interner Flash (/games/* in LittleFS als Fallback)
    scanLittleFsDir(out, LFS_GAMES_DIR);
}

bool GameStorage_ValidId(const char* id) {
    if (!id || !*id) return false;
    size_t len = 0;
    for (const char* p = id; *p; p++, len++) {
        const char ch = *p;
        const bool ok = (ch >= 'a' && ch <= 'z') ||
                        (ch >= 'A' && ch <= 'Z') ||
                        (ch >= '0' && ch <= '9') ||
                        ch == '_' || ch == '-';
        if (!ok) return false;
    }
    return len >= 1 && len <= 36;
}

bool GameStorage_SafeRelPath(const char* relPath, char* outClean, size_t outSize) {
    if (!relPath || !outClean || outSize < 4) return false;
    while (*relPath == '/') relPath++;
    if (!*relPath) return false;

    size_t oi = 0;
    for (const char* p = relPath; *p; p++) {
        char c = *p;
        if (c == '\\') c = '/';
        if (c == '.' && p[1] == '.') return false;
        if ((uint8_t)c < 0x20) return false;
        if (oi + 1 >= outSize) return false;
        outClean[oi++] = c;
    }
    outClean[oi] = '\0';
    return oi > 0 && outClean[oi - 1] != '/';
}

bool GameStorage_StreamFile(const GameEntry& entry, const char* relPath, GameStorageBlockFn onBlock, void* ctx) {
    static constexpr size_t BLOCK = 8192;
    char clean[96];
    if (!onBlock || !GameStorage_SafeRelPath(relPath, clean, sizeof(clean))) return false;
    char full[220];
    snprintf(full, sizeof(full), "%s/%s", entry.basePath, clean);

    FILE* fp = nullptr;
    File  lf;
    if (entry.source == GameSource::SdCard) {
        if (!GameStorage_IsSdMounted()) return false;
        fp = fopen(full, "rb");
        if (!fp) return false;
    } else if (entry.source == GameSource::LittleFs) {
        if (!isLittleFsReady()) return false;
        lf = LittleFS.open(full, "r");
        if (!lf || lf.isDirectory()) return false;
    } else {
        return false;
    }
    uint8_t* buf = (uint8_t*)heap_caps_malloc(BLOCK, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    bool ok = buf != nullptr;
    while (ok) {
        const size_t got = fp ? fread(buf, 1, BLOCK, fp) : lf.read(buf, BLOCK);
        if (got == 0) break;
        ok = onBlock(ctx, buf, got);
        if (got < BLOCK) break;
    }
    if (fp) fclose(fp);
    else    lf.close();
    free(buf);
    return ok;
}

bool GameStorage_ReadFile(const GameEntry& entry, const char* relPath,
                          uint8_t** outBuf, size_t* outSize, size_t maxBytes) {
    if (outBuf)  *outBuf  = nullptr;
    if (outSize) *outSize = 0;
    char clean[96];
    if (!GameStorage_SafeRelPath(relPath, clean, sizeof(clean))) return false;

    char full[220];
    snprintf(full, sizeof(full), "%s/%s", entry.basePath, clean);

    if (entry.source == GameSource::SdCard) {
        if (!GameStorage_IsSdMounted()) return false;
        struct stat st;
        if (stat(full, &st) != 0 || S_ISDIR(st.st_mode)) return false;
        const size_t sz = (size_t)st.st_size;
        if (sz > maxBytes) return false;

        uint8_t* buf = (uint8_t*)heap_caps_malloc(sz + 1, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
        if (!buf) buf = (uint8_t*)malloc(sz + 1);
        if (!buf) return false;

        FILE* fp = fopen(full, "rb");
        if (!fp) { free(buf); return false; }
        const size_t got = (sz > 0) ? fread(buf, 1, sz, fp) : 0;
        fclose(fp);
        buf[got] = '\0';
        if (outBuf)  *outBuf  = buf;
        if (outSize) *outSize = got;
        return true;
    }

    if (entry.source == GameSource::LittleFs) {
        if (!isLittleFsReady()) return false;
        File f = LittleFS.open(full, "r");
        if (!f || f.isDirectory()) {
            if (f) f.close();
            return false;
        }
        const size_t sz = (size_t)f.size();
        if (sz > maxBytes) { f.close(); return false; }

        uint8_t* buf = (uint8_t*)heap_caps_malloc(sz + 1, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
        if (!buf) buf = (uint8_t*)malloc(sz + 1);
        if (!buf) { f.close(); return false; }

        const size_t got = (sz > 0) ? f.read(buf, sz) : 0;
        f.close();
        buf[got] = '\0';
        if (outBuf)  *outBuf  = buf;
        if (outSize) *outSize = got;
        return true;
    }

    return false;
}

bool GameStorage_WriteGameFile(const char* gameId, const char* relPath,
                               const uint8_t* data, size_t len, bool append,
                               bool* outToSd) {
    if (!GameStorage_ValidId(gameId)) return false;
    char clean[96];
    if (!GameStorage_SafeRelPath(relPath, clean, sizeof(clean))) return false;

    const bool useSd = GameStorage_IsSdMounted();
    if (outToSd) *outToSd = useSd;

    if (useSd) {
        ensurePosixDir(SD_GAMES_DIR);
        char gameDir[96];
        snprintf(gameDir, sizeof(gameDir), "%s/%s", SD_GAMES_DIR, gameId);
        if (!ensurePosixDir(gameDir)) return false;

        // Unterverzeichnisse anlegen (z.B. assets/sprite.png)
        char full[220];
        snprintf(full, sizeof(full), "%s/%s", gameDir, clean);
        for (char* p = full + strlen(gameDir) + 1; *p; p++) {
            if (*p == '/') {
                *p = '\0';
                ensurePosixDir(full);
                *p = '/';
            }
        }
        FILE* fp = fopen(full, append ? "ab" : "wb");
        if (!fp) return false;
        const size_t wr = (len > 0 && data) ? fwrite(data, 1, len, fp) : 0;
        fclose(fp);
        return wr == len;
    }

    if (!isLittleFsReady()) return false;
    if (!LittleFS.exists(LFS_GAMES_DIR)) LittleFS.mkdir(LFS_GAMES_DIR);
    char gameDir[96];
    snprintf(gameDir, sizeof(gameDir), "%s/%s", LFS_GAMES_DIR, gameId);
    if (!LittleFS.exists(gameDir) && !LittleFS.mkdir(gameDir)) return false;

    const size_t usedGames = measureLfsDirBytes(LFS_GAMES_DIR);
    if (usedGames + len > LFS_GAME_CAP) {
        Serial.printf("[GameStorage] LittleFS Limit (512 KB) erreicht (%u + %u)\n",
                      (unsigned)usedGames, (unsigned)len);
        return false;
    }

    char full[220];
    snprintf(full, sizeof(full), "%s/%s", gameDir, clean);
    for (char* p = full + strlen(gameDir) + 1; *p; p++) {
        if (*p == '/') {
            *p = '\0';
            if (!LittleFS.exists(full)) LittleFS.mkdir(full);
            *p = '/';
        }
    }
    File f = LittleFS.open(full, append ? "a" : "w");
    if (!f) return false;
    const size_t wr = (len > 0 && data) ? f.write(data, len) : 0;
    f.close();
    return wr == len;
}

bool GameStorage_DeleteGame(const char* gameId, GameSource source) {
    if (!GameStorage_ValidId(gameId)) return false;
    if (source == GameSource::Builtin) return false;

    char full[128];
    if (source == GameSource::SdCard) {
        if (!GameStorage_IsSdMounted()) return false;
        snprintf(full, sizeof(full), "%s/%s", SD_GAMES_DIR, gameId);
        removePosixTree(full);
        return !posixExists(full);
    }
    if (source == GameSource::LittleFs) {
        if (!isLittleFsReady()) return false;
        snprintf(full, sizeof(full), "%s/%s", LFS_GAMES_DIR, gameId);
        removeLfsTree(full);
        return !LittleFS.exists(full);
    }
    return false;
}

int GameStorage_LoadHighScore(const char* gameId) {
    if (!gameId || !*gameId) return 0;
    if (strcmp(gameId, "builtin_lola") == 0) {
        Preferences p;
        int v = 0;
        if (p.begin("lola_game", true)) {
            v = p.getInt("hi", 0);
            p.end();
        }
        return v;
    }
    char key[16];
    makeNvsKey(gameId, key);
    Preferences p;
    int v = 0;
    if (p.begin("lola_scores", true)) {
        v = p.getInt(key, 0);
        p.end();
    }
    return v;
}

void GameStorage_SaveHighScore(const char* gameId, int score) {
    if (!gameId || !*gameId || score <= 0) return;
    if (strcmp(gameId, "builtin_lola") == 0) {
        Preferences p;
        if (p.begin("lola_game", false)) {
            if (score > p.getInt("hi", 0)) p.putInt("hi", score);
            p.end();
        }
        return;
    }
    char key[16];
    makeNvsKey(gameId, key);
    Preferences p;
    if (p.begin("lola_scores", false)) {
        if (score > p.getInt(key, 0)) p.putInt(key, score);
        p.end();
    }
}
