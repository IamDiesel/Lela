# Lola-Kart 3D – Spielregeln, Steuerung und WLAN

Stand 22.12.2026. Was streckenübergreifend gilt und wo es im Code steht
(`sd_games_examples/lola_kart/`).
Grundsätze, Ablauf und Checklisten für neue Karten, Figuren und Items: `LOLA_KART_GAMEDESIGN.de.md`.

## Runden

- Jede Strecke hat je Tempostufe eine eigene Rundenzahl (`G.lapsFor` in `core/state.lua`), mindestens 2.
  Sie passt zur Streckenlänge und zu Ereignissen, die erst in einer bestimmten Runde kommen.
- Im Menü einstellbar (`G.lapMode`). Im WLAN gilt die Einstellung des Hosts.
- Bestzeiten sind Rundenschnitte und damit bei jeder Rundenzahl vergleichbar.

## Steuerung

| | Touch | Controller |
|---|---|---|
| Gas | von allein | **A** oder R2 (abschaltbar: „GAS (CONTROLLER)“) |
| Bremse | BREMSE | B |
| Drift und Hüpfen | DRIFT | R1 |
| Item | ITEM | X oder L1 |
| Miau, Türen öffnen | Tipp aufs eigene Kart | **L2** oder Y |

Bis App 95 bremste L2. Beim ersten Start danach stellt `moveL2` in `core/pads.lua` auch gespeicherte Belegungen um, wenn L2 noch auf
seinem alten Platz liegt, B oder eine andere Taste bremst und Miau ein Feld frei hat. Alles selbst Geänderte bleibt.

In den Minispielen gilt ein eigener Tastenblock:

| | Touch | Controller |
|---|---|---|
| Springen, Aktion | großer Knopf | R1 oder A |
| Angriff 1, Angriff 2 | Raute rechts | X, Y |
| Block | Raute rechts | B oder L2 |

- **Touch ist eine eigene Eingabe wie ein Controller.** Eine Einstellung dafür gibt es nicht. Tippen bedient immer die Menüs, macht
  aber niemanden zum Spieler. Im Rennen und im Minispiel zählt nur, wer mit Touch spielt; die anderen erreichen nur den Menüknopf.
- **Allein am Handy:** Ein Druck am Controller übernimmt sofort. Fährt der Controller, zeigt ein Tipp kurz „Mit Touch weiterfahren“,
  erst der zweite Tipp darauf wechselt (`IN.drawOffer` in `core/input.lua`). Ist der Controller weg, bleibt der Knopf stehen.
- **Als weiterer Spieler:** Spielt am Gerät schon ein Controller und ist ein Platz frei, steht bei der Figurenwahl „Mit dem Handy
  mitspielen“. Nicht am Gastgeber mit Fernseher und nicht auf Geräten mit eingebauten Tasten.
  Neigung gibt es nur für den Touch-Spieler; teilen sich mehrere das Handybild, ist sie zuerst aus.
- **Bild am Handy mit Touch-Spieler:** Zeigt der Fernseher die anderen, gehört das Handybild ihm allein. Sonst ist es geteilt, seine
  Knöpfe liegen an den gewohnten Stellen über dem ganzen Bild. Sein Item steht wie bei allen oben rechts in seinem Fenster,
  benutzt wird es mit einem Tipp unten in der Bildmitte. Gemeinsame Minispiele: ein Bild und seine Knöpfe.
- Lenken durch Neigen ruht, solange ein Controller benutzt wird (`IN.tilting` in `core/input.lua`). Es kommt
  mit dem Wechsel zu Touch zurück.
- „Nullen“ (Knopf über BREMSE, solange die Neigung lenkt; auch STEUERUNG > „Neigung nullen“): Die jetzige Haltung ist
  geradeaus. Das gilt bis zum Neustart des Spiels. Ohne eigenes Nullen misst jeder Rennstart die Haltung selbst.
- Raketenstart: mit Controller Gas bei Gelb, sonst die Item-Taste. Bei Rot platzt der Motor, siehe „Startampel“.
- Tab5-Tastatur: Lenken mit ← → oder A D, Bremsen ↓ oder S, Drift/Springen Leertaste oder Strg, Item Enter, E, M oder
  Alt, Miau Q, Menü Esc oder P, Zurück Rücktaste. Gas von allein. Tasten lassen sich halten und kombinieren.
- „STEUERUNG“ hat am Tab5 zwei Zeilen mehr: „Tastatur“ (Wie Lela OS, An, Aus) und „Bildschirm drehen“ (Wie Lela OS,
  Automatisch, Normal, Gedreht). Beide überstimmen Lela OS nur, solange das Spiel läuft (`IN.TAB5` in `core/input.lua`).
- Zwei Controller an einem Android-Gerät: WLAN-Raum öffnen, am zweiten Controller A, B, X oder Y drücken.
  Links/rechts wählt den Fahrer, hoch/runter das Kart, B steigt aus. Der geteilte Bildschirm geht dabei von
  selbst an, weitere Mitspieler kommen wie gewohnt per WLAN dazu (bis vier im Bild). Wer zuerst drückt, ist
  Spieler 1; eingebaute Tasten sind immer Spieler 1. Technik: `core/duo.lua`, `input.pad2()`.
- Welcher Controller wem gehört und was seine Tasten tun, regelt `core/pads.lua` (`G.PADS`, Übersicht im Dateikopf). Die App
  meldet dafür jeden Controller einzeln (`input.pad_raw`, `input.pad_info`), wiedererkannt wird er an Hersteller und
  `InputDevice.getDescriptor()`. Nintendo-Controller melden für die mit A beschriftete Taste B, für X Y; das dreht
  `core/pads.lua` um, damit A immer Auswählen ist. Eigene Belegungen stehen unter `padl_…` und `padr_…` im Spielstand,
  alte werden übernommen.
- **Optionen > Steuerung > „Controller: Namen und Tasten“** (`render/pad_page.lua`, `G.PADPAGE.open()`): Jeder Controller, den
  dieses Gerät kennt (bis acht, `padk…` im Spielstand), bekommt dort einen eigenen Namen, seine Beschriftung und seine Tasten für
  Rennen und Minispiele: je Aufgabe zwei Felder, auch leer. Zugewiesen wird nur, was wirklich gedrückt wurde. Eine Taste hat je
  Block nur eine Aufgabe; ist sie schon vergeben, fragt die Seite, ob sie umziehen soll. Gleiche Modelle zählen durch („Nintendo Controller 2“), wer eine Taste drückt, leuchtet auf. In Menüs bleibt A immer
  Auswählen und B Zurück. In einem laufenden WLAN-Rennen und in der laufenden Party fehlt der Eintrag.
  Bedienen darf sie jeder angeschlossene Controller, auch ohne Fahrer (`PADS.edges()`, `anyPad`). In der Liste springt die
  Auswahl beim ersten Druck auf den Controller, der gerade übernimmt.
- **Hinweise mit Tastennamen** im Rennen und in Minispielen immer über `G.PADS.keyFor(aufgabe)` bauen, nie „R1“ fest hineinschreiben. Einen
  eigenen Controller-Namen zeigt auch das Schild vor dem Start (`G.PADS.ownName(fahrer)`).
- Bei zwei Spielern liegen die Bilder nebeneinander, auf Wunsch untereinander (GRAFIK > „BEI 2 SPIELERN“).

### Freies Fahren (Option, ab Werk aus, `core/free_drive.lua`)

**Optionen > Rennen und Regeln > „Freies Fahren“** (`G.freeDrive`, im Spielstand `freedrive`). Aus fährt das Spiel genau wie ohne diese Datei:
Das Kart dreht sich höchstens 66° von der Straße weg und kommt deshalb immer voran. An:

- **Umdrehen:** Bremse halten und lenken. Unter 45 % des Höchsttempos dreht das Kart fast auf der Stelle, einmal herum in gut einer
  Sekunde. Schnell und ohne Bremse bleibt es bei höchstens 83°, damit sich niemand aus Versehen umdreht.
- **Rückwärtsgang:** Bremse nach dem Stillstand weiter halten. Höchstens 28 % des Höchsttempos, die Anzeige zeigt „R“. Im Code ist das
  `r.rev`, `r.speed` bleibt dabei 0.
- **Kamera** folgt der Nase ganz statt zu 55 %, in Tunneln rückt sie beim Wenden näher heran.
- **Falsche Richtung:** nur ein Hinweis, niemand wird zurückgesetzt. Rückwärts über die Ziellinie zählt eine Runde zurück.
  Turbofelder, Rampen, Ringe, Windschatten, Ansagen und die Tafel für Abkürzungen gelten nur in Rennrichtung.
- **Lücken und Tore:** Springen geht nur vorwärts, gegen die Richtung hält das Kart an der Kante. Tore bleiben von hinten zu.
- Die flachen Strecken 1 bis 4 kennen keinen Winkel, dort gibt es nur den Rückwärtsgang.
- Gilt je Gerät, weitere Controller übernehmen den Schalter des ersten. Computergegner fahren wie immer. Im WLAN sind keine neuen Pakete nötig
  (`MP.PROTO` bleibt), flüssig zeigen den Geisterfahrer aber nur Geräte mit diesem Stand (`core/glide.lua`).
- Beim Bauen: Wer mit `r.relYaw` rechnet, nimmt `G.FREE.fold`/`unfold`, und was nur in Rennrichtung gelten soll, prüft
  `G.FREE.against(r)`.

## Fahren

- **Drift-Turbo** in drei Stufen (`G.DRIFT_TIERS`), auch die KI nutzt ihn.
- **Ein Drift ist immer eine Kurve** (`DRIFT_TURN`, `DRIFT_TIGHTEN`, `DRIFT_WIDEN` in `core/physics.lua`): Einlenken macht sie
  enger, Gegenlenken weiter, geradeaus geht es nicht. Wer trotzdem geradeaus rutscht, lädt nichts auf und verliert den Drift.
- **Drifttaste zu früh gedrückt** (`G.driftWaits`): Wer sie schon vor dem Start, beim Anfahren oder nach einem Rempler hält,
  driftet, sobald Tempo und Lenkung reichen. Loslassen und neu drücken ist nicht nötig.
- **Fehlersuche Drift** (`core/pad_trace.lua`, `KeyLog.java`): Bleibt der Drift trotz Taste, Tempo und Lenkung aus, zählt der
  Spielstand mit (`driftnix`, `driftnixa`). `tasten.txt` neben `takt.txt` enthält, welche Tasten Android meldet. Nur vorübergehend.
- **Zieleinlauf** (`core/finish.lua`): Das Kart rollt von allein weiter, der Fahrer jubelt, rechts füllt sich die Zielliste.
  Nach 1,7 Sekunden erscheint „WEITER / BEENDEN“ und wartet. Im Cup zählt das Rennen auch bei „BEENDEN“.
  Im WLAN bleibt es beim bisherigen Ablauf.
- **Windschatten**, **Rempeln nach Gewicht** und **Hüpfen über Fallen und Pfützen** gelten für alle.
- **Hüpfen als Ausweichmanöver**: Fliegende Geschosse lassen sich im richtigen Moment überspringen
  („DRUEBERGEHUEPFT!“). Der Gewitterwolke entkommt man mit einem Turbo.
- Kein Gummiband. Items richten sich nach dem Abstand zum Führenden in Sekunden, nicht nach dem Platz.

### Lenkhilfe (Option, ab Werk aus)

**Optionen > Steuerung > „Lenkhilfe“** (`G.assistOn`, im Spielstand `assist3`), auch in der Pause. Gilt für alle Fahrer am selben Gerät.

- **Aus:** Es lenkt allein der Fahrer, auch auf Abkürzungen und im Sprung.
- **An:** zieht das Kart zur Bahn und zur Mitte zurück, solange niemand lenkt, nimmt auf schmalen Wegen einen Teil der Kurve ab (`route.lead`)
  und hält es beim Turmsprung im Freibad über der Landung (`seg.airLim`).
- In beiden Fällen: Im Sprung ist bei |x| = 2,45 Schluss, und wer neben der Bahn auf festem Boden landet, rollt an ihren Rand zurück.

### Landeziel (`render/landing.lua`)

Jeder Sprung über eine Lücke zeigt auf den 3D-Strecken, wo man aufsetzen soll: eine türkise Zielscheibe auf der Landestelle und darüber ein
schwebender Pfeil, im Flug auch am Bildrand, wenn das Ziel daneben liegt. Gilt von selbst für `seg.gap` und `route.leap`, mit und ohne Lenkhilfe.
Reine Anzeige. Auf dem Tab5 gibt es nur den Pfeil (`r3d.decal` fehlt dort).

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
- **Dicke:** `VERGE.deck` gibt erhöhten Straßen und Landeflächen Seiten und Unterseite, bei Abkürzungen das Feld `thick`. Mit `foot = Höhe`
  reichen die Seiten einer Abkürzung bis zu dieser Höhe bis zum Boden (Rutsche auf Strecke 6), sonst schaut man unter der Auffahrt durch.
