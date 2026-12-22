#ifdef ESP_PLATFORM
#pragma GCC optimize ("O3", "fast-math")
#endif
#include "LuaRenderer3D.h"
#include "GamePixelFont.h"

#include <atomic>
#include <math.h>
#include <stdlib.h>
#include <string.h>

#ifdef ESP_PLATFORM
#include <Arduino.h>
#include <esp_async_memcpy.h>
#include <esp_attr.h>
#include <esp_cache.h>
#include <esp_heap_caps.h>
#include <esp_memory_utils.h>
#include <freertos/FreeRTOS.h>
#include <freertos/semphr.h>
#include <freertos/task.h>
#else
#include <chrono>
#include <condition_variable>
#include <mutex>
#include <thread>
#ifndef IRAM_ATTR
#define IRAM_ATTR
#endif
#endif

namespace LuaRenderer3D {

static constexpr int   MAX_QUADS     = 4200;
static constexpr int   MAX_TRIS      = 4200;
static constexpr int   MAX_BANDS     = 512;
static constexpr int   MAX_TRACK_SEGS = 512;
#ifdef ESP_PLATFORM
static constexpr int   MAX_BIN_NODES = 98304;
static constexpr int   MAX_WORKERS   = 2;
#else
static constexpr int   MAX_BIN_NODES = 98304;
static constexpr int   MAX_WORKERS   = 4;
#endif
static constexpr int   GRID_N        = 8;
// Ab dieser Zahl sichtbarer Quads projiziert Phase 1 auf beiden Kernen. Die Reihenfolge der
// Dreiecke haengt dann vom Wettlauf der Kerne ab; Host-Tests setzen den Wert hoch, um
// bitgenau vergleichbare Bilder zu erhalten.
#ifndef R3D_P1_MIN_PARALLEL_QUADS
#define R3D_P1_MIN_PARALLEL_QUADS 80
#endif
static constexpr int   GRID_CELLS    = GRID_N * GRID_N;
static constexpr int   MAX_GLOBAL    = 320;
static constexpr int   MAX_GRID_REFS = 14000;
static constexpr int   MAX_TEX       = 16;
static constexpr int   MAX_PROPS     = 256;
static constexpr int   MAX_VIS_PROPS = 64;
static constexpr int   MAX_OV_CMDS   = 2048;
static constexpr int   MAX_OV_SPR3D  = 256;
static constexpr int   MAX_OV_BIN_NODES = 16384;
static constexpr int   OV_TEXT_CAP   = 8192;
static constexpr int   TEX_SZ        = 32;
static constexpr int   TEX_PIXELS    = TEX_SZ * TEX_SZ;
static constexpr int   MAX_PAL_COLORS = 64;
static constexpr int   SHADE_LEVELS   = 5; // shadeLvl 3..7 -> index 0..4
static constexpr int   MAX_HIZ_BLK   = 64;  // bis rw=2048 (je 32px)
static constexpr int   MAX_BH_HIZ    = 16;
static constexpr float Z_NEAR        = 0.85f;
static constexpr float Z_SCALE       = 54000.0f; // 1/z * 54000 in uint16_t

struct Quad3D {
    float    x[4], y[4], z[4];
    float    u[4], v[4];
    float    cx, cy, cz, rad;
    float    nx, ny, nz;
    float    maxDist2;
    uint16_t col;
    uint8_t  flags; // bit0: twoSided, bit1: noFog, bit2: isTri
    uint8_t  texId; // 0 = flat, 1..16 = 32x32 SRAM texture slot
};

struct CamVert {
    float vx, vy, vz, u, v;
};

struct ScrVert {
    float x, y, iz, uz, vzTex; // iz = Z_SCALE / vz, uz = u * iz, vzTex = v * iz
};

struct Tri2D {
    float    x0, y0, iz0, uz0, vz0;
    float    x1, y1, x2;
    float    dx02, dz02, duz02, dvz02, dx01, dx12;
    float    dizdx, duzdx, dvzdx;
    float    h01, h12;
    int32_t  dx02_16, dx01_16, dx12_16;
    int32_t  step12;
    int16_t  yStart, yEnd;
    uint16_t col;
    uint8_t  texId;    // 0 = flat
    uint8_t  shadeLvl; // 3..7 (7 = full bright)
    uint16_t maxIz;    // Front-to-Back Sortierschluessel
};

// Geometrie & Dreieckspuffer (PSRAM)
static Quad3D*   s_quads    = nullptr;
static int       s_quadCnt  = 0;
static Tri2D*    s_tris     = nullptr;
static int       s_triCnt   = 0;

// 8x8 Spatial Grid (PSRAM)
static bool      s_gridReady = false;
static float     s_gMinX = 0, s_gMaxX = 1, s_gMinZ = 0, s_gMaxZ = 1, s_gInvW = 1, s_gInvD = 1;
static float     s_cellCx[GRID_CELLS];
static float     s_cellCz[GRID_CELLS];
static float     s_cellMinY[GRID_CELLS];
static float     s_cellMaxY[GRID_CELLS];
static float     s_cellRad[GRID_CELLS];
static int       s_cellOff[GRID_CELLS + 1];
static uint16_t* s_gridRefs = nullptr;
static int       s_gridRefCnt = 0;
static uint16_t* s_globalIdx = nullptr;
static int       s_globalCnt = 0;

// Band-Binning & Front-to-Back Sortierpuffer (PSRAM)
static uint16_t* s_sortOrder = nullptr;
static int32_t   s_bandHeadSet0[MAX_BANDS];
static int32_t*  s_bandHead  = s_bandHeadSet0;   // zeigt auf den Aufnahme-Puffersatz (siehe FrameSet)
static int16_t*  s_binTri    = nullptr;
static int32_t*  s_binNext   = nullptr;
static int       s_binCnt    = 0;
static uint16_t* s_visQuads  = nullptr;
static int       s_visQuadCnt = 0;

// Band-Puffer pro Worker (auf ESP32-P4 im schnellen internen L2-SRAM)
static uint16_t* s_bandC[MAX_WORKERS]      = {};
static uint16_t* s_bandZ[MAX_WORKERS]      = {};
static uint16_t* s_expandLine[MAX_WORKERS] = {};
static int       s_bandZCap     = 0;
static int       s_bandCCap     = 0;
static bool      s_bandZInternal = false;
static bool      s_bandCInternal = false;
static int       s_prevRw       = 0;
static int       s_prevBandH    = 0;
static int       s_prevNeedC    = -1;

// Hi-Z Min/Max je 32px-Block und Zeile pro Band & Worker (8 KB statisches SRAM)
static uint16_t  s_rowMinZ[MAX_WORKERS][MAX_BH_HIZ * MAX_HIZ_BLK] __attribute__((aligned(16)));
static uint16_t  s_rowMaxZ[MAX_WORKERS][MAX_BH_HIZ * MAX_HIZ_BLK] __attribute__((aligned(16)));
static Tri2D     s_workerLocal[MAX_WORKERS][12];

// Statische C++ Props (Dual-Core Billboard-Renderer)
struct StaticProp {
    const DecodedPng* png;
    float wx, wy, wz, worldH, maxDist2;
    bool  flipX;
};
static StaticProp* s_props      = nullptr;
static int         s_propCnt    = 0;
static uint16_t    s_visPropIdx[MAX_VIS_PROPS];
static float       s_visPropD2[MAX_VIS_PROPS];
static int         s_visPropCnt = 0;

// Unified SRAM-Band Display-List & Ping-Pong AXI-GDMA Puffer
struct PreparedSprite3D {
    const DecodedPng* png;
    int16_t  cx, by0, sw, sh, y0, y1;
    uint16_t sprZ;
    int32_t  step;
    float    shearPx, scale, invSh;
    float    rotDeg;
    bool     flipX;
};

enum class OvKind : uint8_t {
    RectFill = 0,
    RectAlpha,
    Circle,
    Line,
    Text,
    SpritePng,
    Sprite8,
    SpriteRgb565A,
    Sprite3D
};

struct OverlayCmd {
    OvKind      kind;
    uint8_t     alpha;
    bool        flag0;   // flipX oder micro-Font
    bool        flag1;   // centered3d (fuer l_gfx_sprite_3d)
    int16_t     y0, y1;  // Ausgabebereich [y0, y1) fuer O(1)-Band-Culling
    int16_t     x, y, w, h;
    uint16_t    col;
    uint16_t    srcW, srcH;
    int32_t     step;
    float       shearPx;
    uint32_t    extra;   // Text-Offset oder sp3Idx
    const void* ptr0;
    const void* ptr1;
};

static uint16_t*         s_outBand[MAX_WORKERS][2] = {};
static int               s_outBandCap              = 0;
static size_t            s_outBandAllocBytes       = 0;
static bool              s_outBandInternal         = false;
static int               s_uniPrevRw               = 0;
static int               s_uniPrevOutW             = 0;
static int               s_uniPrevExpand           = -1;

static PreparedSprite3D  s_prepPropsSet0[MAX_VIS_PROPS];
static PreparedSprite3D* s_prepProps               = s_prepPropsSet0;
static int               s_prepPropCnt             = 0;
static OverlayCmd*       s_ovCmds                  = nullptr;
static int               s_ovCnt                   = 0;
static PreparedSprite3D* s_ovSpr3D                 = nullptr;
static int               s_ovSpr3DCnt              = 0;
static char*             s_ovText                  = nullptr;
static int               s_ovTextUsed              = 0;
static int16_t           s_ovBinHeadSet0[MAX_BANDS] = {};
static int16_t*          s_ovBinHead               = s_ovBinHeadSet0;
static int16_t*          s_ovBinCmd                = nullptr;
static int16_t*          s_ovBinNext               = nullptr;
static int               s_ovBinUsed               = 0;
static bool              s_ovBinsActive            = false;
static int16_t           s_ovMinY                  = 0;
static int16_t           s_ovMaxY                  = 0;

static TrackSeg3D*       s_trackSegs               = nullptr;
static int               s_trackSegCnt             = 0;
static float             s_trackSegLen             = 1.0f;
static float             s_trackLen                = 1.0f;

static bool              s_unifiedActive           = false;
static bool              s_unifiedLastFrame        = false;
static uint32_t          s_uniPhase1StartUs        = 0;

// ------------------------------------------------------------------------------
// Pipelining: zwei Puffersaetze je Bild
// ------------------------------------------------------------------------------
// Alles, was ein Bild zwischen Projektion (Phase 1) und Rasterung (Phase 3) traegt,
// liegt in einem FrameSet. Aufgenommen wird immer in den Satz, auf den die globalen
// Zeiger (s_tris, s_bandHead, s_ovCmds, ...) gerade zeigen. Beim Abschicken eines Bildes
// haelt ExecFrame eine Momentaufnahme (Zeiger + Skalare) fest; nur sie liest die Rasterung.
// Im Pipeline-Betrieb rastert Kern 0 Bild N aus Satz A, waehrend Kern 1 schon Bild N+1
// in Satz B aufnimmt (Lua, Projektion, Sprites, HUD).
struct FrameSet {
    Tri2D*            tris      = nullptr;
    uint16_t*         sortOrder = nullptr;
    int16_t*          binTri    = nullptr;
    int32_t*          binNext   = nullptr;
    int32_t*          bandHead  = nullptr;
    OverlayCmd*       ovCmds    = nullptr;
    PreparedSprite3D* ovSpr3D   = nullptr;
    char*             ovText    = nullptr;
    int16_t*          ovBinHead = nullptr;
    int16_t*          ovBinCmd  = nullptr;
    int16_t*          ovBinNext = nullptr;
    PreparedSprite3D* prepProps = nullptr;
};

struct ExecFrame {
    // Puffer des abgeschickten Bildes
    Tri2D*                  tris      = nullptr;
    const int16_t*          binTri    = nullptr;
    const int32_t*          binNext   = nullptr;
    const int32_t*          bandHead  = nullptr;
    const OverlayCmd*       ovCmds    = nullptr;
    const PreparedSprite3D* ovSpr3D   = nullptr;
    const char*             ovText    = nullptr;
    const int16_t*          ovBinHead = nullptr;
    const int16_t*          ovBinCmd  = nullptr;
    const int16_t*          ovBinNext = nullptr;
    const PreparedSprite3D* prepProps = nullptr;
    int      prepPropCnt  = 0;
    int      ovCnt        = 0;
    bool     ovBinsActive = false;
    int16_t  ovMinY = 0, ovMaxY = 0;
    // Geometrie des Bildes
    int      rw = 0, rh = 0, bandH = 1, bands = 0;
    int      outW = 0, outH = 0;
    uint16_t* fb = nullptr;
    int      expandMode = 0;
    uint16_t bgCol = 0;
    // Himmel
    bool               usePano = false;
    const DecodedPng*  pano = nullptr;
    uint16_t           skyTopCol = 0, skyGroundCol = 0;
    int                panoTopY = 0, panoBotY = 0, panoH = 64;
    int32_t            uStart16 = 0, uDu16 = 0;
};

static FrameSet  s_sets[2];
static int       s_recSet       = 0;      // Satz, in den gerade aufgenommen wird
static bool      s_set1Ready    = false;  // zweiter Satz angelegt (erst bei eingeschaltetem Pipelining)
static ExecFrame s_exec;                  // das Bild, das gerade gerastert wird bzw. zuletzt wurde
static bool      s_pipeEnabled  = false;  // Pipelining gewuenscht (Lua: r3d.set_pipeline)
static bool      s_pipeInFlight = false;  // Kern 0 rastert gerade ein abgeschicktes Bild
static bool      s_pipeSyncDone = false;  // Bild wurde ohne Worker sofort fertig gerastert
static bool      s_pipeUnclaimed = false; // fertig gerastert (auch durch implizites Warten), aber noch nicht abgeholt
static bool      s_pipeUnclaimedDma = false;

static void waitPipelineIdle();

#ifdef ESP_PLATFORM
static async_memcpy_handle_t s_dmaHdl[MAX_WORKERS] = {};
static std::atomic<bool>     s_dmaBusy[MAX_WORKERS][2];
static std::atomic<bool>     s_frameAllDma{false};
static int                   s_lastDmaOk = 0;

IRAM_ATTR static bool dmaDoneCb(async_memcpy_handle_t, async_memcpy_event_t*, void* userArg) {
    ((std::atomic<bool>*)userArg)->store(false, std::memory_order_release);
    return false;
}

static void ensureDma() {
    async_memcpy_config_t cfg = ASYNC_MEMCPY_DEFAULT_CONFIG();
    cfg.backlog = 4;
    cfg.dma_burst_size = 64;
    for (int k = 0; k < MAX_WORKERS; k++) {
        s_dmaBusy[k][0].store(false, std::memory_order_relaxed);
        s_dmaBusy[k][1].store(false, std::memory_order_relaxed);
        if (!s_dmaHdl[k]) {
            if (esp_async_memcpy_install_gdma_axi(&cfg, &s_dmaHdl[k]) != ESP_OK) {
                s_dmaHdl[k] = nullptr;
            }
        }
    }
}

static void freeDma() {
    for (int k = 0; k < MAX_WORKERS; k++) {
        for (int p = 0; p < 2; p++) {
            const uint32_t dl = millis() + 40;
            while (s_dmaBusy[k][p].load(std::memory_order_acquire) && (int32_t)(millis() - dl) < 0) {}
            s_dmaBusy[k][p].store(false, std::memory_order_relaxed);
        }
        if (s_dmaHdl[k]) {
            esp_async_memcpy_uninstall(s_dmaHdl[k]);
            s_dmaHdl[k] = nullptr;
        }
    }
    s_lastDmaOk = 0;
}
#else
static std::atomic<bool> s_frameAllDma{false};
static int               s_lastDmaOk = 0;
static void ensureDma() {}
static void freeDma() { s_lastDmaOk = 0; }
#endif

// Kompakter Z-Buffer fuer Props & Occlusion-Test (<= 26.5 KB, moeglichst im SRAM)
static uint16_t* s_zbufHalf       = nullptr;
static int       s_zbufPix        = 0;
static bool      s_zbufInternal   = false;
static bool      s_lastFbInternal = false;
static int       s_zw             = 320;
static int       s_zh             = 166;
static int       s_zShiftX        = 2;
static int       s_zShiftY        = 2;
static int       s_outZShiftX     = 2;
static int       s_outZShiftY     = 2;

// 16 x 32x32 8-Bit-Palettentexturen (16 KB) + 5-stufige RGB565-Shade-LUT (10 KB) im SRAM
static uint8_t*  s_texIdx   = nullptr;
static uint16_t* s_texPal   = nullptr;
static uint32_t  s_texMask  = 0;
static float     s_texScrollU[MAX_TEX] = {};
static float     s_texScrollV[MAX_TEX] = {};

static int       s_rw       = 320;
static int       s_rh       = 166;
static int       s_resMode  = 1;
static int       s_bandH    = 12;

static float s_camX = 0, s_camY = 0, s_camZ = 0;
static float s_rx = 1, s_ry = 0, s_rz = 0;
static float s_ux = 0, s_uy = 1, s_uz = 0;
static float s_fx = 0, s_fy = 0, s_fz = 1;
static float s_halfW = 320.0f, s_halfH = 166.0f, s_fov = 280.0f;
static int   s_drawnTris = 0;
static float s_fogStart = 9.0f, s_fogSlope = 1.9f;
static int   s_fogMin   = 186;
static float s_distScale2 = 1.0f; // 1.0 = normal, 0.0 = unbegrenzt (kein maxDist-Culling)

static const DecodedPng* s_skyPano        = nullptr;
static uint16_t          s_skyTopCol      = 0;
static uint16_t          s_skyGroundCol   = 0;
static float             s_skyHorizonBias = 0.0f;
static bool              s_skyUsePano     = false;
static int               s_skyPanoTopY    = 0;
static int               s_skyPanoBotY    = 0;
static int               s_skyPanoH       = 64;
static int32_t           s_skyUStart16    = 0;
static int32_t           s_skyUDu16       = 0;

static constexpr int     MAX_SPR_TEX      = 8;
static const DecodedPng* s_sprTex[MAX_SPR_TEX] = {};
static int               s_sprTexCnt      = 0;

// Dual-Core Worker Zustand & Plattform-Abstraktion
#ifdef ESP_PLATFORM
static TaskHandle_t     s_workerTask = nullptr;
static SemaphoreHandle_t s_doneSem   = nullptr;
#else
static inline uint64_t hostMonoUs() {
    using namespace std::chrono;
    return (uint64_t)duration_cast<microseconds>(steady_clock::now().time_since_epoch()).count();
}
static inline uint32_t micros() { return (uint32_t)hostMonoUs(); }
static inline uint32_t millis() { return (uint32_t)(hostMonoUs() / 1000ULL); }
static inline bool esp_ptr_internal(const void*) { return true; }
static inline void* r3dAllocInternal(size_t sz) { return malloc(sz); }
static inline void* r3dAllocPsram(size_t sz) { return malloc(sz); }
static inline void* r3dAllocAlignedInternal(size_t, size_t sz) { return malloc(sz); }
static inline void  r3dFree(void* p) { free(p); }

static std::thread             s_workerThreads[MAX_WORKERS - 1];
static std::mutex              s_workMtx;
static std::condition_variable s_workCv;
static std::condition_variable s_doneCv;
static uint32_t                s_workGen      = 0;
static int                     s_workersDone  = 0;
static int                     s_workerCount  = 0;
#endif

#ifdef ESP_PLATFORM
//! Nur L2-SRAM gilt als "intern" fuer die Renderpuffer. Der RTC/LP-Speicher (0x5010_8000..) ist wegen
//! CONFIG_ESP_SYSTEM_ALLOW_RTC_FAST_MEM_AS_HEAP ebenfalls MALLOC_CAP_INTERNAL, verkraftet aber die
//! 128-Bit-PIE-Zugriffe (esp.vst.128) nicht: Store access fault in p4_zero128(). Bei knappem L2-SRAM
//! (z. B. nach dem WLAN-Upload) landeten Bandpuffer dort und das Geraet stuerzte beim Rennstart ab.
static inline void* r3dRejectNonL2(void* p) {
    if (p && !esp_ptr_in_dram(p)) { heap_caps_free(p); return nullptr; }
    return p;
}
static inline void* r3dAllocInternal(size_t sz) {
    void* p = r3dRejectNonL2(heap_caps_malloc(sz, MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT));
    if (!p) p = heap_caps_malloc(sz, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    return p ? p : malloc(sz);
}
static inline void* r3dAllocPsram(size_t sz) {
    void* p = heap_caps_malloc(sz, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    return p ? p : malloc(sz);
}
static inline void* r3dAllocAlignedInternal(size_t align, size_t sz) {
    return r3dRejectNonL2(heap_caps_aligned_alloc(align, sz, MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT));
}
static inline void r3dFree(void* p) { heap_caps_free(p); }
#endif

static volatile bool      s_workerStop     = false;
static uint16_t*          s_jobFb          = nullptr;
static int                s_jobW           = 640;
static int                s_jobH           = 332;
static volatile int       s_jobBands       = 0;
static volatile int       s_jobPhase       = 0; // 0 = Baender, 1 = Static-Props, 2 = Phase1-Proj
static volatile int       s_jobExpandMode  = 0; // 0 = 1:1, 1 = Hybrid 2x2, 2 = CB 2x1
static volatile bool      s_jobDirectSram  = false;
static uint16_t           s_jobBgCol       = 0;
static int                s_expandCap      = 0;
static float              s_jobCamX = 0, s_jobCamY = 0, s_jobCamZ = 0;
static float              s_jobHalfWR = 320.0f, s_jobHalfHR = 166.0f;
static float              s_jobFovRX = 280.0f, s_jobFovRY = 280.0f;
static float              s_jobTanX = 1.0f, s_jobTanY = 1.0f, s_jobTimeSec = 0.0f;
static uint32_t           s_lastRenderUs   = 0;
static uint32_t           s_perfPhase1Us   = 0;
static uint32_t           s_perfC1RasterUs = 0;
static uint32_t           s_perfC1CopyUs   = 0;
static uint32_t           s_perfWaitC0Us   = 0;
static uint32_t           s_perfSpriteUs   = 0;
static uint32_t           s_perfSpriteCalls = 0;
static uint32_t           s_perfOvUs       = 0;
static std::atomic<int>   s_nextBand{0};
static std::atomic<int>   s_nextQuad{0};
static std::atomic<int>   s_triCntAtomic{0};

#if defined(ESP_PLATFORM) && defined(__riscv)
IRAM_ATTR static inline void p4_zero128(void* dst, size_t nBytes) {
    uint8_t* p = (uint8_t*)dst;
    if (((uintptr_t)p & 15u) == 0u && nBytes >= 16u) {
        size_t blocks = nBytes >> 4;
        register uint8_t* r_p asm("a4") = p;
        asm volatile(
            "esp.zero.q q0\n"
            "1:\n"
            "esp.vst.128.ip q0, %0, 16\n"
            "addi %1, %1, -1\n"
            "bnez %1, 1b\n"
            : "+r"(r_p), "+r"(blocks) :: "memory"
        );
        p = r_p;
        nBytes &= 15u;
    }
    if (nBytes) memset(p, 0, nBytes);
}

IRAM_ATTR static inline void p4_fill16_128(uint16_t* dst, int count, uint16_t col) {
    while (count > 0 && ((uintptr_t)dst & 15u) != 0u) {
        *dst++ = col;
        count--;
    }
    if (count >= 8) {
        const uint32_t pair = (uint32_t)col | ((uint32_t)col << 16);
        uint32_t pat[4] __attribute__((aligned(16))) = { pair, pair, pair, pair };
        int blocks = count >> 3;
        register uint16_t* r_dst asm("a4") = dst;
        register const uint32_t* r_pat asm("a5") = pat;
        asm volatile(
            "esp.vld.128.ip q0, %2, 0\n"
            "1:\n"
            "esp.vst.128.ip q0, %0, 16\n"
            "addi %1, %1, -1\n"
            "bnez %1, 1b\n"
            : "+r"(r_dst), "+r"(blocks) : "r"(r_pat), "m"(pat) : "memory"
        );
        dst = r_dst;
        count &= 7;
    }
    while (count-- > 0) *dst++ = col;
}

IRAM_ATTR static inline void p4_copy128(void* dst, const void* src, size_t nBytes) {
    uint8_t* d = (uint8_t*)dst;
    const uint8_t* s = (const uint8_t*)src;
    if ((((uintptr_t)d | (uintptr_t)s) & 15u) == 0u && nBytes >= 32u) {
        size_t pairs = nBytes >> 5;
        register uint8_t* r_d asm("a4") = d;
        register const uint8_t* r_s asm("a5") = s;
        asm volatile(
            "1:\n"
            "esp.vld.128.ip q0, %1, 16\n"
            "esp.vld.128.ip q1, %1, 16\n"
            "esp.vst.128.ip q0, %0, 16\n"
            "esp.vst.128.ip q1, %0, 16\n"
            "addi %2, %2, -1\n"
            "bnez %2, 1b\n"
            : "+r"(r_d), "+r"(r_s), "+r"(pairs) :: "memory"
        );
        d = r_d;
        s = r_s;
        nBytes &= 31u;
    }
    if (nBytes) memcpy(d, s, nBytes);
}

static bool s_pieChecked = false;
static bool s_pieZipOk   = false;
static bool s_pieCmpOk   = false;

static void ensurePieVerified() {
    if (s_pieChecked) return;
    s_pieChecked = true;
    uint16_t srcZ[8]  __attribute__((aligned(16))) = { 0, 1, 2, 3, 4, 5, 6, 7 };
    uint16_t dstZ[16] __attribute__((aligned(16))) = {};
    register const uint16_t* r_s asm("a4") = srcZ;
    register uint16_t* r_d asm("a5") = dstZ;
    asm volatile(
        "esp.vld.128.ip q0, %1, 0\n"
        "esp.vld.128.ip q1, %1, 0\n"
        "esp.vzip.16 q0, q1\n"
        "esp.vst.128.ip q0, %0, 16\n"
        "esp.vst.128.ip q1, %0, 16\n"
        : "+r"(r_d) : "r"(r_s), "m"(srcZ) : "memory"
    );
    bool zipOk = true;
    for (int i = 0; i < 8; i++) {
        if (dstZ[i * 2] != (uint16_t)i || dstZ[i * 2 + 1] != (uint16_t)i) { zipOk = false; break; }
    }
    s_pieZipOk = zipOk;

    uint16_t tz[8] __attribute__((aligned(16))) = { 10, 50, 20, 60, 30, 30, 0, 65000 };
    uint16_t tc[8] __attribute__((aligned(16))) = { 1, 2, 3, 4, 5, 6, 7, 8 };
    uint16_t kv[8] __attribute__((aligned(16))) = { 30,30,30,30,30,30,30,30 };
    uint16_t cv[8] __attribute__((aligned(16))) = { 999,999,999,999,999,999,999,999 };
    register uint16_t* p_tz asm("a2") = tz;
    register uint16_t* p_tc asm("a3") = tc;
    register const uint16_t* p_kv asm("a4") = kv;
    register const uint16_t* p_cv asm("a5") = cv;
    asm volatile(
        "esp.vld.128.ip q0, %2, 0\n"
        "esp.vld.128.ip q1, %3, 0\n"
        "esp.vld.128.ip q2, %0, 0\n"
        "esp.vcmp.gt.u16 q3, q0, q2\n"
        "esp.vmax.u16 q4, q0, q2\n"
        "esp.vst.128.ip q4, %0, 0\n"
        "esp.vld.128.ip q5, %1, 0\n"
        "esp.xorq q6, q5, q1\n"
        "esp.andq q6, q6, q3\n"
        "esp.xorq q5, q5, q6\n"
        "esp.vst.128.ip q5, %1, 0\n"
        : "+r"(p_tz), "+r"(p_tc) : "r"(p_kv), "r"(p_cv), "m"(kv), "m"(cv) : "memory"
    );
    static const uint16_t expZ[8] = { 30, 50, 30, 60, 30, 30, 30, 65000 };
    static const uint16_t expC[8] = { 999, 2, 999, 4, 5, 6, 999, 8 };
    bool cmpOk = true;
    for (int i = 0; i < 8; i++) {
        if (tz[i] != expZ[i] || tc[i] != expC[i]) { cmpOk = false; break; }
    }
    s_pieCmpOk = cmpOk;
}

IRAM_ATTR static inline void p4_expand2x_128(uint16_t* dst, const uint16_t* src, int rw) {
    int x = 0;
    if (s_pieZipOk && (((uintptr_t)dst | (uintptr_t)src) & 15u) == 0u && rw >= 8) {
        int blocks = rw >> 3;
        register uint16_t* r_d asm("a4") = dst;
        register const uint16_t* r_s asm("a5") = src;
        asm volatile(
            "1:\n"
            "esp.vld.128.ip q0, %1, 16\n"
            "esp.orq q1, q0, q0\n"
            "esp.vzip.16 q0, q1\n"
            "esp.vst.128.ip q0, %0, 16\n"
            "esp.vst.128.ip q1, %0, 16\n"
            "addi %2, %2, -1\n"
            "bnez %2, 1b\n"
            : "+r"(r_d), "+r"(r_s), "+r"(blocks) :: "memory"
        );
        x = (rw & ~7);
    }
    uint32_t* dst32 = (uint32_t*)dst;
    for (; x + 3 < rw; x += 4) {
        const uint32_t p0 = src[x];
        const uint32_t p1 = src[x + 1];
        const uint32_t p2 = src[x + 2];
        const uint32_t p3 = src[x + 3];
        dst32[x]     = p0 | (p0 << 16);
        dst32[x + 1] = p1 | (p1 << 16);
        dst32[x + 2] = p2 | (p2 << 16);
        dst32[x + 3] = p3 | (p3 << 16);
    }
    for (; x < rw; x++) {
        const uint32_t p = src[x];
        dst32[x] = p | (p << 16);
    }
}

IRAM_ATTR static inline bool p4_span_flat_z_const(uint16_t* cd, uint16_t* zd, int len, uint16_t k, uint16_t col) {
    if (!s_pieCmpOk || len < 8 || (((uintptr_t)cd | (uintptr_t)zd) & 15u) != 0u) return false;
    const uint32_t kp = (uint32_t)k | ((uint32_t)k << 16);
    const uint32_t cp = (uint32_t)col | ((uint32_t)col << 16);
    uint32_t kv[4] __attribute__((aligned(16))) = { kp, kp, kp, kp };
    uint32_t cv[4] __attribute__((aligned(16))) = { cp, cp, cp, cp };
    int blocks = len >> 3;
    register uint16_t* r_z asm("a2") = zd;
    register uint16_t* r_c asm("a3") = cd;
    register const uint32_t* r_kv asm("a4") = kv;
    register const uint32_t* r_cv asm("a5") = cv;
    asm volatile(
        "esp.vld.128.ip q0, %3, 0\n"
        "esp.vld.128.ip q1, %4, 0\n"
        "1:\n"
        "esp.vld.128.ip q2, %0, 0\n"
        "esp.vcmp.gt.u16 q3, q0, q2\n"
        "esp.vmax.u16 q4, q0, q2\n"
        "esp.vst.128.ip q4, %0, 16\n"
        "esp.vld.128.ip q5, %1, 0\n"
        "esp.xorq q6, q5, q1\n"
        "esp.andq q6, q6, q3\n"
        "esp.xorq q5, q5, q6\n"
        "esp.vst.128.ip q5, %1, 16\n"
        "addi %2, %2, -1\n"
        "bnez %2, 1b\n"
        : "+r"(r_z), "+r"(r_c), "+r"(blocks) : "r"(r_kv), "r"(r_cv), "m"(kv), "m"(cv) : "memory"
    );
    const int done = (len & ~7);
    for (int i = done; i < len; i++) {
        if (k > zd[i]) { zd[i] = k; cd[i] = col; }
    }
    return true;
}
#else
static bool s_pieChecked = true;
static bool s_pieZipOk   = false;
static bool s_pieCmpOk   = false;
static inline void ensurePieVerified() {}
static inline void p4_zero128(void* dst, size_t nBytes) {
    if (nBytes) memset(dst, 0, nBytes);
}
static inline void p4_fill16_128(uint16_t* dst, int count, uint16_t col) {
    for (int i = 0; i < count; i++) dst[i] = col;
}
static inline void p4_copy128(void* dst, const void* src, size_t nBytes) {
    if (nBytes) memcpy(dst, src, nBytes);
}
static inline void p4_expand2x_128(uint16_t* dst, const uint16_t* src, int rw) {
    uint32_t* dst32 = (uint32_t*)dst;
    for (int x = 0; x < rw; x++) {
        const uint32_t p = src[x];
        dst32[x] = p | (p << 16);
    }
}
static inline bool p4_span_flat_z_const(uint16_t*, uint16_t*, int, uint16_t, uint16_t) {
    return false;
}
#endif

static inline float clampRangeF(float v, float lo, float hi) {
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

static inline uint16_t shadeRgb565(uint16_t col, int mul256) {
    if (mul256 >= 254) return col;
    const int r = (((col >> 11) & 31) * mul256) >> 8;
    const int g = (((col >> 5) & 63)  * mul256) >> 8;
    const int b = ((col & 31)         * mul256) >> 8;
    return (uint16_t)((r << 11) | (g << 5) | b);
}

static inline uint16_t fastShadeTex565(uint16_t c, uint8_t lvl) {
    if (lvl >= 7) return c;
    const uint16_t h1 = (c & 0xF7DEU) >> 1; // 50%
    if (lvl <= 3) return h1;
    const uint16_t h3 = (c & 0xC718U) >> 3; // 12.5%
    if (lvl == 4) return (uint16_t)(h1 + h3);
    const uint16_t h2 = (c & 0xE79CU) >> 2; // 25%
    if (lvl == 5) return (uint16_t)(h1 + h2);
    return (uint16_t)(h1 + h2 + h3);        // 87.5%
}

//! Legt die Bildpuffer eines Satzes an (PSRAM). Satz 0 nutzt fuer die kleinen
//! Kopflisten die statischen Felder im internen RAM, Satz 1 alles im PSRAM.
static bool allocFrameSet(int idx) {
    FrameSet& fs = s_sets[idx];
    if (!fs.tris)      fs.tris      = (Tri2D*)r3dAllocPsram((size_t)MAX_TRIS * sizeof(Tri2D));
    if (!fs.sortOrder) fs.sortOrder = (uint16_t*)r3dAllocPsram((size_t)MAX_TRIS * sizeof(uint16_t));
    if (!fs.binTri)    fs.binTri    = (int16_t*)r3dAllocPsram((size_t)MAX_BIN_NODES * sizeof(int16_t));
    if (!fs.binNext)   fs.binNext   = (int32_t*)r3dAllocPsram((size_t)MAX_BIN_NODES * sizeof(int32_t));
    if (!fs.ovCmds)    fs.ovCmds    = (OverlayCmd*)r3dAllocPsram((size_t)MAX_OV_CMDS * sizeof(OverlayCmd));
    if (!fs.ovSpr3D)   fs.ovSpr3D   = (PreparedSprite3D*)r3dAllocPsram((size_t)MAX_OV_SPR3D * sizeof(PreparedSprite3D));
    if (!fs.ovText)    fs.ovText    = (char*)r3dAllocPsram((size_t)OV_TEXT_CAP);
    if (!fs.ovBinCmd)  fs.ovBinCmd  = (int16_t*)r3dAllocPsram((size_t)MAX_OV_BIN_NODES * sizeof(int16_t));
    if (!fs.ovBinNext) fs.ovBinNext = (int16_t*)r3dAllocPsram((size_t)MAX_OV_BIN_NODES * sizeof(int16_t));
    if (idx == 0) {
        fs.bandHead  = s_bandHeadSet0;
        fs.ovBinHead = s_ovBinHeadSet0;
        fs.prepProps = s_prepPropsSet0;
    } else {
        if (!fs.bandHead)  fs.bandHead  = (int32_t*)r3dAllocPsram((size_t)MAX_BANDS * sizeof(int32_t));
        if (!fs.ovBinHead) fs.ovBinHead = (int16_t*)r3dAllocPsram((size_t)MAX_BANDS * sizeof(int16_t));
        if (!fs.prepProps) fs.prepProps = (PreparedSprite3D*)r3dAllocPsram((size_t)MAX_VIS_PROPS * sizeof(PreparedSprite3D));
    }
    return fs.tris && fs.sortOrder && fs.binTri && fs.binNext && fs.ovCmds && fs.ovSpr3D && fs.ovText &&
           fs.ovBinCmd && fs.ovBinNext && fs.bandHead && fs.ovBinHead && fs.prepProps;
}

static void freeFrameSet(int idx) {
    FrameSet& fs = s_sets[idx];
    if (fs.tris)      r3dFree(fs.tris);
    if (fs.sortOrder) r3dFree(fs.sortOrder);
    if (fs.binTri)    r3dFree(fs.binTri);
    if (fs.binNext)   r3dFree(fs.binNext);
    if (fs.ovCmds)    r3dFree(fs.ovCmds);
    if (fs.ovSpr3D)   r3dFree(fs.ovSpr3D);
    if (fs.ovText)    r3dFree(fs.ovText);
    if (fs.ovBinCmd)  r3dFree(fs.ovBinCmd);
    if (fs.ovBinNext) r3dFree(fs.ovBinNext);
    if (idx != 0) {
        if (fs.bandHead)  r3dFree(fs.bandHead);
        if (fs.ovBinHead) r3dFree(fs.ovBinHead);
        if (fs.prepProps) r3dFree(fs.prepProps);
    }
    fs = FrameSet();
    if (idx == 1) s_set1Ready = false;
}

//! Richtet die globalen Aufnahme-Zeiger auf Satz `idx` aus.
static void selectRecordingSet(int idx) {
    const FrameSet& fs = s_sets[idx];
    s_recSet     = idx;
    s_tris       = fs.tris;
    s_sortOrder  = fs.sortOrder;
    s_binTri     = fs.binTri;
    s_binNext    = fs.binNext;
    s_bandHead   = fs.bandHead ? fs.bandHead : s_bandHeadSet0;
    s_ovCmds     = fs.ovCmds;
    s_ovSpr3D    = fs.ovSpr3D;
    s_ovText     = fs.ovText;
    s_ovBinHead  = fs.ovBinHead ? fs.ovBinHead : s_ovBinHeadSet0;
    s_ovBinCmd   = fs.ovBinCmd;
    s_ovBinNext  = fs.ovBinNext;
    s_prepProps  = fs.prepProps ? fs.prepProps : s_prepPropsSet0;
}

static void ensureQuads() {
    if (!s_quads)     s_quads     = (Quad3D*)r3dAllocPsram((size_t)MAX_QUADS * sizeof(Quad3D));
    if (!s_sets[0].tris) {
        allocFrameSet(0);
        selectRecordingSet(0);
    }
    if (!s_gridRefs)  s_gridRefs  = (uint16_t*)r3dAllocPsram((size_t)MAX_GRID_REFS * sizeof(uint16_t));
    if (!s_globalIdx) s_globalIdx = (uint16_t*)r3dAllocPsram((size_t)MAX_GLOBAL * sizeof(uint16_t));
    if (!s_visQuads)  s_visQuads  = (uint16_t*)r3dAllocPsram((size_t)MAX_QUADS * sizeof(uint16_t));
    if (!s_props)     s_props     = (StaticProp*)r3dAllocPsram((size_t)MAX_PROPS * sizeof(StaticProp));
    ensurePieVerified();
}

static void ensureTexAtlas() {
    if (!s_texIdx) {
        const size_t idxBytes = (size_t)MAX_TEX * (size_t)TEX_PIXELS;
        s_texIdx = (uint8_t*)r3dAllocInternal(idxBytes);
        if (s_texIdx) memset(s_texIdx, 0, idxBytes);
    }
    if (!s_texPal) {
        const size_t palBytes = (size_t)MAX_TEX * (size_t)SHADE_LEVELS * (size_t)MAX_PAL_COLORS * sizeof(uint16_t);
        s_texPal = (uint16_t*)r3dAllocInternal(palBytes);
        if (s_texPal) memset(s_texPal, 0, palBytes);
    }
}

static bool allocBandSetInternal(uint16_t* bufs[MAX_WORKERS], size_t bytes) {
    for (int k = 0; k < MAX_WORKERS; k++) {
        bufs[k] = (uint16_t*)r3dAllocAlignedInternal(16, bytes);
        if (!bufs[k]) {
            for (int j = 0; j < k; j++) { r3dFree(bufs[j]); bufs[j] = nullptr; }
            return false;
        }
    }
    return true;
}

static void freeOutBands() {
    for (int k = 0; k < MAX_WORKERS; k++) {
        for (int p = 0; p < 2; p++) {
            if (s_outBand[k][p]) { r3dFree(s_outBand[k][p]); s_outBand[k][p] = nullptr; }
        }
    }
    s_outBandCap = 0;
    s_outBandAllocBytes = 0;
    s_outBandInternal = false;
    s_uniPrevRw = 0;
    s_uniPrevOutW = 0;
    s_uniPrevExpand = -1;
}

static bool ensureOutBandCap(size_t outBytes) {
    bool allHave = s_outBandInternal && (s_outBandAllocBytes >= outBytes);
    if (allHave) {
        for (int k = 0; k < MAX_WORKERS; k++) {
            if (!s_outBand[k][0] || !s_outBand[k][1]) { allHave = false; break; }
        }
        if (allHave) return true;
    }
    freeOutBands();
    size_t allocBytes = outBytes;
#ifdef ESP_PLATFORM
    if (allocBytes < 10240u) {
        const size_t maxBlk = heap_caps_get_largest_free_block(MALLOC_CAP_INTERNAL | MALLOC_CAP_DMA);
        if (maxBlk >= 10240u) allocBytes = 10240u;
    }
#endif
    bool allOut = true;
    for (int k = 0; k < MAX_WORKERS && allOut; k++) {
        for (int p = 0; p < 2; p++) {
#ifdef ESP_PLATFORM
            s_outBand[k][p] = (uint16_t*)r3dRejectNonL2(heap_caps_aligned_alloc(64, allocBytes, MALLOC_CAP_INTERNAL | MALLOC_CAP_DMA));
#else
            s_outBand[k][p] = (uint16_t*)malloc(allocBytes);
#endif
            if (!s_outBand[k][p]) { allOut = false; break; }
        }
    }
    if (!allOut && allocBytes > outBytes) {
        freeOutBands();
        allocBytes = outBytes;
        allOut = true;
        for (int k = 0; k < MAX_WORKERS && allOut; k++) {
            for (int p = 0; p < 2; p++) {
#ifdef ESP_PLATFORM
                s_outBand[k][p] = (uint16_t*)r3dRejectNonL2(heap_caps_aligned_alloc(64, allocBytes, MALLOC_CAP_INTERNAL | MALLOC_CAP_DMA));
#else
                s_outBand[k][p] = (uint16_t*)malloc(allocBytes);
#endif
                if (!s_outBand[k][p]) { allOut = false; break; }
            }
        }
    }
    if (!allOut) {
        freeOutBands();
        return false;
    }
    s_outBandAllocBytes = allocBytes;
    s_outBandInternal = true;
    return true;
}

static bool allocUnifiedSet(int rw, int outW, int bandH, int outBandH, bool needBandC) {
    const int needBandPix = rw * bandH;
    const size_t bandBytes = (size_t)needBandPix * sizeof(uint16_t);
    const size_t outBytes  = (size_t)outW * (size_t)outBandH * sizeof(uint16_t);

    if (!ensureOutBandCap(outBytes)) return false;

    if (!needBandC) {
        for (int k = 0; k < MAX_WORKERS; k++) { if (s_bandC[k]) { r3dFree(s_bandC[k]); s_bandC[k] = nullptr; } }
        s_bandCCap = 0; s_bandCInternal = true;
    }

    if (!s_bandZ[0] || !s_bandZ[1] || !s_bandZInternal || s_bandZCap < needBandPix) {
        for (int k = 0; k < MAX_WORKERS; k++) { if (s_bandZ[k]) { r3dFree(s_bandZ[k]); s_bandZ[k] = nullptr; } }
        s_bandZCap = 0; s_bandZInternal = false;
        if (!allocBandSetInternal(s_bandZ, bandBytes)) return false;
        s_bandZCap = needBandPix;
        s_bandZInternal = true;
    }

    if (needBandC && (!s_bandC[0] || !s_bandC[1] || !s_bandCInternal || s_bandCCap < needBandPix)) {
        for (int k = 0; k < MAX_WORKERS; k++) { if (s_bandC[k]) { r3dFree(s_bandC[k]); s_bandC[k] = nullptr; } }
        s_bandCCap = 0; s_bandCInternal = false;
        if (!allocBandSetInternal(s_bandC, bandBytes)) return false;
        s_bandCCap = needBandPix;
        s_bandCInternal = true;
    }
    return true;
}

static bool ensureUnifiedBuffers(int rw, int rh, int outW, int outH, int expandMode) {
    (void)outH;
    s_rw = rw;
    s_rh = rh;
    const bool needBandC = (expandMode != 0);

    if (s_zbufHalf) {
        r3dFree(s_zbufHalf);
        s_zbufHalf = nullptr;
        s_zbufPix = 0;
        s_zbufInternal = false;
    }
    for (int k = 0; k < MAX_WORKERS; k++) {
        if (s_expandLine[k]) { r3dFree(s_expandLine[k]); s_expandLine[k] = nullptr; }
    }
    s_expandCap = 0;

    if (rw == s_uniPrevRw && outW == s_uniPrevOutW && expandMode == s_uniPrevExpand &&
        s_bandZ[0] && s_bandZ[1] && s_bandZInternal &&
        (!needBandC || (s_bandC[0] && s_bandC[1] && s_bandCInternal)) &&
        s_outBandInternal) {
        bool allOut = true;
        for (int k = 0; k < MAX_WORKERS; k++) {
            if (!s_outBand[k][0] || !s_outBand[k][1]) { allOut = false; break; }
        }
        if (allOut) {
            ensureDma();
            return true;
        }
    }

    // Bandpuffer werden neu angelegt: ein laufendes Pipeline-Bild muss vorher fertig sein
    waitPipelineIdle();
    s_prevRw = 0; s_prevBandH = 0; s_prevNeedC = -1;

    int tryH[2] = { 4, 2 };
    int nTry = 2;
    if (expandMode == 1) {
        tryH[0] = 2; tryH[1] = 1; // 640x332 -> 4 bzw. 2 Ausgangszeilen
    } else if (rw >= 1600) {
        tryH[0] = 2; tryH[1] = 1; // 1920x996 -> 7680 B <= 10 KB SRAM-Band, 498 Baender <= 512
    } else if (expandMode == 2 || rw >= 800) {
        tryH[0] = 4; tryH[1] = 2; // 960p/1280p/CB -> 4 bzw. 2 Zeilen
    } else {
        tryH[0] = 8; tryH[1] = 4; // 512p/640p
    }

    int chosenH = 0;
    for (int ti = 0; ti < nTry; ti++) {
        const int hCur = tryH[ti];
        const int outHCur = (expandMode == 1) ? (hCur << 1) : hCur;
        if (allocUnifiedSet(rw, outW, hCur, outHCur, needBandC)) {
            chosenH = hCur;
            break;
        }
    }
    if (chosenH <= 0) return false;

    s_bandH           = chosenH;
    const int outBandH = (expandMode == 1) ? (chosenH << 1) : chosenH;
    s_outBandCap      = outW * outBandH;
    s_uniPrevRw       = rw;
    s_uniPrevOutW     = outW;
    s_uniPrevExpand   = expandMode;
    ensureDma();
    return true;
}

static void ensureBuffers(int rw, int rh, int bandH, bool needBandC, int expandOutW) {
    freeOutBands();
    s_rw = rw;
    s_rh = rh;
    if (rw == s_prevRw && needBandC == (s_prevNeedC == 1) && s_prevBandH > 0) {
        bandH = s_prevBandH;
    }
    if (bandH > MAX_BH_HIZ) bandH = MAX_BH_HIZ;
    s_bandH = bandH;
    int needBand = rw * bandH;

    s_zShiftX = (rw > 640) ? 3 : 2;
    s_zShiftY = (rh > 332) ? 3 : 2;
    s_zw = rw >> s_zShiftX;
    s_zh = rh >> s_zShiftY;
    const int needHalf = s_zw * s_zh;
    const size_t halfBytes = (size_t)needHalf * sizeof(uint16_t);

    if (!needBandC) {
        for (int k = 0; k < MAX_WORKERS; k++) {
            if (s_bandC[k]) { r3dFree(s_bandC[k]); s_bandC[k] = nullptr; }
        }
        s_bandCCap = 0;
        s_bandCInternal = true;
    }

    const bool needZRealloc = (!s_bandZ[0] || !s_bandZ[1] || s_bandZCap < needBand || !s_bandZInternal);
    const bool needCRealloc = (needBandC && (!s_bandC[0] || !s_bandC[1] || s_bandCCap < needBand || !s_bandCInternal));

    if (needZRealloc || needCRealloc) {
        if (s_zbufHalf) {
            r3dFree(s_zbufHalf);
            s_zbufHalf = nullptr;
            s_zbufPix = 0;
            s_zbufInternal = false;
        }
        for (int k = 0; k < MAX_WORKERS; k++) {
            if (s_bandZ[k]) { r3dFree(s_bandZ[k]); s_bandZ[k] = nullptr; }
            if (s_bandC[k]) { r3dFree(s_bandC[k]); s_bandC[k] = nullptr; }
        }
        s_bandZCap = 0;
        s_bandCCap = 0;
        s_bandZInternal = false;
        s_bandCInternal = !needBandC;

        int tryH[2] = { bandH, 4 };
        int nTry = (bandH > 4) ? 2 : 1;
        bool sramPaired = false;
        for (int ti = 0; ti < nTry; ti++) {
            const int hCur = tryH[ti];
            const size_t bytes = (size_t)rw * (size_t)hCur * sizeof(uint16_t);
            if (!allocBandSetInternal(s_bandZ, bytes)) continue;
            if (needBandC && !allocBandSetInternal(s_bandC, bytes)) {
                for (int k = 0; k < MAX_WORKERS; k++) { r3dFree(s_bandZ[k]); s_bandZ[k] = nullptr; }
                continue;
            }
            bandH = hCur;
            s_bandH = bandH;
            needBand = rw * bandH;
            s_bandZInternal = true;
            s_bandCInternal = true;
            sramPaired = true;
            break;
        }

        if (!sramPaired) {
            const size_t bytes = (size_t)needBand * sizeof(uint16_t);
            for (int k = 0; k < MAX_WORKERS; k++) {
                s_bandZ[k] = (uint16_t*)r3dAllocAlignedInternal(16, bytes);
                if (!s_bandZ[k]) {
                    s_bandZ[k] = (uint16_t*)r3dAllocPsram(bytes);
                }
            }
            s_bandZInternal = true;
            for (int k = 0; k < MAX_WORKERS; k++) {
                if (!s_bandZ[k] || !esp_ptr_internal(s_bandZ[k])) s_bandZInternal = false;
            }
            if (needBandC) {
                for (int k = 0; k < MAX_WORKERS; k++) {
                    s_bandC[k] = (uint16_t*)r3dAllocPsram(bytes);
                }
                s_bandCInternal = false;
            }
        }

        bool allZ = true;
        for (int k = 0; k < MAX_WORKERS; k++) { if (!s_bandZ[k]) allZ = false; }
        s_bandZCap = allZ ? needBand : 0;
        if (needBandC) {
            bool allC = true;
            for (int k = 0; k < MAX_WORKERS; k++) { if (!s_bandC[k]) allC = false; }
            s_bandCCap = allC ? needBand : 0;
        }
        s_prevRw    = rw;
        s_prevBandH = bandH;
        s_prevNeedC = needBandC ? 1 : 0;
    }

    if (expandOutW > 0 && (!s_expandLine[0] || s_expandCap < expandOutW)) {
        for (int k = 0; k < MAX_WORKERS; k++) {
            if (s_expandLine[k]) { r3dFree(s_expandLine[k]); s_expandLine[k] = nullptr; }
            s_expandLine[k] = (uint16_t*)r3dAllocAlignedInternal(16, (size_t)expandOutW * sizeof(uint16_t));
            if (!s_expandLine[k]) s_expandLine[k] = (uint16_t*)r3dAllocPsram((size_t)expandOutW * sizeof(uint16_t));
        }
        s_expandCap = expandOutW;
    }

    bool wantInternalZ = (halfBytes <= 28000u);
#ifdef ESP_PLATFORM
    if (wantInternalZ) {
        const size_t maxBlk = heap_caps_get_largest_free_block(MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT);
        if (maxBlk < halfBytes + 24576u) wantInternalZ = false;
    }
#endif
    if (!s_zbufHalf || s_zbufPix != needHalf || (wantInternalZ && !s_zbufInternal)) {
        if (s_zbufHalf) { r3dFree(s_zbufHalf); s_zbufHalf = nullptr; s_zbufPix = 0; s_zbufInternal = false; }
        if (wantInternalZ) {
            s_zbufHalf = (uint16_t*)r3dAllocAlignedInternal(16, halfBytes);
            if (s_zbufHalf) s_zbufInternal = true;
        }
        if (!s_zbufHalf) {
            s_zbufHalf = (uint16_t*)r3dAllocPsram(halfBytes);
            s_zbufInternal = false;
        }
        if (s_zbufHalf) s_zbufPix = needHalf;
    }
}

IRAM_ATTR static inline void writeSpanFlatFull(uint16_t* crow, uint16_t* zrow, int sx0, int len,
                                             uint16_t col, int32_t iz, int32_t step12,
                                             int32_t c0, int32_t c1, bool noClamp) {
    p4_fill16_128(crow + sx0, len, col);
    if (c0 == c1) {
        p4_fill16_128(zrow + sx0, len, (uint16_t)c0);
        return;
    }
    uint16_t* zd = zrow + sx0;
    if (noClamp) {
        int i = 0;
        if (len >= 4 && (((uintptr_t)zd & 3u) != 0u)) {
            zd[0] = (uint16_t)(iz >> 12);
            iz += step12;
            i = 1;
        }
        uint32_t* zd32 = (uint32_t*)(zd + i);
        for (; i + 3 < len; i += 4) {
            const uint32_t z0 = (uint16_t)(iz >> 12); iz += step12;
            const uint32_t z1 = (uint16_t)(iz >> 12); iz += step12;
            const uint32_t z2 = (uint16_t)(iz >> 12); iz += step12;
            const uint32_t z3 = (uint16_t)(iz >> 12); iz += step12;
            zd32[0] = z0 | (z1 << 16);
            zd32[1] = z2 | (z3 << 16);
            zd32 += 2;
        }
        for (; i < len; i++, iz += step12) zd[i] = (uint16_t)(iz >> 12);
    } else {
        for (int i = 0; i < len; i++, iz += step12) {
            int32_t k = iz >> 12;
            if (k < 0) k = 0; else if (k > 65535) k = 65535;
            zd[i] = (uint16_t)k;
        }
    }
}

IRAM_ATTR static inline void writeSpanFlatZ(uint16_t* crow, uint16_t* zrow, int sx0, int len,
                                          uint16_t col, int32_t iz, int32_t step12,
                                          int32_t c0, int32_t c1, bool noClamp) {
    uint16_t* zd = zrow + sx0;
    uint16_t* cd = crow + sx0;
    if (noClamp && c0 == c1 && p4_span_flat_z_const(cd, zd, len, (uint16_t)c0, col)) {
        return;
    }
    if (noClamp) {
        int i = 0;
        for (; i + 1 < len; i += 2) {
            const uint16_t k0 = (uint16_t)(iz >> 12); iz += step12;
            const uint16_t k1 = (uint16_t)(iz >> 12); iz += step12;
            if (k0 > zd[i])     { zd[i]     = k0; cd[i]     = col; }
            if (k1 > zd[i + 1]) { zd[i + 1] = k1; cd[i + 1] = col; }
        }
        if (i < len) {
            const uint16_t k = (uint16_t)(iz >> 12);
            if (k > zd[i]) { zd[i] = k; cd[i] = col; }
        }
    } else {
        for (int i = 0; i < len; i++, iz += step12) {
            int32_t k = iz >> 12;
            if (k > (int32_t)zd[i]) {
                if (k > 65535) k = 65535;
                zd[i] = (uint16_t)k;
                cd[i] = col;
            }
        }
    }
}

IRAM_ATTR static inline void writeSpanTex(uint16_t* crow, uint16_t* zrow, int sx0, int len,
                                        const uint8_t* texIdx, const uint16_t* pal,
                                        int32_t iz, int32_t step12,
                                        int32_t u16, int32_t v16, int32_t du16, int32_t dv16,
                                        bool fullPass, bool noClamp) {
    uint16_t* zd = zrow + sx0;
    uint16_t* cd = crow + sx0;
    if (fullPass) {
        if (noClamp) {
            int i = 0;
            for (; i + 1 < len; i += 2) {
                zd[i] = (uint16_t)(iz >> 12);
                cd[i] = pal[texIdx[((v16 >> 11) & 0x3E0) | ((u16 >> 16) & 31)]];
                iz += step12; u16 += du16; v16 += dv16;
                zd[i + 1] = (uint16_t)(iz >> 12);
                cd[i + 1] = pal[texIdx[((v16 >> 11) & 0x3E0) | ((u16 >> 16) & 31)]];
                iz += step12; u16 += du16; v16 += dv16;
            }
            if (i < len) {
                zd[i] = (uint16_t)(iz >> 12);
                cd[i] = pal[texIdx[((v16 >> 11) & 0x3E0) | ((u16 >> 16) & 31)]];
            }
        } else {
            for (int i = 0; i < len; i++, iz += step12, u16 += du16, v16 += dv16) {
                int32_t k = iz >> 12;
                if (k < 0) k = 0; else if (k > 65535) k = 65535;
                zd[i] = (uint16_t)k;
                cd[i] = pal[texIdx[((v16 >> 11) & 0x3E0) | ((u16 >> 16) & 31)]];
            }
        }
    } else if (noClamp) {
        int i = 0;
        for (; i + 1 < len; i += 2) {
            const uint16_t k0 = (uint16_t)(iz >> 12);
            if (k0 > zd[i]) {
                zd[i] = k0;
                cd[i] = pal[texIdx[((v16 >> 11) & 0x3E0) | ((u16 >> 16) & 31)]];
            }
            iz += step12; u16 += du16; v16 += dv16;
            const uint16_t k1 = (uint16_t)(iz >> 12);
            if (k1 > zd[i + 1]) {
                zd[i + 1] = k1;
                cd[i + 1] = pal[texIdx[((v16 >> 11) & 0x3E0) | ((u16 >> 16) & 31)]];
            }
            iz += step12; u16 += du16; v16 += dv16;
        }
        if (i < len) {
            const uint16_t k = (uint16_t)(iz >> 12);
            if (k > zd[i]) {
                zd[i] = k;
                cd[i] = pal[texIdx[((v16 >> 11) & 0x3E0) | ((u16 >> 16) & 31)]];
            }
        }
    } else {
        for (int i = 0; i < len; i++, iz += step12, u16 += du16, v16 += dv16) {
            int32_t k = iz >> 12;
            if (k > (int32_t)zd[i]) {
                if (k > 65535) k = 65535;
                zd[i] = (uint16_t)k;
                cd[i] = pal[texIdx[((v16 >> 11) & 0x3E0) | ((u16 >> 16) & 31)]];
            }
        }
    }
}

IRAM_ATTR static inline void writeSpanSpr(uint16_t* crow, uint16_t* zrow, int sx0, int len,
                                        const uint16_t* rgb, int pw, int ph,
                                        int32_t iz, int32_t step12,
                                        int32_t u16, int32_t v16, int32_t du16, int32_t dv16,
                                        bool fullPass, bool noClamp) {
    uint16_t* zd = zrow + sx0;
    uint16_t* cd = crow + sx0;
    const int mx = pw - 1, my = ph - 1;
    if (fullPass) {
        for (int i = 0; i < len; i++, iz += step12, u16 += du16, v16 += dv16) {
            int32_t k = iz >> 12;
            if (!noClamp) { if (k < 0) k = 0; else if (k > 65535) k = 65535; }
            int sx = u16 >> 16; if (sx < 0) sx = 0; else if (sx > mx) sx = mx;
            int sy = v16 >> 16; if (sy < 0) sy = 0; else if (sy > my) sy = my;
            zd[i] = (uint16_t)k;
            cd[i] = rgb[sy * pw + sx];
        }
    } else {
        for (int i = 0; i < len; i++, iz += step12, u16 += du16, v16 += dv16) {
            int32_t k = iz >> 12;
            if (k > (int32_t)zd[i]) {
                if (!noClamp && k > 65535) k = 65535;
                int sx = u16 >> 16; if (sx < 0) sx = 0; else if (sx > mx) sx = mx;
                int sy = v16 >> 16; if (sy < 0) sy = 0; else if (sy > my) sy = my;
                zd[i] = (uint16_t)k;
                cd[i] = rgb[sy * pw + sx];
            }
        }
    }
}

IRAM_ATTR static inline void rasterTriBand(const Tri2D& tr, uint16_t* bandC, uint16_t* bandZ,
                                           uint16_t* rowMinZ, uint16_t* rowMaxZ, int nBlk,
                                           int rw, int by0, int by1, bool cbStagger) {
    const int ys = (tr.yStart > by0) ? tr.yStart : by0;
    const int ye = (tr.yEnd < by1)   ? tr.yEnd   : by1;
    if (ys > ye) return;

    const float yf0 = (float)ys + 0.5f;
    const float dy0 = yf0 - tr.y0;
    int32_t xA16   = (int32_t)(clampRangeF(tr.x0 + dy0 * tr.dx02, -16000.0f, 16000.0f) * 65536.0f);
    const int32_t dx02_16 = tr.dx02_16;
    float izA      = tr.iz0 + dy0 * tr.dz02;

    const bool splitInBand = (tr.y1 > yf0 && tr.y1 < ((float)ye + 0.5f));
    const int32_t dx01_16 = tr.dx01_16;
    const int32_t dx12_16 = tr.dx12_16;

    int32_t xB16, stepB16;
    int ySwitch = ye + 1;
    if (yf0 < tr.y1 && tr.h01 > 0.05f) {
        xB16    = (int32_t)(clampRangeF(tr.x0 + dy0 * tr.dx01, -16000.0f, 16000.0f) * 65536.0f);
        stepB16 = dx01_16;
        if (splitInBand) {
            ySwitch = (int)ceilf(tr.y1 - 0.5f);
            if (ySwitch < ys) ySwitch = ys;
        }
    } else if (tr.h12 > 0.05f) {
        xB16    = (int32_t)(clampRangeF(tr.x1 + (yf0 - tr.y1) * tr.dx12, -16000.0f, 16000.0f) * 65536.0f);
        stepB16 = dx12_16;
    } else {
        xB16    = (int32_t)(clampRangeF(tr.x2, -16000.0f, 16000.0f) * 65536.0f);
        stepB16 = 0;
    }

    const int32_t step12 = tr.step12;
    const bool hasSprTex = (tr.texId >= 128 && (int)(tr.texId - 128) < s_sprTexCnt &&
                            s_sprTex[tr.texId - 128] && s_sprTex[tr.texId - 128]->rgb &&
                            s_sprTex[tr.texId - 128]->w > 0 && s_sprTex[tr.texId - 128]->h > 0);
    const DecodedPng* sprTex = hasSprTex ? s_sprTex[tr.texId - 128] : nullptr;
    const int sprPw = sprTex ? (int)sprTex->w : 0;
    const int sprPh = sprTex ? (int)sprTex->h : 0;
    const uint16_t* sprRgb = sprTex ? sprTex->rgb : nullptr;

    const bool hasTex = (!hasSprTex) && (tr.texId > 0 && tr.texId <= MAX_TEX && s_texIdx && s_texPal);
    const uint8_t* texIdx = hasTex ? (s_texIdx + (tr.texId - 1) * TEX_PIXELS) : nullptr;
    const int sIdx = (tr.shadeLvl >= 7) ? 4 : ((tr.shadeLvl <= 3) ? 0 : ((int)tr.shadeLvl - 3));
    const uint16_t* pal = hasTex ? (s_texPal + (((tr.texId - 1) * SHADE_LEVELS + sIdx) * MAX_PAL_COLORS)) : nullptr;

    const float duz02 = tr.duz02, dvz02 = tr.dvz02;
    float uzA = tr.uz0 + dy0 * duz02;
    float vzA = tr.vz0 + dy0 * dvz02;
    const float duzdx = tr.duzdx, dvzdx = tr.dvzdx, dizdx = tr.dizdx;
    const uint16_t col = tr.col;

    for (int y = ys; y <= ye; y++) {
        if (y == ySwitch) {
            const float yf = (float)y + 0.5f;
            if (tr.h12 > 0.05f) {
                xB16    = (int32_t)(clampRangeF(tr.x1 + (yf - tr.y1) * tr.dx12, -16000.0f, 16000.0f) * 65536.0f);
                stepB16 = dx12_16;
            } else {
                xB16    = (int32_t)(clampRangeF(tr.x2, -16000.0f, 16000.0f) * 65536.0f);
                stepB16 = 0;
            }
        }

        const int32_t cbOff = (cbStagger && (y & 1)) ? 32768 : 0;
        const int32_t xAu = xA16 - cbOff;
        const int32_t xBu = xB16 - cbOff;
        const int32_t l16 = (xAu < xBu) ? xAu : xBu;
        const int32_t r16 = (xAu < xBu) ? xBu : xAu;
        int ix0 = (l16 + 32767) >> 16;
        int ix1 = (r16 - 32768) >> 16;
        if (ix0 < 0) ix0 = 0;
        if (ix1 >= rw) ix1 = rw - 1;

        if (ix0 <= ix1) {
            const float xAf = (float)xAu * (1.0f / 65536.0f);
            const float dxS = ((float)ix0 + 0.5f) - xAf;
            float izIx0 = izA + dxS * dizdx;
            if (izIx0 < -200000.0f) izIx0 = -200000.0f;
            if (izIx0 >  200000.0f) izIx0 =  200000.0f;
            const int32_t iz12_ix0 = (int32_t)(izIx0 * 4096.0f);

            const int ly = y - by0;
            uint16_t* zrow = bandZ + ly * rw;
            uint16_t* crow = bandC + ly * rw;
            uint16_t* hiMin = rowMinZ + ly * nBlk;
            uint16_t* hiMax = rowMaxZ + ly * nBlk;

            const int blk0 = ix0 >> 5;
            const int blk1 = ix1 >> 5;

            if (!texIdx && !sprRgb) {
                for (int blk = blk0; blk <= blk1; blk++) {
                    const int bx = blk << 5;
                    const int bxEnd = (bx + 31 < rw) ? (bx + 31) : (rw - 1);
                    const int sx0 = (blk == blk0) ? ix0 : bx;
                    const int sx1 = (blk == blk1) ? ix1 : bxEnd;
                    const int len = sx1 - sx0 + 1;
                    const int32_t izS = iz12_ix0 + (sx0 - ix0) * step12;
                    const int32_t raw0 = izS >> 12;
                    const int32_t raw1 = (izS + (len - 1) * step12) >> 12;
                    const int32_t c0 = (raw0 < 0) ? 0 : (raw0 > 65535 ? 65535 : raw0);
                    const int32_t c1 = (raw1 < 0) ? 0 : (raw1 > 65535 ? 65535 : raw1);
                    const int32_t sMin = (c0 < c1) ? c0 : c1;
                    const int32_t sMax = (c0 > c1) ? c0 : c1;

                    if (sMax <= (int32_t)hiMin[blk]) continue;
                    const bool noClamp = (raw0 >= 0 && raw0 <= 65535 && raw1 >= 0 && raw1 <= 65535);
                    if (sMin > (int32_t)hiMax[blk]) {
                        writeSpanFlatFull(crow, zrow, sx0, len, col, izS, step12, c0, c1, noClamp);
                    } else {
                        writeSpanFlatZ(crow, zrow, sx0, len, col, izS, step12, c0, c1, noClamp);
                    }
                    if (sMax > (int32_t)hiMax[blk]) hiMax[blk] = (uint16_t)sMax;
                    if (sx0 == bx && sx1 == bxEnd && sMin > (int32_t)hiMin[blk]) hiMin[blk] = (uint16_t)sMin;
                }
            } else {
                const float uzS = uzA + dxS * duzdx;
                const float vzS = vzA + dxS * dvzdx;
                const int spanW = ix1 - ix0;
                const float texWf = sprRgb ? (float)sprPw : (float)TEX_SZ;
                const float texHf = sprRgb ? (float)sprPh : (float)TEX_SZ;
                const bool useAffine = (!sprRgb) && ((tr.maxIz < 2700) ||
                                       (fabsf(dizdx * (float)spanW) <= (fabsf(izIx0) + 1.0f) * 0.06f));

                int32_t affU0 = 0, affV0 = 0, affDu = 0, affDv = 0;
                if (useAffine) {
                    const float inv0 = (izIx0 > 0.25f) ? ((float)TEX_SZ / izIx0) : ((float)TEX_SZ / 0.25f);
                    const float u0 = clampRangeF(uzS * inv0, -4096.0f, 4096.0f);
                    const float v0 = clampRangeF(vzS * inv0, -4096.0f, 4096.0f);
                    affU0 = (int32_t)(u0 * 65536.0f);
                    affV0 = (int32_t)(v0 * 65536.0f);
                    if (spanW > 0) {
                        const float spanF = (float)spanW;
                        const float izE = izIx0 + spanF * dizdx;
                        const float invE = (izE > 0.25f) ? ((float)TEX_SZ / izE) : ((float)TEX_SZ / 0.25f);
                        const float u1 = clampRangeF((uzS + spanF * duzdx) * invE, -4096.0f, 4096.0f);
                        const float v1 = clampRangeF((vzS + spanF * dvzdx) * invE, -4096.0f, 4096.0f);
                        const float invS = 65536.0f / spanF;
                        affDu = (int32_t)((u1 - u0) * invS);
                        affDv = (int32_t)((v1 - v0) * invS);
                    }
                }

                bool hasPrevEnd = false;
                int  prevEndOffX = -1;
                float prevUTex = 0.0f, prevVTex = 0.0f;

                for (int blk = blk0; blk <= blk1; blk++) {
                    const int bx = blk << 5;
                    const int bxEnd = (bx + 31 < rw) ? (bx + 31) : (rw - 1);
                    const int sx0 = (blk == blk0) ? ix0 : bx;
                    const int sx1 = (blk == blk1) ? ix1 : bxEnd;
                    const int len = sx1 - sx0 + 1;
                    const int offX = sx0 - ix0;
                    const int32_t izS = iz12_ix0 + offX * step12;
                    const int32_t raw0 = izS >> 12;
                    const int32_t raw1 = (izS + (len - 1) * step12) >> 12;
                    const int32_t c0 = (raw0 < 0) ? 0 : (raw0 > 65535 ? 65535 : raw0);
                    const int32_t c1 = (raw1 < 0) ? 0 : (raw1 > 65535 ? 65535 : raw1);
                    const int32_t sMin = (c0 < c1) ? c0 : c1;
                    const int32_t sMax = (c0 > c1) ? c0 : c1;

                    if (sMax <= (int32_t)hiMin[blk]) { hasPrevEnd = false; continue; }

                    const bool noClamp = (raw0 >= 0 && raw0 <= 65535 && raw1 >= 0 && raw1 <= 65535);
                    const bool fullPass = (sMin > (int32_t)hiMax[blk]);

                    int curX = sx0;
                    int rem = len;
                    while (rem > 0) {
                        const int subLen = (sprRgb && rem > 16) ? 16 : rem;
                        const int subOffX = curX - ix0;
                        const int32_t izSub = iz12_ix0 + subOffX * step12;
                        int32_t u16, v16, du16, dv16;
                        if (useAffine) {
                            u16 = affU0 + subOffX * affDu;
                            v16 = affV0 + subOffX * affDv;
                            du16 = affDu;
                            dv16 = affDv;
                        } else {
                            float uTex0, vTex0;
                            if (hasPrevEnd && prevEndOffX == subOffX) {
                                uTex0 = prevUTex;
                                vTex0 = prevVTex;
                            } else {
                                const float off0F = (float)subOffX;
                                const float iz0 = izIx0 + off0F * dizdx;
                                const float invU0 = (iz0 > 0.25f) ? (texWf / iz0) : (texWf / 0.25f);
                                const float invV0 = (iz0 > 0.25f) ? (texHf / iz0) : (texHf / 0.25f);
                                uTex0 = clampRangeF((uzS + off0F * duzdx) * invU0, -4096.0f, 4096.0f);
                                vTex0 = clampRangeF((vzS + off0F * dvzdx) * invV0, -4096.0f, 4096.0f);
                            }
                            u16 = (int32_t)(uTex0 * 65536.0f);
                            v16 = (int32_t)(vTex0 * 65536.0f);
                            if (subLen > 1) {
                                const float fl = (float)subLen;
                                const float off1F = (float)(subOffX + subLen);
                                const float iz1 = izIx0 + off1F * dizdx;
                                const float invU1 = (iz1 > 0.25f) ? (texWf / iz1) : (texWf / 0.25f);
                                const float invV1 = (iz1 > 0.25f) ? (texHf / iz1) : (texHf / 0.25f);
                                const float uTex1 = clampRangeF((uzS + off1F * duzdx) * invU1, -4096.0f, 4096.0f);
                                const float vTex1 = clampRangeF((vzS + off1F * dvzdx) * invV1, -4096.0f, 4096.0f);
                                const float stepScale = (subLen == 32) ? 2048.0f : ((subLen == 16) ? 4096.0f : (65536.0f / fl));
                                du16 = (int32_t)((uTex1 - uTex0) * stepScale);
                                dv16 = (int32_t)((vTex1 - vTex0) * stepScale);
                                hasPrevEnd = true;
                                prevEndOffX = subOffX + subLen;
                                prevUTex = uTex1;
                                prevVTex = vTex1;
                            } else {
                                du16 = 0;
                                dv16 = 0;
                                hasPrevEnd = false;
                            }
                        }

                        if (sprRgb) {
                            writeSpanSpr(crow, zrow, curX, subLen, sprRgb, sprPw, sprPh, izSub, step12,
                                         u16, v16, du16, dv16, fullPass, noClamp);
                        } else {
                            writeSpanTex(crow, zrow, curX, subLen, texIdx, pal, izSub, step12,
                                         u16, v16, du16, dv16, fullPass, noClamp);
                        }
                        curX += subLen;
                        rem -= subLen;
                    }

                    if (sMax > (int32_t)hiMax[blk]) hiMax[blk] = (uint16_t)sMax;
                    if (sx0 == bx && sx1 == bxEnd && sMin > (int32_t)hiMin[blk]) hiMin[blk] = (uint16_t)sMin;
                }
            }
        }

        xA16 += dx02_16;
        xB16 += stepB16;
        izA  += tr.dz02;
        uzA  += duz02;
        vzA  += dvz02;
    }
}

IRAM_ATTR static void processBand(int bandIdx, int workerId) {
    uint16_t* fb    = s_jobFb;
    const int rw = s_rw, rh = s_rh, bandH = s_bandH;
    const int by0 = bandIdx * bandH;
    const int bh  = (by0 + bandH <= rh) ? bandH : (rh - by0);
    if (bh <= 0) return;
    const int by1 = by0 + bh - 1;
    const int pix = rw * bh;

    uint16_t* bandC = s_jobDirectSram ? (fb + by0 * rw) : s_bandC[workerId];
    uint16_t* bandZ = s_bandZ[workerId];
    uint16_t* rowMinZ = s_rowMinZ[workerId];
    uint16_t* rowMaxZ = s_rowMaxZ[workerId];
    const int nBlk = (rw + 31) >> 5;
    const bool cbStagger = (s_jobExpandMode == 2);

    const uint32_t tR0 = (workerId == 0) ? micros() : 0;
    p4_zero128(bandZ, (size_t)pix * sizeof(uint16_t));
    memset(rowMinZ, 0, (size_t)bh * (size_t)nBlk * sizeof(uint16_t));
    memset(rowMaxZ, 0, (size_t)bh * (size_t)nBlk * sizeof(uint16_t));

    // Step B: Nur eingetragene Dreiecke (Front-to-Back!) rasterisieren
    int32_t node = s_bandHead[bandIdx];
    while (node >= 0) {
        rasterTriBand(s_tris[s_binTri[node]], bandC, bandZ,
                      rowMinZ + 0, rowMaxZ + 0, nBlk, rw, by0, by1, cbStagger);
        node = s_binNext[node];
    }

    // Step C: Deferred Sky Pass (fuellt nur verbliebene z==0-Bloecke/Pixel)
    const bool usePano = (s_skyUsePano && s_skyPano && s_skyPano->rgb && s_skyPano->w > 0 && s_skyPano->h > 0);
    const uint16_t* pRgb = usePano ? s_skyPano->rgb : nullptr;
    const int pw = usePano ? (int)s_skyPano->w : 0;
    const int ph = usePano ? (int)s_skyPano->h : 0;
    const bool pow2W = usePano && ((pw & (pw - 1)) == 0);
    const int pwMask = pw - 1;
    const int32_t du16 = s_skyUDu16;

    for (int ly = 0; ly < bh; ly++) {
        const int y = by0 + ly;
        uint16_t* crow = bandC + ly * rw;
        const uint16_t* zrow = bandZ + ly * rw;
        const uint16_t* hiMin = rowMinZ + ly * nBlk;
        const uint16_t* hiMax = rowMaxZ + ly * nBlk;

        const uint16_t* srcRow = nullptr;
        uint16_t solidCol = s_jobBgCol;
        if (usePano) {
            if (y < s_skyPanoTopY) solidCol = s_skyTopCol;
            else if (y >= s_skyPanoBotY) solidCol = s_skyGroundCol;
            else {
                int sy = ((y - s_skyPanoTopY) * ph) / s_skyPanoH;
                if (sy < 0) sy = 0; else if (sy >= ph) sy = ph - 1;
                srcRow = pRgb + sy * pw;
            }
        }
        const int32_t uRowStart = s_skyUStart16 + ((cbStagger && (y & 1)) ? (du16 >> 1) : 0);

        for (int blk = 0; blk < nBlk; blk++) {
            if (hiMin[blk] > 0) continue; // 100% durch Geometrie verdeckt
            const int bx = blk << 5;
            const int bxEnd = (bx + 31 < rw) ? (bx + 31) : (rw - 1);
            const int len = bxEnd - bx + 1;
            const bool emptyBlk = (hiMax[blk] == 0);

            if (!srcRow) {
                if (emptyBlk) {
                    p4_fill16_128(crow + bx, len, solidCol);
                } else {
                    for (int x = bx; x <= bxEnd; x++) {
                        if (zrow[x] == 0) crow[x] = solidCol;
                    }
                }
            } else {
                int32_t u16 = uRowStart + bx * du16;
                if (pow2W) {
                    if (emptyBlk) {
                        int x = bx;
                        uint32_t* crow32 = (uint32_t*)(crow + bx);
                        if (((uintptr_t)(crow + bx) & 3u) == 0u) {
                            for (; x + 1 <= bxEnd; x += 2) {
                                const uint32_t p0 = srcRow[(u16 >> 16) & pwMask]; u16 += du16;
                                const uint32_t p1 = srcRow[(u16 >> 16) & pwMask]; u16 += du16;
                                *crow32++ = p0 | (p1 << 16);
                            }
                        }
                        for (; x <= bxEnd; x++, u16 += du16) crow[x] = srcRow[(u16 >> 16) & pwMask];
                    } else {
                        for (int x = bx; x <= bxEnd; x++, u16 += du16) {
                            if (zrow[x] == 0) crow[x] = srcRow[(u16 >> 16) & pwMask];
                        }
                    }
                } else {
                    if (emptyBlk) {
                        for (int x = bx; x <= bxEnd; x++, u16 += du16) {
                            int sx = (u16 >> 16) % pw;
                            if (sx < 0) sx += pw;
                            crow[x] = srcRow[sx];
                        }
                    } else {
                        for (int x = bx; x <= bxEnd; x++, u16 += du16) {
                            if (zrow[x] == 0) {
                                int sx = (u16 >> 16) % pw;
                                if (sx < 0) sx += pw;
                                crow[x] = srcRow[sx];
                            }
                        }
                    }
                }
            }
        }
    }
    const uint32_t tR1 = (workerId == 0) ? micros() : 0;

    // Step D: Kompakter Z-Buffer-Downsample (disjunkte Zeilen je Band)
    uint32_t z32[256];
    const int zStepX = 1 << s_zShiftX;
    const int zStepY = 1 << s_zShiftY;
    const int zMaskY = zStepY - 1;
    int pairs = s_zw >> 1;
    if (pairs > 256) pairs = 256;
    for (int ly = 0; ly < bh; ly++) {
        const int y = by0 + ly;
        if (y & zMaskY) continue;
        const int hy = y >> s_zShiftY;
        if (hy >= s_zh) break;
        const uint16_t* zsrc = bandZ + ly * rw;
        for (int i = 0, sx = 0; i < pairs; i++, sx += (zStepX << 1)) {
            z32[i] = (uint32_t)zsrc[sx] | ((uint32_t)zsrc[sx + zStepX] << 16);
        }
        uint32_t* zdst = (uint32_t*)(s_zbufHalf + hy * s_zw);
        for (int i = 0; i < pairs; i++) zdst[i] = z32[i];
    }

    // Step E: Burst-Copy / Hybrid 2x2 / CB 2x1 ins Ziel-Framebuffer
    if (!s_jobDirectSram) {
        if (s_jobExpandMode == 0) {
            p4_copy128(fb + by0 * rw, bandC, (size_t)pix * sizeof(uint16_t));
        } else {
            uint16_t* line = s_expandLine[workerId];
            const int outW = s_jobW;
            const size_t outRowBytes = (size_t)outW * sizeof(uint16_t);
            if (s_jobExpandMode == 1 && line) {
                for (int ly = 0; ly < bh; ly++) {
                    const uint16_t* src = bandC + ly * rw;
                    uint32_t* dst32 = (uint32_t*)line;
                    for (int x = 0; x < rw; x++) {
                        const uint32_t p = src[x];
                        dst32[x] = p | (p << 16);
                    }
                    const int oy = (by0 + ly) << 1;
                    if (oy + 1 < s_jobH) {
                        p4_copy128(fb + oy * outW, line, outRowBytes);
                        p4_copy128(fb + (oy + 1) * outW, line, outRowBytes);
                    }
                }
            } else if (s_jobExpandMode == 2 && line) {
                for (int ly = 0; ly < bh; ly++) {
                    const int y = by0 + ly;
                    const uint16_t* src = bandC + ly * rw;
                    if ((y & 1) == 0) {
                        uint32_t* dst32 = (uint32_t*)line;
                        for (int x = 0; x < rw; x++) {
                            const uint32_t p = src[x];
                            dst32[x] = p | (p << 16);
                        }
                    } else {
                        line[0] = src[0];
                        uint16_t* dst = line + 1;
                        for (int x = 0; x < rw - 1; x++) {
                            const uint16_t p = src[x];
                            dst[0] = p;
                            dst[1] = p;
                            dst += 2;
                        }
                        line[outW - 1] = src[rw - 1];
                    }
                    p4_copy128(fb + y * outW, line, outRowBytes);
                }
            }
        }
    }

    if (workerId == 0) {
        const uint32_t tR2 = micros();
        s_perfC1RasterUs += (tR1 - tR0);
        s_perfC1CopyUs   += (tR2 - tR1);
    }
}

IRAM_ATTR static inline void drawPreparedSprite3DToBand(
    const PreparedSprite3D& sp, uint16_t* outBand, const uint16_t* bandZ,
    int rw, int outW, int outY0, int outY1, int expandMode)
{
    const int ys = (sp.y0 > outY0) ? sp.y0 : outY0;
    const int ye = (sp.y1 < outY1) ? sp.y1 : outY1;
    if (ys >= ye || !sp.png || !sp.png->rgb || !sp.png->alpha) return;

    const DecodedPng& png = *sp.png;
    const bool hasCrop = (png.rowX0 != nullptr && png.rowX1 != nullptr);
    const int halfSw = sp.sw >> 1;
    const int zShiftX = (expandMode != 0) ? 1 : 0;
    const bool cutout = (outW >= 800);
    const int stepX = sp.flipX ? -sp.step : sp.step;

    if (fabsf(sp.rotDeg) > 0.5f) {
        const float rad = sp.rotDeg * 0.0174532925f;
        const float ca = cosf(rad);
        const float sa = sinf(rad);
        const float pivotX = (float)sp.cx;
        const float pivotY = (float)(sp.by0 + (sp.sh >> 1));
        const float invScale = 1.0f / sp.scale;
        const float maxR = sqrtf((float)(halfSw * halfSw + (sp.sh >> 1) * (sp.sh >> 1))) + 2.0f;
        int rx0 = (int)floorf(pivotX - maxR);
        int rx1 = (int)ceilf(pivotX + maxR);
        if (rx0 < 0) rx0 = 0;
        if (rx1 > outW) rx1 = outW;
        if (rx0 >= rx1) return;
        const float halfW = (float)png.w * 0.5f;
        const float halfH = (float)png.h * 0.5f;
        for (int dy = ys; dy < ye; dy++) {
            const float fdy = (float)dy - pivotY;
            const int localY = dy - outY0;
            const int zy = (expandMode == 1) ? (localY >> 1) : localY;
            const uint16_t* zrow = bandZ + zy * rw;
            uint16_t* dstRow = outBand + localY * outW;
            const uint16_t sprZ = sp.sprZ;
            const float ux0 = ((float)rx0 - pivotX) * invScale;
            const float uy0 = fdy * invScale;
            float sxF = (ux0 * ca + uy0 * sa) + halfW;
            float syF = (-ux0 * sa + uy0 * ca) + halfH;
            const float dSx = ca * invScale;
            const float dSy = -sa * invScale;
            for (int dx = rx0; dx < rx1; dx++, sxF += dSx, syF += dSy) {
                if (sprZ < zrow[zShiftX ? (dx >> 1) : dx]) continue;
                int sx = (int)sxF;
                int sy = (int)syF;
                if ((unsigned)sx >= (unsigned)png.w || (unsigned)sy >= (unsigned)png.h) continue;
                if (sp.flipX) sx = (int)png.w - 1 - sx;
                const uint8_t a = png.alpha[sy * png.w + sx];
                if (cutout) {
                    if (a >= 110) dstRow[dx] = png.rgb[sy * png.w + sx];
                } else if (a > 16) {
                    const uint16_t fg = png.rgb[sy * png.w + sx];
                    dstRow[dx] = (a >= 245) ? fg : GameGfx::blend565(dstRow[dx], fg, a);
                }
            }
        }
        return;
    }

    for (int dy = ys; dy < ye; dy++) {
        const float u = (float)(dy - sp.by0) * sp.invSh;
        int sy = (int)(u * (float)png.h);
        if ((unsigned)sy >= (unsigned)png.h) continue;

        const int rowCx = sp.cx + (sp.shearPx != 0.0f ? (int)lrintf((1.0f - u) * sp.shearPx) : 0);
        const int bx0 = rowCx - halfSw;
        int x0, x1;
        if (hasCrop) {
            const uint16_t rx0 = png.rowX0[sy];
            const uint16_t rx1 = png.rowX1[sy];
            if (rx0 >= rx1) continue;
            const int fx0 = sp.flipX ? ((int)png.w - (int)rx1) : (int)rx0;
            const int fx1 = sp.flipX ? ((int)png.w - (int)rx0) : (int)rx1;
            const int sx0 = bx0 + (int)floorf((float)fx0 * sp.scale);
            const int sx1 = bx0 + (int)ceilf((float)fx1 * sp.scale);
            x0 = (sx0 < 0) ? 0 : sx0;
            x1 = (sx1 > outW) ? outW : sx1;
        } else {
            x0 = (bx0 < 0) ? 0 : bx0;
            x1 = (bx0 + sp.sw > outW) ? outW : (bx0 + sp.sw);
        }
        if (x0 < bx0) x0 = bx0;
        if (x1 > bx0 + sp.sw) x1 = bx0 + sp.sw;
        if (x0 < 0) x0 = 0;
        if (x1 > outW) x1 = outW;
        if (x0 >= x1) continue;

        const int localY = dy - outY0;
        const int zy = (expandMode == 1) ? (localY >> 1) : localY;
        const uint16_t* zrow = bandZ + zy * rw;
        uint16_t* dstRow = outBand + localY * outW;
        const uint16_t* rgbRow = png.rgb + sy * png.w;
        const uint8_t*  alpRow = png.alpha + sy * png.w;
        const uint16_t  sprZ   = sp.sprZ;

        int curX = sp.flipX ? ((png.w << 16) - 1 - (x0 - bx0) * sp.step) : ((x0 - bx0) * sp.step);
        if (cutout) {
            if (zShiftX == 0) {
                for (int dx = x0; dx < x1; dx++, curX += stepX) {
                    if (sprZ >= zrow[dx]) {
                        const int sx = curX >> 16;
                        if ((unsigned)sx < (unsigned)png.w && alpRow[sx] >= 110) {
                            dstRow[dx] = rgbRow[sx];
                        }
                    }
                }
            } else {
                for (int dx = x0; dx < x1; dx++, curX += stepX) {
                    if (sprZ >= zrow[dx >> 1]) {
                        const int sx = curX >> 16;
                        if ((unsigned)sx < (unsigned)png.w && alpRow[sx] >= 110) {
                            dstRow[dx] = rgbRow[sx];
                        }
                    }
                }
            }
        } else {
            if (zShiftX == 0) {
                for (int dx = x0; dx < x1; dx++, curX += stepX) {
                    if (sprZ >= zrow[dx]) {
                        const int sx = curX >> 16;
                        if ((unsigned)sx < (unsigned)png.w) {
                            const uint8_t a = alpRow[sx];
                            if (a > 16) {
                                const uint16_t fg = rgbRow[sx];
                                dstRow[dx] = (a >= 245) ? fg : GameGfx::blend565(dstRow[dx], fg, a);
                            }
                        }
                    }
                }
            } else {
                for (int dx = x0; dx < x1; dx++, curX += stepX) {
                    if (sprZ >= zrow[dx >> 1]) {
                        const int sx = curX >> 16;
                        if ((unsigned)sx < (unsigned)png.w) {
                            const uint8_t a = alpRow[sx];
                            if (a > 16) {
                                const uint16_t fg = rgbRow[sx];
                                dstRow[dx] = (a >= 245) ? fg : GameGfx::blend565(dstRow[dx], fg, a);
                            }
                        }
                    }
                }
            }
        }
    }
}

IRAM_ATTR static inline void drawSprite2DToBand(
    const OverlayCmd& cmd, uint16_t* outBand, int outW, int outY0, int outY1)
{
    const int ys = (cmd.y0 > outY0) ? cmd.y0 : outY0;
    const int ye = (cmd.y1 < outY1) ? cmd.y1 : outY1;
    if (ys >= ye || cmd.w <= 0 || cmd.h <= 0 || cmd.srcW == 0 || cmd.srcH == 0) return;

    const int srcW = (int)cmd.srcW, srcH = (int)cmd.srcH;
    const int sw = cmd.w, sh = cmd.h;
    const int by0 = cmd.y;
    const int step = cmd.step;
    const bool flipX = cmd.flag0;
    const bool centered3d = cmd.flag1;
    const int halfSw = sw >> 1;
    const float invSh = 1.0f / (float)sh;
    const int stepX = flipX ? -step : step;

    const DecodedPng* png = (cmd.kind == OvKind::SpritePng) ? (const DecodedPng*)cmd.ptr0 : nullptr;
    const bool hasCrop = (png && png->rowX0 != nullptr && png->rowX1 != nullptr);
    const float scale = (png && hasCrop && !centered3d) ? ((float)sw / (float)srcW) : 1.0f;

    for (int dy = ys; dy < ye; dy++) {
        int sy;
        int bx0;
        if (centered3d) {
            const float u = (float)(dy - by0) * invSh;
            sy = (int)(u * (float)srcH);
            bx0 = (cmd.x + (cmd.shearPx != 0.0f ? (int)lrintf((1.0f - u) * cmd.shearPx) : 0)) - halfSw;
        } else {
            sy = ((dy - by0) * step) >> 16;
            bx0 = cmd.x;
        }
        if ((unsigned)sy >= (unsigned)srcH) continue;

        int x0, x1;
        if (hasCrop && !centered3d) {
            const uint16_t rx0 = png->rowX0[sy];
            const uint16_t rx1 = png->rowX1[sy];
            if (rx0 >= rx1) continue;
            const int fx0 = flipX ? (srcW - (int)rx1) : (int)rx0;
            const int fx1 = flipX ? (srcW - (int)rx0) : (int)rx1;
            const int sx0 = bx0 + (int)floorf((float)fx0 * scale);
            const int sx1 = bx0 + (int)ceilf((float)fx1 * scale);
            x0 = (sx0 < 0) ? 0 : sx0;
            x1 = (sx1 > outW) ? outW : sx1;
        } else {
            x0 = (bx0 < 0) ? 0 : bx0;
            x1 = (bx0 + sw > outW) ? outW : (bx0 + sw);
        }
        if (x0 >= x1) continue;

        uint16_t* dstRow = outBand + (dy - outY0) * outW;
        int curX = flipX ? ((srcW << 16) - 1 - (x0 - bx0) * step) : ((x0 - bx0) * step);

        if (cmd.kind == OvKind::SpritePng) {
            const uint16_t* rgbRow = png->rgb + sy * srcW;
            const uint8_t*  alpRow = png->alpha + sy * srcW;
            for (int dx = x0; dx < x1; dx++, curX += stepX) {
                const int sx = curX >> 16;
                if ((unsigned)sx >= (unsigned)srcW) continue;
                const uint8_t a = alpRow[sx];
                if (a > 16) {
                    const uint16_t fg = rgbRow[sx];
                    dstRow[dx] = (a >= 245) ? fg : GameGfx::blend565(dstRow[dx], fg, a);
                }
            }
        } else if (cmd.kind == OvKind::Sprite8) {
            const uint8_t*  srcRow = (const uint8_t*)cmd.ptr0 + sy * srcW;
            const uint16_t* pal    = (const uint16_t*)cmd.ptr1;
            for (int dx = x0; dx < x1; dx++, curX += stepX) {
                const int sx = curX >> 16;
                if ((unsigned)sx >= (unsigned)srcW) continue;
                const uint8_t idx = srcRow[sx];
                if (idx != 0) dstRow[dx] = pal[idx];
            }
        } else {
            const uint8_t* srcRow = (const uint8_t*)cmd.ptr0 + sy * srcW * 3;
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
}

IRAM_ATTR static inline void drawTextToBand(
    const OverlayCmd& cmd, uint16_t* outBand, int outW, int outY0, int outBh)
{
    const char* s = (s_exec.ovText && cmd.extra < (uint32_t)OV_TEXT_CAP) ? (s_exec.ovText + cmd.extra) : nullptr;
    if (!s) return;
    int cx = cmd.x;
    const int by = cmd.y;
    const uint16_t col = cmd.col;
    if (cmd.flag0) { // micro 3x5
        while (*s) {
            const uint16_t cp = GameGfx::nextUtf8(s);
            uint8_t glyph[3];
            GameGfx::getGlyph3x5(cp, glyph);
            for (int i = 0; i < 3; i++) {
                const int px = cx + i;
                if ((unsigned)px >= (unsigned)outW) continue;
                const uint8_t bits = glyph[i];
                for (int r = 0; r < 5; r++) {
                    if (bits & (1u << r)) {
                        const int ly = (by + r) - outY0;
                        if ((unsigned)ly < (unsigned)outBh) outBand[ly * outW + px] = col;
                    }
                }
            }
            cx += 4;
        }
    } else {
        const int sc = cmd.w;
        while (*s) {
            const uint16_t cp = GameGfx::nextUtf8(s);
            uint8_t glyph[5];
            GameGfx::getGlyph5x7(cp, glyph);
            for (int i = 0; i < 5; i++) {
                const uint8_t bits = glyph[i];
                for (int r = 0; r < 7; r++) {
                    if (bits & (1u << r)) {
                        const int py = by + r * sc;
                        if (py + sc > outY0 && py < outY0 + outBh) {
                            GameGfx::fillRect32(outBand, outW, outBh, cx + i * sc, py - outY0, sc, sc, col);
                        }
                    }
                }
            }
            cx += 6 * sc;
        }
    }
}

IRAM_ATTR static inline void drawLineToBand(
    const OverlayCmd& cmd, uint16_t* outBand, int outW, int outY0, int outY1)
{
    int x0 = cmd.x, y0 = cmd.y;
    const int x1 = cmd.w, y1 = cmd.h;
    const uint16_t col = cmd.col;
    const int dx = abs(x1 - x0), sx = x0 < x1 ? 1 : -1;
    const int dy = -abs(y1 - y0), sy = y0 < y1 ? 1 : -1;
    int err = dx + dy;
    for (;;) {
        if (y0 >= outY0 && y0 < outY1 && (unsigned)x0 < (unsigned)outW) {
            outBand[(y0 - outY0) * outW + x0] = col;
        }
        if (x0 == x1 && y0 == y1) break;
        const int e2 = 2 * err;
        if (e2 >= dy) { err += dy; x0 += sx; }
        if (e2 <= dx) { err += dx; y0 += sy; }
    }
}

IRAM_ATTR static void processBandUnified(int bandIdx, int workerId, int& ping) {
    // Liest ausschliesslich die Momentaufnahme des abgeschickten Bildes (s_exec): im
    // Pipeline-Betrieb nimmt Kern 1 parallel schon das naechste Bild in den anderen Satz auf.
    const ExecFrame& X = s_exec;
    const int rw = X.rw, rh = X.rh, bandH = X.bandH;
    const int outW = X.outW, outH = X.outH;
    const int expandMode = X.expandMode;
    const int by0 = bandIdx * bandH;
    const int bh  = (by0 + bandH <= rh) ? bandH : (rh - by0);
    if (bh <= 0) return;
    const int by1 = by0 + bh - 1;
    const int outY0 = (expandMode == 1) ? (by0 << 1) : by0;
    int outBh = (expandMode == 1) ? (bh << 1) : bh;
    if (outY0 + outBh > outH) outBh = outH - outY0;
    if (outBh <= 0) return;
    const int outY1 = outY0 + outBh;

#ifdef ESP_PLATFORM
    if (s_dmaBusy[workerId][ping].load(std::memory_order_acquire)) {
        const uint32_t dl = millis() + 40;
        while (s_dmaBusy[workerId][ping].load(std::memory_order_acquire) && (int32_t)(millis() - dl) < 0) {}
    }
#endif

    uint16_t* outBand = s_outBand[workerId][ping];
    uint16_t* bandC   = (expandMode == 0) ? outBand : s_bandC[workerId];
    uint16_t* bandZ   = s_bandZ[workerId];
    uint16_t* rowMinZ = s_rowMinZ[workerId];
    uint16_t* rowMaxZ = s_rowMaxZ[workerId];
    const int nBlk = (rw + 31) >> 5;
    const bool cbStagger = (expandMode == 2);

    const uint32_t tR0 = (workerId == 0) ? micros() : 0;
    p4_zero128(bandZ, (size_t)rw * (size_t)bh * sizeof(uint16_t));
    memset(rowMinZ, 0, (size_t)bh * (size_t)nBlk * sizeof(uint16_t));
    memset(rowMaxZ, 0, (size_t)bh * (size_t)nBlk * sizeof(uint16_t));

    // Step B: 3D-Dreiecke in L2-SRAM rasterisieren
    int32_t node = X.bandHead[bandIdx];
    while (node >= 0) {
        rasterTriBand(X.tris[X.binTri[node]], bandC, bandZ, rowMinZ, rowMaxZ, nBlk, rw, by0, by1, cbStagger);
        node = X.binNext[node];
    }

    // Step C: Deferred Sky Pass in L2-SRAM
    const bool usePano = (X.usePano && X.pano && X.pano->rgb && X.pano->w > 0 && X.pano->h > 0);
    const uint16_t* pRgb = usePano ? X.pano->rgb : nullptr;
    const int pw = usePano ? (int)X.pano->w : 0;
    const int ph = usePano ? (int)X.pano->h : 0;
    const bool pow2W = usePano && ((pw & (pw - 1)) == 0);
    const int pwMask = pw - 1;
    const int32_t du16 = X.uDu16;

    for (int ly = 0; ly < bh; ly++) {
        const int y = by0 + ly;
        uint16_t* crow = bandC + ly * rw;
        const uint16_t* zrow = bandZ + ly * rw;
        const uint16_t* hiMin = rowMinZ + ly * nBlk;
        const uint16_t* hiMax = rowMaxZ + ly * nBlk;

        const uint16_t* srcRow = nullptr;
        uint16_t solidCol = X.bgCol;
        if (usePano) {
            if (y < X.panoTopY) solidCol = X.skyTopCol;
            else if (y >= X.panoBotY) solidCol = X.skyGroundCol;
            else {
                int sy = ((y - X.panoTopY) * ph) / X.panoH;
                if (sy < 0) sy = 0; else if (sy >= ph) sy = ph - 1;
                srcRow = pRgb + sy * pw;
            }
        }
        const int32_t uRowStart = X.uStart16 + ((cbStagger && (y & 1)) ? (du16 >> 1) : 0);

        for (int blk = 0; blk < nBlk; blk++) {
            if (hiMin[blk] > 0) continue;
            const int bx = blk << 5;
            const int bxEnd = (bx + 31 < rw) ? (bx + 31) : (rw - 1);
            const int len = bxEnd - bx + 1;
            const bool emptyBlk = (hiMax[blk] == 0);

            if (!srcRow) {
                if (emptyBlk) {
                    p4_fill16_128(crow + bx, len, solidCol);
                } else {
                    for (int x = bx; x <= bxEnd; x++) {
                        if (zrow[x] == 0) crow[x] = solidCol;
                    }
                }
            } else {
                int32_t u16 = uRowStart + bx * du16;
                if (pow2W) {
                    if (emptyBlk) {
                        int x = bx;
                        uint32_t* crow32 = (uint32_t*)(crow + bx);
                        if (((uintptr_t)(crow + bx) & 3u) == 0u) {
                            for (; x + 1 <= bxEnd; x += 2) {
                                const uint32_t p0 = srcRow[(u16 >> 16) & pwMask]; u16 += du16;
                                const uint32_t p1 = srcRow[(u16 >> 16) & pwMask]; u16 += du16;
                                *crow32++ = p0 | (p1 << 16);
                            }
                        }
                        for (; x <= bxEnd; x++, u16 += du16) crow[x] = srcRow[(u16 >> 16) & pwMask];
                    } else {
                        for (int x = bx; x <= bxEnd; x++, u16 += du16) {
                            if (zrow[x] == 0) crow[x] = srcRow[(u16 >> 16) & pwMask];
                        }
                    }
                } else {
                    if (emptyBlk) {
                        for (int x = bx; x <= bxEnd; x++, u16 += du16) {
                            int sx = (u16 >> 16) % pw;
                            if (sx < 0) sx += pw;
                            crow[x] = srcRow[sx];
                        }
                    } else {
                        for (int x = bx; x <= bxEnd; x++, u16 += du16) {
                            if (zrow[x] == 0) {
                                int sx = (u16 >> 16) % pw;
                                if (sx < 0) sx += pw;
                                crow[x] = srcRow[sx];
                            }
                        }
                    }
                }
            }
        }
    }

    // Step D: Hybrid / CB Expansion komplett innerhalb L2-SRAM -> outBand
    if (expandMode == 1) {
        const size_t outRowBytes = (size_t)outW * sizeof(uint16_t);
        for (int ly = 0; ly < bh; ly++) {
            const uint16_t* src = bandC + ly * rw;
            uint16_t* dstRow0 = outBand + (ly << 1) * outW;
            p4_expand2x_128(dstRow0, src, rw);
            if ((ly << 1) + 1 < outBh) {
                p4_copy128(dstRow0 + outW, dstRow0, outRowBytes);
            }
        }
    } else if (expandMode == 2) {
        for (int ly = 0; ly < bh; ly++) {
            const int y = by0 + ly;
            const uint16_t* src = bandC + ly * rw;
            uint16_t* dstRow = outBand + ly * outW;
            if ((y & 1) == 0) {
                p4_expand2x_128(dstRow, src, rw);
            } else {
                dstRow[0] = src[0];
                uint16_t* dst = dstRow + 1;
                for (int x = 0; x < rw - 1; x++) {
                    const uint16_t p = src[x];
                    dst[0] = p;
                    dst[1] = p;
                    dst += 2;
                }
                dstRow[outW - 1] = src[rw - 1];
            }
        }
    }
    const uint32_t tR1 = (workerId == 0) ? micros() : 0;

    // Step E: Statische Props direkt in outBand mit 1:1 SRAM bandZ zeichnen
    for (int pi = 0; pi < X.prepPropCnt; pi++) {
        const PreparedSprite3D& sp = X.prepProps[pi];
        if (sp.y1 <= outY0 || sp.y0 >= outY1) continue;
        drawPreparedSprite3DToBand(sp, outBand, bandZ, rw, outW, outY0, outY1, expandMode);
    }

    // Step F: Geordnete Display-List (Karts, Schatten, Items, HUD, Touch-Buttons) komplett in SRAM
    auto execOv = [&](const OverlayCmd& cmd) {
        switch (cmd.kind) {
            case OvKind::RectFill:
                GameGfx::fillRect32(outBand, outW, outBh, cmd.x, cmd.y - outY0, cmd.w, cmd.h, cmd.col);
                break;
            case OvKind::RectAlpha:
                GameGfx::blendRect(outBand, outW, outBh, cmd.x, cmd.y - outY0, cmd.w, cmd.h, cmd.col, cmd.alpha);
                break;
            case OvKind::Circle: {
                const int ys = (cmd.y0 > outY0) ? cmd.y0 : outY0;
                const int ye = (cmd.y1 < outY1) ? cmd.y1 : outY1;
                const int r2 = (int)cmd.w * (int)cmd.w;
                for (int dy = ys; dy < ye; dy++) {
                    const int ddy = dy - cmd.y;
                    const int dx = (int)sqrtf((float)(r2 - ddy * ddy));
                    GameGfx::fillRect32(outBand, outW, outBh, cmd.x - dx, dy - outY0, dx * 2 + 1, 1, cmd.col);
                }
                break;
            }
            case OvKind::Line:
                drawLineToBand(cmd, outBand, outW, outY0, outY1);
                break;
            case OvKind::Text:
                drawTextToBand(cmd, outBand, outW, outY0, outBh);
                break;
            case OvKind::SpritePng:
            case OvKind::Sprite8:
            case OvKind::SpriteRgb565A:
                drawSprite2DToBand(cmd, outBand, outW, outY0, outY1);
                break;
            case OvKind::Sprite3D:
                if (X.ovSpr3D && cmd.extra < (uint32_t)MAX_OV_SPR3D) {
                    drawPreparedSprite3DToBand(X.ovSpr3D[cmd.extra], outBand, bandZ, rw, outW, outY0, outY1, expandMode);
                }
                break;
        }
    };
    if (X.ovBinsActive) {
        int16_t node = X.ovBinHead[bandIdx];
        while (node >= 0) {
            const OverlayCmd& cmd = X.ovCmds[X.ovBinCmd[node]];
            if (cmd.y1 > outY0 && cmd.y0 < outY1) execOv(cmd);
            node = X.ovBinNext[node];
        }
    } else if (outY1 > X.ovMinY && outY0 < X.ovMaxY) {
        for (int ci = 0; ci < X.ovCnt; ci++) {
            const OverlayCmd& cmd = X.ovCmds[ci];
            if (cmd.y1 <= outY0 || cmd.y0 >= outY1) continue;
            execOv(cmd);
        }
    }
    const uint32_t tR2 = (workerId == 0) ? micros() : 0;

    // Step G: Ping-Pong AXI-GDMA Transfer in den PSRAM-Framebuffer
    uint16_t* dstFb = X.fb + (size_t)outY0 * (size_t)outW;
    const size_t bandBytes = (size_t)outBh * (size_t)outW * sizeof(uint16_t);
#ifdef ESP_PLATFORM
    if (s_dmaHdl[workerId] && s_outBandInternal &&
        (((uintptr_t)dstFb & 63u) == 0u) && ((bandBytes & 63u) == 0u)) {
        esp_cache_msync(outBand, bandBytes, ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_TYPE_DATA);
        s_dmaBusy[workerId][ping].store(true, std::memory_order_release);
        if (esp_async_memcpy(s_dmaHdl[workerId], dstFb, outBand, bandBytes, dmaDoneCb, (void*)&s_dmaBusy[workerId][ping]) == ESP_OK) {
            ping ^= 1;
        } else {
            s_dmaBusy[workerId][ping].store(false, std::memory_order_relaxed);
            s_frameAllDma.store(false, std::memory_order_relaxed);
            p4_copy128(dstFb, outBand, bandBytes);
        }
    } else
#endif
    {
        s_frameAllDma.store(false, std::memory_order_relaxed);
        p4_copy128(dstFb, outBand, bandBytes);
    }

    if (workerId == 0) {
        const uint32_t tR3 = micros();
        s_perfC1RasterUs += (tR1 - tR0);
        s_perfOvUs       += (tR2 - tR1);
        s_perfC1CopyUs   += (tR3 - tR2);
    }
}

static void drainWorkerDma(int workerId) {
#ifdef ESP_PLATFORM
    for (int p = 0; p < 2; p++) {
        const uint32_t dl = millis() + 50;
        while (s_dmaBusy[workerId][p].load(std::memory_order_acquire) && (int32_t)(millis() - dl) < 0) {}
    }
#else
    (void)workerId;
#endif
}

static bool drawSpritePngCore(uint16_t* fb, int w, int h, const DecodedPng& png,
                              float wx, float wy, float wz, float worldH,
                              float shearPx, bool flipX,
                              float& outSx, float& outSy, float& outScale, int yParity,
                              float rotDeg = 0.0f);

static void drawStaticProps(int yParity, int yMod = 2) {
    float sx, sy, sc;
    for (int vi = 0; vi < s_visPropCnt; vi++) {
        const StaticProp& pr = s_props[s_visPropIdx[vi]];
        if (!pr.png) continue;
        drawSpritePngCore(s_jobFb, s_jobW, s_jobH, *pr.png,
                          pr.wx, pr.wy, pr.wz, pr.worldH, 0.0f, pr.flipX,
                          sx, sy, sc, (yMod > 1) ? ((yParity << 8) | yMod) : -1);
    }
}

static void processVisQuadsWorker(int workerId);

#ifdef ESP_PLATFORM
static void r3dWorkerTask(void*) {
    while (!s_workerStop) {
        ulTaskNotifyTake(pdTRUE, portMAX_DELAY);
        if (s_workerStop) break;
        if (s_jobPhase == 1) {
            drawStaticProps(1, 2);
        } else if (s_jobPhase == 2) {
            processVisQuadsWorker(1);
        } else if (s_jobPhase == 3) {
            int ping = 0;
            const int nb = s_exec.bands; // Bandzahl des abgeschickten Bildes, nicht der Aufnahme
            while (true) {
                const int b = s_nextBand.fetch_add(1, std::memory_order_acq_rel);
                if (b >= nb) break;
                processBandUnified(b, 1, ping);
            }
            drainWorkerDma(1);
        } else {
            while (true) {
                const int b = s_nextBand.fetch_add(1, std::memory_order_acq_rel);
                if (b >= s_jobBands) break;
                processBand(b, 1);
            }
        }
        if (s_doneSem) xSemaphoreGive(s_doneSem);
    }
    if (s_doneSem) xSemaphoreGive(s_doneSem);
    s_workerTask = nullptr;
    vTaskDelete(nullptr);
}

static void ensureWorker() {
    if (!s_doneSem) {
        s_doneSem = xSemaphoreCreateBinary();
    }
    if (s_workerTask) return;
    s_workerStop = false;
    xTaskCreatePinnedToCore(r3dWorkerTask, "r3d_worker", 8192, nullptr, 1, &s_workerTask, 0);
}
#else
static void hostWorkerLoop(int workerId) {
    uint32_t seenGen = 0;
    while (true) {
        std::unique_lock<std::mutex> lk(s_workMtx);
        s_workCv.wait(lk, [&]() { return s_workGen != seenGen || s_workerStop; });
        if (s_workerStop && s_workGen == seenGen) break;
        seenGen = s_workGen;
        lk.unlock();

        if (s_jobPhase == 1) {
            drawStaticProps(workerId, MAX_WORKERS);
        } else if (s_jobPhase == 2) {
            processVisQuadsWorker(workerId);
        } else if (s_jobPhase == 3) {
            int ping = 0;
            const int nb = s_exec.bands; // Bandzahl des abgeschickten Bildes, nicht der Aufnahme
            while (true) {
                const int b = s_nextBand.fetch_add(1, std::memory_order_acq_rel);
                if (b >= nb) break;
                processBandUnified(b, workerId, ping);
            }
            drainWorkerDma(workerId);
        } else {
            while (true) {
                const int b = s_nextBand.fetch_add(1, std::memory_order_acq_rel);
                if (b >= s_jobBands) break;
                processBand(b, workerId);
            }
        }

        lk.lock();
        if (++s_workersDone >= s_workerCount) {
            s_doneCv.notify_one();
        }
        lk.unlock();
    }
}

static void ensureWorker() {
    if (s_workerCount == 0) {
        s_workerStop = false;
        s_workGen = 0;
        s_workersDone = 0;
        s_workerCount = MAX_WORKERS - 1;
        for (int i = 0; i < s_workerCount; i++) {
            s_workerThreads[i] = std::thread(hostWorkerLoop, i + 1);
        }
    }
}
#endif

void clear() {
    waitPipelineIdle(); // laufendes Pipeline-Bild darf nicht auf geaenderte Daten treffen
    ensureQuads();
    ensureTexAtlas();
    s_quadCnt    = 0;
    s_triCnt     = 0;
    s_propCnt    = 0;
    s_visPropCnt = 0;
    s_gridReady  = false;
    s_gridRefCnt = 0;
    s_globalCnt  = 0;
    s_fogStart  = 9.0f;
    s_fogSlope  = 1.9f;
    s_fogMin    = 186;
    s_skyPano        = nullptr;
    s_skyHorizonBias = 0.0f;
    s_skyUsePano     = false;
    s_sprTexCnt      = 0;
    for (int i = 0; i < MAX_SPR_TEX; i++) s_sprTex[i] = nullptr;
    clearTrackSpline();
    for (int i = 0; i < MAX_TEX; i++) {
        s_texScrollU[i] = 0.0f;
        s_texScrollV[i] = 0.0f;
    }
}

void setSkyPanorama(const DecodedPng* png, uint16_t skyTopCol, uint16_t groundCol, float horizonBias) {
    waitPipelineIdle(); // laufendes Pipeline-Bild darf nicht auf geaenderte Daten treffen
    s_skyPano        = (png && png->rgb && png->w > 0 && png->h > 0) ? png : nullptr;
    s_skyTopCol      = skyTopCol;
    s_skyGroundCol   = groundCol;
    s_skyHorizonBias = clampRangeF(horizonBias, -0.35f, 0.35f);
}

void setResolutionMode(int mode) {
    if (mode != s_resMode) waitPipelineIdle(); // Moduswechsel: laufendes Bild erst fertigstellen
    if (mode < 1) mode = 1;
    if (mode > 9) mode = 9;
    s_resMode = mode;
}

void setFog(float startDist, float slope, int minMul) {
    s_fogStart = (startDist < 0.0f) ? 0.0f : startDist;
    s_fogSlope = (slope < 0.0f) ? 0.0f : slope;
    if (minMul < 64) minMul = 64;
    if (minMul > 255) minMul = 255;
    s_fogMin = minMul;
}

void setDistScale(float mult) {
    s_distScale2 = (mult <= 0.0f) ? 0.0f : (mult * mult);
}

void release() {
    waitPipelineIdle(); // laufendes Pipeline-Bild darf nicht auf geaenderte Daten treffen
#ifdef ESP_PLATFORM
    if (s_workerTask) {
        s_workerStop = true;
        xTaskNotifyGive(s_workerTask);
        if (s_doneSem) xSemaphoreTake(s_doneSem, pdMS_TO_TICKS(500));
        const uint32_t dl = millis() + 250;
        while (s_workerTask && (int32_t)(millis() - dl) < 0) delay(2);
    }
    if (s_doneSem) {
        vSemaphoreDelete(s_doneSem);
        s_doneSem = nullptr;
    }
#else
    {
        std::lock_guard<std::mutex> lk(s_workMtx);
        s_workerStop = true;
    }
    s_workCv.notify_all();
    for (int i = 0; i < MAX_WORKERS - 1; i++) {
        if (s_workerThreads[i].joinable()) s_workerThreads[i].join();
    }
    s_workerCount = 0;
#endif
    s_quadCnt   = 0;
    s_triCnt    = 0;
    s_propCnt   = 0;
    s_visPropCnt = 0;
    s_visQuadCnt = 0;
    s_gridReady = false;
    s_distScale2 = 1.0f;
    s_texMask   = 0;
    s_skyPano   = nullptr;
    s_skyUsePano = false;
    freeDma();
    freeOutBands();
    if (s_quads)     { r3dFree(s_quads);     s_quads = nullptr; }
    if (s_props)     { r3dFree(s_props);     s_props = nullptr; }
    freeFrameSet(0);
    freeFrameSet(1);
    selectRecordingSet(0);
    s_pipeEnabled = false; // jedes Spiel schaltet Pipelining bei Bedarf selbst wieder ein
    s_pipeUnclaimed = false;
    if (s_gridRefs)  { r3dFree(s_gridRefs);  s_gridRefs = nullptr; }
    if (s_globalIdx) { r3dFree(s_globalIdx); s_globalIdx = nullptr; }
    if (s_visQuads)  { r3dFree(s_visQuads);  s_visQuads = nullptr; }
    clearTrackSpline();
    if (s_trackSegs) { r3dFree(s_trackSegs); s_trackSegs = nullptr; }
    s_ovCnt = s_ovSpr3DCnt = s_ovTextUsed = s_prepPropCnt = 0;
    s_unifiedActive = s_unifiedLastFrame = false;
    if (s_texIdx)    { r3dFree(s_texIdx);    s_texIdx = nullptr; }
    if (s_texPal)    { r3dFree(s_texPal);    s_texPal = nullptr; }
    for (int k = 0; k < MAX_WORKERS; k++) {
        if (s_bandC[k])      { r3dFree(s_bandC[k]);      s_bandC[k] = nullptr; }
        if (s_bandZ[k])      { r3dFree(s_bandZ[k]);      s_bandZ[k] = nullptr; }
        if (s_expandLine[k]) { r3dFree(s_expandLine[k]); s_expandLine[k] = nullptr; }
    }
    if (s_zbufHalf)  { r3dFree(s_zbufHalf);  s_zbufHalf = nullptr; }
    s_bandZCap = 0;
    s_bandCCap = 0;
    s_expandCap = 0;
    s_bandZInternal = false;
    s_bandCInternal = false;
    s_prevRw = 0;
    s_prevBandH = 0;
    s_prevNeedC = -1;
    s_zbufPix = 0;
    s_zbufInternal = false;
    s_zShiftX = s_zShiftY = s_outZShiftX = s_outZShiftY = 2;
}

static inline uint16_t lerp565(uint16_t a, uint16_t b, int num, int den) {
    const int ra = (a >> 11) & 31, ga = (a >> 5) & 63, ba = a & 31;
    const int rb = (b >> 11) & 31, gb = (b >> 5) & 63, bb = b & 31;
    const int r = ra + ((rb - ra) * num) / den;
    const int g = ga + ((gb - ga) * num) / den;
    const int bl = ba + ((bb - ba) * num) / den;
    return (uint16_t)((r << 11) | (g << 5) | bl);
}

struct TexBuildWork {
    uint16_t tmp[TEX_PIXELS];
    uint16_t uCol[TEX_PIXELS];
    uint16_t uCnt[TEX_PIXELS];
};

static void buildPalettedTex(int slot, TexBuildWork* w) {
    if (slot < 1 || slot > MAX_TEX || !s_texIdx || !s_texPal || !w) return;
    const uint16_t* srcRgb = w->tmp;
    uint16_t* uCol = w->uCol;
    uint16_t* uCnt = w->uCnt;
    int nUniq = 0;
    for (int i = 0; i < TEX_PIXELS; i++) {
        const uint16_t c = srcRgb[i];
        int found = -1;
        for (int j = 0; j < nUniq; j++) {
            if (uCol[j] == c) { found = j; break; }
        }
        if (found >= 0) {
            uCnt[found]++;
        } else {
            uCol[nUniq] = c;
            uCnt[nUniq] = 1;
            nUniq++;
        }
    }

    uint16_t pal[MAX_PAL_COLORS] = {};
    int palCnt = 0;
    if (nUniq <= MAX_PAL_COLORS) {
        palCnt = nUniq;
        for (int i = 0; i < palCnt; i++) pal[i] = uCol[i];
    } else {
        for (int k = 0; k < MAX_PAL_COLORS; k++) {
            int best = k;
            for (int j = k + 1; j < nUniq; j++) {
                if (uCnt[j] > uCnt[best]) best = j;
            }
            const uint16_t tc = uCol[k]; uCol[k] = uCol[best]; uCol[best] = tc;
            const uint16_t tn = uCnt[k]; uCnt[k] = uCnt[best]; uCnt[best] = tn;
            pal[k] = uCol[k];
        }
        palCnt = MAX_PAL_COLORS;
    }

    uint8_t* dstIdx = s_texIdx + (slot - 1) * TEX_PIXELS;
    for (int i = 0; i < TEX_PIXELS; i++) {
        const uint16_t c = srcRgb[i];
        int bestIdx = 0;
        int bestErr = 0x7FFFFFFF;
        const int r = (c >> 11) & 31, g = (c >> 5) & 63, b = c & 31;
        for (int pi = 0; pi < palCnt; pi++) {
            const uint16_t pc = pal[pi];
            if (pc == c) { bestIdx = pi; break; }
            const int dr = r - ((pc >> 11) & 31);
            const int dg = g - ((pc >> 5) & 63);
            const int db = b - (pc & 31);
            const int err = dr * dr * 4 + dg * dg + db * db * 4;
            if (err < bestErr) { bestErr = err; bestIdx = pi; }
        }
        dstIdx[i] = (uint8_t)bestIdx;
    }

    for (int lvl = 0; lvl < SHADE_LEVELS; lvl++) {
        uint16_t* dstPal = s_texPal + (((slot - 1) * SHADE_LEVELS + lvl) * MAX_PAL_COLORS);
        const uint8_t sVal = (uint8_t)(lvl + 3); // 3..7
        for (int pi = 0; pi < palCnt; pi++) {
            dstPal[pi] = fastShadeTex565(pal[pi], sVal);
        }
        for (int pi = palCnt; pi < MAX_PAL_COLORS; pi++) dstPal[pi] = 0;
    }
}

void genTex(int slot, const char* preset, uint16_t colA, uint16_t colB) {
    waitPipelineIdle(); // laufendes Pipeline-Bild darf nicht auf geaenderte Daten treffen
    if (slot < 1 || slot > MAX_TEX) return;
    ensureTexAtlas();
    if (!s_texIdx || !s_texPal) return;
    TexBuildWork* work = (TexBuildWork*)r3dAllocPsram(sizeof(TexBuildWork));
    if (!work) return;
    uint16_t* tmp = work->tmp;
    s_texMask |= (1u << (slot - 1));

    const uint16_t mid  = lerp565(colA, colB, 1, 2);
    const uint16_t dark = shadeRgb565(colA, 196);
    const uint16_t lite = lerp565(colA, 0xFFFFu, 1, 3);

    for (int y = 0; y < TEX_SZ; y++) {
        for (int x = 0; x < TEX_SZ; x++) {
            const uint32_t h = (uint32_t)(x * 73856093u ^ y * 19349663u ^ (slot * 83492791u));
            const int grain = (int)((h >> 16) & 7);
            uint16_t p = colA;

            if (!preset || strcmp(preset, "asphalt") == 0) {
                p = (grain == 0) ? colB : ((grain == 1) ? dark : colA);
                if ((x & 31) == 0 || (x & 31) == 31) p = mid;
            } else if (strcmp(preset, "lawn") == 0) {
                p = (grain <= 1) ? colB : ((grain == 2 && ((x ^ y) & 1)) ? lite : colA);
            } else if (strcmp(preset, "sand") == 0) {
                p = (grain == 0) ? lite : ((grain >= 6) ? colB : colA);
            } else if (strcmp(preset, "water") == 0) {
                const int wave = ((x + ((y * 2) & 31)) & 15);
                p = (wave <= 2) ? lite : ((wave <= 6) ? colB : colA);
            } else if (strcmp(preset, "wood") == 0) {
                const bool seam = (y % 8 == 0);
                const bool ring = ((x + (y >> 1)) % 7 == 0);
                p = seam ? dark : (ring ? colB : ((grain == 0) ? mid : colA));
            } else if (strcmp(preset, "facade") == 0) {
                const int fx = x & 15, fy = y & 15;
                const bool isWin = (fx >= 4 && fx <= 11 && fy >= 3 && fy <= 11);
                if (isWin) {
                    p = (fx == 4 || fy == 3) ? lite : colB;
                    if (fx == 5 && fy == 4) p = 0xFFFFu;
                } else {
                    p = (fy == 0) ? dark : colA;
                }
            } else if (strcmp(preset, "roof") == 0) {
                const int row = y >> 3;
                const int sx = (x + (row & 1) * 4) & 7;
                p = (y % 8 == 0 || sx == 0) ? dark : ((y % 8 == 1) ? lite : ((grain == 0) ? colB : colA));
            } else if (strcmp(preset, "concrete") == 0) {
                const bool seam = (x == 0 || y == 0);
                p = seam ? dark : ((grain <= 1) ? colB : colA);
            } else if (strcmp(preset, "hedge") == 0) {
                const int cx = (x & 7) - 4, cy = (y & 7) - 4;
                p = (cx * cx + cy * cy <= 5) ? lite : ((grain >= 5) ? colB : colA);
            } else if (strcmp(preset, "parquet") == 0) {
                const bool horiz = ((x ^ y) & 8) != 0;
                const bool seam = horiz ? (y % 8 == 0) : (x % 8 == 0);
                p = seam ? dark : (horiz ? colA : colB);
            } else if (strcmp(preset, "rug") == 0) {
                const int bx = x & 15, by = y & 15;
                const bool diag = (bx == by) || (bx + by == 15);
                p = diag ? colB : (((x + y) & 8) ? mid : colA);
            } else if (strcmp(preset, "sofa") == 0) {
                const bool tuft = ((x % 16 == 8) && (y % 16 == 8));
                p = tuft ? dark : (((x ^ y) & 1) ? mid : colA);
            } else if (strcmp(preset, "bookshelf") == 0) {
                if (y % 8 == 0) {
                    p = 0xFFFFu; // weisser Regalboden
                } else {
                    static const uint16_t bCols[6] = { 0xF800u, 0x051Fu, 0xFFE0u, 0x07E0u, 0xF81Fu, 0xFD20u };
                    const int bi = (x >> 2) + (y >> 3) * 3;
                    p = (x % 4 == 0) ? dark : bCols[bi % 6];
                }
            } else if (strcmp(preset, "tiles") == 0) {
                p = (x % 16 == 0 || y % 16 == 0) ? dark : ((grain == 0) ? colB : colA);
            } else if (strcmp(preset, "turbo") == 0) {
                const int cx = (x < 16) ? (15 - x) : (x - 16);
                const bool chev = ((y + cx) & 15) < 5;
                p = chev ? colB : colA;
            } else if (strcmp(preset, "turbo_chevron") == 0) {
                if (x <= 1 || x >= 30) {
                    p = 0x18E3u; // Dunkler Metallrand
                } else {
                    const int cx = (x < 16) ? (15 - x) : (x - 16);
                    const int band = (y + cx) & 15;
                    if (band < 5)       p = 0xFFFFu; // Strahlend weiss-gelber Kern
                    else if (band < 8)  p = colB;    // Leuchtendes Goldgelb
                    else                p = colA;    // Kraeftiges Orange-Gold
                }
            } else if (strcmp(preset, "water_ripple") == 0) {
                const float dx = ((float)x - 15.5f) / 14.5f;
                const float dy = ((float)y - 15.5f) / 14.5f;
                const float r2 = dx * dx + dy * dy;
                const float r  = sqrtf(r2);
                const int ring = (int)(r * 11.0f) & 3;
                if (r2 > 0.92f)       p = dark;
                else if (ring == 0)   p = 0xFFFFu; // Helle Wasserwelle
                else if (ring == 1)   p = colB;    // Schaum-Cyan
                else                  p = colA;    // Tiefes Pfuetzen-Blau
            } else if (strcmp(preset, "ice_tile") == 0) {
                const bool seam = (x % 16 == 0 || y % 16 == 0);
                const bool shine = (((x + y) & 15) <= 1);
                p = seam ? colB : (shine ? 0xFFFFu : colA);
            } else if (strcmp(preset, "conveyor") == 0) {
                const int cx = (x < 16) ? (15 - x) : (x - 16);
                const bool bar = ((y + (cx >> 1)) & 7) < 2;
                p = (x <= 1 || x >= 30) ? colB : (bar ? mid : colA);
            } else { // checker
                p = (((x >> 3) ^ (y >> 3)) & 1) ? colB : colA;
            }

            tmp[y * TEX_SZ + x] = p;
        }
    }
    buildPalettedTex(slot, work);
    r3dFree(work);
}

bool setTexFromPng(int slot, const DecodedPng& png) {
    waitPipelineIdle(); // laufendes Pipeline-Bild darf nicht auf geaenderte Daten treffen
    if (slot < 1 || slot > MAX_TEX || !png.rgb || png.w <= 0 || png.h <= 0) return false;
    ensureTexAtlas();
    if (!s_texIdx || !s_texPal) return false;
    TexBuildWork* work = (TexBuildWork*)r3dAllocPsram(sizeof(TexBuildWork));
    if (!work) return false;
    for (int y = 0; y < TEX_SZ; y++) {
        const int sy = (y * png.h) / TEX_SZ;
        for (int x = 0; x < TEX_SZ; x++) {
            const int sx = (x * png.w) / TEX_SZ;
            work->tmp[y * TEX_SZ + x] = png.rgb[sy * png.w + sx];
        }
    }
    buildPalettedTex(slot, work);
    r3dFree(work);
    s_texMask |= (1u << (slot - 1));
    return true;
}

void setTexScroll(int slot, float duPerSec, float dvPerSec) {
    if (slot < 1 || slot > MAX_TEX) return;
    s_texScrollU[slot - 1] = duPerSec;
    s_texScrollV[slot - 1] = dvPerSec;
}

static void pushPrimInternal(const float* x, const float* y, const float* z,
                             const float* u, const float* v, int nVerts,
                             uint16_t col, float maxDist, uint8_t flags, uint8_t texId) {
    ensureQuads();
    if (!s_quads || s_quadCnt >= MAX_QUADS) return;
    s_gridReady = false;

    Quad3D& q = s_quads[s_quadCnt++];
    float cx = 0, cy = 0, cz = 0;
    for (int i = 0; i < nVerts; i++) {
        q.x[i] = x[i]; q.y[i] = y[i]; q.z[i] = z[i];
        q.u[i] = u ? u[i] : 0.0f;
        q.v[i] = v ? v[i] : 0.0f;
        cx += x[i]; cy += y[i]; cz += z[i];
    }
    if (nVerts == 3) {
        q.x[3] = x[2]; q.y[3] = y[2]; q.z[3] = z[2];
        q.u[3] = q.u[2]; q.v[3] = q.v[2];
        flags |= 4;
    } else {
        flags &= ~4;
    }
    const float invN = (nVerts == 3) ? (1.0f / 3.0f) : 0.25f;
    cx *= invN; cy *= invN; cz *= invN;
    q.cx = cx; q.cy = cy; q.cz = cz;
    float r2 = 0.0f;
    for (int i = 0; i < nVerts; i++) {
        const float dx = x[i] - cx, dy = y[i] - cy, dz = z[i] - cz;
        const float d2 = dx * dx + dy * dy + dz * dz;
        if (d2 > r2) r2 = d2;
    }
    q.rad = sqrtf(r2) + 0.05f;
    const float e1x = x[1] - x[0], e1y = y[1] - y[0], e1z = z[1] - z[0];
    const float e2x = x[2] - x[0], e2y = y[2] - y[0], e2z = z[2] - z[0];
    q.nx = e1y * e2z - e1z * e2y;
    q.ny = e1z * e2x - e1x * e2z;
    q.nz = e1x * e2y - e1y * e2x;
    q.maxDist2 = (maxDist > 0.0f) ? (maxDist * maxDist) : 0.0f;
    q.col = col;
    q.flags = flags;
    q.texId = (texId <= MAX_TEX || (texId >= 128 && (int)(texId - 128) < MAX_SPR_TEX)) ? texId : 0;
}

void addTri(const float x[3], const float y[3], const float z[3],
            uint16_t col, float maxDist, uint8_t flags,
            uint8_t texId, const float u[3], const float v[3]) {
    const float defU[3] = { 0.0f, 1.0f, 0.5f };
    const float defV[3] = { 0.0f, 0.0f, 1.0f };
    pushPrimInternal(x, y, z, u ? u : defU, v ? v : defV, 3, col, maxDist, flags, texId);
}

void addQuad(const float x[4], const float y[4], const float z[4],
             uint16_t col, float maxDist, uint8_t flags) {
    pushPrimInternal(x, y, z, nullptr, nullptr, 4, col, maxDist, flags, 0);
}

void addQuadTex(const float x[4], const float y[4], const float z[4],
                uint16_t col, float maxDist, uint8_t flags,
                uint8_t texId, float uScale, float vScale) {
    const float u[4] = { 0.0f, uScale, uScale, 0.0f };
    const float v[4] = { 0.0f, 0.0f,   vScale, vScale };
    pushPrimInternal(x, y, z, u, v, 4, col, maxDist, flags, texId);
}

void addQuadSprite(const DecodedPng* png, const float x[4], const float y[4], const float z[4],
                   float maxDist, uint8_t flags) {
    if (!png || !png->rgb || png->w <= 0 || png->h <= 0) {
        addQuad(x, y, z, 0xFFFFu, maxDist, flags);
        return;
    }
    int slot = -1;
    for (int i = 0; i < s_sprTexCnt; i++) {
        if (s_sprTex[i] == png) { slot = i; break; }
    }
    if (slot < 0) {
        if (s_sprTexCnt >= MAX_SPR_TEX) {
            addQuad(x, y, z, 0xFFFFu, maxDist, flags);
            return;
        }
        slot = s_sprTexCnt++;
        s_sprTex[slot] = png;
    }
    const float u[4] = { 0.0f, 1.0f, 1.0f, 0.0f };
    const float v[4] = { 0.0f, 0.0f, 1.0f, 1.0f };
    pushPrimInternal(x, y, z, u, v, 4, 0xFFFFu, maxDist, flags, (uint8_t)(128 + slot));
}

void addBox(float x0, float y0, float z0,
            float x1, float y1, float z1,
            uint16_t cTop, uint16_t cSideX, uint16_t cSideZ, uint16_t cBot,
            float maxDist, uint8_t faceMask, uint8_t flags) {
    addBoxTex(x0, y0, z0, x1, y1, z1, cTop, cSideX, cSideZ, cBot, maxDist, faceMask, flags, 0, 0, 1.0f);
}

void addBoxTex(float x0, float y0, float z0,
               float x1, float y1, float z1,
               uint16_t cTop, uint16_t cSideX, uint16_t cSideZ, uint16_t cBot,
               float maxDist, uint8_t faceMask, uint8_t flags,
               uint8_t texTop, uint8_t texSide, float uvScale) {
    if (x1 < x0) { const float t = x0; x0 = x1; x1 = t; }
    if (y1 < y0) { const float t = y0; y0 = y1; y1 = t; }
    if (z1 < z0) { const float t = z0; z0 = z1; z1 = t; }

    const float dx = x1 - x0, dy = y1 - y0, dz = z1 - z0;
    const float us = (uvScale > 0.0f) ? uvScale : 0.1f;

    if (faceMask & 1) { // +Y top
        const float vx[4] = { x0, x1, x1, x0 };
        const float vy[4] = { y1, y1, y1, y1 };
        const float vz[4] = { z1, z1, z0, z0 };
        if (texTop) addQuadTex(vx, vy, vz, cTop, maxDist, flags, texTop, dx * us, dz * us);
        else        addQuad(vx, vy, vz, cTop, maxDist, flags);
    }
    if (faceMask & 2) { // -Y bottom
        const float vx[4] = { x0, x1, x1, x0 };
        const float vy[4] = { y0, y0, y0, y0 };
        const float vz[4] = { z0, z0, z1, z1 };
        addQuad(vx, vy, vz, cBot, maxDist, flags);
    }
    if (faceMask & 4) { // -X west
        const float vx[4] = { x0, x0, x0, x0 };
        const float vy[4] = { y1, y1, y0, y0 };
        const float vz[4] = { z1, z0, z0, z1 };
        if (texSide) addQuadTex(vx, vy, vz, cSideX, maxDist, flags, texSide, dz * us, dy * us);
        else         addQuad(vx, vy, vz, cSideX, maxDist, flags);
    }
    if (faceMask & 8) { // +X east
        const float vx[4] = { x1, x1, x1, x1 };
        const float vy[4] = { y1, y1, y0, y0 };
        const float vz[4] = { z0, z1, z1, z0 };
        if (texSide) addQuadTex(vx, vy, vz, cSideX, maxDist, flags, texSide, dz * us, dy * us);
        else         addQuad(vx, vy, vz, cSideX, maxDist, flags);
    }
    if (faceMask & 16) { // -Z south
        const float vx[4] = { x0, x1, x1, x0 };
        const float vy[4] = { y1, y1, y0, y0 };
        const float vz[4] = { z0, z0, z0, z0 };
        if (texSide) addQuadTex(vx, vy, vz, cSideZ, maxDist, flags, texSide, dx * us, dy * us);
        else         addQuad(vx, vy, vz, cSideZ, maxDist, flags);
    }
    if (faceMask & 32) { // +Z north
        const float vx[4] = { x1, x0, x0, x1 };
        const float vy[4] = { y1, y1, y0, y0 };
        const float vz[4] = { z1, z1, z1, z1 };
        if (texSide) addQuadTex(vx, vy, vz, cSideZ, maxDist, flags, texSide, dx * us, dy * us);
        else         addQuad(vx, vy, vz, cSideZ, maxDist, flags);
    }
}

void finalize() {
    ensureQuads();
    s_gridRefCnt = 0;
    s_globalCnt  = 0;
    for (int c = 0; c <= GRID_CELLS; c++) s_cellOff[c] = 0;
    if (!s_quads || !s_gridRefs || !s_globalIdx || s_quadCnt <= 0) {
        s_gridReady = true;
        return;
    }

    float minX = 1e9f, maxX = -1e9f, minZ = 1e9f, maxZ = -1e9f;
    for (int qi = 0; qi < s_quadCnt; qi++) {
        const Quad3D& q = s_quads[qi];
        const int nv = (q.flags & 4) ? 3 : 4;
        for (int i = 0; i < nv; i++) {
            if (q.x[i] < minX) minX = q.x[i];
            if (q.x[i] > maxX) maxX = q.x[i];
            if (q.z[i] < minZ) minZ = q.z[i];
            if (q.z[i] > maxZ) maxZ = q.z[i];
        }
    }
    if (maxX - minX < 8.0f) maxX = minX + 8.0f;
    if (maxZ - minZ < 8.0f) maxZ = minZ + 8.0f;
    s_gMinX = minX; s_gMaxX = maxX;
    s_gMinZ = minZ; s_gMaxZ = maxZ;
    s_gInvW = (float)GRID_N / (maxX - minX);
    s_gInvD = (float)GRID_N / (maxZ - minZ);

    const float cellW = (maxX - minX) / (float)GRID_N;
    const float cellD = (maxZ - minZ) / (float)GRID_N;
    const float cellHalfXZ = 0.5f * sqrtf(cellW * cellW + cellD * cellD);
    for (int cz = 0; cz < GRID_N; cz++) {
        for (int cx = 0; cx < GRID_N; cx++) {
            const int ci = cz * GRID_N + cx;
            s_cellCx[ci]   = minX + ((float)cx + 0.5f) * cellW;
            s_cellCz[ci]   = minZ + ((float)cz + 0.5f) * cellD;
            s_cellMinY[ci] = 1e9f;
            s_cellMaxY[ci] = -1e9f;
        }
    }

    uint16_t counts[GRID_CELLS] = {};
    for (int qi = 0; qi < s_quadCnt; qi++) {
        const Quad3D& q = s_quads[qi];
        const int nv = (q.flags & 4) ? 3 : 4;
        float qMinX = 1e9f, qMaxX = -1e9f, qMinY = 1e9f, qMaxY = -1e9f, qMinZ = 1e9f, qMaxZ = -1e9f;
        for (int i = 0; i < nv; i++) {
            if (q.x[i] < qMinX) qMinX = q.x[i]; if (q.x[i] > qMaxX) qMaxX = q.x[i];
            if (q.y[i] < qMinY) qMinY = q.y[i]; if (q.y[i] > qMaxY) qMaxY = q.y[i];
            if (q.z[i] < qMinZ) qMinZ = q.z[i]; if (q.z[i] > qMaxZ) qMaxZ = q.z[i];
        }
        int cx0 = (int)((qMinX - minX) * s_gInvW);
        int cx1 = (int)((qMaxX - minX) * s_gInvW);
        int cz0 = (int)((qMinZ - minZ) * s_gInvD);
        int cz1 = (int)((qMaxZ - minZ) * s_gInvD);
        if (cx0 < 0) cx0 = 0; else if (cx0 >= GRID_N) cx0 = GRID_N - 1;
        if (cx1 < 0) cx1 = 0; else if (cx1 >= GRID_N) cx1 = GRID_N - 1;
        if (cz0 < 0) cz0 = 0; else if (cz0 >= GRID_N) cz0 = GRID_N - 1;
        if (cz1 < 0) cz1 = 0; else if (cz1 >= GRID_N) cz1 = GRID_N - 1;
        const int span = (cx1 - cx0 + 1) * (cz1 - cz0 + 1);
        if (span > 9 && s_globalCnt < MAX_GLOBAL) {
            continue;
        }
        for (int cz = cz0; cz <= cz1; cz++) {
            for (int cx = cx0; cx <= cx1; cx++) {
                const int ci = cz * GRID_N + cx;
                counts[ci]++;
                if (qMinY < s_cellMinY[ci]) s_cellMinY[ci] = qMinY;
                if (qMaxY > s_cellMaxY[ci]) s_cellMaxY[ci] = qMaxY;
            }
        }
    }

    int running = 0;
    for (int ci = 0; ci < GRID_CELLS; ci++) {
        s_cellOff[ci] = running;
        running += counts[ci];
        if (s_cellMinY[ci] > s_cellMaxY[ci]) {
            s_cellMinY[ci] = 0.0f; s_cellMaxY[ci] = 0.0f;
            s_cellRad[ci]  = cellHalfXZ;
        } else {
            const float hy = 0.5f * (s_cellMaxY[ci] - s_cellMinY[ci]);
            s_cellRad[ci]  = sqrtf(cellHalfXZ * cellHalfXZ + hy * hy) + 2.0f;
        }
    }
    s_cellOff[GRID_CELLS] = running;
    s_gridRefCnt = (running <= MAX_GRID_REFS) ? running : MAX_GRID_REFS;

    uint16_t writePos[GRID_CELLS];
    for (int ci = 0; ci < GRID_CELLS; ci++) writePos[ci] = (uint16_t)s_cellOff[ci];

    for (int qi = 0; qi < s_quadCnt; qi++) {
        const Quad3D& q = s_quads[qi];
        const int nv = (q.flags & 4) ? 3 : 4;
        float qMinX = 1e9f, qMaxX = -1e9f, qMinZ = 1e9f, qMaxZ = -1e9f;
        for (int i = 0; i < nv; i++) {
            if (q.x[i] < qMinX) qMinX = q.x[i]; if (q.x[i] > qMaxX) qMaxX = q.x[i];
            if (q.z[i] < qMinZ) qMinZ = q.z[i]; if (q.z[i] > qMaxZ) qMaxZ = q.z[i];
        }
        int cx0 = (int)((qMinX - minX) * s_gInvW);
        int cx1 = (int)((qMaxX - minX) * s_gInvW);
        int cz0 = (int)((qMinZ - minZ) * s_gInvD);
        int cz1 = (int)((qMaxZ - minZ) * s_gInvD);
        if (cx0 < 0) cx0 = 0; else if (cx0 >= GRID_N) cx0 = GRID_N - 1;
        if (cx1 < 0) cx1 = 0; else if (cx1 >= GRID_N) cx1 = GRID_N - 1;
        if (cz0 < 0) cz0 = 0; else if (cz0 >= GRID_N) cz0 = GRID_N - 1;
        if (cz1 < 0) cz1 = 0; else if (cz1 >= GRID_N) cz1 = GRID_N - 1;
        const int span = (cx1 - cx0 + 1) * (cz1 - cz0 + 1);
        if (span > 9 && s_globalCnt < MAX_GLOBAL) {
            s_globalIdx[s_globalCnt++] = (uint16_t)qi;
            continue;
        }
        for (int cz = cz0; cz <= cz1; cz++) {
            for (int cx = cx0; cx <= cx1; cx++) {
                const int ci = cz * GRID_N + cx;
                const int dst = writePos[ci];
                if (dst < MAX_GRID_REFS && dst < s_cellOff[ci + 1]) {
                    s_gridRefs[dst] = (uint16_t)qi;
                    writePos[ci] = (uint16_t)(dst + 1);
                }
            }
        }
    }
    s_gridReady = true;
}

IRAM_ATTR static inline void addTri2D(ScrVert v0, ScrVert v1, ScrVert v2, uint16_t col,
                            uint8_t texId, uint8_t shadeLvl, int rw, int rh,
                            Tri2D* outBuf, int& outCnt, int outCap) {
    if (!outBuf || outCnt >= outCap) return;
    if (v1.y < v0.y) { const ScrVert t = v0; v0 = v1; v1 = t; }
    if (v2.y < v0.y) { const ScrVert t = v0; v0 = v2; v2 = t; }
    if (v2.y < v1.y) { const ScrVert t = v1; v1 = v2; v2 = t; }

    if (v2.y <= 0.0f || v0.y >= (float)rh) return;
    const float h02 = v2.y - v0.y;
    if (h02 < 0.25f) return;

    float minX = v0.x, maxX = v0.x;
    if (v1.x < minX) minX = v1.x; else if (v1.x > maxX) maxX = v1.x;
    if (v2.x < minX) minX = v2.x; else if (v2.x > maxX) maxX = v2.x;
    if (maxX <= 0.0f || minX >= (float)rw || (maxX - minX) < 0.75f) return;

    const float denom = (v1.x - v0.x) * h02 - (v2.x - v0.x) * (v1.y - v0.y);
    if (fabsf(denom) < 0.02f) return;

    const float ysF = v0.y + 0.499f;
    const float yeF = v2.y - 0.5f;
    int yStart = (ysF > 0.0f) ? (int)ysF : 0;
    int yEnd   = (yeF >= 0.0f) ? (int)yeF : -1;
    if (yEnd >= rh) yEnd = rh - 1;
    if (yStart > yEnd) return;

    Tri2D& tr = outBuf[outCnt++];
    tr.x0 = v0.x; tr.y0 = v0.y; tr.iz0 = v0.iz; tr.uz0 = v0.uz; tr.vz0 = v0.vzTex;
    tr.x1 = v1.x; tr.y1 = v1.y; tr.x2 = v2.x;
    const float invH02 = 1.0f / h02;
    const float invDenom = 1.0f / denom;
    const float h01 = v1.y - v0.y;
    tr.dx02 = (v2.x - v0.x) * invH02;
    tr.dz02 = (v2.iz - v0.iz) * invH02;
    tr.h01  = h01;
    tr.h12  = v2.y - v1.y;
    tr.dx01 = (tr.h01 > 0.05f) ? ((v1.x - v0.x) / tr.h01) : 0.0f;
    tr.dx12 = (tr.h12 > 0.05f) ? ((v2.x - v1.x) / tr.h12) : 0.0f;
    tr.dx02_16 = (int32_t)(clampRangeF(tr.dx02, -16000.0f, 16000.0f) * 65536.0f);
    tr.dx01_16 = (int32_t)(clampRangeF(tr.dx01, -16000.0f, 16000.0f) * 65536.0f);
    tr.dx12_16 = (int32_t)(clampRangeF(tr.dx12, -16000.0f, 16000.0f) * 65536.0f);
    tr.dizdx = ((v1.iz - v0.iz) * h02 - (v2.iz - v0.iz) * h01) * invDenom;

    if (texId > 0) {
        tr.duz02 = (v2.uz    - v0.uz)    * invH02;
        tr.dvz02 = (v2.vzTex - v0.vzTex) * invH02;
        tr.duzdx = ((v1.uz    - v0.uz)    * h02 - (v2.uz    - v0.uz)    * h01) * invDenom;
        tr.dvzdx = ((v1.vzTex - v0.vzTex) * h02 - (v2.vzTex - v0.vzTex) * h01) * invDenom;
    } else {
        tr.duz02 = tr.dvz02 = tr.duzdx = tr.dvzdx = 0.0f;
    }

    float s12f = tr.dizdx * 4096.0f;
    if (s12f > 10000000.0f) s12f = 10000000.0f;
    if (s12f < -10000000.0f) s12f = -10000000.0f;
    tr.step12   = (int32_t)lrintf(s12f);
    tr.yStart   = (int16_t)yStart;
    tr.yEnd     = (int16_t)yEnd;
    tr.col      = col;
    tr.texId    = texId;
    tr.shadeLvl = shadeLvl;

    float maxIz = v0.iz;
    if (v1.iz > maxIz) maxIz = v1.iz;
    if (v2.iz > maxIz) maxIz = v2.iz;
    if (maxIz < 0.0f) maxIz = 0.0f;
    if (maxIz > 65535.0f) maxIz = 65535.0f;
    tr.maxIz = (uint16_t)maxIz;
}

IRAM_ATTR static inline void projectPrimitive(int qi, float camX, float camY, float camZ,
                                    float halfWR, float halfHR, float fovRX, float fovRY,
                                    float tanX, float tanY, int rw, int rh, float timeSec,
                                    Tri2D* outBuf, int& outCnt, int outCap) {
    const Quad3D& q = s_quads[qi];
    const float cdx = q.cx - camX;
    const float cdy = q.cy - camY;
    const float cdz = q.cz - camZ;

    if (q.maxDist2 > 0.0f && s_distScale2 > 0.0f) {
        if (cdx * cdx + cdy * cdy + cdz * cdz > q.maxDist2 * s_distScale2) return;
    }
    if (!(q.flags & 1) && (cdx * q.nx + cdy * q.ny + cdz * q.nz) >= 0.0f) return;

    const float cvz = cdx * s_fx + cdy * s_fy + cdz * s_fz;
    if (cvz + q.rad < Z_NEAR) return;
    const float cvx = cdx * s_rx + cdy * s_ry + cdz * s_rz;
    const float cvy = cdx * s_ux + cdy * s_uy + cdz * s_uz;
    const float maxDepth = (cvz > 0.0f) ? cvz : 0.0f;
    if (fabsf(cvx) - q.rad * 1.15f > maxDepth * tanX + q.rad * 0.25f && fabsf(cvx) > q.rad * 1.35f) return;
    if (fabsf(cvy) - q.rad * 1.15f > maxDepth * tanY + q.rad * 0.25f && fabsf(cvy) > q.rad * 1.35f) return;

    const int nv = (q.flags & 4) ? 3 : 4;
    uint8_t useTex = q.texId;
    if (useTex >= 128) {
        const int si = (int)useTex - 128;
        if (si < 0 || si >= s_sprTexCnt || !s_sprTex[si] || !s_sprTex[si]->rgb ||
            s_sprTex[si]->w <= 0 || s_sprTex[si]->h <= 0) {
            useTex = 0;
        }
    } else if (useTex > 0) {
        if (!(s_texMask & (1u << (useTex - 1))) || (cvz - q.rad) > 135.0f) useTex = 0;
    }
    const float su = (useTex > 0 && useTex < 128) ? (s_texScrollU[useTex - 1] * timeSec) : 0.0f;
    const float svOff = (useTex > 0 && useTex < 128) ? (s_texScrollV[useTex - 1] * timeSec) : 0.0f;

    CamVert cv[4];
    bool anyInFront = false;
    bool allInFront = true;
    for (int i = 0; i < nv; i++) {
        const float dx = q.x[i] - camX;
        const float dy = q.y[i] - camY;
        const float dz = q.z[i] - camZ;
        cv[i].vx = dx * s_rx + dy * s_ry + dz * s_rz;
        cv[i].vy = dx * s_ux + dy * s_uy + dz * s_uz;
        cv[i].vz = dx * s_fx + dy * s_fy + dz * s_fz;
        cv[i].u  = q.u[i] + su;
        cv[i].v  = q.v[i] + svOff;
        if (cv[i].vz >= Z_NEAR) anyInFront = true;
        else allInFront = false;
    }
    if (!anyInFront) return;

    CamVert clipped[6];
    int cCnt = 0;
    if (allInFront) {
        for (int i = 0; i < nv; i++) clipped[i] = cv[i];
        cCnt = nv;
    } else {
        for (int i = 0; i < nv; i++) {
            const CamVert& a = cv[i];
            const CamVert& b = cv[(i + 1) % nv];
            const bool inA = (a.vz >= Z_NEAR);
            const bool inB = (b.vz >= Z_NEAR);
            if (inA) {
                clipped[cCnt++] = a;
                if (!inB) {
                    const float t = (Z_NEAR - a.vz) / (b.vz - a.vz);
                    clipped[cCnt++] = {
                        a.vx + (b.vx - a.vx) * t,
                        a.vy + (b.vy - a.vy) * t,
                        Z_NEAR,
                        a.u + (b.u - a.u) * t,
                        a.v + (b.v - a.v) * t
                    };
                }
            } else if (inB) {
                const float t = (Z_NEAR - a.vz) / (b.vz - a.vz);
                clipped[cCnt++] = {
                    a.vx + (b.vx - a.vx) * t,
                    a.vy + (b.vy - a.vy) * t,
                    Z_NEAR,
                    a.u + (b.u - a.u) * t,
                    a.v + (b.v - a.v) * t
                };
            }
        }
    }
    if (cCnt < 3) return;

    ScrVert sv[6];
    float minX = 1e9f, maxX = -1e9f, minY = 1e9f, maxY = -1e9f;
    for (int i = 0; i < cCnt; i++) {
        const float invZ = 1.0f / clipped[i].vz;
        const float iz   = Z_SCALE * invZ;
        sv[i].x     = halfWR + clipped[i].vx * (fovRX * invZ);
        sv[i].y     = halfHR - clipped[i].vy * (fovRY * invZ);
        sv[i].iz    = iz;
        sv[i].uz    = clipped[i].u * iz;
        sv[i].vzTex = clipped[i].v * iz;
        if (sv[i].x < minX) minX = sv[i].x;
        if (sv[i].x > maxX) maxX = sv[i].x;
        if (sv[i].y < minY) minY = sv[i].y;
        if (sv[i].y > maxY) maxY = sv[i].y;
    }
    if (maxX <= 0.0f || minX >= (float)rw || maxY <= 0.0f || minY >= (float)rh) return;

    if (!(q.flags & 1)) {
        float area2 = 0.0f;
        for (int i = 1; i + 1 < cCnt; i++) {
            area2 += (sv[i].x - sv[0].x) * (sv[i + 1].y - sv[0].y)
                   - (sv[i].y - sv[0].y) * (sv[i + 1].x - sv[0].x);
        }
        if (area2 <= 0.05f) return;
    }

    uint16_t useCol = q.col;
    uint8_t shadeLvl = 7;
    if (!(q.flags & 2) && cvz > s_fogStart) {
        int mul = 256 - (int)((cvz - s_fogStart) * s_fogSlope);
        if (mul < s_fogMin) mul = s_fogMin;
        if (useTex > 0) {
            if      (mul >= 244) shadeLvl = 7;
            else if (mul >= 216) shadeLvl = 6;
            else if (mul >= 184) shadeLvl = 5;
            else if (mul >= 152) shadeLvl = 4;
            else                 shadeLvl = 3;
        } else {
            useCol = shadeRgb565(q.col, mul);
        }
    }

    for (int i = 1; i + 1 < cCnt; i++) {
        addTri2D(sv[0], sv[i], sv[i + 1], useCol, useTex, shadeLvl, rw, rh, outBuf, outCnt, outCap);
    }
}

static void processVisQuadsWorker(int workerId) {
    Tri2D* local = s_workerLocal[workerId];
    int localCnt = 0;
    auto flushLocal = [&]() {
        if (localCnt <= 0) return;
        const int base = s_triCntAtomic.fetch_add(localCnt, std::memory_order_acq_rel);
        if (base < MAX_TRIS) {
            int copyCnt = localCnt;
            if (base + copyCnt > MAX_TRIS) copyCnt = MAX_TRIS - base;
            if (copyCnt > 0) memcpy(s_tris + base, local, (size_t)copyCnt * sizeof(Tri2D));
        }
        localCnt = 0;
    };
    while (true) {
        const int q0 = s_nextQuad.fetch_add(16, std::memory_order_acq_rel);
        if (q0 >= s_visQuadCnt) break;
        const int q1 = (q0 + 16 < s_visQuadCnt) ? (q0 + 16) : s_visQuadCnt;
        for (int idx = q0; idx < q1; idx++) {
            if (localCnt >= 8) flushLocal();
            projectPrimitive(s_visQuads[idx], s_jobCamX, s_jobCamY, s_jobCamZ,
                             s_jobHalfWR, s_jobHalfHR, s_jobFovRX, s_jobFovRY,
                             s_jobTanX, s_jobTanY, s_rw, s_rh, s_jobTimeSec,
                             local, localCnt, 12);
            if (s_triCntAtomic.load(std::memory_order_relaxed) >= MAX_TRIS) break;
        }
        if (s_triCntAtomic.load(std::memory_order_relaxed) >= MAX_TRIS) break;
    }
    flushLocal();
}

void addProp(const DecodedPng* png, float wx, float wy, float wz,
             float worldH, float maxDist, bool flipX) {
    ensureQuads();
    if (!s_props || s_propCnt >= MAX_PROPS || !png || !png->rgb || !png->alpha) return;
    StaticProp& p = s_props[s_propCnt++];
    p.png      = png;
    p.wx       = wx;
    p.wy       = wy;
    p.wz       = wz;
    p.worldH   = worldH;
    p.maxDist2 = (maxDist > 0.0f) ? (maxDist * maxDist) : 0.0f;
    p.flipX    = flipX;
}

template<typename Fn>
static inline void runDualPhase(int phase, Fn&& mainFn, bool trackWait) {
    s_jobPhase = phase;
#ifdef ESP_PLATFORM
    if (s_workerTask && s_doneSem) {
        xSemaphoreTake(s_doneSem, 0);
        xTaskNotifyGive(s_workerTask);
        mainFn();
        const uint32_t tW0 = trackWait ? micros() : 0;
        xSemaphoreTake(s_doneSem, pdMS_TO_TICKS(120));
        if (trackWait) s_perfWaitC0Us += (micros() - tW0);
    } else {
        mainFn();
    }
#else
    if (s_workerCount > 0) {
        {
            std::lock_guard<std::mutex> lk(s_workMtx);
            s_workersDone = 0;
            s_workGen++;
        }
        s_workCv.notify_all();
        mainFn();
        const uint32_t tW0 = trackWait ? micros() : 0;
        std::unique_lock<std::mutex> lk(s_workMtx);
        s_doneCv.wait(lk, []() { return s_workersDone >= s_workerCount; });
        if (trackWait) s_perfWaitC0Us += (micros() - tW0);
    } else {
        mainFn();
    }
#endif
    s_jobPhase = 0;
}

static void renderStaticProps(uint16_t* outFb, int outW, int outH);

static void collectVisProps(int outW) {
    s_visPropCnt = 0;
    if (outW <= 0 || s_propCnt <= 0 || !s_props) return;
    const float tanX = ((float)outW * 0.5f) / s_fov;
    for (int pi = 0; pi < s_propCnt; pi++) {
        const StaticProp& pr = s_props[pi];
        if (!pr.png) continue;
        const float dx = pr.wx - s_camX;
        const float dy = pr.wy - s_camY;
        const float dz = pr.wz - s_camZ;
        const float d2 = dx * dx + dy * dy + dz * dz;
        if (pr.maxDist2 > 0.0f && s_distScale2 > 0.0f && d2 > pr.maxDist2 * s_distScale2) continue;
        const float vz = dx * s_fx + dy * s_fy + dz * s_fz;
        if (vz < Z_NEAR) continue;
        const float vx = dx * s_rx + dy * s_ry + dz * s_rz;
        if (fabsf(vx) > vz * tanX + pr.worldH * 1.4f) continue;

        int ins = s_visPropCnt;
        if (ins < MAX_VIS_PROPS) {
            s_visPropCnt++;
        } else if (d2 >= s_visPropD2[MAX_VIS_PROPS - 1]) {
            continue;
        } else {
            ins = MAX_VIS_PROPS - 1;
        }
        while (ins > 0 && s_visPropD2[ins - 1] < d2) {
            s_visPropIdx[ins] = s_visPropIdx[ins - 1];
            s_visPropD2[ins]  = s_visPropD2[ins - 1];
            ins--;
        }
        s_visPropIdx[ins] = (uint16_t)pi;
        s_visPropD2[ins]  = d2;
    }
}

static bool prepareSprite3D(int outW, int outH, const DecodedPng& png,
                            float wx, float wy, float wz, float worldH,
                            float shearPx, bool flipX,
                            PreparedSprite3D& outSp,
                            float& outSx, float& outSy, float& outScale,
                            float rotDeg = 0.0f) {
    (void)outW;
    if (!png.rgb || !png.alpha || png.w <= 0 || png.h <= 0) return false;
    float cxF = 0, byF = 0, vz = 0, scF = 0;
    if (!project(wx, wy, wz, cxF, byF, vz, scF)) return false;

    const float scale = (worldH * scF) / (float)png.h;
    if (scale < 0.04f || scale > 4.5f) return false;

    const int sw = (int)lrintf((float)png.w * scale);
    const int sh = (int)lrintf((float)png.h * scale);
    if (sw <= 1 || sh <= 1) return false;

    const int cx = (int)lrintf(cxF);
    const int bottomY = (int)lrintf(byF);
    const int by0 = bottomY - sh;
    int y0 = (by0 < 0) ? 0 : by0;
    int y1 = (bottomY > outH) ? outH : bottomY;

    outSx = cxF;
    outSy = byF;
    outScale = scale;

    if (fabsf(rotDeg) > 0.5f) {
        const float pivY = (float)(by0 + (sh >> 1));
        const float radR = sqrtf((float)((sw >> 1) * (sw >> 1) + (sh >> 1) * (sh >> 1))) + 2.0f;
        y0 = (int)floorf(pivY - radR);
        y1 = (int)ceilf(pivY + radR);
        if (y0 < 0) y0 = 0;
        if (y1 > outH) y1 = outH;
    } else {
        const bool hasCrop = (png.rowX0 != nullptr && png.rowX1 != nullptr);
        if (hasCrop) {
            if (png.cropY0 >= png.cropY1) {
                outSp.y0 = 0; outSp.y1 = 0;
                return true;
            }
            const int cy0 = by0 + (int)floorf((float)png.cropY0 * scale);
            const int cy1 = by0 + (int)ceilf((float)png.cropY1 * scale);
            if (cy0 > y0) y0 = cy0;
            if (cy1 < y1) y1 = cy1;
        }
    }
    if (y0 >= y1) return false;

    float vzBias = vz - 0.25f;
    if (vzBias < Z_NEAR) vzBias = Z_NEAR;
    int32_t izSpr = (int32_t)lrintf(Z_SCALE / vzBias);
    if (izSpr < 1) izSpr = 1;
    if (izSpr > 65535) izSpr = 65535;

    int step = (int)(65536.0f / scale);
    if (step < 1) step = 1;

    outSp.png     = &png;
    outSp.cx      = (int16_t)cx;
    outSp.by0     = (int16_t)by0;
    outSp.sw      = (int16_t)sw;
    outSp.sh      = (int16_t)sh;
    outSp.y0      = (int16_t)y0;
    outSp.y1      = (int16_t)y1;
    outSp.sprZ    = (uint16_t)izSpr;
    outSp.step    = step;
    outSp.shearPx = shearPx;
    outSp.scale   = scale;
    outSp.invSh   = 1.0f / (float)sh;
    outSp.rotDeg  = rotDeg;
    outSp.flipX   = flipX;
    return true;
}

static void runPhase1Setup(int rw, int rh, int bandH, int outW, int outH,
                           float camX, float camY, float camZ,
                           float yaw, float pitch, float outFov) {
    // Orthonormalbasis der Kamera
    const float sy = sinf(yaw),   cy = cosf(yaw);
    const float sp = sinf(pitch), cp = cosf(pitch);
    s_camX = camX; s_camY = camY; s_camZ = camZ;
    s_fx = sy * cp;  s_fy = sp; s_fz = cy * cp;
    s_rx = cy;       s_ry = 0;  s_rz = -sy;
    s_ux = -sy * sp; s_uy = cp; s_uz = -cy * sp;
    s_halfW = (float)outW * 0.5f;
    s_halfH = (float)outH * 0.5f;
    s_fov   = outFov;

    s_triCnt = 0;
    const float halfWR  = (float)rw * 0.5f;
    const float halfHR  = (float)rh * 0.5f;
    const float fovRX   = outFov * ((float)rw / (float)outW);
    const float fovRY   = outFov * ((float)rh / (float)outH);
    const float tanX    = halfWR / fovRX;
    const float tanY    = halfHR / fovRY;
    const float timeSec = (float)millis() * 0.001f;

    if (s_skyPano && s_skyPano->rgb && s_skyPano->w > 0 && s_skyPano->h > 0) {
        const float horizF = halfHR + tanf(pitch) * fovRY + s_skyHorizonBias * (float)rh;
        int panoH = (int)lrintf((float)rh * 0.44f);
        if (panoH < 24) panoH = 24;
        const int botY = (int)lrintf(horizF) + panoH / 6;
        s_skyPanoH    = panoH;
        s_skyPanoBotY = botY;
        s_skyPanoTopY = botY - panoH;
        const float halfFovX = atanf(tanX);
        const float pwF = (float)s_skyPano->w;
        const float uStartTex = ((yaw - halfFovX) / 6.2831853f) * pwF;
        const float uSpanTex  = ((2.0f * halfFovX) / 6.2831853f) * pwF;
        float uWrap = fmodf(uStartTex, pwF);
        if (uWrap < 0.0f) uWrap += pwF;
        s_skyUStart16 = (int32_t)(uWrap * 65536.0f);
        s_skyUDu16    = (int32_t)((uSpanTex / (float)rw) * 65536.0f);
        s_skyUsePano  = true;
    } else {
        s_skyUsePano  = false;
    }

    ensureWorker();
    s_visQuadCnt = 0;
    if (s_visQuads) {
        if (s_gridReady && s_quadCnt > 0 && s_gridRefs) {
            uint32_t seen[(MAX_QUADS + 31) >> 5] = {};
            for (int g = 0; g < s_globalCnt; g++) {
                const int qi = s_globalIdx[g];
                seen[qi >> 5] |= (1u << (qi & 31));
                if (s_visQuadCnt < MAX_QUADS) s_visQuads[s_visQuadCnt++] = (uint16_t)qi;
            }
            for (int ci = 0; ci < GRID_CELLS; ci++) {
                const int i0 = s_cellOff[ci];
                const int i1 = s_cellOff[ci + 1];
                if (i0 >= i1) continue;
                const float cyMid = 0.5f * (s_cellMinY[ci] + s_cellMaxY[ci]);
                const float cdx = s_cellCx[ci] - camX;
                const float cdy = cyMid - camY;
                const float cdz = s_cellCz[ci] - camZ;
                const float rad = s_cellRad[ci];
                const float cvz = cdx * s_fx + cdy * s_fy + cdz * s_fz;
                if (cvz + rad < Z_NEAR) continue;
                const float cvx = cdx * s_rx + cdy * s_ry + cdz * s_rz;
                const float cvy = cdx * s_ux + cdy * s_uy + cdz * s_uz;
                const float maxD = (cvz > 0.0f) ? cvz : 0.0f;
                if (fabsf(cvx) - rad * 1.15f > maxD * tanX + rad * 0.25f && fabsf(cvx) > rad * 1.35f) continue;
                if (fabsf(cvy) - rad * 1.15f > maxD * tanY + rad * 0.25f && fabsf(cvy) > rad * 1.35f) continue;

                for (int ri = i0; ri < i1 && ri < s_gridRefCnt; ri++) {
                    const int qi = s_gridRefs[ri];
                    const uint32_t bit = 1u << (qi & 31);
                    if (seen[qi >> 5] & bit) continue;
                    seen[qi >> 5] |= bit;
                    if (s_visQuadCnt < MAX_QUADS) s_visQuads[s_visQuadCnt++] = (uint16_t)qi;
                }
            }
        } else {
            for (int qi = 0; qi < s_quadCnt && s_visQuadCnt < MAX_QUADS; qi++) {
                s_visQuads[s_visQuadCnt++] = (uint16_t)qi;
            }
        }

        // Laeuft im Pipeline-Betrieb noch die Rasterung des Vorbilds auf Kern 0, ist der
        // Worker belegt: dann projiziert Kern 1 allein (der Worker hilft dort nicht mit).
        if (s_visQuadCnt >= R3D_P1_MIN_PARALLEL_QUADS && !s_pipeInFlight) {
            s_jobCamX = camX; s_jobCamY = camY; s_jobCamZ = camZ;
            s_jobHalfWR = halfWR; s_jobHalfHR = halfHR;
            s_jobFovRX = fovRX; s_jobFovRY = fovRY;
            s_jobTanX = tanX; s_jobTanY = tanY; s_jobTimeSec = timeSec;
            s_nextQuad.store(0, std::memory_order_release);
            s_triCntAtomic.store(0, std::memory_order_release);
            runDualPhase(2, []() { processVisQuadsWorker(0); }, true);
            s_triCnt = s_triCntAtomic.load(std::memory_order_acquire);
            if (s_triCnt > MAX_TRIS) s_triCnt = MAX_TRIS;
        } else {
            for (int idx = 0; idx < s_visQuadCnt; idx++) {
                projectPrimitive(s_visQuads[idx], camX, camY, camZ,
                                 halfWR, halfHR, fovRX, fovRY, tanX, tanY,
                                 rw, rh, timeSec, s_tris, s_triCnt, MAX_TRIS);
            }
        }
    }

    s_drawnTris = s_triCnt;
    const int nBands = (rh + bandH - 1) / bandH;
    for (int b = 0; b < nBands && b < MAX_BANDS; b++) s_bandHead[b] = -1;
    s_binCnt = 0;

    // 32-Bucket Front-to-Back Counting Sort + Band-Binning
    if (s_triCnt > 0 && s_sortOrder && s_binTri && s_binNext) {
        int bCnt[32] = {};
        for (int ti = 0; ti < s_triCnt; ti++) {
            int bk = (s_tris[ti].maxIz >> 11) & 31;
            bCnt[bk]++;
        }
        int bOff[32];
        int acc = 0;
        for (int bk = 31; bk >= 0; bk--) {
            bOff[bk] = acc;
            acc += bCnt[bk];
        }
        for (int ti = 0; ti < s_triCnt; ti++) {
            int bk = (s_tris[ti].maxIz >> 11) & 31;
            s_sortOrder[bOff[bk]++] = (uint16_t)ti;
        }
        for (int si = s_triCnt - 1; si >= 0; si--) {
            const int ti = s_sortOrder[si];
            const Tri2D& tr = s_tris[ti];
            int b0 = tr.yStart / bandH;
            int b1 = tr.yEnd   / bandH;
            if (b0 < 0) b0 = 0;
            if (b1 >= nBands) b1 = nBands - 1;
            if (b1 >= MAX_BANDS) b1 = MAX_BANDS - 1;
            for (int b = b0; b <= b1; b++) {
                if (s_binCnt >= MAX_BIN_NODES) break;
                const int node = s_binCnt++;
                s_binTri[node]  = (int16_t)ti;
                s_binNext[node] = s_bandHead[b];
                s_bandHead[b]   = (int32_t)node;
            }
        }
    }
    s_jobBands = (nBands <= MAX_BANDS) ? nBands : MAX_BANDS;
}

static void renderInternal(uint16_t* fb, int w, int h, int outW, int outH,
                           float camX, float camY, float camZ,
                           float yaw, float pitch, float outFov, uint16_t bgCol,
                           bool allowExpand, bool runProps) {
    if (!fb || w <= 0 || h <= 0) return;
    s_unifiedActive = false;
    s_unifiedLastFrame = false;
    s_lastDmaOk = 0;
    const uint32_t tStartUs = micros();
    s_perfSpriteUs    = 0;
    s_perfSpriteCalls = 0;
    s_perfC1RasterUs  = 0;
    s_perfC1CopyUs    = 0;
    s_perfWaitC0Us    = 0;
    s_perfOvUs        = 0;
    ensureQuads();
    if (s_quadCnt > 0 && !s_gridReady) finalize();

    int rw = w, rh = h;
    int expandMode = 0;
    if (allowExpand) {
        if (s_resMode == 6 && w >= 1024 && (w & 1) == 0 && (h & 1) == 0) {
            rw = w >> 1; rh = h >> 1; expandMode = 1;
        } else if (s_resMode == 7 && w >= 1024 && (w & 1) == 0) {
            rw = w >> 1; rh = h; expandMode = 2;
        }
    }
    s_jobExpandMode = expandMode;

    int bandH = (rw <= 320) ? 16 : ((rw <= 640) ? 12 : 8);
    const bool directSram = (expandMode == 0) && esp_ptr_internal(fb);
    s_lastFbInternal = directSram;
    ensureBuffers(rw, rh, bandH, !directSram, (expandMode != 0) ? w : 0);
    if (!s_bandZ[0] || !s_bandZ[1] || !s_zbufHalf) return;
    if (!directSram && (!s_bandC[0] || !s_bandC[1])) return;
    bandH = s_bandH;

    s_outZShiftX = (expandMode != 0 || outW > w) ? (s_zShiftX + 1) : s_zShiftX;
    s_outZShiftY = (expandMode == 1 || outH > h) ? (s_zShiftY + 1) : s_zShiftY;

    runPhase1Setup(rw, rh, bandH, outW, outH, camX, camY, camZ, yaw, pitch, outFov);

    // Phase 2: Dual-Core Band-Rasterizer (Core 0 Worker + Core 1 Main parallel)
    const uint32_t tPhase1End = micros();
    s_perfPhase1Us  = tPhase1End - tStartUs;
    s_jobFb         = fb;
    s_jobW          = w;
    s_jobH          = h;
    s_jobDirectSram = directSram;
    s_jobBgCol      = bgCol;
    s_nextBand.store(0, std::memory_order_release);

    runDualPhase(0, []() {
        while (true) {
            const int b = s_nextBand.fetch_add(1, std::memory_order_acq_rel);
            if (b >= s_jobBands) break;
            processBand(b, 0);
        }
    }, true);

    s_lastRenderUs = micros() - tStartUs;
    if (runProps) {
        renderStaticProps(fb, outW, outH);
    }
}

static void renderStaticProps(uint16_t* outFb, int outW, int outH) {
    s_visPropCnt = 0;
    if (!outFb || outW <= 0 || outH <= 0 || s_propCnt <= 0 || !s_props) return;
    const uint32_t tSp0 = micros();
    collectVisProps(outW);
    if (s_visPropCnt > 0) {
        s_jobFb = outFb;
        s_jobW  = outW;
        s_jobH  = outH;
        runDualPhase(1, []() { drawStaticProps(0, MAX_WORKERS); }, false);
        const uint32_t dt = micros() - tSp0;
        s_perfSpriteUs    += dt;
        s_perfSpriteCalls += (uint32_t)s_visPropCnt;
        s_lastRenderUs    += dt;
    }
}

void render(uint16_t* fb, int w, int h,
            float camX, float camY, float camZ,
            float yaw, float pitch, float fov, uint16_t bgCol) {
    waitPipelineIdle();
    renderInternal(fb, w, h, w, h, camX, camY, camZ, yaw, pitch, fov, bgCol, true, true);
}

bool beginUnifiedFrame(uint16_t* fb, int w, int h,
                       float camX, float camY, float camZ,
                       float yaw, float pitch, float fov, uint16_t bgCol) {
    if (!fb || w <= 0 || h <= 0) return false;
#ifdef ESP_PLATFORM
    if (esp_ptr_internal(fb)) return false; // 320p Direkt-SRAM nutzt weiter render()
#endif
    const uint32_t tStartUs = micros();
    s_uniPhase1StartUs = tStartUs;
    s_perfSpriteUs     = 0;
    s_perfSpriteCalls  = 0;
    s_perfC1RasterUs   = 0;
    s_perfC1CopyUs     = 0;
    s_perfWaitC0Us     = 0;
    s_perfOvUs         = 0;
    ensureQuads();
    if (s_quadCnt > 0 && !s_gridReady) finalize();

    int rw = w, rh = h, expandMode = 0;
    if (s_resMode == 6 && w >= 1024 && (w & 1) == 0 && (h & 1) == 0) {
        rw = w >> 1; rh = h >> 1; expandMode = 1;
    } else if (s_resMode == 7 && w >= 1024 && (w & 1) == 0) {
        rw = w >> 1; rh = h; expandMode = 2;
    }
    if (!ensureUnifiedBuffers(rw, rh, w, h, expandMode)) {
        return false;
    }

    s_jobExpandMode  = expandMode;
    s_lastFbInternal = false;
    s_jobFb          = fb;
    s_jobW           = w;
    s_jobH           = h;
    s_jobDirectSram  = false;
    s_jobBgCol       = bgCol;

    runPhase1Setup(rw, rh, s_bandH, w, h, camX, camY, camZ, yaw, pitch, fov);

    collectVisProps(w);
    s_prepPropCnt = 0;
    for (int vi = 0; vi < s_visPropCnt; vi++) {
        const StaticProp& pr = s_props[s_visPropIdx[vi]];
        if (!pr.png) continue;
        float dsx, dsy, dsc;
        PreparedSprite3D sp;
        if (prepareSprite3D(w, h, *pr.png, pr.wx, pr.wy, pr.wz, pr.worldH, 0.0f, pr.flipX, sp, dsx, dsy, dsc) &&
            sp.y1 > sp.y0 && s_prepPropCnt < MAX_VIS_PROPS) {
            s_prepProps[s_prepPropCnt++] = sp;
        }
    }
    s_perfSpriteCalls += (uint32_t)s_prepPropCnt;

    s_ovCnt        = 0;
    s_ovSpr3DCnt   = 0;
    s_ovTextUsed   = 0;
    s_unifiedActive    = true;
    s_unifiedLastFrame = true;
    s_perfPhase1Us = micros() - tStartUs;
    return true;
}

bool isUnifiedActive() {
    return s_unifiedActive;
}

void cancelUnifiedFrame() {
    s_unifiedActive = false;
    s_ovCnt = s_ovSpr3DCnt = s_ovTextUsed = s_prepPropCnt = 0;
}

bool queueSpritePng(const DecodedPng& png,
                    float wx, float wy, float wz, float worldH,
                    float shearPx, bool flipX,
                    float& outSx, float& outSy, float& outScale,
                    float rotDeg) {
    if (!s_unifiedActive) {
        return drawSpritePng(s_jobFb, s_jobW, s_jobH, png, wx, wy, wz, worldH, shearPx, flipX, outSx, outSy, outScale, rotDeg);
    }
    const uint32_t t0 = micros();
    PreparedSprite3D sp;
    if (!prepareSprite3D(s_jobW, s_jobH, png, wx, wy, wz, worldH, shearPx, flipX, sp, outSx, outSy, outScale, rotDeg)) {
        return false;
    }
    if (sp.y1 > sp.y0 && s_ovCnt < MAX_OV_CMDS && s_ovSpr3D && s_ovSpr3DCnt < MAX_OV_SPR3D) {
        const int idx = s_ovSpr3DCnt++;
        s_ovSpr3D[idx] = sp;
        OverlayCmd& c = s_ovCmds[s_ovCnt++];
        c.kind  = OvKind::Sprite3D;
        c.y0    = sp.y0;
        c.y1    = sp.y1;
        c.extra = (uint32_t)idx;
        s_perfSpriteCalls++;
    }
    s_perfSpriteUs += (micros() - t0);
    return true;
}

void pushOverlayRect(int x, int y, int w, int h, uint16_t col) {
    if (!s_unifiedActive || !s_ovCmds || s_ovCnt >= MAX_OV_CMDS || w <= 0 || h <= 0) return;
    const int y0 = (y < 0) ? 0 : y;
    const int y1 = (y + h > s_jobH) ? s_jobH : (y + h);
    if (y0 >= y1 || x + w <= 0 || x >= s_jobW) return;
    OverlayCmd& c = s_ovCmds[s_ovCnt++];
    c.kind = OvKind::RectFill;
    c.y0 = (int16_t)y0; c.y1 = (int16_t)y1;
    c.x = (int16_t)x; c.y = (int16_t)y; c.w = (int16_t)w; c.h = (int16_t)h;
    c.col = col;
}

void pushOverlayRectAlpha(int x, int y, int w, int h, uint16_t col, uint8_t alpha) {
    if (!s_unifiedActive || !s_ovCmds || s_ovCnt >= MAX_OV_CMDS || w <= 0 || h <= 0 || alpha <= 8) return;
    if (alpha >= 248) { pushOverlayRect(x, y, w, h, col); return; }
    const int y0 = (y < 0) ? 0 : y;
    const int y1 = (y + h > s_jobH) ? s_jobH : (y + h);
    if (y0 >= y1 || x + w <= 0 || x >= s_jobW) return;
    OverlayCmd& c = s_ovCmds[s_ovCnt++];
    c.kind = OvKind::RectAlpha;
    c.alpha = alpha;
    c.y0 = (int16_t)y0; c.y1 = (int16_t)y1;
    c.x = (int16_t)x; c.y = (int16_t)y; c.w = (int16_t)w; c.h = (int16_t)h;
    c.col = col;
}

void pushOverlayCircle(int cx, int cy, int r, uint16_t col) {
    if (!s_unifiedActive || !s_ovCmds || s_ovCnt >= MAX_OV_CMDS || r <= 0) return;
    const int y0 = (cy - r < 0) ? 0 : (cy - r);
    const int y1 = (cy + r + 1 > s_jobH) ? s_jobH : (cy + r + 1);
    if (y0 >= y1 || cx + r < 0 || cx - r >= s_jobW) return;
    OverlayCmd& c = s_ovCmds[s_ovCnt++];
    c.kind = OvKind::Circle;
    c.y0 = (int16_t)y0; c.y1 = (int16_t)y1;
    c.x = (int16_t)cx; c.y = (int16_t)cy; c.w = (int16_t)r;
    c.col = col;
}

void pushOverlayLine(int x0, int y0, int x1, int y1, uint16_t col) {
    if (!s_unifiedActive || !s_ovCmds || s_ovCnt >= MAX_OV_CMDS) return;
    int minY = (y0 < y1) ? y0 : y1;
    int maxY = ((y0 > y1) ? y0 : y1) + 1;
    if (minY < 0) minY = 0;
    if (maxY > s_jobH) maxY = s_jobH;
    if (minY >= maxY) return;
    OverlayCmd& c = s_ovCmds[s_ovCnt++];
    c.kind = OvKind::Line;
    c.y0 = (int16_t)minY; c.y1 = (int16_t)maxY;
    c.x = (int16_t)x0; c.y = (int16_t)y0; c.w = (int16_t)x1; c.h = (int16_t)y1;
    c.col = col;
}

void pushOverlayText(int x, int y, const char* str, uint16_t col, int scale, bool micro) {
    if (!s_unifiedActive || !s_ovCmds || !s_ovText || s_ovCnt >= MAX_OV_CMDS || !str || !*str) return;
    const int th = micro ? 5 : (7 * scale);
    const int y0 = (y < 0) ? 0 : y;
    const int y1 = (y + th > s_jobH) ? s_jobH : (y + th);
    if (y0 >= y1 || x >= s_jobW) return;
    const int len = (int)strlen(str);
    if (s_ovTextUsed + len + 1 > OV_TEXT_CAP) return;
    const uint32_t off = (uint32_t)s_ovTextUsed;
    memcpy(s_ovText + off, str, (size_t)len + 1u);
    s_ovTextUsed += (len + 1);
    OverlayCmd& c = s_ovCmds[s_ovCnt++];
    c.kind = OvKind::Text;
    c.flag0 = micro;
    c.y0 = (int16_t)y0; c.y1 = (int16_t)y1;
    c.x = (int16_t)x; c.y = (int16_t)y; c.w = (int16_t)scale;
    c.col = col;
    c.extra = off;
}

void pushOverlaySpritePng(const DecodedPng* png, int x, int y, int sw, int sh,
                          int y0, int y1, int step, float shearPx, bool flipX, bool centered3d) {
    if (!s_unifiedActive || !s_ovCmds || s_ovCnt >= MAX_OV_CMDS || !png || !png->rgb || y0 >= y1) return;
    OverlayCmd& c = s_ovCmds[s_ovCnt++];
    c.kind = OvKind::SpritePng;
    c.flag0 = flipX; c.flag1 = centered3d;
    c.y0 = (int16_t)y0; c.y1 = (int16_t)y1;
    c.x = (int16_t)x; c.y = (int16_t)y; c.w = (int16_t)sw; c.h = (int16_t)sh;
    c.srcW = (uint16_t)png->w; c.srcH = (uint16_t)png->h;
    c.step = step; c.shearPx = shearPx;
    c.ptr0 = png; c.ptr1 = nullptr;
}

void pushOverlaySprite8(const uint8_t* pixels, const uint16_t* palette, int srcW, int srcH,
                        int x, int y, int sw, int sh, int y0, int y1, int step,
                        float shearPx, bool flipX, bool centered3d) {
    if (!s_unifiedActive || !s_ovCmds || s_ovCnt >= MAX_OV_CMDS || !pixels || !palette || y0 >= y1) return;
    OverlayCmd& c = s_ovCmds[s_ovCnt++];
    c.kind = OvKind::Sprite8;
    c.flag0 = flipX; c.flag1 = centered3d;
    c.y0 = (int16_t)y0; c.y1 = (int16_t)y1;
    c.x = (int16_t)x; c.y = (int16_t)y; c.w = (int16_t)sw; c.h = (int16_t)sh;
    c.srcW = (uint16_t)srcW; c.srcH = (uint16_t)srcH;
    c.step = step; c.shearPx = shearPx;
    c.ptr0 = pixels; c.ptr1 = palette;
}

void pushOverlayRgb565A(const uint8_t* data, int srcW, int srcH,
                        int x, int y, int sw, int sh, int y0, int y1, int step,
                        float shearPx, bool flipX, bool centered3d) {
    if (!s_unifiedActive || !s_ovCmds || s_ovCnt >= MAX_OV_CMDS || !data || y0 >= y1) return;
    OverlayCmd& c = s_ovCmds[s_ovCnt++];
    c.kind = OvKind::SpriteRgb565A;
    c.flag0 = flipX; c.flag1 = centered3d;
    c.y0 = (int16_t)y0; c.y1 = (int16_t)y1;
    c.x = (int16_t)x; c.y = (int16_t)y; c.w = (int16_t)sw; c.h = (int16_t)sh;
    c.srcW = (uint16_t)srcW; c.srcH = (uint16_t)srcH;
    c.step = step; c.shearPx = shearPx;
    c.ptr0 = data; c.ptr1 = nullptr;
}

//! Verteilt die Overlay-Befehle des Aufnahme-Satzes auf die Baender.
static void buildOverlayBins() {
    s_ovBinsActive = false;
    s_ovMinY = (int16_t)s_jobH;
    s_ovMaxY = 0;
    if (s_ovCnt <= 0 || !s_ovCmds) return;
    const int outBandH = (s_jobExpandMode == 1) ? (s_bandH << 1) : s_bandH;
    const bool canBin = (s_ovBinCmd && s_ovBinNext && s_jobBands > 0 && s_jobBands <= MAX_BANDS && outBandH > 0);
    if (canBin) {
        for (int b = 0; b < s_jobBands; b++) s_ovBinHead[b] = -1;
        s_ovBinUsed = 0;
        bool okBin = true;
        for (int ci = s_ovCnt - 1; ci >= 0; ci--) {
            const OverlayCmd& c = s_ovCmds[ci];
            if (c.y0 < s_ovMinY) s_ovMinY = c.y0;
            if (c.y1 > s_ovMaxY) s_ovMaxY = c.y1;
            int b0 = c.y0 / outBandH;
            int b1 = (c.y1 - 1) / outBandH;
            if (b0 < 0) b0 = 0;
            if (b1 >= s_jobBands) b1 = s_jobBands - 1;
            for (int b = b0; b <= b1; b++) {
                if (s_ovBinUsed >= MAX_OV_BIN_NODES) { okBin = false; break; }
                const int node = s_ovBinUsed++;
                s_ovBinCmd[node]  = (int16_t)ci;
                s_ovBinNext[node] = s_ovBinHead[b];
                s_ovBinHead[b]    = (int16_t)node;
            }
            if (!okBin) break;
        }
        s_ovBinsActive = okBin;
    }
    if (!s_ovBinsActive) {
        for (int ci = 0; ci < s_ovCnt; ci++) {
            const OverlayCmd& c = s_ovCmds[ci];
            if (c.y0 < s_ovMinY) s_ovMinY = c.y0;
            if (c.y1 > s_ovMaxY) s_ovMaxY = c.y1;
        }
    }
}

//! Haelt das aufgenommene Bild fuer die Rasterung fest (Zeiger auf den Aufnahme-Satz + Skalare).
static void snapshotExec() {
    ExecFrame& X = s_exec;
    X.tris      = s_tris;
    X.binTri    = s_binTri;
    X.binNext   = s_binNext;
    X.bandHead  = s_bandHead;
    X.ovCmds    = s_ovCmds;
    X.ovSpr3D   = s_ovSpr3D;
    X.ovText    = s_ovText;
    X.ovBinHead = s_ovBinHead;
    X.ovBinCmd  = s_ovBinCmd;
    X.ovBinNext = s_ovBinNext;
    X.prepProps = s_prepProps;
    X.prepPropCnt  = s_prepPropCnt;
    X.ovCnt        = s_ovCnt;
    X.ovBinsActive = s_ovBinsActive;
    X.ovMinY = s_ovMinY;
    X.ovMaxY = s_ovMaxY;
    X.rw = s_rw; X.rh = s_rh; X.bandH = s_bandH; X.bands = s_jobBands;
    X.outW = s_jobW; X.outH = s_jobH;
    X.fb = s_jobFb;
    X.expandMode = s_jobExpandMode;
    X.bgCol = s_jobBgCol;
    X.usePano = s_skyUsePano;
    X.pano = s_skyPano;
    X.skyTopCol = s_skyTopCol; X.skyGroundCol = s_skyGroundCol;
    X.panoTopY = s_skyPanoTopY; X.panoBotY = s_skyPanoBotY; X.panoH = s_skyPanoH;
    X.uStart16 = s_skyUStart16; X.uDu16 = s_skyUDu16;
}

//! Baender des abgeschickten Bildes, die noch niemand genommen hat, auf diesem Kern rastern.
static void rasterRemainingBands(int workerId) {
    int ping = 0;
    while (true) {
        const int b = s_nextBand.fetch_add(1, std::memory_order_acq_rel);
        if (b >= s_exec.bands) break;
        processBandUnified(b, workerId, ping);
    }
    drainWorkerDma(workerId);
}

static void resetRecordingLists() {
    s_ovCnt = s_ovSpr3DCnt = s_ovTextUsed = 0;
    s_ovBinsActive = false;
}

#ifdef ESP_PLATFORM
static inline bool frameDmaPossible() { return (s_dmaHdl[0] != nullptr) && s_outBandInternal; }
#else
static inline bool frameDmaPossible() { return false; }
#endif

//! Startet die Rasterung von s_exec auf Kern 0, ohne zu warten (Pipeline-Betrieb).
static bool kickExecAsync() {
    s_frameAllDma.store(frameDmaPossible(), std::memory_order_relaxed);
    s_nextBand.store(0, std::memory_order_release);
    s_jobPhase = 3;
#ifdef ESP_PLATFORM
    if (!s_workerTask || !s_doneSem) return false;
    xSemaphoreTake(s_doneSem, 0);
    xTaskNotifyGive(s_workerTask);
#else
    if (s_workerCount <= 0) return false;
    {
        std::lock_guard<std::mutex> lk(s_workMtx);
        s_workersDone = 0;
        s_workGen++;
    }
    s_workCv.notify_all();
#endif
    s_pipeInFlight = true;
    return true;
}

//! Stellt das laufende Bild fertig: Kern 1 rastert die restlichen Baender mit und wartet auf Kern 0.
static bool joinInFlight(bool& outAllDma) {
    outAllDma = false;
    if (!s_pipeInFlight) return false;
    if (!s_pipeSyncDone) {
        rasterRemainingBands(0);
        const uint32_t tW0 = micros();
#ifdef ESP_PLATFORM
        xSemaphoreTake(s_doneSem, pdMS_TO_TICKS(200));
#else
        {
            std::unique_lock<std::mutex> lk(s_workMtx);
            s_doneCv.wait(lk, []() { return s_workersDone >= s_workerCount; });
        }
#endif
        s_perfWaitC0Us += (micros() - tW0);
        s_jobPhase = 0;
    }
    s_pipeSyncDone = false;
    s_pipeInFlight = false;
    outAllDma = s_frameAllDma.load(std::memory_order_acquire);
    s_lastDmaOk = outAllDma ? 1 : 0;
    // Bis finishPipeline() das Bild abholt, gilt es als fertig, aber noch nicht angezeigt
    s_pipeUnclaimed = true;
    s_pipeUnclaimedDma = outAllDma;
    return true;
}

//! Wartet ein laufendes Pipeline-Bild ab, bevor gemeinsam genutzte Daten geaendert werden
//! (Szene, Texturen, Himmel, Bandpuffer, Freigabe von Sprites).
static void waitPipelineIdle() {
    bool dummy = false;
    joinInFlight(dummy);
}

bool flushUnifiedFrame(bool& outAllDma) {
    outAllDma = false;
    if (!s_unifiedActive) return false;
    s_unifiedActive = false;
    waitPipelineIdle();
    buildOverlayBins();
    snapshotExec();

    s_frameAllDma.store(frameDmaPossible(), std::memory_order_relaxed);
    s_nextBand.store(0, std::memory_order_release);
    runDualPhase(3, []() { rasterRemainingBands(0); }, true);

    outAllDma = s_frameAllDma.load(std::memory_order_acquire);
    s_lastDmaOk = outAllDma ? 1 : 0;
    s_lastRenderUs = micros() - s_uniPhase1StartUs;
    resetRecordingLists();
    return true;
}

bool kickUnifiedFrame() {
    if (!s_unifiedActive || !s_pipeEnabled || !s_set1Ready) return false;
    s_unifiedActive = false;
    waitPipelineIdle(); // Aufrufer stellt das Vorbild normalerweise schon vorher fertig
    buildOverlayBins();
    snapshotExec();
    s_lastRenderUs = micros() - s_uniPhase1StartUs;
    if (!kickExecAsync()) {
        // Kein Worker verfuegbar: sofort synchron rastern, finishPipeline liefert das Bild dann ohne Warten
        s_frameAllDma.store(frameDmaPossible(), std::memory_order_relaxed);
        s_nextBand.store(0, std::memory_order_release);
        runDualPhase(3, []() { rasterRemainingBands(0); }, true);
        s_pipeSyncDone = true;
        s_pipeInFlight = true;
    }
    // Das naechste Bild wird in den anderen Satz aufgenommen
    selectRecordingSet(1 - s_recSet);
    resetRecordingLists();
    return true;
}

bool finishPipeline(bool& outAllDma) {
    // Ein durch waitIdle() o. ae. schon fertiggestelltes Bild wird hier ebenfalls gemeldet,
    // damit der Aufrufer es noch anzeigen kann.
    joinInFlight(outAllDma);
    outAllDma = s_pipeUnclaimedDma;
    const bool ready = s_pipeUnclaimed;
    s_pipeUnclaimed = false;
    return ready;
}

bool pipelineInFlight() {
    return s_pipeInFlight;
}

void waitIdle() {
    waitPipelineIdle();
}

bool setPipelineEnabled(bool on) {
    if (on && !s_set1Ready) {
        ensureQuads();
        s_set1Ready = allocFrameSet(1);
        if (!s_set1Ready) {
            freeFrameSet(1);
            on = false;
        }
    }
    if (!on) {
        waitPipelineIdle();
        if (s_recSet != 0) selectRecordingSet(0);
    }
    s_pipeEnabled = on;
    return s_pipeEnabled;
}

bool pipelineEnabled() {
    return s_pipeEnabled;
}

void setTrackSpline(const TrackSeg3D* segs, int count, float segLen) {
    if (!segs || count <= 0 || segLen <= 0.0f) {
        clearTrackSpline();
        return;
    }
    if (!s_trackSegs) {
        s_trackSegs = (TrackSeg3D*)r3dAllocPsram((size_t)MAX_TRACK_SEGS * sizeof(TrackSeg3D));
    }
    if (!s_trackSegs) {
        clearTrackSpline();
        return;
    }
    if (count > MAX_TRACK_SEGS) count = MAX_TRACK_SEGS;
    memcpy(s_trackSegs, segs, (size_t)count * sizeof(TrackSeg3D));
    s_trackSegCnt = count;
    s_trackSegLen = segLen;
    s_trackLen    = (float)count * segLen;
}

void clearTrackSpline() {
    s_trackSegCnt = 0;
    s_trackSegLen = 1.0f;
    s_trackLen    = 1.0f;
}

bool evalTrackSpline(float zPos, float laneX,
                     float& outX, float& outY, float& outZ,
                     float& outTx, float& outTy, float& outTz,
                     float& outRx, float& outRz, int& outSegIdx1) {
    if (!s_trackSegs || s_trackSegCnt <= 0 || s_trackSegLen <= 0.0f || s_trackLen <= 0.0f) return false;
    float zMod = fmodf(zPos, s_trackLen);
    if (zMod < 0.0f) zMod += s_trackLen;
    const float fIdx = zMod / s_trackSegLen;
    const int iBase = (int)floorf(fIdx);
    const float t = fIdx - (float)iBase;
    const int i0 = ((iBase % s_trackSegCnt) + s_trackSegCnt) % s_trackSegCnt;
    const int i1 = (i0 + 1 < s_trackSegCnt) ? (i0 + 1) : 0;
    const TrackSeg3D& s0 = s_trackSegs[i0];
    const TrackSeg3D& s1 = s_trackSegs[i1];
    const float wx = s0.wx + (s1.wx - s0.wx) * t;
    const float wy = s0.wy + (s1.wy - s0.wy) * t;
    const float wz = s0.wz + (s1.wz - s0.wz) * t;
    const float rx = s0.rx + (s1.rx - s0.rx) * t;
    const float rz = s0.rz + (s1.rz - s0.rz) * t;
    const float hw = s0.hw + (s1.hw - s0.hw) * t;
    const float lat = laneX * hw;
    outX  = wx + rx * lat;
    outY  = wy;
    outZ  = wz + rz * lat;
    outTx = s0.tx + (s1.tx - s0.tx) * t;
    outTy = s0.ty + (s1.ty - s0.ty) * t;
    outTz = s0.tz + (s1.tz - s0.tz) * t;
    outRx = rx;
    outRz = rz;
    outSegIdx1 = i0 + 1;
    return true;
}

bool project(float wx, float wy, float wz,
             float& outSx, float& outSy, float& outVz, float& outScale) {
    const float dx = wx - s_camX;
    const float dy = wy - s_camY;
    const float dz = wz - s_camZ;
    const float vz = dx * s_fx + dy * s_fy + dz * s_fz;
    if (vz < Z_NEAR) return false;
    const float vx = dx * s_rx + dy * s_ry + dz * s_rz;
    const float vy = dx * s_ux + dy * s_uy + dz * s_uz;
    const float sc = s_fov / vz;
    outSx = s_halfW + vx * sc;
    outSy = s_halfH - vy * sc;
    outVz = vz;
    outScale = sc;
    return true;
}

bool projectVisible(float wx, float wy, float wz,
                    float& outSx, float& outSy, float& outVz, float& outScale, float zBias) {
    if (!project(wx, wy, wz, outSx, outSy, outVz, outScale)) return false;
    const float vzTest = (outVz - zBias > Z_NEAR) ? (outVz - zBias) : Z_NEAR;
    int32_t iz = (int32_t)lrintf(Z_SCALE / vzTest);
    if (iz > 65535) iz = 65535;

    if (s_unifiedActive) {
        if (s_jobBands <= 0 || s_bandH <= 0 || !s_tris || !s_binTri || !s_binNext) return true;
        float rx = (s_jobExpandMode != 0) ? (outSx * 0.5f) : outSx;
        float ry = (s_jobExpandMode == 1) ? (outSy * 0.5f) : outSy;
        int irx = (int)lrintf(rx);
        int iry = (int)lrintf(ry);
        if (irx < 0) irx = 0; else if (irx >= s_rw) irx = s_rw - 1;
        if (iry < 0) iry = 0; else if (iry >= s_rh) iry = s_rh - 1;
        int band = iry / s_bandH;
        if (band < 0) band = 0; else if (band >= s_jobBands) band = s_jobBands - 1;
        const float yf = (float)iry + 0.5f;
        const float xf = (float)irx;
        int32_t node = s_bandHead[band];
        while (node >= 0) {
            const Tri2D& tr = s_tris[s_binTri[node]];
            if ((int32_t)tr.maxIz + 2048 <= iz) break;
            if (iry >= tr.yStart && iry <= tr.yEnd && (int32_t)tr.maxIz > iz) {
                const float xA = tr.x0 + (yf - tr.y0) * tr.dx02;
                const float xB = (yf < tr.y1) ? (tr.x0 + (yf - tr.y0) * tr.dx01)
                                              : (tr.x1 + (yf - tr.y1) * tr.dx12);
                const float loX = (xA < xB) ? xA : xB;
                const float hiX = (xA > xB) ? xA : xB;
                if (xf >= loX && xf <= hiX) {
                    const float izA = tr.iz0 + (yf - tr.y0) * tr.dz02;
                    const float triIz = izA + (xf - xA) * tr.dizdx;
                    if ((int32_t)triIz > iz) return false;
                }
            }
            node = s_binNext[node];
        }
        return true;
    }

    if (!s_zbufHalf || s_zw <= 0 || s_zh <= 0) return true;
    int hx = ((int)lrintf(outSx)) >> s_outZShiftX;
    int hy = ((int)lrintf(outSy)) >> s_outZShiftY;
    if (hx < 0) hx = 0; else if (hx >= s_zw) hx = s_zw - 1;
    if (hy < 0) hy = 0; else if (hy >= s_zh) hy = s_zh - 1;
    return iz >= (int32_t)s_zbufHalf[hy * s_zw + hx];
}

IRAM_ATTR static bool drawSpritePngCore(uint16_t* fb, int w, int h, const DecodedPng& png,
                                        float wx, float wy, float wz, float worldH,
                                        float shearPx, bool flipX,
                                        float& outSx, float& outSy, float& outScale, int yParity,
                                        float rotDeg) {
    if (!fb || !s_zbufHalf || !png.rgb || !png.alpha || png.w <= 0 || png.h <= 0) return false;
    const uint32_t tS0 = (yParity < 0) ? micros() : 0;
    float cxF = 0, byF = 0, vz = 0, scF = 0;
    if (!project(wx, wy, wz, cxF, byF, vz, scF)) return false;

    const float scale = (worldH * scF) / (float)png.h;
    if (scale < 0.04f || scale > 4.5f) return false;

    const int sw = (int)lrintf((float)png.w * scale);
    const int sh = (int)lrintf((float)png.h * scale);
    if (sw <= 1 || sh <= 1) return false;

    const int cx = (int)lrintf(cxF);
    const int bottomY = (int)lrintf(byF);
    const int by0 = bottomY - sh;
    int y0 = (by0 < 0) ? 0 : by0;
    int y1 = (bottomY > h) ? h : bottomY;

    outSx = cxF;
    outSy = byF;
    outScale = scale;

    if (fabsf(rotDeg) > 0.5f) {
        const bool cutout = (w >= 800);
        float vzBias = vz - 0.25f;
        if (vzBias < Z_NEAR) vzBias = Z_NEAR;
        int32_t izSpr = (int32_t)lrintf(Z_SCALE / vzBias);
        if (izSpr < 1) izSpr = 1;
        if (izSpr > 65535) izSpr = 65535;
        const uint16_t sprZ = (uint16_t)izSpr;
        const int zShX = s_zShiftX, zShY = s_zShiftY;
        const float rad = rotDeg * 0.0174532925f;
        const float ca = cosf(rad), sa = sinf(rad);
        const float invScale = 1.0f / scale;
        const float pivotX = (float)cx;
        const float pivotY = (float)(by0 + (sh >> 1));
        const float maxR = sqrtf((float)((sw >> 1) * (sw >> 1) + (sh >> 1) * (sh >> 1))) + 2.0f;
        int ry0 = (int)floorf(pivotY - maxR);
        int ry1 = (int)ceilf(pivotY + maxR);
        if (ry0 < 0) ry0 = 0;
        if (ry1 > h) ry1 = h;
        int rx0 = (int)floorf(pivotX - maxR);
        int rx1 = (int)ceilf(pivotX + maxR);
        if (rx0 < 0) rx0 = 0;
        if (rx1 > w) rx1 = w;
        if (rx0 < rx1 && ry0 < ry1) {
            const float halfW = (float)png.w * 0.5f;
            const float halfH = (float)png.h * 0.5f;
            const int dyStep = (yParity >= 0) ? 2 : 1;
            int dyStart = ry0;
            if (yParity >= 0 && ((dyStart & 1) != yParity)) dyStart++;
            for (int dy = dyStart; dy < ry1; dy += dyStep) {
                const float fdy = (float)dy - pivotY;
                int hy = dy >> zShY; if (hy >= s_zh) hy = s_zh - 1;
                const uint16_t* zrow = s_zbufHalf + hy * s_zw;
                uint16_t* dstRow = fb + dy * w;
                const float ux0 = ((float)rx0 - pivotX) * invScale;
                const float uy0 = fdy * invScale;
                float sxF = (ux0 * ca + uy0 * sa) + halfW;
                float syF = (-ux0 * sa + uy0 * ca) + halfH;
                const float dSx = ca * invScale;
                const float dSy = -sa * invScale;
                for (int dx = rx0; dx < rx1; dx++, sxF += dSx, syF += dSy) {
                    int zCell = dx >> zShX; if (zCell >= s_zw) zCell = s_zw - 1;
                    if (sprZ < zrow[zCell]) continue;
                    int sx = (int)sxF;
                    int sy = (int)syF;
                    if ((unsigned)sx >= (unsigned)png.w || (unsigned)sy >= (unsigned)png.h) continue;
                    if (flipX) sx = (int)png.w - 1 - sx;
                    const uint8_t a = png.alpha[sy * png.w + sx];
                    if (cutout) {
                        if (a >= 110) dstRow[dx] = png.rgb[sy * png.w + sx];
                    } else if (a > 16) {
                        const uint16_t fg = png.rgb[sy * png.w + sx];
                        dstRow[dx] = (a >= 245) ? fg : GameGfx::blend565(dstRow[dx], fg, a);
                    }
                }
            }
        }
        if (yParity < 0) {
            s_perfSpriteUs += (micros() - tS0);
            s_perfSpriteCalls++;
        }
        return true;
    }

    const bool hasCrop = (png.rowX0 != nullptr && png.rowX1 != nullptr);
    if (hasCrop) {
        if (png.cropY0 >= png.cropY1) return true;
        const int cy0 = by0 + (int)floorf((float)png.cropY0 * scale);
        const int cy1 = by0 + (int)ceilf((float)png.cropY1 * scale);
        if (cy0 > y0) y0 = cy0;
        if (cy1 < y1) y1 = cy1;
    }
    if (y0 >= y1) return false;

    float vzBias = vz - 0.25f;
    if (vzBias < Z_NEAR) vzBias = Z_NEAR;
    int32_t izSpr = (int32_t)lrintf(Z_SCALE / vzBias);
    if (izSpr < 1) izSpr = 1;
    if (izSpr > 65535) izSpr = 65535;
    const uint16_t sprZ = (uint16_t)izSpr;

    int step = (int)(65536.0f / scale);
    if (step < 1) step = 1;
    const int halfSw = sw >> 1;
    const float invSh = 1.0f / (float)sh;
    const int zShX = s_outZShiftX;
    const int zShY = s_outZShiftY;
    const bool cutout = (w >= 800);

    int dyStart = y0;
    int dyStep = 1;
    if (yParity >= 0) {
        const int yMod = (yParity & 0xFF) > 1 ? (yParity & 0xFF) : 2;
        const int yOff = yParity >> 8;
        const int rem  = (dyStart - yOff) % yMod;
        if (rem != 0) dyStart += (rem < 0) ? -rem : (yMod - rem);
        dyStep = yMod;
    }

    for (int dy = dyStart; dy < y1; dy += dyStep) {
        const float u = (float)(dy - by0) * invSh;
        int sy = (int)(u * (float)png.h);
        if ((unsigned)sy >= (unsigned)png.h) continue;

        const int rowCx = cx + (shearPx != 0.0f ? (int)lrintf((1.0f - u) * shearPx) : 0);
        const int bx0 = rowCx - halfSw;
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
            x1 = (sx1 > w) ? w : sx1;
        } else {
            x0 = (bx0 < 0) ? 0 : bx0;
            x1 = (bx0 + sw > w) ? w : (bx0 + sw);
        }
        if (x0 < bx0) x0 = bx0;
        if (x1 > bx0 + sw) x1 = bx0 + sw;
        if (x0 < 0) x0 = 0;
        if (x1 > w) x1 = w;
        if (x0 >= x1) continue;

        uint16_t* dstRow = fb + dy * w;
        int hy = dy >> zShY;
        if (hy >= s_zh) hy = s_zh - 1;
        const uint16_t* zrow = s_zbufHalf + hy * s_zw;
        const uint16_t* rgbRow = png.rgb + sy * png.w;
        const uint8_t*  alpRow = png.alpha + sy * png.w;

        const int stepX = flipX ? -step : step;
        int curX = flipX ? ((png.w << 16) - 1 - (x0 - bx0) * step) : ((x0 - bx0) * step);
        int dx = x0;
        while (dx < x1) {
            int zCell = dx >> zShX;
            if (zCell >= s_zw) zCell = s_zw - 1;
            if (sprZ < zrow[zCell]) {
                const int nextDx = ((dx >> zShX) + 1) << zShX;
                const int jump = nextDx - dx;
                curX += jump * stepX;
                dx = nextDx;
                continue;
            }
            int cellEnd = ((dx >> zShX) + 1) << zShX;
            if (cellEnd > x1) cellEnd = x1;
            if (cutout) {
                for (; dx < cellEnd; dx++, curX += stepX) {
                    const int sx = curX >> 16;
                    if ((unsigned)sx < (unsigned)png.w && alpRow[sx] >= 110) {
                        dstRow[dx] = rgbRow[sx];
                    }
                }
            } else {
                for (; dx < cellEnd; dx++, curX += stepX) {
                    const int sx = curX >> 16;
                    if ((unsigned)sx >= (unsigned)png.w) continue;
                    const uint8_t a = alpRow[sx];
                    if (a <= 16) continue;
                    const uint16_t fg = rgbRow[sx];
                    dstRow[dx] = (a >= 245) ? fg : GameGfx::blend565(dstRow[dx], fg, a);
                }
            }
        }
    }
    if (yParity < 0) {
        s_perfSpriteUs += (micros() - tS0);
        s_perfSpriteCalls++;
    }
    return true;
}

bool drawSpritePng(uint16_t* fb, int w, int h, const DecodedPng& png,
                   float wx, float wy, float wz, float worldH,
                   float shearPx, bool flipX,
                   float& outSx, float& outSy, float& outScale,
                   float rotDeg) {
    return drawSpritePngCore(fb, w, h, png, wx, wy, wz, worldH, shearPx, flipX, outSx, outSy, outScale, -1, rotDeg);
}

void getStats(int& outQuads, int& outDrawnTris) {
    outQuads = s_quadCnt;
    outDrawnTris = s_drawnTris;
}

uint32_t getLastRenderUs() {
    return s_lastRenderUs;
}

void getPerfBreakdown(PerfBreakdown& out) {
    out.total3dUs   = s_lastRenderUs;
    out.phase1Us    = s_perfPhase1Us;
    out.rasterUs    = s_perfC1RasterUs;
    out.fbCopyUs    = s_perfC1CopyUs;
    out.waitCore0Us = s_perfWaitC0Us;
    out.spriteUs    = s_perfSpriteUs;
    out.spriteCalls = s_perfSpriteCalls;
    out.ovUs        = s_perfOvUs;
    out.resMode     = s_resMode;
    out.fbInternal  = s_lastFbInternal ? 1 : 0;
    out.dmaOk       = s_lastDmaOk;
    const bool bandColorOk = s_lastFbInternal || (s_unifiedLastFrame
        ? (s_outBandInternal && (s_jobExpandMode == 0 || s_bandCInternal))
        : s_bandCInternal);
    out.sramOk = (s_bandZInternal && bandColorOk &&
                  s_texIdx && esp_ptr_internal(s_texIdx) &&
                  s_texPal && esp_ptr_internal(s_texPal)) ? 1 : 0;
}

} // namespace LuaRenderer3D
