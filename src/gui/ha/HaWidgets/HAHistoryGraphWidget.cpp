#include "HAHistoryGraphWidget.h"
#include "HaDialogHistoryGraph.h"
#include "HaQueryService.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "I18n.h"
#include <algorithm>
#include <math.h>
#include <time.h>

static constexpr uint32_t HIST_REFRESH_MS    = 300000UL; // 5 min
static constexpr uint32_t HIST_RETRY_MS      = 3000UL;
static constexpr uint32_t HIST_LIVE_THROTTLE = 30000UL;

static bool parseHistoryStateValue(JsonVariantConst v, float& out) {
    if (v.isNull()) return false;
    if (v.is<double>()) {
        double d = v.as<double>();
        if (!isfinite(d)) return false;
        out = (float)d;
        return true;
    }
    if (v.is<const char*>()) {
        String s = v.as<const char*>();
        s.trim();
        if (s.length() == 0 || s == "unavailable" || s == "unknown" || s == "none" || s == "None") {
            return false;
        }
        if (HAWidget::parseNumber(s, out)) return isfinite(out);
        if (s == "on" || s == "open" || s == "home" || s == "true" || s == "active") {
            out = 1.0f;
            return true;
        }
        if (s == "off" || s == "closed" || s == "not_home" || s == "false" || s == "idle") {
            out = 0.0f;
            return true;
        }
    }
    return false;
}

uint32_t HAHistoryGraphWidget::seriesColor(size_t index) {
    switch (index % 4) {
        case 0: return HaTheme::roleColor(HaColorRole::Sensor);
        case 1: return HaTheme::roleColor(HaColorRole::Heat);
        case 2: return HaTheme::roleColor(HaColorRole::Ok);
        default: return HaTheme::roleColor(HaColorRole::Action);
    }
}

String HAHistoryGraphWidget::formatValue(float val, const String& unit) {
    if (isnan(val) || !isfinite(val)) return "--";
    char buf[32];
    const float absV = fabsf(val);
    if (absV >= 100.0f || fabsf(val - roundf(val)) < 0.01f) {
        snprintf(buf, sizeof(buf), "%.0f", val);
    } else if (absV >= 10.0f) {
        snprintf(buf, sizeof(buf), "%.1f", val);
    } else {
        snprintf(buf, sizeof(buf), "%.2f", val);
    }
    if (unit.length() > 0) {
        return String(buf) + " " + unit;
    }
    return String(buf);
}

