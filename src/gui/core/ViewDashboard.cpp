#include "ViewDashboard.h"
#include "I18n.h"
#include "GuiManager.h"
#include "SharedData.h"
#include "ViewTopbar.h"
#include "UiTheme.h"
#include <WiFi.h>

static lv_obj_t * lbl_blocker;
static lv_obj_t * btnBaby;
static lv_obj_t * lblBaby;
static lv_obj_t * btnCat;
static lv_obj_t * lblCat;

static lv_obj_t * btnHA;
static lv_obj_t * lblHA;

static bool s_lastBabyAlarm = false;
static bool s_lastBabyMuted = false;
static bool s_lastBlinkBaby = false;
static bool s_lastCatAlarm = false;
static bool s_lastCatMuted = false;
static bool s_lastBlinkCat = false;

// Farbschema (UiTheme): Die beiden Kacheln behalten ihre Farben (Wiedererkennung,
// Alarmblinken); HA-Knopf und Wisch-Hinweis schweben darueber und folgen dem
// Schema ("overlay").
static void set_scr_background(lv_obj_t * scr) {
    lv_obj_set_style_bg_color(scr, UiTheme::c().bg, 0);
    lv_obj_set_style_bg_opa(scr, LV_OPA_COVER, 0);
}

// FIX: "ViewDashboard::" hinzugefuegt, damit der Linker die Funktion findet!
void ViewDashboard::btn_baby_event_cb(lv_event_t * e) {
    lv_indev_t * indev = lv_indev_get_act();
    
    if (indev && lv_indev_get_gesture_dir(indev) != LV_DIR_NONE) {
        return;
    }
    
    playToneI2S(800, 100, true);
    
    if (babyAlarmActive && !babyAlarmAcked) {
        babyAlarmAcked = true;      // quittieren; der Mixer bleibt unberuehrt
    } else {
        gui.switchScreen(SCREEN_BABY, LV_SCR_LOAD_ANIM_NONE); 
    }
}

// FIX: "ViewDashboard::" hinzugefuegt!
void ViewDashboard::btn_cat_event_cb(lv_event_t * e) {
    lv_indev_t * indev = lv_indev_get_act();
    
    if (indev && lv_indev_get_gesture_dir(indev) != LV_DIR_NONE) {
        return;
    }
    
    playToneI2S(800, 100, true);
    
    if (alarmActive && !catAlarmAcked) {
        catAlarmAcked = true;       // quittieren; der Mixer bleibt unberuehrt
    } else {
        gui.switchScreen(SCREEN_CATMAT, LV_SCR_LOAD_ANIM_NONE); 
    }
}

// FIX: "ViewDashboard::" hinzugefuegt und Lade-Animation (Spinner) integriert!
void ViewDashboard::btn_ha_event_cb(lv_event_t * e) {
    lv_indev_t * indev = lv_indev_get_act();
    
    if (indev && lv_indev_get_gesture_dir(indev) != LV_DIR_NONE) {
        return;
    }
    
    playToneI2S(800, 100, true);
    Serial.printf("[HA-Start] HA-App angetippt: %lu ms\n", (unsigned long)millis());
    
    lv_obj_t* btn = lv_event_get_target(e);

    // Ladekreis sofort auf dem Button erzeugen
    lv_obj_t* spinner = lv_spinner_create(btn, 1000, 60);
    lv_obj_set_size(spinner, 60, 60);
    lv_obj_center(spinner);

    // LVGL zwingen, den Ladekreis sofort zu zeichnen
    lv_timer_handler();

    // 50ms warten, damit die Animation aufpoppt, dann erst das HA System laden
    lv_timer_t* t = lv_timer_create([](lv_timer_t* timer) {
        gui.switchScreen(SCREEN_HA, LV_SCR_LOAD_ANIM_FADE_ON);
        lv_timer_del(timer); 
    }, 50, NULL);
}

