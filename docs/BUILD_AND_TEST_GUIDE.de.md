# Build, Test & Debugging (Tab5, Android, Linux)

[Zurück zum README](../README.md) · [Hardware & Einrichtung](BUILD_AND_SETUP.de.md) · [Spiele-Launcher & SDK](SPIELE_LAUNCHER_SDK.de.md) · [Video-Konzept](VIDEO_CONCEPT.de.md) · [Fehleranalysen](ENGINEERING_NOTES.de.md)

Diese Anleitung beschreibt den plattformübergreifenden Workflow für **Build, Deployment, Fernsteuerung (Klicks, Swipes, Screenshots), Debugging, Audio, Video und Grafik-Assets**.

> **Tipp für eigene Geräte-Daten:** Konkrete IPs, COM-Ports, Seriennummern und kalibrierte Touch-Koordinaten gehören **nicht** ins Repository, sondern in eine lokale, gitignorierte Datei `docs/LOCAL_DEV_SETUP.de.md` (bereits in `.gitignore` eingetragen).

---

## 1. Build-Prozesse (alle Plattformen)

### 1.1 M5Stack Tab5 Firmware (PlatformIO)
```powershell
pio run -e esp32p4_m5stack
pio run -e esp32p4_m5stack -t upload --upload-port <COM_PORT>
```
- **Voraussetzung für USB-Fernsteuerung:** Die Firmware muss mit `DIAG_TEST_TOOLS` (`DebugFlags.h`) gebaut sein.
- **Einmaliger PlatformIO-Fix:** Falls `esptool` mit `click >= 8.2` fehlschlägt (`get_metavar` TypeError), einmalig `pip install "click==8.1.8"` im PlatformIO-Python ausführen (siehe [BUILD_AND_SETUP.de.md](BUILD_AND_SETUP.de.md)).
- **Windows PowerShell 5.1:** Keine `&&`- oder `||`-Verkettung verwenden; Befehle mit `;` trennen oder untereinander schreiben.

### 1.2 Spiele & Assets synchronisieren (`.r565`-Caches + Android/Linux)
Vor **jedem** Android-Build oder Linux-Test ausführen:
```powershell
.\tools\sync_games.ps1
```
Das Skript:
1. erzeugt über `tools/gen_raw_sprites.py` schnelle RGB565+Alpha-Caches (`.r565`) für `prop_*`, `pano_*` und `podium_*`,
2. spiegelt `sd_games_examples/` und `_shared_sprites/` nach `LelaKartAndroid/app/src/main/assets/games/` und `LelaKartLinux/dist/lolakart/games/`.

### 1.3 Android APK (`LelaKartAndroid`)
```powershell
cd LelaKartAndroid
.\gradlew.bat assembleDebug
```
- Ergebnis: `LelaKartAndroid\app\build\outputs\apk\debug\app-debug.apk`
- Paketname / Activity: `de.lela.kart/.MainActivity`

### 1.4 Linux Desktop-Host (`LelaKartLinux`)
Im Verzeichnis `LelaKartLinux/` liegt ein `Makefile` für den lokalen SDL-Host (`sdl_main.cpp`). Nach `.\tools\sync_games.ps1` liegen die aktuellen Spiele unter `LelaKartLinux/dist/lolakart/games/`.

### 1.5 PC-Unit-Tests (`tools/tests/`)
Unter `tools/tests/` liegen eigenständige C++-Tests für Hardware-nahe Bausteine (u. a. `diag_remote_codec`, `diag_touch`, `display_brightness`, `http_url`, `i2s_rx_start_guard`, `jpeg_end_finder`, `jpeg_header_check`, `panel_blit`, `pcm_resampler`, `ppa_geometry`, `video_test_pattern`, `voice_processor`, `wifi_networks`). Der konkrete Kompilier-/Aufrufbefehl steht jeweils im Kopf der Testdatei.

---

## 2. Geräte verbinden & deployen

### 2.1 Tab5: WLAN-Upload für Spiele (ohne Firmware-Flash)
Für schnelle Änderungen an Lua-Dateien, Sprites oder Audio:
1. Auf dem Tab5 im Spiele-Launcher **„Upload AN“** aktivieren (`http://<TAB5_IP>/games`).
2. Dateien gezielt per Python hochladen:
```powershell
python tools\upload_game.py --ip <TAB5_IP> --port 80 --upload-lua
```
Einzelne Dateien lassen sich in Python direkt über `upload_game.upload_file(ip, 80, "lola_kart", rel_path, bytes)` aktualisieren.

### 2.2 Android: ADB über WLAN (einmalig koppeln, danach auto-finden)
Android speichert den Pairing-Schlüssel dauerhaft, würfelt aber bei **„Kabelloses Debugging“** nach WLAN-Trennung oder Neustart einen neuen Port aus.

