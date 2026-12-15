#include "ViewTopbar.h"
#include "I18n.h"
#include "SharedData.h"
#include "BabyService.h"
#include "SlimprotoClient.h"
#include "RemoteBgService.h"
#include "CrashDiag.h"
#include <WiFi.h>
#include <M5Unified.h>
#include "UiTheme.h"

static lv_obj_t * top_bar_obj = nullptr;
static lv_obj_t * top_label_clock = nullptr;
static lv_obj_t * top_icon_ble = nullptr;
static lv_obj_t * top_icon_ha = nullptr;
static lv_obj_t * top_icon_baby = nullptr;   // laufender Babyphone-Modus
static lv_obj_t * top_icon_music = nullptr;  // laufende WLAN-Musikwiedergabe
static lv_obj_t * top_icon_remote = nullptr; // Hintergrund-Remote aktiv/pausiert
static lv_obj_t * top_label_audio_warn = nullptr;   // Hinweis nach Absturz

static lv_obj_t * top_icon_bat = nullptr;
static lv_obj_t * top_icon_charge = nullptr;
static lv_obj_t * top_label_bat_pct = nullptr;

// NEU: UI Element und Speicher fuer Fehlermeldungen links
static lv_obj_t * top_label_status = nullptr;
static String s_topbarStatusMsg = "";

static int s_top_clock_min = -1;
static int s_top_iconBleState = -1;
static int s_top_wifiStatus = -1;
static int s_top_batteryPercent = -1;
static bool s_top_lastCharging = false; 
static int s_top_babyMode = -1;
static int s_top_musicPlaying = -1;
static int s_top_remoteBgState = -1;

static uint32_t s_last_slow_update = 0;
static int s_cachedWifiStatus = 0;

// Farben der Leiste. Bisherige Werte als Standard; Ansichten, die schon das
// Farbschema nutzen, uebernehmen die Topbar-Rollen aus UiTheme (im dunklen
// Schema sind sie identisch mit diesen Werten).
struct TopbarColors {
    lv_color_t bar; lv_opa_t barOpa;
    lv_color_t text, muted, idle, ok, warn, err;
};
static TopbarColors s_col;

static void loadColors(bool themed) {
    if (themed) {
        const UiColors& c = UiTheme::c();
        s_col = { c.bar, c.barOpa, c.barText, c.barMuted, c.barIdle, c.barOk, c.barWarn, c.barErr };
    } else {
        s_col = { lv_color_hex(0x000000), 150, lv_color_white(), lv_color_hex(0xAAAAAA),
                  lv_color_hex(0x555555), lv_color_hex(0x00FF00), lv_color_hex(0xFF8800), lv_color_hex(0xFF0000) };
    }
}

