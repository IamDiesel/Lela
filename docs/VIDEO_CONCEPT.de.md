# LeLa OS: Videokonzept (Modi, Overlay, Auflösung & Bildabruf)

[Zurück zum README](../README.md) · [Funktionen im Detail](FEATURES.de.md) · [Fehleranalysen](ENGINEERING_NOTES.de.md)

Dieses Dokument beschreibt das Gesamtkonzept der Videowiedergabe auf dem M5Stack Tab5 (ESP32-P4) für die drei Darstellungsmodi (**Normalmodus**, **Vollbildmodus**, **Overlaymodus**), die automatische Ausblendung und Wiederherstellung des Overlays, die Auflösungsverhandlung mit der BabyCam sowie die beiden Bildabrufverfahren (**Strom** und **Einzelabruf**).

---

## 1. Überblick & Architekturprinzipien

Die Videowiedergabe trennt vier unabhängige Schichten voneinander. Dadurch bleiben Modus, Darstellungsziel, Kamera-Auflösung und Transportweg sauber entkoppelt:

1. **Babyphone-Modus (`BabyMode` in `src/media/BabyService.h`):** `Off`, `AudioOnly`, `Video`, `VideoAudio`. Er bestimmt, ob grundsätzlich Video und/oder Ton gewünscht sind (`BabyService_SetMode()`). Während des Web-Setups (`webSetupMode > 0 || pendingWebSetupMode > 0`) ruht der Dienst vorübergehend (`suspended()`), behält den gewählten Modus aber bei.
2. **Ausgabeziel (`VideoOutput` in `src/media/VideoLogic.h`):** `None`, `BabyView` oder `Pip`. Gesteuert wird es durch `BabyService` aus dem Zustand von Oberfläche, Display und Speicherventil (`outputFor()`).
3. **Kamera-Auflösung (`reconcileResolution()` in `src/media/BabyService.cpp`):** Da die BabyCam zu jedem Zeitpunkt nur genau eine globale Kameraauflösung hat (jeder Wechsel startet den Kamera-Encoder für bis zu ~3 s neu), verwaltet `BabyService` zwei Zielwerte — je einen für die Baby-Ansicht und das Overlay — und schaltet nur dann um, wenn ein aktiver Abnehmer eine abweichende Auflösung braucht.
4. **Bildabrufverfahren (`VideoFetchMode` in `src/media/VideoLogic.h`):** `Stream` (dauerhafter MJPEG-Strom über `/api-stream/v1/video` bzw. HTTP-MJPEG-URL) oder `SingleFrame` (Einzelabruf über `/api-stream/v1/photo` bzw. `HttpSnapshot`-Profil). Der Wechsel gilt sofort für den laufenden Betrieb.

### Zuständigkeiten der Module
* **`CameraProfiles` (`src/media/CameraProfiles.*`):** Hält bis zu 6 konfigurierbare Kamera-/Tonprofile (`BabyCam`, `HttpMjpeg`, `HttpSnapshot`, Basic Auth, gekoppelte Tonquelle) im NVS (`camprof`) und liefert `CameraCapabilities` zum fähigkeitsabhängigen Ein-/Ausblenden von UI und API-Aufrufen.
* **`BabyService` (`src/media/BabyService.*`):** Zentraler Koordinator im `loopTask`. Führt in `BabyService_Update()` Modus, Kamerasitzung (`isBabyApiActive`), Start/Stopp von `VideoLogic`, Ausgabeziel (`VideoLogic_SetOutput`), Auflösungsabgleich (`hasResolutionApi`) und Audio (`hasAudio`) ab.
* **`VideoLogic` (`src/media/VideoLogic.*`):** Zwei entkoppelte FreeRTOS-Tasks (siehe auch `src/doc/video_refactoring.md`, Abschnitt 2.18):
  * `videoNetTask` (Core 0, Priorität 5): WLAN-Prüfung, Kamera-Ping (`/cgi/version`), Client-Anmeldung (`/api/v1/client/online`), Status-/Qualitätsabgleich und Bildempfang in PSRAM-Eingabeslots (`s_freeQ` → `s_fullQ`).
  * `videoDecodeTask` (Core 1, Priorität 4): JPEG-Header-Prüfung und Hardware-Dekodierung (`VideoDecoder`), Latenz-Überspringen (`videoLowLatency`), Ausgabe in LVGL oder über PPA an das Display (`renderFrame()`).
