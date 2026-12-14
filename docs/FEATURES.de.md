# LeLa OS: Funktionen im Detail

[Zurück zum README](../README.md) · [Fehleranalysen und Schutzmechanismen](ENGINEERING_NOTES.de.md) · [Build und Einrichtung](BUILD_AND_SETUP.de.md)

Dieses Dokument beschreibt die Funktionen von LeLa OS im Detail. Bezeichner in Code, WLAN-Name (`Lela-Setup`) und MQTT-Themen (`lela/…`) heißen weiterhin `Lela`.

## 1. Systemarchitektur & Funktionen

Das System ist in dedizierte Logik- und View-Klassen unterteilt, die asynchron auf verschiedenen CPU-Kernen ausgeführt werden. 

### 1.1 Netzwerk & System-Infrastruktur
* **WLAN-Management:** Automatische Verbindungs- und Reconnect-Logik. Fallback in den Access-Point-Modus (`Lela-Setup`), falls keine Zugangsdaten vorliegen.
* **WLAN-Start (`WifiConnect`):**
  * **Ablauf (gemessen):** ~2,9 s Hochfahren des WLAN-Chips (ESP32-C6 über ESP-Hosted), ~3 s Suchen und Anmelden, 1,5–2,5 s DHCP.
  * **Beschleunigung:** Optional feste IP – DHCP entfällt, gemessen 7,9 s statt 9–10 s bis zum Dashboard. Ein Kanal-Hinweis (mit und ohne BSSID) brachte nichts: Das Anmelden dauert so oder so 3,0 s; er wurde wieder entfernt.
  * **Protokoll:** Jedes WLAN-Ereignis mit Zeitstempel und Anmeldeverfahren (`[WLAN] +x ms …`).
* **Bootscreen:** Wartet nur auf das WLAN (Home Assistant verbindet sich erst beim Öffnen der HA-App). Die Katze folgt dem Ladebalken. Sobald das WLAN steht, läuft sie im gleichen Tempo die Reststrecke bis zum Ende und setzt sich, auch wenn der Start sehr schnell ist.
* **Startfolge der WLAN-Netze (`WifiBootSequence`, `WifiConnect_Boot…`):** Beim Einschalten wird zuerst das zuletzt verbundene Netz probiert (Normalfall: kein Zeitverlust), danach die gemerkten Netze in der Reihenfolge ihrer Priorität. Ein Versuch endet, wenn der WLAN-Chip zweimal „Netz nicht gefunden“ bzw. „Anmeldung abgelehnt“ meldet (wenige Sekunden) oder nach einem Zeitlimit (erster Versuch 15 s inkl. Hochfahren des Chips, weitere 10 s); gewechselt wird ohne den Chip neu zu starten. Gelingt die Verbindung mit einem anderen Netz, wird es das aktuelle – der nächste Start beginnt dort. Ist die Folge einmal durch (oder abgebrochen), wird das erste Netz wie bisher im Hintergrund weiter versucht; im Betrieb wird nicht selbsttätig gewechselt. Ist das WLAN aus oder kein Netz eingerichtet, wartet der Bootscreen nicht mehr. Die Entscheidungslogik ist von WLAN und Uhr getrennt und am PC getestet (`tools/tests/wifi_networks`).
* **Bootscreen und Startfolge:** Der Statustext nennt das Netz des laufenden Versuchs („Verbinde mit WLAN 'X' (2/3)...“). Am unteren Rand stehen zwei umrandete Knöpfe in den Farben des Bootscreens: „Naechstes Netz“ (überspringt den laufenden Versuch, nur solange noch ein Netz folgt) und „Ohne WLAN starten“ (beendet die Folge, Dashboard). Beim Netzwechsel springt nichts zurück: Die Katze läuft von ihrer Stelle die halbe Reststrecke weiter.
* **Priorität und feste IP je Netz (`WifiNetworks`):** Die Reihenfolge der gemerkten Netze ist ihre Priorität (Einstellungen › Verbindungen › WLAN-Netz, Pfeile hoch/runter); ein neues Netz kommt ans Ende. Jedes Netz hat seine eigene IP-Einstellung (DHCP oder feste Adresse; Unterseite „Netz bearbeiten“ und Web-Setup). Für ein noch nicht gemerktes Netz hält ein Vormerk-Platz die Einstellung bis zur ersten Verbindung. Die frühere eine feste IP für alle Netze geht beim ersten Start einmalig auf das damals aktuelle Netz über.
* **Webserver & Captive Portal:** Integriertes HTML-Setup-Portal zur Konfiguration von WLAN, MQTT, Home Assistant IP und Kamera-Streams.
* **Zeitsynchronisation:** Automatischer NTP-Abgleich (CET/CEST) für korrekte Graphen- und Systemzeiten.
* **Power-Management:** Live-Auslesen von Akkustand und Ladezustand über die M5Unified API.
* **Task-Management:** Parallele Verarbeitung von WebSockets, GUI-Rendering und Audio-Streaming via FreeRTOS.
* **Live-Screenshot Engine:** Web-Endpunkt zum Auslesen des RAM-Framebuffers und Download als unkomprimiertes `.BMP`-Bild.
* **TLS im PSRAM (`TlsMemory`):** mbedTLS legt seine Puffer (je Verbindung mehrere 10 KB) im PSRAM statt im knappen internen RAM an. Das interne RAM bleibt für den SDIO-WLAN-Treiber frei; HTTPS (Kartenkacheln) und Video laufen so parallel.
* **Sprachaufbereitung beim Gegensprechen (`VoiceProcessor`):** Bevor die eigene Stimme an die Kamera geht, durchläuft sie drei einzeln abschaltbare Stufen: Hochpass (2. Ordnung, gegen Rumpeln und Brummen), Tiefpass (4. Ordnung, gegen Zischen und Rauschen) und eine Pegelstufe mit Begrenzer – entweder feste Verstärkung oder Pegelautomatik bis zu einer Obergrenze. Die Automatik regelt Sprachspitzen auf −6 dB, senkt bei lautem Sprechen in 10 ms ab, hebt bei leisem in rund 1 s an und rechnet nur, während gesprochen wird: In Pausen bleibt die Verstärkung stehen, der Hintergrund wird nicht hochgezogen. Einstellbar unter Einstellungen › Babyphone › Gegensprechen (Tiefen 80–300 Hz, Höhen 4–10 kHz, Automatik, Verstärkung 0–30 dB; Vorgabe 100 Hz, 7 kHz, Automatik bis 12 dB); Änderungen werden sofort gespeichert und gelten ab dem nächsten Druck auf die Sprechtaste. Anlass (17.11.2026): Der Mitschnitt des Gegensprechens hatte einen starken Anteil zwischen 5 und 20 kHz (an der Kamera als Zischen hörbar) und nur 17–37 % Aussteuerung. Reines C++, PC-Test unter `tools/tests/voice_processor`. Vorgemerkt, nicht umgesetzt: Rauschunterdrückung und das Zusammenrechnen beider Mikrofone des Tab5 (derzeit wird nur ein Kanal aufgenommen).

