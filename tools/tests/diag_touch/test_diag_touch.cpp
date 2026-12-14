// ==============================================================================
// PC-Test fuer system/DiagTouch
// ==============================================================================
// Bauen und starten (im Projektordner, Linux/WSL), Befehl in einer Zeile:
//   g++ -std=gnu++17 -O1 -g -fsanitize=address,undefined -I src/system
//       src/system/DiagTouch.cpp tools/tests/diag_touch/test_diag_touch.cpp -o /tmp/diagtouchtest
//   /tmp/diagtouchtest
//
// Prueft: Ruhezustand, Tipper (gleicher Punkt, genau einmal Abheben),
// Wischgeste (beginnt und endet exakt auf den Punkten, laeuft gleichmaessig
// und ohne Umkehr, genug Weg je Abfrage fuer die Gestenerkennung von LVGL),
// Mindestschritte, Abbruch, Ersetzen einer laufenden Geste, Grenzwerte.
// ==============================================================================
#include "DiagTouch.h"

#include <cstdio>
#include <cstdlib>
#include <vector>

static int g_errors = 0;

#define CHECK(cond, ...) \
    do { if (!(cond)) { g_errors++; printf("FEHLER: " __VA_ARGS__); printf("\n"); } } while (0)

// Fragt die Geste ab, bis sie zu Ende ist. Liefert die Punkte mit
// aufliegendem Finger; *released zaehlt die Abfragen mit Abheben.
static std::vector<DiagTouchPoint> runGesture(DiagTouchPoint* releasePoint, int* released) {
    std::vector<DiagTouchPoint> pressed;
    *released = 0;
    for (int i = 0; i < 100000; i++) {
        DiagTouchPoint p = { -1, -1 };
        const DiagTouchState state = DiagTouch_Read(&p);
        if (state == DiagTouchState::Idle) break;
        if (state == DiagTouchState::Pressed) {
            CHECK(*released == 0, "Finger liegt nach dem Abheben wieder auf");
            CHECK(DiagTouch_IsActive(), "Geste meldet sich mitten im Ablauf als beendet");
            pressed.push_back(p);
        } else {
            (*released)++;
            if (releasePoint) *releasePoint = p;
            CHECK(!DiagTouch_IsActive(), "Geste nach dem Abheben noch aktiv");
        }
    }
    return pressed;
}

static void expectIdle(const char* when) {
    DiagTouchPoint p = { 123, 456 };
    CHECK(!DiagTouch_IsActive(), "%s: aktiv", when);
    CHECK(!DiagTouch_HasBegun(), "%s: begonnen", when);
    CHECK(DiagTouch_Read(&p) == DiagTouchState::Idle, "%s: nicht im Ruhezustand", when);
    CHECK(p.x == 123 && p.y == 456, "%s: Punkt im Ruhezustand veraendert", when);
}

static void checkSwipe(DiagTouchPoint from, DiagTouchPoint to, uint16_t steps) {
    DiagTouch_Start(from, to, steps);
    CHECK(DiagTouch_IsActive(), "nach Start nicht aktiv");
    CHECK(!DiagTouch_HasBegun(), "vor der ersten Abfrage schon begonnen");

    DiagTouchPoint releasePoint = { -1, -1 };
    int released = 0;
    const std::vector<DiagTouchPoint> pts = runGesture(&releasePoint, &released);
    const size_t want = steps < 2 ? 2 : steps;

    CHECK(pts.size() == want, "(%d,%d)->(%d,%d) %u Schritte: %zu Abfragen mit Finger", from.x, from.y, to.x, to.y,
          steps, pts.size());
    CHECK(released == 1, "%d mal abgehoben statt einmal", released);
    if (pts.empty()) return;

    CHECK(pts.front().x == from.x && pts.front().y == from.y, "beginnt bei (%d,%d) statt (%d,%d)", pts.front().x,
          pts.front().y, from.x, from.y);
    CHECK(pts.back().x == to.x && pts.back().y == to.y, "endet bei (%d,%d) statt (%d,%d)", pts.back().x,
          pts.back().y, to.x, to.y);
    CHECK(releasePoint.x == to.x && releasePoint.y == to.y, "hebt bei (%d,%d) statt am Ziel ab", releasePoint.x,
          releasePoint.y);

    // Gleichmaessig und ohne Umkehr: jeder Schritt geht in Richtung Ziel und
    // weicht hoechstens um 1 Pixel (Rundung) vom mittleren Schritt ab.
    const int dx = to.x - from.x, dy = to.y - from.y;
    const int n = (int)pts.size() - 1;
    for (size_t i = 1; i < pts.size(); i++) {
        const int sx = pts[i].x - pts[i - 1].x, sy = pts[i].y - pts[i - 1].y;
        CHECK(sx * dx >= 0 && sy * dy >= 0, "Schritt %zu laeuft rueckwaerts", i);
        CHECK(abs(sx * n - dx) <= n && abs(sy * n - dy) <= n, "Schritt %zu ungleichmaessig: (%d,%d)", i, sx, sy);
    }
    expectIdle("nach der Geste");
}