* **`ViewVideoPip` (`src/gui/core/ViewVideoPip.*`):** Verwaltet im `loopTask` Sichtbarkeit, Position/Größe (NVS-Namensraum `pip`), Aussparung für LVGL (`Lvgl_SetReservedArea`) und Touch-Interaktionen (Ziehen, Skalieren, Antippen) des Video-Overlays.
* **`ViewBaby` (`src/gui/baby/ViewBaby.*`):** Baby-Ansicht mit Normal- und Vollbildmodus (`vidFSMode`), Play/Pause- und Ton-Steuerung.
* **`BabyCamApi` (`src/media/BabyCamApi.*`):** Hintergrund-API-Task für 10-s-Heartbeat (`/api/v1/client/online`), Statusabfrage (`/api/v1/status?fast=true`), Kamera-Einstellungen und BabyCam-Starter.

---

## 2. Die drei Darstellungsmodi

| Eigenschaft | Normalmodus | Vollbildmodus | Overlaymodus (PiP) |
| --- | --- | --- | --- |
| **`VideoOutput`** | `BabyView` | `BabyView` | `Pip` |
| **Steuerflag** | `s_babyViewVisible == true`, `vidFSMode == false` | `s_babyViewVisible == true`, `vidFSMode == true` | `s_pipVisible == true`, `s_babyViewVisible == false` |
| **Erlaubte Screens** | `SCREEN_BABY` | `SCREEN_BABY` (Vollbild aktiv) | `SCREEN_DASHBOARD`, `SCREEN_CATMAT`, `SCREEN_HA` |
| **Anzeigeweg** | LVGL-Bildwidget (`ViewBaby_SetImage`) | Direkt via PPA (`VIDEO_USE_PPA=1`) auf Framebuffer | Direkt via PPA in ausgespartem LVGL-Fenster (`pushFramePip`) |
| **LVGL-Hauptschleife** | aktiv | `lv_timer_handler()` pausiert | aktiv (mit `Lvgl_SetReservedArea` über dem Videobereich) |
| **Byte-Reihenfolge** | BGR (`lvglPath = true`) | RGB (`lvglPath = false` bei `VIDEO_USE_PPA`) | RGB (`lvglPath = false` bei `VIDEO_USE_PPA`) |
| **Zielauflösung** | `effectiveBabyRes()` (Standard `1280x720`, NVS `catmat/camRes`) | `effectiveBabyRes()` (identisch zum Normalmodus) | `effectivePipRes()` (Standard `""` = kleinste Kamera-Auflösung, z. B. `320x240`, NVS `pip/res`) |
| **Bildraten-Ziel** | Voll (Einzelabruf: `max(33 ms, camSpeed * 10)`) | Voll (wie Normalmodus) | Konfigurierbar 1–15 fps (Standard `5 fps`, NVS `pip/fps`) |
| **Overlay-Info im Bild** | LVGL-Statusleiste | `VideoOverlay_Draw` (FPS + Akkustände) | Statuszeile unterhalb des Bildes (`BAR_H = 28`: Verbindung, Ton, Akku < 20 %, Griff) |

