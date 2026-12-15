#include "HAWaterHeaterWidget.h"
#include "HaWebsocketLogic.h"
#include "HaPsramAllocator.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "UiSound.h"
#include "UIHelper.h"
#include "I18n.h"
#include <math.h>

HAWaterHeaterWidget::HAWaterHeaterWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                                         int x, int y, int w, int h,
                                         const char* name, const char* mdi_icon,
                                         const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {

    if (String(mdi_icon).length() == 0 && icon_label) {
        lv_label_set_text(icon_label, getSafeIcon("mdi:water-boiler").c_str());
    }

    lbl_current_temp = lv_label_create(container);
    lv_obj_set_style_text_font(lbl_current_temp, &lv_font_montserrat_20, 0);
    lv_obj_set_style_text_color(lbl_current_temp, UiTheme::c().text, 0);
    lv_label_set_text(lbl_current_temp, "--°C");

    lbl_away = lv_label_create(container);
    lv_obj_set_style_text_font(lbl_away, &lv_font_montserrat_12, 0);
    lv_obj_set_style_text_color(lbl_away, lv_color_hex(HaTheme::roleColor(HaColorRole::Cool)), 0);
    lv_label_set_text(lbl_away, tr(StrId::HaSensorStateAway));
    lv_obj_add_flag(lbl_away, LV_OBJ_FLAG_HIDDEN);

    btn_minus = lv_btn_create(container);
    lv_obj_set_size(btn_minus, 44, 44);
    UIHelper::stylePillButton(btn_minus, 0x555555, false);
    lv_obj_add_event_cb(btn_minus, btn_event_cb, LV_EVENT_CLICKED, this);
    UiSound_AttachClick(btn_minus);
    lv_obj_t* lbl_m = lv_label_create(btn_minus);
    lv_label_set_text(lbl_m, LV_SYMBOL_MINUS);
    lv_obj_center(lbl_m);

    lbl_target_temp = lv_label_create(container);
    lv_obj_set_style_text_font(lbl_target_temp, &lv_font_montserrat_20, 0);
    lv_obj_set_style_text_color(lbl_target_temp, lv_color_hex(HaTheme::roleColor(HaColorRole::Heat)), 0);
    lv_label_set_text(lbl_target_temp, "--°C");

    btn_plus = lv_btn_create(container);
    lv_obj_set_size(btn_plus, 44, 44);
    UIHelper::stylePillButton(btn_plus, 0x555555, false);
    lv_obj_add_event_cb(btn_plus, btn_event_cb, LV_EVENT_CLICKED, this);
    UiSound_AttachClick(btn_plus);
    lv_obj_t* lbl_p = lv_label_create(btn_plus);
    lv_label_set_text(lbl_p, LV_SYMBOL_PLUS);
    lv_obj_center(lbl_p);

    btn_mode = lv_btn_create(container);
    lv_obj_set_size(btn_mode, 132, 44);
    UIHelper::stylePillButton(btn_mode, 0x555555, false);
    lv_obj_add_event_cb(btn_mode, btn_event_cb, LV_EVENT_CLICKED, this);
    UiSound_AttachClick(btn_mode);
    lbl_mode = lv_label_create(btn_mode);
    lv_obj_set_style_text_font(lbl_mode, &lv_font_montserrat_14, 0);
    lv_label_set_long_mode(lbl_mode, LV_LABEL_LONG_DOT);
    lv_obj_set_width(lbl_mode, 114);
    lv_obj_set_style_text_align(lbl_mode, LV_TEXT_ALIGN_CENTER, 0);
    lv_label_set_text(lbl_mode, "--");
    lv_obj_center(lbl_mode);

    relayout();
    updateState("unknown");
}

