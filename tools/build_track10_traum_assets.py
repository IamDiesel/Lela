"""Erzeugt alle Grafiken und Geraeusche fuer Lola-Kart Strecke 10 "Lolas Traum".

Komplett prozedural (Pillow + numpy), damit die Assets reproduzierbar sind und ohne
Lizenzfragen im Repo liegen. Lola schlaeft in ihrem grauen Koerbchen ein und faehrt durch
ihren Traum: Wolken, Wollfaeden, Milchstrasse, Milchmond, Sternbilder. Comic-Stil wie die
Strecken 5, 8 und 9, aber in Nacht- und Traumfarben.

Erzeugt in sd_games_examples/lola_kart/:
  sprites/prop_k10_*.png (+ .r565-Cache)   Billboard-Props
    Lolas grauer Korb mit schlafender Lola, blauer Auffang-Korb, Milchmond (4 Zustaende:
    schlafend, blinzelnd, Dobby-Mond, Dobby-Mond saugt), Schaefchen (2 Posen), Zzz,
    Sternschnuppe, Einschlag-Markierung, Wollknaeuel-Planeten, Saturn mit Katzenhalsband,
    Sternen-Ring, Karton-Rakete, Wecker (ruhig/klingelnd), Start-Banner, Sternbilder (3),
    Schilder (2), Wolke, Spielzeugmaus, Kissen, Astronauten-Dobby
  sprites/pano_track10.png (+ .r565)       Sternenhimmel-Panorama 512x128
  sprites/tex_k10_*.png                    32x32-Kacheltexturen fuer r3d.load_tex()
  audio/snd_k10_*.wav                      Geraeusche (22050 Hz, mono, 16 bit):
    Schnarchen, Boing, Mond-Sog, Wecker, Maeh

Aufruf:
  python tools/build_track10_traum_assets.py                # erzeugt alle Dateien
  python tools/build_track10_traum_assets.py --sheet x.png  # zusaetzlich Kontaktbogen
"""

from __future__ import annotations

import argparse
import math
import random
import sys
import wave
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
from lola_sprite_kit import Canvas, contact_sheet, mix, tex_noise, write_r565  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[1]
GAME_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart"


# ---------------------------------------------------------------------------
# Farbpalette "Traum bei Nacht"
# ---------------------------------------------------------------------------
OUT = (30, 26, 52, 255)
WHITE = (252, 252, 250, 255)
CREAM = (252, 244, 222, 255)
MILK = (250, 248, 240, 255)
MILK_SH = (222, 214, 200, 255)
PINK = (240, 120, 176, 255)
PINK_LT = (250, 190, 214, 255)
RED = (226, 52, 64, 255)
RED_DK = (160, 30, 44, 255)
GOLD = (250, 206, 70, 255)
GOLD_DK = (206, 150, 40, 255)
ORANGE = (246, 146, 52, 255)
LILAC = (186, 160, 236, 255)
LILAC_DK = (128, 100, 190, 255)
BLUE = (72, 130, 220, 255)
BLUE_DK = (40, 80, 160, 255)
BLUE_LT = (150, 196, 246, 255)
TEAL = (70, 196, 200, 255)
GREEN = (90, 186, 96, 255)
NAVY = (26, 24, 66, 255)
COAL = (36, 34, 44, 255)
# Lolas grauer Korb: Velours aussen, Pluesch innen, helle Paspel
VELOUR = (146, 146, 150, 255)
VELOUR_DK = (108, 108, 114, 255)
VELOUR_LT = (176, 176, 180, 255)
PIPING = (206, 204, 204, 255)
PLUSH = (150, 148, 150, 255)
PLUSH_LT = (178, 176, 178, 255)
# Blauer Korb
BASKET_B = (70, 116, 196, 255)
BASKET_B_DK = (44, 80, 150, 255)
BASKET_B_LT = (116, 160, 226, 255)
# Lolas Fell: weiss mit grau-braunen Tabby-Flecken
FUR_W = (248, 246, 240, 255)
TABBY = (138, 122, 104, 255)
TABBY_DK = (82, 72, 62, 255)
NOSE = (238, 150, 160, 255)
# Karton
CARTON = (204, 160, 108, 255)
CARTON_DK = (156, 112, 70, 255)
TAPE = (226, 210, 160, 255)
# Dobby (Saugroboter)
DOBBY_W = (236, 240, 246, 255)
DOBBY_SH = (186, 194, 206, 255)
EAR = (226, 176, 150, 255)
EAR_IN = (236, 140, 140, 255)


# ---------------------------------------------------------------------------
# Hilfen
# ---------------------------------------------------------------------------
def googly_eye(c: Canvas, cx, cy, r, look=(0.0, 0.25), glow=None):
    """Grosses Glubschauge (weiss, schwarze Pupille, Glanzpunkt); glow = farbiger Lichthof."""
    if glow:
        c.glow(cx, cy, r * 1.8, glow, 200)
    c.ellipse(cx, cy, r, r, WHITE, OUT, 1.6)
    px, py = cx + look[0] * r * 0.45, cy + look[1] * r * 0.45
    c.ellipse(px, py, r * 0.5, r * 0.5, COAL if not glow else (170, 20, 30, 255), None)
    c.ellipse(px - r * 0.18, py - r * 0.18, r * 0.14, r * 0.14, WHITE, None)


def elf_ear(c: Canvas, cx, cy, s, side):
    """Dobby-Ohr (spitz, nach aussen)."""
    c.poly([(cx, cy - s * 0.35), (cx + side * s * 1.45, cy - s * 0.55), (cx, cy + s * 0.45)], EAR, OUT, 1.3)
    c.poly([(cx + side * s * 0.15, cy - s * 0.18), (cx + side * s * 1.1, cy - s * 0.46),
            (cx + side * s * 0.15, cy + s * 0.22)], EAR_IN, None)


def star_shape(cx, cy, r_out, r_in, n=5, rot=-90):
    pts = []
    for k in range(n * 2):
        r = r_out if k % 2 == 0 else r_in
        a = math.radians(rot + k * 180 / n)
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return pts


