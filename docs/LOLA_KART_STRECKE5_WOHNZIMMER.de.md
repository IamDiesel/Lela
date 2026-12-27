# Lola-Kart 3D – Strecke 5 „Wohnzimmer-Zoomies“ (Neuaufbau)

Stand: 18.12.2026 (zweite Runde: TV-Bank, Rampensprünge, Fehlerbehebungen, Füllrate)

## Ziel

Das Wohnzimmer ist nach dem echten Grundriss und den Fotos gebaut. Übernommen wurden nur die mehreren
Ebenen und das Fensterbild. Der Kratzbaum steht als 3D-Modell in der NW-Ecke links vom Esstisch.
Die TV-Bank mit dem Plattenspieler gehört zur Strecke, denn dorthin springt Lola bei ihren Zoomies.

## Maßstab & Raum

* 80 Welt-Einheiten = 1 m, Raum 4,02 × 4,20 m → x 0..320 (West→Ost), z 0..336 (Balkon/Süd → Flur/Nord)
* Decke y 200, Dachschräge über der TV-Wand (ab x 252 bis y 172 an der Ostwand)
* West: Billy-Regale, rotes L-Sofa auf Füßen mit Récamière unter dem Fenster
* Nord: Eichen-Esstisch mit zwei Stühlen, runder Beistelltisch, **3D-Kratzbaum**, Katzen-Wandstufe,
  offene Flurtür mit Flur dahinter
* Ost: Standlautsprecher, Kommode mit Tablet, **TV-Bank (Start/Ziel)** mit Plattenspieler, Center und
  AV-Receiver hinten, Wand-TV, Subwoofer, hohes Pflanzenregal
* Süd: Balkontür + Fenster (Fensterbild endet an der Fensterbank), Heizkörper, Fußmatte
* Mitte: Kelim-Teppich, Snowboard-Deckenlampe, Bügelbrett als Rampe zur TV-Bank

## Route (8 Zonen, 480 Segmente, ~2:20 pro Runde bei 50cc)

1. **TV-Bank & Vinyl:** Start/Ziel auf der TV-Bank, über eine Plattenhülle auf den Plattenspieler
   (Vinyl-Turbo auf dem Teller), Absprung vor der Kommode
2. Landung und unter dem Esstisch durch nach Westen
3. Kurve um den Kratzbaum
4. Tunnel unter dem L-Sofa und der Récamière (niedrige Kamera über `seg.camMaxY`)
5. Holzbrett-Rampe, gerade bis genau auf die Tischkante
6. Esstisch-Skyway
7. Bücher-Kicker an der Tischkante → Sprung auf den Kratzbaum → Absprung aufs Sofa
8. Rotes L-Sofa mit hellem Deckenläufer als Spur, Récamière am Fenster, Kissen-Rutsche,
   danach das Bügelbrett hoch auf die TV-Bank

Die Segmente liegen nach Bogenlänge gleichmäßig auf der Strecke. Damit ist die Weltgeschwindigkeit
überall gleich, auch auf kurzen Abschnitten wie der TV-Bank.

## Sprünge

Alle drei Sprünge sind echte Rampensprünge (`seg.ballistic`): Die Flugbahn ist eine Wurfparabel. Sie
beginnt an der Absprungkante mit der Steigung des Kickers, dazu kommt ein kleiner Abstoß (`extraSlope`).
Es gibt keinen Gleiter und keinen Hochschnell-Impuls mehr.

| Sprung | Absprung → Landung | Mindesttempo |
|---|---|---|
| 1 | Bücher-Kicker am Tisch → Kratzbaum (Scheitel ~98, Landung 94) | 50 %, sonst zurück auf den Tisch |
| 2 | Kratzbaum → Sofa | – |
| 3 | TV-Bank → Boden vor dem Esstisch | – |

## Behobene Fehler (zweite Runde)

* **Sofa:** Neben dem Läufer fällt man nicht mehr herunter. Sofa, Tisch, TV-Bank und Plattenspieler sind
  `solidGround`; außerhalb der Spur wird man gebremst. Die Spur ist ein heller Deckenläufer mit
  dunkler Naht.
* **Tischrampe:** Die Höhe verläuft linear und endet exakt auf der Tischplatte. Man fährt nicht mehr
  durch die Kante.
