#pragma once
// Grafikeffekte des 3D-Renderers fuer Android und Linux. Auf dem Tab5 ist nichts davon enthalten.
//
// Nur von LuaRenderer3D.cpp einzubinden, mitten im Namensraum: nutzt dessen Kamera, Himmel und Bildpuffer.
//
//   FX_SURFACE  Belaege: Eine Textur mit 32 x 32 Punkten wird beim Laden auf 256 x 256 vergroessert und bekommt Koernung,
//               Halme oder Maserung aus gerechnetem Rauschen. Neben der Farbe steht je Texel die Neigung der Oberflaeche
//               (Normal Map). Beim Zeichnen beleuchtet die Sonne jede Neigung einzeln.
//   FX_REFLECT  Naesse: Eine Karte in Weltkoordinaten sagt, wo der Boden nass ist. Nasse und polierte Stellen merken sich
//               im Bild, wie glatt sie sind; nach dem Zeichnen laeuft von dort ein gespiegelter Strahl durch das fertige Bild.
//   FX_AO       Umgebungsverdeckung: Ecken und Kontaktstellen werden dunkler, berechnet aus dem Tiefenpuffer.
//   FX_COAT     Klarlack: Himmel, Horizont und Sonne spiegeln sich im Lack der 3D-Karts.
//   FX_GLASS    Edelsteine: Man sieht versetzt und eingefaerbt hindurch, die Facetten blitzen beim Vorbeifahren auf.

enum : int { FX_SURFACE = 1, FX_AO = 2, FX_REFLECT = 4, FX_COAT = 8, FX_GLASS = 16 };
static int s_fxMask = 0;                    // gewuenschte Effekte (setEffects)

// ===== Belaege =====

enum : uint8_t { SURF_NONE = 0, SURF_ASPHALT, SURF_GRASS, SURF_SAND, SURF_WOOD, SURF_TILES, SURF_STONE, SURF_SNOW, SURF_FABRIC, SURF_PLAIN, SURF_KINDS };

static constexpr int HD_SZ = 256, HD_MIPS = 5;
static constexpr int HD_TEXELS = 256 * 256 + 128 * 128 + 64 * 64 + 32 * 32 + 16 * 16;
static constexpr int HD_OFF[HD_MIPS] = { 0, 256 * 256, 256 * 256 + 128 * 128, 256 * 256 + 128 * 128 + 64 * 64, 256 * 256 + 128 * 128 + 64 * 64 + 32 * 32 };

struct Surface {
    uint8_t  kind = SURF_NONE;
    float    relief = 1.0f;                 // Staerke der Normal Map
    uint8_t  gloss = 0;                     // Politur ueberall, 0..31 (Fliesen, Parkett)
    float    wet = 0.0f;                    // Anteil nasser Stellen, 0..1
    uint32_t hash = 0;                      // Fingerabdruck von Vorlage und Art: gleicher Belag wird nicht neu gerechnet
    uint32_t* tex = nullptr;                // je Texel: Farbe (16 Bit), Neigung laengs u und v (je 8 Bit)
};
static Surface  s_surf[MAX_TEX];
static uint16_t s_surfSrc[MAX_TEX][TEX_PIXELS];       // Vorlage 32 x 32, abgelegt von genTex und setTexFromPng

// Karte in Weltkoordinaten: grosse Flecken gegen sichtbare Wiederholung (macro) und Mulden, in denen Wasser steht (pool)
static constexpr int   GROUND_SZ = 128;
static constexpr float GROUND_TILE = 90.0f;           // Weltgroesse der Karte
static uint8_t s_groundMacro[GROUND_SZ * GROUND_SZ], s_groundPool[GROUND_SZ * GROUND_SZ];
static bool    s_groundReady = false;

static inline bool isHdSurface(uint8_t texId) {
    return (s_fxMask & FX_SURFACE) && texId > 0 && texId <= MAX_TEX && s_surf[texId - 1].tex && s_surf[texId - 1].kind != SURF_NONE;
}

// ----- Rauschen (kachelbar) -----

static inline float hash01(int x, int y, uint32_t seed) {
    uint32_t h = (uint32_t)x * 374761393u + (uint32_t)y * 668265263u + seed * 2246822519u;
    h = (h ^ (h >> 13)) * 1274126177u;
    return (float)((h ^ (h >> 16)) & 0xFFFF) * (1.0f / 65535.0f);
}
static inline int wrapI(int v, int n) { v %= n; return v < 0 ? v + n : v; }

// Weiches Rauschen 0..1 mit nx mal ny Gitterzellen je Kachel, u und v in 0..1
static float tileNoise(float u, float v, int nx, int ny, uint32_t seed) {
    const float x = u * (float)nx, y = v * (float)ny;
    const int x0 = (int)floorf(x), y0 = (int)floorf(y);
    float fx = x - (float)x0, fy = y - (float)y0;
    fx = fx * fx * (3.0f - 2.0f * fx); fy = fy * fy * (3.0f - 2.0f * fy);
    const int ax = wrapI(x0, nx), bx = wrapI(x0 + 1, nx), ay = wrapI(y0, ny), by = wrapI(y0 + 1, ny);
    const float a = hash01(ax, ay, seed), b = hash01(bx, ay, seed), c = hash01(ax, by, seed), d = hash01(bx, by, seed);
    return (a + (b - a) * fx) * (1.0f - fy) + (c + (d - c) * fx) * fy;
}
static float tileFbm(float u, float v, int n, int octaves, uint32_t seed) {
    float sum = 0.0f, amp = 0.5f, all = 0.0f;
    for (int i = 0; i < octaves; i++, n *= 2, amp *= 0.5f) { sum += amp * tileNoise(u, v, n, n, seed + (uint32_t)i * 17u); all += amp; }
    return sum / all;
}
// Steinchen: Abstand zum naechsten Punkt (0 = Mitte), dazu eine Zufallszahl des Steins
static float tileCells(float u, float v, int n, uint32_t seed, float* id) {
    const float x = u * (float)n, y = v * (float)n;
    const int x0 = (int)floorf(x), y0 = (int)floorf(y);
    float best = 9.0f;
    for (int j = -1; j <= 1; j++)
        for (int i = -1; i <= 1; i++) {
            const int cx = wrapI(x0 + i, n), cy = wrapI(y0 + j, n);
            const float dx = (float)(x0 + i) + hash01(cx, cy, seed) - x, dy = (float)(y0 + j) + hash01(cx, cy, seed + 1u) - y;
            const float d = dx * dx + dy * dy;
            if (d < best) { best = d; *id = hash01(cx, cy, seed + 2u); }
        }
    return sqrtf(best);
}
static inline float smooth01(float e0, float e1, float x) {
    const float t = clampRangeF((x - e0) / (e1 - e0), 0.0f, 1.0f);
    return t * t * (3.0f - 2.0f * t);
}

static void groundEnsure() {
    if (s_groundReady) return;
    s_groundReady = true;
    for (int y = 0; y < GROUND_SZ; y++)
        for (int x = 0; x < GROUND_SZ; x++) {
            const float u = (float)x / GROUND_SZ, v = (float)y / GROUND_SZ;
            const float m = tileFbm(u, v, 5, 4, 71u), p = tileFbm(u, v, 9, 3, 913u);
            s_groundMacro[y * GROUND_SZ + x] = (uint8_t)clampRangeF(128.0f + (m - 0.5f) * 420.0f, 0.0f, 255.0f);
            s_groundPool[y * GROUND_SZ + x]  = (uint8_t)clampRangeF(128.0f + (p - 0.5f) * 420.0f, 0.0f, 255.0f);
        }
}

