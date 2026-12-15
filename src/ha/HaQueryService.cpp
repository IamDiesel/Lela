#include "HaQueryService.h"
#include "HaWebsocketLogic.h"
#include "HaPsramAllocator.h"
#include <freertos/FreeRTOS.h>
#include <freertos/semphr.h>
#include <time.h>

namespace {

constexpr size_t   MAX_PENDING_SLOTS  = 24;
constexpr size_t   MAX_PAYLOAD_BYTES  = 512UL * 1024UL;
constexpr uint32_t REQUEST_TIMEOUT_MS = 15000;

struct QuerySlot {
    uint32_t id = 0;
    bool isSubscription = false;
    uint32_t sentAt = 0;
    HaQueryService::Callback cb;
};

struct DeliveryItem {
    uint32_t id = 0;
    bool ok = false;
    bool removeSlot = true;
    String payload;
};

SemaphoreHandle_t s_mutex = nullptr;
std::vector<QuerySlot> s_slots;
std::vector<DeliveryItem> s_inbox;

void formatUtcIso(time_t t, char* out, size_t len) {
    struct tm tmUtc;
    gmtime_r(&t, &tmUtc);
    snprintf(out, len, "%04d-%02d-%02dT%02d:%02d:%02dZ",
             tmUtc.tm_year + 1900, tmUtc.tm_mon + 1, tmUtc.tm_mday,
             tmUtc.tm_hour, tmUtc.tm_min, tmUtc.tm_sec);
}

void cleanupExpiredLocked() {
    const uint32_t now = millis();
    for (auto it = s_slots.begin(); it != s_slots.end();) {
        if (!it->isSubscription && (int32_t)(now - it->sentAt) > (int32_t)REQUEST_TIMEOUT_MS) {
            DeliveryItem d;
            d.id = it->id;
            d.ok = false;
            d.removeSlot = false;
            s_inbox.push_back(std::move(d));
            it = s_slots.erase(it);
        } else {
            ++it;
        }
    }
}

} // namespace

void HaQueryService::Init() {
    if (!s_mutex) s_mutex = xSemaphoreCreateMutex();
}

void HaQueryService::OnAuthenticated() {
    // Bestehende One-Shot-Slots verwerfen; Widgets fragen nach Reconnect bei Bedarf neu an.
    OnDisconnected();
}

void HaQueryService::OnDisconnected() {
    if (!s_mutex) return;
    if (xSemaphoreTake(s_mutex, pdMS_TO_TICKS(100)) != pdTRUE) return;
    s_slots.clear();
    s_inbox.clear();
    xSemaphoreGive(s_mutex);
}

bool HaQueryService::HandleMessage(const String& type, uint32_t id, bool success, const String& payload) {
    if (id == 0 || !s_mutex) return false;
    if (type != "result" && type != "event") return false;

    if (xSemaphoreTake(s_mutex, pdMS_TO_TICKS(100)) != pdTRUE) return false;

    bool owned = false;
    bool isSub = false;
    for (const auto& s : s_slots) {
        if (s.id == id) {
            owned = true;
            isSub = s.isSubscription;
            break;
        }
    }

    if (owned) {
        if (type == "result" && isSub) {
            // Bei Subscriptions: nur Fehler sofort melden; OK wird per nachfolgendem "event" geliefert.
            if (!success) {
                DeliveryItem d;
                d.id = id;
                d.ok = false;
                d.removeSlot = true;
                s_inbox.push_back(std::move(d));
            }
        } else {
            DeliveryItem d;
            d.id = id;
            d.ok = success && payload.length() <= MAX_PAYLOAD_BYTES;
            d.removeSlot = !isSub;
            if (d.ok) d.payload = payload;
            s_inbox.push_back(std::move(d));
        }
    }

    xSemaphoreGive(s_mutex);
    return owned;
}

