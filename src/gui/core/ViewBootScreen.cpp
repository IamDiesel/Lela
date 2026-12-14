#include "ViewBootScreen.h"
#include "BootAssets.h"
#include "I18n.h"
#include "GuiManager.h"
#include "ViewQuickSettings.h"
#include "LVGL_Driver.h"
#include "SharedData.h"
#include "WifiConnect.h"   // Knoepfe der Startfolge
#include "UiSound.h"       // Tastenton
#include <stdlib.h>

lv_obj_t * splash_status_label = nullptr;

// Globale Referenzen fuer die laufenden Animationen
static lv_obj_t *  g_splash_bar  = nullptr;
static lv_obj_t *  g_cat_img     = nullptr;
static lv_obj_t *  g_cat_shadow  = nullptr;
static lv_obj_t *  g_cat_mat     = nullptr;
static lv_timer_t* g_blink_timer = nullptr;
static BootState   g_current_boot_state = BOOT_STATE_INIT;

// Knoepfe der Startfolge (siehe Header). Farben des Bootscreens - feste
// Nachtszene (tiefes Nachtblau) unabhaengig vom sonstigen Hell-/Dunkel-Thema.
static lv_obj_t * g_btn_bar  = nullptr;
static lv_obj_t * g_btn_next = nullptr;
static const uint32_t BOOT_ACCENT = 0x38BDF8;
static const uint32_t BOOT_MUTED  = 0x94A3B8;

// Layout-Konstanten auf 1280x720
static const int BAR_X         = 310;
static const int BAR_Y         = 345;
static const int BAR_W         = 660;
static const int BAR_H         = 14;
static const int MAT_X         = 794;
static const int MAT_Y         = 344;
static const int MAT_W         = 196;
static const int MAT_H         = 24;
static const int CAT_START_X   = 262;
static const int CAT_END_X     = 808;
static const int CAT_WALK_SPAN = CAT_END_X - CAT_START_X;
static const int CAT_WALK_Y    = 230;   // Pfoten auf y = 352 (Laufsteg)
static const int CAT_SIT_Y     = 224;   // Pfoten auf y = 356 (Mitte Matte)
static const int STEP_PX       = 18;

static int     s_last_cat_x = -1;
static uint8_t s_walk_frame = 0;
static uint8_t s_blink_step = 0;

static void anim_tx_cb(void * var, int32_t v) {
    lv_obj_set_style_translate_x((lv_obj_t *)var, v, 0);
}

static void anim_ty_cb(void * var, int32_t v) {
    lv_obj_set_style_translate_y((lv_obj_t *)var, v, 0);
}

static void anim_opa_cb(void * var, int32_t v) {
    lv_obj_set_style_opa((lv_obj_t *)var, v, 0);
}

static void cat_blink_cb(lv_timer_t * timer) {
    if (!g_cat_img) {
        g_blink_timer = nullptr;
        lv_timer_del(timer);
        return;
    }
    if (s_blink_step == 0) {
        s_blink_step = 1;
        lv_img_set_src(g_cat_img, &boot_lola_sit_1);
        lv_timer_set_period(timer, 220);
    } else {
        lv_img_set_src(g_cat_img, &boot_lola_sit_0);
        g_blink_timer = nullptr;
        lv_timer_del(timer);
    }
}

// Der finale Exit: Baut den Screen sauber ab und wechselt ins Dashboard
static void splash_timer_cb(lv_timer_t * timer) {
    if (g_blink_timer) {
        lv_timer_del(g_blink_timer);
        g_blink_timer = nullptr;
    }
    lv_anim_del_all();
    splash_status_label = nullptr;
    g_splash_bar        = nullptr;
    g_cat_img           = nullptr;
    g_cat_shadow        = nullptr;
    g_cat_mat           = nullptr;
    g_btn_bar           = nullptr;
    g_btn_next          = nullptr;
    Serial.printf("[Boot] Dashboard nach %lu ms\n", (unsigned long)millis());
    gui.switchScreen(SCREEN_DASHBOARD, LV_SCR_LOAD_ANIM_NONE);
}

