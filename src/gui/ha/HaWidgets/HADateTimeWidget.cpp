#include "HADateTimeWidget.h"
#include "HaDialogDateTime.h"
#include "HaTheme.h"
#include "HaWebsocketLogic.h"
#include "UiTheme.h"
#include <ctype.h>
#include <stdio.h>
#include <time.h>

namespace {

int64_t daysFromCivil(int64_t y, unsigned m, unsigned d) {
    y -= (m <= 2) ? 1 : 0;
    const int64_t era = (y >= 0 ? y : y - 399) / 400;
    const unsigned yoe = static_cast<unsigned>(y - era * 400);
    const unsigned doy = (153u * (m + (m > 2 ? -3u : 9u)) + 2u) / 5u + d - 1u;
    const unsigned doe = yoe * 365u + yoe / 4u - yoe / 100u + doy;
    return era * 146097 + static_cast<int64_t>(doe) - 719468;
}

bool parseTwo(const char* p, int& out) {
    if (!p || !isdigit((unsigned char)p[0]) || !isdigit((unsigned char)p[1])) return false;
    out = (p[0] - '0') * 10 + (p[1] - '0');
    return true;
}

bool parseFour(const char* p, int& out) {
    int hi = 0, lo = 0;
    if (!parseTwo(p, hi) || !parseTwo(p + 2, lo)) return false;
    out = hi * 100 + lo;
    return true;
}

String formatDisplayValue(const String& entityId, const String& state, bool compact) {
    if (state.length() == 0 || state == "unavailable" || state == "unknown") {
        return "--";
    }

    bool hasDate = false, hasTime = false;
    if (entityId.startsWith("date."))          { hasDate = true; }
    else if (entityId.startsWith("time."))     { hasTime = true; }
    else if (entityId.startsWith("datetime.")) { hasDate = true; hasTime = true; }
    else {
        hasDate = HaWebsocketLogic_GetAttrBool(entityId, "has_date", state.indexOf('-') >= 0);
        hasTime = HaWebsocketLogic_GetAttrBool(entityId, "has_time", state.indexOf(':') >= 0);
    }

    int year = 0, month = 0, day = 0, hour = 0, minute = 0, second = 0;
    bool gotDate = false, gotTime = false;
    const char* p = state.c_str();

    if (state.length() >= 19 && p[4] == '-' && p[7] == '-' && (p[10] == 'T' || p[10] == ' ')) {
        if (parseFour(p, year) && parseTwo(p + 5, month) && parseTwo(p + 8, day) &&
            parseTwo(p + 11, hour) && parseTwo(p + 14, minute) && parseTwo(p + 17, second)) {
            const char* tail = p + 19;
            if (*tail == '.' || *tail == ',') {
                tail++;
                while (isdigit((unsigned char)*tail)) tail++;
            }
            if (entityId.startsWith("datetime.") && (*tail == 'Z' || *tail == 'z' || *tail == '+' || *tail == '-')) {
                int64_t tzOfs = 0;
                if (*tail == '+' || *tail == '-') {
                    const int sign = (*tail == '-') ? -1 : 1;
                    tail++;
                    int tzH = 0, tzM = 0;
                    if (parseTwo(tail, tzH)) {
                        tail += 2;
                        if (*tail == ':') tail++;
                        parseTwo(tail, tzM);
                        tzOfs = static_cast<int64_t>(sign) * (tzH * 3600 + tzM * 60);
                    }
                }
                const int64_t ep = daysFromCivil(year, (unsigned)month, (unsigned)day) * 86400 +
                                   hour * 3600 + minute * 60 + second - tzOfs;
                time_t t = (time_t)ep;
                struct tm ltm {};
                localtime_r(&t, &ltm);
                year = ltm.tm_year + 1900;
                month = ltm.tm_mon + 1;
                day = ltm.tm_mday;
                hour = ltm.tm_hour;
                minute = ltm.tm_min;
            }
            gotDate = hasDate;
            gotTime = hasTime;
        }
    } else if (hasDate && !hasTime && state.length() >= 10 && p[4] == '-' && p[7] == '-') {
        if (parseFour(p, year) && parseTwo(p + 5, month) && parseTwo(p + 8, day)) {
            gotDate = true;
        }
    } else if (!hasDate && hasTime && state.length() >= 5 && p[2] == ':') {
        if (parseTwo(p, hour) && parseTwo(p + 3, minute)) {
            gotTime = true;
        }
    }

    if (!gotDate && !gotTime && entityId.startsWith("input_datetime.")) {
        if (hasDate) {
            year  = HaWebsocketLogic_GetAttrInt(entityId, "year", 0);
            month = HaWebsocketLogic_GetAttrInt(entityId, "month", 0);
            day   = HaWebsocketLogic_GetAttrInt(entityId, "day", 0);
            gotDate = (year > 0 && month > 0 && day > 0);
        }
        if (hasTime) {
            hour   = HaWebsocketLogic_GetAttrInt(entityId, "hour", -1);
            minute = HaWebsocketLogic_GetAttrInt(entityId, "minute", -1);
            gotTime = (hour >= 0 && minute >= 0);
        }
    }

    char buf[32];
    if (gotDate && gotTime) {
        snprintf(buf, sizeof(buf), compact ? "%02d.%02d.%04d\n%02d:%02d" : "%02d.%02d.%04d  %02d:%02d",
                 day, month, year, hour, minute);
        return String(buf);
    }
    if (gotDate) {
        snprintf(buf, sizeof(buf), "%02d.%02d.%04d", day, month, year);
        return String(buf);
    }
    if (gotTime) {
        snprintf(buf, sizeof(buf), "%02d:%02d", hour, minute);
        return String(buf);
    }
    return state;
}

} // namespace

