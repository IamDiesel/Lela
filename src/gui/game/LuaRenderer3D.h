#pragma once

#include <stdint.h>
#include "GameMediaDecode.h"

// Schneller PSRAM-basierter Software-3D-Renderer (640x332 RGB565 + 16-Bit 1/z Z-Buffer)
// fuer Lela OS Lua-Spiele mit Distanz-LOD, Frustum-/Backface-Culling & Depth-Cueing.
namespace LuaRenderer3D {

void clear();
void release();
void setFog(float startDist, float slope, int minMul);
void setResolutionMode(int mode); // 1=320x166, 2=480x249, 3=640x332

void addQuad(const float x[4], const float y[4], const float z[4],
             uint16_t col, float maxDist = 0.0f, uint8_t flags = 1);

void addBox(float x0, float y0, float z0,
            float x1, float y1, float z1,
            uint16_t cTop, uint16_t cSideX, uint16_t cSideZ, uint16_t cBot,
            float maxDist = 0.0f, uint8_t faceMask = 63, uint8_t flags = 0);

void render(uint16_t* fb, int w, int h,
            float camX, float camY, float camZ,
            float yaw, float pitch, float fov, uint16_t bgCol);

bool project(float wx, float wy, float wz,
             float& outSx, float& outSy, float& outVz, float& outScale);

bool drawSpritePng(uint16_t* fb, int w, int h, const DecodedPng& png,
                   float wx, float wy, float wz, float worldH,
                   float shearPx, bool flipX,
                   float& outSx, float& outSy, float& outScale);

void getStats(int& outQuads, int& outDrawnTris);

} // namespace LuaRenderer3D
