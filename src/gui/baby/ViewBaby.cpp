#include "ViewBaby.h"
#include "I18n.h"
#include "GuiManager.h"
#include "SharedData.h"
#include "SystemLogic.h" 
#include "AudioStreamLogic.h"
#include "BabyCamApi.h"
#include "BabyService.h"
#include "CameraProfiles.h"
#include "ViewTopbar.h"
#include "ViewBabySettings.h"
#include "RemoteBgService.h"
#include "HaDialogRemotePad.h"
#include "UiTheme.h"      // Rollenfarben (Hell/Dunkel)
#include "DebugFlags.h"
#if DIAG_TEST_TOOLS
#include "DiagTouch.h"    // kuenstliche Beruehrung der USB-Fernsteuerung
#endif
#include <WiFi.h>

static lv_obj_t * cam_image_obj = nullptr; 
static lv_obj_t * cam_touch_overlay = nullptr; 
static lv_obj_t * lbl_cam_status = nullptr;
static lv_obj_t * lbl_play_icon = nullptr; 

static lv_obj_t * btn_audio = nullptr;
static lv_obj_t * lbl_audio = nullptr;
static lv_obj_t * btn_fs = nullptr;
static lv_obj_t * lbl_fs = nullptr;
static lv_obj_t * lbl_fps = nullptr; 
static lv_obj_t * fs_black_overlay = nullptr; 
static lv_obj_t * btn_ptt = nullptr;
static lv_obj_t * btn_mute = nullptr;
static lv_obj_t * lbl_mute = nullptr;
static lv_obj_t * btn_settings = nullptr;
static lv_obj_t * lbl_cam_bat_main = nullptr;
static lv_obj_t * lbl_cam_bat_fs = nullptr;
static lv_obj_t * btn_profile = nullptr;
static lv_obj_t * lbl_profile = nullptr;
static lv_obj_t * profile_overlay = nullptr;
static lv_obj_t * btn_remote_bg = nullptr;
static lv_obj_t * lbl_remote_bg = nullptr;
static int s_lastRemBgState = -1;
static bool s_remLongHandled = false;

// Zuletzt gesetzte Farbe des Alarmknopfs (0xRRGGBB); ungueltig = 0xFFFFFFFF,
// damit der erste Durchlauf immer zeichnet.
static uint32_t s_lastBtnColor = 0xFFFFFFFF; 
static int s_lastBtnStateForText = -1;
static bool s_lastCamRemotePaused = false;
static bool s_lastModeHasVideo = false;

static void view_baby_del_cb(lv_event_t * e) {
    // Die Ansicht ist weg - Video und Audio laufen nach dem gewaehlten Modus
    // weiter (BabyService). Nur Gegensprechen gehoert ausschliesslich hierher:
    // der PTT-Knopf existiert nicht mehr und kann kein RELEASED mehr liefern.
    BabyService_SetBabyViewVisible(false);
    AudioStreamLogic_StopPTT();
    pttSwipeLock = false;

    cam_image_obj = nullptr; cam_touch_overlay = nullptr; lbl_cam_status = nullptr;
    lbl_play_icon = nullptr; btn_audio = nullptr; lbl_audio = nullptr; btn_fs = nullptr;
    lbl_fs = nullptr; lbl_fps = nullptr; fs_black_overlay = nullptr; btn_ptt = nullptr;
    btn_mute = nullptr; lbl_mute = nullptr; btn_settings = nullptr;
    lbl_cam_bat_main = nullptr; lbl_cam_bat_fs = nullptr;
    btn_profile = nullptr; lbl_profile = nullptr; profile_overlay = nullptr;
    btn_remote_bg = nullptr; lbl_remote_bg = nullptr; s_remLongHandled = false;
}

// Knopf und Symbol folgen dem Modus des BabyService, siehe syncModeControls().
static void btn_audio_event_cb(lv_event_t * e) {
    playToneI2S(800, 100, true); 
    lv_obj_t * btn = (lv_obj_t *)lv_event_get_target(e);
    BabyService_SetAudio(lv_obj_has_state(btn, LV_STATE_CHECKED));
}

static void btn_fs_event_cb(lv_event_t * e) {
    if (!isStreamActive) return; 
    playToneI2S(800, 100, true); 
    lv_obj_clear_flag(fs_black_overlay, LV_OBJ_FLAG_HIDDEN);
    lv_refr_now(NULL); 
    vidFSMode = true;  
}

// Verlaesst den Vollbildmodus vollstaendig und ist mehrfach aufrufbar.
//
// Der Zustandswechsel gehoert HIERHER und nicht zum Aufrufer: frueher musste
// jeder Aufrufer `vidFSMode` selbst zuruecksetzen. Wer das vergass, liess die
// Oberflaeche in einem Zwischenzustand zurueck - schwarzes Vollbild ohne
// Bedienelemente und ohne Weg heraus.
void ViewBaby_ExitFS() {
    vidFSMode = false;

    if (fs_black_overlay) lv_obj_add_flag(fs_black_overlay, LV_OBJ_FLAG_HIDDEN);

    if (cam_image_obj) {
        // Die Bildquelle bewusst loeschen statt ihre alten Masse zu uebernehmen.
        // Im Vollbild wird der Deskriptor nicht gepflegt (dort geht das Bild
        // direkt ueber den PPA), nach einem Aufloesungswechsel stuenden darin
        // also die Masse der VORIGEN Aufloesung. Das naechste Bild im
        // Fenstermodus setzt ihn ohnehin neu.
        lv_img_set_src(cam_image_obj, NULL);
        lv_img_set_zoom(cam_image_obj, 256); 
        lv_obj_align(cam_image_obj, LV_ALIGN_CENTER, 0, -20);
    }

    // Die Kopfleiste wird beim Betreten des Vollbilds ausgeblendet und muss
    // hier wieder erscheinen - sonst ist der Bildschirm bedienbar, sieht aber
    // weiter nach Vollbild aus.
    ViewTopbar_SetHidden(false);

    lv_obj_invalidate(lv_scr_act());
}

