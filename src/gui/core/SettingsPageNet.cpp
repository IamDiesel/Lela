// ==============================================================================
// SettingsPageNet - Bereich "Verbindungen": WLAN, WLAN-Netze, MQTT, Web-Setup
// ==============================================================================

#include "SettingsPages.h"
#include "I18n.h"
#include "SettingsUi.h"
#include "UiTheme.h"
#include "GuiManager.h"
#include "SharedData.h"
#include "WifiNetworks.h"
#include "WifiConnect.h"
#include "WebSetupLogic.h"
#include "WifiQr.h"
#include "QrScanner.h"
#include "ViewCameraPreview.h"
#include "SlimprotoClient.h"
#include <Preferences.h>
#include <WiFi.h>
#include <vector>
#include <algorithm>

using namespace SettingsUi;

static void refreshNet();   // Live-Werte, siehe unten

static void openPage(lv_event_t* e) {
    playToneI2S(800, 60, true);
    Settings_Navigate((SettingsPage)(uintptr_t)lv_event_get_user_data(e));
}

// ==============================================================================
// Bereich "Verbindungen"
// ==============================================================================
static lv_obj_t* s_wifiChip   = nullptr;
static lv_obj_t* s_mqttChip   = nullptr;
static lv_obj_t* s_webEdSwitch = nullptr;
static Row       s_webEdRow;
static lv_obj_t* s_spkVal     = nullptr;

static void netSwitchChanged(lv_event_t* e) {
    playToneI2S(800, 60, true);
    const bool on = lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED);
    const char* key = (const char*)lv_event_get_user_data(e);
    if (strcmp(key, "wifiEn") == 0) wifiEnabled = on;   // SystemLogic schaltet das WLAN
    else                            mqttEnabled = on;
    Preferences p; p.begin("catmat", false); p.putBool(key, on); p.end();
    refreshNet();
}

static void webEditorChanged(lv_event_t* e) {
    playToneI2S(800, 60, true);
    const bool on = lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED);
    WebSetupLogic_SetEditorEnabled(on);
    refreshNet();
}

void SettingsNet_Build(lv_obj_t* parent) {
    lv_obj_t* pg = page(parent);
    header(pg, tr(StrId::NetPageTitle), tr(StrId::NetPageSub));

    lv_obj_t* card = section(pg, tr(StrId::NetSecNetwork));
    Row r = row(card, tr(StrId::NetWlan));
    s_wifiChip = chip(r, "", Chip::Neutral);
    addSwitch(r, wifiEnabled, netSwitchChanged, (void*)"wifiEn");
    linkRow(card, tr(StrId::NetWlanNet), wifiSsid.length() ? wifiSsid.c_str() : tr(StrId::NetNotSet), tr(StrId::NetSwitchBtn),
            openPage, (void*)(uintptr_t)SettingsPage::Wifi);
    r = row(card, tr(StrId::NetMqtt));
    s_mqttChip = chip(r, "", Chip::Neutral);
    addSwitch(r, mqttEnabled, netSwitchChanged, (void*)"mqttEn");

    card = section(pg, tr(StrId::NetSecSetup), tr(StrId::NetSecSetupDesc));
    s_webEdRow = row(card, tr(StrId::NetWebEditor), tr(StrId::NetWebEditorOffDesc));
    s_webEdSwitch = addSwitch(s_webEdRow, WebSetupLogic_IsEditorEnabled(), webEditorChanged);
    linkRow(card, tr(StrId::NetWebSetup), tr(StrId::NetWebSetupDesc), tr(StrId::Open),
            openPage, (void*)(uintptr_t)SettingsPage::WebSetup);
    linkRow(card, tr(StrId::NetSpeaker), tr(StrId::NetSpeakerSub), "",
            openPage, (void*)(uintptr_t)SettingsPage::Speaker, &s_spkVal);

    refreshNet();
}

