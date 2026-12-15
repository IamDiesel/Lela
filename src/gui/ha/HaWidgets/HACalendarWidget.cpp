#include "HACalendarWidget.h"
#include "HaDialogCalendar.h"
#include "HaQueryService.h"
#include "HaPsramAllocator.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "I18n.h"
#include <ArduinoJson.h>
#include <algorithm>
#include <time.h>

namespace {

int64_t daysFromCivilCal(int y, int m, int d) {
    y -= (m <= 2) ? 1 : 0;
    const int era = (y >= 0 ? y : y - 399) / 400;
    const unsigned yoe = (unsigned)(y - era * 400);
    const unsigned doy = (153U * (unsigned)(m + (m > 2 ? -3 : 9)) + 2U) / 5U + (unsigned)d - 1U;
    const unsigned doe = yoe * 365U + yoe / 4U - yoe / 100U + doy;
    return (int64_t)era * 146097LL + (int64_t)doe - 719468LL;
}

void formatUtcIsoCal(time_t t, char* out, size_t len) {
    struct tm tmUtc;
    gmtime_r(&t, &tmUtc);
    snprintf(out, len, "%04d-%02d-%02dT%02d:%02d:%02dZ",
             tmUtc.tm_year + 1900, tmUtc.tm_mon + 1, tmUtc.tm_mday,
             tmUtc.tm_hour, tmUtc.tm_min, tmUtc.tm_sec);
}

String extractTimeField(JsonVariantConst v) {
    if (v.is<const char*>()) return String(v.as<const char*>());
    if (v.is<JsonObjectConst>()) {
        JsonObjectConst obj = v.as<JsonObjectConst>();
        if (obj["dateTime"].is<const char*>()) return String(obj["dateTime"].as<const char*>());
        if (obj["date"].is<const char*>())     return String(obj["date"].as<const char*>());
    }
    return "";
}

bool parseCalendarIso(const String& iso, bool& outAllDay, time_t& outTs, struct tm& outLocal) {
    outAllDay = false;
    outTs = 0;
    memset(&outLocal, 0, sizeof(outLocal));
    if (iso.length() < 10) return false;

    int y = 0, mo = 0, d = 0;
    if (sscanf(iso.c_str(), "%d-%d-%d", &y, &mo, &d) != 3) return false;
    if (y < 1970 || mo < 1 || mo > 12 || d < 1 || d > 31) return false;

    const int tPos = iso.indexOf('T');
    const int spPos = (tPos >= 0) ? tPos : iso.indexOf(' ');
    if (spPos < 0) {
        outAllDay = true;
        outLocal.tm_year = y - 1900;
        outLocal.tm_mon  = mo - 1;
        outLocal.tm_mday = d;
        outLocal.tm_hour = 0;
        outLocal.tm_min  = 0;
        outLocal.tm_sec  = 0;
        outLocal.tm_isdst = -1;
        outTs = mktime(&outLocal);
        return outTs > 0;
    }

    int hh = 0, mm = 0, ss = 0;
    if (sscanf(iso.c_str() + spPos + 1, "%d:%d:%d", &hh, &mm, &ss) < 2) {
        return false;
    }

    int tzOffsetSec = 0;
    bool hasTz = false;
    const int timeStart = spPos + 1;
    for (int i = timeStart; i < (int)iso.length(); ++i) {
        const char c = iso[i];
        if (c == 'Z' || c == 'z') {
            hasTz = true;
            tzOffsetSec = 0;
            break;
        }
        if ((c == '+' || c == '-') && i >= timeStart + 5) {
            int tzH = 0, tzM = 0;
            if (sscanf(iso.c_str() + i + 1, "%d:%d", &tzH, &tzM) >= 1) {
                hasTz = true;
                tzOffsetSec = (tzH * 3600 + tzM * 60) * ((c == '-') ? -1 : 1);
            }
            break;
        }
    }

    if (hasTz) {
        const int64_t days = daysFromCivilCal(y, mo, d);
        outTs = (time_t)(days * 86400LL + (int64_t)hh * 3600LL + (int64_t)mm * 60LL + (int64_t)ss - (int64_t)tzOffsetSec);
        localtime_r(&outTs, &outLocal);
    } else {
        outLocal.tm_year = y - 1900;
        outLocal.tm_mon  = mo - 1;
        outLocal.tm_mday = d;
        outLocal.tm_hour = hh;
        outLocal.tm_min  = mm;
        outLocal.tm_sec  = ss;
        outLocal.tm_isdst = -1;
        outTs = mktime(&outLocal);
    }
    return outTs > 0;
}

time_t localTodayMidnight(time_t now) {
    struct tm lt;
    localtime_r(&now, &lt);
    lt.tm_hour = 0;
    lt.tm_min  = 0;
    lt.tm_sec  = 0;
    lt.tm_isdst = -1;
    return mktime(&lt);
}

bool isSameDay(int y, int m, int d, const struct tm& ref) {
    return (y == ref.tm_year + 1900) && (m == ref.tm_mon + 1) && (d == ref.tm_mday);
}

} // namespace

