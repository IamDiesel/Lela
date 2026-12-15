#include "HaDialogAdd.h"
#include "I18n.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "ViewHomeAssistant.h"
#include "UIHelper.h"
#include "HaWebsocketLogic.h"
#include "HaConfigLogic.h"
#include "SharedData.h"
#include "HAWidgets.h"
#include "HaEntityCache.h" 
#include "HAFolderWidget.h" 
#include "HaWidgetFactory.h" 
#include "HaDialogFolder.h" 
#include "Tab5Keyboard.h"
#include <lvgl.h>

static lv_obj_t* add_widget_overlay = nullptr;
static lv_obj_t* dd_widget_type = nullptr;
static lv_obj_t* ta_widget_entity = nullptr;
static lv_obj_t* lbl_preview = nullptr; 
static lv_obj_t* roller_search = nullptr; 

HAFolderWidget* HaDialogAdd::target_folder = nullptr; 

void HaDialogAdd::resetState() {
    add_widget_overlay = nullptr;
    dd_widget_type = nullptr;
    ta_widget_entity = nullptr;
    lbl_preview = nullptr;
    roller_search = nullptr;
    target_folder = nullptr;
}

// Typ "map": Kartenwidget. Das Eingabefeld sucht dann einen ersten Tracker
// (nur Entitaeten mit Koordinaten); zone.home kommt automatisch dazu. Weitere
// Tracker im Bearbeiten-Dialog, Reiter "Karte".
static const char* const MAP_TYPE = "map";

static bool isMapTypeSelected() {
    if (!dd_widget_type) return false;
    char buf[32];
    lv_dropdown_get_selected_str(dd_widget_type, buf, sizeof(buf));
    return String(buf) == MAP_TYPE;
}

static void updateMapPreview(const String& input) {
    if (HaDialogAdd::target_folder) {
        lv_label_set_text(lbl_preview, tr(StrId::HaMapFolderErr));
        lv_obj_set_style_text_color(lbl_preview, lv_color_hex(HaTheme::themed(0xE74C3C)), 0);
        return;
    }
    String text;
    if (input.indexOf('.') > 0) {
        const String name = HaWebsocketLogic_GetEntityName(input);
        text = String(name.length() ? name : input) + " + zone.home\n" + tr(StrId::HaMapHomeOnlyDesc);
    } else {
        text = tr(StrId::HaMapSearchHint);
    }
    lv_label_set_text(lbl_preview, text.c_str());
    lv_obj_set_style_text_color(lbl_preview, lv_color_hex(HaTheme::themed(0x3498DB)), 0);
}

// Legt das Kartenwidget an (Enter im Hinzufuegen-Dialog bei Typ "map").
// Groesse wie beim Import (3 x 2 Raster). Der Titel bleibt leer - er laesst
// sich im Reiter "Anzeige" setzen.
static void createMapWidget(const String& input) {
    if (HaDialogAdd::target_folder) {
        // Karten in Ordnern werden nicht unterstuetzt (kein Takt fuer Ordnerkinder).
        playToneI2S(300, 200, true);
        return;
    }

    HAWidgetDef def;
    def.type = MAP_TYPE;
    def.entity_id = "";
    def.x = 20; def.y = 20;
    def.w = 520; def.h = 340;
    def.map_max_zoom = 18;
    def.map_hours = 0.0f;
    String first = input;
    first.toLowerCase();
    if (first.indexOf('.') > 0 && first != "zone.home") def.map_entities.push_back(first);
    def.map_entities.push_back("zone.home");

    uint16_t act_tab = lv_tabview_get_tab_act(ViewHomeAssistant::tabview);
    if (act_tab >= HaConfigLogic::dashboards.size()) act_tab = 0;
    ViewHomeAssistant::currentActiveTab = act_tab;

    // Wie bei allen Widgets: erst ungespeicherte Layout-Aenderungen uebernehmen.
    ViewHomeAssistant::captureActiveTabLayout();
    HaConfigLogic::dashboards[act_tab].widgets.push_back(def);
    HaConfigLogic::Save();
    HaWebsocketLogic_UpdateTrackedEntities();
    ViewHomeAssistant::pendingHaReload = true;   // Neuaufbau loescht auch diesen Dialog

    add_widget_overlay = nullptr;
    lbl_preview = nullptr;
    roller_search = nullptr;
    HaDialogAdd::target_folder = nullptr;
}

