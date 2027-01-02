# Lola-Kart 3D – Gamedesign: Grundsätze, Ablauf, Checklisten

Stand 28.12.2026. **Vor jeder neuen Karte, Figur, Kart- oder Item-Idee lesen.**
Wie das Spiel funktioniert, steht in `LOLA_KART_SPIELREGELN.de.md`. Hier steht, wie etwas Neues entsteht.

Herkunft: **[D]** Vorgabe von Daniel, **[C]** Arbeitsregel von Claude, die Daniel ändern kann.
Pfade ohne Ordner davor liegen in `sd_games_examples/lola_kart/`.

## 1. Grundsätze

**Ton und Stil**

- [D] Immer witzig und liebevoll, und natürlich Katzen.
- [D] Karten sind belebt, nie leer oder eintönig.
- [D] Orte bekommen fiktive Namen. Ein echtes Vorbild ist erlaubt.
- [D] Neue 3D-Modelle bleiben so nah wie möglich am gezeichneten Original, vor allem bei Farben und Fellzeichnung.

**Fahren**

- [D] Die Grunddynamik (Lenken, Driften, Springen) bleibt immer gleich. Sonderregeln ändern nur das Drumherum:
  keine geringere Schwerkraft, keine rutschige Strecke als Partyregel.
- [D] „Wenn ich nicht treffe, dann treffe ich nicht“: kein Sog in Abkürzungen, die Einfahrt ist reine Geometrie.
- [D] Auf dem Gras darf man bleiben und wird nur langsamer. Zurückgesetzt wird nur bei Wasser, Abgrund oder wo es unten nicht weitergeht.
- [D] Steigungen wirken nur leicht auf das Tempo.
- [D] Was die Reifen aufwirbeln (Staub, Matsch, Gischt, Funken), entscheidet der Untergrund und ob er nass ist, nie die Karte. Gras ist auf jeder Karte
- [D] Die 3D-Karts sollen echt aussehen: Rücklichter, Lack, haftender Schmutz, Reifen aus Gummi, richtige Materialien (Daniel, 02.01.2027). Die Schmutzmenge passt so (Daniel, 02.01.2027). [C] Was haftet, entscheidet ebenfalls der Untergrund; Figuren bleiben dabei, wie sie sind.
  Gras. Neben der Bahn staubt es mehr als auf ihr.
- [D] Mitlenken gibt es nur als Option „Lenkhilfe“, ab Werk aus. Bei jedem Sprung muss eindeutig zu sehen sein, wo man hin muss (Landeziel, `render/landing.lua`).
- [D] Die Touch-Steuerung bleibt, wie sie ist. Mit Controller gibt man selbst Gas.
- [D] Kein Geist- und kein Zeitfahrmodus.
- [D] Umdrehen und Rückwärtsfahren gibt es als Option „Freies Fahren“, ab Werk aus. [C] Eine neue Karte muss sich damit auch von hinten befahren lassen.

**Einheitliche Bedienung**

- [D] Drift löst immer die Taste aus, die für Drift festgelegt ist, auch bei gehaltenem Gas. Hüpfen im Minispiel liegt auf einer Schultertaste.
- [D] Belegt wird nur, was wirklich gedrückt wurde: je Aufgabe zwei Tasten (oder leer), keine Taste doppelt.
- [D] Türen und Tore öffnet eine Triggertaste. [C] Es ist L2, dazu Y wie bisher; R2 bleibt Gas.
- [D] Touch ist eine eigene Eingabe wie ein Controller. Spieler lassen sich auch wieder entfernen.
- [D] **Gut funktionierende Mechaniken, Hinweise und Textpositionen werden für eine neue Karte nicht ohne Rücksprache geändert.**
  Menüs und allgemeine Hinweise sehen auf allen Karten gleich aus und verhalten sich gleich.