// Koppelt den Balkenwert an X-Position und streckengekoppelten Schrittzyklus
static void prog_anim_cb(void * var, int32_t v) {
    if (g_splash_bar) lv_bar_set_value(g_splash_bar, v, LV_ANIM_OFF);
    if (!g_cat_img) return;

    const int cat_x = CAT_START_X + (CAT_WALK_SPAN * v) / 100;
    if (s_last_cat_x < 0) s_last_cat_x = cat_x;
    if (abs(cat_x - s_last_cat_x) >= STEP_PX) {
        s_last_cat_x = cat_x;
        s_walk_frame = (s_walk_frame + 1) % BOOT_LOLA_WALK_COUNT;
        lv_img_set_src(g_cat_img, BOOT_LOLA_WALK_FRAMES[s_walk_frame]);
    }
    static const int8_t STRIDE_BOB_Y[BOOT_LOLA_WALK_COUNT] = { 0, -2, -3, 0, -2, -1 };
    lv_obj_set_pos(g_cat_img, cat_x, CAT_WALK_Y + STRIDE_BOB_Y[s_walk_frame]);
    if (g_cat_shadow) lv_obj_set_pos(g_cat_shadow, cat_x + 37, 344);
}

// Wird getriggert, sobald eine Animation ihren Zielwert (z.B. 100%) erreicht hat
static void prog_anim_ready_cb(lv_anim_t * a) {
    if (g_current_boot_state == BOOT_STATE_DONE || g_current_boot_state == BOOT_STATE_FAILED ||
        g_current_boot_state == BOOT_STATE_SKIPPED) {
        if (g_cat_img) {
            lv_img_set_src(g_cat_img, &boot_lola_sit_0);
            lv_obj_set_pos(g_cat_img, CAT_END_X, CAT_SIT_Y);
        }
        if (g_cat_shadow) {
            lv_obj_set_pos(g_cat_shadow, CAT_END_X + 37, 348);
        }
        if (g_cat_mat) {
            lv_obj_set_style_border_color(g_cat_mat, lv_color_hex(BOOT_ACCENT), 0);
            lv_obj_set_style_bg_color(g_cat_mat, lv_color_hex(0x3B4F6B), 0);
        }

        if (!g_blink_timer) {
            s_blink_step  = 0;
            g_blink_timer = lv_timer_create(cat_blink_cb, 260, NULL);
        }

        // Genug Zeit zum Hinsetzen & Zwinkern bei Erfolg/Skip, 2,5s zum Lesen bei Fehler
        const uint32_t wait_time = (g_current_boot_state == BOOT_STATE_FAILED) ? 2500 : 950;
        lv_timer_t * t = lv_timer_create(splash_timer_cb, wait_time, NULL);
        lv_timer_set_repeat_count(t, 1);
    }
}

// Ladebalken und Katze (die Katze folgt dem Balkenwert, prog_anim_cb):
//   WIFI:    laeuft langsam und immer langsamer Richtung 85 % - die Katze
//            bleibt in Bewegung, solange das WLAN braucht. Wechselt die
//            Startfolge das Netz, laeuft sie von dort die halbe Reststrecke
//            bis RETRY_LIMIT_PCT weiter (setWifiAttempt) - kein Ruecksprung.
//   DONE / FAILED / SKIPPED: laeuft vom aktuellen Stand bis 100 %. Die Dauer
//            richtet sich nach der Reststrecke (gleiches Tempo, egal wie frueh
//            das WLAN fertig ist), mindestens FINISH_MIN_MS. Erst am Ziel setzt
//            sich die Katze (prog_anim_ready_cb) - die Animation laeuft also
//            immer vollstaendig durch, auch bei sehr schnellem Start.
static const uint32_t WIFI_PHASE_MS     = 8000;   // 0 -> 85 %, ease_out
static const int      WIFI_PHASE_PCT    = 85;
static const uint32_t FINISH_MS_PER_PCT = 12;     // Tempo der Schlussstrecke
static const uint32_t FINISH_MIN_MS     = 600;
static const int      RETRY_LIMIT_PCT   = 94;     // weitere Versuche naehern sich dem nur an

