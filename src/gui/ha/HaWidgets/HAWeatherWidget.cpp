#include "HAWeatherWidget.h"
#include "HaDialogWeather.h"
#include "HaQueryService.h"
#include "HaPsramAllocator.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "I18n.h"
#include "MdiMapper.h"
#include <ArduinoJson.h>
#include <math.h>
#include <time.h>

namespace {

int64_t daysFromCivil(int y, int m, int d) {
    y -= (m <= 2) ? 1 : 0;
    const int era = (y >= 0 ? y : y - 399) / 400;
    const unsigned yoe = (unsigned)(y - era * 400);
    const unsigned doy = (153U * (unsigned)(m + (m > 2 ? -3 : 9)) + 2U) / 5U + (unsigned)d - 1U;
    const unsigned doe = yoe * 365U + yoe / 4U - yoe / 100U + doy;
    return (int64_t)era * 146097LL + (int64_t)doe - 719468LL;
}

bool parseIsoToLocalTm(const String& iso, struct tm& outTm, bool& hasTime) {
    hasTime = false;
    if (iso.length() < 10) return false;
    int y = 0, mo = 0, d = 0;
    if (sscanf(iso.c_str(), "%d-%d-%d", &y, &mo, &d) != 3) return false;
    if (y < 1970 || mo < 1 || mo > 12 || d < 1 || d > 31) return false;

    int hh = 12, mm = 0, ss = 0;
    const int tPos = iso.indexOf('T');
    const int spPos = (tPos >= 0) ? tPos : iso.indexOf(' ');
    if (spPos >= 0 && (int)iso.length() >= spPos + 6) {
        if (sscanf(iso.c_str() + spPos + 1, "%d:%d:%d", &hh, &mm, &ss) >= 2) {
            hasTime = true;
        }
    }

    if (!hasTime) {
        memset(&outTm, 0, sizeof(outTm));
        outTm.tm_year = y - 1900;
        outTm.tm_mon  = mo - 1;
        outTm.tm_mday = d;
        outTm.tm_hour = 12;
        outTm.tm_isdst = -1;
        mktime(&outTm);
        return true;
    }

    // Zeitzonen-Suffix hinter der Zeit suchen (Z, +HH:MM, -HH:MM)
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
        const int64_t days = daysFromCivil(y, mo, d);
        const time_t utcTs = (time_t)(days * 86400LL + (int64_t)hh * 3600LL + (int64_t)mm * 60LL + (int64_t)ss - (int64_t)tzOffsetSec);
        localtime_r(&utcTs, &outTm);
    } else {
        memset(&outTm, 0, sizeof(outTm));
        outTm.tm_year = y - 1900;
        outTm.tm_mon  = mo - 1;
        outTm.tm_mday = d;
        outTm.tm_hour = hh;
        outTm.tm_min  = mm;
        outTm.tm_sec  = ss;
        outTm.tm_isdst = -1;
        mktime(&outTm);
    }
    return true;
}

void parseForecastArray(JsonArrayConst arr, std::vector<WeatherForecastEntry>& out) {
    out.clear();
    if (arr.isNull()) return;
    out.reserve(arr.size() < 24 ? arr.size() : 24);
    for (JsonObjectConst item : arr) {
        WeatherForecastEntry e;
        e.datetime    = String(item["datetime"] | "");
        e.condition   = String(item["condition"] | "");
        e.temperature = item["temperature"].is<float>() ? item["temperature"].as<float>() : NAN;
        e.templow     = item["templow"].is<float>() ? item["templow"].as<float>() : NAN;
        e.precipProb  = item["precipitation_probability"].is<float>() ? item["precipitation_probability"].as<float>() : NAN;
        e.precip      = item["precipitation"].is<float>() ? item["precipitation"].as<float>() : NAN;
        e.windSpeed   = item["wind_speed"].is<float>() ? item["wind_speed"].as<float>() : NAN;
        e.windBearing = item["wind_bearing"].is<float>() ? (int)lroundf(item["wind_bearing"].as<float>()) : -1;
        e.humidity    = item["humidity"].is<float>() ? (int)lroundf(item["humidity"].as<float>()) : -1;
        out.push_back(std::move(e));
        if (out.size() >= 24) break;
    }
}

} // namespace

