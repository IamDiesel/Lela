#include "HATodoWidget.h"
#include "HaDialogTodo.h"
#include "HaPsramAllocator.h"
#include "HaQueryService.h"
#include "HaTheme.h"
#include "HaWebsocketLogic.h"
#include "I18n.h"
#include "UiSound.h"
#include "UiTheme.h"
#include <ArduinoJson.h>
#include <stdio.h>
#include <stdlib.h>

namespace {

constexpr uint32_t TODO_REFRESH_INTERVAL_MS = 120000u;

} // namespace

HATodoWidget::HATodoWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                           int x, int y, int w, int h,
                           const char* name, const char* mdi_icon,
                           const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {

    badge_box = lv_obj_create(container);
    lv_obj_set_size(badge_box, LV_SIZE_CONTENT, 24);
    lv_obj_set_style_radius(badge_box, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_border_width(badge_box, 0, 0);
    lv_obj_set_style_pad_hor(badge_box, 8, 0);
    lv_obj_set_style_pad_ver(badge_box, 2, 0);
    lv_obj_clear_flag(badge_box, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(badge_box, LV_OBJ_FLAG_EVENT_BUBBLE);

    badge_lbl = lv_label_create(badge_box);
    lv_obj_set_style_text_font(badge_lbl, &lv_font_montserrat_12, 0);
    lv_label_set_text_fmt(badge_lbl, tr(StrId::HaTodoOpenFmt), 0u);
    lv_obj_center(badge_lbl);

    empty_lbl = lv_label_create(container);
    lv_obj_set_style_text_font(empty_lbl, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(empty_lbl, UiTheme::c().muted, 0);
    lv_obj_set_style_text_align(empty_lbl, LV_TEXT_ALIGN_CENTER, 0);
    lv_label_set_text(empty_lbl, tr(StrId::HaTodoEmpty));
    lv_obj_add_flag(empty_lbl, LV_OBJ_FLAG_HIDDEN);

    for (int i = 0; i < MAX_ROWS; i++) {
        lv_obj_t* btn = lv_btn_create(container);
        lv_obj_set_style_radius(btn, 8, 0);
        lv_obj_set_style_shadow_width(btn, 0, 0);
        lv_obj_set_style_border_width(btn, 0, 0);
        lv_obj_set_style_pad_hor(btn, 8, 0);
        lv_obj_set_style_pad_ver(btn, 2, 0);
        lv_obj_set_style_bg_color(btn, HaTheme::control(), 0);
        lv_obj_set_style_bg_opa(btn, LV_OPA_COVER, 0);
        lv_obj_set_style_bg_opa(btn, LV_OPA_70, LV_STATE_PRESSED);
        lv_obj_clear_flag(btn, LV_OBJ_FLAG_SCROLLABLE);
        lv_obj_add_flag(btn, LV_OBJ_FLAG_HIDDEN);
        lv_obj_add_event_cb(btn, row_click_cb, LV_EVENT_CLICKED, this);
        UiSound_AttachClick(btn);

        lv_obj_t* lbl = lv_label_create(btn);
        lv_label_set_long_mode(lbl, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_color(lbl, UiTheme::c().text, 0);
        lv_obj_set_style_text_font(lbl, &lv_font_montserrat_12, 0);
        lv_obj_align(lbl, LV_ALIGN_LEFT_MID, 0, 0);

        row_btns[i] = btn;
        row_lbls[i] = lbl;
    }

    relayout();
    updateState("unknown");
    fetchItems();
}

HATodoWidget::~HATodoWidget() {
    if (m_reqId) {
        HaQueryService::Cancel(m_reqId);
        m_reqId = 0;
    }
}

void HATodoWidget::relayout() {
    const WidgetSizeClass sc = sizeClass();
    const int w = getW();
    const int h = getH();

    if (sc == WidgetSizeClass::Compact) {
        if (icon_disc) {
            lv_obj_set_size(icon_disc, 40, 40);
            lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 6, 6);
        }
        if (name_label) {
            lv_obj_set_width(name_label, max(40, w - 54));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_set_style_text_font(name_label, &lv_font_montserrat_14, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 50, 6);
        }
        if (badge_box) lv_obj_align(badge_box, LV_ALIGN_TOP_LEFT, 50, 26);

        const int rowW = max(60, w - 14);
        for (int i = 0; i < MAX_ROWS; i++) {
            if (!row_btns[i] || !row_lbls[i]) continue;
            lv_obj_set_size(row_btns[i], rowW, 20);
            lv_obj_set_style_bg_opa(row_btns[i], LV_OPA_TRANSP, 0);
            lv_obj_clear_flag(row_btns[i], LV_OBJ_FLAG_CLICKABLE);
            lv_obj_add_flag(row_btns[i], LV_OBJ_FLAG_EVENT_BUBBLE);
            lv_obj_align(row_btns[i], LV_ALIGN_TOP_LEFT, 7, 54 + i * 21);
            lv_obj_set_width(row_lbls[i], rowW - 8);
            lv_obj_set_style_text_font(row_lbls[i], &lv_font_montserrat_12, 0);
        }
        if (empty_lbl) {
            lv_obj_set_width(empty_lbl, rowW);
            lv_obj_set_style_text_font(empty_lbl, &lv_font_montserrat_12, 0);
            lv_obj_align(empty_lbl, LV_ALIGN_BOTTOM_MID, 0, -14);
        }
    } else if (sc == WidgetSizeClass::Wide) {
        if (icon_disc) {
            lv_obj_set_size(icon_disc, 42, 42);
            lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 10, 10);
        }
        const int leftW = max(80, w / 2 - 20);
        if (name_label) {
            lv_obj_set_width(name_label, max(50, leftW - 48));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_set_style_text_font(name_label, &lv_font_montserrat_14, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 58, 10);
        }
        if (badge_box) lv_obj_align(badge_box, LV_ALIGN_BOTTOM_LEFT, 10, -10);

        const int rightX = w / 2;
        const int rowW = max(80, w - rightX - 10);
        for (int i = 0; i < MAX_ROWS; i++) {
            if (!row_btns[i] || !row_lbls[i]) continue;
            lv_obj_set_size(row_btns[i], rowW, 24);
            lv_obj_set_style_bg_opa(row_btns[i], LV_OPA_TRANSP, 0);
            lv_obj_clear_flag(row_btns[i], LV_OBJ_FLAG_CLICKABLE);
            lv_obj_add_flag(row_btns[i], LV_OBJ_FLAG_EVENT_BUBBLE);
            lv_obj_align(row_btns[i], LV_ALIGN_TOP_LEFT, rightX, 10 + i * 28);
            lv_obj_set_width(row_lbls[i], rowW - 8);
            lv_obj_set_style_text_font(row_lbls[i], &lv_font_montserrat_14, 0);
        }
        if (empty_lbl) {
            lv_obj_set_width(empty_lbl, rowW);
            lv_obj_set_style_text_font(empty_lbl, &lv_font_montserrat_14, 0);
            lv_obj_align(empty_lbl, LV_ALIGN_RIGHT_MID, -10, 0);
        }
    } else {
        // Large: interaktive Aufgabenzeilen zum direkten Abhaken
        if (icon_disc) {
            lv_obj_set_size(icon_disc, 42, 42);
            lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 12, 10);
        }
        if (name_label) {
            lv_obj_set_width(name_label, max(80, w - 160));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_set_style_text_font(name_label, &lv_font_montserrat_16, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 62, 18);
        }
        if (badge_box) lv_obj_align(badge_box, LV_ALIGN_TOP_RIGHT, -12, 18);

        const int rowW = max(100, w - 24);
        const int availH = max(80, h - 68);
        const int rowH = min(34, max(24, (availH - 18) / MAX_ROWS));
        const int pitch = rowH + 5;
        for (int i = 0; i < MAX_ROWS; i++) {
            if (!row_btns[i] || !row_lbls[i]) continue;
            lv_obj_set_size(row_btns[i], rowW, rowH);
            lv_obj_set_style_bg_color(row_btns[i], HaTheme::control(), 0);
            lv_obj_set_style_bg_opa(row_btns[i], LV_OPA_COVER, 0);
            lv_obj_add_flag(row_btns[i], LV_OBJ_FLAG_CLICKABLE);
            lv_obj_clear_flag(row_btns[i], LV_OBJ_FLAG_EVENT_BUBBLE);
            lv_obj_align(row_btns[i], LV_ALIGN_TOP_LEFT, 12, 58 + i * pitch);
            lv_obj_set_width(row_lbls[i], rowW - 18);
            lv_obj_set_style_text_font(row_lbls[i], &lv_font_montserrat_14, 0);
        }
        if (empty_lbl) {
            lv_obj_set_width(empty_lbl, rowW);
            lv_obj_set_style_text_font(empty_lbl, &lv_font_montserrat_16, 0);
            lv_obj_align(empty_lbl, LV_ALIGN_CENTER, 0, 18);
        }
    }
}

void HATodoWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
    renderItems();
}