void HAWaterHeaterWidget::relayout() {
    if (!container) return;
    const int w = getW();
    const WidgetSizeClass sc = sizeClass();

    if (sc == WidgetSizeClass::Compact) {
        lv_obj_add_flag(btn_minus, LV_OBJ_FLAG_HIDDEN);
        lv_obj_add_flag(btn_plus, LV_OBJ_FLAG_HIDDEN);
        lv_obj_add_flag(btn_mode, LV_OBJ_FLAG_HIDDEN);

        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 10, 8);
        lv_obj_set_style_text_font(lbl_target_temp, &lv_font_montserrat_20, 0);
        lv_obj_align(lbl_target_temp, LV_ALIGN_TOP_RIGHT, -10, 8);
        lv_obj_set_style_text_font(lbl_current_temp, &lv_font_montserrat_12, 0);
        lv_obj_align(lbl_current_temp, LV_ALIGN_TOP_RIGHT, -10, 34);
        lv_obj_align(lbl_away, LV_ALIGN_TOP_RIGHT, -10, 50);

        if (name_label) {
            lv_obj_set_width(name_label, max(40, w - 16));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_CENTER, 0);
            lv_obj_align(name_label, LV_ALIGN_BOTTOM_MID, 0, -6);
        }
        if (sub_label) {
            lv_obj_set_width(sub_label, max(40, w - 16));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_CENTER, 0);
            lv_obj_align(sub_label, LV_ALIGN_BOTTOM_MID, 0, -24);
        }
    } else if (sc == WidgetSizeClass::Wide) {
        lv_obj_clear_flag(btn_minus, LV_OBJ_FLAG_HIDDEN);
        lv_obj_clear_flag(btn_plus, LV_OBJ_FLAG_HIDDEN);
        lv_obj_clear_flag(btn_mode, LV_OBJ_FLAG_HIDDEN);
        setSubText("");

        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 10, 8);
        lv_obj_set_style_text_font(lbl_current_temp, &lv_font_montserrat_20, 0);
        lv_obj_align(lbl_current_temp, LV_ALIGN_TOP_LEFT, 68, 10);
        lv_obj_align(lbl_away, LV_ALIGN_TOP_LEFT, 68, 36);

        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 180));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_BOTTOM_LEFT, 12, -10);
        }

        lv_obj_set_size(btn_minus, 44, 44);
        lv_obj_set_size(btn_plus, 44, 44);
        lv_obj_align(btn_minus, LV_ALIGN_TOP_RIGHT, -118, 6);
        lv_obj_set_style_text_font(lbl_target_temp, &lv_font_montserrat_20, 0);
        lv_obj_align(lbl_target_temp, LV_ALIGN_TOP_RIGHT, -62, 16);
        lv_obj_align(btn_plus, LV_ALIGN_TOP_RIGHT, -10, 6);

        lv_obj_set_size(btn_mode, 152, 44);
        lv_obj_set_width(lbl_mode, 134);
        lv_obj_align(btn_mode, LV_ALIGN_BOTTOM_RIGHT, -10, -6);
    } else {
        lv_obj_clear_flag(btn_minus, LV_OBJ_FLAG_HIDDEN);
        lv_obj_clear_flag(btn_plus, LV_OBJ_FLAG_HIDDEN);
        lv_obj_clear_flag(btn_mode, LV_OBJ_FLAG_HIDDEN);
        setSubText("");

        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 14, 14);
        lv_obj_set_style_text_font(lbl_current_temp, &lv_font_montserrat_28, 0);
        lv_obj_align(lbl_current_temp, LV_ALIGN_TOP_LEFT, 76, 16);
        lv_obj_align(lbl_away, LV_ALIGN_TOP_LEFT, 76, 50);

        lv_obj_set_size(btn_minus, 48, 48);
        lv_obj_set_size(btn_plus, 48, 48);
        lv_obj_align(btn_minus, LV_ALIGN_RIGHT_MID, -138, 0);
        lv_obj_set_style_text_font(lbl_target_temp, &lv_font_montserrat_24, 0);
        lv_obj_align(lbl_target_temp, LV_ALIGN_RIGHT_MID, -72, 0);
        lv_obj_align(btn_plus, LV_ALIGN_RIGHT_MID, -14, 0);

        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 180));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_BOTTOM_LEFT, 14, -16);
        }

        lv_obj_set_size(btn_mode, 140, 44);
        lv_obj_set_width(lbl_mode, 122);
        lv_obj_align(btn_mode, LV_ALIGN_BOTTOM_RIGHT, -14, -12);
    }
}

void HAWaterHeaterWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
}

