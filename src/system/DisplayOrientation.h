#pragma once
// ==============================================================================
// DisplayOrientation - Bild normal oder um 180 Grad gedreht, auf Wunsch automatisch
// ==============================================================================
// Lela OS ist fuer das Querformat gebaut; es gibt deshalb zwei Lagen: normal und
// auf dem Kopf. Die zweite braucht vor allem die ansteckbare Tastatur (A164), sie
// sitzt an der Kante, die in der normalen Lage oben ist.
//
// Einstellung (NVS): automatisch per Lagesensor, fest normal oder fest gedreht.
// Die Sperre haelt im Automatikbetrieb die Lage fest, die beim Sperren galt.
// Ein Spiel darf die Einstellung ueberstimmen, solange es laeuft (SetOverride).
//
// Alle Aufrufe nur aus der Hauptschleife unter der LVGL-Sperre, wie jeder
// Displayzugriff. Lagesensor (M5Unified, unveraenderte Achsen des BMI270):
// aufrecht in normaler Lage zeigt -X nach oben, gedreht +X.
// ==============================================================================

#include <stdint.h>

enum class DisplayTurn : uint8_t { Auto = 0, Normal = 1, Flipped = 2 };

void DisplayOrientation_Init();     // einmal in setup(): laden, Lage lesen, Display drehen
void DisplayOrientation_Update();   // Hauptschleife: Lagesensor auswerten

DisplayTurn DisplayOrientation_Get();
void        DisplayOrientation_Set(DisplayTurn turn);
bool        DisplayOrientation_IsLocked();
void        DisplayOrientation_SetLocked(bool locked);

// Voruebergehend statt der Einstellung (auch statt der Sperre). Wird nicht gespeichert.
void DisplayOrientation_SetOverride(DisplayTurn turn);
void DisplayOrientation_ClearOverride();

bool DisplayOrientation_IsFlipped();

// PPASrm::pushImageSRM vertauscht bei gedrehtem Panel nur x und y, die Spiegelung
// fehlt. Rechnet die linke obere Ecke eines Rechtecks der Oberflaeche um.
void DisplayOrientation_PpaPos(int x, int y, int w, int h, int* ppaX, int* ppaY);

// Messwert des Lagesensors (Beschleunigung oder Drehrate) so drehen, als stuende das
// Geraet normal. Alle Auswertungen und Kalibrierungen rechnen in dieser Lage.
void DisplayOrientation_ImuToScreen(float* x, float* y);
