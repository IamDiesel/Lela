#include "HaDialogHistoryGraph.h"
#include "HAHistoryGraphWidget.h"
#include "HAWidgetBase.h"
#include "ViewHomeAssistant.h"
#include "HaQueryService.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "UiSound.h"
#include "UIHelper.h"
#include "I18n.h"
#include <math.h>
#include <time.h>

namespace {

constexpr size_t DIALOG_MAX_SERIES = HAHistoryGraphWidget::MAX_SERIES;
constexpr size_t DIALOG_BUCKETS    = HAHistoryGraphWidget::BUCKET_COUNT;
constexpr int    X_MAJOR_TICKS     = 5;

struct StatRow {
    lv_obj_t* row = nullptr;
    lv_obj_t* dot = nullptr;
    lv_obj_t* nameLbl = nullptr;
    lv_obj_t* curLbl = nullptr;
    lv_obj_t* minLbl = nullptr;
    lv_obj_t* avgLbl = nullptr;
    lv_obj_t* maxLbl = nullptr;
};

lv_obj_t* s_overlay    = nullptr;
lv_obj_t* s_panel      = nullptr;
lv_obj_t* s_badge      = nullptr;
lv_obj_t* s_chart      = nullptr;
lv_obj_t* s_statusLbl  = nullptr;
lv_obj_t* s_btn6h      = nullptr;
lv_obj_t* s_btn24h     = nullptr;
lv_obj_t* s_btn7d      = nullptr;

lv_chart_series_t* s_lvSeries[DIALOG_MAX_SERIES] = {nullptr, nullptr, nullptr, nullptr};
StatRow            s_statRows[DIALOG_MAX_SERIES];

std::vector<String>              s_entities;
std::vector<HistorySeriesResult> s_seriesData;
int      s_hours     = 24;
time_t   s_startTs   = 0;
time_t   s_endTs     = 0;
float    s_chartScale = 10.0f;
uint32_t s_reqId     = 0;

void updateBadge() {
    if (!s_badge || !lv_obj_is_valid(s_badge)) return;
    char buf[32];
    snprintf(buf, sizeof(buf), tr(StrId::HaHistHoursFmt), s_hours);
    lv_label_set_text(s_badge, buf);
}

void updatePeriodButtons() {
    const uint32_t accent = HaTheme::roleColor(HaColorRole::Sensor);
    if (s_btn6h  && lv_obj_is_valid(s_btn6h))  UIHelper::stylePillButton(s_btn6h,  accent, s_hours == 6);
    if (s_btn24h && lv_obj_is_valid(s_btn24h)) UIHelper::stylePillButton(s_btn24h, accent, s_hours == 24);
    if (s_btn7d  && lv_obj_is_valid(s_btn7d))  UIHelper::stylePillButton(s_btn7d,  accent, s_hours == 168);
}

void updateStatsRows() {
    for (size_t i = 0; i < DIALOG_MAX_SERIES; i++) {
        StatRow& sr = s_statRows[i];
        if (!sr.row || !lv_obj_is_valid(sr.row)) continue;
        if (i >= s_entities.size()) {
            lv_obj_add_flag(sr.row, LV_OBJ_FLAG_HIDDEN);
            continue;
        }
        lv_obj_clear_flag(sr.row, LV_OBJ_FLAG_HIDDEN);

        const String& eid = s_entities[i];
        const String nm = formatEntityName(eid, HaWebsocketLogic_GetEntityName(eid));
        const String unit = HaWebsocketLogic_GetUnit(eid);
        lv_label_set_text(sr.nameLbl, nm.c_str());

        // Live current state
        String curStr = "--";
        const String st = HaWebsocketLogic_GetState(eid);
        float liveNum = NAN;
        if (HAWidget::parseNumber(st, liveNum) && isfinite(liveNum)) {
            curStr = HAHistoryGraphWidget::formatValue(liveNum, unit);
        } else if (st.length() > 0 && st != "unknown" && st != "unavailable") {
            curStr = st;
        } else if (i < s_seriesData.size() && !isnan(s_seriesData[i].last_val)) {
            curStr = HAHistoryGraphWidget::formatValue(s_seriesData[i].last_val, unit);
        }
        lv_label_set_text(sr.curLbl, curStr.c_str());

        if (i < s_seriesData.size() && s_seriesData[i].has_stats) {
            const auto& d = s_seriesData[i];
            const String sMin = String("Min: ") + HAHistoryGraphWidget::formatValue(d.min_val, unit);
            const String sAvg = String("Avg: ") + HAHistoryGraphWidget::formatValue(d.avg_val, unit);
            const String sMax = String("Max: ") + HAHistoryGraphWidget::formatValue(d.max_val, unit);
            lv_label_set_text(sr.minLbl, sMin.c_str());
            lv_label_set_text(sr.avgLbl, sAvg.c_str());
            lv_label_set_text(sr.maxLbl, sMax.c_str());
        } else {
            lv_label_set_text(sr.minLbl, "Min: --");
            lv_label_set_text(sr.avgLbl, "Avg: --");
            lv_label_set_text(sr.maxLbl, "Max: --");
        }
    }
}

void redrawChart() {
    if (!s_chart || !lv_obj_is_valid(s_chart)) return;

    float lo = INFINITY, hi = -INFINITY;
    for (size_t i = 0; i < DIALOG_MAX_SERIES; i++) {
        if (i >= s_seriesData.size()) continue;
        for (float v : s_seriesData[i].buckets) {
            if (isnan(v) || !isfinite(v)) continue;
            if (v < lo) lo = v;
            if (v > hi) hi = v;
        }
    }

    if (lo > hi) {
        for (size_t i = 0; i < DIALOG_MAX_SERIES; i++) {
            if (!s_lvSeries[i]) continue;
            lv_coord_t* ys = lv_chart_get_y_array(s_chart, s_lvSeries[i]);
            for (size_t b = 0; b < DIALOG_BUCKETS; b++) ys[b] = LV_CHART_POINT_NONE;
        }
        lv_chart_refresh(s_chart);
        return;
    }

    const float range = hi - lo;
    const float pad = (range < 0.5f) ? 0.5f : range * 0.12f;
    lo -= pad;
    hi += pad;

    const float maxAbs = fmaxf(fabsf(lo), fabsf(hi));
    s_chartScale = 10.0f;
    while (maxAbs * s_chartScale > 30000.0f && s_chartScale > 0.0001f) {
        s_chartScale /= 10.0f;
    }

    lv_chart_set_range(s_chart, LV_CHART_AXIS_PRIMARY_Y,
                       (lv_coord_t)lroundf(lo * s_chartScale),
                       (lv_coord_t)lroundf(hi * s_chartScale));

    for (size_t i = 0; i < DIALOG_MAX_SERIES; i++) {
        if (!s_lvSeries[i]) continue;
        lv_chart_set_x_start_point(s_chart, s_lvSeries[i], 0);
        lv_coord_t* ys = lv_chart_get_y_array(s_chart, s_lvSeries[i]);
        if (i < s_seriesData.size()) {
            const auto& bkts = s_seriesData[i].buckets;
            for (size_t b = 0; b < DIALOG_BUCKETS; b++) {
                const float v = (b < bkts.size()) ? bkts[b] : NAN;
                ys[b] = (isnan(v) || !isfinite(v)) ? LV_CHART_POINT_NONE : (lv_coord_t)lroundf(v * s_chartScale);
            }
        } else {
            for (size_t b = 0; b < DIALOG_BUCKETS; b++) ys[b] = LV_CHART_POINT_NONE;
        }
    }
    lv_chart_refresh(s_chart);
}

void loadHistory() {
    if (s_reqId != 0) {
        HaQueryService::Cancel(s_reqId);
        s_reqId = 0;
    }

    if (!s_overlay || !lv_obj_is_valid(s_overlay)) return;

    if (s_entities.empty()) {
        if (s_statusLbl) {
            lv_label_set_text(s_statusLbl, tr(StrId::Unavailable));
            lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
        }
        return;
    }

    if (!HaWebsocketLogic_IsConnected()) {
        if (s_statusLbl) {
            lv_label_set_text(s_statusLbl, tr(StrId::Disconnected));
            lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
        }
        return;
    }

    const time_t now = time(nullptr);
    if (now < 1700000000) {
        if (s_statusLbl) {
            lv_label_set_text(s_statusLbl, tr(StrId::Unavailable));
            lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
        }
        return;
    }

    if (s_statusLbl) {
        lv_label_set_text(s_statusLbl, tr(StrId::LoadingDots));
        lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
    }

    const time_t reqStart = now - (time_t)s_hours * 3600;
    const time_t reqEnd   = now;
    const std::vector<String> entsCopy = s_entities;

    s_reqId = HaQueryService::FetchHistory(entsCopy, s_hours, [entsCopy, reqStart, reqEnd](bool ok, const String& payload) {
        s_reqId = 0;
        if (!s_overlay || !lv_obj_is_valid(s_overlay)) return;

        if (!ok) {
            if (s_statusLbl) {
                lv_label_set_text(s_statusLbl, tr(StrId::Unavailable));
                lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
            }
            return;
        }

        std::vector<HistorySeriesResult> parsed;
        if (HAHistoryGraphWidget::parseHistoryPayload(payload, entsCopy, reqStart, reqEnd, DIALOG_BUCKETS, parsed)) {
            s_seriesData = std::move(parsed);
            s_startTs = reqStart;
            s_endTs = reqEnd;

            bool anyData = false;
            for (const auto& s : s_seriesData) {
                if (s.has_stats) { anyData = true; break; }
            }
            if (s_statusLbl) {
                if (anyData) {
                    lv_obj_add_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
                } else {
                    lv_label_set_text(s_statusLbl, tr(StrId::Unavailable));
                    lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
                }
            }
            updateStatsRows();
            redrawChart();
        } else if (s_statusLbl) {
            lv_label_set_text(s_statusLbl, tr(StrId::Unavailable));
            lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
        }
    });

    if (s_reqId == 0 && s_statusLbl) {
        lv_label_set_text(s_statusLbl, tr(StrId::Unavailable));
        lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
    }
}

void chart_draw_cb(lv_event_t* e) {
    lv_obj_draw_part_dsc_t* dsc = lv_event_get_draw_part_dsc(e);
    if (!dsc) return;

    if (dsc->part == LV_PART_TICKS && dsc->id == LV_CHART_AXIS_PRIMARY_X && dsc->text) {
        if (s_endTs > s_startTs && s_startTs > 1700000000) {
            const double frac = (double)dsc->value / (double)(X_MAJOR_TICKS - 1);
            const time_t t = s_startTs + (time_t)llround(frac * (double)(s_endTs - s_startTs));
            struct tm tmInfo;
            localtime_r(&t, &tmInfo);
            if (s_hours > 48) {
                snprintf(dsc->text, dsc->text_length, "%02d.%02d. %02d:00", tmInfo.tm_mday, tmInfo.tm_mon + 1, tmInfo.tm_hour);
            } else {
                snprintf(dsc->text, dsc->text_length, "%02d:%02d", tmInfo.tm_hour, tmInfo.tm_min);
            }
        } else {
            snprintf(dsc->text, dsc->text_length, "--:--");
        }
    } else if (dsc->part == LV_PART_TICKS && dsc->id == LV_CHART_AXIS_PRIMARY_Y && dsc->text) {
        const float v = (float)dsc->value / s_chartScale;
        if (s_chartScale >= 10.0f && fabsf(v) < 100.0f) snprintf(dsc->text, dsc->text_length, "%.1f", v);
        else                                            snprintf(dsc->text, dsc->text_length, "%.0f", v);
    }
}

void period_btn_cb(lv_event_t* e) {
    const int hrs = (int)(intptr_t)lv_event_get_user_data(e);
    if (hrs <= 0 || hrs == s_hours) return;
    s_hours = hrs;
    updatePeriodButtons();
    updateBadge();
    loadHistory();
}

void close_btn_cb(lv_event_t*) {
    if (s_overlay && lv_obj_is_valid(s_overlay)) {
        lv_obj_del_async(s_overlay);
    }
}

void overlay_deleted_cb(lv_event_t*) {
    if (s_reqId != 0) {
        HaQueryService::Cancel(s_reqId);
        s_reqId = 0;
    }
    s_overlay   = nullptr;
    s_panel     = nullptr;
    s_badge     = nullptr;
    s_chart     = nullptr;
    s_statusLbl = nullptr;
    s_btn6h     = nullptr;
    s_btn24h    = nullptr;
    s_btn7d     = nullptr;
    for (size_t i = 0; i < DIALOG_MAX_SERIES; i++) {
        s_lvSeries[i] = nullptr;
        s_statRows[i] = StatRow{};
    }
    s_entities.clear();
    s_seriesData.clear();
    s_startTs = 0;
    s_endTs = 0;
}

lv_obj_t* makePeriodBtn(lv_obj_t* parent, const char* txt, int x, int y, int hours) {
    lv_obj_t* btn = lv_btn_create(parent);
    lv_obj_set_size(btn, 86, 36);
    lv_obj_align(btn, LV_ALIGN_TOP_LEFT, x, y);
    lv_obj_add_event_cb(btn, period_btn_cb, LV_EVENT_CLICKED, (void*)(intptr_t)hours);
    UiSound_AttachClick(btn);

    lv_obj_t* lbl = lv_label_create(btn);
    lv_label_set_text(lbl, txt);
    lv_obj_set_style_text_font(lbl, &lv_font_montserrat_16, 0);
    lv_obj_center(lbl);
    return btn;
}

} // namespace