- **Hügel vor einer Landezone:** Wer unten ankommt (`r.low`), fährt den Hügel hinauf statt hindurch (`lowGround` in `core/verge.lua`).

### Freie Wiese (`core/meadow.lua`, bisher nur Strecke 9)

- **Ohne unsichtbare Mauer:** Wer weiter als |x| = 1,20 von der Fahrbahn rollt, fährt frei über die ganze Wiese bis zur Hecke. Auf der Fahrbahn
  ändert sich nichts. Aufgehalten wird man nur von Dingen, die man sieht: Hecke, Häuser, Baumstämme, Heckenlabyrinth, Seiten der Schanze, Tribüne.
  Büsche und Schilder bremsen einmal kurz, der Teich führt zum Platsch. Das Gras bremst wie überall neben der Bahn.
- **Abkürzen zählt nicht:** Die Strecke darf seit dem Verlassen der Straße höchstens um den gefahrenen Weg plus rund 100 m (`BONUS` = 33 Segmente)
  gewachsen sein. Ist es mehr, bleiben Platz und Runde stehen (`r.strayZ`), ein Hinweis erscheint, und wer so auf die Straße fährt, wird
  dorthin zurückgesetzt, wo er sie verlassen hat. Wer zur ehrlichen Stelle zurückfährt, darf einfach weiter. Gegner verlassen die Bahn nicht.
- **Technik:** Gerechnet wird in Weltkoordinaten (`r.field`). `r.z` und `r.x` gehören zum nächstgelegenen Segment und springen beim Queren des
  Gartens, das Kart nicht. Wer Fortschritt braucht, nimmt `r.strayZ or r.z`. `ROUTES.segFor` liefert auf der Wiese ein flaches Segment ohne Turbo, Rampe oder Pfütze.
  Das Gleiten an Wänden (`ROUTES.slide`) teilt sie sich mit der Burgküche. Ins WLAN geht der Zustand über die Bits `field` und `stray` in `PHYS.airReport`.
- **Andere Strecke freigeben:** nach `VERGE.build` `G.MEADOW.build(segs, spec)` aufrufen. Wände, die nicht aus gemeldeten Kästen bestehen, gehören in
  `spec.lines`, auf Strecke 9 macht das `K9.openMeadow`. Wer dort Schanze, Tribüne, Hütte oder Labyrinth umbaut, muss sie dort mit ändern.

## Treffer und Hindernisse

- Nach einem Treffer ist das Kart während des Drehers und danach 0,3 Sekunden unverwundbar (`SAFE_AFTER_HIT`).
- **Drehen bei Treffern: Aus, 1/3, 1/2, Voll** (`core/spin.lua`, KV `spin`, ab Werk 1/2) in den Optionen und in der Pause unter
  Einstellungen. Anteil der vollen Drehzeit für alles, was ein Kart dreht: Items, Hindernisse, Pfützen, Fallen, Rammen mit Stern und
  Motorplatzer am Start. Bei Aus fährt man sofort weiter. Der Tempoverlust durch den Treffer selbst und die Dauer der Unverwundbarkeit
  bleiben in jeder Stufe gleich. Gilt auch für Computergegner und ab dem nächsten Rennstart. Im WLAN zählt die Wahl des Hosts.
- **Pfützen, Schlaglöcher und Wassernäpfe** (`PUDDLE` in `core/physics.lua`), auf allen Strecken und auch für Computerfahrer:
  Jede dreht ein Kart höchstens einmal, erst ganz draußen (`inPuddle`, `inBowl`) kann sie es wieder erwischen. Unter 30 % der
  Höchstgeschwindigkeit gibt es keinen Dreher, das Kart holpert durch und verliert 15 % Tempo. Es zählt das Tempo beim Hineinfahren.
- **Wurfgeschosse** (Wollknäuel, Schneeball, Fußball, Wasserball; `core/physics.lua`): Das Wollknäuel fliegt gut doppelt so schnell
  wie das Höchsttempo der Klasse. Auf Nebenstrecken bekommen Geschosse denselben Streckenfaktor (`seg.zMul`) wie die Karts
  (`throwRate`), sonst hängen die Karts sie dort ab. Neue Geschosse ebenso bewegen.
- **Wegschießen** (`core/shoot_off.lua`): Dieselben vier Geschosse fegen Fallen und Hindernisse von der Bahn und fliegen weiter.
  Fallen der Mitfahrer sind dann weg, Hindernisse der Strecke kommen nach 20 s wieder, sobald kein Kart in der Nähe ist; was im Takt
  fällt, beim nächsten Wurf. Steht beim Werfen dicht voraus etwas im Weg, hält das Geschoss erst darauf zu (`S.guide`). Es bleiben:
  Pfützen, Schlaglöcher, Wassernäpfe, Eisplatten, Maulwurfshügel und Schläuche sowie fest Aufgehängtes (`STAYS`). Neues in `G.dynObs`,
  `G.traps` und `G.vacuums` lässt sich von selbst wegschießen; wer `ob` selbst zeichnet, beachtet `ob.away`. Im WLAN entscheidet das
  Gerät des Werfers (`LKM|ITEM`, Art `weg_...`), seit PROTO 44.
- **Reichweiten auf Nebenwegen**: Hupe und andere Druckwellen, Lasso, Rempeln, Fallen (Auslösung und Ablageabstand) und die Monsterwelle nehmen
  ihre Reichweite mit demselben Faktor mal (`PHYS.roadRate`), reichen also überall gleich viele Meter weit.
- **HINDERNISSE: WENIG, NORMAL, VIEL** (`core/obstacles.lua`) in den Optionen und in der Pause unter Einstellungen. Gilt ab dem
  nächsten Rennstart. Wenig lässt jedes zweite Hindernis weg, Viel stellt weitere dazu. Im WLAN zählt die Wahl des Hosts.

- **Zeichen gut und schlecht** (`render/signs.lua`, ab Werk an) in den Optionen und in der Pause unter Einstellungen. Nur Anzeige, jedes
  Gerät für sich. Gut = runder Ring in Türkis (Item-Boxen, Geschenke, Gold-Leckerlis, Werkzeug). Schlecht = Zackenkranz in Orange, aus
  der Nähe mit schwebendem Ausrufezeichen über den nächsten drei Gefahren (Fallen, Hindernisse). Haken = halb und halb (Eis und Pommes im
  Freibad). Die Köderbox zeigt ihre Zacken erst aus nächster Nähe. Ohne Zeichen: Pfützen, Schlaglöcher, Wassernäpfe, Geschosse. Turbofelder
  sind auf allen Strecken türkis-weiß, auf 3D-Strecken wechselt ihre Farbe beim Umschalten mit dem nächsten Rennstart. Hindernisse aus
  `G.dynObs`, `G.traps` und `G.vacuums` bekommen das Zeichen von selbst, Eigenes einer Strecke steht in `OWN`. Das Tab5 kennt `r3d.decal`
  nicht und zeigt auf 3D-Strecken nur die schwebenden Zeichen. Bilder: `sprites/info/zeichen_*.png`.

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
- Panne: Das Kart rollt an den Rand und kann nicht gerammt werden. Der Fahrer steigt aus, jeder Druck aufs Gas (Touch: Pedal, Tab5: Leertaste, mit Lagesensor auch Schütteln) ist ein Hammerschlag. Nach acht Schlägen tritt er gegen das Kart und fährt mit kleinem Turbo weiter. Ohne Drücken hämmert er langsam von allein. Zu zweit auf einem Handy zählt für den Touch-Spieler jeder Tipp aufs Bild, weil das Pedal im halben Bild klein ist (`onPedal`).
- Alle tragen es mit Fassung, nur die Ente schimpft (`CALM` und `RANT`).
- Bilder: 3D-Karts nehmen das Modell des Fahrers mit Beinen und Hammer (`kart3d_repair.lua`), gemalte Karts drei Bilder je Fahrer aus `sprites/fix` (Tab5: `sprites/fix_s`), gebaut von `tools/build_repair_sprites.py`. Geladen wird erst, wenn ein Kart klappert.

## Abheben

- **Steigung:** wirkt auf allen Strecken nur leicht. Bergauf bleiben am steilen Hang rund 95 % des Höchsttempos, bergab kommen
  höchstens 3 % dazu (`PHYS.slopeCap`, `PHYS.slopeDrag` in `core/physics.lua`). Die Computergegner rechnen mit denselben Werten.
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
  diesen Fahrer gespeichert (Schlüssel `gar1` bis `gar14`). Computergegner benutzen dieselbe Garage.
- Vorschläge stehen in `data/drivers.lua`: `defKart`, `defCol`, dazu `altKart`, `altCol`, solange das Fahrzeug noch gesperrt ist.
- **Zweite Skins** behalten Kopf, Fell und Gesicht des ersten, nur Kleidung und Zubehör wechseln. Gebaut werden sie mit
  `tools/build_costume_skins.py` aus den Originalen und den Kleidungsteilen in `tools/costume_parts/`.
- **Kostüme** stehen je Fahrer in `skins` (`data/drivers.lua`). Überall gilt dieselbe Angabe: `false` = Original, sonst die
  Nummer in dieser Liste, `G.skinSuffix` macht daraus die Nachsilbe der Bilder und Modelle (`_skin`, `_skin2`, `_skin3`). Bedingungen
  stehen in `SKIN_RULES` (`core/progress.lua`), gespeichert wird in drei Bitmasken (`prg_sk`, `prg_sk2`, `prg_sk3`). Im WLAN hat `look`
  zwei Bit für das Kostüm, mehr als drei Kostüme je Fahrer passen nicht hinein.
- **Zwölf Kostüme vom 29.12.2026:** Meisterdetektivin (Lola), Meisterdetektiv (Snuggles), Bademeister und Falscher Fuchs
  (Entenküken), Don Lachs (Oranger Kater), Disco-Dobby, Hawaiiurlaub (Herr Pinguin), Rockstar (Frau Pinguin), Zauberschülerin
  (Girl), Ritter Kochtopf (Boy), Nachtschicht (Krachkauz), Spielleiterin (Frau Einhorn). Die Teile stehen in
  `render/kart3d_costumes.lua`, die Stoffe malt `tools/figure_art/costume_art.py` auf das Original (Kopf und Fell bleiben), die
  gemalten Fahrerbilder sind Aufnahmen des Modells in Größe und Lage der alten Bilder.
- **Podium und Katzbalgerei** zeigen ein Kostüm nur, wenn es in `stage` (`data/drivers.lua`) steht, sonst das Original
  (`G.stageId`). Bisher hat das nur Formel 1: `build_podium.py ferret_skin` und `build_fight_sprites.py ferret_skin`.
- **Bildplätze:** Im Rennen ist je Fahrer nur das getragene Kostüm geladen. Drehende Räder, Jubelpfoten und Blinzeln lädt
  `ANIM.prepare` nur für gemalte Karts, 3D-Karts machen das selbst (rund 25 Plätze weniger). Deshalb kommt es nach
  `K3D.prepareRace` und noch einmal, wenn jemand die Karts mitten im Rennen umschaltet.
- **Krachkauz** (Eule, Fahrer 12): Informatiker mit Bandshirt, hört Metal, weiß alles besser, trägt keine Brille. Zieht oft
  Zauberbuch oder Gewitter. Er hebt immer den ganzen Flügel mit vier Federn, nie eine einzelne Feder.
- **Frau Einhorn** (Fahrer 13): Kinderpädagogin, schlau, spielt Gesellschaftsspiele und zockt, mit Krachkauz verheiratet. Zieht oft
  Zauberbuch oder Bausteine. Fahren beide mit, hat er im Rennen höchstens einmal eine Idee, und sie hat das letzte Wort
  (`core/couple.lua`, neue Gespräche in `CP.TALKS`). Die Zeilen stehen klein links am Rand unter den Meldungen, damit die Strecke
  frei bleibt, im geteilten Bild entfallen sie. Fährt einer
  mit, kommt der andere als Computergegner dazu, wenn noch ein Platz frei ist (`CP.join`).
- **Frettchen** (Fahrer 14, bis PROTO 25 Fahrer 13): groß, schlank und zu allen lieb, hat über Wasserturbinen und Simulation
  promoviert und liebt Autorennen. Laborkittel mit Mixing Plane auf dem Rücken, Turbinenlaufrad in der Pfote, Schal in Wasserblau, der immer im
  Gegenwind weht. Zieht oft Sog oder Flausch. Kostüm **Formel 1** (3 Siege oder 1 Aufgabe im Katzen-GP): Helm mit offenem Visier, das in 3D
  im Turbo zuklappt (`PART.visor`, `o.visor`, 1 = zu). Auf gemalten Karts bleibt es offen. Kopf- und Rumpfmaße weichen ab, siehe `SHAPES`
  in `tools/figure_art/figures.py`.
