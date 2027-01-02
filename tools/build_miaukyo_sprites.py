"""Bilder fuer das Tab5 (Strecke 16): Catzilla, Lieferwagen, Schirmkatze. Aus je einem Bild der 3D-Modelle vor Schwarz und vor Weiss.

Aufruf: python build_miaukyo_sprites.py <Ordner mit f00002.ppm ...>   (Bilder macht der Simulator, siehe spr.cfg)
"""
import os, sys
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sd_games_examples", "lola_kart", "sprites")
for k, (name, high) in enumerate([("zilla", 200), ("schlaf", 96), ("van", 96), ("schirm", 112), ("sakura", 110), ("zeder", 110)]):
    a, b = (np.asarray(Image.open(f"{sys.argv[1]}/f{2 + 2 * k + i:05d}.ppm").convert("RGB")).astype(float) for i in (0, 1))
    alpha = np.clip(1 - (b - a).mean(2) / 255, 0, 1)
    rgb = np.where(alpha[..., None] > .02, a / np.maximum(alpha, .02)[..., None], 0)
    im = Image.fromarray(np.dstack([np.clip(rgb, 0, 255), alpha * 255]).astype("uint8"), "RGBA")
    im = im.crop(im.getbbox())
    im = im.resize((max(1, round(im.width * high / im.height)), high), Image.LANCZOS)
    im.save(os.path.join(OUT, f"prop_s16_{name}.png"))
    print(name, im.size)
