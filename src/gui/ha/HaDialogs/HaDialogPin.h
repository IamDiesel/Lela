#pragma once
#include <Arduino.h>
#include <functional>
#include "LVGL_Driver.h"

// ==============================================================================
// HaDialogPin - Gemeinsamer PIN- & Sicherheitsbestaetigungs-Dialog
// ==============================================================================
class HaDialogPin {
public:
    // Zeigt ein modernes 3x4-Ziffernfeld.
    // expectedLocalPin: "" -> jeder eingegebene Code wird direkt an onConfirm uebergeben
    //                         (z. B. HA code_format).
    //                   sonst -> prueft lokal gegen expectedLocalPin und uebergibt "".
    static void showPin(const char* title, const char* subtitle,
                        const String& expectedLocalPin,
                        std::function<void(const String& code)> onConfirm);

    // Bestaetigungsdialog ("Wirklich entriegeln?" / "Update installieren?")
    static void showConfirm(const char* title, const char* message,
                            const char* confirmLabel, uint32_t accentHex,
                            std::function<void()> onConfirm);

    static void hide();
    static bool isActive();
};