// Karte an einer Weltposition, zwischen den Punkten gemittelt. 0..255
static inline float groundAt(const uint8_t* map, float wx, float wz) {
    const float x = wx * ((float)GROUND_SZ / GROUND_TILE) + 4096.0f, y = wz * ((float)GROUND_SZ / GROUND_TILE) + 4096.0f;
    const int xi = (int)x, yi = (int)y;
    const float fx = x - (float)xi, fy = y - (float)yi;
    const int x0 = xi & (GROUND_SZ - 1), x1 = (xi + 1) & (GROUND_SZ - 1);
    const uint8_t* a = map + (yi & (GROUND_SZ - 1)) * GROUND_SZ;
    const uint8_t* b = map + ((yi + 1) & (GROUND_SZ - 1)) * GROUND_SZ;
    const float p = (float)a[x0] + (float)(a[x1] - a[x0]) * fx, q = (float)b[x0] + (float)(b[x1] - b[x0]) * fx;
    return p + (q - p) * fy;
}

// ----- Texturen bauen -----

struct SurfWork {
    uint16_t big[HD_SZ * HD_SZ], tmp[HD_SZ * HD_SZ];
    float    rgb[HD_SZ * HD_SZ][3];
    float    h[HD_SZ * HD_SZ];              // Hoehe in Texeln
    float    mul[HD_SZ * HD_SZ];            // Helligkeit
};

static inline void split565(uint16_t c, float* o) { o[0] = (float)(c >> 11) * (1.0f / 31.0f); o[1] = (float)((c >> 5) & 63) * (1.0f / 63.0f); o[2] = (float)(c & 31) * (1.0f / 31.0f); }
static inline uint16_t join565(const float* c, float mul, float dither) {
    const int r = (int)(clampRangeF(c[0] * mul, 0.0f, 1.0f) * 31.0f + dither), g = (int)(clampRangeF(c[1] * mul, 0.0f, 1.0f) * 63.0f + dither);
    const int b = (int)(clampRangeF(c[2] * mul, 0.0f, 1.0f) * 31.0f + dither);
    return (uint16_t)(((r > 31 ? 31 : r) << 11) | ((g > 63 ? 63 : g) << 5) | (b > 31 ? 31 : b));
}
static inline float lum3(const float* c) { return c[0] * 0.30f + c[1] * 0.59f + c[2] * 0.11f; }

// Gemusterte Vorlage (Fugen, Regale, Bretter) dreimal verdoppeln. Schraege Kanten werden dabei glatt (Scale2x).
static void upscaleCrisp(const uint16_t* src, SurfWork& w) {
    memcpy(w.big, src, TEX_PIXELS * sizeof(uint16_t));
    for (int n = TEX_SZ; n < HD_SZ; n *= 2) {
        memcpy(w.tmp, w.big, (size_t)n * n * sizeof(uint16_t));
        const int m = n - 1;
        for (int y = 0; y < n; y++)
            for (int x = 0; x < n; x++) {
                const uint16_t p = w.tmp[y * n + x], a = w.tmp[((y - 1) & m) * n + x], b = w.tmp[y * n + ((x + 1) & m)];
                const uint16_t c = w.tmp[y * n + ((x - 1) & m)], d = w.tmp[((y + 1) & m) * n + x];
                uint16_t* o = w.big + (size_t)(y * 2) * (n * 2) + x * 2;
                o[0]         = (c == a && c != d && a != b) ? a : p;
                o[1]         = (a == b && a != c && b != d) ? b : p;
                o[n * 2]     = (d == c && d != b && c != a) ? c : p;
                o[n * 2 + 1] = (b == d && b != a && d != c) ? d : p;
            }
    }
    // Kanten ueber drei Punkte weichzeichnen
    for (int y = 0; y < HD_SZ; y++)
        for (int x = 0; x < HD_SZ; x++) {
            float s[3] = {};
            for (int j = -1; j <= 1; j++)
                for (int i = -1; i <= 1; i++) {
                    float c[3];
                    split565(w.big[((y + j) & 255) * HD_SZ + ((x + i) & 255)], c);
                    const float k = (i ? 1.0f : 2.0f) * (j ? 1.0f : 2.0f) / 16.0f;
                    for (int q = 0; q < 3; q++) s[q] += c[q] * k;
                }
            memcpy(w.rgb[y * HD_SZ + x], s, sizeof(s));
        }
}

// Gekoernte Vorlage (Asphalt, Rasen, Sand): einzelne Punkte entfernen, den Rest weich verlaufen lassen. keep = Anteil des Musters
static void upscaleSoft(const uint16_t* src, SurfWork& w, float keep) {
    static float lo[TEX_PIXELS][3], bl[TEX_PIXELS][3];
    float avg[3] = {};
    for (int i = 0; i < TEX_PIXELS; i++) { split565(src[i], lo[i]); for (int q = 0; q < 3; q++) avg[q] += lo[i][q] / TEX_PIXELS; }
    for (int y = 0; y < TEX_SZ; y++)
        for (int x = 0; x < TEX_SZ; x++)
            for (int q = 0; q < 3; q++) {
                float s = 0.0f;
                for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) s += lo[((y + j) & 31) * TEX_SZ + ((x + i) & 31)][q] * (i ? 1.0f : 2.0f) * (j ? 1.0f : 2.0f);
                bl[y * TEX_SZ + x][q] = avg[q] + (s / 16.0f - avg[q]) * keep;
            }
    for (int y = 0; y < HD_SZ; y++)
        for (int x = 0; x < HD_SZ; x++) {
            const float fx0 = ((float)x + 0.5f) / 8.0f - 0.5f, fy0 = ((float)y + 0.5f) / 8.0f - 0.5f;
            const int x0 = (int)floorf(fx0), y0 = (int)floorf(fy0);
            const float fx = smooth01(0.0f, 1.0f, fx0 - (float)x0), fy = smooth01(0.0f, 1.0f, fy0 - (float)y0);
            const float* a = bl[(y0 & 31) * TEX_SZ + (x0 & 31)];       const float* b = bl[(y0 & 31) * TEX_SZ + ((x0 + 1) & 31)];
            const float* c = bl[((y0 + 1) & 31) * TEX_SZ + (x0 & 31)]; const float* d = bl[((y0 + 1) & 31) * TEX_SZ + ((x0 + 1) & 31)];
            for (int q = 0; q < 3; q++)
                w.rgb[y * HD_SZ + x][q] = (a[q] + (b[q] - a[q]) * fx) * (1.0f - fy) + (c[q] + (d[q] - c[q]) * fx) * fy;
        }
}

// Grashalme: kurze gebogene Striche, oben hell, unten dunkel
static void drawBlades(SurfWork& w) {
    for (int i = 0; i < HD_SZ * HD_SZ; i++) { w.h[i] = 0.0f; w.mul[i] = 0.80f; }
    for (int n = 0; n < 5200; n++) {
        float x = hash01(n, 1, 5u) * HD_SZ, y = hash01(n, 2, 5u) * HD_SZ;
        const float a = hash01(n, 3, 5u) * 6.2831853f, len = 7.0f + 9.0f * hash01(n, 4, 5u), bend = (hash01(n, 5, 5u) - 0.5f) * 0.14f;
        const float tone = 0.88f + 0.34f * hash01(n, 6, 5u), top = 1.2f + 2.2f * hash01(n, 7, 5u);
        float dir = a;
        for (float s = 0.0f; s < len; s += 0.7f, dir += bend) {
            const float t = s / len, hh = top * t;
            const int i = (((int)y & 255) * HD_SZ) + ((int)x & 255);
            if (hh >= w.h[i]) { w.h[i] = hh; w.mul[i] = tone * (0.80f + 0.26f * t); }
            x += cosf(dir) * 0.7f; y += sinf(dir) * 0.7f;
        }
    }
}

