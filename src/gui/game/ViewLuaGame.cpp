// Der uebrige Bau laeuft im Debug-Modus (-Og); der Spielkern braucht volle Optimierung.
#pragma GCC optimize ("O3", "jump-tables", "tree-switch-conversion", "no-stack-protector")
#include "ViewLuaGame.h"
#include "GameBgm8.h"
#include "GameImuCal.h"
#include "GameMediaDecode.h"
#include "GamePixelFont.h"
#include "GameUiKit.h"
#include "LelaInput.h"
#include "LuaRenderer3D.h"
#include "SdReadCache.h"
#include "LolaGameAssets.h"
#include "GameMem.h"
#include "LolaGameAudio.h"
#include "BootAssets.h"
#include "GuiManager.h"
#include "HangGuard.h"
#include "LVGL_Driver.h"
#include "SharedData.h"
#include "UiTheme.h"
#include "Tab5Keyboard.h"
#include "DiagRemote.h"
#include <esp_memory_utils.h>
#include <esp_timer.h>

#include <M5Unified.h>
#include <LGFX_PPA.hpp>
#include "DisplayOrientation.h"
#include <Preferences.h>
#include <WiFi.h>
#include <WiFiUdp.h>
#include <esp_cache.h>
#include <esp_heap_caps.h>
#include <esp_memory_utils.h>
#include <lua.hpp>
extern "C" {
#include <lfast.h>
}
#include "LuaR3dMeshBindings.h"
#include <algorithm>
#include <math.h>
#include <stdio.h>
#include <string.h>

