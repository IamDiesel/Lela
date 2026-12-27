// ==============================================================================
// SettingsPageSystem - Bereiche "Anzeige" und "System", Diagnose, Bildschirmfoto
// ==============================================================================

#include "SettingsPages.h"
#include "SettingsUi.h"
#include "I18n.h"
#include "UiTheme.h"
#include "HaTheme.h"
#include "CrashDiag.h"
#include "ColdRestart.h"
#include "HangGuard.h"
#include "I2sRxStartGuard.h"
#include "CameraTab5.h"
#include "ViewCameraPreview.h"
#include "AudioStreamLogic.h"
#include "VideoLogic.h"
#include "DebugFlags.h"
#include "AudioCodecTab5.h"
#include "SharedData.h"
#include <M5Unified.h>
#include <Preferences.h>
#include <WiFi.h>
#include <esp_heap_caps.h>

#include "WifiConnect.h"
#include "DisplayBrightness.h"
#include "Tab5Keyboard.h"
#include "DisplayOrientation.h"

using namespace SettingsUi;

static void refreshSystem();
static void refreshDiag();   // Live-Werte, siehe unten

// Laufzeit als "3 h 12 min" bzw. "12 min 5 s".
static void formatUptime(char* buf, size_t len) {
    const uint32_t s = (millis() - startTime) / 1000;
    if (s >= 3600) snprintf(buf, len, tr(StrId::SysUptimeHourFmt), (unsigned long)(s / 3600), (unsigned long)((s % 3600) / 60));
    else           snprintf(buf, len, tr(StrId::SysUptimeMinFmt), (unsigned long)(s / 60), (unsigned long)(s % 60));
}

static String ipText() {
    if (WiFi.status() != WL_CONNECTED) return tr(StrId::NoWlan);
    String s = WiFi.localIP().toString();
    if (WifiConnect_IsStaticIp()) s += tr(StrId::SysFixedIpTag);
    return s;
}

// ==============================================================================
// Bereich "Anzeige"
// ==============================================================================
static const char* const LANGS[] = { "Deutsch", "English" };
static lv_obj_t* s_brightVal = nullptr;

static void schemeChanged(lv_event_t* e) {
    playToneI2S(800, 60, true);
    UiTheme::setMode((UiThemeMode)segmentedSelected(lv_event_get_target(e)));
}

static void langChanged(lv_event_t* e) {
    playToneI2S(800, 60, true);
    I18n_SetLang((Lang)segmentedSelected(lv_event_get_target(e)));
}

static void brightnessChanged(lv_event_t* e) {
    DisplayBrightness_Set(lv_slider_get_value(lv_event_get_target(e)));
    lv_label_set_text_fmt(s_brightVal, "%d %%", brightnessPercent);
}

static void brightnessReleased(lv_event_t*) {
    playToneI2S(1000, 40, true);
    DisplayBrightness_Save();
}

static void turnChanged(lv_event_t* e) {
    playToneI2S(800, 60, true);
    DisplayOrientation_Set((DisplayTurn)segmentedSelected(lv_event_get_target(e)));
}

static void turnLockChanged(lv_event_t* e) {
    playToneI2S(800, 60, true);
    DisplayOrientation_SetLocked(lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED));
}

// Globale Gegenfarben, Kachelstil und Farbpalette der HA-Widgets (HaTheme).
static void haAdaptChanged(lv_event_t* e) {
    playToneI2S(800, 60, true);
    HaTheme::setAutoAdapt(lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED));
}

static void haStyleChanged(lv_event_t* e) {
    playToneI2S(800, 60, true);
    uint16_t sel = lv_dropdown_get_selected(lv_event_get_target(e));
    if (sel < (uint16_t)HaThemeStyle::Count) {
        HaTheme::setStyle((HaThemeStyle)sel);
    }
}