- Die Reihenfolge in `data/drivers.lua` ist zugleich die der Fahrerwahl und die Nummer in Spielstand und Netz. Rückt ein Fahrer
  dazwischen, zieht `GARAGE.renumber` (`core/garage.lua`) die alten Einträge einmalig um (Merker `drvorder`), und `MP.PROTO` steigt.
- **Falsches Küken** (Fuchs, 8 Hupen-Treffer oder 7 Aufgaben) macht sich über das Entenküken lustig, **Dino-Baby** (Baby,
  10 Stunt-Tricks oder 8 Leckerlis) steckt noch in der Eierschale.
- Diese Figuren sind Zeichnungen aus `tools/figure_art/figures.py`. `bake_figures.py` legt sie auf die 3D-Modelle,
  `build_podium.py` macht Podiumbilder und Köpfe. Die gemalten Fahrerbilder `drv_*` sind Aufnahmen der 3D-Modelle in den neun
  Ansichten, im Maßstab von Mr. Snuggles. Danach `build_kart_anim.py` (Pfoten), `build_fight_sprites.py`,
  `build_repair_sprites.py` (beide nehmen Fahrernamen an) und `gen_raw_sprites.py`.
- Ein weiterer Fahrer braucht Einträge in `data/drivers.lua` (Werte und Sprüche), `core/fun.lua` (Ruf), `core/wear.lua` (Panne),
  `core/mods.lua` (`AI_FIT`), `core/physics.lua` (Lieblingsitem), `render/ui.lua` (Kurzname), `party/fight_moves.lua` und, wenn er
  dort etwas sagen soll, in den Sprüchen der Strecken 8 bis 13. Neue Wurfdinge brauchen eine Größe in
  `party/fight_art.lua`, das Podium einen Platz in `crowdSlots` (`render/ui.lua`). Die Fahrerwahl rechnet ihr Raster selbst aus.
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
  Gespeichert wird je Fahrer unter `mod1` bis `mod14`. Computergegner fahren mit den Teilen aus der Garage, sonst mit `AI_FIT`.
- Im WLAN reisen die Teile in der Zahl `look` mit (`core/outfit.lua`, ab Faktor 256), darüber ab `TUNE_AT` Licht und Aufkleber. Mit dem
  Lack zusammen (`OUTFIT.pack`, Faktor 20) bleibt sie unter 2^31: Lua rechnet hier mit 32 Bit. Kommt etwas dazu, nachrechnen.
- **Unterbodenlicht und Aufkleber** (`core/tune.lua`, App 106): reine Optik, kostet keine Punkte und ist sofort frei. Sieben Farben und
  Zoomies (läuft durch den Regenbogen), sechs Aufklebersätze für alle und zwei eigene je Figur. Gewählt wird auf der Seite Mods und im
  Raum, gespeichert je Fahrer unter `tune1` bis `tune14`. Computergegner fahren mit der Wahl aus der Garage, sonst mit `AI_FIT`.
- Ein neuer Motorklang braucht Platz in `kMaxEngBanks` (`LolaGameAudio.h` und `LelaHostAudio.cpp`), also neue Firmware und App.

## Startplätze

- Einzelrennen und erstes Cup-Rennen: ausgelost (`PHYS.drawGrid`).
- Danach startet im Cup jeder auf dem Platz, auf dem er zuletzt ins Ziel kam.
- Im WLAN lost der Host einmal und schickt die Aufstellung mit dem Startpaket.
- Zwei versetzte Reihen, 170 zwischen zwei Plätzen (`GRID_STEP`); Karts rempeln erst unter 95.
- **Computergegner am Start** (Daniel, 30.12.2026: „intelligent aggressiv“; `core/ai.lua`): Sie zocken an der Ampel mit
  (`AI.launch`, bei Normal rund 30 % Raketenstart, 6 % Motorplatzer) und suchen 8 s lang Lücken (`findGap`), statt alle auf
  dieselbe Spur zu ziehen. Drängler lassen weniger Luft.
- **Rempler:** Das leichtere Kart wird weiter zur Seite geschoben, wer auffährt, verliert Tempo. Drehen kann nur ein Kart mit Stern.
- **Wer dreht wen?** (Daniel, 02.01.2027: „sichtbarer machen“) Ein Kart mit Stern leuchtet golden und trägt einen Stern über dem Kopf
  (`FX.drawStarMark`, beim eigenen Kart ohne Stern). Nach jedem Treffer durch einen anderen Fahrer steht 2,4 s oben im Bild, wer es womit
  war (roter Rand), oder wen man selbst erwischt hat (grüner Rand), auch in jedem Fenster des geteilten Bilds (`FUN.drawWho`).
  Die kleinen Zeilen links nennen nur noch Treffer zwischen anderen. Wer gerammt wird, hört den Dreh-Ton.
  Neues Item, das andere dreht: an `absorbOrSpin` als letzten Wert den Item-Namen geben, sonst fehlt das Symbol.

## Startampel

- Rot bei 0,8 s, Gelb bei 1,8 s, Grün bei 2,8 s, dann leuchtet Grün noch 0,8 s mit „Los!“ (`PHYS.updateCountdown`).
- Überall dieselbe Ampel (`RACEHUD.lamps`): im ganzen Bild, in jedem Feld des geteilten Bilds und auf dem Handy als Lenkrad.
- **Zocken** (Daniel, 30.12.2026; `PHYS.startGrade`): Der erste Druck ab Rot zählt, Gas am Controller genauso wie die Item-Taste.
  Bei Rot platzt der Motor: Er zieht 0,9 s nicht, egal wie „Drehen bei Treffern“ steht. Bei Gelb gibt es Turbo, je schneller
  gedrückt, desto länger: von 2,4 s bis 0,45 s (ab 0,8 s nach Gelb). Bis 0,45 s nach Gelb zählt es als Raketenstart für die Aufgaben.
- Solange die Ampel dunkel ist, zählt nichts, auch nicht, wenn man die Taste von da an gedrückt hält.
- Im geteilten Bild steht der Hinweis dazu auf dem Namensschild (`render/split_who.lua`).

## Strecken-Info vor dem Start (`core/track_info.lua`, `render/track_info.lua`)

Eine Tafel erklärt vor dem Rennen, was es auf der Strecke gibt: zwei bis vier Karten (Bild, Zeichen, Name, ein Satz) und je eine Zeile für „Ab der Mitte“ und „Letzte Runde“. Texte und Zeichen stehen in `data/track_info.lua`, Bilder in `sprites/info/` (288 x 150, für das Tab5 dieselben in `klein/`, 200 x 104).

- **Allein:** Beim ersten Mal auf einer Strecke wartet die Tafel auf einen Druck. Danach kommt nur der Kameraflug, „Was gibt's hier?“ (Y oder Tippen) holt sie zurück. Gemerkt wird das je Gerät (`tinfo_seen`).
- **Mehrere:** Kennt ein Gerät die Strecke nicht, sehen alle eine große Tafel. Los geht es, wenn alle „Bereit“ gedrückt haben, der Gastgeber ein zweites Mal drückt oder nach 20 Sekunden.
- **Pfotenparty:** Die Karten stehen auf der Seite vor dem Rennen, neben den Minispiel-Toren. Keine eigene Tafel.
- **Pause > „Strecken-Info“** zeigt sie jederzeit. **Optionen > Rennen und Regeln > „Strecken-Info“**: Nur neue (ab Werk), Immer, Aus (`tinfo`).
- **Tab5:** Die Tafel liegt auf dem Streckenbild statt über dem Kameraflug.
- **WLAN:** `LKM|TINFO|Rennen|Platz|will|bereit` zum Gastgeber, `LKM|TINFO|Rennen|an|Bereit-Maske|Rest` an alle.

## Abkürzungen (`core/routes.lua`)

Eine Abkürzung ist eine echte zweite Straße mit eigenem Verlauf. Die Position `r.z` zählt weiter auf der
Hauptstrecke, damit Runden, Plätze und Items unverändert gelten. Auf der kürzeren Straße wächst sie schneller.

| Schild | Schwierigkeit | Beispiel |
|---|---|---|
| 1 Pfote, grün | leicht, wenig Gewinn | Kasse 3, Gartenhütte (offen ab der Mitte des Rennens) |
| 2 Pfoten, gelb | erst etwas tun | Heckenlabyrinth: Miau rufen. Fischtheke: ein Item als Pfand abgeben |
| 3 Pfoten, violett | Fahrkönnen, viel Gewinn | Seerosen: von Blatt zu Blatt hüpfen. Regalbrett: ohne Geländer |

- **Anleitungstafel** (`ROUTES.guide`): sagt vor der Abzweigung und auf der Route, was zu tun ist, immer mit der
  Taste der gerade benutzten Steuerung. Geschlossene Wege zeigen „GERADE ZU“, eine rot-weiße Schranke und keinen Pfeil. Kein Weg darf ohne sichtbare Schranke zu sein.
- **Schilder** (`ROUTES.pushGates`, Wunsch von Daniel): Rot heißt gesperrt (rot-weiße Schranke, rundes Einfahrt-verboten-Schild), Blau heißt,
  es lässt sich öffnen (blau-weiße Schranke, rundes Schild mit Katze für Miau, Kiste für Item, Bogenpfeil für Drift). Das Schild steht
  über dem Einfahrtsbogen und an der Schranke. Neue Wege bekommen es von selbst über `task` oder `shutter`. Auf den Strecken 1 bis 4
  malt es `tracks/classic_life.lua`. Auf dem Tab5 passen nur 96 Modelle, deshalb stehen die Bäume in `render/models3d.lua` zuletzt.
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
- Tafel, Pfeil am Bildrand, Bogen, Farbstreifen und Kurventafeln sind auf allen Strecken gleich (Wunsch von Daniel). Neue Strecken
  benutzen sie unverändert, Änderungen daran nur nach Rücksprache.
- **Offenes Tor ist offen für alle**: Steht ein Tor sichtbar offen (`doorT` > 0,45), weil gerade jemand hindurch ist, fährt man ohne eigene Aufgabe mit durch.
- Fallen und Geschosse (`G.traps`, `G.yarns`) liegen auf dem Belag (`K3GROUND.at` in `render/models3d.lua`), nicht auf der tieferen Streckenlinie `seg.wy`.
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
| 13 Burg Schnurrstein | Hühnerhof: Miau rufen | Geheimgang: ein Item als Wegezoll (ab Runde 2) | Mutprobe: vom Biketrail über Straße und Bach springen |
| 14 Schnurrtempel | Katzenklappe: Miau rufen | Opfergabe: ein Item abgeben | Pendelsteg: schmal, durch drei schwingende Fischgräten |
| 15 Freibad Wasserscheu | Raupentunnel: mit Schwung ins Maul hüpfen | Schwarzes Loch: dunkle, kurvige Röhrenrutsche | Kamikatze: steile, schmale Rutsche ohne Rand |
| 16 Miaukyo | Durch den Laden: mit Schwung zwischen die Regale | Regenrinne: eine Haarnadel innen abkürzen, ohne Geländer | Dächersprung: aus dem Parkhaus über die Dächer, wer zu langsam ist, fällt auf die Markise |
| 1 bis 4 (2D) | Turbo-Gasse: schmale Randspur mit zwei Pfeilen | Drift-Tor: öffnet nur, wenn der Drift funkelt | – |

### Schwierigkeit messen

- Jeder Weg wird mit einem simulierten Fahrer geprüft, der erst nach 0,2 Sekunden reagiert und unsauber lenkt.
  Richtwerte auf „Flott“: 1 Pfote klappt fast immer, 2 Pfoten etwa in jedem zweiten Versuch oder öfter,
  3 Pfoten mit Übung, auf „Turbo“ auch einmal nicht.
- **Lenkhilfe** (`lead`): Nur mit eingeschalteter Lenkhilfe lenkt auf schmalen Wegen die Straße einen Teil der Kurve selbst
  (Standard 0,55, je Weg einstellbar). Ab Werk ist sie aus, neue Wege müssen also ohne sie zu schaffen sein.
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
  Abfahrt und erster Kreis in der Lore, die steht wie das Kart darin (`ANIM.yaw`) und bleibt bis zur Kante, auch über das Schatzgleis; Sprung über den
  Lava-Abhang, dabei stürzt die Lore in die Tiefe (wer die Landebahn verfehlt, landet in der Lava und startet kurz davor neu); zweiter Kreis hinauf zum
  Krater, oben hinaus und im Gleitflug bis zum Katzenklo. Beide Sprünge sind feste Flugbahnen (`flight()`). Lagune, Sandbank und Sandburg entfallen in dieser Runde. Im Berg zweigt das Schatzgleis ab.
