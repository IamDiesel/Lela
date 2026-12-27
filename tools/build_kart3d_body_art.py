#!/usr/bin/env python3
"""Legt die gemalten Karosserien auf die 3D-Karts (render/kart3d_painted.lua).

Aufruf:  python tools/build_kart3d_body_art.py [ordner mit den grossen Zeichnungen]
Ziel:    sd_games_examples/lola_kart/sprites/k3k_<kart>.png und data/kart3d_body_art.lua

Aus den grossen Blaettern kommen Vorder-, Seiten- und Rueckansicht in ein Bild. Im Spiel faerbt gfx.recolor_paint das Rot
um, genau wie bei den gemalten Karts. Was als eigenes Teil im Modell steckt (Raeder, Auspuff), wird hier uebermalt.

Aufbau des Bildes (256 x 576): oben die volle Fassung (256 x 384), darunter die halbe und rechts daneben die viertel.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

import build_kart3d_art as heads

heads.SHEETS.update({
    "KF": ("modular_racing_karts_front_sheet_v2_1797608608573.jpg", 2, 2),
    "KS": ("modular_racing_karts_side_front3q_sheet_v1_1797614332251.jpg", 2, 4),
    "KR": ("modular_racing_karts_sheet_v8_1797463005841.jpg", 2, 4),
})
INK, WELL = (30, 24, 38), (34, 31, 42)
W, H0 = 256, 384

# je Ansicht: Feld im Blatt, Ausschnitt in der freigestellten Zeichnung (x0, y0, x1, y1), Zeilen im Bild (von, bis)
# wheels: Radkaesten in der Seitenansicht (Mitte x, Mitte y, Radius);  flat: Stelle mit reiner Lackfarbe (Vorderansicht)
KARTS = {
    "zoomie": dict(front=(("KF", 1, 0), (36, 156, 386, 357), (0, 146)), side=(("KS", 0, 1), (0, 24, 366, 160), (148, 244)),
                   rear=(("KR", 0, 1), (30, 84, 280, 204), (246, 366)), wheels=((75, 137, 43), (276, 137, 43)), flat=(205, 215)),
    "buggy": dict(front=(("KF", 1, 1), (46, 108, 386, 262), (0, 116)), side=(("KS", 0, 3), (0, 24, 361, 150), (118, 208)),
                  rear=(("KR", 0, 3), (28, 82, 276, 152), (210, 282)), wheels=((70, 143, 47), (293, 143, 47)), flat=(205, 160)),
}


def bake(kid, d):
    full = Image.new("RGB", (W, H0), WELL)
    for name in ("front", "side", "rear"):
        field, box, rows = d[name]
        art, edge = heads.cut_out(*field)
        # Umrisslinie am Rand der Figur nicht mit auf das Modell nehmen: je Zeile die Farbe kurz davor nach aussen ziehen
        ys, xs = np.mgrid[0:art.shape[0], 0:art.shape[1]]
        lim = edge[ys]
        clean = heads.sample((art, edge), np.clip(xs, lim[..., 0], lim[..., 1]).astype(float), ys.astype(float), False)
        im = Image.fromarray(clean.clip(0, 255).astype(np.uint8))
        if name == "side":
            dr = ImageDraw.Draw(im)
            for x, y, r in d["wheels"]:
                dr.ellipse((x - r - 2, y - r - 2, x + r + 2, y + r + 2), fill=INK)
                dr.ellipse((x - r, y - r, x + r, y + r), fill=WELL)
        full.paste(im.crop(box).resize((W, rows[1] - rows[0]), Image.LANCZOS), (0, rows[0]))
        if name == "front":
            x, y = d["flat"]
            full.paste(tuple(int(c) for c in np.asarray(im.crop((x, y, x + 12, y + 12))).reshape(-1, 3).mean(axis=0)), (0, 368, W, H0))
    sheet = Image.new("RGB", (W, H0 * 3 // 2), WELL)
    sheet.paste(full, (0, 0))
    sheet.paste(full.resize((W // 2, H0 // 2), Image.BOX), (0, H0))
    sheet.paste(full.resize((W // 4, H0 // 4), Image.BOX), (W // 2, H0))
    sheet.save(heads.GAME / "sprites" / f"k3k_{kid}.png")
    return "  %s = { %s }," % (kid, ", ".join(f"{n} = {heads.lua((*d[n][1], *d[n][2]))}" for n in ("front", "side", "rear")))


if __name__ == "__main__":
    rows = [bake(kid, d) for kid, d in KARTS.items()]
    (heads.GAME / "data" / "kart3d_body_art.lua").write_text(
        "-- Ausschnitte der gemalten Karosserien { x0, y0, x1, y1, Zeile von, bis }, erzeugt von tools/build_kart3d_body_art.py\n"
        "return {\n" + "\n".join(rows) + "\n}\n", encoding="utf-8", newline="\n")
    print("fertig:", ", ".join(KARTS))
