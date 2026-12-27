#include "Tab5Keyboard.h"
#include <Wire.h>
#include <Preferences.h>

static constexpr uint8_t  KBD_I2C_ADDR  = 0x6D;
static constexpr int      KBD_SDA_PIN   = 0;
static constexpr int      KBD_SCL_PIN   = 1;
// Wire = I2C-Baustein 0. Baustein 1 (Wire1) gehoert M5Unified: Touch, Lagesensor, Ton, Kamera.
static constexpr int      KBD_INT_PIN   = 50;
static constexpr uint32_t KBD_I2C_FREQ  = 100000;

static constexpr uint8_t REG_INT_CFG    = 0x00;
static constexpr uint8_t REG_INT_STA    = 0x01;
static constexpr uint8_t REG_EVENT_NUM  = 0x02;
static constexpr uint8_t REG_BRIGHTNESS = 0x03;
static constexpr uint8_t REG_KBD_MODE   = 0x10;
static constexpr uint8_t REG_RGB_MODE   = 0x11;
static constexpr uint8_t REG_KEY_EVENT  = 0x20;
static constexpr uint8_t REG_HID_EVENT  = 0x30;

static constexpr const char* NVS_NS  = "catmat";
static constexpr const char* NVS_KEY = "hwKbHide";
static constexpr const char* NVS_KEY_ON = "hwKbOn";

static bool             s_wireReady     = false;
static bool             s_connected     = false;
static bool             s_hideOsk       = true;
static bool             s_enabled       = true;    // Einstellung
static bool             s_hasOverride   = false;   // ein Spiel ueberstimmt sie
static bool             s_override      = true;
static bool             s_gameMode      = false;
static uint32_t         s_down[8]       = {};      // gehaltene Tasten, ein Bit je HID-Code
static uint32_t         s_lastProbeMs   = 0;
static uint32_t         s_lastPollMs    = 0;
static lv_obj_t*        s_focusedTa     = nullptr;
static Tab5KeyRemoteCb  s_remoteCb      = nullptr;

static bool writeReg8(uint8_t reg, uint8_t val) {
    Wire.beginTransmission(KBD_I2C_ADDR);
    Wire.write(reg);
    Wire.write(val);
    return Wire.endTransmission(true) == 0;
}

static bool readBytes(uint8_t reg, uint8_t* dst, size_t len) {
    Wire.beginTransmission(KBD_I2C_ADDR);
    Wire.write(reg);
    if (Wire.endTransmission(false) != 0) return false;
    const size_t got = Wire.requestFrom((int)KBD_I2C_ADDR, (int)len, (int)true);
    if (got != len) {
        while (Wire.available()) (void)Wire.read();
        return false;
    }
    for (size_t i = 0; i < len; i++) dst[i] = (uint8_t)Wire.read();
    return true;
}

static bool isActive() { return s_hasOverride ? s_override : s_enabled; }

// Betriebsart und Beleuchtung an die Tastatur schicken; leert auch deren Warteschlange.
static bool configure() {
    memset(s_down, 0, sizeof(s_down));
    if (!writeReg8(REG_KBD_MODE, s_gameMode ? 0 : 1)) return false;
    writeReg8(REG_RGB_MODE, 0);   // Tastenlicht folgt der Betriebsart
    writeReg8(REG_INT_CFG, s_gameMode ? 0x01 : 0x02);
    writeReg8(REG_BRIGHTNESS, isActive() ? 20 : 0);
    writeReg8(REG_EVENT_NUM, 0);
    writeReg8(REG_INT_STA, 0);
    return true;
}

static bool probeAndConfigure() {
    Wire.beginTransmission(KBD_I2C_ADDR);
    if (Wire.endTransmission(true) != 0) return false;
    return configure();
}