- Burg Schnurrstein (`tracks/track13_*.lua`): Runde 1 führt über eine Umleitung durch die Ruine und den Biketrail. Sobald der Führende
  auf dem Weinberg ist, schließt die Umleitung (`REBUILD_AT`). Die Burg wächst auf jedem Gerät erst aus der Staubwolke, wenn der
  eigene Spieler auf sie zufährt (`RAISE_AT`). Danach geht es durch Rittersaal, Küche und Schatzturm. Am Schluss Belagerung: Drei Katapulte
  werfen Kohlköpfe und Wolle, Takt nach der Rennzeit. Auf dem Wehrgang schießt man zurück: Drei Platten lösen je eine Schleuder aus,
  jede gehört zu einem Katapult. Es wirft dann 52 Sekunden lang nichts, das gilt für alle Fahrer. Zwischen den Platten passiert nichts,
  Computergegner schießen nicht.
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
- **Materialien, Schmutz, Rücklichter** (`render/kart3d_look.lua`, `LuaRenderer3DGpuKartLook.h`): nur mit „Zeichnen mit: Grafikeinheit“ und „Effekte: Alles“, sonst und in Garage und Raum bleibt die bisherige Farbe mit Umrisslinie. Schalter unter Bild, „Strecke und Figuren“: „Echte Materialien“ (KV `k3mat`, ab Werk an) und „Schmutz am Kart“ (KV `k3dirt`, ab Werk an).
  - Jede Fläche bekommt ihr Material nach ihrer Farbe (Tabelle `OF`): Lack, Chrom, Stahl, Gummi, Kunststoff, Leder, Holz, Pappe, Glas, Lampe. **Neue Farbe an einem Kart, die kein Lack ist, dort eintragen.** Die Lackfarbe des Karts geht immer vor. Umrisslinien fallen weg, Fahrer bleiben unverändert.
  - Schmutz hängt nur am Untergrund (`GROUNDS` in `ground_cover.lua`, wie stark er haftet in `STICK`): trocken Staub in der Farbe des Bodens, nass Matsch. Regen spült Staub ab, Durchfahren von Wasser und ein Sturz hinein alles. Beim Rennstart sind alle sauber. Reine Anzeige, jedes Gerät rechnet für sich, PROTO bleibt.
  - Rücklichter sitzen je Kart in `TAILS`, neue Karts brauchen dort einen Eintrag. Sie leuchten bei Dunkelheit schwach und beim Bremsen hell: am eigenen Kart nach der Taste, bei den anderen, wenn das Tempo stark fällt.
  - Kein zusätzlicher Durchgang: ein eigener Shader für die Kart-Teile, das Spiegelbild ist das des Klarlacks mit drei verwaschenen Stufen. Materialnummer 126 im Zwischenbild heißt „leuchtet selbst“ (`gfxLit`, `gfxAtmo`).
- **Aufkleber und Unterbodenlicht** (`render/kart3d_tuning.lua`): Flanken, Haube und Kennzeichen sind ein Netz, das mit Strahlen auf die
  Karosserie gelegt wird, zusammen mit den Leuchtröhren ein einziges Teil. Ein neues Kart braucht einen Eintrag in `SPOT`. Die Bilder baut
  `tools/build_kart_stickers.py`, eine neue Figur braucht dort zwei Einträge in `CH` und zwei Namen in `TUNE.OWN`.
  - Der Schein auf der Straße ist je Kart eine Lampe mit Öffnung -1 (`gfxLit`), kein eigener Durchgang. Er ersetzt den Kartschatten und
    braucht „Grafikeinheit“ und „Lichter“, dann leuchtet er auch unter gemalten Karts. Aufkleber und Röhren gibt es nur an 3D-Karts.
  - Ab der Entfernung für Standbilder fallen die Aufkleber weg. Zeichnet der Prozessor, hat nur das eigene Kart welche.
  - Mehr als 120 Teile je Fenster stellt der Prozessor auf (`pickKarts`). Darum neue Dinge am Kart möglichst in ein vorhandenes Teil bauen.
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
- Gezielt: `SHAPES.box("rock" | "log" | "carton" | "tower", ...)`, `SHAPES.pillar` (Holzstamm) und `SHAPES.curveSign` (Kurventafel mit Pfeilen, auf allen Strecken dieselbe; `foot = false` hängt sie an die Wand).
- Auf der Fahrbahn: `SHAPES.puddle` macht aus dem rechteckigen Feld eine unregelmäßige Pfütze mit durchsichtigem Wasser (freier Texturplatz, Art `puddle` in `liquids.lua`), einen Milchfleck oder einen Schneehaufen. Der Fleck deckt die rechteckige Trefferfläche ab. Turbo-Felder bleiben eckig.
- Trefferflächen und Randstreifen sind in beiden Fassungen gleich, `VERGE.watch` merkt sich die Maße des Kastens. `SHAPES.pillar` meldet nichts an, das muss die Strecke selbst tun.
- Feste Flächen auf Android bei „Voll“: höchstens rund 23200 (Strecke 12) von 26000, dazu 34000 für Bewegliches. Je Bild sind 64000 Dreiecke möglich (`MAX_TRIS`), sechs 3D-Karts samt Klarlack brauchen am Start bis zu 39000. Ist eine Liste voll, fehlen zuerst Teile der nahen Karts.

### Was nicht gezeichnet wird

- Bildrand: `outsideView` (LuaRenderer3D.cpp) prüft erst Zellen der Strecke, dann jede Fläche gegen den Sichtkegel, passend zur Breite des Bilds.
- Entfernung: Jede Fläche hat eine eigene Grenze, der Schalter „Sichtweite“ vervielfacht sie (1, 1,5 oder 2,2). Bei „Sehr weit“ verschwindet auf den Strecken nichts sichtbar, bei „Normal“ fehlen ferne Bäume und Rasen.
- Wände an Abkürzungen (`ROUTES.paint`, `wall`): ohne `thick` nur von innen zu sehen, mit `thick` ein Körper mit Oberseite, Außenwand und Stirnseiten (nicht auf dem Tab5).

### Zeichnen mit: Prozessor oder Grafikeinheit (`render/gpu.lua`, `src/gui/game/LuaRenderer3DGpu.cpp`)

Schalter „Zeichnen mit“ unter Optionen, Bild, nur in der Android-App (Übersetzungsschalter `R3D_GPU`), ab Werk „Grafikeinheit“ (auf den RG-Handhelds „Prozessor“, dort nie gemessen), KV `gpu`. Wer den Schalter selbst benutzt hat, behält seine Wahl. Beim ersten Start mit der neuen Vorgabe vergisst „Automatisch“ seine alten Werte (KV `gpudef`). Reine Anzeige: Fahrverhalten, WLAN und PROTO sind nicht berührt. Das Tab5 kennt den Schalter nicht.

Der Prozessor rechnet in beiden Fällen Spiel, Gegner und Ton. Die Lage der Dreiecke rechnet er nur noch auf dem Weg „Prozessor“ und für Wasser, Lava, Edelsteine und Bewegliches. Die feste Strecke, Karts und Fahrer liegen sonst auf der Grafikeinheit, der Prozessor sucht nur die sichtbaren Stücke heraus. Die Grafikeinheit (OpenGL ES 3) malt Strecke, Karts, Figuren, Rauch und Anzeigen und zeigt das Bild selbst an, auch am Fernseher und im geteilten Bild. Zurückgeholt wird es nur für Bildschirmfotos.

| Datei (`src/gui/game/`) | Was darin steht |
|---|---|
| `LuaRenderer3DGpu.cpp` | Ablauf je Fenster, Strecke, Himmel, Anzeigen auf dem Bildschirm |
| `LuaRenderer3DGpuCanvas.h` | alles Gemalte: Figuren, Rauch, Schrift, Lampen, Regen, Anzeigen |
| `LuaRenderer3DGpuLook.h` | Beläge, Wasser, Lava, Edelsteine, Eckenschatten, Tageslicht, Dunst, Spiegelung, Himmelskuppel |
| `LuaRenderer3DStatic.h`, `LuaRenderer3DGpuStatic.h`, `LuaRenderer3DGpuKart.h` | feste Strecke, Karts und Fahrer: Stücke auswählen und auf der Grafikeinheit umrechnen |
| `LuaRenderer3DGpuLight.h`, `LuaRenderer3DGpuParticles.h`, `…Fur.h`, `…Grass.h` | Licht, Partikel, Fell und Gras, siehe unten |

- Ablauf je Fenster: Schattenkarten; Strecke und Karts in ein Zwischenbild, dazu Glätte, Neigung und Texturplatz; Himmel; Wasser und Edelsteine; dann in einem Durchgang Eckenschatten, Licht und Dunst; Sterne, Fenster und Laternen; Spiegelung; Partikel und Figuren; Leuchten; Anzeigen. Sind Effekte, Wetter und Licht aus, entfällt das Zwischenbild.
- Effekte und Wetter sehen auf beiden Wegen gleich aus. **Wer eine Formel in `LuaRenderer3DFx.h` oder `LuaRenderer3DAtmo.h` ändert, ändert sie auch in `LuaRenderer3DGpuLook.h`.** Wasser ist mit der Grafikeinheit immer fein gerechnet.
- **Freigestellte 3D-Modelle** (`r3d.scene`) malt die Grafikeinheit, wenn darunter ein Rennbild liegt, also beim Mathespiel am Tor. Ohne Rennbild (Stechen, Katzenstrand, Hütchenspiel, Garage) bleibt es beim Prozessor. Jede Szene kommt in ein eigenes kleines Bild (`LuaRenderer3DGpuMeshes.h`, höchstens 12 je Bild, der Rest geht über den Prozessor). Am Mathe-Tor des S21 brachte das zu zweit 58 statt 29 Bilder.
- **Takt halten** (`render/gpu_light.lua`, `r3d.gpu_kick`): Nach einer ruhigen Strecke (Prozessor, Raum, Minispiel) lässt das S21 die Grafikeinheit bei niedrigem Takt, weil sie dort „nur“ zu 80 % beschäftigt ist, und das Bild stockt dauerhaft bei rund 45. Stockt es im Rennen, bekommt sie deshalb eine halbe Sekunde lang Arbeit, die man nicht sieht, und behält danach einen kleinen Rest davon (bis zu drei Versuche). Währenddessen zeigen Licht und Schatten auf „Automatisch“ alles. Erst wenn das nicht hilft, wird gespart.
- Der Prozessor springt von selbst ein bei Räumen und Minispielen, die das ganze Bild selbst aus 3D-Körpern aufbauen, und wenn die Grafikeinheit nicht bereit ist. `r3d.gpu()` liefert den Grund, leer heißt Grafikeinheit.
- Beim Umschalten beginnen „Effekte“ und „Wetter“ auf „Automatisch“ wieder mit der höchsten Stufe.
- **Feste Strecke**: Was `projectQuad` für feste Flächen entscheidet (abgewandt, zu weit weg, Nebel, Wind), steht noch einmal in `VS_STATIC`. **Beides zusammen ändern.** Krumme Flächen dicht vor der Kamera (Blätter) rechnet weiter der Prozessor, sonst liegen ihre Rückseiten quer im Bild.
- **Geteiltes Bild**: Jedes Fenster rechnet in Bildzielen seiner eigenen Größe (`s_windowed`) und kommt in einem Schritt mit Leuchten, Strahlen und Unschärfe ins ganze Bild (`lightPost`, `closeWindow`). Im großen Bildziel müsste die Grafikeinheit bei jedem Durchgang auch die andere Hälfte anfassen. Hinter Wasser und Edelsteinen werden nur die Zeilen kopiert, in denen sie stehen (`copyBelow`).
- **Wachsende Schrift**: Ändert sich die Größe laufend (Zahlen auf den Mathe-Toren), `KIT.title(..., waechst)` bzw. `pen.title(..., true)` nehmen. Die Grafikeinheit skaliert dann aus wenigen festen Größen. Sonst wird jede Größe neu gerechnet und hochgeladen, und das Bild stockt.
- **Punkte der Streckenkarte**: `gfx.dots(liste, radius, farbe)` malt viele runde Punkte auf einmal. Gibt es nur in der App, sonst nimmt das Spiel `gfx.round`.
- **Tempo**: Spiegelung und Eckenschatten werden halb so fein gesucht und dann scharf eingerechnet. Die Zeitmessung der Grafikeinheit (`GL_TIME_ELAPSED`) läuft nur im Messprogramm (`R3D_GPU_AB`): In der App hielt sie das S21 bei niedrigem Takt, das Freibad lief mit allem nur mit rund 42 statt 53 Bildern. Bildziele (Framebuffer) nie im laufenden Bild umbauen: Das An- und Abhängen der Tiefe samt Kopie des Bildes drückte den Strand von 60 auf 25 Bilder. Stattdessen tauschen zwei feste Bildziele (`otherPicture`).

