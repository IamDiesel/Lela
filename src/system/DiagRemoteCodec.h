#pragma once
// ==============================================================================
// DiagRemoteCodec - Befehlszeilen und Datenformat der USB-Fernsteuerung
// ==============================================================================
// Der rechnerunabhaengige Teil von DiagRemote: Befehle erkennen, ein Bild
// platzsparend verpacken, Bytes als Text uebertragen und pruefen. Die
// Gegenseite ist tools/diag/lela_remote.py.
//
// Befehlszeile:  "lela <befehl> [argument]"  (Gross-/Kleinschreibung egal).
// tap und swipe nehmen stattdessen Zahlen: "lela tap <x> <y>" und
// "lela swipe <x1> <y1> <x2> <y2>".
// Alles, was nicht mit "lela" beginnt, ist kein Befehl und wird ignoriert -
// ueber dieselbe Leitung kommt auch anderes (Monitor-Eingaben, Stoerungen).
//
// Bilddaten: RGB565, zeilenweise lauflaengenkodiert (Rle565), jede Zeile als
// Base64 in einer eigenen Textzeile; am Ende Laenge und CRC32 ueber alle
// kodierten Bytes.
//
// Rle565: Folge von Abschnitten, jeder beginnt mit einem Steuerbyte c.
//   c < 128:  es folgen c + 1 einzelne Pixel (je 2 Bytes, niederwertiges zuerst)
//   c >= 128: der folgende Pixel gilt c - 126 mal (2 bis 129 Wiederholungen)
//
// Reines C++ ohne Abhaengigkeiten: auf dem PC testbar (siehe
// tools/tests/diag_remote_codec).
// ==============================================================================

#include <stddef.h>
#include <stdint.h>

enum class DiagCommand : uint8_t {
    None,      // keine Befehlszeile
    Unknown,   // "lela ...", aber kein bekannter Befehl
    Help,
    Ping,
    Status,
    Shot,      // Bildschirmfoto ueber USB
    Screen,    // Ansicht wechseln, Argument = Name der Ansicht
    Tap,       // tippen, Zahlen = x y
    Swipe,     // wischen, Zahlen = x1 y1 x2 y2
    Pattern,   // Testbild statt Kamerabild, Argument = on | off
    Imu,       // 200-Hz IMU Rohdaten-Mitschnitt, Argument = <sek> | stop
    Turn,      // Bildschirm drehen, Argument = auto | normal | flipped
    Key,       // Taste der Tab5-Tastatur im Spiel, Zahlen = HID-Code, 1 gedrueckt / 0 los
    Heap,      // belegte Bloecke des DMA-faehigen Speichers, nach Groesse gezaehlt
    TapCal,    // Back-Tap Kalibrierung & Diagnose auslesen / zuruecksetzen
};

static const size_t DIAG_REQUEST_MAX_NUMBERS = 4;

struct DiagRequest {
    DiagCommand command = DiagCommand::None;
    char        arg[16] = { 0 };   // erstes Argument in Kleinbuchstaben, sonst leer
    int16_t     numbers[DIAG_REQUEST_MAX_NUMBERS] = { 0 };   // nur bei Tap und Swipe
    uint8_t     numberCount = 0;
};

// Wertet eine Zeile ohne Zeilenende aus. Fuehrende und nachgestellte
// Leerzeichen sind erlaubt; ein zu langes Argument macht den Befehl unbekannt.
// Tap und Swipe verlangen genau ihre Zahl an Zahlen (nur Ziffern, 0 bis 9999);
// fehlt eine, steht etwas anderes da oder folgt noch etwas, ist der Befehl
// unbekannt. Ob ein Punkt auf dem Bildschirm liegt, prueft der Aufrufer.
DiagRequest DiagCodec_Parse(const char* line);

// --- Rle565 ---------------------------------------------------------------------
// Obergrenze der kodierten Laenge fuer `pixels` Pixel.
size_t DiagCodec_Rle565MaxBytes(size_t pixels);

// Kodiert pixels[0..count) nach out. Rueckgabe: geschriebene Bytes; 0, wenn
// capacity nicht reicht (mit DiagCodec_Rle565MaxBytes(count) reicht sie immer).
size_t DiagCodec_Rle565Encode(const uint16_t* pixels, size_t count, uint8_t* out, size_t capacity);

// --- Base64 ---------------------------------------------------------------------
// Zeichenzahl fuer `bytes` Bytes, ohne Endezeichen.
size_t DiagCodec_Base64Length(size_t bytes);

// Schreibt Base64 samt Endezeichen nach out. Rueckgabe: Zeichenzahl ohne
// Endezeichen; 0, wenn capacity nicht reicht (noetig: Base64Length + 1).
size_t DiagCodec_Base64Encode(const uint8_t* data, size_t len, char* out, size_t capacity);

// --- CRC32 ----------------------------------------------------------------------
// Fortsetzbar: mit 0 beginnen, das Ergebnis in den naechsten Aufruf geben.
// Gleiches Ergebnis wie zlib.crc32 in Python.
uint32_t DiagCodec_Crc32(uint32_t crc, const uint8_t* data, size_t len);
