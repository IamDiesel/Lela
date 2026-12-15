#include "HaDialogWeather.h"
#include "HaQueryService.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "UiSound.h"
#include "UIHelper.h"
#include "ViewHomeAssistant.h"
#include "I18n.h"
#include "MdiMapper.h"
#include <math.h>

lv_obj_t* HaDialogWeather::overlay             = nullptr;
lv_obj_t* HaDialogWeather::panel               = nullptr;
lv_obj_t* HaDialogWeather::lbl_header_badge    = nullptr;
lv_obj_t* HaDialogWeather::icon_disc           = nullptr;
lv_obj_t* HaDialogWeather::icon_lbl            = nullptr;
lv_obj_t* HaDialogWeather::lbl_temp            = nullptr;
lv_obj_t* HaDialogWeather::lbl_cond            = nullptr;
lv_obj_t* HaDialogWeather::btn_daily           = nullptr;
lv_obj_t* HaDialogWeather::btn_hourly          = nullptr;
lv_obj_t* HaDialogWeather::forecast_list       = nullptr;
lv_obj_t* HaDialogWeather::lbl_forecast_status = nullptr;

String HaDialogWeather::current_entity = "";
uint32_t HaDialogWeather::accent_rgb   = 0x03A9F4;
HaDialogWeather::ForecastMode HaDialogWeather::active_mode = HaDialogWeather::ForecastMode::Daily;
uint32_t HaDialogWeather::req_id       = 0;

