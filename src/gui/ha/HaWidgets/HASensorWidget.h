#pragma once
#include "HAWidgetBase.h"

class HASensorWidget : public HAWidget {
private:
    lv_obj_t* chart = nullptr;
    lv_chart_series_t* ser = nullptr;
    lv_obj_t* state_label = nullptr;
    lv_obj_t* unit_label = nullptr;
    lv_obj_t* look_bar = nullptr;
    lv_obj_t* look_arc = nullptr;

    static const int CHART_POINTS = 50;
    float history[CHART_POINTS];
    time_t timestamps[CHART_POINTS];
    bool is_held[CHART_POINTS];
    bool first_value_received = false;

    float chart_scale = 10.0f;
    lv_timer_t* hold_timer = nullptr;
    float last_value = 0.0f;
    uint32_t last_update_millis = 0;

    static void chart_draw_event_cb(lv_event_t * e);
    static void hold_timer_cb(lv_timer_t * t);

    void addChartValue(float val, bool held);
    void resetHistory();
    void redrawChart();
    void buildUI();
    void destroyVisuals();
    void layoutVisuals();

public:
    HASensorWidget(lv_obj_t* parent, int tab_idx, String type, String entity, int x, int y, int w, int h, const char* name, const char* mdi_icon, const char* c_on, const char* c_off, bool showChart, int chart_w, int chart_h, int chart_x, int chart_y, String c_min, String c_max, uint8_t s_look = 0);
    ~HASensorWidget();

    void updateState(String state) override;
    void onClick() override;
    void setAlignments(int i_align, int t_align, int s_align, int i_margin, int t_margin, int s_margin) override;
    void setSize(int w, int h) override;
    void setChartConfig(bool show, int w_p, int h_p, int x_ofs, int y_ofs, String c_min, String c_max) override;
    void setSensorLook(uint8_t look) override;
};
