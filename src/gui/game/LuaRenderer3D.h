#pragma once

#include <stdint.h>
#include "GameMediaDecode.h"

// Schneller Dual-Core & SRAM-Band 3D-Software-Renderer
// mit 8x8 Spatial-Grid, Band-Binning, Block-Hi-Z, Deferred Sky, Paletten-LUT,
// Dual-Core Phase-1, Hybrid/CB-1280p und Fixed-Point Scanlines fuer Lela OS.
namespace LuaRenderer3D {

void clear();
void release();
void finalize();
void setFog(float startDist, float slope, int minMul);
void setDistScale(float mult); // 1.0 = normal, >1 = weiter, <=0 = unbegrenzt (kein maxDist-Culling)
void setSkyPanorama(const DecodedPng* png, uint16_t skyTopCol, uint16_t groundCol, float horizonBias = 0.0f);
void setResolutionMode(int mode); // 1=320..5=960, 6=1280p Hybrid, 7=1280p CB, 8=1280p Nativ, 9=1920x996

void genTex(int slot, const char* preset, uint16_t colA, uint16_t colB); // slot 1..16
bool setTexFromPng(int slot, const DecodedPng& png);
void setTexScroll(int slot, float duPerSec, float dvPerSec);

void addTri(const float x[3], const float y[3], const float z[3],
            uint16_t col, float maxDist = 0.0f, uint8_t flags = 1,
            uint8_t texId = 0, const float u[3] = nullptr, const float v[3] = nullptr);

void addQuad(const float x[4], const float y[4], const float z[4],
             uint16_t col, float maxDist = 0.0f, uint8_t flags = 1);

void addQuadTex(const float x[4], const float y[4], const float z[4],
                uint16_t col, float maxDist, uint8_t flags,
                uint8_t texId, float uScale, float vScale);

void addQuadSprite(const DecodedPng* png, const float x[4], const float y[4], const float z[4],
                   float maxDist = 0.0f, uint8_t flags = 2);

void addBox(float x0, float y0, float z0,
            float x1, float y1, float z1,
            uint16_t cTop, uint16_t cSideX, uint16_t cSideZ, uint16_t cBot,
            float maxDist = 0.0f, uint8_t faceMask = 63, uint8_t flags = 0);

void addBoxTex(float x0, float y0, float z0,
               float x1, float y1, float z1,
               uint16_t cTop, uint16_t cSideX, uint16_t cSideZ, uint16_t cBot,
               float maxDist, uint8_t faceMask, uint8_t flags,
               uint8_t texTop, uint8_t texSide, float uvScale);

void addProp(const DecodedPng* png, float wx, float wy, float wz,
             float worldH, float maxDist = 140.0f, bool flipX = false);

struct TrackSeg3D {
    float wx, wy, wz, rx, rz, tx, ty, tz, hw;
};
void setTrackSpline(const TrackSeg3D* segs, int count, float segLen);
void clearTrackSpline();
bool evalTrackSpline(float zPos, float laneX,
                     float& outX, float& outY, float& outZ,
                     float& outTx, float& outTy, float& outTz,
                     float& outRx, float& outRz, int& outSegIdx1);

void render(uint16_t* fb, int w, int h,
            float camX, float camY, float camZ,
            float yaw, float pitch, float fov, uint16_t bgCol);

bool project(float wx, float wy, float wz,
             float& outSx, float& outSy, float& outVz, float& outScale);

bool projectVisible(float wx, float wy, float wz,
                    float& outSx, float& outSy, float& outVz, float& outScale,
                    float zBias = 0.8f);

bool drawSpritePng(uint16_t* fb, int w, int h, const DecodedPng& png,
                   float wx, float wy, float wz, float worldH,
                   float shearPx, bool flipX,
                   float& outSx, float& outSy, float& outScale,
                   float rotDeg = 0.0f);

struct PerfBreakdown {
    uint32_t total3dUs;
    uint32_t phase1Us;
    uint32_t rasterUs;
    uint32_t fbCopyUs;
    uint32_t waitCore0Us;
    uint32_t spriteUs;
    uint32_t spriteCalls;
    uint32_t ovUs;
    int      resMode;
    int      sramOk;
    int      fbInternal;
    int      dmaOk;
};

// Unified SRAM-Band + Ping-Pong AXI-GDMA Pipeline (0 PSRAM-Zeichenkosten fuer Props/HUD)
bool beginUnifiedFrame(uint16_t* fb, int w, int h,
                       float camX, float camY, float camZ,
                       float yaw, float pitch, float fov, uint16_t bgCol);
bool isUnifiedActive();
void cancelUnifiedFrame();
bool flushUnifiedFrame(bool& outAllDma);

// Pipelining (umschaltbar): Kern 0 rastert Bild N, waehrend Kern 1 Bild N+1 aufnimmt.
// Ablauf je Takt im Pipeline-Betrieb:
//   beginUnifiedFrame ... push*/queue* ...      (Aufnahme Bild N+1 in den freien Puffersatz)
//   finishPipeline(allDma)                      (Bild N fertigstellen, Kern 1 hilft mit)
//   <Anzeige von Bild N darf jetzt starten, Ziel-Framebuffer von N+1 muss frei sein>
//   kickUnifiedFrame()                          (Bild N+1 an Kern 0 uebergeben, kehrt sofort zurueck)
// setPipelineEnabled legt beim ersten Einschalten den zweiten Puffersatz (~1,2 MB PSRAM) an
// und liefert false, wenn dafuer kein Speicher frei ist.
bool setPipelineEnabled(bool on);
bool pipelineEnabled();
bool pipelineInFlight();
bool kickUnifiedFrame();
bool finishPipeline(bool& outAllDma);
// Wartet ein laufendes Pipeline-Bild ab (vor Freigabe von Bildern/Assets, Flash-Zugriffen usw.).
void waitIdle();

bool queueSpritePng(const DecodedPng& png,
                    float wx, float wy, float wz, float worldH,
                    float shearPx, bool flipX,
                    float& outSx, float& outSy, float& outScale,
                    float rotDeg = 0.0f);

void pushOverlayRect(int x, int y, int w, int h, uint16_t col);
void pushOverlayRectAlpha(int x, int y, int w, int h, uint16_t col, uint8_t alpha);
void pushOverlayCircle(int cx, int cy, int r, uint16_t col);
void pushOverlayLine(int x0, int y0, int x1, int y1, uint16_t col);
void pushOverlayText(int x, int y, const char* str, uint16_t col, int scale, bool micro);
void pushOverlaySpritePng(const DecodedPng* png, int x, int y, int sw, int sh,
                          int y0, int y1, int step, float shearPx, bool flipX, bool centered3d);
void pushOverlaySprite8(const uint8_t* pixels, const uint16_t* palette, int srcW, int srcH,
                        int x, int y, int sw, int sh, int y0, int y1, int step,
                        float shearPx, bool flipX, bool centered3d);
void pushOverlayRgb565A(const uint8_t* data, int srcW, int srcH,
                        int x, int y, int sw, int sh, int y0, int y1, int step,
                        float shearPx, bool flipX, bool centered3d);

void getStats(int& outQuads, int& outDrawnTris);
uint32_t getLastRenderUs();
void getPerfBreakdown(PerfBreakdown& out);

} // namespace LuaRenderer3D
