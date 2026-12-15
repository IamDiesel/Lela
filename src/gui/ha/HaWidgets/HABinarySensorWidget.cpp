#include "HABinarySensorWidget.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "I18n.h"

namespace {

struct BinSensorSpec {
    const char* device_class;
    StrId       text_on;
    StrId       text_off;
    const char* icon_on;
    const char* icon_off;
    HaColorRole role_on;
    HaColorRole role_off;
};

static const BinSensorSpec kBinSpecs[] = {
    { "door",             StrId::HaSensorStateOpen,   StrId::HaSensorStateClosed, "mdi:door-open",       "mdi:door-closed",   HaColorRole::Heat,    HaColorRole::Ok      },
    { "window",           StrId::HaSensorStateOpen,   StrId::HaSensorStateClosed, "mdi:window-open",     "mdi:window-closed", HaColorRole::Heat,    HaColorRole::Neutral },
    { "garage_door",      StrId::HaSensorStateOpen,   StrId::HaSensorStateClosed, "mdi:garage-open",     "mdi:garage",        HaColorRole::Alert,   HaColorRole::Ok      },
    { "opening",          StrId::HaSensorStateOpen,   StrId::HaSensorStateClosed, "mdi:door-open",       "mdi:door-closed",   HaColorRole::Heat,    HaColorRole::Neutral },
    { "motion",           StrId::HaBinMotion,         StrId::HaBinClear,          "mdi:motion-sensor",   "mdi:motion-sensor", HaColorRole::Heat,    HaColorRole::Neutral },
    { "occupancy",        StrId::HaBinOccupied,       StrId::HaBinFree,           "mdi:motion-sensor",   "mdi:check-circle",  HaColorRole::Heat,    HaColorRole::Neutral },
    { "presence",         StrId::HaSensorStateHome,   StrId::HaSensorStateAway,   "mdi:home",            "mdi:home",          HaColorRole::Ok,      HaColorRole::Neutral },
    { "moisture",         StrId::HaBinWet,            StrId::HaBinDry,            "mdi:water",           "mdi:check-circle",  HaColorRole::Alert,   HaColorRole::Ok      },
    { "smoke",            StrId::HaBinSmoke,          StrId::HaBinClear,          "mdi:smoke-detector",  "mdi:check-circle",  HaColorRole::Alert,   HaColorRole::Ok      },
    { "gas",              StrId::HaBinGas,            StrId::HaBinClear,          "mdi:alert",           "mdi:check-circle",  HaColorRole::Alert,   HaColorRole::Ok      },
    { "heat",             StrId::HaBinDetected,       StrId::HaBinNormal,         "mdi:fire",            "mdi:check-circle",  HaColorRole::Heat,    HaColorRole::Neutral },
    { "cold",             StrId::HaBinDetected,       StrId::HaBinNormal,         "mdi:snowflake",       "mdi:check-circle",  HaColorRole::Cool,    HaColorRole::Neutral },
    { "battery",          StrId::HaBinProblem,        StrId::HaBinNormal,         "mdi:alert",           "mdi:battery",       HaColorRole::Alert,   HaColorRole::Ok      },
    { "battery_charging", StrId::HaBinCharging,       StrId::HaBinNormal,         "mdi:battery-charging","mdi:battery",       HaColorRole::Ok,      HaColorRole::Neutral },
    { "connectivity",     StrId::Connected,           StrId::Disconnected,        "mdi:wifi",            "mdi:wifi-off",      HaColorRole::Ok,      HaColorRole::Alert   },
    { "plug",             StrId::HaSensorStateOn,     StrId::HaSensorStateOff,    "mdi:power",           "mdi:power",         HaColorRole::Ok,      HaColorRole::Neutral },
    { "power",            StrId::HaSensorStateOn,     StrId::HaSensorStateOff,    "mdi:lightning-bolt",  "mdi:power",         HaColorRole::Heat,    HaColorRole::Neutral },
    { "lock",             StrId::HaLockUnlocked,      StrId::HaLockLocked,        "mdi:lock-open",       "mdi:lock",          HaColorRole::Alert,   HaColorRole::Ok      },
    { "problem",          StrId::HaBinProblem,        StrId::HaBinOk,             "mdi:alert",           "mdi:check-circle",  HaColorRole::Alert,   HaColorRole::Ok      },
    { "safety",           StrId::HaBinProblem,        StrId::HaBinOk,             "mdi:alert",           "mdi:shield-check",  HaColorRole::Alert,   HaColorRole::Ok      },
    { "vibration",        StrId::HaBinDetected,       StrId::HaBinClear,          "mdi:bell-badge",      "mdi:check-circle",  HaColorRole::Heat,    HaColorRole::Neutral },
    { "sound",            StrId::HaBinDetected,       StrId::HaBinClear,          "mdi:volume-high",     "mdi:volume-off",    HaColorRole::Heat,    HaColorRole::Neutral },
    { "light",            StrId::HaBinDetected,       StrId::HaBinClear,          "mdi:lightbulb-on",    "mdi:lightbulb-outline", HaColorRole::Light, HaColorRole::Neutral },
    { "running",          StrId::Active,              StrId::HaSensorStateOff,    "mdi:play",            "mdi:stop",          HaColorRole::Ok,      HaColorRole::Neutral },
    { "update",           StrId::HaUpdateAvailable,   StrId::HaUpdateUpToDate,    "mdi:download-circle", "mdi:check-circle",  HaColorRole::Action,  HaColorRole::Ok      },
};

static const BinSensorSpec kDefaultSpec = {
    "", StrId::HaSensorStateOn, StrId::HaSensorStateOff, "mdi:power", "mdi:power", HaColorRole::Sensor, HaColorRole::Neutral
};

const BinSensorSpec& findSpec(const String& dc) {
    for (const auto& s : kBinSpecs) {
        if (dc == s.device_class) return s;
    }
    return kDefaultSpec;
}

} // namespace

