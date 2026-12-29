"""Zeichnet die Figuren aus figures.py und legt sie auf ihre 3D-Koepfe und -Ruempfe.

Aufruf:  python tools/figure_art/bake_figures.py   (braucht Chrome)
Ziel:    sprites/k3d_<figur>.png und data/kart3d_figures_art.lua, Aufbau wie in tools/build_kart3d_art.py
"""
import html
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image

import figures
from paint_kit import FORM, HF, svg

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.argv = sys.argv[:1]                                   # build_kart3d_art liest sonst unseren Aufruf
import build_kart3d_art as B

S = 2                                                     # Bildpunkte je Einheit beim Abtasten
FINE = 3                                                  # Aufloesung der Zeichnung
MODES = {"skin": False, "ears": "ears"}                   # nur Haut und Stoff / dazu die Ohren, ohne Haarspange
EARS = {"fox_skin2": [(96, 128), (74, 88), (70, 46), (82, 20), (108, 36), (138, 62), (150, 96)],
        "owl": [(96, 150), (86, 108), (82, 64), (66, 22), (104, 38), (142, 70), (160, 112)],
        "unicorn": [(100, 142), (82, 112), (78, 74), (86, 42), (112, 58), (134, 84), (142, 112)],
        "ferret": [(112, 96), (95, 78), (96, 50), (116, 37), (138, 37), (154, 54), (158, 76)]}
EARS["ferret_skin"] = EARS["ferret"]
EYES = {"fox_skin2": (152, 250, 200, 23, 25), "owl": (149, 251, 196, 32, 32), "unicorn": (150, 250, 198, 27, 31), "ferret": (158, 242, 147, 21, 26)}
EYES["ferret_skin"] = EYES["ferret"]


def draw(name, tmp):
    """Alle Ansichten in einem Rutsch: { (front | rear, skin | ears): Bild }"""
    defs, front, rear = figures.FIGURES[name]
    tiles = [(side, mode, svg(defs, f(arg))) for side, f in (("front", front), ("rear", rear)) for mode, arg in MODES.items()]
    # jede Ansicht in einem eigenen Rahmen, damit sich die Namen der Verlaeufe nicht vermischen
    frames = "".join(
        f"<iframe style='border:0;position:absolute;left:{i * 400}px;top:0' width=400 height=480 "
        f"srcdoc=\"{html.escape('<body style=margin:0;background:transparent>' + s)}\"></iframe>" for i, (_, _, s) in enumerate(tiles))
    page, shot = Path(tmp) / "p.html", Path(tmp) / "p.png"
    page.write_text(f"<body style='margin:0;background:transparent'>{frames}", encoding="utf-8")
    subprocess.run(["google-chrome", "--headless", "--no-sandbox", "--hide-scrollbars", f"--force-device-scale-factor={FINE}",
                    "--default-background-color=00000000", f"--window-size={400 * len(tiles)},480", f"--screenshot={shot}", str(page)],
                   check=True, capture_output=True)
    im = Image.open(shot).convert("RGBA")
    out = {}
    for i, (side, mode, _) in enumerate(tiles):
        one = im.crop((i * 400 * FINE, 0, (i + 1) * 400 * FINE, 480 * FINE)).resize((400 * S, 480 * S), Image.LANCZOS)
        out[side, mode] = np.asarray(one).astype(float)[..., :3], np.tile([0.0, 400.0 * S - 1], (480 * S, 1))
    return out


def bake(name, tmp):
    def big(t): return tuple(v * S for v in t)
    v = draw(name, tmp)
    q = dict(dict(hf=HF, tb=(200, 300, 466, 100), tf=(200, 300, 466, 78, 78, 999, 50)), **figures.SHAPES.get(name, {}))
    d = dict(hf=big(q["hf"]), hb=big(q["hf"]), form=FORM, side=1.25, tb=big(q["tb"]), tf=big(q["tf"]))
    full = np.zeros((B.H0, B.W, 3))
    full[:B.HEAD_H] = B.bake_head(d, v["front", "skin"], v["rear", "skin"])
    full[B.HEAD_H:, :B.BODY_W] = B.bake_body(d, v["front", "skin"], v["rear", "skin"])
    full[B.HEAD_H:, B.BODY_W:] = full[60, 0]
    art = dict(hf=q["hf"], tb=q["tb"], form=FORM, size=(400, 440))
    if name in EYES:
        art["eyes"] = EYES[name]
    if name in EARS:
        e = dict(d, ear=[big(p) for p in EARS[name]])
        full[B.HEAD_H:, B.BODY_W:] = B.bake_ears(e, v["front", "ears"], v["rear", "ears"])
        art["ear"], art["earbox"] = EARS[name], tuple(q / S for q in e["earbox"])
    im = Image.fromarray(full.clip(0, 255).astype(np.uint8))
    sheet = Image.new("RGB", (B.W, B.H0 * 3 // 2), tuple(int(c) for c in full[100, 0]))
    sheet.paste(im, (0, 0))
    sheet.paste(im.resize((B.W // 2, B.H0 // 2), Image.BOX), (0, B.H0))
    sheet.paste(im.resize((B.W // 4, B.H0 // 4), Image.BOX), (B.W // 2, B.H0))
    sheet.save(B.GAME / "sprites" / f"k3d_{name}.png")
    return f"  {name} = {{ " + ", ".join(f"{q} = {B.lua(w)}" for q, w in art.items()) + " },"


def main():
    with tempfile.TemporaryDirectory() as tmp:
        rows = [bake(name, tmp) for name in figures.FIGURES]
    (B.GAME / "data" / "kart3d_figures_art.lua").write_text(
        "-- Masse der neuen Zeichnungen, erzeugt von tools/figure_art/bake_figures.py\nreturn {\n" + "\n".join(rows) + "\n}\n",
        encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
