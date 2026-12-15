#pragma GCC optimize ("O3") 
#include "SystemLogic.h"
#include "SharedData.h"
#include "VideoLogic.h"      
#include "MqttLogic.h"       
#include "WebSetupLogic.h"   
#include "BleLogic.h"        
#include <WiFi.h>
#include <esp_wifi.h> 
#include "secrets.h"         
#include "GuiManager.h"      
#include <M5Unified.h>
#include "HaWebsocketLogic.h" 
#include "HaConfigLogic.h"

#include "ViewDashboard.h"
#include "ViewBaby.h"
#include "ViewCatMat.h"
#include "ViewHomeAssistant.h" 
#include "ViewSettings.h"      
#include "UiTheme.h"
#include "BabyCamApi.h"
#include "BabyService.h"
#include "ViewPopups.h"
#include "ViewVideoPip.h"
#include "HeapMonitor.h"
#include "TlsMemory.h"
#include "MapTileService.h"
#include "WifiConnect.h"
#include "Tab5Keyboard.h"
#include "LelaRemoteClient.h"
#include "RemoteBgService.h"
#include "SlimprotoClient.h"

#include <time.h> 

void SystemLogic_Init() {
    // Vor jeder TLS-Verbindung: mbedTLS-Speicher ins PSRAM (siehe TlsMemory.h).
    TlsMemory_UsePsram();

    Audio_Init(); 
    VideoLogic_Init(); 
    BabyCamApi_Init();
    BabyService_Init();
    MapTileService_Init();
    Tab5Keyboard_Init();
    LelaRemote_Init();
    RemoteBg_Init();
    Slimproto_Init();
    
    MqttLogic_Init(); 
    WebSetupLogic_Init(); 
    
    // Alle Einstellungen laedt Data_Init() (SharedData.cpp). Hier stand
    // frueher ein zweiter Ladeblock, der u. a. camEntity mit einem anderen
    // Rueckfallwert ueberschrieb. Die MQTT-Babyphone-Topics haben keine
    // Eingabe und kommen aus secrets.h (Vorbelegung in SharedData.cpp).
    if (wifiSsid == "") { pendingWebSetupMode = 1; } 
}

