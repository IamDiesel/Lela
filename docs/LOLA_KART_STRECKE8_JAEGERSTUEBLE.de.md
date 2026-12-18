# Lola-Kart 3D – Strecke 8 „Jaegerstueble-Weihnacht“

> **Stand:** 18.12.2026 · **Typ:** 3D-Rundkurs (Weihnachten, blaue Stunde) · **Segmente:** 420 · **Quads:** ~3.430 von 4.200

## 1. Streckenverlauf

Die Strecke liegt am Jägerstüble an der B192 (Gargellnerstraße, Vorarlberg) und folgt dem Luftbild:

| Zone | Name im HUD | Inhalt |
|---|---|---|
| 1 | STUEBLE-VORPLATZ | Start/Ziel vor der Hütte, Startbogen mit Banner, Christbaum, Riesen-Geschenke, Schneemann-Familie, Schnee-Lola, zwei verschneite Autos. Durchfahrt zwischen Garage (links) und Hütte (rechts). |
| 2 | GLUEHWEIN-WIESE | Hinter der Hütte über die Wiese: Glühweinstand, zwei Schneeball-Schneemänner (Hindernis „snowball“), Maisäß-Hütte, Schneewehen. |
| 3 | STUEBLE-SCHANZE | Rechtsbogen zur Holz-Schanze (rot-weiße Ränder, Gerüst). Absprung → Gleitflug den Hang hinunter → Landung auf der B192. Seitlich von der Schanze kann man abstürzen. |
| 4 | B192 TALWAERTS | Asphalt mit Mittellinie, Leitplanke zum Suggadinbach, Leitpfosten, Schneehaufen, Glatteis-S-Kurve, Rentier-Wechsel (Hindernis „reindeer“). Am Gegenhang Kapelle und Nachbarhof. |
| 5 | ABZWEIG STUEBLE | Rechts ab in die Auffahrt, grünes Wegweiser-Schild „Jägerstüble“. |
| 6 | ZUGGERWALD-KEHRE | Kehre durch den Wald, Eis im Schatten, Rodler (Hindernis „rodler“), Rodel-Warnschilder. |
| 7 | LATERNEN-AUFFAHRT | Auffahrt mit Laternen-Allee, Hochsitz mit Fernglas-Katze, zweiter Rodler. |
| 8 | LICHTER-ZIEL | Einfahrt auf den Vorplatz. |

Laufzeit-Deko: funkelnde Lichterketten (Hütte, Garage, Christbaum, Stand, Startbogen), warme Fenster, Kaminrauch, ein Rentierschlitten mit Weihnachtskatze am Himmel und Schneefall mit Kamera-Parallaxe.

## 2. Dateien

| Datei | Inhalt |
|---|---|
| `sd_games_examples/lola_kart/tracks/track8_jaegerstueble.lua` | Streckenbau `G.buildJaeger3D()`, Gelände, Gebäude, Props, Hindernisse, Laufzeit-Deko (Namensraum `G.J8`) |
| `sd_games_examples/lola_kart/data/track8_jaegerstueble_data.lua` | Registrierung in `G.TRACKS` inkl. Track-Hooks, Zonen-Namen/Callouts, Sprüche aller 9 Fahrer (`G.trackQuip`) |
| `sd_games_examples/lola_kart/sprites/prop_j8_*.png` (+ `.r565`) | 25 Billboard-Sprites |
| `sd_games_examples/lola_kart/sprites/tex_j8_*.png` | 13 Kacheltexturen 32×32 für `r3d.load_tex` |
| `sd_games_examples/lola_kart/sprites/pano_track8.png` (+ `.r565`) | Panorama 512×128, blaue Stunde |
| `tools/build_track8_jaeger_assets.py` | Erzeugt alle Grafiken prozedural (Pillow + numpy), reproduzierbar |
| `tools/apply_track8_integration.py` | Einmal-Patch der gemeinsamen Module (prüft jeden Anker, schreibt nur bei vollständigem Treffer) |