bool HAHistoryGraphWidget::parseHistoryPayload(const String& payload,
                                               const std::vector<String>& entities,
                                               time_t startTs, time_t endTs,
                                               size_t bucketCount,
                                               std::vector<HistorySeriesResult>& out) {
    out.clear();
    if (entities.empty() || bucketCount == 0 || payload.length() == 0) return false;

    JsonDocument filter(HaPsramAlloc());
    JsonObject entry = filter["result"]["*"][0].to<JsonObject>();
    entry["s"] = true;
    entry["lu"] = true;
    entry["lc"] = true;

    JsonDocument doc(HaPsramAlloc());
    const DeserializationError err = deserializeJson(doc, payload, DeserializationOption::Filter(filter));
    if (err || doc.overflowed()) {
        Serial.printf("[HA-History] JSON Fehler: %s\n", err ? err.c_str() : "overflow");
        return false;
    }

    const double span = (endTs > startTs) ? (double)(endTs - startTs) : 1.0;
    JsonObjectConst resObj = doc["result"].as<JsonObjectConst>();

    for (const String& eid : entities) {
        HistorySeriesResult sr;
        sr.entity_id = eid;
        sr.label = formatEntityName(eid, HaWebsocketLogic_GetEntityName(eid));
        sr.unit = HaWebsocketLogic_GetUnit(eid);
        sr.buckets.assign(bucketCount, NAN);

        std::vector<double, HaPsramStdAllocator<double>> sumInBucket(bucketCount, 0.0);
        std::vector<uint32_t, HaPsramStdAllocator<uint32_t>> cntInBucket(bucketCount, 0);

        float preStartVal = NAN;
        double preStartTs = -1.0;
        double sumTotal = 0.0;
        uint32_t cntTotal = 0;

        JsonArrayConst arr = resObj[eid].as<JsonArrayConst>();
        for (JsonObjectConst st : arr) {
            float val = NAN;
            if (!parseHistoryStateValue(st["s"], val)) continue;

            double tsD = 0.0;
            if (st["lu"].is<double>())      tsD = st["lu"].as<double>();
            else if (st["lc"].is<double>()) tsD = st["lc"].as<double>();
            if (tsD <= 0.0) continue;

            if (!sr.has_stats) {
                sr.min_val = val;
                sr.max_val = val;
                sr.has_stats = true;
            } else {
                if (val < sr.min_val) sr.min_val = val;
                if (val > sr.max_val) sr.max_val = val;
            }
            sumTotal += (double)val;
            cntTotal++;
            sr.last_val = val;

            if (tsD < (double)startTs) {
                if (tsD >= preStartTs) {
                    preStartTs = tsD;
                    preStartVal = val;
                }
            } else {
                double rel = (tsD - (double)startTs) / span;
                int idx = (int)(rel * (double)bucketCount);
                if (idx < 0) idx = 0;
                if (idx >= (int)bucketCount) idx = (int)bucketCount - 1;
                sumInBucket[idx] += (double)val;
                cntInBucket[idx]++;
            }
        }

        if (cntTotal > 0) {
            sr.avg_val = (float)(sumTotal / (double)cntTotal);
        }

        float carry = preStartVal;
        for (size_t b = 0; b < bucketCount; b++) {
            if (cntInBucket[b] > 0) {
                float mean = (float)(sumInBucket[b] / (double)cntInBucket[b]);
                sr.buckets[b] = mean;
                carry = mean;
            } else if (!isnan(carry)) {
                sr.buckets[b] = carry;
            }
        }

        out.push_back(std::move(sr));
    }

    return true;
}

HAHistoryGraphWidget::HAHistoryGraphWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                                           int x, int y, int w, int h,
                                           const char* name, const char* mdi_icon,
                                           const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {
    setIconVisible(false);
    buildUI();
    applyCardStyle(false, seriesColor(0), false);
    refreshFromCache();
    requestHistory();
}

HAHistoryGraphWidget::~HAHistoryGraphWidget() {
    if (pending_req_id != 0) {
        HaQueryService::Cancel(pending_req_id);
        pending_req_id = 0;
    }
}

std::vector<String> HAHistoryGraphWidget::collectEntities() const {
    std::vector<String> list;
    auto pushUnique = [&list](const String& raw) {
        String id = raw;
        id.trim();
        if (id.length() == 0 || id.indexOf('.') <= 0) return;
        for (const auto& existing : list) {
            if (existing == id) return;
        }
        if (list.size() < MAX_SERIES) list.push_back(id);
    };
    pushUnique(entity_id);
    for (const auto& extra : extra_entities) {
        pushUnique(extra);
    }
    return list;
}

int HAHistoryGraphWidget::effectiveHours() const {
    return (history_hours > 0) ? history_hours : 24;
}

uint32_t HAHistoryGraphWidget::sourceVersion() {
    uint32_t sum = 0;
    for (const auto& eid : collectEntities()) {
        sum += HaWebsocketLogic_GetEntityVersion(eid);
    }
    return sum;
}

void HAHistoryGraphWidget::destroyVisuals() {
    auto del = [](lv_obj_t*& o) {
        if (o && lv_obj_is_valid(o)) lv_obj_del_async(o);
        o = nullptr;
    };
    del(period_badge);
    del(legend_cont);
    del(chart);
    del(status_lbl);
    for (size_t i = 0; i < MAX_SERIES; i++) {
        legend_slots[i] = LegendSlot{};
        lv_series[i] = nullptr;
    }
}

