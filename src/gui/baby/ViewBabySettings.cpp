#include "ViewBabySettings.h"
#include "I18n.h"
#include "SharedData.h"
#include "BabyCamApi.h"
#include "BabyService.h"
#include "CameraProfiles.h"
#include "ViewVideoPip.h"
#include "CamResolutionUi.h"
#include "SettingsUi.h"   // gemeinsame Stile der Bedienelemente (Farbschema)
#include "UiSound.h"      // Klick der Regler (Anfassen/Loslassen)
#include "UiTheme.h"
#include "CameraScanner.h"
#include <Preferences.h>
#include <WiFi.h>
#include <math.h>

static lv_obj_t * settings_overlay = nullptr;
static lv_obj_t * settings_modal = nullptr;
static lv_obj_t * confirm_overlay = nullptr;

static lv_obj_t * sw_flash = nullptr;
static lv_obj_t * sw_scrflash = nullptr;
static lv_obj_t * sw_camscreen = nullptr;
static lv_obj_t * sw_camstream = nullptr;
static lv_obj_t * slider_zoom = nullptr;
static lv_obj_t * slider_qual = nullptr;
static lv_obj_t * slider_speed = nullptr;
static lv_obj_t * dd_res = nullptr;
static lv_obj_t * lbl_res = nullptr;   // Titel, traegt den Hinweis (CamResolutionUi_Hint)
static lv_obj_t * slider_expo = nullptr;
static lv_obj_t * sw_lowlat = nullptr;

// Video-Overlay (Bild im Bild auf den anderen Bildschirmen). Lage und Groesse
// werden direkt am Overlay per Ziehen eingestellt (siehe ViewVideoPip).
static lv_obj_t * dd_pip_fps    = nullptr;
static lv_obj_t * dd_pip_res    = nullptr;

// Container zum gezielten Ausblenden von BabyCam-Reglern bei Fremdkameras.
static lv_obj_t * s_cont_sw[4]     = { nullptr, nullptr, nullptr, nullptr };
static lv_obj_t * s_row_qual_zoom  = nullptr;
static lv_obj_t * s_row_speed_res  = nullptr;
static lv_obj_t * s_row_expo_rec   = nullptr;
static lv_obj_t * s_cont_pip_res   = nullptr;
static lv_obj_t * s_row_actions    = nullptr;

// Auswahl der Overlay-Bildrate. Reihenfolge = Reihenfolge der Dropdown-Texte.
static const int  PIP_FPS_VALUES[] = { 1, 2, 3, 5, 8, 10, 15 };
static const int  PIP_FPS_COUNT    = sizeof(PIP_FPS_VALUES) / sizeof(PIP_FPS_VALUES[0]);
static const char PIP_FPS_OPTIONS[] = "1 fps\n2 fps\n3 fps\n5 fps\n8 fps\n10 fps\n15 fps";

// Belichtung hat bisher keinen Platz in SharedData - sie wird nur hier
// gebraucht und ueberlebt den Neustart in den Preferences.
static int camExposure = 50;

extern void playToneI2S(uint16_t freq, uint32_t duration_ms, bool isUiSound);

// ==============================================================
// CALLBACKS
// ==============================================================
static void slider_sync_value(lv_obj_t* slider);   // weiter unten definiert

static void slider_step5_cb(lv_event_t * e) {
    lv_obj_t * slider = lv_event_get_target(e);
    int val = lv_slider_get_value(slider);
    val = round(val / 5.0) * 5;
    lv_slider_set_value(slider, val, LV_ANIM_OFF);
    slider_sync_value(slider);   // waehrend des Schiebens, nicht erst danach

    
    if (lv_event_get_code(e) == LV_EVENT_RELEASED) {
        Preferences prefs; prefs.begin("catmat", false);
        if (slider == slider_zoom) { BabyCamApi_SetZoom(val); camZoom = val; prefs.putInt("camZoom", val); }
        else if (slider == slider_qual) { BabyCamApi_SetQuality(val); camQuality = val; prefs.putInt("camQuality", val); }
        // Der Regler zeigt BILDRATE, die Kamera erwartet ECO-STUFE. api_RE.md,
        // Abschnitt 5: /api/v1/camera/speed nimmt 0 = maximale fps und
        // 100 = maximaler Eco-Modus. Die alte Beschriftung "Speed (0-100%)"
        // las sich genau andersherum - wer den Regler nach rechts zog, hat die
        // Kamera in den Sparmodus geschickt und bekam 1 fps. Der Wert wird
        // deshalb hier gedreht; gespeichert bleibt die API-Stufe.
        else if (slider == slider_speed) {
            const int eco = 100 - val;
            BabyCamApi_SetSpeed(eco); camSpeed = eco; prefs.putInt("camSpeed", eco);
        }
        else if (slider == slider_expo)  { BabyCamApi_SetExposure(val); camExposure = val; prefs.putInt("camExpo", val); }
        prefs.end();
    }
}

