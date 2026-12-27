# Lola-Kart 3D – Sprungrampen in allen Karten (Prüfung 18.12.2026)

## Ergebnis der Prüfung

| Strecke | Sprung | Vorher | Jetzt |
|---|---|---|---|
| 3 (2D) | 3 Sprungkissen | flaches Kissen + Hüpfer | unverändert (passt zum Retro-2D-Stil) |
| 4 (2D) | 4 Sprungkissen | flaches Kissen + Hüpfer | unverändert |
| 5 Wohnzimmer | Bücher-Kicker → Kratzbaum, Kratzbaum → Sofa, TV-Bank → Boden | – | echte Rampensprünge ohne Gleiter (`seg.ballistic`) |
| 6 Ausflug | Balkon, Fluss, Balkon-Sprung | Gleiter startet auf flachem Turbo-Streifen, Kart schnellt hoch (Trampolin) | Absprung-Keil, Gleiter erst an der Kante |
| 7 Supermarkt | Fischtheke | wie 6, zusätzlich Fehler (siehe unten) | Absprung-Keil, Gleiter erst an der Kante |
| 8 Schnurrstüble | Stüble-Schanze | Schanzentisch fast flach | Schanzentisch mit Kicker, Gleiter erst an der Kante |

### Gefundener Fehler (Strecken 6 und 7)

Zwischen Abflug-Streifen und Flugphase lagen 1–2 Segmente ohne Sprung-Markierung. Dort griff mitten in der
Luft die Landeprüfung. Wer beim Abflug seitlich driftete (|x| > 1,3), wurde zurückgesetzt, obwohl er noch flog.

* Strecke 7: Der Testfahrer hing an der Fischtheke in einer Rücksetz-Schleife (Runde 168 s statt 153 s).
* Jetzt ist die Flugphase lückenlos an die Kante angeschlossen.

## Absprung-Keil (`tracks/jump_kicker.lua`)

Gemeinsames Modul für Gleiter-Sprünge. Die Strecken rufen es auf, bevor sie die Tangenten berechnen:

```lua
local Kicker = game.load_module("tracks/jump_kicker.lua")
local kick = Kicker.shape(segs, NUM_SEGS, { start = 27, lip = 33, height = 4.0, fade = 8, jumpId = 1 })
-- im Fahrbahnbau:
Kicker.drawSides(segs, NUM_SEGS, kick, cSeite, cStirn)
```

* Die Fahrbahn steigt über die Keil-Segmente linear um `height` an.
* Hinter der Kante läuft die Flugbahn als Parabel mit derselben Steigung weiter und kehrt nach `fade`
  Segmenten auf die alte Bahn zurück. Der Gleiter hängt relativ zur Bahn, die Fluglinie bleibt glatt.
* `launchBoost` (Schub + Gleiter) nur auf den letzten 2 Segmenten an der Kante.
* Lücken zwischen Kante und Flugphase werden geschlossen.
* Der Gleiter bleibt in den Strecken 6–8 erhalten (HOCH/TRICK wie bisher).

| Strecke | Keil (Segmente) | Höhe |
|---|---|---|
| 6 Balkon | 27–33 | 4,0 |
| 6 Fluss | 200–206 | 3,5 |
| 6 Balkon-Sprung | 457–462 | 3,5 |
| 7 Fischtheke | 356–362 | 4,0 |
| 8 Schanze | CP 12,3–12,98 | 3,0 (Holzgerüst passt sich an) |

## Renderer

Das Abschneiden von Flächen am Szenenrand (`finalize`, Zellindex = `GRID_N`) ist in
`src/gui/game/LuaRenderer3D.cpp` bereits behoben (Stand 18.12.2026). Geprüft im Host-Build: keine verlorenen
Flächen mehr in den Strecken 5–8, auch nicht in der alten Strecke 5. Für Tab5 und Android muss die
Firmware bzw. App neu gebaut werden.

## Tests (Headless-Host)

* Strecken 1–8 laufen ohne Fehler.
* Drei Runden je Strecke 6/7/8:
  * Strecke 6: 144 s (vorher 150 s)
  * Strecke 7: 153 s (vorher 169 s mit Rücksetz-Schleife)
  * Strecke 8: 139 s
* Sprung-Traces: Anstieg über den Keil, Abflug an der Kante, Gleiter steigt sanft auf ~5,8 statt ruckartig
  auf 6,2 im ersten Segment.