void HAHistoryGraphWidget::buildUI() {
    if (!container || !lv_obj_is_valid(container)) return;

    if (name_label) {
        lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
        lv_obj_set_style_text_font(name_label, &lv_font_montserrat_14, 0);
        lv_label_set_long_mode(name_label, LV_LABEL_LONG_DOT);
    }

    period_badge = lv_label_create(container);
    lv_obj_set_style_text_font(period_badge, &lv_font_montserrat_12, 0);
    lv_obj_set_style_text_color(period_badge, UiTheme::c().muted, 0);
    lv_obj_clear_flag(period_badge, LV_OBJ_FLAG_CLICKABLE);

    legend_cont = lv_obj_create(container);
    lv_obj_set_style_bg_opa(legend_cont, 0, 0);
    lv_obj_set_style_border_width(legend_cont, 0, 0);
    lv_obj_set_style_pad_all(legend_cont, 0, 0);
    lv_obj_set_style_pad_gap(legend_cont, 6, 0);
    lv_obj_clear_flag(legend_cont, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(legend_cont, LV_OBJ_FLAG_EVENT_BUBBLE);

    for (size_t i = 0; i < MAX_SERIES; i++) {
        LegendSlot& ls = legend_slots[i];
        ls.row = lv_obj_create(legend_cont);
        lv_obj_set_style_bg_opa(ls.row, 0, 0);
        lv_obj_set_style_border_width(ls.row, 0, 0);
        lv_obj_set_style_pad_all(ls.row, 0, 0);
        lv_obj_clear_flag(ls.row, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);
        lv_obj_add_flag(ls.row, LV_OBJ_FLAG_EVENT_BUBBLE | LV_OBJ_FLAG_HIDDEN);

        ls.dot = lv_obj_create(ls.row);
        lv_obj_set_size(ls.dot, 8, 8);
        lv_obj_set_style_radius(ls.dot, LV_RADIUS_CIRCLE, 0);
        lv_obj_set_style_border_width(ls.dot, 0, 0);
        lv_obj_set_style_bg_color(ls.dot, lv_color_hex(seriesColor(i)), 0);
        lv_obj_align(ls.dot, LV_ALIGN_LEFT_MID, 0, 0);
        lv_obj_clear_flag(ls.dot, LV_OBJ_FLAG_CLICKABLE | LV_OBJ_FLAG_SCROLLABLE);

        ls.lbl = lv_label_create(ls.row);
        lv_obj_set_style_text_font(ls.lbl, &lv_font_montserrat_12, 0);
        lv_obj_set_style_text_color(ls.lbl, UiTheme::c().text, 0);
        lv_label_set_long_mode(ls.lbl, LV_LABEL_LONG_DOT);
        lv_obj_align(ls.lbl, LV_ALIGN_LEFT_MID, 12, 0);
    }

    chart = lv_chart_create(container);
    lv_chart_set_type(chart, LV_CHART_TYPE_LINE);
    lv_chart_set_update_mode(chart, LV_CHART_UPDATE_MODE_SHIFT);
    lv_chart_set_point_count(chart, BUCKET_COUNT);
    lv_obj_set_style_bg_opa(chart, 0, LV_PART_MAIN);
    lv_obj_set_style_border_width(chart, 0, LV_PART_MAIN);
    lv_obj_set_style_line_color(chart, HaTheme::track(), LV_PART_MAIN);
    lv_obj_set_style_line_width(chart, 2, LV_PART_ITEMS);
    lv_obj_set_style_bg_opa(chart, LV_OPA_10, LV_PART_ITEMS);
    lv_obj_set_style_size(chart, 0, LV_PART_INDICATOR);
    lv_obj_set_style_line_width(chart, 1, LV_PART_TICKS);
    lv_obj_set_style_line_color(chart, HaTheme::track(), LV_PART_TICKS);
    lv_obj_set_style_text_color(chart, UiTheme::c().muted, LV_PART_TICKS);
    lv_obj_set_style_text_font(chart, &lv_font_montserrat_12, LV_PART_TICKS);
    lv_obj_clear_flag(chart, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(chart, LV_OBJ_FLAG_EVENT_BUBBLE);
    lv_obj_add_event_cb(chart, chart_draw_event_cb, LV_EVENT_DRAW_PART_BEGIN, this);

    for (size_t i = 0; i < MAX_SERIES; i++) {
        lv_series[i] = lv_chart_add_series(chart, lv_color_hex(seriesColor(i)), LV_CHART_AXIS_PRIMARY_Y);
    }

    status_lbl = lv_label_create(container);
    lv_obj_set_style_text_font(status_lbl, &lv_font_montserrat_12, 0);
    lv_obj_set_style_text_color(status_lbl, UiTheme::c().muted, 0);
    lv_label_set_text(status_lbl, tr(StrId::LoadingDots));
    lv_obj_clear_flag(status_lbl, LV_OBJ_FLAG_CLICKABLE);

    layoutVisuals();
}

void HAHistoryGraphWidget::layoutVisuals() {
    if (!container || !lv_obj_is_valid(container)) return;
    const int w = getW();
    const int h = getH();
    const WidgetSizeClass sc = sizeClass();

    const int hrs = effectiveHours();
    if (period_badge) {
        if (hrs >= 24 && (hrs % 24) == 0) {
            lv_label_set_text_fmt(period_badge, "%dd", hrs / 24);
        } else {
            lv_label_set_text_fmt(period_badge, "%dh", hrs);
        }
        if (sc == WidgetSizeClass::Compact) {
            lv_obj_add_flag(period_badge, LV_OBJ_FLAG_HIDDEN);
        } else {
            lv_obj_clear_flag(period_badge, LV_OBJ_FLAG_HIDDEN);
            lv_obj_align(period_badge, LV_ALIGN_TOP_RIGHT, -10, 8);
        }
    }

    if (name_label) {
        lv_obj_set_width(name_label, (sc == WidgetSizeClass::Compact) ? max(40, w - 20) : max(60, w - 56));
        lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 10, 7);
    }

    const int legTop = 28;
    int legHeight = 0;
    const size_t entCnt = collectEntities().size();

    if (legend_cont) {
        if (sc == WidgetSizeClass::Compact) {
            legHeight = (entCnt > 0) ? 18 : 0;
            lv_obj_set_size(legend_cont, max(40, w - 16), legHeight);
            lv_obj_align(legend_cont, LV_ALIGN_TOP_LEFT, 8, legTop);
            for (size_t i = 0; i < MAX_SERIES; i++) {
                if (i == 0 && i < entCnt) {
                    lv_obj_set_size(legend_slots[i].row, max(40, w - 16), 18);
                    lv_obj_align(legend_slots[i].row, LV_ALIGN_TOP_LEFT, 0, 0);
                    lv_obj_set_width(legend_slots[i].lbl, max(24, w - 30));
                    lv_obj_clear_flag(legend_slots[i].row, LV_OBJ_FLAG_HIDDEN);
                } else {
                    lv_obj_add_flag(legend_slots[i].row, LV_OBJ_FLAG_HIDDEN);
                }
            }
        } else if (sc == WidgetSizeClass::Wide) {
            const size_t rows = (entCnt + 1) / 2;
            legHeight = (int)rows * 18;
            const int colW = max(80, (w - 24) / 2);
            lv_obj_set_size(legend_cont, max(80, w - 16), max(18, legHeight));
            lv_obj_align(legend_cont, LV_ALIGN_TOP_LEFT, 8, legTop);
            for (size_t i = 0; i < MAX_SERIES; i++) {
                if (i < entCnt) {
                    const int col = (int)(i % 2);
                    const int row = (int)(i / 2);
                    lv_obj_set_size(legend_slots[i].row, colW, 17);
                    lv_obj_set_pos(legend_slots[i].row, col * (colW + 4), row * 18);
                    lv_obj_set_width(legend_slots[i].lbl, max(40, colW - 14));
                    lv_obj_clear_flag(legend_slots[i].row, LV_OBJ_FLAG_HIDDEN);
                } else {
                    lv_obj_add_flag(legend_slots[i].row, LV_OBJ_FLAG_HIDDEN);
                }
            }
        } else { // Large
            const size_t rows = (entCnt <= 2) ? 1 : 2;
            legHeight = (int)rows * 20;
            const size_t cols = (entCnt == 1) ? 1 : 2;
            const int colW = max(80, (w - 28) / (int)cols);
            lv_obj_set_size(legend_cont, max(80, w - 20), max(20, legHeight));
            lv_obj_align(legend_cont, LV_ALIGN_TOP_LEFT, 10, legTop);
            for (size_t i = 0; i < MAX_SERIES; i++) {
                if (i < entCnt) {
                    const int col = (int)(i % cols);
                    const int row = (int)(i / cols);
                    lv_obj_set_size(legend_slots[i].row, colW, 18);
                    lv_obj_set_pos(legend_slots[i].row, col * (colW + 6), row * 20);
                    lv_obj_set_width(legend_slots[i].lbl, max(40, colW - 14));
                    lv_obj_clear_flag(legend_slots[i].row, LV_OBJ_FLAG_HIDDEN);
                } else {
                    lv_obj_add_flag(legend_slots[i].row, LV_OBJ_FLAG_HIDDEN);
                }
            }
        }
    }

    if (chart) {
        const int chartTop = legTop + legHeight + 4;
        const int chartH = max(36, h - chartTop - 6);
        const int chartW = max(60, w - 12);
        lv_obj_set_size(chart, chartW, chartH);
        lv_obj_align(chart, LV_ALIGN_BOTTOM_MID, 0, -4);

        if (sc == WidgetSizeClass::Compact) {
            lv_obj_set_style_pad_left(chart, 4, 0);
            lv_obj_set_style_pad_bottom(chart, 4, 0);
            lv_obj_set_style_pad_right(chart, 4, 0);
            lv_obj_set_style_pad_top(chart, 4, 0);
            lv_chart_set_axis_tick(chart, LV_CHART_AXIS_PRIMARY_X, 0, 0, 0, 0, false, 0);
            lv_chart_set_axis_tick(chart, LV_CHART_AXIS_PRIMARY_Y, 0, 0, 0, 0, false, 0);
            lv_chart_set_div_line_count(chart, 2, 0);
        } else {
            lv_obj_set_style_pad_left(chart, 38, 0);
            lv_obj_set_style_pad_bottom(chart, (sc == WidgetSizeClass::Large) ? 22 : 18, 0);
            lv_obj_set_style_pad_right(chart, 8, 0);
            lv_obj_set_style_pad_top(chart, 6, 0);
            lv_chart_set_axis_tick(chart, LV_CHART_AXIS_PRIMARY_X, 4, 0, 4, 1, true, 20);
            lv_chart_set_axis_tick(chart, LV_CHART_AXIS_PRIMARY_Y, 4, 0, (sc == WidgetSizeClass::Large) ? 4 : 3, 1, true, 36);
            lv_chart_set_div_line_count(chart, 3, 4);
        }
    }

    if (status_lbl) {
        lv_obj_align(status_lbl, LV_ALIGN_CENTER, 0, 14);
    }
}

void HAHistoryGraphWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    layoutVisuals();
    updateLegend();
    redrawChart();
}