namespace {

void addMetricCard(lv_obj_t* grid, const char* title, const String& value, lv_coord_t cardW) {
    lv_obj_t* card = lv_obj_create(grid);
    lv_obj_set_size(card, cardW, 74);
    lv_obj_set_style_bg_color(card, HaTheme::control(), 0);
    lv_obj_set_style_border_width(card, 0, 0);
    lv_obj_set_style_radius(card, 12, 0);
    lv_obj_set_style_pad_hor(card, 12, 0);
    lv_obj_set_style_pad_ver(card, 10, 0);
    lv_obj_clear_flag(card, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* lblT = lv_label_create(card);
    lv_obj_set_style_text_font(lblT, &lv_font_montserrat_12, 0);
    lv_obj_set_style_text_color(lblT, UiTheme::c().muted, 0);
    lv_label_set_long_mode(lblT, LV_LABEL_LONG_DOT);
    lv_obj_set_width(lblT, cardW - 24);
    lv_label_set_text(lblT, title ? title : "");
    lv_obj_align(lblT, LV_ALIGN_TOP_LEFT, 0, 0);

    lv_obj_t* lblV = lv_label_create(card);
    lv_obj_set_style_text_font(lblV, &lv_font_montserrat_20, 0);
    lv_obj_set_style_text_color(lblV, UiTheme::c().text, 0);
    lv_label_set_long_mode(lblV, LV_LABEL_LONG_DOT);
    lv_obj_set_width(lblV, cardW - 24);
    lv_label_set_text(lblV, value.c_str());
    lv_obj_align(lblV, LV_ALIGN_BOTTOM_LEFT, 0, 0);
}

} // namespace

bool HaDialogWeather::isActive() {
    return overlay != nullptr;
}

void HaDialogWeather::clearPointers() {
    if (req_id != 0) {
        HaQueryService::Cancel(req_id);
        req_id = 0;
    }
    overlay             = nullptr;
    panel               = nullptr;
    lbl_header_badge    = nullptr;
    icon_disc           = nullptr;
    icon_lbl            = nullptr;
    lbl_temp            = nullptr;
    lbl_cond            = nullptr;
    btn_daily           = nullptr;
    btn_hourly          = nullptr;
    forecast_list       = nullptr;
    lbl_forecast_status = nullptr;
}

void HaDialogWeather::overlay_delete_cb(lv_event_t* e) {
    if (overlay == lv_event_get_target(e)) {
        clearPointers();
    }
}

void HaDialogWeather::hide() {
    if (overlay) {
        lv_obj_t* o = overlay;
        clearPointers();
        lv_obj_del_async(o);
    }
}

void HaDialogWeather::close_event_cb(lv_event_t* e) {
    UiSound_Click();
    hide();
}

void HaDialogWeather::updateModeButtons() {
    if (btn_daily)  UIHelper::stylePillButton(btn_daily, accent_rgb, active_mode == ForecastMode::Daily);
    if (btn_hourly) UIHelper::stylePillButton(btn_hourly, accent_rgb, active_mode == ForecastMode::Hourly);
}

void HaDialogWeather::mode_btn_cb(lv_event_t* e) {
    lv_obj_t* target = lv_event_get_target(e);
    const ForecastMode next = (target == btn_hourly) ? ForecastMode::Hourly : ForecastMode::Daily;
    if (next == active_mode && req_id == 0) return;
    UiSound_Click();
    active_mode = next;
    updateModeButtons();
    requestForecast(active_mode);
}

void HaDialogWeather::renderForecastList(const std::vector<WeatherForecastEntry>& entries, bool hourly) {
    if (!forecast_list || !lv_obj_is_valid(forecast_list)) return;
    lv_obj_clean(forecast_list);

    if (entries.empty()) {
        lv_obj_t* emptyLbl = lv_label_create(forecast_list);
        lv_obj_set_style_text_font(emptyLbl, &lv_font_montserrat_16, 0);
        lv_obj_set_style_text_color(emptyLbl, UiTheme::c().muted, 0);
        lv_label_set_text(emptyLbl, tr(StrId::Unknown));
        return;
    }

    String tUnit = HaWebsocketLogic_GetAttrString(current_entity, "temperature_unit", "°C");
    if (tUnit.length() == 0) tUnit = "°C";

    const size_t limit = entries.size() < 16 ? entries.size() : 16;
    for (size_t i = 0; i < limit; ++i) {
        const WeatherForecastEntry& f = entries[i];

        lv_obj_t* row = lv_obj_create(forecast_list);
        lv_obj_set_width(row, LV_PCT(100));
        lv_obj_set_height(row, 68);
        lv_obj_set_style_bg_color(row, HaTheme::control(), 0);
        lv_obj_set_style_border_width(row, 0, 0);
        lv_obj_set_style_radius(row, 12, 0);
        lv_obj_set_style_pad_hor(row, 14, 0);
        lv_obj_set_style_pad_ver(row, 4, 0);
        lv_obj_clear_flag(row, LV_OBJ_FLAG_SCROLLABLE);

        // Zeit / Wochentag
        lv_obj_t* lblWhen = lv_label_create(row);
        lv_obj_set_style_text_font(lblWhen, &lv_font_montserrat_16, 0);
        lv_obj_set_style_text_color(lblWhen, UiTheme::c().text, 0);
        String whenTxt = hourly ? HAWeatherWidget::formatHourMin(f.datetime)
                                : (HAWeatherWidget::formatWeekdayShort(f.datetime) + " " + HAWeatherWidget::formatDayMonth(f.datetime));
        lv_label_set_text(lblWhen, whenTxt.c_str());
        lv_obj_align(lblWhen, LV_ALIGN_LEFT_MID, 0, 0);

        // Wetter-Icon
        lv_obj_t* lblIco = lv_label_create(row);
        lv_obj_set_style_text_font(lblIco, &lela_icons, 0);
        const uint32_t roleCol = HaTheme::roleColor(HAWeatherWidget::conditionRole(f.condition));
        lv_obj_set_style_text_color(lblIco, lv_color_hex(roleCol), 0);
        lv_label_set_text(lblIco, HAWeatherWidget::conditionIcon(f.condition).c_str());
        lv_obj_align(lblIco, LV_ALIGN_LEFT_MID, 132, 0);

        // Regenwahrscheinlichkeit & Condition-Kurztext
        lv_obj_t* lblCond = lv_label_create(row);
        lv_obj_set_style_text_font(lblCond, &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(lblCond, UiTheme::c().muted, 0);
        lv_label_set_long_mode(lblCond, LV_LABEL_LONG_DOT);
        lv_obj_set_width(lblCond, 150);
        String subTxt = HAWeatherWidget::conditionText(f.condition);
        if (!isnan(f.precipProb) && f.precipProb > 0.0f) {
            char pBuf[16];
            snprintf(pBuf, sizeof(pBuf), " (%d%%)", (int)lroundf(f.precipProb));
            subTxt += pBuf;
        }
        lv_label_set_text(lblCond, subTxt.c_str());
        lv_obj_align(lblCond, LV_ALIGN_LEFT_MID, 192, 0);

        // Temperatur (Max/Min oder aktuell)
        lv_obj_t* lblT = lv_label_create(row);
        lv_obj_set_style_text_font(lblT, &lv_font_montserrat_20, 0);
        lv_obj_set_style_text_color(lblT, UiTheme::c().text, 0);
        lv_obj_set_style_text_align(lblT, LV_TEXT_ALIGN_RIGHT, 0);
        char tBuf[32];
        if (!hourly && !isnan(f.temperature) && !isnan(f.templow)) {
            snprintf(tBuf, sizeof(tBuf), "%.0f° / %.0f°", f.temperature, f.templow);
        } else if (!isnan(f.temperature)) {
            snprintf(tBuf, sizeof(tBuf), "%.1f%s", f.temperature, tUnit.c_str());
        } else {
            snprintf(tBuf, sizeof(tBuf), "--%s", tUnit.c_str());
        }
        lv_label_set_text(lblT, tBuf);
        lv_obj_align(lblT, LV_ALIGN_RIGHT_MID, 0, 0);
    }
}

void HaDialogWeather::requestForecast(ForecastMode mode) {
    if (req_id != 0) {
        HaQueryService::Cancel(req_id);
        req_id = 0;
    }
    if (!forecast_list || !lv_obj_is_valid(forecast_list)) return;

    lv_obj_clean(forecast_list);
    lbl_forecast_status = lv_label_create(forecast_list);
    lv_obj_set_style_text_font(lbl_forecast_status, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(lbl_forecast_status, UiTheme::c().muted, 0);
    lv_label_set_text(lbl_forecast_status, tr(StrId::LoadingDots));

    const String typeStr = (mode == ForecastMode::Hourly) ? "hourly" : "daily";
    const String eid = current_entity;
    const bool hourly = (mode == ForecastMode::Hourly);

    req_id = HaQueryService::FetchWeatherForecast(
        current_entity, typeStr,
        [eid, hourly](bool ok, const String& payload) {
            req_id = 0;
            if (!overlay || !forecast_list || !lv_obj_is_valid(forecast_list)) return;

            std::vector<WeatherForecastEntry> parsed;
            if (ok && HAWeatherWidget::parseForecastPayload(payload, eid, parsed) && !parsed.empty()) {
                renderForecastList(parsed, hourly);
                return;
            }
            if (!hourly) {
                const String legacy = HaWebsocketLogic_GetWeatherForecastJson(eid);
                if (HAWeatherWidget::parseLegacyForecastJson(legacy, parsed) && !parsed.empty()) {
                    renderForecastList(parsed, false);
                    return;
                }
            }
            renderForecastList({}, hourly);
        }
    );

    if (req_id == 0) {
        // Offline / nicht verbunden -> Legacy-Fallback fuer Daily versuchen
        if (!hourly) {
            std::vector<WeatherForecastEntry> legacyEntries;
            if (HAWeatherWidget::parseLegacyForecastJson(HaWebsocketLogic_GetWeatherForecastJson(eid), legacyEntries) &&
                !legacyEntries.empty()) {
                renderForecastList(legacyEntries, false);
                return;
            }
        }
        renderForecastList({}, hourly);
    }
}

void HaDialogWeather::show(HAWidget* w) {
    if (!w || overlay != nullptr) return;
    if (!ViewHomeAssistant::screen) return;

    UiSound_Click();
    current_entity = w->getEntityId();
    active_mode = ForecastMode::Daily;

    const String state = HaWebsocketLogic_GetState(current_entity);
    const HaColorRole role = HAWeatherWidget::conditionRole(state);
    accent_rgb = HaTheme::roleColor(role);

    overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 190, &overlay, true, true);
    lv_obj_add_event_cb(overlay, overlay_delete_cb, LV_EVENT_DELETE, nullptr);

    panel = lv_obj_create(overlay);
    lv_obj_set_size(panel, 960, 600);
    lv_obj_center(panel);
    UIHelper::themePanel(panel);
    lv_obj_set_style_pad_all(panel, 0, 0);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_GESTURE_BUBBLE | LV_OBJ_FLAG_SCROLLABLE);

    String title = w->getName();
    if (title.length() == 0) title = HaWebsocketLogic_GetEntityName(current_entity);
    const String condTxt = HAWeatherWidget::conditionText(state);
    UIHelper::createDialogHeader(panel, title.c_str(), condTxt.c_str(), close_event_cb, nullptr, &lbl_header_badge);

    // --- Linke Spalte: Aktuelles Wetter Hero + Messwert-Raster ---
    lv_obj_t* leftCol = lv_obj_create(panel);
    lv_obj_set_size(leftCol, 410, 520);
    lv_obj_set_pos(leftCol, 18, 64);
    lv_obj_set_style_bg_opa(leftCol, 0, 0);
    lv_obj_set_style_border_width(leftCol, 0, 0);
    lv_obj_set_style_pad_all(leftCol, 0, 0);
    lv_obj_clear_flag(leftCol, LV_OBJ_FLAG_SCROLLABLE);

    // Hero-Karte
    lv_obj_t* hero = lv_obj_create(leftCol);
    lv_obj_set_size(hero, 410, 146);
    lv_obj_set_pos(hero, 0, 0);
    lv_obj_set_style_bg_color(hero, HaTheme::cardOn(accent_rgb), 0);
    lv_obj_set_style_border_color(hero, HaTheme::cardBorderOn(accent_rgb), 0);
    lv_obj_set_style_border_width(hero, 1, 0);
    lv_obj_set_style_radius(hero, 16, 0);
    lv_obj_set_style_pad_all(hero, 16, 0);
    lv_obj_clear_flag(hero, LV_OBJ_FLAG_SCROLLABLE);

    icon_disc = lv_obj_create(hero);
    lv_obj_set_size(icon_disc, 84, 84);
    lv_obj_align(icon_disc, LV_ALIGN_LEFT_MID, 4, 0);
    lv_obj_set_style_radius(icon_disc, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(icon_disc, HaTheme::iconDiscBg(accent_rgb, true), 0);
    lv_obj_set_style_border_width(icon_disc, 0, 0);
    lv_obj_clear_flag(icon_disc, LV_OBJ_FLAG_SCROLLABLE);

    icon_lbl = lv_label_create(icon_disc);
    lv_obj_set_style_text_font(icon_lbl, &lela_icons, 0);
    lv_obj_set_style_text_color(icon_lbl, lv_color_hex(accent_rgb), 0);
    lv_label_set_text(icon_lbl, HAWeatherWidget::conditionIcon(state).c_str());
    lv_obj_center(icon_lbl);

    String tUnit = HaWebsocketLogic_GetAttrString(current_entity, "temperature_unit", "°C");
    if (tUnit.length() == 0) tUnit = "°C";
    const float curTemp = HaWebsocketLogic_GetAttrFloat(current_entity, "temperature", NAN);

    lbl_temp = lv_label_create(hero);
    lv_obj_set_style_text_font(lbl_temp, &lv_font_montserrat_48, 0);
    lv_obj_set_style_text_color(lbl_temp, UiTheme::c().text, 0);
    if (!isnan(curTemp)) {
        char tBuf[24];
        snprintf(tBuf, sizeof(tBuf), "%.1f%s", curTemp, tUnit.c_str());
        lv_label_set_text(lbl_temp, tBuf);
    } else {
        lv_label_set_text(lbl_temp, (String("--") + tUnit).c_str());
    }
    lv_obj_align(lbl_temp, LV_ALIGN_TOP_LEFT, 108, 12);

    lbl_cond = lv_label_create(hero);
    lv_obj_set_style_text_font(lbl_cond, &lv_font_montserrat_20, 0);
    lv_obj_set_style_text_color(lbl_cond, UiTheme::c().muted, 0);
    lv_label_set_long_mode(lbl_cond, LV_LABEL_LONG_DOT);
    lv_obj_set_width(lbl_cond, 260);
    lv_label_set_text(lbl_cond, condTxt.c_str());
    lv_obj_align(lbl_cond, LV_ALIGN_BOTTOM_LEFT, 108, -12);

    // Messwert-Raster (2 Spalten)
    lv_obj_t* grid = lv_obj_create(leftCol);
    lv_obj_set_size(grid, 410, 362);
    lv_obj_set_pos(grid, 0, 158);
    lv_obj_set_style_bg_opa(grid, 0, 0);
    lv_obj_set_style_border_width(grid, 0, 0);
    lv_obj_set_style_pad_all(grid, 0, 0);
    lv_obj_set_style_pad_row(grid, 10, 0);
    lv_obj_set_style_pad_column(grid, 10, 0);
    lv_obj_set_flex_flow(grid, LV_FLEX_FLOW_ROW_WRAP);
    lv_obj_set_scroll_dir(grid, LV_DIR_VER);

    const lv_coord_t cardW = 198;
    char valBuf[48];
    int cardCount = 0;

    const float apparent = HaWebsocketLogic_GetAttrFloat(current_entity, "apparent_temperature", NAN);
    if (!isnan(apparent)) {
        snprintf(valBuf, sizeof(valBuf), "%.1f %s", apparent, tUnit.c_str());
        addMetricCard(grid, tr(StrId::HaWeatherFeelsLike), valBuf, cardW);
        cardCount++;
    }

    const float humidity = HaWebsocketLogic_GetAttrFloat(current_entity, "humidity", NAN);
    if (!isnan(humidity)) {
        snprintf(valBuf, sizeof(valBuf), "%.0f %%", humidity);
        addMetricCard(grid, tr(StrId::HaWeatherHumidity), valBuf, cardW);
        cardCount++;
    }

    const float windSpd = HaWebsocketLogic_GetAttrFloat(current_entity, "wind_speed", NAN);
    if (!isnan(windSpd)) {
        String wUnit = HaWebsocketLogic_GetAttrString(current_entity, "wind_speed_unit", "km/h");
        if (wUnit.length() == 0) wUnit = "km/h";
        const float bearingDeg = HaWebsocketLogic_GetAttrFloat(current_entity, "wind_bearing", NAN);
        String dirTxt = HAWeatherWidget::windBearingText(bearingDeg);
        if (dirTxt.length() == 0) {
            dirTxt = HaWebsocketLogic_GetAttrString(current_entity, "wind_bearing", "");
        }
        if (dirTxt.length() > 0) {
            snprintf(valBuf, sizeof(valBuf), "%.1f %s %s", windSpd, wUnit.c_str(), dirTxt.c_str());
        } else {
            snprintf(valBuf, sizeof(valBuf), "%.1f %s", windSpd, wUnit.c_str());
        }
        addMetricCard(grid, tr(StrId::HaWeatherWind), valBuf, cardW);
        cardCount++;
    }

    const float pressure = HaWebsocketLogic_GetAttrFloat(current_entity, "pressure", NAN);
    if (!isnan(pressure)) {
        String pUnit = HaWebsocketLogic_GetAttrString(current_entity, "pressure_unit", "hPa");
        if (pUnit.length() == 0) pUnit = "hPa";
        snprintf(valBuf, sizeof(valBuf), "%.0f %s", pressure, pUnit.c_str());
        addMetricCard(grid, tr(StrId::HaWeatherPressure), valBuf, cardW);
        cardCount++;
    }

    const float uv = HaWebsocketLogic_GetAttrFloat(current_entity, "uv_index", NAN);
    if (!isnan(uv)) {
        snprintf(valBuf, sizeof(valBuf), "%.1f", uv);
        addMetricCard(grid, tr(StrId::HaWeatherUv), valBuf, cardW);
        cardCount++;
    }

    const float vis = HaWebsocketLogic_GetAttrFloat(current_entity, "visibility", NAN);
    if (!isnan(vis)) {
        String vUnit = HaWebsocketLogic_GetAttrString(current_entity, "visibility_unit", "km");
        if (vUnit.length() == 0) vUnit = "km";
        snprintf(valBuf, sizeof(valBuf), "%.1f %s", vis, vUnit.c_str());
        addMetricCard(grid, tr(StrId::HaWeatherVisibility), valBuf, cardW);
        cardCount++;
    }

    const float dew = HaWebsocketLogic_GetAttrFloat(current_entity, "dew_point", NAN);
    if (!isnan(dew)) {
        snprintf(valBuf, sizeof(valBuf), "%.1f %s", dew, tUnit.c_str());
        const char* dewTitle = (I18n_GetLang() == Lang::De) ? "Taupunkt" : "Dew point";
        addMetricCard(grid, dewTitle, valBuf, cardW);
        cardCount++;
    }

    if (cardCount == 0) {
        lv_obj_t* noAttr = lv_label_create(grid);
        lv_obj_set_style_text_font(noAttr, &lv_font_montserrat_16, 0);
        lv_obj_set_style_text_color(noAttr, UiTheme::c().muted, 0);
        lv_label_set_text(noAttr, tr(StrId::None));
    }

    // --- Rechte Spalte: Daily/Hourly-Umschalter + Vorhersage-Liste ---
    lv_obj_t* rightCol = lv_obj_create(panel);
    lv_obj_set_size(rightCol, 502, 520);
    lv_obj_set_pos(rightCol, 440, 64);
    lv_obj_set_style_bg_opa(rightCol, 0, 0);
    lv_obj_set_style_border_width(rightCol, 0, 0);
    lv_obj_set_style_pad_all(rightCol, 0, 0);
    lv_obj_clear_flag(rightCol, LV_OBJ_FLAG_SCROLLABLE);

    btn_daily = lv_btn_create(rightCol);
    lv_obj_set_size(btn_daily, 150, 40);
    lv_obj_set_pos(btn_daily, 0, 0);
    lv_obj_add_event_cb(btn_daily, mode_btn_cb, LV_EVENT_CLICKED, nullptr);
    lv_obj_t* ld = lv_label_create(btn_daily);
    lv_obj_set_style_text_font(ld, &lv_font_montserrat_16, 0);
    lv_label_set_text(ld, tr(StrId::HaWeatherDaily));
    lv_obj_center(ld);

    btn_hourly = lv_btn_create(rightCol);
    lv_obj_set_size(btn_hourly, 150, 40);
    lv_obj_set_pos(btn_hourly, 162, 0);
    lv_obj_add_event_cb(btn_hourly, mode_btn_cb, LV_EVENT_CLICKED, nullptr);
    lv_obj_t* lh = lv_label_create(btn_hourly);
    lv_obj_set_style_text_font(lh, &lv_font_montserrat_16, 0);
    lv_label_set_text(lh, tr(StrId::HaWeatherHourly));
    lv_obj_center(lh);

    updateModeButtons();

    forecast_list = lv_obj_create(rightCol);
    lv_obj_set_size(forecast_list, 502, 466);
    lv_obj_set_pos(forecast_list, 0, 52);
    lv_obj_set_style_bg_color(forecast_list, UiTheme::c().bg, 0);
    lv_obj_set_style_border_width(forecast_list, 0, 0);
    lv_obj_set_style_radius(forecast_list, 14, 0);
    lv_obj_set_style_pad_all(forecast_list, 10, 0);
    lv_obj_set_style_pad_row(forecast_list, 8, 0);
    lv_obj_set_flex_flow(forecast_list, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_scroll_dir(forecast_list, LV_DIR_VER);

    // Sofort mit bereits geladenen Widget-Tagesdaten fuellen (wenn vorhanden) und live nachziehen
    if (w->getKind() == HaWidgetKind::Weather) {
        const auto& cached = static_cast<HAWeatherWidget*>(w)->getDailyForecast();
        if (!cached.empty()) {
            renderForecastList(cached, false);
            return;
        }
    }
    requestForecast(ForecastMode::Daily);
}
