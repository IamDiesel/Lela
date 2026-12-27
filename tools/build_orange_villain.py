#!/usr/bin/env python3
"""Der orange Kater ist der Boesewicht: gibt ihm einen fies-frechen Blick.

Aufruf:  python tools/build_orange_villain.py
Quelle:  tools/sprite_base/orange/*.png (freundliche Originale, bleiben unveraendert)
Ziel:    sd_games_examples/lola_kart/sprites/ (danach tools/gen_raw_sprites.py fuer die *.r565)

Fell, Farbe und Gesicht bleiben; dazu kommen nur schraege Augenlider und Brauen, ein Eckzahn
und ein schiefes Grinsen. Koordinaten je Bild von Hand gesetzt, da die Gesichter nur rund 30 Pixel breit sind.
"""
import sys
from collections import deque
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "tools" / "sprite_base" / "orange"
OUT = ROOT / "sd_games_examples" / "lola_kart" / "sprites"
K = 8                                   # Ueberabtastung der Zeichnung
BROW, TOOTH = (62, 22, 8, 255), (255, 255, 246, 255)

# eyes:  (links, rechts, oben, unten, innen) mit innen = +1, wenn die Nase rechts vom Auge liegt
# brows: Brauen ueber geschlossenen Augen (aussen x, y, innen x, y)
# fang:  Eckzahn (x links, x rechts, y oben, y unten); smirk: hochgezogener Mundwinkel (Linie)
FACES = {
    "drv_orange_front": dict(eyes=[(42, 48, 22.7, 27.2, 1), (54.5, 61, 22.7, 27.2, -1)], fang=(52, 53.8, 31.6, 34)),
    "drv_orange_front_turn": dict(eyes=[(48, 54.6, 24.1, 29.9, 1), (61.3, 66.6, 24.1, 29.6, -1)], fang=(59.2, 61, 34.2, 36.7)),
    "drv_orange_side": dict(eyes=[(54.8, 60.2, 26.1, 31, 1)], fang=(60.6, 62, 35, 37.2)),
    "drv_orange_skin_front": dict(eyes=[(47, 52.8, 28.8, 33.9, 1), (59, 65, 28.8, 33.9, -1)], mask=True, fang=(56.8, 58.5, 38, 40.4)),
    "drv_orange_skin_front_turn": dict(eyes=[(41.8, 47.2, 28.8, 34, 1), (53, 59.2, 28.8, 34, -1)], mask=True, fang=(50.8, 52.4, 38.8, 41.2)),
    "drv_orange_skin_side": dict(eyes=[(47.8, 53.2, 29.8, 35, 1)], mask=True),
    "podium_orange": dict(eyes=[(21.6, 28.6, 19, 24.4, 1), (35.7, 42.4, 17.9, 23.2, -1)], fang=(36, 37.8, 29, 31.4),
                          smirk=(38.6, 27.6, 40.8, 25.4)),
    "podium_orange_win_a": dict(eyes=[(28, 36.2, 17.7, 25.3, 1), (44.8, 53.2, 21.2, 28.4, -1)], fang=(41.4, 43.4, 31.8, 34.9)),
    "podium_orange_win_b": dict(brows=[(26, 15.6, 35, 19.8), (53, 17.6, 43.8, 21.4)], fang=(41.4, 43.4, 31.8, 34.9)),
    "podium_orange_clap_a": dict(eyes=[(28.7, 37, 19.9, 27.6, 1), (46.8, 55.1, 19.9, 27.6, -1)], fang=(45.4, 47.4, 33.8, 36.9)),
    "podium_orange_clap_b": dict(brows=[(20, 17.8, 28.8, 21.8), (47.4, 19.6, 37.6, 23.4)], smirk=(41, 32, 44, 28.6)),
}


def fill_pinholes(im):
    """Schliesst durchsichtige Einzelpixel im Gesicht (Rest vom Ausschneiden der Verkleidung)."""
    px, (w, h) = im.load(), im.size
    seen = set()
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if px[x, y][3] > 60 or (x, y) in seen:
                continue
            hole, todo = [], deque([(x, y)])
            seen.add((x, y))
            while todo:
                cx, cy = todo.popleft()
                hole.append((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in seen and px[nx, ny][3] <= 60:
                        seen.add((nx, ny))
                        todo.append((nx, ny))
            if len(hole) > 3:
                continue
            for cx, cy in hole:
                near = [px[nx, ny] for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)) if px[nx, ny][3] > 200]
                if near:
                    px[cx, cy] = tuple(sum(c[i] for c in near) // len(near) for i in range(3)) + (255,)


def villain(im, face):
    if face.get("mask"):
        fill_pinholes(im)
    top = Image.new("RGBA", (im.width * K, im.height * K), (0, 0, 0, 0))
    d = ImageDraw.Draw(top)

    def poly(points, col):
        d.polygon([(x * K, y * K) for x, y in points], fill=col)

    def stroke(x0, y0, x1, y1, width, col):
        d.line((x0 * K, y0 * K, x1 * K, y1 * K), fill=col, width=round(width * K))
        r = width * K / 2
        for x, y in ((x0, y0), (x1, y1)):
            d.ellipse((x * K - r, y * K - r, x * K + r, y * K + r), fill=col)

    for x0, x1, y0, y1, inner in face.get("eyes", ()):
        h = y1 - y0
        out_x, in_x = (x0, x1) if inner > 0 else (x1, x0)
        out_y, in_y = y0 + 0.02 * h, y0 + 0.50 * h          # Lidkante faellt zur Nase hin ab
        lid = im.getpixel((round((x0 + x1) / 2), round(y0 - 1.6)))[:3] + (255,)
        poly([(out_x - inner * 0.6, y0 - 0.9), (in_x + inner * 0.4, y0 - 0.9), (in_x + inner * 0.4, in_y), (out_x - inner * 0.6, out_y)], lid)
        # Maskierter Bandit: orange Braue auf dunkler Maske, sonst dunkle Braue auf dem Fell
        col = (255, 150, 40, 255) if face.get("mask") else BROW
        stroke(out_x - inner * 0.9, out_y - 0.5, in_x + inner * 0.7, in_y, 0.24 * h + 0.35, col)
    for x0, y0, x1, y1 in face.get("brows", ()):
        stroke(x0, y0, x1, y1, 1.9, BROW)
    if "smirk" in face:
        stroke(*face["smirk"], 0.9, (120, 62, 30, 255))
    if "fang" in face:
        x0, x1, y0, y1 = face["fang"]
        poly([(x0, y0), (x1, y0), ((x0 + x1) / 2 + 0.2, y1)], TOOTH)
    im.alpha_composite(top.resize(im.size, Image.BOX))
    return im


def main():
    src = Path(sys.argv[1]) if len(sys.argv) > 1 else SRC
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else OUT
    for name, face in FACES.items():
        villain(Image.open(src / f"{name}.png").convert("RGBA"), face).save(out / f"{name}.png")
    print(f"{len(FACES)} Bilder nach {out}")


if __name__ == "__main__":
    main()