namespace {

static constexpr int SCREEN_W = 1280;
static constexpr int SCREEN_H = 720;
static constexpr int HUD_H    = 56;
static constexpr int PLAY_W   = SCREEN_W;
static constexpr int PLAY_H   = SCREEN_H - HUD_H; // 664
static constexpr int BUF_W    = PLAY_W / 2;         // 640
static constexpr int BUF_H    = PLAY_H / 2;         // 332 (exakt 2.0x Hardware-PPA)
static const lv_area_t kPlayArea = { 0, HUD_H, SCREEN_W - 1, SCREEN_H - 1 };

// Lola Kart belegt mit Partymodus und Fahrzeugmods rund 3,9 MB; beim Streckenwechsel kommt kurz die alte Strecke dazu.
static constexpr size_t LUA_MEM_LIMIT   = 5u * 1024u * 1024u;
static constexpr int    MAX_LUA_SPRITES = 512;
static constexpr int    MAX_LUA_WAVS    = 64;

enum class CtrlScheme : uint8_t { Platformer = 0, Dpad, Tap, None };

enum class BuiltinKind : uint8_t { None = 0, Sprite8, BootImg };
struct SpriteSlot {
    bool              used = false;
    BuiltinKind       kind = BuiltinKind::None;
    DecodedPng        png;
    const LolaSprite8* spr8 = nullptr;
    const lv_img_dsc_t* boot = nullptr;
};

struct WavSlot {
    bool       used = false;
    DecodedWav wav;
};

// Target-Konfiguration (wird vor switchScreen(SCREEN_LUA_GAME) gesetzt)
static GameEntry    s_target          = {};
static bool         s_hasTarget       = false;

// Engine & PPA Zustand
static lv_obj_t*     s_scr            = nullptr;
static lv_obj_t*     s_lblTitle       = nullptr;
static lv_obj_t*     s_lblStatus      = nullptr;
static lv_obj_t*     s_lblFps         = nullptr;
static lv_obj_t*     s_btnMute        = nullptr;
static lv_obj_t*     s_lblMute        = nullptr;
static lv_obj_t*     s_errCard        = nullptr;

static uint16_t*     s_bufs[2]        = { nullptr, nullptr };
static uint8_t       s_curBuf         = 0;

// Pipelining: Bild, das Kern 0 gerade rastert und das im naechsten Takt angezeigt wird.
// Die Anzeige-Parameter werden beim Abschicken festgehalten, weil Lua bis dahin
// Aufloesung und Skalierung schon fuer das Folgebild umgestellt haben kann.
struct PendingPresent {
    bool      valid  = false;
    uint16_t* fb     = nullptr;
    int       w      = 0;
    int       h      = 0;
    float     scaleX = 1.0f;
    float     scaleY = 1.0f;
};
static PendingPresent s_pend;
static bool          s_fbCpuDirty[2]  = { false, false };
static bool          s_fbDmaWritten[2] = { false, false };
static uint16_t*     s_buf            = nullptr;
static size_t        s_bufAllocBytes  = 0;
static constexpr int SRAM320_W        = 320;
static constexpr int SRAM320_H        = 166;
static uint16_t*     s_sramFb         = nullptr; // 106.2 KB interner DMA-SRAM fuer 320p
static uint16_t*     s_activeFb       = nullptr;
static int           s_fbW            = BUF_W;
static int           s_fbH            = BUF_H;
static float         s_ppaScaleX      = 2.0f;
static float         s_ppaScaleY      = 2.0f;
static int           s_resMode3d      = 3;
static lgfx::PPASrm* s_ppa            = nullptr;

static inline int sxMap(int x) {
    if (s_fbW == BUF_W) return x;
    if (s_fbW == 320)   return x >> 1;
    return (x * s_fbW) / BUF_W;
}
static inline int syMap(int y) {
    if (s_fbH == BUF_H) return y;
    if (s_fbH == 166)   return y >> 1;
    return (y * s_fbH) / BUF_H;
}
static inline int swMap(int x, int w) {
    if (s_fbW == BUF_W) return w;
    const int pw = sxMap(x + w) - sxMap(x);
    return (w > 0 && pw < 1) ? 1 : pw;
}
static inline int shMap(int y, int h) {
    if (s_fbH == BUF_H) return h;
    const int ph = syMap(y + h) - syMap(y);
    return (h > 0 && ph < 1) ? 1 : ph;
}

static void freeSramFb() {
    if (s_sramFb) {
        heap_caps_free(s_sramFb);
        s_sramFb = nullptr;
    }
}

static void ensureSramFb() {
    if (s_sramFb) return;
    const size_t bytes = (((size_t)SRAM320_W * (size_t)SRAM320_H * sizeof(uint16_t)) + 63u) & ~63u;
    const size_t largest = heap_caps_get_largest_free_block(MALLOC_CAP_INTERNAL | MALLOC_CAP_DMA);
    if (largest < bytes + 40960u) return; // >= 40 KB DMA-Puffer fuer WiFi/SDIO freihalten
    s_sramFb = (uint16_t*)heap_caps_aligned_alloc(64, bytes, MALLOC_CAP_INTERNAL | MALLOC_CAP_DMA);
}
static lv_timer_t*   s_timer          = nullptr;
static bool          s_playReserved   = false;
static uint8_t       s_waitClearFrames = 0;

// Lua VM
static lua_State*    s_L              = nullptr;
static size_t        s_luaMemUsed     = 0;
static volatile bool     s_luaInCall  = false;  // laeuft gerade ein Aufruf in die VM?
static volatile uint32_t s_luaCallMs  = 0;      // Beginn des laufenden Lua-Aufrufs (Schutz vor Endlosschleifen)
static bool          s_running        = false;
static bool          s_sfxEnabled     = true;
static uint32_t      s_startMs        = 0;
static uint32_t      s_lastTickUs     = 0;
static int           s_highScore      = 0;
static char          s_hudStatus[80]  = "";
static bool          s_hudDirty       = false;
static bool          s_fpsDirty       = false;
static bool          s_exitRequested  = false;

// Sprite-Tabelle: erst beim Spielstart angelegt (PSRAM, siehe GameMem.h). Als
// festes Feld kostete sie 9,2 KB internes SRAM, auch ohne laufendes Spiel.
static SpriteSlot*   s_sprites        = nullptr;   // MAX_LUA_SPRITES Eintraege
static WavSlot*      s_wavs           = nullptr;   // MAX_LUA_WAVS Eintraege, wie s_sprites
static WavSlot       s_bgmWav;    // Musik: nur wenn GameBgm8 die Datei nicht lesen kann
static GameBgm8      s_bgm8;

// Input-Zustand (Multi-Touch + A164 Tastatur)
static CtrlScheme    s_ctrlScheme     = CtrlScheme::Platformer;
struct PadRect { int16_t x, y, w, h; };
static constexpr PadRect kPlatL  = {   18, 616,  92, 86 };
static constexpr PadRect kPlatR  = {  120, 616,  92, 86 };
static constexpr PadRect kPlatA  = { 1014, 616, 110, 86 };
static constexpr PadRect kPlatB  = { 1138, 616, 124, 86 };

static constexpr PadRect kDpadL  = {   14, 618,  72, 76 };
static constexpr PadRect kDpadR  = {  158, 618,  72, 76 };
static constexpr PadRect kDpadU  = {   86, 558,  72, 62 };
static constexpr PadRect kDpadD  = {   86, 632,  72, 76 };

static bool s_inLeft = false, s_inRight = false, s_inUp = false, s_inDown = false;
static bool s_inJump = false, s_inAction = false;
static bool s_inDrift = false, s_inBrake = false, s_inItem = false;
static bool s_prevJump = false, s_prevAction = false, s_prevDrift = false, s_prevItem = false;
static bool s_edgeJump = false, s_edgeAction = false, s_edgeDrift = false, s_edgeDriftRel = false, s_edgeItem = false;
static volatile bool s_startPulse = false;
static bool s_edgeStart = false;
static uint8_t s_inSource = (uint8_t)LelaInputSource::Touch;

// Tastatur (A164), HID-Codes je Spielaktion; 0 = frei. Zwei Haltungen: Pfeile rechts mit
// Strg/Alt links, oder WASD links mit Leertaste/Enter rechts.
enum KbAction : uint8_t { KB_LEFT, KB_RIGHT, KB_UP, KB_DOWN, KB_JUMP, KB_ACTION, KB_START, KB_BACK, KB_COUNT };
static constexpr uint8_t kKbKeys[KB_COUNT][4] = {
    { 0x50, 0x04 },               // Pfeil links, A
    { 0x4F, 0x07 },               // Pfeil rechts, D
    { 0x52, 0x1A },               // Pfeil hoch, W
    { 0x51, 0x16 },               // Pfeil runter, S
    { 0x2C, 0xE0 },               // Leertaste, Strg
    { 0x28, 0x10, 0x08, 0xE2 },   // Enter, M, E, Alt
    { 0x29, 0x13 },               // Esc, P
    { 0x2A, 0x4C },               // Ruecktaste, Entf
};
static uint16_t s_kbTap = 0;      // seit dem letzten Bild gedrueckt (Bit je KbAction), auch wenn schon losgelassen
static bool     s_edgeBack = false;
static char s_lastKeyName[16] = "";
static uint32_t s_lastKeyUntilMs = 0;

struct TouchPt { int16_t x, y; };
static TouchPt s_touches[5];
static int     s_touchCount     = 0;
static bool    s_lvTouchDown    = false;
static bool    s_lvTouchLatched = false;
static int16_t s_lvTouchX       = 0;
static int16_t s_lvTouchY       = 0;

// Telemetry
static uint32_t s_fpsWinStartMs = 0;
static uint16_t s_fpsFrames     = 0;
static float    s_curFps        = 0.0f;
static uint32_t s_sumRenderUs = 0, s_sumSyncUs = 0, s_sumPpaUs = 0, s_sumTotalUs = 0;
static uint32_t s_sumUpdUs = 0, s_sumBlendUs = 0, s_sum3dUs = 0, s_sumP1Us = 0;
static uint32_t s_sumRastUs = 0, s_sumOvUs = 0, s_sumCopyUs = 0, s_sumWait0Us = 0, s_sumSprUs = 0, s_sumSprCnt = 0;
static uint16_t s_perfFrames    = 0;
static uint32_t s_lastPerfLogMs = 0;

static void waitPpaIdle();

static inline void prepareCpuFbWrite() {
    if (!s_activeFb || s_activeFb == s_sramFb) return;
    // Im Pipeline-Takt zeigt die PPA das Vorbild aus genau dem Puffer an, in den Lua jetzt
    // direkt zeichnen will (gilt nur fuer Zeichnen ausserhalb des Unified-Pfads).
    if (s_pend.valid || LuaRenderer3D::pipelineEnabled()) waitPpaIdle();
    const int idx = (s_activeFb == s_bufs[1]) ? 1 : 0;
    if (s_fbDmaWritten[idx]) {
        esp_cache_msync(s_activeFb, s_bufAllocBytes, ESP_CACHE_MSYNC_FLAG_DIR_M2C | ESP_CACHE_MSYNC_FLAG_TYPE_DATA);
        s_fbDmaWritten[idx] = false;
    }
    s_fbCpuDirty[idx] = true;
}

static void showErrorOverlay(const char* title, const char* msg);

static void waitPpaIdle() {
    if (!s_ppa) return;
    const uint32_t dl = millis() + 80;
    while (!s_ppa->available() && (int32_t)(millis() - dl) < 0) {
        delayMicroseconds(100);
    }
    M5.Display.waitDisplay();
}

//! Wartet Rasterung (Pipeline-Bild auf Kern 0) und PPA-Ausgabe ab. Vor Flash-Zugriffen,
//! dem Freigeben von Bildern/Assets und Pufferwechseln aufrufen.
static void waitRenderIdle() {
    LuaRenderer3D::waitIdle();
    waitPpaIdle();
}

//! Verwirft ein noch nicht angezeigtes Pipeline-Bild (z. B. bei Pufferwechsel oder Spielende).
static void dropPendingPresent() {
    bool dummy = false;
    LuaRenderer3D::finishPipeline(dummy);
    s_pend = PendingPresent();
}

static void setPlayReserved(bool on) {
    if (on == s_playReserved) return;
    s_playReserved = on;
    Lvgl_SetReservedArea(on ? &kPlayArea : nullptr);
    if (!on && s_scr && lv_obj_is_valid(s_scr)) {
        lv_obj_invalidate(s_scr);
    }
}

// ==============================================================================
// Lua Allocator (PSRAM) & Watchdog Hook
// ==============================================================================
// Kleine Bloecke (bis 128 Byte: Tabellen, Zeichenketten, Funktionen) kommen aus eigenen Seiten mit
// Freiliste je Groesse. Der allgemeine Heap braucht dafuer jedes Mal eine Sperre und eine Suche im
// PSRAM; das Aufraeumen tausender kleiner Objekte war deshalb als Ruckler sichtbar.
// Seiten werden erst freigegeben, wenn die VM geschlossen ist (luaPoolReset).
static constexpr size_t LUA_POOL_MAX   = 128;
static constexpr size_t LUA_POOL_GRAIN = 8;
static constexpr size_t LUA_POOL_PAGE  = 16u * 1024u;
struct LuaPoolNode { LuaPoolNode* next; };
static LuaPoolNode* s_poolFree[LUA_POOL_MAX / LUA_POOL_GRAIN + 1] = {};
static LuaPoolNode* s_poolPages = nullptr;   // jede Seite beginnt mit dem Zeiger auf die naechste
static uint8_t*     s_poolCur   = nullptr;
static size_t       s_poolLeft  = 0;

static void* luaPoolAlloc(size_t size) {
    const size_t cls = (size + LUA_POOL_GRAIN - 1) / LUA_POOL_GRAIN;
    if (LuaPoolNode* n = s_poolFree[cls]) {
        s_poolFree[cls] = n->next;
        return n;
    }
    const size_t bytes = cls * LUA_POOL_GRAIN;
    if (s_poolLeft < bytes) {
        uint8_t* page = (uint8_t*)heap_caps_malloc(LUA_POOL_PAGE, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
        if (!page) return nullptr;
        ((LuaPoolNode*)page)->next = s_poolPages;
        s_poolPages = (LuaPoolNode*)page;
        s_poolCur   = page + LUA_POOL_GRAIN;
        s_poolLeft  = LUA_POOL_PAGE - LUA_POOL_GRAIN;
    }
    void* p = s_poolCur;
    s_poolCur  += bytes;
    s_poolLeft -= bytes;
    return p;
}

static void luaPoolFree(void* p, size_t size) {
    const size_t cls = (size + LUA_POOL_GRAIN - 1) / LUA_POOL_GRAIN;
    ((LuaPoolNode*)p)->next = s_poolFree[cls];
    s_poolFree[cls] = (LuaPoolNode*)p;
}

//! Gibt alle Seiten zurueck. Nur nach lua_close().
static void luaPoolReset() {
    while (s_poolPages) {
        LuaPoolNode* next = s_poolPages->next;
        heap_caps_free(s_poolPages);
        s_poolPages = next;
    }
    memset(s_poolFree, 0, sizeof(s_poolFree));
    s_poolCur  = nullptr;
    s_poolLeft = 0;
}

//! Meldet, warum Lua keinen Speicher bekam. Lua raeumt danach auf und versucht es noch einmal; bricht das Spiel
//! trotzdem mit "not enough memory" ab, steht hier der Grund. Hoechstens eine Zeile je Sekunde.
static void logLuaAllocFail(const char* why, size_t size) {
    static uint32_t lastMs = 0;
    if (lastMs && millis() - lastMs < 1000) return;
    lastMs = millis();
    Serial.printf("[LuaMem] kein Platz fuer %u B (%s): Lua %u KB, PSRAM frei %u KB, groesster Block %u KB\n",
                  (unsigned)size, why, (unsigned)(s_luaMemUsed / 1024),
                  (unsigned)(heap_caps_get_free_size(MALLOC_CAP_SPIRAM) / 1024),
                  (unsigned)(heap_caps_get_largest_free_block(MALLOC_CAP_SPIRAM) / 1024));
}

static void* luaAllocPsram(void*, void* ptr, size_t osize, size_t nsize) {
    const size_t prev = ptr ? osize : 0;
    if (nsize == 0) {
        if (ptr) {
            if (s_luaMemUsed >= prev) s_luaMemUsed -= prev;
            else s_luaMemUsed = 0;
            if (osize <= LUA_POOL_MAX) luaPoolFree(ptr, osize);
            else free(ptr);
        }
        return nullptr;
    }
    if (s_luaMemUsed - prev + nsize > LUA_MEM_LIMIT) {
        logLuaAllocFail("Obergrenze", nsize);
        return nullptr;
    }
    const bool wasPool = ptr && osize <= LUA_POOL_MAX;
    if (nsize <= LUA_POOL_MAX || wasPool) {
        // Mindestens eine Seite liegt im Pool: neu holen und umkopieren
        if (wasPool && nsize <= LUA_POOL_MAX &&
            (osize + LUA_POOL_GRAIN - 1) / LUA_POOL_GRAIN == (nsize + LUA_POOL_GRAIN - 1) / LUA_POOL_GRAIN) {
            s_luaMemUsed = s_luaMemUsed - prev + nsize;
            return ptr;
        }
        void* np = (nsize <= LUA_POOL_MAX) ? luaPoolAlloc(nsize)
                                           : heap_caps_malloc(nsize, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
        if (!np) { logLuaAllocFail("PSRAM", nsize); return nullptr; }
        if (ptr) {
            memcpy(np, ptr, osize < nsize ? osize : nsize);
            if (wasPool) luaPoolFree(ptr, osize);
            else free(ptr);
        }
        s_luaMemUsed = s_luaMemUsed - prev + nsize;
        return np;
    }
    void* p = ptr ? heap_caps_realloc(ptr, nsize, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT)
                  : heap_caps_malloc(nsize, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (!p) p = realloc(ptr, nsize);
    if (!p) logLuaAllocFail("PSRAM", nsize);
    if (p) s_luaMemUsed = s_luaMemUsed - prev + nsize;
    return p;
}

static constexpr uint32_t LUA_CALL_MAX_MS = 30000;

// Schutz vor Endlosschleifen (der Aufbau einer Strecke darf dauern, deshalb so viel Zeit).
// Der Hook wird erst gesetzt, WENN die Zeit abgelaufen ist: Solange ein Hook gesetzt ist, geht Lua vor
// jeder einzelnen Instruktion durch luaG_traceexec() und laeuft nur mit einem Bruchteil des Tempos.
// lua_sethook() darf laut Handbuch von aussen in eine laufende VM greifen.
static esp_timer_handle_t s_luaWatchdog = nullptr;

static void luaAbortHook(lua_State* L, lua_Debug*) {
    lua_sethook(L, nullptr, 0, 0);
    luaL_error(L, "Zeitlimit (30 s in einem Aufruf) ueberschritten");
}

static void luaWatchdogTick(void*) {
    if (s_L && s_luaInCall && millis() - s_luaCallMs > LUA_CALL_MAX_MS) {
        lua_sethook(s_L, luaAbortHook, LUA_MASKCOUNT, 1);
    }
}

static void luaWatchdogStart() {
    if (s_luaWatchdog) return;
    esp_timer_create_args_t args = {};
    args.callback = luaWatchdogTick;
    args.name     = "luaWatchdog";
    if (esp_timer_create(&args, &s_luaWatchdog) == ESP_OK) esp_timer_start_periodic(s_luaWatchdog, 1000 * 1000);
}

static void luaWatchdogStop() {
    if (!s_luaWatchdog) return;
    esp_timer_stop(s_luaWatchdog);
    esp_timer_delete(s_luaWatchdog);
    s_luaWatchdog = nullptr;
}

//! lua_pcall unter Aufsicht der Zeitsperre
static int timedPcall(int nargs) {
    s_luaCallMs = millis();
    s_luaInCall = true;
    const int rc = lua_pcall(s_L, nargs, 0, 0);
    s_luaInCall = false;
    return rc;
}

static bool callLuaGlobal(const char* fnName, int nargs) {
    if (!s_L) return false;
    lua_getglobal(s_L, fnName);
    if (!lua_isfunction(s_L, -1)) {
        lua_pop(s_L, 1 + nargs);
        return true; // Optionale Callback-Funktion darf fehlen
    }
    if (nargs > 0) lua_insert(s_L, -(nargs + 1));
    if (timedPcall(nargs) != LUA_OK) {
        const char* err = lua_tostring(s_L, -1);
        char buf[260];
        snprintf(buf, sizeof(buf), "%s", err ? err : "Unbekannter Lua-Fehler");
        lua_pop(s_L, 1);
        Serial.printf("[LuaGame] Laufzeitfehler in %s: %s\n", fnName, buf);
        s_running = false;
        LolaAudio::stopAll();
        showErrorOverlay("Lua-Laufzeitfehler", buf);
        return false;
    }
    const uint32_t callMs = millis() - s_luaCallMs;
    if (callMs > 1000) Serial.printf("[LuaGame] %s dauerte %u ms\n", fnName, (unsigned)callMs);
    return true;
}

// ==============================================================================
// Zeichenhilfen in s_buf (640 x 336)
// ==============================================================================
static void drawSprite8Buf(const LolaSprite8& spr, int bx0, int by0, bool flipX, float scale) {
    const int sw = (int)(spr.w * scale);
    const int sh = (int)(spr.h * scale);
    if (sw <= 0 || sh <= 0) return;

    const int x0 = (bx0 < 0) ? 0 : bx0;
    const int y0 = (by0 < 0) ? 0 : by0;
    const int x1 = (bx0 + sw > s_fbW) ? s_fbW : (bx0 + sw);
    const int y1 = (by0 + sh > s_fbH) ? s_fbH : (by0 + sh);
    if (x0 >= x1 || y0 >= y1) return;

    const int step = (int)(65536.0f / scale);
    int curY = (y0 - by0) * step;
    for (int dy = y0; dy < y1; dy++, curY += step) {
        const int sy = curY >> 16;
        if ((unsigned)sy >= (unsigned)spr.h) continue;
        const uint8_t* srcRow = spr.pixels + sy * spr.w;
        uint16_t* dstRow = s_activeFb + dy * s_fbW;
        int curX = (x0 - bx0) * step;
        for (int dx = x0; dx < x1; dx++, curX += step) {
            int sx = curX >> 16;
            if ((unsigned)sx >= (unsigned)spr.w) continue;
            if (flipX) sx = (int)spr.w - 1 - sx;
            const uint8_t idx = srcRow[sx];
            if (idx != 0) dstRow[dx] = spr.palette[idx];
        }
    }
}

static void drawBootImgBuf(const lv_img_dsc_t* dsc, int bx0, int by0, bool flipX, float scale) {
    if (!dsc) return;
    const int w = dsc->header.w, h = dsc->header.h;
    const int sw = (int)(w * scale), sh = (int)(h * scale);
    if (sw <= 0 || sh <= 0) return;

    const int x0 = (bx0 < 0) ? 0 : bx0;
    const int y0 = (by0 < 0) ? 0 : by0;
    const int x1 = (bx0 + sw > s_fbW) ? s_fbW : (bx0 + sw);
    const int y1 = (by0 + sh > s_fbH) ? s_fbH : (by0 + sh);
    if (x0 >= x1 || y0 >= y1) return;

    const int step = (int)(65536.0f / scale);
    int curY = (y0 - by0) * step;
    for (int dy = y0; dy < y1; dy++, curY += step) {
        const int sy = curY >> 16;
        if ((unsigned)sy >= (unsigned)h) continue;
        uint16_t* dstRow = s_activeFb + dy * s_fbW;
        const uint8_t* srcRow = dsc->data + sy * w * 3;
        int curX = (x0 - bx0) * step;
        for (int dx = x0; dx < x1; dx++, curX += step) {
            int sx = curX >> 16;
            if ((unsigned)sx >= (unsigned)w) continue;
            if (flipX) sx = w - 1 - sx;
            const uint8_t* p = srcRow + sx * 3;
            const uint8_t a = p[2];
            if (a > 16) {
                const uint16_t fg = (uint16_t)p[0] | ((uint16_t)p[1] << 8);
                dstRow[dx] = (a >= 245) ? fg : GameGfx::blend565(dstRow[dx], fg, a);
            }
        }
    }
}

static void drawPngBuf(const DecodedPng& png, int bx0, int by0, bool flipX, float scale) {
    if (!png.rgb || !png.alpha) return;
    const int sw = (int)(png.w * scale), sh = (int)(png.h * scale);
    if (sw <= 0 || sh <= 0) return;

    const bool hasCrop = (png.rowX0 != nullptr && png.rowX1 != nullptr);
    if (hasCrop && png.cropY0 >= png.cropY1) return;

    int y0 = (by0 < 0) ? 0 : by0;
    int y1 = (by0 + sh > s_fbH) ? s_fbH : (by0 + sh);
    if (hasCrop) {
        const int cy0 = by0 + (int)floorf((float)png.cropY0 * scale);
        const int cy1 = by0 + (int)ceilf((float)png.cropY1 * scale);
        if (cy0 > y0) y0 = cy0;
        if (cy1 < y1) y1 = cy1;
    }
    if (y0 >= y1) return;

    const int step = (int)(65536.0f / scale);
    int curY = (y0 - by0) * step;
    for (int dy = y0; dy < y1; dy++, curY += step) {
        const int sy = curY >> 16;
        if ((unsigned)sy >= (unsigned)png.h) continue;
        int x0, x1;
        if (hasCrop) {
            const uint16_t rx0 = png.rowX0[sy];
            const uint16_t rx1 = png.rowX1[sy];
            if (rx0 >= rx1) continue;
            const int fx0 = flipX ? ((int)png.w - (int)rx1) : (int)rx0;
            const int fx1 = flipX ? ((int)png.w - (int)rx0) : (int)rx1;
            const int sx0 = bx0 + (int)floorf((float)fx0 * scale);
            const int sx1 = bx0 + (int)ceilf((float)fx1 * scale);
            x0 = (sx0 < 0) ? 0 : sx0;
            x1 = (sx1 > s_fbW) ? s_fbW : sx1;
        } else {
            x0 = (bx0 < 0) ? 0 : bx0;
            x1 = (bx0 + sw > s_fbW) ? s_fbW : (bx0 + sw);
        }
        if (x0 >= x1) continue;
        uint16_t* dstRow = s_activeFb + dy * s_fbW;
        const uint16_t* rgbRow = png.rgb + sy * png.w;
        const uint8_t*  alpRow = png.alpha + sy * png.w;
        const int stepX = flipX ? -step : step;
        int curX = flipX ? ((png.w << 16) - 1 - (x0 - bx0) * step) : ((x0 - bx0) * step);
        for (int dx = x0; dx < x1; dx++, curX += stepX) {
            const int sx = curX >> 16;
            if ((unsigned)sx >= (unsigned)png.w) continue;
            const uint8_t a = alpRow[sx];
            if (a > 16) {
                const uint16_t fg = rgbRow[sx];
                dstRow[dx] = (a >= 245) ? fg : GameGfx::blend565(dstRow[dx], fg, a);
            }
        }
    }
}

// ==============================================================================
// Lua Bindings: gfx.*
// ==============================================================================
static int l_gfx_width(lua_State* L)  { lua_pushinteger(L, BUF_W); return 1; }
static int l_gfx_height(lua_State* L) { lua_pushinteger(L, BUF_H); return 1; }

static int l_gfx_rgb(lua_State* L) {
    const int r = (int)luaL_checkinteger(L, 1);
    const int g = (int)luaL_checkinteger(L, 2);
    const int b = (int)luaL_checkinteger(L, 3);
    lua_pushinteger(L, GameGfx::c565((uint8_t)constrain(r, 0, 255),
                                     (uint8_t)constrain(g, 0, 255),
                                     (uint8_t)constrain(b, 0, 255)));
    return 1;
}

static bool s_uiFrame = false;   // dieses Bild ist ein Menue aus Overlay-Befehlen (gfx.begin_ui)

//! gfx.begin_ui([farbe]): am Anfang eines Menuebilds aufrufen. Alle folgenden gfx-Befehle werden gesammelt
//! und von beiden Kernen im SRAM gezeichnet. Ohne den Aufruf (oder ohne Speicher) geht es direkt in den PSRAM.
static int l_gfx_begin_ui(lua_State* L) {
    const uint16_t col = (uint16_t)luaL_optinteger(L, 1, 0);
    if (!s_activeFb || LuaRenderer3D::isUnifiedActive()) return 0;
    const int idx = (s_activeFb == s_bufs[1]) ? 1 : 0;
    if (esp_ptr_external_ram(s_activeFb) && s_fbCpuDirty[idx]) {
        esp_cache_msync(s_activeFb, s_bufAllocBytes, ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_TYPE_DATA);
        s_fbCpuDirty[idx] = false;
    }
    if (s_pend.valid || !s_bufs[1]) waitPpaIdle();   // sonst zeigt die PPA den anderen Puffer an
    s_uiFrame = LuaRenderer3D::beginOverlayFrame(s_activeFb, s_fbW, s_fbH, col);
    return 0;
}

//! Vor dem Freigeben oder Umfaerben von Sprites: gesammelte Befehle zeigen noch auf sie. Ein Menuebild wird
//! bis hierher gezeichnet (der Rest laeuft direkt), ein 3D-Bild verworfen.
static void settleUnifiedFrame() {
    if (s_uiFrame && LuaRenderer3D::isUnifiedActive()) {
        bool allDma = false;
        LuaRenderer3D::flushUnifiedFrame(allDma);
        if (allDma) s_fbDmaWritten[(s_activeFb == s_bufs[1]) ? 1 : 0] = true;
    } else {
        LuaRenderer3D::cancelUnifiedFrame();
    }
    LuaRenderer3D::waitIdle();
}

static int l_gfx_clear(lua_State* L) {
    const uint16_t col = (uint16_t)luaL_optinteger(L, 1, 0);
    if (LuaRenderer3D::isUnifiedActive()) {
        LuaRenderer3D::pushOverlayRect(0, 0, s_fbW, s_fbH, col);
        return 0;
    }
    prepareCpuFbWrite();
    GameGfx::fillRect32(s_activeFb, s_fbW, s_fbH, 0, 0, s_fbW, s_fbH, col);
    return 0;
}

static int l_gfx_gradient(lua_State* L) {
    const int r1 = (int)luaL_checkinteger(L, 1), g1 = (int)luaL_checkinteger(L, 2), b1 = (int)luaL_checkinteger(L, 3);
    const int r2 = (int)luaL_checkinteger(L, 4), g2 = (int)luaL_checkinteger(L, 5), b2 = (int)luaL_checkinteger(L, 6);
    int y0 = syMap((int)luaL_optinteger(L, 7, 0));
    int y1 = syMap((int)luaL_optinteger(L, 8, BUF_H));
    if (y0 < 0) y0 = 0;
    if (y1 > s_fbH) y1 = s_fbH;
    const int totalH = y1 - y0;
    if (totalH <= 0) return 0;
    const bool unified = LuaRenderer3D::isUnifiedActive();
    if (!unified) prepareCpuFbWrite();
    static constexpr int BANDS = 24;
    for (int i = 0; i < BANDS; i++) {
        const int by0 = y0 + (i * totalH) / BANDS;
        const int by1 = y0 + ((i + 1) * totalH) / BANDS;
        if (by1 <= by0) continue;
        const uint8_t rr = (uint8_t)(r1 + (r2 - r1) * i / (BANDS - 1));
        const uint8_t gg = (uint8_t)(g1 + (g2 - g1) * i / (BANDS - 1));
        const uint8_t bb = (uint8_t)(b1 + (b2 - b1) * i / (BANDS - 1));
        const uint16_t col = GameGfx::c565(rr, gg, bb);
        if (unified) LuaRenderer3D::pushOverlayRect(0, by0, s_fbW, by1 - by0, col);
        else GameGfx::fillRect32(s_activeFb, s_fbW, s_fbH, 0, by0, s_fbW, by1 - by0, col);
    }
    return 0;
}

static int l_gfx_rect(lua_State* L) {
    const int x = (int)luaL_checknumber(L, 1), y = (int)luaL_checknumber(L, 2);
    const int w = (int)luaL_checknumber(L, 3), h = (int)luaL_checknumber(L, 4);
    const uint16_t col = (uint16_t)luaL_checkinteger(L, 5);
    const int px = sxMap(x), py = syMap(y), pw = swMap(x, w), ph = shMap(y, h);
    if (LuaRenderer3D::isUnifiedActive()) {
        LuaRenderer3D::pushOverlayRect(px, py, pw, ph, col);
    } else {
        prepareCpuFbWrite();
        GameGfx::fillRect32(s_activeFb, s_fbW, s_fbH, px, py, pw, ph, col);
    }
    return 0;
}

static int l_gfx_rect_outline(lua_State* L) {
    const int x = (int)luaL_checknumber(L, 1), y = (int)luaL_checknumber(L, 2);
    const int w = (int)luaL_checknumber(L, 3), h = (int)luaL_checknumber(L, 4);
    const uint16_t fill = (uint16_t)luaL_checkinteger(L, 5);
    const uint16_t rim  = (uint16_t)luaL_checkinteger(L, 6);
    const int px = sxMap(x), py = syMap(y), pw = swMap(x, w), ph = shMap(y, h);
    const int bw = (s_fbW >= 960 && pw >= 4 && ph >= 4) ? 2 : 1;
    if (LuaRenderer3D::isUnifiedActive()) {
        LuaRenderer3D::pushOverlayRect(px, py, pw, ph, fill);
        if (pw >= 2 && ph >= 2) {
            LuaRenderer3D::pushOverlayRect(px, py, pw, bw, rim);
            LuaRenderer3D::pushOverlayRect(px, py + ph - bw, pw, bw, rim);
            LuaRenderer3D::pushOverlayRect(px, py, bw, ph, rim);
            LuaRenderer3D::pushOverlayRect(px + pw - bw, py, bw, ph, rim);
        }
    } else {
        prepareCpuFbWrite();
        GameGfx::fillRect32(s_activeFb, s_fbW, s_fbH, px, py, pw, ph, fill);
        if (pw >= 2 && ph >= 2) {
            GameGfx::fillRect32(s_activeFb, s_fbW, s_fbH, px, py, pw, bw, rim);
            GameGfx::fillRect32(s_activeFb, s_fbW, s_fbH, px, py + ph - bw, pw, bw, rim);
            GameGfx::fillRect32(s_activeFb, s_fbW, s_fbH, px, py, bw, ph, rim);
            GameGfx::fillRect32(s_activeFb, s_fbW, s_fbH, px + pw - bw, py, bw, ph, rim);
        }
    }
    return 0;
}

static int l_gfx_rect_alpha(lua_State* L) {
    const uint32_t t0 = micros();
    const int x = (int)luaL_checknumber(L, 1), y = (int)luaL_checknumber(L, 2);
    const int w = (int)luaL_checknumber(L, 3), h = (int)luaL_checknumber(L, 4);
    const uint16_t col = (uint16_t)luaL_checkinteger(L, 5);
    const uint8_t  alp = (uint8_t)constrain((int)luaL_checkinteger(L, 6), 0, 255);
    const int px = sxMap(x), py = syMap(y), pw = swMap(x, w), ph = shMap(y, h);
    if (LuaRenderer3D::isUnifiedActive()) {
        LuaRenderer3D::pushOverlayRectAlpha(px, py, pw, ph, col, alp);
    } else {
        prepareCpuFbWrite();
        GameGfx::blendRect(s_activeFb, s_fbW, s_fbH, px, py, pw, ph, col, alp);
    }
    s_sumBlendUs += (micros() - t0);
    return 0;
}

static int l_gfx_circle(lua_State* L) {
    const int cx = (int)luaL_checknumber(L, 1), cy = (int)luaL_checknumber(L, 2);
    const int r  = (int)luaL_checknumber(L, 3);
    const uint16_t col = (uint16_t)luaL_checkinteger(L, 4);
    if (r <= 0 || !s_activeFb) return 0;
    const int pcx = sxMap(cx), pcy = syMap(cy);
    int pr = (s_fbW == BUF_W) ? r : ((r * s_fbW + (BUF_W >> 1)) / BUF_W);
    if (pr < 1) pr = 1;
    if (LuaRenderer3D::isUnifiedActive()) {
        LuaRenderer3D::pushOverlayCircle(pcx, pcy, pr, col);
        return 0;
    }
    prepareCpuFbWrite();
    const int r2 = pr * pr;
    for (int dy = -pr; dy <= pr; dy++) {
        const int py = pcy + dy;
        if (py < 0 || py >= s_fbH) continue;
        const int dx = (int)sqrtf((float)(r2 - dy * dy));
        GameGfx::fillRect32(s_activeFb, s_fbW, s_fbH, pcx - dx, py, dx * 2 + 1, 1, col);
    }
    return 0;
}

static int l_gfx_line(lua_State* L) {
    int x0 = sxMap((int)luaL_checknumber(L, 1)), y0 = syMap((int)luaL_checknumber(L, 2));
    const int x1 = sxMap((int)luaL_checknumber(L, 3)), y1 = syMap((int)luaL_checknumber(L, 4));
    const uint16_t col = (uint16_t)luaL_checkinteger(L, 5);
    if (!s_activeFb) return 0;
    if (LuaRenderer3D::isUnifiedActive()) {
        LuaRenderer3D::pushOverlayLine(x0, y0, x1, y1, col);
        return 0;
    }
    prepareCpuFbWrite();
    const int dx = abs(x1 - x0), sx = x0 < x1 ? 1 : -1;
    const int dy = -abs(y1 - y0), sy = y0 < y1 ? 1 : -1;
    int err = dx + dy;
    for (;;) {
        if ((unsigned)x0 < (unsigned)s_fbW && (unsigned)y0 < (unsigned)s_fbH) {
            s_activeFb[y0 * s_fbW + x0] = col;
        }
        if (x0 == x1 && y0 == y1) break;
        const int e2 = 2 * err;
        if (e2 >= dy) { err += dy; x0 += sx; }
        if (e2 <= dx) { err += dx; y0 += sy; }
    }
    return 0;
}

static inline int textPixScale(int sc) {
    if (s_fbW <= 320)  return (sc > 1) ? (sc / 2) : 1;
    if (s_fbW >= 1152) return sc * 2;
    if (s_fbW >= 800)  return (sc == 1) ? 1 : ((sc * 3 + 1) / 2);
    return sc;
}

static int l_gfx_text(lua_State* L) {
    const int x = (int)luaL_checknumber(L, 1), y = (int)luaL_checknumber(L, 2);
    const char* str = luaL_checkstring(L, 3);
    const uint16_t col = (uint16_t)luaL_checkinteger(L, 4);
    const int sc = (int)constrain((int)luaL_optinteger(L, 5, 1), 1, 6);
    const int px = sxMap(x), py = syMap(y);
    if (s_fbW <= 320 && sc == 1) {
        if (LuaRenderer3D::isUnifiedActive()) {
            LuaRenderer3D::pushOverlayText(px, py, str, col, 1, true);
        } else {
            prepareCpuFbWrite();
            GameGfx::drawTextMicro(s_activeFb, s_fbW, s_fbH, px, py, str, col);
        }
    } else {
        int psc = textPixScale(sc);
        if (s_fbW == 512 && sc >= 3) psc = sc - 1;
        if (LuaRenderer3D::isUnifiedActive()) {
            LuaRenderer3D::pushOverlayText(px, py, str, col, psc, false);
        } else {
            prepareCpuFbWrite();
            GameGfx::drawText(s_activeFb, s_fbW, s_fbH, px, py, str, col, psc);
        }
    }
    return 0;
}

static int l_gfx_text_width(lua_State* L) {
    const char* str = luaL_checkstring(L, 1);
    const int sc = (int)constrain((int)luaL_optinteger(L, 2, 1), 1, 6);
    int w = GameGfx::measureText(str, sc);
    if (s_fbW <= 320 && sc == 1) {
        int cnt = 0;
        const char* p = str;
        while (*p) { GameGfx::nextUtf8(p); cnt++; }
        w = (cnt > 0) ? (cnt * 4 - 1) * 2 : 0;
    } else if (s_fbW == 512 && sc == 1) {
        w = (w * 5 + 3) / 4;
    } else if (s_fbW != BUF_W) {
        int psc = textPixScale(sc);
        int pw = GameGfx::measureText(str, psc);
        w = (pw * BUF_W + (s_fbW / 2)) / s_fbW;
    }
    lua_pushinteger(L, w);
    return 1;
}

static int allocSpriteSlot() {
    if (!s_sprites) return -1;
    for (int i = 0; i < MAX_LUA_SPRITES; i++) {
        if (!s_sprites[i].used) return i;
    }
    return -1;
}

static int l_gfx_load_sprite(lua_State* L) {
    const char* rel = luaL_checkstring(L, 1);
    const int idx = allocSpriteSlot();
    if (idx < 0) { lua_pushnil(L); return 1; }

    DecodedPng png;
    bool ok = false;
    HangGuard_UiAlive();
    HangGuard_LoopAlive();

    const size_t relLen = strlen(rel);
    if (relLen > 4 && relLen < 200 && strcmp(rel + relLen - 4, ".png") == 0) {
        char rawPath[208];
        memcpy(rawPath, rel, relLen - 4);
        memcpy(rawPath + relLen - 4, ".r565", 6);
        uint8_t* raw565 = nullptr;
        size_t sz565 = 0;
        if (GameStorage_ReadFile(s_target, rawPath, &raw565, &sz565, 1024u * 1024u)) {
            ok = GameMedia_DecodeRaw565(raw565, sz565, png, 512, 512);
            free(raw565);
        }
    }

    if (!ok) {
        uint8_t* raw = nullptr;
        size_t   sz  = 0;
        if (!GameStorage_ReadFile(s_target, rel, &raw, &sz, 512u * 1024u)) {
            lua_pushnil(L);
            return 1;
        }
        ok = GameMedia_DecodePng(raw, sz, png, 512, 512);
        free(raw);
    }
    HangGuard_UiAlive();
    HangGuard_LoopAlive();
    if (!ok) { lua_pushnil(L); return 1; }

    s_sprites[idx].used = true;
    s_sprites[idx].kind = BuiltinKind::None;
    s_sprites[idx].png  = png;
    lua_pushinteger(L, idx + 1); // Lua 1-basiertes Handle
    return 1;
}

static int l_gfx_free_sprite(lua_State* L) {
    settleUnifiedFrame(); // gesammelte Befehle oder das Pipeline-Bild koennen den Sprite noch zeichnen
    const int id = (int)luaL_optinteger(L, 1, 0) - 1;
    if (id >= 0 && id < MAX_LUA_SPRITES && s_sprites[id].used) {
        if (s_sprites[id].kind == BuiltinKind::None) {
            GameMedia_FreePng(s_sprites[id].png);
        }
        s_sprites[id] = SpriteSlot();
    }
    return 0;
}

static int l_gfx_set_filter(lua_State*) { return 0; }

static char s_pendingShotName[64] = {};

static void sanitizeShotNameTab5(const char* raw, char out[64]) {
    size_t j = 0;
    if (raw) {
        for (const char* p = raw; *p && j < 48; ++p) {
            const char c = *p;
            if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
                (c >= '0' && c <= '9') || c == '_' || c == '-' || c == '.') {
                out[j++] = c;
            }
        }
    }
    out[j] = '\0';
    if (j == 0 || out[0] == '.' || strstr(out, "..") != nullptr) {
        strcpy(out, "shot.bmp");
        j = strlen(out);
    }
    if (j < 4 || strcmp(out + j - 4, ".bmp") != 0) {
        strncat(out, ".bmp", 63 - j);
    }
}

static int l_gfx_save_screenshot(lua_State* L) {
    const char* raw = luaL_optstring(L, 1, "shot.bmp");
    sanitizeShotNameTab5(raw, s_pendingShotName);
    char rel[80];
    snprintf(rel, sizeof(rel), "screenshots/%s", s_pendingShotName);
    lua_pushboolean(L, 1);
    lua_pushstring(L, rel);
    return 2;
}

static int l_gfx_builtin_sprite(lua_State* L) {
    const char* name = luaL_checkstring(L, 1);
    const int idx = allocSpriteSlot();
    if (idx < 0) { lua_pushnil(L); return 1; }

    const LolaSprite8* s8 = nullptr;
    const lv_img_dsc_t* b  = nullptr;

    if (strcmp(name, "lola_sit") == 0)            b = &boot_lola_sit_0;
    else if (strcmp(name, "lola_sit_wink") == 0)  b = &boot_lola_sit_1;
    else if (strcmp(name, "lola_walk_0") == 0)    b = BOOT_LOLA_WALK_FRAMES[0];
    else if (strcmp(name, "lola_walk_1") == 0)    b = BOOT_LOLA_WALK_FRAMES[1];
    else if (strcmp(name, "lola_walk_2") == 0)    b = BOOT_LOLA_WALK_FRAMES[2];
    else if (strcmp(name, "lola_walk_3") == 0)    b = BOOT_LOLA_WALK_FRAMES[3];
    else if (strcmp(name, "lola_walk_4") == 0)    b = BOOT_LOLA_WALK_FRAMES[4];
    else if (strcmp(name, "lola_walk_5") == 0)    b = BOOT_LOLA_WALK_FRAMES[5];
    else if (strcmp(name, "baby_sleep") == 0)     b = &boot_baby_sleep;
    else if (strcmp(name, "lola_jump") == 0)      s8 = &spr_lola_jump;
    else if (strcmp(name, "lola_climb") == 0)     s8 = &spr_lola_climb;
    else if (strcmp(name, "lola_sleep") == 0)     s8 = &spr_lola_sleep_basket;
    else if (strcmp(name, "lola_snooty") == 0)    s8 = &spr_lola_snooty;
    else if (strcmp(name, "baby_chase_0") == 0)   s8 = &spr_baby_chase_0;
    else if (strcmp(name, "baby_chase_1") == 0)   s8 = &spr_baby_chase_1;
    else if (strcmp(name, "salmon") == 0)         s8 = &spr_bowl_salmon;
    else if (strcmp(name, "kibble") == 0)         s8 = &spr_bowl_kibble;
    else if (strcmp(name, "milk") == 0)           s8 = &spr_saucer_milk;
    else if (strcmp(name, "cat_flap") == 0)       s8 = &spr_cat_flap;
    else if (strcmp(name, "basket") == 0)         s8 = &spr_basket_empty;
    else if (strcmp(name, "catmat") == 0)         s8 = &spr_catmat;

    if (!s8 && !b) { lua_pushnil(L); return 1; }
    s_sprites[idx].used = true;
    s_sprites[idx].kind = s8 ? BuiltinKind::Sprite8 : BuiltinKind::BootImg;
    s_sprites[idx].spr8 = s8;
    s_sprites[idx].boot = b;
    lua_pushinteger(L, idx + 1);
    return 1;
}

static int l_gfx_sprite(lua_State* L) {
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    const int x  = sxMap((int)luaL_checknumber(L, 2));
    const int y  = syMap((int)luaL_checknumber(L, 3));
    const bool flip = lua_toboolean(L, 4) != 0;
    float sc = (float)luaL_optnumber(L, 5, 1.0) * ((float)s_fbW / (float)BUF_W);
    if (sc < 0.05f) sc = 0.05f;
    if (sc > 6.0f) sc = 6.0f;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used || !s_activeFb) return 0;

    const SpriteSlot& sl = s_sprites[id];
    if (LuaRenderer3D::isUnifiedActive()) {
        const int step = max(1, (int)(65536.0f / sc));
        if (sl.kind == BuiltinKind::Sprite8 && sl.spr8) {
            const int sw = (int)(sl.spr8->w * sc), sh = (int)(sl.spr8->h * sc);
            if (sw > 0 && sh > 0) {
                const int y0 = max(0, y), y1 = min(s_fbH, y + sh);
                LuaRenderer3D::pushOverlaySprite8(sl.spr8->pixels, sl.spr8->palette, sl.spr8->w, sl.spr8->h,
                                                  x, y, sw, sh, y0, y1, step, 0.0f, flip, false);
            }
        } else if (sl.kind == BuiltinKind::BootImg && sl.boot) {
            const int sw = (int)(sl.boot->header.w * sc), sh = (int)(sl.boot->header.h * sc);
            if (sw > 0 && sh > 0) {
                const int y0 = max(0, y), y1 = min(s_fbH, y + sh);
                LuaRenderer3D::pushOverlayRgb565A(sl.boot->data, sl.boot->header.w, sl.boot->header.h,
                                                    x, y, sw, sh, y0, y1, step, 0.0f, flip, false);
            }
        } else if (sl.png.rgb && sl.png.alpha) {
            const int sw = (int)(sl.png.w * sc), sh = (int)(sl.png.h * sc);
            if (sw > 0 && sh > 0) {
                int y0 = max(0, y), y1 = min(s_fbH, y + sh);
                if (sl.png.rowX0 && sl.png.rowX1) {
                    if (sl.png.cropY0 >= sl.png.cropY1) return 0;
                    y0 = max(y0, y + (int)floorf((float)sl.png.cropY0 * sc));
                    y1 = min(y1, y + (int)ceilf((float)sl.png.cropY1 * sc));
                }
                LuaRenderer3D::pushOverlaySpritePng(&sl.png, x, y, sw, sh, y0, y1, step, 0.0f, flip, false);
            }
        }
        return 0;
    }

    prepareCpuFbWrite();
    if (sl.kind == BuiltinKind::Sprite8 && sl.spr8) {
        drawSprite8Buf(*sl.spr8, x, y, flip, sc);
    } else if (sl.kind == BuiltinKind::BootImg && sl.boot) {
        drawBootImgBuf(sl.boot, x, y, flip, sc);
    } else if (sl.png.rgb) {
        drawPngBuf(sl.png, x, y, flip, sc);
    }
    return 0;
}

// ---------- Menue- und HUD-Bausteine (GameUiKit.h) ----------
// Innerhalb eines gesammelten Bildes wandert alles in die Overlay-Liste, sonst direkt in den Puffer.
struct UiSink {
    const bool unified = LuaRenderer3D::isUnifiedActive();
    UiSink() { if (!unified) prepareCpuFbWrite(); }
    void rect(int x, int y, int w, int h, uint16_t col, uint8_t alpha) {
        if (unified)           LuaRenderer3D::pushOverlayRectAlpha(x, y, w, h, col, alpha);
        else if (alpha >= 250) GameGfx::fillRect32(s_activeFb, s_fbW, s_fbH, x, y, w, h, col);
        else                   GameGfx::blendRect(s_activeFb, s_fbW, s_fbH, x, y, w, h, col, alpha);
    }
    void mask(int x, int y, int w, int h, const uint8_t* a, uint16_t col, uint8_t alpha) {
        if (unified) LuaRenderer3D::pushOverlayMask(a, x, y, w, h, col, alpha);
        else         GameUiKit::blendMask(s_activeFb, s_fbW, 0, s_fbH, x, y, w, h, a, col, alpha);
    }
};

static inline float uiScale() { return (float)s_fbW / (float)BUF_W; }

//! Der Zeichenspeicher darf nur geleert werden, wenn kein Bild mehr daraus liest.
static inline void trimUiMasks() {
    if (!GameUiKit::cacheFull() || LuaRenderer3D::isUnifiedActive()) return;
    LuaRenderer3D::waitIdle();
    GameUiKit::clearMasks();
}

//! gfx.font(datei) -> Nummer oder nil
static int l_gfx_font(lua_State* L) {
    const char* rel = luaL_checkstring(L, 1);
    int id = GameUiKit::findFont(rel);
    if (!id) {
        uint8_t* raw = nullptr;
        size_t   sz  = 0;
        if (GameStorage_ReadFile(s_target, rel, &raw, &sz, 512u * 1024u)) {
            id = GameUiKit::addFont(rel, raw, sz);
            free(raw);
        }
    }
    if (id) lua_pushinteger(L, id); else lua_pushnil(L);
    return 1;
}

//! gfx.ftext(schrift, x, y, text, versalhoehe, farbe[, konturfarbe])
static int l_gfx_ftext(lua_State* L) {
    if (!s_activeFb) return 0;
    trimUiMasks();
    const float k = uiScale();
    UiSink out;
    GameUiKit::drawText(out, (int)luaL_checkinteger(L, 1), (float)luaL_checknumber(L, 2) * k,
                        (float)luaL_checknumber(L, 3) * k, luaL_checkstring(L, 4),
                        (int)lrintf((float)luaL_checknumber(L, 5) * k), (uint16_t)luaL_checkinteger(L, 6),
                        lua_isnoneornil(L, 7) ? -1 : (int)luaL_checkinteger(L, 7));
    return 0;
}

//! gfx.ftext_width(schrift, text, versalhoehe) -> logische Breite
static int l_gfx_ftext_width(lua_State* L) {
    const GameUiKit::Font* f = GameUiKit::fontById((int)luaL_checkinteger(L, 1));
    const float k = uiScale();      // genau so gerundet wie beim Zeichnen
    const int px = (int)lrintf((float)luaL_checknumber(L, 3) * k);
    lua_pushnumber(L, f ? GameUiKit::textWidth(*f, luaL_checkstring(L, 2), px) / k : 0.0f);
    return 1;
}

//! gfx.round(x, y, w, h, radius, farbe[, alpha])
static int l_gfx_round(lua_State* L) {
    if (!s_activeFb) return 0;
    trimUiMasks();
    const float k = uiScale();
    const float x = (float)luaL_checknumber(L, 1), y = (float)luaL_checknumber(L, 2);
    const int px = (int)lrintf(x * k), py = (int)lrintf(y * k);
    int alpha = (int)luaL_optinteger(L, 7, 255);
    if (alpha < 0) alpha = 0; if (alpha > 255) alpha = 255;
    UiSink out;
    GameUiKit::drawRound(out, px, py, (int)lrintf((x + (float)luaL_checknumber(L, 3)) * k) - px,
                         (int)lrintf((y + (float)luaL_checknumber(L, 4)) * k) - py,
                         (int)lrintf((float)luaL_checknumber(L, 5) * k), (uint16_t)luaL_checkinteger(L, 6), (uint8_t)alpha);
    return 0;
}

static inline void fillSpan32(uint16_t* row, int x0, int x1, uint16_t col) {
    if (x0 < 0) x0 = 0;
    if (x1 > s_fbW) x1 = s_fbW;
    if (x0 >= x1) return;
    int rem = x1 - x0;
    uint16_t* dst = row + x0;
    const uint32_t pair = (uint32_t)col | ((uint32_t)col << 16);
    if (((uintptr_t)dst & 3u) && rem > 0) { *dst++ = col; rem--; }
    uint32_t* dst32 = (uint32_t*)dst;
    while (rem >= 4) { dst32[0] = pair; dst32[1] = pair; dst32 += 2; rem -= 4; }
    while (rem >= 2) { *dst32++ = pair; rem -= 2; }
    if (rem > 0) *((uint16_t*)dst32) = col;
}

static int l_gfx_road_seg(lua_State* L) {
    if (!s_activeFb) return 0;
    prepareCpuFbWrite();
    const float sxScale = (float)s_fbW / (float)BUF_W;
    const int   yTop   = syMap((int)lrintf((float)luaL_checknumber(L, 1)));
    const int   yBot   = syMap((int)lrintf((float)luaL_checknumber(L, 2)));
    const float x0     = (float)luaL_checknumber(L, 3) * sxScale;
    const float rw0    = (float)luaL_checknumber(L, 4) * sxScale;
    const float x1     = (float)luaL_checknumber(L, 5) * sxScale;
    const float rw1    = (float)luaL_checknumber(L, 6) * sxScale;
    const uint16_t grassCol  = (uint16_t)luaL_checkinteger(L, 7);
    const uint16_t curbCol   = (uint16_t)luaL_checkinteger(L, 8);
    const uint16_t roadCol   = (uint16_t)luaL_checkinteger(L, 9);
    const uint16_t lineCol   = (uint16_t)luaL_optinteger(L, 10, 0);
    const uint16_t padCol    = (uint16_t)luaL_optinteger(L, 11, 0);
    const float    padLane   = (float)luaL_optnumber(L, 12, 0.0);
    const uint16_t puddleCol = (uint16_t)luaL_optinteger(L, 13, 0);
    const float    puddleLane = (float)luaL_optnumber(L, 14, 0.0);
    const bool     checkered = lua_toboolean(L, 15) != 0;

    if (yBot <= yTop) return 0;
    const int ys = (yTop < 0) ? 0 : yTop;
    const int ye = (yBot > s_fbH) ? s_fbH : yBot;
    if (ys >= ye) return 0;

    const float invSpan = 1.0f / (float)(yBot - yTop);
    for (int y = ys; y < ye; y++) {
        const float t  = (float)(y - yTop) * invSpan;
        const int   cx = (int)lrintf(x0 + (x1 - x0) * t);
        const int   rw = max(2, (int)lrintf(rw0 + (rw1 - rw0) * t));
        const int   cw = max(2, rw / 7);

        int cl0 = cx - rw - cw;
        int rl  = cx - rw;
        int rr  = cx + rw;
        int cr1 = cx + rw + cw;

        if (cl0 < 0) cl0 = 0; else if (cl0 > s_fbW) cl0 = s_fbW;
        if (rl  < cl0) rl = cl0; else if (rl > s_fbW) rl = s_fbW;
        if (rr  < rl)  rr = rl;  else if (rr > s_fbW) rr = s_fbW;
        if (cr1 < rr)  cr1 = rr; else if (cr1 > s_fbW) cr1 = s_fbW;

        uint16_t* row = s_activeFb + y * s_fbW;
        if (cl0 > 0)       fillSpan32(row, 0, cl0, grassCol);
        if (rl > cl0)      fillSpan32(row, cl0, rl, curbCol);
        if (rr > rl) {
            fillSpan32(row, rl, rr, roadCol);
            if (rw >= 14) {
                const int ew = max(1, rw / 38);
                const uint16_t edgeWhite = 0xEF7Du;
                fillSpan32(row, rl, min(rr, rl + ew), edgeWhite);
                fillSpan32(row, max(rl, rr - ew), rr, edgeWhite);
            }
            if (checkered && rw >= 6) {
                const int checkW = max(3, rw / 4);
                const bool inv = ((y >> 1) & 1) != 0;
                const uint16_t whiteC = 0xFFFFu;
                for (int sx = cx - rw, idx = 0; sx < cx + rw; sx += checkW, idx++) {
                    if (((idx & 1) != 0) ^ inv) {
                        const int a = max(rl, sx);
                        const int b = min(rr, sx + checkW);
                        if (b > a) fillSpan32(row, a, b, whiteC);
                    }
                }
            } else if (lineCol != 0 && rw >= 14) {
                const int lw = max(1, rw / 44);
                const int lx1 = cx - rw / 3;
                const int lx2 = cx + rw / 3;
                fillSpan32(row, max(rl, lx1 - lw), min(rr, lx1 + lw + 1), lineCol);
                fillSpan32(row, max(rl, lx2 - lw), min(rr, lx2 + lw + 1), lineCol);
            }
            if (padCol != 0 && rw >= 8) {
                const int pcx = cx + (int)lrintf(padLane * (float)rw);
                const int pw  = max(5, (rw * 24) / 100);
                const int a0  = max(rl, pcx - pw);
                const int a1  = min(rr, pcx + pw);
                fillSpan32(row, a0, a1, 0x18E3u);
                const int inA0 = max(rl, pcx - pw + 1);
                const int inA1 = min(rr, pcx + pw - 1);
                if (inA1 > inA0) {
                    fillSpan32(row, inA0, inA1, padCol);
                    const int chevShift = ((y >> 1) & 3) * max(1, pw / 4);
                    const int cSpan = max(2, pw / 2 - chevShift / 2);
                    fillSpan32(row, max(inA0, pcx - cSpan), min(inA1, pcx + cSpan), 0xFFFFu);
                }
            }
            if (puddleCol != 0 && rw >= 10) {
                const float oval = sinf(t * 3.14159265f);
                if (oval > 0.14f) {
                    const int wcx = cx + (int)lrintf(puddleLane * (float)rw);
                    const int ww  = max(4, (int)lrintf((float)rw * 0.27f * oval));
                    const int wa0 = max(rl, wcx - ww);
                    const int wa1 = min(rr, wcx + ww);
                    fillSpan32(row, wa0, wa1, 0x09ADu); // Tiefblauer Rand
                    if (ww >= 4) {
                        fillSpan32(row, max(rl, wcx - ww + 1), min(rr, wcx + ww - 1), puddleCol);
                    }
                    if (oval > 0.55f && oval < 0.78f && ww >= 6) {
                        const int rw2 = max(2, ww / 3);
                        fillSpan32(row, max(rl, wcx - rw2), min(rr, wcx + rw2), 0xDFFFu); // Wasserwelle
                    }
                }
            }
        }
        if (cr1 > rr)       fillSpan32(row, rr, cr1, curbCol);
        if (cr1 < s_fbW)    fillSpan32(row, cr1, s_fbW, grassCol);
    }
    return 0;
}

static int l_gfx_sprite_3d(lua_State* L) {
    if (!s_activeFb) return 0;
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used) return 0;

    const float scFb    = (float)s_fbW / (float)BUF_W;
    const int   cx      = sxMap((int)lrintf((float)luaL_checknumber(L, 2)));
    const int   bottomY = syMap((int)lrintf((float)luaL_checknumber(L, 3)));
    float       scale   = (float)luaL_checknumber(L, 4) * scFb;
    const float shearPx = (float)luaL_optnumber(L, 5, 0.0) * scFb;
    const int   clipY   = syMap((int)luaL_optinteger(L, 6, BUF_H));
    const bool  flipX   = lua_toboolean(L, 7) != 0;

    if (scale < 0.05f) scale = 0.05f;
    if (scale > 9.0f)  scale = 9.0f;

    const SpriteSlot& sl = s_sprites[id];
    int srcW = 0, srcH = 0;
    if (sl.kind == BuiltinKind::Sprite8 && sl.spr8) { srcW = sl.spr8->w; srcH = sl.spr8->h; }
    else if (sl.kind == BuiltinKind::BootImg && sl.boot) { srcW = sl.boot->header.w; srcH = sl.boot->header.h; }
    else if (sl.png.rgb && sl.png.alpha) { srcW = sl.png.w; srcH = sl.png.h; }
    if (srcW <= 0 || srcH <= 0) return 0;

    const float scaleX = scale * (float)luaL_optnumber(L, 8, 1.0);
    const int sw = max(1, (int)lrintf((float)srcW * scaleX));
    const int sh = max(1, (int)lrintf((float)srcH * scale));
    const int by0 = bottomY - sh;
    const int yClipEnd = (clipY > 0 && clipY < s_fbH) ? clipY : s_fbH;
    const int y0 = max(0, by0);
    const int y1 = min(yClipEnd, bottomY);
    if (y0 >= y1) return 0;

    const int step = max(1, (int)(65536.0f / scaleX));
    if (LuaRenderer3D::isUnifiedActive()) {
        if (sl.kind == BuiltinKind::None) {
            LuaRenderer3D::pushOverlaySpritePng(&sl.png, cx, by0, sw, sh, y0, y1, step, shearPx, flipX, true);
        } else if (sl.kind == BuiltinKind::Sprite8) {
            LuaRenderer3D::pushOverlaySprite8(sl.spr8->pixels, sl.spr8->palette, srcW, srcH,
                                              cx, by0, sw, sh, y0, y1, step, shearPx, flipX, true);
        } else {
            LuaRenderer3D::pushOverlayRgb565A(sl.boot->data, srcW, srcH,
                                                cx, by0, sw, sh, y0, y1, step, shearPx, flipX, true);
        }
        return 0;
    }

    prepareCpuFbWrite();
    const int halfSw = sw >> 1;
    const float invSh = 1.0f / (float)sh;

    for (int dy = y0; dy < y1; dy++) {
        const float u = (float)(dy - by0) * invSh;
        int sy = (int)(u * (float)srcH);
        if ((unsigned)sy >= (unsigned)srcH) continue;

        const int rowCx = cx + (shearPx != 0.0f ? (int)lrintf((1.0f - u) * shearPx) : 0);
        const int bx0 = rowCx - halfSw;
        const int x0 = max(0, bx0);
        const int x1 = min(s_fbW, bx0 + sw);
        if (x0 >= x1) continue;

        uint16_t* dstRow = s_activeFb + dy * s_fbW;
        const int stepX = flipX ? -step : step;
        int curX = flipX ? ((srcW << 16) - 1 - (x0 - bx0) * step) : ((x0 - bx0) * step);

        if (sl.kind == BuiltinKind::None) {
            const uint16_t* rgbRow = sl.png.rgb + sy * srcW;
            const uint8_t*  alpRow = sl.png.alpha + sy * srcW;
            for (int dx = x0; dx < x1; dx++, curX += stepX) {
                const int sx = curX >> 16;
                if ((unsigned)sx >= (unsigned)srcW) continue;
                const uint8_t a = alpRow[sx];
                if (a > 16) {
                    const uint16_t fg = rgbRow[sx];
                    dstRow[dx] = (a >= 245) ? fg : GameGfx::blend565(dstRow[dx], fg, a);
                }
            }
        } else if (sl.kind == BuiltinKind::Sprite8) {
            const uint8_t* srcRow = sl.spr8->pixels + sy * srcW;
            const uint16_t* pal = sl.spr8->palette;
            for (int dx = x0; dx < x1; dx++, curX += stepX) {
                const int sx = curX >> 16;
                if ((unsigned)sx >= (unsigned)srcW) continue;
                const uint8_t idx = srcRow[sx];
                if (idx != 0) dstRow[dx] = pal[idx];
            }
        } else {
            const uint8_t* srcRow = sl.boot->data + sy * srcW * 3;
            for (int dx = x0; dx < x1; dx++, curX += stepX) {
                const int sx = curX >> 16;
                if ((unsigned)sx >= (unsigned)srcW) continue;
                const uint8_t* p = srcRow + sx * 3;
                const uint8_t a = p[2];
                if (a > 16) {
                    const uint16_t fg = (uint16_t)p[0] | ((uint16_t)p[1] << 8);
                    dstRow[dx] = (a >= 245) ? fg : GameGfx::blend565(dstRow[dx], fg, a);
                }
            }
        }
    }
    return 0;
}

static int l_gfx_sprite_size(lua_State* L) {
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used) {
        lua_pushinteger(L, 0); lua_pushinteger(L, 0); return 2;
    }
    const SpriteSlot& sl = s_sprites[id];
    int w = 0, h = 0;
    if (sl.kind == BuiltinKind::Sprite8 && sl.spr8) { w = sl.spr8->w; h = sl.spr8->h; }
    else if (sl.kind == BuiltinKind::BootImg && sl.boot) { w = sl.boot->header.w; h = sl.boot->header.h; }
    else { w = sl.png.w; h = sl.png.h; }
    lua_pushinteger(L, w);
    lua_pushinteger(L, h);
    return 2;
}

