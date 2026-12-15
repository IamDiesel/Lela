#include "HAMediaWidget.h"
#include "HaWebsocketLogic.h"
#include "MdiMapper.h"
#include "HaTheme.h"

HAMediaWidget::HAMediaWidget(lv_obj_t* parent, int tab_idx, String type, String entity, int x, int y, int w, int h, const char* name, const char* mdi, const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi, c_on, c_off) {

    if (String(mdi).length() == 0) {
        lv_label_set_text(icon_label, getSafeIcon("mdi:television").c_str());
    } else {
        lv_label_set_text(icon_label, getIconForEntity(entity, mdi_icon).c_str());
    }
    enableIconDiscToggle(true);
    updateState("unknown");
}

void HAMediaWidget::updateState(String state) {
    HAWidget::updateState(state);

    const bool unavail = (state == "unavailable");
    const bool active = (!unavail && state != "off" && state != "unknown" && state != "idle" && state != "standby");
    const uint32_t accent = active ? roleColorOnOr(HaColorRole::Sensor) : roleColorOffOr(HaColorRole::Neutral);

    applyCardStyle(active, accent, unavail);

    if (sizeClass() != WidgetSizeClass::Compact) {
        const String title = HaWebsocketLogic_GetMediaTitle(entity_id);
        setSubText(title, accent);
        if (sub_label) lv_obj_align(sub_label, LV_ALIGN_CENTER, 0, 8);
    } else {
        setSubText("");
    }
}

void HAMediaWidget::onIconClick() {
    if (icon_label) lv_obj_set_style_text_opa(icon_label, 127, 0);
    HaWebsocketLogic_CallService("media_player", "media_play_pause", entity_id);
}

void HAMediaWidget::onClick() {
    if (HAWidget::onMediaControlRequested) {
        HAWidget::onMediaControlRequested(this);
        return;
    }
    onIconClick();
}

HAMediaItemWidget::HAMediaItemWidget(lv_obj_t* parent, int tab_idx, String type, String entity, int x, int y, int w, int h, const char* name, const char* mdi, const char* c_on, const char* c_off, String m_c_type, String m_c_id)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi, c_on, c_off) {

    this->media_content_type = m_c_type;
    this->media_content_id = m_c_id;

    if (String(mdi).length() == 0) {
        lv_label_set_text(icon_label, getSafeIcon("mdi:play").c_str());
    } else {
        lv_label_set_text(icon_label, getIconForEntity(entity, mdi_icon).c_str());
    }
    updateState("unknown");
}

void HAMediaItemWidget::updateState(String state) {
    HAWidget::updateState(state);
    const bool unavail = (state == "unavailable");
    const bool active = (state == "playing");
    const uint32_t accent = active ? roleColorOnOr(HaColorRole::Sensor) : roleColorOffOr(HaColorRole::Neutral);
    applyCardStyle(active, accent, unavail);
}

void HAMediaItemWidget::onClick() {
    if (icon_label) lv_obj_set_style_text_opa(icon_label, 127, 0);
    HaWebsocketLogic_CallPlayMedia(entity_id, media_content_type, media_content_id);
}

String HAMediaItemWidget::getMediaContentType() { return media_content_type; }
String HAMediaItemWidget::getMediaContentId() { return media_content_id; }
