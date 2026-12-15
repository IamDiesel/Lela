#include "HAAlarmWidget.h"
#include "HaDialogAlarm.h"
#include "HaTheme.h"
#include "I18n.h"
#include "UiTheme.h"

HAAlarmWidget::HAAlarmWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                             int x, int y, int w, int h,
                             const char* name, const char* mdi_icon,
                             const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {
    relayout();
    updateState("unknown");
}

void HAAlarmWidget::relayout() {
    if (!sub_label) return;
    if (sizeClass() == WidgetSizeClass::Large) {
        lv_obj_set_style_text_font(sub_label, &lv_font_montserrat_16, 0);
        lv_obj_align(sub_label, LV_ALIGN_CENTER, 0, 12);
    } else {
        lv_obj_set_style_text_font(sub_label, &lv_font_montserrat_12, 0);
        lv_obj_align(sub_label, LV_ALIGN_CENTER, 0, 14);
    }
}

void HAAlarmWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
}

void HAAlarmWidget::setAlignments(int i_align, int t_align, int s_align,
                                  int i_margin, int t_margin, int s_margin) {
    HAWidget::setAlignments(i_align, t_align, s_align, i_margin, t_margin, s_margin);
    relayout();
}

void HAAlarmWidget::updateState(String state) {
    HAWidget::updateState(state);

    const bool unavail = isStateUnavailable(state);
    String stateText;
    bool active = false;
    uint32_t accent = HaTheme::roleColor(HaColorRole::Neutral);

    if (unavail) {
        stateText = (state == "unavailable" || state.length() == 0) ? "--" : state;
    } else if (state == "disarmed") {
        stateText = tr(StrId::HaAlarmDisarmed);
        active = false;
        accent = hasCustomColorOff() ? roleColorOffOr(HaColorRole::Ok)
                                     : HaTheme::roleColor(HaColorRole::Ok);
    } else if (state == "armed_home") {
        stateText = tr(StrId::HaAlarmArmedHome);
        active = true;
        accent = roleColorOnOr(HaColorRole::Heat);
    } else if (state == "armed_away") {
        stateText = tr(StrId::HaAlarmArmedAway);
        active = true;
        accent = roleColorOnOr(HaColorRole::Heat);
    } else if (state == "armed_night") {
        stateText = tr(StrId::HaAlarmArmedNight);
        active = true;
        accent = roleColorOnOr(HaColorRole::Heat);
    } else if (state == "armed_vacation") {
        stateText = tr(StrId::HaAlarmArmedVac);
        active = true;
        accent = roleColorOnOr(HaColorRole::Heat);
    } else if (state == "arming") {
        stateText = tr(StrId::HaAlarmArming);
        active = true;
        accent = roleColorOnOr(HaColorRole::Heat);
    } else if (state == "pending") {
        stateText = tr(StrId::HaAlarmPending);
        active = true;
        accent = roleColorOnOr(HaColorRole::Heat);
    } else if (state == "triggered") {
        stateText = tr(StrId::HaAlarmTriggered);
        active = true;
        accent = HaTheme::roleColor(HaColorRole::Alert);
    } else {
        stateText = state;
        active = true;
        accent = roleColorOnOr(HaColorRole::Heat);
    }

    if (icon_label && mdi_icon.length() == 0) {
        const char* iconMdi = (state == "triggered") ? "mdi:alarm-light" : "mdi:alarm-panel";
        lv_label_set_text(icon_label, getSafeIcon(iconMdi).c_str());
    }

    applyCardStyle(active, accent, unavail);
    setSubText(stateText, unavail ? 0xFFFFFFFFu : accent);
    relayout();

    HaDialogAlarm::refreshIfOpen(entity_id);
}

void HAAlarmWidget::onClick() {
    if (HAWidget::editModeActive) return;
    HaDialogAlarm::show(this);
}
