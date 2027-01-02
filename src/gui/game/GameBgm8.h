#pragma once
// ==============================================================================
// GameBgm8 - Hintergrundmusik des Tab5 mit 8 Bit im PSRAM
// ==============================================================================
// Ein Stueck braucht so 0,7 statt 1,4 MB und wird blockweise von der Karte gelesen. Die Datei bleibt bei 16 Bit; der
// Rundungsfehler wandert in den jeweils naechsten Wert (Rauschformung), das Rauschen liegt 35 dB unter der Musik.
// Nur fuer Mono mit 16 Bit. Alles andere laedt ViewLuaGame.cpp wie bisher.

#include "GameMediaDecode.h"
#include "GameStorage.h"

struct GameBgm8 {
    int8_t*  pcm     = nullptr;
    size_t   samples = 0;
    uint32_t rate    = 22050;
};

namespace GameBgm8Detail {

struct Reader {
    GameBgm8 out;
    size_t   cap   = 0;      // Werte laut Dateikopf
    int      error = 0;      // Rundungsfehler des letzten Wertes
};

//! Kopf lesen und Speicher anlegen. Antwort: Stelle des ersten Tonwertes, 0 = passt nicht
static size_t begin(Reader& r, const uint8_t* data, size_t len) {
    if (len < 44 || memcmp(data, "RIFF", 4) != 0 || memcmp(data + 8, "WAVE", 4) != 0) return 0;
    bool fits = false;
    for (size_t pos = 12; pos + 8 <= len;) {
        const uint32_t size = GameMediaDetail::rd32(data + pos + 4);
        const uint8_t* body = data + pos + 8;
        if (memcmp(data + pos, "data", 4) == 0) {
            r.cap = size / 2;
            if (!fits || r.cap == 0 || r.cap > 2u * 1024u * 1024u) return 0;
            r.out.pcm = (int8_t*)heap_caps_malloc(r.cap, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
            return r.out.pcm ? pos + 8 : 0;
        }
        if (size > len || pos + 8 + size > len) return 0;
        if (memcmp(data + pos, "fmt ", 4) == 0 && size >= 16) {
            r.out.rate = GameMediaDetail::rd32(body + 4);
            fits = GameMediaDetail::rd16(body) == 1 && GameMediaDetail::rd16(body + 2) == 1 &&
                   GameMediaDetail::rd16(body + 14) == 16 && r.out.rate >= 4000 && r.out.rate <= 48000;
        }
        pos += 8 + size + (size & 1u);
    }
    return 0;
}

static bool onBlock(void* ctx, const uint8_t* data, size_t len) {
    Reader& r = *(Reader*)ctx;
    size_t pos = 0;
    if (!r.out.pcm && !(pos = begin(r, data, len))) return false;
    for (; pos + 1 < len && r.out.samples < r.cap; pos += 2) {
        const int want = (int16_t)GameMediaDetail::rd16(data + pos) - r.error;
        int q = (want + 128) >> 8;
        q = q < -128 ? -128 : (q > 127 ? 127 : q);
        r.error = q * 256 - want;
        if (r.error > 256 || r.error < -256) r.error = 0;      // uebersteuert: Fehler nicht weitertragen
        r.out.pcm[r.out.samples++] = (int8_t)q;
    }
    return true;
}

} // namespace GameBgm8Detail

static inline void GameBgm8_Free(GameBgm8& b) {
    if (b.pcm) free(b.pcm);
    b = GameBgm8();
}

static inline bool GameBgm8_Load(const GameEntry& game, const char* relPath, GameBgm8& out) {
    GameBgm8_Free(out);
    GameBgm8Detail::Reader r;
    if (GameStorage_StreamFile(game, relPath, GameBgm8Detail::onBlock, &r) && r.out.samples > 1) {
        out = r.out;
        return true;
    }
    GameBgm8_Free(r.out);
    return false;
}
