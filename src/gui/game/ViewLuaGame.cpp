#pragma GCC optimize ("O2")
#include "ViewLuaGame.h"
#include "GameMediaDecode.h"
#include "GamePixelFont.h"
#include "LuaRenderer3D.h"
#include "LolaGameAssets.h"
#include "LolaGameAudio.h"
#include "BootAssets.h"
#include "GuiManager.h"
#include "LVGL_Driver.h"
#include "SharedData.h"
#include "UiTheme.h"
#include "Tab5Keyboard.h"
#include "DiagRemote.h"

#include <M5Unified.h>
#include <LGFX_PPA.hpp>
#include <Preferences.h>
#include <esp_cache.h>
#include <esp_heap_caps.h>
#include <lua.hpp>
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

static constexpr size_t LUA_MEM_LIMIT   = 4u * 1024u * 1024u;
static constexpr int    MAX_LUA_SPRITES = 256;
static constexpr int    MAX_LUA_WAVS    = 16;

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
static uint16_t*     s_buf            = nullptr;
static size_t        s_bufAllocBytes  = 0;
static lgfx::PPASrm* s_ppa            = nullptr;
static lv_timer_t*   s_timer          = nullptr;
static bool          s_playReserved   = false;
static uint8_t       s_waitClearFrames = 0;

// Lua VM
static lua_State*    s_L              = nullptr;
static size_t        s_luaMemUsed     = 0;
static int           s_luaHookTicks   = 0;
static bool          s_running        = false;
static bool          s_sfxEnabled     = true;
static uint32_t      s_startMs        = 0;
static uint32_t      s_lastTickMs     = 0;
static int           s_highScore      = 0;
static char          s_hudStatus[80]  = "";
static bool          s_hudDirty       = false;
static bool          s_exitRequested  = false;

static SpriteSlot    s_sprites[MAX_LUA_SPRITES];
static WavSlot       s_wavs[MAX_LUA_WAVS];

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
static bool s_prevJump = false, s_prevAction = false;
static bool s_edgeJump = false, s_edgeAction = false;

static uint32_t s_kbL = 0, s_kbR = 0, s_kbU = 0, s_kbD = 0;
static bool s_kbJumpEdge = false, s_kbActEdge = false;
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
static uint16_t s_perfFrames    = 0;
static uint32_t s_lastPerfLogMs = 0;

static void showErrorOverlay(const char* title, const char* msg);