//! Bild hinter einem Lua-Handle, nullptr wenn es keines gibt (oder keins mit eigenen Pixeln)
static DecodedPng* spritePng(lua_State* L, int arg) {
    const int id = (int)luaL_checkinteger(L, arg) - 1;
    const bool ok = id >= 0 && id < MAX_LUA_SPRITES && s_sprites[id].used && s_sprites[id].kind == BuiltinKind::None;
    return ok ? &s_sprites[id].png : nullptr;
}

//! gfx.cut(sprite, x, y, w, h) -> neues Bild mit diesem Ausschnitt, nil wenn es nicht geht
static int l_gfx_cut(lua_State* L) {
    const DecodedPng* src = spritePng(L, 1);
    const int idx = allocSpriteSlot();
    DecodedPng out;
    if (!src || idx < 0 ||
        !GameMedia_Cut(*src, (int)luaL_checkinteger(L, 2), (int)luaL_checkinteger(L, 3),
                       (int)luaL_checkinteger(L, 4), (int)luaL_checkinteger(L, 5), out)) {
        lua_pushnil(L);
        return 1;
    }
    s_sprites[idx].used = true;
    s_sprites[idx].kind = BuiltinKind::None;
    s_sprites[idx].png = out;
    HangGuard_UiAlive();
    lua_pushinteger(L, idx + 1);
    return 1;
}

//! gfx.stamp(ziel, bogen, x, y [, nur_wo_ziel_deckt]): Ausschnitt des Bogens fest auf das Ziel legen. Nur fuer Bilder,
//! die noch nicht gezeichnet wurden, sonst sieht ein laufendes Bild die Aenderung.
static int l_gfx_stamp(lua_State* L) {
    DecodedPng* dst = spritePng(L, 1);
    const DecodedPng* src = spritePng(L, 2);
    const bool ok = dst && src && dst != src &&
                    GameMedia_Stamp(*dst, *src, (int)luaL_checkinteger(L, 3), (int)luaL_checkinteger(L, 4), lua_toboolean(L, 5) != 0);
    lua_pushboolean(L, ok ? 1 : 0);
    return 1;
}