static void surfaceBuild(int slot) {
    Surface& S = s_surf[slot];
    const uint16_t* src = s_surfSrc[slot];
    uint32_t hash = 2166136261u ^ S.kind;
    for (int i = 0; i < TEX_PIXELS; i++) hash = (hash ^ src[i]) * 16777619u;
    if (S.tex && S.hash == hash) return;
    if (!S.tex) S.tex = (uint32_t*)malloc((size_t)HD_TEXELS * sizeof(uint32_t));
    SurfWork* wp = (SurfWork*)malloc(sizeof(SurfWork));
    if (!S.tex || !wp) { free(wp); free(S.tex); S.tex = nullptr; return; }
    SurfWork& w = *wp;
    S.hash = hash;

    const uint8_t kind = S.kind;
    const bool soft = kind == SURF_ASPHALT || kind == SURF_GRASS || kind == SURF_SAND || kind == SURF_STONE || kind == SURF_SNOW;
    if (soft) upscaleSoft(src, w, kind == SURF_STONE ? 1.0f : 0.85f); else upscaleCrisp(src, w);
    if (kind == SURF_GRASS) drawBlades(w);

    // Holz: Die Maserung laeuft laengs der Bretter, also dort, wo sich die Vorlage weniger aendert
    bool alongU = true;
    if (kind == SURF_WOOD) {
        float du = 0.0f, dv = 0.0f;
        for (int y = 0; y < TEX_SZ; y++)
            for (int x = 0; x < TEX_SZ; x++) {
                float a[3], b[3], c[3];
                split565(src[y * TEX_SZ + x], a); split565(src[y * TEX_SZ + ((x + 1) & 31)], b); split565(src[((y + 1) & 31) * TEX_SZ + x], c);
                du += fabsf(lum3(a) - lum3(b)); dv += fabsf(lum3(a) - lum3(c));
            }
        alongU = du <= dv;
    }
    float mean = 0.0f;
    for (int i = 0; i < HD_SZ * HD_SZ; i++) mean += lum3(w.rgb[i]) / (HD_SZ * HD_SZ);

    for (int y = 0; y < HD_SZ; y++)
        for (int x = 0; x < HD_SZ; x++) {
            const int i = y * HD_SZ + x;
            const float u = ((float)x + 0.5f) / HD_SZ, v = ((float)y + 0.5f) / HD_SZ;
            const float base = clampRangeF(lum3(w.rgb[i]) - mean, -0.25f, 0.12f);     // dunkle Fugen liegen tiefer
            float id = 0.0f;
            switch (kind) {
                case SURF_ASPHALT: {          // Splitt in Bitumen, dazu matte Flecken
                    const float d = tileCells(u, v, 58, 3u, &id), patch = tileFbm(u, v, 4, 3, 9u);
                    const float stone = 1.0f - smooth01(0.22f, 0.62f, d);
                    w.h[i] = stone * (0.8f + 1.1f * id);
                    w.mul[i] = 0.84f + stone * (0.05f + 0.34f * id * id) + (patch - 0.5f) * 0.22f;
                    break;
                }
                case SURF_GRASS:
                    w.mul[i] += (tileFbm(u, v, 5, 3, 21u) - 0.5f) * 0.26f;
                    break;
                case SURF_SAND: {             // Windrippeln und Koerner
                    const float warp = tileFbm(u, v, 4, 3, 31u) * 5.0f;
                    const float rip = sinf(6.2831853f * (v * 7.0f + u * 2.0f) + warp), grain = hash01(x, y, 33u);
                    w.h[i] = rip * 1.1f + tileNoise(u, v, 96, 96, 34u) * 0.9f;
                    w.mul[i] = 0.98f + rip * 0.035f + (grain - 0.5f) * 0.15f + (grain > 0.985f ? 0.14f : 0.0f);
                    break;
                }
                case SURF_WOOD: {
                    const float a = alongU ? u : v, b = alongU ? v : u;
                    const float warp = tileNoise(a, b, 3, 8, 41u) * 0.05f;
                    const float ring = tileNoise(a, b + warp, 3, 74, 42u), pore = tileNoise(a, b, 14, 128, 43u);
                    w.h[i] = base * 13.0f + ring * 0.8f - smooth01(0.72f, 0.9f, pore) * 0.8f;
                    w.mul[i] = 0.90f + ring * 0.20f - smooth01(0.72f, 0.9f, pore) * 0.12f;
                    break;
                }
                case SURF_TILES: {            // glatt mit feinem Schleier, vertiefte Fugen
                    w.h[i] = base * 16.0f + tileFbm(u, v, 6, 2, 51u) * 1.2f;
                    w.mul[i] = 0.97f + (tileFbm(u, v, 10, 4, 52u) - 0.5f) * 0.14f;
                    break;
                }
                case SURF_STONE: {
                    const float f = tileFbm(u, v, 6, 5, 61u), crack = fabsf(tileFbm(u, v, 5, 4, 62u) - 0.5f);
                    w.h[i] = f * 11.0f - (1.0f - smooth01(0.0f, 0.035f, crack)) * 1.8f;
                    w.mul[i] = 0.76f + f * 0.46f - (1.0f - smooth01(0.0f, 0.03f, crack)) * 0.16f;
                    break;
                }
                case SURF_SNOW: {
                    const float f = tileFbm(u, v, 5, 4, 65u), grain = hash01(x, y, 66u);
                    w.h[i] = f * 9.0f + grain * 0.25f;
                    w.mul[i] = 0.95f + (f - 0.5f) * 0.12f + (grain > 0.992f ? 0.16f : 0.0f);
                    break;
                }
                case SURF_FABRIC: {           // Leinwandbindung
                    const float a = sinf(6.2831853f * u * 64.0f), b = sinf(6.2831853f * v * 64.0f);
                    const float t = (((x >> 2) + (y >> 2)) & 1) ? a : b;
                    w.h[i] = t * 0.55f + base * 5.0f;
                    w.mul[i] = 0.96f + t * 0.05f + (tileNoise(u, v, 40, 40, 71u) - 0.5f) * 0.14f;
                    break;
                }
                default:                      // Regale, Markisen: nur saubere Kanten und ein Hauch Relief
                    w.h[i] = base * 6.0f;
                    w.mul[i] = 1.0f;
                    break;
            }
        }

    static const uint8_t BAYER[4][4] = { { 0, 8, 2, 10 }, { 12, 4, 14, 6 }, { 3, 11, 1, 9 }, { 15, 7, 13, 5 } };
    for (int y = 0; y < HD_SZ; y++)
        for (int x = 0; x < HD_SZ; x++) {
            const int i = y * HD_SZ + x;
            const float gx = w.h[y * HD_SZ + ((x + 1) & 255)] - w.h[y * HD_SZ + ((x - 1) & 255)];
            const float gy = w.h[((y + 1) & 255) * HD_SZ + x] - w.h[((y - 1) & 255) * HD_SZ + x];
            const int nx = (int)clampRangeF(-gx * 32.0f, -127.0f, 127.0f), ny = (int)clampRangeF(-gy * 32.0f, -127.0f, 127.0f);
            S.tex[i] = (uint32_t)join565(w.rgb[i], w.mul[i], ((float)BAYER[y & 3][x & 3] + 0.5f) / 16.0f) |
                       ((uint32_t)(uint8_t)(int8_t)nx << 16) | ((uint32_t)(uint8_t)(int8_t)ny << 24);
        }
    // Fernstufen: Farbe und Neigung mitteln, dadurch wird das Relief in der Ferne von selbst flach
    for (int m = 1; m < HD_MIPS; m++) {
        const int n = HD_SZ >> m, p = n * 2;
        const uint32_t* s = S.tex + HD_OFF[m - 1];
        uint32_t* d = S.tex + HD_OFF[m];
        for (int y = 0; y < n; y++)
            for (int x = 0; x < n; x++) {
                const uint32_t q[4] = { s[y * 2 * p + x * 2], s[y * 2 * p + x * 2 + 1], s[(y * 2 + 1) * p + x * 2], s[(y * 2 + 1) * p + x * 2 + 1] };
                int r = 2, g = 2, b = 2, nx = 0, ny = 0;
                for (uint32_t t : q) { r += (t >> 11) & 31; g += (t >> 5) & 63; b += t & 31; nx += (int8_t)(t >> 16); ny += (int8_t)(t >> 24); }
                d[y * n + x] = (uint32_t)((r >> 2) << 11 | (g >> 2) << 5 | (b >> 2)) | ((uint32_t)(uint8_t)(int8_t)(nx / 4) << 16) | ((uint32_t)(uint8_t)(int8_t)(ny / 4) << 24);
            }
    }
    free(wp);
}