// Live-Werte ohne Drossel (Aufbau) bzw. gedrosselt (Hauptschleife).
static void refreshNet() {
    const bool edOn = WebSetupLogic_IsEditorEnabled();
    if (s_webEdSwitch && lv_obj_is_valid(s_webEdSwitch)) {
        const bool checked = lv_obj_has_state(s_webEdSwitch, LV_STATE_CHECKED);
        if (edOn != checked) {
            if (edOn) lv_obj_add_state(s_webEdSwitch, LV_STATE_CHECKED);
            else      lv_obj_clear_state(s_webEdSwitch, LV_STATE_CHECKED);
        }
    }
    if (s_webEdRow.desc) {
        if (edOn && WiFi.status() == WL_CONNECTED) {
            char ubuf[96];
            snprintf(ubuf, sizeof(ubuf), tr(StrId::NetWebEditorDescFmt), WiFi.localIP().toString().c_str());
            setDesc(s_webEdRow, ubuf);
        } else {
            setDesc(s_webEdRow, tr(StrId::NetWebEditorOffDesc));
        }
    }
    if (!s_wifiChip || !s_mqttChip) return;

    if (s_spkVal && lv_obj_is_valid(s_spkVal)) {
        const SlimState st = Slimproto_GetState();
        const char* txt = tr(StrId::Off);
        if (st == SlimState::Playing)        txt = tr(StrId::NetSpeakerPlaying);
        else if (st == SlimState::Preempted) txt = tr(StrId::NetSpeakerPreempted);
        else if (st == SlimState::Paused)    txt = tr(StrId::NetSpeakerPaused);
        else if (st == SlimState::Connected) txt = tr(StrId::Connected);
        else if (st == SlimState::Searching) txt = tr(StrId::NetSpeakerSearching);
        lv_label_set_text(s_spkVal, txt);
    }

    char buf[64];
    if (!wifiEnabled) {
        setChip(s_wifiChip, tr(StrId::Off), Chip::Neutral);
    } else if (WiFi.status() == WL_CONNECTED) {
        snprintf(buf, sizeof(buf), tr(StrId::NetConnectedRssiFmt), (int)WiFi.RSSI());
        setChip(s_wifiChip, buf, Chip::Ok);
    } else {
        setChip(s_wifiChip, tr(StrId::NetConnecting), Chip::Warn);
    }

    if (!mqttEnabled) {
        setChip(s_mqttChip, tr(StrId::Off), Chip::Neutral);
    } else if (mqttClient.connected()) {
        snprintf(buf, sizeof(buf), tr(StrId::NetMqttConnFmt), mqttBroker.c_str());
        setChip(s_mqttChip, buf, Chip::Ok);
    } else {
        setChip(s_mqttChip, tr(StrId::Disconnected), Chip::Warn);
    }
}

void SettingsNet_Update() {
    static uint32_t last = 0;
    if (millis() - last < 1000 && last != 0) return;
    last = millis();
    refreshNet();
}

// ==============================================================================
// Unterseite "WLAN-Netz": gemerkte Netze, Netze in der Naehe, neues Netz
// ==============================================================================
static lv_obj_t* s_taSsid     = nullptr;
static lv_obj_t* s_taPass     = nullptr;
static lv_obj_t* s_nearCard   = nullptr;
static lv_obj_t* s_btnScan    = nullptr;
static std::vector<String> s_known;    // SSIDs der gemerkten Netze (Index = user_data)
static std::vector<String> s_near;     // SSIDs in der Naehe (Index = user_data)
static bool s_scanRunning = false;

static void connectKnown(lv_event_t* e) {
    const size_t i = (size_t)(uintptr_t)lv_event_get_user_data(e);
    const std::vector<WifiNetwork> nets = WifiNetworks_List();
    for (const WifiNetwork& n : nets) {
        if (i < s_known.size() && n.ssid == s_known[i]) {
            playToneI2S(800, 100, true);
            WifiConnect_SwitchTo(n.ssid, n.pass);
            Settings_Back();
            return;
        }
    }
}

// Netz, das die Unterseite "Netz bearbeiten" zeigt (SettingsWifiEdit_Build).
static String s_editSsid;

static void editKnown(lv_event_t* e) {
    const size_t i = (size_t)(uintptr_t)lv_event_get_user_data(e);
    if (i >= s_known.size()) return;
    playToneI2S(800, 60, true);
    s_editSsid = s_known[i];
    Settings_Navigate(SettingsPage::WifiEdit);
}

