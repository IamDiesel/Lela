# Lola-Kart 3D – Engine-Turbo & Detail-Refactor (Phase 1 & Phase 2)

> **Status:** Abgestimmter Architektur- und Umsetzungsplan (Stand: Dezember 2026)  
> **Ziel-Hardware:** M5Stack Tab5 · ESP32-P4 (Dual-Core RISC-V @ 360 MHz, 768 KB interner SRAM, 32 MB PSRAM, 2D Hardware-PPA 2×-Skalierung)  
> **Betroffene Strecken in Phase 2:** Strecke 5 (`Wohnzimmer-Zoomies`) und Strecke 6 (`Lolas großer Ausflug`)

---

## 1. Zielsetzung & Ist-Analyse

Die beiden echten 3D-Rundkurse (Strecke 5 und Strecke 6) laufen aktuell bei **640p** (`640×332` → per PPA auf `1280×664` skaliert) mit **~14–17 FPS** und wirken trotz komplexer Streckenführung optisch noch relativ „klotzig“, weil ausschließlich einfarbige Quader/Quads gerendert werden.  
Auf dem **ESP32-P4** sind gleichzeitig Klassiker wie *Tomb Raider (OpenLara)* oder GBA-Emulation flüssig möglich – wir nutzen die Hardware also noch lange nicht aus.

### 1.1 Gemessene Ist-Werte auf dem Tab5 (Baseline)

| Kennzahl | Strecke 5 (`Wohnzimmer-Zoomies`) | Strecke 6 (`Lolas großer Ausflug`) | Quelle |
|---|---:|---:|---|
| Auflösung (`s_resMode = 3`) | `640×332` (2× PPA) | `640×332` (2× PPA) | `LuaRenderer3D.cpp` |
| Bildrate (`[LuaPerf]`) | `14.9–17.6 FPS` | `14.0–16.1 FPS` | Serienlog `COM13` |
| `render`-Dauer | `45.1–51.6 ms` | `46.7–58.3 ms` | `recordPerf()` |
| `sync` + `ppa` | `0.5–0.6 ms` + `0.4 ms` | `0.5 ms` + `0.4 ms` | `ViewLuaGame.cpp` |
| Interner SRAM frei (im Rennen) | `~156–159 KB` (größter Block `91–119 KB`) | `~156–159 KB` | `[Heap]`-Log |
| PSRAM frei (im Rennen) | `~21,2 MB` | `~21,2 MB` | `status` |
| Maximale Quads / Sprite-Slots | `3600 Quads` / `256 Sprites` | `3600 Quads` / `256 Sprites` | `LuaRenderer3D.cpp` / `ViewLuaGame.cpp` |

### 1.2 Die 5 Haupt-Flaschenhälse in `LuaRenderer3D.cpp` & `ViewLuaGame.cpp`

1. **Single-Core-Rendering (~1,8× Potenzial ungenutzt):**  
   `LuaRenderer3D::render()` läuft komplett auf einem CPU-Kern im LVGL-Timer (`luaTimerCb`), während der zweite Kern während eines Rennens fast nichts zu tun hat.
2. **Brute-Force-Durchlauf über alle Quads & alle Bänder (~2–3× Overdraw/Check-Overhead):**  
   - **Phase 1** iteriert pro Frame linear über alle `~2.400 Quads` im PSRAM – es fehlt eine räumliche Einteilung (*Spatial Grid*).
   - **Phase 2** prüft in **jedem der 16 Bänder** (bei `640p`, `bandH = 21`) noch einmal linear **alle `~1.200` sichtbaren Dreiecke** (`16 × 1.200 ≈ 19.200` Tests/Frame), statt Dreiecke vorab in Band-Listen einzusortieren (*Band-Binning*).
3. **Float-Arithmetik pro Scanline + unsortierter Overdraw + voller PSRAM-Z-Buffer:**  
   - `rasterTriBand()` ruft in **jeder Scanline** `ceilf`, `floorf`, `lrintf` und mehrere Float-Operationen auf statt einmaliger 16.16-Fixed-Point-Vorberechnung.
   - Dreiecke werden in Einfügereihenfolge gerastert – weit entfernte Boden- und Wandflächen werden oft 3–4× gezeichnet und danach überdeckt.
   - Bei `640p` schreibt `memcpy(s_zbufHalf + by0 * rw, ...)` pro Frame **`426 KB` Z-Buffer ins langsamere PSRAM**, obwohl 3D-Sprites (`drawSpritePng`) mit halber Z-Buffer-Auflösung (`106 KB`) exakt genauso sauber verdeckt werden.
