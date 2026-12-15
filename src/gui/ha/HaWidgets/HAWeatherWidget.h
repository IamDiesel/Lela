#pragma once
#include "HAWidgetBase.h"
#include <vector>

struct WeatherForecastEntry {
    String datetime;
    String condition;
    float  temperature = NAN;
    float  templow     = NAN;
    float  precipProb  = NAN;
    float  precip      = NAN;
    float  windSpeed   = NAN;
    int    windBearing = -1;
    int    humidity    = -1;
};

class HAWeatherWidget : public HAWidget {
public:
    HAWeatherWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                    int x, int y, int w, int h,
                    const char* name, const char* mdi_icon,
                    const char* c_on, const char* c_off);
    ~HAWeatherWidget() override;

    void updateState(String state) override;
    void onClick() override;
    void tick() override;
    void setSize(int w, int h) override;
    void setAlignments(int i_align, int t_align, int s_align,
                       int i_margin, int t_margin, int s_margin) override;

    // --- Verifizierte Wetter-Helfer (alle 15 HA-Conditions) ---
    static String      conditionText(const String& cond);
    static String      conditionIcon(const String& cond);
    static HaColorRole conditionRole(const String& cond);
    static String      windBearingText(float deg);
    static String      formatWeekdayShort(const String& isoDatetime);
    static String      formatDayMonth(const String& isoDatetime);
    static String      formatHourMin(const String& isoDatetime);

    // Parst Antwort von HaQueryService::FetchWeatherForecast oder Legacy-Attribut-JSON
    static bool parseForecastPayload(const String& payload, const String& entityId,
                                     std::vector<WeatherForecastEntry>& out);
    static bool parseLegacyForecastJson(const String& jsonArrStr,
                                        std::vector<WeatherForecastEntry>& out);

    const std::vector<WeatherForecastEntry>& getDailyForecast() const { return daily_forecast; }

private:
    static constexpr uint32_t FORECAST_REFRESH_MS = 20UL * 60UL * 1000UL;
    static constexpr uint32_t FORECAST_RETRY_MS   = 15000UL;

    lv_obj_t* lbl_temp     = nullptr;
    lv_obj_t* lbl_cond     = nullptr;
    lv_obj_t* lbl_meta     = nullptr;
    lv_obj_t* forecast_row = nullptr;
    lv_obj_t* day_cols[3]  = {nullptr, nullptr, nullptr};
    lv_obj_t* day_lbls[3]  = {nullptr, nullptr, nullptr};
    lv_obj_t* day_icons[3] = {nullptr, nullptr, nullptr};
    lv_obj_t* day_temps[3] = {nullptr, nullptr, nullptr};

    std::vector<WeatherForecastEntry> daily_forecast;
    uint32_t forecast_req_id       = 0;
    uint32_t last_forecast_fetch_ms = 0;
    bool     initial_fetch_done    = false;
    bool     was_connected         = false;

    void buildForecastRow();
    void relayout();
    void updateForecastUI();
    void requestDailyForecast();
    void loadLegacyFallbackIfEmpty();
};
