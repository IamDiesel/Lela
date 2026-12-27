#include "DisplayOrientation.h"
#include "RemoteBgService.h"
#include "LelaRemoteClient.h"
#include "Tab5Keyboard.h"
#include "SharedData.h"
#include "GuiManager.h"
#include "HaDialogRemotePad.h"
#include "ViewQuicksettings.h"
#include "UIHelper.h"
#include "HAWidgets.h"
#include <M5Unified.h>
#include <Preferences.h>

static constexpr const char* NVS_NS      = "catmat";
static constexpr const char* KEY_TARGET  = "remTgt";
static constexpr const char* KEY_BGMUTE  = "remBgMute";

static AirMouseEngine s_engine;
static RemoteBgState  s_state        = RemoteBgState::Off;
static uint8_t        s_targetIdx    = 0;
static bool           s_silentTap    = true;
static bool           s_wasSuspended = true;
static uint32_t       s_lastImuUs    = 0;
static uint32_t       s_lastSendMs   = 0;
static uint32_t       s_lastPingMs   = 0;
static int            s_sendX        = 0;
static int            s_sendY        = 0;

static void clampTarget() {
    const uint8_t cnt = LelaRemote_Count();
    if (cnt == 0) {
        s_targetIdx = 0;
    } else if (s_targetIdx >= cnt) {
        s_targetIdx = 0;
    }
}

static bool isAutoSuspended() {
    if (HaDialogRemotePad::isOpen())   return true;
    if (UIHelper::isModalOpen())       return true;
    if (HAWidget::editModeActive)      return true;
    const ScreenID scr = gui.getCurrentScreen();
    if (scr == SCREEN_SETTINGS || scr == SCREEN_LOLA_GAME || scr == SCREEN_LUA_GAME || scr == (ScreenID)99) return true;
    if (s_engine.calibStage() != AirCalibStage::Idle)  return true;
    return false;
}

static bool onBgHwKey(uint8_t mod, uint8_t hidKey, const char*) {
    if (s_state == RemoteBgState::Off || Tab5Keyboard_HasFocusedTextarea()) return false;

    const bool ctrlAlt = ((mod & 0x11) != 0) && ((mod & 0x44) != 0);
    if (ctrlAlt) {
        if (hidKey == 0x2C) { // Space -> Pause / Weiter
            RemoteBg_TogglePause();
            return true;
        }
        if (hidKey == 0x29) { // Esc -> Beenden
            RemoteBg_Stop();
            return true;
        }
        if (hidKey == 0x0F && s_state == RemoteBgState::Active && !isAutoSuspended()) { // L -> Linksklick
            clampTarget();
            LelaRemote_SendClick(s_targetIdx, 0, 0);
            return true;
        }
        if (hidKey == 0x15 && s_state == RemoteBgState::Active && !isAutoSuspended()) { // R -> Rechtsklick
            clampTarget();
            LelaRemote_SendClick(s_targetIdx, 1, 0);
            return true;
        }
    }

    if (s_state != RemoteBgState::Active || isAutoSuspended()) return false;

    clampTarget();
    LelaRemote_SendHid(s_targetIdx, mod, hidKey);
    return true;
}

void RemoteBg_Init() {
    s_engine.loadFromNvs();
    Preferences p;
    if (p.begin(NVS_NS, true)) {
        s_targetIdx = (uint8_t)p.getUChar(KEY_TARGET, 0);
        s_silentTap = p.getBool(KEY_BGMUTE, true);
        p.end();
    }
    clampTarget();
    s_state = RemoteBgState::Off;
    s_wasSuspended = true;
    RemoteBg_AttachKeyboard();
    Serial.printf("[RemoteBg] Bereit (Ziel #%u, Stumm=%d)\n",
                  (unsigned)s_targetIdx, s_silentTap ? 1 : 0);
}

void RemoteBg_AttachKeyboard() {
    Tab5Keyboard_SetRemoteCallback(onBgHwKey);
}

void RemoteBg_OnDialogClosed() {
    if (s_state == RemoteBgState::Active) {
        s_sendX = 0;
        s_sendY = 0;
        s_wasSuspended = true;
        s_engine.beginHold();
    }
}

void RemoteBg_OnScreenOff() {
    if (s_state == RemoteBgState::Active) {
        RemoteBg_Pause();
    }
}

AirMouseEngine& RemoteBg_Engine() {
    return s_engine;
}

RemoteBgState RemoteBg_GetState() {
    return s_state;
}

bool RemoteBg_IsSuspended() {
    return s_state != RemoteBgState::Active || isAutoSuspended();
}

void RemoteBg_Start() {
    clampTarget();
    s_state = RemoteBgState::Active;
    s_sendX = 0;
    s_sendY = 0;
    s_wasSuspended = true;
    s_engine.beginHold();
    LelaRemote_Ping(s_targetIdx);
    s_lastPingMs = millis();
}

void RemoteBg_Pause() {
    if (s_state == RemoteBgState::Active) {
        s_state = RemoteBgState::Paused;
        s_sendX = 0;
        s_sendY = 0;
        s_engine.endHold();
    }
}

