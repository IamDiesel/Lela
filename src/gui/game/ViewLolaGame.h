#pragma once
#include <lvgl.h>

// ==============================================================================
// ViewLolaGame - "Lolas grosser Tag" Comic Jump & Run Minigame fuer Tab5
// ==============================================================================
// 3 Level rund um Lolas Alltag (Garten & nasses Gras, Kueche & Futter-Dilemma,
// Wohnzimmer & Verfolgungsjagd mit dem Baby bis in den Schrank-Katzenkorb).
// Steuerbar per 2-Daumen-Touch (Links/Rechts + Sprung/Miau) oder A164-Tastatur.
// ==============================================================================

namespace ViewLolaGame {
    lv_obj_t* build();
    void      onExit();
    void      onDisplayTurned();   // PPA-Ausgabe auf die neue Lage des Displays einstellen
}