- **Einmaliges Koppeln (pro PC):**
  ```powershell
  adb pair <ANDROID_IP>:<PAIR_PORT> <PAIR_CODE>
  ```
- **Automatische Port-Erkennung via mDNS (empfohlen):**
  ```powershell
  adb mdns services
  ```
  Liefert den aktuellen `_adb-tls-connect._tcp`-Port, solange Kabelloses Debugging aktiv ist.
- **Optional fester Port `5555` (bis zum nächsten Geräte-Neustart):**
  ```powershell
  adb -s <ANDROID_IP>:<AKTUELLER_PORT> tcpip 5555
  adb connect <ANDROID_IP>:5555
  ```
- **Installieren & starten** (unter Windows PowerShell idealerweise in **einem** Aufruf, damit der ADB-Daemon dazwischen nicht neu startet):
  ```powershell
  $target = "<ANDROID_IP>:<PORT>"
  adb connect $target
  adb -s $target install -r LelaKartAndroid\app\build\outputs\apk\debug\app-debug.apk
  adb -s $target shell am start -n de.lela.kart/.MainActivity
  Start-Sleep -Seconds 2
  adb -s $target shell pidof de.lela.kart
  ```

### 2.3 In-App WLAN Hot-Reload (`:8080`, Android/Linux)
Solange Lola-Kart auf Android/Linux geöffnet ist, läuft der interne Spiele-Loader auf Port `8080` – ideal für Lua-/Sprite-Iterationen **ohne** neuen APK-Build:
```powershell
python tools\upload_game.py --discover
python tools\upload_game.py --ip <ANDROID_IP> --port 8080 --upload-lua --reload
```

---

## 3. Fernsteuerung: Klicks, Swipes & Screenshots

### 3.1 Tab5 über USB (`tools/diag/lela_remote.py`)
Benötigt `pyserial` (im PlatformIO-Python bereits enthalten):
```powershell
$py = "$env:USERPROFILE\.platformio\penv\Scripts\python.exe"
& $py tools\diag\lela_remote.py --port <COM_PORT> ping
& $py tools\diag\lela_remote.py --port <COM_PORT> status
& $py tools\diag\lela_remote.py --port <COM_PORT> screen games
& $py tools\diag\lela_remote.py --port <COM_PORT> tap <X> <Y>
& $py tools\diag\lela_remote.py --port <COM_PORT> swipe <X1> <Y1> <X2> <Y2>
& $py tools\diag\lela_remote.py --port <COM_PORT> shot out.png
```
- **Seriellen Monitor vorher schließen:** Der COM-Port kann nur von einem Programm gleichzeitig geöffnet werden.
- **DTR/RTS:** `lela_remote.py` hält `DTR=False` und `RTS=False`, damit der ESP32-P4 beim Öffnen nicht neu startet.
- **Sicherheit:** Push-to-Talk wird nie ausgelöst; auf der Home-Assistant-Ansicht sind `tap`/`swipe` gesperrt.
- **Mehrere Schritte in einer Verbindung:** `do screen=games wait=1.2 tap=1000,34 shot=out.png`
- **Koordinaten-Umrechnung (Lola-Kart auf Tab5 `1280×720`):**
  - Die Lua-Spielfläche ist logisch `640×332` und wird `2×` unterhalb der `56 px` hohen Topbar gezeichnet:
    - `tab5_x = lua_x * 2`
    - `tab5_y = 56 + lua_y * 2`

### 3.2 Android über ADB
```powershell
adb -s <TARGET> shell input tap <X> <Y>
adb -s <TARGET> shell input swipe <X1> <Y1> <X2> <Y2> 250
adb -s <TARGET> shell input keyevent KEYCODE_BACK
adb -s <TARGET> exec-out screencap -p > shot.png
```
*(Tipp für PowerShell 5.1: Bei Binärausgaben wie `screencap` sauberer direkt auf dem Gerät speichern und ziehen: `adb -s <TARGET> shell screencap -p /sdcard/shot.png; adb -s <TARGET> pull /sdcard/shot.png shot.png`.)*

### 3.3 In-App Remote-Test (`tools/upload_game.py`, Port `:8080`)
Ohne ADB direkt gegen die laufende App (logische Koordinaten `640×332`):
```powershell
python tools\upload_game.py --ip <ANDROID_IP> --port 8080 --status
python tools\upload_game.py --ip <ANDROID_IP> --port 8080 --shot shot.png
python tools\upload_game.py --ip <ANDROID_IP> --port 8080 --tap 320 200
python tools\upload_game.py --ip <ANDROID_IP> --port 8080 --btn confirm --ms 120
```
Unterstützte Buttons: `left`, `right`, `up`, `down`, `jump`, `action`, `confirm`, `back`.