static void startProgress(int target_pct, uint32_t anim_time, lv_anim_path_cb_t path) {
    static lv_anim_t prog_anim;
    lv_anim_init(&prog_anim);
    lv_anim_set_var(&prog_anim, g_splash_bar);
    lv_anim_set_values(&prog_anim, lv_bar_get_value(g_splash_bar), target_pct);
    lv_anim_set_time(&prog_anim, anim_time);
    lv_anim_set_exec_cb(&prog_anim, prog_anim_cb);
    lv_anim_set_path_cb(&prog_anim, path);
    lv_anim_set_ready_cb(&prog_anim, prog_anim_ready_cb);
    lv_anim_start(&prog_anim);
}

void ViewBootScreen::setInitStep(const char* text, int targetPct, uint32_t animMs) {
    if (!g_splash_bar || !g_cat_img) return;
    if (splash_status_label && text) {
        lv_label_set_text(splash_status_label, text);
    }
    if (targetPct < 0) targetPct = 0;
    if (targetPct > 80) targetPct = 80;
    const int cur = lv_bar_get_value(g_splash_bar);
    if (targetPct > cur) {
        startProgress(targetPct, animMs, lv_anim_path_ease_out);
    }
}

void ViewBootScreen::setBootState(BootState state, const char* extraInfo) {
    if (!g_splash_bar || !g_cat_img) return;
    g_current_boot_state = state;

    const int start_pct = lv_bar_get_value(g_splash_bar);
    int target_pct = start_pct;
    uint32_t anim_time = 1000;
    lv_anim_path_cb_t path = lv_anim_path_ease_out;

    String txt = "";

    switch(state) {
        case BOOT_STATE_WIFI:
            target_pct = WIFI_PHASE_PCT;
            anim_time = WIFI_PHASE_MS;
            txt = tr(StrId::BootConnectingWifi);   // das Netz nennt setWifiAttempt
            break;
        case BOOT_STATE_DONE:
        case BOOT_STATE_FAILED:
        case BOOT_STATE_SKIPPED: {
            target_pct = 100;
            const uint32_t remaining = (uint32_t)(100 - start_pct);
            anim_time = remaining * FINISH_MS_PER_PCT;
            if (anim_time < FINISH_MIN_MS) anim_time = FINISH_MIN_MS;
            path = lv_anim_path_ease_in_out;
            if (state == BOOT_STATE_DONE) {
                char buf[160];
                snprintf(buf, sizeof(buf), tr(StrId::BootWifiDoneFmt), extraInfo ? extraInfo : "");
                txt = buf;
            } else {
                txt = extraInfo;
            }
            if (g_btn_bar) lv_obj_add_flag(g_btn_bar, LV_OBJ_FLAG_HIDDEN);
            break;
        }
        default:
            return;
    }

    if (splash_status_label) {
        lv_label_set_text(splash_status_label, txt.c_str());
    }

    startProgress(target_pct, anim_time, path);
}

