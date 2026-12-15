#include "HaDialogUpdate.h"
#include "HaDialogPin.h"
#include "HAWidgetBase.h"
#include "UIHelper.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "UiSound.h"
#include "I18n.h"
#include "ViewHomeAssistant.h"
#include "HaWebsocketLogic.h"
#include "SharedData.h"

namespace {

lv_obj_t* s_overlay  = nullptr;
lv_obj_t* s_lblBadge = nullptr;
String    s_entity;

void clearPointers() {
    s_overlay  = nullptr;
    s_lblBadge = nullptr;
}

} // namespace

bool HaDialogUpdate::isActive() { return s_overlay != nullptr; }

void HaDialogUpdate::hide() {
    if (s_overlay && lv_obj_is_valid(s_overlay)) {
        lv_obj_del_async(s_overlay);
    }
    clearPointers();
}

void HaDialogUpdate::show(HAWidget* w) {
    if (!w || s_overlay != nullptr) return;
    playToneI2S(800, 80, true);

    s_entity = w->getEntityId();
    const String state = HaWebsocketLogic_GetState(s_entity);
    const bool availUpdate = (state == "on");

    String title = HaWebsocketLogic_GetAttrString(s_entity, "title", "");
    if (title.length() == 0) title = w->getName();

    const String instV   = HaWebsocketLogic_GetAttrString(s_entity, "installed_version", "");
    const String latV    = HaWebsocketLogic_GetAttrString(s_entity, "latest_version", "");
    String summary       = HaWebsocketLogic_GetAttrString(s_entity, "release_summary", "");
    if (summary.length() == 0) summary = "--";

    s_overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 190, &s_overlay, true, true);
    lv_obj_add_event_cb(s_overlay, [](lv_event_t* e) {
        if (s_overlay == lv_event_get_target(e)) clearPointers();
    }, LV_EVENT_DELETE, nullptr);

    lv_obj_t* panel = lv_obj_create(s_overlay);
    lv_obj_set_size(panel, 600, 460);
    lv_obj_center(panel);
    UIHelper::themePanel(panel);
    lv_obj_add_flag(panel, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_GESTURE_BUBBLE);

    UIHelper::createDialogHeader(panel, title.c_str(),
                                 tr(availUpdate ? StrId::HaUpdateAvailable : StrId::HaUpdateUpToDate),
                                 [](lv_event_t*) { HaDialogUpdate::hide(); },
                                 nullptr, &s_lblBadge);

    // Versionen
    String verStr;
    if (instV.length() > 0 && latV.length() > 0) verStr = instV + "  ->  " + latV;
    else if (instV.length() > 0) verStr = instV;
    else if (latV.length() > 0)  verStr = latV;
    else                         verStr = "--";

    UIHelper::createLabel(panel, verStr.c_str(), &lv_font_montserrat_20, LV_ALIGN_TOP_LEFT, 24, 68,
                          availUpdate ? HaTheme::roleColor(HaColorRole::Action)
                                      : (lv_color_to32(UiTheme::c().muted) & 0xFFFFFF));

    // Scrollbarer Release-Summary-Bereich
    lv_obj_t* scrollBox = lv_obj_create(panel);
    lv_obj_set_size(scrollBox, 552, 260);
    lv_obj_align(scrollBox, LV_ALIGN_TOP_MID, 0, 108);
    lv_obj_set_style_bg_color(scrollBox, HaTheme::control(), 0);
    lv_obj_set_style_border_width(scrollBox, 1, 0);
    lv_obj_set_style_border_color(scrollBox, HaTheme::cardBorder(), 0);
    lv_obj_set_style_radius(scrollBox, 12, 0);
    lv_obj_set_style_pad_all(scrollBox, 14, 0);
    lv_obj_set_scroll_dir(scrollBox, LV_DIR_VER);
    lv_obj_clear_flag(scrollBox, LV_OBJ_FLAG_GESTURE_BUBBLE);

    lv_obj_t* lblSum = lv_label_create(scrollBox);
    lv_label_set_long_mode(lblSum, LV_LABEL_LONG_WRAP);
    lv_obj_set_width(lblSum, 520);
    lv_obj_set_style_text_font(lblSum, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(lblSum, UiTheme::c().text, 0);
    lv_label_set_text(lblSum, summary.c_str());

    // Skip- & Install-Buttons
    lv_obj_t* btnSkip = lv_btn_create(panel);
    lv_obj_set_size(btnSkip, 260, 50);
    lv_obj_align(btnSkip, LV_ALIGN_BOTTOM_LEFT, 24, -20);
    UIHelper::stylePillButton(btnSkip, 0x555555, false);
    lv_obj_t* lblSkip = lv_label_create(btnSkip);
    lv_label_set_text(lblSkip, tr(StrId::HaUpdateSkip));
    lv_obj_set_style_text_font(lblSkip, &lv_font_montserrat_16, 0);
    lv_obj_center(lblSkip);
    UiSound_AttachClick(btnSkip);
    lv_obj_add_event_cb(btnSkip, [](lv_event_t*) {
        HaWebsocketLogic_CallService("update", "skip", s_entity);
        HaDialogUpdate::hide();
    }, LV_EVENT_CLICKED, nullptr);

    const uint32_t actCol = HaTheme::roleColor(HaColorRole::Action);
    lv_obj_t* btnInstall = lv_btn_create(panel);
    lv_obj_set_size(btnInstall, 260, 50);
    lv_obj_align(btnInstall, LV_ALIGN_BOTTOM_RIGHT, -24, -20);
    UIHelper::stylePillButton(btnInstall, actCol, true);
    lv_obj_t* lblInstall = lv_label_create(btnInstall);
    lv_label_set_text(lblInstall, tr(StrId::HaUpdateInstall));
    lv_obj_set_style_text_font(lblInstall, &lv_font_montserrat_16, 0);
    lv_obj_center(lblInstall);
    UiSound_AttachClick(btnInstall);
    lv_obj_add_event_cb(btnInstall, [](lv_event_t*) {
        const String eid = s_entity;
        HaDialogPin::showConfirm(tr(StrId::HaUpdateInstall),
                                 tr(StrId::HaUpdateInstallAsk),
                                 tr(StrId::HaUpdateInstall),
                                 HaTheme::roleColor(HaColorRole::Action),
                                 [eid]() {
            HaWebsocketLogic_CallService("update", "install", eid);
            HaDialogUpdate::hide();
        });
    }, LV_EVENT_CLICKED, nullptr);
}
