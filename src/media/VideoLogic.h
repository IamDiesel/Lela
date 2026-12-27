#pragma once
#include <lvgl.h>

// ==============================================================================
// VideoLogic - Empfang und Anzeige des Kamerastreams
// ==============================================================================
// Gesteuert ausschliesslich vom BabyService. Empfang (Start/Stop) und Ausgabe
// (SetOutput) sind getrennt: der Stream kann weiterlaufen, waehrend gerade
// niemand ein Bild braucht - dann wird nicht dekodiert, und beim naechsten
// Anzeigen ist das Bild ohne den Verbindungsaufbau der Kamera (~3 s) sofort da.
// ==============================================================================

// Ziel der dekodierten Bilder.
enum class VideoOutput : uint8_t {
    None = 0,    // Verbindung halten, Bilder ungelesen verwerfen (kein Dekodieren)
    BabyView,    // Baby-Ansicht (Fenster oder Vollbild, siehe vidFSMode)
    Pip,         // Video-Overlay auf anderen Bildschirmen (PPA, gedrosselt)
};

// Wie die Bilder von der Kamera geholt werden.
enum class VideoFetchMode : uint8_t {
    Stream = 0,    // ein dauerhafter MJPEG-Strom; jedes Bild samt Fuellbytes der Kamera
    SingleFrame,   // je Bild eine eigene Anfrage, nur bis zum Bildende (VideoFrameFetch.h)
};

void VideoLogic_Init();   // Speicher und Warteschlangen, einmalig beim Boot

// Idempotent: legt die Tasks nur an, wenn keine laufen. Darf in jedem
// Durchlauf gerufen werden (siehe BabyService_Update).
void VideoLogic_Start();

// Fordert das Ende beider Tasks an und kehrt sofort zurueck.
void VideoLogic_Stop();

// true, solange noch ein Netz- oder Decoder-Task existiert.
bool VideoLogic_IsRunning();

// Das Display wurde gedreht. Aufruf unter der LVGL-Sperre.
void VideoLogic_OnDisplayTurned();

void VideoLogic_SetOutput(VideoOutput out);
VideoOutput VideoLogic_GetOutput();

// --- Video-Overlay (VideoOutput::Pip) -----------------------------------------
// Zielrechteck in LVGL-Koordinaten (Querformat). Das Bild wird mit erhaltenem
// Seitenverhaeltnis eingepasst, Raender werden schwarz gefuellt. w/h <= 0 =
// kein Ziel (es wird nichts gezeichnet). Aus der Hauptschleife aufrufen.
void VideoLogic_SetPipRect(int x, int y, int w, int h);

// Hoechstens so viele Bilder je Sekunde werden fuer das Overlay dekodiert.
// Die Kamera sendet weiter in ihrem Takt; ueberzaehlige Bilder werden ohne
// Dekodierung verworfen.
void VideoLogic_SetPipFps(int fps);

// Millisekunden seit dem letzten ins Overlay gezeichneten Bild (UINT32_MAX,
// solange noch keines gezeichnet wurde). Dient der Anzeige "Verbindung ...".
uint32_t VideoLogic_MsSinceLastPipFrame();

// --- Bildabruf (Messaufbau 13.12.2026, Vorgabe Einzelabruf ab 14.12.2026) ----
// Vorgabe nach dem Einschalten: Einzelabruf. Der Wechsel gilt sofort (auch bei
// laufendem Video) und wird nicht gespeichert. Mit einer Kamera-Adresse, die
// der Einzelabruf nicht verarbeiten kann (kein http://), faellt er selbst auf
// den Strom zurueck.
void VideoLogic_SetFetchMode(VideoFetchMode mode);
VideoFetchMode VideoLogic_GetFetchMode();

// Pausiert neue Einzelabrufe fuer durationMs (z.B. waehrend eines
// Aufloesungswechsels der Kamera). Im Strom-Modus ohne Wirkung.
// Thread-sicher (darf aus der Hauptschleife gerufen werden).
void VideoLogic_HoldFetch(uint32_t durationMs);

// --- Testbild (Diagnose) --------------------------------------------------------
// Im Testbild-Betrieb wird das Kamerabild NICHT dekodiert. Angezeigt wird ein
// Platzhalterbild (VideoTestPattern) in der Groesse des Kamerabilds, aus einem
// eigenen Puffer, in dem nie Kamerapixel standen. Anzeigewege, Einblendungen
// und Geometrie sind dieselben wie im Betrieb - gedacht fuer Bildschirmfotos
// der Baby-Ansicht ueber die USB-Fernsteuerung (DiagRemote).
//
// Einschalten geht nur, solange kein Video sichtbar ist (Ausgabe None): so
// kann seit dem Einschalten kein Kamerabild auf dem Schirm gestanden haben.
// Rueckgabe false = abgelehnt (Video sichtbar, oder kein Speicher fuer den
// Puffer: 2,4 MB PSRAM, bis zum Neustart belegt). Ausschalten geht immer.
// Nicht gespeichert; nach dem Einschalten des Geraets ist das Testbild aus.
bool VideoLogic_SetTestPattern(bool on);
bool VideoLogic_GetTestPattern();

// Wie viele Bilder zuletzt hintereinander als Testbild zur Anzeige gegangen
// sind, ohne dass sich Ausgabeweg oder Vollbild geaendert haben. 0, solange
// das Testbild aus ist. Wer ein Bildschirmfoto herausgibt, wartet einige
// Bilder ab: erst dann ist sicher, dass die Bildflaeche das Testbild zeigt.
uint32_t VideoLogic_GetTestPatternFrames();

// --- Kamera-Profile -----------------------------------------------------------
// Signalisiert dem Netzwerk-Task einen Profilwechsel (bricht laufende
// Verbindungen/Wartepausen sofort ab und baut mit dem neuen Profil auf).
void VideoLogic_OnProfileChanged();

// Zuletzt dekodierte Bildgroesse in Pixeln (0x0, falls noch kein Bild oder
// nach VideoLogic_ResetLastFrameSize()). Fuer das Seitenverhaeltnis im PiP.
void VideoLogic_GetLastFrameSize(uint16_t* w, uint16_t* h);
void VideoLogic_ResetLastFrameSize();