### Rückkehr vom Overlay in die Baby-Ansicht (ursprüngliche Auflösung)
Tippt der Benutzer auf das Overlay (`LV_EVENT_SHORT_CLICKED` auf `s_box` in `ViewVideoPip.cpp`, sofern zuvor keine Ziehbewegung `>= DRAG_THRESHOLD` von `12 px` stattfand), wechselt die Oberfläche auf `SCREEN_BABY` (`ViewBaby`).
1. `ViewVideoPip::update()` erkennt den Screenwechsel und ruft `hide()` → `BabyService_SetPipVisible(false)` auf.
2. `ViewBaby::onShow()` meldet `BabyService_SetBabyViewVisible(true)`.
3. `BabyService` setzt `VideoOutput::BabyView` und `reconcileResolution()` schaltet die Kamera automatisch von `effectivePipRes()` (z. B. `320x240`) zurück auf die konfigurierte Baby-Auflösung `effectiveBabyRes()` (z. B. `640x480` oder `1280x720`).

---

## 3. Sichtbarkeits- & Unterdrückungsregeln des Overlays (internes Pausieren)

Das Overlay wird ausschließlich auf den drei Hauptansichten `SCREEN_DASHBOARD`, `SCREEN_HA` und `SCREEN_CATMAT` eingeblendet, sofern `BabyService_IsVideoActive()` wahr ist. Auf anderen Ansichten — insbesondere in den **Einstellungen (`SCREEN_SETTINGS`)** — sowie bei vorübergehenden Überlagerungen wird das Overlay **automatisch ausgeblendet und intern auf `VideoOutput::None` pausiert**, ohne den `BabyMode` zu beenden oder die Baby-Auflösung neu anzufordern.

### Wann wird unterdrückt?
1. **In `ViewVideoPip::shouldShow()` (`src/gui/core/ViewVideoPip.cpp`):**
   * `!BabyService_IsVideoActive()` (Video aus oder Web-Setup aktiv)
   * Aktueller Screen ist nicht `SCREEN_DASHBOARD`, `SCREEN_HA` oder `SCREEN_CATMAT` (z. B. `SCREEN_SETTINGS`, `SCREEN_BABY`)
   * `HAWidget::editModeActive` (HA-Kacheln bearbeiten)
   * `UIHelper::isModalOpen()` (HA-Dialoge / Bildschirmtastatur)
   * `screenshotModeActive` (Privatsphäre bei USB-Screenshots)
   * `layerOccupied(lv_layer_top())` oder `layerOccupied(lv_layer_sys())` — darunter fallen **Quick Settings**, **Alarm-Popups** (`ViewPopups`) und das Display-Abdunkeln
   * `dropdownListOpen()` (aufgeklapptes LVGL-Dropdown)
2. **In `BabyService::outputFor()` (`src/media/BabyService.cpp`):**
   * Display aus (`!s_displayOn` über `ViewPower` / `BabyService_SetDisplayOn(false)`) → `VideoOutput::None` (Ton läuft weiter)
   * DMA-Speicherventil (`s_memPaused`, größter freier DMA-Block `< 12 KB` für mindestens `10 s`–`5 min`, Wiederaufnahme ab `>= 32 KB`) → `VideoOutput::None` (Ton & Alarme laufen weiter)

### Reihenfolge beim Aus- und Einblenden
* **Ausblenden (`ViewVideoPip::hide()`):**
  1. `BabyService_SetPipVisible(false)` → setzt `VideoOutput::None` (sofort wirksam für den Decoder, bevor LVGL über die Fläche malt)
  2. `VideoLogic_SetPipRect(0, 0, 0, 0)`
  3. `setReserved(false)` (Aussparung freigeben + `lv_obj_invalidate(s_video)`)
  4. `lv_obj_add_flag(s_box, LV_OBJ_FLAG_HIDDEN)`
