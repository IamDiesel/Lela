"""Baut die Zweitskins der Fahrer aus den Originalen: Kopf, Fell und Gesicht bleiben, nur die Kleidung wechselt.

Eingang:  sd_games_examples/lola_kart/sprites/drv_<id>[_<winkel>].png        (Originale, werden nie veraendert)
          tools/costume_parts/drv_<id>_skin[_<winkel>].png                   (Kostuemvorlagen fuer Kleidung und Huete)
Ausgang:  sd_games_examples/lola_kart/sprites/drv_<id>_skin[_<winkel>].png

Je Winkel legt eine Tabelle fest, wo der Kopf des Originals endet (NECK) und wo der Kragen der Vorlage sitzt (COLLAR).
Der Kopf wird dort ausgeschnitten und auf den angezogenen Koerper gesetzt. Zubehoer wird danach aufgelegt.
Aufruf:   python tools/build_costume_skins.py [--sprites ORDNER --parts ORDNER --out ORDNER]
"""

import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
ANGLES = ["", "_soft", "_turn", "_drift", "_side", "_front_turn", "_front"]   # von hinten bis von vorn
W, H = 112, 96
SS = 6                                                                        # Ueberabtastung beim Zeichnen


# ---------------------------------------------------------------- Werkzeuge

def load(path):
    return np.array(Image.open(path).convert("RGBA")).astype(np.int16)


def channels(a):
    return a[..., 0], a[..., 1], a[..., 2], a[..., 3] > 0


def shift(a, dx, dy):
    """Verschiebt ein Bild um ganze Pixel, der Rand wird durchsichtig."""
    out = np.zeros_like(a)
    dx, dy = int(round(dx)), int(round(dy))
    sy0, sy1 = max(0, -dy), min(H, H - dy)
    sx0, sx1 = max(0, -dx), min(W, W - dx)
    out[sy0 + dy:sy1 + dy, sx0 + dx:sx1 + dx] = a[sy0:sy1, sx0:sx1]
    return out


def keep(a, mask):
    out = a.copy()
    out[~mask] = 0
    return out


def over(base, top):
    """Legt top auf base (mit Alphakanal)."""
    b = Image.fromarray(base.astype(np.uint8), "RGBA")
    b.alpha_composite(Image.fromarray(top.astype(np.uint8), "RGBA"))
    return np.array(b).astype(np.int16)


def above_line(p, q):
    """Maske: alles oberhalb der Geraden durch p und q."""
    yy, xx = np.mgrid[0:H, 0:W]
    return yy < p[1] + (q[1] - p[1]) * (xx - p[0]) / (q[0] - p[0])


