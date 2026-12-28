# Lola-Kart 3D – Spielregeln, Steuerung und WLAN

Stand 22.12.2026. Was streckenübergreifend gilt und wo es im Code steht
(`sd_games_examples/lola_kart/`).

## Runden

- Jede Strecke hat je Tempostufe eine eigene Rundenzahl (`G.lapsFor` in `core/state.lua`), mindestens 2.
  Sie passt zur Streckenlänge und zu Ereignissen, die erst in einer bestimmten Runde kommen.
- Im Menü einstellbar (`G.lapMode`). Im WLAN gilt die Einstellung des Hosts.
- Bestzeiten sind Rundenschnitte und damit bei jeder Rundenzahl vergleichbar.

## Steuerung

| | Touch | Controller |
|---|---|---|
| Gas | von allein | **A** oder R2 (abschaltbar: „GAS (CONTROLLER)“) |
| Bremse | BREMSE | B oder L2 |
| Drift | DRIFT | R1 |
| Item | ITEM | X oder L1 |
| Miau | Tipp aufs eigene Kart | Y |

- „STEUERUNG“ steht auf AUTOMATISCH, TOUCH oder CONTROLLER. Automatisch heißt: Es gilt das Gerät,
  das zuletzt wirklich benutzt wurde. So klappt es auch am Handy mit angestecktem Controller.
- Lenken durch Neigen ruht, solange ein Controller benutzt wird (`IN.tilting` in `core/input.lua`). Erst ein Tipp auf den
  Bildschirm im Rennen schaltet es wieder ein, die nächste Controller-Eingabe wieder aus.
- „Nullen“ (Knopf über BREMSE, solange die Neigung lenkt; auch STEUERUNG > „Neigung nullen“): Die jetzige Haltung ist
  geradeaus. Das gilt bis zum Neustart des Spiels. Ohne eigenes Nullen misst jeder Rennstart die Haltung selbst.
- Raketenstart mit Controller: Gas bei Gelb.
- Tab5-Tastatur: Lenken mit ← → oder A D, Bremsen ↓ oder S, Drift/Springen Leertaste oder Strg, Item Enter, E, M oder
  Alt, Miau Q, Menü Esc oder P, Zurück Rücktaste. Gas von allein. Tasten lassen sich halten und kombinieren.
- „STEUERUNG“ hat am Tab5 zwei Zeilen mehr: „Tastatur“ (Wie Lela OS, An, Aus) und „Bildschirm drehen“ (Wie Lela OS,
  Automatisch, Normal, Gedreht). Beide überstimmen Lela OS nur, solange das Spiel läuft (`IN.TAB5` in `core/input.lua`).
- Zwei Controller an einem Android-Gerät: WLAN-Raum öffnen, am zweiten Controller eine Taste und dann A drücken.
  Links/rechts wählt den Fahrer, hoch/runter das Kart, B steigt aus. Der geteilte Bildschirm geht dabei von
  selbst an, weitere Mitspieler kommen wie gewohnt per WLAN dazu (bis vier im Bild). Wer zuerst drückt, ist
  Spieler 1; eingebaute Tasten sind immer Spieler 1. Technik: `core/duo.lua`, `input.pad2()`.
- Bei zwei Spielern liegen die Bilder nebeneinander, auf Wunsch untereinander (GRAFIK > „BEI 2 SPIELERN“).

## Fahren

- **Drift-Turbo** in drei Stufen (`G.DRIFT_TIERS`), auch die KI nutzt ihn.
- **Ein Drift ist immer eine Kurve** (`DRIFT_TURN`, `DRIFT_TIGHTEN`, `DRIFT_WIDEN` in `core/physics.lua`): Einlenken macht sie
  enger, Gegenlenken weiter, geradeaus geht es nicht. Wer trotzdem geradeaus rutscht, lädt nichts auf und verliert den Drift.
- **Zieleinlauf** (`core/finish.lua`): Das Kart rollt von allein weiter, der Fahrer jubelt, rechts füllt sich die Zielliste.
  Nach 1,7 Sekunden erscheint „WEITER / BEENDEN“ und wartet. Im Cup zählt das Rennen auch bei „BEENDEN“.
  Im WLAN bleibt es beim bisherigen Ablauf.
- **Windschatten**, **Rempeln nach Gewicht** und **Hüpfen über Fallen und Pfützen** gelten für alle.
- **Hüpfen als Ausweichmanöver**: Fliegende Geschosse lassen sich im richtigen Moment überspringen
  („DRUEBERGEHUEPFT!“). Der Gewitterwolke entkommt man mit einem Turbo.
- Kein Gummiband. Items richten sich nach dem Abstand zum Führenden in Sekunden, nicht nach dem Platz.

## Neben der Bahn (`core/verge.lua`)

- **Randstein:** darf überfahren werden, es rumpelt und das Kart hüpft kurz.
- **Rasen, Schnee, Teppich:** Man darf bleiben, solange man mag. Das Kart wird nach und nach langsamer, bis auf rund
  38 % des Höchsttempos (`offCap` aus `core/mods.lua`, je Punkt Gelände 2 % mehr oder weniger). Zurückgesetzt wird dort niemand.
- **Zurückgesetzt** wird nur nach einem Platsch (Wasser) oder einem Absturz (Abgrund, schmale Wege ohne Geländer).
- **Abkürzen über den Rasen geht nicht:** Der Fortschritt `r.z` zählt Tempo entlang der Strecke, nicht Luftlinie.
- **Wie weit man hinauskommt**, misst `VERGE.build` je Segment und Seite: bis kurz vor Häuser, große Bäume, andere Fahrbahnen,
  ans Wasser oder ans Ende der Landschaft. In engen Kurven endet der Streifen vor dem Kurvenmittelpunkt. An weichen
  Grenzen gleitet das Kart entlang, an festen stößt es an. Pfosten, Schilder und Reifen bremsen nur kurz.
- Breit vermessen sind die Strecken 6, 8 und 9. In den Innenräumen (5, 7, 10, 11) bleiben die gebauten Wände, auf den
  2D-Strecken reicht der Streifen bis zur Querlage 1,78.
- **Platsch** (`core/splash.lua`): Fontäne, das Kart zappelt, wird an der Angel herausgezogen und abgesetzt (1,25 Sekunden).
- **Daneben landen:** Wer neben der Landezone auf Rasen oder Schnee aufkommt, rollt weiter und fährt zurück. Auch ein zu
  langsamer Sprung zählt, wenn das Kart schon über der Wiese vor der Landezone ist.
- **Von der Rampe gefallen:** Führt unten ein freier Weg weiter (`seg.lowL/lowR`), landet das Kart weich und fährt neben und
  unter der Rampe weiter (`r.low`, Mindesttempo 62 %), bis die Bahn wieder unten ist (Schanze auf Strecke 8). Führt der Weg
  ins Wasser (Fluss auf Strecke 6), gibt es den Platsch und danach die Rampe noch einmal.
- **Zurück auf die Bahn** geht es nur, wo es unten nicht weitergeht: Balkone und Auffahrt auf Strecke 6, Hochlager auf Strecke 7,
  schmale Wege ohne Geländer.
- **Dicke:** `VERGE.deck` gibt erhöhten Straßen und Landeflächen Seiten und Unterseite, bei Abkürzungen das Feld `thick`.

## Treffer und Hindernisse

- Nach einem Treffer ist das Kart während des Drehers und danach 0,3 Sekunden unverwundbar (`SAFE_AFTER_HIT`).
- **HINDERNISSE: WENIG, NORMAL, VIEL** (`core/obstacles.lua`) in den Optionen und in der Pause unter Einstellungen. Gilt ab dem
  nächsten Rennstart. Wenig lässt jedes zweite Hindernis weg, Viel stellt weitere dazu. Im WLAN zählt die Wahl des Hosts.

## Strand-Items (`core/beach_items.lua`)

Nur auf Strecken mit `beachItems = true`, also auf dem Schnurrstrand. Knapp jede zweite Box gibt dort eines davon. Vorn gibt es
eher Fallen und Schutz, hinten eher die Welle.

| Item | Wirkung |
|---|---|
| Kneif-Krabbe | Falle, die quer über die Bahn hin und her flitzt. Drüberspringen hilft. |
| Wasserball | rollt groß und langsam nach vorn, prallt an den Rändern ab, trifft bis zu drei Karts |
| Monsterwelle | schiebt das Kart an und räumt vor ihm ab, was nicht springt |
| Flamingo-Reifen | schützt vor einem Treffer, Gelände bremst nicht, im Wasser kommt man sofort wieder hoch |

## Wollknäuel-Lasso (`core/lasso.lua`)

Kommt auf allen Strecken aus der Box, wenn jemand in der Nähe vorausfährt. Es zielt träge auf den Vordermann (Reichweite `RANGE`).
Trifft es, wird er 2,6 Sekunden gebremst und der Werfer zieht sich an ihm vorbei. Hüpfen, rechtzeitig zur Seite fahren, Schild
und Stern helfen dagegen. Geht der Wurf daneben, hat der Werfer das Nachsehen:

