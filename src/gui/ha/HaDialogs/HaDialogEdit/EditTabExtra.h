#pragma once
#include "IEditTab.h"
#include "HAWidgets.h"
#include "I18n.h"
#include <vector>

class EditTabExtra : public IEditTab {
private:
    HAWidget* current_widget = nullptr;
    lv_obj_t* dd_pin_mode = nullptr;
    lv_obj_t* ta_pin_code = nullptr;
    lv_obj_t* ta_md = nullptr;
    lv_obj_t* dd_hist_period = nullptr;
    lv_obj_t* dd_remote_target = nullptr;
    lv_obj_t* ta_cmds = nullptr;
    lv_obj_t* ta_slots[6] = {nullptr};
    lv_obj_t* roller_search = nullptr;
    lv_obj_t* active_slot_ta = nullptr;

public:
    static bool supports(HaWidgetKind k);
    const char* getName() override { return tr(StrId::HaExtraTabTitle); }
    void buildUI(lv_obj_t* parent, HAWidget* w, lv_obj_t* keyboard) override;
    void saveConfig(HAWidget* w) override;
};
