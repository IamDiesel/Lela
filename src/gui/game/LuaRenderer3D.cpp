#pragma GCC optimize ("O2")
#include "LuaRenderer3D.h"
#include "GamePixelFont.h"

#include <esp_heap_caps.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

namespace LuaRenderer3D {

static constexpr int   MAX_QUADS = 3600;
static constexpr int   MAX_TRIS  = 3600;
static constexpr int   BAND_H    = 42;     // 4 Baender fuer RH=166 -> 53.7 KB interner SRAM
static constexpr float Z_NEAR    = 0.85f;
static constexpr float Z_SCALE   = 54000.0f; // 1/z * 54000 in uint16_t

struct Quad3D {
    float    x[4], y[4], z[4];
    float    cx, cy, cz, rad;
    float    nx, ny, nz;
    float    maxDist2;
    uint16_t col;
    uint8_t  flags; // bit0: twoSided, bit1: noFog
};

struct CamVert {
    float vx, vy, vz;
};

struct ScrVert {
    float x, y, iz; // iz = Z_SCALE / vz
};

struct Tri2D {
    float    x0, y0, iz0;
    float    x1, y1, x2;
    float    dx02, dz02, dx01, dx12, dizdx;
    float    h01, h12;
    int32_t  step12;
    int16_t  yStart, yEnd;
    uint16_t col;
};

static Quad3D*   s_quads    = nullptr;
static int       s_quadCnt  = 0;
static Tri2D*    s_tris     = nullptr;
static int       s_triCnt   = 0;

static uint16_t* s_bandC    = nullptr; // Interner SRAM: RW * BAND_H
static uint16_t* s_bandZ    = nullptr; // Interner SRAM: RW * BAND_H
static int       s_bandCap  = 0;

static uint16_t* s_zbufHalf = nullptr; // PSRAM: RW * RH (nur fuer Sprite-Z-Test)
static int       s_zbufPix  = 0;
static int       s_rw       = 320;
static int       s_rh       = 166;
static int       s_resMode  = 1;       // 1=320x166, 2=480x249, 3=640x332
static int       s_bandH    = 42;

static float s_camX = 0, s_camY = 0, s_camZ = 0;
static float s_rx = 1, s_ry = 0, s_rz = 0;
static float s_ux = 0, s_uy = 1, s_uz = 0;
static float s_fx = 0, s_fy = 0, s_fz = 1;
static float s_halfW = 320.0f, s_halfH = 166.0f, s_fov = 280.0f;
static int   s_drawnTris = 0;
static float s_fogStart = 9.0f, s_fogSlope = 1.9f;
static int   s_fogMin   = 186;

static void ensureQuads() {
    if (!s_quads) {
        s_quads = (Quad3D*)heap_caps_malloc((size_t)MAX_QUADS * sizeof(Quad3D), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
        if (!s_quads) s_quads = (Quad3D*)malloc((size_t)MAX_QUADS * sizeof(Quad3D));
    }
    if (!s_tris) {
        s_tris = (Tri2D*)heap_caps_malloc((size_t)MAX_TRIS * sizeof(Tri2D), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
        if (!s_tris) s_tris = (Tri2D*)malloc((size_t)MAX_TRIS * sizeof(Tri2D));
    }
}

static void ensureBuffers(int rw, int rh, int bandH) {
    s_rw = rw;
    s_rh = rh;
    s_bandH = bandH;
    const int needBand = rw * bandH;
    if (!s_bandC || !s_bandZ || s_bandCap < needBand) {
        if (s_bandC) { heap_caps_free(s_bandC); s_bandC = nullptr; }
        if (s_bandZ) { heap_caps_free(s_bandZ); s_bandZ = nullptr; }
        s_bandC = (uint16_t*)heap_caps_malloc((size_t)needBand * sizeof(uint16_t), MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT);
        s_bandZ = (uint16_t*)heap_caps_malloc((size_t)needBand * sizeof(uint16_t), MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT);
        if (!s_bandC) s_bandC = (uint16_t*)malloc((size_t)needBand * sizeof(uint16_t));
        if (!s_bandZ) s_bandZ = (uint16_t*)malloc((size_t)needBand * sizeof(uint16_t));
        s_bandCap = (s_bandC && s_bandZ) ? needBand : 0;
    }

    const int needHalf = rw * rh;
    if (!s_zbufHalf || s_zbufPix < needHalf) {
        if (s_zbufHalf) { heap_caps_free(s_zbufHalf); s_zbufHalf = nullptr; s_zbufPix = 0; }
        s_zbufHalf = (uint16_t*)heap_caps_malloc((size_t)needHalf * sizeof(uint16_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
        if (!s_zbufHalf) s_zbufHalf = (uint16_t*)malloc((size_t)needHalf * sizeof(uint16_t));
        if (s_zbufHalf) s_zbufPix = needHalf;
    }
}

void clear() {
    ensureQuads();
    s_quadCnt = 0;
    s_triCnt = 0;
    s_fogStart = 9.0f;
    s_fogSlope = 1.9f;
    s_fogMin   = 186;
}

void setResolutionMode(int mode) {
    if (mode < 1) mode = 1;
    if (mode > 3) mode = 3;
    s_resMode = mode;
}

void setFog(float startDist, float slope, int minMul) {
    s_fogStart = (startDist < 0.0f) ? 0.0f : startDist;
    s_fogSlope = (slope < 0.0f) ? 0.0f : slope;
    if (minMul < 64) minMul = 64;
    if (minMul > 255) minMul = 255;
    s_fogMin = minMul;
}

void release() {
    s_quadCnt = 0;
    s_triCnt = 0;
    if (s_quads)    { heap_caps_free(s_quads);    s_quads = nullptr; }
    if (s_tris)     { heap_caps_free(s_tris);     s_tris = nullptr; }
    if (s_bandC)    { heap_caps_free(s_bandC);    s_bandC = nullptr; }
    if (s_bandZ)    { heap_caps_free(s_bandZ);    s_bandZ = nullptr; }
    if (s_zbufHalf) { heap_caps_free(s_zbufHalf); s_zbufHalf = nullptr; }
    s_bandCap = 0;
    s_zbufPix = 0;
}

void addQuad(const float x[4], const float y[4], const float z[4],
             uint16_t col, float maxDist, uint8_t flags) {
    ensureQuads();
    if (!s_quads || s_quadCnt >= MAX_QUADS) return;

    Quad3D& q = s_quads[s_quadCnt++];
    float cx = 0, cy = 0, cz = 0;
    for (int i = 0; i < 4; i++) {
        q.x[i] = x[i]; q.y[i] = y[i]; q.z[i] = z[i];
        cx += x[i]; cy += y[i]; cz += z[i];
    }
    cx *= 0.25f; cy *= 0.25f; cz *= 0.25f;
    q.cx = cx; q.cy = cy; q.cz = cz;
    float r2 = 0.0f;
    for (int i = 0; i < 4; i++) {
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
}

void addBox(float x0, float y0, float z0,
            float x1, float y1, float z1,
            uint16_t cTop, uint16_t cSideX, uint16_t cSideZ, uint16_t cBot,
            float maxDist, uint8_t faceMask, uint8_t flags) {
    if (x1 < x0) { const float t = x0; x0 = x1; x1 = t; }
    if (y1 < y0) { const float t = y0; y0 = y1; y1 = t; }
    if (z1 < z0) { const float t = z0; z0 = z1; z1 = t; }

    if (faceMask & 1) { // +Y top
        const float vx[4] = { x0, x1, x1, x0 };
        const float vy[4] = { y1, y1, y1, y1 };
        const float vz[4] = { z1, z1, z0, z0 };
        addQuad(vx, vy, vz, cTop, maxDist, flags);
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
        addQuad(vx, vy, vz, cSideX, maxDist, flags);
    }
    if (faceMask & 8) { // +X east
        const float vx[4] = { x1, x1, x1, x1 };
        const float vy[4] = { y1, y1, y0, y0 };
        const float vz[4] = { z0, z1, z1, z0 };
        addQuad(vx, vy, vz, cSideX, maxDist, flags);
    }
    if (faceMask & 16) { // -Z south
        const float vx[4] = { x0, x1, x1, x0 };
        const float vy[4] = { y1, y1, y0, y0 };
        const float vz[4] = { z0, z0, z0, z0 };
        addQuad(vx, vy, vz, cSideZ, maxDist, flags);
    }
    if (faceMask & 32) { // +Z north
        const float vx[4] = { x1, x0, x0, x1 };
        const float vy[4] = { y1, y1, y0, y0 };
        const float vz[4] = { z1, z1, z1, z1 };
        addQuad(vx, vy, vz, cSideZ, maxDist, flags);
    }
}

static inline uint16_t shadeRgb565(uint16_t col, int mul256) {
    if (mul256 >= 254) return col;
    const int r = (((col >> 11) & 31) * mul256) >> 8;
    const int g = (((col >> 5) & 63)  * mul256) >> 8;
    const int b = ((col & 31)         * mul256) >> 8;
    return (uint16_t)((r << 11) | (g << 5) | b);
}

static inline void addTri2D(ScrVert v0, ScrVert v1, ScrVert v2, uint16_t col, int rw, int rh) {
    if (!s_tris || s_triCnt >= MAX_TRIS) return;
    if (v1.y < v0.y) { const ScrVert t = v0; v0 = v1; v1 = t; }
    if (v2.y < v0.y) { const ScrVert t = v0; v0 = v2; v2 = t; }
    if (v2.y < v1.y) { const ScrVert t = v1; v1 = v2; v2 = t; }

    if (v2.y <= 0.0f || v0.y >= (float)rh) return;
    const float h02 = v2.y - v0.y;
    if (h02 < 0.25f) return;

    float minX = v0.x, maxX = v0.x;
    if (v1.x < minX) minX = v1.x; else if (v1.x > maxX) maxX = v1.x;
    if (v2.x < minX) minX = v2.x; else if (v2.x > maxX) maxX = v2.x;
    if (maxX <= 0.0f || minX >= (float)rw) return;

    const float denom = (v1.x - v0.x) * h02 - (v2.x - v0.x) * (v1.y - v0.y);
    if (fabsf(denom) < 0.02f) return;

    int yStart = (int)ceilf(v0.y - 0.5f);
    int yEnd   = (int)floorf(v2.y - 0.5f);
    if (yStart < 0) yStart = 0;
    if (yEnd >= rh) yEnd = rh - 1;
    if (yStart > yEnd) return;

    Tri2D& tr = s_tris[s_triCnt++];
    tr.x0 = v0.x; tr.y0 = v0.y; tr.iz0 = v0.iz;
    tr.x1 = v1.x; tr.y1 = v1.y; tr.x2 = v2.x;
    const float invH02 = 1.0f / h02;
    tr.dx02 = (v2.x - v0.x) * invH02;
    tr.dz02 = (v2.iz - v0.iz) * invH02;
    tr.h01  = v1.y - v0.y;
    tr.h12  = v2.y - v1.y;
    tr.dx01 = (tr.h01 > 0.05f) ? ((v1.x - v0.x) / tr.h01) : 0.0f;
    tr.dx12 = (tr.h12 > 0.05f) ? ((v2.x - v1.x) / tr.h12) : 0.0f;
    tr.dizdx = ((v1.iz - v0.iz) * h02 - (v2.iz - v0.iz) * (v1.y - v0.y)) / denom;
    float s12f = tr.dizdx * 4096.0f;
    if (s12f > 10000000.0f) s12f = 10000000.0f;
    if (s12f < -10000000.0f) s12f = -10000000.0f;
    tr.step12 = (int32_t)lrintf(s12f);
    tr.yStart = (int16_t)yStart;
    tr.yEnd   = (int16_t)yEnd;
    tr.col    = col;
}

static inline void rasterTriBand(const Tri2D& tr, int rw, int by0, int by1) {
    const int ys = (tr.yStart > by0) ? tr.yStart : by0;
    const int ye = (tr.yEnd < by1)   ? tr.yEnd   : by1;
    if (ys > ye) return;

    for (int y = ys; y <= ye; y++) {
        const float yf  = (float)y + 0.5f;
        const float xA  = tr.x0  + (yf - tr.y0) * tr.dx02;
        const float izA = tr.iz0 + (yf - tr.y0) * tr.dz02;
        const float xB  = (yf < tr.y1 && tr.h01 > 0.05f)
                        ? (tr.x0 + (yf - tr.y0) * tr.dx01)
                        : ((tr.h12 > 0.05f) ? (tr.x1 + (yf - tr.y1) * tr.dx12) : tr.x2);

        const float xL = (xA < xB) ? xA : xB;
        const float xR = (xA < xB) ? xB : xA;
        int ix0 = (int)ceilf(xL - 0.5f);
        int ix1 = (int)floorf(xR - 0.5f);
        if (ix0 < 0) ix0 = 0;
        if (ix1 >= rw) ix1 = rw - 1;
        if (ix0 > ix1) continue;

        float izStart = izA + (((float)ix0 + 0.5f) - xA) * tr.dizdx;
        if (izStart < -200000.0f) izStart = -200000.0f;
        if (izStart >  200000.0f) izStart =  200000.0f;
        int32_t iz12 = (int32_t)lrintf(izStart * 4096.0f);

        const int ly = y - by0;
        uint16_t* zrow = s_bandZ + ly * rw;
        uint16_t* crow = s_bandC + ly * rw;
        const int32_t step = tr.step12;
        const uint16_t col = tr.col;

        for (int x = ix0; x <= ix1; x++) {
            int32_t k = iz12 >> 12;
            if (k > (int32_t)zrow[x]) {
                if (k > 65535) k = 65535;
                zrow[x] = (uint16_t)k;
                crow[x] = col;
            }
            iz12 += step;
        }
    }
}

void render(uint16_t* fb, int w, int h,
            float camX, float camY, float camZ,
            float yaw, float pitch, float fov, uint16_t bgCol) {
    if (!fb || w <= 0 || h <= 0) return;
    ensureQuads();
    int rw = w >> 1, rh = h >> 1, bandH = BAND_H;
    if (s_resMode == 2) {
        rw = (w * 3) >> 2;
        rh = (h * 3) >> 2;
        bandH = 28;
    } else if (s_resMode == 3) {
        rw = w;
        rh = h;
        bandH = 21;
    }
    ensureBuffers(rw, rh, bandH);
    if (!s_bandC || !s_bandZ || !s_zbufHalf) return;

    // Orthonormalbasis der Kamera (Volle Aufloesung fuer project/sprite behalten!)
    const float sy = sinf(yaw),   cy = cosf(yaw);
    const float sp = sinf(pitch), cp = cosf(pitch);
    s_camX = camX; s_camY = camY; s_camZ = camZ;
    s_fx = sy * cp;  s_fy = sp; s_fz = cy * cp;
    s_rx = cy;       s_ry = 0;  s_rz = -sy;
    s_ux = -sy * sp; s_uy = cp; s_uz = -cy * sp;
    s_halfW = (float)w * 0.5f;
    s_halfH = (float)h * 0.5f;
    s_fov   = fov;

    // Phase 1: Geometrie + LOD + Frustum/Backface-Culling auf rw x rh Tri2D vorbereiten
    s_triCnt = 0;
    const float halfWR = (float)rw * 0.5f;
    const float halfHR = (float)rh * 0.5f;
    const float fovR   = fov * ((float)rw / (float)w);
    const float tanX   = halfWR / fovR;
    const float tanY   = halfHR / fovR;

    for (int qi = 0; qi < s_quadCnt; qi++) {
        const Quad3D& q = s_quads[qi];
        const float cdx = q.cx - camX;
        const float cdy = q.cy - camY;
        const float cdz = q.cz - camZ;

        if (q.maxDist2 > 0.0f) {
            if (cdx * cdx + cdy * cdy + cdz * cdz > q.maxDist2) continue;
        }
        if (!(q.flags & 1) && (cdx * q.nx + cdy * q.ny + cdz * q.nz) >= 0.0f) continue;

        const float cvz = cdx * s_fx + cdy * s_fy + cdz * s_fz;
        if (cvz + q.rad < Z_NEAR) continue;
        const float cvx = cdx * s_rx + cdy * s_ry + cdz * s_rz;
        const float cvy = cdx * s_ux + cdy * s_uy + cdz * s_uz;
        const float maxDepth = (cvz > 0.0f) ? cvz : 0.0f;
        if (fabsf(cvx) - q.rad * 1.15f > maxDepth * tanX + q.rad * 0.25f && fabsf(cvx) > q.rad * 1.35f) continue;
        if (fabsf(cvy) - q.rad * 1.15f > maxDepth * tanY + q.rad * 0.25f && fabsf(cvy) > q.rad * 1.35f) continue;

        CamVert cv[4];
        bool anyInFront = false;
        bool allInFront = true;
        for (int i = 0; i < 4; i++) {
            const float dx = q.x[i] - camX;
            const float dy = q.y[i] - camY;
            const float dz = q.z[i] - camZ;
            cv[i].vx = dx * s_rx + dy * s_ry + dz * s_rz;
            cv[i].vy = dx * s_ux + dy * s_uy + dz * s_uz;
            cv[i].vz = dx * s_fx + dy * s_fy + dz * s_fz;
            if (cv[i].vz >= Z_NEAR) anyInFront = true;
            else allInFront = false;
        }
        if (!anyInFront) continue;

        CamVert clipped[6];
        int cCnt = 0;
        if (allInFront) {
            for (int i = 0; i < 4; i++) clipped[i] = cv[i];
            cCnt = 4;
        } else {
            for (int i = 0; i < 4; i++) {
                const CamVert& a = cv[i];
                const CamVert& b = cv[(i + 1) & 3];
                const bool inA = (a.vz >= Z_NEAR);
                const bool inB = (b.vz >= Z_NEAR);
                if (inA) {
                    clipped[cCnt++] = a;
                    if (!inB) {
                        const float t = (Z_NEAR - a.vz) / (b.vz - a.vz);
                        clipped[cCnt++] = { a.vx + (b.vx - a.vx) * t, a.vy + (b.vy - a.vy) * t, Z_NEAR };
                    }
                } else if (inB) {
                    const float t = (Z_NEAR - a.vz) / (b.vz - a.vz);
                    clipped[cCnt++] = { a.vx + (b.vx - a.vx) * t, a.vy + (b.vy - a.vy) * t, Z_NEAR };
                }
            }
        }
        if (cCnt < 3) continue;

        ScrVert sv[6];
        float minX = 1e9f, maxX = -1e9f, minY = 1e9f, maxY = -1e9f;
        for (int i = 0; i < cCnt; i++) {
            const float invZ = 1.0f / clipped[i].vz;
            const float sc = fovR * invZ;
            sv[i].x  = halfWR + clipped[i].vx * sc;
            sv[i].y  = halfHR - clipped[i].vy * sc;
            sv[i].iz = Z_SCALE * invZ;
            if (sv[i].x < minX) minX = sv[i].x;
            if (sv[i].x > maxX) maxX = sv[i].x;
            if (sv[i].y < minY) minY = sv[i].y;
            if (sv[i].y > maxY) maxY = sv[i].y;
        }
        if (maxX <= 0.0f || minX >= (float)rw || maxY <= 0.0f || minY >= (float)rh) continue;

        if (!(q.flags & 1)) {
            float area2 = 0.0f;
            for (int i = 1; i + 1 < cCnt; i++) {
                area2 += (sv[i].x - sv[0].x) * (sv[i + 1].y - sv[0].y)
                       - (sv[i].y - sv[0].y) * (sv[i + 1].x - sv[0].x);
            }
            if (area2 <= 0.05f) continue;
        }

        uint16_t useCol = q.col;
        if (!(q.flags & 2) && cvz > s_fogStart) {
            int mul = 256 - (int)((cvz - s_fogStart) * s_fogSlope);
            if (mul < s_fogMin) mul = s_fogMin;
            useCol = shadeRgb565(q.col, mul);
        }

        for (int i = 1; i + 1 < cCnt; i++) {
            addTri2D(sv[0], sv[i], sv[i + 1], useCol, rw, rh);
        }
    }

    s_drawnTris = s_triCnt;

    // Phase 2: Baender im schnellen internen SRAM (<=53.7 KB) rasterisieren & auf 640x332 schreiben
    const uint32_t bgPair = (uint32_t)bgCol | ((uint32_t)bgCol << 16);
    for (int by0 = 0; by0 < rh; by0 += bandH) {
        const int bh = (by0 + bandH <= rh) ? bandH : (rh - by0);
        const int by1 = by0 + bh - 1;
        const int pix = rw * bh;

        memset(s_bandZ, 0, (size_t)pix * sizeof(uint16_t));
        uint32_t* bc32 = (uint32_t*)s_bandC;
        const int n32 = pix >> 1;
        for (int i = 0; i < n32; i++) bc32[i] = bgPair;
        if (pix & 1) s_bandC[pix - 1] = bgCol;

        for (int ti = 0; ti < s_triCnt; ti++) {
            const Tri2D& tr = s_tris[ti];
            if (tr.yEnd < by0 || tr.yStart > by1) continue;
            rasterTriBand(tr, rw, by0, by1);
        }

        // Band-Z-Buffer linear fuer volle 640x332 Sprites sichern
        memcpy(s_zbufHalf + by0 * rw, s_bandZ, (size_t)pix * sizeof(uint16_t));

        // Burst-Ausgabe aus internem SRAM -> PSRAM fb (640x332)
        if (s_resMode == 3) {
            memcpy(fb + by0 * w, s_bandC, (size_t)pix * sizeof(uint16_t));
        } else if (s_resMode == 2) {
            const int gCnt = rw / 3;
            for (int ly = 0; ly < bh; ly++) {
                const int syLine = by0 + ly;
                const int fy0 = (syLine * 4) / 3;
                if (fy0 >= h) break;
                const int fy1 = ((syLine + 1) * 4) / 3;
                const uint16_t* srcRow = s_bandC + ly * rw;
                uint32_t* dst32 = (uint32_t*)(fb + fy0 * w);
                for (int g = 0; g < gCnt; g++, srcRow += 3) {
                    const uint16_t a = srcRow[0];
                    const uint16_t b = srcRow[1];
                    const uint16_t c = srcRow[2];
                    dst32[0] = (uint32_t)a | ((uint32_t)a << 16);
                    dst32[1] = (uint32_t)b | ((uint32_t)c << 16);
                    dst32 += 2;
                }
                if (fy1 - fy0 > 1 && fy0 + 1 < h) {
                    memcpy(fb + (fy0 + 1) * w, fb + fy0 * w, (size_t)w * sizeof(uint16_t));
                }
            }
        } else {
            for (int ly = 0; ly < bh; ly++) {
                const int fy = (by0 + ly) << 1;
                const uint16_t* srcRow = s_bandC + ly * rw;
                uint32_t* dst0 = (uint32_t*)(fb + fy * w);
                uint32_t* dst1 = (uint32_t*)(fb + (fy + 1) * w);
                for (int x = 0; x < rw; x++) {
                    const uint16_t c = srcRow[x];
                    const uint32_t p = (uint32_t)c | ((uint32_t)c << 16);
                    dst0[x] = p;
                    dst1[x] = p;
                }
            }
        }
    }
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

bool drawSpritePng(uint16_t* fb, int w, int h, const DecodedPng& png,
                   float wx, float wy, float wz, float worldH,
                   float shearPx, bool flipX,
                   float& outSx, float& outSy, float& outScale) {
    if (!fb || !s_zbufHalf || !png.rgb || !png.alpha || png.w <= 0 || png.h <= 0) return false;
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
    const int y0 = (by0 < 0) ? 0 : by0;
    const int y1 = (bottomY > h) ? h : bottomY;
    if (y0 >= y1) return false;

    outSx = cxF;
    outSy = byF;
    outScale = scale;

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

    for (int dy = y0; dy < y1; dy++) {
        const float u = (float)(dy - by0) * invSh;
        int sy = (int)(u * (float)png.h);
        if ((unsigned)sy >= (unsigned)png.h) continue;

        const int rowCx = cx + (shearPx != 0.0f ? (int)lrintf((1.0f - u) * shearPx) : 0);
        const int bx0 = rowCx - halfSw;
        const int x0 = (bx0 < 0) ? 0 : bx0;
        const int x1 = (bx0 + sw > w) ? w : (bx0 + sw);
        if (x0 >= x1) continue;

        uint16_t* dstRow = fb + dy * w;
        int hy = (s_rh == h) ? dy : ((s_rw == (w >> 1)) ? (dy >> 1) : (((dy * 3) + 2) >> 2));
        if (hy >= s_rh) hy = s_rh - 1;
        const uint16_t* zrow = s_zbufHalf + hy * s_rw;
        const uint16_t* rgbRow = png.rgb + sy * png.w;
        const uint8_t*  alpRow = png.alpha + sy * png.w;

        const int stepX = flipX ? -step : step;
        int curX = flipX ? ((png.w << 16) - 1 - (x0 - bx0) * step) : ((x0 - bx0) * step);
        if (s_rw == w) {
            for (int dx = x0; dx < x1; dx++, curX += stepX) {
                if (sprZ < zrow[dx]) continue;
                const int sx = curX >> 16;
                if ((unsigned)sx >= (unsigned)png.w) continue;
                const uint8_t a = alpRow[sx];
                if (a > 16) {
                    const uint16_t fg = rgbRow[sx];
                    dstRow[dx] = (a >= 245) ? fg : GameGfx::blend565(dstRow[dx], fg, a);
                }
            }
        } else if (s_rw == (w >> 1)) {
            for (int dx = x0; dx < x1; dx++, curX += stepX) {
                if (sprZ < zrow[dx >> 1]) continue;
                const int sx = curX >> 16;
                if ((unsigned)sx >= (unsigned)png.w) continue;
                const uint8_t a = alpRow[sx];
                if (a > 16) {
                    const uint16_t fg = rgbRow[sx];
                    dstRow[dx] = (a >= 245) ? fg : GameGfx::blend565(dstRow[dx], fg, a);
                }
            }
        } else {
            for (int dx = x0; dx < x1; dx++, curX += stepX) {
                if (sprZ < zrow[(dx * 3) >> 2]) continue;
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
    return true;
}

void getStats(int& outQuads, int& outDrawnTris) {
    outQuads = s_quadCnt;
    outDrawnTris = s_drawnTris;
}

} // namespace LuaRenderer3D