| Ausgang | Wirkung |
|---|---|
| Wollkugel (Normalfall) | Der Werfer ist 2,2 Sekunden eingewickelt: kein Item, kein Turbo, etwas langsamer. Schnelles Tippen auf Item befreit früher. |
| Falscher Fang (jeder fünfte Fehlwurf) | Eine Mülltonne hängt am Seil und bremst 2 Sekunden. |
| Leine verkehrt (höchstens 0,24 s vorher gehüpft) | Der andere schnappt sich das Ende und saust davon, der Werfer wird gebremst. |

Wer ausweicht, bekommt einen kleinen Turbo. Über den Wurf entscheidet das Gerät des Geworfenen, Ergebnis als `ITEM lasso_end`.

## Verschleiß und Reparatur (`core/wear.lua`, `render/repair.lua`)

Gilt in der Partyregel „Schrottkart“ und mit dem Schalter „Verschleiß“ (Optionen, ab Werk aus) in allen Rennen. Im WLAN zählt der Schalter des Hosts.

- Treffer kosten 16 % des Zustands, Wände und Rempler je nach Wucht 1 bis 7 %, Turbo 1 % je Sekunde. Das Gedränge der ersten 6 Sekunden zählt nicht.
- Unter 45 % klappert das Kart, unter 20 % qualmt es, und erst nach mindestens 4 Sekunden Qualm kommt die Panne. Keine Panne in den ersten 12 Sekunden und auf den letzten 10 % des Rennens. Nach der ersten Panne nutzt sich das Kart nur noch zu 30 % ab.
- Drei Werkzeugkisten je Runde flicken 35 % und sind nach 10 Sekunden wieder da.
- Panne: Das Kart rollt an den Rand und kann nicht gerammt werden. Der Fahrer steigt aus, jeder Druck aufs Gas (Touch: Pedal, Tab5: Leertaste, mit Lagesensor auch Schütteln) ist ein Hammerschlag. Nach acht Schlägen tritt er gegen das Kart und fährt mit kleinem Turbo weiter. Ohne Drücken hämmert er langsam von allein.
- Alle tragen es mit Fassung, nur die Ente schimpft (`CALM` und `RANT`).
- Bilder: 3D-Karts nehmen das Modell des Fahrers mit Beinen und Hammer (`kart3d_repair.lua`), gemalte Karts drei Bilder je Fahrer aus `sprites/fix` (Tab5: `sprites/fix_s`), gebaut von `tools/build_repair_sprites.py`. Geladen wird erst, wenn ein Kart klappert.

## Abheben

- **Knick mal Tempo:** Wo die Straße nach unten abknickt, hebt ein schnelles Kart ab. Je stärker der Knick und je
  höher das Tempo, desto weiter der Flug. Die Stellen findet `PHYS.markCrests` beim Streckenbau selbst, auch auf Abkürzungen.
- **Kleiner Schwung:** nur ein Hüpfer. **Weiter Flug:** Der Schirm geht von selbst auf, niemand muss ihn öffnen.
- **Kleine Rampen** (`seg.jumpRamp`): Mit Schwung (ab 86 % Höchsttempo) fliegt man, sonst ist es nur ein Hüpfer.
- **Perfekter Absprung:** Wer im Moment des Absprungs Drift drückt (0,22 s davor bis 0,18 s danach), bekommt bei der
  Landung einen Turbo. Kurz vorher steht auf dem Drift-Knopf „ABSPRUNG!“. Wer nicht drückt, verliert nichts.
- Im Flug werden Gegner ausgeblendet, die zwischen Kamera und eigenem Kart fliegen (`KART_NEAR` in `renderer3d.lua`).
- In der Luft: hochziehen verlängert, Sturz verkürzt den Flug, der Trick gibt Turbo.

## Fahrer, Fahrzeuge, Skins

- **Garage** (`core/garage.lua`): Jeder Fahrer hat sein eigenes Fahrzeug in eigener Farbe. Was man einstellt, bleibt für
  diesen Fahrer gespeichert (Schlüssel `gar1` bis `gar13`). Computergegner benutzen dieselbe Garage.
- Vorschläge stehen in `data/drivers.lua`: `defKart`, `defCol`, dazu `altKart`, `altCol`, solange das Fahrzeug noch gesperrt ist.
- **Zweite Skins** behalten Kopf, Fell und Gesicht des ersten, nur Kleidung und Zubehör wechseln. Gebaut werden sie mit
  `tools/build_costume_skins.py` aus den Originalen und den Kleidungsteilen in `tools/costume_parts/`.
- **Kostüme** stehen je Fahrer in `skins` (`data/drivers.lua`). Überall gilt dieselbe Angabe: `false` = Original, sonst die
  Nummer in dieser Liste, `G.skinSuffix` macht daraus die Nachsilbe der Bilder und Modelle (`_skin`, `_skin2`). Bedingungen
  stehen in `SKIN_RULES` (`core/progress.lua`), gespeichert wird in zwei Bitmasken (`prg_sk`, `prg_sk2`). Im WLAN hat `look`
  zwei Bit für das Kostüm, mehr als drei Kostüme je Fahrer passen nicht hinein.
- **Krachkauz** (Eule, Fahrer 12): Informatiker mit Bandshirt, hört Metal, weiß alles besser, trägt keine Brille. Zieht oft
  Zauberbuch oder Gewitter. Er hebt immer den ganzen Flügel mit vier Federn, nie eine einzelne Feder.
- **Frettchen** (Fahrer 13): lieb, spielt alles, vom Brettspiel bis zur Konsole. Zieht oft Bausteine oder Flausch.
- **Falsches Küken** (Fuchs, 8 Hupen-Treffer oder 7 Aufgaben) macht sich über das Entenküken lustig, **Dino-Baby** (Baby,
  10 Stunt-Tricks oder 8 Leckerlis) steckt noch in der Eierschale.
- Diese vier Figuren sind Zeichnungen aus `tools/figure_art/figures.py`. `bake_figures.py` legt sie auf die 3D-Modelle,
  `build_podium.py` macht Podiumbilder und Köpfe. Die gemalten Fahrerbilder `drv_*` sind Aufnahmen der 3D-Modelle in den neun
  Ansichten, im Maßstab von Mr. Snuggles. Danach `build_kart_anim.py` (Pfoten), `build_fight_sprites.py`,
  `build_repair_sprites.py` (beide nehmen Fahrernamen an) und `gen_raw_sprites.py`.
- Ein weiterer Fahrer braucht Einträge in `data/drivers.lua` (Werte und Sprüche), `core/fun.lua` (Ruf), `core/wear.lua` (Panne),
  `core/mods.lua` (`AI_FIT`), `core/physics.lua` (Lieblingsitem), `render/ui.lua` (Kurzname), `party/fight_moves.lua` und, wenn er
  dort etwas sagen soll, in den Sprüchen der Strecken 8 bis 12. Die Fahrerwahl rechnet ihr Raster selbst aus.
- `tools/lift_cart_spoiler.py` legt den Heckspoiler des Lachs-Wagens in die Ebene vor dem Fahrer.
- **Kaiserwanne** (Kart 10, Vorschlag für die Ente, für alle von Anfang an frei): goldene Badewanne mit Entenschnabel, Seifenblasen
  statt Rauch (`bubbles` in `data/config.lua`). Der Motor ist eine Entenstimme (`core/quack.lua`): Jeder Gang ist ein langes
  „Quaaaaack“, das mit der Drehzahl steigt, Hochschalten setzt ein neues an. Am Drehzahlende flattert der
  Ton und die Ente holt alle paar Sekunden kurz Luft. Runterschalten und Lastwechsel machen „Quackquackquack“, Treffer und
  Dreher „Quackquackquack quaaaack“, der Turbo zieht nach oben durch. Den Schnabel (auf und zu) steuert die Schaltpause von `sfx.engine`.
  Bilder und Klänge: `tools/build_duck_tub_sprites.py`, `tools/build_duck_tub_sounds.py`.
- **Möwenschreck** (Kart 11, für alle von Anfang an frei): Speedboot auf Rädern mit Haifischgrinsen und Glupschaugen, Tempo hoch,
  Drift schwach. Der Außenborder schaltet nicht und blubbert, statt Rauch steigen Blasen auf.
  Bilder und Klänge: `tools/build_speedboat_sprites.py`, `tools/build_speedboat_sounds.py`.
- **Fahrwerte und Mods** (`core/mods.lua`): Vier Werte, Tempo, Antritt, Drift und Gelände. Jedes Kart (`pts` in `data/config.lua`) und
  jedes Teil hat in der Summe 0 Punkte, was es an einer Stelle gibt, nimmt es an einer anderen. Je sechs Motoren, Räder, Heckteile
  und Fallschirme (Flugtempo, Luftlenkung, Flugdauer). Was ein Punkt bewirkt, steht in `STEP`. Lenkung (`steer`) und Gewicht
  gehören zum Kart, Mods ändern sie nicht.