- [D] Ist ein Weg zu, muss man das sehen. Rot heißt gesperrt, Blau heißt: lässt sich öffnen.
- [D] Kein Streckenrand ohne Zaun, an dem man trotzdem hängen bleibt: Entweder darf man darüber hinausfahren, oder dort steht ein Zaun. Kein Zaun endet ohne Pfosten.
- [D] Bei Abkürzungen steht Rot **nur** für gesperrt. Schwierigkeit: 1 Pfote grün, 2 Pfoten gelb, 3 Pfoten violett.
- [D] Texte und Sprüche verdecken nie die Sicht auf die Strecke.
- [D] Jedes Item hat ein eigenes Symbol.
- [D] Gut und Schlecht auf der Strecke unterscheidet man an der Form: rund und Türkis = gut, Zacken und Orange = schlecht, halb und halb
  = hat einen Haken. Schlaglöcher und Pfützen bleiben ohne Zeichen. In den Einstellungen abschaltbar.

**Geräte**

- [D] Das Spiel muss auf dem Tab5 laufen. Starke Geräte dürfen besser aussehen, abgestuft über die Grafikoptionen.
- [C] Grafikstufen ändern nur das Aussehen. Fahrverhalten, Trefferflächen und WLAN sind überall gleich.

## 2. Ablauf von der Idee bis zur App

| Schritt | Ergebnis | Weiter, wenn |
|---|---|---|
| 1. Idee | Ein paar Sätze: Was ist der Witz? Was macht man dort? Was gibt es noch nicht? | Daniel findet die Richtung gut |
| 2. Entwurf | Bild oder Skizze, ausgefüllter Steckbrief (Abschnitt 3 bis 5) und die Liste „Weicht vom Gewohnten ab“ | **Daniel sagt Ja** |
| 3. Bau | Code und Bilder nach Checkliste | alle Punkte erledigt oder als offen benannt |
| 4. Prüfung | erst Simulator, dann Geräte (Abschnitt 7) | keine Fehler, Bildrate gemessen |
| 5. Probefahrt | Daniels Urteil | **Daniel ist zufrieden** |
| 6. Nachtrag | neue Regeln hier, Funktionsweise in den Spielregeln, bestätigte Punkte aus Abschnitt 8 streichen | |

- „Weicht vom Gewohnten ab“ steht in jedem Entwurf, auch wenn dort nur „nichts“ steht. Was erst beim Bau auffällt,
  wird vor dem Einbau gefragt.
- Kleine Entscheidungen trifft Claude selbst, nennt sie bei der Übergabe und trägt sie in Abschnitt 8 ein.
- Keine Commits ohne Daniels Ja.

## 3. Neue Karte

**Steckbrief für den Entwurf**

- Name, Ort, Witz in einem Satz
- Verlauf mit Zonen und einem Höhepunkt, den man von Weitem sieht
- Rundenzahl je Tempostufe (mindestens 2 [D]) und was in der Mitte und in der letzten Runde passiert
- Abkürzungen: Aufgabe, Pfoten, Gewinn, woran man sie ohne Vorwissen erkennt
- Wer dort lebt: Figuren, Tiere, bewegte Hindernisse
- Drinnen oder draußen, Tageszeit und Wetter, Musik
- Was auf dem Tab5 einfacher wird
- Weicht vom Gewohnten ab: …

**Gestaltung**

- [ ] [D] Rundenevents verwandeln die Strecke. [C] Reihenfolge immer: Ansage, sichtbares Zeichen, Wirkung.
- [ ] [D] Abkürzungen verlangen etwas und sind nach Fahrkönnen abgestuft. [C] 1 Pfote klappt fast immer, 2 Pfoten etwa in jedem zweiten Versuch oder
      öfter, 3 Pfoten mit Übung.
- [ ] Tafel, Bildschirmpfeil, Bogen, Farbstreifen, Schilder und Kurventafeln unverändert aus `core/routes.lua` und
      `SHAPES.curveSign`. Keine eigenen Varianten.
- [ ] Wo man nach einer Abkürzung oder in einem Raum abbiegen muss, hängen Kurventafeln.
- [ ] Vor einem Absprung rund 30 Einheiten gerade, dahinter eine lange gerade Landung.
- [ ] Einmündungen in Fahrtrichtung, danach bleibt das Kart zehn Segmente lang auf der Bahn.
- [ ] Jede neue Bodentextur ist in `render/ground_cover.lua` einem Untergrund zugeordnet. Keine eigenen Fahreffekte je Karte.
- [ ] Mauern sind dicht, auch beim Hüpfen. Kein Loch in Boden oder Wand.
- [ ] Der Höhepunkt bleibt frei sichtbar, nichts davorstellen.

