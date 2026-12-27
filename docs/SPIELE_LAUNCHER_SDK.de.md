# Lela OS Spiele-Launcher & Lua 5.4 SDK (M5Stack Tab5)

Ab sofort öffnet der **Spiele**-Button auf dem Dashboard und der CatMat-Ansicht einen eigenen **Spiele-Launcher**.  
Das eingebaute Spiel **„Lolas großer Tag“** bleibt immer als Standardspiel im Flash erhalten; weitere Spiele können als **Lua 5.4-Ordner** von der **microSD-Karte** oder bequem per **WLAN-Upload** nachgeladen werden.

---

## 1. Spiele auf der microSD-Karte ablegen
Das Tab5 nutzt internen **SDMMC Slot 0** (`GPIO 39–44`, getrennt vom ESP32-C6-WLAN auf Slot 1). Die Karte sollte **FAT32 / exFAT** formatiert sein.

Lege für jedes Spiel einen Unterordner unter `/games/` auf der SD-Karte an:
```text
/games/
  flappy_lola/
    game.json       (optional, Metadaten & Steuerungsschema)
    main.lua        (Pflicht: Einstiegspunkt)
    icon.png        (optional, PNG bis 128×128 für Launcher-Kachel)
    sprites/...     (optional, weitere PNGs)
    sfx/...         (optional, PCM-WAV-Dateien)
```

