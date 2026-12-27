"""Zeichnet die Bilder der Pfotenparty: Minispiel-Tor, heisse Kartoffel, Blitzer, Tempo-Schilder und Katzenpolizei.
Aufruf ohne Argumente."""
import math
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

from fight_art import body, draw
from fight_art.poses import P

OUT = Path(__file__).resolve().parents[1] / "sd_games_examples" / "lola_kart" / "sprites"
SS = 4  # vierfach zeichnen, dann verkleinern: glatte Kanten


def canvas(w, h):
    im = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def box(d, x0, y0, x1, y1, r, col):
    d.rounded_rectangle([v * SS for v in (x0, y0, x1, y1)], r * SS, fill=col)


def dot(d, x, y, rx, ry, col):
    d.ellipse([(x - rx) * SS, (y - ry) * SS, (x + rx) * SS, (y + ry) * SS], fill=col)


def poly(d, pts, col):
    d.polygon([(x * SS, y * SS) for x, y in pts], fill=col)


def save(im, name, w, h):
    im.resize((w, h), Image.LANCZOS).save(OUT / name)
    print(name, w, h)


def gate():
    """Kratzbaum-Tor mit Katzenohren; der Fluegel in der Mitte ist zu und traegt eine Pfote."""
    w, h = 256, 150
    im, d = canvas(w, h)
    rope, rope_dk, plush, plush_dk = (222, 186, 132), (190, 148, 94), (240, 74, 155), (168, 31, 102)
    for x in (30, 226):
        poly(d, [(x - 24, 34), (x - 16, 4), (x - 2, 26)], plush_dk)
        poly(d, [(x + 24, 34), (x + 16, 4), (x + 2, 26)], plush_dk)
        box(d, x - 13, 30, x + 13, 146, 4, rope)
        for y in range(38, 142, 9):
            box(d, x - 13, y, x + 13, y + 3, 1, rope_dk)
        box(d, x - 26, 22, x + 26, 42, 10, plush_dk)
        box(d, x - 26, 20, x + 26, 37, 9, plush)
        box(d, x - 24, 138, x + 24, 150, 5, plush_dk)
    box(d, 44, 54, 212, 142, 10, (138, 86, 48))
    box(d, 48, 58, 208, 138, 8, (204, 146, 94))
    for x in range(74, 206, 26):
        box(d, x, 58, x + 3, 138, 1, (178, 118, 70))
    dot(d, 128, 108, 22, 17, (255, 255, 255))
    for dx, dy in ((-24, -18), (-9, -29), (9, -29), (24, -18)):
        dot(d, 128 + dx, 108 + dy, 8, 10, (255, 255, 255))
    save(im, "prop_party_gate.png", w, h)


def potato():
    """Dampfende Kartoffel mit Schnurrbart-Grinsen und gluehenden Backen."""
    w = h = 96
    im, d = canvas(w, h)
    for x, y in ((34, 14), (50, 8), (64, 16)):
        for k in range(6):
            dot(d, x + math.sin(k * 1.2) * 4, y + k * 4, 4, 4, (255, 255, 255, 150))
    dot(d, 48, 62, 36, 29, (120, 62, 24))
    dot(d, 48, 60, 34, 27, (232, 150, 62))
    dot(d, 40, 50, 20, 13, (248, 180, 92))
    for x, y in ((24, 66), (66, 44), (60, 78)):
        dot(d, x, y, 3, 2, (170, 98, 40))
    for s in (-1, 1):
        dot(d, 48 + s * 13, 58, 7, 8, (255, 255, 255))
        dot(d, 48 + s * 11, 60, 3.6, 4.6, (27, 31, 68))
        dot(d, 48 + s * 22, 69, 6, 4, (240, 84, 60))
    d.arc([39 * SS, 62 * SS, 57 * SS, 77 * SS], 15, 165, fill=(90, 34, 20), width=3 * SS)
    save(im, "prop_party_potato.png", w, h)