HABinarySensorWidget::HABinarySensorWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                                           int x, int y, int w, int h,
                                           const char* name, const char* mdi_icon,
                                           const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {

    status_pill = lv_obj_create(container);
    lv_obj_set_style_radius(status_pill, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_border_width(status_pill, 0, 0);
    lv_obj_clear_flag(status_pill, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(status_pill, LV_OBJ_FLAG_EVENT_BUBBLE);

    status_lbl = lv_label_create(status_pill);
    lv_obj_set_style_text_font(status_lbl, &lv_font_montserrat_14, 0);
    lv_label_set_long_mode(status_lbl, LV_LABEL_LONG_DOT);
    lv_label_set_text(status_lbl, "--");
    lv_obj_center(status_lbl);

    relayout();
    updateState("unknown");
}

void HABinarySensorWidget::relayout() {
    if (!container || !status_pill || !status_lbl) return;
    const int w = getW();
    const WidgetSizeClass sc = sizeClass();

    if (sc == WidgetSizeClass::Compact) {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 10, 8);
        lv_obj_set_size(status_pill, LV_SIZE_CONTENT, 26);
        lv_obj_set_style_max_width(status_pill, max(48, w - 74), 0);
        lv_obj_set_style_bg_opa(status_pill, LV_OPA_TRANSP, 0);
        lv_obj_set_style_pad_hor(status_pill, 2, 0);
        lv_obj_set_style_pad_ver(status_pill, 2, 0);
        lv_obj_align(status_pill, LV_ALIGN_TOP_RIGHT, -10, 19);
        lv_obj_set_style_text_font(status_lbl, &lv_font_montserrat_14, 0);

        if (name_label) {
            lv_obj_set_width(name_label, max(40, w - 16));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_CENTER, 0);
            lv_obj_align(name_label, LV_ALIGN_BOTTOM_MID, 0, -6);
        }
    } else if (sc == WidgetSizeClass::Wide) {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_LEFT_MID, 14, 0);
        lv_obj_set_size(status_pill, LV_SIZE_CONTENT, 32);
        lv_obj_set_style_max_width(status_pill, 130, 0);
        lv_obj_set_style_bg_opa(status_pill, LV_OPA_COVER, 0);
        lv_obj_set_style_pad_hor(status_pill, 12, 0);
        lv_obj_set_style_pad_ver(status_pill, 4, 0);
        lv_obj_align(status_pill, LV_ALIGN_RIGHT_MID, -14, 0);
        lv_obj_set_style_text_font(status_lbl, &lv_font_montserrat_14, 0);

        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 200));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_LEFT_MID, 76, 0);
        }
    } else {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 16, 16);
        lv_obj_set_size(status_pill, LV_SIZE_CONTENT, 34);
        lv_obj_set_style_max_width(status_pill, 160, 0);
        lv_obj_set_style_bg_opa(status_pill, LV_OPA_COVER, 0);
        lv_obj_set_style_pad_hor(status_pill, 14, 0);
        lv_obj_set_style_pad_ver(status_pill, 5, 0);
        lv_obj_align(status_pill, LV_ALIGN_TOP_RIGHT, -16, 22);
        lv_obj_set_style_text_font(status_lbl, &lv_font_montserrat_16, 0);

        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 32));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_BOTTOM_LEFT, 16, -16);
        }
    }
}

void HABinarySensorWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
}

void HABinarySensorWidget::updateState(String state) {
    if (this->current_state == state) return;
    HAWidget::updateState(state);

    const bool unavail = isStateUnavailable(state);
    const String dc = HaWebsocketLogic_GetDeviceClass(entity_id);
    const BinSensorSpec& spec = findSpec(dc);

    const bool isOn = (!unavail) &&
                      (state == "on" || state == "open" || state == "home" || state == "true" || state == "1");

    const uint32_t onCol = roleColorOnOr(spec.role_on);
    const uint32_t offCol = roleColorOffOr(spec.role_off);
    const uint32_t accent = isOn ? onCol : offCol;

    // Fuer connectivity/problem etc. wird ein Alarmzustand auch aktiv hervorgehoben,
    // bei regulaeren Zustaenden folgt active = isOn.
    const bool cardActive = isOn;
    applyCardStyle(cardActive, accent, unavail);

    if (icon_label && (mdi_icon.length() == 0 || mdi_icon == "Standard")) {
        const char* iconName = isOn ? spec.icon_on : spec.icon_off;
        lv_label_set_text(icon_label, getSafeIcon(iconName).c_str());
    }

    if (status_lbl && status_pill) {
        if (unavail) {
            lv_label_set_text(status_lbl, "--");
            lv_obj_set_style_text_color(status_lbl, UiTheme::c().muted, 0);
            if (sizeClass() != WidgetSizeClass::Compact) {
                lv_obj_set_style_bg_color(status_pill, HaTheme::control(), 0);
            }
        } else {
            lv_label_set_text(status_lbl, tr(isOn ? spec.text_on : spec.text_off));
            if (sizeClass() == WidgetSizeClass::Compact) {
                lv_obj_set_style_text_color(status_lbl,
                    (isOn || spec.role_off == HaColorRole::Alert) ? lv_color_hex(accent) : UiTheme::c().muted, 0);
            } else {
                lv_obj_set_style_bg_color(status_pill, HaTheme::iconDiscBg(accent, cardActive), 0);
                lv_obj_set_style_text_color(status_lbl,
                    (isOn || spec.role_off == HaColorRole::Alert) ? lv_color_hex(accent) : UiTheme::c().text, 0);
            }
        }
    }
}

void HABinarySensorWidget::onClick() {
    runTapAction();
}
