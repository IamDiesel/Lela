// ==============================================================================
// PC-Test fuer media/VideoTestPattern
// ==============================================================================
// Bauen und starten (im Projektordner, Linux/WSL), Befehl in einer Zeile:
//   g++ -std=gnu++17 -O1 -g -fsanitize=address,undefined -I src/media
//       src/media/VideoTestPattern.cpp tools/tests/video_test_pattern/test_video_test_pattern.cpp
//       -o /tmp/testpatterntest
//   /tmp/testpatterntest [bild.ppm]
//
// Prueft fuer viele Bildgroessen: nur Grautoene (Rot == Blau, also unabhaengig
// von der Farbreihenfolge des Anzeigewegs), nichts ausserhalb des Puffers
// beschrieben, jedes Pixel beschrieben, Ecken in Flaechenfarbe, Strich in der
// Bildmitte, Piktogramm bleibt im mittleren Bereich; winzige Bilder bleiben
// ohne Piktogramm. FillRows: malt genau die genannten Zeilen wie Fill, laesst
// die anderen unberuehrt, begrenzt auf das Bild. swapBytes: jedes Pixel
// byteweise vertauscht, sonst gleich.
// Mit Dateiname: schreibt das Testbild 1024x576 als PPM zum Ansehen.
// ==============================================================================
#include "VideoTestPattern.h"

#include <cstdio>
#include <set>
#include <vector>

static int g_errors = 0;

#define CHECK(cond, ...) \
    do { if (!(cond)) { g_errors++; printf("FEHLER: " __VA_ARGS__); printf("\n"); } } while (0)

static const uint16_t GUARD  = 0xA5C3;   // kein Grauton: Rot != Blau
static const uint16_t UNSET  = 0xF81F;   // Magenta, kommt im Testbild nicht vor
static const size_t   MARGIN = 64;

static bool isGray(uint16_t p) {
    const unsigned r = p >> 11, g = (p >> 5) & 0x3F, b = p & 0x1F;
    return r == b && (g >> 1) == r;
}

static void checkSize(uint16_t w, uint16_t h) {
    std::vector<uint16_t> buf(MARGIN + (size_t)w * h + MARGIN, GUARD);
    uint16_t* px = buf.data() + MARGIN;
    for (size_t i = 0; i < (size_t)w * h; i++) px[i] = UNSET;

    VideoTestPattern_Fill(px, w, h, false);

    for (size_t i = 0; i < MARGIN; i++) {
        CHECK(buf[i] == GUARD, "%ux%u: vor dem Puffer beschrieben (%zu)", w, h, i);
        CHECK(buf[MARGIN + (size_t)w * h + i] == GUARD, "%ux%u: hinter dem Puffer beschrieben (%zu)", w, h, i);
    }

    std::set<uint16_t> levels;
    size_t notGray = 0, unset = 0;
    for (size_t i = 0; i < (size_t)w * h; i++) {
        if (px[i] == UNSET) unset++;
        else if (!isGray(px[i])) notGray++;
        levels.insert(px[i]);
    }
    CHECK(unset == 0, "%ux%u: %zu Pixel nicht beschrieben", w, h, unset);
    CHECK(notGray == 0, "%ux%u: %zu Pixel sind kein Grauton", w, h, notGray);
    CHECK(levels.size() <= 5, "%ux%u: %zu verschiedene Farben", w, h, levels.size());

    if (w == 0 || h == 0) return;
    const uint16_t corner = px[0];
    CHECK(px[w - 1] == corner && px[(size_t)(h - 1) * w] == corner && px[(size_t)h * w - 1] == corner,
          "%ux%u: Ecken verschieden", w, h);

    if (w >= 80 && h >= 80) {
        // Der Schraegstrich laeuft durch die Bildmitte und ist das Hellste im Bild.
        const uint16_t center = px[(size_t)(h / 2) * w + w / 2];
        CHECK(center == *levels.rbegin(), "%ux%u: Bildmitte %04x ist nicht die hellste Farbe", w, h, center);
        CHECK(center != corner, "%ux%u: Bildmitte gleich Flaeche", w, h);
        CHECK(levels.size() == 5, "%ux%u: %zu statt 5 Farben", w, h, levels.size());

        // Das Piktogramm bleibt klar in der Mitte: das aeussere Fuenftel jeder
        // Seite enthaelt nur Flaeche und Rahmen.
        std::set<uint16_t> outer;
        for (uint16_t y = 0; y < h; y++)
            for (uint16_t x = 0; x < w; x++)
                if (x < w / 5 || x >= w - w / 5 || y < h / 5 || y >= h - h / 5) outer.insert(px[(size_t)y * w + x]);
        CHECK(outer.size() <= 2, "%ux%u: Piktogramm reicht in den Randbereich (%zu Farben)", w, h, outer.size());
    }
}

