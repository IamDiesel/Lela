#pragma once
#include "HAWidgetBase.h"
#include <vector>

// ==============================================================================
// HATodoWidget - Aufgabenlisten-Kachel (todo.*) mit Live-Abfrage & Abhaken
// ==============================================================================
class HATodoWidget : public HAWidget {
public:
    struct TodoEntry {
        String summary;
        String uid;
    };

    HATodoWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                 int x, int y, int w, int h,
                 const char* name, const char* mdi_icon,
                 const char* c_on, const char* c_off);
    ~HATodoWidget() override;

    void updateState(String state) override;
    void onClick() override;
    void tick() override;
    void setSize(int w, int h) override;
    void setAlignments(int i_align, int t_align, int s_align,
                       int i_margin, int t_margin, int s_margin) override;

    void triggerRefresh(uint32_t delayMs = 0);

private:
    static constexpr int MAX_ROWS = 4;

    lv_obj_t* badge_box = nullptr;
    lv_obj_t* badge_lbl = nullptr;
    lv_obj_t* empty_lbl = nullptr;
    lv_obj_t* row_btns[MAX_ROWS] = {nullptr, nullptr, nullptr, nullptr};
    lv_obj_t* row_lbls[MAX_ROWS] = {nullptr, nullptr, nullptr, nullptr};

    std::vector<TodoEntry> m_items;
    uint32_t m_reqId           = 0;
    uint32_t m_lastFetchMs     = 0;
    uint32_t m_pendingReloadAt = 0;
    bool     m_loaded          = false;

    void relayout();
    void renderItems();
    void fetchItems();
    static void row_click_cb(lv_event_t* e);
};