// Prioritaet aendern. user_data: Index * 2, +1 fuer "nach unten".
static void moveKnown(lv_event_t* e) {
    const uintptr_t code = (uintptr_t)lv_event_get_user_data(e);
    const size_t i = (size_t)(code / 2);
    if (i >= s_known.size()) return;
    playToneI2S(800, 60, true);
    WifiNetworks_Move(s_known[i], (code & 1) ? +1 : -1);
    Settings_Navigate(SettingsPage::Wifi);   // Liste neu aufbauen
}

static void nearClicked(lv_event_t* e) {
    const size_t i = (size_t)(uintptr_t)lv_event_get_user_data(e);
    if (i >= s_near.size()) return;
    playToneI2S(800, 60, true);
    lv_textarea_set_text(s_taSsid, s_near[i].c_str());
    lv_textarea_set_text(s_taPass, "");
}

static void scanClicked(lv_event_t*) {
    if (s_scanRunning) return;
    playToneI2S(800, 60, true);
    // Asynchron: die bestehende Verbindung bleibt, das Ergebnis holt Update ab.
    if (WiFi.scanNetworks(true) == WIFI_SCAN_FAILED) {
        lv_label_set_text(lv_obj_get_child(s_btnScan, 0), tr(StrId::WifiScanFailed));
        return;
    }
    s_scanRunning = true;
    lv_label_set_text(lv_obj_get_child(s_btnScan, 0), tr(StrId::SearchingDots));
    lv_obj_add_state(s_btnScan, LV_STATE_DISABLED);
}

static void showPassChanged(lv_event_t* e) {
    playToneI2S(800, 50, true);
    lv_textarea_set_password_mode(s_taPass, !lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED));
}

static void connectNew(lv_event_t*) {
    String ssid = lv_textarea_get_text(s_taSsid);
    ssid.trim();
    if (ssid.length() == 0) { playToneI2S(400, 150, true); return; }
    playToneI2S(800, 100, true);
    WifiConnect_SwitchTo(ssid, String(lv_textarea_get_text(s_taPass)));
    Settings_Back();
}

// ------------------------------------------------------------------------------
// Neues Netz per QR-Code (Kamera). Der gefundene Code fuellt nur Name und
// Passwort aus - verbunden wird erst mit "Verbinden", das Passwort laesst sich
// vorher mit "Passwort anzeigen" pruefen.
// ------------------------------------------------------------------------------
static Row        s_qrScanRow;
static bool       s_qrScanFound = false;
static WifiQrData s_qrScanData;

// Je Kamerabild (ViewCameraPreview, onFrame): an den QR-Leser geben und
// dessen Fund pruefen. true = WLAN-Code gefunden, Kamera schliessen.
static bool qrScanFrame(const uint16_t* frame) {
    QrScanner_Offer(frame);
    String text;
    if (!QrScanner_TakeResult(text)) return false;
    if (WifiQr_Parse(text, s_qrScanData)) {
        s_qrScanFound = true;
        return true;
    }
    ViewCameraPreview_SetHint(tr(StrId::WifiQrNotWifiHint));
    return false;
}

static void qrScanClosed(bool) {
    QrScanner_Stop();
    if (!s_qrScanFound || !s_taSsid || !s_taPass) return;
    lv_textarea_set_text(s_taSsid, s_qrScanData.ssid.c_str());
    lv_textarea_set_text(s_taPass, s_qrScanData.password.c_str());
    s_qrScanData = WifiQrData();   // Passwort nicht laenger als noetig im Speicher
    playToneI2S(1000, 100, true);
    setDesc(s_qrScanRow, tr(StrId::WifiQrAdoptedDesc));
}

static void qrScanClicked(lv_event_t*) {
    s_qrScanFound = false;
    if (!QrScanner_Start()) {
        setDesc(s_qrScanRow, tr(StrId::WifiQrStartErr));
        return;
    }
    CameraViewConfig cfg = {};
    cfg.title     = tr(StrId::WifiQrTitle);
    cfg.hint      = tr(StrId::WifiQrHint);
    cfg.closeText = tr(StrId::Cancel);
    cfg.mirror    = true;      // wie ein Spiegel: das Handy erscheint dort, wo man es haelt
    cfg.onFrame   = qrScanFrame;
    cfg.onClosed  = qrScanClosed;
    ViewCameraPreview_Open(cfg);
}