static void settings_action_cb(lv_event_t * e) {
    lv_obj_t * obj = lv_event_get_target(e);
    if (obj == sw_flash) BabyCamApi_ToggleFlash();
    else if (obj == sw_scrflash) BabyCamApi_ToggleScrFlash();
    else if (obj == sw_camscreen) BabyCamApi_ToggleScreen();
    else if (obj == sw_camstream) BabyCamApi_SetCameraActive(lv_obj_has_state(sw_camstream, LV_STATE_CHECKED));
    else if (obj == sw_lowlat) {
        videoLowLatency = lv_obj_has_state(sw_lowlat, LV_STATE_CHECKED);
        Preferences prefs; prefs.begin("catmat", false);
        prefs.putBool("vidLowLat", videoLowLatency);
        prefs.end();
    }
}

// --- Video-Overlay ---------------------------------------------------------
static void dd_pip_cb(lv_event_t * e) {
    lv_obj_t* dd = lv_event_get_target(e);
    const uint16_t sel = lv_dropdown_get_selected(dd);
    playToneI2S(800, 100, true);

    if (dd == dd_pip_fps) {
        if (sel < PIP_FPS_COUNT) BabyService_SetPipFps(PIP_FPS_VALUES[sel]);
    } else if (dd == dd_pip_res) {
        if (sel == 0) {
            BabyService_SetPipResolution("");
        } else {
            char buf[32];
            lv_dropdown_get_selected_str(dd, buf, sizeof(buf));
            BabyService_SetPipResolution(String(buf));
        }
    }
}

// ==============================================================
// KAMERA IM NETZ SUCHEN
// ==============================================================
// Dieselbe Suche wie unter Einstellungen > Babyphone > Kamera-Verbindung
// (CameraScanner), hier direkt aus der Baby-Ansicht: In einem anderen WLAN hat
// die Kamera eine andere Adresse, und ohne Bild ist man genau hier.
// Uebernommen wird ueber BabyService_SetCameraIp - eine Einstellung, zwei
// Zugaenge; die Einstellungsseite zeigt danach dieselbe Adresse.
static lv_obj_t* btn_find    = nullptr;
static lv_obj_t* find_panel  = nullptr;   // Ergebnisliste, liegt ueber dem Einstellungs-Kasten
static bool      s_findPending = false;   // diese Ansicht wartet auf das Suchergebnis

static void findSetLabel(const char* text) {
    if (btn_find) lv_label_set_text(lv_obj_get_child(btn_find, 0), text);
}

static void findClosePanel() {
    // Aufgeschoben: wird auch aus Ereignissen eigener Kinder gerufen.
    if (find_panel) lv_obj_del_async(find_panel);
    find_panel = nullptr;
}

static void findUseClicked(lv_event_t* e) {
    const size_t i = (size_t)(uintptr_t)lv_event_get_user_data(e);
    if (i < CameraScanner::foundCameras.size()) {
        BabyService_SetCameraIp(CameraScanner::foundCameras[i].ip);
    }
    findClosePanel();
}

