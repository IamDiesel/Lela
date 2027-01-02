#pragma once
// ==============================================================================
// GameUiKit - Moderne Menue- und HUD-Bausteine fuer die Lua-Spiele
//
//   * Schriften mit Umlauten und weichen Kanten (Alpha-Atlas *.lkf, siehe
//     tools/build_ui_fonts.py), in jeder Groesse, wahlweise mit Kontur
//   * Flaechen mit runden Ecken
//   * weich skalierte Sprites (nur Host, das Tab5 zeichnet sie wie gewohnt)
//
// Gemeinsam genutzt von LelaKartHost (Android/Linux) und ViewLuaGame (Tab5).
// Gezeichnet wird ueber einen "Sink" mit rect(...) und mask(...); so laufen die
// Befehle am Tab5 durch die Overlay-Liste und am Host direkt in den Bildpuffer.
//
// Speicher: Alles hier wird erst beim ersten Aufruf geholt und mit release()
// beim Verlassen des Spiels vollstaendig freigegeben.
// ==============================================================================

#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <map>
#include <string>
#include <vector>

#ifdef ESP_PLATFORM
#include <esp_heap_caps.h>
#endif

#include "GameMediaDecode.h"
#include "GamePixelFont.h"

namespace GameUiKit {

// Alpha-Maske eines fertig skalierten Zeichens oder einer runden Ecke
struct Mask {
    uint8_t* a = nullptr;
    int16_t  w = 0, h = 0;
    int16_t  xoff = 0, yoff = 0;   // Versatz zur Schreibposition (Zeichen)
};

// Speicher fuer das Zeichenverzeichnis: am Tab5 das grosse PSRAM. Ein gewoehnlicher std::map legt seine
// kleinen Knoten ins interne SRAM und nahm dem WLAN-Treiber dort im Rennen rund 20 KB weg.
template <typename T>
struct MapAllocator {
    using value_type = T;
    MapAllocator() = default;
    template <typename U> MapAllocator(const MapAllocator<U>&) {}
    T* allocate(size_t n) {
#ifdef ESP_PLATFORM
        void* p = heap_caps_malloc(n * sizeof(T), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
#else
        void* p = malloc(n * sizeof(T));
#endif
        if (!p) abort();   // wie std::allocator ohne Ausnahmen
        return static_cast<T*>(p);
    }
    void deallocate(T* p, size_t) { free(p); }
    template <typename U> bool operator==(const MapAllocator<U>&) const { return true; }
    template <typename U> bool operator!=(const MapAllocator<U>&) const { return false; }
};

struct Font {
    std::string name;
    uint8_t*    data  = nullptr;   // ganze Datei
    uint16_t    px    = 0;         // Groesse, in der gebacken wurde
    uint16_t    count = 0;
};

static constexpr int      FONT_MAX     = 4;
static constexpr int      GLYPH_BYTES  = 16;
static constexpr uint32_t OUTLINE_FLAG = 0x8000u;     // Codepunkt der Konturfassung
#ifdef ESP_PLATFORM
static constexpr size_t   CACHE_LIMIT  = 600u * 1024u;
#else
// Bei 2048 Bildpunkten Breite braucht ein einziges Bild mit Touch-Knoepfen schon mehr als 600 KB. Zu klein bemessen wird
// der Speicher in jedem Bild geleert und alle Schrift neu gerechnet.
static constexpr size_t   CACHE_LIMIT  = 12u * 1024u * 1024u;
#endif

static Font                    s_fonts[FONT_MAX];
static std::map<uint64_t, Mask, std::less<uint64_t>, MapAllocator<std::pair<const uint64_t, Mask>>> s_masks;
static size_t                  s_maskBytes = 0;

static inline void clearMasks() {
    for (auto& kv : s_masks) free(kv.second.a);
    s_masks.clear();
    s_maskBytes = 0;
}

static inline bool cacheFull() { return s_maskBytes > CACHE_LIMIT; }

// ---------- Skalieren (Catmull-Rom, beim Verkleinern mit breiterem Filter) ----------

static inline float cubic(float t) {
    t = fabsf(t);
    if (t < 1.0f) return (1.5f * t - 2.5f) * t * t + 1.0f;
    if (t < 2.0f) return ((-0.5f * t + 2.5f) * t - 4.0f) * t + 2.0f;
    return 0.0f;
}

struct Tap { int first; std::vector<float> w; };

static inline std::vector<Tap> buildTaps(int src, int dst) {
    std::vector<Tap> taps((size_t)dst);
    const float ratio = (float)src / (float)dst;
    const float f     = ratio > 1.0f ? ratio : 1.0f;
    for (int i = 0; i < dst; i++) {
        const float c = ((float)i + 0.5f) * ratio - 0.5f;
        const int a = (int)floorf(c - 2.0f * f) + 1, b = (int)floorf(c + 2.0f * f);
        Tap& t = taps[(size_t)i];
        t.first = a;
        float sum = 0.0f;
        for (int k = a; k <= b; k++) { const float v = cubic(((float)k - c) / f); t.w.push_back(v); sum += v; }
        for (float& v : t.w) v /= sum;
    }
    return taps;
}

//! Skaliert `ch` verschachtelte Kanaele; ausserhalb der Quelle gilt 0.
static inline void resize(const float* src, int sw, int sh, float* dst, int dw, int dh, int ch) {
    const std::vector<Tap> tx = buildTaps(sw, dw), ty = buildTaps(sh, dh);
    std::vector<float> tmp((size_t)dw * sh * ch, 0.0f);
    for (int y = 0; y < sh; y++) {
        for (int x = 0; x < dw; x++) {
            const Tap& t = tx[(size_t)x];
            float* o = &tmp[((size_t)y * dw + x) * ch];
            for (size_t k = 0; k < t.w.size(); k++) {
                const int sx = t.first + (int)k;
                if (sx < 0 || sx >= sw) continue;
                const float* p = src + ((size_t)y * sw + sx) * ch;
                for (int c = 0; c < ch; c++) o[c] += p[c] * t.w[k];
            }
        }
    }
    memset(dst, 0, (size_t)dw * dh * ch * sizeof(float));
    for (int y = 0; y < dh; y++) {
        const Tap& t = ty[(size_t)y];
        float* o = dst + (size_t)y * dw * ch;
        for (size_t k = 0; k < t.w.size(); k++) {
            const int sy = t.first + (int)k;
            if (sy < 0 || sy >= sh) continue;
            const float* p = &tmp[(size_t)sy * dw * ch];
            const float  w = t.w[k];
            for (int i = 0; i < dw * ch; i++) o[i] += p[i] * w;
        }
    }
}

static inline uint8_t clamp8(float v) { return v <= 0.0f ? 0 : (v >= 255.0f ? 255 : (uint8_t)(v + 0.5f)); }

// ---------- Schrift ----------
// Dateiaufbau (little endian): "LKF1", u16 px, u16 anzahl, dann je Zeichen 16 Byte
//   u16 codepunkt, i16 xoff, i16 yoff (ab Oberkante der Versalien), u16 w, u16 h, u16 vorschub*16, u32 datenversatz
// danach die Alpha-Daten. Nach Codepunkt sortiert, Konturfassungen tragen OUTLINE_FLAG.

//! Uebernimmt die geladene Datei; liefert die Nummer ab 1 oder 0.
static inline int addFont(const char* name, const uint8_t* file, size_t len) {
    if (!file || len < 8 || memcmp(file, "LKF1", 4) != 0) return 0;
    const uint16_t count = GameMediaDetail::rd16(file + 6);
    if (len < 8u + (size_t)count * GLYPH_BYTES) return 0;
    for (int i = 0; i < count; i++) {                 // Versaetze einmal pruefen, danach ungeprueft lesen
        const uint8_t* g = file + 8 + i * GLYPH_BYTES;
        const size_t end = (size_t)GameMediaDetail::rd32(g + 12)
                         + (size_t)GameMediaDetail::rd16(g + 6) * GameMediaDetail::rd16(g + 8);
        if (end > len) return 0;
    }
    for (int i = 0; i < FONT_MAX; i++) {
        if (s_fonts[i].data) continue;
        s_fonts[i].data = (uint8_t*)gameMediaAllocPsram(len);
        if (!s_fonts[i].data) return 0;
        memcpy(s_fonts[i].data, file, len);
        s_fonts[i].name  = name;
        s_fonts[i].px    = GameMediaDetail::rd16(file + 4);
        s_fonts[i].count = count;
        return i + 1;
    }
    return 0;
}

static inline int findFont(const char* name) {
    for (int i = 0; i < FONT_MAX; i++) if (s_fonts[i].data && s_fonts[i].name == name) return i + 1;
    return 0;
}

static inline Font* fontById(int id) {
    return (id >= 1 && id <= FONT_MAX && s_fonts[id - 1].data) ? &s_fonts[id - 1] : nullptr;
}

static inline const uint8_t* findGlyph(const Font& f, uint32_t cp) {
    int lo = 0, hi = (int)f.count - 1;
    while (lo <= hi) {
        const int mid = (lo + hi) >> 1;
        const uint8_t* g = f.data + 8 + mid * GLYPH_BYTES;
        const uint32_t c = GameMediaDetail::rd16(g);
        if (c == cp) return g;
        if (c < cp) lo = mid + 1; else hi = mid - 1;
    }
    return nullptr;
}

static inline uint32_t nextCp(const char*& p) {
    const uint8_t c = (uint8_t)*p++;
    int n = (c >= 0xF0) ? 3 : (c >= 0xE0) ? 2 : (c >= 0xC0) ? 1 : 0;
    uint32_t cp = n == 3 ? (c & 7u) : n == 2 ? (c & 15u) : n == 1 ? (c & 31u) : c;
    while (n-- > 0 && ((uint8_t)*p & 0xC0) == 0x80) cp = (cp << 6) | ((uint8_t)*p++ & 63u);
    return cp;
}

//! Zeichen in Zielgroesse, beim ersten Mal gerechnet und danach aus dem Zwischenspeicher.
static inline const Mask* scaledGlyph(int fontId, const Font& f, uint32_t cp, int px) {
    const uint64_t key = ((uint64_t)fontId << 40) | ((uint64_t)(uint32_t)px << 20) | cp;
    auto it = s_masks.find(key);
    if (it != s_masks.end()) return &it->second;
    const uint8_t* g = findGlyph(f, cp);
    if (!g) return nullptr;
    const int gw = GameMediaDetail::rd16(g + 6), gh = GameMediaDetail::rd16(g + 8);
    const float k = (float)px / (float)f.px;
    Mask m;
    if (gw > 0 && gh > 0) {
        m.w = (int16_t)ceilf((float)gw * k);
        m.h = (int16_t)ceilf((float)gh * k);
        if (m.w < 1) m.w = 1;
        if (m.h < 1) m.h = 1;
        m.xoff = (int16_t)lrintf((float)(int16_t)GameMediaDetail::rd16(g + 2) * k);
        m.yoff = (int16_t)lrintf((float)(int16_t)GameMediaDetail::rd16(g + 4) * k);
        m.a = (uint8_t*)gameMediaAllocPsram((size_t)m.w * m.h);
        if (!m.a) return nullptr;
        const uint8_t* sa = f.data + GameMediaDetail::rd32(g + 12);
        std::vector<float> src((size_t)gw * gh), dst((size_t)m.w * m.h);
        for (size_t i = 0; i < src.size(); i++) src[i] = (float)sa[i];
        resize(src.data(), gw, gh, dst.data(), m.w, m.h, 1);
        // Vergroesserte Zeichen nachschaerfen, sonst wirken die Kanten matschig
        const float sharp = k > 1.0f ? k : 1.0f;
        for (size_t i = 0; i < dst.size(); i++) m.a[i] = clamp8((dst[i] - 127.5f) * sharp + 127.5f);
        s_maskBytes += (size_t)m.w * m.h;
    }
    return &(s_masks[key] = m);
}

//! Kleine Schrift braucht etwas Luft zwischen den Buchstaben, sonst laufen sie beim Runden zusammen.
static inline float letterGap(int px) { return px <= 14 ? 0.5f : 0.0f; }

//! Breite in Pixeln bei Schriftgroesse px.
static inline float textWidth(const Font& f, const char* s, int px) {
    const float k = (float)px / (float)f.px / 16.0f, gap = letterGap(px);
    float w = 0.0f;
    while (*s) {
        const uint8_t* g = findGlyph(f, nextCp(s));
        if (!g) g = findGlyph(f, '?');
        if (g) w += (float)GameMediaDetail::rd16(g + 10) * k + gap;
    }
    return w;
}

//! Text mit Oberkante der Grossbuchstaben auf y. outline < 0: ohne Kontur.
template <class Sink>
static inline void drawText(Sink& out, int fontId, float x, float y, const char* s, int px, uint16_t col, int outline) {
    Font* f = fontById(fontId);
    if (!f || !s || px < 4) return;
    if (px > 400) px = 400;
    const float k = (float)px / (float)f->px / 16.0f, gap = letterGap(px);
    for (int pass = (outline >= 0) ? 0 : 1; pass < 2; pass++) {   // erst alle Konturen, dann alle Fuellungen
        const uint16_t c = pass ? col : (uint16_t)outline;
        float cx = x;
        for (const char* p = s; *p;) {
            uint32_t cp = nextCp(p);
            const uint8_t* g = findGlyph(*f, cp);
            if (!g) { cp = '?'; g = findGlyph(*f, cp); }
            if (!g) continue;
            const Mask* m = scaledGlyph(fontId, *f, pass ? cp : (cp | OUTLINE_FLAG), px);
            if (m && m->a) out.mask((int)lrintf(cx) + m->xoff, (int)lrintf(y) + m->yoff, m->w, m->h, m->a, c, 255);
            cx += (float)GameMediaDetail::rd16(g + 10) * k + gap;
        }
    }
}

// ---------- Runde Flaechen ----------

//! Viertelkreis mit Radius r; q: 0 oben links, 1 oben rechts, 2 unten links, 3 unten rechts.
static inline const Mask* corner(int r, int q) {
    const uint64_t key = (1ull << 60) | ((uint64_t)(uint32_t)r << 4) | (uint64_t)q;
    auto it = s_masks.find(key);
    if (it != s_masks.end()) return &it->second;
    Mask m;
    m.w = m.h = (int16_t)r;
    m.a = (uint8_t*)gameMediaAllocPsram((size_t)r * r);
    if (!m.a) return nullptr;
    for (int y = 0; y < r; y++) {
        for (int x = 0; x < r; x++) {
            const float dx = (float)r - ((float)x + 0.5f), dy = (float)r - ((float)y + 0.5f);
            const int tx = (q & 1) ? r - 1 - x : x, ty = (q & 2) ? r - 1 - y : y;
            m.a[ty * r + tx] = clamp8(((float)r + 0.5f - sqrtf(dx * dx + dy * dy)) * 255.0f);
        }
    }
    s_maskBytes += (size_t)r * r;
    return &(s_masks[key] = m);
}

template <class Sink>
static inline void drawRound(Sink& out, int x, int y, int w, int h, int r, uint16_t col, uint8_t alpha) {
    if (w <= 0 || h <= 0 || alpha == 0) return;
#ifdef ESP_PLATFORM
    if (alpha < 248) alpha = (uint8_t)(((alpha + 16) >> 5) << 5);   // blendRect rechnet in Achteln, die Ecken ebenso
#endif
    const int half = (w < h ? w : h) / 2;
    if (r > half) r = half;
    if (r < 2) { out.rect(x, y, w, h, col, alpha); return; }
    for (int q = 0; q < 4; q++) {
        const Mask* m = corner(r, q);
        if (m) out.mask((q & 1) ? x + w - r : x, (q & 2) ? y + h - r : y, r, r, m->a, col, alpha);
    }
    out.rect(x + r, y, w - 2 * r, r, col, alpha);
    out.rect(x, y + r, w, h - 2 * r, col, alpha);
    out.rect(x + r, y + h - r, w - 2 * r, r, col, alpha);
}

//! Maske in einen RGB565-Puffer mischen; clipY0/clipY1 begrenzen die Zeilen (Band am Tab5).
static inline void blendMask(uint16_t* fb, int fbW, int clipY0, int clipY1, int x, int y, int w, int h,
                             const uint8_t* a, uint16_t col, uint8_t alpha) {
    const int x0 = x < 0 ? -x : 0, x1 = (x + w > fbW) ? fbW - x : w;
    for (int dy = (y < clipY0) ? clipY0 - y : 0; dy < h && y + dy < clipY1; dy++) {
        uint16_t*      d = fb + (size_t)(y + dy - clipY0) * fbW + x;
        const uint8_t* s = a + (size_t)dy * w;
        for (int i = x0; i < x1; i++) {
            if (i + 8 <= x1) {                                       // meist ist ein Stueck ganz leer oder ganz voll
                uint64_t eight;
                memcpy(&eight, s + i, 8);
                if (eight == 0) { i += 7; continue; }
                if (eight == ~0ull && alpha == 255) { for (int k = 0; k < 8; k++) d[i + k] = col; i += 7; continue; }
            }
            const int v = (alpha == 255) ? s[i] : (s[i] * alpha) / 255;
            if (v >= 250)    d[i] = col;
            else if (v > 6)  d[i] = GameGfx::blend565(d[i], col, (uint8_t)v);
        }
    }
}

// ---------- Weich skalierte Sprites (Host) ----------
#ifndef ESP_PLATFORM
struct ScaledSprite {
    std::vector<uint16_t> rgb;
    std::vector<uint8_t>  a;
    uint32_t              lastUse = 0;
    uint32_t              id = 0;              // eindeutig, auch wenn der Speicher spaeter neu vergeben wird
};
static std::map<uint64_t, ScaledSprite> s_scaled;
static uint32_t                         s_useTick = 0;

//! Pruefsumme des Bildinhalts: umgefaerbte oder neu geladene Bilder werden so von selbst neu gerechnet.
static inline uint64_t contentHash(const DecodedPng& p) {
    uint64_t h = 1469598103934665603ull ^ ((uint64_t)p.w << 16 | p.h);
    const size_t n = (size_t)p.w * p.h;
    const size_t step = n > 40000 ? 20 : 4;            // grosse Figuren des Startbilds: Stichprobe, sonst kostet das jedes Bild spuerbar
    for (size_t i = 0; i + 4 <= n; i += step) {
        uint64_t v; memcpy(&v, p.rgb + i, 8);
        h = (h ^ v) * 1099511628211ull;
        h ^= h >> 29;
    }
    return h;
}

static inline const ScaledSprite& scaledSprite(const DecodedPng& p, int dw, int dh, bool flip) {
    const uint64_t key = (contentHash(p) ^ ((uint64_t)dw << 40) ^ ((uint64_t)dh << 20)) * 2u + (flip ? 1u : 0u);
    ScaledSprite& s = s_scaled[key];
    s.lastUse = s_useTick;
    if (!s.rgb.empty()) return s;
    static uint32_t lastId = 0;
    s.id = ++lastId;
    std::vector<float> src((size_t)p.w * p.h * 4), dst((size_t)dw * dh * 4);
    for (int y = 0; y < p.h; y++) {
        for (int x = 0; x < p.w; x++) {
            const size_t i = (size_t)y * p.w + (flip ? p.w - 1 - x : x);
            const uint16_t c = p.rgb[i];
            const float al = (float)p.alpha[i] / 255.0f;
            float* o = &src[((size_t)y * p.w + x) * 4];
            o[0] = (float)((c >> 11) * 255 / 31) * al;
            o[1] = (float)(((c >> 5) & 63) * 255 / 63) * al;
            o[2] = (float)((c & 31) * 255 / 31) * al;
            o[3] = al;
        }
    }
    resize(src.data(), p.w, p.h, dst.data(), dw, dh, 4);
    const float up = (float)dw / (float)p.w;
    const float sharp = up > 1.0f ? (up < 2.4f ? up : 2.4f) : 1.0f;
    s.rgb.resize((size_t)dw * dh);
    s.a.resize((size_t)dw * dh);
    // 4x4-Streuung gegen Farbstufen, die bei 16 Bit sonst in weichen Verlaeufen auffallen
    static const int8_t dither[16] = { -8, 0, -6, 2, 4, -4, 6, -2, -5, 3, -7, 1, 7, -1, 5, -3 };
    for (int y = 0; y < dh; y++) {
        for (int x = 0; x < dw; x++) {
            const size_t i = (size_t)y * dw + x;
            const float* q = &dst[i * 4];
            const float al = q[3];
            if (al <= 0.02f) continue;
            const float d = (float)dither[(y & 3) * 4 + (x & 3)] * 0.45f;
            s.rgb[i] = GameGfx::c565(clamp8(q[0] / al + d), clamp8(q[1] / al + d * 0.5f), clamp8(q[2] / al + d));
            s.a[i]   = clamp8((al - 0.5f) * sharp * 255.0f + 127.5f);
        }
    }
    return s;
}

//! Einmal je Bild: lange nicht gezeigte Fassungen wegwerfen.
static inline void tickScaled() {
    s_useTick++;
    for (auto it = s_scaled.begin(); it != s_scaled.end();) {
        if (s_useTick - it->second.lastUse > 90u) it = s_scaled.erase(it); else ++it;
    }
}
#endif

//! Alles freigeben (Spiel verlassen).
static inline void release() {
    clearMasks();
    for (int i = 0; i < FONT_MAX; i++) {
        if (s_fonts[i].data) free(s_fonts[i].data);
        s_fonts[i] = Font();
    }
#ifndef ESP_PLATFORM
    s_scaled.clear();
#endif
}

} // namespace GameUiKit
