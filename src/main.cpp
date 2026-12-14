#include <Arduino.h>
#include <lvgl.h>
#include <M5Unified.h>
#include <SPI.h>
#include <Wire.h>
#include <WiFi.h>


// ==============================================================
// FAIL-SAFE USB-HOST INTEGRATION (CDC-ACM VCP)
// ==============================================================
#if __has_include(<USBHostSerial.h>)
    #include <USBHostSerial.h>
    USBHostSerial dongleUSB;

    // Status-Tracker fuer den physischen Dongle (Heuristik)
    volatile bool dongleIsPhysicallyConnected = false;

    // Wir parsen die internen Bibliotheks-Logs, um den Status sicher zu ermitteln!
    // Wir parsen die internen Bibliotheks-Logs, um den Status sicher zu ermitteln!
    void usbHostLogger(const char* msg) {
        String s = String(msg);
        s.toLowerCase();
        
        // --- ANTI-SPAM FILTER ---
        // Unterdruecke die nervige Dauermeldung, wenn der Dongle fehlt
        if (s.indexOf("falling back to cdc") >= 0 || s.indexOf("vcp open returned null") >= 0) {
            dongleIsPhysicallyConnected = false;
            return; // Sofort abbrechen, NICHT printen!
        }
        
        // Die Bibliothek meldet typischerweise Verbindungsereignisse im Log
        if (s.indexOf("disconnect") >= 0 || s.indexOf("error") >= 0 || s.indexOf("fail") >= 0 || s.indexOf("unmount") >= 0) {
            dongleIsPhysicallyConnected = false;
        } else if (s.indexOf("connect") >= 0 || s.indexOf("ready") >= 0 || s.indexOf("open") >= 0 || s.indexOf("mount") >= 0) {
            dongleIsPhysicallyConnected = true;
        }
        
        Serial.print("[USBHostSerial] ");
        Serial.println(msg);
    }

    // Custom Stream-Adapter für die Bibliothek
    class UsbStreamWrapper : public Stream {
    private:
        USBHostSerial* _usb;
    public:
        UsbStreamWrapper(USBHostSerial* usb) : _usb(usb) {}
        int available() override { return _usb->available(); }
        int read() override { return _usb->read(); }
        int peek() override { return -1; } 
        void flush() override { }
        size_t write(uint8_t c) override { return _usb->write(c); }
        size_t write(const uint8_t *buffer, size_t size) override { return _usb->write(buffer, size); }
    };

    UsbStreamWrapper dongleStream(&dongleUSB);
#else
    HardwareSerial& dongleStream = Serial2; 
    volatile bool dongleIsPhysicallyConnected = true; // Fallback
#endif
// ==============================================================

#include "LVGL_Driver.h" 
#include "SharedData.h"
#include "SystemLogic.h"
#include "GuiManager.h"
#include "UiTheme.h"
#include "HaTheme.h"
#include "DebugFlags.h"
#include "AudioCodecTab5.h"
#include "AudioStreamLogic.h"
#include "WebSetupLogic.h" 
#include "VideoLogic.h"    
#include "HaWebsocketLogic.h" 
#include "BleLogic.h"
#include "ViewBootScreen.h"
#include "CrashDiag.h"   // Absturz-Diagnose ueber Neustarts (Experiment E-1)
#include "ColdRestart.h" // Kaltstart statt Warmstart (stummer Lautsprecher)
#include "BootJingle.h"  // Start-Jingle "Mrrp? + Spieluhr"
#include "HangGuard.h"   // Waechter gegen ein eingefrorenes Geraet
#include "SessionResume.h" // Babyphone nach ungewolltem Neustart fortsetzen
#include "WifiConnect.h"
#include "DisplayBrightness.h"
#include "DiagRemote.h"    // Fernsteuerung ueber USB (nur mit DIAG_TEST_TOOLS)


extern bool lvgl_port_lock(uint32_t timeout_ms);
extern void lvgl_port_unlock(void);
extern void ViewBaby_ExitFS(); 

extern lv_obj_t * splash_status_label; 


