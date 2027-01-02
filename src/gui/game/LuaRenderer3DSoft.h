// Lola-Kart 3D · Weiche Zusaetze im fertigen Bild (nur Android und Linux), eingebunden von LuaRenderer3D.cpp
//
//   drawDecal   halbdurchsichtiges Viereck auf dem Boden (Reifenspur)
//   drawSpark   Funkenstrich, vorn breit und hinten spitz
//   drawGlow    weicher runder Fleck (Rauch, Glut)
//
// Gezeichnet wird sofort nach render() in das Bild, wie bei den Sprites, und gegen den Z-Puffer der Szene geprueft: hinter
// 3D-Karts und Huegeln sind sie verdeckt. Sie brauchen keinen Platz in den Dreieckslisten.
#pragma once

static inline const uint16_t* softZRow(int y) {
    const int hy = y >> s_outZShiftY;
    return s_zbufHalf + (hy < s_zh ? hy : s_zh - 1) * s_zw;
}

//! Licht dazuzaehlen, a = 0..255
static inline uint16_t addLight565(uint16_t bg, uint16_t fg, uint32_t a) {
    uint32_t r = (bg >> 11) + (((uint32_t)(fg >> 11) * a) >> 8);
    uint32_t g = ((bg >> 5) & 63) + ((((uint32_t)(fg >> 5) & 63) * a) >> 8);
    uint32_t b = (bg & 31) + (((uint32_t)(fg & 31) * a) >> 8);
    if (r > 31) r = 31;
    if (g > 63) g = 63;
    if (b > 31) b = 31;
    return (uint16_t)((r << 11) | (g << 5) | b);
}

//! Kehrwert der Tiefe im Mass des Z-Puffers, um bias Meter zur Kamera gerueckt
static inline float softZ(float vz, float bias) {
    return Z_SCALE / fmaxf(vz - bias, Z_NEAR);
}

//! Konvexer Umriss in Bildpunkten. Tiefe = z0 + gx * x + gy * y
static void fillSoftPoly(const float* px, const float* py, int n, float z0, float gx, float gy, uint16_t col, uint8_t alpha) {
#ifdef R3D_GPU
    if (R3dGpu::canvas()) { R3dGpu::poly(px, py, n, z0, gx, gy, col, alpha); return; }
#endif
    float top = py[0], bottom = py[0];
    for (int i = 1; i < n; i++) { top = fminf(top, py[i]); bottom = fmaxf(bottom, py[i]); }
    const int y0 = top < 0.0f ? 0 : (int)top, y1 = bottom + 1.0f > (float)s_softH ? s_softH : (int)(bottom + 1.0f);
    for (int y = y0; y < y1; y++) {
        const float fy = (float)y + 0.5f;
        float lo = 1e9f, hi = -1e9f;
        for (int i = 0, j = n - 1; i < n; j = i++) {
            if ((py[j] <= fy) == (py[i] <= fy)) continue;
            const float x = px[j] + (fy - py[j]) * (px[i] - px[j]) / (py[i] - py[j]);
            lo = fminf(lo, x);
            hi = fmaxf(hi, x);
        }
        if (hi <= lo) continue;
        const int xa = lo <= 0.5f ? 0 : (int)ceilf(lo - 0.5f);
        const int xb = hi >= (float)s_softW ? s_softW : (int)ceilf(hi - 0.5f);
        const uint16_t* zrow = softZRow(y);
        uint16_t* dst = s_softFb + (size_t)y * s_softW;
        float z = z0 + gx * ((float)xa + 0.5f) + gy * fy;
        for (int x = xa; x < xb; x++, z += gx) {
            if (z >= (float)zrow[x >> s_outZShiftX]) dst[x] = GameGfx::blend565(dst[x], col, alpha);
        }
    }
}

void drawDecal(const float p[12], uint16_t col, uint8_t alpha) {
    if (!s_softFb || !s_zbufHalf || alpha < 6) return;
    // In Kamerakoordinaten, vorn abgeschnitten
    float in[4][3], v[7][3];
    int n = 0;
    for (int i = 0; i < 4; i++) {
        const float dx = p[i * 3] - s_camX, dy = p[i * 3 + 1] - s_camY, dz = p[i * 3 + 2] - s_camZ;
        in[i][0] = dx * s_rx + dy * s_ry + dz * s_rz;
        in[i][1] = dx * s_ux + dy * s_uy + dz * s_uz;
        in[i][2] = dx * s_fx + dy * s_fy + dz * s_fz;
    }
    for (int i = 0, j = 3; i < 4; j = i++) {
        const bool a = in[j][2] >= Z_NEAR, b = in[i][2] >= Z_NEAR;
        if (a != b) {
            const float t = (Z_NEAR - in[j][2]) / (in[i][2] - in[j][2]);
            for (int k = 0; k < 3; k++) v[n][k] = in[j][k] + (in[i][k] - in[j][k]) * t;
            n++;
        }
        if (b) { for (int k = 0; k < 3; k++) v[n][k] = in[i][k]; n++; }
    }
    if (n < 3) return;
    float x[7], y[7], iz[7], left = 1e9f, right = -1e9f;
    for (int i = 0; i < n; i++) {
        const float sc = s_fov / v[i][2];
        x[i]  = s_halfW + v[i][0] * sc;
        y[i]  = s_halfH - v[i][1] * sc;
        iz[i] = softZ(v[i][2], 0.06f + v[i][2] * 0.006f);         // etwas naeher, sonst flackert die Spur mit dem Belag
        left  = fminf(left, x[i]);
        right = fmaxf(right, x[i]);
    }
    if (right <= 0.0f || left >= (float)s_softW) return;
    // Tiefenebene durch die drei Ecken mit der groessten Flaeche
    float best = 0.0f, gx = 0.0f, gy = 0.0f;
    for (int i = 1; i + 1 < n; i++) {
        const float ax = x[i] - x[0], ay = y[i] - y[0], bx = x[i + 1] - x[0], by = y[i + 1] - y[0];
        const float det = ax * by - ay * bx;
        if (fabsf(det) <= fabsf(best)) continue;
        best = det;
        const float da = iz[i] - iz[0], db = iz[i + 1] - iz[0];
        gx = (da * by - db * ay) / det;
        gy = (db * ax - da * bx) / det;
    }
    if (fabsf(best) < 0.4f) return;
    col = litColor(col, p[0], p[1], p[2]);
    fillSoftPoly(x, y, n, iz[0] - gx * x[0] - gy * y[0], gx, gy, col, alpha);
}