String HACalendarWidget::formatEventWhenShort(const CalendarEventItem& ev, time_t todayStartTs) {
    struct tm todayTm, tomTm;
    localtime_r(&todayStartTs, &todayTm);
    time_t tomProbe = todayStartTs + 36 * 3600;
    struct tm tomProbeTm;
    localtime_r(&tomProbe, &tomProbeTm);
    // Sauberes "Morgen" durch Datum + 1 Tag ueber mktime
    tomTm = todayTm;
    tomTm.tm_mday += 1;
    tomTm.tm_isdst = -1;
    mktime(&tomTm);

    String dayPart;
    if (isSameDay(ev.startYear, ev.startMonth, ev.startDay, todayTm)) {
        dayPart = tr(StrId::HaCalToday);
    } else if (isSameDay(ev.startYear, ev.startMonth, ev.startDay, tomTm)) {
        dayPart = tr(StrId::HaCalTomorrow);
    } else {
        char dBuf[12];
        snprintf(dBuf, sizeof(dBuf), "%02d.%02d.", ev.startDay, ev.startMonth);
        dayPart = dBuf;
    }

    if (ev.allDay) {
        return dayPart;
    }

    char tBuf[12];
    snprintf(tBuf, sizeof(tBuf), " %02d:%02d", ev.startHour, ev.startMin);
    return dayPart + tBuf;
}

String HACalendarWidget::formatDayHeader(int year, int month, int day, int wday,
                                         time_t /*dayStartTs*/, time_t todayStartTs) {
    struct tm todayTm, tomTm;
    localtime_r(&todayStartTs, &todayTm);
    tomTm = todayTm;
    tomTm.tm_mday += 1;
    tomTm.tm_isdst = -1;
    mktime(&tomTm);

    static const char* DAYS_DE[7] = {"So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"};
    static const char* DAYS_EN[7] = {"Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"};
    const int wd = (wday >= 0 && wday < 7) ? wday : 0;
    const char* wdStr = (I18n_GetLang() == Lang::De) ? DAYS_DE[wd] : DAYS_EN[wd];

    char dateBuf[32];
    snprintf(dateBuf, sizeof(dateBuf), "%s, %02d.%02d.", wdStr, day, month);

    if (isSameDay(year, month, day, todayTm)) {
        return String(tr(StrId::HaCalToday)) + " - " + dateBuf;
    }
    if (isSameDay(year, month, day, tomTm)) {
        return String(tr(StrId::HaCalTomorrow)) + " - " + dateBuf;
    }
    return String(dateBuf);
}

