#include "Tab5Keyboard.h"
#include <Wire.h>
#include <Preferences.h>

static constexpr uint8_t  KBD_I2C_ADDR  = 0x6D;
static constexpr int      KBD_SDA_PIN   = 0;
static constexpr int      KBD_SCL_PIN   = 1;
static constexpr int      KBD_INT_PIN   = 50;
static constexpr uint32_t KBD_I2C_FREQ  = 100000;

static constexpr uint8_t REG_INT_CFG    = 0x00;
static constexpr uint8_t REG_INT_STA    = 0x01;
static constexpr uint8_t REG_EVENT_NUM  = 0x02;
static constexpr uint8_t REG_BRIGHTNESS = 0x10;
static constexpr uint8_t REG_KBD_MODE   = 0x11;
static constexpr uint8_t REG_HID_EVENT  = 0x30;

static constexpr const char* NVS_NS  = "catmat";
static constexpr const char* NVS_KEY = "hwKbHide";

static bool             s_wireReady     = false;
static bool             s_connected     = false;
static bool             s_hideOsk       = true;
static uint32_t         s_lastProbeMs   = 0;
static uint32_t         s_lastPollMs    = 0;
static lv_obj_t*        s_focusedTa     = nullptr;
static Tab5KeyRemoteCb  s_remoteCb      = nullptr;

static bool writeReg8(uint8_t reg, uint8_t val) {
    Wire1.beginTransmission(KBD_I2C_ADDR);
    Wire1.write(reg);
    Wire1.write(val);
    return Wire1.endTransmission(true) == 0;
}

static bool readBytes(uint8_t reg, uint8_t* dst, size_t len) {
    Wire1.beginTransmission(KBD_I2C_ADDR);
    Wire1.write(reg);
    if (Wire1.endTransmission(false) != 0) return false;
    const size_t got = Wire1.requestFrom((int)KBD_I2C_ADDR, (int)len, (int)true);
    if (got != len) {
        while (Wire1.available()) (void)Wire1.read();
        return false;
    }
    for (size_t i = 0; i < len; i++) dst[i] = (uint8_t)Wire1.read();
    return true;
}

static bool probeAndConfigure() {
    Wire1.beginTransmission(KBD_I2C_ADDR);
    if (Wire1.endTransmission(true) != 0) return false;

    // HID-Modus aktivieren (1), HID-Interrupt aktiv (0x02), Helligkeit 20
    if (!writeReg8(REG_KBD_MODE, 1)) return false;
    writeReg8(REG_INT_CFG, 0x02);
    writeReg8(REG_BRIGHTNESS, 20);
    writeReg8(REG_EVENT_NUM, 0);
    writeReg8(REG_INT_STA, 0);
    return true;
}

static char hidToAscii(uint8_t mod, uint8_t k) {
    const bool shift = (mod & 0x22) != 0;
    if (k >= 0x04 && k <= 0x1D) {
        char c = (char)('a' + (k - 0x04));
        return shift ? (char)toupper((unsigned char)c) : c;
    }
    if (k >= 0x1E && k <= 0x26) {
        static const char* SH = "!@#$%^&*(";
        return shift ? SH[k - 0x1E] : (char)('1' + (k - 0x1E));
    }
    switch (k) {
        case 0x27: return shift ? ')' : '0';
        case 0x2C: return ' ';
        case 0x2D: return shift ? '_' : '-';
        case 0x2E: return shift ? '+' : '=';
        case 0x2F: return shift ? '{' : '[';
        case 0x30: return shift ? '}' : ']';
        case 0x31: return shift ? '|' : '\\';
        case 0x33: return shift ? ':' : ';';
        case 0x34: return shift ? '"' : '\'';
        case 0x35: return shift ? '~' : '`';
        case 0x36: return shift ? '<' : ',';
        case 0x37: return shift ? '>' : '.';
        case 0x38: return shift ? '?' : '/';
        default:   return 0;
    }
}

