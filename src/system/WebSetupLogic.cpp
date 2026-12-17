#include "WebSetupLogic.h"
#include "WebHaEditor.h"
#include "WebGameManager.h"
#include "I18n.h"
#include "SharedData.h"
#include "CameraProfiles.h"
#include "BabyService.h"
#include "HttpUrl.h"
#include <WiFi.h>
#include <LittleFS.h>
#include "ViewHomeAssistant.h"
#include "HaConfigLogic.h"
#include "HaWebsocketLogic.h"
#include <M5Unified.h> // NEU: Für den Display-Zugriff
#include "WifiNetworks.h"
#include "WifiConnect.h"
#include "ColdRestart.h"
#include "DebugFlags.h"
#include "PttCapture.h"
#include "secrets.h"

extern bool lvgl_port_lock(uint32_t timeout_ms);
extern void lvgl_port_unlock(void);

// Globale Variable für den chunk-weisen Datei-Upload
static File fsUploadFile;

// Ergebnis des letzten Layout-Uploads (/import_ha). Der Upload-Handler setzt
// es, der Antwort-Handler meldet es danach an den Browser.
static bool   haImportOk      = false;
static bool   haImportTooBig  = false;
static String haImportMessage = "";
static bool serverRunning = false; // Speichert den Status des Webservers
static volatile bool s_stopRequested = false;   // WebSetupLogic_RequestStop()
static bool s_webEditorEnabled = false;         // HA Web-Konfigurator im Heimnetz (nur bei Bedarf)
static bool s_gamesServerEnabled = false;       // Spiele-Manager /games im Heimnetz (nur bei Bedarf)
static uint32_t s_webEditorLastActivityMs = 0;
static constexpr uint32_t WEB_EDITOR_TIMEOUT_MS = 30UL * 60UL * 1000UL;

bool WebSetupLogic_IsEditorEnabled() {
    return s_webEditorEnabled;
}

void WebSetupLogic_SetEditorEnabled(bool on) {
    s_webEditorEnabled = on;
    if (on) s_webEditorLastActivityMs = millis();
}

bool WebSetupLogic_IsGamesServerEnabled() {
    return s_gamesServerEnabled;
}

void WebSetupLogic_SetGamesServerEnabled(bool on) {
    s_gamesServerEnabled = on;
    if (on) s_webEditorLastActivityMs = millis();
}

void WebSetupLogic_TouchActivity() {
    if (webSetupMode > 0) webSetupStartTime = millis();
    if (s_webEditorEnabled || s_gamesServerEnabled) s_webEditorLastActivityMs = millis();
}

// Wert fuer ein HTML-Attribut (value='...', data-...='...'). Ohne das
// zerbrach z. B. ein Passwort mit ' oder < das Formular.
static String htmlEscape(const String& in) {
    String out;
    out.reserve(in.length() + 8);
    for (size_t i = 0; i < in.length(); i++) {
        const char c = in[i];
        switch (c) {
            case '&':  out += "&amp;";  break;
            case '<':  out += "&lt;";   break;
            case '>':  out += "&gt;";   break;
            case '"':  out += "&quot;"; break;
            case '\'': out += "&#39;";  break;
            default:   out += c;        break;
        }
    }
    return out;
}

// Feld fuer die feste IP: gespeicherter Wert, sonst (falls verbunden) der
// aktuelle - dann genuegt meist das Haekchen.
static String ipFieldValue(const String& saved, IPAddress current) {
    if (saved.length() > 0) return saved;
    if (WiFi.status() == WL_CONNECTED && current != IPAddress((uint32_t)0)) return current.toString();
    return "";
}

// ------------------------------------------------------------------------------
// Felder mit Rueckfall auf secrets.h
// ------------------------------------------------------------------------------
// Diese Felder zeigen nur, was im Geraet gespeichert ist. Ist nichts
// gespeichert, bleibt das Feld leer und der Platzhalter nennt den Rueckfall.
// Beim Speichern loescht ein leeres Feld den Schluessel - dann gilt wieder
// secrets.h (siehe prefOrSecret in SharedData.cpp). Frueher standen hier die
// wirksamen Werte; jedes Speichern schrieb so die Rueckfallwerte fest ins NVS.
static String storedText(const char* key) {
    return preferences.isKey(key) ? preferences.getString(key, "") : String();
}

static String storedNumber(const char* key) {
    const int v = preferences.isKey(key) ? preferences.getInt(key, 0) : 0;
    return (v > 0) ? String(v) : String();
}

static String storedPortAllowZero(const char* key) {
    return preferences.isKey(key) ? String(preferences.getInt(key, 0)) : String();
}

#ifndef SECRET_CAM_STARTER_PORT
#define SECRET_CAM_STARTER_PORT CAM_STARTER_PORT_DEFAULT
#endif
#ifndef SECRET_CAM_STARTER_TOKEN
#define SECRET_CAM_STARTER_TOKEN ""
#endif

// Ein Eingabefeld mit Beschriftung. `placeholder` ist bereits HTML-sicher.
static String inputField(const char* label, const char* type, const char* name,
                         const String& value, const String& placeholder) {
    String f = "<label>";
    f += label;
    f += "</label><input type='";
    f += type;
    f += "' name='";
    f += name;
    f += "' value='" + htmlEscape(value) + "'";
    if (placeholder.length() > 0) f += " placeholder='" + placeholder + "'";
    f += ">";
    return f;
}

// Auswahlliste. `options` als "Wert|Text;Wert|Text;...", `selected` = Wert.
static String selectField(const char* label, const char* name, const char* options, int selected) {
    String f = "<label>";
    f += label;
    f += "</label><select name='";
    f += name;
    f += "'>";
    String opts(options);
    int start = 0;
    while (start < (int)opts.length()) {
        int end = opts.indexOf(';', start);
        if (end < 0) end = opts.length();
        const String item = opts.substring(start, end);
        start = end + 1;
        const int bar = item.indexOf('|');
        if (bar <= 0) continue;
        const String value = item.substring(0, bar);
        f += "<option value='" + value + "'";
        if (value.toInt() == selected) f += " selected";
        f += ">" + item.substring(bar + 1) + "</option>";
    }
    f += "</select>";
    return f;
}

// Speichert ein Feld mit Rueckfall: leer -> Schluessel entfernen.
static void saveOrClearText(const char* key) {
    if (!server.hasArg(key)) return;
    String v = server.arg(key);
    v.trim();
    if (v.length() > 0) preferences.putString(key, v);
    else if (preferences.isKey(key)) preferences.remove(key);
}

static void saveOrClearNumber(const char* key) {
    if (!server.hasArg(key)) return;
    const int v = server.arg(key).toInt();
    if (v > 0) preferences.putInt(key, v);
    else if (preferences.isKey(key)) preferences.remove(key);
}

static Lang portalLang() {
    if (server.hasArg("lang")) return I18n_ParseLangCode(server.arg("lang").c_str(), I18n_GetLang());
    return I18n_GetLang();
}

