#include "HaDialogTodo.h"
#include "HATodoWidget.h"
#include "HaPsramAllocator.h"
#include "HaQueryService.h"
#include "HaTheme.h"
#include "HaWebsocketLogic.h"
#include "I18n.h"
#include "SharedData.h"
#include "UIHelper.h"
#include "UiSound.h"
#include "UiTheme.h"
#include "ViewHomeAssistant.h"
#include <ArduinoJson.h>
#include <vector>

namespace {

struct DialogTodoItem {
    String summary;
    String uid;
};

lv_obj_t*  s_overlay     = nullptr;
lv_obj_t*  s_panel       = nullptr;
lv_obj_t*  s_badgeLbl    = nullptr;
lv_obj_t*  s_list        = nullptr;
lv_obj_t*  s_ta          = nullptr;
lv_obj_t*  s_kb          = nullptr;
lv_timer_t* s_reloadTimer = nullptr;

uint32_t s_reqId = 0;
String   s_entityId;
std::vector<DialogTodoItem> s_items;

void clearRefs() {
    if (s_reqId) {
        HaQueryService::Cancel(s_reqId);
        s_reqId = 0;
    }
    if (s_reloadTimer) {
        lv_timer_del(s_reloadTimer);
        s_reloadTimer = nullptr;
    }
    s_overlay  = nullptr;
    s_panel    = nullptr;
    s_badgeLbl = nullptr;
    s_list     = nullptr;
    s_ta       = nullptr;
    s_kb       = nullptr;
    s_entityId = "";
    s_items.clear();
}

void notifyWidgetsRefresh(uint32_t delayMs) {
    for (HAWidget* w : HAWidget::all_active_widgets) {
        if (w && w->getKind() == HaWidgetKind::Todo && w->getEntityId() == s_entityId) {
            static_cast<HATodoWidget*>(w)->triggerRefresh(delayMs);
        }
    }
}

void updateBadge() {
    if (s_badgeLbl && lv_obj_is_valid(s_badgeLbl)) {
        lv_label_set_text_fmt(s_badgeLbl, tr(StrId::HaTodoOpenFmt), (unsigned)s_items.size());
    }
}

void renderList(bool loading = false);
void fetchItems();

void scheduleReload(uint32_t delayMs) {
    if (s_reloadTimer) {
        lv_timer_del(s_reloadTimer);
        s_reloadTimer = nullptr;
    }
    s_reloadTimer = lv_timer_create([](lv_timer_t* t) {
        if (s_reloadTimer == t) {
            lv_timer_del(s_reloadTimer);
            s_reloadTimer = nullptr;
        }
        fetchItems();
    }, delayMs, nullptr);
}

void completeItem(size_t idx) {
    if (idx >= s_items.size() || s_entityId.length() == 0) return;

    const DialogTodoItem it = s_items[idx];
    const String itemKey = (it.uid.length() > 0) ? it.uid : it.summary;

    JsonDocument doc(HaPsramAlloc());
    doc["item"] = itemKey;
    doc["status"] = "completed";
    String payload;
    serializeJson(doc, payload);

    HaWebsocketLogic_CallServiceWithData("todo", "update_item", s_entityId, payload);

    s_items.erase(s_items.begin() + idx);
    updateBadge();
    renderList(false);
    notifyWidgetsRefresh(450);
    scheduleReload(500);
}

void renderList(bool loading) {
    if (!s_list || !lv_obj_is_valid(s_list)) return;
    lv_obj_clean(s_list);

    if (loading && s_items.empty()) {
        lv_obj_t* lbl = lv_label_create(s_list);
        lv_label_set_text(lbl, tr(StrId::HaListLoading));
        lv_obj_set_style_text_font(lbl, &lv_font_montserrat_16, 0);
        lv_obj_set_style_text_color(lbl, UiTheme::c().muted, 0);
        return;
    }

    if (s_items.empty()) {
        lv_obj_t* lbl = lv_label_create(s_list);
        lv_label_set_text(lbl, tr(StrId::HaTodoEmpty));
        lv_obj_set_style_text_font(lbl, &lv_font_montserrat_20, 0);
        lv_obj_set_style_text_color(lbl, UiTheme::c().muted, 0);
        return;
    }

    for (size_t i = 0; i < s_items.size(); i++) {
        lv_obj_t* row = lv_obj_create(s_list);
        lv_obj_set_size(row, lv_pct(100), LV_SIZE_CONTENT);
        lv_obj_set_style_min_height(row, 48, 0);
        lv_obj_set_style_bg_color(row, HaTheme::control(), 0);
        lv_obj_set_style_bg_opa(row, LV_OPA_COVER, 0);
        lv_obj_set_style_border_width(row, 1, 0);
        lv_obj_set_style_border_color(row, HaTheme::cardBorder(), 0);
        lv_obj_set_style_radius(row, 12, 0);
        lv_obj_set_style_pad_hor(row, 14, 0);
        lv_obj_set_style_pad_ver(row, 10, 0);
        lv_obj_clear_flag(row, LV_OBJ_FLAG_SCROLLABLE);

        lv_obj_t* cb = lv_checkbox_create(row);
        lv_checkbox_set_text(cb, s_items[i].summary.c_str());
        UIHelper::themeCheckbox(cb);
        lv_obj_set_style_text_font(cb, &lv_font_montserrat_16, 0);
        lv_obj_set_width(cb, lv_pct(100));
        lv_obj_align(cb, LV_ALIGN_LEFT_MID, 0, 0);
        UiSound_AttachClick(cb);

        lv_obj_add_event_cb(cb, [](lv_event_t* e) {
            lv_obj_t* target = lv_event_get_target(e);
            if (!lv_obj_has_state(target, LV_STATE_CHECKED)) return;
            const size_t idx = (size_t)(intptr_t)lv_event_get_user_data(e);
            completeItem(idx);
        }, LV_EVENT_VALUE_CHANGED, (void*)(intptr_t)i);
    }
}

void fetchItems() {
    if (!s_overlay || s_entityId.length() == 0) return;
    if (s_reqId) {
        HaQueryService::Cancel(s_reqId);
        s_reqId = 0;
    }
    if (!HaWebsocketLogic_IsConnected()) return;

    const String ent = s_entityId;
    s_reqId = HaQueryService::FetchTodoItems(ent, "needs_action", [ent](bool ok, const String& payload) {
        s_reqId = 0;
        if (!s_overlay || s_entityId != ent || !ok) return;

        JsonDocument doc(HaPsramAlloc());
        if (deserializeJson(doc, payload)) return;

        JsonArrayConst arr = doc["result"]["response"][ent]["items"].as<JsonArrayConst>();
        s_items.clear();
        if (!arr.isNull()) {
            for (JsonObjectConst it : arr) {
                DialogTodoItem d;
                d.summary = it["summary"] | "";
                d.uid     = it["uid"] | "";
                if (d.summary.length() > 0) {
                    s_items.push_back(std::move(d));
                }
            }
        }
        updateBadge();
        renderList(false);
    });
}

void hideKeyboard() {
    if (s_kb && lv_obj_is_valid(s_kb)) {
        lv_obj_add_flag(s_kb, LV_OBJ_FLAG_HIDDEN);
    }
    if (s_panel && lv_obj_is_valid(s_panel)) {
        lv_obj_center(s_panel);
    }
}

void showKeyboard() {
    if (s_panel && lv_obj_is_valid(s_panel)) {
        lv_obj_align(s_panel, LV_ALIGN_TOP_MID, 0, 14);
    }
    if (s_kb && lv_obj_is_valid(s_kb)) {
        lv_obj_clear_flag(s_kb, LV_OBJ_FLAG_HIDDEN);
        lv_obj_move_foreground(s_kb);
    }
}

void addNewItem() {
    if (!s_ta || !lv_obj_is_valid(s_ta) || s_entityId.length() == 0) return;
    String text = lv_textarea_get_text(s_ta);
    text.trim();
    if (text.length() == 0) return;

    JsonDocument doc(HaPsramAlloc());
    doc["item"] = text;
    String payload;
    serializeJson(doc, payload);

    HaWebsocketLogic_CallServiceWithData("todo", "add_item", s_entityId, payload);
    lv_textarea_set_text(s_ta, "");

    DialogTodoItem added;
    added.summary = text;
    s_items.push_back(std::move(added));
    updateBadge();
    renderList(false);

    notifyWidgetsRefresh(450);
    scheduleReload(500);
}

} // namespace