void HAHistoryGraphWidget::setAlignments(int i_align, int t_align, int s_align,
                                         int i_margin, int t_margin, int s_margin) {
    HAWidget::setAlignments(i_align, t_align, s_align, i_margin, t_margin, s_margin);
    layoutVisuals();
}

void HAHistoryGraphWidget::setExtraEntities(const std::vector<String>& ents) {
    HAWidget::setExtraEntities(ents);
    has_loaded = false;
    series_data.clear();
    layoutVisuals();
    refreshFromCache();
    requestHistory();
}

void HAHistoryGraphWidget::setHistoryHours(int h) {
    if (h <= 0) h = 24;
    if (history_hours == h) return;
    HAWidget::setHistoryHours(h);
    has_loaded = false;
    layoutVisuals();
    requestHistory();
}

void HAHistoryGraphWidget::updateState(String state) {
    HAWidget::updateState(state);
    refreshFromCache();
}

void HAHistoryGraphWidget::refreshFromCache() {
    const std::vector<String> ents = collectEntities();
    bool anyLiveNum = false;
    for (size_t i = 0; i < ents.size(); i++) {
        const String& eid = ents[i];
        const String st = HaWebsocketLogic_GetState(eid);
        float num = NAN;
        if (HAWidget::parseNumber(st, num) && isfinite(num)) {
            if (i < series_data.size() && !series_data[i].buckets.empty()) {
                series_data[i].buckets.back() = num;
                series_data[i].last_val = num;
                anyLiveNum = true;
            }
        }
    }
    updateLegend();
    if (anyLiveNum && has_loaded) {
        redrawChart();
    }
    if (has_loaded && pending_req_id == 0 && (uint32_t)(millis() - last_fetch_ms) > HIST_LIVE_THROTTLE) {
        requestHistory();
    }
}