static int l_gfx_recolor_paint(lua_State* L) {
    const int srcIdx = (int)luaL_checkinteger(L, 1) - 1;
    const int tgtR = constrain((int)luaL_checkinteger(L, 2), 0, 255);
    const int tgtG = constrain((int)luaL_checkinteger(L, 3), 0, 255);
    const int tgtB = constrain((int)luaL_checkinteger(L, 4), 0, 255);
    const int optDst = (int)luaL_optinteger(L, 5, 0) - 1;

    if (srcIdx < 0 || srcIdx >= MAX_LUA_SPRITES || !s_sprites[srcIdx].used) {
        lua_pushnil(L);
        return 1;
    }
    const SpriteSlot& src = s_sprites[srcIdx];
    if (src.kind != BuiltinKind::None || !src.png.rgb || !src.png.alpha || src.png.w <= 0 || src.png.h <= 0) {
        lua_pushnil(L);
        return 1;
    }

    const int w = src.png.w;
    const int h = src.png.h;
    const size_t nPix = (size_t)w * (size_t)h;

    int dstIdx = -1;
    bool reuse = false;
    if (optDst >= 0 && optDst < MAX_LUA_SPRITES && optDst != srcIdx && s_sprites[optDst].used &&
        s_sprites[optDst].kind == BuiltinKind::None) {
        dstIdx = optDst;
        if (s_uiFrame) settleUnifiedFrame();
        if (s_sprites[optDst].png.rgb && s_sprites[optDst].png.alpha &&
            s_sprites[optDst].png.w == w && s_sprites[optDst].png.h == h) {
            reuse = true;
        } else {
            GameMedia_FreePng(s_sprites[optDst].png);
        }
    } else {
        dstIdx = allocSpriteSlot();
        if (dstIdx < 0) { lua_pushnil(L); return 1; }
    }

    DecodedPng& dstPng = s_sprites[dstIdx].png;
    if (!reuse) {
        dstPng.rgb   = (uint16_t*)gameMediaAllocPsram(nPix * sizeof(uint16_t));
        dstPng.alpha = (uint8_t*)gameMediaAllocPsram(nPix);
        if (!dstPng.rgb || !dstPng.alpha) {
            GameMedia_FreePng(dstPng);
            lua_pushnil(L);
            return 1;
        }
        dstPng.w = w;
        dstPng.h = h;
        dstPng.rowX0 = nullptr;
        dstPng.rowX1 = nullptr;
        dstPng.cropY0 = 0;
        dstPng.cropY1 = h;
    }
    if (src.png.rowX0 && src.png.rowX1) {
        if (!dstPng.rowX0 || !dstPng.rowX1) {
            uint16_t* spans = (uint16_t*)heap_caps_malloc((size_t)h * 2 * sizeof(uint16_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
            if (!spans) spans = (uint16_t*)malloc((size_t)h * 2 * sizeof(uint16_t));
            if (spans) {
                dstPng.rowX0 = spans;
                dstPng.rowX1 = spans + h;
            }
        }
        if (dstPng.rowX0 && dstPng.rowX1) {
            memcpy(dstPng.rowX0, src.png.rowX0, (size_t)h * 2 * sizeof(uint16_t));
            dstPng.cropY0 = src.png.cropY0;
            dstPng.cropY1 = src.png.cropY1;
        }
    } else {
        if (dstPng.rowX0) {
            free(dstPng.rowX0);
            dstPng.rowX0 = nullptr;
            dstPng.rowX1 = nullptr;
        }
        dstPng.cropY0 = 0;
        dstPng.cropY1 = h;
    }

    memcpy(dstPng.alpha, src.png.alpha, nPix);
    const uint16_t* srcRgb = src.png.rgb;
    const uint8_t*  srcAlp = src.png.alpha;
    uint16_t*       dstRgb = dstPng.rgb;

    for (size_t i = 0; i < nPix; i++) {
        const uint16_t c = srcRgb[i];
        const int r8 = ((c >> 11) & 31) * 255 / 31;
        const int g8 = ((c >> 5)  & 63) * 255 / 63;
        const int b8 = (c & 31)         * 255 / 31;
        const int maxGB = (g8 > b8) ? g8 : b8;
        const int minGB = (g8 < b8) ? g8 : b8;

        // Karmesinrote Lackflaechen umfaerben; graue Reifen/Felgen, Naturpappe & Pfoten-Lichter erhalten
        if (srcAlp[i] > 16 && r8 > 68 && (r8 - maxGB) > 28 &&
            (r8 * 100 > g8 * 145) && (r8 * 100 > b8 * 135)) {
            float lum = (float)r8 / 212.0f;
            if (lum < 0.20f) lum = 0.20f;
            else if (lum > 1.22f) lum = 1.22f;
            const float sat = fminf(1.0f, (float)(r8 - minGB) / (float)(r8 > 1 ? r8 : 1));
            const float hi  = (float)minGB;
            const float baseBlend = hi * (1.0f - sat * 0.88f) + hi * 0.24f;
            int nr = (int)lrintf(baseBlend + (float)tgtR * lum * sat);
            int ng = (int)lrintf(baseBlend + (float)tgtG * lum * sat);
            int nb = (int)lrintf(baseBlend + (float)tgtB * lum * sat);
            if (nr < 0) nr = 0; else if (nr > 255) nr = 255;
            if (ng < 0) ng = 0; else if (ng > 255) ng = 255;
            if (nb < 0) nb = 0; else if (nb > 255) nb = 255;
            dstRgb[i] = GameGfx::c565((uint8_t)nr, (uint8_t)ng, (uint8_t)nb);
        } else {
            dstRgb[i] = c;
        }
    }

    s_sprites[dstIdx].used = true;
    s_sprites[dstIdx].kind = BuiltinKind::None;
    HangGuard_UiAlive();
    lua_pushinteger(L, dstIdx + 1);
    return 1;
}

static int l_gfx_bg_scroll(lua_State* L) {
    if (!s_activeFb) return 0;
    prepareCpuFbWrite();
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used) return 0;
    const SpriteSlot& sl = s_sprites[id];
    if (sl.kind != BuiltinKind::None || !sl.png.rgb || sl.png.w == 0 || sl.png.h == 0) return 0;

    const int y0      = syMap((int)lrintf((float)luaL_checknumber(L, 2)));
    const int scrollX = (int)lrintf((float)luaL_optnumber(L, 3, 0.0));
    const int targetH = shMap(0, max(1, (int)luaL_optinteger(L, 4, sl.png.h)));

    const int ys = max(0, y0);
    const int ye = min(s_fbH, y0 + targetH);
    if (ys >= ye) return 0;

    const int srcW = sl.png.w;
    const int srcH = sl.png.h;
    const int shift = ((scrollX % srcW) + srcW) % srcW;

    for (int y = ys; y < ye; y++) {
        const int sy = min(srcH - 1, ((y - y0) * srcH) / targetH);
        const uint16_t* srcRow = sl.png.rgb + sy * srcW;
        uint16_t* dstRow = s_activeFb + y * s_fbW;
        if (s_fbW <= BUF_W) {
            int dstX = 0;
            const int first = min(s_fbW, srcW - shift);
            memcpy(dstRow, srcRow + shift, (size_t)first * sizeof(uint16_t));
            dstX += first;
            while (dstX < s_fbW) {
                const int chunk = min(s_fbW - dstX, srcW);
                memcpy(dstRow + dstX, srcRow, (size_t)chunk * sizeof(uint16_t));
                dstX += chunk;
            }
        } else {
            for (int x = 0; x < s_fbW; x++) {
                const int lx = (x * BUF_W) / s_fbW;
                dstRow[x] = srcRow[(shift + lx) % srcW];
            }
        }
    }
    return 0;
}

// ==============================================================================
// Lua Bindings: r3d.* (Echter 3D Software-Renderer mit Z-Buffer & LOD)
// ==============================================================================
static int l_r3d_clear(lua_State*) {
    LuaRenderer3D::clear();
    return 0;
}

static int l_r3d_finalize(lua_State*) {
    HangGuard_UiAlive();
    HangGuard_LoopAlive();
    LuaRenderer3D::finalize();
    HangGuard_UiAlive();
    HangGuard_LoopAlive();
    return 0;
}

static int l_r3d_gen_tex(lua_State* L) {
    const int      slot   = (int)luaL_checkinteger(L, 1);
    const char*    preset = luaL_checkstring(L, 2);
    const uint16_t colA   = (uint16_t)luaL_checkinteger(L, 3);
    const uint16_t colB   = (uint16_t)luaL_optinteger(L, 4, colA);
    LuaRenderer3D::genTex(slot, preset, colA, colB);
    HangGuard_UiAlive();
    HangGuard_LoopAlive();
    return 0;
}

// Kleine Texturdateien bleiben nach dem ersten Lesen im PSRAM. Manche Strecken tauschen Texturen im
// Rennen aus (z. B. Laufbaender je Runde); von der SD-Karte dauerte das je Datei rund 85 ms.
static constexpr int    TEX_FILE_MAX   = 32;
static constexpr size_t TEX_FILE_BYTES = 24u * 1024u;
struct TexFile { char rel[56]; uint8_t* raw; size_t size; };
static TexFile* s_texFiles = nullptr;
static int      s_texFileCount = 0;

static void freeTexFiles() {
    for (int i = 0; i < s_texFileCount; i++) free(s_texFiles[i].raw);
    s_texFileCount = 0;
}

//! Liefert die Datei aus dem Speicher oder von der Karte. owned: der Aufrufer muss raw freigeben.
static bool readTexFile(const char* rel, uint8_t*& raw, size_t& size, bool& owned) {
    for (int i = 0; i < s_texFileCount; i++) {
        if (strcmp(s_texFiles[i].rel, rel) == 0) {
            raw = s_texFiles[i].raw; size = s_texFiles[i].size; owned = false;
            return true;
        }
    }
    owned = true;
    if (!GameStorage_ReadFile(s_target, rel, &raw, &size, 256u * 1024u)) return false;
    if (!s_texFiles) s_texFiles = (TexFile*)heap_caps_calloc(TEX_FILE_MAX, sizeof(TexFile), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (s_texFiles && s_texFileCount < TEX_FILE_MAX && size <= TEX_FILE_BYTES && strlen(rel) < sizeof(s_texFiles[0].rel)) {
        TexFile& f = s_texFiles[s_texFileCount++];
        snprintf(f.rel, sizeof(f.rel), "%s", rel);
        f.raw = raw; f.size = size;
        owned = false;
    }
    return true;
}

static int l_r3d_load_tex(lua_State* L) {
    const int slot = (int)luaL_checkinteger(L, 1);
    if (lua_isinteger(L, 2)) {
        const int id = (int)lua_tointeger(L, 2) - 1;
        if (id >= 0 && id < MAX_LUA_SPRITES && s_sprites[id].used && s_sprites[id].kind == BuiltinKind::None) {
            lua_pushboolean(L, LuaRenderer3D::setTexFromPng(slot, s_sprites[id].png) ? 1 : 0);
            return 1;
        }
        lua_pushboolean(L, 0);
        return 1;
    }
    const char* rel = luaL_checkstring(L, 2);
    uint8_t* raw = nullptr;
    size_t sz = 0;
    bool ok = false;
    HangGuard_UiAlive();
    HangGuard_LoopAlive();
    bool owned = false;
    if (readTexFile(rel, raw, sz, owned)) {
        DecodedPng png;
        if (GameMedia_DecodePng(raw, sz, png)) {
            ok = LuaRenderer3D::setTexFromPng(slot, png);
            GameMedia_FreePng(png);
        }
        if (owned) free(raw);
    }
    HangGuard_UiAlive();
    HangGuard_LoopAlive();
    lua_pushboolean(L, ok ? 1 : 0);
    return 1;
}

static int l_r3d_set_tex_scroll(lua_State* L) {
    const int   slot = (int)luaL_checkinteger(L, 1);
    const float du   = (float)luaL_checknumber(L, 2);
    const float dv   = (float)luaL_optnumber(L, 3, 0.0);
    LuaRenderer3D::setTexScroll(slot, du, dv);
    return 0;
}

static int l_r3d_add_tri(lua_State* L) {
    float x[3], y[3], z[3];
    for (int i = 0; i < 3; i++) {
        x[i] = (float)luaL_checknumber(L, 1 + i * 3);
        y[i] = (float)luaL_checknumber(L, 2 + i * 3);
        z[i] = (float)luaL_checknumber(L, 3 + i * 3);
    }
    const uint16_t col     = (uint16_t)luaL_checkinteger(L, 10);
    const float    maxDist = (float)luaL_optnumber(L, 11, 0.0);
    const uint8_t  flags   = (uint8_t)luaL_optinteger(L, 12, 1);
    const uint8_t  texId   = (uint8_t)luaL_optinteger(L, 13, 0);
    if (lua_gettop(L) >= 19) {
        float u[3], v[3];
        for (int i = 0; i < 3; i++) {
            u[i] = (float)luaL_checknumber(L, 14 + i * 2);
            v[i] = (float)luaL_checknumber(L, 15 + i * 2);
        }
        LuaRenderer3D::addTri(x, y, z, col, maxDist, flags, texId, u, v);
    } else {
        LuaRenderer3D::addTri(x, y, z, col, maxDist, flags, texId, nullptr, nullptr);
    }
    return 0;
}

static int l_r3d_add_quad_tex(lua_State* L) {
    float x[4], y[4], z[4];
    for (int i = 0; i < 4; i++) {
        x[i] = (float)luaL_checknumber(L, 1 + i * 3);
        y[i] = (float)luaL_checknumber(L, 2 + i * 3);
        z[i] = (float)luaL_checknumber(L, 3 + i * 3);
    }
    const uint16_t col     = (uint16_t)luaL_checkinteger(L, 13);
    const float    maxDist = (float)luaL_optnumber(L, 14, 0.0);
    const uint8_t  flags   = (uint8_t)luaL_optinteger(L, 15, 1);
    const uint8_t  texId   = (uint8_t)luaL_optinteger(L, 16, 0);
    const float    uScale  = (float)luaL_optnumber(L, 17, 1.0);
    const float    vScale  = (float)luaL_optnumber(L, 18, 1.0);
    LuaRenderer3D::addQuadTex(x, y, z, col, maxDist, flags, texId, uScale, vScale);
    return 0;
}

static int l_r3d_add_box_tex(lua_State* L) {
    const float    x0       = (float)luaL_checknumber(L, 1);
    const float    y0       = (float)luaL_checknumber(L, 2);
    const float    z0       = (float)luaL_checknumber(L, 3);
    const float    x1       = (float)luaL_checknumber(L, 4);
    const float    y1       = (float)luaL_checknumber(L, 5);
    const float    z1       = (float)luaL_checknumber(L, 6);
    const uint16_t cTop     = (uint16_t)luaL_checkinteger(L, 7);
    const uint16_t cSideX   = (uint16_t)luaL_checkinteger(L, 8);
    const uint16_t cSideZ   = (uint16_t)luaL_checkinteger(L, 9);
    const uint16_t cBot     = (uint16_t)luaL_checkinteger(L, 10);
    const float    maxDist  = (float)luaL_optnumber(L, 11, 0.0);
    const uint8_t  faceMask = (uint8_t)luaL_optinteger(L, 12, 63);
    const uint8_t  flags    = (uint8_t)luaL_optinteger(L, 13, 0);
    const uint8_t  texTop   = (uint8_t)luaL_optinteger(L, 14, 0);
    const uint8_t  texSide  = (uint8_t)luaL_optinteger(L, 15, 0);
    const float    uvScale  = (float)luaL_optnumber(L, 16, 0.08);
    LuaRenderer3D::addBoxTex(x0, y0, z0, x1, y1, z1, cTop, cSideX, cSideZ, cBot,
                             maxDist, faceMask, flags, texTop, texSide, uvScale);
    return 0;
}

static int l_r3d_add_quad(lua_State* L) {
    float x[4], y[4], z[4];
    for (int i = 0; i < 4; i++) {
        x[i] = (float)luaL_checknumber(L, 1 + i * 3);
        y[i] = (float)luaL_checknumber(L, 2 + i * 3);
        z[i] = (float)luaL_checknumber(L, 3 + i * 3);
    }
    const uint16_t col     = (uint16_t)luaL_checkinteger(L, 13);
    const float    maxDist = (float)luaL_optnumber(L, 14, 0.0);
    const uint8_t  flags   = (uint8_t)luaL_optinteger(L, 15, 1);
    LuaRenderer3D::addQuad(x, y, z, col, maxDist, flags);
    return 0;
}

static int l_r3d_add_box(lua_State* L) {
    const float    x0       = (float)luaL_checknumber(L, 1);
    const float    y0       = (float)luaL_checknumber(L, 2);
    const float    z0       = (float)luaL_checknumber(L, 3);
    const float    x1       = (float)luaL_checknumber(L, 4);
    const float    y1       = (float)luaL_checknumber(L, 5);
    const float    z1       = (float)luaL_checknumber(L, 6);
    const uint16_t cTop     = (uint16_t)luaL_checkinteger(L, 7);
    const uint16_t cSideX   = (uint16_t)luaL_checkinteger(L, 8);
    const uint16_t cSideZ   = (uint16_t)luaL_checkinteger(L, 9);
    const uint16_t cBot     = (uint16_t)luaL_checkinteger(L, 10);
    const float    maxDist  = (float)luaL_optnumber(L, 11, 0.0);
    const uint8_t  faceMask = (uint8_t)luaL_optinteger(L, 12, 63);
    const uint8_t  flags    = (uint8_t)luaL_optinteger(L, 13, 0);
    LuaRenderer3D::addBox(x0, y0, z0, x1, y1, z1, cTop, cSideX, cSideZ, cBot, maxDist, faceMask, flags);
    return 0;
}

static int l_r3d_add_quad_sprite(lua_State* L) {
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used) return 0;
    const SpriteSlot& sl = s_sprites[id];
    if (sl.kind != BuiltinKind::None || !sl.png.rgb) return 0;
    float x[4], y[4], z[4];
    for (int i = 0; i < 4; i++) {
        x[i] = (float)luaL_checknumber(L, 2 + i * 3);
        y[i] = (float)luaL_checknumber(L, 3 + i * 3);
        z[i] = (float)luaL_checknumber(L, 4 + i * 3);
    }
    const float maxDist = (float)luaL_optnumber(L, 14, 0.0);
    const uint8_t flags = (uint8_t)luaL_optinteger(L, 15, 2);
    LuaRenderer3D::addQuadSprite(&sl.png, x, y, z, maxDist, flags);
    return 0;
}

// ok = r3d.swap_quad_sprite(alt, neu): Wandbild waehrend des Rennens austauschen
static int l_r3d_swap_quad_sprite(lua_State* L) {
    const int a = (int)luaL_checkinteger(L, 1) - 1, b = (int)luaL_checkinteger(L, 2) - 1;
    const bool ok = a >= 0 && a < MAX_LUA_SPRITES && b >= 0 && b < MAX_LUA_SPRITES &&
                    s_sprites[a].used && s_sprites[a].kind == BuiltinKind::None &&
                    s_sprites[b].used && s_sprites[b].kind == BuiltinKind::None &&
                    LuaRenderer3D::swapQuadSprite(&s_sprites[a].png, &s_sprites[b].png);
    lua_pushboolean(L, ok);
    return 1;
}

static int l_r3d_add_prop(lua_State* L) {
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used) return 0;
    const SpriteSlot& sl = s_sprites[id];
    if (sl.kind != BuiltinKind::None || !sl.png.rgb || !sl.png.alpha) return 0;
    const float wx     = (float)luaL_checknumber(L, 2);
    const float wy     = (float)luaL_checknumber(L, 3);
    const float wz     = (float)luaL_checknumber(L, 4);
    const float worldH = (float)luaL_checknumber(L, 5);
    const float maxD   = (float)luaL_optnumber(L, 6, 140.0);
    const bool  flipX  = lua_toboolean(L, 7) != 0;
    LuaRenderer3D::addProp(&sl.png, wx, wy, wz, worldH, maxD, flipX);
    return 0;
}

//! So viel PSRAM bleibt neben den Bildpuffern frei (Lua, Texturen, WLAN).
static constexpr size_t FB_PSRAM_RESERVE = 1536u * 1024u;

static void freePsramFbs() {
    for (int i = 0; i < 2; i++) {
        if (s_bufs[i]) {
            heap_caps_free(s_bufs[i]);
            s_bufs[i] = nullptr;
        }
    }
    s_bufAllocBytes = 0;
}

//! Legt beide Bildpuffer an (ganz oder gar nicht): nur mit zweien laeuft die Pipeline.
static bool allocPsramFbs(size_t need, size_t reserve) {
    size_t got[2] = { 0, 0 };
    for (int i = 0; i < 2; i++) s_bufs[i] = (uint16_t*)lgfx::heap_alloc_ppa(need, &got[i]);
    if (!s_bufs[0] || !s_bufs[1] || heap_caps_get_free_size(MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT) < reserve) {
        freePsramFbs();
        return false;
    }
    s_bufAllocBytes = got[0];
    return true;
}

//! Sorgt fuer Bildpuffer in der gewuenschten Groesse. Reicht der Speicher nicht, bleibt die bisherige
//! Groesse erhalten und die Antwort ist false. Frueher stand danach gar kein Puffer mehr da und das
//! Spiel blieb stehen (Wechsel auf 960p mitten im Rennen).
static bool ensurePsramFbCap(int w, int h) {
    // Menues und 2D-Strecken zeichnen immer in Grundgroesse: kleiner werden die Puffer nie
    const size_t minimum = (size_t)BUF_W * (size_t)BUF_H * sizeof(uint16_t);
    const size_t wanted  = (size_t)w * (size_t)h * sizeof(uint16_t);
    const size_t need    = (wanted > minimum) ? wanted : minimum;
    // Passt schon. Viel zu grosse Puffer (nach dem Herunterschalten) werden aber zurueckgegeben.
    if (s_bufs[0] && s_bufAllocBytes >= need && s_bufAllocBytes <= need + need / 2) return true;
    waitRenderIdle();
    dropPendingPresent();
    const size_t before = s_bufAllocBytes;
    freePsramFbs();
    bool ok = allocPsramFbs(need, FB_PSRAM_RESERVE);
    if (!ok) {
        if (!allocPsramFbs(before > minimum ? before : minimum, 0) && !allocPsramFbs(minimum, 0)) {
            // Nur noch ein Puffer: langsamer (ohne Pipeline), aber es geht weiter
            s_bufs[0] = (uint16_t*)lgfx::heap_alloc_ppa(minimum, &s_bufAllocBytes);
        }
        Serial.printf("[LuaGame] Aufloesung %dx%d passt nicht in den Speicher\n", w, h);
    }
    s_curBuf = 0;
    s_buf = s_bufs[0];
    s_fbCpuDirty[0]   = false;
    s_fbCpuDirty[1]   = false;
    s_fbDmaWritten[0] = false;
    s_fbDmaWritten[1] = false;
    return ok;
}

//! Bildgroesse eines 3D-Modus (Modus 1 liegt im SRAM und braucht keinen grossen Puffer)
static void resModeSize(int mode, int& w, int& h) {
    if (mode == 2)                   { w = 512;  h = 264; }
    else if (mode == 4)              { w = 800;  h = 412; }
    else if (mode == 5)              { w = 960;  h = 496; }
    else if (mode >= 6 && mode <= 8) { w = 1280; h = 664; }
    else if (mode == 9)              { w = 1856; h = 960; }
    else                             { w = BUF_W; h = BUF_H; }
}

static void applyResModeTab5(int mode) {
    if (mode == 1) {
        ensureSramFb();
        s_fbW = SRAM320_W;
        s_fbH = SRAM320_H;
        s_ppaScaleX = 4.0f;
        s_ppaScaleY = 4.0f;
        s_activeFb = s_sramFb ? s_sramFb : s_buf;
        if (s_activeFb == s_sramFb) waitPpaIdle();
        return;
    }
    freeSramFb();
    resModeSize(mode, s_fbW, s_fbH);
    if (!ensurePsramFbCap(s_fbW, s_fbH)) {
        // Sollte l_r3d_set_res schon abgefangen haben: auf die Grundgroesse zurueck
        s_resMode3d = 3;
        LuaRenderer3D::setResolutionMode(3);
        resModeSize(3, s_fbW, s_fbH);
    }
    // Alles auf 1280x664 bringen (1856x960 wird verkleinert)
    s_ppaScaleX = (mode == 9 && s_resMode3d == 9) ? 11.0f / 16.0f : 1280.0f / (float)s_fbW;
    s_ppaScaleY = (mode == 9 && s_resMode3d == 9) ? 11.0f / 16.0f : 664.0f / (float)s_fbH;
    s_activeFb = s_buf;
}