HACalendarWidget::HACalendarWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                                   int x, int y, int w, int h,
                                   const char* name, const char* mdi,
                                   const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi, c_on, c_off) {

    setIconVisible(false);
    if (sub_label) lv_obj_add_flag(sub_label, LV_OBJ_FLAG_HIDDEN);

    lbl_count = lv_label_create(container);
    lv_obj_set_style_text_font(lbl_count, &lv_font_montserrat_12, 0);
    lv_obj_set_style_text_color(lbl_count, UiTheme::c().muted, 0);
    lv_label_set_text(lbl_count, "");

    rows_box = lv_obj_create(container);
    lv_obj_set_style_bg_opa(rows_box, 0, 0);
    lv_obj_set_style_border_width(rows_box, 0, 0);
    lv_obj_set_style_pad_all(rows_box, 0, 0);
    lv_obj_set_style_pad_row(rows_box, 4, 0);
    lv_obj_set_flex_flow(rows_box, LV_FLEX_FLOW_COLUMN);
    lv_obj_clear_flag(rows_box, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(rows_box, LV_OBJ_FLAG_EVENT_BUBBLE);

    lbl_empty = lv_label_create(container);
    lv_obj_set_style_text_font(lbl_empty, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(lbl_empty, UiTheme::c().muted, 0);
    lv_label_set_long_mode(lbl_empty, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_align(lbl_empty, LV_TEXT_ALIGN_CENTER, 0);
    lv_label_set_text(lbl_empty, tr(StrId::HaCalEmpty));

    relayout();
    updateState("unknown");
}

HACalendarWidget::~HACalendarWidget() {
    cancelPendingRequests();
}

void HACalendarWidget::cancelPendingRequests() {
    for (size_t i = 0; i < MAX_CALENDARS; ++i) {
        if (pending_reqs[i] != 0) {
            HaQueryService::Cancel(pending_reqs[i]);
            pending_reqs[i] = 0;
        }
    }
}

std::vector<String> HACalendarWidget::collectCalendarIds() const {
    std::vector<String> ids;
    auto pushUnique = [&](const String& raw) {
        String id = raw;
        id.trim();
        if (id.length() == 0) return;
        for (const auto& ex : ids) {
            if (ex == id) return;
        }
        if (ids.size() < MAX_CALENDARS) {
            ids.push_back(id);
        }
    };
    pushUnique(entity_id);
    for (const auto& extra : extra_entities) {
        pushUnique(extra);
    }
    return ids;
}

uint32_t HACalendarWidget::calendarColor(size_t idx) const {
    switch (idx) {
        case 0:  return hasCustomColorOn() ? roleColorOnOr(HaColorRole::Sensor)
                                           : HaTheme::roleColor(HaColorRole::Sensor);
        case 1:  return HaTheme::roleColor(HaColorRole::Ok);
        case 2:  return HaTheme::roleColor(HaColorRole::Light);
        default: return HaTheme::roleColor(HaColorRole::Action);
    }
}

std::vector<CalendarSourceInfo> HACalendarWidget::getCalendarSources() const {
    std::vector<CalendarSourceInfo> out;
    const auto ids = collectCalendarIds();
    for (size_t i = 0; i < ids.size(); ++i) {
        CalendarSourceInfo info;
        info.entityId = ids[i];
        String friendly = HaWebsocketLogic_GetEntityName(ids[i]);
        info.displayName = formatEntityName(ids[i], friendly);
        info.colorRgb = calendarColor(i);
        out.push_back(std::move(info));
    }
    return out;
}

void HACalendarWidget::setExtraEntities(const std::vector<String>& ents) {
    HAWidget::setExtraEntities(ents);
    cancelPendingRequests();
    for (size_t i = 0; i < MAX_CALENDARS; ++i) cal_buckets[i].clear();
    merged_events.clear();
    initial_fetch_done = false;
    last_fetch_ms = 0;
    updateUI();
    if (HaWebsocketLogic_IsConnected() && time(nullptr) >= 1700000000) {
        requestEvents();
    }
}

uint32_t HACalendarWidget::sourceVersion() {
    uint32_t v = 0;
    const auto ids = collectCalendarIds();
    for (size_t i = 0; i < ids.size(); ++i) {
        v ^= (HaWebsocketLogic_GetEntityVersion(ids[i]) + 1U) * (uint32_t)(i + 1U) * 2654435761U;
    }
    return v;
}

void HACalendarWidget::requestEvents() {
    if (!HaWebsocketLogic_IsConnected()) return;
    const time_t now = time(nullptr);
    if (now < 1700000000) return;

    const auto ids = collectCalendarIds();
    if (ids.empty()) return;

    cancelPendingRequests();
    fetch_generation++;
    last_fetch_ms = millis();

    const time_t todayStart = localTodayMidnight(now);
    const time_t rangeEnd   = todayStart + 14LL * 86400LL;
    char startIso[32], endIso[32];
    formatUtcIsoCal(todayStart, startIso, sizeof(startIso));
    formatUtcIsoCal(rangeEnd, endIso, sizeof(endIso));

    const uint32_t gen = fetch_generation;
    for (size_t i = 0; i < ids.size(); ++i) {
        const String calId = ids[i];
        const uint32_t col = calendarColor(i);
        pending_reqs[i] = HaQueryService::FetchCalendarEvents(
            calId, startIso, endIso,
            [this, i, calId, col, gen](bool ok, const String& payload) {
                if (i < MAX_CALENDARS) pending_reqs[i] = 0;
                if (marked_deleted || !container || !lv_obj_is_valid(container)) return;
                if (gen != fetch_generation) return;

                if (ok && payload.length() > 0) {
                    JsonDocument doc(HaPsramAlloc());
                    if (deserializeJson(doc, payload) == DeserializationError::Ok) {
                        JsonArrayConst arr = doc["result"]["response"][calId]["events"].as<JsonArrayConst>();
                        if (arr.isNull()) {
                            JsonObjectConst resp = doc["result"]["response"].as<JsonObjectConst>();
                            if (!resp.isNull()) {
                                for (JsonPairConst kv : resp) {
                                    arr = kv.value()["events"].as<JsonArrayConst>();
                                    if (!arr.isNull()) break;
                                }
                            }
                        }
                        if (arr.isNull()) arr = doc["result"][calId]["events"].as<JsonArrayConst>();
                        if (arr.isNull()) arr = doc["result"]["events"].as<JsonArrayConst>();

                        cal_buckets[i].clear();
                        const time_t nowTs = time(nullptr);
                        const time_t dayStart = localTodayMidnight(nowTs);

                        if (!arr.isNull()) {
                            for (JsonObjectConst item : arr) {
                                const String sStr = extractTimeField(item["start"]);
                                const String eStr = extractTimeField(item["end"]);
                                bool sAllDay = false, eAllDay = false;
                                time_t sTs = 0, eTs = 0;
                                struct tm sTm, eTm;
                                if (!parseCalendarIso(sStr, sAllDay, sTs, sTm)) continue;
                                const bool hasEnd = parseCalendarIso(eStr, eAllDay, eTs, eTm);

                                if (sAllDay) {
                                    if (hasEnd && eTs <= dayStart) continue;
                                    if (sTs < dayStart) {
                                        sTs = dayStart;
                                        localtime_r(&sTs, &sTm);
                                    }
                                } else {
                                    if (hasEnd && eTs <= nowTs) continue;
                                    if (!hasEnd && sTs < nowTs - 3600) continue;
                                }

                                CalendarEventItem ev;
                                ev.calIndex   = (uint8_t)i;
                                ev.colorRgb   = col;
                                ev.allDay     = sAllDay;
                                ev.startTs    = sTs;
                                ev.endTs      = eTs;
                                ev.startYear  = sTm.tm_year + 1900;
                                ev.startMonth = sTm.tm_mon + 1;
                                ev.startDay   = sTm.tm_mday;
                                ev.startHour  = sTm.tm_hour;
                                ev.startMin   = sTm.tm_min;
                                if (hasEnd && !eAllDay) {
                                    ev.hasEndTime = true;
                                    ev.endHour    = eTm.tm_hour;
                                    ev.endMin     = eTm.tm_min;
                                }
                                ev.summary = String(item["summary"] | "");
                                if (ev.summary.length() == 0) ev.summary = "...";
                                ev.location = String(item["location"] | "");
                                String desc = String(item["description"] | "");
                                desc.trim();
                                if (desc.length() > 220) {
                                    desc = desc.substring(0, 217) + "...";
                                }
                                ev.description = desc;

                                cal_buckets[i].push_back(std::move(ev));
                                if (cal_buckets[i].size() >= 60) break;
                            }
                        }
                        initial_fetch_done = true;
                    }
                }
                rebuildMergedEvents();
                updateUI();
            }
        );
    }
}

void HACalendarWidget::rebuildMergedEvents() {
    merged_events.clear();
    const auto ids = collectCalendarIds();
    for (size_t i = 0; i < ids.size() && i < MAX_CALENDARS; ++i) {
        for (const auto& ev : cal_buckets[i]) {
            merged_events.push_back(ev);
        }
    }
    std::sort(merged_events.begin(), merged_events.end(),
              [](const CalendarEventItem& a, const CalendarEventItem& b) {
                  if (a.startTs != b.startTs) return a.startTs < b.startTs;
                  if (a.allDay != b.allDay)   return a.allDay && !b.allDay;
                  if (a.calIndex != b.calIndex) return a.calIndex < b.calIndex;
                  return a.summary < b.summary;
              });
}

void HACalendarWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
    updateUI();
}

void HACalendarWidget::setAlignments(int i_align, int t_align, int s_align,
                                     int i_margin, int t_margin, int s_margin) {
    HAWidget::setAlignments(i_align, t_align, s_align, i_margin, t_margin, s_margin);
    relayout();
}

void HACalendarWidget::relayout() {
    if (!container || !lv_obj_is_valid(container)) return;
    const int w = lv_obj_get_width(container);
    const int h = lv_obj_get_height(container);
    const WidgetSizeClass sc = sizeClass();

    setIconVisible(false);
    if (sub_label) lv_obj_add_flag(sub_label, LV_OBJ_FLAG_HIDDEN);

    if (name_label) {
        lv_obj_clear_flag(name_label, LV_OBJ_FLAG_HIDDEN);
        lv_obj_set_style_text_font(name_label,
            (sc == WidgetSizeClass::Compact) ? &lv_font_montserrat_14 : &lv_font_montserrat_16, 0);
        lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
        lv_obj_set_width(name_label, w - 54);
        lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 12, 8);
    }

    if (lbl_count) {
        lv_obj_align(lbl_count, LV_ALIGN_TOP_RIGHT, -12, 10);
    }

    if (rows_box) {
        const int topY = (sc == WidgetSizeClass::Compact) ? 30 : 34;
        lv_obj_set_size(rows_box, w - 20, max(20, h - topY - 8));
        lv_obj_set_pos(rows_box, 10, topY);
    }

    if (lbl_empty) {
        lv_obj_set_width(lbl_empty, w - 24);
        lv_obj_align(lbl_empty, LV_ALIGN_CENTER, 0, 10);
    }
}

void HACalendarWidget::updateUI() {
    if (!container || !lv_obj_is_valid(container) || !rows_box) return;

    const WidgetSizeClass sc = sizeClass();
    const int w = lv_obj_get_width(container);
    const int h = lv_obj_get_height(container);

    const uint32_t primaryAccent = calendarColor(0);
    const bool hasEvents = !merged_events.empty();
    applyCardStyle(hasEvents, primaryAccent, false);

    if (lbl_count) {
        if (hasEvents) {
            lv_label_set_text_fmt(lbl_count, "%u", (unsigned)merged_events.size());
            lv_obj_set_style_text_color(lbl_count, lv_color_hex(primaryAccent), 0);
        } else {
            lv_label_set_text(lbl_count, "");
        }
    }

    lv_obj_clean(rows_box);

    if (!hasEvents) {
        if (lbl_empty) {
            lv_label_set_text(lbl_empty, initial_fetch_done ? tr(StrId::HaCalEmpty)
                                                            : (HaWebsocketLogic_IsConnected() ? tr(StrId::LoadingDots)
                                                                                            : tr(StrId::HaCalEmpty)));
            lv_obj_clear_flag(lbl_empty, LV_OBJ_FLAG_HIDDEN);
        }
        return;
    }

    if (lbl_empty) lv_obj_add_flag(lbl_empty, LV_OBJ_FLAG_HIDDEN);

    size_t maxRows = 2;
    if (sc == WidgetSizeClass::Wide)       maxRows = (h >= 125) ? 3 : 2;
    else if (sc == WidgetSizeClass::Large) maxRows = 4;
    else                                   maxRows = (h >= 100) ? 2 : 1;

    const time_t todayStart = localTodayMidnight(time(nullptr));
    const size_t showCount = (merged_events.size() < maxRows) ? merged_events.size() : maxRows;

    for (size_t i = 0; i < showCount; ++i) {
        const CalendarEventItem& ev = merged_events[i];
        const String whenTxt = formatEventWhenShort(ev, todayStart);

        lv_obj_t* row = lv_obj_create(rows_box);
        lv_obj_set_width(row, LV_PCT(100));
        lv_obj_set_style_bg_opa(row, 0, 0);
        lv_obj_set_style_border_width(row, 0, 0);
        lv_obj_set_style_pad_all(row, 0, 0);
        lv_obj_clear_flag(row, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);
        lv_obj_add_flag(row, LV_OBJ_FLAG_EVENT_BUBBLE);

        if (sc == WidgetSizeClass::Compact) {
            lv_obj_set_height(row, 30);

            lv_obj_t* dot = lv_obj_create(row);
            lv_obj_set_size(dot, 8, 8);
            lv_obj_set_style_radius(dot, LV_RADIUS_CIRCLE, 0);
            lv_obj_set_style_bg_color(dot, lv_color_hex(ev.colorRgb), 0);
            lv_obj_set_style_border_width(dot, 0, 0);
            lv_obj_clear_flag(dot, LV_OBJ_FLAG_CLICKABLE | LV_OBJ_FLAG_SCROLLABLE);
            lv_obj_align(dot, LV_ALIGN_TOP_LEFT, 0, 3);

            lv_obj_t* lWhen = lv_label_create(row);
            lv_obj_set_style_text_font(lWhen, &lv_font_montserrat_12, 0);
            lv_obj_set_style_text_color(lWhen, UiTheme::c().muted, 0);
            lv_label_set_long_mode(lWhen, LV_LABEL_LONG_DOT);
            lv_obj_set_width(lWhen, w - 34);
            lv_label_set_text(lWhen, whenTxt.c_str());
            lv_obj_align(lWhen, LV_ALIGN_TOP_LEFT, 13, 0);

            lv_obj_t* lTitle = lv_label_create(row);
            lv_obj_set_style_text_font(lTitle, &lv_font_montserrat_12, 0);
            lv_obj_set_style_text_color(lTitle, UiTheme::c().text, 0);
            lv_label_set_long_mode(lTitle, LV_LABEL_LONG_DOT);
            lv_obj_set_width(lTitle, w - 34);
            lv_label_set_text(lTitle, ev.summary.c_str());
            lv_obj_align(lTitle, LV_ALIGN_TOP_LEFT, 13, 14);
        } else {
            const int rowH = (sc == WidgetSizeClass::Large) ? 32 : 24;
            lv_obj_set_height(row, rowH);
            lv_obj_set_flex_flow(row, LV_FLEX_FLOW_ROW);
            lv_obj_set_flex_align(row, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
            lv_obj_set_style_pad_column(row, 8, 0);

            lv_obj_t* dot = lv_obj_create(row);
            lv_obj_set_size(dot, 9, 9);
            lv_obj_set_style_radius(dot, LV_RADIUS_CIRCLE, 0);
            lv_obj_set_style_bg_color(dot, lv_color_hex(ev.colorRgb), 0);
            lv_obj_set_style_border_width(dot, 0, 0);
            lv_obj_clear_flag(dot, LV_OBJ_FLAG_CLICKABLE | LV_OBJ_FLAG_SCROLLABLE);

            lv_obj_t* lWhen = lv_label_create(row);
            lv_obj_set_style_text_font(lWhen, &lv_font_montserrat_12, 0);
            lv_obj_set_style_text_color(lWhen, UiTheme::c().muted, 0);
            lv_label_set_long_mode(lWhen, LV_LABEL_LONG_CLIP);
            lv_obj_set_width(lWhen, 96);
            lv_label_set_text(lWhen, whenTxt.c_str());

            lv_obj_t* lTitle = lv_label_create(row);
            lv_obj_set_style_text_font(lTitle, &lv_font_montserrat_14, 0);
            lv_obj_set_style_text_color(lTitle, UiTheme::c().text, 0);
            lv_label_set_long_mode(lTitle, LV_LABEL_LONG_DOT);
            lv_obj_set_flex_grow(lTitle, 1);
            lv_label_set_text(lTitle, ev.summary.c_str());
        }
    }
}

void HACalendarWidget::tick() {
    const bool connected = HaWebsocketLogic_IsConnected();
    if (!connected) {
        was_connected = false;
        for (size_t i = 0; i < MAX_CALENDARS; ++i) pending_reqs[i] = 0;
        return;
    }

    if (time(nullptr) < 1700000000) return;

    if (!was_connected) {
        was_connected = true;
        requestEvents();
        return;
    }

    bool anyPending = false;
    for (size_t i = 0; i < MAX_CALENDARS; ++i) {
        if (pending_reqs[i] != 0) {
            anyPending = true;
            break;
        }
    }
    if (anyPending) return;

    const uint32_t nowMs = millis();
    if (!initial_fetch_done) {
        if (last_fetch_ms == 0 || (nowMs - last_fetch_ms) >= CALENDAR_RETRY_MS) {
            requestEvents();
        }
    } else if ((nowMs - last_fetch_ms) >= CALENDAR_REFRESH_MS) {
        requestEvents();
    }
}

void HACalendarWidget::updateState(String state) {
    HAWidget::updateState(state);
    updateUI();
    if (HaWebsocketLogic_IsConnected() && time(nullptr) >= 1700000000) {
        const uint32_t nowMs = millis();
        if (!initial_fetch_done || (nowMs - last_fetch_ms) >= 5000) {
            requestEvents();
        }
    }
}

void HACalendarWidget::onClick() {
    if (HAWidget::editModeActive) return;
    if (runTapAction()) return;
    HaDialogCalendar::show(this);
}
