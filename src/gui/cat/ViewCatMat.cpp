#include "ViewCatMat.h"
#include "I18n.h"
#include "GuiManager.h"
#include "SharedData.h"
#include "ViewTopbar.h"
#include "UiTheme.h"      // Rollenfarben (Hell/Dunkel)
#include "SettingsUi.h"   // gemeinsamer Knopfstil
#include <WiFi.h>
#include <cmath>
#include <ctime>
#include <cstdio>

// Haupttextfarbe folgt dem Farbschema (UiTheme), nicht mehr isDarkMode direkt.
#define TEXT_COLOR (UiTheme::c().text)

#define ICON_RADAR_X -135
#define ICON_RADAR_Y 500
#define ICON_HA_X 135
#define ICON_HA_Y 500

static int s_haTrackerState = -1;
static int s_catStateUi = -1; 
static int s_catRssi = -999;
static int32_t s_currentPressure = -99999;
static int32_t s_rawPressure = -99999;

// Zuletzt gesetzte Farbe des Alarmknopfs (0xRRGGBB); 0xFFFFFFFF = ungueltig,
// damit der erste Durchlauf sicher zeichnet.
static uint32_t s_lastBtnColor = 0xFFFFFFFF; 
static int s_lastBtnStateForText = -1;
static int s_lastGraphMode = -1; 

static lv_obj_t * label_status; 
static lv_obj_t * label_pressure; 
static lv_obj_t * label_avg; 
static lv_obj_t * label_raw; 
static lv_obj_t * label_limit; 
static lv_obj_t * chart; 
static lv_chart_series_t * ser_avg; 
static lv_obj_t * label_legend; 
static lv_obj_t * label_latest_val;
static lv_obj_t * btn_auto_fit; 
static lv_obj_t * tick_y[7]; 
static lv_obj_t * tick_x[7]; 
static lv_obj_t * cat_cont; 
static lv_obj_t * cat_line_head; 
static lv_obj_t * cat_line_eye_l; 
static lv_obj_t * cat_line_eye_r; 
static lv_obj_t * cat_line_mouth;
static lv_obj_t * label_cat;
static lv_obj_t * home_cont; 
static lv_obj_t * away_cont; 
static lv_obj_t * label_ha_tracker;
static lv_obj_t * btn_lola = nullptr;
static lv_obj_t * btn_mute; 

static bool chart_expanded = false;
static bool chartNeedsUpdate = false; 

static void set_cat_color(lv_color_t color) {
    lv_obj_set_style_line_color(cat_line_head, color, 0); 
    lv_obj_set_style_line_color(cat_line_eye_l, color, 0);
    lv_obj_set_style_line_color(cat_line_eye_r, color, 0); 
    lv_obj_set_style_line_color(cat_line_mouth, color, 0);
}

static void updateLegendText() {
    const char* expandedText = "";
    const char* collapsedText = "";

    switch (currentGraphMode) {
        case 0: expandedText = tr(StrId::CatDruckSensor); collapsedText = tr(StrId::CatColDruck); break;
        case 1: expandedText = tr(StrId::CatMatteRssi); collapsedText = tr(StrId::CatColMatte); break;
        case 2: expandedText = tr(StrId::CatWlanRssi); collapsedText = tr(StrId::CatColWlan); break;
        case 3: expandedText = tr(StrId::CatBleInterval); collapsedText = tr(StrId::CatColInt); break;
        case 4: expandedText = tr(StrId::CatKippyRssi); collapsedText = tr(StrId::CatColKippy); break;
        default: expandedText = tr(StrId::CatSensor); collapsedText = tr(StrId::CatColData); break;
    }
    lv_label_set_text(label_legend, chart_expanded ? expandedText : collapsedText);
}

