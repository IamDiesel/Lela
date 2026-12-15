#pragma once
#include <Arduino.h>
#include <ArduinoJson.h>
#include <functional>
#include <vector>

// ==============================================================================
// HaQueryService - On-Demand WebSocket-Abfragen & Template-Abos (loopTask-sicher)
// ==============================================================================
// Sendet einmalige HA-Anfragen (Weather Forecast, To-Do, Kalender, History,
// Energie-Praeferenzen/Statistiken) oder Jinja2-Template-Abos (Markdown) ueber
// HaWebsocketLogic_SendRequest().
// Antworten treffen im HA_WS_Task ein, werden per Mutex ins Postfach gelegt und
// erst in ProcessPending() im loopTask an den Callback zugestellt.
// Jedes Widget muss seine offenen IDs im Destruktor per Cancel()/Unsubscribe()
// abmelden, damit beim Screen-Wechsel kein dangling Callback laeuft.
// ==============================================================================
class HaQueryService {
public:
    using Callback = std::function<void(bool ok, const String& payload)>;

    static void Init();
    static void OnAuthenticated();
    static void OnDisconnected();

    // Im HA_WS_Task aufgerufen (onMessageCallback). true = Nachricht uebernommen.
    static bool HandleMessage(const String& type, uint32_t id, bool success, const String& payload);

    // Im loopTask aufgerufen (HaWebsocketLogic_ProcessPendingResponses).
    static void ProcessPending();

    // Generische Anfrage (setzt id automatisch; gibt Request-ID oder 0 zurueck).
    static uint32_t Request(JsonDocument& reqDoc, Callback cb);

    // Abonniert ein Jinja2-Template via render_template. Liefert Subscription-ID (>0) oder 0.
    static uint32_t SubscribeTemplate(const String& templateStr, Callback cb);

    static void Cancel(uint32_t id);
    static void Unsubscribe(uint32_t subId);
    static void CancelAll();

    // --- Komfort-Helfer fuer HA-Dienste ---
    static uint32_t FetchWeatherForecast(const String& entityId, const String& forecastType, Callback cb);
    static uint32_t FetchTodoItems(const String& entityId, const String& status, Callback cb);
    static uint32_t FetchCalendarEvents(const String& entityId, const String& startIso, const String& endIso, Callback cb);
    static uint32_t FetchHistory(const std::vector<String>& entities, int hours, Callback cb);
    static uint32_t FetchEnergyPrefs(Callback cb);
    static uint32_t FetchStatistics(const std::vector<String>& statIds, const String& startIso, const String& endIso, const String& period, Callback cb);
};