void WebSetupLogic_Init() {
    s_webEditorEnabled = false;
    s_gamesServerEnabled = false;
    WebHaEditor_RegisterRoutes();
    WebGameManager_RegisterRoutes();

    // --- HTML AUSLIEFERN (Setup) ---
    server.on("/", HTTP_GET, []() {
        const Lang lang = portalLang();
        const char* lc = I18n_LangCode(lang);
        String html = String("<!DOCTYPE html><html lang='") + lc + "'><head><meta charset='UTF-8'><meta name='viewport' content='width=device-width, initial-scale=1.0'>";
        html += "<title>Lela OS Setup</title>";
        html += "<style>";
        html += "body { font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; background-color: #121212; color: #ffffff; padding: 20px; max-width: 600px; margin: 0 auto; }";
        html += "h1 { color: #00A0FF; text-align: center; margin-bottom: 10px; }";
        html += ".langbar { text-align: center; margin-bottom: 24px; font-size: 14px; color: #aaa; }";
        html += ".langbar a { color: #00A0FF; text-decoration: none; margin: 0 8px; }";
        html += ".langbar a.act { color: #fff; font-weight: bold; text-decoration: underline; }";
        html += "h2 { border-bottom: 1px solid #333; padding-bottom: 5px; color: #FF8800; margin-top: 30px; }";
        html += "label { display: block; margin-top: 15px; margin-bottom: 5px; font-size: 14px; color: #aaa; }";
        html += "input[type='text'], input[type='password'], input[type='number'] { width: 100%; padding: 12px; border: none; border-radius: 6px; background-color: #2a2a2a; color: #fff; font-size: 16px; box-sizing: border-box; }";
        html += "input[type='submit'] { width: 100%; padding: 15px; margin-top: 40px; border: none; border-radius: 6px; background-color: #00A0FF; color: white; font-size: 18px; font-weight: bold; cursor: pointer; }";
        html += "input[type='submit']:hover { background-color: #0088CC; }";
        html += ".btn-export { display:block; text-align:center; padding:15px; background-color:#2980B9; color:white; text-decoration:none; border-radius:6px; margin-bottom:15px; font-weight:bold; }";
        html += ".btn-import { background-color:#8E44AD !important; margin-top:10px !important; }";
        html += ".import-box { background-color:#222; padding:15px; border-radius:6px; margin-bottom: 30px; }";
        html += "select { width: 100%; padding: 12px; border: none; border-radius: 6px; background-color: #2a2a2a; color: #fff; font-size: 16px; }";
        html += ".chk { display:flex; align-items:center; gap:8px; color:#ddd; margin-top:10px; }";
        html += ".chk input { width:20px; height:20px; }";
        html += ".btn-small { margin-top:8px; padding:8px 12px; border:none; border-radius:6px; background:#555; color:#fff; font-size:14px; cursor:pointer; }";
        html += ".hint { font-size:13px; color:#888; margin-top:6px; }";
        html += "</style>";
        // Kleine Helfer (kein externes Skript - das Portal laeuft auch ohne Internet).
        html += "<script>";
        // Gemerktes Netz gewaehlt: Zugangsdaten und SEINE IP-Einstellung einsetzen.
        html += "function pickNet(s){var o=s.options[s.selectedIndex];if(!o.dataset.s)return;";
        html += "document.getElementById('ssid').value=o.dataset.s;document.getElementById('pw').value=o.dataset.p;";
        html += "document.getElementById('ipFix').checked=(o.dataset.f=='1');";
        html += "document.getElementsByName('ipAddr')[0].value=o.dataset.a;document.getElementsByName('ipGw')[0].value=o.dataset.g;";
        html += "document.getElementsByName('ipMask')[0].value=o.dataset.m;document.getElementsByName('ipDns')[0].value=o.dataset.d;ipToggle();}";
        html += "function showPw(c,id){document.getElementById(id).type=c.checked?'text':'password';}";
        html += "function forgetNet(){var s=document.getElementById('known');var o=s.options[s.selectedIndex];if(!o.dataset.s)return;";
        html += "document.getElementById('forgetSsid').value=o.dataset.s;document.getElementById('forgetForm').submit();}";
        html += "function ipToggle(){document.getElementById('ipBox').style.display=document.getElementById('ipFix').checked?'block':'none';}";
        html += "function camToggle(){var t=document.getElementById('profType').value,am=document.getElementById('audioMode').value;";
        html += "document.getElementById('camBabyBox').style.display=(t=='0')?'block':'none';";
        html += "document.getElementById('camCustomBox').style.display=(t!='0')?'block':'none';";
        html += "document.getElementById('snapFpsBox').style.display=(t=='2')?'block':'none';";
        html += "document.getElementById('audUdpBox').style.display=(t=='0'&&am=='1')?'block':'none';";
        html += "document.getElementById('audHttpBox').style.display=(am=='2'||am=='3')?'block':'none';";
        html += "document.getElementById('audPcmBox').style.display=(am=='2')?'block':'none';}";
        html += "</script></head><body>";
        
        html += "<h1>Lela OS Setup</h1>";
        html += "<div class='langbar'>" + String(trLang(lang, StrId::WebLangLabel)) + ": ";
        html += "<a href='/?lang=de'" + String(lang == Lang::De ? " class='act'" : "") + ">Deutsch</a> · ";
        html += "<a href='/?lang=en'" + String(lang == Lang::En ? " class='act'" : "") + ">English</a></div>";

        html += "<a href='/ha_editor' class='btn-export' style='background-color:#27AE60;'>" + String(trLang(lang, StrId::WebHaEditorBtn)) + "</a>";

        html += "<h2>" + String(trLang(lang, StrId::WebHaBackupTitle)) + "</h2>";
        html += "<p style='font-size: 14px; color: #aaa;'>" + String(trLang(lang, StrId::WebHaBackupDesc)) + "</p>";
        html += "<a href='/export_ha' class='btn-export'>" + String(trLang(lang, StrId::WebHaBackupDownload)) + "</a>";
        
        html += "<div class='import-box'>";
        html += "<form method='POST' action='/import_ha?lang=" + String(lc) + "' enctype='multipart/form-data'>";
        html += "<label style='margin-top:0;'>" + String(trLang(lang, StrId::WebHaBackupUploadLabel)) + "</label>";
        html += "<input type='file' name='backup' accept='.json' style='margin-bottom:5px; width: 100%; color: #fff;'>";
        html += "<input type='submit' value='" + String(trLang(lang, StrId::WebHaBackupRestoreBtn)) + "' class='btn-import'>";
        html += "</form></div>";

        // Eigenes Formular zum Vergessen eines Netzes (Formulare duerfen nicht
        // verschachtelt werden; forgetNet() fuellt und sendet es).
        html += "<form id='forgetForm' method='POST' action='/wifi_forget'><input type='hidden' name='ssid' id='forgetSsid'><input type='hidden' name='lang' value='" + String(lc) + "'></form>";

        // --- KAMERA-PROFILE (Multi-Profile CRUD ohne Neustart) ---
        {
            const uint8_t profCount = CameraProfiles_Count();
            const uint8_t actIdx    = CameraProfiles_GetActiveIndex();
            bool editNew = (server.hasArg("edit") && server.arg("edit") == "new");
            int editIdx  = editNew ? -1 : (server.hasArg("edit") ? server.arg("edit").toInt() : (int)actIdx);
            if (!editNew && (editIdx < 0 || editIdx >= (int)profCount)) editIdx = (int)actIdx;

            html += "<h2>" + String(trLang(lang, StrId::WebCamTitle)) + "</h2>";
            html += "<p class='hint'>" + String(trLang(lang, StrId::BabySecProfilesDesc)) + "</p>";
            html += "<div class='import-box'>";
            for (uint8_t i = 0; i < profCount; i++) {
                CameraProfile p = {};
                if (!CameraProfiles_GetCopy(i, &p)) continue;
                const char* tTxt = trLang(lang, p.type == CameraType::BabyCam ? StrId::BabyProfTypeBabyCam
                                         : (p.type == CameraType::HttpMjpeg ? StrId::BabyProfTypeMjpeg : StrId::BabyProfTypeSnapshot));
                html += "<div style='display:flex;justify-content:space-between;align-items:center;padding:8px 0;border-bottom:1px solid #333;gap:8px;'>";
                html += "<div><strong>" + htmlEscape(p.name) + "</strong> <span style='color:#aaa;font-size:13px;'>(" + String(tTxt) + ")";
                if (i == actIdx) html += " &middot; <span style='color:#27AE60;font-weight:bold;'>" + String(trLang(lang, StrId::BabyProfileActiveTag)) + "</span>";
                html += "</span></div><div style='display:flex;gap:6px;flex-wrap:wrap;'>";
                html += "<a class='btn-small' style='margin-top:0;text-decoration:none;' href='/?edit=" + String(i) + "&lang=" + String(lc) + "'>" + String(trLang(lang, StrId::Edit)) + "</a>";
                if (i != actIdx) {
                    html += "<form method='POST' action='/profile_activate' style='margin:0;'><input type='hidden' name='idx' value='" + String(i) + "'><input type='hidden' name='lang' value='" + String(lc) + "'><button type='submit' class='btn-small' style='margin-top:0;background:#2980B9;'>" + String(trLang(lang, StrId::Active)) + "</button></form>";
                }
                if (profCount > 1) {
                    html += "<form method='POST' action='/profile_delete' style='margin:0;'><input type='hidden' name='idx' value='" + String(i) + "'><input type='hidden' name='lang' value='" + String(lc) + "'><button type='submit' class='btn-small' style='margin-top:0;background:#882222;'>" + String(trLang(lang, StrId::Delete)) + "</button></form>";
                }
                html += "</div></div>";
            }
            if (profCount < MAX_CAMERA_PROFILES) {
                html += "<div style='margin-top:12px;'><a class='btn-small' style='text-decoration:none;background:#27AE60;' href='/?edit=new&lang=" + String(lc) + "'>" + String(trLang(lang, StrId::WebCamAddProfile)) + "</a></div>";
            }
            html += "</div>";

            CameraProfile ep = {};
            if (editNew) {
                CameraProfiles_SetDefaults(&ep, CameraType::HttpMjpeg);
                ep.name[0] = '\0';
            } else {
                CameraProfiles_GetCopy((uint8_t)editIdx, &ep);
            }
            const String fromSecrets = trLang(lang, StrId::WebSecretsPh);
            html += "<div class='import-box'>";
            html += "<h3 style='margin-top:0;color:#00A0FF;'>" + String(trLang(lang, editNew ? StrId::BabyProfNewTitle : StrId::BabyProfEditTitle)) + "</h3>";
            html += "<form action='/profile_save' method='POST'>";
            html += "<input type='hidden' name='idx' value='" + (editNew ? String("new") : String(editIdx)) + "'>";
            html += "<input type='hidden' name='lang' value='" + String(lc) + "'>";
            html += inputField(trLang(lang, StrId::BabyProfName), "text", "profName", ep.name, trLang(lang, StrId::BabyProfNamePh));

            html += "<label>" + String(trLang(lang, StrId::BabyProfType)) + "</label><select id='profType' name='profType' onchange='camToggle()'>";
            html += "<option value='0'" + String(ep.type == CameraType::BabyCam ? " selected" : "") + ">" + String(trLang(lang, StrId::BabyProfTypeBabyCam)) + "</option>";
            html += "<option value='1'" + String(ep.type == CameraType::HttpMjpeg ? " selected" : "") + ">" + String(trLang(lang, StrId::BabyProfTypeMjpeg)) + "</option>";
            html += "<option value='2'" + String(ep.type == CameraType::HttpSnapshot ? " selected" : "") + ">" + String(trLang(lang, StrId::BabyProfTypeSnapshot)) + "</option>";
            html += "</select>";

            html += "<div id='camBabyBox' style='display:" + String(ep.type == CameraType::BabyCam ? "block" : "none") + ";'>";
            html += inputField(trLang(lang, StrId::BabyProfIp), "text", "babyIp", ep.babyIp, htmlEscape(SECRET_STREAM_IP));
            html += inputField(trLang(lang, StrId::BabyProfStarterPort), "number", "starterPort", String(ep.starterPort), String(SECRET_CAM_STARTER_PORT));
            html += inputField(trLang(lang, StrId::BabyProfStarterTok), "password", "starterToken", "", ep.starterToken[0] ? fromSecrets : trLang(lang, StrId::BabyProfStarterTokPh));
            html += "</div>";

            html += "<div id='camCustomBox' style='display:" + String(ep.type != CameraType::BabyCam ? "block" : "none") + ";'>";
            html += inputField(trLang(lang, StrId::BabyProfVideoUrl), "text", "videoUrl", ep.videoUrl, trLang(lang, StrId::BabyProfUrlPh));
            html += inputField(trLang(lang, StrId::BabyProfAuthUser), "text", "authUser", ep.authUser, trLang(lang, StrId::BabyProfAuthUserPh));
            html += inputField(trLang(lang, StrId::BabyProfAuthPass), "password", "authPass", "", ep.authPass[0] ? fromSecrets : trLang(lang, StrId::BabyProfAuthPassPh));
            html += "<div id='snapFpsBox' style='display:" + String(ep.type == CameraType::HttpSnapshot ? "block" : "none") + ";'>";
            html += inputField(trLang(lang, StrId::BabyProfSnapFps), "number", "snapFps", String(ep.snapshotMaxFps), "1..20");
            html += "</div>";
            html += "<p class='hint'>" + String(trLang(lang, StrId::BabyProfHttpsNote)) + "</p>";
            html += "</div>";

            html += "<label>" + String(trLang(lang, StrId::BabyProfAudioMode)) + "</label><select id='audioMode' name='audioMode' onchange='camToggle()'>";
            html += "<option value='0'" + String(ep.audioMode == ProfileAudioMode::None ? " selected" : "") + ">" + String(trLang(lang, StrId::None)) + "</option>";
            html += "<option value='1'" + String(ep.audioMode == ProfileAudioMode::BabyCamUdp ? " selected" : "") + ">" + String(trLang(lang, StrId::BabyAudioSrcUdp)) + "</option>";
            html += "<option value='2'" + String(ep.audioMode == ProfileAudioMode::HttpPcm ? " selected" : "") + ">HTTP PCM (WAV)</option>";
            html += "<option value='3'" + String(ep.audioMode == ProfileAudioMode::HttpAac ? " selected" : "") + ">HTTP AAC</option>";
            html += "</select>";

            html += "<div id='audUdpBox' style='display:" + String(ep.type == CameraType::BabyCam && ep.audioMode == ProfileAudioMode::BabyCamUdp ? "block" : "none") + ";'>";
            html += inputField(trLang(lang, StrId::BabyAudioPortIn), "number", "audioUdpIn", String(ep.audioUdpPortIn), String(AUDIO_UDP_PORT_IN_DEFAULT));
            html += inputField(trLang(lang, StrId::BabyAudioPortOut), "number", "audioUdpOut", String(ep.audioUdpPortOut), String(AUDIO_UDP_PORT_OUT_DEFAULT));
            html += "</div>";

            html += "<div id='audHttpBox' style='display:" + String(ep.audioMode == ProfileAudioMode::HttpPcm || ep.audioMode == ProfileAudioMode::HttpAac ? "block" : "none") + ";'>";
            html += inputField(trLang(lang, StrId::BabyProfAudioUrl), "text", "audioUrl", ep.audioUrl, "http://...");
            html += "<div id='audPcmBox' style='display:" + String(ep.audioMode == ProfileAudioMode::HttpPcm ? "block" : "none") + ";'>";
            html += selectField(trLang(lang, StrId::BabyAudioRate), "audioRate",
                                "8000|8000 Hz;11025|11025 Hz;16000|16000 Hz;22050|22050 Hz;32000|32000 Hz;44100|44100 Hz;48000|48000 Hz",
                                (int)ep.audioPcmRate);
            html += selectField(trLang(lang, StrId::BabyAudioChannels), "audioCh", "1|Mono;2|Stereo", (int)ep.audioPcmChannels);
            html += "</div></div>";

            if (editNew) {
                html += "<label class='chk'><input type='checkbox' name='setActive' value='1' checked> " + String(trLang(lang, StrId::BabyProfSetActive)) + "</label>";
            }
            html += "<input type='submit' value='" + String(trLang(lang, StrId::Save)) + "' style='margin-top:20px;background-color:#27AE60;'>";
            html += "</form></div>";
        }

        html += "<form action='/save' method='POST'>";
        html += "<label>" + String(trLang(lang, StrId::WebLangLabel)) + "</label><select name='lang'>";
        html += "<option value='de'" + String(lang == Lang::De ? " selected" : "") + ">Deutsch</option>";
        html += "<option value='en'" + String(lang == Lang::En ? " selected" : "") + ">English</option>";
        html += "</select>";

        html += "<h2>" + String(trLang(lang, StrId::WebWifiTitle)) + "</h2>";

        const std::vector<WifiNetwork> known = WifiNetworks_List();
        if (!known.empty()) {
            html += "<label>" + String(trLang(lang, StrId::WebWifiSavedList)) + "</label><select id='known' onchange='pickNet(this)'>";
            html += "<option value=''>" + String(trLang(lang, StrId::WebWifiNewOpt)) + "</option>";
            for (size_t i = 0; i < known.size(); i++) {
                const String s = htmlEscape(known[i].ssid);
                const WifiIpConfig& kip = known[i].ip;
                html += "<option value='" + String((unsigned)i) + "' data-s='" + s + "' data-p='" + htmlEscape(known[i].pass) + "'";
                html += " data-f='" + String(kip.fixed ? "1" : "0") + "' data-a='" + htmlEscape(kip.ip) + "' data-g='" + htmlEscape(kip.gateway) + "'";
                html += " data-m='" + htmlEscape(kip.subnet) + "' data-d='" + htmlEscape(kip.dns) + "'";
                if (known[i].ssid == wifiSsid) html += " selected";
                html += ">" + s + "</option>";
            }
            html += "</select>";
            html += "<button type='button' class='btn-small' onclick='forgetNet()'>" + String(trLang(lang, StrId::WebWifiForgetBtn)) + "</button>";
            html += "<p class='hint'>" + String(trLang(lang, StrId::WebWifiSavedHint)) + "</p>";
        }

        html += "<label>SSID</label><input type='text' id='ssid' name='wifiSsid' value='" + htmlEscape(wifiSsid) + "'>";
        html += "<label>" + String(trLang(lang, StrId::WifiPassLabel)) + "</label><input type='password' id='pw' name='wifiPass' value='" + htmlEscape(wifiPass) + "'>";
        html += "<label class='chk'><input type='checkbox' onclick=\"showPw(this,'pw')\"> " + String(trLang(lang, StrId::WifiShowPass)) + "</label>";

        // Die IP-Einstellung gehoert zum Netz (WifiNetworks): hier die des
        // aktuellen; pickNet() setzt beim Wechsel die des gewaehlten ein.
        const WifiIpConfig ipCfg = WifiNetworks_IpConfigFor(wifiSsid);
        html += "<h2>" + String(trLang(lang, StrId::WebNetIpTitle)) + "</h2>";
        html += "<label class='chk'><input type='checkbox' id='ipFix' name='ipFix' value='1' onclick='ipToggle()'";
        if (ipCfg.fixed) html += " checked";
        html += "> " + String(trLang(lang, StrId::WebNetFixedChk)) + "</label>";
        html += "<p class='hint'>" + String(trLang(lang, StrId::WebNetFixedHint)) + "</p>";
        html += "<div id='ipBox' style='display:" + String(ipCfg.fixed ? "block" : "none") + ";'>";
        html += "<label>" + String(trLang(lang, StrId::WifiIpAddr)) + "</label><input type='text' name='ipAddr' placeholder='192.168.2.125' value='" + htmlEscape(ipFieldValue(ipCfg.ip, WiFi.localIP())) + "'>";
        html += "<label>" + String(trLang(lang, StrId::WifiGateway)) + "</label><input type='text' name='ipGw' placeholder='192.168.2.1' value='" + htmlEscape(ipFieldValue(ipCfg.gateway, WiFi.gatewayIP())) + "'>";
        html += "<label>" + String(trLang(lang, StrId::WifiSubnet)) + "</label><input type='text' name='ipMask' placeholder='255.255.255.0' value='" + htmlEscape(ipFieldValue(ipCfg.subnet, WiFi.subnetMask())) + "'>";
        html += "<label>" + String(trLang(lang, StrId::WifiDns)) + "</label><input type='text' name='ipDns' value='" + htmlEscape(ipCfg.dns) + "'>";
        html += "</div>";

        // Ab hier Felder mit Rueckfall auf secrets.h (siehe storedText()).
        // Lesend oeffnen genuegt; der Namensraum existiert nach Data_Init().
        preferences.begin("catmat", true);
        const String fromSecrets = trLang(lang, StrId::WebSecretsPh);
        html += "<p class='hint'>" + String(trLang(lang, StrId::WebEmptySecretsHint)) + "</p>";

        html += "<h2>" + String(trLang(lang, StrId::WebBleTitle)) + "</h2>";
        html += inputField((String(trLang(lang, StrId::CatSetMat)) + " MAC").c_str(), "text", "macM", storedText("macM"), htmlEscape(SECRET_MAC_MAT));
        html += inputField("Kippy MAC", "text", "macK", storedText("macK"), htmlEscape(SECRET_MAC_KIPPY));

        html += "<h2>" + String(trLang(lang, StrId::WebHaTitle)) + "</h2>";
        html += inputField("HA IP", "text", "haIP", storedText("haIP"), htmlEscape(SECRET_HA_IP));
        html += inputField("HA Port", "number", "haPort", storedNumber("haPort"), String(SECRET_HA_PORT));

        html += "<h2>" + String(trLang(lang, StrId::WebMqttTitle)) + "</h2>";
        html += inputField(trLang(lang, StrId::WebBrokerIp), "text", "mqIP", storedText("mqIP"), trLang(lang, StrId::WebBrokerIpPh));
        html += inputField("Port", "number", "mqPort", storedNumber("mqPort"), String(SECRET_MQTT_PORT));
        html += inputField(trLang(lang, StrId::WebUser), "text", "mqUser", storedText("mqUser"), fromSecrets);
        html += "<label>" + String(trLang(lang, StrId::WifiPassLabel)) + "</label><input type='password' id='mqpw' name='mqPass' value='" + htmlEscape(storedText("mqPass")) + "' placeholder='" + fromSecrets + "'>";
        html += "<label class='chk'><input type='checkbox' onclick=\"showPw(this,'mqpw')\"> " + String(trLang(lang, StrId::WifiShowPass)) + "</label>";
        preferences.end();

        html += "<input type='submit' value='" + String(trLang(lang, StrId::WebSaveBtn)) + "'>";
        html += "</form></body></html>";

        server.send(200, "text/html", html);
    });

    // =========================================================
    // NEU: SCREENSHOT FRONTEND (HTML)
    // =========================================================
    server.on("/screenshot", HTTP_GET, []() {
        const Lang lang = portalLang();
        const char* lc = I18n_LangCode(lang);
        String html = String("<!DOCTYPE html><html lang='") + lc + "'><head><meta charset='UTF-8'><meta name='viewport' content='width=device-width, initial-scale=1.0'>";
        html += "<title>" + String(trLang(lang, StrId::WebShotTitle)) + "</title>";
        html += "<style>";
        html += "body { font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; background-color: #121212; color: #ffffff; padding: 20px; max-width: 600px; margin: 0 auto; text-align: center; }";
        html += "h1 { color: #00A0FF; margin-bottom: 30px; }";
        html += ".btn { display:block; text-align:center; padding:15px; border-radius:6px; margin-bottom:15px; font-weight:bold; text-decoration:none; border:none; width:100%; box-sizing:border-box; font-size:18px; cursor:pointer; }";
        html += ".btn-capture { background-color:#27AE60; color:white; }";
        html += ".btn-capture:hover { background-color:#219150; }";
        html += ".btn-exit { background-color:#AA0000; color:white; }";
        html += ".btn-exit:hover { background-color:#880000; }";
        html += "</style>";
        html += "<script>";
        html += "function exitScreenshot() { fetch('/exit_screenshot', {method: 'POST'}).then(() => { document.body.innerHTML = '<h2>" + String(trLang(lang, StrId::WebShotDoneTitle)) + "</h2><p style=\"color:#aaa;\">" + String(trLang(lang, StrId::WebShotDoneBody)) + "</p>'; }); }";
        html += "</script>";
        html += "</head><body>";
        html += "<h1>" + String(trLang(lang, StrId::WebShotTitle)) + "</h1>";
        html += "<p style='color: #aaa; margin-bottom: 30px;'>" + String(trLang(lang, StrId::WebShotDesc)) + "</p>";
        html += "<a href='/capture' class='btn btn-capture'>" + String(trLang(lang, StrId::WebShotCapture)) + "</a>";
        html += "<button onclick='exitScreenshot()' class='btn btn-exit'>" + String(trLang(lang, StrId::WebShotExit)) + "</button>";
        html += "</body></html>";
        server.send(200, "text/html", html);
    });

    // =========================================================
    // NEU: SCREENSHOT BACKEND (STREAMING)
    // =========================================================
    server.on("/capture", HTTP_GET, []() {
        uint32_t width = 1280;
        uint32_t height = 720;
        uint32_t rowSize = width * 3; // 3840 Bytes pro Zeile (ist durch 4 teilbar, erfordert kein BMP-Padding!)
        uint32_t imageSize = rowSize * height;
        uint32_t fileSize = 54 + imageSize;

        // Standard BMP Header
        uint8_t header[54] = {
            'B', 'M',
            (uint8_t)(fileSize), (uint8_t)(fileSize >> 8), (uint8_t)(fileSize >> 16), (uint8_t)(fileSize >> 24),
            0, 0, 0, 0,
            54, 0, 0, 0,
            40, 0, 0, 0,
            (uint8_t)(width), (uint8_t)(width >> 8), (uint8_t)(width >> 16), (uint8_t)(width >> 24),
            (uint8_t)(height), (uint8_t)(height >> 8), (uint8_t)(height >> 16), (uint8_t)(height >> 24),
            1, 0,
            24, 0,
            0, 0, 0, 0,
            (uint8_t)(imageSize), (uint8_t)(imageSize >> 8), (uint8_t)(imageSize >> 16), (uint8_t)(imageSize >> 24),
            0, 0, 0, 0,
            0, 0, 0, 0,
            0, 0, 0, 0,
            0, 0, 0, 0
        };

        server.setContentLength(fileSize);
        server.sendHeader("Content-Disposition", "attachment; filename=\"lela_screenshot.bmp\"");
        server.send(200, "image/bmp", "");

        server.client().write(header, 54);

        // Wir reservieren RAM nur für eine EINZIGE Pixelzeile! (Verhindert Abstürze durch Out-of-Memory)
        uint8_t* rowBuffer = (uint8_t*)malloc(rowSize);
        if (!rowBuffer) return;

        // BMPs werden von unten nach oben (Bottom-Up) gespeichert
        for (int y = height - 1; y >= 0; y--) {
            lvgl_port_lock(portMAX_DELAY); // Grafik-Sperre für sauberes Bild
            M5.Display.readRectRGB(0, y, width, 1, rowBuffer);
            lvgl_port_unlock();

            // M5 liefert RGB, BMP verlangt BGR -> Rot und Blau tauschen
            for (int i = 0; i < width; i++) {
                uint8_t r = rowBuffer[i*3];
                rowBuffer[i*3] = rowBuffer[i*3 + 2];
                rowBuffer[i*3 + 2] = r;
            }
            server.client().write(rowBuffer, rowSize);
        }
        free(rowBuffer);
    });

#if DIAG_TEST_TOOLS
    // =========================================================
    // Diagnose: Mitschnitt des letzten Gegensprechens als WAV (PttCapture.h)
    // =========================================================
    server.on("/ptt_capture", HTTP_GET, []() {
        const int16_t* samples = nullptr;
        size_t count = 0;
        uint32_t rateHz = 0;
        if (!PttCapture_Get(&samples, &count, &rateHz)) {
            server.send(404, "text/plain", trLang(portalLang(), StrId::WebPttNoCapture));
            return;
        }

        const uint32_t dataBytes = (uint32_t)(count * sizeof(int16_t));
        uint8_t header[PTT_WAV_HEADER_BYTES];
        PttCapture_WavHeader(header, dataBytes, rateHz);

        server.setContentLength(PTT_WAV_HEADER_BYTES + dataBytes);
        server.sendHeader("Content-Disposition", "attachment; filename=\"lela_ptt.wav\"");
        server.send(200, "audio/wav", "");
        server.client().write(header, PTT_WAV_HEADER_BYTES);

        // In Haeppchen: der Netzwerkstapel nimmt keine 800 KB am Stueck.
        const uint8_t* p = (const uint8_t*)samples;
        size_t left = dataBytes;
        while (left > 0) {
            const size_t chunk = left > 4096 ? 4096 : left;
            if (server.client().write(p, chunk) != chunk) break;   // Verbindung weg
            p    += chunk;
            left -= chunk;
        }
    });
#endif

    // =========================================================
    // NEU: EXIT SCREENSHOT ROUTE
    // =========================================================
    server.on("/exit_screenshot", HTTP_POST, []() {
        pendingScreenshotMode = 2; // Signalisiert dem Frontend, das Overlay zu schließen
        server.send(200, "text/plain", "OK");
    });

    // --- IMPORT / EXPORT ROUTEN ---
    server.on("/export_ha", HTTP_GET, []() {
        if (LittleFS.exists("/ha_config.json")) {
            File file = LittleFS.open("/ha_config.json", "r");
            server.sendHeader("Content-Type", "application/json");
            server.sendHeader("Content-Disposition", "attachment; filename=\"lela_ha_backup.json\"");
            server.streamFile(file, "application/json");
            file.close();
        } else {
            server.send(404, "text/plain", trLang(portalLang(), StrId::WebNoHaBackup));
        }
    });

    // Upload einer Layout-Sicherung.
    // Ablauf: Datei in eine Zwischenablage schreiben -> vollstaendig pruefen ->
    // erst dann Anzeige und Live-Datei ersetzen (HaConfigLogic::ImportFromFile).
    // Frueher wurde direkt in die Live-Datei geschrieben, ohne Pruefung, und die
    // Anzeige lud sie nie - das naechste Speichern schrieb den alten Stand zurueck.
    // Webserver und GUI laufen beide im loopTask; der Austausch von
    // 'dashboards' hier ist damit nicht nebenlaeufig zur Oberflaeche.
    server.on("/import_ha", HTTP_POST, []() {
        const Lang lang = portalLang();
        const bool ok = haImportOk;
        String html = String("<!DOCTYPE html><html lang='") + I18n_LangCode(lang) + "'><head><meta charset='UTF-8'><meta name='viewport' content='width=device-width, initial-scale=1'><style>body{font-family:sans-serif; background:#121212; color:#00A0FF; text-align:center; padding-top:50px;} h2.err{color:#E74C3C;} a{color:#fff; text-decoration:none; padding:10px 20px; background:#2980B9; border-radius:5px; display:inline-block; margin-top:20px;}</style></head><body>";
        if (ok) {
            html += "<h2>" + String(trLang(lang, StrId::WebHaImportOkTitle)) + "</h2><p style='color:#fff;'>" + String(trLang(lang, StrId::WebHaImportOkBody)) + "</p>";
        } else {
            html += "<h2 class='err'>" + String(trLang(lang, StrId::WebHaImportErrTitle)) + "</h2><p style='color:#fff;'>" + haImportMessage + "</p><p style='color:#aaa;'>" + String(trLang(lang, StrId::WebHaImportErrBody)) + "</p>";
        }
        html += "<a href='/?lang=" + String(I18n_LangCode(lang)) + "'>" + String(trLang(lang, StrId::WebBackToSetup)) + "</a></body></html>";
        server.send(ok ? 200 : 400, "text/html", html);
    }, []() {
        HTTPUpload& upload = server.upload();

        if (upload.status == UPLOAD_FILE_START) {
            haImportOk = false;
            haImportTooBig = false;
            haImportMessage = "Keine Datei empfangen.";
            if (fsUploadFile) fsUploadFile.close();
            fsUploadFile = LittleFS.open(HaConfigLogic::UPLOAD_PATH, "w");
            if (!fsUploadFile) haImportMessage = "Datei konnte auf dem Geraet nicht angelegt werden.";

        } else if (upload.status == UPLOAD_FILE_WRITE) {
            if (!fsUploadFile || haImportTooBig) return;
            // Groessengrenze schon waehrend des Empfangs pruefen, damit eine
            // falsche (grosse) Datei den Flash nicht volllaufen laesst.
            if (upload.totalSize > HaConfigLogic::MAX_FILE_BYTES) {
                haImportTooBig = true;
                fsUploadFile.close();
                LittleFS.remove(HaConfigLogic::UPLOAD_PATH);
                return;
            }
            if (fsUploadFile.write(upload.buf, upload.currentSize) != upload.currentSize) {
                haImportMessage = "Schreibfehler auf dem Geraet (Speicher voll?).";
                fsUploadFile.close();
                LittleFS.remove(HaConfigLogic::UPLOAD_PATH);
            }

        } else if (upload.status == UPLOAD_FILE_END) {
            if (haImportTooBig) {
                haImportMessage = "Datei ist zu gross.";
                return;
            }
            if (!fsUploadFile) return;   // Fehler ist bereits in haImportMessage
            fsUploadFile.close();

            String err;
            haImportOk = HaConfigLogic::ImportFromFile(HaConfigLogic::UPLOAD_PATH, err);
            if (haImportOk) {
                Serial.println("[WebSetup] Layout-Backup uebernommen.");
                HaWebsocketLogic_UpdateTrackedEntities();
                // Neuaufbau, falls der HA-Screen gerade offen ist. Sonst baut
                // ihn der naechste Aufruf von build() ohnehin aus dem neuen Stand.
                ViewHomeAssistant::pendingHaReload = true;
            } else {
                Serial.printf("[WebSetup] Layout-Backup abgelehnt: %s\n", err.c_str());
                haImportMessage = err;
            }

        } else if (upload.status == UPLOAD_FILE_ABORTED) {
            // Verbindung abgebrochen: halbe Datei verwerfen, nichts uebernehmen.
            if (fsUploadFile) fsUploadFile.close();
            LittleFS.remove(HaConfigLogic::UPLOAD_PATH);
            haImportOk = false;
            haImportMessage = "Upload abgebrochen.";
        }
    });

    // --- FORMULAR SPEICHERN ---
    server.on("/save", HTTP_POST, []() {
        const Lang lang = server.hasArg("lang")
                              ? I18n_ParseLangCode(server.arg("lang").c_str(), I18n_GetLang())
                              : I18n_GetLang();
        if (server.hasArg("lang")) {
            I18n_SetLang(lang, false);
        }
        preferences.begin("catmat", false);
        if(server.hasArg("wifiSsid")) { wifiSsid = server.arg("wifiSsid"); preferences.putString("wifiSsid", wifiSsid); }
        if(server.hasArg("wifiPass")) { wifiPass = server.arg("wifiPass"); preferences.putString("wifiPass", wifiPass); }
        // Felder mit Rueckfall: leer = secrets.h. Die Variablen im RAM werden
        // nicht angefasst - nach dem Speichern folgt ohnehin ein Neustart, und
        // Data_Init() leitet die wirksamen Werte dann einheitlich ab.
        saveOrClearText("macM");
        saveOrClearText("macK");
        saveOrClearText("haIP");
        saveOrClearNumber("haPort");
        saveOrClearText("mqIP");
        saveOrClearNumber("mqPort");
        saveOrClearText("mqUser");
        saveOrClearText("mqPass");

        // Feste IP: Haekchen fehlt im Formular = aus. Nur gueltige Angaben
        // einschalten - sonst bliebe das Geraet nach dem Neustart ohne Netz.
        // Sie gehoert zum eingetragenen Netz (WifiNetworks): im Eintrag, wenn es
        // schon gemerkt ist, sonst vorgemerkt bis zur ersten Verbindung.
        String ipNote = "";
        if (server.hasArg("ipAddr")) {
            WifiIpConfig cfg;
            cfg.ip = server.arg("ipAddr");        cfg.ip.trim();
            cfg.gateway = server.arg("ipGw");     cfg.gateway.trim();
            cfg.subnet = server.arg("ipMask");    cfg.subnet.trim();
            cfg.dns = server.arg("ipDns");        cfg.dns.trim();
            cfg.fixed = server.hasArg("ipFix");
            if (cfg.fixed && !WifiIpConfig_Valid(cfg)) {
                cfg.fixed = false;
                ipNote = "<p style='color:#E67E22;'>" + String(trLang(lang, StrId::WebNetFixedInvalid)) + "</p>";
            }
            WifiNetworks_SetIpConfig(wifiSsid, cfg);
        }
        preferences.end();

        String html = String("<!DOCTYPE html><html lang='") + I18n_LangCode(lang) + "'><head><meta charset='UTF-8'><meta name='viewport' content='width=device-width, initial-scale=1'><style>body{font-family:sans-serif; background:#121212; color:#00A0FF; text-align:center; padding-top:50px;}</style></head><body><h2>" + String(trLang(lang, StrId::WebSavedTitle)) + "</h2>" + ipNote + "<p style='color:#fff;'>" + String(trLang(lang, StrId::WebSavedReboot)) + "</p></body></html>";
        server.send(200, "text/html", html);

        delay(2000);
        ColdRestart_WarmRestart("Web-Setup gespeichert");
    });

    // --- KAMERA-PROFILE SPEICHERN / AKTIVIEREN / LOESCHEN ---
    server.on("/profile_save", HTTP_POST, []() {
        const Lang lang = portalLang();
        const char* lc = I18n_LangCode(lang);
        const bool isNew = (server.hasArg("idx") && server.arg("idx") == "new");
        const int idx = isNew ? -1 : (server.hasArg("idx") ? server.arg("idx").toInt() : (int)CameraProfiles_GetActiveIndex());

        CameraProfile prof = {};
        if (isNew || !CameraProfiles_GetCopy((uint8_t)idx, &prof)) {
            CameraProfiles_SetDefaults(&prof, CameraType::HttpMjpeg);
        }

        if (server.hasArg("profType")) {
            const int pt = server.arg("profType").toInt();
            if (pt >= 0 && pt <= 2) prof.type = (CameraType)pt;
        }
        if (server.hasArg("profName")) {
            String n = server.arg("profName"); n.trim();
            strlcpy(prof.name, n.c_str(), sizeof(prof.name));
        }
        if (server.hasArg("babyIp")) {
            String ip = server.arg("babyIp"); ip.trim();
            strlcpy(prof.babyIp, ip.c_str(), sizeof(prof.babyIp));
        }
        if (server.hasArg("starterPort")) {
            const long v = server.arg("starterPort").toInt();
            if (v == 0 || (v >= 1024 && v <= 65535)) prof.starterPort = (uint16_t)v;
        }
        if (server.hasArg("starterToken") && server.arg("starterToken").length() > 0) {
            String tok = server.arg("starterToken"); tok.trim();
            strlcpy(prof.starterToken, tok.c_str(), sizeof(prof.starterToken));
        }
        if (server.hasArg("videoUrl")) {
            String vu = server.arg("videoUrl"); vu.trim();
            if (prof.type != CameraType::BabyCam) {
                HttpUrlParts hp = {};
                if (HttpUrl_IsHttps(vu.c_str())) {
                    server.send(400, "text/plain", trLang(lang, StrId::VidHttpsNotSupported));
                    return;
                }
                if (!HttpUrl_Split(vu.c_str(), &hp)) {
                    server.send(400, "text/plain", trLang(lang, StrId::BabyProfInvalidUrl));
                    return;
                }
            }
            strlcpy(prof.videoUrl, vu.c_str(), sizeof(prof.videoUrl));
        }
        if (server.hasArg("authUser")) {
            String au = server.arg("authUser"); au.trim();
            strlcpy(prof.authUser, au.c_str(), sizeof(prof.authUser));
        }
        if (server.hasArg("authPass") && server.arg("authPass").length() > 0) {
            strlcpy(prof.authPass, server.arg("authPass").c_str(), sizeof(prof.authPass));
        }
        if (server.hasArg("snapFps")) {
            int f = server.arg("snapFps").toInt();
            if (f < 1) f = 1;
            if (f > 20) f = 20;
            prof.snapshotMaxFps = (uint8_t)f;
        }
        if (server.hasArg("audioMode")) {
            const int am = server.arg("audioMode").toInt();
            if (am >= 0 && am <= 3) prof.audioMode = (ProfileAudioMode)am;
        }
        if (server.hasArg("audioUrl")) {
            String au = server.arg("audioUrl"); au.trim();
            if (prof.audioMode == ProfileAudioMode::HttpPcm || prof.audioMode == ProfileAudioMode::HttpAac) {
                HttpUrlParts hp = {};
                if (HttpUrl_IsHttps(au.c_str())) {
                    server.send(400, "text/plain", trLang(lang, StrId::VidHttpsNotSupported));
                    return;
                }
                if (!HttpUrl_Split(au.c_str(), &hp)) {
                    server.send(400, "text/plain", trLang(lang, StrId::BabyProfInvalidUrl));
                    return;
                }
            }
            strlcpy(prof.audioUrl, au.c_str(), sizeof(prof.audioUrl));
        }
        if (server.hasArg("audioRate")) {
            const int r = server.arg("audioRate").toInt();
            if (r >= 8000 && r <= 48000) prof.audioPcmRate = (uint32_t)r;
        }
        if (server.hasArg("audioCh")) {
            prof.audioPcmChannels = (server.arg("audioCh").toInt() == 2) ? 2 : 1;
        }
        if (server.hasArg("audioUdpIn")) {
            const long v = server.arg("audioUdpIn").toInt();
            if (v > 0 && v <= 65535) prof.audioUdpPortIn = (uint16_t)v;
        }
        if (server.hasArg("audioUdpOut")) {
            const long v = server.arg("audioUdpOut").toInt();
            if (v > 0 && v <= 65535) prof.audioUdpPortOut = (uint16_t)v;
        }

        bool refresh = false;
        if (isNew) {
            const int added = CameraProfiles_AddProfile(prof);
            if (added >= 0 && (!server.hasArg("setActive") || server.arg("setActive") == "1")) {
                CameraProfiles_SetActive((uint8_t)added);
                refresh = true;
            }
        } else if (idx >= 0 && idx < (int)CameraProfiles_Count()) {
            refresh = ((uint8_t)idx == CameraProfiles_GetActiveIndex());
            CameraProfiles_SaveProfile((uint8_t)idx, prof);
        }
        if (refresh) BabyService_OnProfileChanged();

        server.sendHeader("Location", String("/?lang=") + lc, true);
        server.send(303, "text/plain", "");
    });

    server.on("/profile_activate", HTTP_POST, []() {
        const Lang lang = portalLang();
        const int idx = server.hasArg("idx") ? server.arg("idx").toInt() : -1;
        if (idx >= 0 && idx < (int)CameraProfiles_Count()) {
            CameraProfiles_SetActive((uint8_t)idx);
            BabyService_OnProfileChanged();
        }
        server.sendHeader("Location", String("/?lang=") + I18n_LangCode(lang), true);
        server.send(303, "text/plain", "");
    });

    server.on("/profile_delete", HTTP_POST, []() {
        const Lang lang = portalLang();
        const int idx = server.hasArg("idx") ? server.arg("idx").toInt() : -1;
        if (idx >= 0 && idx < (int)CameraProfiles_Count() && CameraProfiles_Count() > 1) {
            CameraProfiles_DeleteProfile((uint8_t)idx);
            BabyService_OnProfileChanged();
        }
        server.sendHeader("Location", String("/?lang=") + I18n_LangCode(lang), true);
        server.send(303, "text/plain", "");
    });

    // --- GEMERKTES WLAN VERGESSEN (Auswahlliste im Setup) ---
    server.on("/wifi_forget", HTTP_POST, []() {
        if (server.hasArg("ssid")) WifiNetworks_Forget(server.arg("ssid"));
        const String loc = server.hasArg("lang") ? String("/?lang=") + I18n_LangCode(I18n_ParseLangCode(server.arg("lang").c_str())) : String("/");
        server.sendHeader("Location", loc, true);
        server.send(303, "text/plain", "");
    });

    server.onNotFound([]() {
        if (webSetupMode == 1) {
            server.sendHeader("Location", "http://192.168.4.1/", true);
            server.send(302, "text/plain", "");
        } else {
            server.send(404, "text/plain", "404: Not Found");
        }
    });
}