### 1.2 Home Assistant Integration
* **WebSocket-Verbindung:** Persistenter, bidirektionaler Echtzeitkanal zu Home Assistant (ohne REST-Polling). Ziel ist die HA-IP/Port aus dem Web-Setup; `secrets.h` dient als Rückfall (leeres Setup oder wiederholt nicht erreichbar). Lebenszeichen per Ping, automatischer Neuaufbau mit wachsender Wartezeit, lange Pausen bei ungültigem Token.
* **Live-Zustände (`HaEntitySync`):** `subscribe_entities` mit Filter auf die platzierten Entitäten (Widgets, Ordnerkinder, Bedingungen) – in Blöcken zu 16, beim Start vollständiger Zustand inkl. Attribute, danach nur Änderungen. Nur die von der Oberfläche benötigten Attribute werden geparst. Vor jedem Neuaufbau werden die alten Abos abgemeldet.
* **Speichereffizienz (`HaEntityCache`):** Je Entität ein JSON-Abbild im PSRAM; das knappe interne RAM bleibt für WLAN (ESP-Hosted/SDIO) frei.
* **Schneller Start der HA-App:**
  * **Letzter Stand:** Beim Verlassen der App bleiben die Zustände erhalten und werden im Flash gesichert (`/ha_states.json`, nur bei Änderung). Beim Booten werden sie geladen. Die App zeichnet so sofort in den richtigen Farben; die Live-Daten übermalen danach nur, was sich geändert hat.
  * **Schutz vor veralteten Werten:** Bedienungen, die auf einem Wert aufbauen (Thermostat +/− und Modus), warten, bis die Entität wieder live ist.
  * **Aufbau:** Nur der aktive Tab wird sofort angelegt, die übrigen stückweise im Hintergrund (20 ms je Durchlauf), Nachbartabs zuerst. Bei Tabwechsel oder Bearbeiten wird ein Tab sofort vollständig angelegt. Der Positionsverlauf der Karte lädt erst danach.
  * **Nur Geändertes zeichnen:** Jede Entität hat einen Änderungszähler; ein Widget wird nur aktualisiert, wenn sich seine Entitäten geändert haben (Ordner: ihre Kinder, Karte: ihre Tracker). Ordner setzen ihre Sichtbarkeit nur bei Änderung. So bleiben die Bilder klein und Eingaben gehen nicht verloren.
  * **Messzeilen:** `[Boot]`, `[HA-Start]` und mit `PERF_PROFILE` in `DebugFlags.h` auch `[Perf]` (Zeichenzeit großer Bildaufbauten).
* **Entitätsliste (`HaEntityCatalog`):** Für Suche und Hinzufügen wird bei Bedarf eine kompakte Liste aller wählbaren Entitäten per einmaligem Template geladen (nicht beim Start).
* **Dienst-Steuerung:** Steuerung von Schaltern, Tasten, Lichtern (inkl. RGB/W-Farbwahl und Helligkeit), Mediaplayern sowie **Saugrobotern** (inkl. Saugstufen-Auswahl und Lokalisierung).
* **Rückmeldung beim Antippen:** Schalter und Lichter zeigen nach dem Antippen einen Zwischenstand (Symbol halbdurchsichtig), bis HA den neuen Zustand meldet. Andere Meldungen in der Zwischenzeit ändern nichts. Kommt binnen 5 s keine Änderung (Misserfolg), erscheint wieder der tatsächliche Zustand. Aktionstasten (Skripte, Szenen, Buttons) quittieren 1,5 s bzw. bis zur Zustandsänderung.
* **Lovelace-Parser:** Import bestehender Home Assistant Dashboards (Lovelace JSON) in native C++ LVGL-Widgets. Karten (`type: map`) werden mit `entities`, `default_zoom` und `hours_to_show` übernommen (siehe 1.7).

