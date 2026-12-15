#include "HAValveWidget.h"
#include "HaWebsocketLogic.h"
#include "HaPsramAllocator.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "UiSound.h"
#include "UIHelper.h"
#include "I18n.h"

HAValveWidget::HAValveWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                             int x, int y, int w, int h,
                             const char* name, const char* mdi_icon,
                             const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {

    if (String(mdi_icon).length() == 0 && icon_label) {
        lv_label_set_text(icon_label, getSafeIcon("mdi:valve").c_str());
    }

    const uint32_t col = roleColorOnOr(HaColorRole::Cool);

    pos_label = lv_label_create(container);
    lv_obj_set_style_text_font(pos_label, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(pos_label, UiTheme::c().text, 0);
    lv_label_set_text(pos_label, "--");

    slider = lv_slider_create(container);
    UiSound_AttachSlider(slider);
    lv_slider_set_range(slider, 0, 100);
    lv_obj_set_style_bg_color(slider, HaTheme::track(), LV_PART_MAIN);
    lv_obj_set_style_bg_color(slider, lv_color_hex(col), LV_PART_INDICATOR);
    lv_obj_set_style_bg_color(slider, lv_color_hex(col), LV_PART_KNOB);
    lv_obj_clear_flag(slider, LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_add_event_cb(slider, slider_event_cb, LV_EVENT_VALUE_CHANGED, this);
    lv_obj_add_event_cb(slider, slider_event_cb, LV_EVENT_RELEASED, this);

    btn_open = lv_btn_create(container);
    UIHelper::stylePillButton(btn_open, 0x555555, false);
    lv_obj_add_event_cb(btn_open, btn_event_cb, LV_EVENT_CLICKED, this);
    UiSound_AttachClick(btn_open);
    lv_obj_t* lbl_o = lv_label_create(btn_open);
    lv_label_set_text(lbl_o, LV_SYMBOL_UP);
    lv_obj_center(lbl_o);

    btn_stop = lv_btn_create(container);
    UIHelper::stylePillButton(btn_stop, HaTheme::roleColor(HaColorRole::Alert), true);
    lv_obj_add_event_cb(btn_stop, btn_event_cb, LV_EVENT_CLICKED, this);
    UiSound_AttachClick(btn_stop);
    lv_obj_t* lbl_s = lv_label_create(btn_stop);
    lv_label_set_text(lbl_s, LV_SYMBOL_PAUSE);
    lv_obj_center(lbl_s);

    btn_close = lv_btn_create(container);
    UIHelper::stylePillButton(btn_close, 0x555555, false);
    lv_obj_add_event_cb(btn_close, btn_event_cb, LV_EVENT_CLICKED, this);
    UiSound_AttachClick(btn_close);
    lv_obj_t* lbl_c = lv_label_create(btn_close);
    lv_label_set_text(lbl_c, LV_SYMBOL_DOWN);
    lv_obj_center(lbl_c);

    relayout();
    updateState("unknown");
}

void HAValveWidget::relayout() {
    if (!container) return;
    const int w = getW();
    const WidgetSizeClass sc = sizeClass();

    const bool showSlider = (sc != WidgetSizeClass::Compact) || has_position;

    if (sc == WidgetSizeClass::Compact) {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 8, 6);
        lv_obj_set_style_text_font(pos_label, &lv_font_montserrat_14, 0);
        lv_obj_align(pos_label, LV_ALIGN_TOP_RIGHT, -10, 8);

        if (name_label) {
            lv_obj_set_width(name_label, max(40, w - 74));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_RIGHT, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_RIGHT, -10, 28);
        }

        lv_obj_add_flag(slider, LV_OBJ_FLAG_HIDDEN);

        lv_obj_set_size(btn_open, 44, 44);
        lv_obj_set_size(btn_stop, 44, 44);
        lv_obj_set_size(btn_close, 44, 44);
        lv_obj_align(btn_open, LV_ALIGN_BOTTOM_LEFT, 8, -6);
        lv_obj_align(btn_stop, LV_ALIGN_BOTTOM_MID, 0, -6);
        lv_obj_align(btn_close, LV_ALIGN_BOTTOM_RIGHT, -8, -6);
    } else if (sc == WidgetSizeClass::Wide) {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 10, 6);
        lv_obj_set_style_text_font(pos_label, &lv_font_montserrat_14, 0);
        lv_obj_align(pos_label, LV_ALIGN_TOP_RIGHT, -12, 8);

        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 180));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 68, 8);
        }

        if (showSlider) {
            lv_obj_clear_flag(slider, LV_OBJ_FLAG_HIDDEN);
            lv_obj_set_size(slider, max(80, w - 88), 10);
            lv_obj_align(slider, LV_ALIGN_TOP_LEFT, 68, 34);
        } else {
            lv_obj_add_flag(slider, LV_OBJ_FLAG_HIDDEN);
        }

        lv_obj_set_size(btn_open, 68, 44);
        lv_obj_set_size(btn_stop, 68, 44);
        lv_obj_set_size(btn_close, 68, 44);
        lv_obj_align(btn_open, LV_ALIGN_BOTTOM_LEFT, 12, -6);
        lv_obj_align(btn_stop, LV_ALIGN_BOTTOM_MID, 0, -6);
        lv_obj_align(btn_close, LV_ALIGN_BOTTOM_RIGHT, -12, -6);
    } else {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 14, 12);
        lv_obj_set_style_text_font(pos_label, &lv_font_montserrat_20, 0);
        lv_obj_align(pos_label, LV_ALIGN_TOP_RIGHT, -14, 20);

        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 190));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 76, 18);
        }

        if (showSlider) {
            lv_obj_clear_flag(slider, LV_OBJ_FLAG_HIDDEN);
            lv_obj_set_size(slider, lv_pct(86), 14);
            lv_obj_align(slider, LV_ALIGN_CENTER, 0, 6);
        } else {
            lv_obj_add_flag(slider, LV_OBJ_FLAG_HIDDEN);
        }

        lv_obj_set_size(btn_open, 74, 48);
        lv_obj_set_size(btn_stop, 74, 48);
        lv_obj_set_size(btn_close, 74, 48);
        lv_obj_align(btn_open, LV_ALIGN_BOTTOM_LEFT, 14, -12);
        lv_obj_align(btn_stop, LV_ALIGN_BOTTOM_MID, 0, -12);
        lv_obj_align(btn_close, LV_ALIGN_BOTTOM_RIGHT, -14, -12);
    }
}

void HAValveWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
}

void HAValveWidget::updateState(String state) {
    HAWidget::updateState(state);

    const bool unavail = isStateUnavailable(state);
    const int pos = HaWebsocketLogic_GetAttrInt(entity_id, "current_position", -1);
    const uint32_t features = HaWebsocketLogic_GetSupportedFeatures(entity_id);
    const bool newHasPos = (pos >= 0 && pos <= 100) || ((features & 4u) != 0);
    if (newHasPos != has_position) {
        has_position = newHasPos;
        relayout();
    }

    const bool sliderBusy = lv_obj_has_state(slider, LV_STATE_PRESSED) || remoteUpdatesHeld();
    if (!sliderBusy) {
        String stateTxt = "--";
        if (!unavail) {
            if (state == "open")         stateTxt = tr(StrId::HaValveOpen);
            else if (state == "closed")  stateTxt = tr(StrId::HaValveClosed);
            else if (state == "opening") stateTxt = tr(StrId::HaValveOpening);
            else if (state == "closing") stateTxt = tr(StrId::HaValveClosing);
            else                         stateTxt = state;

            if (pos >= 0 && pos <= 100) {
                lv_slider_set_value(slider, pos, LV_ANIM_OFF);
                stateTxt += " " + String(pos) + "%";
            }
        }
        lv_label_set_text(pos_label, stateTxt.c_str());
    }

    const bool active = (!unavail) && (state == "open" || state == "opening" || pos > 0);
    const uint32_t accent = active ? roleColorOnOr(HaColorRole::Cool) : roleColorOffOr(HaColorRole::Neutral);
    applyCardStyle(active, accent, unavail);

    lv_obj_set_style_bg_color(slider, lv_color_hex(accent), LV_PART_INDICATOR);
    lv_obj_set_style_bg_color(slider, lv_color_hex(accent), LV_PART_KNOB);
}

void HAValveWidget::slider_event_cb(lv_event_t* e) {
    if (HAWidget::editModeActive) return;

    HAValveWidget* w = (HAValveWidget*)lv_event_get_user_data(e);
    if (!w) return;
    lv_obj_t* sl = lv_event_get_target(e);
    const lv_event_code_t code = lv_event_get_code(e);
    const int val = lv_slider_get_value(sl);

    if (code == LV_EVENT_VALUE_CHANGED) {
        lv_label_set_text_fmt(w->pos_label, "%d%%", val);
    } else if (code == LV_EVENT_RELEASED) {
        w->holdRemoteUpdates(3000);
        JsonDocument doc(HaPsramAlloc());
        doc["position"] = val;
        String payload;
        serializeJson(doc, payload);
        HaWebsocketLogic_CallServiceWithData("valve", "set_valve_position", w->getEntityId(), payload);
    }
}

void HAValveWidget::btn_event_cb(lv_event_t* e) {
    if (HAWidget::editModeActive) return;

    HAValveWidget* w = (HAValveWidget*)lv_event_get_user_data(e);
    if (!w) return;
    lv_obj_t* btn = lv_event_get_target(e);

    if (btn == w->btn_open)       HaWebsocketLogic_CallService("valve", "open_valve", w->getEntityId());
    else if (btn == w->btn_stop)  HaWebsocketLogic_CallService("valve", "stop_valve", w->getEntityId());
    else if (btn == w->btn_close) HaWebsocketLogic_CallService("valve", "close_valve", w->getEntityId());
}

void HAValveWidget::onClick() {
    runTapAction();
}
