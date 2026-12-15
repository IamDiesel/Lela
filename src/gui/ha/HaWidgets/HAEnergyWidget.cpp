#include "HAEnergyWidget.h"
#include "HaDialogEnergy.h"
#include "HaQueryService.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "I18n.h"
#include <algorithm>
#include <math.h>
#include <time.h>

static constexpr uint32_t ENERGY_REFRESH_MS = 300000UL; // 5 min
static constexpr uint32_t ENERGY_RETRY_MS   = 3000UL;

namespace {

void formatUtcIso(time_t t, char* out, size_t len) {
    struct tm tmUtc;
    gmtime_r(&t, &tmUtc);
    snprintf(out, len, "%04d-%02d-%02dT%02d:%02d:%02dZ",
             tmUtc.tm_year + 1900, tmUtc.tm_mon + 1, tmUtc.tm_mday,
             tmUtc.tm_hour, tmUtc.tm_min, tmUtc.tm_sec);
}

int64_t daysFromCivil(int y, unsigned m, unsigned d) {
    y -= (m <= 2);
    const int era = (y >= 0 ? y : y - 399) / 400;
    const unsigned yoe = (unsigned)(y - era * 400);
    const unsigned doy = (153 * (m + (m > 2 ? (unsigned)-3 : 9)) + 2) / 5 + d - 1;
    const unsigned doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    return (int64_t)era * 146097 + (int64_t)doe - 719468;
}

time_t parseStatStartTs(JsonVariantConst v) {
    if (v.is<double>()) {
        double d = v.as<double>();
        if (d > 1e12) d /= 1000.0; // HA liefert Millisekunden seit Epoch
        if (d > 1000000000.0) return (time_t)llround(d);
    }
    if (v.is<const char*>()) {
        int Y = 0, M = 0, D = 0, h = 0, m = 0, s = 0;
        const char* str = v.as<const char*>();
        if (str && sscanf(str, "%d-%d-%dT%d:%d:%d", &Y, &M, &D, &h, &m, &s) >= 5) {
            return (time_t)(daysFromCivil(Y, (unsigned)M, (unsigned)D) * 86400LL +
                            (int64_t)h * 3600LL + (int64_t)m * 60LL + (int64_t)s);
        }
    }
    return 0;
}

void pushUniqueId(std::vector<String>& dst, const String& raw) {
    String id = raw;
    id.trim();
    if (id.length() == 0 || id.indexOf('.') <= 0) return;
    for (const auto& ex : dst) {
        if (ex == id) return;
    }
    dst.push_back(id);
}

float unitToKwhFactor(const String& eid) {
    String unit = HaWebsocketLogic_GetUnit(eid);
    unit.trim();
    if (unit.equalsIgnoreCase("wh"))  return 0.001f;
    if (unit.equalsIgnoreCase("mwh")) return 1000.0f;
    return 1.0f;
}

int daysInLocalMonth(int year1900, int mon0) {
    static const int kDays[12] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
    int d = (mon0 >= 0 && mon0 < 12) ? kDays[mon0] : 31;
    if (mon0 == 1) {
        const int y = year1900 + 1900;
        if ((y % 4 == 0 && y % 100 != 0) || (y % 400 == 0)) d = 29;
    }
    return d;
}

} // namespace

std::vector<String> HaEnergySources::allStatIds() const {
    std::vector<String> res;
    for (const auto& s : solarIds)      pushUniqueId(res, s);
    for (const auto& s : gridInIds)     pushUniqueId(res, s);
    for (const auto& s : gridOutIds)    pushUniqueId(res, s);
    for (const auto& s : batteryInIds)  pushUniqueId(res, s);
    for (const auto& s : batteryOutIds) pushUniqueId(res, s);
    return res;
}

void HAEnergyWidget::applyManualOverrides(const std::vector<String>& manualExtras, HaEnergySources& out) {
    auto applySlot = [&](size_t idx, std::vector<String>& target) {
        if (idx < manualExtras.size()) {
            String id = manualExtras[idx];
            id.trim();
            if (id.indexOf('.') > 0) {
                target.clear();
                target.push_back(id);
            }
        }
    };
    applySlot(0, out.solarIds);
    applySlot(1, out.gridInIds);
    applySlot(2, out.gridOutIds);
    applySlot(3, out.batteryInIds);
    applySlot(4, out.batteryOutIds);
}