static void dispatchToLocalLvgl(uint8_t mod, uint8_t k) {
    if (!s_focusedTa || !lv_obj_is_valid(s_focusedTa)) {
        s_focusedTa = nullptr;
        return;
    }
    if (!lv_obj_has_state(s_focusedTa, LV_STATE_FOCUSED)) return;

    if (k == 0x2A) { // Backspace
        lv_textarea_del_char(s_focusedTa);
        return;
    }
    if (k == 0x4C) { // Delete
        lv_textarea_del_char_forward(s_focusedTa);
        return;
    }
    if (k == 0x50) { // Left
        lv_textarea_cursor_left(s_focusedTa);
        return;
    }
    if (k == 0x4F) { // Right
        lv_textarea_cursor_right(s_focusedTa);
        return;
    }
    if (k == 0x52) { // Up
        lv_textarea_cursor_up(s_focusedTa);
        return;
    }
    if (k == 0x51) { // Down
        lv_textarea_cursor_down(s_focusedTa);
        return;
    }
    if (k == 0x28) { // Enter
        if (lv_textarea_get_one_line(s_focusedTa)) {
            lv_event_send(s_focusedTa, LV_EVENT_READY, nullptr);
        } else {
            lv_textarea_add_char(s_focusedTa, '\n');
        }
        return;
    }
    if (k == 0x29) { // Escape
        lv_event_send(s_focusedTa, LV_EVENT_CANCEL, nullptr);
        return;
    }
    const char c = hidToAscii(mod, k);
    if (c != 0) {
        lv_textarea_add_char(s_focusedTa, (uint32_t)(uint8_t)c);
    }
}

void Tab5Keyboard_Init() {
    Preferences p;
    if (p.begin(NVS_NS, true)) {
        s_hideOsk = p.getBool(NVS_KEY, true);
        p.end();
    }

    pinMode(KBD_INT_PIN, INPUT_PULLUP);
    s_wireReady = Wire1.begin(KBD_SDA_PIN, KBD_SCL_PIN, KBD_I2C_FREQ);
    if (s_wireReady) {
        s_connected = probeAndConfigure();
    }
    s_lastProbeMs = millis();
    Serial.printf("[Tab5Kbd] Init (Wire1 SDA=%d SCL=%d, 0x%02X): %s\n",
                  KBD_SDA_PIN, KBD_SCL_PIN, KBD_I2C_ADDR,
                  s_connected ? "verbunden" : "nicht erkannt");
}

void Tab5Keyboard_Update() {
    if (!s_wireReady) return;
    const uint32_t now = millis();

    if (!s_connected) {
        if (now - s_lastProbeMs < 2000) return;
        s_lastProbeMs = now;
        if (probeAndConfigure()) {
            s_connected = true;
            Serial.println("[Tab5Kbd] Externe Tastatur (A164, 0x6D) verbunden.");
        }
        return;
    }

    const bool intLow = (digitalRead(KBD_INT_PIN) == LOW);
    if (!intLow && (now - s_lastPollMs < 20)) return;
    s_lastPollMs = now;

    uint8_t qlen = 0;
    if (!readBytes(REG_EVENT_NUM, &qlen, 1)) {
        s_connected = false;
        s_lastProbeMs = now;
        Serial.println("[Tab5Kbd] Verbindung zur Tastatur verloren.");
        return;
    }
    if (qlen == 0) {
        if (intLow) writeReg8(REG_INT_STA, 0);
        return;
    }

    const uint8_t toRead = (qlen > 16) ? 16 : qlen;
    for (uint8_t i = 0; i < toRead; i++) {
        uint8_t pkt[2] = {0, 0};
        if (!readBytes(REG_HID_EVENT, pkt, 2)) break;
        const uint8_t mod = pkt[0];
        const uint8_t key = pkt[1];
        if (key == 0xFF) break;
        if (key == 0x00) continue; // Release/Idle-Frame ignorieren

        bool handled = false;
        if (s_remoteCb) {
            char chBuf[2] = { hidToAscii(mod, key), '\0' };
            handled = s_remoteCb(mod, key, chBuf[0] ? chBuf : nullptr);
        }
        if (!handled) {
            dispatchToLocalLvgl(mod, key);
        }
    }
    writeReg8(REG_INT_STA, 0);
}

bool Tab5Keyboard_IsConnected() {
    return s_connected;
}

bool Tab5Keyboard_GetHideOsk() {
    return s_hideOsk;
}

void Tab5Keyboard_SetHideOsk(bool on) {
    s_hideOsk = on;
    Preferences p;
    if (p.begin(NVS_NS, false)) {
        p.putBool(NVS_KEY, on);
        p.end();
    }
}

bool Tab5Keyboard_ShouldHideOsk() {
    return s_connected && s_hideOsk;
}

void Tab5Keyboard_SetFocusedTextarea(lv_obj_t* ta) {
    s_focusedTa = ta;
}

bool Tab5Keyboard_HasFocusedTextarea() {
    return s_focusedTa && lv_obj_is_valid(s_focusedTa) && lv_obj_has_state(s_focusedTa, LV_STATE_FOCUSED);
}

void Tab5Keyboard_SetRemoteCallback(Tab5KeyRemoteCb cb) {
    s_remoteCb = cb;
}