def pin():
    """Pinker Kartenpin mit weisser Pfote: zeigt das Minispiel-Tor auf der Karte, auf der Strecke und in Hinweisen."""
    w = h = 64
    im, d = canvas(w, h)
    poly(d, [(12, 36), (52, 36), (32, 63)], (255, 255, 255))
    dot(d, 32, 26, 25, 25, (255, 255, 255))
    poly(d, [(16, 36), (48, 36), (32, 58)], (240, 74, 155))
    dot(d, 32, 26, 21, 21, (240, 74, 155))
    dot(d, 32, 32, 9.5, 7.5, (255, 255, 255))
    for dx, dy in ((-11, -7), (-4, -12), (4, -12), (11, -7)):
        dot(d, 32 + dx, 30 + dy, 3.4, 4.4, (255, 255, 255))
    save(im, "prop_party_pin.png", w, h)


def wrench():
    """Schraubenschluessel mit Pflaster, dazu zwei fliegende Muttern: Das Gaspedal klemmt."""
    w = h = 96
    im, d = canvas(w, h)
    ink, tin, light = (27, 31, 68), (176, 188, 206), (222, 230, 240)
    layer, l = canvas(w, h)
    box(l, 39, 26, 57, 74, 7, ink); dot(l, 48, 24, 21, 21, ink); dot(l, 48, 74, 16, 16, ink)
    box(l, 43, 26, 53, 74, 4, tin); dot(l, 48, 24, 17, 17, tin); dot(l, 48, 74, 12, 12, tin)
    box(l, 43, 26, 46, 74, 1, light)
    box(l, 41, 0, 55, 22, 3, ink); l.rectangle([v * SS for v in (44, 0, 52, 19)], fill=(0, 0, 0, 0))
    dot(l, 48, 74, 6, 6, ink)
    box(l, 36, 44, 60, 54, 4, (250, 206, 150)); box(l, 44, 45, 52, 53, 1, (255, 236, 206))
    layer = layer.rotate(35, Image.BICUBIC)
    im.alpha_composite(layer)
    d = ImageDraw.Draw(im)
    for x, y in ((18, 26), (80, 62)):
        poly(d, [(x + math.cos(a * math.tau / 6) * 11, y + math.sin(a * math.tau / 6) * 11) for a in range(6)], ink)
        poly(d, [(x + math.cos(a * math.tau / 6) * 8, y + math.sin(a * math.tau / 6) * 8) for a in range(6)], (255, 206, 54))
        dot(d, x, y, 3.4, 3.4, ink)
    save(im, "prop_party_wrench.png", w, h)


def smoke():
    """Graues Qualmwoelkchen."""
    w = h = 64
    im, d = canvas(w, h)
    puffs = ((22, 36, 15), (40, 38, 16), (31, 24, 15), (45, 24, 10))
    for x, y, r in puffs:
        dot(d, x, y, r, r, (70, 72, 92, 210))
    for x, y, r in puffs:
        dot(d, x - 1, y - 2, r - 3, r - 3, (128, 132, 152, 230))
    dot(d, 27, 21, 7, 6, (170, 174, 190, 230))
    save(im, "prop_party_smoke.png", w, h)


def bin_():
    """Falscher Fang des Wolllassos: verdutzte Muelltonne mit Fischgraete."""
    w, h = 96, 112
    im, d = canvas(w, h)
    ink, green, dark = (27, 31, 68), (70, 170, 96), (44, 128, 70)
    poly(d, [(66, 24), (84, 2), (90, 8), (74, 30)], ink); poly(d, [(68, 24), (84, 6), (87, 9), (73, 28)], (240, 244, 250))
    poly(d, [(12, 34), (84, 34), (76, 108), (20, 108)], ink)
    poly(d, [(17, 38), (79, 38), (72, 104), (24, 104)], green)
    for x in (30, 45, 60):
        box(d, x, 78, x + 6, 100, 3, dark)
    box(d, 6, 22, 90, 40, 8, ink); box(d, 10, 26, 86, 36, 5, dark)
    box(d, 38, 14, 58, 26, 5, ink)
    for x in (35, 61):
        dot(d, x, 56, 10, 11, ink); dot(d, x, 56, 7.5, 8.5, (255, 255, 255)); dot(d, x + 1, 58, 3.4, 4, ink)
    dot(d, 48, 73, 5, 4, ink)
    save(im, "prop_lasso_bin.png", w, h)


