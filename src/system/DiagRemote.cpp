// ==============================================================================
// DiagRemote - Implementierung (siehe DiagRemote.h)
// ==============================================================================
#include "DisplayOrientation.h"
#include "Tab5Keyboard.h"
#include "DiagRemote.h"

#include "DebugFlags.h"

#if !DIAG_TEST_TOOLS

void DiagRemote_Update() {}
bool DiagRemote_IsImuCapturing() { return false; }
bool DiagRemote_IsShotActive() { return false; }

#else

#include <Arduino.h>
#include <M5Unified.h>
#include <WiFi.h>
#include <esp_heap_caps.h>
#include <lvgl.h>
#include <stdarg.h>

#include "CrashDiag.h"
#include "DiagRemoteCodec.h"
#include "DiagTouch.h"
#include "GuiManager.h"
#include "LVGL_Driver.h"
#include "RemoteBgService.h"
#include "SharedData.h"   // vidFSMode
#include "VideoLogic.h"
#include "ViewCameraPreview.h"
#include "../gui/game/ViewLuaGame.h"

namespace {

const char REPLY_PREFIX[] = "@lela ";

// Bildschirm im Querformat, wie ihn M5.Display liefert.
const int SCREEN_W = 1280;
const int SCREEN_H = 720;

// Laengste Befehlszeile; was laenger ist, wird bis zum Zeilenende verworfen.
const size_t COMMAND_MAX_CHARS = 96;

// Je Aufruf hoechstens so viele Zeichen lesen bzw. Bilddaten senden: die
// Hauptschleife soll waehrend eines Bildschirmfotos bedienbar bleiben.
const size_t INPUT_BUDGET_CHARS = 128;
const size_t SHOT_BUDGET_BYTES  = 8 * 1024;

const uint32_t LVGL_LOCK_TIMEOUT_MS = 1000;

// Hat LVGL die Geste nach dieser Zeit noch gar nicht abgefragt, fragt es den
// Touchscreen gerade nicht ab (Vollbild-Video): die Geste wird zurueckgezogen.
const uint32_t TOUCH_START_TIMEOUT_MS = 3000;

// Eine begonnene Geste darf dauern - bei voller Last (Video im Fenster) kommt
// LVGL nur selten zum Abfragen. Erst nach dieser Zeit wird sie abgebrochen.
const uint32_t TOUCH_FINISH_TIMEOUT_MS = 30000;

// So viele Testbilder muessen hintereinander an die Anzeige gegangen sein,
// bevor ein Bildschirmfoto mit sichtbarem Video herausgeht. VideoLogic zaehlt
// nur Bilder, die der Anzeigeweg angenommen hat; im Fenster laesst shotCapture()
// LVGL zusaetzlich fertig zeichnen. Eines genuegte damit - das zweite ist Reserve.
const uint32_t PATTERN_SETTLE_FRAMES = 2;

// --- Eingabe ------------------------------------------------------------------
char   s_line[COMMAND_MAX_CHARS + 1];
size_t s_lineLen     = 0;
bool   s_lineTooLong = false;

// --- Laufendes Bildschirmfoto -------------------------------------------------
// Ein Block im PSRAM: das Bild, dahinter die Arbeitspuffer fuer eine Zeile.
struct Shot {
    uint16_t* frame = nullptr;   // SCREEN_W * SCREEN_H Pixel, nullptr = kein Foto unterwegs
    uint8_t*  rle   = nullptr;   // eine kodierte Bildzeile
    char*     text  = nullptr;   // eine Antwortzeile
    size_t    rleCap  = 0;
    size_t    textCap = 0;
    int       row   = 0;         // naechste zu sendende Bildzeile
    uint32_t  bytes = 0;         // kodierte Bytes bisher
    uint32_t  crc   = 0;
};
Shot s_shot;

// --- Laufende Geste -----------------------------------------------------------
bool     s_touchPending = false;   // "touch done" steht noch aus
uint32_t s_touchStartMs = 0;

// --- IMU-Rohdaten-Mitschnitt (200 Hz) -----------------------------------------
bool     s_imuActive       = false;
uint32_t s_imuStartMs      = 0;
uint32_t s_imuDurMs        = 0;
uint32_t s_imuStartUs      = 0;
uint32_t s_imuLastSampleUs = 0;
uint32_t s_imuSamples      = 0;

struct ScreenName { const char* name; ScreenID id; };
const ScreenName SCREENS[] = {
    { "dashboard", SCREEN_DASHBOARD },
    { "catmat",    SCREEN_CATMAT    },
    { "baby",      SCREEN_BABY      },
    { "ha",        SCREEN_HA        },
    { "settings",  SCREEN_SETTINGS  },
    { "lolagame",  SCREEN_LOLA_GAME     },
    { "games",     SCREEN_GAME_LAUNCHER },
    { "luagame",   SCREEN_LUA_GAME      },
};

const char* screenName(ScreenID id) {
    for (const ScreenName& s : SCREENS) {
        if (s.id == id) return s.name;
    }
    return "other";
}

// Eine Antwortzeile. Als Ganzes geschrieben: HWCDC::write haelt seine Sperre
// fuer den ganzen Puffer, Logzeilen anderer Tasks geraten also nicht dazwischen.
void reply(const char* format, ...) {
    char line[256];
    const size_t prefix = sizeof(REPLY_PREFIX) - 1;
    memcpy(line, REPLY_PREFIX, prefix);

    va_list args;
    va_start(args, format);
    int n = vsnprintf(line + prefix, sizeof(line) - prefix - 1, format, args);
    va_end(args);
    if (n < 0) return;
    if ((size_t)n > sizeof(line) - prefix - 2) n = (int)(sizeof(line) - prefix - 2);

    line[prefix + n] = '\n';
    Serial.write((const uint8_t*)line, prefix + (size_t)n + 1);
}

// true, solange eine Bildflaeche fuer Video oder Kamera auf dem Schirm ist.
bool videoAreaVisible() {
    return VideoLogic_GetOutput() != VideoOutput::None || ViewCameraPreview_IsOpen();
}

// Warum gerade kein Bildschirmfoto herausgegeben wird; nullptr = erlaubt.
// Mit sichtbarem Video nur im Testbild-Betrieb, und erst wenn die Bildflaeche
// sicher das Testbild zeigt. Die Kamera des Tab5 kennt kein Testbild.
const char* shotRefusal() {
    if (ViewCameraPreview_IsOpen()) return "camera-visible";
    if (VideoLogic_GetOutput() == VideoOutput::None) return nullptr;
    if (!VideoLogic_GetTestPattern()) return "camera-visible";
    if (VideoLogic_GetTestPatternFrames() < PATTERN_SETTLE_FRAMES) return "pattern-starting";
    return nullptr;
}

void shotRelease() {
    if (s_shot.frame) heap_caps_free(s_shot.frame);
    s_shot = Shot();
}

// Haelt den Bildschirminhalt fest. Die LVGL-Sperre bleibt fuer das ganze Bild
// gehalten, damit es aus einem Guss ist.
bool shotCapture() {
    const size_t frameBytes = (size_t)SCREEN_W * SCREEN_H * sizeof(uint16_t);
    const size_t rleCap     = DiagCodec_Rle565MaxBytes(SCREEN_W);
    const size_t textCap    = sizeof(REPLY_PREFIX) + 2 + DiagCodec_Base64Length(rleCap) + 2;
    const size_t rgbBytes   = (size_t)SCREEN_W * 3;

    uint8_t* block = (uint8_t*)heap_caps_malloc(frameBytes + rleCap + textCap + rgbBytes, MALLOC_CAP_SPIRAM);
    if (!block) return false;

    s_shot.frame   = (uint16_t*)block;
    s_shot.rle     = block + frameBytes;
    s_shot.text    = (char*)(s_shot.rle + rleCap);
    s_shot.rleCap  = rleCap;
    s_shot.textCap = textCap;
    uint8_t* rgb   = (uint8_t*)s_shot.text + textCap;   // nur waehrend der Aufnahme benutzt

    if (!lvgl_port_lock(LVGL_LOCK_TIMEOUT_MS)) {
        shotRelease();
        return false;
    }

    ViewLuaGame::waitIdle();

    // Video im Fenster zeichnet LVGL selbst, und zwar erst beim naechsten
    // Durchlauf. Deshalb vor dem Foto alles Ausstehende zeichnen lassen: erst
    // dann zeigt der Schirm sicher die aktuelle Bildquelle (das Testbild) und
    // keinen aelteren Stand. Im Vollbild zeichnet LVGL nicht - dort malt der
    // Decoder direkt, das Bild steht schon.
    if (VideoLogic_GetOutput() == VideoOutput::BabyView && !vidFSMode) lv_refr_now(NULL);

    for (int y = 0; y < SCREEN_H; y++) {
        M5.Display.readRectRGB(0, y, SCREEN_W, 1, rgb);
        uint16_t* dst = s_shot.frame + (size_t)y * SCREEN_W;
        for (int x = 0; x < SCREEN_W; x++) {
            const uint8_t r = rgb[x * 3], g = rgb[x * 3 + 1], b = rgb[x * 3 + 2];
            dst[x] = (uint16_t)(((r & 0xF8) << 8) | ((g & 0xFC) << 3) | (b >> 3));
        }
    }
    lvgl_port_unlock();
    return true;
}

void shotStart() {
    if (s_shot.frame) { reply("shot busy"); return; }
    if (const char* reason = shotRefusal()) { reply("shot refused %s", reason); return; }

    const uint32_t t0 = millis();
    if (!shotCapture()) { reply("shot failed"); return; }
    reply("shot begin w=%d h=%d fmt=rle565 capture_ms=%lu", SCREEN_W, SCREEN_H, (unsigned long)(millis() - t0));
}

// Sendet die naechsten Bildzeilen, bis das Budget dieses Aufrufs verbraucht ist.
void shotContinue() {
    if (!Serial) { shotRelease(); return; }   // PC abgezogen: nichts mehr zu senden

    const size_t prefix = sizeof(REPLY_PREFIX) - 1;
    size_t sent = 0;
    while (s_shot.row < SCREEN_H && sent < SHOT_BUDGET_BYTES) {
        const uint16_t* pixels = s_shot.frame + (size_t)s_shot.row * SCREEN_W;
        const size_t n = DiagCodec_Rle565Encode(pixels, SCREEN_W, s_shot.rle, s_shot.rleCap);
        s_shot.crc    = DiagCodec_Crc32(s_shot.crc, s_shot.rle, n);
        s_shot.bytes += (uint32_t)n;

        // "@lela d <base64>\n"
        char* out = s_shot.text;
        memcpy(out, REPLY_PREFIX, prefix);
        out[prefix]     = 'd';
        out[prefix + 1] = ' ';
        const size_t chars = DiagCodec_Base64Encode(s_shot.rle, n, out + prefix + 2, s_shot.textCap - prefix - 3);
        out[prefix + 2 + chars] = '\n';
        const size_t length = prefix + 2 + chars + 1;

        Serial.write((const uint8_t*)out, length);
        sent += length;
        s_shot.row++;
    }

    if (s_shot.row >= SCREEN_H) {
        reply("shot end rows=%d bytes=%lu crc=%08lx", SCREEN_H, (unsigned long)s_shot.bytes, (unsigned long)s_shot.crc);
        shotRelease();
    }
}

void sendStatus() {
    const bool wlan = (WiFi.status() == WL_CONNECTED);
    // Der Reset-Grund steht am Ende: er enthaelt Leerzeichen.
    reply("status up=%lu wlan=%s rssi=%d heap=%u dma=%u/%u psram=%u screen=%s video=%d pattern=%d shot=%d crashes=%lu reset=%s",
          (unsigned long)(millis() / 1000),
          wlan ? WiFi.localIP().toString().c_str() : "-",
          wlan ? (int)WiFi.RSSI() : 0,
          (unsigned)(heap_caps_get_free_size(MALLOC_CAP_INTERNAL) / 1024),
          // DMA-faehig: frei / groesster Block. Daraus leben WLAN, Ton und Bildkopie.
          (unsigned)(heap_caps_get_free_size(MALLOC_CAP_INTERNAL | MALLOC_CAP_DMA) / 1024),
          (unsigned)(heap_caps_get_largest_free_block(MALLOC_CAP_INTERNAL | MALLOC_CAP_DMA) / 1024),
          (unsigned)(heap_caps_get_free_size(MALLOC_CAP_SPIRAM) / 1024),
          screenName(gui.getCurrentScreen()),
          videoAreaVisible() ? 1 : 0,
          VideoLogic_GetTestPattern() ? 1 : 0,
          s_shot.frame ? 1 : 0,
          (unsigned long)CrashDiag_GetPanicCount(),
          CrashDiag_ResetReasonText());
}

void switchScreen(const char* name) {
    for (const ScreenName& s : SCREENS) {
        if (strcmp(name, s.name) != 0) continue;
        if (!lvgl_port_lock(LVGL_LOCK_TIMEOUT_MS)) { reply("screen failed busy"); return; }
        gui.switchScreen(s.id, LV_SCR_LOAD_ANIM_NONE);
        lvgl_port_unlock();
        reply("screen %s", s.name);
        return;
    }
    reply("screen unknown (dashboard catmat baby ha settings)");
}

// Testbild statt Kamerabild ein- oder ausschalten (VideoLogic).
void setPattern(const char* arg) {
    const bool on = (strcmp(arg, "on") == 0);
    if (!on && strcmp(arg, "off") != 0) { reply("pattern unknown (on off)"); return; }
    if (!VideoLogic_SetTestPattern(on)) {
        // Abgelehnt wird nur das Einschalten: bei sichtbarem Video oder ohne Speicher.
        reply(VideoLogic_GetOutput() != VideoOutput::None ? "pattern refused video-visible" : "pattern failed no-memory");
        return;
    }
    reply("pattern %s", on ? "on" : "off");
}

void imuControl(const char* arg) {
    if (arg && strcmp(arg, "stop") == 0) {
        if (s_imuActive) {
            s_imuActive = false;
            reply("imu end %lu", (unsigned long)s_imuSamples);
        } else {
            reply("imu idle");
        }
        return;
    }
    if (!M5.Imu.isEnabled()) {
        reply("imu refused no-imu");
        return;
    }
    long sec = (arg && arg[0]) ? strtol(arg, nullptr, 10) : 15;
    if (sec < 1) sec = 15;
    if (sec > 60) sec = 60;

    s_imuActive       = true;
    s_imuStartMs      = millis();
    s_imuDurMs        = (uint32_t)sec * 1000UL;
    s_imuStartUs      = micros();
    s_imuLastSampleUs = s_imuStartUs - 5000UL;
    s_imuSamples      = 0;
    reply("imu begin %lu", (unsigned long)sec);
}

void tapCalControl(const char* arg) {
    AirMouseEngine& eng = RemoteBg_Engine();
    if (arg && strcmp(arg, "reset") == 0) {
        eng.resetTapCalibration();
    }
    const AirTapDiag d = eng.getLastTapDiag();
    float ax[3] = { 0.0f, 0.0f, 0.0f };
    eng.getTapAxis(ax);
    const char* modeStr = (eng.getTapMode() == AirTapMode::SingleTap) ? "1x"
                        : ((eng.getTapMode() == AirTapMode::DoubleTap) ? "2x" : "off");
    const char* strStr  = (eng.getTapStrength() == AirTapStrength::Light) ? "light"
                        : ((eng.getTapStrength() == AirTapStrength::Strong) ? "strong" : "medium");
    reply("tapcal cal=%d mode=%s str=%s med=%.3f thresh=%.3f eff=%.3f axis=%.3f,%.3f,%.3f last_sh=%.3f last_prew=%.1f last_postw=%.1f last_mina=%.3f last_gd=%.4f last_ax=%.2f last_pass=%d last_rsn=%s",
          eng.isTapCalibrated() ? 1 : 0, modeStr, strStr,
          eng.getTapCalMedian(), eng.getTapCalThresh(), eng.getTapEffectiveThresh(),
          ax[0], ax[1], ax[2],
          d.peakSh, d.preWMed, d.postWMax, d.minPreA, d.gdCross, d.axisDot,
          d.passed ? 1 : 0, d.reason);
}

void imuContinue() {
    if (!s_imuActive) return;
    const uint32_t nowMs = millis();
    if ((nowMs - s_imuStartMs) >= s_imuDurMs) {
        s_imuActive = false;
        reply("imu end %lu", (unsigned long)s_imuSamples);
        return;
    }
    const uint32_t nowUs = micros();
    if ((uint32_t)(nowUs - s_imuLastSampleUs) < 5000UL) return;
    s_imuLastSampleUs = nowUs;

    float ax = 0, ay = 0, az = 0, gx = 0, gy = 0, gz = 0;
    M5.Imu.update();
    M5.Imu.getAccelData(&ax, &ay, &az);
    M5.Imu.getGyroData(&gx, &gy, &gz);
    s_imuSamples++;
    reply("i %lu %.4f %.4f %.4f %.2f %.2f %.2f",
          (unsigned long)(nowUs - s_imuStartUs), ax, ay, az, gx, gy, gz);
}

inline bool onScreen(DiagTouchPoint p) {
    return p.x >= 0 && p.x < SCREEN_W && p.y >= 0 && p.y < SCREEN_H;
}

// Beginnt eine kuenstliche Geste; "touch done" folgt aus touchContinue().
void touchStart(DiagTouchPoint from, DiagTouchPoint to, uint16_t steps) {
    if (s_touchPending) { reply("touch refused busy"); return; }
    if (!onScreen(from) || !onScreen(to)) { reply("touch refused range"); return; }

    // Auf der Home-Assistant-Ansicht schaltet ein Tipper echte Geraete im
    // Haus. Die Fernsteuerung fasst dort nichts an.
    if (gui.getCurrentScreen() == SCREEN_HA) { reply("touch refused ha-screen"); return; }

    if (!lvgl_port_lock(LVGL_LOCK_TIMEOUT_MS)) { reply("touch refused busy"); return; }
    DiagTouch_Start(from, to, steps);
    lvgl_port_unlock();

    s_touchPending = true;
    s_touchStartMs = millis();
}

// Meldet das Ende der Geste, sobald LVGL das Abheben gesehen hat.
void touchContinue() {
    if (!DiagTouch_IsActive()) {
        s_touchPending = false;
        reply("touch done");
        return;
    }
    const bool     begun   = DiagTouch_HasBegun();
    const uint32_t elapsed = millis() - s_touchStartMs;
    if (elapsed < (begun ? TOUCH_FINISH_TIMEOUT_MS : TOUCH_START_TIMEOUT_MS)) return;

    // Zurueckziehen, damit die Geste nicht irgendwann spaeter unerwartet
    // ablaeuft. "timeout": LVGL hat nichts davon gesehen. "aborted": der Finger
    // lag schon auf - LVGL sieht als Naechstes den echten Touchscreen, also ein
    // Abheben, und fuehrt einen begonnenen Tipper damit noch aus.
    if (lvgl_port_lock(LVGL_LOCK_TIMEOUT_MS)) {
        DiagTouch_Cancel();
        lvgl_port_unlock();
        s_touchPending = false;
        reply(begun ? "touch aborted" : "touch timeout");
    }
}

// Stellt die Drehung wie in den Einstellungen; ohne Argument nur Auskunft.
void turnControl(const char* arg) {
    static const char* const NAMES[] = { "auto", "normal", "flipped" };   // Reihenfolge wie DisplayTurn
    if (!lvgl_port_lock(LVGL_LOCK_TIMEOUT_MS)) { reply("turn refused busy"); return; }
    for (uint8_t i = 0; i < 3; i++) {
        if (strcmp(arg, NAMES[i]) == 0) DisplayOrientation_Set((DisplayTurn)i);
    }
    reply("turn %s screen=%s lock=%d kbd=%d", NAMES[(uint8_t)DisplayOrientation_Get()],
          DisplayOrientation_IsFlipped() ? "flipped" : "normal", DisplayOrientation_IsLocked() ? 1 : 0,
          Tab5Keyboard_IsConnected() ? 1 : 0);
    lvgl_port_unlock();
}

void keyControl(int16_t hid, int16_t down) {
    if (hid > 255) { reply("key refused range"); return; }
    if (!lvgl_port_lock(LVGL_LOCK_TIMEOUT_MS)) { reply("key refused busy"); return; }
    Tab5Keyboard_InjectGameKey((uint8_t)hid, down != 0);
    lvgl_port_unlock();
    reply("key %d %d", (int)hid, down ? 1 : 0);
}

// Zaehlt die belegten Bloecke des DMA-faehigen Speichers. Zwei Aufrufe verglichen zeigen, was waechst.
struct HeapCount { uint32_t size, blocks; };
constexpr size_t HEAP_KINDS = 192;
HeapCount s_heapKinds[HEAP_KINDS];
size_t    s_heapKindCount = 0;

// Laeuft mit gesperrtem Heap: nichts anfordern, nichts ausgeben.
bool countBlock(walker_heap_into_t, walker_block_info_t block, void*) {
    if (!block.used) return true;
    for (size_t i = 0; i < s_heapKindCount; i++) {
        if (s_heapKinds[i].size == block.size) { s_heapKinds[i].blocks++; return true; }
    }
    if (s_heapKindCount < HEAP_KINDS) s_heapKinds[s_heapKindCount++] = { (uint32_t)block.size, 1 };
    return true;
}

void sendHeap() {
    s_heapKindCount = 0;
    heap_caps_walk(MALLOC_CAP_INTERNAL | MALLOC_CAP_DMA, countBlock, nullptr);
    for (size_t i = 0; i < s_heapKindCount; i++) {
        if (s_heapKinds[i].size * s_heapKinds[i].blocks >= 512) {
            reply("heap %lu x%lu", (unsigned long)s_heapKinds[i].size, (unsigned long)s_heapKinds[i].blocks);
        }
    }
    reply("heap done kinds=%u", (unsigned)s_heapKindCount);
}

void execute(const DiagRequest& request) {
    const int16_t* n = request.numbers;
    switch (request.command) {
    case DiagCommand::None:    break;   // keine Befehlszeile: stillschweigend uebergehen
    case DiagCommand::Ping:    reply("pong"); break;
    case DiagCommand::Status:  sendStatus(); break;
    case DiagCommand::Shot:    shotStart(); break;
    case DiagCommand::Screen:  switchScreen(request.arg); break;
    case DiagCommand::Pattern: setPattern(request.arg); break;
    case DiagCommand::Imu:     imuControl(request.arg); break;
    case DiagCommand::TapCal:  tapCalControl(request.arg); break;
    case DiagCommand::Heap:    sendHeap(); break;
    case DiagCommand::Turn:    turnControl(request.arg); break;
    case DiagCommand::Key:     keyControl(n[0], n[1]); break;
    case DiagCommand::Tap:     touchStart({ n[0], n[1] }, { n[0], n[1] }, DIAG_TOUCH_TAP_STEPS); break;
    case DiagCommand::Swipe:   touchStart({ n[0], n[1] }, { n[2], n[3] }, DIAG_TOUCH_SWIPE_STEPS); break;
    case DiagCommand::Help:
        reply("commands: ping, status, screen <name>, shot, tap <x> <y>, swipe <x1> <y1> <x2> <y2>, pattern <on|off>, imu <sec|stop>, tapcal [reset], turn [auto|normal|flipped], key <hid> <1|0>, heap");
        break;
    case DiagCommand::Unknown: reply("unknown (lela help)"); break;
    }
}

// Sammelt Zeichen bis zum Zeilenende und fuehrt hoechstens eine Zeile aus.
void readInput() {
    size_t budget = INPUT_BUDGET_CHARS;
    while (budget-- > 0 && Serial.available() > 0) {
        const int c = Serial.read();
        if (c < 0) break;

        if (c == '\n' || c == '\r') {
            const bool usable = (s_lineLen > 0 && !s_lineTooLong);
            s_line[s_lineLen] = '\0';
            s_lineLen     = 0;
            s_lineTooLong = false;
            if (usable) { execute(DiagCodec_Parse(s_line)); return; }
            continue;
        }
        if (s_lineLen < COMMAND_MAX_CHARS) s_line[s_lineLen++] = (char)c;
        else                      s_lineTooLong = true;
    }
}

} // namespace

void DiagRemote_Update() {
    readInput();
    if (s_touchPending) touchContinue();
    if (s_shot.frame) shotContinue();
    if (s_imuActive) imuContinue();
}

bool DiagRemote_IsImuCapturing() {
    return s_imuActive;
}

bool DiagRemote_IsShotActive() {
    return s_shot.frame != nullptr;
}

#endif // DIAG_TEST_TOOLS
