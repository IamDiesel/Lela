#include "HAWidgetBase.h"
#include "HaWebsocketLogic.h"
#include "MdiMapper.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include <algorithm>
#include <esp_heap_caps.h>

bool HAWidget::editModeActive = false;
void (*HAWidget::onEditRequested)(HAWidget*) = nullptr;
void (*HAWidget::onDeleteRequested)(HAWidget*) = nullptr;
void (*HAWidget::onLightControlRequested)(HAWidget*) = nullptr;
void (*HAWidget::onMediaControlRequested)(HAWidget*) = nullptr;
void (*HAWidget::onVacuumControlRequested)(HAWidget*) = nullptr;

static bool widget_is_dragging = false;

std::vector<HAWidget*> HAWidget::all_active_widgets;

void HAWidget::checkAllConditions() {
    for (auto w : all_active_widgets) {
        if (w) w->checkConditions();
    }
}

bool HAWidget::parseNumber(const String& s, float& out) {
    const char* begin = s.c_str();
    if (*begin == '\0') return false;
    char* end = nullptr;
    out = strtof(begin, &end);
    if (end == begin) return false;
    while (*end == ' ') end++;
    return *end == '\0';
}

bool HAWidget::evaluateConditions(const String& type, const std::vector<HACondition>& conds) {
    if (conds.empty()) return true;
    const bool isAnd = (type != "OR");
    for (const auto& c : conds) {
        const String state = HaWebsocketLogic_GetState(c.entity);
        bool met = false;
        if (c.op == "==")      met = (state == c.value);
        else if (c.op == "!=") met = (state != c.value);
        else {
            float s_f, v_f;
            if (parseNumber(state, s_f) && parseNumber(c.value, v_f)) {
                if (c.op == ">")       met = (s_f >  v_f);
                else if (c.op == "<")  met = (s_f <  v_f);
                else if (c.op == ">=") met = (s_f >= v_f);
                else if (c.op == "<=") met = (s_f <= v_f);
            }
        }
        if (isAnd && !met) return false;
        if (!isAnd && met) return true;
    }
    return isAnd;
}

bool HAWidget::applyOwnVisibility() {
    if (marked_deleted || !container) return false;
    if (in_folder || conditions.empty()) return true;
    const bool visible = editModeActive || evaluateConditions(conditions_type, conditions);
    const bool hidden = lv_obj_has_flag(container, LV_OBJ_FLAG_HIDDEN);
    if (visible && hidden)        lv_obj_clear_flag(container, LV_OBJ_FLAG_HIDDEN);
    else if (!visible && !hidden) lv_obj_add_flag(container, LV_OBJ_FLAG_HIDDEN);
    return visible;
}

void HAWidget::checkConditions() {
    applyOwnVisibility();
}

void HAWidget::markDeleted() {
    marked_deleted = true;
    if (container && lv_obj_is_valid(container)) {
        lv_obj_add_flag(container, LV_OBJ_FLAG_HIDDEN);
    }
}

static void setChildrenEditMode(lv_obj_t* parent, bool editMode) {
    if (!parent || !lv_obj_is_valid(parent)) return;
    const uint32_t cnt = lv_obj_get_child_cnt(parent);
    for (uint32_t i = 0; i < cnt; i++) {
        lv_obj_t* child = lv_obj_get_child(parent, i);
        if (!child || !lv_obj_is_valid(child)) continue;
        if (editMode) {
            if (lv_obj_has_flag(child, LV_OBJ_FLAG_CLICKABLE)) {
                lv_obj_add_flag(child, LV_OBJ_FLAG_USER_4);
                lv_obj_clear_flag(child, LV_OBJ_FLAG_CLICKABLE);
            }
        } else {
            if (lv_obj_has_flag(child, LV_OBJ_FLAG_USER_4)) {
                lv_obj_add_flag(child, LV_OBJ_FLAG_CLICKABLE);
                lv_obj_clear_flag(child, LV_OBJ_FLAG_USER_4);
            }
        }
        setChildrenEditMode(child, editMode);
    }
}

void HAWidget::applyEditModeScrollChain() {
    for (auto w : all_active_widgets) {
        if (!w || !w->container || !lv_obj_is_valid(w->container)) continue;
        if (editModeActive) lv_obj_clear_flag(w->container, LV_OBJ_FLAG_SCROLL_CHAIN_VER);
        else                lv_obj_add_flag(w->container, LV_OBJ_FLAG_SCROLL_CHAIN_VER);
        setChildrenEditMode(w->container, editModeActive);
        w->onEditModeChanged(editModeActive);
    }
}

String formatEntityName(String entity_id, String name) {
    if (name.length() > 0) return name;
    int dotIdx = entity_id.indexOf('.');
    String res = (dotIdx != -1) ? entity_id.substring(dotIdx + 1) : entity_id;
    res.replace("_", " ");
    bool capitalizeNext = true;
    for (int i = 0; i < (int)res.length(); i++) {
        if (res[i] == ' ') capitalizeNext = true;
        else if (capitalizeNext) { res[i] = toupper(res[i]); capitalizeNext = false; }
    }
    return res;
}