- **Balance**: Neue Teile brauchen Summe 0. Simuliert (100cc) kostet oder bringt ein Punkt rund 0,3 bis 0,5 % Rundenzeit, Drift
  nur dem, der auch driftet. Alle Kombinationen liegen für geübte Fahrer rechnerisch in rund ±1,6 %, ohne Driften in rund ±2,9 %.
- **Motorklang**: Er folgt dem Anteil am eigenen Höchsttempo (`voiceSpd`, `voiceAcc`), nicht dem Tempo selbst. So schaltet jedes Kart
  an derselben Stelle, egal wie schnell seine Teile es machen. Ein Motor-Mod bringt eine vorhandene Motorstimme mit (`bank`, `gears`,
  `pitch`). Die Kaiserwanne quakt mit jedem Motor.
- **Freischalten**: Je Art sind drei Teile sofort frei (das Serienteil mitgezählt), die übrigen drei über Aufgaben oder Leckerlis (`need`).
  Gespeichert wird je Fahrer unter `mod1` bis `mod13`. Computergegner fahren mit den Teilen aus der Garage, sonst mit `AI_FIT`.
- Im WLAN reisen die Teile in der Zahl `look` mit (`core/outfit.lua`, ab Faktor 128, Werte bis rund 166.000, nicht kürzen).
- Ein neuer Motorklang braucht Platz in `kMaxEngBanks` (`LolaGameAudio.h` und `LelaHostAudio.cpp`), also neue Firmware und App.

## Startplätze

- Einzelrennen und erstes Cup-Rennen: ausgelost (`PHYS.drawGrid`).
- Danach startet im Cup jeder auf dem Platz, auf dem er zuletzt ins Ziel kam.
- Im WLAN lost der Host einmal und schickt die Aufstellung mit dem Startpaket.

## Abkürzungen (`core/routes.lua`)

Eine Abkürzung ist eine echte zweite Straße mit eigenem Verlauf. Die Position `r.z` zählt weiter auf der
Hauptstrecke, damit Runden, Plätze und Items unverändert gelten. Auf der kürzeren Straße wächst sie schneller.

| Schild | Schwierigkeit | Beispiel |
|---|---|---|
| 1 Pfote, grün | leicht, wenig Gewinn | Kasse 3, Gartenhütte (offen ab der Mitte des Rennens) |
| 2 Pfoten, gelb | erst etwas tun | Heckenlabyrinth: Miau rufen. Fischtheke: ein Item als Pfand abgeben |
| 3 Pfoten, rot | Fahrkönnen, viel Gewinn | Seerosen: von Blatt zu Blatt hüpfen. Regalbrett: ohne Geländer |

- **Anleitungstafel** (`ROUTES.guide`): sagt vor der Abzweigung und auf der Route, was zu tun ist, immer mit der
  Taste der gerade benutzten Steuerung. Geschlossene Wege zeigen „GERADE ZU“, eine Schranke und keinen Pfeil.
- **Nachsicht:** Vor einem geschlossenen Tor wartet man höchstens 1,7 Sekunden. Ohne Item bleibt man an der
  Fischtheke einfach auf der Straße. Bei den Seerosen geht der erste Hüpfer von allein, ein Platscher pro Rennen
  ist frei. Erst danach geht es zurück auf die Hauptstrecke (rund 2 bis 3 Sekunden Verlust).
- **Finden:** Über jeder Einfahrt steht ein Bogen in der Farbe der Pfoten, davor liegen Farbstreifen und große Pfeile auf der
  Bahn. Die Karte zeigt die Wege in derselben Farbe.
- **Einfahrt ohne Sog** (`ROUTES.cross`): Auf der Abkürzung ist, wer mit dem Kart wirklich auf ihrem Belag steht. Dabei
  werden nur Koordinaten umgerechnet, das Kart wird nicht versetzt. Wer danebenfährt, fährt daneben. Über den Rasen
  kommt man auch noch hinauf, bis kurz vor der ersten Aufgabe (`ROUTES.entryEnd`). Zurück auf die Straße geht es ebenso.
- **Einfahrt ohne Wand** (`ROUTES.mouth`): Wo die Abkürzung abzweigt, endet die Streckenbegrenzung der Hauptstraße. Die Länge der
  Öffnung ergibt sich aus der Geometrie (`GORE`, je Weg über `gore`). Wer die Einfahrt knapp verpasst, gleitet weich zurück.
- Die Computergegner wagen und schaffen die Wege je nach Schwierigkeitsgrad (`AI_TAKE`, `AI_OK`).
- Neue Abkürzung: in der Strecke `G.ROUTES.add{...}` nach dem Bau der Segmente aufrufen.
  Vorbilder: `tracks/track7_supermarkt.lua` und `tracks/track9_catgp.lua`.

| Strecke | 1 Pfote | 2 Pfoten | 3 Pfoten |
|---|---|---|---|
| 5 Wohnzimmer | Stuhlbeine: Slalom unter den Stühlen | Sofa-Drift: das Tor unter dem Sofa öffnet nur im Drift | Regalbrett: schmal und ohne Geländer |
| 6 Ausflug | Rutsche auf dem Spielplatz | Garagenklappe: Miau rufen | Baumstamm über den Fluss, schmal und ohne Geländer |
| 7 Supermarkt | Kasse 3 (offen ab der Mitte des Rennens) | Fischtheke: ein Item als Pfand abgeben | Regalbrett: schmal und ohne Geländer |
| 8 Schnurrstüble-Weihnacht | Rodelspur | Holzstapel: genau auf die Kante zielen und springen | Eisteich: trägt nur wenige Karts, danach bricht er ein |
| 9 Katzen-GP | Gartenhütte (offen ab der Mitte des Rennens) | Heckenlabyrinth: Miau rufen | Seerosen: von Blatt zu Blatt hüpfen |
| 10 Lolas Traum | Wolkenspur | Sternensprung | Wollfaden: schmal und ohne Geländer |
| 11 Tierarzt | Express-Laufband | Miau-Tür zum OP | Röntgenröhre: Sprung durch die offene Röhre |
| 12 Schnurrstrand | – | Pommesbude: ein Item als Pfand abgeben; Sandbank (offen bei Ebbe); Sandburg: Miau rufen | Walrücken: von Wal zu Wal hüpfen; Schatzgleis im Vulkan (nur letzte Runde): schmal, ohne Geländer, über Lava |
| 13 Burg Schnurrstein | Hühnerhof: Miau rufen (ab Runde 2) | Geheimgang: ein Item als Wegezoll (ab Runde 2) | Mutprobe: vom Biketrail über Straße und Bach springen (nur Runde 1) |
| 1 bis 4 (2D) | Turbo-Gasse: schmale Randspur mit zwei Pfeilen | Drift-Tor: öffnet nur, wenn der Drift funkelt | – |

### Schwierigkeit messen

- Jeder Weg wird mit einem simulierten Fahrer geprüft, der erst nach 0,2 Sekunden reagiert und unsauber lenkt.
  Richtwerte auf „Flott“: 1 Pfote klappt fast immer, 2 Pfoten etwa in jedem zweiten Versuch oder öfter,
  3 Pfoten mit Übung, auf „Turbo“ auch einmal nicht.
- **Lenkhilfe** (`lead`): Auf Wegen lenkt die Straße einen Teil der Kurve selbst. Standard 0,55, je Weg einstellbar.
- **Drift-Tor** (`ROUTES.driftProof`): zählt, sobald der Drift funkelt, und bleibt danach 6 Sekunden gültig
  (`DRIFT_LEVEL`, `DRIFT_MEMORY`). Man darf also in der Kurve davor driften und dann geradeaus durchfahren.
- **Einmündung:** in Fahrtrichtung der Hauptstrecke und nie quer dazu. Danach muss das Kart zehn Segmente lang
  auf der Straße bleiben, auch wenn ein Sprung folgt.

Felder für die Aufgaben: `task = "drift"` (Drift-Tor), `leap` (Sprung über eine Lücke), `brittle` mit `edge`
(Eis mit begrenzter Zahl an Überfahrten), `slippery` (glatt), `endBoost` (Turbo am Ende in Sekunden).

**Umleitung** (`detour = true`): Solange die Route offen ist, führt sie alle Fahrer von selbst, auch die Computergegner. Es gibt
keine Tafel und keine Entscheidung. **Weiche auf einer Route** (`parent = route`): zweigt von einer Route ab statt von der
Hauptstrecke. Wer sie verfehlt oder hinunterfällt, kommt auf der Route davor wieder an. Weitere Felder: `zone` (Name in der
Anzeige), `boxes` (Segmente mit Item-Boxen), `missSplash = "lava"`, `aheadTxt`, `onEnter`. Segmente: `coaster` (Kamera schaut
bergab über die Kante), `camMinY` und `camMaxY` (Grenzen der Kamera, zum Beispiel unter einer Decke).

## Rundenevents

