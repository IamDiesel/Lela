#include "HAFanWidget.h"
#include "HaDialogFan.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "I18n.h"

HAFanWidget::HAFanWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                         int x, int y, int w, int h,
                         const char* name, const char* mdi_icon,
                         const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {

    if (String(mdi_icon).length() == 0 && icon_label) {
        lv_label_set_text(icon_label, getSafeIcon("mdi:fan").c_str());
    }

    enableIconDiscToggle(true);

    pct_badge = lv_label_create(container);
    lv_obj_set_style_text_font(pct_badge, &lv_font_montserrat_12, 0);
    lv_obj_set_style_text_color(pct_badge, UiTheme::c().muted, 0);
    lv_label_set_text(pct_badge, "");
    lv_obj_add_flag(pct_badge, LV_OBJ_FLAG_HIDDEN);

    pct_bar = lv_bar_create(container);
    lv_bar_set_range(pct_bar, 0, 100);
    lv_obj_set_style_bg_color(pct_bar, HaTheme::track(), LV_PART_MAIN);
    lv_obj_set_style_radius(pct_bar, LV_RADIUS_CIRCLE, LV_PART_MAIN);
    lv_obj_set_style_radius(pct_bar, LV_RADIUS_CIRCLE, LV_PART_INDICATOR);
    lv_obj_clear_flag(pct_bar, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(pct_bar, LV_OBJ_FLAG_HIDDEN);

    relayout();
    updateState("unknown");
}

void HAFanWidget::relayout() {
    if (!container) return;
    const int w = getW();
    const WidgetSizeClass sc = sizeClass();

    if (sc == WidgetSizeClass::Compact) {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_MID, 0, 6);
        if (pct_badge) {
            lv_obj_set_style_text_font(pct_badge, &lv_font_montserrat_12, 0);
            lv_obj_align(pct_badge, LV_ALIGN_TOP_RIGHT, -8, 8);
        }
        if (name_label) {
            lv_obj_set_width(name_label, max(40, w - 16));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_CENTER, 0);
            lv_obj_align(name_label, LV_ALIGN_BOTTOM_MID, 0, -6);
        }
        if (sub_label) {
            lv_obj_set_width(sub_label, max(40, w - 16));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_CENTER, 0);
            lv_obj_align(sub_label, LV_ALIGN_CENTER, 0, 16);
        }
        if (pct_bar) lv_obj_add_flag(pct_bar, LV_OBJ_FLAG_HIDDEN);
    } else if (sc == WidgetSizeClass::Wide) {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 12, 10);
        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 160));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 72, 12);
        }
        if (sub_label) {
            lv_obj_set_width(sub_label, max(60, w - 160));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(sub_label, LV_ALIGN_TOP_LEFT, 72, 36);
        }
        if (pct_badge) {
            lv_obj_set_style_text_font(pct_badge, &lv_font_montserrat_16, 0);
            lv_obj_align(pct_badge, LV_ALIGN_TOP_RIGHT, -12, 14);
        }
        if (pct_bar) {
            lv_obj_set_size(pct_bar, max(60, w - 28), 6);
            lv_obj_align(pct_bar, LV_ALIGN_BOTTOM_MID, 0, -10);
        }
    } else {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 16, 16);
        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 180));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 78, 18);
        }
        if (sub_label) {
            lv_obj_set_width(sub_label, max(60, w - 180));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(sub_label, LV_ALIGN_TOP_LEFT, 78, 46);
        }
        if (pct_badge) {
            lv_obj_set_style_text_font(pct_badge, &lv_font_montserrat_20, 0);
            lv_obj_align(pct_badge, LV_ALIGN_TOP_RIGHT, -16, 22);
        }
        if (pct_bar) {
            lv_obj_set_size(pct_bar, max(60, w - 32), 8);
            lv_obj_align(pct_bar, LV_ALIGN_BOTTOM_MID, 0, -16);
        }
    }
}

void HAFanWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
}

void HAFanWidget::updateState(String state) {
    if (pendingFeedbackBlocks(state)) return;
    HAWidget::updateState(state);

    const bool unavail = isStateUnavailable(state);
    const bool active = (!unavail && state == "on");
    const uint32_t accent = active ? roleColorOnOr(HaColorRole::Cool) : roleColorOffOr(HaColorRole::Neutral);
    applyCardStyle(active, accent, unavail);

    const int pct = HaWebsocketLogic_GetAttrInt(entity_id, "percentage", -1);
    const String preset = HaWebsocketLogic_GetAttrString(entity_id, "preset_mode", "");

    if (pct_badge) {
        if (!unavail && active && pct >= 0) {
            lv_label_set_text_fmt(pct_badge, "%d%%", pct);
            lv_obj_set_style_text_color(pct_badge, lv_color_hex(accent), 0);
            lv_obj_clear_flag(pct_badge, LV_OBJ_FLAG_HIDDEN);
        } else {
            lv_obj_add_flag(pct_badge, LV_OBJ_FLAG_HIDDEN);
        }
    }

    if (pct_bar) {
        if (!unavail && active && pct >= 0 && sizeClass() != WidgetSizeClass::Compact) {
            lv_bar_set_value(pct_bar, pct, LV_ANIM_OFF);
            lv_obj_set_style_bg_color(pct_bar, lv_color_hex(accent), LV_PART_INDICATOR);
            lv_obj_clear_flag(pct_bar, LV_OBJ_FLAG_HIDDEN);
        } else {
            lv_obj_add_flag(pct_bar, LV_OBJ_FLAG_HIDDEN);
        }
    }

    if (sizeClass() != WidgetSizeClass::Compact) {
        String sub = unavail ? "--" : (active ? (preset.length() > 0 ? preset : String(tr(StrId::HaSensorStateOn)))
                                              : String(tr(StrId::HaSensorStateOff)));
        setSubText(sub, active ? accent : 0xFFFFFFFFu);
    } else {
        setSubText("");
    }
}

void HAFanWidget::onIconClick() {
    beginPendingFeedback(4000);
    HaWebsocketLogic_CallService("fan", "toggle", entity_id);
}

void HAFanWidget::onClick() {
    HaDialogFan::show(this);
}