static void haPaletteChanged(lv_event_t* e) {
    playToneI2S(800, 60, true);
    uint16_t sel = lv_dropdown_get_selected(lv_event_get_target(e));
    if (sel < (uint16_t)HaColorPalette::Count) {
        HaTheme::setPaletteId((HaColorPalette)sel);
    }
}

void SettingsDisplay_Build(lv_obj_t* parent) {
    lv_obj_t* pg = page(parent);
    header(pg, tr(StrId::NavDisplay), tr(StrId::DispSub));

    lv_obj_t* card = section(pg, tr(StrId::DispSecLook), tr(StrId::DispSecLookDesc));
    Row r = row(card, tr(StrId::DispScheme));
    const char* schemes[3] = {
        tr(StrId::DispSchemeDark),
        tr(StrId::DispSchemeLight),
        tr(StrId::DispSchemeAuto),
    };
    segmented(r.obj, schemes, 3, (uint8_t)UiTheme::mode(), schemeChanged);

    r = row(card, tr(StrId::DispLang));
    segmented(r.obj, LANGS, 2, (uint8_t)I18n_GetLang(), langChanged);

    r = row(card, tr(StrId::DispBrightness), tr(StrId::DispBrightnessDesc));
    lv_obj_t* sl = addSlider(r, DISPLAY_BRIGHTNESS_MIN_PERCENT, DISPLAY_BRIGHTNESS_MAX_PERCENT,
                             brightnessPercent, brightnessChanged, &s_brightVal);
    lv_obj_add_event_cb(sl, brightnessReleased, LV_EVENT_RELEASED, nullptr);
    lv_label_set_text_fmt(s_brightVal, "%d %%", brightnessPercent);

    r = row(card, tr(StrId::DispTurn), tr(StrId::DispTurnDesc));
    const char* turns[3] = {
        tr(StrId::DispTurnAuto),
        tr(StrId::DispTurnNormal),
        tr(StrId::DispTurnFlipped),
    };
    segmented(r.obj, turns, 3, (uint8_t)DisplayOrientation_Get(), turnChanged);

    r = row(card, tr(StrId::DispTurnLock), tr(StrId::DispTurnLockDesc));
    addSwitch(r, DisplayOrientation_IsLocked(), turnLockChanged);

    card = section(pg, tr(StrId::DispSecHa), tr(StrId::DispSecHaDesc));

    String styleOpts = String(tr(StrId::HaStyleClassicTile)) + "\n" + tr(StrId::HaStyleSoftPill) + "\n"
                     + tr(StrId::HaStyleVividJewel) + "\n" + tr(StrId::HaStyleNordicFlat) + "\n"
                     + tr(StrId::HaStylePanelPro) + "\n" + tr(StrId::HaStyleWarmBento);
    r = row(card, tr(StrId::DispHaStyle));
    addDropdown(r, styleOpts.c_str(), (uint16_t)HaTheme::style(), haStyleChanged, 280);

    String palOpts = String(tr(StrId::HaPalModern)) + "\n" + tr(StrId::HaPalCozyHome) + "\n"
                   + tr(StrId::HaPalVibrant) + "\n" + tr(StrId::HaPalNordicSoft) + "\n"
                   + tr(StrId::HaPalOcean) + "\n" + tr(StrId::HaPalSunset) + "\n"
                   + tr(StrId::HaPalSignal) + "\n" + tr(StrId::HaPalGraphite);
    r = row(card, tr(StrId::DispHaPalette));
    addDropdown(r, palOpts.c_str(), (uint16_t)HaTheme::paletteId(), haPaletteChanged, 280);

    r = row(card, tr(StrId::DispHaAdapt));
    addSwitch(r, HaTheme::autoAdapt(), haAdaptChanged);
}

// ==============================================================================
// Bereich "System"
// ==============================================================================
static lv_obj_t* s_ipVal     = nullptr;
static lv_obj_t* s_batVal    = nullptr;
static lv_obj_t* s_heapVal   = nullptr;
static lv_obj_t* s_upVal     = nullptr;
static lv_obj_t* s_hwKbdChip = nullptr;
static lv_obj_t* s_btnReboot = nullptr;
static uint32_t  s_rebootArmedMs = 0;