HADateTimeWidget::HADateTimeWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                                   int x, int y, int w, int h,
                                   const char* name, const char* mdi_icon,
                                   const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {

    val_label = lv_label_create(container);
    lv_label_set_long_mode(val_label, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_align(val_label, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_color(val_label, UiTheme::c().text, 0);
    lv_label_set_text(val_label, "--");

    relayout();
    updateState("unknown");
}

void HADateTimeWidget::relayout() {
    if (!val_label) return;
    const WidgetSizeClass sc = sizeClass();
    const int w = getW();

    if (sc == WidgetSizeClass::Compact) {
        if (icon_disc) {
            lv_obj_set_size(icon_disc, 44, 44);
            lv_obj_align(icon_disc, LV_ALIGN_TOP_MID, 0, 6);
        }
        lv_obj_set_width(val_label, max(60, w - 16));
        lv_obj_set_style_text_font(val_label, &lv_font_montserrat_14, 0);
        lv_obj_align(val_label, LV_ALIGN_CENTER, 0, 12);
    } else if (sc == WidgetSizeClass::Wide) {
        if (icon_disc) {
            lv_obj_set_size(icon_disc, 46, 46);
            lv_obj_align(icon_disc, LV_ALIGN_LEFT_MID, 14, 0);
        }
        if (name_label) {
            lv_obj_set_width(name_label, max(80, w - 84));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 70, 14);
        }
        lv_obj_set_width(val_label, max(80, w - 84));
        lv_obj_set_style_text_align(val_label, LV_TEXT_ALIGN_LEFT, 0);
        lv_obj_set_style_text_font(val_label, &lv_font_montserrat_20, 0);
        lv_obj_align(val_label, LV_ALIGN_BOTTOM_LEFT, 70, -18);
    } else {
        if (icon_disc) {
            lv_obj_set_size(icon_disc, 50, 50);
            lv_obj_align(icon_disc, LV_ALIGN_TOP_MID, 0, 14);
        }
        lv_obj_set_width(val_label, max(80, w - 24));
        lv_obj_set_style_text_align(val_label, LV_TEXT_ALIGN_CENTER, 0);
        lv_obj_set_style_text_font(val_label, &lv_font_montserrat_24, 0);
        lv_obj_align(val_label, LV_ALIGN_CENTER, 0, 14);
    }
}

void HADateTimeWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
    if (val_label) {
        const String txt = formatDisplayValue(entity_id, current_state, sizeClass() == WidgetSizeClass::Compact);
        lv_label_set_text(val_label, txt.c_str());
    }
}

void HADateTimeWidget::setAlignments(int i_align, int t_align, int s_align,
                                     int i_margin, int t_margin, int s_margin) {
    HAWidget::setAlignments(i_align, t_align, s_align, i_margin, t_margin, s_margin);
    relayout();
}

void HADateTimeWidget::updateState(String state) {
    HAWidget::updateState(state);

    const bool unavail = isStateUnavailable(state);
    const uint32_t accent = roleColorOnOr(HaColorRole::Action);
    applyCardStyle(false, accent, unavail);

    if (val_label) {
        const String txt = formatDisplayValue(entity_id, state, sizeClass() == WidgetSizeClass::Compact);
        lv_label_set_text(val_label, txt.c_str());
        lv_obj_set_style_text_color(val_label, unavail ? UiTheme::c().muted : UiTheme::c().text, 0);
    }
}

void HADateTimeWidget::onClick() {
    if (HAWidget::editModeActive) return;
    HaDialogDateTime::show(this);
}