void WebSetupLogic_RequestStop() {
    pendingWebSetupMode = 0;   // noch nicht gestartetes Setup gar nicht erst starten
    s_stopRequested = true;
}

// Beendet das Setup. Der Webserver selbst stoppt unten im Update, sobald
// auch kein Bildschirmfoto-Modus ihn braucht.
static void endSetup() {
    if (webSetupMode == 0) return;
    // Ersteinrichtung ohne gespeichertes WLAN: Das Setup-WLAN ist der einzige
    // Zugang zum Geraet und bleibt deshalb bestehen.
    if (webSetupMode == 1 && wifiSsid == "") return;
    const int mode = webSetupMode;
    webSetupMode = 0;
    Serial.printf("[Setup] Web-Setup beendet (Modus %d).\n", mode);
    if (mode == 1) {
        // Eigenes Setup-WLAN abbauen und direkt in den Stationsbetrieb wechseln
        // (Gegenstueck zu WiFi.mode(WIFI_AP) beim Start).
        //
        // NICHT softAPdisconnect(true): Im reinen AP-Betrieb faellt der Modus
        // damit auf WIFI_OFF, und Arduino 3.x baut dabei den ganzen WLAN-Stack
        // ab (esp_wifi_deinit, Netifs zerstoert, esp_hosted_deinit = SDIO-
        // Verbindung zum C6 getrennt). Das anschliessende Wieder-Hochfahren
        // fuehrte zum Absturz (gemeldet 14.11.). softAPdisconnect(false) leert
        // nur die AP-Konfiguration; der Moduswechsel AP -> STA laeuft ueber
        // esp_wifi_set_mode, der WLAN-Stack bleibt stehen.
        // Die Anmeldung im Heimnetz uebernimmt SystemLogic (wifiStarted = false
        // -> WifiConnect_Begin), wie beim Einschalten des WLANs.
        dnsServer.stop();
        WiFi.softAPdisconnect(false);
        WiFi.mode(WIFI_STA);
        WifiConnect_Reset();
        wifiStarted = false;
    }
}

