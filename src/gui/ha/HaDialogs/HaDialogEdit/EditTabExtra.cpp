#include "EditTabExtra.h"
#include "UIHelper.h"
#include "HaDialogEdit.h"
#include "HaWebsocketLogic.h"
#include "LelaRemoteClient.h"

bool EditTabExtra::supports(HaWidgetKind k) {
    return k == HaWidgetKind::Lock || k == HaWidgetKind::Alarm ||
           k == HaWidgetKind::Markdown || k == HaWidgetKind::Calendar ||
           k == HaWidgetKind::HistoryGraph || k == HaWidgetKind::PowerFlow ||
           k == HaWidgetKind::Energy || k == HaWidgetKind::Remote ||
           k == HaWidgetKind::RemotePad;
}

void EditTabExtra::buildUI(lv_obj_t* parent, HAWidget* w, lv_obj_t* keyboard) {
    current_widget = w;
    const HaWidgetKind k = w->getKind();

    if (k == HaWidgetKind::Lock || k == HaWidgetKind::Alarm) {
        const String p = w->getPinCode();
        int sel = 0;
        if (p == "confirm") sel = 1;
        else if (p.length() > 0) sel = 2;

        UIHelper::createLabel(parent, tr(StrId::HaExtraPinMode), &lv_font_montserrat_20, LV_ALIGN_TOP_LEFT, 10, 18);
        dd_pin_mode = UIHelper::createDropdown(parent, 400, 44, LV_ALIGN_TOP_LEFT, 220, 10, tr(StrId::HaExtraPinOpts), sel);

        UIHelper::createLabel(parent, tr(StrId::HaExtraPinCode), &lv_font_montserrat_20, LV_ALIGN_TOP_LEFT, 10, 80);
        ta_pin_code = UIHelper::createTextarea(parent, 250, 44, LV_ALIGN_TOP_LEFT, 220, 72,
                                               (sel == 2) ? p.c_str() : "", "1234", true);
        HaDialogEdit::bindKeyboard(ta_pin_code, LV_KEYBOARD_MODE_NUMBER);
        return;
    }

    if (k == HaWidgetKind::Markdown) {
        UIHelper::createLabel(parent, tr(StrId::HaExtraMarkdown), &lv_font_montserrat_20, LV_ALIGN_TOP_LEFT, 10, 8);
        ta_md = UIHelper::createTextarea(parent, 780, 320, LV_ALIGN_TOP_LEFT, 10, 40,
                                         w->getMarkdownText().c_str(), "# Titel\n- {{ states('sensor.temp') }}", false);
        HaDialogEdit::bindKeyboard(ta_md, LV_KEYBOARD_MODE_TEXT_LOWER);
        return;
    }

    if (k == HaWidgetKind::RemotePad) {
        String opts;
        const uint8_t cnt = LelaRemote_Count();
        for (uint8_t i = 0; i < cnt; i++) {
            RemoteTargetProfile p = {};
            if (!LelaRemote_GetCopy(i, &p)) continue;
            if (i > 0) opts += "\n";
            opts += String((unsigned)i) + ": " + p.name;
            if (p.host[0]) opts += String(" (") + p.host + ")";
        }
        if (opts.length() == 0) opts = "0: Windows PC";
        const int cur = LelaRemote_ResolveIndex(w->getEntityId());
        UIHelper::createLabel(parent, tr(StrId::HaRemoteTargetRow), &lv_font_montserrat_20, LV_ALIGN_TOP_LEFT, 10, 18);
        dd_remote_target = UIHelper::createDropdown(parent, 520, 48, LV_ALIGN_TOP_LEFT, 170, 10, opts.c_str(), cur);
        return;
    }

    if (k == HaWidgetKind::Remote) {
        String joined;
        const auto& cmds = w->getExtraEntities();
        for (size_t i = 0; i < cmds.size(); i++) {
            if (i > 0) joined += ",";
            joined += cmds[i];
        }
        UIHelper::createLabel(parent, tr(StrId::HaExtraCmds), &lv_font_montserrat_20, LV_ALIGN_TOP_LEFT, 10, 18);
        ta_cmds = UIHelper::createTextarea(parent, 780, 120, LV_ALIGN_TOP_LEFT, 10, 52,
                                           joined.c_str(), "power,up,down,left,right,select,back,home", false);
        HaDialogEdit::bindKeyboard(ta_cmds, LV_KEYBOARD_MODE_TEXT_LOWER);
        return;
    }

    // Multi-Entity Slots (Calendar, HistoryGraph, PowerFlow, Energy)
    const auto& extras = w->getExtraEntities();
    roller_search = lv_roller_create(parent);
    lv_obj_set_size(roller_search, 480, 110);
    lv_obj_set_style_text_font(roller_search, &lv_font_montserrat_16, 0);
    lv_roller_set_visible_row_count(roller_search, 3);
    lv_obj_add_flag(roller_search, LV_OBJ_FLAG_HIDDEN);
    lv_obj_add_event_cb(roller_search, [](lv_event_t* e) {
        EditTabExtra* tab = (EditTabExtra*)lv_event_get_user_data(e);
        if (!tab || !tab->active_slot_ta || !lv_obj_is_valid(tab->active_slot_ta)) return;
        char buf[128];
        lv_roller_get_selected_str(tab->roller_search, buf, sizeof(buf));
        lv_textarea_set_text(tab->active_slot_ta, buf);
        lv_obj_add_flag(tab->roller_search, LV_OBJ_FLAG_HIDDEN);
    }, LV_EVENT_VALUE_CHANGED, this);

    int count = 3;
    const char* labels[6] = {"Slot 1", "Slot 2", "Slot 3", "Slot 4", "Slot 5", "Slot 6"};
    if (k == HaWidgetKind::PowerFlow) {
        count = 6;
        labels[0] = "Solar / PV:";
        labels[1] = "Netz / Grid:";
        labels[2] = "Akku:";
        labels[3] = "Haus:";
        labels[4] = "Extra 1:";
        labels[5] = "Extra 2:";
    } else if (k == HaWidgetKind::Energy) {
        count = 5;
        labels[0] = "Solar:";
        labels[1] = "Netzbezug:";
        labels[2] = "Einspeisung:";
        labels[3] = "Akku Laden:";
        labels[4] = "Akku Entl.:";
    } else {
        count = 3;
        labels[0] = "Extra 1:";
        labels[1] = "Extra 2:";
        labels[2] = "Extra 3:";
    }

    int cy = 6;
    if (k == HaWidgetKind::HistoryGraph) {
        int selH = 1;
        if (w->getHistoryHours() <= 6) selH = 0;
        else if (w->getHistoryHours() >= 168) selH = 2;
        UIHelper::createLabel(parent, tr(StrId::HaExtraHistoryPeriod), &lv_font_montserrat_20, LV_ALIGN_TOP_LEFT, 10, cy + 8);
        dd_hist_period = UIHelper::createDropdown(parent, 260, 42, LV_ALIGN_TOP_LEFT, 170, cy, tr(StrId::HaExtraHistoryOpts), selH);
        cy += 54;
    } else if (k == HaWidgetKind::Energy) {
        UIHelper::createLabel(parent, tr(StrId::HaExtraEnergyHint), &lv_font_montserrat_14, LV_ALIGN_TOP_LEFT, 10, cy, 0xAAAAAA);
        cy += 26;
    }

    for (int i = 0; i < count; i++) {
        UIHelper::createLabel(parent, labels[i], &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 10, cy + 10);
        const char* initVal = (i < (int)extras.size()) ? extras[i].c_str() : "";
        ta_slots[i] = UIHelper::createTextarea(parent, 560, 40, LV_ALIGN_TOP_LEFT, 170, cy, initVal, "sensor.xyz", true);
        HaDialogEdit::bindKeyboard(ta_slots[i], LV_KEYBOARD_MODE_TEXT_LOWER);
        lv_obj_add_event_cb(ta_slots[i], [](lv_event_t* e) {
            lv_event_code_t code = lv_event_get_code(e);
            lv_obj_t* ta = lv_event_get_target(e);
            EditTabExtra* tab = (EditTabExtra*)lv_event_get_user_data(e);
            if (!tab) return;
            if (code == LV_EVENT_FOCUSED) {
                tab->active_slot_ta = ta;
                HaWebsocketLogic_RequestEntityCatalog();
            } else if (code == LV_EVENT_VALUE_CHANGED) {
                UIHelper::showEntitySuggestions(tab->roller_search, ta, String(lv_textarea_get_text(ta)));
            }
        }, LV_EVENT_ALL, this);
        cy += 48;
    }
}