void HAHistoryGraphWidget::updateLegend() {
    const std::vector<String> ents = collectEntities();
    for (size_t i = 0; i < MAX_SERIES; i++) {
        if (i >= ents.size() || !legend_slots[i].lbl) continue;
        const String& eid = ents[i];
        String nm = formatEntityName(eid, HaWebsocketLogic_GetEntityName(eid));
        const String st = HaWebsocketLogic_GetState(eid);
        const String unit = HaWebsocketLogic_GetUnit(eid);
        String valStr;
        float num = NAN;
        if (HAWidget::parseNumber(st, num) && isfinite(num)) {
            valStr = formatValue(num, unit);
        } else if (st.length() > 0 && st != "unknown" && st != "unavailable") {
            valStr = st;
        } else if (i < series_data.size() && !isnan(series_data[i].last_val)) {
            valStr = formatValue(series_data[i].last_val, series_data[i].unit);
        } else {
            valStr = "--";
        }
        String text = nm + ": " + valStr;
        lv_label_set_text(legend_slots[i].lbl, text.c_str());
    }
}

void HAHistoryGraphWidget::redrawChart() {
    if (!chart) return;

    float lo = INFINITY, hi = -INFINITY;
    for (size_t i = 0; i < MAX_SERIES; i++) {
        if (i >= series_data.size()) continue;
        for (float v : series_data[i].buckets) {
            if (isnan(v) || !isfinite(v)) continue;
            if (v < lo) lo = v;
            if (v > hi) hi = v;
        }
    }

    if (lo > hi) {
        for (size_t i = 0; i < MAX_SERIES; i++) {
            if (!lv_series[i]) continue;
            lv_coord_t* ys = lv_chart_get_y_array(chart, lv_series[i]);
            for (size_t b = 0; b < BUCKET_COUNT; b++) ys[b] = LV_CHART_POINT_NONE;
        }
        lv_chart_refresh(chart);
        if (status_lbl) {
            lv_label_set_text(status_lbl, has_loaded ? tr(StrId::Unavailable) : tr(StrId::LoadingDots));
            lv_obj_clear_flag(status_lbl, LV_OBJ_FLAG_HIDDEN);
        }
        return;
    }

    if (status_lbl) lv_obj_add_flag(status_lbl, LV_OBJ_FLAG_HIDDEN);

    float fixMin, fixMax;
    if (HAWidget::parseNumber(chart_min, fixMin) && HAWidget::parseNumber(chart_max, fixMax) && fixMax > fixMin) {
        lo = fixMin;
        hi = fixMax;
    } else {
        const float range = hi - lo;
        const float pad = (range < 0.5f) ? 0.5f : range * 0.15f;
        lo -= pad;
        hi += pad;
    }

    const float maxAbs = fmaxf(fabsf(lo), fabsf(hi));
    chart_scale = 10.0f;
    while (maxAbs * chart_scale > 30000.0f && chart_scale > 0.0001f) {
        chart_scale /= 10.0f;
    }

    lv_chart_set_range(chart, LV_CHART_AXIS_PRIMARY_Y,
                       (lv_coord_t)lroundf(lo * chart_scale),
                       (lv_coord_t)lroundf(hi * chart_scale));

    for (size_t i = 0; i < MAX_SERIES; i++) {
        if (!lv_series[i]) continue;
        lv_chart_set_x_start_point(chart, lv_series[i], 0);
        lv_coord_t* ys = lv_chart_get_y_array(chart, lv_series[i]);
        if (i < series_data.size()) {
            const auto& bkts = series_data[i].buckets;
            for (size_t b = 0; b < BUCKET_COUNT; b++) {
                const float v = (b < bkts.size()) ? bkts[b] : NAN;
                ys[b] = (isnan(v) || !isfinite(v)) ? LV_CHART_POINT_NONE : (lv_coord_t)lroundf(v * chart_scale);
            }
        } else {
            for (size_t b = 0; b < BUCKET_COUNT; b++) ys[b] = LV_CHART_POINT_NONE;
        }
    }
    lv_chart_refresh(chart);
}

