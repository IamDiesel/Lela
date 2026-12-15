// ==============================================================================
// HaTheme - 3-Ebenen-Farb- und Designsystem der HA-App
// ==============================================================================
#include "HaTheme.h"
#include "UiTheme.h"
#include <Preferences.h>
#include <math.h>

namespace {

struct Pair { uint32_t dark; uint32_t light; };

constexpr Pair PAIRS[] = {
    // --- Palette der Farbwahl (Reihenfolge = Anzeige) ---
    { 0xF44336, 0xC62828 }, { 0xE91E63, 0xAD1457 }, { 0x9C27B0, 0x7B1FA2 }, { 0x673AB7, 0x512DA8 },
    { 0x3F51B5, 0x303F9F }, { 0x2196F3, 0x1565C0 }, { 0x03A9F4, 0x0277BD }, { 0x00BCD4, 0x00838F },
    { 0x009688, 0x00796B }, { 0x4CAF50, 0x2E7D32 }, { 0x8BC34A, 0x558B2F }, { 0xCDDC39, 0x827717 },
    { 0xFFEB3B, 0x8D7A00 }, { 0xFFC107, 0x9A6B00 }, { 0xFF9800, 0xB35C00 }, { 0xFF5722, 0xD84315 },
    { 0x795548, 0x5D4037 }, { 0x9E9E9E, 0x616161 }, { 0x607D8B, 0x455A64 }, { 0xFFFFFF, 0x15171A },
    { 0xAAAAAA, 0x5B616A }, { 0x555555, 0x8A9099 }, { 0x222222, 0xD5D8DD },
    // --- Standardfarben ---
    { 0xFFD700, 0x8F7400 },
    { 0x9B59B6, 0x7D3C98 },
    { 0x00A0FF, 0x0A74C2 },
    { 0x3498DB, 0x1F6FB2 },
    { 0x1ABC9C, 0x117A65 },
    { 0x888888, 0x6B7280 },
    { 0xE74C3C, 0xC0392B },
    { 0x2ECC71, 0x1E8449 },
};
constexpr size_t PALETTE_COUNT = 23;

// ------------------------------------------------------------------------------
// Ebene 1: 6 Theme-Stile (LVGL 8.3 Geometrie- und Flaechen-Tokens)
// ------------------------------------------------------------------------------
constexpr HaThemeSpec THEME_SPECS[(size_t)HaThemeStyle::Count] = {
    // ClassicTile: r=16, btn=10, disc=kreis, border=1, tint=12%, bMix=35%, stripe=0, shadow=6
    { 16, 10, 99, 1, 12, 35, 0,  6 },
    // SoftPill:    r=22, btn=99, disc=kreis, border=1, tint=16%, bMix=38%, stripe=0, shadow=14
    { 22, 99, 99, 1, 16, 38, 0, 14 },
    // VividJewel:  r=18, btn=12, disc=12,    border=1, tint=26%, bMix=60%, stripe=0, shadow=0
    { 18, 12, 12, 1, 26, 60, 0,  0 },
    // NordicFlat:  r=14, btn=8,  disc=10,    border=1, tint=7%,  bMix=25%, stripe=4, shadow=0
    { 14,  8, 10, 1,  7, 25, 4,  0 },
    // PanelPro:    r=16, btn=10, disc=12,    border=2, tint=14%, bMix=75%, stripe=0, shadow=0
    { 16, 10, 12, 2, 14, 75, 0,  0 },
    // WarmBento:   r=24, btn=99, disc=kreis, border=1, tint=14%, bMix=40%, stripe=0, shadow=10
    { 24, 99, 99, 1, 14, 40, 0, 10 },
};

// ------------------------------------------------------------------------------
// Ebene 2: 8 Standard-Farbpaletten (je 7 Rollen + Neutral, Dark/Light)
// ------------------------------------------------------------------------------
struct PaletteSet {
    Pair roles[8]; // Light, Sensor, Heat, Cool, Ok, Action, Alert, Neutral
};

constexpr PaletteSet COLOR_PALETTES[(size_t)HaColorPalette::Count] = {
    // 0: Modern (Klassisch)
    {{
        { 0xFFB300, 0xB4690E }, { 0x03A9F4, 0x0284C7 }, { 0xFF7043, 0xDC4C1E }, { 0x29B6F6, 0x0288D1 },
        { 0x4CAF50, 0x2E7D32 }, { 0xAB47BC, 0x7B1FA2 }, { 0xEF5350, 0xC62828 }, { 0x7A8494, 0x64748B }
    }},
    // 1: CozyHome (Wohnlich Warm)
    {{
        { 0xF3B659, 0xA86714 }, { 0x7BB6A6, 0x2D7A68 }, { 0xE8836B, 0xC04F36 }, { 0x8FBCE6, 0x3B78B2 },
        { 0x8EC07C, 0x3D7A38 }, { 0xC88EC2, 0x8E4B8A }, { 0xE06C75, 0xB8333E }, { 0x9C9286, 0x7B7065 }
    }},
    // 2: Vibrant (Leuchtend)
    {{
        { 0xFFD166, 0xC47F00 }, { 0x0A84FF, 0x0066CC }, { 0xFF6B4A, 0xD93F1C }, { 0x5AC8FA, 0x0077BE },
        { 0x30D158, 0x1E8E3E }, { 0xBF5AF2, 0x892CDC }, { 0xFF453A, 0xC92A2A }, { 0x8E8E93, 0x6E6E73 }
    }},
    // 3: NordicSoft (Nordisch Sanft)
    {{
        { 0xE5C07B, 0x9C7422 }, { 0x6FA3D6, 0x2B6299 }, { 0xD6856C, 0xA84E36 }, { 0x7BB3C9, 0x2F6E85 },
        { 0x78B89A, 0x2E7355 }, { 0xA792D1, 0x6A539C }, { 0xD46A6A, 0xA83232 }, { 0x848B98, 0x6B7280 }
    }},
    // 4: Ocean (Ozean & Smaragd)
    {{
        { 0xF5B742, 0xB4690E }, { 0x0EA5E9, 0x0369A1 }, { 0xF97316, 0xC2410C }, { 0x14B8A6, 0x0F766E },
        { 0x10B981, 0x047857 }, { 0x6366F1, 0x4338CA }, { 0xF43F5E, 0xBE123C }, { 0x8A99B0, 0x5D6C82 }
    }},
    // 5: Sunset (Abendrot)
    {{
        { 0xF6AD55, 0xB75E09 }, { 0xED8936, 0xC05621 }, { 0xF56565, 0xC53030 }, { 0x63B3ED, 0x2B6CB0 },
        { 0x68D391, 0x2F855A }, { 0xD53F8C, 0x97266D }, { 0xFC8181, 0xB91C1C }, { 0x988C84, 0x6E625B }
    }},
    // 6: Signal (Signalkontrast)
    {{
        { 0xFACC15, 0xA16207 }, { 0x22D3EE, 0x0E7490 }, { 0xFB923C, 0xC2410C }, { 0x38BDF8, 0x0369A1 },
        { 0x4ADE80, 0x15803D }, { 0xE879F9, 0xA21CAF }, { 0xFB7185, 0xBE123C }, { 0x9FB0C8, 0x475569 }
    }},
    // 7: Graphite (Graphit Akzent)
    {{
        { 0xE2E8F0, 0x334155 }, { 0x60A5FA, 0x2563EB }, { 0xF59E0B, 0xB45309 }, { 0x94A3B8, 0x475569 },
        { 0x34D399, 0x059669 }, { 0xCBD5E1, 0x475569 }, { 0xF87171, 0xDC2626 }, { 0x64748B, 0x64748B }
    }},
};

bool           s_autoAdapt = true;
HaThemeStyle   s_style     = HaThemeStyle::ClassicTile;
HaColorPalette s_palette   = HaColorPalette::Modern;

// ------------------------------------------------------------------------------
// Rechenhilfen
// ------------------------------------------------------------------------------
float channelLin(uint8_t c8) {
    const float c = c8 / 255.0f;
    return (c <= 0.03928f) ? c / 12.92f : powf((c + 0.055f) / 1.055f, 2.4f);
}

float luminance(uint32_t rgb) {
    return 0.2126f * channelLin((rgb >> 16) & 0xFF)
         + 0.7152f * channelLin((rgb >> 8) & 0xFF)
         + 0.0722f * channelLin(rgb & 0xFF);
}

float contrast(uint32_t a, uint32_t b) {
    float la = luminance(a), lb = luminance(b);
    if (la < lb) { const float t = la; la = lb; lb = t; }
    return (la + 0.05f) / (lb + 0.05f);
}

void toHsl(uint32_t rgb, float& h, float& s, float& l) {
    const float r = ((rgb >> 16) & 0xFF) / 255.0f;
    const float g = ((rgb >> 8) & 0xFF) / 255.0f;
    const float b = (rgb & 0xFF) / 255.0f;
    const float mx = fmaxf(r, fmaxf(g, b)), mn = fminf(r, fminf(g, b));
    l = (mx + mn) / 2.0f;
    if (mx == mn) { h = s = 0.0f; return; }
    const float d = mx - mn;
    s = (l > 0.5f) ? d / (2.0f - mx - mn) : d / (mx + mn);
    if (mx == r)      h = (g - b) / d + (g < b ? 6.0f : 0.0f);
    else if (mx == g) h = (b - r) / d + 2.0f;
    else              h = (r - g) / d + 4.0f;
    h /= 6.0f;
}

float hueToRgb(float p, float q, float t) {
    if (t < 0) t += 1;
    if (t > 1) t -= 1;
    if (t < 1.0f / 6) return p + (q - p) * 6 * t;
    if (t < 0.5f)     return q;
    if (t < 2.0f / 3) return p + (q - p) * (2.0f / 3 - t) * 6;
    return p;
}

uint32_t fromHsl(float h, float s, float l) {
    float r, g, b;
    if (s == 0.0f) {
        r = g = b = l;
    } else {
        const float q = (l < 0.5f) ? l * (1 + s) : l + s - l * s;
        const float p = 2 * l - q;
        r = hueToRgb(p, q, h + 1.0f / 3);
        g = hueToRgb(p, q, h);
        b = hueToRgb(p, q, h - 1.0f / 3);
    }
    auto to8 = [](float v) { return (uint32_t)lroundf(fminf(fmaxf(v, 0.0f), 1.0f) * 255.0f); };
    return (to8(r) << 16) | (to8(g) << 8) | to8(b);
}

uint32_t computeLight(uint32_t dark) {
    float h, s, l;
    toHsl(dark, h, s, l);
    if (s < 0.15f) {
        return fromHsl(h, s, fminf(0.92f, fmaxf(0.08f, 1.0f - l)));
    }
    uint32_t c = dark;
    while (l > 0.05f) {
        c = fromHsl(h, s, l);
        if (contrast(c, 0xFFFFFF) >= 3.2f) break;
        l -= 0.01f;
    }
    return c;
}

} // namespace