static void surfacesRelease() {
    for (Surface& S : s_surf) { free(S.tex); S = Surface{}; }
}

// ===== Bildpuffer der Nachbearbeitung =====

static std::vector<uint16_t> s_fxZ;         // Tiefe des ganzen Bildes (sonst gibt es sie nur streifenweise)
static std::vector<uint32_t> s_fxGloss;     // je Bildpunkt: Tiefe (16) | nur Treffer (1) | Glaette (5) | Neigung x, y (je 5)
static std::vector<uint8_t>  s_fxAo, s_fxAoTmp;   // halbe Aufloesung
static std::vector<uint16_t> s_fxHalf, s_fxQuarter;   // verkleinertes Bild als Quelle der Spiegelung
static bool s_fxFrame = false;              // dieses Bild wird nachbearbeitet
static std::atomic<bool> s_fxAnyGloss{false};
static bool  s_atmoInBand = false;          // Tageslicht laeuft streifenweise mit (LuaRenderer3DAtmo.h)
static float s_atmoNow = 0.0f;              // Uhr fuer Regen, Ringe und Sterne

static inline bool fxGlossOn() { return s_fxFrame && (s_fxMask & FX_REFLECT); }

// Eintrag gilt nur, solange die Tiefe noch dieselbe ist. So muss niemand aufraeumen, der den Punkt spaeter uebermalt.
static inline uint32_t glossTag(int32_t k, int smooth, int nx, int ny, bool hitsOnly) {
    return ((uint32_t)k << 16) | (hitsOnly ? 0x8000u : 0u) | ((uint32_t)smooth << 10) | ((uint32_t)(nx & 31) << 5) | (uint32_t)(ny & 31);
}

// ===== Belag zeichnen =====

struct HdSpan {
    const uint32_t* tex;                    // Fernstufe
    int      mip;
    int      lx, ly;                        // Sonne laengs u und v dieser Flaeche
    int      fog;                           // 0..32
    int32_t  mac, dmac;                     // Helligkeit grosser Flecken, 32 = unveraendert (16.16)
    int32_t  wet, dwet;                     // Glaette 0..31 (16.16)
    const int8_t (*ripple)[2];              // Regenringe, sonst nullptr
    int      gloss;                         // davon Politur: glaenzt, macht aber nicht dunkel
    bool     tag;                           // Glaette fuer die Spiegelung merken
};

// a = -32..32: nach Schwarz oder Weiss
static inline uint16_t light565(uint16_t c, int a) {
    const int s = a >> 31;                                        // 0 heller, -1 dunkler
    return blend565(c, (uint16_t)~s, (uint32_t)((a ^ s) - s));
}

template<bool WET>
static inline void hdPixel(uint16_t* cd, uint16_t* zd, uint32_t* gd, int32_t k, uint32_t t, const HdSpan& h, int32_t mac, int32_t wet, const int8_t* rip) {
    int nx = (int8_t)(t >> 16), ny = (int8_t)(t >> 24);
    int a = (nx * h.lx + ny * h.ly) >> 9;
    if (WET) {
        const int w = wet >> 16, pool = w - h.gloss;
        if (rip && pool > 10) { nx += rip[0]; ny += rip[1]; }
        a = ((a * (32 - w)) >> 5) + (mac >> 16) - 32 - (pool > 0 ? (pool * 9) >> 5 : 0);     // Wasser glaettet und dunkelt
        if (w > 0 && h.tag) *gd = glossTag(k, w, (nx * (36 - w)) >> 8, (ny * (36 - w)) >> 8, false);
    } else {
        a += (mac >> 16) - 32;
    }
    a = (((a + 32) * h.fog) >> 5) - 32;
    a = a < -28 ? -28 : (a > 20 ? 20 : a);
    *cd = light565((uint16_t)t, a);
    *zd = (uint16_t)k;
}

R3D_HOT static void writeSpanHd(uint16_t* crow, uint16_t* zrow, uint32_t* grow, int y, int sx0, int len, const HdSpan& h,
                                int32_t iz, int32_t step12, int32_t u16, int32_t v16, int32_t du16, int32_t dv16) {
    uint16_t* zd = zrow + sx0;
    uint16_t* cd = crow + sx0;
    uint32_t* gd = grow ? grow + sx0 : nullptr;
    const int sh = 16 + h.mip, bits = 8 - h.mip;
    const uint32_t m = (uint32_t)(HD_SZ >> h.mip) - 1u;
    // Benachbarte Bildpunkte lesen um Bruchteile eines Texels versetzt (2 x 2), das verwischt Texelkanten aus der Naehe
    static constexpr uint32_t DU[2][2] = { { 0x4000, 0x8000 }, { 0xC000, 0x0000 } }, DV[2][2] = { { 0x0000, 0xC000 }, { 0x8000, 0x4000 } };
    const uint32_t* du = DU[y & 1];
    const uint32_t* dv = DV[y & 1];
    int32_t mac = h.mac, wet = h.wet;
    uint32_t u = (uint32_t)u16, v = (uint32_t)v16;
    const bool isWet = h.wet > 65535 || h.wet + h.dwet * len > 65535;
    if (!isWet && len <= 32) {
        // Trocken, der Normalfall: erst alle Texel holen, dann ohne Spruenge rechnen (Vektorbefehle). Ergebnis wie hdPixel<false>.
        uint32_t tb[32];
        for (int i = 0; i < len; i++, u += (uint32_t)du16, v += (uint32_t)dv16) {
            const int j = (sx0 + i) & 1;
            tb[i] = h.tex[((((v + dv[j]) >> sh) & m) << bits) | (((u + du[j]) >> sh) & m)];
        }
        const int lx = h.lx, ly = h.ly, fog = h.fog, dmac = h.dmac;
#pragma GCC ivdep
        for (int i = 0; i < len; i++) {
            const int32_t t = (int32_t)tb[i], z = zd[i];
            int32_t k = (iz + i * step12) >> 12;
            k = k > 65535 ? 65535 : k;
            int32_t a = ((((int32_t)((uint32_t)t << 8) >> 24) * lx + (t >> 24) * ly) >> 9) + ((mac + i * dmac) >> 16) - 32;
            a = (((a + 32) * fog) >> 5) - 32;
            a = a < -28 ? -28 : (a > 20 ? 20 : a);
            const int32_t s = a >> 31;
            const uint32_t w = (uint32_t)((a ^ s) - s), b = ((uint32_t)(t & 0xFFFF) | ((uint32_t)t << 16)) & 0x07E0F81Fu, f = ~(uint32_t)s & 0x07E0F81Fu;
            const uint32_t r = (b + (((f - b) * w) >> 5)) & 0x07E0F81Fu;       // wie blend565
            const uint16_t c = (uint16_t)(r | (r >> 16));
            const bool vis = k > z;
            cd[i] = vis ? c : cd[i];
            zd[i] = (uint16_t)(vis ? k : z);
        }
        return;
    }
    for (int i = 0; i < len; i++, iz += step12, u += (uint32_t)du16, v += (uint32_t)dv16, mac += h.dmac, wet += h.dwet) {
        int32_t k = iz >> 12;
        if (k <= (int32_t)zd[i]) continue;
        if (k > 65535) k = 65535;
        const int j = (sx0 + i) & 1;
        const uint32_t t = h.tex[((((v + dv[j]) >> sh) & m) << bits) | (((u + du[j]) >> sh) & m)];
        if (isWet) hdPixel<true>(cd + i, zd + i, gd + i, k, t, h, mac, wet,
                                 h.ripple ? h.ripple[(((v >> sh) << h.mip) >> 1 & 63u) << 6 | (((u >> sh) << h.mip) >> 1 & 63u)] : nullptr);
        else       hdPixel<false>(cd + i, zd + i, nullptr, k, t, h, mac, 0, nullptr);
    }
    if (isWet && h.tag && !s_fxAnyGloss.load(std::memory_order_relaxed)) s_fxAnyGloss.store(true, std::memory_order_relaxed);
}