* **Automatische Wiederherstellung (`ViewVideoPip::update()` → `show()`):**
  Sobald Quick Settings geschlossen, ein Alarm quittiert bzw. die Einstellungen verlassen werden und wieder ein erlaubter Bildschirm aktiv ist (`shouldShow() == true`), ruft `ViewVideoPip::update()` erneut `show()` auf (`s_pipVisible = true`).
  * `BabyService` setzt die Ausgabe zurück auf `VideoOutput::Pip`.
  * `VideoLogic_SetOutput(VideoOutput::Pip)` setzt `s_pipLastDecodeMs = millis() - s_pipIntervalMs` und `s_pipLastFrameMs = 0`.
  * Im Einzelabruf erkennt `runSingleFrameSession()` den Wechsel `None -> Pip` (`haveLastFetch = false`) und holt **sofort** das nächste Bild ohne Wartezeit auf das Drosselintervall.
  * Während der Pause (`Output::None`) wurde keine Auflösung geändert (`reconcileResolution()` tut ohne aktiven Abnehmer nichts); die Kamera steht weiterhin auf `effectivePipRes()`.

---

## 4. Zustands- & Übergangsmatrix

| Übergang / Ereignis | `VideoOutput` vorher → nachher | Kamera-Auflösung | Verhalten von VideoLogic / BabyCam |
| --- | --- | --- | --- |
| Normalmodus ↔ Vollbildmodus | `BabyView` → `BabyView` | Unverändert (`effectiveBabyRes()`) | Kein Reconnect; nur Anzeigeweg (`LVGL` ↔ `PPA` + `vidFSMode`) wechselt |
| Baby-Ansicht → Dashboard / Catmat / HA | `BabyView` → `Pip` | `effectiveBabyRes()` → `effectivePipRes()` (z. B. `640x480` → `320x240`) | `HoldFetch(800)` (im Einzelabruf) + `SetResolution`; beim Übergang auf `Pip` Sofortbild |
| Klick auf Overlay (Dashboard / Catmat / HA) | `Pip` → `BabyView` | `effectivePipRes()` → `effectiveBabyRes()` (z. B. `320x240` → `640x480`) | Wechsel auf `SCREEN_BABY`, `HoldFetch(800)` + `SetResolution` zurück auf Originalauflösung |
| Overlay + Quick Settings öffnen | `Pip` → `None` | Unverändert (`effectivePipRes()`) | `hide()` gibt PPA-Aussparung frei; Einzelabruf pausiert Netzverkehr; Strom verwirft ungelesen |
| Quick Settings schließen (auf erlaubtem Screen) | `None` → `Pip` | Unverändert (`effectivePipRes()`) | `show()` stellt Rechteck & Aussparung wieder her; Einzelabruf holt sofort ein Bild |
| Overlay → Einstellungen öffnen | `Pip` → `None` | Unverändert (`effectivePipRes()`) | Wie Quick Settings (intern pausiert, keine Umschaltung auf der Kamera) |
| Einstellungen verlassen (→ Dashboard / Catmat / HA) | `None` → `Pip` | Unverändert (`effectivePipRes()`) | Automatische Wiederherstellung des Overlays |
| Display aus → Display an | `*` → `None` → vorheriger Zustand | Unverändert | Audio läuft weiter; nach Einschalten sofort wieder Ausgabe auf dem aktiven Screen |
| Play → Pause → Play (`BabyMode`) | `*` → `None` (Tasks stoppen) → `*` | Beim Neustart Abgleich mit `effective*Res()` | Bei `Off` werden `VideoLogic`-Tasks sauber beendet; bei Start wird neu verbunden & abgeglichen (pausierte BabyCam wird einmalig geweckt) |
| Kameralinse wechseln / manuell `PAUSE` → `PLAY` | Unverändert | Automatischer Neuabgleich | `s_appliedRes` wird bei geänderter `camResolutions`-Liste oder `!= "PLAY" -> "PLAY"` zurückgesetzt |
| BabyCam in `PAUSE` (Videostart / Profilwechsel) | `*` → `BabyView` / `Pip` | Abgleich nach Übergang in `PLAY` | Nur `CameraType::BabyCam`: `reconcileCameraState()` sendet einmalig `/api/v1/camera/on` + `HoldFetch(1500)` |
| Manuelle Pause am Handy / Zahnrad (`PLAY` → `PAUSE`) | `BabyView`/`Pip` → `None` (`s_camRemotePaused`) | Keine Änderung | `VideoLogic` pausiert ohne `HTTP 500`-Schleife; Anzeige zeigt „Kamera pausiert“ bis zur Reaktivierung (Ton bleibt an) |
| Kamera-Ansicht am Handy verlassen (Zurück → Startscreen) | `*` → `None` (`BabyMode::Off`, Vollbild beendet) | Zurückgesetzt | `GET :8081/cgi/version` erkennt Hauptmenü ohne `/cgi/initServer`; erst ein neuer Play-Druck startet die Kamera wieder |