void SettingsWifi_Build(lv_obj_t* parent) {
    s_known.clear();
    s_near.clear();

    lv_obj_t* pg = page(parent);
    header(pg, tr(StrId::WifiTitle), tr(StrId::WifiSub), tr(StrId::NavNet), Settings_BackCb);

    lv_obj_t* card = section(pg, tr(StrId::WifiSecSaved), tr(StrId::WifiSecSavedDesc));
    const std::vector<WifiNetwork> nets = WifiNetworks_List();
    const bool online = WiFi.status() == WL_CONNECTED;
    if (nets.empty()) row(card, tr(StrId::WifiEmpty));
    for (size_t i = 0; i < nets.size(); i++) {
        s_known.push_back(nets[i].ssid);
        const bool current = nets[i].ssid == wifiSsid;
        const String desc = nets[i].ip.fixed ? String(tr(StrId::WifiStaticIpPrefix)) + nets[i].ip.ip : String(tr(StrId::WifiDhcp));
        Row r = row(card, nets[i].ssid.c_str(), desc.c_str());
        if (current) chip(r, tr(online ? StrId::Connected : StrId::WifiCurrentConn), online ? Chip::Ok : Chip::Warn);

        if (!current) addButton(r.obj, tr(StrId::WifiConnectBtn), Btn::Tonal, connectKnown, (void*)(uintptr_t)i);
        addButton(r.obj, tr(StrId::Edit), Btn::Tonal, editKnown, (void*)(uintptr_t)i);

        // Prioritaet: eine Stelle hoeher / tiefer. Am Rand der Liste gesperrt.
        lv_obj_t* up = addButton(r.obj, LV_SYMBOL_UP, Btn::Tonal, moveKnown, (void*)(uintptr_t)(i * 2));
        lv_obj_t* down = addButton(r.obj, LV_SYMBOL_DOWN, Btn::Tonal, moveKnown, (void*)(uintptr_t)(i * 2 + 1));
        if (i == 0)               lv_obj_add_state(up, LV_STATE_DISABLED);
        if (i + 1 == nets.size()) lv_obj_add_state(down, LV_STATE_DISABLED);
    }

    // Ein weiteres Netz wird auf einer eigenen Seite eingetragen: Dort gibt es
    // etwas zu bestaetigen ("Verbinden"), hier wirkt jeder Knopf sofort.
    card = section(pg, tr(StrId::WifiSecMore));
    linkRow(card, tr(StrId::WifiNewTitle), tr(StrId::WifiNewDesc),
            "", openPage, (void*)(uintptr_t)SettingsPage::WifiNew);

    // Felder der Seite "Neues Netz" gibt es hier nicht (qrScanClosed prueft sie).
    s_taSsid = nullptr;
    s_taPass = nullptr;
}

// ==============================================================================
// Unterseite "Neues Netz": per QR-Code, aus der Suche oder von Hand
// ==============================================================================
void SettingsWifiNew_Build(lv_obj_t* parent) {
    s_near.clear();

    lv_obj_t* pg = page(parent);
    header(pg, tr(StrId::WifiNewTitle), tr(StrId::WifiNewPageSub), tr(StrId::WifiTitle), Settings_BackCb);

    lv_obj_t* card = section(pg, tr(StrId::WifiSecCreds), tr(StrId::WifiSecCredsDesc));
    s_qrScanRow = row(card, tr(StrId::WifiPerQr), tr(StrId::WifiPerQrDesc));
    addButton(s_qrScanRow.obj, tr(StrId::WifiScanQrBtn), Btn::Tonal, qrScanClicked);
    Row r = row(card, tr(StrId::WifiNearbyRow), tr(StrId::WifiNearbyDesc));
    s_btnScan = addButton(r.obj, tr(StrId::Search), Btn::Tonal, scanClicked);
    r = row(card, tr(StrId::WifiSsidLabel));
    s_taSsid = addTextarea(r, "", tr(StrId::WifiSsidPh), 420);
    r = row(card, tr(StrId::WifiPassLabel));
    s_taPass = addTextarea(r, "", tr(StrId::WifiPassLabel), 420, false, true);
    r = row(card, tr(StrId::WifiShowPass));
    setTransient(addSwitch(r, false, showPassChanged));   // nur Anzeige, nichts zu speichern

    s_nearCard = section(pg, tr(StrId::WifiSecNearby));
    lv_obj_add_flag(lv_obj_get_parent(s_nearCard), LV_OBJ_FLAG_HIDDEN);

    lv_obj_t* bar = actions(pg);
    addButton(bar, tr(StrId::Cancel), Btn::Tonal, Settings_DiscardCb);
    addButton(bar, tr(StrId::WifiConnectBtn), Btn::Primary, connectNew);

    // Eine noch laufende Suche einer frueheren Seite gilt nicht mehr.
    if (s_scanRunning) { WiFi.scanDelete(); s_scanRunning = false; }
}

