# Lola-Kart 3D – Pipelining im Renderer (Tab5)

Stand 18.12.2026. Betrifft `src/gui/game/LuaRenderer3D.cpp/.h`, `src/gui/game/ViewLuaGame.cpp` und
das Spielmenü von Lola-Kart.

## Idee

Bisher lief ein Bild streng nacheinander: Lua (`on_update`, `on_draw`) → Phase 1 (Projektion,
Sortierung, Band-Binning) → Rasterung auf beiden Kernen → PPA-Ausgabe. Während Lua und Phase 1
rechneten, wartete Kern 0.

Mit Pipelining rastert **Kern 0 Bild N**, während **Kern 1 schon Bild N+1** aufnimmt (Lua, Phase 1,
Sprites, HUD). Ist Kern 1 fertig, zieht er über die dynamische Streifenverteilung (`s_nextBand`)
die restlichen Bänder von Bild N und rastert mit. Erst dann wird Bild N angezeigt und Bild N+1 an
Kern 0 übergeben.

Ablauf je Takt (`presentPipelined` in `ViewLuaGame.cpp`):

1. `finishPipeline()` – Bild N fertigstellen (Kern 1 hilft bei den restlichen Bändern).
2. Cache-Abgleich für den Puffer von Bild N (wie bisher: DMA oder `esp_cache_msync`).
3. `waitPpaIdle()` – die PPA darf den Puffer von Bild N+1 nicht mehr lesen.
4. `kickUnifiedFrame()` – Bild N+1 an Kern 0 übergeben, kehrt sofort zurück.
5. PPA-Ausgabe von Bild N, Puffer tauschen.

Kosten: ein Bild mehr Latenz (~35–45 ms) und ein zweiter Puffersatz im PSRAM (~1,2 MB, wird erst
beim ersten Einschalten angelegt).

## Umsetzung in der Engine

- **`FrameSet`**: alle Puffer, die ein Bild zwischen Phase 1 und Rasterung trägt (Dreiecke,
  Sortierung, Band-Listen, Overlay-Befehle, Overlay-Text, vorbereitete Props). Zwei Sätze; Satz 0
  nutzt für die kleinen Kopflisten weiter die statischen Felder im internen RAM.
  Aufgenommen wird immer in den Satz, auf den die globalen Zeiger (`s_tris`, `s_bandHead`, …)
  zeigen (`selectRecordingSet`).
- **`ExecFrame s_exec`**: Momentaufnahme des abgeschickten Bildes (Zeiger + Geometrie + Himmel).
  `processBandUnified`, `drawTextToBand` und der Worker lesen nur noch diese Momentaufnahme.
- Läuft ein Bild auf Kern 0, projiziert Phase 1 auf Kern 1 allein (der Worker ist belegt).
- **Synchronisation**: `waitIdle()` wartet ein laufendes Bild ab. Die Engine ruft es selbst vor
  allem, was gemeinsam genutzte Daten ändert: `clear`, `release`, `genTex`, `setTexFromPng`,
  `setSkyPanorama`, Wechsel der Auflösung, Neuanlage der Bandpuffer, nicht vereinheitlichtes
  `render()`. `ViewLuaGame` wartet zusätzlich vor `gfx.free_sprite`, beim Spielende, vor
  Flash-Zugriffen (`save_kv`, `save_score`, `load_kv`, `load_module`), bei Fehlermeldungen und
  vor dem Neuanlegen der Framebuffer. Ein so implizit fertiggestelltes Bild meldet
  `finishPipeline()` trotzdem noch als „bereit“, damit es angezeigt werden kann.
- **API** (`LuaRenderer3D.h`): `setPipelineEnabled`, `pipelineEnabled`, `pipelineInFlight`,
  `kickUnifiedFrame`, `finishPipeline`, `waitIdle`.
