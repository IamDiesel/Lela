#pragma once
// ==============================================================================
// Tab5Keyboard - I2C-Treiber fuer M5Stack Tab5 70-Tasten-Tastatur (A164, 0x6D)
// ==============================================================================
// Bus: Wire1 (SDA GPIO 0, SCL GPIO 1, INT GPIO 50) - getrennt von M5.In_I2C!
// Im HID-Modus liefert Register 0x30 jeweils 2 Bytes (Modifier-Maske, HID-Key).
// ==============================================================================

#include <Arduino.h>
#include <lvgl.h>

typedef bool (*Tab5KeyRemoteCb)(uint8_t mod, uint8_t hidKey, const char* text);

void Tab5Keyboard_Init();
void Tab5Keyboard_Update();

bool Tab5Keyboard_IsConnected();
bool Tab5Keyboard_GetHideOsk();
void Tab5Keyboard_SetHideOsk(bool on);
bool Tab5Keyboard_ShouldHideOsk();

void Tab5Keyboard_SetFocusedTextarea(lv_obj_t* ta);
bool Tab5Keyboard_HasFocusedTextarea();
void Tab5Keyboard_SetRemoteCallback(Tab5KeyRemoteCb cb);
