#include "GuiManager.h"
#include "ViewDashboard.h"
#include "ViewCatMat.h"
#include "ViewBaby.h"
#include "ViewSettings.h"
#include "ViewQuickSettings.h"
#include "ViewBootScreen.h"
#include "ViewPower.h"
#include "ViewPopups.h"
#include "ViewVideoPip.h"
#include "LVGL_Driver.h" 
#include "SharedData.h" 
#include <WiFi.h>       
#include <M5Unified.h>
#include "ViewHomeAssistant.h" 
#include "../game/ViewLolaGame.h"
#include "../game/ViewGameLauncher.h"
#include "../game/ViewLuaGame.h"
#include "RemoteBgService.h"
#include "HAWidgets.h"
#include "HaWebsocketLogic.h"
#include "HaConfigLogic.h"

GuiManager gui;

// --- NEU: Der Fire-and-Forget Boot-Task ---
static void configPreloadTask(void* parameter) {
    // Initialisiert LittleFS und laedt ha_config.json direkt in den PSRAM.
    // Läuft im Hintergrund, blockiert nicht die UI.
    HaConfigLogic::Init();

    // Letzte bekannte HA-Zustaende: die HA-App zeichnet damit sofort richtig
    // statt erst grau und dann ein zweites Mal (siehe HaEntityCache.h).
    HaEntityCache::LoadSnapshot();
    
    // Task ist fertig und beendet sich selbst (gibt seinen Arbeitsspeicher wieder frei)
    vTaskDelete(NULL);
}

void GuiManager::init() {
    currentScreen = (ScreenID)99; 
    
    // --- NEU: Task auf Core 0 (Netzwerk-Kern) abfeuern ---
    // Stacksize 8192 reicht locker, Prio 1 ist niedrig genug, um nichts zu stören.
    xTaskCreatePinnedToCore(configPreloadTask, "Preload_HA_Config", 8192, NULL, 1, NULL, 0);

    ViewPower::init();          // Timer fuer Display-Wakeup bei Alarmen
    ViewVideoPip::init();       // Video-Overlay auf der obersten Ebene (anfangs verborgen)
    ViewPopups::init();         // Alarm-Popups danach - sie liegen ueber dem Overlay
    ViewBootScreen::show();     // Vektorgrafiken und Ladesequenz
}

ScreenID GuiManager::getCurrentScreen() const { 
    return currentScreen; 
}

void GuiManager::switchScreen(ScreenID newScreen, lv_scr_load_anim_t anim_type) {
    if (currentScreen == newScreen) {
        return;
    }

    // Unter der LVGL-Sperre: der Wechsel loescht den alten Bildschirm, waehrend
    // der Video-Decoder-Task (eigene Task, ebenfalls unter dieser Sperre) noch
    // in dessen Bildobjekt schreiben koennte. Aufrufe aus LVGL-Callbacks halten
    // die Sperre bereits; sie ist rekursiv.
    if (!lvgl_port_lock(portMAX_DELAY)) {
        return;
    }

    // Das Vollbild gehoert zur Baby-Ansicht. Wird sie verlassen, ohne den
    // Vollbildmodus zu beenden (z.B. durch einen Alarm), bliebe vidFSMode
    // gesetzt: die Hauptschleife ruft dann kein lv_timer_handler() mehr auf,
    // und die neue Ansicht waere eingefroren.
    if (currentScreen == SCREEN_BABY) {
        vidFSMode = false;
    }

    if (newScreen == SCREEN_HA) {
        HaWebsocketLogic_Start();
    } else if (currentScreen == SCREEN_HA && newScreen != SCREEN_HA) {
        ViewHomeAssistant::clearWidgets();
        HaWebsocketLogic_Stop(); 
    }
    if (currentScreen == SCREEN_LOLA_GAME && newScreen != SCREEN_LOLA_GAME) {
        ViewLolaGame::onExit();
        RemoteBg_AttachKeyboard();
    }
    if (currentScreen == SCREEN_LUA_GAME && newScreen != SCREEN_LUA_GAME) {
        ViewLuaGame::onExit();
        RemoteBg_AttachKeyboard();
    }
    if (currentScreen == SCREEN_GAME_LAUNCHER && newScreen != SCREEN_GAME_LAUNCHER) {
        ViewGameLauncher::onExit();
    }

    ViewQuickSettings::hide();
    
    if (HAWidget::editModeActive) {
        HAWidget::editModeActive = false;
        ViewHomeAssistant::pendingHaReload = true; 
    }

    lv_obj_t* nextScr = nullptr;
    switch(newScreen) {
        case SCREEN_DASHBOARD: 
            nextScr = ViewDashboard::build(); 
            break;
        case SCREEN_CATMAT:    
            nextScr = ViewCatMat::build(); 
            break;
        case SCREEN_BABY:      
            nextScr = ViewBaby::build(); 
            break;
        case SCREEN_SETTINGS:  
            nextScr = ViewSettings::build(); 
            break;
        case SCREEN_HA:        
            nextScr = ViewHomeAssistant::build(); 
            break;
        case SCREEN_LOLA_GAME:
            nextScr = ViewLolaGame::build();
            break;
        case SCREEN_GAME_LAUNCHER:
            nextScr = ViewGameLauncher::build();
            break;
        case SCREEN_LUA_GAME:
            nextScr = ViewLuaGame::build();
            break;
    }
    
    if (nextScr != nullptr) {
        lv_scr_load_anim(nextScr, anim_type, 0, 0, true);
        currentScreen = newScreen;
    }

    lvgl_port_unlock();
}