def lola_head(c: Canvas, hx, hy, hr):
    """Lolas schlafender Kopf: weiss mit Tabby-Kappe, weisse Schnauze mit braunem Fleck, rosa Nase."""
    for side in (-1, 1):
        ex = hx + side * hr * 0.62
        c.poly([(ex - hr * 0.30, hy - hr * 0.55), (ex + side * hr * 0.05, hy - hr * 1.20),
                (ex + hr * 0.32, hy - hr * 0.52)], TABBY, OUT, 1.2)
        c.poly([(ex - hr * 0.14, hy - hr * 0.62), (ex + side * hr * 0.04, hy - hr * 1.00),
                (ex + hr * 0.16, hy - hr * 0.60)], NOSE, None)
    c.ellipse(hx, hy, hr, hr * 0.86, FUR_W, OUT, 1.4)
    c.pieslice(hx, hy, hr * 0.98, hr * 0.84, 190, 350, TABBY, None)
    for k in (-1, 0, 1):
        c.line([(hx + k * hr * 0.25, hy - hr * 0.80), (hx + k * hr * 0.22, hy - hr * 0.45)], TABBY_DK, 1.1)
    c.ellipse(hx + hr * 0.05, hy + hr * 0.26, hr * 0.24, hr * 0.16, TABBY, None)
    c.poly([(hx - hr * 0.11, hy + hr * 0.14), (hx + hr * 0.11, hy + hr * 0.14), (hx, hy + hr * 0.28)], NOSE, None)
    for side in (-1, 1):
        c.line([(hx + side * hr * 0.55, hy - hr * 0.05), (hx + side * hr * 0.36, hy + hr * 0.06),
                (hx + side * hr * 0.17, hy - hr * 0.05)], COAL, 1.2)
    for side in (-1, 1):
        for k in (-1, 1):
            c.line([(hx + side * hr * 0.42, hy + hr * 0.22 + k * hr * 0.05),
                    (hx + side * hr * 1.0, hy + hr * 0.18 + k * hr * 0.14)], (150, 140, 140, 255), 0.6)


def curled_lola(c: Canvas, cx, cy, s):
    """Lolas zusammengerollter Koerper im Korb (Kopf zeichnet lola_head separat)."""
    c.ellipse(cx + s * 0.10, cy, s * 0.80, s * 0.42, FUR_W, OUT, 1.4)
    c.ellipse(cx + s * 0.38, cy - s * 0.10, s * 0.36, s * 0.20, TABBY, None)
    c.ellipse(cx + s * 0.58, cy - s * 0.01, s * 0.20, s * 0.13, TABBY_DK, None)
    c.ellipse(cx - s * 0.05, cy - s * 0.16, s * 0.22, s * 0.12, TABBY, None)
    for k in range(4):
        x = cx + s * (0.18 + k * 0.13)
        c.line([(x, cy - s * 0.27), (x + s * 0.05, cy - s * 0.05)], TABBY_DK, 1.0)
    # Schwanz um die Vorderseite gelegt (gestreift)
    c.line([(cx + s * 0.86, cy + s * 0.05), (cx + s * 0.70, cy + s * 0.30), (cx + s * 0.25, cy + s * 0.38)],
           TABBY, 4.4)
    for k in range(3):
        x = cx + s * (0.70 - k * 0.18)
        c.line([(x, cy + s * 0.24), (x - s * 0.03, cy + s * 0.40)], TABBY_DK, 1.2)


def _ellipse_pts(cx, cy, rx, ry, a0, a1, n=28):
    return [(cx + math.cos(math.radians(a0 + (a1 - a0) * k / n)) * rx,
             cy + math.sin(math.radians(a0 + (a1 - a0) * k / n)) * ry) for k in range(n + 1)]


def bed_back(c: Canvas, cx, cy, rx, ry, outer, outer_dk, outer_lt, inner, inner_lt):
    """Rundes Stoff-Koerbchen, hinterer Teil: Wulstrand (Donut-Form) und Pluesch-Einlage.

    Danach kann der Inhalt (Lola) gezeichnet werden; bed_front() legt den vorderen Wulst darueber.
    """
    c.ellipse(cx, cy + ry * 0.55, rx * 1.04, ry * 0.42, (0, 0, 0, 70), None)          # Schatten
    c.ellipse(cx, cy + ry * 0.22, rx, ry * 0.86, outer_dk, OUT, 1.6)                  # Seitenwand
    c.ellipse(cx, cy, rx, ry * 0.72, outer, OUT, 1.6)                                 # Wulst oben
    c.ellipse(cx, cy - ry * 0.10, rx * 0.86, ry * 0.52, outer_lt, None)               # Lichtkante hinten
    c.ellipse(cx, cy + ry * 0.04, rx * 0.66, ry * 0.40, outer_dk, None)               # Innenkante
    c.ellipse(cx, cy + ry * 0.08, rx * 0.62, ry * 0.36, inner, OUT, 1.0)              # Einlage
    rng = random.Random(int(cx * 7 + rx))
    for _ in range(int(rx * 1.6)):
        a = rng.random() * 2 * math.pi
        d = rng.random() ** 0.5
        x, y = cx + math.cos(a) * rx * 0.58 * d, cy + ry * 0.08 + math.sin(a) * ry * 0.33 * d
        c.ellipse(x, y, 1.4, 1.0, inner_lt, None)


def bed_front(c: Canvas, cx, cy, rx, ry, outer, outer_lt, piping):
    """Vorderer Wulst (ueber dem Inhalt) mit heller Paspel an der Oberkante."""
    outer_arc = _ellipse_pts(cx, cy, rx, ry * 0.72, 0, 180)
    inner_arc = _ellipse_pts(cx, cy + ry * 0.04, rx * 0.66, ry * 0.40, 180, 0)
    c.poly(outer_arc + inner_arc, outer, None)
    c.line(outer_arc, OUT, 1.6)
    c.line(inner_arc, OUT, 1.2)
    # Rundung: helle Mitte des Wulsts
    mid_arc = _ellipse_pts(cx, cy + ry * 0.06, rx * 0.84, ry * 0.58, 15, 165)
    c.line(mid_arc, outer_lt, 3.2)
    c.line(_ellipse_pts(cx, cy + ry * 0.04, rx * 0.67, ry * 0.41, 8, 172), piping, 1.2)
    c.line(_ellipse_pts(cx, cy + ry * 0.22, rx * 0.99, ry * 0.84, 12, 168), piping, 1.0)


# ---------------------------------------------------------------------------
# Sprites
# ---------------------------------------------------------------------------
def spr_basket_grey():
    """Lolas grauer Velours-Korb (nach Foto) mit der schlafenden Lola darin."""
    c = Canvas(176, 124)
    cx, cy, rx, ry = 88, 66, 82, 50
    bed_back(c, cx, cy, rx, ry, VELOUR, VELOUR_DK, VELOUR_LT, PLUSH, PLUSH_LT)
    curled_lola(c, cx + 4, cy + 2, 50)
    bed_front(c, cx, cy, rx, ry, VELOUR, VELOUR_LT, PIPING)
    # Kopf liegt vorn auf dem Wulst (wie auf dem Foto)
    lola_head(c, cx - 26, cy + 22, 19)
    return c.result()


def spr_basket_blue():
    """Lolas blauer Korb (leer) - faengt im Traum alle ab, die vom Wollfaden fallen."""
    c = Canvas(140, 96)
    cx, cy, rx, ry = 70, 48, 64, 38
    bed_back(c, cx, cy, rx, ry, BASKET_B, BASKET_B_DK, BASKET_B_LT, PLUSH, PLUSH_LT)
    # Kleines Herz-Kissen in der Mitte
    c.ellipse(64, 50, 6, 5, PINK_LT, OUT, 0.9)
    c.ellipse(76, 50, 6, 5, PINK_LT, OUT, 0.9)
    c.poly([(58.5, 52), (81.5, 52), (70, 61)], PINK_LT, None)
    bed_front(c, cx, cy, rx, ry, BASKET_B, BASKET_B_LT, (226, 236, 250, 255))
    return c.result()