// ==============================================================================
// Unterseite "Netz bearbeiten": IP-Einstellung eines gemerkten Netzes, vergessen
// ==============================================================================
static lv_obj_t* s_swFixed  = nullptr;
static lv_obj_t* s_taIpAddr = nullptr;
static lv_obj_t* s_taIpGw   = nullptr;
static lv_obj_t* s_taIpMask = nullptr;
static lv_obj_t* s_taIpDns  = nullptr;
static Row       s_fixedRow;

static String fieldText(lv_obj_t* ta) {
    String s = lv_textarea_get_text(ta);
    s.trim();
    return s;
}

// Gespeicherter Wert - sonst, wenn dieses Netz gerade verbunden ist, der
// aktuelle: dann genuegt meist der Schalter.
static String ipFieldDefault(const String& saved, bool connectedHere, IPAddress current) {
    if (saved.length() > 0) return saved;
    if (connectedHere && current != IPAddress((uint32_t)0)) return current.toString();
    return "";
}

static void editSave(lv_event_t*) {
    WifiIpConfig cfg;
    cfg.fixed   = lv_obj_has_state(s_swFixed, LV_STATE_CHECKED);
    cfg.ip      = fieldText(s_taIpAddr);
    cfg.gateway = fieldText(s_taIpGw);
    cfg.subnet  = fieldText(s_taIpMask);
    cfg.dns     = fieldText(s_taIpDns);

    // Nur gueltige Angaben einschalten - sonst bliebe das Geraet in diesem
    // Netz ohne Verbindung.
    if (cfg.fixed && !WifiIpConfig_Valid(cfg)) {
        playToneI2S(400, 150, true);
        setDesc(s_fixedRow, tr(StrId::WifiIpInvalidDesc));
        return;
    }
    playToneI2S(800, 100, true);

    const WifiIpConfig old = WifiNetworks_IpConfigFor(s_editSsid);
    const bool changed = old.fixed != cfg.fixed || old.ip != cfg.ip || old.gateway != cfg.gateway ||
                         old.subnet != cfg.subnet || old.dns != cfg.dns;
    WifiNetworks_SetIpConfig(s_editSsid, cfg);

    // Betrifft es das aktuelle Netz: neu anmelden, damit die Einstellung gilt.
    WifiNetwork net;
    if (changed && s_editSsid == wifiSsid && WifiNetworks_Find(s_editSsid, &net)) {
        WifiConnect_SwitchTo(net.ssid, net.pass);
    }
    Settings_Back();
}

static void forgetConfirmed(void*) {
    WifiNetworks_Forget(s_editSsid);
    Settings_Back();
}

static void editForget(lv_event_t*) {
    playToneI2S(600, 100, true);
    char title[80];
    snprintf(title, sizeof(title), tr(StrId::WifiForgetConfirmFmt), s_editSsid.c_str());
    confirm(title, tr(StrId::WifiForgetConfirmBody),
            tr(StrId::Cancel), tr(StrId::WifiForgetBtn), Btn::Danger, forgetConfirmed);
}

