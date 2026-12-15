#include "HATimerWidget.h"
#include "HaTheme.h"
#include "MdiMapper.h"
#include "HaWebsocketLogic.h"
#include "I18n.h"
#include "UIHelper.h"
#include "UiSound.h"
#include "UiTheme.h"
#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>

namespace {

// Howard Hinnant: Tage seit 1970-01-01 im Zivilkalender (keine Abhaengigkeit von timegm).
int64_t daysFromCivil(int64_t y, unsigned m, unsigned d) {
    y -= (m <= 2) ? 1 : 0;
    const int64_t era = (y >= 0 ? y : y - 399) / 400;
    const unsigned yoe = static_cast<unsigned>(y - era * 400);
    const unsigned doy = (153u * (m + (m > 2 ? -3u : 9u)) + 2u) / 5u + d - 1u;
    const unsigned doe = yoe * 365u + yoe / 4u - yoe / 100u + doy;
    return era * 146097 + static_cast<int64_t>(doe) - 719468;
}

bool parseTwoDigits(const char* p, int& out) {
    if (!p || !isdigit((unsigned char)p[0]) || !isdigit((unsigned char)p[1])) return false;
    out = (p[0] - '0') * 10 + (p[1] - '0');
    return true;
}

bool parseFourDigits(const char* p, int& out) {
    int hi = 0, lo = 0;
    if (!parseTwoDigits(p, hi) || !parseTwoDigits(p + 2, lo)) return false;
    out = hi * 100 + lo;
    return true;
}

// Parst ISO-8601 ("YYYY-MM-DDTHH:MM:SS[.fff][Z|±HH:MM]") als UTC-Epoch.
bool parseIso8601Utc(const String& s, int64_t& outEpoch) {
    if (s.length() < 19) return false;
    const char* p = s.c_str();
    if ((p[4] != '-') || (p[7] != '-') || (p[10] != 'T' && p[10] != 't' && p[10] != ' ') ||
        (p[13] != ':') || (p[16] != ':')) {
        return false;
    }

    int year = 0, mon = 0, day = 0, hh = 0, mm = 0, ss = 0;
    if (!parseFourDigits(p, year) ||
        !parseTwoDigits(p + 5, mon) ||
        !parseTwoDigits(p + 8, day) ||
        !parseTwoDigits(p + 11, hh) ||
        !parseTwoDigits(p + 14, mm) ||
        !parseTwoDigits(p + 17, ss)) {
        return false;
    }
    if (mon < 1 || mon > 12 || day < 1 || day > 31 || hh > 23 || mm > 59 || ss > 60) {
        return false;
    }

    const char* tail = p + 19;
    if (*tail == '.' || *tail == ',') {
        tail++;
        while (isdigit((unsigned char)*tail)) tail++;
    }

    int64_t tzOffsetSec = 0;
    if (*tail == '+' || *tail == '-') {
        const int sign = (*tail == '-') ? -1 : 1;
        tail++;
        int tzH = 0, tzM = 0;
        if (parseTwoDigits(tail, tzH)) {
            tail += 2;
            if (*tail == ':') tail++;
            parseTwoDigits(tail, tzM);
            tzOffsetSec = static_cast<int64_t>(sign) * (tzH * 3600 + tzM * 60);
        }
    }

    const int64_t days = daysFromCivil(year, static_cast<unsigned>(mon), static_cast<unsigned>(day));
    const int64_t civil = days * 86400 + static_cast<int64_t>(hh) * 3600 +
                          static_cast<int64_t>(mm) * 60 + static_cast<int64_t>(ss);
    outEpoch = civil - tzOffsetSec;
    return true;
}

// Parst "H:MM:SS", "HH:MM:SS", "MM:SS", "N day(s), H:MM:SS" oder reine Sekunden.
uint32_t parseDurationSeconds(const String& raw) {
    String s = raw;
    s.trim();
    if (s.length() == 0 || s == "None" || s == "null" || s == "unknown" || s == "unavailable") {
        return 0;
    }

    uint32_t days = 0;
    const int dayIdx = s.indexOf("day");
    if (dayIdx > 0) {
        days = (uint32_t)strtoul(s.c_str(), nullptr, 10);
        const int comma = s.indexOf(',', dayIdx);
        s = (comma >= 0) ? s.substring(comma + 1) : String("");
        s.trim();
    }

    const int c1 = s.indexOf(':');
    if (c1 < 0) {
        return days * 86400u + (uint32_t)strtoul(s.c_str(), nullptr, 10);
    }
    const int c2 = s.indexOf(':', c1 + 1);
    if (c2 < 0) {
        const uint32_t m = (uint32_t)strtoul(s.substring(0, c1).c_str(), nullptr, 10);
        const uint32_t sec = (uint32_t)strtoul(s.substring(c1 + 1).c_str(), nullptr, 10);
        return days * 86400u + m * 60u + sec;
    }
    const uint32_t h = (uint32_t)strtoul(s.substring(0, c1).c_str(), nullptr, 10);
    const uint32_t m = (uint32_t)strtoul(s.substring(c1 + 1, c2).c_str(), nullptr, 10);
    const uint32_t sec = (uint32_t)strtoul(s.substring(c2 + 1).c_str(), nullptr, 10);
    return days * 86400u + h * 3600u + m * 60u + sec;
}

void formatHms(uint32_t totalSec, char* buf, size_t len) {
    const uint32_t h = totalSec / 3600u;
    const uint32_t m = (totalSec % 3600u) / 60u;
    const uint32_t s = totalSec % 60u;
    snprintf(buf, len, "%02lu:%02lu:%02lu",
             (unsigned long)h, (unsigned long)m, (unsigned long)s);
}

lv_obj_t* makeTimerBtn(lv_obj_t* parent, const char* text, uint32_t accent, bool filled,
                       lv_event_cb_t cb, void* userData) {
    lv_obj_t* btn = lv_btn_create(parent);
    UIHelper::stylePillButton(btn, accent, filled);
    lv_obj_t* lbl = lv_label_create(btn);
    lv_label_set_text(lbl, text);
    lv_obj_set_style_text_font(lbl, &lv_font_montserrat_14, 0);
    if (!filled) lv_obj_set_style_text_color(lbl, lv_color_hex(accent), 0);
    lv_obj_center(lbl);
    UiSound_AttachClick(btn);
    lv_obj_add_event_cb(btn, cb, LV_EVENT_CLICKED, userData);
    return btn;
}

} // namespace