void HAWaterHeaterWidget::updateState(String state) {
    HAWidget::updateState(state);

    const bool unavail = isStateUnavailable(state);
    const float curTemp = HaWebsocketLogic_GetAttrFloat(entity_id, "current_temperature", NAN);
    if (!unavail && !isnan(curTemp)) {
        lv_label_set_text_fmt(lbl_current_temp, "%.0f°C", curTemp);
    } else {
        lv_label_set_text(lbl_current_temp, "--°C");
    }

    if (!remoteUpdatesHeld()) {
        const float tgtTemp = HaWebsocketLogic_GetAttrFloat(entity_id, "temperature", NAN);
        if (!unavail && !isnan(tgtTemp)) {
            current_target = tgtTemp;
            lv_label_set_text_fmt(lbl_target_temp, "%.0f°C", current_target);
        } else if (unavail) {
            lv_label_set_text(lbl_target_temp, "--°C");
        }
        lv_label_set_text(lbl_mode, unavail ? "--" : state.c_str());
    }

    const String awayStr = HaWebsocketLogic_GetAttrString(entity_id, "away_mode", "");
    const bool isAway = (!unavail) && (awayStr == "on" || awayStr == "true" ||
                                       HaWebsocketLogic_GetAttrBool(entity_id, "away_mode", false));
    if (isAway) lv_obj_clear_flag(lbl_away, LV_OBJ_FLAG_HIDDEN);
    else        lv_obj_add_flag(lbl_away, LV_OBJ_FLAG_HIDDEN);

    const bool active = (!unavail && state != "off");
    uint32_t accent = active ? roleColorOnOr(HaColorRole::Heat) : roleColorOffOr(HaColorRole::Neutral);
    if (active && state == "eco" && !hasCustomColorOn()) {
        accent = HaTheme::roleColor(HaColorRole::Ok);
    }

    applyCardStyle(active, accent, unavail);
    lv_obj_set_style_text_color(lbl_target_temp,
        lv_color_hex(active ? accent : HaTheme::roleColor(HaColorRole::Sensor)), 0);

    if (sizeClass() == WidgetSizeClass::Compact) {
        setSubText(unavail ? "" : state, active ? accent : 0xFFFFFFFFu);
    } else {
        setSubText("");
    }
}

void HAWaterHeaterWidget::btn_event_cb(lv_event_t* e) {
    if (HAWidget::editModeActive) return;

    HAWaterHeaterWidget* w = (HAWaterHeaterWidget*)lv_event_get_user_data(e);
    if (!w) return;
    lv_obj_t* btn = lv_event_get_target(e);
    if (!HaWebsocketLogic_IsEntityLive(w->getEntityId())) return;

    if (btn == w->btn_plus || btn == w->btn_minus) {
        const float step = 1.0f;
        if (btn == w->btn_plus)  w->current_target += step;
        if (btn == w->btn_minus) w->current_target -= step;

        float mn = HaWebsocketLogic_GetAttrFloat(w->getEntityId(), "min_temp", 10.0f);
        float mx = HaWebsocketLogic_GetAttrFloat(w->getEntityId(), "max_temp", 85.0f);
        if (isnan(mn)) mn = 10.0f;
        if (isnan(mx)) mx = 85.0f;
        if (mx > mn) {
            if (w->current_target < mn) w->current_target = mn;
            if (w->current_target > mx) w->current_target = mx;
        }

        w->holdRemoteUpdates();
        lv_label_set_text_fmt(w->lbl_target_temp, "%.0f°C", w->current_target);

        JsonDocument doc(HaPsramAlloc());
        doc["temperature"] = w->current_target;
        String payload;
        serializeJson(doc, payload);
        HaWebsocketLogic_CallServiceWithData("water_heater", "set_temperature", w->getEntityId(), payload);
    } else if (btn == w->btn_mode) {
        std::vector<String> opts = HaWebsocketLogic_GetAttrStringList(w->getEntityId(), "operation_list");
        if (opts.empty()) opts = w->optionsOrBaked();
        if (opts.empty()) return;

        String cur = lv_label_get_text(w->lbl_mode);
        int idx = -1;
        for (size_t i = 0; i < opts.size(); i++) {
            if (opts[i] == cur) { idx = (int)i; break; }
        }
        idx = (idx + 1) % (int)opts.size();
        const String nextMode = opts[idx];

        w->holdRemoteUpdates();
        lv_label_set_text(w->lbl_mode, nextMode.c_str());

        JsonDocument doc(HaPsramAlloc());
        doc["operation_mode"] = nextMode;
        String payload;
        serializeJson(doc, payload);
        HaWebsocketLogic_CallServiceWithData("water_heater", "set_operation_mode", w->getEntityId(), payload);
    }
}

void HAWaterHeaterWidget::onClick() {
    runTapAction();
}