void RemoteBg_Resume() {
    if (s_state == RemoteBgState::Paused) {
        clampTarget();
        s_state = RemoteBgState::Active;
        s_sendX = 0;
        s_sendY = 0;
        s_wasSuspended = true;
        s_engine.beginHold();
        LelaRemote_Ping(s_targetIdx);
        s_lastPingMs = millis();
    }
}

void RemoteBg_Stop() {
    s_state = RemoteBgState::Off;
    s_sendX = 0;
    s_sendY = 0;
    s_wasSuspended = true;
    if (!HaDialogRemotePad::isOpen()) {
        s_engine.endHold();
    }
}

void RemoteBg_TogglePause() {
    if (s_state == RemoteBgState::Active) {
        RemoteBg_Pause();
        if (!s_silentTap) playToneI2S(650, 20, true);
    } else if (s_state == RemoteBgState::Paused) {
        RemoteBg_Resume();
        if (!s_silentTap) playToneI2S(900, 20, true);
    }
}

uint8_t RemoteBg_GetTarget() {
    clampTarget();
    return s_targetIdx;
}

void RemoteBg_SetTarget(uint8_t idx) {
    const uint8_t cnt = LelaRemote_Count();
    const uint8_t next = (cnt > 0 && idx < cnt) ? idx : 0;
    if (next == s_targetIdx) return;
    s_targetIdx = next;
    Preferences p;
    if (p.begin(NVS_NS, false)) {
        p.putUChar(KEY_TARGET, s_targetIdx);
        p.end();
    }
}

String RemoteBg_TargetLabel() {
    clampTarget();
    RemoteTargetProfile p = {};
    if (LelaRemote_GetCopy(s_targetIdx, &p) && p.name[0]) {
        return String(p.name);
    }
    return String("PC/TV");
}

bool RemoteBg_GetSilentTap() {
    return s_silentTap;
}

void RemoteBg_SetSilentTap(bool silent) {
    if (s_silentTap == silent) return;
    s_silentTap = silent;
    Preferences p;
    if (p.begin(NVS_NS, false)) {
        p.putBool(KEY_BGMUTE, s_silentTap);
        p.end();
    }
}

void RemoteBg_Update() {
    if (s_state == RemoteBgState::Off) return;

    if (s_state == RemoteBgState::Active &&
        (alarmActive || babyAlarmActive || disconnectAlarmActive)) {
        RemoteBg_Pause();
        return;
    }

    if (s_state != RemoteBgState::Active) return;

    if (isAutoSuspended()) {
        if (!s_wasSuspended) {
            s_sendX = 0;
            s_sendY = 0;
            if (!HaDialogRemotePad::isOpen()) {
                s_engine.endHold();
            }
            s_wasSuspended = true;
        }
        return;
    }

    if (s_wasSuspended) {
        s_wasSuspended = false;
        s_sendX = 0;
        s_sendY = 0;
        s_engine.beginHold();
        s_lastImuUs = micros();
    }

    const uint32_t nowMs = millis();
    if (nowMs - s_lastPingMs >= 4000) {
        s_lastPingMs = nowMs;
        clampTarget();
        LelaRemote_Ping(s_targetIdx);
    }

    const uint32_t nowUs = micros();
    if ((uint32_t)(nowUs - s_lastImuUs) < 10000u) return;
    s_lastImuUs = nowUs;

    if (!M5.Imu.isEnabled()) return;

    float gx = 0, gy = 0, gz = 0, ax = 0, ay = 0, az = 0;
    M5.Imu.update();
    M5.Imu.getGyroData(&gx, &gy, &gz);
    M5.Imu.getAccelData(&ax, &ay, &az);
    DisplayOrientation_ImuToScreen(&gx, &gy);
    DisplayOrientation_ImuToScreen(&ax, &ay);

    const AirMouseOut out = s_engine.update(gx, gy, gz, ax, ay, az, true, nowUs);

    static uint32_t s_lastBgDiagSeq = 0;
    const AirTapDiag diag = s_engine.getLastTapDiag();
    if (diag.seq != s_lastBgDiagSeq) {
        s_lastBgDiagSeq = diag.seq;
        clampTarget();
        LelaRemote_SendTapDiag(s_targetIdx, diag, s_engine.getTapEffectiveThresh(), s_engine.isTapCalibrated());
    }

    s_sendX += out.dx;
    s_sendY += out.dy;

    if (out.tapEvent == AirTapEvent::LeftClick) {
        clampTarget();
        if (s_sendX != 0 || s_sendY != 0) {
            LelaRemote_SendMove(s_targetIdx, s_sendX, s_sendY);
            s_sendX = 0;
            s_sendY = 0;
            s_lastSendMs = nowMs;
        }
        if (!s_silentTap) playToneI2S(1050, 16, true);
        LelaRemote_SendClick(s_targetIdx, 0, 0);
    }

    if (nowMs - s_lastSendMs >= 16) {
        if (s_sendX != 0 || s_sendY != 0) {
            clampTarget();
            LelaRemote_SendMove(s_targetIdx, s_sendX, s_sendY);
            s_sendX = 0;
            s_sendY = 0;
        }
        s_lastSendMs = nowMs;
    }
}