void drawSpark(float ax, float ay, float az, float bx, float by, float bz, float width, uint16_t col, uint8_t alpha) {
    if (!s_softFb || !s_zbufHalf || alpha < 6) return;
    float x0, y0, z0, k0, x1, y1, z1, k1;
    if (!project(ax, ay, az, x0, y0, z0, k0) || !project(bx, by, bz, x1, y1, z1, k1)) return;
    if (fmaxf(x0, x1) < 0.0f || fminf(x0, x1) > (float)s_softW) return;
    const float len = sqrtf((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0));
    if (len > (float)s_softW * 0.25f) return;
    const float w = fmaxf(width * k0 * 0.5f, 0.6f);
    const float ex = len > 0.5f ? (x1 - x0) / len * w : 0.0f, ey = len > 0.5f ? (y1 - y0) / len * w : w;      // laengs, quer = (-ey, ex)
    const float px[4] = { x0 - ex - ey, x0 - ex + ey, x1 + ex + ey * 0.25f, x1 + ex - ey * 0.25f };
    const float py[4] = { y0 - ey + ex, y0 - ey - ex, y1 + ey - ex * 0.25f, y1 + ey + ex * 0.25f };
    fillSoftPoly(px, py, 4, softZ(z0, 0.25f), 0.0f, 0.0f, col, alpha);
}

void drawGlow(float wx, float wy, float wz, float radius, uint16_t col, uint8_t alpha, bool add) {
    if (!s_softFb || !s_zbufHalf || alpha < 6) return;
    float cx, cy, vz, sc;
    if (!project(wx, wy, wz, cx, cy, vz, sc)) return;
    const float r = fminf(radius * sc, (float)s_softH * 0.22f);
    if (r < 0.7f || cx + r < 0.0f || cx - r > (float)s_softW) return;
    if (!add) col = litColor(col, wx, wy, wz);                                    // Rauch leuchtet nachts nicht, Glut schon
    const float iz = softZ(vz, radius * 0.5f), inv = 1.0f / (r * r);
    const float soft = vz * vz / (Z_SCALE * fmaxf(radius * 0.6f, 0.02f));        // kurz vor dem Boden auslaufen statt hart schneiden
#ifdef R3D_GPU
    if (R3dGpu::canvas()) { R3dGpu::glow(cx, cy, r, iz, soft, col, alpha, add); return; }
#endif
    const int y0 = cy - r < 0.0f ? 0 : (int)(cy - r), y1 = cy + r + 1.0f > (float)s_softH ? s_softH : (int)(cy + r + 1.0f);
    for (int y = y0; y < y1; y++) {
        const float dy = (float)y + 0.5f - cy, rest = r * r - dy * dy;
        if (rest <= 0.0f) continue;
        const float half = sqrtf(rest);
        const int xa = cx - half < 0.0f ? 0 : (int)(cx - half);
        const int xb = cx + half + 1.0f > (float)s_softW ? s_softW : (int)(cx + half + 1.0f);
        const uint16_t* zrow = softZRow(y);
        uint16_t* dst = s_softFb + (size_t)y * s_softW;
        for (int x = xa; x < xb; x++) {
            const float dz = iz - (float)zrow[x >> s_outZShiftX];
            if (dz <= 0.0f) continue;
            const float dx = (float)x + 0.5f - cx, k = 1.0f - (dx * dx + dy * dy) * inv;
            if (k <= 0.0f) continue;
            const int a = (int)((float)alpha * k * (add ? k : 1.0f) * fminf(dz * soft, 1.0f));
            if (a > 5) dst[x] = add ? addLight565(dst[x], col, (uint32_t)a) : GameGfx::blend565(dst[x], col, (uint8_t)a);
        }
    }
}

#ifdef R3D_GPU
void burstMotes(R3dGpu::Burst b) {
    for (int i = 0; i < b.cols; i++) b.col[i] = litColor(b.col[i], b.pos[0], b.pos[1], b.pos[2]);
    R3dGpu::motesBurst(b);
}
#endif
