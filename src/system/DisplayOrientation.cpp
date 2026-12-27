// ==============================================================================
// DisplayOrientation - Implementierung (siehe Header)
// ==============================================================================

#include "DisplayOrientation.h"
#include "PanelBlit.h"
#include "SharedData.h"
#include "Tab5Keyboard.h"
#include "VideoLogic.h"
#include "../gui/game/ViewLolaGame.h"
#include "../gui/game/ViewLuaGame.h"
#include <M5Unified.h>
#include <Preferences.h>
#include <lvgl.h>
#include <math.h>

namespace {

constexpr const char* NVS_NS       = "display";
constexpr const char* KEY_TURN     = "turn";
constexpr const char* KEY_LOCKED   = "turnLock";
constexpr const char* KEY_LOCKPOS  = "turnLockPos";

constexpr uint8_t  ROT_NORMAL      = 1;       // M5GFX-Drehung der normalen Lage
constexpr uint8_t  ROT_FLIPPED     = 3;
constexpr int      SCREEN_W        = 1280;
constexpr int      SCREEN_H        = 720;
constexpr uint32_t POLL_MS         = 100;
constexpr uint32_t SETTLE_MS       = 600;     // so lange muss die neue Lage anhalten
constexpr float    MIN_UPRIGHT_G   = 0.35f;   // flacher liegend entscheidet der Sensor nicht

DisplayTurn s_turn        = DisplayTurn::Auto;
bool        s_locked      = false;
bool        s_lockFlipped = false;            // Lage, die die Sperre festhaelt
bool        s_hasOverride = false;
DisplayTurn s_override    = DisplayTurn::Auto;

bool     s_flipped       = false;             // so steht das Bild gerade
bool     s_sensorKnown   = false;             // hat der Sensor seit dem Start je entschieden?
bool     s_sensorFlipped = false;             // letzte eindeutige Lage
uint32_t s_lastPollMs    = 0;
uint32_t s_changeSinceMs = 0;                 // 0 = kein Wechsel in Sicht

void save() {
    Preferences p;
    if (!p.begin(NVS_NS, false)) return;
    p.putUChar(KEY_TURN, (uint8_t)s_turn);
    p.putBool(KEY_LOCKED, s_locked);
    p.putBool(KEY_LOCKPOS, s_lockFlipped);
    p.end();
}

// Liest die Lage. false, wenn das Geraet flach liegt, hochkant steht oder kein Sensor da ist.
bool readSensor(bool* flipped) {
    if (!M5.Imu.isEnabled()) return false;
    float ax = 0, ay = 0, az = 0;
    M5.Imu.update();
    M5.Imu.getAccelData(&ax, &ay, &az);
    if (!isfinite(ax) || !isfinite(ay) || fabsf(ax) < MIN_UPRIGHT_G || fabsf(ax) < fabsf(ay)) return false;
    *flipped = ax > 0.0f;
    return true;
}

// Lage, die nach Einstellung, Sperre, Spiel und Sensor gelten soll.
bool wantedFlip() {
    const DisplayTurn turn = s_hasOverride ? s_override : s_turn;
    if (turn != DisplayTurn::Auto) return turn == DisplayTurn::Flipped;
    if (s_locked && !s_hasOverride) return s_lockFlipped;
    if (s_sensorKnown) return s_sensorFlipped;
    return Tab5Keyboard_IsConnected();   // liegt seit dem Start flach: Tastatur nach vorn
}

void apply() {
    const bool flip = wantedFlip();
    if (flip == s_flipped) return;

    // Kein Bild darf unterwegs sein, waehrend sich die Lage des Bildspeichers aendert.
    ViewLuaGame::waitIdle();
    s_flipped = flip;
    M5.Display.waitDisplay();
    M5.Display.setRotation(flip ? ROT_FLIPPED : ROT_NORMAL);
    PanelBlit_Reset();
    ViewLuaGame::onDisplayTurned();
    ViewLolaGame::onDisplayTurned();
    VideoLogic_OnDisplayTurned();

    M5.Display.fillScreen(TFT_BLACK);    // Raender, die niemand neu zeichnet (Vollbild-Video)
    lv_obj_invalidate(lv_scr_act());
    lv_obj_invalidate(lv_layer_top());
    lv_obj_invalidate(lv_layer_sys());
    Serial.printf("[Display] Bild %s\n", flip ? "gedreht" : "normal");
}

}  // namespace

void DisplayOrientation_Init() {
    Preferences p;
    if (p.begin(NVS_NS, true)) {
        const uint8_t turn = p.getUChar(KEY_TURN, (uint8_t)DisplayTurn::Auto);
        s_turn        = turn <= (uint8_t)DisplayTurn::Flipped ? (DisplayTurn)turn : DisplayTurn::Auto;
        s_locked      = p.getBool(KEY_LOCKED, false);
        s_lockFlipped = p.getBool(KEY_LOCKPOS, false);
        p.end();
    }
    // Der Sensor liefert die ersten Werte kurz nach dem Einschalten.
    for (int i = 0; i < 5 && !s_sensorKnown; i++) {
        s_sensorKnown = readSensor(&s_sensorFlipped);
        if (!s_sensorKnown) delay(10);
    }
    s_flipped = wantedFlip();
    M5.Display.setRotation(s_flipped ? ROT_FLIPPED : ROT_NORMAL);
}

void DisplayOrientation_Update() {
    const uint32_t now = millis();
    if (now - s_lastPollMs < POLL_MS) return;
    s_lastPollMs = now;

    const DisplayTurn turn = s_hasOverride ? s_override : s_turn;
    if (turn != DisplayTurn::Auto || (s_locked && !s_hasOverride)) {
        s_changeSinceMs = 0;
        return;
    }

    bool flipped = false;
    if (!readSensor(&flipped) || (s_sensorKnown && flipped == s_sensorFlipped)) {
        s_changeSinceMs = 0;
    } else if (s_changeSinceMs == 0) {
        s_changeSinceMs = now ? now : 1;
    } else if (now - s_changeSinceMs >= SETTLE_MS) {
        s_changeSinceMs = 0;
        s_sensorKnown   = true;
        s_sensorFlipped = flipped;
    }
    apply();
}

DisplayTurn DisplayOrientation_Get() { return s_turn; }

void DisplayOrientation_Set(DisplayTurn turn) {
    s_turn = turn;
    // Wer die Automatik neu waehlt, moechte sie auch sehen: Der Sensor entscheidet sofort neu.
    if (turn == DisplayTurn::Auto) readSensor(&s_sensorFlipped);
    apply();
    save();
}

bool DisplayOrientation_IsLocked() { return s_locked; }

void DisplayOrientation_SetLocked(bool locked) {
    s_locked      = locked;
    s_lockFlipped = s_flipped;
    save();
}

void DisplayOrientation_SetOverride(DisplayTurn turn) {
    s_hasOverride = true;
    s_override    = turn;
    apply();
}

void DisplayOrientation_ClearOverride() {
    if (!s_hasOverride) return;
    s_hasOverride = false;
    apply();
}

bool DisplayOrientation_IsFlipped() { return s_flipped; }

void DisplayOrientation_PpaPos(int x, int y, int w, int h, int* ppaX, int* ppaY) {
    *ppaX = s_flipped ? SCREEN_W - x - w : x;
    *ppaY = s_flipped ? y : SCREEN_H - y - h;
}

void DisplayOrientation_ImuToScreen(float* x, float* y) {
    if (!s_flipped) return;
    *x = -*x;
    *y = -*y;
}