# ===== Katzenpolizei =====

NAVY, NAVY_DK, GOLD, CREAM = (44, 62, 122), (30, 42, 88), (255, 206, 54), (246, 222, 188)
# Erlaubtes Tempo auf den Schildern: je Geschwindigkeitsklasse drei, siehe party/police.lua
LIMITS = (60, 70, 80, 90, 110, 130, 150, 180)


def trap(on):
    """Blitzer: Kasten auf einem Pfosten, mit Katzenohren und Schnurrhaaren. on = er blitzt gerade."""
    w, h = 128, 176
    im, d = canvas(w, h)
    ink, body_, dk = (40, 34, 56), (150, 160, 182), (112, 120, 146)
    if on:
        for i in range(12):
            a = i * math.tau / 12
            r = 62 if i % 2 else 50
            poly(d, [(64 + math.cos(a - 0.12) * 20, 64 + math.sin(a - 0.12) * 20), (64 + math.cos(a) * r, 64 + math.sin(a) * r), (64 + math.cos(a + 0.12) * 20, 64 + math.sin(a + 0.12) * 20)], (255, 240, 150))
    box(d, 54, 100, 74, 172, 3, ink)
    box(d, 57, 100, 71, 170, 2, dk)
    for y in range(112, 168, 18):
        box(d, 57, y, 71, y + 9, 0, (250, 206, 60))
    box(d, 42, 164, 86, 175, 5, ink)
    for s in (-1, 1):
        poly(d, [(64 + s * 38, 42), (64 + s * 33, 8), (64 + s * 8, 32)], ink)
        poly(d, [(64 + s * 33, 38), (64 + s * 30, 17), (64 + s * 14, 33)], body_)
        poly(d, [(64 + s * 30, 34), (64 + s * 28, 23), (64 + s * 19, 32)], (240, 130, 160))
    box(d, 20, 28, 108, 106, 16, ink)
    box(d, 24, 32, 104, 102, 13, dk)
    box(d, 24, 32, 104, 94, 13, body_)
    box(d, 30, 35, 98, 40, 2, (190, 198, 216))
    for s in (-1, 1):                                            # zwei Linsen als Augen
        dot(d, 64 + s * 18, 60, 15, 15, ink)
        dot(d, 64 + s * 18, 60, 12, 12, (255, 252, 214) if on else (62, 78, 128))
        dot(d, 64 + s * 18, 60, 3.4 if on else 5, 10 if on else 8, (255, 196, 40) if on else (20, 22, 44))
        dot(d, 64 + s * 18 - 5, 54, 3, 3, (255, 255, 255))
        for k in (-1, 0, 1):
            d.line([(64 + s * 20) * SS, (82 + k * 2) * SS, (64 + s * 46) * SS, (82 + k * 6) * SS], fill=ink, width=2 * SS)
    poly(d, [(58, 76), (70, 76), (64, 83)], (240, 110, 140))
    d.arc([52 * SS, 78 * SS, 64 * SS, 92 * SS], 0, 160, fill=ink, width=3 * SS)
    d.arc([64 * SS, 78 * SS, 76 * SS, 92 * SS], 20, 180, fill=ink, width=3 * SS)
    save(im, "prop_party_blitz_on.png" if on else "prop_party_blitz.png", w, h)


def sign(limit):
    """Tempo-Schild mit Katzenohren"""
    w, h = 96, 144
    im, d = canvas(w, h)
    ink = (40, 34, 56)
    box(d, 43, 80, 53, 143, 2, ink)
    box(d, 45, 80, 51, 142, 1, (196, 202, 216))
    for s in (-1, 1):
        poly(d, [(48 + s * 44, 38), (48 + s * 38, 2), (48 + s * 10, 16)], ink)
        poly(d, [(48 + s * 39, 34), (48 + s * 35, 10), (48 + s * 15, 19)], (222, 44, 56))
    dot(d, 48, 52, 46, 46, ink)
    dot(d, 48, 52, 43, 43, (222, 44, 56))
    dot(d, 48, 52, 32, 32, (255, 255, 255))
    font = ImageFont.truetype(str(Path(__file__).with_name("fonts") / "LilitaOne.ttf"), (40 if limit < 100 else 32) * SS)
    d.text((48 * SS, 52 * SS), str(limit), font=font, fill=ink, anchor="mm")
    save(im, f"prop_party_tempo_{limit}.png", w, h)


