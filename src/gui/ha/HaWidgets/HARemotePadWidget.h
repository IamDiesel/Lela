#pragma once
#include "HAWidgetBase.h"

// ==============================================================================
// HARemotePadWidget - HA-Kachel fuer Touchmaus, Air-Mouse & TV/PC-Fernbedienung
// ==============================================================================
class HARemotePadWidget : public HAWidget {
private:
    lv_obj_t* status_dot  = nullptr;
    lv_obj_t* btn_play    = nullptr;
    lv_obj_t* btn_full    = nullptr;
    lv_obj_t* mini_pad    = nullptr;

    bool      m_down = false;
    bool      m_moved = false;
    uint32_t  m_downMs = 0;
    lv_point_t m_startPt = {0, 0};
    lv_point_t m_lastPt  = {0, 0};
    float     m_accX = 0.0f;
    float     m_accY = 0.0f;
    uint32_t  m_lastSendMs = 0;

    int targetIdx() const;
    void relayout();

public:
    HARemotePadWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                      int x, int y, int w, int h,
                      const char* name, const char* mdi_icon,
                      const char* c_on, const char* c_off);

    void setSize(int w, int h) override;
    void updateState(String state) override;
    void refreshFromCache() override { updateState(""); }
    void onClick() override;
    void onEditModeChanged(bool editMode) override;
};
