// ==============================================================================
// DiagTouch - Implementierung (siehe DiagTouch.h)
// ==============================================================================
#include "DiagTouch.h"

namespace {

struct Gesture {
    bool           active = false;
    DiagTouchPoint from   = { 0, 0 };
    DiagTouchPoint to     = { 0, 0 };
    uint16_t       steps  = 0;   // Abfragen mit aufliegendem Finger
    uint16_t       step   = 0;   // naechste Abfrage; step == steps ist das Abheben
};
Gesture s_gesture;

const uint16_t MIN_STEPS = 2;   // Aufsetzen und mindestens eine weitere Abfrage

// Punkt der Abfrage `step` von 0 (from) bis steps - 1 (to).
DiagTouchPoint pointAt(const Gesture& g, uint16_t step) {
    const int32_t last = (int32_t)g.steps - 1;
    DiagTouchPoint p;
    p.x = (int16_t)(g.from.x + ((int32_t)g.to.x - g.from.x) * step / last);
    p.y = (int16_t)(g.from.y + ((int32_t)g.to.y - g.from.y) * step / last);
    return p;
}

} // namespace

void DiagTouch_Start(DiagTouchPoint from, DiagTouchPoint to, uint16_t steps) {
    s_gesture.from   = from;
    s_gesture.to     = to;
    s_gesture.steps  = (steps < MIN_STEPS) ? MIN_STEPS : steps;
    s_gesture.step   = 0;
    s_gesture.active = true;
}

void DiagTouch_Cancel() {
    s_gesture.active = false;
}

bool DiagTouch_IsActive() {
    return s_gesture.active;
}

bool DiagTouch_HasBegun() {
    return s_gesture.active && s_gesture.step > 0;
}

DiagTouchState DiagTouch_Read(DiagTouchPoint* point) {
    if (!s_gesture.active) return DiagTouchState::Idle;

    if (s_gesture.step < s_gesture.steps) {
        if (point) *point = pointAt(s_gesture, s_gesture.step);
        s_gesture.step++;
        return DiagTouchState::Pressed;
    }

    // Abheben am Endpunkt; damit ist die Geste vorbei.
    if (point) *point = s_gesture.to;
    s_gesture.active = false;
    return DiagTouchState::Released;
}
