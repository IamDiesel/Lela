#include "HARemotePadWidget.h"
#include "HaDialogRemotePad.h"
#include "LelaRemoteClient.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include <math.h>

HARemotePadWidget::HARemotePadWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                                     int x, int y, int w, int h,
                                     const char* name, const char* mdi_icon,
                                     const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {

    if (String(mdi_icon).length() == 0 && icon_label) {
        lv_label_set_text(icon_label, getSafeIcon("mdi:remote").c_str());
    }

    status_dot = lv_obj_create(container);
    lv_obj_set_size(status_dot, 10, 10);
    lv_obj_set_style_radius(status_dot, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_border_width(status_dot, 0, 0);
    lv_obj_clear_flag(status_dot, LV_OBJ_FLAG_CLICKABLE | LV_OBJ_FLAG_SCROLLABLE);

    btn_play = lv_btn_create(container);
    lv_obj_set_size(btn_play, 44, 44);
    lv_obj_set_style_radius(btn_play, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_shadow_width(btn_play, 0, 0);
    lv_obj_set_style_bg_color(btn_play, HaTheme::control(), 0);
    lv_obj_set_style_text_color(btn_play, UiTheme::c().text, 0);
    lv_obj_t* lp = lv_label_create(btn_play);
    lv_label_set_text(lp, LV_SYMBOL_PLAY);
    lv_obj_center(lp);
    lv_obj_add_event_cb(btn_play, [](lv_event_t* e) {
        if (HAWidget::editModeActive) return;
        HARemotePadWidget* self = (HARemotePadWidget*)lv_event_get_user_data(e);
        if (self) LelaRemote_SendKey((uint8_t)self->targetIdx(), "play_pause");
    }, LV_EVENT_CLICKED, this);

    btn_full = lv_btn_create(container);
    lv_obj_set_size(btn_full, 44, 38);
    lv_obj_set_style_radius(btn_full, 12, 0);
    lv_obj_set_style_shadow_width(btn_full, 0, 0);
    lv_obj_set_style_bg_color(btn_full, HaTheme::control(), 0);
    lv_obj_set_style_text_color(btn_full, UiTheme::c().text, 0);
    lv_obj_t* lf = lv_label_create(btn_full);
    lv_label_set_text(lf, LV_SYMBOL_NEW_LINE);
    lv_obj_center(lf);
    lv_obj_add_event_cb(btn_full, [](lv_event_t* e) {
        if (HAWidget::editModeActive) return;
        HARemotePadWidget* self = (HARemotePadWidget*)lv_event_get_user_data(e);
        if (self) HaDialogRemotePad::show(self->targetIdx());
    }, LV_EVENT_CLICKED, this);

    mini_pad = lv_obj_create(container);
    lv_obj_set_style_bg_color(mini_pad, UiTheme::c().bg, 0);
    lv_obj_set_style_border_color(mini_pad, HaTheme::cardBorder(), 0);
    lv_obj_set_style_border_width(mini_pad, 1, 0);
    lv_obj_set_style_radius(mini_pad, 12, 0);
    lv_obj_clear_flag(mini_pad, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_add_flag(mini_pad, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(mini_pad, LV_OBJ_FLAG_EVENT_BUBBLE);
    lv_obj_t* lmp = lv_label_create(mini_pad);
    lv_label_set_text(lmp, "Touchmaus");
    lv_obj_set_style_text_font(lmp, &lv_font_montserrat_12, 0);
    lv_obj_set_style_text_color(lmp, UiTheme::c().muted, 0);
    lv_obj_center(lmp);

    lv_obj_add_event_cb(mini_pad, [](lv_event_t* e) {
        if (HAWidget::editModeActive) return;
        HARemotePadWidget* self = (HARemotePadWidget*)lv_event_get_user_data(e);
        if (!self) return;
        const lv_event_code_t code = lv_event_get_code(e);
        lv_indev_t* indev = lv_indev_get_act();
        lv_point_t pt = {0, 0};
        if (indev) lv_indev_get_point(indev, &pt);

        if (code == LV_EVENT_PRESSED) {
            self->m_down = true;
            self->m_moved = false;
            self->m_downMs = millis();
            self->m_startPt = pt;
            self->m_lastPt = pt;
            self->m_accX = self->m_accY = 0.0f;
            self->m_lastSendMs = millis();
        } else if (code == LV_EVENT_PRESSING && self->m_down) {
            const int rdx = pt.x - self->m_lastPt.x;
            const int rdy = pt.y - self->m_lastPt.y;
            self->m_lastPt = pt;
            if (abs(pt.x - self->m_startPt.x) > 8 || abs(pt.y - self->m_startPt.y) > 8) self->m_moved = true;
            self->m_accX += rdx * 1.65f;
            self->m_accY += rdy * 1.65f;
            const uint32_t now = millis();
            if (now - self->m_lastSendMs >= 20) {
                const int mx = (int)self->m_accX;
                const int my = (int)self->m_accY;
                self->m_accX -= mx;
                self->m_accY -= my;
                if (mx != 0 || my != 0) LelaRemote_SendMove((uint8_t)self->targetIdx(), mx, my);
                self->m_lastSendMs = now;
            }
        } else if (code == LV_EVENT_RELEASED && self->m_down) {
            self->m_down = false;
            const int mx = (int)self->m_accX;
            const int my = (int)self->m_accY;
            if (mx != 0 || my != 0) LelaRemote_SendMove((uint8_t)self->targetIdx(), mx, my);
            if (!self->m_moved && (millis() - self->m_downMs < 240)) {
                LelaRemote_SendClick((uint8_t)self->targetIdx(), 0, 0);
            }
        }
    }, LV_EVENT_ALL, this);

    relayout();
    updateState("");
    onEditModeChanged(HAWidget::editModeActive);
}

int HARemotePadWidget::targetIdx() const {
    return LelaRemote_ResolveIndex(entity_id);
}

void HARemotePadWidget::relayout() {
    if (!container) return;
    const int w = getW();
    const int h = getH();
    const WidgetSizeClass sc = sizeClass();

    if (status_dot) lv_obj_align(status_dot, LV_ALIGN_TOP_RIGHT, -12, 12);

    if (sc == WidgetSizeClass::Compact) {
        if (btn_play) lv_obj_add_flag(btn_play, LV_OBJ_FLAG_HIDDEN);
        if (btn_full) lv_obj_add_flag(btn_full, LV_OBJ_FLAG_HIDDEN);
        if (mini_pad) lv_obj_add_flag(mini_pad, LV_OBJ_FLAG_HIDDEN);
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_MID, 0, 8);
        if (name_label) {
            lv_obj_set_width(name_label, max(40, w - 16));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_CENTER, 0);
            lv_obj_align(name_label, LV_ALIGN_BOTTOM_MID, 0, -8);
        }
        if (sub_label) {
            lv_obj_set_width(sub_label, max(40, w - 16));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_CENTER, 0);
            lv_obj_align(sub_label, LV_ALIGN_CENTER, 0, 14);
        }
    } else if (sc == WidgetSizeClass::Wide) {
        if (mini_pad) lv_obj_add_flag(mini_pad, LV_OBJ_FLAG_HIDDEN);
        if (btn_full) lv_obj_add_flag(btn_full, LV_OBJ_FLAG_HIDDEN);
        if (btn_play) {
            lv_obj_clear_flag(btn_play, LV_OBJ_FLAG_HIDDEN);
            lv_obj_align(btn_play, LV_ALIGN_RIGHT_MID, -14, 0);
        }
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_LEFT_MID, 14, 0);
        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 144));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 74, 18);
        }
        if (sub_label) {
            lv_obj_set_width(sub_label, max(60, w - 144));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(sub_label, LV_ALIGN_BOTTOM_LEFT, 74, -18);
        }
    } else {
        if (icon_disc) lv_obj_align(icon_disc, LV_ALIGN_TOP_LEFT, 12, 12);
        if (name_label) {
            lv_obj_set_width(name_label, max(60, w - 140));
            lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(name_label, LV_ALIGN_TOP_LEFT, 70, 14);
        }
        if (sub_label) {
            lv_obj_set_width(sub_label, max(60, w - 140));
            lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_LEFT, 0);
            lv_obj_align(sub_label, LV_ALIGN_TOP_LEFT, 70, 38);
        }
        if (btn_full) {
            lv_obj_clear_flag(btn_full, LV_OBJ_FLAG_HIDDEN);
            lv_obj_align(btn_full, LV_ALIGN_TOP_RIGHT, -30, 10);
        }
        if (btn_play) lv_obj_add_flag(btn_play, LV_OBJ_FLAG_HIDDEN);
        if (mini_pad) {
            lv_obj_clear_flag(mini_pad, LV_OBJ_FLAG_HIDDEN);
            lv_obj_set_size(mini_pad, max(80, w - 24), max(60, h - 78));
            lv_obj_align(mini_pad, LV_ALIGN_BOTTOM_MID, 0, -10);
        }
    }
    onEditModeChanged(HAWidget::editModeActive);
}

void HARemotePadWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayout();
}

void HARemotePadWidget::updateState(String) {
    const int idx = targetIdx();
    RemoteTargetProfile p = {};
    const bool hasP = LelaRemote_GetCopy((uint8_t)idx, &p);
    const bool online = LelaRemote_IsOnline((uint8_t)idx);

    const uint32_t accent = roleColorOnOr(HaColorRole::Action);
    applyCardStyle(online, accent, false);

    if (status_dot) {
        const UiColors& c = UiTheme::c();
        lv_obj_set_style_bg_color(status_dot, online ? c.ok : (hasP && p.host[0] ? c.warn : c.muted), 0);
    }
    if (hasP) {
        setSubText(p.name);
    }
}

void HARemotePadWidget::onClick() {
    HaDialogRemotePad::show(targetIdx());
}

void HARemotePadWidget::onEditModeChanged(bool editMode) {
    auto setChildEdit = [&](lv_obj_t* obj) {
        if (!obj || !lv_obj_is_valid(obj)) return;
        if (editMode) {
            if (lv_obj_has_flag(obj, LV_OBJ_FLAG_CLICKABLE)) {
                lv_obj_add_flag(obj, LV_OBJ_FLAG_USER_4);
                lv_obj_clear_flag(obj, LV_OBJ_FLAG_CLICKABLE);
            }
        } else {
            if (lv_obj_has_flag(obj, LV_OBJ_FLAG_USER_4)) {
                lv_obj_add_flag(obj, LV_OBJ_FLAG_CLICKABLE);
                lv_obj_clear_flag(obj, LV_OBJ_FLAG_USER_4);
            }
        }
    };
    if (editMode) m_down = false;
    setChildEdit(mini_pad);
    setChildEdit(btn_full);
    setChildEdit(btn_play);
    if (mini_pad && lv_obj_is_valid(mini_pad)) {
        if (editMode) lv_obj_add_flag(mini_pad, LV_OBJ_FLAG_EVENT_BUBBLE);
        else          lv_obj_clear_flag(mini_pad, LV_OBJ_FLAG_EVENT_BUBBLE);
    }
}
