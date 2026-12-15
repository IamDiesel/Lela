#include "HaDialogDateTime.h"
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
#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

namespace {

lv_obj_t* s_overlay      = nullptr;
lv_obj_t* s_rollerDay    = nullptr;
lv_obj_t* s_rollerMonth  = nullptr;
lv_obj_t* s_rollerYear   = nullptr;
lv_obj_t* s_rollerHour   = nullptr;
lv_obj_t* s_rollerMinute = nullptr;

String s_entityId;
bool   s_hasDate  = false;
bool   s_hasTime  = false;
int    s_minYear  = 2020;
int    s_maxYear  = 2035;

void clearRefs() {
    s_overlay      = nullptr;
    s_rollerDay    = nullptr;
    s_rollerMonth  = nullptr;
    s_rollerYear   = nullptr;
    s_rollerHour   = nullptr;
    s_rollerMinute = nullptr;
    s_entityId     = "";
    s_hasDate      = false;
    s_hasTime      = false;
}

int daysInMonth(int year, int month) {
    static const int dm[12] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
    if (month < 1 || month > 12) return 31;
    if (month == 2) {
        const bool leap = ((year % 4 == 0) && (year % 100 != 0)) || (year % 400 == 0);
        return leap ? 29 : 28;
    }
    return dm[month - 1];
}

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

void detectCapabilities(const String& entityId, const String& state, bool& hasDate, bool& hasTime) {
    if (entityId.startsWith("date.")) {
        hasDate = true;
        hasTime = false;
    } else if (entityId.startsWith("time.")) {
        hasDate = false;
        hasTime = true;
    } else if (entityId.startsWith("datetime.")) {
        hasDate = true;
        hasTime = true;
    } else {
        hasDate = HaWebsocketLogic_GetAttrBool(entityId, "has_date", true);
        hasTime = HaWebsocketLogic_GetAttrBool(entityId, "has_time", true);
        if (!hasDate && !hasTime) {
            hasDate = state.indexOf('-') >= 0;
            hasTime = state.indexOf(':') >= 0;
            if (!hasDate && !hasTime) hasDate = true;
        }
    }
}

void loadInitialValues(const String& entityId, bool hasDate, bool hasTime,
                       int& year, int& month, int& day, int& hour, int& minute) {
    time_t now = time(nullptr);
    struct tm curTm {};
    if (now >= 100000) {
        localtime_r(&now, &curTm);
    } else {
        curTm.tm_year = 126; // 2026
        curTm.tm_mon  = 0;
        curTm.tm_mday = 1;
        curTm.tm_hour = 12;
        curTm.tm_min  = 0;
    }
    year   = curTm.tm_year + 1900;
    month  = curTm.tm_mon + 1;
    day    = curTm.tm_mday;
    hour   = curTm.tm_hour;
    minute = curTm.tm_min;

    const String state = HaWebsocketLogic_GetState(entityId);
    const char* p = state.c_str();

    bool parsed = false;
    if (state.length() >= 19 && p[4] == '-' && p[7] == '-' && (p[10] == 'T' || p[10] == ' ')) {
        int y = 0, m = 0, d = 0, hh = 0, mm = 0, ss = 0;
        if (parseFour(p, y) && parseTwo(p + 5, m) && parseTwo(p + 8, d) &&
            parseTwo(p + 11, hh) && parseTwo(p + 14, mm) && parseTwo(p + 17, ss)) {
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
                const int64_t ep = daysFromCivil(y, (unsigned)m, (unsigned)d) * 86400 +
                                   hh * 3600 + mm * 60 + ss - tzOfs;
                time_t t = (time_t)ep;
                struct tm ltm {};
                localtime_r(&t, &ltm);
                year = ltm.tm_year + 1900;
                month = ltm.tm_mon + 1;
                day = ltm.tm_mday;
                hour = ltm.tm_hour;
                minute = ltm.tm_min;
            } else {
                year = y; month = m; day = d; hour = hh; minute = mm;
            }
            parsed = true;
        }
    } else if (hasDate && !hasTime && state.length() >= 10 && p[4] == '-' && p[7] == '-') {
        int y = 0, m = 0, d = 0;
        if (parseFour(p, y) && parseTwo(p + 5, m) && parseTwo(p + 8, d)) {
            year = y; month = m; day = d;
            parsed = true;
        }
    } else if (!hasDate && hasTime && state.length() >= 5 && p[2] == ':') {
        int hh = 0, mm = 0;
        if (parseTwo(p, hh) && parseTwo(p + 3, mm)) {
            hour = hh; minute = mm;
            parsed = true;
        }
    }