static void updateChartData() {
    if (!chart || !ser_avg) return;
    int points = graphTimeSeconds;
    if (points > HISTORY_SIZE) points = HISTORY_SIZE;
    if (points < 10) points = 10;
    if (lv_chart_get_point_count(chart) != points) lv_chart_set_point_count(chart, points);

    int32_t val_min = 999999, val_max = -999999;
    int32_t latest_valid_val = -32000;
    bool has_data = false;
    
    for (int i = 0; i < points; i++) {
        int s = points - 1 - i; 
        int idx = historyIdx - 1 - s; 
        if (idx < 0) idx += HISTORY_SIZE; 
        int32_t val = pressureHistory[idx]; 
        if (s >= historyCount) val = -32000; 

        if (val != -32000) {
            lv_chart_set_value_by_id(chart, ser_avg, i, val);
            if (val < val_min) val_min = val; 
            if (val > val_max) val_max = val;
            latest_valid_val = val; 
            has_data = true;
        } else {
            lv_chart_set_value_by_id(chart, ser_avg, i, LV_CHART_POINT_NONE);
        }
    }
    
    static float sticky_min = 0.0, sticky_max = 4500.0;
    static uint32_t shrink_timer = 0; 
    
    if (has_data) {
        float data_range = val_max - val_min; 
        if (data_range < 5.0) data_range = 5.0;
        float padding = data_range * 0.05; 
        float target_max = val_max + padding;
        float target_min = val_min - padding;

        if (force_auto_fit) {
            sticky_max = target_max; sticky_min = target_min; force_auto_fit = false; shrink_timer = millis();
        } else {
            bool expanded = false;
            if (val_max > sticky_max - (padding * 0.5)) { sticky_max = target_max; expanded = true; }
            if (val_min < sticky_min + (padding * 0.5)) { sticky_min = target_min; expanded = true; }
            if (expanded) shrink_timer = millis();
            else {
                if (target_max < sticky_max - (data_range * 0.3) && target_min > sticky_min + (data_range * 0.3)) {
                    if (millis() - shrink_timer > 3000) { sticky_max -= (sticky_max - target_max) * 0.1; sticky_min += (target_min - sticky_min) * 0.1; }
                } else shrink_timer = millis(); 
            }
        }
    }
    if(sticky_max <= sticky_min) sticky_max = sticky_min + 10.0;

    int y_sections = 4; 
    int32_t step = ceil((sticky_max - sticky_min) / y_sections);
    if(step <= 1) step = 1; else if(step <= 5) step = 5; else if(step <= 10) step = 10; else if(step <= 20) step = 20; else if(step <= 50) step = 50; else step = ceil(step / 100.0) * 100;

    int32_t l_min = floor(sticky_min / step) * step; 
    int32_t l_max = l_min + (y_sections * step);
    lv_chart_set_range(chart, LV_CHART_AXIS_PRIMARY_Y, l_min, l_max);

    if (has_data) {
        int y_pos = (1.0 - ((float)(latest_valid_val - l_min) / (l_max - l_min))) * lv_obj_get_height(chart) - 25; 
        if (y_pos < 5) y_pos = 15; if (y_pos > lv_obj_get_height(chart) - 20) y_pos = lv_obj_get_height(chart) - 20; 
        lv_obj_align_to(label_latest_val, chart, LV_ALIGN_TOP_LEFT, lv_obj_get_width(chart) - 45, y_pos);
        lv_label_set_text_fmt(label_latest_val, "%d", latest_valid_val); 
        lv_obj_clear_flag(label_latest_val, LV_OBJ_FLAG_HIDDEN);
    } else lv_obj_add_flag(label_latest_val, LV_OBJ_FLAG_HIDDEN);

    for(int i=0; i<=6; i++) { lv_obj_add_flag(tick_y[i], LV_OBJ_FLAG_HIDDEN); lv_obj_add_flag(tick_x[i], LV_OBJ_FLAG_HIDDEN); }
    
    if (chart_expanded) {
        for (int i = 0; i <= y_sections; i++) {
            lv_label_set_text_fmt(tick_y[i], "%d", l_min + (i * step));
            lv_obj_align_to(tick_y[i], chart, LV_ALIGN_OUT_LEFT_BOTTOM, -10, - (i * lv_obj_get_height(chart) / y_sections) + 12); 
            lv_obj_clear_flag(tick_y[i], LV_OBJ_FLAG_HIDDEN);
        }
    } else {
        lv_label_set_text_fmt(tick_y[0], "%d", l_min); lv_obj_align_to(tick_y[0], chart, LV_ALIGN_OUT_LEFT_BOTTOM, -10, 12); lv_obj_clear_flag(tick_y[0], LV_OBJ_FLAG_HIDDEN);
        lv_label_set_text_fmt(tick_y[y_sections], "%d", l_max); lv_obj_align_to(tick_y[y_sections], chart, LV_ALIGN_OUT_LEFT_TOP, -10, -12); lv_obj_clear_flag(tick_y[y_sections], LV_OBJ_FLAG_HIDDEN);
    }
    
    int num_x_labels = chart_expanded ? 4 : 2; 
    for (int i = 0; i <= num_x_labels; i++) {
        int seconds_ago = points - 1 - (i * (points - 1) / num_x_labels);
        if (seconds_ago < 0) seconds_ago = 0;
        
        char buf[32];
        if (showTimeOnX && timeSynced) {
            struct tm timeinfo;
            if (getLocalTime(&timeinfo, 10)) {
                time_t now = mktime(&timeinfo);
                now -= seconds_ago;
                struct tm * past = localtime(&now);
                snprintf(buf, sizeof(buf), "%02d:%02d", past->tm_hour, past->tm_min);
            } else snprintf(buf, sizeof(buf), "--:--");
        } else {
            if (seconds_ago == 0) snprintf(buf, sizeof(buf), "%s", tr(StrId::CatNow));
            else if (seconds_ago >= 60) snprintf(buf, sizeof(buf), "-%dm", seconds_ago / 60); 
            else snprintf(buf, sizeof(buf), "-%ds", seconds_ago);
        }
        
        lv_label_set_text(tick_x[i], buf);
        int x_offset = (i * lv_obj_get_width(chart)) / num_x_labels;
        
        if (i == 0) lv_obj_align_to(tick_x[i], chart, LV_ALIGN_OUT_BOTTOM_LEFT, -20, 10);
        else if (i == num_x_labels) lv_obj_align_to(tick_x[i], chart, LV_ALIGN_OUT_BOTTOM_RIGHT, 20, 10);
        else lv_obj_align_to(tick_x[i], chart, LV_ALIGN_OUT_BOTTOM_LEFT, x_offset - 40, 10);
        
        lv_obj_clear_flag(tick_x[i], LV_OBJ_FLAG_HIDDEN);
        if (chart_expanded) lv_obj_move_foreground(tick_x[i]);
    }

    lv_chart_refresh(chart);
}