| HA Entitäts-Typ (Domain) | Status | Verwendete C++ Klasse | Kurze Beschreibung & UI-Verhalten |
| --- | --- | --- | --- |
| `light`, `switch`, **`input_boolean`** | ✅ **Fertig** | `HALightWidget` | **Der Standard-Schalter (Stateful).** Ein einfaches 1x1 Widget. Zeigt einen dauerhaften Status an. **Besonders `input_boolean` dient oft als virtueller Schalter, dessen Statuswechsel im Hintergrund komplexe HA-Automationen auslöst.** Kann zudem via `tap_action` überschrieben werden. |
| `button`, `input_button`, `script`, `scene`, `automation` | ✅ **Fertig** | `HAActionWidget` | **Die Aktionstaste (Stateless).** 1x1 Widget. Hat keinen dauerhaften On/Off-Status. Feuert bei Klick sofort einen Service-Call ab, **um Skripte, Szenen oder Automationen direkt einmalig zu triggern.** |
| `sensor`, `binary_sensor`, `weather`, `person`, `device_tracker` | ✅ **Fertig** | `HASensorWidget` | **Die Informationsanzeige.** 1x1 Widget. Rein informativ (read-only). Kann bei numerischen Werten zusätzlich ein historisches Verlaufsdiagramm (`show_chart`) einblenden. |
| `select`, `input_select` | ✅ **Fertig** | `HASelectWidget` | **Das Dropdown-Menü.** 1x1 Widget. Zeigt den aktuellen Text an. Bei Klick klappt ein LVGL-Menü mit den verfügbaren Optionen auf. |
| `number`, `input_number` | ✅ **Fertig** | `HANumberWidget` | **Der Schieberegler.** 1x1 Widget. Beinhaltet einen Slider, um numerische Werte (z.B. 0-100%) inklusive Kommastellen sanft und stufenlos einzustellen. |
| `text`, `input_text` | ✅ **Fertig** | `HATextWidget` | **Die Texteingabe.** 2x1 Widget (doppelte Breite). Bei Klick öffnet sich ein Fullscreen-Overlay mit virtueller Bildschirmtastatur zur Eingabe von Zeichenketten. |
| `cover` | ✅ **Fertig** | `HACoverWidget` | **Die Rollladensteuerung.** 2x1 Widget. Bietet drei Schnell-Tasten (Auf, Stop, Ab) sowie einen Slider für die exakte Positionierung in Prozent. |
| `climate` | ✅ **Fertig** | `HAClimateWidget` | **Das Thermostat.** 2x1 Widget. Zeigt Ist- und Soll-Temperatur groß an. Bietet Plus/Minus-Tasten zur Einstellung und einen Button zum Durchschalten des Modus (Heizen, Kühlen, Auto). |
| `vacuum` | ✅ **Fertig** | `HAVacuumWidget` | **Die Staubsaugersteuerung.** 2x1 Widget. Extra Tasten für Start, Stop, Pause und Rückkehr zur Ladestation (Dock). |
| `media_player` | ✅ **Fertig** | `HAMediaWidget` | **Die Mediensteuerung.** 2x1 Widget. Play/Pause-Funktion, Lautstärke-Slider und ggf. Tasten für Vor/Zurück oder Quellenauswahl. |
| `device_tracker`, `person`, `zone` (Karte) | ✅ **Fertig** | `HAMapWidget` | **Die Karte.** Frei skalierbar (Standard 520x340). OpenStreetMap-Karte mit Trackern, Zonen und Wegverlauf; Antippen öffnet das Vollbild. Details siehe 1.7. |
| `fan` | ❌ *Offen* | *Fehlt noch* | **Ventilatoren.** Müsste idealerweise als 2x1 Widget gebaut werden (Kombination aus On/Off, Geschwindigkeits-Slider und Schwenk-Button). |
| `lock` | ❌ *Offen* | *Fehlt noch* | **Smarte Türschlösser.** Fällt aktuell in den Standard-Topf. Bräuchte ein eigenes Widget mit einer Sicherheitsabfrage ("Wirklich öffnen?"), um versehentliche Klicks zu vermeiden. |
| `alarm_control_panel` | ❌ *Offen* | *Fehlt noch* | **Alarmanlagen.** Würde ein Fullscreen-Overlay mit einem Ziffernblock (PIN-Pad) erfordern, um die Anlage (un)scharf zu schalten. |
| `input_datetime`, `time`, `date` | ❌ *Offen* | *Fehlt noch* | **Zeit & Datum.** Erfordert ein Overlay mit LVGL-Rollern (wie bei einem Zahlenschloss), um Uhrzeiten oder Daten exakt einzustellen. |
| `camera`, `image` | ❌ *Offen* | *Zu hoher RAM-Bedarf* | **Kamera-Feeds.** Für einen ESP32 extrem schwer umzusetzen, da Live-JPEG-Dekodierung den Arbeitsspeicher massiv belastet. MJPEG Stream inkl. Audio kann über Babymonitor App eingebunden werden |
| `update`, `water_heater`, `siren`, `valve`, `remote` | ❌ *Offen* | *Spezialfälle* | **Nischen-Entitäten.** Werden aktuell meist vom Fallback (`HALightWidget`) aufgefangen oder ignoriert, wenn keine `tap_action` definiert ist. |

---



### 1.3 On-Device Dashboard-Editor
* **Layout-Engine:** Freies Platzieren von Widgets per Drag & Drop mit 10px-Snap-to-Grid (begrenzt auf die Tab-Breite).
* **Ordner und Bedingungen:** Ordner-Widgets zeigen das erste Kind, dessen Bedingungen erfüllt sind; Sichtbarkeitsbedingungen (AND/OR, `==` `!=` `<` `>` `<=` `>=`) wirken auf jedes Widget.
* **Datensicherheit:** Konfiguration wird atomar gespeichert (temporäre Datei + Umbenennen); eine defekte Datei wird als `/ha_config.bad` gesichert statt überschrieben. Der Web-Import prüft die Datei vollständig, bevor er das Layout ersetzt.
* **Stabile Rendering-Pipeline:** Sicheres Z-Order-Management beim Widget-Editing.
* **Widget-Konfiguration:** Einstellungen für Margin, Alignment, Farben und Icons direkt über Touch-Eingaben und On-Screen-Keyboard. Optionale Skalierung für dynamische Sub-Elemente (z. B. Vacuum-Buttons).
* **Backup/Restore (PSRAM optimiert):** JSON-basierter Export und Import des Layouts über das lokale Web-Portal. Das Speichern großer Konfigurationen wird via Custom Allocator in den 32MB PSRAM ausgelagert, um den internen RAM zu schonen (Out-Of-Memory Schutz).

