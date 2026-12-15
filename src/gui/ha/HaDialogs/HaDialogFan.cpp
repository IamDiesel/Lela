#include "HaDialogFan.h"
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

namespace {

lv_obj_t* s_overlay    = nullptr;
lv_obj_t* s_lblBadge   = nullptr;
lv_obj_t* s_btnToggle  = nullptr;
lv_obj_t* s_lblToggle  = nullptr;
lv_obj_t* s_lblPct     = nullptr;
lv_obj_t* s_sliderPct  = nullptr;
lv_obj_t* s_swOsc      = nullptr;
lv_obj_t* s_btnDir     = nullptr;
lv_obj_t* s_lblDir     = nullptr;
String    s_entity;
bool      s_isOn       = false;
String    s_direction  = "forward";

void clearPointers() {
    s_overlay   = nullptr;
    s_lblBadge  = nullptr;
    s_btnToggle = nullptr;
    s_lblToggle = nullptr;
    s_lblPct    = nullptr;
    s_sliderPct = nullptr;
    s_swOsc     = nullptr;
    s_btnDir    = nullptr;
    s_lblDir    = nullptr;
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

void refreshDirLabel() {
    if (!s_lblDir || !lv_obj_is_valid(s_lblDir)) return;
    lv_label_set_text(s_lblDir, s_direction.c_str());
}

} // namespace

bool HaDialogFan::isActive() { return s_overlay != nullptr; }

void HaDialogFan::hide() {
    if (s_overlay && lv_obj_is_valid(s_overlay)) {
        lv_obj_del_async(s_overlay);
    }
    clearPointers();
}

void HaDialogFan::show(HAWidget* w) {
    if (!w || s_overlay != nullptr) return;
    playToneI2S(800, 80, true);

    s_entity = w->getEntityId();
    const String state = HaWebsocketLogic_GetState(s_entity);
    s_isOn = (state == "on");

    int pct = HaWebsocketLogic_GetAttrInt(s_entity, "percentage", 50);
    if (pct < 0) pct = 0;
    if (pct > 100) pct = 100;

    const bool osc = HaWebsocketLogic_GetAttrBool(s_entity, "oscillating", false);
    s_direction = HaWebsocketLogic_GetAttrString(s_entity, "direction", "forward");
    if (s_direction.length() == 0) s_direction = "forward";

    const std::vector<String> presets = HaWebsocketLogic_GetAttrStringList(s_entity, "preset_modes");
    const String curPreset = HaWebsocketLogic_GetAttrString(s_entity, "preset_mode", "");
    const bool hasPresets = !presets.empty();

    s_overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 190, &s_overlay, true, true);
    lv_obj_add_event_cb(s_overlay, [](lv_event_t* e) {
        if (s_overlay == lv_event_get_target(e)) clearPointers();
    }, LV_EVENT_DELETE, nullptr);

    lv_obj_t* panel = lv_obj_create(s_overlay);
    lv_obj_set_size(panel, 520, hasPresets ? 440 : 370);
    lv_obj_center(panel);
    UIHelper::themePanel(panel);
    lv_obj_add_flag(panel, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_GESTURE_BUBBLE);

    UIHelper::createDialogHeader(panel, w->getName().c_str(),
                                 tr(s_isOn ? StrId::HaSensorStateOn : StrId::HaSensorStateOff),
                                 [](lv_event_t*) { HaDialogFan::hide(); },
                                 nullptr, &s_lblBadge);

    int curY = 70;