void HAHistoryGraphWidget::chart_draw_event_cb(lv_event_t* e) {
    lv_obj_draw_part_dsc_t* dsc = lv_event_get_draw_part_dsc(e);
    HAHistoryGraphWidget* w = (HAHistoryGraphWidget*)lv_event_get_user_data(e);
    if (!dsc || !w) return;

    if (dsc->part == LV_PART_TICKS && dsc->id == LV_CHART_AXIS_PRIMARY_X && dsc->text) {
        if (w->data_end_ts > w->data_start_ts && w->data_start_ts > 1700000000) {
            const double frac = (double)dsc->value / 3.0;
            const time_t t = w->data_start_ts + (time_t)llround(frac * (double)(w->data_end_ts - w->data_start_ts));
            struct tm tmInfo;
            localtime_r(&t, &tmInfo);
            if (w->effectiveHours() > 48) {
                snprintf(dsc->text, dsc->text_length, "%02d.%02d.", tmInfo.tm_mday, tmInfo.tm_mon + 1);
            } else {
                snprintf(dsc->text, dsc->text_length, "%02d:%02d", tmInfo.tm_hour, tmInfo.tm_min);
            }
        } else {
            snprintf(dsc->text, dsc->text_length, "--:--");
        }
    } else if (dsc->part == LV_PART_TICKS && dsc->id == LV_CHART_AXIS_PRIMARY_Y && dsc->text) {
        const float v = (float)dsc->value / w->chart_scale;
        if (w->chart_scale >= 10.0f && fabsf(v) < 100.0f) snprintf(dsc->text, dsc->text_length, "%.1f", v);
        else                                              snprintf(dsc->text, dsc->text_length, "%.0f", v);
    }
}