// Sonne laengs der Texturachsen einer Flaeche, -127..127
static void surfaceLight(const Quad3D& q, float relief, int8_t& lx, int8_t& ly) {
    const float e1[3] = { q.x[1] - q.x[0], q.y[1] - q.y[0], q.z[1] - q.z[0] }, e2[3] = { q.x[2] - q.x[0], q.y[2] - q.y[0], q.z[2] - q.z[0] };
    const float du1 = q.u[1] - q.u[0], dv1 = q.v[1] - q.v[0], du2 = q.u[2] - q.u[0], dv2 = q.v[2] - q.v[0];
    const float det = du1 * dv2 - du2 * dv1;
    lx = ly = 0;
    if (fabsf(det) < 1e-9f) return;
    const float s = det > 0.0f ? 1.0f : -1.0f;
    const bool sun = s_sunStrength > 0.0f;                       // drinnen: Licht schraeg von oben
    const float L[3] = { sun ? s_sunX : 0.45f, sun ? s_sunY : 0.75f, sun ? s_sunZ : 0.48f };
    float t = 0.0f, b = 0.0f, tl = 0.0f, bl = 0.0f;
    for (int i = 0; i < 3; i++) {
        const float T = (e1[i] * dv2 - e2[i] * dv1) * s, B = (e2[i] * du1 - e1[i] * du2) * s;
        t += T * L[i]; tl += T * T; b += B * L[i]; bl += B * B;
    }
    if (tl < 1e-12f || bl < 1e-12f) return;
    const float k = 110.0f * relief;
    lx = (int8_t)clampRangeF(t / sqrtf(tl) * k, -127.0f, 127.0f);
    ly = (int8_t)clampRangeF(b / sqrtf(bl) * k, -127.0f, 127.0f);
}

static float s_wetness = -1.0f;             // Wetter: 0 trocken .. 1 nach langem Regen, unter 0 = fester Wert der Strecke

// Wie viel Wasser ein Belag bei Regen hoechstens zeigt, je Art. Sand und Rasen schlucken fast alles.
static const float SURF_SOAK[SURF_KINDS] = { 0, 0.56f, 0.0f, 0.0f, 0.30f, 0.30f, 0.34f, 0.12f, 0.0f, 0.0f };
// Anteil nasser Stellen eines Belags
static inline float surfaceWetness(const Surface& S) {
    if (s_wetness < 0.0f) return S.wet;
    return s_wetness * fmaxf(S.wet, SURF_SOAK[S.kind]);
}

// Glaette aus Politur und Wasserstand an einer Weltposition, 0..31
static inline float surfaceWetAt(const Surface& S, float wx, float wz) {
    float w = (float)S.gloss;
    const float wetPart = surfaceWetness(S);
    if (wetPart > 0.0f) {
        const float edge = 215.0f - 170.0f * wetPart;               // je nasser, desto mehr Mulden sind voll
        const float p = groundAt(s_groundPool, wx, wz);
        const float damp = smooth01(edge - 55.0f, edge, p) * 11.0f, pool = smooth01(edge, edge + 14.0f, p) * 18.0f;
        w = fmaxf(w, damp + pool);
        if (s_wetness > 0.0f) w = fmaxf(w, s_wetness * SURF_SOAK[S.kind] * 20.0f);     // nach Regen glaenzt auch der Rest ein wenig
    }
    return w;
}

// ===== Klarlack =====

static constexpr int     COAT_SZ = 64;
static constexpr float   COAT_FAR = 26.0f;  // weiter weg sieht man den Glanz nicht mehr
static uint32_t s_coatEnv[COAT_SZ * COAT_SZ];         // Farbe | Deckkraft << 16, nach Neigung der Flaeche zur Kamera

static uint16_t skyColorAt(float el) {                // el = Hoehe ueber dem Horizont, 0..1; Mitte des Blickfelds
    if (!s_skyUsePano || !s_skyPano || !s_skyPano->rgb) return 0xEF7D;
    const int pw = (int)s_skyPano->w, ph = (int)s_skyPano->h;
    int sy = (int)((float)ph * (0.80f - 0.78f * el));
    sy = sy < 0 ? 0 : (sy >= ph ? ph - 1 : sy);
    float sum[3] = {};
    const int cx = (int)((s_skyUStart16 >> 16) + (int32_t)(((int64_t)s_skyUDu16 * (s_rw / 2)) >> 16));
    for (int j = -4; j < 4; j++) {
        float c[3];
        split565(s_skyPano->rgb[sy * pw + wrapI(cx + j * pw / 48, pw)], c);
        for (int q = 0; q < 3; q++) sum[q] += c[q] / 8.0f;
    }
    return join565(sum, 1.0f, 0.5f);
}

// Je Bild: Was sieht man im Lack, wenn die Flaeche so und so zur Kamera steht?
static void coatPrepare() {
    uint16_t sky[8];
    for (int i = 0; i < 8; i++) sky[i] = skyColorAt((float)i / 7.0f);
    const bool sun = s_sunStrength > 0.0f;
    float L[3] = { sun ? s_sunX : -0.35f, sun ? s_sunY : 0.86f, sun ? s_sunZ : -0.36f };
    const float lx = L[0] * s_rx + L[1] * s_ry + L[2] * s_rz, ly = L[0] * s_ux + L[1] * s_uy + L[2] * s_uz, lz = L[0] * s_fx + L[1] * s_fy + L[2] * s_fz;
    // Was nur an der Neigung haengt, steht fest
    static float RX[COAT_SZ * COAT_SZ], RY[COAT_SZ * COAT_SZ], RZ[COAT_SZ * COAT_SZ], FR[COAT_SZ * COAT_SZ];
    static bool made = false;
    for (int i = 0; !made && i < COAT_SZ * COAT_SZ; i++) {
        const float nx = ((float)(i % COAT_SZ) + 0.5f) / (COAT_SZ / 2) - 1.0f, ny = ((float)(i / COAT_SZ) + 0.5f) / (COAT_SZ / 2) - 1.0f;
        const float nz = -sqrtf(fmaxf(0.0f, 1.0f - nx * nx - ny * ny)), edge = 1.0f + nz;       // zur Kamera
        RX[i] = -2.0f * nz * nx; RY[i] = -2.0f * nz * ny; RZ[i] = 1.0f - 2.0f * nz * nz;       // Blick (0, 0, 1) an der Flaeche gespiegelt
        FR[i] = 0.10f + 0.62f * edge * edge * edge;
    }
    made = true;
    float col[9][3];                                  // 8: nach unten gespiegelt, der dunkle Boden
    for (int i = 0; i < 8; i++) split565(sky[i], col[i]);
    col[8][0] = col[8][1] = col[8][2] = 0.16f;
    const float uy = s_uy, fy = s_fy;
    for (int y = 0; y < COAT_SZ; y++) {
        const float *qx = RX + y * COAT_SZ, *qy = RY + y * COAT_SZ, *qz = RZ + y * COAT_SZ, *fr = FR + y * COAT_SZ;
        float A[COAT_SZ], S[COAT_SZ], W[COAT_SZ];
        int   at[COAT_SZ];
        const auto lim = [](float v) { v = v < 0.0f ? 0.0f : v; return v > 1.0f ? 1.0f : v; };
        for (int x = 0; x < COAT_SZ; x++) {           // ohne Spruenge, damit der Uebersetzer mehrere auf einmal rechnet
            const float up = qy[x] * uy + qz[x] * fy, e0 = lim((up - 0.02f) * 10.0f), e1 = lim((up - 0.45f) * (1.0f / 0.30f));
            const float band = 0.16f * e0 * e0 * (3.0f - 2.0f * e0) * (1.0f - e1 * e1 * (3.0f - 2.0f * e1));       // heller Streifen am Horizont
            const float d = lim(qx[x] * lx + qy[x] * ly + qz[x] * lz), d2 = d * d, d4 = d2 * d2, d8 = d4 * d4, d16 = d8 * d8;
            const float spec = d16 * d16 * 1.1f + d8 * 0.16f, sp = spec > 0.95f ? 0.95f : spec;
            const float a = up > 0.0f ? fr[x] + band : fr[x] * 0.75f, both = a + sp;
            at[x] = up > 0.0f ? (int)(lim(up) * 7.0f) : 8;
            W[x] = 1.0f / (both + 1e-6f); S[x] = sp * W[x]; W[x] *= a;
            A[x] = both > 0.95f ? 0.95f : both;
        }
        for (int x = 0; x < COAT_SZ; x++) {
            const float* k = col[at[x]];
            const float c[3] = { k[0] * W[x] + S[x], k[1] * W[x] + S[x], k[2] * W[x] + S[x] };
            s_coatEnv[y * COAT_SZ + x] = (uint32_t)join565(c, 1.0f, 0.5f) | ((uint32_t)(A[x] * 32.0f + 0.5f) << 16);
        }
    }
}