def moon_base(c: Canvas, cx, cy, r, tint=(0, 0, 0)):
    """Runder Milchmond: cremeweiss, Milchkrater, Milchtropfen am unteren Rand."""
    base = (min(255, CREAM[0] + tint[0]), min(255, CREAM[1] + tint[1]), min(255, CREAM[2] + tint[2]), 255)
    c.ellipse(cx, cy, r, r, base, OUT, 2.2)
    # Schattenseite
    c.pieslice(cx, cy, r * 0.98, r * 0.98, 30, 150, mix(base, MILK_SH, 0.55), None)
    c.ellipse(cx, cy - r * 0.06, r * 0.93, r * 0.90, base, None)
    # Milchkrater (glaenzend weiss mit Rand)
    for (dx, dy, rr) in ((-0.48, -0.46, 0.16), (0.52, -0.30, 0.12), (0.40, 0.46, 0.18), (-0.58, 0.30, 0.10),
                         (0.02, -0.70, 0.08)):
        x, y = cx + dx * r, cy + dy * r
        c.ellipse(x, y, rr * r, rr * r * 0.8, MILK_SH, None)
        c.ellipse(x, y + rr * r * 0.12, rr * r * 0.8, rr * r * 0.6, WHITE, None)
        c.ellipse(x - rr * r * 0.3, y - rr * r * 0.05, rr * r * 0.22, rr * r * 0.14, (255, 255, 255, 255), None)


def spr_moon_milk():
    """Friedlicher Milchmond, schlafend (Runde 1)."""
    c = Canvas(176, 176)
    moon_base(c, 88, 84, 72)
    for side in (-1, 1):
        c.line([(88 + side * 38, 70), (88 + side * 26, 78), (88 + side * 14, 70)], COAL, 2.0)
        c.ellipse(88 + side * 34, 90, 9, 5, (250, 170, 180, 255), None)
    c.line([(80, 100), (88, 106), (96, 100)], COAL, 1.8)
    return c.result()


def spr_moon_blink():
    """Milchmond mit einem offenen Glubschauge (Runde 2: Vorahnung)."""
    c = Canvas(176, 176)
    moon_base(c, 88, 84, 72)
    googly_eye(c, 62, 72, 15, (0.3, 0.2))
    c.line([(102, 70), (114, 78), (126, 70)], COAL, 2.0)
    c.ellipse(122, 90, 9, 5, (250, 170, 180, 255), None)
    c.ellipse(88, 104, 7, 5, COAL, None)
    return c.result()


def dobby_moon_face(c: Canvas, suck: bool):
    """Dobby-Mond: Elfenohren, Glubschaugen, Saugmund (offen = saugt)."""
    elf_ear(c, 20, 74, 24, -1)
    elf_ear(c, 156, 74, 24, 1)
    moon_base(c, 88, 84, 70, tint=(-14, -6, 8))
    # Blaues Status-Licht wie beim echten Dobby
    c.d.arc([(88 - 50) * 4, (84 - 58) * 4, (88 + 50) * 4, (84 + 42) * 4], 200, 340,
            fill=(80, 190, 250, 255), width=12)
    glow = (250, 40, 50, 255) if suck else None
    googly_eye(c, 62, 70, 18, (0.0, 0.35) if not suck else (0.0, 0.0), glow)
    googly_eye(c, 114, 70, 18, (0.0, 0.35) if not suck else (0.0, 0.0), glow)
    if suck:
        # Weit offener Saugmund mit Wirbel
        c.ellipse(88, 116, 26, 18, (24, 20, 40, 255), OUT, 2.0)
        for k in range(3):
            rr = 20 - k * 6
            c.d.arc([(88 - rr) * 4, (116 - rr * 0.65) * 4, (88 + rr) * 4, (116 + rr * 0.65) * 4],
                    k * 70, k * 70 + 230, fill=(120, 110, 200, 255), width=5)
        # Sog-Linien nach innen
        for a in range(0, 360, 45):
            ra = math.radians(a)
            x0, y0 = 88 + math.cos(ra) * 84, 84 + math.sin(ra) * 84
            x1, y1 = 88 + math.cos(ra) * 74, 84 + math.sin(ra) * 74
            c.line([(x0, y0), (x1, y1)], WHITE, 2.0)
    else:
        # Geschlossener Saugschlitz mit Buerstchen
        c.rect(62, 108, 114, 120, (60, 64, 80, 255), OUT, 1.6, radius=5)
        for x in range(66, 112, 5):
            c.line([(x, 120), (x - 1, 126)], (90, 96, 116, 255), 1.0)


def spr_moon_dobby():
    c = Canvas(176, 176)
    dobby_moon_face(c, False)
    return c.result()


def spr_moon_suck():
    c = Canvas(176, 176)
    dobby_moon_face(c, True)
    return c.result()


def sheep(jump: bool):
    """Flauschiges Schaefchen (Pose: stehend / im Sprung)."""
    def make():
        c = Canvas(72, 60)
        c.ellipse(36, 56, 20, 3, (0, 0, 0, 50), None)
        oy = -6 if jump else 0
        # Beine
        if jump:
            for (x0, x1) in ((22, 14), (30, 26), (44, 48), (52, 60)):
                c.line([(x0, 38 + oy), (x1, 46 + oy)], COAL, 3.0)
            for k in range(3):
                c.line([(6, 22 + k * 7), (0, 22 + k * 7)], WHITE, 1.2)
        else:
            for x in (24, 32, 42, 50):
                c.line([(x, 38), (x, 52)], COAL, 3.2)
        # Wollkoerper aus Wolken-Kugeln
        for (x, y, r) in ((24, 28, 12), (36, 24, 13), (48, 28, 12), (30, 36, 11), (44, 36, 11), (36, 30, 13)):
            c.ellipse(x, y + oy, r, r * 0.9, WHITE, OUT, 1.2)
        for (x, y, r) in ((24, 28, 10), (36, 24, 11), (48, 28, 10), (30, 36, 9), (44, 36, 9), (36, 30, 11)):
            c.ellipse(x, y + oy, r, r * 0.86, WHITE, None)
        c.ellipse(32, 22 + oy, 5, 3, (236, 236, 246, 255), None)
        # Kopf
        c.ellipse(58, 22 + oy, 9, 10, COAL, OUT, 1.2)
        c.ellipse(52, 16 + oy, 5, 3, COAL, OUT, 1.0)
        c.ellipse(64, 15 + oy, 5, 3, COAL, OUT, 1.0)
        c.ellipse(56, 13 + oy, 6, 4, WHITE, OUT, 1.0)
        # Schlaefrige Augen + rosa Nase
        c.line([(54, 21 + oy), (56, 23 + oy), (58, 21 + oy)], WHITE, 1.0)
        c.line([(60, 21 + oy), (62, 23 + oy), (64, 21 + oy)], WHITE, 1.0)
        c.ellipse(59, 28 + oy, 2.4, 1.6, PINK_LT, None)
        return c.result()
    return make