- `G.ROUTES.raceLap()` liefert die Runde des Führenden, `G.lapStage(lap)` daraus Anfang, Mitte oder Schluss.
  So passen die Ereignisse zu jeder Rundenzahl und laufen im WLAN auf allen Geräten gleich.
- Katzen-Supermarkt: In der Mitte öffnet Kasse 3. In der letzten Runde ist Ladenschluss, das Licht wird
  schwächer und verspätete Einkaufswagen rollen los.
- Wohnzimmer: In der Mitte Kissenschlacht, der Schatten zeigt den Landepunkt. Am Schluss kommt Frauchen heim und
  Pantoffeln laufen über die Bahn.
- Ausflug: In der Mitte Regen, die linke Hälfte der Flussbrücke steht unter Wasser. Am Schluss geht das Garagentor
  auf und zu.
- Weihnacht: In der Mitte schneit es, die Bahn wird glatt und Schneemänner stehen im Weg. Am Schluss wirft der
  Schlitten Pakete ab, die ein Item bringen.
- Schnurrstrand (`tracks/track12_strand.lua`): In der Mitte ist Ebbe, die Lagune läuft leer und die Sandbank wird zur
  Abkürzung. Am Schluss bricht der Vulkan aus, dazu Strandparty am Abend mit Lampions und einer Polonaise über die Bahn.
- Vulkanfahrt am Schnurrstrand (`tracks/track12_volcano.lua`): Ab drei Runden grummelt der Berg in der vorletzten Runde. In
  der letzten Runde liegt Lava auf der Dschungelbrücke, das Felstor versinkt und alle fahren durch den Vulkan. Ablauf:
  Abfahrt und erster Kreis in der Lore, die steht wie das Kart darin (`ANIM.yaw`) und fliegt danach in die Lava; Sprung über den
  Lava-Abhang (wer die Landebahn verfehlt, landet in der Lava und startet kurz davor neu); zweiter Kreis hinauf zum
  Krater, oben hinaus und im Gleitflug bis zum Katzenklo. Beide Sprünge sind feste Flugbahnen (`flight()`). Lagune, Sandbank und Sandburg entfallen in dieser Runde. Im Berg zweigt das Schatzgleis ab.
- Burg Schnurrstein (`tracks/track13_*.lua`): Runde 1 führt über eine Umleitung durch die Ruine und den Biketrail. Sobald der Führende
  auf dem Weinberg ist, schließt die Umleitung (`REBUILD_AT`). Die Burg wächst auf jedem Gerät erst aus der Staubwolke, wenn der
  eigene Spieler auf sie zufährt (`RAISE_AT`). Danach geht es durch Rittersaal, Küche und Schatzturm. Am Schluss Belagerung: Drei Katapulte
  werfen Kohlköpfe und Wolle, Takt nach der Rennzeit.
- 2D-Strecken (`tracks/classic_life.lua`), jeweils Mitte und Schluss: 1 Rasensprenger und Maulwurfshügel,
  2 Gartenschlauch und Bienen, 3 Licht aus und freies Parkett als Innenspur, 4 Schornsteinrauch und Windböen.
- Bei zwei Runden rutscht das Ereignis der Mitte mit in die letzte Runde.
- Technik: `core/events.lua`. Eine Strecke meldet mit `G.EVENTS.plan{mid=…, final=…}` an, was wann passiert. Der Ablauf
  ist immer Ansage, sichtbares Zeichen, Wirkung. Die Objekte hängen nur an der Rennzeit und stehen deshalb im
  WLAN überall gleich. Wird ein Objekt berührt, meldet es `pose()` mit Spur und Zustand (warn, live, gone).

## 3D-Objekte

`render/models3d.lua` baut kleine Modelle (Item-Boxen, Wollknäuel, Bäume, Reifen ...) aus Flächen.
„3D-DETAILS“: SPARSAM (Vorgabe Tab5), VOLL (Vorgabe Android) oder AUTOMATISCH. Ohne passende App
zeichnet das Spiel weiter die Sprites.

**Tiere und Hindernisse** (`render/models3d_critters.lua`): Schafe, Rentiere, Rodler, Mäuse, Putzwagen und alles andere, was über
die Straße huscht, sind Modelle. „TIERE & HINDERNISSE: 2D“ in den Optionen schaltet auf die Sprites zurück (für das Tab5).
Strecken hängen eigene bewegte Figuren über `pushMeshes(now, dist2, cx, cy, cz)` in ihren Daten ein.

### Karts als Modell (`render/kart3d.lua`)

Schalter „Karts“ in den Bildoptionen: Gemalt (ab Werk), 3D einfach, 3D fein. Alle dreizehn Fahrer, alle elf Karts und alle Fahrzeugmods gibt es als Modell, in jeder Kombination und jedem Lack. Das gilt auch für die Zweitoutfits, die Garage und den Raum. Gemalt bleiben die 2D-Strecken 1 bis 4, die Schirme, das Startbild und das Podium (dort sind die Figuren mit Beinen und eigenen Posen gezeichnet, das kann das Modell nicht).

- Nur Anzeige: Fahrverhalten, Trefferflächen und WLAN sind gleich, jedes Gerät stellt es für sich ein.
- Dateien: `kart3d_kit.lua` (Baukasten für Formen und Lagen), `kart3d_karts.lua` (Karosserien), `kart3d_painted.lua` (Karosserien mit der Originalzeichnung), `kart3d_mods.lua` (Räder, Lenkrad, Heck, Motor), `kart3d_drivers.lua` (Fahrer und Bewegungen), `kart3d_skins.lua` (Zweitoutfits: erben den Fahrer und überschreiben Kleidung und Zubehör), `kart3d_figures.lua` (Eule, Frettchen, Falsches Küken, Dino-Baby), `kart3d_repair.lua` (Fahrer neben dem Kart: Beine, Hammer, Reparatur), `kart3d_ground.lua` (Höhe und Neigung des Belags), `kart3d.lua` (Rennen, Speicher, Entfernungsstufen).
- Aufstellen: Jede Strecke zeichnet ihren Belag etwas über `seg.wy`. Ihr `build()` nennt diese Höhe in `G.roadTop` (abweichende Abschnitte in `seg.top`, hohe Turbofelder in `G.padTop`), Abkürzungen bekommen `route.top` von `ROUTES.paint`. Ohne diese Angabe versinken oder schweben 3D-Karts auf einer neuen Strecke. Die Neigung kommt aus den Höhen an Achsen und Radspuren.
- Köpfe und Rümpfe tragen die Originalzeichnung (`sprites/k3d_*.png`, Kennwerte in `data/kart3d_art.lua`). Beides erzeugt `tools/build_kart3d_art.py` aus den großen Vorlagen (vorn, Seite, hinten). Dobby ist ganz aus Flächen gebaut.
- Zoomie-GT und Buggy tragen ebenfalls die Originalzeichnung (`sprites/k3k_*.png`, `data/kart3d_body_art.lua`, erzeugt von `tools/build_kart3d_body_art.py`). Vorder-, Seiten- und Rückansicht werden auf eine glatte Karosserie projiziert, den Lack färbt `gfx.recolor_paint` wie bei den gemalten Karts. Das kostet je Kart und Farbe einen Bildplatz.
- Bewegung: Beide Hände folgen dem Lenkrad (Arm mit zwei Gelenken), der Kopf schaut in die Kurve, dazu Blinzeln, Ohren, Schwanz, Tücher im Fahrtwind, Jubel, Schreck, Dreher und Wurfarm.
- Drei Fassungen: fein (eigenes Kart und höchstens zwei nahe Gegner), einfach (weniger Flächen, unbewegte Teile zusammengelegt), Standbild in der Ferne (Kart und Fahrer je ein Mesh). Bei „3D einfach“ gibt es keine feinen Karts, und die Standbilder beginnen früher. Unterhalb von Full HD und im geteilten Bild wechseln die Fassungen früher (`FAR`, `STILL` in `render/kart3d.lua`), weil der Unterschied dort nicht zu sehen ist.
- Die Teile werden am Rennstart gebaut (`K3D.prepareRace`) und liegen in einem eigenen Fach der Engine (`r3d.mesh_def` mit viertem Wert `true`, `r3d.mesh_clear(true)`). Reicht es nicht, bleibt das Kart gemalt.
- Vorschau in Garage und Raum: `K3D.show` baut das Modell über mehrere Bilder verteilt, so lange zeigt `SHOW.draw` das gemalte Kart. Gezeichnet wird mit `r3d.scene` (nur Android und Linux), das die gestellten Meshes freigestellt in ein Fenster des fertigen Bildes setzt.
- Auf dem Tab5 fehlt der Schalter, dort bleiben nur leere Aufrufe, und das Fach hat die Größe null.

### Figuren am Straßenrand (`render/folk.lua`)

Auf dem Tab5 und bei „3D-Details: Sparsam“ stehen am Rand gemalte Bilder. Bei „Voll“ (auf Android und Linux auch bei „Automatisch“) wird aus einem Bild in der Nähe der Kamera eine bewegte 3D-Figur; weiter weg bleibt das Bild stehen.

