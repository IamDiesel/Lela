#pragma once
#include "HAWidgetBase.h"

class HAHumidifierWidget : public HAWidget {
public:
    HAHumidifierWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                       int x, int y, int w, int h,
                       const char* name, const char* mdi_icon,
                       const char* c_on, const char* c_off);

    void updateState(String state) override;
    void onClick() override;
    void onIconClick() override;
    void setSize(int w, int h) override;

private:
    lv_obj_t* lbl_target  = nullptr;
    lv_obj_t* lbl_current = nullptr;
    lv_obj_t* btn_minus   = nullptr;
    lv_obj_t* btn_plus    = nullptr;

    int target_hum = 50;

    void relayout();
    static void btn_event_cb(lv_event_t* e);
};
