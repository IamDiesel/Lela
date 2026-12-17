#pragma once
#include <lvgl.h>
#include "GameStorage.h"

class ViewLuaGame {
public:
    static void setTarget(const GameEntry& entry);
    static lv_obj_t* build();
    static void onExit();
    static void waitIdle();
};