* **Fenster:** Das Fensterbild ist an der gemalten Fensterbank beschnitten (`prop_z5_window.png`). Die
  3D-Fensterbank liegt genau an der Bildkante, Katzenbett, Pflanze und Lampe stehen darauf.
* **Tür/Wände:**
  * Der Renderer verliert Flächen, die genau auf der größten X/Z-Koordinate der Szene liegen
    (`finalize`: Zellindex = `GRID_N`, Spanne 0). Betroffen waren die ganze Ostwand und der Flur, schon
    in der alten Strecke 5 (8 verlorene Flächen).
  * Abhilfe in der Strecke: Ein unsichtbarer Rasteranker unter dem Boden schiebt die Grenze nach außen.
    Die Strecken 6–8 sind nicht betroffen.
  * Die Flurtür ist jetzt eine echte Öffnung mit Flur dahinter.
  * Deko-Flächen haben ≥ 1 Einheit Abstand zur Wand, gegen Tiefenflimmern.

## Performance

Gemessen im Headless-Host mit einem Zähler für gerasterte Pixel:

| | Pixel je Bild | davon texturiert | Dreiecke | Renderzeit Host |
|---|---|---|---|---|
| Alte Strecke 5 | 300k | 210k | 527 | ~0,59–0,64 ms |
| Neue Strecke 5 | 387k (inkl. der bisher fehlenden Ostwand) | 159k | 330 | ~0,60–0,65 ms |

Maßnahmen:
* Auf Boden, Teppich, Tisch und TV-Bank keine eigene Fahrbahnfläche mehr, nur Klebeband-Ränder.
* Kein Boden unter dem Teppich; der Teppich ist eine Fläche mit wiederholtem Muster.
* Regalwand: ein Korpus mit einer Bücherfront und einem ruhigen Fach-Muster (`tex_z5_books`).
* Decke, Wände und Boden in großen Feldern (≤ 112 Einheiten); 1757 Quads statt 2022.

## Gemeinsame Dateien (`tools/apply_track5_integration.py`)

Das Skript ist wiederholbar: Bereits angewendete Schritte werden übersprungen. Fehlt ein Anker, schreibt
es nichts.

* Entfernt alte Track-5-Sonderfälle: `core/state.lua`, `tracks/track_classic.lua`, `render/ui.lua`,
  feste Sprungtexte in `core/physics.lua`, `C.z5Pal`.
* Generische Segment-Felder:
  * `seg.camMaxY`: Kameradeckel (`render/renderer3d.lua`)
  * `seg.launchTxt`: Ansage je Absprung
  * `seg.rampTxt` / `seg.megaRamp`: Text bzw. Mega-Hopser für Sprungrampen
  * `seg.ballistic` (neu): Rampensprung ohne Gleiter, die Strecke gibt die Flugbahn vor
* Zonennamen und Ansagen kommen über die Track-Hooks `zoneNames`/`zoneCallouts`.

## Assets (`tools/build_track5_living_assets.py`)

* Texturen: `tex_z5_floor`, `tex_z5_rug`, `tex_z5_sisal`, `tex_z5_fur`, `tex_z5_sofa`, `tex_z5_books`
* Sprites (+ `.r565`):
  * Deko: `prop_z5_guitar`, `prop_z5_floorlamp`, `prop_z5_snakeplant`, `prop_z5_rubberplant`,
    `prop_z5_climber`, `prop_z5_toybasket`, `prop_z5_beadmaze`, `prop_z5_scratcher`, `prop_z5_plush`
  * `prop_z5_window`: wird aus `prop_window_living.png` beschnitten
* Gemeinsame Zeichenhilfen: `tools/lola_sprite_kit.py`

Nicht mehr genutzt: `sprites/prop_plant.*`, `sprites/prop_floorlamp.*`, `sprites/prop_bear_basket.*`.

## Test (Headless-Host)

* Alle 8 Strecken laufen 1500 Bilder ohne Fehler
* Streckenwechsel 5→6→5→7→5→8→5 ohne Fehler
* Volle Runden auf Strecke 5 (141 s / Runde) ohne Absturz
* Sofa mit Spurversatz ±1,7: kein Herunterfallen
* Sprungbahnen per Trace geprüft; Screenshot-Tour durch alle Zonen

Offen: Das Fensterbild (`add_quad_sprite`) lässt sich nur auf dem Tab5 prüfen, im Host-Build wird es weiß
gezeichnet.