lv_obj_t* ViewDashboard::build() {
    s_lastBabyAlarm = false; 
    s_lastBabyMuted = false; 
    s_lastBlinkBaby = false;
    
    s_lastCatAlarm = false; 
    s_lastCatMuted = false; 
    s_lastBlinkCat = false;

    lv_obj_t* scr = lv_obj_create(NULL);
    if (!scr) {
        return nullptr;
    }

    set_scr_background(scr);
    const UiColors& c = UiTheme::c();
    
    lv_obj_clear_flag(scr, LV_OBJ_FLAG_SCROLLABLE); 
    lv_obj_add_event_cb(scr, GuiManager::gestureEventWrapper, LV_EVENT_GESTURE, &gui);

    btnBaby = lv_btn_create(scr);
    lv_obj_set_size(btnBaby, lv_pct(50), lv_pct(100));
    lv_obj_align(btnBaby, LV_ALIGN_LEFT_MID, 0, 0);
    lv_obj_set_style_bg_color(btnBaby, lv_color_hex(0x4FA5D6), 0); 
    lv_obj_set_style_radius(btnBaby, 0, 0);
    lv_obj_set_style_border_width(btnBaby, 0, 0);
    lv_obj_add_event_cb(btnBaby, btn_baby_event_cb, LV_EVENT_CLICKED, NULL);

    lblBaby = lv_label_create(btnBaby);
    lv_label_set_text(lblBaby, tr(StrId::DashBabyTitle));
    lv_obj_center(lblBaby);
    lv_obj_set_style_text_color(lblBaby, lv_color_white(), 0);
    lv_obj_set_style_text_font(lblBaby, &lv_font_montserrat_36, 0);
    lv_obj_set_style_text_align(lblBaby, LV_TEXT_ALIGN_CENTER, 0);

    btnCat = lv_btn_create(scr);
    lv_obj_set_size(btnCat, lv_pct(50), lv_pct(100));
    lv_obj_align(btnCat, LV_ALIGN_RIGHT_MID, 0, 0);
    lv_obj_set_style_bg_color(btnCat, lv_color_hex(0xE67E22), 0); 
    lv_obj_set_style_radius(btnCat, 0, 0);
    lv_obj_set_style_border_width(btnCat, 0, 0);
    lv_obj_add_event_cb(btnCat, btn_cat_event_cb, LV_EVENT_CLICKED, NULL);

    lblCat = lv_label_create(btnCat);
    lv_label_set_text(lblCat, "CatMat");
    lv_obj_center(lblCat);
    lv_obj_set_style_text_color(lblCat, lv_color_white(), 0);
    lv_obj_set_style_text_font(lblCat, &lv_font_montserrat_36, 0);
    lv_obj_set_style_text_align(lblCat, LV_TEXT_ALIGN_CENTER, 0);

    btnHA = lv_btn_create(scr);
    lv_obj_set_size(btnHA, 280, 280); 
    lv_obj_align(btnHA, LV_ALIGN_CENTER, 0, 0);
    
    lv_obj_set_style_bg_color(btnHA, c.overlay, 0); 
    lv_obj_set_style_bg_opa(btnHA, c.overlayOpa, 0); 
    lv_obj_set_style_radius(btnHA, LV_RADIUS_CIRCLE, 0); 
    
    lv_obj_set_style_border_width(btnHA, 4, 0);
    lv_obj_set_style_border_color(btnHA, c.overlayBorder, 0);
    lv_obj_set_style_shadow_width(btnHA, 0, 0); 
    
    lv_obj_add_event_cb(btnHA, btn_ha_event_cb, LV_EVENT_CLICKED, NULL);

    lblHA = lv_label_create(btnHA);
    lv_label_set_text(lblHA, LV_SYMBOL_HOME "\nHA");
    lv_obj_center(lblHA);
    lv_obj_set_style_text_color(lblHA, c.text, 0);
    lv_obj_set_style_text_font(lblHA, &lv_font_montserrat_36, 0);
    lv_obj_set_style_text_align(lblHA, LV_TEXT_ALIGN_CENTER, 0);

    lv_obj_t* btnLola = lv_btn_create(scr);
    lv_obj_set_size(btnLola, 178, 52);
    lv_obj_align(btnLola, LV_ALIGN_BOTTOM_RIGHT, -26, -120);
    lv_obj_set_style_radius(btnLola, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(btnLola, lv_color_hex(0x1E293B), 0);
    lv_obj_set_style_bg_opa(btnLola, LV_OPA_80, 0);
    lv_obj_set_style_border_color(btnLola, lv_color_white(), 0);
    lv_obj_set_style_border_opa(btnLola, LV_OPA_50, 0);
    lv_obj_set_style_border_width(btnLola, 2, 0);
    lv_obj_set_style_shadow_width(btnLola, 0, 0);
    lv_obj_add_event_cb(btnLola, [](lv_event_t*) {
        playToneI2S(900, 40, true);
        gui.switchScreen(SCREEN_GAME_LAUNCHER, LV_SCR_LOAD_ANIM_NONE);
    }, LV_EVENT_CLICKED, NULL);
    lv_obj_t* lblLola = lv_label_create(btnLola);
    lv_label_set_text(lblLola, LV_SYMBOL_PLAY "  Spiele");
    lv_obj_set_style_text_font(lblLola, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(lblLola, lv_color_white(), 0);
    lv_obj_center(lblLola);

    ViewTopbar_Create(scr, true);

    lv_obj_t* swipe_blocker = lv_obj_create(scr);
    lv_obj_set_size(swipe_blocker, 1300, 100); //1280
    lv_obj_align(swipe_blocker, LV_ALIGN_BOTTOM_MID, 0, 0);
    lv_obj_set_style_bg_color(swipe_blocker, c.overlay, 0);
    lv_obj_set_style_bg_opa(swipe_blocker, c.overlayOpa, 0);
    lv_obj_set_style_border_width(swipe_blocker, 0, 0);
    lv_obj_add_flag(swipe_blocker, LV_OBJ_FLAG_CLICKABLE); 
    lv_obj_add_flag(swipe_blocker, LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_clear_flag(swipe_blocker, LV_OBJ_FLAG_SCROLLABLE);

    lbl_blocker = lv_label_create(swipe_blocker);
    lv_label_set_text(lbl_blocker, LV_SYMBOL_SETTINGS "   " LV_SYMBOL_UP);
    lv_obj_set_style_text_font(lbl_blocker, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(lbl_blocker, c.muted, 0);
    lv_obj_align(lbl_blocker, LV_ALIGN_TOP_MID, 0, 30);

    return scr;
}

void ViewDashboard::update() {
    if (gui.getCurrentScreen() != SCREEN_DASHBOARD) {
        return;
    }

    ViewTopbar_Update();

    bool fastBlink = (millis() % 1000 < 500);

    if (babyAlarmActive && !babyAlarmAcked) {
        if (fastBlink != s_lastBlinkBaby || !s_lastBabyAlarm || s_lastBabyMuted) {
            lv_obj_set_style_bg_color(btnBaby, fastBlink ? lv_color_hex(0xFF0000) : lv_color_hex(0xAA0000), 0);
            lv_label_set_text(lblBaby, (String(LV_SYMBOL_BELL) + tr(StrId::DashBabyAlarm)).c_str());
            
            s_lastBabyAlarm = true; 
            s_lastBabyMuted = false; 
            s_lastBlinkBaby = fastBlink;
        }
    } else {
        if (s_lastBabyAlarm || s_lastBabyMuted != babyAlarmAcked) {
            lv_obj_set_style_bg_color(btnBaby, lv_color_hex(0x4FA5D6), 0);
            lv_label_set_text(lblBaby, tr(StrId::DashBabyTitle));
            
            s_lastBabyAlarm = false; 
            s_lastBabyMuted = babyAlarmAcked;
        }
    }

    if (alarmActive && !catAlarmAcked) {
        if (fastBlink != s_lastBlinkCat || !s_lastCatAlarm || s_lastCatMuted) {
            lv_obj_set_style_bg_color(btnCat, fastBlink ? lv_color_hex(0xFF0000) : lv_color_hex(0xAA0000), 0);
            lv_label_set_text(lblCat, (String(LV_SYMBOL_BELL) + tr(StrId::DashCatAlarm)).c_str());
            
            s_lastCatAlarm = true; 
            s_lastCatMuted = false; 
            s_lastBlinkCat = fastBlink;
        }
    } else {
        if (s_lastCatAlarm || s_lastCatMuted != catAlarmAcked) {
            lv_obj_set_style_bg_color(btnCat, lv_color_hex(0xE67E22), 0);
            lv_label_set_text(lblCat, "CatMat");
            
            s_lastCatAlarm = false; 
            s_lastCatMuted = catAlarmAcked;
        }
    }
}