String HAWeatherWidget::conditionText(const String& cond) {
    String c = cond;
    c.trim();
    c.toLowerCase();
    if (c == "clear-night")     return tr(StrId::HaWeatherClearNight);
    if (c == "cloudy")          return tr(StrId::HaWeatherCloudy);
    if (c == "exceptional")     return tr(StrId::HaWeatherExceptional);
    if (c == "fog")             return tr(StrId::HaWeatherFog);
    if (c == "hail")            return tr(StrId::HaWeatherHail);
    if (c == "lightning")       return tr(StrId::HaWeatherLightning);
    if (c == "lightning-rainy") return tr(StrId::HaWeatherLightning);
    if (c == "partlycloudy")    return tr(StrId::HaWeatherPartlyCloudy);
    if (c == "pouring")         return tr(StrId::HaWeatherPouring);
    if (c == "rainy")           return tr(StrId::HaWeatherRainy);
    if (c == "snowy")           return tr(StrId::HaWeatherSnowy);
    if (c == "snowy-rainy")     return tr(StrId::HaWeatherSnowyRainy);
    if (c == "sunny")           return tr(StrId::HaWeatherSunny);
    if (c == "windy")           return tr(StrId::HaWeatherWindy);
    if (c == "windy-variant")   return tr(StrId::HaWeatherWindy);
    if (c == "unavailable")     return tr(StrId::Unavailable);
    if (c == "unknown" || c.length() == 0) return tr(StrId::Unknown);
    return cond;
}

String HAWeatherWidget::conditionIcon(const String& cond) {
    String c = cond;
    c.trim();
    c.toLowerCase();
    if (c == "clear-night")     return getSafeIcon("mdi:weather-night");
    if (c == "cloudy")          return getSafeIcon("mdi:weather-cloudy");
    if (c == "exceptional")     return getSafeIcon("mdi:alert");
    if (c == "fog")             return getSafeIcon("mdi:weather-fog");
    if (c == "hail")            return getSafeIcon("mdi:weather-hail");
    if (c == "lightning")       return getSafeIcon("mdi:weather-lightning");
    if (c == "lightning-rainy") return getSafeIcon("mdi:weather-lightning-rainy");
    if (c == "partlycloudy")    return getSafeIcon("mdi:weather-partly-cloudy");
    if (c == "pouring")         return getSafeIcon("mdi:weather-pouring");
    if (c == "rainy")           return getSafeIcon("mdi:weather-rainy");
    if (c == "snowy")           return getSafeIcon("mdi:weather-snowy");
    if (c == "snowy-rainy")     return getSafeIcon("mdi:weather-snowy-rainy");
    if (c == "sunny")           return getSafeIcon("mdi:weather-sunny");
    if (c == "windy")           return getSafeIcon("mdi:weather-windy");
    if (c == "windy-variant")   return getSafeIcon("mdi:weather-windy");
    return getSafeIcon("mdi:weather-partly-cloudy");
}

HaColorRole HAWeatherWidget::conditionRole(const String& cond) {
    String c = cond;
    c.trim();
    c.toLowerCase();
    if (c == "sunny" || c == "partlycloudy")
        return HaColorRole::Light;
    if (c == "exceptional" || c == "lightning" || c == "lightning-rainy")
        return HaColorRole::Alert;
    if (c == "rainy" || c == "pouring" || c == "snowy" || c == "snowy-rainy" || c == "hail" || c == "clear-night")
        return HaColorRole::Cool;
    if (c == "windy" || c == "windy-variant")
        return HaColorRole::Sensor;
    return HaColorRole::Neutral;
}

