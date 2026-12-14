#pragma once
// ==============================================================================
// JpegEndFinder - findet das Ende eines JPEG, waehrend es noch eintrifft
// ==============================================================================
// Anlass (Projekt-Notiz hometiles_lehren_2026-12-13): Die Kamera-App fuellt
// jedes Bild ihres MJPEG-Stroms auf einen Block fester Groesse auf (81920
// Bytes, bei grossen Bildern 655360). Wer nur das Bild braucht, kann die
// Verbindung am Bildende trennen - dafuer muss das Ende erkannt werden, BEVOR
// der Block vollstaendig da ist. jpegLength() in VideoLogic sucht rueckwaerts
// und braucht deshalb den ganzen Block.
//
// Einfach nach FF D9 zu suchen reicht nicht: dieselbe Bytefolge darf in einem
// Kopfsegment stehen (etwa im Vorschaubild eines APP1-Segments). Der Finder
// laeuft deshalb die Struktur des Bildes ab:
//   SOI, dann Segmente mit Laengenfeld (werden uebersprungen, ohne
//   hineinzusehen), ab SOS die Bilddaten. In den Bilddaten ist FF nur als
//   FF 00 (gestopftes Datenbyte), FF D0..D7 (Neustartmarke) oder FF FF
//   (Fuellbyte) zulaessig; jede andere Folge ist ein Marker - FF D9 das Ende,
//   alles andere ein weiteres Segment (mehrere Scans bei progressiven Bildern).
//
// Der Finder merkt sich, wie weit er ist, und sieht bei jedem Aufruf nur die
// neu dazugekommenen Bytes an. Er prueft NICHT, ob der Decoder das Bild
// verarbeiten kann - das bleibt Aufgabe von JpegHeaderCheck.
//
// Reines C++ ohne Abhaengigkeiten: auf dem PC testbar (siehe
// tools/tests/jpeg_end_finder).
// ==============================================================================

#include <stddef.h>
#include <stdint.h>

// Rueckgabe von JpegEndFinder_Scan, wenn die Daten kein JPEG sind oder seine
// Struktur verletzen.
static const size_t JPEG_END_INVALID = (size_t)-1;

struct JpegEndFinder {
    size_t  pos   = 0;   // naechstes noch nicht ausgewertetes Byte
    uint8_t state = 0;   // Abschnitt des Bildes (intern, siehe JpegEndFinder.cpp)
};

// Vor jedem neuen Bild aufrufen.
void JpegEndFinder_Reset(JpegEndFinder* finder);

// data[0..filled) ist alles, was bisher vom Bild da ist, beginnend mit seinem
// ersten Byte. Zwischen den Aufrufen darf filled nur wachsen; bereits
// uebergebene Bytes muessen unveraendert an ihrer Stelle bleiben.
//
// Rueckgabe: Laenge des Bildes einschliesslich Endmarke (> 0), 0 solange das
// Ende noch nicht da ist, JPEG_END_INVALID bei verletzter Struktur. Nach einem
// Ergebnis liefert jeder weitere Aufruf dasselbe.
size_t JpegEndFinder_Scan(JpegEndFinder* finder, const uint8_t* data, size_t filled);
