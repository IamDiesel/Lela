#include "HALockWidget.h"
#include "HaDialogPin.h"
#include "HaPsramAllocator.h"
#include "HaTheme.h"
#include "HaWebsocketLogic.h"
#include "I18n.h"
#include "UiTheme.h"
#include <ArduinoJson.h>
#include <algorithm>

namespace {

constexpr uint32_t LOCK_FEEDBACK_TIMEOUT_MS = 6000;

void sendLockService(const String& entityId, const String& service, const String& code) {
    if (code.length() > 0) {
        JsonDocument doc(HaPsramAlloc());
        doc["code"] = code;
        String payload;
        serializeJson(doc, payload);
        HaWebsocketLogic_CallServiceWithData("lock", service, entityId, payload);
    } else {
        HaWebsocketLogic_CallService("lock", service, entityId);
    }
}

} // namespace

HALockWidget::HALockWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                           int x, int y, int w, int h,
                           const char* name, const char* mdi_icon,
                           const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {
    relayout();
    updateState("unknown");
}

void HALockWidget::relayout() {
    if (!sub_label) return;
    if (sizeClass() == WidgetSizeClass::Large) {
        lv_obj_set_style_text_font(sub_label, &lv_font_montserrat_16, 0);
        lv_obj_align(sub_label, LV_ALIGN_CENTER, 0, 12);
    } else {
        lv_obj_set_style_text_font(sub_label, &lv_font_montserrat_12, 0);
        lv_obj_align(sub_label, LV_ALIGN_CENTER, 0, 14);
    }
}

void HALockWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
}

void HALockWidget::setAlignments(int i_align, int t_align, int s_align,
                                 int i_margin, int t_margin, int s_margin) {
    HAWidget::setAlignments(i_align, t_align, s_align, i_margin, t_margin, s_margin);
    relayout();
}

void HALockWidget::updateState(String state) {
    if (pendingFeedbackBlocks(state)) return;
    HAWidget::updateState(state);

    const bool unavail = isStateUnavailable(state);
    const bool isLockedLike = (state == "locked" || state == "locking");

    if (icon_label && mdi_icon.length() == 0) {
        lv_label_set_text(icon_label, getSafeIcon(isLockedLike ? "mdi:lock" : "mdi:lock-open").c_str());
    }

    String stateText;
    bool active = false;
    uint32_t accent = HaTheme::roleColor(HaColorRole::Neutral);

    if (unavail) {
        stateText = (state == "unavailable" || state.length() == 0) ? "--" : state;
    } else if (state == "locked") {
        stateText = tr(StrId::HaLockLocked);
        active = false;
        accent = hasCustomColorOff() ? roleColorOffOr(HaColorRole::Ok)
                                     : HaTheme::roleColor(HaColorRole::Ok);
    } else if (state == "locking") {
        stateText = tr(StrId::HaLockLocking);
        active = true;
        accent = hasCustomColorOn() ? roleColorOnOr(HaColorRole::Ok)
                                    : HaTheme::roleColor(HaColorRole::Ok);
    } else if (state == "unlocked") {
        stateText = tr(StrId::HaLockUnlocked);
        active = true;
        accent = roleColorOnOr(HaColorRole::Heat);
    } else if (state == "unlocking") {
        stateText = tr(StrId::HaLockUnlocking);
        active = true;
        accent = roleColorOnOr(HaColorRole::Heat);
    } else if (state == "open") {
        stateText = tr(StrId::Open);
        active = true;
        accent = roleColorOnOr(HaColorRole::Heat);
    } else if (state == "jammed") {
        stateText = tr(StrId::HaLockJammed);
        active = true;
        accent = HaTheme::roleColor(HaColorRole::Alert);
    } else {
        stateText = state;
        accent = HaTheme::roleColor(HaColorRole::Neutral);
    }

    applyCardStyle(active, accent, unavail);
    setSubText(stateText, unavail ? 0xFFFFFFFFu : accent);
    relayout();
}

void HALockWidget::onClick() {
    if (HAWidget::editModeActive) return;

    const String service = (current_state == "locked") ? String("unlock") : String("lock");
    const String codeFormat = HaWebsocketLogic_GetAttrString(entity_id, "code_format");
    const String localPin = getPinCode();
    const String ent = entity_id;
    const String title = widget_name;
    const char* askMsg = (service == "unlock") ? tr(StrId::HaLockUnlockAsk) : tr(StrId::HaLockLockAsk);
    const uint32_t accent = (service == "unlock")
        ? HaTheme::roleColor(HaColorRole::Heat)
        : HaTheme::roleColor(HaColorRole::Ok);
    HAWidget* self = this;

    if (localPin == "confirm") {
        HaDialogPin::showConfirm(title.c_str(), askMsg, tr(StrId::HaConfirmBtn), accent,
                               [ent, service, self]() {
            if (std::find(HAWidget::all_active_widgets.begin(), HAWidget::all_active_widgets.end(), self)
                != HAWidget::all_active_widgets.end()) {
                static_cast<HALockWidget*>(self)->beginPendingFeedback(LOCK_FEEDBACK_TIMEOUT_MS);
            }
            sendLockService(ent, service, "");
        });
    } else if (localPin.length() > 0) {
        HaDialogPin::showPin(title.c_str(), askMsg, localPin,
                           [ent, service, self](const String&) {
            if (std::find(HAWidget::all_active_widgets.begin(), HAWidget::all_active_widgets.end(), self)
                != HAWidget::all_active_widgets.end()) {
                static_cast<HALockWidget*>(self)->beginPendingFeedback(LOCK_FEEDBACK_TIMEOUT_MS);
            }
            sendLockService(ent, service, "");
        });
    } else if (codeFormat.length() > 0 && codeFormat != "null" && codeFormat != "None") {
        HaDialogPin::showPin(title.c_str(), tr(StrId::HaPinEnterCode), "",
                           [ent, service, self](const String& code) {
            if (std::find(HAWidget::all_active_widgets.begin(), HAWidget::all_active_widgets.end(), self)
                != HAWidget::all_active_widgets.end()) {
                static_cast<HALockWidget*>(self)->beginPendingFeedback(LOCK_FEEDBACK_TIMEOUT_MS);
            }
            sendLockService(ent, service, code);
        });
    } else {
        HaDialogPin::showConfirm(title.c_str(), askMsg, tr(StrId::HaConfirmBtn), accent,
                               [ent, service, self]() {
            if (std::find(HAWidget::all_active_widgets.begin(), HAWidget::all_active_widgets.end(), self)
                != HAWidget::all_active_widgets.end()) {
                static_cast<HALockWidget*>(self)->beginPendingFeedback(LOCK_FEEDBACK_TIMEOUT_MS);
            }
            sendLockService(ent, service, "");
        });
    }
}