## Dritte Runde (18.12.2026, Rückmeldung vom Tab5)

- **Gleitschirm bei allen drei Sprüngen:** Die Sprünge bleiben Rampensprünge (`seg.ballistic`),
  aber ~0,4 s nach dem Verlassen der Kante (`G.BAL_GLIDE_DELAY`) öffnet der Gleitschirm.
  Die Flugbahn hat dafür zwei Phasen: Wurfparabel bis `deploy` (6 Welteinheiten), danach eine
  flachere Gleitphase (`glide = 0,35`, Krümmung relativ zur Wurfphase). Beide Phasen gehen mit
  gleicher Höhe und Steigung ineinander über; die Landehöhe bleibt exakt.
  Physik: `G.balGlide` hält den Schirm offen, die Höhe kommt weiter aus der Bahn (kein Auftrieb),
  Hoch/Runter ist abgeschaltet (Knopf zeigt BREMSE), Tricks gehen. Landung schließt den Schirm.
- **Wegweiser auf den Flugstrecken:**
  - Luftballon-Spur links und rechts der Bahn (jedes vierte Segment, rot/blau/gelb, wippend).
  - Ballon-Ringe mit Turbo (`seg.airRing`): Sprung 1 bei 36 % und 70 %, Sprung 2 bei 28 %,
    Sprung 3 bei 50 %. Durchflug in der Spur gibt Turbo, einmal je Runde; der Ring verschwindet
    bis zur nächsten Runde.
  - Item-Ring auf Sprung 2 (62 %): drei Item-Boxen schräg zur Ideallinie (links → Mitte → rechts
    über je zwei Segmente), neues Segmentfeld `seg.boxSlots`.
  - Gezeichnet über den Track-Hook `drawDecorWorld` (nur vor der Kamera, < 150 Einheiten).
- **Mini-Kicker (Kratzbrett) sprang zu spät:** Die Welle steigt in den 3 Einheiten vor dem Kamm an,
  ausgelöst wurde erst am Kamm und nur in der Mitte (±0,38). Jetzt ein Segment früher und über die
  ganze Breite (`seg.rampHalf = 1,05`); die Welle selbst hängt am neuen Feld `seg.rampWave`.
- **Durchsichtige Auffahrten:** Ursache war die Belagwahl je Segment: Die geneigte Spanne zwischen
  Tisch und Bücher-Kicker (und zwischen Teppich und Bügelbrett) zählte zur Hälfte als flache, nur
  abgeklebte Möbelfläche – dort fehlte die Rampe ganz. Jetzt gehört eine geneigte Spanne zur
  Rampe (`RAMP_SURF`). Zusätzlich: Kicker-Seiten in kräftigen Buchfarben mit Stirnseite an der
  Kante; Seiten und Unterseiten von Brett, Bügelbrett, Kissen-Rutsche und Plattenhüllen sind so
  weit sichtbar wie die Fahrbahn (vorher verschwanden sie ab 140 Einheiten).
- Neue Grafiken: `prop_z5_balloon_r/b/y`, `prop_z5_ring_turbo`, `prop_z5_ring_item`
  (`tools/build_track5_living_assets.py`).
- Gemeinsame Dateien direkt geändert (nicht über das Integrationsskript): `core/physics.lua`,
  `core/state.lua`, `render/renderer3d.lua`, `render/ui.lua`.
- Geprüft: Host-Trace aller drei Sprünge (Schirm öffnet 0,4 s nach der Kante, Landung schließt ihn),
  Kratzbrett-Trace (Absprung vor dem Kamm), alle 8 Strecken ohne Fehler, eine volle Runde Strecke 5;
  am Tab5 Foto mit offenem Schirm und Ballon-Spur über der TV-Bank.

## Vierte Runde (22.12.2026, Abkürzungen und Rundenevents)

- Drei Wege (`addRoutes`): STUHLBEINE (Segment 48 bis 106), SOFA-DRIFT (132 bis 180, Drift-Tor bei 168),
  REGALBRETT (266 bis 336, ohne Geländer; der Sprung am Ende zielt in die Landezone). Belag und Möbel dazu malt `paintRoutes`.
- Rundenevents (`planEvents`): Kissenschlacht in der Mitte, Pantoffeln am Schluss.
- Regeln und Felder stehen in `LOLA_KART_SPIELREGELN.de.md`.