def spr_zzz():
    c = Canvas(52, 52)
    for (x, y, s) in ((12, 42, 9), (26, 28, 12), (40, 13, 9)):
        c.text(x, y, "Z", s * 1.5, LILAC, stroke=1.2, stroke_fill=OUT)
    return c.result()


def spr_star_fall():
    """Sternschnuppe mit Glitzerschweif (Schweif nach rechts oben)."""
    c = Canvas(72, 72)
    for k in range(8):
        t = k / 8
        x, y = 30 + t * 38, 42 - t * 38
        c.ellipse(x, y, 7 - t * 5, 7 - t * 5, mix(GOLD, WHITE, t), None)
    c.glow(28, 44, 20, (255, 230, 140, 255), 200)
    c.poly(star_shape(28, 44, 16, 7), GOLD, OUT, 1.5)
    c.poly(star_shape(26, 42, 7, 3), (255, 246, 200, 255), None)
    return c.result()


def spr_star_mark():
    """Einschlag-Markierung der Sternschnuppe (goldener Ring auf der Fahrbahn)."""
    c = Canvas(64, 32)
    c.glow(32, 16, 16, (255, 220, 120, 255), 150)
    for k in range(12):
        a0 = k * 30
        c.d.arc([4 * 4, 3 * 4, 60 * 4, 29 * 4], a0, a0 + 18, fill=GOLD, width=10)
    c.poly(star_shape(32, 16, 6, 3), GOLD, OUT, 1.0)
    return c.result()


def yarn_planet(col, col_dk, col_lt, w=96):
    def make():
        c = Canvas(w, w)
        r = w * 0.44
        cx = cy = w / 2
        c.ellipse(cx, cy, r, r, col, OUT, 1.8)
        for k in range(7):
            a = k * math.pi / 7
            dx, dy = math.cos(a) * r * 0.92, math.sin(a) * r * 0.92
            c.line([(cx - dx * 0.25 - dy * 0.9, cy - dy * 0.25 + dx * 0.9),
                    (cx + dx * 0.35 - dy * 0.15, cy + dy * 0.35 + dx * 0.15),
                    (cx - dx * 0.25 + dy * 0.9, cy - dy * 0.25 - dx * 0.9)], col_dk, 1.4)
        c.ellipse(cx - r * 0.35, cy - r * 0.4, r * 0.26, r * 0.16, col_lt, None)
        # Loser Faden
        c.line([(cx + r * 0.7, cy + r * 0.65), (cx + r * 1.0, cy + r * 0.8), (cx + r * 0.9, cy + r * 1.0)], col_dk, 1.4)
        return c.result()
    return make


def spr_saturn():
    """Saturn als Wollknaeuel mit rotem Katzenhalsband und goldenem Gloeckchen als Ring."""
    c = Canvas(156, 104)
    cx, cy, r = 78, 52, 34
    # Halsband hinten
    c.d.arc([(cx - 74) * 4, (cy - 16) * 4, (cx + 74) * 4, (cy + 16) * 4], 180, 360, fill=RED_DK, width=28)
    yarn_img = yarn_planet(GOLD, GOLD_DK, (255, 236, 160, 255), 80)()
    c.img.alpha_composite(yarn_img.resize((80 * 4, 80 * 4), Image.LANCZOS), ((cx - 40) * 4, (cy - 40) * 4))
    c.d = ImageDraw.Draw(c.img)
    # Halsband vorn mit Naehten
    c.d.arc([(cx - 74) * 4, (cy - 16) * 4, (cx + 74) * 4, (cy + 16) * 4], 0, 180, fill=RED, width=28)
    c.d.arc([(cx - 72) * 4, (cy - 14) * 4, (cx + 72) * 4, (cy + 14) * 4], 10, 170, fill=(250, 140, 150, 255), width=3)
    # Gloeckchen
    c.ellipse(cx, cy + 22, 8, 8, GOLD, OUT, 1.4)
    c.line([(cx - 6, cy + 24), (cx + 6, cy + 24)], GOLD_DK, 1.2)
    c.ellipse(cx, cy + 27, 2, 2, COAL, None)
    c.ellipse(cx - 3, cy + 19, 2.2, 1.6, WHITE, None)
    return c.result()


def spr_ring_star():
    """Turbo-Ring aus kleinen Sternen (Durchflug = Turbo)."""
    c = Canvas(104, 104)
    for k in range(14):
        a = math.radians(k * 360 / 14)
        x, y = 52 + math.cos(a) * 42, 52 + math.sin(a) * 42
        c.poly(star_shape(x, y, 8.5, 3.8, rot=-90 + k * 9), GOLD if k % 2 == 0 else (255, 236, 160, 255), OUT, 1.0)
    return c.result()


def spr_rocket():
    """Karton-Rakete 'LOLA-1' neben der Absprungrampe."""
    c = Canvas(104, 184)
    # Flammen
    c.glow(52, 168, 22, (255, 170, 60, 255), 180)
    c.poly([(36, 150), (52, 182), (68, 150)], ORANGE, OUT, 1.2)
    c.poly([(42, 150), (52, 172), (62, 150)], GOLD, None)
    # Finnen
    c.poly([(26, 112), (8, 150), (28, 148)], RED, OUT, 1.4)
    c.poly([(78, 112), (96, 150), (76, 148)], RED, OUT, 1.4)
    # Karton-Koerper
    c.rect(26, 46, 78, 152, CARTON, OUT, 1.8, radius=3)
    c.rect(26, 46, 34, 152, CARTON_DK, None)
    for y in (70, 120):
        c.rect(26, y, 78, y + 6, TAPE, OUT, 0.8)
    # Spitze (Partyhut)
    c.poly([(24, 48), (52, 4), (80, 48)], BLUE, OUT, 1.6)
    for k in range(3):
        c.ellipse(40 + k * 12, 30 + (k % 2) * 8, 2.6, 2.6, GOLD, None)
    # Bullauge mit Katze
    c.ellipse(52, 92, 15, 15, (200, 230, 250, 255), OUT, 1.6)
    c.ellipse(52, 96, 8, 7, FUR_W, OUT, 1.0)
    c.poly([(45, 92), (46, 84), (50, 90)], TABBY, OUT, 0.8)
    c.poly([(59, 92), (58, 84), (54, 90)], TABBY, OUT, 0.8)
    c.line([(48, 95), (50, 96)], COAL, 0.9)
    c.line([(54, 96), (56, 95)], COAL, 0.9)
    c.text(52, 138, "LOLA-1", 10, NAVY)
    return c.result()