static void btn_auto_fit_event_cb(lv_event_t * e) { playToneI2S(800, 100, true); force_auto_fit = true; chartNeedsUpdate = true; }
static void btn_mute_event_cb(lv_event_t * e) { 
    playToneI2S(800, 100, true);
    if (alarmActive || disconnectAlarmActive) {
        // Erster Druck quittiert, zweiter setzt zurueck. Quittieren ist von der
        // Mixer-Stummschaltung getrennt (siehe catAlarmAcked in SharedData.h).
        if (!catAlarmAcked) catAlarmAcked = true; else { alarmActive = false; disconnectAlarmActive = false; catAlarmAcked = false; isArmed = false; }
    } else {
        isArmed = !isArmed;
    }
}

static void chart_event_cb(lv_event_t * e) {
    playToneI2S(800, 100, true);
    chart_expanded = !chart_expanded; updateLegendText(); 
    if (chart_expanded) {
        lv_obj_set_size(chart, 1000, 500); 
        lv_obj_align(chart, LV_ALIGN_CENTER, 0, 0); 
        lv_obj_set_style_bg_color(chart, UiTheme::c().surface, 0); 
        lv_obj_set_style_bg_opa(chart, LV_OPA_COVER, 0); 
        lv_obj_set_style_border_width(chart, 2, LV_PART_MAIN); 
        lv_obj_set_style_border_color(chart, UiTheme::c().divider, LV_PART_MAIN); 
        lv_obj_set_style_line_color(chart, UiTheme::c().divider, LV_PART_MAIN); 
        lv_chart_set_div_line_count(chart, 4, 4); 

        lv_obj_align_to(label_legend, chart, LV_ALIGN_OUT_TOP_MID, 0, -20); 
        
        ViewTopbar_SetHidden(true); 
        lv_obj_add_flag(label_pressure, LV_OBJ_FLAG_HIDDEN); 
        lv_obj_add_flag(label_avg, LV_OBJ_FLAG_HIDDEN); 
        lv_obj_add_flag(label_raw, LV_OBJ_FLAG_HIDDEN); 
        lv_obj_add_flag(label_limit, LV_OBJ_FLAG_HIDDEN);
        lv_obj_add_flag(label_status, LV_OBJ_FLAG_HIDDEN); 
        
        lv_obj_move_foreground(chart); 
        lv_obj_move_foreground(label_legend);
        lv_obj_move_foreground(label_latest_val);
        
        lv_obj_add_flag(btn_mute, LV_OBJ_FLAG_HIDDEN); 
        if (btn_lola) lv_obj_add_flag(btn_lola, LV_OBJ_FLAG_HIDDEN);
        lv_obj_add_flag(cat_cont, LV_OBJ_FLAG_HIDDEN); 
        lv_obj_add_flag(label_cat, LV_OBJ_FLAG_HIDDEN);
        lv_obj_add_flag(home_cont, LV_OBJ_FLAG_HIDDEN); 
        lv_obj_add_flag(away_cont, LV_OBJ_FLAG_HIDDEN); 
        lv_obj_add_flag(label_ha_tracker, LV_OBJ_FLAG_HIDDEN);
        
        lv_obj_clear_flag(btn_auto_fit, LV_OBJ_FLAG_HIDDEN); 
        lv_obj_align_to(btn_auto_fit, chart, LV_ALIGN_OUT_BOTTOM_MID, 0, 60); 
        lv_obj_move_foreground(btn_auto_fit);
    } else {
        lv_obj_set_size(chart, 600, 180); 
        lv_obj_align(chart, LV_ALIGN_TOP_MID, -20, 280); 
        lv_obj_set_style_bg_opa(chart, 0, 0); 
        lv_obj_set_style_border_width(chart, 0, LV_PART_MAIN); 
        lv_obj_set_style_line_color(chart, UiTheme::c().divider, LV_PART_MAIN); 
        lv_chart_set_div_line_count(chart, 3, 5); 

        lv_obj_align_to(label_legend, chart, LV_ALIGN_OUT_RIGHT_MID, 15, 0); 
        lv_obj_add_flag(btn_auto_fit, LV_OBJ_FLAG_HIDDEN);
        
        ViewTopbar_SetHidden(false); 
        lv_obj_clear_flag(label_pressure, LV_OBJ_FLAG_HIDDEN); 
        lv_obj_clear_flag(label_status, LV_OBJ_FLAG_HIDDEN);
        
        if (!isTrackerMode) {
            lv_obj_clear_flag(label_avg, LV_OBJ_FLAG_HIDDEN); 
            lv_obj_clear_flag(label_raw, LV_OBJ_FLAG_HIDDEN); 
            lv_obj_clear_flag(label_limit, LV_OBJ_FLAG_HIDDEN); 
        }
        
        lv_obj_clear_flag(btn_mute, LV_OBJ_FLAG_HIDDEN); 
        if (btn_lola) lv_obj_clear_flag(btn_lola, LV_OBJ_FLAG_HIDDEN);
        lv_obj_clear_flag(cat_cont, LV_OBJ_FLAG_HIDDEN); 
        lv_obj_clear_flag(label_cat, LV_OBJ_FLAG_HIDDEN); 
        lv_obj_clear_flag(label_ha_tracker, LV_OBJ_FLAG_HIDDEN); 
        
        s_catStateUi = -1;
        s_haTrackerState = -1;
        s_currentPressure = -99999;
    }
    chartNeedsUpdate = true;
}

