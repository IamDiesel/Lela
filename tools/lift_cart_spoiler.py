"""Hebt Heckfluegel und Griffstange des Lachs-Wagens in die vordere Ebene (body_cart*_lip.png).

Ein Kart wird in drei Ebenen gezeichnet: Karosserie, Fahrer, vordere Ebene ("lip"). Der Fluegel lag nur in der
Karosserie, deshalb verdeckte der Kopf ihn in jeder Ansicht von hinten. Mehrfaches Ausfuehren aendert nichts mehr.
Aufruf:   python tools/lift_cart_spoiler.py [SPRITE-ORDNER]
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image

SPR = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "sd_games_examples" / "lola_kart" / "sprites"
# Je Ansicht: untere Grenze des Bereichs und Spalten, in denen Fluegel, Streben und Griff liegen
VIEWS = {"": (45, 8, 104), "_soft": (45, 5, 70), "_turn": (45, 5, 64), "_drift": (45, 5, 56), "_side": (45, 0, 28)}


def main():
    for ang, (y1, x0, x1) in VIEWS.items():
        body = np.array(Image.open(SPR / f"body_cart{ang}.png").convert("RGBA")).astype(np.int16)
        path = SPR / f"body_cart{ang}_lip.png"
        lip = np.array(Image.open(path).convert("RGBA")).astype(np.int16)
        r, g, b, a = (body[..., c] for c in range(4))
        yy, xx = np.mgrid[0:body.shape[0], 0:body.shape[1]]
        area = (a > 0) & (yy < y1) & (xx >= x0) & (xx <= x1)
        paint = area & (r - g > 60) & (b >= g - 6)                       # roter Lack; der Lachs ist gelblicher (b < g)
        wing = np.nonzero(paint.any(axis=1))[0].min()
        strut = area & (np.maximum(np.maximum(r, g), b) < 74) & (yy > wing + 6) & (yy < 38)
        if ang == "":
            paint &= (yy < 30) | (yy >= 37)                              # dazwischen gucken nur die Lachse hervor
            strut &= (abs(xx - 39.5) < 2.5) | (abs(xx - 72.5) < 2.5)     # nur die zwei Streben, nicht die Sitzlehne
        take = paint | strut
        lip[take] = body[take]
        Image.fromarray(lip.astype(np.uint8), "RGBA").save(path, "PNG")
        print(f"body_cart{ang}_lip.png: {int(take.sum())} Pixel")


if __name__ == "__main__":
    main()