static void cam_image_event_cb(lv_event_t * e) {
    lv_event_code_t code = lv_event_get_code(e);
    if (code == LV_EVENT_CLICKED) {
        playToneI2S(800, 100, true); 

        // Im Vollbild ist der Tipper die Geste zum Verlassen - nicht zum
        // Pausieren. Sonst gibt es im Vollbild keinen Weg zurueck, ohne
        // vorher den Stream abzuwuergen. Pausieren geht danach im
        // Normalmodus ueber denselben Tipper.
        if (vidFSMode) {
            ViewBaby_ExitFS();
            return;
        }

        // Wie bisher: Abspielen startet Bild UND Ton, Pausieren beendet
        // beides. Den Ton allein schaltet der Audio-Knopf.
        if (!BabyMode_HasVideo(BabyService_GetMode())) {
            BabyService_SetMode(BabyMode::VideoAudio);
            ViewBaby_SetStatus(tr(StrId::VidConnecting));
        } else {
            BabyService_SetMode(BabyMode::Off);
            ViewBaby_SetStatus(tr(StrId::BabyPaused));
        }
    } 
}

static void btn_ptt_event_cb(lv_event_t * e) {
    lv_event_code_t code = lv_event_get_code(e);
    if(code == LV_EVENT_PRESSED) {
#if DIAG_TEST_TOOLS
        // Die USB-Fernsteuerung spricht nie ins Kinderzimmer: ein kuenstlicher
        // Tipper (DiagTouch) loest kein Push-to-Talk aus - auch nicht aus Versehen.
        // Das RELEASED danach beendet dann nur ein PTT, das nie begonnen hat.
        if (DiagTouch_IsActive()) return;
#endif
        playToneI2S(800, 100, true); 
        lv_obj_set_style_bg_color(btn_ptt, lv_color_hex(0x00FF00), 0);
        lv_label_set_text(lv_obj_get_child(btn_ptt, 0), (String(LV_SYMBOL_AUDIO " ") + tr(StrId::BabyPttTalk)).c_str());
        pttSwipeLock = true; 
        AudioStreamLogic_StartPTT();
    }
    else if(code == LV_EVENT_RELEASED || code == LV_EVENT_PRESS_LOST) {
        lv_obj_set_style_bg_color(btn_ptt, lv_color_hex(0x4FA5D6), 0);
        lv_label_set_text(lv_obj_get_child(btn_ptt, 0), (String(LV_SYMBOL_MUTE " ") + tr(StrId::BabyPttReady)).c_str());
        AudioStreamLogic_StopPTT();
        pttSwipeLock = false; 
    }
}

// Erster Druck quittiert den Alarm (Ton und Popup aus), der zweite setzt ihn
// zurueck. Die Mixer-Lautstaerke des Babyphones bleibt dabei unberuehrt.
static void btn_mute_event_cb(lv_event_t * e) { 
    playToneI2S(800, 100, true); 
    if (babyAlarmActive) {
        if (!babyAlarmAcked) babyAlarmAcked = true; 
        else { babyAlarmActive = false; babyAlarmAcked = false; }
    } else {
        isBabyArmed = !isBabyArmed;
    }
}

void ViewBaby_SetImage(const void* src) {
    if (gui.getCurrentScreen() != SCREEN_BABY) return; 
    
    if (cam_image_obj) {
        lv_img_dsc_t* dsc = (lv_img_dsc_t*)src; 
        
        if (dsc->header.w > 0 && dsc->header.h > 0) {
            // Die Zoom-Skalierung (lv_img_set_zoom) wurde bereits performant 
            // im VideoLogic-Task angewendet! Wir setzen hier nur noch die Quelle.
            lv_img_set_src(cam_image_obj, src);
            
            if (vidFSMode) {
                // Im Fullscreen-Modus (falls LVGL überhaupt noch zeichnet)
                lv_obj_set_size(cam_image_obj, dsc->header.w, dsc->header.h);
                lv_obj_align(cam_image_obj, LV_ALIGN_CENTER, 0, 0);
                lv_obj_move_foreground(cam_image_obj); 
            } else {
                // Im normalen UI-Modus
                lv_obj_set_size(cam_image_obj, dsc->header.w, dsc->header.h);
                lv_obj_align(cam_image_obj, LV_ALIGN_CENTER, 0, -20); 
            }
            
            lv_obj_invalidate(cam_image_obj); 
            
            if (lbl_cam_status) {
                lv_obj_add_flag(lbl_cam_status, LV_OBJ_FLAG_HIDDEN); 
            }
        } else {
            // Der Decoder laesst solche Bilder gar nicht durch (Probe vor dem
            // Dekodieren). Bleibt als Anzeige, falls sich das je aendert; der
            // Stream laeuft weiter - ein einzelnes kaputtes Bild ist kein
            // Grund, den Modus zu wechseln.
            ViewBaby_SetStatus(tr(StrId::BabySizeZeroErr));
        }
    }
}



