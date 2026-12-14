// ==============================================================================
// SettingsPageBaby - Bereich "Babyphone": Profile, Video, Ton, Gegensprechen
// ==============================================================================

#include "SettingsPages.h"
#include "I18n.h"
#include "SettingsUi.h"
#include "UiTheme.h"
#include "SharedData.h"
#include "CamResolutionUi.h"
#include "CameraScanner.h"
#include "CameraProfiles.h"
#include "HttpUrl.h"
#include "BabyService.h"
#include "BabyCamApi.h"
#include "AudioStreamLogic.h"
#include "VoiceProcessor.h"
#include "secrets.h"
#include <Preferences.h>
#include <WiFi.h>

using namespace SettingsUi;

static void refreshBaby();

static void saveOrClear(Preferences& p, const char* key, const String& v) {
    if (v.length() > 0) p.putString(key, v);
    else if (p.isKey(key)) p.remove(key);
}

static String trimmed(lv_obj_t* ta) {
    String s = lv_textarea_get_text(ta);
    s.trim();
    return s;
}

static void showFlag(lv_obj_t* o, bool show) {
    if (!o) return;
    if (show) lv_obj_clear_flag(o, LV_OBJ_FLAG_HIDDEN);
    else      lv_obj_add_flag(o, LV_OBJ_FLAG_HIDDEN);
}

static const char* cameraTypeText(CameraType t) {
    switch (t) {
        case CameraType::BabyCam:      return tr(StrId::BabyProfTypeBabyCam);
        case CameraType::HttpMjpeg:    return tr(StrId::BabyProfTypeMjpeg);
        case CameraType::HttpSnapshot: return tr(StrId::BabyProfTypeSnapshot);
    }
    return "";
}

static const char* profileAudioText(ProfileAudioMode m) {
    switch (m) {
        case ProfileAudioMode::BabyCamUdp: return tr(StrId::BabyAudioSrcUdp);
        case ProfileAudioMode::HttpAac:    return tr(StrId::BabyAudioSrcHttpAac);
        case ProfileAudioMode::HttpPcm:    return tr(StrId::BabyAudioSrcHttpPcm);
        case ProfileAudioMode::None:
        default:                           return tr(StrId::BabyAudioSrcNone);
    }
}

static const int  RATES[]    = { 8000, 11025, 16000, 22050, 32000, 44100, 48000 };
static const int  RATE_COUNT = sizeof(RATES) / sizeof(RATES[0]);
static const char* RATE_OPTS = "8000 Hz\n11025 Hz\n16000 Hz\n22050 Hz\n32000 Hz\n44100 Hz\n48000 Hz";

static uint16_t rateIndexFor(uint32_t rate) {
    uint16_t idx = 5;   // 44100
    for (int i = 0; i < RATE_COUNT; i++) {
        if ((uint32_t)RATES[i] == rate) { idx = (uint16_t)i; break; }
    }
    return idx;
}

// ==============================================================================
// Bereich "Babyphone"
// ==============================================================================
static lv_obj_t* s_resChip = nullptr;
static int       s_editIdx = 0;

void SettingsCamera_SetEditIndex(int idx) {
    s_editIdx = idx;
}

static void openPage(lv_event_t* e) {
    playToneI2S(800, 60, true);
    Settings_Navigate((SettingsPage)(uintptr_t)lv_event_get_user_data(e));
}

static void editProfileClicked(lv_event_t* e) {
    playToneI2S(800, 60, true);
    SettingsCamera_SetEditIndex((int)(intptr_t)lv_event_get_user_data(e));
    Settings_Navigate(SettingsPage::Camera);
}

static void newProfileClicked(lv_event_t*) {
    playToneI2S(800, 60, true);
    SettingsCamera_SetEditIndex(-1);
    Settings_Navigate(SettingsPage::Camera);
}

static void fpsChanged(lv_event_t* e) {
    playToneI2S(800, 60, true);
    showFps = lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED);
    Preferences p; p.begin("catmat", false); p.putBool("showFps", showFps); p.end();
}

static String talkSummary() {
    String s;
    if (pttHighpassHz > 0 || pttLowpassHz > 0) {
        s += pttHighpassHz > 0 ? String(pttHighpassHz) + " Hz" : String(tr(StrId::BabyTalkOpen));
        s += " - ";
        s += pttLowpassHz > 0 ? String(pttLowpassHz / 1000) + " kHz" : String(tr(StrId::BabyTalkOpen));
    } else {
        s += tr(StrId::BabyTalkNoFilter);
    }
    if (pttAutoGain)        s += String(", ") + tr(StrId::BabyTalkAuto);
    else if (pttGainDb > 0) s += ", +" + String(pttGainDb) + " dB";
    return s;
}