---

## 4. Debugging, Logs, Performance & Entwicklermenü

### 4.1 Tab5 Logs, Performance & Coredumps
- **Live-Log (überlebt Reboots):**
  ```powershell
  & $py tools\diag\lela_remote.py --port <COM_PORT> log 30 crash.log
  ```
  Mit `--send "<befehl>"` lässt sich unmittelbar vor der Aufnahme ein Auslöser schicken.
- **Performance-Zeile (`[LuaPerf]`):** Im seriellen Log erscheint pro Frame die Aufschlüsselung:
  `[LuaPerf] fps=... res=... total=... (upd=... p1=... rast=... ov=... copy=... w0=... spr=... sync=... ppa=...)`
- **Coredumps:** Siehe lokales Hilfsskript `tools/read_coredump.ps1` (falls eingerichtet) und [ENGINEERING_NOTES.de.md](ENGINEERING_NOTES.de.md).

### 4.2 Android Logcat
```powershell
adb -s <TARGET> logcat -s LelaKart:* SDL:* AndroidRuntime:E
adb -s <TARGET> shell pidof de.lela.kart
```

### 4.3 Verstecktes In-Game Entwicklermenü
Im Hauptmenü: **`OPTIONEN` → `INFO` → 3× auf `VERSION` tippen** (innerhalb von je 2,5 s) → öffnet **`ENTWICKLER`** (`INFO > ENTWICKLERMODUS`).
- Enthält aktuell Direkt-Starts für beide Siegerehrungs-Vorschauen (`JUBEL` und `BUUH`, ohne echte Cup-Rekorde oder Medaillen zu überschreiben; `G.devPreview = true`) sowie den **Kamera- / Screenshot-Modus** (`core/dev_shot.lua`).

### 4.4 Entwickler- & Agenten-Screenshot-Modus (`core/dev_shot.lua`)
Für reproduzierbare, HUD-freie 2D- und 3D-Streckenaufnahmen direkt vom Gerät – **ohne** `main.lua` anfassen zu müssen.

- **Interaktive Freie Kamera:** `OPTIONEN` → `INFO` → 3× `VERSION` → `ENTWICKLER` → **`KAMERA / SCREENSHOT-MODUS`**.
  - **Streckenwahl:** `< / >` oben links blättert durch alle Strecken (`PRESET` setzt die Kamera zurück).
  - **Sichtweite:** **`SICHT: 1x / 3x / MAX`** (Standard `MAX` = unbegrenzte Darstellungstiefe über `r3d.set_dist_scale(0)` ohne `maxDist`-Culling; beim Verlassen automatisch zurück auf `1.0`).
  - **Bewegung (Touch):** Links **`FLIEGEN`** (`VOR / ZUR / < / >` + `HOCH / TEMPO / RUNTR`); rechts **`BLICK`** (4-Wege-Schwenk `^ / v / < / >` bis **±85°** Neigung & 360° Drehung, **`0`** = Horizont); zusätzlich **Ziehen auf der freien Bildfläche** (Multi-Touch).
  - **Bewegung (Gamepad/Tastatur):** Pfeiltasten fliegen; mit gehaltener `DRIFT`-Taste drehen sie die Kamera; `BREMSE` / `JUMP` = hoch/runter; **`[A]`** = `FOTO`; **`[B]` / Start** = zurück ins Menü.
  - **`FOTO [A]`:** blendet das HUD für 1 Frame aus, speichert das Bild über `gfx.save_screenshot(...)` unter `screenshots/track<N>_<XX>.bmp` und gibt die exakten Lua-Kamerakoordinaten als `[DEVSHOT_CAM]` im Log aus. (Auf Android/Linux sind alle gespeicherten Bilder unter **`http://<IP>:8080/screenshots`** abrufbar; auf älterer Tab5-Firmware wird das HUD stattdessen 3 s für eine externe Aufnahme ausgeblendet.)
  - **`HUD`:** blendet die Steuerelemente komplett aus (einmal tippen holt sie zurück).
- **Automatisch per Agent/Skript (Batch-Modus):** Eine optionale, gitignorierte Datei `dev_shots.lua` in den Spieleordner (`lola_kart/dev_shots.lua`) hochladen:
  ```lua
  return {
    autoStart = true,
    res = 3,
    distScale = 0,          -- 0 = unbegrenzt (kein maxDist-Culling)
    idleAfterFrames = 6,
    shots = {
      -- 3D explizit (Look-At):
      { tag = "T5", tr = 5, cx = 236, cy = 86, cz = 248, lx = 110, ly = 38, lz = 52, fov = 258 },
      -- 3D relativ zur Strecken-Spline:
      { tag = "T7", tr = 7, seg = 18, back = 20, height = 11, side = 4, lookAhead = 28, fov = 258 },
      -- 2D Retro (erhöhte Startansicht):
      { tag = "T1", tr = 1, is2d = true, camBack = 620, camH = 440, camX = 0 },
    },
  }
  ```
  - Ohne `autoStart = true` startet das Spiel normal und nutzt die Liste beim Aufruf über das Entwicklermenü.
  - Zum Deaktivieren einfach `return {}` hochladen (oder `dev_shots.lua` entfernen).
  - Strecken können alternativ dauerhaft ein Feld `previewCam = { ... }` in `G.TRACKS[tr]` definieren.