---

## 5. Bildabrufverfahren: Strom vs. Einzelabruf

Der Abruf lässt sich unter Einstellungen › System › Testwerkzeuge › „Bildabruf Kamera“ zur Laufzeit zwischen `Einzelabruf` und `Strom` umschalten (Standard nach Neustart: `Einzelabruf`).

### 5.1 Strom (`VideoFetchMode::Stream`)
* Dauerhafte HTTP/1.1-MJPEG-Verbindung auf `http://<streamIp>:8080/api-stream/v1/video?id=lela-os-stream&uuid=<uuid>&quality=<q>` (`streamUrl()`).
* Hält auf der BabyCam eine einzige TCP-Verbindung (1 Worker-Thread im Pool `c0.a`).
* **Drosselung im Overlay:** Erst im `videoDecodeTask` (`if (s_output == VideoOutput::Pip && s_fetchMode == VideoFetchMode::Stream)` über `s_pipIntervalMs`). Der `videoNetTask` liest den Socket trotzdem fortlaufend leer (`None` und verworfene Overlay-Bilder), damit der TCP-Strom synchron bleibt.

### 5.2 Einzelabruf (`VideoFetchMode::SingleFrame`)
* **BabyCam-Endpunkt (`singleFrameUrl()`):** Im Standardbetrieb (`!useCustomUrls && streamIp.length() > 0`) nutzt der Einzelabruf `http://<streamIp>:8080/api-stream/v1/photo?id=lela-os-frame&uuid=<uuid>&quality=<q>`. Im Expertenmodus (`useCustomUrls`) fällt `singleFrameUrl()` auf `streamUrl()` zurück.
* **Hintergrund aus der BabyCam-Analyse (v2.56):**
  * `/api-stream/v1/video` legt für jede einzelne HTTP-Anfrage eine `PipedInputStream`/`PipedOutputStream`-Kombination und einen Hintergrund-Worker im globalen 50-Thread-Pool `c0.a` an. Schnelle `Connection: close`-Anfragen im Einzelabruf hinterlassen beim Abbruch nach dem JPEG-EOI kurzzeitig laufende Worker-Threads; ein gleichzeitiger Auflösungswechsel (`640x480 → 320x240`, der 2 s verzögert und mit kleinem `320x240`-JPEG die 16-KB-Pipe nicht sofort blockiert) überläuft den 50-Thread-Pool (`RejectedExecutionException`). In diesem Fehlerzweig schaltet die BabyCam selbst die Kamera ab (`cameraOff()` → `cameraStatus = "PAUSE"`, HTTP 500).
  * `/api-stream/v1/photo` beantwortet jede Anfrage synchron als direktes `image/jpeg` im HTTP-Request-Thread: **keine** Worker im 50-Thread-Pool, **keine** Pipe-Puffer, **kein** Aufruf von `cameraOff()`, und bei Bedarf wird auch das `PreviewCallback` selbstständig wieder eingehängt.