### Partikel, Flauschfell, Gras und Palmen (`render/gpu_particles.lua`)

Nur mit „Zeichnen mit: Grafikeinheit“, reine Anzeige, PROTO bleibt gleich. Mit „Prozessor“ und auf dem Tab5 ist das Modul leer. Drei Schalter in den Bildoptionen: „Partikel“ (Aus, Einfach, Voll; KV `gpuparts`), „Flauschfell“ (Aus, An; KV `gpufur`, nur mit Karts in 3D), „Gras und Palmen“ (Aus, Einfach, Voll; KV `gpusway`).

- **Partikel** (`LuaRenderer3DGpuParticles.h`): Konfetti im Ziel, Federn, Fell oder Krümel bei Remplern und Drehern, Laub, Schnee, Sand und Staub hinter den Rädern, Tropfen in Pfützen und beim Sturz ins Wasser. Jedes Teilchen wird einmal abgeschickt, seinen Weg rechnet die Grafikeinheit. Was eine Figur verliert, steht in `COAT`. **Neue Figur dort eintragen.** Nach der Katzbalgerei segelt dasselbe herab (`party/fight_finale.lua`).
- **Was die Räder aufwirbeln** (`render/ground_cover.lua`) hängt nur vom Untergrund ab, nie von der Strecke. Jede Textur gehört zu einem Untergrund (`FILES`, `PRESETS`, Einzelfälle mit `G.PARTS.ground`), `r3d.ground_at` liefert den unter den Reifen und den Wasserspiegel darüber. Wie nass es ist, sagt `core/weather.lua`, drinnen ist es trocken. Neben der Bahn liegt immer mehr Loses als auf ihr. **Neue Bodentextur dort eintragen.**

  | Untergrund | trocken | nass |
  |---|---|---|
  | Gras, Laub, Erde | Staub, dazu Halme, Blätter oder Krümel | Matsch. Auf festem Boden ziehen die Reifen danach gut 2 s braune Spuren |
  | Sand | Staub und Körner | dunkle Klumpen, am Wassersaum immer |
  | Kies | Staub und Steinchen | Gischt |
  | Asphalt, Fliesen | nichts | feine Gischt |
  | Holz | kaum Staub | Gischt |
  | Stein, Metall | kaum Staub, beim Driften Funken | Gischt |
  | Schnee | Flocken und Pulver | ebenso |
  | Eis | beim Driften Splitter | ebenso |
  | Stoff, Wolken | Fusseln, Federn | ebenso |
  | seichtes Wasser | Fächer an beiden Rädern und Gischt, wäscht die Reifen sauber | ebenso |
  | Pfütze | Schwall beim Hineinfahren, im Winter Schnee, Milch bleibt weiß | ebenso |

- **Fell** (`LuaRenderer3DGpuFur.h`): dünne Schalen über den Teilen der Figur, die Farbe kommt Punkt für Punkt von der Fläche darunter, im Gesicht ist es kurz. Längen in `DRV.fur` (`render/kart3d_drivers.lua`). Kinder, Dobby und Kleidung bleiben glatt.
- **Gras** (`LuaRenderer3DGpuGrass.h`, `LuaRenderer3DGpuLife.h`) wächst von selbst auf jeder Textur, die in `render/surfaces.lua` „grass“ heißt, nicht auf Hecken und nicht unter Fahrbahn und Platten. Halmhöhe je Strecke in `BLADES`. Karts drücken es beiseite.
- **Bäume und Palmen**: Feste Modelle, deren Name in `LIMBER` steht, biegen sich im Wind. Gemalte Bäume stehen still.

### Beläge und Effekte (`render/surfaces.lua`, `src/gui/game/LuaRenderer3DFx.h`)

Schalter „Effekte“ in den Bildoptionen, nur auf Android und Linux und nur bei „3D-Details: Voll“ (dort auch bei „Automatisch“). Auf dem Tab5 bleiben leere Aufrufe. Fahrverhalten und WLAN sind davon nicht berührt, auch nasser Asphalt fährt sich wie trockener.

| Stufe | Was dazukommt |
|---|---|
| Aus | Bild wie bisher |
| Beläge | Asphalt, Gras, Sand, Holz, Fliesen, Schnee und Stoff mit gerechneter Körnung und Relief (Normal Mapping), durchsichtige Edelsteine im Vulkan |
| Beläge, Schatten | Ecken und Kontaktstellen werden dunkler (Umgebungsverdeckung aus dem Tiefenpuffer) |
| Alles | Nässe und Politur mit Spiegelungen, Klarlack auf 3D-Karts |

- „Automatisch“ (ab Werk) beginnt mit „Alles“ und geht eine Stufe zurück, wenn das Rennen zwei Sekunden lang unter 52 Bildern je Sekunde bleibt. Erst danach sinkt die Sichtweite. Gemerkt wird das für ein Bild und für das geteilte Bild getrennt (KV `fxau`, `fxas`). „Automatisch“ neu anwählen fängt wieder oben an.
- Bei „Gleichmäßig 30 Bilder“ (nächster Abschnitt) liegt die Grenze von „Automatisch“ bei 27 statt 52 Bildern je Sekunde, ebenso bei Wetter und Sichtweite (`G.slowDt` in `main.lua`).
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

### Licht, Schatten, Nebel und Leuchten (`render/gpu_light.lua`, `src/gui/game/LuaRenderer3DGpuLight.h`)

Nur wenn die Grafikeinheit zeichnet. Reine Anzeige: Fahren, Regeln und WLAN wissen nichts davon. Mit „Prozessor“ und auf dem Tab5 bleibt alles wie ohne diese Dateien. Jeder Effekt hat seinen eigenen Schalter (Optionen, Bild, „Licht und Wetter“, die Bewegungsunschärfe unter „Partikel und Bewegung“):

| Schalter | KV | Stufen | ab Werk |
| --- | --- | --- | --- |
| Leuchten | `gfxbloom` | Aus, Dezent, Kräftig, Automatisch | Automatisch (Dezent) |
| Schatten | `gfxshad` | Aus, Einfach, Weich, Automatisch | Automatisch (Weich) |
| Lichter | `gfxlight` | Aus, Wenige, Viele | Viele |
| Nebel und Strahlen | `gfxfog` | Aus, Nebel, Mit Strahlen, Automatisch | Automatisch (Mit Strahlen) |
| Hitzeflimmern | `gfxheat` | Aus, An | An |
| Bewegungsunschärfe | `gfxblur` | Aus, An | An |

- **Aussehen je Strecke** steht in `TRACKS` in `render/gpu_light.lua`: Stärke der Schatten, Bodennebel, Strahlen, bei Innenräumen die Höhe der Decke. Neue Strecken brauchen dort eine Zeile, sonst gilt `PLAIN`. Tageszeit und Wetter kommen aus `render/atmosphere.lua`. Mit `clear` (Strand) bleibt die Luft bei hoher Sonne klar, Nebel und Strahlen kommen erst abends, nachts und bei Regen.
- **Schatten**: zwei Schattenkarten aus Sicht der Sonne. Die große (Strecke) wird nur neu gezeichnet, wenn die Kamera 14 Einheiten weiter oder die Sonne gewandert ist, die kleine (Karts, Figuren) in jedem Bild. Gemalte Figuren werfen den Schatten ihres Bildes aus dem vorigen Bild.
- **Lichter**: höchstens 32 je Fenster. Lampen an der Strecke kommen wie bisher über `G.NIGHT` und `r3d.lamp`, der Turbo leuchtet zusätzlich auf den Boden.
- **Glut**: `r3d.gl_glow_tex(platz, glut)` lässt einen Texturplatz von selbst leuchten (Lava, Turbofelder). Sie steht als 1 − Alpha im Bild, daraus werden Leuchten und Hitzeflimmern.
- **Automatisch** ist eine eigene Stufe; was fest gewählt ist, bleibt immer so. Unter 54 Bildern je Sekunde fallen bei den Schaltern auf „Automatisch“ der Reihe nach weg: Strahlen, Leuchten, Nebel, weiche Schatten (`LIGHT.watchSpeed`, vor „Effekte“ und Wetter). Der Schalter zeigt dann, was übrig ist, etwa „Automatisch: Nebel“. Läuft das Rennen 6 Sekunden lang mit mindestens 57 Bildern, kommt ein Schritt zurück. Stockt es kurz danach wieder, verdoppelt sich diese Wartezeit bis zum nächsten Rennen. Wer einen Schalter ändert, probiert wieder alles aus.
- **Tempo**: Auf dem Handy kostet jeder eigene Durchgang rund 0,7 ms, egal wie klein das Bild ist. Lieber mehr in einem Durchgang rechnen als viele kleine. Beim Messen nie auf das fertige Bild warten, sonst taktet die Grafikeinheit herunter.

### Himmel, Tageszeit und Wetter (`core/weather.lua`, `render/atmosphere.lua`, `src/gui/game/LuaRenderer3DAtmo.h`)

- Gilt für die Strecken im Freien: 6 Ausflug, 8 Schnurrstüble (es schneit statt zu regnen), 9 Katzen-GP und 12 Strand. Liste: `W.TRACKS`.
  Strecken 1 bis 4 (gemaltes 2D), drinnen und die Traumwelt bleiben, wie sie sind.
- Vor dem Rennen wählbar direkt bei der Streckenwahl (auch im Raum, in der Party unter „Strecken“) und unter Optionen, Rennen und Regeln, „Tageszeit und Wetter“: Morgen, Mittag, Abendrot, Nacht; Klar, Wolkig, Regen, Sonnenfinsternis.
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
  `track13_deko.lua` (Schmuck am Trail), `track13_kit.lua` (Zeichenhilfen), `render/folk_castle.lua` (Figuren), `render/models3d_castle.lua` (Huhn, Kohl, Staub, Schleudern).
- Alles, was nur zur fertigen Burg gehört, steht zwischen `r3d.interior(true)` und `r3d.interior(false)`; in Runde 1 blendet
  `r3d.view_group(0)` es aus. Die Innenräume liegen 1000 Einheiten tiefer. An `trackCuts` springt die Strecke dorthin.
- **Ruine oder Burg gilt je Fahrer** (`S13.raised`, `S13.eye`): Im geteilten Bild kann einer schon in der Burg sein, während der andere noch
  durch die Ruine fährt. Vorher galt für alle, was Fahrer 1 sah: War der Zweite weit voraus, endete sein Weg an einer schwarzen Tür.
- Verlauf: Die Bahn holt auf der Ebene aus und führt dann schnurgerade auf die Burg zu. In dieser Blickrichtung stehen die
  Katapulte, dort sieht man den Wiederaufbau (`VIEW`), und jeder Wurf trifft auch die Mauer (`WALL` in `track13_leben.lua`, nur zum
  Ansehen). Zwischen Gerade und Burg keine Bäume, Zelte oder Palisaden setzen. Mehr als 512 Segmente fasst die Engine nicht.
- Verlauf nach der Burg: vom Wehrgang auf den Biketrail am Nordhang, Kehren mit Anliegern, Sprung über den Bach, am anderen Ufer
  zum Hasenbrünnele, über die Holzbrücke und den Weinberg wieder hinauf. Das gilt in jeder Runde. Die Umleitung in Runde 1 (Ruine)
  mündet kurz vor der letzten Kehre in den Trail, die Mutprobe zweigt dort ab und springt an einer schmaleren Stelle über denselben Bach.
- Bach: `B.bach(x)` ist seine Mitte, `B.bachW(x)` seine halbe Breite. Unter beiden Sprüngen wird er zum Weiher, dort reicht das Wasser bis an
  die Bahn. Vor den Absprüngen muss die Bahn rund 30 Einheiten gerade sein, sonst landet man ohne Lenken daneben.
- Zurückschießen: `BAT` in `track13_leben.lua` (Segment, Querlagen, Zeiten), `S13.shoot`, `L.step`, Zeichnen in `battery`. Platten und
  Schleudern sind ein Modell (`schleuder`), das nur in der Belagerung zu sehen ist. Ausfallende Würfe regelt `quiet` in `EVENTS.drop`.
  Spruch je Fahrer: Schlüssel `treff`.
- Schmuck (`track13_deko.lua`): Torbogen, Kurventafeln (`SHAPES.curveSign`), Fahnen und der Hasenbrunnen. Nur zum Ansehen, nichts davon berührt die Bahn.
- In der Küche zeigen Kurventafeln über dem Herd und vor den Regalen nach rechts zum Schatz (`signs()` in `track13_halle.lua`).
- Tempo: `WORLD_PER_Z` legt fest, wie viel Weg ein Schritt `z` ist, daraus folgt `G.SEG_LEN`. Mit 0,0073 fährt man auf der Burg so schnell wie
  auf den anderen Strecken (vorher anderthalbmal so schnell).