static String mapIconAlias(const String& mdi) {
    if (mdi == "mdi:valve" || mdi == "mdi:pipe-valve")          return "mdi:water-circle";
    if (mdi == "mdi:robot-mower")                               return "mdi:mower";
    if (mdi == "mdi:bullhorn")                                  return "mdi:alarm-light";
    if (mdi == "mdi:update" || mdi == "mdi:package-up")         return "mdi:download-circle";
    if (mdi == "mdi:shield-home" || mdi == "mdi:shield-lock")   return "mdi:alarm-panel";
    if (mdi == "mdi:timer" || mdi == "mdi:timer-outline")       return "mdi:archive-clock";
    if (mdi == "mdi:calendar" || mdi == "mdi:calendar-today")   return "mdi:archive-clock-outline";
    if (mdi == "mdi:format-list-checks" || mdi == "mdi:format-list-bulleted") return "mdi:checkbox-marked-outline";
    if (mdi == "mdi:weather-fog")                               return "mdi:weather-cloudy";
    if (mdi == "mdi:weather-hail")                              return "mdi:weather-pouring";
    if (mdi == "mdi:weather-snowy-rainy")                       return "mdi:weather-snowy";
    if (mdi == "mdi:weather-lightning-rainy")                   return "mdi:weather-lightning";
    if (mdi == "mdi:home-lightning-bolt")                       return "mdi:solar-panel";
    if (mdi == "mdi:chart-line" || mdi == "mdi:chart-areaspline") return "mdi:gauge";
    if (mdi == "mdi:text-box")                                  return "mdi:application-edit-outline";
    if (mdi == "mdi:garage-open")                               return "mdi:door-open";
    if (mdi == "mdi:power-plug")                                return "mdi:power";
    if (mdi == "mdi:power-plug-off")                            return "mdi:power";
    if (mdi == "mdi:wifi-off")                                  return "mdi:access-point-network-off";
    return "";
}

String getSafeIcon(String mdi) {
    String res = getAutoIcon(mdi);
    if (res != "") return res;
    String alias = mapIconAlias(mdi);
    if (alias != "") {
        res = getAutoIcon(alias);
        if (res != "") return res;
    }
    return String(LV_SYMBOL_DUMMY);
}

String getIconForEntity(String entity_id, String mdi_icon) {
    if (mdi_icon.length() > 0 && mdi_icon.length() <= 4) {
        uint8_t firstByte = (uint8_t)mdi_icon[0];
        if (firstByte == 0xEF || firstByte == 0xF3) {
            return mdi_icon;
        }
    }

    if (mdi_icon.length() > 4) {
        String l = mdi_icon; l.replace(" ", ""); l.trim();
        int start = 0;
        while (start < (int)l.length()) {
            int end = l.indexOf(',', start);
            if (end == -1) end = l.length();
            String single_mdi = l.substring(start, end);
            String found = getAutoIcon(single_mdi);
            if (found == "") {
                String alias = mapIconAlias(single_mdi);
                if (alias != "") found = getAutoIcon(alias);
            }
            if (found != "") return found;
            start = end + 1;
        }
    }

    if (entity_id.startsWith("light."))          return getSafeIcon("mdi:lightbulb");
    if (entity_id.startsWith("switch.") || entity_id.startsWith("input_boolean."))
                                                 return getSafeIcon("mdi:power");
    if (entity_id.startsWith("button.") || entity_id.startsWith("input_button."))
                                                 return getSafeIcon("mdi:play");
    if (entity_id.startsWith("script.") || entity_id.startsWith("automation.") || entity_id.startsWith("scene."))
                                                 return getSafeIcon("mdi:play");
    if (entity_id.startsWith("media_player."))   return getSafeIcon("mdi:television");
    if (entity_id.startsWith("camera."))         return getSafeIcon("mdi:cctv");
    if (entity_id.startsWith("climate."))        return getSafeIcon("mdi:thermometer");
    if (entity_id.startsWith("vacuum."))         return getSafeIcon("mdi:robot-vacuum");
    if (entity_id.startsWith("cover."))          return getSafeIcon("mdi:blinds");
    if (entity_id.startsWith("fan."))            return getSafeIcon("mdi:fan");
    if (entity_id.startsWith("humidifier."))     return getSafeIcon("mdi:air-humidifier");
    if (entity_id.startsWith("water_heater."))   return getSafeIcon("mdi:water-boiler");
    if (entity_id.startsWith("valve."))          return getSafeIcon("mdi:water-circle");
    if (entity_id.startsWith("lawn_mower."))     return getSafeIcon("mdi:mower");
    if (entity_id.startsWith("siren."))          return getSafeIcon("mdi:alarm-light");
    if (entity_id.startsWith("remote."))         return getSafeIcon("mdi:remote");
    if (entity_id.startsWith("update."))         return getSafeIcon("mdi:download-circle");
    if (entity_id.startsWith("lock."))           return getSafeIcon("mdi:lock");
    if (entity_id.startsWith("alarm_control_panel.")) return getSafeIcon("mdi:alarm-panel");
    if (entity_id.startsWith("timer."))          return getSafeIcon("mdi:archive-clock");
    if (entity_id.startsWith("date.") || entity_id.startsWith("time.") || entity_id.startsWith("datetime.") || entity_id.startsWith("input_datetime."))
                                                 return getSafeIcon("mdi:archive-clock-outline");
    if (entity_id.startsWith("todo."))           return getSafeIcon("mdi:checkbox-marked-outline");
    if (entity_id.startsWith("weather."))        return getSafeIcon("mdi:weather-partly-cloudy");
    if (entity_id.startsWith("calendar."))       return getSafeIcon("mdi:archive-clock-outline");
    if (entity_id.startsWith("binary_sensor."))  return getSafeIcon("mdi:power");

    if (entity_id.indexOf("temp") != -1)         return getSafeIcon("mdi:thermometer");
    if (entity_id.indexOf("battery") != -1)      return getSafeIcon("mdi:battery");
    if (entity_id.indexOf("solar") != -1)        return getSafeIcon("mdi:solar-panel");
    if (entity_id.indexOf("power") != -1 || entity_id.indexOf("energy") != -1)
                                                 return getSafeIcon("mdi:lightning-bolt");
    if (entity_id.indexOf("katze") != -1 || entity_id.indexOf("cat") != -1) return getSafeIcon("mdi:cat");
    if (entity_id.indexOf("kaffee") != -1 || entity_id.indexOf("coffee") != -1) return getSafeIcon("mdi:coffee");

    return getSafeIcon("mdi:gauge");
}

