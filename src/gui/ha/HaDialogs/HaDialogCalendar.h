#pragma once
#include "HACalendarWidget.h"

class HaDialogCalendar {
public:
    static void show(HAWidget* w);
    static void hide();
    static bool isActive();

private:
    static lv_obj_t* overlay;
    static lv_obj_t* panel;

    static void clearPointers();
    static void overlay_delete_cb(lv_event_t* e);
    static void close_event_cb(lv_event_t* e);
};
