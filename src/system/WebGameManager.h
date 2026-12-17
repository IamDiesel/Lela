#pragma once

// Registriert den WLAN-Spielemanager (/games sowie /api/games/list, /file, /upload, /delete)
// auf dem globalen WebServer (`server`).
void WebGameManager_RegisterRoutes();
