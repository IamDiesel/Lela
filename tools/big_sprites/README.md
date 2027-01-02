# Große Bilder fürs Startbild (`sprites/big/`)

Die Figuren stehen nur auf dem Startbild so groß, dass die kleinen Bilder (112 x 96) verschwimmen. Dafür gibt es dieselben
Bilder in vierfacher Größe: gleicher Name, gleicher Ausschnitt, nur die Ansicht von vorn. Das Tab5 braucht den Ordner nicht.

Die Skripte sind die Arbeitsfassung vom 01.01.2027. Sie rechnen mit festen Ordnern unter `/root/w`:
`orig/` und `src/` (Projektordner), `art/` (Originalblätter), `big/` (Ergebnis), `model/` (RealESRGAN_x4plus_anime_6B.pth).

1. `figs.py`, `svgs.py`: Figuren aus dem 3D-Modell und aus SVG groß zeichnen, als weitere Blätter in `art/`
2. `reg1.py`, `reg2.py` (mit `reg.py`): sucht je kleinem Bild die Stelle im Originalblatt, Ergebnis `reg1.json`, `reg2.json`
3. `fuse.py` (mit `sr.py`): setzt das große Bild zusammen, was im Blatt fehlt, wird hochgerechnet
4. `fix.py`, `mods.py`: gezeichnete Teile (Lenkrad, Kronen, Maske) und Fahrzeugmods
5. `pack.py`: schreibt `sprites/big/`

Neuer Fahrer, neues Kostüm, Kart oder Mod: Das große Bild von vorn gehört dazu, sonst fehlt das Teil auf dem Startbild.