void SettingsBaby_Build(lv_obj_t* parent) {
    s_resChip = nullptr;
    lv_obj_t* pg = page(parent);
    header(pg, tr(StrId::BabyPageTitle), tr(StrId::BabyPageSub));

    CameraProfile activeProf = {};
    CameraProfiles_GetActiveCopy(&activeProf);
    const CameraCapabilities caps = CameraProfiles_GetCaps(activeProf);
    const uint8_t profCount  = CameraProfiles_Count();
    const uint8_t activeIdx  = CameraProfiles_GetActiveIndex();

    // --- 1. Profile ---
    lv_obj_t* card = section(pg, tr(StrId::BabySecProfiles), tr(StrId::BabySecProfilesDesc));
    for (uint8_t i = 0; i < profCount; i++) {
        CameraProfile p = {};
        if (!CameraProfiles_GetCopy(i, &p)) continue;
        String desc = cameraTypeText(p.type);
        if (p.type == CameraType::BabyCam && p.babyIp[0]) {
            desc += String(" · ") + p.babyIp;
        }
        const char* badge = (i == activeIdx) ? tr(StrId::BabyProfileActiveTag) : tr(StrId::Edit);
        linkRow(card, p.name, desc.c_str(), badge, editProfileClicked, (void*)(intptr_t)i);
    }
    if (profCount < MAX_CAMERA_PROFILES) {
        linkRow(card, tr(StrId::BabyNewProfile), nullptr, "+", newProfileClicked, nullptr);
    }

    // --- 2. Video ---
    card = section(pg, tr(StrId::BabySecCamera));
    if (caps.hasResolutionApi) {
        Row r = row(card, tr(StrId::BabySetCamRes));
        s_resChip = chip(r, "", Chip::Warn);
        lv_obj_t* dd = addDropdown(r, "", 0, nullptr);
        CamResolutionUi_Fill(dd);
        lv_obj_add_event_cb(dd, CamResolutionUi_OnChanged, LV_EVENT_VALUE_CHANGED, nullptr);
    }
    Row r = row(card, tr(StrId::BabyShowFps));
    addSwitch(r, showFps, fpsChanged);

    // --- 3. Audio (vom aktiven Profil abhaengig) ---
    card = section(pg, tr(StrId::BabySecAudio));
    linkRow(card, tr(StrId::BabyAudioSrcLabel),
            tr(caps.hasPtt ? StrId::BabyAudioPttAvail : StrId::BabyAudioNoPtt),
            profileAudioText(activeProf.audioMode), openPage, (void*)(uintptr_t)SettingsPage::Audio);
    if (caps.hasPtt) {
        linkRow(card, tr(StrId::BabyTalkTitle), tr(StrId::BabyTalkSub),
                talkSummary().c_str(), openPage, (void*)(uintptr_t)SettingsPage::Talk);
    }

    refreshBaby();
}

static void refreshBaby() {
    if (!s_resChip) return;

    const String hint = CamResolutionUi_Hint();
    if (hint.length() == 0) {
        lv_obj_add_flag(s_resChip, LV_OBJ_FLAG_HIDDEN);
    } else {
        lv_obj_clear_flag(s_resChip, LV_OBJ_FLAG_HIDDEN);
        setChip(s_resChip, hint.c_str(), Chip::Warn);
    }
}

void SettingsBaby_Update() {
    static uint32_t last = 0;
    if (millis() - last < 1000 && last != 0) return;
    last = millis();
    refreshBaby();
}

// ==============================================================================
// Unterseite "Profil bearbeiten / anlegen" (SettingsPage::Camera)
// ==============================================================================
#ifndef SECRET_CAM_STARTER_PORT
#define SECRET_CAM_STARTER_PORT CAM_STARTER_PORT_DEFAULT
#endif
#ifndef SECRET_CAM_STARTER_TOKEN
#define SECRET_CAM_STARTER_TOKEN ""
#endif

static const uint8_t SNAP_FPS_VALS[] = { 1, 2, 3, 5, 10, 15, 20 };
static const int     SNAP_FPS_CNT    = sizeof(SNAP_FPS_VALS) / sizeof(SNAP_FPS_VALS[0]);
static const char*   SNAP_FPS_OPTS   = "1 fps\n2 fps\n3 fps\n5 fps\n10 fps\n15 fps\n20 fps";

static CameraProfile s_editBase       = {};
static bool          s_hadAuthPass    = false;
static bool          s_hadStarterTok  = false;
static lv_obj_t*     s_taName         = nullptr;
static lv_obj_t*     s_ddType         = nullptr;
static lv_obj_t*     s_secBabyCam     = nullptr;
static lv_obj_t*     s_secStarter     = nullptr;
static lv_obj_t*     s_secCustom      = nullptr;
static lv_obj_t*     s_taIp           = nullptr;
static lv_obj_t*     s_btnFind        = nullptr;
static lv_obj_t*     s_foundCard      = nullptr;
static lv_obj_t*     s_taStarterPort  = nullptr;
static lv_obj_t*     s_taStarterTok   = nullptr;
static lv_obj_t*     s_taUrl          = nullptr;
static lv_obj_t*     s_taAuthUser     = nullptr;
static lv_obj_t*     s_taAuthPass     = nullptr;
static lv_obj_t*     s_rowSnapFps     = nullptr;
static lv_obj_t*     s_ddSnapFps      = nullptr;
static lv_obj_t*     s_ddProfAudMode  = nullptr;
static lv_obj_t*     s_rowProfAudUrl  = nullptr;
static lv_obj_t*     s_taProfAudUrl   = nullptr;
static lv_obj_t*     s_rowProfAudRate = nullptr;
static lv_obj_t*     s_ddProfAudRate  = nullptr;
static lv_obj_t*     s_rowProfAudCh   = nullptr;
static lv_obj_t*     s_ddProfAudCh    = nullptr;
static lv_obj_t*     s_rowProfUdpIn   = nullptr;
static lv_obj_t*     s_taProfUdpIn    = nullptr;
static lv_obj_t*     s_rowProfUdpOut  = nullptr;
static lv_obj_t*     s_taProfUdpOut   = nullptr;
static lv_obj_t*     s_lblErr         = nullptr;

