#include "HaLovelaceParser.h"
#include "HaWebsocketLogic.h"
#include "HaConfigLogic.h"
#include "ViewHomeAssistant.h"
#include <ArduinoJson.h>
#include <esp_heap_caps.h>
#include "HaPsramAllocator.h"
#include <functional>
#include "MapTileConfig.h"


void HaLovelaceParser::parseDashboardList(const String& payload) {
    JsonDocument filter(HaPsramAlloc());
    filter["result"] = true;
    JsonDocument doc(HaPsramAlloc());
    if (deserializeJson(doc, payload, DeserializationOption::Filter(filter), DeserializationOption::NestingLimit(200))) {
        pendingImportError = true; importErrorMessage = "Fehler beim Lesen\nder Dashboard-Liste."; return;
    }

    availableDashboardUrls.clear(); availableDashboardTitles.clear();
    availableDashboardTitles.push_back("Standard (Overview)"); availableDashboardUrls.push_back("");

    JsonObject panels = doc["result"];
    for (JsonPair kv : panels) {
        JsonObject panel = kv.value();
        if (String(panel["component_name"] | "") == "lovelace") {
            String url = panel["url_path"].as<String>();
            String title = panel["title"].as<String>();
            if (title.length() == 0) title = url;
            if (url != "lovelace" && url != "") { availableDashboardUrls.push_back(url); availableDashboardTitles.push_back(title); }
        }
    }
    pendingDashboardList = true; 
}

void HaLovelaceParser::parseViewsList(const String& payload) {
    availableViewTitles.clear();
    JsonDocument filter(HaPsramAlloc());
    filter["result"]["views"][0]["title"] = true; filter["result"]["views"][0]["path"] = true; filter["result"]["views"][0]["icon"] = true;
    filter["result"]["result"]["views"][0]["title"] = true; filter["result"]["result"]["views"][0]["path"] = true;
    
    JsonDocument doc(HaPsramAlloc());
    if (!deserializeJson(doc, payload, DeserializationOption::Filter(filter), DeserializationOption::NestingLimit(200))) {
        JsonVariant views = doc["result"]["views"];
        if (views.isNull()) views = doc["result"]["result"]["views"];
        
        if (views.is<JsonArray>()) {
            int idx = 0;
            for (JsonVariant v : views.as<JsonArray>()) {
                String title = v["title"] | "";
                if (title.length() == 0) title = v["path"] | "";
                if (title.length() == 0) title = v["icon"] | "";
                if (title.length() == 0) title = "Tab " + String(idx + 1);
                availableViewTitles.push_back(title); idx++;
            }
        }
    }
    if (availableViewTitles.empty()) availableViewTitles.push_back("Standard-Ansicht");
    pendingViewList = true;
}

