#include "ViewGameLauncher.h"
#include "ViewLuaGame.h"
#include "GameImuCal.h"
#include "GameStorage.h"
#include "GameMediaDecode.h"
#include "BootAssets.h"
#include "GuiManager.h"
#include "UiTheme.h"
#include "WebSetupLogic.h"
#include "SharedData.h"

#include <WiFi.h>
#include <esp_heap_caps.h>
#include <stdio.h>
#include <string.h>
#include <vector>

namespace {

struct IconCache {
    lv_img_dsc_t dsc;
    uint8_t*     buf = nullptr;
};

static lv_obj_t*              s_scr         = nullptr;
static lv_obj_t*              s_grid        = nullptr;
static lv_obj_t*              s_lblSd       = nullptr;
static lv_obj_t*              s_btnWeb      = nullptr;
static lv_obj_t*              s_lblWeb      = nullptr;
static lv_obj_t*              s_lblBanner   = nullptr;
static lv_obj_t*              s_imuModal    = nullptr;
static lv_timer_t*            s_imuTimer    = nullptr;
static lv_obj_t*              s_imuKnob     = nullptr;
static lv_obj_t*              s_imuReadLbl  = nullptr;
static lv_obj_t*              s_imuStateLbl = nullptr;
static float                  s_calG0[3]    = { -0.70710678f, 0.0f, -0.70710678f };
static float                  s_calUBack[3] = {  0.70710678f, 0.0f, -0.70710678f };
static bool                   s_calSaved    = false;
static std::vector<GameEntry> s_games;
static std::vector<IconCache> s_icons;

static void closeImuModal() {
    if (s_imuTimer) {
        lv_timer_del(s_imuTimer);
        s_imuTimer = nullptr;
    }
    if (s_imuModal && lv_obj_is_valid(s_imuModal)) {
        lv_obj_del(s_imuModal);
    }
    s_imuModal = nullptr;
    s_imuKnob = nullptr;
    s_imuReadLbl = nullptr;
    s_imuStateLbl = nullptr;
}

static void refreshImuModalStateLabel() {
    if (!s_imuStateLbl || !lv_obj_is_valid(s_imuStateLbl)) return;
    if (s_calSaved) {
        char buf[96];
        snprintf(buf, sizeof(buf), "Status: Eigene Spielhaltung aktiv (Y=%+.2f X=%.2f Z=%.2f)",
                 s_calG0[1], s_calG0[0], s_calG0[2]);
        lv_label_set_text(s_imuStateLbl, buf);
        lv_obj_set_style_text_color(s_imuStateLbl, UiTheme::c().ok, 0);
    } else {
        lv_label_set_text(s_imuStateLbl, "Status: Standard Waagerecht (Y=0.00 · keine Schieflage)");
        lv_obj_set_style_text_color(s_imuStateLbl, lv_color_hex(0x38BDF8), 0);
    }
}

static void imuModalTimerCb(lv_timer_t*) {
    if (!s_imuModal || !s_imuKnob || !s_imuReadLbl || !M5.Imu.isEnabled()) return;
    float ax = 0, ay = 0, az = 0;
    M5.Imu.update();
    M5.Imu.getAccelData(&ax, &ay, &az);
    DisplayOrientation_ImuToScreen(&ax, &ay);
    float rawSteer = 0.0f, pitchBack = 0.0f;
    GameImuCal::evalTilt(ax, ay, az, s_calG0, s_calUBack, rawSteer, pitchBack);
    const float gameSteer = -rawSteer; // gleiche Vorzeichen-Konvention wie Lola-Kart (main.lua: -s)

    const int barW = 580;
    const int knobW = 22;
    const int maxOff = (barW - knobW) / 2;
    int px = (barW - knobW) / 2 + (int)lrintf(gameSteer * (float)maxOff);
    if (px < 0) px = 0;
    if (px > barW - knobW) px = barW - knobW;
    lv_obj_set_pos(s_imuKnob, px, 4);

    lv_color_t kc = (fabsf(gameSteer) < 0.08f) ? lv_color_hex(0x22C55E) : lv_color_hex(0xFACC15);
    lv_obj_set_style_bg_color(s_imuKnob, kc, 0);

    const char* tiltTxt = (pitchBack > 0.24f) ? "BREMSE" : ((pitchBack < -0.22f) ? "DRIFT" : "Neutral");
    const int pct = (int)lrintf(gameSteer * 100.0f);
    char buf[96];
    snprintf(buf, sizeof(buf), "Lenkung: %+d%%   |   Vor/Zurueck: %s (%+.2f)", pct, tiltTxt, pitchBack);
    lv_label_set_text(s_imuReadLbl, buf);
}

static void openImuModal() {
    if (!s_scr || s_imuModal) return;
    const UiColors& c = UiTheme::c();
    GameImuCal::load(s_calG0, s_calSaved);
    GameImuCal::buildBasis(s_calG0, s_calUBack);

    s_imuModal = lv_obj_create(s_scr);
    lv_obj_set_size(s_imuModal, 1280, 720);
    lv_obj_set_pos(s_imuModal, 0, 0);
    lv_obj_set_style_bg_color(s_imuModal, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(s_imuModal, LV_OPA_70, 0);
    lv_obj_set_style_border_width(s_imuModal, 0, 0);
    lv_obj_set_style_radius(s_imuModal, 0, 0);
    lv_obj_clear_flag(s_imuModal, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* card = lv_obj_create(s_imuModal);
    lv_obj_set_size(card, 720, 420);
    lv_obj_center(card);
    lv_obj_set_style_bg_color(card, c.side, 0);
    lv_obj_set_style_bg_opa(card, LV_OPA_COVER, 0);
    lv_obj_set_style_radius(card, 22, 0);
    lv_obj_set_style_border_color(card, lv_color_hex(0x38BDF8), 0);
    lv_obj_set_style_border_width(card, 2, 0);
    lv_obj_set_style_pad_all(card, 24, 0);
    lv_obj_clear_flag(card, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* ttl = lv_label_create(card);
    lv_label_set_text(ttl, "Spiele-IMU Kalibrierung (Lola-Kart 3D)");
    lv_obj_set_style_text_font(ttl, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(ttl, c.text, 0);
    lv_obj_set_pos(ttl, 0, 0);

    lv_obj_t* sub = lv_label_create(card);
    lv_label_set_text(sub, "Halte das Tab5 bequem gerade in Spielhaltung (ohne Druck auf die Kante)\n"
                           "und tippe auf 'Haltung speichern'. Entkoppelt von AirMouse!");
    lv_obj_set_style_text_font(sub, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(sub, c.muted, 0);
    lv_obj_set_pos(sub, 0, 38);

    s_imuStateLbl = lv_label_create(card);
    lv_obj_set_style_text_font(s_imuStateLbl, &lv_font_montserrat_14, 0);
    lv_obj_set_pos(s_imuStateLbl, 0, 96);
    refreshImuModalStateLabel();

    lv_obj_t* lblDir = lv_label_create(card);
    lv_label_set_text(lblDir, "LINKS");
    lv_obj_set_style_text_font(lblDir, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(lblDir, c.muted, 0);
    lv_obj_set_pos(lblDir, 44, 136);

    lv_obj_t* lblDirR = lv_label_create(card);
    lv_label_set_text(lblDirR, "RECHTS");
    lv_obj_set_style_text_font(lblDirR, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(lblDirR, c.muted, 0);
    lv_obj_set_pos(lblDirR, 566, 136);

    lv_obj_t* bar = lv_obj_create(card);
    lv_obj_set_size(bar, 580, 36);
    lv_obj_set_pos(bar, 44, 162);
    lv_obj_set_style_bg_color(bar, lv_color_hex(0x0F172A), 0);
    lv_obj_set_style_border_color(bar, lv_color_hex(0x475569), 0);
    lv_obj_set_style_border_width(bar, 2, 0);
    lv_obj_set_style_radius(bar, 12, 0);
    lv_obj_set_style_pad_all(bar, 0, 0);
    lv_obj_clear_flag(bar, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* midTick = lv_obj_create(bar);
    lv_obj_set_size(midTick, 2, 32);
    lv_obj_set_pos(midTick, 289, 0);
    lv_obj_set_style_bg_color(midTick, lv_color_hex(0x64748B), 0);
    lv_obj_set_style_border_width(midTick, 0, 0);

    s_imuKnob = lv_obj_create(bar);
    lv_obj_set_size(s_imuKnob, 22, 24);
    lv_obj_set_pos(s_imuKnob, 279, 4);
    lv_obj_set_style_bg_color(s_imuKnob, lv_color_hex(0x22C55E), 0);
    lv_obj_set_style_radius(s_imuKnob, 8, 0);
    lv_obj_set_style_border_width(s_imuKnob, 0, 0);

    s_imuReadLbl = lv_label_create(card);
    lv_label_set_text(s_imuReadLbl, M5.Imu.isEnabled() ? "Lese Sensor..." : "Kein IMU-Sensor aktiv");
    lv_obj_set_style_text_font(s_imuReadLbl, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_imuReadLbl, lv_color_hex(0xFACC15), 0);
    lv_obj_set_pos(s_imuReadLbl, 44, 214);

    // Untere Button-Leiste
    lv_obj_t* bSave = lv_btn_create(card);
    lv_obj_set_size(bSave, 260, 54);
    lv_obj_align(bSave, LV_ALIGN_BOTTOM_LEFT, 0, 0);
    lv_obj_set_style_radius(bSave, 14, 0);
    lv_obj_set_style_bg_color(bSave, c.primary, 0);
    lv_obj_t* ls = lv_label_create(bSave);
    lv_label_set_text(ls, LV_SYMBOL_OK "  Haltung speichern");
    lv_obj_set_style_text_font(ls, &lv_font_montserrat_16, 0);
    lv_obj_center(ls);
    lv_obj_add_event_cb(bSave, [](lv_event_t*) {
        float avg[3] = {};
        if (GameImuCal::sampleAverageG(avg, 20, 4) && GameImuCal::save(avg)) {
            s_calG0[0] = avg[0]; s_calG0[1] = avg[1]; s_calG0[2] = avg[2];
            GameImuCal::buildBasis(s_calG0, s_calUBack);
            s_calSaved = true;
            refreshImuModalStateLabel();
            if (s_imuStateLbl) lv_label_set_text(s_imuStateLbl, "Gespeichert! Tab5 faehrt jetzt in dieser Haltung geradeaus.");
        }
    }, LV_EVENT_CLICKED, nullptr);

    lv_obj_t* bReset = lv_btn_create(card);
    lv_obj_set_size(bReset, 210, 54);
    lv_obj_align(bReset, LV_ALIGN_BOTTOM_LEFT, 276, 0);
    lv_obj_set_style_radius(bReset, 14, 0);
    lv_obj_set_style_bg_color(bReset, c.surface2, 0);
    lv_obj_t* lrs = lv_label_create(bReset);
    lv_label_set_text(lrs, LV_SYMBOL_REFRESH "  0° Reset");
    lv_obj_set_style_text_font(lrs, &lv_font_montserrat_16, 0);
    lv_obj_center(lrs);
    lv_obj_add_event_cb(bReset, [](lv_event_t*) {
        GameImuCal::reset();
        GameImuCal::load(s_calG0, s_calSaved);
        GameImuCal::buildBasis(s_calG0, s_calUBack);
        refreshImuModalStateLabel();
    }, LV_EVENT_CLICKED, nullptr);

    lv_obj_t* bCls = lv_btn_create(card);
    lv_obj_set_size(bCls, 166, 54);
    lv_obj_align(bCls, LV_ALIGN_BOTTOM_RIGHT, 0, 0);
    lv_obj_set_style_radius(bCls, 14, 0);
    lv_obj_set_style_bg_color(bCls, lv_color_hex(0x334155), 0);
    lv_obj_t* lc = lv_label_create(bCls);
    lv_label_set_text(lc, "Schliessen");
    lv_obj_set_style_text_font(lc, &lv_font_montserrat_16, 0);
    lv_obj_center(lc);
    lv_obj_add_event_cb(bCls, [](lv_event_t*) {
        closeImuModal();
    }, LV_EVENT_CLICKED, nullptr);

    if (M5.Imu.isEnabled()) {
        s_imuTimer = lv_timer_create(imuModalTimerCb, 50, nullptr);
        imuModalTimerCb(nullptr);
    }
}

static void clearIcons() {
    for (IconCache& ic : s_icons) {
        if (ic.buf) free(ic.buf);
    }
    s_icons.clear();
}

static const lv_img_dsc_t* buildIconDsc(const GameEntry& e) {
    if (!e.hasIcon || e.source == GameSource::Builtin) return nullptr;
    uint8_t* raw = nullptr;
    size_t sz = 0;
    if (!GameStorage_ReadFile(e, "icon.png", &raw, &sz, 128u * 1024u)) return nullptr;

    DecodedPng png;
    const bool ok = GameMedia_DecodePng(raw, sz, png, 128, 128);
    free(raw);
    if (!ok || !png.rgb || !png.alpha) return nullptr;

    // In 80x80 max oder Originalgroesse bis 96x96 (Nearest-Scaling) fuer LVGL TRUE_COLOR_ALPHA (lo, hi, a)
    const int dw = (png.w > 92) ? 92 : png.w;
    const int dh = (png.h > 92) ? 92 : png.h;
    const size_t bytes = (size_t)dw * dh * 3u;
    uint8_t* out = (uint8_t*)heap_caps_malloc(bytes, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (!out) out = (uint8_t*)malloc(bytes);
    if (!out) {
        GameMedia_FreePng(png);
        return nullptr;
    }

    for (int y = 0; y < dh; y++) {
        const int sy = (y * png.h) / dh;
        for (int x = 0; x < dw; x++) {
            const int sx = (x * png.w) / dw;
            const size_t si = (size_t)sy * png.w + sx;
            const size_t di = ((size_t)y * dw + x) * 3u;
            const uint16_t c = png.rgb[si];
            out[di + 0] = (uint8_t)(c & 0xFF);
            out[di + 1] = (uint8_t)((c >> 8) & 0xFF);
            out[di + 2] = png.alpha[si];
        }
    }
    GameMedia_FreePng(png);

    IconCache ic = {};
    ic.buf = out;
    ic.dsc.header.cf          = LV_IMG_CF_TRUE_COLOR_ALPHA;
    ic.dsc.header.always_zero = 0;
    ic.dsc.header.reserved    = 0;
    ic.dsc.header.w           = (uint16_t)dw;
    ic.dsc.header.h           = (uint16_t)dh;
    ic.dsc.data_size          = (uint32_t)bytes;
    ic.dsc.data               = out;
    s_icons.push_back(ic);
    return &s_icons.back().dsc;
}

static void refreshTopStatus() {
    if (!s_lblSd || !s_lblWeb || !s_btnWeb || !s_lblBanner) return;
    const UiColors& c = UiTheme::c();

    if (GameStorage_IsSdMounted()) {
        uint64_t tot = 0, fre = 0;
        if (GameStorage_GetSdSpace(&tot, &fre) && tot > 0) {
            const uint64_t ref = (fre > 0) ? fre : tot;
            const char* suffix = (fre > 0) ? "frei" : "gesamt";
            if (ref >= 1024ULL * 1024ULL * 1024ULL) {
                const int gb10 = (int)((ref * 10ULL) / (1024ULL * 1024ULL * 1024ULL));
                lv_label_set_text_fmt(s_lblSd, LV_SYMBOL_SD_CARD " SD bereit (%d.%d GB %s)",
                                      gb10 / 10, gb10 % 10, suffix);
            } else {
                const unsigned long mb = (unsigned long)(ref / (1024ULL * 1024ULL));
                lv_label_set_text_fmt(s_lblSd, LV_SYMBOL_SD_CARD " SD bereit (%lu MB %s)", mb, suffix);
            }
        } else {
            lv_label_set_text(s_lblSd, LV_SYMBOL_SD_CARD " SD bereit");
        }
        lv_obj_set_style_text_color(s_lblSd, c.ok, 0);
    } else {
        lv_label_set_text(s_lblSd, LV_SYMBOL_SD_CARD " Keine SD-Karte");
        lv_obj_set_style_text_color(s_lblSd, lv_color_hex(0xFBBF24), 0);
    }

    const bool webOn = WebSetupLogic_IsGamesServerEnabled();
    lv_obj_set_style_bg_color(s_btnWeb, webOn ? c.ok : c.surface2, 0);
    lv_label_set_text(s_lblWeb, webOn ? (LV_SYMBOL_WIFI " Upload AN") : (LV_SYMBOL_WIFI " WLAN-Upload"));

    if (webOn) {
        if (WiFi.status() == WL_CONNECTED) {
            lv_label_set_text_fmt(s_lblBanner,
                "WLAN-Spielemanager aktiv: http://%s/games  (%s)",
                WiFi.localIP().toString().c_str(),
                GameStorage_IsSdMounted() ? "speichert auf microSD /sdcard/games" : "speichert intern (Fallback)");
        } else {
            lv_label_set_text(s_lblBanner, "WLAN-Upload wartet auf WLAN-Verbindung...");
        }
        lv_obj_set_style_text_color(s_lblBanner, c.ok, 0);
    } else {
        lv_label_set_text(s_lblBanner,
            "Spiele ablegen unter /sdcard/games/<name>/main.lua  oder per \"WLAN-Upload\" direkt vom PC hochladen.");
        lv_obj_set_style_text_color(s_lblBanner, c.muted, 0);
    }
}

static void populateCards() {
    if (!s_grid) return;
    lv_obj_clean(s_grid);
    clearIcons();
    GameStorage_Scan(s_games);

    const UiColors& c = UiTheme::c();
    s_icons.reserve(s_games.size());

    for (size_t i = 0; i < s_games.size(); i++) {
        const GameEntry& e = s_games[i];

        lv_obj_t* card = lv_obj_create(s_grid);
        lv_obj_set_size(card, 392, 248);
        lv_obj_set_style_bg_color(card, c.side, 0);
        lv_obj_set_style_bg_opa(card, LV_OPA_COVER, 0);
        lv_obj_set_style_radius(card, 22, 0);
        lv_obj_set_style_border_color(card, lv_color_hex(e.accentHex), 0);
        lv_obj_set_style_border_width(card, 2, 0);
        lv_obj_set_style_pad_all(card, 18, 0);
        lv_obj_clear_flag(card, LV_OBJ_FLAG_SCROLLABLE);

        // Links: Icon / Sprite / Monogramm
        lv_obj_t* icoBox = lv_obj_create(card);
        lv_obj_set_size(icoBox, 96, 96);
        lv_obj_align(icoBox, LV_ALIGN_TOP_LEFT, 0, 0);
        lv_obj_set_style_radius(icoBox, 18, 0);
        lv_obj_set_style_bg_color(icoBox, c.bg, 0);
        lv_obj_set_style_bg_opa(icoBox, LV_OPA_COVER, 0);
        lv_obj_set_style_border_width(icoBox, 0, 0);
        lv_obj_clear_flag(icoBox, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);

        if (e.source == GameSource::Builtin) {
            lv_obj_t* img = lv_img_create(icoBox);
            lv_img_set_src(img, &boot_lola_sit_1);
            lv_img_set_zoom(img, 145);
            lv_obj_center(img);
        } else {
            const lv_img_dsc_t* dsc = buildIconDsc(e);
            if (dsc) {
                lv_obj_t* img = lv_img_create(icoBox);
                lv_img_set_src(img, dsc);
                lv_obj_center(img);
            } else {
                char mono[3] = {
                    (e.title[0] >= 'a' && e.title[0] <= 'z') ? (char)(e.title[0] - 32) : e.title[0],
                    0, 0
                };
                if (!mono[0]) mono[0] = 'L';
                lv_obj_t* ml = lv_label_create(icoBox);
                lv_label_set_text(ml, mono);
                lv_obj_set_style_text_font(ml, &lv_font_montserrat_36, 0);
                lv_obj_set_style_text_color(ml, lv_color_hex(e.accentHex), 0);
                lv_obj_center(ml);
            }
        }

        // Quelle-Badge oben rechts
        const char* srcTxt = (e.source == GameSource::Builtin) ? "Standard"
                           : (e.source == GameSource::SdCard) ? "SD-Karte" : "Intern";
        const uint32_t srcCol = (e.source == GameSource::Builtin) ? 0x0284C7
                              : (e.source == GameSource::SdCard) ? 0x059669 : 0xD97706;

        lv_obj_t* badge = lv_obj_create(card);
        lv_obj_set_size(badge, LV_SIZE_CONTENT, 28);
        lv_obj_align(badge, LV_ALIGN_TOP_RIGHT, 0, 0);
        lv_obj_set_style_radius(badge, LV_RADIUS_CIRCLE, 0);
        lv_obj_set_style_bg_color(badge, lv_color_hex(srcCol), 0);
        lv_obj_set_style_border_width(badge, 0, 0);
        lv_obj_set_style_pad_hor(badge, 12, 0);
        lv_obj_set_style_pad_ver(badge, 3, 0);
        lv_obj_clear_flag(badge, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);
        lv_obj_t* bl = lv_label_create(badge);
        lv_label_set_text(bl, srcTxt);
        lv_obj_set_style_text_font(bl, &lv_font_montserrat_12, 0);
        lv_obj_set_style_text_color(bl, lv_color_white(), 0);
        lv_obj_center(bl);

        // Titel & Beschreibung rechts vom Icon
        lv_obj_t* ttl = lv_label_create(card);
        lv_label_set_text(ttl, e.title);
        lv_obj_set_width(ttl, 240);
        lv_label_set_long_mode(ttl, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(ttl, &lv_font_montserrat_20, 0);
        lv_obj_set_style_text_color(ttl, c.text, 0);
        lv_obj_set_pos(ttl, 110, 34);

        lv_obj_t* sub = lv_label_create(card);
        lv_label_set_text(sub, e.subtitle);
        lv_obj_set_width(sub, 242);
        lv_obj_set_height(sub, 44);
        lv_label_set_long_mode(sub, LV_LABEL_LONG_WRAP);
        lv_obj_set_style_text_font(sub, &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(sub, c.muted, 0);
        lv_obj_set_pos(sub, 110, 64);

        const int hi = GameStorage_LoadHighScore(e.id);
        lv_obj_t* meta = lv_label_create(card);
        if (hi > 0) {
            lv_label_set_text_fmt(meta, "%s  |  Rekord: %d", e.author, hi);
        } else {
            lv_label_set_text_fmt(meta, "%s  |  v%s", e.author, e.version);
        }
        lv_obj_set_width(meta, 350);
        lv_label_set_long_mode(meta, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(meta, &lv_font_montserrat_14, 0);
        lv_obj_set_style_text_color(meta, c.muted, 0);
        lv_obj_align(meta, LV_ALIGN_BOTTOM_LEFT, 0, -56);

        // Play Button
        const bool removable = (e.source != GameSource::Builtin);
        lv_obj_t* bPlay = lv_btn_create(card);
        lv_obj_set_size(bPlay, removable ? 290 : 354, 46);
        lv_obj_align(bPlay, LV_ALIGN_BOTTOM_LEFT, 0, 0);
        lv_obj_set_style_radius(bPlay, 14, 0);
        lv_obj_set_style_bg_color(bPlay, c.primary, 0);
        lv_obj_set_style_shadow_width(bPlay, 0, 0);
        lv_obj_t* lp = lv_label_create(bPlay);
        lv_label_set_text(lp, LV_SYMBOL_PLAY "  Spielen");
        lv_obj_set_style_text_font(lp, &lv_font_montserrat_16, 0);
        lv_obj_set_style_text_color(lp, c.onPrimary, 0);
        lv_obj_center(lp);
        lv_obj_add_event_cb(bPlay, [](lv_event_t* ev) {
            const size_t idx = (size_t)(uintptr_t)lv_event_get_user_data(ev);
            if (idx >= s_games.size()) return;
            const GameEntry& sel = s_games[idx];
            if (sel.source == GameSource::Builtin) {
                gui.switchScreen(SCREEN_LOLA_GAME, LV_SCR_LOAD_ANIM_NONE);
            } else {
                ViewLuaGame::setTarget(sel);
                gui.switchScreen(SCREEN_LUA_GAME, LV_SCR_LOAD_ANIM_NONE);
            }
        }, LV_EVENT_CLICKED, (void*)(uintptr_t)i);

        if (removable) {
            lv_obj_t* bDel = lv_btn_create(card);
            lv_obj_set_size(bDel, 54, 46);
            lv_obj_align(bDel, LV_ALIGN_BOTTOM_RIGHT, 0, 0);
            lv_obj_set_style_radius(bDel, 14, 0);
            lv_obj_set_style_bg_color(bDel, c.surface2, 0);
            lv_obj_set_style_shadow_width(bDel, 0, 0);
            lv_obj_t* ld = lv_label_create(bDel);
            lv_label_set_text(ld, LV_SYMBOL_TRASH);
            lv_obj_set_style_text_color(ld, c.danger, 0);
            lv_obj_center(ld);
            lv_obj_add_event_cb(bDel, [](lv_event_t* ev) {
                const size_t idx = (size_t)(uintptr_t)lv_event_get_user_data(ev);
                if (idx >= s_games.size()) return;
                const GameEntry sel = s_games[idx];
                if (GameStorage_DeleteGame(sel.id, sel.source)) {
                    populateCards();
                    refreshTopStatus();
                }
            }, LV_EVENT_CLICKED, (void*)(uintptr_t)i);
        }
    }
}

} // namespace

void ViewGameLauncher::onExit() {
    closeImuModal();
    clearIcons();
    s_games.clear();
    s_scr = nullptr;
    s_grid = nullptr;
    s_lblSd = nullptr;
    s_btnWeb = nullptr;
    s_lblWeb = nullptr;
    s_lblBanner = nullptr;
}

lv_obj_t* ViewGameLauncher::build() {
    onExit();
    GameStorage_MountSD();

    const UiColors& c = UiTheme::c();
    s_scr = lv_obj_create(nullptr);
    lv_obj_set_size(s_scr, 1280, 720);
    lv_obj_set_style_bg_color(s_scr, c.bg, 0);
    lv_obj_set_style_bg_opa(s_scr, LV_OPA_COVER, 0);
    lv_obj_clear_flag(s_scr, LV_OBJ_FLAG_SCROLLABLE);

    // Top-Bar (68 px)
    lv_obj_t* top = lv_obj_create(s_scr);
    lv_obj_set_size(top, 1280, 68);
    lv_obj_set_pos(top, 0, 0);
    lv_obj_set_style_bg_color(top, c.side, 0);
    lv_obj_set_style_bg_opa(top, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(top, 0, 0);
    lv_obj_set_style_radius(top, 0, 0);
    lv_obj_set_style_pad_hor(top, 22, 0);
    lv_obj_set_style_pad_ver(top, 0, 0);
    lv_obj_clear_flag(top, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* ttl = lv_label_create(top);
    lv_label_set_text(ttl, LV_SYMBOL_PLAY "  Lela Spiele");
    lv_obj_set_style_text_font(ttl, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(ttl, c.text, 0);
    lv_obj_align(ttl, LV_ALIGN_LEFT_MID, 0, 0);

    s_lblSd = lv_label_create(top);
    lv_obj_set_style_text_font(s_lblSd, &lv_font_montserrat_16, 0);
    lv_obj_align(s_lblSd, LV_ALIGN_LEFT_MID, 230, 0);

    lv_obj_t* bImu = lv_btn_create(top);
    lv_obj_set_size(bImu, 96, 44);
    lv_obj_align(bImu, LV_ALIGN_RIGHT_MID, -526, 0);
    lv_obj_set_style_radius(bImu, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(bImu, c.surface2, 0);
    lv_obj_set_style_border_color(bImu, lv_color_hex(0x38BDF8), 0);
    lv_obj_set_style_border_width(bImu, 1, 0);
    lv_obj_set_style_shadow_width(bImu, 0, 0);
    lv_obj_set_ext_click_area(bImu, 10);
    lv_obj_t* li = lv_label_create(bImu);
    lv_label_set_text(li, LV_SYMBOL_SETTINGS " IMU");
    lv_obj_set_style_text_font(li, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(li, lv_color_hex(0x38BDF8), 0);
    lv_obj_center(li);
    lv_obj_add_event_cb(bImu, [](lv_event_t*) {
        openImuModal();
    }, LV_EVENT_CLICKED, nullptr);

    lv_obj_t* bRef = lv_btn_create(top);
    lv_obj_set_size(bRef, 150, 44);
    lv_obj_align(bRef, LV_ALIGN_RIGHT_MID, -364, 0);
    lv_obj_set_style_radius(bRef, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(bRef, c.surface2, 0);
    lv_obj_set_style_shadow_width(bRef, 0, 0);
    lv_obj_set_ext_click_area(bRef, 10);
    lv_obj_t* lr = lv_label_create(bRef);
    lv_label_set_text(lr, LV_SYMBOL_REFRESH " Neu laden");
    lv_obj_set_style_text_font(lr, &lv_font_montserrat_16, 0);
    lv_obj_center(lr);
    lv_obj_add_event_cb(bRef, [](lv_event_t*) {
        if (!GameStorage_IsSdMounted()) {
            GameStorage_MountSD();
        }
        populateCards();
        refreshTopStatus();
    }, LV_EVENT_CLICKED, nullptr);

    s_btnWeb = lv_btn_create(top);
    lv_obj_set_size(s_btnWeb, 184, 44);
    lv_obj_align(s_btnWeb, LV_ALIGN_RIGHT_MID, -166, 0);
    lv_obj_set_style_radius(s_btnWeb, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_shadow_width(s_btnWeb, 0, 0);
    lv_obj_set_ext_click_area(s_btnWeb, 10);
    s_lblWeb = lv_label_create(s_btnWeb);
    lv_obj_set_style_text_font(s_lblWeb, &lv_font_montserrat_16, 0);
    lv_obj_center(s_lblWeb);
    lv_obj_add_event_cb(s_btnWeb, [](lv_event_t*) {
        WebSetupLogic_SetGamesServerEnabled(!WebSetupLogic_IsGamesServerEnabled());
        refreshTopStatus();
    }, LV_EVENT_CLICKED, nullptr);

    lv_obj_t* bClose = lv_btn_create(top);
    lv_obj_set_size(bClose, 152, 44);
    lv_obj_align(bClose, LV_ALIGN_RIGHT_MID, 0, 0);
    lv_obj_set_style_radius(bClose, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(bClose, c.primary, 0);
    lv_obj_set_style_shadow_width(bClose, 0, 0);
    lv_obj_set_ext_click_area(bClose, 10);
    lv_obj_t* lc = lv_label_create(bClose);
    lv_label_set_text(lc, LV_SYMBOL_HOME " Dashboard");
    lv_obj_set_style_text_font(lc, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(lc, c.onPrimary, 0);
    lv_obj_center(lc);
    lv_obj_add_event_cb(bClose, [](lv_event_t*) {
        gui.switchScreen(SCREEN_DASHBOARD, LV_SCR_LOAD_ANIM_NONE);
    }, LV_EVENT_CLICKED, nullptr);

    // Info-Banner unter Top-Bar
    s_lblBanner = lv_label_create(s_scr);
    lv_obj_set_style_text_font(s_lblBanner, &lv_font_montserrat_14, 0);
    lv_obj_set_pos(s_lblBanner, 24, 78);
    lv_obj_set_width(s_lblBanner, 1232);

    // Scrollbares 3-Spalten Grid
    s_grid = lv_obj_create(s_scr);
    lv_obj_set_size(s_grid, 1244, 606);
    lv_obj_set_pos(s_grid, 18, 104);
    lv_obj_set_style_bg_opa(s_grid, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_grid, 0, 0);
    lv_obj_set_style_pad_all(s_grid, 6, 0);
    lv_obj_set_style_pad_gap(s_grid, 20, 0);
    lv_obj_set_flex_flow(s_grid, LV_FLEX_FLOW_ROW_WRAP);
    lv_obj_set_flex_align(s_grid, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_START);

    populateCards();
    refreshTopStatus();
    return s_scr;
}
