#include "HAVacuumWidget.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "UIHelper.h"

HAVacuumWidget::HAVacuumWidget(lv_obj_t* parent, int tab_idx, String type, String entity, int x, int y, int w, int h, const char* name, const char* mdi, const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi, c_on, c_off) {

    this->icon_align = LV_ALIGN_CENTER;
    this->text_align = LV_ALIGN_TOP_MID;
    this->icon_margin = -12;
    this->text_margin = 10;

    setAlignments(icon_align, text_align, state_align, icon_margin, text_margin, state_margin);

    btn_play_pause = lv_btn_create(container);
    UIHelper::stylePillButton(btn_play_pause, HaTheme::roleColor(HaColorRole::Sensor), true);
    lbl_play_pause = lv_label_create(btn_play_pause);
    lv_label_set_text(lbl_play_pause, LV_SYMBOL_PLAY);
    lv_obj_center(lbl_play_pause);

    lv_obj_add_event_cb(btn_play_pause, [](lv_event_t* e) {
        if (HAWidget::editModeActive) return;
        HAVacuumWidget* w = (HAVacuumWidget*)lv_event_get_user_data(e);
        HaWebsocketLogic_CallVacuumService(w->getEntityId(), (w->current_state == "cleaning") ? "pause" : "start");
    }, LV_EVENT_CLICKED, this);

    btn_stop = lv_btn_create(container);
    UIHelper::stylePillButton(btn_stop, HaTheme::roleColor(HaColorRole::Alert), true);
    lbl_stop = lv_label_create(btn_stop);
    lv_label_set_text(lbl_stop, LV_SYMBOL_STOP);
    lv_obj_center(lbl_stop);

    lv_obj_add_event_cb(btn_stop, [](lv_event_t* e) {
        if (HAWidget::editModeActive) return;
        HAVacuumWidget* w = (HAVacuumWidget*)lv_event_get_user_data(e);
        HaWebsocketLogic_CallVacuumService(w->getEntityId(), "stop");
    }, LV_EVENT_CLICKED, this);

    if (chart_w_pct <= 0 || chart_w_pct == 95) {
        chart_w_pct = 60;
        chart_h_pct = 42;
        chart_x_ofs = 10;
        chart_y_ofs = 10;
    }

    setChartConfig(false, chart_w_pct, chart_h_pct, chart_x_ofs, chart_y_ofs, "", "");
    updateState("unknown");
}

void HAVacuumWidget::setChartConfig(bool show, int w_p, int h_p, int x_ofs, int y_ofs, String c_min, String c_max) {
    HAWidget::setChartConfig(show, w_p, h_p, x_ofs, y_ofs, c_min, c_max);
    lv_obj_set_size(btn_play_pause, w_p, h_p);
    lv_obj_set_size(btn_stop, w_p, h_p);
    lv_obj_align(btn_play_pause, LV_ALIGN_BOTTOM_MID, -(w_p / 2 + x_ofs / 2), -y_ofs);
    lv_obj_align(btn_stop, LV_ALIGN_BOTTOM_MID, (w_p / 2 + x_ofs / 2), -y_ofs);
}

void HAVacuumWidget::updateState(String state) {
    HAWidget::updateState(state);

    if (state == "cleaning") lv_label_set_text(lbl_play_pause, LV_SYMBOL_PAUSE);
    else                     lv_label_set_text(lbl_play_pause, LV_SYMBOL_PLAY);

    const bool unavail = (state == "unavailable");
    const bool active = (state == "cleaning" || state == "returning" || state == "error");
    const uint32_t accent = (state == "error")
        ? HaTheme::roleColor(HaColorRole::Alert)
        : (active ? roleColorOnOr(HaColorRole::Ok) : roleColorOffOr(HaColorRole::Neutral));
    applyCardStyle(active, accent, unavail);
}

void HAVacuumWidget::onClick() {
    if (HAWidget::onVacuumControlRequested) {
        HAWidget::onVacuumControlRequested(this);
    }
}