4. **Reines Flat-Shading ohne Texturen, Dreiecke & 3D-Billboards:**  
   Der detailarme Look entsteht primär durch einfarbige Rechtecke – nicht durch fehlende Polygonzahl. *Tomb Raider* und *Mario Kart 64* erzielen ihre Wirkung durch **kachelbare Texturen** (Fassade, Dachziegel, Holz, Rasen, Asphalt, Wasser), **Dreiecke** für Schrägdächer/Rampen und **2D-Comic-Sprites (Billboards)** mit Z-Buffer.
5. **Watchdog-Druck bei `> 50 ms` Blockade:**  
   Sobald `render` >55 ms dauert und gleichzeitig serielle Transfers (`DiagRemote` Screenshot) oder WiFi laufen, sinkt die Reserve bis zum Watchdog-Reset.

### 1.3 Warum eigene Engine aufrüsten statt Fremd-Library?

| Ansatz | Vorteil | Nachteil | Bewertung |
|---|---|---|---|
| **TinyGL / generische Soft-3D-Lib** | Standard-OpenGL-Teilmenge | Keine Band-Trennung für internen SRAM, keine direkte Integration in unseren 2×-Hardware-PPA, eigener Z-Buffer für Comic-Sprites fehlt | Unpassend für P4-SRAM-Budget |
| **OpenLara / GBA-Port** | Hochspezialisiert auf deren Datenformat | Fest auf fremdes Level-/ROM-Format verdrahtet, nicht von Lua aus skriptbar | Als Ideenquelle top, nicht als Lib nutzbar |
| **Upgrade `LuaRenderer3D.cpp` (627 Z.)** | Exakt auf Tab5 (SRAM-Bänder + PSRAM-FB + PPA + Lua-Sprites) zugeschnitten, voll rückwärtskompatibel | Muss selbst implementiert & getestet werden | **Klar beste Wahl** |

### 1.4 Konkrete Praxis-Beobachtungen aus Strecke 6 (Live-Test)

Aus dem ersten Fahrtest auf **Strecke 6 (`Lolas großer Ausflug`)** kommen 4 gezielte Punkte hinzu, die im Refactor direkt mitbehoben werden:

1. **Startfeld auf dem Balkon etwas zu eng:**  
   Die Startgerade auf dem Balkon hat aktuell nur `hw = 5.5` über ca. `40` Einheiten vor der Kurve zur schmalen Katzenleiter (`hw = 4.7`) – alle 6 Karts stehen beim Start zu gedrängt.
2. **Ruckeln auf dem Balkon (`Y = 24`):**  
   Aus der erhöhten Balkon-Perspektive liegen fast alle Gebäude, Bodenkacheln, der Spielplatz und das Flussband gleichzeitig im Kamerakegel (*Frustum-Spitze* mit 3–4× Overdraw).
3. **Ruckeln beim Runterfahren vom Balkon (`Y = 24 → 0`):**  
   Steile Rampenneigung, ungefilterte Steigungs-Tangente (`ty`) im Kamera-Zielpunkt (`lookY`) und die harte Gleiter-Schwerkraftklemme (`hopVz = max(-45)`) führen zusammen mit der Frustum-Last zu spürbarem Kamera-Wippen und FPS-Einbrüchen.
4. **Ruckeln beim Hochfahren aus der Tiefgarage auf den Balkon (`Y = -14 → +30 → +24`):**  
   - In `drawWorld3D()` klemmt `if pTun == 3 and cam3dY > -3.6` die Kamera hart unter der Tunneldecke fest; ab Segment `433` springt `cam3dY` dann abrupt hoch in die steile Ausfahrt.
   - Gleichzeitig tauchen beim Rausfahren schlagartig sämtliche Außen-Gebäude und das Nord-Balkonhaus ins Frustum auf (*Frame-Time-Spike*).

---

## 2. Architektur-Zielbild (Phase 1 Pipeline)

```mermaid
flowchart LR
    LUA["Lua 5.4 (Core 1): Kamera & 3D-Sprites vorbereiten"] --> P1["Phase 1 (Core 1): Spatial-Grid-Culling + Projektion + Front-to-Back + Band-Binning"]
    P1 --> W0["Core 0 Worker: Ungerade SRAM-Baender (bandH=12) texturiert + Fixed-Point"]
    P1 --> W1["Core 1 Main: Gerade SRAM-Baender (bandH=12) texturiert + Fixed-Point"]
    W0 --> FB["PSRAM Framebuffer (640x332 RGB565) + Half-Res Z-Buffer (320x166)"]
    W1 --> FB
    FB --> SPR["Z-getestete Comic-Billboards (Karts, Props, Hindernisse) + HUD"]
    SPR --> PPA["Hardware-PPA 2x -> 1280x664 Display"]
```

