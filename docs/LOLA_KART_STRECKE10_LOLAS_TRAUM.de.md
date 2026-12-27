# Lola-Kart 3D – Strecke 10 „Lolas Traum“

Stand 19.12.2026. Lola schläft in ihrem grauen Körbchen ein und fährt durch ihren Traum, hoch über
einem lila Wolkenmeer. Es ist die einzige Strecke, die an keinem echten Ort spielt, und das Finale des Cups.
Die Runde ist etwa 1260 Welteinheiten lang und hat 420 Segmente; gefahren werden 3 Runden.

## Route (8 Zonen)

1. **Körbchen-Start:** Startraster aus grauem Plüsch mit Velours-Banden.
   - Links schwebt Lolas grauer Korb mit der schlafenden Lola (nach Daniels Foto); Zzz-Buchstaben steigen auf.
   - Bettdecken-Banner „LOLAS TRAUM“.
2. **Schäfchen-Wolken:** Wolkenstraße. Zwei Schäfchen hüpfen quer über die Strecke; man kann sie überspringen. Wer an einem vorbeikommt, hört „Mäh“.
3. **Wollfaden-Brücke:** schmaler Regenbogen-Wollfaden ohne Rand, steigt an.
4. **Milchstraße:** Sternenstraße mit fließender Milch auf der rechten Spur. Die Milch wirkt als Förderband (mit der Strömung schneller).
5. **Karton-Rakete:** Absprung-Keil aus Karton neben der Rakete „LOLA-1“, danach Gleitschirm-Flug.
   - Unterwegs Wollknäuel-Planeten und ein Saturn mit Katzenhalsband und Glöckchen.
   - Zwei Sternen-Ringe geben Turbo.
6. **Milchmond:** Kurve auf Mondstaub mit Milchkratern (Pfützen).
   - Innen schwebt der Milchmond.
   - Die Innenseite hat keinen Rand.
7. **Sternbild-Kurven:** Sternbilder „Großer Fisch“, „Kleine Maus“ und „Lola“.
8. **Wecker-Kurve:** riesiger Wecker, zurück ins Körbchen.

## Je Runde

| | Runde 1 „Einschlummern“ | Runde 2 „Tiefschlaf“ | Runde 3 „Gleich klingelt der Wecker“ |
|---|---|---|---|
| Mond | Milchmond schläft | blinzelt ab und zu mit einem Glubschauge, brummt | **Staubsauger-Mond** (Dobby): saugt in Schüben |
| Milchstraße | normal | fließt schneller | schneller |
| Sternschnuppen | – | fallen (Schatten zeigt den Einschlag, Treffer = Item) | fallen |
| Schäfchen | gemütlich | gemütlich | hektisch |
| Wecker | – | – | klingelt in der Wecker-Kurve |

- **Mond-Sog:**
  - Zyklus: Pause, dann 2 s Warnung (Augen glühen, Bild flackert rot), dann etwa 3 s Saugen.
  - Beim Saugen werden alle Karts in der Mondkurve zur offenen Innenseite gezogen. Gegenlenken hilft.
  - Zzz und Sterne fliegen sichtbar in den Mond.
- **Absturz:** Auf dem Wollfaden und an der Innenseite der Mondkurve kann man herunterfallen.
  - Lolas **blauer Korb** taucht unter dem Kart auf und fängt es auf.
  - Das Kart federt zweimal („BOING!“), dann geht es an derselben Stelle weiter.
  - Nur der Spieler kann fallen (Engine-Regel); die KI wird am Rand gehalten.
- **Traum des Abends:** Pro Rennen wird eines von drei Motiven gezogen. Im Mehrspieler-Modus ist es immer der Fischregen.
  - **Fischregen:** Fische fallen auf die Strecke; wer einen einsammelt, bekommt Turbo.
  - **Spielzeugmaus:** Die Maus rennt vor dem Spieler her; einmal pro Runde fangbar, gibt großen Turbo.
  - **Kissenschlacht:** Drei Kissen fliegen quer über die Strecke; man kann sie überspringen.
