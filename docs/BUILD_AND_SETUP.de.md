# LeLa OS: Hardware, Build und Einrichtung

[Zurück zum README](../README.md) · [Build, Test & Debugging](BUILD_AND_TEST_GUIDE.de.md) · [Funktionen im Detail](FEATURES.de.md) · [Fehleranalysen und Schutzmechanismen](ENGINEERING_NOTES.de.md)

## 2. Hardware-Voraussetzungen

* **Basis-Gerät:** M5Stack Tab5 (ESP32-P4)
* *(Optional)* BLE-Tracker ("Kippy")
* *(Optional)* IP-Kamera oder ein ausgemustertes Smartphone mit der App [BabyCam](https://play.google.com/store/apps/details?id=com.arjonasoftware.babycam) für den MJPEG- und Audio-Stream.
* *(Optional)* BLE-fähige Drucksensormatte
  * *Hinweis zur Sensormatte:* Details zur Hardware und zum BLE-Protokoll der Matte sowie das aktuelle ESP32-Gateway finden sich im Repository [catmat_gateway](https://github.com/IamDiesel/catmat_gateway). Der frühere Repeater liegt im [CatMat-Repository](https://github.com/IamDiesel/CatMat/tree/main/bt_repeater).
* *(Optional)* [LilyGO T-Dongle S3](https://github.com/Xinyuan-LilyGO/T-Dongle-S3) als Bluetooth-Coprozessor, Firmware im Repository [T-Dongle-S3-bt-coprocessor](https://github.com/IamDiesel/T-Dongle-S3-bt-coprocessor).

---

## 3. Ordnerstruktur

Der Quellcode ist modular in folgende Hauptbereiche unterteilt:

* `src/config/`: Systemweite Konstanten, globale Variablen, Mehrsprachigkeit (`I18n.h/.cpp`) und Zugangsdaten (`secrets.h`).
* `src/doc/`: Zusätzliche Dokumentationen und Setup-Hinweise.
* `src/gui/`: Die vollständige LVGL-Benutzeroberfläche.
  * `core/`: Haupt-Views (Dashboard, Settings, Topbar, QuickSettings, Alarm-Popups), Video-Overlay (`ViewVideoPip`), Kamera-Vorschau (`ViewCameraPreview`, Test) und `GuiManager`; Farbschema `UiTheme`, Tastentöne `UiSound`, Einstellungs-Bausteine `SettingsUi` und die Seiten `SettingsPage*.cpp`.
  * `map/`: Wiederverwendbare Kartenansicht `MapView` (Kacheln, Marker, Wege, Ausschnitt) ohne HA-Bezug.
  * `ha/`: C++ LVGL-Integration für Home Assistant; Farben im Schema über `HaTheme` (Kachel-Rollen, Paletten-Gegenfarben).
    * `HaWidgets/`: Modulare Widget-Klassen (Base, Light, Sensor, Vacuum, Media, Map).
    * `HaDialogs/`: Gekapselte UI-Popups (Edit, Add, Light, Vacuum, ColorPicker) und die `UIHelper`-Factory für sauberen LVGL-Code.
  * `baby/` & `cat/`: Spezialisierte Ansichten für die Video/Audio- und Sensor-Überwachung.
* `src/ha/`: Logik für die Home Assistant WebSocket-Kommunikation, JSON-Parsing und Config-Management (`HaConfigLogic`), Positionsverlauf der Karte (`HaTrackHistory`).
* `src/map/`: Kartenkacheln: Projektion (`MapProjection`), PNG-Dekoder (`MapPngDecoder`), Flash-Speicher (`MapTileStore`) und Abruf-Dienst (`MapTileService`, Konstanten in `MapTileConfig.h`).
* `src/media/`: Babyphone-Dienst (`BabyService`, Modus und Zustand), Kameraprofile (`CameraProfiles`), URL-/Basic-Auth-Parser (`HttpUrl`), Video (`VideoLogic`, `VideoDecoder`, `VideoFrameFetch`), Audio (`AudioStreamLogic`, Start-Jingle `BootJingle`, Codec-Diagnose `AudioCodecTab5`), Kamera (`CameraTab5`) und QR-Leser (`QrScanner`) und Kamera-Steuerung (`BabyCamApi`).
* `src/system/`: Hardwarenahe Logik (BLE-Scanning, MQTT, WLAN-Handling inkl. WLAN-QR-Codes `WifiQr`, lokaler Webserver und LVGL-Treiber-Initialisierung).
* `lib/`: Eingebettete Fremdbibliotheken (`libhelix-aac`, `quirc`), jeweils mit eigener `README.md` zu Herkunft und Lizenz.
* `tools/`: Build-Skripte (`patch_m5gfx.py`, `patch_usbhostserial.py`), Font-Generator (`generate_fonts.py` für Latin-1 Montserrat), USB-Fernsteuerung (`diag/lela_remote.py`) und PC-Tests unter `tools/tests/` (Aufruf steht im Kopf jeder Testdatei).
* `BabyCamStarter/`: Eigenständige Android-Hilfsapp für das Kamera-Handy (Fernstart von `com.arjonasoftware.babycam` über Port `8082`, siehe `BabyCamStarter/README.md`).
* `baby_cam_api_RE/`: Notizen zur Schnittstelle der BabyCam-App (`api_RE.md`).
* `python_find_BabyCam_ip/`, `python_retrieve_ha_dashboard/`, `python_lvgl_mdi_icon_studio/`: Python-Hilfswerkzeuge für den PC.
* `home_assistant_script/`: Home-Assistant-Skript für die Segmentreinigung mit Valetudo.

---

## 4. Software & Abhängigkeiten

Das Projekt wird mit **PlatformIO** (Framework: Arduino) kompiliert. Alle erforderlichen Bibliotheken werden automatisch über die `platformio.ini` geladen.

* **Plattform:** `pioarduino/platform-espressif32` (Branch/Version `#54.03.21`)
* **Board:** `esp32p4` (`esp32-p4-evboard`)

**Verwendete Haupt-Bibliotheken:**
Die Versionen von LVGL, M5GFX und M5Unified sind **bewusst exakt festgelegt**: andere Kombinationen führten zu Displayflackern. Nicht ohne Test aktualisieren.

* **`lvgl/lvgl`** (`8.3.11`): Grafik-Engine, konfiguriert über die lokale `lv_conf.h` (Speicher im PSRAM).
* **`m5stack/M5GFX`** (`0.2.19`) und **`m5stack/M5Unified`** (`0.2.13`): Hardware-Abstraktion für Display, Touch, Akku und I2S-Audio.
* **`tobozo/LGFX_PPA`** (`0.2.2`): Hardware-Bildverarbeitung (PPA) des ESP32-P4 für das Video.
* **`bblanchon/ArduinoJson`** (`7.4.3`): JSON-Parsing, große Dokumente mit PSRAM-Allocator (`HaPsramAllocator`).
* **`gilmaimon/ArduinoWebsockets`** (`0.5.4`): Home Assistant WebSocket.
* **`knolleary/PubSubClient`** (`2.8.0`): MQTT.
* **`bertmelis/USBHostSerial`** (Git, Commit `3608e9a`, Version 0.2.0): USB-CDC zum BLE-Coprozessor (T-Dongle S3).
* **`lib/libhelix-aac`** (eingebettet): AAC-Decoder (Helix, RealNetworks) für Babyphone-Ton per HTTP. Unverändert aus ESP8266Audio, Commit `e1f2a1a` – Herkunft, Lizenz (RPSL/RCSL) und Aktualisierung in `lib/libhelix-aac/README.md`.
* **`lib/quirc`** (eingebettet): QR-Code-Erkennung (Daniel Beer, ISC-Lizenz), unverändert aus github.com/dlbeer/quirc, Commit `f2e4271` (28.10.2026). Mit `QUIRC_FLOAT_TYPE=float` gebaut. Herkunft und Aktualisierung in `lib/quirc/README.md`.

Seit v2.0.0 sind **alle** Bibliotheken exakt gepinnt (Git-Bibliotheken auf einen Commit), damit ein Neubau auch später dieselben Stände zieht. Die Babyphone-Audioausgabe läuft direkt über M5Unified. Von `ESP8266Audio` wird nur noch der AAC-Decoder genutzt, eingebettet unter `lib/` – die Bibliothek selbst ist entfernt (ihre Ausgabeklasse griff an der I2S-Hardware vorbei).

---

## 5. Installation & Build-Prozess

### 5.1 Projekt vorbereiten
1. Repository klonen: `git clone https://github.com/IamDiesel/Lela.git`
2. Das Projekt in VSCode mit installierter **PlatformIO**-Erweiterung öffnen.
3. Die Datei `src/config/secrets_dummy.h` duplizieren und in `src/config/secrets.h` umbenennen.
4. In der neuen `secrets.h` den **Home Assistant Long-Lived Access Token** eintragen. *(Diesen erhält man in Home Assistant unter Profil -> Sicherheit -> Langlebige Zugangs-Token).*

### 5.2 Workarounds & Bugfixes anwenden
Aufgrund spezifischer Abhängigkeiten im Espressif/PlatformIO Ökosystem für den ESP32-P4 ist vor dem ersten Kompilieren **eine** manuelle Anpassung nötig (einmal je Rechner):

1. **Python Click-Modul Downgrade (PlatformIO Bug):**
   Das `esptool` dieser Plattform verträgt sich nicht mit `click` ab Version 8.2 – der Upload bricht dann mit `TypeError: ... get_metavar() missing 1 required positional argument: 'ctx'` ab. Im VS Code Terminal:
   
       C:\Users\<DeinNutzername>\.platformio\penv\Scripts\pip.exe install "click==8.1.8"
   
   (Jede 8.1.x-Version funktioniert.)

Automatisch beim Build und **ohne** Handarbeit:
* `tools/patch_usbhostserial.py` (in `extra_scripts`): lässt die USBHostSerial-Bibliothek nur dann nach dem Dongle suchen, wenn ein USB-Gerät angemeldet ist (sonst bremst die Dauersuche die Oberfläche). Legt beim ersten Lauf eine `.orig`-Sicherung an.
* `tools/patch_m5gfx.py` (in `extra_scripts`): schaltet in M5GFX die DMA2D-Nutzung des DSI-Panels ab (`use_dma2d = false`), da sich der 2D-DMA-Controller auf Silizium v1.3 sonst aufhängt. Legt beim ersten Lauf eine `.orig`-Sicherung an.
* `src/system/Dma2dGuard.c` mit `-Wl,--wrap=dma2d_hal_…_reset_channel`: ersetzt das unbegrenzte Warten im Kanal-Reset des Treibers durch eines mit Zeitlimit.
* `src/system/I2sRxStartGuard.c` mit `-Wl,--wrap=i2s_channel_enable`: prüft vor dem Start des Mikrofons mit Zeitlimit, ob die I2S-Hardware quittiert, statt im Treiber unbegrenzt zu warten.

Die frühere Anpassung „`AudioOutputPDM.cpp` löschen“ entfällt seit v2.0.0 (Bibliothek `ESP8266Audio` entfernt).

### 5.3 Kompilieren
Nach den Vorbereitungen kann das Projekt regulär über PlatformIO gebaut (`Build`) und per USB geflasht (`Upload`) werden. Das PSRAM und die Custom-Partition (`default_16MB.csv`) sind bereits in der `.ini` vorkonfiguriert.

---

## 6. Ersteinrichtung (Web-Setup)

Wenn das Gerät zum ersten Mal startet (oder sein konfiguriertes WLAN nicht findet), wechselt es in den Setup-Modus.

1. Das Display zeigt ein WLAN-Netzwerk namens `Lela-Setup` an, sowie ein automatisch generiertes Passwort.
2. Verbinde ein Smartphone oder einen PC mit diesem Netzwerk.
3. Rufe im Browser `http://192.168.4.1` auf.
4. Über die Weboberfläche können nun alle Zugangsdaten eingetragen werden:
   * Lokales WLAN – mit „Passwort anzeigen“ und einer Auswahlliste **gespeicherter Netze**. Jedes Netz, mit dem sich das Gerät erfolgreich verbunden hat, wird samt Passwort gemerkt (bis zu 8, NVS-Bereich `wifinets`). Die Auswahl füllt SSID und Passwort; „Ausgewähltes Netz vergessen“ entfernt einen Eintrag. Die Werkseinstellung löscht alle.
   * Optional eine **feste IP-Adresse** (IP, Gateway, Subnetzmaske, DNS) statt DHCP. Der Start ist damit ca. 2 s schneller. Die Adresse vorher im Router fest für das Gerät reservieren. Ungültige Angaben werden nicht übernommen (es bleibt bei DHCP).
   * IP und Port von Home Assistant
   * MQTT-Broker (IP, Port, Benutzer, Passwort)
   * **Sprache & Kamera-Profile (ohne Neustart):** Oben im Portal lässt sich direkt zwischen Deutsch und Englisch (`?lang=de|en`) umschalten. Unter **Kamera-Profile** können bis zu 6 Profile angelegt, bearbeitet, aktiviert und gelöscht werden (`BabyCam`, `HTTP MJPEG`, `HTTP Snapshot`, Basic Auth, Snapshot-Fps und jeweils gekoppelte Tonquelle; `HTTPS` als Ausbau vorgemerkt). Änderungen an Profilen werden sofort per HTTP-Redirect aktiv – ein Neustart ist dafür nicht nötig.
   * MAC-Adressen der Bluetooth-Peripherie

   **Rückfall auf `secrets.h`:** Die Felder zeigen nur, was im Gerät gespeichert ist. Ein leeres Feld bedeutet „Standard aus `secrets.h`“ – der Platzhalter nennt ihn. Wird ein Feld geleert und gespeichert, gilt wieder `secrets.h`. Das betrifft HA, MQTT, Kamera und MAC-Adressen.
5. Nach dem Speichern startet das Display neu und verbindet sich automatisch mit der Infrastruktur.

**Später aus den Einstellungen** (Verbindungen › Web-Setup): „Im Heimnetz“ (Tablet bleibt im WLAN) oder „Eigenes Setup-WLAN“ (wie oben). Das Setup läuft nur, solange die QR-Seite offen ist: „Beenden“, „‹ Verbindungen“, ein anderer Bereich oder das Verlassen der Einstellungen beenden es **ohne Neustart**; aus dem Setup-WLAN meldet sich das Tablet wieder im Heimnetz an. Ohne Eingabe endet es nach 5 Minuten. Bluetooth, Alarme und Anzeige laufen währenddessen weiter. Ausnahme Ersteinrichtung ohne gespeichertes WLAN: Dann bleibt das Setup-WLAN bestehen, weil es der einzige Zugang ist.

---

## 7. Eigene Icons generieren (Icon Studio)
Im Verzeichnis `python_lvgl_mdi_icon_studio` liegt ein Python-Tool (`iconConverter.py`), mit dem die LVGL-Icon-Datei (`lela_icons.c`) komfortabel um eigene Material Design Icons erweitert werden kann.

<img width="1144" height="827" alt="image" src="https://github.com/user-attachments/assets/6187b960-2d38-4d36-ad63-866d4d1e6975" />

### 7.1 Schriftarten neu erzeugen (Latin-1 Montserrat)
Die eingebetteten LVGL-Schriften (`src/gui/fonts/lv_font_montserrat_{12,14,16,20,24,28,36,48}.c`) werden über `tools/generate_fonts.py` per `npx lv_font_conv` generiert. Sie enthalten ASCII (`0x20-0x7F`), den kompletten Latin-1-Supplement-Bereich (`0xA0-0xFF` inkl. `ä/ö/ü/ß`) sowie alle in LeLa OS genutzten FontAwesome/LVGL-Symbole.

### Vorbereitungen
Damit das Skript funktioniert, müssen folgende Abhängigkeiten auf dem PC installiert sein:

* **Node.js** (wird für das LVGL-Font-Tool `npx` benötigt).
* **Python 3** inkl. der Bibliothek `PyQt5`.
  * Installation via Terminal: `pip install PyQt5`

**Lade die Font- und CSS-Dateien herunter:**
1. Gehe auf das Repo [Templarian/MaterialDesign-Webfont (master)](https://github.com/Templarian/MaterialDesign-Webfont).
2. Lade die Datei `materialdesignicons-webfont.ttf` (aus dem Ordner `fonts`) herunter.
3. Lade die Datei `materialdesignicons.css` (aus dem Ordner `css`) herunter.
4. Lege beide Dateien direkt in denselben Ordner wie das `iconConverter.py` Skript.

### Icons kompilieren
1. Führe das Skript aus: `python iconConverter.py`
2. Es öffnet sich eine Benutzeroberfläche (Lela OS - Icon Studio). Wähle dort die gewünschten Icons aus.
3. Nach dem Bestätigen generiert das Skript über `npx lv_font_conv` vollautomatisch eine neue C-Datei (`lela_icons.c`).
4. Ersetze die bestehende `lela_icons.c` im Projekt (`src/gui/fonts/`) durch die neu generierte Datei.