static void hwKbdHideChanged(lv_event_t* e) {
    playToneI2S(800, 60, true);
    Tab5Keyboard_SetHideOsk(lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED));
}

static void hwKbdOnChanged(lv_event_t* e) {
    playToneI2S(800, 60, true);
    Tab5Keyboard_SetEnabled(lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED));
}

static void openPage(lv_event_t* e) {
    playToneI2S(800, 60, true);
    Settings_Navigate((SettingsPage)(uintptr_t)lv_event_get_user_data(e));
}

static void stopScreenshot(lv_event_t*) {
    playToneI2S(600, 100, true);
    pendingScreenshotMode = 2;                 // ViewSettings::update setzt 0 (Server aus)
    Settings_Navigate(SettingsPage::System);   // Zeile neu aufbauen
}

// Neustart mit Rueckfrage im Knopf selbst: erstes Tippen fragt, zweites
// (innerhalb von 4 s) startet neu. Kein Dialog, der den Ablauf unterbricht.
// Mit kurzer Stromlos-Phase (ColdRestart_RestartCold): nach einem Warmstart
// bliebe der Lautsprecher stumm.
static void rebootClicked(lv_event_t*) {
    if (s_rebootArmedMs != 0 && millis() - s_rebootArmedMs < 4000) {
        playToneI2S(800, 100, true);
        ColdRestart_RestartCold("Einstellungen");
    }
    playToneI2S(600, 80, true);
    s_rebootArmedMs = millis();
    lv_label_set_text(lv_obj_get_child(s_btnReboot, 0), tr(StrId::SysRebootConfirm));
}

void SettingsSystem_Build(lv_obj_t* parent) {
    s_rebootArmedMs = 0;
    lv_obj_t* pg = page(parent);
    header(pg, tr(StrId::NavSystem), tr(StrId::SysSub));

    lv_obj_t* card = section(pg, tr(StrId::SysSecDevice));
    Row r = row(card, tr(StrId::SysFirmware));
    addValue(r, (String(tr(StrId::SysBuildPrefix)) + __DATE__).c_str());
    r = row(card, tr(StrId::SysIpAddr));
    s_ipVal = addValue(r, "");
    r = row(card, tr(StrId::SysBattery));
    s_batVal = addValue(r, "");
    r = row(card, tr(StrId::SysFreeHeap));
    s_heapVal = addValue(r, "");
    r = row(card, tr(StrId::SysUptime));
    s_upVal = addValue(r, "");
    linkRow(card, tr(StrId::SysDiag), tr(StrId::SysDiagSub), "", openPage,
            (void*)(uintptr_t)SettingsPage::Diag);

    card = section(pg, tr(StrId::SysSecTools));
    r = row(card, tr(StrId::SysScreenshotRow), tr(StrId::SysScreenshotDesc));
    if (pendingScreenshotMode == 1) {
        chip(r, tr(StrId::Active), Chip::Ok);
        addButton(r.obj, tr(StrId::Stop), Btn::Tonal, stopScreenshot);
    } else {
        addButton(r.obj, tr(StrId::Start), Btn::Tonal, openPage, (void*)(uintptr_t)SettingsPage::Screenshot);
    }
    r = row(card, tr(StrId::SysRebootRow), tr(StrId::SysRebootDesc));
    s_btnReboot = addButton(r.obj, tr(StrId::SysRebootBtn), Btn::Danger, rebootClicked);

    card = section(pg, tr(StrId::SysSecHwKbd));
    r = row(card, tr(StrId::SysHwKbdRow));
    s_hwKbdChip = chip(r, "", Chip::Neutral);
    r = row(card, tr(StrId::SysHwKbdOn), tr(StrId::SysHwKbdOnDesc));
    addSwitch(r, Tab5Keyboard_GetEnabled(), hwKbdOnChanged);
    r = row(card, tr(StrId::SysHwKbdHideOsk), tr(StrId::SysHwKbdHideOskDesc));
    addSwitch(r, Tab5Keyboard_GetHideOsk(), hwKbdHideChanged);

    refreshSystem();
}