* **Quellseitiges Pacing in `runSingleFrameSession()`:**
  * Bei `VideoOutput::None` (z. B. Einstellungen, Quick Settings, Alarm, Display aus) wird **kein** HTTP-Request gesendet — es fällt keine WLAN-/Kameralast an.
  * Im Overlay (`VideoOutput::Pip`) wartet `runSingleFrameSession()` **vor** Slot-Belegung und Zeitmessung bis zum Zielabstand `s_pipIntervalMs` (1–15 fps, Standard 200 ms = 5 fps). Der Decoder verwirft im Einzelabruf keine Overlay-Bilder nach Zeit (sonst würde Jitter die effektive Bildrate halbieren).
  * In der Baby-Ansicht (`VideoOutput::BabyView`) gilt als Untergrenze `max(33 ms, camSpeed * 10)`: ~30 fps Obergrenze gegen unnötige Mehrfachabrufe desselben Kamerabildes und Respektierung des `camSpeed`-Eco-Reglers.
  * Bei jedem Wechsel auf `Pip` (und von `Pip` auf `BabyView`) sowie nach `HoldFetch` wird `haveLastFetch` zurückgesetzt, sodass sofort ein aktuelles Bild geholt wird.
  * Das Warten läuft in maximal 20-ms-Schnitten ab, sodass jeder Wechsel von `s_output`, `s_fetchMode`, `s_running` oder `HoldFetch` nahezu verzögerungsfrei greift.
* **Koordination bei Auflösungswechsel (`VideoLogic_HoldFetch`):**
  * Vor `BabyCamApi_SetResolution(w, h)` ruft `BabyService::reconcileResolution()` im Einzelabruf `VideoLogic_HoldFetch(800)` auf, damit die Kamera ohne parallele Foto-Anfragen durch `stopPreview() / startPreview()` laufen kann.
  * Schlägt ein Einzelabruf mit `HTTP 500` fehl (z. B. Kamera im manuellen `PAUSE` oder gerade beim Objektiv-/Auflösungswechsel), wartet `runSingleFrameSession()` `500 ms` statt `200 ms`, bevor ein erneuter Versuch bzw. nach 3 Fehlern in Folge ein Reconnect erfolgt.

---

## 6. Auflösungsabgleich & Kamerasteuerung

* **Kein blindes Erzwingen bei Connect:** `VideoLogic` liest beim Verbindungsaufbau lediglich die Ist-Auflösung (`camReadActualResolution()`). Die Wunschauflösung setzt ausschließlich `BabyService::reconcileResolution()`.
* **Regeln in `reconcileResolution()`:**
  1. Gilt nur bei `wantVideo && CameraProfiles_ActiveCaps().hasResolutionApi && BabyCamApi_IsSessionReady() && BabyCamApi_HasSessionStatus()`.
  2. Verlässt die Kamera `PAUSE` wieder in Richtung `PLAY` oder ändert sich die gemeldete Auflösungsliste (`rememberResolutionList()`, z. B. Linsenwechsel), wird `s_appliedRes` zurückgesetzt, damit erneut abgeglichen wird.
  3. Steht `camStatus == "PAUSE"`, wird keine Auflösungsänderung gesendet.
  4. Ohne aktiven Abnehmer (`!s_babyViewVisible && !s_pipVisible`, z. B. in den Einstellungen) bleibt die zuletzt gesetzte Auflösung erhalten.
  5. Vor dem Senden erfolgt der Abgleich gegen `resolutionList()` (`matchResolution()`): exakter Treffer → nächstkleinere nach Fläche → kleinste verfügbare Auflösung.