// ------------------------------------------------------------------------------
// Knoepfe der Startfolge
// ------------------------------------------------------------------------------
static lv_obj_t* createBootButton(lv_obj_t* parent, const char* text, uint32_t color, lv_event_cb_t cb) {
    lv_obj_t* btn = lv_btn_create(parent);
    lv_obj_remove_style_all(btn);
    lv_obj_set_size(btn, LV_SIZE_CONTENT, 48);
    lv_obj_set_style_radius(btn, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_border_width(btn, 2, 0);
    lv_obj_set_style_border_color(btn, lv_color_hex(color), 0);
    lv_obj_set_style_bg_color(btn, lv_color_hex(color), 0);
    lv_obj_set_style_bg_opa(btn, LV_OPA_TRANSP, 0);
    lv_obj_set_style_bg_opa(btn, LV_OPA_30, LV_STATE_PRESSED);
    lv_obj_set_style_pad_hor(btn, 26, 0);
    lv_obj_set_ext_click_area(btn, 12);

    lv_obj_t* lbl = lv_label_create(btn);
    lv_label_set_text(lbl, text);
    lv_obj_set_style_text_font(lbl, &lv_font_montserrat_20, 0);
    lv_obj_set_style_text_color(lbl, lv_color_hex(color), 0);
    lv_obj_center(lbl);

    lv_obj_add_event_cb(btn, cb, LV_EVENT_CLICKED, NULL);
    UiSound_AttachClick(btn);
    return btn;
}

static void createBootButtons(lv_obj_t* screen) {
    g_btn_bar = lv_obj_create(screen);
    lv_obj_remove_style_all(g_btn_bar);
    lv_obj_clear_flag(g_btn_bar, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_size(g_btn_bar, LV_SIZE_CONTENT, LV_SIZE_CONTENT);
    lv_obj_set_flex_flow(g_btn_bar, LV_FLEX_FLOW_ROW);
    lv_obj_set_style_pad_column(g_btn_bar, 20, 0);
    lv_obj_align(g_btn_bar, LV_ALIGN_BOTTOM_MID, 0, -18);

    g_btn_next = createBootButton(g_btn_bar, tr(StrId::BootNextNet), BOOT_ACCENT,
                                  [](lv_event_t*) { WifiConnect_BootSkip(); });
    createBootButton(g_btn_bar, tr(StrId::BootStartNoWifi), BOOT_MUTED,
                     [](lv_event_t*) { WifiConnect_BootAbort(); });

    lv_obj_add_flag(g_btn_bar, LV_OBJ_FLAG_HIDDEN);
}

void ViewBootScreen::setWifiAttempt(const char* ssid, uint8_t attempt, uint8_t count) {
    if (!g_splash_bar || g_current_boot_state != BOOT_STATE_WIFI) return;

    if (splash_status_label) {
        if (count > 1) lv_label_set_text_fmt(splash_status_label, tr(StrId::BootConnectingSsidCountFmt),
                                             ssid, (unsigned)attempt, (unsigned)count);
        else           lv_label_set_text_fmt(splash_status_label, tr(StrId::BootConnectingSsidFmt), ssid);
    }

    if (g_btn_bar) {
        lv_obj_clear_flag(g_btn_bar, LV_OBJ_FLAG_HIDDEN);
        if (g_btn_next) {
            if (attempt < count) lv_obj_clear_flag(g_btn_next, LV_OBJ_FLAG_HIDDEN);
            else                 lv_obj_add_flag(g_btn_next, LV_OBJ_FLAG_HIDDEN);
        }
    }

    if (attempt > 1) {
        const int now_pct = lv_bar_get_value(g_splash_bar);
        if (now_pct < RETRY_LIMIT_PCT) {
            startProgress(now_pct + (RETRY_LIMIT_PCT - now_pct + 1) / 2, WIFI_PHASE_MS, lv_anim_path_ease_out);
        }
    }
}

// ------------------------------------------------------------------------------
// Nachthimmel (Sterne + Mondsichel) und schwebende Zzz
// ------------------------------------------------------------------------------
static void createNightSky(lv_obj_t* screen) {
    // Mondsichel oben rechts (zwei Kreise mit sanftem Glow)
    lv_obj_t* moon_glow = lv_obj_create(screen);
    lv_obj_remove_style_all(moon_glow);
    lv_obj_set_size(moon_glow, 96, 96);
    lv_obj_set_pos(moon_glow, 1086, 36);
    lv_obj_set_style_radius(moon_glow, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(moon_glow, lv_color_hex(0xFDE68A), 0);
    lv_obj_set_style_bg_opa(moon_glow, 22, 0);

    lv_obj_t* moon = lv_obj_create(screen);
    lv_obj_remove_style_all(moon);
    lv_obj_set_size(moon, 64, 64);
    lv_obj_set_pos(moon, 1102, 52);
    lv_obj_set_style_radius(moon, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(moon, lv_color_hex(0xFDE68A), 0);
    lv_obj_set_style_bg_opa(moon, LV_OPA_COVER, 0);

    lv_obj_t* moon_cut = lv_obj_create(screen);
    lv_obj_remove_style_all(moon_cut);
    lv_obj_set_size(moon_cut, 58, 58);
    lv_obj_set_pos(moon_cut, 1122, 46);
    lv_obj_set_style_radius(moon_cut, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(moon_cut, lv_color_hex(0x0C152B), 0);
    lv_obj_set_style_bg_opa(moon_cut, LV_OPA_COVER, 0);

    struct StarDef { int x, y, sz; uint16_t ms, delay; };
    static const StarDef STARS[] = {
        { 110,  68, 5, 2200,    0 }, { 195, 130, 4, 2700,  400 },
        { 285,  54, 6, 1900,  800 }, { 375, 112, 4, 2500,  200 },
        { 468,  72, 5, 2900, 1100 }, { 810,  66, 5, 2300,  500 },
        { 902, 118, 4, 2600,  900 }, { 995,  58, 6, 2000,  300 },
        {1045, 136, 4, 2800, 1400 }, {1202, 132, 5, 2400,  700 },
        { 148, 228, 4, 3000, 1000 }, {1155, 210, 4, 2700, 1200 },
    };
    for (const StarDef& st : STARS) {
        lv_obj_t* s = lv_obj_create(screen);
        lv_obj_remove_style_all(s);
        lv_obj_set_size(s, st.sz, st.sz);
        lv_obj_set_pos(s, st.x, st.y);
        lv_obj_set_style_radius(s, LV_RADIUS_CIRCLE, 0);
        lv_obj_set_style_bg_color(s, lv_color_hex(0xE2E8F0), 0);
        lv_obj_set_style_bg_opa(s, 110, 0);

        lv_anim_t a;
        lv_anim_init(&a);
        lv_anim_set_var(&a, s);
        lv_anim_set_values(&a, 75, 235);
        lv_anim_set_time(&a, st.ms);
        lv_anim_set_playback_time(&a, st.ms);
        lv_anim_set_delay(&a, st.delay);
        lv_anim_set_repeat_count(&a, LV_ANIM_REPEAT_INFINITE);
        lv_anim_set_exec_cb(&a, anim_opa_cb);
        lv_anim_set_path_cb(&a, lv_anim_path_ease_in_out);
        lv_anim_start(&a);
    }
}

static void createFloatingZ(lv_obj_t* screen, const char* ch, const lv_font_t* font,
                            int x, int y, uint16_t delay_ms) {
    lv_obj_t* lbl = lv_label_create(screen);
    lv_label_set_text(lbl, ch);
    lv_obj_set_style_text_font(lbl, font, 0);
    lv_obj_set_style_text_color(lbl, lv_color_hex(0xBAE6FD), 0);
    lv_obj_set_style_opa(lbl, 0, 0);
    lv_obj_set_pos(lbl, x, y);

    lv_anim_t ay;
    lv_anim_init(&ay);
    lv_anim_set_var(&ay, lbl);
    lv_anim_set_values(&ay, 0, -68);
    lv_anim_set_time(&ay, 2100);
    lv_anim_set_delay(&ay, delay_ms);
    lv_anim_set_repeat_count(&ay, LV_ANIM_REPEAT_INFINITE);
    lv_anim_set_exec_cb(&ay, anim_ty_cb);
    lv_anim_set_path_cb(&ay, lv_anim_path_ease_out);
    lv_anim_start(&ay);

    lv_anim_t ax;
    lv_anim_init(&ax);
    lv_anim_set_var(&ax, lbl);
    lv_anim_set_values(&ax, 0, 18);
    lv_anim_set_time(&ax, 2100);
    lv_anim_set_delay(&ax, delay_ms);
    lv_anim_set_repeat_count(&ax, LV_ANIM_REPEAT_INFINITE);
    lv_anim_set_exec_cb(&ax, anim_tx_cb);
    lv_anim_set_path_cb(&ax, lv_anim_path_ease_in_out);
    lv_anim_start(&ax);

    lv_anim_t ao;
    lv_anim_init(&ao);
    lv_anim_set_var(&ao, lbl);
    lv_anim_set_values(&ao, 225, 0);
    lv_anim_set_time(&ao, 2100);
    lv_anim_set_delay(&ao, delay_ms);
    lv_anim_set_repeat_count(&ao, LV_ANIM_REPEAT_INFINITE);
    lv_anim_set_exec_cb(&ao, anim_opa_cb);
    lv_anim_set_path_cb(&ao, lv_anim_path_linear);
    lv_anim_start(&ao);
}

void ViewBootScreen::show() {
    g_current_boot_state = BOOT_STATE_INIT;
    s_last_cat_x  = -1;
    s_walk_frame  = 0;
    s_blink_step  = 0;
    g_blink_timer = nullptr;

    lv_obj_t * splash_screen = lv_obj_create(NULL);
    if (!splash_screen) return;

    lv_obj_clear_flag(splash_screen, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_style_pad_all(splash_screen, 0, 0);
    lv_obj_set_style_border_width(splash_screen, 0, 0);
    // Einheitliches tiefes Nachtblau ohne 16-Bit-Farbbanding am Panel
    lv_obj_set_style_bg_color(splash_screen, lv_color_hex(0x0D1528), 0);
    lv_obj_set_style_bg_opa(splash_screen, LV_OPA_COVER, 0);

    createNightSky(splash_screen);

    lv_obj_t * splash_title = lv_label_create(splash_screen);
    lv_label_set_text(splash_title, "Lela OS 2");
    lv_obj_set_style_text_font(splash_title, &lv_font_montserrat_48, 0);
    lv_obj_set_style_text_color(splash_title, lv_color_hex(0x38BDF8), 0);
    lv_obj_align(splash_title, LV_ALIGN_TOP_MID, 0, 44);

    // Ladebalken (Track + Gradient-Fortschritt)
    g_splash_bar = lv_bar_create(splash_screen);
    lv_obj_set_pos(g_splash_bar, BAR_X, BAR_Y);
    lv_obj_set_size(g_splash_bar, BAR_W, BAR_H);
    lv_bar_set_range(g_splash_bar, 0, 100);
    lv_bar_set_value(g_splash_bar, 0, LV_ANIM_OFF);
    lv_obj_set_style_radius(g_splash_bar, LV_RADIUS_CIRCLE, LV_PART_MAIN);
    lv_obj_set_style_bg_color(g_splash_bar, lv_color_hex(0x1E293B), LV_PART_MAIN);
    lv_obj_set_style_bg_opa(g_splash_bar, LV_OPA_COVER, LV_PART_MAIN);
    lv_obj_set_style_border_color(g_splash_bar, lv_color_hex(0x334155), LV_PART_MAIN);
    lv_obj_set_style_border_width(g_splash_bar, 1, LV_PART_MAIN);
    lv_obj_set_style_radius(g_splash_bar, LV_RADIUS_CIRCLE, LV_PART_INDICATOR);
    lv_obj_set_style_bg_color(g_splash_bar, lv_color_hex(0x00A0FF), LV_PART_INDICATOR);
    lv_obj_set_style_bg_grad_color(g_splash_bar, lv_color_hex(0x38BDF8), LV_PART_INDICATOR);
    lv_obj_set_style_bg_grad_dir(g_splash_bar, LV_GRAD_DIR_HOR, LV_PART_INDICATOR);

    // Gemuetliche Katzenmatte am Ziel rechts
    g_cat_mat = lv_obj_create(splash_screen);
    lv_obj_remove_style_all(g_cat_mat);
    lv_obj_set_pos(g_cat_mat, MAT_X, MAT_Y);
    lv_obj_set_size(g_cat_mat, MAT_W, MAT_H);
    lv_obj_set_style_radius(g_cat_mat, 12, 0);
    lv_obj_set_style_bg_color(g_cat_mat, lv_color_hex(0x334155), 0);
    lv_obj_set_style_bg_grad_color(g_cat_mat, lv_color_hex(0x1E293B), 0);
    lv_obj_set_style_bg_grad_dir(g_cat_mat, LV_GRAD_DIR_VER, 0);
    lv_obj_set_style_bg_opa(g_cat_mat, LV_OPA_COVER, 0);
    lv_obj_set_style_border_color(g_cat_mat, lv_color_hex(0x64748B), 0);
    lv_obj_set_style_border_width(g_cat_mat, 2, 0);

    lv_obj_t * mat_trim = lv_obj_create(g_cat_mat);
    lv_obj_remove_style_all(mat_trim);
    lv_obj_set_size(mat_trim, MAT_W - 22, 8);
    lv_obj_center(mat_trim);
    lv_obj_set_style_radius(mat_trim, 4, 0);
    lv_obj_set_style_bg_color(mat_trim, lv_color_hex(0x475569), 0);
    lv_obj_set_style_bg_opa(mat_trim, LV_OPA_70, 0);

    // Bodenschatten unter Lola
    g_cat_shadow = lv_obj_create(splash_screen);
    lv_obj_remove_style_all(g_cat_shadow);
    lv_obj_set_size(g_cat_shadow, 94, 14);
    lv_obj_set_pos(g_cat_shadow, CAT_START_X + 37, 344);
    lv_obj_set_style_radius(g_cat_shadow, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(g_cat_shadow, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(g_cat_shadow, 95, 0);

    // Laufende Cartoon-Lola
    g_cat_img = lv_img_create(splash_screen);
    lv_img_set_src(g_cat_img, BOOT_LOLA_WALK_FRAMES[0]);
    lv_obj_set_pos(g_cat_img, CAT_START_X, CAT_WALK_Y);

    // Statuszeile unterhalb des Balkens
    splash_status_label = lv_label_create(splash_screen);
    lv_obj_set_style_text_font(splash_status_label, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(splash_status_label, lv_color_hex(0xCBD5E1), 0);
    lv_label_set_text(splash_status_label, tr(StrId::BootInitHw));
    lv_obj_align(splash_status_label, LV_ALIGN_TOP_MID, 0, 392);

    // Sanfter Nachtlicht-Schein hinter dem schlafenden Baby
    lv_obj_t * baby_glow = lv_obj_create(splash_screen);
    lv_obj_remove_style_all(baby_glow);
    lv_obj_set_size(baby_glow, 260, 210);
    lv_obj_set_pos(baby_glow, (1280 - 260) / 2, 422);
    lv_obj_set_style_radius(baby_glow, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(baby_glow, lv_color_hex(0x38BDF8), 0);
    lv_obj_set_style_bg_opa(baby_glow, 24, 0);

    // Schlafendes Baby auf Wolkenkissen (sanftes Atem-Schweben)
    lv_obj_t * baby_img = lv_img_create(splash_screen);
    lv_img_set_src(baby_img, &boot_baby_sleep);
    lv_obj_set_pos(baby_img, (1280 - boot_baby_sleep.header.w) / 2, 438);

    lv_anim_t a_breath;
    lv_anim_init(&a_breath);
    lv_anim_set_var(&a_breath, baby_img);
    lv_anim_set_values(&a_breath, 0, -5);
    lv_anim_set_time(&a_breath, 1500);
    lv_anim_set_playback_time(&a_breath, 1500);
    lv_anim_set_repeat_count(&a_breath, LV_ANIM_REPEAT_INFINITE);
    lv_anim_set_exec_cb(&a_breath, anim_ty_cb);
    lv_anim_set_path_cb(&a_breath, lv_anim_path_ease_in_out);
    lv_anim_start(&a_breath);

    // Schwebende Zzz ueber dem schlafenden Baby
    createFloatingZ(splash_screen, "z", &lv_font_montserrat_16, 718, 466, 0);
    createFloatingZ(splash_screen, "z", &lv_font_montserrat_20, 734, 456, 650);
    createFloatingZ(splash_screen, "Z", &lv_font_montserrat_28, 750, 446, 1300);

    createBootButtons(splash_screen);

    lv_scr_load(splash_screen);
}