static ProfileAudioMode profAudioModeFromDd() {
    const CameraType t = (CameraType)(lv_dropdown_get_selected(s_ddType) % 3);
    const uint16_t sel = lv_dropdown_get_selected(s_ddProfAudMode);
    if (t == CameraType::BabyCam) {
        switch (sel) {
            case 1:  return ProfileAudioMode::BabyCamUdp;
            case 2:  return ProfileAudioMode::HttpPcm;
            case 3:  return ProfileAudioMode::HttpAac;
            default: return ProfileAudioMode::None;
        }
    }
    switch (sel) {
        case 1:  return ProfileAudioMode::HttpPcm;
        case 2:  return ProfileAudioMode::HttpAac;
        default: return ProfileAudioMode::None;
    }
}

static void syncAudioDropdownOptions(CameraType t, ProfileAudioMode keepMode) {
    String opts = String(tr(StrId::None)) + "\n";
    uint16_t sel = 0;
    if (t == CameraType::BabyCam) {
        opts += String(tr(StrId::BabyAudioSrcUdp)) + "\nHTTP PCM (WAV)\nHTTP AAC";
        if (keepMode == ProfileAudioMode::BabyCamUdp) sel = 1;
        else if (keepMode == ProfileAudioMode::HttpPcm) sel = 2;
        else if (keepMode == ProfileAudioMode::HttpAac) sel = 3;
    } else {
        opts += String("HTTP PCM (WAV)\nHTTP AAC");
        if (keepMode == ProfileAudioMode::HttpPcm) sel = 1;
        else if (keepMode == ProfileAudioMode::HttpAac) sel = 2;
    }
    lv_dropdown_set_options(s_ddProfAudMode, opts.c_str());
    lv_dropdown_set_selected(s_ddProfAudMode, sel);
}

static void updateCameraEditorVisibility() {
    if (!s_ddType) return;
    const CameraType t = (CameraType)(lv_dropdown_get_selected(s_ddType) % 3);
    const bool isBaby  = (t == CameraType::BabyCam);
    const bool isSnap  = (t == CameraType::HttpSnapshot);

    showFlag(s_secBabyCam, isBaby);
    showFlag(s_secStarter, isBaby);
    showFlag(s_secCustom,  !isBaby);
    showFlag(s_rowSnapFps, isSnap);
    if (!isBaby && s_foundCard) {
        showFlag(lv_obj_get_parent(s_foundCard), false);
    }

    const ProfileAudioMode am = profAudioModeFromDd();
    const bool isUdp  = (am == ProfileAudioMode::BabyCamUdp);
    const bool isHttp = (am == ProfileAudioMode::HttpPcm || am == ProfileAudioMode::HttpAac);
    const bool isPcm  = (am == ProfileAudioMode::HttpPcm);
    showFlag(s_rowProfUdpIn,   isUdp);
    showFlag(s_rowProfUdpOut,  isUdp);
    showFlag(s_rowProfAudUrl,  isHttp);
    showFlag(s_rowProfAudRate, isPcm);
    showFlag(s_rowProfAudCh,   isPcm);
}

static void editorTypeChanged(lv_event_t*) {
    playToneI2S(800, 50, true);
    const CameraType t = (CameraType)(lv_dropdown_get_selected(s_ddType) % 3);
    const ProfileAudioMode cur = profAudioModeFromDd();
    syncAudioDropdownOptions(t, cur);
    updateCameraEditorVisibility();
}

static void editorAudioChanged(lv_event_t*) {
    playToneI2S(800, 50, true);
    updateCameraEditorVisibility();
}

static void findClicked(lv_event_t*) {
    if (WiFi.status() != WL_CONNECTED) {
        playToneI2S(400, 150, true);
        lv_label_set_text(lv_obj_get_child(s_btnFind, 0), tr(StrId::NoWlan));
        return;
    }
    playToneI2S(800, 60, true);
    CameraScanner::scanFinishedEvent = false;
    lv_label_set_text(lv_obj_get_child(s_btnFind, 0), tr(StrId::SearchingDots));
    lv_obj_add_state(s_btnFind, LV_STATE_DISABLED);
    CameraScanner::startScan();
}

static void foundClicked(lv_event_t* e) {
    playToneI2S(800, 60, true);
    const size_t i = (size_t)(uintptr_t)lv_event_get_user_data(e);
    if (i < CameraScanner::foundCameras.size() && s_taIp) {
        lv_textarea_set_text(s_taIp, CameraScanner::foundCameras[i].ip.c_str());
    }
}

static int portFrom(lv_obj_t* ta, int current) {
    const long v = atol(lv_textarea_get_text(ta));
    return (v > 0 && v <= 65535) ? (int)v : current;
}

static void showEditorError(const char* msg) {
    playToneI2S(400, 150, true);
    if (s_lblErr) {
        lv_label_set_text(s_lblErr, msg);
        lv_obj_clear_flag(s_lblErr, LV_OBJ_FLAG_HIDDEN);
    }
}

