#!/usr/bin/env python3
"""Backt die Menue- und HUD-Schriften von Lola Kart in Alpha-Atlanten (*.lkf).

Aufruf:  python tools/build_ui_fonts.py
Quelle:  tools/fonts/*.ttf (beide unter der SIL Open Font License)
Ziel:    sd_games_examples/lola_kart/data/font_*.lkf
Format:  siehe src/gui/game/GameUiKit.h (Abschnitt Schrift)
"""
import struct
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONTS = ROOT / "tools" / "fonts"
OUT = ROOT / "sd_games_examples" / "lola_kart" / "data"

CHARS = [chr(c) for c in range(32, 127)] + list("äöüÄÖÜß„“–·…×•‹›")
OUTLINE_FLAG = 0x8000

# Name, Datei, Versalhoehe in Pixeln, Konturbreite als Anteil der Versalhoehe (0 = ohne Kontur)
JOBS = [
    ("font_title", "LilitaOne.ttf", 44, 0.15),
    ("font_text", "Fredoka-SemiBold.ttf", 28, 0.0),
]


def fit_size(path, cap_px):
    """Schriftgrad, bei dem ein grosses H genau cap_px hoch ist."""
    for size in range(cap_px, cap_px * 3):
        box = ImageFont.truetype(str(path), size).getbbox("H")
        if box[3] - box[1] >= cap_px:
            return size
    raise ValueError(path)


def render(font, ch, cap_top, stroke):
    """Liefert (xoff, yoff, w, h, daten); yoff zaehlt ab der Oberkante der Grossbuchstaben."""
    pad = 24
    im = Image.new("L", (font.size * 2 + pad * 2, font.size * 2 + pad * 2), 0)
    ImageDraw.Draw(im).text((pad, pad), ch, font=font, fill=255, stroke_width=stroke, stroke_fill=255)
    box = im.getbbox()
    if not box:
        return 0, 0, 0, 0, b""
    box = (box[0] - 1, box[1] - 1, box[2] + 1, box[3] + 1)     # ein Pixel Rand fuer weiches Skalieren
    cut = im.crop(box)
    return box[0] - pad, box[1] - pad - cap_top, cut.width, cut.height, cut.tobytes()


def bake(name, file, cap_px, outline):
    path = FONTS / file
    font = ImageFont.truetype(str(path), fit_size(path, cap_px))
    cap_top = font.getbbox("H")[1]
    glyphs = []
    for ch in CHARS:
        adv = int(round(font.getlength(ch) * 16))
        glyphs.append((ord(ch), adv, render(font, ch, cap_top, 0)))
        if outline > 0:
            glyphs.append((ord(ch) | OUTLINE_FLAG, adv, render(font, ch, cap_top, round(cap_px * outline))))
    glyphs.sort(key=lambda g: g[0])
    offset = 8 + 16 * len(glyphs)
    table, blob = b"", b""
    for cp, adv, (xoff, yoff, w, h, data) in glyphs:
        table += struct.pack("<HhhHHHI", cp, xoff, yoff, w, h, adv, offset + len(blob))
        blob += data
    target = OUT / f"{name}.lkf"
    target.write_bytes(b"LKF1" + struct.pack("<HH", cap_px, len(glyphs)) + table + blob)
    print(f"{target.name}: {len(glyphs)} Zeichen, {target.stat().st_size // 1024} KB")


if __name__ == "__main__":
    for job in JOBS:
        bake(*job)