HATimerWidget::HATimerWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                             int x, int y, int w, int h,
                             const char* name, const char* mdi_icon,
                             const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {

    time_label = lv_label_create(container);
    lv_obj_set_style_text_font(time_label, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(time_label, UiTheme::c().text, 0);
    lv_label_set_text(time_label, "00:00:00");

    bar = lv_bar_create(container);
    lv_bar_set_range(bar, 0, 1000);
    lv_bar_set_value(bar, 0, LV_ANIM_OFF);
    lv_obj_set_style_bg_color(bar, HaTheme::track(), LV_PART_MAIN);
    lv_obj_set_style_bg_color(bar, lv_color_hex(HaTheme::roleColor(HaColorRole::Action)), LV_PART_INDICATOR);
    lv_obj_set_style_radius(bar, LV_RADIUS_CIRCLE, LV_PART_MAIN);
    lv_obj_set_style_radius(bar, LV_RADIUS_CIRCLE, LV_PART_INDICATOR);
    lv_obj_clear_flag(bar, LV_OBJ_FLAG_CLICKABLE);

    btn_start = makeTimerBtn(container, LV_SYMBOL_PLAY, HaTheme::roleColor(HaColorRole::Ok),
                             true, btn_event_cb, this);
    btn_pause = makeTimerBtn(container, tr(StrId::HaTimerPause), HaTheme::roleColor(HaColorRole::Heat),
                             false, btn_event_cb, this);
    btn_cancel = makeTimerBtn(container, tr(StrId::HaTimerCancel), HaTheme::roleColor(HaColorRole::Alert),
                              false, btn_event_cb, this);

    lv_obj_add_event_cb(container, long_press_cb, LV_EVENT_LONG_PRESSED, this);

    relayout();
    updateState("unknown");
}

void HATimerWidget::relayout() {
    const WidgetSizeClass sc = sizeClass();
    const int w = getW();

    if (sc == WidgetSizeClass::Compact) {
        if (icon_disc) {
            lv_obj_set_size(icon_disc, 46, 46);
            lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 6, 6);
        }
        if (icon_label) lv_obj_set_style_text_font(icon_label, &lela_icons, 0);
        if (name_label) {
            lv_obj_set_width(name_label, max(40, w - 62));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_set_style_text_font(name_label, &lv_font_montserrat_14, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 56, 8);
        }
        if (sub_label) {
            lv_obj_set_width(sub_label, max(40, w - 62));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_set_style_text_font(sub_label, &lv_font_montserrat_12, 0);
            lv_obj_align(sub_label, LV_ALIGN_TOP_LEFT, 56, 28);
        }
        if (time_label) {
            lv_obj_set_style_text_font(time_label, &lv_font_montserrat_24, 0);
            lv_obj_align(time_label, LV_ALIGN_CENTER, 0, 14);
        }
        if (bar) {
            lv_obj_set_size(bar, max(60, w - 20), 6);
            lv_obj_align(bar, LV_ALIGN_BOTTOM_MID, 0, -8);
        }
        if (btn_start)  lv_obj_add_flag(btn_start, LV_OBJ_FLAG_HIDDEN);
        if (btn_pause)  lv_obj_add_flag(btn_pause, LV_OBJ_FLAG_HIDDEN);
        if (btn_cancel) lv_obj_add_flag(btn_cancel, LV_OBJ_FLAG_HIDDEN);
        return;
    }

    if (icon_disc) {
        lv_obj_set_size(icon_disc, 44, 44);
        lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 12, 10);
    }
    if (icon_label) lv_obj_set_style_text_font(icon_label, &lela_icons, 0);

    const int btnW = max(72, (w - 40) / 3);
    if (sc == WidgetSizeClass::Wide) {
        if (name_label) {
            lv_obj_set_width(name_label, max(80, w - 190));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_set_style_text_font(name_label, &lv_font_montserrat_16, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 64, 10);
        }
        if (sub_label) {
            lv_obj_set_width(sub_label, max(80, w - 190));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_set_style_text_font(sub_label, &lv_font_montserrat_12, 0);
            lv_obj_align(sub_label, LV_ALIGN_TOP_LEFT, 64, 30);
        }
        if (time_label) {
            lv_obj_set_style_text_font(time_label, &lv_font_montserrat_24, 0);
            lv_obj_align(time_label, LV_ALIGN_TOP_RIGHT, -12, 12);
        }
        if (bar) {
            lv_obj_set_size(bar, max(80, w - 24), 5);
            lv_obj_align(bar, LV_ALIGN_BOTTOM_MID, 0, -46);
        }
        if (btn_start && btn_pause && btn_cancel) {
            lv_obj_clear_flag(btn_start, LV_OBJ_FLAG_HIDDEN);
            lv_obj_clear_flag(btn_pause, LV_OBJ_FLAG_HIDDEN);
            lv_obj_clear_flag(btn_cancel, LV_OBJ_FLAG_HIDDEN);
            lv_obj_set_size(btn_start, btnW, 34);
            lv_obj_set_size(btn_pause, btnW, 34);
            lv_obj_set_size(btn_cancel, btnW, 34);
            lv_obj_align(btn_start,  LV_ALIGN_BOTTOM_LEFT, 12, -6);
            lv_obj_align(btn_pause,  LV_ALIGN_BOTTOM_MID,   0, -6);
            lv_obj_align(btn_cancel, LV_ALIGN_BOTTOM_RIGHT, -12, -6);
        }
    } else {
        // Large
        if (name_label) {
            lv_obj_set_width(name_label, max(80, w - 76));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_set_style_text_font(name_label, &lv_font_montserrat_16, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 66, 12);
        }
        if (sub_label) {
            lv_obj_set_width(sub_label, max(80, w - 76));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_set_style_text_font(sub_label, &lv_font_montserrat_14, 0);
            lv_obj_align(sub_label, LV_ALIGN_TOP_LEFT, 66, 34);
        }
        if (time_label) {
            lv_obj_set_style_text_font(time_label, &lv_font_montserrat_36, 0);
            lv_obj_align(time_label, LV_ALIGN_CENTER, 0, -4);
        }
        if (bar) {
            lv_obj_set_size(bar, max(100, w - 32), 8);
            lv_obj_align(bar, LV_ALIGN_CENTER, 0, 32);
        }
        if (btn_start && btn_pause && btn_cancel) {
            lv_obj_clear_flag(btn_start, LV_OBJ_FLAG_HIDDEN);
            lv_obj_clear_flag(btn_pause, LV_OBJ_FLAG_HIDDEN);
            lv_obj_clear_flag(btn_cancel, LV_OBJ_FLAG_HIDDEN);
            lv_obj_set_size(btn_start, btnW, 44);
            lv_obj_set_size(btn_pause, btnW, 44);
            lv_obj_set_size(btn_cancel, btnW, 44);
            lv_obj_align(btn_start,  LV_ALIGN_BOTTOM_LEFT, 12, -12);
            lv_obj_align(btn_pause,  LV_ALIGN_BOTTOM_MID,   0, -12);
            lv_obj_align(btn_cancel, LV_ALIGN_BOTTOM_RIGHT, -12, -12);
        }
    }
}

void HATimerWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
}

void HATimerWidget::setAlignments(int i_align, int t_align, int s_align,
                                  int i_margin, int t_margin, int s_margin) {
    HAWidget::setAlignments(i_align, t_align, s_align, i_margin, t_margin, s_margin);
    relayout();
}

uint32_t HATimerWidget::computeRemainingSec() const {
    if (current_state == "active") {
        const time_t now = time(nullptr);
        if (m_finishesEpoch > 0 && now >= 1700000000) {
            const int64_t diff = m_finishesEpoch - static_cast<int64_t>(now);
            return (diff > 0) ? static_cast<uint32_t>(diff) : 0u;
        }
        // Fallback vor NTP-Sync: ab letztem Update herunterzaehlen
        const uint32_t elapsedSec = (millis() - m_anchorMs) / 1000u;
        return (m_remainingSec > elapsedSec) ? (m_remainingSec - elapsedSec) : 0u;
    }
    if (current_state == "paused") {
        return m_remainingSec;
    }
    return m_durationSec;
}

void HATimerWidget::renderCountdown(uint32_t remSec) {
    if (isStateUnavailable(current_state)) {
        if (time_label) lv_label_set_text(time_label, "--:--:--");
        if (bar) lv_bar_set_value(bar, 0, LV_ANIM_OFF);
        return;
    }

    char buf[24];
    formatHms(remSec, buf, sizeof(buf));
    if (time_label) {
        if (current_state == "active" && remSec == 0) {
            lv_label_set_text(time_label, tr(StrId::HaTimerDone));
        } else {
            lv_label_set_text(time_label, buf);
        }
    }

    if (bar) {
        int32_t barVal = 0;
        if ((current_state == "active" || current_state == "paused") && m_durationSec > 0) {
            uint64_t scaled = (static_cast<uint64_t>(remSec) * 1000ULL) / m_durationSec;
            if (scaled > 1000ULL) scaled = 1000ULL;
            barVal = static_cast<int32_t>(scaled);
        }
        lv_bar_set_value(bar, barVal, LV_ANIM_OFF);
    }
}