def clock(ringing: bool):
    """Riesiger Wecker (Zielkurve). ringing = Hammer schlaegt, Klingel-Striche."""
    def make():
        c = Canvas(124, 140)
        dx = 3 if ringing else 0
        c.ellipse(62, 134, 40, 5, (0, 0, 0, 60), None)
        # Fuesse
        c.line([(36, 112), (26, 132)], COAL, 4.0)
        c.line([(88, 112), (98, 132)], COAL, 4.0)
        # Glocken mit Katzenohren-Form
        for side in (-1, 1):
            bx = 62 + side * 30 + (dx * side)
            c.pieslice(bx, 30, 18, 18, 180, 360, GOLD, OUT, 1.6)
            c.ellipse(bx, 30, 18, 4, GOLD_DK, OUT, 1.0)
        c.line([(62, 12), (62, 30)], COAL, 2.4)
        if ringing:
            c.ellipse(62 + (6 if dx else -6), 16, 5, 5, COAL, None)
            for side in (-1, 1):
                for k in range(3):
                    x = 62 + side * (52 + k * 5)
                    c.line([(x, 14 + k * 4), (x + side * 7, 8 + k * 4)], GOLD, 2.0)
            c.text(62, 6, "RIIING!", 10, RED, stroke=1.0)
        # Gehaeuse
        c.ellipse(62 + dx * 0.5, 74, 46, 46, BLUE, OUT, 2.2)
        c.ellipse(62 + dx * 0.5, 74, 38, 38, CREAM, OUT, 1.4)
        for k in range(12):
            a = math.radians(k * 30)
            x, y = 62 + dx * 0.5 + math.sin(a) * 31, 74 - math.cos(a) * 31
            c.ellipse(x, y, 2.2 if k % 3 == 0 else 1.2, 2.2 if k % 3 == 0 else 1.2, NAVY, None)
        # Zeiger: kurz vor dem Aufwachen
        c.line([(62 + dx * 0.5, 74), (62 + dx * 0.5, 50)], NAVY, 2.4)
        c.line([(62 + dx * 0.5, 74), (80 + dx * 0.5, 82)], NAVY, 3.0)
        c.ellipse(62 + dx * 0.5, 74, 3.5, 3.5, RED, OUT, 0.8)
        # Katzengesicht-Andeutung (Schnurrhaare)
        for side in (-1, 1):
            c.line([(62 + side * 10, 92), (62 + side * 24, 90)], (150, 140, 170, 255), 0.9)
            c.line([(62 + side * 10, 95), (62 + side * 24, 97)], (150, 140, 170, 255), 0.9)
        return c.result()
    return make


def spr_banner():
    """Bettdecken-Banner 'LOLAS TRAUM' ueber dem Start."""
    c = Canvas(184, 60)
    c.rect(4, 6, 180, 54, (120, 96, 200, 255), OUT, 1.8, radius=8)
    # Steppnaht-Karos
    for x in range(20, 180, 22):
        c.line([(x, 8), (x, 52)], (150, 128, 222, 255), 1.0)
    c.line([(6, 30), (178, 30)], (150, 128, 222, 255), 1.0)
    rng = random.Random(10)
    for _ in range(14):
        x, y = 10 + rng.random() * 164, 10 + rng.random() * 40
        c.poly(star_shape(x, y, 3.2, 1.4), (255, 230, 150, 255), None)
    c.text(92, 31, "LOLAS TRAUM", 21, WHITE, stroke=1.6, stroke_fill=NAVY)
    # Quasten an den Ecken
    for x in (8, 176):
        c.line([(x, 52), (x, 58)], GOLD, 2.0)
    return c.result()


def constellation(points, lines, label):
    """Sternbild: Sterne mit Verbindungslinien und Beschriftung (schwebt am Himmel)."""
    def make():
        c = Canvas(136, 108)
        for a, b in lines:
            c.line([points[a], points[b]], (150, 190, 250, 200), 1.2)
        for (x, y) in points:
            c.glow(x, y, 6, (200, 220, 255, 255), 160)
            c.poly(star_shape(x, y, 4.2, 1.8), (255, 248, 210, 255), None)
        c.text(68, 98, label, 10.5, (220, 230, 255, 255), stroke=1.2, stroke_fill=NAVY)
        return c.result()
    return make


def spr_sign(text, col):
    def make():
        c = Canvas(156, 60)
        for x in (40, 116):
            c.line([(x, 40), (x, 58)], (200, 210, 240, 255), 2.4)
        c.rect(4, 4, 152, 42, col, OUT, 1.6, radius=6)
        c.rect(8, 8, 148, 38, None, (255, 255, 255, 120), 1.0, radius=5)
        for (x, y) in ((14, 12), (142, 34), (138, 12)):
            c.poly(star_shape(x, y, 3.4, 1.4), GOLD, None)
        c.text(78, 23.5, text, 11 if len(text) < 16 else 9, WHITE, stroke=1.0, stroke_fill=NAVY)
        return c.result()
    return make


def spr_cloud():
    c = Canvas(104, 56)
    for (x, y, rx, ry) in ((30, 34, 24, 16), (52, 26, 26, 20), (76, 34, 22, 15), (52, 40, 40, 13)):
        c.ellipse(x, y, rx, ry, (246, 240, 252, 255), OUT, 1.2)
    for (x, y, rx, ry) in ((30, 34, 22, 14), (52, 26, 24, 18), (76, 34, 20, 13), (52, 40, 38, 11)):
        c.ellipse(x, y, rx, ry, (246, 240, 252, 255), None)
    c.ellipse(44, 20, 10, 5, WHITE, None)
    c.ellipse(52, 46, 34, 5, (222, 206, 244, 255), None)
    return c.result()


def spr_mouse():
    """Spielzeugmaus zum Aufziehen (Traum des Abends: Maus-Jagd)."""
    c = Canvas(76, 52)
    c.ellipse(38, 48, 24, 3, (0, 0, 0, 50), None)
    c.line([(10, 36), (4, 26), (12, 18), (6, 10)], PINK, 1.6)
    c.ellipse(36, 32, 24, 15, (170, 170, 182, 255), OUT, 1.6)
    c.ellipse(32, 26, 12, 5, (200, 200, 210, 255), None)
    c.ellipse(52, 18, 8, 8, (170, 170, 182, 255), OUT, 1.3)
    c.ellipse(52, 18, 5, 5, PINK_LT, None)
    c.ellipse(60, 32, 3, 3, COAL, None)
    c.ellipse(64, 38, 2.4, 2.0, PINK, None)
    # Aufziehschluessel
    c.line([(36, 18), (36, 8)], GOLD_DK, 2.0)
    c.ellipse(31, 6, 5, 3.4, GOLD, OUT, 1.0)
    c.ellipse(41, 6, 5, 3.4, GOLD, OUT, 1.0)
    for x in (24, 46):
        c.ellipse(x, 46, 3.2, 3.2, COAL, None)
    return c.result()