static void updateAddWidgetPreview() {
    if (!lbl_preview || !dd_widget_type || !ta_widget_entity) return;
    
    char buf[32];
    lv_dropdown_get_selected_str(dd_widget_type, buf, sizeof(buf));
    String e_type = String(buf);
    
    String input_txt = String(lv_textarea_get_text(ta_widget_entity));
    input_txt.trim();

    if (e_type == MAP_TYPE) {
        updateMapPreview(input_txt);
        return;
    }
    
    if (input_txt.length() == 0 && e_type != "folder") {
        lv_label_set_text(lbl_preview, tr(StrId::HaPreviewDots));
        lv_obj_set_style_text_color(lbl_preview, UiTheme::c().text, 0);
        return;
    }
    
    if (e_type == "folder" || e_type == "markdown" || e_type == "power_flow" || e_type == "energy" || e_type == "remote_pad") {
        lv_label_set_text(lbl_preview, e_type == "folder" ? tr(StrId::HaEmptyFolderStatus) : e_type.c_str());
        lv_obj_set_style_text_color(lbl_preview, lv_color_hex(HaTheme::themed(0x3498DB)), 0);
        return;
    }

    String e_id = ViewHomeAssistant::generateEntityId(e_type, input_txt);
    bool exists = HaWebsocketLogic_EntityExists(e_id); 
    String ha_name = HaWebsocketLogic_GetEntityName(e_id);
    
    String previewText = "ID: " + e_id + "\n";
    if (!exists && !HaEntityCatalog::IsReady()) {
        // Liste aller Entitaeten noch nicht da - kein "Unbekannt" anzeigen,
        // das waere irrefuehrend. Die Vorschau aktualisiert sich nach dem Laden.
        previewText += tr(HaEntityCatalog::IsLoading() ? StrId::HaListLoading : StrId::HaListUnavailable);
        lv_obj_set_style_text_color(lbl_preview, UiTheme::c().muted, 0);
    } else if (exists) {
        previewText += String(tr(StrId::HaFoundInHa)) + " " LV_SYMBOL_OK;
        if (ha_name.length() > 0) previewText += " (" + ha_name + ")";
        lv_obj_set_style_text_color(lbl_preview, lv_color_hex(HaTheme::themed(0x2ECC71)), 0); 
    } else {
        previewText += String(tr(StrId::HaUnknownInHa)) + " " LV_SYMBOL_CLOSE;
        lv_obj_set_style_text_color(lbl_preview, lv_color_hex(HaTheme::themed(0xE74C3C)), 0); 
    }
    lv_label_set_text(lbl_preview, previewText.c_str());
}

void HaDialogAdd::onCatalogUpdated() {
    // Eine offene Vorschau zeigte evtl. noch "wird geladen".
    if (add_widget_overlay) updateAddWidgetPreview();
}