static void setStatusLabel(const char* text) {
    if (lbl_cam_status) { 
        lv_obj_clear_flag(lbl_cam_status, LV_OBJ_FLAG_HIDDEN); 
        String padded = String("                                                                                ") + LV_SYMBOL_IMAGE + " " + text;
        lv_label_set_text(lbl_cam_status, padded.c_str()); 
    }
}

// Wird auch aus dem Video-Netz-Task gerufen (unter der LVGL-Sperre). Der
// Stream laeuft inzwischen auch, wenn die Baby-Ansicht nicht sichtbar ist -
// dann gibt es kein Ziel fuer die Meldung.
void ViewBaby_SetStatus(const char* text) {
    if (gui.getCurrentScreen() != SCREEN_BABY) return; 
    setStatusLabel(text);
}

static void setStatusLabel(const char* text);
static void updateProfileButton();

// Gleicht Abspielsymbol und Audio-Knopf mit dem Modus des BabyService ab.
// Der Modus kann sich ausserhalb dieser Ansicht aendern (QuickSettings, MQTT,
// Alarm); deshalb wird er hier gelesen statt im Klick-Callback gesetzt.
static void syncModeControls() {
    const BabyMode m = BabyService_GetMode();
    const CameraCapabilities caps = CameraProfiles_ActiveCaps();

    if (lbl_play_icon) {
        const bool iconHidden = lv_obj_has_flag(lbl_play_icon, LV_OBJ_FLAG_HIDDEN);
        if (BabyMode_HasVideo(m) != iconHidden) {
            if (BabyMode_HasVideo(m)) lv_obj_add_flag(lbl_play_icon, LV_OBJ_FLAG_HIDDEN);
            else                      lv_obj_clear_flag(lbl_play_icon, LV_OBJ_FLAG_HIDDEN);
        }
    }

    if (btn_audio && lbl_audio) {
        if (!caps.hasAudio) {
            lv_obj_add_flag(btn_audio, LV_OBJ_FLAG_HIDDEN);
        } else {
            lv_obj_clear_flag(btn_audio, LV_OBJ_FLAG_HIDDEN);
            const bool checked = lv_obj_has_state(btn_audio, LV_STATE_CHECKED);
            if (BabyMode_HasAudio(m) != checked) {
                if (BabyMode_HasAudio(m)) {
                    lv_obj_add_state(btn_audio, LV_STATE_CHECKED);
                    lv_label_set_text(lbl_audio, LV_SYMBOL_VOLUME_MAX);
                } else {
                    lv_obj_clear_state(btn_audio, LV_STATE_CHECKED);
                    lv_label_set_text(lbl_audio, LV_SYMBOL_MUTE);
                }
            }
        }
    }

    if (btn_ptt) {
        if (caps.hasPtt) lv_obj_clear_flag(btn_ptt, LV_OBJ_FLAG_HIDDEN);
        else             lv_obj_add_flag(btn_ptt, LV_OBJ_FLAG_HIDDEN);
    }
}

static const char* profileTypeTag(CameraType t) {
    switch (t) {
        case CameraType::BabyCam:      return tr(StrId::BabyProfTypeBabyCam);
        case CameraType::HttpMjpeg:    return tr(StrId::BabyProfTypeMjpeg);
        case CameraType::HttpSnapshot: return tr(StrId::BabyProfTypeSnapshot);
    }
    return "";
}

static void updateProfileButton() {
    if (!lbl_profile) return;
    CameraProfile prof = {};
    CameraProfiles_GetActiveCopy(&prof);
    lv_label_set_text(lbl_profile, (String(LV_SYMBOL_VIDEO " ") + prof.name).c_str());
}

static void syncRemoteBgButton() {
    if (!btn_remote_bg || !lbl_remote_bg) return;
    const RemoteBgState st = RemoteBg_GetState();
    if ((int)st == s_lastRemBgState) return;
    s_lastRemBgState = (int)st;

    const UiColors& c = UiTheme::c();
    if (st == RemoteBgState::Active) {
        lv_obj_set_style_bg_color(btn_remote_bg, c.ok, 0);
        lv_obj_set_style_border_width(btn_remote_bg, 0, 0);
        lv_obj_set_style_text_color(btn_remote_bg, c.onPrimary, 0);
        lv_label_set_text(lbl_remote_bg, LV_SYMBOL_PAUSE " Remote");
    } else if (st == RemoteBgState::Paused) {
        lv_obj_set_style_bg_color(btn_remote_bg, c.warnBg, 0);
        lv_obj_set_style_border_width(btn_remote_bg, 1, 0);
        lv_obj_set_style_border_color(btn_remote_bg, c.warn, 0);
        lv_obj_set_style_text_color(btn_remote_bg, c.warn, 0);
        lv_label_set_text(lbl_remote_bg, LV_SYMBOL_PLAY " Remote");
    } else {
        lv_obj_set_style_bg_color(btn_remote_bg, c.surface2, 0);
        lv_obj_set_style_border_width(btn_remote_bg, 0, 0);
        lv_obj_set_style_text_color(btn_remote_bg, c.text, 0);
        lv_label_set_text(lbl_remote_bg, LV_SYMBOL_KEYBOARD " Remote");
    }
}