// Lack ueber das schon Gemalte legen, wo dieselbe Flaeche noch zu sehen ist
R3D_HOT static void writeSpanCoat(uint16_t* crow, const uint16_t* zrow, int sx0, int len, int32_t iz, int32_t step12,
                                  int32_t u16, int32_t v16, int32_t du16, int32_t dv16) {
    for (int i = sx0; i < sx0 + len; i++, iz += step12, u16 += du16, v16 += dv16) {
        const int32_t k = iz >> 12;
        if (k + 1 < (int32_t)zrow[i]) continue;
        int u = u16 >> 16, v = v16 >> 16;
        u = u < 0 ? 0 : (u >= COAT_SZ ? COAT_SZ - 1 : u); v = v < 0 ? 0 : (v >= COAT_SZ ? COAT_SZ - 1 : v);
        const uint32_t e = s_coatEnv[v * COAT_SZ + u];
        crow[i] = blend565(crow[i], (uint16_t)e, e >> 16);
    }
}

// ===== Edelsteine =====
// Jede Facette ist eine Rechnung je Dreieck: Hintergrund * mul + add. Flach gesehene Facetten spiegeln mehr und lassen
// weniger durch. In den Tiefenpuffer kommt nichts, Schatten und Spiegelungen gelten also weiter dem Hintergrund.

struct GlassLook { uint16_t mul, add; int8_t bend; bool back; };

static GlassLook glassLook(const Quad3D& q, uint16_t col, float dx, float dy, float dz, float pxPerUnit) {
    static const float LIGHT[2][3] = { { 0.35f, 0.87f, 0.35f }, { -0.48f, -0.62f, 0.62f } };    // Oeffnung oben, Lava unten
    static const float TONE[2][3]  = { { 1.0f, 1.0f, 1.0f }, { 1.0f, 0.62f, 0.30f } };
    const float nl = sqrtf(q.nx * q.nx + q.ny * q.ny + q.nz * q.nz) + 1e-6f, dl = sqrtf(dx * dx + dy * dy + dz * dz) + 1e-6f;
    float nx = q.nx / nl, ny = q.ny / nl, nz = q.nz / nl;
    dx /= dl; dy /= dl; dz /= dl;
    float dn = dx * nx + dy * ny + dz * nz;
    const bool back = dn > 0.0f;
    if (back) { nx = -nx; ny = -ny; nz = -nz; dn = -dn; }
    const float g = 1.0f + dn, fres = g * g * g;
    const float mx = dx - 2.0f * dn * nx, my = dy - 2.0f * dn * ny, mz = dz - 2.0f * dn * nz;    // gespiegelter Blick
    float glint[3] = {};
    for (int l = 0; l < 2; l++) {
        const float d = mx * LIGHT[l][0] + my * LIGHT[l][1] + mz * LIGHT[l][2];
        if (d <= 0.0f) continue;
        const float p = d * d * d * d, a = p * p * (back ? 0.35f : 0.75f);
        for (int i = 0; i < 3; i++) glint[i] += a * TONE[l][i];
    }
    float c[3] = { (float)(col >> 11) / 31.0f, (float)((col >> 5) & 63) / 63.0f, (float)(col & 31) / 31.0f };
    const float top = fmaxf(fmaxf(c[0], c[1]), fmaxf(c[2], 0.1f));
    for (float& v : c) v = v / top * (0.55f + 0.45f * top);                                     // Steine leuchten kraeftiger als Fels
    const float body = back ? 0.12f : 0.27f + 0.45f * fres, clear = back ? 0.92f : 0.92f - 0.55f * fres;
    float mul[3], add[3];
    for (int i = 0; i < 3; i++) {
        mul[i] = clear * (0.62f + 0.38f * c[i]);
        add[i] = clampRangeF(c[i] * body + glint[i], 0.0f, 1.0f);
    }
    const auto pack = [](const float* v) {
        return (uint16_t)(((int)(v[0] * 31.0f + 0.5f) << 11) | ((int)(v[1] * 63.0f + 0.5f) << 5) | (int)(v[2] * 31.0f + 0.5f));
    };
    const float side = nx * s_rx + ny * s_ry + nz * s_rz;
    return { pack(mul), pack(add), (int8_t)(back ? 0.0f : clampRangeF(-side * q.rad * 0.35f * pxPerUnit, -100.0f, 100.0f)), back };
}

R3D_HOT static void writeSpanGlass(uint16_t* crow, uint16_t* zrow, int sx0, int len, int rw, int32_t iz, int32_t step12, const Tri2D& tr) {
    const uint32_t mr = tr.glassMul >> 11, mg = (tr.glassMul >> 5) & 63, mb = tr.glassMul & 31;
    const uint32_t ar = tr.glassAdd >> 11, ag = (tr.glassAdd >> 5) & 63, ab = tr.glassAdd & 31;
    for (int i = sx0; i < sx0 + len; i++, iz += step12) {
        const int32_t k = iz >> 12;
        if (k <= (int32_t)zrow[i]) continue;
        if (zrow[i] == 0) {                                     // dahinter kommt spaeter der Himmel: hier nicht durchsichtig
            crow[i] = tr.col; zrow[i] = (uint16_t)(k > 65535 ? 65535 : k);
            continue;
        }
        int s = i + tr.bend;
        if (s < 0 || s >= rw || zrow[s] == 0 || (int32_t)zrow[s] >= k) s = i;      // nichts hereinziehen, was davor steht
        const uint32_t p = crow[s];
        uint32_t r = (((p >> 11) * mr) >> 5) + ar, g = ((((p >> 5) & 63) * mg) >> 6) + ag, b = (((p & 31) * mb) >> 5) + ab;
        if (r > 31) r = 31;
        if (g > 63) g = 63;
        if (b > 31) b = 31;
        crow[i] = (uint16_t)((r << 11) | (g << 5) | b);
    }
}

// ===== Nachbearbeitung =====
// Laeuft nach allen Streifen und vor den gemalten Bildern, verteilt auf alle Kerne (fxRun in LuaRenderer3D.cpp).

static constexpr float AO_RADIUS = 0.9f;    // so weit wirkt eine Ecke, in Welteinheiten
static constexpr float AO_FAR = 75.0f;
static constexpr int   FX_ROWS = 16;        // Bildzeilen je Arbeitspaket, durch 4 teilbar

static float    s_sunGlint = 1.0f;          // Glanz der Sonne auf nassem Boden, das Wetter nimmt ihn zurueck
static uint16_t s_sunGlintCol = 0xFFFB;

// ao, light, shrink, mirror: was in diesem Bild zu tun ist (fxFinish)
struct FxJob { uint16_t* fb; int w, h; float halfW, halfH, fov; bool ao, light, shrink, mirror; };
static FxJob s_fxJob;