static int l_r3d_render(lua_State* L) {
    if (!s_buf) return 0;
    const float    camX  = (float)luaL_checknumber(L, 1);
    const float    camY  = (float)luaL_checknumber(L, 2);
    const float    camZ  = (float)luaL_checknumber(L, 3);
    const float    yaw   = (float)luaL_checknumber(L, 4);
    const float    pitch = (float)luaL_checknumber(L, 5);
    const float    fov   = (float)luaL_optnumber(L, 6, 280.0);
    const uint16_t bgCol = (uint16_t)luaL_optinteger(L, 7, 0);

    applyResModeTab5(s_resMode3d);
    if (!s_activeFb) return 0;

    const float nativeFov = fov * ((float)s_fbW / (float)BUF_W);
    const int curIdx = (s_activeFb == s_bufs[1]) ? 1 : 0;
    if (esp_ptr_external_ram(s_activeFb) && s_fbCpuDirty[curIdx]) {
        esp_cache_msync(s_activeFb, s_bufAllocBytes, ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_TYPE_DATA);
        s_fbCpuDirty[curIdx] = false;
    }
    if (!LuaRenderer3D::beginUnifiedFrame(s_activeFb, s_fbW, s_fbH, camX, camY, camZ, yaw, pitch, nativeFov, bgCol)) {
        prepareCpuFbWrite();
        LuaRenderer3D::render(s_activeFb, s_fbW, s_fbH, camX, camY, camZ, yaw, pitch, nativeFov, bgCol);
    }
    return 0;
}

static int l_r3d_sprite(lua_State* L) {
    if (!s_activeFb) { lua_pushboolean(L, 0); return 1; }
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used) {
        lua_pushboolean(L, 0); return 1;
    }
    const SpriteSlot& sl = s_sprites[id];
    if (sl.kind != BuiltinKind::None || !sl.png.rgb || !sl.png.alpha) {
        lua_pushboolean(L, 0); return 1;
    }
    const float wx      = (float)luaL_checknumber(L, 2);
    const float wy      = (float)luaL_checknumber(L, 3);
    const float wz      = (float)luaL_checknumber(L, 4);
    const float worldH  = (float)luaL_checknumber(L, 5);
    const float shearPx = (float)luaL_optnumber(L, 6, 0.0) * ((float)s_fbW / (float)BUF_W);
    const bool  flipX   = lua_toboolean(L, 7) != 0;
    const float rotDeg  = (float)luaL_optnumber(L, 8, 0.0);
    const float wide    = (float)luaL_optnumber(L, 9, 1.0);
    float sx = 0, sy = 0, sc = 0;
    bool vis = false;
    if (LuaRenderer3D::isUnifiedActive()) {
        vis = LuaRenderer3D::queueSpritePng(sl.png, wx, wy, wz, worldH, shearPx, flipX, sx, sy, sc, rotDeg, wide);
    } else {
        prepareCpuFbWrite();
        vis = LuaRenderer3D::drawSpritePng(s_activeFb, s_fbW, s_fbH, sl.png,
                                           wx, wy, wz, worldH, shearPx, flipX,
                                           sx, sy, sc, rotDeg, wide);
    }
    const float invX = (float)BUF_W / (float)s_fbW;
    const float invY = (float)BUF_H / (float)s_fbH;
    lua_pushboolean(L, vis ? 1 : 0);
    lua_pushnumber(L, sx * invX);
    lua_pushnumber(L, sy * invY);
    lua_pushnumber(L, sc * invX);
    return 4;
}

static int l_r3d_project(lua_State* L) {
    const float wx = (float)luaL_checknumber(L, 1);
    const float wy = (float)luaL_checknumber(L, 2);
    const float wz = (float)luaL_checknumber(L, 3);
    const bool zTest = lua_isnoneornil(L, 4) ? true : (lua_toboolean(L, 4) != 0);
    float sx = 0, sy = 0, vz = 0, sc = 0;
    const bool vis = zTest ? LuaRenderer3D::projectVisible(wx, wy, wz, sx, sy, vz, sc)
                           : LuaRenderer3D::project(wx, wy, wz, sx, sy, vz, sc);
    const float invX = (float)BUF_W / (float)s_fbW;
    const float invY = (float)BUF_H / (float)s_fbH;
    lua_pushboolean(L, vis ? 1 : 0);
    lua_pushnumber(L, sx * invX);
    lua_pushnumber(L, sy * invY);
    lua_pushnumber(L, sc * invX);
    return 4;
}

static int l_r3d_stats(lua_State* L) {
    int quads = 0, tris = 0;
    LuaRenderer3D::getStats(quads, tris);
    lua_pushinteger(L, quads);
    lua_pushinteger(L, tris);
    return 2;
}

static int l_r3d_set_fog(lua_State* L) {
    const float startDist = (float)luaL_checknumber(L, 1);
    const float slope     = (float)luaL_checknumber(L, 2);
    const int   minMul    = (int)luaL_optinteger(L, 3, 186);
    LuaRenderer3D::setFog(startDist, slope, minMul);
    return 0;
}

static int l_r3d_max_res(lua_State* L) {
    lua_pushinteger(L, 9);
    return 1;
}

//! r3d.set_res(mode) -> mode: liefert den Modus, der wirklich gilt. Fehlt der Speicher fuer den
//! gewuenschten, bleibt der bisherige bestehen.
static int l_r3d_set_res(lua_State* L) {
    int mode = constrain((int)luaL_checkinteger(L, 1), 1, 9);
    if (mode != 1) {
        freeSramFb();
        int w = 0, h = 0;
        resModeSize(mode, w, h);
        if (!ensurePsramFbCap(w, h)) {
            resModeSize(s_resMode3d, w, h);
            mode = (s_resMode3d == 1 || s_bufAllocBytes >= (size_t)w * (size_t)h * sizeof(uint16_t)) ? s_resMode3d : 3;
        }
    }
    s_resMode3d = mode;
    LuaRenderer3D::setResolutionMode(mode);
    lua_pushinteger(L, mode);
    return 1;
}

static int l_r3d_set_dist_scale(lua_State* L) {
    const float mult = (float)luaL_optnumber(L, 1, 1.0);
    LuaRenderer3D::setDistScale(mult);
    return 0;
}

//! r3d.set_pipeline(on) -> bool: schaltet das Pipelining um (Kern 0 rastert Bild N, waehrend
//! Lua Bild N+1 berechnet). Liefert den tatsaechlichen Zustand (false ohne Speicher/Doppelpuffer).
static int l_r3d_set_pipeline(lua_State* L) {
    const bool want = lua_toboolean(L, 1) != 0;
    if (!want) dropPendingPresent();
    const bool on = LuaRenderer3D::setPipelineEnabled(want && s_bufs[1] != nullptr);
    lua_pushboolean(L, on ? 1 : 0);
    return 1;
}

static int l_r3d_get_pipeline(lua_State* L) {
    lua_pushboolean(L, LuaRenderer3D::pipelineEnabled() ? 1 : 0);
    return 1;
}

static int l_r3d_set_track_spline(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    const float segLen = (float)luaL_checknumber(L, 2);
    const int nRaw = (int)lua_rawlen(L, 1);
    const int n = (nRaw > 512) ? 512 : nRaw;
    if (n <= 0 || segLen <= 0.0f) {
        LuaRenderer3D::clearTrackSpline();
        return 0;
    }
    LuaRenderer3D::TrackSeg3D* tmp = (LuaRenderer3D::TrackSeg3D*)malloc((size_t)n * sizeof(LuaRenderer3D::TrackSeg3D));
    if (!tmp) return 0;
    auto readF = [&](int idx, const char* k, float defVal) -> float {
        lua_getfield(L, idx, k);
        const float v = lua_isnumber(L, -1) ? (float)lua_tonumber(L, -1) : defVal;
        lua_pop(L, 1);
        return v;
    };
    for (int i = 0; i < n; i++) {
        lua_rawgeti(L, 1, i + 1);
        if (lua_istable(L, -1)) {
            const int ti = lua_gettop(L);
            tmp[i].wx = readF(ti, "wx", 0.0f);
            tmp[i].wy = readF(ti, "wy", 0.0f);
            tmp[i].wz = readF(ti, "wz", 0.0f);
            tmp[i].rx = readF(ti, "rx", 1.0f);
            tmp[i].rz = readF(ti, "rz", 0.0f);
            tmp[i].tx = readF(ti, "tx", 0.0f);
            tmp[i].ty = readF(ti, "ty", 0.0f);
            tmp[i].tz = readF(ti, "tz", 1.0f);
            tmp[i].hw = readF(ti, "hw", 6.0f);
        } else {
            tmp[i] = {};
            tmp[i].rx = 1.0f;
            tmp[i].tz = 1.0f;
            tmp[i].hw = 6.0f;
        }
        lua_pop(L, 1);
    }
    LuaRenderer3D::setTrackSpline(tmp, n, segLen);
    free(tmp);
    return 0;
}

static int l_r3d_eval_track(lua_State* L) {
    const float zPos  = (float)luaL_checknumber(L, 1);
    const float laneX = (float)luaL_checknumber(L, 2);
    float x = 0, y = 0, z = 0, tx = 0, ty = 0, tz = 1, rx = 1, rz = 0;
    int segIdx1 = 1;
    if (!LuaRenderer3D::evalTrackSpline(zPos, laneX, x, y, z, tx, ty, tz, rx, rz, segIdx1)) {
        return 0;
    }
    lua_pushnumber(L, (double)x);
    lua_pushnumber(L, (double)y);
    lua_pushnumber(L, (double)z);
    lua_pushnumber(L, (double)tx);
    lua_pushnumber(L, (double)ty);
    lua_pushnumber(L, (double)tz);
    lua_pushnumber(L, (double)rx);
    lua_pushnumber(L, (double)rz);
    lua_pushinteger(L, segIdx1);
    return 9;
}

static int l_r3d_set_sky_pano(lua_State* L) {
    const DecodedPng* png = nullptr;
    if (lua_isinteger(L, 1)) {
        const int id = (int)lua_tointeger(L, 1) - 1;
        if (id >= 0 && id < MAX_LUA_SPRITES && s_sprites[id].used &&
            s_sprites[id].kind == BuiltinKind::None && s_sprites[id].png.rgb) {
            png = &s_sprites[id].png;
        }
    }
    const uint16_t topCol    = (uint16_t)luaL_optinteger(L, 2, 0x7E3Fu);
    const uint16_t groundCol = (uint16_t)luaL_optinteger(L, 3, 0x2467u);
    const float    bias      = (float)luaL_optnumber(L, 4, 0.0);
    LuaRenderer3D::setSkyPanorama(png, topCol, groundCol, bias);
    return 0;
}

// ==============================================================================
// Lua Bindings: input.*, sfx.*, game.*
// ==============================================================================
static int l_in_left(lua_State* L)          { lua_pushboolean(L, s_inLeft); return 1; }
static int l_in_right(lua_State* L)         { lua_pushboolean(L, s_inRight); return 1; }
static int l_in_up(lua_State* L)            { lua_pushboolean(L, s_inUp); return 1; }
static int l_in_down(lua_State* L)          { lua_pushboolean(L, s_inDown); return 1; }
static int l_in_jump(lua_State* L)          { lua_pushboolean(L, s_inJump); return 1; }
static int l_in_action(lua_State* L)        { lua_pushboolean(L, s_inAction); return 1; }
static int l_in_jump_pressed(lua_State* L)   { lua_pushboolean(L, s_edgeJump); return 1; }
static int l_in_action_pressed(lua_State* L) { lua_pushboolean(L, s_edgeAction); return 1; }
static int l_in_drift(lua_State* L)          { lua_pushboolean(L, s_inDrift); return 1; }
static int l_in_drift_pressed(lua_State* L)  { lua_pushboolean(L, s_edgeDrift); return 1; }
static int l_in_drift_released(lua_State* L) { lua_pushboolean(L, s_edgeDriftRel); return 1; }
static int l_in_brake(lua_State* L)          { lua_pushboolean(L, s_inBrake); return 1; }
static int l_in_item(lua_State* L)           { lua_pushboolean(L, s_inItem); return 1; }
static int l_in_item_pressed(lua_State* L)   { lua_pushboolean(L, s_edgeItem); return 1; }
static int l_in_source(lua_State* L)         { lua_pushstring(L, lelaInputSourceName(s_inSource)); return 1; }
static int l_in_steer_axis(lua_State* L)     { lua_pushnumber(L, 0.0); return 1; }
static int l_in_has_gamepad(lua_State* L)     { lua_pushboolean(L, 0); return 1; }
static int l_in_back_pressed(lua_State* L)    { lua_pushboolean(L, s_edgeBack ? 1 : 0); return 1; }
static int l_in_confirm_pressed(lua_State* L) { lua_pushboolean(L, (s_edgeDrift || s_edgeAction) ? 1 : 0); return 1; }   // Hoch springt, waehlt aber nichts aus
static int l_in_start_pressed(lua_State* L)   { lua_pushboolean(L, s_edgeStart ? 1 : 0); return 1; }

static int l_in_touches(lua_State* L) {
    lua_createtable(L, s_touchCount, 0);
    for (int i = 0; i < s_touchCount; i++) {
        lua_createtable(L, 0, 2);
        lua_pushinteger(L, s_touches[i].x); lua_setfield(L, -2, "x");
        lua_pushinteger(L, s_touches[i].y); lua_setfield(L, -2, "y");
        lua_rawseti(L, -2, i + 1);
    }
    return 1;
}

static int l_in_key(lua_State* L) {
    if (millis() < s_lastKeyUntilMs && s_lastKeyName[0]) {
        lua_pushstring(L, s_lastKeyName);
    } else {
        lua_pushnil(L);
    }
    return 1;
}

static int l_sfx_play(lua_State* L) {
    LolaAudio::playByName(luaL_checkstring(L, 1), s_sfxEnabled);
    return 0;
}

static int l_sfx_bgm(lua_State* L) {
    const bool on = lua_toboolean(L, 1) != 0;
    if (on) LolaAudio::startBgm(s_sfxEnabled);
    else    LolaAudio::stopAll();
    return 0;
}

static int l_sfx_bgm_load(lua_State* L) {
    const char* rel = lua_isnil(L, 1) ? nullptr : luaL_checkstring(L, 1);
    LolaAudio::clearCustomBgm();
    if (s_bgmWav.used) {
        GameMedia_FreeWav(s_bgmWav.wav);
        s_bgmWav = WavSlot();
    }
    GameBgm8_Free(s_bgm8);
    if (!rel || rel[0] == '\0') { lua_pushboolean(L, 0); return 1; }
    if (GameBgm8_Load(s_target, rel, s_bgm8)) {
        LolaAudio::setCustomBgm(nullptr, s_bgm8.pcm, s_bgm8.samples, s_bgm8.rate);
        lua_pushboolean(L, 1);
        return 1;
    }
    uint8_t* raw = nullptr;
    size_t sz = 0;
    if (!GameStorage_ReadFile(s_target, rel, &raw, &sz, 3u * 1024u * 1024u)) {
        lua_pushboolean(L, 0);
        return 1;
    }
    DecodedWav wav;
    if (!GameMedia_TakeWav(raw, sz, wav)) { lua_pushboolean(L, 0); return 1; }
    s_bgmWav.used = true;
    s_bgmWav.wav  = wav;
    LolaAudio::setCustomBgm(wav.pcm, nullptr, wav.samples, wav.rate);
    lua_pushboolean(L, 1);
    return 1;
}

static int l_sfx_bgm_tempo(lua_State* L) {
    LolaAudio::setBgmTempo((float)luaL_optnumber(L, 1, 1.0));
    return 0;
}

static int l_sfx_tone(lua_State* L) {
    const int freq = (int)luaL_checkinteger(L, 1);
    const int ms   = (int)constrain((int)luaL_checkinteger(L, 2), 10, 1500);
    LolaAudio::playToneDirect((uint16_t)constrain(freq, 40, 6000), (uint32_t)ms, s_sfxEnabled);
    return 0;
}

static int l_sfx_load_wav(lua_State* L) {
    const char* rel = luaL_checkstring(L, 1);
    int slot = -1;
    for (int i = 0; s_wavs && i < MAX_LUA_WAVS; i++) {
        if (!s_wavs[i].used) { slot = i; break; }
    }
    if (slot < 0) { lua_pushnil(L); return 1; }

    uint8_t* raw = nullptr;
    size_t sz = 0;
    if (!GameStorage_ReadFile(s_target, rel, &raw, &sz, 2u * 1024u * 1024u)) {
        lua_pushnil(L);
        return 1;
    }
    DecodedWav wav;
    if (!GameMedia_TakeWav(raw, sz, wav)) { lua_pushnil(L); return 1; }

    s_wavs[slot].used = true;
    s_wavs[slot].wav  = wav;
    lua_pushinteger(L, slot + 1);
    return 1;
}

static int l_sfx_play_wav(lua_State* L) {
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    const bool loop = lua_toboolean(L, 2) != 0;
    if (id < 0 || id >= MAX_LUA_WAVS || !s_wavs[id].used) return 0;
    const DecodedWav& w = s_wavs[id].wav;
    LolaAudio::playRawPcm(w.pcm, w.samples, w.rate, false, loop, s_sfxEnabled);
    return 0;
}

static int l_sfx_stop(lua_State*) { LolaAudio::stopAll(); return 0; }

static int l_sfx_engine(lua_State* L) {
    const int kartIdx = (int)luaL_optinteger(L, 1, 1);
    const float rpm01 = (float)luaL_optnumber(L, 2, 0.14);
    float load01 = 0.35f, drift01 = 0.0f, boost01 = 0.0f, shiftCut01 = 0.0f;
    float tunnel01 = 0.0f, limiter01 = 0.0f;
    bool active = true;
    if (lua_gettop(L) <= 4 && lua_isboolean(L, 3)) {
        // Legacy-Aufruf: (kartIdx, rpm01, revving, active)
        load01 = lua_toboolean(L, 3) ? 0.95f : 0.35f;
        active = lua_isnone(L, 4) ? true : (lua_toboolean(L, 4) != 0);
    } else {
        load01     = (float)luaL_optnumber(L, 3, 0.35);
        drift01    = (float)luaL_optnumber(L, 4, 0.0);
        boost01    = (float)luaL_optnumber(L, 5, 0.0);
        shiftCut01 = (float)luaL_optnumber(L, 6, 0.0);
        active     = lua_isnone(L, 7) ? true : (lua_toboolean(L, 7) != 0);
        tunnel01   = (float)luaL_optnumber(L, 8, 0.0);
        limiter01  = (float)luaL_optnumber(L, 9, 0.0);
    }
    const float air01 = (float)luaL_optnumber(L, 10, 0.0);
    LolaAudio::setEngine(kartIdx, rpm01, load01, drift01, boost01, shiftCut01, tunnel01, limiter01, active, s_sfxEnabled, air01);
    return 0;
}

static int l_sfx_engine_rival(lua_State* L) {
    const int slot    = (int)luaL_checkinteger(L, 1);
    const int kartIdx = (int)luaL_optinteger(L, 2, 1);
    const float rpm01 = (float)luaL_optnumber(L, 3, 0.25);
    const float gain  = (float)luaL_optnumber(L, 4, 0.0);
    const float dop   = (float)luaL_optnumber(L, 5, 1.0);
    const bool active = lua_isnone(L, 6) ? (gain > 0.005f) : (lua_toboolean(L, 6) != 0);
    LolaAudio::setRivalEngine(slot, kartIdx, rpm01, gain, dop, active, s_sfxEnabled);
    return 0;
}

static int l_sfx_set_levels(lua_State* L) {
    const float bgmGain = (float)luaL_optnumber(L, 1, 0.70);
    const float engGain = (float)luaL_optnumber(L, 2, 0.70);
    const float sfxGain = (float)luaL_optnumber(L, 3, 0.70);
    LolaAudio::setLevels(bgmGain, engGain, sfxGain);
    return 0;
}

static int l_sfx_set_engine_sample(lua_State* L) {
    const int kartIdx   = (int)luaL_checkinteger(L, 1);
    const int bandIdx   = (int)luaL_checkinteger(L, 2);
    const int wavId     = (int)luaL_checkinteger(L, 3) - 1;
    const float baseRpm = (float)luaL_optnumber(L, 4, 0.50);
    if (bandIdx < 1 || bandIdx > 4) return 0;   // kartIdx prueft setEngineSample (kMaxEngBanks)
    if (wavId < 0 || wavId >= MAX_LUA_WAVS || !s_wavs[wavId].used) return 0;
    const DecodedWav& w = s_wavs[wavId].wav;
    LolaAudio::setEngineSample(kartIdx, bandIdx, w.pcm, w.samples, w.rate, baseRpm);
    return 0;
}

// game.fast(...): Tabellen und Funktionen, die in jedem Bild gebraucht werden, in das interne SRAM legen
// (ein Zugriff ins PSRAM haelt den Prozessor rund 50-mal so lange auf). Rueckgabe: umgezogene KB.
// Der Speicher gehoert weiter der VM und wird mit ihr freigegeben, also spaetestens beim Verlassen.
// Gezaehlt wird nur DMA-faehiger Speicher: Der Rest des internen Speichers sieht frei aus, hilft aber weder
// WLAN noch Bildkopie. Bei zu wenig Reserve stuerzte der WLAN-Treiber ab (25.12.2026).
static constexpr size_t LUA_FAST_KEEP = 44u * 1024u;   // so viel bleibt fuer WLAN, Ton und Bildkopie frei
static size_t s_luaFastBytes = 0;

static void* moveToSram(void* block, size_t size) {
    // kleine Bloecke gehoeren dem Pool und bleiben, wo sie sind
    if (!block || size <= LUA_POOL_MAX || !esp_ptr_external_ram(block)) return block;
    if (heap_caps_get_free_size(MALLOC_CAP_INTERNAL | MALLOC_CAP_DMA) < size + LUA_FAST_KEEP) return block;
    void* fast = heap_caps_malloc(size, MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT);
    if (!fast) return block;
    memcpy(fast, block, size);
    free(block);
    s_luaFastBytes += size;
    return fast;
}

static int l_game_fast(lua_State* L) {
    s_luaFastBytes = 0;
    for (int i = 1; i <= lua_gettop(L); i++) lua_movefast(L, i, moveToSram);
    lua_pushnumber(L, s_luaFastBytes / 1024.0f);
    return 1;
}

static int l_game_time(lua_State* L)       { lua_pushnumber(L, (double)(millis() - s_startMs) / 1000.0); return 1; }
static int l_game_fps(lua_State* L)        { lua_pushnumber(L, (double)s_curFps); return 1; }
static int l_game_high_score(lua_State* L) { lua_pushinteger(L, s_highScore); return 1; }

static int l_game_save_score(lua_State* L) {
    waitRenderIdle();
    const int sc = (int)luaL_checkinteger(L, 1);
    if (sc > s_highScore) {
        s_highScore = sc;
        GameStorage_SaveHighScore(s_target.id, sc);
    }
    lua_pushinteger(L, s_highScore);
    return 1;
}

static int l_game_set_hud(lua_State* L) {
    const char* s = luaL_checkstring(L, 1);
    if (strncmp(s_hudStatus, s, sizeof(s_hudStatus) - 1) == 0) return 0;   // unveraendert: nicht neu zeichnen
    snprintf(s_hudStatus, sizeof(s_hudStatus), "%s", s);
    s_hudDirty = true;
    return 0;
}

//! game.keyboard_mode(-1 wie Lela OS | 0 aus | 1 an) -> true, wenn die Tab5-Tastatur steckt.
//! Gilt nur, solange das Spiel laeuft.
static int l_game_keyboard_mode(lua_State* L) {
    const int mode = (int)luaL_optinteger(L, 1, -1);
    if (mode < 0) Tab5Keyboard_ClearOverride();
    else          Tab5Keyboard_SetOverride(mode != 0);
    lua_pushboolean(L, Tab5Keyboard_IsConnected() ? 1 : 0);
    return 1;
}