### 1.4 Datenvisualisierung (Sensor-Charts)
* **Dynamische Graphen:** Rendering von Sensordaten als Area-Charts über LVGL.
* **Smartes UI-Design:** Dynamische LVGL-`recolor`-Einheiten (dezent und kontrastarm) sowie semi-transparente Wasserzeichen-Icons für maximale Lesbarkeit der Sensorwerte in Kachel-Ansichten.
* **Historisierung:** Lokales Array für 50 Messwerte inkl. NTP-Zeitstempel (HH:MM) für die X-Achse.
* **Auto-Scaling:** Skalierung der Y-Achse aus dem sichtbaren Verlauf (wird auch wieder kleiner) mit dynamischem Padding; Werteskalierung passt sich an, sodass auch große Werte (W, lx, ppm) ohne Überlauf dargestellt werden. Manuelle Fixierung von Wertebereichen möglich.
* **Hold-Logik:** Interpolation fehlender Datenpunkte in festen Zeitintervallen (10s) zur Wahrung der Zeitachsen-Integrität.

### 1.5 Audio & Video (Babyphone-Modus & Kamera-Profile)
* **Kamera-Profile (`CameraProfiles`):** Bis zu 6 Profile (NVS `camprof`) – umschaltbar direkt in der Baby-Ansicht (Profil-Pille oben links), unter **Einstellungen → Babyphone** oder im **Web-Setup** (ohne Neustart).
  * **BabyCam (App-API + UDP):** MJPEG-Video über HTTP und unkomprimiertes PCM-Audio (44,1 kHz, 16 Bit, mono) über UDP sowie Push-to-Talk (`BabyCamStarter` + Port 8080/8081).
  * **HTTP MJPEG & HTTP Snapshot:** Beliebige Webcams/Frigate/go2rtc-Quellen per `http://`-URL, wahlweise mit **HTTP Basic Auth** (Benutzer/Passwort oder URL-Auth). `HttpMjpeg` verarbeitet Ströme mit und ohne `Content-Length` (`JpegEndFinder`), `HttpSnapshot` ruft Einzelbilder mit 1–20 fps ab. **HTTPS** ist als Ausbau vorgemerkt.
  * **Fähigkeitsabhängige Oberfläche:** Für Fremdkameras werden BabyCam-spezifische Regler (Zoom, Blitz, Qualität, Auflösung, Akkustand, PTT) automatisch ausgeblendet. Im Overlay wird für Fremdkameras der Hauptstrom im aktuellen Bild-Seitenverhältnis skaliert (keine zweite Overlay-URL nötig).
* **Gekoppelte Tonquelle (je Profil gespeichert, auch im Web-Setup):**
  * **Aus / BabyCam (UDP) / HTTP PCM (WAV/raw) / HTTP AAC (ADTS):** Jedes Kameraprofil speichert seine eigene Tonquelle (inkl. Basic Auth für HTTP-Tonquellen). Gegensprechen (PTT) bleibt vorerst auf `BabyCam (UDP)` beschränkt (`ProfilePttMode` für spätere Erweiterung vorgesehen).
  * Alle Quellen schreiben in denselben Jitterpuffer; die I2S-Hardware fasst nur der Audio-Task an. Eine geänderte Quelle oder ein Profilwechsel startet Video/Ton nahtlos neu.
  * Test für AAC ohne Kamera: `ffmpeg -re -f lavfi -i "sine=frequency=440:sample_rate=44100" -c:a aac -b:a 64k -f adts -listen 1 http://0.0.0.0:8090/test.aac`, dann `http://<PC-IP>:8090/test.aac` mit Format AAC eintragen.
* **Babyphone-Dienst (`BabyService`):** Video, Ton und Kamerasitzung hängen nicht am Bildschirm, sondern an einem Modus: **Aus / Audio / Video / Video+Audio**. Ein Bildschirmwechsel ändert den Modus nicht. Nach einem Neustart ist der Modus „Aus“.
  * Umschalten über die QuickSettings (Zeile „Babyphone“), in der Baby-App (Tippen aufs Bild = Video+Audio an/aus, Audio-Knopf = nur Ton) oder per MQTT.
  * Die Kopfleiste zeigt den laufenden Modus als Symbol rechts neben dem Akku.
  * Push-to-Talk (Gegensprechen) gibt es nur in der Baby-App; danach läuft der Babyton von selbst weiter.
  * Bleibt der Babyton 10 s aus, wird der Wiedergabe-Befehl an die Kamera erneuert (z. B. nach einem WLAN-Abbruch).
* **Video-Overlay (Bild im Bild):** Läuft Video, erscheint es auf Dashboard, Home Assistant und CatMat als verschiebbares Fenster.
  * **Kurz tippen** öffnet die Baby-App, **halten oder ziehen** verschiebt das Fenster, der **Griff unten rechts** ändert die Größe (Breite 200–800 px, Seitenverhältnis bleibt). Lage und Größe werden gespeichert.
  * Es blendet sich automatisch aus bei HA-Dialogen, Tastatur, Bearbeiten-Modus, aufgeklappten Auswahllisten, QuickSettings, Alarm-Popups, abgedunkeltem Bildschirm und Screenshot-Modus. In den Einstellungen wird nicht dekodiert, die Verbindung zur Kamera bleibt aber stehen.
  * Technik: LVGL zeichnet nur Rahmen und Statuszeile; das Bild skaliert der Hardware-Beschleuniger (PPA) direkt in den Bildspeicher, LVGL spart diese Fläche beim Zeichnen aus (`Lvgl_SetReservedArea`).
  * Einstellungen (Baby-App → Zahnrad): Overlay-Bildrate (1–15 fps, Standard 5), Overlay-Auflösung (Standard: kleinste, die die Kamera meldet) und „Overlay-Lage zurücksetzen“.
