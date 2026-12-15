#include "HASirenWidget.h"
#include "HaDialogSiren.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "I18n.h"

HASirenWidget::HASirenWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                             int x, int y, int w, int h,
                             const char* name, const char* mdi_icon,
                             const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {

    if (String(mdi_icon).length() == 0 && icon_label) {
        lv_label_set_text(icon_label, getSafeIcon("mdi:alarm-light").c_str());
    }

    enableIconDiscToggle(true);
    relayout();
    updateState("unknown");
}

void HASirenWidget::relayout() {
    if (!container) return;
    const int w = getW();
    const WidgetSizeClass sc = sizeClass();

    if (sc == WidgetSizeClass::Compact) {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_MID, 0, 6);
        if (sub_label) {
            lv_obj_set_width(sub_label, max(40, w - 16));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_CENTER, 0);
            lv_obj_align(sub_label, LV_ALIGN_CENTER, 0, 16);
        }
        if (name_label) {
            lv_obj_set_width(name_label, max(40, w - 16));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_CENTER, 0);
            lv_obj_align(name_label, LV_ALIGN_BOTTOM_MID, 0, -6);
        }
    } else if (sc == WidgetSizeClass::Wide) {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_LEFT_MID, 14, 0);
        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 96));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 76, 18);
        }
        if (sub_label) {
            lv_obj_set_width(sub_label, max(60, w - 96));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(sub_label, LV_ALIGN_BOTTOM_LEFT, 76, -18);
        }
    } else {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 16, 16);
        if (sub_label) {
            lv_obj_set_width(sub_label, max(60, w - 96));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_RIGHT, 0);
            lv_obj_align(sub_label, LV_ALIGN_TOP_RIGHT, -16, 26);
        }
        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 32));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_BOTTOM_LEFT, 16, -16);
        }
    }
}

void HASirenWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
}

void HASirenWidget::updateState(String state) {
    if (pendingFeedbackBlocks(state)) return;
    HAWidget::updateState(state);

    const bool unavail = isStateUnavailable(state);
    const bool active = (!unavail && state == "on");
    const uint32_t alertCol = active ? roleColorOnOr(HaColorRole::Alert) : roleColorOffOr(HaColorRole::Alert);

    applyCardStyle(active, alertCol, unavail);

    if (icon_label && (mdi_icon.length() == 0 || mdi_icon == "Standard")) {
        lv_label_set_text(icon_label, getSafeIcon(active ? "mdi:alarm-light" : "mdi:alarm-light-off").c_str());
    }

    if (unavail) {
        setSubText("--");
    } else {
        setSubText(tr(active ? StrId::HaSensorStateOn : StrId::HaSensorStateOff),
                   active ? alertCol : 0xFFFFFFFFu);
    }
}

void HASirenWidget::onIconClick() {
    beginPendingFeedback(4000);
    HaWebsocketLogic_CallService("siren", "toggle", entity_id);
}

void HASirenWidget::onClick() {
    HaDialogSiren::show(this);
}
