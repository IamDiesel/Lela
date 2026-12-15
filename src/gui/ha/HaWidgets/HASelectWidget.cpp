#include "HASelectWidget.h"
#include "HaTheme.h"
#include "UIHelper.h"
#include "UiTheme.h"
#include "HaWebsocketLogic.h"

HASelectWidget::HASelectWidget(lv_obj_t* parent, int tab_idx, String type, String entity, int x, int y, int w, int h, const char* name, const char* mdi_icon, const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {

    dropdown = lv_dropdown_create(container);
    lv_obj_set_width(dropdown, lv_pct(86));
    lv_obj_align(dropdown, LV_ALIGN_CENTER, 0, 2);
    UIHelper::themeDropdown(dropdown);
    const HaThemeSpec& sp = HaTheme::spec();
    lv_obj_set_style_radius(dropdown, (sp.btnRadius >= 99) ? LV_RADIUS_CIRCLE : sp.btnRadius, 0);

    lv_obj_add_flag(dropdown, LV_OBJ_FLAG_EVENT_BUBBLE);
    lv_obj_add_event_cb(dropdown, dropdown_event_cb, LV_EVENT_VALUE_CHANGED, this);

    updateState("unknown");
}

void HASelectWidget::updateState(String state) {
    HAWidget::updateState(state);

    if (lv_obj_has_state(dropdown, LV_STATE_PRESSED) || lv_dropdown_is_open(dropdown) || remoteUpdatesHeld()) {
        return;
    }

    const bool unavail = (state == "unavailable");
    std::vector<String> opts = optionsOrBaked();

    if (opts.empty()) {
        String safe_text = state.length() == 0 ? "-" : state;
        if (safe_text != applied_options) {
            lv_dropdown_set_options(dropdown, safe_text.c_str());
            applied_options = safe_text;
        }
        lv_dropdown_set_selected(dropdown, 0);
        lv_obj_add_state(dropdown, LV_STATE_DISABLED);
        lv_obj_clear_flag(dropdown, LV_OBJ_FLAG_CLICKABLE);
        lv_obj_set_style_bg_color(dropdown, HaTheme::control(), 0);
        lv_obj_set_style_text_color(dropdown, UiTheme::c().muted, 0);
    } else {
        String opt_str = "";
        uint16_t sel_idx = 0;
        for (size_t i = 0; i < opts.size(); i++) {
            opt_str += opts[i];
            if (i < opts.size() - 1) opt_str += "\n";
            if (opts[i] == state) sel_idx = (uint16_t)i;
        }
        if (opt_str.length() == 0) opt_str = "-";
        if (opt_str != applied_options) {
            lv_dropdown_set_options(dropdown, opt_str.c_str());
            applied_options = opt_str;
        }
        if (lv_dropdown_get_selected(dropdown) != sel_idx) {
            lv_dropdown_set_selected(dropdown, sel_idx);
        }
        lv_obj_clear_state(dropdown, LV_STATE_DISABLED);
        lv_obj_add_flag(dropdown, LV_OBJ_FLAG_CLICKABLE);
        lv_obj_set_style_bg_color(dropdown, HaTheme::control(), 0);
        lv_obj_set_style_text_color(dropdown, UiTheme::c().text, 0);
    }

    applyCardStyle(false, roleColorOnOr(HaColorRole::Action), unavail);
}

void HASelectWidget::dropdown_event_cb(lv_event_t * e) {
    if (HAWidget::editModeActive) return;
    HASelectWidget* w = (HASelectWidget*)lv_event_get_user_data(e);
    lv_obj_t* dd = lv_event_get_target(e);

    char buf[128];
    lv_dropdown_get_selected_str(dd, buf, sizeof(buf));
    w->holdRemoteUpdates();

    JsonDocument data;
    data["option"] = buf;
    String payload;
    serializeJson(data, payload);
    String domain = w->getEntityId().startsWith("select.") ? "select" : "input_select";
    HaWebsocketLogic_CallServiceWithData(domain, "select_option", w->getEntityId(), payload);
}

void HASelectWidget::onClick() {}
