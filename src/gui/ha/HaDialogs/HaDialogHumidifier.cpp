#include "HaDialogHumidifier.h"
#include "HAWidgetBase.h"
#include "UIHelper.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "UiSound.h"
#include "I18n.h"
#include "ViewHomeAssistant.h"
#include "HaWebsocketLogic.h"
#include "HaPsramAllocator.h"
#include "SharedData.h"
#include <math.h>

namespace {

lv_obj_t* s_overlay   = nullptr;
lv_obj_t* s_lblBadge  = nullptr;
lv_obj_t* s_btnToggle = nullptr;
lv_obj_t* s_lblToggle = nullptr;
lv_obj_t* s_lblTarget = nullptr;
lv_obj_t* s_slider    = nullptr;
String    s_entity;
bool      s_isOn      = false;

void clearPointers() {
    s_overlay   = nullptr;
    s_lblBadge  = nullptr;
    s_btnToggle = nullptr;
    s_lblToggle = nullptr;
    s_lblTarget = nullptr;
    s_slider    = nullptr;
}

void refreshToggleVisual() {
    const uint32_t onCol = HaTheme::roleColor(HaColorRole::Cool);
    if (s_btnToggle && lv_obj_is_valid(s_btnToggle)) {
        UIHelper::stylePillButton(s_btnToggle, s_isOn ? onCol : 0x555555, s_isOn);
    }
    if (s_lblToggle && lv_obj_is_valid(s_lblToggle)) {
        lv_label_set_text(s_lblToggle, tr(s_isOn ? StrId::HaSensorStateOn : StrId::HaSensorStateOff));
    }
    if (s_lblBadge && lv_obj_is_valid(s_lblBadge)) {
        lv_label_set_text(s_lblBadge, tr(s_isOn ? StrId::HaSensorStateOn : StrId::HaSensorStateOff));
    }
}

} // namespace

bool HaDialogHumidifier::isActive() { return s_overlay != nullptr; }

void HaDialogHumidifier::hide() {
    if (s_overlay && lv_obj_is_valid(s_overlay)) {
        lv_obj_del_async(s_overlay);
    }
    clearPointers();
}