def spr_pillow():
    """Fliegendes Kissen (Traum des Abends: Kissenschlacht)."""
    c = Canvas(76, 52)
    c.poly([(8, 12), (38, 6), (68, 12), (64, 26), (68, 42), (38, 46), (8, 42), (12, 26)], LILAC, OUT, 1.6)
    c.poly([(16, 16), (38, 12), (60, 16), (56, 26), (60, 36), (38, 40), (16, 36), (20, 26)], (206, 186, 246, 255), None)
    c.line([(38, 12), (38, 40)], LILAC_DK, 1.0)
    for (x, y) in ((8, 12), (68, 12), (8, 42), (68, 42)):
        c.ellipse(x, y, 3.4, 3.4, GOLD, OUT, 0.8)
    for k in range(3):
        c.line([(2, 20 + k * 6), (-4, 20 + k * 6)], WHITE, 1.2)
    return c.result()


def spr_dobby_astro():
    """Seltene Ueberraschung: Dobby schwebt als Astronaut vorbei."""
    c = Canvas(104, 104)
    # Jetpack-Flammen
    c.poly([(40, 80), (46, 100), (52, 80)], ORANGE, OUT, 1.0)
    c.poly([(56, 80), (62, 100), (68, 80)], ORANGE, OUT, 1.0)
    # Dobby-Koerper (runder Saugroboter)
    elf_ear(c, 22, 56, 14, -1)
    elf_ear(c, 82, 56, 14, 1)
    c.ellipse(52, 62, 32, 18, DOBBY_SH, OUT, 1.6)
    c.ellipse(52, 56, 32, 16, DOBBY_W, OUT, 1.6)
    c.d.arc([(52 - 22) * 4, (56 - 10) * 4, (52 + 22) * 4, (56 + 10) * 4], 200, 340, fill=(80, 190, 250, 255), width=8)
    googly_eye(c, 42, 48, 8, (0.2, 0.3))
    googly_eye(c, 62, 48, 8, (0.2, 0.3))
    # Glas-Helm (nur Rand und Glanzlicht, damit Dobby sichtbar bleibt)
    c.ellipse(52, 46, 40, 36, None, (220, 240, 255, 255), 2.4)
    c.ellipse(36, 28, 7, 4, (255, 255, 255, 255), None)
    c.line([(52, 10), (52, 2)], (200, 210, 230, 255), 1.6)
    c.ellipse(52, 2, 3, 3, RED, None)
    return c.result()


# Sternbild-Geometrien (Punkte in Sprite-Pixeln, Linien als Index-Paare)
FISH_PTS = [(18, 46), (40, 30), (66, 26), (90, 36), (104, 50), (90, 62), (66, 70), (40, 64), (118, 34), (118, 66)]
FISH_LN = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 7), (7, 0), (4, 8), (4, 9)]
MOUSE_PTS = [(24, 60), (44, 44), (70, 40), (94, 48), (104, 64), (84, 74), (52, 74), (100, 32), (112, 46), (14, 76)]
MOUSE_LN = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 0), (3, 7), (7, 8), (8, 4), (0, 9)]
LOLA_PTS = [(40, 16), (50, 34), (68, 36), (84, 34), (94, 16), (98, 50), (86, 66), (52, 66), (38, 50), (66, 78),
            (110, 72)]
LOLA_LN = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 9), (9, 7), (7, 8), (8, 0), (6, 10)]

SPRITES = {
    "prop_k10_basket_grey.png": spr_basket_grey,
    "prop_k10_basket_blue.png": spr_basket_blue,
    "prop_k10_moon_milk.png": spr_moon_milk,
    "prop_k10_moon_blink.png": spr_moon_blink,
    "prop_k10_moon_dobby.png": spr_moon_dobby,
    "prop_k10_moon_suck.png": spr_moon_suck,
    "prop_k10_sheep_a.png": sheep(False),
    "prop_k10_sheep_b.png": sheep(True),
    "prop_k10_zzz.png": spr_zzz,
    "prop_k10_star_fall.png": spr_star_fall,
    "prop_k10_star_mark.png": spr_star_mark,
    "prop_k10_planet_pink.png": yarn_planet(PINK, (196, 70, 130, 255), PINK_LT),
    "prop_k10_planet_teal.png": yarn_planet(TEAL, (40, 140, 150, 255), (160, 236, 236, 255)),
    "prop_k10_saturn.png": spr_saturn,
    "prop_k10_ring_star.png": spr_ring_star,
    "prop_k10_rocket.png": spr_rocket,
    "prop_k10_clock.png": clock(False),
    "prop_k10_clock_ring.png": clock(True),
    "prop_k10_banner.png": spr_banner,
    "prop_k10_const_fish.png": constellation(FISH_PTS, FISH_LN, "GROSSER FISCH"),
    "prop_k10_const_mouse.png": constellation(MOUSE_PTS, MOUSE_LN, "KLEINE MAUS"),
    "prop_k10_const_lola.png": constellation(LOLA_PTS, LOLA_LN, "LOLA"),
    "prop_k10_sign_wolle.png": spr_sign("NICHT RUNTERFALLEN!", (200, 70, 140, 255)),
    "prop_k10_sign_milch.png": spr_sign("MILCHSTRASSE", (70, 110, 200, 255)),
    "prop_k10_cloud.png": spr_cloud,
    "prop_k10_mouse.png": spr_mouse,
    "prop_k10_pillow.png": spr_pillow,
    "prop_k10_dobby_astro.png": spr_dobby_astro,
}


