#!/usr/bin/env python3
"""Baut die flachen Wandbilder der Tierarzt-Strecke (Lola Kart 3D, Strecke 11) aus den vorhandenen Sprites.

Wandbilder sind deckende Vierecke (r3d.add_quad_sprite) und kennen keine Transparenz. Darum werden Schilder
auf ihren Rahmen zugeschnitten, die offene Haustuer aus vier Streifen zusammengesetzt und die Katzen samt
dunklem Innenraum und Gitter in die Boxenfront gemalt.

Aufruf aus dem Projektordner:  python tools/build_vet_wallpics.py
"""
from pathlib import Path
from PIL import Image, ImageDraw

SPR = Path(__file__).resolve().parent.parent / "sd_games_examples" / "lola_kart" / "sprites"
RIM = (40, 48, 58)          # Rahmenfarbe hinter runden Ecken


def load(name):
    return Image.open(SPR / name).convert("RGBA")


def signs():
    for key in ("desk", "wait", "room", "xray", "pharm", "physio", "cats", "closed"):
        im = load(f"prop_k11_sign_{key}.png")
        im = im.crop(im.getbbox())
        out = Image.new("RGBA", im.size, RIM + (255,))
        out.alpha_composite(im)
        out.convert("RGB").save(SPR / f"wall_k11_sign_{key}.png")


def open_door():
    out = Image.new("RGB", (200, 208))
    for k in range(4):                                   # Streifen 1 liegt unten
        out.paste(load(f"prop_k11_door_open_{k + 1}.png").convert("RGB"), (0, (3 - k) * 52))
    out.save(SPR / "wall_k11_door_open.png")


def cage(name, face=None, eyes=False):
    """Boxenfront 96x96: heller Rahmen, dunkler Innenraum mit Decke, Katze, Gitter davor."""
    S = 96
    im = Image.new("RGBA", (S, S), (236, 236, 240, 255))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((2, 2, S - 3, S - 3), 8, outline=(196, 198, 206), width=2)
    x0, y0, x1, y1 = 11, 11, S - 12, S - 16
    for y in range(y0, y1 + 1):                          # Innenraum: oben dunkel, unten etwas heller
        t = (y - y0) / (y1 - y0)
        d.line((x0, y, x1, y), fill=(int(58 + 34 * t), int(62 + 30 * t), int(80 + 30 * t), 255))
    d.ellipse((x0 + 4, y1 - 14, x1 - 4, y1 + 12), fill=(232, 150, 160, 255))      # Kuscheldecke
    d.rectangle((x0, y1 + 1, x1, S - 5), fill=(236, 236, 240, 255))
    if face:
        f = load(face)
        f = f.crop(f.getbbox())
        w = 58
        f = f.resize((w, f.height * w // f.width), Image.LANCZOS)
        im.alpha_composite(f, ((S - w) // 2, y1 - f.height + 1))
    elif eyes:
        for x in (38, 56):
            d.ellipse((x - 5, 40, x + 5, 50), fill=(250, 220, 90, 255))
            d.ellipse((x - 1, 41, x + 1, 49), fill=(20, 20, 26, 255))
    else:
        d.pieslice((36, y1 - 12, 60, y1 + 10), 180, 360, fill=(90, 160, 230, 255))  # leerer Napf
    d = ImageDraw.Draw(im)
    for k in range(1, 5):                                # Gitter: duenn, damit das Gesicht erkennbar bleibt
        x = x0 + (x1 - x0) * k // 5
        d.line((x, y0, x, y1), fill=(150, 158, 172, 255), width=1)
    d.rectangle((x0, y0, x1, y1), outline=(120, 128, 142), width=2)
    d.rounded_rectangle((36, S - 13, 60, S - 5), 2, fill=(120, 206, 184, 255))    # Namensschild
    d.rectangle((x1 - 1, 42, x1 + 5, 52), fill=(180, 188, 196, 255), outline=(110, 118, 130, 255))  # Riegel
    im.convert("RGB").save(SPR / f"wall_k11_cage_{name}.png")


def scale_display():
    """Anzeige der Waage ohne Zahl: die Ziffern leuchten im Spiel als 3D-Modelle davor."""
    W, H = 192, 80
    im = Image.new("RGB", (W, H), (214, 220, 228))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, W - 1, H - 1), outline=(110, 118, 130), width=4)
    d.rectangle((10, 9, W - 11, H - 10), fill=(14, 34, 26), outline=(60, 70, 66), width=2)
    # "kg" in groben Leuchtpunkten, passend zu den Ziffern
    font = {"k": ["1..1", "1.1.", "11..", "1.1.", "1..1"], "g": [".111", "1..1", ".111", "...1", "111."]}
    s = 5
    for n, ch in enumerate("kg"):
        for r, row in enumerate(font[ch]):
            for c, v in enumerate(row):
                if v == "1":
                    x, y = 134 + n * 24 + c * s, 34 + (r + n) * s
                    d.rectangle((x, y, x + s - 1, y + s - 1), fill=(120, 255, 160))
    im.save(SPR / "wall_k11_scale.png")


def belts():
    """Laufbaender: dezente Pfeile zeigen die Laufrichtung (Bildoberkante = Fahrtrichtung)."""
    base = Image.open(SPR / "tex_k11_belt.png").convert("RGB")
    for name, up, col in (("fast", True, (92, 150, 118)), ("slow", False, (164, 112, 78))):
        im = Image.new("RGB", (32, 32), (52, 56, 64))
        d = ImageDraw.Draw(im)
        d.rectangle((0, 0, 1, 31), fill=base.getpixel((0, 8)))
        d.rectangle((30, 0, 31, 31), fill=base.getpixel((0, 8)))
        for y in range(0, 32, 8):
            d.line((2, y, 29, y), fill=(44, 48, 56))
        for x in range(6, 26):                            # ein breiter Winkel je Kachel
            k = abs(x - 15.5)
            for t in range(5):
                y = int((8 + k * 0.9 + t) if up else (23 - k * 0.9 - t))
                im.putpixel((x, y % 32), col)
        im.save(SPR / f"tex_k11_belt_{name}.png")


if __name__ == "__main__":
    signs()
    open_door()
    cage("a", "prop_k11_catface_a.png")
    cage("b", "prop_k11_catface_b.png")
    cage("c", "prop_k11_catface_c.png")
    cage("eyes", eyes=True)
    cage("empty")
    scale_display()
    belts()
