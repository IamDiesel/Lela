#pragma once
#include "HAWidgetBase.h"

class HAWaterHeaterWidget : public HAWidget {
public:
    HAWaterHeaterWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                        int x, int y, int w, int h,
                        const char* name, const char* mdi_icon,
                        const char* c_on, const char* c_off);

    void updateState(String state) override;
    void onClick() override;
    void setSize(int w, int h) override;

private:
    lv_obj_t* lbl_current_temp = nullptr;
    lv_obj_t* lbl_target_temp  = nullptr;
    lv_obj_t* lbl_away         = nullptr;
    lv_obj_t* btn_minus        = nullptr;
    lv_obj_t* btn_plus         = nullptr;
    lv_obj_t* btn_mode         = nullptr;
    lv_obj_t* lbl_mode         = nullptr;

    float current_target = 50.0f;

    void relayout();
    static void btn_event_cb(lv_event_t* e);
};
