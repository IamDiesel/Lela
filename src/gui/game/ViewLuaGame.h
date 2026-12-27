#pragma once
#include <lvgl.h>
#include "GameStorage.h"

class ViewLuaGame {
public:
    static void setTarget(const GameEntry& entry);
    static lv_obj_t* build();
    static void onExit();
    static void waitIdle();        // Rasterung und Ausgabe abwarten (vor Flash-Zugriffen, Freigaben)
    static void onDisplayTurned(); // PPA-Ausgabe und Lagesensor auf die neue Lage des Displays einstellen
    static void waitPanelIdle();   // nur die Ausgabe ins Panel abwarten, die Rasterung laeuft weiter
};
