"""Bilder fuer die Panne im Rennen: jede Figur mit Hammer neben ihrem Kart, dazu die Werkzeugkiste.

Aufruf:  python tools/build_repair_sprites.py [figur ...] [--schau bild.jpg]
Ziel:    sprites/fix/<id>_<up|hit|kick>.png, halb so gross in sprites/fix_s/ (Tab5), und sprites/prop_toolbox.png
Alle Bilder einer Groesse haben denselben Ausschnitt, der Standpunkt liegt immer an derselben Stelle (render/repair.lua).
"""
import math
import sys
from multiprocessing import Pool
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_party_sprites import box, canvas, dot, poly     # noqa: E402
from fight_art import draw                                  # noqa: E402
from fight_art.body import LOOK, Body                       # noqa: E402
from fight_art.poses import P                               # noqa: E402

OUT = Path(__file__).resolve().parents[1] / "sd_games_examples" / "lola_kart" / "sprites"
SIZE, FOOT = 124, 6                                         # Ausschnitt in Einheiten, so viel davon unter den Fuessen
BIG, SMALL = 1.29, 0.645                                    # Bildpunkte je Einheit: 160 und 80 Punkte

# Haltung und wohin der Stiel zeigt (Grad, 0 = nach vorn, 90 = nach oben), None = Hammer ueber der Schulter
POSES = {
    "up": (P(hip=(-3, 25), lean=-10, fh=(-15, 15), bh=(15, 6), ff=(10, 0), bf=(-11, 0), head=2, tail=8, free=True), 112),
    "hit": (P(hip=(4, 22), lean=20, fh=(20, -9), bh=(13, -9), ff=(15, 0), bf=(-13, 1), bfa=-18, head=-12, tail=-6, free=True), -14),
    "kick": (P(hip=(-4, 26), lean=-22, fh=(-11, 6), bh=(16, 8), ff=(40, 24), ffa=48, bf=(-6, 0), head=14, tail=-8, legup=True, free=True), 118),
}
DOBBY = {
    "up": (P(hip=(-2, 27), lean=-12, fh=(15, 18), bh=(-10, 12)), 118),
    "hit": (P(hip=(4, 25), lean=14, fh=(22, -4), bh=(-12, 2)), -12),
    "kick": (P(hip=(8, 30), lean=-24, fh=(8, 14), bh=(-14, 12), wheel=40), 120),      # Dobby hat keine Beine: er rempelt mit den Raedern
}


def hammer(sh, hand, deg):
    a = math.radians(deg)
    dx, dy = math.cos(a), math.sin(a)

    def at(along, side):
        return hand[0] + dx * along - dy * side, hand[1] + dy * along + dx * side

    sh.part(draw.tube([at(-8, 0), at(30, 0)], [2.3, 2.0]), (196, 134, 78), shade=0.8)
    sh.part([[at(26, 9), at(37, 9), at(37, -9), at(26, -9)]], (150, 160, 178), [([[at(33, 9), at(37, 9), at(37, -9), at(33, -9)]], (206, 214, 226))])
    sh.part([[at(25, -9), at(38, -9), at(38, -13), at(25, -13)]], (222, 60, 60), shade=0.8)


def one(job):
    name, pose = job
    p, deg = (DOBBY if name == "dobby" else POSES)[pose]
    fig = Body(name, p)
    fig.draw()
    hand = getattr(fig, "spots", {}).get("fh", (22, 40))
    hammer(fig.sh, hand, deg)
    if pose == "hit":
        fig.sh.flash(hand[0] + 34, hand[1] - 16, 9, (255, 214, 40), 7)
    im = fig.sh.im.resize((round(draw.W * BIG / draw.S), round(draw.H * BIG / draw.S)), Image.LANCZOS)
    x0, y1 = (-draw.X0 - SIZE / 2 + 6) * BIG, (draw.Y1 + FOOT) * BIG
    n = round(SIZE * BIG)
    return name, pose, im.crop((round(x0), round(y1) - n, round(x0) + n, round(y1)))


def toolbox():
    """Rote Werkzeugkiste mit Hammer und Schluessel, in der Mitte eine Pfote."""
    w, h = 112, 96
    im, d = canvas(w, h)
    ink, red, dark, tin, light = (27, 31, 68), (232, 58, 58), (170, 30, 44), (190, 200, 216), (232, 238, 246)
    poly(d, [(22, 44), (34, 6), (46, 9), (34, 46)], ink); poly(d, [(26, 44), (36, 10), (42, 12), (32, 44)], (206, 146, 88))      # Hammer
    box(d, 20, 1, 56, 20, 4, ink); box(d, 23, 4, 53, 17, 3, tin); box(d, 23, 4, 53, 8, 2, light)
    poly(d, [(72, 46), (76, 14), (88, 14), (84, 46)], ink); poly(d, [(76, 46), (79, 14), (85, 14), (81, 46)], tin)              # Schluessel
    dot(d, 82, 12, 12, 12, ink); dot(d, 82, 12, 9, 9, tin); box(d, 78, -2, 86, 10, 2, (0, 0, 0, 0))
    box(d, 2, 34, 110, 95, 9, ink); box(d, 6, 38, 106, 91, 6, red); box(d, 6, 76, 106, 91, 6, dark)
    box(d, 6, 38, 106, 52, 6, (250, 104, 92)); box(d, 6, 52, 106, 55, 0, ink)
    for x in (22, 78):
        box(d, x, 46, x + 12, 62, 3, ink); box(d, x + 2.5, 48.5, x + 9.5, 59.5, 2, (255, 206, 54))
    dot(d, 56, 77, 9, 7, light)
    for dx, dy in ((-10, -8), (-4, -12), (4, -12), (10, -8)):
        dot(d, 56 + dx, 77 + dy, 3.4, 4.2, light)
    im.resize((w, h), Image.LANCZOS).save(OUT / "prop_toolbox.png", optimize=True)


def main(args):
    show = args[args.index("--schau") + 1] if "--schau" in args else None
    names = [a for a in args if a in LOOK] or list(LOOK)
    with Pool() as pool:
        done = pool.map(one, [(n, p) for n in names for p in POSES])
    toolbox()
    n = round(SIZE * BIG)
    sheet = Image.new("RGB", (n * 9, n * -(-len(done) // 9)), (120, 170, 120))
    for i, (name, pose, im) in enumerate(done):
        for folder, k in (("fix", 1), ("fix_s", 0.5)):
            (OUT / folder).mkdir(exist_ok=True)
            (im if k == 1 else im.resize((n // 2, n // 2), Image.LANCZOS)).save(OUT / folder / f"{name}_{pose}.png", optimize=True)
        sheet.paste(im, (i % 9 * n, i // 9 * n), im)
    if show:
        tb = Image.open(OUT / "prop_toolbox.png"); sheet.paste(tb, (n * 7, n * 3 + 30), tb)
        sheet.save(show, quality=88)
    print(len(done), "Bilder,", n, "Punkte")


if __name__ == "__main__":
    main(sys.argv[1:])