void HaLovelaceParser::parseCards(const String& payload, int targetViewIndex, int currentImportTab) {
    int margin = 20, cols = 6, cardW = 160, cardH = 160, i = 0;
    std::vector<String> foundEntities; 

    // Karten (type: map) werden gesammelt und am Ende UNTER den uebrigen
    // Widgets abgelegt: das Raster oben kennt nur mehrspaltige, keine
    // mehrzeiligen Widgets - eine 2 Zeilen hohe Karte wuerde sonst die
    // naechste Zeile ueberdecken.
    std::vector<HAWidgetDef> mapWidgets;

    JsonDocument filter(HaPsramAlloc());
    filter["result"]["views"][0]["cards"] = true; 
    filter["result"]["views"][0]["sections"] = true; 
    filter["result"]["result"]["views"][0]["cards"] = true; 
    filter["result"]["result"]["views"][0]["sections"] = true; 

    JsonDocument viewDoc(HaPsramAlloc());
    DeserializationError viewErr = deserializeJson(viewDoc, payload, DeserializationOption::Filter(filter), DeserializationOption::NestingLimit(200));

    if (viewErr) {
        importErrorMessage = String("JSON Fehler:\n") + viewErr.c_str();
        pendingImportError = true; isImporting = false; return;
    }

    JsonVariant views = viewDoc["result"]["views"];
    if (views.isNull()) views = viewDoc["result"]["result"]["views"];

    if (!views.is<JsonArray>() || targetViewIndex >= views.as<JsonArray>().size()) {
        importErrorMessage = "Keine Karten in\ndieser Ansicht gefunden.";
        pendingImportError = true; isImporting = false; return;
    }

    auto addWidget = [&](String entity, String customName, String customIcon, String ta_dom, String ta_srv, String ta_tgt) {
        if (entity.length() == 0 || entity.indexOf('.') == -1) return;
        if (std::find(foundEntities.begin(), foundEntities.end(), entity) != foundEntities.end()) return;
        foundEntities.push_back(entity);
        
        String widgetType = "light";
        int currentCardW = cardW;
        int currentCardH = cardH;
        int itemsToAdvance = 1;

        if (entity.startsWith("binary_sensor.")) {
            widgetType = "binary_sensor";
        }
        else if (entity.startsWith("weather.")) {
            widgetType = "weather";
            currentCardW = (cardW * 2) + margin;
            currentCardH = (cardH * 2) + margin;
            itemsToAdvance = 2;
        }
        else if (entity.startsWith("sensor.") || entity.startsWith("sun.") || entity.startsWith("person.") || entity.startsWith("device_tracker.")) {
            widgetType = "sensor";
        }
        else if (entity.startsWith("button.") || entity.startsWith("input_button.") || entity.startsWith("script.") || entity.startsWith("automation.") || entity.startsWith("scene.")) {
            widgetType = "action";
        }
        else if (entity.startsWith("media_player.")) {
            widgetType = "media_player";
        }
        else if (entity.startsWith("input_select.") || entity.startsWith("select.")) {
            widgetType = "select";
        }
        else if (entity.startsWith("input_number.") || entity.startsWith("number.")) {
            widgetType = "number";
        }
        else if (entity.startsWith("cover.")) {
            widgetType = "cover";
            currentCardW = (cardW * 2) + margin;
            itemsToAdvance = 2;
        }
        else if (entity.startsWith("climate.")) {
            widgetType = "climate";
            currentCardW = (cardW * 2) + margin;
            itemsToAdvance = 2;
        }
        else if (entity.startsWith("text.") || entity.startsWith("input_text.")) {
            widgetType = "text";
            currentCardW = (cardW * 2) + margin;
            itemsToAdvance = 2;
        }
        else if (entity.startsWith("vacuum.")) {
            widgetType = "vacuum";
            currentCardW = (cardW * 2) + margin;
            itemsToAdvance = 2;
        }
        else if (entity.startsWith("fan.")) {
            widgetType = "fan";
        }
        else if (entity.startsWith("humidifier.")) {
            widgetType = "humidifier";
            currentCardW = (cardW * 2) + margin;
            itemsToAdvance = 2;
        }
        else if (entity.startsWith("water_heater.")) {
            widgetType = "water_heater";
            currentCardW = (cardW * 2) + margin;
            itemsToAdvance = 2;
        }
        else if (entity.startsWith("valve.")) {
            widgetType = "valve";
            currentCardW = (cardW * 2) + margin;
            itemsToAdvance = 2;
        }
        else if (entity.startsWith("lawn_mower.")) {
            widgetType = "lawn_mower";
            currentCardW = (cardW * 2) + margin;
            itemsToAdvance = 2;
        }
        else if (entity.startsWith("siren.")) {
            widgetType = "siren";
        }
        else if (entity.startsWith("remote.")) {
            widgetType = "remote";
        }
        else if (entity.startsWith("update.")) {
            widgetType = "update";
        }
        else if (entity.startsWith("lock.")) {
            widgetType = "lock";
        }
        else if (entity.startsWith("alarm_control_panel.")) {
            widgetType = "alarm_control_panel";
            currentCardW = (cardW * 2) + margin;
            itemsToAdvance = 2;
        }
        else if (entity.startsWith("timer.")) {
            widgetType = "timer";
            currentCardW = (cardW * 2) + margin;
            itemsToAdvance = 2;
        }
        else if (entity.startsWith("date.") || entity.startsWith("time.") || entity.startsWith("datetime.") || entity.startsWith("input_datetime.")) {
            widgetType = "date";
        }
        else if (entity.startsWith("todo.")) {
            widgetType = "todo";
            currentCardW = (cardW * 2) + margin;
            currentCardH = (cardH * 2) + margin;
            itemsToAdvance = 2;
        }
        else if (entity.startsWith("calendar.")) {
            widgetType = "calendar";
            currentCardW = (cardW * 2) + margin;
            currentCardH = (cardH * 2) + margin;
            itemsToAdvance = 2;
        }

        if (customIcon.length() == 0) customIcon = HaWebsocketLogic_GetCachedIcon(entity);
        if (customName.length() == 0) customName = HaWebsocketLogic_GetEntityName(entity);
        
        HAWidgetDef wDef;
        wDef.entity_id = entity; wDef.type = widgetType;
        wDef.x = margin + (i % cols) * (cardW + margin); wDef.y = margin + (i / cols) * (cardH + margin);
        wDef.name = customName; wDef.mdi_icon = customIcon; wDef.w = currentCardW; wDef.h = currentCardH;
        wDef.icon_align = LV_ALIGN_TOP_MID; wDef.text_align = LV_ALIGN_BOTTOM_MID;
        
        wDef.tap_action_domain = ta_dom;
        wDef.tap_action_service = ta_srv;
        wDef.tap_action_target = ta_tgt;

        // Optionen und Grenzen beim Import fest ins Widget uebernehmen (Entitaetsliste bzw. Live-Cache)
        // --- ANPASSUNG: Limits und Optionen auch fuer climate einbacken ---
        if (widgetType == "select" || widgetType == "climate") {
            std::vector<String> opts = HaWebsocketLogic_GetGlobalOptions(entity);
            String opt_str = "";
            for (size_t k = 0; k < opts.size(); k++) {
                opt_str += opts[k];
                if (k < opts.size() - 1) opt_str += ",";
            }
            wDef.select_options = opt_str;
        } 
        
        if (widgetType == "number" || widgetType == "climate" || widgetType == "text") {
            wDef.slider_min = HaWebsocketLogic_GetGlobalMin(entity);
            wDef.slider_max = HaWebsocketLogic_GetGlobalMax(entity);
            wDef.slider_step = HaWebsocketLogic_GetGlobalStep(entity);
        }
        // -----------------------------------------------------------------------------
        
        HaConfigLogic::dashboards[currentImportTab].widgets.push_back(wDef); 
        i += itemsToAdvance;
    };

    // HA-Karte (type: map) -> ein Karten-Widget. Ihre Entitaeten werden
    // NICHT zusaetzlich als Einzelwidgets angelegt.
    auto addMapWidget = [&](JsonObject card) {
        HAWidgetDef wDef;
        wDef.type = "map";
        wDef.name = card["title"] | "";
        wDef.w = cardW * 3 + margin * 2;    // 3 Spalten
        wDef.h = cardH * 2 + margin;        // 2 Zeilen

        if (card["entities"].is<JsonArray>()) {
            for (JsonVariant item : card["entities"].as<JsonArray>()) {
                String id = item.is<JsonObject>() ? String(item["entity"] | "") : item.as<String>();
                id.trim();
                if (id.indexOf('.') > 0) wDef.map_entities.push_back(id);
            }
        }

        // default_zoom: Obergrenze beim Einpassen. Ueber MAP_MAX_ZOOM (OSM-Kacheln
        // bis 19) vergroessert die Ansicht die Kacheln, bis MAP_MAX_VIEW_ZOOM.
        int zoom = card["default_zoom"] | 14;
        if (zoom > MAP_MAX_VIEW_ZOOM) zoom = MAP_MAX_VIEW_ZOOM;
        if (zoom < 3) zoom = 3;
        wDef.map_max_zoom = zoom;

        // hours_to_show: Laenge des Weges (Stunden, auch Bruchteile).
        float hours = card["hours_to_show"] | 0.0f;
        if (hours < 0) hours = 0;
        wDef.map_hours = hours;

        static const char* const UNSUPPORTED[] = { "geo_location_sources", "theme_mode", "aspect_ratio" };
        String ignored;
        for (const char* key : UNSUPPORTED) {
            if (!card[key].isNull()) { if (ignored.length()) ignored += ", "; ignored += key; }
        }
        Serial.printf("[HA-Import] Karte '%s': %u Entitaeten, Zoom bis %d, Weg %.2f h%s%s\n",
                      wDef.name.c_str(), (unsigned)wDef.map_entities.size(), zoom, (double)hours,
                      ignored.length() ? " | nicht unterstuetzt: " : "", ignored.c_str());
        mapWidgets.push_back(wDef);
    };

    std::function<void(JsonVariant)> extractCards = [&](JsonVariant node) {
        if (node.is<JsonObject>()) {
            JsonObject obj = node.as<JsonObject>();

            const String cType = String(obj["type"] | "");

            if (cType == "map") {
                addMapWidget(obj);
                return;
            }
            if (cType == "markdown") {
                HAWidgetDef wDef;
                wDef.type = "markdown";
                wDef.name = obj["title"] | "";
                wDef.markdown_text = obj["content"] | "";
                wDef.w = cardW * 2 + margin;
                wDef.h = cardH * 2 + margin;
                mapWidgets.push_back(wDef);
                return;
            }
            if (cType == "history-graph") {
                HAWidgetDef wDef;
                wDef.type = "history_graph";
                wDef.name = obj["title"] | "";
                wDef.history_hours = obj["hours_to_show"] | 24;
                wDef.w = cardW * 3 + margin * 2;
                wDef.h = cardH * 2 + margin;
                if (obj["entities"].is<JsonArray>()) {
                    for (JsonVariant item : obj["entities"].as<JsonArray>()) {
                        String id = item.is<JsonObject>() ? String(item["entity"] | "") : item.as<String>();
                        id.trim();
                        if (id.indexOf('.') > 0) {
                            if (wDef.entity_id.length() == 0) wDef.entity_id = id;
                            else wDef.extra_entities.push_back(id);
                        }
                    }
                }
                mapWidgets.push_back(wDef);
                return;
            }
            if (cType == "calendar") {
                HAWidgetDef wDef;
                wDef.type = "calendar";
                wDef.name = obj["title"] | "";
                wDef.w = cardW * 2 + margin;
                wDef.h = cardH * 2 + margin;
                if (obj["entities"].is<JsonArray>()) {
                    for (JsonVariant item : obj["entities"].as<JsonArray>()) {
                        String id = item.is<JsonObject>() ? String(item["entity"] | "") : item.as<String>();
                        id.trim();
                        if (id.indexOf('.') > 0) {
                            if (wDef.entity_id.length() == 0) wDef.entity_id = id;
                            else wDef.extra_entities.push_back(id);
                        }
                    }
                }
                mapWidgets.push_back(wDef);
                return;
            }
            if (cType.startsWith("energy-")) {
                HAWidgetDef wDef;
                wDef.type = "energy";
                wDef.name = obj["title"] | "Energie";
                wDef.w = cardW * 2 + margin;
                wDef.h = cardH * 2 + margin;
                mapWidgets.push_back(wDef);
                return;
            }
            if (cType.indexOf("power-flow") != -1) {
                HAWidgetDef wDef;
                wDef.type = "power_flow";
                wDef.name = obj["title"] | "Leistungsfluss";
                wDef.w = cardW * 2 + margin;
                wDef.h = cardH * 2 + margin;
                mapWidgets.push_back(wDef);
                return;
            }
            if (cType == "weather-forecast" || cType == "todo-list") {
                String e = obj["entity"] | "";
                if (e.length() > 0) addWidget(e, obj["name"] | "", obj["icon"] | "", "", "", "");
                return;
            }

            if (obj["entities"].is<JsonArray>()) {
                for (JsonVariant item : obj["entities"].as<JsonArray>()) {
                    if (item.is<JsonObject>()) {
                        JsonObject itemObj = item.as<JsonObject>();
                        addWidget(itemObj["entity"] | "", itemObj["name"] | "", itemObj["icon"] | "", "", "", "");
                    } else { 
                        addWidget(item.as<String>(), "", "", "", "", ""); 
                    }
                }
            }

            String entityId = obj["entity"] | "";
            if (entityId.length() == 0) entityId = obj["vacuum"] | "";
            if (entityId.length() == 0) entityId = obj["camera_image"] | "";
            
            if (entityId.length() > 0) {
                String cName = obj["name"] | ""; String cIcon = obj["icon"] | "";
                String ta_dom = ""; String ta_srv = ""; String ta_tgt = "";
                
                if (obj["tap_action"].is<JsonObject>()) {
                    JsonObject tap = obj["tap_action"].as<JsonObject>();
                    String action = tap["action"] | "";
                    if (action == "call-service" || action == "perform-action") {
                        String serviceFull = tap["service"] | "";
                        if (serviceFull.length() == 0) serviceFull = tap["perform_action"] | "";
                        
                        if (serviceFull.length() > 0) {
                            int dot = serviceFull.indexOf('.');
                            if (dot != -1) {
                                ta_dom = serviceFull.substring(0, dot);
                                ta_srv = serviceFull.substring(dot + 1);
                            }
                        }
                        
                        if (tap["target"]["entity_id"].is<String>()) ta_tgt = tap["target"]["entity_id"].as<String>();
                        else if (tap["data"]["entity_id"].is<String>()) ta_tgt = tap["data"]["entity_id"].as<String>();
                        else if (tap["service_data"]["entity_id"].is<String>()) ta_tgt = tap["service_data"]["entity_id"].as<String>();
                    }
                }
                
                addWidget(entityId, cName, cIcon, ta_dom, ta_srv, ta_tgt);
            }

            if (obj["cards"].is<JsonArray>()) {
                for (JsonVariant card : obj["cards"].as<JsonArray>()) extractCards(card);
            }
            if (obj["sections"].is<JsonArray>()) {
                for (JsonVariant sec : obj["sections"].as<JsonArray>()) extractCards(sec);
            }
        } 
        else if (node.is<JsonArray>()) {
            for (JsonVariant child : node.as<JsonArray>()) extractCards(child);
        }
    };

    JsonArray viewsArray = views.as<JsonArray>();
    extractCards(viewsArray[targetViewIndex]);

    // Karten unter das Raster: erste freie Zeile nach den Einzelwidgets.
    if (!mapWidgets.empty()) {
        const int rows = (i + cols - 1) / cols;
        int y = margin + rows * (cardH + margin);
        for (HAWidgetDef& m : mapWidgets) {
            m.x = margin;
            m.y = y;
            y += m.h + margin;
            HaConfigLogic::dashboards[currentImportTab].widgets.push_back(m);
        }
    }

    if (i == 0 && mapWidgets.empty()) {
        importErrorMessage = "Es wurden keine\nunterstuetzten Entitaeten\ngefunden.";
        pendingImportError = true;
    } else { 
        HaConfigLogic::Save(); 
        HaWebsocketLogic_UpdateTrackedEntities(); 
        ViewHomeAssistant::pendingHaReload = true; 
    }
    isImporting = false;
}