namespace HaTheme {

void init() {
    Preferences p;
    p.begin("catmat", true);
    s_autoAdapt = p.getBool("haAutoCol", true);
    uint8_t st  = p.getUChar("haStyle", 0);
    uint8_t pal = p.getUChar("haPal", 0);
    p.end();
    s_style   = (st  < (uint8_t)HaThemeStyle::Count)   ? (HaThemeStyle)st   : HaThemeStyle::ClassicTile;
    s_palette = (pal < (uint8_t)HaColorPalette::Count) ? (HaColorPalette)pal : HaColorPalette::Modern;
}

bool autoAdapt() { return s_autoAdapt; }

void setAutoAdapt(bool on) {
    if (on == s_autoAdapt) return;
    s_autoAdapt = on;
    Preferences p;
    p.begin("catmat", false);
    p.putBool("haAutoCol", on);
    p.end();
}

HaThemeStyle style() { return s_style; }

void setStyle(HaThemeStyle s) {
    if ((uint8_t)s >= (uint8_t)HaThemeStyle::Count) s = HaThemeStyle::ClassicTile;
    if (s == s_style) return;
    s_style = s;
    Preferences p;
    p.begin("catmat", false);
    p.putUChar("haStyle", (uint8_t)s);
    p.end();
}

const HaThemeSpec& spec() {
    return THEME_SPECS[(size_t)s_style];
}

HaColorPalette paletteId() { return s_palette; }

void setPaletteId(HaColorPalette pal) {
    if ((uint8_t)pal >= (uint8_t)HaColorPalette::Count) pal = HaColorPalette::Modern;
    if (pal == s_palette) return;
    s_palette = pal;
    Preferences p;
    p.begin("catmat", false);
    p.putUChar("haPal", (uint8_t)pal);
    p.end();
}

uint32_t roleDark(HaColorRole role) {
    return COLOR_PALETTES[(size_t)s_palette].roles[(size_t)role].dark;
}

uint32_t roleColor(HaColorRole role) {
    const Pair& pr = COLOR_PALETTES[(size_t)s_palette].roles[(size_t)role];
    return UiTheme::isDark() ? pr.dark : pr.light;
}

uint32_t lightOf(uint32_t darkHex) {
    darkHex &= 0xFFFFFF;
    for (const Pair& pr : PAIRS) {
        if (pr.dark == darkHex) return pr.light;
    }
    return computeLight(darkHex);
}

uint32_t themed(uint32_t darkHex) {
    return UiTheme::isDark() ? (darkHex & 0xFFFFFF) : lightOf(darkHex);
}

uint32_t user(uint32_t darkHex, bool widgetAdapt) {
    return (s_autoAdapt && widgetAdapt) ? themed(darkHex) : (darkHex & 0xFFFFFF);
}

lv_color_t card() {
    const bool dark = UiTheme::isDark();
    switch (s_style) {
        case HaThemeStyle::WarmBento:
            return dark ? lv_color_hex(0x211E1B) : lv_color_hex(0xFFFDF9);
        case HaThemeStyle::PanelPro:
            return dark ? lv_color_hex(0x11161F) : lv_color_hex(0xFFFFFF);
        case HaThemeStyle::VividJewel:
            return dark ? lv_color_hex(0x161B24) : lv_color_hex(0xFFFFFF);
        case HaThemeStyle::NordicFlat:
            return dark ? lv_color_hex(0x191B20) : lv_color_hex(0xFFFFFF);
        case HaThemeStyle::SoftPill:
            return dark ? lv_color_hex(0x1C1D22) : lv_color_hex(0xFFFFFF);
        case HaThemeStyle::ClassicTile:
        default:
            return UiTheme::c().surface;
    }
}

lv_color_t cardOff() {
    if (s_style == HaThemeStyle::ClassicTile) {
        return UiTheme::isDark() ? lv_color_hex(0x141518) : UiTheme::c().surface2;
    }
    return card();
}

lv_color_t cardBorder() {
    const bool dark = UiTheme::isDark();
    switch (s_style) {
        case HaThemeStyle::WarmBento:  return dark ? lv_color_hex(0x322D27) : lv_color_hex(0xE7DFD3);
        case HaThemeStyle::PanelPro:   return dark ? lv_color_hex(0x253042) : lv_color_hex(0xC5D0DE);
        case HaThemeStyle::VividJewel: return dark ? lv_color_hex(0x242D3D) : lv_color_hex(0xD6DFEC);
        case HaThemeStyle::NordicFlat: return dark ? lv_color_hex(0x262932) : lv_color_hex(0xE5E7EB);
        case HaThemeStyle::SoftPill:   return dark ? lv_color_hex(0x2A2C34) : lv_color_hex(0xE5E5EA);
        case HaThemeStyle::ClassicTile:
        default:                       return dark ? lv_color_hex(0x2B313B) : lv_color_hex(0xD5D8DD);
    }
}

lv_color_t cardOn(uint32_t accent) {
    const uint8_t pct = spec().activeTintPct;
    const uint8_t mix = (uint8_t)((pct * 255) / 100);
    return lv_color_mix(lv_color_hex(accent & 0xFFFFFF), card(), mix);
}

lv_color_t cardBorderOn(uint32_t accent) {
    const uint8_t pct = spec().activeBorderMixPct;
    const uint8_t mix = (uint8_t)((pct * 255) / 100);
    return lv_color_mix(lv_color_hex(accent & 0xFFFFFF), cardBorder(), mix);
}

lv_color_t iconDiscBg(uint32_t accent, bool active) {
    const uint8_t mix = UiTheme::isDark() ? (active ? 52 : 30) : (active ? 38 : 22);
    return lv_color_mix(lv_color_hex(accent & 0xFFFFFF), card(), mix);
}

lv_color_t unavailableCard() {
    return UiTheme::isDark() ? lv_color_hex(0x14161A) : lv_color_hex(0xECEFF3);
}

lv_color_t control() {
    if (s_style == HaThemeStyle::WarmBento) {
        return UiTheme::isDark() ? lv_color_hex(0x2D2924) : lv_color_hex(0xF2ECE3);
    }
    return UiTheme::c().surface2;
}

bool isNeutral(uint32_t rgb) {
    float h, s, l;
    toHsl(rgb & 0xFFFFFF, h, s, l);
    return s < 0.15f;
}

lv_color_t onColor(uint32_t bgRgb) {
    return contrast(bgRgb & 0xFFFFFF, 0xFFFFFF) >= contrast(bgRgb & 0xFFFFFF, 0x15171A)
         ? lv_color_white() : lv_color_hex(0x15171A);
}

lv_color_t track() {
    return UiTheme::isDark() ? lv_color_hex(0x333944) : lv_color_hex(0xD5D8DD);
}

const uint32_t* palette(size_t* count) {
    static uint32_t s_pal[PALETTE_COUNT];
    static bool s_init = false;
    if (!s_init) {
        for (size_t i = 0; i < PALETTE_COUNT; i++) s_pal[i] = PAIRS[i].dark;
        s_init = true;
    }
    if (count) *count = PALETTE_COUNT;
    return s_pal;
}

} // namespace HaTheme
