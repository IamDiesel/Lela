// ==============================================================================
// VideoTestPattern - Implementierung (siehe VideoTestPattern.h)
// ==============================================================================
#include "VideoTestPattern.h"

namespace {

// Helligkeitsstufen 0..31 (5 Bit, wie Rot und Blau in RGB565).
const uint8_t LEVEL_BACKGROUND = 4;
const uint8_t LEVEL_FRAME      = 8;
const uint8_t LEVEL_LENS       = 6;
const uint8_t LEVEL_BODY       = 13;
const uint8_t LEVEL_SLASH      = 25;

// Grauton in RGB565: Rot und Blau gleich, Gruen (6 Bit) passend dazu.
inline uint16_t gray(uint8_t level) {
    const uint16_t green = (uint16_t)((level << 1) | (level >> 4));
    return (uint16_t)((level << 11) | (green << 5) | level);
}

inline uint16_t swapped(uint16_t value) {
    return (uint16_t)((value << 8) | (value >> 8));
}

// Masse des Piktogramms in Hundertsteln der kuerzeren Bildkante.
struct Layout {
    int32_t cx, cy;         // Bildmitte
    int32_t unit16;         // 1/100 der kuerzeren Kante, in 1/16 Pixel
    int32_t px(int32_t hundredths) const { return hundredths * unit16 / 16; }
};

inline bool inRect(int32_t x, int32_t y, int32_t x1, int32_t y1, int32_t x2, int32_t y2) {
    return x >= x1 && x <= x2 && y >= y1 && y <= y2;
}

inline bool inCircle(int32_t x, int32_t y, int32_t cx, int32_t cy, int32_t radius) {
    const int32_t dx = x - cx, dy = y - cy;
    return dx * dx + dy * dy <= radius * radius;
}

// Liegt (x, y) hoechstens `half` Pixel neben der Strecke a-b?
bool nearSegment(int32_t x, int32_t y, int32_t ax, int32_t ay, int32_t bx, int32_t by, int32_t half) {
    const int64_t dx = bx - ax, dy = by - ay;
    const int64_t len2 = dx * dx + dy * dy;
    if (len2 == 0) return inCircle(x, y, ax, ay, half);

    // Lage entlang der Strecke: ausserhalb der Endpunkte zaehlt nicht.
    const int64_t along = (x - ax) * dx + (y - ay) * dy;
    if (along < 0 || along > len2) return false;

    const int64_t cross = (x - ax) * dy - (y - ay) * dx;   // Abstand * Laenge
    return cross * cross <= (int64_t)half * half * len2;
}

// Farbe eines Pixels im Bereich des Piktogramms; spaeter Gemaltes liegt oben.
uint16_t pictogramPixel(const Layout& l, int32_t x, int32_t y, uint16_t below) {
    uint16_t color = below;

    // Gehaeuse mit Sucherbuckel
    if (inRect(x, y, l.cx - l.px(16), l.cy - l.px(9), l.cx + l.px(16), l.cy + l.px(11)) ||
        inRect(x, y, l.cx - l.px(6), l.cy - l.px(13), l.cx + l.px(6), l.cy - l.px(9))) {
        color = gray(LEVEL_BODY);
    }
    // Objektiv: dunkler Ring, heller Kern
    if (inCircle(x, y, l.cx, l.cy + l.px(1), l.px(7))) color = gray(LEVEL_LENS);
    if (inCircle(x, y, l.cx, l.cy + l.px(1), l.px(3))) color = gray(LEVEL_BODY);

    // Schraegstrich "aus": erst ein Rand in Hintergrundfarbe, dann der Strich
    const int32_t ax = l.cx - l.px(21), ay = l.cy + l.px(18);
    const int32_t bx = l.cx + l.px(21), by = l.cy - l.px(18);
    if (nearSegment(x, y, ax, ay, bx, by, l.px(3))) color = gray(LEVEL_BACKGROUND);
    if (nearSegment(x, y, ax, ay, bx, by, l.px(3) / 2)) color = gray(LEVEL_SLASH);
    return color;
}

} // namespace

void VideoTestPattern_Fill(uint16_t* pixels, uint16_t width, uint16_t height, bool swapBytes) {
    VideoTestPattern_FillRows(pixels, width, height, swapBytes, 0, height);
}

void VideoTestPattern_FillRows(uint16_t* pixels, uint16_t width, uint16_t height, bool swapBytes,
                               uint16_t firstRow, uint16_t rowCount) {
    if (!pixels || width == 0 || height == 0) return;

    const int32_t w = width, h = height;
    const int32_t yBegin = firstRow;
    const int32_t yEnd   = (yBegin + rowCount < h) ? yBegin + rowCount : h;   // erste Zeile, die nicht mehr gemalt wird
    Layout l;
    l.cx     = w / 2;
    l.cy     = h / 2;
    l.unit16 = ((w < h) ? w : h) * 16 / 100;

    // Duenner Rahmen mit Abstand zum Rand; bei sehr kleinen Bildern entfaellt er.
    const int32_t inset = l.px(3);
    const int32_t line  = l.px(1) > 0 ? l.px(1) : 1;
    const bool withFrame = (w > 2 * (inset + line) + 2) && (h > 2 * (inset + line) + 2) && inset > 0;

    // Nur in diesem Rechteck kann das Piktogramm liegen; ausserhalb genuegt
    // die Flaechenfarbe - das haelt das Fuellen eines grossen Bilds schnell.
    const int32_t boxX1 = l.cx - l.px(24), boxX2 = l.cx + l.px(24);
    const int32_t boxY1 = l.cy - l.px(21), boxY2 = l.cy + l.px(21);

    // Unterhalb von rund 70 Pixeln Kantenlaenge wird der Strich duenner als ein
    // Pixel; dann bleibt es bei der Flaeche.
    const bool withPictogram = l.px(3) >= 2;

    const uint16_t background = gray(LEVEL_BACKGROUND);
    const uint16_t frame      = gray(LEVEL_FRAME);

    for (int32_t y = yBegin; y < yEnd; y++) {
        uint16_t* row = pixels + (uint32_t)y * (uint32_t)w;
        for (int32_t x = 0; x < w; x++) row[x] = background;

        if (withFrame && y >= inset && y < h - inset) {
            const bool horizontal = (y < inset + line) || (y >= h - inset - line);
            if (horizontal) {
                for (int32_t x = inset; x < w - inset; x++) row[x] = frame;
            } else {
                for (int32_t i = 0; i < line; i++) {
                    row[inset + i]         = frame;
                    row[w - inset - 1 - i] = frame;
                }
            }
        }

        if (!withPictogram || y < boxY1 || y > boxY2) continue;
        const int32_t x1 = boxX1 < 0 ? 0 : boxX1;
        const int32_t x2 = boxX2 >= w ? w - 1 : boxX2;
        for (int32_t x = x1; x <= x2; x++) row[x] = pictogramPixel(l, x, y, row[x]);
    }

    // Gemalt wird in der Reihenfolge des Prozessors; bei Bedarf am Ende je
    // Zeile vertauschen - so bleibt die Malerei selbst davon frei.
    if (swapBytes) {
        for (int32_t y = yBegin; y < yEnd; y++) {
            uint16_t* row = pixels + (uint32_t)y * (uint32_t)w;
            for (int32_t x = 0; x < w; x++) row[x] = swapped(row[x]);
        }
    }
}
