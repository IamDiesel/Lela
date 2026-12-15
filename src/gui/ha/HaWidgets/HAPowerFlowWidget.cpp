#include "HAPowerFlowWidget.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "I18n.h"
#include <math.h>

static constexpr float ACTIVE_THRESHOLD_W = 5.0f;

HAPowerFlowWidget::HAPowerFlowWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                                     int x, int y, int w, int h,
                                     const char* name, const char* mdi_icon,
                                     const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi_icon, c_on, c_off) {
    setIconVisible(false);
    if (name_label) lv_obj_add_flag(name_label, LV_OBJ_FLAG_HIDDEN);
    buildUI();
    applyCardStyle(false, HaTheme::roleColor(HaColorRole::Sensor), false);
    refreshFromCache();
}

String HAPowerFlowWidget::slotEntity(Slot s) const {
    const size_t idx = (size_t)s;
    if (idx < extra_entities.size()) {
        String id = extra_entities[idx];
        id.trim();
        if (id.indexOf('.') > 0) return id;
    }

    bool anyExtra = false;
    for (const String& ex : extra_entities) {
        String t = ex;
        t.trim();
        if (t.indexOf('.') > 0) {
            anyExtra = true;
            break;
        }
    }

    if (!anyExtra && entity_id.indexOf('.') > 0) {
        String low = entity_id;
        low.toLowerCase();
        const bool looksGrid = (low.indexOf("grid") >= 0 || low.indexOf("netz") >= 0 || low.indexOf("meter") >= 0);
        if (looksGrid && s == SlotGrid) return entity_id;
        if (!looksGrid && s == SlotSolar) return entity_id;
    }
    return "";
}

bool HAPowerFlowWidget::hasConsumers() const {
    return slotEntity(SlotConsumer1).length() > 0 || slotEntity(SlotConsumer2).length() > 0;
}

float HAPowerFlowWidget::readPowerWatts(const String& eid, bool& valid) {
    valid = false;
    if (eid.length() == 0) return 0.0f;
    const String st = HaWebsocketLogic_GetState(eid);
    float val = 0.0f;
    if (!HAWidget::parseNumber(st, val) || !isfinite(val)) return 0.0f;

    String unit = HaWebsocketLogic_GetUnit(eid);
    unit.trim();
    if (unit.equalsIgnoreCase("kw"))      val *= 1000.0f;
    else if (unit.equalsIgnoreCase("mw")) {
        // Unterscheidung mW vs MW anhand Gross-/Kleinschreibung
        if (unit.startsWith("M")) val *= 1000000.0f;
        else                      val *= 0.001f;
    }
    valid = true;
    return val;
}

String HAPowerFlowWidget::formatWatts(float watts) {
    if (!isfinite(watts)) return "--";
    const float absW = fabsf(watts);
    char buf[24];
    if (absW < 1000.0f) {
        snprintf(buf, sizeof(buf), "%d W", (int)lroundf(absW));
    } else {
        snprintf(buf, sizeof(buf), "%.2f kW", absW / 1000.0f);
    }
    return String(buf);
}

uint32_t HAPowerFlowWidget::sourceVersion() {
    uint32_t sum = 0;
    for (uint8_t s = 0; s < SlotCount; s++) {
        const String eid = slotEntity((Slot)s);
        if (eid.length() > 0) sum += HaWebsocketLogic_GetEntityVersion(eid);
    }
    return sum;
}

void HAPowerFlowWidget::destroyVisuals() {
    auto del = [](lv_obj_t*& o) {
        if (o && lv_obj_is_valid(o)) lv_obj_del_async(o);
        o = nullptr;
    };
    for (uint8_t i = 0; i < LinkCount; i++) {
        del(links[i].line);
        del(links[i].arrow);
    }
    for (uint8_t s = 0; s < SlotCount; s++) {
        del(nodes[s].box);
        nodes[s].titleLbl = nullptr;
        nodes[s].valLbl = nullptr;
    }
}