- Tore: Man fährt ohne Schnitt hinein und hinaus. Die Säle liegen weiter unter der Karte, aber solange ein Tor im Blick ist, zeichnet
  die Engine den Ort dahinter durch die Öffnung (`r3d.portal`, siehe unten). `S13.viewDoor` wählt das Tor, `pushDoor` gibt es weiter,
  `VD.map` rechnet Karts und Figuren von einem Ort in den anderen um. Kurz vor einem Tor kostet das Bild rund ein Viertel mehr.
  Die Bilder `sprites/tor_b13_*.png` braucht das Spiel nicht mehr. Fehlt `r3d.portal` (alte App), blendet es kurz ab.
- Schanzen auf dem Trail: `hump` hebt die Fahrbahn selbst an, `B.logRamp` legt nur die Stämme daneben. Ein Sprung trägt je nach Klasse 30 bis
  50 Einheiten weit (`seg.rampLift` = Absprungtempo), so lang muss es dahinter gerade bleiben.
- `FOLK.stage(name, x, y, z, h, { yaw, when, move, near })` stellt eine Figur ohne Bild auf: `when()` sagt, ob sie da ist,
  `move(f, now)` bewegt sie. Ohne 3D-Figuren (Tab5) stehen dort gemalte Gruppen.
- Texturierte Flächen nehmen nur die Helligkeit der Farbe an. Wer eine andere Farbe braucht, braucht eine eigene Textur.
- Feste Flächen: rund 24000 von 26000 auf Android, 5800 von 6800 auf dem Tab5 (mindestens 900 müssen dort für Bewegliches frei bleiben, sonst fehlen Figuren). Gerade Straßenstücke (`paintRoad`) und fast ebener Boden
  (`buildGround`) werden zusammengefasst. Auf dem Tab5 bleiben höchstens rund 3900 von 4200 Dreiecken je Bild (gemalte Karts).
- `KIT.solid = true`: Flächen mit Normale werden einseitig gezeichnet, die Rückseite kostet dann nichts. Nur für geschlossene Körper
  und Boden, nicht für Fahnen und Zäune. Verdrehte Vierecke teilt der Baukasten selbst in zwei Dreiecke.
- Mauern und Geländer: Das Spiel prüft keine 3D-Modelle, es kennt nur die Grenzen `seg.wallL` und `seg.wallR` (in halben Fahrbahnbreiten).
  `enclose` leitet sie aus dem Abstand der Mauern und Geländer minus halber Kartbreite ab. `seg.closed` heißt: Auch ein Hüpfer oder Sprung
  führt nicht hindurch. In Tunneln (`seg.tunnel` > 0) gilt das auf allen Strecken. Wege aus `ROUTES.add` dürfen unterwegs breiter
  werden, es zählt `hw` des Segments.
- Tab5: Auf der Ebene verkürzt `S13.pushMeshes` die Sichtweite (`set_dist_scale`), weil dort Burg, Graben und Wiese zugleich im Bild sind.
- `G.ROUTES.compact(segs, from, to)` (`core/routes.lua`) legt Werte, die viele Segmente gemeinsam haben, nur einmal ab und spart
  so Lua-Speicher. Erst aufrufen, wenn der Weg fertig ist, danach solche Felder nicht mehr auf `nil` setzen.
- Der Geheimgang endet in einem weiten Rechtsbogen quer durch die Küche (`KITCHEN_X`, `endLane`).
- **Freier Raum** (`seg.room`, `ROUTES.roomStep` in `core/routes.lua`): In der Burgküche fährt der eigene Fahrer frei über den ganzen Boden,
  die weiße Linie hält ihn nicht auf. Grenzen sind nur die Wände aus `SOLID` in `track13_halle.lua`; wer dort etwas umstellt, ändert beides.
  Computergegner bleiben auf ihrer Linie. In Ecken dreht sich das Kart von selbst heraus (`goal`), die Kamera rückt vor Wänden heran (`roomSight`).
- Wo die Hauptstrecke beim Ein- oder Ausfahren über einer Nebenbahn liegt, steht das Kart auf dem oberen Belag (`s.deck`, `ROUTES.eval`).
- Zäune der Burg: `borders` lässt das Geländer nur dort weg, wo wirklich eine andere Bahn daneben liegt (`noRailL`, `noRailR`), Grenze und Bild kommen aus denselben Werten. `paintRoad` setzt an jedes Zaunende einen Pfosten. Auf dem Tab5 sind jetzt 5897 von 5900 festen Flächen belegt.
- Miau-Tor am Hühnerhof: `rise` am Weg lässt die Klappe wie ein Fallgitter senkrecht in den Rahmen hochfahren. Ohne `rise` schwingt sie wie bisher nach vorn auf.
- Steilkurven: Die Erdwälle außen in den Kehren des Biketrails sind befahrbar, ohne Schub. `s.berm` ist die Höhe (0 bis 1, Vorzeichen = Seite), `S13.bermAt` das Profil, `G.bermAt` hebt die Karts in `G.evalTrack3D`.
- Aufgaben: Sieg, Mutprobe geschafft (`PROG.run.brook`), Geheimgang gefunden und Sieg (`PROG.run.secret`).

### Schnurrtempel (Strecke 14)

- Dateien: `data/track14_tempel_data.lua` (Anmeldung, Zonen, Sprüche), `tracks/track14_tempel.lua` (Ablauf), `track14_wege.lua` (Verlauf,
  Abkürzungen, Umleitungen), `track14_natur.lua` (Gelände, Wald), `track14_hoehle.lua` (Höhlen), `track14_bauten.lua` (Statue, Säulen, Brücken),
  `track14_leben.lua` (Fallen, Lichter, Figuren, Umbau), `render/models3d_tempel.lua`, `render/folk_tempel.lua`, Bilder aus `tools/build_tempel_art.py`.
- Der Code wird erst beim Start der Strecke geladen (`load()`) und beim Verlassen vergessen. Nach dem Bau gibt `dropPlans()` die Baupläne frei.
- Wald, Berge und Höhlen entstehen aus festen Regeln mit festem Startwert, damit im WLAN alle dieselbe Karte sehen. Der Verlauf ist von Hand gelegt.
- Umbau an der Rennzeit: Ab der Mitte liegt der Urwaldriese über der Schlucht (Umleitung `S14.riese`), in der letzten Runde steht Hochwasser am
  Dschungelufer (Umleitung `S14.wipfel`). Bei zwei Runden kommt beides in der zweiten. Umleitungen haben `detour = true`: Alle nehmen sie, der alte Weg bekommt die Schranke.
- Fallen treffen über `PHYS.trip`; das entscheidet nur das Gerät, dem das Kart gehört, im WLAN wird nichts gesendet.
- Vor den drei Sprüngen muss die Bahn rund 30 Einheiten gerade sein, dahinter lang und gerade.
- Farbiges Höhlenlicht: Lampenarten 5 bis 10 (türkis, blau, violett, rosa, grün, Feuer) in `LuaRenderer3DAtmo.h`, gemeldet im Haken `lights` der Strecke.
- Tab5: höchstens rund 5900 feste Flächen. Waldwände sind gemalt, Höhlen ohne Bild und nur mit Farbe (eine Fläche mit Bild zeigt ihre Farbe nicht),
  die Statue ist ab 130 Einheiten ein Bild (`S14.drawFar`, erzeugt mit `tools/build_statue_art.py`).

### Freibad Wasserscheu (Strecke 15)

- Dateien: `data/track15_freibad_data.lua` (Anmeldung, Zonen, Sprüche), `tracks/track15_freibad.lua` (Verlauf, Abkürzungen, Ablauf),
  `track15_rand.lua` (Zäune und Grenzen aus einer Messung), `track15_natur.lua` (Gelände, Becken, Pflanzen), `track15_bauten.lua` (alles Gebaute),
  `track15_leben.lua` (Hindernisse, Ereignisse, Figuren), `render/models3d_freibad.lua`, `render/folk_freibad.lua`. Bahnen und Bauteile kommen aus
  `track14_wege.lua` und `track13_kit.lua`.
- Ablauf: Drehkreuz am Start (eine Spur ist zu), Fußbecken, Babybecken mit Wassereimer, Rutschenberg, Strömungskanal (in der Mitte schiebt es), Kiosk,
  Liegewiese, Volleyballfeld, Spielplatz, Wellenbad, Zehner mit Sprung ins Becken. In der Mitte des Rennens kommen Wellen, in der letzten Runde ist
  das Wellenbad leer: Dann fahren alle durch das Becken (Umleitung `S15.leer`).
- Verlauf: Die Punkte stehen im Streckenplan (1500 x 1130). `S15.P` zieht ihn an vier Stellen auseinander, daraus entstehen die Geraden, und alles
  Gebaute wandert mit. Auf der Bahn liegt immer nur eine Sache auf einmal (Kisten, Turbo, Hindernis, Eis), mit mindestens 6 Abschnitten Abstand,
  und in den engen Kurven liegt nichts. Vor der Einfahrt zum Raupentunnel bleiben 11 Abschnitte frei.
- Zielgerade: Eine Entenfamilie watschelt über den Zebrastreifen (`s15enten` in `track15_leben.lua`, Zeiten in `DUCKS`), am Rand macht sie Pause. Das letzte
  Küken ist eine Katze im Entenreif. Nur zum Ausweichen, ohne Regeln: Daniel wollte dort ausdrücklich kein Minispiel.
- Zehner: Wer durch den schwimmenden Ring (`LEBEN.ringLane`) eintaucht, bekommt Turbo, sonst bremst der Bauchplatscher.
- Salto: Absprung kurz vor der Kante oder im Flug drücken, nochmal drücken für den nächsten. Ein Salto dauert `PHYS.FLIP` = 0,62 s, der Flug je nach
  Tempo 2,3 bis 4 s. Sauber gelandet gibt jeder Salto mehr Turbo, auch neben dem Ring. Wer noch kopfüber eintaucht, macht einen Bauchplatscher.
  Die Strecke meldet sich mit `airTrick(pl, gedrückt, jetzt)` und `canFlip(r)`, `r.flipAt` ist der Beginn, gedreht wird in `render/kart3d.lua`.
  Im WLAN sehen ihn die anderen über das vorhandene Zeichen für Stunt-Tricks.
- Die Rampe vor dem Raupentunnel ist angehobene Fahrbahn (`W.kicker`, `solidKick` an der Abkürzung), das Kart rollt also wirklich hinauf. Auf den
  Strecken 8, 10 und 11 ist die Rampe ein schmaler Keil auf der Bahn: `ROUTES.rampLift` hebt dort jedes Kart an, das auf ihm fährt.
- Bewohner mit eigenen Bewegungen: schiebt Gläser vom Tisch, Karton, Schwanzjagd, Kratzbaum, Schmetterling, fünf Minuten, Pommesdieb, Pfote ins
  Wasser, Arschbombe (`render/folk_freibad.lua`, aufgestellt in `LEBEN.folk`).
- Musik: `audio/bgm_freibad.wav`, eigene Komposition aus `tools/build_freibad_bgm.py`, gespielt mit FluidSynth und der freien Klangsammlung
  FluidR3 GM (MIT-Lizenz, Frank Wen). Format wie die anderen Stücke: 22050 Hz, mono, 16 Bit, 32,5 s, ohne Naht.
- Eis und Pommes geben Turbo, locken aber Wespen an. Der Rasensprenger vertreibt sie. Bademeister Kralle pfeift, wer mit Turbo vorbeifährt, und wirft einen Rettungsring.
- Gras neben der Bahn bremst. `s.fenced` am Segment: Am Zaun ist auch in der Luft Schluss. `s.airLim` begrenzt, wie weit man über dem Rand fliegen darf.
- `aiLane(r, seg)` der Strecke nennt Computergegnern die Spur, auf der sie ausweichen.
- Aufgaben: sauber vom Zehner (`PROG.run.diveClean`), Kamikatze und Sieg (`PROG.run.kamikatze`), Sieg ohne Rettungsring (`PROG.run.ringHit`).
  Leckerlis ab Strecke 15 stehen in `prg_t2`, weil `prg_t1` voll ist.
- Tab5: rund 3800 von 5900 festen Flächen, Bäume und Schirme sind dort Bilder.

### Miaukyo (Strecke 16)

- Dateien: `data/track16_miaukyo_data.lua` (Anmeldung, Zonen, Sprüche), `tracks/track16_miaukyo.lua` (Verlauf, Abkürzungen, Ablauf),
  `track16_natur.lua` (Gelände, Berge, Kanal, Bäume), `track16_kit.lua` (Bauen in gedrehten Rahmen), `track16_bauwerk.lua` (Autobahn, Parkhaus,
  Tunnel, Tore, Teehaus, Laden, Geländer), `track16_stadt.lua` (Häuser, Kreuzung, Fernsehturm), `track16_leben.lua` (Hindernisse, Figuren, Catzilla),
  `render/models3d_miaukyo.lua`, `render/folk_miaukyo.lua`. Bahnen und Bauteile kommen aus `track14_wege.lua` und `track13_kit.lua`.
