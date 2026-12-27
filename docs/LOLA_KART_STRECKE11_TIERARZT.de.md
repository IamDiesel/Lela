# Lola-Kart 3D – Strecke 11 „Tierarztpraxis Dr. Pfote“

Stand 20.12.2026 (2. Fassung nach dem ersten Probefahren). Lola soll zum Tierarzt und will nur raus.
Jede Runde ist ein Fluchtversuch quer durch die ganze Praxis: In Runde 1 und 2 ist die Haustür am
Ende zu, in Runde 3 steht sie offen („FREIHEIT!“).

- Innenräume mit Decke, zehn Räume in eigenen Farben.
- Etwa 2550 Welteinheiten pro Runde (vorher 1040), 512 Segmente, 3 Runden.
- Rundenzeit: Host-Autopilot 233 s (alte Fassung 106 s). Bei gleichem Verhältnis wie beim
  Probefahren auf dem Pixel ergibt das etwa 2:05 pro Runde für einen Menschen.
- Lustig statt gruselig: keine Spritzen. Dr. Pfote ist freundlich; sie misst nur Fieber und hat einen Kescher.

## Änderungen gegenüber der 1. Fassung (Rückmeldung 20.12.)

- **Zu eintönig, zu kurz:** Statt einer Runde um einen Zimmerblock führt die Strecke jetzt durch
  die ganze Praxis. Es gibt Slalom, scharfe Ecken, eine Kehre, Rampe, Sprung, ein Regalbrett ohne
  Bande, Laufbänder, den Tunnel und eine Schikane.
- **Dr. Pfote fehlte:** Sie winkt am Empfang, steht ab Runde 2 mit dem Riesen-Thermometer am
  Behandlungstisch und jagt in Runde 3 mit dem Kescher durch den Flur.
- **Sprites verschwanden vor dem Vorbeifahren (Hund, Aquarium, Stühle):**
  - Ursache: `prepareSprite3D` im Renderer verwirft jedes Sprite, das mehr als 4,5-fach vergrößert würde (heute `SPRITE_MAX_SCALE`: 6 auf dem Tab5, 10 in der App).
  - Die kleinen Bilder standen nah an der Fahrbahn und überschritten diese Grenze, solange sie noch im Bild waren.
  - Abhilfe ohne Firmware-Änderung:
    - Möbel sind echte 3D-Kästen.
    - Wandbilder sind flache Bild-Vierecke (`r3d.add_quad_sprite`).
    - Große Figuren werden in 2- bis 3-facher Auflösung gezeichnet (`Canvas(res=…)` im Zeichen-Kit).
  - Der Abstandsprüfer (siehe Test) rechnet für jedes Billboard nach, dass die Auflösung reicht.
- **Durch Wände fahren, weiße Flächen in der Wand:** Die Fahrbahn ragte in den Zimmerblock, und
  die Kamera hing dann in der Wand. Grundriss, Wände und Möbel sind jetzt Daten. Der Prüfer
  testet Fahrbahnrand, Kart und Kamera gegen jede Wand.
- **Haustür am Start glitchte:** Sie war ein riesiges Billboard, das sich zur Kamera drehte. Jetzt
  ist sie ein flaches Wandbild. In Runde 3 wird nur das Bild getauscht (`r3d.swap_quad_sprite`).
- **Schilder halb in der Wand, aufblitzende Bilder:** Schilder, Poster und Käfigfronten sind flache Wandbilder mit
  eigenem Tiefenvorsprung (`decal`). Gebaut werden sie von `tools/build_vet_wallpics.py`.
- **Weiße Flächen und Streifen aus der Ferne:** Jenseits der Texturgrenze zeigt die Engine die mittlere Farbe der
  Textur statt Weiß.

## Grundriss und Route (im Uhrzeigersinn)

Gebäude 620 × 560, Decke 96, Durchgänge 64 hoch mit Holzzarge.

1. **Windfang:** Start auf der Fußmatte. Voraus die Haustür (Wandbild mit Praxisschild), Transportboxen, Garderobenbank.
2. **Wartezimmer** (Parkett, Mint):
   - Slalom um zwei Stuhlinseln aus 3D-Stühlen.
   - Auf den Stühlen warten ein Mops mit Halskrause und ein Kaninchen mit Verband.
   - Aquarium-Schrank, Zeitschriften.
   - Bello auf seinem Hundebett, daneben ein umgekippter Wassernapf.
