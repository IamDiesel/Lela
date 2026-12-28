"""Baut alle Bilder der Katzbalgerei (Kampfspiel der Pfotenparty).

Aufruf:  python tools/build_fight_sprites.py [figur ...] [--schau bild.jpg]
Quelle:  sprites/drv_<id>_front_turn.png (Gesichter), Bewegungen in tools/fight_art/poses.py
Ziel:    sprites/fight/<id>_<bild>.png und x_<ding>.png, dieselben halb so gross in sprites/fight_s/ (Tab5)
         party/fight_frames.lua: Lage des Standpunkts in jedem beschnittenen Bild
"""
import sys
from multiprocessing import Pool
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fight_art import draw, things                       # noqa: E402
from fight_art.body import LOOK, Body                    # noqa: E402
from fight_art.poses import frames                       # noqa: E402

GAME = Path(__file__).resolve().parents[1] / "sd_games_examples" / "lola_kart"
BIG, SMALL = 1.5, 0.75                                   # Bildpunkte je Einheit


def one(job):
    name, frame = job
    full = Body(name, frames(name)[frame]).draw()
    return name, frame, full.resize((round(draw.W * BIG / draw.S), round(draw.H * BIG / draw.S)), Image.LANCZOS)


def save(im, name):
    for folder, k in (("fight", 1), ("fight_s", SMALL / BIG)):
        d = GAME / "sprites" / folder
        d.mkdir(exist_ok=True)
        (im if k == 1 else im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)).save(d / f"{name}.png", optimize=True)


def main(args):
    show = args[args.index("--schau") + 1] if "--schau" in args else None
    names = [a for a in args if a in LOOK] or list(LOOK)
    jobs = [(n, f) for n in names for f in frames(n)]
    with Pool() as pool:
        done = pool.map(one, jobs, chunksize=4)
    if show:
        cw, ch = 250, 190
        cols = len(jobs) // len(names)
        sheet = Image.new("RGB", (cw * cols // 2, ch * 2 * len(names)), (255, 226, 186))
        for i, (n, f, im) in enumerate(done):
            r, c = divmod(i, cols // 2)
            x, y = c * cw - 60, r * ch - 55
            sheet.paste(im, (x, y), im)
        sheet.save(show, quality=88)
        return
    out = ["-- Erzeugt von tools/build_fight_sprites.py, nicht von Hand aendern.",
           "-- Je Bild: Breite und Hoehe in Einheiten, Standpunkt von links und von oben. Eine Figur ist rund 100 hoch.", "return {"]
    for n, f, im in done:
        box = im.getchannel("A").getbbox()
        box = (box[0] // 2 * 2, box[1] // 2 * 2, (box[2] + 1) // 2 * 2, (box[3] + 1) // 2 * 2)      # gerade, damit die halbe Groesse aufgeht
        cut = im.crop(box)
        save(cut, f"{n}_{f}")
        out.append(f"  {n}_{f} = {{ {cut.width / BIG:.1f}, {cut.height / BIG:.1f}, {-draw.X0 - box[0] / BIG:.1f}, {draw.Y1 - box[1] / BIG:.1f} }},")
    for t in things.FLYING:
        im = things.thing(t)
        save(im.resize((im.width // 4, im.height // 4), Image.LANCZOS), f"x_{t}")
    target = GAME / "party" / "fight_frames.lua"
    if len(names) < len(LOOK):                           # nur einzelne Figuren: die Zeilen der anderen bleiben
        own = tuple(f"  {n}_" for n in names)
        out[3:3] = [z for z in target.read_text(encoding="utf-8").splitlines() if z.startswith("  ") and not z.startswith(own)]
    target.write_text("\n".join(out + ["}", ""]), encoding="utf-8", newline="\n")
    big = list((GAME / "sprites" / "fight").glob("*.png"))
    print(len(big), "Bilder,", sum(p.stat().st_size for p in big) // 1024, "KB")


if __name__ == "__main__":
    main(sys.argv[1:])