def largest(mask):
    """Groesste zusammenhaengende Flaeche (Pfoten und Schwanzspitze fallen damit weg)."""
    seen, best = np.zeros_like(mask), []
    for y, x in zip(*np.nonzero(mask)):
        if seen[y, x]:
            continue
        seen[y, x] = True
        stack, comp = [(y, x)], []
        while stack:
            cy, cx = stack.pop()
            comp.append((cy, cx))
            for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                if 0 <= ny < H and 0 <= nx < W and mask[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    stack.append((ny, nx))
        if len(comp) > len(best):
            best = comp
    out = np.zeros_like(mask)
    for y, x in best:
        out[y, x] = True
    return out


class Pen:
    """Zeichnet in Sprite-Koordinaten mit Kantenglaettung."""

    def __init__(self):
        self.im = Image.new("RGBA", (W * SS, H * SS), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def _p(self, pts):
        return [(x * SS, y * SS) for x, y in pts]

    def poly(self, pts, fill):
        self.d.polygon(self._p(pts), fill=fill)

    def line(self, pts, fill, w):
        self.d.line(self._p(pts), fill=fill, width=int(w * SS), joint="curve")

    def disc(self, x, y, r, fill, ry=None):
        ry = ry or r
        self.d.ellipse(((x - r) * SS, (y - ry) * SS, (x + r) * SS, (y + ry) * SS), fill=fill)

    def ring(self, x, y, r, col, w, ry=None):
        ry = ry or r
        self.d.ellipse(((x - r) * SS, (y - ry) * SS, (x + r) * SS, (y + ry) * SS), outline=col, width=int(w * SS))

    def done(self):
        return np.array(self.im.resize((W, H), Image.Resampling.BOX)).astype(np.int16)


# ---------------------------------------------------------------- Masstabellen (Reihenfolge wie ANGLES)
# NECK: Schnittlinie unter dem Kopf des Originals (zwei Punkte) und Halsmitte.  COLLAR: Kragenmitte der Vorlage.

def flat(y):
    return (0, y), (100, y)


NECK = {
    "lola": [(flat(38), 50), (flat(40), 53.5), (flat(39), 61), (flat(40), 56), (((38, 39), (66, 43.5)), 52), (flat(41), 55), (flat(40.5), 50)],
    "snuggles": [(flat(33), 50), (flat(33), 57.5), (((48, 33.5), (72, 38)), 60), (((42, 34), (66, 39)), 54), (((38, 40), (62, 42)), 51), (flat(41), 55), (flat(40), 53)],
    "fox": [(flat(35), 50), (flat(35), 58), (((46, 36), (76, 40)), 60), (((41, 36), (72, 40)), 55), (((38, 40), (62, 44)), 51), (flat(43), 55), (flat(42), 51)],
    "orange": [(flat(33), 51.5), (flat(33), 59.5), (((48, 33.5), (72, 38.5)), 60.5), (((42, 34), (68, 39)), 55), (((39, 39), (63, 42)), 52), (flat(40.5), 55), (flat(39.5), 51)],
    "baby": [(flat(40), 55.5), (flat(40), 49.5), (flat(40.5), 51), (flat(40.5), 45), (flat(46), 47), (flat(48), 48), (flat(43.5), 56)],
    "peng_m": [(flat(35), 56), (flat(35), 55.5), (((40, 34), (70, 38)), 56), (((40, 35), (66, 38)), 54), (((32, 34), (62, 38)), 49), (flat(37), 50), (flat(35.5), 56.5)],
    "peng_f": [(flat(34), 56), (flat(34), 53), (((46, 34), (76, 38)), 60), (((42, 36), (66, 39)), 56), (((34, 37), (60, 38.5)), 49), (flat(38), 50), (flat(38), 56.5)],
    "girl": [(flat(49), 55.5), (flat(49), 50), (flat(49), 50), (flat(49), 50), (flat(49), 47), (flat(48), 54), (flat(48), 54)],
}
COLLAR = {
    "lola": [(56, 45.5), (48.5, 45.5), (48.5, 45.5), (47.5, 45.5), (44, 45.5), (49, 45.5), (56, 45.5)],
    "snuggles": [(52, 45.5), (48, 45.5), (48, 45.5), (47, 46), (43, 46), (48, 46), (56, 46)],
    "fox": [(58, 43), (50, 43), (50, 43.5), (50, 43.5), (47, 44.5), (50, 44.5), (57, 44.5)],
    "orange": [(56, 44), (48.5, 44), (48.5, 44.5), (48.5, 44.5), (44.5, 45), (47.5, 45), (55, 45)],
    "baby": [(56, 44.5), (49, 44.5), (49, 44.5), (49, 44.5), (49, 45.5), (53, 46), (56, 46)],
    "peng_m": [(56, 41.5), (49, 41.5), (50, 42), (50, 42), (48, 42), (48, 42.5), (56, 42.5)],
    "peng_f": [(56, 41), (47.5, 41), (49.5, 41.5), (49, 41.5), (46.5, 41.5), (49, 42), (56, 42)],
    "girl": [(56, 51), (52, 51), (51, 51), (51, 51), (48, 50.5), (57, 50), (52, 50)],
}


# ---------------------------------------------------------------- Farbmasken

def is_scarf(did, a):
    """Halstuch oder Halsband des Originals: gehoert zur alten Kleidung und wird nicht mitgenommen."""
    r, g, b, on = channels(a)
    if did == "snuggles":
        return on & (b - r > 60)
    if did == "fox":
        return on & (g - r > 15)
    if did == "orange":
        return on & (r - g > 90) & (g < 95) & (abs(g - b) < 40)
    if did == "baby":
        return on & (b - g > 28) & (b - r > -5) & (np.mgrid[0:H, 0:W][0] > 36)
    if did == "peng_m":
        return on & (b - r > 70) & (np.mgrid[0:H, 0:W][0] > 32)
    if did == "peng_f":
        y = np.mgrid[0:H, 0:W][0]
        return on & (y > 31) & ((g - r > 25) | ((r - g > 90) & (b > 80)))
    if did == "girl":
        return on & (((g - r > 12) & (b - r > 0)) | (b - g > 14))
    return np.zeros((H, W), bool)


def cut_head(did, ai, a):
    (p, q), _ = NECK[did][ai]
    return keep(a, largest((a[..., 3] > 0) & above_line(p, q) & ~is_scarf(did, a)))


# ---------------------------------------------------------------- Zubehoer je Figur

def helmet(ai, cx, cy):
    """Glashelm: heller Rand, zarter Schimmer, Glanzlicht. Fell und Gesicht bleiben gut zu sehen."""
    p = Pen()
    rx = ry = 20.5 if ai >= 5 else 18.5            # von vorn sind die Ohren breiter
    p.disc(cx, cy, rx, (190, 235, 240, 34), ry)
    p.ring(cx, cy, rx, (190, 232, 232, 235), 1.3, ry)
    p.ring(cx, cy, rx - 1.2, (235, 255, 255, 90), 0.9, ry - 1.2)
    p.line([(cx + 8, cy - 13), (cx + 12, cy - 9), (cx + 13.4, cy - 5)], (255, 255, 255, 220), 1.7)
    p.disc(cx + 5, cy - 14.4, 1.1, (255, 255, 255, 220))
    return p.done()


def tophat(skin):
    r, g, b, on = channels(skin)
    y = np.mgrid[0:H, 0:W][0]
    dark = on & (np.maximum(np.maximum(r, g), b) < 74)
    gold = on & (r - b > 60) & (r > 90)
    hat = largest((dark | gold) & (y < 27))
    xs = np.nonzero(hat.any(axis=0))[0]
    x = np.mgrid[0:H, 0:W][1]
    shine = on & (y < 17) & (x >= xs.min()) & (x <= xs.max()) & (np.maximum(r, b) < 190)   # Glanzstreifen auf dem Filz
    halo = (g > r + 7) & (g > 50)                                                       # gruener Rand der Vorlage
    return keep(skin, (hat | shine) & ~halo)


GOGGLE = (96, 62, 40, 255)


def goggles(ai, cx, top):
    """Lederriemen mit Schutzbrille auf der Stirn. cx = Kopfmitte, top = Hoehe der Stirn."""
    p = Pen()
    if ai <= 1:                                   # von hinten nur der Riemen mit Schnalle
        s = 0 if ai == 0 else 0.6
        p.line([(cx - 12.5, top + 4 + s), (cx, top + 6), (cx + 12.5, top + 4 - s)], (60, 38, 26, 255), 3.2)
        p.line([(cx - 12.5, top + 4 + s), (cx, top + 6), (cx + 12.5, top + 4 - s)], GOGGLE, 1.9)
        p.disc(cx, top + 6, 1.7, (214, 170, 70, 255))
        return p.done()
    if ai <= 4:                                   # von der Seite: Riemen und ein Glas
        gx = cx + (8.5 if ai < 4 else 7.5)
        p.line([(cx - 11.5, top + 6), (cx - 3, top + 4.5), (gx, top + 1.5)], (60, 38, 26, 255), 3.2)
        p.line([(cx - 11.5, top + 6), (cx - 3, top + 4.5), (gx, top + 1.5)], GOGGLE, 1.9)
        lens = [(gx, top + 1.2, 3.4)]
    else:
        o = -1.5 if ai == 5 else 0
        p.line([(cx - 12.5, top + 3), (cx, top + 1), (cx + 12.5, top + 3)], (60, 38, 26, 255), 3.0)
        lens = [(cx - 5 - o, top + 1.4, 4.1), (cx + 5 - o, top + 1.4, 4.1)]
    for x, y, r in lens:
        p.disc(x, y, r, (62, 40, 28, 255), r * 0.86)
        p.disc(x, y, r - 0.8, (206, 160, 70, 255), (r - 0.8) * 0.86)
        p.disc(x, y, r - 1.5, (120, 200, 226, 255), (r - 1.5) * 0.86)
        p.disc(x - 0.8, y - 0.7, 0.8, (240, 252, 255, 255))
    return p.done()


def navy(skin):
    """Muetze der Bandit-Vorlage."""
    r, g, b, on = channels(skin)
    y = np.mgrid[0:H, 0:W][0]
    m = on & (b - r > 6) & (r < 110) & (y < 27)
    return keep(skin, m)


def red_band(skin, ymax):
    r, g, b, on = channels(skin)
    y = np.mgrid[0:H, 0:W][0]
    m = on & (r - g > 82) & (r - b > 60) & (g < 105) & (y < ymax)
    return keep(skin, m)


GOLD, GOLD_D, GOLD_L = (236, 184, 52, 255), (140, 92, 20, 255), (255, 232, 140, 255)


def imperial_crown(ai, cx, base, tilt=0.0):
    """Kaiserkrone nach dem Vorbild der achteckigen Reichskrone: Platten, Edelsteine, Buegel und Stirnkreuz."""
    p = Pen()
    front = {0: 0, 1: 0.25, 2: 0.7, 3: 0.8, 4: 1.0, 5: 0.45, 6: 0}[ai]      # wie weit die Stirnplatte zur Seite zeigt

    def at(x, y):                                   # leicht mit dem Kopf neigen
        return cx + x - tilt * y, base - y + tilt * x

    def poly(pts, col):
        p.poly([at(*q) for q in pts], col)

    def disc(x, y, r, col):
        qx, qy = at(x, y)
        p.disc(qx, qy, r, col)

    # Rote Samthaube und Buegel dahinter
    poly([(-7.5, 5), (-6, 9), (0, 11), (6, 9), (7.5, 5)], (150, 24, 44, 255))
    p.line([at(-8, 6), at(-5, 11.2), at(0, 13), at(5, 11.2), at(8, 6)], GOLD_D, 2.5)
    p.line([at(-8, 6), at(-5, 11.2), at(0, 13), at(5, 11.2), at(8, 6)], GOLD, 1.5)
    for x in (-5, -2.5, 0, 2.5, 5):
        disc(x, 11.2 if abs(x) == 5 else 12.6, 0.5, (250, 250, 250, 255))
    # Platten mit runden Oberkanten
    for x, w, h in ((-7.2, 2.7, 6.8), (7.2, 2.7, 6.8), (0, 4.9, 8.4)):
        for grow, col in ((0.7, GOLD_D), (0, GOLD)):
            poly([(x - w - grow, -0.6 - grow), (x + w + grow, -0.6 - grow), (x + w + grow, h - w * 0.5), (x - w - grow, h - w * 0.5)], col)
            qx, qy = at(x, h - w * 0.55)
            p.disc(qx, qy, w + grow, col, w * 0.72 + grow)
    poly([(-9.6, -0.6), (9.6, -0.6), (9.6, 0.5), (-9.6, 0.5)], GOLD_L)
    # Edelsteine: Saphir und Rubin auf der Mittelplatte, Perlen am Rand
    disc(0, 4.6, 1.6, (30, 86, 200, 255)); disc(-0.4, 5.1, 0.5, (190, 220, 255, 255))
    for x, y in ((-3, 2.0), (3, 2.0), (-3, 6.6), (3, 6.6)):
        disc(x, y, 0.9, (206, 28, 52, 255))
    for x in (-7.2, 7.2):
        disc(x, 4.6, 1.1, (28, 150, 90, 255)); disc(x, 1.9, 0.8, (206, 28, 52, 255))
    # Stirnkreuz: steht vorn, wandert in der Seitenansicht also nach rechts
    kx, ky = front * 7.0, 9.6 if ai else 12.6
    for grow, col in ((0.6, GOLD_D), (0, GOLD_L)):
        poly([(kx - 0.75 - grow, ky - grow), (kx + 0.75 + grow, ky - grow), (kx + 0.75 + grow, ky + 5.4 + grow), (kx - 0.75 - grow, ky + 5.4 + grow)], col)
        poly([(kx - 2.3 - grow, ky + 2.4 - grow), (kx + 2.3 + grow, ky + 2.4 - grow), (kx + 2.3 + grow, ky + 3.8 + grow), (kx - 2.3 - grow, ky + 3.8 + grow)], col)
    disc(kx, ky + 3.1, 0.7, (206, 28, 52, 255))
    return p.done()


def orb(x, y, r=4.0):
    """Reichsapfel: goldene Kugel mit Band und Kreuz."""
    p = Pen()
    p.line([(x, y - r - 4.6), (x, y - r + 0.5)], GOLD_D, 2.4)
    p.line([(x - 2.2, y - r - 3), (x + 2.2, y - r - 3)], GOLD_D, 2.4)
    p.disc(x, y, r + 0.6, GOLD_D)
    p.disc(x, y, r, GOLD)
    p.disc(x - 1.2, y - 1.3, r * 0.36, GOLD_L)
    p.line([(x - r, y), (x + r, y)], (176, 32, 48, 255), 1.1)
    p.line([(x, y - r), (x, y)], (176, 32, 48, 255), 1.1)
    p.line([(x, y - r - 4.2), (x, y - r + 0.4)], GOLD_L, 1.2)
    p.line([(x - 1.8, y - r - 3), (x + 1.8, y - r - 3)], GOLD_L, 1.2)
    return p.done()


def sceptre(x, y, dx, dy):
    """Zepter: goldener Stab mit Eichelknauf. Von der Hand (x, y) zur Spitze (x+dx, y+dy)."""
    p = Pen()
    tx, ty = x + dx, y + dy
    bx, by = x - dx * 0.22, y - dy * 0.22
    p.line([(bx, by), (tx, ty)], GOLD_D, 2.6)
    p.line([(bx, by), (tx, ty)], GOLD, 1.4)
    p.disc(x + dx * 0.55, y + dy * 0.55, 1.5, GOLD_L)
    p.disc(tx, ty, 2.9, GOLD_D, 3.3)
    p.disc(tx, ty, 2.2, GOLD, 2.6)
    p.disc(tx, ty, 1.1, (206, 28, 52, 255))
    p.disc(tx, ty - 3.6, 1.0, GOLD_L)
    return p.done()


# ---------------------------------------------------------------- Figuren

def dress(did, ai, orig, skin):
    """Angezogener Koerper der Vorlage + Kopf des Originals. Liefert auch die Verschiebung des Kopfs."""
    (_, _), nx = NECK[did][ai]
    (p, q), _ = NECK[did][ai]
    ny = p[1] + (q[1] - p[1]) * (nx - p[0]) / (q[0] - p[0])
    sx, sy = COLLAR[did][ai]
    dx, dy = round(sx - nx), round(sy - ny)
    yy = np.mgrid[0:H, 0:W][0]
    body = keep(skin, (skin[..., 3] > 0) & (yy >= sy - 1.5))
    return body, shift(cut_head(did, ai, orig), dx, dy), dx, dy


def head_box(head):
    ys, xs = np.nonzero(head[..., 3] > 0)
    return xs.min(), ys.min(), xs.max(), ys.max()


def lola(ai, o, s):
    body, head, _, _ = dress("lola", ai, o, s)
    x0, y0, x1, y1 = head_box(head)
    return over(over(body, head), helmet(ai, (x0 + x1 + 1) / 2, (y0 + y1) / 2 + 1))


def snuggles(ai, o, s):
    body, head, _, _ = dress("snuggles", ai, o, s)
    x0, y0, x1, y1 = head_box(head)
    hat = tophat(s)
    hx0, _, hx1, hy1 = head_box(hat)
    cx = (x0 + x1) / 2 - {2: 3, 3: 3, 4: 1}.get(ai, 0)
    cx += 2 if ai == 4 else 0
    return over(over(body, head), shift(hat, cx - (hx0 + hx1) / 2, y0 + (13 if ai == 4 else 9) - hy1))


def fox(ai, o, s):
    body, head, _, _ = dress("fox", ai, o, s)
    x0, y0, x1, y1 = head_box(head)
    cx = (x0 + x1 + 1) / 2 - {2: 3.5, 3: 3.5, 4: 2}.get(ai, 0)
    return over(over(body, head), goggles(ai, cx, y0 + 9.5))


def orange(ai, o, s):
    body, head, dx, dy = dress("orange", ai, o, s)
    r, g, b, on = channels(body)
    fur = on & (r - b > 50)                                    # Fell der Vorlage auf den Ton des Originals bringen
    for c, k in enumerate((1.09, 1.03, 0.84)):
        body[..., c][fur] = np.clip(body[..., c][fur] * k, 0, 255)
    x0, y0, x1, _ = head_box(head)
    ref = keep(s, largest((s[..., 3] > 0) & above_line(*flat(43))))
    sx0, sy0, sx1, _ = head_box(ref)
    out = over(over(body, head), shift(navy(s), x1 - sx1 + (-1 if ai in (0, 5) else 0), y0 - sy0))
    return over(out, mask(ai, head, dx, dy))


# Augen des Originals: Darum herum liegt die Maske, die Augen selbst bleiben frei
ORANGE_EYES = [[], [], [(70.5, 27.6)], [(65.0, 27.6)], [(58.0, 28.0)], [(52.0, 27.0), (63.8, 27.0)], [(45.2, 25.2), (57.2, 25.2)]]


def mask(ai, head, dx, dy):
    eyes = [(x + dx + 0.5, y + dy + 0.5) for x, y in ORANGE_EYES[ai]]
    if not eyes:
        return np.zeros((H, W, 4), np.int16)
    x0, _, x1, _ = head_box(head)
    ey = eyes[0][1]
    p, col = Pen(), (38, 46, 68, 255)
    if len(eyes) == 2:
        p.poly([(x0, ey - 1), (eyes[0][0] - 3, ey - 4.2), ((eyes[0][0] + eyes[1][0]) / 2, ey - 2.6), (eyes[1][0] + 3, ey - 4.2), (x1 + 1, ey - 1),
                (eyes[1][0] + 4, ey + 3.4), (eyes[1][0] - 3, ey + 3.6), ((eyes[0][0] + eyes[1][0]) / 2, ey + 1.4), (eyes[0][0] + 3, ey + 3.6), (eyes[0][0] - 4, ey + 3.4)], col)
    else:
        ex = eyes[0][0]
        p.poly([(ex - 15, ey - 1), (ex - 4, ey - 4), (ex + 5, ey - 3.6), (ex + 7, ey), (ex + 3, ey + 3.4), (ex - 4, ey + 3.2)], col)
    m = p.done()
    yy, xx = np.mgrid[0:H, 0:W]
    for ex, ey in eyes:
        m[((xx - ex + 0.5) / 2.9) ** 2 + ((yy - ey + 0.5) / 3.0) ** 2 < 1] = 0
    m[head[..., 3] < 140] = 0
    return m


def baby(ai, o, s):
    body, head, _, _ = dress("baby", ai, o, s)
    return over(body, head)


def match_plumage(a, target=(60, 65, 77)):
    """Schwarzes Gefieder der Vorlage an den blaugrauen Ton des Originals angleichen."""
    r, g, b, on = channels(a)
    hi, lo = np.maximum(np.maximum(r, g), b), np.minimum(np.minimum(r, g), b)
    m = on & (hi < 120) & (hi - lo < 26)
    out = a.copy()
    for c in range(3):
        out[..., c][m] = np.clip(20 + (a[..., c][m] - 20) * 0.55 + target[c] - 34, 0, 255)
    return out


# Bis zu dieser Spalte reicht der Brillenriemen von Herrn Pinguin (rechts davon beginnt der Schnabel)
STRAP_X = [99, 68, 64, 60, 52, 40, 0]


def fight_band(did, ai, head):
    """Stirnband der Kaempfer (Mongkhon) mit Quasten am Hinterkopf."""
    red, dark, gold = ((214, 44, 40, 255), (120, 20, 26, 255), (240, 190, 70, 255)) if did == "peng_m" else \
                      ((240, 84, 128, 255), (140, 34, 74, 255), (246, 204, 96, 255))
    x0, y0, x1, _ = head_box(head)
    out = np.zeros((H, W, 4), np.int16)
    if did == "peng_f":                                        # Herr Pinguin hat schon einen Riemen, der wird umgefaerbt
        y = y0 + [13, 13, 11.5, 12.5, 12, 10.3, 9.8][ai]
        pts = [(x0, y - 0.5), ((x0 + x1) / 2, y + 1.6), (x1 + 1, y - 0.5)] if ai <= 1 else \
              [(x0, y + 2.5), ((x0 + x1) / 2 - 3, y + 0.5), (x1 - 3, y - 3.4)] if ai <= 4 else \
              [(x0, y + 1.4), ((x0 + x1) / 2, y - 1.0), (x1 + 1, y + 1.4)]
        p = Pen()
        p.line(pts, dark, 3.6)
        p.line(pts, red, 2.3)
        for k in range(1, 12):
            t = k / 12 * 2
            a, b = (pts[0], pts[1]) if t < 1 else (pts[1], pts[2])
            t = t if t < 1 else t - 1
            p.disc(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, 0.55, gold)
        out = p.done()
        out[head[..., 3] < 140] = 0
    if ai <= 4:
        kx = (x0 + x1) / 2 if ai == 0 else x0 + (5 if ai == 1 else 1.5)
        ky = y0 + (15 if did == "peng_f" else 17) + (1.5 if ai <= 1 else 2.0)
        p = Pen()
        for ox, ln in ((-2.8, 12), (1.6, 13.5)):
            fall = ox if ai <= 1 else ox - 3.5
            p.line([(kx, ky), (kx + fall * 0.7, ky + ln * 0.5), (kx + fall, ky + ln)], dark, 2.2)
            p.line([(kx, ky), (kx + fall * 0.7, ky + ln * 0.5), (kx + fall, ky + ln)], red, 1.2)
            p.disc(kx + fall, ky + ln + 1.4, 1.5, dark, 2.4)
            p.disc(kx + fall, ky + ln + 1.4, 1.0, red, 1.9)
            p.disc(kx + fall, ky + ln - 0.6, 0.8, gold)
        p.disc(kx, ky, 1.5, gold)
        out = over(out, p.done())
    return out


def penguin(did, ai, o, s):
    base = o.copy()
    if did == "peng_m":                                        # Riemen der Schutzbrille wird zum roten Kampfband
        r, g, b, on = channels(o)
        yy, xx = np.mgrid[0:H, 0:W]
        strap = on & (r - b > 18) & (yy < (29 if ai <= 1 else 26)) & ((xx < STRAP_X[ai]) | (yy < 20))
        lum = np.clip((r + g + b) / 3 / 95.0, 0.45, 1.25)
        for c, v in enumerate((206, 42, 40)):
            base[..., c][strap] = np.clip(v * lum[strap], 0, 255)
    body, head, _, _ = dress(did, ai, base, s)
    body = keep(body, largest(body[..., 3] > 0))               # alte Quasten der Vorlage weglassen
    return over(over(match_plumage(body), head), fight_band(did, ai, head))


def girl(ai, o, s):
    body, head, _, _ = dress("girl", ai, o, s)
    yy = np.mgrid[0:H, 0:W][0]
    body = keep(s, (s[..., 3] > 0) & (yy >= 44))
    x0, y0, x1, y1 = head_box(head)
    band = red_band(s, 44)
    return over(over(body, head), band)


DUCK_CAPE = [(4, 2), (0, 2), (0, 2), (0, 3), (-1, 4), (-3, 4), (0, 5)]
DUCK_CROWN = [(55.5, 24, 0), (49, 24, 0.0), (50, 24, 0.10), (46.5, 25, 0.14), (47.5, 25.5, 0.06), (50, 25, 0), (55.8, 25, 0)]
DUCK_ORB = [None, None, None, None, None, (66, 46), (70.5, 46)]
DUCK_SCEPTRE = [(41, 47, -4, -17), (69, 45, 5, -17), (71, 45, 5, -17), (67, 46, 6, -17), (65, 49, 6, -17), (38, 47, -5, -16), (41, 47, -5, -17)]


def duck(ai, o, s):
    """Kaiserente: Original im Hermelinmantel, dazu Krone, Zepter und Reichsapfel."""
    r, g, b, on = channels(o)
    yy = np.mgrid[0:H, 0:W][0]
    cx, base, tilt = DUCK_CROWN[ai]
    crown_px = on & (r - b > 45) & (yy < base + 1)            # die kleine Krone des Originals weicht der grossen
    body = keep(o, on & ~crown_px & (yy > base - 6))
    sr, sg, sb, son = channels(s)
    red = son & (sr - sg > 70) & (sg < 90)
    ermine = son & (sr > 105) & (sr - sb < 92) & (sg > 92)
    cape = shift(keep(s, (red | ermine) & (yy > 37)), *DUCK_CAPE[ai])
    out = over(body, sceptre(*DUCK_SCEPTRE[ai]))
    out = over(out, cape)
    if DUCK_ORB[ai]:
        out = over(out, orb(*DUCK_ORB[ai]))
    return over(out, imperial_crown(ai, cx, base, tilt))


def dobby(ai, o, s):
    """Dobby bleibt der Saugroboter: Die Ringelsocke und der Leuchtring werden golden, dazu ein Funkeln."""
    r, g, b, on = channels(o)
    yy, xx = np.mgrid[0:H, 0:W]
    out = o.copy()
    x0, y0, x1, y1 = SOCK_BOX[ai]
    inbox = (xx >= x0) & (xx <= x1) & (yy >= y0) & (yy <= y1)
    hi, lo = np.maximum(np.maximum(r, g), b), np.minimum(np.minimum(r, g), b)
    sock = on & inbox & (hi - lo > 45)
    ring = on & (b - r > 40) & ~inbox
    lum = (r * 3 + g * 5 + b * 2) / 10 / 255.0
    for m, k in ((sock, 0.55), (ring, 0.35)):
        t = np.clip(k + lum * 0.62, 0, 1.12)
        for c, v in enumerate((250, 196, 60)):
            out[..., c][m] = np.clip(v * t[m], 0, 255)
    p = Pen()                                                  # Funkeln an Socke und Ring
    for x, y, q in (((x0 + x1) / 2 + 1, y0 + 4, 3.2), (RING[ai][0], RING[ai][1], 2.6)):
        p.poly([(x, y - q), (x + q * 0.22, y - q * 0.22), (x + q, y), (x + q * 0.22, y + q * 0.22), (x, y + q),
                (x - q * 0.22, y + q * 0.22), (x - q, y), (x - q * 0.22, y - q * 0.22)], (255, 250, 214, 255))
    return over(out, p.done())


SOCK_BOX = [(64, 45, 76, 61), (55, 45, 69, 62), (56, 45, 69, 62), (40, 45, 53, 62), (62, 34, 75, 48), (60, 43, 75, 57), (61, 43, 75, 58)]
RING = [(45, 42), (43, 40), (41, 40), (39, 42), (43, 39), (43, 41), (45, 42)]

FIGURES = {
    "lola": lola, "snuggles": snuggles, "fox": fox, "orange": orange, "baby": baby, "duck": duck, "dobby": dobby, "girl": girl,
    "peng_m": lambda ai, o, s: penguin("peng_m", ai, o, s), "peng_f": lambda ai, o, s: penguin("peng_f", ai, o, s),
}   # "boy" fehlt: Dort stimmen Gesicht und Haare der Vorlage schon mit dem Original ueberein.


def despeckle(a, least=5):
    """Entfernt einzelne Pixel, die beim Ausschneiden neben der Figur uebrig bleiben."""
    rest = a[..., 3] > 0
    gone = np.zeros_like(rest)
    main_part = largest(rest)
    rest &= ~main_part
    while rest.any():
        comp = largest(rest)
        if comp.sum() < least:
            gone |= comp
        rest &= ~comp
    return keep(a, ~gone)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--sprites", type=Path, default=ROOT / "sd_games_examples" / "lola_kart" / "sprites")
    ap.add_argument("--parts", type=Path, default=ROOT / "tools" / "costume_parts")
    ap.add_argument("--out", type=Path)
    args = ap.parse_args()
    out = args.out or args.sprites
    for did, build in FIGURES.items():
        for ai, ang in enumerate(ANGLES):
            img = despeckle(build(ai, load(args.sprites / f"drv_{did}{ang}.png"), load(args.parts / f"drv_{did}_skin{ang}.png")))
            Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGBA").save(out / f"drv_{did}_skin{ang}.png", "PNG")
        print(f"OK {did}")


if __name__ == "__main__":
    main()
