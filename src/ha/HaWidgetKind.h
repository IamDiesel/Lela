#pragma once
// ==============================================================================
// HaWidgetKind - Widget-Typen als Aufzaehlung
// ==============================================================================

#include <Arduino.h>

enum class HaWidgetKind : uint8_t {
    Light,         // "light"               Schaltkachel (Licht, Schalter, ...); auch Rueckfall
    Action,        // "action"              Taste (button, script, scene, ...)
    Sensor,        // "sensor"              Anzeige, optional mit Look/Diagramm
    MediaPlayer,   // "media_player"
    MediaItem,     // "media_item"          Favorit aus dem Medien-Browser
    Vacuum,        // "vacuum"
    Cover,         // "cover"
    Climate,       // "climate"
    Text,          // "text"
    Select,        // "select"
    Number,        // "number"
    Folder,        // "folder"              Container mit bedingt sichtbaren Kindern
    Map,           // "map"                 Karte mit Trackern
    // --- Neue Widget-Typen (Welle 1-4) ---
    BinarySensor,  // "binary_sensor"
    Fan,           // "fan"
    Humidifier,    // "humidifier"
    WaterHeater,   // "water_heater"
    Valve,         // "valve"
    LawnMower,     // "lawn_mower"
    Siren,         // "siren"
    Remote,        // "remote"
    Update,        // "update"
    Lock,          // "lock"
    Alarm,         // "alarm_control_panel"
    Timer,         // "timer"
    DateTime,      // "date" (date, time, datetime, input_datetime)
    Todo,          // "todo"
    Weather,       // "weather"
    Calendar,      // "calendar"
    Markdown,      // "markdown"
    HistoryGraph,  // "history_graph"
    PowerFlow,     // "power_flow"
    Energy,        // "energy"
    RemotePad,     // "remote_pad"
    Unknown        // alles andere (wird als Light-Widget dargestellt)
};

inline HaWidgetKind HaWidgetKindFromString(const String& type) {
    if (type == "light")               return HaWidgetKind::Light;
    if (type == "action")              return HaWidgetKind::Action;
    if (type == "sensor")              return HaWidgetKind::Sensor;
    if (type == "media_player")        return HaWidgetKind::MediaPlayer;
    if (type == "media_item")          return HaWidgetKind::MediaItem;
    if (type == "vacuum")              return HaWidgetKind::Vacuum;
    if (type == "cover")               return HaWidgetKind::Cover;
    if (type == "climate")             return HaWidgetKind::Climate;
    if (type == "text")                return HaWidgetKind::Text;
    if (type == "select")              return HaWidgetKind::Select;
    if (type == "number")              return HaWidgetKind::Number;
    if (type == "folder")              return HaWidgetKind::Folder;
    if (type == "map")                 return HaWidgetKind::Map;
    if (type == "binary_sensor")       return HaWidgetKind::BinarySensor;
    if (type == "fan")                 return HaWidgetKind::Fan;
    if (type == "humidifier")          return HaWidgetKind::Humidifier;
    if (type == "water_heater")        return HaWidgetKind::WaterHeater;
    if (type == "valve")               return HaWidgetKind::Valve;
    if (type == "lawn_mower")          return HaWidgetKind::LawnMower;
    if (type == "siren")               return HaWidgetKind::Siren;
    if (type == "remote")              return HaWidgetKind::Remote;
    if (type == "update")              return HaWidgetKind::Update;
    if (type == "lock")                return HaWidgetKind::Lock;
    if (type == "alarm_control_panel") return HaWidgetKind::Alarm;
    if (type == "timer")               return HaWidgetKind::Timer;
    if (type == "date" || type == "time" || type == "datetime" || type == "input_datetime")
                                       return HaWidgetKind::DateTime;
    if (type == "todo")                return HaWidgetKind::Todo;
    if (type == "weather")             return HaWidgetKind::Weather;
    if (type == "calendar")            return HaWidgetKind::Calendar;
    if (type == "markdown")            return HaWidgetKind::Markdown;
    if (type == "history_graph")       return HaWidgetKind::HistoryGraph;
    if (type == "power_flow")          return HaWidgetKind::PowerFlow;
    if (type == "energy")              return HaWidgetKind::Energy;
    if (type == "remote_pad")          return HaWidgetKind::RemotePad;
    return HaWidgetKind::Unknown;
}