3. **Empfang:** niedriger Tresen an der Nordwand mit Leckerli-Glas, Bildschirm, Schild. Dahinter winkt Dr. Pfote.
4. **Flur (Nordteil):** Poster, scharfe Rechtskurve ins Behandlungszimmer. Geradeaus sperrt ein Wischwagen mit Schild „GESPERRT – FRISCH GEWISCHT“.
5. **Behandlung:**
   - Hunderampe auf den Edelstahltisch, Waage, Absprungkeil.
   - Glasschränke mit Flaschen, Hundekäfige, Waschbecken.
   - OP-Lampe am Deckenarm.
6. **Sprung:** Wurfbahn mit Gleitschirm, OP-Lampen-Turbo-Ring.
7. **OP-Kehre:** 180°-Kehre um das Ende der Trennwand (Boxenstapel innen). OP-Tisch, Infusionsständer, Monitor.
8. **Apotheke:**
   - Auffahrt auf ein Regalbrett (Höhe 18) **ohne Bande**: Wer zu weit nach außen fährt, stürzt ab.
   - Wandregal mit bunten Flaschen, Pillenschrank.
9. **Flur (Südteil):** Hier jagt Dr. Pfote in Runde 3 mit dem Kescher. Poster „Pfoten waschen!“.
10. **Hundephysio** (blaue Fliesen):
    - Zwei Laufbänder hintereinander, erst links, dann rechts.
    - Sprossenwand, Physio-Bälle, Poster „Pfoten-Fitness“.
11. **Röntgen:** Tunnel durch das Gerät mit grünem Schimmer und drei Leuchtkästen („Maus verschluckt?“, „Dobby: alles ok“, „Wo ist die Socke?“).
12. **Katzenstation:** zwei Etagen Katzenboxen an beiden Wänden, aus denen Katzen schauen. Schikane um den Kratzbaum, zweiter Wassernapf, zurück in den Windfang.

## Je Runde

| | Runde 1 | Runde 2 „Aufgerufen!“ | Runde 3 „Der Kescher!“ |
|---|---|---|---|
| Lautsprecher | – | Gong: „LOLA, BITTE IN ZIMMER 2 – FIEBER MESSEN!“ | Gong: „DR. PFOTE HOLT DEN KESCHER – ABER DIE TÜR IST OFFEN!“ |
| Bello | schläft | bellt alle ~5 s | bellt alle ~3 s |
| Flur (Nordteil) | trocken | frisch gewischt: rutschig, „VORSICHT NASS“-Schilder | rutschig |
| Dr. Pfote | winkt am Empfang | am Tisch, Riesen-Thermometer pendelt quer („PIEKS!“) | zusätzlich: läuft mit dem Kescher im Flur auf und ab |
| Laufbänder | laufen mit (Turbo auf der Bandspur) | laufen **gegen** die Fahrtrichtung („Training!“), andere Spur nehmen | laufen wieder mit |
| Haustür | zu | zu | offen, „FREIHEIT!“ |

- **Bellen:** Bello holt 1 s Luft (Bild flackert), dann schiebt das WUFF alle Karts im Wartezimmer von ihm weg; der Spieler macht einen Schreck-Hopser.
- **Leckerli-Glas:**
  - Wer dicht am Tresen entlangfährt (Kart oder KI), stößt das Glas um. Einmal je Runde.
  - Sechs Leckerli kullern über die Bahn, jedes gibt kurz Turbo.
- **Waage:** Platte am Anfang des Tisches, die Anzeige hängt vorn an einem Bügel über der Bahn und zählt auf das Gewicht hoch.
- **Laufbänder:** Pfeile zeigen die Laufrichtung, grün läuft mit, orange dagegen.
- **Wassernäpfe:** Hindernis über `G.dynObs` (einmal je Durchfahrt, überspringbar). Segment-Pfützen ließen auf den 5 Einheiten langen Segmenten mehrfach schleudern.
- **Patient des Tages:** pro Rennen zufällig, im Mehrspieler fest die Hamsterkugel.
  - Papagei: im Empfang.
  - Hamsterkugel: im Flur.
  - Schildkröte: in der Katzenstation.
- **Selten (ca. jedes 8. Rennen):** Dobby sitzt mit Pflaster auf einem Wartezimmerstuhl.
- **Sprüche:** Je Fahrer gibt es Sprüche für alle Ereignisse. Neue Schlüssel: `thermo`, `thermoHit`/`thermoOk`, `net`, `netHit`/`netOk`, `beltFwd`/`beltBack`.

## Technik

- **Segmente:** Der Renderer führt höchstens 512 Strecken-Segmente (`MAX_TRACK_SEGS`).
  - Die Runde ist deshalb in 512 Segmente zu je etwa 5 Einheiten geteilt.
  - `SEG_LEN` wird beim Bau aus der Rundenlänge berechnet (798 statt 480), damit das Tempo in der Welt dem der Strecken 6 bis 10 entspricht.
