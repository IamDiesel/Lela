#include "HaDialogAlarm.h"
#include "HaPsramAllocator.h"
#include "HaTheme.h"
#include "HaWebsocketLogic.h"
#include "I18n.h"
#include "SharedData.h"
#include "UIHelper.h"
#include "UiSound.h"
#include "UiTheme.h"
#include "ViewHomeAssistant.h"
#include <ArduinoJson.h>
#include <vector>

namespace {

lv_obj_t* s_overlay  = nullptr;
lv_obj_t* s_badgeLbl = nullptr;
lv_obj_t* s_stateLbl = nullptr;
lv_obj_t* s_stateBox = nullptr;
lv_obj_t* s_dotsLbl  = nullptr;
lv_obj_t* s_errLbl   = nullptr;

String s_entityId;
String s_entered;
String s_localPin;
bool   s_hasLocalPin = false;
bool   s_hasHaCode   = false;
bool   s_codeArmReq  = true;

struct ModeDef {
    const char* service;
    StrId       label;
    HaColorRole role;
};

void clearRefs() {
    s_overlay     = nullptr;
    s_badgeLbl    = nullptr;
    s_stateLbl    = nullptr;
    s_stateBox    = nullptr;
    s_dotsLbl     = nullptr;
    s_errLbl      = nullptr;
    s_entityId    = "";
    s_entered     = "";
    s_localPin    = "";
    s_hasLocalPin = false;
    s_hasHaCode   = false;
    s_codeArmReq  = true;
}

void describeAlarmState(const String& state, String& outText, uint32_t& outColor) {
    if (state == "disarmed") {
        outText  = tr(StrId::HaAlarmDisarmed);
        outColor = HaTheme::roleColor(HaColorRole::Ok);
    } else if (state == "armed_home") {
        outText  = tr(StrId::HaAlarmArmedHome);
        outColor = HaTheme::roleColor(HaColorRole::Heat);
    } else if (state == "armed_away") {
        outText  = tr(StrId::HaAlarmArmedAway);
        outColor = HaTheme::roleColor(HaColorRole::Heat);
    } else if (state == "armed_night") {
        outText  = tr(StrId::HaAlarmArmedNight);
        outColor = HaTheme::roleColor(HaColorRole::Heat);
    } else if (state == "armed_vacation") {
        outText  = tr(StrId::HaAlarmArmedVac);
        outColor = HaTheme::roleColor(HaColorRole::Heat);
    } else if (state == "arming") {
        outText  = tr(StrId::HaAlarmArming);
        outColor = HaTheme::roleColor(HaColorRole::Heat);
    } else if (state == "pending") {
        outText  = tr(StrId::HaAlarmPending);
        outColor = HaTheme::roleColor(HaColorRole::Heat);
    } else if (state == "triggered") {
        outText  = tr(StrId::HaAlarmTriggered);
        outColor = HaTheme::roleColor(HaColorRole::Alert);
    } else if (state == "unavailable" || state == "unknown" || state.length() == 0) {
        outText  = "--";
        outColor = HaTheme::roleColor(HaColorRole::Neutral);
    } else {
        outText  = state;
        outColor = HaTheme::roleColor(HaColorRole::Heat);
    }
}

void updateDots() {
    if (!s_dotsLbl || !lv_obj_is_valid(s_dotsLbl)) return;
    if (s_entered.length() == 0) {
        lv_label_set_text(s_dotsLbl, "• • • •");
        lv_obj_set_style_text_color(s_dotsLbl, UiTheme::c().muted, 0);
        return;
    }
    String masked;
    for (size_t i = 0; i < s_entered.length(); i++) {
        if (i > 0) masked += " ";
        masked += "●";
    }
    lv_label_set_text(s_dotsLbl, masked.c_str());
    lv_obj_set_style_text_color(s_dotsLbl, UiTheme::c().text, 0);
}

void showError(const char* msg) {
    playToneI2S(300, 150, true);
    if (s_errLbl && lv_obj_is_valid(s_errLbl)) {
        lv_label_set_text(s_errLbl, msg);
        lv_obj_clear_flag(s_errLbl, LV_OBJ_FLAG_HIDDEN);
    }
}

void updateStatusUi() {
    const String state = HaWebsocketLogic_GetState(s_entityId);
    String txt;
    uint32_t col = 0;
    describeAlarmState(state, txt, col);

    if (s_badgeLbl && lv_obj_is_valid(s_badgeLbl)) {
        lv_label_set_text(s_badgeLbl, txt.c_str());
        lv_obj_set_style_text_color(s_badgeLbl, lv_color_hex(col), 0);
    }
    if (s_stateLbl && lv_obj_is_valid(s_stateLbl)) {
        lv_label_set_text(s_stateLbl, txt.c_str());
        lv_obj_set_style_text_color(s_stateLbl, lv_color_hex(col), 0);
    }
    if (s_stateBox && lv_obj_is_valid(s_stateBox)) {
        lv_obj_set_style_bg_color(s_stateBox, HaTheme::cardOn(col), 0);
        lv_obj_set_style_border_color(s_stateBox, HaTheme::cardBorderOn(col), 0);
    }
}

void triggerAction(const char* service) {
    if (!service || s_entityId.length() == 0) return;

    if (s_hasLocalPin) {
        if (s_entered != s_localPin) {
            showError(tr(StrId::HaPinWrong));
            s_entered = "";
            updateDots();
            return;
        }
        const String ent = s_entityId;
        HaDialogAlarm::hide();
        HaWebsocketLogic_CallService("alarm_control_panel", service, ent);
        return;
    }

    if (s_hasHaCode) {
        const bool isDisarm = (strcmp(service, "alarm_disarm") == 0);
        if ((isDisarm || s_codeArmReq) && s_entered.length() == 0) {
            showError(tr(StrId::HaPinEnterCode));
            return;
        }
        const String ent  = s_entityId;
        const String code = s_entered;
        HaDialogAlarm::hide();

        if (code.length() > 0) {
            JsonDocument doc(HaPsramAlloc());
            doc["code"] = code;
            String payload;
            serializeJson(doc, payload);
            HaWebsocketLogic_CallServiceWithData("alarm_control_panel", service, ent, payload);
        } else {
            HaWebsocketLogic_CallService("alarm_control_panel", service, ent);
        }
        return;
    }

    const String ent = s_entityId;
    HaDialogAlarm::hide();
    HaWebsocketLogic_CallService("alarm_control_panel", service, ent);
}

} // namespace