* **Auto-Wake, Startscreen-Stopp & Respekt vor manueller Pause (`reconcileCameraState()` in `src/media/BabyService.cpp`, `BabyCamApi.cpp`):** Ausschließlich für Profile mit `CameraType::BabyCam` (`hasBabyCamApi`): Steht die BabyCam beim expliziten Start der Videowiedergabe oder beim Profil-/IP-Wechsel durch ein Inaktivitäts-Timeout in `PAUSE`, sendet `BabyService` einmalig `GET /api/v1/camera/on` (`BabyCamApi_SetCameraActive(true)` + `VideoLogic_HoldFetch(1500)`). Wird die Kamera anschließend am Handy oder über den Zahnrad-Schalter (`sw_camstream`) manuell in `PAUSE` versetzt, hält `BabyService` den Videoempfang an (`s_camRemotePaused`), beendet ggf. Vollbild und zeigt in `ViewBaby`/`ViewVideoPip` „Kamera pausiert“, bis die Kamera wieder `PLAY` meldet — so wird eine bewusste Pause nicht mehr überstimmt. Verlässt der Benutzer auf dem Handy die Kamera-Ansicht per Zurück-Taste bis auf den BabyCam-Startbildschirm (Port `8081`), erkennt `BabyCamApi` das aktiv gewordene Hauptmenü lesend über `GET :8081/cgi/version` (ohne `/cgi/initServer`), beendet laufendes Vollbild und setzt `BabyService` auf `BabyMode::Off`; erst ein erneuter Play-Tipp am Tab5 erlaubt wieder den Fernstart über Port `8081` / `BabyCam-Starter`.

---

## 7. Multi-Profil-Kameras & Fremdkameras

* **Kameraprofile (`CameraProfiles`):** Bis zu 6 Profile im NVS-Namensraum `camprof` (`BabyCam`, `HttpMjpeg`, `HttpSnapshot`), jeweils gekoppelt mit passender Tonquelle (`None`, `BabyCamUdp`, `HttpPcm`, `HttpAac`), optionaler HTTP Basic Auth (`authUser`/`authPass` oder `http://user:pass@`) und Push-to-Talk-Platzhalter (`ProfilePttMode`). Bei leerem `camprof` wird beim ersten Start automatisch aus `catmat` migriert.
* **Fähigkeitsabhängige Steuerung (`CameraCapabilities`):**
  * Nur `BabyCam`-Profile nutzen `BabyCamApi` (Ping/Login/Status/Heartbeat/Auflösungsabgleich/Akkustand/`BabyCamStarter`) sowie Gegensprechen (`PTT`) über UDP.
  * Bei `HttpMjpeg` und `HttpSnapshot` entfallen alle BabyCam-API-Anfragen; `ViewBabySettings`, `ViewBaby` (Akkustand, PTT, Audio je nach Tonquelle), `SettingsPageBaby` und `VideoOverlay` blenden nicht unterstützte Regler und Statusanzeigen automatisch aus.
* **Protokolle & Abruf:**
  * `HttpMjpeg`: Unterstützt sowohl Multipart-MJPEG mit `Content-Length` als auch ohne `Content-Length` (`BufferedStreamReader` + `JpegEndFinder`, Boundary-Bytes hinter `FF D9` bleiben erhalten). Keine separate zweite Overlay-URL nötig; PiP skaliert den Hauptstrom und leitet das Seitenverhältnis aus dem zuletzt dekodierten Bild (`VideoLogic_GetLastFrameSize()`) ab.
  * `HttpSnapshot`: Nutzt `VideoFrameFetch_Get` (inkl. Basic Auth, ohne BabyCam-Header) mit einstellbarer Bildratenbegrenzung (`snapshotMaxFps` 1–20 fps, im Overlay zusätzlich durch `PipFps` begrenzt).
  * `HTTPS`: Vorerst nur vorgemerkt (`HttpUrl_IsHttps()` → Statushinweis „HTTPS wird noch nicht unterstützt“).

---

## 8. Weiterführende Dokumente

* `src/doc/video_refactoring.md` — Herleitung der Task-Trennung, Slots, PPA, HangGuard und JPEG-Prüfungen
* `src/doc/performance.md` — Messmethodik und TCP-Fenster-Analyse (`CONFIG_LWIP_TCP_WND_DEFAULT`)
* `docs/ENGINEERING_NOTES.de.md` — Detailanalysen zu `PpaGeometry`, `JpegHeaderCheck`, `VideoFrameFetch`, `DiagRemote` und `ColdRestart`
