#include "LelaHostEngine.h"
#include "LelaHostAudio.h"
#include "LelaHostNet.h"
#include "LelaHostWebServer.h"
#include "GameMediaDecode.h"
#include "GamePixelFont.h"
#include "LelaInput.h"
#include "LuaRenderer3D.h"

extern "C" {
#include "lua.h"
#include "lauxlib.h"
#include "lualib.h"
}

#include <algorithm>
#include <atomic>
#include <chrono>
#include <dirent.h>
#include <map>
#include <math.h>
#include <mutex>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#ifdef __ANDROID__
#include <android/log.h>
#define LELA_LOGI(...) __android_log_print(ANDROID_LOG_INFO, "LelaKart", __VA_ARGS__)
#define LELA_LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "LelaKart", __VA_ARGS__)
#else
#define LELA_LOGI(...) do { printf("[LelaKart] " __VA_ARGS__); printf("\n"); fflush(stdout); } while (0)
#define LELA_LOGE(...) do { fprintf(stderr, "[LelaKart ERROR] " __VA_ARGS__); fprintf(stderr, "\n"); fflush(stderr); } while (0)
#endif

namespace LelaHostEngine {

static constexpr int BUF_W = 640;
static constexpr int BUF_H = 332;
static constexpr int MAX_FB_W = 1920;
static constexpr int MAX_FB_H = 996;
static constexpr int MAX_LUA_SPRITES = 256;
static constexpr int MAX_LUA_WAVS    = 32;

struct SpriteSlot {
    bool       used = false;
    DecodedPng png;
};

struct WavSlot {
    bool       used = false;
    DecodedWav wav;
};

static std::string s_gamesRoot;
static std::string s_gameId = "lola_kart";
static std::string s_deviceName = "RG353V";
static uint16_t    s_webPort = 8080;

static lua_State*  s_L = nullptr;
static SpriteSlot  s_sprites[MAX_LUA_SPRITES];
static WavSlot     s_wavs[MAX_LUA_WAVS];
static WavSlot     s_bgmWav;
static uint16_t*   s_fb = nullptr;
static int         s_fbW = BUF_W;
static int         s_fbH = BUF_H;
static int         s_resMode3d = 3;
static bool        s_smoothFilter = false;
static uint16_t*   s_splitFb = nullptr;
static int         s_splitOutW = BUF_W * 2;
static int         s_splitOutH = BUF_H * 2;
static int         s_splitCols = 1;
static int         s_splitRows = 1;
static bool        s_splitActive = false;

static bool        s_running = false;
static bool        s_exitRequested = false;
static std::atomic<bool> s_reloadRequested{false};

static std::mutex  s_stateMtx;
static std::string s_hudText;
static std::string s_lastError;
static float       s_curFps = 0.0f;
static uint32_t    s_fpsFrames = 0;

static std::mutex  s_snapMtx;
static std::vector<uint16_t> s_snapFb;
static int         s_snapW = BUF_W;
static int         s_snapH = BUF_H;
static std::string s_pendingShotName;

static std::map<std::string, int32_t> s_kvStore;

// Timing
static std::chrono::steady_clock::time_point s_startTp;
static std::chrono::steady_clock::time_point s_lastTp;
static std::chrono::steady_clock::time_point s_fpsTp;

// Input State
static std::mutex s_inMtx;
static InputState s_curIn;
static InputState s_extIn;
static bool       s_inLeft = false, s_inRight = false, s_inUp = false, s_inDown = false;
static bool       s_inJump = false, s_inAction = false, s_inDrift = false, s_inBrake = false, s_inItem = false;
static bool       s_inConfirm = false, s_inBack = false, s_inStart = false;
static bool       s_edgeJump = false, s_edgeAction = false, s_edgeDrift = false, s_edgeDriftRel = false, s_edgeItem = false;
static bool       s_edgeConfirm = false, s_edgeBack = false, s_edgeStart = false;
static bool       s_prevJump = false, s_prevAction = false, s_prevDrift = false, s_prevItem = false;
static bool       s_prevConfirm = false, s_prevBack = false, s_prevStart = false;
static float      s_steerAxis = 0.0f;
static bool       s_hasGamepad = false;
static uint8_t    s_inSource = (uint8_t)LelaInputSource::Touch;
static InputState::TouchPt s_touches[4] = {};
static int        s_touchCount = 0;

// Mobile IMU state (fed by Android SensorManager when available)
static bool       s_imuAvail = false;
static float      s_imuSteer = 0.0f;
static float      s_imuPitch = 0.0f;
static float      s_imuBiasS = 0.0f;
static float      s_imuBiasP = 0.0f;
static bool       s_imuTapEdge = false;

// Remote HTTP injected input
struct RemoteInState {
    int x = -1, y = -1;
    std::string btn;
    std::chrono::steady_clock::time_point until;
};
static RemoteInState s_remIn;

static double elapsedSec(std::chrono::steady_clock::time_point from, std::chrono::steady_clock::time_point to) {
    return std::chrono::duration<double>(to - from).count();
}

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
    int pw = sxMap(x + w) - sxMap(x);
    return (w > 0 && pw < 1) ? 1 : pw;
}
static inline int shMap(int y, int h) {
    if (s_fbH == BUF_H) return h;
    int ph = syMap(y + h) - syMap(y);
    return (h > 0 && ph < 1) ? 1 : ph;
}

static bool readGameFile(const char* rel, std::vector<uint8_t>& out) {
    if (!rel || strstr(rel, "..")) return false;
    std::string full = s_gamesRoot + "/" + s_gameId + "/" + rel;
    FILE* f = fopen(full.c_str(), "rb");
    if (!f) return false;
    fseek(f, 0, SEEK_END);
    long sz = ftell(f);
    fseek(f, 0, SEEK_SET);
    if (sz <= 0 || sz > 8L * 1024L * 1024L) { fclose(f); return false; }
    out.resize((size_t)sz);
    size_t rd = fread(out.data(), 1, (size_t)sz, f);
    fclose(f);
    return rd == (size_t)sz;
}

static std::string kvPath() {
    return s_gamesRoot + "/" + s_gameId + "/save.kv";
}

static void loadKvDisk() {
    s_kvStore.clear();
    FILE* f = fopen(kvPath().c_str(), "rb");
    if (!f) return;
    char line[256];
    while (fgets(line, sizeof(line), f)) {
        char* eq = strchr(line, '=');
        if (!eq) continue;
        *eq = '\0';
        int32_t v = (int32_t)strtol(eq + 1, nullptr, 10);
        s_kvStore[line] = v;
    }
    fclose(f);
}

static void saveKvDisk() {
    FILE* f = fopen(kvPath().c_str(), "wb");
    if (!f) return;
    for (const auto& kv : s_kvStore) {
        fprintf(f, "%s=%d\n", kv.first.c_str(), (int)kv.second);
    }
    fclose(f);
}

static int allocSpriteSlot() {
    for (int i = 0; i < MAX_LUA_SPRITES; i++) {
        if (!s_sprites[i].used) return i;
    }
    return -1;
}

// ---------- gfx.* bindings ----------
static int l_gfx_width(lua_State* L)  { lua_pushinteger(L, BUF_W); return 1; }
static int l_gfx_height(lua_State* L) { lua_pushinteger(L, BUF_H); return 1; }

static int l_gfx_rgb(lua_State* L) {
    int r = (int)luaL_checkinteger(L, 1); if (r < 0) r = 0; if (r > 255) r = 255;
    int g = (int)luaL_checkinteger(L, 2); if (g < 0) g = 0; if (g > 255) g = 255;
    int b = (int)luaL_checkinteger(L, 3); if (b < 0) b = 0; if (b > 255) b = 255;
    lua_pushinteger(L, GameGfx::c565((uint8_t)r, (uint8_t)g, (uint8_t)b));
    return 1;
}

static int l_gfx_clear(lua_State* L) {
    uint16_t col = (uint16_t)luaL_optinteger(L, 1, 0);
    if (s_fb) GameGfx::fillRect32(s_fb, s_fbW, s_fbH, 0, 0, s_fbW, s_fbH, col);
    return 0;
}

static int l_gfx_gradient(lua_State* L) {
    if (!s_fb) return 0;
    const int r0 = (int)luaL_checkinteger(L, 1), g0 = (int)luaL_checkinteger(L, 2), b0 = (int)luaL_checkinteger(L, 3);
    const int r1 = (int)luaL_checkinteger(L, 4), g1 = (int)luaL_checkinteger(L, 5), b1 = (int)luaL_checkinteger(L, 6);
    int y0 = syMap((int)luaL_optinteger(L, 7, 0));
    int y1 = syMap((int)luaL_optinteger(L, 8, BUF_H));
    if (y0 < 0) y0 = 0;
    if (y1 > s_fbH) y1 = s_fbH;
    const int span = y1 - y0;
    if (span <= 0) return 0;
    for (int y = y0; y < y1; y++) {
        const float t = (span > 1) ? ((float)(y - y0) / (float)(span - 1)) : 0.0f;
        const int r = r0 + (int)lrintf((r1 - r0) * t);
        const int g = g0 + (int)lrintf((g1 - g0) * t);
        const int b = b0 + (int)lrintf((b1 - b0) * t);
        const uint16_t col = GameGfx::c565((uint8_t)r, (uint8_t)g, (uint8_t)b);
        GameGfx::fillRect32(s_fb, s_fbW, s_fbH, 0, y, s_fbW, 1, col);
    }
    return 0;
}

static int l_gfx_rect(lua_State* L) {
    if (!s_fb) return 0;
    const int x = (int)lrintf((float)luaL_checknumber(L, 1));
    const int y = (int)lrintf((float)luaL_checknumber(L, 2));
    const int w = (int)lrintf((float)luaL_checknumber(L, 3));
    const int h = (int)lrintf((float)luaL_checknumber(L, 4));
    const uint16_t col = (uint16_t)luaL_checkinteger(L, 5);
    GameGfx::fillRect32(s_fb, s_fbW, s_fbH, sxMap(x), syMap(y), swMap(x, w), shMap(y, h), col);
    return 0;
}

static int l_gfx_rect_outline(lua_State* L) {
    if (!s_fb) return 0;
    const int lx = (int)lrintf((float)luaL_checknumber(L, 1));
    const int ly = (int)lrintf((float)luaL_checknumber(L, 2));
    const int lw = (int)lrintf((float)luaL_checknumber(L, 3));
    const int lh = (int)lrintf((float)luaL_checknumber(L, 4));
    const uint16_t fill   = (uint16_t)luaL_checkinteger(L, 5);
    const uint16_t border = (uint16_t)luaL_checkinteger(L, 6);
    const int x = sxMap(lx), y = syMap(ly), w = swMap(lx, lw), h = shMap(ly, lh);
    if (w <= 0 || h <= 0) return 0;
    GameGfx::fillRect32(s_fb, s_fbW, s_fbH, x, y, w, h, fill);
    const int bw = (s_fbW >= 960 && w >= 4 && h >= 4) ? 2 : 1;
    GameGfx::fillRect32(s_fb, s_fbW, s_fbH, x, y, w, bw, border);
    GameGfx::fillRect32(s_fb, s_fbW, s_fbH, x, y + h - bw, w, bw, border);
    GameGfx::fillRect32(s_fb, s_fbW, s_fbH, x, y, bw, h, border);
    GameGfx::fillRect32(s_fb, s_fbW, s_fbH, x + w - bw, y, bw, h, border);
    return 0;
}

