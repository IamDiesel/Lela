#pragma once
#include "HAWidgetBase.h"

// ==============================================================================
// HATimerWidget - Timer-Kachel mit Sekundentakt-Countdown & Fortschrittsbalken
// ==============================================================================
class HATimerWidget : public HAWidget {
public:
    HATimerWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                  int x, int y, int w, int h,
                  const char* name, const char* mdi_icon,
                  const char* c_on, const char* c_off);

    void updateState(String state) override;
    void onClick() override;
    void tick() override;
    void setSize(int w, int h) override;
    void setAlignments(int i_align, int t_align, int s_align,
                       int i_margin, int t_margin, int s_margin) override;

private:
    lv_obj_t* time_label = nullptr;
    lv_obj_t* bar        = nullptr;
    lv_obj_t* btn_start  = nullptr;
    lv_obj_t* btn_pause  = nullptr;
    lv_obj_t* btn_cancel = nullptr;

    uint32_t m_durationSec    = 0;
    uint32_t m_remainingSec   = 0;
    int64_t  m_finishesEpoch  = 0;
    uint32_t m_anchorMs       = 0;
    uint32_t m_lastDrawnSec   = 0xFFFFFFFFu;
    uint32_t m_lastTickMs     = 0;

    void relayout();
    void renderCountdown(uint32_t remSec);
    uint32_t computeRemainingSec() const;

    static void btn_event_cb(lv_event_t* e);
    static void long_press_cb(lv_event_t* e);
};