* **Auflösung je Abnehmer:** Die Baby-App nutzt die eingestellte Kamera-Auflösung, das Overlay seine eigene. Ein Wechsel zwischen beiden startet den Kamerastream neu (~3 s).
* **Kamera-Auflösung (eine Einstellung, zwei Bedienstellen):** In den Einstellungen und im Zahnrad-Dialog der Baby-App steht dasselbe Dropdown (`CamResolutionUi`) mit derselben Einstellung.
  * Angefordert wird bei **jedem Verbindungsaufbau** (Videostart oder neue Kamerasitzung), sobald der erste Kamerastatus dieser Sitzung vorliegt. Liefert die Kamera die Auflösung schon, wird nichts gesendet (kein unnötiger Stream-Neustart).
  * Abgleich mit der Liste der Kamera: die eingestellte, sonst die nächstkleinere, sonst die kleinste. Unter dem Dropdown steht ein Hinweis, wenn die Kamera etwas anderes liefert.
  * Die Liste wird je Kamera-IP gemerkt und ist auch bei ausgeschalteter Kamera wählbar.
  * **Fremde Kameras (HTTP MJPEG / HTTP Snapshot):** Kein babycam-spezifischer Auflösungsabgleich (`hasResolutionApi == false`); das Auflösungs-Dropdown und alle BabyCam-Regler werden ausgeblendet. Im Overlay skaliert Lela OS das Bild anhand der dekodierten Framegröße (`VideoLogic_GetLastFrameSize()`, Rückfall 16:9).
* **Latenz-Modus:** Stauen sich Bilder, wird nur das neueste dekodiert – die Anzeige hängt der Realität nicht hinterher.
* **Sicherheitsventil:** Wird der interne DMA-fähige Speicher knapp (größter Block < 12 KB), pausiert nur das Video („Video pausiert – Speicher knapp“); Ton und Alarme laufen weiter. Hintergrund: Der WLAN-Treiber braucht dort bis zu 7,5 KB am Stück, sonst startet das Gerät neu.
* **Alarmierung:** Baby-Alarm per MQTT weckt das Display, öffnet die Baby-App und startet Video+Audio.

### 1.6 BLE Sensorik (Katzen-Matte & Tracker)
* **BLE-Scanner:** Integriertes GUI zum Suchen und Binden von Bluetooth-MAC-Adressen.
* **Druck-Auswertung:** Gleitende Durchschnittsberechnung (Sliding Window) mit Tara-Funktion zur Drift-Kompensation des Matten-Sensors.
* **Lokaler Alarm:** Optische und akustische Warnungen (Custom I2S Töne) bei Limit-Überschreitungen oder Verbindungsabbruch.
* **Alarme und Mixer:** Lautstärken (Master, UI, Alarm, Baby) im Mixer der QuickSettings. Das Quittieren eines Alarms (erster Druck) ist davon getrennt: Es schaltet Ton und Popup des Alarms ab, nicht den Mixer-Kanal; der zweite Druck setzt den Alarm zurück. Läuft ein Alarm, der auf dem aktuellen Bildschirm keine eigene Anzeige hat, erscheint ein bildschirmfüllendes Popup (auch auf dem HA-Bildschirm).

### 1.7 Karten-Widget (Tracker, Zonen, Wegverlauf)
Zeigt Entitäten mit Koordinaten (`device_tracker`, `person`, Sensoren mit `latitude`/`longitude`) als farbige Marker mit Initialen und `zone.*` als Zonenkreis auf einer OpenStreetMap-Karte – wie die HA-Kartenkarte.

* **Hinzufügen und Import:**
  * Im Bearbeiten-Modus über „Hinzufügen“ → Typ „Karte“ (Vorschläge nur für Entitäten mit Koordinaten).
  * Der HA-Import übernimmt `type: map` mit `entities`, `default_zoom` (bis 20) und `hours_to_show`.
  * Karten sind in Ordnern nicht möglich.
* **Reiter „Karte“ im Bearbeiten-Dialog:**
  * Tracker hinzufügen oder entfernen.
  * Weglänge (Aus, 5 min bis 24 h) und max. Zoomstufe beim Einpassen (12–20).
  * „Veraltet nach Funkstille“ (Aus, 5–60 min, Standard 10).
  * Festen Ausschnitt zurücksetzen.
* **Vollbild (Karte antippen):**
  * **Bedienung:** +/− zoomen (Stufe 20 ist zweifach vergrößert). Ziehen verschiebt die Karte (neu gezeichnet beim Loslassen). „Alle“ passt wieder automatisch ein.
  * **Springe zu …** zentriert auf einen Tracker oder eine Zone.
  * **Antippen eines Markers** zeigt Name, Zustand, Genauigkeit und „Aktualisiert vor …“.
  * **Wischgesten** sind abgefangen: Kein versehentlicher App-Wechsel und keine QuickSettings.
  * **Beim Schließen mit X** übernimmt das Widget den Ausschnitt (Zoom und Mitte) und speichert ihn. Nach „Alle“ passt es wieder automatisch ein.
* **Wegverlauf:**
  * **Darstellung:** Linie in der Trackerfarbe, ältere Teile blasser und schmaler. Im Vollbild zusätzlich die Messpunkte.
  * **Laden (`HaTrackHistory`):** Beim Öffnen des HA-Bildschirms je Tracker in Zeitabschnitten über `history/history_during_period`. Die Länge eines Abschnitts richtet sich nach der gemessenen Datenrate (~256 KB je Antwort, höchstens 5 min, 4 MB je Tracker).
  * **Lücken nachladen:** Nach einem Wiederverbinden oder beim Zurückkehren wird nur die Zeit seit dem Verbindungsende geladen.
  * **Live-Punkte** kommen aus dem laufenden Abo, ohne zusätzlichen Abruf.
  * **Reduktion:** Ein neuer Punkt erst ab halber GPS-Genauigkeit Abstand.
* **Funkstille:** Meldet ein Tracker länger nichts oder liefert er keine Position (z. B. außer Reichweite), erscheint er **halbdurchsichtig** an der letzten bekannten Position. Sein Weg wird dort unterbrochen statt quer verbunden. Die Infobox zeigt „Zuletzt gesehen vor …“.
* **Tipp:** Für die Karte den `device_tracker` einer Integration verwenden, nicht Diagnose-Sensoren mit großen Attributen. Das Log meldet Entitäten mit mehr als 4 KB je Zustand (`[HA-Verlauf] Tipp: …`).
* **Kacheln (`MapTileService`):**
  * Über HTTPS von `tile.openstreetmap.org`, mit eigenem User-Agent und Quellenhinweis gemäß OSM Tile Usage Policy.
  * Abruf nur für sichtbare Kacheln, in einer Hintergrund-Task mit niedriger Priorität, die sich im Leerlauf beendet.
  * **Zwischenspeicher:** 56 dekodierte Kacheln im PSRAM; dazu im Flash (`/tiles`, max. 2 MB, mindestens 7 Tage gültig), sodass sie nach einem Neustart sofort da sind.
  * Bei knappem DMA-Speicher pausiert der Abruf („Karte pausiert – Speicher knapp“). Video und WLAN haben Vorrang.