    if (!parsed && entityId.startsWith("input_datetime.")) {
        const int ay = HaWebsocketLogic_GetAttrInt(entityId, "year", -1);
        const int am = HaWebsocketLogic_GetAttrInt(entityId, "month", -1);
        const int ad = HaWebsocketLogic_GetAttrInt(entityId, "day", -1);
        const int ah = HaWebsocketLogic_GetAttrInt(entityId, "hour", -1);
        const int amin = HaWebsocketLogic_GetAttrInt(entityId, "minute", -1);
        if (ay > 0) year = ay;
        if (am >= 1 && am <= 12) month = am;
        if (ad >= 1 && ad <= 31) day = ad;
        if (ah >= 0 && ah <= 23) hour = ah;
        if (amin >= 0 && amin <= 59) minute = amin;
    }

    if (month < 1) month = 1;
    if (month > 12) month = 12;
    if (day < 1) day = 1;
    if (day > 31) day = 31;
    if (hour < 0) hour = 0;
    if (hour > 23) hour = 23;
    if (minute < 0) minute = 0;
    if (minute > 59) minute = 59;
}

String buildNumOptions(int from, int to, int width) {
    String opts;
    char buf[12];
    for (int v = from; v <= to; v++) {
        if (v > from) opts += "\n";
        if (width == 4) snprintf(buf, sizeof(buf), "%04d", v);
        else            snprintf(buf, sizeof(buf), "%02d", v);
        opts += buf;
    }
    return opts;
}

lv_obj_t* createStyledRoller(lv_obj_t* parent, int w, int visibleRows,
                             const String& options, uint16_t selected, bool infinite) {
    lv_obj_t* r = lv_roller_create(parent);
    lv_roller_set_options(r, options.c_str(), infinite ? LV_ROLLER_MODE_INFINITE : LV_ROLLER_MODE_NORMAL);
    lv_roller_set_visible_row_count(r, visibleRows);
    lv_roller_set_selected(r, selected, LV_ANIM_OFF);
    lv_obj_set_width(r, w);

    const UiColors& c = UiTheme::c();
    const uint32_t accent = HaTheme::roleColor(HaColorRole::Action);

    lv_obj_set_style_bg_color(r, HaTheme::control(), LV_PART_MAIN);
    lv_obj_set_style_bg_opa(r, LV_OPA_COVER, LV_PART_MAIN);
    lv_obj_set_style_border_color(r, HaTheme::cardBorder(), LV_PART_MAIN);
    lv_obj_set_style_border_width(r, 1, LV_PART_MAIN);
    lv_obj_set_style_radius(r, 14, LV_PART_MAIN);
    lv_obj_set_style_text_color(r, c.muted, LV_PART_MAIN);
    lv_obj_set_style_text_font(r, &lv_font_montserrat_20, LV_PART_MAIN);

    lv_obj_set_style_bg_color(r, lv_color_hex(accent), LV_PART_SELECTED);
    lv_obj_set_style_bg_opa(r, LV_OPA_COVER, LV_PART_SELECTED);
    lv_obj_set_style_text_color(r, HaTheme::onColor(accent), LV_PART_SELECTED);
    lv_obj_set_style_text_font(r, &lv_font_montserrat_24, LV_PART_SELECTED);

    UiSound_AttachClick(r);
    return r;
}