// FillRows muss genau die genannten Zeilen so malen wie Fill und alle anderen
// in Ruhe lassen.
static void checkRows(uint16_t w, uint16_t h, bool swapBytes, uint16_t first, uint16_t count) {
    std::vector<uint16_t> full((size_t)w * h), part((size_t)w * h, UNSET);
    VideoTestPattern_Fill(full.data(), w, h, swapBytes);
    VideoTestPattern_FillRows(part.data(), w, h, swapBytes, first, count);

    size_t wrong = 0;
    for (uint32_t y = 0; y < h; y++) {
        const bool inside = (y >= first && y < (uint32_t)first + count);
        for (uint32_t x = 0; x < w; x++) {
            const size_t i = (size_t)y * w + x;
            if (part[i] != (inside ? full[i] : UNSET)) wrong++;
        }
    }
    CHECK(wrong == 0, "%ux%u Zeilen %u+%u%s: %zu Pixel falsch", w, h, first, count, swapBytes ? " vertauscht" : "", wrong);
}

// Mit swapBytes muss jedes Pixel genau das byteweise vertauschte des normalen Bilds sein.
static void checkSwapped(uint16_t w, uint16_t h) {
    std::vector<uint16_t> normal((size_t)w * h, UNSET), swappedImg((size_t)w * h, UNSET);
    VideoTestPattern_Fill(normal.data(), w, h, false);
    VideoTestPattern_Fill(swappedImg.data(), w, h, true);
    size_t wrong = 0;
    for (size_t i = 0; i < normal.size(); i++) {
        if (swappedImg[i] != (uint16_t)((normal[i] << 8) | (normal[i] >> 8))) wrong++;
    }
    CHECK(wrong == 0, "%ux%u: %zu Pixel nicht byteweise vertauscht", w, h, wrong);
}

int main(int argc, char** argv) {
    const uint16_t sizes[][2] = {
        { 1280, 720 }, { 1024, 576 }, { 800, 450 }, { 640, 480 }, { 320, 240 }, { 480, 640 }, { 720, 1280 },
        { 100, 100 }, { 80, 80 }, { 64, 64 }, { 33, 17 }, { 16, 16 }, { 7, 3 }, { 2, 2 }, { 1, 1 }, { 1, 500 }, { 500, 1 },
        { 0, 10 }, { 10, 0 }, { 0, 0 },
    };
    for (const auto& s : sizes) checkSize(s[0], s[1]);
    for (uint16_t n = 1; n <= 130; n++) { checkSize(n, n); checkSize(n, (uint16_t)(n * 2 + 1)); checkSize((uint16_t)(n * 3), n); }

    VideoTestPattern_Fill(nullptr, 10, 10, false);   // darf nichts tun
    VideoTestPattern_FillRows(nullptr, 10, 10, true, 0, 10);

    // --- Teilweise fuellen ------------------------------------------------------
    const uint16_t rowSizes[][2] = { { 1280, 720 }, { 640, 480 }, { 320, 240 }, { 100, 100 }, { 33, 17 }, { 1, 1 } };
    for (const auto& s : rowSizes) {
        const uint16_t w = s[0], h = s[1];
        checkSwapped(w, h);
        for (const bool sw : { false, true }) {
            checkRows(w, h, sw, 0, h);                    // alles
            checkRows(w, h, sw, 0, 0);                    // nichts
            checkRows(w, h, sw, 12, 24);                  // Streifen der Vollbild-Einblendung
            checkRows(w, h, sw, (uint16_t)(h / 2), 1);    // eine Zeile durch das Piktogramm
            checkRows(w, h, sw, (uint16_t)(h / 3), (uint16_t)(h / 3));
            checkRows(w, h, sw, (uint16_t)(h - 1), 1);    // letzte Zeile
            checkRows(w, h, sw, (uint16_t)(h - 1), 500);  // ueber das Bildende hinaus: begrenzt
            checkRows(w, h, sw, h, 5);                    // beginnt hinter dem Bild: nichts
            checkRows(w, h, sw, 60000, 60000);            // Summe ueber 16 Bit
        }
    }

    if (argc > 1) {
        const uint16_t w = 1024, h = 576;
        std::vector<uint16_t> px((size_t)w * h);
        VideoTestPattern_Fill(px.data(), w, h, false);
        FILE* f = fopen(argv[1], "wb");
        if (f) {
            fprintf(f, "P6\n%u %u\n255\n", w, h);
            for (uint16_t p : px) {
                const unsigned r = p >> 11, g = (p >> 5) & 0x3F, b = p & 0x1F;
                const unsigned char rgb[3] = { (unsigned char)((r << 3) | (r >> 2)), (unsigned char)((g << 2) | (g >> 4)),
                                               (unsigned char)((b << 3) | (b >> 2)) };
                fwrite(rgb, 1, 3, f);
            }
            fclose(f);
        }
    }

    printf("%d Fehler\n", g_errors);
    return g_errors ? 1 : 0;
}