lv_obj_t* ViewCatMat::build() {
    s_haTrackerState = -1; s_catStateUi = -1; s_catRssi = -999;
    s_currentPressure = -99999; s_rawPressure = -99999;
    s_lastBtnColor = 0xFFFFFFFF; s_lastBtnStateForText = -1; s_lastGraphMode = -1; 

    lv_obj_t* scr = lv_obj_create(NULL);
    if (!scr) return nullptr; 

    SettingsUi::initStyles();
    const UiColors& c = UiTheme::c();
    lv_obj_set_style_bg_color(scr, c.bg, 0);
    lv_obj_set_style_bg_opa(scr, LV_OPA_COVER, 0);
    lv_obj_clear_flag(scr, LV_OBJ_FLAG_SCROLLABLE); 
    lv_obj_add_event_cb(scr, GuiManager::gestureEventWrapper, LV_EVENT_GESTURE, &gui);

    ViewTopbar_Create(scr, true);

    label_status = lv_label_create(scr); 
    lv_label_set_text(label_status, tr(StrId::SearchingDots)); 
    lv_obj_set_style_text_font(label_status, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(label_status, TEXT_COLOR, 0);
    lv_obj_align(label_status, LV_ALIGN_TOP_MID, 0, 100); 
    
    label_pressure = lv_label_create(scr); 
    lv_obj_set_style_text_font(label_pressure, &lv_font_montserrat_48, 0); 
    lv_obj_set_style_text_color(label_pressure, TEXT_COLOR, 0);
    lv_label_set_text(label_pressure, "0"); 
    lv_obj_align(label_pressure, LV_ALIGN_TOP_MID, 0, 140); 
    
    label_avg = lv_label_create(scr); 
    lv_label_set_text_fmt(label_avg, tr(StrId::CatAvgZeroFmt), 0); 
    lv_obj_set_style_text_font(label_avg, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(label_avg, TEXT_COLOR, 0);
    lv_obj_align(label_avg, LV_ALIGN_TOP_MID, 0, 220); 
    
    label_raw = lv_label_create(scr); 
    lv_obj_set_style_text_color(label_raw, UiTheme::c().muted, 0); 
    lv_obj_set_style_text_font(label_raw, &lv_font_montserrat_16, 0); 
    lv_label_set_text(label_raw, "RAW: 0"); 
    lv_obj_align_to(label_raw, label_avg, LV_ALIGN_OUT_LEFT_MID, -40, 0); 
    
    label_limit = lv_label_create(scr); 
    lv_obj_set_style_text_color(label_limit, UiTheme::c().muted, 0); 
    lv_obj_set_style_text_font(label_limit, &lv_font_montserrat_16, 0); 
    lv_label_set_text_fmt(label_limit, tr(StrId::CatLimitFmt), thresholdVal); 
    lv_obj_align_to(label_limit, label_avg, LV_ALIGN_OUT_RIGHT_MID, 40, 0); 

    chart = lv_chart_create(scr); 
    lv_obj_set_size(chart, 600, 180); 
    lv_obj_align(chart, LV_ALIGN_TOP_MID, -20, 280); 
    lv_chart_set_type(chart, LV_CHART_TYPE_LINE); 
    lv_chart_set_point_count(chart, 100); 
    
    lv_obj_set_style_width(chart, 0, LV_PART_INDICATOR); 
    lv_obj_set_style_height(chart, 0, LV_PART_INDICATOR); 
    
    lv_obj_set_style_pad_all(chart, 0, LV_PART_MAIN); 
    lv_obj_set_style_bg_opa(chart, 0, 0); 
    lv_obj_set_style_border_width(chart, 0, LV_PART_MAIN); 
    lv_obj_set_style_line_color(chart, UiTheme::c().divider, LV_PART_MAIN); 
    lv_chart_set_div_line_count(chart, 3, 5); 
    
    ser_avg = lv_chart_add_series(chart, c.accent, LV_CHART_AXIS_PRIMARY_Y); 
    lv_chart_set_all_value(chart, ser_avg, LV_CHART_POINT_NONE); 
    lv_obj_add_event_cb(chart, chart_event_cb, LV_EVENT_CLICKED, NULL);
    
    label_legend = lv_label_create(scr); updateLegendText(); 
    lv_obj_set_style_text_font(label_legend, &lv_font_montserrat_16, 0); 
    lv_obj_set_style_text_color(label_legend, UiTheme::c().muted, 0); 
    lv_obj_set_style_text_align(label_legend, LV_TEXT_ALIGN_CENTER, 0); 
    lv_obj_align_to(label_legend, chart, LV_ALIGN_OUT_RIGHT_MID, 15, 0); 
    
    label_latest_val = lv_label_create(scr); 
    lv_label_set_text(label_latest_val, "0"); 
    lv_obj_set_style_text_font(label_latest_val, &lv_font_montserrat_20, 0); 
    lv_obj_set_style_text_color(label_latest_val, c.accent, 0); 
    lv_obj_set_style_bg_color(label_latest_val, c.surface2, 0); 
    lv_obj_set_style_bg_opa(label_latest_val, 220, 0); 
    lv_obj_set_style_pad_all(label_latest_val, 8, 0); 
    lv_obj_set_style_radius(label_latest_val, 10, 0); 
    lv_obj_add_flag(label_latest_val, LV_OBJ_FLAG_HIDDEN);
    
    btn_auto_fit = lv_btn_create(scr); 
    lv_obj_set_size(btn_auto_fit, 200, 50); 
    SettingsUi::styleButton(btn_auto_fit, SettingsUi::Btn::Primary); 
    lv_obj_add_event_cb(btn_auto_fit, btn_auto_fit_event_cb, LV_EVENT_CLICKED, NULL); 
    lv_obj_t * label_auto_fit = lv_label_create(btn_auto_fit); 
    lv_label_set_text(label_auto_fit, tr(StrId::CatAutoFit)); 
    lv_obj_set_style_text_font(label_auto_fit, &lv_font_montserrat_20, 0); 
    lv_obj_center(label_auto_fit); 
    lv_obj_add_flag(btn_auto_fit, LV_OBJ_FLAG_HIDDEN); 
    
    for (int i = 0; i <= 6; i++) { 
        tick_y[i] = lv_label_create(scr); 
        lv_obj_set_style_text_font(tick_y[i], &lv_font_montserrat_16, 0); 
        lv_obj_set_style_text_color(tick_y[i], UiTheme::c().muted, 0); 
        lv_obj_add_flag(tick_y[i], LV_OBJ_FLAG_HIDDEN); 
        
        tick_x[i] = lv_label_create(scr); 
        lv_obj_set_style_text_font(tick_x[i], &lv_font_montserrat_16, 0); 
        lv_obj_set_width(tick_x[i], 80); 
        lv_obj_set_style_text_align(tick_x[i], LV_TEXT_ALIGN_CENTER, 0); 
        lv_obj_set_style_text_color(tick_x[i], UiTheme::c().muted, 0); 
        lv_obj_add_flag(tick_x[i], LV_OBJ_FLAG_HIDDEN); 
    }

    cat_cont = lv_obj_create(scr); 
    lv_obj_set_size(cat_cont, 108, 96); 
    lv_obj_set_style_bg_opa(cat_cont, 0, 0); 
    lv_obj_set_style_border_width(cat_cont, 0, 0); 
    lv_obj_add_flag(cat_cont, LV_OBJ_FLAG_OVERFLOW_VISIBLE); 
    lv_obj_set_style_pad_all(cat_cont, 0, 0); 
    lv_obj_align(cat_cont, LV_ALIGN_TOP_MID, ICON_RADAR_X, ICON_RADAR_Y); 
    
    static const lv_point_t cat_head[] = {{18,24}, {30,42}, {72,42}, {84,24}, {90,54}, {72,78}, {51,84}, {30,78}, {12,54}, {18,24}};
    static const lv_point_t eye_l[] = {{30,54}, {39,48}, {48,54}}; 
    static const lv_point_t eye_r[] = {{54,54}, {63,48}, {72,54}}; 
    static const lv_point_t mouth[] = {{57,66}, {51,72}, {45,66}};
    
    cat_line_head = lv_line_create(cat_cont); lv_line_set_points(cat_line_head, cat_head, 10); lv_obj_set_style_line_width(cat_line_head, 6, 0); lv_obj_set_style_line_rounded(cat_line_head, true, 0);
    cat_line_eye_l = lv_line_create(cat_cont); lv_line_set_points(cat_line_eye_l, eye_l, 3); lv_obj_set_style_line_width(cat_line_eye_l, 6, 0); 
    cat_line_eye_r = lv_line_create(cat_cont); lv_line_set_points(cat_line_eye_r, eye_r, 3); lv_obj_set_style_line_width(cat_line_eye_r, 6, 0); 
    cat_line_mouth = lv_line_create(cat_cont); lv_line_set_points(cat_line_mouth, mouth, 3); lv_obj_set_style_line_width(cat_line_mouth, 6, 0); 
    
    label_cat = lv_label_create(scr); 
    lv_label_set_text(label_cat, tr(StrId::SearchingDots)); 
    lv_obj_set_style_text_font(label_cat, &lv_font_montserrat_24, 0); 
    lv_obj_set_style_text_color(label_cat, TEXT_COLOR, 0);
    lv_obj_align(label_cat, LV_ALIGN_TOP_MID, ICON_RADAR_X, ICON_RADAR_Y + 100); 

    home_cont = lv_obj_create(scr); 
    lv_obj_set_size(home_cont, 108, 96); 
    lv_obj_set_style_bg_opa(home_cont, 0, 0); 
    lv_obj_set_style_border_width(home_cont, 0, 0); 
    lv_obj_add_flag(home_cont, LV_OBJ_FLAG_OVERFLOW_VISIBLE); 
    lv_obj_set_style_pad_all(home_cont, 0, 0); 
    lv_obj_align(home_cont, LV_ALIGN_TOP_MID, ICON_HA_X, ICON_HA_Y);
    lv_obj_add_flag(home_cont, LV_OBJ_FLAG_HIDDEN); 
    
    static const lv_point_t h_house[] = {{0, 42}, {54, 0}, {108, 42}, {108, 96}, {0, 96}, {0, 42}};
    lv_obj_t * l_house = lv_line_create(home_cont); lv_line_set_points(l_house, h_house, 6); lv_obj_set_style_line_width(l_house, 6, 0); lv_obj_set_style_line_color(l_house, UiTheme::c().ok, 0);
    static const lv_point_t h_cat_sit[] = {{72,96}, {36,96}, {36,72}, {42,48}, {36,30}, {45,39}, {63,39}, {72,30}, {66,48}, {72,72}, {72,96}};
    lv_obj_t * h_cat = lv_line_create(home_cont); lv_line_set_points(h_cat, h_cat_sit, 11); lv_obj_set_style_line_width(h_cat, 6, 0); lv_obj_set_style_line_color(h_cat, UiTheme::c().ok, 0); lv_obj_set_style_line_rounded(h_cat, true, 0);

    away_cont = lv_obj_create(scr); 
    lv_obj_set_size(away_cont, 108, 96); 
    lv_obj_set_style_bg_opa(away_cont, 0, 0); 
    lv_obj_set_style_border_width(away_cont, 0, 0); 
    lv_obj_add_flag(away_cont, LV_OBJ_FLAG_OVERFLOW_VISIBLE); 
    lv_obj_set_style_pad_all(away_cont, 0, 0); 
    lv_obj_align(away_cont, LV_ALIGN_TOP_MID, ICON_HA_X, ICON_HA_Y); 
    lv_obj_add_flag(away_cont, LV_OBJ_FLAG_HIDDEN); 
    
    static const lv_point_t a_tree1[] = {{9,84}, {9,42}, {0,42}, {9,12}, {18,42}, {9,42}}; 
    static const lv_point_t a_tree2[] = {{99,84}, {99,42}, {90,42}, {99,12}, {108,42}, {99,42}};
    static const lv_point_t a_cat_walk[] = {{30,48}, {36,66}, {51,66}, {63,60}, {66,51}, {72,51}, {78,60}, {72,69}, {72,84}, {66,84}, {66,75}, {51,75}, {51,84}, {45,84}, {45,75}, {36,66}};
    
    lv_obj_t * l_t1 = lv_line_create(away_cont); lv_line_set_points(l_t1, a_tree1, 6); lv_obj_set_style_line_width(l_t1, 6, 0); lv_obj_set_style_line_color(l_t1, UiTheme::c().warn, 0);
    lv_obj_t * l_t2 = lv_line_create(away_cont); lv_line_set_points(l_t2, a_tree2, 6); lv_obj_set_style_line_width(l_t2, 6, 0); lv_obj_set_style_line_color(l_t2, UiTheme::c().warn, 0);
    lv_obj_t * l_acat = lv_line_create(away_cont); lv_line_set_points(l_acat, a_cat_walk, 16); lv_obj_set_style_line_width(l_acat, 6, 0); lv_obj_set_style_line_color(l_acat, UiTheme::c().warn, 0); lv_obj_set_style_line_rounded(l_acat, true, 0);
    
    label_ha_tracker = lv_label_create(scr); 
    lv_label_set_text(label_ha_tracker, tr(StrId::CatLoadHa)); 
    lv_obj_set_style_text_font(label_ha_tracker, &lv_font_montserrat_24, 0); 
    lv_obj_align(label_ha_tracker, LV_ALIGN_TOP_MID, ICON_HA_X, ICON_HA_Y + 100); 
    lv_obj_set_style_text_color(label_ha_tracker, UiTheme::c().muted, 0);

    btn_mute = lv_btn_create(scr); 
    lv_obj_set_size(btn_mute, 600, 80); 
    lv_obj_align(btn_mute, LV_ALIGN_BOTTOM_MID, 0, -40); 
    lv_obj_set_style_shadow_width(btn_mute, 0, 0); 
    lv_obj_add_event_cb(btn_mute, btn_mute_event_cb, LV_EVENT_CLICKED, NULL); 
    
    lv_obj_t * label_mute = lv_label_create(btn_mute); 
    lv_label_set_text(label_mute, tr(StrId::LoadingDots)); 
    lv_obj_set_style_text_font(label_mute, &lv_font_montserrat_24, 0); 
    lv_obj_center(label_mute);

    btn_lola = lv_btn_create(scr);
    lv_obj_set_size(btn_lola, 200, 62);
    lv_obj_align(btn_lola, LV_ALIGN_BOTTOM_RIGHT, -26, -49);
    lv_obj_set_style_bg_color(btn_lola, lv_color_hex(0xFFB703), 0);
    lv_obj_set_style_bg_opa(btn_lola, LV_OPA_COVER, 0);
    lv_obj_set_style_radius(btn_lola, 20, 0);
    lv_obj_set_style_shadow_width(btn_lola, 0, 0);
    lv_obj_set_style_border_width(btn_lola, 2, 0);
    lv_obj_set_style_border_color(btn_lola, lv_color_hex(0xFFF1C1), 0);
    lv_obj_add_event_cb(btn_lola, [](lv_event_t * e) {
        if (lv_event_get_code(e) == LV_EVENT_CLICKED) {
            gui.switchScreen(SCREEN_GAME_LAUNCHER, LV_SCR_LOAD_ANIM_NONE);
        }
    }, LV_EVENT_CLICKED, NULL);

    lv_obj_t * lbl_lola = lv_label_create(btn_lola);
    lv_label_set_text(lbl_lola, LV_SYMBOL_PLAY " Spiele");
    lv_obj_set_style_text_font(lbl_lola, &lv_font_montserrat_20, 0);
    lv_obj_set_style_text_color(lbl_lola, lv_color_hex(0x1E1B18), 0);
    lv_obj_center(lbl_lola);

    chart_expanded = false;
    return scr;
}

void ViewCatMat::update() {
    if (gui.getCurrentScreen() != SCREEN_CATMAT) return;

    if (s_lastGraphMode != currentGraphMode) { updateLegendText(); s_lastGraphMode = currentGraphMode; }

    ViewTopbar_Update();

    int curBtnState = alarmActive ? (catAlarmAcked ? 4 : 3) : (disconnectAlarmActive ? (catAlarmAcked ? 6 : 5) : (isArmed ? 2 : 1));
    const char* targetBtnText = "";

    bool fastBlink = (millis() % 600 < 300);

    // Ruhe und Scharf folgen dem Farbschema; Alarm- und Offline-Zustaende
    // (blinkend) bleiben bewusst in beiden Modi gleich.
    const UiColors& c = UiTheme::c();
    lv_color_t btnBg = c.surface2;
    lv_color_t btnText = c.text;
    const lv_color_t white = lv_color_white();

    switch(curBtnState) {
        case 1: targetBtnText = tr(StrId::CatBtnEnable); break;
        case 2: targetBtnText = tr(StrId::CatBtnDisable); btnBg = c.primary; btnText = c.onPrimary; break;
        case 3: targetBtnText = tr(StrId::CatBtnMute); btnBg = lv_color_hex(fastBlink ? 0xFF0000 : 0x660000); btnText = white; break;
        case 4: targetBtnText = tr(StrId::CatBtnReset); btnBg = lv_color_hex(0xFF8800); btnText = white; break;
        case 5: targetBtnText = tr(StrId::CatBtnOfflineMute); btnBg = lv_color_hex(fastBlink ? 0x0000FF : 0x000055); btnText = white; break;
        case 6: targetBtnText = tr(StrId::CatBtnOfflineIgnore); btnBg = lv_color_hex(0x0088CC); btnText = white; break;
    }
    const uint32_t targetBtnColor = lv_color_to32(btnBg) & 0xFFFFFF;

    if (s_lastBtnStateForText != curBtnState) {
        lv_label_set_text(lv_obj_get_child(btn_mute, 0), targetBtnText);
        s_lastBtnStateForText = curBtnState;
    }
    if (s_lastBtnColor != targetBtnColor) {
        lv_obj_set_style_bg_color(btn_mute, btnBg, 0);
        lv_obj_set_style_text_color(btn_mute, btnText, 0);
        s_lastBtnColor = targetBtnColor;
    }

    static uint32_t lastChartUpdate = 0;
    if (millis() - lastChartUpdate > 1000) { lastChartUpdate = millis(); chartNeedsUpdate = true; }
    if (chartNeedsUpdate) { updateChartData(); chartNeedsUpdate = false; }
    lv_label_set_text_fmt(label_limit, tr(StrId::CatLimitFmt), thresholdVal);

    if (isTrackerMode) {
        if (millis() - lastCatSeenTime > 5000) lv_label_set_text(label_pressure, tr(StrId::SearchingDots)); else lv_label_set_text_fmt(label_pressure, "%d dBm", catRssi);
        lv_label_set_text(label_status, tr(StrId::CatRadarActive));
        lv_obj_add_flag(label_avg, LV_OBJ_FLAG_HIDDEN); lv_obj_add_flag(label_raw, LV_OBJ_FLAG_HIDDEN); lv_obj_add_flag(label_limit, LV_OBJ_FLAG_HIDDEN); lv_obj_add_flag(chart, LV_OBJ_FLAG_HIDDEN); lv_obj_add_flag(label_legend, LV_OBJ_FLAG_HIDDEN);
    } else {
        if (!chart_expanded) { lv_obj_clear_flag(label_avg, LV_OBJ_FLAG_HIDDEN); lv_obj_clear_flag(label_raw, LV_OBJ_FLAG_HIDDEN); lv_obj_clear_flag(label_limit, LV_OBJ_FLAG_HIDDEN); lv_obj_clear_flag(chart, LV_OBJ_FLAG_HIDDEN); lv_obj_clear_flag(label_legend, LV_OBJ_FLAG_HIDDEN); }

        if (s_currentPressure != currentPressure || s_rawPressure != rawPressure) {
            if (!matEnabled) { lv_label_set_text(label_pressure, tr(StrId::Off)); lv_label_set_text(label_avg, tr(StrId::CatDisabledUpper)); lv_label_set_text(label_raw, "RAW: --"); } 
            else if (connected) {
                lv_label_set_text_fmt(label_pressure, "%d", currentPressure);
                if (catAlarmAcked) lv_label_set_text(label_avg, tr(StrId::CatMutedUpper));
                else lv_label_set_text_fmt(label_avg, tr(StrId::CatAvgZeroFmt), currentAvg);
                lv_label_set_text_fmt(label_raw, "RAW: %d", rawPressure);
            }
            else { lv_label_set_text(label_pressure, "- - -"); lv_label_set_text(label_avg, fastBlink ? tr(StrId::ConnectingDots) : ""); lv_label_set_text(label_raw, "RAW: --"); }
            lv_obj_set_style_text_color(label_pressure, TEXT_COLOR, 0); lv_obj_set_style_text_color(label_avg, TEXT_COLOR, 0);
            s_currentPressure = currentPressure; s_rawPressure = rawPressure;
        }
        
        // --- NEU: Status Anzeige basierend auf Datenquelle ---
        char statusStr[64] = "";
        if (useMqttForMat) {
            if (millis() - proxyLastUpdate > 15000) {
                snprintf(statusStr, sizeof(statusStr), "%s", tr(StrId::CatProxyOffline));
            } else {
                snprintf(statusStr, sizeof(statusStr), tr(StrId::CatProxyFmt), proxyStatusMsg.c_str());
            }
        } else {
            if (matEnabled && kippyEnabled) { snprintf(statusStr, sizeof(statusStr), tr(StrId::CatMatKippyFmt), connected ? tr(StrId::CatOk) : tr(StrId::CatSearchingShort), (lastCatSeenTime == 0 || millis() - lastCatSeenTime > 20000) ? tr(StrId::CatAbsent) : tr(StrId::CatPresent)); } 
            else if (matEnabled) { snprintf(statusStr, sizeof(statusStr), tr(StrId::CatMatFmt), connected ? tr(StrId::Connected) : tr(StrId::SearchingDots)); } 
            else if (kippyEnabled) { snprintf(statusStr, sizeof(statusStr), tr(StrId::CatKippyFmt), (lastCatSeenTime == 0 || millis() - lastCatSeenTime > 20000) ? tr(StrId::CatAbsent) : tr(StrId::CatPresent)); } 
            else { snprintf(statusStr, sizeof(statusStr), "%s", tr(StrId::CatBleDisabled)); }
        }
        lv_label_set_text(label_status, statusStr); 
        lv_obj_set_style_text_color(label_status, TEXT_COLOR, 0); 
    }
    
    int curCatState = 0;
    if (!kippyEnabled) curCatState = 0; 
    else if (lastCatSeenTime == 0 || millis() - lastCatSeenTime > 20000) curCatState = 1; 
    else if (catRssi > -75) curCatState = 2; 
    else if (catRssi > -85) curCatState = 3; 
    else curCatState = 4;

    if (s_catStateUi != curCatState || (curCatState > 1 && s_catRssi != catRssi)) {
        // Signalampel ueber Rollenfarben, damit sie auch im hellen Modus
        // lesbar bleibt (reines Gelb/Gruen verschwindet auf Weiss).
        lv_color_t tc = c.muted;
        if (curCatState == 0) lv_label_set_text(label_cat, tr(StrId::Off));
        else if (curCatState == 1) lv_label_set_text(label_cat, tr(StrId::CatAbsent));
        else if (curCatState == 2) { tc = c.ok;     lv_label_set_text_fmt(label_cat, tr(StrId::CatNearFmt), catRssi); }
        else if (curCatState == 3) { tc = c.warn;   lv_label_set_text_fmt(label_cat, tr(StrId::CatMidFmt), catRssi); }
        else if (curCatState == 4) { tc = c.danger; lv_label_set_text_fmt(label_cat, tr(StrId::CatFarFmt), catRssi); }
        
        set_cat_color(tc); lv_obj_set_style_text_color(label_cat, tc, 0);
        if (!chart_expanded) { lv_obj_clear_flag(cat_cont, LV_OBJ_FLAG_HIDDEN); lv_obj_clear_flag(label_cat, LV_OBJ_FLAG_HIDDEN); }
        s_catStateUi = curCatState; s_catRssi = catRssi;
    }

    int curHaTrackerState = (!wifiEnabled) ? 1 : ((!isTrackerDataValid || WiFi.status() != WL_CONNECTED) ? 2 : (isCatAtHome ? 3 : 4));
    if (s_haTrackerState != curHaTrackerState) {
        if (!chart_expanded) {
            if (curHaTrackerState == 1) { lv_label_set_text(label_ha_tracker, tr(StrId::NavStatusWifiOff)); lv_obj_set_style_text_color(label_ha_tracker, UiTheme::c().muted, 0); lv_obj_add_flag(home_cont, LV_OBJ_FLAG_HIDDEN); lv_obj_add_flag(away_cont, LV_OBJ_FLAG_HIDDEN); }
            else if (curHaTrackerState == 2) { lv_label_set_text(label_ha_tracker, tr(StrId::CatLoadHa)); lv_obj_set_style_text_color(label_ha_tracker, UiTheme::c().muted, 0); lv_obj_add_flag(home_cont, LV_OBJ_FLAG_HIDDEN); lv_obj_add_flag(away_cont, LV_OBJ_FLAG_HIDDEN); }
            else if (curHaTrackerState == 3) { lv_label_set_text(label_ha_tracker, tr(StrId::HaSensorStateHome)); lv_obj_set_style_text_color(label_ha_tracker, UiTheme::c().ok, 0); lv_obj_clear_flag(home_cont, LV_OBJ_FLAG_HIDDEN); lv_obj_add_flag(away_cont, LV_OBJ_FLAG_HIDDEN); }
            else { lv_label_set_text(label_ha_tracker, tr(StrId::HaSensorStateAway)); lv_obj_set_style_text_color(label_ha_tracker, UiTheme::c().warn, 0); lv_obj_add_flag(home_cont, LV_OBJ_FLAG_HIDDEN); lv_obj_clear_flag(away_cont, LV_OBJ_FLAG_HIDDEN); }
        }
        s_haTrackerState = curHaTrackerState;
    }
}