static void findShowResults() {
    findClosePanel();
    const UiColors& c = UiTheme::c();

    find_panel = lv_obj_create(settings_overlay);
    lv_obj_set_size(find_panel, 760, LV_SIZE_CONTENT);
    lv_obj_set_style_max_height(find_panel, 620, 0);
    lv_obj_center(find_panel);
    lv_obj_set_style_bg_color(find_panel, c.bg, 0);
    lv_obj_set_style_border_color(find_panel, c.accent, 0);
    lv_obj_set_style_border_width(find_panel, 2, 0);
    lv_obj_set_style_radius(find_panel, 24, 0);
    lv_obj_set_style_pad_all(find_panel, 24, 0);
    lv_obj_set_style_pad_row(find_panel, 16, 0);
    lv_obj_set_flex_flow(find_panel, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_scroll_dir(find_panel, LV_DIR_VER);
    lv_obj_add_flag(find_panel, LV_OBJ_FLAG_CLICKABLE);          // Tipp nicht an den Hintergrund
    lv_obj_clear_flag(find_panel, LV_OBJ_FLAG_GESTURE_BUBBLE);

    lv_obj_t* title = lv_label_create(find_panel);
    lv_label_set_text(title, tr(StrId::BabySetNetTitle));
    lv_obj_set_style_text_font(title, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(title, c.text, 0);

    if (CameraScanner::foundCameras.empty()) {
        SettingsUi::note(find_panel, tr(StrId::BabySetNoCamFound));
    } else {
        lv_obj_t* card = SettingsUi::section(find_panel, tr(StrId::BabySetFoundSec), tr(StrId::BabySetFoundHint));
        for (size_t i = 0; i < CameraScanner::foundCameras.size(); i++) {
            const CamDevice& d = CameraScanner::foundCameras[i];
            const bool current = (d.ip == streamIp);
            SettingsUi::linkRow(card, d.name.length() > 0 ? d.name.c_str() : "BabyCam", d.ip.c_str(),
                                tr(current ? StrId::Current : StrId::Adopt), findUseClicked, (void*)(uintptr_t)i);
        }
    }

    // Knopfzeile rechtsbuendig, wie die Leisten der Einstellungen.
    lv_obj_t* bar = lv_obj_create(find_panel);
    lv_obj_remove_style_all(bar);
    lv_obj_clear_flag(bar, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_size(bar, lv_pct(100), LV_SIZE_CONTENT);
    lv_obj_set_flex_flow(bar, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(bar, LV_FLEX_ALIGN_END, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    SettingsUi::addButton(bar, tr(StrId::Close), SettingsUi::Btn::Tonal,
                          [](lv_event_t*) { findClosePanel(); });
}

static void findClicked(lv_event_t*) {
    if (CameraScanner::isScanning) return;
    if (WiFi.status() != WL_CONNECTED) {
        playToneI2S(400, 150, true);
        findSetLabel(tr(StrId::NoWlan));
        return;
    }
    playToneI2S(800, 100, true);
    CameraScanner::scanFinishedEvent = false;
    s_findPending = true;
    findSetLabel(tr(StrId::SearchingDots));
    lv_obj_add_state(btn_find, LV_STATE_DISABLED);
    CameraScanner::startScan();
}

// Aus der Hauptschleife: Ergebnis der eigenen Suche abholen. Nur dieser eine
// Uebergang - laufende Aktualisierungen stoeren hier offene Dropdowns (siehe
// ViewBabySettings_Update).
static void findPoll() {
    if (!s_findPending || !CameraScanner::scanFinishedEvent) return;
    s_findPending = false;
    CameraScanner::scanFinishedEvent = false;
    if (!btn_find || !settings_overlay) return;

    lv_obj_clear_state(btn_find, LV_STATE_DISABLED);
    findSetLabel(tr(StrId::BabySetFindCam));
    // Einstellungen inzwischen geschlossen: Ergebnis nicht ungefragt einblenden.
    if (lv_obj_has_flag(settings_overlay, LV_OBJ_FLAG_HIDDEN)) return;
    findShowResults();
}

// ==============================================================
// LAYOUT HELPER
// ==============================================================
static lv_obj_t* create_transparent_row(lv_obj_t* parent, int width, int height) {
    lv_obj_t* row = lv_obj_create(parent);
    lv_obj_set_size(row, width, height);
    lv_obj_clear_flag(row, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_style_bg_opa(row, 0, 0);
    lv_obj_set_style_border_width(row, 0, 0);
    lv_obj_set_style_pad_all(row, 0, 0);
    lv_obj_set_flex_flow(row, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(row, LV_FLEX_ALIGN_SPACE_BETWEEN, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    return row;
}

// Haelt die Prozentanzeige eines Reglers auf Stand.
//
// Die Anzeige haengt als user_data am Regler selbst. Dadurch braucht weder der
// Ereignis-Callback noch das Einspielen der gespeicherten Werte eine
// Fallunterscheidung ueber alle Regler - wer den Regler hat, hat auch seine
// Beschriftung.
static void slider_sync_value(lv_obj_t* slider) {
    if (!slider) return;
    lv_obj_t* lbl = (lv_obj_t*)lv_obj_get_user_data(slider);
    if (!lbl) return;
    lv_label_set_text_fmt(lbl, "%d%%", (int)lv_slider_get_value(slider));
}

static lv_obj_t* create_setting_slider(lv_obj_t* parent, const char* name, lv_obj_t** slider_ptr) {
    lv_obj_t* cont = lv_obj_create(parent);
    lv_obj_set_size(cont, 400, 80); // Mehr Platz, damit der Knopf nicht abgeschnitten wird
    lv_obj_clear_flag(cont, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_style_bg_opa(cont, 0, 0);
    lv_obj_set_style_border_width(cont, 0, 0);
    lv_obj_set_style_pad_all(cont, 0, 0);

    // Name links, Prozentwert rechts - beide auf derselben Grundlinie, damit
    // die vier Regler untereinander eine saubere Spalte bilden.
    lv_obj_t* lbl = lv_label_create(cont);
    lv_label_set_text(lbl, name);
    lv_obj_set_style_text_color(lbl, UiTheme::c().text, 0);
    lv_obj_align(lbl, LV_ALIGN_TOP_LEFT, 10, 0);

    lv_obj_t* lbl_val = lv_label_create(cont);
    lv_label_set_text(lbl_val, "0%");
    lv_obj_set_style_text_color(lbl_val, UiTheme::c().accent, 0);
    lv_obj_set_style_text_align(lbl_val, LV_TEXT_ALIGN_RIGHT, 0);
    lv_obj_align(lbl_val, LV_ALIGN_TOP_RIGHT, -10, 0);

    *slider_ptr = lv_slider_create(cont);
    SettingsUi::styleSlider(*slider_ptr);
    lv_obj_set_size(*slider_ptr, 360, 8); // schmal wie in den Einstellungen; Knopf greift weiter
    lv_obj_set_ext_click_area(*slider_ptr, 20);
    UiSound_AttachSlider(*slider_ptr);
    lv_obj_align(*slider_ptr, LV_ALIGN_BOTTOM_MID, 0, -10); // Sauberer Abstand nach unten
    lv_obj_clear_flag(*slider_ptr, LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_set_user_data(*slider_ptr, lbl_val);
    lv_obj_add_event_cb(*slider_ptr, slider_step5_cb, LV_EVENT_ALL, NULL);
    return cont;
}

// Beschriftung oben, Auswahlliste darunter - in der Breite eines Viertels
// der Zeile, damit vier Einstellungen nebeneinander passen.
static lv_obj_t* create_setting_dropdown(lv_obj_t* parent, const char* name, const char* options, lv_obj_t** dd_ptr) {
    lv_obj_t* cont = lv_obj_create(parent);
    lv_obj_set_size(cont, 205, 80);
    lv_obj_clear_flag(cont, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_style_bg_opa(cont, 0, 0);
    lv_obj_set_style_border_width(cont, 0, 0);
    lv_obj_set_style_pad_all(cont, 0, 0);

    lv_obj_t* lbl = lv_label_create(cont);
    lv_label_set_text(lbl, name);
    lv_obj_set_style_text_color(lbl, UiTheme::c().text, 0);
    lv_obj_align(lbl, LV_ALIGN_TOP_LEFT, 5, 0);

    *dd_ptr = lv_dropdown_create(cont);
    SettingsUi::styleDropdown(*dd_ptr);
    UiSound_AttachClick(*dd_ptr);
    lv_obj_set_style_text_font(*dd_ptr, &lv_font_montserrat_16, 0);
    lv_obj_set_style_pad_ver(*dd_ptr, 10, 0);
    lv_obj_set_size(*dd_ptr, 195, 40);
    lv_obj_align(*dd_ptr, LV_ALIGN_BOTTOM_MID, 0, -10);
    lv_dropdown_set_options(*dd_ptr, options);
    lv_obj_clear_flag(*dd_ptr, LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_add_event_cb(*dd_ptr, dd_pip_cb, LV_EVENT_VALUE_CHANGED, NULL);
    return cont;
}

static lv_obj_t* create_setting_switch(lv_obj_t* parent, const char* name, lv_obj_t** sw_ptr) {
    lv_obj_t* cont = lv_obj_create(parent);
    lv_obj_set_size(cont, 200, 80); // Mehr Platz für Schalter und Text
    lv_obj_clear_flag(cont, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_style_bg_opa(cont, 0, 0);
    lv_obj_set_style_border_width(cont, 0, 0);
    lv_obj_set_style_pad_all(cont, 0, 0);
    
    lv_obj_t* lbl = lv_label_create(cont);
    lv_label_set_text(lbl, name);
    lv_obj_set_style_text_color(lbl, UiTheme::c().text, 0);
    lv_obj_align(lbl, LV_ALIGN_TOP_MID, 0, 0);
    
    *sw_ptr = lv_switch_create(cont);
    SettingsUi::styleSwitch(*sw_ptr);
    UiSound_AttachClick(*sw_ptr);
    lv_obj_align(*sw_ptr, LV_ALIGN_BOTTOM_MID, 0, -10);
    lv_obj_clear_flag(*sw_ptr, LV_OBJ_FLAG_GESTURE_BUBBLE); 
    lv_obj_add_event_cb(*sw_ptr, settings_action_cb, LV_EVENT_VALUE_CHANGED, NULL);
    return cont;
}

// ==============================================================
// PUBLIC FUNCTIONS
// ==============================================================
void ViewBabySettings_Create(lv_obj_t* parent) {
    SettingsUi::initStyles();
    const UiColors& c = UiTheme::c();

    // --- 1. FULLSCREEN OVERLAY (Verdunkelung & Klick-Schutz) ---
    settings_overlay = lv_obj_create(parent);
    lv_obj_set_size(settings_overlay, 1280, 720);
    lv_obj_center(settings_overlay);
    lv_obj_set_style_bg_color(settings_overlay, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(settings_overlay, 160, 0); // Leicht abgedunkelter Hintergrund
    lv_obj_add_flag(settings_overlay, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(settings_overlay, LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_add_flag(settings_overlay, LV_OBJ_FLAG_HIDDEN);

    // Klick neben das Modal schließt es
    lv_obj_add_event_cb(settings_overlay, [](lv_event_t* e){
        if (lv_event_get_target(e) == settings_overlay) { // Nur auslösen, wenn der Background geklickt wird
            playToneI2S(600, 100, true);
            lv_obj_add_flag(settings_overlay, LV_OBJ_FLAG_HIDDEN);
        }
    }, LV_EVENT_CLICKED, NULL);


    // --- 2. CONFIRMATION OVERLAY (Bist du sicher?) ---
    confirm_overlay = lv_obj_create(parent);
    lv_obj_set_size(confirm_overlay, 1280, 720);
    lv_obj_center(confirm_overlay);
    lv_obj_set_style_bg_color(confirm_overlay, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(confirm_overlay, 200, 0);
    lv_obj_add_flag(confirm_overlay, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(confirm_overlay, LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_add_flag(confirm_overlay, LV_OBJ_FLAG_HIDDEN);

    lv_obj_t* confirm_panel = lv_obj_create(confirm_overlay);
    lv_obj_set_size(confirm_panel, 500, 300);
    lv_obj_center(confirm_panel);
    lv_obj_set_style_bg_color(confirm_panel, c.surface, 0);
    lv_obj_set_style_border_color(confirm_panel, c.danger, 0);
    lv_obj_set_style_border_width(confirm_panel, 2, 0);
    lv_obj_set_style_radius(confirm_panel, 24, 0);

    lv_obj_t* lbl_warn = lv_label_create(confirm_panel);
    lv_label_set_text(lbl_warn, (String(LV_SYMBOL_WARNING " ") + tr(StrId::BabySetConfirmSure)).c_str());
    lv_obj_set_style_text_font(lbl_warn, &lv_font_montserrat_28, 0);
    lv_obj_set_style_text_color(lbl_warn, c.text, 0);
    lv_obj_align(lbl_warn, LV_ALIGN_TOP_MID, 0, 40);

    lv_obj_t* btn_yes = lv_btn_create(confirm_panel);
    lv_obj_set_size(btn_yes, 180, 80);
    lv_obj_align(btn_yes, LV_ALIGN_BOTTOM_LEFT, 20, -30);
    SettingsUi::styleButton(btn_yes, SettingsUi::Btn::Danger);
    lv_obj_t* lbl_yes = lv_label_create(btn_yes); lv_label_set_text(lbl_yes, tr(StrId::Yes)); lv_obj_center(lbl_yes);
    lv_obj_add_event_cb(btn_yes, [](lv_event_t* e){ playToneI2S(800, 100, true); BabyCamApi_PowerOff(); lv_obj_add_flag(confirm_overlay, LV_OBJ_FLAG_HIDDEN); lv_obj_add_flag(settings_overlay, LV_OBJ_FLAG_HIDDEN); }, LV_EVENT_CLICKED, NULL);

    lv_obj_t* btn_no = lv_btn_create(confirm_panel);
    lv_obj_set_size(btn_no, 180, 80);
    lv_obj_align(btn_no, LV_ALIGN_BOTTOM_RIGHT, -20, -30);
    SettingsUi::styleButton(btn_no, SettingsUi::Btn::Tonal);
    lv_obj_t* lbl_no = lv_label_create(btn_no); lv_label_set_text(lbl_no, tr(StrId::No)); lv_obj_center(lbl_no);
    lv_obj_add_event_cb(btn_no, [](lv_event_t* e){ playToneI2S(600, 100, true); lv_obj_add_flag(confirm_overlay, LV_OBJ_FLAG_HIDDEN); }, LV_EVENT_CLICKED, NULL);


    // --- 3. MAIN SETTINGS MODAL ---
    settings_modal = lv_obj_create(settings_overlay);
    lv_obj_set_size(settings_modal, 900, 690);   // 690: Platz fuer die Overlay-Zeile
    lv_obj_center(settings_modal);
    lv_obj_set_style_bg_color(settings_modal, c.surface, 0);
    lv_obj_set_style_border_color(settings_modal, c.divider, 0);
    lv_obj_set_style_border_width(settings_modal, 1, 0);
    lv_obj_set_style_radius(settings_modal, 24, 0);
    lv_obj_set_scrollbar_mode(settings_modal, LV_SCROLLBAR_MODE_OFF); 
    lv_obj_add_flag(settings_modal, LV_OBJ_FLAG_CLICKABLE); // Absorbiert Klicks, damit der Hintergrund sie nicht fängt
    lv_obj_clear_flag(settings_modal, LV_OBJ_FLAG_GESTURE_BUBBLE);
    
    // Perfekte vertikale Verteilung der Zeilen
    lv_obj_set_flex_flow(settings_modal, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(settings_modal, LV_FLEX_ALIGN_SPACE_EVENLY, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_all(settings_modal, 15, 0);

    // ZEILE 1: Switches
    lv_obj_t* row1 = create_transparent_row(settings_modal, 840, 80);
    s_cont_sw[0] = create_setting_switch(row1, tr(StrId::BabySetFlash), &sw_flash);
    s_cont_sw[1] = create_setting_switch(row1, tr(StrId::BabySetScrFlash), &sw_scrflash);
    s_cont_sw[2] = create_setting_switch(row1, tr(StrId::BabySetCamScreen), &sw_camscreen);
    s_cont_sw[3] = create_setting_switch(row1, tr(StrId::BabySetCamStream), &sw_camstream);
    create_setting_switch(row1, tr(StrId::BabySetLowLat), &sw_lowlat);

    // ZEILE 2: Sliders
    s_row_qual_zoom = create_transparent_row(settings_modal, 840, 80);
    create_setting_slider(s_row_qual_zoom, tr(StrId::BabySetZoom), &slider_zoom);
    create_setting_slider(s_row_qual_zoom, tr(StrId::BabySetQuality), &slider_qual);

    // ZEILE 3: Speed & Dropdown
    s_row_speed_res = create_transparent_row(settings_modal, 840, 80);
    create_setting_slider(s_row_speed_res, tr(StrId::BabySetFpsMax), &slider_speed);

    lv_obj_t* cont_dd = lv_obj_create(s_row_speed_res);
    lv_obj_set_size(cont_dd, 400, 80);
    lv_obj_clear_flag(cont_dd, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_style_bg_opa(cont_dd, 0, 0);
    lv_obj_set_style_border_width(cont_dd, 0, 0);
    lv_obj_set_style_pad_all(cont_dd, 0, 0);

    lbl_res = lv_label_create(cont_dd);
    lv_label_set_text(lbl_res, tr(StrId::BabySetCamRes));
    lv_obj_set_style_text_color(lbl_res, c.text, 0);
    lv_obj_align(lbl_res, LV_ALIGN_TOP_LEFT, 10, 0);
    lv_obj_set_width(lbl_res, 380);
    lv_label_set_long_mode(lbl_res, LV_LABEL_LONG_DOT);

    dd_res = lv_dropdown_create(cont_dd);
    SettingsUi::styleDropdown(dd_res);
    UiSound_AttachClick(dd_res);
    lv_obj_set_style_text_font(dd_res, &lv_font_montserrat_16, 0);
    lv_obj_set_style_pad_ver(dd_res, 10, 0);
    lv_obj_set_size(dd_res, 360, 40);
    lv_obj_align(dd_res, LV_ALIGN_BOTTOM_MID, 0, -10);
    lv_obj_clear_flag(dd_res, LV_OBJ_FLAG_GESTURE_BUBBLE);
    // Gleiche Einstellung und Bedienung wie in den Einstellungen.
    lv_obj_add_event_cb(dd_res, CamResolutionUi_OnChanged, LV_EVENT_VALUE_CHANGED, NULL);

    // ZEILE 3b: Belichtung und lokale Aufnahme auf der Kamera
    s_row_expo_rec = create_transparent_row(settings_modal, 840, 80);
    create_setting_slider(s_row_expo_rec, tr(StrId::BabySetExpo), &slider_expo);

    lv_obj_t* btn_rec = lv_btn_create(s_row_expo_rec);
    lv_obj_set_size(btn_rec, 400, 60);
    SettingsUi::styleButton(btn_rec, SettingsUi::Btn::Danger);
    lv_obj_t* lbl_rec = lv_label_create(btn_rec);
    lv_label_set_text(lbl_rec, (String(LV_SYMBOL_VIDEO "  ") + tr(StrId::BabySetRecordToggle)).c_str());
    lv_obj_center(lbl_rec);
    lv_obj_add_event_cb(btn_rec, [](lv_event_t* e){
        playToneI2S(800, 100, true);
        BabyCamApi_RecordVideo();
    }, LV_EVENT_CLICKED, NULL);

    // ZEILE 3c: Video-Overlay auf den anderen Bildschirmen
    lv_obj_t* row3c = create_transparent_row(settings_modal, 840, 80);
    create_setting_dropdown(row3c, tr(StrId::BabySetPipFps), PIP_FPS_OPTIONS, &dd_pip_fps);
    s_cont_pip_res = create_setting_dropdown(row3c, tr(StrId::BabySetPipRes), tr(StrId::BabySetPipAuto), &dd_pip_res);

    lv_obj_t* btn_pip_reset = lv_btn_create(row3c);
    lv_obj_set_size(btn_pip_reset, 400, 60);
    SettingsUi::styleButton(btn_pip_reset, SettingsUi::Btn::Tonal);
    lv_obj_t* lbl_pip_reset = lv_label_create(btn_pip_reset);
    lv_label_set_text(lbl_pip_reset, (String(LV_SYMBOL_REFRESH "  ") + tr(StrId::BabySetPipReset)).c_str());
    lv_obj_center(lbl_pip_reset);
    lv_obj_add_event_cb(btn_pip_reset, [](lv_event_t* e){
        playToneI2S(800, 100, true);
        ViewVideoPip::resetLayout();
    }, LV_EVENT_CLICKED, NULL);

    // ZEILE 4: Action Buttons (Front/Main, Kamera suchen, Beenden)
    s_row_actions = create_transparent_row(settings_modal, 840, 70);

    lv_obj_t* btn_lense = lv_btn_create(s_row_actions);
    lv_obj_set_size(btn_lense, 270, 70);
    SettingsUi::styleButton(btn_lense, SettingsUi::Btn::Tonal);
    lv_obj_t* lbl_lense = lv_label_create(btn_lense); 
    lv_label_set_text(lbl_lense, tr(StrId::BabySetLenseToggle)); 
    lv_obj_center(lbl_lense);
    lv_obj_add_event_cb(btn_lense, [](lv_event_t* e){ playToneI2S(800, 100, true); BabyCamApi_ToggleLense(); }, LV_EVENT_CLICKED, NULL);

    btn_find = lv_btn_create(s_row_actions);
    lv_obj_set_size(btn_find, 270, 70);
    SettingsUi::styleButton(btn_find, SettingsUi::Btn::Tonal);
    lv_obj_t* lbl_find = lv_label_create(btn_find); 
    lv_label_set_text(lbl_find, tr(StrId::BabySetFindCam)); 
    lv_obj_center(lbl_find);
    lv_obj_add_event_cb(btn_find, findClicked, LV_EVENT_CLICKED, NULL);
    find_panel = nullptr;   // gehoerte zum vorherigen Bildschirm

    lv_obj_t* btn_pwr = lv_btn_create(s_row_actions);
    lv_obj_set_size(btn_pwr, 270, 70);
    SettingsUi::styleButton(btn_pwr, SettingsUi::Btn::Danger);
    lv_obj_t* lbl_pwr = lv_label_create(btn_pwr); 
    lv_label_set_text(lbl_pwr, tr(StrId::BabySetPowerOff)); 
    lv_obj_center(lbl_pwr);
    lv_obj_add_event_cb(btn_pwr, [](lv_event_t* e){ playToneI2S(800, 100, true); lv_obj_clear_flag(confirm_overlay, LV_OBJ_FLAG_HIDDEN); lv_obj_move_foreground(confirm_overlay); }, LV_EVENT_CLICKED, NULL);

    // ZEILE 5: Schließen Button (ganz unten, gleiche Hoehe wie Action Buttons)
    lv_obj_t* btn_close = lv_btn_create(settings_modal);
    lv_obj_set_size(btn_close, 840, 70);
    SettingsUi::styleButton(btn_close, SettingsUi::Btn::Primary);
    lv_obj_t* lbl_close = lv_label_create(btn_close); 
    lv_label_set_text(lbl_close, tr(StrId::Close)); 
    lv_obj_center(lbl_close);
    lv_obj_add_event_cb(btn_close, [](lv_event_t* e){ playToneI2S(600, 100, true); lv_obj_add_flag(settings_overlay, LV_OBJ_FLAG_HIDDEN); }, LV_EVENT_CLICKED, NULL);
}

void ViewBabySettings_Show() {
    if (!settings_overlay) return;

    const CameraCapabilities caps = CameraProfiles_ActiveCaps();
    auto setVis = [](lv_obj_t* o, bool show) {
        if (!o) return;
        if (show) lv_obj_clear_flag(o, LV_OBJ_FLAG_HIDDEN);
        else      lv_obj_add_flag(o, LV_OBJ_FLAG_HIDDEN);
    };
    for (int i = 0; i < 4; i++) setVis(s_cont_sw[i], caps.hasBabyCamApi);
    setVis(s_row_qual_zoom, caps.hasBabyCamApi);
    setVis(s_row_speed_res, caps.hasBabyCamApi);
    setVis(s_row_expo_rec,  caps.hasBabyCamApi);
    setVis(s_row_actions,   caps.hasBabyCamApi);
    setVis(s_cont_pip_res,  caps.hasResolutionApi);
    if (settings_modal) {
        lv_obj_set_height(settings_modal, caps.hasBabyCamApi ? 690 : LV_SIZE_CONTENT);
        lv_obj_set_style_pad_row(settings_modal, caps.hasBabyCamApi ? 0 : 18, 0);
        lv_obj_center(settings_modal);
    }

    // Eine Ergebnisliste vom letzten Mal nicht wieder zeigen.
    findClosePanel();
    if (!CameraScanner::isScanning) {
        s_findPending = false;   // z.B. von der Einstellungsseite abgeholt
        lv_obj_clear_state(btn_find, LV_STATE_DISABLED);
        findSetLabel(tr(StrId::BabySetFindCam));
    }

    // Aktuelle Werte einspielen
    lv_slider_set_value(slider_zoom, camZoom, LV_ANIM_OFF);
    lv_slider_set_value(slider_qual, camQuality, LV_ANIM_OFF);
    lv_slider_set_value(slider_speed, 100 - camSpeed, LV_ANIM_OFF);   // Eco-Stufe -> Bildrate

    slider_sync_value(slider_zoom);
    slider_sync_value(slider_qual);
    slider_sync_value(slider_speed);

    // Belichtung beim ersten Oeffnen aus dem Flash nachladen.
    static bool expoLoaded = false;
    if (!expoLoaded) {
        Preferences prefs; prefs.begin("catmat", true);
        camExposure = prefs.getInt("camExpo", 50);
        prefs.end();
        expoLoaded = true;
    }
    lv_slider_set_value(slider_expo, camExposure, LV_ANIM_OFF);
    slider_sync_value(slider_expo);

    if (videoLowLatency) lv_obj_add_state(sw_lowlat, LV_STATE_CHECKED);
    else                 lv_obj_clear_state(sw_lowlat, LV_STATE_CHECKED);
    
    if(camFlash) lv_obj_add_state(sw_flash, LV_STATE_CHECKED); else lv_obj_clear_state(sw_flash, LV_STATE_CHECKED);
    if(camScrFlash) lv_obj_add_state(sw_scrflash, LV_STATE_CHECKED); else lv_obj_clear_state(sw_scrflash, LV_STATE_CHECKED);
    if(camScreenOn) lv_obj_add_state(sw_camscreen, LV_STATE_CHECKED); else lv_obj_clear_state(sw_camscreen, LV_STATE_CHECKED);
    if(camStatus == "PLAY") lv_obj_add_state(sw_camstream, LV_STATE_CHECKED); else lv_obj_clear_state(sw_camstream, LV_STATE_CHECKED);
    
    // Kamera-Aufloesung (gemeinsam mit den Einstellungen, siehe CamResolutionUi).
    // Der Hinweis steht im Titel - der Platz neben dem Dropdown ist belegt.
    CamResolutionUi_Fill(dd_res);
    const String resHint = CamResolutionUi_Hint();
    if (resHint.length() > 0) lv_label_set_text_fmt(lbl_res, tr(StrId::BabySetResFmt), resHint.c_str());
    else                      lv_label_set_text(lbl_res, tr(StrId::BabySetCamRes));

    // --- Video-Overlay ---
    int fpsIdx = 0;
    for (int i = 0; i < PIP_FPS_COUNT; i++) {
        if (PIP_FPS_VALUES[i] <= BabyService_GetPipFps()) fpsIdx = i;
    }
    lv_dropdown_set_selected(dd_pip_fps, fpsIdx);

    // Aufloesungen der Kamera (oder die zuletzt bekannte Liste), davor
    // "Automatisch". Eine gespeicherte, die die Kamera nicht mehr anbietet,
    // faellt auf "Automatisch" zurueck - genau das tut auch der BabyService.
    const String pipList = BabyService_GetResolutionOptions();
    const String pipSet  = BabyService_GetPipResolutionSetting();
    String pipOpts = tr(StrId::BabySetPipAuto);
    int pipSel = 0, idx = 1, start = 0;
    while (pipList.length() > 0 && start <= (int)pipList.length()) {
        int end = pipList.indexOf('\n', start);
        if (end < 0) end = pipList.length();
        const String entry = pipList.substring(start, end);
        start = end + 1;
        if (entry.length() == 0) continue;
        pipOpts += "\n" + entry;
        if (entry == pipSet) pipSel = idx;
        idx++;
    }
    lv_dropdown_set_options(dd_pip_res, pipOpts.c_str());
    lv_dropdown_set_selected(dd_pip_res, pipSel);
    
    // Komplettes Overlay einblenden und sicherstellen, dass es ganz oben liegt
    lv_obj_clear_flag(settings_overlay, LV_OBJ_FLAG_HIDDEN);
    lv_obj_move_foreground(settings_overlay);
}

void ViewBabySettings_Update() {
    // Nur das Ergebnis der Kamerasuche abholen (ein einmaliger Uebergang).
    findPoll();

    // Sonst LEER! Die UI-Updates wurden aus der Loop verbannt.
    // Das verhinderte das Dropdown daran, offen zu bleiben, 
    // weil das Parent ständig über die Dropdown-Liste gezeichnet wurde.
}