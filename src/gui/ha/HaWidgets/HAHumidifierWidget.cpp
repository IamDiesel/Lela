#include "HAHumidifierWidget.h"
#include "HaDialogHumidifier.h"
#include "HaWebsocketLogic.h"
#include "HaPsramAllocator.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "UiSound.h"
#include "UIHelper.h"
#include "I18n.h"
#include <math.h>

HAHumidifierWidget::HAHumidifierWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                                       int x, int y, int w, int h,
                                       const char* name, const char* mdi_icon,
                                       const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {

    if (String(mdi_icon).length() == 0 && icon_label) {
        lv_label_set_text(icon_label, getSafeIcon("mdi:air-humidifier").c_str());
    }

    enableIconDiscToggle(true);

    lbl_current = lv_label_create(container);
    lv_obj_set_style_text_font(lbl_current, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(lbl_current, UiTheme::c().muted, 0);
    lv_label_set_text(lbl_current, "--%");

    btn_minus = lv_btn_create(container);
    lv_obj_set_size(btn_minus, 44, 44);
    UIHelper::stylePillButton(btn_minus, 0x555555, false);
    lv_obj_add_event_cb(btn_minus, btn_event_cb, LV_EVENT_CLICKED, this);
    UiSound_AttachClick(btn_minus);
    lv_obj_t* lbl_m = lv_label_create(btn_minus);
    lv_label_set_text(lbl_m, LV_SYMBOL_MINUS);
    lv_obj_center(lbl_m);

    lbl_target = lv_label_create(container);
    lv_obj_set_style_text_font(lbl_target, &lv_font_montserrat_20, 0);
    lv_obj_set_style_text_color(lbl_target, UiTheme::c().text, 0);
    lv_label_set_text(lbl_target, "--%");

    btn_plus = lv_btn_create(container);
    lv_obj_set_size(btn_plus, 44, 44);
    UIHelper::stylePillButton(btn_plus, 0x555555, false);
    lv_obj_add_event_cb(btn_plus, btn_event_cb, LV_EVENT_CLICKED, this);
    UiSound_AttachClick(btn_plus);
    lv_obj_t* lbl_p = lv_label_create(btn_plus);
    lv_label_set_text(lbl_p, LV_SYMBOL_PLUS);
    lv_obj_center(lbl_p);

    relayout();
    updateState("unknown");
}

void HAHumidifierWidget::relayout() {
    if (!container) return;
    const int w = getW();
    const WidgetSizeClass sc = sizeClass();

    if (sc == WidgetSizeClass::Compact) {
        lv_obj_add_flag(btn_minus, LV_OBJ_FLAG_HIDDEN);
        lv_obj_add_flag(btn_plus, LV_OBJ_FLAG_HIDDEN);

        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 10, 8);
        lv_obj_set_style_text_font(lbl_target, &lv_font_montserrat_20, 0);
        lv_obj_align(lbl_target, LV_ALIGN_TOP_RIGHT, -10, 8);
        lv_obj_set_style_text_font(lbl_current, &lv_font_montserrat_12, 0);
        lv_obj_align(lbl_current, LV_ALIGN_TOP_RIGHT, -10, 34);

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

        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 10, 8);
        lv_obj_set_style_text_font(lbl_current, &lv_font_montserrat_14, 0);
        lv_obj_align(lbl_current, LV_ALIGN_TOP_LEFT, 68, 12);

        if (sub_label) {
            lv_obj_set_width(sub_label, max(60, w - 230));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(sub_label, LV_ALIGN_TOP_LEFT, 68, 34);
        }
        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 190));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_BOTTOM_LEFT, 12, -8);
        }

        lv_obj_set_size(btn_minus, 44, 44);
        lv_obj_set_size(btn_plus, 44, 44);
        lv_obj_align(btn_minus, LV_ALIGN_RIGHT_MID, -118, 0);
        lv_obj_set_style_text_font(lbl_target, &lv_font_montserrat_20, 0);
        lv_obj_align(lbl_target, LV_ALIGN_RIGHT_MID, -62, 0);
        lv_obj_align(btn_plus, LV_ALIGN_RIGHT_MID, -10, 0);
    } else {
        lv_obj_clear_flag(btn_minus, LV_OBJ_FLAG_HIDDEN);
        lv_obj_clear_flag(btn_plus, LV_OBJ_FLAG_HIDDEN);

        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 14, 14);
        lv_obj_set_style_text_font(lbl_current, &lv_font_montserrat_16, 0);
        lv_obj_align(lbl_current, LV_ALIGN_TOP_LEFT, 76, 18);

        if (sub_label) {
            lv_obj_set_width(sub_label, max(60, w - 100));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(sub_label, LV_ALIGN_TOP_LEFT, 76, 44);
        }

        lv_obj_set_size(btn_minus, 48, 48);
        lv_obj_set_size(btn_plus, 48, 48);
        lv_obj_align(btn_minus, LV_ALIGN_RIGHT_MID, -138, 8);
        lv_obj_set_style_text_font(lbl_target, &lv_font_montserrat_24, 0);
        lv_obj_align(lbl_target, LV_ALIGN_RIGHT_MID, -72, 8);
        lv_obj_align(btn_plus, LV_ALIGN_RIGHT_MID, -14, 8);

        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 32));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_BOTTOM_LEFT, 14, -14);
        }
    }
}

void HAHumidifierWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
}

void HAHumidifierWidget::updateState(String state) {
    if (pendingFeedbackBlocks(state)) return;
    HAWidget::updateState(state);

    const bool unavail = isStateUnavailable(state);
    const bool active = (!unavail && state == "on");
    const uint32_t accent = active ? roleColorOnOr(HaColorRole::Cool) : roleColorOffOr(HaColorRole::Neutral);
    applyCardStyle(active, accent, unavail);

    if (icon_label && (mdi_icon.length() == 0 || mdi_icon == "Standard")) {
        lv_label_set_text(icon_label, getSafeIcon(active ? "mdi:air-humidifier" : "mdi:air-humidifier-off").c_str());
    }

    const float curHum = HaWebsocketLogic_GetAttrFloat(entity_id, "current_humidity", NAN);
    if (!unavail && !isnan(curHum)) {
        lv_label_set_text_fmt(lbl_current, "%s: %.0f%%", tr(StrId::HaHumCurrent), curHum);
    } else {
        lv_label_set_text(lbl_current, "--%");
    }

    if (!remoteUpdatesHeld()) {
        const float tgtHum = HaWebsocketLogic_GetAttrFloat(entity_id, "humidity", NAN);
        if (!unavail && !isnan(tgtHum)) {
            target_hum = (int)lroundf(tgtHum);
            lv_label_set_text_fmt(lbl_target, "%d%%", target_hum);
        } else {
            lv_label_set_text(lbl_target, "--%");
        }
    }

    lv_obj_set_style_text_color(lbl_target,
        lv_color_hex(active ? accent : HaTheme::roleColor(HaColorRole::Sensor)), 0);

    const String mode = HaWebsocketLogic_GetAttrString(entity_id, "mode", "");
    if (!unavail && mode.length() > 0) {
        setSubText(mode, active ? accent : 0xFFFFFFFFu);
    } else {
        setSubText(unavail ? "" : tr(active ? StrId::HaSensorStateOn : StrId::HaSensorStateOff),
                   active ? accent : 0xFFFFFFFFu);
    }
}

void HAHumidifierWidget::btn_event_cb(lv_event_t* e) {
    if (HAWidget::editModeActive) return;

    HAHumidifierWidget* w = (HAHumidifierWidget*)lv_event_get_user_data(e);
    if (!w) return;
    lv_obj_t* btn = lv_event_get_target(e);
    if (!HaWebsocketLogic_IsEntityLive(w->getEntityId())) return;

    if (btn == w->btn_plus)       w->target_hum += 5;
    else if (btn == w->btn_minus) w->target_hum -= 5;
    else return;

    float mnF = HaWebsocketLogic_GetAttrFloat(w->getEntityId(), "min_humidity", 0.0f);
    float mxF = HaWebsocketLogic_GetAttrFloat(w->getEntityId(), "max_humidity", 100.0f);
    int mn = isnan(mnF) ? 0 : (int)lroundf(mnF);
    int mx = isnan(mxF) ? 100 : (int)lroundf(mxF);
    if (mx <= mn) { mn = 0; mx = 100; }
    if (w->target_hum < mn) w->target_hum = mn;
    if (w->target_hum > mx) w->target_hum = mx;

    w->holdRemoteUpdates();
    lv_label_set_text_fmt(w->lbl_target, "%d%%", w->target_hum);

    JsonDocument doc(HaPsramAlloc());
    doc["humidity"] = w->target_hum;
    String payload;
    serializeJson(doc, payload);
    HaWebsocketLogic_CallServiceWithData("humidifier", "set_humidity", w->getEntityId(), payload);
}

void HAHumidifierWidget::onIconClick() {
    beginPendingFeedback(4000);
    HaWebsocketLogic_CallService("humidifier", "toggle", entity_id);
}

void HAHumidifierWidget::onClick() {
    HaDialogHumidifier::show(this);
}
