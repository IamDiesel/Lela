#include "HASensorWidget.h"
#include "I18n.h"
#include "HaWebsocketLogic.h"
#include "MdiMapper.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include <math.h>
#include <string.h>

static const int X_MAJOR_TICKS = 5;

HASensorWidget::HASensorWidget(lv_obj_t* parent, int tab_idx, String type, String entity, int x, int y, int w, int h, const char* name, const char* mdi, const char* c_on, const char* c_off, bool showChart, int chart_w, int chart_h, int chart_x, int chart_y, String c_min, String c_max, uint8_t s_look)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi, c_on, c_off) {

    this->show_chart = showChart;
    this->chart_w_pct = chart_w;
    this->chart_h_pct = chart_h;
    this->chart_x_ofs = chart_x;
    this->chart_y_ofs = chart_y;
    this->chart_min = c_min;
    this->chart_max = c_max;
    this->sensor_look = s_look;

    this->last_update_millis = millis();
    resetHistory();

    hold_timer = lv_timer_create(hold_timer_cb, 10000, this);

    buildUI();
    updateState("unknown");
}

HASensorWidget::~HASensorWidget() {
    if (hold_timer) {
        lv_timer_del(hold_timer);
        hold_timer = nullptr;
    }
}

void HASensorWidget::destroyVisuals() {
    auto del = [](lv_obj_t*& o) {
        if (o && lv_obj_is_valid(o)) lv_obj_del_async(o);
        o = nullptr;
    };
    del(chart);
    del(state_label);
    del(unit_label);
    del(look_bar);
    del(look_arc);
    ser = nullptr;
}