static bool validHttpUrlOrErr(const String& url) {
    if (HttpUrl_IsHttps(url.c_str())) {
        showEditorError(tr(StrId::VidHttpsNotSupported));
        return false;
    }
    HttpUrlParts parts = {};
    if (!HttpUrl_Split(url.c_str(), &parts)) {
        showEditorError(tr(StrId::BabyProfInvalidUrl));
        return false;
    }
    return true;
}

static void activateClicked(lv_event_t*) {
    if (s_editIdx < 0) return;
    playToneI2S(800, 100, true);
    CameraProfiles_SetActive((uint8_t)s_editIdx);
    BabyService_OnProfileChanged();
    Settings_Back();
}

static void confirmDeleteProfile(void*) {
    if (s_editIdx < 0) return;
    CameraProfiles_DeleteProfile((uint8_t)s_editIdx);
    BabyService_OnProfileChanged();
    clearDirty();
    Settings_Back();
}

static void deleteProfileClicked(lv_event_t*) {
    if (s_editIdx < 0 || CameraProfiles_Count() <= 1) return;
    playToneI2S(800, 100, true);
    confirm(tr(StrId::BabyProfDeleteTitle), tr(StrId::BabyProfDeleteBody),
            tr(StrId::Cancel), tr(StrId::YesDelete), Btn::Danger, confirmDeleteProfile);
}

static void cameraSave(lv_event_t*) {
    const CameraType t = (CameraType)(lv_dropdown_get_selected(s_ddType) % 3);
    const String url = trimmed(s_taUrl);
    if (t != CameraType::BabyCam && !validHttpUrlOrErr(url)) return;

    const ProfileAudioMode am = profAudioModeFromDd();
    const String audUrl = trimmed(s_taProfAudUrl);
    if ((am == ProfileAudioMode::HttpPcm || am == ProfileAudioMode::HttpAac) && !validHttpUrlOrErr(audUrl)) {
        return;
    }

    playToneI2S(800, 100, true);
    CameraProfile prof = s_editBase;
    prof.type = t;

    const String name = trimmed(s_taName);
    strlcpy(prof.name, name.c_str(), sizeof(prof.name));

    const String ip = trimmed(s_taIp);
    strlcpy(prof.babyIp, ip.c_str(), sizeof(prof.babyIp));

    const String stPortStr = trimmed(s_taStarterPort);
    if (stPortStr.length() == 0) {
        prof.starterPort = SECRET_CAM_STARTER_PORT;
    } else {
        const long parsed = atol(stPortStr.c_str());
        if (parsed == 0 || (parsed >= 1024 && parsed <= 65535)) {
            prof.starterPort = (uint16_t)parsed;
        }
    }
    const String stTok = trimmed(s_taStarterTok);
    if (stTok.length() > 0 || !s_hadStarterTok) {
        strlcpy(prof.starterToken, stTok.c_str(), sizeof(prof.starterToken));
    }

    strlcpy(prof.videoUrl, url.c_str(), sizeof(prof.videoUrl));
    const String authU = trimmed(s_taAuthUser);
    const String authP = trimmed(s_taAuthPass);
    strlcpy(prof.authUser, authU.c_str(), sizeof(prof.authUser));
    if (authP.length() > 0 || !s_hadAuthPass) {
        strlcpy(prof.authPass, authP.c_str(), sizeof(prof.authPass));
    }

    prof.snapshotMaxFps = SNAP_FPS_VALS[lv_dropdown_get_selected(s_ddSnapFps) % SNAP_FPS_CNT];
    prof.audioMode      = am;
    strlcpy(prof.audioUrl, audUrl.c_str(), sizeof(prof.audioUrl));
    prof.audioPcmRate     = RATES[lv_dropdown_get_selected(s_ddProfAudRate) % RATE_COUNT];
    prof.audioPcmChannels = (lv_dropdown_get_selected(s_ddProfAudCh) == 1) ? 2 : 1;
    prof.audioUdpPortIn   = (uint16_t)portFrom(s_taProfUdpIn,  prof.audioUdpPortIn  ? prof.audioUdpPortIn  : AUDIO_UDP_PORT_IN_DEFAULT);
    prof.audioUdpPortOut  = (uint16_t)portFrom(s_taProfUdpOut, prof.audioUdpPortOut ? prof.audioUdpPortOut : AUDIO_UDP_PORT_OUT_DEFAULT);

    bool needServiceUpdate = false;
    if (s_editIdx >= 0) {
        needServiceUpdate = ((uint8_t)s_editIdx == CameraProfiles_GetActiveIndex());
        CameraProfiles_SaveProfile((uint8_t)s_editIdx, prof);
    } else {
        const int added = CameraProfiles_AddProfile(prof);
        if (added >= 0) {
            CameraProfiles_SetActive((uint8_t)added);
            needServiceUpdate = true;
        }
    }

    if (needServiceUpdate) {
        BabyService_OnProfileChanged();
    }
    clearDirty();
    Settings_Back();
}

