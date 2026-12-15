#pragma once
#include "HAWidgetBase.h"
#include <vector>
#include <time.h>

struct CalendarEventItem {
    uint8_t calIndex = 0;
    uint32_t colorRgb = 0x03A9F4;
    bool allDay = false;
    time_t startTs = 0;
    time_t endTs = 0;
    int startYear = 0;
    int startMonth = 0;
    int startDay = 0;
    int startHour = 0;
    int startMin = 0;
    int endHour = 0;
    int endMin = 0;
    bool hasEndTime = false;
    String summary;
    String location;
    String description;
};

struct CalendarSourceInfo {
    String entityId;
    String displayName;
    uint32_t colorRgb = 0x03A9F4;
};

class HACalendarWidget : public HAWidget {
public:
    static constexpr size_t MAX_CALENDARS = 4;

    HACalendarWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                     int x, int y, int w, int h,
                     const char* name, const char* mdi_icon,
                     const char* c_on, const char* c_off);
    ~HACalendarWidget() override;

    void updateState(String state) override;
    void onClick() override;
    void tick() override;
    void setSize(int w, int h) override;
    void setAlignments(int i_align, int t_align, int s_align,
                       int i_margin, int t_margin, int s_margin) override;
    void setExtraEntities(const std::vector<String>& ents) override;

    const std::vector<CalendarEventItem>& getEvents() const { return merged_events; }
    std::vector<CalendarSourceInfo> getCalendarSources() const;
    bool hasInitialLoad() const { return initial_fetch_done; }

    static String formatEventWhenShort(const CalendarEventItem& ev, time_t todayStartTs);
    static String formatDayHeader(int year, int month, int day, int wday, time_t dayStartTs, time_t todayStartTs);

protected:
    uint32_t sourceVersion() override;

private:
    static constexpr uint32_t CALENDAR_REFRESH_MS = 15UL * 60UL * 1000UL;
    static constexpr uint32_t CALENDAR_RETRY_MS   = 15000UL;

    lv_obj_t* lbl_count = nullptr;
    lv_obj_t* rows_box  = nullptr;
    lv_obj_t* lbl_empty = nullptr;

    std::vector<CalendarEventItem> cal_buckets[MAX_CALENDARS];
    std::vector<CalendarEventItem> merged_events;
    uint32_t pending_reqs[MAX_CALENDARS] = {0, 0, 0, 0};
    uint32_t fetch_generation   = 0;
    uint32_t last_fetch_ms      = 0;
    bool     initial_fetch_done = false;
    bool     was_connected      = false;

    std::vector<String> collectCalendarIds() const;
    uint32_t calendarColor(size_t idx) const;
    void cancelPendingRequests();
    void requestEvents();
    void rebuildMergedEvents();
    void relayout();
    void updateUI();
};
