// ==============================================================================
// PC-Test fuer system/DiagRemoteCodec
// ==============================================================================
// Bauen und starten (im Projektordner, Linux/WSL), Befehl in einer Zeile:
//   g++ -std=gnu++17 -O1 -g -fsanitize=address,undefined -I src/system
//       src/system/DiagRemoteCodec.cpp tools/tests/diag_remote_codec/test_diag_remote_codec.cpp
//       -o /tmp/diagcodectest
//   /tmp/diagcodectest
//
// Prueft: Befehlszeilen (bekannt, unbekannt, kein Befehl, Grenzen, Befehle
// mit Zahlen), Rle565
// gegen einen eigenen Dekoder (Flaechen, Verlaeufe, Zufall, Grenzlaengen,
// Obergrenze, zu kleiner Puffer), Base64 und CRC32 gegen bekannte Werte.
// ==============================================================================
#include "DiagRemoteCodec.h"

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

static int g_errors = 0;

#define CHECK(cond, ...) \
    do { if (!(cond)) { g_errors++; printf("FEHLER: " __VA_ARGS__); printf("\n"); } } while (0)

static void expectParse(const char* line, DiagCommand command, const char* arg) {
    const DiagRequest r = DiagCodec_Parse(line);
    CHECK(r.command == command, "'%s': Befehl %d statt %d", line ? line : "(null)", (int)r.command, (int)command);
    CHECK(strcmp(r.arg, arg) == 0, "'%s': Argument '%s' statt '%s'", line ? line : "(null)", r.arg, arg);
}

// Befehl mit Zahlen: erwartet genau diese Zahlen und ein leeres Argument.
static void expectNumbers(const char* line, DiagCommand command, const std::vector<int>& numbers) {
    const DiagRequest r = DiagCodec_Parse(line);
    CHECK(r.command == command, "'%s': Befehl %d statt %d", line, (int)r.command, (int)command);
    CHECK(r.numberCount == numbers.size(), "'%s': %d statt %zu Zahlen", line, (int)r.numberCount, numbers.size());
    CHECK(r.arg[0] == '\0', "'%s': Argument '%s' statt leer", line, r.arg);
    for (size_t i = 0; i < DIAG_REQUEST_MAX_NUMBERS; i++) {
        const int want = (i < numbers.size()) ? numbers[i] : 0;   // ungenutzte Plaetze bleiben 0
        CHECK(r.numbers[i] == want, "'%s': Zahl %zu ist %d statt %d", line, i, (int)r.numbers[i], want);
    }
}

// Dekoder nach der Beschreibung in DiagRemoteCodec.h. false bei verletztem Format.
static bool rleDecode(const std::vector<uint8_t>& in, std::vector<uint16_t>* out) {
    size_t i = 0;
    while (i < in.size()) {
        const uint8_t c = in[i++];
        if (c < 128) {
            const size_t n = (size_t)c + 1;
            if (i + n * 2 > in.size()) return false;
            for (size_t k = 0; k < n; k++, i += 2) out->push_back((uint16_t)(in[i] | (in[i + 1] << 8)));
        } else {
            if (i + 2 > in.size()) return false;
            const uint16_t px = (uint16_t)(in[i] | (in[i + 1] << 8));
            i += 2;
            out->insert(out->end(), (size_t)c - 126, px);
        }
    }
    return true;
}

static void expectRoundTrip(const char* name, const std::vector<uint16_t>& px, size_t maxBytes = 0) {
    const size_t cap = DiagCodec_Rle565MaxBytes(px.size());
    // Puffer genau passend: Schreiben dahinter faengt ASan.
    std::vector<uint8_t> enc(cap);
    const size_t n = DiagCodec_Rle565Encode(px.data(), px.size(), enc.data(), enc.size());
    CHECK(px.empty() ? n == 0 : n > 0, "%s: nichts kodiert", name);
    CHECK(n <= cap, "%s: %zu Bytes ueber der Obergrenze %zu", name, n, cap);
    if (maxBytes) CHECK(n <= maxBytes, "%s: %zu Bytes, erwartet hoechstens %zu", name, n, maxBytes);
    enc.resize(n);

    std::vector<uint16_t> back;
    CHECK(rleDecode(enc, &back), "%s: Format verletzt", name);
    CHECK(back == px, "%s: Dekodiertes weicht ab (%zu statt %zu Pixel)", name, back.size(), px.size());

    // Ein Byte zu wenig Platz: 0 statt halber Arbeit.
    if (n > 0) {
        std::vector<uint8_t> small(n - 1);
        CHECK(DiagCodec_Rle565Encode(px.data(), px.size(), small.data(), small.size()) == 0,
              "%s: zu kleiner Puffer nicht gemeldet", name);
    }
}

