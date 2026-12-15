#include "HALawnMowerWidget.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "UiSound.h"
#include "UIHelper.h"
#include "I18n.h"

HALawnMowerWidget::HALawnMowerWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                                     int x, int y, int w, int h,
                                     const char* name, const char* mdi_icon,
                                     const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {

    if (String(mdi_icon).length() == 0 && icon_label) {
        lv_label_set_text(icon_label, getSafeIcon("mdi:mower").c_str());
    }

    status_lbl = lv_label_create(container);
    lv_obj_set_style_text_font(status_lbl, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(status_lbl, UiTheme::c().muted, 0);
    lv_label_set_text(status_lbl, "--");

    btn_mow = lv_btn_create(container);
    UIHelper::stylePillButton(btn_mow, HaTheme::roleColor(HaColorRole::Ok), true);
    lv_obj_add_event_cb(btn_mow, btn_event_cb, LV_EVENT_CLICKED, this);
    UiSound_AttachClick(btn_mow);
    lv_obj_t* lbl_m = lv_label_create(btn_mow);
    lv_label_set_text(lbl_m, LV_SYMBOL_PLAY);
    lv_obj_center(lbl_m);

    btn_pause = lv_btn_create(container);
    UIHelper::stylePillButton(btn_pause, 0x555555, false);
    lv_obj_add_event_cb(btn_pause, btn_event_cb, LV_EVENT_CLICKED, this);
    UiSound_AttachClick(btn_pause);
    lv_obj_t* lbl_p = lv_label_create(btn_pause);
    lv_label_set_text(lbl_p, LV_SYMBOL_PAUSE);
    lv_obj_center(lbl_p);

    btn_dock = lv_btn_create(container);
    UIHelper::stylePillButton(btn_dock, HaTheme::roleColor(HaColorRole::Sensor), true);
    lv_obj_add_event_cb(btn_dock, btn_event_cb, LV_EVENT_CLICKED, this);
    UiSound_AttachClick(btn_dock);
    lbl_dock = lv_label_create(btn_dock);
    lv_label_set_text(lbl_dock, LV_SYMBOL_HOME);
    lv_obj_center(lbl_dock);

    relayout();
    updateState("unknown");
}

void HALawnMowerWidget::relayout() {
    if (!container) return;
    const int w = getW();
    const WidgetSizeClass sc = sizeClass();

    if (sc == WidgetSizeClass::Compact) {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 8, 6);
        lv_obj_set_style_text_font(status_lbl, &lv_font_montserrat_12, 0);
        lv_obj_align(status_lbl, LV_ALIGN_TOP_RIGHT, -8, 10);

        if (name_label) {
            lv_obj_set_width(name_label, max(40, w - 72));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_RIGHT, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_RIGHT, -8, 28);
        }

        lv_obj_set_size(btn_mow, 44, 44);
        lv_obj_set_size(btn_pause, 44, 44);
        lv_obj_set_size(btn_dock, 44, 44);
        lv_label_set_text(lbl_dock, LV_SYMBOL_HOME);
        lv_obj_align(btn_mow, LV_ALIGN_BOTTOM_LEFT, 8, -6);
        lv_obj_align(btn_pause, LV_ALIGN_BOTTOM_MID, 0, -6);
        lv_obj_align(btn_dock, LV_ALIGN_BOTTOM_RIGHT, -8, -6);
    } else if (sc == WidgetSizeClass::Wide) {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 12, 6);
        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 180));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 70, 10);
        }
        lv_obj_set_style_text_font(status_lbl, &lv_font_montserrat_14, 0);
        lv_obj_align(status_lbl, LV_ALIGN_TOP_RIGHT, -12, 12);

        lv_obj_set_size(btn_mow, 72, 44);
        lv_obj_set_size(btn_pause, 72, 44);
        lv_obj_set_size(btn_dock, 84, 44);
        lv_label_set_text(lbl_dock, (String(LV_SYMBOL_HOME " ") + tr(StrId::HaMowerDock)).c_str());
        lv_obj_align(btn_mow, LV_ALIGN_BOTTOM_LEFT, 12, -6);
        lv_obj_align(btn_pause, LV_ALIGN_BOTTOM_MID, -6, -6);
        lv_obj_align(btn_dock, LV_ALIGN_BOTTOM_RIGHT, -12, -6);
    } else {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 14, 14);
        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 96));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 76, 16);
        }
        lv_obj_set_style_text_font(status_lbl, &lv_font_montserrat_16, 0);
        lv_obj_align(status_lbl, LV_ALIGN_TOP_LEFT, 76, 44);

        lv_obj_set_size(btn_mow, 78, 48);
        lv_obj_set_size(btn_pause, 78, 48);
        lv_obj_set_size(btn_dock, 94, 48);
        lv_label_set_text(lbl_dock, (String(LV_SYMBOL_HOME " ") + tr(StrId::HaMowerDock)).c_str());
        lv_obj_align(btn_mow, LV_ALIGN_BOTTOM_LEFT, 14, -12);
        lv_obj_align(btn_pause, LV_ALIGN_BOTTOM_MID, -6, -12);
        lv_obj_align(btn_dock, LV_ALIGN_BOTTOM_RIGHT, -14, -12);
    }
}

void HALawnMowerWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
}

void HALawnMowerWidget::updateState(String state) {
    HAWidget::updateState(state);

    const bool unavail = isStateUnavailable(state);
    String txt = "--";
    bool active = false;
    uint32_t accent = roleColorOffOr(HaColorRole::Neutral);

    if (!unavail) {
        if (state == "mowing") {
            txt = tr(StrId::HaMowerMowing);
            active = true;
            accent = roleColorOnOr(HaColorRole::Ok);
        } else if (state == "docked") {
            txt = tr(StrId::HaMowerDocked);
        } else if (state == "paused") {
            txt = tr(StrId::HaMowerPaused);
        } else if (state == "returning") {
            txt = tr(StrId::HaMowerReturning);
            active = true;
            accent = roleColorOnOr(HaColorRole::Sensor);
        } else if (state == "error") {
            txt = tr(StrId::HaMowerError);
            active = true;
            accent = HaTheme::roleColor(HaColorRole::Alert);
        } else {
            txt = state;
        }
    }

    applyCardStyle(active, accent, unavail);
    if (status_lbl) {
        lv_label_set_text(status_lbl, txt.c_str());
        lv_obj_set_style_text_color(status_lbl,
            unavail ? UiTheme::c().muted : (active ? lv_color_hex(accent) : UiTheme::c().muted), 0);
    }
}

void HALawnMowerWidget::btn_event_cb(lv_event_t* e) {
    if (HAWidget::editModeActive) return;

    HALawnMowerWidget* w = (HALawnMowerWidget*)lv_event_get_user_data(e);
    if (!w) return;
    lv_obj_t* btn = lv_event_get_target(e);

    if (btn == w->btn_mow)        HaWebsocketLogic_CallService("lawn_mower", "start_mowing", w->getEntityId());
    else if (btn == w->btn_pause) HaWebsocketLogic_CallService("lawn_mower", "pause", w->getEntityId());
    else if (btn == w->btn_dock)  HaWebsocketLogic_CallService("lawn_mower", "dock", w->getEntityId());
}

void HALawnMowerWidget::onClick() {
    runTapAction();
}