def police(frame):
    """Polizeikatze mit Winkerkelle; das Blaulicht auf der Muetze blinkt (zwei Bilder)."""
    face, unit, pivot = body.head_image("snuggles")
    warm = ImageChops.multiply(face.convert("RGB"), Image.new("RGB", face.size, (255, 226, 186)))
    warm.putalpha(face.getchannel("A"))
    body._heads["police"] = warm, unit, pivot
    body.LOOK["police"] = dict(fur=NAVY, dark=NAVY_DK, belly=None, arm=NAVY, hand=CREAM, leg=NAVY_DK, foot=(40, 34, 46), sash=(30, 28, 40))
    wave = 0 if frame == 1 else 9
    fig = body.Body("police", P(hip=(0, 25), lean=2, fh=(-14, 3), bh=(17, 17 + wave / 2), ff=(8, 0), bf=(-9, 0), tail=wave / 2, head=wave / 3))
    fig.draw()
    sh = fig.sh
    hx, hy = fig.spots["bh"]
    sh.part(draw.tube([(hx, hy), (hx + 5, hy + 13)], [2, 2]), (245, 245, 245), shade=0.8)      # Winkerkelle
    disc = (hx + 9 + wave / 4, hy + 24)
    sh.part([draw.ellipse(*disc, 12, 12)], (255, 255, 255), [([draw.ellipse(*disc, 9, 9)], (222, 44, 56))])
    chest = (4, 45)
    for y in (0, -8):                                            # Knoepfe und Stern
        sh.part([draw.ellipse(chest[0] + 3, chest[1] + y - 6, 1.6, 1.6)], GOLD, edge=0.8, shade=0)
    sh.flash(chest[0] - 5, chest[1] - 4, 4.6, GOLD, 5)
    x, y = 2, 91                                                  # Muetze
    sh.part([[(x - 21, y - 2), (x - 26, y + 10), (x - 12, y + 18), (x + 14, y + 18), (x + 28, y + 11), (x + 21, y - 2)]], NAVY)
    sh.part(draw.tube([(x - 20, y - 1), (x, y - 3), (x + 21, y - 1)], [3.4, 3.6, 3.4]), NAVY_DK)
    sh.part([draw.ellipse(x + 15, y - 6, 13, 3.6, -8)], (30, 28, 40), shade=0.8)
    sh.flash(x + 3, y + 8, 6.4, GOLD, 5)
    lit = (90, 190, 255) if frame == 1 else (40, 90, 210)
    if frame == 1:
        sh.glow([draw.ellipse(x + 1, y + 24, 19, 15)], (120, 205, 255), 110)
    sh.part([[(x - 7, y + 19), (x - 6, y + 27), (x - 2, y + 30), (x + 4, y + 30), (x + 8, y + 27), (x + 9, y + 19)]], lit, [([draw.ellipse(x - 2, y + 26, 2, 3)], (235, 250, 255))])
    im = sh.im.resize((round(draw.W * 1.5 / draw.S), round(draw.H * 1.5 / draw.S)), Image.LANCZOS)
    feet = -draw.X0 * 1.5, draw.Y1 * 1.5
    im = im.crop((round(feet[0] - 80), round(feet[1] - 190), round(feet[0] + 80), round(feet[1] + 8)))
    im.save(OUT / f"prop_party_police_{frame}.png")


if __name__ == "__main__":
    gate()
    pin()
    potato()
    wrench()
    smoke()
    bin_()
    trap(False)
    trap(True)
    for kmh in LIMITS:
        sign(kmh)
    police(1)
    police(2)