- Die Strecken wissen davon nichts. Sie stellen weiter Bilder auf (`R3H.addProp`) oder malen sie je Bild (`r3d.sprite`). `FOLK.map` ordnet einem Bild eine Figur zu.
- Figuren bestehen aus Teilen mit Gelenken (Kopf, Arm, Schwanz, Körper), Baukasten in `render/folk_cats.lua`. Modelle: `folk_beach.lua` (Strecke 12), `folk_home.lua` (5, 6, 7), `folk_fest.lua` (8, 9, 10, 11). Farben aus `C` gibt es beim Laden noch nicht, dort `gfx.rgb` nehmen.
- Je Kamerabild gibt es höchstens 4800 Flächen (Stufe 3 der Sichtweite, sonst 3200 oder 1800), im Splitscreen weniger je Bildteil. Die nächsten Figuren kommen zuerst, für den Rest bleibt das Bild.
- Bewusst gemalt bleiben Tierärztin, Hunde, Mond, Leckerli-Glas, Sternbilder und alle Schilder.
- `r3d.hide_prop` gibt es nur auf Android und Linux. Fehlt es (Tab5), werden die Modelldateien nicht geladen und kosten keinen Speicher.

### Hindernisse und Bauteile (`render/shapes3d.lua`)

Die Strecken stellen Hindernisse weiter als einfache Kästen auf. Bei „3D-Details: Voll“ auf Android und Linux werden daraus beim Streckenbau schönere Formen, sonst bleibt der Kasten.

- Von selbst: schlanke Pfosten werden rund, kleinere Kästen bekommen gebrochene Kanten. Große Wände und Häuser bleiben glatt, weil sie aneinanderstoßen.
- Gezielt: `SHAPES.box("rock" | "log" | "carton" | "tower", ...)`, `SHAPES.pillar` (Holzstamm) und `SHAPES.curveSign` (Kurventafel mit Pfeilen).
- Auf der Fahrbahn: `SHAPES.puddle` macht aus dem rechteckigen Feld eine unregelmäßige Pfütze mit durchsichtigem Wasser (freier Texturplatz, Art `puddle` in `liquids.lua`), einen Milchfleck oder einen Schneehaufen. Der Fleck deckt die rechteckige Trefferfläche ab. Turbo-Felder bleiben eckig.
- Trefferflächen und Randstreifen sind in beiden Fassungen gleich, `VERGE.watch` merkt sich die Maße des Kastens. `SHAPES.pillar` meldet nichts an, das muss die Strecke selbst tun.
- Feste Flächen auf Android bei „Voll“: höchstens rund 23200 (Strecke 12) von 26000, dazu 34000 für Bewegliches. Je Bild sind 64000 Dreiecke möglich (`MAX_TRIS`), sechs 3D-Karts samt Klarlack brauchen am Start bis zu 39000. Ist eine Liste voll, fehlen zuerst Teile der nahen Karts.

### Was nicht gezeichnet wird

- Bildrand: `outsideView` (LuaRenderer3D.cpp) prüft erst Zellen der Strecke, dann jede Fläche gegen den Sichtkegel, passend zur Breite des Bilds.
- Entfernung: Jede Fläche hat eine eigene Grenze, der Schalter „Sichtweite“ vervielfacht sie (1, 1,5 oder 2,2). Bei „Sehr weit“ verschwindet auf den Strecken nichts sichtbar, bei „Normal“ fehlen ferne Bäume und Rasen.
- Wände an Abkürzungen (`ROUTES.paint`, `wall`): ohne `thick` nur von innen zu sehen, mit `thick` ein Körper mit Oberseite, Außenwand und Stirnseiten (nicht auf dem Tab5).

### Beläge und Effekte (`render/surfaces.lua`, `src/gui/game/LuaRenderer3DFx.h`)

Schalter „Effekte“ in den Bildoptionen, nur auf Android und Linux und nur bei „3D-Details: Voll“ (dort auch bei „Automatisch“). Auf dem Tab5 bleiben leere Aufrufe. Fahrverhalten und WLAN sind davon nicht berührt, auch nasser Asphalt fährt sich wie trockener.

| Stufe | Was dazukommt |
|---|---|
| Aus | Bild wie bisher |
| Beläge | Asphalt, Gras, Sand, Holz, Fliesen, Schnee und Stoff mit gerechneter Körnung und Relief (Normal Mapping), durchsichtige Edelsteine im Vulkan |
| Beläge, Schatten | Ecken und Kontaktstellen werden dunkler (Umgebungsverdeckung aus dem Tiefenpuffer) |
| Alles | Nässe und Politur mit Spiegelungen, Klarlack auf 3D-Karts |

- „Automatisch“ (ab Werk) beginnt mit „Alles“ und geht eine Stufe zurück, wenn das Rennen zwei Sekunden lang unter 52 Bildern je Sekunde bleibt. Erst danach sinkt die Sichtweite. Gemerkt wird das für ein Bild und für das geteilte Bild getrennt (KV `fxau`, `fxas`). „Automatisch“ neu anwählen fängt wieder oben an.
- Neue Bodentextur: Eintrag in `FILES` (Datei) oder `PRESETS` (Muster von `r3d.gen_tex`) mit Belag, Stärke des Reliefs, Politur 0 bis 31 und Anteil nasser Stellen 0 bis 1. Ohne Eintrag bleibt die Textur wie sie ist.
- Beim Laden wird jede 32er-Textur auf 256 x 256 vergrößert und mit Rauschen versehen (rund 350 KB je Platz). Wo es nass ist, sagt eine Karte in Weltkoordinaten, daher wiederholen sich die Pfützen nicht mit den Kacheln.
- Spiegelungen entstehen aus dem fertigen Bild: Gespiegelt wird, was gerade zu sehen ist, sonst der Himmel. Gemalte Karts und Sprites kommen erst danach ins Bild und fehlen deshalb in der Spiegelung, 3D-Karts sind dabei.
- Lack: `r3d.mesh_coat(id)` lässt ein Modell glänzen, `kart3d.lua` ruft das für Karosserie und Heck auf.
- Edelsteine: `r3d.mesh_glass(id)` vor `r3d.add_mesh` macht ein Modell durchsichtig. Der Hintergrund scheint gefärbt und je Facette etwas versetzt durch, dazu Rückseiten und Glanz. Sie werden zuletzt gezeichnet und stehen nicht im Tiefenpuffer: Gemalte Bilder und Partikel hinter einem Stein lägen deshalb davor. Nur an Stellen verwenden, hinter denen nichts fährt. Bei „Aus“, bei „3D-Details: Sparsam“ und auf dem Tab5 bleiben sie undurchsichtig.

### Drift und Spuren (`render/drift_fx.lua`, `src/gui/game/LuaRenderer3DSoft.h`)

Schalter „Drift und Spuren“ in den Bildoptionen, nur auf Android und Linux. Wirkt auf den 3D-Strecken 5 bis 12, die 2D-Strecken und das Tab5 behalten die gezeichneten Funken.

| Stufe | Was zu sehen ist |
|---|---|
| Einfach | gezeichnete Funken und Rauch, keine Spuren |
| Normal (ab Werk) | Funken, Reifenrauch und Glut als Partikel, Reifenspuren für 4 Sekunden |
| Üppig | doppelt so viele Partikel, Spuren für 7 Sekunden |

- Spuren entstehen an beiden Hinterrädern beim Driften, beim Boosten (glühen kurz nach) und beim Durchdrehen am Start, bei allen Fahrern. In der Luft, beim Hüpfen, im Sturz und bei einer Panne reißen sie ab.
- Alles ist nur Anzeige: Fahrverhalten und WLAN sind nicht berührt, jedes Gerät stellt es für sich ein.
- Wo die Hinterräder den Boden berühren, sagt `FX.tires` (Bildschirm): beim 3D-Kart aus dem Modell (`o.tires` in `kart3d.lua`), beim gemalten aus der Tabelle `TIRES` in `renderer2d.lua`. Alle Effekte an den Rädern benutzen das.
- Farbe von Spur und Rauch je Strecke steht in `LOOK` (Schnee, Traumwelt, Sand), sonst Gummi auf Asphalt.
- Gezeichnet wird nach `r3d.render` direkt ins Bild und gegen den Tiefenpuffer geprüft (`r3d.decal`, `r3d.spark`, `r3d.glow`). Die Dreieckslisten bleiben davon frei.

### Himmel, Tageszeit und Wetter (`core/weather.lua`, `render/atmosphere.lua`, `src/gui/game/LuaRenderer3DAtmo.h`)

- Gilt für die Strecken im Freien: 6 Ausflug, 8 Schnurrstüble (es schneit statt zu regnen), 9 Katzen-GP und 12 Strand. Liste: `W.TRACKS`.
  Strecken 1 bis 4 (gemaltes 2D), drinnen und die Traumwelt bleiben, wie sie sind.
