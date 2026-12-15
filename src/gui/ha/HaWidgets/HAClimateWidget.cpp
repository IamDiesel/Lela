#include "HAClimateWidget.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "UIHelper.h"
#include "HaWebsocketLogic.h"

HAClimateWidget::HAClimateWidget(lv_obj_t* parent, int tab_idx, String type, String entity, int x, int y, int w, int h, const char* name, const char* mdi_icon, const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {

    current_target = 21.0f;

    lbl_current_temp = lv_label_create(container);
    lv_obj_set_style_text_font(lbl_current_temp, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(lbl_current_temp, UiTheme::c().text, 0);
    lv_obj_align(lbl_current_temp, LV_ALIGN_BOTTOM_LEFT, 12, -12);
    lv_label_set_text(lbl_current_temp, "--.-°C");

    btn_minus = lv_btn_create(container);
    lv_obj_set_size(btn_minus, 44, 44);
    lv_obj_align(btn_minus, LV_ALIGN_RIGHT_MID, -118, -8);
    UIHelper::stylePillButton(btn_minus, 0x555555, false);
    lv_obj_add_event_cb(btn_minus, btn_event_cb, LV_EVENT_CLICKED, this);
    lv_obj_t* lbl_m = lv_label_create(btn_minus);
    lv_label_set_text(lbl_m, LV_SYMBOL_MINUS);
    lv_obj_center(lbl_m);

    lbl_target_temp = lv_label_create(container);
    lv_obj_set_style_text_font(lbl_target_temp, &lv_font_montserrat_20, 0);
    lv_obj_set_style_text_color(lbl_target_temp, lv_color_hex(HaTheme::roleColor(HaColorRole::Sensor)), 0);
    lv_obj_align(lbl_target_temp, LV_ALIGN_RIGHT_MID, -64, -8);
    lv_label_set_text(lbl_target_temp, "--.-");

    btn_plus = lv_btn_create(container);
    lv_obj_set_size(btn_plus, 44, 44);
    lv_obj_align(btn_plus, LV_ALIGN_RIGHT_MID, -10, -8);
    UIHelper::stylePillButton(btn_plus, 0x555555, false);
    lv_obj_add_event_cb(btn_plus, btn_event_cb, LV_EVENT_CLICKED, this);
    lv_obj_t* lbl_p = lv_label_create(btn_plus);
    lv_label_set_text(lbl_p, LV_SYMBOL_PLUS);
    lv_obj_center(lbl_p);

    btn_mode = lv_btn_create(container);
    lv_obj_set_size(btn_mode, 108, 32);
    lv_obj_align(btn_mode, LV_ALIGN_BOTTOM_RIGHT, -28, -8);
    UIHelper::stylePillButton(btn_mode, 0x555555, false);
    lv_obj_add_event_cb(btn_mode, btn_event_cb, LV_EVENT_CLICKED, this);
    lbl_mode = lv_label_create(btn_mode);
    lv_obj_set_style_text_font(lbl_mode, &lv_font_montserrat_14, 0);
    lv_label_set_text(lbl_mode, "mode");
    lv_obj_center(lbl_mode);

    updateState("unknown");
}

void HAClimateWidget::updateState(String state) {
    HAWidget::updateState(state);

    const bool unavail = (state == "unavailable");
    float cur_temp = HaWebsocketLogic_GetCurrentTemperature(entity_id);
    if (!unavail && cur_temp > -90.0f) {
        lv_label_set_text_fmt(lbl_current_temp, "%.1f°C", cur_temp);
    } else {
        lv_label_set_text(lbl_current_temp, "--.-°C");
    }

    if (!remoteUpdatesHeld()) {
        float tgt_temp = HaWebsocketLogic_GetTargetTemperature(entity_id);
        if (tgt_temp > -90.0f) {
            current_target = tgt_temp;
            lv_label_set_text_fmt(lbl_target_temp, "%.1f", current_target);
        }
        lv_label_set_text(lbl_mode, unavail ? "--" : state.c_str());
    }

    bool active = true;
    uint32_t accent = HaTheme::roleColor(HaColorRole::Neutral);
    if (state == "heat")      accent = HaTheme::roleColor(HaColorRole::Heat);
    else if (state == "cool") accent = HaTheme::roleColor(HaColorRole::Cool);
    else if (state == "auto" || state == "heat_cool") accent = HaTheme::roleColor(HaColorRole::Ok);
    else { active = false; accent = roleColorOffOr(HaColorRole::Neutral); }

    if (hasCustomColorOn() && active) accent = roleColorOnOr(HaColorRole::Heat);
    applyCardStyle(active, accent, unavail);
    lv_obj_set_style_text_color(lbl_target_temp, lv_color_hex(active ? accent : HaTheme::roleColor(HaColorRole::Sensor)), 0);
}

void HAClimateWidget::btn_event_cb(lv_event_t * e) {
    if (HAWidget::editModeActive) return;

    HAClimateWidget* w = (HAClimateWidget*)lv_event_get_user_data(e);
    lv_obj_t* btn = lv_event_get_target(e);
    if (!HaWebsocketLogic_IsEntityLive(w->getEntityId())) return;

    if (btn == w->btn_plus || btn == w->btn_minus) {
        float step = HaWebsocketLogic_GetStep(w->getEntityId());
        if (step <= 0.0f) step = 0.5f;

        if (btn == w->btn_plus) w->current_target += step;
        if (btn == w->btn_minus) w->current_target -= step;

        const float mn = HaWebsocketLogic_GetMin(w->getEntityId());
        const float mx = HaWebsocketLogic_GetMax(w->getEntityId());
        if (mx > mn) {
            if (w->current_target < mn) w->current_target = mn;
            if (w->current_target > mx) w->current_target = mx;
        }

        w->holdRemoteUpdates();
        lv_label_set_text_fmt(w->lbl_target_temp, "%.1f", w->current_target);
        HaWebsocketLogic_CallClimateSetTemperature(w->getEntityId(), w->current_target);
    } else if (btn == w->btn_mode) {
        std::vector<String> opts = w->optionsOrBaked();
        if (!opts.empty()) {
            String current_mode = lv_label_get_text(w->lbl_mode);
            int idx = -1;
            for (size_t i = 0; i < opts.size(); i++) {
                if (opts[i] == current_mode) { idx = (int)i; break; }
            }
            idx = (idx + 1) % (int)opts.size();
            String new_mode = opts[idx];
            w->holdRemoteUpdates();
            lv_label_set_text(w->lbl_mode, new_mode.c_str());
            HaWebsocketLogic_CallClimateSetHvacMode(w->getEntityId(), new_mode);
        }
    }
}

void HAClimateWidget::onClick() {}