# ---------------------------------------------------------------------------
# Panorama: Sternenhimmel mit Nebel, Milchstrassen-Band und Wolkenkuppen
# ---------------------------------------------------------------------------
def pano_track10():
    W, H = 512, 128
    ss = 2
    ys = np.linspace(0, 1, H * ss)[:, None]
    xs = np.linspace(0, 1, W * ss)[None, :]
    top = np.array((14, 12, 44), dtype=np.float32)
    mid = np.array((44, 30, 96), dtype=np.float32)
    low = np.array((104, 74, 150), dtype=np.float32)
    px = np.zeros((H * ss, W * ss, 3), dtype=np.float32)
    for i in range(3):
        c = np.where(ys < 0.6, top[i] + (mid[i] - top[i]) * (ys / 0.6),
                     mid[i] + (low[i] - mid[i]) * ((ys - 0.6) / 0.4))
        px[:, :, i] = np.repeat(c, W * ss, axis=1)
    # Nebelschwaden (rosa/tuerkis), nahtlos ueber x
    rng = np.random.default_rng(10)
    for (cx, cy, sx, sy, col, a) in ((0.18, 0.35, 0.10, 0.18, (220, 110, 180), 0.35),
                                     (0.55, 0.25, 0.14, 0.14, (90, 170, 220), 0.30),
                                     (0.82, 0.45, 0.09, 0.20, (200, 120, 230), 0.32)):
        for off in (-1, 0, 1):
            g = np.exp(-(((xs - cx - off) / sx) ** 2 + ((ys - cy) / sy) ** 2))
            for i in range(3):
                px[:, :, i] = px[:, :, i] * (1 - g * a) + col[i] * g * a
    # Milchstrassen-Band (diagonal, weisslich)
    band = np.exp(-(((ys - 0.15) - (xs - 0.2) * 0.35) / 0.07) ** 2) * (0.5 + 0.5 * np.sin(xs * 18) ** 2)
    for i in range(3):
        px[:, :, i] = px[:, :, i] * (1 - band * 0.35) + 236 * band * 0.35
    im = Image.fromarray(np.clip(px, 0, 255).astype(np.uint8), "RGB")
    d = ImageDraw.Draw(im)
    r = random.Random(42)
    for _ in range(420):
        x, y = r.randrange(W * ss), r.randrange(int(H * ss * 0.86))
        b = r.randrange(140, 256)
        rr = 1 if r.random() < 0.88 else 2
        d.ellipse([x - rr / 2, y - rr / 2, x + rr / 2, y + rr / 2], fill=(b, b, min(255, b + 30)))
    # Funkelsterne (Kreuz)
    for _ in range(18):
        x, y = r.randrange(W * ss), r.randrange(int(H * ss * 0.7))
        col = (255, 240, 190)
        d.line([x - 5, y, x + 5, y], fill=col, width=1)
        d.line([x, y - 5, x, y + 5], fill=col, width=1)
        d.ellipse([x - 1.5, y - 1.5, x + 1.5, y + 1.5], fill=(255, 255, 255))
    # Ferne Wolkenkuppen am Horizont (lila beleuchtet)
    for k in range(60):
        x = (k * 37 + r.randrange(20)) % (W * ss)
        y = H * ss - r.randrange(4, 26)
        rx, ry = r.randrange(16, 40), r.randrange(8, 18)
        c1 = (150 + r.randrange(30), 120 + r.randrange(20), 196 + r.randrange(30))
        for off in (-W * ss, 0, W * ss):
            d.ellipse([x + off - rx, y - ry, x + off + rx, y + ry + 20], fill=c1)
    im = im.filter(ImageFilter.SMOOTH)
    return im.resize((W, H), Image.LANCZOS)


# ---------------------------------------------------------------------------
# 32x32-Texturen
# ---------------------------------------------------------------------------
def tex_plush():
    """Graue Pluesch-Einlage aus Lolas Korb (Fahrbahn Start/Ziel)."""
    a = tex_noise(101, (146, 144, 148), (10, 10, 10))
    rng = random.Random(101)
    for _ in range(70):
        x, y = rng.randrange(32), rng.randrange(32)
        a[y, x] = (182, 180, 184)
        a[(y + 1) % 32, x] = (124, 122, 128)
    return Image.fromarray(a, "RGB")


def tex_cloud():
    """Wolkenfahrbahn: weiss-rosa Flausch."""
    rng = random.Random(102)
    im = Image.new("RGB", (32, 32), (236, 228, 248))
    d = ImageDraw.Draw(im)
    for _ in range(26):
        x, y = rng.randrange(32), rng.randrange(32)
        col = [(250, 246, 255), (222, 210, 240), (246, 226, 240)][rng.randrange(3)]
        r = rng.randrange(3, 7)
        for ox in (-32, 0, 32):
            for oy in (-32, 0, 32):
                d.ellipse([x + ox - r, y + oy - r * 0.7, x + ox + r, y + oy + r * 0.7], fill=col)
    return im


def tex_yarn():
    """Regenbogen-Wollfaden: Farbbaender quer, schraege Verdrillung laengs (kachelbar in v)."""
    cols = [(236, 84, 110), (246, 156, 66), (246, 214, 80), (110, 196, 110), (90, 160, 230), (160, 110, 220)]
    a = np.zeros((32, 32, 3), dtype=np.uint8)
    for x in range(32):
        band = cols[min(5, x * 6 // 32)]
        for y in range(32):
            twist = ((x + y * 2) % 8) / 8.0
            shade = 0.78 + 0.32 * math.sin(twist * math.pi)
            a[y, x] = [min(255, int(band[i] * shade)) for i in range(3)]
    return Image.fromarray(a, "RGB")


def tex_space():
    """Sternenstrassen-Belag: dunkelblau mit feinem Sternenstaub."""
    a = tex_noise(104, (40, 36, 96), (6, 6, 12), 0.05, (230, 226, 255))
    rng = random.Random(104)
    for _ in range(3):
        x, y = rng.randrange(32), rng.randrange(32)
        a[y, x] = (255, 230, 150)
    return Image.fromarray(a, "RGB")


def tex_milk():
    """Fliessende Milch (wird im Spiel laengs gescrollt)."""
    a = tex_noise(105, (246, 244, 236), (4, 4, 6))
    rng = random.Random(105)
    for _ in range(9):
        x, y = rng.randrange(32), rng.randrange(32)
        for dy in range(-4, 5):
            a[(y + dy) % 32, x] = (222, 216, 206)
    return Image.fromarray(a, "RGB")


def tex_moon():
    """Mondstaub mit kleinen Kratern."""
    a = tex_noise(106, (226, 220, 200), (8, 8, 8))
    im = Image.fromarray(a, "RGB")
    d = ImageDraw.Draw(im)
    rng = random.Random(106)
    for _ in range(5):
        x, y, r = rng.randrange(32), rng.randrange(32), rng.randrange(2, 4)
        for ox in (-32, 0, 32):
            for oy in (-32, 0, 32):
                d.ellipse([x + ox - r, y + oy - r, x + ox + r, y + oy + r], fill=(196, 190, 172))
                d.ellipse([x + ox - r + 1, y + oy - r + 1, x + ox + r - 1, y + oy + r - 1], fill=(246, 244, 236))
    return im


def tex_cloudsea():
    """Wolkenmeer tief unter der Strecke (grosse Kacheln)."""
    rng = random.Random(107)
    im = Image.new("RGB", (32, 32), (150, 124, 200))
    d = ImageDraw.Draw(im)
    for _ in range(18):
        x, y = rng.randrange(32), rng.randrange(32)
        col = [(176, 150, 220), (196, 172, 232), (132, 108, 186), (214, 186, 230)][rng.randrange(4)]
        r = rng.randrange(4, 9)
        for ox in (-32, 0, 32):
            for oy in (-32, 0, 32):
                d.ellipse([x + ox - r, y + oy - r * 0.6, x + ox + r, y + oy + r * 0.6], fill=col)
    return im


TEXTURES = {
    "tex_k10_plush.png": tex_plush,
    "tex_k10_cloud.png": tex_cloud,
    "tex_k10_yarn.png": tex_yarn,
    "tex_k10_space.png": tex_space,
    "tex_k10_milk.png": tex_milk,
    "tex_k10_moon.png": tex_moon,
    "tex_k10_cloudsea.png": tex_cloudsea,
}


# ---------------------------------------------------------------------------
# Geraeusche (22050 Hz, mono, 16 bit)
# ---------------------------------------------------------------------------
RATE = 22050


def _env(n, attack, release):
    e = np.ones(n, dtype=np.float32)
    a, r = max(1, int(attack * RATE)), max(1, int(release * RATE))
    e[:a] = np.linspace(0, 1, a)
    e[-r:] *= np.linspace(1, 0, r)
    return e


def _lowpass(x, alpha):
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += alpha * (x[i] - acc)
        y[i] = acc
    return y


def snd_snore():
    """Gemuetliches Katzen-Schnarchen: Einatmen (Brummen) und Ausatmen (Pfeifen)."""
    rng = np.random.default_rng(1)
    t1 = np.arange(int(0.9 * RATE)) / RATE
    noise = rng.normal(0, 1, len(t1)).astype(np.float32)
    rumble = _lowpass(noise, 0.06) * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 26 * t1)))
    inhale = rumble * np.sin(np.pi * t1 / t1[-1]) * 2.4
    t2 = np.arange(int(0.6 * RATE)) / RATE
    f = 900 - 500 * t2 / t2[-1]
    whistle = np.sin(2 * np.pi * np.cumsum(f) / RATE) * 0.22 * np.sin(np.pi * t2 / t2[-1])
    breath = _lowpass(rng.normal(0, 1, len(t2)).astype(np.float32), 0.25) * 0.25 * np.sin(np.pi * t2 / t2[-1])
    gap = np.zeros(int(0.12 * RATE), dtype=np.float32)
    return np.concatenate([inhale, gap, whistle + breath])