void SystemLogic_Update() {
    // Babyphone: Video, Audio und Kamerasitzung haengen nicht mehr am
    // Bildschirm, sondern am Modus des BabyService. Frueher stoppte das
    // Verlassen der Baby-Ansicht hier beides.
    BabyService_Update();

    WebSetupLogic_Update(); 

    // V-05: Kameradaten aus dem Hintergrundtask uebernehmen. Bewusst hier, im
    // selben Kontext, aus dem die Oberflaeche sie liest.
    BabyCamApi_Update();
    LelaRemote_Update();

    // Web-Setup: Im eigenen Setup-WLAN (Modus 1) arbeitet der Funk als
    // Zugangspunkt - dann ruht nur die WLAN-Steuerung des Heimnetzes (An/Aus,
    // Anmeldung, Zeitabgleich). Alles andere laeuft weiter: Bluetooth,
    // Alarmauswertung und -toene, Anzeige. Frueher endete die Schleife hier
    // fuer die ganze Setup-Dauer, auch im Heimnetz-Modus, in dem das WLAN
    // unberuehrt bleibt.
    const bool setupAp = (webSetupMode == 1 || pendingWebSetupMode == 1);
    if (!setupAp) {
        if (!wifiEnabled && wifiStarted) {
            WiFi.disconnect(true, false);
            WifiConnect_Reset();
            wifiStarted = false;
            timeSynced = false;
        }
    
        if (wifiEnabled && !wifiStarted && !isTrackerMode) { 
            WifiConnect_Begin(wifiSsid, wifiPass); 
            WiFi.setTxPower(WIFI_POWER_19_5dBm); 
            esp_wifi_set_ps(WIFI_PS_NONE);
            wifiStarted = true; 
        }

        // Erste WLAN-Verbindung protokollieren (Dauer, Kanal, Feldstaerke).
        WifiConnect_Update();

        static bool ntpConfigured = false;
        if (WiFi.status() == WL_CONNECTED && !ntpConfigured) {
            configTzTime("CET-1CEST,M3.5.0/2,M10.5.0/3", "pool.ntp.org", "time.google.com");
            ntpConfigured = true;
            timeSynced = true; 
        } else if (WiFi.status() != WL_CONNECTED) {
            ntpConfigured = false;
            timeSynced = false;
        }
    }   // !setupAp

    // Kartenkacheln: derzeit nur der Messlauf (MAP_PROFILE). Vor BleLogic, das
    // die Schleife waehrend eines BLE-Einrichtungsscans vorzeitig beendet.
    MapTileService_Update();

    if (BleLogic_Update()) return;
    MqttLogic_Update(); 
    
    static uint32_t lastMathUpdate = 0;
    if (millis() - lastMathUpdate > 100) { 
        lastMathUpdate = millis();
        
        if (matEnabled && connected) {
            currentPressure = rawPressure - taraOffset;
            if (currentPressure > intervalMaxPressure) intervalMaxPressure = currentPressure;
            
            pressWindow[pWinIdx] = currentPressure; 
            pWinIdx = (pWinIdx + 1) % WINDOW_SIZE;
            if (pWinCount < WINDOW_SIZE) pWinCount++;
            
            if (pWinCount > 0) {
                int32_t sum = 0; 
                for (int i = 0; i < pWinCount; i++) sum += pressWindow[i];
                currentAvg = sum / pWinCount;
                
                if (isArmed && !alarmActive && !disconnectAlarmActive && millis() > cooldownUntil) {
                    if (pWinCount >= WINDOW_SIZE && abs(currentPressure - currentAvg) > thresholdVal) { 
                        alarmActive = true; 
                        catAlarmAcked = false; 
                        wakeDisplay(); 
                        gui.switchScreen(SCREEN_CATMAT, LV_SCR_LOAD_ANIM_NONE); 
                    }
                }
            }
        }
    }
    
    // Alarmtoene. Ob ein Alarm toent, entscheidet allein seine Quittierung;
    // die Lautstaerke (inkl. Mixer-Stumm) wendet der Ton-Task an. Frueher
    // stand hier muteAlarm vor allem - ein quittierter Katzenalarm brachte
    // damit auch einen gleichzeitigen Baby-Alarm zum Schweigen.
    if (!isTrackerMode) { 
        static uint32_t lastBeep = 0; 
        const bool catSounding  = alarmActive           && !catAlarmAcked;
        const bool discSounding = disconnectAlarmActive && !catAlarmAcked;
        const bool babySounding = babyAlarmActive       && !babyAlarmAcked;
        if (catSounding) { 
            if (millis() - lastBeep > 2500) { playCatAlarmI2S(); lastBeep = millis(); } 
        } else if (discSounding) { 
            if (millis() - lastBeep > 3000) { playToneI2S(440, 200, false); playToneI2S(349, 200, false); playToneI2S(261, 500, false); lastBeep = millis(); } 
        } else if (babySounding) {
            if (millis() - lastBeep > 2500) { playBabyAlarmI2S(); lastBeep = millis(); }
        }
    }

    // --- T-Dongle Alarm Synchronisierung ---
    static bool lastDongleAlarmSent = false;
    bool shouldDongleAlarm = false;

    if (dongleAlarmEnabled && alarmActive && !catAlarmAcked) {
        shouldDongleAlarm = true;
    }

    if (shouldDongleAlarm != lastDongleAlarmSent) {
        lastDongleAlarmSent = shouldDongleAlarm;
        if (shouldDongleAlarm) {
            BleLogic_SendAlarmOn();
        } else {
            BleLogic_SendAlarmOff();
        }
    }
    // --------------------------------------------

    // --- NEU: T-Dongle Helligkeit Synchronisierung ---
    static int lastDongleBrightness = -1;
    if (brightnessPercent != lastDongleBrightness) {
        lastDongleBrightness = brightnessPercent;
        BleLogic_SetBrightness(brightnessPercent);
    }
    // -------------------------------------------------
    
    static uint32_t lastBatRead = 0; 
    if (millis() - lastBatRead > 5000) { 
        int batLevel = M5.Power.getBatteryLevel();
        if (batLevel >= 0 && batLevel <= 100) {
            batteryPercent = batLevel; 
        }
        
        static int highest_bat_while_charging = 0;
        static bool force_not_charging = false;
        bool raw_charging = M5.Power.isCharging();

        if (raw_charging) {
            if (highest_bat_while_charging == 0) {
                highest_bat_while_charging = batteryPercent;
            }

            if (batteryPercent > highest_bat_while_charging) {
                highest_bat_while_charging = batteryPercent;
                force_not_charging = false; 
            } 
            else if (batteryPercent < highest_bat_while_charging) {
                force_not_charging = true;
            }

            isBatteryCharging = force_not_charging ? false : true;
        } else {
            force_not_charging = false;
            highest_bat_while_charging = 0;
            isBatteryCharging = false;
        }

        lastBatRead = millis(); 
    }
    
    static uint32_t lastHistoryUpdate = 0; 
    if (millis() - lastHistoryUpdate >= 1000) { 
        lastHistoryUpdate = millis(); 
        int32_t valToPush = -32000; 
        if (isTrackerMode) { valToPush = (millis() - lastCatSeenTime < 5000) ? catRssi : -32000; } 
        else { 
            switch(currentGraphMode) { 
                case GRAPH_MODE_PRESSURE: if (connected) { valToPush = (intervalMaxPressure != -32000) ? intervalMaxPressure : currentPressure; intervalMaxPressure = -32000; } break; 
                case GRAPH_MODE_BLE_RSSI: valToPush = connected ? matRssi : -32000; break; 
                case GRAPH_MODE_WLAN_RSSI: valToPush = (WiFi.status() == WL_CONNECTED) ? WiFi.RSSI() : -32000; break; 
                case GRAPH_MODE_BLE_INTERVAL: valToPush = connected ? (int32_t)avgInterval : -32000; break; 
                case GRAPH_MODE_KIPPY_RSSI: valToPush = (millis() - lastCatSeenTime < 5000) ? catRssi : -32000; break; 
            } 
        } 
        pressureHistory[historyIdx] = valToPush; historyIdx = (historyIdx + 1) % HISTORY_SIZE; if (historyCount < HISTORY_SIZE) historyCount++; requestChartUpdate = true; 
    }

    // Bildschirm erst hier lesen: ein Alarm weiter oben kann ihn in diesem
    // Durchlauf gewechselt haben, und die Aktualisierung gehoert zur neuen
    // Ansicht.
    // Farbschema "Automatisch": schaltet um 7 und 20 Uhr um (baut ggf. die
    // offene Ansicht neu auf) - vor deren update().
    UiTheme::update();

    const ScreenID currentScreen = gui.getCurrentScreen();
    if (currentScreen == SCREEN_DASHBOARD) {
        ViewDashboard::update();
    } else if (currentScreen == SCREEN_BABY) {
        ViewBaby::update();
    } else if (currentScreen == SCREEN_CATMAT) {
        ViewCatMat::update();
    } else if (currentScreen == SCREEN_HA) {
        ViewHomeAssistant::update(); 
    } else if (currentScreen == SCREEN_SETTINGS) {
        ViewSettings::update();      
    }

    // Alarm-Popups liegen auf der obersten Ebene und gelten fuer jede Ansicht.
    ViewPopups::update();

    // Das Video-Overlay danach: es blendet sich aus, sobald ein Popup steht.
    ViewVideoPip::update();

    // Diagnose des internen RAMs (siehe HeapMonitor.h) - auf jedem Bildschirm,
    // mit Bildschirm und Babyphone-Zustand als Anlass. Frueher nur in der
    // HA-Ansicht, damit liessen sich die Betriebszustaende nicht vergleichen.
    {
        static const char* const SCREEN_NAMES[] = { "Dashboard", "CatMat", "Baby", "HA", "Einstellungen" };
        const int idx = (int)currentScreen;
        char ctx[72];
        snprintf(ctx, sizeof(ctx), "%s | %s",
                 (idx >= 0 && idx < 5) ? SCREEN_NAMES[idx] : "Start",
                 BabyService_Describe());
#if HEAP_PROFILE
        HeapMonitor_Update(10000, ctx);
#else
        HeapMonitor_Update(60000, ctx);
#endif
    }
}