- Ablauf: große Kreuzung, Neongasse mit Sushi-Band, Parkhausspirale, Stadtautobahn, Tunnel, Katzentor-Allee, Teehaus, drei Haarnadeln, Kirschwald,
  unter der Autobahn hindurch, Flussbrücke, Ziel. Jedes Rennen startet im Abendrot, im Rennen wird es Nacht (`nightfall` in `core/weather.lua`).
- Catzilla (`LEBEN.shove`, `LEBEN.sleep`): ragt anfangs hinter der Skyline auf (`SKY`) und wirkt von weitem größer. In der Mitte hüpft er neben die
  Autobahn und wartet, bis ein Mitspieler kurz davor ist. Erst dann holt er aus, es regnet, und alle fahren auf der unteren Etage (Umleitung
  `S16.unten`). Das Stück fällt erst, wenn niemand mehr darauf fährt. In der letzten Runde hüpft er vor den Augen der Mitspieler an die Kreuzung und
  schläft ein, sein Schwanz hebt die Fahrbahn vor dem Ziel an (`LEBEN.lower`, im laufenden Rennen, danach `r3d.set_track_spline`). Beide Befehle
  merken sich nur den Wunsch (`Z.want`, `Z.wantBed`), ausgeführt wird er, wenn `seen(von, bis)` einen Menschen in der Nähe meldet.
- Oma Drift: taucht je Runde einmal am Pass hinter dem ersten Mitspieler auf, überholt ihn und bleibt bis zum Kirschwald knapp vor ihm. Sie richtet
  sich nach seinem Tempo, trifft niemanden und gibt Windschatten.
- Untere Etage: Die Umleitung bleibt auf Höhe der Autobahn, bis sie seitlich ganz frei liegt, und fällt erst dann ab. Sonst sinkt man durch die Straße.
- Trocken unter Dach: `s.dry` an einem Segment (Strecke oder Abkürzung) heißt, hier regnet es nicht und der Regen klingt gedämpft. Gilt für alle
  Strecken, in Röhren (`s.tunnel`) ist es ohnehin so.
- Abkürzungen: `slideOff = true` (Regenrinne) setzt beim Herausfallen zurück auf die Hauptstrecke darunter, ohne Platschen und ohne Zurücksetzen, nur
  langsamer. `leap.grace = n` (Dächersprung) lässt auch n Segmente zu kurze Sprünge gelten. Beides steht in `core/routes.lua`.
- Baumkronen und hängende Dinge brauchen Abstand zur Kamera: Kirschen 9,4 neben dem Fahrbahnrand, Laternen über der Gasse in 11,6 Höhe.
- Hindernisse: Schirmkatzen (alle 12 s, an der Ampel zu sehen), Sushi-Band (Lachs = Turbo, Wasabi bremst), zwei Lieferwagen (blinken 1,2 s vor dem
  Spurwechsel, Windschatten dahinter), Haarball hinter der Flussbrücke (erst nach der Mitte).
- `s.fenced` gilt auf der ganzen Strecke: Auch hüpfend kommt man nicht über den Zaun.
- Neonfarben: Eine Fläche mit Bild zeigt ihre Farbe nicht. `S16.neon(farbe)` wählt deshalb eines von vier leuchtenden Bildern.
- Aufgaben: Lachs und Sieg (`PROG.run.lachs`), Dächersprung (`PROG.run.dach`), Sieg ohne Schirmkatze (`PROG.run.schirmHit`). Damit ist `prg_m2` voll,
  die nächste Strecke braucht für ihre Aufgaben eine neue Zahl.
- Musik: `audio/bgm_miaukyo.wav`, eigene Komposition aus `tools/build_miaukyo_bgm.py`: City-Pop mit Miau-Chor, der in Eurobeat kippt.
  Bilder: `tools/build_miaukyo_bilder.py` (Texturen, Himmel) und `tools/build_miaukyo_sprites.py` (Tab5).
- Feste Flächen: Handy rund 45.000 von 60.000, Tab5 rund 4.700 von 5.900. Catzilla, Lieferwagen, Schirmkatzen und Bäume sind dort Bilder.

### Innenräume (`r3d.interior`, `r3d.view_group`)

Der Vulkan enthält eine ganze Höhle. Flächen, die zwischen `r3d.interior(true)` und `r3d.interior(false)` entstehen, gehören zum
Innenraum. Vor jedem Kamerabild wählt `VOLC.chooseView`: 0 = nur draußen, 1 = beides (an Tor und Krater), 2 = nur Höhle. So kostet
die Höhle draußen keine Rechenzeit und die Insel drinnen keine. Das Tab5 baut die Höhle gröber: weniger Kristalle,
keine Laterne, halbe Schienen. In der Spirale sind die Bahnstücke in sich verdreht: `track()` teilt den Belag dort in Streifen, sonst schneidet er
Schienen, Turbofeld und Reifenspuren an. Laternen an der Kurveninnenseite sind kniehoch, sonst verdecken sie das Kart. Strecke 12 hat dort rund 5830 feste Flächen von 6800 möglichen (`MAX_QUADS`, davon 900 für
Bewegliches), auf Android rund 23200 von 26000.

### Durchblick an einen anderen Ort (`r3d.portal`)

`r3d.portal(x, y, z, nx, nz, halfW, y0, y1, ox, oy, oz, dyaw, side, kartFar, splitY)` öffnet für genau ein Bild ein Tor. (x, y, z) ist
die Mitte der Schwelle, (nx, nz) die Fahrtrichtung, `halfW`, `y0` und `y1` die Öffnung. (ox, oy, oz) ist dieselbe Stelle am anderen Ort,
`dyaw` die Drehung dorthin, `side` der Ort, an dem man steht (0 draußen, 1 innen). `kartFar` gehört auf `true`, wenn das eigene Kart schon
drüben ist. Was tiefer als `splitY` liegt, gehört zum Innenraum. Die Engine zeichnet erst den anderen Ort mit umgerechneter Kamera, beschnitten
auf die Öffnung, dann den eigenen mit einem Loch an dieser Stelle. Karts und Figuren rechnet das Spiel selbst um.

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

## Geteiltes Bild: Tempo

- **Gleichmäßig 30 Bilder** (Optionen, Bild; KV `calm30`, ab Werk aus): Im geteilten Bild zeigt das Gerät jedes zweite Bild des Bildschirms, dafür in gleichen Abständen. Das ist ruhiger als ein Wechsel zwischen 30 und 60. Einzelrennen bleiben bei 60. Den Takt hält `FramePacer.java` (`game.frame_cap(n)`, 0 = frei). Die Zeile erscheint nur, wo es `game.frame_cap` gibt, also nicht auf dem Tab5.
- **Karts auf mehreren Kernen** (`placeKarts` in `LuaRenderer3D.cpp`): Jedes Teil eines Karts bekommt vorab seinen festen Platz in der Flächenliste, dadurch bleibt die Reihenfolge gleich. Auf dem Tab5 läuft weiter der alte Weg.
- **Weniger Kopien** (`LelaHostEngine.cpp`): Das fertige geteilte Bild wird mit dem Bildspeicher getauscht, nicht zurückkopiert. Das Bild für Bildschirmfotos entsteht nur auf Anfrage.
- Gemessen am S21 (Burg, zu zweit, 2048 x 922, Effekte Alles, Gerät warm, Testprogramm): vorher 34,6 ms je Bild, nachher 29,9 ms. Wärme drosselt die schnellen Kerne, deshalb nur bei gleich warmem Gerät vergleichen.
- **Wasser, Spiegelung, Sonne** (`LuaRenderer3D.cpp`, `LuaRenderer3DFx.h`, `LuaRenderer3DAtmo.h`, nicht im Tab5-Bau): Blendflecke der Sonne laufen über alle Kerne (`flareSpotsDraw`), klares Wasser und die Strahlen der Spiegelung werden in Gruppen gerechnet, ganz verdeckter Himmel wird ausgelassen. Das Bild bleibt gleich. Strahlen nicht über mehrere Bildpunkte teilen, das gibt Streifen auf dem Wasser.
- Gemessen am S21 (Freibad, zu zweit, 2048 x 922, Effekte Alles, Gerät warm, Testprogramm, sieben Stellen): im Mittel 38,2 auf 34,8 ms je Bild, Wellenbad 48 auf 41 ms.
- **3D-Karts**: Ein Kart wird je Bild nur einmal zusammengesetzt. `r3d.mesh_keep` merkt sich die Teile, `r3d.mesh_again` stellt sie im nächsten Fenster an die neue Lage (`place` in `render/kart3d.lua`). Braucht ein Fenster die feine Fassung, nehmen die anderen sie mit. **Kommt ein neuer Wert hinzu, von dem die Haltung abhängt, gehört er in die Liste `AGAIN`**, sonst zeigt das zweite Fenster die alte Haltung. Die Lagen rechnet in der App die Engine (`r3d.pose_on`, `pose_mul`, `pose_frame`, `mesh_at`), auf dem Tab5 weiter `kart3d_kit.lua`. Beides gleich halten.

## Spaß zu mehreren (`core/fun.lua`)

- **Miau**: Jeder Fahrer hat seinen eigenen Ruf; KI-Fahrer in der Nähe antworten manchmal.
- **Treffer mit Namen** stehen links unter der Anzeige. Wer dich erwischt hat, trägt einen roten
  Pfeil, bis du ihn zurück erwischst.
- **Zuschauen und Anfeuern** im WLAN, solange andere noch fahren.
- **Bildplätze**: Es gibt 512. Vor Siegerehrung und Katzbalgerei gibt `G.freeRaceSprites` (`core/state.lua`) Strecke und Gegner frei.
- **Ehrentitel** nach dem Rennen, höchstens drei, Menschen gehen vor.
- **Revanche oder Zufallsstrecke**: Im WLAN stimmen alle ab. Es geht los, sobald alle gewählt haben,
  spätestens 8 Sekunden nach der Stimme des Hosts. Bei Gleichstand gewinnt der Zufall.

## Menüs und Anzeigen

- **Startbild** (`render/menu.lua`): Grand Prix, Einzelrennen, Mehrspieler, Garage, Aufgaben, Optionen und Beenden
  (fragt nach, erst der zweite Druck beendet). Danach Fahrer, Kart und Strecke. "Garage" zeigt nur Fahrer und Kart und führt zurück zum Start.
  Die Figuren stehen hier fast viermal so groß wie in ihren Bildern. Deshalb lädt das Startbild eigene, vierfach große Bilder
  aus `sprites/big/` (gleicher Name, nur von vorn; `GARAGE.look` mit `big`, gebaut mit `tools/big_sprites`). Ein neuer Fahrer,
  ein Kostüm, ein Kart oder ein Mod braucht dort auch sein Bild. Das Tab5 nimmt weiter die kleinen und braucht den Ordner nicht.
- **Streckenwahl** (`render/track_picker.lua`): Strecken oder Cups mit Bild. Tempo, Gegner und Runden stehen daneben.
  Dieselbe Seite öffnet der Gastgeber im letzten Schritt des Raums (`render/flow_game.lua`). `render/lobby.lua` ist nur noch die Raumsuche.
- **Einstellungen** (`core/settings.lua`): alle Seiten von Optionen und Pause an einer Stelle. Oben stehen Bild, Ton, Steuerung, Rennen
  und Regeln. Bild hat die Unterseiten Schärfe und Tempo, Strecke und Figuren, Licht und Wetter, Partikel und Bewegung, Geteiltes Bild.
  Passt alles auf eine Tafel (Tab5), stehen die Zeilen ohne Unterseiten da. Höchstens acht Zeilen, längere Seiten lassen sich schieben,
  „Zurück“ bleibt dabei stehen. Unter dem Titel steht, was die angewählte Zeile tut. Zurück führt auf die Zeile, von der man kam.
  Eine neue Einstellung trägt ihr eigenes Modul mit `G.SET.add(seite, { ... })` ein, Beispiel im Kopf der Datei. Mit `needs = G.SET.NEEDS_GPU`
  ist sie beim Zeichnen mit dem Prozessor grau und fehlt, wo es die Grafikeinheit nicht gibt.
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
- **Ablauf:** siehe "Raum: ein Bildschirm nach dem anderen". `party/setup.lua` zeigt nur noch den Einstieg (starten, beitreten, üben)
  und die Unterseiten "Weitere Einstellungen" (Tore, Eröffnung, Pausenspiele, Erklärungen, Fernseher) und "Strecken".
- **Seiten** (`party/page.lua`): Knöpfe werden einmal beschrieben und gehen dann mit Finger und Steuerkreuz gleich.
- **Auswahlrahmen** (`KIT.ring`): Jeder Controller hat seinen eigenen in seiner Spielerfarbe. Zwei auf einem Feld liegen ineinander,
  ab drei teilen sie sich den Rahmen. Wo nur einer entscheidet (Gastgeber, Sieger), ist nur seiner zu sehen. Gelb heißt: eingestellt.
