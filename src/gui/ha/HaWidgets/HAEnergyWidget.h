#pragma once
#include "HAWidgetBase.h"
#include "HaPsramAllocator.h"
#include <vector>

enum class HaEnergyPeriod : uint8_t {
    Today = 0,
    Week,
    Month,
    Year
};

struct HaEnergySources {
    std::vector<String> solarIds;
    std::vector<String> gridInIds;
    std::vector<String> gridOutIds;
    std::vector<String> batteryInIds;   // Laden (stat_energy_to)
    std::vector<String> batteryOutIds;  // Entladen (stat_energy_from)

    bool empty() const {
        return solarIds.empty() && gridInIds.empty() && gridOutIds.empty() &&
               batteryInIds.empty() && batteryOutIds.empty();
    }
    bool hasBattery() const {
        return !batteryInIds.empty() || !batteryOutIds.empty();
    }
    std::vector<String> allStatIds() const;
};

struct HaEnergyStatsResult {
    std::vector<float, HaPsramStdAllocator<float>> solarBars;
    std::vector<float, HaPsramStdAllocator<float>> homeBars;
    std::vector<float, HaPsramStdAllocator<float>> gridInBars;
    float totalSolar   = 0.0f;
    float totalGridIn  = 0.0f;
    float totalGridOut = 0.0f;
    float totalBatIn   = 0.0f;
    float totalBatOut  = 0.0f;
    float totalHome    = 0.0f;
    float autarkyPct   = 0.0f;
    bool  hasAutarky   = false;
    bool  hasData      = false;
    time_t startTs     = 0;
    size_t slotCount   = 0;
};

class HAEnergyWidget : public HAWidget {
public:
    static constexpr size_t TODAY_HOURS = 24;

    HAEnergyWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                   int x, int y, int w, int h,
                   const char* name, const char* mdi_icon,
                   const char* c_on, const char* c_off);
    ~HAEnergyWidget() override;

    void updateState(String state) override;
    void refreshFromCache() override;
    void tick() override;
    void onClick() override;
    void setSize(int w, int h) override;
    void setAlignments(int i_align, int t_align, int s_align,
                       int i_margin, int t_margin, int s_margin) override;
    void setExtraEntities(const std::vector<String>& ents) override;

    const HaEnergySources& resolvedSources() const { return sources; }

    static void applyManualOverrides(const std::vector<String>& manualExtras, HaEnergySources& out);
    static bool parseEnergyPrefsPayload(const String& payload, const std::vector<String>& manualExtras, HaEnergySources& out);
    static bool buildTimeRange(HaEnergyPeriod period, time_t& outStart, time_t& outEnd,
                               String& outStartIso, String& outEndIso,
                               String& outHaPeriod, size_t& outSlotCount);
    static bool parseStatisticsPayload(const String& payload, const HaEnergySources& sources,
                                       HaEnergyPeriod period, time_t startTs, size_t slotCount,
                                       HaEnergyStatsResult& out);
    static String formatKwh(float kwh);

private:
    lv_obj_t* autarky_badge = nullptr;
    lv_obj_t* autarky_lbl   = nullptr;
    lv_obj_t* summary_cont  = nullptr;
    lv_obj_t* metric_lbls[4] = {nullptr, nullptr, nullptr, nullptr};
    lv_obj_t* metric_vals[4] = {nullptr, nullptr, nullptr, nullptr};
    lv_obj_t* chart         = nullptr;
    lv_chart_series_t* ser_solar = nullptr;
    lv_chart_series_t* ser_home  = nullptr;
    lv_obj_t* status_lbl    = nullptr;

    HaEnergySources     sources;
    HaEnergyStatsResult stats;
    float chart_scale = 100.0f;

    bool     prefs_loaded    = false;
    bool     stats_loaded    = false;
    uint32_t pending_req_id  = 0;
    uint32_t last_attempt_ms = 0;
    uint32_t last_fetch_ms   = 0;

    void destroyVisuals();
    void buildUI();
    void layoutVisuals();
    void updateVisuals();
    void startLoad();
    void requestPrefs();
    void requestTodayStats();

    static void chart_draw_event_cb(lv_event_t* e);
};