// Gewuenschte Bildlage; angewendet im Timer (applyScreenTurn), nie mitten in einem Lua-Aufruf.
static int s_wantTurn = -1, s_haveTurn = -1;

//! game.screen_turn(-1 wie Lela OS | 0 automatisch | 1 normal | 2 gedreht), nur im Spiel.
static int l_game_screen_turn(lua_State* L) {
    s_wantTurn = (int)luaL_optinteger(L, 1, -1);
    return 0;
}

static void applyScreenTurn() {
    if (s_wantTurn == s_haveTurn) return;
    s_haveTurn = s_wantTurn;
    if (s_haveTurn < 0) DisplayOrientation_ClearOverride();
    else                DisplayOrientation_SetOverride(s_haveTurn == 1 ? DisplayTurn::Normal :
                                                       s_haveTurn == 2 ? DisplayTurn::Flipped : DisplayTurn::Auto);
}

static int l_game_exit(lua_State*) {
    s_exitRequested = true;
    return 0;
}

//! game.load_module(pfad [, einmal]) -> Modul; einmal = true: nicht fuer spaeter behalten
static int l_game_load_module(lua_State* L) {
    const bool once = lua_toboolean(L, 2);
    waitRenderIdle();
    const char* raw = luaL_checkstring(L, 1);
    if (!raw || !*raw) return luaL_error(L, "load_module: leeres Modul");
    char clean[192];
    size_t j = 0;
    for (size_t i = 0; raw[i] && j + 6 < sizeof(clean); i++) {
        char c = raw[i];
        if (c == '\\') c = '/';
        if (i == 0 && c == '/') continue;
        clean[j++] = c;
    }
    clean[j] = '\0';
    if (strstr(clean, "..") != nullptr || clean[0] == '\0') {
        return luaL_error(L, "load_module: ungueltiger Pfad '%s'", raw);
    }
    if (j < 4 || strcmp(clean + j - 4, ".lua") != 0) {
        strncat(clean, ".lua", sizeof(clean) - j - 1);
    }

    luaL_getsubtable(L, LUA_REGISTRYINDEX, "_lela_mod_cache");
    lua_getfield(L, -1, clean);
    if (!lua_isnil(L, -1)) {
        lua_remove(L, -2);
        return 1;
    }
    lua_pop(L, 1); // nil

    uint8_t* code = nullptr;
    size_t codeLen = 0;
    HangGuard_UiAlive();
    if (!GameStorage_ReadFile(s_target, clean, &code, &codeLen, 256u * 1024u)) {
        lua_pop(L, 1);
        return luaL_error(L, "load_module: '%s' nicht gefunden", clean);
    }
    HangGuard_UiAlive();
    const int rc = luaL_loadbuffer(L, (const char*)code, codeLen, clean);
    free(code);
    if (rc != LUA_OK) {
        return lua_error(L);
    }
    lua_droplocalnames(L, -1);   // spart rund 300 KB, siehe lfast.h
    lua_call(L, 0, 1);
    if (lua_isnil(L, -1)) {
        lua_pop(L, 1);
        lua_pushboolean(L, 1);
    }
    if (!once) {                       // einmal gebrauchter Code (Bauplaene einer Strecke) bleibt sonst fuer immer im Speicher
        lua_pushvalue(L, -1);
        lua_setfield(L, -3, clean);
    }
    lua_remove(L, -2);
    return 1;
}