---

## 3. Phase 1 – 3D-Engine-Turbo („PS1 / N64-Upgrade“)

**Betroffene Dateien:**  
- [LuaRenderer3D.h](file:///C:/Users/Lenovo/Documents/PlatformIO/Lela/src/gui/game/LuaRenderer3D.h)  
- [LuaRenderer3D.cpp](file:///C:/Users/Lenovo/Documents/PlatformIO/Lela/src/gui/game/LuaRenderer3D.cpp)  
- [ViewLuaGame.cpp](file:///C:/Users/Lenovo/Documents/PlatformIO/Lela/src/gui/game/ViewLuaGame.cpp)  
- [SPIELE_LAUNCHER_SDK.de.md](file:///C:/Users/Lenovo/Documents/PlatformIO/Lela/docs/SPIELE_LAUNCHER_SDK.de.md)

### 3.1 Dual-Core Band-Rasterizer (Core 0 + Core 1 parallel)
- **Worker-Task:** Ein einmalig angelegter FreeRTOS-Task `r3d_worker` gepinnt auf **Core 0** (`Stack 4096 B`, `Priorität 3`, aktiv nur solange `render()` Phase 2 läuft; sauber gestoppt über `release()`).
- **Synchronisation:** Leichtgewichtige FreeRTOS Direct-to-Task Notifications (`xTaskNotifyGive` / `ulTaskNotifyTake`) ohne Heap-Allokation pro Frame.
- **Lastverteilung:** `Core 1` (LVGL-Loop) und `Core 0` (`r3d_worker`) holen sich dynamisch über ein `std::atomic<int> s_nextBand` das jeweils nächste Band (`fetch_add(1)`). Damit bleibt automatisch der schnellere Kern nicht idle, falls ein Band mehr Geometrie enthält als das nächste.
- **Getrennte SRAM-Puffer statt großem Einzelblock:** Bei `640p` (`rw=640`, `bandH=12`) benötigt ein Kern nur noch `640 × 12 × 2 = 15.360 B` Farbe + `15.360 B` Z-Buffer = `30.720 B`. Für beide Kerne zusammen also **4× `15 KB` Blöcke (`61,4 KB`)** – passt problemlos selbst dann, wenn der größte zusammenhängende interne SRAM-Block nur `91 KB` beträgt!

### 3.2 Spatial-Grid-Culling (8×8-Weltgitter) & Band-Binning
- **Statisches 8×8-Weltgitter (`r3d.finalize()`):**
  - Nach dem Aufbau einer Strecke in `buildOuting3D()` / `buildZoomies3D()` berechnet `finalize()` die 2D-XZ-Bounding-Box der gesamten Welt, teilt sie in `8×8 = 64` Zellen und speichert für jede Zelle eine kompakte Index-Liste der darin liegenden Quads/Dreiecke (`s_gridCells[64]` + `uint16_t s_gridRefs[]` im PSRAM).
  - Unbewegliche Objekte jenseits `maxDist2` (oder Zellen, die komplett hinter der Kamera / außerhalb des Sichtkegels liegen) werden **zellweise** in O(1) verworfen statt pro Quad.
  - Quads, die über mehrere Zellen ragen (z. B. große Bodenflächen), werden einmalig per Bitset (`s_quadSeenBits`, `3600 Bit = 450 B`) pro Frame gegen Doppelprojektion geschützt.
- **Per-Band Triangle Binning:**
  - Am Ende von Phase 1 wird jedes sichtbare `Tri2D` anhand seines `[yStart .. yEnd]` in verkettete Band-Listen eingetragen (`int16_t s_bandHead[MAX_BANDS]`, `int16_t s_triNext[MAX_TRIS]`, `MAX_BANDS = 32` → `~7,2 KB`).
  - Phase 2 berührt pro Band **nur noch** die Dreiecke, die dieses Band tatsächlich schneiden (typischerweise `15–25 %` statt `100 %`).

### 3.3 Fixed-Point-Scanlines, Front-to-Back-Sortierung & Half-Res Z-Buffer
- **Compiler & Fixed-Point (`#pragma GCC optimize ("O3")`):**
  - `rasterTriBand()` eliminiert `ceilf`, `floorf` und `lrintf` aus der inneren Scanline-Schleife und nutzt `16.16` Fixed-Point für `xL`, `xR` sowie Texturkoordinaten `u`, `v` und `1/z`.
- **Front-to-Back Sortierung:**
  - Vor dem Band-Binning werden die sichtbaren `Tri2D` über eine schnelle 16-Bit-Key-Sortierung (nach `max(iz)` bzw. mittlerem `1/z`, absteigend = **vorne nach hinten**) geordnet. Dadurch greift der Early-Z-Reject im Band-Z-Buffer (`if (k > zrow[x])`), bevor Textur-Lookups oder Writes passieren.
- **Half-Res Z-Buffer (`s_zbufHalf` gedeckelt auf `<= 320×166`):**
  - Egal ob in `320p`, `480p` oder `640p` gerendert wird: der persistente PSRAM-Z-Buffer für nachgelagerte `drawSpritePng()`-Aufrufe belegt maximal `320 × 166 × 2 = 106.240 B` (statt `426 KB` bei `640p`), spart also `~320 KB` PSRAM-Bandbreite pro Frame. Bei `640p` wird einfach jedes 2×2-Max/Center-Pixel in `s_zbufHalf` abgelegt.

### 3.4 Kachelbare `32×32` RGB565 Texturen im internen SRAM & echte Dreiecke
- **Texturen im schnellen SRAM:**
  - **16 Slots × `32 × 32 × 2 B` = exakt `32 KB` interner SRAM** (eine einzelne Allokation mit `MALLOC_CAP_INTERNAL`, sehr cache-freundlich).
  - Schnelles Bitmask-Tiling ohne Modulo: `tex[((v >> 16) & 31) << 5 | ((u >> 16) & 31)]`.
  - **Perspektivkorrekte UVs mit PS1/Quake-Unterteilung:** `u/z` und `v/z` werden linear interpoliert und nur **alle 16 Pixel** einmal durch `1/z` geteilt (klassischer Software-Rasterizer-Trick: perfekte Perspektive ohne stehende „schwimmende“ Straßenlinien bei `16×` weniger Divisionen!).
  - **Vorberechnete Fog-LUT oder schnelle RGB565-Helligkeits-Stufen:** Pro `Tri2D` wird der `mul256`-Wert bereits in Phase 1 berechnet; bei texturierten Dreiecken greift ein extrem schnelles Shift/Mask-Shading (`4` bis `8` Stufen über `(c & mask) >> 1` additiv kombiniert – null Multiplikationen pro Pixel!).
  - **Animierte Texturen:** `r3d.set_tex_scroll(slot, uSpeed, vSpeed)` erlaubt fließendes Flusswasser oder leuchtende Boost-Pfeile ohne einzige CPU-Geometrie-Änderung!
- **Echte 3D-Dreiecke (`r3d.add_tri`):**
  - Ermöglicht **echte spitze/schräge Hausdächer**, runde Türmchendächer auf der Holzburg, abgeschrägte Böschungen und schräge Tunnelportale statt nur klotziger Quader.

### 3.5 Neue Lua-API (100 % rückwärtskompatibel)

Bestehende `r3d.add_quad`, `r3d.add_box`, `r3d.render`, `r3d.sprite`, `r3d.project` bleiben unverändert funktionsfähig (alte Tracks laufen ohne Anpassung weiter):

| Lua-Aufruf | Zweck |
|---|---|
| `r3d.finalize()` | Baut nach dem Streckenbau das `8×8`-Spatial-Grid auf (einmalig pro Rennstart) |
| `r3d.gen_tex(slot, preset, col1, col2)` | Erzeugt prozedurale `32×32` RGB565-Kacheltextur im internen SRAM (Asphalt, Rasen, Wasser, Holz, Ziegel, Sand, Parkett, Beton, Fenster-Fassade) – 0 SD-Ladezeit! |
| `r3d.load_tex(slot, pngPath)` | Lädt optional eine vorbereitete `32×32`-PNG-Textur in Slot `1..16` |
| `r3d.set_tex_scroll(slot, du, dv)` | Animierter UV-Versatz pro Sekunde (z. B. fließender Fluss / Boost-Streifen) |
| `r3d.add_tri(x1,y1,z1, x2,y2,z2, x3,y3,z3, col, maxDist, flags [, texSlot, u1,v1, u2,v2, u3,v3])` | Fügt echtes 3D-Dreieck hinzu (optional mit Textur-Slot & UVs in Kacheleinheiten) |
| `r3d.add_quad_tex(x1..z4, col, maxDist, flags, texSlot, uScale, vScale)` | Fügt kachelbar texturiertes Quad hinzu (automatische UV-Skalierung je nach Flächengröße) |
| `r3d.add_box_tex(x0,y0,z0, x1,y1,z1, cTop,cSideX,cSideZ,cBot, maxDist, faceMask, flags, texTop, texSide, uvScale)` | Box mit optional getrennter Dach-/Wand-Textur |

### 3.6 SRAM- & PSRAM-Budget-Check (Phase 1)

| Puffer | Ort | Größe | Bemerkung |
|---|---|---:|---|
| 4 Band-Puffer (`2 Kerne × 2 × 640×12×2 B`) | Interner SRAM | `61,4 KB` | 4 kleine getrennte `15 KB`-Blöcke |
| 16 Texturen (`16 × 32×32 × 2 B`) | Interner SRAM | `32,0 KB` | Eine `32 KB`-Allokation |
| Core 0 `r3d_worker` Stack | Interner SRAM | `4,0 KB` | Nur bei Bedarf während Lua-3D aktiv |
| **Summe neuer interner SRAM** | **Interner SRAM** | **`97,4 KB`** | Vorher `~27 KB` im Band-Betrieb → Delta `+70 KB` *(Hinweis: vor dem Start stehen ~156–210 KB interner SRAM frei, verbleiben **~85–115 KB** für WiFi/DMA!)* |
| `Quad3D` + `Tri2D` + Grid + Band-Bins + Half-Z | PSRAM | `~750 KB` | Bei >21 MB freiem PSRAM komplett unkritisch |

> [!TIP]
> Sollte der interne SRAM durch gleichzeitige Audio- + WiFi-Puffer unter `110 KB` fallen, fällt `bandH` automatisch auf `8` Zeilen (`10,2 KB` pro Puffer → spart `20 KB` SRAM) oder `s_resMode == 3` nutzt optional nur `8` Textur-Slots (`16 KB`).

### 3.7 Erwartete Performance-Ziele nach Phase 1

| Auflösung | Aktuell | Ziel nach Phase 1 (mit Texturen!) |
|---|---:|---:|
| `480p` (`s_resMode = 2`, Standard) | `~18–20 FPS` | **`35–45 FPS`** (`render < 18 ms`) |
| `640p` (`s_resMode = 3`) | `14–17 FPS` | **`25–35 FPS`** (`render < 26 ms`) |

---

## 4. Phase 2 – Standardelemente-Baukasten & Detail-Ausbau (Strecke 5 & 6)

Mit den in Phase 1 geschaffenen Texturen, Dreiecken und FPS-Reserven werden **beide 3D-Strecken** mit einem gemeinsamen, wiederverwendbaren Baukasten auf liebevolles **Mario-Kart-64- / PS1-Comic-Niveau** gebracht.

> [!IMPORTANT]
> **Datenschutz-Regel (Strecke 6):** Es werden weiterhin **keinerlei echte Straßennamen, Hausnummern, Orts- oder Firmennamen** in Grafiken, Schildern, Code oder Texten verwendet.

### 4.1 Die 16 Standard-Kacheltexturen (`32×32` px)

Prozedural in `r3d.gen_tex` bzw. als kleine Kachel-PNGs erzeugt:

| Slot | Name | Verwendung (Strecke 5 / Strecke 6) |
|---:|---|---|
| 1 | `TEX_ASPHALT` | Straßenbelag mit feiner Körnung & hellem Rand (Strecke 6) |
| 2 | `TEX_LAWN` | Frisch gemähte Wiese mit dezenten Grashalmen (Strecke 6) |
| 3 | `TEX_SAND` | Warmer Spielplatz-Sandkasten mit Körnung (Strecke 6) |
| 4 | `TEX_WATER` | Schimmerndes Flusswasser mit Wellen + UV-Scroll (Strecke 6) |
| 5 | `TEX_WOOD` | Warme Holzplanken für Katzenleiter, Holzburg & Esstisch (Strecke 5 & 6) |
| 6 | `TEX_FACADE` | Helle Hauswand mit Fensterraster & Putz-Schattierung (Strecke 6) |
| 7 | `TEX_ROOF_BRN` | Braune Dachziegel (Strecke 6) |
| 8 | `TEX_ROOF_RED` | Terracotta/Rote Dachziegel + Spielplatz-Türmchendach (Strecke 6) |
| 9 | `TEX_CONCRETE` | Tiefgaragen-Beton + gelb-schwarze Sicherheitsstreifen (Strecke 6) |
| 10 | `TEX_HEDGE` | Dichtes Blätterwerk für Bäume, Hecken & Fluss-Büsche (Strecke 6) |
| 11 | `TEX_PARQUET` | Warmes Eichen-Fischgrät-/Plankenparkett (Strecke 5) |
| 12 | `TEX_RUG` | Buntes Geometrie-Teppichmuster mit Stoffstruktur (Strecke 5) |
| 13 | `TEX_SOFA_RED` | Tiefroter Polsterstoff mit Struktur für das L-Sofa (Strecke 5) |
| 14 | `TEX_BOOKSHELF` | Weiße Regalböden mit bunten Buchrücken-Kacheln (Strecke 5) |
| 15 | `TEX_TILES` | Balkon-/Terrassen-Platten (Strecke 5 & 6) |
| 16 | `TEX_TURBO` | Leuchtende Pfeil-/Katzenpfoten-Kachel für Boost-Pads & Gleiter-Rampen (Strecke 5 & 6) |

### 4.2 Nano-Banana-3 Comic-Billboard-Standardprops (`prop_*.png`)

Durch `MAX_LUA_SPRITES = 256` sind nach unseren 4-Winkel-Karts (`~144` genutzte Slots) noch **~110 Sprite-Slots frei**! Mit **~18–22 neuen Comic-Sprites** (über ein neues Skript `tools/build_track_props.py` mit `--upload`) bleiben noch ~88 Slots als Reserve:

1. **Sheet 1 – Outdoor-Natur & Anlage (64×64 / 96×96 PNG):**
   - `prop_tree_round.png` (buschiger Comic-Laubbaum mit Stamm & Schatten)
   - `prop_tree_pine.png` (schlanker Parkbaum / Ufer-Pappel)
   - `prop_bush_flower.png` (Heckenbusch mit bunten Blüten)
   - `prop_lamp.png` (moderne Weglaterne mit warmem Lichtkopf)
   - `prop_bench.png` (Holz-/Metall-Parkbank am Spielplatz)
   - `prop_flowerbox.png` (Balkon-Blumenkasten mit roten/pinken Blüten)
   - `prop_reed.png` (Schilfbüschel + weiße Seerose für den Fluss)
2. **Sheet 2 – Dynamische Hindernisse & Comic-Autos (echte Sprites statt Kreise/Kästen!):**
   - `prop_mower.png` (Mäh-Roboter „Schnipp-Schnapp“ mit Augen & blinkender LED)
   - `prop_ball.png` (klassischer Comic-Fußball)
   - `prop_sandball.png` (bunter Strand-/Sandball)
   - `prop_beetle.png` (niedlicher Garten-Marienkäfer / Käfer)
   - `prop_duck_mama.png` & `prop_duckling.png` (watschelnde Mama-Ente & Küken im Gänsemarsch!)
   - `prop_car_parked.png` (knuffiges Comic-Auto in Basisfarbe Rot → per `gfx.recolor_paint` in 8 Farben für Duplex-Garagen & das ausparkende Auto umfärbbar!)
   - `prop_glider.png` (Lolas bunt-rosa Katzenohren-Gleiter als klares Comic-Sprite statt Rechteck-Strichen)
3. **Sheet 3 – Wohnzimmer-Deko für Strecke 5:**
   - `prop_plant.png` (große Zimmerpflanze im Terracotta-Topf)
   - `prop_floorlamp.png` (gemütliche Stehlampe mit warmem Schirm)
   - `prop_bear_basket.png` (Flechtkorb mit Bärengesicht & Spielzeug)
   - `prop_carafe.png` (Wasserkaraffe & Glas auf dem Esstisch)

*(Alle 3 Sheets werden vor dem Einbau gemeinsam gesichtet & freigegeben.)*

### 4.3 Wiederverwendbare 3D-Baukasten-Module in `main.lua`

Kapselung aller Standardelemente in saubere Lua-Funktionen (mit einheitlichem Tiered-LOD `near=110`, `mid=175`, `far=260`):
- `addPitchedHouse(x0, z0, x1, z1, wallH, roofH, wallTex, roofTex, roofOri)`: Baut fertiges Wohnhaus inkl. **echtem dreieckigen Giebeldach** (`r3d.add_tri` + geneigte Dachflächen mit Dachüberstand) und Fenster-Fassadentextur.
- `addDuplexGarageBay(wx, wy, wz, rx, rz, side, hw, carColorIdx)`: Stahl-Zwischenebene + 2 geparkte `prop_car_parked`-Autos (unten + oben) in verschiedenen Farben!
- `addPlaygroundCastle(cx, cz)`: Detaillierte 3D-Holzburg mit 4 Eckpfosten, 2 unterschiedlich hohen Türmen mit **echten Spitzdächern**, hölzerner Hängebrücke, bunten Fähnchen, geschwungener roter Rutsche und Sandkasten mit Eimerchen.
- `addArchBridge(xCenter, zStart, zEnd, hw)`: 3D-Brücke mit echten Stahlbögen über Streben (`r3d.add_tri`), Geländer und Holzbohlen.
- `addCatLadderRamp(...)`: Holztexturierte Katzenleiter-Planke + regelmäßige 3D-Sprossen + Katzenpfoten-Boost-Markierungen.

### 4.4 Konkrete Detail-Upgrades für Strecke 5 & Strecke 6

#### Strecke 5 – `Wohnzimmer-Zoomies`
- **Böden & Texturen:** Eichenparkett (`TEX_PARQUET`) statt glatter Kacheln, echter Stoff-Teppich (`TEX_RUG`), roter Polsterstoff (`TEX_SOFA_RED`) auf Sofa + Kissen, Holzmaserung (`TEX_WOOD`) auf dem Esstisch, gefüllte Bücherregal-Textur (`TEX_BOOKSHELF`) an der Westwand, glänzende Balkonfliesen (`TEX_TILES`) am Balkonfenster.
- **Comic-Billboards statt Klotz-Stellvertreter:** Stehlampe, Karaffe + Glas, Spielzeugkorb und Zimmerpflanze als hochauflösende Z-Buffer-Sprites; der Wand-TV bekommt eine bunte Rennspiel-Bildschirmanzeige.
- **Schnellere Framerate:** Durch Dual-Core + Band-Binning steigt Strecke 5 von ~16 FPS auf zielgerichtet **30+ FPS** bei gleichzeitig deutlich reicherem Wohnzimmer.

#### Strecke 6 – `Lolas großer Ausflug`
- **Balkon, Startfeld & Rampen-Smoothing (Fix der 4 Live-Punkte):**
  - **Breiteres & längeres Balkon-Startfeld:** Halbbreite `hw` auf dem Balkon von `5.5` auf **`7.0–7.2`** verbreitern und die flache Startgerade vor der Katzenleiter auf **`~65` Einheiten** verlängern; Balkonplatte entsprechend verbreitern und Balkondeko (`Katzenbett`, `Tisch`, `prop_flowerbox`) sauber außerhalb der Fahrbahn platzieren.
  - **Weiches Rampen- & Gleiter-Kamera-Smoothing (Runter & Hoch):**
    - Steigungs-Tangente `ty` in `drawWorld3D()` tiefpassfiltern (`cam3dLookTy`), damit `lookY` und `cam3dPitch` an Balkonkante, Katzenleiter und 2. Megajump butterweich ohne Wippen mitziehen.
    - Gleiter-Flughöhe (`hopZ`) als sanfte, stetige Sinuskurve modellieren statt harter Schwerkraftklemme.
    - Tunnel-Kamera-Deckelung am Tiefgaragen-Ausgang (`segs 426..444`) **stetig/gleitend** anheben statt hartem `pTun == 3`-Sprung, und die Ausfahrtsrampe geometrisch etwas gestreckter und gleichmäßiger führen.
  - **Kein Balkon-/Rampen-Ruckeln mehr dank Phase-1-Turbo:** Dual-Core + `8×8`-Spatial-Grid + Band-Binning + Front-to-Back-Sortierung glätten gezielt die Frustum-Lastspitzen auf dem Balkon, bei der Katzenleiter-Abfahrt und beim Rausfahren aus der Tiefgarage.
- **Balkon (Start/Ziel):** Geflieste Balkonplatte (`TEX_TILES`), schmiedeeisernes/glasiges Balkongeländer, blühende `prop_flowerbox`-Blumenkästen, Balkontisch und Katzenbett.
- **Katzenleiter:** Echte Holztextur (`TEX_WOOD`), plastische Quersprossen, Katzenohren-Gleiter als echtes `prop_glider`-Sprite.
- **Wohnanlage & Grünstück:** 4 vollständige Wohnhäuser mit **echten Giebeldächern** (`TEX_ROOF_BRN` / `TEX_ROOF_RED` / Schiefergrau) und Fenster-Fassaden (`TEX_FACADE`), Weglaternen (`prop_lamp`), Hecken mit Blüten (`prop_bush_flower`) und **animiertem Comic-Mähroboter** (`prop_mower`).
- **Spielplatz:** Goldener `TEX_SAND`-Sandkasten, Holzburg mit spitzen Türmchen-Dächern, echte 3D-Rutsche, Parkbänke (`prop_bench`), Fußball (`prop_ball`) und Sandball (`prop_sandball`) als echte Sprites.
- **Fluss & Bogenbrücke:** **Animiert fließendes Wasser** (`TEX_WATER` + `set_tex_scroll`), Schilf & Seerosen (`prop_reed`) am Ufer, Parkbäume (`prop_tree_round` / `prop_tree_pine`), detaillierte Bogenbrücke und **watschelnde Mama-Ente + 2 Küken** (`prop_duck_mama` / `prop_duckling`)!
- **Tiefgarage & Duplex-Garagen:** Beton-Textur (`TEX_CONCRETE`), Deckenleuchten mit leichtem Licht-Kegel, beidseitige Stahl-Duplex-Bühnen mit echten umfärbbaren Comic-Autos (`prop_car_parked`) oben & unten, plus animiertes Auspark-Auto mit leuchtenden Rückfahrscheinwerfern.

---

## 5. Umsetzungs-Roadmap & Abnahmekriterien

Die Umsetzung erfolgt in **4 sauber überprüfbaren Meilensteinen** – jeder Meilenstein wird direkt auf dem Tab5 (`COM13`, `192.168.10.140`) verifiziert:

| Meilenstein | Inhalt | Abnahmekriterium auf Tab5 |
|---|---|---|
| **M1A – Engine Speedup** | Dual-Core Band-Rasterizer (Core 0+1), `8×8` Spatial-Grid (`r3d.finalize`), Band-Binning, Fixed-Point Scanlines, Front-to-Back-Sortierung, `320×166` Half-Z-Buffer | `640p` auf Strecke 5 & 6 **>= 24 FPS** (`render < 30 ms`, inkl. Balkon, Katzenleiter & Tiefgaragen-Ausfahrt ohne Frame-Spikes `> 35 ms`), `>= 90 KB` freier interner SRAM, 0 neue Crashes |
| **M1B – Texturen & Dreiecke** | `16 × 32×32` SRAM-Texturen (`gen_tex`/`load_tex`/`set_tex_scroll`), 16px-Perspektiv-Subdivision, `add_tri`/`add_quad_tex`/`add_box_tex`, Doku-Update in `SPIELE_LAUNCHER_SDK.de.md` | Fließender Textur-Test auf `480p`/`640p` **>= 22 FPS @ 640p** / **>= 32 FPS @ 480p**, 0 visuelle Risse/Kanten-Artefakte |
| **M2A – Baukasten & Comic-Props** | `16` Kacheltexturen + `3` Nano-Banana-3-Sprite-Sheets (`tools/build_track_props.py`), gemeinsame Sichtungs-Runde der generierten Sprites | Alle `prop_*.png` sauber freigestellt, umfärbbares `prop_car_parked` in 8 Farben verifiziert |
| **M2B – Strecke 5 & 6 Detail-Rollout** | Umbau von Strecke 5 & 6 auf Texturen, Giebeldächer, Billboards, echte Hindernis-Sprites, animierten Fluss + breiteres Balkon-Startfeld & Kamera-Smoothing | Live-Screenshots beider Strecken ohne Clipping/Hänger, `>= 22 FPS @ 640p`, großzügiges Balkon-Startfeld (`hw >= 7.0`), butterweiches Runter-/Hochfahren ohne Kamerasprung, **0 Lua-Fehler**, stabiler Screenshot ohne Watchdog-Reset |

### Standard-Verifikationsbefehle pro Meilenstein
```powershell
# 1. Firmware bauen & flashen (nur bei M1A / M1B)
C:\Users\Lenovo\.platformio\penv\Scripts\pio.exe run -t upload --upload-port COM13

# 2. Assets & main.lua per WLAN auf SD-Karte laden
python C:\Users\Lenovo\Documents\PlatformIO\Lela\tools\build_track_props.py --upload 192.168.10.140

# 3. Live FPS & Heap auf COM13 pruefen (immer getrennt von shot!)
C:\Users\Lenovo\.platformio\penv\Scripts\python.exe C:\Users\Lenovo\Documents\PlatformIO\Lela\tools\diag\lela_remote.py --port COM13 log 5
```

---

## 6. Risiken & Gegenmaßnahmen

- **Interner SRAM-Druck bei parallelen Band-Puffern + Texturen:** Durch 4 getrennte kleine `15 KB`-Blöcke (`bandH=12`) und dynamischen Fallback auf `bandH=8` (`10 KB`-Blöcke) bleiben auch während aktivem WLAN & Audio >85 KB interner SRAM frei.
- **Race Conditions beim Dual-Core Band-Transfer:** Beide Kerne schreiben ausschließlich in **disjunkte** Y-Zeilen des PSRAM-Framebuffers und Half-Res-Z-Buffers (`atomic fetch_add(1)` auf `s_nextBand`), benötigen also **keinerlei Mutex in der Pixel-Schleife**.
- **Textur-Flimmern in der Ferne:** Durch automatisches Umschalten auf flache Durchschnitts-Farbe ab einer konfigurierbaren Distanz (`cvz > 75`) entfallen Moiré-Flimmern in der Ferne **und** Textur-Lookups bei entfernten Pixeln.
