#pragma once
// ==============================================================================
// GameMediaDecode - Gemeinsamer PNG- & WAV-Dekoder fuer Launcher & Lua-Engine
// ==============================================================================

#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#ifdef ESP_PLATFORM
#include <esp_heap_caps.h>
#include <lgfx/utility/lgfx_pngle.h>
// So viel interner Speicher bleibt fuer WLAN, DMA und Aufgaben frei. Ohne diese Grenze nahmen zwei Kart-Bilder
// 43 KB davon, sobald das PSRAM beim Laden einer grossen Strecke kurz voll war.
static constexpr size_t GAME_MEDIA_INTERNAL_KEEP = 96u * 1024u;
static inline void* gameMediaAllocPsram(size_t sz) {
    void* p = heap_caps_malloc(sz, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (p) return p;
    return heap_caps_get_free_size(MALLOC_CAP_INTERNAL | MALLOC_CAP_DMA) >= sz + GAME_MEDIA_INTERNAL_KEEP ? malloc(sz) : nullptr;
}
#else
#include "lgfx_pngle.h"
static inline void* gameMediaAllocPsram(size_t sz) {
    return malloc(sz);
}
#endif

struct DecodedPng {
    uint16_t  w      = 0;
    uint16_t  h      = 0;
    uint16_t* rgb    = nullptr; // RGB565 (LV_COLOR_16_SWAP = 0)
    uint8_t*  alpha  = nullptr;
    uint16_t  cropY0 = 0;
    uint16_t  cropY1 = 0;       // exclusive
    uint16_t* rowX0  = nullptr; // per-row first x with alpha > 16 (w if empty), owns 2*h buffer
    uint16_t* rowX1  = nullptr; // per-row last+1 x with alpha > 16 (0 if empty)
};

struct DecodedWav {
    int16_t* pcm     = nullptr; // Mono 16-Bit PCM
    size_t   samples = 0;
    uint32_t rate    = 22050;
};

namespace GameMediaDetail {

struct PngMemCtx {
    const uint8_t* data;
    size_t         len;
    size_t         pos;
    DecodedPng*    out;
};

static uint32_t pngReadCb(void* ud, uint8_t* buf, uint32_t len) {
    PngMemCtx* c = (PngMemCtx*)ud;
    if (!c || c->pos >= c->len) return 0;
    size_t avail = c->len - c->pos;
    if (len > avail) len = (uint32_t)avail;
    if (buf && len > 0) memcpy(buf, c->data + c->pos, len);
    c->pos += len;
    return len;
}

static void pngDrawCb(void* ud, uint32_t x, uint32_t y, uint_fast8_t div_x, size_t len, const uint8_t* argb) {
    PngMemCtx* c = (PngMemCtx*)ud;
    if (!c || !c->out || !c->out->rgb || !c->out->alpha) return;
    if (y >= c->out->h) return;
    const uint16_t w = c->out->w;
    for (size_t i = 0; i < len; i++) {
        const uint32_t px = x + (uint32_t)i * (uint32_t)div_x;
        if (px >= w) break;
        const size_t idx = (size_t)y * w + px;
        const uint8_t* p = argb + i * 4;
        const uint8_t a = p[0], r = p[1], g = p[2], b = p[3];
        c->out->rgb[idx]   = (uint16_t)(((uint16_t)(r >> 3) << 11) | ((uint16_t)(g >> 2) << 5) | (b >> 3));
        c->out->alpha[idx] = a;
    }
}

static inline uint16_t rd16(const uint8_t* p) {
    return (uint16_t)p[0] | ((uint16_t)p[1] << 8);
}

static inline uint32_t rd32(const uint8_t* p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

} // namespace GameMediaDetail

static inline void GameMedia_FreePng(DecodedPng& p) {
    if (p.rgb)   free(p.rgb);
    if (p.alpha) free(p.alpha);
    if (p.rowX0) free(p.rowX0);
    p.rgb = nullptr;
    p.alpha = nullptr;
    p.rowX0 = nullptr;
    p.rowX1 = nullptr;
    p.w = p.h = 0;
    p.cropY0 = p.cropY1 = 0;
}

//! Belegte Spalten je Zeile und belegte Zeilen neu bestimmen. Die Zeichner ueberspringen damit leere Raender, nach
//! jeder Aenderung am Alpha-Kanal muss das also laufen.
static inline void GameMedia_ScanRows(DecodedPng& p) {
    const uint32_t w = p.w, h = p.h;
    if (!p.rowX0) p.rowX0 = (uint16_t*)gameMediaAllocPsram((size_t)h * 2 * sizeof(uint16_t));
    p.rowX1 = p.rowX0 ? p.rowX0 + h : nullptr;
    p.cropY0 = 0;
    p.cropY1 = (uint16_t)h;
    if (!p.rowX0) return;
    uint16_t cy0 = (uint16_t)h, cy1 = 0;
    for (uint32_t y = 0; y < h; y++) {
        const uint8_t* aRow = p.alpha + (size_t)y * w;
        uint32_t minX = w, maxX = 0;
        for (uint32_t x = 0; x < w; x++) {
            if (aRow[x] > 16) {
                if (x < minX) minX = x;
                maxX = x + 1;
            }
        }
        p.rowX0[y] = (uint16_t)minX;
        p.rowX1[y] = (uint16_t)maxX;
        if (minX < maxX) {
            if ((uint16_t)y < cy0) cy0 = (uint16_t)y;
            cy1 = (uint16_t)(y + 1);
        }
    }
    p.cropY0 = cy0;
    p.cropY1 = cy1;
}

//! Ausschnitt (x, y, w, h) von src als eigenes Bild
static inline bool GameMedia_Cut(const DecodedPng& src, int x, int y, int w, int h, DecodedPng& out) {
    if (!src.rgb || !src.alpha || x < 0 || y < 0 || w <= 0 || h <= 0 || x + w > src.w || y + h > src.h) return false;
    GameMedia_FreePng(out);
    out.rgb   = (uint16_t*)gameMediaAllocPsram((size_t)w * h * sizeof(uint16_t));
    out.alpha = (uint8_t*)gameMediaAllocPsram((size_t)w * h);
    if (!out.rgb || !out.alpha) { GameMedia_FreePng(out); return false; }
    out.w = (uint16_t)w;
    out.h = (uint16_t)h;
    for (int row = 0; row < h; row++) {
        const size_t from = (size_t)(y + row) * src.w + x;
        memcpy(out.rgb + (size_t)row * w, src.rgb + from, (size_t)w * sizeof(uint16_t));
        memcpy(out.alpha + (size_t)row * w, src.alpha + from, (size_t)w);
    }
    GameMedia_ScanRows(out);
    return true;
}

//! Ausschnitt von src ab (sx, sy) in der Groesse von dst darueberlegen; covered: nur wo dst schon etwas zeigt
static inline bool GameMedia_Stamp(DecodedPng& dst, const DecodedPng& src, int sx, int sy, bool covered) {
    if (!dst.rgb || !dst.alpha || !src.rgb || !src.alpha || sx < 0 || sy < 0 || sx + dst.w > src.w || sy + dst.h > src.h) return false;
    for (int y = 0; y < dst.h; y++) {
        const uint16_t* sRgb = src.rgb + (size_t)(sy + y) * src.w + sx;
        const uint8_t*  sAlp = src.alpha + (size_t)(sy + y) * src.w + sx;
        uint16_t* dRgb = dst.rgb + (size_t)y * dst.w;
        uint8_t*  dAlp = dst.alpha + (size_t)y * dst.w;
        for (int x = 0; x < dst.w; x++) {
            const uint32_t a = sAlp[x], under = dAlp[x];
            if (a <= 16 || (covered && under <= 16)) continue;
            if (a >= 245 || under <= 16) {
                dRgb[x] = sRgb[x];
            } else {
                const uint32_t c = sRgb[x], d = dRgb[x], b = 255 - a;
                const uint32_t red   = ((c >> 11) * a + (d >> 11) * b) / 255;
                const uint32_t green = (((c >> 5) & 63) * a + ((d >> 5) & 63) * b) / 255;
                const uint32_t blue  = ((c & 31) * a + (d & 31) * b) / 255;
                dRgb[x] = (uint16_t)((red << 11) | (green << 5) | blue);
            }
            dAlp[x] = (uint8_t)(a + under * (255 - a) / 255);
        }
    }
    GameMedia_ScanRows(dst);
    return true;
}

static inline bool GameMedia_DecodeRaw565(const uint8_t* data, size_t len, DecodedPng& out,
                                          uint16_t maxW = 512, uint16_t maxH = 512) {
    GameMedia_FreePng(out);
    if (!data || len < 12 || memcmp(data, "R565", 4) != 0) return false;
    const uint16_t w      = GameMediaDetail::rd16(data + 4);
    const uint16_t h      = GameMediaDetail::rd16(data + 6);
    const uint16_t cropY0 = GameMediaDetail::rd16(data + 8);
    const uint16_t cropY1 = GameMediaDetail::rd16(data + 10);
    if (w == 0 || h == 0 || w > maxW || h > maxH) return false;
    const size_t pxCount = (size_t)w * (size_t)h;
    const size_t spansBytes = (size_t)h * 2u * sizeof(uint16_t);
    const size_t expected = 12u + spansBytes + pxCount * sizeof(uint16_t) + pxCount;
    if (len != expected) return false;

    out.rgb   = (uint16_t*)gameMediaAllocPsram(pxCount * sizeof(uint16_t));
    out.alpha = (uint8_t*)gameMediaAllocPsram(pxCount);
    uint16_t* spans = (uint16_t*)gameMediaAllocPsram(spansBytes);
    if (!out.rgb || !out.alpha || !spans) {
        if (spans) free(spans);
        GameMedia_FreePng(out);
        return false;
    }
    const uint8_t* ptr = data + 12u;
    memcpy(spans, ptr, spansBytes);
    ptr += spansBytes;
    memcpy(out.rgb, ptr, pxCount * sizeof(uint16_t));
    ptr += pxCount * sizeof(uint16_t);
    memcpy(out.alpha, ptr, pxCount);

    out.w      = w;
    out.h      = h;
    out.cropY0 = (cropY0 <= h) ? cropY0 : 0;
    out.cropY1 = (cropY1 <= h) ? cropY1 : h;
    out.rowX0  = spans;
    out.rowX1  = spans + h;
    return true;
}

static inline bool GameMedia_DecodePng(const uint8_t* data, size_t len, DecodedPng& out,
                                       uint16_t maxW = 320, uint16_t maxH = 320) {
    GameMedia_FreePng(out);
    if (!data || len < 24) return false;

    pngle_t* png = lgfx_pngle_new();
    if (!png) return false;

    GameMediaDetail::PngMemCtx ctx = { data, len, 0, &out };
    if (lgfx_pngle_prepare(png, GameMediaDetail::pngReadCb, &ctx) < 0) {
        lgfx_pngle_destroy(png);
        return false;
    }

    const uint32_t w = lgfx_pngle_get_width(png);
    const uint32_t h = lgfx_pngle_get_height(png);
    if (w == 0 || h == 0 || w > maxW || h > maxH) {
        lgfx_pngle_destroy(png);
        return false;
    }

    const size_t pxCount = (size_t)w * h;
    out.w = (uint16_t)w;
    out.h = (uint16_t)h;
    out.rgb   = (uint16_t*)gameMediaAllocPsram(pxCount * sizeof(uint16_t));
    out.alpha = (uint8_t*) gameMediaAllocPsram(pxCount);
    if (!out.rgb || !out.alpha) {
        GameMedia_FreePng(out);
        lgfx_pngle_destroy(png);
        return false;
    }
    memset(out.rgb, 0, pxCount * sizeof(uint16_t));
    memset(out.alpha, 0, pxCount);

    const int rc = lgfx_pngle_decomp(png, GameMediaDetail::pngDrawCb);
    lgfx_pngle_destroy(png);
    if (rc < 0) {
        GameMedia_FreePng(out);
        return false;
    }

    GameMedia_ScanRows(out);
    return true;
}

static inline void GameMedia_FreeWav(DecodedWav& w) {
    if (w.pcm) free(w.pcm);
    w.pcm = nullptr;
    w.samples = 0;
}

//! own: derselbe Puffer wie data, wenn er dem Aufrufer gehoert und weiterverwendet werden darf (GameMedia_TakeWav)
static inline bool GameMedia_DecodeWav(const uint8_t* data, size_t len, DecodedWav& out, uint8_t* own = nullptr) {
    GameMedia_FreeWav(out);
    if (!data || len < 44) return false;
    if (memcmp(data, "RIFF", 4) != 0 || memcmp(data + 8, "WAVE", 4) != 0) return false;

    uint16_t fmt = 0, ch = 0, bps = 0;
    uint32_t rate = 0;
    const uint8_t* pcmPtr = nullptr;
    size_t pcmBytes = 0;

    size_t pos = 12;
    while (pos + 8 <= len) {
        const uint32_t csz = GameMediaDetail::rd32(data + pos + 4);
        const uint8_t* body = data + pos + 8;
        if (pos + 8 + csz > len) break;
        if (memcmp(data + pos, "fmt ", 4) == 0 && csz >= 16) {
            fmt  = GameMediaDetail::rd16(body + 0);
            ch   = GameMediaDetail::rd16(body + 2);
            rate = GameMediaDetail::rd32(body + 4);
            bps  = GameMediaDetail::rd16(body + 14);
        } else if (memcmp(data + pos, "data", 4) == 0) {
            pcmPtr = body;
            pcmBytes = csz;
        }
        pos += 8 + csz + (csz & 1u);
    }

    if (fmt != 1 || !pcmPtr || pcmBytes == 0 || rate < 4000 || rate > 48000) return false;
    if ((ch != 1 && ch != 2) || (bps != 8 && bps != 16)) return false;

    const size_t bytesPerFrame = (size_t)ch * (bps / 8);
    const size_t frames = pcmBytes / bytesPerFrame;
    if (frames == 0 || frames > 2u * 1024u * 1024u) return false;

    if (own && bps == 16 && ch == 1) {
        memmove(own, pcmPtr, frames * 2);
        out.pcm = (int16_t*)own;
        out.samples = frames;
        out.rate = rate;
        return true;
    }

    int16_t* mono = (int16_t*)gameMediaAllocPsram(frames * sizeof(int16_t));
    if (!mono) return false;

    if (bps == 16 && ch == 1) {
        memcpy(mono, pcmPtr, frames * 2);
    } else if (bps == 16 && ch == 2) {
        for (size_t i = 0; i < frames; i++) {
            const int16_t l = (int16_t)GameMediaDetail::rd16(pcmPtr + i * 4);
            const int16_t r = (int16_t)GameMediaDetail::rd16(pcmPtr + i * 4 + 2);
            mono[i] = (int16_t)(((int32_t)l + (int32_t)r) / 2);
        }
    } else if (bps == 8 && ch == 1) {
        for (size_t i = 0; i < frames; i++) mono[i] = (int16_t)(((int)pcmPtr[i] - 128) << 8);
    } else {
        for (size_t i = 0; i < frames; i++) {
            const int l = ((int)pcmPtr[i * 2] - 128) << 8;
            const int r = ((int)pcmPtr[i * 2 + 1] - 128) << 8;
            mono[i] = (int16_t)((l + r) / 2);
        }
    }

    out.pcm = mono;
    out.samples = frames;
    out.rate = rate;
    return true;
}

//! Uebernimmt raw (aus malloc) und gibt es selbst frei. Mono mit 16 Bit bleibt im selben Puffer, statt kurz doppelt
//! im Speicher zu liegen: Die Musik (1,4 MB) passte auf dem Tab5 sonst neben einer grossen Strecke nicht mehr.
static inline bool GameMedia_TakeWav(uint8_t* raw, size_t len, DecodedWav& out) {
    const bool ok = GameMedia_DecodeWav(raw, len, out, raw);
    if (!ok || (uint8_t*)out.pcm != raw) free(raw);
    return ok;
}