HAWidget::HAWidget(lv_obj_t* parent, int tab_idx, String type, String entity, int x, int y, int w, int h, const char* name, const char* mdi, const char* c_on, const char* c_off) {
    this->tab_index = tab_idx; this->type = type; this->kind = HaWidgetKindFromString(type); this->entity_id = entity;
    this->mdi_icon = mdi; this->color_on = c_on; this->color_off = c_off;
    this->widget_name = formatEntityName(entity_id, String(name));
    this->current_state = "init";

    this->icon_align = LV_ALIGN_TOP_MID; this->text_align = LV_ALIGN_BOTTOM_MID; this->state_align = LV_ALIGN_CENTER;
    this->icon_margin = 6; this->text_margin = 6; this->state_margin = 0; this->snap_to_grid = true;

    const HaThemeSpec& sp = HaTheme::spec();

    container = lv_obj_create(parent);
    lv_obj_set_size(container, w, h); lv_obj_set_pos(container, x, y);
    lv_obj_set_style_radius(container, sp.radius, 0);
    lv_obj_set_style_bg_color(container, HaTheme::card(), 0);
    lv_obj_set_style_bg_opa(container, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(container, sp.borderWidth, 0);
    lv_obj_set_style_border_color(container, HaTheme::cardBorder(), 0);
    lv_obj_set_style_shadow_width(container, sp.shadowWidth, 0);
    lv_obj_set_style_shadow_opa(container, sp.shadowWidth > 0 ? (UiTheme::isDark() ? LV_OPA_40 : LV_OPA_10) : LV_OPA_TRANSP, 0);
    lv_obj_set_style_shadow_color(container, lv_color_black(), 0);
    lv_obj_set_style_text_color(container, UiTheme::c().text, 0);
    lv_obj_set_style_pad_all(container, 0, 0);

    // Subtle press feedback
    lv_obj_set_style_bg_opa(container, LV_OPA_80, LV_STATE_PRESSED);

    lv_obj_clear_flag(container, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_clear_flag(container, LV_OBJ_FLAG_SCROLL_CHAIN_HOR);
    if (editModeActive) lv_obj_clear_flag(container, LV_OBJ_FLAG_SCROLL_CHAIN_VER);

    lv_obj_add_flag(container, LV_OBJ_FLAG_PRESS_LOCK);
    lv_obj_add_flag(container, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_event_cb(container, widget_event_cb, LV_EVENT_ALL, this);

    // Optionaler Akzentstreifen links (NordicFlat)
    left_stripe = lv_obj_create(container);
    lv_obj_set_size(left_stripe, sp.leftStripePx > 0 ? sp.leftStripePx : 4, h - 16);
    lv_obj_align(left_stripe, LV_ALIGN_LEFT_MID, 0, 0);
    lv_obj_set_style_radius(left_stripe, 2, 0);
    lv_obj_set_style_border_width(left_stripe, 0, 0);
    lv_obj_clear_flag(left_stripe, LV_OBJ_FLAG_CLICKABLE | LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_flag(left_stripe, LV_OBJ_FLAG_HIDDEN);

    // Icon-Disc (modernes Badge hinter lela_icons 48px)
    icon_disc = lv_obj_create(container);
    lv_obj_set_size(icon_disc, 50, 50);
    const lv_coord_t discRad = (sp.discRadius >= 99) ? LV_RADIUS_CIRCLE : sp.discRadius;
    lv_obj_set_style_radius(icon_disc, discRad, 0);
    lv_obj_set_style_bg_color(icon_disc, HaTheme::control(), 0);
    lv_obj_set_style_bg_opa(icon_disc, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(icon_disc, 0, 0);
    lv_obj_set_style_pad_all(icon_disc, 0, 0);
    lv_obj_clear_flag(icon_disc, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_clear_flag(icon_disc, LV_OBJ_FLAG_CLICKABLE); // Aktiviert nur wenn enableIconDiscToggle(true)

    icon_label = lv_label_create(icon_disc);
    lv_obj_set_style_text_font(icon_label, &lela_icons, 0);
    lv_label_set_text(icon_label, getIconForEntity(entity_id, mdi_icon).c_str());
    lv_obj_center(icon_label);

    name_label = lv_label_create(container);
    lv_label_set_long_mode(name_label, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_align(name_label, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(name_label, &lv_font_montserrat_16, 0);
    lv_label_set_text(name_label, widget_name.c_str());
    lv_obj_set_style_text_color(name_label, UiTheme::c().text, 0);

    sub_label = lv_label_create(container);
    lv_label_set_long_mode(sub_label, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_align(sub_label, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(sub_label, &lv_font_montserrat_12, 0);
    lv_obj_set_style_text_color(sub_label, UiTheme::c().muted, 0);
    lv_obj_add_flag(sub_label, LV_OBJ_FLAG_HIDDEN);

    setSize(w, h);
    all_active_widgets.push_back(this);
}

void* HAWidget::operator new(size_t size) {
    void* p = heap_caps_malloc(size, MALLOC_CAP_SPIRAM);
    if (!p) p = malloc(size);
    if (!p) abort();
    return p;
}

void HAWidget::operator delete(void* p) {
    heap_caps_free(p);
}

HAWidget::~HAWidget() {
    all_active_widgets.erase(std::remove(all_active_widgets.begin(), all_active_widgets.end(), this), all_active_widgets.end());
    if (container && lv_obj_is_valid(container)) {
        lv_obj_remove_event_cb(container, widget_event_cb);
    }
}

void HAWidget::setAlignments(int i_align, int t_align, int s_align, int i_margin, int t_margin, int s_margin) {
    icon_align = i_align; text_align = t_align; state_align = s_align;
    icon_margin = i_margin; text_margin = t_margin; state_margin = s_margin;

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

    apply(icon_disc, icon_align, icon_margin);
    apply(name_label, text_align, text_margin);
}

void HAWidget::setName(String n) {
    widget_name = formatEntityName(entity_id, n);
    if (name_label) lv_label_set_text(name_label, widget_name.c_str());
}

void HAWidget::setMdiIcon(String mdi) {
    mdi_icon = mdi;
    if (icon_label) lv_label_set_text(icon_label, getIconForEntity(entity_id, mdi_icon).c_str());
}

void HAWidget::setColors(String on, String off) {
    color_on = on; color_off = off;
    String old = current_state; current_state = "force_update";
    updateState(old);
}

void HAWidget::setColorAdapt(bool adapt) {
    if (adapt == color_adapt) return;
    color_adapt = adapt;
    String old = current_state; current_state = "force_update";
    updateState(old);
}

void HAWidget::setSize(int w, int h) {
    lv_obj_set_size(container, w, h);
    if (left_stripe) {
        lv_obj_set_height(left_stripe, max(12, h - 18));
    }
    if (name_label) {
        if (w >= 24) {
            lv_obj_set_width(name_label, w - 16);
            lv_obj_set_height(name_label, LV_SIZE_CONTENT);
            lv_obj_set_style_max_height(name_label, 42, 0);
        } else {
            lv_obj_set_width(name_label, LV_PCT(85));
            lv_obj_set_height(name_label, LV_SIZE_CONTENT);
        }
    }
    if (sub_label && w >= 24) {
        lv_obj_set_width(sub_label, w - 16);
    }
    setAlignments(icon_align, text_align, state_align, icon_margin, text_margin, state_margin);
}

void HAWidget::setPosition(int x, int y, bool snap) { this->snap_to_grid = snap; if (snap) lv_obj_align(container, LV_ALIGN_TOP_LEFT, x, y); else lv_obj_set_pos(container, x, y); }
void HAWidget::setSnapToGrid(bool snap) { this->snap_to_grid = snap; }
void HAWidget::setChartConfig(bool show, int w_p, int h_p, int x_ofs, int y_ofs, String c_min, String c_max) { show_chart = show; chart_w_pct = w_p; chart_h_pct = h_p; chart_x_ofs = x_ofs; chart_y_ofs = y_ofs; chart_min = c_min; chart_max = c_max; }

void HAWidget::setTapAction(String domain, String service, String target) { tap_domain = domain; tap_service = service; tap_target = target; }
String HAWidget::getTapDomain() { return tap_domain; }
String HAWidget::getTapService() { return tap_service; }
String HAWidget::getTapTarget() { return tap_target; }

String HAWidget::getEntityId() { return entity_id; } String HAWidget::getType() { return type; } String HAWidget::getName() { return widget_name; }
String HAWidget::getMdiIcon() { return mdi_icon; } String HAWidget::getColorOn() { return color_on; } String HAWidget::getColorOff() { return color_off; }
int HAWidget::getX() { return lv_obj_get_x(container); } int HAWidget::getY() { return lv_obj_get_y(container); }
int HAWidget::getW() { return lv_obj_get_width(container); } int HAWidget::getH() { return lv_obj_get_height(container); }
int HAWidget::getTabIndex() { return tab_index; }
int HAWidget::getIconAlign() { return icon_align; } int HAWidget::getTextAlign() { return text_align; } int HAWidget::getStateAlign() { return state_align; }
int HAWidget::getIconMargin() { return icon_margin; } int HAWidget::getTextMargin() { return text_margin; } int HAWidget::getStateMargin() { return state_margin; }
bool HAWidget::getSnapToGrid() { return snap_to_grid; }
bool HAWidget::getShowChart() { return show_chart; } int HAWidget::getChartWPct() { return chart_w_pct; } int HAWidget::getChartHPct() { return chart_h_pct; }
int HAWidget::getChartXOfs() { return chart_x_ofs; } int HAWidget::getChartYOfs() { return chart_y_ofs; }
String HAWidget::getChartMin() { return chart_min; } String HAWidget::getChartMax() { return chart_max; }
String HAWidget::getMediaContentType() { return ""; } String HAWidget::getMediaContentId() { return ""; }

void HAWidget::updateState(String state) { this->current_state = state; }

bool HAWidget::needsRefresh() {
    const uint32_t v = sourceVersion();
    const bool changed = v != seen_source_version;
    seen_source_version = v;
    return changed;
}

uint32_t HAWidget::sourceVersion() {
    return HaWebsocketLogic_GetEntityVersion(entity_id);
}

void HAWidget::refreshFromCache() {
    const String state = HaWebsocketLogic_GetState(entity_id);
    if (state.length() > 0 || kind == HaWidgetKind::Folder) {
        updateState(state);
    }
}

uint32_t HAWidget::parseColor(const String& hex, uint32_t fallback) {
    if (hex.length() < 2 || hex[0] != '#') return fallback;
    char* end = nullptr;
    const unsigned long v = strtoul(hex.c_str() + 1, &end, 16);
    return (end && *end == '\0') ? (uint32_t)v : fallback;
}

uint32_t HAWidget::effectiveColor(const String& hex, uint32_t fallback) const {
    const uint32_t v = parseColor(hex, 0xFFFFFFFFu);
    if (v == 0xFFFFFFFFu) return HaTheme::themed(fallback);
    return HaTheme::user(v, color_adapt);
}

uint32_t HAWidget::roleColorOnOr(HaColorRole role) const {
    const uint32_t v = parseColor(color_on, 0xFFFFFFFFu);
    if (v != 0xFFFFFFFFu) return HaTheme::user(v, color_adapt);
    return HaTheme::roleColor(role);
}

uint32_t HAWidget::roleColorOffOr(HaColorRole role) const {
    const uint32_t v = parseColor(color_off, 0xFFFFFFFFu);
    if (v != 0xFFFFFFFFu) return HaTheme::user(v, color_adapt);
    return HaTheme::roleColor(role);
}

WidgetSizeClass HAWidget::sizeClass() const {
    const int w = lv_obj_get_width(container);
    const int h = lv_obj_get_height(container);
    if (w >= 260 && h >= 170) return WidgetSizeClass::Large;
    if (w >= 260) return WidgetSizeClass::Wide;
    return WidgetSizeClass::Compact;
}

bool HAWidget::isStateUnavailable(const String& s) {
    return s == "unavailable" || s == "unknown" || s.length() == 0;
}

void HAWidget::applyCardStyle(bool active, uint32_t accentRgb, bool unavailable) {
    if (!container || !lv_obj_is_valid(container)) return;
    const HaThemeSpec& sp = HaTheme::spec();

    if (unavailable) {
        lv_obj_set_style_bg_color(container, HaTheme::unavailableCard(), 0);
        lv_obj_set_style_border_color(container, HaTheme::cardBorder(), 0);
        if (left_stripe) lv_obj_add_flag(left_stripe, LV_OBJ_FLAG_HIDDEN);
        if (icon_disc) lv_obj_set_style_bg_color(icon_disc, HaTheme::control(), 0);
        if (icon_label) {
            lv_obj_set_style_text_color(icon_label, UiTheme::c().muted, 0);
            lv_obj_set_style_text_opa(icon_label, LV_OPA_50, 0);
        }
        if (name_label) lv_obj_set_style_text_color(name_label, UiTheme::c().muted, 0);
        return;
    }

    if (name_label) lv_obj_set_style_text_color(name_label, UiTheme::c().text, 0);
    if (icon_label) lv_obj_set_style_text_opa(icon_label, LV_OPA_COVER, 0);

    if (active) {
        lv_obj_set_style_bg_color(container, HaTheme::cardOn(accentRgb), 0);
        lv_obj_set_style_border_color(container, HaTheme::cardBorderOn(accentRgb), 0);
        if (left_stripe) {
            if (sp.leftStripePx > 0) {
                lv_obj_set_style_bg_color(left_stripe, lv_color_hex(accentRgb), 0);
                lv_obj_clear_flag(left_stripe, LV_OBJ_FLAG_HIDDEN);
            } else {
                lv_obj_add_flag(left_stripe, LV_OBJ_FLAG_HIDDEN);
            }
        }
        if (icon_disc) lv_obj_set_style_bg_color(icon_disc, HaTheme::iconDiscBg(accentRgb, true), 0);
        if (icon_label) lv_obj_set_style_text_color(icon_label, lv_color_hex(accentRgb), 0);
    } else {
        lv_obj_set_style_bg_color(container, HaTheme::cardOff(), 0);
        lv_obj_set_style_border_color(container, HaTheme::cardBorder(), 0);
        if (left_stripe) lv_obj_add_flag(left_stripe, LV_OBJ_FLAG_HIDDEN);
        if (icon_disc) lv_obj_set_style_bg_color(icon_disc, HaTheme::iconDiscBg(accentRgb, false), 0);
        if (icon_label) lv_obj_set_style_text_color(icon_label, lv_color_hex(accentRgb), 0);
    }
}

void HAWidget::setIconVisible(bool visible) {
    if (icon_disc) {
        if (visible) lv_obj_clear_flag(icon_disc, LV_OBJ_FLAG_HIDDEN);
        else         lv_obj_add_flag(icon_disc, LV_OBJ_FLAG_HIDDEN);
    }
    if (icon_label) {
        if (visible) lv_obj_clear_flag(icon_label, LV_OBJ_FLAG_HIDDEN);
        else         lv_obj_add_flag(icon_label, LV_OBJ_FLAG_HIDDEN);
    }
}

void HAWidget::setSubText(const String& txt, uint32_t colHex) {
    if (!sub_label) return;
    if (txt.length() == 0) {
        lv_obj_add_flag(sub_label, LV_OBJ_FLAG_HIDDEN);
        return;
    }
    lv_label_set_text(sub_label, txt.c_str());
    lv_obj_set_style_text_color(sub_label, (colHex == 0xFFFFFFFFu) ? UiTheme::c().muted : lv_color_hex(colHex), 0);
    lv_obj_clear_flag(sub_label, LV_OBJ_FLAG_HIDDEN);
}

void HAWidget::icon_disc_event_cb(lv_event_t * e) {
    HAWidget* w = (HAWidget*)lv_event_get_user_data(e);
    if (!w || !w->icon_disc_toggle) return;
    if (HAWidget::editModeActive) {
        // Im Edit-Modus an Container weiterreichen
        if (lv_event_get_code(e) == LV_EVENT_SHORT_CLICKED && HAWidget::onEditRequested) {
            HAWidget::onEditRequested(w);
        }
        return;
    }
    if (lv_event_get_code(e) == LV_EVENT_SHORT_CLICKED) {
        lv_indev_t* indev = lv_indev_get_act();
        if (indev && lv_indev_get_gesture_dir(indev) != LV_DIR_NONE) return;
        w->onIconClick();
    }
}

void HAWidget::enableIconDiscToggle(bool enable) {
    icon_disc_toggle = enable;
    if (!icon_disc) return;
    if (enable) {
        if (HAWidget::editModeActive) {
            lv_obj_add_flag(icon_disc, LV_OBJ_FLAG_USER_4);
            lv_obj_clear_flag(icon_disc, LV_OBJ_FLAG_CLICKABLE);
        } else {
            lv_obj_clear_flag(icon_disc, LV_OBJ_FLAG_USER_4);
            lv_obj_add_flag(icon_disc, LV_OBJ_FLAG_CLICKABLE);
        }
        lv_obj_clear_flag(icon_disc, LV_OBJ_FLAG_EVENT_BUBBLE);
        lv_obj_add_event_cb(icon_disc, icon_disc_event_cb, LV_EVENT_SHORT_CLICKED, this);
    } else {
        lv_obj_clear_flag(icon_disc, LV_OBJ_FLAG_USER_4);
        lv_obj_clear_flag(icon_disc, LV_OBJ_FLAG_CLICKABLE);
        lv_obj_add_flag(icon_disc, LV_OBJ_FLAG_EVENT_BUBBLE);
    }
}

bool HAWidget::runTapAction() {
    if (tap_domain.length() == 0 || tap_service.length() == 0) return false;
    const String target = (tap_target.length() > 0) ? tap_target : entity_id;
    HaWebsocketLogic_CallService(tap_domain, tap_service, target);
    return true;
}

std::vector<String> HAWidget::optionsOrBaked() {
    std::vector<String> opts = HaWebsocketLogic_GetOptions(entity_id);
    if (!opts.empty() || baked_options.length() == 0) return opts;
    int start = 0;
    while (start < (int)baked_options.length()) {
        int end = baked_options.indexOf(',', start);
        if (end == -1) end = baked_options.length();
        opts.push_back(baked_options.substring(start, end));
        start = end + 1;
    }
    return opts;
}

void HAWidget::holdRemoteUpdates(uint32_t ms) {
    hold_remote_until = millis() + ms;
    refresh_after_hold = true;
}

bool HAWidget::remoteUpdatesHeld() const {
    return (int32_t)(hold_remote_until - millis()) > 0;
}

void HAWidget::beginPendingFeedback(uint32_t timeoutMs) {
    pending_feedback = true;
    pending_from_state = current_state;
    if (icon_label) lv_obj_set_style_text_opa(icon_label, LV_OPA_50, 0);
    holdRemoteUpdates(timeoutMs);
}

bool HAWidget::pendingFeedbackBlocks(const String& state) {
    if (!pending_feedback) return false;
    if (remoteUpdatesHeld() && state == pending_from_state) return true;
    pending_feedback = false;
    hold_remote_until = millis();
    refresh_after_hold = false;
    return false;
}

bool HAWidget::refreshAfterHoldDue() {
    if (!refresh_after_hold || remoteUpdatesHeld()) return false;
    refresh_after_hold = false;
    return true;
}

static void clampToParent(lv_obj_t* box, lv_coord_t& x, lv_coord_t& y) {
    lv_obj_t* parent = lv_obj_get_parent(box);
    const lv_coord_t maxX = parent ? lv_obj_get_content_width(parent) - lv_obj_get_width(box) : x;
    if (x > maxX) x = maxX;
    if (x < 0) x = 0;
    if (y < 0) y = 0;
}

void HAWidget::widget_event_cb(lv_event_t * e) {
    lv_event_code_t code = lv_event_get_code(e);
    HAWidget * widget = (HAWidget *)lv_event_get_user_data(e);
    if (!widget) return;

    if (code == LV_EVENT_SHORT_CLICKED) {
        lv_indev_t* indev = lv_indev_get_act();
        if (indev && lv_indev_get_gesture_dir(indev) != LV_DIR_NONE) return;
    }

    if (HAWidget::editModeActive) {
        lv_obj_t * box = widget->container;
        if (!box) return;

        if (code == LV_EVENT_PRESSED) { widget_is_dragging = false; lv_obj_move_foreground(box); }
        else if (code == LV_EVENT_LONG_PRESSED) { widget_is_dragging = true; }
        else if (code == LV_EVENT_PRESSING) {
            if (widget_is_dragging) {
                lv_indev_t * indev = lv_indev_get_act();
                if (indev == NULL) return;
                lv_point_t vect; lv_indev_get_vect(indev, &vect);
                lv_coord_t x = lv_obj_get_x(box) + vect.x;
                lv_coord_t y = lv_obj_get_y(box) + vect.y;
                clampToParent(box, x, y);
                lv_obj_set_pos(box, x, y);
            }
        }
        else if (code == LV_EVENT_SHORT_CLICKED) {
            if (widget->getKind() == HaWidgetKind::Folder) {
                widget->onClick();
            } else if (onEditRequested) {
                onEditRequested(widget);
            }
        }
        else if (code == LV_EVENT_RELEASED) {
            if (widget_is_dragging) {
                widget_is_dragging = false;
                if (widget->getSnapToGrid()) {
                    lv_coord_t nx = round(lv_obj_get_x(box) / 10.0) * 10;
                    lv_coord_t ny = round(lv_obj_get_y(box) / 10.0) * 10;
                    clampToParent(box, nx, ny);
                    lv_obj_set_pos(box, nx, ny);
                }
                if (onDeleteRequested) onDeleteRequested(widget);
            }
        }
    } else {
        if (code == LV_EVENT_SHORT_CLICKED) {
            widget->onClick();
        }
        else if (code == LV_EVENT_LONG_PRESSED) {
            if (widget->getKind() == HaWidgetKind::Light && widget->getEntityId().startsWith("light.") && HAWidget::onLightControlRequested) {
                if (HaWebsocketLogic_SupportsBrightness(widget->getEntityId()) || HaWebsocketLogic_SupportsColor(widget->getEntityId()) || HaWebsocketLogic_SupportsColorTemp(widget->getEntityId())) {
                    HAWidget::onLightControlRequested(widget);
                }
            } else if ((widget->getKind() == HaWidgetKind::MediaPlayer || widget->getKind() == HaWidgetKind::MediaItem) && HAWidget::onMediaControlRequested) {
                HAWidget::onMediaControlRequested(widget);
            } else if (widget->getKind() == HaWidgetKind::Vacuum && HAWidget::onVacuumControlRequested) {
                HAWidget::onVacuumControlRequested(widget);
            }
        }
    }
}

// =========================================================
// LIGHT WIDGET (Modern: Icon-Disc-Tap = Toggle, Kachel = Dialog, Helligkeitsbalken)
// =========================================================
static const uint32_t TOGGLE_CONFIRM_TIMEOUT_MS = 5000;
static const uint32_t ACTION_FEEDBACK_MS        = 1500;

HALightWidget::HALightWidget(lv_obj_t* parent, int tab_idx, String type, String entity, int x, int y, int w, int h, const char* name, const char* mdi_icon, const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {
    lv_label_set_text(icon_label, getIconForEntity(entity, mdi_icon).c_str());

    if (entity.startsWith("light.")) {
        enableIconDiscToggle(true);

        bri_badge = lv_label_create(container);
        lv_obj_set_style_text_font(bri_badge, &lv_font_montserrat_12, 0);
        lv_obj_align(bri_badge, LV_ALIGN_TOP_RIGHT, -10, 10);
        lv_obj_add_flag(bri_badge, LV_OBJ_FLAG_HIDDEN);

        bri_bar = lv_bar_create(container);
        lv_bar_set_range(bri_bar, 0, 100);
        lv_obj_set_style_bg_color(bri_bar, HaTheme::track(), LV_PART_MAIN);
        lv_obj_set_style_radius(bri_bar, LV_RADIUS_CIRCLE, LV_PART_MAIN);
        lv_obj_set_style_radius(bri_bar, LV_RADIUS_CIRCLE, LV_PART_INDICATOR);
        lv_obj_clear_flag(bri_bar, LV_OBJ_FLAG_CLICKABLE);
        lv_obj_add_flag(bri_bar, LV_OBJ_FLAG_HIDDEN);
    }
    relayoutLight();
    updateState("unknown");
}

void HALightWidget::relayoutLight() {
    if (!bri_bar) return;
    const int w = getW();
    if (sizeClass() != WidgetSizeClass::Compact) {
        lv_obj_set_size(bri_bar, max(60, w - 28), 6);
        lv_obj_align(bri_bar, LV_ALIGN_BOTTOM_MID, 0, -8);
    }
}

void HALightWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    relayoutLight();
}

void HALightWidget::updateState(String state) {
    if (pendingFeedbackBlocks(state)) return;

    const int bri = entity_id.startsWith("light.") ? HaWebsocketLogic_GetBrightness(entity_id) : -1;
    const uint32_t c_on_val = roleColorOnOr(HaColorRole::Light);
    const uint32_t c_off_val = roleColorOffOr(HaColorRole::Neutral);

    HAWidget::updateState(state);

    const bool unavail = (state == "unavailable");
    const bool active = (state == "on" || state == "open");
    applyCardStyle(active, active ? c_on_val : c_off_val, unavail);

    if (bri_badge) {
        if (active && bri >= 0) {
            const int pct = (int)((bri / 255.0f) * 100.0f + 0.5f);
            lv_label_set_text_fmt(bri_badge, "%d%%", pct);
            lv_obj_set_style_text_color(bri_badge, lv_color_hex(c_on_val), 0);
            lv_obj_clear_flag(bri_badge, LV_OBJ_FLAG_HIDDEN);
            if (bri_bar && sizeClass() != WidgetSizeClass::Compact) {
                lv_bar_set_value(bri_bar, pct, LV_ANIM_OFF);
                lv_obj_set_style_bg_color(bri_bar, lv_color_hex(c_on_val), LV_PART_INDICATOR);
                lv_obj_clear_flag(bri_bar, LV_OBJ_FLAG_HIDDEN);
            } else if (bri_bar) {
                lv_obj_add_flag(bri_bar, LV_OBJ_FLAG_HIDDEN);
            }
        } else {
            lv_obj_add_flag(bri_badge, LV_OBJ_FLAG_HIDDEN);
            if (bri_bar) lv_obj_add_flag(bri_bar, LV_OBJ_FLAG_HIDDEN);
        }
    }
}

void HALightWidget::onIconClick() {
    if (runTapAction()) {
        beginPendingFeedback(ACTION_FEEDBACK_MS);
        return;
    }
    beginPendingFeedback(TOGGLE_CONFIRM_TIMEOUT_MS);
    int dotIdx = entity_id.indexOf('.');
    String domain = (dotIdx != -1) ? entity_id.substring(0, dotIdx) : "homeassistant";
    HaWebsocketLogic_CallService(domain, "toggle", entity_id);
}

void HALightWidget::onClick() {
    if (entity_id.startsWith("light.") && HAWidget::onLightControlRequested) {
        if (HaWebsocketLogic_SupportsBrightness(entity_id) ||
            HaWebsocketLogic_SupportsColor(entity_id) ||
            HaWebsocketLogic_SupportsColorTemp(entity_id)) {
            HAWidget::onLightControlRequested(this);
            return;
        }
    }
    onIconClick();
}

// =========================================================
// ACTION WIDGET
// =========================================================
HAActionWidget::HAActionWidget(lv_obj_t* parent, int tab_idx, String type, String entity, int x, int y, int w, int h, const char* name, const char* mdi_icon, const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {
    lv_label_set_text(icon_label, getIconForEntity(entity, mdi_icon).c_str());
    updateState("unknown");
}

void HAActionWidget::updateState(String state) {
    if (pendingFeedbackBlocks(state)) return;
    if (this->current_state == state && lv_obj_get_style_text_opa(icon_label, 0) == 255) {
        return;
    }
    this->current_state = state;
    const uint32_t c_on_val = roleColorOnOr(HaColorRole::Action);
    applyCardStyle(false, c_on_val, state == "unavailable");
}

void HAActionWidget::onClick() {
    beginPendingFeedback(ACTION_FEEDBACK_MS);
    if (!runTapAction()) {
        int dotIdx = entity_id.indexOf('.');
        String domain = (dotIdx != -1) ? entity_id.substring(0, dotIdx) : "homeassistant";
        String service = "turn_on";
        if (domain == "button" || domain == "input_button") service = "press";
        else if (domain == "automation") service = "trigger";
        HaWebsocketLogic_CallService(domain, service, entity_id);
    }
}
