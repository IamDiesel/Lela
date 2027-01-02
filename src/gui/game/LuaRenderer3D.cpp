#ifdef ESP_PLATFORM
// Der uebrige Bau laeuft im Debug-Modus (-Og); der Spielkern braucht volle Optimierung.
#pragma GCC optimize ("O3", "fast-math", "jump-tables", "tree-switch-conversion", "no-stack-protector")
#endif
#include <vector>
#include <type_traits>
#include "LuaRenderer3D.h"
#ifdef R3D_GPU
#include <array>
#include <map>
#include <unordered_map>
#endif
#include "GamePixelFont.h"
#include "GameUiKit.h"
#include "LuaRenderer3DGpu.h"

#include <atomic>
#include <math.h>
#ifndef ESP_PLATFORM
#include <algorithm>
#endif
#include <stdio.h>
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

#ifdef ESP_PLATFORM
static constexpr int   MAX_QUADS     = 6800;  // Strecke plus bewegliche Meshes
static constexpr int   MAX_TRIS      = 4200;
#else
// Android/Linux: Platz fuer Baeume & Co. als 3D-Modelle. Volle Listen lassen Teile verschwinden, zuerst an nahen Karts.
// MAX_TRIS muss unter 65536 bleiben (s_sortOrder), ebenso die feste Strecke (MAX_QUADS - MAX_DYN_QUADS, Raster). s_visQuads zaehlt mit QuadRef.
static constexpr int   MAX_QUADS     = 94000;
static constexpr int   MAX_TRIS      = 64000;
#endif
// Rechenschleifen fest ins interne SRAM legen (1) oder aus dem Flash ausfuehren (0). Code im SRAM liegt dort
// dauerhaft, auch wenn kein Spiel laeuft: Der Prozessor sperrt den Bereich, freigeben geht nicht.
#ifndef LELA_GAME_CODE_IN_SRAM
#define LELA_GAME_CODE_IN_SRAM 0
#endif
#if LELA_GAME_CODE_IN_SRAM
#define R3D_HOT IRAM_ATTR
#else
#define R3D_HOT
#endif
static constexpr int   MAX_BANDS     = 512;
static constexpr int   MAX_TRACK_SEGS = 512;
#ifdef ESP_PLATFORM
static constexpr int   MAX_BIN_NODES = 98304;
static constexpr int   MAX_WORKERS   = 2;
using TriRef = int16_t;                         // Nummer eines Dreiecks in den Bandlisten
#else
static constexpr int   MAX_BIN_NODES = 400000;
static constexpr int   MAX_WORKERS   = 4;
using TriRef = uint16_t;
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
static constexpr int   MAX_GRID_REFS = (MAX_QUADS * 10) / 3;
static constexpr int   MAX_TEX       = 16;
#ifdef ESP_PLATFORM
static constexpr int   MAX_PROPS     = 256;
#else
static constexpr int   MAX_PROPS     = 512;
#endif
#ifdef ESP_PLATFORM
static constexpr int   MAX_VIS_PROPS = 64;
#else
static constexpr int   MAX_VIS_PROPS = 192;   // weite Sicht zeigt mehr Kulisse auf einmal
#endif
static constexpr int   MAX_OV_CMDS   = 2048;
static constexpr int   MAX_OV_SPR3D  = 256;
static constexpr int   MAX_OV_BIN_NODES = 16384;
static constexpr int   OV_TEXT_CAP   = 8192;
static constexpr int   TEX_SZ        = 32;
static constexpr int   TEX_PIXELS    = TEX_SZ * TEX_SZ;
// Texturstufen fuer die Ferne: Stufe n fasst 2^n x 2^n Texel zu ihrer Durchschnittsfarbe zusammen, sonst
// flimmern feine Muster (Warenregale). Das Tab5 behaelt nur Stufe 0, sein interner Speicher ist zu knapp.
#ifdef ESP_PLATFORM
static constexpr int   TEX_MIPS       = 1;
static constexpr int   MAX_PAL_COLORS = 64;
static constexpr float TEX_FAR        = 135.0f; // dahinter genuegt die Durchschnittsfarbe der Textur
static constexpr float SPRITE_MAX_SCALE = 6.0f; // staerker vergroesserte Sprites kosten zu viel Fuellrate
#else
static constexpr int   TEX_MIPS       = 5;
static constexpr int   MAX_PAL_COLORS = 256;
static constexpr float TEX_FAR        = 420.0f;
static constexpr float SPRITE_MAX_SCALE = 10.0f;
#endif
static constexpr int   SHADE_LEVELS   = 5; // shadeLvl 3..7 -> index 0..4
static constexpr int   MAX_HIZ_BLK   = 64;  // bis rw=2048 (je 32px)
static constexpr int   MAX_BH_HIZ    = 16;
static constexpr float Z_NEAR        = 0.85f;
static constexpr float Z_SCALE       = 54000.0f; // 1/z * 54000 in uint16_t
// Aufkleber (Wandbilder, Schilder, Tueren) liegen nur 1-2 Einheiten vor ihrer Wand. In der Ferne ist das
// weniger als eine Stufe des 16-Bit-Tiefenpuffers, deshalb rueckt ihre Tiefe etwas nach vorn.
static constexpr float DECAL_IZ_MUL  = 1.003f;
static constexpr float DECAL_IZ_ADD  = 1.5f;
static constexpr float AFFINE_MAX_ERR = 2.0f;  // Texel * relativer Tiefenunterschied; das Vierfache des Fehlers
// Schutzrand um das Bild, in halben Bildbreiten/-hoehen. Was weiter hinausragt, wird im Kameraraum
// abgeschnitten: Eine lange Wand direkt neben der Kamera kaeme sonst auf Hunderttausende Pixel, und
// die 16.16-Kantenrechnung des Rasterers reicht nur bis 16000.
static constexpr float GUARD_BAND    = 3.0f;
// Ein Viereck bekommt durch Nahebene und vier Seitenebenen hoechstens je eine Ecke dazu
static constexpr int   MAX_CLIP_VERTS = 4 + 5 + 5;     // Bildrand und vorn, dazu ein Tor (Portal)
static constexpr int   MAX_PRIM_TRIS  = 7, MAX_PORTAL_TRIS = MAX_CLIP_VERTS - 2;
static constexpr int   WORKER_TRI_CAP = 16;

// 128 Byte = zwei Cache-Zeilen. Alles fuer die Sichtpruefung steht in der ersten: Die meisten Flaechen
// fallen dort heraus, und jede weitere Zeile kostet einen Zugriff auf das langsame PSRAM.
struct alignas(64) Quad3D {
    float    cx, cy, cz, rad;
    float    nx, ny, nz;
    float    maxDist2;
    uint16_t col;
    uint8_t  flags; // bit0: twoSided, bit1: noFog, bit2: isTri, bit3: Aufkleber (DECAL_IZ_*), bit4: Innenraum (siehe setBuildInterior)
    uint8_t  texId; // 0 = flat, 1..16 = 32x32 SRAM texture slot
    float    x[4], y[4], z[4];
    float    u[4], v[4];
#ifndef ESP_PLATFORM
    int8_t   nrmX[4], nrmY[4];   // Klarlack: Neigung der runden Oberflaeche je Ecke nach rechts und oben, aus Sicht der Kamera
    uint8_t  coat;               // 1 = lackiert
    bool     glass;              // Edelstein: durchsichtig, solange FX_GLASS an ist
    uint8_t  lum;                // Helligkeit einer gemalten Flaeche, 255 = Bild unveraendert (PAINT_SHADE)
#endif
};

// Bewegliche Meshes: Definitionen liegen in zwei gemeinsamen Pools (Punkte, Flaechen)
// MAX_DYN_QUADS: Mesh-Flaechen je Bild, liegen in s_quads hinter der Strecke
#ifdef ESP_PLATFORM
static constexpr int MAX_MESHES     = 120;
static constexpr int MAX_MESH_VERTS = 9600;
static constexpr int MAX_MESH_FACES = 8600;
static constexpr int KART_MESHES = 0, KART_VERTS = 0, KART_FACES = 0;   // hier faehrt man in gemalten Karts
static constexpr int MAX_DYN_QUADS  = 900;
#else
// Android/Linux: dazu die 3D-Figuren am Strassenrand (render/folk.lua)
static constexpr int MAX_MESHES     = 900;
static constexpr int MAX_MESH_VERTS = 200000;
static constexpr int MAX_MESH_FACES = 200000;
// Zweites Fach fuer die 3D-Karts: laesst sich leeren, ohne die uebrigen Modelle neu zu bauen
static constexpr int KART_MESHES = 1100, KART_VERTS = 260000, KART_FACES = 260000;
static constexpr int MAX_DYN_QUADS  = 34000;
#endif

struct MeshDef {
    uint32_t v0, vCnt, f0, fCnt;
    uint16_t tex;      // Texturplatz fuer waagerechte Flaechen (setMeshTex), 0 = einfarbig
    bool     hasUv;    // Stellen im gemalten Bild stehen in s_meshUv
#ifndef ESP_PLATFORM
    bool     coat;     // Klarlack (setMeshCoat)
    bool     glass;    // Edelstein (setMeshGlass)
#endif
};

struct CamVert {
    float vx, vy, vz, u, v;
};

struct ScrVert {
    float x, y, iz, uz, vzTex; // iz = Z_SCALE / vz, uz = u * iz, vzTex = v * iz
#ifndef ESP_PLATFORM
    float cu, cv;              // Klarlack: Platz im Spiegelbild, nur bei lackierten Flaechen gesetzt
#endif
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
#ifndef ESP_PLATFORM
    int8_t   lightU, lightV;   // Belag: Sonne laengs der Texturachsen (surfaceLight)
    bool     floor;            // Belag liegt etwa waagerecht, kann also nass sein
    bool     coat;             // Klarlack darueber: Platz im Spiegelbild s_coatEnv, laeuft im Bild linear
    float    cu0, cv0, dcu02, dcv02, dcudx, dcvdx;
    bool     glass;            // Edelstein: kommt nach allem anderen, faerbt den Hintergrund (writeSpanGlass)
    int8_t   bend;             // um so viele Bildpunkte versetzt erscheint der Hintergrund darin
    uint16_t glassMul, glassAdd;
    uint8_t  lum;              // gemalte Flaeche: Helligkeit, 255 = unveraendert
#endif
};

// Geometrie & Dreieckspuffer (PSRAM)
static Quad3D*   s_quads    = nullptr;
static int       s_quadCnt  = 0;
static int       s_dynCnt   = 0;             // Mesh-Flaechen des naechsten Bildes ab s_quads[s_quadCnt]
static MeshDef*  s_meshes   = nullptr;       // MAX_MESHES Eintraege, siehe FastRam
static int       s_meshCnt  = 0;             // gemeinsames Fach: Nummern 1 .. MAX_MESHES
static float*    s_meshV    = nullptr;       // xyz je Punkt
static int       s_meshVCnt = 0;
static MeshFace* s_meshF    = nullptr;
static float*    s_meshUv   = nullptr;       // u, v je Punkt, nur Android/Linux und erst beim ersten bemalten Mesh
static int       s_meshFCnt = 0;
static int       s_kartCnt = 0, s_kartVCnt = 0, s_kartFCnt = 0;   // Fach der 3D-Karts, Nummern ab MAX_MESHES + 1

// Aufgestellte Kart-Teile. Sie werden erst beim Zeichnen umgerechnet: Dann steht die Kamera fest, und die abgewandte
// Haelfte der Flaechen kostet nur einen kurzen Vergleich.
struct KartInst {
    int           id;
    float         x, y, z, yaw, scale, pitch, roll, shade;
    uint8_t       paintTex;
    const DecodedPng* paint;
    uint8_t       look;                                  // Platz in s_kartLook, 0 = ohne Materialien
};
static std::vector<KartInst> s_kartInst;
// Materialien der 3D-Karts (nur Grafikeinheit): Nummer je Flaeche und je Kart Schmutz, Naesse und Licht
#ifndef ESP_PLATFORM
static constexpr int KART_LOOK_MAX = 17;
static std::vector<uint8_t> s_kartMat;
static float   s_kartLook[KART_LOOK_MAX][12] = {};
static uint8_t s_kartLookNow = 0;
#endif
#ifdef R3D_GPU
static uint32_t s_kartRev = 1;                            // zaehlt, wenn die Nummern der Teile neu vergeben werden
#endif
#ifndef ESP_PLATFORM
struct KartRange { int start, count; };                    // Flaechen eines Teils in s_quads
static std::vector<KartRange> s_kartRange;
static std::atomic<int> s_nextKart{0};
static float s_kartCam[3] = {};
static void kartWork();
#endif
static std::vector<float>    s_kartNormal;    // je Punkt im Kart-Fach: gemittelte Normale fuer den Klarlack
static std::vector<float>    s_kartPlane;     // je Flaeche im Kart-Fach: Normale (Laenge 1) und Abstand vom Nullpunkt

static inline bool meshOk(int id) {
    return (id >= 1 && id <= s_meshCnt) || (id > MAX_MESHES && id <= MAX_MESHES + s_kartCnt);
}
static float     s_sunX = 0.0f, s_sunY = 1.0f, s_sunZ = 0.0f;
static float     s_sunStrength = 0.0f;
static Tri2D*    s_tris     = nullptr;
static int       s_triCnt   = 0;

// 8x8 Spatial Grid (PSRAM)
static bool      s_gridReady = false;
static float     s_gMinX = 0, s_gMaxX = 1, s_gMinZ = 0, s_gMaxZ = 1, s_gInvW = 1, s_gInvD = 1;
static float*    s_cellCx = nullptr;
static float*    s_cellCz = nullptr;
static float*    s_cellMinY = nullptr;
static float*    s_cellMaxY = nullptr;
static float*    s_cellRad = nullptr;
static int*      s_cellOff = nullptr;
static uint16_t* s_gridRefs = nullptr;
static int       s_gridRefCnt = 0;
static uint16_t* s_globalIdx = nullptr;
static int       s_globalCnt = 0;

// Band-Binning & Front-to-Back Sortierpuffer (PSRAM)
static uint16_t* s_sortOrder = nullptr;
static int32_t*  s_bandHead  = nullptr;   // zeigt auf den Aufnahme-Puffersatz (siehe FrameSet)
static TriRef*   s_binTri    = nullptr;
static int32_t*  s_binNext   = nullptr;
static int       s_binCnt    = 0;
using QuadRef = std::conditional<(MAX_QUADS > 65535), uint32_t, uint16_t>::type;
static QuadRef* s_visQuads  = nullptr;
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

// Hi-Z Min/Max je 32px-Block und Zeile pro Band & Worker (siehe FastRam)
static uint16_t* s_rowMinZ[MAX_WORKERS]     = {};
static uint16_t* s_rowMaxZ[MAX_WORKERS]     = {};
static Tri2D*    s_workerLocal[MAX_WORKERS] = {};

// Statische C++ Props (Dual-Core Billboard-Renderer)
struct StaticProp {
    const DecodedPng* png;
    float wx, wy, wz, worldH, maxDist2;
    bool  flipX;
    bool  hidden;     // gerade durch ein 3D-Modell ersetzt (setPropHidden)
};
static StaticProp* s_props      = nullptr;
static int         s_propCnt    = 0;
static uint16_t*   s_visPropIdx = nullptr;
static float*      s_visPropD2  = nullptr;
static int         s_visPropCnt = 0;