int main() {
    expectIdle("am Anfang");
    DiagTouch_Cancel();   // ohne Geste: darf nichts tun
    expectIdle("nach Cancel ohne Geste");
    CHECK(DiagTouch_Read(nullptr) == DiagTouchState::Idle, "Read(nullptr) im Ruhezustand");

    // --- Tipper -----------------------------------------------------------------
    {
        const DiagTouchPoint at = { 640, 360 };
        DiagTouch_Start(at, at, DIAG_TOUCH_TAP_STEPS);
        int released = 0;
        DiagTouchPoint releasePoint = { -1, -1 };
        const std::vector<DiagTouchPoint> pts = runGesture(&releasePoint, &released);
        CHECK(pts.size() == DIAG_TOUCH_TAP_STEPS, "Tipper: %zu Abfragen", pts.size());
        for (const DiagTouchPoint& p : pts) CHECK(p.x == 640 && p.y == 360, "Tipper wandert: (%d,%d)", p.x, p.y);
        CHECK(released == 1 && releasePoint.x == 640 && releasePoint.y == 360, "Tipper: Abheben falsch");
        // LVGL meldet "lange gedrueckt" ab 400 ms; bei 30 ms je Abfrage muss der Tipper weit darunter bleiben.
        CHECK(DIAG_TOUCH_TAP_STEPS * 30 < 400 / 2, "Tipper zu lang fuer einen Klick");
    }

    // --- Wischgesten ------------------------------------------------------------
    checkSwipe({ 640, 100 }, { 640, 500 }, DIAG_TOUCH_SWIPE_STEPS);   // nach unten (Schnelleinstellungen)
    checkSwipe({ 640, 500 }, { 640, 100 }, DIAG_TOUCH_SWIPE_STEPS);   // nach oben
    checkSwipe({ 200, 360 }, { 900, 360 }, DIAG_TOUCH_SWIPE_STEPS);
    checkSwipe({ 900, 360 }, { 200, 360 }, DIAG_TOUCH_SWIPE_STEPS);
    checkSwipe({ 0, 0 }, { 1279, 719 }, 7);
    checkSwipe({ 1279, 719 }, { 0, 0 }, 1000);
    checkSwipe({ 10, 10 }, { 13, 11 }, 50);       // mehr Schritte als Pixel
    checkSwipe({ 5, 5 }, { 500, 5 }, 2);
    checkSwipe({ 5, 5 }, { 500, 5 }, 1);          // wird auf 2 angehoben
    checkSwipe({ 5, 5 }, { 500, 5 }, 0);
    checkSwipe({ 0, 0 }, { 9999, 9999 }, 65535);  // groesste Werte, die der Befehl liefern kann
    checkSwipe({ 9999, 9999 }, { 0, 0 }, 3);
    {
        // Die Vorgabe-Wischgeste ueber 400 px muss LVGL als Geste genuegen:
        // je Abfrage mindestens 3 px, insgesamt mindestens 50 px.
        DiagTouch_Start({ 640, 100 }, { 640, 500 }, DIAG_TOUCH_SWIPE_STEPS);
        int released = 0;
        const std::vector<DiagTouchPoint> pts = runGesture(nullptr, &released);
        for (size_t i = 1; i < pts.size(); i++) CHECK(pts[i].y - pts[i - 1].y >= 3, "Schritt %zu zu klein", i);
    }

    // --- Abbruch und Ersetzen ---------------------------------------------------
    {
        DiagTouch_Start({ 1, 1 }, { 100, 100 }, 10);
        DiagTouchPoint p;
        CHECK(DiagTouch_Read(&p) == DiagTouchState::Pressed, "erste Abfrage nicht gedrueckt");
        CHECK(DiagTouch_HasBegun(), "nach der ersten Abfrage nicht begonnen");
        DiagTouch_Cancel();
        CHECK(!DiagTouch_HasBegun(), "nach Cancel noch begonnen");
        expectIdle("nach Cancel");

        // Eine neue Geste ersetzt die laufende und beginnt von vorn.
        DiagTouch_Start({ 1, 1 }, { 100, 100 }, 10);
        DiagTouch_Read(&p);
        DiagTouch_Read(&p);
        DiagTouch_Start({ 700, 300 }, { 700, 300 }, 3);
        int released = 0;
        const std::vector<DiagTouchPoint> pts = runGesture(nullptr, &released);
        CHECK(pts.size() == 3 && pts[0].x == 700 && pts[0].y == 300 && released == 1, "Ersetzen einer Geste");
        expectIdle("nach ersetzter Geste");
    }

    // Read ohne Zielpunkt rueckt die Geste trotzdem weiter.
    {
        DiagTouch_Start({ 1, 1 }, { 2, 2 }, 2);
        CHECK(DiagTouch_Read(nullptr) == DiagTouchState::Pressed, "Read(nullptr) 1");
        CHECK(DiagTouch_Read(nullptr) == DiagTouchState::Pressed, "Read(nullptr) 2");
        CHECK(DiagTouch_Read(nullptr) == DiagTouchState::Released, "Read(nullptr) 3");
        expectIdle("nach Read(nullptr)");
    }

    printf("%d Fehler\n", g_errors);
    return g_errors ? 1 : 0;
}