static void makeLuaKvKey(const char* gameId, const char* key, char out[16]) {
    uint32_t h = 2166136261u;
    if (gameId) {
        for (const char* p = gameId; *p; p++) { h ^= (uint8_t)*p; h *= 16777619u; }
    }
    char clean[8];
    int ci = 0;
    if (key) {
        for (const char* p = key; *p && ci < 7; p++) {
            const char ch = *p;
            if ((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
                (ch >= '0' && ch <= '9') || ch == '_') {
                clean[ci++] = ch;
            }
        }
    }
    clean[ci] = '\0';
    snprintf(out, 16, "%06x_%s", (unsigned)(h & 0xFFFFFFu), clean[0] ? clean : "v");
}

static int l_game_load_kv(lua_State* L) {
    waitRenderIdle();
    const char* key = luaL_checkstring(L, 1);
    const int defVal = (int)luaL_optinteger(L, 2, 0);
    char nvsKey[16];
    makeLuaKvKey(s_target.id, key, nvsKey);
    Preferences p;
    int v = defVal;
    if (p.begin("lua_kv", true)) {
        v = p.getInt(nvsKey, defVal);
        p.end();
    }
    lua_pushinteger(L, v);
    return 1;
}

static int l_game_save_kv(lua_State* L) {
    waitRenderIdle();
    const char* key = luaL_checkstring(L, 1);
    const int val = (int)luaL_checkinteger(L, 2);
    char nvsKey[16];
    makeLuaKvKey(s_target.id, key, nvsKey);
    Preferences p;
    if (p.begin("lua_kv", false)) {
        p.putInt(nvsKey, val);
        p.end();
    }
    lua_pushinteger(L, val);
    return 1;
}

// ==============================================================================
// Lua Bindings: imu.* (Lenkrad, Kipp-Bremse & Back-Tap-Erkennung)
// ==============================================================================
struct LuaImuState {
    bool     cal          = false;
    bool     filterInit   = false;
    float    g0[3]        = { -0.70710678f, 0.0f, -0.70710678f };
    float    uBack[3]     = {  0.70710678f, 0.0f, -0.70710678f };
    float    lpAcc[3]     = { 0.0f,  0.0f,   0.0f };
    float    prevAcc[3]   = { 0.0f,  0.0f,   0.0f };
    float    tapThreshG   = 0.42f;
    uint32_t lastTapMs    = 0;
    uint32_t recenterAtMs = 0;
};
static LuaImuState s_imu;

static void calibrateLuaImu(bool forceLiveRecenter = false) {
    s_imu.cal = false;
    s_imu.filterInit = false;
    s_imu.tapThreshG = 0.42f;

    // Nur Klopf-Schwelle uebernehmen; niemals AirMouse-Lenkachse (apx/apy/apz) einlesen!
    Preferences p;
    if (p.begin("lela_remote", true)) {
        const float tt = p.getFloat("tapTh", 0.42f);
        if (isfinite(tt)) s_imu.tapThreshG = constrain(tt, 0.28f, 0.90f);
        p.end();
    }

    if (!M5.Imu.isEnabled()) return;

    bool saved = false;
    GameImuCal::load(s_imu.g0, saved);
    if (forceLiveRecenter) {
        GameImuCal::sampleAverageG(s_imu.g0, 14, 3);
    } else if (!saved) {
        // Ohne gespeicherte Kalibrierung: Neigung vorne/hinten mitteln, aber seitliche Kippung (Y) auf 0 erzwingen!
        float avg[3] = { s_imu.g0[0], 0.0f, s_imu.g0[2] };
        if (GameImuCal::sampleAverageG(avg, 10, 2)) {
            avg[1] = 0.0f;
            GameImuCal::normalize3(avg);
            s_imu.g0[0] = avg[0];
            s_imu.g0[1] = avg[1];
            s_imu.g0[2] = avg[2];
        }
    }

    GameImuCal::buildBasis(s_imu.g0, s_imu.uBack);

    float ax = 0, ay = 0, az = 0;
    M5.Imu.update();
    M5.Imu.getAccelData(&ax, &ay, &az);
    DisplayOrientation_ImuToScreen(&ax, &ay);
    s_imu.lpAcc[0] = ax; s_imu.lpAcc[1] = ay; s_imu.lpAcc[2] = az;
    s_imu.prevAcc[0] = ax; s_imu.prevAcc[1] = ay; s_imu.prevAcc[2] = az;
    s_imu.filterInit = true;
    s_imu.cal = true;
}

static int l_imu_available(lua_State* L) {
    lua_pushboolean(L, M5.Imu.isEnabled() ? 1 : 0);
    return 1;
}

static int l_imu_calibrate(lua_State* L) {
    // calibrate(true): der Spieler hat selbst genullt, die jetzige Haltung gilt statt der gespeicherten
    calibrateLuaImu(lua_toboolean(L, 1));
    lua_pushboolean(L, s_imu.cal ? 1 : 0);
    return 1;
}

static int l_imu_read(lua_State* L) {
    if (!M5.Imu.isEnabled()) {
        lua_pushnumber(L, 0.0);
        lua_pushnumber(L, 0.0);
        lua_pushboolean(L, 0);
        return 3;
    }
    if (s_imu.recenterAtMs != 0 && (int32_t)(millis() - s_imu.recenterAtMs) >= 0) {
        s_imu.recenterAtMs = 0;
        calibrateLuaImu(true);
        snprintf(s_hudStatus, sizeof(s_hudStatus), "IMU auf aktuelle Haltung zentriert!");
        s_hudDirty = true;
    }
    if (!s_imu.cal) calibrateLuaImu(false);

    float ax = 0, ay = 0, az = 0, gx = 0, gy = 0, gz = 0;
    M5.Imu.update();
    M5.Imu.getAccelData(&ax, &ay, &az);
    DisplayOrientation_ImuToScreen(&ax, &ay);
    M5.Imu.getGyroData(&gx, &gy, &gz);

    if (!s_imu.filterInit) {
        s_imu.filterInit = true;
        s_imu.lpAcc[0] = ax; s_imu.lpAcc[1] = ay; s_imu.lpAcc[2] = az;
        s_imu.prevAcc[0] = ax; s_imu.prevAcc[1] = ay; s_imu.prevAcc[2] = az;
    }
    s_imu.lpAcc[0] += 0.18f * (ax - s_imu.lpAcc[0]);
    s_imu.lpAcc[1] += 0.18f * (ay - s_imu.lpAcc[1]);
    s_imu.lpAcc[2] += 0.18f * (az - s_imu.lpAcc[2]);

    float steer = 0.0f;
    float pitchBack = 0.0f;
    GameImuCal::evalTilt(s_imu.lpAcc[0], s_imu.lpAcc[1], s_imu.lpAcc[2],
                         s_imu.g0, s_imu.uBack, steer, pitchBack);

    const float hx = ax - s_imu.prevAcc[0];
    const float hy = ay - s_imu.prevAcc[1];
    const float hz = az - s_imu.prevAcc[2];
    const float jerk = sqrtf(hx * hx + hy * hy + hz * hz);
    const float wMag = sqrtf(gx * gx + gy * gy + gz * gz);
    s_imu.prevAcc[0] = ax; s_imu.prevAcc[1] = ay; s_imu.prevAcc[2] = az;

    bool tapEdge = false;
    const uint32_t nowMs = millis();
    if (jerk > s_imu.tapThreshG && jerk < 2.5f && wMag < 140.0f && (nowMs - s_imu.lastTapMs) > 340u) {
        s_imu.lastTapMs = nowMs;
        tapEdge = true;
    }

    lua_pushnumber(L, steer);
    lua_pushnumber(L, pitchBack);
    lua_pushboolean(L, tapEdge ? 1 : 0);
    return 3;
}

// ==============================================================================
// Lua Bindings: net.* (WLAN UDP Multiplayer)
// ==============================================================================
static WiFiUDP  s_netUdp;
static bool     s_netOpen = false;
static uint16_t s_netPort = 0;

static void netCloseInternal() {
    if (s_netOpen) {
        s_netUdp.stop();
        s_netOpen = false;
        s_netPort = 0;
    }
}

static int l_net_open(lua_State* L) {
    const int port = (int)luaL_optinteger(L, 1, 42110);
    netCloseInternal();
    if (WiFi.status() != WL_CONNECTED || port <= 0 || port > 65535) {
        lua_pushboolean(L, 0);
        return 1;
    }
    if (s_netUdp.begin((uint16_t)port)) {
        s_netOpen = true;
        s_netPort = (uint16_t)port;
        lua_pushboolean(L, 1);
    } else {
        lua_pushboolean(L, 0);
    }
    return 1;
}

static int l_net_close(lua_State*) {
    netCloseInternal();
    return 0;
}

static int l_net_send(lua_State* L) {
    if (!s_netOpen || WiFi.status() != WL_CONNECTED) {
        lua_pushboolean(L, 0);
        return 1;
    }
    const char* ipStr = luaL_checkstring(L, 1);
    const int port = (int)luaL_checkinteger(L, 2);
    size_t len = 0;
    const char* data = luaL_checklstring(L, 3, &len);
    if (!ipStr || !data || len == 0 || port <= 0 || port > 65535) {
        lua_pushboolean(L, 0);
        return 1;
    }
    IPAddress dst;
    if (strcmp(ipStr, "broadcast") == 0) {
        dst = WiFi.broadcastIP();
        if (dst == IPAddress(0, 0, 0, 0)) dst = IPAddress(255, 255, 255, 255);
    } else if (!dst.fromString(ipStr)) {
        lua_pushboolean(L, 0);
        return 1;
    }
    if (!s_netUdp.beginPacket(dst, (uint16_t)port)) {
        lua_pushboolean(L, 0);
        return 1;
    }
    s_netUdp.write((const uint8_t*)data, len);
    const int ok = s_netUdp.endPacket();
    lua_pushboolean(L, ok ? 1 : 0);
    return 1;
}

static int l_net_recv(lua_State* L) {
    if (!s_netOpen) { lua_pushnil(L); return 1; }
    const int sz = s_netUdp.parsePacket();
    if (sz <= 0) { lua_pushnil(L); return 1; }
    char buf[512];
    const int maxRd = (sz < (int)sizeof(buf)) ? sz : (int)sizeof(buf);
    const int rd = s_netUdp.read((uint8_t*)buf, (size_t)maxRd);
    if (sz > maxRd) s_netUdp.clear();
    if (rd <= 0) { lua_pushnil(L); return 1; }
    const IPAddress rip = s_netUdp.remoteIP();
    char ipBuf[24];
    snprintf(ipBuf, sizeof(ipBuf), "%u.%u.%u.%u", rip[0], rip[1], rip[2], rip[3]);
    lua_pushlstring(L, buf, (size_t)rd);
    lua_pushstring(L, ipBuf);
    lua_pushinteger(L, (lua_Integer)s_netUdp.remotePort());
    return 3;
}

static int l_net_local_ip(lua_State* L) {
    if (WiFi.status() == WL_CONNECTED) {
        const IPAddress ip = WiFi.localIP();
        char ipBuf[24];
        snprintf(ipBuf, sizeof(ipBuf), "%u.%u.%u.%u", ip[0], ip[1], ip[2], ip[3]);
        lua_pushstring(L, ipBuf);
    } else {
        lua_pushstring(L, "");
    }
    return 1;
}

static int l_net_device_name(lua_State* L) {
    lua_pushstring(L, "Tab5");
    return 1;
}

static int l_lua_print(lua_State* L) {
    const int n = lua_gettop(L);
    Serial.printf("[Lua:%s] ", s_target.id);
    for (int i = 1; i <= n; i++) {
        size_t len = 0;
        const char* s = luaL_tolstring(L, i, &len);
        if (i > 1) Serial.print('\t');
        if (s) Serial.print(s);
        lua_pop(L, 1);
    }
    Serial.println();
    return 0;
}

static void registerLuaApi(lua_State* L) {
    static const luaL_Reg gfxLib[] = {
        { "width",          l_gfx_width },
        { "height",         l_gfx_height },
        { "rgb",            l_gfx_rgb },
        { "begin_ui",       l_gfx_begin_ui },
        { "clear",          l_gfx_clear },
        { "gradient",       l_gfx_gradient },
        { "rect",           l_gfx_rect },
        { "rect_outline",   l_gfx_rect_outline },
        { "rect_alpha",     l_gfx_rect_alpha },
        { "circle",         l_gfx_circle },
        { "line",           l_gfx_line },
        { "text",           l_gfx_text },
        { "text_width",     l_gfx_text_width },
        { "load_sprite",    l_gfx_load_sprite },
        { "free_sprite",    l_gfx_free_sprite },
        { "set_filter",     l_gfx_set_filter },
        { "save_screenshot", l_gfx_save_screenshot },
        { "builtin_sprite", l_gfx_builtin_sprite },
        { "sprite",         l_gfx_sprite },
        { "sprite_3d",      l_gfx_sprite_3d },
        { "sprite_size",    l_gfx_sprite_size },
        { "recolor_paint",  l_gfx_recolor_paint },
        { "cut",            l_gfx_cut },
        { "stamp",          l_gfx_stamp },
        { "road_seg",       l_gfx_road_seg },
        { "bg_scroll",      l_gfx_bg_scroll },
        { "font",           l_gfx_font },
        { "ftext",          l_gfx_ftext },
        { "ftext_width",    l_gfx_ftext_width },
        { "round",          l_gfx_round },
        { "sprite_smooth",  l_gfx_sprite },      // in Tab5-Aufloesung bringt weiches Skalieren nichts
        { nullptr, nullptr }
    };
    luaL_newlib(L, gfxLib); lua_setglobal(L, "gfx");

    static const luaL_Reg inLib[] = {
        { "left",           l_in_left },
        { "right",          l_in_right },
        { "up",             l_in_up },
        { "down",           l_in_down },
        { "jump",           l_in_jump },
        { "action",         l_in_action },
        { "jump_pressed",    l_in_jump_pressed },
        { "action_pressed",  l_in_action_pressed },
        { "drift",           l_in_drift },
        { "drift_pressed",   l_in_drift_pressed },
        { "drift_released",  l_in_drift_released },
        { "brake",           l_in_brake },
        { "item",            l_in_item },
        { "item_pressed",    l_in_item_pressed },
        { "source",          l_in_source },
        { "steer_axis",      l_in_steer_axis },
        { "has_gamepad",     l_in_has_gamepad },
        { "back_pressed",    l_in_back_pressed },
        { "confirm_pressed", l_in_confirm_pressed },
        { "start_pressed",   l_in_start_pressed },
        { "touches",         l_in_touches },
        { "key",            l_in_key },
        { nullptr, nullptr }
    };
    luaL_newlib(L, inLib); lua_setglobal(L, "input");

    static const luaL_Reg sfxLib[] = {
        { "play",     l_sfx_play },
        { "bgm",      l_sfx_bgm },
        { "bgm_load", l_sfx_bgm_load },
        { "bgm_tempo", l_sfx_bgm_tempo },
        { "tone",     l_sfx_tone },
        { "load_wav", l_sfx_load_wav },
        { "play_wav", l_sfx_play_wav },
        { "stop",       l_sfx_stop },
        { "engine",     l_sfx_engine },
        { "engine_rival", l_sfx_engine_rival },
        { "set_levels", l_sfx_set_levels },
        { "set_engine_sample", l_sfx_set_engine_sample },
        { nullptr, nullptr }
    };
    luaL_newlib(L, sfxLib); lua_setglobal(L, "sfx");

    static const luaL_Reg gameLib[] = {
        { "time",       l_game_time },
        { "fast",       l_game_fast },
        { "fps",        l_game_fps },
        { "high_score", l_game_high_score },
        { "save_score", l_game_save_score },
        { "load_kv",    l_game_load_kv },
        { "save_kv",    l_game_save_kv },
        { "set_hud",     l_game_set_hud },
        { "exit",        l_game_exit },
        { "keyboard_mode", l_game_keyboard_mode },
        { "screen_turn",  l_game_screen_turn },
        { "load_module", l_game_load_module },
        { nullptr, nullptr }
    };
    luaL_newlib(L, gameLib); lua_setglobal(L, "game");

    static const luaL_Reg imuLib[] = {
        { "available", l_imu_available },
        { "calibrate", l_imu_calibrate },
        { "read",      l_imu_read },
        { nullptr, nullptr }
    };
    luaL_newlib(L, imuLib); lua_setglobal(L, "imu");

    static const luaL_Reg r3dLib[] = {
        { "clear",          l_r3d_clear },
        { "finalize",       l_r3d_finalize },
        { "gen_tex",        l_r3d_gen_tex },
        { "load_tex",       l_r3d_load_tex },
        { "set_tex_scroll", l_r3d_set_tex_scroll },
        { "add_tri",        l_r3d_add_tri },
        { "add_quad",       l_r3d_add_quad },
        { "add_quad_tex",    l_r3d_add_quad_tex },
        { "add_quad_sprite", l_r3d_add_quad_sprite },
        { "swap_quad_sprite", l_r3d_swap_quad_sprite },
        { "add_box",         l_r3d_add_box },
        { "add_box_tex",    l_r3d_add_box_tex },
        { "add_prop",       l_r3d_add_prop },
        { "render",         l_r3d_render },
        { "sprite",         l_r3d_sprite },
        { "project",        l_r3d_project },
        { "stats",          l_r3d_stats },
        { "set_fog",        l_r3d_set_fog },
        { "set_res",          l_r3d_set_res },
        { "max_res",          l_r3d_max_res },
        { "set_sky_pano",     l_r3d_set_sky_pano },
        { "set_dist_scale",   l_r3d_set_dist_scale },
        { "set_track_spline", l_r3d_set_track_spline },
        { "eval_track",       l_r3d_eval_track },
        { "set_pipeline",     l_r3d_set_pipeline },
        { "get_pipeline",     l_r3d_get_pipeline },
        { nullptr, nullptr }
    };
    luaL_newlib(L, r3dLib); LuaR3dMesh::registerInto(L); lua_setglobal(L, "r3d");

    static const luaL_Reg netLib[] = {
        { "open",        l_net_open },
        { "close",       l_net_close },
        { "send",        l_net_send },
        { "recv",        l_net_recv },
        { "local_ip",    l_net_local_ip },
        { "device_name", l_net_device_name },
        { nullptr, nullptr }
    };
    luaL_newlib(L, netLib); lua_setglobal(L, "net");

    lua_pushcfunction(L, l_lua_print);
    lua_setglobal(L, "print");
}

// ==============================================================================
// Touch-Pad Drawing & Input Collection
// ==============================================================================
static inline bool hitPad(const PadRect& r, int tx, int ty) {
    const int pad = 12;
    return tx >= r.x - pad && tx <= r.x + r.w + pad && ty >= r.y - pad && ty <= r.y + r.h + pad;
}

static void drawPad(const PadRect& r, const char* lbl, uint16_t col, bool active) {
    const int bx = sxMap(r.x >> 1);
    const int by = syMap((r.y - HUD_H) >> 1);
    const int bw = swMap(r.x >> 1, r.w >> 1);
    const int bh = shMap((r.y - HUD_H) >> 1, r.h >> 1);
    const uint8_t alpha = active ? 225 : 140;
    const uint16_t rim = active ? GameGfx::c565(255, 255, 255) : GameGfx::c565(203, 213, 225);
    const int sc = (strlen(lbl) == 1) ? textPixScale(2) : textPixScale(1);
    const int tw = GameGfx::measureText(lbl, sc);
    const int tx = bx + (bw - tw) / 2;
    const int ty = by + (bh - 7 * sc) / 2;
    if (LuaRenderer3D::isUnifiedActive()) {
        LuaRenderer3D::pushOverlayRectAlpha(bx, by, bw, bh, col, alpha);
        LuaRenderer3D::pushOverlayRect(bx, by, bw, 1, rim);
        LuaRenderer3D::pushOverlayRect(bx, by + bh - 1, bw, 1, rim);
        LuaRenderer3D::pushOverlayRect(bx, by, 1, bh, rim);
        LuaRenderer3D::pushOverlayRect(bx + bw - 1, by, 1, bh, rim);
        LuaRenderer3D::pushOverlayText(tx, ty, lbl, GameGfx::c565(255, 255, 255), sc, false);
    } else {
        prepareCpuFbWrite();
        GameGfx::blendRect(s_activeFb, s_fbW, s_fbH, bx, by, bw, bh, col, alpha);
        GameGfx::fillRect32(s_activeFb, s_fbW, s_fbH, bx, by, bw, 1, rim);
        GameGfx::fillRect32(s_activeFb, s_fbW, s_fbH, bx, by + bh - 1, bw, 1, rim);
        GameGfx::fillRect32(s_activeFb, s_fbW, s_fbH, bx, by, 1, bh, rim);
        GameGfx::fillRect32(s_activeFb, s_fbW, s_fbH, bx + bw - 1, by, 1, bh, rim);
        GameGfx::drawText(s_activeFb, s_fbW, s_fbH, tx, ty, lbl, GameGfx::c565(255, 255, 255), sc);
    }
}

static void drawVirtualControls() {
    if (!s_activeFb) return;
    if (s_ctrlScheme == CtrlScheme::Platformer) {
        drawPad(kPlatL, "<", GameGfx::c565(15, 23, 42),  s_inLeft);
        drawPad(kPlatR, ">", GameGfx::c565(15, 23, 42),  s_inRight);
        drawPad(kPlatA, "A", GameGfx::c565(234, 88, 12), s_inAction);
        drawPad(kPlatB, "SPRUNG", GameGfx::c565(2, 132, 199), s_inJump);
    } else if (s_ctrlScheme == CtrlScheme::Dpad) {
        drawPad(kDpadL, "<", GameGfx::c565(15, 23, 42), s_inLeft);
        drawPad(kDpadR, ">", GameGfx::c565(15, 23, 42), s_inRight);
        drawPad(kDpadU, "^", GameGfx::c565(15, 23, 42), s_inUp);
        drawPad(kDpadD, "v", GameGfx::c565(15, 23, 42), s_inDown);
        drawPad(kPlatA, "A", GameGfx::c565(234, 88, 12), s_inAction);
        drawPad(kPlatB, "B", GameGfx::c565(2, 132, 199), s_inJump);
    }
}

static void applyTouchPoint(int16_t tx, int16_t ty) {
    if (ty < HUD_H) return;
    if (s_touchCount < 5) {
        s_touches[s_touchCount++] = { (int16_t)(tx >> 1), (int16_t)((ty - HUD_H) >> 1) };
    }
    if (s_ctrlScheme == CtrlScheme::Platformer) {
        if (hitPad(kPlatL, tx, ty)) s_inLeft = true;
        if (hitPad(kPlatR, tx, ty)) s_inRight = true;
        if (hitPad(kPlatA, tx, ty)) s_inAction = true;
        if (hitPad(kPlatB, tx, ty)) s_inJump = true;
    } else if (s_ctrlScheme == CtrlScheme::Dpad) {
        if (hitPad(kDpadL, tx, ty)) s_inLeft = true;
        if (hitPad(kDpadR, tx, ty)) s_inRight = true;
        if (hitPad(kDpadU, tx, ty)) s_inUp = true;
        if (hitPad(kDpadD, tx, ty)) s_inDown = true;
        if (hitPad(kPlatA, tx, ty)) s_inAction = true;
        if (hitPad(kPlatB, tx, ty)) s_inJump = true;
    } else if (s_ctrlScheme == CtrlScheme::Tap) {
        s_inJump = true;
        s_inAction = true;
    }
}

static bool kbHeld(KbAction action) {
    if (s_kbTap & (1u << action)) return true;
    for (uint8_t key : kKbKeys[action]) if (key && Tab5Keyboard_IsDown(key)) return true;
    return false;
}

static void collectInput() {
    s_inLeft   = kbHeld(KB_LEFT);
    s_inRight  = kbHeld(KB_RIGHT);
    s_inUp     = kbHeld(KB_UP);
    s_inDown   = kbHeld(KB_DOWN);
    s_inJump   = kbHeld(KB_JUMP);
    s_inAction = kbHeld(KB_ACTION);
    const bool kbUp = s_inUp;
    s_touchCount = 0;

    s_inBrake = s_inDown;
    const bool kbActive = s_inLeft || s_inRight || s_inUp || s_inDown || s_inJump || s_inAction;
    if (kbActive) s_inSource = (uint8_t)LelaInputSource::Keyboard;

    const int tc = M5.Touch.getCount();
    for (int i = 0; i < tc; i++) {
        const auto d = M5.Touch.getDetail(i);
        if (d.isPressed()) applyTouchPoint((int16_t)d.x, (int16_t)d.y);
    }
    // Den Tipp hat schon der Touch-Chip gemeldet: sonst kaeme er nach dem Loslassen ein zweites Mal
    if (s_touchCount > 0) s_lvTouchLatched = false;
    if (s_touchCount == 0 && (s_lvTouchDown || s_lvTouchLatched)) {
        s_lvTouchLatched = false;
        applyTouchPoint(s_lvTouchX, s_lvTouchY);
    }
    if (s_touchCount > 0) s_inSource = (uint8_t)LelaInputSource::Touch;

    // "Hoch" ist in Huepfspielen Springen, im Kart aber nicht Driften
    s_inDrift      = s_inJump;
    s_inJump       = s_inJump || kbUp;
    s_inItem       = s_inAction;
    s_edgeJump     = (s_inJump && !s_prevJump) || (s_kbTap & ((1u << KB_JUMP) | (1u << KB_UP)));
    s_edgeAction   = (s_inAction && !s_prevAction) || (s_kbTap & (1u << KB_ACTION));
    s_edgeDrift    = (s_inDrift && !s_prevDrift) || (s_kbTap & (1u << KB_JUMP));
    s_edgeDriftRel = (!s_inDrift && s_prevDrift);
    s_edgeItem     = s_edgeAction;
    s_edgeBack     = (s_kbTap & (1u << KB_BACK)) != 0;
    s_prevJump     = s_inJump;
    s_prevAction   = s_inAction;
    s_prevDrift    = s_inDrift;
    s_prevItem     = s_inItem;
    s_kbTap        = 0;
    s_edgeStart    = s_startPulse;
    s_startPulse   = false;
}

static void freeAssetsAndVm() {
    LuaRenderer3D::cancelUnifiedFrame();
    LuaRenderer3D::waitIdle(); // laufendes Pipeline-Bild liest noch Sprites/Texturen
    netCloseInternal();
    luaWatchdogStop();
    if (s_L) {
        lua_close(s_L);
        s_L = nullptr;
    }
    luaPoolReset();
    freeTexFiles();
    s_luaMemUsed = 0;
    s_pendingShotName[0] = '\0';
    // Vor dem ersten Spielstart gibt es die Tabelle noch nicht (build() ruft
    // zuerst onExit()).
    for (int i = 0; s_sprites && i < MAX_LUA_SPRITES; i++) {
        if (s_sprites[i].used && s_sprites[i].kind == BuiltinKind::None) {
            GameMedia_FreePng(s_sprites[i].png);
        }
        s_sprites[i] = SpriteSlot();
    }
    GameUiKit::release();
    LolaAudio::clearCustomBgm();
    if (s_bgmWav.used) { GameMedia_FreeWav(s_bgmWav.wav); s_bgmWav = WavSlot(); }
    GameBgm8_Free(s_bgm8);
    LolaAudio::clearEngineSamples();
    for (int i = 0; s_wavs && i < MAX_LUA_WAVS; i++) {
        if (s_wavs[i].used) GameMedia_FreeWav(s_wavs[i].wav);
        s_wavs[i] = WavSlot();
    }
    LuaRenderer3D::release();
    s_imu = LuaImuState();
}

static bool loadAndBootLua() {
    waitRenderIdle();
    dropPendingPresent();
    freeAssetsAndVm();
    freeSramFb();
    s_activeFb = nullptr;
    s_running = false;
    s_exitRequested = false;
    s_startPulse = false;
    s_edgeStart = false;
    s_lvTouchDown = s_lvTouchLatched = false;
    s_lvTouchX = s_lvTouchY = 0;
    s_hudStatus[0] = '\0';
    s_hudDirty = true;

    if (!s_hasTarget) {
        showErrorOverlay("Kein Spiel gewählt", "Bitte wähle zuerst ein Spiel im Launcher.");
        return false;
    }

    if (strcmp(s_target.controls, "dpad") == 0)      s_ctrlScheme = CtrlScheme::Dpad;
    else if (strcmp(s_target.controls, "tap") == 0)  s_ctrlScheme = CtrlScheme::Tap;
    else if (strcmp(s_target.controls, "none") == 0) s_ctrlScheme = CtrlScheme::None;
    else                                             s_ctrlScheme = CtrlScheme::Platformer;

    s_highScore = GameStorage_LoadHighScore(s_target.id);

    uint8_t* code = nullptr;
    size_t codeLen = 0;
    if (!GameStorage_ReadFile(s_target, "main.lua", &code, &codeLen, 512u * 1024u)) {
        showErrorOverlay("Datei fehlt", "main.lua konnte nicht geladen werden.");
        return false;
    }

    // Die Lua-Funktionen greifen ohne weitere Pruefung auf die Sprite-Tabelle zu:
    // ohne sie startet das Spiel nicht.
    if (!GameMem_Ensure(s_sprites, MAX_LUA_SPRITES) || !GameMem_Ensure(s_wavs, MAX_LUA_WAVS)) {
        free(code);
        showErrorOverlay("Speicherfehler", "Sprite-Tabelle konnte nicht angelegt werden.");
        return false;
    }

    SdReadCache::begin();   // bis freeRunBuffers()
    s_L = lua_newstate(luaAllocPsram, nullptr);
    if (!s_L) {
        free(code);
        showErrorOverlay("Speicherfehler", "Lua-VM konnte nicht angelegt werden.");
        return false;
    }

    // Nur sichere Standard-Bibliotheken oeffnen
    luaL_requiref(s_L, LUA_GNAME, luaopen_base, 1); lua_pop(s_L, 1);
    lua_pushnil(s_L); lua_setglobal(s_L, "dofile");
    lua_pushnil(s_L); lua_setglobal(s_L, "loadfile");
    luaL_requiref(s_L, LUA_MATHLIBNAME, luaopen_math, 1);   lua_pop(s_L, 1);
    luaL_requiref(s_L, LUA_STRLIBNAME,  luaopen_string, 1); lua_pop(s_L, 1);
    luaL_requiref(s_L, LUA_TABLIBNAME,  luaopen_table, 1);  lua_pop(s_L, 1);
    luaL_requiref(s_L, LUA_UTF8LIBNAME, luaopen_utf8, 1);   lua_pop(s_L, 1);
    luaL_requiref(s_L, LUA_COLIBNAME,   luaopen_coroutine, 1); lua_pop(s_L, 1);

    // Speicherbereinigung in vielen winzigen Schritten. Mit den Vorgaben von Lua raeumt ein einziger
    // Schritt den halben Speicher auf: das waren Aussetzer von 200 bis 280 ms mitten im Rennen.
    // Pause 116: frueh anfangen, damit nie die Notbereinigung an LUA_MEM_LIMIT zuschlaegt.
    lua_gc(s_L, LUA_GCINC, 116, 4, 9);

    registerLuaApi(s_L);
    luaWatchdogStart();

    const int loadRc = luaL_loadbuffer(s_L, (const char*)code, codeLen, "main.lua");
    free(code);
    if (loadRc != LUA_OK) {
        char err[260];
        snprintf(err, sizeof(err), "%s", lua_tostring(s_L, -1) ? lua_tostring(s_L, -1) : "Syntaxfehler");
        lua_pop(s_L, 1);
        showErrorOverlay("Lua-Syntaxfehler", err);
        return false;
    }

    lua_droplocalnames(s_L, -1);
    if (timedPcall(0) != LUA_OK) {
        char err[260];
        snprintf(err, sizeof(err), "%s", lua_tostring(s_L, -1) ? lua_tostring(s_L, -1) : "Startfehler");
        lua_pop(s_L, 1);
        showErrorOverlay("Lua-Startfehler", err);
        return false;
    }

    s_startMs = millis();
    s_lastTickUs = micros();
    s_waitClearFrames = 2;
    s_fpsWinStartMs = 0;
    s_fpsFrames = 0;
    s_perfFrames = 0;
    s_curFps = 0.0f;

    const uint32_t initMs = millis();
    if (!callLuaGlobal("on_init", 0)) return false;
    s_running = true;
    Serial.printf("[LuaGame] Gestartet: '%s' (%s, %u KB Lua-RAM, geladen in %u ms)\n",
                  s_target.id, s_target.controls, (unsigned)(s_luaMemUsed / 1024), (unsigned)(millis() - initMs));
    return true;
}

static void closeErrorOverlay() {
    if (s_errCard && lv_obj_is_valid(s_errCard)) {
        lv_obj_del_async(s_errCard);
    }
    s_errCard = nullptr;
}

static void showErrorOverlay(const char* title, const char* msg) {
    waitRenderIdle();
    setPlayReserved(false);
    closeErrorOverlay();
    if (!s_scr) return;
    const UiColors& c = UiTheme::c();

    s_errCard = lv_obj_create(s_scr);
    lv_obj_set_size(s_errCard, 720, 310);
    lv_obj_center(s_errCard);
    lv_obj_set_style_bg_color(s_errCard, c.side, 0);
    lv_obj_set_style_bg_opa(s_errCard, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(s_errCard, c.danger, 0);
    lv_obj_set_style_border_width(s_errCard, 3, 0);
    lv_obj_set_style_radius(s_errCard, 22, 0);
    lv_obj_set_style_pad_all(s_errCard, 22, 0);
    lv_obj_clear_flag(s_errCard, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* ttl = lv_label_create(s_errCard);
    lv_label_set_text(ttl, title);
    lv_obj_set_style_text_font(ttl, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(ttl, c.danger, 0);
    lv_obj_align(ttl, LV_ALIGN_TOP_LEFT, 0, 0);

    lv_obj_t* body = lv_label_create(s_errCard);
    lv_label_set_text(body, msg);
    lv_obj_set_width(body, 668);
    lv_label_set_long_mode(body, LV_LABEL_LONG_WRAP);
    lv_obj_set_style_text_font(body, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(body, c.text, 0);
    lv_obj_align(body, LV_ALIGN_TOP_LEFT, 0, 44);

    lv_obj_t* bRetry = lv_btn_create(s_errCard);
    lv_obj_set_size(bRetry, 200, 48);
    lv_obj_align(bRetry, LV_ALIGN_BOTTOM_RIGHT, 0, 0);
    lv_obj_set_style_radius(bRetry, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(bRetry, c.primary, 0);
    lv_obj_set_style_shadow_width(bRetry, 0, 0);
    lv_obj_t* lr = lv_label_create(bRetry);
    lv_label_set_text(lr, LV_SYMBOL_REFRESH " Neu laden");
    lv_obj_set_style_text_font(lr, &lv_font_montserrat_16, 0);
    lv_obj_center(lr);
    lv_obj_add_event_cb(bRetry, [](lv_event_t*) {
        closeErrorOverlay();
        loadAndBootLua();
    }, LV_EVENT_CLICKED, nullptr);

    lv_obj_t* bBack = lv_btn_create(s_errCard);
    lv_obj_set_size(bBack, 230, 48);
    lv_obj_align(bBack, LV_ALIGN_BOTTOM_LEFT, 0, 0);
    lv_obj_set_style_radius(bBack, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(bBack, c.surface2, 0);
    lv_obj_set_style_shadow_width(bBack, 0, 0);
    lv_obj_t* lb = lv_label_create(bBack);
    lv_label_set_text(lb, LV_SYMBOL_LEFT " Zum Launcher");
    lv_obj_set_style_text_font(lb, &lv_font_montserrat_16, 0);
    lv_obj_center(lb);
    lv_obj_add_event_cb(bBack, [](lv_event_t*) {
        gui.switchScreen(SCREEN_GAME_LAUNCHER, LV_SCR_LOAD_ANIM_NONE);
    }, LV_EVENT_CLICKED, nullptr);
}

// ==============================================================================
// Ruckler-Protokoll: haelt jedes einzelne Bild fest. Mittelwerte ([LuaPerf]) zeigen
// Mikroruckler nicht, deshalb hier Verteilung und die schlimmsten Bilder ([LuaSpike]).
// ==============================================================================
struct FrameRec {
    uint32_t dt;      // Abstand zum vorigen Bild
    uint32_t gap;     // davon ausserhalb des Spiels (LVGL, andere Aufgaben)
    uint32_t aud;     // Tonausgabe vor dem Spielschritt
    uint32_t upd;     // on_update
    uint32_t draw;    // on_draw
    uint32_t show;    // Warten auf Rasterung und PPA
    uint32_t eng;     // Motorklang berechnen (irgendwo im Bild)
    int32_t  memKb;   // Aenderung des Lua-Speichers
};
static constexpr int kSpikeFrames = 256;
static FrameRec* s_recs      = nullptr;
static int       s_recCount  = 0;
static FrameRec  s_rec       = {};
static uint32_t  s_recT0     = 0;   // Beginn des laufenden Bildes
static uint32_t  s_recEnd    = 0;   // Ende des vorigen Bildes
static uint32_t  s_recMem    = 0;
static uint32_t  s_recLogMs  = 0;

static void spikeReport() {
    if (!s_recs || s_recCount < 30 || !Serial || Serial.availableForWrite() < 160) return;
    uint32_t* const sorted = reinterpret_cast<uint32_t*>(s_recs + kSpikeFrames);   // liegt hinter den Messwerten
    const int n = s_recCount;
    int jumps = 0;   // Bilder, die mehr als 12 ms vom vorigen abweichen: das sieht man
    for (int i = 0; i < n; i++) {
        sorted[i] = s_recs[i].dt;
        if (i && abs((int32_t)(s_recs[i].dt - s_recs[i - 1].dt)) > 12000) jumps++;
    }
    const unsigned gaps = (unsigned)LolaAudio::takeUnderruns();
    if (jumps == 0 && gaps == 0) return;   // alles ruhig: nichts melden
    std::sort(sorted, sorted + n);
    Serial.printf("[LuaSpike] n=%d dt p50=%.1f p90=%.1f p99=%.1f max=%.1f ms, spruenge=%d, tonluecken=%u, lua=%u KB\n", n,
                  sorted[n / 2] / 1000.0f, sorted[n * 9 / 10] / 1000.0f, sorted[n * 99 / 100] / 1000.0f,
                  sorted[n - 1] / 1000.0f, jumps, gaps, (unsigned)(s_luaMemUsed / 1024));
    for (int k = 0; k < 4 && k < n; k++) {
        int w = 0;
        for (int i = 1; i < n; i++) if (s_recs[i].dt > s_recs[w].dt) w = i;
        const FrameRec& f = s_recs[w];
        Serial.printf("[LuaSpike]  #%d dt=%.1f gap=%.1f aud=%.1f upd=%.1f draw=%.1f show=%.1f eng=%.1f mem=%+dKB\n", w,
                      f.dt / 1000.0f, f.gap / 1000.0f, f.aud / 1000.0f, f.upd / 1000.0f, f.draw / 1000.0f,
                      f.show / 1000.0f, f.eng / 1000.0f, (int)f.memKb);
        s_recs[w].dt = 0;
    }
}

//! Schliesst das laufende Bild ab und beginnt das naechste. Aufruf ganz am Anfang des Takts.
static void spikeFrameBegin(uint32_t now) {
    if (!s_recs) s_recs = (FrameRec*)heap_caps_malloc(kSpikeFrames * (sizeof(FrameRec) + sizeof(uint32_t)), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (s_recs && s_recT0 != 0 && s_recCount < kSpikeFrames) {
        s_rec.dt    = now - s_recT0;
        s_rec.gap   = now - s_recEnd;
        s_rec.memKb = ((int32_t)s_luaMemUsed - (int32_t)s_recMem) / 1024;
        s_rec.eng   = LolaAudio::takeEngineUs();
        s_recs[s_recCount++] = s_rec;
    }
    s_rec = FrameRec{};
    s_recT0 = now;
    s_recMem = (uint32_t)s_luaMemUsed;
    if (millis() - s_recLogMs >= 6000) {
        spikeReport();
        s_recLogMs = millis();
        s_recCount = 0;
        s_recT0 = 0;   // das Bild mit der Ausgabe selbst zaehlt nicht
    }
}

//! Gibt alles zurueck, was nur ein laufendes Spiel braucht (Sprite-Tabelle, Messpuffer).
static void freeRunBuffers() {
    SdReadCache::end();
    if (s_sprites) { heap_caps_free(s_sprites); s_sprites = nullptr; }
    if (s_wavs)    { heap_caps_free(s_wavs);    s_wavs = nullptr; }
    if (s_recs)    { heap_caps_free(s_recs);    s_recs = nullptr; }
    s_recCount = 0;
    s_recT0 = 0;
}

static void recordPerf(uint32_t updUs, uint32_t renderUs, uint32_t syncUs, uint32_t ppaUs, uint32_t totalUs) {
    const uint32_t nowMs = millis();
    if (s_fpsWinStartMs == 0) {
        s_fpsWinStartMs = nowMs;
        s_lastPerfLogMs = nowMs;
    }
    s_fpsFrames++;
    s_perfFrames++;
    s_sumUpdUs    += updUs;
    s_sumRenderUs += renderUs;
    s_sumSyncUs   += syncUs;
    s_sumPpaUs    += ppaUs;
    s_sumTotalUs  += totalUs;
    LuaRenderer3D::PerfBreakdown pb = {};
    LuaRenderer3D::getPerfBreakdown(pb);
    s_sum3dUs    += pb.total3dUs;
    s_sumP1Us    += pb.phase1Us;
    s_sumRastUs  += pb.rasterUs;
    s_sumOvUs    += pb.ovUs;
    s_sumCopyUs  += pb.fbCopyUs;
    s_sumWait0Us += pb.waitCore0Us;
    s_sumSprUs   += pb.spriteUs;
    s_sumSprCnt  += pb.spriteCalls;

    const uint32_t win = nowMs - s_fpsWinStartMs;
    if (win >= 1000) {
        s_curFps = (float)s_fpsFrames * 1000.0f / (float)win;
        s_fpsFrames = 0;
        s_fpsWinStartMs = nowMs;
        // Nur bei neuem Wert: jedes Setzen zeichnet die Kopfzeile neu
        static int s_shownFps = -1;
        const int fpsNow = (int)lrintf(s_curFps);
        if (fpsNow != s_shownFps) {
            s_shownFps = fpsNow;
            s_fpsDirty = true;   // Beschriftung setzt der naechste Takt (siehe refreshHudWhileIdle)
        }
    }
    if (nowMs - s_lastPerfLogMs >= 2000 && s_perfFrames > 0) {
        const float n = (float)s_perfFrames;
        int q3d = 0, t3d = 0;
        LuaRenderer3D::getStats(q3d, t3d);
        const float rendMs = (float)s_sumRenderUs / (1000.0f * n);
        const float m3dMs  = (float)s_sum3dUs     / (1000.0f * n);
        const float sprMs  = (float)s_sumSprUs    / (1000.0f * n);
        const float hudMs  = (float)s_sumBlendUs  / (1000.0f * n);
        float luaMs = rendMs - m3dMs - sprMs - hudMs;
        if (luaMs < 0.0f) luaMs = 0.0f;
        if (Serial && Serial.availableForWrite() >= 160) {
            Serial.printf("[LuaPerf] fps=%.1f res=%d pipe=%d fb=%c sram=%d dma=%d total=%.1fms (upd=%.1f p1=%.1f rast=%.1f ov=%.1f copy=%.1f w0=%.1f spr=%.1f/%lu sync=%.1f ppa=%.1f) tris=%d\n",
                          s_curFps, pb.resMode, LuaRenderer3D::pipelineEnabled() ? 1 : 0, pb.fbInternal ? 'S' : 'P', pb.sramOk, pb.dmaOk,
                          (float)s_sumTotalUs / (1000.0f * n),
                          (float)s_sumUpdUs   / (1000.0f * n),
                          (float)s_sumP1Us    / (1000.0f * n),
                          (float)s_sumRastUs  / (1000.0f * n),
                          (float)s_sumOvUs    / (1000.0f * n),
                          (float)s_sumCopyUs  / (1000.0f * n),
                          (float)s_sumWait0Us / (1000.0f * n),
                          sprMs, (unsigned long)(s_sumSprCnt / s_perfFrames),
                          (float)s_sumSyncUs  / (1000.0f * n),
                          (float)s_sumPpaUs   / (1000.0f * n), t3d);
        }
        s_sumUpdUs = s_sumRenderUs = s_sumSyncUs = s_sumPpaUs = s_sumTotalUs = 0;
        s_sumBlendUs = s_sum3dUs = s_sumP1Us = s_sumRastUs = s_sumOvUs = s_sumCopyUs = s_sumWait0Us = s_sumSprUs = s_sumSprCnt = 0;
        s_perfFrames = 0;
        s_lastPerfLogMs = nowMs;
    }
}

//! Haelt fest, wie ein fertiger Framebuffer beschrieben wurde: per DMA (Cache ist dann
//! veraltet) oder per CPU (Cache muss vor der PPA-Ausgabe zurueckgeschrieben werden).
static void markFbWritten(int idx, uint16_t* fb, size_t usedBytes, bool allDma) {
    if (allDma) {
        s_fbCpuDirty[idx] = false;
        s_fbDmaWritten[idx] = true;
    } else {
        esp_cache_msync(fb, usedBytes, ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_TYPE_DATA);
        s_fbCpuDirty[idx] = false;
        s_fbDmaWritten[idx] = false;
    }
}

//! Zeichnet geaenderte LVGL-Teile (Kopfzeile) sofort. Aufruf nur in der Luecke, in der die PPA ruht:
//! laeuft sie, muesste der Panel-Zugriff bis zu 43 ms auf sie warten - bei jeder Aenderung ein Ruckler.
static void refreshHudWhileIdle() {
    lv_disp_t* disp = lv_disp_get_default();
    if (disp && disp->inv_p > 0) lv_refr_now(disp);
}

//! Pipeline-Takt (Bild N+1 ist aufgenommen):
//!  1. Bild N fertigstellen (Kern 1 rastert die restlichen Baender mit),
//!  2. warten, bis die PPA den Puffer von Bild N+1 nicht mehr liest,
//!  3. Bild N+1 an Kern 0 uebergeben (kehrt sofort zurueck),
//!  4. Bild N ausgeben und Puffer tauschen.
//! Lua und Phase 1 des naechsten Takts laufen dann parallel zur Rasterung von N+1.
static void presentPipelined(uint32_t t0, uint32_t tUpd) {
    bool prevDma = false;
    const bool prevReady = LuaRenderer3D::finishPipeline(prevDma) && s_pend.valid;
    const uint32_t tRend = micros();
    if (prevReady) {
        const int prevIdx = (s_pend.fb == s_bufs[1]) ? 1 : 0;
        const size_t usedBytes = (((size_t)s_pend.w * (size_t)s_pend.h * sizeof(uint16_t)) + 63u) & ~63u;
        markFbWritten(prevIdx, s_pend.fb, usedBytes, prevDma);
    }
    const uint32_t tSync = micros();

    waitPpaIdle();
    refreshHudWhileIdle();
    PendingPresent cur;
    cur.valid  = LuaRenderer3D::kickUnifiedFrame();
    cur.fb     = s_activeFb;
    cur.w      = s_fbW;
    cur.h      = s_fbH;
    cur.scaleX = s_ppaScaleX;
    cur.scaleY = s_ppaScaleY;

    if (prevReady) {
        int ppaX = 0, ppaY = 0;
        DisplayOrientation_PpaPos(0, HUD_H, SCREEN_W, PLAY_H, &ppaX, &ppaY);
        s_ppa->pushImageSRM(ppaX, ppaY, 0, 0, 0, s_pend.scaleX, s_pend.scaleY, s_pend.w, s_pend.h, s_pend.fb);
    }
    s_pend = cur;
    const uint32_t tPpa = micros();

    s_curBuf = (uint8_t)(1u - s_curBuf);
    s_buf = s_bufs[s_curBuf];

    // Ohne fertiges Vorbild (erster Takt) zaehlt der Takt nicht als angezeigtes Bild
    if (prevReady) recordPerf(tUpd - t0, tRend - tUpd, tSync - tRend, tPpa - tSync, tPpa - t0);
}

static void luaTimerCb(lv_timer_t*) {
    if (!s_scr || !s_buf) return;
    applyScreenTurn();
    if (s_exitRequested) {
        s_exitRequested = false;
        gui.switchScreen(SCREEN_GAME_LAUNCHER, LV_SCR_LOAD_ANIM_NONE);
        return;
    }

    if (s_fpsDirty && s_lblFps) {
        s_fpsDirty = false;
        lv_label_set_text_fmt(s_lblFps, "%d FPS", (int)lrintf(s_curFps));
    }
    if (s_hudDirty && s_lblStatus) {
        s_hudDirty = false;
        lv_label_set_text(s_lblStatus, s_hudStatus);
    }

    if (!s_running || !s_L) {
        setPlayReserved(false);
        return;
    }

    if (DiagRemote_IsShotActive()) {
        waitPpaIdle();
        return;
    }

    spikeFrameBegin(micros());
    const uint32_t tAud = micros();
    LolaAudio::update(true, s_sfxEnabled);
    s_rec.aud = micros() - tAud;

    if (s_waitClearFrames > 0) {
        s_waitClearFrames--;
        s_lastTickUs = 0;
        return;
    }
    setPlayReserved(true);

    const uint32_t nowUs = micros();
    float dt = (s_lastTickUs == 0) ? 0.016f : ((float)(nowUs - s_lastTickUs) * 1e-6f);
    s_lastTickUs = nowUs;
    if (dt > 0.25f) dt = 0.25f;
    if (dt < 0.001f) dt = 0.001f;

    const uint32_t t0 = micros();
    collectInput();

    lua_pushnumber(s_L, (double)dt);
    if (!callLuaGlobal("on_update", 1)) return;
    if (s_exitRequested) return;

    const uint32_t tUpd = micros();
    if (s_resMode3d >= 6) {
        applyResModeTab5(s_resMode3d);
    } else {
        s_activeFb  = s_buf;
        s_fbW       = BUF_W;
        s_fbH       = BUF_H;
        s_ppaScaleX = 2.0f;
        s_ppaScaleY = 2.0f;
    }
    if (!s_activeFb) return;
    LuaRenderer3D::cancelUnifiedFrame();
    s_uiFrame = false;
    if (!callLuaGlobal("on_draw", 0)) {
        LuaRenderer3D::cancelUnifiedFrame();
        return;
    }
    drawVirtualControls();
    const uint32_t tDraw = micros();
    s_rec.upd  = tUpd - t0;
    s_rec.draw = tDraw - tUpd;

    // Pipeline-Takt: nur fuer Unified-Bilder im PSRAM-Doppelpuffer (fuer Screenshot synchron flushen)
    const bool wantShot = (s_pendingShotName[0] != '\0');
    const bool unified = LuaRenderer3D::isUnifiedActive();
    // Menuebilder laufen nicht durch die Pipeline: sie sind schnell genug, und jeder Tipp soll sofort zu sehen sein
    if (!wantShot && unified && !s_uiFrame && LuaRenderer3D::pipelineEnabled() && s_bufs[1] && s_activeFb == s_buf &&
        esp_ptr_external_ram(s_activeFb)) {
        presentPipelined(t0, tUpd);
        s_recEnd = micros();
        s_rec.show = s_recEnd - tDraw;
        return;
    }
    if (s_pend.valid || LuaRenderer3D::pipelineInFlight()) {
        // Wechsel auf den synchronen Pfad: ein noch offenes Pipeline-Bild wird verworfen
        LuaRenderer3D::waitIdle();
        dropPendingPresent();
    }

    bool allDma = false;
    if (unified) {
        LuaRenderer3D::flushUnifiedFrame(allDma);
    }
    if (wantShot && s_activeFb && s_fbW > 0 && s_fbH > 0) {
        char fname[64];
        snprintf(fname, sizeof(fname), "%s", s_pendingShotName);
        s_pendingShotName[0] = '\0';
        const uint32_t rowBytes = (((uint32_t)s_fbW * 3u) + 3u) & ~3u;
        const uint32_t imgBytes = rowBytes * (uint32_t)s_fbH;
        const size_t fileBytes  = 54u + (size_t)imgBytes;
        uint8_t* bmp = (uint8_t*)heap_caps_malloc(fileBytes, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
        if (!bmp) bmp = (uint8_t*)malloc(fileBytes);
        if (bmp) {
            memset(bmp, 0, 54u);
            bmp[0] = 'B'; bmp[1] = 'M';
            bmp[2] = fileBytes & 0xFF; bmp[3] = (fileBytes >> 8) & 0xFF;
            bmp[4] = (fileBytes >> 16) & 0xFF; bmp[5] = (fileBytes >> 24) & 0xFF;
            bmp[10] = 54;
            bmp[14] = 40;
            bmp[18] = s_fbW & 0xFF; bmp[19] = (s_fbW >> 8) & 0xFF;
            bmp[22] = s_fbH & 0xFF; bmp[23] = (s_fbH >> 8) & 0xFF;
            bmp[26] = 1; bmp[28] = 24;
            bmp[34] = imgBytes & 0xFF; bmp[35] = (imgBytes >> 8) & 0xFF;
            bmp[36] = (imgBytes >> 16) & 0xFF; bmp[37] = (imgBytes >> 24) & 0xFF;
            uint8_t* dst = bmp + 54;
            for (int y = s_fbH - 1; y >= 0; y--) {
                const uint16_t* src = s_activeFb + (size_t)y * (size_t)s_fbW;
                uint8_t* drow = dst + (size_t)(s_fbH - 1 - y) * rowBytes;
                for (int x = 0; x < s_fbW; x++) {
                    const uint16_t c = src[x];
                    drow[x * 3 + 0] = (uint8_t)((c & 31) * 255 / 31);
                    drow[x * 3 + 1] = (uint8_t)(((c >> 5) & 63) * 255 / 63);
                    drow[x * 3 + 2] = (uint8_t)(((c >> 11) & 31) * 255 / 31);
                }
            }
            char rel[80];
            snprintf(rel, sizeof(rel), "screenshots/%s", fname);
            const bool ok = GameStorage_WriteGameFile(s_target.id, rel, bmp, fileBytes, false);
            free(bmp);
            Serial.printf("[LuaGame] Screenshot %s: %s (%u Bytes)\n", ok ? "gespeichert" : "FEHLER", rel, (unsigned)fileBytes);
        }
    }
    const uint32_t tRend = micros();

    const size_t usedBytes = (((size_t)s_fbW * (size_t)s_fbH * sizeof(uint16_t)) + 63u) & ~63u;
    if (esp_ptr_external_ram(s_activeFb)) {
        const int curIdx = (s_activeFb == s_bufs[1]) ? 1 : 0;
        markFbWritten(curIdx, s_activeFb, usedBytes, allDma);
    }
    const uint32_t tSync = micros();
    waitPpaIdle();
    refreshHudWhileIdle();
    int ppaX = 0, ppaY = 0;
    DisplayOrientation_PpaPos(0, HUD_H, SCREEN_W, PLAY_H, &ppaX, &ppaY);
    s_ppa->pushImageSRM(ppaX, ppaY, 0, 0, 0, s_ppaScaleX, s_ppaScaleY, s_fbW, s_fbH, s_activeFb);
    const uint32_t tPpa = micros();

    if (s_activeFb == s_buf) {
        s_curBuf = (uint8_t)(1u - s_curBuf);
        if (s_bufs[s_curBuf]) s_buf = s_bufs[s_curBuf];
        else waitPpaIdle();
    }

    recordPerf(tUpd - t0, tRend - tUpd, tSync - tRend, tPpa - tSync, tPpa - t0);
    s_recEnd = micros();
    s_rec.show = s_recEnd - tDraw;
}

// Jeder Tastendruck der Tab5-Tastatur; gehaltene Tasten fragt kbHeld() ab.
static bool onHwLuaKey(uint8_t, uint8_t hidKey, const char* utf8) {
    if (!s_scr) return false;
    if (utf8 && *utf8) {
        snprintf(s_lastKeyName, sizeof(s_lastKeyName), "%s", hidKey == 0x2C ? "space" : utf8);
        s_lastKeyUntilMs = millis() + 240;
    }
    for (uint8_t a = 0; a < KB_COUNT; a++) {
        for (uint8_t key : kKbKeys[a]) if (key == hidKey) s_kbTap |= (uint16_t)(1u << a);
    }
    if (s_kbTap & (1u << KB_START)) s_startPulse = true;
    return true;
}

// PPASrm merkt sich die Drehung des Displays beim Anlegen.
static void createPpa() {
    s_ppa = new lgfx::PPASrm(&M5.Display, true, false);
    if (s_ppa) s_ppa->setByteSwap(false);
}

} // namespace

void ViewLuaGame::setTarget(const GameEntry& entry) {
    s_target = entry;
    s_hasTarget = true;
}

void ViewLuaGame::waitIdle() {
    waitRenderIdle();
}

void ViewLuaGame::waitPanelIdle() {
    waitPpaIdle();
}

void ViewLuaGame::onDisplayTurned() {
    s_imu.filterInit = false;   // die Achsen haben ihr Vorzeichen gewechselt
    if (!s_ppa) return;
    waitRenderIdle();
    delete s_ppa;
    createPpa();
}

void ViewLuaGame::onExit() {
    Tab5Keyboard_SetRemoteCallback(nullptr);
    Tab5Keyboard_SetGameMode(false);
    Tab5Keyboard_ClearOverride();
    waitRenderIdle();
    dropPendingPresent();
    setPlayReserved(false);
    LolaAudio::stopAll();
    s_running = false;
    s_kbTap = 0;
    if (s_timer) {
        lv_timer_del(s_timer);
        s_timer = nullptr;
    }
    freeAssetsAndVm();
    LolaAudio::release();
    freeRunBuffers();
    freeSramFb();
    s_activeFb = nullptr;
    if (s_ppa) {
        delete s_ppa;
        s_ppa = nullptr;
    }
    s_wantTurn = -1;
    applyScreenTurn();   // zurueck zur Einstellung von Lela OS
    for (int i = 0; i < 2; i++) {
        if (s_bufs[i]) {
            heap_caps_free(s_bufs[i]);
            s_bufs[i] = nullptr;
        }
    }
    s_buf = nullptr;
    s_curBuf = 0;
    s_bufAllocBytes = 0;
    s_scr = nullptr;
    s_lvTouchDown = s_lvTouchLatched = false;
    s_lvTouchX = s_lvTouchY = 0;
    s_lblTitle = s_lblStatus = s_lblFps = nullptr;
    s_btnMute = s_lblMute = nullptr;
    s_errCard = nullptr;
    s_lastTickUs = 0;
    s_startPulse = false;
    s_edgeStart = false;
}

lv_obj_t* ViewLuaGame::build() {
    onExit();
    LolaAudio::init();

    const size_t bytes = (size_t)BUF_W * BUF_H * sizeof(uint16_t);
    for (int i = 0; i < 2; i++) {
        s_bufs[i] = (uint16_t*)lgfx::heap_alloc_ppa(bytes, &s_bufAllocBytes);
    }
    s_curBuf = 0;
    s_buf = s_bufs[0];
    s_fbCpuDirty[0]   = false;
    s_fbCpuDirty[1]   = false;
    s_fbDmaWritten[0] = false;
    s_fbDmaWritten[1] = false;
    s_activeFb = s_buf;
    s_fbW = BUF_W;
    s_fbH = BUF_H;
    s_ppaScaleX = 2.0f;
    s_ppaScaleY = 2.0f;
    createPpa();

    s_scr = lv_obj_create(nullptr);
    lv_obj_set_size(s_scr, SCREEN_W, SCREEN_H);
    lv_obj_set_style_bg_color(s_scr, lv_color_hex(0x0F172A), 0);
    lv_obj_set_style_bg_opa(s_scr, LV_OPA_COVER, 0);
    lv_obj_clear_flag(s_scr, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_event_cb(s_scr, [](lv_event_t* ev) {
        const lv_event_code_t code = lv_event_get_code(ev);
        if (code == LV_EVENT_PRESSED || code == LV_EVENT_PRESSING) {
            lv_indev_t* indev = lv_indev_get_act();
            if (indev) {
                lv_point_t pt = { 0, 0 };
                lv_indev_get_point(indev, &pt);
                s_lvTouchX = pt.x;
                s_lvTouchY = pt.y;
                s_lvTouchDown = true;
                if (code == LV_EVENT_PRESSED) s_lvTouchLatched = true;
            }
        } else if (code == LV_EVENT_RELEASED || code == LV_EVENT_PRESS_LOST) {
            s_lvTouchDown = false;
        }
    }, LV_EVENT_ALL, nullptr);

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

    s_lblTitle = lv_label_create(hud);
    lv_label_set_text(s_lblTitle, s_hasTarget ? s_target.title : "Lua Spiel");
    lv_obj_set_style_text_font(s_lblTitle, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_lblTitle, lv_color_white(), 0);
    lv_obj_align(s_lblTitle, LV_ALIGN_LEFT_MID, 0, 0);

    s_lblStatus = lv_label_create(hud);
    lv_label_set_text(s_lblStatus, "");
    lv_obj_set_width(s_lblStatus, 460);
    lv_label_set_long_mode(s_lblStatus, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_font(s_lblStatus, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_lblStatus, lv_color_hex(0xFACC15), 0);
    lv_obj_align(s_lblStatus, LV_ALIGN_LEFT_MID, 236, 0);

    s_lblFps = lv_label_create(hud);
    lv_label_set_text(s_lblFps, "-- FPS");
    lv_obj_set_style_text_font(s_lblFps, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(s_lblFps, lv_color_hex(0x4ADE80), 0);
    lv_obj_align(s_lblFps, LV_ALIGN_RIGHT_MID, M5.Imu.isEnabled() ? -472 : -388, 0);

    {
        lv_obj_t* bMenu = lv_btn_create(hud);
        lv_obj_set_size(bMenu, 84, 44);
        lv_obj_align(bMenu, LV_ALIGN_RIGHT_MID, M5.Imu.isEnabled() ? -376 : -292, 0);
        lv_obj_set_style_radius(bMenu, 12, 0);
        lv_obj_set_style_bg_color(bMenu, lv_color_hex(0x1E293B), 0);
        lv_obj_set_style_border_color(bMenu, lv_color_hex(0xFACC15), 0);
        lv_obj_set_style_border_width(bMenu, 1, 0);
        lv_obj_set_style_shadow_width(bMenu, 0, 0);
        lv_obj_set_ext_click_area(bMenu, 10);
        lv_obj_t* lm = lv_label_create(bMenu);
        lv_label_set_text(lm, "Menue");
        lv_obj_set_style_text_font(lm, &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(lm, lv_color_hex(0xFACC15), 0);
        lv_obj_center(lm);
        lv_obj_add_event_cb(bMenu, [](lv_event_t*) {
            LolaAudio::play(LolaAudio::SfxId::Click, s_sfxEnabled);
            s_startPulse = true;
        }, LV_EVENT_CLICKED, nullptr);
    }

    if (M5.Imu.isEnabled()) {
        lv_obj_t* bImu = lv_btn_create(hud);
        lv_obj_set_size(bImu, 74, 44);
        lv_obj_align(bImu, LV_ALIGN_RIGHT_MID, -292, 0);
        lv_obj_set_style_radius(bImu, 12, 0);
        lv_obj_set_style_bg_color(bImu, lv_color_hex(0x1E293B), 0);
        lv_obj_set_style_border_color(bImu, lv_color_hex(0x38BDF8), 0);
        lv_obj_set_style_border_width(bImu, 1, 0);
        lv_obj_set_style_shadow_width(bImu, 0, 0);
        lv_obj_set_ext_click_area(bImu, 10);
        lv_obj_t* li = lv_label_create(bImu);
        lv_label_set_text(li, "IMU 0");
        lv_obj_set_style_text_font(li, &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(li, lv_color_hex(0x38BDF8), 0);
        lv_obj_center(li);
        lv_obj_add_event_cb(bImu, [](lv_event_t*) {
            LolaAudio::play(LolaAudio::SfxId::Click, s_sfxEnabled);
            s_imu.recenterAtMs = millis() + 200u;
            snprintf(s_hudStatus, sizeof(s_hudStatus), "IMU wird zentriert...");
            s_hudDirty = true;
        }, LV_EVENT_CLICKED, nullptr);
    }

    s_btnMute = lv_btn_create(hud);
    lv_obj_set_size(s_btnMute, 56, 44);
    lv_obj_align(s_btnMute, LV_ALIGN_RIGHT_MID, -226, 0);
    lv_obj_set_style_radius(s_btnMute, 12, 0);
    lv_obj_set_style_bg_color(s_btnMute, lv_color_hex(0x1E293B), 0);
    lv_obj_set_style_shadow_width(s_btnMute, 0, 0);
    lv_obj_set_ext_click_area(s_btnMute, 12);
    s_lblMute = lv_label_create(s_btnMute);
    lv_label_set_text(s_lblMute, s_sfxEnabled ? LV_SYMBOL_VOLUME_MAX : LV_SYMBOL_MUTE);
    lv_obj_set_style_text_color(s_lblMute, lv_color_white(), 0);
    lv_obj_center(s_lblMute);
    lv_obj_add_event_cb(s_btnMute, [](lv_event_t*) {
        s_sfxEnabled = !s_sfxEnabled;
        if (s_lblMute) lv_label_set_text(s_lblMute, s_sfxEnabled ? LV_SYMBOL_VOLUME_MAX : LV_SYMBOL_MUTE);
        LolaAudio::setEnabled(s_sfxEnabled && s_running);
    }, LV_EVENT_CLICKED, nullptr);

    lv_obj_t* bReload = lv_btn_create(hud);
    lv_obj_set_size(bReload, 56, 44);
    lv_obj_align(bReload, LV_ALIGN_RIGHT_MID, -160, 0);
    lv_obj_set_style_radius(bReload, 12, 0);
    lv_obj_set_style_bg_color(bReload, lv_color_hex(0x1E293B), 0);
    lv_obj_set_style_shadow_width(bReload, 0, 0);
    lv_obj_set_ext_click_area(bReload, 12);
    lv_obj_t* lr = lv_label_create(bReload);
    lv_label_set_text(lr, LV_SYMBOL_REFRESH);
    lv_obj_set_style_text_color(lr, lv_color_white(), 0);
    lv_obj_center(lr);
    lv_obj_add_event_cb(bReload, [](lv_event_t*) {
        closeErrorOverlay();
        loadAndBootLua();
    }, LV_EVENT_CLICKED, nullptr);

    lv_obj_t* bBack = lv_btn_create(hud);
    lv_obj_set_size(bBack, 148, 44);
    lv_obj_align(bBack, LV_ALIGN_RIGHT_MID, 0, 0);
    lv_obj_set_style_radius(bBack, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(bBack, lv_color_hex(0x334155), 0);
    lv_obj_set_style_shadow_width(bBack, 0, 0);
    lv_obj_set_ext_click_area(bBack, 12);
    lv_obj_t* lb = lv_label_create(bBack);
    lv_label_set_text(lb, LV_SYMBOL_LEFT "  Spiele");
    lv_obj_set_style_text_font(lb, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(lb, lv_color_white(), 0);
    lv_obj_center(lb);
    lv_obj_add_event_cb(bBack, [](lv_event_t*) {
        LolaAudio::play(LolaAudio::SfxId::Click, s_sfxEnabled);
        gui.switchScreen(SCREEN_GAME_LAUNCHER, LV_SCR_LOAD_ANIM_NONE);
    }, LV_EVENT_CLICKED, nullptr);

    Tab5Keyboard_SetRemoteCallback(onHwLuaKey);
    Tab5Keyboard_SetGameMode(true);
    loadAndBootLua();
    s_timer = lv_timer_create(luaTimerCb, 4, nullptr);
    return s_scr;
}
