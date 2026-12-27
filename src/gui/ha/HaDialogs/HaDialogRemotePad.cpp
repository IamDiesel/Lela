#include "DisplayOrientation.h"
#include "HaDialogRemotePad.h"
#include "LelaRemoteClient.h"
#include "AirMouseEngine.h"
#include "RemoteBgService.h"
#include "Tab5Keyboard.h"
#include "UiTheme.h"
#include "HaTheme.h"
#include "UIHelper.h"
#include "I18n.h"
#include "SharedData.h"
#include <M5Unified.h>
#include <Preferences.h>
#include <lvgl.h>
#include <math.h>

namespace {

static lv_obj_t*  s_overlay        = nullptr;
static lv_obj_t*  s_targetBar      = nullptr;
static lv_obj_t*  s_statusDot      = nullptr;
static lv_obj_t*  s_statusLbl      = nullptr;
static lv_obj_t*  s_viewTrackpad   = nullptr;
static lv_obj_t*  s_viewAir        = nullptr;
static lv_obj_t*  s_btnModePad     = nullptr;
static lv_obj_t*  s_btnModeAir     = nullptr;
static lv_obj_t*  s_btnDragHold    = nullptr;
static lv_obj_t*  s_kbBox          = nullptr;
static lv_obj_t*  s_taText         = nullptr;
static lv_obj_t*  s_kb             = nullptr;
static lv_obj_t*  s_cfgOverlay     = nullptr;
static lv_obj_t*  s_cfgKb          = nullptr;
static lv_obj_t*  s_cfgPanel       = nullptr;
static lv_obj_t*  s_cfgName        = nullptr;
static lv_obj_t*  s_cfgHost        = nullptr;
static lv_obj_t*  s_cfgPort        = nullptr;
static lv_obj_t*  s_cfgTok         = nullptr;
static lv_obj_t*  s_cfgOs          = nullptr;
static lv_obj_t*  s_cfgHa          = nullptr;
static lv_obj_t*  s_discBox        = nullptr;
static lv_obj_t*  s_lblAirHeadTitle = nullptr;
static lv_obj_t*  s_lblAirHeadSub   = nullptr;
static lv_obj_t*  s_btnAirQuickCal  = nullptr;
static lv_obj_t*  s_btnAirLeft      = nullptr;
static lv_obj_t*  s_discAirLeft     = nullptr;
static lv_obj_t*  s_lblAirLeftIcon  = nullptr;
static lv_obj_t*  s_lblAirLeftMain  = nullptr;
static lv_obj_t*  s_lblAirLeftSub   = nullptr;
static lv_obj_t*  s_btnAirDragLock  = nullptr;
static lv_obj_t*  s_discAirDrag     = nullptr;
static lv_obj_t*  s_lblAirDragIcon  = nullptr;
static lv_obj_t*  s_lblAirDragTitle = nullptr;
static lv_obj_t*  s_lblAirDragSub   = nullptr;
static lv_obj_t*  s_btnAirClutch    = nullptr;
static lv_obj_t*  s_discAirClutch   = nullptr;
static lv_obj_t*  s_lblAirClutchIcon= nullptr;
static lv_obj_t*  s_lblAirClutchTitle= nullptr;
static lv_obj_t*  s_lblAirClutchSub = nullptr;
static lv_obj_t*  s_airCrossDot     = nullptr;

// Air-Mouse Optionen-Sheet
static lv_obj_t*  s_airOptOverlay   = nullptr;
static lv_obj_t*  s_optModeBtn[2]   = { nullptr, nullptr };
static lv_obj_t*  s_optHorizBtn[2]  = { nullptr, nullptr };
static lv_obj_t*  s_optSensBtn[3]   = { nullptr, nullptr, nullptr };
static lv_obj_t*  s_optTapBtn[3]    = { nullptr, nullptr, nullptr };
static lv_obj_t*  s_optTapStrBtn[3] = { nullptr, nullptr, nullptr };
static lv_obj_t*  s_optTapCalBtn    = nullptr;
static lv_obj_t*  s_optInvBtn[2]    = { nullptr, nullptr };
static lv_obj_t*  s_optBgBtn[3]     = { nullptr, nullptr, nullptr };
static lv_obj_t*  s_optBgMuteBtn[2] = { nullptr, nullptr };
static lv_obj_t*  s_optCalSubLbl    = nullptr;

// Kalibrierungs-Assistent
static lv_obj_t*  s_calOverlay      = nullptr;
static lv_obj_t*  s_calStepPill[3]  = { nullptr, nullptr, nullptr };
static lv_obj_t*  s_calStepLbl[3]   = { nullptr, nullptr, nullptr };
static lv_obj_t*  s_calIconLbl      = nullptr;
static lv_obj_t*  s_calTitle        = nullptr;
static lv_obj_t*  s_calDesc         = nullptr;
static lv_obj_t*  s_calBar          = nullptr;
static lv_obj_t*  s_calSkipBtn      = nullptr;

// 3-Klopf-Kalibrierung ("Klopfen einlernen")
static lv_obj_t*  s_tapCalOverlay   = nullptr;
static lv_obj_t*  s_tapCalDot[3]    = { nullptr, nullptr, nullptr };
static lv_obj_t*  s_tapCalDotLbl[3] = { nullptr, nullptr, nullptr };
static lv_obj_t*  s_tapCalStatusLbl = nullptr;
static lv_obj_t*  s_tapCalDiagLbl   = nullptr;
static lv_obj_t*  s_tapCalBar       = nullptr;
static lv_timer_t* s_pollTimer      = nullptr;
static lv_timer_t* s_airTimer       = nullptr;

#define s_airEngine (RemoteBg_Engine())
static int      s_curTarget        = 0;
static bool     s_airMode          = false;
static bool     s_dragHeld         = false;
static bool     s_airHolding       = false;
static bool     s_airPaused        = false;
static bool     s_airClickDown     = false;
static bool     s_airHoldDragSent  = false;
static uint32_t s_airClickDownMs   = 0;
static uint32_t s_airDblClickDueMs = 0;
static int      s_airSendX         = 0;
static int      s_airSendY         = 0;
static int      s_airLastDotX      = 999;
static int      s_airLastDotY      = 999;
static uint32_t s_airLastSendMs    = 0;
static uint32_t s_lastBarSig       = 0xFFFFFFFFu;
static bool     s_targetBarDirty   = false;
static AirCalibStage s_prevCalStage = AirCalibStage::Idle;
static uint8_t       s_prevTapCalCount = 0;
static uint32_t      s_prevTapDiagSeq  = 0;
static uint32_t      s_tapCalStartSeq  = 0;

// Air-Mouse Scroll-Feld Zustand
static lv_point_t s_airScrollStartPt = {0, 0};
static lv_point_t s_airScrollLastPt  = {0, 0};
static int        s_airScrollAccY    = 0;
static uint32_t   s_airScrollDownMs  = 0;
static bool       s_airScrollMoved   = false;

// Trackpad-Zustand
static bool     s_padDown          = false;
static bool     s_padMoved         = false;
static uint32_t s_padDownMs        = 0;
static lv_point_t s_padStartPt     = {0, 0};
static lv_point_t s_padLastPt      = {0, 0};
static float    s_padAccX          = 0.0f;
static float    s_padAccY          = 0.0f;
static uint32_t s_padLastSendMs    = 0;

// Scrollbar-Zustand
static lv_point_t s_scrollLastPt   = {0, 0};
static int      s_scrollAccY       = 0;

static bool onHwRemoteKey(uint8_t mod, uint8_t hidKey, const char*) {
    if (!s_overlay || s_cfgOverlay || s_calOverlay || s_tapCalOverlay || s_airOptOverlay) return false;
    if (s_kbBox && !lv_obj_has_flag(s_kbBox, LV_OBJ_FLAG_HIDDEN)) return false;
    LelaRemote_SendHid((uint8_t)s_curTarget, mod, hidKey);
    return true;
}

static void releaseActiveDrags() {
    if (s_airHoldDragSent || s_dragHeld) {
        LelaRemote_SendClick((uint8_t)s_curTarget, 0, 2);
    }
    s_airClickDown = false;
    s_airHoldDragSent = false;
    s_dragHeld = false;
    s_airDblClickDueMs = 0;
}

static lv_obj_t* makeBentoCard(lv_obj_t* parent, int x, int y, int w, int h, uint8_t radius) {
    const UiColors& c = UiTheme::c();
    lv_obj_t* b = lv_btn_create(parent);
    lv_obj_set_size(b, w, h);
    lv_obj_set_pos(b, x, y);
    lv_obj_set_style_radius(b, radius, 0);
    lv_obj_set_style_shadow_width(b, 0, 0);
    lv_obj_set_style_border_width(b, 1, 0);
    lv_obj_set_style_border_color(b, c.divider, 0);
    lv_obj_set_style_bg_color(b, c.surface, 0);
    lv_obj_set_style_bg_color(b, c.surface2, LV_STATE_PRESSED);
    lv_obj_set_style_pad_all(b, 0, 0);
    return b;
}

static lv_obj_t* makeIconDisc(lv_obj_t* parent, int size, lv_color_t bg, const char* symbol,
                              lv_color_t fg, const lv_font_t* font, lv_obj_t** outLbl = nullptr) {
    lv_obj_t* d = lv_obj_create(parent);
    lv_obj_set_size(d, size, size);
    lv_obj_set_style_radius(d, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(d, bg, 0);
    lv_obj_set_style_bg_opa(d, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(d, 0, 0);
    lv_obj_set_style_pad_all(d, 0, 0);
    lv_obj_clear_flag(d, LV_OBJ_FLAG_CLICKABLE | LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* l = lv_label_create(d);
    lv_label_set_text(l, symbol);
    if (font) lv_obj_set_style_text_font(l, font, 0);
    lv_obj_set_style_text_color(l, fg, 0);
    lv_obj_center(l);
    if (outLbl) *outLbl = l;
    return d;
}

static void refreshAirOptionsUi() {
    if (!s_airOptOverlay || !lv_obj_is_valid(s_airOptOverlay)) return;
    const UiColors& c = UiTheme::c();
    auto styleSeg = [&](lv_obj_t* btn, bool sel) {
        if (!btn || !lv_obj_is_valid(btn)) return;
        lv_obj_set_style_bg_color(btn, sel ? c.primary : c.surface2, 0);
        lv_obj_t* l = lv_obj_get_child(btn, 0);
        if (l) lv_obj_set_style_text_color(l, sel ? c.onPrimary : c.text, 0);
    };
    const bool freeM = s_airEngine.getFreeMode();
    styleSeg(s_optModeBtn[0], freeM);
    styleSeg(s_optModeBtn[1], !freeM);

    const bool rollM = (s_airEngine.getHorizMode() == AirHorizMode::Roll);
    styleSeg(s_optHorizBtn[0], !rollM);
    styleSeg(s_optHorizBtn[1], rollM);

    const uint8_t sens = s_airEngine.getSensLevel();
    for (int i = 0; i < 3; i++) styleSeg(s_optSensBtn[i], (int)sens == i);

    const uint8_t tap = (uint8_t)s_airEngine.getTapMode();
    for (int i = 0; i < 3; i++) styleSeg(s_optTapBtn[i], (int)tap == i);

    const uint8_t tapStr = (uint8_t)s_airEngine.getTapStrength();
    const bool tapOn = (tap != (uint8_t)AirTapMode::Off);
    for (int i = 0; i < 3; i++) {
        styleSeg(s_optTapStrBtn[i], (int)tapStr == i);
        if (s_optTapStrBtn[i] && lv_obj_is_valid(s_optTapStrBtn[i])) {
            if (tapOn) lv_obj_clear_state(s_optTapStrBtn[i], LV_STATE_DISABLED);
            else       lv_obj_add_state(s_optTapStrBtn[i], LV_STATE_DISABLED);
            lv_obj_set_style_opa(s_optTapStrBtn[i], tapOn ? LV_OPA_COVER : LV_OPA_40, 0);
        }
    }
    if (s_optTapCalBtn && lv_obj_is_valid(s_optTapCalBtn)) {
        const bool tapCal = s_airEngine.isTapCalibrated();
        lv_obj_set_style_bg_color(s_optTapCalBtn, tapCal ? c.okBg : c.surface2, 0);
        lv_obj_t* l = lv_obj_get_child(s_optTapCalBtn, 0);
        if (l) {
            lv_label_set_text(l, tapCal ? (LV_SYMBOL_OK " Eingel.") : "Einlernen");
            lv_obj_set_style_text_color(l, tapCal ? c.ok : c.text, 0);
        }
        if (M5.Imu.isEnabled()) lv_obj_clear_state(s_optTapCalBtn, LV_STATE_DISABLED);
        else                    lv_obj_add_state(s_optTapCalBtn, LV_STATE_DISABLED);
    }

    const bool inv = s_airEngine.getInvertY();
    styleSeg(s_optInvBtn[0], !inv);
    styleSeg(s_optInvBtn[1], inv);

    const RemoteBgState bgSt = RemoteBg_GetState();
    styleSeg(s_optBgBtn[0], bgSt == RemoteBgState::Off);
    styleSeg(s_optBgBtn[1], bgSt == RemoteBgState::Paused);
    styleSeg(s_optBgBtn[2], bgSt == RemoteBgState::Active);

    const bool bgMute = RemoteBg_GetSilentTap();
    styleSeg(s_optBgMuteBtn[0], bgMute);
    styleSeg(s_optBgMuteBtn[1], !bgMute);

    if (s_optCalSubLbl && lv_obj_is_valid(s_optCalSubLbl)) {
        if (!M5.Imu.isEnabled()) {
            lv_label_set_text(s_optCalSubLbl, "Kein Lagesensor erkannt");
            lv_obj_set_style_text_color(s_optCalSubLbl, c.danger, 0);
        } else if (s_airEngine.isCalibrated()) {
            if (s_airEngine.isTapCalibrated()) {
                lv_label_set_text_fmt(s_optCalSubLbl, "Kalibriert · %.1f °/s · Klopfen %.2f g",
                                      s_airEngine.getNoiseFloor(), s_airEngine.getTapEffectiveThresh());
            } else {
                lv_label_set_text_fmt(s_optCalSubLbl, "Kalibriert · Rauschen %.1f °/s", s_airEngine.getNoiseFloor());
            }
            lv_obj_set_style_text_color(s_optCalSubLbl, c.ok, 0);
        } else {
            if (s_airEngine.isTapCalibrated()) {
                lv_label_set_text_fmt(s_optCalSubLbl, "Sensor offen · Klopfen %.2f g", s_airEngine.getTapEffectiveThresh());
            } else {
                lv_label_set_text(s_optCalSubLbl, "Noch nicht kalibriert");
            }
            lv_obj_set_style_text_color(s_optCalSubLbl, c.warn, 0);
        }
    }
}

static void closeAirOptionsDialog() {
    if (s_airOptOverlay && lv_obj_is_valid(s_airOptOverlay)) {
        lv_obj_del_async(s_airOptOverlay);
    }
    s_airOptOverlay = nullptr;
    s_optModeBtn[0] = s_optModeBtn[1] = nullptr;
    s_optHorizBtn[0] = s_optHorizBtn[1] = nullptr;
    s_optSensBtn[0] = s_optSensBtn[1] = s_optSensBtn[2] = nullptr;
    s_optTapBtn[0]  = s_optTapBtn[1]  = s_optTapBtn[2]  = nullptr;
    s_optTapStrBtn[0] = s_optTapStrBtn[1] = s_optTapStrBtn[2] = nullptr;
    s_optTapCalBtn  = nullptr;
    s_optInvBtn[0]  = s_optInvBtn[1]  = nullptr;
    s_optBgBtn[0]   = s_optBgBtn[1]   = s_optBgBtn[2] = nullptr;
    s_optBgMuteBtn[0] = s_optBgMuteBtn[1] = nullptr;
    s_optCalSubLbl  = nullptr;
}

static void updateAirUiButtons() {
    static const char* SENS_SHORT[3] = { "Langsam", "Mittel", "Schnell" };
    const uint8_t sens = s_airEngine.getSensLevel();
    const bool invY = s_airEngine.getInvertY();
    const bool freeM = s_airEngine.getFreeMode();
    const AirTapMode tapM = s_airEngine.getTapMode();
    const bool cal = s_airEngine.isCalibrated();
    const bool imuOk = M5.Imu.isEnabled();
    const UiColors& c = UiTheme::c();

    // 1) Ruhiger Status-Header
    if (s_lblAirHeadTitle && lv_obj_is_valid(s_lblAirHeadTitle)) {
        if (!imuOk) {
            lv_label_set_text(s_lblAirHeadTitle, tr(StrId::HaRemoteAirNoImu));
        } else if (freeM) {
            lv_label_set_text(s_lblAirHeadTitle, s_airPaused ? "Air-Mouse pausiert" : "Air-Mouse aktiv");
        } else {
            lv_label_set_text(s_lblAirHeadTitle, s_airHolding ? "Air-Mouse aktiv" : "Zum Steuern Taste halten");
        }
    }
    if (s_lblAirHeadSub && lv_obj_is_valid(s_lblAirHeadSub)) {
        String sub = cal ? "Kalibriert" : "Noch nicht kalibriert";
        sub += " · ";
        sub += SENS_SHORT[sens % 3];
        sub += " · ";
        sub += (s_airEngine.getHorizMode() == AirHorizMode::Roll) ? "Kippen" : "Schwenken";
        sub += " · ";
        sub += freeM ? "Freihand" : "Halten";
        if (tapM == AirTapMode::DoubleTap)      sub += " · Klopf 2x";
        else if (tapM == AirTapMode::SingleTap) sub += " · Klopf 1x";
        if (invY) sub += " · Y umg.";
        lv_label_set_text(s_lblAirHeadSub, sub.c_str());
    }
    if (s_btnAirQuickCal && lv_obj_is_valid(s_btnAirQuickCal)) {
        if (imuOk && !cal) lv_obj_clear_flag(s_btnAirQuickCal, LV_OBJ_FLAG_HIDDEN);
        else               lv_obj_add_flag(s_btnAirQuickCal, LV_OBJ_FLAG_HIDDEN);
    }

    // 2) Linksklick Hero-Karte
    if (s_btnAirLeft && lv_obj_is_valid(s_btnAirLeft)) {
        const lv_color_t tintBg = lv_color_mix(c.primary, c.surface, 26);
        const lv_color_t tintBd = lv_color_mix(c.primary, c.divider, 90);
        lv_obj_set_style_bg_color(s_btnAirLeft, s_airHoldDragSent ? c.warnBg : tintBg, 0);
        lv_obj_set_style_border_color(s_btnAirLeft, s_airHoldDragSent ? c.warn : tintBd, 0);
        if (s_discAirLeft && lv_obj_is_valid(s_discAirLeft)) {
            lv_obj_set_style_bg_color(s_discAirLeft,
                s_airHoldDragSent ? c.warn : lv_color_mix(c.primary, c.surface, 60), 0);
        }
        if (s_lblAirLeftIcon && lv_obj_is_valid(s_lblAirLeftIcon)) {
            lv_obj_set_style_text_color(s_lblAirLeftIcon, s_airHoldDragSent ? c.onPrimary : c.primary, 0);
            lv_label_set_text(s_lblAirLeftIcon, s_airHoldDragSent ? LV_SYMBOL_SHUFFLE : LV_SYMBOL_OK);
        }
        if (s_lblAirLeftMain && lv_obj_is_valid(s_lblAirLeftMain)) {
            lv_label_set_text(s_lblAirLeftMain, s_airHoldDragSent ? "Drag aktiv" : "Linksklick");
            lv_obj_set_style_text_color(s_lblAirLeftMain, s_airHoldDragSent ? c.warn : c.text, 0);
        }
        if (s_lblAirLeftSub && lv_obj_is_valid(s_lblAirLeftSub)) {
            lv_label_set_text(s_lblAirLeftSub, s_airHoldDragSent
                ? "Schwenken zum Ziehen  ·  Loslassen zum Ablegen"
                : "Tippen für Klick  ·  Halten für Drag & Drop");
        }
    }

    // 3) Drag-Einrasten Karte
    if (s_btnAirDragLock && lv_obj_is_valid(s_btnAirDragLock)) {
        lv_obj_set_style_bg_color(s_btnAirDragLock, s_dragHeld ? c.warnBg : c.surface, 0);
        lv_obj_set_style_border_color(s_btnAirDragLock, s_dragHeld ? c.warn : c.divider, 0);
        if (s_discAirDrag && lv_obj_is_valid(s_discAirDrag)) {
            lv_obj_set_style_bg_color(s_discAirDrag, s_dragHeld ? c.warn : c.surface2, 0);
        }
        if (s_lblAirDragIcon && lv_obj_is_valid(s_lblAirDragIcon)) {
            lv_obj_set_style_text_color(s_lblAirDragIcon, s_dragHeld ? c.onPrimary : c.text, 0);
        }
        if (s_lblAirDragTitle && lv_obj_is_valid(s_lblAirDragTitle)) {
            lv_label_set_text(s_lblAirDragTitle, s_dragHeld ? "Drag aktiv" : "Drag halten");
            lv_obj_set_style_text_color(s_lblAirDragTitle, s_dragHeld ? c.warn : c.text, 0);
        }
        if (s_lblAirDragSub && lv_obj_is_valid(s_lblAirDragSub)) {
            lv_label_set_text(s_lblAirDragSub, s_dragHeld ? "Tippen zum Lösen" : "Einrasten");
        }
    }

    // 4) Zeiger-Clutch Karte
    if (s_btnAirClutch && lv_obj_is_valid(s_btnAirClutch)) {
        if (freeM) {
            lv_obj_set_style_bg_color(s_btnAirClutch, s_airPaused ? c.warnBg : c.okBg, 0);
            lv_obj_set_style_border_color(s_btnAirClutch, s_airPaused ? c.warn : c.ok, 0);
            if (s_discAirClutch && lv_obj_is_valid(s_discAirClutch)) {
                lv_obj_set_style_bg_color(s_discAirClutch, s_airPaused ? c.warn : c.ok, 0);
            }
            if (s_lblAirClutchIcon && lv_obj_is_valid(s_lblAirClutchIcon)) {
                lv_label_set_text(s_lblAirClutchIcon, s_airPaused ? LV_SYMBOL_PLAY : LV_SYMBOL_PAUSE);
                lv_obj_set_style_text_color(s_lblAirClutchIcon, c.onPrimary, 0);
            }
            if (s_lblAirClutchTitle && lv_obj_is_valid(s_lblAirClutchTitle)) {
                lv_label_set_text(s_lblAirClutchTitle, s_airPaused ? "Pausiert" : "Zeiger aktiv");
                lv_obj_set_style_text_color(s_lblAirClutchTitle, s_airPaused ? c.warn : c.ok, 0);
            }
            if (s_lblAirClutchSub && lv_obj_is_valid(s_lblAirClutchSub)) {
                lv_label_set_text(s_lblAirClutchSub, s_airPaused ? "Tippen = Weiter" : "Tippen = Pause");
            }
        } else {
            lv_obj_set_style_bg_color(s_btnAirClutch, s_airHolding ? c.primary : c.surface, 0);
            lv_obj_set_style_border_color(s_btnAirClutch, s_airHolding ? c.primary : c.divider, 0);
            if (s_discAirClutch && lv_obj_is_valid(s_discAirClutch)) {
                lv_obj_set_style_bg_color(s_discAirClutch, s_airHolding ? c.onPrimary : c.surface2, 0);
            }
            if (s_lblAirClutchIcon && lv_obj_is_valid(s_lblAirClutchIcon)) {
                lv_label_set_text(s_lblAirClutchIcon, LV_SYMBOL_GPS);
                lv_obj_set_style_text_color(s_lblAirClutchIcon, s_airHolding ? c.primary : c.text, 0);
            }
            if (s_lblAirClutchTitle && lv_obj_is_valid(s_lblAirClutchTitle)) {
                lv_label_set_text(s_lblAirClutchTitle, s_airHolding ? "Steuert" : "Steuern");
                lv_obj_set_style_text_color(s_lblAirClutchTitle, s_airHolding ? c.onPrimary : c.text, 0);
            }
            if (s_lblAirClutchSub && lv_obj_is_valid(s_lblAirClutchSub)) {
                lv_label_set_text(s_lblAirClutchSub, "Gedrückt halten");
                lv_obj_set_style_text_color(s_lblAirClutchSub, s_airHolding ? c.onPrimary : c.muted, 0);
            }
        }
    }

    if (s_btnDragHold && lv_obj_is_valid(s_btnDragHold)) {
        lv_obj_set_style_bg_color(s_btnDragHold, s_dragHeld ? c.accent : HaTheme::control(), 0);
        lv_obj_set_style_text_color(s_btnDragHold, s_dragHeld ? c.onPrimary : c.text, 0);
    }
    refreshAirOptionsUi();
}

static void closeAirCalibDialog() {
    if (s_calOverlay && lv_obj_is_valid(s_calOverlay)) {
        lv_obj_del_async(s_calOverlay);
    }
    s_calOverlay = nullptr;
    s_calStepPill[0] = s_calStepPill[1] = s_calStepPill[2] = nullptr;
    s_calStepLbl[0]  = s_calStepLbl[1]  = s_calStepLbl[2]  = nullptr;
    s_calIconLbl = nullptr;
    s_calTitle = nullptr;
    s_calDesc = nullptr;
    s_calBar = nullptr;
    s_calSkipBtn = nullptr;
    s_prevCalStage = AirCalibStage::Idle;
}

static void updateCalibUi(AirCalibStage st, uint8_t pct, bool disturbed) {
    if (!s_calOverlay || !lv_obj_is_valid(s_calOverlay)) return;
    const UiColors& c = UiTheme::c();
    const int activeStep = (st == AirCalibStage::StillBias) ? 0 : ((st == AirCalibStage::PanRight) ? 1 : 2);
    for (int i = 0; i < 3; i++) {
        if (!s_calStepPill[i] || !lv_obj_is_valid(s_calStepPill[i])) continue;
        if (i < activeStep) {
            lv_obj_set_style_bg_color(s_calStepPill[i], c.okBg, 0);
            if (s_calStepLbl[i]) lv_obj_set_style_text_color(s_calStepLbl[i], c.ok, 0);
        } else if (i == activeStep) {
            lv_obj_set_style_bg_color(s_calStepPill[i], c.primary, 0);
            if (s_calStepLbl[i]) lv_obj_set_style_text_color(s_calStepLbl[i], c.onPrimary, 0);
        } else {
            lv_obj_set_style_bg_color(s_calStepPill[i], c.surface2, 0);
            if (s_calStepLbl[i]) lv_obj_set_style_text_color(s_calStepLbl[i], c.muted, 0);
        }
    }
    if (s_calIconLbl && lv_obj_is_valid(s_calIconLbl)) {
        if (activeStep == 0)      lv_label_set_text(s_calIconLbl, LV_SYMBOL_GPS);
        else if (activeStep == 1) lv_label_set_text(s_calIconLbl, LV_SYMBOL_RIGHT);
        else                      lv_label_set_text(s_calIconLbl, LV_SYMBOL_UP);
    }
    if (s_calTitle && lv_obj_is_valid(s_calTitle)) {
        if (activeStep == 0)      lv_label_set_text(s_calTitle, "Nullpunkt & Rauschboden");
        else if (activeStep == 1) {
            lv_label_set_text(s_calTitle, (s_airEngine.getHorizMode() == AirHorizMode::Roll)
                ? "Nach rechts kippen" : "Schwenk nach rechts");
        }
        else                      lv_label_set_text(s_calTitle, "Nach oben kippen");
    }
    if (s_calDesc && lv_obj_is_valid(s_calDesc)) {
        if (activeStep == 0) {
            lv_label_set_text(s_calDesc, disturbed
                ? "Bewegung erkannt – Tab5 bitte im Querformat ca. 1,2 s ganz ruhig halten."
                : "Tab5 im gewohnten Querformat ca. 1,2 s ruhig halten, um Drift und Handzittern zu messen.");
            lv_obj_set_style_text_color(s_calDesc, disturbed ? c.warn : c.muted, 0);
        } else if (activeStep == 1) {
            lv_label_set_text(s_calDesc, (s_airEngine.getHorizMode() == AirHorizMode::Roll)
                ? "Tab5 für Links/Rechts um ca. 15° nach rechts kippen (wie ein Lenkrad)."
                : "Tab5 ruhig ca. 15° nach rechts schwenken (wie ein Zeiger nach rechts).");
            lv_obj_set_style_text_color(s_calDesc, c.muted, 0);
        } else {
            lv_label_set_text(s_calDesc, "Tab5 ruhig ca. 15° nach oben kippen (Oberkante anheben).");
            lv_obj_set_style_text_color(s_calDesc, c.muted, 0);
        }
    }
    if (s_calBar && lv_obj_is_valid(s_calBar)) {
        lv_bar_set_value(s_calBar, pct, LV_ANIM_OFF);
    }
    if (s_calSkipBtn && lv_obj_is_valid(s_calSkipBtn)) {
        if (st == AirCalibStage::PanRight || st == AirCalibStage::TiltUp) {
            lv_obj_clear_flag(s_calSkipBtn, LV_OBJ_FLAG_HIDDEN);
        } else {
            lv_obj_add_flag(s_calSkipBtn, LV_OBJ_FLAG_HIDDEN);
        }
    }
}

static lv_obj_t* makeActionBtn(lv_obj_t* parent, const char* text, const lv_font_t* font,
                               uint32_t bgHex, lv_event_cb_t cb, void* user = nullptr);

static void openAirCalibDialog() {
    if (!s_overlay || s_calOverlay || !M5.Imu.isEnabled()) return;
    closeAirOptionsDialog();
    s_airHolding = false;
    s_airEngine.endHold();
    s_prevCalStage = AirCalibStage::StillBias;
    s_airEngine.startCalibration();

    const UiColors& c = UiTheme::c();
    s_calOverlay = lv_obj_create(s_overlay);
    lv_obj_set_size(s_calOverlay, 1280, 720);
    lv_obj_set_style_bg_color(s_calOverlay, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(s_calOverlay, LV_OPA_80, 0);
    lv_obj_set_style_border_width(s_calOverlay, 0, 0);
    lv_obj_clear_flag(s_calOverlay, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* card = lv_obj_create(s_calOverlay);
    lv_obj_set_size(card, 620, 410);
    lv_obj_center(card);
    lv_obj_set_style_bg_color(card, c.side, 0);
    lv_obj_set_style_bg_opa(card, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(card, c.divider, 0);
    lv_obj_set_style_border_width(card, 1, 0);
    lv_obj_set_style_radius(card, 24, 0);
    lv_obj_set_style_pad_all(card, 24, 0);
    lv_obj_clear_flag(card, LV_OBJ_FLAG_SCROLLABLE);

    // 3-Schritt-Pills oben
    static const char* STEP_NAMES[3] = { "1 · Nullpunkt", "2 · Rechts", "3 · Oben" };
    for (int i = 0; i < 3; i++) {
        s_calStepPill[i] = lv_obj_create(card);
        lv_obj_set_size(s_calStepPill[i], 180, 34);
        lv_obj_set_pos(s_calStepPill[i], i * 196, 0);
        lv_obj_set_style_radius(s_calStepPill[i], LV_RADIUS_CIRCLE, 0);
        lv_obj_set_style_border_width(s_calStepPill[i], 0, 0);
        lv_obj_clear_flag(s_calStepPill[i], LV_OBJ_FLAG_CLICKABLE | LV_OBJ_FLAG_SCROLLABLE);
        s_calStepLbl[i] = lv_label_create(s_calStepPill[i]);
        lv_label_set_text(s_calStepLbl[i], STEP_NAMES[i]);
        lv_obj_set_style_text_font(s_calStepLbl[i], &lv_font_montserrat_14, 0);
        lv_obj_center(s_calStepLbl[i]);
    }

    lv_obj_t* iconDisc = makeIconDisc(card, 68, lv_color_mix(c.primary, c.surface, 50),
                                      LV_SYMBOL_GPS, c.primary, &lv_font_montserrat_24, &s_calIconLbl);
    lv_obj_align(iconDisc, LV_ALIGN_TOP_MID, 0, 56);

    s_calTitle = UIHelper::createLabel(card, "Nullpunkt & Rauschboden", &lv_font_montserrat_24, LV_ALIGN_TOP_MID, 0, 142);
    lv_obj_set_style_text_color(s_calTitle, c.text, 0);

    s_calDesc = UIHelper::createLabel(card, "", &lv_font_montserrat_16, LV_ALIGN_TOP_MID, 0, 182);
    lv_obj_set_width(s_calDesc, 560);
    lv_obj_set_style_text_align(s_calDesc, LV_TEXT_ALIGN_CENTER, 0);
    lv_label_set_long_mode(s_calDesc, LV_LABEL_LONG_WRAP);
    lv_obj_set_style_text_color(s_calDesc, c.muted, 0);

    s_calBar = lv_bar_create(card);
    lv_obj_set_size(s_calBar, 540, 12);
    lv_obj_align(s_calBar, LV_ALIGN_TOP_MID, 0, 256);
    lv_bar_set_range(s_calBar, 0, 100);
    lv_bar_set_value(s_calBar, 0, LV_ANIM_OFF);
    lv_obj_set_style_bg_color(s_calBar, c.surface2, LV_PART_MAIN);
    lv_obj_set_style_bg_color(s_calBar, c.primary, LV_PART_INDICATOR);
    lv_obj_set_style_radius(s_calBar, 6, LV_PART_MAIN);
    lv_obj_set_style_radius(s_calBar, 6, LV_PART_INDICATOR);

    lv_obj_t* bCancel = makeActionBtn(card, tr(StrId::Cancel), &lv_font_montserrat_16, 0, [](lv_event_t*) {
        playToneI2S(600, 30, true);
        s_airEngine.cancelCalibration();
        closeAirCalibDialog();
    });
    lv_obj_set_size(bCancel, 150, 46);
    lv_obj_set_style_bg_color(bCancel, c.surface2, 0);
    lv_obj_set_style_text_color(bCancel, c.text, 0);
    lv_obj_set_style_radius(bCancel, LV_RADIUS_CIRCLE, 0);
    lv_obj_align(bCancel, LV_ALIGN_BOTTOM_RIGHT, 0, 0);

    s_calSkipBtn = makeActionBtn(card, "Nur Nullpunkt", &lv_font_montserrat_16, 0, [](lv_event_t*) {
        playToneI2S(1050, 40, true);
        s_airEngine.finishBiasOnly();
        s_airEngine.cancelCalibration();
        closeAirCalibDialog();
        updateAirUiButtons();
    });
    lv_obj_set_size(s_calSkipBtn, 190, 46);
    lv_obj_set_style_bg_color(s_calSkipBtn, c.surface2, 0);
    lv_obj_set_style_text_color(s_calSkipBtn, c.text, 0);
    lv_obj_set_style_radius(s_calSkipBtn, LV_RADIUS_CIRCLE, 0);
    lv_obj_align(s_calSkipBtn, LV_ALIGN_BOTTOM_LEFT, 0, 0);
    lv_obj_add_flag(s_calSkipBtn, LV_OBJ_FLAG_HIDDEN);

    updateCalibUi(AirCalibStage::StillBias, 0, false);
}

static void closeTapCalibDialog() {
    if (s_tapCalOverlay && lv_obj_is_valid(s_tapCalOverlay)) {
        lv_obj_del_async(s_tapCalOverlay);
    }
    s_tapCalOverlay   = nullptr;
    s_tapCalDot[0]    = s_tapCalDot[1] = s_tapCalDot[2] = nullptr;
    s_tapCalDotLbl[0] = s_tapCalDotLbl[1] = s_tapCalDotLbl[2] = nullptr;
    s_tapCalStatusLbl = nullptr;
    s_tapCalDiagLbl   = nullptr;
    s_tapCalBar       = nullptr;
}

static void updateTapCalibUi() {
    if (!s_tapCalOverlay || !lv_obj_is_valid(s_tapCalOverlay)) return;
    const UiColors& c = UiTheme::c();
    const uint8_t cnt = s_airEngine.tapCalibCount();
    for (int i = 0; i < 3; i++) {
        if (!s_tapCalDot[i] || !lv_obj_is_valid(s_tapCalDot[i])) continue;
        const bool done = (i < (int)cnt);
        const bool next = (i == (int)cnt);
        lv_obj_set_style_bg_color(s_tapCalDot[i], done ? c.okBg : (next ? c.primary : c.surface2), 0);
        if (s_tapCalDotLbl[i] && lv_obj_is_valid(s_tapCalDotLbl[i])) {
            lv_label_set_text_fmt(s_tapCalDotLbl[i], done ? LV_SYMBOL_OK : "%d", i + 1);
            lv_obj_set_style_text_color(s_tapCalDotLbl[i], done ? c.ok : (next ? c.onPrimary : c.muted), 0);
        }
    }
    if (s_tapCalBar && lv_obj_is_valid(s_tapCalBar)) {
        lv_bar_set_value(s_tapCalBar, (int32_t)cnt * 100 / 3, LV_ANIM_OFF);
    }
    if (s_tapCalStatusLbl && lv_obj_is_valid(s_tapCalStatusLbl)) {
        lv_label_set_text_fmt(s_tapCalStatusLbl, "%u / 3 Klopfer erfasst", (unsigned)cnt);
    }
    if (s_tapCalDiagLbl && lv_obj_is_valid(s_tapCalDiagLbl)) {
        const AirTapDiag d = s_airEngine.getLastTapDiag();
        if (d.seq == s_tapCalStartSeq) {
            lv_label_set_text(s_tapCalDiagLbl, "Bereit – bitte 3× deutlich auf den Akku klopfen");
            lv_obj_set_style_text_color(s_tapCalDiagLbl, c.muted, 0);
        } else if (d.passed) {
            lv_label_set_text_fmt(s_tapCalDiagLbl, "Erkannt: %.2f g (preW %.0f°/s, gd %.3f)",
                                  d.peakSh, d.preWMed, d.gdCross);
            lv_obj_set_style_text_color(s_tapCalDiagLbl, c.ok, 0);
        } else {
            lv_label_set_text_fmt(s_tapCalDiagLbl, "Ignoriert (%s, %.2f g) – Tab5 ruhig halten",
                                  d.reason, d.peakSh);
            lv_obj_set_style_text_color(s_tapCalDiagLbl, c.warn, 0);
        }
    }
}

static void openTapCalibDialog() {
    if (!s_overlay || s_tapCalOverlay || !M5.Imu.isEnabled()) return;
    s_prevTapCalCount = 0;
    s_prevTapDiagSeq  = s_airEngine.getLastTapDiag().seq;
    s_tapCalStartSeq  = s_prevTapDiagSeq;
    s_airEngine.startTapCalibration();

    const UiColors& c = UiTheme::c();
    s_tapCalOverlay = lv_obj_create(s_overlay);
    lv_obj_set_size(s_tapCalOverlay, 1280, 720);
    lv_obj_set_style_bg_color(s_tapCalOverlay, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(s_tapCalOverlay, LV_OPA_80, 0);
    lv_obj_set_style_border_width(s_tapCalOverlay, 0, 0);
    lv_obj_clear_flag(s_tapCalOverlay, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* card = lv_obj_create(s_tapCalOverlay);
    lv_obj_set_size(card, 560, 356);
    lv_obj_center(card);
    lv_obj_set_style_bg_color(card, c.side, 0);
    lv_obj_set_style_bg_opa(card, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(card, c.divider, 0);
    lv_obj_set_style_border_width(card, 1, 0);
    lv_obj_set_style_radius(card, 24, 0);
    lv_obj_set_style_pad_all(card, 24, 0);
    lv_obj_clear_flag(card, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* title = UIHelper::createLabel(card, "Klopfen einlernen", &lv_font_montserrat_24, LV_ALIGN_TOP_MID, 0, 0);
    lv_obj_set_style_text_color(title, c.text, 0);

    // 3 Schritt-Badges
    for (int i = 0; i < 3; i++) {
        s_tapCalDot[i] = lv_obj_create(card);
        lv_obj_set_size(s_tapCalDot[i], 52, 52);
        lv_obj_align(s_tapCalDot[i], LV_ALIGN_TOP_MID, (i - 1) * 84, 46);
        lv_obj_set_style_radius(s_tapCalDot[i], LV_RADIUS_CIRCLE, 0);
        lv_obj_set_style_border_width(s_tapCalDot[i], 0, 0);
        lv_obj_clear_flag(s_tapCalDot[i], LV_OBJ_FLAG_CLICKABLE | LV_OBJ_FLAG_SCROLLABLE);
        s_tapCalDotLbl[i] = lv_label_create(s_tapCalDot[i]);
        lv_label_set_text_fmt(s_tapCalDotLbl[i], "%d", i + 1);
        lv_obj_set_style_text_font(s_tapCalDotLbl[i], &lv_font_montserrat_20, 0);
        lv_obj_center(s_tapCalDotLbl[i]);
    }

    s_tapCalStatusLbl = UIHelper::createLabel(card, "0 / 3 Klopfer erfasst", &lv_font_montserrat_20, LV_ALIGN_TOP_MID, 0, 114);
    lv_obj_set_style_text_color(s_tapCalStatusLbl, c.text, 0);

    lv_obj_t* desc = UIHelper::createLabel(card,
        "3× wie gewohnt auf das Tab5 klopfen (z. B. von oben auf den Akku) – kurz pausieren dazwischen.",
        &lv_font_montserrat_14, LV_ALIGN_TOP_MID, 0, 148);
    lv_obj_set_width(desc, 500);
    lv_obj_set_style_text_align(desc, LV_TEXT_ALIGN_CENTER, 0);
    lv_label_set_long_mode(desc, LV_LABEL_LONG_WRAP);
    lv_obj_set_style_text_color(desc, c.muted, 0);

    s_tapCalBar = lv_bar_create(card);
    lv_obj_set_size(s_tapCalBar, 460, 10);
    lv_obj_align(s_tapCalBar, LV_ALIGN_TOP_MID, 0, 198);
    lv_bar_set_range(s_tapCalBar, 0, 100);
    lv_bar_set_value(s_tapCalBar, 0, LV_ANIM_OFF);
    lv_obj_set_style_bg_color(s_tapCalBar, c.surface2, LV_PART_MAIN);
    lv_obj_set_style_bg_color(s_tapCalBar, c.primary, LV_PART_INDICATOR);
    lv_obj_set_style_radius(s_tapCalBar, 5, LV_PART_MAIN);
    lv_obj_set_style_radius(s_tapCalBar, 5, LV_PART_INDICATOR);

    s_tapCalDiagLbl = UIHelper::createLabel(card, "Bereit – bitte 3× deutlich auf den Akku klopfen",
                                            &lv_font_montserrat_14, LV_ALIGN_TOP_MID, 0, 222);
    lv_obj_set_style_text_color(s_tapCalDiagLbl, c.muted, 0);

    if (s_airEngine.isTapCalibrated()) {
        lv_obj_t* bReset = makeActionBtn(card, "Zurücksetzen", &lv_font_montserrat_16, 0, [](lv_event_t*) {
            playToneI2S(650, 30, true);
            s_airEngine.resetTapCalibration();
            closeTapCalibDialog();
            refreshAirOptionsUi();
        });
        lv_obj_set_size(bReset, 168, 44);
        lv_obj_set_style_bg_color(bReset, c.surface2, 0);
        lv_obj_set_style_text_color(bReset, c.danger, 0);
        lv_obj_set_style_radius(bReset, LV_RADIUS_CIRCLE, 0);
        lv_obj_align(bReset, LV_ALIGN_BOTTOM_LEFT, 0, 0);
    }

    lv_obj_t* bCancel = makeActionBtn(card, tr(StrId::Cancel), &lv_font_montserrat_16, 0, [](lv_event_t*) {
        playToneI2S(600, 30, true);
        s_airEngine.cancelTapCalibration();
        closeTapCalibDialog();
    });
    lv_obj_set_size(bCancel, 150, 44);
    lv_obj_set_style_bg_color(bCancel, c.surface2, 0);
    lv_obj_set_style_text_color(bCancel, c.text, 0);
    lv_obj_set_style_radius(bCancel, LV_RADIUS_CIRCLE, 0);
    lv_obj_align(bCancel, LV_ALIGN_BOTTOM_RIGHT, 0, 0);

    updateTapCalibUi();
}

static void openAirOptionsDialog() {
    if (!s_overlay || s_airOptOverlay) return;
    s_airEngine.freezeCursorMs(200);
    const UiColors& c = UiTheme::c();

    s_airOptOverlay = lv_obj_create(s_overlay);
    lv_obj_set_size(s_airOptOverlay, 1280, 720);
    lv_obj_set_style_bg_color(s_airOptOverlay, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(s_airOptOverlay, LV_OPA_80, 0);
    lv_obj_set_style_border_width(s_airOptOverlay, 0, 0);
    lv_obj_clear_flag(s_airOptOverlay, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* card = lv_obj_create(s_airOptOverlay);
    lv_obj_set_size(card, 660, 622);
    lv_obj_center(card);
    lv_obj_set_style_bg_color(card, c.side, 0);
    lv_obj_set_style_bg_opa(card, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(card, c.divider, 0);
    lv_obj_set_style_border_width(card, 1, 0);
    lv_obj_set_style_radius(card, 24, 0);
    lv_obj_set_style_pad_all(card, 18, 0);
    lv_obj_clear_flag(card, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* title = lv_label_create(card);
    lv_label_set_text(title, "Air-Mouse Einstellungen");
    lv_obj_set_style_text_font(title, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(title, c.text, 0);
    lv_obj_align(title, LV_ALIGN_TOP_LEFT, 0, 2);

    lv_obj_t* bClose = makeActionBtn(card, LV_SYMBOL_CLOSE, &lv_font_montserrat_20, 0, [](lv_event_t*) {
        playToneI2S(700, 20, true);
        closeAirOptionsDialog();
    });
    lv_obj_set_size(bClose, 38, 38);
    lv_obj_set_style_radius(bClose, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(bClose, c.surface2, 0);
    lv_obj_set_style_text_color(bClose, c.text, 0);
    lv_obj_align(bClose, LV_ALIGN_TOP_RIGHT, 0, 0);

    auto makeOptRow = [&](int yPos, const char* labelTxt) -> lv_obj_t* {
        lv_obj_t* r = lv_obj_create(card);
        lv_obj_set_size(r, 624, 50);
        lv_obj_set_pos(r, 0, yPos);
        lv_obj_set_style_bg_color(r, c.surface, 0);
        lv_obj_set_style_bg_opa(r, LV_OPA_COVER, 0);
        lv_obj_set_style_border_color(r, c.divider, 0);
        lv_obj_set_style_border_width(r, 1, 0);
        lv_obj_set_style_radius(r, 14, 0);
        lv_obj_set_style_pad_hor(r, 16, 0);
        lv_obj_clear_flag(r, LV_OBJ_FLAG_SCROLLABLE);
        if (labelTxt) {
            lv_obj_t* l = lv_label_create(r);
            lv_label_set_text(l, labelTxt);
            lv_obj_set_style_text_font(l, &lv_font_montserrat_16, 0);
            lv_obj_set_style_text_color(l, c.text, 0);
            lv_obj_align(l, LV_ALIGN_LEFT_MID, 0, 0);
        }
        return r;
    };

    auto makeSegPill = [&](lv_obj_t* row, int xFromRight, int w, const char* txt, lv_event_cb_t cb, void* user) -> lv_obj_t* {
        lv_obj_t* b = makeActionBtn(row, txt, &lv_font_montserrat_14, 0, cb, user);
        lv_obj_set_size(b, w, 34);
        lv_obj_set_style_radius(b, LV_RADIUS_CIRCLE, 0);
        lv_obj_align(b, LV_ALIGN_RIGHT_MID, -xFromRight, 0);
        return b;
    };

    // Zeile 1: Steuerungsmodus
    lv_obj_t* r1 = makeOptRow(46, "Steuerungsmodus");
    s_optModeBtn[0] = makeSegPill(r1, 146, 126, "Freihand", [](lv_event_t*) {
        playToneI2S(800, 20, true);
        s_airEngine.setFreeMode(true);
        s_airHolding = false;
        s_airPaused = false;
        updateAirUiButtons();
    }, nullptr);
    s_optModeBtn[1] = makeSegPill(r1, 0, 138, "Taste halten", [](lv_event_t*) {
        playToneI2S(800, 20, true);
        s_airEngine.setFreeMode(false);
        s_airHolding = false;
        s_airPaused = false;
        updateAirUiButtons();
    }, nullptr);

    // Zeile 2: Horizontale Achse (Schwenken vs. Kippen)
    lv_obj_t* r2h = makeOptRow(102, "Links / Rechts");
    s_optHorizBtn[0] = makeSegPill(r2h, 114, 128, "Schwenken", [](lv_event_t*) {
        playToneI2S(800, 20, true);
        s_airEngine.setHorizMode(AirHorizMode::Yaw);
        updateAirUiButtons();
    }, nullptr);
    s_optHorizBtn[1] = makeSegPill(r2h, 0, 106, "Kippen", [](lv_event_t*) {
        playToneI2S(800, 20, true);
        s_airEngine.setHorizMode(AirHorizMode::Roll);
        updateAirUiButtons();
    }, nullptr);

    // Zeile 3: Geschwindigkeit
    lv_obj_t* r2 = makeOptRow(158, "Geschwindigkeit");
    static const char* SENS_LABELS[3] = { "Langsam", "Mittel", "Schnell" };
    for (int i = 0; i < 3; i++) {
        s_optSensBtn[i] = makeSegPill(r2, (2 - i) * 102, 94, SENS_LABELS[i], [](lv_event_t* e) {
            playToneI2S(800, 20, true);
            s_airEngine.setSensLevel((uint8_t)(uintptr_t)lv_event_get_user_data(e));
            updateAirUiButtons();
        }, (void*)(uintptr_t)i);
    }

    // Zeile 4: Rueckseiten-Klopfen
    lv_obj_t* r3 = makeOptRow(214, "Rückseiten-Klopfen");
    static const char* TAP_LABELS[3] = { "Aus", "2x Klopf", "1x Klopf" };
    for (int i = 0; i < 3; i++) {
        const int w = (i == 0) ? 74 : 102;
        const int xRight = (i == 0) ? 220 : ((i == 1) ? 110 : 0);
        s_optTapBtn[i] = makeSegPill(r3, xRight, w, TAP_LABELS[i], [](lv_event_t* e) {
            playToneI2S(850, 20, true);
            s_airEngine.setTapMode((AirTapMode)(uintptr_t)lv_event_get_user_data(e));
            updateAirUiButtons();
        }, (void*)(uintptr_t)i);
    }

    // Zeile 5: Klopfstaerke + Einlernen
    lv_obj_t* r3s = makeOptRow(270, "Klopfstärke");
    static const char* TAP_STR_LABELS[3] = { "Leicht", "Mittel", "Stark" };
    for (int i = 0; i < 3; i++) {
        s_optTapStrBtn[i] = makeSegPill(r3s, 276 - i * 78, 72, TAP_STR_LABELS[i], [](lv_event_t* e) {
            playToneI2S(850, 20, true);
            s_airEngine.setTapStrength((AirTapStrength)(uintptr_t)lv_event_get_user_data(e));
            refreshAirOptionsUi();
            updateAirUiButtons();
        }, (void*)(uintptr_t)i);
    }
    s_optTapCalBtn = makeSegPill(r3s, 0, 112, "Einlernen", [](lv_event_t*) {
        playToneI2S(900, 30, true);
        openTapCalibDialog();
    }, nullptr);

    // Zeile 6: Y-Achse
    lv_obj_t* r4 = makeOptRow(326, "Vertikale Achse");
    s_optInvBtn[0] = makeSegPill(r4, 130, 114, "Normal", [](lv_event_t*) {
        playToneI2S(800, 20, true);
        s_airEngine.setInvertY(false);
        updateAirUiButtons();
    }, nullptr);
    s_optInvBtn[1] = makeSegPill(r4, 0, 122, "Umgekehrt", [](lv_event_t*) {
        playToneI2S(800, 20, true);
        s_airEngine.setInvertY(true);
        updateAirUiButtons();
    }, nullptr);

    // Zeile 7: Hintergrund-Dienst (Video)
    lv_obj_t* rBg = makeOptRow(382, "Hintergrund (Video)");
    s_optBgBtn[0] = makeSegPill(rBg, 188, 74, "Aus", [](lv_event_t*) {
        playToneI2S(700, 20, true);
        RemoteBg_Stop();
        refreshAirOptionsUi();
    }, nullptr);
    s_optBgBtn[1] = makeSegPill(rBg, 94, 86, "Pause", [](lv_event_t*) {
        playToneI2S(750, 20, true);
        if (RemoteBg_GetState() == RemoteBgState::Off) RemoteBg_Start();
        RemoteBg_Pause();
        refreshAirOptionsUi();
    }, nullptr);
    s_optBgBtn[2] = makeSegPill(rBg, 0, 86, "Aktiv", [](lv_event_t*) {
        playToneI2S(900, 20, true);
        RemoteBg_Start();
        refreshAirOptionsUi();
    }, nullptr);

    // Zeile 8: Hintergrund-Klickton bei Back-Tap
    lv_obj_t* rMute = makeOptRow(438, "Hintergrund-Klickton");
    s_optBgMuteBtn[0] = makeSegPill(rMute, 92, 104, "Stumm", [](lv_event_t*) {
        playToneI2S(800, 20, true);
        RemoteBg_SetSilentTap(true);
        refreshAirOptionsUi();
    }, nullptr);
    s_optBgMuteBtn[1] = makeSegPill(rMute, 0, 84, "Ton", [](lv_event_t*) {
        playToneI2S(800, 20, true);
        RemoteBg_SetSilentTap(false);
        refreshAirOptionsUi();
    }, nullptr);

    // Zeile 9: Sensorkalibrierung
    lv_obj_t* r5 = makeOptRow(494, nullptr);
    lv_obj_set_height(r5, 76);
    lv_obj_t* calTitle = lv_label_create(r5);
    lv_label_set_text(calTitle, "Sensorkalibrierung");
    lv_obj_set_style_text_font(calTitle, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(calTitle, c.text, 0);
    lv_obj_align(calTitle, LV_ALIGN_TOP_LEFT, 0, 10);

    s_optCalSubLbl = lv_label_create(r5);
    lv_obj_set_style_text_font(s_optCalSubLbl, &lv_font_montserrat_14, 0);
    lv_obj_align(s_optCalSubLbl, LV_ALIGN_TOP_LEFT, 0, 38);

    lv_obj_t* bCalNow = makeActionBtn(r5, LV_SYMBOL_REFRESH "  Kalibrieren", &lv_font_montserrat_16, 0, [](lv_event_t*) {
        playToneI2S(900, 30, true);
        openAirCalibDialog();
    });
    lv_obj_set_size(bCalNow, 176, 42);
    lv_obj_set_style_radius(bCalNow, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(bCalNow, c.primary, 0);
    lv_obj_set_style_text_color(bCalNow, c.onPrimary, 0);
    lv_obj_align(bCalNow, LV_ALIGN_RIGHT_MID, 0, 0);
    if (!M5.Imu.isEnabled()) lv_obj_add_state(bCalNow, LV_STATE_DISABLED);

    refreshAirOptionsUi();
}

static void refreshStatusHeader() {
    if (!s_overlay || !lv_obj_is_valid(s_overlay)) return;
    RemoteTargetProfile p = {};
    if (!LelaRemote_GetCopy((uint8_t)s_curTarget, &p)) return;
    const bool online = LelaRemote_IsOnline((uint8_t)s_curTarget);
    const UiColors& c = UiTheme::c();
    if (s_statusDot && lv_obj_is_valid(s_statusDot)) {
        lv_obj_set_style_bg_color(s_statusDot, online ? c.ok : (p.host[0] ? c.warn : c.muted), 0);
    }
    if (s_statusLbl && lv_obj_is_valid(s_statusLbl)) {
        if (online) {
            const String rn = LelaRemote_LastPongName((uint8_t)s_curTarget);
            lv_label_set_text(s_statusLbl, (String("Aktiv · ") + (rn.length() ? rn : String(p.host))).c_str());
        } else if (p.host[0]) {
            lv_label_set_text_fmt(s_statusLbl, "%s:%u", p.host, (unsigned)p.port);
        } else if (p.haEntity[0]) {
            lv_label_set_text(s_statusLbl, p.haEntity);
        } else {
            lv_label_set_text(s_statusLbl, (String("IP nicht gesetzt (") + LV_SYMBOL_SETTINGS + ")").c_str());
        }
    }
}

static void rebuildTargetBar();

static bool isTargetBarPressed() {
    if (!s_targetBar || !lv_obj_is_valid(s_targetBar)) return false;
    const uint32_t cnt = lv_obj_get_child_cnt(s_targetBar);
    for (uint32_t i = 0; i < cnt; i++) {
        lv_obj_t* ch = lv_obj_get_child(s_targetBar, i);
        if (ch && lv_obj_has_state(ch, LV_STATE_PRESSED)) return true;
    }
    return false;
}

static void scheduleTargetBarRebuild() {
    s_targetBarDirty = true;
    lv_async_call([](void*) {
        if (s_targetBarDirty && s_targetBar && lv_obj_is_valid(s_targetBar) && !isTargetBarPressed()) {
            s_targetBarDirty = false;
            rebuildTargetBar();
        }
    }, nullptr);
}

static void rebuildTargetBar() {
    if (!s_targetBar || !lv_obj_is_valid(s_targetBar)) return;
    s_targetBarDirty = false;
    lv_obj_clean(s_targetBar);
    const uint8_t cnt = LelaRemote_Count();
    const UiColors& c = UiTheme::c();
    for (uint8_t i = 0; i < cnt; i++) {
        RemoteTargetProfile p = {};
        if (!LelaRemote_GetCopy(i, &p)) continue;
        lv_obj_t* b = lv_btn_create(s_targetBar);
        lv_obj_set_height(b, 50);
        lv_obj_set_style_radius(b, LV_RADIUS_CIRCLE, 0);
        lv_obj_set_style_pad_hor(b, 16, 0);
        lv_obj_set_style_shadow_width(b, 0, 0);
        lv_obj_clear_flag(b, LV_OBJ_FLAG_SCROLL_ON_FOCUS);
        lv_obj_set_ext_click_area(b, 6);
        const bool sel = ((int)i == s_curTarget);
        const bool onl = LelaRemote_IsOnline(i);
        lv_obj_set_style_bg_color(b, sel ? c.primary : HaTheme::control(), 0);
        lv_obj_set_style_text_color(b, sel ? c.onPrimary : c.text, 0);
        if (onl) {
            lv_obj_set_style_border_width(b, 2, 0);
            lv_obj_set_style_border_color(b, c.ok, 0);
        } else {
            lv_obj_set_style_border_width(b, 0, 0);
        }

        lv_obj_t* l = lv_label_create(b);
        const char* prefix = (p.osType == 1) ? LV_SYMBOL_VIDEO " " : LV_SYMBOL_KEYBOARD " ";
        lv_label_set_text(l, (String(prefix) + p.name).c_str());
        lv_obj_set_style_text_font(l, &lv_font_montserrat_16, 0);
        lv_obj_center(l);

        lv_obj_add_event_cb(b, [](lv_event_t*) {
            if (s_airMode) s_airEngine.freezeCursorMs(100);
        }, LV_EVENT_PRESSED, NULL);
        lv_obj_add_event_cb(b, [](lv_event_t* e) {
            playToneI2S(800, 30, true);
            releaseActiveDrags();
            updateAirUiButtons();
            s_curTarget = (int)(uintptr_t)lv_event_get_user_data(e);
            RemoteBg_SetTarget((uint8_t)s_curTarget);
            LelaRemote_Ping((uint8_t)s_curTarget);
            refreshStatusHeader();
            scheduleTargetBarRebuild();
        }, LV_EVENT_CLICKED, (void*)(uintptr_t)i);
    }

    // Neu gefundene LAN-Geraete direkt als + Chip anbieten
    const uint8_t dCnt = LelaRemote_DiscoveredCount();
    const uint32_t nowMs = millis();
    for (uint8_t d = 0; d < dCnt; d++) {
        RemoteDiscoveredPeer dp = {};
        if (!LelaRemote_GetDiscovered(d, &dp)) continue;
        if (nowMs - dp.lastSeenMs >= 15000UL) continue;
        bool known = false;
        for (uint8_t i = 0; i < cnt; i++) {
            RemoteTargetProfile p = {};
            if (LelaRemote_GetCopy(i, &p) && strcmp(p.host, dp.ip) == 0) {
                known = true;
                break;
            }
        }
        if (known) continue;

        lv_obj_t* b = lv_btn_create(s_targetBar);
        lv_obj_set_height(b, 50);
        lv_obj_set_style_radius(b, LV_RADIUS_CIRCLE, 0);
        lv_obj_set_style_pad_hor(b, 14, 0);
        lv_obj_set_style_shadow_width(b, 0, 0);
        lv_obj_clear_flag(b, LV_OBJ_FLAG_SCROLL_ON_FOCUS);
        lv_obj_set_ext_click_area(b, 6);
        lv_obj_set_style_bg_color(b, c.ok, 0);
        lv_obj_set_style_text_color(b, c.onPrimary, 0);

        lv_obj_t* l = lv_label_create(b);
        const char* tag = (dp.osType == 1) ? "+ TV: " : "+ PC: ";
        lv_label_set_text(l, (String(tag) + dp.name).c_str());
        lv_obj_set_style_text_font(l, &lv_font_montserrat_14, 0);
        lv_obj_center(l);

        lv_obj_add_event_cb(b, [](lv_event_t*) {
            if (s_airMode) s_airEngine.freezeCursorMs(100);
        }, LV_EVENT_PRESSED, NULL);
        lv_obj_add_event_cb(b, [](lv_event_t* e) {
            playToneI2S(900, 30, true);
            const uint8_t di = (uint8_t)(uintptr_t)lv_event_get_user_data(e);
            const int adopted = LelaRemote_AdoptDiscovered(di);
            if (adopted >= 0) {
                s_curTarget = adopted;
                RemoteBg_SetTarget((uint8_t)s_curTarget);
            }
            refreshStatusHeader();
            scheduleTargetBarRebuild();
        }, LV_EVENT_CLICKED, (void*)(uintptr_t)d);
    }

    lv_obj_update_layout(s_targetBar);
    const bool needsScroll = (lv_obj_get_scroll_right(s_targetBar) > 0);
    if (needsScroll) {
        lv_obj_add_flag(s_targetBar, LV_OBJ_FLAG_SCROLLABLE);
    } else {
        lv_obj_scroll_to_x(s_targetBar, 0, LV_ANIM_OFF);
        lv_obj_clear_flag(s_targetBar, LV_OBJ_FLAG_SCROLLABLE);
    }
    const uint32_t childCnt = lv_obj_get_child_cnt(s_targetBar);
    for (uint32_t k = 0; k < childCnt; k++) {
        lv_obj_t* ch = lv_obj_get_child(s_targetBar, k);
        if (!ch) continue;
        if (needsScroll) lv_obj_add_flag(ch, LV_OBJ_FLAG_SCROLL_CHAIN);
        else             lv_obj_clear_flag(ch, LV_OBJ_FLAG_SCROLL_CHAIN);
    }
}

static void setAirMode(bool air) {
    if (s_airMode && !air) {
        releaseActiveDrags();
    }
    s_airMode = air;
    s_airHolding = false;
    s_airPaused = false;
    s_airSendX = 0;
    s_airSendY = 0;
    s_airLastDotX = 999;
    s_airLastDotY = 999;
    if (air) {
        s_airEngine.beginHold();
    } else {
        s_airEngine.endHold();
    }
    updateAirUiButtons();
    const UiColors& c = UiTheme::c();
    if (s_viewTrackpad) {
        if (air) lv_obj_add_flag(s_viewTrackpad, LV_OBJ_FLAG_HIDDEN);
        else     lv_obj_clear_flag(s_viewTrackpad, LV_OBJ_FLAG_HIDDEN);
    }
    if (s_viewAir) {
        if (air) lv_obj_clear_flag(s_viewAir, LV_OBJ_FLAG_HIDDEN);
        else     lv_obj_add_flag(s_viewAir, LV_OBJ_FLAG_HIDDEN);
    }
    if (s_btnModePad && s_btnModeAir) {
        lv_obj_set_style_bg_color(s_btnModePad, !air ? c.primary : HaTheme::control(), 0);
        lv_obj_set_style_text_color(s_btnModePad, !air ? c.onPrimary : c.text, 0);
        lv_obj_set_style_bg_color(s_btnModeAir, air ? c.primary : HaTheme::control(), 0);
        lv_obj_set_style_text_color(s_btnModeAir, air ? c.onPrimary : c.text, 0);
    }
}

static void airTimerCb(lv_timer_t*) {
    if (!s_overlay || !s_airMode) return;
    const uint32_t nowMs = millis();

    // Verzoegerter 2. Klick eines Doppelklicks
    if (s_airDblClickDueMs != 0 && (int32_t)(nowMs - s_airDblClickDueMs) >= 0) {
        s_airDblClickDueMs = 0;
        LelaRemote_SendClick((uint8_t)s_curTarget, 0, 0);
    }

    // Halten auf Linksklick -> ab 260ms automatisch in Drag-Modus uebergehen
    if (s_airClickDown && !s_airHoldDragSent && (nowMs - s_airClickDownMs >= 260)) {
        s_airHoldDragSent = true;
        playToneI2S(950, 25, true);
        LelaRemote_SendClick((uint8_t)s_curTarget, 0, 1);
        updateAirUiButtons();
    }

    if (!M5.Imu.isEnabled()) return;

    float gx = 0, gy = 0, gz = 0, ax = 0, ay = 0, az = 0;
    M5.Imu.update();
    M5.Imu.getGyroData(&gx, &gy, &gz);
    M5.Imu.getAccelData(&ax, &ay, &az);
    DisplayOrientation_ImuToScreen(&gx, &gy);
    DisplayOrientation_ImuToScreen(&ax, &ay);

    const bool dialogBusy = (s_cfgOverlay != nullptr || s_calOverlay != nullptr ||
                             s_tapCalOverlay != nullptr || s_airOptOverlay != nullptr ||
                             (s_kbBox && !lv_obj_has_flag(s_kbBox, LV_OBJ_FLAG_HIDDEN)));
    const bool steerActive = !dialogBusy && (s_airEngine.getFreeMode()
                                ? (!s_airPaused)
                                : (s_airHolding || s_airHoldDragSent));

    const AirMouseOut out = s_airEngine.update(gx, gy, gz, ax, ay, az, steerActive, micros());
    const AirCalibStage st = s_airEngine.calibStage();

    if (st != AirCalibStage::Idle) {
        if (st != s_prevCalStage) {
            s_prevCalStage = st;
            if (st == AirCalibStage::Done) {
                playToneI2S(1200, 70, true);
                s_airEngine.cancelCalibration();
                closeAirCalibDialog();
                updateAirUiButtons();
                return;
            }
            playToneI2S(950, 35, true);
        }
        updateCalibUi(st, s_airEngine.calibProgressPct(), s_airEngine.calibWasDisturbed());
        return;
    }

    if (s_airEngine.consumeTapCalibDone()) {
        playToneI2S(1200, 70, true);
        closeTapCalibDialog();
        refreshAirOptionsUi();
        updateAirUiButtons();
        return;
    }
    if (s_airEngine.isTapCalibrating() || s_tapCalOverlay != nullptr) {
        const uint8_t tc = s_airEngine.tapCalibCount();
        const uint32_t seq = s_airEngine.getLastTapDiag().seq;
        if (tc != s_prevTapCalCount) {
            s_prevTapCalCount = tc;
            s_prevTapDiagSeq  = seq;
            playToneI2S(950, 35, true);
            updateTapCalibUi();
        } else if (seq != s_prevTapDiagSeq) {
            s_prevTapDiagSeq = seq;
            updateTapCalibUi();
        }
        return;
    }

    if (steerActive) {
        static uint32_t s_lastUiDiagSeq = 0;
        const AirTapDiag diag = s_airEngine.getLastTapDiag();
        if (diag.seq != s_lastUiDiagSeq) {
            s_lastUiDiagSeq = diag.seq;
            LelaRemote_SendTapDiag((uint8_t)s_curTarget, diag,
                                   s_airEngine.getTapEffectiveThresh(), s_airEngine.isTapCalibrated());
        }

        s_airSendX += out.dx;
        s_airSendY += out.dy;

        if (out.tapEvent == AirTapEvent::LeftClick) {
            if (s_airSendX != 0 || s_airSendY != 0) {
                LelaRemote_SendMove((uint8_t)s_curTarget, s_airSendX, s_airSendY);
                s_airSendX = 0;
                s_airSendY = 0;
                s_airLastSendMs = nowMs;
            }
            playToneI2S(1050, 18, true);
            LelaRemote_SendClick((uint8_t)s_curTarget, 0, 0);
        }

        if (nowMs - s_airLastSendMs >= 16) {
            if (s_airSendX != 0 || s_airSendY != 0) {
                LelaRemote_SendMove((uint8_t)s_curTarget, s_airSendX, s_airSendY);
                s_airSendX = 0;
                s_airSendY = 0;
            }
            s_airLastSendMs = nowMs;
        }
    } else {
        s_airSendX = 0;
        s_airSendY = 0;
    }

    if (s_airCrossDot && lv_obj_is_valid(s_airCrossDot)) {
        const int nx = steerActive ? (int)roundf(out.normX * 11.0f) : 0;
        const int ny = steerActive ? (int)roundf(out.normY * 11.0f) : 0;
        if (nx != s_airLastDotX || ny != s_airLastDotY) {
            s_airLastDotX = nx;
            s_airLastDotY = ny;
            lv_obj_align(s_airCrossDot, LV_ALIGN_CENTER, nx, ny);
        }
    }
}

static void openConfigDialog();

static lv_obj_t* makeActionBtn(lv_obj_t* parent, const char* text, const lv_font_t* font,
                               uint32_t bgHex, lv_event_cb_t cb, void* user) {
    lv_obj_t* b = lv_btn_create(parent);
    lv_obj_set_style_radius(b, 14, 0);
    lv_obj_set_style_shadow_width(b, 0, 0);
    if (bgHex != 0) {
        lv_obj_set_style_bg_color(b, lv_color_hex(bgHex), 0);
        lv_obj_set_style_text_color(b, HaTheme::onColor(bgHex), 0);
    } else {
        lv_obj_set_style_bg_color(b, HaTheme::control(), 0);
        lv_obj_set_style_text_color(b, UiTheme::c().text, 0);
    }
    lv_obj_t* l = lv_label_create(b);
    lv_label_set_text(l, text);
    if (font) lv_obj_set_style_text_font(l, font, 0);
    lv_obj_center(l);
    if (cb) {
        lv_obj_add_event_cb(b, [](lv_event_t*) {
            if (s_airMode) s_airEngine.freezeCursorMs(100);
        }, LV_EVENT_PRESSED, nullptr);
        lv_obj_add_event_cb(b, cb, LV_EVENT_CLICKED, user);
    }
    return b;
}

static void closeCfgDialog() {
    Tab5Keyboard_SetFocusedTextarea(nullptr);
    if (s_cfgOverlay && lv_obj_is_valid(s_cfgOverlay)) {
        lv_obj_del_async(s_cfgOverlay);
    }
    s_cfgOverlay = nullptr;
    s_cfgKb = nullptr;
    s_cfgPanel = nullptr;
    s_discBox = nullptr;
}

static void refreshDiscoveredPeers() {
    if (!s_discBox || !lv_obj_is_valid(s_discBox)) return;
    lv_obj_clean(s_discBox);
    const uint8_t cnt = LelaRemote_DiscoveredCount();
    const UiColors& c = UiTheme::c();
    if (cnt == 0) {
        lv_obj_t* hint = lv_label_create(s_discBox);
        lv_label_set_text(hint, "LAN-Suche aktiv – gefundene PCs/TVs erscheinen hier zum Übernehmen...");
        lv_obj_set_style_text_font(hint, &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(hint, c.muted, 0);
        return;
    }
    for (uint8_t i = 0; i < cnt; i++) {
        RemoteDiscoveredPeer dp = {};
        if (!LelaRemote_GetDiscovered(i, &dp)) continue;
        lv_obj_t* pill = lv_btn_create(s_discBox);
        lv_obj_set_height(pill, 36);
        lv_obj_set_style_radius(pill, LV_RADIUS_CIRCLE, 0);
        lv_obj_set_style_pad_hor(pill, 14, 0);
        lv_obj_set_style_shadow_width(pill, 0, 0);
        lv_obj_set_style_bg_color(pill, c.primary, 0);
        lv_obj_set_style_text_color(pill, c.onPrimary, 0);

        lv_obj_t* l = lv_label_create(pill);
        const char* tag = (dp.osType == 1) ? "TV" : "PC";
        lv_label_set_text_fmt(l, "%s: %s (%s)", tag, dp.name, dp.ip);
        lv_obj_set_style_text_font(l, &lv_font_montserrat_14, 0);
        lv_obj_center(l);

        lv_obj_add_event_cb(pill, [](lv_event_t* e) {
            playToneI2S(900, 30, true);
            const uint8_t idx = (uint8_t)(uintptr_t)lv_event_get_user_data(e);
            RemoteDiscoveredPeer sel = {};
            if (!LelaRemote_GetDiscovered(idx, &sel)) return;
            if (s_cfgHost && lv_obj_is_valid(s_cfgHost)) lv_textarea_set_text(s_cfgHost, sel.ip);
            if (s_cfgName && lv_obj_is_valid(s_cfgName)) lv_textarea_set_text(s_cfgName, sel.name);
            if (s_cfgOs && lv_obj_is_valid(s_cfgOs)) lv_dropdown_set_selected(s_cfgOs, sel.osType ? 1 : 0);
        }, LV_EVENT_CLICKED, (void*)(uintptr_t)i);
    }
}

static void cfgBindTa(lv_obj_t* ta, int mode) {
    lv_obj_add_event_cb(ta, [](lv_event_t* e) {
        const lv_event_code_t code = lv_event_get_code(e);
        lv_obj_t* t = lv_event_get_target(e);
        const int m = (int)(intptr_t)lv_event_get_user_data(e);
        if (code == LV_EVENT_FOCUSED) {
            Tab5Keyboard_SetFocusedTextarea(t);
            if (!Tab5Keyboard_ShouldHideOsk() && s_cfgKb && lv_obj_is_valid(s_cfgKb)) {
                lv_keyboard_set_textarea(s_cfgKb, t);
                lv_keyboard_set_mode(s_cfgKb, (lv_keyboard_mode_t)m);
                lv_obj_clear_flag(s_cfgKb, LV_OBJ_FLAG_HIDDEN);
                if (s_cfgPanel) lv_obj_align(s_cfgPanel, LV_ALIGN_TOP_MID, 0, 10);
            }
        } else if (code == LV_EVENT_DEFOCUSED) {
            Tab5Keyboard_SetFocusedTextarea(nullptr);
            if (s_cfgKb && lv_obj_is_valid(s_cfgKb)) lv_obj_add_flag(s_cfgKb, LV_OBJ_FLAG_HIDDEN);
            if (s_cfgPanel) lv_obj_center(s_cfgPanel);
        }
    }, LV_EVENT_ALL, (void*)(intptr_t)mode);
}

static void openConfigDialog() {
    if (!s_overlay || s_cfgOverlay) return;
    RemoteTargetProfile p = {};
    LelaRemote_GetCopy((uint8_t)s_curTarget, &p);

    s_cfgOverlay = lv_obj_create(s_overlay);
    lv_obj_set_size(s_cfgOverlay, 1280, 720);
    lv_obj_set_style_bg_color(s_cfgOverlay, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(s_cfgOverlay, LV_OPA_80, 0);
    lv_obj_set_style_border_width(s_cfgOverlay, 0, 0);
    lv_obj_clear_flag(s_cfgOverlay, LV_OBJ_FLAG_SCROLLABLE);

    s_cfgPanel = lv_obj_create(s_cfgOverlay);
    lv_obj_set_size(s_cfgPanel, 760, 500);
    lv_obj_center(s_cfgPanel);
    UIHelper::themePanel(s_cfgPanel);
    lv_obj_set_style_pad_all(s_cfgPanel, 16, 0);
    lv_obj_clear_flag(s_cfgPanel, LV_OBJ_FLAG_SCROLLABLE);

    UIHelper::createLabel(s_cfgPanel, "Zielgerät konfigurieren", &lv_font_montserrat_24, LV_ALIGN_TOP_LEFT, 0, 0);

    UIHelper::createLabel(s_cfgPanel, "Name:", &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 0, 52);
    s_cfgName = UIHelper::createTextarea(s_cfgPanel, 300, 44, LV_ALIGN_TOP_LEFT, 120, 42, p.name, "Wohnzimmer PC", true);

    UIHelper::createLabel(s_cfgPanel, "Typ:", &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 440, 52);
    s_cfgOs = UIHelper::createDropdown(s_cfgPanel, 220, 44, LV_ALIGN_TOP_LEFT, 495, 42, "Windows PC\nAndroid TV", p.osType ? 1 : 0);

    UIHelper::createLabel(s_cfgPanel, "IP / Host:", &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 0, 108);
    s_cfgHost = UIHelper::createTextarea(s_cfgPanel, 250, 44, LV_ALIGN_TOP_LEFT, 120, 98, p.host, "192.168.10.50", true);

    lv_obj_t* btnScan = makeActionBtn(s_cfgPanel, LV_SYMBOL_REFRESH " Suchen", &lv_font_montserrat_14, 0x2980B9, [](lv_event_t*) {
        playToneI2S(900, 30, true);
        const int portVal = (s_cfgPort && lv_obj_is_valid(s_cfgPort)) ? String(lv_textarea_get_text(s_cfgPort)).toInt() : 0;
        LelaRemote_DiscoverBroadcast((portVal > 0 && portVal <= 65535) ? (uint16_t)portVal : LELA_REMOTE_DEFAULT_PORT);
        refreshDiscoveredPeers();
    });
    lv_obj_set_size(btnScan, 108, 44);
    lv_obj_align(btnScan, LV_ALIGN_TOP_LEFT, 378, 98);

    UIHelper::createLabel(s_cfgPanel, "Port:", &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 495, 108);
    char portBuf[12];
    snprintf(portBuf, sizeof(portBuf), "%u", (unsigned)p.port);
    s_cfgPort = UIHelper::createTextarea(s_cfgPanel, 150, 44, LV_ALIGN_TOP_LEFT, 565, 98, portBuf, "8765", true);

    UIHelper::createLabel(s_cfgPanel, "Token:", &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 0, 164);
    s_cfgTok = UIHelper::createTextarea(s_cfgPanel, 595, 44, LV_ALIGN_TOP_LEFT, 120, 154, p.token, "optional", true);

    UIHelper::createLabel(s_cfgPanel, "HA Remote:", &lv_font_montserrat_16, LV_ALIGN_TOP_LEFT, 0, 220);
    s_cfgHa = UIHelper::createTextarea(s_cfgPanel, 595, 44, LV_ALIGN_TOP_LEFT, 120, 210, p.haEntity, "optional z.B. remote.shield_tv", true);

    s_discBox = lv_obj_create(s_cfgPanel);
    lv_obj_set_size(s_discBox, 715, 50);
    lv_obj_align(s_discBox, LV_ALIGN_TOP_LEFT, 0, 266);
    lv_obj_set_style_bg_opa(s_discBox, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_discBox, 0, 0);
    lv_obj_set_style_pad_all(s_discBox, 0, 0);
    lv_obj_set_style_pad_column(s_discBox, 8, 0);
    lv_obj_set_flex_flow(s_discBox, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(s_discBox, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_scroll_dir(s_discBox, LV_DIR_HOR);
    LelaRemote_DiscoverBroadcast(p.port ? p.port : LELA_REMOTE_DEFAULT_PORT);
    refreshDiscoveredPeers();

    s_cfgKb = lv_keyboard_create(s_cfgOverlay);
    lv_obj_set_size(s_cfgKb, 1280, 290);
    lv_obj_align(s_cfgKb, LV_ALIGN_BOTTOM_MID, 0, 0);
    lv_obj_add_flag(s_cfgKb, LV_OBJ_FLAG_HIDDEN);
    lv_obj_add_event_cb(s_cfgKb, [](lv_event_t* e) {
        const lv_event_code_t code = lv_event_get_code(e);
        if (code == LV_EVENT_READY || code == LV_EVENT_CANCEL) {
            lv_obj_t* ta = lv_keyboard_get_textarea(lv_event_get_target(e));
            if (ta) {
                lv_obj_clear_state(ta, LV_STATE_FOCUSED);
                lv_event_send(ta, LV_EVENT_DEFOCUSED, NULL);
            }
        }
    }, LV_EVENT_ALL, NULL);

    cfgBindTa(s_cfgName, LV_KEYBOARD_MODE_TEXT_LOWER);
    cfgBindTa(s_cfgHost, LV_KEYBOARD_MODE_TEXT_LOWER);
    cfgBindTa(s_cfgPort, LV_KEYBOARD_MODE_NUMBER);
    cfgBindTa(s_cfgTok,  LV_KEYBOARD_MODE_TEXT_LOWER);
    cfgBindTa(s_cfgHa,   LV_KEYBOARD_MODE_TEXT_LOWER);

    if (LelaRemote_Count() < MAX_REMOTE_TARGETS) {
        UIHelper::createButton(s_cfgPanel, 130, 48, LV_ALIGN_BOTTOM_LEFT, 0, 0, 0x2980B9, "+ Neu", [](lv_event_t*) {
            RemoteTargetProfile np = {};
            strlcpy(np.name, "Neues Gerät", sizeof(np.name));
            np.port = LELA_REMOTE_DEFAULT_PORT;
            const int idx = LelaRemote_AddProfile(np);
            if (idx >= 0) s_curTarget = idx;
            closeCfgDialog();
            rebuildTargetBar();
            openConfigDialog();
        });
    }
    if (LelaRemote_Count() > 1) {
        UIHelper::createButton(s_cfgPanel, 130, 48, LV_ALIGN_BOTTOM_LEFT, 145, 0, 0xAA0000, tr(StrId::Delete), [](lv_event_t*) {
            LelaRemote_DeleteProfile((uint8_t)s_curTarget);
            if (s_curTarget >= (int)LelaRemote_Count()) s_curTarget = (int)LelaRemote_Count() - 1;
            closeCfgDialog();
            rebuildTargetBar();
            refreshStatusHeader();
        });
    }

    UIHelper::createButton(s_cfgPanel, 150, 48, LV_ALIGN_BOTTOM_RIGHT, -165, 0, 0x555555, tr(StrId::Cancel), [](lv_event_t*) {
        closeCfgDialog();
    });
    UIHelper::createButton(s_cfgPanel, 155, 48, LV_ALIGN_BOTTOM_RIGHT, 0, 0, 0x27AE60, tr(StrId::Save), [](lv_event_t*) {
        RemoteTargetProfile np = {};
        strlcpy(np.name, lv_textarea_get_text(s_cfgName), sizeof(np.name));
        if (!np.name[0]) strlcpy(np.name, "Gerät", sizeof(np.name));
        String h(lv_textarea_get_text(s_cfgHost)); h.trim();
        strlcpy(np.host, h.c_str(), sizeof(np.host));
        const int portVal = String(lv_textarea_get_text(s_cfgPort)).toInt();
        np.port = (portVal > 0 && portVal <= 65535) ? (uint16_t)portVal : LELA_REMOTE_DEFAULT_PORT;
        String tok(lv_textarea_get_text(s_cfgTok)); tok.trim();
        strlcpy(np.token, tok.c_str(), sizeof(np.token));
        np.osType = (uint8_t)lv_dropdown_get_selected(s_cfgOs);
        String ha(lv_textarea_get_text(s_cfgHa)); ha.trim();
        strlcpy(np.haEntity, ha.c_str(), sizeof(np.haEntity));

        LelaRemote_SaveProfile((uint8_t)s_curTarget, np);
        closeCfgDialog();
        rebuildTargetBar();
        LelaRemote_Ping((uint8_t)s_curTarget);
        refreshStatusHeader();
    });
}

static void toggleTextBar(bool show) {
    if (!s_kbBox) return;
    if (!show) {
        Tab5Keyboard_SetFocusedTextarea(nullptr);
        lv_obj_add_flag(s_kbBox, LV_OBJ_FLAG_HIDDEN);
        return;
    }
    lv_obj_clear_flag(s_kbBox, LV_OBJ_FLAG_HIDDEN);
    lv_obj_move_foreground(s_kbBox);
    if (s_taText) {
        lv_obj_add_state(s_taText, LV_STATE_FOCUSED);
        Tab5Keyboard_SetFocusedTextarea(s_taText);
        if (s_kb) {
            if (Tab5Keyboard_ShouldHideOsk()) lv_obj_add_flag(s_kb, LV_OBJ_FLAG_HIDDEN);
            else {
                lv_keyboard_set_textarea(s_kb, s_taText);
                lv_obj_clear_flag(s_kb, LV_OBJ_FLAG_HIDDEN);
            }
        }
    }
}

static void cleanupAll() {
    releaseActiveDrags();
    s_airHolding = false;
    s_airPaused = false;
    s_airSendX = 0;
    s_airSendY = 0;
    RemoteBg_AttachKeyboard();
    Tab5Keyboard_SetFocusedTextarea(nullptr);
    if (s_pollTimer) { lv_timer_del(s_pollTimer); s_pollTimer = nullptr; }
    if (s_airTimer)  { lv_timer_del(s_airTimer);  s_airTimer = nullptr; }
    s_overlay = nullptr;
    s_targetBar = nullptr;
    s_lastBarSig = 0xFFFFFFFFu;
    s_targetBarDirty = false;
    s_statusDot = nullptr;
    s_statusLbl = nullptr;
    s_viewTrackpad = nullptr;
    s_viewAir = nullptr;
    s_btnModePad = nullptr;
    s_btnModeAir = nullptr;
    s_btnDragHold = nullptr;
    s_kbBox = nullptr;
    s_taText = nullptr;
    s_kb = nullptr;
    s_cfgOverlay = nullptr;
    s_cfgKb = nullptr;
    s_cfgPanel = nullptr;
    s_discBox = nullptr;
    s_lblAirHeadTitle = nullptr;
    s_lblAirHeadSub = nullptr;
    s_btnAirQuickCal = nullptr;
    s_btnAirLeft = nullptr;
    s_discAirLeft = nullptr;
    s_lblAirLeftIcon = nullptr;
    s_lblAirLeftMain = nullptr;
    s_lblAirLeftSub = nullptr;
    s_btnAirDragLock = nullptr;
    s_discAirDrag = nullptr;
    s_lblAirDragIcon = nullptr;
    s_lblAirDragTitle = nullptr;
    s_lblAirDragSub = nullptr;
    s_btnAirClutch = nullptr;
    s_discAirClutch = nullptr;
    s_lblAirClutchIcon = nullptr;
    s_lblAirClutchTitle = nullptr;
    s_lblAirClutchSub = nullptr;
    s_airCrossDot = nullptr;
    s_airLastDotX = 999;
    s_airLastDotY = 999;
    s_airOptOverlay = nullptr;
    s_optModeBtn[0] = s_optModeBtn[1] = nullptr;
    s_optHorizBtn[0] = s_optHorizBtn[1] = nullptr;
    s_optSensBtn[0] = s_optSensBtn[1] = s_optSensBtn[2] = nullptr;
    s_optTapBtn[0]  = s_optTapBtn[1]  = s_optTapBtn[2]  = nullptr;
    s_optTapStrBtn[0] = s_optTapStrBtn[1] = s_optTapStrBtn[2] = nullptr;
    s_optTapCalBtn  = nullptr;
    s_optInvBtn[0]  = s_optInvBtn[1]  = nullptr;
    s_optBgBtn[0]   = s_optBgBtn[1]   = s_optBgBtn[2] = nullptr;
    s_optBgMuteBtn[0] = s_optBgMuteBtn[1] = nullptr;
    s_optCalSubLbl  = nullptr;
    s_calOverlay = nullptr;
    s_calStepPill[0] = s_calStepPill[1] = s_calStepPill[2] = nullptr;
    s_calStepLbl[0]  = s_calStepLbl[1]  = s_calStepLbl[2]  = nullptr;
    s_calIconLbl = nullptr;
    s_calTitle = nullptr;
    s_calDesc = nullptr;
    s_calBar = nullptr;
    s_calSkipBtn = nullptr;
    s_tapCalOverlay = nullptr;
    s_tapCalDot[0] = s_tapCalDot[1] = s_tapCalDot[2] = nullptr;
    s_tapCalDotLbl[0] = s_tapCalDotLbl[1] = s_tapCalDotLbl[2] = nullptr;
    s_tapCalStatusLbl = nullptr;
    s_tapCalDiagLbl = nullptr;
    s_tapCalBar = nullptr;
    s_airEngine.cancelCalibration();
    s_airEngine.cancelTapCalibration();
    s_airEngine.endHold();
    RemoteBg_OnDialogClosed();
}

} // namespace

bool HaDialogRemotePad::isOpen() {
    return s_overlay != nullptr;
}

void HaDialogRemotePad::close() {
    if (s_overlay && lv_obj_is_valid(s_overlay)) {
        lv_obj_del_async(s_overlay);
    }
    cleanupAll();
}

void HaDialogRemotePad::show(int initialTargetIdx) {
    if (s_overlay) return;
    const int cnt = (int)LelaRemote_Count();
    if (initialTargetIdx >= 0 && initialTargetIdx < cnt) {
        s_curTarget = initialTargetIdx;
    } else {
        const int bgTgt = (int)RemoteBg_GetTarget();
        s_curTarget = (bgTgt >= 0 && bgTgt < cnt) ? bgTgt : 0;
    }
    RemoteBg_SetTarget((uint8_t)s_curTarget);
    s_airMode = false;
    s_dragHeld = false;
    s_airHolding = false;
    s_airPaused = false;
    s_airClickDown = false;
    s_airHoldDragSent = false;
    s_airDblClickDueMs = 0;
    s_lastBarSig = 0xFFFFFFFFu;
    s_targetBarDirty = false;

    const UiColors& c = UiTheme::c();

    s_overlay = lv_obj_create(lv_layer_top());
    lv_obj_set_size(s_overlay, 1280, 720);
    lv_obj_set_style_bg_color(s_overlay, c.bg, 0);
    lv_obj_set_style_bg_opa(s_overlay, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(s_overlay, 0, 0);
    lv_obj_set_style_pad_all(s_overlay, 0, 0);
    lv_obj_clear_flag(s_overlay, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_event_cb(s_overlay, [](lv_event_t* e) {
        if (lv_event_get_target(e) == s_overlay) cleanupAll();
    }, LV_EVENT_DELETE, NULL);

    // --- Kopfzeile ---
    lv_obj_t* top = lv_obj_create(s_overlay);
    lv_obj_set_size(top, 1280, 70);
    lv_obj_align(top, LV_ALIGN_TOP_MID, 0, 0);
    lv_obj_set_style_bg_color(top, c.side, 0);
    lv_obj_set_style_border_width(top, 0, 0);
    lv_obj_set_style_pad_hor(top, 12, 0);
    lv_obj_set_style_pad_ver(top, 4, 0);
    lv_obj_clear_flag(top, LV_OBJ_FLAG_SCROLLABLE);

    s_targetBar = lv_obj_create(top);
    lv_obj_set_size(s_targetBar, 500, 56);
    lv_obj_align(s_targetBar, LV_ALIGN_LEFT_MID, 0, 0);
    lv_obj_set_style_bg_opa(s_targetBar, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_targetBar, 0, 0);
    lv_obj_set_style_pad_all(s_targetBar, 0, 0);
    lv_obj_set_style_pad_column(s_targetBar, 8, 0);
    lv_obj_set_flex_flow(s_targetBar, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(s_targetBar, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_scroll_dir(s_targetBar, LV_DIR_HOR);
    lv_obj_clear_flag(s_targetBar, LV_OBJ_FLAG_SCROLL_ELASTIC | LV_OBJ_FLAG_SCROLL_MOMENTUM);

    s_statusDot = lv_obj_create(top);
    lv_obj_set_size(s_statusDot, 12, 12);
    lv_obj_set_style_radius(s_statusDot, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_border_width(s_statusDot, 0, 0);
    lv_obj_align(s_statusDot, LV_ALIGN_LEFT_MID, 518, 0);

    s_statusLbl = lv_label_create(top);
    lv_obj_set_width(s_statusLbl, 210);
    lv_label_set_long_mode(s_statusLbl, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_font(s_statusLbl, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_statusLbl, c.muted, 0);
    lv_obj_align(s_statusLbl, LV_ALIGN_LEFT_MID, 536, 0);

    lv_obj_t* btnCfg = makeActionBtn(top, LV_SYMBOL_SETTINGS, &lv_font_montserrat_20, 0, [](lv_event_t*) {
        playToneI2S(800, 40, true);
        openConfigDialog();
    });
    lv_obj_set_size(btnCfg, 64, 54);
    lv_obj_align(btnCfg, LV_ALIGN_RIGHT_MID, -410, 0);
    lv_obj_set_ext_click_area(btnCfg, 8);

    s_btnModePad = makeActionBtn(top, tr(StrId::HaRemoteTrackpad), &lv_font_montserrat_16, 0, [](lv_event_t*) {
        playToneI2S(800, 30, true);
        setAirMode(false);
    });
    lv_obj_set_size(s_btnModePad, 120, 54);
    lv_obj_align(s_btnModePad, LV_ALIGN_RIGHT_MID, -274, 0);
    lv_obj_set_ext_click_area(s_btnModePad, 5);

    s_btnModeAir = makeActionBtn(top, tr(StrId::HaRemoteAirMouse), &lv_font_montserrat_16, 0, [](lv_event_t*) {
        playToneI2S(800, 30, true);
        setAirMode(true);
    });
    lv_obj_set_size(s_btnModeAir, 120, 54);
    lv_obj_align(s_btnModeAir, LV_ALIGN_RIGHT_MID, -142, 0);
    lv_obj_set_ext_click_area(s_btnModeAir, 5);

    lv_obj_t* btnKbd = makeActionBtn(top, LV_SYMBOL_KEYBOARD, &lv_font_montserrat_20, 0, [](lv_event_t*) {
        playToneI2S(800, 30, true);
        const bool vis = s_kbBox && !lv_obj_has_flag(s_kbBox, LV_OBJ_FLAG_HIDDEN);
        toggleTextBar(!vis);
    });
    lv_obj_set_size(btnKbd, 58, 54);
    lv_obj_align(btnKbd, LV_ALIGN_RIGHT_MID, -72, 0);
    lv_obj_set_ext_click_area(btnKbd, 5);

    lv_obj_t* btnClose = makeActionBtn(top, LV_SYMBOL_CLOSE, &lv_font_montserrat_24, 0xAA0000, [](lv_event_t*) {
        playToneI2S(600, 60, true);
        HaDialogRemotePad::close();
    });
    lv_obj_set_size(btnClose, 60, 54);
    lv_obj_align(btnClose, LV_ALIGN_RIGHT_MID, 0, 0);
    lv_obj_set_ext_click_area(btnClose, 5);

    // --- Linke Hauptflaeche (820 x 624) ---
    lv_obj_t* mainHost = lv_obj_create(s_overlay);
    lv_obj_set_size(mainHost, 824, 628);
    lv_obj_set_pos(mainHost, 16, 78);
    lv_obj_set_style_bg_opa(mainHost, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(mainHost, 0, 0);
    lv_obj_set_style_pad_all(mainHost, 0, 0);
    lv_obj_clear_flag(mainHost, LV_OBJ_FLAG_SCROLLABLE);

    // 1) Trackpad-Ansicht
    s_viewTrackpad = lv_obj_create(mainHost);
    lv_obj_set_size(s_viewTrackpad, 824, 628);
    lv_obj_set_style_bg_opa(s_viewTrackpad, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_viewTrackpad, 0, 0);
    lv_obj_set_style_pad_all(s_viewTrackpad, 0, 0);
    lv_obj_clear_flag(s_viewTrackpad, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* pad = lv_obj_create(s_viewTrackpad);
    lv_obj_set_size(pad, 738, 554);
    lv_obj_set_pos(pad, 0, 0);
    lv_obj_set_style_bg_color(pad, c.surface, 0);
    lv_obj_set_style_border_color(pad, HaTheme::cardBorder(), 0);
    lv_obj_set_style_border_width(pad, 2, 0);
    lv_obj_set_style_radius(pad, 20, 0);
    lv_obj_clear_flag(pad, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_add_flag(pad, LV_OBJ_FLAG_CLICKABLE);

    lv_obj_t* padHint = lv_label_create(pad);
    lv_label_set_text(padHint, "Touchpad · Ziehen = Maus · Tippen = Linksklick");
    lv_obj_set_style_text_font(padHint, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(padHint, c.muted, 0);
    lv_obj_align(padHint, LV_ALIGN_CENTER, 0, 0);

    lv_obj_add_event_cb(pad, [](lv_event_t* e) {
        const lv_event_code_t code = lv_event_get_code(e);
        lv_indev_t* indev = lv_indev_get_act();
        lv_point_t pt = {0, 0};
        if (indev) lv_indev_get_point(indev, &pt);

        if (code == LV_EVENT_PRESSED) {
            s_padDown = true;
            s_padMoved = false;
            s_padDownMs = millis();
            s_padStartPt = pt;
            s_padLastPt = pt;
            s_padAccX = 0.0f;
            s_padAccY = 0.0f;
            s_padLastSendMs = millis();
        } else if (code == LV_EVENT_PRESSING && s_padDown) {
            const int rdx = pt.x - s_padLastPt.x;
            const int rdy = pt.y - s_padLastPt.y;
            s_padLastPt = pt;
            if (abs(pt.x - s_padStartPt.x) > 10 || abs(pt.y - s_padStartPt.y) > 10) s_padMoved = true;

            const float dist = sqrtf((float)(rdx * rdx + rdy * rdy));
            const float gain = (dist > 14.0f) ? 2.4f : 1.65f;
            s_padAccX += rdx * gain;
            s_padAccY += rdy * gain;

            const uint32_t now = millis();
            if (now - s_padLastSendMs >= 16) {
                const int mx = (int)s_padAccX;
                const int my = (int)s_padAccY;
                s_padAccX -= mx;
                s_padAccY -= my;
                if (mx != 0 || my != 0) LelaRemote_SendMove((uint8_t)s_curTarget, mx, my);
                s_padLastSendMs = now;
            }
        } else if (code == LV_EVENT_RELEASED && s_padDown) {
            s_padDown = false;
            const int mx = (int)s_padAccX;
            const int my = (int)s_padAccY;
            if (mx != 0 || my != 0) LelaRemote_SendMove((uint8_t)s_curTarget, mx, my);
            if (!s_padMoved && (millis() - s_padDownMs < 240)) {
                playToneI2S(900, 15, true);
                LelaRemote_SendClick((uint8_t)s_curTarget, 0, 0);
            }
        }
    }, LV_EVENT_ALL, NULL);

    // Scroll-Streifen rechts neben Pad
    lv_obj_t* sstrip = lv_obj_create(s_viewTrackpad);
    lv_obj_set_size(sstrip, 74, 554);
    lv_obj_set_pos(sstrip, 750, 0);
    lv_obj_set_style_bg_color(sstrip, c.surface, 0);
    lv_obj_set_style_border_color(sstrip, HaTheme::cardBorder(), 0);
    lv_obj_set_style_border_width(sstrip, 2, 0);
    lv_obj_set_style_radius(sstrip, 18, 0);
    lv_obj_clear_flag(sstrip, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_add_flag(sstrip, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_t* slbl = lv_label_create(sstrip);
    lv_label_set_text(slbl, LV_SYMBOL_UP "\n\nS\nc\nr\no\nl\nl\n\n" LV_SYMBOL_DOWN);
    lv_obj_set_style_text_align(slbl, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(slbl, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(slbl, c.muted, 0);
    lv_obj_center(slbl);
    lv_obj_add_event_cb(sstrip, [](lv_event_t* e) {
        const lv_event_code_t code = lv_event_get_code(e);
        lv_indev_t* indev = lv_indev_get_act();
        lv_point_t pt = {0, 0};
        if (indev) lv_indev_get_point(indev, &pt);
        if (code == LV_EVENT_PRESSED) {
            s_scrollLastPt = pt;
            s_scrollAccY = 0;
        } else if (code == LV_EVENT_PRESSING) {
            s_scrollAccY += (pt.y - s_scrollLastPt.y);
            s_scrollLastPt = pt;
            while (s_scrollAccY >= 28) {
                LelaRemote_SendScroll((uint8_t)s_curTarget, 0, -1);
                s_scrollAccY -= 28;
            }
            while (s_scrollAccY <= -28) {
                LelaRemote_SendScroll((uint8_t)s_curTarget, 0, 1);
                s_scrollAccY += 28;
            }
        }
    }, LV_EVENT_ALL, NULL);

    // Maustasten unterhalb
    lv_obj_t* bLeft = makeActionBtn(s_viewTrackpad, "Linksklick", &lv_font_montserrat_20, 0, [](lv_event_t*) {
        playToneI2S(900, 15, true);
        LelaRemote_SendClick((uint8_t)s_curTarget, 0, 0);
    });
    lv_obj_set_size(bLeft, 250, 60); lv_obj_set_pos(bLeft, 0, 566);

    s_btnDragHold = makeActionBtn(s_viewTrackpad, "Drag halten", &lv_font_montserrat_16, 0, [](lv_event_t*) {
        s_dragHeld = !s_dragHeld;
        playToneI2S(s_dragHeld ? 950 : 650, 25, true);
        LelaRemote_SendClick((uint8_t)s_curTarget, 0, s_dragHeld ? 1 : 2);
        const UiColors& uc = UiTheme::c();
        lv_obj_set_style_bg_color(s_btnDragHold, s_dragHeld ? uc.accent : HaTheme::control(), 0);
        lv_obj_set_style_text_color(s_btnDragHold, s_dragHeld ? uc.onPrimary : uc.text, 0);
    });
    lv_obj_set_size(s_btnDragHold, 160, 60); lv_obj_set_pos(s_btnDragHold, 264, 566);

    lv_obj_t* bMid = makeActionBtn(s_viewTrackpad, "Mitte", &lv_font_montserrat_16, 0, [](lv_event_t*) {
        playToneI2S(850, 15, true);
        LelaRemote_SendClick((uint8_t)s_curTarget, 2, 0);
    });
    lv_obj_set_size(bMid, 120, 60); lv_obj_set_pos(bMid, 438, 566);

    lv_obj_t* bRight = makeActionBtn(s_viewTrackpad, "Rechtsklick", &lv_font_montserrat_20, 0, [](lv_event_t*) {
        playToneI2S(750, 15, true);
        LelaRemote_SendClick((uint8_t)s_curTarget, 1, 0);
    });
    lv_obj_set_size(bRight, 252, 60); lv_obj_set_pos(bRight, 572, 566);

    // 2) Air-Mouse Ansicht (Modernes Bento-Raster + Options-Sheet + 3-Schritt-Kalibrierung)
    s_viewAir = lv_obj_create(mainHost);
    lv_obj_set_size(s_viewAir, 824, 628);
    lv_obj_set_style_bg_opa(s_viewAir, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_viewAir, 0, 0);
    lv_obj_set_style_pad_all(s_viewAir, 0, 0);
    lv_obj_clear_flag(s_viewAir, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_flag(s_viewAir, LV_OBJ_FLAG_HIDDEN);

    const bool imuOk = M5.Imu.isEnabled();

    // --- Ruhige Status-Kopfkarte (824 x 56 px) ---
    lv_obj_t* headCard = lv_obj_create(s_viewAir);
    lv_obj_set_size(headCard, 824, 56);
    lv_obj_set_pos(headCard, 0, 0);
    lv_obj_set_style_bg_color(headCard, c.surface, 0);
    lv_obj_set_style_bg_opa(headCard, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(headCard, c.divider, 0);
    lv_obj_set_style_border_width(headCard, 1, 0);
    lv_obj_set_style_radius(headCard, 18, 0);
    lv_obj_set_style_pad_all(headCard, 0, 0);
    lv_obj_clear_flag(headCard, LV_OBJ_FLAG_CLICKABLE | LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* crossBg = lv_obj_create(headCard);
    lv_obj_set_size(crossBg, 36, 36);
    lv_obj_set_pos(crossBg, 14, 10);
    lv_obj_set_style_radius(crossBg, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(crossBg, c.bg, 0);
    lv_obj_set_style_border_color(crossBg, c.divider, 0);
    lv_obj_set_style_border_width(crossBg, 1, 0);
    lv_obj_set_style_pad_all(crossBg, 0, 0);
    lv_obj_clear_flag(crossBg, LV_OBJ_FLAG_CLICKABLE | LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* hLine = lv_obj_create(crossBg);
    lv_obj_set_size(hLine, 26, 1);
    lv_obj_center(hLine);
    lv_obj_set_style_bg_color(hLine, c.divider, 0);
    lv_obj_set_style_border_width(hLine, 0, 0);
    lv_obj_clear_flag(hLine, LV_OBJ_FLAG_CLICKABLE);

    lv_obj_t* vLine = lv_obj_create(crossBg);
    lv_obj_set_size(vLine, 1, 26);
    lv_obj_center(vLine);
    lv_obj_set_style_bg_color(vLine, c.divider, 0);
    lv_obj_set_style_border_width(vLine, 0, 0);
    lv_obj_clear_flag(vLine, LV_OBJ_FLAG_CLICKABLE);

    s_airCrossDot = lv_obj_create(crossBg);
    lv_obj_set_size(s_airCrossDot, 8, 8);
    lv_obj_set_style_radius(s_airCrossDot, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(s_airCrossDot, c.primary, 0);
    lv_obj_set_style_border_width(s_airCrossDot, 0, 0);
    lv_obj_clear_flag(s_airCrossDot, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_align(s_airCrossDot, LV_ALIGN_CENTER, 0, 0);

    s_lblAirHeadTitle = lv_label_create(headCard);
    lv_obj_set_pos(s_lblAirHeadTitle, 62, 8);
    lv_obj_set_style_text_font(s_lblAirHeadTitle, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_lblAirHeadTitle, c.text, 0);

    s_lblAirHeadSub = lv_label_create(headCard);
    lv_obj_set_pos(s_lblAirHeadSub, 62, 30);
    lv_obj_set_width(s_lblAirHeadSub, 450);
    lv_label_set_long_mode(s_lblAirHeadSub, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_font(s_lblAirHeadSub, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(s_lblAirHeadSub, c.muted, 0);

    s_btnAirQuickCal = makeActionBtn(headCard, "Kalibrieren", &lv_font_montserrat_14, 0, [](lv_event_t*) {
        playToneI2S(850, 30, true);
        openAirCalibDialog();
    });
    lv_obj_set_size(s_btnAirQuickCal, 136, 44);
    lv_obj_set_style_radius(s_btnAirQuickCal, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(s_btnAirQuickCal, c.warnBg, 0);
    lv_obj_set_style_text_color(s_btnAirQuickCal, c.warn, 0);
    lv_obj_set_style_border_color(s_btnAirQuickCal, c.warn, 0);
    lv_obj_set_style_border_width(s_btnAirQuickCal, 1, 0);
    lv_obj_align(s_btnAirQuickCal, LV_ALIGN_TOP_RIGHT, -172, 6);
    lv_obj_set_ext_click_area(s_btnAirQuickCal, 6);

    lv_obj_t* btnAirOpts = makeActionBtn(headCard, LV_SYMBOL_SETTINGS "  Optionen", &lv_font_montserrat_14, 0, [](lv_event_t*) {
        playToneI2S(800, 20, true);
        openAirOptionsDialog();
    });
    lv_obj_set_size(btnAirOpts, 150, 44);
    lv_obj_set_style_radius(btnAirOpts, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(btnAirOpts, c.surface2, 0);
    lv_obj_set_style_text_color(btnAirOpts, c.text, 0);
    lv_obj_align(btnAirOpts, LV_ALIGN_TOP_RIGHT, -8, 6);
    lv_obj_set_ext_click_area(btnAirOpts, 6);

    // --- Reihe 1 (y = 70, h = 272): Hero Linksklick + Rechtsklick ---
    s_btnAirLeft = makeBentoCard(s_viewAir, 0, 70, 526, 272, 22);
    lv_obj_set_style_bg_color(s_btnAirLeft, c.primary, LV_STATE_PRESSED);

    s_discAirLeft = makeIconDisc(s_btnAirLeft, 56, lv_color_mix(c.primary, c.surface, 60),
                                 LV_SYMBOL_OK, c.primary, &lv_font_montserrat_24, &s_lblAirLeftIcon);
    lv_obj_align(s_discAirLeft, LV_ALIGN_CENTER, 0, -42);

    s_lblAirLeftMain = lv_label_create(s_btnAirLeft);
    lv_label_set_text(s_lblAirLeftMain, "Linksklick");
    lv_obj_set_style_text_font(s_lblAirLeftMain, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(s_lblAirLeftMain, c.text, 0);
    lv_obj_align(s_lblAirLeftMain, LV_ALIGN_CENTER, 0, 14);

    s_lblAirLeftSub = lv_label_create(s_btnAirLeft);
    lv_label_set_text(s_lblAirLeftSub, "Tippen für Klick  ·  Halten für Drag & Drop");
    lv_obj_set_style_text_font(s_lblAirLeftSub, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(s_lblAirLeftSub, c.muted, 0);
    lv_obj_align(s_lblAirLeftSub, LV_ALIGN_CENTER, 0, 48);

    lv_obj_add_event_cb(s_btnAirLeft, [](lv_event_t* e) {
        const lv_event_code_t code = lv_event_get_code(e);
        if (code == LV_EVENT_PRESSED) {
            s_airEngine.freezeCursorMs(90);
            s_airClickDown = true;
            s_airHoldDragSent = false;
            s_airClickDownMs = millis();
        } else if (code == LV_EVENT_RELEASED) {
            const bool wasHoldDrag = s_airHoldDragSent;
            s_airClickDown = false;
            s_airHoldDragSent = false;
            if (wasHoldDrag) {
                playToneI2S(650, 25, true);
                LelaRemote_SendClick((uint8_t)s_curTarget, 0, 2);
                updateAirUiButtons();
            } else if (s_dragHeld) {
                s_dragHeld = false;
                playToneI2S(650, 25, true);
                LelaRemote_SendClick((uint8_t)s_curTarget, 0, 2);
                updateAirUiButtons();
            } else {
                playToneI2S(900, 15, true);
                LelaRemote_SendClick((uint8_t)s_curTarget, 0, 0);
            }
        } else if (code == LV_EVENT_PRESS_LOST) {
            if (s_airHoldDragSent) {
                LelaRemote_SendClick((uint8_t)s_curTarget, 0, 2);
            }
            s_airClickDown = false;
            s_airHoldDragSent = false;
            updateAirUiButtons();
        }
    }, LV_EVENT_ALL, NULL);

    lv_obj_t* btnAirRight = makeBentoCard(s_viewAir, 540, 70, 284, 272, 22);
    lv_obj_t* discRight = makeIconDisc(btnAirRight, 50, c.surface2, LV_SYMBOL_LIST, c.text, &lv_font_montserrat_20);
    lv_obj_align(discRight, LV_ALIGN_CENTER, 0, -38);
    lv_obj_t* lblRightT = lv_label_create(btnAirRight);
    lv_label_set_text(lblRightT, "Rechtsklick");
    lv_obj_set_style_text_font(lblRightT, &lv_font_montserrat_20, 0);
    lv_obj_set_style_text_color(lblRightT, c.text, 0);
    lv_obj_align(lblRightT, LV_ALIGN_CENTER, 0, 16);
    lv_obj_t* lblRightS = lv_label_create(btnAirRight);
    lv_label_set_text(lblRightS, "Kontextmenü");
    lv_obj_set_style_text_font(lblRightS, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(lblRightS, c.muted, 0);
    lv_obj_align(lblRightS, LV_ALIGN_CENTER, 0, 44);
    lv_obj_add_event_cb(btnAirRight, [](lv_event_t* e) {
        const lv_event_code_t code = lv_event_get_code(e);
        if (code == LV_EVENT_PRESSED) {
            s_airEngine.freezeCursorMs(90);
        } else if (code == LV_EVENT_CLICKED) {
            playToneI2S(750, 15, true);
            LelaRemote_SendClick((uint8_t)s_curTarget, 1, 0);
        }
    }, LV_EVENT_ALL, NULL);

    // --- Reihe 2 (y = 356, h = 272): Doppelklick + Drag/Clutch + Scrollen ---
    lv_obj_t* btnAirDbl = makeBentoCard(s_viewAir, 0, 356, 256, 272, 22);
    lv_obj_t* discDbl = makeIconDisc(btnAirDbl, 50, c.surface2, LV_SYMBOL_PLUS, c.text, &lv_font_montserrat_20);
    lv_obj_align(discDbl, LV_ALIGN_CENTER, 0, -38);
    lv_obj_t* lblDblT = lv_label_create(btnAirDbl);
    lv_label_set_text(lblDblT, "Doppelklick");
    lv_obj_set_style_text_font(lblDblT, &lv_font_montserrat_20, 0);
    lv_obj_set_style_text_color(lblDblT, c.text, 0);
    lv_obj_align(lblDblT, LV_ALIGN_CENTER, 0, 16);
    lv_obj_t* lblDblS = lv_label_create(btnAirDbl);
    lv_label_set_text(lblDblS, "1x Tippen");
    lv_obj_set_style_text_font(lblDblS, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(lblDblS, c.muted, 0);
    lv_obj_align(lblDblS, LV_ALIGN_CENTER, 0, 44);
    lv_obj_add_event_cb(btnAirDbl, [](lv_event_t* e) {
        const lv_event_code_t code = lv_event_get_code(e);
        if (code == LV_EVENT_PRESSED) {
            s_airEngine.freezeCursorMs(170);
        } else if (code == LV_EVENT_CLICKED) {
            playToneI2S(950, 15, true);
            LelaRemote_SendClick((uint8_t)s_curTarget, 0, 0);
            s_airDblClickDueMs = millis() + 70;
        }
    }, LV_EVENT_ALL, NULL);

    // Mitte oben: Drag halten
    s_btnAirDragLock = makeBentoCard(s_viewAir, 270, 356, 256, 129, 20);
    s_discAirDrag = makeIconDisc(s_btnAirDragLock, 40, c.surface2, LV_SYMBOL_COPY, c.text, &lv_font_montserrat_16, &s_lblAirDragIcon);
    lv_obj_align(s_discAirDrag, LV_ALIGN_LEFT_MID, 18, 0);
    s_lblAirDragTitle = lv_label_create(s_btnAirDragLock);
    lv_obj_set_pos(s_lblAirDragTitle, 72, 38);
    lv_obj_set_style_text_font(s_lblAirDragTitle, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_lblAirDragTitle, c.text, 0);
    s_lblAirDragSub = lv_label_create(s_btnAirDragLock);
    lv_obj_set_pos(s_lblAirDragSub, 72, 66);
    lv_obj_set_style_text_font(s_lblAirDragSub, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(s_lblAirDragSub, c.muted, 0);
    lv_obj_add_event_cb(s_btnAirDragLock, [](lv_event_t* e) {
        const lv_event_code_t code = lv_event_get_code(e);
        if (code == LV_EVENT_PRESSED) {
            s_airEngine.freezeCursorMs(90);
        } else if (code == LV_EVENT_CLICKED) {
            s_dragHeld = !s_dragHeld;
            playToneI2S(s_dragHeld ? 950 : 650, 25, true);
            LelaRemote_SendClick((uint8_t)s_curTarget, 0, s_dragHeld ? 1 : 2);
            updateAirUiButtons();
        }
    }, LV_EVENT_ALL, NULL);

    // Mitte unten: Zeiger aktiv/Pause bzw. Taste halten
    s_btnAirClutch = makeBentoCard(s_viewAir, 270, 499, 256, 129, 20);
    s_discAirClutch = makeIconDisc(s_btnAirClutch, 40, c.ok, LV_SYMBOL_PAUSE, c.onPrimary, &lv_font_montserrat_16, &s_lblAirClutchIcon);
    lv_obj_align(s_discAirClutch, LV_ALIGN_LEFT_MID, 18, 0);
    s_lblAirClutchTitle = lv_label_create(s_btnAirClutch);
    lv_obj_set_pos(s_lblAirClutchTitle, 72, 38);
    lv_obj_set_style_text_font(s_lblAirClutchTitle, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_lblAirClutchTitle, c.text, 0);
    s_lblAirClutchSub = lv_label_create(s_btnAirClutch);
    lv_obj_set_pos(s_lblAirClutchSub, 72, 66);
    lv_obj_set_style_text_font(s_lblAirClutchSub, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(s_lblAirClutchSub, c.muted, 0);
    lv_obj_add_event_cb(s_btnAirClutch, [](lv_event_t* e) {
        const lv_event_code_t code = lv_event_get_code(e);
        if (s_airEngine.getFreeMode()) {
            if (code == LV_EVENT_CLICKED) {
                s_airPaused = !s_airPaused;
                playToneI2S(s_airPaused ? 650 : 900, 20, true);
                if (!s_airPaused) s_airEngine.beginHold();
                else              s_airEngine.endHold();
                updateAirUiButtons();
            }
        } else {
            if (code == LV_EVENT_PRESSED) {
                s_airHolding = true;
                s_airEngine.beginHold();
                updateAirUiButtons();
            } else if (code == LV_EVENT_RELEASED || code == LV_EVENT_PRESS_LOST) {
                s_airHolding = false;
                s_airEngine.endHold();
                updateAirUiButtons();
            }
        }
    }, LV_EVENT_ALL, NULL);

    // Rechts unten: Ruhige Scroll-Kachel mit Track-Indikator
    lv_obj_t* airScrollPad = lv_obj_create(s_viewAir);
    lv_obj_set_size(airScrollPad, 284, 272);
    lv_obj_set_pos(airScrollPad, 540, 356);
    lv_obj_set_style_bg_color(airScrollPad, c.surface, 0);
    lv_obj_set_style_bg_opa(airScrollPad, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(airScrollPad, c.divider, 0);
    lv_obj_set_style_border_width(airScrollPad, 1, 0);
    lv_obj_set_style_radius(airScrollPad, 22, 0);
    lv_obj_set_style_pad_all(airScrollPad, 0, 0);
    lv_obj_clear_flag(airScrollPad, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_add_flag(airScrollPad, LV_OBJ_FLAG_CLICKABLE);

    lv_obj_t* scrTrack = lv_obj_create(airScrollPad);
    lv_obj_set_size(scrTrack, 6, 176);
    lv_obj_align(scrTrack, LV_ALIGN_RIGHT_MID, -22, 0);
    lv_obj_set_style_bg_color(scrTrack, c.surface2, 0);
    lv_obj_set_style_border_width(scrTrack, 0, 0);
    lv_obj_set_style_radius(scrTrack, LV_RADIUS_CIRCLE, 0);
    lv_obj_clear_flag(scrTrack, LV_OBJ_FLAG_CLICKABLE);

    lv_obj_t* scrUp = lv_label_create(airScrollPad);
    lv_label_set_text(scrUp, LV_SYMBOL_UP);
    lv_obj_set_style_text_font(scrUp, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(scrUp, c.muted, 0);
    lv_obj_align(scrUp, LV_ALIGN_TOP_MID, 0, 18);

    lv_obj_t* scrDn = lv_label_create(airScrollPad);
    lv_label_set_text(scrDn, LV_SYMBOL_DOWN);
    lv_obj_set_style_text_font(scrDn, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(scrDn, c.muted, 0);
    lv_obj_align(scrDn, LV_ALIGN_BOTTOM_MID, 0, -18);

    lv_obj_t* scrTitle = lv_label_create(airScrollPad);
    lv_label_set_text(scrTitle, "Scrollen");
    lv_obj_set_style_text_font(scrTitle, &lv_font_montserrat_20, 0);
    lv_obj_set_style_text_color(scrTitle, c.text, 0);
    lv_obj_align(scrTitle, LV_ALIGN_CENTER, -8, -10);

    lv_obj_t* scrSub = lv_label_create(airScrollPad);
    lv_label_set_text(scrSub, "Wischen oder tippen");
    lv_obj_set_style_text_font(scrSub, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(scrSub, c.muted, 0);
    lv_obj_align(scrSub, LV_ALIGN_CENTER, -8, 18);

    lv_obj_add_event_cb(airScrollPad, [](lv_event_t* e) {
        const lv_event_code_t code = lv_event_get_code(e);
        lv_indev_t* indev = lv_indev_get_act();
        lv_point_t pt = {0, 0};
        if (indev) lv_indev_get_point(indev, &pt);
        if (code == LV_EVENT_PRESSED) {
            s_airEngine.freezeCursorMs(90);
            s_airScrollStartPt = pt;
            s_airScrollLastPt = pt;
            s_airScrollAccY = 0;
            s_airScrollDownMs = millis();
            s_airScrollMoved = false;
        } else if (code == LV_EVENT_PRESSING) {
            if (abs(pt.y - s_airScrollStartPt.y) > 12) s_airScrollMoved = true;
            s_airScrollAccY += (pt.y - s_airScrollLastPt.y);
            s_airScrollLastPt = pt;
            while (s_airScrollAccY >= 24) {
                LelaRemote_SendScroll((uint8_t)s_curTarget, 0, -1);
                s_airScrollAccY -= 24;
            }
            while (s_airScrollAccY <= -24) {
                LelaRemote_SendScroll((uint8_t)s_curTarget, 0, 1);
                s_airScrollAccY += 24;
            }
        } else if (code == LV_EVENT_RELEASED && !s_airScrollMoved && (millis() - s_airScrollDownMs < 220)) {
            lv_area_t coords = {0, 0, 0, 0};
            lv_obj_get_coords(lv_event_get_target(e), &coords);
            const int midY = (coords.y1 + coords.y2) / 2;
            playToneI2S(850, 15, true);
            LelaRemote_SendScroll((uint8_t)s_curTarget, 0, (pt.y < midY) ? 3 : -3);
        }
    }, LV_EVENT_ALL, NULL);

    updateAirUiButtons();

    // --- Rechte Bedienspalte (412 x 628) ---
    lv_obj_t* rpanel = lv_obj_create(s_overlay);
    lv_obj_set_size(rpanel, 412, 628);
    lv_obj_set_pos(rpanel, 852, 78);
    lv_obj_set_style_bg_color(rpanel, c.surface, 0);
    lv_obj_set_style_border_color(rpanel, HaTheme::cardBorder(), 0);
    lv_obj_set_style_border_width(rpanel, 2, 0);
    lv_obj_set_style_radius(rpanel, 20, 0);
    lv_obj_set_style_pad_all(rpanel, 14, 0);
    lv_obj_clear_flag(rpanel, LV_OBJ_FLAG_SCROLLABLE);

    auto sendNamedCb = [](lv_event_t* e) {
        playToneI2S(800, 20, true);
        LelaRemote_SendKey((uint8_t)s_curTarget, (const char*)lv_event_get_user_data(e));
    };

    // D-Pad (oberer Bereich)
    lv_obj_t* bUp = makeActionBtn(rpanel, LV_SYMBOL_UP, &lv_font_montserrat_24, 0, sendNamedCb, (void*)"up");
    lv_obj_set_size(bUp, 118, 76); lv_obj_set_pos(bUp, 132, 4);

    lv_obj_t* bLt = makeActionBtn(rpanel, LV_SYMBOL_LEFT, &lv_font_montserrat_24, 0, sendNamedCb, (void*)"left");
    lv_obj_set_size(bLt, 118, 76); lv_obj_set_pos(bLt, 4, 90);

    lv_obj_t* bOk = makeActionBtn(rpanel, "OK", &lv_font_montserrat_24, 0x0EA5E9, sendNamedCb, (void*)"ok");
    lv_obj_set_size(bOk, 118, 76); lv_obj_set_pos(bOk, 132, 90);

    lv_obj_t* bRt = makeActionBtn(rpanel, LV_SYMBOL_RIGHT, &lv_font_montserrat_24, 0, sendNamedCb, (void*)"right");
    lv_obj_set_size(bRt, 118, 76); lv_obj_set_pos(bRt, 260, 90);

    lv_obj_t* bDn = makeActionBtn(rpanel, LV_SYMBOL_DOWN, &lv_font_montserrat_24, 0, sendNamedCb, (void*)"down");
    lv_obj_set_size(bDn, 118, 76); lv_obj_set_pos(bDn, 132, 176);

    // Navigation (Zurueck / Home / Menue)
    lv_obj_t* bBk = makeActionBtn(rpanel, LV_SYMBOL_LEFT " Zurück", &lv_font_montserrat_16, 0, sendNamedCb, (void*)"back");
    lv_obj_set_size(bBk, 118, 64); lv_obj_set_pos(bBk, 4, 286);

    lv_obj_t* bHm = makeActionBtn(rpanel, LV_SYMBOL_HOME " Home", &lv_font_montserrat_16, 0, sendNamedCb, (void*)"home");
    lv_obj_set_size(bHm, 118, 64); lv_obj_set_pos(bHm, 132, 286);

    lv_obj_t* bMn = makeActionBtn(rpanel, LV_SYMBOL_LIST " Menü", &lv_font_montserrat_16, 0, sendNamedCb, (void*)"menu");
    lv_obj_set_size(bMn, 118, 64); lv_obj_set_pos(bMn, 260, 286);

    // Lautstaerke
    lv_obj_t* bVd = makeActionBtn(rpanel, LV_SYMBOL_VOLUME_MID " -", &lv_font_montserrat_20, 0, sendNamedCb, (void*)"vol_down");
    lv_obj_set_size(bVd, 118, 72); lv_obj_set_pos(bVd, 4, 384);

    lv_obj_t* bMt = makeActionBtn(rpanel, LV_SYMBOL_MUTE, &lv_font_montserrat_20, 0, sendNamedCb, (void*)"mute");
    lv_obj_set_size(bMt, 118, 72); lv_obj_set_pos(bMt, 132, 384);

    lv_obj_t* bVu = makeActionBtn(rpanel, LV_SYMBOL_VOLUME_MAX " +", &lv_font_montserrat_20, 0, sendNamedCb, (void*)"vol_up");
    lv_obj_set_size(bVu, 118, 72); lv_obj_set_pos(bVu, 260, 384);

    // Medien
    lv_obj_t* bPv = makeActionBtn(rpanel, LV_SYMBOL_PREV, &lv_font_montserrat_20, 0, sendNamedCb, (void*)"prev");
    lv_obj_set_size(bPv, 118, 76); lv_obj_set_pos(bPv, 4, 476);

    lv_obj_t* bPp = makeActionBtn(rpanel, LV_SYMBOL_PLAY "/" LV_SYMBOL_PAUSE, &lv_font_montserrat_20, 0x27AE60, sendNamedCb, (void*)"play_pause");
    lv_obj_set_size(bPp, 118, 76); lv_obj_set_pos(bPp, 132, 476);

    lv_obj_t* bNx = makeActionBtn(rpanel, LV_SYMBOL_NEXT, &lv_font_montserrat_20, 0, sendNamedCb, (void*)"next");
    lv_obj_set_size(bNx, 118, 76); lv_obj_set_pos(bNx, 260, 476);

    // --- Eingeklappte On-Screen-Texteingabe ---
    s_kbBox = lv_obj_create(s_overlay);
    lv_obj_set_size(s_kbBox, 1280, 410);
    lv_obj_align(s_kbBox, LV_ALIGN_BOTTOM_MID, 0, 0);
    lv_obj_set_style_bg_color(s_kbBox, c.side, 0);
    lv_obj_set_style_border_width(s_kbBox, 0, 0);
    lv_obj_set_style_pad_all(s_kbBox, 10, 0);
    lv_obj_clear_flag(s_kbBox, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_flag(s_kbBox, LV_OBJ_FLAG_HIDDEN);

    s_taText = UIHelper::createTextarea(s_kbBox, 820, 56, LV_ALIGN_TOP_LEFT, 10, 4, "", "Text eingeben...", true);
    lv_obj_set_style_text_font(s_taText, &lv_font_montserrat_20, 0);

    lv_obj_t* bSend = makeActionBtn(s_kbBox, "Senden", &lv_font_montserrat_20, 0x27AE60, [](lv_event_t*) {
        const char* txt = lv_textarea_get_text(s_taText);
        if (txt && txt[0]) {
            LelaRemote_SendText((uint8_t)s_curTarget, txt);
            lv_textarea_set_text(s_taText, "");
        } else {
            LelaRemote_SendKey((uint8_t)s_curTarget, "enter");
        }
    });
    lv_obj_set_size(bSend, 130, 56); lv_obj_align(bSend, LV_ALIGN_TOP_LEFT, 845, 4);

    lv_obj_t* bEnt = makeActionBtn(s_kbBox, "Enter", &lv_font_montserrat_16, 0, sendNamedCb, (void*)"enter");
    lv_obj_set_size(bEnt, 100, 56); lv_obj_align(bEnt, LV_ALIGN_TOP_LEFT, 985, 4);

    lv_obj_t* bBs = makeActionBtn(s_kbBox, LV_SYMBOL_BACKSPACE, &lv_font_montserrat_20, 0, sendNamedCb, (void*)"bs");
    lv_obj_set_size(bBs, 80, 56); lv_obj_align(bBs, LV_ALIGN_TOP_LEFT, 1095, 4);

    lv_obj_t* bKbClose = makeActionBtn(s_kbBox, LV_SYMBOL_CLOSE, &lv_font_montserrat_20, 0xAA0000, [](lv_event_t*) {
        toggleTextBar(false);
    });
    lv_obj_set_size(bKbClose, 75, 56); lv_obj_align(bKbClose, LV_ALIGN_TOP_LEFT, 1185, 4);

    s_kb = lv_keyboard_create(s_kbBox);
    lv_obj_set_size(s_kb, 1260, 320);
    lv_obj_align(s_kb, LV_ALIGN_BOTTOM_MID, 0, 0);
    lv_obj_add_event_cb(s_kb, [](lv_event_t* e) {
        const lv_event_code_t code = lv_event_get_code(e);
        if (code == LV_EVENT_READY) {
            const char* txt = lv_textarea_get_text(s_taText);
            if (txt && txt[0]) {
                LelaRemote_SendText((uint8_t)s_curTarget, txt);
                lv_textarea_set_text(s_taText, "");
            } else {
                LelaRemote_SendKey((uint8_t)s_curTarget, "enter");
            }
        } else if (code == LV_EVENT_CANCEL) {
            toggleTextBar(false);
        }
    }, LV_EVENT_ALL, NULL);

    rebuildTargetBar();
    setAirMode(false);
    LelaRemote_DiscoverBroadcast();
    LelaRemote_Ping((uint8_t)s_curTarget);
    refreshStatusHeader();

    Tab5Keyboard_SetRemoteCallback(onHwRemoteKey);

    s_pollTimer = lv_timer_create([](lv_timer_t*) {
        static uint8_t tick = 0;
        refreshStatusHeader();
        uint32_t sig = ((uint32_t)LelaRemote_Count() << 16) | ((uint32_t)LelaRemote_DiscoveredCount() << 8);
        for (uint8_t i = 0; i < LelaRemote_Count() && i < 8; i++) {
            if (LelaRemote_IsOnline(i)) sig |= (1u << i);
        }
        if (sig != s_lastBarSig) {
            s_lastBarSig = sig;
            s_targetBarDirty = true;
        }
        if (s_targetBarDirty && !isTargetBarPressed()) {
            s_targetBarDirty = false;
            rebuildTargetBar();
        }
        if (s_cfgOverlay && s_discBox && lv_obj_is_valid(s_discBox)) {
            refreshDiscoveredPeers();
        }
        tick++;
        if (tick >= 4) {
            tick = 0;
            LelaRemote_DiscoverBroadcast();
            LelaRemote_Ping((uint8_t)s_curTarget);
        }
    }, 1000, NULL);

    s_airTimer = lv_timer_create(airTimerCb, 10, NULL);
}