void SettingsCamera_Build(lv_obj_t* parent) {
    const bool isNew = (s_editIdx < 0);
    if (isNew || !CameraProfiles_GetCopy((uint8_t)s_editIdx, &s_editBase)) {
        CameraProfiles_SetDefaults(&s_editBase, CameraType::HttpMjpeg);
        s_editBase.name[0] = '\0';
    }
    s_hadAuthPass   = (s_editBase.authPass[0] != '\0');
    s_hadStarterTok = (s_editBase.starterToken[0] != '\0');

    lv_obj_t* pg = page(parent);
    header(pg, tr(isNew ? StrId::BabyProfNewTitle : StrId::BabyProfEditTitle),
           tr(StrId::BabyProfEditSub), tr(StrId::NavBaby), Settings_BackCb);

    // --- 1. Allgemein ---
    lv_obj_t* card = section(pg, tr(StrId::BabyProfSecGeneral));
    Row r = row(card, tr(StrId::BabyProfName));
    s_taName = addTextarea(r, s_editBase.name, tr(StrId::BabyProfNamePh), 400);

    String typeOpts = String(tr(StrId::BabyProfTypeBabyCam)) + "\n" +
                      tr(StrId::BabyProfTypeMjpeg) + "\n" +
                      tr(StrId::BabyProfTypeSnapshot);
    r = row(card, tr(StrId::BabyProfType));
    s_ddType = addDropdown(r, typeOpts.c_str(), (uint16_t)s_editBase.type, editorTypeChanged, 320);

    if (!isNew && (uint8_t)s_editIdx != CameraProfiles_GetActiveIndex()) {
        r = row(card, tr(StrId::BabyProfSetActive));
        addButton(r.obj, tr(StrId::Active), Btn::Tonal, activateClicked);
    }

    // --- 2. BabyCam-Verbindung ---
    card = section(pg, tr(StrId::BabyProfSecBabyCam));
    s_secBabyCam = lv_obj_get_parent(card);
    r = row(card, tr(StrId::BabyProfIp), tr(StrId::BabyProfIpDesc));
    s_taIp = addTextarea(r, s_editBase.babyIp, SECRET_STREAM_IP, 300);
    r = row(card, tr(StrId::BabyProfScan), tr(StrId::BabyProfScanDesc));
    s_btnFind = addButton(r.obj, tr(StrId::Search), Btn::Tonal, findClicked);

    s_foundCard = section(pg, tr(StrId::BabySetFoundSec));
    showFlag(lv_obj_get_parent(s_foundCard), false);

    card = section(pg, tr(StrId::BabyProfSecStarter), tr(StrId::BabyProfSecStarterDesc));
    s_secStarter = lv_obj_get_parent(card);
    r = row(card, tr(StrId::BabyProfStarterPort), tr(StrId::BabyProfStarterPortDesc));
    s_taStarterPort = addTextarea(r, s_editBase.starterPort ? String(s_editBase.starterPort).c_str() : "",
                                  String(SECRET_CAM_STARTER_PORT).c_str(), 180, true);
    r = row(card, tr(StrId::BabyProfStarterTok), tr(StrId::BabyProfStarterTokDesc));
    s_taStarterTok = addTextarea(r, "", s_hadStarterTok ? tr(StrId::WebSecretsPh) : tr(StrId::BabyProfStarterTokPh),
                                 460, false, true);

    // --- 3. HTTP-Kamera / Snapshot ---
    card = section(pg, tr(StrId::BabyProfSecCustom), tr(StrId::BabyProfSecCustomDesc));
    s_secCustom = lv_obj_get_parent(card);
    r = row(card, tr(StrId::BabyProfVideoUrl));
    s_taUrl = addTextarea(r, s_editBase.videoUrl, tr(StrId::BabyProfUrlPh), 480);

    r = row(card, tr(StrId::BabyProfAuthUser));
    s_taAuthUser = addTextarea(r, s_editBase.authUser, tr(StrId::BabyProfAuthUserPh), 340);

    r = row(card, tr(StrId::BabyProfAuthPass));
    s_taAuthPass = addTextarea(r, "", s_hadAuthPass ? tr(StrId::WebSecretsPh) : tr(StrId::BabyProfAuthPassPh),
                               340, false, true);

    uint16_t snapIdx = 4;   // 10 fps
    for (int i = 0; i < SNAP_FPS_CNT; i++) {
        if (SNAP_FPS_VALS[i] == s_editBase.snapshotMaxFps) { snapIdx = (uint16_t)i; break; }
    }
    r = row(card, tr(StrId::BabyProfSnapFps), tr(StrId::BabyProfSnapFpsDesc));
    s_rowSnapFps = r.obj;
    s_ddSnapFps  = addDropdown(r, SNAP_FPS_OPTS, snapIdx, nullptr, 180);

    note(card, tr(StrId::BabyProfHttpsNote));

    // --- 4. Gekoppelter Ton ---
    card = section(pg, tr(StrId::BabyProfSecAudio));
    r = row(card, tr(StrId::BabyProfAudioMode));
    s_ddProfAudMode = addDropdown(r, "", 0, editorAudioChanged, 280);
    syncAudioDropdownOptions(s_editBase.type, s_editBase.audioMode);

    r = row(card, tr(StrId::BabyAudioPortIn), tr(StrId::BabyAudioPortInDesc));
    s_rowProfUdpIn = r.obj;
    s_taProfUdpIn  = addTextarea(r, String(s_editBase.audioUdpPortIn).c_str(), nullptr, 180, true);

    r = row(card, tr(StrId::BabyAudioPortOut), tr(StrId::BabyAudioPortOutDesc));
    s_rowProfUdpOut = r.obj;
    s_taProfUdpOut  = addTextarea(r, String(s_editBase.audioUdpPortOut).c_str(), nullptr, 180, true);

    r = row(card, tr(StrId::BabyProfAudioUrl));
    s_rowProfAudUrl = r.obj;
    s_taProfAudUrl  = addTextarea(r, s_editBase.audioUrl, "http://...", 480);

    r = row(card, tr(StrId::BabyAudioRate));
    s_rowProfAudRate = r.obj;
    s_ddProfAudRate  = addDropdown(r, RATE_OPTS, rateIndexFor(s_editBase.audioPcmRate), nullptr, 220);

    r = row(card, tr(StrId::BabyAudioChannels));
    s_rowProfAudCh = r.obj;
    s_ddProfAudCh  = addDropdown(r, tr(StrId::BabyAudioChannelsOpts),
                                 s_editBase.audioPcmChannels == 2 ? 1 : 0, nullptr, 220);

    s_lblErr = note(pg, "");
    lv_obj_set_style_text_color(s_lblErr, UiTheme::c().danger, 0);
    showFlag(s_lblErr, false);

    lv_obj_t* bar = actions(pg);
    if (!isNew && CameraProfiles_Count() > 1) {
        addButton(bar, tr(StrId::Delete), Btn::Danger, deleteProfileClicked);
    }
    addButton(bar, tr(StrId::Discard), Btn::Tonal, Settings_DiscardCb);
    addButton(bar, tr(StrId::Apply), Btn::Primary, cameraSave);

    updateCameraEditorVisibility();
}

