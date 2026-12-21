# LeLa OS: Fehleranalysen und Schutzmechanismen

[Zurück zum README](../README.md) · [Funktionen im Detail](FEATURES.de.md) · [Build und Einrichtung](BUILD_AND_SETUP.de.md)

Dieses Dokument sammelt die Untersuchungen zu Hängern, Abstürzen und Hardware-Eigenheiten des M5Stack Tab5 (ESP32-P4) und die daraus entstandenen Schutzmechanismen. Die Abschnittsnummern stammen aus dem früheren README.

## Diagnose und Schutz im Betrieb

* **Absturz-Diagnose (`CrashDiag`):** Unterscheidet Kalt- und Warmstart, zählt Abstürze seit dem letzten Stromlos-Machen und legt einen Bericht auf MQTT (`lela/diag/boot`) ab. Bleibt nach einem Warmstart ohne Stromlos-Phase der Ton evtl. stumm, zeigt die Kopfleiste einen Hinweis (siehe 1.9).
* **Kaltstart nach Absturz (`ColdRestart`):** Schaltet nach einem Absturz und beim Neustart über die Einstellungen kurz stromlos (ca. 3 s), damit der Lautsprecher nicht stumm bleibt – siehe [1.9 Audio-Fix](#19-audio-fix-stummer-lautsprecher-nach-warmstart).
* **Wächter gegen Einfrieren (`HangGuard`):** Der Task-Watchdog des Systems überwacht nur den Leerlauf von Kern 0; Oberfläche und Video-Decoder laufen auf Kern 1 – ein dort ewig wartender oder rechnender Task friert das Gerät ohne Neustart ein (Befund 15.11.2026: Babycam-Bild steht, Touch tot, Ton läuft weiter). Ein Wächter-Task auf Kern 0 prüft jede Sekunde: gemeldete Tätigkeit des Video-Decoders länger als 3 s (JPEG-Decoder, LVGL-Sperre, PPA …), LVGL-Sperre für die laufende Hauptschleife länger als 8 s nicht zu bekommen, Hauptschleife länger als 60 s ohne Lebenszeichen. Dann Kurzbericht ins NVS (Ursache, Task „wartet“/„rechnet“, Halter der Sperre, Bildrate, JPEG-Fehler, DMA2D-Rettungen) und gezielter Abbruch → Coredump und Neustart mit kurzer Stromlos-Phase. Bericht unter Einstellungen › System › Diagnose › „Letzter Hänger“. Abschaltbar über `HANG_GUARD` in `DebugFlags.h`. Das Alter der Zeitmarken anderer Tasks wird über `ageMs()` bestimmt (erst die Marke lesen, dann die Uhr): In der ersten Fassung war es umgekehrt, eine zwischenzeitlich erneuerte Marke ließ die vorzeichenlose Differenz unter null laufen – Fehlalarm am 16.11.2026 bei gesundem Gerät („Hauptschleife seit 4294967 s still“).
* **PPA-Aufträge ohne winzige Rest-Kachel (`PpaGeometry`):** Befund 15.11.2026: Im Vollbild blieb ein Skalier-Auftrag an den PPA hängen – der Treiber wartet darauf ohne Zeitlimit, der Decoder-Task hält dabei die LVGL-Sperre (Bild steht, Touch tot, Ton läuft; im Log verbindet sich der Netz-Task im 2,5-s-Takt neu). Aufgetreten bei 800x450 (Faktor 25/16), nie bei 1280x720. Espressif beschreibt einen passenden Hardwarefehler („SRM operations may get stuck on DMA“, umgangen ab IDF 5.5.3; hier IDF 5.4.2): eine letzte Kachel am Bildrand, die kleiner ist als der DMA-Zwischenpuffer (1536 Bit). 800x450 ergibt 34×3 Pixel = 1632 Bit – als einzige der üblichen Kameraauflösungen in diesem Bereich; dass es derselbe Fehler ist, ist damit plausibel, aber nicht bewiesen. `PpaGeometry` rechnet Ausschnitt, Faktor (1/16-Schritte) und Zielgröße für Vollbild und Overlay und hält Abstand (Rest-Kachel ≥ 6144 Bit): zuerst die Höhe auf ein Vielfaches von 16 kürzen (450 → 448 Zeilen), dann die Breite, zuletzt den Faktor um höchstens 2/16. Nebenbei sitzt das Vollbild jetzt mittig (die Zielgröße wird mit dem Faktor gerechnet, den der PPA wirklich benutzt). Jede neue Geometrie steht im Log (`[Video] PPA Vollbild: …`), der letzte Auftrag im HangGuard-Bericht. Zum Nachstellen abschaltbar über `VIDEO_PPA_SAFE_FIT` in `DebugFlags.h`; PC-Test unter `tools/tests/ppa_geometry`. Zugleich behoben: Der Netz-Task las ein Bild ohne freien Eingabepuffer nicht vom Socket und verlor damit den Takt im Datenstrom (daher die ständigen Neuverbindungen) – jetzt wird es verwerfend gelesen.
* **Strenge JPEG-Kopfdatenprüfung (`JpegHeaderCheck`):** Der Kopfdaten-Parser des IDF-JPEG-Treibers vertraut den Längenangaben im Bild; an beschädigten Kopfdaten läuft er aus seinen Puffern und rechnet praktisch endlos (Decoder-Task blockiert Kern 1). Vor dem Decoder läuft deshalb eine eigene Prüfung dieselben Segmente mit Grenzen ab: SOI, dann nur APPn/COM/DQT/SOF0/DHT/DRI, jedes vollständig und in sich stimmig, bis SOS. Alles andere wird verworfen (`[VideoDecoder] Bild abgelehnt: …`), der Stream läuft mit dem nächsten Bild weiter. Die Bildmaße kommen aus derselben Prüfung (`jpeg_decoder_get_info()` des Treibers entfällt). PC-Test unter `tools/tests/jpeg_header_check`: Beispielbilder und 400 000 zufällig beschädigte Kopfdaten gegen einen Nachbau des IDF-Parsers mit Grenzwächtern – rund ein Drittel der beschädigten Bilder ließe den Parser ohne Prüfung aus seinen Grenzen laufen, mit Prüfung keines.
* **Fortsetzen nach Absturz oder Hänger (`SessionResume`):** Die Oberfläche merkt sich laufend Babyphone-Modus und „Baby-Ansicht offen“ (32-Bit-Merkwort bei `CrashDiag`: RTC-Speicher, über die Stromlos-Phase per NVS). Nach einem ungewollten Neustart (`CrashDiag_WasUnplannedRestart`: Absturz, Watchdog, HangGuard) werden Modus und Baby-Ansicht wiederhergestellt – der Stream lädt von selbst wieder. Nicht nach Einschalten, Reset-Knopf, Upload oder gewolltem Neustart; nicht, wenn der vorherige Lauf kürzer als 60 s war (Schutz vor Absturzschleifen); das Vollbild wird nicht wiederhergestellt. Ein Hinweis-Kasten (bleibt bis „OK“) nennt den Grund und wo der Bericht steht: Einstellungen › System › Diagnose › „Letzter Hänger“ bzw. „Letzter Start“; Details am PC über `tools\read_coredump.ps1` (liest die Coredump-Partition nach `coredumps/`).
* **Mikrofonstart mit Zeitlimit (`I2sRxStartGuard`):** Befund 17.11.2026: Bei etwa jedem dritten Druck auf „Gegensprechen“ fror das Gerät ein. Der I2S-Treiber wartet beim Start des Empfangs ohne Zeitlimit auf eine Quittung der Hardware (`i2s_ll_rx_start`); bleibt sie aus, dreht der Mikrofon-Task (Priorität 13, Kern 1) endlos und verdrängt Oberfläche und Video, bis `HangGuard` neu startet. Vermutete, nicht bewiesene Ursache: M5Unified stellt den Mikrofontakt von Hand um, während eine Übernahme noch läuft. `I2sRxStartGuard` ersetzt `i2s_channel_enable()` und prüft bei Empfangskanälen vor dem echten Start mit Zeitlimit (2 ms), ob die Hardware quittiert; sonst lehnt es den Start ab. `AudioStreamLogic` baut das Mikrofon dann einmal neu auf (dabei wird das I2S-Modul zurückgesetzt); scheitert auch das, kommt der Lautsprecher zurück und der Babyton läuft weiter. Jeder abgefangene Start steht mit Registerauszug im Log (`[Audio] Mikrofonstart abgefangen …`), die Zählung unter Einstellungen › System › Diagnose › „Mikrofonstart“. Beim Loslassen der Sprechtaste folgt eine Bilanzzeile (`[Audio] Gegensprechen: … Pakete (…/s, Soll 86.1), … Lücken, … Sendefehler, … Pegelspitze …`) – Messwerte zur Sprachqualität. Mit `DIAG_TEST_TOOLS` zusätzlich: Mitschnitt der ersten 10 s jeder Sitzung (`PttCapture`), abholbar als WAV unter `http://<Gerät>/ptt_capture` im Bildschirmfoto-Modus – zeigt, ob die Stimme schon im Tab5 oder erst dahinter leidet. Ebenfalls dort: „Senderate Gegensprechen“ rechnet die Sprachpakete probeweise auf 48000/32000/22050/16000/8000 Hz um (`PcmResampler`, lineare Interpolation, PC-Test unter `tools/tests/pcm_resampler`) – zum Prüfen, mit welcher Rate die Kamera abspielt (Ergebnis 17.11.2026: 44100 Hz stimmt; mit 48000 Hz klingt die Stimme tiefer); „Paketgröße Gegensprechen“ schaltet zwischen 500, 250, 512 und 1024 Bytes je Sprachpaket. Beim Babyton steht nach 10 s die gemessene Rate der Kamera im Log (`[Audio] Babyphone-Ton kommt mit … Samples/s`). PC-Test mit simulierter Hardware unter `tools/tests/i2s_rx_start_guard`. **Roboterstimme behoben (17.11.2026):** Ursache war die Paketgröße. Seit dem Umbau vom 21.09.2026 ging ein ganzer Mikrofonpuffer (1024 Bytes) je UDP-Paket an die Kamera; die Kamera-App liest je Paket höchstens 500 Bytes (Empfangspuffer `new byte[500]` im Code der App, Version 2.48), der Rest ging verloren. Jetzt gehen die Samples in Paketen zu 500 Bytes hinaus (`PTT_PACKET_SAMPLES_DEFAULT` = 250 Samples), so wie die Eltern-App selbst sendet. Gefunden über den Mitschnitt (am PC sauber, an der Kamera nicht), das Durchschalten der Paketgröße (512 Bytes klang schon gut) und zuletzt den Code der App. Schnittstelle der Kamera: `baby_cam_api_RE/api_RE.md`. Offen: der Auslöser des Hängers beim Mikrofonstart.
* **Speicher-Diagnose (`HeapMonitor`):** `[Heap]`-Zeile im Log mit Bildschirm und Babyphone-Zustand (alle 60 s, mit `HEAP_PROFILE` in `DebugFlags.h` alle 10 s). Entscheidend ist der größte DMA-fähige Block (WLAN-Treiber).

### 1.9 Audio-Fix: stummer Lautsprecher nach Warmstart
**Problem.** Nach einem Warmstart – Absturz, Software-Neustart, Upload oder Tiefschlaf – kann der Lautsprecher stumm bleiben: keine Start-Melodie, keine Tastentöne, kein Babyphone-Ton. Die Software merkt davon nichts (`M5.Speaker.begin()` gelingt, Töne werden „gespielt“). Erst der seitliche Reset-Knopf oder Stromlos-Machen holt den Ton zurück. Das Problem tritt laut M5Stack-Forum auch mit dem reinen M5Unified-Lautsprecher-Beispiel auf, betrifft also das Tab5 selbst.

**Was über die Ursache bekannt ist** (Untersuchung mit den Diagnose-Werkzeugen, siehe unten):
* Codec ES8388, Mikrofon-ADC ES7210 und Verstärker NS4150B hängen an `AUDIO_VDD`, einem Regler ohne Abschaltung – sie bleiben bei jedem Reset unter Strom.
* Ein Warmstart setzt nur den ESP32-P4 zurück. IO-Expander (`SPK_EN`, `LCD_RST`) und Audio-Chips behalten ihren Zustand.
* Registerauszüge von Codec, Expandern, I2S, Takt und Pads sind im guten und im stummen Zustand **identisch**; MCLK, BCLK, LRCK und DOUT schalten in beiden Zuständen.
* Ohne Erfolg: Codec-Reset (mit und ohne Takt), I2S-Neustart, ES7210-Reset, Verstärker aus/an, USB-Pads, Pad-Hold, Tiefschlaf.
* Der Reset-Knopf hilft, obwohl der Codec dabei unter Strom bleibt. Das Klemmende sitzt deshalb vermutlich im ESP32-P4 selbst (ein Teil, den ein Software-Reset nicht zurücksetzt, z. B. der Audio-Takt) – **ungemessen, Ursache offen**.

**Lösung: kurz stromlos statt warm (`ColdRestart`).** Das Gerät schaltet sich selbst über `PWROFF_PULSE` (Expander U7) ab und lässt sich von der Echtzeituhr RX8130 wieder einschalten (`M5.Power.timerSleep`). Danach ist der Ton zuverlässig da.
* **Wecken nach ca. 3 s:** Der Sekunden-Zähler des RX8130 weckt das Tab5 nicht, nur der Minuten-Wecker (vergleicht Stunde:Minute). Deshalb wird die Uhr vor dem Abschalten auf `hh:mm:57` gestellt und der Wecker auf die nächste Minute. Die Verschiebung steht im NVS (`coldrst/shift`) und wird beim nächsten Start wieder abgezogen (eigene Kalenderrechnung ohne Zeitzone; danach `setSystemTimeFromRtc()`, NTP korrigiert ohnehin). 3 s statt 2 als Reserve: Käme der Wecker, bevor das Gerät aus ist, bliebe es bis zum nächsten Tag aus.
* **Absturz erkennen:** Bei Panic und `esp_restart()` meldet die Hardware gleichermaßen „Software-Reset“; ESP-IDF unterscheidet über einen „Hint“, den der Panic-/Watchdog-Handler vor dem Reset in ein Always-on-Register schreibt (`esp_reset_reason()` → PANIC / TASK_WDT / INT_WDT). Zusätzlich muss der RTC-Block von `CrashDiag` gültig sein: Nach Einschalten und Reset-Knopf meldet der Chip nämlich ebenfalls „Watchdog“ (`rst 0x7`, CORE_MWDT), der RTC-Block ist dann aber verloren.
* **Schleifenschutz:** höchstens zwei automatische Kaltstarts in Folge (`coldrst/row`), nach 60 s Laufzeit zurückgesetzt.
* **Diagnose bleibt erhalten:** Grund und Laufkontext werden vor dem Abschalten im NVS gesichert (`crashdiag/carry`). „Letzter Start“ (Einstellungen › System › Diagnose) und MQTT (`auto_cold: 1`) zeigen dann z. B. „Kaltstart, PANIC / Exception [rst 0xC], danach stromlos“; `rst` ist der rohe Reset-Code des Chips.

| Ereignis | Verhalten | Ton danach |
|---|---|---|
| Absturz, Watchdog, CPU-Lockup | automatisch kurz stromlos (ca. 3 s) | da |
| Einstellungen › System › Neustart | kurz stromlos (`ColdRestart_RestartCold`) | da |
| Web-Setup speichern, Werkseinstellungen | schneller Warmstart (`ColdRestart_WarmRestart`) | evtl. stumm |
| Reset-Knopf, Einschalten | normaler Start, kein zusätzlicher Kaltstart | da |
| Upload über USB | normaler Start (am Kabel bliebe die Versorgung ohnehin an) | evtl. stumm |
| Am USB-Kabel (Laden) | Versorgung bleibt evtl. an → Rückfall Tiefschlaf („danach nur Tiefschlaf (USB?)“) | evtl. stumm |

**Bluescreen beim Warmstart:** kein Absturz. Der Bildstrom (MIPI-DSI) bricht ab, das Display bleibt aber an, weil `LCD_RST` am Expander den Warmstart überdauert – ohne Signal zeigt es Blau. Beim kurzen Stromlos-Schalten wird das Display vorher ausgeschaltet; beim Reset-Knopf werden die Expander zurückgesetzt (schwarz statt blau).

**Diagnose-Werkzeuge** (`DIAG_TEST_TOOLS` in `DebugFlags.h`, Einstellungen › System › Diagnose): Reset-Knöpfe für die Audio-Kette (`AudioCodecTab5`), Registerauszug bei jedem Start, Leitungsmessung, Hörtest, „Erster Ton“, Frequenztest, „Stromlos“ (Kaltstart von Hand), „Absturz auslösen“ (zweimal tippen) und `[Ton]`-Zeilen im Log. Vor einem Release `DIAG_TEST_TOOLS` auf 0 setzen; `ColdRestart` gehört nicht dazu und bleibt aktiv.

**Dateien:** `src/system/ColdRestart.*` (Stromlos-Neustart, Uhr-Trick, Schleifenschutz), `src/system/CrashDiag.*` (Reset-Grund, RTC-Block, Übergabe über den Stromausfall), Aufruf in `main.cpp` direkt nach `M5.begin()`. Ausführliche Untersuchung mit Wahrheitstabelle: Projekt-Notiz `audio_warmstart_2026-11-14.md`.

### Displayflackern und Versionsbindung

**Problem.** Mit neueren Ständen des Arduino-Cores flackert das Display des Tab5, auch mit den Beispielen von M5Stack selbst. Das betrifft nicht nur dieses Projekt:

* [M5GFX Issue #185](https://github.com/m5stack/M5GFX/issues/185): Mit `platform-espressif32` 55.03.36 blinkt das Display dauerhaft, mit 55.03.35 läuft derselbe Code. Gemeldet mit dem M5GFX-Beispiel „BarGraph“ und genau den hier verwendeten Bibliotheksständen (M5Unified 0.2.13, M5GFX 0.2.19).
* [M5Stack-Forum, „Display flicker issue“](https://community.m5stack.com/topic/8176/m5tab5-display-flicker-issue-is-this-a-manufacturing-defect): Ein fabrikneues Tab5 flackert mit dem offiziellen Beispiel und den jeweils neuesten Bibliotheken; behoben erst mit dem Entwicklungszweig von M5GFX.
* Andere Tab5-Projekte binden die Plattform aus demselben Grund auf einen alten Stand, zum Beispiel [M5Tab-Macintosh](https://github.com/amcchord/M5Tab-Macintosh).

**Verlauf in diesem Projekt.** Der erste Commit (02.05.2026) nutzte die Plattform 55.03.35. Schon der zweite Commit am Folgetag (`c25e88f`, „Circumvent WiFi and Screenflickering Bugs -> Core Version“) geht auf 54.03.21 zurück. Seitdem sind Plattform, LVGL (8.3.11), M5GFX (0.2.19) und M5Unified (0.2.13) exakt festgelegt; andere Kombinationen führten wieder zu Flackern.

**Folgen der Bindung.**
* Ein Sprung auf eine neuere ESP-IDF-Version würde spätere Fehler entschärfen (zum Beispiel den PPA-Hänger, den Espressif ab IDF 5.5.3 umgeht), kollidiert aber mit dieser Bindung. Deshalb sind `PpaGeometry`, `Dma2dGuard` und `I2sRxStartGuard` im Projekt selbst gelöst.
* Der Eingriff `use_dma2d = false` im DSI-Panel von M5GFX (`tools/patch_m5gfx.py`) galt als Risiko, weil genau dieser Schalter das Flackern zurückbringen könnte. Für diesen Fall liegt das Original als `Panel_DSI.cpp.orig` daneben.
* Auch ein Wechsel der Plattform-Quelle (Registry statt Git-Adresse) wurde deshalb nicht nebenbei gemacht, siehe `src/doc/performance.md`.

Die Ursache des Flackerns selbst ist in diesem Projekt nicht untersucht; es wird durch die Versionsbindung umgangen. Herleitung der Abwägungen: `src/doc/video_refactoring.md`, Abschnitte 2.8 und 2.12.

### Bildabruf: Strom oder Einzelabruf (Messaufbau, 13.12.2026)

**Anlass.** Die Kamera-App füllt jedes Bild ihres MJPEG-Stroms auf 81920 Bytes auf (große Bilder: 655360), ein JPEG wiegt nur einen Bruchteil davon. Das TCP-Fenster des Frameworks ist 5760 Bytes ohne Skalierung und zur Laufzeit nicht änderbar (`CONFIG_LWIP_TCP_WND_DEFAULT`). Frühere Messung (`src/doc/video_refactoring.md`): 167 ms Download je Bild, 5,5 fps; am PC liefert dieselbe Kamera rund 9,9 fps.

**Idee.** Je Bild eine eigene Anfrage, lesen bis zur Endmarke des JPEG, trennen – die Füllbytes bleiben bei der Kamera. Vorbild ist `babycam_fetch` im HomeTiles-Zweig für das Waveshare 1.85C (ESP32-S3), dort 8 statt 1,5 Bilder je Sekunde.

**Umsetzung.**

* `media/JpegEndFinder`: findet das Bildende, während das Bild noch eintrifft. Läuft die Segmentstruktur ab, statt nach `FF D9` zu suchen (die Folge darf in Kopfsegmenten stehen). PC-Test `tools/tests/jpeg_end_finder` mit echten Bildern aus Pillow (Baseline, Neustartmarken, progressiv), selbst gebauten Stolperfallen und 20000 beschädigten Bildern.
* `media/HttpUrl`: zerlegt die Kamera-Adresse in Rechner, Port und Pfad. PC-Test `tools/tests/http_url`.
* `media/VideoFrameFetch`: der Abruf selbst (HTTP/1.0, `Connection: close`).
* `VideoLogic`: `VideoLogic_SetFetchMode()`; der Netz-Task holt im Einzelabruf Bild um Bild über dieselben Slots und Warteschlangen wie beim Strom. Zeigt niemand ein Bild, wird nichts geholt.

**Bedienung.** Einstellungen › System › Testwerkzeuge › „Bildabruf Kamera“ schaltet zwischen „Einzelabruf“ (Vorgabe ab 14.12.2026) und „Strom“; gilt sofort, bis zum Neustart. Die Zeile `[VideoProf]` nennt (bei `VIDEO_PROFILE = 1`) den Abruf, die Bildrate, „Warten“ (Verbinden bis erstes Bildbyte), „Empfang“ (bis Endmarke) und „KB/Bild“ (alles, was je Bild vom Socket kam). Dafür stand `VIDEO_PROFILE` während der Messläufe vorübergehend auf 1 und ist im Dauerbetrieb wieder 0.

**Messung (Daniel, 14.12.2026).** Baby-Ansicht im Vollbild mit Ton, fremdes WLAN (RSSI −36 bis −52 dBm), Mittelwerte je Bild als Median über die 5-s-Fenster von `[VideoProf]`:

| | 640x480 Strom | 640x480 Einzelabruf | 1280x720 Einzelabruf |
| --- | --- | --- | --- |
| Fenster | 27 | 47 | 100 |
| Bildrate | 8,0 fps | 22,5 fps | 16,8 fps |
| Download gesamt | 125,6 ms | 44,4 ms | 58,8 ms |
| davon Warten (beim Einzelabruf: Verbinden bis erstes Bildbyte) | 1,7 ms | 27,9 ms | 37,8 ms |
| davon Empfang | 121,2 ms | 15,2 ms | 20,9 ms |
| vom Socket je Bild | 80 KB | 12 KB | 16 KB |
| Funklast | 5,2 Mbit/s | 2,2 Mbit/s | 2,3 Mbit/s |
| Decode | 4,2 ms | 3,9 ms | 9,8 ms |
| Anzeige | 13,3 ms | 20,0 ms | 45,8 ms |

* Die Bildrate steigt auf das 2,8-Fache, die Funklast sinkt trotzdem auf weniger als die Hälfte.
* „Vom Socket je Bild“ liegt beim Einzelabruf in der Größe eines JPEG: Die Kamera hört nach dem Trennen auf zu senden, die Füllbytes kommen nicht mehr an.
* Kein Abruf ist fehlgeschlagen (keine Zeile `[Video] Einzelabruf: …`), keine Decoderfehler, keine DMA2D-Rettungen.
* Neue Grenze ist das Warten auf die Kamera je Anfrage (28 bis 38 ms). Bei 1280x720 kommt die Anzeige hinzu (45,8 ms, fast alles Transfer zum Display): Dort verwirft der Latenzmodus 1 bis 9 Bilder je Fenster, weil ein neueres schon wartet.
* Bei unruhigem Bild wachsen die JPEGs (bis 58 KB), der Empfang steigt dann auf bis zu 116 ms und die Bildrate fällt auf 5 bis 10 fps – das kleine TCP-Fenster bleibt spürbar, sobald ein Bild groß wird.
* 1280x720 im Strom wurde in diesem Lauf nicht gemessen.

**Stand (14.12.2026).** Im Dauerlauf (4 h 11 min, 315 328 Bilder) bestätigte sich die Leistung; beim Wechsel ins Overlay trat unter `/api-stream/v1/video` reproduzierbar ein Server-Fehler der BabyCam auf (Überlauf ihres 50-Thread-Pools `c0.a` → `cameraOff()` / `PAUSE`, HTTP 500). Seit 14.12.2026 nutzt der Einzelabruf im Standardbetrieb `/api-stream/v1/photo` (synchrones JPEG ohne Worker-Spawn in `c0.a`), regelt die Bildrate quellseitig (`s_pipIntervalMs` im Overlay, `max(33 ms, camSpeed * 10)` in der Baby-Ansicht) und pausiert vor Auflösungswechseln kurz (`VideoLogic_HoldFetch(800)`). Alle Modi, Übergänge (inkl. Quick Settings, Einstellungen und Overlay-Klick) sowie 5 Wechselzyklen (`Normal ↔ Vollbild ↔ Overlay`) liefen ohne `PAUSE`, HTTP 500 oder Decoderfehler; **`Einzelabruf` ist damit die Standard-Vorgabe** und `VIDEO_PROFILE` steht wieder auf `0`.

### Fernsteuerung über USB (`DiagRemote`, 13.12.2026)

**Anlass.** Messungen und Bildschirmfotos sollen sich vom angeschlossenen PC aus holen lassen, ohne dass jemand das Gerät bedient – und ohne dauerhaft offenen Webserver (der zeigt auch WLAN- und MQTT-Passwort).

**Umsetzung.** `system/DiagRemote` liest in der Hauptschleife Befehlszeilen von der USB-Verbindung, über die auch das Log läuft, und antwortet mit Zeilen, die mit `@lela ` beginnen. Nur mit `DIAG_TEST_TOOLS`.

| Befehl | Wirkung |
| --- | --- |
| `lela ping` | `@lela pong` |
| `lela status` | Laufzeit, WLAN-Adresse, Feldstärke, freier Speicher, Ansicht, Zahl der Abstürze, Grund des letzten Starts |
| `lela screen <name>` | Ansicht wechseln: `dashboard`, `catmat`, `baby`, `ha`, `settings` |
| `lela shot` | Bildschirmfoto: Bild im PSRAM festhalten, dann zeilenweise lauflängenkodiert als Base64 senden, am Ende Länge und CRC32 |
| `lela tap <x> <y>` | Tippen (Bildschirm 1280x720, Ursprung oben links); `@lela touch done`, sobald LVGL das Abheben gesehen hat |
| `lela swipe <x1> <y1> <x2> <y2>` | Wischen, z. B. von oben nach unten für die Schnelleinstellungen |
| `lela pattern on\|off` | Testbild statt Kamerabild (siehe unten) |
| `lela imu <sek\|stop>` | BMI270 Rohdaten-Mitschnitt (Accel/Gyro) per USB für Offlinemessung |
| `lela tapcal [reset]` | Eingelernte Back-Tap-Kalibrierung (`med`, `thresh`, `eff`, 3D-Achse) und letzte V2-Diagnose auslesen / löschen |

* **Privatsphäre:** Solange ein Kamerabild zu sehen sein kann (Babyphone-Video oder die Kamera des Tab5), wird kein Bildschirmfoto herausgegeben (`shot refused camera-visible`). Ausnahme ist der Testbild-Betrieb.
* **Tippen und Wischen (`system/DiagTouch`):** Die Fernsteuerung legt eine Geste ab, der Eingabetreiber (`touchpad_read`) gibt sie anstelle des echten Fingers an LVGL. Eine Geste zählt in Abfragen des Touchscreens, nicht in Millisekunden – so läuft sie unter Last gleich ab. Zwei Sicherungen im Gerät: Push-to-Talk startet durch eine künstliche Berührung nie (`ViewBaby`), und auf der Home-Assistant-Ansicht wird sie abgelehnt (`touch refused ha-screen`), weil dort echte Geräte geschaltet würden.
* **PC-Seite:** `tools/diag/lela_remote.py` (pyserial aus dem PlatformIO-Python): `ping`, `status`, `screen`, `shot <datei.png>`, `tap`, `swipe`, `pattern`, `log <sekunden> [datei]` (überlebt Neustarts des Geräts, mit `--send <befehl>` vorher einen Befehl schicken) und `do <schritt> …` für mehrere Schritte mit einem einzigen Öffnen des Anschlusses. Der Anschluss kann nur von einem Programm geöffnet werden – der Monitor in VS Code muss dafür zu sein.
* **Format und Tests:** `system/DiagRemoteCodec` (Befehle, Rle565, Base64, CRC32), PC-Tests `tools/tests/diag_remote_codec`, `tools/tests/diag_touch`, `tools/tests/video_test_pattern`; Kodierer und Python-Dekodierer gegeneinander geprüft.

**Testbild statt Kamerabild (14.12.2026).** Für Bildschirmfotos der Baby-Ansicht: `lela pattern on` (nur möglich, solange kein Video sichtbar ist). Danach dekodiert `VideoLogic` das Kamerabild gar nicht mehr, sondern zeigt ein Platzhalterbild (`media/VideoTestPattern`, durchgestrichene Kamera in Grautönen) in der Größe des Kamerabilds aus einem eigenen Puffer (2,4 MB PSRAM, bis zum Neustart belegt). Ein Foto mit sichtbarem Video gibt es nur in diesem Betrieb und erst, wenn zwei Testbilder hintereinander wirklich an die Anzeige gegangen sind; im Fenster lässt `shot` LVGL vorher fertig zeichnen. Drei Dinge sind dabei am Gerät schiefgegangen und stehen deshalb hier:

* **Erster Versuch: Kamerabild dekodieren und übermalen – ein Streifen Kamerabild im Foto.** Im ersten Foto der Baby-Ansicht standen 12 Zeilen Kamerabild mitten im Testbild. Ursache: `VideoDecoder_Decode` wechselt den Ausgabepuffer reihum (3 Puffer), auch wenn der Anzeigeweg ein Bild verworfen hat (LVGL-Sperre nicht bekommen). Nach zwei verworfenen Bildern dekodiert der Decoder in den Puffer, den LVGL noch anzeigt; LVGL las ihn, während das Übermalen erst zur Hälfte durch war (die Lage des Streifens passt genau zur Zeile, an der das Übermalen stand). Das Foto wurde gelöscht. Folge für die Bauweise: im Testbild-Betrieb darf es keinen Puffer geben, in dem Kamerapixel stehen. **Nebenbefund für den Normalbetrieb:** derselbe Ablauf kann ohne Testbild ein zerrissenes Bild zeigen (zwei Kamerabilder gemischt), wenn im Fenster Bilder verworfen werden – nicht behoben, nicht gemessen.
* **Neustart im Vollbild (HangGuard „Oberfläche seit 8 s gesperrt“).** Das Testbild wurde im Vollbild für jedes Bild neu gemalt (über 150 ms Rechenzeit bei 1280x720). Der Decoder-Task (Priorität 4) läuft auf demselben Kern wie die Hauptschleife (Priorität 1); ohne das Warten auf den Hardware-Decoder kam die Hauptschleife nur noch an die Reihe, während der Decoder-Task die LVGL-Sperre für den PPA hielt. Jetzt wird nur der Streifen der Vollbild-Einblendung wiederhergestellt (`VideoTestPattern_FillRows`), und der Task gibt nach jedem Testbild einen Tick ab.
* **Grünes Bild im Vollbild.** Der Weg über den PPA vertauscht beim Lesen die beiden Bytes jedes Pixels (`byte_swap = is_panel` in LGFX_PPA), der Weg über LVGL nicht. Ein Grau in der falschen Byte-Reihenfolge erscheint grün. Das Testbild wird deshalb passend zum Anzeigeweg abgelegt (`swapBytes`).

**Erprobung Testbild und Gesten (14.12.2026).** Schnelleinstellungen per `swipe` geöffnet und wieder geschlossen; Baby-Ansicht gestartet (`tap`), Videoeinstellungen geöffnet und über den Rand geschlossen, Vollbild und Overlay auf dem Startbildschirm fotografiert. Aufnahme 412 bis 910 ms, Übertragung 0,7 bis 5,5 s. Die Fotos der Baby-Ansicht wurden am PC geprüft: keine Zeile mit farbigen Pixeln außerhalb der Bedienelemente. Die Bilder im README stammen aus diesem Lauf. Nicht erprobt: Wechsel der Kameraauflösung im Testbild-Betrieb.

**Beobachtungen dabei (nicht behoben).**

* Bei Kameraauflösung 1280x720 bedeckt das Bild im Fenstermodus den ganzen Schirm samt Kopfzeile (das Bild wird im Fenster nicht skaliert).
* Im Strom-Abruf zeigte die Baby-Ansicht bei 1280x720 anfangs „FPS: 0“, später 5 bis 9 – ohne Dekodieren, also nur der Netzweg.

**Erprobung (14.12.2026, über PlatformIO-Python auf dem PC, Tab5 an COM13).**

* `ping`, `status` und `screen` antworten; das Öffnen des Anschlusses startet das Gerät nicht neu (15-mal hintereinander geprüft, Laufzeit lief durch).
* Bildschirmfoto bei sichtbarem Video: abgelehnt (`shot refused camera-visible`).
* Bildschirmfoto Dashboard und Einstellungen: Aufnahme 448 bis 602 ms, 71 bis 132 KB kodiert, Übertragung 1,0 bis 1,3 s, Länge und CRC32 stimmen, PNG lesbar.
* **Ein ungeklärter Neustart:** In der Folge „Baby-Ansicht mit Video → `screen settings` → `status` → `shot`“, jeder Befehl mit eigenem Öffnen und Schließen des Anschlusses, war das Gerät vor dem letzten Befehl neu gestartet (Hinweis am Gerät: „Babyphone nach Absturz fortgesetzt“). Das Bildschirmfoto selbst ist es nicht (danach dreimal fehlerfrei, auch auf der Einstellungsseite). Verdacht, nicht belegt: der bekannte Absturz im USB-Treiber, wenn der PC den Anschluss schließt, während das Gerät schreibt (siehe `VIDEO_PROFILE` in `DebugFlags.h`) – bei laufendem Video kommen viele Zeilen. Deshalb gibt es `do` (ein Öffnen für mehrere Schritte), und `status` nennt künftig den Grund des letzten Starts.

**Coredump zum Neustart (14.12.2026).** `tools\read_coredump.ps1` lieferte einen Dump der laufenden Firmware (ELF-Prüfsumme stimmt überein). Abgestürzt ist die Hauptschleife im USB-Interrupt des Arduino-Kerns: `hw_cdc_isr_handler` (`HWCDC.cpp:100`) beim Schreiben in den Sendepuffer (`usb_serial_jtag_ll_write_txfifo`). Das stützt den Verdacht, belegt aber nicht die Art der Panik – die steht nicht im Dump. Die Diagnoseseite nannte als Grund des Neustarts „Sonstiger Watchdog [rst 0x7]“. Daraus lässt sich nichts über die Panik ableiten: denselben Grund meldet `status` auch nach einem gewöhnlichen Aus- und Einschalten von Hand (14.12.2026, Laufzeit 9 s, 0 Abstürze). Nebenbefund: `read_coredump.ps1` bricht mit einem Zeichensatzfehler von esptool ab, wenn seine Ausgabe umgeleitet wird; mit `PYTHONIOENCODING=utf-8` läuft es.

**Offen.** Abhilfe für den Absturz im USB-Treiber (bisher nur: Anschluss je Messlauf einmal öffnen), zerrissenes Bild bei verworfenen Bildern im Fenster, Bild im Fenster bei 1280x720.

**Voll-Build nach neuen Dateien.** PlatformIO löscht den Build-Ordner, sobald sich die Liste der Quelldateien in `src`, `include` oder `lib` ändert (Prüfsumme in `.pio/build/project.checksum`, `platformio/project/helpers.py`). Gemessen: nach neuen Dateien 288 und 336 s, ohne neue Dateien 30 bis 68 s. Ein Build-Cache (`build_cache_dir`) wäre die Abhilfe – noch nicht eingerichtet, Wirkung nicht gemessen.

### Multi-Profil-Kameras & Laufzeit-Sprachumschaltung DE/EN (14.12.2026)

* **Mehrsprachigkeit (`I18n` & Latin-1-Fonts):** Alle Oberflächen-Texte (Dashboard, QuickSettings, Einstellungen, Baby-Ansicht, Katze/Karte, HA-App, Diagnosewerkzeuge, Video-Statusmeldungen und Web-Setup `?lang=de|en`) liegen typgeprüft in Flash (`src/config/I18n.h/.cpp`, `static_assert` auf Tabellengröße). Die `lv_font_montserrat_*`-C-Dateien (`12..48`) wurden über `tools/generate_fonts.py` um ASCII + Latin-1 (`ä/ö/ü/ß`, `Ø`, usw.) + LVGL-Symbole erweitert; die Sprache schaltet unter *Einstellungen → Anzeige → Sprache* im laufenden Betrieb um (`lela_i18n` in NVS).
* **MJPEG ohne `Content-Length` (`BufferedStreamReader`):** IP-Kameras/go2rtc senden Multipart-Parts oft ohne `Content-Length`. `VideoLogic` liest in diesem Fall über `readFrameUntilEoi()` bis zum JPEG-EOI (`FF D9` via `JpegEndFinder`) und schiebt eventuell hinter EOI mitgelesene Boundary-Bytes per `pushBack()` wieder in den `4096`-Byte-Lesevorrat zurück, sodass der anschließende `readFrameHeader()` kein `--boundary` verliert.
* **Sofortiger Profilwechsel (`s_profileGen`):** Beim Umschalten von Kamera-/Tonprofilen erhöht `VideoLogic_OnProfileChanged()` einen Generationszähler, sodass `videoNetTask` jede Backoff-/Receive-Schleife sofort verlässt, die alte TCP-Verbindung schließt und das neue Profil samt gekoppelter Tonquelle unmittelbar startet.

### Kamera-Ansicht der BabyCam-App aus der Ferne starten (13.12.2026)

Steht die Kamera-App nur im Hauptmenü, läuft dort statt des Kamera-Servers ein kleiner Server auf Port 8081; `/cgi/initServer` öffnet die Kamera-Ansicht (`baby_cam_api_RE/api_RE.md`, Abschnitt 13). `BabyCamApi` nutzt dafür einen zweistufigen Fernstart: Scheitert die Anmeldung auf Port 8080 mit einem Verbindungsfehler, fragt der API-Task auf Port 8081 nach; ist auch Port 8081 nicht erreichbar (App komplett aus), weckt er die Kamera-App über die Hilfsapp `BabyCamStarter` (`POST http://<streamIp>:<camStarterPort>/launch` mit Header `X-Token`, Standardport 8082) und startet anschließend über Port 8081 die Kamera-Ansicht. Port (`0` = aus) und Token liegen in `secrets.h` bzw. NVS (`camStPort`, `camStTok`) und sind am Gerät sowie im Web-Setup einstellbar. **Erprobung (14.12.2026, Tab5 ↔ Galaxy S8 / Android 9, BabyCam v2.56 beendet und Display aus):** Nach Wechsel in die Baby-Ansicht öffnete das Tab5 über Port 8082 die BabyCam-App (`02:18:56 | HTTP 192.168.10.140 -> OK`), startete die `ServerActivity` über Port 8081 und meldete sich direkt per `HTTP 200` auf Port 8080 an.

### Air-Mouse Back-Tap-Erkennung, Cursor-Rewind & Zielscheiben-Kalibrierung (15.12.2026)

* **Ausgangsproblem & BMI270-Standmessung (`imu_taps.csv` vs. `imu_laydowns.csv`):** Die ursprüngliche Schwellwert-Prüfung am Einzel-Sample reagierte beim Ablegen/Aufheben (Fehlklicks), zählte Nachschwinger doppelt und nahm fälschlich eine Z-Achsen-Ausrichtung an. Die 200-Hz-Rohdaten zeigten, dass Klopfen von oben auf den Akku primär entlang der **X-Achse** wirkt und beim Ablegen typisch eine Unruhe vor dem Aufprall (`preW` > 65 °/s), ein leichtes Absacken (`min|a|` < 0,85 g) oder ein Lagewechsel (`gdCross` < 0,980) vorausgeht.
* **V2-Klassifikator mit 85-ms-Kontextfenster (`AirMouseEngine`):** Ein 36-Sample-Ringpuffer (~100 Hz) bewertet jeden Stoß-Peak ~85 ms nach Erkennung über sieben Schutzgatter (`too_hard`, `pre_gyro`, `post_gyro`, `pre_drop`, `posture`, `recoil`, `pickup`) plus optionalem 3D-Richtungsabgleich (`axisDot ≥ 0,45` nach Einlernen). Im Vergleichstest am Tisch erkannte V2 (`0,48 g`) **9 / 9 Klopfer** bei **0 Fehlauslösungen** auf den Ablege-Daten.
* **Pre-Freeze & 40-ms-Cursor-Rewind:** Sobald ein potenzieller Klopfer die Schwelle überschreitet, friert `AirMouseEngine` die Zeigerbewegung ein und merkt sich die in den letzten ~40 ms gesendeten `(dx, dy)`-Deltas (`m_sentHist`). Wird der Klick bestätigt, wird exakt dieser Erschütterungs-Versatz noch **vor** dem Klick-Paket zurückgefahren (`RemoteBgService` & `HaDialogRemotePad`), gefolgt von `170 ms` Klick-Blanking.
* **Drahtlose Live-Kalibrierung mit `LelaRemote.exe` (`tapdiag` / `settapcal`):** Das Tab5 sendet bei jedem akzeptierten oder verworfenen Klopfer ein `tapdiag`-UDP-Paket an den Windows-Companion. Dieser protokolliert jeden Versuch mit Ziel- und Mauskoordinate in `%APPDATA%\LelaRemote\tap_session.csv` und sendet aus einer 9-Ziel-Sitzung (1920×1200) per `settapcal` (UDP 8766) Median-Stärke, Basisschwelle und 3D-Achse persistent ins Tab5-NVS (`lela_remote`).
* **Messergebnis im Realbetrieb (54 Events, `tap_session.csv`, 15.12.2026):**
  * **Tisch vs. Freihand:** Frei in der Hand beim Zielen sind echte Akku-Klopfer nur etwa halb so stark (`0,221–0,375 g`, Median `0,323 g`) wie am Tisch (`0,60–1,59 g`). Das erklärt, warum die unkalibrierte `0,48 g`-Schwelle im Alltag viele Klicks verschluckte.
  * **Zielgenauigkeit & Achstreue:** Alle **9 / 9 Ziele** wurden mit **Ø 11,2 px** Abweichung getroffen (`6,1–21,0 px`, Zielradius 40 px); vor dem Klick war das Gerät extrem ruhig (`preW` `1,4–3,1 °/s`), die 3D-Achstreue lag konstant bei `axisDot = 0,97–1,00`.
  * **Filterwirkung:** Von 54 Impulsen wurden 39 akzeptiert und **15 Störimpulse** beim Greifen/Positionieren sauber gefiltert (`pre_drop: 7`, `posture: 3`, `pre_gyro: 2`, `axis: 2`, `recoil: 1`). Ergebnis im NVS (`lela tapcal`): `med=0,308 g · thresh=0,240 g · eff=0,220 g · axis=(-0,873, 0,230, 0,430)`.

### Internes RAM: Spiele belegen ihren Speicher erst beim Start (20./21.12.2026)

**Anlass.** Die Babycam fiel aus: im Vollbild ein Standbild ohne Hinweis (der Ton lief weiter), danach dauerhaft „Video pausiert - Speicher knapp“. Nach einem Neustart genügte einmal Pausieren und wieder Starten.

**Befund.**

* Die Meldung kommt vom Sicherheitsventil (`BabyService`): fällt der größte zusammenhängende DMA-Block im internen RAM unter 12 KB, pausiert das Video, damit der WLAN-Treiber nicht abstürzt. Fortgesetzt wird erst ab 32 KB über 10 s.
* Ursache war nicht die Babycam, sondern fest einkompilierter Speicher der Spiele. Laut Map-Datei belegte `src/gui/game` dauerhaft 65,7 KB Daten und 21,2 KB Code (`IRAM_ATTR` im 3D-Renderer) im internen RAM – auch wenn nie gespielt wurde. Die Ton-Puffer des Kart-Spiels lagen doppelt vor, weil `LolaGameAudio.h` mit `static`-Feldern in zwei Dateien eingebunden ist.
* Gemessen: am Start 161 KB frei (14.12.: 266 KB). Mit Video und Ton 85 KB frei bei einem DMA-Block von 36 KB; während die HA-App ihre Daten lud, 11 KB – unter der Schwelle. Im Fehlerzustand 77 KB frei, DMA-Block 25 KB: zu wenig für die Wiederaufnahme, das Video blieb aus.
* Der große Block, den das Video beim Start reserviert, liegt im PSRAM und hilft hier nicht. Knapp ist nur das interne RAM.

**Umsetzung.** `gui/game/GameMem.h`: Felder werden beim Spielstart im PSRAM angelegt (`GameMem_Ensure`), wertinitialisiert wie ein statisches Feld, und bleiben bis zum Neustart stehen – so gibt es keine Fragen zur Lebensdauer, etwa wenn der Lautsprecher-Task noch aus einem Puffer spielt. Umgestellt: Motor- und Echo-Puffer (`LolaGameAudio.h`, 18,4 KB), Sprite-Tabelle (`ViewLuaGame.cpp`, 9,2 KB), elf Felder der Spielwelt (`ViewLolaGame.cpp`, 13,1 KB). Ohne Speicher startet das Spiel mit einem Hinweis nicht.

**Ergebnis.**

| Zustand | vorher: frei / DMA-Block | nachher |
| --- | --- | --- |
| Babyphone aus | 161 / 121 KB | 189 / 147 KB |
| Video + Ton, erster Start | 85 / 36 KB | 130 / 79 KB |
| nach Pause und zweitem Start | „Speicher knapp“ | 130 / 71 KB |

Spiele-Daten im internen RAM laut Map-Datei: 65.697 → 25.061 Bytes. Der vorher scheiternde Ablauf (Start, Pause, Start) lief einmal ohne Ventil durch.

**Offen.**

* 3D-Renderer: 19,2 KB Daten und 21,2 KB Code liegen weiter fest im internen RAM. Beides gehört zu den innersten Schleifen und wird nur zusammen mit einer Bildraten-Messung im Spiel angefasst.
* Das Ventil bleibt nach einem Einbruch hängen, wenn der DMA-Block zwischen 12 und 32 KB liegt, und im Vollbild ist seine Meldung nicht zu sehen (dort zeichnet LVGL nicht). Ein Standbild darf nie stumm bleiben – noch nicht umgesetzt.
* Nicht gemessen: HA-App plus Video mit der neuen Firmware, Dauerlauf.
* Regel für neuen Code: keine großen `static`-Felder in Modulen, die nicht dauernd laufen. Kontrolle über die Map-Datei (Abschnitte im Bereich `0x4ff00000` bis `0x4ffc0000`).
