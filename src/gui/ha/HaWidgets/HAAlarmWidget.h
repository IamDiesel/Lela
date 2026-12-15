#pragma once
#include "HAWidgetBase.h"

// ==============================================================================
// HAAlarmWidget - Alarmanlagen-Kachel (disarmed/armed_*/arming/pending/triggered)
// ==============================================================================
class HAAlarmWidget : public HAWidget {
public:
    HAAlarmWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                  int x, int y, int w, int h,
                  const char* name, const char* mdi_icon,
                  const char* c_on, const char* c_off);

    void updateState(String state) override;
    void onClick() override;
    void setSize(int w, int h) override;
    void setAlignments(int i_align, int t_align, int s_align,
                       int i_margin, int t_margin, int s_margin) override;

private:
    void relayout();
};