void SettingsCamera_Update() {
    if (!CameraScanner::scanFinishedEvent || !s_btnFind) return;
    CameraScanner::scanFinishedEvent = false;

    lv_obj_clear_state(s_btnFind, LV_STATE_DISABLED);
    lv_label_set_text(lv_obj_get_child(s_btnFind, 0), tr(StrId::SearchAgain));

    lv_obj_clean(s_foundCard);
    showFlag(lv_obj_get_parent(s_foundCard), true);
    if (CameraScanner::foundCameras.empty()) {
        row(s_foundCard, tr(StrId::BabySetNoCamFound));
        return;
    }
    for (size_t i = 0; i < CameraScanner::foundCameras.size(); i++) {
        const CamDevice& d = CameraScanner::foundCameras[i];
        linkRow(s_foundCard, d.name.c_str(), d.ip.c_str(), tr(StrId::Adopt), foundClicked, (void*)(uintptr_t)i);
    }
}

// ==============================================================================
// Unterseite "Tonquelle" (bearbeitet die Tonquelle des aktiven Profils)
// ==============================================================================
static lv_obj_t* s_ddAudSrc    = nullptr;
static lv_obj_t* s_secUdp      = nullptr;
static lv_obj_t* s_secHttp     = nullptr;
static lv_obj_t* s_taPortIn    = nullptr;
static lv_obj_t* s_taPortOut   = nullptr;
static lv_obj_t* s_taAudUrl    = nullptr;
static lv_obj_t* s_ddFormat    = nullptr;
static lv_obj_t* s_ddRate      = nullptr;
static lv_obj_t* s_ddCh        = nullptr;
static lv_obj_t* s_rowRate     = nullptr;
static lv_obj_t* s_rowCh       = nullptr;
static lv_obj_t* s_lblAudErr   = nullptr;
static bool      s_audIsBaby   = true;

static void audioVisibility() {
    const uint16_t sel = lv_dropdown_get_selected(s_ddAudSrc);
    // BabyCam: 0 = Aus, 1 = BabyCam UDP, 2 = HTTP-Stream
    // Fremdkamera: 0 = Aus, 1 = HTTP-Stream
    const bool udp  = s_audIsBaby && (sel == 1);
    const bool http = s_audIsBaby ? (sel == 2) : (sel == 1);
    const bool pcm  = (lv_dropdown_get_selected(s_ddFormat) == AUDIO_FMT_PCM16);
    showFlag(s_secUdp,  udp);
    showFlag(s_secHttp, http);
    showFlag(s_rowRate, pcm);
    showFlag(s_rowCh,   pcm);
}

static void audioOptionChanged(lv_event_t*) {
    playToneI2S(800, 50, true);
    audioVisibility();
}