bool HaDialogAlarm::isActive() {
    return s_overlay != nullptr;
}

void HaDialogAlarm::hide() {
    if (s_overlay && lv_obj_is_valid(s_overlay)) {
        lv_obj_del_async(s_overlay);
    }
    clearRefs();
}

void HaDialogAlarm::refreshIfOpen(const String& entityId) {
    if (!s_overlay || s_entityId != entityId) return;
    updateStatusUi();
}

void HaDialogAlarm::show(HAWidget* w) {
    if (!w || s_overlay != nullptr || !ViewHomeAssistant::screen) return;
    playToneI2S(800, 80, true);

    s_entityId = w->getEntityId();
    s_entered  = "";
    s_localPin = w->getPinCode();

    const String codeFormat = HaWebsocketLogic_GetAttrString(s_entityId, "code_format");
    s_hasLocalPin = (s_localPin.length() > 0 && s_localPin != "confirm");
    s_hasHaCode   = (codeFormat.length() > 0 && codeFormat != "null" && codeFormat != "None");
    s_codeArmReq  = HaWebsocketLogic_GetAttrBool(s_entityId, "code_arm_required", true);

    const bool showKeypad = s_hasLocalPin || s_hasHaCode;

    uint32_t features = HaWebsocketLogic_GetSupportedFeatures(s_entityId);
    if (features == 0) {
        features = 1u | 2u | 4u; // Fallback falls Attribute noch nicht geladen
    }

    std::vector<ModeDef> modes;
    modes.push_back({"alarm_disarm", StrId::HaAlarmDisarm, HaColorRole::Ok});
    if (features & 1u)  modes.push_back({"alarm_arm_home",     StrId::HaAlarmArmHome,  HaColorRole::Heat});
    if (features & 2u)  modes.push_back({"alarm_arm_away",     StrId::HaAlarmArmAway,  HaColorRole::Alert});
    if (features & 4u)  modes.push_back({"alarm_arm_night",    StrId::HaAlarmArmNight, HaColorRole::Cool});
    if (features & 32u) modes.push_back({"alarm_arm_vacation", StrId::HaAlarmArmedVac, HaColorRole::Cool});

    s_overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 190, &s_overlay, true, true);
    lv_obj_add_event_cb(s_overlay, [](lv_event_t* e) {
        if (s_overlay == lv_event_get_target(e)) clearRefs();
    }, LV_EVENT_DELETE, nullptr);

    const lv_coord_t panelW = showKeypad ? 760 : 440;
    const lv_coord_t btnsH  = (lv_coord_t)modes.size() * 64 + 140;
    const lv_coord_t panelH = showKeypad ? max((lv_coord_t)500, btnsH) : btnsH;

    lv_obj_t* panel = lv_obj_create(s_overlay);
    lv_obj_set_size(panel, panelW, min(panelH, (lv_coord_t)640));
    lv_obj_center(panel);
    UIHelper::themePanel(panel);
    lv_obj_add_flag(panel, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_SCROLLABLE);

    String statusTxt;
    uint32_t statusCol = 0;
    describeAlarmState(HaWebsocketLogic_GetState(s_entityId), statusTxt, statusCol);

    const String title = w->getName();
    UIHelper::createDialogHeader(panel, title.c_str(), statusTxt.c_str(),
                                 [](lv_event_t*) { HaDialogAlarm::hide(); },
                                 nullptr, &s_badgeLbl);

    if (showKeypad) {
        // Linke Spalte: Code-Feld + Ziffernblock (0..9, Clear, Backspace)
        lv_obj_t* codeBox = lv_obj_create(panel);
        lv_obj_set_size(codeBox, 316, 56);
        lv_obj_align(codeBox, LV_ALIGN_TOP_LEFT, 24, 72);
        lv_obj_set_style_bg_color(codeBox, HaTheme::control(), 0);
        lv_obj_set_style_border_width(codeBox, 1, 0);
        lv_obj_set_style_border_color(codeBox, HaTheme::cardBorder(), 0);
        lv_obj_set_style_radius(codeBox, 14, 0);
        lv_obj_clear_flag(codeBox, LV_OBJ_FLAG_SCROLLABLE);

        s_dotsLbl = lv_label_create(codeBox);
        lv_obj_set_style_text_font(s_dotsLbl, &lv_font_montserrat_24, 0);
        lv_obj_center(s_dotsLbl);
        updateDots();

        s_errLbl = lv_label_create(panel);
        lv_obj_set_style_text_font(s_errLbl, &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(s_errLbl, lv_color_hex(HaTheme::roleColor(HaColorRole::Alert)), 0);
        lv_obj_set_width(s_errLbl, 316);
        lv_obj_set_style_text_align(s_errLbl, LV_TEXT_ALIGN_CENTER, 0);
        lv_obj_align(s_errLbl, LV_ALIGN_TOP_LEFT, 24, 134);
        lv_obj_add_flag(s_errLbl, LV_OBJ_FLAG_HIDDEN);

        static const char* keys[12] = {"1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "⌫"};
        const uint32_t alertCol = HaTheme::roleColor(HaColorRole::Alert);

        for (int i = 0; i < 12; i++) {
            const int col = i % 3;
            const int row = i / 3;
            const int x = 24 + col * 108;
            const int y = 162 + row * 74;

            lv_obj_t* btn = lv_btn_create(panel);
            lv_obj_set_size(btn, 98, 62);
            lv_obj_align(btn, LV_ALIGN_TOP_LEFT, x, y);
            const bool isClear = (i == 9);
            UIHelper::stylePillButton(btn, isClear ? alertCol : 0x555555, false);

            lv_obj_t* lbl = lv_label_create(btn);
            lv_label_set_text(lbl, keys[i]);
            lv_obj_set_style_text_font(lbl, &lv_font_montserrat_24, 0);
            if (isClear) lv_obj_set_style_text_color(lbl, lv_color_hex(alertCol), 0);
            lv_obj_center(lbl);
            UiSound_AttachClick(btn);

            lv_obj_add_event_cb(btn, [](lv_event_t* e) {
                const int idx = (int)(intptr_t)lv_event_get_user_data(e);
                if (idx == 9) { // Clear
                    s_entered = "";
                    if (s_errLbl && lv_obj_is_valid(s_errLbl)) lv_obj_add_flag(s_errLbl, LV_OBJ_FLAG_HIDDEN);
                    updateDots();
                } else if (idx == 11) { // Backspace
                    if (s_entered.length() > 0) s_entered.remove(s_entered.length() - 1);
                    if (s_errLbl && lv_obj_is_valid(s_errLbl)) lv_obj_add_flag(s_errLbl, LV_OBJ_FLAG_HIDDEN);
                    updateDots();
                } else {
                    const char* d = (idx == 10) ? "0" : keys[idx];
                    if (s_entered.length() < 12) {
                        s_entered += d;
                        if (s_errLbl && lv_obj_is_valid(s_errLbl)) lv_obj_add_flag(s_errLbl, LV_OBJ_FLAG_HIDDEN);
                        updateDots();
                    }
                }
            }, LV_EVENT_CLICKED, (void*)(intptr_t)i);
        }
    }

    // Rechte Spalte (bzw. zentriert ohne Keypad): Status-Banner + Modus-Buttons
    const lv_coord_t colX = showKeypad ? 380 : 28;
    const lv_coord_t colW = showKeypad ? 352 : (panelW - 56);

    s_stateBox = lv_obj_create(panel);
    lv_obj_set_size(s_stateBox, colW, 64);
    lv_obj_align(s_stateBox, LV_ALIGN_TOP_LEFT, colX, 72);
    lv_obj_set_style_radius(s_stateBox, 14, 0);
    lv_obj_set_style_border_width(s_stateBox, 1, 0);
    lv_obj_clear_flag(s_stateBox, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);

    s_stateLbl = lv_label_create(s_stateBox);
    lv_obj_set_style_text_font(s_stateLbl, &lv_font_montserrat_24, 0);
    lv_obj_center(s_stateLbl);

    updateStatusUi();

    lv_coord_t btnY = 154;
    for (size_t i = 0; i < modes.size(); i++) {
        const ModeDef& m = modes[i];
        const uint32_t colHex = HaTheme::roleColor(m.role);

        lv_obj_t* btn = lv_btn_create(panel);
        lv_obj_set_size(btn, colW, 56);
        lv_obj_align(btn, LV_ALIGN_TOP_LEFT, colX, btnY);
        UIHelper::stylePillButton(btn, colHex, i == 0);

        lv_obj_t* lbl = lv_label_create(btn);
        lv_label_set_text(lbl, tr(m.label));
        lv_obj_set_style_text_font(lbl, &lv_font_montserrat_20, 0);
        if (i != 0) lv_obj_set_style_text_color(lbl, lv_color_hex(colHex), 0);
        lv_obj_center(lbl);
        UiSound_AttachClick(btn);

        lv_obj_add_event_cb(btn, [](lv_event_t* e) {
            const char* svc = (const char*)lv_event_get_user_data(e);
            triggerAction(svc);
        }, LV_EVENT_CLICKED, (void*)m.service);

        btnY += 66;
    }
}