**Einbau**

- [ ] `data/trackN_…_data.lua` (Anmeldung, Runden, Zonen, `previewCam`) und `tracks/trackN_….lua`, beide in `main.lua` laden
- [ ] Sprüche für **alle** Fahrer
- [ ] `ROUTE_HOLDERS` in `core/routes.lua`, wenn die Strecke Abkürzungen hat
- [ ] `G.roadTop`, sonst versinken oder schweben 3D-Karts
- [ ] Drei Leckerlis und drei Aufgaben in `core/progress.lua`, Cup in `data/config.lua` (`GP_CUPS`), Musik in `core/state.lua`
- [ ] Spur- und Rauchfarbe: `LOOK` in `render/drift_fx.lua`
- [ ] Draußen: `W.TRACKS` (`core/weather.lua`), `PANO` (`render/atmosphere.lua`), `tools/build_skylines.py`, Lichter bei `G.NIGHT`
- [ ] Auf dem Tab5 höchstens rund 5900 feste Flächen. Streckenbau dort testen, er hat eine Zeitgrenze.
- [ ] Höchstens 512 Segmente
- [ ] Abkürzungstabelle und Rundenevents in den Spielregeln ergänzen
- [ ] Strecken-Info: Eintrag in `data/track_info.lua` (zwei bis vier Karten, Mitte, letzte Runde), Bilder in `sprites/info/` und `klein/`

## 4. Neue Figur, neues Kostüm, neues Kart

**Steckbrief für den Entwurf**

- Name, Tier, Beruf oder Leidenschaft
- Persönlichkeit in drei Worten und ihr Humor
- Aussehen: Farben, Kleidung, ein Erkennungsstück
- Beziehungen: Wen mag, neckt oder kennt sie?
- **Tabus:** Was passt nicht zu ihr?
- Kart, Lieblingsitem, zwei Angriffe für die Katzbalgerei, Ruf, Verhalten bei einer Panne
- Freischaltung und Kostüme
- Weicht vom Gewohnten ab: …

**Was über die Figuren schon feststeht [D]**

| Figur | Festgelegt |
|---|---|
| Oranger Kater | der Bösewicht, guckt mit Witz böse |
| Entenküken | schimpft als Einzige bei einer Panne, alle anderen tragen es mit Fassung |
| Krachkauz | Informatiker, Metal, weiß alles besser, Bandshirt. Keine Brille, kein „Dr.“ im Namen |
| Frau Einhorn | Kinderpädagogin, klug, spielt und zockt gern, mit Krachkauz verheiratet, behält die Oberhand |
| Frettchen | heißt nur „Frettchen“. Groß, schlank, lieb zu allen, promoviert über Wasserturbinen und Simulation, mag Formel 1. Kein Doktorhut |
| Falsches Küken | der Fuchs macht sich über das Entenküken lustig |

Für die übrigen Figuren gibt es noch keinen bestätigten Steckbrief.

**Gestaltung**

- [ ] [D] Kostüme behalten Fell, Farbe und Gesicht der Figur, nur Kleidung und Zubehör wechseln.
- [ ] [D] Gemalt **und** in 3D liefern.
- [ ] Gesten auch klein und von der Seite ansehen. [D] Nie eine einzelne Feder hochstrecken, immer den ganzen Flügel.
- [ ] [D] Fahrzeugmods: höchstens vier Kennwerte, je Art fünf bis sechs Teile, realistische Vorbilder. Jeder Vorteil hat einen Nachteil.
- [ ] [C] Punktesumme jedes Karts und Teils ist 0.
- [ ] [D] Der Motorklang passt zu den Fahrwerten des Karts.

**Einbau einer Figur**

- [ ] Liste „Ein weiterer Fahrer braucht …“ in den Spielregeln, Abschnitt „Fahrer, Fahrzeuge, Skins“
- [ ] Neue Fahrer hinten anfügen. Rückt einer dazwischen, müssen Spielstände umgezogen werden (`GARAGE.renumber`).
- [ ] Neue Wurfdinge in `ARTS` (`party/game_kampf.lua`) **und** mit Größe in `party/fight_art.lua`
- [ ] Bildplätze prüfen, es gibt 512. Höchstens drei Kostüme je Fahrer.
- [ ] Steckbrief oben eintragen

