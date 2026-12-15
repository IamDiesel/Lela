#include "HAUpdateWidget.h"
#include "HaDialogUpdate.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "I18n.h"

HAUpdateWidget::HAUpdateWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                               int x, int y, int w, int h,
                               const char* name, const char* mdi_icon,
                               const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {

    if (String(mdi_icon).length() == 0 && icon_label) {
        lv_label_set_text(icon_label, getSafeIcon("mdi:update").c_str());
    }

    status_lbl = lv_label_create(container);
    lv_obj_set_style_text_font(status_lbl, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(status_lbl, UiTheme::c().muted, 0);
    lv_label_set_long_mode(status_lbl, LV_LABEL_LONG_DOT);
    lv_label_set_text(status_lbl, "--");

    prog_bar = lv_bar_create(container);
    lv_bar_set_range(prog_bar, 0, 100);
    lv_obj_set_style_bg_color(prog_bar, HaTheme::track(), LV_PART_MAIN);
    lv_obj_set_style_radius(prog_bar, LV_RADIUS_CIRCLE, LV_PART_MAIN);
    lv_obj_set_style_radius(prog_bar, LV_RADIUS_CIRCLE, LV_PART_INDICATOR);
    lv_obj_clear_flag(prog_bar, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(prog_bar, LV_OBJ_FLAG_HIDDEN);

    relayout();
    updateState("unknown");
}

void HAUpdateWidget::relayout() {
    if (!container) return;
    const int w = getW();
    const WidgetSizeClass sc = sizeClass();

    if (sc == WidgetSizeClass::Compact) {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 10, 8);
        if (status_lbl) {
            lv_obj_set_width(status_lbl, max(40, w - 74));
            lv_obj_set_style_text_font(status_lbl, &lv_font_montserrat_14, 0);
            lv_obj_set_style_text_align(status_lbl, LV_TEXT_ALIGN_RIGHT, 0);
            lv_obj_align(status_lbl, LV_ALIGN_TOP_RIGHT, -10, 20);
        }
        if (sub_label) {
            lv_obj_set_width(sub_label, max(40, w - 16));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_CENTER, 0);
            lv_obj_align(sub_label, LV_ALIGN_BOTTOM_MID, 0, -24);
        }
        if (name_label) {
            lv_obj_set_width(name_label, max(40, w - 16));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_CENTER, 0);
            lv_obj_align(name_label, LV_ALIGN_BOTTOM_MID, 0, -6);
        }
        if (prog_bar) {
            lv_obj_set_size(prog_bar, max(40, w - 24), 5);
            lv_obj_align(prog_bar, LV_ALIGN_BOTTOM_MID, 0, -2);
        }
    } else if (sc == WidgetSizeClass::Wide) {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 12, 10);
        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 180));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 72, 12);
        }
        if (sub_label) {
            lv_obj_set_width(sub_label, max(60, w - 180));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(sub_label, LV_ALIGN_TOP_LEFT, 72, 36);
        }
        if (status_lbl) {
            lv_obj_set_width(status_lbl, 110);
            lv_obj_set_style_text_font(status_lbl, &lv_font_montserrat_14, 0);
            lv_obj_set_style_text_align(status_lbl, LV_TEXT_ALIGN_RIGHT, 0);
            lv_obj_align(status_lbl, LV_ALIGN_TOP_RIGHT, -12, 14);
        }
        if (prog_bar) {
            lv_obj_set_size(prog_bar, max(60, w - 28), 6);
            lv_obj_align(prog_bar, LV_ALIGN_BOTTOM_MID, 0, -10);
        }
    } else {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 16, 16);
        if (status_lbl) {
            lv_obj_set_width(status_lbl, 130);
            lv_obj_set_style_text_font(status_lbl, &lv_font_montserrat_16, 0);
            lv_obj_set_style_text_align(status_lbl, LV_TEXT_ALIGN_RIGHT, 0);
            lv_obj_align(status_lbl, LV_ALIGN_TOP_RIGHT, -16, 24);
        }
        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 32));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_BOTTOM_LEFT, 16, -42);
        }
        if (sub_label) {
            lv_obj_set_width(sub_label, max(60, w - 32));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(sub_label, LV_ALIGN_BOTTOM_LEFT, 16, -22);
        }
        if (prog_bar) {
            lv_obj_set_size(prog_bar, max(60, w - 32), 8);
            lv_obj_align(prog_bar, LV_ALIGN_BOTTOM_MID, 0, -10);
        }
    }
}

void HAUpdateWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
}

void HAUpdateWidget::updateState(String state) {
    HAWidget::updateState(state);

    const bool unavail = isStateUnavailable(state);
    const bool availUpdate = (!unavail && state == "on");

    bool inProg = (!unavail) && HaWebsocketLogic_GetAttrBool(entity_id, "in_progress", false);
    int progPct = HaWebsocketLogic_GetAttrInt(entity_id, "update_percentage", -1);
    if (!unavail && !inProg) {
        const int ipInt = HaWebsocketLogic_GetAttrInt(entity_id, "in_progress", -1);
        if (ipInt > 0) {
            inProg = true;
            if (progPct < 0) progPct = ipInt;
        }
    }

    const uint32_t accent = availUpdate ? roleColorOnOr(HaColorRole::Action)
                                        : roleColorOffOr(HaColorRole::Ok);
    applyCardStyle(availUpdate, accent, unavail);

    if (icon_label && (mdi_icon.length() == 0 || mdi_icon == "Standard")) {
        lv_label_set_text(icon_label, getSafeIcon(availUpdate ? "mdi:download-circle" : "mdi:check-circle").c_str());
    }

    if (status_lbl) {
        if (unavail) {
            lv_label_set_text(status_lbl, "--");
            lv_obj_set_style_text_color(status_lbl, UiTheme::c().muted, 0);
        } else {
            lv_label_set_text(status_lbl, tr(availUpdate ? StrId::HaUpdateAvailable : StrId::HaUpdateUpToDate));
            lv_obj_set_style_text_color(status_lbl, lv_color_hex(accent), 0);
        }
    }

    const String instV = HaWebsocketLogic_GetAttrString(entity_id, "installed_version", "");
    const String latV  = HaWebsocketLogic_GetAttrString(entity_id, "latest_version", "");

    if (!unavail && availUpdate && instV.length() > 0 && latV.length() > 0) {
        setSubText(instV + " -> " + latV, accent);
    } else if (!unavail && instV.length() > 0 && sizeClass() != WidgetSizeClass::Compact) {
        setSubText(instV);
    } else {
        setSubText("");
    }

    if (prog_bar) {
        if (inProg) {
            const int v = (progPct >= 0 && progPct <= 100) ? progPct : 50;
            lv_bar_set_value(prog_bar, v, LV_ANIM_OFF);
            lv_obj_set_style_bg_color(prog_bar, lv_color_hex(accent), LV_PART_INDICATOR);
            lv_obj_clear_flag(prog_bar, LV_OBJ_FLAG_HIDDEN);
        } else {
            lv_obj_add_flag(prog_bar, LV_OBJ_FLAG_HIDDEN);
        }
    }
}

void HAUpdateWidget::onClick() {
    HaDialogUpdate::show(this);
}