// 1/z ist auf einer ebenen Flaeche im Bild eine Gerade: Der Mittelwert zweier gegenueberliegender Punkte gleicht dort genau
// der Mitte. Liegt er darueber, ist die Mitte eine Kehle, also eine Ecke oder Kontaktstelle. Das spart jede Normale.
// Je Punkt nur zwei Paare; Richtung und Weite wechseln in einem Muster aus 4 x 4 Punkten, das fxAoBlur wieder mittelt.
static void fxAoRows(int y0, int y1) {
    const FxJob& J = s_fxJob;
    const int aw = J.w >> 1;
    const uint16_t* Z = s_fxZ.data();
    static const uint8_t ORDER[16] = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 };
    float DX[16], DY[16], RS[16];
    for (int i = 0; i < 16; i++) {
        const float a = (float)ORDER[i] * (3.14159265f / 32.0f);                     // zweites Paar steht senkrecht dazu
        DX[i] = cosf(a); DY[i] = sinf(a); RS[i] = 0.35f + 0.65f * (float)ORDER[(i * 7 + 3) & 15] / 15.0f;
    }
    const float minIz = Z_SCALE / AO_FAR;
    for (int hy = y0 >> 1; hy < y1 >> 1; hy++) {
        uint8_t* out = s_fxAoTmp.data() + (size_t)hy * aw;
        const int y = hy * 2;
        for (int hx = 0; hx < aw; hx++) {
            const int x = hx * 2, zc = Z[(size_t)y * J.w + x];
            out[hx] = 0;
            if ((float)zc < minIz || zc > 40000) continue;
            const int p = ((hy & 3) << 2) | (hx & 3);
            const float r = clampRangeF(AO_RADIUS * RS[p] * J.fov * (float)zc * (1.0f / Z_SCALE), 2.0f, 60.0f);
            const int ax = (int)lrintf(DX[p] * r), ay = (int)lrintf(DY[p] * r);
            int bend[2] = { 0, 0 };                                                  // Kehle laengs beider Paare, im Mass des Puffers
            for (int s = 0; s < 2; s++) {
                const int ox = s ? -ay : ax, oy = s ? ax : ay, ex = ox < 0 ? -ox : ox, ey = oy < 0 ? -oy : oy;
                if (x < ex || x + ex >= J.w || y < ey || y + ey >= J.h) continue;
                const int z1 = Z[(size_t)(y + oy) * J.w + x + ox], z2 = Z[(size_t)(y - oy) * J.w + x - ox];
                if (z1 && z2) bend[s] = z1 + z2 - 2 * zc - 2;
            }
            if (bend[0] <= 0 && bend[1] <= 0) continue;                              // eben oder Kante nach aussen, also die meisten Punkte
            const float inv = 1.0f / (float)zc, rel = 0.5f * Z_SCALE * inv * inv / (AO_RADIUS * RS[p]);   // Unterschied im Puffer -> Anteil am Radius
            float occ = 0.0f;
            for (int s = 0; s < 2; s++) {
                const float c = (float)bend[s] * rel - 0.10f;                        // flache Kanten (Randstein, Linie) zaehlen nicht
                if (c > 0.0f && c < 1.6f) occ += c * (1.6f - c);                     // was weit davor steht, verdeckt nicht
            }
            const float far = minIz * inv;
            out[hx] = (uint8_t)(clampRangeF(occ * (1.0f - far * far), 0.0f, 1.0f) * 255.0f);
        }
    }
}

// Muster von 4 x 4 Punkten mitteln
static void fxAoBlur(int y0, int y1) {
    const FxJob& J = s_fxJob;
    const int aw = J.w >> 1, ah = J.h >> 1;
    for (int hy = y0 >> 1; hy < y1 >> 1; hy++) {
        const uint8_t* r[4];
        for (int j = 0; j < 4; j++) { int k = hy - 1 + j; k = k < 0 ? 0 : (k >= ah ? ah - 1 : k); r[j] = s_fxAoTmp.data() + (size_t)k * aw; }
        uint8_t* out = s_fxAo.data() + (size_t)hy * aw;
        const auto col = [&](int x) { x = x < 0 ? 0 : (x >= aw ? aw - 1 : x); return r[0][x] + r[1][x] + r[2][x] + r[3][x]; };
        int sum = col(-2) + col(-1) + col(0) + col(1);
        int c0 = col(-2), c1 = col(-1), c2 = col(0), c3 = col(1);
        for (int x = 0; x < aw; x++) {
            const int c = col(x + 2);
            sum += c - c0; c0 = c1; c1 = c2; c2 = c3; c3 = c;
            out[x] = (uint8_t)(sum >> 4);
        }
    }
}

static void fxAoApplyRows(int y0, int y1) {
    const FxJob& J = s_fxJob;
    const int aw = J.w >> 1, ah = J.h >> 1;
    static const uint8_t DITHER[2][2] = { { 1, 5 }, { 7, 3 } };
    for (int y = y0; y < y1; y++) {
        const int hy = (y >> 1) < ah ? y >> 1 : ah - 1;
        const uint8_t* a = s_fxAo.data() + (size_t)hy * aw;
        uint16_t* row = J.fb + (size_t)y * J.w;
        for (int hx = 0; hx < aw; hx++) {
            if (a[hx] < 6) continue;
            for (int i = 0; i < 2; i++) {
                const int d = (((a[hx] * 3) >> 3) + DITHER[y & 1][i]) >> 3;         // 0..12 von 32
                uint16_t& c = row[hx * 2 + i];
                c = blend565(c, 0x0841, (uint32_t)d);
            }
        }
    }
}

static inline uint16_t avg565(uint16_t a, uint16_t b) { return (uint16_t)((a & b) + (((a ^ b) & 0xF7DEu) >> 1)); }

static void fxShrinkRows(int y0, int y1) {
    const FxJob& J = s_fxJob;
    const int hw = J.w >> 1, qw = J.w >> 2;
    for (int hy = y0 >> 1; hy < y1 >> 1; hy++) {
        const uint16_t* s = J.fb + (size_t)hy * 2 * J.w;
        uint16_t* d = s_fxHalf.data() + (size_t)hy * hw;
        for (int x = 0; x < hw; x++) d[x] = avg565(s[x * 2], s[x * 2 + 1 + J.w]);
    }
    for (int qy = y0 >> 2; qy < y1 >> 2; qy++) {
        const uint16_t* s = s_fxHalf.data() + (size_t)qy * 2 * hw;
        uint16_t* d = s_fxQuarter.data() + (size_t)qy * qw;
        for (int x = 0; x < qw; x++) d[x] = avg565(avg565(s[x * 2], s[x * 2 + 1]), avg565(s[x * 2 + hw], s[x * 2 + 1 + hw]));
    }
}