- **Allein spielen** heißt: Party starten und im letzten Schritt die freien Plätze mit Computern füllen.
- **Strecken** (`party/track_sets.lua`): Bild je Strecke, antippen erlaubt oder sperrt sie. "3D-Strecken" (Vorgabe, ohne die
  Strecken 1 bis 4) und "Alle" sind Abkürzungen, jede Änderung daran wird zur eigenen Auswahl.
- **Teams** (`party/teams.lua`): Jeder gegen jeden, immer Paare oder 2 bis 5 Teams, höchstens eins weniger als Karts. Jeder wechselt
  sein Team mit links/rechts und bestätigt mit A. Der Gastgeber wählt mit "hoch" die Spielart und lost mit Y aus. Wer offen
  bleibt, wird zugelost, Computer füllen auf.
- **Wahl vor dem Rennen:** Der Sieger wählt aus allen zu Beginn erlaubten Strecken; schon gefahrene sind gesperrt, bis keine mehr
  übrig ist. Danach wählt er getrennt davon die verrückte Regel oder "Ohne Sonderregel".
  Danach wird der Letzte gefragt: "Veto einlegen?", Ja oder Nein. Nur er kann antworten; rührt er sich 40 Sekunden nicht, gilt Nein.
  Ein Ja trifft nur die Strecke, die Regel bleibt, und geht einmal je Party. Ein Nein verbraucht das Veto nicht.
- **Minispiele üben** (`party/guide.lua`): "Ausprobieren" spielt sofort allein. "Zusammen üben" (Y) öffnet einen Raum nur mit "Figur"
  und "Spiel" (`PARTY.tryRoom`); dort steigen Controller und andere Geräte ein wie zur Party. Der Gastgeber sucht das Spiel aus, nach
  jeder Runde geht es dorthin zurück, Punkte gibt es keine. Torspiele laufen dabei nebeneinander, jeder in seinem Kasten
  (`S.solo`). Intern ist das eine Party mit null Rennen (`PARTY.trying()`).
- **Weitere Controller am selben Gerät:** Ihr Torspiel zeichnet `party/gates.lua` direkt aus dem Spiel des Sitzes (`shownAt`), nicht
  aus den Netzmeldungen (15-mal je Sekunde, das sah man als Verzögerung). In der Party rechnet `core/duo.lua` die Sitze vor dem
  Gastgeber, damit ihr Druck im selben Bild zählt.
- **Jubel nach der Katzbalgerei** (`party/fight_finale.lua`): "K.o.!", die Sieger hüpfen in die Mitte und jubeln, die anderen klatschen
  vorn im Publikum (nur die Ente schimpft), dann wird es dunkel und die Tabelle erscheint. Reine Anzeige auf jedem Gerät. Ein
  Minispiel bekommt so ein Ende mit `outro` (Sekunden bis zur Tabelle); es zeichnet nach `st.done` selbst weiter.
- **Rückstoß des Kükens** (`party/fight_moves.lua`): Schießt es in der Luft, fliegt es weiter zurück und höher als am Boden
  (`air` statt `recoil`). Computergegner schießen dort nur, wenn sie danach noch auf dem Boden landen.
- **Tasten** (`TOUCH.keys` in `party/touch.lua`): Wer mit Controller oder Tastatur spielt, sieht in jedem Minispiel, welche Taste
  was tut; in der Katzbalgerei je Spieler mit den Angriffen seiner Figur.
- **Mathrunner** (`party/game_mathe.lua`, 3D-Bild `party/mathe_view.lua`, am Tor): Sechs Paare Rechentore, für alle dieselben. Knopf
  halten heißt rennen. Am Ende versperrt ein Kater den Weg, bis er satt ist. Scheitern kann man nicht, zu wenig kostet nur Zeit: Mit
  dem bestmöglichen Weg dauert es 0,5 s, mit fast nichts knapp 6 s. Die Leckerlis füllen seine Bauchanzeige sofort, was fehlt, ist
  Trockenfutter und dauert. Das 3D-Bild kommt, wenn "Karts" in den Optionen auf 3D steht, sonst (und auf dem Tab5) ist die Bahn gemalt.
- **Der Boden ist Lava** (`party/game_lava.lua`, in der Pause): Von Möbel zu Möbel springen. Was wackelt, geht unter. Die äußeren
  Möbel bleiben weg, die vier letzten tauchen immer wieder auf, wackeln aber immer kürzer vorher. Drei Leben.
- **Stechen ums Leckerli** (`party/duel.lua`, Bild `party/duel_view.lua`, für jedes gemeinsame Minispiel bei Gleichstand): Unter einer
  Servierglocke kommen in zufälligen Abständen 2 bis 5 Dinge, die Katzen nicht mögen, erst dann ein Leckerli. Wer bei etwas Falschem
  drückt, scheidet aus (die Pause danach zählt noch zum Ding davor). Haben alle beim gleichen Ding falsch gedrückt, wird wiederholt;
  bleibt einer übrig, gewinnt er. Beim Leckerli gewinnt der Schnellste, im WLAN gemessen auf dem eigenen Gerät. Name, Ton und Rahmen sind
  bei allen Dingen gleich, damit nur das Ding selbst die Antwort verrät.
- **Katzenstrand** (`party/game_strand.lua`, Bild `party/strand_view.lua`, in der Pause, bis 6 Spieler): Minesweeper auf dem größten
  Katzenklo, jeder auf seiner eigenen Bahn (7 x 14 Felder, jeder ein anderes, aber alle ähnlich schwer). Laufen geht nur über offene Felder, auf ein neues
  kommt man nur mit Hüpfen, auch schräg. Mine getroffen: angeekelt 5 Reihen zurück, der Sand deckt dort alles wieder zu. Wer zuerst
  drüben ist, gewinnt. Nach 150 s zählen der Reihe nach: weiteste Reihe, weniger Minen, zuerst dort, sonst das Stechen ums
  Leckerli. Die 80 geprüften Felder (`party/strand_fields.lua`) starten alle gleich: nur Reihe 1 offen, danach gehen höchstens 12 Felder und 4 Reihen auf einmal auf. Ohne 3D Ansicht von oben.
  Neben der Bahn (`party/strand_deco.lua`) rollt die dicke Schiedsrichterkatze mit, pfeift bei jeder Mine und zeigt die rote Karte; bei
  schmalen Bildern sitzt sie hinter dem Ziel. Gemalte Figuren bekommen ab Schattenstärke 0,5 (`r3d.mesh`) Licht und Schatten.
- **Wo ist die Maus?** (`party/game_huetchen.lua`, Bild `party/huetchen_view.lua`, in der Pause): Hütchenspiel mit vier Kartons, die orange
  Katze mischt, fünf Runden mit immer mehr Tricks. Danach stehen X, Y, A und B von links nach rechts vor den Kartons, ein Druck wählt
  sofort und geheim; per Touch tippt man den Karton an. Bis die 5 s um sind, darf man beliebig oft wechseln, es zählen der letzte Karton
  und die Zeit dieses Wechsels. Wer richtig liegt, bekommt nach Tempo 4, 3, 2, 1 Punkte, bei Gleichstand an der
  Spitze folgt das Stechen ums Leckerli. Das Mischtempo folgt der Stärke der Computergegner. Der ganze Mischplan entsteht aus dem
  Startwert, im WLAN läuft nur die Uhr mit. `letters = true` heißt: Es zählt der Buchstabe auf der Taste, nicht die eigene Belegung.
- **Reihenfolge der Pausenspiele** (`BREAKS` in `party/session.lua`): läuft über mehrere Partys weiter (gespeichert als `party_break`),
  sonst kämen in kurzen Partys immer nur die ersten beiden dran.
- **Schrottkart** (`party/schrott.lua`, verrückte Regel): In diesem Rennen gilt der Verschleiß, auch wenn er in den Optionen aus ist.
- **Party-Ende** (`party/honors.lua`): eine Ehrung je Spieler aus den Zahlen der Party, danach das Siegertreppchen.

## Lobby und Splitscreen-Anzeige

### Raum: ein Bildschirm nach dem anderen

Gilt gleich für Pfotenparty, Rennen und Grand Prix. Den Ablauf steuert `core/flow.lua` (`MP.lobbyStep`), jeder Bildschirm meldet
sich dort mit `FLOW.screen` an.

1. **Figur** (`render/flow_figure.lua`): alle Figuren, jeder Spieler hat einen Cursor in seiner Farbe. A nimmt die Figur, jede gibt
   es nur einmal. Nur hier kommen Spieler dazu: Taste an einem freien Controller drücken oder am eigenen Gerät beitreten. Y öffnet
   die Eingabewahl (andere freie Eingabe, Controller benennen, aussteigen) oder ein Tipp auf den eigenen Platz.
   Tippt der Gastgeber auf jemand anderen, kann er ihn entfernen.
2. **Aussehen** und 3. **Mods** (`render/lobby_seats.lua`): ein Bereich je Spieler mit drehendem Kart.
4. **Teams**, nur in der Pfotenparty.
5. **Spiel** (`render/flow_game.lua`): Nur der Gastgeber stellt ein, darunter läuft die Erklärung. "Freie Plätze" sagt, ob und mit
   wie vielen Computern aufgefüllt wird (`MP.bots`). Die anderen Geräte sehen die Erklärung groß.

- **Weiter** geht es von selbst, sobald alle mit A bestätigt haben; B hält das auf. Drückt der bereite Gastgeber noch einmal A, fragt
  die Leiste nach und geht danach auch ohne die anderen weiter. Allein wartet "Figur" auf ein zweites A.
- **Zurück** führt den ganzen Raum: B beim Gastgeber oder ein Tipp auf den Reiter. Nach einer Party oder einem Rennen beginnt der Raum bei "Figur".
- **Controller weg:** Es gibt eine Meldung, der Platz bleibt. Drückt jemand an einem freien Controller eine Taste, springt dieser ein.
- **Aussteigen** kann jeder, auch der erste Spieler eines Geräts. Dann rückt dort der nächste nach und behält Figur, Name und Kart
  (`G.moveUp` in `core/duo.lua`, `core/profiles.lua`); spielt dort sonst niemand, verlässt das Gerät den Raum.
- **Entfernen** (`core/kick.lua`) kann nur der Gastgeber: bei der Figurenwahl, in einer laufenden Party nur zwischen den Spielen über
  Optionen > „Spieler entfernen“. Dort übernimmt der Computer mit Figur und Punkten. Es wird einmal nachgefragt, wer entfernt wurde,
  kann fünf Sekunden lang nicht wieder beitreten.
- **Tastatur und Controllerseite** (`NAMEPAD`) bedienen alle Spieler des Geräts, nicht nur der erste.

### Splitscreen, Fernseher und Ton

- **Splitscreen** (`render/split_hud.lua`): Rang, Runde, Item-Symbol, Tempo, Driftladung und Abstand je Fenster, eine gemeinsame
  Karte für alle. Der Abstand gilt zum Vordermann, beim Führenden zum Verfolger. Hinweise stehen am Himmel oder unter dem Kart
  (`HUD.hints`), nie auf der Straße davor.
- **Gleich große Felder** (`HUD.layout`): Ab drei Spielern liegen gleich große Felder in zwei Reihen, damit alle gleich viel sehen
  (3 und 4: zwei je Reihe, 5 und 6: drei, 7 und 8: vier). Bei 3, 5 und 7 zeigt das freie Feld Rangliste und Karte. Zurzeit
  fahren höchstens sechs mit.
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

- UDP, Pakete `LKM|…`. `MP.PROTO` = 43: Nur gleiche Stände spielen zusammen, ältere werden mit
  einem Hinweis abgewiesen. Bei Änderungen am Paketformat oder am Verlauf einer Strecke erhöhen.
- `ITEM` mit der Art `schleuder`: Schuss vom Wehrgang der Burg, z = Rennzeit des Einschlags, Ziel = Nummer der Platte. Wird zweimal gesendet.
- `EMO|slot|duo|nummer`: Gespräch von Krachkauz und Frau Einhorn, der Host sucht es aus.
- `WEAR|slot|abschnitt|zustand %|schläge|x Kart|x Fahrer`: Verschleiß und Reparatur, jedes Gerät meldet seine eigenen Karts. Der Schalter des Hosts steht in Feld 15 von `START`. Feld 16 ist das Wetter (`core/weather.lua`): Startwert mal 100, Tageszeit mal 10, Wetter. Feld 17 ist „Drehen bei Treffern“ (1 Aus bis 4 Voll).
- Über einen Treffer entscheidet immer das Gerät, dem das getroffene Kart gehört; KI-Karts gehören dem Host.