void HASensorWidget::buildUI() {
    const uint32_t col = roleColorOnOr(HaColorRole::Sensor);

    // Look 0 mit aktivem show_chart -> klassisches Voll-Diagramm
    if (sensor_look == 0 && show_chart) {
        setIconVisible(false);

        chart = lv_chart_create(container);
        lv_obj_set_size(chart, lv_pct(chart_w_pct), lv_pct(chart_h_pct));
        lv_obj_set_style_pad_left(chart, 35, 0);
        lv_obj_set_style_pad_bottom(chart, 25, 0);
        lv_obj_set_style_pad_right(chart, 10, 0);
        lv_obj_set_style_pad_top(chart, 10, 0);
        lv_obj_align(chart, LV_ALIGN_CENTER, chart_x_ofs, chart_y_ofs);

        lv_chart_set_type(chart, LV_CHART_TYPE_LINE);
        lv_chart_set_update_mode(chart, LV_CHART_UPDATE_MODE_SHIFT);
        lv_chart_set_point_count(chart, CHART_POINTS);
        lv_chart_set_axis_tick(chart, LV_CHART_AXIS_PRIMARY_X, 5, 2, X_MAJOR_TICKS, 1, true, 25);
        lv_chart_set_axis_tick(chart, LV_CHART_AXIS_PRIMARY_Y, 5, 2, 4, 1, true, 35);

        lv_obj_set_style_bg_opa(chart, 0, LV_PART_MAIN);
        lv_obj_set_style_border_width(chart, 0, LV_PART_MAIN);
        lv_obj_set_style_line_color(chart, HaTheme::track(), LV_PART_MAIN);

        lv_obj_set_style_line_width(chart, 2, LV_PART_TICKS);
        lv_obj_set_style_line_color(chart, HaTheme::track(), LV_PART_TICKS);
        lv_obj_set_style_text_color(chart, UiTheme::c().muted, LV_PART_TICKS);
        lv_obj_set_style_text_font(chart, &lv_font_montserrat_12, LV_PART_TICKS);

        lv_obj_set_style_line_width(chart, 3, LV_PART_ITEMS);
        lv_obj_set_style_bg_opa(chart, LV_OPA_30, LV_PART_ITEMS);
        lv_obj_set_style_size(chart, 6, LV_PART_INDICATOR);

        lv_obj_add_event_cb(chart, chart_draw_event_cb, LV_EVENT_DRAW_PART_BEGIN, this);
        ser = lv_chart_add_series(chart, lv_color_hex(col), LV_CHART_AXIS_PRIMARY_Y);

        state_label = lv_label_create(container);
        lv_label_set_recolor(state_label, true);
        lv_obj_set_style_text_font(state_label, &lv_font_montserrat_16, 0);
        lv_obj_set_style_text_color(state_label, UiTheme::c().text, 0);
        lv_label_set_text(state_label, "--");
        lv_obj_align(state_label, LV_ALIGN_TOP_RIGHT, -12, 12);

        unit_label = lv_label_create(container);
        lv_obj_set_style_text_font(unit_label, &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(unit_label, UiTheme::c().muted, 0);
        lv_label_set_text(unit_label, "");
        lv_obj_align(unit_label, LV_ALIGN_TOP_LEFT, 14, 12);
        return;
    }

    // Look 1: Fuellbalken
    if (sensor_look == 1) {
        setIconVisible(true);
        state_label = lv_label_create(container);
        lv_label_set_recolor(state_label, true);
        lv_obj_set_style_text_font(state_label, &lv_font_montserrat_20, 0);
        lv_obj_set_style_text_color(state_label, UiTheme::c().text, 0);
        lv_label_set_text(state_label, "--");

        look_bar = lv_bar_create(container);
        lv_bar_set_range(look_bar, 0, 100);
        lv_obj_set_style_bg_color(look_bar, HaTheme::track(), LV_PART_MAIN);
        lv_obj_set_style_bg_color(look_bar, lv_color_hex(col), LV_PART_INDICATOR);
        lv_obj_set_style_radius(look_bar, LV_RADIUS_CIRCLE, LV_PART_MAIN);
        lv_obj_set_style_radius(look_bar, LV_RADIUS_CIRCLE, LV_PART_INDICATOR);
        lv_obj_clear_flag(look_bar, LV_OBJ_FLAG_CLICKABLE);

        layoutVisuals();
        return;
    }

    // Look 2: Bogen / Gauge
    if (sensor_look == 2) {
        setIconVisible(false);
        look_arc = lv_arc_create(container);
        lv_arc_set_rotation(look_arc, 135);
        lv_arc_set_bg_angles(look_arc, 0, 270);
        lv_arc_set_range(look_arc, 0, 100);
        lv_arc_set_value(look_arc, 0);
        lv_obj_remove_style(look_arc, NULL, LV_PART_KNOB);
        lv_obj_clear_flag(look_arc, LV_OBJ_FLAG_CLICKABLE);
        lv_obj_set_style_arc_width(look_arc, 8, LV_PART_MAIN);
        lv_obj_set_style_arc_width(look_arc, 8, LV_PART_INDICATOR);
        lv_obj_set_style_arc_color(look_arc, HaTheme::track(), LV_PART_MAIN);
        lv_obj_set_style_arc_color(look_arc, lv_color_hex(col), LV_PART_INDICATOR);

        state_label = lv_label_create(container);
        lv_label_set_recolor(state_label, true);
        lv_obj_set_style_text_font(state_label, &lv_font_montserrat_20, 0);
        lv_obj_set_style_text_color(state_label, UiTheme::c().text, 0);
        lv_label_set_text(state_label, "--");

        layoutVisuals();
        return;
    }

    // Look 3: Sparkline (kompakter Trend + grosser Wert)
    if (sensor_look == 3) {
        setIconVisible(true);
        chart = lv_chart_create(container);
        lv_chart_set_type(chart, LV_CHART_TYPE_LINE);
        lv_chart_set_update_mode(chart, LV_CHART_UPDATE_MODE_SHIFT);
        lv_chart_set_point_count(chart, CHART_POINTS);
        lv_obj_set_style_bg_opa(chart, 0, LV_PART_MAIN);
        lv_obj_set_style_border_width(chart, 0, LV_PART_MAIN);
        lv_obj_set_style_pad_all(chart, 2, 0);
        lv_obj_set_style_line_width(chart, 0, LV_PART_MAIN);
        lv_obj_set_style_line_width(chart, 2, LV_PART_ITEMS);
        lv_obj_set_style_bg_opa(chart, LV_OPA_20, LV_PART_ITEMS);
        lv_obj_set_style_size(chart, 0, LV_PART_INDICATOR);
        lv_obj_clear_flag(chart, LV_OBJ_FLAG_CLICKABLE);
        ser = lv_chart_add_series(chart, lv_color_hex(col), LV_CHART_AXIS_PRIMARY_Y);

        state_label = lv_label_create(container);
        lv_label_set_recolor(state_label, true);
        lv_obj_set_style_text_font(state_label, &lv_font_montserrat_20, 0);
        lv_obj_set_style_text_color(state_label, UiTheme::c().text, 0);
        lv_label_set_text(state_label, "--");

        layoutVisuals();
        return;
    }

    // Look 0 (Text): klare Hierarchie + respektierte Ausrichtung
    setIconVisible(true);
    state_label = lv_label_create(container);
    lv_label_set_recolor(state_label, true);
    lv_obj_set_style_text_font(state_label, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(state_label, UiTheme::c().text, 0);
    lv_label_set_text(state_label, "--");
    layoutVisuals();
}

void HASensorWidget::layoutVisuals() {
    const int w = getW();
    const int h = getH();

    if (sensor_look == 1 && look_bar && state_label) {
        lv_obj_set_size(look_bar, max(60, w - 24), 8);
        lv_obj_align(look_bar, LV_ALIGN_CENTER, 0, 14);
        lv_obj_align(state_label, LV_ALIGN_TOP_RIGHT, -12, 14);
        return;
    }

    if (sensor_look == 2 && look_arc && state_label) {
        const int sz = min(max(56, h - 38), max(56, w - 24));
        lv_obj_set_size(look_arc, sz, sz);
        lv_obj_align(look_arc, LV_ALIGN_CENTER, 0, -6);
        lv_obj_align(state_label, LV_ALIGN_CENTER, 0, -6);
        return;
    }

    if (sensor_look == 3 && chart && state_label) {
        lv_obj_set_size(chart, max(54, w / 2 - 12), max(28, h / 3));
        lv_obj_align(chart, LV_ALIGN_TOP_RIGHT, -10, 10);
        lv_obj_align(state_label, LV_ALIGN_CENTER, 0, 10);
        return;
    }

    if (sensor_look == 0 && !show_chart && state_label) {
        setAlignments(icon_align, text_align, state_align, icon_margin, text_margin, state_margin);
    }
}

void HASensorWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    layoutVisuals();
}

void HASensorWidget::setSensorLook(uint8_t look) {
    if (this->sensor_look == look) return;
    this->sensor_look = look;
    destroyVisuals();
    buildUI();
    String old = current_state;
    current_state = "force_update";
    updateState(old);
}

void HASensorWidget::setChartConfig(bool show, int w_p, int h_p, int x_ofs, int y_ofs, String c_min, String c_max) {
    if (this->show_chart == show &&
        this->chart_w_pct == w_p &&
        this->chart_h_pct == h_p &&
        this->chart_x_ofs == x_ofs &&
        this->chart_y_ofs == y_ofs &&
        this->chart_min == c_min &&
        this->chart_max == c_max) {
        return;
    }

    this->show_chart = show;
    this->chart_w_pct = w_p;
    this->chart_h_pct = h_p;
    this->chart_x_ofs = x_ofs;
    this->chart_y_ofs = y_ofs;
    this->chart_min = c_min;
    this->chart_max = c_max;

    destroyVisuals();
    resetHistory();
    buildUI();

    String old = current_state;
    current_state = "force_update";
    updateState(old);
}

void HASensorWidget::hold_timer_cb(lv_timer_t * t) {
    HASensorWidget* w = (HASensorWidget*)t->user_data;
    if (!w->first_value_received || !(w->show_chart || w->sensor_look == 3)) return;
    if (millis() - w->last_update_millis >= 10000) {
        w->addChartValue(w->last_value, true);
        w->last_update_millis = millis();
    }
}

void HASensorWidget::resetHistory() {
    first_value_received = false;
    time_t now;
    time(&now);
    for (int i = 0; i < CHART_POINTS; i++) {
        history[i] = NAN;
        timestamps[i] = now - ((CHART_POINTS - 1 - i) * 10);
        is_held[i] = true;
    }
}

void HASensorWidget::addChartValue(float val, bool held) {
    if (!chart || !ser) return;

    memmove(&history[0],    &history[1],    (CHART_POINTS - 1) * sizeof(history[0]));
    memmove(&timestamps[0], &timestamps[1], (CHART_POINTS - 1) * sizeof(timestamps[0]));
    memmove(&is_held[0],    &is_held[1],    (CHART_POINTS - 1) * sizeof(is_held[0]));

    time_t now;
    time(&now);
    history[CHART_POINTS - 1] = val;
    timestamps[CHART_POINTS - 1] = now;
    is_held[CHART_POINTS - 1] = held;
    first_value_received = true;

    redrawChart();
}

void HASensorWidget::redrawChart() {
    if (!chart || !ser) return;

    float lo = INFINITY, hi = -INFINITY;
    for (int i = 0; i < CHART_POINTS; i++) {
        if (isnan(history[i])) continue;
        if (history[i] < lo) lo = history[i];
        if (history[i] > hi) hi = history[i];
    }
    if (lo > hi) return;

    float fixMin, fixMax;
    if (HAWidget::parseNumber(chart_min, fixMin) && HAWidget::parseNumber(chart_max, fixMax) && fixMax > fixMin) {
        lo = fixMin;
        hi = fixMax;
    } else {
        const float range = hi - lo;
        const float pad = (range < 0.5f) ? 0.5f : range * 0.2f;
        lo -= pad;
        hi += pad;
    }

    const float maxAbs = fmaxf(fabsf(lo), fabsf(hi));
    chart_scale = 10.0f;
    while (maxAbs * chart_scale > 30000.0f && chart_scale > 0.0001f) {
        chart_scale /= 10.0f;
    }

    lv_chart_set_range(chart, LV_CHART_AXIS_PRIMARY_Y,
                       (lv_coord_t)lroundf(lo * chart_scale), (lv_coord_t)lroundf(hi * chart_scale));

    lv_chart_set_x_start_point(chart, ser, 0);
    lv_coord_t* ys = lv_chart_get_y_array(chart, ser);
    for (int i = 0; i < CHART_POINTS; i++) {
        ys[i] = isnan(history[i]) ? LV_CHART_POINT_NONE : (lv_coord_t)lroundf(history[i] * chart_scale);
    }
    lv_chart_refresh(chart);
}

void HASensorWidget::chart_draw_event_cb(lv_event_t * e) {
    lv_obj_draw_part_dsc_t * dsc = lv_event_get_draw_part_dsc(e);
    HASensorWidget* w = (HASensorWidget*)lv_event_get_user_data(e);

    if (dsc->part == LV_PART_TICKS && dsc->id == LV_CHART_AXIS_PRIMARY_X) {
        if (dsc->text) {
            const int tick = dsc->value;
            const int pt_idx = (tick * (CHART_POINTS - 1)) / (X_MAJOR_TICKS - 1);
            if (pt_idx >= 0 && pt_idx < CHART_POINTS) {
                time_t t = w->timestamps[pt_idx];
                if (t > 1000000) {
                    struct tm * tm_info = localtime(&t);
                    snprintf(dsc->text, dsc->text_length, "%02d:%02d", tm_info->tm_hour, tm_info->tm_min);
                } else {
                    snprintf(dsc->text, dsc->text_length, "--:--");
                }
            }
        }
    } else if (dsc->part == LV_PART_TICKS && dsc->id == LV_CHART_AXIS_PRIMARY_Y) {
        if (dsc->text) {
            const float v = (float)dsc->value / w->chart_scale;
            if (w->chart_scale >= 10.0f) snprintf(dsc->text, dsc->text_length, "%.1f", v);
            else                         snprintf(dsc->text, dsc->text_length, "%.0f", v);
        }
    } else if (dsc->part == LV_PART_INDICATOR) {
        int pt_idx = dsc->id;
        if (pt_idx >= 0 && pt_idx < CHART_POINTS) {
            if (w->is_held[pt_idx]) {
                dsc->rect_dsc->bg_opa = LV_OPA_TRANSP;
                dsc->rect_dsc->border_opa = LV_OPA_TRANSP;
            } else {
                dsc->rect_dsc->bg_opa = LV_OPA_COVER;
                dsc->rect_dsc->border_opa = LV_OPA_COVER;
            }
        }
    }
}

void HASensorWidget::setAlignments(int i_align, int t_align, int s_align, int i_margin, int t_margin, int s_margin) {
    HAWidget::setAlignments(i_align, t_align, s_align, i_margin, t_margin, s_margin);

    if (sensor_look != 0 || show_chart) return;

    auto apply = [](lv_obj_t* obj, int align_val, int margin) {
        if (!obj) return;
        int ox = 0, oy = 0;
        switch(align_val) {
            case LV_ALIGN_TOP_MID:    oy = margin; break;
            case LV_ALIGN_BOTTOM_MID: oy = -margin; break;
            case LV_ALIGN_LEFT_MID:   ox = margin; break;
            case LV_ALIGN_RIGHT_MID:  ox = -margin; break;
            case LV_ALIGN_CENTER:     oy = margin; break;
        }
        lv_obj_align(obj, (lv_align_t)align_val, ox, oy);
    };

    apply(state_label, state_align, state_margin);
}

void HASensorWidget::updateState(String state) {
    if (this->current_state == state) return;

    HAWidget::updateState(state);

    const bool unavail = (state == "unavailable");
    const uint32_t c_on_val = roleColorOnOr(HaColorRole::Sensor);
    const uint32_t c_off_val = roleColorOffOr(HaColorRole::Neutral);

    uint32_t active_color = c_on_val;
    bool isActive = false;
    String display_text = unavail ? String("--") : state;

    const String dc = HaWebsocketLogic_GetDeviceClass(entity_id);
    float numVal = 0.0f;
    const bool hasNum = HAWidget::parseNumber(state, numVal);

    if (entity_id.startsWith("binary_sensor.")) {
        isActive = (state == "on" || state == "open" || state == "home" || state == "true" || state == "1");
        active_color = isActive ? c_on_val : c_off_val;

        if (state == "on") display_text = tr(StrId::HaSensorStateOn);
        else if (state == "off") display_text = tr(StrId::HaSensorStateOff);
        else if (state == "open") display_text = tr(StrId::HaSensorStateOpen);
        else if (state == "closed") display_text = tr(StrId::HaSensorStateClosed);
        else if (state == "home") display_text = tr(StrId::HaSensorStateHome);
        else if (state == "not_home") display_text = tr(StrId::HaSensorStateAway);
    } else if (dc == "battery" && hasNum && !hasCustomColorOn()) {
        // Automatische Schwellwertfarbe + Batterie-Icon
        if (numVal <= 20.0f)      active_color = HaTheme::roleColor(HaColorRole::Alert);
        else if (numVal <= 40.0f) active_color = HaTheme::roleColor(HaColorRole::Heat);
        else                      active_color = HaTheme::roleColor(HaColorRole::Ok);

        if (mdi_icon.length() == 0 && icon_label) {
            int step = ((int)lroundf(numVal / 10.0f)) * 10;
            if (step < 10) step = 10;
            if (step > 90) step = 0; // "mdi:battery" fuer 100%
            String bIcon = (step == 0) ? "mdi:battery" : ("mdi:battery-" + String(step));
            lv_label_set_text(icon_label, getSafeIcon(bIcon).c_str());
        }
    }

    applyCardStyle(isActive, active_color, unavail);

    if (ser) {
        lv_chart_set_series_color(chart, ser, lv_color_hex(active_color));
        lv_obj_set_style_bg_color(chart, lv_color_hex(active_color), LV_PART_ITEMS);
    }

    String unit = HaWebsocketLogic_GetUnit(entity_id);
    if (!unavail && state != "unknown" && unit.length() > 0) {
        char unitCol[8];
        snprintf(unitCol, sizeof(unitCol), "%06lX", (unsigned long)(lv_color_to32(UiTheme::c().muted) & 0xFFFFFF));
        display_text += String(" #") + unitCol + " " + unit + "#";
        if (unit_label) lv_label_set_text_fmt(unit_label, "[%s]", unit.c_str());
    } else if (unit_label) {
        lv_label_set_text(unit_label, "");
    }

    if (state_label) lv_label_set_text(state_label, display_text.c_str());

    // Look 1 (Fuellbalken) & Look 2 (Gauge)
    if (hasNum && (look_bar || look_arc)) {
        float mn = 0.0f, mx = 100.0f;
        float fixMin, fixMax;
        if (HAWidget::parseNumber(chart_min, fixMin) && HAWidget::parseNumber(chart_max, fixMax) && fixMax > fixMin) {
            mn = fixMin; mx = fixMax;
        }
        int pct = (int)lroundf(((numVal - mn) / (mx - mn)) * 100.0f);
        if (pct < 0) pct = 0;
        if (pct > 100) pct = 100;

        if (look_bar) {
            lv_bar_set_value(look_bar, pct, LV_ANIM_OFF);
            lv_obj_set_style_bg_color(look_bar, lv_color_hex(active_color), LV_PART_INDICATOR);
        }
        if (look_arc) {
            lv_arc_set_value(look_arc, pct);
            lv_obj_set_style_arc_color(look_arc, lv_color_hex(active_color), LV_PART_INDICATOR);
        }
    }

    if ((show_chart || sensor_look == 3) && hasNum) {
        last_value = numVal;
        last_update_millis = millis();
        addChartValue(numVal, false);
    }
}

void HASensorWidget::onClick() {
    runTapAction();
}