Beispiel-Spiele liegen fertig im Repository unter [sd_games_examples](file:///C:/Users/Lenovo/Documents/PlatformIO/Lela/sd_games_examples).

---

## 2. Spiele bequem per WLAN hochladen & bearbeiten
1. Auf dem Tab5 den Launcher öffnen (**Spiele**).
2. Oben rechts auf **WLAN-Upload** tippen.
3. Auf dem PC oder Handy die angezeigte Adresse `http://<tab5-ip>/games` im Browser öffnen.
4. Dort kannst du:
   - Ganze Dateien/Ordner auf das Tab5 hochladen,
   - `game.json` & `main.lua` direkt im Browser schreiben und speichern,
   - Spiele wieder löschen.
5. Ist eine microSD-Karte eingelegt, landen alle Uploads direkt unter `/sdcard/games/<id>/`. Ohne SD-Karte nutzt Lela OS automatisch den internen Flash (`LittleFS /games/<id>/`, bis 512 KB Gesamtlimit) als Fallback.
6. Der Web-Server ist nach jedem Neustart standardmäßig **aus** und beendet sich nach 30 Minuten Inaktivität automatisch.

---

## 3. `game.json` Format
```json
{
  "title": "Mein Katzenspiel",
  "subtitle": "Kurze Beschreibung für die Launcher-Kachel",
  "author": "Name",
  "version": "1.0",
  "controls": "platformer",
  "color": "#38bdf8"
}
```
- `controls`:
  - `"platformer"`: `<`, `>`, `A` (Action), `SPRUNG` (B)
  - `"dpad"`: `<`, `>`, `^`, `v`, `A`, `B`
  - `"tap"`: Keine Overlay-Buttons; jeder Touch im Spielfeld löst `input.jump()` / `input.action()` aus
  - `"none"`: Komplett freie Touch-Fläche (Steuerung über `input.touches()`)

---

## 4. Lua 5.4 API (Direct-PPA 2D-Engine)
Alle Spiele laufen in einer gesandboxten Lua 5.4.7 VM im PSRAM (max. 5 MB RAM, 500.000 Instruktionen Watchdog pro Frame) und zeichnen in einen doppelt gepufferten `640×336`-RGB565-Puffer, der per Hardware-PPA (`2,0×` DMA) auf `1280×672` skaliert wird.

### Lebenszyklus-Callbacks
- `on_init()`: Wird einmalig beim Start aufgerufen (Sprites/WAVs laden, Zustand initialisieren).
- `on_update(dt)`: Spiellogik mit vergangener Zeit `dt` in Sekunden.
- `on_draw()`: Zeichenbefehle für den aktuellen Frame.

### Grafik (`gfx.*`)
- `gfx.width()`, `gfx.height()` → `640`, `332` (direct 2.0× PPA auf `1280×664` unterhalb der `56 px`-HUD)
- `gfx.rgb(r, g, b)` → 16-Bit-RGB565-Farbwert
- `gfx.clear(col)`
- `gfx.gradient(r1, g1, b1, r2, g2, b2)`
- `gfx.rect(x, y, w, h, col)`
- `gfx.rect_outline(x, y, w, h, fill, rim)`
- `gfx.rect_alpha(x, y, w, h, col, alpha)` (`alpha` 0..255)
- `gfx.circle(cx, cy, r, col)`
- `gfx.line(x0, y0, x1, y1, col)`
- `gfx.text(x, y, text, col [, scale])` (inkl. Umlaute & `ß`)
- `gfx.text_width(text [, scale])`
- `gfx.load_sprite("pfad.png")` → Sprite-ID (max. `256` Sprites inkl. umgefärbter Kopien, bis 512×256 PNG mit Alpha)
- `gfx.recolor_paint(srcId, r, g, b [, dstId])` → erstellt bzw. aktualisiert eine im PSRAM umgefärbte Sprite-Kopie (`dstId` zur leckfreien Wiederverwendung) auf Basis karmesinroter Lackflächen (`#E11D48`) unter Erhalt neutraler Teile (Reifen, Chrom, Pappe, Highlights)
- `gfx.cut(srcId, x, y, w, h)` → neues Bild mit diesem Ausschnitt, `nil` wenn es nicht geht
- `gfx.stamp(dstId, srcId, x, y [, covered])` → legt den Ausschnitt von `srcId` ab (x, y) fest auf `dstId`; `covered`: nur wo `dstId` schon deckt. Nur für Bilder, die noch nicht gezeichnet wurden
- `gfx.builtin_sprite(name)` → Built-in-Sprites (`"lola_sit"`, `"lola_sit_wink"`, `"lola_walk_0"`..`"lola_walk_5"`, `"lola_jump"`, `"lola_climb"`, `"lola_sleep"`, `"lola_snooty"`, `"baby_sleep"`, `"baby_chase_0"`, `"baby_chase_1"`, `"salmon"`, `"kibble"`, `"milk"`, `"cat_flap"`, `"basket"`, `"catmat"`)
- `gfx.sprite(id, x, y [, flipX, scale])`
- `gfx.sprite_size(id)` → `w, h`
- `gfx.sprite_3d(id, cx, bottomY, scale [, shearPx, clipY, flipX])` → Perspektivisch verankertes Billboard mit Kurven-Neigung (`shearPx`) und Horizont-/Hügel-Clipping (`clipY`)
- `gfx.road_seg(yTop, yBot, x0, rw0, x1, rw1, grassCol, curbCol, roadCol, lineCol [, padCol, padLane, puddleCol, puddleLane, checkered])` → Schnelles Scanline-Straßentrapez ohne Overdraw für Pseudo-3D-Rennspiele
- `gfx.bg_scroll(id, y0, scrollX [, targetH])` → Horizontales Parallax-Tiling eines Panoramas (z. B. `512×120` PNG) direkt in den Framebuffer

### 3D-Software-Renderer (`r3d.*`)
Dual-Core Software-3D-Renderer (`LuaRenderer3D`, Core 0 + Core 1 parallel, `MAX_QUADS = 4200` / `MAX_TRIS = 4200`, `8×8` Spatial-Grid-Culling, Band-Binning, Front-to-Back Early-Z, Fixed-Point-Scanlines, `320×166` Half-Res Z-Buffer & `16 × 32×32` RGB565 SRAM-Texturen):
- `r3d.clear()` → leert Geometrie, Gitter und Textur-Scrolls
- `r3d.finalize()` → baut nach dem Streckenbau das statische `8×8`-Spatial-Grid auf
- `r3d.gen_tex(slot, preset, colA [, colB])` → erzeugt prozedurale `32×32`-Kacheltextur im internen SRAM (`slot 1..16`, Presets: `"asphalt"`, `"lawn"`, `"sand"`, `"water"`, `"wood"`, `"facade"`, `"roof"`, `"concrete"`, `"hedge"`, `"parquet"`, `"rug"`, `"sofa"`, `"bookshelf"`, `"tiles"`, `"turbo"`, `"checker"`)
- `r3d.load_tex(slot, pathOrSpriteId)` → lädt PNG/Sprite-ID in Textur-Slot `1..16` (`32×32`)
- `r3d.set_tex_scroll(slot, duPerSec [, dvPerSec])` → animierter UV-Scroll (z. B. fließendes Wasser)
- `r3d.add_tri(x0,y0,z0, x1,y1,z1, x2,y2,z2, col [, maxDist, flags, texId, u0,v0, u1,v1, u2,v2])` → fügt ein echtes 3D-Dreieck hinzu (z. B. für schräge Giebeldächer)
- `r3d.add_quad(x0,y0,z0, x1,y1,z1, x2,y2,z2, x3,y3,z3, col [, maxDist, flags])` → fügt ein flaches 3D-Quad mit optionalem Distanz-LOD (`maxDist`) hinzu
- `r3d.add_quad_tex(x0..z3, col, maxDist, flags, texId [, uScale, vScale])` → kachelbar texturiertes 3D-Quad
- `r3d.add_box(x0, y0, z0, x1, y1, z1, cTop, cSideX, cSideZ, cBot [, maxDist, faceMask, flags])` → 3D-Quader (`faceMask` 6-Bit)
- `r3d.add_box_tex(x0..z1, cTop, cSideX, cSideZ, cBot, maxDist, faceMask, flags, texTop, texSide [, uvScale])` → texturierter 3D-Quader
- `r3d.set_fog(startDist, slope, minMul)` → Tiefen-Cueing / Nebel-Fade
- `r3d.set_res(mode)` → 3D-Renderauflösung (`1 = 320×166`, `2 = 480×249`, `3 = 640×332`)
- `r3d.render(camX, camY, camZ, yaw, pitch [, fov, bgCol])` → rendert die Szene parallel auf beiden Kernen in den `640×332`-Framebuffer
- `r3d.sprite(id, wx, wy, wz, worldH [, shearPx, flipX])` → `vis, sx, sy, sc` (Z-gepuffertes 3D-Billboard-Sprite)
- `r3d.project(wx, wy, wz)` → `vis, sx, sy, sc`
- `r3d.stats()` → `quads, tris`

### Eingabe (`input.*`)
- `input.left()`, `input.right()`, `input.up()`, `input.down()`
- `input.jump()`, `input.action()`
- `input.jump_pressed()`, `input.action_pressed()` (nur Flanke im aktuellen Frame)
- `input.touches()` → Lua-Liste `{ {x=..., y=...}, ... }` in `640×332`-Koordinaten
- `input.key()` → Letzte gedrückte Taste der Tab5-Tastatur (oder `nil`)
- `input.source()` → `"keyboard"`, solange zuletzt die Tab5-Tastatur benutzt wurde. Belegung: `kKbKeys` in `ViewLuaGame.cpp`; Tasten sind echt gehalten und kombinierbar.
- `input.confirm_pressed()` → Auswählen im Menü (Leertaste, Enter, Tipp), anders als `jump_pressed()` ohne „Hoch“
- `input.back_pressed()` → Rücktaste oder Entf
- `game.keyboard_mode(n)` → nur Tab5: `-1` wie Lela OS, `0` aus, `1` an; Rückgabe `true`, wenn die Tastatur steckt
- `game.screen_turn(n)` → nur Tab5: `-1` wie Lela OS, `0` automatisch, `1` normal, `2` gedreht (180°). Beide gelten nur, solange das Spiel läuft; vorher mit `if game.screen_turn then` prüfen.

### Lagesensor / Lenkrad (`imu.*`)
- `imu.available()` → `true`, wenn der Tab5-IMU aktiv ist
- `imu.calibrate()` → Übernimmt die aktuelle Haltung als Neutralpunkt und lädt `lela_remote` (`apx/apy/apz`, `tapTh`)
- `imu.calibrate(true)` → Nullen auf Wunsch des Spielers: Die jetzige Haltung gilt immer, auch schräg und statt der gespeicherten
- `imu.read()` → `steer (-1..1), pitchBack, tapEdge (bool)` (Lenken durch Kippen, Bremsen bei Rückwärtsneigung, Back-Tap-Flanke zum Driften)

### Ton (`sfx.*`)
- `sfx.play(name)` (`"click"`, `"jump"`, `"meow"`, `"hiss"`, `"quack"`, `"dry"`, `"stomp"`, `"worm"`, `"rope"`, `"snuggles"`, `"salmon"`, `"kibble"`, `"milk"`, `"splash"`, `"purr"`, `"hurt"`, `"clear"`, `"victory"`, sowie Renn-SFX `"countdown"`, `"go"`, `"hop"`, `"boost"`, `"spin"`, `"lap"`)
- `sfx.bgm(true/false)` (eingebauter C-Dur-Loop auf Kanal 2)
- `sfx.tone(freq, ms)`
- `sfx.load_wav("datei.wav")` → WAV-ID (8/16-Bit PCM, Mono/Stereo)
- `sfx.play_wav(id [, loop])`
- `sfx.stop()`

### System, Einstellungen & Highscore (`game.*`)
- `game.time()` → Laufzeit in Sekunden
- `game.fps()` → aktuelle Bildrate
- `game.fast(a, b, ...)` → nur Tab5: legt Tabellen und Lua-Funktionen, die in jedem Bild gebraucht werden, ins schnelle interne SRAM (Rückgabe: KB). Knapp, deshalb das Wichtigste zuerst; beim Verlassen des Spiels wird alles frei. Vorher mit `if game.fast then` prüfen.
- `gfx.begin_ui(farbe)` → nur Tab5, als Erstes in `on_draw`: reines Menübild ohne 3D, wird gesammelt und mit beiden Kernen gezeichnet. Vorher mit `if gfx.begin_ui then` prüfen.
- `game.high_score()`, `game.save_score(n)` → dauerhafter Rekord im NVS je Spiel-ID
- `game.load_kv(key [, defaultInt])`, `game.save_kv(key, intVal)` → persistente Ganzzahl-Einstellungen im NVS (`lua_kv`) je Spiel-ID
- `game.set_hud(text)` → Statuszeile oben in der HUD-Leiste
- `game.exit()` → zurück zum Launcher

---

## 5. „Lolas großer Tag“ – SD-DLC Level-Packs (`/games/lola_dlc/`)
Zusätzlich zu den 3 eingebauten Basis-Levels lädt **„Lolas großer Tag“** beliebig viele Zusatzlevel als `.json`-Dateien aus `/sdcard/games/lola_dlc/` (Fallback: `LittleFS /games/lola_dlc/`). Alle DLC-Level erscheinen alphabetisch sortiert direkt im Level-Auswahlmenü als grüne Kacheln.

Fertige **7 5×-XXL Beispiel-Level** (Regengarten XXL, Kater-Revier XXL, Tiefgarage XXL, Familien-Finale XXL, Baumkronen & Wurm-Wiese, Dachboden & Balken-Turm, Waschkeller & Tropf-Rohre) liegen unter [sd_dlc_levels/lola_dlc](file:///C:/Users/Lenovo/Documents/PlatformIO/Lela/sd_dlc_levels/lola_dlc) und können per WLAN-Upload (`id=lola_dlc`) oder über `tools/build_lola_dlc_levels.py` erzeugt und auf das Tab5 übertragen werden.

### JSON-Schema für ein XXL DLC-Level
```json
{
  "title": "Baumkronen & Wurm-Wiese",
  "short": "8 - Baumkronen",
  "theme": "forest",
  "worldW": 16600,
  "worldTopY": -850,
  "rain": false,
  "intro": "Ab in die Baumwipfel!",
  "plats": [[0, 560, 2360, 160, 0]],
  "ladders": [[1170, 220, 560, 44]],
  "trees": [[540, 120, 560, 48, 240]],
  "ropes": [[1100, -180, 210, 0]],
  "wets": [[2360, 560, 130, true]],
  "tufts": [[420, 560]],
  "items": [[410, 480, "milk"], [16360, 560, "catflap"]],
  "friends": [[440, 560, "snuggles"], [4220, 560, "duckling"]],
  "worms": [[1140, 560, 1020, 1320]],
  "beetles": [[820, 560, 700, 980]],
  "hedgehogs": [[2860, 560, 2720, 2980]],
  "vacbots": [[1480, 560, 1320, 1880]],
  "magpies": [[1800, -190, 1500, 2100]],
  "jets": [[1040, 120, 440, 2700, 1100, 0, true]],
  "orangeCats": [[1640, 560, 1450, 1820]],
  "doors": [[540, 560, true, 180, "Keller", 560], [1190, 475, false, 0, "AUSGANG>", 475]],
  "babies": [[2860, 560, 2700, 3250]]
}
```

### Neue Elemente & Mechaniken (XXL Edition)
- **`worldW` & `worldTopY`**: Spielweltbreite bis `24.000 px`, vertikale Kamera (`worldTopY` bis `-1400`) für hohe Bäume und Balkentürme.
- **`theme`**: `"garden"`, `"kitchen"`, `"livingroom"`, `"rain"`, `"dusk"`, `"garage"`, `"forest"`, `"attic"`, `"laundry"`.
- **`plats`**: `[x, y, w, h, style]` (`0` Rasen/Erde, `1` Terracotta/Stein, `2` Holz, `3` Sofa/Schrank, `4` Beton/Rohr oder geparktes Comic-Auto bei `h < 70`).
- **`trees` & `ropes`**: Kletterbäume (`[x, yTop, yBottom, trunkW, canopyW]`) und physikalische Schwing-Seile/Wäscheleinen/Ketten (`[anchorX, anchorY, len, style]` mit `0` Seil, `1` Wäscheleine, `2` Kette — schwingen mit `<` / `>` und abspringen mit `SPRUNG`).
- **`worms`**: **Regenwurm-Jagd** (`[x, y, minX, maxX]`). Regenwürmer versuchen sich bei Annäherung einzugraben — Lola fängt sie direkt oder mit `MIAU` (+120 Punkte & Wurmzähler in der HUD).
- **`beetles` vs. `hedgehogs`**: Auf **Käfer** (`beetles`) springt Lola **von oben drauf** -> Trampolin-Bounce (`+75`), von der Seite zwicken sie. **Stacheligel** (`hedgehogs`) stechen aus jeder Richtung -> sauber überspringen!
- **`vacbots`, `magpies` & `jets`**: **Staubsauger-Roboter** (schnelle Bodenpatrouille), **Elstern** (Wellenflug, mit `MIAU` verscheuchen) und rhythmische **Sprinkler / Tropf-Rohre** (`[x, y, h, periodMs, onMs, phaseMs, fromCeiling]`).
- **`friends` (inkl. Trocken-Korrektur & Mr. Snuggles)**:
  - **`"fox"`**: Bei Regen/Nässe abtrocknen + Mut-Schutz; im Trockenen **Leckerli & Spielangel-Boost** (+Herz, Sprint & Schutz).
  - **`"duckling"`**: Gegner ablenken (`5 s`), Wegweiser-Tipp & **Feder-Sprungboost** (trocknet nur wenn Lola nass ist bzw. es regnet).
  - **`"snuggles"` (Mr. Snuggles)**: Großer getigerter Kater mit normal langen Beinen — hilft per **Räuberleiter** (`12 s` Super-Sprung + Mut-Schutz + Herz).
- **`doors`**: `[x, y, wrong, backX, "Label", backY]`. Falsche Türen (`wrong: true`) beamen Lola zurück nach `(backX, backY)`; grüne Schilder (`wrong: false`) zeigen den sicheren Weg.
- **`babies`**: Mehrere Krabbel-Babys je XXL-Level (`[[x, y, minX, maxX], ...]`), **MIAU** von oben löst `"Guck-Guck!"`-Kicherstarre aus.

---

## 6. „Lola-Kart 3D“ – Eigenständiges SD-Karten-Rennspiel (Lua 5.4)
**„Lola-Kart 3D“** liegt vollständig als eigenständiges, per WLAN editierbares Spiel unter [sd_games_examples/lola_kart](file:///C:/Users/Lenovo/Documents/PlatformIO/Lela/sd_games_examples/lola_kart) bzw. auf der microSD-Karte unter `/sdcard/games/lola_kart/` (ohne Flash-Belegung in der Firmware).

- **Grafik-Engine**: Strecken 1–4 nutzen Pseudo-3D-Straßenprojektion über `gfx.road_seg`, `gfx.sprite_3d` und `gfx.bg_scroll` (4 nahtlose Nano-Banana-3-Panoramen, echte 3/4-Kurven-Sprites für alle 9 Fahrer, 3-spurige Markierungen, Katzenohr-Startbögen, themenspezifische Props, Motor-Wippen, Auspuffwölkchen, Sternschnuppen, Konfetti, Siegerehrungs-Feuerwerk & Live-Minimap) auf `640×332 → 1280×664` (`2,0×` Hardware-PPA). **Strecke 5** nutzt den echten C++-Software-3D-Renderer (`LuaRenderer3D` / `r3d.*` mit 16-Bit-`1/z`-Z-Buffer, Distanz-LOD, Frustum-/Backface-Culling, Near-Plane-Clipping & Depth-Cueing) **ohne 2D-Hintergrundsprite**.
- **5 wählbare Strecken & Gimmicks**:
  1. **Pfoten-Ring**: Klassischer Stadion-Asphaltkurs mit Milch-Turbo und Pfützen.
  2. **Garten-Rallye**: Warmer Terrakotta-Gartenweg mit Katzenminze-Turbo, Gartenzwergen, Sonnenblumen, Gießkannen, Vogelhäusern & Rasensprenger-Pfützen.
  3. **Wohnzimmer-Drift**: Honig-Parkett mit Teppich-Curbs, **rotem Sofa**, **Vinyl-Plattenspieler**, Kratzbäumen, Körbchen, Bauklötzen, Vinyl-Beat-Turbo, **Sofakissen-Sprungrampen** und **2 patrouillierenden Saugrobotern („Robo-Feger“)**, die man mit Sprüngen oder Schlenkern umkurvt.
  4. **Mondschein-Dächer**: Schiefer-Dachpiste unter Sternenhimmel mit Katzohren-Laternen, schläfriger Eule, Sternlaternen, **Sternschnuppen am Himmel**, **Dachsprung-Rampen** und **Sternenstaub-Turbo**.
  5. **Wohnzimmer-Zoomies (Echtes 3D-Wohnzimmer ohne Hintergrundsprite, `320 × 360 × 140` Welteinheiten, `480` Spline-Segmente)**: Großzügiger Mario-Kart-Maßstab mit `SEG_LEN = 480` (`TRACK_LEN = 230400`, ca. `2 Min/Runde` bzw. `~6 Min` bei 3 Runden) und `12,0` Einheiten Fahrbahnbreite (`hw = 6.0`). Der geschlossene Rundkurs führt über **8 Sektoren** durch Bodenrunde und Möbel-Skyway (Parkettkacheln, Geometrie-Teppich, Balkonfenster + Katzenbett + Aussicht, Bücherregale, Snowboard-Deckenlampe, rotes L-Sofa, Eiche-Esstisch, TV-Wand mit Plattenspieler/AVR/TV/Porträtbild & Teufel-Standboxen) inkl. gelb/oranger Kurven-Pfeiltafeln, Grundriss-Minimap & Ebenen-HUD (`EBENE: ...`). Für die Lenkung kommt eine echte `relYaw`-Heading-Lenkphysik zum Einsatz (mit `Hilfe: AUS` als Default über den NVS-Key `"assist3"`).
- **Lola-Cup (Grand Prix) & Siegerehrung**:
  - Im Hauptmenü wählbar zwischen **GRAND PRIX** (5 Rennen am Stück mit festem 6er-Fahrerfeld, Max `50 Pkt`) und **EINZEL** (freie Streckenwahl).
  - Punkteverteilung je Rennen (`10 · 8 · 6 · 4 · 2 · 1`), Zwischenstandstabelle (`gp_standings`) nach jedem Lauf und abschließendes **3-Stufen-Siegertreppchen** mit **separaten jubelnden Front-Sprites aller 9 Charaktere**, Gold-/Silber-/Bronze-Pokal, Feuerwerk, Konfetti und persistentem Cup-Rekord je Tempostufe (`gp_best_<tier>`, `gp_medal_<tier>`).
- **9 wählbare Fahrer (Rück-, Kurven- & Siegerehrungs-Frontansicht)**: **Lola** (asch-taupe-schwarze Tabby-Fellzeichnung + schneeweiße Halskrause), **Mr. Snuggles**, **Fuchs**, **Entenküken** (mit goldener Krone), **Oranger Kater**, **Baby**, **Dobby** (weißer Staubsauger-Roboter mit großen Glubschaugen, blauer LED, Elfenohren & Socke), **Herr Pinguin** und **Frau Pinguin** — jeweils mit individuellen Charakter-Sprüchen (`CHAR_QUIPS`).
- **3 Tempostufen**: `1: Gemütlich (50cc, Standard)`, `2: Flott (100cc)` und `3: Turbo (150cc)` mit separater NVS-Bestzeit je Strecke & Klasse (`game.load_kv`/`save_kv`).
- **Steuerung & Fahrphysik**:
  - **Transparente Eck-Steuerung**: Große durchscheinende Touchflächen ganz **unten links (`<`)** und **unten rechts (`>`)** plus `BREMSE`, `DRIFT` und `ITEM` sowie A164-Tastatur.
  - **Kein Autosteuern als Standard** (`Hilfe: AUS` ohne Kurvendämpfung; optional `Hilfe: AN` und invertiertes `IMU-Lenkrad` im Menü zuschaltbar). Faires KI-Tempo ohne Gummiband-Effekt.
  - **Auslauf- & Reset-Logik**: Neben der Strecke bremst das Kart kontinuierlich bis zum Stillstand (`0 km/h`) ab und wird nach kurzem Stopp automatisch an derselben `z`-Position wieder auf die Streckenmitte gesetzt.
- **Items**: `ABSCHUSS` (zielsuchender Wollknäuel), `UNVERW.` (`6 s` Unverwundbarkeits-Schild inkl. Wegrempeln & ohne Offroad-Bremse), `BOOST` (Milch-Turbo) und `NAPF` (Futter-Falle).