void HaDialogAdd::showAddWidgetDialog(HAFolderWidget* folder) {
    if (add_widget_overlay != nullptr) return; 
    
    target_folder = folder; 

    // Liste aller Entitaeten fuer Suche und Vorschau anfordern (laedt nur,
    // wenn noch keine aktuelle da ist).
    HaWebsocketLogic_RequestEntityCatalog();
    
    add_widget_overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 220, &add_widget_overlay);

    lv_obj_t* panel = lv_obj_create(add_widget_overlay);
    lv_obj_set_size(panel, 860, 480);
    lv_obj_align(panel, LV_ALIGN_TOP_MID, 0, 20);
    UIHelper::themePanel(panel);
    lv_obj_add_flag(panel, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_GESTURE_BUBBLE);

    lv_obj_t* lbl = lv_label_create(panel);
    lv_label_set_text(lbl, tr(target_folder ? StrId::HaAddToFolderTitle : StrId::HaNewWidgetTitle));
    lv_obj_set_style_text_font(lbl, &lv_font_montserrat_24, 0);
    lv_obj_align(lbl, LV_ALIGN_TOP_MID, 0, 10);

    dd_widget_type = lv_dropdown_create(panel);
    lv_dropdown_set_options(dd_widget_type,
        "light\nswitch\ninput_boolean\n"
        "media_player\nvacuum\n"
        "select\ninput_select\n"
        "number\ninput_number\n"
        "text\ninput_text\n"
        "cover\nclimate\nfan\nhumidifier\nwater_heater\nvalve\nlawn_mower\nsiren\nremote\nupdate\n"
        "lock\nalarm_control_panel\ntimer\ndate\ntime\ndatetime\ninput_datetime\ntodo\n"
        "input_button\nbutton\nscene\nscript\nautomation\n"
        "sensor\nbinary_sensor\nweather\ncalendar\nperson\ndevice_tracker\n"
        "markdown\nhistory_graph\npower_flow\nenergy\n"
        "map\n"
        "remote_pad\n"
        "folder"
    );
    lv_obj_set_width(dd_widget_type, 600);
    lv_obj_set_style_text_font(dd_widget_type, &lv_font_montserrat_24, 0);
    lv_obj_align(dd_widget_type, LV_ALIGN_TOP_MID, 0, 60);

    ta_widget_entity = lv_textarea_create(panel);
    lv_obj_set_size(ta_widget_entity, 600, 80);
    lv_textarea_set_one_line(ta_widget_entity, true);
    lv_textarea_set_placeholder_text(ta_widget_entity, tr(StrId::HaWidgetNamePh));
    lv_obj_set_style_text_font(ta_widget_entity, &lv_font_montserrat_24, 0);
    lv_obj_align(ta_widget_entity, LV_ALIGN_TOP_MID, 0, 140);

    lbl_preview = lv_label_create(panel);
    lv_label_set_text(lbl_preview, tr(StrId::HaPreviewDots));
    lv_obj_set_style_text_font(lbl_preview, &lv_font_montserrat_16, 0);
    lv_obj_align(lbl_preview, LV_ALIGN_TOP_MID, 0, 240);
    lv_obj_set_style_text_align(lbl_preview, LV_TEXT_ALIGN_CENTER, 0);

    roller_search = lv_roller_create(panel);
    lv_obj_set_size(roller_search, 600, 110);
    lv_obj_align(roller_search, LV_ALIGN_TOP_MID, 0, 230); 
    lv_obj_set_style_text_font(roller_search, &lv_font_montserrat_16, 0);
    lv_roller_set_visible_row_count(roller_search, 3);
    lv_obj_add_flag(roller_search, LV_OBJ_FLAG_HIDDEN); 
    
    lv_obj_add_event_cb(roller_search, [](lv_event_t* e) {
        char buf[128];
        lv_roller_get_selected_str(roller_search, buf, sizeof(buf));
        String selected = String(buf);
        int dotIdx = selected.indexOf('.');
        if (isMapTypeSelected()) {
            // Karte: Typ bleibt "map", die volle Entity-ID kommt ins Feld.
            lv_textarea_set_text(ta_widget_entity, selected.c_str());
            lv_obj_add_flag(roller_search, LV_OBJ_FLAG_HIDDEN);
            updateAddWidgetPreview();
            return;
        }
        if (dotIdx != -1) {
            // Typauswahl auf die Domain der gewaehlten Entitaet stellen. Sonst
            // wuerde aus "sensor.temp_wz" bei eingestelltem "light" die ID
            // "light.temp_wz" erzeugt. Unbekannte Domains lassen die Auswahl stehen.
            const String domain = selected.substring(0, dotIdx);
            const int32_t idx = lv_dropdown_get_option_index(dd_widget_type, domain.c_str());
            if (idx >= 0) lv_dropdown_set_selected(dd_widget_type, (uint16_t)idx);
            selected = selected.substring(dotIdx + 1);
        }
        lv_textarea_set_text(ta_widget_entity, selected.c_str());
        lv_obj_add_flag(roller_search, LV_OBJ_FLAG_HIDDEN); 
        updateAddWidgetPreview();
    }, LV_EVENT_VALUE_CHANGED, NULL);

    lv_obj_add_event_cb(dd_widget_type, [](lv_event_t* e){ updateAddWidgetPreview(); }, LV_EVENT_VALUE_CHANGED, NULL);

    lv_obj_t* kb = lv_keyboard_create(add_widget_overlay);
    lv_obj_set_size(kb, 1280, 380);
    lv_obj_align(kb, LV_ALIGN_BOTTOM_MID, 0, 0);
    lv_keyboard_set_textarea(kb, ta_widget_entity);
    lv_obj_add_flag(kb, LV_OBJ_FLAG_HIDDEN); 

    lv_obj_add_event_cb(add_widget_overlay, [](lv_event_t*) { Tab5Keyboard_SetFocusedTextarea(nullptr); }, LV_EVENT_DELETE, NULL);

    lv_obj_add_event_cb(ta_widget_entity, [](lv_event_t* e){
        lv_event_code_t code = lv_event_get_code(e);
        lv_obj_t* keyboard = (lv_obj_t*)lv_event_get_user_data(e);
        if(code == LV_EVENT_FOCUSED) {
            Tab5Keyboard_SetFocusedTextarea(ta_widget_entity);
            if (!Tab5Keyboard_ShouldHideOsk()) lv_obj_clear_flag(keyboard, LV_OBJ_FLAG_HIDDEN);
        }
        if(code == LV_EVENT_DEFOCUSED) {
            Tab5Keyboard_SetFocusedTextarea(nullptr);
            lv_obj_add_flag(keyboard, LV_OBJ_FLAG_HIDDEN);
        }
        if(code == LV_EVENT_READY || code == LV_EVENT_CANCEL) {
            if (keyboard && lv_obj_is_valid(keyboard)) lv_event_send(keyboard, code, NULL);
        }
        
        if(code == LV_EVENT_VALUE_CHANGED) {
            updateAddWidgetPreview();
            UIHelper::showEntitySuggestions(roller_search, nullptr, String(lv_textarea_get_text(ta_widget_entity)),
                                            isMapTypeSelected());
        }
    }, LV_EVENT_ALL, kb);
    
    lv_obj_add_event_cb(kb, [](lv_event_t* e){
        lv_event_code_t code = lv_event_get_code(e);
        lv_obj_t* keyboard = lv_event_get_target(e);
        if (code == LV_EVENT_READY || code == LV_EVENT_CANCEL) {
            lv_obj_clear_state(lv_keyboard_get_textarea(keyboard), LV_STATE_FOCUSED);
            if (roller_search) lv_obj_add_flag(roller_search, LV_OBJ_FLAG_HIDDEN);
        }
    }, LV_EVENT_ALL, NULL);
    
    lv_obj_add_event_cb(kb, [](lv_event_t* e){
        lv_event_code_t code = lv_event_get_code(e);
        if(code == LV_EVENT_READY) {
            playToneI2S(800, 100, true);
            
            char buf[32];
            lv_dropdown_get_selected_str(dd_widget_type, buf, sizeof(buf));
            String e_type = String(buf);
            String input_txt = String(lv_textarea_get_text(ta_widget_entity));
            input_txt.trim();

            if (e_type == MAP_TYPE) {
                createMapWidget(input_txt);
                return;
            }
            
            String e_id = ViewHomeAssistant::generateEntityId(e_type, input_txt);
            String friendly_name = input_txt;
            String ha_name = HaWebsocketLogic_GetEntityName(e_id); 
            if (ha_name.length() > 0) friendly_name = ha_name;
            else if (input_txt.indexOf('.') != -1) friendly_name = formatEntityName(e_id, "");
            
            String cached_icon = HaWebsocketLogic_GetEntityIcon(e_id); 
            
            String w_type = "light";
            if (e_type == "binary_sensor") w_type = "binary_sensor";
            else if (e_type == "weather") w_type = "weather";
            else if (e_type == "sensor" || e_type == "person" || e_type == "device_tracker") w_type = "sensor";
            else if (e_type == "button" || e_type == "input_button" || e_type == "script" || e_type == "scene" || e_type == "automation") w_type = "action";
            else if (e_type == "media_player") w_type = "media_player";
            else if (e_type == "vacuum") w_type = "vacuum";
            else if (e_type == "cover") w_type = "cover";
            else if (e_type == "climate") w_type = "climate";
            else if (e_type == "fan") w_type = "fan";
            else if (e_type == "humidifier") w_type = "humidifier";
            else if (e_type == "water_heater") w_type = "water_heater";
            else if (e_type == "valve") w_type = "valve";
            else if (e_type == "lawn_mower") w_type = "lawn_mower";
            else if (e_type == "siren") w_type = "siren";
            else if (e_type == "remote") w_type = "remote";
            else if (e_type == "update") w_type = "update";
            else if (e_type == "lock") w_type = "lock";
            else if (e_type == "alarm_control_panel") w_type = "alarm_control_panel";
            else if (e_type == "timer") w_type = "timer";
            else if (e_type == "date" || e_type == "time" || e_type == "datetime" || e_type == "input_datetime") w_type = "date";
            else if (e_type == "todo") w_type = "todo";
            else if (e_type == "calendar") w_type = "calendar";
            else if (e_type == "markdown") w_type = "markdown";
            else if (e_type == "history_graph") w_type = "history_graph";
            else if (e_type == "power_flow") w_type = "power_flow";
            else if (e_type == "energy") w_type = "energy";
            else if (e_type == "select" || e_type == "input_select") w_type = "select";
            else if (e_type == "number" || e_type == "input_number") w_type = "number";
            else if (e_type == "text" || e_type == "input_text") w_type = "text";
            else if (e_type == "remote_pad") w_type = "remote_pad";
            else if (e_type == "folder") w_type = "folder";
            const HaWidgetKind kind = HaWidgetKindFromString(w_type);

            const bool entityOptional = (kind == HaWidgetKind::Folder || kind == HaWidgetKind::Markdown ||
                                         kind == HaWidgetKind::PowerFlow || kind == HaWidgetKind::Energy ||
                                         kind == HaWidgetKind::HistoryGraph || kind == HaWidgetKind::RemotePad);
            if (input_txt.length() > 0 || entityOptional) {
                uint16_t act_tab = lv_tabview_get_tab_act(ViewHomeAssistant::tabview);
                if(act_tab >= HaConfigLogic::dashboards.size()) act_tab = 0;
                ViewHomeAssistant::currentActiveTab = act_tab;

                HAWidgetDef def;
                def.entity_id = (kind == HaWidgetKind::Markdown || kind == HaWidgetKind::PowerFlow || kind == HaWidgetKind::Energy)
                                && input_txt.length() == 0 ? String("") : e_id;
                if (kind == HaWidgetKind::RemotePad) def.entity_id = input_txt.length() > 0 ? input_txt : String("0");
                def.type = w_type;
                def.x = 20; def.y = 20; def.w = 160; def.h = 105;
                def.name = friendly_name;
                if (kind == HaWidgetKind::Folder && def.name == "") def.name = tr(StrId::HaNewFolderName);
                else if (kind == HaWidgetKind::PowerFlow && def.name == "") def.name = tr(StrId::HaPowerFlowTitle);
                else if (kind == HaWidgetKind::Energy && def.name == "") def.name = tr(StrId::HaEnergySolar);
                else if (kind == HaWidgetKind::Markdown && def.name == "") def.name = "Markdown";
                else if (kind == HaWidgetKind::RemotePad && def.name == "") def.name = "Fernbedienung";
                def.mdi_icon = cached_icon;
                def.color_on = "";
                def.color_off = "";

                if (kind == HaWidgetKind::Cover || kind == HaWidgetKind::Vacuum || kind == HaWidgetKind::Climate ||
                    kind == HaWidgetKind::Text || kind == HaWidgetKind::Folder || kind == HaWidgetKind::WaterHeater ||
                    kind == HaWidgetKind::Valve || kind == HaWidgetKind::LawnMower || kind == HaWidgetKind::Timer ||
                    kind == HaWidgetKind::Humidifier || kind == HaWidgetKind::Alarm) {
                    def.w = 340;
                    def.h = 115;
                } else if (kind == HaWidgetKind::Weather || kind == HaWidgetKind::Todo || kind == HaWidgetKind::Calendar ||
                           kind == HaWidgetKind::HistoryGraph || kind == HaWidgetKind::PowerFlow || kind == HaWidgetKind::Energy) {
                    def.w = 340;
                    def.h = 230;
                } else if (kind == HaWidgetKind::Markdown) {
                    def.w = 340;
                    def.h = 160;
                    def.markdown_text = input_txt.length() > 0 ? input_txt : String("# Info\n- Bereit");
                } else if (kind == HaWidgetKind::RemotePad) {
                    def.w = 340;
                    def.h = 210;
                }
                
                if (kind == HaWidgetKind::Vacuum) {
                    def.show_chart = false;
                    def.chart_w_pct = 60;  
                    def.chart_h_pct = 40;   
                    def.chart_x_ofs = 10;   
                    def.chart_y_ofs = 10;   
                }

                if (kind == HaWidgetKind::Select || kind == HaWidgetKind::Climate) {
                    std::vector<String> opts = HaWebsocketLogic_GetGlobalOptions(e_id);
                    String opt_str = "";
                    for (size_t k = 0; k < opts.size(); k++) {
                        opt_str += opts[k];
                        if (k < opts.size() - 1) opt_str += ",";
                    }
                    def.select_options = opt_str;
                } 
                
                if (kind == HaWidgetKind::Number || kind == HaWidgetKind::Climate || kind == HaWidgetKind::Text) {
                    def.slider_min = HaWebsocketLogic_GetGlobalMin(e_id);
                    def.slider_max = HaWebsocketLogic_GetGlobalMax(e_id);
                    def.slider_step = HaWebsocketLogic_GetGlobalStep(e_id);
                }
                
                if (target_folder) {
                    HAWidget* child = HaWidgetFactory::createWidget(target_folder->getContainer(), act_tab, def);
                    if (child) {
                        lv_obj_set_pos(child->getContainer(), 0, 0);
                        lv_obj_set_size(child->getContainer(), LV_PCT(100), LV_PCT(100));
                        target_folder->addChild(child, def);
                    }
                    
                    ViewHomeAssistant::helper_saveWidgets();
                    ViewHomeAssistant::pendingHaReload = false;
                    
                    lv_obj_del_async(add_widget_overlay);
                    add_widget_overlay = nullptr;
                    lbl_preview = nullptr;
                    roller_search = nullptr;
                    
                    HAFolderWidget* tf = target_folder;
                    target_folder = nullptr;
                    HaDialogFolder::show(tf);
                    
                    return; 
                } else {
                    // Ungespeicherte Aenderungen am Layout zuerst uebernehmen.
                    // captureActiveTabLayout() baut dashboards[act_tab] aus den
                    // Widgets neu auf - das neue Widget kommt danach dazu.
                    ViewHomeAssistant::captureActiveTabLayout();
                    HaConfigLogic::dashboards[act_tab].widgets.push_back(def);
                    HaConfigLogic::Save();
                    HaWebsocketLogic_UpdateTrackedEntities();
                    ViewHomeAssistant::pendingHaReload = true; 
                }
            } else {
                lv_obj_del_async(add_widget_overlay);
            }
            add_widget_overlay = nullptr;
            lbl_preview = nullptr;
            roller_search = nullptr;
            target_folder = nullptr;
        } else if(code == LV_EVENT_CANCEL) {
            playToneI2S(600, 100, true);
            lv_obj_del_async(add_widget_overlay);
            add_widget_overlay = nullptr;
            lbl_preview = nullptr;
            roller_search = nullptr;
            target_folder = nullptr;
        }
    }, LV_EVENT_ALL, NULL);
    
    lv_obj_t* btn_close = lv_btn_create(panel);
    lv_obj_set_size(btn_close, 50, 50);
    lv_obj_align(btn_close, LV_ALIGN_TOP_RIGHT, 0, 0);
    lv_obj_set_style_bg_color(btn_close, lv_color_hex(0xAA0000), 0);
    lv_obj_t* lbl_close = lv_label_create(btn_close);
    lv_label_set_text(lbl_close, LV_SYMBOL_CLOSE);
    lv_obj_center(lbl_close);
    lv_obj_add_event_cb(btn_close, [](lv_event_t* e) {
        lv_obj_del_async(add_widget_overlay); 
        add_widget_overlay = nullptr;
        lbl_preview = nullptr;
        roller_search = nullptr;
        target_folder = nullptr;
    }, LV_EVENT_CLICKED, NULL);
}