static void audioSave(lv_event_t*) {
    CameraProfile prof = {};
    CameraProfiles_GetActiveCopy(&prof);

    const uint16_t sel = lv_dropdown_get_selected(s_ddAudSrc);
    const bool udp  = s_audIsBaby && (sel == 1);
    const bool http = s_audIsBaby ? (sel == 2) : (sel == 1);
    const String url = trimmed(s_taAudUrl);

    if (http) {
        if (HttpUrl_IsHttps(url.c_str())) {
            playToneI2S(400, 150, true);
            if (s_lblAudErr) {
                lv_label_set_text(s_lblAudErr, tr(StrId::VidHttpsNotSupported));
                showFlag(s_lblAudErr, true);
            }
            return;
        }
        HttpUrlParts hp = {};
        if (!HttpUrl_Split(url.c_str(), &hp)) {
            playToneI2S(400, 150, true);
            if (s_lblAudErr) {
                lv_label_set_text(s_lblAudErr, tr(StrId::BabyProfInvalidUrl));
                showFlag(s_lblAudErr, true);
            }
            return;
        }
    }

    playToneI2S(800, 100, true);
    if (udp) {
        prof.audioMode = ProfileAudioMode::BabyCamUdp;
    } else if (http) {
        prof.audioMode = (lv_dropdown_get_selected(s_ddFormat) == AUDIO_FMT_AAC)
                             ? ProfileAudioMode::HttpAac
                             : ProfileAudioMode::HttpPcm;
    } else {
        prof.audioMode = ProfileAudioMode::None;
    }

    prof.audioPcmRate     = RATES[lv_dropdown_get_selected(s_ddRate) % RATE_COUNT];
    prof.audioPcmChannels = (lv_dropdown_get_selected(s_ddCh) == 1) ? 2 : 1;
    prof.audioUdpPortIn   = (uint16_t)portFrom(s_taPortIn,  prof.audioUdpPortIn);
    prof.audioUdpPortOut  = (uint16_t)portFrom(s_taPortOut, prof.audioUdpPortOut);
    strlcpy(prof.audioUrl, url.c_str(), sizeof(prof.audioUrl));

    CameraProfiles_SaveProfile(CameraProfiles_GetActiveIndex(), prof);
    AudioStreamLogic_ApplyConfig();
    clearDirty();
    Settings_Back();
}

void SettingsAudio_Build(lv_obj_t* parent) {
    CameraProfile prof = {};
    CameraProfiles_GetActiveCopy(&prof);
    s_audIsBaby = (prof.type == CameraType::BabyCam);

    lv_obj_t* pg = page(parent);
    header(pg, tr(StrId::BabyAudioSrcLabel), tr(StrId::BabyAudioPageSub), tr(StrId::NavBaby), Settings_BackCb);

    String srcOpts = String(tr(StrId::None)) + "\n";
    uint16_t srcSel = 0;
    if (s_audIsBaby) {
        srcOpts += String(tr(StrId::BabyAudioSrcUdp)) + "\nHTTP-Stream";
        if (prof.audioMode == ProfileAudioMode::BabyCamUdp) srcSel = 1;
        else if (prof.audioMode == ProfileAudioMode::HttpPcm || prof.audioMode == ProfileAudioMode::HttpAac) srcSel = 2;
    } else {
        srcOpts += "HTTP-Stream";
        if (prof.audioMode == ProfileAudioMode::HttpPcm || prof.audioMode == ProfileAudioMode::HttpAac) srcSel = 1;
    }

    lv_obj_t* card = section(pg, prof.name);
    Row r = row(card, tr(StrId::BabyAudioSrcLabel));
    s_ddAudSrc = addDropdown(r, srcOpts.c_str(), srcSel, audioOptionChanged, 280);

    card = section(pg, tr(StrId::BabyAudioSecPorts), tr(StrId::BabyAudioSecPortsDesc));
    s_secUdp = lv_obj_get_parent(card);
    r = row(card, tr(StrId::BabyAudioPortIn), tr(StrId::BabyAudioPortInDesc));
    s_taPortIn = addTextarea(r, String(prof.audioUdpPortIn).c_str(), nullptr, 180, true);
    r = row(card, tr(StrId::BabyAudioPortOut), tr(StrId::BabyAudioPortOutDesc));
    s_taPortOut = addTextarea(r, String(prof.audioUdpPortOut).c_str(), nullptr, 180, true);

    card = section(pg, tr(StrId::BabyAudioSecStream), tr(StrId::BabyAudioSecStreamDesc));
    s_secHttp = lv_obj_get_parent(card);
    r = row(card, tr(StrId::BabyAudioUrl));
    s_taAudUrl = addTextarea(r, prof.audioUrl, "http://...", 560);
    r = row(card, tr(StrId::BabyAudioFormat));
    s_ddFormat = addDropdown(r, tr(StrId::BabyAudioFormatOpts),
                             prof.audioMode == ProfileAudioMode::HttpAac ? 1 : 0, audioOptionChanged);

    r = row(card, tr(StrId::BabyAudioRate));
    s_rowRate = r.obj;
    s_ddRate = addDropdown(r, RATE_OPTS, rateIndexFor(prof.audioPcmRate), nullptr);
    r = row(card, tr(StrId::BabyAudioChannels));
    s_rowCh = r.obj;
    s_ddCh = addDropdown(r, tr(StrId::BabyAudioChannelsOpts), prof.audioPcmChannels == 2 ? 1 : 0, nullptr);

    s_lblAudErr = note(pg, "");
    lv_obj_set_style_text_color(s_lblAudErr, UiTheme::c().danger, 0);
    showFlag(s_lblAudErr, false);

    lv_obj_t* bar = actions(pg);
    addButton(bar, tr(StrId::Discard), Btn::Tonal, Settings_DiscardCb);
    addButton(bar, tr(StrId::Apply), Btn::Primary, audioSave);

    audioVisibility();
}