void applySelection() {
    int year = 2026, month = 1, day = 1, hour = 0, minute = 0;

    if (s_hasDate && s_rollerDay && s_rollerMonth && s_rollerYear) {
        day   = (int)lv_roller_get_selected(s_rollerDay) + 1;
        month = (int)lv_roller_get_selected(s_rollerMonth) + 1;
        year  = s_minYear + (int)lv_roller_get_selected(s_rollerYear);
        const int maxD = daysInMonth(year, month);
        if (day > maxD) day = maxD;
    }
    if (s_hasTime && s_rollerHour && s_rollerMinute) {
        hour   = (int)lv_roller_get_selected(s_rollerHour);
        minute = (int)lv_roller_get_selected(s_rollerMinute);
    }

    JsonDocument doc(HaPsramAlloc());
    String domain;
    String service;
    char buf[32];

    if (s_entityId.startsWith("date.")) {
        domain = "date";
        service = "set_value";
        snprintf(buf, sizeof(buf), "%04d-%02d-%02d", year, month, day);
        doc["date"] = buf;
    } else if (s_entityId.startsWith("time.")) {
        domain = "time";
        service = "set_value";
        snprintf(buf, sizeof(buf), "%02d:%02d:00", hour, minute);
        doc["time"] = buf;
    } else if (s_entityId.startsWith("datetime.")) {
        domain = "datetime";
        service = "set_datetime";
        struct tm ltm {};
        ltm.tm_year  = year - 1900;
        ltm.tm_mon   = month - 1;
        ltm.tm_mday  = day;
        ltm.tm_hour  = hour;
        ltm.tm_min   = minute;
        ltm.tm_sec   = 0;
        ltm.tm_isdst = -1;
        time_t epoch = mktime(&ltm);
        if (epoch != (time_t)-1) {
            struct tm utcTm {};
            gmtime_r(&epoch, &utcTm);
            snprintf(buf, sizeof(buf), "%04d-%02d-%02dT%02d:%02d:00Z",
                     utcTm.tm_year + 1900, utcTm.tm_mon + 1, utcTm.tm_mday,
                     utcTm.tm_hour, utcTm.tm_min);
        } else {
            snprintf(buf, sizeof(buf), "%04d-%02d-%02dT%02d:%02d:00",
                     year, month, day, hour, minute);
        }
        doc["datetime"] = buf;
    } else {
        domain = "input_datetime";
        service = "set_datetime";
        if (s_hasDate && s_hasTime) {
            snprintf(buf, sizeof(buf), "%04d-%02d-%02d %02d:%02d:00",
                     year, month, day, hour, minute);
            doc["datetime"] = buf;
        } else if (s_hasDate) {
            snprintf(buf, sizeof(buf), "%04d-%02d-%02d", year, month, day);
            doc["date"] = buf;
        } else {
            snprintf(buf, sizeof(buf), "%02d:%02d:00", hour, minute);
            doc["time"] = buf;
        }
    }

    String payload;
    serializeJson(doc, payload);
    const String ent = s_entityId;
    HaDialogDateTime::hide();
    HaWebsocketLogic_CallServiceWithData(domain, service, ent, payload);
}

} // namespace

bool HaDialogDateTime::isActive() {
    return s_overlay != nullptr;
}

void HaDialogDateTime::hide() {
    if (s_overlay && lv_obj_is_valid(s_overlay)) {
        lv_obj_del_async(s_overlay);
    }
    clearRefs();
}

