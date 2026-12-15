#pragma once
#include "HAWidgetBase.h"
#include "HaPsramAllocator.h"
#include <vector>

struct HistorySeriesResult {
    String entity_id;
    String label;
    String unit;
    std::vector<float, HaPsramStdAllocator<float>> buckets;
    float min_val = NAN;
    float avg_val = NAN;
    float max_val = NAN;
    float last_val = NAN;
    bool has_stats = false;
};

class HAHistoryGraphWidget : public HAWidget {
public:
    static constexpr size_t MAX_SERIES = 4;
    static constexpr size_t BUCKET_COUNT = 48;

    HAHistoryGraphWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                         int x, int y, int w, int h,
                         const char* name, const char* mdi_icon,
                         const char* c_on, const char* c_off);
    ~HAHistoryGraphWidget() override;

    void updateState(String state) override;
    void refreshFromCache() override;
    void tick() override;
    void onClick() override;
    void setSize(int w, int h) override;
    void setAlignments(int i_align, int t_align, int s_align,
                       int i_margin, int t_margin, int s_margin) override;
    void setExtraEntities(const std::vector<String>& ents) override;
    void setHistoryHours(int h) override;

    std::vector<String> collectEntities() const;
    int effectiveHours() const;

    static uint32_t seriesColor(size_t index);
    static bool parseHistoryPayload(const String& payload,
                                    const std::vector<String>& entities,
                                    time_t startTs, time_t endTs,
                                    size_t bucketCount,
                                    std::vector<HistorySeriesResult>& out);
    static String formatValue(float val, const String& unit);

protected:
    uint32_t sourceVersion() override;

private:
    struct LegendSlot {
        lv_obj_t* row = nullptr;
        lv_obj_t* dot = nullptr;
        lv_obj_t* lbl = nullptr;
    };

    lv_obj_t* period_badge = nullptr;
    lv_obj_t* legend_cont = nullptr;
    lv_obj_t* chart = nullptr;
    lv_obj_t* status_lbl = nullptr;
    LegendSlot legend_slots[MAX_SERIES];
    lv_chart_series_t* lv_series[MAX_SERIES] = {nullptr, nullptr, nullptr, nullptr};

    std::vector<HistorySeriesResult> series_data;
    time_t data_start_ts = 0;
    time_t data_end_ts = 0;
    float chart_scale = 10.0f;

    uint32_t pending_req_id = 0;
    uint32_t last_fetch_ms = 0;
    uint32_t last_attempt_ms = 0;
    bool has_loaded = false;

    void destroyVisuals();
    void buildUI();
    void layoutVisuals();
    void updateLegend();
    void redrawChart();
    void requestHistory();

    static void chart_draw_event_cb(lv_event_t* e);
};
