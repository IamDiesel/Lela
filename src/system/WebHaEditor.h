#pragma once

// Registriert den visuellen HA Web-Konfigurator (/ha_editor) und die
// zugehoerige REST-API (/api/ha/config, /api/ha/entities, /api/ha/appearance)
// auf dem globalen WebServer (`server`).
void WebHaEditor_RegisterRoutes();