### 1.8 Einstellungen & Farbschema
* **Aufbau:** Bestehende Topbar oben, links eine Seitenleiste mit fünf Bereichen (Katzenmatte, Babyphone, Verbindungen, Anzeige, System) – farbige Symbol-Kacheln wie auf dem Dashboard, darunter ein Live-Status („Matte verbunden“, „WLAN – MQTT“). Rechts Karten mit Zeilen: Titel, Beschreibung oder Status-Chip, Bedienelement.
* **Unterseiten statt Popups:** Kamera-Profile (bis zu 6 Profile inkl. BabyCam-Suche, HTTP MJPEG/Snapshot, Basic Auth und gekoppelter Tonquelle), Tonquelle, WLAN-Netz, Web-Setup (QR-Code), Bluetooth-Suche für Matte/Kippy, Diagnose und Bildschirmfoto öffnen sich in der Inhaltsfläche, mit „‹ Bereich“ zurück und „Verwerfen/Übernehmen“. Die Bildschirmtastatur schiebt das Eingabefeld in den sichtbaren Bereich.
* **Seiten mit „Übernehmen“:** Die Leiste mit Verwerfen/Übernehmen steht fest unter dem scrollenden Inhalt (`SettingsUi::actions`) und ist damit immer sichtbar. Die Bausteine merken sich, ob seit dem Aufbau ein Bedienelement verändert wurde (`hasUnsavedChanges`; `markDirty` für Listen-Auswahlen, `setTransient` für Schalter ohne zu speichernden Wert). Wer eine solche Seite mit Änderungen verlässt – Seitenleiste, Zurück-Link, Kopf „Einstellungen“, Wischgeste –, bekommt die Rückfrage „Änderungen verwerfen?“ (`SettingsUi::confirm`, `Settings_Navigate`/`ViewSettings::requestLeave`). Keine Rückfrage nach dem Speichern, beim Knopf „Verwerfen“ (`Settings_DiscardCb`) und wenn das Gerät selbst den Bildschirm wechselt (Alarm).
* **Kamerasuche in der Baby-Ansicht:** Die Baby-Einstellungen (Zahnrad in der Baby-Ansicht) haben den Knopf „Kamera suchen“ – dieselbe Suche wie auf der Seite Kamera-Verbindung (`CameraScanner`). Übernommen wird über `BabyService_SetCameraIp`: eine Einstellung (NVS `strIp`), zwei Zugänge; der Videoempfang wird sofort mit der neuen Adresse neu aufgebaut.
* **WLAN-Netz:** Liste der gemerkten Netze: verbinden, Priorität mit den Pfeilen ändern, „Bearbeiten“ (Unterseite „Netz bearbeiten“: feste IP, vergessen). Jeder Knopf wirkt sofort, deshalb hat die Seite keine Leiste mit „Übernehmen“. Ein weiteres Netz wird auf der Unterseite „Neues Netz“ eingetragen – per Suche („In der Nähe“), per QR-Code vom Handy (Kamera, siehe 1.10) oder von Hand – und dort mit „Verbinden“ bestätigt. Der Wechsel meldet sich ohne Neustart neu an (`WifiConnect_SwitchTo`); gemerkt wird ein Netz erst nach erfolgreicher Verbindung.
* **Neustart** mit Rückfrage im Knopf (zweimal tippen), kurz stromlos damit der Ton sicher geht (siehe [Audio-Fix](ENGINEERING_NOTES.de.md#19-audio-fix-stummer-lautsprecher-nach-warmstart)), **Bildschirmfoto im Browser** als sichtbares Werkzeug unter System.
* **Diagnose:** Live-Werte (Bluetooth, Netzwerk, Alarm) und der letzte Start (Kalt-/Warmstart, Reset-Grund, Abstürze seit Kaltstart). Mit `DIAG_TEST_TOOLS` (DebugFlags.h) zusätzlich Reset-Knöpfe für die Audio-Kette – Codec ES8388, I2S im ESP32-P4, Mikrofon-ADC ES7210, Verstärker NS4150B, USB-Pads GPIO26/27 oder alles nacheinander (`AudioCodecTab5`, Registerauszug vorher/nachher im seriellen Monitor, danach Testton) – und „Absturz auslösen“ (zweimal tippen).
* **Tastentöne (`UiSound`):** Alle Bedienelemente klicken einheitlich – Einstellungen, Schnelleinstellungen, Baby-Einstellungen und HA-Dialoge. Regler klicken beim Anfassen und beim Loslassen, während des Schiebens bleiben sie still (wie bei iOS/Android; Lautstärkeregler spielen beim Loslassen eine Hörprobe).
* **Start-Jingle (`BootJingle`):** „Mrrp? + Spieluhr“ – ein kurzer Kätzchen-Gruß (Ton steigt mit Schnurr-Triller an und fällt fragend ab), dann antwortet eine Spieluhr (E6, G6, Schlussklang C6 + G6). Sinus mit wenigen Obertönen und Hüllkurven statt Rechteck; einmal als PCM berechnet (1,4 s, 24 kHz, 67 KB PSRAM, wenige ms) und mit einem `playRaw()` auf dem UI-Kanal gespielt.
* **Mehrsprachigkeit (DE/EN) & Latin-1-Schriften (`I18n`):** Vollständige Laufzeit-Sprachumschaltung zwischen **Deutsch** und **Englisch** unter *Einstellungen → Anzeige → Sprache* (NVS `lela_i18n`), inkl. Home-Assistant-App, Diagnosewerkzeugen (`DIAG_TEST_TOOLS`), Video-Statusmeldungen und Web-Setup (`?lang=de|en`). Ein Sprachwechsel baut die Oberfläche sofort ohne Neustart neu auf. Alle UI-Schriften (`lv_font_montserrat_12..48`, erzeugt über `tools/generate_fonts.py`) enthalten neben ASCII auch Latin-1-Umlaute (`ä/ö/ü/ß`, `Ø`, usw.) und LVGL-Symbole.
* **Farbschema (`UiTheme`):** Dunkel, Hell oder Automatisch (07–20 Uhr hell). Farben werden nach Rolle abgefragt (Hintergrund, Karte, Text, Akzent …); beim Wechsel wird die Ansicht einmal neu aufgebaut. Alarmfarben, Kachelfarben, HA-Zustandsfarben und Kartenkacheln bleiben gleich.
  * Stand: Alle Ansichten nutzen das Schema (Einstellungen, Dashboard, Schnelleinstellungen, Baby-App, Katzenmatte, HA-App samt Widgets und Dialogen), jeweils mit der Topbar im Schema.
  * **HA-App (`HaTheme`):** Kacheln im hellen Schema: „an“ leicht in der Widget-Farbe getönt, „aus“ neutral grau. Widget-Farben werden als Dunkel-Wert gespeichert (`color_on`/`color_off` wie bisher, keine Migration); im hellen Schema gilt die Gegenfarbe – für die 23 Palettenfarben und die Standardfarben der Widget-Typen als festes Paar (bunte Farben mit Kontrast ≥ 3:1 auf Weiß), für alle anderen berechnet. Die Farbwahl zeigt die Gegenfarbe als Streifen unter jeder Kachel.
  * Die Gegenfarbe für eigene Farben lässt sich global (Einstellungen › Anzeige › „Gegenfarben im hellen Schema“) und je Widget (Bearbeiten › Anzeige, JSON `color_adapt: false`) abschalten; dann gilt die gewählte Farbe in beiden Schemata. Standardfarben passen sich immer an. Stopp-/Löschen-Rot, farbige Aktionsknöpfe und die Kartenansicht bleiben gleich.
  * Sofort neu aufgebaut werden Einstellungen, Dashboard und Katzenmatte; Baby-App und HA-App übernehmen einen Wechsel beim nächsten Öffnen (ein Neuaufbau dort würde laufende Streams bzw. die HA-Ansicht unterbrechen).
  * Signalfarben (Kippy nah/mittel/fern, HA-Tracker zuhause/unterwegs) laufen über die Rollen OK/Hinweis/Gefahr, damit sie auch auf hellem Grund lesbar bleiben.
* **Technik:** Nur die sichtbare Seite existiert als LVGL-Objekte; gemeinsame Stile (`SettingsUi`) statt Einzelstilen je Objekt; flach (keine Schatten, Verläufe, Animationen), weil jeder volle Neuaufbau auf dem Tab5 0,3–0,5 s kostet.
* **Schneller LVGL-Flush (`PanelBlit`, Schalter `LVGL_FAST_FLUSH`):** Messung beim Scrollen in den Einstellungen (16.11.2026): 110–220 ms je Bild über zwei Drittel der Fläche, davon 75–115 ms für das Übertragen ins hochkant liegende Panel. Ursachen im Weg über `M5.Display.pushImage`: allgemeines, gedrehtes Kopieren über Funktionszeiger je Zielzeile, und nach jedem Streifen ein Cache-Abgleich über fast den ganzen Bildspeicher (ein Streifen ist dort ein schmales, hohes Band). `PanelBlit` kopiert direkt und gedreht in denselben Speicher (`PanelBlitCopy.h`, am PC gegen die Abbildung von M5GFX getestet: `tools/tests/panel_blit`) und gleicht den Cache einmal je Bild ab. Weiter CPU-Schreiben ohne PPA/2D-DMA – der Panel-Patch bleibt gültig. Ein Selbsttest gegen M5GFX (zwei Testmuster) bestimmt beim ersten Bild Lage und Bytefolge; passt nichts, bleibt es beim Weg über M5GFX. `[Perf]`-Zeilen (`PERF_PROFILE`) zeigen Flush und Abgleich getrennt.
* **Dongle-Suche bremst die Oberfläche nicht mehr (`tools/patch_usbhostserial.py`):** Messung 16./17.11.2026: Ohne eingesteckten Katzenmatten-Dongle sucht die Bibliothek USBHostSerial in Dauerschleife (acht Chip-Varianten, je eine C++-Ausnahme, ~1 s je Runde, dann 0,5 s Pause). Solange die Suche lief, brauchte jedes Bild das 1,5-Fache (Einstellungen 142 statt 98 ms) – sichtbar als Scrollen in zwei Geschwindigkeiten. Der Eingriff lässt den Task nur suchen, wenn am USB-Host überhaupt ein Gerät angemeldet ist; mit Dongle bleibt der Ablauf unverändert.
* **HA-Kacheln im PSRAM (`HAWidget::operator new`):** Die Kachel-Objekte (gut hundert, je rund 1 KB) lagen im internen RAM. Mit HA-App und Video zugleich blieben dort nur 53–58 KB frei, größter DMA-Block 9–11 KB – das Sicherheitsventil pausierte das Video ("Speicher knapp"). Jetzt 162 KB frei, größter Block 117 KB; auch die Zerstückelung nach dem Verlassen der HA-App ist weg.
* **Video ohne Anzeige wird direkt verworfen (Nebenweg in `videoNetTask`):** Zeigt niemand ein Bild (Einstellungen, Dialoge), bleibt die Verbindung zur Kamera bestehen, die Bilder gehen aber ungelesen vom Socket in einen kleinen Wegwerfpuffer – kein Kopieren ins PSRAM, kein Wecken des Decoder-Tasks. Beim Zurückkehren ist das nächste Bild der Kamera sofort da.
* **Helligkeit an einer Stelle, Untergrenze der Hardware (`DisplayBrightness`):** Befund 17.11.2026: Das Display lässt sich nicht dunkel stellen – unter rund 35–40 % Einschaltdauer des Hintergrundlichts ändert sich die Helligkeit nicht mehr, nur 0 schaltet aus. Das ist die Hardware des Tab5 (GPIO 22 schaltet den EN-Eingang des Wandlers ME2212; eigener Test auch mit 5 kHz ohne Wirkung; gleicher Befund mit ESPHome in `m5stack/esphome-yaml`, Issue 117). Der Regler (1–100 %) wird deshalb linear auf den wirksamen Bereich abgebildet (Stufe 90–255, `DisplayBrightnessCurve.h`, PC-Test `tools/tests/display_brightness`) – kein toter Bereich mehr. Die Umrechnung stand vorher an fünf Stellen und liegt jetzt in einem Modul; eine alte Einstellung wird auf gleiche Helligkeit umgerechnet (alt 80 % → neu 69 %). Logzeile je Loslassen: `[Display] Helligkeit … -> Stufe …/255`.

### 1.10 Kamera – QR-Codes für die WLAN-Einrichtung
Die eingebaute Kamera (SC2356 = SC202CS, 2 MP, MIPI-CSI 1 Lane) soll WLAN-QR-Codes (`WIFI:S:…;T:…;P:…;;`) lesen. Umsetzung als eigenes Modul `CameraTab5` auf den IDF-Treibern, die Arduino 3.2.1 schon mitbringt (`esp_driver_cam`, `esp_driver_isp`) – ohne Versionswechsel; die Startsequenz des Sensors stammt aus Espressifs `esp_cam_sensor` (Apache-2.0).
* **Hardware:** SCCB = I2C-Systembus (G31/G32), Adresse 0x36, Chip-ID 0xEB52 in 0x3107/0x3108; Reset `CAM_RST` an Expander U6 P6; Takt 24 MHz an G36 über den Takt-Ausgang des ESP32-P4 (SPLL 480 MHz / 20). LEDC wie im M5Stack-Demo geht hier nicht: Arduino stellt die globale LEDC-Taktquelle für die Hintergrundbeleuchtung auf XTAL (40 MHz), damit sind 24 MHz nicht erreichbar.
* **Bildweg:** Sensor RAW8 (Bayer BGGR) 1280×720 30 fps, MIPI 1 Lane 576 Mbit/s → CSI → ISP (Demosaic → RGB565) → DW-GDMA (nicht der 2D-DMA mit dem Hänger) in zwei Bildpuffer im PSRAM (je 1,8 MB) plus Reservepuffer des Treibers. Vergeben wird nie der Puffer, den gerade jemand liest, und nie der eben fertige; ist keiner frei, entfällt das Bild. Startsequenz des Sensors in `CameraTab5Sc202cs.h`. Weißabgleich „Grauwelt“: Rot/Blau-Verstärkung in der Farbkorrektur-Matrix (CCM) des ISP, aus jedem 6. abgeholten Bild gedämpft nachgeführt (ohne den Abgleich starker Grünstich). Gemessen: Kamera ~24 Bilder/s, Vorschau ~7 Bilder/s, kein Displayflackern.
* **Ausrichtung:** Der Sensor ist um 180° gedreht eingebaut (`CAMERA_UPSIDE_DOWN`). Gedreht wird erst bei der Anzeige, nicht über die Spiegel-Register des Sensors – die verschieben das Bayer-Raster und damit die Farben. Die QR-Erkennung braucht keine Drehung.
* **Belichtungsautomatik (`CameraExposure`, in `CameraTab5`):** Der Sensor lief zuerst mit fester Belichtung (1/30 s, Verstärkung 1). Jetzt werden Belichtungszeit (Register 0x3e00–02) und Verstärkung (0x3e06/07/09, analog zuerst) aus dem fertigen Bild nachgeführt – wie der Weißabgleich beim Abholen der Bilder, ohne eigenen Task. Messgröße ist das 95. Perzentil der Helligkeit (Ziel 200 von 255) statt des Mittelwerts: Ein Handy-Bildschirm mit QR-Code vor dunklem Hintergrund brennt so nicht aus. Ab 10 ms rastet die Belichtungszeit auf Vielfache von 10 ms (kein Streifenlaufen unter 50-Hz-Kunstlicht), den Rest gleicht die Verstärkung aus (höchstens 16-fach). Die letzte Einstellung bleibt über Stop/Start erhalten. Die Rechnung ist vom Sensor getrennt und am PC getestet (`tools/tests/camera_exposure`, inkl. Einschwingen an einem Sensormodell); die Kamera-Vorschau zeigt Zeit, Verstärkung und gemessene Helligkeit.
* **Anzeige (`ViewCameraPreview`):** Vollbild-Ebene, 640×360 in Software verkleinert (ohne PPA/2D-DMA), wahlweise als Spiegelbild, mit Hinweistext; `onFrame` reicht jedes Bild an einen Verbraucher weiter. Diagnose › Kamera › „Vorschau“ zeigt zusätzlich Bildraten und Weißabgleich.
* **QR-Leser (`QrScanner`):** quirc in einem Hintergrund-Task (Kern 0, Priorität 2, 20 KB Stapel nur während des Scannens). Ein Bild wird nur angenommen, wenn der Task frei ist, dann in Graustufen (BT.601) in den quirc-Puffer gerechnet; sonst verworfen. Gespiegelte Codes werden über `quirc_flip` ebenfalls gelesen.
* **WLAN-Code (`WifiQr`):** `WIFI:T:…;S:…;P:…;H:…;;` mit Schutzzeichen (`\;` `\,` `\:` `\\` `\"`), Anführungszeichen werden entfernt, `nopass` ohne Passwort.
* **Bedienung:** Einstellungen › Verbindungen › WLAN-Netz › „Per QR-Code“ › „Scannen“ → Kamerabild als Spiegelbild → erkannter Code füllt Name und Passwort aus (Hinweis „Übernommen“), das Passwort lässt sich mit „Passwort anzeigen“ prüfen, verbunden wird erst mit „Verbinden“.
