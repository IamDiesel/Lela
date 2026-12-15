#include "HaWidgetFactory.h"
#include "HAWidgets.h"

HAWidget* HaWidgetFactory::createWidget(lv_obj_t* parent, int tab_idx, const HAWidgetDef& wDef) {
    HAWidget* new_widget = nullptr;
    const HaWidgetKind kind = HaWidgetKindFromString(wDef.type);

    if (kind == HaWidgetKind::Sensor) {
        new_widget = new HASensorWidget(
            parent, tab_idx, wDef.type, wDef.entity_id,
            wDef.x, wDef.y, wDef.w, wDef.h,
            wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str(),
            wDef.show_chart, wDef.chart_w_pct, wDef.chart_h_pct,
            wDef.chart_x_ofs, wDef.chart_y_ofs, wDef.chart_min, wDef.chart_max,
            wDef.sensor_look
        );
    }
    else if (kind == HaWidgetKind::Action) {
        new_widget = new HAActionWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::MediaPlayer) {
        new_widget = new HAMediaWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::MediaItem) {
        new_widget = new HAMediaItemWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str(), wDef.media_content_type, wDef.media_content_id);
    }
    else if (kind == HaWidgetKind::Vacuum) {
        new_widget = new HAVacuumWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Cover) {
        new_widget = new HACoverWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Climate) {
        new_widget = new HAClimateWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Text) {
        new_widget = new HATextWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Folder) {
        HAFolderWidget* folder = new HAFolderWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
        for (const auto& childDef : wDef.children) {
            HAWidgetDef realChildDef = childDef;
            realChildDef.w = wDef.w;
            realChildDef.h = wDef.h;
            HAWidget* child = HaWidgetFactory::createWidget(folder->getContainer(), tab_idx, realChildDef);
            if (child) {
                lv_obj_set_pos(child->getContainer(), 0, 0);
                folder->addChild(child, childDef);
            }
        }
        new_widget = folder;
    }
    else if (kind == HaWidgetKind::Select) {
        new_widget = new HASelectWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Map) {
        new_widget = new HAMapWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str(), wDef.map_entities, wDef.map_max_zoom, wDef.map_hours);
        HAMapWidget* map = static_cast<HAMapWidget*>(new_widget);
        map->setMapStaleMinutes(wDef.map_stale_min);
        if (wDef.map_fixed) map->setFixedView(wDef.map_lat, wDef.map_lon, wDef.map_view_zoom);
    }
    else if (kind == HaWidgetKind::Number) {
        new_widget = new HANumberWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    // --- Neue Widget-Typen (Welle 1-4) ---
    else if (kind == HaWidgetKind::BinarySensor) {
        new_widget = new HABinarySensorWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Fan) {
        new_widget = new HAFanWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Humidifier) {
        new_widget = new HAHumidifierWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::WaterHeater) {
        new_widget = new HAWaterHeaterWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Valve) {
        new_widget = new HAValveWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::LawnMower) {
        new_widget = new HALawnMowerWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Siren) {
        new_widget = new HASirenWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Remote) {
        new_widget = new HARemoteWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Update) {
        new_widget = new HAUpdateWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Lock) {
        new_widget = new HALockWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Alarm) {
        new_widget = new HAAlarmWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Timer) {
        new_widget = new HATimerWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::DateTime) {
        new_widget = new HADateTimeWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Todo) {
        new_widget = new HATodoWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Weather) {
        new_widget = new HAWeatherWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Calendar) {
        new_widget = new HACalendarWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Markdown) {
        new_widget = new HAMarkdownWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::HistoryGraph) {
        new_widget = new HAHistoryGraphWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::PowerFlow) {
        new_widget = new HAPowerFlowWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::Energy) {
        new_widget = new HAEnergyWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else if (kind == HaWidgetKind::RemotePad) {
        new_widget = new HARemotePadWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }
    else {
        new_widget = new HALightWidget(parent, tab_idx, wDef.type, wDef.entity_id, wDef.x, wDef.y, wDef.w, wDef.h, wDef.name.c_str(), wDef.mdi_icon.c_str(), wDef.color_on.c_str(), wDef.color_off.c_str());
    }

    if (new_widget) {
        new_widget->setAlignments(
            wDef.icon_align, wDef.text_align, wDef.state_align,
            wDef.icon_margin, wDef.text_margin, wDef.state_margin
        );
        new_widget->setSnapToGrid(wDef.snap_to_grid);
        new_widget->setColorAdapt(wDef.color_adapt);
        new_widget->setChartConfig(
            wDef.show_chart, wDef.chart_w_pct, wDef.chart_h_pct,
            wDef.chart_x_ofs, wDef.chart_y_ofs, wDef.chart_min, wDef.chart_max
        );
        new_widget->setTapAction(
            wDef.tap_action_domain, wDef.tap_action_service, wDef.tap_action_target
        );

        new_widget->setBakedOptions(wDef.select_options);
        new_widget->setBakedLimits(wDef.slider_min, wDef.slider_max, wDef.slider_step);

        new_widget->setSensorLook(wDef.sensor_look);
        new_widget->setPinCode(wDef.pin_code);
        new_widget->setMarkdownText(wDef.markdown_text);
        new_widget->setHistoryHours(wDef.history_hours);
        new_widget->setExtraEntities(wDef.extra_entities);

        new_widget->setConditions(wDef.conditions_type, wDef.conditions);
    }

    return new_widget;
}

HAWidgetDef HaWidgetFactory::createDefFromWidget(HAWidget* w) {
    HAWidgetDef def;
    if (!w) return def;

    def.entity_id = w->getEntityId();
    def.type = w->getType();
    def.name = w->getName();
    def.mdi_icon = w->getMdiIcon();
    def.color_on = w->getColorOn();
    def.color_off = w->getColorOff();

    def.x = w->getX();
    def.y = w->getY();
    def.w = w->getW();
    def.h = w->getH();

    def.icon_align = w->getIconAlign();
    def.text_align = w->getTextAlign();
    def.state_align = w->getStateAlign();

    def.icon_margin = w->getIconMargin();
    def.text_margin = w->getTextMargin();
    def.state_margin = w->getStateMargin();
    def.snap_to_grid = w->getSnapToGrid();
    def.color_adapt = w->getColorAdapt();

    def.show_chart = w->getShowChart();
    def.chart_w_pct = w->getChartWPct();
    def.chart_h_pct = w->getChartHPct();
    def.chart_x_ofs = w->getChartXOfs();
    def.chart_y_ofs = w->getChartYOfs();
    def.chart_min = w->getChartMin();
    def.chart_max = w->getChartMax();

    def.media_content_type = w->getMediaContentType();
    def.media_content_id = w->getMediaContentId();

    def.tap_action_domain = w->getTapDomain();
    def.tap_action_service = w->getTapService();
    def.tap_action_target = w->getTapTarget();

    def.select_options = w->getBakedOptions();
    def.slider_min = w->getBakedMin();
    def.slider_max = w->getBakedMax();
    def.slider_step = w->getBakedStep();

    def.sensor_look = w->getSensorLook();
    def.pin_code = w->getPinCode();
    def.markdown_text = w->getMarkdownText();
    def.extra_entities = w->getExtraEntities();
    def.history_hours = w->getHistoryHours();

    def.conditions_type = w->getConditionsType();
    def.conditions = w->getConditions();

    if (w->getKind() == HaWidgetKind::Folder) {
        def.children = ((HAFolderWidget*)w)->getChildrenDefs();
    }

    if (w->getKind() == HaWidgetKind::Map) {
        const HAMapWidget* map = static_cast<const HAMapWidget*>(w);
        def.map_entities = map->getMapEntities();
        def.map_max_zoom = map->getMapMaxZoom();
        def.map_hours = map->getMapHours();
        def.map_stale_min = map->getMapStaleMinutes();
        def.map_fixed = map->hasFixedView();
        def.map_lat = map->getFixedLat();
        def.map_lon = map->getFixedLon();
        def.map_view_zoom = map->getFixedZoom();
    }

    return def;
}