bool HAEnergyWidget::parseEnergyPrefsPayload(const String& payload,
                                             const std::vector<String>& manualExtras,
                                             HaEnergySources& out) {
    out = HaEnergySources{};

    JsonDocument filter(HaPsramAlloc());
    JsonObject src = filter["result"]["energy_sources"][0].to<JsonObject>();
    src["type"] = true;
    src["stat_energy_from"] = true;
    src["stat_energy_to"] = true;
    src["flow_from"][0]["stat_energy_from"] = true;
    src["flow_to"][0]["stat_energy_to"] = true;

    JsonDocument doc(HaPsramAlloc());
    const DeserializationError err = deserializeJson(doc, payload, DeserializationOption::Filter(filter));
    if (err || doc.overflowed()) {
        applyManualOverrides(manualExtras, out);
        return false;
    }

    JsonArrayConst arr = doc["result"]["energy_sources"].as<JsonArrayConst>();
    for (JsonObjectConst s : arr) {
        const char* type = s["type"] | "";
        if (strcmp(type, "solar") == 0) {
            pushUniqueId(out.solarIds, String(s["stat_energy_from"] | ""));
        } else if (strcmp(type, "grid") == 0) {
            JsonArrayConst ff = s["flow_from"].as<JsonArrayConst>();
            for (JsonObjectConst f : ff) {
                pushUniqueId(out.gridInIds, String(f["stat_energy_from"] | ""));
            }
            JsonArrayConst ft = s["flow_to"].as<JsonArrayConst>();
            for (JsonObjectConst f : ft) {
                pushUniqueId(out.gridOutIds, String(f["stat_energy_to"] | ""));
            }
            pushUniqueId(out.gridInIds,  String(s["stat_energy_from"] | ""));
            pushUniqueId(out.gridOutIds, String(s["stat_energy_to"] | ""));
        } else if (strcmp(type, "battery") == 0) {
            pushUniqueId(out.batteryInIds,  String(s["stat_energy_to"] | ""));
            pushUniqueId(out.batteryOutIds, String(s["stat_energy_from"] | ""));
        }
    }

    applyManualOverrides(manualExtras, out);
    return true;
}

bool HAEnergyWidget::buildTimeRange(HaEnergyPeriod period, time_t& outStart, time_t& outEnd,
                                    String& outStartIso, String& outEndIso,
                                    String& outHaPeriod, size_t& outSlotCount) {
    const time_t now = time(nullptr);
    if (now < 1700000000) return false;

    struct tm tmStart;
    localtime_r(&now, &tmStart);
    tmStart.tm_hour = 0;
    tmStart.tm_min  = 0;
    tmStart.tm_sec  = 0;
    tmStart.tm_isdst = -1;

    switch (period) {
        case HaEnergyPeriod::Today:
            outHaPeriod = "hour";
            outSlotCount = 24;
            break;
        case HaEnergyPeriod::Week:
            tmStart.tm_mday -= 6;
            outHaPeriod = "day";
            outSlotCount = 7;
            break;
        case HaEnergyPeriod::Month:
            tmStart.tm_mday = 1;
            outHaPeriod = "day";
            outSlotCount = (size_t)daysInLocalMonth(tmStart.tm_year, tmStart.tm_mon);
            break;
        case HaEnergyPeriod::Year:
            tmStart.tm_mon = 0;
            tmStart.tm_mday = 1;
            outHaPeriod = "month";
            outSlotCount = 12;
            break;
    }

    outStart = mktime(&tmStart);
    outEnd   = now;

    char sBuf[32], eBuf[32];
    formatUtcIso(outStart, sBuf, sizeof(sBuf));
    formatUtcIso(outEnd,   eBuf, sizeof(eBuf));
    outStartIso = sBuf;
    outEndIso   = eBuf;
    return true;
}