void HaQueryService::ProcessPending() {
    if (!s_mutex) return;

    struct Dispatch {
        Callback cb;
        bool ok;
        String payload;
    };
    std::vector<Dispatch> todo;

    if (xSemaphoreTake(s_mutex, 0) != pdTRUE) return;
    cleanupExpiredLocked();

    for (auto& d : s_inbox) {
        for (auto it = s_slots.begin(); it != s_slots.end(); ++it) {
            if (it->id == d.id) {
                if (it->cb) todo.push_back({it->cb, d.ok, std::move(d.payload)});
                if (d.removeSlot) s_slots.erase(it);
                break;
            }
        }
    }
    s_inbox.clear();
    xSemaphoreGive(s_mutex);

    // Callbacks bewusst ausserhalb des Mutex ausfuehren (Widget-Code darf Cancel() rufen).
    for (auto& item : todo) {
        if (item.cb) item.cb(item.ok, item.payload);
    }
}

uint32_t HaQueryService::Request(JsonDocument& reqDoc, Callback cb) {
    Init();
    if (!HaWebsocketLogic_IsConnected() || !s_mutex) return 0;

    if (xSemaphoreTake(s_mutex, pdMS_TO_TICKS(100)) != pdTRUE) return 0;
    cleanupExpiredLocked();
    if (s_slots.size() >= MAX_PENDING_SLOTS) {
        xSemaphoreGive(s_mutex);
        return 0;
    }

    QuerySlot slot;
    slot.isSubscription = false;
    slot.sentAt = millis();
    slot.cb = cb;

    // Slot mit vorlaeufiger ID eintragen? Nein: Senden und danach id zuweisen waere racig,
    // also innerhalb derselben Reihenfolge: s_mutex + SendRequest.
    volatile uint32_t assignedId = 0;
    const uint32_t id = HaWebsocketLogic_SendRequest(reqDoc, &assignedId);
    if (id != 0) {
        slot.id = id;
        s_slots.push_back(std::move(slot));
    }
    xSemaphoreGive(s_mutex);
    return id;
}

uint32_t HaQueryService::SubscribeTemplate(const String& templateStr, Callback cb) {
    Init();
    if (!HaWebsocketLogic_IsConnected() || !s_mutex || templateStr.length() == 0) return 0;

    JsonDocument doc(HaPsramAlloc());
    doc["type"] = "render_template";
    doc["template"] = templateStr;

    if (xSemaphoreTake(s_mutex, pdMS_TO_TICKS(100)) != pdTRUE) return 0;
    cleanupExpiredLocked();
    if (s_slots.size() >= MAX_PENDING_SLOTS) {
        xSemaphoreGive(s_mutex);
        return 0;
    }

    volatile uint32_t assignedId = 0;
    const uint32_t id = HaWebsocketLogic_SendRequest(doc, &assignedId);
    if (id != 0) {
        QuerySlot slot;
        slot.id = id;
        slot.isSubscription = true;
        slot.sentAt = millis();
        slot.cb = cb;
        s_slots.push_back(std::move(slot));
    }
    xSemaphoreGive(s_mutex);
    return id;
}

void HaQueryService::Cancel(uint32_t id) {
    if (id == 0 || !s_mutex) return;
    if (xSemaphoreTake(s_mutex, pdMS_TO_TICKS(100)) != pdTRUE) return;
    for (auto it = s_slots.begin(); it != s_slots.end(); ++it) {
        if (it->id == id) {
            s_slots.erase(it);
            break;
        }
    }
    for (auto it = s_inbox.begin(); it != s_inbox.end();) {
        if (it->id == id) it = s_inbox.erase(it);
        else ++it;
    }
    xSemaphoreGive(s_mutex);
}

void HaQueryService::Unsubscribe(uint32_t subId) {
    if (subId == 0) return;
    Cancel(subId);
    if (HaWebsocketLogic_IsConnected()) {
        JsonDocument doc(HaPsramAlloc());
        doc["type"] = "unsubscribe_events";
        doc["subscription"] = subId;
        HaWebsocketLogic_SendRequest(doc);
    }
}