int main() {
    srand(20261213);

    // --- Befehlszeilen ----------------------------------------------------------
    expectParse("lela ping", DiagCommand::Ping, "");
    expectParse("  LELA   Ping  \r", DiagCommand::Ping, "");
    expectParse("lela status", DiagCommand::Status, "");
    expectParse("lela shot", DiagCommand::Shot, "");
    expectParse("lela screen HA", DiagCommand::Screen, "ha");
    expectParse("lela screen settings extra", DiagCommand::Screen, "settings");
    expectParse("lela", DiagCommand::Help, "");
    expectParse("lela help", DiagCommand::Help, "");
    expectParse("lela reboot", DiagCommand::Unknown, "");
    expectParse("lela screen einvielzulangesargument", DiagCommand::Unknown, "");
    expectParse("lela einvielzulangerbefehlsname", DiagCommand::Unknown, "");
    expectParse("lelaping", DiagCommand::None, "");
    expectParse("ping", DiagCommand::None, "");
    expectParse("", DiagCommand::None, "");
    expectParse("   ", DiagCommand::None, "");
    expectParse(nullptr, DiagCommand::None, "");
    expectParse("einsehrlangeswortohneleerzeichendasnichtpasst", DiagCommand::None, "");
    {
        DiagRequest r = DiagCodec_Parse("lela screen 123456789012345");   // genau 15 Zeichen passen
        CHECK(r.command == DiagCommand::Screen && strlen(r.arg) == 15, "Argument mit 15 Zeichen abgelehnt");
        r = DiagCodec_Parse("lela screen 1234567890123456");              // 16 nicht mehr
        CHECK(r.command == DiagCommand::Unknown, "Argument mit 16 Zeichen angenommen");
    }

    // --- Befehle mit Zahlen -----------------------------------------------------
    expectNumbers("lela tap 640 360", DiagCommand::Tap, { 640, 360 });
    expectNumbers("  LELA  TAP  0   9999 \r", DiagCommand::Tap, { 0, 9999 });
    expectNumbers("lela swipe 640 100 640 500", DiagCommand::Swipe, { 640, 100, 640, 500 });
    expectNumbers("lela swipe 0007 0 1279 719", DiagCommand::Swipe, { 7, 0, 1279, 719 });
    // Zu wenige, zu viele, keine Zahl, Vorzeichen, zu viele Stellen: unbekannt
    // und OHNE halb gelesene Zahlen.
    expectNumbers("lela tap", DiagCommand::Unknown, {});
    expectNumbers("lela tap 640", DiagCommand::Unknown, {});
    expectNumbers("lela tap 640 360 1", DiagCommand::Unknown, {});
    expectNumbers("lela tap 640 abc", DiagCommand::Unknown, {});
    expectNumbers("lela tap 640 36o", DiagCommand::Unknown, {});
    expectNumbers("lela tap -5 10", DiagCommand::Unknown, {});
    expectNumbers("lela tap +5 10", DiagCommand::Unknown, {});
    expectNumbers("lela tap 1.5 10", DiagCommand::Unknown, {});
    expectNumbers("lela tap 10000 10", DiagCommand::Unknown, {});
    expectNumbers("lela tap 640 3600000000000000000000", DiagCommand::Unknown, {});
    expectNumbers("lela swipe 1 2 3", DiagCommand::Unknown, {});
    expectNumbers("lela swipe 1 2 3 4 5", DiagCommand::Unknown, {});
    expectNumbers("lela swipe 1 2 3 x", DiagCommand::Unknown, {});
    // Befehle ohne Zahlen liefern keine.
    expectNumbers("lela ping", DiagCommand::Ping, {});
    expectParse("lela pattern ON", DiagCommand::Pattern, "on");
    expectParse("lela pattern off", DiagCommand::Pattern, "off");
    expectParse("lela pattern", DiagCommand::Pattern, "");
    {
        const DiagRequest r = DiagCodec_Parse("lela screen 12 34");   // Zahlen nur bei tap und swipe
        CHECK(r.command == DiagCommand::Screen && r.numberCount == 0 && strcmp(r.arg, "12") == 0,
              "screen mit Zahlen falsch gelesen");
    }

    // --- Rle565 -----------------------------------------------------------------
    expectRoundTrip("leer", {});
    expectRoundTrip("ein Pixel", { 0x1234 }, 3);
    expectRoundTrip("zwei gleiche", { 7, 7 }, 3);
    expectRoundTrip("zwei verschiedene", { 7, 8 }, 5);
    expectRoundTrip("Flaeche 1280", std::vector<uint16_t>(1280, 0xFFFF), 30);
    for (size_t len : { 127u, 128u, 129u, 130u, 257u, 258u, 259u }) {
        expectRoundTrip("Lauf an der Grenze", std::vector<uint16_t>(len, 0x00F0));
        std::vector<uint16_t> ramp(len);
        for (size_t i = 0; i < len; i++) ramp[i] = (uint16_t)(i * 3);
        expectRoundTrip("Einzelne an der Grenze", ramp);
    }
    {
        // Wie eine Bildschirmzeile: Flaechen, dazwischen kurze Uebergaenge.
        std::vector<uint16_t> row;
        for (int block = 0; block < 20; block++) {
            row.insert(row.end(), 40 + rand() % 60, (uint16_t)rand());
            for (int i = rand() % 5; i > 0; i--) row.push_back((uint16_t)rand());
        }
        expectRoundTrip("Bildschirmzeile", row, row.size());
    }
    for (int round = 0; round < 3000; round++) {
        std::vector<uint16_t> px((size_t)rand() % 700);
        const int colors = 1 + rand() % 4;   // wenige Farben: viele Laeufe und Wechsel
        for (auto& p : px) p = (uint16_t)(rand() % 3 == 0 ? rand() : rand() % colors);
        expectRoundTrip("Zufall", px);
    }

    // --- Base64 (RFC 4648) ------------------------------------------------------
    {
        struct { const char* in; const char* out; } cases[] = {
            { "", "" }, { "f", "Zg==" }, { "fo", "Zm8=" }, { "foo", "Zm9v" },
            { "foob", "Zm9vYg==" }, { "fooba", "Zm9vYmE=" }, { "foobar", "Zm9vYmFy" },
        };
        for (const auto& c : cases) {
            const size_t len = strlen(c.in);
            std::vector<char> out(DiagCodec_Base64Length(len) + 1);
            const size_t n = DiagCodec_Base64Encode((const uint8_t*)c.in, len, out.data(), out.size());
            CHECK(n == strlen(c.out) && strcmp(out.data(), c.out) == 0, "Base64 '%s': '%s' statt '%s'", c.in, out.data(), c.out);
            if (len > 0) {
                std::vector<char> small(out.size() - 1);
                CHECK(DiagCodec_Base64Encode((const uint8_t*)c.in, len, small.data(), small.size()) == 0,
                      "Base64 '%s': zu kleiner Puffer nicht gemeldet", c.in);
            }
        }
        const uint8_t high[] = { 0xFB, 0xFF, 0xFE };
        char out[8];
        DiagCodec_Base64Encode(high, 3, out, sizeof(out));
        CHECK(strcmp(out, "+//+") == 0, "Base64 hohe Werte: '%s'", out);
    }

    // --- CRC32 ------------------------------------------------------------------
    {
        const uint8_t* check = (const uint8_t*)"123456789";
        CHECK(DiagCodec_Crc32(0, check, 9) == 0xCBF43926u, "CRC32 Pruefwert: %08x", (unsigned)DiagCodec_Crc32(0, check, 9));
        const uint32_t part = DiagCodec_Crc32(DiagCodec_Crc32(0, check, 4), check + 4, 5);
        CHECK(part == 0xCBF43926u, "CRC32 in zwei Teilen: %08x", (unsigned)part);
        CHECK(DiagCodec_Crc32(0, check, 0) == 0, "CRC32 leer");
    }

    printf("%d Fehler\n", g_errors);
    return g_errors ? 1 : 0;
}
