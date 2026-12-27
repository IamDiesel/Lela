// ==============================================================================
// DiagRemoteCodec - Implementierung (siehe DiagRemoteCodec.h)
// ==============================================================================
#include "DiagRemoteCodec.h"

#include <string.h>

namespace {

const char   PREFIX[]        = "lela";
const size_t RLE_MAX_LITERAL = 128;   // Steuerbyte 0..127
const size_t RLE_MAX_RUN     = 129;   // Steuerbyte 128..255

inline bool isSpace(char c) { return c == ' ' || c == '\t' || c == '\r' || c == '\n'; }

inline char lower(char c) { return (c >= 'A' && c <= 'Z') ? (char)(c - 'A' + 'a') : c; }

// Liest ein Wort (bis zum naechsten Leerzeichen) in Kleinbuchstaben nach out
// und rueckt *text dahinter. false, wenn es nicht in out passt.
bool readWord(const char** text, char* out, size_t capacity) {
    const char* p = *text;
    while (isSpace(*p)) p++;
    size_t n = 0;
    while (*p && !isSpace(*p)) {
        if (n + 1 >= capacity) return false;
        out[n++] = lower(*p++);
    }
    out[n] = '\0';
    *text  = p;
    return true;
}

// Wandelt ein Wort aus hoechstens vier Ziffern in eine Zahl. false bei
// leerem Wort, anderen Zeichen oder mehr Stellen.
bool parseNumber(const char* word, int16_t* out) {
    const size_t MAX_DIGITS = 4;
    int value = 0;
    size_t n = 0;
    for (; word[n]; n++) {
        if (n >= MAX_DIGITS || word[n] < '0' || word[n] > '9') return false;
        value = value * 10 + (word[n] - '0');
    }
    if (n == 0) return false;
    *out = (int16_t)value;
    return true;
}

// numbers > 0: der Befehl nimmt genau so viele Zahlen statt eines Arguments.
struct Name { const char* text; DiagCommand command; uint8_t numbers; };
const Name COMMANDS[] = {
    { "help",    DiagCommand::Help,    0 },
    { "ping",    DiagCommand::Ping,    0 },
    { "status",  DiagCommand::Status,  0 },
    { "shot",    DiagCommand::Shot,    0 },
    { "screen",  DiagCommand::Screen,  0 },
    { "tap",     DiagCommand::Tap,     2 },
    { "swipe",   DiagCommand::Swipe,   4 },
    { "pattern", DiagCommand::Pattern, 0 },
    { "imu",     DiagCommand::Imu,     0 },
    { "turn",    DiagCommand::Turn,    0 },
    { "key",     DiagCommand::Key,     2 },
    { "heap",    DiagCommand::Heap,    0 },
    { "tapcal",  DiagCommand::TapCal,  0 },
};

// Liest genau `count` Zahlen und verlangt danach das Zeilenende.
bool readNumbers(const char** text, DiagRequest* req, uint8_t count) {
    char word[16];
    for (uint8_t i = 0; i < count; i++) {
        if (!readWord(text, word, sizeof(word)) || !parseNumber(word, &req->numbers[i])) return false;
    }
    if (!readWord(text, word, sizeof(word)) || word[0] != '\0') return false;   // noch etwas dahinter
    req->numberCount = count;
    return true;
}

} // namespace

DiagRequest DiagCodec_Parse(const char* line) {
    DiagRequest req;
    if (!line) return req;

    char word[16];
    const char* p = line;
    if (!readWord(&p, word, sizeof(word)) || strcmp(word, PREFIX) != 0) return req;   // kein Befehl

    req.command = DiagCommand::Unknown;
    if (!readWord(&p, word, sizeof(word))) return req;
    if (word[0] == '\0') { req.command = DiagCommand::Help; return req; }   // nur "lela"

    uint8_t numbers = 0;
    for (const Name& name : COMMANDS) {
        if (strcmp(word, name.text) == 0) { req.command = name.command; numbers = name.numbers; break; }
    }
    if (req.command == DiagCommand::Unknown) return req;

    if (numbers > 0) {
        if (!readNumbers(&p, &req, numbers)) {
            req         = DiagRequest();   // halb gelesene Zahlen verwerfen
            req.command = DiagCommand::Unknown;
        }
        return req;
    }

    if (!readWord(&p, req.arg, sizeof(req.arg))) {
        req.command = DiagCommand::Unknown;
        req.arg[0]  = '\0';
    }
    return req;
}

size_t DiagCodec_Rle565MaxBytes(size_t pixels) {
    // Schlimmster Fall: lauter verschiedene Pixel, je 128 ein Steuerbyte.
    return pixels * 2 + (pixels + RLE_MAX_LITERAL - 1) / RLE_MAX_LITERAL;
}

size_t DiagCodec_Rle565Encode(const uint16_t* pixels, size_t count, uint8_t* out, size_t capacity) {
    size_t at = 0;   // naechster Pixel
    size_t n  = 0;   // geschriebene Bytes

    while (at < count) {
        // Wie oft wiederholt sich der Pixel an dieser Stelle?
        size_t run = 1;
        while (at + run < count && run < RLE_MAX_RUN && pixels[at + run] == pixels[at]) run++;

        if (run >= 2) {
            if (n + 3 > capacity) return 0;
            out[n++] = (uint8_t)(run + 126);
            out[n++] = (uint8_t)(pixels[at] & 0xFF);
            out[n++] = (uint8_t)(pixels[at] >> 8);
            at += run;
            continue;
        }

        // Einzelne Pixel sammeln, bis eine Wiederholung beginnt.
        size_t literal = 1;
        while (at + literal < count && literal < RLE_MAX_LITERAL &&
               !(at + literal + 1 < count && pixels[at + literal] == pixels[at + literal + 1])) {
            literal++;
        }
        if (n + 1 + literal * 2 > capacity) return 0;
        out[n++] = (uint8_t)(literal - 1);
        for (size_t i = 0; i < literal; i++) {
            out[n++] = (uint8_t)(pixels[at + i] & 0xFF);
            out[n++] = (uint8_t)(pixels[at + i] >> 8);
        }
        at += literal;
    }
    return n;
}

size_t DiagCodec_Base64Length(size_t bytes) {
    return ((bytes + 2) / 3) * 4;
}

size_t DiagCodec_Base64Encode(const uint8_t* data, size_t len, char* out, size_t capacity) {
    static const char ALPHABET[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

    const size_t chars = DiagCodec_Base64Length(len);
    if (capacity < chars + 1) return 0;

    size_t n = 0;
    for (size_t i = 0; i < len; i += 3) {
        const size_t   left = len - i;
        const uint32_t v = ((uint32_t)data[i] << 16) |
                           ((left > 1 ? (uint32_t)data[i + 1] : 0) << 8) |
                           (left > 2 ? (uint32_t)data[i + 2] : 0);
        out[n++] = ALPHABET[(v >> 18) & 0x3F];
        out[n++] = ALPHABET[(v >> 12) & 0x3F];
        out[n++] = (left > 1) ? ALPHABET[(v >> 6) & 0x3F] : '=';
        out[n++] = (left > 2) ? ALPHABET[v & 0x3F] : '=';
    }
    out[n] = '\0';
    return n;
}

uint32_t DiagCodec_Crc32(uint32_t crc, const uint8_t* data, size_t len) {
    crc = ~crc;
    for (size_t i = 0; i < len; i++) {
        crc ^= data[i];
        for (int bit = 0; bit < 8; bit++) {
            crc = (crc >> 1) ^ (0xEDB88320u & (0u - (crc & 1u)));
        }
    }
    return ~crc;
}
