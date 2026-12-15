#include "HaDialogCalendar.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "UiSound.h"
#include "UIHelper.h"
#include "ViewHomeAssistant.h"
#include "I18n.h"
#include <time.h>

lv_obj_t* HaDialogCalendar::overlay = nullptr;
lv_obj_t* HaDialogCalendar::panel   = nullptr;

bool HaDialogCalendar::isActive() {
    return overlay != nullptr;
}

void HaDialogCalendar::clearPointers() {
    overlay = nullptr;
    panel   = nullptr;
}

void HaDialogCalendar::overlay_delete_cb(lv_event_t* e) {
    if (overlay == lv_event_get_target(e)) {
        clearPointers();
    }
}

void HaDialogCalendar::hide() {
    if (overlay) {
        lv_obj_t* o = overlay;
        clearPointers();
        lv_obj_del_async(o);
    }
}

void HaDialogCalendar::close_event_cb(lv_event_t* e) {
    UiSound_Click();
    hide();
}

void HaDialogCalendar::show(HAWidget* w) {
    if (!w || overlay != nullptr) return;
    if (!ViewHomeAssistant::screen) return;

    UiSound_Click();

    overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 190, &overlay, true, true);
    lv_obj_add_event_cb(overlay, overlay_delete_cb, LV_EVENT_DELETE, nullptr);

    panel = lv_obj_create(overlay);
    lv_obj_set_size(panel, 880, 580);
    lv_obj_center(panel);
    UIHelper::themePanel(panel);
    lv_obj_set_style_pad_all(panel, 0, 0);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_GESTURE_BUBBLE | LV_OBJ_FLAG_SCROLLABLE);

    std::vector<CalendarEventItem> events;
    std::vector<CalendarSourceInfo> sources;
    if (w->getKind() == HaWidgetKind::Calendar) {
        const HACalendarWidget* cw = static_cast<const HACalendarWidget*>(w);
        events  = cw->getEvents();
        sources = cw->getCalendarSources();
    }

    char badgeBuf[16] = "";
    if (!events.empty()) {
        snprintf(badgeBuf, sizeof(badgeBuf), "%u", (unsigned)events.size());
    }
    String title = w->getName();
    if (title.length() == 0) title = "Kalender";
    UIHelper::createDialogHeader(panel, title.c_str(), badgeBuf, close_event_cb);

    int listTopY = 62;

    // Legende bei mehreren Kalendern
    if (sources.size() > 1) {
        lv_obj_t* legend = lv_obj_create(panel);
        lv_obj_set_size(legend, 844, 34);
        lv_obj_set_pos(legend, 18, listTopY);
        lv_obj_set_style_bg_opa(legend, 0, 0);
        lv_obj_set_style_border_width(legend, 0, 0);
        lv_obj_set_style_pad_all(legend, 0, 0);
        lv_obj_set_style_pad_column(legend, 16, 0);
        lv_obj_set_flex_flow(legend, LV_FLEX_FLOW_ROW);
        lv_obj_set_flex_align(legend, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
        lv_obj_clear_flag(legend, LV_OBJ_FLAG_SCROLLABLE);

        for (const auto& src : sources) {
            lv_obj_t* chip = lv_obj_create(legend);
            lv_obj_set_size(chip, LV_SIZE_CONTENT, 28);
            lv_obj_set_style_bg_color(chip, HaTheme::control(), 0);
            lv_obj_set_style_border_width(chip, 0, 0);
            lv_obj_set_style_radius(chip, LV_RADIUS_CIRCLE, 0);
            lv_obj_set_style_pad_hor(chip, 10, 0);
            lv_obj_set_style_pad_ver(chip, 4, 0);
            lv_obj_set_style_pad_column(chip, 6, 0);
            lv_obj_set_flex_flow(chip, LV_FLEX_FLOW_ROW);
            lv_obj_set_flex_align(chip, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
            lv_obj_clear_flag(chip, LV_OBJ_FLAG_SCROLLABLE);

            lv_obj_t* dot = lv_obj_create(chip);
            lv_obj_set_size(dot, 10, 10);
            lv_obj_set_style_radius(dot, LV_RADIUS_CIRCLE, 0);
            lv_obj_set_style_bg_color(dot, lv_color_hex(src.colorRgb), 0);
            lv_obj_set_style_border_width(dot, 0, 0);

            lv_obj_t* lbl = lv_label_create(chip);
            lv_obj_set_style_text_font(lbl, &lv_font_montserrat_12, 0);
            lv_obj_set_style_text_color(lbl, UiTheme::c().text, 0);
            lv_label_set_text(lbl, src.displayName.c_str());
        }
        listTopY += 42;
    }

    lv_obj_t* agenda = lv_obj_create(panel);
    lv_obj_set_size(agenda, 844, 580 - listTopY - 18);
    lv_obj_set_pos(agenda, 18, listTopY);
    lv_obj_set_style_bg_color(agenda, UiTheme::c().bg, 0);
    lv_obj_set_style_border_width(agenda, 0, 0);
    lv_obj_set_style_radius(agenda, 14, 0);
    lv_obj_set_style_pad_all(agenda, 14, 0);
    lv_obj_set_style_pad_row(agenda, 8, 0);
    lv_obj_set_flex_flow(agenda, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_scroll_dir(agenda, LV_DIR_VER);

    if (events.empty()) {
        lv_obj_t* emptyLbl = lv_label_create(agenda);
        lv_obj_set_style_text_font(emptyLbl, &lv_font_montserrat_20, 0);
        lv_obj_set_style_text_color(emptyLbl, UiTheme::c().muted, 0);
        lv_label_set_text(emptyLbl, tr(StrId::HaCalEmpty));
        return;
    }

    const time_t now = time(nullptr);
    struct tm todayTm;
    localtime_r(&now, &todayTm);
    todayTm.tm_hour = 0;
    todayTm.tm_min  = 0;
    todayTm.tm_sec  = 0;
    todayTm.tm_isdst = -1;
    const time_t todayStart = mktime(&todayTm);

    int lastDayKey = -1;
    for (const auto& ev : events) {
        const int dayKey = ev.startYear * 10000 + ev.startMonth * 100 + ev.startDay;
        if (dayKey != lastDayKey) {
            lastDayKey = dayKey;
            struct tm evTm;
            localtime_r(&ev.startTs, &evTm);
            const String hdrTxt = HACalendarWidget::formatDayHeader(
                ev.startYear, ev.startMonth, ev.startDay, evTm.tm_wday, ev.startTs, todayStart);

            lv_obj_t* dayHdr = lv_label_create(agenda);
            lv_obj_set_style_text_font(dayHdr, &lv_font_montserrat_16, 0);
            const bool isToday = (ev.startYear == todayTm.tm_year + 1900 &&
                                  ev.startMonth == todayTm.tm_mon + 1 &&
                                  ev.startDay == todayTm.tm_mday);
            lv_obj_set_style_text_color(dayHdr, isToday ? UiTheme::c().accent : UiTheme::c().muted, 0);
            lv_obj_set_style_pad_top(dayHdr, 6, 0);
            lv_label_set_text(dayHdr, hdrTxt.c_str());
        }

        lv_obj_t* card = lv_obj_create(agenda);
        lv_obj_set_width(card, LV_PCT(100));
        lv_obj_set_height(card, LV_SIZE_CONTENT);
        lv_obj_set_style_bg_color(card, HaTheme::control(), 0);
        lv_obj_set_style_border_width(card, 0, 0);
        lv_obj_set_style_radius(card, 12, 0);
        lv_obj_set_style_pad_all(card, 12, 0);
        lv_obj_set_style_pad_column(card, 12, 0);
        lv_obj_set_flex_flow(card, LV_FLEX_FLOW_ROW);
        lv_obj_set_flex_align(card, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
        lv_obj_clear_flag(card, LV_OBJ_FLAG_SCROLLABLE);

        lv_obj_t* bar = lv_obj_create(card);
        lv_obj_set_size(bar, 5, 36);
        lv_obj_set_style_radius(bar, 3, 0);
        lv_obj_set_style_bg_color(bar, lv_color_hex(ev.colorRgb), 0);
        lv_obj_set_style_border_width(bar, 0, 0);

        lv_obj_t* lTime = lv_label_create(card);
        lv_obj_set_style_text_font(lTime, &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(lTime, UiTheme::c().muted, 0);
        lv_obj_set_width(lTime, 118);
        if (ev.allDay) {
            lv_label_set_text(lTime, tr(StrId::HaCalAllDay));
        } else {
            char tBuf[24];
            if (ev.hasEndTime) {
                snprintf(tBuf, sizeof(tBuf), "%02d:%02d - %02d:%02d",
                         ev.startHour, ev.startMin, ev.endHour, ev.endMin);
            } else {
                snprintf(tBuf, sizeof(tBuf), "%02d:%02d", ev.startHour, ev.startMin);
            }
            lv_label_set_text(lTime, tBuf);
        }

        lv_obj_t* body = lv_obj_create(card);
        lv_obj_set_height(body, LV_SIZE_CONTENT);
        lv_obj_set_flex_grow(body, 1);
        lv_obj_set_style_bg_opa(body, 0, 0);
        lv_obj_set_style_border_width(body, 0, 0);
        lv_obj_set_style_pad_all(body, 0, 0);
        lv_obj_set_style_pad_row(body, 2, 0);
        lv_obj_set_flex_flow(body, LV_FLEX_FLOW_COLUMN);
        lv_obj_clear_flag(body, LV_OBJ_FLAG_SCROLLABLE);

        lv_obj_t* lSum = lv_label_create(body);
        lv_obj_set_style_text_font(lSum, &lv_font_montserrat_16, 0);
        lv_obj_set_style_text_color(lSum, UiTheme::c().text, 0);
        lv_label_set_long_mode(lSum, LV_LABEL_LONG_WRAP);
        lv_obj_set_width(lSum, LV_PCT(100));
        lv_label_set_text(lSum, ev.summary.c_str());

        if (ev.location.length() > 0) {
            lv_obj_t* lLoc = lv_label_create(body);
            lv_obj_set_style_text_font(lLoc, &lv_font_montserrat_12, 0);
            lv_obj_set_style_text_color(lLoc, lv_color_hex(ev.colorRgb), 0);
            lv_label_set_long_mode(lLoc, LV_LABEL_LONG_WRAP);
            lv_obj_set_width(lLoc, LV_PCT(100));
            lv_label_set_text(lLoc, ev.location.c_str());
        }

        if (ev.description.length() > 0) {
            lv_obj_t* lDesc = lv_label_create(body);
            lv_obj_set_style_text_font(lDesc, &lv_font_montserrat_12, 0);
            lv_obj_set_style_text_color(lDesc, UiTheme::c().muted, 0);
            lv_label_set_long_mode(lDesc, LV_LABEL_LONG_WRAP);
            lv_obj_set_width(lDesc, LV_PCT(100));
            lv_label_set_text(lDesc, ev.description.c_str());
        }
    }
}