void HaDialogHistoryGraph::show(HAWidget* w) {
    if (!w || (s_overlay && lv_obj_is_valid(s_overlay))) return;

    s_entities.clear();
    auto pushUnique = [](const String& raw) {
        String id = raw;
        id.trim();
        if (id.length() == 0 || id.indexOf('.') <= 0) return;
        for (const auto& ex : s_entities) {
            if (ex == id) return;
        }
        if (s_entities.size() < DIALOG_MAX_SERIES) s_entities.push_back(id);
    };
    pushUnique(w->getEntityId());
    for (const auto& ex : w->getExtraEntities()) pushUnique(ex);

    const int wh = w->getHistoryHours();
    s_hours = (wh == 6 || wh == 24 || wh == 168) ? wh : (wh > 0 ? wh : 24);
    s_seriesData.clear();

    s_overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 190, &s_overlay, true, true);
    lv_obj_add_event_cb(s_overlay, overlay_deleted_cb, LV_EVENT_DELETE, nullptr);

    s_panel = lv_obj_create(s_overlay);
    lv_obj_set_size(s_panel, 960, 580);
    lv_obj_center(s_panel);
    lv_obj_set_style_pad_all(s_panel, 0, 0);
    lv_obj_clear_flag(s_panel, LV_OBJ_FLAG_SCROLLABLE);
    UIHelper::themePanel(s_panel);

    char badgeBuf[32];
    snprintf(badgeBuf, sizeof(badgeBuf), tr(StrId::HaHistHoursFmt), s_hours);
    String title = w->getName();
    if (title.length() == 0 && !s_entities.empty()) {
        title = formatEntityName(s_entities[0], HaWebsocketLogic_GetEntityName(s_entities[0]));
    }
    UIHelper::createDialogHeader(s_panel, title.c_str(), badgeBuf, close_btn_cb, nullptr, &s_badge);

    s_btn6h  = makePeriodBtn(s_panel, "6h",  20,  62, 6);
    s_btn24h = makePeriodBtn(s_panel, "24h", 114, 62, 24);
    s_btn7d  = makePeriodBtn(s_panel, "7d",  208, 62, 168);
    updatePeriodButtons();

    s_chart = lv_chart_create(s_panel);
    lv_obj_set_size(s_chart, 920, 330);
    lv_obj_align(s_chart, LV_ALIGN_TOP_MID, 0, 106);
    lv_chart_set_type(s_chart, LV_CHART_TYPE_LINE);
    lv_chart_set_update_mode(s_chart, LV_CHART_UPDATE_MODE_SHIFT);
    lv_chart_set_point_count(s_chart, DIALOG_BUCKETS);
    lv_chart_set_div_line_count(s_chart, 4, 5);
    lv_chart_set_axis_tick(s_chart, LV_CHART_AXIS_PRIMARY_X, 6, 2, X_MAJOR_TICKS, 1, true, 28);
    lv_chart_set_axis_tick(s_chart, LV_CHART_AXIS_PRIMARY_Y, 6, 2, 5, 1, true, 48);

    lv_obj_set_style_pad_left(s_chart, 56, 0);
    lv_obj_set_style_pad_bottom(s_chart, 28, 0);
    lv_obj_set_style_pad_right(s_chart, 16, 0);
    lv_obj_set_style_pad_top(s_chart, 10, 0);
    lv_obj_set_style_bg_color(s_chart, HaTheme::card(), LV_PART_MAIN);
    lv_obj_set_style_bg_opa(s_chart, LV_OPA_COVER, LV_PART_MAIN);
    lv_obj_set_style_border_width(s_chart, 1, LV_PART_MAIN);
    lv_obj_set_style_border_color(s_chart, HaTheme::cardBorder(), LV_PART_MAIN);
    lv_obj_set_style_radius(s_chart, 10, LV_PART_MAIN);
    lv_obj_set_style_line_color(s_chart, HaTheme::track(), LV_PART_MAIN);
    lv_obj_set_style_line_width(s_chart, 3, LV_PART_ITEMS);
    lv_obj_set_style_bg_opa(s_chart, LV_OPA_10, LV_PART_ITEMS);
    lv_obj_set_style_size(s_chart, 4, LV_PART_INDICATOR);
    lv_obj_set_style_line_width(s_chart, 1, LV_PART_TICKS);
    lv_obj_set_style_line_color(s_chart, HaTheme::track(), LV_PART_TICKS);
    lv_obj_set_style_text_color(s_chart, UiTheme::c().muted, LV_PART_TICKS);
    lv_obj_set_style_text_font(s_chart, &lv_font_montserrat_12, LV_PART_TICKS);
    lv_obj_add_event_cb(s_chart, chart_draw_cb, LV_EVENT_DRAW_PART_BEGIN, nullptr);

    for (size_t i = 0; i < DIALOG_MAX_SERIES; i++) {
        const uint32_t col = HAHistoryGraphWidget::seriesColor(i);
        s_lvSeries[i] = lv_chart_add_series(s_chart, lv_color_hex(col), LV_CHART_AXIS_PRIMARY_Y);
    }

    s_statusLbl = lv_label_create(s_panel);
    lv_obj_set_style_text_font(s_statusLbl, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_statusLbl, UiTheme::c().muted, 0);
    lv_label_set_text(s_statusLbl, tr(StrId::LoadingDots));
    lv_obj_align(s_statusLbl, LV_ALIGN_TOP_MID, 0, 255);

    const UiColors& uc = UiTheme::c();
    for (size_t i = 0; i < DIALOG_MAX_SERIES; i++) {
        StatRow& sr = s_statRows[i];
        const uint32_t col = HAHistoryGraphWidget::seriesColor(i);

        sr.row = lv_obj_create(s_panel);
        lv_obj_set_size(sr.row, 920, 28);
        lv_obj_align(sr.row, LV_ALIGN_TOP_MID, 0, 446 + (int)i * 30);
        lv_obj_set_style_bg_opa(sr.row, 0, 0);
        lv_obj_set_style_border_width(sr.row, 0, 0);
        lv_obj_set_style_pad_all(sr.row, 0, 0);
        lv_obj_clear_flag(sr.row, LV_OBJ_FLAG_SCROLLABLE);

        sr.dot = lv_obj_create(sr.row);
        lv_obj_set_size(sr.dot, 10, 10);
        lv_obj_set_style_radius(sr.dot, LV_RADIUS_CIRCLE, 0);
        lv_obj_set_style_border_width(sr.dot, 0, 0);
        lv_obj_set_style_bg_color(sr.dot, lv_color_hex(col), 0);
        lv_obj_align(sr.dot, LV_ALIGN_LEFT_MID, 0, 0);
        lv_obj_clear_flag(sr.dot, LV_OBJ_FLAG_SCROLLABLE);

        sr.nameLbl = lv_label_create(sr.row);
        lv_obj_set_width(sr.nameLbl, 270);
        lv_label_set_long_mode(sr.nameLbl, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(sr.nameLbl, &lv_font_montserrat_16, 0);
        lv_obj_set_style_text_color(sr.nameLbl, uc.text, 0);
        lv_obj_align(sr.nameLbl, LV_ALIGN_LEFT_MID, 18, 0);

        sr.curLbl = lv_label_create(sr.row);
        lv_obj_set_width(sr.curLbl, 130);
        lv_label_set_long_mode(sr.curLbl, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(sr.curLbl, &lv_font_montserrat_16, 0);
        lv_obj_set_style_text_color(sr.curLbl, lv_color_hex(col), 0);
        lv_obj_align(sr.curLbl, LV_ALIGN_LEFT_MID, 298, 0);

        sr.minLbl = lv_label_create(sr.row);
        lv_obj_set_width(sr.minLbl, 150);
        lv_label_set_long_mode(sr.minLbl, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(sr.minLbl, &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(sr.minLbl, uc.muted, 0);
        lv_obj_align(sr.minLbl, LV_ALIGN_LEFT_MID, 440, 0);

        sr.avgLbl = lv_label_create(sr.row);
        lv_obj_set_width(sr.avgLbl, 150);
        lv_label_set_long_mode(sr.avgLbl, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(sr.avgLbl, &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(sr.avgLbl, uc.muted, 0);
        lv_obj_align(sr.avgLbl, LV_ALIGN_LEFT_MID, 600, 0);

        sr.maxLbl = lv_label_create(sr.row);
        lv_obj_set_width(sr.maxLbl, 160);
        lv_label_set_long_mode(sr.maxLbl, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(sr.maxLbl, &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(sr.maxLbl, uc.muted, 0);
        lv_obj_align(sr.maxLbl, LV_ALIGN_LEFT_MID, 760, 0);
    }

    updateStatsRows();
    loadHistory();
}

bool HaDialogHistoryGraph::isOpen() {
    return s_overlay != nullptr && lv_obj_is_valid(s_overlay);
}