// ==============================================================================
// Unterseite "Gegensprechen"
// ==============================================================================
static const int HIGHPASS_HZ[]  = { 0, 80, 100, 120, 150, 200, 300 };
static const int LOWPASS_HZ[]   = { 0, 10000, 8000, 7000, 6000, 5000, 4000 };
static const int FILTER_STEPS   = sizeof(HIGHPASS_HZ) / sizeof(HIGHPASS_HZ[0]);

static Row       s_talkGainRow;
static lv_obj_t* s_talkGainVal = nullptr;

static uint16_t nearestStep(const int* list, int value) {
    int best = 0;
    for (int i = 1; i < FILTER_STEPS; i++) {
        if (abs(list[i] - value) < abs(list[best] - value)) best = i;
    }
    return (uint16_t)best;
}

static void saveTalk() {
    Preferences p;
    p.begin("catmat", false);
    p.putInt("pttHp", pttHighpassHz);
    p.putInt("pttLp", pttLowpassHz);
    p.putBool("pttAgc", pttAutoGain);
    p.putInt("pttGain", pttGainDb);
    p.end();
}

static void talkGainTexts() {
    setDesc(s_talkGainRow, tr(pttAutoGain ? StrId::BabyTalkGainAutoDesc : StrId::BabyTalkGainFixedDesc));
    lv_label_set_text_fmt(s_talkGainVal, "+%d dB", pttGainDb);
}

static void talkHighpassChanged(lv_event_t* e) {
    playToneI2S(800, 50, true);
    pttHighpassHz = HIGHPASS_HZ[lv_dropdown_get_selected(lv_event_get_target(e)) % FILTER_STEPS];
    saveTalk();
}

static void talkLowpassChanged(lv_event_t* e) {
    playToneI2S(800, 50, true);
    pttLowpassHz = LOWPASS_HZ[lv_dropdown_get_selected(lv_event_get_target(e)) % FILTER_STEPS];
    saveTalk();
}

static void talkAutoChanged(lv_event_t* e) {
    playToneI2S(800, 60, true);
    pttAutoGain = lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED);
    talkGainTexts();
    saveTalk();
}

static void talkGainChanged(lv_event_t* e) {
    pttGainDb = lv_slider_get_value(lv_event_get_target(e));
    talkGainTexts();
}

static void talkGainReleased(lv_event_t*) {
    playToneI2S(1000, 40, true);
    saveTalk();
}

static void talkDefaults(lv_event_t*) {
    playToneI2S(800, 100, true);
    pttHighpassHz = VOICE_HIGHPASS_DEFAULT_HZ;
    pttLowpassHz  = VOICE_LOWPASS_DEFAULT_HZ;
    pttAutoGain   = VOICE_AUTO_GAIN_DEFAULT;
    pttGainDb     = VOICE_GAIN_DEFAULT_DB;
    saveTalk();
    Settings_Navigate(SettingsPage::Talk);
}

void SettingsTalk_Build(lv_obj_t* parent) {
    lv_obj_t* pg = page(parent);
    header(pg, tr(StrId::BabyTalkTitle), tr(StrId::BabyTalkSub), tr(StrId::NavBaby), Settings_BackCb);

    String hpOpts = String(tr(StrId::Off)) + "\n80 Hz\n100 Hz\n120 Hz\n150 Hz\n200 Hz\n300 Hz";
    String lpOpts = String(tr(StrId::Off)) + "\n10 kHz\n8 kHz\n7 kHz\n6 kHz\n5 kHz\n4 kHz";

    lv_obj_t* card = section(pg, tr(StrId::BabyTalkSecSound), tr(StrId::BabyTalkSecSoundDesc));
    Row r = row(card, tr(StrId::BabyTalkHp), tr(StrId::BabyTalkHpDesc));
    addDropdown(r, hpOpts.c_str(), nearestStep(HIGHPASS_HZ, pttHighpassHz), talkHighpassChanged);
    r = row(card, tr(StrId::BabyTalkLp), tr(StrId::BabyTalkLpDesc));
    addDropdown(r, lpOpts.c_str(), nearestStep(LOWPASS_HZ, pttLowpassHz), talkLowpassChanged);

    card = section(pg, tr(StrId::BabyTalkSecVol), tr(StrId::BabyTalkSecVolDesc));
    r = row(card, tr(StrId::BabyTalkAgc), tr(StrId::BabyTalkAgcDesc));
    addSwitch(r, pttAutoGain, talkAutoChanged);
    s_talkGainRow = row(card, tr(StrId::BabyTalkGain), "");
    lv_obj_t* sl = addSlider(s_talkGainRow, 0, VOICE_GAIN_MAX_DB, pttGainDb, talkGainChanged, &s_talkGainVal);
    lv_obj_add_event_cb(sl, talkGainReleased, LV_EVENT_RELEASED, nullptr);
    talkGainTexts();

    card = section(pg, nullptr);
    char defaults[72];
    snprintf(defaults, sizeof(defaults), tr(StrId::BabyTalkDefaultsFmt),
             (unsigned)VOICE_HIGHPASS_DEFAULT_HZ, (unsigned)(VOICE_LOWPASS_DEFAULT_HZ / 1000),
             (unsigned)VOICE_GAIN_DEFAULT_DB);
    r = row(card, tr(StrId::BabyTalkDefaults), defaults);
    addButton(r.obj, tr(StrId::Reset), Btn::Tonal, talkDefaults);
}