- Vor dem Rennen wählbar direkt bei der Streckenwahl (auch im Raum, in der Party unter „Strecken“) und unter Optionen, „Tageszeit und Wetter“: Morgen, Mittag, Abendrot, Nacht; Klar, Wolkig, Regen, Sonnenfinsternis.
  Ab Werk beides Zufall, die Sonnenfinsternis kommt dann in rund jedem zehnten Rennen. Sie findet immer mittags statt.
  Bei Strecken und Cups ohne Wetter steht dort statt der beiden Zeilen, wo man es wählen kann (`hasSky` in track_picker.lua).
- **Das Wetter ändert nur das Aussehen.** Nasser Boden fährt sich wie trockener. Schlagloch und Pfütze liegen an derselben Stelle und wirken gleich,
  nur der Spruch beim Hineinfahren ist ein anderer. Betroffen sind die Pfützen auf Strecke 6 und 12 (`hole = true` bei `SHAPES.puddle`).
- Ablauf bei Regen: rund 30 s nach dem Start fallen die ersten Tropfen, nach etwa einer Minute hört es auf, dann kommt der Regenbogen und
  der Boden trocknet langsam. Rundenereignisse mit Regen oder Schnee (Hochwasser, Sommerregen, Schneefall) machen den Boden ebenfalls nass.
  Regen ist durchgehend zu hören, unter Dach gedämpft (`sfx.rain`). Schnee fällt leise.
  Am Strand beginnt „Mittag“ am Nachmittag, und die Sonne sinkt über das ganze Rennen (`dusk`, nach dem Fortschritt des Führenden,
  höchstens in 75 s). Andere Tageszeiten bleiben dort, wie gewählt.
- Die Sonnenfinsternis beginnt, wenn der Führende in Runde 2 fährt, bei nur 2 Runden schon 10 s nach dem Start, und dauert 28 s.
  Regen aus einem Rundenereignis wartet, bis sie vorbei ist.
- Scheinwerfer und Rücklichter folgen der Nase des Karts (`ANIM.heading`, dieselbe Richtung wie das 3D-Modell), der Lichtkegel
  schaut beim Lenken noch etwas weiter in die Kurve (`CURVE_LIGHT`).
- Alles ist eine Rechnung aus einer Zahl, `G.raceTime` und der Runde des Führenden. Der Host würfelt die Zahl und schickt sie in `START` mit,
  deshalb sehen alle dasselbe Wetter, ohne dass im Rennen etwas gesendet wird.
- Schalter „Himmel und Wetter“ (Optionen, Bild): Automatisch, Aus, Einfach, Voll. Einfach: wenige Tropfen, Licht nur am eigenen Kart, keine
  Wolkenschatten und Schleierwolken, weniger Blendenflecke und Lichter. Automatisch beginnt mit Voll und geht auf Einfach, wenn das Bild stockt, aber erst nachdem „Effekte“ gespart hat.
- Die Sonne steht so tief (`SUN_TOP`), dass sie beim Fahren ins Bild kommt. Wer auf sie zufährt, sieht Blendenflecke (`sunFlare`),
  verdeckt sie etwas, verschwinden sie.
- **Lichter an der Strecke** (`render/night_lights.lua`) gehen im Abendrot an und leuchten bei Nacht und Finsternis voll: Lichterketten, Stände,
  Badehäuschen, Boxengasse, Fackeln, Leuchtturm, Knicklichter der feiernden Katzen, Glühwürmchen. Die Strecken melden sie beim Aufbau an
  (`G.NIGHT.lamp`, `chain`, `stall`, `stick`). Höchstens 8 davon beleuchten den Boden, bei „Einfach“ keines.
- Leuchtende Fenster (`G.NIGHT.window`, `wall`, `r3d.pane`) stehen fest in der Engine. In manchen sitzt eine Katze, in anderen flackert der Fernseher.
- Drinnen gibt es kein Wetter, aber im Supermarkt geht in der letzten Runde das Licht aus (`K7.darkness`, angemeldet mit `G.ATMO.setHall`).
  Dann fahren die Karts mit Scheinwerfern und Rücklichtern, abgestuft über denselben Schalter. Bei „Aus“ und auf dem Tab5 wird nur das Bild dunkler.
- Der Himmel über dem Panorama wird gerechnet, je Bild nur ein paar Zeilen. Wo die Landschaft anfängt, steht in `data/skylines.lua`
  (erzeugt von `tools/build_skylines.py`), die Farben je Uhrzeit in `data/skies.lua`.
- Neue Strecke im Freien: Eintrag in `W.TRACKS`, in `PANO` (atmosphere.lua) und eine Regel in `build_skylines.py`. Lichter meldet die Strecke bei `G.NIGHT` an.
- Tab5: nur leere Aufrufe, dort bleibt alles beim Alten.

### Burg Schnurrstein (Strecke 13)

- Vorbild ist die Dischinger Burg bei Stuttgart-Weilimdorf. Der Grundriss folgt der Infotafel vor Ort, das Gelände dem
  Höhenmodell DGM1. Datenquelle: LGL, www.lgl-bw.de, dl-de/by-2-0. Maßstab 1 m = 3,5 Einheiten, -z ist Osten.
- Dateien: `data/track13_burg_data.lua` (Anmeldung, Zonen, Sprüche), `tracks/track13_burg.lua` (Verlauf, Wege, Laufzeit),
  `track13_castle.lua` (Gelände, Ruine, Burg), `track13_halle.lua` (Innenräume), `track13_leben.lua` (Figuren, Hühner, Belagerung, Fackeln),
  `track13_kit.lua` (Zeichenhilfen), `render/folk_castle.lua` (Figuren), `render/models3d_castle.lua` (Huhn, Kohl, Staub).
- Alles, was nur zur fertigen Burg gehört, steht zwischen `r3d.interior(true)` und `r3d.interior(false)`; in Runde 1 blendet
  `r3d.view_group(0)` es aus. Die Innenräume liegen 1000 Einheiten tiefer. An `trackCuts` springt die Strecke dorthin, die Kamera springt mit.
- `FOLK.stage(name, x, y, z, h, { yaw, when, move, near })` stellt eine Figur ohne Bild auf: `when()` sagt, ob sie da ist,
  `move(f, now)` bewegt sie. Ohne 3D-Figuren (Tab5) stehen dort gemalte Gruppen.
- Texturierte Flächen nehmen nur die Helligkeit der Farbe an. Wer eine andere Farbe braucht, braucht eine eigene Textur.
- Feste Flächen: rund 25500 (gesamt mit Beweglichem) auf Android, 6000 von 6800 auf dem Tab5. Gerade Straßenstücke (`paintRoad`) und fast ebener Boden
  (`buildGround`) werden zusammengefasst. Auf dem Tab5 bleiben höchstens rund 3800 von 4200 Dreiecken je Bild (gemalte Karts).
- `KIT.solid = true`: Flächen mit Normale werden einseitig gezeichnet, die Rückseite kostet dann nichts. Nur für geschlossene Körper
  und Boden, nicht für Fahnen und Zäune. Verdrehte Vierecke teilt der Baukasten selbst in zwei Dreiecke.
- `G.ROUTES.compact(segs, from, to)` (`core/routes.lua`) legt Werte, die viele Segmente gemeinsam haben, nur einmal ab und spart
  so Lua-Speicher. Erst aufrufen, wenn der Weg fertig ist, danach solche Felder nicht mehr auf `nil` setzen.
- Aufgaben: Sieg, Mutprobe geschafft (`PROG.run.brook`), Geheimgang gefunden und Sieg (`PROG.run.secret`).

### Innenräume (`r3d.interior`, `r3d.view_group`)

Der Vulkan enthält eine ganze Höhle. Flächen, die zwischen `r3d.interior(true)` und `r3d.interior(false)` entstehen, gehören zum
Innenraum. Vor jedem Kamerabild wählt `VOLC.chooseView`: 0 = nur draußen, 1 = beides (an Tor und Krater), 2 = nur Höhle. So kostet
die Höhle draußen keine Rechenzeit und die Insel drinnen keine. Das Tab5 baut die Höhle gröber: weniger Kristalle, kein
Stalaktit, keine Laterne, halbe Schienen. Strecke 12 hat dort rund 5830 feste Flächen von 6800 möglichen (`MAX_QUADS`, davon 900 für
Bewegliches), auf Android rund 23200 von 26000.

### Wasser und Lava (`render/liquids.lua`)

`G.LIQUID.set(platz, name)` macht einen Texturplatz flüssig (sea, foam, lagoon, river, pond, night, basin, lava). Das Muster hängt
an der Weltposition und bewegt sich von selbst.

- 3D-Details „Sparsam“ (Tab5): zwei Wellenfelder werden laufend in die kleine 32er-Textur gerechnet, bei
  Lava ein glühendes Netz, bei Wasser helle Kämme, die fast alle in dieselbe Richtung laufen (sonst entstehen Kreise).
