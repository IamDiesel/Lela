#pragma once
#include "HAWidgetBase.h"

class HALawnMowerWidget : public HAWidget {
public:
    HALawnMowerWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                      int x, int y, int w, int h,
                      const char* name, const char* mdi_icon,
                      const char* c_on, const char* c_off);

    void updateState(String state) override;
    void onClick() override;
    void setSize(int w, int h) override;

private:
    lv_obj_t* status_lbl = nullptr;
    lv_obj_t* btn_mow    = nullptr;
    lv_obj_t* btn_pause  = nullptr;
    lv_obj_t* btn_dock   = nullptr;
    lv_obj_t* lbl_dock   = nullptr;

    void relayout();
    static void btn_event_cb(lv_event_t* e);
};