void SettingsWifiEdit_Build(lv_obj_t* parent) {
    lv_obj_t* pg = page(parent);
    header(pg, tr(StrId::WifiEditTitle), s_editSsid.c_str(), tr(StrId::WifiTitle), Settings_BackCb);

    WifiNetwork net;
    if (!WifiNetworks_Find(s_editSsid, &net)) {
        row(section(pg, nullptr), tr(StrId::WifiNoLongerSaved));
        return;
    }
    const bool connectedHere = (net.ssid == wifiSsid) && WiFi.status() == WL_CONNECTED;

    lv_obj_t* card = section(pg, tr(StrId::WifiSecIp), tr(StrId::WifiSecIpDesc));
    s_fixedRow = row(card, tr(StrId::WifiFixedIp), tr(StrId::WifiFixedIpDesc));
    s_swFixed = addSwitch(s_fixedRow, net.ip.fixed, nullptr);
    Row r = row(card, tr(StrId::WifiIpAddr));
    s_taIpAddr = addTextarea(r, ipFieldDefault(net.ip.ip, connectedHere, WiFi.localIP()).c_str(), "z.B. 192.168.2.125", 300);
    r = row(card, tr(StrId::WifiGateway));
    s_taIpGw = addTextarea(r, ipFieldDefault(net.ip.gateway, connectedHere, WiFi.gatewayIP()).c_str(), "z.B. 192.168.2.1", 300);
    r = row(card, tr(StrId::WifiSubnet));
    s_taIpMask = addTextarea(r, ipFieldDefault(net.ip.subnet, connectedHere, WiFi.subnetMask()).c_str(), "255.255.255.0", 300);
    r = row(card, tr(StrId::WifiDns), tr(StrId::WifiDnsDesc));
    s_taIpDns = addTextarea(r, net.ip.dns.c_str(), tr(StrId::WifiDnsPh), 300);

    card = section(pg, tr(StrId::WifiSecNet));
    r = row(card, tr(StrId::WifiForgetRow), tr(StrId::WifiForgetDesc));
    addButton(r.obj, tr(StrId::WifiForgetBtn), Btn::Danger, editForget);

    lv_obj_t* bar = actions(pg);
    addButton(bar, tr(StrId::Discard), Btn::Tonal, Settings_DiscardCb);
    addButton(bar, tr(StrId::Apply), Btn::Primary, editSave);
}

void SettingsWifiNew_Update() {
    if (!s_scanRunning || !s_btnScan) return;
    const int16_t n = WiFi.scanComplete();
    if (n == WIFI_SCAN_RUNNING) return;
    s_scanRunning = false;
    lv_obj_clear_state(s_btnScan, LV_STATE_DISABLED);
    lv_label_set_text(lv_obj_get_child(s_btnScan, 0), tr(StrId::SearchAgain));
    if (n < 0) return;

    // Doppelte SSIDs (mehrere Zugangspunkte) zusammenfassen, staerkstes Signal zuerst.
    struct Net { String ssid; int32_t rssi; };
    std::vector<Net> found;
    for (int16_t i = 0; i < n; i++) {
        const String ssid = WiFi.SSID(i);
        if (ssid.length() == 0) continue;
        auto it = std::find_if(found.begin(), found.end(), [&](const Net& x) { return x.ssid == ssid; });
        if (it == found.end()) found.push_back({ ssid, WiFi.RSSI(i) });
        else if (WiFi.RSSI(i) > it->rssi) it->rssi = WiFi.RSSI(i);
    }
    WiFi.scanDelete();
    std::sort(found.begin(), found.end(), [](const Net& a, const Net& b) { return a.rssi > b.rssi; });
    if (found.size() > 10) found.resize(10);

    lv_obj_clean(s_nearCard);
    lv_obj_clear_flag(lv_obj_get_parent(s_nearCard), LV_OBJ_FLAG_HIDDEN);
    s_near.clear();
    if (found.empty()) row(s_nearCard, tr(StrId::WifiNoneFound));
    for (size_t i = 0; i < found.size(); i++) {
        s_near.push_back(found[i].ssid);
        char desc[24];
        snprintf(desc, sizeof(desc), "%ld dBm", (long)found[i].rssi);
        linkRow(s_nearCard, found[i].ssid.c_str(), desc, "", nearClicked, (void*)(uintptr_t)i);
    }
}

// ==============================================================================
// Unterseite "Web-Setup"
// ==============================================================================
static lv_obj_t* s_webPage = nullptr;

