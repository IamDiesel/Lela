// ==============================================================================
// ViewQuickSettings - Schnelleinstellungen (Wischen nach unten)
// ==============================================================================
// Schwebende Karte auf der System-Ebene, auf jedem Bildschirm gleich:
//
//   Schnelleinstellungen
//   +---------------------------------------------+
//   | Helligkeit        [------o------]  [ 80 % ] |
//   | Lautstaerke       [----o--------]  [ 60 % ] [Ton]
//   | Mixer                         UI, Alarm, Baby > |
//   +---------------------------------------------+
//   (Mixer: UI / Alarm / Baby, je Regler + Stumm)
//   BABYPHONE  [ Aus | Ton | Video | Video+Ton ]
//                          [Bildschirm aus] [Ausschalten]
//
// Bausteine und Farben wie in den Einstellungen (SettingsUi, UiTheme). Tippen
// neben die Karte schliesst sie, Wischen nach oben ebenfalls (GuiManager).
// ==============================================================================

#include "DisplayOrientation.h"
#include "ViewQuickSettings.h"
#include "I18n.h"
#include "ViewPower.h"
#include "GuiManager.h"
#include "SharedData.h"
#include "BabyService.h"
#include "SettingsUi.h"
#include "UiTheme.h"
#include "DisplayBrightness.h"
#include "SlimprotoClient.h"
#include "LelaRemoteClient.h"
#include "RemoteBgService.h"
#include "HaDialogRemotePad.h"
#include <M5Unified.h>
#include <Preferences.h>

using namespace SettingsUi;

static lv_obj_t* quickOverlay   = nullptr;
static lv_obj_t* mixer_section  = nullptr;
static lv_obj_t* s_brightPill   = nullptr;
static lv_obj_t* s_qsSpkRowObj  = nullptr;
static lv_obj_t* s_qsSpkSubLbl  = nullptr;
static lv_obj_t* s_qsSpkStopBtn = nullptr;
static lv_obj_t* s_qsRemSubLbl   = nullptr;
static lv_obj_t* s_qsRemPauseBtn = nullptr;
static lv_obj_t* s_qsRemSw       = nullptr;

static const char* qsSpeakerStateText() {
    switch (Slimproto_GetState()) {
        case SlimState::Off:       return tr(StrId::Off);
        case SlimState::Searching: return tr(StrId::NetSpeakerSearching);
        case SlimState::Connected: return tr(StrId::Connected);
        case SlimState::Playing:   return tr(StrId::NetSpeakerPlaying);
        case SlimState::Paused:    return tr(StrId::NetSpeakerPaused);
        case SlimState::Preempted: return tr(StrId::NetSpeakerPreempted);
    }
    return tr(StrId::Off);
}

static void qsRefreshSpeakerRow() {
    if (!s_qsSpkSubLbl || !lv_obj_is_valid(s_qsSpkSubLbl)) return;
    lv_label_set_text(s_qsSpkSubLbl, qsSpeakerStateText());
    if (s_qsSpkStopBtn && lv_obj_is_valid(s_qsSpkStopBtn)) {
        const SlimState st = Slimproto_GetState();
        if (st == SlimState::Playing || st == SlimState::Paused) {
            lv_obj_clear_flag(s_qsSpkStopBtn, LV_OBJ_FLAG_HIDDEN);
        } else {
            lv_obj_add_flag(s_qsSpkStopBtn, LV_OBJ_FLAG_HIDDEN);
        }
    }
}