**Einbau eines Karts**

- [ ] `KARTS` in `data/config.lua`, Drehzahl und Gänge in `core/physics.lua` (`BASE_RPM_MAP`, `KART_GEARS`)
- [ ] Radkästen und Höhen in `tools/build_kart_mods.py` (`WHEELS`, `MOUNT`) und `HUBS` in `tools/build_kart_anim.py`
- [ ] 3D-Modell in `render/kart3d_karts.lua` oder `kart3d_painted.lua`
- [ ] `render/kart3d_look.lua`: Rücklichter in `TAILS`, neue Farben, die kein Lack sind, in `OF`
- [ ] Eigener Motorklang: `kMaxEngBanks` in Firmware und App, beide neu bauen

## 5. Neues Item

**Steckbrief für den Entwurf**

- Name, Witz in einem Satz, Symbol
- Wirkung auf mich und auf andere, Dauer
- **Gegenmittel:** Wie weicht man aus?
- Wer bekommt es: vorn, Mitte oder hinten?
- Überall oder nur auf bestimmten Karten?
- Weicht vom Gewohnten ab: …

**Gestaltung**

- [ ] [C] Es gibt immer ein Gegenmittel, und man sieht oder hört das Item kommen.
- [ ] [C] Niemand verliert die Kontrolle länger als etwa zwei bis drei Sekunden.
- [ ] [C] Die Auswahl richtet sich nach dem Zeitabstand zum Führenden, nicht nach dem Platz. Ausnahme sind bisher die Strand-Items.
- [ ] [C] Symbol: eigene Form und eigene Hauptfarbe, im Vierer-Splitscreen auf einen Blick erkennbar.

**Einbau**

- [ ] Auswahl: `ITEM_TABLE` in `core/physics.lua` oder ein eigenes Modul (Vorbilder: `core/beach_items.lua`, `core/lasso.lua`)
- [ ] Einsatz durch Computergegner: `core/ai.lua`
- [ ] Name: `KIT.ITEMS` in `render/kit.lua`. Symbol: `tools/build_item_symbols.py`, danach `tools/gen_raw_sprites.py`
- [ ] Testmenü: `DEV_ITEM_IDS` und `DEV_ITEM_NAMES` in `core/progress.lua`, gleiche Reihenfolge
- [ ] Fallen: `TRAP_MESH` in `render/models3d.lua` und das gemalte Bild in `render/renderer3d.lua`
- [ ] Das Tab5 fasst nur 96 Modelle und ist seit der Schleuder der Burg (29.12.2026) ganz voll. Für ein neues Modell muss dort ein anderes weichen.
- [ ] WLAN: Über einen Treffer entscheidet das Gerät des Getroffenen.
- [ ] Item in den Spielregeln beschreiben

## 6. Interaktionen, Sprüche und Hinweise

**Wo was steht** (auf allen Karten gleich, Änderung nur nach Rücksprache [D])

| Anzeige | Platz |
|---|---|
| Anleitung für Abkürzungen | Tafel unter dem Funk-Banner, dazu der Pfeil am Bildrand (`ROUTES.guide`) |
| Treffer mit Namen | links unter der Anzeige |
| Gespräch von Krachkauz und Frau Einhorn | klein links unter den Meldungen, im geteilten Bild gar nicht |
| Rennstart | immer eine Ampel [D], nie eine Zahl: oben in der Mitte jedes Bilds, auch auf dem Handy als Lenkrad (`RACEHUD.lamps`) |
| Hinweise im geteilten Bild | am Himmel oder unter dem Kart, nie auf der Straße davor (`HUD.hints`) |
| Felder im geteilten Bild | alle gleich groß [D]; bei 3, 5 und 7 Spielern zeigt das freie Feld Rangliste und Karte |
| Item im geteilten Bild | nur oben rechts im Feld des Spielers, nie über dem Kart [D] |

- [D] Höchstens **ein** Wortwechsel von Krachkauz und Frau Einhorn je Rennen.
- [C] Für weitere Paare gilt dieselbe Grenze, zusammen höchstens einer je Rennen.
- [C] Sprüche sind kurz und necken, ohne jemanden herabzusetzen.
- [C] Tastennamen immer über `G.PADS.keyFor(aufgabe)`, nie fest hineinschreiben. Neue Minispiele nehmen eine der vier Aufgaben
  `jump`, `hit1`, `hit2`, `guard`, keine eigenen Tasten.
