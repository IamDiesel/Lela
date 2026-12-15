#include "HaDialogPin.h"
#include "UIHelper.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "UiSound.h"
#include "I18n.h"
#include "ViewHomeAssistant.h"
#include "SharedData.h"

namespace {

lv_obj_t* s_overlay = nullptr;
lv_obj_t* s_dotsLbl = nullptr;
lv_obj_t* s_errLbl  = nullptr;
String    s_entered;
String    s_expected;
std::function<void(const String&)> s_onPinConfirm;
std::function<void()>              s_onConfirmOnly;

void clearRefs() {
    s_overlay = nullptr;
    s_dotsLbl = nullptr;
    s_errLbl  = nullptr;
    s_entered = "";
    s_expected = "";
    s_onPinConfirm = nullptr;
    s_onConfirmOnly = nullptr;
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

void submitPin() {
    if (s_expected.length() > 0 && s_entered != s_expected) {
        playToneI2S(300, 150, true);
        if (s_errLbl && lv_obj_is_valid(s_errLbl)) {
            lv_label_set_text(s_errLbl, tr(StrId::HaPinWrong));
            lv_obj_clear_flag(s_errLbl, LV_OBJ_FLAG_HIDDEN);
        }
        s_entered = "";
        updateDots();
        return;
    }
    auto cb = std::move(s_onPinConfirm);
    const String code = (s_expected.length() > 0) ? String("") : s_entered;
    HaDialogPin::hide();
    if (cb) cb(code);
}

} // namespace

bool HaDialogPin::isActive() { return s_overlay != nullptr; }

void HaDialogPin::hide() {
    if (s_overlay && lv_obj_is_valid(s_overlay)) {
        lv_obj_del_async(s_overlay);
    }
    clearRefs();
}

void HaDialogPin::showPin(const char* title, const char* subtitle,
                          const String& expectedLocalPin,
                          std::function<void(const String& code)> onConfirm) {
    if (s_overlay) return;
    playToneI2S(800, 80, true);

    s_entered = "";
    s_expected = expectedLocalPin;
    s_onPinConfirm = std::move(onConfirm);

    s_overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 190, &s_overlay, true, true);
    lv_obj_add_event_cb(s_overlay, [](lv_event_t* e) {
        if (s_overlay == lv_event_get_target(e)) clearRefs();
    }, LV_EVENT_DELETE, nullptr);

    lv_obj_t* panel = lv_obj_create(s_overlay);
    lv_obj_set_size(panel, 420, 520);
    lv_obj_center(panel);
    UIHelper::themePanel(panel);
    lv_obj_add_flag(panel, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_SCROLLABLE);

    UIHelper::createDialogHeader(panel, title ? title : tr(StrId::HaPinTitle), nullptr,
                                 [](lv_event_t*) { HaDialogPin::hide(); });

    if (subtitle && strlen(subtitle) > 0) {
        UIHelper::createLabel(panel, subtitle, &lv_font_montserrat_16, LV_ALIGN_TOP_MID, 0, 58,
                              lv_color_to32(UiTheme::c().muted) & 0xFFFFFF);
    }

    lv_obj_t* codeBox = lv_obj_create(panel);
    lv_obj_set_size(codeBox, 320, 56);
    lv_obj_align(codeBox, LV_ALIGN_TOP_MID, 0, 92);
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
    lv_obj_align(s_errLbl, LV_ALIGN_TOP_MID, 0, 154);
    lv_obj_add_flag(s_errLbl, LV_OBJ_FLAG_HIDDEN);

    static const char* keys[12] = {"1","2","3","4","5","6","7","8","9","⌫","0","OK"};
    const uint32_t okColor = HaTheme::roleColor(HaColorRole::Ok);

    for (int i = 0; i < 12; i++) {
        const int col = i % 3;
        const int row = i / 3;
        const int x = -112 + col * 112;
        const int y = 182 + row * 74;

        lv_obj_t* btn = lv_btn_create(panel);
        lv_obj_set_size(btn, 98, 62);
        lv_obj_align(btn, LV_ALIGN_TOP_MID, x, y);
        const bool isOk = (i == 11);
        UIHelper::stylePillButton(btn, isOk ? okColor : 0x555555, isOk);

        lv_obj_t* lbl = lv_label_create(btn);
        lv_label_set_text(lbl, keys[i]);
        lv_obj_set_style_text_font(lbl, &lv_font_montserrat_24, 0);
        lv_obj_center(lbl);
        UiSound_AttachClick(btn);

        lv_obj_add_event_cb(btn, [](lv_event_t* e) {
            const int idx = (int)(intptr_t)lv_event_get_user_data(e);
            if (idx == 9) { // Backspace
                if (s_entered.length() > 0) s_entered.remove(s_entered.length() - 1);
                updateDots();
            } else if (idx == 11) { // OK
                submitPin();
            } else {
                const char* d = (idx == 10) ? "0" : keys[idx];
                if (s_entered.length() < 8) {
                    s_entered += d;
                    if (s_errLbl && lv_obj_is_valid(s_errLbl)) lv_obj_add_flag(s_errLbl, LV_OBJ_FLAG_HIDDEN);
                    updateDots();
                    if (s_expected.length() > 0 && s_entered.length() == s_expected.length() && s_entered == s_expected) {
                        submitPin();
                    }
                }
            }
        }, LV_EVENT_CLICKED, (void*)(intptr_t)i);
    }
}

void HaDialogPin::showConfirm(const char* title, const char* message,
                              const char* confirmLabel, uint32_t accentHex,
                              std::function<void()> onConfirm) {
    if (s_overlay) return;
    playToneI2S(800, 80, true);
    s_onConfirmOnly = std::move(onConfirm);

    s_overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 190, &s_overlay, true, true);
    lv_obj_add_event_cb(s_overlay, [](lv_event_t* e) {
        if (s_overlay == lv_event_get_target(e)) clearRefs();
    }, LV_EVENT_DELETE, nullptr);

    lv_obj_t* panel = lv_obj_create(s_overlay);
    lv_obj_set_size(panel, 460, 240);
    lv_obj_center(panel);
    UIHelper::themePanel(panel);
    lv_obj_add_flag(panel, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_SCROLLABLE);

    UIHelper::createDialogHeader(panel, title ? title : tr(StrId::HaPinConfirmTitle), nullptr,
                                 [](lv_event_t*) { HaDialogPin::hide(); });

    lv_obj_t* msg = lv_label_create(panel);
    lv_label_set_text(msg, message ? message : "");
    lv_obj_set_style_text_font(msg, &lv_font_montserrat_20, 0);
    lv_obj_set_style_text_align(msg, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_width(msg, 400);
    lv_obj_align(msg, LV_ALIGN_CENTER, 0, -4);

    lv_obj_t* btnCancel = UIHelper::createButton(panel, 180, 52, LV_ALIGN_BOTTOM_LEFT, 24, -18, 0x555555,
                                                 tr(StrId::Cancel), [](lv_event_t*) { HaDialogPin::hide(); });
    UIHelper::stylePillButton(btnCancel, 0x555555, false);

    lv_obj_t* btnOk = UIHelper::createButton(panel, 180, 52, LV_ALIGN_BOTTOM_RIGHT, -24, -18, accentHex,
                                             confirmLabel ? confirmLabel : tr(StrId::HaConfirmBtn),
                                             [](lv_event_t*) {
        auto cb = std::move(s_onConfirmOnly);
        HaDialogPin::hide();
        if (cb) cb();
    });
    UIHelper::stylePillButton(btnOk, accentHex, true);
}
