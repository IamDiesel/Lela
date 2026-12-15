#pragma once
// ==============================================================================
// HaTheme - 3-Ebenen-Farb- und Designsystem der HA-App (dunkel / hell)
// ==============================================================================
// Ebene 1: Theme-Stil (ClassicTile, SoftPill, VividJewel, NordicFlat, PanelPro,
//          WarmBento) - Form, Radius, Rahmen, Icon-Disc, Aktiv-Tint, Buttons.
// Ebene 2: Standard-Farbpalette (8 Paletten x 7 Rollen) fuer alle Widget-Typen.
// Ebene 3: Individuelle Widget-Farben (`color_on` / `color_off`) uebersteuern
//          bei Bedarf nur das jeweilige Widget (inkl. color_adapt).
// ==============================================================================

#include <lvgl.h>
#include <stddef.h>
#include <stdint.h>

enum class HaThemeStyle : uint8_t {
    ClassicTile = 0,
    SoftPill,
    VividJewel,
    NordicFlat,
    PanelPro,
    WarmBento,
    Count
};

enum class HaColorPalette : uint8_t {
    Modern = 0,
    CozyHome,
    Vibrant,
    NordicSoft,
    Ocean,
    Sunset,
    Signal,
    Graphite,
    Count
};

enum class HaColorRole : uint8_t {
    Light = 0,
    Sensor,
    Heat,
    Cool,
    Ok,
    Action,
    Alert,
    Neutral
};

struct HaThemeSpec {
    uint8_t radius;             // Eckenradius der Kachel
    uint8_t btnRadius;          // Button-Radius (99 = Pille)
    uint8_t discRadius;         // Icon-Disc Radius (99 = Kreis)
    uint8_t borderWidth;        // Rahmenbreite in px
    uint8_t activeTintPct;      // Anteil Akzentfarbe in aktiver Kachel (0..40)
    uint8_t activeBorderMixPct; // Anteil Akzentfarbe im aktiven Rahmen (0..80)
    uint8_t leftStripePx;       // Linker Akzentstreifen bei Aktiv (0 = aus)
    uint8_t shadowWidth;        // Dezenter Kartenschatten (0 = aus)
};

namespace HaTheme {
    // Laedt NVS ("haAutoCol", "haStyle", "haPal"). Nach UiTheme::init().
    void init();

    // Globale Einstellung "Gegenfarben automatisch" (Standard: an).
    bool autoAdapt();
    void setAutoAdapt(bool on);

    // Ebene 1: Kachelstil
    HaThemeStyle style();
    void setStyle(HaThemeStyle s);
    const HaThemeSpec& spec();

    // Ebene 2: Standard-Farbpalette
    HaColorPalette paletteId();
    void setPaletteId(HaColorPalette p);
    // Liefert die Rollenfarbe im aktuellen Schema (dark oder light).
    uint32_t roleColor(HaColorRole role);
    // Liefert die Rollenfarbe als Dunkel-Wert (fuer HAWidget-Fallbacks / Picker).
    uint32_t roleDark(HaColorRole role);

    // Standard-/Systemfarbe (Dunkel-Wert) -> Farbe im aktuellen Schema.
    uint32_t themed(uint32_t darkHex);

    // Nutzerfarbe (Dunkel-Wert). Angepasst nur, wenn global UND fuer dieses
    // Widget erlaubt (widgetAdapt), sonst unveraendert.
    uint32_t user(uint32_t darkHex, bool widgetAdapt);

    // Gegenfarbe fuer das helle Schema, unabhaengig vom aktuellen Modus
    // (fuer die Vorschau im Bearbeiten-Dialog).
    uint32_t lightOf(uint32_t darkHex);

    // Kacheln & Flaechen
    lv_color_t card();                    // Grundflaeche (inaktiv / neutral)
    lv_color_t cardOn(uint32_t accent);   // eingeschaltet; accent = wirksame Symbolfarbe
    lv_color_t cardOff();                 // ausgeschaltet
    lv_color_t cardBorder();
    lv_color_t cardBorderOn(uint32_t accent);
    lv_color_t iconDiscBg(uint32_t accent, bool active = true);
    lv_color_t unavailableCard();

    // Bedienelemente auf Kacheln und in Dialogen
    lv_color_t control();                 // Knopfflaeche (+/-, Auf/Ab, Auswahl)
    lv_color_t track();                   // Regler-Spur, Diagrammraster

    // Grauton (geringe Saettigung)?
    bool isNeutral(uint32_t rgb);
    // Lesbare Schriftfarbe auf einer beliebigen Flaeche: Weiss oder fast Schwarz.
    lv_color_t onColor(uint32_t bgRgb);

    // Farben der Farbwahl (Dunkel-Werte, Reihenfolge = Anzeige).
    const uint32_t* palette(size_t* count);
}
