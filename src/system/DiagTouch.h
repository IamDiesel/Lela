#pragma once
// ==============================================================================
// DiagTouch - kuenstliche Beruehrung fuer die USB-Fernsteuerung
// ==============================================================================
// Die Fernsteuerung (DiagRemote) kann damit tippen und wischen, als waere ein
// Finger auf dem Glas: sie legt hier eine Geste ab, der Eingabetreiber
// (LVGL_Driver, touchpad_read) fragt sie bei jeder Abfrage des Touchscreens ab
// und gibt sie anstelle des echten Fingers an LVGL weiter.
//
// Eine Geste zaehlt in ABFRAGEN, nicht in Millisekunden: jede Abfrage rueckt
// sie einen Schritt weiter. LVGL erkennt Tipper und Wischgesten ebenfalls von
// Abfrage zu Abfrage - so laeuft eine Geste immer gleich ab, egal wie stark die
// Hauptschleife gerade beschaeftigt ist.
//
// Nicht gegen gleichzeitige Aufrufe geschuetzt: Start, Cancel und Read gehoeren
// unter die LVGL-Sperre (der Eingabetreiber laeuft ohnehin darunter).
//
// Reines C++ ohne Abhaengigkeiten: auf dem PC testbar (siehe
// tools/tests/diag_touch).
// ==============================================================================

#include <stdint.h>

struct DiagTouchPoint {
    int16_t x;
    int16_t y;
};

enum class DiagTouchState : uint8_t {
    Idle,       // keine Geste: der echte Touchscreen gilt
    Pressed,    // Finger liegt auf dem Punkt
    Released,   // Finger hebt am Punkt ab; danach ist die Geste zu Ende
};

// Schritte eines Tippers: lang genug, dass LVGL ihn sicher sieht, und weit
// unter der Zeit fuer "lange gedrueckt" (400 ms bei 30 ms je Abfrage).
static const uint16_t DIAG_TOUCH_TAP_STEPS = 4;

// Schritte einer Wischgeste. Bei 300 px Weg sind das rund 30 px je Abfrage -
// weit ueber dem, was LVGL als Geste verlangt (mind. 3 px je Abfrage, 50 px
// insgesamt).
static const uint16_t DIAG_TOUCH_SWIPE_STEPS = 10;

// Beginnt eine Geste: Der Finger setzt bei `from` auf, faehrt in `steps`
// Abfragen gleichmaessig nach `to` und hebt bei der Abfrage danach ab.
// from == to ist ein Tipper. steps < 2 wird auf 2 angehoben. Eine noch
// laufende Geste wird ersetzt.
void DiagTouch_Start(DiagTouchPoint from, DiagTouchPoint to, uint16_t steps);

// Bricht eine laufende Geste ab, ohne dass LVGL noch ein Abheben sieht - nur
// fuer den Fall, dass der Touchscreen gar nicht mehr abgefragt wird.
void DiagTouch_Cancel();

// true von Start bis zu der Abfrage, die das Abheben geliefert hat.
bool DiagTouch_IsActive();

// true, sobald die laufende Geste mindestens einmal abgefragt wurde - LVGL hat
// den Finger dann schon gesehen. false ohne laufende Geste.
bool DiagTouch_HasBegun();

// Fuer den Eingabetreiber, einmal je Abfrage des Touchscreens: liefert den
// Stand der Geste und rueckt sie einen Schritt weiter. Bei Pressed und
// Released steht der Punkt in *point.
DiagTouchState DiagTouch_Read(DiagTouchPoint* point);