String HAWeatherWidget::windBearingText(float deg) {
    if (isnan(deg)) return "";
    float d = fmodf(deg, 360.0f);
    if (d < 0.0f) d += 360.0f;
    const int idx = ((int)floorf((d + 22.5f) / 45.0f)) & 7;
    static const char* DIRS_DE[8] = {"N", "NO", "O", "SO", "S", "SW", "W", "NW"};
    static const char* DIRS_EN[8] = {"N", "NE", "E", "SE", "S", "SW", "W", "NW"};
    return (I18n_GetLang() == Lang::De) ? String(DIRS_DE[idx]) : String(DIRS_EN[idx]);
}

String HAWeatherWidget::formatWeekdayShort(const String& isoDatetime) {
    struct tm t;
    bool hasTime = false;
    if (!parseIsoToLocalTm(isoDatetime, t, hasTime)) {
        return isoDatetime.length() >= 10 ? isoDatetime.substring(5, 10) : isoDatetime;
    }
    static const char* DAYS_DE[7] = {"So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"};
    static const char* DAYS_EN[7] = {"Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"};
    const int wday = (t.tm_wday >= 0 && t.tm_wday < 7) ? t.tm_wday : 0;
    return (I18n_GetLang() == Lang::De) ? String(DAYS_DE[wday]) : String(DAYS_EN[wday]);
}

String HAWeatherWidget::formatDayMonth(const String& isoDatetime) {
    struct tm t;
    bool hasTime = false;
    if (!parseIsoToLocalTm(isoDatetime, t, hasTime)) return "";
    char buf[16];
    snprintf(buf, sizeof(buf), "%02d.%02d.", t.tm_mday, t.tm_mon + 1);
    return String(buf);
}

String HAWeatherWidget::formatHourMin(const String& isoDatetime) {
    struct tm t;
    bool hasTime = false;
    if (!parseIsoToLocalTm(isoDatetime, t, hasTime) || !hasTime) {
        return formatWeekdayShort(isoDatetime);
    }
    char buf[16];
    snprintf(buf, sizeof(buf), "%02d:%02d", t.tm_hour, t.tm_min);
    return String(buf);
}

bool HAWeatherWidget::parseForecastPayload(const String& payload, const String& entityId,
                                           std::vector<WeatherForecastEntry>& out) {
    if (payload.length() == 0) return false;
    JsonDocument doc(HaPsramAlloc());
    if (deserializeJson(doc, payload) != DeserializationError::Ok) return false;

    JsonArrayConst arr = doc["result"]["response"][entityId]["forecast"].as<JsonArrayConst>();
    if (arr.isNull()) {
        JsonObjectConst resp = doc["result"]["response"].as<JsonObjectConst>();
        if (!resp.isNull()) {
            for (JsonPairConst kv : resp) {
                arr = kv.value()["forecast"].as<JsonArrayConst>();
                if (!arr.isNull()) break;
            }
        }
    }
    if (arr.isNull()) {
        arr = doc["result"][entityId]["forecast"].as<JsonArrayConst>();
    }
    if (arr.isNull()) {
        arr = doc["result"]["forecast"].as<JsonArrayConst>();
    }
    if (arr.isNull()) return false;

    parseForecastArray(arr, out);
    return true;
}

bool HAWeatherWidget::parseLegacyForecastJson(const String& jsonArrStr,
                                              std::vector<WeatherForecastEntry>& out) {
    if (jsonArrStr.length() < 2) return false;
    JsonDocument doc(HaPsramAlloc());
    if (deserializeJson(doc, jsonArrStr) != DeserializationError::Ok) return false;
    JsonArrayConst arr = doc.as<JsonArrayConst>();
    if (arr.isNull()) return false;
    parseForecastArray(arr, out);
    return !out.empty();
}

