// ==============================================================================
// PC-Test fuer media/JpegEndFinder
// ==============================================================================
// Bauen und starten (im Projektordner, Linux/WSL), Befehl in einer Zeile:
//   g++ -std=gnu++17 -O1 -g -fsanitize=address,undefined -I src/media
//       src/media/JpegEndFinder.cpp tools/tests/jpeg_end_finder/test_jpeg_end_finder.cpp
//       -o /tmp/jpegendtest
//   /tmp/jpegendtest
//
// Prueft: Das Ende wird genau dann gemeldet, wenn die Endmarke da ist - egal
// in welchen Haeppchen das Bild eintrifft. Fuellbytes der Kamera und ein
// "FF D9" in einem Kopfsegment fuehren nicht in die Irre. Echte Bilder
// (jpeg_fixtures.h, von make_fixtures.py aus Pillow erzeugt: Baseline,
// Neustartmarken, progressiv) und selbst gebaute. Verletzte Strukturen werden
// abgelehnt. Zufaellig beschaedigte Daten: nie ein Zugriff hinter das Ende
// (ASan), und das Ergebnis haengt nicht von der Stueckelung ab.
// ==============================================================================
#include "JpegEndFinder.h"
#include "jpeg_fixtures.h"

#include <cstdio>
#include <cstdlib>
#include <vector>

static int g_errors = 0;

#define CHECK(cond, ...) \
    do { if (!(cond)) { g_errors++; printf("FEHLER: " __VA_ARGS__); printf("\n"); } } while (0)

typedef std::vector<uint8_t> Bytes;

static void put(Bytes& b, std::initializer_list<int> values) {
    for (int v : values) b.push_back((uint8_t)v);
}

// Segment mit Laengenfeld: FF <marker> <laenge> <inhalt>.
static void segment(Bytes& b, int marker, const Bytes& payload) {
    const size_t length = payload.size() + 2;
    put(b, { 0xFF, marker, (int)(length >> 8), (int)(length & 0xFF) });
    b.insert(b.end(), payload.begin(), payload.end());
}

// Bilddaten: zufaellige Bytes, jedes FF gestopft; dazwischen Neustartmarken.
static void scanData(Bytes& b, size_t count, bool restarts) {
    for (size_t i = 0; i < count; i++) {
        const uint8_t v = (uint8_t)(rand() % 6 == 0 ? 0xFF : rand());
        b.push_back(v);
        if (v == 0xFF) b.push_back(0x00);
        if (restarts && i % 97 == 96) put(b, { 0xFF, 0xD0 + (int)((i / 97) % 8) });
    }
}

// Ein Bild mit Stolperfallen: "FF D9" und "FF D8" im APP1-Segment, Fuellbytes
// vor einem Marker, Neustartmarken, optional ein zweiter Scan.
static Bytes buildJpeg(bool secondScan) {
    Bytes b;
    put(b, { 0xFF, 0xD8 });
    segment(b, 0xE1, Bytes{ 'E', 'x', 'i', 'f', 0, 0, 0xFF, 0xD8, 0xFF, 0xDB, 0x12, 0xFF, 0xD9, 0xFF, 0xD9, 0x00 });
    segment(b, 0xDB, Bytes(65, 0x10));
    put(b, { 0xFF, 0xFF });                       // Fuellbytes vor dem naechsten Marker
    segment(b, 0xC0, Bytes{ 8, 0, 16, 0, 16, 3, 1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1 });
    segment(b, 0xC4, Bytes(30, 0x01));
    segment(b, 0xDD, Bytes{ 0, 4 });
    segment(b, 0xDA, Bytes{ 3, 1, 0, 2, 0x11, 3, 0x11, 0, 63, 0 });
    scanData(b, 700, true);
    if (secondScan) {
        segment(b, 0xC4, Bytes(20, 0x02));
        segment(b, 0xDA, Bytes{ 1, 1, 0, 0, 63, 0 });
        scanData(b, 300, false);
    }
    put(b, { 0xFF, 0xD9 });
    return b;
}

// Laesst data in Haeppchen der Groesse chunk "eintreffen" und liefert das
// erste Ergebnis ungleich 0 (oder 0, wenn nie eines kam). atFilled: bei
// welchem Fuellstand es kam.
static size_t feed(const Bytes& data, size_t chunk, size_t* atFilled) {
    JpegEndFinder finder;
    JpegEndFinder_Reset(&finder);
    size_t filled = 0;
    while (filled < data.size()) {
        filled += chunk;
        if (filled > data.size()) filled = data.size();
        const size_t r = JpegEndFinder_Scan(&finder, data.data(), filled);
        if (r != 0) {
            if (atFilled) *atFilled = filled;
            // Nach einem Ergebnis bleibt es dabei.
            const size_t again = JpegEndFinder_Scan(&finder, data.data(), data.size());
            CHECK(again == r, "Ergebnis aendert sich beim erneuten Aufruf (%zu -> %zu)", r, again);
            return r;
        }
    }
    if (atFilled) *atFilled = data.size();
    return 0;
}

static const size_t kChunks[] = { 1, 2, 3, 5, 64, 500, 1436, 4096, 1u << 20 };

