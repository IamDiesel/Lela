#pragma once
#include <Arduino.h>
#include "AirMouseEngine.h"

// ==============================================================================
// RemoteBgService - Hintergrund-AirMouse & HW-Tastatur (z.B. waehrend Video)
// ==============================================================================
// Verwaltet die gemeinsame AirMouseEngine und leitet bei aktivem Zustand
// Lagesensor-Mausbewegungen, Back-Tap-Klicks sowie A164-Tasten direkt an das
// gewaehlte LelaRemote-Ziel weiter - auch im Video-Vollbild (vidFSMode).
// ==============================================================================

enum class RemoteBgState : uint8_t {
    Off    = 0,
    Active = 1,
    Paused = 2,
};

void            RemoteBg_Init();
void            RemoteBg_Update();
void            RemoteBg_AttachKeyboard();
void            RemoteBg_OnDialogClosed();
void            RemoteBg_OnScreenOff();

AirMouseEngine& RemoteBg_Engine();

RemoteBgState   RemoteBg_GetState();
bool            RemoteBg_IsSuspended();
void            RemoteBg_Start();
void            RemoteBg_Pause();
void            RemoteBg_Resume();
void            RemoteBg_Stop();
void            RemoteBg_TogglePause();

uint8_t         RemoteBg_GetTarget();
void            RemoteBg_SetTarget(uint8_t idx);
String          RemoteBg_TargetLabel();

bool            RemoteBg_GetSilentTap();
void            RemoteBg_SetSilentTap(bool silent);