bool HAEnergyWidget::parseStatisticsPayload(const String& payload, const HaEnergySources& sources,
                                            HaEnergyPeriod period, time_t startTs, size_t slotCount,
                                            HaEnergyStatsResult& out) {
    out = HaEnergyStatsResult{};
    out.startTs = startTs;
    out.slotCount = slotCount;
    if (slotCount == 0 || payload.length() == 0) return false;

    JsonDocument filter(HaPsramAlloc());
    JsonObject entry = filter["result"]["*"][0].to<JsonObject>();
    entry["start"] = true;
    entry["change"] = true;

    JsonDocument doc(HaPsramAlloc());
    const DeserializationError err = deserializeJson(doc, payload, DeserializationOption::Filter(filter));
    if (err || doc.overflowed()) {
        Serial.printf("[HA-Energy] JSON Fehler: %s\n", err ? err.c_str() : "overflow");
        return false;
    }

    out.solarBars.assign(slotCount, 0.0f);
    out.homeBars.assign(slotCount, 0.0f);
    out.gridInBars.assign(slotCount, 0.0f);
    std::vector<float, HaPsramStdAllocator<float>> gridOutBars(slotCount, 0.0f);
    std::vector<float, HaPsramStdAllocator<float>> batInBars(slotCount, 0.0f);
    std::vector<float, HaPsramStdAllocator<float>> batOutBars(slotCount, 0.0f);

    JsonObjectConst resObj = doc["result"].as<JsonObjectConst>();

    auto accumulateIds = [&](const std::vector<String>& ids,
                             std::vector<float, HaPsramStdAllocator<float>>& bars,
                             float& totalOut) {
        for (const String& eid : ids) {
            JsonArrayConst arr = resObj[eid].as<JsonArrayConst>();
            if (arr.isNull()) continue;
            const float factor = unitToKwhFactor(eid);

            for (JsonObjectConst st : arr) {
                if (!st["change"].is<double>()) continue;
                const float delta = st["change"].as<float>() * factor;
                if (!isfinite(delta)) continue;

                const time_t ts = parseStatStartTs(st["start"]);
                if (ts == 0 || ts < startTs - 3600) continue;

                int idx = -1;
                struct tm tmE;
                localtime_r(&ts, &tmE);
                switch (period) {
                    case HaEnergyPeriod::Today:
                        idx = tmE.tm_hour;
                        break;
                    case HaEnergyPeriod::Week:
                        idx = (int)((ts - startTs + 7200) / 86400);
                        break;
                    case HaEnergyPeriod::Month:
                        idx = tmE.tm_mday - 1;
                        break;
                    case HaEnergyPeriod::Year:
                        idx = tmE.tm_mon;
                        break;
                }

                if (idx >= 0 && idx < (int)slotCount) {
                    bars[idx] += fmaxf(0.0f, delta);
                    totalOut += fmaxf(0.0f, delta);
                    out.hasData = true;
                }
            }
        }
    };

    accumulateIds(sources.solarIds,      out.solarBars,  out.totalSolar);
    accumulateIds(sources.gridInIds,     out.gridInBars, out.totalGridIn);
    accumulateIds(sources.gridOutIds,    gridOutBars,    out.totalGridOut);
    accumulateIds(sources.batteryInIds,  batInBars,      out.totalBatIn);
    accumulateIds(sources.batteryOutIds, batOutBars,     out.totalBatOut);

    for (size_t i = 0; i < slotCount; i++) {
        out.homeBars[i] = fmaxf(0.0f, out.solarBars[i] + out.gridInBars[i] - gridOutBars[i] +
                                       batOutBars[i] - batInBars[i]);
    }
    out.totalHome = fmaxf(0.0f, out.totalSolar + out.totalGridIn - out.totalGridOut +
                                out.totalBatOut - out.totalBatIn);

    if (out.totalHome > 0.001f) {
        float pct = (1.0f - (out.totalGridIn / out.totalHome)) * 100.0f;
        if (pct < 0.0f) pct = 0.0f;
        if (pct > 100.0f) pct = 100.0f;
        out.autarkyPct = pct;
        out.hasAutarky = true;
    } else if (out.hasData && out.totalGridIn <= 0.001f && (out.totalSolar > 0.001f || out.totalBatOut > 0.001f)) {
        out.autarkyPct = 100.0f;
        out.hasAutarky = true;
    }

    return true;
}

String HAEnergyWidget::formatKwh(float kwh) {
    if (!isfinite(kwh)) return "--";
    char buf[24];
    const float a = fabsf(kwh);
    if (a < 0.005f)      snprintf(buf, sizeof(buf), "0.0 kWh");
    else if (a < 10.0f)  snprintf(buf, sizeof(buf), "%.2f kWh", kwh);
    else if (a < 100.0f) snprintf(buf, sizeof(buf), "%.1f kWh", kwh);
    else                 snprintf(buf, sizeof(buf), "%.0f kWh", kwh);
    return String(buf);
}