// QR-Ansicht ersetzt die Auswahl. Das Setup lebt nur, solange diese Ansicht
// zu sehen ist: "Beenden", der Zurueck-Link, ein anderer Bereich oder das
// Verlassen der Einstellungen beenden es (SettingsWebSetup_Leave), ohne
// Neustart. Speichern im Browser startet das Tablet neu (Einstellungen wie
// WLAN und feste IP greifen so sauber); ohne Eingabe endet es nach 5 Minuten.
// Aufgeschoben (lv_async_call): Der Klick kommt von einem Knopf der Seite, die
// hier ersetzt wird.
static String      s_qrData, s_qrSteps;
static const char* s_qrTitle = "";
static bool        s_qrActive = false;   // QR-Ansicht offen, Setup gehoert zu ihr

static void endSetupClicked(lv_event_t*) {
    playToneI2S(600, 100, true);
    WebSetupLogic_RequestStop();
    s_qrActive = false;
    Settings_Navigate(SettingsPage::WebSetup);   // zurueck zur Auswahl
}

static void showQrNow(void*) {
    if (!s_webPage || gui.getCurrentScreen() != SCREEN_SETTINGS) return;
    lv_obj_t* pg = page(pageHost(s_webPage));
    s_webPage = pg;
    s_qrActive = true;
    header(pg, s_qrTitle, tr(StrId::WebSetupQrSub), tr(StrId::NavNet), Settings_BackCb);
    qrCard(pg, s_qrData.c_str(), s_qrSteps.c_str(), tr(StrId::WebSetupQrFoot));
    lv_obj_t* bar = actions(pg);
    addButton(bar, tr(StrId::WebSetupEndBtn), Btn::Tonal, endSetupClicked);
}

void SettingsWebSetup_Leave() {
    if (!s_qrActive) return;   // nur die Auswahl offen: nichts zu beenden
    s_qrActive = false;
    WebSetupLogic_RequestStop();
}

void SettingsWebSetup_Update() {
    // Setup von selbst beendet (Zeitlimit): QR-Code ist ungueltig -> Auswahl.
    if (s_qrActive && webSetupMode == 0 && pendingWebSetupMode == 0) {
        s_qrActive = false;
        Settings_Navigate(SettingsPage::WebSetup);
    }
}

static void showQr(const String& qrData, const char* title, const String& steps) {
    s_qrData = qrData;
    s_qrSteps = steps;
    s_qrTitle = title;
    lv_async_call(showQrNow, nullptr);
}

static void startHome(lv_event_t*) {
    if (isSetupScanning) return;
    if (WiFi.status() != WL_CONNECTED) { playToneI2S(400, 150, true); return; }
    playToneI2S(800, 100, true);
    const String ip = WiFi.localIP().toString();
    char steps[192];
    snprintf(steps, sizeof(steps), tr(StrId::WebSetupQrHomeStepsFmt), ip.c_str());
    showQr("http://" + ip, tr(StrId::WebSetupQrHomeTitle), steps);
    pendingWebSetupMode = 2;
}

static void startAp(lv_event_t*) {
    if (isSetupScanning) return;
    playToneI2S(800, 100, true);
    apPassword = String(esp_random() % 90000000 + 10000000);
    char steps[224];
    snprintf(steps, sizeof(steps), tr(StrId::WebSetupQrApStepsFmt), "Lela-Setup", apPassword.c_str(), "192.168.4.1");
    showQr("WIFI:S:Lela-Setup;T:WPA;P:" + apPassword + ";;", tr(StrId::WebSetupQrApTitle), steps);
    pendingWebSetupMode = 1;
}

void SettingsWebSetup_Build(lv_obj_t* parent) {
    lv_obj_t* pg = page(parent);
    s_webPage = pg;
    header(pg, tr(StrId::NetWebSetup), tr(StrId::WebSetupSub), tr(StrId::NavNet), Settings_BackCb);

    lv_obj_t* card = section(pg, tr(StrId::WebSetupSecAccess), tr(StrId::WebSetupSecAccessDesc));
    // Beide Wege sind gleichwertig - gleiche Knopfart wie die uebrigen Zeilen.
    Row r = row(card, tr(StrId::WebSetupHome), tr(StrId::WebSetupHomeDesc));
    lv_obj_t* b = addButton(r.obj, tr(StrId::WebSetupShowQr), Btn::Tonal, startHome);
    if (WiFi.status() != WL_CONNECTED) lv_obj_add_state(b, LV_STATE_DISABLED);
    r = row(card, tr(StrId::WebSetupAp), tr(StrId::WebSetupApDesc));
    addButton(r.obj, tr(StrId::WebSetupShowQr), Btn::Tonal, startAp);
}

