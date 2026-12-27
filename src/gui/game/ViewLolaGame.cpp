#pragma GCC optimize ("O2")
#include "ViewLolaGame.h"
#include "LolaGameAssets.h"
#include "GameMem.h"
#include "LolaGameAudio.h"
#include "GamePixelFont.h"
#include "GameStorage.h"
#include "BootAssets.h"
#include "GuiManager.h"
#include "LVGL_Driver.h"
#include "SharedData.h"
#include "UiTheme.h"
#include "Tab5Keyboard.h"
#include "DisplayOrientation.h"

#include <ArduinoJson.h>
#include <LittleFS.h>
#include <M5Unified.h>
#include <LGFX_PPA.hpp>
#include <dirent.h>
#include <esp_cache.h>
#include <esp_heap_caps.h>
#include <esp_littlefs.h>
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <algorithm>
#include <string>
#include <vector>

namespace {

static constexpr int SCREEN_W  = 1280;
static constexpr int SCREEN_H  = 720;
static constexpr int HUD_H     = 48;
static constexpr int PLAY_W    = SCREEN_W;
static constexpr int PLAY_H    = SCREEN_H - HUD_H; // 672
static constexpr int BUF_W     = PLAY_W / 2;         // 640
static constexpr int BUF_H     = PLAY_H / 2;         // 336
static constexpr int GROUND_Y  = 560;

static constexpr const char* GAME_NVS_NS    = "lola_game";
static constexpr const char* SD_DLC_DIR     = "/sdcard/games/lola_dlc";
static constexpr const char* LFS_DLC_DIR    = "/games/lola_dlc";
static const lv_area_t kPlayArea = { 0, HUD_H, SCREEN_W - 1, SCREEN_H - 1 };

using GameGfx::c565;
using GameGfx::blend565;

enum class LevelTheme : uint8_t {
    Garden = 0,
    Kitchen,
    LivingRoom,
    RainGarden,
    DuskGarden,
    Garage,
    Forest,
    Attic,
    Laundry
};

struct Platform {
    int16_t x, y, w, h;
    uint8_t style; // 0=Rasen, 1=Stein/Topf, 2=Holz, 3=Sofa/Schrank, 4=Auto/Garage/Rohr
};

struct Ladder {
    int16_t x, yTop, yBottom;
    int16_t w;
};

struct ClimbTree {
    int16_t x, yTop, yBottom;
    int16_t trunkW, canopyW;
};

struct SwingRope {
    int16_t  anchorX, anchorY, len;
    float    angle, angVel;
    uint32_t cooldownMs;
    uint8_t  style; // 0=Gartenseil/Liane, 1=Waescheleine, 2=Garagenkette
};

struct WetPatch {
    int16_t x, y, w;
    bool    deep;
};

struct GrassTuft {
    int16_t  x, y;
    uint32_t hitCooldownMs;
};

enum class ItemKind : uint8_t {
    Salmon = 0,
    Kibble,
    Milk,
    CatMat,
    PetSpot,
    CatFlap,
    BasketGoal,
    Towel,
};

struct Item {
    int16_t  x, y;
    ItemKind kind;
    bool     collected;
    bool     upgraded;
    uint32_t animMs;
};

enum class FriendKind : uint8_t {
    Fox = 0,
    Duckling = 1,
    MrSnuggles = 2,
};

struct FriendNpc {
    FriendKind kind;
    int16_t    x, y;
    uint32_t   cooldownMs;
};

struct OrangeCat {
    float    x, y;
    int16_t  minX, maxX;
    float    vx;
    bool     facingRight;
    uint8_t  frame;
    float    animAcc;
    uint32_t stunUntilMs;
};

struct Earthworm {
    float    x, y;
    int16_t  minX, maxX;
    float    vx;
    bool     caught;
    bool     hiding;
    float    hideTimer;
    bool     facingRight;
};

struct Beetle {
    float    x, y;
    int16_t  minX, maxX;
    float    vx;
    bool     facingRight;
    bool     bonusGiven;
    uint32_t respawnMs;
};

struct VacBot {
    float    x, y;
    int16_t  minX, maxX;
    float    vx;
    bool     facingRight;
    uint32_t stunUntilMs;
};

struct Magpie {
    float    x, baseY, y;
    int16_t  minX, maxX;
    float    vx, phase;
    bool     facingRight;
    uint8_t  frame;
    float    animAcc;
    uint32_t stunUntilMs;
};

struct Hedgehog {
    float    x, y;
    int16_t  minX, maxX;
    float    vx;
    bool     facingRight;
};

struct HazardJet {
    int16_t  x, y, h;
    uint16_t periodMs, onMs, phaseMs;
    bool     fromCeiling;
    uint32_t hitCdMs;
};

struct GarageDoor {
    int16_t  x, y;
    bool     wrong;
    int16_t  backX, backY;
    char     label[24];
    uint32_t triggerCdMs;
};

struct BabyEnemy {
    bool     active;
    float    x, y;
    int16_t  minX, maxX;
    float    vx;
    bool     facingRight;
    uint8_t  frame;
    float    animAcc;
    uint32_t stunUntilMs;
    uint32_t dodgeCdMs;
};

struct Particle {
    float    x, y, vx, vy;
    uint16_t col;
    uint8_t  size;
    float    life;
    float    maxLife;
};

struct DlcInfo {
    char path[160];
    char title[44];
    char btnShort[22];
    bool fromSd;
};

static constexpr int MAX_PLAT      = 220;
static constexpr int MAX_LADDER    = 28;
static constexpr int MAX_TREES     = 24;
static constexpr int MAX_ROPES     = 28;
static constexpr int MAX_WET       = 48;
static constexpr int MAX_TUFTS     = 64;
static constexpr int MAX_ITEMS     = 120;
static constexpr int MAX_FRIENDS   = 20;
static constexpr int MAX_ORANGECAT = 24;
static constexpr int MAX_WORMS     = 32;
static constexpr int MAX_BEETLES   = 32;
static constexpr int MAX_VACBOTS   = 16;
static constexpr int MAX_MAGPIES   = 16;
static constexpr int MAX_HEDGEHOGS = 16;
static constexpr int MAX_JETS      = 24;
static constexpr int MAX_DOORS     = 20;
static constexpr int MAX_BABIES    = 4;
static constexpr int MAX_PARTS     = 64;
static constexpr int MAX_DLC       = 12;

enum class GameMode : uint8_t {
    Menu = 0,
    Playing,
    LevelClear,
    Victory,
    GameOver,
};

// Engine State
static lv_obj_t*     s_scr             = nullptr;
static uint16_t*     s_bufs[2]         = { nullptr, nullptr };
static uint8_t       s_curBuf          = 0;
static uint16_t*     s_buf             = nullptr;
static size_t        s_bufAllocBytes   = 0;
static lgfx::PPASrm* s_ppa             = nullptr;
static lv_timer_t*   s_timer           = nullptr;
static bool          s_playReserved    = false;
static uint8_t       s_waitClearFrames = 0;

// HUD
static lv_obj_t*     s_lblLevel        = nullptr;
static lv_obj_t*     s_lblScore        = nullptr;
static lv_obj_t*     s_lblFps          = nullptr;
static lv_obj_t*     s_heartDot[3]     = { nullptr, nullptr, nullptr };
static lv_obj_t*     s_barMilk         = nullptr;
static lv_obj_t*     s_lblMilk         = nullptr;
static lv_obj_t*     s_btnMute         = nullptr;
static lv_obj_t*     s_lblMute         = nullptr;
static lv_obj_t*     s_modalCard       = nullptr;

static char          s_bubbleTxt[116]  = "";
static uint32_t      s_bubbleUntilMs   = 0;

struct TouchPadRect { int16_t x, y, w, h; };
static constexpr TouchPadRect kPadLeft  = {   18, 616,  96, 88 };
static constexpr TouchPadRect kPadRight = {  126, 616,  96, 88 };
static constexpr TouchPadRect kPadMeow  = { 1006, 616, 118, 88 };
static constexpr TouchPadRect kPadJump  = { 1136, 616, 126, 88 };

static bool          s_touchLeft       = false;
static bool          s_touchRight      = false;
static bool          s_touchMeow       = false;
static bool          s_touchJump       = false;

static uint32_t      s_kbLeftUntil     = 0;
static uint32_t      s_kbRightUntil    = 0;
static uint32_t      s_kbUpUntil       = 0;
static uint32_t      s_kbDownUntil     = 0;
static bool          s_kbJumpEdge      = false;
static bool          s_kbMeowEdge      = false;

// Spiellogik
static GameMode      s_mode            = GameMode::Menu;
static uint8_t       s_level           = 0;
static char          s_levelTitle[48]  = "Garten & Nasses Gras";
static int           s_worldW          = 3400;
static int           s_worldTopY       = 0;
static LevelTheme    s_theme           = LevelTheme::Garden;
static bool          s_isRaining       = false;
static bool          s_hasBasketGoal   = false;
static float         s_wetness         = 0.0f; // 0..100 %
static uint32_t      s_wetHurtNextMs   = 0;
static int           s_score           = 0;
static int           s_highScore       = 0;
static int           s_hearts          = 3;
static int           s_wormsCaught     = 0;
static int           s_wormTotal       = 0;
static bool          s_sfxEnabled      = true;

static DlcInfo*      s_dlc = nullptr;   // MAX_DLC Eintraege, siehe ensureWorldMem()
static int           s_dlcCount        = 0;

static Platform*     s_plats = nullptr;   // MAX_PLAT Eintraege, siehe ensureWorldMem()
static int           s_platCount       = 0;
static Ladder        s_ladders[MAX_LADDER];
static int           s_ladderCount     = 0;
static ClimbTree     s_trees[MAX_TREES];
static int           s_treeCount       = 0;
static SwingRope*    s_ropes = nullptr;   // MAX_ROPES Eintraege, siehe ensureWorldMem()
static int           s_ropeCount       = 0;
static WetPatch      s_wets[MAX_WET];
static int           s_wetCount        = 0;
static GrassTuft*    s_tufts = nullptr;   // MAX_TUFTS Eintraege, siehe ensureWorldMem()
static int           s_tuftCount       = 0;
static Item*         s_items = nullptr;   // MAX_ITEMS Eintraege, siehe ensureWorldMem()
static int           s_itemCount       = 0;
static FriendNpc     s_friends[MAX_FRIENDS];
static int           s_friendCount     = 0;
static OrangeCat*    s_orangeCats = nullptr;   // MAX_ORANGECAT Eintraege, siehe ensureWorldMem()
static int           s_orangeCatCount  = 0;
static Earthworm*    s_worms = nullptr;   // MAX_WORMS Eintraege, siehe ensureWorldMem()
static int           s_wormCount       = 0;
static Beetle*       s_beetles = nullptr;   // MAX_BEETLES Eintraege, siehe ensureWorldMem()
static int           s_beetleCount     = 0;
static VacBot        s_vacBots[MAX_VACBOTS];
static int           s_vacBotCount     = 0;
static Magpie*       s_magpies = nullptr;   // MAX_MAGPIES Eintraege, siehe ensureWorldMem()
static int           s_magpieCount     = 0;
static Hedgehog      s_hedgehogs[MAX_HEDGEHOGS];
static int           s_hedgehogCount   = 0;
static HazardJet     s_jets[MAX_JETS];
static int           s_jetCount        = 0;
static GarageDoor*   s_doors = nullptr;   // MAX_DOORS Eintraege, siehe ensureWorldMem()
static int           s_doorCount       = 0;
static BabyEnemy     s_babies[MAX_BABIES];
static int           s_babyCount       = 0;
static Particle*     s_parts = nullptr;   // MAX_PARTS Eintraege, siehe ensureWorldMem()

// Spieler (Lola)
static float         s_px              = 120.0f;
static float         s_py              = GROUND_Y;
static float         s_vx              = 0.0f;
static float         s_vy              = 0.0f;
static bool          s_facingRight     = true;
static bool          s_onGround        = true;
static uint32_t      s_lastGroundMs    = 0; // Coyote Time
static uint32_t      s_jumpBufUntilMs  = 0; // Jump Buffer
static bool          s_onLadder        = false;
static int8_t        s_onRope          = -1;
static bool          s_inWet           = false;
static float         s_walkDist        = 0.0f;
static uint8_t       s_walkIdx         = 0;
static uint32_t      s_snootyUntilMs   = 0;
static uint32_t      s_invulnUntilMs   = 0;
static uint32_t      s_milkUntilMs     = 0;
static uint32_t      s_foxShieldUntilMs = 0;
static uint32_t      s_highJumpUntilMs = 0;
static uint32_t      s_napUntilMs      = 0;
static uint32_t      s_meowAnimUntilMs = 0;
static float         s_chkX            = 120.0f;
static float         s_chkY            = GROUND_Y;
static float         s_camX            = 0.0f;
static float         s_camY            = 0.0f;
static uint32_t      s_lastTickMs      = 0;
static uint32_t      s_hudSig          = 0xFFFFFFFFu;
static bool          s_prevTouchJump   = false;
static bool          s_prevTouchMeow   = false;

// Telemetry
static uint32_t      s_fpsWinStartMs   = 0;
static uint16_t      s_fpsFrames       = 0;
static float         s_curFps          = 0.0f;
static uint32_t      s_sumRenderUs = 0, s_sumSyncUs = 0, s_sumPpaUs = 0, s_sumTotalUs = 0;
static uint16_t      s_perfFrames      = 0;
static uint32_t      s_lastPerfLogMs   = 0;

static void closeModal();
static void openMenuModal();
static void openResultModal(bool victory, bool levelClear);

static void waitPpaIdle() {
    if (!s_ppa) return;
    const uint32_t dl = millis() + 80;
    while (!s_ppa->available() && (int32_t)(millis() - dl) < 0) {
        delayMicroseconds(100);
    }
}

// PPASrm merkt sich die Drehung des Displays beim Anlegen.
static void createPpa() {
    s_ppa = new lgfx::PPASrm(&M5.Display, true, false);
    if (s_ppa) s_ppa->setByteSwap(false);
}

static void setPlayReserved(bool on) {
    if (on == s_playReserved) return;
    s_playReserved = on;
    Lvgl_SetReservedArea(on ? &kPlayArea : nullptr);
    if (!on && s_scr && lv_obj_is_valid(s_scr)) {
        lv_obj_invalidate(s_scr);
    }
}

static void showBubble(const char* txt, uint32_t durMs = 1900) {
    if (!txt) {
        s_bubbleTxt[0] = '\0';
        s_bubbleUntilMs = 0;
        return;
    }
    strncpy(s_bubbleTxt, txt, sizeof(s_bubbleTxt) - 1);
    s_bubbleTxt[sizeof(s_bubbleTxt) - 1] = '\0';
    s_bubbleUntilMs = millis() + durMs;
}

static void spawnParticles(float wx, float wy, uint16_t col, int count, float speed = 130.0f) {
    for (int i = 0; i < MAX_PARTS && count > 0; i++) {
        if (s_parts[i].life > 0.0f) continue;
        const float ang = ((float)(rand() % 360)) * (float)M_PI / 180.0f;
        const float spd = speed * (0.4f + (float)(rand() % 80) / 100.0f);
        s_parts[i].x       = wx;
        s_parts[i].y       = wy;
        s_parts[i].vx      = cosf(ang) * spd;
        s_parts[i].vy      = sinf(ang) * spd - 60.0f;
        s_parts[i].col     = col;
        s_parts[i].size    = (uint8_t)(4 + (rand() % 4));
        s_parts[i].maxLife = 0.55f + (float)(rand() % 35) / 100.0f;
        s_parts[i].life    = s_parts[i].maxLife;
        count--;
    }
}

static void saveHighScore() {
    if (s_score <= s_highScore) return;
    s_highScore = s_score;
    Preferences p;
    if (p.begin(GAME_NVS_NS, false)) {
        p.putInt("hi", s_highScore);
        p.end();
    }
}

static void loadHighScore() {
    Preferences p;
    if (p.begin(GAME_NVS_NS, true)) {
        s_highScore = p.getInt("hi", 0);
        p.end();
    }
}

static void addPlat(int16_t x, int16_t y, int16_t w, int16_t h, uint8_t style) {
    if (s_platCount < MAX_PLAT) s_plats[s_platCount++] = { x, y, w, h, style };
}
static void addLadder(int16_t x, int16_t yTop, int16_t yBot, int16_t w = 52) {
    if (s_ladderCount < MAX_LADDER) s_ladders[s_ladderCount++] = { x, yTop, yBot, w };
}
static void addTree(int16_t x, int16_t yTop, int16_t yBot, int16_t trunkW = 46, int16_t canopyW = 210) {
    if (s_treeCount < MAX_TREES) s_trees[s_treeCount++] = { x, yTop, yBot, trunkW, canopyW };
}
static void addRope(int16_t ax, int16_t ay, int16_t len, uint8_t style = 0) {
    if (s_ropeCount < MAX_ROPES) s_ropes[s_ropeCount++] = { ax, ay, len, 0.0f, 0.0f, 0, style };
}
static void addWet(int16_t x, int16_t y, int16_t w, bool deep = false) {
    if (s_wetCount < MAX_WET) s_wets[s_wetCount++] = { x, y, w, deep };
}
static void addTuft(int16_t x, int16_t y) {
    if (s_tuftCount < MAX_TUFTS) s_tufts[s_tuftCount++] = { x, y, 0 };
}
static void addItem(int16_t x, int16_t y, ItemKind kind) {
    if (kind == ItemKind::BasketGoal) s_hasBasketGoal = true;
    if (s_itemCount < MAX_ITEMS) s_items[s_itemCount++] = { x, y, kind, false, false, 0 };
}
static void addFriend(int16_t x, int16_t y, FriendKind k) {
    if (s_friendCount < MAX_FRIENDS) s_friends[s_friendCount++] = { k, x, y, 0 };
}
static void addOrangeCat(int16_t x, int16_t y, int16_t minX, int16_t maxX) {
    if (s_orangeCatCount < MAX_ORANGECAT) {
        s_orangeCats[s_orangeCatCount++] = { (float)x, (float)y, minX, maxX, 118.0f, true, 0, 0.0f, 0 };
    }
}
static void addWorm(int16_t x, int16_t y, int16_t minX, int16_t maxX) {
    if (s_wormCount < MAX_WORMS) {
        s_worms[s_wormCount++] = { (float)x, (float)y, minX, maxX, 38.0f, false, false, 0.0f, true };
        s_wormTotal++;
    }
}
static void addBeetle(int16_t x, int16_t y, int16_t minX, int16_t maxX) {
    if (s_beetleCount < MAX_BEETLES) {
        s_beetles[s_beetleCount++] = { (float)x, (float)y, minX, maxX, 76.0f, true, false, 0 };
    }
}
static void addVacBot(int16_t x, int16_t y, int16_t minX, int16_t maxX) {
    if (s_vacBotCount < MAX_VACBOTS) {
        s_vacBots[s_vacBotCount++] = { (float)x, (float)y, minX, maxX, 172.0f, true, 0 };
    }
}
static void addMagpie(int16_t x, int16_t baseY, int16_t minX, int16_t maxX) {
    if (s_magpieCount < MAX_MAGPIES) {
        s_magpies[s_magpieCount++] = { (float)x, (float)baseY, (float)baseY, minX, maxX, 145.0f, 0.0f, true, 0, 0.0f, 0 };
    }
}
static void addHedgehog(int16_t x, int16_t y, int16_t minX, int16_t maxX) {
    if (s_hedgehogCount < MAX_HEDGEHOGS) {
        s_hedgehogs[s_hedgehogCount++] = { (float)x, (float)y, minX, maxX, 52.0f, true };
    }
}
static void addJet(int16_t x, int16_t y, int16_t h, uint16_t periodMs, uint16_t onMs, uint16_t phaseMs, bool fromCeiling) {
    if (s_jetCount < MAX_JETS) {
        s_jets[s_jetCount++] = { x, y, h, periodMs, onMs, phaseMs, fromCeiling, 0 };
    }
}
static void addDoor(int16_t x, int16_t y, bool wrong, int16_t backX, int16_t backY, const char* lbl) {
    if (s_doorCount < MAX_DOORS) {
        GarageDoor d = {};
        d.x = x; d.y = y; d.wrong = wrong; d.backX = backX; d.backY = backY;
        snprintf(d.label, sizeof(d.label), "%s", lbl ? lbl : "");
        s_doors[s_doorCount++] = d;
    }
}
static void addBaby(int16_t x, int16_t y, int16_t minX, int16_t maxX) {
    if (s_babyCount < MAX_BABIES) {
        BabyEnemy b = {};
        b.active = true; b.x = (float)x; b.y = (float)y; b.minX = minX; b.maxX = maxX;
        b.vx = -105.0f; b.facingRight = false;
        s_babies[s_babyCount++] = b;
    }
}

static ItemKind parseItemKind(const char* s) {
    if (!s) return ItemKind::Salmon;
    if (strcmp(s, "kibble") == 0)  return ItemKind::Kibble;
    if (strcmp(s, "milk") == 0)    return ItemKind::Milk;
    if (strcmp(s, "catmat") == 0)  return ItemKind::CatMat;
    if (strcmp(s, "pet") == 0 || strcmp(s, "petspot") == 0) return ItemKind::PetSpot;
    if (strcmp(s, "catflap") == 0) return ItemKind::CatFlap;
    if (strcmp(s, "basket") == 0)  return ItemKind::BasketGoal;
    if (strcmp(s, "towel") == 0)   return ItemKind::Towel;
    return ItemKind::Salmon;
}

static LevelTheme parseTheme(const char* s) {
    if (!s) return LevelTheme::Garden;
    if (strcmp(s, "kitchen") == 0)    return LevelTheme::Kitchen;
    if (strcmp(s, "livingroom") == 0) return LevelTheme::LivingRoom;
    if (strcmp(s, "rain") == 0)       return LevelTheme::RainGarden;
    if (strcmp(s, "dusk") == 0)       return LevelTheme::DuskGarden;
    if (strcmp(s, "garage") == 0)     return LevelTheme::Garage;
    if (strcmp(s, "forest") == 0)     return LevelTheme::Forest;
    if (strcmp(s, "attic") == 0)      return LevelTheme::Attic;
    if (strcmp(s, "laundry") == 0)    return LevelTheme::Laundry;
    return LevelTheme::Garden;
}

static bool readWholeFile(const char* fullPath, bool fromSd, std::string& out) {
    out.clear();
    if (fromSd) {
        FILE* f = fopen(fullPath, "rb");
        if (!f) return false;
        fseek(f, 0, SEEK_END);
        long sz = ftell(f);
        fseek(f, 0, SEEK_SET);
        if (sz <= 0 || sz > 128 * 1024) { fclose(f); return false; }
        out.resize((size_t)sz);
        const size_t rd = fread(&out[0], 1, (size_t)sz, f);
        fclose(f);
        out.resize(rd);
        return rd > 0;
    } else {
        if (!esp_littlefs_mounted("spiffs")) return false;
        File f = LittleFS.open(fullPath, "r");
        if (!f || f.isDirectory()) { if (f) f.close(); return false; }
        const size_t sz = (size_t)f.size();
        if (sz == 0 || sz > 128 * 1024) { f.close(); return false; }
        out.resize(sz);
        const size_t rd = f.read((uint8_t*)&out[0], sz);
        f.close();
        out.resize(rd);
        return rd > 0;
    }
}

static void addDlcCandidate(const char* fullPath, const char* fileName, bool fromSd) {
    if (s_dlcCount >= MAX_DLC) return;
    std::string raw;
    if (!readWholeFile(fullPath, fromSd, raw)) return;
    JsonDocument doc;
    if (deserializeJson(doc, raw) != DeserializationError::Ok) return;
    const char* title = doc["title"] | fileName;
    const char* shrt  = doc["short"] | "";

    DlcInfo& info = s_dlc[s_dlcCount++];
    snprintf(info.path, sizeof(info.path), "%s", fullPath);
    snprintf(info.title, sizeof(info.title), "%s", title);
    if (*shrt) {
        snprintf(info.btnShort, sizeof(info.btnShort), "%s", shrt);
    } else {
        snprintf(info.btnShort, sizeof(info.btnShort), "%d - %.16s", 3 + s_dlcCount, title);
    }
    info.fromSd = fromSd;
}

static void scanDlcLevels() {
    s_dlcCount = 0;
    GameStorage_MountSD();

    struct Cand { std::string name; std::string full; bool sd; };
    std::vector<Cand> cands;

    if (GameStorage_IsSdMounted()) {
        DIR* d = opendir(SD_DLC_DIR);
        if (d) {
            struct dirent* ent;
            while ((ent = readdir(d)) != nullptr) {
                const size_t n = strlen(ent->d_name);
                if (n > 5 && strcmp(ent->d_name + n - 5, ".json") == 0) {
                    char fp[160];
                    snprintf(fp, sizeof(fp), "%s/%s", SD_DLC_DIR, ent->d_name);
                    cands.push_back({ ent->d_name, fp, true });
                }
            }
            closedir(d);
        }
    }

    if (esp_littlefs_mounted("spiffs") && LittleFS.exists(LFS_DLC_DIR)) {
        File d = LittleFS.open(LFS_DLC_DIR, "r");
        if (d && d.isDirectory()) {
            while (true) {
                File f = d.openNextFile();
                if (!f) break;
                const bool isDir = f.isDirectory();
                String nm = String(f.name());
                f.close();
                if (isDir) continue;
                int sl = nm.lastIndexOf('/');
                String bn = (sl >= 0) ? nm.substring(sl + 1) : nm;
                if (bn.endsWith(".json")) {
                    bool dup = false;
                    for (const auto& c : cands) if (c.name == bn.c_str()) { dup = true; break; }
                    if (!dup) {
                        char fp[160];
                        snprintf(fp, sizeof(fp), "%s/%s", LFS_DLC_DIR, bn.c_str());
                        cands.push_back({ bn.c_str(), fp, false });
                    }
                }
            }
            d.close();
        }
    }

    std::sort(cands.begin(), cands.end(), [](const Cand& a, const Cand& b) {
        return a.name < b.name;
    });
    for (const auto& c : cands) {
        addDlcCandidate(c.full.c_str(), c.name.c_str(), c.sd);
    }
    Serial.printf("[LolaDLC] %d DLC-Level gefunden\n", s_dlcCount);
}

static bool loadDlcFromInfo(const DlcInfo& info) {
    std::string raw;
    if (!readWholeFile(info.path, info.fromSd, raw)) return false;
    JsonDocument doc;
    if (deserializeJson(doc, raw) != DeserializationError::Ok) return false;

    snprintf(s_levelTitle, sizeof(s_levelTitle), "%s", doc["title"] | info.title);
    s_theme     = parseTheme(doc["theme"] | "garden");
    s_worldW    = constrain((int)(doc["worldW"] | 3400), 1600, 24000);
    s_worldTopY = constrain((int)(doc["worldTopY"] | 0), -1400, 0);
    s_isRaining = doc["rain"] | (s_theme == LevelTheme::RainGarden);

    for (JsonVariant v : doc["plats"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 5) addPlat(a[0], a[1], a[2], a[3], a[4]);
    }
    for (JsonVariant v : doc["ladders"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 3) addLadder(a[0], a[1], a[2], a.size() >= 4 ? (int16_t)a[3] : 54);
    }
    for (JsonVariant v : doc["trees"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 3) {
            addTree(a[0], a[1], a[2], a.size() >= 4 ? (int16_t)a[3] : 46, a.size() >= 5 ? (int16_t)a[4] : 220);
        }
    }
    for (JsonVariant v : doc["ropes"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 3) addRope(a[0], a[1], a[2], a.size() >= 4 ? (uint8_t)(int)a[3] : 0);
    }
    for (JsonVariant v : doc["wets"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 3) addWet(a[0], a[1], a[2], a.size() >= 4 ? (bool)a[3] : false);
    }
    for (JsonVariant v : doc["tufts"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 2) addTuft(a[0], a[1]);
    }
    for (JsonVariant v : doc["items"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 3) addItem(a[0], a[1], parseItemKind(a[2] | "salmon"));
    }
    for (JsonVariant v : doc["friends"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 3) {
            const char* k = a[2] | "fox";
            FriendKind fk = FriendKind::Fox;
            if (strcmp(k, "duckling") == 0) fk = FriendKind::Duckling;
            else if (strcmp(k, "snuggles") == 0 || strcmp(k, "mr_snuggles") == 0) fk = FriendKind::MrSnuggles;
            addFriend(a[0], a[1], fk);
        }
    }
    for (JsonVariant v : doc["orangeCats"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 4) addOrangeCat(a[0], a[1], a[2], a[3]);
    }
    for (JsonVariant v : doc["worms"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 4) addWorm(a[0], a[1], a[2], a[3]);
    }
    for (JsonVariant v : doc["beetles"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 4) addBeetle(a[0], a[1], a[2], a[3]);
    }
    for (JsonVariant v : doc["vacbots"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 4) addVacBot(a[0], a[1], a[2], a[3]);
    }
    for (JsonVariant v : doc["magpies"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 4) addMagpie(a[0], a[1], a[2], a[3]);
    }
    for (JsonVariant v : doc["hedgehogs"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 4) addHedgehog(a[0], a[1], a[2], a[3]);
    }
    for (JsonVariant v : doc["jets"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 7) addJet(a[0], a[1], a[2], a[3], a[4], a[5], (bool)a[6]);
    }
    for (JsonVariant v : doc["doors"].as<JsonArray>()) {
        JsonArray a = v.as<JsonArray>();
        if (a.size() >= 5) {
            const int16_t dy = a[1];
            const int16_t by = a.size() >= 6 ? (int16_t)a[5] : dy;
            addDoor(a[0], dy, a[2], a[3], by, a[4] | "");
        }
    }

    if (doc["babies"].is<JsonArray>()) {
        for (JsonVariant v : doc["babies"].as<JsonArray>()) {
            JsonArray a = v.as<JsonArray>();
            if (a.size() >= 4) addBaby(a[0], a[1], a[2], a[3]);
        }
    } else if (doc["baby"].is<JsonObject>()) {
        JsonObject b = doc["baby"];
        const int16_t bx = (int16_t)(b["x"] | 0);
        if (bx > 0) addBaby(bx, b["y"] | GROUND_Y, b["minX"] | 900, b["maxX"] | 2200);
    }

    const char* intro = doc["intro"] | "";
    if (*intro) showBubble(intro, 3400);
    return s_platCount > 0;
}

static void loadLevel(uint8_t lvl, bool resetScore) {
    const int totalLvls = 3 + s_dlcCount;
    s_level = (lvl < totalLvls) ? lvl : 0;
    s_platCount = 0; s_ladderCount = 0; s_treeCount = 0; s_ropeCount = 0;
    s_wetCount = 0; s_tuftCount = 0; s_itemCount = 0; s_friendCount = 0;
    s_orangeCatCount = 0; s_wormCount = 0; s_beetleCount = 0;
    s_vacBotCount = 0; s_magpieCount = 0; s_hedgehogCount = 0;
    s_jetCount = 0; s_doorCount = 0; s_babyCount = 0;
    s_wormsCaught = 0; s_wormTotal = 0; s_hasBasketGoal = false;
    for (int i = 0; i < MAX_PARTS; i++) s_parts[i].life = 0.0f;

    if (resetScore) {
        s_score  = 0;
        s_hearts = 3;
    }

    s_px = 130.0f;
    s_py = (float)GROUND_Y;
    s_chkX = s_px;
    s_chkY = s_py;
    s_vx = 0.0f;
    s_vy = 0.0f;
    s_facingRight = true;
    s_onGround = true;
    s_lastGroundMs = millis();
    s_jumpBufUntilMs = 0;
    s_onLadder = false;
    s_onRope = -1;
    s_inWet = false;
    s_isRaining = false;
    s_worldTopY = 0;
    s_wetness = 0.0f;
    s_wetHurtNextMs = 0;
    s_milkUntilMs = 0;
    s_foxShieldUntilMs = 0;
    s_highJumpUntilMs = 0;
    s_snootyUntilMs = 0;
    s_invulnUntilMs = 0;
    s_napUntilMs = 0;
    s_camX = 0.0f;
    s_camY = 0.0f;
    s_hudSig = 0xFFFFFFFFu;

    if (s_level >= 3 && (s_level - 3) < s_dlcCount) {
        if (loadDlcFromInfo(s_dlc[s_level - 3])) return;
        s_level = 0;
    }

    if (s_level == 0) {
        snprintf(s_levelTitle, sizeof(s_levelTitle), "Garten & Nasses Gras");
        s_theme  = LevelTheme::Garden;
        s_worldW = 3350;

        addPlat(0,    GROUND_Y, 1650, 112, 0);
        addPlat(1830, GROUND_Y, 1520, 112, 0);

        addWet(430,  GROUND_Y, 210, false);
        addWet(980,  GROUND_Y, 240, false);
        addWet(1650, GROUND_Y + 26, 180, true);
        addWet(2220, GROUND_Y, 190, false);
        addTuft(710, GROUND_Y);

        addPlat(480,  465, 130, 26, 1);
        addPlat(760,  450, 150, 26, 1);
        addPlat(1020, 460, 160, 26, 1);
        addPlat(1310, 430, 170, 28, 1);
        addPlat(1675, 485, 130, 26, 1);

        addPlat(2680, 320, 560, 34, 2);
        addLadder(2730, 320, GROUND_Y, 54);

        addItem(545,  465, ItemKind::Salmon);
        addItem(835,  450, ItemKind::Milk);
        addItem(1100, 460, ItemKind::Kibble);
        addItem(1395, 430, ItemKind::Salmon);
        addItem(1960, GROUND_Y, ItemKind::CatMat);
        addItem(2320, GROUND_Y, ItemKind::PetSpot);
        addItem(2860, 320, ItemKind::Salmon);
        addItem(3020, 320, ItemKind::Milk);
        addItem(3170, 320, ItemKind::CatFlap);

        showBubble("Kurze Beine! Hüpf übers nasse Gras!", 2800);
    } else if (s_level == 1) {
        snprintf(s_levelTitle, sizeof(s_levelTitle), "Küche & Futter-Dilemma");
        s_theme  = LevelTheme::Kitchen;
        s_worldW = 3450;

        addPlat(0, GROUND_Y, 3450, 112, 2);
        addWet(1260, GROUND_Y, 190, false);

        addPlat(360,  465, 160, 24, 2);
        addPlat(590,  375, 370, 28, 2);
        addPlat(1080, 465, 160, 24, 2);
        addPlat(1330, 420, 140, 24, 2);
        addPlat(1540, 360, 500, 30, 2);
        addPlat(1760, 265, 300, 24, 2);
        addPlat(2200, 465, 200, 24, 2);
        addPlat(2640, 300, 720, 34, 2);
        addLadder(2680, 300, GROUND_Y, 54);

        addItem(440,  465, ItemKind::Kibble);
        addItem(690,  375, ItemKind::Kibble);
        addItem(870,  375, ItemKind::Milk);
        addItem(1160, 465, ItemKind::PetSpot);
        addItem(1660, 360, ItemKind::CatMat);
        addItem(1900, 360, ItemKind::Kibble);
        addItem(1910, 265, ItemKind::Salmon);
        addItem(2300, 465, ItemKind::Salmon);
        addItem(2860, 300, ItemKind::PetSpot);
        addItem(3050, 300, ItemKind::Salmon);
        addItem(3270, 300, ItemKind::CatFlap);

        showBubble("Trockenfutter? MIAU für Lachs & Milch!", 3000);
    } else {
        snprintf(s_levelTitle, sizeof(s_levelTitle), "Wohnzimmer & Schrank-Korb");
        s_theme  = LevelTheme::LivingRoom;
        s_worldW = 3600;

        addPlat(0, GROUND_Y, 3600, 112, 3);
        addWet(840, GROUND_Y, 170, false);

        addPlat(420,  465, 290, 28, 3);
        addPlat(770,  370, 210, 24, 3);
        addPlat(1040, 275, 220, 24, 3);
        addPlat(1420, 465, 260, 26, 3);
        addPlat(1780, 375, 360, 28, 3);
        addPlat(2300, 465, 220, 24, 3);
        addPlat(2750, 250, 760, 36, 3);
        addLadder(2800, 250, GROUND_Y, 56);

        addBaby(960, GROUND_Y, 380, 2700);

        addItem(560,  465, ItemKind::PetSpot);
        addItem(880,  370, ItemKind::Milk);
        addItem(1150, 275, ItemKind::Salmon);
        addItem(1550, 465, ItemKind::Kibble);
        addItem(1960, 375, ItemKind::CatMat);
        addItem(2410, 465, ItemKind::Milk);
        addItem(2960, 250, ItemKind::Salmon);
        addItem(3140, 250, ItemKind::PetSpot);
        addItem(3360, 250, ItemKind::BasketGoal);

        showBubble("Achtung, das Baby! Ruf MIAU vom Sofa für Guck-Guck!", 3200);
    }
}

// ==============================================================================
// DIREKT-PUFFER ZEICHENPRIMITIVE (640 x 336 RGB565 -> 2x Hardware-PPA)
// ==============================================================================
static inline void fillBufRect(int x0, int y0, int w, int h, uint16_t col) {
    GameGfx::fillRect32(s_buf, BUF_W, BUF_H, x0, y0, w, h, col);
}

static inline void blendBufRect(int x0, int y0, int w, int h, uint16_t col, uint8_t alpha) {
    GameGfx::blendRect(s_buf, BUF_W, BUF_H, x0, y0, w, h, col, alpha);
}

static inline void fillRect(int x, int y, int w, int h, uint16_t col) {
    if (w <= 0 || h <= 0) return;
    const int bx0 = x >> 1;
    const int by0 = y >> 1;
    int bw = ((x + w + 1) >> 1) - bx0;
    int bh = ((y + h + 1) >> 1) - by0;
    if (bw < 1) bw = 1;
    if (bh < 1) bh = 1;
    fillBufRect(bx0, by0, bw, bh, col);
}

static void fillRoundBox(int x, int y, int w, int h, uint16_t fill, uint16_t border) {
    fillRect(x, y, w, h, fill);
    const int bx0 = x >> 1;
    const int by0 = y >> 1;
    const int bw = ((x + w + 1) >> 1) - bx0;
    const int bh = ((y + h + 1) >> 1) - by0;
    if (bw < 2 || bh < 2) return;
    fillBufRect(bx0, by0, bw, 1, border);
    fillBufRect(bx0, by0 + bh - 1, bw, 1, border);
    fillBufRect(bx0, by0, 1, bh, border);
    fillBufRect(bx0 + bw - 1, by0, 1, bh, border);
}

static void drawLineScreen(int x0, int y0, int x1, int y1, int thick, uint16_t col) {
    const int dx = x1 - x0;
    const int dy = y1 - y0;
    const int steps = max(abs(dx), abs(dy)) / 4 + 1;
    for (int s = 0; s <= steps; s++) {
        const int x = x0 + (dx * s) / steps;
        const int y = y0 + (dy * s) / steps;
        fillRect(x - thick / 2, y - thick / 2, thick, thick, col);
    }
}

static void drawSprite8(const LolaSprite8& spr, int dstX, int dstY, bool flipX = false, float scale = 1.0f) {
    const int bx0 = dstX >> 1;
    const int by0 = dstY >> 1;
    const float bScale = scale * 0.5f;
    const int sw = (int)(spr.w * bScale);
    const int sh = (int)(spr.h * bScale);
    if (sw <= 0 || sh <= 0) return;

    const int x0 = (bx0 < 0) ? 0 : bx0;
    const int y0 = (by0 < 0) ? 0 : by0;
    const int x1 = (bx0 + sw > BUF_W) ? BUF_W : (bx0 + sw);
    const int y1 = (by0 + sh > BUF_H) ? BUF_H : (by0 + sh);
    if (x0 >= x1 || y0 >= y1) return;

    const uint16_t* pal = spr.palette;
    const uint8_t*  px  = spr.pixels;
    const int step = (int)(65536.0f / bScale);

    int curY = (y0 - by0) * step;
    for (int dy = y0; dy < y1; dy++, curY += step) {
        const int sy = curY >> 16;
        if ((unsigned)sy >= (unsigned)spr.h) continue;
        const uint8_t* srcRow = px + sy * spr.w;
        uint16_t* dstRow = s_buf + dy * BUF_W;
        int curX = (x0 - bx0) * step;
        if (!flipX) {
            for (int dx = x0; dx < x1; dx++, curX += step) {
                const int sx = curX >> 16;
                if ((unsigned)sx >= (unsigned)spr.w) continue;
                const uint8_t idx = srcRow[sx];
                if (idx != 0) dstRow[dx] = pal[idx];
            }
        } else {
            for (int dx = x0; dx < x1; dx++, curX += step) {
                const int sx = (int)spr.w - 1 - (curX >> 16);
                if ((unsigned)sx >= (unsigned)spr.w) continue;
                const uint8_t idx = srcRow[sx];
                if (idx != 0) dstRow[dx] = pal[idx];
            }
        }
    }
}

static void drawBootSprite(const lv_img_dsc_t* dsc, int dstX, int dstY, float scale, bool flipX) {
    if (!dsc) return;
    const int bx0 = dstX >> 1;
    const int by0 = dstY >> 1;
    const float bScale = scale * 0.5f;
    const int w = dsc->header.w;
    const int h = dsc->header.h;
    const int sw = (int)(w * bScale);
    const int sh = (int)(h * bScale);
    if (sw <= 0 || sh <= 0) return;

    const int x0 = (bx0 < 0) ? 0 : bx0;
    const int y0 = (by0 < 0) ? 0 : by0;
    const int x1 = (bx0 + sw > BUF_W) ? BUF_W : (bx0 + sw);
    const int y1 = (by0 + sh > BUF_H) ? BUF_H : (by0 + sh);
    if (x0 >= x1 || y0 >= y1) return;

    const uint8_t* data = dsc->data;
    const int step = (int)(65536.0f / bScale);

    int curY = (y0 - by0) * step;
    for (int dy = y0; dy < y1; dy++, curY += step) {
        const int sy = curY >> 16;
        if ((unsigned)sy >= (unsigned)h) continue;
        uint16_t* dstRow = s_buf + dy * BUF_W;
        const uint8_t* srcRow = data + sy * w * 3;
        int curX = (x0 - bx0) * step;
        for (int dx = x0; dx < x1; dx++, curX += step) {
            int sx = curX >> 16;
            if ((unsigned)sx >= (unsigned)w) continue;
            if (flipX) sx = w - 1 - sx;
            const uint8_t* p = srcRow + sx * 3;
            const uint8_t a = p[2];
            if (a > 16) {
                const uint16_t fg = (uint16_t)p[0] | ((uint16_t)p[1] << 8);
                dstRow[dx] = (a >= 245) ? fg : blend565(dstRow[dx], fg, a);
            }
        }
    }
}

static void drawHeartPixel(int cx, int cy, uint16_t col) {
    static const char* HEART[6] = {
        ".##.##.",
        "#######",
        "#######",
        ".#####.",
        "..###..",
        "...#...",
    };
    const int bcx = cx >> 1;
    const int bcy = cy >> 1;
    for (int r = 0; r < 6; r++) {
        for (int c = 0; c < 7; c++) {
            if (HEART[r][c] == '#') {
                fillBufRect(bcx - 3 + c, bcy - 3 + r, 1, 1, col);
            }
        }
    }
}

static void drawBubbleBuf(uint32_t nowMs, int cam, int camY) {
    if (nowMs >= s_bubbleUntilMs || s_bubbleTxt[0] == '\0') return;

    char line1[64] = "";
    char line2[64] = "";
    const int len = (int)strlen(s_bubbleTxt);
    if (len <= 34) {
        strncpy(line1, s_bubbleTxt, sizeof(line1) - 1);
    } else {
        int split = 34;
        while (split > 12 && s_bubbleTxt[split] != ' ') split--;
        if (s_bubbleTxt[split] != ' ') split = 34;
        strncpy(line1, s_bubbleTxt, split);
        line1[split] = '\0';
        const char* rest = s_bubbleTxt + split;
        while (*rest == ' ') rest++;
        strncpy(line2, rest, sizeof(line2) - 1);
    }

    const int w1 = GameGfx::measureText(line1, 1);
    const int w2 = (line2[0] != '\0') ? GameGfx::measureText(line2, 1) : 0;
    const int tw = (w1 > w2) ? w1 : w2;
    const int lines = (line2[0] != '\0') ? 2 : 1;
    const int bw = tw + 14;
    const int bh = lines * 10 + 8;

    int bx = ((int)s_px - cam) / 2 - bw / 2;
    int by = ((int)s_py - camY) / 2 - 54 - bh;
    if (bx < 6) bx = 6;
    if (bx + bw > BUF_W - 6) bx = BUF_W - 6 - bw;
    if (by < 4) by = 4;
    if (by + bh > BUF_H - 60) by = BUF_H - 60 - bh;

    fillBufRect(bx + 1, by + 1, bw, bh, c565(15, 23, 42));
    fillBufRect(bx, by, bw, bh, c565(255, 255, 255));
    fillBufRect(bx, by, bw, 1, c565(15, 23, 42));
    fillBufRect(bx, by + bh - 1, bw, 1, c565(15, 23, 42));
    fillBufRect(bx, by, 1, bh, c565(15, 23, 42));
    fillBufRect(bx + bw - 1, by, 1, bh, c565(15, 23, 42));

    GameGfx::drawText(s_buf, BUF_W, BUF_H, bx + 7, by + 5, line1, c565(15, 23, 42), 1);
    if (line2[0] != '\0') {
        GameGfx::drawText(s_buf, BUF_W, BUF_H, bx + 7, by + 15, line2, c565(15, 23, 42), 1);
    }
}

static void drawControlPadBuf(const TouchPadRect& scrPad, const char* lbl, uint16_t fill, bool pressed) {
    const int bx = scrPad.x >> 1;
    const int by = (scrPad.y - HUD_H) >> 1;
    const int bw = scrPad.w >> 1;
    const int bh = scrPad.h >> 1;

    blendBufRect(bx, by, bw, bh, fill, pressed ? 230 : 148);
    const uint16_t rim = pressed ? c565(255, 255, 255) : c565(203, 213, 225);
    fillBufRect(bx, by, bw, 1, rim);
    fillBufRect(bx, by + bh - 1, bw, 1, rim);
    fillBufRect(bx, by, 1, bh, rim);
    fillBufRect(bx + bw - 1, by, 1, bh, rim);

    const int scale = (strlen(lbl) == 1) ? 2 : 1;
    const int tw = GameGfx::measureText(lbl, scale);
    GameGfx::drawText(s_buf, BUF_W, BUF_H, bx + (bw - tw) / 2, by + (bh - 7 * scale) / 2,
                      lbl, c565(255, 255, 255), scale);
}

static void renderWorld(bool drawControls) {
    if (!s_buf) return;
    const int cam  = (int)s_camX;
    const int camY = (int)s_camY;
    const uint32_t nowMs = millis();

    // 1) Hintergrund-Gradient nach Theme
    uint8_t topR = 110, topG = 195, topB = 248;
    uint8_t botR = 215, botG = 242, botB = 255;
    if (s_theme == LevelTheme::Kitchen) {
        topR = 255; topG = 236; topB = 185;
        botR = 255; botG = 249; botB = 230;
    } else if (s_theme == LevelTheme::LivingRoom) {
        topR = 30;  topG = 48;  topB = 92;
        botR = 72;  botG = 96;  botB = 148;
    } else if (s_theme == LevelTheme::RainGarden) {
        topR = 52;  topG = 72;  topB = 104;
        botR = 128; botG = 152; botB = 182;
    } else if (s_theme == LevelTheme::DuskGarden) {
        topR = 124; topG = 58;  topB = 126;
        botR = 251; botG = 176; botB = 118;
    } else if (s_theme == LevelTheme::Garage) {
        topR = 34;  topG = 39;  topB = 46;
        botR = 74;  botG = 82;  botB = 92;
    } else if (s_theme == LevelTheme::Forest) {
        topR = 96;  topG = 186; topB = 232;
        botR = 204; botG = 242; botB = 216;
    } else if (s_theme == LevelTheme::Attic) {
        topR = 62;  topG = 38;  topB = 24;
        botR = 112; botG = 74;  botB = 46;
    } else if (s_theme == LevelTheme::Laundry) {
        topR = 46;  topG = 66;  topB = 82;
        botR = 94;  botG = 118; botB = 134;
    }

    const int BANDS = 24;
    for (int b = 0; b < BANDS; b++) {
        const uint8_t rr = (uint8_t)(topR + (botR - topR) * b / (BANDS - 1));
        const uint8_t gg = (uint8_t)(topG + (botG - topG) * b / (BANDS - 1));
        const uint8_t bb = (uint8_t)(topB + (botB - topB) * b / (BANDS - 1));
        fillBufRect(0, b * (BUF_H / BANDS), BUF_W, (BUF_H / BANDS) + 1, c565(rr, gg, bb));
    }

    // 2) Parallax-Kulisse
    if (s_theme == LevelTheme::Garden || s_theme == LevelTheme::RainGarden ||
        s_theme == LevelTheme::DuskGarden || s_theme == LevelTheme::Forest) {
        if (s_theme == LevelTheme::Garden || s_theme == LevelTheme::Forest) {
            fillRect(1080 - (cam / 10) % 400, 48 - camY / 4, 74, 74, c565(254, 240, 138));
            fillRect(1092 - (cam / 10) % 400, 60 - camY / 4, 50, 50, c565(250, 204, 21));
        } else if (s_theme == LevelTheme::DuskGarden) {
            fillRect(1040 - (cam / 10) % 400, 110 - camY / 4, 90, 90, c565(253, 186, 116));
            fillRect(1054 - (cam / 10) % 400, 124 - camY / 4, 62, 62, c565(249, 115, 22));
        }
        const uint16_t cloudCol = (s_theme == LevelTheme::RainGarden) ? c565(94, 108, 128) : c565(255, 255, 255);
        for (int i = 0; i < 6; i++) {
            const int cx = ((i * 520 - (cam / 3)) % 2200 + 2200) % 2200 - 200;
            const int cy = 58 + (i % 3) * 42 - camY / 3;
            if (cy > -90 && cy < PLAY_H + 60) {
                fillRect(cx, cy + 16, 152, 34, cloudCol);
                fillRect(cx + 24, cy, 94, 34, cloudCol);
            }
        }
        if (s_theme == LevelTheme::Forest) {
            // Ferne Wald-Silhouetten im Hintergrund
            const int fOff = -((cam / 2) % 340);
            for (int fx = fOff - 170; fx < PLAY_W + 220; fx += 340) {
                const int fy = GROUND_Y - camY;
                fillRect(fx + 52, fy - 240, 32, 240, c565(82, 118, 92));
                fillRoundBox(fx, fy - 330, 136, 118, c565(58, 136, 86), c565(42, 104, 64));
            }
        } else {
            const uint16_t fenceCol = (s_theme == LevelTheme::RainGarden) ? c565(180, 195, 210) : c565(241, 245, 249);
            const uint16_t fenceRim = c565(100, 116, 139);
            const int fy = GROUND_Y - camY;
            if (fy > 0 && fy < PLAY_H + 110) {
                fillRect(0, fy - 76, PLAY_W, 10, fenceCol);
                fillRect(0, fy - 36, PLAY_W, 10, fenceCol);
                const int off = -((cam * 55 / 100) % 72);
                for (int x = off - 72; x < PLAY_W + 72; x += 72) {
                    fillRoundBox(x, fy - 102, 26, 102, fenceCol, fenceRim);
                }
            }
        }
    } else if (s_theme == LevelTheme::Kitchen) {
        const uint16_t tileLine = c565(235, 218, 175);
        for (int y = 90; y < GROUND_Y; y += 70) fillRect(0, y - camY, PLAY_W, 2, tileLine);
        const int off = -((cam / 2) % 90);
        for (int x = off; x < PLAY_W; x += 90) fillRect(x, 90 - camY, 2, GROUND_Y - 90, tileLine);
        for (int i = 0; i < 4; i++) {
            const int wx = ((i * 680 - (cam / 2)) % 2720 + 2720) % 2720 - 200;
            fillRoundBox(wx, 110 - camY, 170, 145, c565(186, 230, 253), c565(120, 82, 48));
            fillRect(wx + 83, 110 - camY, 4, 145, c565(120, 82, 48));
            fillRect(wx, 180 - camY, 170, 4, c565(120, 82, 48));
        }
    } else if (s_theme == LevelTheme::LivingRoom) {
        for (int i = 0; i < 4; i++) {
            const int wx = ((i * 740 - (cam / 2)) % 2960 + 2960) % 2960 - 200;
            fillRoundBox(wx, 85 - camY, 200, 175, c565(15, 23, 42), c565(180, 130, 80));
            fillRect(wx + 140, 110 - camY, 24, 24, c565(254, 240, 138));
            fillRect(wx + 35, 130 - camY, 6, 6, c565(255, 255, 255));
            fillRect(wx + 95, 175 - camY, 5, 5, c565(255, 255, 255));
        }
        fillRect(0, GROUND_Y - 14 - camY, PLAY_W, 14, c565(120, 74, 42));
    } else if (s_theme == LevelTheme::Attic) {
        // Dachboden: schraege Holzbalken + Dachfenster
        const int off = -((cam / 2) % 440);
        for (int ax = off - 220; ax < PLAY_W + 440; ax += 440) {
            fillRect(ax, 0, 26, PLAY_H, c565(82, 52, 30));
            fillRoundBox(ax + 150, 95 - camY / 2, 160, 110, c565(125, 211, 252), c565(92, 58, 34));
            fillRect(ax + 228, 95 - camY / 2, 4, 110, c565(92, 58, 34));
            fillRect(ax + 150, 148 - camY / 2, 160, 4, c565(92, 58, 34));
        }
    } else if (s_theme == LevelTheme::Laundry) {
        // Waschkeller: Kachelwand + Kupferrohre + Waschmaschinen-Silhouetten
        const uint16_t grout = c565(74, 96, 112);
        const int offX = -((cam / 2) % 100);
        for (int x = offX; x < PLAY_W; x += 100) fillRect(x, 0, 2, PLAY_H, grout);
        for (int y = ((-camY / 2) % 80); y < PLAY_H; y += 80) fillRect(0, y, PLAY_W, 2, grout);
        fillRect(0, 62 - camY / 3, PLAY_W, 14, c565(180, 112, 68));
        fillRect(0, 86 - camY / 3, PLAY_W, 10, c565(148, 163, 184));
        const int wOff = -((cam * 65 / 100) % 520);
        const int wy = GROUND_Y - camY;
        if (wy > 0 && wy < PLAY_H + 140) {
            for (int wx = wOff - 200; wx < PLAY_W + 200; wx += 520) {
                fillRoundBox(wx, wy - 120, 110, 120, c565(226, 232, 240), c565(100, 116, 139));
                fillRoundBox(wx + 24, wy - 92, 62, 62, c565(56, 189, 248), c565(71, 85, 105));
            }
        }
    } else {
        // Tiefgarage: Betonpfeiler, Parkbuchten P1..P45, Neonroehren & gelb-schwarze Streifen
        fillRect(0, 0, PLAY_W, 22, c565(45, 52, 62));
        for (int i = 0; i < 46; i++) {
            const int px = i * 420 - cam;
            if (px < -120 || px > PLAY_W + 120) continue;
            const int byTop = 22 - camY;
            const int byBot = GROUND_Y - camY;
            fillRect(px, -400 - camY, 48, GROUND_Y + 400, c565(88, 96, 108));
            fillRect(px, byBot - 96, 48, 18, c565(234, 179, 8));
            fillRoundBox(px + 6, byBot - 340, 36, 28, c565(30, 41, 59), c565(250, 204, 21));
            char bay[8];
            snprintf(bay, sizeof(bay), "P%d", i + 1);
            GameGfx::drawText(s_buf, BUF_W, BUF_H, (px + 12) >> 1, (byBot - 332) >> 1, bay, c565(250, 204, 21), 1);

            const bool flicker = ((i % 4) == 2) && (((nowMs / 130) % 11) == 0);
            if (!flicker && byTop > -40 && byTop < PLAY_H) {
                fillRect(px + 130, byTop, 150, 12, c565(224, 242, 254));
                blendBufRect((px + 115) >> 1, (byTop - 4) >> 1, 90, 24, c565(186, 230, 253), 36);
            }
        }
    }

    // 2b) Kletterbaeume (Stamm + runde grune Blaetterkrone hinter Plattformen)
    for (int i = 0; i < s_treeCount; i++) {
        const ClimbTree& tr = s_trees[i];
        const int sx = tr.x - cam;
        const int syTop = tr.yTop - camY;
        const int syBot = tr.yBottom - camY;
        if (sx + tr.canopyW < 0 || sx - tr.canopyW > PLAY_W) continue;
        if (syBot < -40 || syTop - 110 > PLAY_H) continue;
        const int th = tr.yBottom - tr.yTop;
        fillRoundBox(sx - tr.trunkW / 2, syTop, tr.trunkW, th, c565(120, 74, 42), c565(68, 38, 18));
        fillRect(sx - 6, syTop + 14, 10, th - 28, c565(148, 96, 56));
        const int cw = tr.canopyW;
        fillRoundBox(sx - cw / 2, syTop - 78, cw, 92, c565(34, 139, 68), c565(20, 83, 45));
        fillRoundBox(sx - cw / 3, syTop - 108, (cw * 2) / 3, 62, c565(74, 222, 128), c565(22, 163, 74));
    }

    // 2c) Tueren / AUSGANG-Pfeile (Tiefgarage & Waschkeller)
    for (int i = 0; i < s_doorCount; i++) {
        const GarageDoor& gd = s_doors[i];
        const int sx = gd.x - cam;
        const int sy = gd.y - camY;
        if (sx < -140 || sx > PLAY_W + 140 || sy < -100 || sy > PLAY_H + 180) continue;
        if (gd.wrong) {
            fillRoundBox(sx - 38, sy - 120, 76, 120, c565(51, 65, 85), c565(15, 23, 42));
            fillRect(sx - 28, sy - 106, 56, 40, c565(30, 41, 59));
            fillRect(sx + 20, sy - 54, 8, 8, c565(250, 204, 21));
            fillRoundBox(sx - 44, sy - 148, 88, 24, c565(185, 28, 28), c565(254, 202, 202));
            GameGfx::drawText(s_buf, BUF_W, BUF_H, (sx - 38) >> 1, (sy - 142) >> 1, gd.label, c565(255, 255, 255), 1);
        } else {
            const bool pulse = ((nowMs / 350) & 1) != 0;
            fillRoundBox(sx - 64, sy - 165, 128, 34, pulse ? c565(22, 163, 74) : c565(21, 128, 61), c565(187, 247, 208));
            GameGfx::drawText(s_buf, BUF_W, BUF_H, (sx - 52) >> 1, (sy - 154) >> 1, gd.label, c565(255, 255, 255), 1);
        }
    }

    // 3) Plattformen zeichnen
    for (int i = 0; i < s_platCount; i++) {
        const Platform& p = s_plats[i];
        const int sx = p.x - cam;
        const int sy = p.y - camY;
        if (sx + p.w < 0 || sx > PLAY_W || sy + p.h < -30 || sy > PLAY_H + 30) continue;
        if (p.style == 0) {
            fillRect(sx, sy, p.w, p.h, c565(120, 78, 44));
            fillRect(sx, sy, p.w, 18, c565(74, 222, 128));
            fillRect(sx, sy + 16, p.w, 4, c565(22, 101, 52));
        } else if (p.style == 1) {
            fillRoundBox(sx, sy, p.w, p.h, c565(217, 119, 6), c565(92, 45, 12));
            fillRect(sx + 6, sy + 5, p.w - 12, 5, c565(251, 191, 36));
        } else if (p.style == 2) {
            fillRoundBox(sx, sy, p.w, p.h, c565(203, 150, 96), c565(78, 48, 22));
            fillRect(sx + 4, sy + 3, p.w - 8, 6, c565(235, 200, 155));
        } else if (p.style == 3) {
            fillRoundBox(sx, sy, p.w, p.h, c565(100, 116, 139), c565(30, 41, 59));
            fillRect(sx + 4, sy + 3, p.w - 8, 7, c565(148, 163, 184));
        } else {
            if (p.h >= 70) {
                fillRect(sx, sy, p.w, p.h, c565(58, 64, 72));
                fillRect(sx, sy, p.w, 6, c565(148, 163, 184));
            } else {
                const uint16_t carCol = (i & 1) ? c565(59, 130, 246) : c565(239, 68, 68);
                fillRoundBox(sx, sy, p.w, p.h + 18, carCol, c565(15, 23, 42));
                fillRect(sx + 18, sy + 6, p.w - 36, 10, c565(186, 230, 253));
                fillRect(sx + 16, sy + p.h + 10, 24, 14, c565(15, 23, 42));
                fillRect(sx + p.w - 40, sy + p.h + 10, 24, 14, c565(15, 23, 42));
            }
        }
    }

    // 4) Nasses Gras / Pfuetzen + gefaehrliche Grasbueschel
    const int wave = (int)((nowMs / 180) % 12);
    for (int i = 0; i < s_wetCount; i++) {
        const WetPatch& w = s_wets[i];
        const int sx = w.x - cam;
        const int sy = w.y - camY;
        if (sx + w.w < 0 || sx > PLAY_W || sy < -40 || sy > PLAY_H + 100) continue;
        if (w.deep) {
            fillRect(sx, sy - 26, w.w, 110, c565(37, 99, 235));
            fillRect(sx, sy - 26, w.w, 8, c565(125, 211, 252));
        } else {
            fillRect(sx, sy - 8, w.w, 14, c565(56, 189, 248));
            for (int bx = 8 + wave; bx < w.w - 10; bx += 22) {
                fillRect(sx + bx, sy - 16, 4, 8, c565(22, 163, 74));
                fillRect(sx + bx + 6, sy - 12, 4, 4, c565(186, 230, 253));
            }
        }
    }

    for (int i = 0; i < s_tuftCount; i++) {
        const GrassTuft& gt = s_tufts[i];
        const int sx = gt.x - cam;
        const int sy = gt.y - camY;
        if (sx < -90 || sx > PLAY_W + 90 || sy < -80 || sy > PLAY_H + 90) continue;
        drawSprite8(spr_grass_tuft, sx - spr_grass_tuft.w / 2, sy - spr_grass_tuft.h + 4);
    }

    // 5) Hoelzerne Katzenleitern
    for (int i = 0; i < s_ladderCount; i++) {
        const Ladder& ld = s_ladders[i];
        const int sx = ld.x - cam;
        const int syTop = ld.yTop - camY;
        const int syBot = ld.yBottom - camY;
        if (sx + ld.w < 0 || sx > PLAY_W || syBot < -30 || syTop > PLAY_H + 30) continue;
        const int lh = ld.yBottom - ld.yTop;
        const uint16_t wood  = c565(180, 115, 55);
        const uint16_t darkW = c565(90, 50, 18);
        fillRoundBox(sx, syTop, 10, lh, wood, darkW);
        fillRoundBox(sx + ld.w - 10, syTop, 10, lh, wood, darkW);
        for (int ry = ld.yTop + 22; ry < ld.yBottom - 10; ry += 28) {
            fillRoundBox(sx + 6, ry - camY, ld.w - 12, 9, c565(215, 155, 90), darkW);
        }
    }

    // 5b) Schwing-Seile (Ranken / Waescheleinen / Garagenketten)
    for (int i = 0; i < s_ropeCount; i++) {
        const SwingRope& rp = s_ropes[i];
        const int ax = rp.anchorX - cam;
        const int ay = rp.anchorY - camY;
        if (ax < -260 || ax > PLAY_W + 260) continue;
        const float dispAng = (s_onRope == i) ? rp.angle : (rp.angle + sinf(nowMs * 0.0022f + i * 1.7f) * 0.05f);
        const int tx = ax + (int)(sinf(dispAng) * rp.len);
        const int ty = ay + (int)(cosf(dispAng) * rp.len);
        if (max(ay, ty) < -40 || min(ay, ty) > PLAY_H + 40) continue;
        const uint16_t ropeCol = (rp.style == 1) ? c565(241, 245, 249)
                               : (rp.style == 2 ? c565(148, 163, 184) : c565(180, 130, 72));
        fillRoundBox(ax - 10, ay - 6, 20, 10, c565(71, 85, 105), c565(15, 23, 42));
        drawLineScreen(ax, ay, tx, ty, 6, ropeCol);
        fillRoundBox(tx - 10, ty - 6, 20, 14, c565(245, 158, 11), c565(92, 45, 12));
    }

    // 5c) Takt-Sprinkler / Tropfende Rohre
    for (int i = 0; i < s_jetCount; i++) {
        const HazardJet& j = s_jets[i];
        const int sx = j.x - cam;
        const int sy = j.y - camY;
        if (sx < -60 || sx > PLAY_W + 60) continue;
        const uint32_t ph = (nowMs + j.phaseMs) % j.periodMs;
        const bool active = (ph < j.onMs);
        const bool warn   = (!active && ph >= (uint32_t)(j.periodMs > 500 ? j.periodMs - 500 : 0));
        fillRoundBox(sx - 16, sy - 10, 32, 16, c565(100, 116, 139), c565(15, 23, 42));
        if (active) {
            const int yTop = j.fromCeiling ? sy : (sy - j.h);
            fillRect(sx - 10, yTop, 20, j.h, c565(56, 189, 248));
            const int dropOff = (int)((nowMs / 18) % 28);
            for (int dy = dropOff; dy < j.h - 10; dy += 28) {
                fillRect(sx - 5, yTop + dy, 10, 12, c565(224, 242, 254));
            }
        } else if (warn) {
            fillRect(sx - 6, j.fromCeiling ? (sy + 8) : (sy - 20), 12, 10, c565(125, 211, 252));
        }
    }

    // 6) Items, Checkpoints, Handtuchstapel & Ziele
    for (int i = 0; i < s_itemCount; i++) {
        const Item& it = s_items[i];
        if (it.collected && it.kind != ItemKind::CatMat && it.kind != ItemKind::PetSpot && it.kind != ItemKind::Towel) continue;
        const int sx = it.x - cam;
        const int sy = it.y - camY;
        if (sx < -100 || sx > PLAY_W + 100 || sy < -130 || sy > PLAY_H + 100) continue;
        const int bob = ((it.kind == ItemKind::Salmon || it.kind == ItemKind::Milk))
                        ? (int)(sinf((nowMs + i * 250) * 0.006f) * 5.0f) : 0;

        switch (it.kind) {
            case ItemKind::Salmon:
                drawSprite8(spr_bowl_salmon, sx - 32, sy - 52 + bob);
                break;
            case ItemKind::Kibble:
                drawSprite8(it.upgraded ? spr_bowl_salmon : spr_bowl_kibble, sx - 32, sy - 52);
                break;
            case ItemKind::Milk:
                drawSprite8(spr_saucer_milk, sx - 32, sy - 52 + bob);
                break;
            case ItemKind::CatMat: {
                drawSprite8(spr_catmat, sx - 32, sy - 50);
                const uint16_t ledCol = it.collected ? c565(56, 189, 248) : c565(148, 163, 184);
                fillRect(sx - 5, sy - 62, 10, 10, ledCol);
                break;
            }
            case ItemKind::PetSpot: {
                const int hy = sy - 106 + (int)(sinf(nowMs * 0.005f) * 8.0f);
                fillRoundBox(sx - 22, hy, 44, 24, c565(253, 210, 175), c565(120, 72, 48));
                fillRect(sx - 18, hy + 20, 10, 12, c565(253, 210, 175));
                fillRect(sx - 4,  hy + 20, 10, 14, c565(253, 210, 175));
                fillRect(sx + 10, hy + 20, 10, 11, c565(253, 210, 175));
                if (!it.collected || ((nowMs / 400) & 1)) {
                    drawHeartPixel(sx, hy - 14, c565(244, 63, 94));
                }
                break;
            }
            case ItemKind::CatFlap:
                drawSprite8(spr_cat_flap, sx - 44, sy - 84, false, 1.45f);
                break;
            case ItemKind::BasketGoal:
                if (s_mode == GameMode::Victory || s_mode == GameMode::LevelClear) {
                    drawSprite8(spr_lola_sleep_basket, sx - 58, sy - 92);
                } else {
                    drawSprite8(spr_basket_empty, sx - 44, sy - 78, false, 1.40f);
                }
                break;
            case ItemKind::Towel:
                drawSprite8(spr_towel_station, sx - spr_towel_station.w / 2, sy - spr_towel_station.h + 4);
                break;
        }
    }

    // 7) Freunde: Fuchs, Entenkueken-Herrchen & Mr. Snuggles
    for (int i = 0; i < s_friendCount; i++) {
        const FriendNpc& fn = s_friends[i];
        const int sx = fn.x - cam;
        const int sy = fn.y - camY;
        if (sx < -120 || sx > PLAY_W + 120 || sy < -140 || sy > PLAY_H + 140) continue;
        const LolaSprite8& spr = (fn.kind == FriendKind::Fox) ? spr_fox_friend
                               : (fn.kind == FriendKind::Duckling ? spr_duckling_friend : spr_mr_snuggles);
        const int bob = (int)(sinf((nowMs + i * 320) * 0.005f) * 3.0f);
        drawSprite8(spr, sx - spr.w / 2, sy - spr.h + bob, s_px < fn.x);
        if (fabsf(s_px - fn.x) < 180.0f && fabsf(s_py - fn.y) < 140.0f) {
            drawHeartPixel(sx, sy - spr.h - 10, c565(250, 204, 21));
        }
    }

    // 7b) Regenwuermer (Beute!)
    for (int i = 0; i < s_wormCount; i++) {
        const Earthworm& wm = s_worms[i];
        if (wm.caught || wm.hiding) continue;
        const int sx = (int)wm.x - cam;
        const int sy = (int)wm.y - camY;
        if (sx < -80 || sx > PLAY_W + 80 || sy < -80 || sy > PLAY_H + 80) continue;
        const int sink = (int)(wm.hideTimer * 10.0f);
        const int wig  = (int)(sinf(nowMs * 0.015f + i) * 3.0f);
        drawSprite8(spr_worm, sx - spr_worm.w / 2, sy - spr_worm.h + 4 + sink + wig, !wm.facingRight);
        if (wm.hideTimer > 0.7f) {
            GameGfx::drawText(s_buf, BUF_W, BUF_H, sx >> 1, (sy - spr_worm.h - 16) >> 1, "!", c565(244, 63, 94), 1);
        }
    }

    // 7c) Stomp-Kaefer
    for (int i = 0; i < s_beetleCount; i++) {
        const Beetle& bt = s_beetles[i];
        const int sx = (int)bt.x - cam;
        const int sy = (int)bt.y - camY;
        if (sx < -80 || sx > PLAY_W + 80 || sy < -80 || sy > PLAY_H + 80) continue;
        if (nowMs < bt.respawnMs) {
            fillRoundBox(sx - 20, sy - 14, 40, 14, c565(67, 56, 202), c565(15, 23, 42));
            continue;
        }
        drawSprite8(spr_beetle, sx - spr_beetle.w / 2, sy - spr_beetle.h + 4, !bt.facingRight);
    }

    // 7d) Stacheligel (NICHT draufhuepfen!)
    for (int i = 0; i < s_hedgehogCount; i++) {
        const Hedgehog& hg = s_hedgehogs[i];
        const int sx = (int)hg.x - cam;
        const int sy = (int)hg.y - camY;
        if (sx < -90 || sx > PLAY_W + 90 || sy < -80 || sy > PLAY_H + 80) continue;
        drawSprite8(spr_hedgehog, sx - spr_hedgehog.w / 2, sy - spr_hedgehog.h + 4, !hg.facingRight);
    }

    // 7e) Staubsauger-Roboter
    for (int i = 0; i < s_vacBotCount; i++) {
        const VacBot& vb = s_vacBots[i];
        const int sx = (int)vb.x - cam;
        const int sy = (int)vb.y - camY;
        if (sx < -100 || sx > PLAY_W + 100 || sy < -80 || sy > PLAY_H + 80) continue;
        if (nowMs < vb.stunUntilMs && ((nowMs / 100) & 1)) continue;
        drawSprite8(spr_vacbot, sx - spr_vacbot.w / 2, sy - spr_vacbot.h + 2, !vb.facingRight);
        const uint16_t led = ((nowMs / 250) & 1) ? c565(34, 211, 238) : c565(244, 63, 94);
        fillRect(sx - 4, sy - spr_vacbot.h + 12, 8, 6, led);
    }

    // 7f) Freche Elstern (fliegen)
    for (int i = 0; i < s_magpieCount; i++) {
        const Magpie& mp = s_magpies[i];
        const int sx = (int)mp.x - cam;
        const int sy = (int)mp.y - camY;
        if (sx < -100 || sx > PLAY_W + 100 || sy < -100 || sy > PLAY_H + 100) continue;
        if (nowMs < mp.stunUntilMs && ((nowMs / 100) & 1)) continue;
        const LolaSprite8& mspr = (mp.frame == 0) ? spr_magpie_0 : spr_magpie_1;
        drawSprite8(mspr, sx - mspr.w / 2, sy - mspr.h / 2, !mp.facingRight);
    }

    // 8) Orangene Gegner-Katzen
    for (int i = 0; i < s_orangeCatCount; i++) {
        const OrangeCat& oc = s_orangeCats[i];
        const int sx = (int)oc.x - cam;
        const int sy = (int)oc.y - camY;
        if (sx < -100 || sx > PLAY_W + 100 || sy < -100 || sy > PLAY_H + 100) continue;
        const bool stunned = (nowMs < oc.stunUntilMs);
        if (stunned && ((nowMs / 100) & 1)) continue;
        const LolaSprite8& ospr = (oc.frame == 0) ? spr_orange_cat_0 : spr_orange_cat_1;
        drawSprite8(ospr, sx - ospr.w / 2, sy - ospr.h, !oc.facingRight);
    }

    // 9) Krabbel-Babys
    for (int i = 0; i < s_babyCount; i++) {
        const BabyEnemy& bb = s_babies[i];
        if (!bb.active) continue;
        const int sx = (int)bb.x - cam;
        const int sy = (int)bb.y - camY;
        if (sx < -120 || sx > PLAY_W + 120 || sy < -120 || sy > PLAY_H + 120) continue;
        const LolaSprite8& bspr = (bb.frame == 0) ? spr_baby_chase_0 : spr_baby_chase_1;
        drawSprite8(bspr, sx - bspr.w / 2, sy - bspr.h, !bb.facingRight);
        if (nowMs < bb.stunUntilMs) {
            drawHeartPixel(sx, sy - bspr.h - 8, c565(250, 204, 21));
        }
    }

    // 10) Lola zeichnen
    const bool sleepingGoal = (s_mode == GameMode::Victory || s_mode == GameMode::LevelClear) && s_hasBasketGoal;
    if (!sleepingGoal) {
        const bool invBlink = (nowMs < s_invulnUntilMs) && (((nowMs / 90) & 1) != 0);
        if (!invBlink) {
            const int lx = (int)s_px - cam;
            const int ly = (int)s_py - camY;
            if (nowMs < s_foxShieldUntilMs) {
                fillRoundBox(lx - 56, ly - 102, 112, 8, c565(251, 146, 60), c565(254, 240, 138));
            } else if (nowMs < s_highJumpUntilMs) {
                fillRoundBox(lx - 54, ly - 98, 108, 8, c565(16, 185, 129), c565(167, 243, 208));
            } else if (nowMs < s_milkUntilMs) {
                fillRoundBox(lx - 54, ly - 96, 108, 8, c565(125, 211, 252), c565(255, 255, 255));
            }

            if (nowMs < s_napUntilMs) {
                drawBootSprite(&boot_lola_sit_1, lx - 64, ly - 102, 0.76f, !s_facingRight);
            } else if (s_onLadder || s_onRope >= 0) {
                drawSprite8(spr_lola_climb, lx - spr_lola_climb.w / 2, ly - spr_lola_climb.h,
                            (s_onRope >= 0) ? !s_facingRight : (((int)(s_py / 24.0f) & 1) != 0));
            } else if (nowMs < s_snootyUntilMs || s_wetness >= 99.0f) {
                drawSprite8(spr_lola_snooty, lx - spr_lola_snooty.w / 2, ly - spr_lola_snooty.h, !s_facingRight);
            } else if (!s_onGround) {
                drawSprite8(spr_lola_jump, lx - spr_lola_jump.w / 2, ly - spr_lola_jump.h, !s_facingRight);
            } else if (fabsf(s_vx) > 25.0f) {
                drawBootSprite(BOOT_LOLA_WALK_FRAMES[s_walkIdx % BOOT_LOLA_WALK_COUNT],
                               lx - 64, ly - 94, 0.76f, !s_facingRight);
            } else if (nowMs < s_meowAnimUntilMs) {
                drawBootSprite(&boot_lola_sit_1, lx - 64, ly - 102, 0.76f, !s_facingRight);
            } else {
                drawBootSprite(&boot_lola_sit_0, lx - 64, ly - 102, 0.76f, !s_facingRight);
            }
        }
    }

    // 11) Animierter Regen im Vordergrund
    if (s_isRaining) {
        const uint16_t rainCol = c565(186, 230, 253);
        const int ryShift = (int)((nowMs / 4) % 36);
        const int rxShift = (int)((nowMs / 14) % 36);
        for (int rx = -rxShift; rx < BUF_W; rx += 28) {
            for (int ry = ryShift; ry < BUF_H - 28; ry += 36) {
                const int x = rx + (ry / 3);
                if (x >= 0 && x < BUF_W) {
                    fillBufRect(x, ry, 1, 7, rainCol);
                }
            }
        }
    }

    // 12) Partikel
    for (int i = 0; i < MAX_PARTS; i++) {
        if (s_parts[i].life <= 0.0f) continue;
        fillRect((int)s_parts[i].x - cam, (int)s_parts[i].y - camY, s_parts[i].size, s_parts[i].size, s_parts[i].col);
    }

    // 13) Sprechblase & Touchpads
    drawBubbleBuf(nowMs, cam, camY);
    if (drawControls) {
        drawControlPadBuf(kPadLeft,  "<",      c565(15, 23, 42),  s_touchLeft);
        drawControlPadBuf(kPadRight, ">",      c565(15, 23, 42),  s_touchRight);
        drawControlPadBuf(kPadMeow,  "MIAU",   c565(234, 88, 12), s_touchMeow);
        drawControlPadBuf(kPadJump,  "SPRUNG", c565(2, 132, 199), s_touchJump);
    }
}

static void blitPlayfield(uint32_t* outSyncUs, uint32_t* outPpaUs) {
    if (!s_buf || !s_ppa) return;
    const uint32_t t0 = micros();
    esp_cache_msync(s_buf, s_bufAllocBytes, ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_TYPE_DATA);
    const uint32_t t1 = micros();
    waitPpaIdle();
    int ppaX = 0, ppaY = 0;
    DisplayOrientation_PpaPos(0, HUD_H, SCREEN_W, PLAY_H, &ppaX, &ppaY);
    s_ppa->pushImageSRM(ppaX, ppaY, 0, 0, 0, 2.0f, 2.0f, BUF_W, BUF_H, s_buf);
    const uint32_t t2 = micros();
    s_curBuf = (uint8_t)(1u - s_curBuf);
    if (s_bufs[s_curBuf]) s_buf = s_bufs[s_curBuf];
    if (outSyncUs) *outSyncUs = t1 - t0;
    if (outPpaUs)  *outPpaUs  = t2 - t1;
}

static void refreshHud() {
    const uint32_t nowMs = millis();
    const bool shieldOn   = (nowMs < s_foxShieldUntilMs);
    const bool highJumpOn = !shieldOn && (nowMs < s_highJumpUntilMs);
    const bool milkOn     = !shieldOn && !highJumpOn && (nowMs < s_milkUntilMs);
    const bool wetOn      = !shieldOn && !highJumpOn && !milkOn && (s_wetness >= 4.0f);

    int barMode = 0;
    int barPct  = 0;
    if (shieldOn)        { barMode = 1; barPct = (int)((s_foxShieldUntilMs - nowMs) * 100 / 8000); }
    else if (highJumpOn) { barMode = 2; barPct = (int)((s_highJumpUntilMs - nowMs) * 100 / 12000); }
    else if (milkOn)     { barMode = 3; barPct = (int)((s_milkUntilMs - nowMs) * 100 / 6000); }
    else if (wetOn)      { barMode = 4; barPct = (int)lrintf(s_wetness); }

    const uint32_t sig = (uint32_t)s_level | ((uint32_t)s_hearts << 4) | ((uint32_t)(s_score & 0x3FFF) << 7) |
                         ((uint32_t)(s_wormsCaught & 0x1F) << 21) | ((uint32_t)(barPct / 5) << 26) |
                         ((uint32_t)barMode << 31) ^ ((uint32_t)s_sfxEnabled << 30);
    if (sig != s_hudSig) {
        s_hudSig = sig;
        if (s_lblLevel) {
            lv_label_set_text_fmt(s_lblLevel, "%s %d/%d · %s",
                                  (s_level >= 3) ? "DLC" : "Lvl",
                                  (int)s_level + 1, 3 + s_dlcCount, s_levelTitle);
        }
        if (s_lblScore) {
            if (s_wormTotal > 0) {
                lv_label_set_text_fmt(s_lblScore, "Punkte: %d · Würmer: %d/%d · Rekord: %d",
                                      s_score, s_wormsCaught, s_wormTotal, s_highScore);
            } else {
                lv_label_set_text_fmt(s_lblScore, "Punkte: %d · Rekord: %d", s_score, s_highScore);
            }
        }
        for (int i = 0; i < 3; i++) {
            if (!s_heartDot[i]) continue;
            const bool full = (i < s_hearts);
            lv_obj_set_style_bg_color(s_heartDot[i],
                full ? lv_color_hex(0xF43F5E) : lv_color_hex(0x334155), 0);
            lv_obj_set_style_border_color(s_heartDot[i],
                full ? lv_color_hex(0xFDA4AF) : lv_color_hex(0x475569), 0);
        }
        if (s_barMilk && s_lblMilk) {
            if (barMode > 0) {
                lv_obj_clear_flag(s_barMilk, LV_OBJ_FLAG_HIDDEN);
                lv_obj_clear_flag(s_lblMilk, LV_OBJ_FLAG_HIDDEN);
                const char* lblTxt = (barMode == 1) ? "Schutz"
                                   : (barMode == 2) ? "Sprung+"
                                   : (barMode == 3) ? "Milch" : "Nässe";
                const lv_color_t col = (barMode == 1) ? lv_color_hex(0xFB923C)
                                     : (barMode == 2) ? lv_color_hex(0x34D399)
                                     : (barMode == 3) ? lv_color_hex(0x38BDF8)
                                     : ((barPct >= 75) ? lv_color_hex(0xEF4444) : lv_color_hex(0x38BDF8));
                lv_label_set_text(s_lblMilk, lblTxt);
                lv_obj_set_style_text_color(s_lblMilk, col, 0);
                lv_obj_set_style_bg_color(s_barMilk, col, LV_PART_INDICATOR);
                lv_bar_set_value(s_barMilk, constrain(barPct, 0, 100), LV_ANIM_OFF);
            } else {
                lv_obj_add_flag(s_barMilk, LV_OBJ_FLAG_HIDDEN);
                lv_obj_add_flag(s_lblMilk, LV_OBJ_FLAG_HIDDEN);
            }
        }
        if (s_lblMute) {
            lv_label_set_text(s_lblMute, s_sfxEnabled ? LV_SYMBOL_VOLUME_MAX : LV_SYMBOL_MUTE);
        }
    }
}

static inline bool hitPad(const TouchPadRect& r, int tx, int ty) {
    const int pad = 14;
    return tx >= r.x - pad && tx <= r.x + r.w + pad && ty >= r.y - pad && ty <= r.y + r.h + pad;
}

static void dryOffLola(const char* msg, int bonus) {
    s_wetness = 0.0f;
    s_inWet = false;
    s_score += bonus;
    LolaAudio::play(LolaAudio::SfxId::DryOff, s_sfxEnabled);
    spawnParticles(s_px, s_py - 38, c565(250, 204, 21), 16, 130.0f);
    if (msg) showBubble(msg, 2100);
}

static void helpByFriend(FriendKind fk, uint32_t nowMs) {
    const bool needDry = s_isRaining || s_wetness > 10.0f || s_inWet;
    if (fk == FriendKind::Fox) {
        s_foxShieldUntilMs = nowMs + 8000;
        if (s_hearts < 3) s_hearts++;
        if (needDry) {
            dryOffLola("Fuchs-Herrchen rubbelt dich trocken & gibt Mut-Schutz!", 45);
        } else {
            s_milkUntilMs = nowMs + 6000;
            s_score += 45;
            LolaAudio::play(LolaAudio::SfxId::Purr, s_sfxEnabled);
            spawnParticles(s_px, s_py - 40, c565(251, 146, 60), 16, 140.0f);
            showBubble("Fuchs-Herrchen gibt Leckerli & Spielangel-Boost! (+45)", 2200);
        }
    } else if (fk == FriendKind::Duckling) {
        LolaAudio::play(LolaAudio::SfxId::DuckQuack, s_sfxEnabled);
        for (int j = 0; j < s_orangeCatCount; j++) s_orangeCats[j].stunUntilMs = nowMs + 4800;
        for (int j = 0; j < s_babyCount; j++)      s_babies[j].stunUntilMs     = nowMs + 4800;
        for (int j = 0; j < s_magpieCount; j++)    s_magpies[j].stunUntilMs    = nowMs + 4800;
        for (int j = 0; j < s_vacBotCount; j++)    s_vacBots[j].stunUntilMs    = nowMs + 4800;
        s_highJumpUntilMs = max(s_highJumpUntilMs, nowMs + 8000);
        const bool mazeTheme = (s_theme == LevelTheme::Garage || s_theme == LevelTheme::Laundry);
        if (needDry) {
            dryOffLola(mazeTheme
                ? "Piep! Küken trocknet dich & zeigt AUSGANG-Pfeile!"
                : "Piep! Küken trocknet dich & lenkt alle Gegner ab!", 40);
        } else {
            s_score += 40;
            spawnParticles(s_px, s_py - 40, c565(250, 204, 21), 16, 140.0f);
            showBubble(mazeTheme
                ? "Küken-Herrchen: Piep! Folge AUSGANG> & Feder-Sprung! (+40)"
                : "Küken-Herrchen lenkt alle Gegner ab & Feder-Sprung! (+40)", 2200);
        }
    } else {
        // Mr. Snuggles: langer Räuberleiter-Supersprung + Mut-Schutz
        s_highJumpUntilMs  = max(s_highJumpUntilMs, nowMs + 12000);
        s_foxShieldUntilMs = max(s_foxShieldUntilMs, nowMs + 8000);
        if (s_hearts < 3) s_hearts++;
        if (needDry) s_wetness = 0.0f;
        s_score += 60;
        LolaAudio::play(LolaAudio::SfxId::Snuggles, s_sfxEnabled);
        spawnParticles(s_px, s_py - 46, c565(52, 211, 153), 20, 160.0f);
        showBubble("Mr. Snuggles macht Räuberleiter! Super-Sprung & Schutz (+60)!", 2400);
    }
}

static void triggerMeowAction() {
    const uint32_t nowMs = millis();
    s_meowAnimUntilMs = nowMs + 320;
    LolaAudio::play(LolaAudio::SfxId::Meow, s_sfxEnabled);

    bool handled = false;

    // 1) Orangene Katze anfauchen
    for (int i = 0; i < s_orangeCatCount; i++) {
        OrangeCat& oc = s_orangeCats[i];
        if (nowMs < oc.stunUntilMs) continue;
        if (fabsf(oc.x - s_px) < 165.0f && fabsf(oc.y - s_py) < 95.0f) {
            oc.stunUntilMs = nowMs + 2800;
            s_score += 30;
            LolaAudio::play(LolaAudio::SfxId::Hiss, s_sfxEnabled);
            spawnParticles(oc.x, oc.y - 36, c565(251, 146, 60), 14, 150.0f);
            showBubble("FAUCH! Orangene Katze vertrieben! (+30)", 1900);
            handled = true;
        }
    }

    // 1b) Freche Elster anfauchen
    for (int i = 0; i < s_magpieCount; i++) {
        Magpie& mp = s_magpies[i];
        if (nowMs < mp.stunUntilMs) continue;
        if (hypotf(mp.x - s_px, mp.y - (s_py - 30)) < 210.0f) {
            mp.stunUntilMs = nowMs + 4500;
            s_score += 45;
            LolaAudio::play(LolaAudio::SfxId::Hiss, s_sfxEnabled);
            spawnParticles(mp.x, mp.y, c565(226, 232, 240), 14, 160.0f);
            showBubble("FAUCH! Freche Elster verscheucht! (+45)", 1900);
            handled = true;
        }
    }

    // 1c) Regenwurm mit MIAU-Sprung schnappen
    for (int i = 0; i < s_wormCount; i++) {
        Earthworm& wm = s_worms[i];
        if (wm.caught || wm.hiding) continue;
        if (hypotf(wm.x - s_px, wm.y - s_py) < 115.0f) {
            wm.caught = true;
            s_wormsCaught++;
            s_score += 120;
            LolaAudio::play(LolaAudio::SfxId::WormCatch, s_sfxEnabled);
            spawnParticles(wm.x, wm.y - 16, c565(244, 114, 182), 18, 150.0f);
            char msg[80];
            snprintf(msg, sizeof(msg), "Miau-Satz! Regenwurm geschnappt! (%d/%d, +120)", s_wormsCaught, s_wormTotal);
            showBubble(msg, 2100);
            handled = true;
        }
    }

    // 2) Freunde gruessen (Fuchs, Entenkueken, Mr. Snuggles)
    for (int i = 0; i < s_friendCount; i++) {
        FriendNpc& fn = s_friends[i];
        if (hypotf((float)fn.x - s_px, (float)fn.y - s_py) > 135.0f) continue;
        fn.cooldownMs = nowMs + 3000;
        helpByFriend(fn.kind, nowMs);
        handled = true;
    }

    // 3) Baby Guck-Guck von erhoehter Plattform
    for (int i = 0; i < s_babyCount; i++) {
        BabyEnemy& bb = s_babies[i];
        if (!bb.active) continue;
        if (s_py < bb.y - 45.0f && fabsf(bb.x - s_px) < 280.0f) {
            bb.stunUntilMs = nowMs + 3200;
            s_score += 40;
            LolaAudio::play(LolaAudio::SfxId::Purr, s_sfxEnabled);
            spawnParticles(bb.x, bb.y - 54, c565(250, 204, 21), 16, 130.0f);
            showBubble("Guck-Guck! Baby kichert begeistert! (+40)", 2000);
            handled = true;
        }
    }

    // 4) Items (Trockenfutter -> Lachs, CatMat, Streicheln, Handtuch)
    for (int i = 0; i < s_itemCount; i++) {
        Item& it = s_items[i];
        if (hypotf((float)it.x - s_px, (float)it.y - s_py) > 115.0f) continue;

        if (it.kind == ItemKind::Kibble && !it.upgraded) {
            it.upgraded = true;
            it.collected = false;
            showBubble("Miau! Herrchen bringt frischen Lachs!", 2200);
            spawnParticles(it.x, it.y - 36, c565(251, 146, 60), 14, 150.0f);
            LolaAudio::play(LolaAudio::SfxId::Salmon, s_sfxEnabled);
            handled = true;
        } else if (it.kind == ItemKind::CatMat) {
            s_chkX = (float)it.x;
            s_chkY = (float)it.y;
            it.collected = true;
            s_napUntilMs = nowMs + 950;
            if (s_hearts < 3) s_hearts++;
            dryOffLola("CatMat-Nickerchen! Schnurr & trocken (+25)", 25);
            LolaAudio::play(LolaAudio::SfxId::Purr, s_sfxEnabled);
            handled = true;
        } else if (it.kind == ItemKind::PetSpot && !it.collected) {
            it.collected = true;
            s_score += 50;
            if (s_hearts < 3) s_hearts++;
            showBubble("Mmmh... Kraulen! (+50)", 1700);
            spawnParticles(it.x, it.y - 60, c565(244, 63, 94), 16, 130.0f);
            LolaAudio::play(LolaAudio::SfxId::Purr, s_sfxEnabled);
            handled = true;
        } else if (it.kind == ItemKind::Towel) {
            dryOffLola("Flauschiges Handtuch! Wieder kuschelig trocken!", 20);
            handled = true;
        }
    }

    if (!handled) {
        bool babyNear = false;
        for (int i = 0; i < s_babyCount; i++) {
            if (s_babies[i].active && fabsf(s_babies[i].x - s_px) < 340.0f) { babyNear = true; break; }
        }
        showBubble(babyNear ? "Miau! (Baby kichert: Ei-Ei!)" : "Miau!", babyNear ? 1400 : 1000);
    }
}

static void hurtLola(const char* msg) {
    const uint32_t nowMs = millis();
    if (nowMs < s_invulnUntilMs) return;
    s_hearts--;
    s_invulnUntilMs = nowMs + 1600;
    s_snootyUntilMs = nowMs + 700;
    LolaAudio::play(LolaAudio::SfxId::Hurt, s_sfxEnabled);
    showBubble(msg, 2200);
    if (s_hearts <= 0) {
        saveHighScore();
        s_mode = GameMode::GameOver;
        LolaAudio::stopAll();
        openResultModal(false, false);
    }
}

static void stepPhysics(float dt) {
    const uint32_t nowMs = millis();

    bool inLeft  = ((int32_t)(s_kbLeftUntil  - nowMs) > 0);
    bool inRight = ((int32_t)(s_kbRightUntil - nowMs) > 0);
    bool inUp    = ((int32_t)(s_kbUpUntil    - nowMs) > 0);
    bool inDown  = ((int32_t)(s_kbDownUntil  - nowMs) > 0);
    s_touchLeft  = false;
    s_touchRight = false;
    s_touchJump  = false;
    s_touchMeow  = false;

    const int tc = M5.Touch.getCount();
    for (int i = 0; i < tc; i++) {
        const auto d = M5.Touch.getDetail(i);
        if (!d.isPressed()) continue;
        if (hitPad(kPadLeft,  d.x, d.y)) { inLeft = true;  s_touchLeft = true; }
        if (hitPad(kPadRight, d.x, d.y)) { inRight = true; s_touchRight = true; }
        if (hitPad(kPadJump,  d.x, d.y)) { inUp = true;    s_touchJump = true; }
        if (hitPad(kPadMeow,  d.x, d.y)) { s_touchMeow = true; }
    }

    const bool jumpPressed = (s_touchJump && !s_prevTouchJump) || s_kbJumpEdge;
    const bool meowPressed = (s_touchMeow && !s_prevTouchMeow) || s_kbMeowEdge;
    s_prevTouchJump = s_touchJump;
    s_prevTouchMeow = s_touchMeow;
    s_kbJumpEdge = false;
    s_kbMeowEdge = false;

    if (jumpPressed) s_jumpBufUntilMs = nowMs + 130;

    if (nowMs < s_napUntilMs) {
        s_vx = 0.0f;
        return;
    }
    if (meowPressed) triggerMeowAction();

    const bool milkActive     = (nowMs < s_milkUntilMs) || (nowMs < s_foxShieldUntilMs);
    const bool highJumpActive = (nowMs < s_highJumpUntilMs);

    float maxSpd = milkActive ? 390.0f : 300.0f;
    if ((s_inWet || s_wetness >= 99.0f) && !milkActive) maxSpd *= 0.56f;

    float targetVx = 0.0f;
    if (inLeft && !inRight)  { targetVx = -maxSpd; s_facingRight = false; }
    if (inRight && !inLeft)  { targetVx =  maxSpd; s_facingRight = true; }
    s_vx += (targetVx - s_vx) * fminf(1.0f, dt * 14.0f);

    // 1) Seil-Pendel aktiv?
    if (s_onRope >= 0 && s_onRope < s_ropeCount) {
        SwingRope& rp = s_ropes[s_onRope];
        float pump = 0.0f;
        if (inRight && !inLeft) pump += 5.0f;
        if (inLeft && !inRight) pump -= 5.0f;
        const float acc = -(900.0f / (float)rp.len) * sinf(rp.angle) + pump;
        rp.angVel = (rp.angVel + acc * dt) * powf(0.55f, dt);
        rp.angle += rp.angVel * dt;
        if (rp.angle > 1.18f)  { rp.angle =  1.18f; rp.angVel *= -0.25f; }
        if (rp.angle < -1.18f) { rp.angle = -1.18f; rp.angVel *= -0.25f; }

        s_px = rp.anchorX + sinf(rp.angle) * (float)rp.len;
        s_py = rp.anchorY + cosf(rp.angle) * (float)rp.len + 28.0f;
        if (fabsf(rp.angVel) > 0.2f) s_facingRight = (rp.angVel > 0.0f);

        if (nowMs < s_jumpBufUntilMs) {
            rp.cooldownMs = nowMs + 420;
            const float tang = rp.angVel * (float)rp.len;
            s_vx = cosf(rp.angle) * tang * 1.15f + (inRight ? 150.0f : (inLeft ? -150.0f : 0.0f));
            s_vy = highJumpActive ? -680.0f : -595.0f;
            s_onRope = -1;
            s_onGround = false;
            s_jumpBufUntilMs = 0;
            LolaAudio::play(LolaAudio::SfxId::Jump, s_sfxEnabled);
            spawnParticles(s_px, s_py - 24, c565(250, 204, 21), 10, 120.0f);
        }
    } else {
        // 2) Leiter oder Kletterbaum pruefen
        bool nearClimb = false;
        int  clX = 0, clTop = 0, clBot = 0;
        for (int i = 0; i < s_ladderCount; i++) {
            const Ladder& ld = s_ladders[i];
            if (fabsf(s_px - (ld.x + ld.w * 0.5f)) < 38.0f &&
                s_py >= ld.yTop - 6 && s_py <= ld.yBottom + 12) {
                nearClimb = true;
                clX = ld.x + ld.w / 2; clTop = ld.yTop; clBot = ld.yBottom;
                break;
            }
        }
        if (!nearClimb) {
            for (int i = 0; i < s_treeCount; i++) {
                const ClimbTree& tr = s_trees[i];
                if (fabsf(s_px - tr.x) < (tr.trunkW * 0.5f + 24.0f) &&
                    s_py >= tr.yTop - 6 && s_py <= tr.yBottom + 12) {
                    nearClimb = true;
                    clX = tr.x; clTop = tr.yTop; clBot = tr.yBottom;
                    break;
                }
            }
        }
        if (nearClimb && (inUp || inDown)) {
            if (!s_onLadder && inUp && s_py > clTop + 8) {
                s_onLadder = true;
                s_vy = 0.0f;
            }
        }
        if (!nearClimb) s_onLadder = false;

        if (s_onLadder) {
            s_px += (clX - s_px) * fminf(1.0f, dt * 10.0f);
            s_vy = 0.0f;
            if (inUp)   s_py -= 230.0f * dt;
            if (inDown) s_py += 230.0f * dt;
            if (s_py <= clTop) { s_py = (float)clTop; s_onLadder = false; s_onGround = true; s_lastGroundMs = nowMs; }
            else if (s_py >= clBot) { s_py = (float)clBot; s_onLadder = false; s_onGround = true; s_lastGroundMs = nowMs; }
            s_px += s_vx * 0.45f * dt;
        } else {
            const bool canCoyote = s_onGround || (nowMs - s_lastGroundMs <= 110);
            if ((nowMs < s_jumpBufUntilMs) && canCoyote) {
                float jv = highJumpActive ? -735.0f : (milkActive ? -695.0f : -610.0f);
                if (s_wetness >= 99.0f && !milkActive && !highJumpActive) jv *= 0.86f;
                s_vy = jv;
                s_onGround = false;
                s_lastGroundMs = 0;
                s_jumpBufUntilMs = 0;
                LolaAudio::play(LolaAudio::SfxId::Jump, s_sfxEnabled);
                spawnParticles(s_px, s_py - 6, c565(255, 255, 255), 6, 80.0f);
            }

            const float prevY = s_py;
            s_vy += 1380.0f * dt;
            if (s_vy > 780.0f) s_vy = 780.0f;
            s_px += s_vx * dt;
            s_py += s_vy * dt;

            if (s_px < 42.0f) s_px = 42.0f;
            if (s_px > s_worldW - 42.0f) s_px = (float)(s_worldW - 42);

            s_onGround = false;
            if (s_vy >= 0.0f) {
                for (int i = 0; i < s_platCount; i++) {
                    const Platform& pl = s_plats[i];
                    if (s_px >= pl.x - 18 && s_px <= pl.x + pl.w + 18) {
                        if (prevY <= pl.y + 10 && s_py >= pl.y) {
                            s_py = (float)pl.y;
                            s_vy = 0.0f;
                            s_onGround = true;
                            s_lastGroundMs = nowMs;
                            break;
                        }
                    }
                }
            }

            // Seil greifen im Flug!
            if (!s_onGround && s_ropeCount > 0) {
                const float lx = s_px;
                const float ly = s_py - 32.0f;
                for (int i = 0; i < s_ropeCount; i++) {
                    SwingRope& rp = s_ropes[i];
                    if (nowMs < rp.cooldownMs) continue;
                    const float dispAng = rp.angle + sinf(nowMs * 0.0022f + i * 1.7f) * 0.05f;
                    const float rx = (float)rp.anchorX;
                    const float ry = (float)rp.anchorY;
                    const float vx = sinf(dispAng) * (float)rp.len;
                    const float vy = cosf(dispAng) * (float)rp.len;
                    const float len2 = vx * vx + vy * vy;
                    const float t = std::clamp(((lx - rx) * vx + (ly - ry) * vy) / fmaxf(1.0f, len2), 0.35f, 1.05f);
                    const float cx = rx + vx * t;
                    const float cy = ry + vy * t;
                    if (hypotf(lx - cx, ly - cy) < 52.0f) {
                        s_onRope = (int8_t)i;
                        rp.angle = std::clamp(atan2f(lx - rx, fmaxf(20.0f, ly - ry)), -1.0f, 1.0f);
                        rp.angVel = std::clamp(s_vx / fmaxf(80.0f, (float)rp.len), -3.2f, 3.2f);
                        LolaAudio::play(LolaAudio::SfxId::RopeGrab, s_sfxEnabled);
                        break;
                    }
                }
            }
        }
    }

    if (s_onGround && !s_onLadder && s_onRope < 0) {
        s_walkDist += fabsf(s_vx) * dt;
        if (s_walkDist >= 22.0f) {
            s_walkDist = 0.0f;
            s_walkIdx = (s_walkIdx + 1) % BOOT_LOLA_WALK_COUNT;
        }
    }

    // Regen & Dachschutz
    if (s_isRaining) {
        bool sheltered = false;
        for (int i = 0; i < s_platCount; i++) {
            const Platform& pl = s_plats[i];
            if (pl.y < (int)s_py - 28 && s_px >= pl.x - 14 && s_px <= pl.x + pl.w + 14) {
                sheltered = true;
                break;
            }
        }
        if (!sheltered && nowMs >= s_foxShieldUntilMs) {
            const float prevWet = s_wetness;
            s_wetness = fminf(100.0f, s_wetness + 14.0f * dt);
            if (prevWet < 99.0f && s_wetness >= 99.0f) {
                showBubble("Klatschnass vom Regen! Such ein Handtuch oder den Fuchs!", 2400);
                s_wetHurtNextMs = nowMs + 4000;
            } else if (s_wetness >= 99.0f && nowMs >= s_wetHurtNextMs) {
                s_wetHurtNextMs = nowMs + 5000;
                hurtLola("Zitter... Zu lange im Regen! Schnell abtrocknen!");
                if (s_mode != GameMode::Playing) return;
            }
        }
    }

    // Takt-Sprinkler / Tropfende Rohre
    for (int i = 0; i < s_jetCount; i++) {
        HazardJet& j = s_jets[i];
        const uint32_t ph = (nowMs + j.phaseMs) % j.periodMs;
        if (ph >= j.onMs || nowMs < j.hitCdMs || nowMs < s_foxShieldUntilMs) continue;
        const int yTop = j.fromCeiling ? j.y : (j.y - j.h);
        const int yBot = j.fromCeiling ? (j.y + j.h) : j.y;
        if (fabsf(s_px - j.x) < 26.0f && s_py >= yTop && (s_py - 50) <= yBot) {
            j.hitCdMs = nowMs + 1200;
            s_wetness = fminf(100.0f, s_wetness + 55.0f);
            s_vy = -340.0f;
            s_vx = (s_px >= j.x) ? 200.0f : -200.0f;
            s_onGround = false;
            s_onRope = -1;
            LolaAudio::play(LolaAudio::SfxId::Splash, s_sfxEnabled);
            spawnParticles(j.x, s_py - 26, c565(56, 189, 248), 14, 150.0f);
            if (s_wetness >= 99.0f) {
                hurtLola("Platsch! Voll vom Wasserstrahl erwischt!");
                if (s_mode != GameMode::Playing) return;
            } else {
                showBubble("Platsch! Tropfendes Rohr / Sprinkler!", 1800);
            }
        }
    }

    // Nasses Gras & tiefer Graben
    const bool wasWet = s_inWet;
    s_inWet = false;
    for (int i = 0; i < s_wetCount; i++) {
        const WetPatch& w = s_wets[i];
        if (s_px >= w.x + 8 && s_px <= w.x + w.w - 8 && fabsf(s_py - w.y) < 18.0f) {
            if (w.deep) {
                hurtLola("Platsch! Zu tief fürs Kätzchen!");
                s_px = s_chkX; s_py = s_chkY; s_vx = s_vy = 0.0f; s_onRope = -1;
                return;
            }
            s_inWet = true;
            if (!wasWet) {
                s_snootyUntilMs = nowMs + 600;
                LolaAudio::play(LolaAudio::SfxId::Splash, s_sfxEnabled);
                showBubble("Bäh! Nasses Gras an kurzen Beinen!", 1500);
                spawnParticles(s_px, s_py - 8, c565(56, 189, 248), 10, 120.0f);
            }
        }
    }

    // Gefaehrliche Grasbueschel
    for (int i = 0; i < s_tuftCount; i++) {
        GrassTuft& gt = s_tufts[i];
        if (nowMs < gt.hitCooldownMs) continue;
        if (fabsf(s_px - gt.x) < 34.0f && fabsf(s_py - gt.y) < 42.0f) {
            gt.hitCooldownMs = nowMs + 900;
            s_wetness = fminf(100.0f, s_wetness + 45.0f);
            s_vy = -380.0f;
            s_vx = (s_px >= gt.x) ? 210.0f : -210.0f;
            s_onGround = false; s_onRope = -1;
            LolaAudio::play(LolaAudio::SfxId::Splash, s_sfxEnabled);
            spawnParticles(gt.x, gt.y - 24, c565(74, 222, 128), 14, 150.0f);
            hurtLola("Autsch! Stacheliges Grasbüschel! Drüberhüpfen!");
            if (s_mode != GameMode::Playing) return;
        }
    }

    if (s_py > GROUND_Y + 180) {
        hurtLola("Upsi! Zurück zum CatMat-Checkpoint!");
        s_px = s_chkX; s_py = s_chkY; s_vx = s_vy = 0.0f; s_onRope = -1;
        return;
    }

    // Items & Handtuch
    for (int i = 0; i < s_itemCount; i++) {
        Item& it = s_items[i];
        const float dist = hypotf((float)it.x - s_px, (float)(it.y - 26) - (s_py - 32));
        if (dist > 64.0f) continue;

        if (it.kind == ItemKind::Salmon && !it.collected) {
            it.collected = true; s_score += 100;
            LolaAudio::play(LolaAudio::SfxId::Salmon, s_sfxEnabled);
            showBubble("Mmmh, Lachs! (+100)", 1300);
            spawnParticles(it.x, it.y - 30, c565(251, 146, 60), 14, 140.0f);
        } else if (it.kind == ItemKind::Kibble && !it.collected) {
            if (it.upgraded) {
                it.collected = true; s_score += 100;
                LolaAudio::play(LolaAudio::SfxId::Salmon, s_sfxEnabled);
                showBubble("Lachs schmeckt viiiel besser! (+100)", 1600);
                spawnParticles(it.x, it.y - 30, c565(251, 146, 60), 14, 140.0f);
            } else if (nowMs > s_snootyUntilMs + 600) {
                s_snootyUntilMs = nowMs + 850;
                LolaAudio::play(LolaAudio::SfxId::KibbleSnooty, s_sfxEnabled);
                showBubble("Trockenfutter?! Pff! (Drück MIAU!)", 1800);
            }
        } else if (it.kind == ItemKind::Milk && !it.collected) {
            it.collected = true; s_score += 60; s_milkUntilMs = nowMs + 6000;
            LolaAudio::play(LolaAudio::SfxId::Milk, s_sfxEnabled);
            showBubble("Milch-Turbo! (+60)", 1500);
            spawnParticles(it.x, it.y - 30, c565(255, 255, 255), 16, 150.0f);
        } else if (it.kind == ItemKind::CatMat && !it.collected) {
            it.collected = true; s_chkX = (float)it.x; s_chkY = (float)it.y;
            s_hearts = 3; s_score += 40; s_wetness = 0.0f;
            LolaAudio::play(LolaAudio::SfxId::Purr, s_sfxEnabled);
            showBubble("CatMat Checkpoint, Energie voll & trocken!", 1700);
            spawnParticles(it.x, it.y - 30, c565(56, 189, 248), 16, 140.0f);
        } else if (it.kind == ItemKind::PetSpot && !it.collected) {
            it.collected = true; s_score += 50;
            if (s_hearts < 3) s_hearts++;
            LolaAudio::play(LolaAudio::SfxId::Purr, s_sfxEnabled);
            showBubble("Gestreichelt! Schnurr... +50", 1500);
            spawnParticles(it.x, it.y - 60, c565(244, 63, 94), 14, 120.0f);
        } else if (it.kind == ItemKind::Towel) {
            if (s_wetness > 5.0f || nowMs > it.animMs) {
                it.animMs = nowMs + 2500;
                dryOffLola("Rubbel-rubbel am Handtuch! Wieder flauschig trocken!", 25);
            }
        } else if (it.kind == ItemKind::CatFlap) {
            s_score += 150 + s_hearts * 50 + s_wormsCaught * 50;
            saveHighScore();
            LolaAudio::stopAll();
            LolaAudio::play(LolaAudio::SfxId::LevelClear, s_sfxEnabled);
            s_mode = GameMode::LevelClear;
            openResultModal(false, true);
            return;
        } else if (it.kind == ItemKind::BasketGoal) {
            s_score += 250 + s_hearts * 80 + s_wormsCaught * 50;
            saveHighScore();
            LolaAudio::stopAll();
            LolaAudio::play(LolaAudio::SfxId::Victory, s_sfxEnabled);
            spawnParticles(it.x, it.y - 50, c565(250, 204, 21), 28, 200.0f);
            s_mode = GameMode::Victory;
            openResultModal(true, false);
            return;
        }
    }

    // Freunde Kontakt (Fuchs, Entenkueken & Mr. Snuggles)
    for (int i = 0; i < s_friendCount; i++) {
        FriendNpc& fn = s_friends[i];
        if (nowMs < fn.cooldownMs) continue;
        if (hypotf((float)fn.x - s_px, (float)fn.y - s_py) < 72.0f) {
            fn.cooldownMs = nowMs + 3200;
            helpByFriend(fn.kind, nowMs);
        }
    }

    // Regenwuermer (Jagd auf Beute!)
    for (int i = 0; i < s_wormCount; i++) {
        Earthworm& wm = s_worms[i];
        if (wm.caught) continue;
        if (wm.hiding) {
            wm.hideTimer -= dt;
            if (wm.hideTimer <= 0.0f) {
                wm.hiding = false;
                wm.hideTimer = 0.0f;
            }
            continue;
        }
        wm.x += wm.vx * dt;
        if (wm.x < wm.minX) { wm.x = (float)wm.minX; wm.vx = fabsf(wm.vx); }
        if (wm.x > wm.maxX) { wm.x = (float)wm.maxX; wm.vx = -fabsf(wm.vx); }
        wm.facingRight = (wm.vx >= 0.0f);

        const float dx = fabsf(s_px - wm.x);
        const float dy = fabsf(s_py - wm.y);
        if (dx < 58.0f && dy < 48.0f) {
            wm.caught = true;
            s_wormsCaught++;
            s_score += 120;
            LolaAudio::play(LolaAudio::SfxId::WormCatch, s_sfxEnabled);
            spawnParticles(wm.x, wm.y - 16, c565(244, 114, 182), 18, 150.0f);
            char msg[80];
            snprintf(msg, sizeof(msg), "Erwischt! Regenwurm gefangen! (%d/%d, +120)", s_wormsCaught, s_wormTotal);
            showBubble(msg, 2000);
        } else if (dx < 190.0f && dy < 110.0f) {
            wm.hideTimer += dt;
            if (wm.hideTimer >= 2.5f) {
                wm.hiding = true;
                wm.hideTimer = 2.8f;
                spawnParticles(wm.x, wm.y - 6, c565(120, 78, 44), 8, 90.0f);
            }
        } else {
            wm.hideTimer = fmaxf(0.0f, wm.hideTimer - dt * 1.5f);
        }
    }

    // Stomp-Kaefer
    for (int i = 0; i < s_beetleCount; i++) {
        Beetle& bt = s_beetles[i];
        if (nowMs < bt.respawnMs) continue;
        bt.x += bt.vx * dt;
        if (bt.x < bt.minX) { bt.x = (float)bt.minX; bt.vx = fabsf(bt.vx); }
        if (bt.x > bt.maxX) { bt.x = (float)bt.maxX; bt.vx = -fabsf(bt.vx); }
        bt.facingRight = (bt.vx >= 0.0f);

        if (fabsf(bt.x - s_px) < 48.0f && fabsf((bt.y - 20.0f) - (s_py - 22.0f)) < 42.0f) {
            if (s_vy > 20.0f && s_py <= bt.y - 8.0f) {
                bt.respawnMs = nowMs + 4500;
                s_vy = (inUp || s_touchJump) ? -750.0f : -660.0f;
                s_onGround = false; s_lastGroundMs = 0; s_onRope = -1;
                const int pts = bt.bonusGiven ? 20 : 75;
                bt.bonusGiven = true;
                s_score += pts;
                LolaAudio::play(LolaAudio::SfxId::Stomp, s_sfxEnabled);
                spawnParticles(bt.x, bt.y - 18, c565(129, 140, 248), 16, 155.0f);
                showBubble("Boing! Käfer-Panzer als Trampolin! (+75)", 1700);
            } else if (nowMs < s_foxShieldUntilMs || nowMs < s_milkUntilMs) {
                bt.respawnMs = nowMs + 4000;
                s_score += 40;
                LolaAudio::play(LolaAudio::SfxId::Stomp, s_sfxEnabled);
            } else {
                s_vy = -370.0f;
                s_vx = (s_px >= bt.x) ? 230.0f : -230.0f;
                s_onGround = false; s_onRope = -1;
                hurtLola("Autsch! Käfer zwickt! Hüpf von oben auf ihn drauf!");
                if (s_mode != GameMode::Playing) return;
            }
        }
    }

    // Stacheligel (NICHT draufhuepfen!)
    for (int i = 0; i < s_hedgehogCount; i++) {
        Hedgehog& hg = s_hedgehogs[i];
        hg.x += hg.vx * dt;
        if (hg.x < hg.minX) { hg.x = (float)hg.minX; hg.vx = fabsf(hg.vx); }
        if (hg.x > hg.maxX) { hg.x = (float)hg.maxX; hg.vx = -fabsf(hg.vx); }
        hg.facingRight = (hg.vx >= 0.0f);

        if (fabsf(hg.x - s_px) < 48.0f && fabsf(hg.y - s_py) < 44.0f) {
            if (nowMs >= s_foxShieldUntilMs && nowMs >= s_milkUntilMs) {
                s_vy = -420.0f;
                s_vx = (s_px >= hg.x) ? 245.0f : -245.0f;
                s_onGround = false; s_onRope = -1;
                hurtLola("Autsch! Igel-Stacheln! Drüberhüpfen, nicht drauf!");
                if (s_mode != GameMode::Playing) return;
            }
        }
    }

    // Staubsauger-Roboter
    for (int i = 0; i < s_vacBotCount; i++) {
        VacBot& vb = s_vacBots[i];
        if (nowMs < vb.stunUntilMs) continue;
        vb.x += vb.vx * dt;
        if (vb.x < vb.minX) { vb.x = (float)vb.minX; vb.vx = fabsf(vb.vx); }
        if (vb.x > vb.maxX) { vb.x = (float)vb.maxX; vb.vx = -fabsf(vb.vx); }
        vb.facingRight = (vb.vx >= 0.0f);

        if (fabsf(vb.x - s_px) < 54.0f && fabsf(vb.y - s_py) < 42.0f) {
            if (nowMs < s_foxShieldUntilMs || nowMs < s_milkUntilMs) {
                vb.stunUntilMs = nowMs + 3500;
                s_score += 35;
                LolaAudio::play(LolaAudio::SfxId::Stomp, s_sfxEnabled);
            } else {
                s_vy = -410.0f;
                s_vx = (s_px >= vb.x) ? 260.0f : -260.0f;
                s_onGround = false; s_onRope = -1;
                hurtLola("Brumm! Der Staubsauger-Roboter saugt dich fast ein!");
                if (s_mode != GameMode::Playing) return;
            }
        }
    }

    // Freche Elstern (Wellenflug)
    for (int i = 0; i < s_magpieCount; i++) {
        Magpie& mp = s_magpies[i];
        if (nowMs < mp.stunUntilMs) continue;
        mp.x += mp.vx * dt;
        if (mp.x < mp.minX) { mp.x = (float)mp.minX; mp.vx = fabsf(mp.vx); }
        if (mp.x > mp.maxX) { mp.x = (float)mp.maxX; mp.vx = -fabsf(mp.vx); }
        mp.facingRight = (mp.vx >= 0.0f);
        mp.phase += dt * 3.6f;
        mp.y = mp.baseY + sinf(mp.phase) * 42.0f;
        mp.animAcc += dt;
        if (mp.animAcc >= 0.16f) { mp.animAcc = 0.0f; mp.frame = (uint8_t)(1 - mp.frame); }

        if (fabsf(mp.x - s_px) < 48.0f && fabsf(mp.y - (s_py - 28.0f)) < 46.0f) {
            if (nowMs < s_foxShieldUntilMs || nowMs < s_milkUntilMs) {
                mp.stunUntilMs = nowMs + 4000;
                s_score += 45;
                LolaAudio::play(LolaAudio::SfxId::Hiss, s_sfxEnabled);
            } else {
                s_vy = -340.0f;
                s_vx = (s_px >= mp.x) ? 230.0f : -230.0f;
                s_onGround = false; s_onRope = -1;
                hurtLola("Krächz! Freche Elster! Verscheuch sie mit MIAU!");
                if (s_mode != GameMode::Playing) return;
            }
        }
    }

    // Tiefgarage-/Keller-Tueren
    for (int i = 0; i < s_doorCount; i++) {
        GarageDoor& gd = s_doors[i];
        if (!gd.wrong || nowMs < gd.triggerCdMs) continue;
        if (fabsf(s_px - gd.x) < 34.0f && fabsf(s_py - gd.y) < 75.0f) {
            gd.triggerCdMs = nowMs + 1800;
            s_px = (float)gd.backX;
            s_py = (float)gd.backY;
            s_vx = 0.0f; s_vy = 0.0f; s_onRope = -1; s_onLadder = false;
            LolaAudio::play(LolaAudio::SfxId::Splash, s_sfxEnabled);
            spawnParticles((float)gd.backX, s_py - 32, c565(250, 204, 21), 12, 130.0f);
            showBubble("Verirrt! Falscher Gang - Folge den grünen AUSGANG>-Schildern!", 2400);
        }
    }

    // Orangene Gegner-Katzen
    for (int i = 0; i < s_orangeCatCount; i++) {
        OrangeCat& oc = s_orangeCats[i];
        if (nowMs >= oc.stunUntilMs) {
            const float dx = s_px - oc.x;
            const bool sameFloor = fabsf(s_py - oc.y) < 55.0f;
            if (sameFloor && fabsf(dx) < 340.0f) {
                oc.vx = (dx >= 0.0f) ? 148.0f : -148.0f;
            } else if (fabsf(oc.vx) > 125.0f) {
                oc.vx = (oc.vx > 0) ? 110.0f : -110.0f;
            }
            oc.x += oc.vx * dt;
            if (oc.x < oc.minX) { oc.x = (float)oc.minX; oc.vx = fabsf(oc.vx); }
            if (oc.x > oc.maxX) { oc.x = (float)oc.maxX; oc.vx = -fabsf(oc.vx); }
            oc.facingRight = (oc.vx >= 0.0f);
            oc.animAcc += dt;
            if (oc.animAcc >= 0.22f) { oc.animAcc = 0.0f; oc.frame = (uint8_t)(1 - oc.frame); }

            if (fabsf(oc.x - s_px) < 56.0f && fabsf(oc.y - s_py) < 46.0f) {
                if (nowMs < s_foxShieldUntilMs || nowMs < s_milkUntilMs) {
                    oc.stunUntilMs = nowMs + 3500;
                    s_score += 40;
                    LolaAudio::play(LolaAudio::SfxId::Hiss, s_sfxEnabled);
                    showBubble("Mut-Schutz vertreibt die orangene Katze! (+40)", 1800);
                } else {
                    s_vy = -410.0f;
                    s_vx = (s_px >= oc.x) ? 250.0f : -250.0f;
                    s_onGround = false; s_onRope = -1;
                    LolaAudio::play(LolaAudio::SfxId::Hiss, s_sfxEnabled);
                    hurtLola("Freche orangene Katze! Drück MIAU zum Anfauchen!");
                    if (s_mode != GameMode::Playing) return;
                }
            }
        }
    }

    // Babys (bis MAX_BABIES im XXL-Level)
    for (int i = 0; i < s_babyCount; i++) {
        BabyEnemy& bb = s_babies[i];
        if (!bb.active) continue;
        if (nowMs >= bb.stunUntilMs) {
            const bool sameFloor = fabsf(s_py - bb.y) < 55.0f;
            const float dx = s_px - bb.x;
            if (sameFloor && fabsf(dx) < 520.0f) {
                bb.vx = (dx >= 0.0f) ? 152.0f : -152.0f;
            } else if (fabsf(bb.vx) > 120.0f) {
                bb.vx = (bb.vx > 0) ? 95.0f : -95.0f;
            }
            bb.x += bb.vx * dt;
            if (bb.x < bb.minX) { bb.x = (float)bb.minX; bb.vx = fabsf(bb.vx); }
            if (bb.x > bb.maxX) { bb.x = (float)bb.maxX; bb.vx = -fabsf(bb.vx); }
            bb.facingRight = (bb.vx >= 0.0f);
            bb.animAcc += dt;
            if (bb.animAcc >= 0.24f) { bb.animAcc = 0.0f; bb.frame = (uint8_t)(1 - bb.frame); }
        }

        if (!s_onGround && s_py < bb.y - 36.0f && s_py > bb.y - 140.0f &&
            fabsf(s_px - bb.x) < 34.0f && nowMs > bb.dodgeCdMs) {
            bb.dodgeCdMs = nowMs + 2500;
            s_score += 35;
            LolaAudio::play(LolaAudio::SfxId::Click, s_sfxEnabled);
            showBubble("Eleganter Sprung übers Baby! (+35)", 1500);
        }

        if (nowMs >= bb.stunUntilMs && fabsf(bb.x - s_px) < 64.0f && fabsf(bb.y - s_py) < 58.0f) {
            if (nowMs >= s_invulnUntilMs) {
                s_vy = -420.0f;
                s_vx = (s_px >= bb.x) ? 260.0f : -260.0f;
                s_onGround = false; s_onRope = -1;
                hurtLola("ZUUU fest gestreichelt! Flucht nach oben!");
                spawnParticles(bb.x, bb.y - 48, c565(244, 63, 94), 16, 160.0f);
                if (s_mode != GameMode::Playing) return;
            }
        }
    }

    for (int i = 0; i < MAX_PARTS; i++) {
        if (s_parts[i].life <= 0.0f) continue;
        s_parts[i].life -= dt;
        s_parts[i].vy   += 420.0f * dt;
        s_parts[i].x    += s_parts[i].vx * dt;
        s_parts[i].y    += s_parts[i].vy * dt;
    }

    const float targetCamX = s_px + (s_facingRight ? 110.0f : -110.0f) - PLAY_W * 0.5f;
    s_camX += (targetCamX - s_camX) * fminf(1.0f, dt * 7.5f);
    if (s_camX < 0.0f) s_camX = 0.0f;
    if (s_camX > (float)(s_worldW - PLAY_W)) s_camX = (float)(s_worldW - PLAY_W);

    const float targetCamY = std::clamp(s_py - PLAY_H * 0.62f, (float)s_worldTopY, 0.0f);
    s_camY += (targetCamY - s_camY) * fminf(1.0f, dt * 6.5f);
    if (s_camY < (float)s_worldTopY) s_camY = (float)s_worldTopY;
    if (s_camY > 0.0f) s_camY = 0.0f;
}

static void recordPerf(uint32_t renderUs, uint32_t syncUs, uint32_t ppaUs, uint32_t totalUs) {
    const uint32_t nowMs = millis();
    if (s_fpsWinStartMs == 0) { s_fpsWinStartMs = nowMs; s_lastPerfLogMs = nowMs; }
    s_fpsFrames++; s_perfFrames++;
    s_sumRenderUs += renderUs; s_sumSyncUs += syncUs; s_sumPpaUs += ppaUs; s_sumTotalUs += totalUs;

    const uint32_t win = nowMs - s_fpsWinStartMs;
    if (win >= 500) {
        s_curFps = (float)s_fpsFrames * 1000.0f / (float)win;
        s_fpsFrames = 0; s_fpsWinStartMs = nowMs;
        if (s_lblFps) lv_label_set_text_fmt(s_lblFps, "%d FPS", (int)lrintf(s_curFps));
    }
    if (nowMs - s_lastPerfLogMs >= 2000 && s_perfFrames > 0) {
        const float n = (float)s_perfFrames;
        Serial.printf("[LolaPerf] fps=%.1f render=%.1fms sync=%.1fms ppa=%.1fms total=%.1fms\n",
                      s_curFps, (float)s_sumRenderUs / (1000.0f * n),
                      (float)s_sumSyncUs / (1000.0f * n), (float)s_sumPpaUs / (1000.0f * n),
                      (float)s_sumTotalUs / (1000.0f * n));
        s_sumRenderUs = s_sumSyncUs = s_sumPpaUs = s_sumTotalUs = 0;
        s_perfFrames = 0; s_lastPerfLogMs = nowMs;
    }
}

static void gameTimerCb(lv_timer_t*) {
    if (!s_scr || !s_buf) return;
    const uint32_t nowMs = millis();
    float dt = (s_lastTickMs == 0) ? 0.016f : ((float)(nowMs - s_lastTickMs) / 1000.0f);
    s_lastTickMs = nowMs;
    if (dt > 0.06f) dt = 0.06f;
    if (dt < 0.004f) dt = 0.004f;

    refreshHud();

    if (s_mode == GameMode::Playing) {
        LolaAudio::update(true, s_sfxEnabled);
        if (s_waitClearFrames > 0) { s_waitClearFrames--; return; }
        setPlayReserved(true);

        const uint32_t t0 = micros();
        stepPhysics(dt);
        if (s_mode != GameMode::Playing) return;
        const uint32_t tPhys = micros();
        renderWorld(true);
        const uint32_t tRend = micros();
        uint32_t syncUs = 0, ppaUs = 0;
        blitPlayfield(&syncUs, &ppaUs);
        const uint32_t tEnd = micros();
        recordPerf(tRend - tPhys, syncUs, ppaUs, tEnd - t0);
    } else {
        setPlayReserved(false);
    }
}

static void closeModal() {
    if (s_modalCard && lv_obj_is_valid(s_modalCard)) {
        lv_obj_del_async(s_modalCard);
    }
    s_modalCard = nullptr;
}

static void launchLevelFromUi(uint8_t lv) {
    LolaAudio::play(LolaAudio::SfxId::Click, s_sfxEnabled);
    closeModal();
    loadLevel(lv, true);
    s_mode = GameMode::Playing;
    s_waitClearFrames = 2;
    s_fpsWinStartMs = 0;
    s_fpsFrames = 0;
    s_perfFrames = 0;
    s_lastTickMs = millis();
    LolaAudio::startBgm(s_sfxEnabled);
}

static void openMenuModal() {
    waitPpaIdle();
    setPlayReserved(false);
    LolaAudio::stopAll();
    closeModal();
    if (!s_scr) return;
    const UiColors& c = UiTheme::c();

    const bool hasDlc = (s_dlcCount > 0);
    const int cardW = hasDlc ? 860 : 720;
    const int cardH = hasDlc ? (s_dlcCount > 8 ? 590 : (s_dlcCount > 4 ? 540 : 490)) : 440;

    s_modalCard = lv_obj_create(s_scr);
    lv_obj_set_size(s_modalCard, cardW, cardH);
    lv_obj_center(s_modalCard);
    lv_obj_set_style_bg_color(s_modalCard, c.side, 0);
    lv_obj_set_style_bg_opa(s_modalCard, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(s_modalCard, c.accent, 0);
    lv_obj_set_style_border_width(s_modalCard, 3, 0);
    lv_obj_set_style_radius(s_modalCard, 26, 0);
    lv_obj_set_style_pad_all(s_modalCard, 22, 0);
    lv_obj_clear_flag(s_modalCard, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* img = lv_img_create(s_modalCard);
    lv_img_set_src(img, &boot_lola_sit_1);
    lv_obj_align(img, LV_ALIGN_TOP_LEFT, 4, 2);

    lv_obj_t* ttl = lv_label_create(s_modalCard);
    lv_label_set_text(ttl, "Lolas großer Tag · XXL Edition");
    lv_obj_set_style_text_font(ttl, &lv_font_montserrat_28, 0);
    lv_obj_set_style_text_color(ttl, c.text, 0);
    lv_obj_set_pos(ttl, 190, 8);

    lv_obj_t* sub = lv_label_create(s_modalCard);
    lv_label_set_text_fmt(sub,
        "Basislevel 1-3 + 5x XXL SD-DLCs (Regenwürmer, Bäume & Seile,\n"
        "Käfer, Igel, Saugroboter, Elstern & Kumpel Mr. Snuggles)!  Rekord: %d", s_highScore);
    lv_obj_set_width(sub, cardW - 245);
    lv_obj_set_style_text_font(sub, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(sub, c.muted, 0);
    lv_obj_set_pos(sub, 190, 48);

    static const char* LBL[3] = { "1 - Garten", "2 - Küche", "3 - Schrank-Korb" };
    const int btnW1 = hasDlc ? 260 : 210;
    const int gap1  = hasDlc ? 16  : 20;
    const int row1Y = hasDlc ? 156 : 254;
    for (int i = 0; i < 3; i++) {
        lv_obj_t* b = lv_btn_create(s_modalCard);
        lv_obj_set_size(b, btnW1, 52);
        lv_obj_set_pos(b, i * (btnW1 + gap1), row1Y);
        lv_obj_set_style_radius(b, 14, 0);
        lv_obj_set_style_bg_color(b, c.primary, 0);
        lv_obj_set_style_shadow_width(b, 0, 0);
        lv_obj_t* l = lv_label_create(b);
        lv_label_set_text(l, LBL[i]);
        lv_obj_set_style_text_font(l, &lv_font_montserrat_16, 0);
        lv_obj_set_style_text_color(l, c.onPrimary, 0);
        lv_obj_center(l);
        lv_obj_add_event_cb(b, [](lv_event_t* e) {
            launchLevelFromUi((uint8_t)(uintptr_t)lv_event_get_user_data(e));
        }, LV_EVENT_CLICKED, (void*)(uintptr_t)i);
    }

    if (hasDlc) {
        lv_obj_t* dlcHdr = lv_label_create(s_modalCard);
        lv_label_set_text_fmt(dlcHdr, LV_SYMBOL_SD_CARD " SD-Karte XXL-DLCs (%d Level):", s_dlcCount);
        lv_obj_set_style_text_font(dlcHdr, &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(dlcHdr, lv_color_hex(0x34D399), 0);
        lv_obj_set_pos(dlcHdr, 0, 224);

        const int bw = 192;
        const int bg = 14;
        for (int d = 0; d < s_dlcCount; d++) {
            const int col = d % 4;
            const int row = d / 4;
            lv_obj_t* bd = lv_btn_create(s_modalCard);
            lv_obj_set_size(bd, bw, 50);
            lv_obj_set_pos(bd, col * (bw + bg), 250 + row * 60);
            lv_obj_set_style_radius(bd, 14, 0);
            lv_obj_set_style_bg_color(bd, lv_color_hex(0x059669), 0);
            lv_obj_set_style_shadow_width(bd, 0, 0);
            lv_obj_t* ld = lv_label_create(bd);
            lv_label_set_text(ld, s_dlc[d].btnShort);
            lv_obj_set_width(ld, bw - 16);
            lv_label_set_long_mode(ld, LV_LABEL_LONG_DOT);
            lv_obj_set_style_text_align(ld, LV_TEXT_ALIGN_CENTER, 0);
            lv_obj_set_style_text_font(ld, &lv_font_montserrat_14, 0);
            lv_obj_set_style_text_color(ld, lv_color_white(), 0);
            lv_obj_center(ld);
            lv_obj_add_event_cb(bd, [](lv_event_t* e) {
                launchLevelFromUi((uint8_t)(uintptr_t)lv_event_get_user_data(e));
            }, LV_EVENT_CLICKED, (void*)(uintptr_t)(3 + d));
        }
    }

    lv_obj_t* bExit = lv_btn_create(s_modalCard);
    lv_obj_set_size(bExit, 240, 44);
    lv_obj_align(bExit, LV_ALIGN_BOTTOM_MID, 0, 0);
    lv_obj_set_style_radius(bExit, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(bExit, c.surface2, 0);
    lv_obj_set_style_shadow_width(bExit, 0, 0);
    lv_obj_t* le = lv_label_create(bExit);
    lv_label_set_text(le, "Zurück zum Launcher");
    lv_obj_set_style_text_font(le, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(le, c.text, 0);
    lv_obj_center(le);
    lv_obj_add_event_cb(bExit, [](lv_event_t*) {
        LolaAudio::play(LolaAudio::SfxId::Click, s_sfxEnabled);
        gui.switchScreen(SCREEN_GAME_LAUNCHER, LV_SCR_LOAD_ANIM_NONE);
    }, LV_EVENT_CLICKED, nullptr);
}

static void openResultModal(bool victory, bool levelClear) {
    waitPpaIdle();
    setPlayReserved(false);
    closeModal();
    if (!s_scr) return;
    const UiColors& c = UiTheme::c();

    const bool hasNext = levelClear && ((int)s_level + 1 < 3 + s_dlcCount);

    s_modalCard = lv_obj_create(s_scr);
    lv_obj_set_size(s_modalCard, 560, 320);
    lv_obj_center(s_modalCard);
    lv_obj_set_style_bg_color(s_modalCard, c.side, 0);
    lv_obj_set_style_bg_opa(s_modalCard, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(s_modalCard, victory ? c.ok : (hasNext ? c.primary : c.danger), 0);
    lv_obj_set_style_border_width(s_modalCard, 3, 0);
    lv_obj_set_style_radius(s_modalCard, 24, 0);
    lv_obj_set_style_pad_all(s_modalCard, 24, 0);
    lv_obj_clear_flag(s_modalCard, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* ttl = lv_label_create(s_modalCard);
    lv_label_set_text(ttl, victory ? "Zzz... Im Körbchen eingeschlafen!"
                                   : (hasNext ? "Level geschafft!" : "Lola hat genug getobt!"));
    lv_obj_set_style_text_font(ttl, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(ttl, victory ? c.ok : c.text, 0);
    lv_obj_align(ttl, LV_ALIGN_TOP_MID, 0, 10);

    lv_obj_t* info = lv_label_create(s_modalCard);
    lv_label_set_text_fmt(info,
        "Punkte: %d   |   Rekord: %d\nWürmer erjagt: %d / %d   |   Laune: %d / 3",
        s_score, s_highScore, s_wormsCaught, s_wormTotal, s_hearts);
    lv_obj_set_style_text_align(info, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(info, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(info, c.muted, 0);
    lv_obj_align(info, LV_ALIGN_CENTER, 0, -10);

    lv_obj_t* bPrimary = lv_btn_create(s_modalCard);
    lv_obj_set_size(bPrimary, 230, 54);
    lv_obj_align(bPrimary, LV_ALIGN_BOTTOM_RIGHT, 0, 0);
    lv_obj_set_style_radius(bPrimary, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(bPrimary, c.primary, 0);
    lv_obj_set_style_shadow_width(bPrimary, 0, 0);
    lv_obj_t* lp = lv_label_create(bPrimary);
    lv_label_set_text(lp, hasNext ? ("Nächstes Level " LV_SYMBOL_RIGHT) : "Nochmal spielen");
    lv_obj_set_style_text_font(lp, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(lp, c.onPrimary, 0);
    lv_obj_center(lp);
    lv_obj_add_event_cb(bPrimary, [](lv_event_t* e) {
        const bool next = (bool)(uintptr_t)lv_event_get_user_data(e);
        LolaAudio::play(LolaAudio::SfxId::Click, s_sfxEnabled);
        closeModal();
        if (next) loadLevel((uint8_t)(s_level + 1), false);
        else      loadLevel(s_level, true);
        s_mode = GameMode::Playing;
        s_waitClearFrames = 2;
        s_lastTickMs = millis();
        LolaAudio::startBgm(s_sfxEnabled);
    }, LV_EVENT_CLICKED, (void*)(uintptr_t)(hasNext ? 1 : 0));

    lv_obj_t* bMenu = lv_btn_create(s_modalCard);
    lv_obj_set_size(bMenu, 210, 54);
    lv_obj_align(bMenu, LV_ALIGN_BOTTOM_LEFT, 0, 0);
    lv_obj_set_style_radius(bMenu, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(bMenu, c.surface2, 0);
    lv_obj_set_style_shadow_width(bMenu, 0, 0);
    lv_obj_t* lm = lv_label_create(bMenu);
    lv_label_set_text(lm, "Menü / Beenden");
    lv_obj_set_style_text_font(lm, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(lm, c.text, 0);
    lv_obj_center(lm);
    lv_obj_add_event_cb(bMenu, [](lv_event_t*) {
        LolaAudio::play(LolaAudio::SfxId::Click, s_sfxEnabled);
        s_mode = GameMode::Menu;
        openMenuModal();
    }, LV_EVENT_CLICKED, nullptr);
}

static bool onHwGameKey(uint8_t, uint8_t hidKey, const char*) {
    if (!s_scr || s_mode != GameMode::Playing) return false;
    const uint32_t holdUntil = millis() + 260;
    switch (hidKey) {
        case 0x50: case 0x04: s_kbLeftUntil  = holdUntil; return true;
        case 0x4F: case 0x07: s_kbRightUntil = holdUntil; return true;
        case 0x52: case 0x1A: s_kbUpUntil    = holdUntil; s_kbJumpEdge = true; return true;
        case 0x51: case 0x16: s_kbDownUntil  = holdUntil; return true;
        case 0x2C:            s_kbJumpEdge   = true; return true;
        case 0x10: case 0x28: s_kbMeowEdge   = true; return true;
        case 0x29:
            s_mode = GameMode::Menu;
            openMenuModal();
            return true;
        default: return false;
    }
}

// Legt die groesseren Felder der Spielwelt beim ersten Spielstart an (PSRAM,
// siehe GameMem.h). Als feste Felder kosteten sie 13 KB internes SRAM, auch
// wenn nie gespielt wurde. false, wenn kein Speicher da ist.
static bool ensureWorldMem() {
    bool ok = true;
    ok = GameMem_Ensure(s_dlc, MAX_DLC) && ok;
    ok = GameMem_Ensure(s_plats, MAX_PLAT) && ok;
    ok = GameMem_Ensure(s_ropes, MAX_ROPES) && ok;
    ok = GameMem_Ensure(s_tufts, MAX_TUFTS) && ok;
    ok = GameMem_Ensure(s_items, MAX_ITEMS) && ok;
    ok = GameMem_Ensure(s_orangeCats, MAX_ORANGECAT) && ok;
    ok = GameMem_Ensure(s_worms, MAX_WORMS) && ok;
    ok = GameMem_Ensure(s_beetles, MAX_BEETLES) && ok;
    ok = GameMem_Ensure(s_magpies, MAX_MAGPIES) && ok;
    ok = GameMem_Ensure(s_doors, MAX_DOORS) && ok;
    ok = GameMem_Ensure(s_parts, MAX_PARTS) && ok;
    return ok;
}

// Ersatzbildschirm, falls die Spielwelt keinen Speicher bekommt: Hinweis,
// ein Tipper fuehrt zurueck zur Spieleauswahl. Ohne Zeitgeber - die Spiellogik
// laeuft dann gar nicht erst an.
static lv_obj_t* buildOutOfMemoryScreen() {
    s_scr = lv_obj_create(nullptr);
    lv_obj_set_size(s_scr, SCREEN_W, SCREEN_H);
    lv_obj_set_style_bg_color(s_scr, lv_color_hex(0x0F172A), 0);
    lv_obj_set_style_bg_opa(s_scr, LV_OPA_COVER, 0);
    lv_obj_clear_flag(s_scr, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_flag(s_scr, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_event_cb(s_scr, [](lv_event_t*) {
        gui.switchScreen(SCREEN_GAME_LAUNCHER, LV_SCR_LOAD_ANIM_NONE);
    }, LV_EVENT_CLICKED, nullptr);

    lv_obj_t* label = lv_label_create(s_scr);
    lv_label_set_text(label, "Zu wenig Speicher fuer das Spiel.\nTippen fuehrt zurueck.");
    lv_obj_set_style_text_color(label, lv_color_white(), 0);
    lv_obj_set_style_text_font(label, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_align(label, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_center(label);
    return s_scr;
}

} // namespace

void ViewLolaGame::onDisplayTurned() {
    if (!s_ppa) return;
    waitPpaIdle();
    delete s_ppa;
    createPpa();
}

void ViewLolaGame::onExit() {
    Tab5Keyboard_SetRemoteCallback(nullptr);
    waitPpaIdle();
    setPlayReserved(false);
    LolaAudio::stopAll();
    if (s_timer) { lv_timer_del(s_timer); s_timer = nullptr; }
    if (s_ppa)   { delete s_ppa; s_ppa = nullptr; }
    for (int i = 0; i < 2; i++) {
        if (s_bufs[i]) { heap_caps_free(s_bufs[i]); s_bufs[i] = nullptr; }
    }
    s_buf = nullptr;
    s_curBuf = 0;
    s_bufAllocBytes = 0;
    s_scr = nullptr;
    s_lblLevel = s_lblScore = s_lblFps = nullptr;
    s_heartDot[0] = s_heartDot[1] = s_heartDot[2] = nullptr;
    s_barMilk = s_lblMilk = s_btnMute = s_lblMute = s_modalCard = nullptr;
}

lv_obj_t* ViewLolaGame::build() {
    onExit();
    // Vor allem anderen: Menue, Levelsuche und Spiellogik greifen ohne weitere
    // Pruefung auf die Felder der Spielwelt zu.
    if (!ensureWorldMem()) return buildOutOfMemoryScreen();
    loadHighScore();
    LolaAudio::init();
    scanDlcLevels();

    s_mode = GameMode::Menu;
    s_hudSig = 0xFFFFFFFFu;
    s_prevTouchJump = s_prevTouchMeow = false;
    s_touchLeft = s_touchRight = s_touchMeow = s_touchJump = false;
    s_waitClearFrames = 0;
    s_fpsWinStartMs = 0;
    s_fpsFrames = 0;
    s_curFps = 0.0f;

    const size_t bytes = (size_t)BUF_W * BUF_H * sizeof(uint16_t);
    for (int i = 0; i < 2; i++) {
        s_bufs[i] = (uint16_t*)lgfx::heap_alloc_ppa(bytes, &s_bufAllocBytes);
    }
    s_curBuf = 0;
    s_buf = s_bufs[0];
    createPpa();

    s_scr = lv_obj_create(nullptr);
    lv_obj_set_size(s_scr, SCREEN_W, SCREEN_H);
    lv_obj_set_style_bg_color(s_scr, lv_color_hex(0x0F172A), 0);
    lv_obj_set_style_bg_opa(s_scr, LV_OPA_COVER, 0);
    lv_obj_clear_flag(s_scr, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* hud = lv_obj_create(s_scr);
    lv_obj_set_size(hud, SCREEN_W, HUD_H);
    lv_obj_set_pos(hud, 0, 0);
    lv_obj_set_style_bg_color(hud, lv_color_hex(0x0F172A), 0);
    lv_obj_set_style_bg_opa(hud, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(hud, 0, 0);
    lv_obj_set_style_radius(hud, 0, 0);
    lv_obj_set_style_pad_hor(hud, 16, 0);
    lv_obj_set_style_pad_ver(hud, 0, 0);
    lv_obj_clear_flag(hud, LV_OBJ_FLAG_SCROLLABLE);

    s_lblLevel = lv_label_create(hud);
    lv_obj_set_width(s_lblLevel, 340);
    lv_label_set_long_mode(s_lblLevel, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_font(s_lblLevel, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_lblLevel, lv_color_white(), 0);
    lv_obj_align(s_lblLevel, LV_ALIGN_LEFT_MID, 0, 0);

    for (int i = 0; i < 3; i++) {
        s_heartDot[i] = lv_obj_create(hud);
        lv_obj_set_size(s_heartDot[i], 22, 22);
        lv_obj_align(s_heartDot[i], LV_ALIGN_LEFT_MID, 352 + i * 28, 0);
        lv_obj_set_style_radius(s_heartDot[i], LV_RADIUS_CIRCLE, 0);
        lv_obj_set_style_bg_opa(s_heartDot[i], LV_OPA_COVER, 0);
        lv_obj_set_style_border_width(s_heartDot[i], 2, 0);
        lv_obj_clear_flag(s_heartDot[i], LV_OBJ_FLAG_CLICKABLE | LV_OBJ_FLAG_SCROLLABLE);
    }

    s_lblScore = lv_label_create(hud);
    lv_obj_set_width(s_lblScore, 405);
    lv_label_set_long_mode(s_lblScore, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_font(s_lblScore, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_lblScore, lv_color_hex(0xFACC15), 0);
    lv_obj_align(s_lblScore, LV_ALIGN_LEFT_MID, 448, 0);

    s_lblMilk = lv_label_create(hud);
    lv_label_set_text(s_lblMilk, "Milch");
    lv_obj_set_style_text_font(s_lblMilk, &lv_font_montserrat_12, 0);
    lv_obj_set_style_text_color(s_lblMilk, lv_color_hex(0x7DD3FC), 0);
    lv_obj_align(s_lblMilk, LV_ALIGN_RIGHT_MID, -328, -8);

    s_barMilk = lv_bar_create(hud);
    lv_obj_set_size(s_barMilk, 96, 8);
    lv_obj_align(s_barMilk, LV_ALIGN_RIGHT_MID, -304, 9);
    lv_bar_set_range(s_barMilk, 0, 100);
    lv_obj_set_style_bg_color(s_barMilk, lv_color_hex(0x1E293B), LV_PART_MAIN);
    lv_obj_set_style_bg_color(s_barMilk, lv_color_hex(0x38BDF8), LV_PART_INDICATOR);

    s_lblFps = lv_label_create(hud);
    lv_label_set_text(s_lblFps, "-- FPS");
    lv_obj_set_style_text_font(s_lblFps, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(s_lblFps, lv_color_hex(0x4ADE80), 0);
    lv_obj_align(s_lblFps, LV_ALIGN_RIGHT_MID, -210, 0);

    s_btnMute = lv_btn_create(hud);
    lv_obj_set_size(s_btnMute, 48, 40);
    lv_obj_align(s_btnMute, LV_ALIGN_RIGHT_MID, -146, 0);
    lv_obj_set_style_radius(s_btnMute, 10, 0);
    lv_obj_set_style_bg_color(s_btnMute, lv_color_hex(0x1E293B), 0);
    lv_obj_set_style_shadow_width(s_btnMute, 0, 0);
    lv_obj_set_ext_click_area(s_btnMute, 12);
    s_lblMute = lv_label_create(s_btnMute);
    lv_obj_set_style_text_color(s_lblMute, lv_color_white(), 0);
    lv_obj_center(s_lblMute);
    lv_obj_add_event_cb(s_btnMute, [](lv_event_t*) {
        s_sfxEnabled = !s_sfxEnabled;
        LolaAudio::setEnabled(s_sfxEnabled && s_mode == GameMode::Playing);
        if (s_sfxEnabled) LolaAudio::play(LolaAudio::SfxId::Click, true);
        s_hudSig = 0xFFFFFFFFu;
        refreshHud();
    }, LV_EVENT_CLICKED, nullptr);

    lv_obj_t* bClose = lv_btn_create(hud);
    lv_obj_set_size(bClose, 136, 40);
    lv_obj_align(bClose, LV_ALIGN_RIGHT_MID, 0, 0);
    lv_obj_set_style_radius(bClose, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(bClose, lv_color_hex(0x334155), 0);
    lv_obj_set_style_shadow_width(bClose, 0, 0);
    lv_obj_set_ext_click_area(bClose, 12);
    lv_obj_t* lc = lv_label_create(bClose);
    lv_label_set_text(lc, LV_SYMBOL_CLOSE "  Ende");
    lv_obj_set_style_text_font(lc, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(lc, lv_color_white(), 0);
    lv_obj_center(lc);
    lv_obj_add_event_cb(bClose, [](lv_event_t*) {
        LolaAudio::play(LolaAudio::SfxId::Click, s_sfxEnabled);
        gui.switchScreen(SCREEN_GAME_LAUNCHER, LV_SCR_LOAD_ANIM_NONE);
    }, LV_EVENT_CLICKED, nullptr);

    loadLevel(0, true);
    refreshHud();
    openMenuModal();

    Tab5Keyboard_SetRemoteCallback(onHwGameKey);
    s_lastTickMs = millis();
    s_timer = lv_timer_create(gameTimerCb, 16, nullptr);
    return s_scr;
}
