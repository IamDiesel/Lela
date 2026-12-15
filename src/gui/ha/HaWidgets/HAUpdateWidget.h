#pragma once
#include "HAWidgetBase.h"

class HAUpdateWidget : public HAWidget {
public:
    HAUpdateWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                   int x, int y, int w, int h,
                   const char* name, const char* mdi_icon,
                   const char* c_on, const char* c_off);

    void updateState(String state) override;
    void onClick() override;
    void setSize(int w, int h) override;

private:
    lv_obj_t* status_lbl = nullptr;
    lv_obj_t* prog_bar   = nullptr;

    void relayout();
};
