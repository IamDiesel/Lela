"""Gemalte Bilder der neuen Fahrer fuers Siegerpodest und die kleinen Koepfe.

Aufruf:  python tools/figure_art/build_podium.py   (braucht Chrome), danach gen_raw_sprites.py
Ziel:    sprites/podium_<id>.png, podium_<id>_<win|clap>_<a|b>.png und head_<id>.png
"""
import html
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

import figures
from paint_kit import svg

SPR = Path(__file__).resolve().parents[2] / "sd_games_examples" / "lola_kart" / "sprites"
CHROME = "google-chrome"
BOX = (-32, -12, 464, 508)                                # Ausschnitt mit Rand fuer Fluegel und Fuesse
HEAD = (52, 8, 296, 296)                                  # Kopf samt Ohren
HEADS = {"ferret": (84, -6, 236, 236)}                    # schmaler Kopf, sonst waeren Laufrad und Rennwagen mit im Bild
HOP = 'translate(4 -8) rotate(-7 200 300)'                # zweites Jubelbild: er huepft


def shots(items, w, h):
    """Mehrere SVG nebeneinander mit Chrome zeichnen, je w x h Punkte in doppelter Groesse."""
    with tempfile.TemporaryDirectory() as tmp:
        page, out = Path(tmp) / "p.html", Path(tmp) / "p.png"
        page.write_text("<body style='margin:0;background:transparent'>" + "".join(
            f"<iframe style='border:0;position:absolute;left:{i * w}px;top:0' width={w} height={h} srcdoc=\"{html.escape('<body style=margin:0;background:transparent>' + s)}\"></iframe>"
            for i, s in enumerate(items)), encoding="utf-8")
        subprocess.run([CHROME, "--headless", "--no-sandbox", "--hide-scrollbars", "--force-device-scale-factor=2", "--default-background-color=00000000",
                        f"--window-size={w * len(items)},{h}", f"--screenshot={out}", str(page)], check=True, capture_output=True)
        im = Image.open(out).convert("RGBA")
        return [im.crop((i * w * 2, 0, (i + 1) * w * 2, h * 2)) for i in range(len(items))]


def small(im, w, h):
    return im.convert("RGBa").resize((w, h), Image.LANCZOS).convert("RGBA")


for name in sys.argv[1:] or ("owl", "unicorn", "ferret"):
    defs, front, _ = figures.FIGURES[name]
    size = BOX[2:]
    items = []
    for pose in figures.POSES:
        body = front(pose)
        items.append(svg(defs, f'<g transform="{HOP}">{body}</g>' if pose == "win_b" else body, *size, box=BOX))
    items.append(svg(defs, front(True), *size, box=BOX))
    *poses, plain = shots(items, *size)
    for pose, im in zip(figures.POSES, poses):
        small(im, 84, 92).save(SPR / f"podium_{name}_{pose}.png", optimize=True)
    small(plain, 72, 80).save(SPR / f"podium_{name}.png", optimize=True)
    head = HEADS.get(name, HEAD)
    small(shots([svg(defs, front(True), *head[2:], box=head)], *head[2:])[0], 40, 40).save(SPR / f"head_{name}.png", optimize=True)
    print(name, "fertig")