void EditTabExtra::saveConfig(HAWidget* w) {
    if (!w) return;
    const HaWidgetKind k = w->getKind();

    if (k == HaWidgetKind::Lock || k == HaWidgetKind::Alarm) {
        if (dd_pin_mode && lv_obj_is_valid(dd_pin_mode)) {
            int sel = lv_dropdown_get_selected(dd_pin_mode);
            if (sel == 0) w->setPinCode("");
            else if (sel == 1) w->setPinCode("confirm");
            else if (ta_pin_code && lv_obj_is_valid(ta_pin_code)) {
                String p = String(lv_textarea_get_text(ta_pin_code));
                p.trim();
                w->setPinCode(p);
            }
        }
        return;
    }

    if (k == HaWidgetKind::Markdown) {
        if (ta_md && lv_obj_is_valid(ta_md)) {
            w->setMarkdownText(String(lv_textarea_get_text(ta_md)));
        }
        return;
    }

    if (k == HaWidgetKind::RemotePad) {
        if (dd_remote_target && lv_obj_is_valid(dd_remote_target)) {
            w->setEntityId(String((unsigned)lv_dropdown_get_selected(dd_remote_target)));
        }
        return;
    }

    if (k == HaWidgetKind::Remote) {
        std::vector<String> cmds;
        if (ta_cmds && lv_obj_is_valid(ta_cmds)) {
            String raw = String(lv_textarea_get_text(ta_cmds));
            int start = 0;
            while (start < (int)raw.length()) {
                int end = raw.indexOf(',', start);
                if (end == -1) end = raw.length();
                String item = raw.substring(start, end);
                item.trim();
                if (item.length() > 0) cmds.push_back(item);
                start = end + 1;
            }
        }
        w->setExtraEntities(cmds);
        return;
    }

    if (k == HaWidgetKind::HistoryGraph && dd_hist_period && lv_obj_is_valid(dd_hist_period)) {
        int sel = lv_dropdown_get_selected(dd_hist_period);
        w->setHistoryHours(sel == 0 ? 6 : (sel == 2 ? 168 : 24));
    }

    std::vector<String> slots;
    int lastNonEmpty = -1;
    for (int i = 0; i < 6; i++) {
        String s;
        if (ta_slots[i] && lv_obj_is_valid(ta_slots[i])) {
            s = String(lv_textarea_get_text(ta_slots[i]));
            s.trim();
        }
        slots.push_back(s);
        if (s.length() > 0) lastNonEmpty = i;
    }
    if (k != HaWidgetKind::PowerFlow && k != HaWidgetKind::Energy) {
        // Kompakte Liste fuer Calendar / HistoryGraph
        std::vector<String> compact;
        for (const auto& s : slots) if (s.length() > 0) compact.push_back(s);
        w->setExtraEntities(compact);
    } else {
        slots.resize((size_t)(lastNonEmpty + 1));
        w->setExtraEntities(slots);
    }
}
