#pragma once

void WebSetupLogic_Init();
void WebSetupLogic_Update();

// Beendet ein laufendes oder angefordertes Web-Setup ohne Neustart: Webserver
// und DNS aus, im eigenen Setup-WLAN zurueck ins Heimnetz.
void WebSetupLogic_RequestStop();

// HA Web-Konfigurator bei Bedarf im Heimnetz unter http://<ip>/ha_editor starten
// (nach Neustart standardmaessig aus, automatisches Ende nach Inaktivitaet).
bool WebSetupLogic_IsEditorEnabled();
void WebSetupLogic_SetEditorEnabled(bool on);

// Spiele-Manager im Heimnetz unter http://<ip>/games starten (aus bei Neustart)
bool WebSetupLogic_IsGamesServerEnabled();
void WebSetupLogic_SetGamesServerEnabled(bool on);

// Verlaengert das Setup-Inaktivitaetsfenster bei laufenden API-Aufrufen.
void WebSetupLogic_TouchActivity();