// Der Strahl einer am Boden gespiegelten Blickrichtung ist im Bild eine Gerade zu einem Fluchtpunkt ueber dem Horizont, und
// 1/z faellt auf ihr gleichmaessig auf 0. Die Hoehe des Fluchtpunkts haengt nur von der Bildzeile ab.
static void fxReflectRows(int y0, int y1) {
    const FxJob& J = s_fxJob;
    const uint16_t* Z = s_fxZ.data();
    static constexpr int STEPS = 14;
    static constexpr float T[STEPS + 1] = { 0.0f, 0.012f, 0.03f, 0.055f, 0.085f, 0.12f, 0.165f, 0.22f, 0.285f, 0.36f, 0.445f, 0.54f, 0.65f, 0.78f, 0.92f };
    float TJ[2][STEPS];                                                              // jeder zweite Strahl geht halbe Schritte versetzt
    for (int s = 0; s < STEPS; s++) { TJ[0][s] = T[s + 1]; TJ[1][s] = T[s + 1] - (T[s + 1] - T[s]) * 0.5f; }
    // Sonne im Bild, fuer den Glanz auf nassem Asphalt
    const float sf = s_sunX * s_fx + s_sunY * s_fy + s_sunZ * s_fz;
    const bool sun = s_skyUsePano && s_sunStrength > 0.0f && sf > 0.05f && s_sunGlint > 0.02f;
    const float sunX = sun ? J.halfW + J.fov * (s_sunX * s_rx + s_sunY * s_ry + s_sunZ * s_rz) / sf : 0.0f;
    const float sunY = sun ? J.halfH - J.fov * (s_sunX * s_ux + s_sunY * s_uy + s_sunZ * s_uz) / sf : 0.0f;
    const int hw = J.w >> 1, hh = J.h >> 1, qw = J.w >> 2, qh = J.h >> 2;
    const float fresMin = 0.12f + 0.20f * fmaxf(s_wetness, 0.0f);

    // Strahl je Bildzeile: Hoehe des Fluchtpunkts, Kehrwert der Streckung, Spiegelgrad nach Blickwinkel
    struct Line { const uint32_t* G; const uint16_t* z; uint16_t* c; float vy, invK, fres; bool ok; } L[2];
    const auto valid = [&](const Line& l, int x) { return l.ok && (l.G[x] >> 16) == l.z[x] && l.z[x] != 0; };
    // Fluchtpunkt eines Bildpunkts, verschoben um die Neigung des Belags
    const auto vanish = [&](const Line& l, int x, float& vx, float& vy) {
        const uint32_t g = l.G[x];
        const float rough = (float)(32 - ((int)(g >> 10) & 31)) * J.fov * 0.00042f;
        vx = J.halfW + ((float)x + 0.5f - J.halfW) * l.invK + (float)(((int)((g >> 5) & 31) ^ 16) - 16) * rough;
        vy = l.vy + (float)(((int)(g & 31) ^ 16) - 16) * rough;
    };

    for (int yb = y0; yb < y1; yb += 2) {
        for (int j = 0; j < 2; j++) {
            const int y = yb + j;
            Line& l = L[j];
            l.ok = false;
            if (y >= y1) continue;
            const float Y = (J.halfH - ((float)y + 0.5f)) / J.fov, dy = s_fy + Y * s_uy;
            if (dy > -0.004f) continue;                                              // Blick geht nicht nach unten
            const float kf = 1.0f - 2.0f * dy * s_fy;
            if (kf < 0.05f) continue;
            const float one = 1.0f + dy / sqrtf(1.0f + Y * Y);
            l = { s_fxGloss.data() + (size_t)y * J.w, Z + (size_t)y * J.w, J.fb + (size_t)y * J.w,
                  J.halfH - J.fov * (Y - 2.0f * dy * s_uy) / kf, 1.0f / kf, fresMin + 0.80f * one * one * one, true };   // flacher Blick spiegelt mehr
        }
        if (!L[0].ok && !L[1].ok) continue;
        int seenX = -9;                                                              // Strahl des linken Nachbarblocks, siehe unten
        float tHit = -1.0f, tPrev = 0.0f, tEnd = 0.99f;
        for (int xb = 0; xb + 1 < J.w; xb += 2) {
            // Ein Strahl fuer 2 x 2 Bildpunkte sucht den Treffer, jeder Punkt liest danach mit seiner eigenen Neigung.
            // Raue Boeden spiegeln verschwommen: dort reicht ein Strahl fuer 4 x 2.
            int first = ((xb ^ yb) >> 1) & 1;
            if (!valid(L[0], xb + first)) {
                if      (valid(L[1], xb + first))     first |= 2;
                else if (valid(L[0], xb + 1 - first)) first = 1 - first;
                else if (valid(L[1], xb + 1 - first)) first = (1 - first) | 2;
                else continue;
            }
            const Line& f = L[first >> 1];
            if ((float)((f.G[xb + (first & 1)] >> 10) & 31) * f.fres < 1.2f) continue;   // Spiegelbild waere unsichtbar schwach
            const int smoothF = (int)(f.G[xb + (first & 1)] >> 10) & 31;
            float vx, vy;
            if (!(smoothF < 22 && (xb & 2) && seenX == xb - 2)) {
                const int x0 = xb + (first & 1);
                vanish(f, x0, vx, vy);
                const float iz = (float)f.z[x0], fx = (float)x0, fy = (float)(yb + (first >> 1)), dx = vx - fx, dyS = vy - fy;
                const int jit = (((xb ^ yb) & 2) && s_wetness <= 0.0f) ? 1 : 0;              // bei Regen spiegelt fast alles: dort lieber glatte Kanten
                int32_t PX[STEPS], PY[STEPS];                                            // alle Schritte auf einmal (Vektorbefehle)
                float RAY[STEPS];
                for (int s = 0; s < STEPS; s++) {
                    const float t = TJ[jit][s];
                    PX[s] = (int32_t)(fx + dx * t); PY[s] = (int32_t)(fy + dyS * t); RAY[s] = iz * (1.0f - t);
                }
                tHit = -1.0f; tPrev = 0.0f;
                bool left = false;                                                       // Strahl hat das Bild verlassen
                for (int s = 0; s < STEPS; s++) {
                    const int px = PX[s], py = PY[s];
                    if ((unsigned)px >= (unsigned)J.w || (unsigned)py >= (unsigned)J.h) { left = true; break; }
                    const float ray = RAY[s], z = (float)Z[(size_t)py * J.w + px];
                    if (z > ray * 1.004f + 2.0f && z < ray * 1.45f + 6.0f) { tHit = TJ[jit][s]; break; }
                    tPrev = TJ[jit][s];
                }
                if (tHit > 0.0f)
                    for (int r = 0; r < 3; r++) {                                        // Trefferpunkt einkreisen
                        const float t = (tPrev + tHit) * 0.5f;
                        const int px = (int)(fx + dx * t), py = (int)(fy + dyS * t);
                        if ((float)Z[(size_t)py * J.w + px] > iz * (1.0f - t) * 1.004f + 2.0f) tHit = t; else tPrev = t;
                    }
                tEnd = tHit > 0.0f ? tHit : ((left && dyS < 0.0f) ? clampRangeF(-fy / dyS, 0.0f, 0.99f) : 0.99f);
                seenX = xb;
            }
            const bool sky = tHit < 0.0f && s_skyUsePano && s_skyPano;

            for (int i = 0; i < 4; i++) {
                const Line& l = L[i >> 1];
                const int x = xb + (i & 1);
                if (!valid(l, x)) continue;
                const uint32_t g = l.G[x];
                if (tHit < 0.0f && (g & 0x8000u)) continue;                          // Wasser kennt den Himmel schon
                const int smooth = (int)(g >> 10) & 31;
                vanish(l, x, vx, vy);
                uint16_t c;
                if (sky) {
                    const int ph = (int)s_skyPano->h, pw = (int)s_skyPano->w;
                    int sy = (int)((vy - (float)s_skyPanoTopY) * (float)ph / (float)s_skyPanoH);
                    sy = sy < 0 ? 0 : (sy >= ph ? ph - 1 : sy);
                    c = s_skyPano->rgb[(size_t)sy * pw + wrapI((int)((s_skyUStart16 + (int64_t)(vx * (float)s_skyUDu16)) >> 16), pw)];
                } else {                                                             // Treffer, drinnen sonst die Decke am Bildrand
                    const float y = (float)(yb + (i >> 1));
                    int px = (int)((float)x + (vx - (float)x) * tEnd), py = (int)(y + (vy - y) * tEnd);
                    px = px < 0 ? 0 : (px >= J.w ? J.w - 1 : px); py = py < 0 ? 0 : (py >= J.h ? J.h - 1 : py);
                    if (smooth < 22 || tHit < 0.0f) { px >>= 2; py >>= 2; c = s_fxQuarter[(size_t)(py < qh ? py : qh - 1) * qw + (px < qw ? px : qw - 1)]; }
                    else                            { px >>= 1; py >>= 1; c = s_fxHalf[(size_t)(py < hh ? py : hh - 1) * hw + (px < hw ? px : hw - 1)]; }
                }
                const int a = (int)((float)smooth * l.fres * 1.03f + ((i == 1 || i == 2) ? 0.75f : 0.25f));
                l.c[x] = blend565(l.c[x], c, (uint32_t)(a > 30 ? 30 : a));
                if (sun && tHit < 0.0f) {                                            // rauer Belag streut die Sonne breiter
                    const float w = J.fov * (0.10f + 0.012f * (float)(32 - smooth)), ex = (vx - sunX) / w, ey = (vy - sunY) / (w * 2.2f), d = 1.0f - ex * ex - ey * ey;
                    if (d > 0.0f) l.c[x] = blend565(l.c[x], s_sunGlintCol, (uint32_t)(d * d * (float)smooth * 0.62f * s_sunGlint));
                }
            }
        }
    }
}