- **Daten statt Handarbeit:** `ROOMS`, `WALLS` (mit Durchgängen) und die Möbel-Kästen (`SOLIDS`) sind Daten.
  - Daraus entstehen Wände (je Raumseite eigene Farbe, Lambris, Sockel), Stürze, Zargen, Böden und Decken.
  - Dieselben Daten nutzt der Prüfer.
- **Wandbilder** (`wall_k11_*`, höchstens 8 je Strecke): Haustür, Aquarium, drei Poster, drei Röntgen-Leuchtkästen. Deckende Bilder, der Renderer kennt dort kein Alpha.
- **Umfang:** 2659 Vierecke (Strecke 6: 3137, Strecke 8: 3377); 2,1 MB Sprite-Speicher.
  - Flaschen, Boxen und Sprossenwand zeichnen nur ihre sichtbaren Seiten.
- **Geräusche:** wie in der 1. Fassung (Bellen, Gong, Klirren, Wusch für Thermometer und Kescher). Sie werden einmal je Sitzung geladen.

## Dateien

- `tracks/track11_tierarzt.lua`: Streckenbau, Laufzeit-Logik und Prüf-Hilfen (Namensraum `G.Z11`).
- `data/track11_tierarzt_data.lua`: Registrierung, 11 Zonen, Texte, Sprüche, `camLim`, `previewCam`.
- `tools/build_track11_tierarzt_assets.py`: 36 Billboards `prop_k11_*` (einige mit Auflösungsfaktor), 8 Wandbilder `wall_k11_*`, 10 Texturen `tex_k11_*`, 4 Geräusche.
- `tools/lola_sprite_kit.py`: `Canvas(w, h, res=1)`; `res` > 1 zeichnet dieselbe Grafik in höherer Auflösung. Ohne Angabe ändert sich für die anderen Strecken nichts.
- `sprites/preview_track11.png`: Menü-Vorschau aus der Katzenstation, mit `core/dev_shot.lua` und `previewCam` erzeugt.
- `tools/apply_track11_integration.py`: unverändert gegenüber der 1. Fassung (`main.lua`, `data/config.lua`, `core/mp.lua`).

## Test

- **Host mit aktueller Engine** (`LelaKartHost` + `LuaRenderer3D.cpp` vom 19.12.):
  - Drei Runden mit Autopilot fehlerfrei bis zur Siegerehrung.
  - Per Sprechblasen-Log alle Rundenereignisse geprüft: Thermometer, Kescher, Laufband rückwärts, Tür offen, Wassernäpfe, Absturz vom Regalbrett.
  - Strecken 1 bis 10 laufen weiterhin fehlerfrei.
- **Abstandsprüfer:** `Z11.debugPlan()`, im Autotest `plan = true`.
  - Gibt Grundriss und Route als `[PLAN]`-Zeilen aus und meldet Verstöße als `[CHECK]`.
  - Geprüft wird: Fahrbahnrand mit Kart gegen Wände und Möbel, Kamera hinter dem Kart gegen Wände und Mindestabstand, Auflösung jedes Billboards.
  - Ergebnis: `[CHECK] OK 0`.
- **Pixel:** 1. Fassung probegefahren (61 FPS). Die 2. Fassung muss noch probegefahren werden.
- **Tab5:** Steht noch aus (Gerät beim Test nicht erreichbar). Die Leistung sollte gemessen werden, weil die Strecke mehr Geometrie hat als die 1. Fassung.

## Bekannt

Die Absprung-Sprechblase erscheint mehrfach hintereinander, einmal je Segment mit `launchBoost`.
Das ist allgemeines Verhalten der Physik und betrifft auch das Wohnzimmer.

## Abkürzungen (22.12.2026)

`addRoutes()`, `buildCatDoor()` und `buildTube()` in `tracks/track11_tierarzt.lua`, Technik siehe
`LOLA_KART_SPIELREGELN.de.md`.

- Express-Laufband (1 Pfote): die vorhandene Spur, jetzt mit Schild.
- MIAU-TÜR (2 Pfoten, Segment 226 bis 260): Die Klappe zum OP öffnet, wenn man miaut. Die Kamera duckt sich
  unter dem Türsturz mit (`CAM_DUCK` in `core/routes.lua`).
- RÖNTGENRÖHRE (3 Pfoten, 431 bis 472): Absprung mittig bei 443, Flug durch die offene Röhre, danach kurzer Turbo.
