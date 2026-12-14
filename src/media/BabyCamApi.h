#pragma once
#include <Arduino.h>

// ==============================================================================
// BabyCamApi - Steuerung der Kamera-App (Endpunkte nach api_RE.md)
// ==============================================================================
// Alle Setter und Toggles kehren sofort zurueck; ausgefuehrt wird im
// Hintergrundtask. Nur die beiden Audio-Umschaltbefehle sind synchron.
// ==============================================================================

extern volatile bool isBabyApiActive;

void BabyCamApi_Init();

// Uebernimmt Port (0 = aus) und Token fuer den BabyCam-Starter thread-sicher
// fuer den Hintergrundtask (aufrufen nach Aenderung in den Einstellungen).
void BabyCamApi_SetStarterConfig(int port, const char* token);

// Uebernimmt die zuletzt abgefragten Kameradaten (Status, Aufloesungen) in die
// von der Oberflaeche gelesenen Strings. MUSS aus der Hauptschleife gerufen
// werden - der Hintergrundtask darf diese String-Objekte nicht anfassen
// (V-05, siehe src/doc/video_refactoring.md 2.18).
void BabyCamApi_Update();

// true, sobald die Kamerasitzung steht (erster Heartbeat abgesetzt). Erst dann
// werden Kommandos sicher zugestellt: ohne Sitzung verwirft der API-Task die
// Warteschlange.
bool BabyCamApi_IsSessionReady();

// true, sobald zusaetzlich eine Statusantwort AUS DER LAUFENDEN Sitzung
// uebernommen ist. Erst dann sind currentCamRes und die Aufloesungsliste
// verlaesslich (die Kamera-App kann zwischen zwei Sitzungen neu gestartet sein
// und ihre Standardaufloesung haben). Nur aus der Hauptschleife.
bool BabyCamApi_HasSessionStatus();

// --- Video- und Performance-Einstellungen ---
void BabyCamApi_SetQuality(int qual);        // 0..100
void BabyCamApi_SetSpeed(int speed);         // 0 = max fps, 100 = Eco
void BabyCamApi_SetZoom(int zoom);           // 0..100
void BabyCamApi_SetExposure(int percent);    // 0..100
// Setzt die Aufloesung ohne Pruefung. Welche Aufloesung die Kamera kann und
// welche angefordert wird, entscheidet der BabyService (Abgleich mit der Liste).
void BabyCamApi_SetResolution(int w, int h);

// --- Kamera- und Licht-Toggles ---
void BabyCamApi_ToggleFlash();
void BabyCamApi_ToggleScrFlash();
void BabyCamApi_ToggleLense();
void BabyCamApi_ToggleScreen();
void BabyCamApi_ToggleCamera();
void BabyCamApi_RecordVideo();
void BabyCamApi_PowerOff();

// --- Audio (synchron, nur aus dem Audio-Task aufrufen) ---
void BabyCamApi_SetBabyAudio(bool play);
void BabyCamApi_SetParentAudio(bool play);