// Live-Werte ohne Drossel (Aufbau) bzw. gedrosselt (Hauptschleife).
static void refreshSystem() {
    if (!s_ipVal) return;

    if (s_hwKbdChip && lv_obj_is_valid(s_hwKbdChip)) {
        const bool kConn = Tab5Keyboard_IsConnected();
        setChip(s_hwKbdChip, tr(kConn ? StrId::SysHwKbdConnected : StrId::SysHwKbdMissing),
                kConn ? Chip::Ok : Chip::Neutral);
    }

    char buf[48];
    const String ip = ipText();
    if (strcmp(lv_label_get_text(s_ipVal), ip.c_str()) != 0) lv_label_set_text(s_ipVal, ip.c_str());
    snprintf(buf, sizeof(buf), "%d %%%s", batteryPercent, isBatteryCharging ? tr(StrId::SysChargingTag) : "");
    lv_label_set_text(s_batVal, buf);
    snprintf(buf, sizeof(buf), "%u KB", (unsigned)(heap_caps_get_free_size(MALLOC_CAP_INTERNAL) / 1024));
    lv_label_set_text(s_heapVal, buf);
    formatUptime(buf, sizeof(buf));
    lv_label_set_text(s_upVal, buf);
}

void SettingsSystem_Update() {
    // Rueckfrage des Neustart-Knopfs zuruecknehmen.
    if (s_rebootArmedMs != 0 && millis() - s_rebootArmedMs >= 4000 && s_btnReboot) {
        s_rebootArmedMs = 0;
        lv_label_set_text(lv_obj_get_child(s_btnReboot, 0), tr(StrId::SysRebootBtn));
    }

    static uint32_t last = 0;
    if (millis() - last < 1000 && last != 0) return;
    last = millis();
    refreshSystem();
}

// ==============================================================================
// Unterseite "Diagnose"
// ==============================================================================
enum DiagField : uint8_t { D_MAT, D_INTERVAL, D_KIPPY, D_WIFI, D_MQTT, D_PROXY, D_ALARM, D_COUNT };
static lv_obj_t* s_diag[D_COUNT] = { nullptr };

#if DIAG_TEST_TOOLS
// Testwerkzeuge (DebugFlags.h). Der Absturz-Knopf fragt im Knopf selbst nach
// (zweimal tippen innerhalb von 4 s), wie der Neustart unter System.
static lv_obj_t* s_btnCrash = nullptr;
static uint32_t  s_crashArmedMs = 0;

// user_data = AudioResetKind. Der Testton folgt aus dem Audio-Task.
static void audioResetClicked(lv_event_t* e) {
    AudioStreamLogic_ResetAudio((uint8_t)(uintptr_t)lv_event_get_user_data(e));
}

// Bildabruf der Kamera umschalten: Einzelabruf (Vorgabe, je Bild eine eigene
// Anfrage ohne Fuellbytes der Kamera) oder Strom. Gilt sofort.
static const char* videoFetchText() {
    return tr((VideoLogic_GetFetchMode() == VideoFetchMode::SingleFrame) ? StrId::ToolFetchSingle : StrId::ToolFetchStream);
}

static void videoFetchClicked(lv_event_t* e) {
    const bool single = (VideoLogic_GetFetchMode() == VideoFetchMode::SingleFrame);
    VideoLogic_SetFetchMode(single ? VideoFetchMode::Stream : VideoFetchMode::SingleFrame);
    lv_label_set_text(lv_obj_get_child(lv_event_get_target(e), 0), videoFetchText());
}