void HAPowerFlowWidget::buildUI() {
    if (!container || !lv_obj_is_valid(container)) return;

    // Linien zuerst anlegen, damit die Knoten-Boxen darueber liegen
    for (uint8_t i = 0; i < LinkCount; i++) {
        links[i].line = lv_line_create(container);
        lv_obj_set_style_line_rounded(links[i].line, true, 0);
        lv_obj_set_style_line_width(links[i].line, 2, 0);
        lv_obj_set_style_line_color(links[i].line, HaTheme::track(), 0);
        lv_obj_clear_flag(links[i].line, LV_OBJ_FLAG_CLICKABLE);
        lv_obj_add_flag(links[i].line, LV_OBJ_FLAG_EVENT_BUBBLE);

        links[i].arrow = lv_line_create(container);
        lv_obj_set_style_line_rounded(links[i].arrow, true, 0);
        lv_obj_set_style_line_width(links[i].arrow, 2, 0);
        lv_obj_set_style_line_color(links[i].arrow, HaTheme::track(), 0);
        lv_obj_clear_flag(links[i].arrow, LV_OBJ_FLAG_CLICKABLE);
        lv_obj_add_flag(links[i].arrow, LV_OBJ_FLAG_EVENT_BUBBLE | LV_OBJ_FLAG_HIDDEN);
    }

    const UiColors& uc = UiTheme::c();
    for (uint8_t s = 0; s < SlotCount; s++) {
        NodeUI& n = nodes[s];
        n.box = lv_obj_create(container);
        lv_obj_set_style_radius(n.box, 10, 0);
        lv_obj_set_style_bg_color(n.box, uc.surface2, 0);
        lv_obj_set_style_bg_opa(n.box, LV_OPA_COVER, 0);
        lv_obj_set_style_border_width(n.box, 1, 0);
        lv_obj_set_style_border_color(n.box, HaTheme::cardBorder(), 0);
        lv_obj_set_style_pad_all(n.box, 3, 0);
        lv_obj_clear_flag(n.box, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);
        lv_obj_add_flag(n.box, LV_OBJ_FLAG_EVENT_BUBBLE);

        n.titleLbl = lv_label_create(n.box);
        lv_obj_set_style_text_font(n.titleLbl, &lv_font_montserrat_12, 0);
        lv_obj_set_style_text_color(n.titleLbl, uc.muted, 0);
        lv_label_set_long_mode(n.titleLbl, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_align(n.titleLbl, LV_TEXT_ALIGN_CENTER, 0);

        n.valLbl = lv_label_create(n.box);
        lv_obj_set_style_text_font(n.valLbl, &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(n.valLbl, uc.text, 0);
        lv_label_set_long_mode(n.valLbl, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_align(n.valLbl, LV_TEXT_ALIGN_CENTER, 0);
    }

    layoutVisuals();
}

void HAPowerFlowWidget::setLinkGeometry(LinkIndex idx, int x1, int y1, int x2, int y2) {
    LinkUI& l = links[idx];
    l.pts[0] = {(lv_coord_t)x1, (lv_coord_t)y1};
    l.pts[1] = {(lv_coord_t)x2, (lv_coord_t)y2};
    if (l.line) {
        lv_line_set_points(l.line, l.pts, 2);
        lv_obj_clear_flag(l.line, LV_OBJ_FLAG_HIDDEN);
    }
}

void HAPowerFlowWidget::updateLinkStyle(LinkIndex idx, bool active, bool forward, uint32_t colorRgb, float watts) {
    LinkUI& l = links[idx];
    if (!l.line || !l.arrow) return;

    if (lv_obj_has_flag(l.line, LV_OBJ_FLAG_HIDDEN)) {
        lv_obj_add_flag(l.arrow, LV_OBJ_FLAG_HIDDEN);
        return;
    }

    if (!active) {
        lv_obj_set_style_line_width(l.line, 2, 0);
        lv_obj_set_style_line_color(l.line, HaTheme::track(), 0);
        lv_obj_add_flag(l.arrow, LV_OBJ_FLAG_HIDDEN);
        return;
    }

    const float absW = fabsf(watts);
    const lv_coord_t width = (absW >= 3000.0f) ? 5 : (absW >= 1000.0f ? 4 : 3);
    const lv_color_t col = lv_color_hex(colorRgb);
    lv_obj_set_style_line_width(l.line, width, 0);
    lv_obj_set_style_line_color(l.line, col, 0);

    const float sx = (float)(forward ? l.pts[0].x : l.pts[1].x);
    const float sy = (float)(forward ? l.pts[0].y : l.pts[1].y);
    const float ex = (float)(forward ? l.pts[1].x : l.pts[0].x);
    const float ey = (float)(forward ? l.pts[1].y : l.pts[0].y);
    const float dx = ex - sx;
    const float dy = ey - sy;
    const float len = sqrtf(dx * dx + dy * dy);
    if (len < 12.0f) {
        lv_obj_add_flag(l.arrow, LV_OBJ_FLAG_HIDDEN);
        return;
    }

    const float ux = dx / len;
    const float uy = dy / len;
    const float px = -uy;
    const float py = ux;

    // Pfeilspitze mittig leicht Richtung Ziel
    const float tipX = sx + dx * 0.62f;
    const float tipY = sy + dy * 0.62f;
    const float arm  = 6.0f;

    l.arrowPts[0] = {(lv_coord_t)lroundf(tipX - ux * arm + px * (arm * 0.75f)),
                     (lv_coord_t)lroundf(tipY - uy * arm + py * (arm * 0.75f))};
    l.arrowPts[1] = {(lv_coord_t)lroundf(tipX), (lv_coord_t)lroundf(tipY)};
    l.arrowPts[2] = {(lv_coord_t)lroundf(tipX - ux * arm - px * (arm * 0.75f)),
                     (lv_coord_t)lroundf(tipY - uy * arm - py * (arm * 0.75f))};

    lv_line_set_points(l.arrow, l.arrowPts, 3);
    lv_obj_set_style_line_width(l.arrow, width, 0);
    lv_obj_set_style_line_color(l.arrow, col, 0);
    lv_obj_clear_flag(l.arrow, LV_OBJ_FLAG_HIDDEN);
}

void HAPowerFlowWidget::layoutVisuals() {
    if (!container || !lv_obj_is_valid(container)) return;
    const int w = getW();
    const int h = getH();
    const WidgetSizeClass sc = sizeClass();

    const bool hasC1 = slotEntity(SlotConsumer1).length() > 0;
    const bool hasC2 = slotEntity(SlotConsumer2).length() > 0;
    const bool showConsumers = (sc != WidgetSizeClass::Compact) && (hasC1 || hasC2);

    auto placeNode = [&](Slot s, int x, int y, int bw, int bh, const lv_font_t* valFont) {
        NodeUI& n = nodes[s];
        if (!n.box) return;
        lv_obj_clear_flag(n.box, LV_OBJ_FLAG_HIDDEN);
        lv_obj_set_size(n.box, bw, bh);
        lv_obj_set_pos(n.box, x, y);
        lv_obj_set_width(n.titleLbl, max(24, bw - 8));
        lv_obj_align(n.titleLbl, LV_ALIGN_TOP_MID, 0, 2);
        lv_obj_set_width(n.valLbl, max(24, bw - 8));
        lv_obj_set_style_text_font(n.valLbl, valFont, 0);
        lv_obj_align(n.valLbl, LV_ALIGN_BOTTOM_MID, 0, -3);
    };

    if (sc == WidgetSizeClass::Compact) {
        for (uint8_t i = 0; i < LinkCount; i++) {
            if (links[i].line) lv_obj_add_flag(links[i].line, LV_OBJ_FLAG_HIDDEN);
            if (links[i].arrow) lv_obj_add_flag(links[i].arrow, LV_OBJ_FLAG_HIDDEN);
        }
        lv_obj_add_flag(nodes[SlotConsumer1].box, LV_OBJ_FLAG_HIDDEN);
        lv_obj_add_flag(nodes[SlotConsumer2].box, LV_OBJ_FLAG_HIDDEN);

        const int pad = 8;
        const int gap = 6;
        const int bw = max(44, (w - 2 * pad - gap) / 2);
        const int bh = max(32, (h - 2 * pad - gap) / 2);
        placeNode(SlotSolar,   pad,            pad,            bw, bh, &lv_font_montserrat_14);
        placeNode(SlotGrid,    pad + bw + gap, pad,            bw, bh, &lv_font_montserrat_14);
        placeNode(SlotBattery, pad,            pad + bh + gap, bw, bh, &lv_font_montserrat_14);
        placeNode(SlotHome,    pad + bw + gap, pad + bh + gap, bw, bh, &lv_font_montserrat_14);
        return;
    }

    if (sc == WidgetSizeClass::Wide) {
        // Kompaktes 2-Reihen-Flussdiagramm fuer breite, niedrige Kacheln
        const int pad = 10;
        const int cols = showConsumers ? 3 : 2;
        const int bw = min(116, max(72, (w - 2 * pad - (cols - 1) * 28) / cols));
        const int bh = max(36, (h - 2 * pad - 8) / 2);
        const int yTop = pad;
        const int yBot = h - pad - bh;

        const int xLeft = pad;
        const int xMid  = showConsumers ? ((w - bw) / 2) : (w - pad - bw);
        const int xRight = w - pad - bw;

        placeNode(SlotSolar,   xLeft, yTop, bw, bh, &lv_font_montserrat_14);
        placeNode(SlotGrid,    xLeft, yBot, bw, bh, &lv_font_montserrat_14);
        placeNode(SlotHome,    xMid,  yTop, bw, bh, &lv_font_montserrat_14);
        placeNode(SlotBattery, xMid,  yBot, bw, bh, &lv_font_montserrat_14);

        const int homeCx = xMid + bw / 2;
        const int homeCy = yTop + bh / 2;

        setLinkGeometry(LinkSolarHome,   xLeft + bw, yTop + bh / 2, xMid, yTop + bh / 2);
        setLinkGeometry(LinkGridHome,    xLeft + bw, yBot + bh / 2, xMid, yTop + bh / 2);
        setLinkGeometry(LinkBatteryHome, homeCx,     yBot,            homeCx, yTop + bh);

        if (hasC1) {
            placeNode(SlotConsumer1, xRight, yTop, bw, bh, &lv_font_montserrat_12);
            setLinkGeometry(LinkHomeC1, xMid + bw, homeCy, xRight, yTop + bh / 2);
        } else {
            lv_obj_add_flag(nodes[SlotConsumer1].box, LV_OBJ_FLAG_HIDDEN);
            if (links[LinkHomeC1].line) lv_obj_add_flag(links[LinkHomeC1].line, LV_OBJ_FLAG_HIDDEN);
        }
        if (hasC2) {
            placeNode(SlotConsumer2, xRight, yBot, bw, bh, &lv_font_montserrat_12);
            setLinkGeometry(LinkHomeC2, xMid + bw, homeCy, xRight, yBot + bh / 2);
        } else {
            lv_obj_add_flag(nodes[SlotConsumer2].box, LV_OBJ_FLAG_HIDDEN);
            if (links[LinkHomeC2].line) lv_obj_add_flag(links[LinkHomeC2].line, LV_OBJ_FLAG_HIDDEN);
        }
        return;
    }

    // Large: Kreuz-Diagramm (Solar oben, Netz links, Haus Mitte, Akku unten, Verbraucher rechts)
    const int pad = 12;
    const int bw = showConsumers ? min(116, max(76, (w - 2 * pad - 60) / 3))
                                 : min(132, max(82, (w - 2 * pad - 48) / 3));
    const int bh = min(54, max(40, (h - 2 * pad - 36) / 3));

    const int cx = showConsumers ? (w / 2) : ((w + bw / 2) / 2 - bw / 4);
    const int cy = h / 2;

    const int solarX = cx - bw / 2;
    const int solarY = pad;
    const int batX   = cx - bw / 2;
    const int batY   = h - pad - bh;
    const int homeX  = cx - bw / 2;
    const int homeY  = cy - bh / 2;
    const int gridX  = pad;
    const int gridY  = cy - bh / 2;

    placeNode(SlotSolar,   solarX, solarY, bw, bh, &lv_font_montserrat_16);
    placeNode(SlotGrid,    gridX,  gridY,  bw, bh, &lv_font_montserrat_16);
    placeNode(SlotHome,    homeX,  homeY,  bw, bh, &lv_font_montserrat_16);
    placeNode(SlotBattery, batX,   batY,   bw, bh, &lv_font_montserrat_16);

    setLinkGeometry(LinkSolarHome,   cx,           solarY + bh, cx,     homeY);
    setLinkGeometry(LinkGridHome,    gridX + bw,   cy,          homeX,  cy);
    setLinkGeometry(LinkBatteryHome, cx,           batY,        cx,     homeY + bh);

    const int rightX = w - pad - bw;
    if (hasC1) {
        const int c1Y = hasC2 ? (cy - bh - 8) : (cy - bh / 2);
        placeNode(SlotConsumer1, rightX, c1Y, bw, bh, &lv_font_montserrat_14);
        setLinkGeometry(LinkHomeC1, homeX + bw, cy, rightX, c1Y + bh / 2);
    } else {
        lv_obj_add_flag(nodes[SlotConsumer1].box, LV_OBJ_FLAG_HIDDEN);
        if (links[LinkHomeC1].line) lv_obj_add_flag(links[LinkHomeC1].line, LV_OBJ_FLAG_HIDDEN);
    }

    if (hasC2) {
        const int c2Y = hasC1 ? (cy + 8) : (cy - bh / 2);
        placeNode(SlotConsumer2, rightX, c2Y, bw, bh, &lv_font_montserrat_14);
        setLinkGeometry(LinkHomeC2, homeX + bw, cy, rightX, c2Y + bh / 2);
    } else {
        lv_obj_add_flag(nodes[SlotConsumer2].box, LV_OBJ_FLAG_HIDDEN);
        if (links[LinkHomeC2].line) lv_obj_add_flag(links[LinkHomeC2].line, LV_OBJ_FLAG_HIDDEN);
    }
}

void HAPowerFlowWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    layoutVisuals();
    updateValues();
}

void HAPowerFlowWidget::setAlignments(int i_align, int t_align, int s_align,
                                      int i_margin, int t_margin, int s_margin) {
    HAWidget::setAlignments(i_align, t_align, s_align, i_margin, t_margin, s_margin);
    layoutVisuals();
}

void HAPowerFlowWidget::setExtraEntities(const std::vector<String>& ents) {
    HAWidget::setExtraEntities(ents);
    layoutVisuals();
    refreshFromCache();
}

void HAPowerFlowWidget::updateState(String state) {
    HAWidget::updateState(state);
    refreshFromCache();
}

void HAPowerFlowWidget::refreshFromCache() {
    updateValues();
}

void HAPowerFlowWidget::updateValues() {
    if (!container || !lv_obj_is_valid(container)) return;

    bool solarOk = false, gridOk = false, batOk = false, homeOk = false;
    bool c1Ok = false, c2Ok = false;

    const float solarW = readPowerWatts(slotEntity(SlotSolar), solarOk);
    const float gridW  = readPowerWatts(slotEntity(SlotGrid), gridOk);
    const float batW   = readPowerWatts(slotEntity(SlotBattery), batOk);
    float homeW        = readPowerWatts(slotEntity(SlotHome), homeOk);
    const float c1W    = readPowerWatts(slotEntity(SlotConsumer1), c1Ok);
    const float c2W    = readPowerWatts(slotEntity(SlotConsumer2), c2Ok);

    if (!homeOk) {
        homeW = fmaxf(0.0f, (solarOk ? solarW : 0.0f) + (gridOk ? gridW : 0.0f) + (batOk ? batW : 0.0f));
        homeOk = (solarOk || gridOk || batOk);
    }

    const uint32_t colOk     = HaTheme::roleColor(HaColorRole::Ok);
    const uint32_t colAlert  = HaTheme::roleColor(HaColorRole::Alert);
    const uint32_t colHeat   = HaTheme::roleColor(HaColorRole::Heat);
    const uint32_t colSensor = HaTheme::roleColor(HaColorRole::Sensor);
    const uint32_t colCool   = HaTheme::roleColor(HaColorRole::Cool);
    const lv_color_t mutedBorder = HaTheme::cardBorder();

    auto styleNode = [&](Slot s, const String& title, const String& valText, bool active, uint32_t colRgb) {
        NodeUI& n = nodes[s];
        if (!n.box || lv_obj_has_flag(n.box, LV_OBJ_FLAG_HIDDEN)) return;
        lv_label_set_text(n.titleLbl, title.c_str());
        lv_label_set_text(n.valLbl, valText.c_str());
        if (active) {
            lv_obj_set_style_border_color(n.box, lv_color_hex(colRgb), 0);
            lv_obj_set_style_text_color(n.valLbl, lv_color_hex(colRgb), 0);
        } else {
            lv_obj_set_style_border_color(n.box, mutedBorder, 0);
            lv_obj_set_style_text_color(n.valLbl, UiTheme::c().text, 0);
        }
    };

    // Solar
    const bool solarActive = solarOk && solarW > ACTIVE_THRESHOLD_W;
    styleNode(SlotSolar, tr(StrId::HaEnergySolar), solarOk ? formatWatts(solarW) : "--", solarActive, colOk);

    // Grid (>0 Bezug, <0 Einspeisung)
    const bool gridImport = gridOk && gridW > ACTIVE_THRESHOLD_W;
    const bool gridExport = gridOk && gridW < -ACTIVE_THRESHOLD_W;
    const char* gridTitle = gridExport ? tr(StrId::HaEnergyGridOut) : tr(StrId::HaEnergyGridIn);
    const uint32_t gridCol = gridExport ? colOk : colAlert;
    styleNode(SlotGrid, gridTitle, gridOk ? formatWatts(gridW) : "--", gridImport || gridExport, gridCol);

    // Battery (>0 Entladen, <0 Laden)
    const bool batDischarge = batOk && batW > ACTIVE_THRESHOLD_W;
    const bool batCharge    = batOk && batW < -ACTIVE_THRESHOLD_W;
    const uint32_t batCol   = batCharge ? colOk : (batDischarge ? colHeat : colCool);
    styleNode(SlotBattery, tr(StrId::HaEnergyBattery), batOk ? formatWatts(batW) : "--", batCharge || batDischarge, batCol);

    // Home
    const bool homeActive = homeOk && homeW > ACTIVE_THRESHOLD_W;
    styleNode(SlotHome, tr(StrId::HaEnergyHome), homeOk ? formatWatts(homeW) : "--", homeActive, colSensor);

    // Consumers
    const String c1Id = slotEntity(SlotConsumer1);
    if (c1Id.length() > 0) {
        const String c1Name = formatEntityName(c1Id, HaWebsocketLogic_GetEntityName(c1Id));
        styleNode(SlotConsumer1, c1Name, c1Ok ? formatWatts(c1W) : "--", c1Ok && c1W > ACTIVE_THRESHOLD_W, colSensor);
    }
    const String c2Id = slotEntity(SlotConsumer2);
    if (c2Id.length() > 0) {
        const String c2Name = formatEntityName(c2Id, HaWebsocketLogic_GetEntityName(c2Id));
        styleNode(SlotConsumer2, c2Name, c2Ok ? formatWatts(c2W) : "--", c2Ok && c2W > ACTIVE_THRESHOLD_W, colSensor);
    }

    // Verbindungslinien & Flussrichtung
    updateLinkStyle(LinkSolarHome,   solarActive, true, colOk, solarW);
    updateLinkStyle(LinkGridHome,    gridImport || gridExport, gridImport, gridCol, gridW);
    updateLinkStyle(LinkBatteryHome, batDischarge || batCharge, batDischarge, batCol, batW);
    updateLinkStyle(LinkHomeC1,      c1Ok && c1W > ACTIVE_THRESHOLD_W, true, colSensor, c1W);
    updateLinkStyle(LinkHomeC2,      c2Ok && c2W > ACTIVE_THRESHOLD_W, true, colSensor, c2W);
}

void HAPowerFlowWidget::onClick() {
    runTapAction();
}