HAWeatherWidget::HAWeatherWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                                 int x, int y, int w, int h,
                                 const char* name, const char* mdi,
                                 const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi, c_on, c_off) {

    if (icon_label) {
        lv_label_set_text(icon_label, conditionIcon("partlycloudy").c_str());
    }

    lbl_temp = lv_label_create(container);
    lv_obj_set_style_text_font(lbl_temp, &lv_font_montserrat_28, 0);
    lv_obj_set_style_text_color(lbl_temp, UiTheme::c().text, 0);
    lv_label_set_long_mode(lbl_temp, LV_LABEL_LONG_CLIP);
    lv_obj_set_style_text_align(lbl_temp, LV_TEXT_ALIGN_RIGHT, 0);
    lv_label_set_text(lbl_temp, "--°C");

    lbl_cond = lv_label_create(container);
    lv_obj_set_style_text_font(lbl_cond, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(lbl_cond, UiTheme::c().text, 0);
    lv_label_set_long_mode(lbl_cond, LV_LABEL_LONG_DOT);
    lv_label_set_text(lbl_cond, tr(StrId::Unknown));

    lbl_meta = lv_label_create(container);
    lv_obj_set_style_text_font(lbl_meta, &lv_font_montserrat_12, 0);
    lv_obj_set_style_text_color(lbl_meta, UiTheme::c().muted, 0);
    lv_label_set_long_mode(lbl_meta, LV_LABEL_LONG_DOT);
    lv_label_set_text(lbl_meta, "");

    buildForecastRow();
    relayout();
    loadLegacyFallbackIfEmpty();
    updateState("unknown");
}

HAWeatherWidget::~HAWeatherWidget() {
    if (forecast_req_id != 0) {
        HaQueryService::Cancel(forecast_req_id);
        forecast_req_id = 0;
    }
}

void HAWeatherWidget::buildForecastRow() {
    forecast_row = lv_obj_create(container);
    lv_obj_set_style_bg_opa(forecast_row, 0, 0);
    lv_obj_set_style_border_width(forecast_row, 0, 0);
    lv_obj_set_style_pad_all(forecast_row, 0, 0);
    lv_obj_set_style_pad_column(forecast_row, 6, 0);
    lv_obj_set_flex_flow(forecast_row, LV_FLEX_FLOW_ROW);
    lv_obj_clear_flag(forecast_row, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(forecast_row, LV_OBJ_FLAG_EVENT_BUBBLE);

    for (int i = 0; i < 3; ++i) {
        lv_obj_t* col = lv_obj_create(forecast_row);
        lv_obj_set_height(col, LV_PCT(100));
        lv_obj_set_flex_grow(col, 1);
        lv_obj_set_style_bg_color(col, HaTheme::control(), 0);
        lv_obj_set_style_bg_opa(col, LV_OPA_70, 0);
        lv_obj_set_style_radius(col, 10, 0);
        lv_obj_set_style_border_width(col, 0, 0);
        lv_obj_set_style_pad_all(col, 2, 0);
        lv_obj_clear_flag(col, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);
        lv_obj_add_flag(col, LV_OBJ_FLAG_EVENT_BUBBLE);

        lv_obj_t* dLbl = lv_label_create(col);
        lv_obj_set_style_text_font(dLbl, &lv_font_montserrat_12, 0);
        lv_obj_set_style_text_color(dLbl, UiTheme::c().muted, 0);
        lv_label_set_text(dLbl, "--");
        lv_obj_align(dLbl, LV_ALIGN_TOP_MID, 0, 2);

        lv_obj_t* dIcon = lv_label_create(col);
        lv_obj_set_style_text_font(dIcon, &lela_icons, 0);
        lv_obj_set_style_text_color(dIcon, UiTheme::c().text, 0);
        lv_label_set_text(dIcon, conditionIcon("partlycloudy").c_str());
        lv_obj_align(dIcon, LV_ALIGN_CENTER, 0, 0);

        lv_obj_t* dTemp = lv_label_create(col);
        lv_obj_set_style_text_font(dTemp, &lv_font_montserrat_12, 0);
        lv_obj_set_style_text_color(dTemp, UiTheme::c().text, 0);
        lv_label_set_text(dTemp, "--°");
        lv_obj_align(dTemp, LV_ALIGN_BOTTOM_MID, 0, -2);

        day_cols[i]  = col;
        day_lbls[i]  = dLbl;
        day_icons[i] = dIcon;
        day_temps[i] = dTemp;
    }
}

void HAWeatherWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
}

void HAWeatherWidget::setAlignments(int i_align, int t_align, int s_align,
                                    int i_margin, int t_margin, int s_margin) {
    HAWidget::setAlignments(i_align, t_align, s_align, i_margin, t_margin, s_margin);
    relayout();
}

void HAWeatherWidget::relayout() {
    if (!container || !lv_obj_is_valid(container)) return;
    const int w = lv_obj_get_width(container);
    const int h = lv_obj_get_height(container);
    const WidgetSizeClass sc = sizeClass();

    setIconVisible(true);
    if (sub_label) lv_obj_add_flag(sub_label, LV_OBJ_FLAG_HIDDEN);

    if (sc == WidgetSizeClass::Compact) {
        if (icon_disc) {
            lv_obj_set_size(icon_disc, 46, 46);
            lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 10, 10);
        }
        if (lbl_temp) {
            lv_obj_set_width(lbl_temp, w - 66);
            lv_obj_set_style_text_align(lbl_temp, LV_TEXT_ALIGN_RIGHT, 0);
            lv_obj_align(lbl_temp, LV_ALIGN_TOP_RIGHT, -10, 15);
        }
        if (lbl_cond) {
            lv_obj_set_width(lbl_cond, w - 20);
            lv_obj_set_style_text_align(lbl_cond, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(lbl_cond, LV_ALIGN_BOTTOM_LEFT, 10, -24);
        }
        if (name_label) {
            lv_obj_clear_flag(name_label, LV_OBJ_FLAG_HIDDEN);
            lv_obj_set_style_text_font(name_label, &lv_font_montserrat_12, 0);
            lv_obj_set_style_text_color(name_label, UiTheme::c().muted, 0);
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_set_width(name_label, w - 20);
            lv_obj_align(name_label, LV_ALIGN_BOTTOM_LEFT, 10, -7);
        }
        if (lbl_meta) lv_obj_add_flag(lbl_meta, LV_OBJ_FLAG_HIDDEN);
        if (forecast_row) lv_obj_add_flag(forecast_row, LV_OBJ_FLAG_HIDDEN);
    } else if (sc == WidgetSizeClass::Wide) {
        if (icon_disc) {
            lv_obj_set_size(icon_disc, 50, 50);
            lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 12, 12);
        }
        if (name_label) {
            lv_obj_clear_flag(name_label, LV_OBJ_FLAG_HIDDEN);
            lv_obj_set_style_text_font(name_label, &lv_font_montserrat_16, 0);
            lv_obj_set_style_text_color(name_label, UiTheme::c().text, 0);
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_set_width(name_label, w - 186);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 72, 12);
        }
        if (lbl_cond) {
            lv_obj_set_width(lbl_cond, w - 186);
            lv_obj_set_style_text_align(lbl_cond, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(lbl_cond, LV_ALIGN_TOP_LEFT, 72, 36);
        }
        if (lbl_temp) {
            lv_obj_set_width(lbl_temp, 110);
            lv_obj_set_style_text_align(lbl_temp, LV_TEXT_ALIGN_RIGHT, 0);
            lv_obj_align(lbl_temp, LV_ALIGN_TOP_RIGHT, -12, 12);
        }
        if (lbl_meta) {
            lv_obj_clear_flag(lbl_meta, LV_OBJ_FLAG_HIDDEN);
            lv_obj_set_width(lbl_meta, w - 24);
            lv_obj_set_style_text_align(lbl_meta, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(lbl_meta, LV_ALIGN_BOTTOM_LEFT, 12, -10);
        }
        if (forecast_row) lv_obj_add_flag(forecast_row, LV_OBJ_FLAG_HIDDEN);
    } else {
        // Large (>= 260 x 170): Kopfzeile + Luftfeuchte/Wind + 3-Tage-Vorhersage unten
        if (icon_disc) {
            lv_obj_set_size(icon_disc, 48, 48);
            lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 12, 10);
        }
        if (name_label) {
            lv_obj_clear_flag(name_label, LV_OBJ_FLAG_HIDDEN);
            lv_obj_set_style_text_font(name_label, &lv_font_montserrat_16, 0);
            lv_obj_set_style_text_color(name_label, UiTheme::c().text, 0);
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_set_width(name_label, w - 186);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 68, 8);
        }
        if (lbl_cond) {
            lv_obj_set_width(lbl_cond, w - 186);
            lv_obj_set_style_text_align(lbl_cond, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(lbl_cond, LV_ALIGN_TOP_LEFT, 68, 28);
        }
        if (lbl_meta) {
            lv_obj_clear_flag(lbl_meta, LV_OBJ_FLAG_HIDDEN);
            lv_obj_set_width(lbl_meta, w - 82);
            lv_obj_set_style_text_align(lbl_meta, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(lbl_meta, LV_ALIGN_TOP_LEFT, 68, 46);
        }
        if (lbl_temp) {
            lv_obj_set_width(lbl_temp, 112);
            lv_obj_set_style_text_align(lbl_temp, LV_TEXT_ALIGN_RIGHT, 0);
            lv_obj_align(lbl_temp, LV_ALIGN_TOP_RIGHT, -12, 10);
        }
        if (forecast_row) {
            lv_obj_clear_flag(forecast_row, LV_OBJ_FLAG_HIDDEN);
            const int rowH = (h - 74 > 78) ? (h - 74) : 78;
            lv_obj_set_size(forecast_row, w - 20, rowH);
            lv_obj_align(forecast_row, LV_ALIGN_BOTTOM_MID, 0, -8);
        }
    }
}

void HAWeatherWidget::updateForecastUI() {
    for (int i = 0; i < 3; ++i) {
        if (!day_cols[i]) continue;
        if (i < (int)daily_forecast.size()) {
            const WeatherForecastEntry& f = daily_forecast[i];
            lv_obj_clear_flag(day_cols[i], LV_OBJ_FLAG_HIDDEN);
            lv_label_set_text(day_lbls[i], formatWeekdayShort(f.datetime).c_str());

            const HaColorRole role = conditionRole(f.condition);
            lv_obj_set_style_text_color(day_icons[i], lv_color_hex(HaTheme::roleColor(role)), 0);
            lv_label_set_text(day_icons[i], conditionIcon(f.condition).c_str());

            char tBuf[24];
            if (!isnan(f.temperature) && !isnan(f.templow)) {
                snprintf(tBuf, sizeof(tBuf), "%.0f/%.0f°", f.temperature, f.templow);
            } else if (!isnan(f.temperature)) {
                snprintf(tBuf, sizeof(tBuf), "%.0f°", f.temperature);
            } else {
                snprintf(tBuf, sizeof(tBuf), "--°");
            }
            lv_label_set_text(day_temps[i], tBuf);
        } else {
            lv_label_set_text(day_lbls[i], "--");
            lv_label_set_text(day_temps[i], "--°");
        }
    }
}

void HAWeatherWidget::loadLegacyFallbackIfEmpty() {
    if (!daily_forecast.empty()) return;
    const String legacy = HaWebsocketLogic_GetWeatherForecastJson(entity_id);
    if (legacy.length() > 2) {
        if (parseLegacyForecastJson(legacy, daily_forecast)) {
            updateForecastUI();
        }
    }
}

void HAWeatherWidget::requestDailyForecast() {
    if (forecast_req_id != 0 || !HaWebsocketLogic_IsConnected()) return;
    if (entity_id.length() == 0) return;

    last_forecast_fetch_ms = millis();
    const String eid = entity_id;
    forecast_req_id = HaQueryService::FetchWeatherForecast(
        entity_id, "daily",
        [this, eid](bool ok, const String& payload) {
            forecast_req_id = 0;
            if (marked_deleted || !container || !lv_obj_is_valid(container)) return;
            std::vector<WeatherForecastEntry> parsed;
            if (ok && parseForecastPayload(payload, eid, parsed) && !parsed.empty()) {
                daily_forecast = std::move(parsed);
                initial_fetch_done = true;
                updateForecastUI();
            } else {
                loadLegacyFallbackIfEmpty();
            }
        }
    );
}

void HAWeatherWidget::tick() {
    const bool connected = HaWebsocketLogic_IsConnected();
    if (!connected) {
        was_connected = false;
        forecast_req_id = 0;
        return;
    }

    if (!was_connected) {
        was_connected = true;
        if (HaWebsocketLogic_IsEntityLive(entity_id)) {
            requestDailyForecast();
            return;
        }
    }

    if (forecast_req_id != 0) return;

    const uint32_t nowMs = millis();
    if (!initial_fetch_done) {
        if (HaWebsocketLogic_IsEntityLive(entity_id) &&
            (last_forecast_fetch_ms == 0 || (nowMs - last_forecast_fetch_ms) >= FORECAST_RETRY_MS)) {
            requestDailyForecast();
        }
    } else if ((nowMs - last_forecast_fetch_ms) >= FORECAST_REFRESH_MS) {
        requestDailyForecast();
    }
}

void HAWeatherWidget::updateState(String state) {
    HAWidget::updateState(state);

    const bool unavail = isStateUnavailable(state);
    const HaColorRole role = conditionRole(state);
    const uint32_t accent = unavail ? roleColorOffOr(HaColorRole::Neutral) : roleColorOnOr(role);

    applyCardStyle(!unavail, accent, unavail);

    if (icon_label) {
        lv_label_set_text(icon_label, conditionIcon(state).c_str());
    }

    // In Compact nutzt name_label gedimmte Farbe; applyCardStyle setzt es auf text -> nachjustieren
    if (name_label && sizeClass() == WidgetSizeClass::Compact) {
        lv_obj_set_style_text_color(name_label, UiTheme::c().muted, 0);
    }

    if (lbl_cond) {
        lv_label_set_text(lbl_cond, conditionText(state).c_str());
        lv_obj_set_style_text_color(lbl_cond, unavail ? UiTheme::c().muted : UiTheme::c().text, 0);
    }

    String tUnit = HaWebsocketLogic_GetAttrString(entity_id, "temperature_unit", "°C");
    if (tUnit.length() == 0) tUnit = "°C";

    const float temp = HaWebsocketLogic_GetAttrFloat(entity_id, "temperature", NAN);
    if (lbl_temp) {
        if (!unavail && !isnan(temp)) {
            char buf[24];
            snprintf(buf, sizeof(buf), "%.1f%s", temp, tUnit.c_str());
            lv_label_set_text(lbl_temp, buf);
            lv_obj_set_style_text_color(lbl_temp, UiTheme::c().text, 0);
        } else {
            lv_label_set_text(lbl_temp, (String("--") + tUnit).c_str());
            lv_obj_set_style_text_color(lbl_temp, UiTheme::c().muted, 0);
        }
    }

    if (lbl_meta) {
        const float hum = HaWebsocketLogic_GetAttrFloat(entity_id, "humidity", NAN);
        const float wind = HaWebsocketLogic_GetAttrFloat(entity_id, "wind_speed", NAN);
        String windUnit = HaWebsocketLogic_GetAttrString(entity_id, "wind_speed_unit", "km/h");
        if (windUnit.length() == 0) windUnit = "km/h";

        String meta;
        if (!unavail && !isnan(hum)) {
            meta += String(tr(StrId::HaWeatherHumidity)) + " " + String((int)lroundf(hum)) + "%";
        }
        if (!unavail && !isnan(wind)) {
            if (meta.length() > 0) meta += "  •  ";
            char wBuf[24];
            snprintf(wBuf, sizeof(wBuf), "%.0f %s", wind, windUnit.c_str());
            meta += String(tr(StrId::HaWeatherWind)) + " " + wBuf;
        }
        lv_label_set_text(lbl_meta, meta.c_str());
    }

    loadLegacyFallbackIfEmpty();

    if (!initial_fetch_done && HaWebsocketLogic_IsEntityLive(entity_id) && forecast_req_id == 0) {
        requestDailyForecast();
    }
}

void HAWeatherWidget::onClick() {
    if (HAWidget::editModeActive) return;
    if (runTapAction()) return;
    HaDialogWeather::show(this);
}