void HATodoWidget::setAlignments(int i_align, int t_align, int s_align,
                                 int i_margin, int t_margin, int s_margin) {
    HAWidget::setAlignments(i_align, t_align, s_align, i_margin, t_margin, s_margin);
    relayout();
}

void HATodoWidget::renderItems() {
    const WidgetSizeClass sc = sizeClass();
    const int maxVisible = (sc == WidgetSizeClass::Compact) ? 2
                         : (sc == WidgetSizeClass::Wide)    ? 3
                                                            : MAX_ROWS;

    unsigned openCount = (unsigned)m_items.size();
    if (!m_loaded) {
        float num = 0.0f;
        if (HAWidget::parseNumber(current_state, num) && num >= 0.0f) {
            openCount = (unsigned)num;
        }
    }

    const uint32_t accent = (openCount > 0)
        ? roleColorOnOr(HaColorRole::Action)
        : roleColorOffOr(HaColorRole::Ok);

    if (badge_box && badge_lbl) {
        lv_obj_set_style_bg_color(badge_box, HaTheme::iconDiscBg(accent, openCount > 0), 0);
        lv_obj_set_style_text_color(badge_lbl, lv_color_hex(accent), 0);
        lv_label_set_text_fmt(badge_lbl, tr(StrId::HaTodoOpenFmt), openCount);
    }

    const int count = (int)m_items.size();
    for (int i = 0; i < MAX_ROWS; i++) {
        if (!row_btns[i] || !row_lbls[i]) continue;
        if (i < maxVisible && i < count) {
            const String line = (sc == WidgetSizeClass::Large)
                ? (String(LV_SYMBOL_OK "  ") + m_items[i].summary)
                : (String("• ") + m_items[i].summary);
            lv_label_set_text(row_lbls[i], line.c_str());
            lv_obj_clear_flag(row_btns[i], LV_OBJ_FLAG_HIDDEN);
        } else {
            lv_obj_add_flag(row_btns[i], LV_OBJ_FLAG_HIDDEN);
        }
    }

    if (empty_lbl) {
        if (m_loaded && m_items.empty() && !isStateUnavailable(current_state)) {
            lv_obj_clear_flag(empty_lbl, LV_OBJ_FLAG_HIDDEN);
        } else {
            lv_obj_add_flag(empty_lbl, LV_OBJ_FLAG_HIDDEN);
        }
    }
}