void ViewTopbar_Create(lv_obj_t* parent, bool themed) {
    loadColors(themed);
    s_top_clock_min = -1; 
    s_top_iconBleState = -1; 
    s_top_wifiStatus = -1; 
    s_top_batteryPercent = -1;
    s_top_lastCharging = false;
    s_top_babyMode = -1;
    s_top_musicPlaying = -1;
    s_top_remoteBgState = -1;
    
    s_last_slow_update = 0; 
    s_topbarStatusMsg = "";

    top_bar_obj = lv_obj_create(parent);
    lv_obj_set_size(top_bar_obj, 1280, 80); 
    lv_obj_align(top_bar_obj, LV_ALIGN_TOP_MID, 0, 0);
    lv_obj_set_style_bg_color(top_bar_obj, s_col.bar, 0);
    lv_obj_set_style_bg_opa(top_bar_obj, s_col.barOpa, 0); 
    lv_obj_set_style_border_width(top_bar_obj, 0, 0);
    lv_obj_clear_flag(top_bar_obj, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_clear_flag(top_bar_obj, LV_OBJ_FLAG_CLICKABLE);

    // NEU: Das Label für Fehlermeldungen (links)
    top_label_status = lv_label_create(top_bar_obj);
    lv_obj_set_width(top_label_status, 380); // Genug Platz links
    lv_label_set_long_mode(top_label_status, LV_LABEL_LONG_SCROLL_CIRCULAR); // Scrollen wenn zu lang
    lv_obj_set_style_text_font(top_label_status, &lv_font_montserrat_20, 0); 
    lv_obj_set_style_text_color(top_label_status,   // Rot zur Warnung
        (themed && !UiTheme::isDark()) ? UiTheme::c().danger : lv_color_hex(0xFF5555), 0);
    lv_label_set_text(top_label_status, ""); 
    lv_obj_align(top_label_status, LV_ALIGN_TOP_LEFT, 20, 25); 

    top_label_clock = lv_label_create(top_bar_obj); 
    lv_obj_set_style_text_font(top_label_clock, &lv_font_montserrat_24, 0); 
    lv_obj_set_style_text_color(top_label_clock, s_col.muted, 0); 
    lv_label_set_text(top_label_clock, "--:--"); 
    lv_obj_align(top_label_clock, LV_ALIGN_TOP_MID, 0, 20); 
    
    top_icon_ble = lv_label_create(top_bar_obj); 
    lv_obj_set_style_text_font(top_icon_ble, &lv_font_montserrat_24, 0); 
    lv_label_set_text(top_icon_ble, LV_SYMBOL_BLUETOOTH); 
    lv_obj_align(top_icon_ble, LV_ALIGN_TOP_MID, -200, 20); 
    
    top_icon_ha = lv_label_create(top_bar_obj); 
    lv_obj_set_style_text_font(top_icon_ha, &lv_font_montserrat_24, 0); 
    lv_label_set_text(top_icon_ha, LV_SYMBOL_HOME); 
    lv_obj_align(top_icon_ha, LV_ALIGN_TOP_MID, -100, 20); 

    // Zeigt auf jedem Bildschirm, dass das Babyphone im Hintergrund laeuft -
    // im Modus "Nur Audio" gibt es sonst keinen sichtbaren Hinweis darauf.
    top_icon_baby = lv_label_create(top_bar_obj);
    lv_obj_set_style_text_font(top_icon_baby, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(top_icon_baby, themed ? UiTheme::c().accent : lv_color_hex(0x00A0FF), 0);
    lv_label_set_text(top_icon_baby, "");
    lv_obj_align(top_icon_baby, LV_ALIGN_TOP_MID, 270, 20);

    top_icon_music = lv_label_create(top_bar_obj);
    lv_obj_set_style_text_font(top_icon_music, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(top_icon_music, s_col.ok, 0);
    lv_label_set_text(top_icon_music, "");
    lv_obj_align(top_icon_music, LV_ALIGN_TOP_MID, 80, 20);

    top_icon_remote = lv_label_create(top_bar_obj);
    lv_obj_set_style_text_font(top_icon_remote, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(top_icon_remote, s_col.ok, 0);
    lv_label_set_text(top_icon_remote, "");
    lv_obj_align(top_icon_remote, LV_ALIGN_TOP_MID, 340, 20);

    // Nach einem Absturz kann der Ton stumm bleiben, bis das Geraet einmal
    // stromlos war (siehe CrashDiag_AudioMayBeMuted). Der Zustand aendert
    // sich waehrend eines Laufs nicht - der Hinweis wird also nur einmal hier
    // gesetzt. Zwei kurze Zeilen passen rechts in die Kopfleiste.
    if (CrashDiag_AudioMayBeMuted()) {
        top_label_audio_warn = lv_label_create(top_bar_obj);
        lv_obj_set_style_text_font(top_label_audio_warn, &lv_font_montserrat_16, 0);
        lv_obj_set_style_text_color(top_label_audio_warn, s_col.warn, 0);
        lv_obj_set_style_text_align(top_label_audio_warn, LV_TEXT_ALIGN_RIGHT, 0);
        lv_label_set_text(top_label_audio_warn,
                          (String(LV_SYMBOL_WARNING) + tr(StrId::TopbarAudioWarn)).c_str());
        lv_obj_align(top_label_audio_warn, LV_ALIGN_TOP_RIGHT, -16, 18);
    } else {
        top_label_audio_warn = nullptr;
    }
    
    top_icon_bat = lv_label_create(top_bar_obj); 
    lv_obj_set_style_text_font(top_icon_bat, &lv_font_montserrat_24, 0); 
    lv_label_set_text(top_icon_bat, LV_SYMBOL_BATTERY_FULL); 
    lv_obj_set_style_text_color(top_icon_bat, s_col.text, 0); 
    lv_obj_align(top_icon_bat, LV_ALIGN_TOP_MID, 130, 20); 

    top_icon_charge = lv_label_create(top_bar_obj); 
    lv_obj_set_style_text_font(top_icon_charge, &lv_font_montserrat_16, 0); 
    lv_label_set_text(top_icon_charge, LV_SYMBOL_CHARGE); 
    lv_obj_set_style_text_color(top_icon_charge, s_col.text, 0); 
    lv_obj_align_to(top_icon_charge, top_icon_bat, LV_ALIGN_CENTER, 0, 0);
    lv_obj_add_flag(top_icon_charge, LV_OBJ_FLAG_HIDDEN);

    top_label_bat_pct = lv_label_create(top_bar_obj); 
    lv_obj_set_style_text_font(top_label_bat_pct, &lv_font_montserrat_24, 0); 
    lv_label_set_text(top_label_bat_pct, "100%"); 
    lv_obj_set_style_text_color(top_label_bat_pct, s_col.text, 0); 
    lv_obj_align_to(top_label_bat_pct, top_icon_bat, LV_ALIGN_OUT_RIGHT_MID, 8, 0); 

    // Sofort mit den aktuellen Werten fuellen. Sonst zeigt die neue Leiste
    // beim Bildschirmwechsel ein Bild lang die Platzhalter (grau, "100%"),
    // bis der erste Update-Durchlauf nach dem Zeichnen kommt. So sieht die
    // Leiste vor und nach dem Wechsel gleich aus.
    ViewTopbar_Update();
}

void ViewTopbar_Update() {
    if (top_bar_obj == nullptr) return;

    // NEU: Live Update des Fehlertextes
    if (s_topbarStatusMsg != topbarStatusMsg) {
        s_topbarStatusMsg = topbarStatusMsg;
        lv_label_set_text(top_label_status, s_topbarStatusMsg.c_str());
    }

    if (s_last_slow_update == 0 || millis() - s_last_slow_update > 1000) {
        s_cachedWifiStatus = !wifiEnabled ? 0 : (WiFi.status() == WL_CONNECTED ? 1 : 2);
        s_last_slow_update = millis();
        if (s_last_slow_update == 0) s_last_slow_update = 1; 
    }

    if (timeSynced) {
        struct tm timeinfo;
        if (getLocalTime(&timeinfo, 10)) {
            if (s_top_clock_min != timeinfo.tm_min) {
                lv_label_set_text_fmt(top_label_clock, "%02d:%02d", timeinfo.tm_hour, timeinfo.tm_min);
                s_top_clock_min = timeinfo.tm_min;
            }
        }
    }

    const BabyMode babyMode = BabyService_GetMode();
    if (s_top_babyMode != (int)babyMode) {
        const char* txt = "";
        switch (babyMode) {
            case BabyMode::Off:        txt = "";                                  break;
            case BabyMode::AudioOnly:  txt = LV_SYMBOL_AUDIO;                     break;
            case BabyMode::Video:      txt = LV_SYMBOL_VIDEO;                     break;
            case BabyMode::VideoAudio: txt = LV_SYMBOL_VIDEO " " LV_SYMBOL_AUDIO; break;
        }
        lv_label_set_text(top_icon_baby, txt);
        // Neu ausrichten: die Breite haengt vom Text ab (rechts neben dem Akku).
        lv_obj_align(top_icon_baby, LV_ALIGN_TOP_MID, 270, 20);
        s_top_babyMode = (int)babyMode;
    }

    const int musicPlay = (Slimproto_GetState() == SlimState::Playing) ? 1 : 0;
    if (s_top_musicPlaying != musicPlay && top_icon_music) {
        lv_label_set_text(top_icon_music, musicPlay ? LV_SYMBOL_AUDIO : "");
        s_top_musicPlaying = musicPlay;
    }

    const int remBgState = (int)RemoteBg_GetState();
    if (s_top_remoteBgState != remBgState && top_icon_remote) {
        if (remBgState == (int)RemoteBgState::Off) {
            lv_label_set_text(top_icon_remote, "");
        } else {
            lv_obj_set_style_text_color(top_icon_remote,
                (remBgState == (int)RemoteBgState::Paused) ? s_col.warn : s_col.ok, 0);
            lv_label_set_text(top_icon_remote, LV_SYMBOL_KEYBOARD);
        }
        s_top_remoteBgState = remBgState;
    }

    bool fastBlink = (millis() % 600 < 300);
    int curIconBleState = (matEnabled || kippyEnabled) ? (matEnabled && !connected ? (fastBlink ? 1 : 2) : 3) : 0;
    if (s_top_iconBleState != curIconBleState) {
        lv_color_t ble_col = (curIconBleState == 1) ? s_col.warn : ((curIconBleState == 3) ? s_col.ok : s_col.idle);
        lv_obj_set_style_text_color(top_icon_ble, ble_col, 0); s_top_iconBleState = curIconBleState;
    }
            
    if (s_top_wifiStatus != s_cachedWifiStatus) {
        lv_color_t wifi_col = (s_cachedWifiStatus == 0) ? s_col.idle : (s_cachedWifiStatus == 1 ? s_col.ok : s_col.err);
        lv_obj_set_style_text_color(top_icon_ha, wifi_col, 0); s_top_wifiStatus = s_cachedWifiStatus;
    }
            
    if (s_top_batteryPercent != batteryPercent || s_top_lastCharging != isBatteryCharging) {
        const char * bat_icon = LV_SYMBOL_BATTERY_EMPTY;
        if (batteryPercent >= 80) bat_icon = LV_SYMBOL_BATTERY_FULL; 
        else if (batteryPercent >= 60) bat_icon = LV_SYMBOL_BATTERY_3;
        else if (batteryPercent >= 40) bat_icon = LV_SYMBOL_BATTERY_2; 
        else if (batteryPercent >= 15) bat_icon = LV_SYMBOL_BATTERY_1;
        
        lv_label_set_text(top_icon_bat, bat_icon);
        lv_label_set_text_fmt(top_label_bat_pct, "%d%%", batteryPercent);

        if (isBatteryCharging) {
            lv_obj_set_style_text_color(top_icon_bat, s_col.ok, 0);
            lv_obj_set_style_text_color(top_label_bat_pct, s_col.ok, 0);
            lv_obj_clear_flag(top_icon_charge, LV_OBJ_FLAG_HIDDEN);
        } else {
            lv_color_t color = batteryPercent < 15 ? s_col.err : s_col.text;
            lv_obj_set_style_text_color(top_icon_bat, color, 0);
            lv_obj_set_style_text_color(top_label_bat_pct, color, 0);
            lv_obj_add_flag(top_icon_charge, LV_OBJ_FLAG_HIDDEN);
        }
        s_top_batteryPercent = batteryPercent;
        s_top_lastCharging = isBatteryCharging;
    }
}

void ViewTopbar_SetHidden(bool hidden) {
    if (top_bar_obj) {
        if (hidden) lv_obj_add_flag(top_bar_obj, LV_OBJ_FLAG_HIDDEN);
        else lv_obj_clear_flag(top_bar_obj, LV_OBJ_FLAG_HIDDEN);
    }
}