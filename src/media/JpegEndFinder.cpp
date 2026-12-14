// ==============================================================================
// JpegEndFinder - Implementierung (siehe JpegEndFinder.h)
// ==============================================================================
#include "JpegEndFinder.h"

#include <string.h>

namespace {

// Abschnitte des Bildes.
enum : uint8_t {
    STATE_SOI = 0,    // die ersten zwei Bytes stehen noch aus
    STATE_MARKER,     // an pos wird ein Marker erwartet
    STATE_SCAN,       // pos liegt in den Bilddaten hinter einem SOS-Kopf
    STATE_DONE,       // Ende gefunden, pos = Laenge des Bildes
    STATE_INVALID,
};

const uint8_t MARKER_SOI = 0xD8;
const uint8_t MARKER_EOI = 0xD9;
const uint8_t MARKER_SOS = 0xDA;
const uint8_t MARKER_TEM = 0x01;

// Neustartmarken RST0..RST7: ohne Laengenfeld, mitten in den Bilddaten.
inline bool isRestart(uint8_t marker) { return marker >= 0xD0 && marker <= 0xD7; }

size_t invalid(JpegEndFinder* f) {
    f->state = STATE_INVALID;
    return JPEG_END_INVALID;
}

size_t done(JpegEndFinder* f, size_t length) {
    f->pos   = length;
    f->state = STATE_DONE;
    return length;
}

} // namespace

void JpegEndFinder_Reset(JpegEndFinder* finder) {
    finder->pos   = 0;
    finder->state = STATE_SOI;
}

size_t JpegEndFinder_Scan(JpegEndFinder* f, const uint8_t* data, size_t filled) {
    // Jeder Durchlauf endet mit einem Ergebnis oder rueckt pos bzw. den
    // Abschnitt weiter - die Schleife kann also nicht stehen bleiben.
    for (;;) {
        switch (f->state) {
        case STATE_SOI:
            if (filled < 2) return 0;
            if (data[0] != 0xFF || data[1] != MARKER_SOI) return invalid(f);
            f->pos   = 2;
            f->state = STATE_MARKER;
            break;

        case STATE_MARKER: {
            // pos darf hinter filled liegen: dann ist das zuletzt uebersprungene
            // Segment noch nicht vollstaendig eingetroffen.
            if (f->pos + 2 > filled) return 0;
            if (data[f->pos] != 0xFF) return invalid(f);

            const uint8_t marker = data[f->pos + 1];
            if (marker == 0xFF) { f->pos += 1; break; }          // Fuellbyte vor dem Marker
            if (marker == MARKER_EOI) return done(f, f->pos + 2);
            if (marker == 0x00 || marker == MARKER_SOI) return invalid(f);
            if (isRestart(marker) || marker == MARKER_TEM) { f->pos += 2; break; }

            // Segment mit Laengenfeld (zaehlt sich selbst mit, also >= 2).
            if (f->pos + 4 > filled) return 0;
            const size_t length = ((size_t)data[f->pos + 2] << 8) | data[f->pos + 3];
            if (length < 2) return invalid(f);
            f->pos  += 2 + length;
            f->state = (marker == MARKER_SOS) ? STATE_SCAN : STATE_MARKER;
            break;
        }

        case STATE_SCAN: {
            if (f->pos >= filled) return 0;
            const uint8_t* hit = (const uint8_t*)memchr(data + f->pos, 0xFF, filled - f->pos);
            if (!hit) { f->pos = filled; return 0; }

            const size_t at = (size_t)(hit - data);
            if (at + 1 >= filled) { f->pos = at; return 0; }     // Folgebyte fehlt noch

            const uint8_t next = data[at + 1];
            if (next == 0x00 || isRestart(next)) { f->pos = at + 2; break; }
            if (next == 0xFF)                    { f->pos = at + 1; break; }
            if (next == MARKER_EOI) return done(f, at + 2);

            // Ein anderer Marker beendet die Bilddaten dieses Scans.
            f->pos   = at;
            f->state = STATE_MARKER;
            break;
        }

        case STATE_DONE:
            return f->pos;

        default:
            return JPEG_END_INVALID;
        }
    }
}