// Ein gueltiges Bild mit Fuellmaterial dahinter: das Ende muss stimmen und
// darf nicht gemeldet werden, bevor die Endmarke vollstaendig da ist.
static void expectEnd(const char* name, const Bytes& jpeg) {
    Bytes block = jpeg;
    block.insert(block.end(), 300, 0x00);          // Fuellbytes der Kamera
    put(block, { 0xFF, 0xD9, 0x0D, 0x0A, '-', '-', 0xFF, 0xD8 });
    block.insert(block.end(), 100, 0x00);

    for (size_t chunk : kChunks) {
        size_t at = 0;
        const size_t r = feed(block, chunk, &at);
        CHECK(r == jpeg.size(), "%s, Haeppchen %zu: Ende %zu statt %zu", name, chunk, r, jpeg.size());
        CHECK(at >= jpeg.size(), "%s, Haeppchen %zu: Ende gemeldet bei %zu von %zu Bytes", name, chunk, at, jpeg.size());
        CHECK(at < jpeg.size() + chunk, "%s, Haeppchen %zu: Ende erst bei %zu gemeldet", name, chunk, at);
    }

    // Abgeschnitten: nie ein Ende.
    for (size_t cut = 0; cut < jpeg.size(); cut += (jpeg.size() > 400 ? 37 : 1)) {
        const Bytes part(jpeg.begin(), jpeg.begin() + cut);
        CHECK(feed(part, 7, nullptr) == 0, "%s: Ende gemeldet bei abgeschnittenem Bild (%zu Bytes)", name, cut);
    }
}

static void expectInvalid(const char* name, const Bytes& data) {
    for (size_t chunk : kChunks) {
        const size_t r = feed(data, chunk, nullptr);
        CHECK(r == JPEG_END_INVALID, "%s, Haeppchen %zu: nicht abgelehnt (Ergebnis %zu)", name, chunk, r);
    }
}

int main() {
    srand(20261213);

    // --- Echte Bilder ---------------------------------------------------------
    expectEnd("Baseline",    Bytes(kBaseline,    kBaseline    + sizeof(kBaseline)));
    expectEnd("Neustart",    Bytes(kRestart,     kRestart     + sizeof(kRestart)));
    expectEnd("Progressiv",  Bytes(kProgressive, kProgressive + sizeof(kProgressive)));

    // --- Selbst gebaute mit Stolperfallen -------------------------------------
    expectEnd("Gebaut",          buildJpeg(false));
    expectEnd("Gebaut, 2 Scans", buildJpeg(true));

    // Kleinstes Bild: nur Anfang und Ende.
    expectEnd("SOI+EOI", Bytes{ 0xFF, 0xD8, 0xFF, 0xD9 });

    // --- Verletzte Strukturen -------------------------------------------------
    expectInvalid("kein SOI",            Bytes{ 0x00, 0xD8, 0xFF, 0xD9 });
    expectInvalid("HTTP statt Bild",     Bytes{ 'H', 'T', 'T', 'P', '/', '1', '.', '0' });
    expectInvalid("kein FF am Marker",   Bytes{ 0xFF, 0xD8, 0x12, 0x34, 0xFF, 0xD9 });
    expectInvalid("Laenge 0",            Bytes{ 0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x00, 0xFF, 0xD9 });
    expectInvalid("Laenge 1",            Bytes{ 0xFF, 0xD8, 0xFF, 0xDB, 0x00, 0x01, 0xFF, 0xD9 });
    expectInvalid("FF 00 am Marker",     Bytes{ 0xFF, 0xD8, 0xFF, 0x00, 0xFF, 0xD9 });
    expectInvalid("zweites SOI",         Bytes{ 0xFF, 0xD8, 0xFF, 0xD8, 0xFF, 0xD9 });

    // --- Beschaedigte Daten ---------------------------------------------------
    // Ergebnis: 0, abgelehnt oder eine Laenge innerhalb der Daten - und
    // unabhaengig von der Stueckelung. Zugriffe hinter das Ende faengt ASan.
    {
        const Bytes base = buildJpeg(true);
        int ends = 0, rejected = 0, open = 0;
        for (int round = 0; round < 20000; round++) {
            Bytes data = base;
            const int hits = 1 + rand() % 6;
            for (int i = 0; i < hits; i++) {
                const size_t at = (size_t)rand() % data.size();
                data[at] = (uint8_t)(rand() % 3 == 0 ? 0xFF : rand());
            }
            if (rand() % 4 == 0) data.resize((size_t)rand() % data.size() + 1);

            // Kopie genau passender Groesse: ASan sieht jeden Zugriff dahinter.
            const Bytes exact(data.begin(), data.end());
            const size_t whole = feed(exact, exact.size(), nullptr);
            CHECK(whole == 0 || whole == JPEG_END_INVALID || whole <= exact.size(),
                  "Runde %d: Laenge %zu hinter dem Ende (%zu)", round, whole, exact.size());
            const size_t chunk  = (size_t)(1 + rand() % 50);
            const size_t pieces = feed(exact, chunk, nullptr);
            CHECK(pieces == whole, "Runde %d: Haeppchen %zu ergibt %zu, am Stueck %zu", round, chunk, pieces, whole);

            if (whole == 0) open++;
            else if (whole == JPEG_END_INVALID) rejected++;
            else ends++;
        }
        printf("Beschaedigt (20000): %d mit Ende, %d abgelehnt, %d offen\n", ends, rejected, open);
        CHECK(ends > 0 && rejected > 0 && open > 0, "Beschaedigungstest deckt nicht alle Ausgaenge ab");
    }

    printf("%d Fehler\n", g_errors);
    return g_errors ? 1 : 0;
}
