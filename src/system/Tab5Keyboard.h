#pragma once
// ==============================================================================
// Tab5Keyboard - I2C-Treiber fuer M5Stack Tab5 70-Tasten-Tastatur (A164, 0x6D)
// ==============================================================================
// Bus: Wire1 (SDA GPIO 0, SCL GPIO 1, INT GPIO 50) - getrennt von M5.In_I2C!
// Zwei Betriebsarten der Tastatur:
//   HID (Text, Vorgabe):  Register 0x30, je 2 Bytes (Modifier-Maske, HID-Key). Das
//                         Loslassen kommt ohne Angabe der Taste - fuer Text genuegt das.
//   Normal (Spiele):      Register 0x20, je 1 Byte (gedrueckt, Zeile, Spalte). Damit ist
//                         fuer jede Taste bekannt, ob sie gehalten wird, auch mehrere zugleich.
// ==============================================================================

#include <Arduino.h>
#include <lvgl.h>
#include "DebugFlags.h"

typedef bool (*Tab5KeyRemoteCb)(uint8_t mod, uint8_t hidKey, const char* text);

void Tab5Keyboard_Init();
void Tab5Keyboard_Update();

bool Tab5Keyboard_IsConnected();

// Tastatur benutzen? Aus: Tasten werden ignoriert, die Tastenbeleuchtung ist aus.
bool Tab5Keyboard_GetEnabled();
void Tab5Keyboard_SetEnabled(bool on);
void Tab5Keyboard_SetOverride(bool on);   // ein Spiel ueberstimmt die Einstellung, ungespeichert
void Tab5Keyboard_ClearOverride();

// Spielbetrieb: Tab5Keyboard_IsDown() kennt gehaltene Tasten (HID-Codes). Der Remote-
// Callback bekommt weiterhin jeden Tastendruck, dann ohne Modifier.
void Tab5Keyboard_SetGameMode(bool on);
bool Tab5Keyboard_IsDown(uint8_t hidKey);

#if DIAG_TEST_TOOLS
// Taste per USB-Fernsteuerung druecken oder loslassen (nur im Spielbetrieb).
void Tab5Keyboard_InjectGameKey(uint8_t hidKey, bool down);
#endif

bool Tab5Keyboard_GetHideOsk();
void Tab5Keyboard_SetHideOsk(bool on);
bool Tab5Keyboard_ShouldHideOsk();

void Tab5Keyboard_SetFocusedTextarea(lv_obj_t* ta);
bool Tab5Keyboard_HasFocusedTextarea();
void Tab5Keyboard_SetRemoteCallback(Tab5KeyRemoteCb cb);
