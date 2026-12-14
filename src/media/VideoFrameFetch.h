#pragma once
// ==============================================================================
// VideoFrameFetch - holt genau ein Bild aus dem MJPEG-Strom der Kamera
// ==============================================================================
// Anlass (Projekt-Notiz hometiles_lehren_2026-12-13): Die Kamera-App fuellt
// jedes Bild ihres Stroms auf 81920 Bytes auf (grosse Bilder: 655360), ein
// JPEG wiegt aber nur einen Bruchteil davon. Beim Lesen des Stroms gehen die
// Fuellbytes mit ueber die Funkstrecke - bei einem TCP-Fenster von 5760 Bytes
// ohne Skalierung (CONFIG_LWIP_TCP_WND_DEFAULT, zur Laufzeit nicht aenderbar)
// kostet das die meiste Zeit je Bild.
//
// Der Einzelabruf umgeht das: je Bild eine eigene Verbindung, lesen bis zur
// Endmarke des JPEG (JpegEndFinder), trennen. Die Fuellbytes bleiben bei der
// Kamera. Vorbild: `babycam_fetch` im HomeTiles-Zweig fuer das Waveshare
// 1.85C (ESP32-S3), dort 8 statt 1,5 Bilder je Sekunde.
//
// Zum Trennen: lwIP schickt der Gegenstelle ein RST, wenn beim Schliessen noch
// ungelesene Daten anliegen oder danach noch welche eintreffen; ein eigenes
// SO_LINGER gibt es in diesem Framework nicht (CONFIG_LWIP_SO_LINGER aus). Ob
// die Kamera damit wirklich aufhoert zu senden, zeigt receivedBytes.
//
// Stand 13.12.2026: Messaufbau. Umschaltbar ueber VideoLogic_SetFetchMode
// (Einstellungen > System > Testwerkzeuge), Vorgabe bleibt der Strom.
// ==============================================================================

#include <stddef.h>
#include <stdint.h>

#include "HttpUrl.h"

enum class VideoFetchStatus : uint8_t {
    Ok,
    Aborted,         // *running wurde false
    ConnectFailed,   // keine Verbindung oder Anfrage nicht absetzbar
    BadResponse,     // keine HTTP-Antwort 200 oder kein Bild hinter den Kopfzeilen
    BadJpeg,         // Bilddaten verletzen die JPEG-Struktur
    TooLarge,        // Bild passt nicht in den Puffer
    Timeout,         // Frist abgelaufen
    Closed,          // Gegenstelle hat vor dem Bildende getrennt
};

struct VideoFetchResult {
    size_t   jpegBytes     = 0;   // Laenge des Bildes am Anfang des Puffers
    size_t   receivedBytes = 0;   // alles, was fuer dieses Bild vom Socket kam
    uint32_t waitUs        = 0;   // Verbinden, Anfrage, Warten aufs erste Bildbyte
    uint32_t recvUs        = 0;   // erstes Bildbyte bis Endmarke
    int      httpStatus    = 0;   // Statuscode der Kamera, 0 = keine HTTP-Antwort
};

// Holt ein Bild von target (Pfad des MJPEG-Stroms oder Snapshot-URL) nach dst[0..capacity).
// uuid: optionale Kennung fuer die BabyCam-App (nullptr/leer = keine BabyCam-Header).
// authUser/authPass: optionale Basic-Auth-Daten (nullptr = aus target.user/pass).
// timeoutMs: Frist fuer den ganzen Abruf. running: optionaler Abbruchwunsch
// (nullptr = keiner). result wird immer gefuellt.
//
// Blockiert den aufrufenden Task; nicht aus der Hauptschleife rufen.
VideoFetchStatus VideoFrameFetch_Get(const HttpUrlParts& target, const char* uuid,
                                     uint8_t* dst, size_t capacity, uint32_t timeoutMs,
                                     const volatile bool* running, VideoFetchResult* result,
                                     const char* authUser = nullptr,
                                     const char* authPass = nullptr);

// Kurzer Klartext fuer Logzeilen.
const char* VideoFrameFetch_StatusText(VideoFetchStatus status);