void HATodoWidget::fetchItems() {
    if (m_reqId) {
        HaQueryService::Cancel(m_reqId);
        m_reqId = 0;
    }
    if (!HaWebsocketLogic_IsConnected()) return;

    m_lastFetchMs = millis();
    const String ent = entity_id;
    m_reqId = HaQueryService::FetchTodoItems(ent, "needs_action", [this, ent](bool ok, const String& payload) {
        m_reqId = 0;
        if (!ok) return;

        JsonDocument doc(HaPsramAlloc());
        if (deserializeJson(doc, payload)) return;

        JsonArrayConst arr = doc["result"]["response"][ent]["items"].as<JsonArrayConst>();
        m_items.clear();
        if (!arr.isNull()) {
            for (JsonObjectConst it : arr) {
                TodoEntry e;
                e.summary = it["summary"] | "";
                e.uid     = it["uid"] | "";
                if (e.summary.length() > 0) {
                    m_items.push_back(std::move(e));
                }
            }
        }
        m_loaded = true;
        renderItems();
    });
}

void HATodoWidget::triggerRefresh(uint32_t delayMs) {
    if (delayMs == 0) {
        m_pendingReloadAt = 0;
        fetchItems();
    } else {
        m_pendingReloadAt = millis() + delayMs;
    }
}

void HATodoWidget::updateState(String state) {
    const String prev = current_state;
    HAWidget::updateState(state);

    const bool unavail = isStateUnavailable(state);
    const uint32_t accent = roleColorOnOr(HaColorRole::Action);
    applyCardStyle(false, accent, unavail);

    if (!unavail && prev != state && prev != "init" && prev != "unknown") {
        triggerRefresh(150);
    }
    renderItems();
}

void HATodoWidget::tick() {
    const uint32_t now = millis();
    if (m_pendingReloadAt != 0 && (int32_t)(now - m_pendingReloadAt) >= 0) {
        m_pendingReloadAt = 0;
        fetchItems();
        return;
    }
    if (!m_loaded && m_reqId == 0 && HaWebsocketLogic_IsConnected() && (now - m_lastFetchMs >= 2500u)) {
        fetchItems();
        return;
    }
    if (m_reqId == 0 && HaWebsocketLogic_IsConnected() && (now - m_lastFetchMs >= TODO_REFRESH_INTERVAL_MS)) {
        fetchItems();
    }
}

void HATodoWidget::onClick() {
    if (HAWidget::editModeActive) return;
    HaDialogTodo::show(this);
}

void HATodoWidget::row_click_cb(lv_event_t* e) {
    if (HAWidget::editModeActive) return;
    HATodoWidget* w = static_cast<HATodoWidget*>(lv_event_get_user_data(e));
    lv_obj_t* btn = lv_event_get_target(e);
    if (!w || !btn) return;

    int idx = -1;
    for (int i = 0; i < MAX_ROWS; i++) {
        if (w->row_btns[i] == btn) { idx = i; break; }
    }
    if (idx < 0 || idx >= (int)w->m_items.size()) return;

    const TodoEntry entry = w->m_items[(size_t)idx];
    const String itemKey = (entry.uid.length() > 0) ? entry.uid : entry.summary;

    JsonDocument doc(HaPsramAlloc());
    doc["item"] = itemKey;
    doc["status"] = "completed";
    String payload;
    serializeJson(doc, payload);

    HaWebsocketLogic_CallServiceWithData("todo", "update_item", w->entity_id, payload);

    w->m_items.erase(w->m_items.begin() + idx);
    w->renderItems();
    w->triggerRefresh(450);
}
