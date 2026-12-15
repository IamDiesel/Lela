#pragma once
#include "HAWeatherWidget.h"

class HaDialogWeather {
public:
    static void show(HAWidget* w);
    static void hide();
    static bool isActive();

private:
    enum class ForecastMode : uint8_t {
        Daily = 0,
        Hourly = 1
    };

    static lv_obj_t* overlay;
    static lv_obj_t* panel;
    static lv_obj_t* lbl_header_badge;
    static lv_obj_t* icon_disc;
    static lv_obj_t* icon_lbl;
    static lv_obj_t* lbl_temp;
    static lv_obj_t* lbl_cond;
    static lv_obj_t* btn_daily;
    static lv_obj_t* btn_hourly;
    static lv_obj_t* forecast_list;
    static lv_obj_t* lbl_forecast_status;

    static String       current_entity;
    static uint32_t     accent_rgb;
    static ForecastMode active_mode;
    static uint32_t     req_id;

    static void clearPointers();
    static void overlay_delete_cb(lv_event_t* e);
    static void close_event_cb(lv_event_t* e);
    static void mode_btn_cb(lv_event_t* e);

    static void updateModeButtons();
    static void requestForecast(ForecastMode mode);
    static void renderForecastList(const std::vector<WeatherForecastEntry>& entries, bool hourly);
};