// Zeitmarke im Log: wo die Bootzeit bleibt (Messung Startzeit, 2026-11).
static void bootMark(const char* phase) {
    Serial.printf("[Boot] %s: %lu ms\n", phase, (unsigned long)millis());
}

void updateStaticStatus(const char* text) {
    M5.Display.fillRect(0, 675, 1280, 45, TFT_BLACK);
    M5.Display.setTextColor(m5gfx::color565(150, 150, 150));
    M5.Display.setTextDatum(middle_center);
    M5.Display.setFont(&fonts::FreeSans12pt7b);
    M5.Display.drawString(text, 640, 695);
}


void setup() {
    Serial.begin(115200);

    // Bewusst KEIN Serial.setTxTimeoutMs(0). Der Versuch, damit blockierende
    // Ausgaben zu vermeiden, fiel zeitlich mit einem neuen Absturz beim Booten
    // zusammen (Panic, danach haengender Panic-Handler, Hardware-Watchdog) und
    // hat nachweislich Logzeilen verstuemmelt. Die Vorgabefrist der HWCDC
    // bleibt deshalb unveraendert.
    delay(10); // ANTI-BLOCK: Massiv gekuerzt von 1000ms
    Serial.println("\n--- SYSTEM BOOT ---");
    // =========================================================
    // 1. ALLERERSTER BEFEHL IM SYSTEM!
    // Sichert sofort 150KB perfekt zusammenhaengendes internes RAM 
    // fuer maximales Video-DMA, bevor das WLAN fragmentieren kann!
    // =========================================================
    // Frueher wurden hier 150 KB internes RAM als Video-Downloadpuffer
    // reserviert. Das ist entfallen:
    //   - Die JPEG-Puffer legt jetzt VideoDecoder ueber jpeg_alloc_decoder_mem()
    //     im PSRAM an, treiberkonform ausgerichtet.
    //   - Internes RAM ist knapp (231 KB frei) und wird vom SDIO-WLAN-Treiber
    //     fuer DMA-Puffer gebraucht; er alloziert sie pro Paket ueber den Heap.
    // Siehe doc/video_refactoring.md, 2.18.
    
    // Absturz-Historie auswerten, bevor irgendetwas anderes laeuft.
    // Unterscheidet Kalt- von Warmstart (siehe src/doc/video_refactoring.md, E-1).
    CrashDiag_Init();
    
    auto cfg = M5.config();
    M5.begin(cfg);

    // Nach einem Absturz (Panic, Watchdog) sofort kurz stromlos
    // schalten - sonst bleibt der Lautsprecher stumm. Kehrt dann nicht zurueck.
    // Braucht die Uhr und die Expander aus M5.begin(), siehe ColdRestart.h.
    ColdRestart_Init();
    delay(10); // ANTI-BLOCK: Massiv gekuerzt von 500ms
    Serial.println("[AUDIO] Erzwinge I2S Hardware-Reset...");
    M5.Speaker.end();
    M5.Mic.end();
    delay(100);


    Data_Init(); // Laedt sofort die wifiSsid aus dem Speicher
    UiTheme::init();   // Farbschema - braucht die Einstellungen, vor dem ersten Bildschirm
    HaTheme::init();   // HA-App: Gegenfarben fuer Nutzerfarben an/aus
    
    // ==============================================================
    // EARLY-RADIO-INIT: WLAN sofort im Hintergrund starten!
    // ==============================================================
    Serial.println("[SYSTEM] Konfiguriere WLAN-Pins fuer M5Tab5...");
    WiFi.setPins(12, 13, 11, 10, 9, 8, 15);
    
    // Startfolge: zuerst das zuletzt verbundene Netz, danach die gemerkten nach
    // Prioritaet (WifiConnect.h). Ist das WLAN abgeschaltet oder kein Netz
    // bekannt, startet nichts - der Bootscreen wartet dann auch nicht darauf.
    if (wifiEnabled && WifiConnect_BootStart()) {
        Serial.println("[SYSTEM] WLAN startet asynchron im Hintergrund...");
        WiFi.setTxPower(WIFI_POWER_19_5dBm);
        WiFi.setSleep(false);
        wifiStarted = true; // Verhindert, dass SystemLogic es doppelt startet
    }

    // Gespeicherte Helligkeit direkt beim Start anwenden
    DisplayBrightness_Apply();

    BleLogic_Init();

    #if __has_include(<USBHostSerial.h>)
        Serial.println("[USB] Starte USBHostSerial Treiber...");
        dongleUSB.setLogger(usbHostLogger);
        dongleUSB.begin(115200, 0, 0, 8); 
        BleLogic_SetDongleStream(&dongleStream);
    #else
        Serial.println("[USB] WARNUNG: Library fehlt. Nutze Dummy-Serial.");
        dongleStream.begin(115200);
        BleLogic_SetDongleStream(&dongleStream);
    #endif

    Serial.println("[AUDIO-DIAG] Erzwinge I2S/I2C Hardware-Reset...");
    M5.Speaker.end();
    delay(100); // ANTI-CRASH FIX: Muss 100ms bleiben fuer echten Hardware-Reset!
    bool speaker_ok = M5.Speaker.begin();
    
    if (speaker_ok) {
        Serial.println("[AUDIO-DIAG] ERFOLG: Audio-Hardware ist online!");
        M5.Speaker.setVolume(255);
        int uiVol = (int)( (muteMaster ? 0 : volMaster/100.0f) * (muteUI ? 0 : volUI/100.0f) * 255.0f );
        M5.Speaker.setChannelVolume(1, uiVol);
        
        // Start-Jingle berechnen; gespielt wird er aus loop() (BootJingle.h).
        BootJingle_Start();
    }

    // Absturzbericht erst hier: vorher ist der USB-CDC-Port noch nicht
    // enumeriert und die Ausgabe ginge verloren.
    CrashDiag_Report();
#if DIAG_TEST_TOOLS
    // Zustand der Audio-Kette direkt nach dem Start - zum Vergleich Kaltstart /
    // Reset-Knopf (Ton geht) gegen Absturz / Neustart (Ton stumm).
    // Siehe AudioCodecTab5.h.
    AudioCodec_Dump(CrashDiag_WasColdStart() ? "Start: Kaltstart" : "Start: Warmstart");
#endif

    M5.Display.setRotation(1); 
    M5.Display.setSwapBytes(true);
    M5.Display.fillScreen(TFT_BLACK);
    
    M5.Display.setTextColor(m5gfx::color565(0, 160, 255));
    M5.Display.setTextDatum(middle_center);
    M5.Display.setFont(&fonts::FreeSansBold24pt7b);
    M5.Display.setTextSize(3);
    M5.Display.drawString("Lela OS 2", 640, 150);

    uint16_t c_white = m5gfx::color565(255, 255, 255);
    uint16_t c_blue = m5gfx::color565(79, 165, 214);
    uint16_t c_orange = m5gfx::color565(230, 126, 34);

    int cx = 340;
    int cy = 400;
    int cat_pts[][2] = {{0,0}, {12,36}, {42,36}, {66,24}, {72,9}, {84,9}, {96,27}, {84,42}, {84,72}, {72,72}, {72,54}, {42,54}, {42,72}, {30,72}, {30,54}, {12,36}};
    for(int i=0; i<15; i++) M5.Display.drawWideLine(cx+cat_pts[i][0]*1.5, cy+cat_pts[i][1]*1.5, cx+cat_pts[i+1][0]*1.5, cy+cat_pts[i+1][1]*1.5, 6, c_white);
    M5.Display.drawWideLine(cx+cat_pts[15][0]*1.5, cy+cat_pts[15][1]*1.5, cx+cat_pts[0][0]*1.5, cy+cat_pts[0][1]*1.5, 6, c_white);
    
    int bx = 790; int by = 400;
    int b_pts[][2] = {{45, 90}, {135, 90}, {150, 135}, {135, 180}, {45, 180}, {30, 135}, {45, 90}};
    for(int i=0; i<6; i++) M5.Display.drawWideLine(bx+b_pts[i][0]*1.5, by+b_pts[i][1]*1.5, bx+b_pts[i+1][0]*1.5, by+b_pts[i+1][1]*1.5, 9, c_blue);
    int h_pts[][2] = {{60, 45}, {120, 45}, {135, 66}, {120, 90}, {60, 90}, {45, 66}, {60, 45}};
    for(int i=0; i<6; i++) M5.Display.drawWideLine(bx+h_pts[i][0]*1.5, by+h_pts[i][1]*1.5, bx+h_pts[i+1][0]*1.5, by+h_pts[i+1][1]*1.5, 6, c_white);
    M5.Display.drawWideLine(bx+84*1.5, by+78*1.5, bx+96*1.5, by+78*1.5, 6, c_orange);
    M5.Display.drawWideLine(bx+96*1.5, by+78*1.5, bx+96*1.5, by+84*1.5, 6, c_orange);
    M5.Display.drawWideLine(bx+96*1.5, by+84*1.5, bx+84*1.5, by+84*1.5, 6, c_orange);
    M5.Display.drawWideLine(bx+84*1.5, by+84*1.5, bx+84*1.5, by+78*1.5, 6, c_orange);

    M5.Display.setTextColor(c_white);
    M5.Display.setTextSize(1);
    M5.Display.drawString("zzzZZZ", bx+120, by+40);

    startTime = millis();

    updateStaticStatus("Lade Grafik-Engine und reserviere Speicher...");
    Lvgl_Init();
    bootMark("LVGL bereit");
    AudioStreamLogic_Init(); 

    int batLevel = M5.Power.getBatteryLevel();
    if (batLevel >= 0 && batLevel <= 100) {
        batteryPercent = batLevel;
    }

    updateStaticStatus("Lese Flash-Speicher & Konfigurationen...");
    SystemLogic_Init(); 
    bootMark("Systemdienste initialisiert");

    updateStaticStatus("Bereite Benutzeroberflaeche vor...");
    
    // ZENTRALER FIX: Grafik-Operationen (gui.init) muessen gelockt werden,
    // um Deadlocks mit dem Hintergrund-Task zu verhindern!
    if (lvgl_port_lock(portMAX_DELAY)) {
        gui.init();
        lvgl_port_unlock();
    }

    updateStaticStatus("Starte Hintergrunddienste...");
    SystemLogic_Update(); 
    bootMark("setup() fertig");

    // Erst jetzt: setup() selbst darf lange dauern, die Ueberwachung gilt dem
    // laufenden Betrieb.
    HangGuard_Init();
}


