# Lola-Kart 3D – Strecke 9 „Katzen-Grand-Prix“

Stand 18.12.2026. Ein Grand Prix, den Katzen für Katzen gebaut haben, an einem sonnigen
Nachmittag im Garten. Flacher Rundkurs, ca. 1330 Welteinheiten, 440 Segmente, 3 Runden.

## Route (8 Zonen)

1. **Start-Ziel-Gerade**: Schachbrett-Startraster, Karton-Startportal mit Banner. Links die
   Kratzbaum-Tribüne mit Fan-Katzen („MIAU!“, „LOLA 4 EVER“, „GO GO GO!“), die hüpfen, wenn
   man vorbeifährt oder miaut. Rechts die Boxengasse mit Karton-Garagen und Lolas Napf: Napf-Turbo auf der
   rechten Spur.
2. **Schnurr-Schikane**: links-rechts-links, Wollknäuel als Pylonen an den Scheiteln.
3. **Gurken-Kurve**: Haarnadel. Eine Gurke am Innenrand: Wer dicht vorbeifährt, macht einen
   Schreck-Hopser („IIIH! EINE GURKE!“). Außen ein Kiesbett im Katzenklo-Look.
4. **Katzenminze-Wiese**: schlägt einen Haken ins Infield. Fahrbahn aus Katzenminze, zwei Turbo-Felder, danach rutschig
   („KATZENMINZE-RAUSCH!“).
5. **Goldfisch-Schanze**: Absprung-Keil, Gleitschirm-Flug über den Goldfischteich (Seerosen,
   springende Goldfische).
6. **Gartenhütte**: Die Hütte steht rechts neben der Straße auf einem eigenen Weg (Abkürzung, 1 Pfote);
   in der Hüttenfront sitzt die Katzenklappe, davor eine Schranke.
7. **Dobby-Allee**: schlängelt sich. Der Saugroboter Dobby (weiß, Glubschaugen) fährt hin und her.
8. **Zielkurve**: Gartenzwerg mit Zielflagge, Sonnenblumen.

## Was sich bewegt und je Runde wechselt

| | Runde 1 | Runde 2 | Runde 3 |
|---|---|---|---|
| Laserpunkt | Start-Ziel-Gerade | Dobby-Allee | Katzenminze-Wiese |
| Katzenklappe | zu (Schranke, Weg gesperrt) | **offen**: Schleichweg mit Turbo-Feld | zu |
| Wollknäuel | – | rollt quer durch die Schikane (überhüpfbar) | – |
| Wetter | Sonne | Sonne | **Sommerregen**, 12 Regenwürmer auf der Strecke |

- **Laserpunkt**: huscht im Abschnitt hin und her. Treffer gibt 1,6 s Turbo (auch für KI);
  wenn der Spieler ihn hat, verschwindet er bis zur nächsten Runde.
- **Dobby**: dynamisches Hindernis (`G.dynObs`), das sich entlang der Strecke bewegt. Nach einem
  Treffer erschrickt er und flitzt 2,5 s davon (sonst trifft er das anfahrende Kart gleich wieder).
- **Katzenklappe**: eine Route aus `core/routes.lua` (`K9.shed`), `open` schaltet sie je Rennabschnitt. Zu: Man
  bleibt einfach auf der Straße. Die Kamera sinkt vor der Tür unter den Sturz (`camMaxY`).
- **Regenwürmer**: kriechen quer über die Fahrbahn. Lola fängt sie: kleiner Turbo und „WURM!“.
- Wechsel werden kurz nach der Runden-Anzeige angesagt.
- Eigene Sprüche je Fahrer (u. a. Laser, Wurm, Dobby, Wollknäuel); Dobby als Fahrer trifft auf
  „seinen Zwilling“.

## Dateien

- `tracks/track9_catgp.lua` – Streckenbau und Laufzeit-Logik (Namensraum `G.K9`).
- `data/track9_catgp_data.lua` – Registrierung in `G.TRACKS`, Zonen, Texte, Sprüche.
- `tools/build_track9_catgp_assets.py` – alle Grafiken prozedural (`prop_k9_*`, `tex_k9_*`).
  Wiederverwendet: `pano_track6` (Sommerhimmel), `tree`, `bush`, `tires`, `prop_tree_pine`,
  `prop_glider`, `drv_dobby_front` (Dobby).
- `tools/apply_track9_integration.py` – bindet die Strecke in die gemeinsamen Module ein
  (wiederholbar, ändert gezielt per Suchen/Ersetzen):
  - `main.lua`: Module laden.
  - `core/physics.lua`: neuer generischer Track-Hook `update(dt, now, pl)` je Physikschritt.
  - `core/mp.lua` + `render/ui.lua`: `MP.trackCardRect()` – gemeinsame Geometrie der
    Streckenkarten. Ab 9 Strecken rücken Karten und Cup-Liste zusammen.

## Test (Headless-Host)

- 3 volle Runden mit Autopilot ohne Fehler; Rundenwechsel, Laser, Dobby, Wollknäuel, Katzenklappe,
  Regen und Würmer per Sprechblasen-Mitschnitt geprüft. Alle Strecken laufen weiter.
- Tour mit Screenshots durch alle Zonen, Menü mit 9 Strecken (Einzel und Cup).
- Last: 2268 Quads (Strecke 8: ~3430, Strecke 5: ~1775).
- Lehre: Die Kamera wird auf `camLim` begrenzt. `zMax` muss über der größten Strecken-z liegen,
  sonst bleibt die Kamera in der Haarnadel zurück.

Offen: Messung und Fotos auf dem Tab5.