// Senderate des Gegensprechens durchschalten; der Knopf zeigt den Wert, der ab
// dem naechsten Druck auf die Sprechtaste gilt. 44100 Hz ist die Vorgabe (Rate
// des Mikrofons, keine Umrechnung).
static void pttRateText(char* buf, size_t len) {
    snprintf(buf, len, "%lu Hz", (unsigned long)AudioStreamLogic_GetPttSendRate());
}

static void pttRateClicked(lv_event_t* e) {
    static const uint32_t RATES[] = { 44100, 48000, 32000, 22050, 16000, 8000 };
    static const size_t   COUNT   = sizeof(RATES) / sizeof(RATES[0]);

    const uint32_t current = AudioStreamLogic_GetPttSendRate();
    size_t next = 0;
    for (size_t i = 0; i < COUNT; i++) {
        if (RATES[i] == current) { next = (i + 1) % COUNT; break; }
    }
    AudioStreamLogic_SetPttSendRate(RATES[next]);

    char text[16];
    pttRateText(text, sizeof(text));
    lv_label_set_text(lv_obj_get_child(lv_event_get_target(e), 0), text);
}

// Paketgroesse des Gegensprechens durchschalten: 500 (Vorgabe, so liest die
// Kamera) -> 250 -> 512 -> 1024.
static void pttPacketText(char* buf, size_t len) {
    snprintf(buf, len, tr(StrId::ToolBytesFmt), (unsigned)AudioStreamLogic_GetPttPacketBytes());
}

static void pttPacketClicked(lv_event_t* e) {
    static const size_t SIZES[] = { 500, 250, 512, 1024 };
    static const size_t COUNT   = sizeof(SIZES) / sizeof(SIZES[0]);

    const size_t current = AudioStreamLogic_GetPttPacketBytes();
    size_t next = 0;
    for (size_t i = 0; i < COUNT; i++) {
        if (SIZES[i] == current) { next = (i + 1) % COUNT; break; }
    }
    AudioStreamLogic_SetPttPacketBytes(SIZES[next]);

    char text[16];
    pttPacketText(text, sizeof(text));
    lv_label_set_text(lv_obj_get_child(lv_event_get_target(e), 0), text);
}

// Kamera Stufe 1: Sensor ansprechen; Ergebnis im Knopf und im Monitor.
static void cameraProbeClicked(lv_event_t* e) {
    const CameraProbeResult r = CameraTab5_Probe();
    char text[40];
    if (!r.clockOk)        snprintf(text, sizeof(text), "%s", tr(StrId::ToolProbeClockErr));
    else if (!r.ack)       snprintf(text, sizeof(text), "%s", tr(StrId::ToolProbeNoAck));
    else if (r.isSc202cs)  snprintf(text, sizeof(text), "OK: SC2356");
    else                   snprintf(text, sizeof(text), "ID 0x%04X", r.chipId);
    lv_label_set_text(lv_obj_get_child(lv_event_get_target(e), 0), text);
}

static void crashClicked(lv_event_t*) {
    if (s_crashArmedMs != 0 && millis() - s_crashArmedMs < 4000) {
        CrashDiag_TriggerCrash();
    }
    playToneI2S(600, 80, true);
    s_crashArmedMs = millis();
    lv_label_set_text(lv_obj_get_child(s_btnCrash, 0), tr(StrId::ToolCrashConfirm));
}
#endif