void HAHistoryGraphWidget::requestHistory() {
    if (pending_req_id != 0) return;

    const std::vector<String> ents = collectEntities();
    if (ents.empty()) {
        if (status_lbl) {
            lv_label_set_text(status_lbl, tr(StrId::Unavailable));
            lv_obj_clear_flag(status_lbl, LV_OBJ_FLAG_HIDDEN);
        }
        return;
    }

    last_attempt_ms = millis();
    const int hrs = effectiveHours();
    const time_t now = time(nullptr);
    if (now < 1700000000 || !HaWebsocketLogic_IsConnected()) return;

    const time_t reqStart = now - (time_t)hrs * 3600;
    const time_t reqEnd   = now;

    pending_req_id = HaQueryService::FetchHistory(ents, hrs, [this, ents, reqStart, reqEnd](bool ok, const String& payload) {
        const auto& all = HAWidget::all_active_widgets;
        if (std::find(all.begin(), all.end(), static_cast<HAWidget*>(this)) == all.end()) return;
        pending_req_id = 0;
        if (isMarkedDeleted()) return;

        if (!ok) {
            if (!has_loaded && status_lbl) {
                lv_label_set_text(status_lbl, tr(StrId::Unavailable));
                lv_obj_clear_flag(status_lbl, LV_OBJ_FLAG_HIDDEN);
            }
            return;
        }

        std::vector<HistorySeriesResult> parsed;
        if (parseHistoryPayload(payload, ents, reqStart, reqEnd, BUCKET_COUNT, parsed)) {
            series_data = std::move(parsed);
            data_start_ts = reqStart;
            data_end_ts = reqEnd;
            has_loaded = true;
            last_fetch_ms = millis();
            updateLegend();
            redrawChart();
        } else if (!has_loaded && status_lbl) {
            lv_label_set_text(status_lbl, tr(StrId::Unavailable));
            lv_obj_clear_flag(status_lbl, LV_OBJ_FLAG_HIDDEN);
        }
    });
}

void HAHistoryGraphWidget::tick() {
    if (isMarkedDeleted() || pending_req_id != 0) return;
    const uint32_t nowMs = millis();
    if (!has_loaded) {
        if ((uint32_t)(nowMs - last_attempt_ms) >= HIST_RETRY_MS) {
            requestHistory();
        }
    } else if ((uint32_t)(nowMs - last_fetch_ms) >= HIST_REFRESH_MS) {
        requestHistory();
    }
}

void HAHistoryGraphWidget::onClick() {
    if (!runTapAction()) {
        HaDialogHistoryGraph::show(this);
    }
}