void HaDialogDateTime::show(HAWidget* w) {
    if (!w || s_overlay != nullptr || !ViewHomeAssistant::screen) return;
    playToneI2S(800, 80, true);

    s_entityId = w->getEntityId();
    const String state = HaWebsocketLogic_GetState(s_entityId);
    detectCapabilities(s_entityId, state, s_hasDate, s_hasTime);

    int year = 2026, month = 1, day = 1, hour = 0, minute = 0;
    loadInitialValues(s_entityId, s_hasDate, s_hasTime, year, month, day, hour, minute);

    s_minYear = min(2020, year - 2);
    s_maxYear = max(2035, year + 5);

    s_overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 190, &s_overlay, true, true);
    lv_obj_add_event_cb(s_overlay, [](lv_event_t* e) {
        if (s_overlay == lv_event_get_target(e)) clearRefs();
    }, LV_EVENT_DELETE, nullptr);

    const lv_coord_t panelW = (s_hasDate && s_hasTime) ? 680 : (s_hasDate ? 430 : 340);
    const lv_coord_t panelH = 360;

    lv_obj_t* panel = lv_obj_create(s_overlay);
    lv_obj_set_size(panel, panelW, panelH);
    lv_obj_center(panel);
    UIHelper::themePanel(panel);
    lv_obj_add_flag(panel, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_SCROLLABLE);

    const String title = w->getName();
    UIHelper::createDialogHeader(panel, title.c_str(), nullptr,
                                 [](lv_event_t*) { HaDialogDateTime::hide(); });

    lv_obj_t* row = lv_obj_create(panel);
    lv_obj_set_size(row, panelW - 36, 196);
    lv_obj_align(row, LV_ALIGN_TOP_MID, 0, 72);
    lv_obj_set_style_bg_opa(row, 0, 0);
    lv_obj_set_style_border_width(row, 0, 0);
    lv_obj_set_style_pad_all(row, 0, 0);
    lv_obj_set_flex_flow(row, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(row, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_column(row, 10, 0);
    lv_obj_clear_flag(row, LV_OBJ_FLAG_SCROLLABLE);

    auto addSep = [&](const char* txt) {
        lv_obj_t* sep = lv_label_create(row);
        lv_label_set_text(sep, txt);
        lv_obj_set_style_text_font(sep, &lv_font_montserrat_28, 0);
        lv_obj_set_style_text_color(sep, UiTheme::c().muted, 0);
    };

    if (s_hasDate) {
        s_rollerDay   = createStyledRoller(row, 84,  4, buildNumOptions(1, 31, 2), (uint16_t)(day - 1), true);
        addSep(".");
        s_rollerMonth = createStyledRoller(row, 84,  4, buildNumOptions(1, 12, 2), (uint16_t)(month - 1), true);
        addSep(".");
        s_rollerYear  = createStyledRoller(row, 112, 4, buildNumOptions(s_minYear, s_maxYear, 4),
                                           (uint16_t)(year - s_minYear), false);
    }

    if (s_hasDate && s_hasTime) {
        addSep("  ");
    }

    if (s_hasTime) {
        s_rollerHour   = createStyledRoller(row, 88, 4, buildNumOptions(0, 23, 2), (uint16_t)hour, true);
        addSep(":");
        s_rollerMinute = createStyledRoller(row, 88, 4, buildNumOptions(0, 59, 2), (uint16_t)minute, true);
    }

    const uint32_t okCol = HaTheme::roleColor(HaColorRole::Ok);
    lv_obj_t* btnCancel = UIHelper::createButton(panel, 140, 50, LV_ALIGN_BOTTOM_LEFT, 24, -18, 0x555555,
                                                 tr(StrId::Cancel),
                                                 [](lv_event_t*) { HaDialogDateTime::hide(); });
    UIHelper::stylePillButton(btnCancel, 0x555555, false);

    lv_obj_t* btnApply = UIHelper::createButton(panel, 160, 50, LV_ALIGN_BOTTOM_RIGHT, -24, -18, okCol,
                                                tr(StrId::Apply),
                                                [](lv_event_t*) { applySelection(); });
    UIHelper::stylePillButton(btnApply, okCol, true);
}