static void waitPpaIdle() {
    if (!s_ppa) return;
    const uint32_t dl = millis() + 80;
    while (!s_ppa->available() && (int32_t)(millis() - dl) < 0) {
        delayMicroseconds(100);
    }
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
static void* luaAllocPsram(void*, void* ptr, size_t osize, size_t nsize) {
    const size_t prev = ptr ? osize : 0;
    if (nsize == 0) {
        if (ptr) {
            if (s_luaMemUsed >= prev) s_luaMemUsed -= prev;
            else s_luaMemUsed = 0;
            free(ptr);
        }
        return nullptr;
    }
    if (s_luaMemUsed - prev + nsize > LUA_MEM_LIMIT) {
        return nullptr;
    }
    void* p = ptr ? heap_caps_realloc(ptr, nsize, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT)
                  : heap_caps_malloc(nsize, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (!p) p = realloc(ptr, nsize);
    if (p) s_luaMemUsed = s_luaMemUsed - prev + nsize;
    return p;
}

static void luaWatchdogHook(lua_State* L, lua_Debug*) {
    if (++s_luaHookTicks > 18) {
        luaL_error(L, "Zeitlimit (900k Instruktionen/Frame) ueberschritten");
    }
}

static bool callLuaGlobal(const char* fnName, int nargs) {
    if (!s_L) return false;
    lua_getglobal(s_L, fnName);
    if (!lua_isfunction(s_L, -1)) {
        lua_pop(s_L, 1 + nargs);
        return true; // Optionale Callback-Funktion darf fehlen
    }
    if (nargs > 0) lua_insert(s_L, -(nargs + 1));
    s_luaHookTicks = 0;
    if (lua_pcall(s_L, nargs, 0, 0) != LUA_OK) {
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
    const int x1 = (bx0 + sw > BUF_W) ? BUF_W : (bx0 + sw);
    const int y1 = (by0 + sh > BUF_H) ? BUF_H : (by0 + sh);
    if (x0 >= x1 || y0 >= y1) return;

    const int step = (int)(65536.0f / scale);
    int curY = (y0 - by0) * step;
    for (int dy = y0; dy < y1; dy++, curY += step) {
        const int sy = curY >> 16;
        if ((unsigned)sy >= (unsigned)spr.h) continue;
        const uint8_t* srcRow = spr.pixels + sy * spr.w;
        uint16_t* dstRow = s_buf + dy * BUF_W;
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
    const int x1 = (bx0 + sw > BUF_W) ? BUF_W : (bx0 + sw);
    const int y1 = (by0 + sh > BUF_H) ? BUF_H : (by0 + sh);
    if (x0 >= x1 || y0 >= y1) return;

    const int step = (int)(65536.0f / scale);
    int curY = (y0 - by0) * step;
    for (int dy = y0; dy < y1; dy++, curY += step) {
        const int sy = curY >> 16;
        if ((unsigned)sy >= (unsigned)h) continue;
        uint16_t* dstRow = s_buf + dy * BUF_W;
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

    const int x0 = (bx0 < 0) ? 0 : bx0;
    const int y0 = (by0 < 0) ? 0 : by0;
    const int x1 = (bx0 + sw > BUF_W) ? BUF_W : (bx0 + sw);
    const int y1 = (by0 + sh > BUF_H) ? BUF_H : (by0 + sh);
    if (x0 >= x1 || y0 >= y1) return;

    const int step = (int)(65536.0f / scale);
    int curY = (y0 - by0) * step;
    for (int dy = y0; dy < y1; dy++, curY += step) {
        const int sy = curY >> 16;
        if ((unsigned)sy >= (unsigned)png.h) continue;
        uint16_t* dstRow = s_buf + dy * BUF_W;
        const uint16_t* rgbRow = png.rgb + sy * png.w;
        const uint8_t*  alpRow = png.alpha + sy * png.w;
        int curX = (x0 - bx0) * step;
        for (int dx = x0; dx < x1; dx++, curX += step) {
            int sx = curX >> 16;
            if ((unsigned)sx >= (unsigned)png.w) continue;
            if (flipX) sx = png.w - 1 - sx;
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

static int l_gfx_clear(lua_State* L) {
    const uint16_t col = (uint16_t)luaL_optinteger(L, 1, 0);
    GameGfx::fillRect32(s_buf, BUF_W, BUF_H, 0, 0, BUF_W, BUF_H, col);
    return 0;
}

static int l_gfx_gradient(lua_State* L) {
    const int r1 = (int)luaL_checkinteger(L, 1), g1 = (int)luaL_checkinteger(L, 2), b1 = (int)luaL_checkinteger(L, 3);
    const int r2 = (int)luaL_checkinteger(L, 4), g2 = (int)luaL_checkinteger(L, 5), b2 = (int)luaL_checkinteger(L, 6);
    int y0 = (int)luaL_optinteger(L, 7, 0);
    int y1 = (int)luaL_optinteger(L, 8, BUF_H);
    if (y0 < 0) y0 = 0;
    if (y1 > BUF_H) y1 = BUF_H;
    const int totalH = y1 - y0;
    if (totalH <= 0) return 0;
    static constexpr int BANDS = 24;
    for (int i = 0; i < BANDS; i++) {
        const int by0 = y0 + (i * totalH) / BANDS;
        const int by1 = y0 + ((i + 1) * totalH) / BANDS;
        if (by1 <= by0) continue;
        const uint8_t rr = (uint8_t)(r1 + (r2 - r1) * i / (BANDS - 1));
        const uint8_t gg = (uint8_t)(g1 + (g2 - g1) * i / (BANDS - 1));
        const uint8_t bb = (uint8_t)(b1 + (b2 - b1) * i / (BANDS - 1));
        GameGfx::fillRect32(s_buf, BUF_W, BUF_H, 0, by0, BUF_W, by1 - by0, GameGfx::c565(rr, gg, bb));
    }
    return 0;
}

static int l_gfx_rect(lua_State* L) {
    const int x = (int)luaL_checknumber(L, 1), y = (int)luaL_checknumber(L, 2);
    const int w = (int)luaL_checknumber(L, 3), h = (int)luaL_checknumber(L, 4);
    const uint16_t col = (uint16_t)luaL_checkinteger(L, 5);
    GameGfx::fillRect32(s_buf, BUF_W, BUF_H, x, y, w, h, col);
    return 0;
}

static int l_gfx_rect_outline(lua_State* L) {
    const int x = (int)luaL_checknumber(L, 1), y = (int)luaL_checknumber(L, 2);
    const int w = (int)luaL_checknumber(L, 3), h = (int)luaL_checknumber(L, 4);
    const uint16_t fill = (uint16_t)luaL_checkinteger(L, 5);
    const uint16_t rim  = (uint16_t)luaL_checkinteger(L, 6);
    GameGfx::fillRect32(s_buf, BUF_W, BUF_H, x, y, w, h, fill);
    if (w >= 2 && h >= 2) {
        GameGfx::fillRect32(s_buf, BUF_W, BUF_H, x, y, w, 1, rim);
        GameGfx::fillRect32(s_buf, BUF_W, BUF_H, x, y + h - 1, w, 1, rim);
        GameGfx::fillRect32(s_buf, BUF_W, BUF_H, x, y, 1, h, rim);
        GameGfx::fillRect32(s_buf, BUF_W, BUF_H, x + w - 1, y, 1, h, rim);
    }
    return 0;
}

static int l_gfx_rect_alpha(lua_State* L) {
    const int x = (int)luaL_checknumber(L, 1), y = (int)luaL_checknumber(L, 2);
    const int w = (int)luaL_checknumber(L, 3), h = (int)luaL_checknumber(L, 4);
    const uint16_t col = (uint16_t)luaL_checkinteger(L, 5);
    const uint8_t  alp = (uint8_t)constrain((int)luaL_checkinteger(L, 6), 0, 255);
    GameGfx::blendRect(s_buf, BUF_W, BUF_H, x, y, w, h, col, alp);
    return 0;
}

static int l_gfx_circle(lua_State* L) {
    const int cx = (int)luaL_checknumber(L, 1), cy = (int)luaL_checknumber(L, 2);
    const int r  = (int)luaL_checknumber(L, 3);
    const uint16_t col = (uint16_t)luaL_checkinteger(L, 4);
    if (r <= 0 || !s_buf) return 0;
    const int r2 = r * r;
    for (int dy = -r; dy <= r; dy++) {
        const int py = cy + dy;
        if (py < 0 || py >= BUF_H) continue;
        const int dx = (int)sqrtf((float)(r2 - dy * dy));
        GameGfx::fillRect32(s_buf, BUF_W, BUF_H, cx - dx, py, dx * 2 + 1, 1, col);
    }
    return 0;
}

static int l_gfx_line(lua_State* L) {
    int x0 = (int)luaL_checknumber(L, 1), y0 = (int)luaL_checknumber(L, 2);
    const int x1 = (int)luaL_checknumber(L, 3), y1 = (int)luaL_checknumber(L, 4);
    const uint16_t col = (uint16_t)luaL_checkinteger(L, 5);
    if (!s_buf) return 0;
    const int dx = abs(x1 - x0), sx = x0 < x1 ? 1 : -1;
    const int dy = -abs(y1 - y0), sy = y0 < y1 ? 1 : -1;
    int err = dx + dy;
    for (;;) {
        if ((unsigned)x0 < (unsigned)BUF_W && (unsigned)y0 < (unsigned)BUF_H) {
            s_buf[y0 * BUF_W + x0] = col;
        }
        if (x0 == x1 && y0 == y1) break;
        const int e2 = 2 * err;
        if (e2 >= dy) { err += dy; x0 += sx; }
        if (e2 <= dx) { err += dx; y0 += sy; }
    }
    return 0;
}

static int l_gfx_text(lua_State* L) {
    const int x = (int)luaL_checknumber(L, 1), y = (int)luaL_checknumber(L, 2);
    const char* str = luaL_checkstring(L, 3);
    const uint16_t col = (uint16_t)luaL_checkinteger(L, 4);
    const int sc = (int)constrain((int)luaL_optinteger(L, 5, 1), 1, 6);
    GameGfx::drawText(s_buf, BUF_W, BUF_H, x, y, str, col, sc);
    return 0;
}

static int l_gfx_text_width(lua_State* L) {
    const char* str = luaL_checkstring(L, 1);
    const int sc = (int)constrain((int)luaL_optinteger(L, 2, 1), 1, 6);
    lua_pushinteger(L, GameGfx::measureText(str, sc));
    return 1;
}

static int allocSpriteSlot() {
    for (int i = 0; i < MAX_LUA_SPRITES; i++) {
        if (!s_sprites[i].used) return i;
    }
    return -1;
}

static int l_gfx_load_sprite(lua_State* L) {
    const char* rel = luaL_checkstring(L, 1);
    const int idx = allocSpriteSlot();
    if (idx < 0) { lua_pushnil(L); return 1; }

    uint8_t* raw = nullptr;
    size_t   sz  = 0;
    if (!GameStorage_ReadFile(s_target, rel, &raw, &sz, 512u * 1024u)) {
        lua_pushnil(L);
        return 1;
    }
    DecodedPng png;
    const bool ok = GameMedia_DecodePng(raw, sz, png, 512, 256);
    free(raw);
    if (!ok) { lua_pushnil(L); return 1; }

    s_sprites[idx].used = true;
    s_sprites[idx].kind = BuiltinKind::None;
    s_sprites[idx].png  = png;
    lua_pushinteger(L, idx + 1); // Lua 1-basiertes Handle
    return 1;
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
    const int x  = (int)luaL_checknumber(L, 2);
    const int y  = (int)luaL_checknumber(L, 3);
    const bool flip = lua_toboolean(L, 4) != 0;
    float sc = (float)luaL_optnumber(L, 5, 1.0);
    if (sc < 0.1f) sc = 0.1f;
    if (sc > 6.0f) sc = 6.0f;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used || !s_buf) return 0;

    const SpriteSlot& sl = s_sprites[id];
    if (sl.kind == BuiltinKind::Sprite8 && sl.spr8) {
        drawSprite8Buf(*sl.spr8, x, y, flip, sc);
    } else if (sl.kind == BuiltinKind::BootImg && sl.boot) {
        drawBootImgBuf(sl.boot, x, y, flip, sc);
    } else if (sl.png.rgb) {
        drawPngBuf(sl.png, x, y, flip, sc);
    }
    return 0;
}

static inline void fillSpan32(uint16_t* row, int x0, int x1, uint16_t col) {
    if (x0 < 0) x0 = 0;
    if (x1 > BUF_W) x1 = BUF_W;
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
    if (!s_buf) return 0;
    const int   yTop   = (int)lrintf((float)luaL_checknumber(L, 1));
    const int   yBot   = (int)lrintf((float)luaL_checknumber(L, 2));
    const float x0     = (float)luaL_checknumber(L, 3);
    const float rw0    = (float)luaL_checknumber(L, 4);
    const float x1     = (float)luaL_checknumber(L, 5);
    const float rw1    = (float)luaL_checknumber(L, 6);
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
    const int ye = (yBot > BUF_H) ? BUF_H : yBot;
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

        if (cl0 < 0) cl0 = 0; else if (cl0 > BUF_W) cl0 = BUF_W;
        if (rl  < cl0) rl = cl0; else if (rl > BUF_W) rl = BUF_W;
        if (rr  < rl)  rr = rl;  else if (rr > BUF_W) rr = BUF_W;
        if (cr1 < rr)  cr1 = rr; else if (cr1 > BUF_W) cr1 = BUF_W;

        uint16_t* row = s_buf + y * BUF_W;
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
                const int pw  = max(4, (rw * 22) / 100);
                fillSpan32(row, max(rl, pcx - pw), min(rr, pcx + pw), padCol);
                if (pw >= 5) {
                    const int iw = max(2, pw / 2);
                    fillSpan32(row, max(rl, pcx - iw), min(rr, pcx + iw), 0xFFFFu);
                }
            }
            if (puddleCol != 0 && rw >= 10) {
                const int wcx = cx + (int)lrintf(puddleLane * (float)rw);
                const int ww  = max(5, (rw * 26) / 100);
                fillSpan32(row, max(rl, wcx - ww), min(rr, wcx + ww), puddleCol);
            }
        }
        if (cr1 > rr)      fillSpan32(row, rr, cr1, curbCol);
        if (cr1 < BUF_W)   fillSpan32(row, cr1, BUF_W, grassCol);
    }
    return 0;
}

static int l_gfx_sprite_3d(lua_State* L) {
    if (!s_buf) return 0;
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used) return 0;

    const int   cx      = (int)lrintf((float)luaL_checknumber(L, 2));
    const int   bottomY = (int)lrintf((float)luaL_checknumber(L, 3));
    float       scale   = (float)luaL_checknumber(L, 4);
    const float shearPx = (float)luaL_optnumber(L, 5, 0.0);
    const int   clipY   = (int)luaL_optinteger(L, 6, BUF_H);
    const bool  flipX   = lua_toboolean(L, 7) != 0;

    if (scale < 0.05f) scale = 0.05f;
    if (scale > 4.5f)  scale = 4.5f;

    const SpriteSlot& sl = s_sprites[id];
    int srcW = 0, srcH = 0;
    if (sl.kind == BuiltinKind::Sprite8 && sl.spr8) { srcW = sl.spr8->w; srcH = sl.spr8->h; }
    else if (sl.kind == BuiltinKind::BootImg && sl.boot) { srcW = sl.boot->header.w; srcH = sl.boot->header.h; }
    else if (sl.png.rgb && sl.png.alpha) { srcW = sl.png.w; srcH = sl.png.h; }
    if (srcW <= 0 || srcH <= 0) return 0;

    const int sw = max(1, (int)lrintf((float)srcW * scale));
    const int sh = max(1, (int)lrintf((float)srcH * scale));
    const int by0 = bottomY - sh;
    const int yClipEnd = (clipY > 0 && clipY < BUF_H) ? clipY : BUF_H;
    const int y0 = max(0, by0);
    const int y1 = min(yClipEnd, bottomY);
    if (y0 >= y1) return 0;

    const int step = max(1, (int)(65536.0f / scale));
    const int halfSw = sw >> 1;
    const float invSh = 1.0f / (float)sh;

    for (int dy = y0; dy < y1; dy++) {
        const float u = (float)(dy - by0) * invSh;
        int sy = (int)(u * (float)srcH);
        if ((unsigned)sy >= (unsigned)srcH) continue;

        const int rowCx = cx + (shearPx != 0.0f ? (int)lrintf((1.0f - u) * shearPx) : 0);
        const int bx0 = rowCx - halfSw;
        const int x0 = max(0, bx0);
        const int x1 = min(BUF_W, bx0 + sw);
        if (x0 >= x1) continue;

        uint16_t* dstRow = s_buf + dy * BUF_W;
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
        s_sprites[optDst].kind == BuiltinKind::None && s_sprites[optDst].png.rgb && s_sprites[optDst].png.alpha &&
        s_sprites[optDst].png.w == w && s_sprites[optDst].png.h == h) {
        dstIdx = optDst;
        reuse = true;
    } else {
        dstIdx = allocSpriteSlot();
        if (dstIdx < 0) { lua_pushnil(L); return 1; }
    }

    DecodedPng& dstPng = s_sprites[dstIdx].png;
    if (!reuse) {
        dstPng.rgb = (uint16_t*)heap_caps_malloc(nPix * sizeof(uint16_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
        if (!dstPng.rgb) dstPng.rgb = (uint16_t*)malloc(nPix * sizeof(uint16_t));
        dstPng.alpha = (uint8_t*)heap_caps_malloc(nPix, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
        if (!dstPng.alpha) dstPng.alpha = (uint8_t*)malloc(nPix);
        if (!dstPng.rgb || !dstPng.alpha) {
            GameMedia_FreePng(dstPng);
            lua_pushnil(L);
            return 1;
        }
        dstPng.w = w;
        dstPng.h = h;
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
    lua_pushinteger(L, dstIdx + 1);
    return 1;
}

static int l_gfx_bg_scroll(lua_State* L) {
    if (!s_buf) return 0;
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used) return 0;
    const SpriteSlot& sl = s_sprites[id];
    if (sl.kind != BuiltinKind::None || !sl.png.rgb || sl.png.w == 0 || sl.png.h == 0) return 0;

    const int y0      = (int)lrintf((float)luaL_checknumber(L, 2));
    const int scrollX = (int)lrintf((float)luaL_optnumber(L, 3, 0.0));
    const int targetH = max(1, (int)luaL_optinteger(L, 4, sl.png.h));

    const int ys = max(0, y0);
    const int ye = min(BUF_H, y0 + targetH);
    if (ys >= ye) return 0;

    const int srcW = sl.png.w;
    const int srcH = sl.png.h;
    const int shift = ((scrollX % srcW) + srcW) % srcW;

    for (int y = ys; y < ye; y++) {
        const int sy = min(srcH - 1, ((y - y0) * srcH) / targetH);
        const uint16_t* srcRow = sl.png.rgb + sy * srcW;
        uint16_t* dstRow = s_buf + y * BUF_W;

        int dstX = 0;
        const int first = min(BUF_W, srcW - shift);
        memcpy(dstRow, srcRow + shift, (size_t)first * sizeof(uint16_t));
        dstX += first;
        while (dstX < BUF_W) {
            const int chunk = min(BUF_W - dstX, srcW);
            memcpy(dstRow + dstX, srcRow, (size_t)chunk * sizeof(uint16_t));
            dstX += chunk;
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

static int l_r3d_render(lua_State* L) {
    if (!s_buf) return 0;
    const float    camX  = (float)luaL_checknumber(L, 1);
    const float    camY  = (float)luaL_checknumber(L, 2);
    const float    camZ  = (float)luaL_checknumber(L, 3);
    const float    yaw   = (float)luaL_checknumber(L, 4);
    const float    pitch = (float)luaL_checknumber(L, 5);
    const float    fov   = (float)luaL_optnumber(L, 6, 280.0);
    const uint16_t bgCol = (uint16_t)luaL_optinteger(L, 7, 0);
    LuaRenderer3D::render(s_buf, BUF_W, BUF_H, camX, camY, camZ, yaw, pitch, fov, bgCol);
    return 0;
}

static int l_r3d_sprite(lua_State* L) {
    if (!s_buf) { lua_pushboolean(L, 0); return 1; }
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
    const float shearPx = (float)luaL_optnumber(L, 6, 0.0);
    const bool  flipX   = lua_toboolean(L, 7) != 0;
    float sx = 0, sy = 0, sc = 0;
    const bool vis = LuaRenderer3D::drawSpritePng(s_buf, BUF_W, BUF_H, sl.png,
                                                  wx, wy, wz, worldH, shearPx, flipX,
                                                  sx, sy, sc);
    lua_pushboolean(L, vis ? 1 : 0);
    lua_pushnumber(L, sx);
    lua_pushnumber(L, sy);
    lua_pushnumber(L, sc);
    return 4;
}

static int l_r3d_project(lua_State* L) {
    const float wx = (float)luaL_checknumber(L, 1);
    const float wy = (float)luaL_checknumber(L, 2);
    const float wz = (float)luaL_checknumber(L, 3);
    float sx = 0, sy = 0, vz = 0, sc = 0;
    const bool vis = LuaRenderer3D::project(wx, wy, wz, sx, sy, vz, sc);
    lua_pushboolean(L, vis ? 1 : 0);
    lua_pushnumber(L, sx);
    lua_pushnumber(L, sy);
    lua_pushnumber(L, sc);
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

static int l_r3d_set_res(lua_State* L) {
    const int mode = (int)luaL_checkinteger(L, 1);
    LuaRenderer3D::setResolutionMode(mode);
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
static int l_in_jump_pressed(lua_State* L)  { lua_pushboolean(L, s_edgeJump); return 1; }
static int l_in_action_pressed(lua_State* L){ lua_pushboolean(L, s_edgeAction); return 1; }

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

static int l_sfx_tone(lua_State* L) {
    const int freq = (int)luaL_checkinteger(L, 1);
    const int ms   = (int)constrain((int)luaL_checkinteger(L, 2), 10, 1500);
    LolaAudio::playToneDirect((uint16_t)constrain(freq, 40, 6000), (uint32_t)ms, s_sfxEnabled);
    return 0;
}

static int l_sfx_load_wav(lua_State* L) {
    const char* rel = luaL_checkstring(L, 1);
    int slot = -1;
    for (int i = 0; i < MAX_LUA_WAVS; i++) {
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
    const bool ok = GameMedia_DecodeWav(raw, sz, wav);
    free(raw);
    if (!ok) { lua_pushnil(L); return 1; }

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

static int l_game_time(lua_State* L)       { lua_pushnumber(L, (double)(millis() - s_startMs) / 1000.0); return 1; }
static int l_game_fps(lua_State* L)        { lua_pushnumber(L, (double)s_curFps); return 1; }
static int l_game_high_score(lua_State* L) { lua_pushinteger(L, s_highScore); return 1; }

static int l_game_save_score(lua_State* L) {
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
    snprintf(s_hudStatus, sizeof(s_hudStatus), "%s", s);
    s_hudDirty = true;
    return 0;
}

static int l_game_exit(lua_State*) {
    s_exitRequested = true;
    return 0;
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
    float    g0[3]        = { 0.0f, -0.707f, -0.707f };
    float    uPitch[3]    = { 1.0f,  0.0f,   0.0f };
    float    uBack[3]     = { 0.0f,  0.707f, -0.707f };
    float    lpAcc[3]     = { 0.0f,  0.0f,   0.0f };
    float    prevAcc[3]   = { 0.0f,  0.0f,   0.0f };
    float    tapThreshG   = 0.42f;
    uint32_t lastTapMs    = 0;
};
static LuaImuState s_imu;

static void calibrateLuaImu() {
    s_imu.cal = false;
    s_imu.filterInit = false;
    s_imu.uPitch[0] = 1.0f; s_imu.uPitch[1] = 0.0f; s_imu.uPitch[2] = 0.0f;
    s_imu.tapThreshG = 0.42f;

    Preferences p;
    if (p.begin("lela_remote", true)) {
        const float px = p.getFloat("apx", 1.0f);
        const float py = p.getFloat("apy", 0.0f);
        const float pz = p.getFloat("apz", 0.0f);
        const float n  = sqrtf(px * px + py * py + pz * pz);
        if (isfinite(n) && n > 0.5f) {
            s_imu.uPitch[0] = px / n; s_imu.uPitch[1] = py / n; s_imu.uPitch[2] = pz / n;
        }
        const float tt = p.getFloat("tapTh", 0.42f);
        if (isfinite(tt)) s_imu.tapThreshG = constrain(tt, 0.28f, 0.90f);
        p.end();
    }

    if (!M5.Imu.isEnabled()) return;
    float ax = 0, ay = 0, az = 0;
    M5.Imu.update();
    M5.Imu.getAccelData(&ax, &ay, &az);
    const float gl = sqrtf(ax * ax + ay * ay + az * az);
    if (gl < 0.3f) return;

    s_imu.g0[0] = ax / gl; s_imu.g0[1] = ay / gl; s_imu.g0[2] = az / gl;
    float fx = s_imu.uPitch[1] * s_imu.g0[2] - s_imu.uPitch[2] * s_imu.g0[1];
    float fy = s_imu.uPitch[2] * s_imu.g0[0] - s_imu.uPitch[0] * s_imu.g0[2];
    float fz = s_imu.uPitch[0] * s_imu.g0[1] - s_imu.uPitch[1] * s_imu.g0[0];
    const float fl = sqrtf(fx * fx + fy * fy + fz * fz);
    if (fl > 0.15f) {
        s_imu.uBack[0] = fx / fl; s_imu.uBack[1] = fy / fl; s_imu.uBack[2] = fz / fl;
    }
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
    calibrateLuaImu();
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
    if (!s_imu.cal) calibrateLuaImu();

    float ax = 0, ay = 0, az = 0, gx = 0, gy = 0, gz = 0;
    M5.Imu.update();
    M5.Imu.getAccelData(&ax, &ay, &az);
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
    const float gl = sqrtf(s_imu.lpAcc[0] * s_imu.lpAcc[0] +
                           s_imu.lpAcc[1] * s_imu.lpAcc[1] +
                           s_imu.lpAcc[2] * s_imu.lpAcc[2]);
    if (gl > 0.4f) {
        const float gn[3] = { s_imu.lpAcc[0] / gl, s_imu.lpAcc[1] / gl, s_imu.lpAcc[2] / gl };
        const float rollNow = gn[0] * s_imu.uPitch[0] + gn[1] * s_imu.uPitch[1] + gn[2] * s_imu.uPitch[2];
        const float roll0   = s_imu.g0[0] * s_imu.uPitch[0] + s_imu.g0[1] * s_imu.uPitch[1] + s_imu.g0[2] * s_imu.uPitch[2];
        const float dRoll   = rollNow - roll0;
        if (fabsf(dRoll) > 0.06f) {
            steer = constrain((dRoll - (dRoll > 0 ? 0.06f : -0.06f)) / 0.36f, -1.0f, 1.0f);
        }
        pitchBack = gn[0] * s_imu.uBack[0] + gn[1] * s_imu.uBack[1] + gn[2] * s_imu.uBack[2];
    }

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
        { "builtin_sprite", l_gfx_builtin_sprite },
        { "sprite",         l_gfx_sprite },
        { "sprite_3d",      l_gfx_sprite_3d },
        { "sprite_size",    l_gfx_sprite_size },
        { "recolor_paint",  l_gfx_recolor_paint },
        { "road_seg",       l_gfx_road_seg },
        { "bg_scroll",      l_gfx_bg_scroll },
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
        { "jump_pressed",   l_in_jump_pressed },
        { "action_pressed", l_in_action_pressed },
        { "touches",        l_in_touches },
        { "key",            l_in_key },
        { nullptr, nullptr }
    };
    luaL_newlib(L, inLib); lua_setglobal(L, "input");

    static const luaL_Reg sfxLib[] = {
        { "play",     l_sfx_play },
        { "bgm",      l_sfx_bgm },
        { "tone",     l_sfx_tone },
        { "load_wav", l_sfx_load_wav },
        { "play_wav", l_sfx_play_wav },
        { "stop",     l_sfx_stop },
        { nullptr, nullptr }
    };
    luaL_newlib(L, sfxLib); lua_setglobal(L, "sfx");

    static const luaL_Reg gameLib[] = {
        { "time",       l_game_time },
        { "fps",        l_game_fps },
        { "high_score", l_game_high_score },
        { "save_score", l_game_save_score },
        { "load_kv",    l_game_load_kv },
        { "save_kv",    l_game_save_kv },
        { "set_hud",    l_game_set_hud },
        { "exit",       l_game_exit },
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
        { "clear",    l_r3d_clear },
        { "add_quad", l_r3d_add_quad },
        { "add_box",  l_r3d_add_box },
        { "render",   l_r3d_render },
        { "sprite",   l_r3d_sprite },
        { "project",  l_r3d_project },
        { "stats",    l_r3d_stats },
        { "set_fog",  l_r3d_set_fog },
        { "set_res",  l_r3d_set_res },
        { nullptr, nullptr }
    };
    luaL_newlib(L, r3dLib); lua_setglobal(L, "r3d");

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
    const int bx = r.x >> 1;
    const int by = (r.y - HUD_H) >> 1;
    const int bw = r.w >> 1;
    const int bh = r.h >> 1;
    GameGfx::blendRect(s_buf, BUF_W, BUF_H, bx, by, bw, bh, col, active ? 225 : 140);
    const uint16_t rim = active ? GameGfx::c565(255, 255, 255) : GameGfx::c565(203, 213, 225);
    GameGfx::fillRect32(s_buf, BUF_W, BUF_H, bx, by, bw, 1, rim);
    GameGfx::fillRect32(s_buf, BUF_W, BUF_H, bx, by + bh - 1, bw, 1, rim);
    GameGfx::fillRect32(s_buf, BUF_W, BUF_H, bx, by, 1, bh, rim);
    GameGfx::fillRect32(s_buf, BUF_W, BUF_H, bx + bw - 1, by, 1, bh, rim);
    const int sc = (strlen(lbl) == 1) ? 2 : 1;
    const int tw = GameGfx::measureText(lbl, sc);
    GameGfx::drawText(s_buf, BUF_W, BUF_H, bx + (bw - tw) / 2, by + (bh - 7 * sc) / 2, lbl, GameGfx::c565(255, 255, 255), sc);
}

static void drawVirtualControls() {
    if (!s_buf) return;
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

static void collectInput() {
    const uint32_t nowMs = millis();
    s_inLeft   = ((int32_t)(s_kbL - nowMs) > 0);
    s_inRight  = ((int32_t)(s_kbR - nowMs) > 0);
    s_inUp     = ((int32_t)(s_kbU - nowMs) > 0);
    s_inDown   = ((int32_t)(s_kbD - nowMs) > 0);
    s_inJump   = s_inUp;
    s_inAction = false;
    s_touchCount = 0;

    const int tc = M5.Touch.getCount();
    for (int i = 0; i < tc; i++) {
        const auto d = M5.Touch.getDetail(i);
        if (d.isPressed()) applyTouchPoint((int16_t)d.x, (int16_t)d.y);
    }
    if (s_touchCount == 0 && (s_lvTouchDown || s_lvTouchLatched)) {
        s_lvTouchLatched = false;
        applyTouchPoint(s_lvTouchX, s_lvTouchY);
    }

    s_edgeJump   = (s_inJump && !s_prevJump) || s_kbJumpEdge;
    s_edgeAction = (s_inAction && !s_prevAction) || s_kbActEdge;
    s_prevJump   = s_inJump;
    s_prevAction = s_inAction;
    s_kbJumpEdge = false;
    s_kbActEdge  = false;
}

static void freeAssetsAndVm() {
    if (s_L) {
        lua_close(s_L);
        s_L = nullptr;
    }
    s_luaMemUsed = 0;
    for (int i = 0; i < MAX_LUA_SPRITES; i++) {
        if (s_sprites[i].used && s_sprites[i].kind == BuiltinKind::None) {
            GameMedia_FreePng(s_sprites[i].png);
        }
        s_sprites[i] = SpriteSlot();
    }
    for (int i = 0; i < MAX_LUA_WAVS; i++) {
        if (s_wavs[i].used) GameMedia_FreeWav(s_wavs[i].wav);
        s_wavs[i] = WavSlot();
    }
    LuaRenderer3D::release();
    s_imu = LuaImuState();
}

static bool loadAndBootLua() {
    waitPpaIdle();
    freeAssetsAndVm();
    s_running = false;
    s_exitRequested = false;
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

    registerLuaApi(s_L);
    lua_sethook(s_L, luaWatchdogHook, LUA_MASKCOUNT, 50000);

    const int loadRc = luaL_loadbuffer(s_L, (const char*)code, codeLen, "main.lua");
    free(code);
    if (loadRc != LUA_OK) {
        char err[260];
        snprintf(err, sizeof(err), "%s", lua_tostring(s_L, -1) ? lua_tostring(s_L, -1) : "Syntaxfehler");
        lua_pop(s_L, 1);
        showErrorOverlay("Lua-Syntaxfehler", err);
        return false;
    }

    s_luaHookTicks = 0;
    if (lua_pcall(s_L, 0, 0, 0) != LUA_OK) {
        char err[260];
        snprintf(err, sizeof(err), "%s", lua_tostring(s_L, -1) ? lua_tostring(s_L, -1) : "Startfehler");
        lua_pop(s_L, 1);
        showErrorOverlay("Lua-Startfehler", err);
        return false;
    }

    s_startMs = millis();
    s_lastTickMs = s_startMs;
    s_waitClearFrames = 2;
    s_fpsWinStartMs = 0;
    s_fpsFrames = 0;
    s_perfFrames = 0;
    s_curFps = 0.0f;

    if (!callLuaGlobal("on_init", 0)) return false;
    s_running = true;
    Serial.printf("[LuaGame] Gestartet: '%s' (%s, %u KB Lua-RAM)\n",
                  s_target.id, s_target.controls, (unsigned)(s_luaMemUsed / 1024));
    return true;
}

static void closeErrorOverlay() {
    if (s_errCard && lv_obj_is_valid(s_errCard)) {
        lv_obj_del_async(s_errCard);
    }
    s_errCard = nullptr;
}

static void showErrorOverlay(const char* title, const char* msg) {
    waitPpaIdle();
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

static void recordPerf(uint32_t renderUs, uint32_t syncUs, uint32_t ppaUs, uint32_t totalUs) {
    const uint32_t nowMs = millis();
    if (s_fpsWinStartMs == 0) {
        s_fpsWinStartMs = nowMs;
        s_lastPerfLogMs = nowMs;
    }
    s_fpsFrames++;
    s_perfFrames++;
    s_sumRenderUs += renderUs;
    s_sumSyncUs   += syncUs;
    s_sumPpaUs    += ppaUs;
    s_sumTotalUs  += totalUs;

    const uint32_t win = nowMs - s_fpsWinStartMs;
    if (win >= 1000) {
        s_curFps = (float)s_fpsFrames * 1000.0f / (float)win;
        s_fpsFrames = 0;
        s_fpsWinStartMs = nowMs;
        if (s_lblFps) lv_label_set_text_fmt(s_lblFps, "%d FPS", (int)lrintf(s_curFps));
    }
    if (nowMs - s_lastPerfLogMs >= 2000 && s_perfFrames > 0) {
        const float n = (float)s_perfFrames;
        Serial.printf("[LuaPerf] fps=%.1f render=%.1fms sync=%.1fms ppa=%.1fms total=%.1fms\n",
                      s_curFps,
                      (float)s_sumRenderUs / (1000.0f * n),
                      (float)s_sumSyncUs   / (1000.0f * n),
                      (float)s_sumPpaUs    / (1000.0f * n),
                      (float)s_sumTotalUs  / (1000.0f * n));
        s_sumRenderUs = s_sumSyncUs = s_sumPpaUs = s_sumTotalUs = 0;
        s_perfFrames = 0;
        s_lastPerfLogMs = nowMs;
    }
}

static void luaTimerCb(lv_timer_t*) {
    if (!s_scr || !s_buf) return;
    if (s_exitRequested) {
        s_exitRequested = false;
        gui.switchScreen(SCREEN_GAME_LAUNCHER, LV_SCR_LOAD_ANIM_NONE);
        return;
    }

    if (s_hudDirty && s_lblStatus) {
        s_hudDirty = false;
        lv_label_set_text(s_lblStatus, s_hudStatus);
    }

    if (!s_running || !s_L) {
        setPlayReserved(false);
        return;
    }

    if (DiagRemote_IsShotActive()) return;

    LolaAudio::update(true, s_sfxEnabled);

    if (s_waitClearFrames > 0) {
        s_waitClearFrames--;
        return;
    }
    setPlayReserved(true);

    const uint32_t nowMs = millis();
    float dt = (s_lastTickMs == 0) ? 0.016f : ((float)(nowMs - s_lastTickMs) / 1000.0f);
    s_lastTickMs = nowMs;
    if (dt > 0.06f) dt = 0.06f;
    if (dt < 0.003f) dt = 0.003f;

    const uint32_t t0 = micros();
    collectInput();

    lua_pushnumber(s_L, (double)dt);
    if (!callLuaGlobal("on_update", 1)) return;
    if (s_exitRequested) return;

    const uint32_t tUpd = micros();
    if (!callLuaGlobal("on_draw", 0)) return;
    drawVirtualControls();
    const uint32_t tRend = micros();

    esp_cache_msync(s_buf, s_bufAllocBytes, ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_TYPE_DATA);
    const uint32_t tSync = micros();
    waitPpaIdle();
    const int ppaY = SCREEN_H - HUD_H - PLAY_H; // 0
    s_ppa->pushImageSRM(0, ppaY, 0, 0, 0, 2.0f, 2.0f, BUF_W, BUF_H, s_buf);
    const uint32_t tPpa = micros();

    s_curBuf = (uint8_t)(1u - s_curBuf);
    if (s_bufs[s_curBuf]) s_buf = s_bufs[s_curBuf];

    recordPerf(tRend - tUpd, tSync - tRend, tPpa - tSync, tPpa - t0);
}

static bool onHwLuaKey(uint8_t, uint8_t hidKey, const char* utf8) {
    if (!s_scr) return false;
    const uint32_t hold = millis() + 240;
    if (utf8 && *utf8) {
        snprintf(s_lastKeyName, sizeof(s_lastKeyName), "%s", utf8);
        s_lastKeyUntilMs = hold;
    }
    switch (hidKey) {
        case 0x50: case 0x04: s_kbL = hold; return true;
        case 0x4F: case 0x07: s_kbR = hold; return true;
        case 0x52: case 0x1A: s_kbU = hold; s_kbJumpEdge = true; return true;
        case 0x51: case 0x16: s_kbD = hold; return true;
        case 0x2C:            s_kbJumpEdge = true; snprintf(s_lastKeyName, sizeof(s_lastKeyName), "space"); s_lastKeyUntilMs = hold; return true;
        case 0x10: case 0x28: s_kbActEdge = true; return true;
        case 0x29:
            s_exitRequested = true;
            return true;
        default: return false;
    }
}

} // namespace

void ViewLuaGame::setTarget(const GameEntry& entry) {
    s_target = entry;
    s_hasTarget = true;
}

void ViewLuaGame::waitIdle() {
    waitPpaIdle();
}

void ViewLuaGame::onExit() {
    Tab5Keyboard_SetRemoteCallback(nullptr);
    waitPpaIdle();
    setPlayReserved(false);
    LolaAudio::stopAll();
    s_running = false;
    if (s_timer) {
        lv_timer_del(s_timer);
        s_timer = nullptr;
    }
    freeAssetsAndVm();
    if (s_ppa) {
        delete s_ppa;
        s_ppa = nullptr;
    }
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
    s_ppa = new lgfx::PPASrm(&M5.Display, true, false);
    if (s_ppa) s_ppa->setByteSwap(false);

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
    lv_obj_set_width(s_lblStatus, 650);
    lv_label_set_long_mode(s_lblStatus, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_font(s_lblStatus, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_lblStatus, lv_color_hex(0xFACC15), 0);
    lv_obj_align(s_lblStatus, LV_ALIGN_LEFT_MID, 236, 0);

    s_lblFps = lv_label_create(hud);
    lv_label_set_text(s_lblFps, "-- FPS");
    lv_obj_set_style_text_font(s_lblFps, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(s_lblFps, lv_color_hex(0x4ADE80), 0);
    lv_obj_align(s_lblFps, LV_ALIGN_RIGHT_MID, -294, 0);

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
    loadAndBootLua();
    s_timer = lv_timer_create(luaTimerCb, 14, nullptr);
    return s_scr;
}
