#include "HaDialogRemote.h"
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
#include <vector>

namespace {

lv_obj_t* s_overlay   = nullptr;
lv_obj_t* s_lblBadge  = nullptr;
lv_obj_t* s_btnToggle = nullptr;
lv_obj_t* s_lblToggle = nullptr;
String    s_entity;
bool      s_isOn      = false;
std::vector<String> s_commands;

void clearPointers() {
    s_overlay   = nullptr;
    s_lblBadge  = nullptr;
    s_btnToggle = nullptr;
    s_lblToggle = nullptr;
    s_commands.clear();
}

void refreshToggleVisual() {
    const uint32_t onCol = HaTheme::roleColor(HaColorRole::Action);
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

void appendSplitCommands(const String& raw, std::vector<String>& out) {
    int start = 0;
    while (start < (int)raw.length()) {
        int end = raw.indexOf(',', start);
        if (end == -1) end = raw.length();
        String tok = raw.substring(start, end);
        tok.trim();
        if (tok.length() > 0) out.push_back(tok);
        start = end + 1;
    }
}

} // namespace

bool HaDialogRemote::isActive() { return s_overlay != nullptr; }

void HaDialogRemote::hide() {
    if (s_overlay && lv_obj_is_valid(s_overlay)) {
        lv_obj_del_async(s_overlay);
    }
    clearPointers();
}

void HaDialogRemote::show(HAWidget* w) {
    if (!w || s_overlay != nullptr) return;
    playToneI2S(800, 80, true);

    s_entity = w->getEntityId();
    const String state = HaWebsocketLogic_GetState(s_entity);
    s_isOn = (state == "on");

    const std::vector<String> activities = HaWebsocketLogic_GetAttrStringList(s_entity, "activity_list");
    const String curAct = HaWebsocketLogic_GetAttrString(s_entity, "current_activity", "");
    const bool hasActivities = !activities.empty();

    s_commands.clear();
    for (const auto& entry : w->getExtraEntities()) {
        appendSplitCommands(entry, s_commands);
    }
    if (s_commands.empty()) {
        appendSplitCommands("power,up,down,left,right,select,back,home", s_commands);
    }

    s_overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 190, &s_overlay, true, true);
    lv_obj_add_event_cb(s_overlay, [](lv_event_t* e) {
        if (s_overlay == lv_event_get_target(e)) clearPointers();
    }, LV_EVENT_DELETE, nullptr);

    lv_obj_t* panel = lv_obj_create(s_overlay);
    lv_obj_set_size(panel, 560, hasActivities ? 480 : 415);
    lv_obj_center(panel);
    UIHelper::themePanel(panel);
    lv_obj_add_flag(panel, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_GESTURE_BUBBLE);

    UIHelper::createDialogHeader(panel, w->getName().c_str(),
                                 tr(s_isOn ? StrId::HaSensorStateOn : StrId::HaSensorStateOff),
                                 [](lv_event_t*) { HaDialogRemote::hide(); },
                                 nullptr, &s_lblBadge);

    int curY = 70;

    // 1. Ein/Aus-Button
    s_btnToggle = lv_btn_create(panel);
    lv_obj_set_size(s_btnToggle, 500, 48);
    lv_obj_align(s_btnToggle, LV_ALIGN_TOP_MID, 0, curY);
    s_lblToggle = lv_label_create(s_btnToggle);
    lv_obj_set_style_text_font(s_lblToggle, &lv_font_montserrat_20, 0);
    lv_obj_center(s_lblToggle);
    refreshToggleVisual();
    UiSound_AttachClick(s_btnToggle);
    lv_obj_add_event_cb(s_btnToggle, [](lv_event_t*) {
        s_isOn = !s_isOn;
        refreshToggleVisual();
        HaWebsocketLogic_CallService("remote", "toggle", s_entity);
    }, LV_EVENT_CLICKED, nullptr);

    curY += 66;

    // 2. Aktivitaeten-Liste (falls vorhanden)
    if (hasActivities) {
        UIHelper::createLabel(panel, tr(StrId::HaRemoteActivity), &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 30, curY + 12);
        String opts;
        int selIdx = 0;
        for (size_t i = 0; i < activities.size(); i++) {
            if (i > 0) opts += "\n";
            opts += activities[i];
            if (activities[i] == curAct) selIdx = (int)i;
        }
        UIHelper::createDropdown(panel, 310, 46, LV_ALIGN_TOP_RIGHT, -30, curY, opts.c_str(), selIdx,
                                 [](lv_event_t* e) {
            char buf[64];
            lv_dropdown_get_selected_str(lv_event_get_target(e), buf, sizeof(buf));
            JsonDocument doc(HaPsramAlloc());
            doc["activity"] = buf;
            String payload;
            serializeJson(doc, payload);
            HaWebsocketLogic_CallServiceWithData("remote", "turn_on", s_entity, payload);
            if (!s_isOn) {
                s_isOn = true;
                refreshToggleVisual();
            }
        });
        curY += 64;
    }

    // 3. Schnellbefehle
    UIHelper::createLabel(panel, tr(StrId::HaRemoteCommands), &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 30, curY);
    curY += 28;

    const int gridH = (hasActivities ? 480 : 415) - curY - 18;
    lv_obj_t* grid = lv_obj_create(panel);
    lv_obj_set_size(grid, 500, max(100, gridH));
    lv_obj_align(grid, LV_ALIGN_TOP_MID, 0, curY);
    lv_obj_set_style_bg_opa(grid, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(grid, 0, 0);
    lv_obj_set_style_pad_all(grid, 2, 0);
    lv_obj_set_style_pad_row(grid, 10, 0);
    lv_obj_set_style_pad_column(grid, 10, 0);
    lv_obj_set_flex_flow(grid, LV_FLEX_FLOW_ROW_WRAP);
    lv_obj_set_flex_align(grid, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_START);
    lv_obj_clear_flag(grid, LV_OBJ_FLAG_GESTURE_BUBBLE);

    for (size_t i = 0; i < s_commands.size(); i++) {
        lv_obj_t* btn = lv_btn_create(grid);
        lv_obj_set_size(btn, 114, 48);
        UIHelper::stylePillButton(btn, 0x555555, false);
        lv_obj_t* lbl = lv_label_create(btn);
        lv_label_set_long_mode(lbl, LV_LABEL_LONG_DOT);
        lv_obj_set_width(lbl, 98);
        lv_obj_set_style_text_align(lbl, LV_TEXT_ALIGN_CENTER, 0);
        lv_obj_set_style_text_font(lbl, &lv_font_montserrat_14, 0);
        lv_label_set_text(lbl, s_commands[i].c_str());
        lv_obj_center(lbl);
        UiSound_AttachClick(btn);

        lv_obj_add_event_cb(btn, [](lv_event_t* e) {
            const size_t idx = (size_t)(intptr_t)lv_event_get_user_data(e);
            if (idx >= s_commands.size()) return;
            JsonDocument doc(HaPsramAlloc());
            doc["command"] = s_commands[idx];
            String payload;
            serializeJson(doc, payload);
            HaWebsocketLogic_CallServiceWithData("remote", "send_command", s_entity, payload);
        }, LV_EVENT_CLICKED, (void*)(intptr_t)i);
    }
}