static void qsRefreshRemoteBgRow() {
    const RemoteBgState st = RemoteBg_GetState();
    if (s_qsRemSubLbl && lv_obj_is_valid(s_qsRemSubLbl)) {
        if (st == RemoteBgState::Off) {
            lv_label_set_text(s_qsRemSubLbl, "Aus · Tippen für Remote >");
        } else if (st == RemoteBgState::Active) {
            lv_label_set_text(s_qsRemSubLbl, (RemoteBg_TargetLabel() + " · Aktiv >").c_str());
        } else {
            lv_label_set_text(s_qsRemSubLbl, (RemoteBg_TargetLabel() + " · Pausiert >").c_str());
        }
    }
    if (s_qsRemPauseBtn && lv_obj_is_valid(s_qsRemPauseBtn)) {
        if (st == RemoteBgState::Off) {
            lv_obj_add_flag(s_qsRemPauseBtn, LV_OBJ_FLAG_HIDDEN);
        } else {
            lv_obj_clear_flag(s_qsRemPauseBtn, LV_OBJ_FLAG_HIDDEN);
            lv_obj_t* lbl = lv_obj_get_child(s_qsRemPauseBtn, 0);
            if (lbl) lv_label_set_text(lbl, (st == RemoteBgState::Paused) ? "Weiter" : "Pause");
        }
    }
    if (s_qsRemSw && lv_obj_is_valid(s_qsRemSw)) {
        if (st != RemoteBgState::Off) lv_obj_add_state(s_qsRemSw, LV_STATE_CHECKED);
        else                           lv_obj_clear_state(s_qsRemSw, LV_STATE_CHECKED);
    }
}

// Babyphone-Modus: ein Segment je Modus, Reihenfolge wie BabyMode.
static const int BABY_MODE_COUNT = 4;
static_assert((int)BabyMode::VideoAudio == BABY_MODE_COUNT - 1,
              "Segmentreihenfolge muss der Reihenfolge von BabyMode entsprechen");

// ------------------------------------------------------------------------------
// Lautstaerke-Zeilen (Master und Mixer)
// ------------------------------------------------------------------------------
// Je Zeile: Regler, Prozentfeld, Stummknopf. Die Kennung waehlt den Mixer-Kanal
// fuer den Probeton beim Loslassen (0 = Master).
struct VolumeRow {
    int*      vol;
    bool*     mute;
    int       id;
    lv_obj_t* pill;
};
static VolumeRow s_rows[5];

static void setPercent(lv_obj_t* pill, int v) { lv_label_set_text_fmt(pill, "%d %%", v); }

static void compactQsRow(lv_obj_t* r) {
    lv_obj_set_style_min_height(r, 62, 0);
    lv_obj_set_style_pad_top(r, 8, 0);
    lv_obj_set_style_pad_bottom(r, 8, 0);
}

static void volumeChanged(lv_event_t* e) {
    VolumeRow* r = (VolumeRow*)lv_event_get_user_data(e);
    *r->vol = lv_slider_get_value(lv_event_get_target(e));
    setPercent(r->pill, *r->vol);
}

// Probeton im eingestellten Pegel, dann speichern.
static void volumeReleased(lv_event_t* e) {
    const VolumeRow* r = (const VolumeRow*)lv_event_get_user_data(e);
    float vol = 0.0f;
    if      (r->id == 0 && !muteMaster)              vol = volMaster / 100.0f;
    else if (r->id == 1 && !muteMaster && !muteUI)    vol = (volMaster / 100.0f) * (volUI / 100.0f);
    else if (r->id == 2 && !muteMaster && !muteAlarm) vol = (volMaster / 100.0f) * (volAlarm / 100.0f);
    else if (r->id == 3 && !muteMaster && !muteBaby)  vol = (volMaster / 100.0f) * (volBaby / 100.0f);
    else if (r->id == 4 && !muteMaster && !muteMusic) vol = (volMaster / 100.0f) * (volMusic / 100.0f);
    const uint8_t chan = (r->id == 0) ? 0 : (uint8_t)(r->id - 1);
    if (vol > 0.01f && r->id <= 3) playBingI2S(chan);
    else if (vol > 0.01f)          playToneI2S(800, 30, true);
    SharedData::Save();
}

static void muteClicked(lv_event_t* e) {
    playToneI2S(800, 15, true);
    VolumeRow* r = (VolumeRow*)lv_event_get_user_data(e);
    *r->mute = !*r->mute;
    lv_obj_t* btn = lv_event_get_target(e);
    lv_label_set_text(lv_obj_get_child(btn, 0), *r->mute ? LV_SYMBOL_MUTE : LV_SYMBOL_VOLUME_MAX);
    setButtonKind(btn, *r->mute ? Btn::Danger : Btn::Tonal);
    SharedData::Save();
}

