#pragma once
// ==============================================================================
// SdReadCache: Zwischenspeicher fuer einzelne Sektoren der microSD
//
// Wozu: Zum Oeffnen einer Datei liest FAT das Verzeichnis Sektor fuer Sektor durch. Ein Spielordner mit
// rund 900 Bildern belegt dort etwa 180 Sektoren, jedes Oeffnen kostete deshalb rund 40 ms (gemessen).
// Der Zwischenspeicher holt gleich 16 Sektoren am Stueck und behaelt sie; ab dem zweiten Mal kommt das
// Verzeichnis aus dem PSRAM. Lange Lesevorgaenge (Dateiinhalte) gehen weiter direkt zur Karte.
//
// Speicher: belegt nur zwischen begin() und end(), also solange ein Spiel laeuft.
// ==============================================================================

#include <sdmmc_cmd.h>

namespace SdReadCache {

//! Haengt sich zwischen FAT und Karte. Einmal nach jedem Einbinden der Karte.
void install(sdmmc_card_t* card);

//! Speicher belegen und ab jetzt zwischenspeichern / wieder freigeben und direkt lesen.
void begin();
void end();

}  // namespace SdReadCache
