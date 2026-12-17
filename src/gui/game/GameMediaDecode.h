#pragma once
// ==============================================================================
// GameMediaDecode - Gemeinsamer PNG- & WAV-Dekoder fuer Launcher & Lua-Engine
// ==============================================================================

#include <esp_heap_caps.h>
#include <lgfx/utility/lgfx_pngle.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

struct DecodedPng {
    uint16_t w     = 0;
    uint16_t h     = 0;
    uint16_t* rgb  = nullptr; // RGB565 (LV_COLOR_16_SWAP = 0)
    uint8_t*  alpha = nullptr;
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
    p.rgb = nullptr;
    p.alpha = nullptr;
    p.w = p.h = 0;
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
    out.rgb   = (uint16_t*)heap_caps_malloc(pxCount * sizeof(uint16_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    out.alpha = (uint8_t*) heap_caps_malloc(pxCount, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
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
    return true;
}

static inline void GameMedia_FreeWav(DecodedWav& w) {
    if (w.pcm) free(w.pcm);
    w.pcm = nullptr;
    w.samples = 0;
}

static inline bool GameMedia_DecodeWav(const uint8_t* data, size_t len, DecodedWav& out) {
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

    int16_t* mono = (int16_t*)heap_caps_malloc(frames * sizeof(int16_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (!mono) mono = (int16_t*)malloc(frames * sizeof(int16_t));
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