- **Lua**: `r3d.set_pipeline(on) -> bool` (liefert den tatsächlichen Zustand), `r3d.get_pipeline()`.
  Jedes Spiel startet ohne Pipelining (`release()` schaltet es ab) und schaltet es selbst ein.
- **Messzeile**: `[LuaPerf] … pipe=0|1 …`. Im Pipeline-Betrieb ist `rast` der Anteil, den Kern 1
  beim Fertigstellen mitrastert; `w0` die Wartezeit auf Kern 0.

## Lola-Kart

- Menüpunkt „PIPELINE (2 KERNE): AN/AUS“ im Optionen- und im Pausenmenü (Schlüssel `pipe`).
  Voreinstellung `G.PIPE_DEFAULT = 1` in `data/config.lua` (nach Messung, siehe unten).
- Die Android-/Linux-Version hat `r3d.set_pipeline` nicht; dort erscheint der Punkt nicht.
- Bei 8 Einträgen rücken die Menüzeilen enger zusammen (`MP.pauseLayout`, `MP.optionsLayout`,
  gemeinsam für Zeichnen und Antippen).

## Messung am Tab5 (18.12.2026, `[LuaPerf]`, je Rennen neu gestartet, gleiche Strecke)

| Strecke / Auflösung        | pipe=0: total / FPS | pipe=1: total / FPS | Gewinn |
|----------------------------|---------------------|---------------------|--------|
| 6 Ausflug, 640p (res 3)    | 35–44 ms / ~22      | 29–37 ms / ~26      | ~+17 % |
| 5 Wohnzimmer, 640p (res 3) | 27–31 ms / ~30,5    | 23–25 ms / ~35,5    | ~+16 % |
| 5 Wohnzimmer, 960p (res 5) | 45–52 ms / ~18,4    | 36–42 ms / ~21,4    | ~+16 % |

Keine Bildfehler in den Fotos, kein Speicherverlust (PSRAM nach Spielende gleich), Wechsel von
Auflösung und Pipeline-Schalter mitten im Rennen laufen sauber.

Nebenbefund (nicht durch Pipelining): Bei 960p bleibt rechts ein ~20 px breiter und oben ein
schmaler Streifen mit altem Inhalt stehen. Die PPA skaliert in 1/16-Schritten (960 × 1,3125 =
1260 px statt 1280).

## Test

`tools/tests/r3d_pipeline_test.cpp` (Host, g++) rendert dieselbe Bildfolge synchron und im
Pipeline-Takt und vergleicht die Framebuffer bitgenau: Szene mit Texturen, Himmel, Props,
3D-Sprites und allen Overlay-Arten; Auflösungen 960p, 1280p Hybrid, 1280p CB, 640p; Pipelining
mitten in der Folge aus- und wieder eingeschaltet. Ergebnis: alle 90 Bilder identisch, auch unter
ThreadSanitizer und AddressSanitizer ohne Befund.
Für den bitgenauen Vergleich wird `R3D_P1_MIN_PARALLEL_QUADS` hochgesetzt, weil die zweikernige
Projektion die Dreiecksreihenfolge vom Wettlauf der Kerne abhängig macht (das galt schon vorher,
auch synchron gegen synchron).

## Doppelte Fahrbahnflächen (Strecken 6–8)

Wo eine zweite Fläche fast die ganze Fahrbahn überdeckte, trägt jetzt der Belag selbst das Muster
(keine Dreiecke weniger, nur keine doppelte Fläche mehr):

- Strecke 6, Holzsteg: dunkle Bohle als Belagfarbe statt eines Vierecks über 85 % der Breite.
- Strecke 7, Laufbänder: Fahrbahn in drei Streifen, das Laufband liegt in der Fahrbahn.
- Strecke 8, Glatteis: Eis als Belag statt Eis-Viereck über 92 % der Breite
  (vorher ~10 % der Fahrbahnfläche doppelt).
- Schmale Mittellinien, Turbo- und Driftfelder bleiben Auflagen; sie zu zerschneiden brächte
  mehr Dreiecke als es spart.