static int l_gfx_rect_alpha(lua_State* L) {
    if (!s_fb) return 0;
    const int x = (int)lrintf((float)luaL_checknumber(L, 1));
    const int y = (int)lrintf((float)luaL_checknumber(L, 2));
    const int w = (int)lrintf((float)luaL_checknumber(L, 3));
    const int h = (int)lrintf((float)luaL_checknumber(L, 4));
    const uint16_t col = (uint16_t)luaL_checkinteger(L, 5);
    int alpha = (int)luaL_optinteger(L, 6, 128);
    if (alpha < 0) alpha = 0; if (alpha > 255) alpha = 255;
    GameGfx::blendRect(s_fb, s_fbW, s_fbH, sxMap(x), syMap(y), swMap(x, w), shMap(y, h), col, (uint8_t)alpha);
    return 0;
}

static int l_gfx_circle(lua_State* L) {
    if (!s_fb) return 0;
    const int lcx = (int)lrintf((float)luaL_checknumber(L, 1));
    const int lcy = (int)lrintf((float)luaL_checknumber(L, 2));
    const int lr  = (int)lrintf((float)luaL_checknumber(L, 3));
    const int cx = sxMap(lcx), cy = syMap(lcy);
    int r = (s_fbW == BUF_W) ? lr
          : (s_splitActive ? ((lr * s_fbH + (BUF_H >> 1)) / BUF_H)
                           : ((lr * s_fbW + (BUF_W >> 1)) / BUF_W));
    if (lr > 0 && r < 1) r = 1;
    const uint16_t col = (uint16_t)luaL_checkinteger(L, 4);
    for (int dy = -r; dy <= r; dy++) {
        const int py = cy + dy;
        if (py < 0 || py >= s_fbH) continue;
        const int span = (int)sqrtf((float)(r * r - dy * dy));
        GameGfx::fillRect32(s_fb, s_fbW, s_fbH, cx - span, py, span * 2 + 1, 1, col);
    }
    return 0;
}

static int l_gfx_line(lua_State* L) {
    if (!s_fb) return 0;
    int x0 = sxMap((int)lrintf((float)luaL_checknumber(L, 1)));
    int y0 = syMap((int)lrintf((float)luaL_checknumber(L, 2)));
    int x1 = sxMap((int)lrintf((float)luaL_checknumber(L, 3)));
    int y1 = syMap((int)lrintf((float)luaL_checknumber(L, 4)));
    const uint16_t col = (uint16_t)luaL_checkinteger(L, 5);
    const int dx = abs(x1 - x0), sx = x0 < x1 ? 1 : -1;
    const int dy = -abs(y1 - y0), sy = y0 < y1 ? 1 : -1;
    int err = dx + dy;
    while (true) {
        if (x0 >= 0 && x0 < s_fbW && y0 >= 0 && y0 < s_fbH) s_fb[y0 * s_fbW + x0] = col;
        if (x0 == x1 && y0 == y1) break;
        const int e2 = 2 * err;
        if (e2 >= dy) { err += dy; x0 += sx; }
        if (e2 <= dx) { err += dx; y0 += sy; }
    }
    return 0;
}

static inline int textPixScale(int sc) {
    if (s_splitActive) {
        const int sx = s_fbW / BUF_W;
        const int sy = s_fbH / BUF_H;
        const int m = (sx < sy) ? sx : sy;
        return sc * ((m > 0) ? m : 1);
    }
    if (s_fbW <= 320)  return (sc > 1) ? (sc / 2) : 1;
    if (s_fbW >= 1800) return sc * 3;
    if (s_fbW >= 1152) return sc * 2;
    if (s_fbW >= 800)  return (sc == 1) ? 1 : ((sc * 3 + 1) / 2);
    return sc;
}

static int l_gfx_text(lua_State* L) {
    if (!s_fb) return 0;
    const int lx = (int)lrintf((float)luaL_checknumber(L, 1));
    const int ly = (int)lrintf((float)luaL_checknumber(L, 2));
    const char* s = luaL_checkstring(L, 3);
    const uint16_t col = (uint16_t)luaL_optinteger(L, 4, 0xFFFF);
    int sc = (int)luaL_optinteger(L, 5, 1);
    if (sc < 1) sc = 1; if (sc > 6) sc = 6;
    if (s_fbW <= 320 && sc == 1) {
        GameGfx::drawTextMicro(s_fb, s_fbW, s_fbH, sxMap(lx), syMap(ly), s, col);
    } else {
        GameGfx::drawText(s_fb, s_fbW, s_fbH, sxMap(lx), syMap(ly), s, col, textPixScale(sc));
    }
    return 0;
}

static int l_gfx_text_width(lua_State* L) {
    const char* s = luaL_checkstring(L, 1);
    int sc = (int)luaL_optinteger(L, 2, 1);
    if (sc < 1) sc = 1; if (sc > 6) sc = 6;
    const int n = (int)strlen(s);
    if (n <= 0) { lua_pushinteger(L, 0); return 1; }
    if (s_fbW <= 320 && sc == 1) {
        lua_pushinteger(L, (n * 4 - 1) * 2);
    } else {
        const int pSc = textPixScale(sc);
        if (s_fbW == BUF_W) {
            lua_pushinteger(L, n * 6 * pSc);
        } else {
            lua_pushinteger(L, ((n * 6 * pSc) * BUF_W + (s_fbW / 2)) / s_fbW);
        }
    }
    return 1;
}

static int l_gfx_load_sprite(lua_State* L) {
    const char* rel = luaL_checkstring(L, 1);
    const int idx = allocSpriteSlot();
    if (idx < 0) { lua_pushnil(L); return 1; }
    DecodedPng png;
    bool ok = false;
    const size_t relLen = strlen(rel);
    if (relLen > 4 && strcmp(rel + relLen - 4, ".png") == 0) {
        std::string r565 = std::string(rel, relLen - 4) + ".r565";
        std::vector<uint8_t> raw565;
        if (readGameFile(r565.c_str(), raw565)) {
            ok = GameMedia_DecodeRaw565(raw565.data(), raw565.size(), png, 512, 512);
        }
    }
    if (!ok) {
        std::vector<uint8_t> raw;
        if (!readGameFile(rel, raw)) { lua_pushnil(L); return 1; }
        ok = GameMedia_DecodePng(raw.data(), raw.size(), png, 512, 512);
    }
    if (!ok) { lua_pushnil(L); return 1; }
    s_sprites[idx].used = true;
    s_sprites[idx].png = png;
    lua_pushinteger(L, idx + 1);
    return 1;
}

static int l_gfx_free_sprite(lua_State* L) {
    const int id = (int)luaL_optinteger(L, 1, 0) - 1;
    if (id >= 0 && id < MAX_LUA_SPRITES && s_sprites[id].used) {
        GameMedia_FreePng(s_sprites[id].png);
        s_sprites[id] = SpriteSlot();
    }
    return 0;
}

static int l_gfx_set_filter(lua_State* L) {
    s_smoothFilter = lua_toboolean(L, 1) != 0;
    return 0;
}

static std::string sanitizeShotName(const char* raw) {
    std::string out;
    if (raw) {
        for (const char* p = raw; *p && out.size() < 48; ++p) {
            const char c = *p;
            if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
                (c >= '0' && c <= '9') || c == '_' || c == '-' || c == '.') {
                out.push_back(c);
            }
        }
    }
    if (out.empty() || out.find("..") != std::string::npos || out[0] == '.') {
        out = "shot.bmp";
    }
    if (out.size() < 4 || out.compare(out.size() - 4, 4, ".bmp") != 0) {
        out += ".bmp";
    }
    return out;
}

static int l_gfx_save_screenshot(lua_State* L) {
    const char* raw = luaL_optstring(L, 1, "shot.bmp");
    std::string clean = sanitizeShotName(raw);
    s_pendingShotName = clean;
    std::string rel = "screenshots/" + clean;
    lua_pushboolean(L, 1);
    lua_pushstring(L, rel.c_str());
    return 2;
}

static int l_gfx_builtin_sprite(lua_State* L) {
    const char* name = luaL_checkstring(L, 1);
    if (!name || !*name || strstr(name, "..") || strchr(name, '/') || strchr(name, '\\')) {
        lua_pushnil(L);
        return 1;
    }
    const int idx = allocSpriteSlot();
    if (idx < 0) { lua_pushnil(L); return 1; }
    std::string full = s_gamesRoot + "/_shared_sprites/" + name + ".png";
    FILE* f = fopen(full.c_str(), "rb");
    if (!f) { lua_pushnil(L); return 1; }
    fseek(f, 0, SEEK_END);
    long sz = ftell(f);
    fseek(f, 0, SEEK_SET);
    if (sz <= 0 || sz > 2L * 1024L * 1024L) { fclose(f); lua_pushnil(L); return 1; }
    std::vector<uint8_t> raw((size_t)sz);
    size_t rd = fread(raw.data(), 1, (size_t)sz, f);
    fclose(f);
    if (rd != (size_t)sz) { lua_pushnil(L); return 1; }
    DecodedPng png;
    if (!GameMedia_DecodePng(raw.data(), raw.size(), png, 512, 256)) { lua_pushnil(L); return 1; }
    s_sprites[idx].used = true;
    s_sprites[idx].png = png;
    lua_pushinteger(L, idx + 1);
    return 1;
}

static void drawPngBuf(const DecodedPng& p, int dx0, int dy0, bool flip, float scale) {
    const int dstW = (int)lrintf(p.w * scale);
    const int dstH = (int)lrintf(p.h * scale);
    if (dstW <= 0 || dstH <= 0) return;
    for (int y = 0; y < dstH; y++) {
        const int py = dy0 + y;
        if (py < 0 || py >= s_fbH) continue;
        const int sy = (y * p.h) / dstH;
        const uint16_t* rgbRow = p.rgb + sy * p.w;
        const uint8_t*  alpRow = p.alpha + sy * p.w;
        uint16_t* dstRow = s_fb + py * s_fbW;
        for (int x = 0; x < dstW; x++) {
            const int px = dx0 + x;
            if (px < 0 || px >= s_fbW) continue;
            const int sx = flip ? (p.w - 1 - (x * p.w) / dstW) : ((x * p.w) / dstW);
            const uint8_t a = alpRow[sx];
            if (a > 16) {
                dstRow[px] = (a >= 245) ? rgbRow[sx] : GameGfx::blend565(dstRow[px], rgbRow[sx], a);
            }
        }
    }
}

static int l_gfx_sprite(lua_State* L) {
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    const int x = sxMap((int)luaL_checknumber(L, 2));
    const int y = syMap((int)luaL_checknumber(L, 3));
    const bool flip = lua_toboolean(L, 4) != 0;
    float sc = (float)luaL_optnumber(L, 5, 1.0) * (s_splitActive ? ((float)s_fbH / (float)BUF_H) : ((float)s_fbW / (float)BUF_W));
    if (sc < 0.05f) sc = 0.05f; if (sc > 12.0f) sc = 12.0f;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used || !s_fb || !s_sprites[id].png.rgb) return 0;
    drawPngBuf(s_sprites[id].png, x, y, flip, sc);
    return 0;
}

static inline void fillSpan32(uint16_t* row, int x0, int x1, uint16_t col) {
    if (x0 < 0) x0 = 0;
    if (x1 > s_fbW) x1 = s_fbW;
    for (int x = x0; x < x1; x++) row[x] = col;
}