void HATimerWidget::updateState(String state) {
    HAWidget::updateState(state);

    const bool unavail = isStateUnavailable(state);
    m_durationSec = parseDurationSeconds(HaWebsocketLogic_GetAttrString(entity_id, "duration"));
    m_remainingSec = parseDurationSeconds(HaWebsocketLogic_GetAttrString(entity_id, "remaining"));
    m_anchorMs = millis();

    m_finishesEpoch = 0;
    const String finishesIso = HaWebsocketLogic_GetAttrString(entity_id, "finishes_at");
    if (finishesIso.length() > 0) {
        parseIso8601Utc(finishesIso, m_finishesEpoch);
    }

    bool active = false;
    uint32_t accent = roleColorOffOr(HaColorRole::Neutral);
    String statusText;

    if (unavail) {
        statusText = "--";
    } else if (state == "active") {
        active = true;
        accent = roleColorOnOr(HaColorRole::Ok);
        statusText = "";
    } else if (state == "paused") {
        active = true;
        accent = roleColorOnOr(HaColorRole::Heat);
        statusText = tr(StrId::HaTimerPaused);
    } else {
        active = false;
        accent = roleColorOffOr(HaColorRole::Action);
        char durBuf[24];
        formatHms(m_durationSec, durBuf, sizeof(durBuf));
        statusText = String(tr(StrId::HaTimerIdle)) + " · " + durBuf;
    }

    applyCardStyle(active, accent, unavail);
    if (bar) lv_obj_set_style_bg_color(bar, lv_color_hex(accent), LV_PART_INDICATOR);
    setSubText(statusText, unavail ? 0xFFFFFFFFu : accent);
    relayout();

    const uint32_t rem = computeRemainingSec();
    m_lastDrawnSec = rem;
    renderCountdown(rem);
}