    // 1. Toggle-Button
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
        HaWebsocketLogic_CallService("fan", "toggle", s_entity);
    }, LV_EVENT_CLICKED, nullptr);

    curY += 66;

    // 2. Geschwindigkeit (Slider 0..100%)
    s_lblPct = UIHelper::createLabel(panel, "", &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 30, curY);
    lv_label_set_text_fmt(s_lblPct, "%s: %d%%", tr(StrId::HaFanSpeed), pct);
    curY += 28;

    s_sliderPct = UIHelper::createSlider(panel, 460, 22, LV_ALIGN_TOP_MID, 0, curY, 0, 100, pct,
                                         [](lv_event_t* e) {
        if (!s_lblPct || !lv_obj_is_valid(s_lblPct)) return;
        const int v = lv_slider_get_value(lv_event_get_target(e));
        lv_label_set_text_fmt(s_lblPct, "%s: %d%%", tr(StrId::HaFanSpeed), v);
    });
    lv_obj_clear_flag(s_sliderPct, LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_add_event_cb(s_sliderPct, [](lv_event_t* e) {
        const int v = lv_slider_get_value(lv_event_get_target(e));
        JsonDocument doc(HaPsramAlloc());
        doc["percentage"] = v;
        String payload;
        serializeJson(doc, payload);
        HaWebsocketLogic_CallServiceWithData("fan", "set_percentage", s_entity, payload);
        if (v > 0 && !s_isOn) {
            s_isOn = true;
            refreshToggleVisual();
        }
    }, LV_EVENT_RELEASED, nullptr);

    curY += 54;

    // 3. Oszillation-Switch
    UIHelper::createLabel(panel, tr(StrId::HaFanOscillate), &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 30, curY + 10);
    s_swOsc = lv_switch_create(panel);
    lv_obj_set_size(s_swOsc, 64, 34);
    lv_obj_align(s_swOsc, LV_ALIGN_TOP_RIGHT, -30, curY + 4);
    lv_obj_set_style_bg_color(s_swOsc, HaTheme::track(), LV_PART_MAIN);
    lv_obj_set_style_bg_color(s_swOsc, lv_color_hex(HaTheme::roleColor(HaColorRole::Cool)), LV_PART_INDICATOR | LV_STATE_CHECKED);
    if (osc) lv_obj_add_state(s_swOsc, LV_STATE_CHECKED);
    UiSound_AttachClick(s_swOsc);
    lv_obj_add_event_cb(s_swOsc, [](lv_event_t* e) {
        const bool checked = lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED);
        JsonDocument doc(HaPsramAlloc());
        doc["oscillating"] = checked;
        String payload;
        serializeJson(doc, payload);
        HaWebsocketLogic_CallServiceWithData("fan", "oscillate", s_entity, payload);
    }, LV_EVENT_VALUE_CHANGED, nullptr);

    curY += 58;

    // 4. Richtung-Pill (forward / reverse)
    UIHelper::createLabel(panel, tr(StrId::HaFanDirection), &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 30, curY + 12);
    s_btnDir = lv_btn_create(panel);
    lv_obj_set_size(s_btnDir, 180, 44);
    lv_obj_align(s_btnDir, LV_ALIGN_TOP_RIGHT, -30, curY);
    UIHelper::stylePillButton(s_btnDir, 0x555555, false);
    s_lblDir = lv_label_create(s_btnDir);
    lv_obj_set_style_text_font(s_lblDir, &lv_font_montserrat_16, 0);
    lv_obj_center(s_lblDir);
    refreshDirLabel();
    UiSound_AttachClick(s_btnDir);
    lv_obj_add_event_cb(s_btnDir, [](lv_event_t*) {
        s_direction = (s_direction == "forward") ? "reverse" : "forward";
        refreshDirLabel();
        JsonDocument doc(HaPsramAlloc());
        doc["direction"] = s_direction;
        String payload;
        serializeJson(doc, payload);
        HaWebsocketLogic_CallServiceWithData("fan", "set_direction", s_entity, payload);
    }, LV_EVENT_CLICKED, nullptr);

    curY += 62;

    // 5. Preset-Dropdown (falls vorhanden)
    if (hasPresets) {
        UIHelper::createLabel(panel, tr(StrId::HaFanPreset), &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 30, curY + 12);
        String opts;
        int selIdx = 0;
        for (size_t i = 0; i < presets.size(); i++) {
            if (i > 0) opts += "\n";
            opts += presets[i];
            if (presets[i] == curPreset) selIdx = (int)i;
        }
        UIHelper::createDropdown(panel, 260, 46, LV_ALIGN_TOP_RIGHT, -30, curY, opts.c_str(), selIdx,
                                 [](lv_event_t* e) {
            char buf[64];
            lv_dropdown_get_selected_str(lv_event_get_target(e), buf, sizeof(buf));
            JsonDocument doc(HaPsramAlloc());
            doc["preset_mode"] = buf;
            String payload;
            serializeJson(doc, payload);
            HaWebsocketLogic_CallServiceWithData("fan", "set_preset_mode", s_entity, payload);
        });
    }
}