void SettingsDiag_Build(lv_obj_t* parent) {
    memset(s_diag, 0, sizeof(s_diag));
    lv_obj_t* pg = page(parent);
    header(pg, tr(StrId::SysDiag), tr(StrId::DiagSub), tr(StrId::NavSystem), Settings_BackCb);

    lv_obj_t* card = section(pg, tr(StrId::DiagSecBle));
    s_diag[D_MAT]      = addValue(row(card, tr(StrId::DiagMat)), "");
    s_diag[D_INTERVAL] = addValue(row(card, tr(StrId::DiagInterval)), "");
    s_diag[D_KIPPY]    = addValue(row(card, tr(StrId::DiagKippy)), "");

    card = section(pg, tr(StrId::DiagSecNet));
    s_diag[D_WIFI]  = addValue(row(card, tr(StrId::NetWlan)), "");
    s_diag[D_MQTT]  = addValue(row(card, tr(StrId::NetMqtt)), "");
    s_diag[D_PROXY] = addValue(row(card, "Proxy"), "");

    card = section(pg, tr(StrId::DiagSecAlarm));
    s_diag[D_ALARM] = addValue(row(card, tr(StrId::DiagCatAlarm)), "");

    // Letzter Start: Kalt- oder Warmstart und Reset-Grund (CrashDiag).
    card = section(pg, tr(StrId::DiagSecStart), tr(StrId::DiagSecStartDesc));
    char start[96];
    snprintf(start, sizeof(start), "%s, %s",
             tr(CrashDiag_WasColdStart() ? StrId::DiagColdstart : StrId::DiagWarmstart),
             CrashDiag_ResetReasonText());
    addValue(row(card, tr(StrId::DiagLastStart)), start);
    snprintf(start, sizeof(start), "%lu", (unsigned long)CrashDiag_GetPanicCount());
    addValue(row(card, tr(StrId::DiagCrashCount)), start);

    // Letzter eingefrorener Zustand, den der Waechter beendet hat (HangGuard).
    const uint32_t hangs = HangGuard_Count();
    Row hangRow = row(card, tr(StrId::DiagLastHang),
                      hangs ? HangGuard_LastReport() : tr(StrId::DiagNoHang));
    snprintf(start, sizeof(start), tr(StrId::DiagHangTotalFmt), (unsigned long)hangs);
    addValue(hangRow, start);

    // Mikrofonstarts fuer das Gegensprechen und wie viele davon der Schutz
    // I2sRxStartGuard abgelehnt hat (jeder waere frueher ein Haenger gewesen).
    I2sRxGuardStats mic;
    I2sRxStartGuard_GetStats(&mic);
    snprintf(start, sizeof(start), tr(StrId::DiagMicStatsFmt),
             (unsigned long)mic.refused, (unsigned long)mic.starts, (unsigned long)mic.maxWaitUs);
    addValue(row(card, tr(StrId::DiagMicStarts), tr(StrId::DiagMicStartsDesc)), start);

#if DIAG_TEST_TOOLS
    card = section(pg, tr(StrId::DiagSecTools), tr(StrId::DiagSecToolsDesc));
    Row r;

    // --- Video (13.12.2026) ---------------------------------------------------
    r = row(card, tr(StrId::ToolFetchTitle), tr(StrId::ToolFetchDesc));
    addButton(r.obj, videoFetchText(), Btn::Tonal, videoFetchClicked);

    // --- Gegensprechen (17.11.2026) -------------------------------------------
    {
        char rateText[16];
        pttRateText(rateText, sizeof(rateText));
        r = row(card, tr(StrId::ToolPttRateTitle), tr(StrId::ToolPttRateDesc));
        addButton(r.obj, rateText, Btn::Tonal, pttRateClicked);

        char packetText[16];
        pttPacketText(packetText, sizeof(packetText));
        r = row(card, tr(StrId::ToolPttSizeTitle), tr(StrId::ToolPttSizeDesc));
        addButton(r.obj, packetText, Btn::Tonal, pttPacketClicked);
    }
    r = row(card, tr(StrId::ToolMicRefuseTitle), tr(StrId::ToolMicRefuseDesc));
    addButton(r.obj, tr(StrId::ToolMicRefuseBtn), Btn::Tonal, [](lv_event_t*) { I2sRxStartGuard_TestRefuseNext(); });

    // --- Audio-Kette zuruecksetzen ---------------------------------------------
    // Je Theorie ein Knopf (AudioCodecTab5.h). Danach ertoent ein Testton.
    struct AudioReset { StrId title; StrId desc; AudioResetKind kind; };
    static const AudioReset RESETS[] = {
        { StrId::ToolResetCodecTitle,    StrId::ToolResetCodecDesc,    AudioResetKind::Codec  },
        { StrId::ToolResetI2sTitle,      StrId::ToolResetI2sDesc,      AudioResetKind::I2s    },
        { StrId::ToolResetMicTitle,      StrId::ToolResetMicDesc,      AudioResetKind::MicAdc },
        { StrId::ToolResetAmpTitle,      StrId::ToolResetAmpDesc,      AudioResetKind::Amp    },
        { StrId::ToolResetUsbTitle,      StrId::ToolResetUsbDesc,      AudioResetKind::UsbPads },
        { StrId::ToolResetCodecClkTitle, StrId::ToolResetCodecClkDesc, AudioResetKind::CodecClocked },
        { StrId::ToolResetPadHoldTitle,  StrId::ToolResetPadHoldDesc,  AudioResetKind::PadHold },
        { StrId::ToolLineCheckTitle,     StrId::ToolLineCheckDesc,     AudioResetKind::LineCheck },
        { StrId::ToolSoundTestTitle,     StrId::ToolSoundTestDesc,     AudioResetKind::SoundTest },
        { StrId::ToolFirstToneTitle,     StrId::ToolFirstToneDesc,     AudioResetKind::FirstTone },
        { StrId::ToolSweepTitle,         StrId::ToolSweepDesc,         AudioResetKind::ToneSweep },
        { StrId::ToolAllTitle,           StrId::ToolAllDesc,           AudioResetKind::All },
    };
    for (const AudioReset& a : RESETS) {
        r = row(card, tr(a.title), tr(a.desc));
        addButton(r.obj, tr(StrId::Reset), Btn::Tonal, audioResetClicked, (void*)(uintptr_t)a.kind);
    }
    r = row(card, tr(StrId::ToolPowerCycleTitle), tr(StrId::ToolPowerCycleDesc));
    addButton(r.obj, tr(StrId::ToolPowerCycleBtn), Btn::Tonal, [](lv_event_t*) { ColdRestart_Now("Diagnose", ColdRestartReport::None); });
    r = row(card, tr(StrId::ToolDeepSleepTitle), tr(StrId::ToolDeepSleepDesc));
    addButton(r.obj, tr(StrId::ToolDeepSleepBtn), Btn::Tonal, [](lv_event_t*) { CrashDiag_DeepSleepRestart(); });
    r = row(card, tr(StrId::ToolCrashTitle), tr(StrId::ToolCrashDesc));
    s_crashArmedMs = 0;
    s_btnCrash = addButton(r.obj, tr(StrId::ToolCrashBtn), Btn::Danger, crashClicked);

    card = section(pg, tr(StrId::ToolSecCamera), tr(StrId::ToolSecCameraDesc));
    r = row(card, tr(StrId::ToolProbeTitle), tr(StrId::ToolProbeDesc));
    addButton(r.obj, tr(StrId::ToolProbeBtn), Btn::Tonal, cameraProbeClicked);
    r = row(card, tr(StrId::ToolPreviewTitle), tr(StrId::ToolPreviewDesc));
    addButton(r.obj, tr(StrId::ToolPreviewOpen), Btn::Tonal, [](lv_event_t*) {
        CameraViewConfig cfg = {};
        cfg.title     = tr(StrId::ToolPreviewModalTitle);
        cfg.closeText = tr(StrId::Close);
        cfg.showStats = true;
        ViewCameraPreview_Open(cfg);
    });
#endif

    refreshDiag();
}