// Unified SRAM-Band Display-List & Ping-Pong AXI-GDMA Puffer
struct PreparedSprite3D {
    const DecodedPng* png;
    int16_t  cx, by0, sw, sh, y0, y1;
    uint16_t sprZ;
    int32_t  step;
    float    shearPx, scale, scaleX, invSh;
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
    Sprite3D,
    Mask            // Zeichen oder runde Ecke aus GameUiKit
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

static PreparedSprite3D* s_prepProps               = nullptr;
static int               s_prepPropCnt             = 0;
static OverlayCmd*       s_ovCmds                  = nullptr;
static int               s_ovCnt                   = 0;
static PreparedSprite3D* s_ovSpr3D                 = nullptr;
static int               s_ovSpr3DCnt              = 0;
static char*             s_ovText                  = nullptr;
static int               s_ovTextUsed              = 0;
static int16_t*          s_ovBinHead               = nullptr;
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
    TriRef*           binTri    = nullptr;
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

// Kleine, sehr oft gelesene Felder. Sie gehoeren ins schnelle interne SRAM, aber nur solange ein Spiel
// laeuft: Als feste Felder nahmen sie dem uebrigen Geraet (WLAN, Video) dauerhaft 20 KB weg.
// Angelegt in ensureQuads(), zurueckgegeben in release().
struct FastRam {
    alignas(16) uint16_t rowMinZ[MAX_WORKERS][MAX_BH_HIZ * MAX_HIZ_BLK];
    alignas(16) uint16_t rowMaxZ[MAX_WORKERS][MAX_BH_HIZ * MAX_HIZ_BLK];
    Tri2D            workerLocal[MAX_WORKERS][WORKER_TRI_CAP];
    int32_t          bandHead[MAX_BANDS];       // Kopflisten von Puffersatz 0
    int16_t          ovBinHead[MAX_BANDS];
    PreparedSprite3D prepProps[MAX_VIS_PROPS];
    float            cellCx[GRID_CELLS], cellCz[GRID_CELLS];
    float            cellMinY[GRID_CELLS], cellMaxY[GRID_CELLS], cellRad[GRID_CELLS];
    int              cellOff[GRID_CELLS + 1];
    uint16_t         visPropIdx[MAX_VIS_PROPS];
    float            visPropD2[MAX_VIS_PROPS];
    MeshDef          meshes[MAX_MESHES + KART_MESHES];
};
static FastRam* s_fast = nullptr;

struct ExecFrame {
    // Puffer des abgeschickten Bildes
    Tri2D*                  tris      = nullptr;
    const TriRef*           binTri    = nullptr;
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
// Fehlt dem Treiber Speicher, scheitert jeder Streifen und schreibt eine Fehlerzeile; das allein drueckte
// die Bildrate auf 3 FPS. Deshalb kopiert danach fuer eine Weile der Prozessor.
static constexpr uint32_t    DMA_RETRY_MS = 2000;
static std::atomic<uint32_t> s_dmaPauseUntil{0};   // 0 = keine Pause

static bool dmaPaused() {
    const uint32_t until = s_dmaPauseUntil.load(std::memory_order_relaxed);
    if (until == 0) return false;
    if ((int32_t)(millis() - until) < 0) return true;
    s_dmaPauseUntil.store(0, std::memory_order_relaxed);
    return false;
}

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
#ifndef ESP_PLATFORM
static uint16_t* s_softFb         = nullptr;      // Bild des letzten render(), fuer LuaRenderer3DSoft.h
static int       s_softW = 0, s_softH = 0;
#endif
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
static uint16_t  s_texAvg[MAX_TEX] = {};   // Durchschnittsfarbe je Textur fuer weit entfernte Flaechen
static float     s_texScrollU[MAX_TEX] = {};
static float     s_texScrollV[MAX_TEX] = {};

// ----- Wasser und Lava (setTexLiquid) -----
// Ein Texturplatz kann fluessig sein. Seine Flaechen bekommen ihr Muster aus der Weltposition, nicht aus u/v.
//   einfach (Tab5, sparsame 3D-Details): zwei Wellenfelder laufen in der 32x32-Textur gegeneinander. Lava leuchtet, wo sie
//     sich aufheben (ein Netz aus Rissen), Wasser auf den Kaemmen. Seine Wellen laufen fast alle in dieselbe Richtung,
//     sonst schliessen sie sich zu Kreisen.
//   fein (Android/Linux): eigene Wellenkarte 256x256, je Bildpunkt zweimal gelesen. Offenes Wasser spiegelt dazu den
//     Himmel (flacher Blick = mehr Spiegelung) und die Sonne; die Farbtabelle haengt von Wellenneigung und Bildzeile ab.
// Dazu in beiden Fassungen:
//   Duenung (wave): Nahe der Kamera werden waagerechte Wasserflaechen in Zellen zerlegt und wirklich gehoben und gesenkt.
//   Klarheit (clear): Wasser wird nach allem anderen gemalt und mischt sich mit dem, was schon dasteht. Der Unterschied im
//     Tiefenpuffer sagt, wie tief es dort ist: am Ufer sieht man den Grund, draussen nicht mehr.
enum : uint8_t { LIQ_NONE = 0, LIQ_WATER = 1, LIQ_LAVA = 2, LIQ_SHALLOW = 3 };
struct Liquid {
    uint8_t  kind;
    uint16_t deep, light;      // Grundfarbe und helle Farbe (bei Lava: Kruste und Glut)
    float    tile, speed;      // Weltgroesse einer Kachel, Tempo der Wellen
    float    wave;             // Hoehe der Duenung in Welteinheiten, 0 = flach
    float    clear;            // Wassertiefe, nach der rund zwei Drittel des Grundes verschwunden sind; 0 = undurchsichtig
};
static constexpr int SWELL_N = 4;
struct Swell { float kx[SWELL_N], kz[SWELL_N], ph[SWELL_N], a[SWELL_N]; };   // Duenung dieses Bildes: Summe a*sin(k*p + ph)
static Liquid s_liq[MAX_TEX] = {};
static Swell  s_swell[MAX_TEX] = {};
static uint8_t s_waterAlpha[64];                      // Tiefe -> Deckkraft 0..32
static bool   s_liqFine = false;
static constexpr float LIQ_TILE_LOW = 18.0f;          // Weltgroesse der 32x32-Kachel
static uint8_t s_liqWaveLow[2][TEX_PIXELS];           // Wellenfelder 0..127: Lava, Wasser
static bool    s_liqLowReady = false;
#ifndef ESP_PLATFORM
static constexpr int LIQ_SZ = 256, LIQ_MIPS = 5, LIQ_ROWS = 32;
static constexpr int LIQ_MID = 64, LIQ_COLS = 256 + 2 * LIQ_MID;   // Spalten: Summe beider Lagen, dazu +-64 fuer die Duenung
static constexpr int SWELL_SZ = 64;                   // Neigung der Duenung, Karte ueber zwei Kacheln
static constexpr int LIQ_MAP = LIQ_SZ * LIQ_SZ;
struct LiqFine {
    int8_t   sx[LIQ_MAP], sz[LIQ_MAP];                // Neigung der Wellen
    uint8_t  tilt[LIQ_MIPS][LIQ_MAP];                 // Neigung in Blickrichtung (je Bild neu), 64 = eben
    uint8_t  web[LIQ_MIPS][LIQ_MAP];                  // Wellenfeld fuer das Netz der Lava
    uint16_t pal[MAX_TEX][LIQ_ROWS][LIQ_COLS];
    uint8_t  row[2048];                               // Bildzeile -> Zeile der Farbtabelle
    float    offU[MAX_TEX][2], offV[MAX_TEX][2];      // Versatz der beiden Lagen in Texeln
    int8_t   swell[MAX_TEX][SWELL_SZ * SWELL_SZ];     // Neigung der Duenung in Blickrichtung (je Bild neu)
};
static LiqFine* s_liqF = nullptr;
static bool     s_liqDirty = true;                    // Farben geaendert: Neigung und Farbtabellen sofort neu rechnen
#endif
static inline bool isClearWater(uint8_t texId) { return texId > 0 && texId <= MAX_TEX && s_liq[texId - 1].clear > 0.0f; }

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
static uint8_t s_buildFlags = 0; // FLAG_INTERIOR, solange feste Flaechen eines Innenraums gebaut werden
static uint8_t s_viewGroup  = 1; // 0 = nur draussen, 1 = beides, 2 = nur Innenraum (setViewGroup)
static constexpr uint8_t FLAG_INTERIOR = 16;
// Tor zwischen Aussenwelt und Innenraum, die an verschiedenen Orten liegen (setPortal). Gilt fuer genau ein Bild.
// Gezeichnet wird in zwei Durchgaengen: einer im Raum der Karts, einer mit der umgerechneten Kamera im anderen. Was auf der
// Seite der Kamera liegt, bekommt hinter dem Tor ein Loch, was dahinter liegt, ist nur durch die Oeffnung zu sehen.
struct Portal {
    bool on; uint8_t nearGroup; bool kartFar;     // Seite der Kamera (0 draussen, 1 Innenraum); ist das Kart schon durch?
    float splitY;                                 // was tiefer liegt, gehoert zum Innenraum
    float x, y, z, nx, nz, halfW, y0, y1;         // Tor im Raum der Karts, n zeigt hinein
    float ox, oy, oz, dyaw;                       // derselbe Punkt im anderen Raum, Drehung dorthin
};
static Portal s_portal = {};
static uint8_t s_passGroup = 0;                   // in diesem Durchgang: 0 draussen, 1 Innenraum
static bool    s_passFar = false;                 // liegt diese Gruppe hinter dem Tor?
static float   s_doorPl[5][4];                    // Kameraraum: 0 Ebene des Tors, 1 bis 4 Raender der Oeffnung (innen positiv)
static bool    s_onlyMeshes = false; // renderMeshes(): alles Feste auslassen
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

#ifdef ESP_PLATFORM
static constexpr int     MAX_SPR_TEX      = 24;
#else
static constexpr int     MAX_SPR_TEX      = 96;        // dazu die Zeichnung der 3D-Karts und Fahrer
#endif
// Ab dieser Schattenstaerke (r3d.mesh) bekommt auch das gemalte Bild Licht und Schatten. Die Karts im Rennen liegen darunter:
// Dort bringt die Zeichnung ihre Schatten selbst mit.
static constexpr float   PAINT_SHADE      = 0.5f;
static constexpr uint8_t FLAG_PAINTED     = 32;        // Mesh-Flaeche mit gemaltem Bild (pushMesh, paint)
static constexpr float   PAINT_DENSITY    = 210.0f;    // Bildpunkte der vollen Fassung je Meter, etwa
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
static inline void* r3dAllocPsramAligned(size_t al, size_t sz) {
    void* p = nullptr;
    return (posix_memalign(&p, al, sz) == 0) ? p : nullptr;
}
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
static inline void* r3dAllocPsramAligned(size_t al, size_t sz) {
    return heap_caps_aligned_alloc(al, sz, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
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
R3D_HOT static inline void p4_zero128(void* dst, size_t nBytes) {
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

R3D_HOT static inline void p4_fill16_128(uint16_t* dst, int count, uint16_t col) {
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

R3D_HOT static inline void p4_copy128(void* dst, const void* src, size_t nBytes) {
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

R3D_HOT static inline void p4_expand2x_128(uint16_t* dst, const uint16_t* src, int rw) {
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

R3D_HOT static inline bool p4_span_flat_z_const(uint16_t* cd, uint16_t* zd, int len, uint16_t k, uint16_t col) {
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
    if (!fs.binTri)    fs.binTri    = (TriRef*)r3dAllocPsram((size_t)MAX_BIN_NODES * sizeof(TriRef));
    if (!fs.binNext)   fs.binNext   = (int32_t*)r3dAllocPsram((size_t)MAX_BIN_NODES * sizeof(int32_t));
    if (!fs.ovCmds)    fs.ovCmds    = (OverlayCmd*)r3dAllocPsram((size_t)MAX_OV_CMDS * sizeof(OverlayCmd));
    if (!fs.ovSpr3D)   fs.ovSpr3D   = (PreparedSprite3D*)r3dAllocPsram((size_t)MAX_OV_SPR3D * sizeof(PreparedSprite3D));
    if (!fs.ovText)    fs.ovText    = (char*)r3dAllocPsram((size_t)OV_TEXT_CAP);
    if (!fs.ovBinCmd)  fs.ovBinCmd  = (int16_t*)r3dAllocPsram((size_t)MAX_OV_BIN_NODES * sizeof(int16_t));
    if (!fs.ovBinNext) fs.ovBinNext = (int16_t*)r3dAllocPsram((size_t)MAX_OV_BIN_NODES * sizeof(int16_t));
    if (idx == 0) {
        fs.bandHead  = s_fast ? s_fast->bandHead  : nullptr;
        fs.ovBinHead = s_fast ? s_fast->ovBinHead : nullptr;
        fs.prepProps = s_fast ? s_fast->prepProps : nullptr;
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
    s_bandHead   = fs.bandHead;
    s_ovCmds     = fs.ovCmds;
    s_ovSpr3D    = fs.ovSpr3D;
    s_ovText     = fs.ovText;
    s_ovBinHead  = fs.ovBinHead;
    s_ovBinCmd   = fs.ovBinCmd;
    s_ovBinNext  = fs.ovBinNext;
    s_prepProps  = fs.prepProps;
}

//! Legt die schnellen Felder an (internes SRAM, zur Not PSRAM). false nur ohne jeden Speicher.
static bool ensureFastRam() {
    if (s_fast) return true;
    void* raw = r3dAllocAlignedInternal(64, sizeof(FastRam));
    if (!raw) raw = r3dAllocPsramAligned(64, sizeof(FastRam));
    if (!raw) return false;
    memset(raw, 0, sizeof(FastRam));
    s_fast = static_cast<FastRam*>(raw);
    for (int k = 0; k < MAX_WORKERS; k++) {
        s_rowMinZ[k]     = s_fast->rowMinZ[k];
        s_rowMaxZ[k]     = s_fast->rowMaxZ[k];
        s_workerLocal[k] = s_fast->workerLocal[k];
    }
    s_cellCx     = s_fast->cellCx;
    s_cellCz     = s_fast->cellCz;
    s_cellMinY   = s_fast->cellMinY;
    s_cellMaxY   = s_fast->cellMaxY;
    s_cellRad    = s_fast->cellRad;
    s_cellOff    = s_fast->cellOff;
    s_visPropIdx = s_fast->visPropIdx;
    s_visPropD2  = s_fast->visPropD2;
    s_meshes     = s_fast->meshes;
    return true;
}

static void freeFastRam() {
    if (!s_fast) return;
    r3dFree(s_fast);
    s_fast = nullptr;
    for (int k = 0; k < MAX_WORKERS; k++) {
        s_rowMinZ[k] = s_rowMaxZ[k] = nullptr;
        s_workerLocal[k] = nullptr;
    }
    s_cellCx = s_cellCz = s_cellMinY = s_cellMaxY = s_cellRad = nullptr;
    s_cellOff    = nullptr;
    s_visPropIdx = nullptr;
    s_visPropD2  = nullptr;
    s_meshes     = nullptr;
}

static void ensureQuads() {
    if (!ensureFastRam()) return;
    if (!s_quads)     s_quads     = (Quad3D*)r3dAllocPsramAligned(alignof(Quad3D), (size_t)MAX_QUADS * sizeof(Quad3D));
    if (!s_sets[0].tris) {
        allocFrameSet(0);
        selectRecordingSet(0);
    }
    if (!s_gridRefs)  s_gridRefs  = (uint16_t*)r3dAllocPsram((size_t)MAX_GRID_REFS * sizeof(uint16_t));
    if (!s_globalIdx) s_globalIdx = (uint16_t*)r3dAllocPsram((size_t)MAX_GLOBAL * sizeof(uint16_t));
    if (!s_visQuads)  s_visQuads  = (QuadRef*)r3dAllocPsram((size_t)MAX_QUADS * sizeof(QuadRef));
    if (!s_props)     s_props     = (StaticProp*)r3dAllocPsram((size_t)MAX_PROPS * sizeof(StaticProp));
    ensurePieVerified();
}

static void ensureTexAtlas() {
    if (!s_texIdx) {
        const size_t idxBytes = (size_t)TEX_MIPS * (size_t)MAX_TEX * (size_t)TEX_PIXELS;
        s_texIdx = (uint8_t*)r3dAllocInternal(idxBytes);
        if (s_texIdx) memset(s_texIdx, 0, idxBytes);
    }
    if (!s_texPal) {
        const size_t palBytes = (size_t)TEX_MIPS * (size_t)MAX_TEX * (size_t)SHADE_LEVELS * (size_t)MAX_PAL_COLORS * sizeof(uint16_t);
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

R3D_HOT static inline void writeSpanFlatFull(uint16_t* crow, uint16_t* zrow, int sx0, int len,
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

R3D_HOT static inline void writeSpanFlatZ(uint16_t* crow, uint16_t* zrow, int sx0, int len,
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

R3D_HOT static inline void writeSpanTex(uint16_t* crow, uint16_t* zrow, int sx0, int len,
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

R3D_HOT static inline void writeSpanSpr(uint16_t* crow, uint16_t* zrow, int sx0, int len,
                                        const uint16_t* rgb, int pw, int ph,
                                        int32_t iz, int32_t step12,
                                        int32_t u16, int32_t v16, int32_t du16, int32_t dv16,
                                        bool fullPass, bool noClamp, int lum = 255) {
    uint16_t* zd = zrow + sx0;
    uint16_t* cd = crow + sx0;
    const int mx = pw - 1, my = ph - 1;
    if (lum < 254) {
        for (int i = 0; i < len; i++, iz += step12, u16 += du16, v16 += dv16) {
            int32_t k = iz >> 12;
            if (k < 0) k = 0; else if (k > 65535) k = 65535;
            if (!fullPass && k <= (int32_t)zd[i]) continue;
            int sx = u16 >> 16; if (sx < 0) sx = 0; else if (sx > mx) sx = mx;
            int sy = v16 >> 16; if (sy < 0) sy = 0; else if (sy > my) sy = my;
            zd[i] = (uint16_t)k;
            cd[i] = shadeRgb565(rgb[sy * pw + sx], lum);
        }
    } else if (fullPass) {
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

// ----- Klares Wasser -----
// Wie stark das Wasser auf einem kurzen Stueck Bildzeile deckt.
struct WaterMix {
    int32_t  maxDiff = 0;      // ab diesem Unterschied im Tiefenpuffer sieht man den Grund nicht mehr; 0 = nie durchsichtig
    uint32_t sc = 0;           // Unterschied -> Stelle in s_waterAlpha (16.16)
    int32_t  base = 0;         // Spiegelung: so viel deckt es auch ganz am Ufer (0..32)
    int32_t  foam = 1000;      // so hell muss der Kamm sein, damit er am Ufer schaeumt (ueber 127 = nie)
};

// h = Hoehe der Kamera ueber dem Wasser, k = Tiefenwert des Wassers. Tiefe = h * (k - Grund) / k.
static inline WaterMix waterMix(float h, int32_t k, const Liquid& q) {
    WaterMix m;
    if (h < 0.2f || k < 1) return m;
    const float sc = h * 16.0f / (q.clear * (float)k);
    const float z = Z_SCALE / (float)k, t = sqrtf(clampRangeF(h / z, 0.0f, 1.0f));
    m.maxDiff = (int32_t)clampRangeF(63.0f / sc, 1.0f, 65535.0f);
    m.sc = (uint32_t)(sc * 65536.0f);
    const bool surf = q.wave >= 0.1f;        // stille Pfuetzen schaeumen nicht, sollen aber erkennbar bleiben
    m.base = (surf ? 3 : 14) + (int32_t)((surf ? 27.0f : 16.0f) * (1.0f - t) * (1.0f - t));
    if (surf) m.foam = (q.wave >= 0.25f) ? 40 : 88;
    return m;
}

static inline uint16_t blend565(uint16_t bg, uint16_t fg, uint32_t a) {      // a = 0..32
    const uint32_t b = ((uint32_t)bg | ((uint32_t)bg << 16)) & 0x07E0F81Fu;
    const uint32_t f = ((uint32_t)fg | ((uint32_t)fg << 16)) & 0x07E0F81Fu;
    const uint32_t r = (b + (((f - b) * a) >> 5)) & 0x07E0F81Fu;
    return (uint16_t)(r | (r >> 16));
}

// Wie blend565, aber Rot verschwindet zuerst. Deshalb wirkt heller Sand unter Wasser tuerkis und nicht grau.
static inline uint16_t blendWater(uint16_t bg, uint16_t fg, int32_t a) {
    const int32_t ar = a + (((32 - a) * a) >> 6);
    const int32_t r = bg >> 11, r2 = r + ((((int32_t)(fg >> 11) - r) * ar) >> 5);
    return (uint16_t)((blend565(bg, fg, (uint32_t)a) & 0x07FF) | (r2 << 11));
}

// Ein Bildpunkt Wasser ueber dem, was schon gemalt ist. crest = Welle 0..127 (hell = Kamm), bend = Versatz der Brechung.
static inline uint16_t mixWater(const uint16_t* cd, const uint16_t* zd, int left, int32_t k, uint16_t water,
                                const WaterMix& m, int crest, int bend) {
    const int32_t diff = k - (int32_t)zd[0];
    if (diff >= m.maxDiff) return water;
    const uint32_t deep = ((uint32_t)diff * m.sc) >> 16;
    if ((int)deep * 24 < crest - m.foam) return blend565(cd[0], 0xFFFF, 22);     // Schaum, wo es ganz flach auslaeuft
    int32_t a = m.base;
    a += ((32 - a) * (int32_t)s_waterAlpha[deep & 63]) >> 5;
    if (crest > 92) a += (crest - 92) >> 1;                                  // Glanzlichter bleiben sichtbar
    if (a > 32) a = 32;
    // Der Grund wackelt mit den Wellen. Nur nach rechts lesen, links ist das Wasser schon gemalt.
    int o = (bend > 0 && deep > 3) ? bend : 0;
    if (o >= left || (int32_t)zd[o] >= k) o = 0;
    return blendWater(cd[o], water, a);
}

// Einfaches Wasser aus der 32x32-Textur
R3D_HOT static void writeSpanWater(uint16_t* crow, uint16_t* zrow, int sx0, int len, const uint8_t* texIdx, const uint16_t* pal,
                                   int32_t iz, int32_t step12, int32_t u16, int32_t v16, int32_t du16, int32_t dv16,
                                   const WaterMix& mix) {
    uint16_t* zd = zrow + sx0;
    uint16_t* cd = crow + sx0;
    for (int i = 0; i < len; i++, iz += step12, u16 += du16, v16 += dv16) {
        int32_t k = iz >> 12;
        if (k <= (int32_t)zd[i]) continue;
        if (k > 65535) k = 65535;
        const int idx = texIdx[((v16 >> 11) & 0x3E0) | ((u16 >> 16) & 31)];
        cd[i] = mixWater(cd + i, zd + i, len - i, k, pal[idx], mix, idx * 2, (idx - 32) >> 3);
        zd[i] = (uint16_t)k;
    }
}

#ifndef ESP_PLATFORM
// Duenung an einer Texturstelle (Texel, 16.16), zwischen den Kartenpunkten gemittelt. Rueckgabe 8.8.
static inline int32_t swellAt(const int8_t* m, int32_t u16, int32_t v16) {
    const uint32_t u = (uint32_t)u16 >> 11, v = (uint32_t)v16 >> 11;      // 8 Texel je Kartenpunkt, 8 Bit Nachkomma
    const uint32_t x0 = (u >> 8) & (SWELL_SZ - 1), y0 = (v >> 8) & (SWELL_SZ - 1);
    const uint32_t x1 = (x0 + 1) & (SWELL_SZ - 1), y1 = (y0 + 1) & (SWELL_SZ - 1);
    const int32_t fx = (int32_t)(u & 255), fy = (int32_t)(v & 255);
    const int32_t a = m[y0 * SWELL_SZ + x0] * (256 - fx) + m[y0 * SWELL_SZ + x1] * fx;
    const int32_t b = m[y1 * SWELL_SZ + x0] * (256 - fx) + m[y1 * SWELL_SZ + x1] * fx;
    return (a * (256 - fy) + b * fy) >> 8;
}

// Fluessigkeit: zwei Lagen derselben Karte, die zweite feiner und gegenlaeufig. Ihre Summe ist der Farbindex.
R3D_HOT static inline void writeSpanLiquid(uint16_t* crow, uint16_t* zrow, int sx0, int len,
                                           const uint8_t* map, const uint16_t* pal, int slot, int row,
                                           int32_t iz, int32_t step12,
                                           int32_t u16, int32_t v16, int32_t du16, int32_t dv16,
                                           const WaterMix& mix, int fade, uint32_t* gloss) {
    uint16_t* zd = zrow + sx0;
    uint16_t* cd = crow + sx0;
    pal += LIQ_MID;
    // Duenung: am Anfang und am Ende des Stuecks nachsehen, dazwischen geradlinig
    int32_t sw = 0, dsw = 0;
    if (fade > 0 && s_liq[slot].wave > 0.0f) {
        sw = swellAt(s_liqF->swell[slot], u16, v16) * fade;
        dsw = (swellAt(s_liqF->swell[slot], u16 + du16 * len, v16 + dv16 * len) * fade - sw) / len;
    }
    const uint32_t oU0 = (uint32_t)(int32_t)(s_liqF->offU[slot][0] * 65536.0f), oV0 = (uint32_t)(int32_t)(s_liqF->offV[slot][0] * 65536.0f);
    const uint32_t oU1 = (uint32_t)(int32_t)(s_liqF->offU[slot][1] * 65536.0f), oV1 = (uint32_t)(int32_t)(s_liqF->offV[slot][1] * 65536.0f);
    // Zweite Lage: Faktor 2,6 und etwas gedreht. Ueberlauf ist unschaedlich, gezaehlt wird modulo 256 Texel.
    uint32_t a = (uint32_t)u16 + oU0, b = (uint32_t)v16 + oV0;
    uint32_t c = (uint32_t)(((int64_t)u16 * 666 + (int64_t)v16 * 170) >> 8) + oU1;
    uint32_t d = (uint32_t)(((int64_t)v16 * 666 - (int64_t)u16 * 170) >> 8) + oV1;
    const uint32_t da = (uint32_t)du16, db = (uint32_t)dv16;
    const uint32_t dc = (uint32_t)(((int64_t)du16 * 666 + (int64_t)dv16 * 170) >> 8);
    const uint32_t dd = (uint32_t)(((int64_t)dv16 * 666 - (int64_t)du16 * 170) >> 8);
    // Benachbarte Bildpunkte lesen um Bruchteile eines Texels versetzt (geordnetes Muster 2 x 2). Das verwischt die
    // Texelkanten aus der Naehe fast wie eine echte Filterung und kostet nur eine Addition.
    static constexpr uint32_t DU[2][2] = {{0x4000, 0x8000}, {0xC000, 0x0000}};
    static constexpr uint32_t DV[2][2] = {{0x0000, 0xC000}, {0x8000, 0x4000}};
    const uint32_t* du = DU[row & 1];
    const uint32_t* dv = DV[row & 1];
    if (mix.maxDiff > 0 && len <= 32) {
        // Klares Wasser, der Normalfall: erst Muster und Grund holen, dann ohne Spruenge mischen (Vektorbefehle). Wie mixWater.
        int32_t idx[32], bg[32], al[32], fg[32];
        for (int i = 0; i < len; i++, a += da, b += db, c += dc, d += dd, sw += dsw) {
            const uint32_t ju = du[(sx0 + i) & 1], jv = dv[(sx0 + i) & 1];
            idx[i] = map[(((b + jv) >> 8) & 0xFF00u) | (((a + ju) >> 16) & 0xFFu)] +
                     map[(((d + ju) >> 8) & 0xFF00u) | (((c + jv) >> 16) & 0xFFu)] + (sw >> 12);
        }
        for (int i = 0; i < len; i++) {
            const int32_t k = std::min((iz + i * step12) >> 12, 65535), diff = k - (int32_t)zd[i], crest = idx[i] >> 1;
            fg[i] = pal[idx[i]]; bg[i] = cd[i]; al[i] = 32;
            if (diff <= 0 || diff >= mix.maxDiff) continue;
            const int deep = (int)(((uint32_t)diff * mix.sc) >> 16);
            if (deep * 24 < crest - mix.foam) { fg[i] = 0xFFFF; al[i] = 22; continue; }
            int32_t m = mix.base;
            m += ((32 - m) * (int32_t)s_waterAlpha[deep & 63]) >> 5;
            if (crest > 92) m += (crest - 92) >> 1;
            al[i] = m > 32 ? 32 : m;
            const int o = (idx[i] - 128) >> 4;
            if (o > 0 && deep > 3 && o < len - i && (int32_t)zd[i + o] < k) bg[i] = cd[i + o];
        }
        uint32_t* gd = gloss ? gloss + sx0 : nullptr;
        uint32_t tag[32];
#pragma GCC ivdep
        for (int i = 0; i < len; i++) {
            const int32_t z = zd[i], al0 = al[i], ar = al0 + (((32 - al0) * al0) >> 6);
            int32_t k = (iz + i * step12) >> 12;
            k = k > 65535 ? 65535 : k;
            const int32_t B = bg[i], F = fg[i];
            const int32_t r = (B >> 11) + ((((F >> 11) - (B >> 11)) * ar) >> 5), g = ((B >> 5) & 63) + (((((F >> 5) & 63) - ((B >> 5) & 63)) * al0) >> 5),
                          bl = (B & 31) + ((((F & 31) - (B & 31)) * al0) >> 5);
            const bool vis = k > z;
            cd[i] = (uint16_t)(vis ? ((r << 11) | (g << 5) | bl) : cd[i]);
            zd[i] = (uint16_t)(vis ? k : z);
            tag[i] = vis ? (((uint32_t)k << 16) | 0x8000u | (24u << 10) | (((uint32_t)((idx[i] - 128) >> 3) & 31u) << 5) | ((uint32_t)((idx[i] - 128) >> 2) & 31u)) : 0u;
        }
        if (gd) for (int i = 0; i < len; i++) gd[i] = tag[i] ? tag[i] : gd[i];
        return;
    }
    for (int i = 0; i < len; i++, iz += step12, a += da, b += db, c += dc, d += dd, sw += dsw) {
        int32_t k = iz >> 12;
        if (k > (int32_t)zd[i]) {
            if (k > 65535) k = 65535;
            const uint32_t ju = du[(sx0 + i) & 1], jv = dv[(sx0 + i) & 1];
            const int idx = map[(((b + jv) >> 8) & 0xFF00u) | (((a + ju) >> 16) & 0xFFu)] +
                            map[(((d + ju) >> 8) & 0xFF00u) | (((c + jv) >> 16) & 0xFFu)] + (sw >> 12);
            if (mix.maxDiff > 0) cd[i] = mixWater(cd + i, zd + i, len - i, k, pal[idx], mix, idx >> 1, (idx - 128) >> 4);
            else cd[i] = pal[idx];
            zd[i] = (uint16_t)k;
            // Glatt genug, um Ufer und Karts zu spiegeln; den Himmel hat die Farbtabelle schon. Bit-Aufbau: glossTag
            if (gloss) gloss[sx0 + i] = ((uint32_t)k << 16) | 0x8000u | (24u << 10) | (((uint32_t)((idx - 128) >> 3) & 31u) << 5) | ((uint32_t)((idx - 128) >> 2) & 31u);
        }
    }
}
#endif

#ifndef ESP_PLATFORM
#include "LuaRenderer3DFx.h"
// Liegt gleich ein deckendes Fenster ueber dem Bild (Spieltor), gilt die Flaeche dahinter als schon ganz vorn belegt:
// Dreiecke, Himmel und Bilder dort fallen durch die Tiefenpruefung. Gilt fuer ein Bild, Anteile 0..1.
static float s_cover[4] = {};
static bool  s_coverOn  = false;
#include "LuaRenderer3DAtmo.h"
#ifdef R3D_GPU
static bool     s_gpuWanted = false;          // r3d.gpu(true)
static bool     s_gpuFrame  = false;          // dieses Bild fuellt die Grafikeinheit
static R3dGpu::Times s_gpuTimes = {};
#else
static constexpr bool s_gpuFrame = false;
#endif
#else
static constexpr bool isHdSurface(uint8_t) { return false; }
#endif

// Texturstufe fuer ein Spannenstueck: Wie viele Texel liegen in seiner Mitte unter einem Pixel? Waagerechte und
// senkrechte Dichte werden geometrisch gemittelt, damit flach gesehene Boeden nicht zu frueh verwaschen.
static inline int pickMip(float uzS, float vzS, float izS, float off,
                          float duzdx, float dvzdx, float dizdx, float duzdy, float dvzdy, float dizdy, float texSz = (float)TEX_SZ) {
    const float iz = izS + off * dizdx;
    if (iz < 0.25f) return 0;
    const float inv = texSz / iz;
    const float u = (uzS + off * duzdx) / iz, v = (vzS + off * dvzdx) / iz;
    const float ux = (duzdx - u * dizdx) * inv, vx = (dvzdx - v * dizdx) * inv;
    const float uy = (duzdy - u * dizdy) * inv, vy = (dvzdy - v * dizdy) * inv;
    float d = (ux * ux + vx * vx) * (uy * uy + vy * vy);   // vierte Potenz der gemittelten Dichte
    int mip = 0;
    while (d > 4.0f && mip < TEX_MIPS - 1) { d *= 1.0f / 16.0f; mip++; }
    return mip;
}

R3D_HOT static inline void rasterTriBand(const Tri2D& tr, uint16_t* bandC, uint16_t* bandZ,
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

#ifndef ESP_PLATFORM
    const bool fineLiq = hasTex && s_liqFine && s_liqF && s_liq[tr.texId - 1].kind != LIQ_NONE;
    const bool tiltLiq = fineLiq && s_liq[tr.texId - 1].kind != LIQ_LAVA;
#else
    constexpr bool fineLiq = false;
#endif
#ifndef ESP_PLATFORM
    const bool hd = hasTex && !fineLiq && isHdSurface(tr.texId);
    const Surface& surf = s_surf[hd ? tr.texId - 1 : 0];
    HdSpan hds = {};
    bool wetTri = false;
    if (hd) {
        static const int FOG[5] = { 16, 20, 24, 28, 32 };
        hds.lx = tr.lightU; hds.ly = tr.lightV; hds.fog = FOG[sIdx]; hds.gloss = tr.floor ? surf.gloss : 0;
        wetTri = tr.floor && (surf.gloss > 0 || surfaceWetness(surf) > 0.0f);
        hds.tag = fxGlossOn();
        hds.ripple = (wetTri && s_rippleOn) ? s_ripple : nullptr;
    }
    const bool glossWater = tiltLiq && fxGlossOn();
    const bool shadowOn = hd && atmoOn() && s_atmo.shadow > 0.02f && s_cloudMap[1];
#else
    constexpr bool hd = false;
#endif
    const bool  clearWater = isClearWater(tr.texId) && hasTex && tr.col > 0;
    const float waterH = clearWater ? (float)tr.col / 128.0f : 0.0f;
    const Liquid& waterLiq = s_liq[clearWater ? tr.texId - 1 : 0];

    const float duz02 = tr.duz02, dvz02 = tr.dvz02;
    float uzA = tr.uz0 + dy0 * duz02;
    float vzA = tr.vz0 + dy0 * dvz02;
    const float duzdx = tr.duzdx, dvzdx = tr.dvzdx, dizdx = tr.dizdx;
    const uint16_t col = tr.col;
    // Aenderung je Bildzeile bei festem x, fuer die Wahl der Texturstufe
    const float duzdy = duz02 - tr.dx02 * duzdx, dvzdy = dvz02 - tr.dx02 * dvzdx, dizdy = tr.dz02 - tr.dx02 * dizdx;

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

#ifndef ESP_PLATFORM
            if (tr.glass) {
                writeSpanGlass(crow, zrow, ix0, ix1 - ix0 + 1, rw, iz12_ix0, step12, tr);
            } else
#endif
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
#ifndef ESP_PLATFORM
                const float texSq = fineLiq ? (float)LIQ_SZ : (hd ? (float)HD_SZ : (float)TEX_SZ);
#else
                const float texSq = (float)TEX_SZ;
#endif
                const float texLim = hd ? 32000.0f : 4096.0f;       // groesste Texelzahl, die in 16.16 passt
                const float texWf = sprRgb ? (float)sprPw : texSq;
                const float texHf = sprRgb ? (float)sprPh : texSq;
                // Lineare Texturschritte ueber die ganze Zeile sparen die Division je Block, verbiegen aber das
                // Muster. Erlaubt sind sie nur, solange der Fehler klein bleibt: Er waechst mit der Zahl der
                // Texel in der Zeile und mit dem Tiefenunterschied. Entfernung allein ist kein Freibrief, auch
                // eine ferne Wand laeuft ueber viele Texel in die Tiefe.
                bool useAffine = false;
                int32_t affU0 = 0, affV0 = 0, affDu = 0, affDv = 0;
                const float izE = izIx0 + (float)spanW * dizdx;
                const float izLo = (izIx0 < izE) ? izIx0 : izE;
                const float izDiff = fabsf(izE - izIx0);
                if (!sprRgb && izLo > 0.25f && izDiff <= izLo * 0.25f) {
                    const float inv0 = texSq / izIx0, invE = texSq / izE;
                    const float spanF = (float)spanW;
                    const float u0 = clampRangeF(uzS * inv0, -texLim, texLim);
                    const float v0 = clampRangeF(vzS * inv0, -texLim, texLim);
                    const float du = clampRangeF((uzS + spanF * duzdx) * invE, -texLim, texLim) - u0;
                    const float dv = clampRangeF((vzS + spanF * dvzdx) * invE, -texLim, texLim) - v0;
                    useAffine = (fabsf(du) + fabsf(dv)) * izDiff <= AFFINE_MAX_ERR * izLo;
                    if (useAffine) {
                        affU0 = (int32_t)(u0 * 65536.0f);
                        affV0 = (int32_t)(v0 * 65536.0f);
                        if (spanW > 0) {
                            const float invS = 65536.0f / spanF;
                            affDu = (int32_t)(du * invS);
                            affDv = (int32_t)(dv * invS);
                        }
                    }
                }

#ifndef ESP_PLATFORM
                // Weltposition an einer Stelle der Zeile, fuer Flecken und Naesse des Belags
                const float rowY = hd ? (s_jobHalfHR - ((float)y + 0.5f)) / s_jobFovRY : 0.0f;
                int groundAtX = -1;
                float groundMac = 32.0f, groundWet = 0.0f;
                const auto ground = [&](int px) {
                    const float z = Z_SCALE / fmaxf(izIx0 + (float)(px - ix0) * dizdx, 40.0f), X = ((float)px + 0.5f - s_jobHalfWR) / s_jobFovRX;
                    const float wx = s_camX + z * (s_fx + X * s_rx + rowY * s_ux), wy = s_camY + z * (s_fy + X * s_ry + rowY * s_uy);
                    const float wz = s_camZ + z * (s_fz + X * s_rz + rowY * s_uz);
                    const float lift = tr.floor ? 0.0f : wy;
                    groundMac = 32.0f + (groundAt(s_groundMacro, wx + lift, wz + lift * 0.6f) - 128.0f) * (tr.floor ? 0.042f : 0.018f);
                    if (tr.floor && shadowOn) groundMac -= cloudShadowAt(wx, wz) * 9.0f;
                    groundWet = wetTri ? surfaceWetAt(surf, wx, wz) : 0.0f;
                    groundAtX = px;
                };
#endif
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

                    const uint8_t*  texIdxL = texIdx;
                    const uint16_t* palL    = pal;
#ifndef ESP_PLATFORM
                    const uint8_t* liqMap = nullptr;
                    int liqFade = 0;
                    if (fineLiq) {
                        const int mip = pickMip(uzS, vzS, izIx0, (float)(offX + (len >> 1)), duzdx, dvzdx, dizdx,
                                                duzdy, dvzdy, dizdy, (float)LIQ_SZ);
                        static const uint8_t FADE[LIQ_MIPS] = { 16, 16, 13, 8, 3 };      // in der Ferne wird die Duenung ruhig
                        liqFade = tiltLiq ? FADE[mip] : 0;
                        liqMap = tiltLiq ? s_liqF->tilt[mip] : s_liqF->web[mip];
                        // Farbzeile: offenes Wasser nach Blickwinkel, sonst nach Entfernung (Netz verblasst zur Mischfarbe)
                        palL = s_liqF->pal[tr.texId - 1][tiltLiq ? s_liqF->row[y & 2047] : mip];
                    } else if (hd) {
                        hds.mip = pickMip(uzS, vzS, izIx0, (float)(offX + (len >> 1)), duzdx, dvzdx, dizdx,
                                          duzdy, dvzdy, dizdy, (float)HD_SZ);
                        hds.tex = surf.tex + HD_OFF[hds.mip];
                    } else
#endif
                    if (TEX_MIPS > 1 && hasTex) {
                        const int mip = pickMip(uzS, vzS, izIx0, (float)(offX + (len >> 1)),
                                                duzdx, dvzdx, dizdx, duzdy, dvzdy, dizdy);
                        texIdxL += mip * MAX_TEX * TEX_PIXELS;
                        palL    += mip * MAX_TEX * SHADE_LEVELS * MAX_PAL_COLORS;
                    }

                    int curX = sx0;
                    int rem = len;
                    // Steil in die Tiefe laufende Waende aendern schon innerhalb eines Blocks merklich ihre Tiefe
                    const int32_t blkDiff = sMax - sMin;
                    const int subMax = (blkDiff * 3 > sMin) ? 8 : ((sprRgb || blkDiff * (hd ? 24 : 10) > sMin) ? 16 : 32);
                    while (rem > 0) {
                        const int subLen = (rem > subMax) ? subMax : rem;
                        const int subOffX = curX - ix0;
                        const int32_t izSub = iz12_ix0 + subOffX * step12;
#ifndef ESP_PLATFORM
                        // Ganz verdecktes Stueck: vor der teuren Rechnung fuer Muster und Flecken aussortieren
                        if ((hd || fineLiq) && !fullPass) {
                            const uint16_t* zt = zrow + curX;
                            int32_t vis = 0, zMin = 65535;
                            for (int i = 0; i < subLen; i++) {
                                const int32_t z = zt[i];
                                vis |= z - ((izSub + i * step12) >> 12);                                                // negativ: hier sichtbar
                                zMin = z < zMin ? z : zMin;
                            }
                            if (vis >= 0) {
                                if (subLen == bxEnd - bx + 1 && zMin > (int32_t)hiMin[blk]) hiMin[blk] = (uint16_t)zMin;  // von vielen Flaechen gemeinsam bedeckt
                                hasPrevEnd = false; curX += subLen; rem -= subLen; continue;
                            }
                        }
#endif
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
                                uTex0 = clampRangeF((uzS + off0F * duzdx) * invU0, -texLim, texLim);
                                vTex0 = clampRangeF((vzS + off0F * dvzdx) * invV0, -texLim, texLim);
                            }
                            u16 = (int32_t)(uTex0 * 65536.0f);
                            v16 = (int32_t)(vTex0 * 65536.0f);
                            if (subLen > 1) {
                                const float fl = (float)subLen;
                                const float off1F = (float)(subOffX + subLen);
                                const float iz1 = izIx0 + off1F * dizdx;
                                const float invU1 = (iz1 > 0.25f) ? (texWf / iz1) : (texWf / 0.25f);
                                const float invV1 = (iz1 > 0.25f) ? (texHf / iz1) : (texHf / 0.25f);
                                const float uTex1 = clampRangeF((uzS + off1F * duzdx) * invU1, -texLim, texLim);
                                const float vTex1 = clampRangeF((vzS + off1F * dvzdx) * invV1, -texLim, texLim);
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
                                         u16, v16, du16, dv16, fullPass, noClamp
#ifndef ESP_PLATFORM
                                         , tr.lum
#endif
                                         );
#ifndef ESP_PLATFORM
                        } else if (hd) {
                            if (groundAtX != curX) ground(curX);
                            hds.mac = (int32_t)(groundMac * 65536.0f); hds.wet = (int32_t)(groundWet * 65536.0f);
                            ground(curX + subLen);
                            hds.dmac = ((int32_t)(groundMac * 65536.0f) - hds.mac) / subLen;
                            hds.dwet = ((int32_t)(groundWet * 65536.0f) - hds.wet) / subLen;
                            writeSpanHd(crow, zrow, hds.tag ? s_fxGloss.data() + (size_t)y * rw : nullptr, y, curX, subLen, hds,
                                        izSub, step12, u16, v16, du16, dv16);
                        } else if (fineLiq) {
                            writeSpanLiquid(crow, zrow, curX, subLen, liqMap, palL, tr.texId - 1, y, izSub, step12,
                                            u16, v16, du16, dv16,
                                            clearWater ? waterMix(waterH, izSub >> 12, waterLiq) : WaterMix(), liqFade,
                                            glossWater ? s_fxGloss.data() + (size_t)y * rw : nullptr);
                            if (glossWater) s_fxAnyGloss.store(true, std::memory_order_relaxed);
#endif
                        } else if (clearWater) {
                            writeSpanWater(crow, zrow, curX, subLen, texIdxL, palL, izSub, step12, u16, v16, du16, dv16,
                                           waterMix(waterH, izSub >> 12, waterLiq));
                        } else {
                            writeSpanTex(crow, zrow, curX, subLen, texIdxL, palL, izSub, step12,
                                         u16, v16, du16, dv16, fullPass, noClamp);
                        }
                        curX += subLen;
                        rem -= subLen;
                    }

                    if (sMax > (int32_t)hiMax[blk]) hiMax[blk] = (uint16_t)sMax;
                    if (sx0 == bx && sx1 == bxEnd && sMin > (int32_t)hiMin[blk]) hiMin[blk] = (uint16_t)sMin;
                }
            }
#ifndef ESP_PLATFORM
            if (tr.coat) {
                const float cu = tr.cu0 + ((float)y + 0.5f - tr.y0) * tr.dcu02 + dxS * tr.dcudx, cv = tr.cv0 + ((float)y + 0.5f - tr.y0) * tr.dcv02 + dxS * tr.dcvdx;
                writeSpanCoat(crow, zrow, ix0, ix1 - ix0 + 1, iz12_ix0, step12, (int32_t)(cu * 65536.0f), (int32_t)(cv * 65536.0f),
                              (int32_t)(tr.dcudx * 65536.0f), (int32_t)(tr.dcvdx * 65536.0f));
            }
#endif
        }

        xA16 += dx02_16;
        xB16 += stepB16;
        izA  += tr.dz02;
        uzA  += duz02;
        vzA  += dvz02;
    }
}

#ifndef ESP_PLATFORM

void setCover(float x0, float y0, float x1, float y1) {
    s_cover[0] = x0; s_cover[1] = y0; s_cover[2] = x1; s_cover[3] = y1;
    s_coverOn  = x1 > x0 && y1 > y0;
}

static void coverBand(uint16_t* bandZ, uint16_t* rowMinZ, uint16_t* rowMaxZ, int nBlk, int rw, int rh, int by0, int bh) {
    const int x0 = std::max(0, (int)(s_cover[0] * rw)), x1 = std::min(rw, (int)(s_cover[2] * rw));
    const int y0 = std::max(by0, (int)(s_cover[1] * rh)), y1 = std::min(by0 + bh, (int)(s_cover[3] * rh));
    if (x1 <= x0) return;
    for (int y = y0; y < y1; y++) {
        memset(bandZ + (size_t)(y - by0) * rw + x0, 0xFF, (size_t)(x1 - x0) * sizeof(uint16_t));
        for (int b = x0 >> 5; b <= (x1 - 1) >> 5; b++) {
            const size_t i = (size_t)(y - by0) * nBlk + b;
            rowMaxZ[i] = 0xFFFF;
            if (x0 <= b << 5 && x1 >= std::min(rw, (b + 1) << 5)) rowMinZ[i] = 0xFFFF;
        }
    }
}
#endif

R3D_HOT static void processBand(int bandIdx, int workerId) {
    uint16_t* fb    = s_jobFb;
    const int rw = s_rw, rh = s_rh, bandH = s_bandH;
    const int by0 = bandIdx * bandH;
    const int bh  = (by0 + bandH <= rh) ? bandH : (rh - by0);
    if (bh <= 0) return;
    const int by1 = by0 + bh - 1;
    const int pix = rw * bh;

    uint16_t* bandC = s_jobDirectSram ? (fb + by0 * rw) : s_bandC[workerId];
    uint16_t* bandZ = s_bandZ[workerId];
#ifndef ESP_PLATFORM
    if (s_fxFrame) bandZ = s_fxZ.data() + (size_t)by0 * rw;       // Nachbearbeitung braucht die Tiefe des ganzen Bildes
#endif
    uint16_t* rowMinZ = s_rowMinZ[workerId];
    uint16_t* rowMaxZ = s_rowMaxZ[workerId];
    const int nBlk = (rw + 31) >> 5;
    const bool cbStagger = (s_jobExpandMode == 2);

    const uint32_t tR0 = (workerId == 0) ? micros() : 0;
    p4_zero128(bandZ, (size_t)pix * sizeof(uint16_t));
    memset(rowMinZ, 0, (size_t)bh * (size_t)nBlk * sizeof(uint16_t));
    memset(rowMaxZ, 0, (size_t)bh * (size_t)nBlk * sizeof(uint16_t));
#ifndef ESP_PLATFORM
    if (s_coverOn && !s_onlyMeshes) coverBand(bandZ, rowMinZ, rowMaxZ, nBlk, rw, rh, by0, bh);
#endif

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
#ifndef ESP_PLATFORM
    const bool domeSky = usePano && s_dome.on && !cbStagger;
#endif

    for (int ly = 0; ly < bh; ly++) {
        const int y = by0 + ly;
        uint16_t* crow = bandC + ly * rw;
        const uint16_t* zrow = bandZ + ly * rw;
        const uint16_t* hiMin = rowMinZ + ly * nBlk;
        const uint16_t* hiMax = rowMaxZ + ly * nBlk;

#ifndef ESP_PLATFORM
        if (domeSky) { domeSkyRow(y, rw, crow, zrow, hiMin, nBlk); continue; }
#endif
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
#ifndef ESP_PLATFORM
    if (s_atmoInBand) atmoRows(by0, by0 + bh);
#endif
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

R3D_HOT static inline void drawPreparedSprite3DToBand(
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
            const int sx0 = bx0 + (int)floorf((float)fx0 * sp.scaleX);
            const int sx1 = bx0 + (int)ceilf((float)fx1 * sp.scaleX);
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

R3D_HOT static inline void drawSprite2DToBand(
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

R3D_HOT static inline void drawTextToBand(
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

R3D_HOT static inline void drawLineToBand(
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

R3D_HOT static void processBandUnified(int bandIdx, int workerId, int& ping) {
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
            case OvKind::Mask:
                GameUiKit::blendMask(outBand, outW, outY0, outY0 + outBh, cmd.x, cmd.y, cmd.w, cmd.h,
                                     (const uint8_t*)cmd.ptr0, cmd.col, cmd.alpha);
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
    if (s_dmaHdl[workerId] && s_outBandInternal && !dmaPaused() &&
        (((uintptr_t)dstFb & 63u) == 0u) && ((bandBytes & 63u) == 0u)) {
        esp_cache_msync(outBand, bandBytes, ESP_CACHE_MSYNC_FLAG_DIR_C2M | ESP_CACHE_MSYNC_FLAG_TYPE_DATA);
        s_dmaBusy[workerId][ping].store(true, std::memory_order_release);
        if (esp_async_memcpy(s_dmaHdl[workerId], dstFb, outBand, bandBytes, dmaDoneCb, (void*)&s_dmaBusy[workerId][ping]) == ESP_OK) {
            ping ^= 1;
        } else {
            s_dmaBusy[workerId][ping].store(false, std::memory_order_relaxed);
            s_dmaPauseUntil.store((millis() + DMA_RETRY_MS) | 1u, std::memory_order_relaxed);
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
                              float rotDeg = 0.0f, float wide = 1.0f);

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
    vTaskSuspend(nullptr); // reapWorker() loescht den Task und gibt seinen Stapel frei
}

//! Raeumt den beendeten Worker ab. false, solange er noch laeuft.
static bool reapWorker() {
    if (!s_workerTask) return true;
    if (!s_workerStop || eTaskGetState(s_workerTask) != eSuspended) return false;
    vTaskDeleteWithCaps(s_workerTask);
    s_workerTask = nullptr;
    return true;
}

//! Der Stapel des Workers muss in L2-SRAM oder PSRAM liegen: Die Fuellmuster der PIE-Befehle und die beim
//! Taskwechsel gesicherten PIE-Register stehen darauf, und der LP-Speicher kann keine 128-Bit-Zugriffe
//! (siehe r3dRejectNonL2). xTaskCreate() nimmt bei knappem L2-SRAM auch LP-Speicher; MALLOC_CAP_DMA
//! schliesst ihn aus. Ohne Worker zeichnet ein Kern allein.
static void ensureWorker() {
    if (s_workerTask && (!s_workerStop || !reapWorker())) return;
    if (!s_doneSem) {
        s_doneSem = xSemaphoreCreateBinary();
    }
    s_workerStop = false;
    static const UBaseType_t stackCaps[] = {
        MALLOC_CAP_INTERNAL | MALLOC_CAP_DMA | MALLOC_CAP_8BIT,
        MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT,
    };
    for (const UBaseType_t caps : stackCaps) {
        if (xTaskCreatePinnedToCoreWithCaps(r3dWorkerTask, "r3d_worker", 8192, nullptr, 1, &s_workerTask, 0, caps) == pdPASS) return;
        s_workerTask = nullptr;
    }
}
#else
static void (*s_fxRows)(int y0, int y1) = nullptr;     // laufender Schritt der Nachbearbeitung
static void fxWork() {
    while (true) {
        const int y = s_nextBand.fetch_add(1, std::memory_order_acq_rel) * FX_ROWS;
        if (y >= s_fxJob.h) break;
        s_fxRows(y, (y + FX_ROWS < s_fxJob.h) ? y + FX_ROWS : s_fxJob.h);
    }
}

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
        } else if (s_jobPhase == 5) {
            kartWork();
        } else if (s_jobPhase == 4) {
            fxWork();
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

#ifdef R3D_GPU
static void lifeClear();
#endif
void clear() {
    waitPipelineIdle(); // laufendes Pipeline-Bild darf nicht auf geaenderte Daten treffen
    ensureQuads();
    ensureTexAtlas();
#ifdef R3D_GPU
    lifeClear();
#endif
    s_quadCnt    = 0;
    s_dynCnt     = 0;
    s_kartInst.clear();
    s_triCnt     = 0;
    s_buildFlags = 0;
    s_viewGroup  = 1;
    s_propCnt    = 0;
    s_visPropCnt = 0;
    s_gridReady  = false;
    s_gridRefCnt = 0;
    s_globalCnt  = 0;
    s_fogStart  = 9.0f;
    s_fogSlope  = 1.9f;
    s_fogMin    = 186;
    s_skyPano        = nullptr;
#ifndef ESP_PLATFORM
    s_dome.on = false;
    clearAtmo();
    s_panes.clear();
#endif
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
#ifndef ESP_PLATFORM
    s_dome.on = false;                 // setSkyDome schaltet sie nach dem Panorama wieder ein
#endif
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
        while (!reapWorker() && (int32_t)(millis() - dl) < 0) delay(2);
    }
    if (s_doneSem && !s_workerTask) {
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
    s_buildFlags = 0;
    s_viewGroup  = 1;
    clearMeshes();
#ifndef ESP_PLATFORM
#ifdef R3D_GPU
    R3dGpu::imageChanged(nullptr);
#endif
    surfacesRelease();
    s_fxZ = {}; s_fxGloss = {}; s_fxAo = {}; s_fxAoTmp = {}; s_fxHalf = {}; s_fxQuarter = {};
#endif
    s_sunStrength = 0.0f;
    if (s_meshV)     { r3dFree(s_meshV);     s_meshV = nullptr; }
    if (s_meshF)     { r3dFree(s_meshF);     s_meshF = nullptr; }
    if (s_meshUv)    { r3dFree(s_meshUv);    s_meshUv = nullptr; }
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
    for (int i = 0; i < MAX_TEX; i++) s_liq[i] = Liquid{};
#ifndef ESP_PLATFORM
    if (s_liqF)      { r3dFree(s_liqF);      s_liqF = nullptr; }
#endif
    if (s_texPal)    { r3dFree(s_texPal);    s_texPal = nullptr; }
    for (int k = 0; k < MAX_WORKERS; k++) {
        if (s_bandC[k])      { r3dFree(s_bandC[k]);      s_bandC[k] = nullptr; }
        if (s_bandZ[k])      { r3dFree(s_bandZ[k]);      s_bandZ[k] = nullptr; }
        if (s_expandLine[k]) { r3dFree(s_expandLine[k]); s_expandLine[k] = nullptr; }
    }
    if (s_zbufHalf)  { r3dFree(s_zbufHalf);  s_zbufHalf = nullptr; }
    freeFastRam();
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
    uint16_t base[TEX_PIXELS];   // Stufe 0, aus der alle groeberen Stufen gemittelt werden
    uint16_t uCol[TEX_PIXELS];
    uint16_t uCnt[TEX_PIXELS];
};

static void buildPalettedLevel(int slot, int mip, TexBuildWork* w) {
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

    const int page = mip * MAX_TEX + slot - 1;
    uint8_t* dstIdx = s_texIdx + page * TEX_PIXELS;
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
        uint16_t* dstPal = s_texPal + ((page * SHADE_LEVELS + lvl) * MAX_PAL_COLORS);
        const uint8_t sVal = (uint8_t)(lvl + 3); // 3..7
        for (int pi = 0; pi < palCnt; pi++) {
            dstPal[pi] = fastShadeTex565(pal[pi], sVal);
        }
        for (int pi = palCnt; pi < MAX_PAL_COLORS; pi++) dstPal[pi] = 0;
    }
}

// Legt die Textur aus w->tmp samt aller Fernstufen an. Jede Stufe bleibt 32x32 gross (Bloecke gleicher
// Farbe), dadurch ist die innere Schleife des Rasterizers fuer alle Stufen dieselbe.
static uint32_t s_trackTex = 0;              // Texturplaetze, die die Strecke benutzt (finalize)
static uint32_t s_texRev = 0;                // zaehlt neu gebaute Texturen, fuer die Grafikeinheit

static void buildPalettedTex(int slot, TexBuildWork* w) {
    if (!w) return;
    s_texRev++;
    if (slot >= 1 && slot <= MAX_TEX) {
        uint32_t r = 0, g = 0, b = 0;
        for (int i = 0; i < TEX_PIXELS; i++) { const uint16_t c = w->tmp[i]; r += c >> 11; g += (c >> 5) & 63; b += c & 31; }
        s_texAvg[slot - 1] = (uint16_t)(((r / TEX_PIXELS) << 11) | ((g / TEX_PIXELS) << 5) | (b / TEX_PIXELS));
    }
    buildPalettedLevel(slot, 0, w);
    if (TEX_MIPS <= 1) return;
    memcpy(w->base, w->tmp, sizeof(w->base));
    for (int mip = 1; mip < TEX_MIPS; mip++) {
        const int n = 1 << mip;
        for (int by = 0; by < TEX_SZ; by += n) {
            for (int bx = 0; bx < TEX_SZ; bx += n) {
                int r = 0, g = 0, b = 0;
                for (int y = by; y < by + n; y++) {
                    for (int x = bx; x < bx + n; x++) {
                        const uint16_t c = w->base[y * TEX_SZ + x];
                        r += c >> 11; g += (c >> 5) & 63; b += c & 31;
                    }
                }
                const int half = n * n / 2, cnt = n * n;
                const uint16_t avg = (uint16_t)((((r + half) / cnt) << 11) | (((g + half) / cnt) << 5) | ((b + half) / cnt));
                for (int y = by; y < by + n; y++) {
                    for (int x = bx; x < bx + n; x++) w->tmp[y * TEX_SZ + x] = avg;
                }
            }
        }
        buildPalettedLevel(slot, mip, w);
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

    s_liq[slot - 1] = Liquid{};
#ifndef ESP_PLATFORM
    s_surf[slot - 1].kind = SURF_NONE;
#endif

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
                    const int band = (y - cx) & 15;   // Spitze zeigt zur Bildoberkante = Fahrtrichtung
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
                const bool bar = ((y - (cx >> 1)) & 7) < 2;
                p = (x <= 1 || x >= 30) ? colB : (bar ? mid : colA);
            } else { // checker
                p = (((x >> 3) ^ (y >> 3)) & 1) ? colB : colA;
            }

            tmp[y * TEX_SZ + x] = p;
        }
    }
    buildPalettedTex(slot, work);
#ifndef ESP_PLATFORM
    memcpy(s_surfSrc[slot - 1], work->base, sizeof(s_surfSrc[0]));
#endif
    r3dFree(work);
}

bool setTexFromPng(int slot, const DecodedPng& png) {
    waitPipelineIdle(); // laufendes Pipeline-Bild darf nicht auf geaenderte Daten treffen
    if (slot < 1 || slot > MAX_TEX || !png.rgb || png.w <= 0 || png.h <= 0) return false;
    ensureTexAtlas();
    if (!s_texIdx || !s_texPal) return false;
    TexBuildWork* work = (TexBuildWork*)r3dAllocPsram(sizeof(TexBuildWork));
    if (!work) return false;
    s_liq[slot - 1] = Liquid{};
#ifndef ESP_PLATFORM
    s_surf[slot - 1].kind = SURF_NONE;
#endif
    for (int y = 0; y < TEX_SZ; y++) {
        const int sy = (y * png.h) / TEX_SZ;
        for (int x = 0; x < TEX_SZ; x++) {
            const int sx = (x * png.w) / TEX_SZ;
            work->tmp[y * TEX_SZ + x] = png.rgb[sy * png.w + sx];
        }
    }
    buildPalettedTex(slot, work);
#ifndef ESP_PLATFORM
    memcpy(s_surfSrc[slot - 1], work->base, sizeof(s_surfSrc[0]));
#endif
    r3dFree(work);
    s_texMask |= (1u << (slot - 1));
    return true;
}


// ===== Wasser und Lava =====

// Kachelbares Wellenfeld aus Schwingungen mit ganzen Wellenzahlen. Rueckgabe je Punkt: Hoehe, dazu die Neigungen.
struct LiqWave { int kx, kz; float amp, phase; };
static float liqField(const LiqWave* w, int n, float u, float v, float* sx, float* sz) {
    float h = 0.0f, gx = 0.0f, gz = 0.0f;
    for (int i = 0; i < n; i++) {
        const float p = 6.2831853f * (w[i].kx * u + w[i].kz * v) + w[i].phase;
        const float s = sinf(p) * w[i].amp, c = cosf(p) * w[i].amp;
        h += s; gx += c * w[i].kx; gz += c * w[i].kz;
    }
    if (sx) *sx = gx;
    if (sz) *sz = gz;
    return h;
}

static inline void rgbOf(uint16_t c, float* o) {
    o[0] = (float)((c >> 11) & 31) / 31.0f; o[1] = (float)((c >> 5) & 63) / 63.0f; o[2] = (float)(c & 31) / 31.0f;
}
static inline uint16_t packRgb(float r, float g, float b) {
    return (uint16_t)(((int)(clampRangeF(r, 0.0f, 1.0f) * 31.0f + 0.5f) << 11) |
                      ((int)(clampRangeF(g, 0.0f, 1.0f) * 63.0f + 0.5f) << 5) | (int)(clampRangeF(b, 0.0f, 1.0f) * 31.0f + 0.5f));
}

// Farbe der Lava. d = Abstand zur Mitte zwischen den Wellen: 0 = mitten auf einer Linie, 1 = weit weg.
static void liqWebColor(const Liquid& q, float d, float* o) {
    float deep[3], light[3];
    rgbOf(q.deep, deep); rgbOf(q.light, light);
    // dunkle Kruste -> dunkelrot -> Glut -> fast weiss in der Mitte der Risse
    static const float stop[5] = { 0.0f, 0.13f, 0.30f, 0.55f, 1.0f };
    const float c[5][3] = { { 1.0f, 0.95f, 0.62f }, { light[0], light[1], light[2] }, { 0.93f, 0.30f, 0.05f },
                            { 0.52f, 0.10f, 0.05f }, { deep[0], deep[1], deep[2] } };
    int k = 0;
    while (k < 3 && d > stop[k + 1]) k++;
    const float t = clampRangeF((d - stop[k]) / (stop[k + 1] - stop[k]), 0.0f, 1.0f);
    for (int i = 0; i < 3; i++) o[i] = c[k][i] + (c[k + 1][i] - c[k][i]) * t;
}

// Einfaches Wasser. h = Hoehe der kleinen Wellen, -1 (Tal) .. 1 (Kamm)
static void liqCrestColor(const Liquid& q, float h, float* o) {
    float deep[3], light[3];
    rgbOf(q.deep, deep); rgbOf(q.light, light);
    const float s = clampRangeF((h + 1.0f) * 0.5f, 0.0f, 1.0f), body = 0.18f + 0.62f * s * s * (3.0f - 2.0f * s);
    const float top = clampRangeF((h - 0.62f) * 3.2f, 0.0f, 0.75f);
    for (int i = 0; i < 3; i++) {
        const float base = deep[i] + (light[i] - deep[i]) * body;
        o[i] = base + ((light[i] * 0.3f + 0.70f) - base) * top;
    }
}

static void liqBuildLow(int slot) {
    const Liquid& q = s_liq[slot];
    const bool lava = q.kind == LIQ_LAVA;
    if (!s_liqLowReady) {
        static const LiqWave W[2][6] = {
            { { 1, 1, 1.0f, 0.4f }, { -1, 2, 0.9f, 2.1f }, { 2, 0, 0.7f, 4.0f }, { 2, -1, 0.6f, 1.2f }, { 1, -3, 0.45f, 5.1f }, { 3, 2, 0.35f, 0.9f } },
            { { 1, 2, 0.8f, 0.4f }, { 1, 3, 1.0f, 2.1f }, { 0, 3, 0.7f, 4.0f }, { 2, 3, 0.7f, 1.2f }, { 1, 5, 0.45f, 5.1f }, { 2, 6, 0.35f, 0.9f } } };
        for (int m = 0; m < 2; m++)
            for (int y = 0; y < TEX_SZ; y++)
                for (int x = 0; x < TEX_SZ; x++) {
                    const float h = liqField(W[m], 6, (float)x / TEX_SZ, (float)y / TEX_SZ, nullptr, nullptr);
                    s_liqWaveLow[m][y * TEX_SZ + x] = (uint8_t)clampRangeF(64.0f + h * (m ? 24.0f : 26.0f), 0.0f, 127.0f);
                }
        s_liqLowReady = true;
    }
    float avg[3] = {}, c[64][3];
    for (int i = 0; i < 64; i++) {
        if (lava) liqWebColor(q, clampRangeF(fabsf((float)i - 31.5f) / 20.0f, 0.0f, 1.0f), c[i]);
        else      liqCrestColor(q, ((float)i - 31.5f) / 20.0f, c[i]);
        const float w = expf(-(i - 31.5f) * (i - 31.5f) / 220.0f);   // so haeufig kommt diese Stufe etwa vor
        for (int k = 0; k < 3; k++) avg[k] += c[i][k] * w / 26.3f;
    }
    s_texAvg[slot] = packRgb(avg[0], avg[1], avg[2]);
    for (int mip = 0; mip < TEX_MIPS; mip++) {
        const float f = (float)mip / 4.0f;                           // in der Ferne verschwimmt das Muster zur Mischfarbe
        for (int lvl = 0; lvl < SHADE_LEVELS; lvl++) {
            static const float LIGHT[SHADE_LEVELS] = { 0.74f, 0.87f, 1.0f, 1.12f, 1.26f };      // Wasser: Stufe = Neigung der Welle
            uint16_t* dst = s_texPal + (((mip * MAX_TEX + slot) * SHADE_LEVELS + lvl) * MAX_PAL_COLORS);
            for (int i = 0; i < 64; i++) {
                const float g = lava ? 1.0f : LIGHT[lvl];
                dst[i] = packRgb((c[i][0] + (avg[0] - c[i][0]) * f) * g, (c[i][1] + (avg[1] - c[i][1]) * f) * g, (c[i][2] + (avg[2] - c[i][2]) * f) * g);
            }
        }
    }
}

#ifndef ESP_PLATFORM
static void liqBuildMips(uint8_t (*m)[LIQ_MAP]) {
    for (int l = 1; l < LIQ_MIPS; l++) {        // jede Stufe bleibt 256x256: gleiche Adressrechnung fuer alle
        const int n = 1 << l, h = n >> 1;
        for (int y = 0; y < LIQ_SZ; y += n) {
            const uint8_t* s0 = m[l - 1] + y * LIQ_SZ; const uint8_t* s1 = s0 + h * LIQ_SZ;
            uint8_t* d = m[l] + y * LIQ_SZ;
            for (int x = 0; x < LIQ_SZ; x += n) memset(d + x, (s0[x] + s0[x + h] + s1[x] + s1[x + h] + 2) >> 2, (size_t)n);
            for (int k = 1; k < n; k++) memcpy(d + k * LIQ_SZ, d, LIQ_SZ);
        }
    }
}

static bool liqEnsureFine() {
    if (s_liqF) return true;
    s_liqF = (LiqFine*)r3dAllocPsram(sizeof(LiqFine));
    if (!s_liqF) return false;
    memset(s_liqF, 0, sizeof(LiqFine));
    // Offenes Wasser: Wind aus einer Richtung, viele Wellenlaengen. Netz: ohne Vorzugsrichtung.
    LiqWave wind[22], web[16];
    uint32_t rnd = 12345;
    auto next = [&rnd]() { rnd = rnd * 1103515245u + 12345u; return (float)((rnd >> 16) & 0x7FFF) / 32767.0f; };
    for (int i = 0; i < 22; i++) {
        const float k = 2.0f + 24.0f * powf((float)i / 21.0f, 1.6f), a = 0.9f + (next() - 0.5f) * 1.9f;
        wind[i] = { (int)lrintf(cosf(a) * k), (int)lrintf(sinf(a) * k), 1.0f / powf(k, 1.25f), next() * 6.28f };
    }
    for (int i = 0; i < 16; i++) {
        const float k = 3.0f + (float)i * 0.75f, a = next() * 6.28f;
        web[i] = { (int)lrintf(cosf(a) * k), (int)lrintf(sinf(a) * k), (i < 9) ? 1.0f : 0.28f, next() * 6.28f };
    }
    for (int y = 0; y < LIQ_SZ; y++)
        for (int x = 0; x < LIQ_SZ; x++) {
            const float u = (float)x / LIQ_SZ, v = (float)y / LIQ_SZ;
            float gx, gz;
            liqField(wind, 22, u, v, &gx, &gz);
            s_liqF->sx[y * LIQ_SZ + x] = (int8_t)clampRangeF(gx * 17.0f, -110.0f, 110.0f);
            s_liqF->sz[y * LIQ_SZ + x] = (int8_t)clampRangeF(gz * 17.0f, -110.0f, 110.0f);
            const float h = liqField(web, 16, u, v, nullptr, nullptr);
            s_liqF->web[0][y * LIQ_SZ + x] = (uint8_t)clampRangeF(63.5f + h * 15.0f, 0.0f, 127.0f);
        }
    liqBuildMips(s_liqF->web);
    return true;
}

static void liqBuildFineWeb(int slot) {
    const Liquid& q = s_liq[slot];
    float avg[3] = {}, c[LIQ_COLS][3], sum = 0.0f;
    for (int i = 0; i < LIQ_COLS; i++) {
        liqWebColor(q, clampRangeF(fabsf((float)(i - LIQ_MID) - 127.0f) / 78.0f, 0.0f, 1.0f), c[i]);
        const float w = expf(-(i - LIQ_MID - 127.0f) * (i - LIQ_MID - 127.0f) / 3600.0f);
        sum += w;
        for (int k = 0; k < 3; k++) avg[k] += c[i][k] * w;
    }
    for (int k = 0; k < 3; k++) avg[k] /= sum;
    for (int m = 0; m < LIQ_MIPS; m++) {
        const float f = (float)m / 4.6f;
        for (int i = 0; i < LIQ_COLS; i++)
            s_liqF->pal[slot][m][i] = packRgb(c[i][0] + (avg[0] - c[i][0]) * f, c[i][1] + (avg[1] - c[i][1]) * f, c[i][2] + (avg[2] - c[i][2]) * f);
    }
}

// Farbtabellen des Wassers: Zeile = Blickwinkel, Spalte = Summe der Wellenneigungen in Blickrichtung. Spiegelung und Glanz
// sind fuer alle Gewaesser gleich, nur die Grundfarbe wechselt. Gerechnet wird jede zweite Spalte.
static void liqBuildFineWater(const float sky[16][3], float yaw) {
    static constexpr int N = LIQ_COLS / 2;
    static float body[N], keep[N], add[N][3];
    float deep[MAX_TEX][3], light[MAX_TEX][3];
    for (int s = 0; s < MAX_TEX; s++) { rgbOf(s_liq[s].deep, deep[s]); rgbOf(s_liq[s].light, light[s]); }
    const float sunEl = asinf(clampRangeF(s_sunY, -1.0f, 1.0f));
    float daz = atan2f(s_sunX, s_sunZ) - yaw;
    daz = atan2f(sinf(daz), cosf(daz));
    const float sunSide = (s_sunStrength > 0.0f && s_skyUsePano) ? expf(-daz * daz * 3.2f) : 0.0f;
    static const float SUN[3] = { 1.0f, 0.97f, 0.90f };
    for (int r = 0; r < LIQ_ROWS; r++) {
        const float t = (float)r / (LIQ_ROWS - 1), el = t * t * 1.25f;                 // Blickwinkel unter dem Horizont
        for (int i = 0; i < N; i++) {
            const float s = ((float)(i * 2 - LIQ_MID) - 127.0f) * (1.0f / 128.0f);     // unter 0 abgewandt, ueber 0 zugewandt
            const float tilt = s * 0.60f * (0.30f + 0.70f * t);
            const float graze = clampRangeF(el + tilt, 0.015f, 1.5f);                  // Winkel zur geneigten Welle
            const float up = clampRangeF(el + 2.0f * tilt, 0.0f, 1.4f);                // so hoch zeigt der gespiegelte Blick
            const float one = 1.0f - sinf(graze);
            const float fres = 0.03f + 0.80f * one * one * one * one;
            const float sf = clampRangeF(up / 0.9f, 0.0f, 1.0f) * 15.0f;
            const int s0 = (int)sf, s1 = (s0 < 15) ? s0 + 1 : 15;
            const float dEl = up - sunEl * 0.75f;
            const float glint = clampRangeF(sunSide * expf(-dEl * dEl * 26.0f) * 0.55f + clampRangeF((s - 0.58f) * 2.6f, 0.0f, 0.60f), 0.0f, 0.92f);
            body[i] = clampRangeF(0.36f + s * 1.45f, 0.0f, 1.0f);                      // durchscheinendes Licht im Wellenkamm
            keep[i] = (1.0f - fres) * (1.0f - glint);
            for (int k = 0; k < 3; k++)
                add[i][k] = (sky[s0][k] + (sky[s1][k] - sky[s0][k]) * (sf - (float)s0)) * fres * (1.0f - glint) + SUN[k] * glint;
        }
        for (int q = 0; q < MAX_TEX; q++) {
            if (s_liq[q].kind != LIQ_WATER && s_liq[q].kind != LIQ_SHALLOW) continue;
            uint16_t* dst = s_liqF->pal[q][r];
            for (int i = 0; i < N; i++) {
                float o[3];
                for (int k = 0; k < 3; k++) o[k] = (deep[q][k] + (light[q][k] - deep[q][k]) * body[i]) * keep[i] + add[i][k];
                dst[i * 2] = dst[i * 2 + 1] = packRgb(o[0], o[1], o[2]);
            }
        }
    }
}

// Neigung der Duenung in Blickrichtung ueber zwei Kacheln, in Spalten der Farbtabelle
static void liqBuildSwell(int slot, float yaw) {
    const Liquid& q = s_liq[slot];
    const Swell& w = s_swell[slot];
    const float step = 2.0f * q.tile / (float)SWELL_SZ, sx = sinf(yaw), cz = cosf(yaw);
    float acc[SWELL_SZ] ;
    for (int y = 0; y < SWELL_SZ; y++) {
        for (int x = 0; x < SWELL_SZ; x++) acc[x] = 0.0f;
        for (int i = 0; i < SWELL_N; i++) {
            const float g = w.a[i] * (w.kx[i] * sx + w.kz[i] * cz) * 460.0f, d = w.kx[i] * step;
            // cos(p + d) aus cos(p) und sin(p): spart den Kosinus je Punkt
            const float p = w.kz[i] * step * (float)y + w.ph[i], cd = cosf(d), sd = sinf(d);
            float c = cosf(p), s = sinf(p);
            for (int x = 0; x < SWELL_SZ; x++) {
                acc[x] += g * c;
                const float c2 = c * cd - s * sd;
                s = s * cd + c * sd; c = c2;
            }
        }
        int8_t* dst = s_liqF->swell[slot] + y * SWELL_SZ;
        for (int x = 0; x < SWELL_SZ; x++) dst[x] = (int8_t)clampRangeF(acc[x], -60.0f, 60.0f);
    }
}
#endif

void setTexLiquid(int slot, int kind, uint16_t deep, uint16_t light, float tile, float speed, float wave, float clear) {
    if (slot < 1 || slot > MAX_TEX) return;
    waitPipelineIdle();
    ensureTexAtlas();
    Liquid& q = s_liq[slot - 1];
    q.kind = (kind >= LIQ_WATER && kind <= LIQ_SHALLOW && s_texIdx && s_texPal) ? (uint8_t)kind : (uint8_t)LIQ_NONE;
    q.wave = q.clear = 0.0f;
    if (q.kind == LIQ_NONE) return;
    if (q.kind != LIQ_LAVA) { q.wave = wave; q.clear = clear; }
    for (int i = 0; i < 64; i++) s_waterAlpha[i] = (uint8_t)(32.0f * (1.0f - expf(-(float)i / 16.0f)) + 0.5f);
    q.deep = deep; q.light = light;
    q.tile = (tile > 1.0f) ? tile : 48.0f;
    q.speed = speed;
    s_texMask |= 1u << (slot - 1);
    liqBuildLow(slot - 1);
#ifndef ESP_PLATFORM
    if (liqEnsureFine() && q.kind == LIQ_LAVA) liqBuildFineWeb(slot - 1);
    s_liqDirty = true;
#endif
}

void setTexSurface(int slot, const char* kind, float relief, int gloss, float wet) {
#ifndef ESP_PLATFORM
    if (slot < 1 || slot > MAX_TEX || !(s_texMask & (1u << (slot - 1)))) return;
    waitPipelineIdle();
    static const char* const NAME[SURF_KINDS] = { "none", "asphalt", "grass", "sand", "wood", "tiles", "stone", "snow", "fabric", "plain" };
    Surface& q = s_surf[slot - 1];
    q.kind = SURF_NONE;
    for (int i = 0; i < SURF_KINDS; i++) if (kind && strcmp(kind, NAME[i]) == 0) q.kind = (uint8_t)i;
    if (q.kind == SURF_NONE) return;
    q.relief = clampRangeF(relief, 0.0f, 3.0f);
    q.gloss  = (uint8_t)(gloss < 0 ? 0 : (gloss > 31 ? 31 : gloss));
    q.wet    = clampRangeF(wet, 0.0f, 1.0f);
    groundEnsure();
    surfaceBuild(slot - 1);
#else
    (void)slot; (void)kind; (void)relief; (void)gloss; (void)wet;
#endif
}

void setEffects(int mask) {
#ifndef ESP_PLATFORM
    waitPipelineIdle();
    s_fxMask = mask;
#else
    (void)mask;
#endif
}

#ifndef ESP_PLATFORM
void setSkyDome(const DecodedPng* png, const char* skyline) {
    waitPipelineIdle();
    domeWait();
    Dome& D = s_dome;
    D.on = D.ready = false; D.row = 0;
    if (!png || !png->rgb || !s_skyPano) return;
    cloudMapEnsure();
    D.front = D.last = 0;
    for (int i = 0; i < 3; i++) {
        D.px[i].resize((size_t)DOME_W * DOME_H); D.px565[i].resize((size_t)DOME_W * DOME_H);
        D.png[i].w = DOME_W; D.png[i].h = DOME_H; D.png[i].rgb = D.px565[i].data(); D.png[i].alpha = nullptr;
    }
    // Landschaft auf die Groesse der Kuppel ziehen. skyline: je Spalte des Bildes zwei Hexziffern, erste Zeile ohne Himmel
    const int pw = png->w, ph = png->h, n = skyline ? (int)strlen(skyline) / 2 : 0;
    std::vector<uint8_t> top((size_t)pw, 0);
    for (int x = 0; x < pw && n > 0; x++) {
        const char t[3] = { skyline[(x * n / pw) * 2], skyline[(x * n / pw) * 2 + 1], 0 };
        top[x] = (uint8_t)strtol(t, nullptr, 16);
    }
    D.land.resize((size_t)DOME_W * LAND_H);
    for (int y = 0; y < LAND_H; y++)
        for (int x = 0; x < DOME_W; x++) {
            const float fx = ((float)x + 0.5f) * (float)pw / DOME_W - 0.5f, fy = clampRangeF(((float)y + 0.5f) * (float)ph / LAND_H - 0.5f, 0.0f, (float)ph - 1.001f);
            const int x0 = (int)floorf(fx), y0 = (int)fy;
            float sum[3] = {}, cover = 0.0f;
            for (int j = 0; j < 2; j++)
                for (int i = 0; i < 2; i++) {
                    const int sx = wrapI(x0 + i, pw), sy = y0 + j;
                    const float w = (i ? fx - (float)x0 : 1.0f - fx + (float)x0) * (j ? fy - (float)y0 : 1.0f - fy + (float)y0);
                    if (sy < top[sx]) continue;
                    float c[3];
                    split565(png->rgb[sy * pw + sx], c);
                    cover += w;
                    for (int k = 0; k < 3; k++) sum[k] += c[k] * w;
                }
            const float q = cover > 0.001f ? 1.0f / cover : 0.0f;
            D.land[(size_t)y * DOME_W + x] = rgba8(sum[0] * q, sum[1] * q, sum[2] * q, cover);
        }
    D.on = true;
}

void setAtmo(const AtmoParams& P) {
    Atmo& A = s_atmo;
    const bool jump = !A.on || fabsf(A.zenith[2] - P.zenith[2]) > 0.12f;
    static_cast<AtmoParams&>(A) = P;
    A.on = true;
    s_wetness = P.wet;
    s_sunGlint = P.discHalo * (1.0f - 0.85f * P.cloud);
    s_sunGlintCol = join565(P.discCol, 1.0f, 0.5f);
    if (jump) { domeWait(); s_dome.ready = false; s_dome.row = 0; }          // Rennstart: Himmel sofort ganz rechnen
}

void clearAtmo() {
    s_atmo = Atmo{};
    s_lampCnt = s_glowCnt = 0;
    s_wetness = -1.0f; s_sunGlint = 1.0f; s_sunGlintCol = 0xFFFB;
}

void pushLamp(int kind, float x, float y, float z, float dx, float dy, float dz, float range, float spread, float power) {
    if (!s_atmo.on || s_atmo.lamps <= 0.0f || s_lampCnt >= MAX_LAMPS || kind < 1 || kind >= LAMP_KINDS) return;
    const float l = sqrtf(dx * dx + dy * dy + dz * dz), q = l > 0.001f ? 1.0f / l : 0.0f;
    s_lamps[s_lampCnt++] = { { x, y, z }, { dx * q, dy * q, dz * q }, range, spread, power * s_atmo.lamps, kind, 0, 0, 0, 0 };
}

void pushFlare(float x, float y, float z, float radius, uint16_t col, float power, bool late) {
    if (s_glowCnt < MAX_GLOWS) s_glows[s_glowCnt++] = { { x, y, z }, radius, power, col, late };
}

void addPane(float x, float y, float z, float nx, float nz, float hw, float hh, uint16_t col, int look) {
    waitPipelineIdle();
    if (s_panes.size() < MAX_PANES) s_panes.push_back({ { x, y, z }, nx, nz, hw, hh, col, (uint8_t)look });
}

// Nach allen gemalten Bildern: Lampen der Karts und Niederschlag. Leert die Listen fuer das naechste Bild.
void atmoFront(uint16_t* fb, int w, int h) {
    if (s_atmo.on && fb && s_zbufHalf) {
        const uint32_t now = millis();
        const float dt = (float)(now - s_dropMs) * 0.001f;
        const float cam[3] = { s_camX, s_camY, s_camZ };
        for (int k = 0; k < 3; k++) {                            // im geteilten Bild springt die Kamera: dann ohne Fahrtwind
            const float v = dt > 0.004f && dt < 0.2f ? (cam[k] - s_dropCam[k]) / dt : 0.0f;
            s_dropVel[k] += ((fabsf(v) < 160.0f ? v : 0.0f) - s_dropVel[k]) * 0.25f;
            s_dropCam[k] = cam[k];
        }
        s_dropMs = now;
        glowsDraw(fb, w, h, s_fov, s_halfW, s_halfH, true);
        precipDraw(fb, w, h, s_fov, s_halfW, s_halfH, s_atmoNow);
        sunFlare(fb, w, h);
    }
    s_lampCnt = s_glowCnt = 0;
}
#endif

void setMeshCoat(int id, bool on) {
#ifndef ESP_PLATFORM
    if (id > MAX_MESHES && meshOk(id)) s_meshes[id - 1].coat = on;
#else
    (void)id; (void)on;
#endif
}

void setMeshGlass(int id, bool on) {
#ifndef ESP_PLATFORM
    if (meshOk(id)) s_meshes[id - 1].glass = on;
#else
    (void)id; (void)on;
#endif
}

void setLiquidFine(bool on) {
#ifdef ESP_PLATFORM
    (void)on;
#else
    s_liqDirty = s_liqDirty || on != s_liqFine;
    s_liqFine = on;
#endif
}

#ifndef ESP_PLATFORM
// Himmelsfarben in Blickrichtung: 0 = Horizont, 15 = hoch oben
static void skyTowards(float yaw, float sky[16][3]) {
    for (int k = 0; k < 16; k++) {
        if (!s_skyUsePano || !s_skyPano || !s_skyPano->rgb) {
            for (int m = 0; m < 3; m++) sky[k][m] = 0.86f - 0.012f * (float)k;     // drinnen: helle Decke
            continue;
        }
        const int pw = (int)s_skyPano->w, ph = (int)s_skyPano->h;
        int sy = (int)((float)ph * (0.80f - 0.78f * (float)k / 15.0f));
        sy = sy < 0 ? 0 : (sy >= ph ? ph - 1 : sy);
        const int cxp = (int)(yaw / 6.2831853f * (float)pw);
        float sum[3] = {};
        for (int j = -8; j < 8; j++) {
            float c[3];
            rgbOf(s_skyPano->rgb[sy * pw + (((cxp + j * pw / 96) % pw) + pw) % pw], c);
            for (int m = 0; m < 3; m++) sum[m] += c[m] / 16.0f;
        }
        for (int m = 0; m < 3; m++) sky[k][m] = sum[m];
    }
}
#endif

// Je Bild vor der Projektion: Wellen weiterbewegen
static void updateLiquids(float timeSec, int rh, float halfHR, float fovRY, float yaw, float pitch) {
    bool any = false;
    for (int s = 0; s < MAX_TEX; s++) any = any || s_liq[s].kind != LIQ_NONE;
    if (!any) return;
    // Duenung: vier Wellen aus aehnlicher Richtung, lange laufen schneller. Sie wiederholt sich nach zwei Kacheln.
    static const float KX[SWELL_N] = { 2.0f, 4.0f, 1.0f, 6.0f }, KZ[SWELL_N] = { 3.0f, 3.0f, 6.0f, 5.0f }, AMP[SWELL_N] = { 0.44f, 0.27f, 0.18f, 0.11f };
    for (int s = 0; s < MAX_TEX; s++) {
        const Liquid& q = s_liq[s];
        if (q.wave <= 0.0f) continue;
        const float base = 3.14159265f / q.tile;
        for (int i = 0; i < SWELL_N; i++) {
            Swell& w = s_swell[s];
            w.kx[i] = KX[i] * base; w.kz[i] = KZ[i] * base; w.a[i] = AMP[i] * q.wave;
            const float k = sqrtf(w.kx[i] * w.kx[i] + w.kz[i] * w.kz[i]);
            w.ph[i] = (float)i * 1.9f - fmodf(timeSec * 2.6f * sqrtf(k) * (0.7f + 0.15f * q.speed), 6.2831853f);
        }
    }
#ifndef ESP_PLATFORM
    if (s_liqFine && s_liqF) {
        bool open = false;
        for (int s = 0; s < MAX_TEX; s++) {
            const Liquid& q = s_liq[s];
            if (!q.kind) continue;
            const float t = timeSec * q.speed * (float)LIQ_SZ / q.tile;           // Texel
            const float a = (q.kind == LIQ_LAVA) ? 0.35f : 1.0f;
            s_liqF->offU[s][0] = fmodf(t * 0.62f, 256.0f);     s_liqF->offV[s][0] = fmodf(t * 0.78f * a, 256.0f);
            s_liqF->offU[s][1] = fmodf(-t * 1.10f * a, 256.0f); s_liqF->offV[s][1] = fmodf(t * 0.55f, 256.0f);
            if (q.kind != LIQ_LAVA) { open = true; if (q.wave > 0.0f && !s_gpuFrame) liqBuildSwell(s, yaw); }
        }
        if (!open || s_gpuFrame) return;                       // die Grafikeinheit rechnet den Rest je Bildpunkt
        // Neigung und Farbtabellen haengen nur von der Blickrichtung ab. Dreht sich die Kamera kaum, ist je Bild hoechstens
        // eines von beiden dran. Springt sie (Schnitt, geteilter Bildschirm), werden beide sofort neu gerechnet.
        static float yawTilt = 99.0f, yawPal = 99.0f;
        static uint32_t turn = 0;
        turn++;
        const auto away = [yaw](float old) { return fabsf(atan2f(sinf(yaw - old), cosf(yaw - old))); };
        const bool jump = s_liqDirty || away(yawTilt) > 0.10f || away(yawPal) > 0.10f;
        s_liqDirty = false;
        if (jump || ((turn & 1) && away(yawTilt) > 0.004f)) {
            yawTilt = yaw;
            const int32_t cx = (int32_t)(sinf(yaw) * 181.0f), cz = (int32_t)(cosf(yaw) * 181.0f);
            uint8_t* dst = s_liqF->tilt[0];
            for (int i = 0; i < LIQ_MAP; i++) {
                int32_t v = 64 + ((s_liqF->sx[i] * cx + s_liqF->sz[i] * cz) >> 8);
                dst[i] = (uint8_t)(v < 0 ? 0 : (v > 127 ? 127 : v));
            }
            liqBuildMips(s_liqF->tilt);
        }
        for (int y = 0; y < rh && y < 2048; y++) {
            const float el = clampRangeF(atanf(((float)y + 0.5f - halfHR) / fovRY) - pitch, 0.0f, 1.25f);
            s_liqF->row[y] = (uint8_t)(sqrtf(el / 1.25f) * (LIQ_ROWS - 1) + 0.5f);
        }
        // Auch ohne Drehung ab und zu, weil Himmel und Sonne wechseln koennen
        if (!jump && ((turn & 1) || (away(yawPal) <= 0.004f && (turn & 15)))) return;
        yawPal = yaw;
        float sky[16][3];
        skyTowards(yaw, sky);
        liqBuildFineWater(sky, yaw);
        return;
    }
#else
    (void)rh; (void)halfHR; (void)fovRY; (void)yaw; (void)pitch;
#endif
    if (!s_texIdx) return;
    for (int s = 0; s < MAX_TEX; s++) {
        const Liquid& q = s_liq[s];
        if (!q.kind) continue;
        const float t = timeSec * q.speed * 1.35f;
        const int ax = (int)(t * 0.9f) & 31, ay = (int)(t * 0.6f) & 31, bx = (int)(-t * 0.7f) & 31, by = (int)(t * 0.8f) & 31;
        for (int mip = 0; mip < TEX_MIPS; mip++) {
            uint8_t* dst = s_texIdx + (mip * MAX_TEX + s) * TEX_PIXELS;
            if (mip > 0) { memcpy(dst, s_texIdx + s * TEX_PIXELS, TEX_PIXELS); continue; }
            for (int y = 0; y < TEX_SZ; y++) {
                const uint8_t* w = s_liqWaveLow[q.kind == LIQ_LAVA ? 0 : 1];
                const uint8_t* a = w + ((y + ay) & 31) * TEX_SZ;
                // zweite Lage: bei Lava gespiegelt, bei Wasser nur versetzt, damit sich die Kaemme nicht kreuzen
                const uint8_t* b = w + (((q.kind == LIQ_LAVA ? 37 - y : y + 13) + by) & 31) * TEX_SZ;
                for (int x = 0; x < TEX_SZ; x++) *dst++ = (uint8_t)((a[(x + ax) & 31] + b[(x + bx) & 31]) >> 2);
            }
        }
    }
}

void setTexScroll(int slot, float duPerSec, float dvPerSec) {
    if (slot < 1 || slot > MAX_TEX) return;
    s_texScrollU[slot - 1] = duPerSec;
    s_texScrollV[slot - 1] = dvPerSec;
}

// Helligkeit (0..256) einer Flaeche im Sonnenlicht. n muss normiert sein.
static inline int sunShade(float nx, float ny, float nz, float strength) {
    const float d = nx * s_sunX + ny * s_sunY + nz * s_sunZ;      // -1 abgewandt .. +1 voll beschienen
    const float m = 1.0f - strength * 0.5f * (1.0f - d);
    return (int)(clampRangeF(m, 0.35f, 1.0f) * 256.0f);
}

void setSun(float dx, float dy, float dz, float strength) {
    const float l = sqrtf(dx * dx + dy * dy + dz * dz);
    if (l < 0.001f) return;
    s_sunX = dx / l; s_sunY = dy / l; s_sunZ = dz / l;
    s_sunStrength = clampRangeF(strength, 0.0f, 1.0f);
}

int defineMesh(const float* verts, int vertCnt, const MeshFace* faces, int faceCnt, const float* uv, bool kart) {
    if (!s_meshV) s_meshV = (float*)r3dAllocPsram((size_t)(MAX_MESH_VERTS + KART_VERTS) * 3 * sizeof(float));
    if (!s_meshF) s_meshF = (MeshFace*)r3dAllocPsram((size_t)(MAX_MESH_FACES + KART_FACES) * sizeof(MeshFace));
    if (!ensureFastRam() || !s_meshV || !s_meshF || !verts || !faces || vertCnt < 3 || faceCnt < 1) return 0;
    int& cnt  = kart ? s_kartCnt  : s_meshCnt;
    int& vCnt = kart ? s_kartVCnt : s_meshVCnt;
    int& fCnt = kart ? s_kartFCnt : s_meshFCnt;
    if (cnt >= (kart ? KART_MESHES : MAX_MESHES) || vCnt + vertCnt > (kart ? KART_VERTS : MAX_MESH_VERTS) ||
        fCnt + faceCnt > (kart ? KART_FACES : MAX_MESH_FACES)) return 0;
    for (int f = 0; f < faceCnt; f++) {
        for (int k = 0; k < 4; k++) {
            if (faces[f].v[k] >= vertCnt && !(k == 3 && faces[f].v[k] == 0xFFFFu)) return 0;
        }
    }
    const int id = (kart ? MAX_MESHES : 0) + ++cnt;
    MeshDef& m = s_meshes[id - 1];
    m.v0 = (kart ? MAX_MESH_VERTS : 0) + vCnt; m.vCnt = vertCnt;
    m.f0 = (kart ? MAX_MESH_FACES : 0) + fCnt; m.fCnt = faceCnt;
    m.tex = 0;
    m.hasUv = false;
#ifndef ESP_PLATFORM
    m.coat = m.glass = false;
    if (uv && !s_meshUv) s_meshUv = (float*)r3dAllocPsram((size_t)(MAX_MESH_VERTS + KART_VERTS) * 2 * sizeof(float));
    if (uv && s_meshUv) {
        memcpy(s_meshUv + (size_t)m.v0 * 2, uv, (size_t)vertCnt * 2 * sizeof(float));
        m.hasUv = true;
    }
#else
    (void)uv;
#endif
    memcpy(s_meshV + (size_t)m.v0 * 3, verts, (size_t)vertCnt * 3 * sizeof(float));
    memcpy(s_meshF + m.f0, faces, (size_t)faceCnt * sizeof(MeshFace));
#ifndef ESP_PLATFORM
    if (kart) {
        s_kartPlane.resize((size_t)(fCnt + faceCnt) * 4);
        for (int f = 0; f < faceCnt; f++) {
            const float* a = verts + (int)faces[f].v[0] * 3;
            const float* b = verts + (int)faces[f].v[1] * 3;
            const float* c = verts + (int)faces[f].v[2] * 3;
            const float ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2], wx = c[0] - a[0], wy = c[1] - a[1], wz = c[2] - a[2];
            float nx = uy * wz - uz * wy, ny = uz * wx - ux * wz, nz = ux * wy - uy * wx;
            const float l = sqrtf(nx * nx + ny * ny + nz * nz);
            if (l > 1e-9f) { nx /= l; ny /= l; nz /= l; }
            float* P = &s_kartPlane[(size_t)(fCnt + f) * 4];
            P[0] = nx; P[1] = ny; P[2] = nz; P[3] = nx * a[0] + ny * a[1] + nz * a[2];
        }
        // Runde Oberflaeche: je Punkt die Normalen seiner Flaechen mitteln
        s_kartNormal.resize((size_t)(vCnt + vertCnt) * 3);
        float* N = &s_kartNormal[(size_t)vCnt * 3];
        for (int i = 0; i < vertCnt * 3; i++) N[i] = 0.0f;
        for (int f = 0; f < faceCnt; f++) {
            const float* P = &s_kartPlane[(size_t)(fCnt + f) * 4];
            for (int k = 0; k < 4; k++) {
                if (faces[f].v[k] == 0xFFFFu) continue;
                float* n = N + (size_t)faces[f].v[k] * 3;
                n[0] += P[0]; n[1] += P[1]; n[2] += P[2];
            }
        }
        for (int i = 0; i < vertCnt; i++) {
            float* n = N + (size_t)i * 3;
            const float l = sqrtf(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]);
            if (l > 1e-6f) { n[0] /= l; n[1] /= l; n[2] /= l; }
        }
    }
#endif
    vCnt += vertCnt;
    fCnt += faceCnt;
    return id;
}

#ifdef R3D_GPU
#include "LuaRenderer3DGpuLife.h"
#endif

#ifndef ESP_PLATFORM
static void dropKept();
#endif
void clearMeshes(bool onlyKarts) {
#ifdef R3D_GPU
    R3dGpu::furClear();
    s_kartRev++;
#endif
    if (!onlyKarts) s_meshCnt = s_meshVCnt = s_meshFCnt = 0;
    s_kartCnt = s_kartVCnt = s_kartFCnt = 0;
    s_kartInst.clear();
#ifndef ESP_PLATFORM
    dropKept();
    s_kartMat.clear();
#endif
    s_dynCnt = 0;
}

// Rechnet ein Mesh in Weltkoordinaten um und schreibt seine Flaechen nach dst[0 .. fCnt-1]
static void transformMesh(const MeshDef& m, Quad3D* dst, float wx, float wy, float wz,
                          float yaw, float scale, float pitch, float roll, float maxDist, float shade = 0.0f, uint8_t paintTex = 0) {

    // Drehung: erst Rollen (um z), dann Nicken (um x), dann Gieren (um y), wie yaw der Strecke
    const float sy = sinf(yaw), cy = cosf(yaw), sp = sinf(pitch), cp = cosf(pitch), sr = sinf(roll), cr = cosf(roll);
    const float m00 = cy * cr + sy * sp * sr, m01 = -cy * sr + sy * sp * cr, m02 = sy * cp;
    const float m10 = cp * sr,                m11 = cp * cr,                 m12 = -sp;
    const float m20 = -sy * cr + cy * sp * sr, m21 = sy * sr + cy * sp * cr, m22 = cy * cp;
    // Auch ohne Strecken-Sonne sollen Objekte plastisch wirken. shade > 0 legt die Staerke der Schatten selbst fest:
    // Figuren sollen auch im Gegenlicht freundlich aussehen.
    const float strength = (shade > 0.0f) ? shade : (s_sunStrength > 0.40f) ? s_sunStrength : 0.40f;

    const float* V = s_meshV + (int)m.v0 * 3;
    for (int f = 0; f < m.fCnt; f++) {
        const MeshFace& mf = s_meshF[m.f0 + f];
        const int nv = (mf.v[3] == 0xFFFFu) ? 3 : 4;
        Quad3D& q = dst[f];
        float cx = 0.0f, cy2 = 0.0f, cz = 0.0f;
        for (int i = 0; i < 4; i++) {
            const float* p = V + (int)mf.v[(i < nv) ? i : 2] * 3;
            const float x = p[0] * scale, y = p[1] * scale, z = p[2] * scale;
            q.x[i] = wx + m00 * x + m01 * y + m02 * z;
            q.y[i] = wy + m10 * x + m11 * y + m12 * z;
            q.z[i] = wz + m20 * x + m21 * y + m22 * z;
            q.u[i] = q.v[i] = 0.0f;
            if (i < nv) { cx += q.x[i]; cy2 += q.y[i]; cz += q.z[i]; }
        }
        const float invN = 1.0f / (float)nv;
        q.cx = cx * invN; q.cy = cy2 * invN; q.cz = cz * invN;
        float r2 = 0.0f;
        for (int i = 0; i < nv; i++) {
            const float dx = q.x[i] - q.cx, dy = q.y[i] - q.cy, dz = q.z[i] - q.cz;
            const float d2 = dx * dx + dy * dy + dz * dz;
            if (d2 > r2) r2 = d2;
        }
        q.rad = sqrtf(r2) + 0.05f;
        const float e1x = q.x[1] - q.x[0], e1y = q.y[1] - q.y[0], e1z = q.z[1] - q.z[0];
        const float e2x = q.x[2] - q.x[0], e2y = q.y[2] - q.y[0], e2z = q.z[2] - q.z[0];
        q.nx = e1y * e2z - e1z * e2y;
        q.ny = e1z * e2x - e1x * e2z;
        q.nz = e1x * e2y - e1y * e2x;
        const float nl = sqrtf(q.nx * q.nx + q.ny * q.ny + q.nz * q.nz);
        const int mul = (nl > 1e-6f) ? sunShade(q.nx / nl, q.ny / nl, q.nz / nl, strength) : 256;
        q.col = shadeRgb565(mf.col, mul);
        q.maxDist2 = maxDist * maxDist;
#ifndef ESP_PLATFORM
        q.coat = 0;
        q.glass = m.glass;
        q.lum = 255;
#endif
        q.flags = (nv == 3) ? 4 : 0;
        if (maxDist > 0.0f) q.flags |= s_buildFlags; // nur feste Meshes, bewegliche haben maxDist 0
        q.texId = (m.tex && q.ny > 2.0f * (fabsf(q.nx) + fabsf(q.nz))) ? (uint8_t)m.tex : 0;
#ifndef ESP_PLATFORM
        if (paintTex && m.hasUv) {
            const float* T = s_meshUv + (size_t)m.v0 * 2;
            bool all = true;
            for (int i = 0; i < 4; i++) {
                const float* t = T + (size_t)mf.v[(i < nv) ? i : 2] * 2;
                if (t[0] < 0.0f) { all = false; break; }
                q.u[i] = t[0]; q.v[i] = t[1];
            }
            if (all) { q.texId = paintTex; q.flags |= FLAG_PAINTED; }
        }
#endif
    }
}

#ifndef ESP_PLATFORM
void setMeshMaterials(int id, const uint8_t* mats, int n) {
    if (id <= MAX_MESHES || !meshOk(id)) return;
    const MeshDef& m = s_meshes[id - 1];
    const size_t at = (size_t)(m.f0 - MAX_MESH_FACES);
    if (s_kartMat.size() < at + m.fCnt) s_kartMat.resize(at + m.fCnt, 0);
    for (int f = 0; f < (int)m.fCnt; f++) s_kartMat[at + (size_t)f] = f < n ? mats[f] : (uint8_t)0;
}

void setKartLook(int slot, const float* v) {
    s_kartLookNow = slot > 0 && slot < KART_LOOK_MAX ? (uint8_t)slot : (uint8_t)0;
    if (s_kartLookNow && v) memcpy(s_kartLook[slot], v, sizeof(s_kartLook[0]));
}
#endif

void setMeshTex(int id, int slot) {
    if (meshOk(id) && slot >= 0 && slot <= MAX_TEX) s_meshes[id - 1].tex = (uint16_t)slot;
}

// Platz eines Bildes in s_sprTex, -1 wenn alle belegt sind
static int sprTexSlot(const DecodedPng* png) {
    for (int i = 0; i < s_sprTexCnt; i++) if (s_sprTex[i] == png) return i;
    if (s_sprTexCnt >= MAX_SPR_TEX) return -1;
    s_sprTex[s_sprTexCnt] = png;
    return s_sprTexCnt++;
}

bool pushMesh(int id, float wx, float wy, float wz, float yaw, float scale, float pitch, float roll, float shade, const DecodedPng* paint) {
    if (!meshOk(id) || !s_quads || scale <= 0.0f) return false;
    const MeshDef& m = s_meshes[id - 1];
#ifndef ESP_PLATFORM
    if (id > MAX_MESHES) {
        const int slot = (paint && paint->rgb && m.hasUv) ? sprTexSlot(paint) : -1;
        s_kartInst.push_back({ id, wx, wy, wz, yaw, scale, pitch, roll, shade, (uint8_t)(slot >= 0 ? 128 + slot : 0), slot >= 0 ? paint : nullptr, s_kartLookNow });
        return true;
    }
#endif
    if (s_dynCnt + m.fCnt > MAX_DYN_QUADS || s_quadCnt + s_dynCnt + m.fCnt > MAX_QUADS) return false;
    transformMesh(m, s_quads + s_quadCnt + s_dynCnt, wx, wy, wz, yaw, scale, pitch, roll, 0.0f, shade,
                  (paint && paint->rgb && m.hasUv && sprTexSlot(paint) >= 0) ? (uint8_t)(128 + sprTexSlot(paint)) : (uint8_t)0);
    s_dynCnt += m.fCnt;
    return true;
}

#ifndef ESP_PLATFORM
// Im geteilten Bild steht dasselbe Kart in jedem Fenster. Seine Teile werden nur beim ersten Mal gesammelt (keepMeshes) und fuer
// die anderen Fenster samt der neuen Lage des Karts wieder aufgestellt (againMeshes).
struct KeptKart { std::vector<KartInst> parts; float at[6] = {}; };
static KeptKart s_kept[MAX_KEPT];
static int      s_keepSlot = -1;
static size_t   s_keepFrom = 0;

static void dropKept() { for (KeptKart& k : s_kept) k.parts.clear(); }

static void rotOf(float yaw, float pitch, float roll, float m[9]) {       // wie in transformMesh
    const float sy = sinf(yaw), cy = cosf(yaw), sp = sinf(pitch), cp = cosf(pitch), sr = sinf(roll), cr = cosf(roll);
    m[0] = cy * cr + sy * sp * sr;  m[1] = -cy * sr + sy * sp * cr; m[2] = sy * cp;
    m[3] = cp * sr;                 m[4] = cp * cr;                 m[5] = -sp;
    m[6] = -sy * cr + cy * sp * sr; m[7] = sy * sr + cy * sp * cr;  m[8] = cy * cp;
}

void keepMeshes(int slot, const float at[6]) {
    if (s_keepSlot >= 0) {
        KeptKart& k = s_kept[s_keepSlot];
        k.parts.clear();
        if (s_kartInst.size() > s_keepFrom) k.parts.assign(s_kartInst.begin() + (ptrdiff_t)s_keepFrom, s_kartInst.end());
    }
    s_keepSlot = slot >= 0 && slot < MAX_KEPT ? slot : -1;
    s_keepFrom = s_kartInst.size();
    if (s_keepSlot >= 0) memcpy(s_kept[s_keepSlot].at, at, sizeof(s_kept[0].at));
}

bool againMeshes(int slot, const float at[6]) {
    if (slot < 0 || slot >= MAX_KEPT || s_kept[slot].parts.empty() || !s_quads) return false;
    const KeptKart& k = s_kept[slot];
    const bool same = memcmp(k.at, at, sizeof(k.at)) == 0;
    float a[9], b[9], d[9];                                                // d = b * a^-1: dreht vom ersten Fenster in dieses
    rotOf(k.at[3], k.at[4], k.at[5], a);
    rotOf(at[3], at[4], at[5], b);
    for (int i = 0; i < 3; i++) for (int j = 0; j < 3; j++) d[i * 3 + j] = b[i * 3] * a[j * 3] + b[i * 3 + 1] * a[j * 3 + 1] + b[i * 3 + 2] * a[j * 3 + 2];
    for (const KartInst& p : k.parts) {
        KartInst q = p;
        const int tex = p.paint ? sprTexSlot(p.paint) : -1;
        q.paintTex = (uint8_t)(tex >= 0 ? 128 + tex : 0);
        if (!same) {
            const float x = p.x - k.at[0], y = p.y - k.at[1], z = p.z - k.at[2];
            q.x = at[0] + d[0] * x + d[1] * y + d[2] * z;
            q.y = at[1] + d[3] * x + d[4] * y + d[5] * z;
            q.z = at[2] + d[6] * x + d[7] * y + d[8] * z;
            float r[9], m[9];
            rotOf(p.yaw, p.pitch, p.roll, r);
            for (int i = 0; i < 3; i++) for (int j = 0; j < 3; j++) m[i * 3 + j] = d[i * 3] * r[j] + d[i * 3 + 1] * r[3 + j] + d[i * 3 + 2] * r[6 + j];
            q.yaw = atan2f(m[2], m[8]); q.pitch = atan2f(-m[5], sqrtf(m[3] * m[3] + m[4] * m[4])); q.roll = atan2f(m[3], m[4]);
        }
        s_kartInst.push_back(q);
    }
    return true;
}
#endif

void setBuildInterior(bool on) { s_buildFlags = on ? FLAG_INTERIOR : 0; }

void setPortal(const float* p, int nearGroup, bool kartFar) {
    s_portal.on = p != nullptr;
    if (!p) return;
    s_portal.nearGroup = nearGroup ? 1 : 0; s_portal.kartFar = kartFar;
    s_portal.x = p[0]; s_portal.y = p[1]; s_portal.z = p[2]; s_portal.nx = p[3]; s_portal.nz = p[4];
    s_portal.halfW = p[5]; s_portal.y0 = p[6]; s_portal.y1 = p[7];
    s_portal.ox = p[8]; s_portal.oy = p[9]; s_portal.oz = p[10]; s_portal.dyaw = p[11]; s_portal.splitY = p[12];
}

void setViewGroup(int group) { s_viewGroup = (uint8_t)(group < 0 ? 0 : (group > 2 ? 2 : group)); }

bool addMesh(int id, float wx, float wy, float wz, float yaw, float scale, float maxDist) {
    if (!meshOk(id) || !s_quads || scale <= 0.0f) return false;
    const MeshDef& m = s_meshes[id - 1];
    // Platz fuer die beweglichen Objekte bleibt frei
    if (s_quadCnt + m.fCnt > MAX_QUADS - MAX_DYN_QUADS) return false;
    s_dynCnt = 0;
    s_gridReady = false;
    transformMesh(m, s_quads + s_quadCnt, wx, wy, wz, yaw, scale, 0.0f, 0.0f, maxDist);
#ifdef R3D_GPU
    plantTree(id, s_quadCnt, m.fCnt, wx, wy, wz, scale);
#endif
    s_quadCnt += m.fCnt;
    return true;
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
    flags |= s_buildFlags;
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
    // Sonnenlicht einrechnen; leuchtende Flaechen (ohne Nebel) und Texturen bleiben, wie sie sind
    if (s_sunStrength > 0.0f && texId == 0 && !(flags & 2)) {
        const float nl = sqrtf(q.nx * q.nx + q.ny * q.ny + q.nz * q.nz);
        if (nl > 1e-6f) {
            // Zweiseitige Flaechen haben keine feste Aussenseite: dort zaehlt die Seite, die nach oben zeigt
            const float s = ((flags & 1) && q.ny < 0.0f) ? -1.0f / nl : 1.0f / nl;
            col = shadeRgb565(col, sunShade(q.nx * s, q.ny * s, q.nz * s, s_sunStrength));
        }
    }
    q.col = col;
#ifndef ESP_PLATFORM
    q.coat = 0;
    q.glass = false;
    q.lum = 255;
#endif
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
    const int slot = sprTexSlot(png);
    if (slot < 0) {
        addQuad(x, y, z, 0xFFFFu, maxDist, flags);
        return;
    }
    const float u[4] = { 0.0f, 1.0f, 1.0f, 0.0f };
    const float v[4] = { 0.0f, 0.0f, 1.0f, 1.0f };
    pushPrimInternal(x, y, z, u, v, 4, 0xFFFFu, maxDist, flags, (uint8_t)(128 + slot));
}

bool swapQuadSprite(const DecodedPng* from, const DecodedPng* to) {
    if (!from || !to || !to->rgb || to->w <= 0 || to->h <= 0) return false;
    for (int i = 0; i < s_sprTexCnt; i++) {
        if (s_sprTex[i] != from) continue;
        waitPipelineIdle(); // laufendes Pipeline-Bild darf nicht auf geaenderte Daten treffen
        s_sprTex[i] = to;
        return true;
    }
    return false;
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

#ifdef R3D_GPU
static uint32_t s_worldRev = 1;              // zaehlt, wenn sich an der festen Strecke etwas aendert
#endif

void finalize() {
    ensureQuads();
#ifdef R3D_GPU
    s_worldRev++;
#endif
    s_gridRefCnt = 0;
    s_globalCnt  = 0;
    for (int c = 0; c <= GRID_CELLS; c++) s_cellOff[c] = 0;
    if (!s_quads || !s_gridRefs || !s_globalIdx || s_quadCnt <= 0) {
        s_gridReady = true;
        return;
    }

    float minX = 1e9f, maxX = -1e9f, minZ = 1e9f, maxZ = -1e9f;
    s_trackTex = 0;
    for (int qi = 0; qi < s_quadCnt; qi++) {
        const Quad3D& q = s_quads[qi];
        if (q.texId >= 1 && q.texId <= MAX_TEX) s_trackTex |= 1u << (q.texId - 1);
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

    QuadRef writePos[GRID_CELLS];                     // am Handy passen die Verweise nicht sicher in 16 Bit
    for (int ci = 0; ci < GRID_CELLS; ci++) writePos[ci] = (QuadRef)s_cellOff[ci];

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
                    writePos[ci] = (QuadRef)(dst + 1);
                }
            }
        }
    }
    s_gridReady = true;
}

R3D_HOT static inline void addTri2D(ScrVert v0, ScrVert v1, ScrVert v2, uint16_t col,
                            uint8_t texId, uint8_t shadeLvl, int rw, int rh,
                            Tri2D* outBuf, int& outCnt, int outCap, bool coat = false) {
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

#ifndef ESP_PLATFORM
    tr.coat = coat;
    tr.glass = false;
    tr.lum = 255;
    if (coat) {
        tr.cu0 = v0.cu; tr.cv0 = v0.cv;
        tr.dcu02 = (v2.cu - v0.cu) * invH02;
        tr.dcv02 = (v2.cv - v0.cv) * invH02;
        tr.dcudx = clampRangeF(((v1.cu - v0.cu) * h02 - (v2.cu - v0.cu) * h01) * invDenom, -64.0f, 64.0f);
        tr.dcvdx = clampRangeF(((v1.cv - v0.cv) * h02 - (v2.cv - v0.cv) * h01) * invDenom, -64.0f, 64.0f);
    }
#else
    (void)coat;
#endif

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

// Schneidet ein konvexes Vieleck im Kameraraum an der Ebene k*vz + sx*vx + sy*vy >= 0 (Rand des Schutzbereichs)
static int clipGuardPlane(const CamVert* in, int n, CamVert* out, float k, float sx, float sy) {
    int cnt = 0;
    for (int i = 0; i < n; i++) {
        const CamVert& a = in[i];
        const CamVert& b = in[(i + 1) % n];
        const float da = k * a.vz + sx * a.vx + sy * a.vy;
        const float db = k * b.vz + sx * b.vx + sy * b.vy;
        if (da >= 0.0f && cnt < MAX_CLIP_VERTS) out[cnt++] = a;
        if ((da >= 0.0f) != (db >= 0.0f) && cnt < MAX_CLIP_VERTS) {
            const float t = da / (da - db);
            out[cnt++] = { a.vx + (b.vx - a.vx) * t, a.vy + (b.vy - a.vy) * t, a.vz + (b.vz - a.vz) * t,
                           a.u + (b.u - a.u) * t, a.v + (b.v - a.v) * t };
        }
    }
    return cnt;
}

// Behaelt, was auf der Seite sign der Ebene p liegt
static int clipDoorPlane(const CamVert* in, int n, CamVert* out, const float* p, float sign) {
    int cnt = 0;
    for (int i = 0; i < n; i++) {
        const CamVert& a = in[i];
        const CamVert& b = in[(i + 1) % n];
        const float da = sign * (p[0] * a.vx + p[1] * a.vy + p[2] * a.vz + p[3]);
        const float db = sign * (p[0] * b.vx + p[1] * b.vy + p[2] * b.vz + p[3]);
        if (da >= 0.0f && cnt < MAX_CLIP_VERTS) out[cnt++] = a;
        if ((da >= 0.0f) != (db >= 0.0f) && cnt < MAX_CLIP_VERTS) {
            const float t = da / (da - db);
            out[cnt++] = { a.vx + (b.vx - a.vx) * t, a.vy + (b.vy - a.vy) * t, a.vz + (b.vz - a.vz) * t,
                           a.u + (b.u - a.u) * t, a.v + (b.v - a.v) * t };
        }
    }
    return cnt;
}

// Schneidet am Tor. part 6: nur, was durch die Oeffnung zu sehen ist. part 1 bis 5: die Stuecke um das Loch herum
// (1 vor dem Tor, 2 bis 5 dahinter, neben je einem Rand)
static int clipDoor(CamVert* poly, int n, int part) {
    CamVert tmp[MAX_CLIP_VERTS];
    bool flip = false;
    auto cut = [&](int plane, float sign) {
        n = clipDoorPlane(flip ? tmp : poly, n, flip ? poly : tmp, s_doorPl[plane], sign);
        flip = !flip;
    };
    cut(0, part == 1 ? -1.0f : 1.0f);
    if (part == 6) { for (int k = 1; k <= 4 && n > 2; k++) cut(k, 1.0f); }
    else if (part > 1) { for (int k = 1; k < part && n > 2; k++) cut(k, k == part - 1 ? -1.0f : 1.0f); }
    if (flip) memcpy(poly, tmp, sizeof(CamVert) * (size_t)n);
    return n;
}

// Rechnet das Tor in den Kameraraum um. camX.. und die Achsen gelten im Raum der Karts. false: Kamera ist schon durch.
static bool prepareDoor(float camX, float camY, float camZ) {
    const Portal& P = s_portal;
    auto view = [&](float x, float y, float z, float* o) {
        const float dx = x - camX, dy = y - camY, dz = z - camZ;
        o[0] = dx * s_rx + dy * s_ry + dz * s_rz; o[1] = dx * s_ux + dy * s_uy + dz * s_uz; o[2] = dx * s_fx + dy * s_fy + dz * s_fz;
    };
    const float dist = (P.x - camX) * P.nx + (P.z - camZ) * P.nz;
    if (dist <= 0.02f) return false;
    s_doorPl[0][0] = P.nx * s_rx + P.nz * s_rz; s_doorPl[0][1] = P.nx * s_ux + P.nz * s_uz; s_doorPl[0][2] = P.nx * s_fx + P.nz * s_fz;
    s_doorPl[0][3] = -dist;
    const float ax = P.nz * P.halfW, az = -P.nx * P.halfW;
    float c[4][3], m[3];
    view(P.x - ax, P.y + P.y1, P.z - az, c[0]); view(P.x + ax, P.y + P.y1, P.z + az, c[1]);
    view(P.x + ax, P.y + P.y0, P.z + az, c[2]); view(P.x - ax, P.y + P.y0, P.z - az, c[3]);
    view(P.x, P.y + (P.y0 + P.y1) * 0.5f, P.z, m);
    for (int i = 0; i < 4; i++) {
        const float* a = c[i]; const float* b = c[(i + 1) % 4];
        float n[3] = { a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0] };
        float l = 1.0f / sqrtf(n[0] * n[0] + n[1] * n[1] + n[2] * n[2] + 1e-12f);
        if (n[0] * m[0] + n[1] * m[1] + n[2] * m[2] < 0.0f) l = -l;
        for (int k = 0; k < 3; k++) s_doorPl[i + 1][k] = n[k] * l;
        s_doorPl[i + 1][3] = 0.0f;
    }
    return true;
}

// Sichtkegel: Liegt eine Kugel ganz ausserhalb des linken, rechten, oberen oder unteren Bildrands? Der Abstand zur schraegen
// Randebene ist (|x| - z * tan) / sqrt(1 + tan^2). Ein fester Zuschlag reicht nicht: Auf breiten Schirmen (Handy, 2,2 zu 1)
// fehlten damit am Bildrand Hecken und Boden, die noch zu sehen waren.
static float s_viewTanX = 1.0f, s_viewTanY = 1.0f, s_viewPadX = 1.42f, s_viewPadY = 1.42f;
static void setViewCone(float tanX, float tanY) {
    s_viewTanX = tanX; s_viewPadX = sqrtf(1.0f + tanX * tanX);
    s_viewTanY = tanY; s_viewPadY = sqrtf(1.0f + tanY * tanY);
}
static inline bool outsideView(float vx, float vy, float vz, float rad) {
    return fabsf(vx) > vz * s_viewTanX + rad * s_viewPadX || fabsf(vy) > vz * s_viewTanY + rad * s_viewPadY;
}

R3D_HOT static void projectQuad(const Quad3D& q, int liqShade, float camX, float camY, float camZ,
                                    float halfWR, float halfHR, float fovRX, float fovRY,
                                    float tanX, float tanY, int rw, int rh, float timeSec,
                                    Tri2D* outBuf, int& outCnt, int outCap, int part = 0) {
    const float cdx = q.cx - camX;
    const float cdy = q.cy - camY;
    const float cdz = q.cz - camZ;

    if (q.maxDist2 > 0.0f && s_distScale2 > 0.0f) {
        if (cdx * cdx + cdy * cdy + cdz * cdz > q.maxDist2 * s_distScale2) return;
    }
#ifndef ESP_PLATFORM
    const bool glass = q.glass && (s_fxMask & FX_GLASS);       // durch Edelsteine sieht man auch ihre Rueckseiten
#else
    constexpr bool glass = false;
#endif
    const bool cull = !(q.flags & 1) && !glass;
    if (cull && (cdx * q.nx + cdy * q.ny + cdz * q.nz) >= 0.0f) return;

    const float cvz = cdx * s_fx + cdy * s_fy + cdz * s_fz;
    if (cvz + q.rad < Z_NEAR) return;
    const float cvx = cdx * s_rx + cdy * s_ry + cdz * s_rz;
    const float cvy = cdx * s_ux + cdy * s_uy + cdz * s_uz;
    const float maxDepth = (cvz > 0.0f) ? cvz : 0.0f;
    if (outsideView(cvx, cvy, cvz, q.rad)) return;

    const int nv = (q.flags & 4) ? 3 : 4;
    uint8_t useTex = q.texId;
    uint16_t baseCol = q.col;
    if (useTex >= 128) {
        const int si = (int)useTex - 128;
        if (si < 0 || si >= s_sprTexCnt || !s_sprTex[si] || !s_sprTex[si]->rgb ||
            s_sprTex[si]->w <= 0 || s_sprTex[si]->h <= 0) {
            useTex = 0;
        }
    } else if (useTex > 0) {
        if (!(s_texMask & (1u << (useTex - 1)))) {
            useTex = 0;
        } else if ((cvz - q.rad) > TEX_FAR && !(s_liqFine && s_liq[useTex - 1].kind)) {
            baseCol = s_texAvg[useTex - 1];   // sonst springt die Flaeche beim Naeherkommen von Weiss auf Holz
            useTex = 0;
        }
    }
    // Fluessigkeiten: waagerechte Flaechen nehmen ihr Muster aus der Weltposition (nahe der Kamera gezaehlt, damit die
    // Zahlen klein bleiben), senkrechte (Lavafaelle) behalten u/v.
    const bool hd = isHdSurface(useTex) && !s_liq[useTex - 1].kind;
    const float uBase = hd ? floorf(q.u[0]) : 0.0f, vBase = hd ? floorf(q.v[0]) : 0.0f;      // kleine Zahlen, siehe texLim
    const Liquid* liq = (useTex > 0 && useTex < 128 && s_liq[useTex - 1].kind) ? &s_liq[useTex - 1] : nullptr;
    const float liqTile = liq ? (s_liqFine ? liq->tile : LIQ_TILE_LOW) : 1.0f;
    const bool  liqFlat = liq && fabsf(q.ny) > 2.0f * (fabsf(q.nx) + fabsf(q.nz));
    const float liqP = 2.0f * liqTile;        // die Duenung braucht zwei Kacheln
    const float liqX = liqFlat ? floorf(camX / liqP) * liqP : 0.0f, liqZ = liqFlat ? floorf(camZ / liqP) * liqP : 0.0f;
    const bool scrolls = !liqFlat && useTex > 0 && useTex < 128 && (s_texScrollU[useTex - 1] != 0.0f || s_texScrollV[useTex - 1] != 0.0f);
    const float su = scrolls ? fmodf(s_texScrollU[useTex - 1] * timeSec, 1.0f) : 0.0f;
    const float svOff = scrolls ? fmodf(s_texScrollV[useTex - 1] * timeSec, 1.0f) : 0.0f;

    // Gemalte Mesh-Flaeche: Fassung nach der Groesse im Bild waehlen (Aufbau siehe pushMesh)
    const bool painted = (q.flags & FLAG_PAINTED) != 0 && useTex >= 128;
    float pk = 1.0f, pu = 0.0f, pv = 0.0f;
    if (painted) {
        const float r = PAINT_DENSITY * maxDepth / fovRX;
        if (r < 1.5f)      { pk = 1.0f; }
        else if (r < 3.0f) { pk = 0.5f;  pv = 2.0f / 3.0f; }
        else               { pk = 0.25f; pu = 0.5f; pv = 2.0f / 3.0f; }
    }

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
        cv[i].u  = q.u[i] - uBase + su;
        cv[i].v  = q.v[i] - vBase + svOff;
        if (painted) {
            cv[i].u = pu + pk * q.u[i];
            cv[i].v = pv + pk * q.v[i] * (2.0f / 3.0f);
        }
        if (liqFlat) {
            cv[i].u = (q.x[i] - liqX) / liqTile;
            cv[i].v = (q.z[i] - liqZ) / liqTile;
        } else if (liq && s_liqFine) {
            cv[i].u *= 12.0f / liqTile;
            cv[i].v *= 12.0f / liqTile;
        }
        if (cv[i].vz >= Z_NEAR) anyInFront = true;
        else allInFront = false;
    }
    if (!anyInFront) return;

    CamVert clipped[MAX_CLIP_VERTS];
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
    if (part && cCnt >= 3) { cCnt = clipDoor(clipped, cCnt, part); allInFront = false; }
    if (cCnt < 3) return;

    // Nur was weit ueber den Bildrand hinausragt, wird auch seitlich geschnitten (wenige Flaechen je Bild)
    const float guardX = GUARD_BAND * halfWR / fovRX, guardY = GUARD_BAND * halfHR / fovRY;
    bool overX = false, overY = false;
    for (int i = 0; i < cCnt; i++) {
        if (fabsf(clipped[i].vx) > guardX * clipped[i].vz) overX = true;
        if (fabsf(clipped[i].vy) > guardY * clipped[i].vz) overY = true;
    }
    if (overX || overY) {
        CamVert tmp[MAX_CLIP_VERTS];
        if (overX) {
            cCnt = clipGuardPlane(clipped, cCnt, tmp, guardX, 1.0f, 0.0f);
            cCnt = clipGuardPlane(tmp, cCnt, clipped, guardX, -1.0f, 0.0f);
        }
        if (overY) {
            cCnt = clipGuardPlane(clipped, cCnt, tmp, guardY, 0.0f, 1.0f);
            cCnt = clipGuardPlane(tmp, cCnt, clipped, guardY, 0.0f, -1.0f);
        }
        if (cCnt < 3) return;
    }

    const bool decal = (q.flags & 8) != 0 || (q.texId >= 128 && !(q.flags & FLAG_PAINTED));
    ScrVert sv[MAX_CLIP_VERTS];
    float minX = 1e9f, maxX = -1e9f, minY = 1e9f, maxY = -1e9f;
    for (int i = 0; i < cCnt; i++) {
        const float invZ = 1.0f / clipped[i].vz;
        const float iz   = decal ? Z_SCALE * invZ * DECAL_IZ_MUL + DECAL_IZ_ADD : Z_SCALE * invZ;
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

    if (cull) {
        float area2 = 0.0f;
        for (int i = 1; i + 1 < cCnt; i++) {
            area2 += (sv[i].x - sv[0].x) * (sv[i + 1].y - sv[0].y)
                   - (sv[i].y - sv[0].y) * (sv[i + 1].x - sv[0].x);
        }
        if (area2 <= 0.05f) return;
    }

    uint16_t useCol = baseCol;
    uint8_t shadeLvl = 7;
    if (liq && liq->kind != LIQ_LAVA) {
        // Wasser: Stufe = Neigung der Welle. In col steht statt einer Farbe die Hoehe der Kamera darueber (waterMix).
        shadeLvl = (uint8_t)(liqShade > 0 ? liqShade : 5);
        useCol = liqFlat ? (uint16_t)(clampRangeF(camY - q.cy, 0.0f, 500.0f) * 128.0f) : (uint16_t)0;
    } else if (!(q.flags & 2) && cvz > s_fogStart && !(liq && s_liqFine)) {
        int mul = 256 - (int)((cvz - s_fogStart) * s_fogSlope);
        if (mul < s_fogMin) mul = s_fogMin;
        if (useTex > 0) {
            if      (mul >= 244) shadeLvl = 7;
            else if (mul >= 216) shadeLvl = 6;
            else if (mul >= 184) shadeLvl = 5;
            else if (mul >= 152) shadeLvl = 4;
            else                 shadeLvl = 3;
        } else {
            useCol = shadeRgb565(baseCol, mul);
        }
    }

#ifdef R3D_GPU
    if (s_gpuFrame) {
        const bool image = useTex >= 128;
        static const uint8_t LIGHT[5] = { 128, 159, 191, 223, 255 };      // dieselben Stufen wie fastShadeTex565
        R3dGpu::Vert o = {};
        o.col = useCol; o.tex = image ? 0 : useTex;
        o.light = image ? (painted ? q.lum : (uint8_t)255) : LIGHT[shadeLvl >= 7 ? 4 : (shadeLvl <= 3 ? 0 : shadeLvl - 3)];
        uint8_t kind = image ? (uint8_t)(useTex - 127) : (uint8_t)0;
        if (liq) {
            kind = liq->kind == LIQ_LAVA ? R3dGpu::P_LAVA : R3dGpu::P_WATER;
            if (kind == R3dGpu::P_LAVA || !liqFlat || liq->clear <= 0.0f) o.col = 0;
        } else if (glass) {
            const GlassLook look = glassLook(q, useCol, cdx, cdy, cdz, fovRX / fmaxf(cvz, Z_NEAR));
            kind = R3dGpu::P_GLASS;
            o.col = look.mul; o.cu = look.add; o.lu = look.bend; o.flags = look.back ? R3dGpu::VF_BACK : 0;
        } else if (hd) {
            kind = R3dGpu::P_SURFACE;
            surfaceLight(q, s_surf[useTex - 1].relief, o.lu, o.lv);
            if (q.ny * q.ny > 3.0f * (q.nx * q.nx + q.nz * q.nz)) o.flags = R3dGpu::VF_FLOOR;
        }
        const bool coatOn = q.coat && allInFront && !overX && !overY && !kind == !image;
        if (coatOn) o.flags |= R3dGpu::VF_COAT;
        R3dGpu::Vert* d = R3dGpu::reserve(cCnt, kind);
        for (int i = 0; d && i < cCnt; i++) {
            d[i] = o;
            d[i].x = sv[i].x; d[i].y = sv[i].y; d[i].iz = sv[i].iz; d[i].u = clipped[i].u; d[i].v = clipped[i].v;
            if (coatOn) { d[i].cu = (uint16_t)((q.nrmX[i] + 128) * 257); d[i].cv = (uint16_t)((q.nrmY[i] + 128) * 257); }
        }
        return;
    }
#endif
#ifndef ESP_PLATFORM
    const int first = outCnt;
#endif
    bool coat = false;
#ifndef ESP_PLATFORM
    // Klarlack. Angeschnittene Flaechen am Bildrand bleiben ohne.
    coat = q.coat && allInFront && !overX && !overY;
    for (int i = 0; coat && i < nv; i++) {
        sv[i].cu = (0.5f + (float)q.nrmX[i] * (1.0f / 256.0f)) * (float)COAT_SZ;
        sv[i].cv = (0.5f + (float)q.nrmY[i] * (1.0f / 256.0f)) * (float)COAT_SZ;
    }
#endif
    for (int i = 1; i + 1 < cCnt; i++) {
        addTri2D(sv[0], sv[i], sv[i + 1], useCol, useTex, shadeLvl, rw, rh, outBuf, outCnt, outCap, coat);
    }
#ifndef ESP_PLATFORM
    if (painted && q.lum < 255) for (int i = first; i < outCnt; i++) outBuf[i].lum = q.lum;
#endif
#ifndef ESP_PLATFORM
    if (glass) {
        const GlassLook look = glassLook(q, useCol, cdx, cdy, cdz, fovRX / fmaxf(cvz, Z_NEAR));
        for (int i = first; i < outCnt; i++) {
            outBuf[i].glass = true; outBuf[i].bend = look.bend;
            outBuf[i].glassMul = look.mul; outBuf[i].glassAdd = look.add;
        }
    }
    if (hd) {
        int8_t lu, lv;
        surfaceLight(q, s_surf[useTex - 1].relief, lu, lv);
        for (int i = first; i < outCnt; i++) { outBuf[i].lightU = lu; outBuf[i].lightV = lv; outBuf[i].floor = q.ny * q.ny > 3.0f * (q.nx * q.nx + q.nz * q.nz); }
    }
#endif
}

// ----- Duenung: Wasserflaechen nahe der Kamera in Zellen zerlegen -----
static inline float swellHeight(const Swell& w, float x, float z) {
    float h = 0.0f;
    for (int i = 0; i < SWELL_N; i++) h += w.a[i] * sinf(w.kx[i] * x + w.kz[i] * z + w.ph[i]);
    return h;
}

// Zerlegt q und ruft emit(Zelle, Helligkeit) auf. false: q bleibt, wie es ist (kein Wasser, zu weit weg, nicht rechtwinklig).
// Die Zellgrenzen liegen in der Welt fest, Nachbarflaechen passen deshalb ohne Ritzen aneinander. Zum Rand des Bereichs
// hin laufen die Wellen aus, dahinter genuegt je vier mal vier Zellen eine ebene Flaeche.
template<typename Fn>
static bool splitWater(const Quad3D& q, float camX, float camZ, Fn&& emit) {
    if (q.texId < 1 || q.texId > MAX_TEX || (q.flags & 4)) return false;
    const Liquid& liq = s_liq[q.texId - 1];
    if (liq.wave <= 0.0f || !(s_texMask & (1u << (q.texId - 1)))) return false;
    float x0 = q.x[0], x1 = q.x[0], z0 = q.z[0], z1 = q.z[0];
    for (int i = 1; i < 4; i++) {
        x0 = fminf(x0, q.x[i]); x1 = fmaxf(x1, q.x[i]); z0 = fminf(z0, q.z[i]); z1 = fmaxf(z1, q.z[i]);
        if (fabsf(q.y[i] - q.y[0]) > 0.3f) return false;
    }
    for (int i = 0; i < 4; i++)
        if ((q.x[i] > x0 + 0.02f && q.x[i] < x1 - 0.02f) || (q.z[i] > z0 + 0.02f && q.z[i] < z1 - 0.02f)) return false;
    const float cell = s_liqFine ? 4.5f : 7.5f, range = s_liqFine ? 85.0f : 48.0f;
    auto dist = [&](float ax, float az, float bx, float bz) {
        const float dx = fmaxf(0.0f, fmaxf(ax - camX, camX - bx)), dz = fmaxf(0.0f, fmaxf(az - camZ, camZ - bz));
        return sqrtf(dx * dx + dz * dz);
    };
    if (dist(x0, z0, x1, z1) >= range) return false;
    const Swell& w = s_swell[q.texId - 1];
    const float y = q.y[0], blk = cell * 4.0f;
    Quad3D c = q;
    c.nx = c.nz = 0.0f; c.ny = 1.0f;
    c.flags = (uint8_t)(q.flags | 1);
    c.maxDist2 = 0.0f;
    for (float bz = floorf(z0 / blk) * blk; bz < z1; bz += blk)
        for (float bx = floorf(x0 / blk) * blk; bx < x1; bx += blk) {
            const float X0 = fmaxf(bx, x0), X1 = fminf(bx + blk, x1), Z0 = fmaxf(bz, z0), Z1 = fminf(bz + blk, z1);
            if (X1 - X0 < 0.01f || Z1 - Z0 < 0.01f) continue;
            const bool nearBy = dist(X0, Z0, X1, Z1) < range;
            const int n = nearBy ? 4 : 1;
            float xs[5], zs[5], h[5][5];
            for (int i = 0; i <= n; i++) {
                xs[i] = clampRangeF(bx + blk * (float)i / (float)n, X0, X1);
                zs[i] = clampRangeF(bz + blk * (float)i / (float)n, Z0, Z1);
            }
            for (int k = 0; k <= n; k++)
                for (int i = 0; i <= n; i++) {
                    const float dx = xs[i] - camX, dz = zs[k] - camZ;
                    const float f = nearBy ? clampRangeF((range - sqrtf(dx * dx + dz * dz)) * (2.2f / range), 0.0f, 1.0f) : 0.0f;
                    h[k][i] = (f > 0.0f) ? swellHeight(w, xs[i], zs[k]) * f : 0.0f;
                }
            for (int k = 0; k < n; k++)
                for (int i = 0; i < n; i++) {
                    const float ax = xs[i], ex = xs[i + 1], az = zs[k], ez = zs[k + 1];
                    if (ex - ax < 0.01f || ez - az < 0.01f) continue;
                    const float h00 = h[k][i], h10 = h[k][i + 1], h01 = h[k + 1][i], h11 = h[k + 1][i + 1];
                    c.x[0] = ax; c.z[0] = ez; c.y[0] = y + h01;
                    c.x[1] = ex; c.z[1] = ez; c.y[1] = y + h11;
                    c.x[2] = ex; c.z[2] = az; c.y[2] = y + h10;
                    c.x[3] = ax; c.z[3] = az; c.y[3] = y + h00;
                    c.cx = (ax + ex) * 0.5f; c.cz = (az + ez) * 0.5f; c.cy = y;
                    c.rad = 0.5f * sqrtf((ex - ax) * (ex - ax) + (ez - az) * (ez - az)) + liq.wave;
                    // Licht kommt schraeg: Die eine Seite der Welle ist heller
                    const float gx = (h10 + h11 - h00 - h01) * 0.5f / (ex - ax), gz = (h01 + h11 - h00 - h10) * 0.5f / (ez - az);
                    const int shade = 5 + (int)lrintf(clampRangeF((gx * 0.6f + gz * 0.8f) * 17.0f, -2.0f, 2.0f));
                    emit(c, shade);
                }
        }
    return true;
}

// Eine sichtbare Flaeche projizieren. flush() wird gerufen, bevor outBuf voll sein koennte.
template<typename Fn>
static inline void projectPrimitive(int qi, float camX, float camY, float camZ,
                                    float halfWR, float halfHR, float fovRX, float fovRY,
                                    float tanX, float tanY, int rw, int rh, float timeSec,
                                    Tri2D* outBuf, int& outCnt, int outCap, Fn&& flush) {
    const Quad3D& q = s_quads[qi];
    // Innenraum und Aussenwelt getrennt: was von hier aus nie zu sehen ist, gar nicht erst rechnen
    const bool door = s_portal.on && qi < s_quadCnt;
    if (door) {
        if ((q.cy < s_portal.splitY) != (s_passGroup == 1)) return;
    } else if (s_viewGroup != 1 && qi < s_quadCnt && ((q.flags & FLAG_INTERIOR) != 0) != (s_viewGroup == 2)) return;
    auto one = [&](const Quad3D& c, int shade) {
        int from = 0, to = 0;
        if (door) {                                        // liegt die Flaeche ueberhaupt hinter dem Tor und in der Oeffnung?
            const float dx = c.cx - camX, dy = c.cy - camY, dz = c.cz - camZ;
            const float vx = dx * s_rx + dy * s_ry + dz * s_rz, vy = dx * s_ux + dy * s_uy + dz * s_uz, vz = dx * s_fx + dy * s_fy + dz * s_fz;
            bool in = true;
            for (int k = 0; k < 5 && in; k++) in = s_doorPl[k][0] * vx + s_doorPl[k][1] * vy + s_doorPl[k][2] * vz + s_doorPl[k][3] > -c.rad;
            if (s_passFar) { if (!in) return; from = to = 6; }
            else if (in) { from = 1; to = 5; }
        }
        for (int part = from; part <= to; part++) {
            if (outCnt > outCap - (part ? MAX_PORTAL_TRIS : MAX_PRIM_TRIS)) flush();
            projectQuad(c, shade, camX, camY, camZ, halfWR, halfHR, fovRX, fovRY, tanX, tanY, rw, rh, timeSec, outBuf, outCnt, outCap, part);
        }
    };
#ifdef R3D_GPU
    Quad3D moved;
    if (s_gpuFrame && swayQuad(qi, moved)) { one(moved, 0); return; }
#endif
    if (!splitWater(q, camX, camZ, one)) one(q, 0);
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
            projectPrimitive(s_visQuads[idx], s_jobCamX, s_jobCamY, s_jobCamZ,
                             s_jobHalfWR, s_jobHalfHR, s_jobFovRX, s_jobFovRY,
                             s_jobTanX, s_jobTanY, s_rw, s_rh, s_jobTimeSec,
                             local, localCnt, WORKER_TRI_CAP, flushLocal);
            if (s_triCntAtomic.load(std::memory_order_relaxed) >= MAX_TRIS) break;
        }
        if (s_triCntAtomic.load(std::memory_order_relaxed) >= MAX_TRIS) break;
    }
    flushLocal();
}

int addProp(const DecodedPng* png, float wx, float wy, float wz,
             float worldH, float maxDist, bool flipX) {
    ensureQuads();
    if (!s_props || s_propCnt >= MAX_PROPS || !png || !png->rgb || !png->alpha) return -1;
    StaticProp& p = s_props[s_propCnt++];
    p.png      = png;
    p.wx       = wx;
    p.wy       = wy;
    p.wz       = wz;
    p.worldH   = worldH;
    p.maxDist2 = (maxDist > 0.0f) ? (maxDist * maxDist) : 0.0f;
    p.flipX    = flipX;
    p.hidden   = false;
    return s_propCnt - 1;
}

void setPropHidden(int index, bool hidden) {
    if (s_props && index >= 0 && index < s_propCnt) s_props[index].hidden = hidden;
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
    if (outW <= 0 || s_propCnt <= 0 || !s_props || s_viewGroup == 2) return; // Bilder stehen nur draussen
    const float tanX = ((float)outW * 0.5f) / s_fov;
    for (int pi = 0; pi < s_propCnt; pi++) {
        const StaticProp& pr = s_props[pi];
        if (pr.hidden) continue;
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
                            float rotDeg = 0.0f, float wide = 1.0f) {
    (void)outW;
    if (!png.rgb || !png.alpha || png.w <= 0 || png.h <= 0) return false;
    float cxF = 0, byF = 0, vz = 0, scF = 0;
    if (!project(wx, wy, wz, cxF, byF, vz, scF)) return false;

    const float scale = (worldH * scF) / (float)png.h;
    if (scale < 0.04f || scale > SPRITE_MAX_SCALE) return false;

    const float scaleX = scale * wide;      // Breite getrennt (Karts werden beim Drehen schmaler)
    const int sw = (int)lrintf((float)png.w * scaleX);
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

    int step = (int)(65536.0f / scaleX);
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
    outSp.scaleX  = scaleX;
    outSp.invSh   = 1.0f / (float)sh;
    outSp.rotDeg  = rotDeg;
    outSp.flipX   = flipX;
    return true;
}

#ifdef R3D_GPU
// ----- Fuer die Schatten der Grafikeinheit: Dreiecke der Strecke (nur neu, wenn sie sich aendert) und der Karts (jedes Bild) -----
static std::vector<float> s_worldTris, s_dynTris;
static uint32_t s_worldTrisRev = 0;

static void pushTris(std::vector<float>& out, const Quad3D& q) {
    if (q.texId && q.texId <= MAX_TEX && s_liq[q.texId - 1].kind != LIQ_NONE) return;
    static const int AT[6] = { 0, 1, 2, 0, 2, 3 };
    for (int i = 0; i < ((q.flags & 4) ? 3 : 6); i++) { const int c = AT[i]; out.insert(out.end(), { q.x[c], q.y[c], q.z[c] }); }
}

static void collectDyn(bool karts) {
    s_dynTris.clear();
    if (!s_gpuFrame || !R3dGpu::lightOn()) return;
    for (int i = s_quadCnt; i < s_quadCnt + s_dynCnt; i++) pushTris(s_dynTris, s_quads[i]);
    if (!karts) return;
    std::vector<float> at;
    for (const KartInst& k : s_kartInst) {
        const MeshDef& m = s_meshes[k.id - 1];
        const float sy = sinf(k.yaw), cy = cosf(k.yaw), sp = sinf(k.pitch), cp = cosf(k.pitch), sr = sinf(k.roll), cr = cosf(k.roll);
        const float M[9] = { cy * cr + sy * sp * sr, -cy * sr + sy * sp * cr, sy * cp,  cp * sr, cp * cr, -sp,  -sy * cr + cy * sp * sr, sy * sr + cy * sp * cr, cy * cp };
        at.resize((size_t)m.vCnt * 3);
        const float* V = s_meshV + (size_t)m.v0 * 3;
        const float o[3] = { k.x, k.y, k.z };
        for (int i = 0; i < m.vCnt; i++, V += 3)
            for (int r = 0; r < 3; r++) at[(size_t)i * 3 + r] = o[r] + k.scale * (M[r * 3] * V[0] + M[r * 3 + 1] * V[1] + M[r * 3 + 2] * V[2]);
        for (int f = 0; f < m.fCnt; f++) {
            const MeshFace& mf = s_meshF[m.f0 + f];
            static const int C[6] = { 0, 1, 2, 0, 2, 3 };
            for (int i = 0; i < (mf.v[3] == 0xFFFFu ? 3 : 6); i++) { const float* p = &at[(size_t)mf.v[C[i]] * 3]; s_dynTris.insert(s_dynTris.end(), p, p + 3); }
        }
    }
}

static R3dGpu::WorldGeo worldGeo() {
    if (s_worldTrisRev != s_worldRev) {
        s_worldTrisRev = s_worldRev;
        s_worldTris.clear();
        for (int i = 0; i < s_quadCnt; i++) pushTris(s_worldTris, s_quads[i]);
    }
    return { s_worldTris.data(), (int)(s_worldTris.size() / 3), s_worldRev, s_dynTris.data(), (int)(s_dynTris.size() / 3) };
}
#endif

#ifndef ESP_PLATFORM
// Rechnet die aufgestellten Kart-Teile um, nur die der Kamera zugewandten Flaechen
//! Ein Teil aufstellen, die sichtbaren Flaechen ab s_quads[at]. Liefert, wie viele es sind.
static int placeKart(const KartInst& k, int at, float camX, float camY, float camZ) {
    const int from = at;
    const MeshDef& m = s_meshes[k.id - 1];
    const float sy = sinf(k.yaw), cy = cosf(k.yaw), sp = sinf(k.pitch), cp = cosf(k.pitch), sr = sinf(k.roll), cr = cosf(k.roll);
    const float m00 = cy * cr + sy * sp * sr,  m01 = -cy * sr + sy * sp * cr, m02 = sy * cp;
    const float m10 = cp * sr,                 m11 = cp * cr,                 m12 = -sp;
    const float m20 = -sy * cr + cy * sp * sr, m21 = sy * sr + cy * sp * cr,  m22 = cy * cp;
    // Kamera im Mass des Teils
    const float inv = 1.0f / k.scale, dx = (camX - k.x) * inv, dy = (camY - k.y) * inv, dz = (camZ - k.z) * inv;
    const float ex = m00 * dx + m10 * dy + m20 * dz, ey = m01 * dx + m11 * dy + m21 * dz, ez = m02 * dx + m12 * dy + m22 * dz;
    const float strength = (k.shade > 0.0f) ? k.shade : 0.40f;
    const float* V = s_meshV + (size_t)m.v0 * 3;
    const float* T = (k.paintTex && m.hasUv) ? s_meshUv + (size_t)m.v0 * 2 : nullptr;
    const float* P = &s_kartPlane[(size_t)(m.f0 - MAX_MESH_FACES) * 4];
    const float* N = &s_kartNormal[(size_t)(m.v0 - MAX_MESH_VERTS) * 3];
    const float far2 = COAT_FAR * COAT_FAR;
    const bool coat = m.coat && (s_fxMask & FX_COAT) && (camX - k.x) * (camX - k.x) + (camZ - k.z) * (camZ - k.z) < far2;
    for (int f = 0; f < m.fCnt; f++, P += 4) {
        if (P[0] * ex + P[1] * ey + P[2] * ez <= P[3]) continue;
        Quad3D& q = s_quads[at++];
        const MeshFace& mf = s_meshF[m.f0 + f];
        const int nv = (mf.v[3] == 0xFFFFu) ? 3 : 4;
        bool paint = T != nullptr;
        float sx = 0.0f, sy2 = 0.0f, sz = 0.0f;
        for (int i = 0; i < 4; i++) {
            const int vi = (int)mf.v[(i < nv) ? i : 2];
            const float* p = V + (size_t)vi * 3;
            const float x = p[0] * k.scale, y = p[1] * k.scale, z = p[2] * k.scale;
            q.x[i] = k.x + m00 * x + m01 * y + m02 * z;
            q.y[i] = k.y + m10 * x + m11 * y + m12 * z;
            q.z[i] = k.z + m20 * x + m21 * y + m22 * z;
            q.u[i] = q.v[i] = 0.0f;
            if (paint) { if (T[vi * 2] < 0.0f) paint = false; else { q.u[i] = T[vi * 2]; q.v[i] = T[vi * 2 + 1]; } }
            if (i < nv) { sx += q.x[i]; sy2 += q.y[i]; sz += q.z[i]; }
        }
        const float n1 = 1.0f / (float)nv;
        q.cx = sx * n1; q.cy = sy2 * n1; q.cz = sz * n1;
        float r2 = 0.0f;
        for (int i = 0; i < nv; i++) {
            const float ax = q.x[i] - q.cx, ay = q.y[i] - q.cy, az = q.z[i] - q.cz, d2 = ax * ax + ay * ay + az * az;
            if (d2 > r2) r2 = d2;
        }
        q.rad = sqrtf(r2) + 0.05f;
        q.nx = m00 * P[0] + m01 * P[1] + m02 * P[2];
        q.ny = m10 * P[0] + m11 * P[1] + m12 * P[2];
        q.nz = m20 * P[0] + m21 * P[1] + m22 * P[2];
        q.col = shadeRgb565(mf.col, sunShade(q.nx, q.ny, q.nz, strength));
        q.maxDist2 = 0.0f;
        q.flags = (uint8_t)((nv == 3 ? 4 : 0) | (paint ? FLAG_PAINTED : 0));
        q.coat = coat ? 1 : 0;
        q.glass = 0;                                            // der Platz kann vorher ein Edelstein gewesen sein
        for (int i = 0; coat && i < 4; i++) {
            const float* n = N + (size_t)mf.v[(i < nv) ? i : 2] * 3;
            // Scharfe Kante: dort gilt die Flaeche selbst, sonst liefe der Glanz um die Ecke
            if (n[0] * P[0] + n[1] * P[1] + n[2] * P[2] < 0.80f) n = P;
            const float wx = m00 * n[0] + m01 * n[1] + m02 * n[2], wy = m10 * n[0] + m11 * n[1] + m12 * n[2], wz = m20 * n[0] + m21 * n[1] + m22 * n[2];
            q.nrmX[i] = (int8_t)(clampRangeF(wx * s_rx + wy * s_ry + wz * s_rz, -1.0f, 1.0f) * 126.0f);
            q.nrmY[i] = (int8_t)(clampRangeF(wx * s_ux + wy * s_uy + wz * s_uz, -1.0f, 1.0f) * 126.0f);
        }
        q.texId = paint ? k.paintTex : 0;
        q.lum = (paint && strength >= PAINT_SHADE) ? (uint8_t)std::min(255, sunShade(q.nx, q.ny, q.nz, strength)) : 255;
    }
    return at - from;
}

//! Naechstes freies Teil nehmen, bis alle stehen. Laeuft auf allen Threads zugleich.
static void kartWork() {
    while (true) {
        const int i = s_nextKart.fetch_add(1, std::memory_order_acq_rel);
        if (i >= (int)s_kartInst.size()) break;
        s_kartRange[i].count = placeKart(s_kartInst[i], s_kartRange[i].start, s_kartCam[0], s_kartCam[1], s_kartCam[2]);
    }
}

#ifdef R3D_GPU
#include "LuaRenderer3DStatic.h"
static bool s_kaOn = false;                                    // dieses Fenster: Karts rechnet die Grafikeinheit
#endif

//! Alle Teile der 3D-Karts dieses Bildes hinter die bewegten Meshes stellen. Wo sie liegen, steht danach in s_kartRange:
//! Jedes Teil hat seinen eigenen Abschnitt, so gross wie alle seine Flaechen. Deshalb koennen die Threads sich nicht stoeren.
static void placeKarts(float camX, float camY, float camZ) {
    s_kartRange.clear();
#ifdef R3D_GPU
    s_kaOn = s_gpuFrame && !s_onlyMeshes && !s_kartInst.empty() && R3dGpu::staticReady() && pickKarts();
    collectDyn(!s_kaOn);
#endif
    if (s_kartInst.empty()) return;
#ifdef R3D_GPU
    if (s_gpuFrame && R3dGpu::furOn()) pushFur();
    if (s_kaOn) { s_kartInst.clear(); return; }
#endif
    const int first = s_quadCnt + s_dynCnt, end = std::min(MAX_QUADS, s_quadCnt + MAX_DYN_QUADS);
    int at = first;
    for (const KartInst& k : s_kartInst) {
        s_kartRange.push_back({ at, 0 });
        at += s_meshes[k.id - 1].fCnt;
    }
    if (at <= end && !s_pipeInFlight) {
        ensureWorker();
        s_kartCam[0] = camX; s_kartCam[1] = camY; s_kartCam[2] = camZ;
        s_nextKart.store(0, std::memory_order_release);
        runDualPhase(5, []() { kartWork(); }, true);
    } else {                                               // zu viele fuer eigene Abschnitte: nacheinander und lueckenlos
        at = first;
        for (size_t i = 0; i < s_kartInst.size() && at + s_meshes[s_kartInst[i].id - 1].fCnt <= end; i++) {
            s_kartRange[i] = { at, placeKart(s_kartInst[i], at, camX, camY, camZ) };
            at += s_kartRange[i].count;
        }
    }
    s_kartInst.clear();
}
#endif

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
    setViewCone(tanX, tanY);
#ifndef ESP_PLATFORM
    placeKarts(camX, camY, camZ);
#endif
    const float timeSec = (float)millis() * 0.001f;

#ifndef ESP_PLATFORM
    s_atmoNow = timeSec;
    bool sameSky = false;                                      // geteiltes Bild: die Wolken ruecken einmal je Bild vor, nicht je Fenster
#ifdef R3D_GPU
    sameSky = s_gpuFrame && s_dome.ready && R3dGpu::opened();
#endif
    if (!s_onlyMeshes && s_dome.on && !sameSky) domeStep(s_atmo.level >= 2 ? 6 : 3);
#endif
    if (!s_onlyMeshes && s_skyPano && s_skyPano->rgb && s_skyPano->w > 0 && s_skyPano->h > 0) {
        const float horizF = halfHR + tanf(pitch) * fovRY + s_skyHorizonBias * (float)rh;
        // Hohe Fenster (Splitscreen nebeneinander) zeigen mehr Himmel: Panorama strecken, sonst endet es sichtbar
        int panoH = (int)lrintf((float)rh * (rh * 4 > rw * 3 ? 0.68f : 0.44f));
        if (panoH < 24) panoH = 24;
        const int botY = (int)lrintf(horizF) + panoH / 6;
#ifndef ESP_PLATFORM
        if (s_dome.on) panoH = panoH * DOME_H / LAND_H;      // die Kuppel reicht ueber dem Panorama weiter
#endif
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
#ifndef ESP_PLATFORM
        if (s_dome.on) domePrepareView(yaw, halfFovX, rw);
#endif
    } else {
        s_skyUsePano  = false;
    }

    if (!s_onlyMeshes) updateLiquids(timeSec, rh, halfHR, fovRY, yaw, pitch);
#ifndef ESP_PLATFORM
    s_jobHalfWR = halfWR; s_jobHalfHR = halfHR; s_jobFovRX = fovRX; s_jobFovRY = fovRY;     // auch fuer die Belaege
    if (s_fxMask & FX_COAT) coatPrepare();
#endif

    ensureWorker();
    if (s_portal.on && (s_onlyMeshes || !prepareDoor(camX, camY, camZ))) s_portal.on = false;      // Kamera schon durch
    // Mit Tor zuerst der andere Raum mit umgerechneter Kamera, dann der Raum der Karts und alles Bewegliche
#ifdef R3D_GPU
    s_stOn = s_gpuFrame && !s_portal.on && s_gridReady && s_quadCnt > 0 && !s_onlyMeshes && R3dGpu::staticReady();
    if (s_stOn) buildStatic();
    if (s_stOn || s_kaOn) pickStatic(fovRY, s_stOn);
#endif
    const float homeX = camX, homeY = camY, homeZ = camZ;
    for (int pass = s_portal.on ? 0 : 1; pass < 2 && s_visQuads; pass++) {
        s_visQuadCnt = 0;
        if (s_portal.on) {
            const Portal& P = s_portal;
            const float a = pass == 0 ? yaw + P.dyaw : yaw;
            const float sa = sinf(a), ca = cosf(a);
            s_fx = sa * cp; s_fz = ca * cp; s_rx = ca; s_rz = -sa; s_ux = -sa * sp; s_uz = -ca * sp;
            if (pass == 0) {
                const float sd = sinf(P.dyaw), cd = cosf(P.dyaw), dx = homeX - P.x, dz = homeZ - P.z;
                camX = P.ox + dx * cd + dz * sd; camY = P.oy + homeY - P.y; camZ = P.oz - dx * sd + dz * cd;
            } else { camX = homeX; camY = homeY; camZ = homeZ; }
            s_passFar   = (pass == 0) != P.kartFar;          // der andere Raum liegt hinter dem Tor, solange das Kart davor ist
            s_passGroup = s_passFar ? 1 - P.nearGroup : P.nearGroup;
        }
        if (s_onlyMeshes) {
            // nur, was gleich unten angehaengt wird
        } else if (s_gridReady && s_quadCnt > 0 && s_gridRefs) {
            uint32_t seen[(MAX_QUADS + 31) >> 5] = {};
#ifdef R3D_GPU
            const int* cellOff = s_stOn ? s_restOff : s_cellOff;
            const uint16_t* gridRefs = s_stOn ? s_restRefs.data() : s_gridRefs;
            const int gridRefCnt = s_stOn ? (int)s_restRefs.size() : s_gridRefCnt;
            for (size_t g = 0; s_stOn && g < s_restGlobal.size(); g++) s_visQuads[s_visQuadCnt++] = s_restGlobal[g];
            for (size_t g = 0; s_stOn && g < s_nearBent.size() && s_visQuadCnt < MAX_QUADS; g++) s_visQuads[s_visQuadCnt++] = s_nearBent[g];
            const int globalCnt = s_stOn ? 0 : s_globalCnt;
#else
            const auto& cellOff = s_cellOff;
            const auto& gridRefs = s_gridRefs;
            const int gridRefCnt = s_gridRefCnt, globalCnt = s_globalCnt;
#endif
            for (int g = 0; g < globalCnt; g++) {
                const int qi = s_globalIdx[g];
                seen[qi >> 5] |= (1u << (qi & 31));
                if (s_visQuadCnt < MAX_QUADS) s_visQuads[s_visQuadCnt++] = (QuadRef)qi;
            }
            for (int ci = 0; ci < GRID_CELLS; ci++) {
                const int i0 = cellOff[ci];
                const int i1 = cellOff[ci + 1];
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
                if (outsideView(cvx, cvy, cvz, rad)) continue;

                for (int ri = i0; ri < i1 && ri < gridRefCnt; ri++) {
                    const int qi = gridRefs[ri];
                    const uint32_t bit = 1u << (qi & 31);
                    if (seen[qi >> 5] & bit) continue;
                    seen[qi >> 5] |= bit;
                    if (s_visQuadCnt < MAX_QUADS) s_visQuads[s_visQuadCnt++] = (QuadRef)qi;
                }
            }
        } else {
            for (int qi = 0; qi < s_quadCnt && s_visQuadCnt < MAX_QUADS; qi++) {
                s_visQuads[s_visQuadCnt++] = (QuadRef)qi;
            }
        }

        // Bewegliche Meshes dieses Bildes anhaengen; sie gelten nur fuer genau ein render()
        for (int d = 0; pass == 1 && d < s_dynCnt && s_visQuadCnt < MAX_QUADS; d++) {
            s_visQuads[s_visQuadCnt++] = (QuadRef)(s_quadCnt + d);
        }
#ifndef ESP_PLATFORM
        if (pass == 1) for (const KartRange& k : s_kartRange)
            for (int d = 0; d < k.count && s_visQuadCnt < MAX_QUADS; d++) s_visQuads[s_visQuadCnt++] = (QuadRef)(k.start + d);
#endif
        if (pass == 1) s_dynCnt = 0;

        // Laeuft im Pipeline-Betrieb noch die Rasterung des Vorbilds auf Kern 0, ist der
        // Worker belegt: dann projiziert Kern 1 allein (der Worker hilft dort nicht mit).
        if (s_visQuadCnt >= R3D_P1_MIN_PARALLEL_QUADS && !s_pipeInFlight) {
            s_jobCamX = camX; s_jobCamY = camY; s_jobCamZ = camZ;
            s_jobHalfWR = halfWR; s_jobHalfHR = halfHR;
            s_jobFovRX = fovRX; s_jobFovRY = fovRY;
            s_jobTanX = tanX; s_jobTanY = tanY; s_jobTimeSec = timeSec;
            s_nextQuad.store(0, std::memory_order_release);
            s_triCntAtomic.store(s_triCnt, std::memory_order_release);
            runDualPhase(2, []() { processVisQuadsWorker(0); }, true);
            s_triCnt = s_triCntAtomic.load(std::memory_order_acquire);
            if (s_triCnt > MAX_TRIS) s_triCnt = MAX_TRIS;
        } else {
            for (int idx = 0; idx < s_visQuadCnt; idx++) {
                projectPrimitive(s_visQuads[idx], camX, camY, camZ,
                                 halfWR, halfHR, fovRX, fovRY, tanX, tanY,
                                 rw, rh, timeSec, s_tris, s_triCnt, MAX_TRIS, []() {});
            }
        }
    }

    s_portal.on = false;
    s_drawnTris = s_triCnt;
    const int nBands = (rh + bandH - 1) / bandH;
    for (int b = 0; b < nBands && b < MAX_BANDS; b++) s_bandHead[b] = -1;
    s_binCnt = 0;

    // Front-to-Back Counting Sort + Band-Binning. Fach 1: klares Wasser, kommt nach allem Festen. Fach 0: Edelsteine.
    if (s_triCnt > 0 && s_sortOrder && s_binTri && s_binNext) {
        // Tiefe in Achtel-Oktaven: Mit gleich breiten Faechern lag alles jenseits von rund 27 Einheiten ungeordnet in
        // einem einzigen, und ferne Flaechen wurden mehrfach uebermalt.
        constexpr int BUCKETS = 90;
        int bCnt[BUCKETS] = {};
        auto bucket = [](const Tri2D& t) {
#ifndef ESP_PLATFORM
            if (t.glass) return 0;
#endif
            if (isClearWater(t.texId)) return 1;
            const float iz = (float)t.maxIz + 1.0f;
            uint32_t bits;
            memcpy(&bits, &iz, 4);
            const int k = (int)(bits >> 20) - ((127 + 5) << 3);
            return k < 0 ? 2 : (k > BUCKETS - 3 ? BUCKETS - 1 : k + 2);
        };
        for (int ti = 0; ti < s_triCnt; ti++) {
            int bk = bucket(s_tris[ti]);
            bCnt[bk]++;
        }
        int bOff[BUCKETS];
        int acc = 0;
        for (int bk = BUCKETS - 1; bk >= 0; bk--) {
            bOff[bk] = acc;
            acc += bCnt[bk];
        }
        for (int ti = 0; ti < s_triCnt; ti++) {
            int bk = bucket(s_tris[ti]);
            s_sortOrder[bOff[bk]++] = (uint16_t)ti;
        }
#ifndef ESP_PLATFORM
        // Edelsteine von hinten nach vorn, bei gleicher Tiefe in fester Reihenfolge, sonst flimmern sie
        std::sort(s_sortOrder + (s_triCnt - bCnt[0]), s_sortOrder + s_triCnt, [](TriRef a, TriRef b) {
            const Tri2D& p = s_tris[a]; const Tri2D& q = s_tris[b];
            if (p.maxIz != q.maxIz) return p.maxIz < q.maxIz;
            return (p.y0 != q.y0) ? p.y0 < q.y0 : (p.x1 != q.x1 ? p.x1 < q.x1 : p.glassAdd < q.glassAdd);
        });
#endif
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
                s_binTri[node]  = (TriRef)ti;
                s_binNext[node] = s_bandHead[b];
                s_bandHead[b]   = (int32_t)node;
            }
        }
    }
    s_jobBands = (nBands <= MAX_BANDS) ? nBands : MAX_BANDS;
}

#ifndef ESP_PLATFORM
// ===== Nachbearbeitung (Bausteine in LuaRenderer3DFx.h) =====
static uint32_t s_fxUs = 0;
static bool s_atmoFrame = false;             // dieses Bild bekommt Tageslicht und Lampen

static void fxPhase(void (*rows)(int, int)) {
    s_fxRows = rows;
    s_nextBand.store(0, std::memory_order_release);
    runDualPhase(4, []() { fxWork(); }, true);
}

// Bildzeilen 0..h auf allen Kernen bearbeiten, ausserhalb eines laufenden Bildes
static void runRows(int h, void (*rows)(int, int)) {
    if (s_pipeInFlight || s_workerCount <= 0) { rows(0, h); return; }
    s_fxJob.h = h;
    fxPhase(rows);
}

// Zweiter Durchlauf: alles, was nur die eigene Bildzeile veraendert, hintereinander fuer dieselben Zeilen
static void fxCombineRows(int y0, int y1) {
    if (s_fxJob.ao) { fxAoBlur(y0, y1); fxAoApplyRows(y0, y1); }
    if (s_fxJob.light) atmoRows(y0, y1);
    if (s_fxJob.shrink) fxShrinkRows(y0, y1);
}

// Vor dem Zeichnen: Puffer in Bildgroesse bereitstellen, wenn ein Effekt sie braucht
static void fxBegin(int w, int h, bool possible) {
    s_atmoFrame = possible && atmoOn() && w >= 64 && h >= 64;
    s_fxFrame = s_atmoFrame || (possible && (s_fxMask & (FX_AO | FX_REFLECT)) && w >= 64 && h >= 64);
    s_atmoInBand = s_atmoFrame && !(s_fxMask & FX_AO);     // die Verdeckung braucht vorher das ganze Bild
    s_fxAnyGloss.store(false, std::memory_order_relaxed);
    if (!s_fxFrame) return;
    const size_t n = (size_t)w * h;
    if (s_fxZ.size() < n) s_fxZ.resize(n);
    if ((s_fxMask & FX_AO) && s_fxAo.size() < n / 4) { s_fxAo.resize(n / 4); s_fxAoTmp.resize(n / 4); }
    if ((s_fxMask & FX_REFLECT) && s_fxGloss.size() < n) { s_fxGloss.resize(n); s_fxHalf.resize(n / 4); s_fxQuarter.resize(n / 16); }
    s_fxJob = { s_jobFb, w, h, s_jobHalfWR, s_jobHalfHR, s_jobFovRX };
    if (s_atmoFrame) { atmoPrepare(w, h); rippleStep(s_atmoNow); }
}

static void fxFinish(uint16_t* fb, int w, int h) {
    s_fxUs = 0;
    if (!s_fxFrame) return;
    const uint32_t t0 = micros();
    FxJob& J = s_fxJob;
    J.ao = (s_fxMask & FX_AO) != 0;
    J.light = s_atmoFrame && !s_atmoInBand;
    J.mirror = (s_fxMask & FX_REFLECT) && s_fxAnyGloss.load(std::memory_order_relaxed);
    if (J.ao) fxPhase(fxAoRows);
    J.shrink = J.mirror && !s_atmoFrame;
    if (J.ao || J.light || J.shrink) fxPhase(fxCombineRows);
    // Licht vor der Spiegelung: So stehen Scheinwerfer und Laternen auch im nassen Boden
    if (s_atmoFrame) {
        starsDraw(fb, w, h, s_atmoNow);
        panesDraw(fb, w, h, s_jobFovRX, s_jobHalfWR, s_jobHalfHR, s_atmoNow);
        glowsDraw(fb, w, h, s_jobFovRX, s_jobHalfWR, s_jobHalfHR, false);
        if (J.mirror) fxPhase(fxShrinkRows);
    }
    if (J.mirror) fxPhase(fxReflectRows);
    s_fxFrame = false;
    s_fxUs = micros() - t0;
}
#endif

#ifdef R3D_GPU
//! Warum dieses Bild nicht ueber die Grafikeinheit laufen kann, nullptr = es geht
static const char* gpuReason(bool expand) {
    if (!s_gpuWanted)      return "aus";
    if (s_onlyMeshes)      return "freigestellte Modelle";
    if (expand)            return "halbe Aufloesung";
    if (!R3dGpu::ready())  return R3dGpu::info();
    return nullptr;
}
static char s_gpuWhy[160] = "aus";

// Zweite Haelfte des Zeichnens, statt der Streifen auf dem Prozessor
static int s_gpuCell = 0, s_gpuZw = 0;
static bool s_liqWasGpu = false;             // die Farbtabellen des Prozessors sind veraltet

// Was die Grafikeinheit ausser den Flaechen wissen muss: Belaege, Wasser, Licht, Himmel
static R3dGpu::Look s_gpuLook;
static R3dGpu::DomeIn s_gpuDome;

static void gpuLook(R3dGpu::Frame& f, int w, int h) {
    R3dGpu::Camera& C = f.cam;
    C = { { s_camX, s_camY, s_camZ }, { s_rx, s_ry, s_rz }, { s_ux, s_uy, s_uz }, { s_fx, s_fy, s_fz }, s_jobHalfWR, s_jobHalfHR, s_jobFovRX,
          atan2f(s_fx, s_fz), asinf(clampRangeF(s_fy, -1.0f, 1.0f)), s_atmoNow };
    R3dGpu::Look& L = s_gpuLook;
    L = R3dGpu::Look();
    f.look = &L;
    s_atmoFrame = atmoOn();
    L.fx = s_fxMask;
    L.atmo = s_atmoFrame;
    s_fxJob = { nullptr, w, h, s_jobHalfWR, s_jobHalfHR, s_jobFovRX, false, false, false, false };
    if (s_atmoFrame) {
        cloudMapEnsure();
        if (s_atmo.lamps > 0.0f) lampRects(w, h); else s_lampCnt = 0;
        rippleStep(s_atmoNow);
    }
    const auto rgb4 = [](uint16_t c, float* o) { rgbOf(c, o); };
    if (s_fxMask & FX_SURFACE) {
        groundEnsure();
        L.macro = s_groundMacro; L.pool = s_groundPool;
        for (int i = 0; i < MAX_TEX; i++) {
            const Surface& S = s_surf[i];
            if (!S.tex || S.kind == SURF_NONE) continue;
            const float wet = (s_fxMask & FX_REFLECT) || s_wetness > 0.0f || S.wet > 0.0f ? surfaceWetness(S) : 0.0f;
            L.surf[i] = S.tex; L.surfRev[i] = S.hash | 1u;
            L.surfP[i][0] = (float)S.gloss; L.surfP[i][1] = wet;
            L.surfP[i][2] = s_wetness > 0.0f ? s_wetness * SURF_SOAK[S.kind] * 20.0f : 0.0f; L.surfP[i][3] = s_atmoFrame && s_rippleOn ? 1.0f : 0.0f;
        }
        if (s_atmoFrame && s_rippleOn) L.ripple = &s_ripple[0][0];
        if (s_atmoFrame && s_cloudMap[1]) { L.cloud = s_cloudMap[1]; L.cloudP[0] = s_atmo.shadow; L.cloudP[1] = s_atmo.cloud; L.cloudP[2] = s_atmo.driftX; L.cloudP[3] = s_atmo.driftZ; }
    }
    if (s_fxMask & FX_COAT) L.coat = s_coatEnv;
    const float yaw = C.yaw;
    for (int i = 0; i < MAX_TEX && s_liqF; i++) {
        const Liquid& q = s_liq[i];
        if (q.kind == LIQ_NONE) continue;
        if (!L.liquids) {
            L.liquids = true;
            L.slopeX = s_liqF->sx; L.slopeZ = s_liqF->sz; L.web = s_liqF->web[0];
            float sky[16][3];
            skyTowards(yaw, sky);
            for (int k = 0; k < 16; k++) for (int m = 0; m < 3; m++) L.sky[k][m] = sky[k][m];
            float daz = atan2f(s_sunX, s_sunZ) - yaw;
            daz = atan2f(sinf(daz), cosf(daz));
            L.sunWater[0] = (s_sunStrength > 0.0f && s_skyUsePano) ? expf(-daz * daz * 3.2f) : 0.0f;
            L.sunWater[1] = asinf(clampRangeF(s_sunY, -1.0f, 1.0f));
        }
        for (int k = 0; k < 2; k++) { L.liqOff[i][k * 2] = s_liqF->offU[i][k] / 256.0f; L.liqOff[i][k * 2 + 1] = s_liqF->offV[i][k] / 256.0f; }
        rgb4(q.deep, L.liqDeep[i]); rgb4(q.light, L.liqLight[i]);
        L.liqPar[i][0] = (float)q.kind; L.liqPar[i][1] = q.wave; L.liqPar[i][2] = q.clear;
        if (q.kind == LIQ_LAVA) {                                // Mischfarbe fuer die Ferne
            float avg[3];
            rgbOf(s_texAvg[i], avg);
            L.liqDeep[i][3] = avg[0]; L.liqLight[i][3] = avg[1]; L.liqPar[i][3] = avg[2];
        }
        const Swell& sw = s_swell[i];
        for (int k = 0; k < SWELL_N && q.wave > 0.0f; k++) { L.swellPh[i][k] = sw.ph[k]; L.swellG[i][k] = sw.a[k] * (sw.kx[k] * sinf(yaw) + sw.kz[k] * cosf(yaw)) * 460.0f; }
    }
    L.wetMin = 0.12f + 0.20f * fmaxf(s_wetness, 0.0f);
    const float sf = s_sunX * s_fx + s_sunY * s_fy + s_sunZ * s_fz;
    if (s_skyUsePano && s_sunStrength > 0.0f && sf > 0.05f && s_sunGlint > 0.02f) {
        L.sun[0] = s_jobHalfWR + s_jobFovRX * (s_sunX * s_rx + s_sunY * s_ry + s_sunZ * s_rz) / sf;
        L.sun[1] = s_jobHalfHR - s_jobFovRX * (s_sunX * s_ux + s_sunY * s_uy + s_sunZ * s_uz) / sf;
        L.sun[2] = s_sunGlint;
        rgb4(s_sunGlintCol, L.sunCol);
    }
    if (s_atmoFrame) {
        const Atmo& A = s_atmo;
        for (int k = 0; k < 3; k++) { L.light[k] = A.light[k]; L.haze[k] = A.haze[k]; L.glow[k] = A.glow[k]; }
        L.hazeP[0] = A.hazeStart; L.hazeP[1] = fmaxf(A.hazeLen, 0.1f); L.hazeP[2] = A.hazeMax; L.discAz = A.discAz;
        for (int i = 0; i < s_lampCnt && i < R3dGpu::LAMPS; i++) {
            const Lamp& S = s_lamps[i];
            R3dGpu::LampIn& o = L.lamps[L.lampCnt++];
            for (int k = 0; k < 3; k++) { o.p[k] = S.p[k]; o.d[k] = S.d[k]; o.col[k] = LAMP_COL[S.kind][k] * S.power; }
            o.range = S.range; o.spread = fmaxf(S.spread, 0.0f); o.tail = S.kind == LAMP_TAIL ? 1.0f : 0.0f;
            o.x0 = S.x0; o.x1 = S.x1; o.y0 = S.y0; o.y1 = S.y1;
        }
    }
    if (s_dome.on && s_dome.ready && s_skyUsePano) {
        R3dGpu::DomeIn& D = s_gpuDome;
        for (int i = 0; i < 3; i++) { D.px[i] = s_dome.px[i].data(); D.gen[i] = s_dome.gen[i]; D.rows[i] = s_dome.rows[i]; }
        D.w = DOME_W; D.h = DOME_H; D.front = s_dome.front; D.last = s_dome.last; D.mixNew = (float)s_dome.blend() / 256.0f;
        D.disc = s_disc.on; D.dx = s_disc.x; D.dy = s_disc.y; D.dr = s_disc.r; D.halo = s_disc.halo; D.haloPower = s_atmo.discHalo;
        for (int k = 0; k < 3; k++) D.discCol[k] = s_atmo.discCol[k];
        D.cover = s_atmo.cover; D.corona = s_atmo.corona;
        L.dome = &D;
    }
}

static bool gpuDraw(int w, int h, uint16_t bgCol) {
    R3dGpu::Frame f;
    f.w = w; f.h = h;
    gpuLook(f, w, h);
    f.zw = s_zw; f.zh = s_zh; f.zStepX = 1 << s_zShiftX; f.zStepY = 1 << s_zShiftY;
    f.texIdx = s_texIdx; f.texPal = s_texPal; f.texRev = s_texRev;
    f.texCount = MAX_TEX; f.texMips = TEX_MIPS; f.texShades = SHADE_LEVELS; f.palColors = MAX_PAL_COLORS;
    f.images = s_sprTex; f.imageCount = s_sprTexCnt;
    f.bgCol = bgCol;
    if (s_skyUsePano) {
        f.pano = s_skyPano; f.skyTopCol = s_skyTopCol; f.skyGroundCol = s_skyGroundCol;
        f.panoTopY = s_skyPanoTopY; f.panoBotY = s_skyPanoBotY; f.panoH = s_skyPanoH;
        f.uStart16 = s_skyUStart16; f.uDu16 = s_skyUDu16;
    }
    R3dGpu::worldView({ { s_camX, s_camY, s_camZ }, { s_rx, s_ry, s_rz }, { s_ux, s_uy, s_uz }, { s_fx, s_fy, s_fz }, s_fov });
    growGrass();
    if (s_stOn || s_kaOn) f.fixed = &s_stGeo;
    if (s_kaOn) f.karts = &s_kaGeo;
    R3dGpu::WorldGeo world;
    if (R3dGpu::lightOn()) { world = worldGeo(); f.world = &world; }
    const bool ok = R3dGpu::scene(f);
    // Was verdeckt ist, beantwortet der Tiefenpuffer eines frueheren Bildes; solange es keinen gibt, ist alles zu sehen
    if (ok && !R3dGpu::depth(s_gpuCell, s_zw, s_zh, s_zbufHalf) && s_gpuZw != s_zw) memset(s_zbufHalf, 0, (size_t)s_zw * s_zh * sizeof(uint16_t));
    s_gpuZw = s_zw;
    if (ok) {
        if (s_atmoFrame) {
            starsDraw(nullptr, w, h, s_atmoNow);
            panesDraw(nullptr, w, h, s_jobFovRX, s_jobHalfWR, s_jobHalfHR, s_atmoNow);
            glowsDraw(nullptr, w, h, s_jobFovRX, s_jobHalfWR, s_jobHalfHR, false);
        }
        R3dGpu::worldLit();
    }
    s_drawnTris = R3dGpu::triangles();
    return ok;
}

void setGpu(bool on) { s_gpuWanted = on; }
bool gpuWanted() { return s_gpuWanted && !R3dGpu::broken(); }
void gpuTarget(int w, int h, int x, int y, int cell) { s_gpuCell = cell; R3dGpu::target(w, h, x, y, cell); }
void setGpuTimes(const R3dGpu::Times& t) { s_gpuTimes = t; }
const char* gpuState() { return s_gpuWhy; }
void gpuKick(int passes) { R3dGpu::kick(passes); }
void gpuTimes(uint32_t out[4]) {
    out[0] = s_gpuTimes.submit; out[1] = s_gpuTimes.wait; out[2] = s_gpuTimes.copy; out[3] = s_gpuTimes.gpu;
}
void imageChanged(const DecodedPng* png) { R3dGpu::imageChanged(png); }
#endif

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
    if (!s_fast) return;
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

#ifdef R3D_GPU
    {
        const char* why = gpuReason(expandMode != 0);
        s_gpuFrame = !why;
        if (!s_onlyMeshes) snprintf(s_gpuWhy, sizeof(s_gpuWhy), "%s", why ? why : "");
        if (s_gpuFrame) R3dGpu::begin();
        else if (!s_onlyMeshes) R3dGpu::endCell();
    }
#endif
#ifdef R3D_GPU
    const bool liqFine = s_liqFine;
    if (s_gpuFrame) s_liqFine = true;                 // Wasser kostet dort fast nichts
    else if (s_liqWasGpu && !s_onlyMeshes) { s_liqDirty = true; s_liqWasGpu = false; }
#endif
    runPhase1Setup(rw, rh, bandH, outW, outH, camX, camY, camZ, yaw, pitch, outFov);
#ifdef R3D_GPU
    if (s_gpuFrame) {
        s_gpuFrame = false;
        s_liqFine = liqFine; s_liqWasGpu = true;
        s_perfPhase1Us = micros() - tStartUs;
        gpuDraw(rw, rh, bgCol);                       // geht es schief, zeichnet ab dem naechsten Bild wieder der Prozessor
        s_lastRenderUs = micros() - tStartUs;
        if (runProps) renderStaticProps(fb, outW, outH);
        return;
    }
#endif

    // Phase 2: Dual-Core Band-Rasterizer (Core 0 Worker + Core 1 Main parallel)
    const uint32_t tPhase1End = micros();
    s_perfPhase1Us  = tPhase1End - tStartUs;
    s_jobFb         = fb;
    s_jobW          = w;
    s_jobH          = h;
    s_jobDirectSram = directSram;
    s_jobBgCol      = bgCol;
#ifndef ESP_PLATFORM
    fxBegin(rw, rh, !s_onlyMeshes && directSram);
#endif
    s_nextBand.store(0, std::memory_order_release);

    runDualPhase(0, []() {
        while (true) {
            const int b = s_nextBand.fetch_add(1, std::memory_order_acq_rel);
            if (b >= s_jobBands) break;
            processBand(b, 0);
        }
    }, true);
#ifndef ESP_PLATFORM
    fxFinish(fb, rw, rh);
#endif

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
#ifdef R3D_GPU
        if (R3dGpu::canvas()) drawStaticProps(0, 1); else
#endif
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
#ifndef ESP_PLATFORM
    s_coverOn = false;
    s_softFb = fb; s_softW = w; s_softH = h;
#endif
}

#ifndef ESP_PLATFORM
void renderMeshes(uint16_t* fb, int w, int h,
                  float camX, float camY, float camZ,
                  float yaw, float pitch, float fov, uint16_t bgCol) {
    waitPipelineIdle();
    const float fog = s_fogStart;
    s_fogStart   = 1e9f;
    s_onlyMeshes = true;
    renderInternal(fb, w, h, w, h, camX, camY, camZ, yaw, pitch, fov, bgCol, false, false);
    s_onlyMeshes = false;
    s_fogStart   = fog;
}

#ifdef R3D_GPU
bool gpuMeshes(int w, int h, float camX, float camY, float camZ, float yaw, float pitch, float fov,
               float x, float y, float dw, float dh, bool smooth) {
    if (!s_gpuWanted || !R3dGpu::canvas() || s_dynCnt > 0 || s_kartInst.empty() || !R3dGpu::staticReady()) return false;
    waitPipelineIdle();
    const float sy = sinf(yaw), cy = cosf(yaw), sp = sinf(pitch), cp = cosf(pitch);
    s_camX = camX; s_camY = camY; s_camZ = camZ;
    s_fx = sy * cp;  s_fy = sp; s_fz = cy * cp;
    s_rx = cy;       s_ry = 0;  s_rz = -sy;
    s_ux = -sy * sp; s_uy = cp; s_uz = -cy * sp;
    s_halfW = (float)w * 0.5f; s_halfH = (float)h * 0.5f; s_fov = fov;
    setViewCone(s_halfW / fov, s_halfH / fov);
    if (!pickKarts((size_t)-1)) return false;
    static R3dGpu::StaticGeo G;                                // nur Kamera, Sonne und kein Nebel
    G.rev = 0; G.vertCount = 0; G.runCount = 0; G.fovY = fov;
    G.fog[0] = 1e9f; G.fog[1] = 0.0f; G.fog[2] = 256.0f; G.fog[3] = s_distScale2;
    G.day[0] = s_sunX; G.day[1] = s_sunY; G.day[2] = s_sunZ;
    memcpy(G.sun, G.day, sizeof(G.day));
    R3dGpu::Frame f;
    f.w = w; f.h = h;
    f.cam = { { s_camX, s_camY, s_camZ }, { s_rx, s_ry, s_rz }, { s_ux, s_uy, s_uz }, { s_fx, s_fy, s_fz }, s_halfW, s_halfH, fov, yaw, pitch, 0.0f };
    f.images = s_sprTex; f.imageCount = s_sprTexCnt;
    f.fixed = &G; f.karts = &s_kaGeo;
    if (!R3dGpu::meshes(f, x, y, dw, dh, smooth)) return false;
    s_kartInst.clear();
    return true;
}
#endif
#endif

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
    if (!s_fast) return false;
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

bool beginOverlayFrame(uint16_t* fb, int w, int h, uint16_t bgCol) {
    if (!fb || w <= 0 || h <= 0) return false;
#ifdef ESP_PLATFORM
    if (esp_ptr_internal(fb)) return false;
#endif
    waitPipelineIdle();
    s_uniPhase1StartUs = micros();
    s_perfSpriteUs = s_perfSpriteCalls = s_perfC1RasterUs = s_perfC1CopyUs = 0;
    s_perfWaitC0Us = s_perfOvUs = s_perfPhase1Us = 0;
    ensureQuads();
    if (!s_fast || !s_bandHead || !s_ovCmds || !ensureUnifiedBuffers(w, h, w, h, 0)) return false;
    ensureWorker();
    s_jobExpandMode  = 0;
    s_lastFbInternal = false;
    s_jobFb          = fb;
    s_jobW           = w;
    s_jobH           = h;
    s_jobDirectSram  = false;
    s_jobBgCol       = bgCol;
    s_skyUsePano     = false;
    s_triCnt = s_drawnTris = 0;
    s_binCnt = 0;
    const int nBands = (h + s_bandH - 1) / s_bandH;
    s_jobBands = (nBands <= MAX_BANDS) ? nBands : MAX_BANDS;
    for (int b = 0; b < s_jobBands; b++) s_bandHead[b] = -1;
    s_prepPropCnt = s_ovCnt = s_ovSpr3DCnt = s_ovTextUsed = 0;
    s_unifiedActive = s_unifiedLastFrame = true;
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
                    float rotDeg, float wide) {
    if (!s_unifiedActive) {
        return drawSpritePng(s_jobFb, s_jobW, s_jobH, png, wx, wy, wz, worldH, shearPx, flipX, outSx, outSy, outScale, rotDeg, wide);
    }
    const uint32_t t0 = micros();
    PreparedSprite3D sp;
    if (!prepareSprite3D(s_jobW, s_jobH, png, wx, wy, wz, worldH, shearPx, flipX, sp, outSx, outSy, outScale, rotDeg, wide)) {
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

void pushOverlayMask(const uint8_t* a, int x, int y, int w, int h, uint16_t col, uint8_t alpha) {
    if (!s_unifiedActive || !s_ovCmds || s_ovCnt >= MAX_OV_CMDS || !a || w <= 0 || h <= 0 || alpha <= 8) return;
    const int y0 = (y < 0) ? 0 : y;
    const int y1 = (y + h > s_jobH) ? s_jobH : (y + h);
    if (y0 >= y1 || x + w <= 0 || x >= s_jobW) return;
    OverlayCmd& c = s_ovCmds[s_ovCnt++];
    c.kind = OvKind::Mask;
    c.alpha = alpha;
    c.y0 = (int16_t)y0; c.y1 = (int16_t)y1;
    c.x = (int16_t)x; c.y = (int16_t)y; c.w = (int16_t)w; c.h = (int16_t)h;
    c.col = col;
    c.ptr0 = a;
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

#ifndef ESP_PLATFORM
#include "LuaRenderer3DSoft.h"      // Reifenspuren, Funken und Rauch
#endif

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
            if ((int32_t)tr.maxIz + 4200 <= iz) break;                   // groesstes Fach der Sortierung
#ifndef ESP_PLATFORM
            if (tr.glass) break;                               // Edelsteine verdecken nichts und kommen zuletzt
#endif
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

R3D_HOT static bool drawSpritePngCore(uint16_t* fb, int w, int h, const DecodedPng& png,
                                        float wx, float wy, float wz, float worldH,
                                        float shearPx, bool flipX,
                                        float& outSx, float& outSy, float& outScale, int yParity,
                                        float rotDeg, float wide) {
    if (!fb || !s_zbufHalf || !png.rgb || !png.alpha || png.w <= 0 || png.h <= 0) return false;
    const uint32_t tS0 = (yParity < 0) ? micros() : 0;
    float cxF = 0, byF = 0, vz = 0, scF = 0;
    if (!project(wx, wy, wz, cxF, byF, vz, scF)) return false;
#ifndef ESP_PLATFORM
    SpriteTint tintTab;
#ifdef R3D_GPU
    float gpuTint[6];
    const bool tinted = R3dGpu::canvas() ? s_atmo.on : spriteTint(tintTab, wx, wy, wz, vz);
    if (tinted && R3dGpu::canvas()) lightAt(wx, wy, wz, vz, gpuTint, gpuTint + 3);
#else
    const bool tinted = spriteTint(tintTab, wx, wy, wz, vz);
#endif
    const auto lit = [&](uint16_t c) { return tinted ? tintTab.map(c) : c; };
#else
    const auto lit = [](uint16_t c) { return c; };
#endif

    const float scale = (worldH * scF) / (float)png.h;
    if (scale < 0.04f || scale > SPRITE_MAX_SCALE) return false;

    const float scaleX = scale * wide;
    const int sw = (int)lrintf((float)png.w * scaleX);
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

#ifdef R3D_GPU
    if (R3dGpu::canvas()) {
        const float iz = fminf(Z_SCALE / fmaxf(vz - 0.25f, Z_NEAR), 65535.0f);
        float x[4], y[4];
        if (fabsf(rotDeg) > 0.5f) {
            const float rad = rotDeg * 0.0174532925f, ca = cosf(rad) * scale, sa = sinf(rad) * scale;
            const float hw = (float)png.w * 0.5f, hh = (float)png.h * 0.5f;
            for (int i = 0; i < 4; i++) {
                const float tx = (i == 1 || i == 2) ? hw : -hw, ty = i < 2 ? -hh : hh;
                x[i] = (float)cx + tx * ca - ty * sa;
                y[i] = (float)(by0 + (sh >> 1)) + tx * sa + ty * ca;
            }
        } else {
            if (bottomY <= 0 || by0 >= h) return png.rowX0 != nullptr;
            const float l = (float)(cx - (sw >> 1));
            x[0] = l + shearPx; x[1] = l + (float)sw + shearPx; x[2] = l + (float)sw; x[3] = l;
            y[0] = y[1] = (float)by0; y[2] = y[3] = (float)bottomY;
        }
        R3dGpu::image(png, x, y, iz, flipX, w >= 800, tinted ? gpuTint : nullptr);
        return true;
    }
#endif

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
                        if (a >= 110) dstRow[dx] = lit(png.rgb[sy * png.w + sx]);
                    } else if (a > 16) {
                        const uint16_t fg = lit(png.rgb[sy * png.w + sx]);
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

    int step = (int)(65536.0f / scaleX);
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
            const int sx0 = bx0 + (int)floorf((float)fx0 * scaleX);
            const int sx1 = bx0 + (int)ceilf((float)fx1 * scaleX);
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
                        dstRow[dx] = lit(rgbRow[sx]);
                    }
                }
            } else {
                for (; dx < cellEnd; dx++, curX += stepX) {
                    const int sx = curX >> 16;
                    if ((unsigned)sx >= (unsigned)png.w) continue;
                    const uint8_t a = alpRow[sx];
                    if (a <= 16) continue;
                    const uint16_t fg = lit(rgbRow[sx]);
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
                   float rotDeg, float wide) {
    return drawSpritePngCore(fb, w, h, png, wx, wy, wz, worldH, shearPx, flipX, outSx, outSy, outScale, -1, rotDeg, wide);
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