static int l_gfx_road_seg(lua_State* L) {
    if (!s_fb) return 0;
    const float sxScale = (float)s_fbW / (float)BUF_W;
    const int yTop = syMap((int)lrintf((float)luaL_checknumber(L, 1)));
    const int yBot = syMap((int)lrintf((float)luaL_checknumber(L, 2)));
    const float x0 = (float)luaL_checknumber(L, 3) * sxScale, rw0 = (float)luaL_checknumber(L, 4) * sxScale;
    const float x1 = (float)luaL_checknumber(L, 5) * sxScale, rw1 = (float)luaL_checknumber(L, 6) * sxScale;
    const uint16_t grassCol = (uint16_t)luaL_checkinteger(L, 7);
    const uint16_t curbCol  = (uint16_t)luaL_checkinteger(L, 8);
    const uint16_t roadCol  = (uint16_t)luaL_checkinteger(L, 9);
    const uint16_t lineCol  = (uint16_t)luaL_optinteger(L, 10, 0);
    const uint16_t padCol   = (uint16_t)luaL_optinteger(L, 11, 0);
    const float    padLane  = (float)luaL_optnumber(L, 12, 0.0);
    const uint16_t pudCol   = (uint16_t)luaL_optinteger(L, 13, 0);
    const float    pudLane  = (float)luaL_optnumber(L, 14, 0.0);
    const bool     checkered = lua_toboolean(L, 15) != 0;
    if (yBot <= yTop) return 0;
    const int ys = (yTop < 0) ? 0 : yTop;
    const int ye = (yBot > s_fbH) ? s_fbH : yBot;
    if (ys >= ye) return 0;
    const float invSpan = 1.0f / (float)(yBot - yTop);
    for (int y = ys; y < ye; y++) {
        const float t = (float)(y - yTop) * invSpan;
        const int cx = (int)lrintf(x0 + (x1 - x0) * t);
        int rw = (int)lrintf(rw0 + (rw1 - rw0) * t); if (rw < 2) rw = 2;
        int cw = rw / 7; if (cw < 2) cw = 2;
        int cl0 = cx - rw - cw, rl = cx - rw, rr = cx + rw, cr1 = cx + rw + cw;
        if (cl0 < 0) cl0 = 0; else if (cl0 > s_fbW) cl0 = s_fbW;
        if (rl < cl0) rl = cl0; else if (rl > s_fbW) rl = s_fbW;
        if (rr < rl) rr = rl; else if (rr > s_fbW) rr = s_fbW;
        if (cr1 < rr) cr1 = rr; else if (cr1 > s_fbW) cr1 = s_fbW;
        uint16_t* row = s_fb + y * s_fbW;
        if (cl0 > 0) fillSpan32(row, 0, cl0, grassCol);
        if (rl > cl0) fillSpan32(row, cl0, rl, curbCol);
        if (rr > rl) {
            fillSpan32(row, rl, rr, roadCol);
            if (rw >= 14) {
                int ew = rw / 38; if (ew < 1) ew = 1;
                fillSpan32(row, rl, std::min(rr, rl + ew), 0xEF7Du);
                fillSpan32(row, std::max(rl, rr - ew), rr, 0xEF7Du);
            }
            if (checkered && rw >= 6) {
                int checkW = std::max(3, rw / 4);
                bool inv = ((y >> 1) & 1) != 0;
                for (int sx = cx - rw, idx = 0; sx < cx + rw; sx += checkW, idx++) {
                    if (((idx & 1) != 0) ^ inv) {
                        fillSpan32(row, std::max(rl, sx), std::min(rr, sx + checkW), 0xFFFFu);
                    }
                }
            } else if (lineCol != 0 && rw >= 14) {
                int lw = std::max(1, rw / 44);
                int lx1 = cx - rw / 3, lx2 = cx + rw / 3;
                fillSpan32(row, std::max(rl, lx1 - lw), std::min(rr, lx1 + lw + 1), lineCol);
                fillSpan32(row, std::max(rl, lx2 - lw), std::min(rr, lx2 + lw + 1), lineCol);
            }
            if (padCol != 0 && rw >= 8) {
                int pcx = cx + (int)lrintf(padLane * (float)rw);
                int pw = std::max(5, (rw * 24) / 100);
                int a0 = std::max(rl, pcx - pw), a1 = std::min(rr, pcx + pw);
                fillSpan32(row, a0, a1, 0x18E3u);
                int inA0 = std::max(rl, pcx - pw + 1), inA1 = std::min(rr, pcx + pw - 1);
                if (inA1 > inA0) {
                    fillSpan32(row, inA0, inA1, padCol);
                    int chevShift = ((y >> 1) & 3) * std::max(1, pw / 4);
                    int cSpan = std::max(2, pw / 2 - chevShift / 2);
                    fillSpan32(row, std::max(inA0, pcx - cSpan), std::min(inA1, pcx + cSpan), 0xFFFFu);
                }
            }
            if (pudCol != 0 && rw >= 10) {
                float oval = sinf(t * 3.14159265f);
                if (oval > 0.14f) {
                    int wcx = cx + (int)lrintf(pudLane * (float)rw);
                    int ww = std::max(4, (int)lrintf((float)rw * 0.27f * oval));
                    fillSpan32(row, std::max(rl, wcx - ww), std::min(rr, wcx + ww), 0x09ADu);
                    if (ww >= 4) fillSpan32(row, std::max(rl, wcx - ww + 1), std::min(rr, wcx + ww - 1), pudCol);
                    if (oval > 0.55f && oval < 0.78f && ww >= 6) {
                        int rw2 = std::max(2, ww / 3);
                        fillSpan32(row, std::max(rl, wcx - rw2), std::min(rr, wcx + rw2), 0xDFFFu);
                    }
                }
            }
        }
        if (cr1 > rr) fillSpan32(row, rr, cr1, curbCol);
        if (cr1 < s_fbW) fillSpan32(row, cr1, s_fbW, grassCol);
    }
    return 0;
}

static int l_gfx_sprite_3d(lua_State* L) {
    if (!s_fb) return 0;
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used) return 0;
    const DecodedPng& png = s_sprites[id].png;
    if (!png.rgb || !png.alpha || png.w <= 0 || png.h <= 0) return 0;
    const float scFb = s_splitActive ? ((float)s_fbH / (float)BUF_H) : ((float)s_fbW / (float)BUF_W);
    const int cx = sxMap((int)lrintf((float)luaL_checknumber(L, 2)));
    const int bottomY = syMap((int)lrintf((float)luaL_checknumber(L, 3)));
    float scale = (float)luaL_checknumber(L, 4) * scFb;
    const float shearPx = (float)luaL_optnumber(L, 5, 0.0) * scFb;
    const int clipY = syMap((int)luaL_optinteger(L, 6, BUF_H));
    const bool flipX = lua_toboolean(L, 7) != 0;
    if (scale < 0.05f) scale = 0.05f; if (scale > 9.0f) scale = 9.0f;
    const int sw = std::max(1, (int)lrintf((float)png.w * scale));
    const int sh = std::max(1, (int)lrintf((float)png.h * scale));
    const int by0 = bottomY - sh;
    const int yClipEnd = (clipY > 0 && clipY < s_fbH) ? clipY : s_fbH;
    const int y0 = std::max(0, by0), y1 = std::min(yClipEnd, bottomY);
    if (y0 >= y1) return 0;
    const int step = std::max(1, (int)(65536.0f / scale));
    const int halfSw = sw >> 1;
    const float invSh = 1.0f / (float)sh;
    for (int dy = y0; dy < y1; dy++) {
        const float u = (float)(dy - by0) * invSh;
        int sy = (int)(u * (float)png.h);
        if ((unsigned)sy >= (unsigned)png.h) continue;
        const int rowCx = cx + (shearPx != 0.0f ? (int)lrintf((1.0f - u) * shearPx) : 0);
        const int bx0 = rowCx - halfSw;
        const int x0 = std::max(0, bx0), x1 = std::min(s_fbW, bx0 + sw);
        if (x0 >= x1) continue;
        uint16_t* dstRow = s_fb + dy * s_fbW;
        const int stepX = flipX ? -step : step;
        int curX = flipX ? ((png.w << 16) - 1 - (x0 - bx0) * step) : ((x0 - bx0) * step);
        const uint16_t* rgbRow = png.rgb + sy * png.w;
        const uint8_t*  alpRow = png.alpha + sy * png.w;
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
    return 0;
}

static int l_gfx_sprite_size(lua_State* L) {
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used) {
        lua_pushinteger(L, 0); lua_pushinteger(L, 0); return 2;
    }
    lua_pushinteger(L, s_sprites[id].png.w);
    lua_pushinteger(L, s_sprites[id].png.h);
    return 2;
}

static int l_gfx_recolor_paint(lua_State* L) {
    const int srcIdx = (int)luaL_checkinteger(L, 1) - 1;
    int tgtR = (int)luaL_checkinteger(L, 2); if (tgtR < 0) tgtR = 0; if (tgtR > 255) tgtR = 255;
    int tgtG = (int)luaL_checkinteger(L, 3); if (tgtG < 0) tgtG = 0; if (tgtG > 255) tgtG = 255;
    int tgtB = (int)luaL_checkinteger(L, 4); if (tgtB < 0) tgtB = 0; if (tgtB > 255) tgtB = 255;
    const int optDst = (int)luaL_optinteger(L, 5, 0) - 1;
    if (srcIdx < 0 || srcIdx >= MAX_LUA_SPRITES || !s_sprites[srcIdx].used) { lua_pushnil(L); return 1; }
    const SpriteSlot& src = s_sprites[srcIdx];
    if (!src.png.rgb || !src.png.alpha || src.png.w <= 0 || src.png.h <= 0) { lua_pushnil(L); return 1; }
    const int w = src.png.w, h = src.png.h;
    const size_t nPix = (size_t)w * (size_t)h;
    int dstIdx = -1; bool reuse = false;
    if (optDst >= 0 && optDst < MAX_LUA_SPRITES && optDst != srcIdx && s_sprites[optDst].used) {
        dstIdx = optDst;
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
        dstPng.rgb   = (uint16_t*)malloc(nPix * sizeof(uint16_t));
        dstPng.alpha = (uint8_t*)malloc(nPix);
        if (!dstPng.rgb || !dstPng.alpha) { GameMedia_FreePng(dstPng); lua_pushnil(L); return 1; }
        dstPng.w = w; dstPng.h = h;
        dstPng.rowX0 = nullptr; dstPng.rowX1 = nullptr;
        dstPng.cropY0 = 0; dstPng.cropY1 = h;
    }
    if (src.png.rowX0 && src.png.rowX1) {
        if (!dstPng.rowX0 || !dstPng.rowX1) {
            uint16_t* spans = (uint16_t*)malloc((size_t)h * 2 * sizeof(uint16_t));
            if (spans) {
                dstPng.rowX0 = spans; dstPng.rowX1 = spans + h;
            }
        }
        if (dstPng.rowX0 && dstPng.rowX1) {
            memcpy(dstPng.rowX0, src.png.rowX0, (size_t)h * 2 * sizeof(uint16_t));
            dstPng.cropY0 = src.png.cropY0; dstPng.cropY1 = src.png.cropY1;
        }
    } else {
        if (dstPng.rowX0) { free(dstPng.rowX0); dstPng.rowX0 = nullptr; dstPng.rowX1 = nullptr; }
        dstPng.cropY0 = 0; dstPng.cropY1 = h;
    }
    memcpy(dstPng.alpha, src.png.alpha, nPix);
    for (size_t i = 0; i < nPix; i++) {
        const uint16_t c = src.png.rgb[i];
        const int r8 = ((c >> 11) & 31) * 255 / 31;
        const int g8 = ((c >> 5)  & 63) * 255 / 63;
        const int b8 = (c & 31)         * 255 / 31;
        const int maxGB = std::max(g8, b8), minGB = std::min(g8, b8);
        if (src.png.alpha[i] > 16 && r8 > 68 && (r8 - maxGB) > 28 &&
            (r8 * 100 > g8 * 145) && (r8 * 100 > b8 * 135)) {
            float lum = (float)r8 / 212.0f;
            if (lum < 0.20f) lum = 0.20f; else if (lum > 1.22f) lum = 1.22f;
            const float sat = fminf(1.0f, (float)(r8 - minGB) / (float)(r8 > 1 ? r8 : 1));
            const float hi  = (float)minGB;
            const float baseBlend = hi * (1.0f - sat * 0.88f) + hi * 0.24f;
            int nr = (int)lrintf(baseBlend + (float)tgtR * lum * sat);
            int ng = (int)lrintf(baseBlend + (float)tgtG * lum * sat);
            int nb = (int)lrintf(baseBlend + (float)tgtB * lum * sat);
            if (nr < 0) nr = 0; if (nr > 255) nr = 255;
            if (ng < 0) ng = 0; if (ng > 255) ng = 255;
            if (nb < 0) nb = 0; if (nb > 255) nb = 255;
            dstPng.rgb[i] = GameGfx::c565((uint8_t)nr, (uint8_t)ng, (uint8_t)nb);
        } else {
            dstPng.rgb[i] = c;
        }
    }
    s_sprites[dstIdx].used = true;
    lua_pushinteger(L, dstIdx + 1);
    return 1;
}