// Live-Werte ohne Drossel (Aufbau) bzw. gedrosselt (Hauptschleife).
static void refreshDiag() {
    if (!s_diag[D_MAT]) return;

    char buf[64];
    lv_label_set_text(s_diag[D_MAT], tr(!matEnabled ? StrId::Off : (connected ? StrId::Connected : StrId::Disconnected)));
    snprintf(buf, sizeof(buf), "%d ms", (int)avgInterval);
    lv_label_set_text(s_diag[D_INTERVAL], buf);

    const bool seen = lastCatSeenTime != 0 && millis() - lastCatSeenTime <= 30000;
    if (!kippyEnabled) snprintf(buf, sizeof(buf), "%s", tr(StrId::Off));
    else if (seen)     snprintf(buf, sizeof(buf), "%s, %d dBm", tr(StrId::Active), catRssi);
    else               snprintf(buf, sizeof(buf), "%s", tr(StrId::CatAbsent));
    lv_label_set_text(s_diag[D_KIPPY], buf);

    if (WiFi.status() == WL_CONNECTED) snprintf(buf, sizeof(buf), tr(StrId::NetConnectedRssiFmt), (int)WiFi.RSSI());
    else                               snprintf(buf, sizeof(buf), "%s", tr(wifiEnabled ? StrId::Disconnected : StrId::Off));
    lv_label_set_text(s_diag[D_WIFI], buf);
    lv_label_set_text(s_diag[D_MQTT], tr(mqttClient.connected() ? StrId::Connected : StrId::Disconnected));

    const bool proxyOnline = millis() - proxyLastUpdate < 15000;
    snprintf(buf, sizeof(buf), tr(StrId::DiagProxyFmt), proxyOnline ? proxyStatusMsg.c_str() : "Offline", proxyWifiRssi);
    lv_label_set_text(s_diag[D_PROXY], buf);
    lv_label_set_text(s_diag[D_ALARM], tr(alarmActive ? StrId::Active : StrId::DiagAlarmReady));
}

