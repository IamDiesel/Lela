#pragma once
// Master-Include fuer alle HA-Widgets

#include "HAWidgetBase.h"
#include "HAVacuumWidget.h"
#include "HASensorWidget.h"
#include "HAMediaWidget.h"
#include "HASelectWidget.h"
#include "HANumberWidget.h"
#include "HACoverWidget.h"
#include "HAClimateWidget.h"
#include "HATextWidget.h"
#include "HAFolderWidget.h"
#include "HAMapWidget.h"

// Welle 1: Geraete & Binaersensoren
#include "HABinarySensorWidget.h"
#include "HAFanWidget.h"
#include "HAHumidifierWidget.h"
#include "HAWaterHeaterWidget.h"
#include "HAValveWidget.h"
#include "HALawnMowerWidget.h"
#include "HASirenWidget.h"
#include "HARemoteWidget.h"
#include "HAUpdateWidget.h"

// Welle 2: Sicherheit, Zeit & Listen
#include "HALockWidget.h"
#include "HAAlarmWidget.h"
#include "HATimerWidget.h"
#include "HADateTimeWidget.h"
#include "HATodoWidget.h"

// Welle 3: Wetter, Kalender & Markdown
#include "HAWeatherWidget.h"
#include "HACalendarWidget.h"
#include "HAMarkdownWidget.h"

// Welle 4: Verlauf, Leistungsfluss & Energie
#include "HAHistoryGraphWidget.h"
#include "HAPowerFlowWidget.h"
#include "HAEnergyWidget.h"

// Touchmaus / Remote-Pad
#include "HARemotePadWidget.h"