static void volumeRow(lv_obj_t* card, const char* label, int* vol, bool* mute, int maxVol, int id) {
    VolumeRow& vr = s_rows[id];
    vr = { vol, mute, id, nullptr };
    Row r = row(card, label);
    compactQsRow(r.obj);
    lv_obj_t* sl = addSlider(r, 0, maxVol, *vol, nullptr, &vr.pill);
    lv_obj_set_width(sl, 180);
    lv_obj_add_event_cb(sl, volumeChanged, LV_EVENT_VALUE_CHANGED, &vr);
    lv_obj_add_event_cb(sl, volumeReleased, LV_EVENT_RELEASED, &vr);
    setPercent(vr.pill, *vol);
    lv_obj_t* b = addButton(r.obj, *mute ? LV_SYMBOL_MUTE : LV_SYMBOL_VOLUME_MAX,
                            *mute ? Btn::Danger : Btn::Tonal, muteClicked, &vr);
    lv_obj_set_style_pad_left(b, 18, 0);
    lv_obj_set_style_pad_right(b, 18, 0);
}

// ------------------------------------------------------------------------------
// Uebrige Bedienung
// ------------------------------------------------------------------------------
static void brightnessChanged(lv_event_t* e) {
    DisplayBrightness_Set(lv_slider_get_value(lv_event_get_target(e)));
    setPercent(s_brightPill, brightnessPercent);
}

static void brightnessReleased(lv_event_t*) {
    playToneI2S(1000, 15, true);
    DisplayBrightness_Save();
}

static void mixerToggle(lv_event_t*) {
    playToneI2S(800, 15, true);
    if (lv_obj_has_flag(mixer_section, LV_OBJ_FLAG_HIDDEN)) lv_obj_clear_flag(mixer_section, LV_OBJ_FLAG_HIDDEN);
    else                                                    lv_obj_add_flag(mixer_section, LV_OBJ_FLAG_HIDDEN);
}

// Gilt sofort und auf jedem Bildschirm; Video ohne Ton laeuft im Hintergrund,
// bis das Overlay es anzeigt.
static void babyModeChanged(lv_event_t* e) {
    playToneI2S(800, 15, true);
    BabyService_SetMode((BabyMode)segmentedSelected(lv_event_get_target(e)));
}

// ------------------------------------------------------------------------------
// Oeffentliche Schnittstelle
// ------------------------------------------------------------------------------
bool ViewQuickSettings::isActive() {
    return quickOverlay != nullptr;
}

void ViewQuickSettings::hide() {
    if (quickOverlay != nullptr) {
        lv_obj_del_async(quickOverlay);
        quickOverlay = nullptr;
        mixer_section = nullptr;
        s_brightPill = nullptr;
        s_qsSpkRowObj = nullptr;
        s_qsSpkSubLbl = nullptr;
        s_qsSpkStopBtn = nullptr;
        s_qsRemSubLbl = nullptr;
        s_qsRemPauseBtn = nullptr;
        s_qsRemSw = nullptr;
    }
}