void SettingsDiag_Update() {
#if DIAG_TEST_TOOLS
    // Rueckfrage des Absturz-Knopfs zuruecknehmen.
    if (s_crashArmedMs != 0 && millis() - s_crashArmedMs >= 4000 && s_btnCrash) {
        s_crashArmedMs = 0;
        lv_label_set_text(lv_obj_get_child(s_btnCrash, 0), tr(StrId::ToolCrashBtn));
    }
#endif
    static uint32_t last = 0;
    if (millis() - last < 1000 && last != 0) return;
    last = millis();
    refreshDiag();
}

// ==============================================================================
// Unterseite "Bildschirmfoto im Browser"
// ==============================================================================
static void screenshotStop(lv_event_t*) {
    playToneI2S(600, 100, true);
    pendingScreenshotMode = 2;   // ViewSettings::update: Server aus, zurueck
}

void SettingsScreenshot_Build(lv_obj_t* parent) {
    lv_obj_t* pg = page(parent);
    header(pg, tr(StrId::ShotTitle), tr(StrId::ShotSub), tr(StrId::NavSystem), Settings_BackCb);

    if (WiFi.status() != WL_CONNECTED) {
        lv_obj_t* card = section(pg, nullptr);
        row(card, tr(StrId::ShotNoWifiTitle), tr(StrId::ShotNoWifiDesc));
        return;
    }

    pendingScreenshotMode = 1;   // WebSetupLogic startet den Webserver
    const String url = "http://" + WiFi.localIP().toString() + "/screenshot";
    char stepsBuf[256];
    snprintf(stepsBuf, sizeof(stepsBuf), tr(StrId::ShotStepsFmt), url.c_str());
    qrCard(pg, url.c_str(), stepsBuf, tr(StrId::ShotFoot));

    lv_obj_t* bar = actions(pg);
    addButton(bar, tr(StrId::Stop), Btn::Tonal, screenshotStop);
    addButton(bar, tr(StrId::Done), Btn::Primary, Settings_BackCb);
}

void SettingsScreenshot_Update() {}
