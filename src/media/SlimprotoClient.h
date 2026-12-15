#pragma once
// ==============================================================================
// SlimprotoClient - WLAN-Lautsprecher fuer Music Assistant & Spotify Connect
// ==============================================================================
// Verbindet sich ueber Slimproto (UDP Discovery + TCP Port 3483) mit einem
// Music-Assistant- oder Lyrion-Server und streamt PCM/WAV oder AAC auf die
// AudioStreamLogic-Musiksenke (mit Vorrang fuer Babyphone/PTT/Alarme).
// ==============================================================================

#include <Arduino.h>

enum class SlimState : uint8_t {
    Off = 0,
    Searching,
    Connected,
    Playing,
    Paused,
    Preempted,
};

void Slimproto_Init();

bool Slimproto_IsEnabled();
void Slimproto_SetEnabled(bool on);

String Slimproto_GetPlayerName();
void   Slimproto_SetPlayerName(const String& name);

String Slimproto_GetServerIp();
void   Slimproto_SetServerIp(const String& ip);

SlimState Slimproto_GetState();
String    Slimproto_GetConnectedServer();
void      Slimproto_StopPlayback();