static void closeProfileModal() {
    if (profile_overlay) {
        lv_obj_del_async(profile_overlay);
        profile_overlay = nullptr;
    }
}

static void openProfileModal() {
    closeProfileModal();
    lv_obj_t* scr = lv_scr_act();
    if (!scr) return;
    const UiColors& c = UiTheme::c();

    profile_overlay = lv_obj_create(scr);
    lv_obj_set_size(profile_overlay, 1280, 720);
    lv_obj_center(profile_overlay);
    lv_obj_set_style_bg_color(profile_overlay, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(profile_overlay, 170, 0);
    lv_obj_set_style_border_width(profile_overlay, 0, 0);
    lv_obj_clear_flag(profile_overlay, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_flag(profile_overlay, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(profile_overlay, LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_add_event_cb(profile_overlay, [](lv_event_t* e) {
        if (lv_event_get_target(e) == profile_overlay) {
            playToneI2S(600, 80, true);
            closeProfileModal();
        }
    }, LV_EVENT_CLICKED, nullptr);

    lv_obj_t* panel = lv_obj_create(profile_overlay);
    lv_obj_set_size(panel, 620, LV_SIZE_CONTENT);
    lv_obj_set_style_max_height(panel, 620, 0);
    lv_obj_center(panel);
    lv_obj_set_style_bg_color(panel, c.surface, 0);
    lv_obj_set_style_border_color(panel, c.divider, 0);
    lv_obj_set_style_border_width(panel, 1, 0);
    lv_obj_set_style_radius(panel, 24, 0);
    lv_obj_set_style_pad_all(panel, 24, 0);
    lv_obj_set_style_pad_row(panel, 12, 0);
    lv_obj_set_flex_flow(panel, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_scroll_dir(panel, LV_DIR_VER);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_GESTURE_BUBBLE);

    lv_obj_t* title = lv_label_create(panel);
    lv_label_set_text(title, tr(StrId::BabyProfilesTitle));
    lv_obj_set_style_text_font(title, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(title, c.text, 0);

    lv_obj_t* sub = lv_label_create(panel);
    lv_label_set_text(sub, tr(StrId::BabyProfilesSub));
    lv_obj_set_style_text_font(sub, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(sub, c.muted, 0);

    const uint8_t count = CameraProfiles_Count();
    const uint8_t active = CameraProfiles_GetActiveIndex();
    for (uint8_t i = 0; i < count; i++) {
        CameraProfile p = {};
        if (!CameraProfiles_GetCopy(i, &p)) continue;
        const bool isAct = (i == active);

        lv_obj_t* item = lv_btn_create(panel);
        lv_obj_set_size(item, lv_pct(100), 64);
        lv_obj_set_style_radius(item, 14, 0);
        lv_obj_set_style_shadow_width(item, 0, 0);
        lv_obj_set_style_bg_color(item, isAct ? c.primary : c.surface2, 0);
        lv_obj_set_style_text_color(item, isAct ? c.onPrimary : c.text, 0);
        lv_obj_set_flex_flow(item, LV_FLEX_FLOW_ROW);
        lv_obj_set_flex_align(item, LV_FLEX_ALIGN_SPACE_BETWEEN, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
        lv_obj_set_style_pad_hor(item, 18, 0);
        lv_obj_add_event_cb(item, [](lv_event_t* e) {
            const uint8_t sel = (uint8_t)(uintptr_t)lv_event_get_user_data(e);
            playToneI2S(800, 100, true);
            CameraProfiles_SetActive(sel);
            BabyService_OnProfileChanged();
            closeProfileModal();
            updateProfileButton();
            syncModeControls();
    syncRemoteBgButton();
            if (BabyMode_HasVideo(BabyService_GetMode())) {
                setStatusLabel(tr(StrId::VidConnecting));
            }
        }, LV_EVENT_CLICKED, (void*)(uintptr_t)i);

        lv_obj_t* ln = lv_label_create(item);
        lv_label_set_text(ln, p.name);
        lv_obj_set_style_text_font(ln, &lv_font_montserrat_20, 0);

        lv_obj_t* lt = lv_label_create(item);
        lv_label_set_text(lt, profileTypeTag(p.type));
        lv_obj_set_style_text_font(lt, &lv_font_montserrat_14, 0);
        if (!isAct) lv_obj_set_style_text_color(lt, c.muted, 0);
    }

    lv_obj_t* closeBtn = lv_btn_create(panel);
    lv_obj_set_size(closeBtn, lv_pct(100), 54);
    lv_obj_set_style_radius(closeBtn, 14, 0);
    lv_obj_set_style_shadow_width(closeBtn, 0, 0);
    lv_obj_set_style_bg_color(closeBtn, c.surface2, 0);
    lv_obj_set_style_text_color(closeBtn, c.text, 0);
    lv_obj_add_event_cb(closeBtn, [](lv_event_t*) {
        playToneI2S(600, 80, true);
        closeProfileModal();
    }, LV_EVENT_CLICKED, nullptr);
    lv_obj_t* lc = lv_label_create(closeBtn);
    lv_label_set_text(lc, tr(StrId::Close));
    lv_obj_center(lc);
}

lv_obj_t* ViewBaby::build() {
    s_lastBtnColor = 0xFFFFFFFF; s_lastBtnStateForText = -1;
    s_lastRemBgState = -1; s_remLongHandled = false;

    // Der Modus bleibt beim Betreten erhalten - laeuft schon Video oder Ton,
    // geht es nahtlos weiter. Die Ansicht haelt die Kamerasitzung auch im
    // Modus "Aus" offen (Akkustand, Einstellungen).
    BabyService_SetBabyViewVisible(true);

    lv_obj_t* scr = lv_obj_create(NULL);
    if (!scr) return nullptr;
    lv_obj_add_event_cb(scr, view_baby_del_cb, LV_EVENT_DELETE, NULL);
    const UiColors& c = UiTheme::c();
    lv_obj_set_style_bg_color(scr, c.bg, 0);
    lv_obj_add_event_cb(scr, GuiManager::gestureEventWrapper, LV_EVENT_GESTURE, &gui);
    lv_obj_set_scrollbar_mode(scr, LV_SCROLLBAR_MODE_OFF);

    ViewTopbar_Create(scr, true);

    cam_image_obj = lv_img_create(scr); 
    lv_obj_set_size(cam_image_obj, 1024, 576); 
    lv_obj_align(cam_image_obj, LV_ALIGN_CENTER, 0, -20); 

    lbl_fps = lv_label_create(scr);
    lv_obj_set_style_text_color(lbl_fps, c.ok, 0);
    lv_obj_align_to(lbl_fps, cam_image_obj, LV_ALIGN_TOP_LEFT, 15, 15);
    lv_obj_add_flag(lbl_fps, LV_OBJ_FLAG_HIDDEN); 
    
    lbl_cam_bat_main = lv_label_create(scr);
    // Liegt ueber dem Videobild: weiss auf dunkler Pille, damit es auf
    // Bild und hellem Hintergrund gleichermassen lesbar bleibt.
    lv_obj_set_style_text_color(lbl_cam_bat_main, lv_color_white(), 0);
    lv_obj_set_style_bg_color(lbl_cam_bat_main, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(lbl_cam_bat_main, 150, 0);
    lv_obj_set_style_pad_hor(lbl_cam_bat_main, 10, 0);
    lv_obj_set_style_pad_ver(lbl_cam_bat_main, 4, 0);
    lv_obj_set_style_radius(lbl_cam_bat_main, 12, 0);
    lv_obj_align_to(lbl_cam_bat_main, cam_image_obj, LV_ALIGN_TOP_RIGHT, -15, 15);

    lbl_play_icon = lv_label_create(cam_image_obj);
    lv_label_set_text(lbl_play_icon, LV_SYMBOL_PLAY);
    lv_obj_set_style_text_font(lbl_play_icon, &lv_font_montserrat_48, 0); 
    lv_obj_set_style_text_color(lbl_play_icon, lv_color_white(), 0);
    lv_obj_set_style_bg_color(lbl_play_icon, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(lbl_play_icon, 150, 0); 
    lv_obj_set_style_pad_all(lbl_play_icon, 30, 0);
    lv_obj_set_style_radius(lbl_play_icon, 80, 0); 
    lv_obj_align(lbl_play_icon, LV_ALIGN_CENTER, 0, 0); 

    lbl_cam_status = lv_label_create(scr);
    lv_obj_set_width(lbl_cam_status, 1280); 
    lv_label_set_long_mode(lbl_cam_status, LV_LABEL_LONG_SCROLL_CIRCULAR);
    lv_obj_set_style_text_font(lbl_cam_status, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(lbl_cam_status, c.muted, 0);
    lv_obj_align(lbl_cam_status, LV_ALIGN_TOP_MID, 0, 85); 
    lv_label_set_text(lbl_cam_status, ""); 

    cam_touch_overlay = lv_obj_create(scr);
    lv_obj_set_size(cam_touch_overlay, 1024, 576);
    lv_obj_align(cam_touch_overlay, LV_ALIGN_CENTER, 0, -20);
    lv_obj_set_style_bg_opa(cam_touch_overlay, 0, 0); 
    lv_obj_set_style_border_width(cam_touch_overlay, 0, 0);
    lv_obj_add_flag(cam_touch_overlay, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(cam_touch_overlay, LV_OBJ_FLAG_GESTURE_BUBBLE); 
    lv_obj_add_event_cb(cam_touch_overlay, cam_image_event_cb, LV_EVENT_ALL, NULL);

    btn_audio = lv_btn_create(scr);
    lv_obj_set_size(btn_audio, 100, 100); 
    lv_obj_align_to(btn_audio, cam_touch_overlay, LV_ALIGN_BOTTOM_LEFT, 15, -15);
    lv_obj_add_flag(btn_audio, LV_OBJ_FLAG_CHECKABLE);
    lv_obj_clear_flag(btn_audio, LV_OBJ_FLAG_GESTURE_BUBBLE); 
    lv_obj_set_style_radius(btn_audio, 50, 0); 
    // Runde Bedienknoepfe: tonal im Ruhezustand, primaer wenn aktiv.
    lv_obj_set_style_shadow_width(btn_audio, 0, 0);
    lv_obj_set_style_bg_color(btn_audio, c.surface2, LV_STATE_DEFAULT);
    lv_obj_set_style_text_color(btn_audio, c.text, LV_STATE_DEFAULT);
    lv_obj_set_style_bg_color(btn_audio, c.primary, LV_STATE_CHECKED);
    lv_obj_set_style_text_color(btn_audio, c.onPrimary, LV_STATE_CHECKED);
    lv_obj_add_event_cb(btn_audio, btn_audio_event_cb, LV_EVENT_VALUE_CHANGED, NULL);
    lbl_audio = lv_label_create(btn_audio);
    lv_label_set_text(lbl_audio, LV_SYMBOL_MUTE);
    lv_obj_center(lbl_audio);

    btn_fs = lv_btn_create(scr);
    lv_obj_set_size(btn_fs, 100, 100); 
    lv_obj_align_to(btn_fs, cam_touch_overlay, LV_ALIGN_BOTTOM_RIGHT, -15, -15);
    lv_obj_clear_flag(btn_fs, LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_set_style_bg_color(btn_fs, c.surface2, 0);
    lv_obj_set_style_text_color(btn_fs, c.text, 0);
    lv_obj_set_style_shadow_width(btn_fs, 0, 0);
    lv_obj_set_style_radius(btn_fs, 50, 0); 
    lv_obj_add_event_cb(btn_fs, btn_fs_event_cb, LV_EVENT_CLICKED, NULL);
    lbl_fs = lv_label_create(btn_fs);
    lv_label_set_text(lbl_fs, "[ ]"); 
    lv_obj_center(lbl_fs);
    
    btn_settings = lv_btn_create(scr);
    lv_obj_set_size(btn_settings, 80, 80); 
    lv_obj_align(btn_settings, LV_ALIGN_TOP_RIGHT, -20, 90);
    lv_obj_set_style_bg_color(btn_settings, c.surface2, 0);
    lv_obj_set_style_text_color(btn_settings, c.text, 0);
    lv_obj_set_style_shadow_width(btn_settings, 0, 0);
    lv_obj_set_style_radius(btn_settings, 40, 0); 
    lv_obj_add_event_cb(btn_settings, [](lv_event_t* e){ playToneI2S(800, 100, true); ViewBabySettings_Show(); }, LV_EVENT_CLICKED, NULL);
    lv_obj_t* lbl_set = lv_label_create(btn_settings);
    lv_label_set_text(lbl_set, LV_SYMBOL_SETTINGS); 
    lv_obj_center(lbl_set);

    btn_profile = lv_btn_create(scr);
    lv_obj_set_size(btn_profile, 112, 54);
    lv_obj_align(btn_profile, LV_ALIGN_TOP_LEFT, 10, 90);
    lv_obj_set_style_bg_color(btn_profile, c.surface2, 0);
    lv_obj_set_style_text_color(btn_profile, c.text, 0);
    lv_obj_set_style_shadow_width(btn_profile, 0, 0);
    lv_obj_set_style_radius(btn_profile, 22, 0);
    lv_obj_set_style_pad_hor(btn_profile, 8, 0);
    lv_obj_clear_flag(btn_profile, LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_add_event_cb(btn_profile, [](lv_event_t*) {
        playToneI2S(800, 80, true);
        openProfileModal();
    }, LV_EVENT_CLICKED, nullptr);
    lbl_profile = lv_label_create(btn_profile);
    lv_obj_set_width(lbl_profile, 96);
    lv_label_set_long_mode(lbl_profile, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_font(lbl_profile, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_align(lbl_profile, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_center(lbl_profile);
    updateProfileButton();

    btn_remote_bg = lv_btn_create(scr);
    lv_obj_set_size(btn_remote_bg, 112, 54);
    lv_obj_align(btn_remote_bg, LV_ALIGN_TOP_LEFT, 10, 156);
    lv_obj_set_style_shadow_width(btn_remote_bg, 0, 0);
    lv_obj_set_style_radius(btn_remote_bg, 22, 0);
    lv_obj_set_style_pad_hor(btn_remote_bg, 8, 0);
    lv_obj_clear_flag(btn_remote_bg, LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_set_ext_click_area(btn_remote_bg, 6);
    lv_obj_add_event_cb(btn_remote_bg, [](lv_event_t* e) {
        const lv_event_code_t code = lv_event_get_code(e);
        if (code == LV_EVENT_PRESSED) {
            s_remLongHandled = false;
        } else if (code == LV_EVENT_LONG_PRESSED) {
            s_remLongHandled = true;
            if (RemoteBg_GetState() == RemoteBgState::Off) {
                playToneI2S(850, 40, true);
                HaDialogRemotePad::show(RemoteBg_GetTarget());
            } else {
                playToneI2S(550, 60, true);
                RemoteBg_Stop();
                syncRemoteBgButton();
            }
        } else if (code == LV_EVENT_SHORT_CLICKED) {
            if (s_remLongHandled) return;
            const RemoteBgState st = RemoteBg_GetState();
            if (st == RemoteBgState::Off) {
                playToneI2S(900, 30, true);
                RemoteBg_Start();
            } else if (st == RemoteBgState::Active) {
                playToneI2S(650, 25, true);
                RemoteBg_Pause();
            } else {
                playToneI2S(900, 25, true);
                RemoteBg_Resume();
            }
            syncRemoteBgButton();
        }
    }, LV_EVENT_ALL, nullptr);
    lbl_remote_bg = lv_label_create(btn_remote_bg);
    lv_obj_set_width(lbl_remote_bg, 96);
    lv_label_set_long_mode(lbl_remote_bg, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_font(lbl_remote_bg, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_align(lbl_remote_bg, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_center(lbl_remote_bg);
    syncRemoteBgButton();

    btn_ptt = lv_btn_create(scr);
    lv_obj_set_size(btn_ptt, 180, 80); 
    lv_obj_align(btn_ptt, LV_ALIGN_BOTTOM_MID, -100, -20); 
    lv_obj_set_style_radius(btn_ptt, 20, 0); 
    lv_obj_set_style_bg_color(btn_ptt, lv_color_hex(0x4FA5D6), 0);
    lv_obj_clear_flag(btn_ptt, LV_OBJ_FLAG_GESTURE_BUBBLE); 
    lv_obj_add_event_cb(btn_ptt, btn_ptt_event_cb, LV_EVENT_ALL, NULL);
    lv_obj_t * lbl_ptt = lv_label_create(btn_ptt);
    lv_label_set_text(lbl_ptt, (String(LV_SYMBOL_MUTE " ") + tr(StrId::BabyPttReady)).c_str());
    lv_obj_set_style_text_font(lbl_ptt, &lv_font_montserrat_20, 0);
    lv_obj_center(lbl_ptt);
    // Gegensprechen gibt es nur mit der BabyCam als Tonquelle (Rueckkanal UDP).
    if (!AudioStreamLogic_SupportsPTT()) lv_obj_add_flag(btn_ptt, LV_OBJ_FLAG_HIDDEN);

    btn_mute = lv_btn_create(scr);
    lv_obj_set_size(btn_mute, 180, 80);
    lv_obj_align(btn_mute, LV_ALIGN_BOTTOM_MID, 100, -20); 
    lv_obj_set_style_radius(btn_mute, 20, 0); 
    lv_obj_set_style_shadow_width(btn_mute, 0, 0);
    lv_obj_clear_flag(btn_mute, LV_OBJ_FLAG_GESTURE_BUBBLE); 
    lv_obj_add_event_cb(btn_mute, btn_mute_event_cb, LV_EVENT_CLICKED, NULL);
    lbl_mute = lv_label_create(btn_mute);
    lv_label_set_text(lbl_mute, tr(StrId::LoadingDots));
    lv_obj_set_style_text_font(lbl_mute, &lv_font_montserrat_20, 0);
    lv_obj_center(lbl_mute);

    fs_black_overlay = lv_obj_create(scr);
    lv_obj_set_size(fs_black_overlay, 1280, 720);
    lv_obj_center(fs_black_overlay);
    lv_obj_set_style_bg_color(fs_black_overlay, lv_color_black(), 0);
    lv_obj_add_flag(fs_black_overlay, LV_OBJ_FLAG_HIDDEN); 
    
    // Der Tipper zum Verlassen darf nicht davon abhaengen, dass er zufaellig
    // im 1024x576 grossen Beruehrungsfeld des Fensterbetriebs landet: die
    // schwarze Flaeche liegt im Vollbild darueber und ist 1280x720 gross.
    // Ohne diesen Ausgang war das Vollbild eine Sackgasse, sobald der Tipper
    // ausserhalb dieses Bereichs kam.
    lv_obj_add_flag(fs_black_overlay, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_event_cb(fs_black_overlay, [](lv_event_t* e) {
        if (lv_event_get_code(e) != LV_EVENT_CLICKED) return;
        if (!vidFSMode) return;
        playToneI2S(800, 100, true);
        ViewBaby_ExitFS();
    }, LV_EVENT_CLICKED, NULL);

    lbl_cam_bat_fs = lv_label_create(fs_black_overlay);
    lv_obj_set_style_text_color(lbl_cam_bat_fs, lv_color_white(), 0);
    lv_obj_set_style_text_font(lbl_cam_bat_fs, &lv_font_montserrat_24, 0);
    lv_obj_align(lbl_cam_bat_fs, LV_ALIGN_TOP_RIGHT, -20, 20);

    ViewBabySettings_Create(scr);

    s_lastCamRemotePaused = BabyService_IsCameraRemotePaused();
    s_lastModeHasVideo    = BabyMode_HasVideo(BabyService_GetMode());

    // Bewusst nicht ViewBaby_SetStatus(): waehrend build() ist die Ansicht
    // noch nicht als aktueller Bildschirm eingetragen.
    syncModeControls();
    syncRemoteBgButton();
    if (s_lastCamRemotePaused)                       setStatusLabel(tr(StrId::BabyCamPaused));
    else if (BabyMode_HasVideo(BabyService_GetMode())) setStatusLabel(tr(StrId::VidConnecting));

    return scr;
}


void ViewBaby::update() {
    if (gui.getCurrentScreen() != SCREEN_BABY) return;

    const bool camRemotePaused = BabyService_IsCameraRemotePaused();
    const bool modeHasVideo    = BabyMode_HasVideo(BabyService_GetMode());

    // --- NEU: Brutaler Cut für den Vollbildmodus ---
    // Wenn FS aktiv ist, lassen wir das PPA und VideoOverlay die ganze Arbeit machen.
    // Kein LVGL-Label-Update, keine UI-Invalidation!
    if (vidFSMode) {
        if (camRemotePaused || !modeHasVideo) {
            ViewBaby_ExitFS();
        } else {
            ViewTopbar_SetHidden(true); // <--- Direkter Aufruf (LVGL fängt redundante Aufrufe intern ab)
            return; 
        }
    }

    // --- Ab hier läuft nur noch der Windowed-Mode ---
    if (fs_black_overlay != nullptr && !lv_obj_has_flag(fs_black_overlay, LV_OBJ_FLAG_HIDDEN)) {
        lv_obj_add_flag(fs_black_overlay, LV_OBJ_FLAG_HIDDEN);
        ViewTopbar_SetHidden(false); 
    }
    
    ViewTopbar_Update();

    if (showFps && isStreamActive && lbl_fps != nullptr) {
        lv_obj_clear_flag(lbl_fps, LV_OBJ_FLAG_HIDDEN);
        lv_label_set_text_fmt(lbl_fps, "FPS: %d", currentFps);
    } else if (lbl_fps != nullptr) {
        lv_obj_add_flag(lbl_fps, LV_OBJ_FLAG_HIDDEN);
    }

    if (lbl_cam_bat_main) {
        const CameraCapabilities caps = CameraProfiles_ActiveCaps();
        if (!caps.hasBattery || camBatteryPercent < 0) {
            lv_obj_add_flag(lbl_cam_bat_main, LV_OBJ_FLAG_HIDDEN);
        } else {
            lv_obj_clear_flag(lbl_cam_bat_main, LV_OBJ_FLAG_HIDDEN);
            lv_label_set_text_fmt(lbl_cam_bat_main, LV_SYMBOL_BATTERY_FULL " %d%%", camBatteryPercent);
        }
    }
    // lbl_cam_bat_fs updaten wir gar nicht mehr, das macht dein VideoOverlay!

    syncModeControls();
    syncRemoteBgButton();

    // Sicherheitsventil: Video wegen knappen Speichers pausiert. Einmal beim
    // Eintreten melden; das Fortsetzen meldet der Video-Task selbst
    // ("Verbinde...").
    static bool s_lastMemPaused = false;
    const bool memPaused = BabyService_IsVideoMemoryPaused();
    if (memPaused && !s_lastMemPaused) setStatusLabel(tr(StrId::BabyMemPaused));
    s_lastMemPaused = memPaused;

    // Remote-Pause auf der BabyCam-App (z.B. manuell am Handy pausiert).
    if (camRemotePaused && !s_lastCamRemotePaused) {
        if (cam_image_obj) lv_img_set_src(cam_image_obj, NULL);
        setStatusLabel(tr(StrId::BabyCamPaused));
    } else if (!camRemotePaused && s_lastCamRemotePaused && modeHasVideo) {
        setStatusLabel(tr(StrId::VidConnecting));
    }
    s_lastCamRemotePaused = camRemotePaused;

    // Modus-Wechsel nach Video-Aus (z.B. Handy in BabyCam-Startscreen zurueck):
    // eingefrorenes Bild loeschen und "Pausiert" zeigen.
    if (!modeHasVideo && s_lastModeHasVideo) {
        if (cam_image_obj) lv_img_set_src(cam_image_obj, NULL);
        setStatusLabel(tr(StrId::BabyPaused));
    }
    s_lastModeHasVideo = modeHasVideo;

    bool fastBlink = (millis() % 600 < 300);
    int curBtnState = babyAlarmActive ? (babyAlarmAcked ? 4 : 3) : (isBabyArmed ? 2 : 1);
    // Ruhe und Scharf folgen dem Farbschema; Alarm (rot blinkend) und
    // Quittiert (orange) bleiben bewusst in beiden Modi gleich.
    const UiColors& c = UiTheme::c();
    lv_color_t btnBg = c.surface2;
    lv_color_t btnText = c.text;
    String targetBtnText;

    switch(curBtnState) {
        case 1: targetBtnText = String(LV_SYMBOL_BELL " ") + tr(StrId::BabyAlarmOff); break;
        case 2: targetBtnText = String(LV_SYMBOL_BELL " ") + tr(StrId::BabyAlarmOn);
                btnBg = c.primary; btnText = c.onPrimary; break;
        case 3: targetBtnText = String(LV_SYMBOL_MUTE " ") + tr(StrId::BabyAlarmMute);
                btnBg = lv_color_hex(fastBlink ? 0xFF0000 : 0x660000); btnText = lv_color_white(); break;
        case 4: targetBtnText = String(LV_SYMBOL_REFRESH " ") + tr(StrId::BabyAlarmReset);
                btnBg = lv_color_hex(0xFF8800); btnText = lv_color_white(); break;
    }
    const uint32_t targetBtnColor = lv_color_to32(btnBg) & 0xFFFFFF;

    if (s_lastBtnStateForText != curBtnState && lbl_mute != nullptr) {
        lv_label_set_text(lbl_mute, targetBtnText.c_str());
        s_lastBtnStateForText = curBtnState;
    }
    if (s_lastBtnColor != targetBtnColor && btn_mute != nullptr) {
        lv_obj_set_style_bg_color(btn_mute, btnBg, 0);
        lv_obj_set_style_text_color(btn_mute, btnText, 0);
        s_lastBtnColor = targetBtnColor;
    }
    
    ViewBabySettings_Update();
}