void HaQueryService::CancelAll() {
    if (!s_mutex) return;
    std::vector<uint32_t> subsToClose;
    if (xSemaphoreTake(s_mutex, pdMS_TO_TICKS(100)) == pdTRUE) {
        for (const auto& s : s_slots) {
            if (s.isSubscription) subsToClose.push_back(s.id);
        }
        s_slots.clear();
        s_inbox.clear();
        xSemaphoreGive(s_mutex);
    }
    for (uint32_t sid : subsToClose) {
        if (HaWebsocketLogic_IsConnected()) {
            JsonDocument doc(HaPsramAlloc());
            doc["type"] = "unsubscribe_events";
            doc["subscription"] = sid;
            HaWebsocketLogic_SendRequest(doc);
        }
    }
}

uint32_t HaQueryService::FetchWeatherForecast(const String& entityId, const String& forecastType, Callback cb) {
    JsonDocument doc(HaPsramAlloc());
    doc["type"] = "call_service";
    doc["domain"] = "weather";
    doc["service"] = "get_forecasts";
    doc["target"]["entity_id"] = entityId;
    doc["service_data"]["type"] = forecastType;
    doc["return_response"] = true;
    return Request(doc, cb);
}

uint32_t HaQueryService::FetchTodoItems(const String& entityId, const String& status, Callback cb) {
    JsonDocument doc(HaPsramAlloc());
    doc["type"] = "call_service";
    doc["domain"] = "todo";
    doc["service"] = "get_items";
    doc["target"]["entity_id"] = entityId;
    if (status.length() > 0) doc["service_data"]["status"] = status;
    doc["return_response"] = true;
    return Request(doc, cb);
}

uint32_t HaQueryService::FetchCalendarEvents(const String& entityId, const String& startIso, const String& endIso, Callback cb) {
    JsonDocument doc(HaPsramAlloc());
    doc["type"] = "call_service";
    doc["domain"] = "calendar";
    doc["service"] = "get_events";
    doc["target"]["entity_id"] = entityId;
    doc["service_data"]["start_date_time"] = startIso;
    doc["service_data"]["end_date_time"] = endIso;
    doc["return_response"] = true;
    return Request(doc, cb);
}

uint32_t HaQueryService::FetchHistory(const std::vector<String>& entities, int hours, Callback cb) {
    if (entities.empty()) return 0;
    const time_t now = time(nullptr);
    if (now < 1700000000) return 0; // NTP noch nicht bereit

    const time_t start = now - (time_t)hours * 3600;
    char sIso[32], eIso[32];
    formatUtcIso(start, sIso, sizeof(sIso));
    formatUtcIso(now, eIso, sizeof(eIso));

    JsonDocument doc(HaPsramAlloc());
    doc["type"] = "history/history_during_period";
    doc["start_time"] = sIso;
    doc["end_time"] = eIso;
    doc["minimal_response"] = true;
    doc["no_attributes"] = true;
    doc["significant_changes_only"] = true;
    JsonArray arr = doc["entity_ids"].to<JsonArray>();
    for (const auto& id : entities) {
        if (id.indexOf('.') > 0) arr.add(id);
    }
    if (arr.size() == 0) return 0;
    return Request(doc, cb);
}

uint32_t HaQueryService::FetchEnergyPrefs(Callback cb) {
    JsonDocument doc(HaPsramAlloc());
    doc["type"] = "energy/get_prefs";
    return Request(doc, cb);
}

uint32_t HaQueryService::FetchStatistics(const std::vector<String>& statIds, const String& startIso, const String& endIso, const String& period, Callback cb) {
    if (statIds.empty()) return 0;
    JsonDocument doc(HaPsramAlloc());
    doc["type"] = "recorder/statistics_during_period";
    doc["start_time"] = startIso;
    if (endIso.length() > 0) doc["end_time"] = endIso;
    doc["period"] = period;
    JsonArray arr = doc["statistic_ids"].to<JsonArray>();
    for (const auto& id : statIds) {
        if (id.indexOf('.') > 0) arr.add(id);
    }
    if (arr.size() == 0) return 0;
    JsonArray types = doc["types"].to<JsonArray>();
    types.add("change");
    types.add("sum");
    return Request(doc, cb);
}