HAEnergyWidget::HAEnergyWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                               int x, int y, int w, int h,
                               const char* name, const char* mdi_icon,
                               const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {
    setIconVisible(false);
    buildUI();
    applyCardStyle(false, HaTheme::roleColor(HaColorRole::Ok), false);
    startLoad();
}

HAEnergyWidget::~HAEnergyWidget() {
    if (pending_req_id != 0) {
        HaQueryService::Cancel(pending_req_id);
        pending_req_id = 0;
    }
}

void HAEnergyWidget::destroyVisuals() {
    auto del = [](lv_obj_t*& o) {
        if (o && lv_obj_is_valid(o)) lv_obj_del_async(o);
        o = nullptr;
    };
    del(autarky_badge);
    del(summary_cont);
    del(chart);
    del(status_lbl);
    autarky_lbl = nullptr;
    for (int i = 0; i < 4; i++) {
        metric_lbls[i] = nullptr;
        metric_vals[i] = nullptr;
    }
    ser_solar = nullptr;
    ser_home  = nullptr;
}

void HAEnergyWidget::buildUI() {
    if (!container || !lv_obj_is_valid(container)) return;

    const UiColors& uc = UiTheme::c();
    const uint32_t colOk     = HaTheme::roleColor(HaColorRole::Ok);
    const uint32_t colSensor = HaTheme::roleColor(HaColorRole::Sensor);

    if (name_label) {
        lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
        lv_obj_set_style_text_font(name_label, &lv_font_montserrat_14, 0);
        lv_label_set_long_mode(name_label, LV_LABEL_LONG_DOT);
    }

    autarky_badge = lv_obj_create(container);
    lv_obj_set_size(autarky_badge, LV_SIZE_CONTENT, 24);
    lv_obj_set_style_radius(autarky_badge, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(autarky_badge, HaTheme::iconDiscBg(colOk, true), 0);
    lv_obj_set_style_border_width(autarky_badge, 0, 0);
    lv_obj_set_style_pad_hor(autarky_badge, 8, 0);
    lv_obj_set_style_pad_ver(autarky_badge, 2, 0);
    lv_obj_clear_flag(autarky_badge, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(autarky_badge, LV_OBJ_FLAG_EVENT_BUBBLE);

    autarky_lbl = lv_label_create(autarky_badge);
    lv_obj_set_style_text_font(autarky_lbl, &lv_font_montserrat_12, 0);
    lv_obj_set_style_text_color(autarky_lbl, lv_color_hex(colOk), 0);
    lv_label_set_text(autarky_lbl, "--%");
    lv_obj_center(autarky_lbl);

    summary_cont = lv_obj_create(container);
    lv_obj_set_style_bg_opa(summary_cont, 0, 0);
    lv_obj_set_style_border_width(summary_cont, 0, 0);
    lv_obj_set_style_pad_all(summary_cont, 0, 0);
    lv_obj_clear_flag(summary_cont, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(summary_cont, LV_OBJ_FLAG_EVENT_BUBBLE);

    const StrId metricNames[4] = {
        StrId::HaEnergySolar,
        StrId::HaEnergyGridIn,
        StrId::HaEnergyGridOut,
        StrId::HaEnergyBattery
    };

    for (int i = 0; i < 4; i++) {
        metric_lbls[i] = lv_label_create(summary_cont);
        lv_obj_set_style_text_font(metric_lbls[i], &lv_font_montserrat_12, 0);
        lv_obj_set_style_text_color(metric_lbls[i], uc.muted, 0);
        lv_label_set_long_mode(metric_lbls[i], LV_LABEL_LONG_DOT);
        lv_label_set_text(metric_lbls[i], tr(metricNames[i]));

        metric_vals[i] = lv_label_create(summary_cont);
        lv_obj_set_style_text_font(metric_vals[i], &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(metric_vals[i], uc.text, 0);
        lv_label_set_long_mode(metric_vals[i], LV_LABEL_LONG_DOT);
        lv_label_set_text(metric_vals[i], "--");
    }

    chart = lv_chart_create(container);
    lv_chart_set_type(chart, LV_CHART_TYPE_BAR);
    lv_chart_set_point_count(chart, TODAY_HOURS);
    lv_obj_set_style_bg_opa(chart, 0, LV_PART_MAIN);
    lv_obj_set_style_border_width(chart, 0, LV_PART_MAIN);
    lv_obj_set_style_line_color(chart, HaTheme::track(), LV_PART_MAIN);
    lv_obj_set_style_pad_column(chart, 1, LV_PART_ITEMS);
    lv_obj_set_style_line_width(chart, 1, LV_PART_TICKS);
    lv_obj_set_style_line_color(chart, HaTheme::track(), LV_PART_TICKS);
    lv_obj_set_style_text_color(chart, uc.muted, LV_PART_TICKS);
    lv_obj_set_style_text_font(chart, &lv_font_montserrat_12, LV_PART_TICKS);
    lv_obj_clear_flag(chart, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(chart, LV_OBJ_FLAG_EVENT_BUBBLE);
    lv_obj_add_event_cb(chart, chart_draw_event_cb, LV_EVENT_DRAW_PART_BEGIN, this);

    ser_solar = lv_chart_add_series(chart, lv_color_hex(colOk), LV_CHART_AXIS_PRIMARY_Y);
    ser_home  = lv_chart_add_series(chart, lv_color_hex(colSensor), LV_CHART_AXIS_PRIMARY_Y);

    status_lbl = lv_label_create(container);
    lv_obj_set_style_text_font(status_lbl, &lv_font_montserrat_12, 0);
    lv_obj_set_style_text_color(status_lbl, uc.muted, 0);
    lv_label_set_text(status_lbl, tr(StrId::LoadingDots));
    lv_obj_clear_flag(status_lbl, LV_OBJ_FLAG_CLICKABLE);

    layoutVisuals();
}

void HAEnergyWidget::layoutVisuals() {
    if (!container || !lv_obj_is_valid(container)) return;
    const int w = getW();
    const int h = getH();
    const WidgetSizeClass sc = sizeClass();

    if (autarky_badge) {
        lv_obj_align(autarky_badge, LV_ALIGN_TOP_RIGHT, -8, 6);
    }
    if (name_label) {
        lv_obj_set_width(name_label, max(50, w - (sc == WidgetSizeClass::Compact ? 68 : 136)));
        lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 10, 8);
    }

    if (sc == WidgetSizeClass::Compact) {
        if (chart) lv_obj_add_flag(chart, LV_OBJ_FLAG_HIDDEN);
        if (summary_cont) {
            lv_obj_set_size(summary_cont, max(80, w - 16), max(40, h - 38));
            lv_obj_align(summary_cont, LV_ALIGN_TOP_LEFT, 8, 34);
            const int cw = max(40, (w - 20) / 2);
            const int rh = max(28, (h - 40) / 2);
            for (int i = 0; i < 4; i++) {
                const int col = i % 2;
                const int row = i / 2;
                lv_obj_set_width(metric_lbls[i], cw);
                lv_obj_set_pos(metric_lbls[i], col * (cw + 4), row * rh);
                lv_obj_set_width(metric_vals[i], cw);
                lv_obj_set_style_text_font(metric_vals[i], &lv_font_montserrat_12, 0);
                lv_obj_set_pos(metric_vals[i], col * (cw + 4), row * rh + 13);
            }
        }
        if (status_lbl) lv_obj_add_flag(status_lbl, LV_OBJ_FLAG_HIDDEN);
        return;
    }

    if (chart) lv_obj_clear_flag(chart, LV_OBJ_FLAG_HIDDEN);

    if (sc == WidgetSizeClass::Wide) {
        // Links Kennzahlen, rechts stuendliches Balkendiagramm
        const int leftW = max(110, (w - 24) / 2);
        if (summary_cont) {
            lv_obj_set_size(summary_cont, leftW, max(48, h - 38));
            lv_obj_align(summary_cont, LV_ALIGN_TOP_LEFT, 10, 34);
            const int cw = max(50, (leftW - 4) / 2);
            const int rh = max(28, (h - 40) / 2);
            for (int i = 0; i < 4; i++) {
                const int col = i % 2;
                const int row = i / 2;
                lv_obj_set_width(metric_lbls[i], cw);
                lv_obj_set_pos(metric_lbls[i], col * (cw + 4), row * rh);
                lv_obj_set_width(metric_vals[i], cw);
                lv_obj_set_style_text_font(metric_vals[i], &lv_font_montserrat_14, 0);
                lv_obj_set_pos(metric_vals[i], col * (cw + 4), row * rh + 14);
            }
        }
        if (chart) {
            const int chartW = max(90, w - leftW - 22);
            const int chartH = max(48, h - 38);
            lv_obj_set_size(chart, chartW, chartH);
            lv_obj_align(chart, LV_ALIGN_BOTTOM_RIGHT, -8, -6);
            lv_obj_set_style_pad_left(chart, 28, 0);
            lv_obj_set_style_pad_bottom(chart, 18, 0);
            lv_obj_set_style_pad_right(chart, 4, 0);
            lv_obj_set_style_pad_top(chart, 4, 0);
            lv_chart_set_axis_tick(chart, LV_CHART_AXIS_PRIMARY_X, 3, 0, 4, 1, true, 18);
            lv_chart_set_axis_tick(chart, LV_CHART_AXIS_PRIMARY_Y, 3, 0, 3, 1, true, 28);
            lv_chart_set_div_line_count(chart, 2, 0);
        }
        if (status_lbl) lv_obj_align(status_lbl, LV_ALIGN_RIGHT_MID, -20, 8);
        return;
    }

    // Large: 4 Kennzahlen oben, Balkendiagramm unten
    if (summary_cont) {
        lv_obj_set_size(summary_cont, max(160, w - 20), 40);
        lv_obj_align(summary_cont, LV_ALIGN_TOP_LEFT, 10, 34);
        const int cw = max(50, (w - 32) / 4);
        for (int i = 0; i < 4; i++) {
            lv_obj_set_width(metric_lbls[i], cw);
            lv_obj_set_pos(metric_lbls[i], i * (cw + 4), 0);
            lv_obj_set_width(metric_vals[i], cw);
            lv_obj_set_style_text_font(metric_vals[i], &lv_font_montserrat_14, 0);
            lv_obj_set_pos(metric_vals[i], i * (cw + 4), 15);
        }
    }

    if (chart) {
        const int chartW = max(120, w - 16);
        const int chartH = max(60, h - 82);
        lv_obj_set_size(chart, chartW, chartH);
        lv_obj_align(chart, LV_ALIGN_BOTTOM_MID, 0, -6);
        lv_obj_set_style_pad_left(chart, 36, 0);
        lv_obj_set_style_pad_bottom(chart, 22, 0);
        lv_obj_set_style_pad_right(chart, 8, 0);
        lv_obj_set_style_pad_top(chart, 6, 0);
        lv_chart_set_axis_tick(chart, LV_CHART_AXIS_PRIMARY_X, 4, 0, 4, 1, true, 20);
        lv_chart_set_axis_tick(chart, LV_CHART_AXIS_PRIMARY_Y, 4, 0, 3, 1, true, 34);
        lv_chart_set_div_line_count(chart, 3, 4);
    }
    if (status_lbl) lv_obj_align(status_lbl, LV_ALIGN_CENTER, 0, 24);
}

void HAEnergyWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    layoutVisuals();
    updateVisuals();
}

void HAEnergyWidget::setAlignments(int i_align, int t_align, int s_align,
                                   int i_margin, int t_margin, int s_margin) {
    HAWidget::setAlignments(i_align, t_align, s_align, i_margin, t_margin, s_margin);
    layoutVisuals();
}

void HAEnergyWidget::setExtraEntities(const std::vector<String>& ents) {
    HAWidget::setExtraEntities(ents);
    prefs_loaded = false;
    stats_loaded = false;
    if (pending_req_id != 0) {
        HaQueryService::Cancel(pending_req_id);
        pending_req_id = 0;
    }
    startLoad();
}

void HAEnergyWidget::updateState(String state) {
    HAWidget::updateState(state);
}

void HAEnergyWidget::refreshFromCache() {
    updateVisuals();
}

void HAEnergyWidget::updateVisuals() {
    if (!container || !lv_obj_is_valid(container)) return;

    const WidgetSizeClass sc = sizeClass();
    if (autarky_lbl) {
        if (stats.hasAutarky) {
            const int pct = (int)lroundf(stats.autarkyPct);
            if (sc == WidgetSizeClass::Compact) {
                lv_label_set_text_fmt(autarky_lbl, "%d%%", pct);
            } else {
                lv_label_set_text_fmt(autarky_lbl, "%s: %d%%", tr(StrId::HaEnergyAutarky), pct);
            }
        } else {
            lv_label_set_text(autarky_lbl, sc == WidgetSizeClass::Compact ? "--%" : (String(tr(StrId::HaEnergyAutarky)) + ": --").c_str());
        }
    }

    const uint32_t colOk    = HaTheme::roleColor(HaColorRole::Ok);
    const uint32_t colAlert = HaTheme::roleColor(HaColorRole::Alert);
    const uint32_t colCool  = HaTheme::roleColor(HaColorRole::Cool);
    const uint32_t colSens  = HaTheme::roleColor(HaColorRole::Sensor);

    if (metric_vals[0]) {
        lv_label_set_text(metric_vals[0], stats_loaded ? formatKwh(stats.totalSolar).c_str() : "--");
        lv_obj_set_style_text_color(metric_vals[0], lv_color_hex(colOk), 0);
    }
    if (metric_vals[1]) {
        lv_label_set_text(metric_vals[1], stats_loaded ? formatKwh(stats.totalGridIn).c_str() : "--");
        lv_obj_set_style_text_color(metric_vals[1], lv_color_hex(colAlert), 0);
    }
    if (metric_vals[2]) {
        lv_label_set_text(metric_vals[2], stats_loaded ? formatKwh(stats.totalGridOut).c_str() : "--");
        lv_obj_set_style_text_color(metric_vals[2], lv_color_hex(colCool), 0);
    }
    if (metric_lbls[3] && metric_vals[3]) {
        if (sources.hasBattery() || stats.totalBatOut > 0.001f || stats.totalBatIn > 0.001f) {
            lv_label_set_text(metric_lbls[3], tr(StrId::HaEnergyBattery));
            lv_label_set_text(metric_vals[3], stats_loaded ? formatKwh(stats.totalBatOut).c_str() : "--");
        } else {
            lv_label_set_text(metric_lbls[3], tr(StrId::HaEnergyHome));
            lv_label_set_text(metric_vals[3], stats_loaded ? formatKwh(stats.totalHome).c_str() : "--");
        }
        lv_obj_set_style_text_color(metric_vals[3], lv_color_hex(colSens), 0);
    }

    if (chart && ser_solar && ser_home) {
        float maxVal = 0.0f;
        for (size_t i = 0; i < TODAY_HOURS; i++) {
            if (i < stats.solarBars.size() && stats.solarBars[i] > maxVal) maxVal = stats.solarBars[i];
            if (i < stats.homeBars.size()  && stats.homeBars[i]  > maxVal) maxVal = stats.homeBars[i];
        }
        if (maxVal < 0.1f) maxVal = 1.0f;
        maxVal *= 1.15f;

        chart_scale = 100.0f;
        while (maxVal * chart_scale > 30000.0f && chart_scale > 0.01f) {
            chart_scale /= 10.0f;
        }

        lv_chart_set_range(chart, LV_CHART_AXIS_PRIMARY_Y, 0, (lv_coord_t)lroundf(maxVal * chart_scale));

        lv_coord_t* ysSol  = lv_chart_get_y_array(chart, ser_solar);
        lv_coord_t* ysHome = lv_chart_get_y_array(chart, ser_home);
        for (size_t i = 0; i < TODAY_HOURS; i++) {
            ysSol[i]  = (stats_loaded && i < stats.solarBars.size()) ? (lv_coord_t)lroundf(stats.solarBars[i] * chart_scale) : 0;
            ysHome[i] = (stats_loaded && i < stats.homeBars.size())  ? (lv_coord_t)lroundf(stats.homeBars[i]  * chart_scale) : 0;
        }
        lv_chart_refresh(chart);
    }

    if (status_lbl) {
        if (sc == WidgetSizeClass::Compact || (stats_loaded && stats.hasData)) {
            lv_obj_add_flag(status_lbl, LV_OBJ_FLAG_HIDDEN);
        } else {
            lv_label_set_text(status_lbl, stats_loaded ? tr(StrId::Unavailable) : tr(StrId::LoadingDots));
            lv_obj_clear_flag(status_lbl, LV_OBJ_FLAG_HIDDEN);
        }
    }
}

void HAEnergyWidget::chart_draw_event_cb(lv_event_t* e) {
    lv_obj_draw_part_dsc_t* dsc = lv_event_get_draw_part_dsc(e);
    HAEnergyWidget* w = (HAEnergyWidget*)lv_event_get_user_data(e);
    if (!dsc || !w) return;

    if (dsc->part == LV_PART_TICKS && dsc->id == LV_CHART_AXIS_PRIMARY_X && dsc->text) {
        const int hour = (dsc->value * 23) / 3;
        snprintf(dsc->text, dsc->text_length, "%02d", hour);
    } else if (dsc->part == LV_PART_TICKS && dsc->id == LV_CHART_AXIS_PRIMARY_Y && dsc->text) {
        const float v = (float)dsc->value / w->chart_scale;
        if (v >= 10.0f) snprintf(dsc->text, dsc->text_length, "%.0f", v);
        else            snprintf(dsc->text, dsc->text_length, "%.1f", v);
    }
}

void HAEnergyWidget::startLoad() {
    if (pending_req_id != 0) return;

    last_attempt_ms = millis();
    if (!HaWebsocketLogic_IsConnected() || time(nullptr) < 1700000000) return;

    if (!prefs_loaded) {
        // Pruefen, ob alle 5 Slots schon manuell gesetzt wurden
        bool allManual = (extra_entities.size() >= 3);
        if (allManual) {
            for (size_t i = 0; i < 3; i++) {
                String t = extra_entities[i];
                t.trim();
                if (t.indexOf('.') <= 0) { allManual = false; break; }
            }
        }
        if (allManual) {
            sources = HaEnergySources{};
            applyManualOverrides(extra_entities, sources);
            prefs_loaded = true;
            requestTodayStats();
        } else {
            requestPrefs();
        }
    } else {
        requestTodayStats();
    }
}

void HAEnergyWidget::requestPrefs() {
    if (pending_req_id != 0) return;
    last_attempt_ms = millis();
    pending_req_id = HaQueryService::FetchEnergyPrefs([this](bool ok, const String& payload) {
        const auto& all = HAWidget::all_active_widgets;
        if (std::find(all.begin(), all.end(), static_cast<HAWidget*>(this)) == all.end()) return;
        pending_req_id = 0;
        if (isMarkedDeleted()) return;

        sources = HaEnergySources{};
        if (ok) {
            parseEnergyPrefsPayload(payload, extra_entities, sources);
        } else {
            applyManualOverrides(extra_entities, sources);
        }

        if (!sources.empty()) {
            prefs_loaded = true;
            requestTodayStats();
        } else {
            stats_loaded = true;
            updateVisuals();
        }
    });
}

void HAEnergyWidget::requestTodayStats() {
    if (pending_req_id != 0) return;

    const std::vector<String> statIds = sources.allStatIds();
    if (statIds.empty()) {
        stats_loaded = true;
        updateVisuals();
        return;
    }

    time_t startTs = 0, endTs = 0;
    String startIso, endIso, haPeriod;
    size_t slotCount = 0;
    if (!buildTimeRange(HaEnergyPeriod::Today, startTs, endTs, startIso, endIso, haPeriod, slotCount)) {
        return;
    }

    last_attempt_ms = millis();
    const HaEnergySources srcCopy = sources;

    pending_req_id = HaQueryService::FetchStatistics(statIds, startIso, endIso, haPeriod,
                                                     [this, srcCopy, startTs, slotCount](bool ok, const String& payload) {
        const auto& all = HAWidget::all_active_widgets;
        if (std::find(all.begin(), all.end(), static_cast<HAWidget*>(this)) == all.end()) return;
        pending_req_id = 0;
        if (isMarkedDeleted()) return;

        if (ok) {
            HaEnergyStatsResult res;
            if (parseStatisticsPayload(payload, srcCopy, HaEnergyPeriod::Today, startTs, slotCount, res)) {
                stats = std::move(res);
                stats_loaded = true;
                last_fetch_ms = millis();
                updateVisuals();
                return;
            }
        }
        if (!stats_loaded) {
            stats_loaded = true;
            updateVisuals();
        }
    });
}

void HAEnergyWidget::tick() {
    if (isMarkedDeleted() || pending_req_id != 0) return;
    const uint32_t nowMs = millis();
    if (!prefs_loaded || !stats_loaded) {
        if ((uint32_t)(nowMs - last_attempt_ms) >= ENERGY_RETRY_MS) {
            startLoad();
        }
    } else if ((uint32_t)(nowMs - last_fetch_ms) >= ENERGY_REFRESH_MS) {
        requestTodayStats();
    }
}

void HAEnergyWidget::onClick() {
    if (!runTapAction()) {
        HaDialogEnergy::show(this);
    }
}