void GuiManager::reloadCurrentScreen() {
    // Nur Ansichten, die das Farbschema schon nutzen und sich ohne
    // Nebenwirkungen neu aufbauen lassen (Katzenmatte: reine Anzeige globaler
    // Werte). HA (Verbindung, Widgets) und Baby (Sichtbarkeit fuer den
    // BabyService, laufender Stream) uebernehmen ein neues Schema beim
    // naechsten Betreten.
    if (currentScreen != SCREEN_SETTINGS && currentScreen != SCREEN_DASHBOARD &&
        currentScreen != SCREEN_CATMAT) return;
    if (!lvgl_port_lock(portMAX_DELAY)) return;
    ViewQuickSettings::hide();   // liegt auf der System-Ebene, haette alte Farben
    lv_obj_t* nextScr = nullptr;
    switch (currentScreen) {
        case SCREEN_SETTINGS:  nextScr = ViewSettings::build();  break;
        case SCREEN_DASHBOARD: nextScr = ViewDashboard::build(); break;
        default:               nextScr = ViewCatMat::build();    break;
    }
    if (nextScr != nullptr) lv_scr_load_anim(nextScr, LV_SCR_LOAD_ANIM_NONE, 0, 0, true);
    lvgl_port_unlock();
}

void GuiManager::gestureEventWrapper(lv_event_t * e) { 
    GuiManager * manager = (GuiManager *)lv_event_get_user_data(e); 
    manager->handleGesture(e); 
}

void GuiManager::handleGesture(lv_event_t * e) {
    if (vidFSMode) {
        return;
    }
    
    if (currentScreen == SCREEN_HA && HAWidget::editModeActive) {
        return; 
    }
    
    lv_dir_t dir = lv_indev_get_gesture_dir(lv_indev_get_act());
    
    if (ViewQuickSettings::isActive() && dir == LV_DIR_TOP) { 
        ViewQuickSettings::hide(); 
        return; 
    }
    
    if (!ViewQuickSettings::isActive()) {
        if (currentScreen == SCREEN_DASHBOARD) {
            if (dir == LV_DIR_LEFT) {
                switchScreen(SCREEN_CATMAT, LV_SCR_LOAD_ANIM_NONE);
            }
            if (dir == LV_DIR_RIGHT) {
                switchScreen(SCREEN_BABY, LV_SCR_LOAD_ANIM_NONE);
            }
            if (dir == LV_DIR_TOP) {
                switchScreen(SCREEN_SETTINGS, LV_SCR_LOAD_ANIM_NONE);
            }
            if (dir == LV_DIR_BOTTOM) {
                ViewQuickSettings::toggle(this);
            }
        } 
        else if (currentScreen == SCREEN_CATMAT) { 
            if (dir == LV_DIR_RIGHT) {
                switchScreen(SCREEN_DASHBOARD, LV_SCR_LOAD_ANIM_NONE); 
            }
            if (dir == LV_DIR_BOTTOM) {
                ViewQuickSettings::toggle(this); 
            }
        }
        else if (currentScreen == SCREEN_BABY) { 
            if (dir == LV_DIR_LEFT) {
                switchScreen(SCREEN_DASHBOARD, LV_SCR_LOAD_ANIM_NONE); 
            }
            if (dir == LV_DIR_BOTTOM) {
                ViewQuickSettings::toggle(this); 
            }
        }
        else if (currentScreen == SCREEN_SETTINGS) { 
            if (dir == LV_DIR_RIGHT || dir == LV_DIR_LEFT) {
                // Ueber die Ansicht: sie fragt bei ungespeicherten Aenderungen nach.
                ViewSettings::requestLeave();
            }
        }
        else if (currentScreen == SCREEN_HA) { 
            if (dir == LV_DIR_RIGHT || dir == LV_DIR_LEFT) {
                switchScreen(SCREEN_DASHBOARD, LV_SCR_LOAD_ANIM_NONE); 
            }
            if (dir == LV_DIR_BOTTOM) {
                ViewQuickSettings::toggle(this); 
            }
        }
    }
}