- 3D-Details „Voll“ (nur Android und Linux): zwei verschiebbare Lagen mit 256er-Karten, Himmelsspiegelung und Sonnenglanz je nach
  Blickwinkel. Der Speicher dafür wird erst beim Rennen geholt und danach freigegeben.
- Echte Wellen (`wellen`): Nahe der Kamera zerlegt `splitWater` waagerechte, rechtwinklig liegende Wasserflächen beim Zeichnen in
  Zellen und hebt sie an. Das kostet keine festen Flächen. Schräg liegende Flächen (Pfützen, Bach) bleiben eben.
- Durchsichtig (`klarheit`): Wasser wird nach allem anderen gemalt und mischt sich mit dem, was schon dasteht. Der Tiefenpuffer
  sagt, wie tief es dort ist. Deshalb gehört unter jedes Wasser ein Grund, sonst bleibt es dort undurchsichtig. Am Schnurrstrand
  fällt der Sandboden bis 38 Einheiten vor dem Ufer ab.
- Leben unter Wasser am Schnurrstrand (`tracks/track12_sealife.lua`): Seesterne, Muscheln, Seegras und Fischschwärme, nur bei
  vollen 3D-Details.

## Sichtweite und Flackern

- Zeilen mit „< WERT >“ (zum Beispiel die Auflösung): Tipp auf die linke Hälfte stellt eine Stufe zurück, auf die
  rechte eine Stufe vor. Stufen, für die der Speicher nicht reicht, werden übersprungen.
- „SICHTWEITE“ (Optionen, Grafik): AUTOMATISCH, NORMAL, WEIT oder SEHR WEIT. Automatisch beginnt auf Android und
  Linux bei SEHR WEIT und geht dauerhaft eine Stufe zurück, wenn die Bildrate unter 54 fällt. Das Tab5 bleibt auf NORMAL.
- Texturen werden in der Ferne gemittelt (Mipmaps in `LuaRenderer3D.cpp`, nicht auf dem Tab5), damit nichts flimmert.
- Beim Bauen: nie zwei Flächen an dieselbe Stelle legen. Der Tiefenpuffer trennt Flächen im Abstand d nur bis
  etwa √(36000 · d) Einheiten Entfernung (0,15 → 73). Kästen lieber stapeln als ineinanderstecken.

## Spaß zu mehreren (`core/fun.lua`)

- **Miau**: Jeder Fahrer hat seinen eigenen Ruf; KI-Fahrer in der Nähe antworten manchmal.
- **Treffer mit Namen** stehen links unter der Anzeige. Wer dich erwischt hat, trägt einen roten
  Pfeil, bis du ihn zurück erwischst.
- **Zuschauen und Anfeuern** im WLAN, solange andere noch fahren.
- **Ehrentitel** nach dem Rennen, höchstens drei, Menschen gehen vor.
- **Revanche oder Zufallsstrecke**: Im WLAN stimmen alle ab. Es geht los, sobald alle gewählt haben,
  spätestens 8 Sekunden nach der Stimme des Hosts. Bei Gleichstand gewinnt der Zufall.

## Menüs und Anzeigen

- **Startbild** (`render/menu.lua`): Grand Prix, Einzelrennen, Mehrspieler, Garage, Aufgaben, Optionen und Beenden
  (fragt nach, erst der zweite Druck beendet). Danach Fahrer, Kart und Strecke. "Garage" zeigt nur Fahrer und Kart und führt zurück zum Start.
- **Streckenwahl** (`render/track_picker.lua`): Strecken oder Cups mit Bild. Tempo, Gegner und Runden stehen daneben.
  Dieselbe Seite benutzt der Host in der Lobby (`render/lobby.lua`).
- **Tafeln** (`render/overlays.lua`): Optionen, Pause, Aufgaben und Belohnungen, eigener Cup, Streckenvorstellung, Meldungen.
- **Rennen** (`render/race_hud.lua`): Rang, Runde, Tempo, Drehzahl, Karte und Abstände. Die Touch-Tasten liegen, wo sie immer
  lagen. Mit Controller bleiben nur Item und Driftladung.
- **Menüknopf** (App, `addMenuButton` in `MainActivity.java`): oben rechts, wirkt wie die Start-Taste. Im Rennen öffnet er die
  Pause mit den Einstellungen, sonst die Optionen, auch in der laufenden Party. Ohne andere Geräte wartet die Party so lange.
- **Nach dem Rennen**: `core/finish.lua` (Ausrollen), `render/ui.lua` (Siegertreppe, Cup-Tabelle, Siegerehrung).
- **Neue Seite bauen**: Rechtecke, Treffer, Controller-Weg und Zeichnen gehören zusammen in eine Datei. Texte in den Spieldaten
  dürfen ae/oe/ue enthalten, `KIT.de` macht daraus Umlaute.

## Bewegung der Karts

`render/kart_anim.lua` (`G.ANIM`) bewegt Karts und Fahrer. Nur Anzeige, ohne Einfluss auf Fahrphysik und WLAN.

- **Drehen:** Sieben gezeichnete Ansichten und zwei Zwischenansichten (`_mid1`, `_mid2`) für den Bereich, in dem man beim Lenken ständig fährt. Kurz vor dem Wechsel wird das Bild schmaler (2 % zwischen den engen, 9 % zwischen den weiten Ansichten, Parameter `wide` an `r3d.sprite` und `gfx.sprite_3d`), dadurch wirkt der Wechsel wie eine Drehung.
- **Kein Flackern:** Die Ansicht wechselt erst, wenn der Winkel die Grenze um `HOLD` überschritten hat. Das Bild dreht sich höchstens mit `TURN_RATE`, die Fahrphysik lenkt davon unabhängig sofort.
- **Zwischenansichten:** `tools/build_kart_mids.py` biegt eine Ansicht ein Stück in Richtung der nächsten, ohne Bilder zu überblenden. Bei Gokart, Einkaufswagen, Saug-Jet und Rakete liegen beide zwischen hinten und `_soft` (Liste `EARLY`), sonst eine vor und eine nach `_soft`.
- **Tab5:** Nur das Kart auf Platz 1 lädt die Zwischenansichten, das spart Speicher. Alle anderen Geräte laden sie für jedes Kart.
- **Räder:** Zweites Radbild (`body_<kart><ansicht>_spin.png`), abwechselnd gezeichnet, schneller bei höherem Tempo. Der Schlitten hat keins.
- **Fahrer:** Federt beim Lenken, Bremsen und Beschleunigen. Jubelt mit erhobenen Pfoten (`drv_<id>_paws.png`), duckt sich und zittert bei Schreck und Verfolgung. Auslöser ist `G.spawnEmote`.
- **Blinzeln:** `drv_<id>_blink.png` in der Ansicht von vorn, auch auf Startbild, Fahrerwahl und Lobby. Ente und Baby haben ohnehin geschlossene Augen.
- **Podium:** Die Plätze 4 bis 6 stehen groß und mit Platzziffer vorn, die übrigen Figuren klein dahinter.

Die Zusatzbilder baut `tools/build_kart_anim.py` aus den vorhandenen Bildern. Nach Änderungen an Karts oder Fahrern neu ausführen, danach `build_kart_mods.py` und zuletzt `build_kart_mids.py`.

### Fahrzeugmods am Kart

Motor, Räder und Heck sieht man in Garage, Lobby und Rennen, bei allen Karts und auch bei Mitspielern und Computergegnern.
Der Schirm hat je Form ein eigenes Bild in jedem Motiv; die Rundkappe ist das bisherige Bild.

- **Bilder:** `mod_<kart>_<rad|motor|heck>_<art>.png` und `glider_<motiv>_<form>.png` sind Bögen, vier Ansichten je Zeile: sieben gezeichnete, bei den Karts dahinter die zwei Zwischenansichten.
  Sie kommen aus `tools/build_kart_mods.py` und `tools/build_glider_shapes.py`. Rote Flächen eines Teils nehmen die Lackfarbe an.
- **Beim Laden** (`render/kart_mods.lua`) stempelt `gfx.stamp` die Teile in eine Kopie der Kartbilder, danach wird lackiert. Im
  Rennen kommen dadurch keine Zeichenaufrufe dazu. Kennt eine Firmware die Funktion nicht, sieht man Serienteile.
- **Vorschau** (`render/kart_show.lua`): Garage und Raum zeigen das Kart auf einem Drehteller einmal rundherum, bei Fallschirm und
  Motiv am Schirm, bei Turbo mit Flammen. Im Raum liefert `GARAGE.look(..., round)` die Ansichten je Platz.
- **Neues Kart:** Radkästen und Höhen in `WHEELS` und `MOUNT` von `build_kart_mods.py` eintragen, Bilder neu bauen.
- **Tab5:** Computergegner fliegen dort mit der Rundkappe, das spart Speicher.

## Pfotenparty: Auswahl und Bedienung

