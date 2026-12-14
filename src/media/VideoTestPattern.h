#pragma once
// ==============================================================================
// VideoTestPattern - Testbild anstelle des Kamerabilds
// ==============================================================================
// Malt ein neutrales Platzhalterbild (durchgestrichene Kamera auf dunklem
// Grund) in einen Bildpuffer. VideoLogic zeigt es im Testbild-Betrieb ANSTELLE
// des Kamerabilds, das dann gar nicht dekodiert wird: Die Anzeigekette
// (Fenster, Vollbild, Overlay, Einblendungen) laeuft wie im Betrieb, nur ist
// vom Kinderzimmer nichts zu sehen. So lassen sich Bildschirmfotos der
// Baby-Ansicht machen, ohne dass ein Kamerabild das Geraet verlaesst.
//
// Das Bild besteht nur aus Grautoenen. Bei RGB565 sind die fuer Rot und Blau
// gleich, eine vertauschte Farbreihenfolge (RGB/BGR) aendert also nichts. Die
// BYTE-Reihenfolge dagegen schon: der Weg ueber den PPA (Vollbild, Overlay)
// vertauscht beim Lesen die beiden Bytes jedes Pixels, der Weg ueber LVGL
// (Fenster) nicht. Ein Grau in der falschen Reihenfolge erscheint gruen - am
// Geraet so gesehen (14.12.2026). Deshalb `swapBytes`.
//
// Reines C++ ohne Abhaengigkeiten: auf dem PC testbar (siehe
// tools/tests/video_test_pattern).
// ==============================================================================

#include <stdint.h>

// Fuellt pixels[0 .. width*height) (RGB565, zeilenweise) mit dem Testbild.
// swapBytes: die beiden Bytes jedes Pixels vertauscht ablegen (fuer den
// Anzeigeweg ueber den PPA). Tut nichts, wenn pixels fehlt oder eine Kante 0 ist.
void VideoTestPattern_Fill(uint16_t* pixels, uint16_t width, uint16_t height, bool swapBytes);

// Wie VideoTestPattern_Fill, malt aber nur die Zeilen firstRow bis
// firstRow + rowCount - 1 (auf das Bild begrenzt); alle anderen bleiben
// unberuehrt. Damit laesst sich ein Streifen wiederherstellen, in den etwas
// hineingezeichnet wurde (Einblendung im Vollbild), ohne das ganze Bild neu zu
// fuellen - das dauert bei 1280x720 ueber 150 ms Rechenzeit.
void VideoTestPattern_FillRows(uint16_t* pixels, uint16_t width, uint16_t height, bool swapBytes,
                               uint16_t firstRow, uint16_t rowCount);