void WebSetupLogic_Update() {
#if NET_QUIET_DURING_VIDEO
    // Waehrend eines Videostreams keine Webserver-Bearbeitung (siehe SharedData.h).
    // Das Setup-Portal selbst laeuft ohnehin nur, wenn kein Video aktiv ist.
    if (isStreamActive && webSetupMode == 0) return;
#endif
    // Erst beenden, dann ggf. neu starten (Wechsel Heimnetz <-> Setup-WLAN).
    if (s_stopRequested) {
        s_stopRequested = false;
        endSetup();
    }

    if (pendingWebSetupMode > 0) {
        webSetupMode = pendingWebSetupMode;
        pendingWebSetupMode = 0;
        webSetupStartTime = millis();

        WiFi.setSleep(false); 

        if (webSetupMode == 1) {
            WiFi.disconnect(false, false);
            delay(100);
            
            WiFi.mode(WIFI_AP);
            delay(100);

            IPAddress apIP(192, 168, 4, 1);
            IPAddress netMsk(255, 255, 255, 0);
            WiFi.softAPConfig(apIP, apIP, netMsk);

            WiFi.softAP("Lela-Setup", apPassword.c_str());

            dnsServer.setErrorReplyCode(DNSReplyCode::NoError);
            dnsServer.start(53, "*", apIP);
            
            server.begin();
            serverRunning = true;
        } else if (webSetupMode == 2) {
            server.begin();
            serverRunning = true;
        }
    }

    if ((s_webEditorEnabled || s_gamesServerEnabled) && (millis() - s_webEditorLastActivityMs > WEB_EDITOR_TIMEOUT_MS)) {
        s_webEditorEnabled = false;
        s_gamesServerEnabled = false;
        Serial.println("[WebEditor] Nach 30 Min. Inaktivitaet automatisch beendet.");
    }

    const bool wantLanServer = (s_webEditorEnabled || s_gamesServerEnabled) && (WiFi.status() == WL_CONNECTED);

    // --- NEU: Webserver intelligent starten / stoppen ---
    if ((pendingScreenshotMode == 1 || wantLanServer) && !serverRunning) {
        server.begin();
        serverRunning = true;
    }

    if (serverRunning) {
        server.handleClient();
        if (webSetupMode == 1) dnsServer.processNextRequest();
        
        // Nach 5 Minuten ohne Speichern endet das Setup (ohne Neustart). Ausnahme
        // Ersteinrichtung ohne gespeichertes WLAN: dann ist das Setup-WLAN der
        // einzige Zugang und bleibt bestehen.
        if (webSetupMode > 0 && millis() - webSetupStartTime > 300000) {
            webSetupStartTime = millis();   // Ersteinrichtung: naechstes Fenster
            endSetup();
        }

        // Webserver sauber beenden, wenn Screenshot, Setup Mode UND LAN-Editor inaktiv sind
        if (webSetupMode == 0 && pendingScreenshotMode == 0 && !wantLanServer) {
            server.stop();
            serverRunning = false;
        }
    }
}