void ViewQuickSettings::toggle(GuiManager* guiManager) {
    if (quickOverlay != nullptr) {
        hide();
        return;
    }
    initStyles();
    const UiColors& c = UiTheme::c();

    // Vollflaechig und unsichtbar: Tippen neben die Karte schliesst sie.
    quickOverlay = lv_obj_create(lv_disp_get_layer_sys(NULL));
    lv_obj_remove_style_all(quickOverlay);
    lv_obj_set_size(quickOverlay, 1280, 720);
    lv_obj_clear_flag(quickOverlay, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_flag(quickOverlay, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_event_cb(quickOverlay, [](lv_event_t*) { ViewQuickSettings::hide(); }, LV_EVENT_CLICKED, nullptr);
    lv_obj_add_event_cb(quickOverlay, GuiManager::gestureEventWrapper, LV_EVENT_GESTURE, guiManager);

    // Karte. Undurchsichtig: Transparenz ueber einem laufenden Bild waere bei
    // jedem Bildwechsel teuer nachzuzeichnen.
    lv_obj_t* panel = lv_obj_create(quickOverlay);
    lv_obj_remove_style_all(panel);
    lv_obj_set_width(panel, 720);
    lv_obj_set_height(panel, LV_SIZE_CONTENT);
    lv_obj_set_style_max_height(panel, 690, 0);
    lv_obj_align(panel, LV_ALIGN_TOP_MID, 0, 16);
    lv_obj_set_style_bg_color(panel, c.side, 0);
    lv_obj_set_style_bg_opa(panel, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(panel, c.divider, 0);
    lv_obj_set_style_border_width(panel, 1, 0);
    lv_obj_set_style_radius(panel, 24, 0);
    lv_obj_set_style_pad_all(panel, 16, 0);
    lv_obj_set_style_pad_row(panel, 10, 0);
    lv_obj_set_flex_flow(panel, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_scroll_dir(panel, LV_DIR_VER);
    lv_obj_add_flag(panel, LV_OBJ_FLAG_CLICKABLE);       // Klicks nicht zum Overlay durchreichen
    lv_obj_add_flag(panel, LV_OBJ_FLAG_GESTURE_BUBBLE);  // Wischen nach oben schliesst

    lv_obj_t* title = lv_label_create(panel);
    lv_label_set_text(title, tr(StrId::QsTitle));
    lv_obj_set_style_text_font(title, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(title, c.text, 0);

    // Helligkeit und Lautstaerke
    lv_obj_t* card = section(panel, nullptr);
    Row r = row(card, tr(StrId::QsBrightness));
    compactQsRow(r.obj);
    lv_obj_t* sl = addSlider(r, DISPLAY_BRIGHTNESS_MIN_PERCENT, DISPLAY_BRIGHTNESS_MAX_PERCENT,
                             brightnessPercent, brightnessChanged, &s_brightPill);
    lv_obj_set_width(sl, 180);
    lv_obj_add_event_cb(sl, brightnessReleased, LV_EVENT_RELEASED, nullptr);
    setPercent(s_brightPill, brightnessPercent);

    r = row(card, tr(StrId::DispTurnLock));
    compactQsRow(r.obj);
    addSwitch(r, DisplayOrientation_IsLocked(), [](lv_event_t* e) {
        DisplayOrientation_SetLocked(lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED));
    });

    volumeRow(card, tr(StrId::QsVolume), &volMaster, &muteMaster, 100, 0);
    Row mr = linkRow(card, tr(StrId::QsMixer), nullptr, tr(StrId::QsMixerSub), mixerToggle);
    compactQsRow(mr.obj);

    // Mixer (eingeklappt)
    lv_obj_t* mixCard = section(panel, "MIXER");
    mixer_section = lv_obj_get_parent(mixCard);
    volumeRow(mixCard, tr(StrId::QsUi), &volUI, &muteUI, 100, 1);
    volumeRow(mixCard, tr(StrId::QsAlarm), &volAlarm, &muteAlarm, 100, 2);
    volumeRow(mixCard, tr(StrId::QsBaby), &volBaby, &muteBaby, 150, 3);
    volumeRow(mixCard, tr(StrId::QsMusic), &volMusic, &muteMusic, 100, 4);
    lv_obj_add_flag(mixer_section, LV_OBJ_FLAG_HIDDEN);

    // Dienste (WLAN-Lautsprecher + Hintergrund-Remote in einer gemeinsamen Karte)
    lv_obj_t* svcCard = section(panel, nullptr);
    Row sr = row(svcCard, tr(StrId::NetSpeaker), qsSpeakerStateText());
    compactQsRow(sr.obj);
    s_qsSpkRowObj = sr.obj;
    s_qsSpkSubLbl = sr.desc;
    s_qsSpkStopBtn = addButton(sr.obj, tr(StrId::Stop), Btn::Danger, [](lv_event_t*) {
        playToneI2S(600, 60, true);
        Slimproto_StopPlayback();
        qsRefreshSpeakerRow();
    });
    const SlimState spkSt = Slimproto_GetState();
    if (spkSt != SlimState::Playing && spkSt != SlimState::Paused) {
        lv_obj_add_flag(s_qsSpkStopBtn, LV_OBJ_FLAG_HIDDEN);
    }
    addSwitch(sr, Slimproto_IsEnabled(), [](lv_event_t* e) {
        playToneI2S(800, 40, true);
        const bool on = lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED);
        Slimproto_SetEnabled(on);
        if (s_qsSpkSubLbl && lv_obj_is_valid(s_qsSpkSubLbl)) {
            lv_label_set_text(s_qsSpkSubLbl, on ? tr(StrId::NetSpeakerSearching) : tr(StrId::Off));
        }
        if (!on && s_qsSpkStopBtn && lv_obj_is_valid(s_qsSpkStopBtn)) {
            lv_obj_add_flag(s_qsSpkStopBtn, LV_OBJ_FLAG_HIDDEN);
        }
    });

    Row rr = row(svcCard, "Hintergrund-Remote", "Aus · Tippen für Remote >");
    compactQsRow(rr.obj);
    lv_obj_add_flag(rr.obj, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_set_style_bg_color(rr.obj, c.surface2, LV_STATE_PRESSED);
    lv_obj_set_style_bg_opa(rr.obj, LV_OPA_COVER, LV_STATE_PRESSED);
    lv_obj_add_event_cb(rr.obj, [](lv_event_t* e) {
        if (lv_event_get_target(e) != lv_event_get_current_target(e)) return;
        playToneI2S(800, 40, true);
        ViewQuickSettings::hide();
        HaDialogRemotePad::show();
    }, LV_EVENT_CLICKED, nullptr);
    s_qsRemSubLbl = rr.desc;
    s_qsRemPauseBtn = addButton(rr.obj, "Pause", Btn::Tonal, [](lv_event_t*) {
        playToneI2S(800, 30, true);
        RemoteBg_TogglePause();
        qsRefreshRemoteBgRow();
    });
    s_qsRemSw = addSwitch(rr, RemoteBg_GetState() != RemoteBgState::Off, [](lv_event_t* e) {
        playToneI2S(800, 40, true);
        const bool on = lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED);
        if (on) {
            RemoteBg_Start();
            RemoteBg_Engine().freezeCursorMs(160);
        } else {
            RemoteBg_Stop();
        }
        qsRefreshRemoteBgRow();
    });
    qsRefreshRemoteBgRow();

    // Babyphone-Modus
    lv_obj_t* babyCard = section(panel, tr(StrId::QsBabyModeTitle));
    r = row(babyCard, tr(StrId::QsModeLabel));
    compactQsRow(r.obj);
    const char* babyModes[BABY_MODE_COUNT] = {
        tr(StrId::QsSegOff), LV_SYMBOL_AUDIO, LV_SYMBOL_VIDEO, LV_SYMBOL_VIDEO " " LV_SYMBOL_AUDIO,
    };
    segmented(r.obj, babyModes, BABY_MODE_COUNT, (uint8_t)BabyService_GetMode(), babyModeChanged);

    // Bildschirm aus / Ausschalten (gleichmaessig breit ausgerichtet)
    lv_obj_t* bar = buttonRow(panel);
    lv_obj_set_flex_align(bar, LV_FLEX_ALIGN_SPACE_BETWEEN, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_column(bar, 14, 0);

    auto styleFootBtn = [](lv_obj_t* b) {
        lv_obj_set_flex_grow(b, 1);
        lv_obj_set_height(b, 52);
        lv_obj_set_style_min_width(b, 0, 0);
        lv_obj_set_style_pad_left(b, 20, 0);
        lv_obj_set_style_pad_right(b, 20, 0);
        lv_obj_set_style_text_font(b, &lv_font_montserrat_20, 0);
    };

    lv_obj_t* bScr = addButton(bar, (String(LV_SYMBOL_EYE_CLOSE "  ") + tr(StrId::QsScreenOff)).c_str(), Btn::Tonal, ViewPower::btn_screen_off_event_cb, guiManager);
    styleFootBtn(bScr);

    lv_obj_t* bPwr = addButton(bar, (String(LV_SYMBOL_POWER "  ") + tr(StrId::QsPowerOff)).c_str(), Btn::Danger, ViewPower::btn_shutdown_event_cb);
    styleFootBtn(bPwr);
}