- **Wem gehört welches Bild?** (`render/split_who.lua`): Das geteilte Bild steht schon vor dem Countdown. Auf jedem Teil liegt
  ein Schild mit Kopf, Name und Controller; wer eine Taste drückt, lässt sein Schild hüpfen. Beim Start schrumpft es weg. Auf der
  Bereit-Seite zeigt ein kleiner Fernseher neben jedem Namen den Platz.
- **Fernseher fällt aus** (`party/hooks.lua`): Ein gemeinsames Minispiel hält an, höchstens 10 Sekunden, und wartet 5 Sekunden,
  sobald der Fernseher zurück ist. Rennen laufen weiter. Kommt von einem Mitspieler 0,3 Sekunden nichts an, gilt sein Stick als
  losgelassen.
- **Ablauf** (`party/setup.lua`): Spieler, Teams, Spiel, Strecken, Start. Jeder Schritt ist ein eigener Bildschirm. Seltene
  Einstellungen (Tore, Eröffnung, Pausenspiele, Erklärungen, Fernseher) stehen unter "Weitere Einstellungen".
- **Gastgeber:** Sobald die Spieler an seinem Gerät fertig sind, darf er schon Spiel und Strecken einstellen, während andere noch
  wählen. Unten sieht er, wer fertig ist. Fehlt beim Start noch jemand, fragt das Spiel einmal nach.
- **Seiten** (`party/page.lua`): Knöpfe werden einmal beschrieben und gehen dann mit Finger und Steuerkreuz gleich.
- **Auswahlrahmen** (`KIT.ring`): Jeder Controller hat seinen eigenen in seiner Spielerfarbe. Zwei auf einem Feld liegen ineinander,
  ab drei teilen sie sich den Rahmen. Wo nur einer entscheidet (Gastgeber, Sieger), ist nur seiner zu sehen. Gelb heißt: eingestellt.
- **Allein spielen** heißt: Party starten und die übrigen Plätze auf KI lassen.
- **Strecken** (`party/track_sets.lua`): Bild je Strecke, antippen erlaubt oder sperrt sie. "3D-Strecken" (Vorgabe, ohne die
  Strecken 1 bis 4) und "Alle" sind Abkürzungen, jede Änderung daran wird zur eigenen Auswahl.
- **Teams** (`party/teams.lua`): Jeder gegen jeden, immer Paare oder 2 bis 5 Teams, höchstens eins weniger als Karts. Figur
  antippen (A, links/rechts) wechselt ihr Team, "Hier mitmachen" geht direkt. Der Gastgeber darf jeden zuweisen und alle
  auslosen. Mitspieler sehen die Seite auf ihrem Gerät, sobald sie "Fertig" sind. Wer offen bleibt, wird zugelost, KI füllt auf.
- **Wahl vor dem Rennen:** Der Sieger wählt aus allen zu Beginn erlaubten Strecken; schon gefahrene sind gesperrt, bis keine mehr
  übrig ist. Danach wählt er getrennt davon die verrückte Regel oder "Ohne Sonderregel".
  Ein Veto des Letzten trifft nur die Strecke, die Regel bleibt.
- **Tasten** (`TOUCH.keys` in `party/touch.lua`): Wer mit Controller oder Tastatur spielt, sieht in jedem Minispiel, welche Taste
  was tut; in der Katzbalgerei je Spieler mit den Angriffen seiner Figur.
- **Mathrunner** (`party/game_mathe.lua`, am Tor): Sechs Paare Rechentore, für alle dieselben. Am Ende futtert ein Kater die
  Leckerlis; je mehr man hat (gemessen am bestmöglichen Weg), desto schneller ist er satt. Knopf halten heißt rennen.
- **Der Boden ist Lava** (`party/game_lava.lua`, in der Pause): Von Möbel zu Möbel springen. Was wackelt, geht unter. Die äußeren
  Möbel bleiben weg, die vier letzten tauchen immer wieder auf, wackeln aber immer kürzer vorher. Drei Leben.
- **Schrottkart** (`party/schrott.lua`, verrückte Regel): In diesem Rennen gilt der Verschleiß, auch wenn er in den Optionen aus ist.
- **Party-Ende** (`party/honors.lua`): eine Ehrung je Spieler aus den Zahlen der Party, danach das Siegertreppchen.

## Lobby und Splitscreen-Anzeige

- **Raum** (`render/lobby_seats.lua`): Jeder Controller ist ein eigener Spieler mit eigenem Bereich: Name, Fahrer, Kart,
  Farbe, "Fertig". Kostüm, Mods, Schirm und Turbo stehen unter "Mehr" (Y). Groß zeigt ein Gerät nur seine eigenen Spieler. Die
  Leiste oben zeigt überall alle Plätze und live, was die anderen gerade gewählt haben. Sind alle fertig, erscheint beim
  Gastgeber unten groß "Weiter" (Finger oder A an jedem seiner Controller). Vorher kommt nur er selbst über "Trotzdem" weiter.
  Hoch und runter bleibt im eigenen Feld: Nach der letzten Zeile geht es oben weiter. Passen nicht alle Zeilen hinein, zeigt ein
  weißer Balken rechts, wo man ist. Die Optionen öffnet im Raum Start oder ein Fingertipp.
- **Plätze:** Der Gastgeber stellt Platz 2 bis 6 auf Spieler, KI oder Aus. Ein Rennen hat dadurch 2 bis 6 Karts.
- **Splitscreen** (`render/split_hud.lua`): Rang, Runde, Item-Symbol, Tempo, Driftladung und Abstand je Fenster, eine gemeinsame
  Karte für alle. Der Abstand gilt zum Vordermann, beim Führenden zum Verfolger. Hinweise stehen am Himmel oder unter dem Kart
  (`HUD.hints`), nie auf der Straße davor.
- **Fernseher per HDMI (Android, `TvScreen.java`):** Der Fernseher bekommt ein eigenes Bild in seinem Format statt der
  Handy-Spiegelung. Beim ersten Anschließen fragt das Spiel, ob alle vier Ecken zu sehen sind, und merkt sich den Rand je
  Bildschirm. Später im App-Menü unter "Bild am Fernseher anpassen".
- **Tonausgabe (Android, `AudioOut.java`):** Android schickt den Ton nicht von selbst zum Fernseher, HDMI gilt dort als
  "nicht automatisch". Die App verlangt ihn deshalb ausdrücklich (`setPreferredDevice`). Unter Optionen, Ton, Ausgabe:
  Automatisch (Fernseher, wenn einer dranhängt, sonst wie Android), Fernseher, Kopfhörer, Gerät. Im Spiel `game.audio_out()`.
- **Wer ist wo zu hören (`core/tv_sound.lua`):** Zeigt ein Gerät mehrere Fahrer im geteilten Bild, klingen alle Karts im Bild gleich laut,
  zusammen so laut wie sonst eines. Wer im Ziel ist, verstummt. Läuft der Ton des Gastgebers am Fernseher, meldet er das (Paket `TVS`)
  und die Geräte der Mitspieler bleiben stumm. Dort schaltet "Ton hier" unter Einstellungen, Ton ihn wieder ein, bis man den Raum verlässt.
- **Einheitliche Lautstärke (Handy, RG, Linux):** `LelaHostAudio.cpp` misst jeden Klang und senkt zu laute ab: Rennklänge knapp über den Motor,
  Fanfaren etwas darüber (`kEngineAmp`, `kLoudRace`, `kLoudFanfare`). Mehrere Klänge zugleich werden zusammen kaum lauter als einer.
- **Im Hintergrund (Android):** Liegt die App hinter einer anderen oder ist der Bildschirm aus, stehen Spiel und Ton still und verbrauchen
  keinen Akku. Wer allein fährt, findet danach das Pausenmenü vor. Sind andere Geräte im Raum oder Rennen, läuft das Spiel stumm weiter,
  sonst flögen sie heraus. Das entscheidet `on_background()` in `main.lua`; die App fragt es über `mayRest()`.
- Schriften, Flächen und Symbole kommen aus `render/kit.lua`. Kennt die Engine `gfx.font` nicht, zeichnet dasselbe Werkzeug
  mit Pixelschrift und Rechtecken weiter.
- Neu bauen: `tools/build_ui_fonts.py`, `build_item_symbols.py`, `build_orange_villain.py`, `build_ui_art.py`, danach
  `gen_raw_sprites.py`.

## WLAN-Protokoll

- UDP, Pakete `LKM|…`. `MP.PROTO` = 24: Nur gleiche Stände spielen zusammen, ältere werden mit
  einem Hinweis abgewiesen. Bei Änderungen am Paketformat erhöhen.
- `WEAR|slot|abschnitt|zustand %|schläge|x Kart|x Fahrer`: Verschleiß und Reparatur, jedes Gerät meldet seine eigenen Karts. Der Schalter des Hosts steht in Feld 15 von `START`. Feld 16 ist das Wetter (`core/weather.lua`): Startwert mal 100, Tageszeit mal 10, Wetter.
- Über einen Treffer entscheidet immer das Gerät, dem das getroffene Kart gehört; KI-Karts gehören dem Host.
