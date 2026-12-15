#include "HaDialogSiren.h"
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

lv_obj_t* s_overlay  = nullptr;
lv_obj_t* s_lblBadge = nullptr;
lv_obj_t* s_ddTone   = nullptr;
lv_obj_t* s_lblDur   = nullptr;
lv_obj_t* s_slDur    = nullptr;
lv_obj_t* s_lblVol   = nullptr;
lv_obj_t* s_slVol    = nullptr;
String    s_entity;
bool      s_hasTones = false;

void clearPointers() {
    s_overlay  = nullptr;
    s_lblBadge = nullptr;
    s_ddTone   = nullptr;
    s_lblDur   = nullptr;
    s_slDur    = nullptr;
    s_lblVol   = nullptr;
    s_slVol    = nullptr;
    s_hasTones = false;
}

} // namespace

bool HaDialogSiren::isActive() { return s_overlay != nullptr; }

void HaDialogSiren::hide() {
    if (s_overlay && lv_obj_is_valid(s_overlay)) {
        lv_obj_del_async(s_overlay);
    }
    clearPointers();
}

void HaDialogSiren::show(HAWidget* w) {
    if (!w || s_overlay != nullptr) return;
    playToneI2S(800, 80, true);

    s_entity = w->getEntityId();
    const String state = HaWebsocketLogic_GetState(s_entity);
    const bool isOn = (state == "on");

    const std::vector<String> tones = HaWebsocketLogic_GetAttrStringList(s_entity, "available_tones");
    const String curTone = HaWebsocketLogic_GetAttrString(s_entity, "tone", "");
    s_hasTones = !tones.empty();

    int dur = HaWebsocketLogic_GetAttrInt(s_entity, "duration", 30);
    if (dur < 5) dur = 5;
    if (dur > 120) dur = 120;

    float volF = HaWebsocketLogic_GetAttrFloat(s_entity, "volume_level", 0.8f);
    int volPct = isnan(volF) ? 80 : (int)lroundf(volF * 100.0f);
    if (volPct < 0) volPct = 0;
    if (volPct > 100) volPct = 100;

    s_overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 190, &s_overlay, true, true);
    lv_obj_add_event_cb(s_overlay, [](lv_event_t* e) {
        if (s_overlay == lv_event_get_target(e)) clearPointers();
    }, LV_EVENT_DELETE, nullptr);

    lv_obj_t* panel = lv_obj_create(s_overlay);
    lv_obj_set_size(panel, 520, s_hasTones ? 410 : 340);
    lv_obj_center(panel);
    UIHelper::themePanel(panel);
    lv_obj_add_flag(panel, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_GESTURE_BUBBLE);

    UIHelper::createDialogHeader(panel, w->getName().c_str(),
                                 tr(isOn ? StrId::HaSensorStateOn : StrId::HaSensorStateOff),
                                 [](lv_event_t*) { HaDialogSiren::hide(); },
                                 nullptr, &s_lblBadge);

    int curY = 72;

    if (s_hasTones) {
        UIHelper::createLabel(panel, tr(StrId::HaSirenTone), &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 30, curY + 12);
        String opts;
        int selIdx = 0;
        for (size_t i = 0; i < tones.size(); i++) {
            if (i > 0) opts += "\n";
            opts += tones[i];
            if (tones[i] == curTone) selIdx = (int)i;
        }
        s_ddTone = UIHelper::createDropdown(panel, 280, 46, LV_ALIGN_TOP_RIGHT, -30, curY, opts.c_str(), selIdx);
        curY += 66;
    }

    // Dauer (5..120 s)
    s_lblDur = UIHelper::createLabel(panel, "", &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 30, curY);
    lv_label_set_text_fmt(s_lblDur, "%s %d s", tr(StrId::HaSirenDuration), dur);
    curY += 28;

    s_slDur = UIHelper::createSlider(panel, 460, 22, LV_ALIGN_TOP_MID, 0, curY, 5, 120, dur,
                                     [](lv_event_t* e) {
        if (!s_lblDur || !lv_obj_is_valid(s_lblDur)) return;
        const int v = lv_slider_get_value(lv_event_get_target(e));
        lv_label_set_text_fmt(s_lblDur, "%s %d s", tr(StrId::HaSirenDuration), v);
    });
    lv_obj_clear_flag(s_slDur, LV_OBJ_FLAG_GESTURE_BUBBLE);
    curY += 54;

    // Lautstaerke (0..100%)
    s_lblVol = UIHelper::createLabel(panel, "", &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 30, curY);
    lv_label_set_text_fmt(s_lblVol, "%s %d%%", tr(StrId::HaSirenVolume), volPct);
    curY += 28;

    s_slVol = UIHelper::createSlider(panel, 460, 22, LV_ALIGN_TOP_MID, 0, curY, 0, 100, volPct,
                                     [](lv_event_t* e) {
        if (!s_lblVol || !lv_obj_is_valid(s_lblVol)) return;
        const int v = lv_slider_get_value(lv_event_get_target(e));
        lv_label_set_text_fmt(s_lblVol, "%s %d%%", tr(StrId::HaSirenVolume), v);
    });
    lv_obj_clear_flag(s_slVol, LV_OBJ_FLAG_GESTURE_BUBBLE);

    // Ein / Aus Buttons unten
    const uint32_t alertCol = HaTheme::roleColor(HaColorRole::Alert);
    lv_obj_t* btnOn = lv_btn_create(panel);
    lv_obj_set_size(btnOn, 218, 50);
    lv_obj_align(btnOn, LV_ALIGN_BOTTOM_LEFT, 30, -20);
    UIHelper::stylePillButton(btnOn, alertCol, true);
    lv_obj_t* lblOn = lv_label_create(btnOn);
    lv_label_set_text(lblOn, tr(StrId::HaSensorStateOn));
    lv_obj_set_style_text_font(lblOn, &lv_font_montserrat_20, 0);
    lv_obj_center(lblOn);
    UiSound_AttachClick(btnOn);
    lv_obj_add_event_cb(btnOn, [](lv_event_t*) {
        JsonDocument doc(HaPsramAlloc());
        if (s_hasTones && s_ddTone && lv_obj_is_valid(s_ddTone)) {
            char buf[64];
            lv_dropdown_get_selected_str(s_ddTone, buf, sizeof(buf));
            if (strlen(buf) > 0) doc["tone"] = buf;
        }
        if (s_slDur && lv_obj_is_valid(s_slDur)) {
            doc["duration"] = lv_slider_get_value(s_slDur);
        }
        if (s_slVol && lv_obj_is_valid(s_slVol)) {
            doc["volume_level"] = lv_slider_get_value(s_slVol) / 100.0f;
        }
        String payload;
        serializeJson(doc, payload);
        HaWebsocketLogic_CallServiceWithData("siren", "turn_on", s_entity, payload);
        if (s_lblBadge && lv_obj_is_valid(s_lblBadge)) {
            lv_label_set_text(s_lblBadge, tr(StrId::HaSensorStateOn));
        }
    }, LV_EVENT_CLICKED, nullptr);

    lv_obj_t* btnOff = lv_btn_create(panel);
    lv_obj_set_size(btnOff, 218, 50);
    lv_obj_align(btnOff, LV_ALIGN_BOTTOM_RIGHT, -30, -20);
    UIHelper::stylePillButton(btnOff, 0x555555, false);
    lv_obj_t* lblOff = lv_label_create(btnOff);
    lv_label_set_text(lblOff, tr(StrId::HaSensorStateOff));
    lv_obj_set_style_text_font(lblOff, &lv_font_montserrat_20, 0);
    lv_obj_center(lblOff);
    UiSound_AttachClick(btnOff);
    lv_obj_add_event_cb(btnOff, [](lv_event_t*) {
        HaWebsocketLogic_CallService("siren", "turn_off", s_entity);
        if (s_lblBadge && lv_obj_is_valid(s_lblBadge)) {
            lv_label_set_text(s_lblBadge, tr(StrId::HaSensorStateOff));
        }
    }, LV_EVENT_CLICKED, nullptr);
}