- **Seltene Überraschung:** In etwa jedem 8. Rennen schwebt Dobby als Astronaut über die Milchstraße.
- **Sprüche:** Eigene Sprüche je Fahrer, unter anderem für Absturz, Korb, Schäfchen, Sternschnuppe, Fisch, Maus, Staubsauger-Mond und Wecker.

## Geräusche

Die Geräusche werden selbst erzeugt (keine Lizenzfragen). Format: 22050 Hz, mono, 16 bit:

- Schnarchen beim Rennstart
- Boing (Korb)
- Mond-Sog
- Wecker
- Mäh

`sfx.load_wav` belegt dauerhaft einen der 32 WAV-Plätze und gibt ihn nicht wieder frei. Die Strecke lädt
ihre 5 Geräusche deshalb nur einmal pro Spielsitzung (`G.z10Wav`).

## Dateien

- `tracks/track10_traum.lua`: Streckenbau und Laufzeit-Logik (Namensraum `G.Z10`).
- `data/track10_traum_data.lua`: Registrierung, Zonen, Texte, Sprüche.
- `tools/build_track10_traum_assets.py`: alle Grafiken, das Panorama, die Texturen und die Geräusche, prozedural.
  - 28 Sprites `prop_k10_*`, `pano_track10`, 7 Texturen `tex_k10_*`, 5 Geräusche `audio/snd_k10_*`.
  - Wiederverwendet: `prop_glider`, `prop_k9_fish`, `tex_k9_carton`.
- `tools/apply_track10_integration.py`: gezielte, wiederholbare Änderungen an gemeinsamen Dateien.
  - `main.lua`: Module laden.
  - `core/physics.lua`: Die Absturz-Sprechblase nutzt den Fahrer-Spruch `fall` bzw. `fallTxt` der Strecke.
  - `core/mp.lua` / `render/ui.lua`: `MP.gpRowMetrics()`, damit die Cup-Liste mit 10 Strecken nicht in die Rekordzeile läuft.
- `game.json`: Untertitel auf „10 Strecken“.

## Messung

- **Host:** 1317 Quads, die leichteste der 3D-Strecken (Strecke 9: 2269, Strecke 8: 3377). Drei Runden fehlerfrei.
- **Tab5** (150cc, 640p, Pipelining an): 26–34 FPS, Lua-Update etwa 7,5 ms, freier Speicher stabil.

## Absturz beim Rennstart: Ursache und Fix (Firmware)

- **Symptom:** Zweimal startete das Tab5 beim Rennstart neu (Watchdog-Reset nach `Store access fault`).
  - Beide Male war vorher der WLAN-Upload gelaufen bzw. der Speicher durch eine vorige Spielsitzung knapp (Hinweis von Daniel).
- **Ursache:** Der Renderer holt seine Bandpuffer mit `MALLOC_CAP_INTERNAL`.
  - Weil `CONFIG_ESP_SYSTEM_ALLOW_RTC_FAST_MEM_AS_HEAP` aktiv ist, kann dabei auch der RTC/LP-Speicher (`0x5010_8000..0x5011_0000`) kommen.
  - Der verkraftet die 128-Bit-Speicherbefehle in `p4_zero128()` (`esp.vst.128`) nicht.
  - Die Absturzadresse `0x501083c0` liegt genau dort.
  - Das ist unabhängig von der Strecke; es hängt nur davon ab, wie voll der L2-SRAM gerade ist.
- **Fix** in `src/gui/game/LuaRenderer3D.cpp`:
  - `r3dRejectNonL2()` gibt Blöcke außerhalb des L2-SRAM sofort zurück.
  - Der Renderer weicht dann auf kleinere Bänder bzw. PSRAM aus, wie schon vorgesehen.
  - Das gilt für Band-, Z- und Ausgangspuffer.

## Abkürzungen (22.12.2026)

`addRoutes()` in `tracks/track10_traum.lua`, Technik siehe `LOLA_KART_SPIELREGELN.de.md`.

- WOLKENSPUR (1 Pfote, Segment 40 bis 74): Wolkenweg mit Rand.
- WOLLFADEN (3 Pfoten, 84 bis 160): schmal und ohne Geländer, der größte Gewinn.
- STERNENSPRUNG (2 Pfoten, 344 bis 390): Absprung genau mittig bei 363, sonst reicht es nicht über die Lücke.