void loop() {
    HangGuard_LoopAlive();
    M5.update(); 
    CrashDiag_Update();   // Lebenszeichen fuer die Absturz-Diagnose
    ColdRestart_Update(); // Schleifenschutz nach stabiler Laufzeit zuruecksetzen
    BootJingle_Update();
    
    // BOOTSCREEN-DAUER: Auf 1,2 Sekunden verkuerzt (passend zur Startmelodie)
    bool nativeSplashActive = (millis() - startTime < 1200);

    // ANTI-SKIP FIX: LVGL darf keine Zeit berechnen, waehrend der Bootscreen sichtbar ist.
    // So startet die Animation danach exakt bei Frame 0 und nicht in der Mitte!
    if (!nativeSplashActive) {
        static uint32_t last_tick = 0;
        if (last_tick == 0) last_tick = millis(); // Setzt den Startpunkt exakt auf das Ende des Splashs
        uint32_t now = millis();
        uint32_t dt = now - last_tick;
        last_tick = now;
        if (dt > 50) dt = 50;
        lv_tick_inc(dt); 
    }
    
    if (lvgl_port_lock(0)) {
        HangGuard_UiAlive();
        
        // LVGL darf erst zeichnen, wenn der native Splash beendet ist!
        if (!vidFSMode && !nativeSplashActive) {
            lv_timer_handler();
        }
        
// ==============================================================
        // DIE NEUE STATE-MACHINE FUER DIE BOOT-ANIMATION
        // ==============================================================
        if (!nativeSplashActive && gui.getCurrentScreen() == (ScreenID)99) {
            static BootState current_boot_state = BOOT_STATE_INIT;
            
            
            BootState new_state = current_boot_state;
            const char* info = "";

            // Nur auf das WLAN warten. Home Assistant verbindet sich erst beim
            // Oeffnen der HA-App - frueher wartete der Start hier zusaetzlich
            // auf HA und lief dabei jedes Mal in die 2,5-s-Toleranz.
            //
            // Der Bootscreen folgt der Startfolge von WifiConnect (zuletzt
            // verbundenes Netz, dann die gemerkten nach Prioritaet). Die
            // Zeitlimits je Versuch liegen dort; ein eigenes Gesamtlimit gibt
            // es hier nicht mehr. DONE/FAILED/SKIPPED sind endgueltig: die
            // Schlussanimation laeuft dann vollstaendig durch (siehe
            // ViewBootScreen::setBootState).
            const WifiBootStatus wifi = WifiConnect_BootStatus();
            const bool final_state = (current_boot_state == BOOT_STATE_DONE ||
                                      current_boot_state == BOOT_STATE_FAILED ||
                                      current_boot_state == BOOT_STATE_SKIPPED);
            if (!final_state) {
                switch (wifi.state) {
                    case WifiBootState::Trying:
                        new_state = BOOT_STATE_WIFI;
                        break;
                    case WifiBootState::Connected:
                        new_state = BOOT_STATE_DONE;
                        info = wifi.ssid.c_str();
                        break;
                    case WifiBootState::Failed:
                        new_state = BOOT_STATE_FAILED;
                        info = (wifi.count > 1) ? "Kein gemerktes Netz erreichbar. Starte ohne WLAN..."
                                                : "WLAN braucht zu lange. Starte ohne Verbindung...";
                        break;
                    case WifiBootState::Aborted:
                        new_state = BOOT_STATE_SKIPPED;
                        info = "Starte ohne WLAN...";
                        break;
                    case WifiBootState::Idle:
                        // Keine Startfolge: WLAN aus oder noch kein Netz eingerichtet.
                        new_state = BOOT_STATE_SKIPPED;
                        info = wifiEnabled ? "Kein WLAN eingerichtet. Starte Dashboard..."
                                           : "WLAN ist aus. Starte Dashboard...";
                        break;
                }
            }

            // Bei Zustandswechsel: Gib das Kommando an den Bildschirm!
            if (new_state != current_boot_state) {
                current_boot_state = new_state;
                ViewBootScreen::setBootState(new_state, info);
            }

            // WLAN-Phase: Text und Knoepfe folgen dem laufenden Versuch.
            static uint8_t shown_attempt = 0;
            if (current_boot_state == BOOT_STATE_WIFI && wifi.state == WifiBootState::Trying &&
                wifi.attempt != shown_attempt) {
                shown_attempt = wifi.attempt;
                ViewBootScreen::setWifiAttempt(wifi.ssid.c_str(), wifi.attempt, wifi.count);
            }
        }
        
        // Babyphone-Zustand merken bzw. nach Absturz/Haenger fortsetzen.
        SessionResume_Update();

        static uint32_t fs_start_time = 0;
        if (vidFSMode) {
            if (fs_start_time == 0) fs_start_time = millis();
            if (millis() - fs_start_time > 500 && M5.Touch.getCount() > 0) {
                M5.Display.waitDisplay(); 
                vidFSMode = false;
                fs_start_time = 0;
                ViewBaby_ExitFS(); 
            }
        } else {
            fs_start_time = 0;
        }

        lvgl_port_unlock();
    }
    
    BleLogic_SetDongleReady(dongleIsPhysicallyConnected);

    // ==========================================================
    // PARALLELER BOOT:
    // Diese Updates rennen ungebremst WAEHREND der Boot-Animation
    // im Hintergrund und verbinden WLAN, MQTT und Bluetooth!
    // ==========================================================
    SystemLogic_Update(); 
    DiagRemote_Update();   // Befehle vom PC ueber USB; ohne DIAG_TEST_TOOLS leer
    // Hinweis: WebSetupLogic_Update() wird bereits in SystemLogic_Update()
    // gerufen. Der fruehere Doppelaufruf an dieser Stelle ist entfernt.

    if (M5.Display.getBrightness() == 0) {
        delay(100); 
    } else {
        delay(5);
    }
}