def snd_boing():
    """Federndes Boing (Landung im blauen Korb)."""
    t = np.arange(int(0.62 * RATE)) / RATE
    f = 160 + 360 * (1 - np.exp(-t * 9)) + 40 * np.sin(2 * np.pi * 11 * t) * np.exp(-t * 3)
    ph = 2 * np.pi * np.cumsum(f) / RATE
    y = (np.sin(ph) + 0.3 * np.sin(2 * ph)) * np.exp(-t * 4.2)
    return y.astype(np.float32) * 0.7


def snd_suck():
    """Mond-Sog: Staubsauger anwerfen (Motorbrummen + rauschender, steigender Luftstrom)."""
    rng = np.random.default_rng(3)
    n = int(2.2 * RATE)
    t = np.arange(n) / RATE
    motor_f = 70 + 60 * np.minimum(1, t / 0.6)
    ph = 2 * np.pi * np.cumsum(motor_f) / RATE
    motor = 0.25 * np.sin(ph) + 0.15 * np.sin(2 * ph) + 0.08 * np.sin(3 * ph)
    noise = rng.normal(0, 1, n).astype(np.float32)
    lo = _lowpass(noise, 0.05)
    hi = _lowpass(noise, 0.35)
    mixw = np.minimum(1, t / 1.2)
    air = (lo * (1 - mixw) * 1.6 + (hi - lo) * mixw * 0.9)
    y = (motor + air * 0.55) * _env(n, 0.15, 0.35)
    return y.astype(np.float32)


def snd_alarm():
    """Wecker: schnelles Klingeln zweier Glocken."""
    n = int(1.3 * RATE)
    t = np.arange(n) / RATE
    y = np.zeros(n, dtype=np.float32)
    hit = 0.055
    k = 0
    while k * hit < 1.25:
        s = int(k * hit * RATE)
        tt = t[: n - s]
        f = 2350 if k % 2 == 0 else 2620
        bell = (np.sin(2 * np.pi * f * tt) + 0.5 * np.sin(2 * np.pi * f * 2.76 * tt) +
                0.3 * np.sin(2 * np.pi * f * 5.4 * tt)) * np.exp(-tt * 28)
        y[s:] += bell.astype(np.float32) * 0.22
        k += 1
    return y * _env(n, 0.005, 0.2)


def snd_maeh():
    """Kurzes, verschlafenes Maeh."""
    n = int(0.55 * RATE)
    t = np.arange(n) / RATE
    f = 330 + 18 * np.sin(2 * np.pi * 7 * t) * np.minimum(1, t / 0.15)
    ph = 2 * np.pi * np.cumsum(f) / RATE
    saw = 2 * ((ph / (2 * np.pi)) % 1.0) - 1
    voice = _lowpass(saw.astype(np.float32), 0.18)
    voice2 = _lowpass(saw.astype(np.float32), 0.5) - _lowpass(saw.astype(np.float32), 0.2)
    y = (voice * 0.8 + voice2 * 0.5) * _env(n, 0.04, 0.18)
    return y.astype(np.float32)


SOUNDS = {
    "snd_k10_snore.wav": snd_snore,
    "snd_k10_boing.wav": snd_boing,
    "snd_k10_suck.wav": snd_suck,
    "snd_k10_alarm.wav": snd_alarm,
    "snd_k10_maeh.wav": snd_maeh,
}


def write_wav(path: Path, y: np.ndarray, peak: float = 0.85):
    m = float(np.max(np.abs(y))) or 1.0
    pcm = np.clip(y / m * peak * 32767, -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())


# ---------------------------------------------------------------------------
# Ausgabe
# ---------------------------------------------------------------------------
def build_all(game_dir: Path, sheet: Path | None = None):
    spr_dir, aud_dir = game_dir / "sprites", game_dir / "audio"
    spr_dir.mkdir(parents=True, exist_ok=True)
    aud_dir.mkdir(parents=True, exist_ok=True)
    made = []
    for name, fn in SPRITES.items():
        im = fn()
        p = spr_dir / name
        im.save(p)
        write_r565(p)
        made.append((name, im))
    pano = pano_track10()
    pano.save(spr_dir / "pano_track10.png")
    write_r565(spr_dir / "pano_track10.png")
    for name, fn in TEXTURES.items():
        im = fn()
        im.save(spr_dir / name)
        made.append((name, im.resize((64, 64), Image.NEAREST)))
    for name, fn in SOUNDS.items():
        write_wav(aud_dir / name, fn())
    print(f"track10 assets: {len(SPRITES)} Sprites, 1 Panorama, {len(TEXTURES)} Texturen, "
          f"{len(SOUNDS)} Geraeusche -> {game_dir}")
    if sheet:
        contact_sheet(made, pano, sheet)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(GAME_DIR), help="Spielordner (enthaelt sprites/ und audio/)")
    ap.add_argument("--sheet", default=None)
    a = ap.parse_args()
    build_all(Path(a.out), Path(a.sheet) if a.sheet else None)
    return 0


if __name__ == "__main__":
    sys.exit(main())