bool HaDialogTodo::isActive() {
    return s_overlay != nullptr;
}

void HaDialogTodo::hide() {
    if (s_overlay && lv_obj_is_valid(s_overlay)) {
        lv_obj_del_async(s_overlay);
    }
    clearRefs();
}

void HaDialogTodo::show(HAWidget* w) {
    if (!w || s_overlay != nullptr || !ViewHomeAssistant::screen) return;
    playToneI2S(800, 80, true);

    s_entityId = w->getEntityId();
    s_items.clear();

    s_overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 190, &s_overlay, true, true);
    lv_obj_add_event_cb(s_overlay, [](lv_event_t* e) {
        if (s_overlay == lv_event_get_target(e)) clearRefs();
    }, LV_EVENT_DELETE, nullptr);

    s_panel = lv_obj_create(s_overlay);
    lv_obj_set_size(s_panel, 760, 560);
    lv_obj_center(s_panel);
    UIHelper::themePanel(s_panel);
    lv_obj_add_flag(s_panel, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(s_panel, LV_OBJ_FLAG_SCROLLABLE);

    char badgeBuf[32];
    snprintf(badgeBuf, sizeof(badgeBuf), tr(StrId::HaTodoOpenFmt), 0u);
    const String title = w->getName();
    UIHelper::createDialogHeader(s_panel, title.c_str(), badgeBuf,
                                 [](lv_event_t*) { HaDialogTodo::hide(); },
                                 nullptr, &s_badgeLbl);

    // Refresh-Button im Header links neben dem Zaehler-Badge
    lv_obj_t* btnRefresh = lv_btn_create(s_panel);
    lv_obj_set_size(btnRefresh, 40, 40);
    lv_obj_align(btnRefresh, LV_ALIGN_TOP_RIGHT, -172, 8);
    UIHelper::stylePillButton(btnRefresh, 0x555555, false);
    lv_obj_set_style_radius(btnRefresh, LV_RADIUS_CIRCLE, 0);
    lv_obj_t* rl = lv_label_create(btnRefresh);
    lv_label_set_text(rl, LV_SYMBOL_REFRESH);
    lv_obj_set_style_text_font(rl, &lv_font_montserrat_16, 0);
    lv_obj_center(rl);
    UiSound_AttachClick(btnRefresh);
    lv_obj_add_event_cb(btnRefresh, [](lv_event_t*) {
        renderList(true);
        fetchItems();
    }, LV_EVENT_CLICKED, nullptr);

    // Eingabezeile: Textfeld + Plus-Button
    s_ta = UIHelper::createTextarea(s_panel, 636, 46, LV_ALIGN_TOP_LEFT, 20, 66,
                                    "", tr(StrId::HaTodoAddPh), true);
    lv_obj_set_style_text_font(s_ta, &lv_font_montserrat_16, 0);
    lv_obj_add_event_cb(s_ta, [](lv_event_t*) { showKeyboard(); }, LV_EVENT_CLICKED, nullptr);
    lv_obj_add_event_cb(s_ta, [](lv_event_t*) { showKeyboard(); }, LV_EVENT_FOCUSED, nullptr);

    const uint32_t okCol = HaTheme::roleColor(HaColorRole::Ok);
    lv_obj_t* btnAdd = UIHelper::createButton(s_panel, 76, 46, LV_ALIGN_TOP_RIGHT, -20, 66,
                                              okCol, LV_SYMBOL_PLUS,
                                              [](lv_event_t*) {
                                                  addNewItem();
                                                  hideKeyboard();
                                              });
    UIHelper::stylePillButton(btnAdd, okCol, true);

    // Scrollbare Aufgabenliste
    s_list = lv_obj_create(s_panel);
    lv_obj_set_size(s_list, 720, 412);
    lv_obj_align(s_list, LV_ALIGN_TOP_MID, 0, 124);
    lv_obj_set_style_bg_opa(s_list, 0, 0);
    lv_obj_set_style_border_width(s_list, 0, 0);
    lv_obj_set_style_pad_all(s_list, 4, 0);
    lv_obj_set_flex_flow(s_list, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_style_pad_row(s_list, 8, 0);
    lv_obj_set_scroll_dir(s_list, LV_DIR_VER);

    // Bildschirmtastatur am unteren Rand (erscheint beim Antippen des Textfelds)
    s_kb = lv_keyboard_create(s_overlay);
    lv_obj_set_size(s_kb, LV_PCT(100), 260);
    lv_obj_align(s_kb, LV_ALIGN_BOTTOM_MID, 0, 0);
    lv_keyboard_set_textarea(s_kb, s_ta);
    lv_obj_add_flag(s_kb, LV_OBJ_FLAG_HIDDEN);
    lv_obj_add_event_cb(s_kb, [](lv_event_t* e) {
        const lv_event_code_t code = lv_event_get_code(e);
        if (code == LV_EVENT_READY) {
            addNewItem();
            hideKeyboard();
        } else if (code == LV_EVENT_CANCEL) {
            hideKeyboard();
        }
    }, LV_EVENT_ALL, nullptr);

    renderList(true);
    fetchItems();
}