void HATimerWidget::tick() {
    if (current_state != "active") return;
    const uint32_t nowMs = millis();
    if (nowMs - m_lastTickMs < 250u) return;
    m_lastTickMs = nowMs;

    const uint32_t rem = computeRemainingSec();
    if (rem != m_lastDrawnSec) {
        m_lastDrawnSec = rem;
        renderCountdown(rem);
    }
}

void HATimerWidget::onClick() {
    if (HAWidget::editModeActive) return;
    if (sizeClass() == WidgetSizeClass::Compact) {
        const char* svc = (current_state == "active") ? "pause" : "start";
        HaWebsocketLogic_CallService("timer", svc, entity_id);
    }
}

void HATimerWidget::btn_event_cb(lv_event_t* e) {
    if (HAWidget::editModeActive) return;
    HATimerWidget* w = static_cast<HATimerWidget*>(lv_event_get_user_data(e));
    lv_obj_t* target = lv_event_get_target(e);
    if (!w) return;

    if (target == w->btn_start) {
        HaWebsocketLogic_CallService("timer", "start", w->entity_id);
    } else if (target == w->btn_pause) {
        HaWebsocketLogic_CallService("timer", "pause", w->entity_id);
    } else if (target == w->btn_cancel) {
        HaWebsocketLogic_CallService("timer", "cancel", w->entity_id);
    }
}

void HATimerWidget::long_press_cb(lv_event_t* e) {
    if (HAWidget::editModeActive) return;
    HATimerWidget* w = static_cast<HATimerWidget*>(lv_event_get_user_data(e));
    if (!w || w->sizeClass() != WidgetSizeClass::Compact) return;
    if (w->current_state == "active" || w->current_state == "paused") {
        HaWebsocketLogic_CallService("timer", "cancel", w->entity_id);
    }
}
