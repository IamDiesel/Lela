#pragma once
// ==============================================================================
// DiagRemote - Fernsteuerung ueber USB fuer Diagnose und Messungen
// ==============================================================================
// Nimmt Befehlszeilen ueber dieselbe USB-Verbindung an, ueber die auch das Log
// laeuft, und antwortet mit Zeilen, die mit "@lela " beginnen - so lassen sie
// sich am PC vom Log trennen (tools/diag/lela_remote.py).
//
// Wozu: Ein angeschlossener PC kann Zustand und Bildschirmfotos selbst abholen,
// Ansichten wechseln, tippen und wischen, ohne dass jemand das Geraet bedient - und ohne
// dauerhaft offenen Webserver (der zeigt auch WLAN- und MQTT-Passwort). Wer an
// den USB-Anschluss kommt, kann ohnehin neue Firmware aufspielen.
//
// Befehle (Format und Bilddaten: DiagRemoteCodec.h):
//   lela ping              -> @lela pong
//   lela status            -> @lela status up=... wlan=... rssi=... heap=... screen=... video=...
//                             crashes=... reset=<Grund des letzten Starts, bis zum Zeilenende>
//   lela screen <name>     -> Ansicht wechseln: dashboard, catmat, baby, ha, settings
//   lela shot              -> Bildschirmfoto: "@lela shot begin ...", je Bildzeile
//                             "@lela d <base64>", dann "@lela shot end ..."
//                             oder "@lela shot refused <grund>"
//   lela tap <x> <y>       -> tippen; "@lela touch done", sobald LVGL das Abheben
//                             gesehen hat (der Klick ist dann ausgefuehrt)
//   lela swipe <x1> <y1> <x2> <y2>
//                          -> wischen, Antwort wie bei tap. Abgelehnt mit
//                             "@lela touch refused busy | range | ha-screen";
//                             "@lela touch timeout", wenn LVGL den Touchscreen
//                             nicht abfragt (Vollbild-Video); "@lela touch aborted",
//                             wenn eine begonnene Geste nach 30 s nicht fertig ist
//   lela pattern on|off    -> Testbild statt Kamerabild (VideoLogic); "on" nur
//                             ohne sichtbares Video, sonst "pattern refused video-visible"
//
// Privatsphaere: Solange ein Kamerabild zu sehen ist (Babyphone-Video oder
// die Kamera des Tab5), wird kein Bildschirmfoto herausgegeben - dieselbe
// Regel wie beim Video-Overlay im Bildschirmfoto-Modus. Fuer Fotos der
// Baby-Ansicht gibt es das Testbild: damit ersetzt das Geraet jedes Kamerabild
// vor der Anzeige, das Foto zeigt die Oberflaeche mit Platzhalter.
//
// Sicherungen der kuenstlichen Beruehrung (DiagTouch):
//  * Push-to-Talk startet damit nie (ViewBaby) - die Fernsteuerung spricht
//    nicht ins Kinderzimmer.
//  * Auf der Home-Assistant-Ansicht wird sie abgelehnt - dort schaltet ein
//    Tipper echte Geraete.
//
// Nur mit DIAG_TEST_TOOLS (DebugFlags.h); sonst ist DiagRemote_Update() leer.
// ==============================================================================

// In jedem Durchlauf der Hauptschleife rufen, ausserhalb der LVGL-Sperre.
// Verarbeitet hoechstens eine Befehlszeile und einen Teil eines laufenden
// Bildschirmfotos je Aufruf.
void DiagRemote_Update();
bool DiagRemote_IsImuCapturing();
bool DiagRemote_IsShotActive();