## 3. Generische Track-Hooks (neu in den gemeinsamen Modulen)

Statt weiterer `trackIdx == 8`-Abfragen kann jede Strecke optionale Felder in ihrem `G.TRACKS`-Eintrag anbieten. Die Strecken 1 bis 7 verhalten sich unverändert.

| Feld | Genutzt in | Zweck |
|---|---|---|
| `build()` | `track_classic.lua` `G.buildTrack` | Eigener 3D-Aufbau |
| `loadAssets()` / `unloadAssets()` | `state.lua` | Sprites laden bzw. beim Streckenwechsel freigeben |
| `camLim = {xMax,zMax,yMin,yMax}` | `renderer3d.lua` | Kamera-Weltgrenzen |
| `skyClear = {r,g,b}` | `renderer3d.lua` | Hintergrundfarbe |
| `drawDecorWorld(now)` | `renderer3d.lua` nach `r3d.render` | Lichter, Rauch, Schlitten |
| `drawDecorScreen(now)` | `renderer3d.lua` vor dem HUD | Schneefall |
| `drawMinimapDecor()` | `ui.lua` | Minimap-Hintergrund |
| `zoneNames` / `zoneCallouts` | `ui.lua` / `physics.lua` | HUD-Ebene und Zonen-Ansagen |
| `launchTxt` / `iceTxt` | `physics.lua` | Sprungansage / Glatteis-Hinweis |
| `hudCol` | `ui.lua` | Farbe der HUD-Leiste |

Weitere generische Felder:

- **Segment:** `seg.solidGround = true` verhindert den Plateau-Absturz bei `wy >= 4`, wenn neben der Fahrbahn Gelände ist. `seg.shadowY` legt die Schattenhöhe über Sprunglücken fest.
- **Hindernis:** `ob.h` setzt die Sprite-Höhe. `ob.hitKey` und `ob.okKey` sind Spruch-Schlüssel für `G.trackQuip`.
- **Sprüche:** `G.trackQuip(drvIdx, key, fallback)` ist in `drivers.lua` definiert und wird von Strecken-Datenmodulen verkettet überschrieben.
- **Menü:** Die Navigation zählt die Strecken jetzt über `#G.TRACKS`. Die Button-Fokusse sind `MP.FOCUS_KART = 101` und `MP.FOCUS_START = 102` (vorher 8/9). Die GP-Liste und die Punkteanzeige (`#G.TRACKS * 10`) passen sich automatisch an.

## 4. Bekanntes Problem: `r3d.add_quad_sprite` im Host-Build

Auf dem Linux-/Android-Host (`LelaKartHost`) erscheinen Quads aus `r3d.add_quad_sprite` als **reinweiße Flächen**. Das betrifft auch RGBA-Sprites. Die Fehlersuche hat ergeben:

- Die Registrierung (`s_sprTex`, Slot) und die Rasterung (`writeSpanSpr`) schreiben die richtigen Farbwerte in das Band.
- Vermutlich werden die Pixel **nach** der Rasterung überschrieben, oder ein anderer Pfad zeichnet sie erneut flach in `0xFFFF`. Die genaue Ursache ist noch offen.

Strecke 8 nutzt deshalb keine Bild-Quads. Fenster, Tür und Tor sind Geometrie mit `flags = 3` (beidseitig, ohne Nebel = leuchtend), Schild und Banner sind Billboards. Ob das Problem auch auf dem Tab5 auftritt, ist noch offen. Das Wohnzimmerfenster in Strecke 5 nutzt dieselbe Funktion.

## 5. Grafiken neu erzeugen und verteilen

```powershell
python tools\build_track8_jaeger_assets.py            # Sprites, Texturen, Panorama, .r565
powershell -ExecutionPolicy Bypass -File tools\sync_games.ps1   # nach Android-Assets & Linux-dist
python tools\upload_game.py ...                       # Tab5 per WLAN (siehe Tool)
```