// ==============================================================================
// Unterseite "WLAN-Lautsprecher" (Slimproto / Music Assistant)
// ==============================================================================
static lv_obj_t* s_spkChip   = nullptr;
static lv_obj_t* s_spkSw     = nullptr;
static lv_obj_t* s_taSpkName = nullptr;
static lv_obj_t* s_taSpkHost = nullptr;

static void refreshSpeaker(bool force);

static void speakerSwitchChanged(lv_event_t* e) {
    playToneI2S(800, 60, true);
    Slimproto_SetEnabled(lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED));
    refreshSpeaker(true);
}

static void speakerSaveClicked(lv_event_t*) {
    playToneI2S(800, 100, true);
    if (s_taSpkName && lv_obj_is_valid(s_taSpkName)) {
        Slimproto_SetPlayerName(String(lv_textarea_get_text(s_taSpkName)));
    }
    if (s_taSpkHost && lv_obj_is_valid(s_taSpkHost)) {
        Slimproto_SetServerIp(String(lv_textarea_get_text(s_taSpkHost)));
    }
    Settings_Back();
}

void SettingsSpeaker_Build(lv_obj_t* parent) {
    lv_obj_t* pg = page(parent);
    header(pg, tr(StrId::NetSpeaker), tr(StrId::NetSpeakerSub), tr(StrId::NavNet), Settings_BackCb);

    lv_obj_t* card = section(pg, tr(StrId::NetSpeakerEnable), tr(StrId::NetSpeakerApplyDesc));
    Row r = row(card, tr(StrId::NetSpeakerEnable), tr(StrId::NetSpeakerEnableDesc));
    s_spkSw = addSwitch(r, Slimproto_IsEnabled(), speakerSwitchChanged);
    setTransient(s_spkSw);

    r = row(card, tr(StrId::NetSpeakerStatus));
    s_spkChip = chip(r, "", Chip::Neutral);

    r = row(card, tr(StrId::NetSpeakerName));
    s_taSpkName = addTextarea(r, Slimproto_GetPlayerName().c_str(), "Lela Tab5", 320);

    r = row(card, tr(StrId::NetSpeakerServer));
    s_taSpkHost = addTextarea(r, Slimproto_GetServerIp().c_str(), "Auto (UDP 3483)", 320);

    lv_obj_t* bar = actions(pg);
    addButton(bar, tr(StrId::Cancel), Btn::Tonal, Settings_DiscardCb);
    addButton(bar, tr(StrId::Apply), Btn::Primary, speakerSaveClicked);

    refreshSpeaker(true);
}

static void refreshSpeaker(bool force) {
    if (!s_spkChip || !lv_obj_is_valid(s_spkChip)) return;
    static uint32_t last = 0;
    const uint32_t now = millis();
    if (!force && last != 0 && now - last < 500) return;
    last = now;

    const SlimState st = Slimproto_GetState();
    switch (st) {
        case SlimState::Off:
            setChip(s_spkChip, tr(StrId::Off), Chip::Neutral);
            break;
        case SlimState::Searching:
            setChip(s_spkChip, tr(StrId::NetSpeakerSearching), Chip::Warn);
            break;
        case SlimState::Connected: {
            const String srv = Slimproto_GetConnectedServer();
            String txt = tr(StrId::Connected);
            if (srv.length() > 0) txt += " (" + srv + ")";
            setChip(s_spkChip, txt.c_str(), Chip::Ok);
            break;
        }
        case SlimState::Playing:
            setChip(s_spkChip, tr(StrId::NetSpeakerPlaying), Chip::Ok);
            break;
        case SlimState::Paused:
            setChip(s_spkChip, tr(StrId::NetSpeakerPaused), Chip::Neutral);
            break;
        case SlimState::Preempted:
            setChip(s_spkChip, tr(StrId::NetSpeakerPreempted), Chip::Warn);
            break;
    }
}

void SettingsSpeaker_Update() {
    refreshSpeaker(false);
}
