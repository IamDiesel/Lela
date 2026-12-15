#pragma once
#include "HAWidgetBase.h"

class HAValveWidget : public HAWidget {
public:
    HAValveWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                  int x, int y, int w, int h,
                  const char* name, const char* mdi_icon,
                  const char* c_on, const char* c_off);

    void updateState(String state) override;
    void onClick() override;
    void setSize(int w, int h) override;

private:
    lv_obj_t* pos_label = nullptr;
    lv_obj_t* slider    = nullptr;
    lv_obj_t* btn_open  = nullptr;
    lv_obj_t* btn_stop  = nullptr;
    lv_obj_t* btn_close = nullptr;

    bool has_position = false;

    void relayout();
    static void slider_event_cb(lv_event_t* e);
    static void btn_event_cb(lv_event_t* e);
};