- [C] Nummern in `CP.TALKS` (`core/couple.lua`) nie neu vergeben, sie gehen ins Netz.
- Mehrspieler-Menüs folgen dem Ablauf „Raum: ein Bildschirm nach dem anderen“ in den Spielregeln [D].

## 7. Prüfung vor der Übergabe

- [ ] Simulator: ganzes Rennen in jeder Rundenzahl, 2D und 3D, geteiltes Bild, zwei Geräte
- [ ] Jede Abkürzung in **jeder Runde** anfahren, auch spät und unsauber. Geschlossene Wege müssen sichtbar zu sein.
- [ ] Schwierigkeit mit dem simulierten Fahrer messen (0,2 Sekunden Reaktion), nicht nur mit dem perfekten Autopiloten
- [ ] Screenshots in voller Größe ansehen: Löcher, Flackern, verdeckte Sicht
- [ ] Hinweise und Menüs mit einer älteren Karte vergleichen: gleicher Platz, gleiche Farbe, gleicher Text
- [ ] Bildrate auf RG, S21 und Tab5 messen
- [ ] `MP.PROTO` erhöhen, wenn sich Paketformat oder Streckenverlauf ändert
- [ ] Übergabe nennt, was am Gerät geprüft wurde, was nur im Simulator und was offen ist

## 8. Offen: von Daniel noch zu entscheiden oder zu bestätigen

**Fragen**

1. **Aufholhilfe:** Im Spiel gibt es kein Gummiband. Bei der Leckerli-Spur in der Party gefiel Daniel ein Ausgleich aber.
   Wo ist er erlaubt?

**Von Claude gewählt, noch nicht ausdrücklich bestätigt**

- Neue Fahrer (Krachkauz, Frau Einhorn, Frettchen) sind sofort frei, dazu ihre Lieblingsitems, Karts und Angriffe
- Freischaltung: Falsches Küken (8 Hupen-Treffer oder 7 Aufgaben), Dino-Baby (10 Stunt-Tricks oder 8 Leckerlis),
  Formel 1 (3 Siege oder 1 Aufgabe im Katzen-GP)
- Zwölf Kostüme (Entwurf am 29.12.2026 von Daniel freigegeben): Namen, Rückentexte und die Bedingungen in `SKIN_RULES`. Lola und
  Snuggles bekommen ihr Detektivkostüm gleichzeitig (9 Aufgaben oder 5 Leckerlis), weil sie ein Duo sind
- Seite „Belohnungen“: Kostüme stehen je Fahrer in einer Zeile (Punkte und das nächste fehlende), 27 einzelne passen nicht mehr
- Fährt Krachkauz oder Frau Einhorn mit, kommt der andere als Computergegner dazu
- Burg: Name, Pfotenstufen und Aufgaben der drei Wege, Abenteuer-Cup
- Freibad Wasserscheu: Name, Bademeister Kralle, Sprung-Jury, „Badeschluss“ in der letzten Runde, Pfotenstufen der drei Rutschen, drei Aufgaben
- Miaukyo: Name, Catzillas Auftritte, Sushi-Band, Oma Drift, Pfotenstufen der drei Abkürzungen, drei Aufgaben, Musik
- Schnurrstrand: Name, Musik, Strand-Items nur dort, Möwenschreck für alle frei
- Kaiserwanne für alle Fahrer frei
- Mods: Heck als vierte Art, drei Teile je Art sofort frei
- Verschleiß: 6 Sekunden Schonzeit, drei Werkzeugkisten je Runde, nach der ersten Panne hält das Kart länger
- Drehen bei Treffern (Stufen und Vorgabe 1/2 von Daniel): gilt auch für Pfützen, Motorplatzer und Computergegner, Tempoverlust und
  Schutzzeit bleiben in jeder Stufe gleich, im WLAN zählt der Host
- Karts sind ab Werk gemalt, 3D ist eine Option
- Landeziel: Zielscheibe und Pfeil in Türkis, auch bei eingeschalteter Lenkhilfe
- Der Name „Pfotenparty“
- Alle Regeln mit [C] in dieser Datei