void HaDialogHumidifier::show(HAWidget* w) {
    if (!w || s_overlay != nullptr) return;
    playToneI2S(800, 80, true);

    s_entity = w->getEntityId();
    const String state = HaWebsocketLogic_GetState(s_entity);
    s_isOn = (state == "on");

    float mnF = HaWebsocketLogic_GetAttrFloat(s_entity, "min_humidity", 0.0f);
    float mxF = HaWebsocketLogic_GetAttrFloat(s_entity, "max_humidity", 100.0f);
    int mn = isnan(mnF) ? 0 : (int)lroundf(mnF);
    int mx = isnan(mxF) ? 100 : (int)lroundf(mxF);
    if (mx <= mn) { mn = 0; mx = 100; }

    float tgtF = HaWebsocketLogic_GetAttrFloat(s_entity, "humidity", 50.0f);
    int tgt = isnan(tgtF) ? 50 : (int)lroundf(tgtF);
    if (tgt < mn) tgt = mn;
    if (tgt > mx) tgt = mx;

    const float curF = HaWebsocketLogic_GetAttrFloat(s_entity, "current_humidity", NAN);
    const std::vector<String> modes = HaWebsocketLogic_GetAttrStringList(s_entity, "available_modes");
    const String curMode = HaWebsocketLogic_GetAttrString(s_entity, "mode", "");
    const bool hasModes = !modes.empty();

    s_overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 190, &s_overlay, true, true);
    lv_obj_add_event_cb(s_overlay, [](lv_event_t* e) {
        if (s_overlay == lv_event_get_target(e)) clearPointers();
    }, LV_EVENT_DELETE, nullptr);

    lv_obj_t* panel = lv_obj_create(s_overlay);
    lv_obj_set_size(panel, 520, hasModes ? 350 : 280);
    lv_obj_center(panel);
    UIHelper::themePanel(panel);
    lv_obj_add_flag(panel, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_GESTURE_BUBBLE);

    UIHelper::createDialogHeader(panel, w->getName().c_str(),
                                 tr(s_isOn ? StrId::HaSensorStateOn : StrId::HaSensorStateOff),
                                 [](lv_event_t*) { HaDialogHumidifier::hide(); },
                                 nullptr, &s_lblBadge);

    int curY = 70;

    // Toggle-Button
    s_btnToggle = lv_btn_create(panel);
    lv_obj_set_size(s_btnToggle, 460, 48);
    lv_obj_align(s_btnToggle, LV_ALIGN_TOP_MID, 0, curY);
    s_lblToggle = lv_label_create(s_btnToggle);
    lv_obj_set_style_text_font(s_lblToggle, &lv_font_montserrat_20, 0);
    lv_obj_center(s_lblToggle);
    refreshToggleVisual();
    UiSound_AttachClick(s_btnToggle);
    lv_obj_add_event_cb(s_btnToggle, [](lv_event_t*) {
        s_isOn = !s_isOn;
        refreshToggleVisual();
        HaWebsocketLogic_CallService("humidifier", "toggle", s_entity);
    }, LV_EVENT_CLICKED, nullptr);

    curY += 68;

    // Ziel- & Ist-Feuchte
    s_lblTarget = UIHelper::createLabel(panel, "", &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 30, curY);
    lv_label_set_text_fmt(s_lblTarget, "%s: %d%%", tr(StrId::HaHumTarget), tgt);

    if (!isnan(curF)) {
        lv_obj_t* lblCur = UIHelper::createLabel(panel, "", &lv_font_montserrat_16, LV_ALIGN_TOP_RIGHT, -30, curY,
                                                 lv_color_to32(UiTheme::c().muted) & 0xFFFFFF);
        lv_label_set_text_fmt(lblCur, "%s: %.0f%%", tr(StrId::HaHumCurrent), curF);
    }

    curY += 32;

    s_slider = UIHelper::createSlider(panel, 460, 24, LV_ALIGN_TOP_MID, 0, curY, mn, mx, tgt,
                                      [](lv_event_t* e) {
        if (!s_lblTarget || !lv_obj_is_valid(s_lblTarget)) return;
        const int v = lv_slider_get_value(lv_event_get_target(e));
        lv_label_set_text_fmt(s_lblTarget, "%s: %d%%", tr(StrId::HaHumTarget), v);
    });
    lv_obj_clear_flag(s_slider, LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_add_event_cb(s_slider, [](lv_event_t* e) {
        const int v = lv_slider_get_value(lv_event_get_target(e));
        JsonDocument doc(HaPsramAlloc());
        doc["humidity"] = v;
        String payload;
        serializeJson(doc, payload);
        HaWebsocketLogic_CallServiceWithData("humidifier", "set_humidity", s_entity, payload);
    }, LV_EVENT_RELEASED, nullptr);

    curY += 56;

    if (hasModes) {
        UIHelper::createLabel(panel, tr(StrId::HaFanPreset), &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 30, curY + 12);
        String opts;
        int selIdx = 0;
        for (size_t i = 0; i < modes.size(); i++) {
            if (i > 0) opts += "\n";
            opts += modes[i];
            if (modes[i] == curMode) selIdx = (int)i;
        }
        UIHelper::createDropdown(panel, 260, 46, LV_ALIGN_TOP_RIGHT, -30, curY, opts.c_str(), selIdx,
                                 [](lv_event_t* e) {
            char buf[64];
            lv_dropdown_get_selected_str(lv_event_get_target(e), buf, sizeof(buf));
            JsonDocument doc(HaPsramAlloc());
            doc["mode"] = buf;
            String payload;
            serializeJson(doc, payload);
            HaWebsocketLogic_CallServiceWithData("humidifier", "set_mode", s_entity, payload);
        });
    }
}
