#pragma once
#include <lvgl.h>

class ViewGameLauncher {
public:
    static lv_obj_t* build();
    static void onExit();
};