- **Wichtige Tab5-Hinweise:**
  - **Upload-Server vor dem Spielstart abschalten** (sonst belegt der HTTP-Server L2-SRAM und kann beim 3D-Start einen Watchdog-Reset auslösen).
  - Lua-Dateien **UTF-8 ohne BOM** speichern (PowerShell 5.1 `Set-Content -Encoding UTF8` fügt sonst ein BOM hinzu!).
  - Im Batch-Modus wird jedes Motiv `idleAfterFrames` (Standard `6`) Frames gerendert und danach mit **0 % CPU** gehalten, damit `lela_remote.py shot` stabil über USB-CDC läuft (max. ~4 Shots pro Batch).

### 4.5 Bekannte Plattform-Grenzen (Tab5)
- **NVS-KV-Schlüssellänge (`ViewLuaGame.cpp`, `makeLuaKvKey`):** Es werden nur die **ersten 7 alphanumerischen Zeichen** (inkl. `_`) berücksichtigt. Neue `game.save_kv`/`game.load_kv`-Keys müssen innerhalb dieser 7 Zeichen eindeutig sein!
- **Sprite-Slot-Limit:** `MAX_LUA_SPRITES = 256`. Vor dem Laden großer Szenen/Siegerehrungen nicht benötigte Strecken-Sprites freigeben (`G.unloadUnusedTrackAssets(0)`).

---

## 5. Audio-Workflow & Tests

- **Motor-Samples aufbereiten:**
  - `tools/slice_f1_cockpit.py`, `tools/slice_gt_v6.py`, `tools/slice_buggy_v8.py`, `tools/slice_karton_moped.py` schneiden reale Onboard-Aufnahmen in Loop-Bänder (`low`, `mid`, `high`, `red`).
  - `tools/build_engine_samples.py` erzeugt/bündelt die Audio-Samples.
- **PC-Tests für Audio-Logik:** `tools/tests/pcm_resampler` und `tools/tests/voice_processor`.
- **In-Game-Regelung:** `OPTIONEN` → `AUDIO` (getrennte Stufen `AUS / LEISE / NORMAL / LAUT` für Motor-Sound, Musik sowie Sounds & UI).

---

## 6. Video-Workflow & Bildschirmaufnahmen

- **Tab5 Video-Testbild:**
  ```powershell
  & $py tools\diag\lela_remote.py --port <COM_PORT> pattern on
  & $py tools\diag\lela_remote.py --port <COM_PORT> shot video_test.png
  & $py tools\diag\lela_remote.py --port <COM_PORT> pattern off
  ```
  Nur mit `pattern on` gibt die USB-Diagnose Bildschirmfotos mit aktivem Video-Bereich heraus (Architektur siehe [VIDEO_CONCEPT.de.md](VIDEO_CONCEPT.de.md)).
- **Android Bildschirmvideo (`screenrecord`):**
  ```powershell
  adb -s <TARGET> shell screenrecord --time-limit 30 /sdcard/demo.mp4
  adb -s <TARGET> pull /sdcard/demo.mp4 demo.mp4
  ```
  Für Live-Spiegelung am PC empfiehlt sich optional `scrcpy`.

---

## 7. Grafik-Pipeline (Nano Banana 3 & `.r565`)

- **Aufbereiten & Slicen:** Skripte unter `tools/process_nb3_*.py` (z. B. `tools/process_nb3_ceremony_assets.py`, `tools/process_nb3_track10_assets.py`) schneiden Spritesheets per Border-Seeded-Flood-Fill + edge-only Despill sauber frei und erzeugen ein Prüf-Kontaktblatt auf Schachbrett-Hintergrund.
- **Sichtprüfung vor dem Deployment:** Kontaktblätter immer auf Chroma-Halos (grün/magenta), abgeschnittene Kanten und versehentlich eingebrannten Text prüfen.
- **`.r565`-Caches:** `tools/gen_raw_sprites.py` (automatisch Teil von `.\tools\sync_games.ps1`) konvertiert PNGs bis max. `512×512 px` in schnelle Roh-Sprites für den Tab5.