// Tastenfeld (Zeile, Spalte) -> HID-Code, nach der Firmware des Herstellers. Tasten, die
// erst mit Umschalten ein Zeichen ergeben, stehen mit dem Code ihrer Grundtaste da.
static const uint8_t KEY_MAP[5][14] = {
    { 0x29, 0x1E, 0x1F, 0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27, 0x2D, 0x2E, 0x4C },   // esc 1..0 - + del
    { 0x35, 0x1E, 0x1F, 0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27, 0x2F, 0x30, 0x31 },   // ` ! @ # ... [ ] Backslash
    { 0x2B, 0x14, 0x1A, 0x08, 0x15, 0x17, 0x1C, 0x18, 0x0C, 0x12, 0x13, 0x33, 0x34, 0x2A },   // tab q..p ; ' Ruecktaste
    { 0xE5, 0xE1, 0x04, 0x16, 0x07, 0x09, 0x0A, 0x0B, 0x0D, 0x0E, 0x0F, 0x52, 0x2D, 0x28 },   // sym Aa a..l hoch _ enter
    { 0xE0, 0xE2, 0x1D, 0x1B, 0x06, 0x19, 0x05, 0x11, 0x10, 0x37, 0x50, 0x51, 0x4F, 0x2C },   // ctrl alt z..m . links runter rechts leer
};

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
        s_enabled = p.getBool(NVS_KEY_ON, true);
        p.end();
    }

    pinMode(KBD_INT_PIN, INPUT_PULLUP);
    s_wireReady = Wire.begin(KBD_SDA_PIN, KBD_SCL_PIN, KBD_I2C_FREQ);
    if (s_wireReady) {
        s_connected = probeAndConfigure();
    }
    s_lastProbeMs = millis();
    Serial.printf("[Tab5Kbd] Init (Wire SDA=%d SCL=%d, 0x%02X): %s\n",
                  KBD_SDA_PIN, KBD_SCL_PIN, KBD_I2C_ADDR,
                  s_connected ? "verbunden" : "nicht erkannt");
}

// Ein Tastendruck geht zuerst an Spiel oder Fernbedienung, sonst ins Textfeld.
static void dispatchPress(uint8_t mod, uint8_t key) {
    bool handled = false;
    if (s_remoteCb) {
        char chBuf[2] = { hidToAscii(mod, key), '\0' };
        handled = s_remoteCb(mod, key, chBuf[0] ? chBuf : nullptr);
    }
    if (!handled) dispatchToLocalLvgl(mod, key);
}

static void gameKey(uint8_t hid, bool down) {
    const uint32_t bit = 1u << (hid & 31);
    if (down) s_down[hid >> 5] |= bit;
    else      s_down[hid >> 5] &= ~bit;
    if (down) dispatchPress(0, hid);
}

// Holt ein Ereignis ab. false, wenn die Warteschlange leer ist oder das Lesen scheitert.
static bool readEvent() {
    if (s_gameMode) {
        uint8_t ev = 0xFF;   // [7] gedrueckt, [6:4] Zeile, [3:0] Spalte
        if (!readBytes(REG_KEY_EVENT, &ev, 1) || ev == 0xFF) return false;
        const uint8_t row = (ev >> 4) & 0x07, col = ev & 0x0F;
        if (isActive() && row < 5 && col < 14) gameKey(KEY_MAP[row][col], (ev & 0x80) != 0);
        return true;
    }
    uint8_t pkt[2] = { 0, 0 };
    if (!readBytes(REG_HID_EVENT, pkt, 2) || pkt[1] == 0xFF) return false;
    if (isActive() && pkt[1] != 0x00) dispatchPress(pkt[0], pkt[1]);   // 0x00 = Loslassen
    return true;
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
        memset(s_down, 0, sizeof(s_down));
        Serial.println("[Tab5Kbd] Verbindung zur Tastatur verloren.");
        return;
    }
    if (qlen == 0) {
        if (intLow) writeReg8(REG_INT_STA, 0);
        return;
    }

    const uint8_t toRead = (qlen > 16) ? 16 : qlen;
    for (uint8_t i = 0; i < toRead; i++) {
        if (!readEvent()) break;
    }
    writeReg8(REG_INT_STA, 0);
}

bool Tab5Keyboard_IsConnected() {
    return s_connected;
}

bool Tab5Keyboard_GetEnabled() {
    return s_enabled;
}

void Tab5Keyboard_SetEnabled(bool on) {
    s_enabled = on;
    if (s_connected) configure();
    Preferences p;
    if (p.begin(NVS_NS, false)) {
        p.putBool(NVS_KEY_ON, on);
        p.end();
    }
}

void Tab5Keyboard_SetOverride(bool on) {
    s_hasOverride = true;
    s_override = on;
    if (s_connected) configure();
}

void Tab5Keyboard_ClearOverride() {
    if (!s_hasOverride) return;
    s_hasOverride = false;
    if (s_connected) configure();
}

void Tab5Keyboard_SetGameMode(bool on) {
    if (on == s_gameMode) return;
    s_gameMode = on;
    if (s_connected) configure();
}

bool Tab5Keyboard_IsDown(uint8_t hidKey) {
    return (s_down[hidKey >> 5] >> (hidKey & 31)) & 1u;
}

#if DIAG_TEST_TOOLS
void Tab5Keyboard_InjectGameKey(uint8_t hidKey, bool down) {
    if (s_gameMode && (isActive() || !down)) gameKey(hidKey, down);
}
#endif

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
    return s_connected && isActive() && s_hideOsk;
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