static int l_gfx_bg_scroll(lua_State* L) {
    if (!s_fb) return 0;
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used) return 0;
    const DecodedPng& png = s_sprites[id].png;
    if (!png.rgb || png.w == 0 || png.h == 0) return 0;
    const int y0 = syMap((int)lrintf((float)luaL_checknumber(L, 2)));
    const int scrollX = (int)lrintf((float)luaL_optnumber(L, 3, 0.0));
    const int targetH = shMap(0, std::max(1, (int)luaL_optinteger(L, 4, png.h)));
    const int ys = std::max(0, y0), ye = std::min(s_fbH, y0 + targetH);
    if (ys >= ye) return 0;
    const int srcW = png.w, srcH = png.h;
    const int shift = ((scrollX % srcW) + srcW) % srcW;
    for (int y = ys; y < ye; y++) {
        const int sy = std::min(srcH - 1, ((y - y0) * srcH) / targetH);
        const uint16_t* srcRow = png.rgb + sy * srcW;
        uint16_t* dstRow = s_fb + y * s_fbW;
        if (s_fbW <= BUF_W) {
            int dstX = 0;
            const int first = std::min(s_fbW, srcW - shift);
            memcpy(dstRow, srcRow + shift, (size_t)first * sizeof(uint16_t));
            dstX += first;
            while (dstX < s_fbW) {
                const int chunk = std::min(s_fbW - dstX, srcW);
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

// ---------- r3d.* bindings ----------
static int l_r3d_clear(lua_State*) { LuaRenderer3D::clear(); return 0; }
static int l_r3d_finalize(lua_State*) { LuaRenderer3D::finalize(); return 0; }

static int l_r3d_gen_tex(lua_State* L) {
    LuaRenderer3D::genTex((int)luaL_checkinteger(L, 1), luaL_checkstring(L, 2),
                          (uint16_t)luaL_checkinteger(L, 3), (uint16_t)luaL_checkinteger(L, 4));
    return 0;
}

static int l_r3d_load_tex(lua_State* L) {
    const int slot = (int)luaL_checkinteger(L, 1);
    const char* rel = luaL_checkstring(L, 2);
    std::vector<uint8_t> raw;
    if (!readGameFile(rel, raw)) { lua_pushboolean(L, 0); return 1; }
    DecodedPng png;
    bool ok = GameMedia_DecodePng(raw.data(), raw.size(), png, 128, 128);
    if (ok) ok = LuaRenderer3D::setTexFromPng(slot, png);
    GameMedia_FreePng(png);
    lua_pushboolean(L, ok ? 1 : 0);
    return 1;
}

static int l_r3d_set_tex_scroll(lua_State* L) {
    LuaRenderer3D::setTexScroll((int)luaL_checkinteger(L, 1),
                                (float)luaL_checknumber(L, 2), (float)luaL_checknumber(L, 3));
    return 0;
}

static int l_r3d_add_tri(lua_State* L) {
    float x[3] = { (float)luaL_checknumber(L, 1), (float)luaL_checknumber(L, 4), (float)luaL_checknumber(L, 7) };
    float y[3] = { (float)luaL_checknumber(L, 2), (float)luaL_checknumber(L, 5), (float)luaL_checknumber(L, 8) };
    float z[3] = { (float)luaL_checknumber(L, 3), (float)luaL_checknumber(L, 6), (float)luaL_checknumber(L, 9) };
    uint16_t col = (uint16_t)luaL_checkinteger(L, 10);
    float maxDist = (float)luaL_optnumber(L, 11, 0.0);
    uint8_t flags = (uint8_t)luaL_optinteger(L, 12, 1);
    uint8_t texId = (uint8_t)luaL_optinteger(L, 13, 0);
    LuaRenderer3D::addTri(x, y, z, col, maxDist, flags, texId);
    return 0;
}

static int l_r3d_add_quad(lua_State* L) {
    float x[4] = { (float)luaL_checknumber(L, 1), (float)luaL_checknumber(L, 4), (float)luaL_checknumber(L, 7), (float)luaL_checknumber(L, 10) };
    float y[4] = { (float)luaL_checknumber(L, 2), (float)luaL_checknumber(L, 5), (float)luaL_checknumber(L, 8), (float)luaL_checknumber(L, 11) };
    float z[4] = { (float)luaL_checknumber(L, 3), (float)luaL_checknumber(L, 6), (float)luaL_checknumber(L, 9), (float)luaL_checknumber(L, 12) };
    LuaRenderer3D::addQuad(x, y, z, (uint16_t)luaL_checkinteger(L, 13),
                           (float)luaL_optnumber(L, 14, 0.0), (uint8_t)luaL_optinteger(L, 15, 1));
    return 0;
}

static int l_r3d_add_quad_tex(lua_State* L) {
    float x[4] = { (float)luaL_checknumber(L, 1), (float)luaL_checknumber(L, 4), (float)luaL_checknumber(L, 7), (float)luaL_checknumber(L, 10) };
    float y[4] = { (float)luaL_checknumber(L, 2), (float)luaL_checknumber(L, 5), (float)luaL_checknumber(L, 8), (float)luaL_checknumber(L, 11) };
    float z[4] = { (float)luaL_checknumber(L, 3), (float)luaL_checknumber(L, 6), (float)luaL_checknumber(L, 9), (float)luaL_checknumber(L, 12) };
    LuaRenderer3D::addQuadTex(x, y, z, (uint16_t)luaL_checkinteger(L, 13),
                              (float)luaL_optnumber(L, 14, 0.0), (uint8_t)luaL_optinteger(L, 15, 1),
                              (uint8_t)luaL_optinteger(L, 16, 0),
                              (float)luaL_optnumber(L, 17, 1.0), (float)luaL_optnumber(L, 18, 1.0));
    return 0;
}

static int l_r3d_add_box(lua_State* L) {
    LuaRenderer3D::addBox((float)luaL_checknumber(L, 1), (float)luaL_checknumber(L, 2), (float)luaL_checknumber(L, 3),
                          (float)luaL_checknumber(L, 4), (float)luaL_checknumber(L, 5), (float)luaL_checknumber(L, 6),
                          (uint16_t)luaL_checkinteger(L, 7), (uint16_t)luaL_checkinteger(L, 8),
                          (uint16_t)luaL_checkinteger(L, 9), (uint16_t)luaL_checkinteger(L, 10),
                          (float)luaL_optnumber(L, 11, 0.0), (uint8_t)luaL_optinteger(L, 12, 63),
                          (uint8_t)luaL_optinteger(L, 13, 0));
    return 0;
}

static int l_r3d_add_box_tex(lua_State* L) {
    LuaRenderer3D::addBoxTex((float)luaL_checknumber(L, 1), (float)luaL_checknumber(L, 2), (float)luaL_checknumber(L, 3),
                             (float)luaL_checknumber(L, 4), (float)luaL_checknumber(L, 5), (float)luaL_checknumber(L, 6),
                             (uint16_t)luaL_checkinteger(L, 7), (uint16_t)luaL_checkinteger(L, 8),
                             (uint16_t)luaL_checkinteger(L, 9), (uint16_t)luaL_checkinteger(L, 10),
                             (float)luaL_optnumber(L, 11, 0.0), (uint8_t)luaL_optinteger(L, 12, 63),
                             (uint8_t)luaL_optinteger(L, 13, 0),
                             (uint8_t)luaL_optinteger(L, 14, 0), (uint8_t)luaL_optinteger(L, 15, 0),
                             (float)luaL_optnumber(L, 16, 0.12));
    return 0;
}

static int l_r3d_add_quad_sprite(lua_State* L) {
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used || !s_sprites[id].png.rgb) return 0;
    float x[4] = { (float)luaL_checknumber(L, 2), (float)luaL_checknumber(L, 5), (float)luaL_checknumber(L, 8), (float)luaL_checknumber(L, 11) };
    float y[4] = { (float)luaL_checknumber(L, 3), (float)luaL_checknumber(L, 6), (float)luaL_checknumber(L, 9), (float)luaL_checknumber(L, 12) };
    float z[4] = { (float)luaL_checknumber(L, 4), (float)luaL_checknumber(L, 7), (float)luaL_checknumber(L, 10), (float)luaL_checknumber(L, 13) };
    LuaRenderer3D::addQuadSprite(&s_sprites[id].png, x, y, z,
                                 (float)luaL_optnumber(L, 14, 0.0), (uint8_t)luaL_optinteger(L, 15, 2));
    return 0;
}

static int l_r3d_add_prop(lua_State* L) {
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used || !s_sprites[id].png.rgb) return 0;
    LuaRenderer3D::addProp(&s_sprites[id].png,
                           (float)luaL_checknumber(L, 2), (float)luaL_checknumber(L, 3), (float)luaL_checknumber(L, 4),
                           (float)luaL_checknumber(L, 5), (float)luaL_optnumber(L, 6, 140.0),
                           lua_toboolean(L, 7) != 0);
    return 0;
}

static void applyResMode(int mode) {
    s_resMode3d = mode;
    if (mode == 1)      { s_fbW = 320;  s_fbH = 166; }
    else if (mode == 2) { s_fbW = 512;  s_fbH = 264; }
    else if (mode == 4) { s_fbW = 800;  s_fbH = 412; }
    else if (mode == 5) { s_fbW = 960;  s_fbH = 496; }
    else if (mode >= 6 && mode <= 8) { s_fbW = 1280; s_fbH = 664; }
    else if (mode == 9) { s_fbW = 1920; s_fbH = 996; }
    else                { s_fbW = BUF_W; s_fbH = BUF_H; }
}

static int l_r3d_max_res(lua_State* L) {
    lua_pushinteger(L, 9);
    return 1;
}

static int l_r3d_set_res(lua_State* L) {
    int mode = (int)luaL_checkinteger(L, 1);
    if (mode < 1) mode = 1; if (mode > 9) mode = 9;
    s_resMode3d = mode;
    LuaRenderer3D::setResolutionMode(mode);
    return 0;
}

static int l_r3d_set_dist_scale(lua_State* L) {
    float mult = (float)luaL_optnumber(L, 1, 1.0);
    LuaRenderer3D::setDistScale(mult);
    return 0;
}

static int l_r3d_render(lua_State* L) {
    if (!s_splitActive) {
        applyResMode(s_resMode3d);
    }
    if (!s_fb) return 0;
    float camX = (float)luaL_checknumber(L, 1), camY = (float)luaL_checknumber(L, 2), camZ = (float)luaL_checknumber(L, 3);
    float yaw  = (float)luaL_checknumber(L, 4), pitch = (float)luaL_checknumber(L, 5);
    float fov  = (float)luaL_optnumber(L, 6, 280.0);
    uint16_t bgCol = (uint16_t)luaL_optinteger(L, 7, 0);
    const float fovScale = s_splitActive ? ((float)s_fbH / (float)BUF_H) : ((float)s_fbW / (float)BUF_W);
    float effFov = fov * fovScale;
    LuaRenderer3D::render(s_fb, s_fbW, s_fbH, camX, camY, camZ, yaw, pitch, effFov, bgCol);
    return 0;
}

static int l_r3d_sprite(lua_State* L) {
    if (!s_fb) { lua_pushboolean(L, 0); return 1; }
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    if (id < 0 || id >= MAX_LUA_SPRITES || !s_sprites[id].used || !s_sprites[id].png.rgb) {
        lua_pushboolean(L, 0); return 1;
    }
    float sx = 0, sy = 0, sc = 0;
    bool ok = LuaRenderer3D::drawSpritePng(
        s_fb, s_fbW, s_fbH, s_sprites[id].png,
        (float)luaL_checknumber(L, 2), (float)luaL_checknumber(L, 3), (float)luaL_checknumber(L, 4),
        (float)luaL_checknumber(L, 5), (float)luaL_optnumber(L, 6, 0.0),
        lua_toboolean(L, 7) != 0, sx, sy, sc, (float)luaL_optnumber(L, 8, 0.0));
    if (!ok) { lua_pushboolean(L, 0); return 1; }
    const float invX = (float)BUF_W / (float)s_fbW;
    const float invY = (float)BUF_H / (float)s_fbH;
    lua_pushboolean(L, 1);
    lua_pushnumber(L, sx * invX);
    lua_pushnumber(L, sy * invY);
    lua_pushnumber(L, sc * invY);
    return 4;
}

static int l_r3d_project(lua_State* L) {
    const float wx = (float)luaL_checknumber(L, 1);
    const float wy = (float)luaL_checknumber(L, 2);
    const float wz = (float)luaL_checknumber(L, 3);
    const bool zTest = lua_isnoneornil(L, 4) ? true : (lua_toboolean(L, 4) != 0);
    float sx = 0, sy = 0, vz = 0, sc = 0;
    const bool ok = zTest ? LuaRenderer3D::projectVisible(wx, wy, wz, sx, sy, vz, sc)
                          : LuaRenderer3D::project(wx, wy, wz, sx, sy, vz, sc);
    if (!ok) { lua_pushboolean(L, 0); return 1; }
    const float invX = (float)BUF_W / (float)s_fbW;
    const float invY = (float)BUF_H / (float)s_fbH;
    lua_pushboolean(L, 1);
    lua_pushnumber(L, sx * invX);
    lua_pushnumber(L, sy * invY);
    lua_pushnumber(L, sc * (s_splitActive ? invY : invX));
    return 4;
}

static int l_r3d_stats(lua_State* L) {
    int q = 0, t = 0;
    LuaRenderer3D::getStats(q, t);
    lua_pushinteger(L, q);
    lua_pushinteger(L, t);
    lua_pushnumber(L, (double)LuaRenderer3D::getLastRenderUs() * 0.001);
    return 3;
}

static int l_r3d_set_fog(lua_State* L) {
    LuaRenderer3D::setFog((float)luaL_optnumber(L, 1, 9.0),
                          (float)luaL_optnumber(L, 2, 1.9),
                          (int)luaL_optinteger(L, 3, 186));
    return 0;
}

static int l_r3d_set_sky_pano(lua_State* L) {
    const DecodedPng* png = nullptr;
    if (lua_isinteger(L, 1)) {
        const int id = (int)lua_tointeger(L, 1) - 1;
        if (id >= 0 && id < MAX_LUA_SPRITES && s_sprites[id].used && s_sprites[id].png.rgb) {
            png = &s_sprites[id].png;
        }
    }
    const uint16_t topCol    = (uint16_t)luaL_optinteger(L, 2, 0x7E3Fu);
    const uint16_t groundCol = (uint16_t)luaL_optinteger(L, 3, 0x2467u);
    const float    bias      = (float)luaL_optnumber(L, 4, 0.0);
    LuaRenderer3D::setSkyPanorama(png, topCol, groundCol, bias);
    return 0;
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

// ---------- input.* bindings ----------
static int l_in_left(lua_State* L)          { lua_pushboolean(L, s_inLeft); return 1; }
static int l_in_right(lua_State* L)         { lua_pushboolean(L, s_inRight); return 1; }
static int l_in_up(lua_State* L)            { lua_pushboolean(L, s_inUp); return 1; }
static int l_in_down(lua_State* L)          { lua_pushboolean(L, s_inDown); return 1; }
static int l_in_jump(lua_State* L)          { lua_pushboolean(L, s_inJump); return 1; }
static int l_in_action(lua_State* L)        { lua_pushboolean(L, s_inAction); return 1; }
static int l_in_jump_pressed(lua_State* L)  { lua_pushboolean(L, s_edgeJump); return 1; }
static int l_in_action_pressed(lua_State* L){ lua_pushboolean(L, s_edgeAction); return 1; }
static int l_in_drift(lua_State* L)         { lua_pushboolean(L, s_inDrift); return 1; }
static int l_in_drift_pressed(lua_State* L) { lua_pushboolean(L, s_edgeDrift); return 1; }
static int l_in_drift_released(lua_State* L){ lua_pushboolean(L, s_edgeDriftRel); return 1; }
static int l_in_brake(lua_State* L)         { lua_pushboolean(L, s_inBrake); return 1; }
static int l_in_item(lua_State* L)          { lua_pushboolean(L, s_inItem); return 1; }
static int l_in_item_pressed(lua_State* L)  { lua_pushboolean(L, s_edgeItem); return 1; }
static int l_in_source(lua_State* L)        { lua_pushstring(L, lelaInputSourceName(s_inSource)); return 1; }
static int l_in_steer_axis(lua_State* L)    { lua_pushnumber(L, (double)s_steerAxis); return 1; }
static int l_in_has_gamepad(lua_State* L)    { lua_pushboolean(L, s_hasGamepad ? 1 : 0); return 1; }
static int l_in_back_pressed(lua_State* L)   { lua_pushboolean(L, s_edgeBack ? 1 : 0); return 1; }
static int l_in_confirm_pressed(lua_State* L){ lua_pushboolean(L, s_edgeConfirm ? 1 : 0); return 1; }
static int l_in_start_pressed(lua_State* L)  { lua_pushboolean(L, s_edgeStart ? 1 : 0); return 1; }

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
static int l_in_key(lua_State* L) { lua_pushnil(L); return 1; }

// ---------- sfx.* bindings ----------
static int l_sfx_play(lua_State* L) { LelaHostAudio::playByName(luaL_checkstring(L, 1)); return 0; }
static int l_sfx_bgm(lua_State* L)  { LelaHostAudio::setBgm(lua_toboolean(L, 1) != 0); return 0; }
static int l_sfx_bgm_load(lua_State* L) {
    const char* rel = lua_isnil(L, 1) ? nullptr : luaL_checkstring(L, 1);
    LelaHostAudio::clearCustomBgm();
    if (s_bgmWav.used) { GameMedia_FreeWav(s_bgmWav.wav); s_bgmWav = WavSlot(); }
    if (!rel || rel[0] == '\0') { lua_pushboolean(L, 0); return 1; }
    std::vector<uint8_t> raw;
    if (!readGameFile(rel, raw)) { lua_pushboolean(L, 0); return 1; }
    if (!GameMedia_DecodeWav(raw.data(), raw.size(), s_bgmWav.wav)) { lua_pushboolean(L, 0); return 1; }
    s_bgmWav.used = true;
    LelaHostAudio::setCustomBgm(s_bgmWav.wav.pcm, s_bgmWav.wav.samples, s_bgmWav.wav.rate);
    lua_pushboolean(L, 1);
    return 1;
}
static int l_sfx_bgm_tempo(lua_State* L) {
    LelaHostAudio::setBgmTempo((float)luaL_optnumber(L, 1, 1.0));
    return 0;
}
static int l_sfx_tone(lua_State* L) {
    LelaHostAudio::playTone((uint16_t)luaL_checkinteger(L, 1), (uint32_t)luaL_optinteger(L, 2, 100));
    return 0;
}
static int l_sfx_load_wav(lua_State* L) {
    const char* rel = luaL_checkstring(L, 1);
    int slot = -1;
    for (int i = 0; i < MAX_LUA_WAVS; i++) if (!s_wavs[i].used) { slot = i; break; }
    if (slot < 0) { lua_pushnil(L); return 1; }
    std::vector<uint8_t> raw;
    if (!readGameFile(rel, raw)) { lua_pushnil(L); return 1; }
    if (!GameMedia_DecodeWav(raw.data(), raw.size(), s_wavs[slot].wav)) { lua_pushnil(L); return 1; }
    s_wavs[slot].used = true;
    lua_pushinteger(L, slot + 1);
    return 1;
}
static int l_sfx_play_wav(lua_State* L) {
    const int id = (int)luaL_checkinteger(L, 1) - 1;
    const bool loop = lua_toboolean(L, 2) != 0;
    if (id >= 0 && id < MAX_LUA_WAVS && s_wavs[id].used) {
        LelaHostAudio::playRawPcm(s_wavs[id].wav.pcm, s_wavs[id].wav.samples, s_wavs[id].wav.rate, loop);
    }
    return 0;
}
static int l_sfx_stop(lua_State*) { LelaHostAudio::stopAll(); return 0; }
static int l_sfx_engine(lua_State* L) {
    const int kartIdx = (int)luaL_optinteger(L, 1, 1);
    const float rpm01 = (float)luaL_optnumber(L, 2, 0.14);
    float load01 = 0.35f, drift01 = 0.0f, boost01 = 0.0f, shiftCut01 = 0.0f;
    float tunnel01 = 0.0f, limiter01 = 0.0f;
    bool active = true;
    if (lua_gettop(L) <= 4 && lua_isboolean(L, 3)) {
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
    LelaHostAudio::setEngine(kartIdx, rpm01, load01, drift01, boost01, shiftCut01, tunnel01, limiter01, active, air01);
    return 0;
}
static int l_gfx_split_begin(lua_State* L) {
    int cols = (int)luaL_optinteger(L, 1, 1);
    int rows = (int)luaL_optinteger(L, 2, 2);
    if (cols < 1) cols = 1; if (cols > 2) cols = 2;
    if (rows < 1) rows = 1; if (rows > 2) rows = 2;
    s_splitOutW = BUF_W * 2; // 1280
    s_splitOutH = BUF_H * 2; // 664
    if (!s_splitFb) {
        s_splitFb = (uint16_t*)calloc((size_t)s_splitOutW * (size_t)s_splitOutH, sizeof(uint16_t));
    }
    if (!s_splitFb) { lua_pushboolean(L, 0); return 1; }
    memset(s_splitFb, 0, (size_t)s_splitOutW * (size_t)s_splitOutH * sizeof(uint16_t));
    s_splitCols = cols;
    s_splitRows = rows;
    s_fbW = s_splitOutW / cols;
    s_fbH = s_splitOutH / rows;
    s_splitActive = true;
    lua_pushboolean(L, 1);
    return 1;
}

static int l_gfx_split_capture(lua_State* L) {
    if (!s_splitActive || !s_splitFb || !s_fb) return 0;
    const int idx = (int)luaL_optinteger(L, 1, 0);
    const int total = s_splitCols * s_splitRows;
    if (idx < 0 || idx >= total) return 0;
    const int col = idx % s_splitCols;
    const int row = idx / s_splitCols;
    const int cw = s_splitOutW / s_splitCols;
    const int ch = s_splitOutH / s_splitRows;
    const int dstX = col * cw;
    const int dstY = row * ch;
    const int copyW = (s_fbW < cw) ? s_fbW : cw;
    const int copyH = (s_fbH < ch) ? s_fbH : ch;
    for (int y = 0; y < copyH; y++) {
        memcpy(s_splitFb + (size_t)(dstY + y) * s_splitOutW + dstX,
               s_fb + (size_t)y * s_fbW,
               (size_t)copyW * sizeof(uint16_t));
    }
    return 0;
}

static int l_gfx_split_end(lua_State*) {
    if (!s_splitActive || !s_splitFb || !s_fb) {
        s_splitActive = false;
        return 0;
    }
    // Feine dunkle Trennlinien zwischen den Splitscreen-Fenstern
    const uint16_t barCol = GameGfx::c565(18, 22, 32);
    if (s_splitCols == 2) {
        const int mx = s_splitOutW / 2;
        GameGfx::fillRect32(s_splitFb, s_splitOutW, s_splitOutH, mx - 1, 0, 3, s_splitOutH, barCol);
    }
    if (s_splitRows == 2) {
        const int my = s_splitOutH / 2;
        GameGfx::fillRect32(s_splitFb, s_splitOutW, s_splitOutH, 0, my - 1, s_splitOutW, 3, barCol);
    }
    memcpy(s_fb, s_splitFb, (size_t)s_splitOutW * (size_t)s_splitOutH * sizeof(uint16_t));
    s_fbW = s_splitOutW;
    s_fbH = s_splitOutH;
    s_splitActive = false;
    return 0;
}

static int l_sfx_engine_rival(lua_State* L) {
    const int slot    = (int)luaL_checkinteger(L, 1);
    const int kartIdx = (int)luaL_optinteger(L, 2, 1);
    const float rpm01 = (float)luaL_optnumber(L, 3, 0.25);
    const float gain  = (float)luaL_optnumber(L, 4, 0.0);
    const float dop   = (float)luaL_optnumber(L, 5, 1.0);
    const bool active = lua_isnone(L, 6) ? (gain > 0.005f) : (lua_toboolean(L, 6) != 0);
    LelaHostAudio::setRivalEngine(slot, kartIdx, rpm01, gain, dop, active);
    return 0;
}

static int l_sfx_set_levels(lua_State* L) {
    const float bgmGain = (float)luaL_optnumber(L, 1, 0.70);
    const float engGain = (float)luaL_optnumber(L, 2, 0.70);
    const float sfxGain = (float)luaL_optnumber(L, 3, 0.70);
    LelaHostAudio::setLevels(bgmGain, engGain, sfxGain);
    return 0;
}
static int l_sfx_set_engine_sample(lua_State* L) {
    const int kartIdx   = (int)luaL_checkinteger(L, 1);
    const int bandIdx   = (int)luaL_checkinteger(L, 2);
    const int wavId     = (int)luaL_checkinteger(L, 3) - 1;
    const float baseRpm = (float)luaL_optnumber(L, 4, 0.50);
    if (kartIdx < 1 || kartIdx > 4 || bandIdx < 1 || bandIdx > 4) return 0;
    if (wavId < 0 || wavId >= MAX_LUA_WAVS || !s_wavs[wavId].used) return 0;
    const DecodedWav& w = s_wavs[wavId].wav;
    LelaHostAudio::setEngineSample(kartIdx, bandIdx, w.pcm, w.samples, w.rate, baseRpm);
    return 0;
}

// ---------- game.* bindings ----------
static int l_game_time(lua_State* L) {
    lua_pushnumber(L, elapsedSec(s_startTp, std::chrono::steady_clock::now()));
    return 1;
}
static int l_game_fps(lua_State* L) {
    lua_pushnumber(L, (double)s_curFps);
    return 1;
}
static int l_game_high_score(lua_State* L) {
    auto it = s_kvStore.find("_highscore");
    lua_pushinteger(L, (it != s_kvStore.end()) ? it->second : 0);
    return 1;
}
static int l_game_save_score(lua_State* L) {
    int32_t sc = (int32_t)luaL_checkinteger(L, 1);
    if (sc > s_kvStore["_highscore"]) {
        s_kvStore["_highscore"] = sc;
        saveKvDisk();
        lua_pushboolean(L, 1);
    } else {
        lua_pushboolean(L, 0);
    }
    return 1;
}
static int l_game_load_kv(lua_State* L) {
    const char* key = luaL_checkstring(L, 1);
    int32_t defVal = (int32_t)luaL_optinteger(L, 2, 0);
    auto it = s_kvStore.find(key);
    lua_pushinteger(L, (it != s_kvStore.end()) ? it->second : defVal);
    return 1;
}
static int l_game_save_kv(lua_State* L) {
    const char* key = luaL_checkstring(L, 1);
    int32_t val = (int32_t)luaL_checkinteger(L, 2);
    s_kvStore[key] = val;
    saveKvDisk();
    return 0;
}
static int l_game_set_hud(lua_State* L) {
    const char* txt = luaL_optstring(L, 1, "");
    std::lock_guard<std::mutex> lk(s_stateMtx);
    s_hudText = txt ? txt : "";
    return 0;
}
static int l_game_exit(lua_State*) { s_exitRequested = true; return 0; }

static int l_game_load_module(lua_State* L) {
    const char* raw = luaL_checkstring(L, 1);
    if (!raw || !*raw) return luaL_error(L, "load_module: empty module path");
    std::string clean = raw;
    std::replace(clean.begin(), clean.end(), '\\', '/');
    while (!clean.empty() && clean[0] == '/') clean.erase(clean.begin());
    if (clean.empty() || clean.find("..") != std::string::npos) {
        return luaL_error(L, "load_module: invalid path '%s'", raw);
    }
    if (clean.size() < 4 || clean.compare(clean.size() - 4, 4, ".lua") != 0) {
        clean += ".lua";
    }

    luaL_getsubtable(L, LUA_REGISTRYINDEX, "_lela_mod_cache");
    lua_getfield(L, -1, clean.c_str());
    if (!lua_isnil(L, -1)) {
        lua_remove(L, -2);
        return 1;
    }
    lua_pop(L, 1);

    std::vector<uint8_t> code;
    if (!readGameFile(clean.c_str(), code)) {
        lua_pop(L, 1);
        return luaL_error(L, "load_module: '%s' not found", clean.c_str());
    }
    if (luaL_loadbuffer(L, (const char*)code.data(), code.size(), clean.c_str()) != LUA_OK) {
        return lua_error(L);
    }
    lua_call(L, 0, 1);
    if (lua_isnil(L, -1)) {
        lua_pop(L, 1);
        lua_pushboolean(L, 1);
    }
    lua_pushvalue(L, -1);
    lua_setfield(L, -3, clean.c_str());
    lua_remove(L, -2);
    return 1;
}

// ---------- imu.* bindings ----------
static int l_imu_available(lua_State* L) {
    std::lock_guard<std::mutex> lk(s_inMtx);
    lua_pushboolean(L, s_imuAvail ? 1 : 0);
    return 1;
}
static int l_imu_calibrate(lua_State* L) {
    std::lock_guard<std::mutex> lk(s_inMtx);
    // Lenk-Nullpunkt nur uebernehmen, wenn das Geraet beim Start halbwegs gerade gehalten wird
    if (fabsf(s_imuSteer) < 0.28f) s_imuBiasS = s_imuSteer;
    s_imuBiasP = s_imuPitch;
    lua_pushboolean(L, s_imuAvail ? 1 : 0);
    return 1;
}
static int l_imu_read(lua_State* L) {
    std::lock_guard<std::mutex> lk(s_inMtx);
    if (!s_imuAvail) {
        lua_pushnumber(L, 0.0); lua_pushnumber(L, 0.0); lua_pushboolean(L, 0);
        return 3;
    }
    float st = (s_imuSteer - s_imuBiasS) * 1.45f;
    float pb = (s_imuPitch - s_imuBiasP) * 1.65f;
    if (st < -1.0f) st = -1.0f; else if (st > 1.0f) st = 1.0f;
    if (pb < -1.0f) pb = -1.0f; else if (pb > 1.0f) pb = 1.0f;
    bool tap = s_imuTapEdge;
    s_imuTapEdge = false;
    lua_pushnumber(L, (double)st);
    lua_pushnumber(L, (double)pb);
    lua_pushboolean(L, tap ? 1 : 0);
    return 3;
}

// ---------- net.* bindings ----------
static int l_net_open(lua_State* L) {
    uint16_t port = (uint16_t)luaL_optinteger(L, 1, 42110);
    lua_pushboolean(L, LelaHostNet::open(port) ? 1 : 0);
    return 1;
}
static int l_net_close(lua_State*) { LelaHostNet::close(); return 0; }
static int l_net_send(lua_State* L) {
    const char* ip = luaL_checkstring(L, 1);
    uint16_t port = (uint16_t)luaL_checkinteger(L, 2);
    size_t len = 0;
    const char* data = luaL_checklstring(L, 3, &len);
    lua_pushboolean(L, LelaHostNet::send(ip, port, data, len) ? 1 : 0);
    return 1;
}
static int l_net_recv(lua_State* L) {
    char buf[512], ip[32] = {};
    uint16_t port = 0;
    int n = LelaHostNet::recv(buf, sizeof(buf), ip, sizeof(ip), &port);
    if (n <= 0) { lua_pushnil(L); return 1; }
    lua_pushlstring(L, buf, (size_t)n);
    lua_pushstring(L, ip);
    lua_pushinteger(L, (lua_Integer)port);
    return 3;
}
static int l_net_local_ip(lua_State* L) {
    lua_pushstring(L, LelaHostNet::getLocalIp().c_str());
    return 1;
}
static int l_net_device_name(lua_State* L) {
    lua_pushstring(L, s_deviceName.c_str());
    return 1;
}

static int l_lua_print(lua_State* L) {
    int n = lua_gettop(L);
    std::string msg;
    for (int i = 1; i <= n; i++) {
        size_t len = 0;
        const char* s = luaL_tolstring(L, i, &len);
        if (i > 1) msg += '\t';
        if (s) msg.append(s, len);
        lua_pop(L, 1);
    }
    LELA_LOGI("[Lua] %s", msg.c_str());
    return 0;
}

static void registerLuaApi(lua_State* L) {
    static const luaL_Reg gfxLib[] = {
        { "width", l_gfx_width }, { "height", l_gfx_height }, { "rgb", l_gfx_rgb },
        { "clear", l_gfx_clear }, { "gradient", l_gfx_gradient }, { "rect", l_gfx_rect },
        { "rect_outline", l_gfx_rect_outline }, { "rect_alpha", l_gfx_rect_alpha },
        { "circle", l_gfx_circle }, { "line", l_gfx_line }, { "text", l_gfx_text },
        { "text_width", l_gfx_text_width }, { "load_sprite", l_gfx_load_sprite },
        { "free_sprite", l_gfx_free_sprite }, { "set_filter", l_gfx_set_filter },
        { "save_screenshot", l_gfx_save_screenshot },
        { "builtin_sprite", l_gfx_builtin_sprite }, { "sprite", l_gfx_sprite },
        { "sprite_3d", l_gfx_sprite_3d }, { "sprite_size", l_gfx_sprite_size },
        { "recolor_paint", l_gfx_recolor_paint }, { "road_seg", l_gfx_road_seg },
        { "bg_scroll", l_gfx_bg_scroll },
        { "split_begin", l_gfx_split_begin }, { "split_capture", l_gfx_split_capture },
        { "split_end", l_gfx_split_end },
        { nullptr, nullptr }
    };
    luaL_newlib(L, gfxLib); lua_setglobal(L, "gfx");

    static const luaL_Reg inLib[] = {
        { "left", l_in_left }, { "right", l_in_right }, { "up", l_in_up }, { "down", l_in_down },
        { "jump", l_in_jump }, { "action", l_in_action },
        { "jump_pressed", l_in_jump_pressed }, { "action_pressed", l_in_action_pressed },
        { "drift", l_in_drift }, { "drift_pressed", l_in_drift_pressed }, { "drift_released", l_in_drift_released },
        { "brake", l_in_brake }, { "item", l_in_item }, { "item_pressed", l_in_item_pressed },
        { "source", l_in_source },
        { "steer_axis", l_in_steer_axis }, { "has_gamepad", l_in_has_gamepad },
        { "back_pressed", l_in_back_pressed }, { "confirm_pressed", l_in_confirm_pressed },
        { "start_pressed", l_in_start_pressed },
        { "touches", l_in_touches }, { "key", l_in_key }, { nullptr, nullptr }
    };
    luaL_newlib(L, inLib); lua_setglobal(L, "input");

    static const luaL_Reg sfxLib[] = {
        { "play", l_sfx_play }, { "bgm", l_sfx_bgm }, { "bgm_load", l_sfx_bgm_load }, { "bgm_tempo", l_sfx_bgm_tempo }, { "tone", l_sfx_tone },
        { "load_wav", l_sfx_load_wav }, { "play_wav", l_sfx_play_wav }, { "stop", l_sfx_stop },
        { "engine", l_sfx_engine }, { "engine_rival", l_sfx_engine_rival },
        { "set_levels", l_sfx_set_levels },
        { "set_engine_sample", l_sfx_set_engine_sample },
        { nullptr, nullptr }
    };
    luaL_newlib(L, sfxLib); lua_setglobal(L, "sfx");

    static const luaL_Reg gameLib[] = {
        { "time", l_game_time }, { "fps", l_game_fps },
        { "high_score", l_game_high_score }, { "save_score", l_game_save_score },
        { "load_kv", l_game_load_kv }, { "save_kv", l_game_save_kv },
        { "set_hud", l_game_set_hud }, { "exit", l_game_exit },
        { "load_module", l_game_load_module },
        { nullptr, nullptr }
    };
    luaL_newlib(L, gameLib); lua_setglobal(L, "game");

    static const luaL_Reg imuLib[] = {
        { "available", l_imu_available }, { "calibrate", l_imu_calibrate }, { "read", l_imu_read },
        { nullptr, nullptr }
    };
    luaL_newlib(L, imuLib); lua_setglobal(L, "imu");

    static const luaL_Reg r3dLib[] = {
        { "clear", l_r3d_clear }, { "finalize", l_r3d_finalize },
        { "gen_tex", l_r3d_gen_tex }, { "load_tex", l_r3d_load_tex },
        { "set_tex_scroll", l_r3d_set_tex_scroll }, { "add_tri", l_r3d_add_tri },
        { "add_quad", l_r3d_add_quad }, { "add_quad_tex", l_r3d_add_quad_tex },
        { "add_quad_sprite", l_r3d_add_quad_sprite },
        { "add_box", l_r3d_add_box }, { "add_box_tex", l_r3d_add_box_tex },
        { "add_prop", l_r3d_add_prop }, { "render", l_r3d_render },
        { "sprite", l_r3d_sprite }, { "project", l_r3d_project },
        { "stats", l_r3d_stats }, { "set_fog", l_r3d_set_fog },
        { "set_res", l_r3d_set_res }, { "max_res", l_r3d_max_res },
        { "set_dist_scale", l_r3d_set_dist_scale },
        { "set_sky_pano", l_r3d_set_sky_pano },
        { "set_track_spline", l_r3d_set_track_spline }, { "eval_track", l_r3d_eval_track },
        { nullptr, nullptr }
    };
    luaL_newlib(L, r3dLib); lua_setglobal(L, "r3d");

    static const luaL_Reg netLib[] = {
        { "open", l_net_open }, { "close", l_net_close },
        { "send", l_net_send }, { "recv", l_net_recv },
        { "local_ip", l_net_local_ip }, { "device_name", l_net_device_name },
        { nullptr, nullptr }
    };
    luaL_newlib(L, netLib); lua_setglobal(L, "net");

    lua_pushcfunction(L, l_lua_print);
    lua_setglobal(L, "print");
}

static void freeVm() {
    s_pendingShotName.clear();
    LelaHostNet::close();
    LelaHostAudio::stopAll();
    if (s_L) {
        lua_close(s_L);
        s_L = nullptr;
    }
    for (int i = 0; i < MAX_LUA_SPRITES; i++) {
        if (s_sprites[i].used) GameMedia_FreePng(s_sprites[i].png);
        s_sprites[i] = SpriteSlot();
    }
    LelaHostAudio::clearCustomBgm();
    if (s_bgmWav.used) { GameMedia_FreeWav(s_bgmWav.wav); s_bgmWav = WavSlot(); }
    LelaHostAudio::clearEngineSamples();
    for (int i = 0; i < MAX_LUA_WAVS; i++) {
        if (s_wavs[i].used) GameMedia_FreeWav(s_wavs[i].wav);
        s_wavs[i] = WavSlot();
    }
    LuaRenderer3D::release();
}

static bool callGlobal(const char* name, int nArgs) {
    if (!s_L) return false;
    lua_getglobal(s_L, name);
    if (!lua_isfunction(s_L, -1)) {
        lua_pop(s_L, 1 + nArgs);
        return false;
    }
    if (nArgs > 0) lua_insert(s_L, -(nArgs + 1));
    if (lua_pcall(s_L, nArgs, 0, 0) != LUA_OK) {
        const char* err = lua_tostring(s_L, -1);
        std::string msg = err ? err : "Lua error";
        lua_pop(s_L, 1);
        LELA_LOGE("%s: %s", name, msg.c_str());
        std::lock_guard<std::mutex> lk(s_stateMtx);
        s_lastError = msg;
        s_running = false;
        return false;
    }
    return true;
}

bool reloadGame() {
    freeVm();
    s_running = false;
    s_exitRequested = false;
    s_reloadRequested.store(false);
    s_fbW = BUF_W;
    s_fbH = BUF_H;
    s_inStart = s_edgeStart = s_prevStart = false;
    loadKvDisk();

    std::vector<uint8_t> code;
    if (!readGameFile("main.lua", code)) {
        std::lock_guard<std::mutex> lk(s_stateMtx);
        s_lastError = "main.lua not found in " + s_gamesRoot + "/" + s_gameId;
        LELA_LOGE("%s", s_lastError.c_str());
        return false;
    }

    s_L = luaL_newstate();
    if (!s_L) return false;
    luaL_requiref(s_L, LUA_GNAME,       luaopen_base, 1);      lua_pop(s_L, 1);
    lua_pushnil(s_L); lua_setglobal(s_L, "dofile");
    lua_pushnil(s_L); lua_setglobal(s_L, "loadfile");
    luaL_requiref(s_L, LUA_MATHLIBNAME, luaopen_math, 1);      lua_pop(s_L, 1);
    luaL_requiref(s_L, LUA_STRLIBNAME,  luaopen_string, 1);    lua_pop(s_L, 1);
    luaL_requiref(s_L, LUA_TABLIBNAME,  luaopen_table, 1);     lua_pop(s_L, 1);
    luaL_requiref(s_L, LUA_UTF8LIBNAME, luaopen_utf8, 1);      lua_pop(s_L, 1);
    luaL_requiref(s_L, LUA_COLIBNAME,   luaopen_coroutine, 1); lua_pop(s_L, 1);
    registerLuaApi(s_L);

    if (luaL_loadbuffer(s_L, (const char*)code.data(), code.size(), "main.lua") != LUA_OK) {
        const char* err = lua_tostring(s_L, -1);
        std::lock_guard<std::mutex> lk(s_stateMtx);
        s_lastError = err ? err : "Syntax error";
        LELA_LOGE("load: %s", s_lastError.c_str());
        lua_pop(s_L, 1);
        return false;
    }
    if (lua_pcall(s_L, 0, 0, 0) != LUA_OK) {
        const char* err = lua_tostring(s_L, -1);
        std::lock_guard<std::mutex> lk(s_stateMtx);
        s_lastError = err ? err : "Boot error";
        LELA_LOGE("boot: %s", s_lastError.c_str());
        lua_pop(s_L, 1);
        return false;
    }

    s_startTp = std::chrono::steady_clock::now();
    s_lastTp  = s_startTp;
    s_fpsTp   = s_startTp;
    s_fpsFrames = 0;
    s_curFps = 0.0f;

    if (!callGlobal("on_init", 0)) return false;
    s_running = true;
    {
        std::lock_guard<std::mutex> lk(s_stateMtx);
        s_lastError.clear();
    }
    LELA_LOGI("Game '%s' loaded cleanly from %s", s_gameId.c_str(), s_gamesRoot.c_str());
    return true;
}

bool init(const std::string& gamesRoot, const std::string& gameId,
          const std::string& deviceName, uint16_t webPort) {
    s_gamesRoot  = gamesRoot;
    s_gameId     = gameId;
    s_deviceName = deviceName;
    s_webPort    = webPort;

    if (!s_fb) s_fb = (uint16_t*)calloc((size_t)MAX_FB_W * MAX_FB_H, sizeof(uint16_t));
    LelaHostAudio::init();

    bool ok = reloadGame();

    if (webPort > 0) {
        LelaHostWebServer::Callbacks cb;
        cb.getStatus = []() {
            LelaHostWebServer::StatusSnapshot st;
            st.deviceName = s_deviceName;
            st.ip = LelaHostNet::getLocalIp();
            st.gameId = s_gameId;
            st.hud = getHudText();
            st.fps = getFps();
            st.uptimeSec = (uint32_t)elapsedSec(s_startTp, std::chrono::steady_clock::now());
            return st;
        };
        cb.getScreenshotBmp = [](std::vector<uint8_t>& outBmp) {
            return getScreenshotBmp(outBmp);
        };
        cb.requestReload = []() {
            s_reloadRequested.store(true);
        };
        cb.injectInput = [](int x, int y, const std::string& btn, int ms) {
            injectRemoteInput(x, y, btn, ms);
        };
        LelaHostWebServer::start(s_gamesRoot, s_deviceName, webPort, cb);
    }
    return ok;
}

void shutdown() {
    LelaHostWebServer::stop();
    freeVm();
    LelaHostAudio::shutdown();
    if (s_fb) { free(s_fb); s_fb = nullptr; }
    if (s_splitFb) { free(s_splitFb); s_splitFb = nullptr; }
    s_splitActive = false;
    s_running = false;
}

void setInputState(const InputState& in) {
    std::lock_guard<std::mutex> lk(s_inMtx);
    s_extIn = in;
}

void setImuState(bool available, float steer, float pitchBack, bool tapEdge) {
    std::lock_guard<std::mutex> lk(s_inMtx);
    s_imuAvail = available;
    s_imuSteer = steer;
    s_imuPitch = pitchBack;
    if (tapEdge) s_imuTapEdge = true;
}

void recenterImu() {
    std::lock_guard<std::mutex> lk(s_inMtx);
    s_imuBiasS = s_imuSteer;
    s_imuBiasP = s_imuPitch;
}

bool switchGame(const std::string& gameId) {
    if (gameId.empty() || gameId.find("..") != std::string::npos ||
        gameId.find('/') != std::string::npos || gameId.find('\\') != std::string::npos) {
        return false;
    }
    s_gameId = gameId;
    s_reloadRequested.store(true);
    return true;
}

static std::string extractJsonTitle(const std::string& path, const std::string& fallback) {
    FILE* f = fopen(path.c_str(), "rb");
    if (!f) return fallback;
    char buf[1024];
    size_t n = fread(buf, 1, sizeof(buf) - 1, f);
    fclose(f);
    buf[n] = '\0';
    const char* p = strstr(buf, "\"title\"");
    if (!p) return fallback;
    p = strchr(p + 7, ':');
    if (!p) return fallback;
    p = strchr(p, '"');
    if (!p) return fallback;
    p++;
    const char* e = strchr(p, '"');
    if (!e || e <= p) return fallback;
    return std::string(p, (size_t)(e - p));
}

std::vector<GameInfo> listGames() {
    std::vector<GameInfo> out;
    DIR* d = opendir(s_gamesRoot.c_str());
    if (!d) return out;
    struct dirent* ent;
    while ((ent = readdir(d)) != nullptr) {
        if (ent->d_name[0] == '.' || ent->d_name[0] == '_') continue;
        std::string id = ent->d_name;
        std::string mainLua = s_gamesRoot + "/" + id + "/main.lua";
        struct stat st{};
        if (stat(mainLua.c_str(), &st) != 0) continue;
        GameInfo gi;
        gi.id = id;
        gi.title = extractJsonTitle(s_gamesRoot + "/" + id + "/game.json", id);
        out.push_back(gi);
    }
    closedir(d);
    std::sort(out.begin(), out.end(), [](const GameInfo& a, const GameInfo& b) {
        if (a.id == "lola_kart") return true;
        if (b.id == "lola_kart") return false;
        return a.id < b.id;
    });
    return out;
}

void injectRemoteInput(int x, int y, const std::string& btn, int durationMs) {
    std::lock_guard<std::mutex> lk(s_inMtx);
    s_remIn.x = x;
    s_remIn.y = y;
    s_remIn.btn = btn;
    s_remIn.until = std::chrono::steady_clock::now() + std::chrono::milliseconds(durationMs);
}

static void collectInput() {
    std::lock_guard<std::mutex> lk(s_inMtx);
    s_curIn = s_extIn;
    auto now = std::chrono::steady_clock::now();
    if (now < s_remIn.until) {
        if (s_remIn.x >= 0 && s_remIn.y >= 0 && s_curIn.touchCount < 4) {
            s_curIn.touches[s_curIn.touchCount++] = { s_remIn.x, s_remIn.y };
        }
        if (s_remIn.btn == "left")    s_curIn.left = true;
        if (s_remIn.btn == "right")   s_curIn.right = true;
        if (s_remIn.btn == "up")      s_curIn.up = true;
        if (s_remIn.btn == "down")    s_curIn.down = true;
        if (s_remIn.btn == "jump")    s_curIn.jump = true;
        if (s_remIn.btn == "action")  s_curIn.action = true;
        if (s_remIn.btn == "confirm") s_curIn.confirm = true;
        if (s_remIn.btn == "back")    s_curIn.back = true;
        if (s_remIn.btn == "start")   s_curIn.start = true;
    }

    s_inLeft     = s_curIn.left;
    s_inRight    = s_curIn.right;
    s_inUp       = s_curIn.up;
    s_inDown     = s_curIn.down;
    s_inJump     = s_curIn.jump;
    s_inAction   = s_curIn.action;
    s_inDrift    = s_curIn.drift || s_curIn.jump;
    s_inBrake    = s_curIn.brake || s_curIn.down;
    s_inItem     = s_curIn.item  || s_curIn.action;
    s_inConfirm  = s_curIn.confirm;
    s_inBack     = s_curIn.back;
    s_inStart    = s_curIn.start;
    s_steerAxis  = s_curIn.steerAxis;
    s_hasGamepad = s_curIn.hasGamepad;
    s_inSource   = s_curIn.source;
    s_touchCount = s_curIn.touchCount;
    for (int i = 0; i < s_touchCount; i++) s_touches[i] = s_curIn.touches[i];

    s_edgeJump     = s_inJump    && !s_prevJump;
    s_edgeAction   = s_inAction  && !s_prevAction;
    s_edgeDrift    = s_inDrift   && !s_prevDrift;
    s_edgeDriftRel = (!s_inDrift) && s_prevDrift;
    s_edgeItem     = s_inItem    && !s_prevItem;
    s_edgeConfirm  = s_inConfirm && !s_prevConfirm;
    s_edgeBack     = s_inBack    && !s_prevBack;
    s_edgeStart    = s_inStart   && !s_prevStart;
    s_prevJump     = s_inJump;
    s_prevAction   = s_inAction;
    s_prevDrift    = s_inDrift;
    s_prevItem     = s_inItem;
    s_prevConfirm  = s_inConfirm;
    s_prevBack     = s_inBack;
    s_prevStart    = s_inStart;
}

FrameOutput tickAndRender() {
    if (s_reloadRequested.exchange(false)) {
        reloadGame();
    }

    FrameOutput out;
    auto now = std::chrono::steady_clock::now();
    double dt = elapsedSec(s_lastTp, now);
    s_lastTp = now;
    if (dt < 0.001) dt = 0.001;
    if (dt > 0.25)  dt = 0.25;

    s_splitActive = false;
    collectInput();
    if (s_resMode3d >= 6) {
        applyResMode(s_resMode3d);
    } else {
        s_fbW = BUF_W;
        s_fbH = BUF_H;
    }

    if (s_running && s_L) {
        lua_pushnumber(s_L, dt);
        if (callGlobal("on_update", 1) && s_running) {
            callGlobal("on_draw", 0);
        }
    } else if (s_fb) {
        GameGfx::fillRect32(s_fb, s_fbW, s_fbH, 0, 0, s_fbW, s_fbH, GameGfx::c565(18, 24, 38));
        std::string err = getLastError();
        GameGfx::drawText(s_fb, s_fbW, s_fbH, 18, 24, "LOLA-KART LADEFEHLER", GameGfx::c565(250, 80, 80), 2);
        GameGfx::drawText(s_fb, s_fbW, s_fbH, 18, 60, err.substr(0, 76).c_str(), 0xFFFFu, 1);
    }

    s_fpsFrames++;
    double fdt = elapsedSec(s_fpsTp, now);
    if (fdt >= 0.5) {
        s_curFps = (float)((double)s_fpsFrames / fdt);
        s_fpsFrames = 0;
        s_fpsTp = now;
    }

    if (s_fb) {
        std::lock_guard<std::mutex> lk(s_snapMtx);
        s_snapW = s_fbW;
        s_snapH = s_fbH;
        s_snapFb.assign(s_fb, s_fb + (size_t)s_fbW * (size_t)s_fbH);
    }

    if (!s_pendingShotName.empty()) {
        std::string fname = std::move(s_pendingShotName);
        s_pendingShotName.clear();
        std::vector<uint8_t> bmp;
        if (getScreenshotBmp(bmp) && !bmp.empty()) {
            std::string dir = s_gamesRoot + "/" + s_gameId + "/screenshots";
            mkdir(dir.c_str(), 0755);
            std::string full = dir + "/" + fname;
            std::string tmp = full + ".tmp";
            FILE* f = fopen(tmp.c_str(), "wb");
            if (f) {
                fwrite(bmp.data(), 1, bmp.size(), f);
                fclose(f);
                rename(tmp.c_str(), full.c_str());
                LELA_LOGI("[LelaHost] Saved screenshot: %s (%zu bytes)", full.c_str(), bmp.size());
            } else {
                LELA_LOGI("[LelaHost] Failed to save screenshot: %s", full.c_str());
            }
        }
    }

    out.rgb565 = s_fb;
    out.width  = s_fbW;
    out.height = s_fbH;
    out.fps    = s_curFps;
    out.exitRequested = s_exitRequested;
    out.smoothFilter  = s_smoothFilter;
    return out;
}

std::string getHudText() {
    std::lock_guard<std::mutex> lk(s_stateMtx);
    return s_hudText;
}

std::string getLastError() {
    std::lock_guard<std::mutex> lk(s_stateMtx);
    return s_lastError;
}

float getFps() {
    return s_curFps;
}

bool getScreenshotBmp(std::vector<uint8_t>& outBmp) {
    int w, h;
    std::vector<uint16_t> copy;
    {
        std::lock_guard<std::mutex> lk(s_snapMtx);
        w = s_snapW; h = s_snapH;
        if (w <= 0 || h <= 0 || s_snapFb.size() < (size_t)w * (size_t)h) return false;
        copy.assign(s_snapFb.begin(), s_snapFb.begin() + (size_t)w * (size_t)h);
    }
    const uint32_t rowBytes = ((uint32_t)w * 3u + 3u) & ~3u;
    const uint32_t imgBytes = rowBytes * (uint32_t)h;
    const uint32_t fileBytes = 54u + imgBytes;
    outBmp.assign(fileBytes, 0);
    uint8_t* p = outBmp.data();
    // BITMAPFILEHEADER
    p[0] = 'B'; p[1] = 'M';
    p[2] = fileBytes & 0xFF; p[3] = (fileBytes >> 8) & 0xFF;
    p[4] = (fileBytes >> 16) & 0xFF; p[5] = (fileBytes >> 24) & 0xFF;
    p[10] = 54;
    // BITMAPINFOHEADER
    p[14] = 40;
    p[18] = w & 0xFF; p[19] = (w >> 8) & 0xFF;
    p[22] = h & 0xFF; p[23] = (h >> 8) & 0xFF;
    p[26] = 1; p[28] = 24;
    p[34] = imgBytes & 0xFF; p[35] = (imgBytes >> 8) & 0xFF;
    p[36] = (imgBytes >> 16) & 0xFF; p[37] = (imgBytes >> 24) & 0xFF;

    uint8_t* dst = p + 54;
    for (int y = h - 1; y >= 0; y--) {
        const uint16_t* src = copy.data() + (size_t)y * (size_t)w;
        uint8_t* drow = dst + (size_t)(h - 1 - y) * rowBytes;
        for (int x = 0; x < w; x++) {
            const uint16_t c = src[x];
            drow[x * 3 + 0] = (uint8_t)((c & 31) * 255 / 31);        // B
            drow[x * 3 + 1] = (uint8_t)(((c >> 5) & 63) * 255 / 63); // G
            drow[x * 3 + 2] = (uint8_t)(((c >> 11) & 31) * 255 / 31);// R
        }
    }
    return true;
}

} // namespace LelaHostEngine
