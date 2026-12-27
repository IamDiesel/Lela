"""Erzeugt alle Grafiken fuer Lola-Kart Strecke 12 "Schnurrstrand".

Komplett prozedural (Pillow + numpy) wie die Strecken 5, 8 und 9: Comic-Stil, reproduzierbar, ohne Lizenzfragen.

Erzeugt in sd_games_examples/lola_kart/sprites/:
  prop_s12_*.png        Billboards in Normalgroesse (Tab5)
  hd_s12_*.png          dieselben Zeichnungen in doppelter Aufloesung; tracks/track12_strand.lua nimmt sie auf
                        Android und Linux, auf das Tab5 muessen sie nicht kopiert werden
  tex_s12_*.png         32x32-Kacheltexturen fuer r3d.load_tex()
  pano_track12.png      Himmel und Meer am Mittag, pano_track12b.png dasselbe bei Sonnenuntergang
Dazu die .r565-Caches (gleiches Format wie tools/gen_raw_sprites.py).

Aufruf:
  python tools/build_track12_strand_assets.py               # erzeugt alle Dateien
  python tools/build_track12_strand_assets.py --sheet x.png # zusaetzlich Kontaktbogen
"""

from __future__ import annotations

import argparse
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
from lola_sprite_kit import Canvas, contact_sheet, mix, tex_noise, write_r565  # noqa: E402
from build_track9_catgp_assets import (  # noqa: E402
    BLACKCAT, BLUE, BLUE_DK, CALICO_W, COAL, CREAM, GINGER, GINGER_DK, GOLD, GREEN, GREEN_DK, GREEN_LT, NOSE, ORANGE,
    ORANGE_DK, OUT, PINK, PINK_LT, RED, RED_DK, SKY, TABBY, TABBY_DK, WHITE, WOOD, WOOD_DK, draw_cat_head, draw_cat_sitting)

SPR_DIR = Path(__file__).resolve().parents[1] / "sd_games_examples" / "lola_kart" / "sprites"

SAND = (244, 218, 160, 255)
SAND_DK = (214, 178, 114, 255)
TURQ = (70, 206, 208, 255)
TURQ_DK = (26, 142, 160, 255)
STRAW = (232, 194, 112, 255)
STRAW_DK = (186, 142, 70, 255)
SHADOW = (60, 40, 20, 70)
FURS = [(GINGER, GINGER_DK), (TABBY, TABBY_DK), (BLACKCAT, COAL), (CALICO_W, TABBY_DK)]

RES = 1            # 1 = Normalgroesse, 2 = fein (siehe build_all)


def canvas(w, h):
    return Canvas(w, h, RES)


def shadow(c, cx, y, rx):
    c.ellipse(cx, y, rx, max(2.0, rx * 0.12), SHADOW, None)


def shades(c, cx, cy, r, col=COAL):
    """Sonnenbrille auf einem Katzenkopf (Radius r)."""
    for s in (-1, 1):
        c.rect(cx + s * r * 0.42 - r * 0.32, cy - r * 0.34, cx + s * r * 0.42 + r * 0.32, cy + r * 0.14, col, OUT, 0.8, radius=r * 0.14)
        c.line([(cx + s * r * 0.42 - r * 0.14, cy - r * 0.2), (cx + s * r * 0.42 + r * 0.02, cy - r * 0.2)], WHITE, 0.8)
    c.line([(cx - r * 0.95, cy - r * 0.22), (cx + r * 0.95, cy - r * 0.22)], col, 1.0)


# ---------------------------------------------------------------------------
# Pflanzen
# ---------------------------------------------------------------------------
def spr_palm(bend, seed):
    """Palme mit gebogenem Stamm, Kokosnuessen und dicken Wedeln."""
    def make():
        c = canvas(112, 168)
        shadow(c, 56, 163, 26)
        top = (56 + bend, 48)
        pts = []
        for i in range(13):
            t = i / 12
            pts.append((56 + bend * t * t, 162 - (162 - top[1]) * t, 6.4 - 2.6 * t))
        left = [(x - w, y) for x, y, w in pts]
        right = [(x + w, y) for x, y, w in pts][::-1]
        c.poly(left + right, (196, 142, 88, 255), OUT, 1.5)
        for x, y, w in pts[:-1]:
            c.line([(x - w + 0.6, y), (x, y - 2.4), (x + w - 0.6, y)], (142, 94, 54, 255), 1.1)
        rng = random.Random(seed)
        fronds = [(-172, 48), (-142, 50), (-8, 48), (-38, 50), (-108, 44), (-72, 44), (164, 40), (16, 40)]
        for k, (deg, ln) in enumerate(fronds):
            a = math.radians(deg + rng.uniform(-6, 6))
            ln *= rng.uniform(0.92, 1.06)
            mid, under, over = [], [], []
            for i in range(9):
                t = i / 8
                x = top[0] + math.cos(a) * ln * t
                y = top[1] + math.sin(a) * ln * t + 26 * t * t
                mid.append((x, y))
                w = 7.6 * math.sin(math.pi * min(1, 0.12 + t * 0.88)) + 0.6
                zig = 0.72 if i % 2 else 1.18
                over.append((x, y - w * zig * 0.8))
                under.append((x, y + w * zig))
            col = GREEN if k % 2 else (52, 146, 70, 255)
            c.poly(over + under[::-1], col, OUT, 1.2)
            c.line(mid, GREEN_LT, 1.2)
        for dx, dy in ((-6, 5), (6, 6), (0, 10)):
            c.ellipse(top[0] + dx, top[1] + dy, 5.2, 5.2, (134, 84, 48, 255), OUT, 1.1)
            c.ellipse(top[0] + dx - 1.4, top[1] + dy - 1.6, 1.4, 1.2, (190, 138, 92, 255), None)
        return c.result()
    return make


def spr_fern():
    c = canvas(92, 66)
    shadow(c, 46, 62, 34)
    for k, deg in enumerate((-165, -20, -148, -35, -128, -54, -106, -78, -92)):
        a = math.radians(deg)
        ln = 44 if k > 3 else 40
        mid = [(46 + math.cos(a) * ln * t / 6, 60 + math.sin(a) * ln * t / 6 + 12 * (t / 6) ** 2) for t in range(7)]
        up = [(x, y - 5 * math.sin(math.pi * (i + 0.6) / 7)) for i, (x, y) in enumerate(mid)]
        dn = [(x, y + 5 * math.sin(math.pi * (i + 0.6) / 7)) for i, (x, y) in enumerate(mid)]
        c.poly(up + dn[::-1], [GREEN_DK, GREEN, (92, 188, 84, 255)][k % 3], OUT, 1.0)
        c.line(mid, GREEN_LT, 0.9)
    return c.result()


def spr_hibiscus():
    """Bluehender Busch."""
    c = canvas(88, 64)
    shadow(c, 44, 60, 34)
    rng = random.Random(12)
    for _ in range(24):
        x, y = 12 + rng.random() * 64, 24 + rng.random() * 32
        c.ellipse(x, y, 9, 6, GREEN if rng.random() > 0.45 else GREEN_DK, OUT, 0.9)
    for x, y, col in ((22, 30, PINK), (46, 20, RED), (66, 34, PINK), (38, 44, ORANGE), (58, 50, RED)):
        for k in range(5):
            a = k * math.tau / 5 - 0.6
            c.ellipse(x + math.cos(a) * 5, y + math.sin(a) * 5, 4.6, 4.6, col, OUT, 0.8)
        c.ellipse(x, y, 2.6, 2.6, GOLD, None)
    return c.result()


# ---------------------------------------------------------------------------
# Badegaeste
# ---------------------------------------------------------------------------
def spr_sunbather(fur, cols, cool):
    """Katze unter dem Sonnenschirm: liegt auf dem Handtuch, der Schirm steht schief dahinter."""
    def make():
        c = canvas(128, 116)
        shadow(c, 64, 111, 54)
        c.line([(72, 104), (62, 18)], OUT, 4.2)
        c.line([(72, 104), (62, 18)], WHITE, 2.4)
        n = 6
        for k in range(n):
            a0, a1 = math.pi + k * math.pi / n, math.pi + (k + 1) * math.pi / n
            pts = [(62, 14)] + [(62 + math.cos(a0 + (a1 - a0) * i / 4) * 50, 46 + math.sin(a0 + (a1 - a0) * i / 4) * 34) for i in range(5)]
            c.poly(pts, cols[k % 2], OUT, 1.2)
            c.poly([(62 + math.cos(a0) * 50, 46 + math.sin(a0) * 34), (62 + math.cos(a1) * 50, 46 + math.sin(a1) * 34),
                    (62 + math.cos((a0 + a1) / 2) * 44, 52 + math.sin((a0 + a1) / 2) * 27)], cols[k % 2], OUT, 0.8)
        c.ellipse(62, 12, 3.4, 3.4, GOLD, OUT, 0.9)
        c.poly([(8, 98), (110, 98), (122, 110), (2, 110)], cols[0], OUT, 1.3)
        for k in range(1, 8, 2):
            x0, x1 = 8 + 102 * k / 8, 8 + 102 * (k + 1) / 8
            c.poly([(x0, 98.6), (x1, 98.6), (x1 + (x1 - 59) * 0.17, 109.4), (x0 + (x0 - 59) * 0.17, 109.4)], cols[1], None)
        f, fd = fur
        c.line([(98, 97), (112, 90), (116, 80)], OUT, 6.6)
        c.line([(98, 97), (112, 90), (116, 80)], f, 4.4)
        c.ellipse(72, 95, 32, 10, f, OUT, 1.4)
        c.ellipse(70, 91, 22, 5.5, mix(f, (255, 255, 255), 0.45), None)
        for x in (88, 97):
            c.ellipse(x, 86, 4.2, 8, f, OUT, 1.1)
            c.ellipse(x, 81, 2.4, 2.2, PINK_LT, None)
        draw_cat_head(c, 36, 87, 14, f, fd, not cool)
        if cool:
            shades(c, 36, 87, 14)
        c.rect(12, 86, 20, 100, (255, 170, 60, 255), OUT, 1.0, radius=1.5)   # Drink mit Strohhalm
        c.line([(17, 87), (21, 76)], RED, 1.3)
        return c.result()
    return make


def spr_deckchair():
    """Kater im Liegestuhl mit Sonnenhut und Zeitung."""
    c = canvas(104, 92)
    shadow(c, 54, 88, 42)
    for a, b in (((18, 86), (74, 34)), ((36, 34), (92, 86))):
        c.line([a, b], OUT, 5.0)
        c.line([a, b], WOOD, 3.0)
    c.poly([(14, 74), (36, 60), (72, 28), (86, 34), (54, 66), (30, 82)], BLUE, OUT, 1.4)
    c.poly([(24, 70), (76, 30), (81, 32), (36, 72)], WHITE, None)
    c.ellipse(50, 56, 22, 14, TABBY, OUT, 1.4)
    c.ellipse(47, 53, 13, 8, mix(TABBY, (255, 255, 255), 0.45), None)
    for x, y in ((18, 64), (25, 58)):
        c.ellipse(x, y, 6, 4.2, TABBY, OUT, 1.1)
    draw_cat_head(c, 72, 34, 13, TABBY, TABBY_DK, True)
    c.ellipse(73, 23, 20, 5.5, STRAW, OUT, 1.3)
    c.pieslice(73, 23, 11, 13, 180, 360, STRAW, OUT, 1.3)
    c.rect(62, 19.5, 84, 23, RED, None)
    c.poly([(28, 34), (46, 30), (50, 50), (32, 54)], CREAM, OUT, 1.2)
    c.text(39, 38, "MIAU", 5.4, COAL)
    for k in range(3):
        c.line([(34, 44 + k * 2.6), (46, 41.4 + k * 2.6)], (120, 116, 110, 255), 0.7)
    return c.result()


def spr_volley(flip_arms):
    """Spielende Katze streckt beide Pfoten zum Ball."""
    def make():
        c = canvas(66, 96)
        shadow(c, 33, 92, 20)
        f, fd = FURS[1 if flip_arms else 0]
        for s in (-1, 1):
            c.line([(33 + s * 9, 52), (33 + s * 17, 30), (33 + s * 12, 12)], OUT, 8.4)
            c.line([(33 + s * 9, 52), (33 + s * 17, 30), (33 + s * 12, 12)], f, 6.0)
            c.ellipse(33 + s * 12, 10, 5.4, 5.0, mix(f, (255, 255, 255), 0.35), OUT, 1.1)
            c.line([(33 + s * 6, 74), (33 + s * 10, 88)], OUT, 9.0)
            c.line([(33 + s * 6, 74), (33 + s * 10, 88)], f, 6.6)
        c.ellipse(33, 64, 14, 18, f, OUT, 1.4)
        c.ellipse(33, 61, 7.5, 9, mix(f, (255, 255, 255), 0.45), None)
        c.poly([(19.6, 68), (46.4, 68), (44, 80), (33, 84), (22, 80)], PINK if flip_arms else TURQ, OUT, 1.2)
        for k in range(3):
            c.ellipse(25 + k * 8, 74, 1.6, 1.6, WHITE, None)
        draw_cat_head(c, 33, 40, 13, f, fd, False)
        return c.result()
    return make


def spr_digger():
    """Katze, die mit dem Hinterteil voran begeistert buddelt."""
    c = canvas(92, 74)
    shadow(c, 46, 70, 38)
    c.poly([(4, 70), (22, 50), (38, 44), (50, 70)], SAND, OUT, 1.3)
    c.line([(58, 34), (66, 16), (80, 12)], OUT, 8.0)
    c.line([(58, 34), (66, 16), (80, 12)], GINGER, 5.6)
    c.ellipse(60, 48, 20, 19, GINGER, OUT, 1.5)
    for s in (-1, 1):
        c.ellipse(60 + s * 12, 65, 9, 5.4, mix(GINGER, (255, 255, 255), 0.35), OUT, 1.1)
        for k in (-1, 0, 1):
            c.ellipse(60 + s * 12 + k * 3.4, 64, 1.3, 1.3, NOSE, None)
    for k in range(3):
        c.line([(52 + k * 7, 34), (53 + k * 6, 41)], GINGER_DK, 1.6)
    draw_cat_head(c, 34, 50, 11.5, GINGER, GINGER_DK, True)
    for x, y, r in ((16, 34, 2.6), (8, 24, 2.0), (24, 24, 2.2), (14, 14, 1.7), (30, 14, 1.5), (4, 40, 1.8)):
        c.ellipse(x, y, r, r, SAND, SAND_DK, 0.7)
    return c.result()


def spr_surfer():
    """Katze auf dem Surfbrett, mitten in der Welle."""
    c = canvas(112, 104)
    c.poly([(2, 84), (26, 66), (60, 72), (92, 58), (110, 74), (110, 102), (2, 102)], TURQ_DK, None)
    c.poly([(6, 92), (30, 80), (64, 86), (108, 74), (110, 102), (2, 102)], TURQ, None)
    for x in range(8, 108, 9):
        c.ellipse(x, 78 - 9 * math.sin(x * 0.07), 6, 4.2, WHITE, None)
    c.ellipse(56, 76, 44, 6.4, GOLD, OUT, 1.4)
    c.poly([(16, 75), (96, 75), (96, 77.4), (16, 77.4)], RED, None)
    for x0, x1 in ((48, 38), (62, 76)):
        c.line([(x0, 56), (x1, 73)], OUT, 9.0)
        c.line([(x0, 56), (x1, 73)], BLACKCAT, 6.6)
    c.ellipse(55, 50, 13, 14, BLACKCAT, OUT, 1.4)
    c.ellipse(56, 50, 7, 8, (110, 106, 122, 255), None)
    for a, b in (((46, 44), (26, 34)), ((64, 44), (86, 36))):
        c.line([a, b], OUT, 7.4)
        c.line([a, b], BLACKCAT, 5.2)
    draw_cat_head(c, 55, 26, 13.5, (74, 72, 86, 255), COAL, True)
    shades(c, 55, 26, 13.5, (214, 60, 120, 255))
    return c.result()


def spr_duckfloat():
    """Badeente? Nein: eine Katze im Flamingo-Schwimmring."""
    c = canvas(96, 88)
    c.ellipse(48, 74, 44, 9, (120, 224, 226, 255), None)
    c.ellipse(48, 66, 36, 13, PINK, OUT, 1.5)
    draw_cat_sitting(c, 52, 66, 11, CALICO_W, TABBY_DK, True, 1)
    c.pieslice(48, 66, 36, 13, 0, 180, PINK, None)
    c.ellipse(36, 71, 12, 2.4, PINK_LT, None)
    neck = [(20, 62), (12, 46), (20, 32), (18, 20)]
    c.line(neck, OUT, 9.0)
    c.line(neck, PINK, 6.4)
    c.ellipse(20, 17, 8, 7, PINK, OUT, 1.3)
    c.poly([(26, 14), (36, 20), (26, 21)], COAL, OUT, 1.0)
    c.ellipse(21, 15, 1.7, 2.0, COAL, None)
    return c.result()


# ---------------------------------------------------------------------------
# Buden und Bauwerke
# ---------------------------------------------------------------------------
def awning(c, x0, x1, y0, y1, a, b, n=8):
    w = (x1 - x0) / n
    for k in range(n):
        col = a if k % 2 == 0 else b
        c.rect(x0 + k * w, y0, x0 + (k + 1) * w, y1, col, OUT, 1.0)
        c.pieslice(x0 + (k + 0.5) * w, y1, w / 2, 6, 0, 180, col, OUT, 1.0)


def spr_icestand():
    """Eisbude mit Riesenwaffel auf dem Dach und Verkaeuferin."""
    c = canvas(136, 150)
    shadow(c, 68, 146, 60)
    c.poly([(54, 34), (82, 34), (68, 62)], STRAW, OUT, 1.5)
    for k in range(3):
        c.line([(57 + k * 7, 35), (64 + k * 4, 52)], STRAW_DK, 0.9)
        c.line([(79 - k * 7, 35), (72 - k * 4, 52)], STRAW_DK, 0.9)
    c.ellipse(58, 27, 11, 10, PINK_LT, OUT, 1.4)
    c.ellipse(78, 27, 11, 10, (178, 232, 190, 255), OUT, 1.4)
    c.ellipse(68, 15, 11.5, 11, CREAM, OUT, 1.4)
    c.ellipse(68, 4.6, 3.6, 3.6, RED, OUT, 1.0)
    c.rect(14, 58, 122, 144, (255, 236, 244, 255), OUT, 1.7, radius=3)
    c.rect(24, 78, 112, 106, (74, 62, 92, 255), OUT, 1.3)
    draw_cat_sitting(c, 56, 122, 13, CALICO_W, TABBY_DK, True, 1)
    c.pieslice(56, 86, 9, 9, 180, 360, WHITE, OUT, 1.1)
    c.poly([(84, 90), (94, 90), (89, 104)], STRAW, OUT, 1.0)
    c.ellipse(89, 86, 6.4, 6.0, PINK, OUT, 1.0)
    c.rect(10, 106, 126, 114, WHITE, OUT, 1.4, radius=2)
    c.rect(15.5, 114, 120.5, 143, PINK, None)
    for x in (32, 52, 72, 92, 110):
        c.rect(x - 4, 114, x + 4, 143, (255, 236, 244, 255), None)
    c.rect(38, 119, 98, 138, GOLD, OUT, 1.3, radius=4)
    c.text(68, 129, "MIAU-EIS", 11.5, RED, stroke=0.7, stroke_fill=WHITE)
    awning(c, 8, 128, 58, 72, PINK, WHITE)
    return c.result()


def spr_fries():
    """Pommesbude. Auf dem Dach wartet die Moewe."""
    c = canvas(136, 150)
    shadow(c, 68, 146, 60)
    c.rect(14, 56, 122, 144, (255, 232, 150, 255), OUT, 1.7, radius=3)
    c.rect(24, 78, 112, 106, (90, 58, 48, 255), OUT, 1.3)
    draw_cat_sitting(c, 82, 124, 14, GINGER, GINGER_DK, False, 1)
    c.rect(73, 73, 91, 82, WHITE, OUT, 1.1, radius=3)
    for k in range(7):
        x = 34 + k * 3.2
        c.rect(x, 78 - (k % 3) * 4, x + 3, 98, GOLD, OUT, 0.7)
    c.poly([(31, 92), (60, 92), (56, 107), (35, 107)], RED, OUT, 1.2)
    c.rect(10, 106, 126, 114, WHITE, OUT, 1.4, radius=2)
    c.rect(15.5, 114, 120.5, 143, RED, None)
    c.rect(28, 119, 108, 138, WHITE, OUT, 1.3, radius=4)
    c.text(68, 129, "PFOTEN-POMMES", 7.4, RED)
    awning(c, 8, 128, 56, 72, RED, WHITE)
    # Moewe mit einer geklauten Pommes
    c.ellipse(66, 36, 19, 12, WHITE, OUT, 1.5)
    c.poly([(52, 34), (30, 30), (50, 44)], (176, 186, 204, 255), OUT, 1.2)
    c.ellipse(86, 22, 10, 9.4, WHITE, OUT, 1.4)
    c.poly([(94, 20), (110, 25), (94, 28)], ORANGE, OUT, 1.1)
    c.rect(101, 21, 104, 36, GOLD, OUT, 0.8)
    c.ellipse(89, 19.6, 2.4, 2.8, WHITE, OUT, 0.8)
    c.ellipse(89.8, 20, 1.2, 1.5, COAL, None)
    c.line([(84, 14.6), (92, 16.4)], COAL, 1.4)
    for x in (62, 72):
        c.line([(x, 47), (x, 55)], ORANGE_DK, 1.8)
    return c.result()


def spr_lighthouse():
    c = canvas(88, 176)
    shadow(c, 44, 171, 36)
    c.poly([(10, 170), (22, 156), (66, 156), (78, 170)], (150, 146, 152, 255), OUT, 1.5)
    for k in range(5):
        y0, y1 = 48 + k * 22, 70 + k * 22
        w0, w1 = 13 + k * 1.9, 13 + (k + 1) * 1.9
        c.poly([(44 - w0, y0), (44 + w0, y0), (44 + w1, y1), (44 - w1, y1)], RED if k % 2 == 0 else WHITE, OUT, 1.4)
    c.rect(28, 42, 60, 49, WHITE, OUT, 1.4)
    c.rect(33, 22, 55, 42, (255, 238, 150, 255), OUT, 1.4)
    draw_cat_head(c, 44, 34, 7.4, BLACKCAT, COAL, False)
    c.poly([(28, 23), (44, 6), (60, 23)], RED, OUT, 1.5)
    c.ellipse(44, 6, 2.8, 2.8, GOLD, OUT, 0.9)
    c.rect(38, 138, 50, 157, WOOD_DK, OUT, 1.2, radius=5)
    return c.result()


def spr_tiki():
    """Katzen-Tiki: Holzfigur mit grossen Augen und noch groesserem Grinsen."""
    c = canvas(76, 132)
    shadow(c, 38, 128, 28)
    c.rect(14, 24, 62, 128, WOOD, OUT, 1.8, radius=5)
    for s in (-1, 1):
        c.poly([(38 + s * 24, 34), (38 + s * 22, 6), (38 + s * 6, 24)], WOOD, OUT, 1.6)
        c.poly([(38 + s * 20, 26), (38 + s * 19, 14), (38 + s * 12, 24)], ORANGE, None)
        c.ellipse(38 + s * 11, 46, 9, 9, WHITE, OUT, 1.6)
        c.ellipse(38 + s * 11, 47, 3, 6, COAL, None)
        c.line([(38 + s * 3, 35), (38 + s * 20, 31)], WOOD_DK, 3.0)
    c.poly([(32, 58), (44, 58), (38, 65)], RED, OUT, 1.2)
    c.rect(20, 72, 56, 90, (70, 30, 36, 255), OUT, 1.5, radius=4)
    for k in range(5):
        c.poly([(21 + k * 7, 73), (28 + k * 7, 73), (24.5 + k * 7, 80)], WHITE, None)
        c.poly([(21 + k * 7, 89), (28 + k * 7, 89), (24.5 + k * 7, 82)], WHITE, None)
    for y, col in ((98, RED), (106, GOLD), (114, TURQ)):
        for k in range(6):
            x = 15.5 + k * 7.6
            c.poly([(x, y), (x + 7.6, y), (x + 3.8, y + 6.5)], col, OUT, 0.7)
    return c.result()


def spr_scoop():
    """Riesige Katzenklo-Schaufel, steckt im Sand."""
    c = canvas(96, 168)
    shadow(c, 48, 163, 32)
    c.rect(40, 6, 56, 82, TURQ, OUT, 1.7, radius=7)
    c.ellipse(48, 16, 3.4, 3.4, (30, 90, 110, 255), OUT, 1.0)
    c.poly([(16, 78), (80, 78), (84, 150), (12, 150)], TURQ, OUT, 1.8)
    c.poly([(22, 84), (74, 84), (76, 92), (20, 92)], (130, 232, 232, 255), None)
    for k in range(5):
        c.rect(22 + k * 11.2, 98, 28 + k * 11.2, 144, (30, 104, 124, 255), OUT, 0.9, radius=3)
    c.poly([(2, 166), (12, 150), (28, 142), (48, 148), (70, 141), (86, 150), (94, 166)], SAND, OUT, 1.4)
    return c.result()


def spr_heap():
    """Ein Haeufchen, sorgfaeltig zugescharrt. Fast."""
    c = canvas(84, 66)
    shadow(c, 42, 62, 34)
    c.poly([(4, 62), (18, 44), (34, 36), (52, 38), (68, 48), (80, 62)], SAND, OUT, 1.4)
    for y, w, col in ((37, 12, (142, 92, 58, 255)), (29, 9, (156, 104, 66, 255)), (22, 5.6, (170, 116, 76, 255))):
        c.ellipse(42, y, w, 5.6, col, OUT, 1.3)
    c.poly([(8, 62), (22, 48), (36, 44), (50, 45), (66, 52), (78, 62)], SAND, None)
    for x, y in ((20, 18), (62, 14), (70, 28)):
        c.ellipse(x, y, 1.7, 1.5, COAL, None)
        for s in (-1, 1):
            c.ellipse(x + s * 2.2, y - 1.6, 2.0, 1.2, (210, 226, 240, 255), OUT, 0.4)
    for x in (30, 52):
        c.line([(x, 12), (x + 3, 8), (x, 4)], GREEN_LT, 1.3)
    return c.result()


def spr_minicastle():
    c = canvas(96, 74)
    shadow(c, 48, 70, 42)
    for x0, x1, y in ((8, 28, 30), (68, 88, 30), (34, 62, 18)):
        c.rect(x0, y, x1, 69, SAND, OUT, 1.4)
        n = 3
        w = (x1 - x0) / (n * 2 - 1)
        for k in range(n):
            c.rect(x0 + 2 * k * w, y - 5, x0 + (2 * k + 1) * w, y + 1, SAND, OUT, 1.1)
    c.rect(26, 46, 70, 69, SAND, OUT, 1.4)
    c.pieslice(48, 69, 8, 16, 180, 360, SAND_DK, OUT, 1.1)
    c.line([(48, 13), (48, 1)], OUT, 1.4)
    c.poly([(48, 1), (62, 4.5), (48, 8)], RED, OUT, 0.9)
    rng = random.Random(4)
    for _ in range(30):
        c.ellipse(10 + rng.random() * 76, 34 + rng.random() * 32, 0.8, 0.8, SAND_DK, None)
    return c.result()


def spr_boards():
    """Surfbretter stecken nebeneinander im Sand."""
    c = canvas(84, 116)
    shadow(c, 42, 112, 36)
    for x, a, b, t in ((18, TURQ, WHITE, 10), (42, RED, GOLD, 4), (66, BLUE, PINK_LT, 14)):
        c.poly([(x, t), (x + 9, t + 22), (x + 10, 70), (x + 7, 112), (x - 7, 112), (x - 10, 70), (x - 9, t + 22)], a, OUT, 1.5)
        c.line([(x, t + 6), (x, 110)], b, 2.4)
        c.line([(x - 8, 60), (x + 8, 52)], b, 3.4)
    return c.result()


def spr_boat():
    """Segelboot mit Fischskelett auf dem Segel."""
    c = canvas(116, 128)
    c.line([(56, 8), (56, 100)], OUT, 4.0)
    c.line([(56, 8), (56, 100)], WOOD, 2.2)
    c.poly([(60, 12), (102, 88), (60, 88)], WHITE, OUT, 1.6)
    c.poly([(52, 24), (52, 88), (18, 88)], PINK_LT, OUT, 1.6)
    c.line([(67, 68), (84, 68)], COAL, 1.6)
    for k in range(4):
        c.line([(70 + k * 3.6, 64), (70 + k * 3.6, 72)], COAL, 1.1)
    c.poly([(84, 63), (92, 68), (84, 73)], COAL, None)
    c.poly([(67, 68), (62, 63), (62, 73)], COAL, None)
    c.poly([(8, 94), (108, 94), (92, 118), (24, 118)], RED, OUT, 1.7)
    c.poly([(8, 94), (108, 94), (105, 99), (11, 99)], WHITE, None)
    draw_cat_head(c, 32, 88, 8.4, TABBY, TABBY_DK, True)
    c.poly([(10, 119), (106, 119), (98, 126), (20, 126)], (214, 246, 248, 255), None)
    return c.result()


def spr_whale():
    """Wal draussen im Meer: laechelt und pustet. (Der zum Drueberhuepfen ist aus Dreiecken gebaut.)"""
    c = canvas(132, 104)
    blue, blue_dk = (74, 132, 206, 255), (46, 92, 162, 255)
    c.line([(52, 44), (52, 24)], (200, 240, 255, 255), 4.0)
    for s in (-1, 1):
        c.line([(52, 24), (52 + s * 9, 12), (52 + s * 17, 22)], (200, 240, 255, 255), 3.4)
    c.poly([(100, 66), (114, 34), (102, 28), (120, 30), (130, 20), (128, 40), (118, 78)], blue, OUT, 1.6)
    c.pieslice(58, 90, 52, 48, 180, 360, blue, OUT, 1.8)
    c.poly([(8, 82), (24, 74), (70, 76), (84, 90), (8, 90)], WHITE, None)
    for k in range(4):
        c.line([(16 + k * 14, 79), (14 + k * 15, 89)], (190, 206, 224, 255), 1.1)
    c.ellipse(34, 64, 4.6, 5.4, WHITE, OUT, 1.1)
    c.ellipse(33, 65, 2.4, 3.2, COAL, None)
    c.ellipse(26, 72, 5, 2.6, PINK, None)
    c.line([(10, 78), (24, 78), (34, 73)], blue_dk, 1.6)
    c.poly([(2, 89), (126, 89), (118, 100), (10, 100)], (150, 230, 232, 255), None)
    return c.result()


def spr_gull():
    c = canvas(92, 56)
    c.poly([(40, 30), (16, 8), (2, 16), (30, 38)], (186, 196, 212, 255), OUT, 1.5)
    c.poly([(52, 30), (76, 8), (90, 16), (62, 38)], (186, 196, 212, 255), OUT, 1.5)
    c.ellipse(46, 36, 15, 11, WHITE, OUT, 1.5)
    c.ellipse(46, 24, 10, 9.4, WHITE, OUT, 1.4)
    c.poly([(41, 26), (51, 26), (46, 34)], ORANGE, OUT, 1.0)
    for s in (-1, 1):
        c.ellipse(46 + s * 4.4, 21, 2.6, 3.0, WHITE, OUT, 0.8)
        c.ellipse(46 + s * 3.6, 21.6, 1.2, 1.6, COAL, None)
        c.line([(46 + s * 8, 15.6), (46 + s * 2, 18)], COAL, 1.3)
        c.line([(46 + s * 5, 46), (46 + s * 5, 52)], ORANGE_DK, 1.8)
    return c.result()


def spr_crab():
    c = canvas(84, 60)
    shadow(c, 42, 56, 28)
    for s in (-1, 1):
        for k in range(3):
            c.line([(42 + s * 16, 42 + k * 3), (42 + s * (28 + k * 2), 40 + k * 5), (42 + s * (30 + k), 52 + k * 1.5)], RED_DK, 2.6)
        c.line([(42 + s * 18, 34), (42 + s * 30, 24)], OUT, 6.0)
        c.line([(42 + s * 18, 34), (42 + s * 30, 24)], RED, 4.0)
        c.ellipse(42 + s * 32, 15, 9, 9.6, RED, OUT, 1.4)
        c.poly([(42 + s * 32, 14), (42 + s * 27, 2), (42 + s * 38, 3)], (0, 0, 0, 0), None)
        c.line([(42 + s * 8, 28), (42 + s * 8, 18)], RED, 2.6)
        c.ellipse(42 + s * 8, 15, 5, 5.4, WHITE, OUT, 1.1)
        c.ellipse(42 + s * 7, 16, 2.2, 2.8, COAL, None)
    c.ellipse(42, 40, 24, 14, RED, OUT, 1.6)
    c.ellipse(36, 34, 9, 3.4, (255, 140, 130, 255), None)
    c.pieslice(42, 43, 8, 5, 0, 180, WHITE, OUT, 1.0)
    return c.result()


def spr_dancer(k):
    """Polonaese-Katze mit Blumenkette und Partyhut."""
    f, fd = FURS[k]

    def make():
        c = canvas(68, 92)
        shadow(c, 34, 88, 20)
        for s in (-1, 1):
            up = s if k % 2 == 0 else -s
            c.line([(34 + s * 9, 56), (34 + s * 22, 56 - up * 14)], OUT, 8.0)
            c.line([(34 + s * 9, 56), (34 + s * 22, 56 - up * 14)], f, 5.6)
            c.line([(34 + s * 6, 74), (34 + s * 11, 85)], OUT, 9.0)
            c.line([(34 + s * 6, 74), (34 + s * 11, 85)], f, 6.6)
        c.ellipse(34, 64, 13, 17, f, OUT, 1.4)
        for j in range(9):
            a = math.pi * j / 8
            c.ellipse(34 + math.cos(a) * 13, 50 + math.sin(a) * 11, 3.5, 3.5, [PINK, GOLD, WHITE, TURQ][j % 4], OUT, 0.8)
        draw_cat_head(c, 34, 36, 13, f, fd, True)
        c.poly([(24, 24), (44, 24), (34, 3)], [TURQ, PINK, GOLD, RED][k], OUT, 1.2)
        c.line([(27, 18.5), (41, 18.5)], WHITE, 1.6)
        c.ellipse(34, 3.6, 3.2, 3.2, GOLD, OUT, 0.8)
        return c.result()
    return make


def spr_sign(text, col, icon):
    """Treibholz-Schild; text zweizeilig mit | getrennt."""
    def make():
        c = canvas(150, 84)
        for x in (32, 118):
            c.rect(x - 3, 40, x + 3, 82, WOOD_DK, OUT, 1.0)
        c.poly([(4, 8), (142, 4), (147, 46), (8, 50)], WOOD, OUT, 1.8)
        c.poly([(10, 12), (137, 8), (141, 42), (13, 45)], col, None)
        lines = text.split("|")
        for i, ln in enumerate(lines):
            size = min(15 if len(lines) == 1 else 12.5, 128 / max(1, len(ln)) * 1.32)
            c.text(75, 27 + (i - (len(lines) - 1) / 2) * 14.5, ln, size, WHITE, stroke=0.9)
        if icon == "paw":
            for dx, dy, r in ((0, 3, 4.2), (-4.6, -2.4, 1.9), (0, -4.6, 2.0), (4.6, -2.4, 1.9)):
                c.ellipse(130 + dx, 62 + dy, r, r, GOLD, OUT, 0.7)
        return c.result()
    return make


def spr_banner():
    c = canvas(208, 52)
    c.poly([(4, 10), (204, 10), (198, 44), (10, 44)], TURQ, OUT, 1.8)
    for k in range(25):
        c.ellipse(6 + k * 8.2, 44, 5, 5, WHITE, None)
    c.poly([(4, 10), (204, 10), (203, 15), (5, 15)], WHITE, None)
    for x in (21, 187):
        c.ellipse(x, 29, 9, 8.4, GOLD, OUT, 1.1)
        for j in range(8):
            a = j * math.pi / 4
            c.line([(x + math.cos(a) * 11, 29 + math.sin(a) * 10), (x + math.cos(a) * 14, 29 + math.sin(a) * 12.5)], GOLD, 1.6)
        shades(c, x, 29, 8)
    c.text(104, 28, "SCHNURRSTRAND", 14.5, WHITE, stroke=1.3)
    return c.result()


def spr_coconut():
    c = canvas(44, 44)
    c.ellipse(22, 23, 18, 18, (134, 84, 48, 255), OUT, 1.6)
    for x, y in ((16, 17), (26, 16), (21, 25)):
        c.ellipse(x, y, 2.6, 2.6, (70, 40, 26, 255), None)
    return c.result()


# ---------------------------------------------------------------------------
# Texturen (32x32, kachelbar)
# ---------------------------------------------------------------------------
def _im(a):
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB")


def tex_sand():
    a = tex_noise(3, (243, 217, 158), (14, 14, 14), 0.02, (255, 244, 212)).astype(np.float32)
    y, x = np.mgrid[0:32, 0:32]
    a += (np.sin((y + 2.2 * np.sin(x * math.tau / 32)) * math.tau / 8) * 5)[:, :, None]     # Rippel
    return _im(a)


def tex_wet():
    a = tex_noise(8, (206, 172, 116), (10, 10, 10), 0.012, (236, 220, 190)).astype(np.float32)
    return _im(a)


def tex_boards():
    """Holzbohlen quer zur Fahrt, mit Naegeln."""
    a = np.zeros((32, 32, 3), np.float32)
    rng = np.random.default_rng(6)
    for r in range(4):
        base = np.array([(204, 160, 108), (192, 146, 94), (212, 170, 118), (186, 140, 90)][r], np.float32)
        a[r * 8:r * 8 + 8] = base + rng.normal(0, 4, (1, 32, 1)) + rng.normal(0, 3, (8, 32, 1))
        a[r * 8 + 7] = (112, 76, 46)
        a[r * 8] += 12
        for x in (3, 28):
            a[r * 8 + 3, x] = (96, 78, 66)
    return _im(a)


def _waves(base, hi, seed, k):
    y, x = np.mgrid[0:32, 0:32].astype(np.float32)
    w = math.tau / 32
    v = np.sin((x * 2 + 3 * np.sin(y * w * 2)) * w) + np.sin((y * 3 + 4 * np.sin(x * w + seed)) * w)
    a = np.array(base, np.float32) + v[:, :, None] * k
    crest = np.abs(v - 0.9) < 0.16
    a[crest] = hi
    return a


def tex_sea():
    return _im(_waves((38, 152, 196), (150, 226, 236), 1.0, 9))


def tex_foam():
    """Schaumkante: oben weiss, unten Wasser."""
    a = _waves((92, 206, 216), (220, 250, 250), 2.0, 6)
    rng = np.random.default_rng(9)
    for x in range(32):
        h = 9 + 4 * math.sin(x * math.tau / 32) + 2 * math.sin(x * math.tau / 10.67) + rng.uniform(-0.8, 0.8)
        a[:int(h), x] = (252, 254, 254)
        a[int(h):int(h) + 2, x] = (206, 242, 244)
    return _im(a)


def tex_jungle():
    a = tex_noise(14, (84, 148, 62), (22, 26, 16), 0.05, (128, 188, 84)).astype(np.float32)
    return _im(a)


def tex_path():
    a = tex_noise(21, (178, 132, 84), (18, 16, 13), 0.03, (206, 166, 116)).astype(np.float32)
    a[:, 7:10] -= 14
    a[:, 22:25] -= 14
    return _im(a)


def tex_track():
    """Fester Sand mit Reifenspuren."""
    a = tex_noise(31, (226, 192, 130), (12, 12, 11), 0.015, (250, 232, 190)).astype(np.float32)
    for x0 in (6, 21):
        for y in range(0, 32, 4):
            a[y:y + 2, x0:x0 + 5] -= 22
    return _im(a)


def tex_litter():
    """Katzenstreu: helle Kluempchen, blaue Duftperlen."""
    a = tex_noise(40, (232, 226, 212), (24, 24, 24), 0.0).astype(np.float32)
    rng = np.random.default_rng(41)
    for _ in range(34):
        x, y = rng.integers(0, 32, 2)
        col = (108, 178, 226) if rng.random() < 0.42 else (196, 188, 172)
        for dx, dy in ((0, 0), (1, 0), (0, 1)):
            a[(y + dy) % 32, (x + dx) % 32] = col
    return _im(a)


def tex_rock():
    return _im(tex_noise(52, (124, 104, 98), (34, 30, 28), 0.03, (160, 138, 126)))


def tex_lava():
    a = _waves((240, 96, 24), (255, 226, 96), 0.4, 26)
    return _im(a)


def tex_castle():
    """Sandburgmauer: gestempelte Eimerbloecke."""
    a = tex_noise(61, (238, 206, 142), (10, 10, 9), 0.01, (255, 238, 196)).astype(np.float32)
    for r in range(4):
        a[r * 8 + 7] = (196, 158, 98)
        for x in range(0, 32, 16):
            a[r * 8:r * 8 + 7, (x + (8 if r % 2 else 0)) % 32] = (204, 166, 106)
    return _im(a)


# ---------------------------------------------------------------------------
# Himmel
# ---------------------------------------------------------------------------
def pano(sunset):
    """512x128, nahtlos: Himmel mit Wolken, unten Meer mit Inseln am Horizont."""
    W, H, S = 512, 128, 2
    im = Image.new("RGB", (W * S, H * S))
    d = ImageDraw.Draw(im)
    top, low = ((74, 44, 122), (255, 158, 92)) if sunset else ((58, 150, 232), (196, 236, 250))
    sea_far, sea_near = ((232, 126, 112), (110, 66, 128)) if sunset else ((66, 176, 208), (38, 152, 196))
    hor = 102 * S
    for y in range(H * S):
        if y < hor:
            t = (y / hor) ** (1.3 if sunset else 1.0)
            col = mix(top, low, t)[:3]
        else:
            col = mix(sea_far, sea_near, (y - hor) / (H * S - hor))[:3]
        d.line([(0, y), (W * S, y)], fill=col)
    # Sonne
    sx, sy, r = (330 * S, 84 * S, 17 * S) if sunset else (350 * S, 26 * S, 11 * S)
    glow = Image.new("L", im.size, 0)
    ImageDraw.Draw(glow).ellipse([sx - r * 2.3, sy - r * 2.3, sx + r * 2.3, sy + r * 2.3], fill=150)
    glow = glow.filter(ImageFilter.GaussianBlur(r * 0.7))
    im.paste(Image.new("RGB", im.size, (255, 214, 120) if sunset else (255, 252, 224)), (0, 0), glow)
    d = ImageDraw.Draw(im)
    d.ellipse([sx - r, sy - r, sx + r, sy + r], fill=(255, 236, 150) if sunset else (255, 252, 214))
    if sunset:
        d.rectangle([sx - r, hor, sx + r, sy + r + 2], fill=sea_far)
        for k in range(9):
            w = (16 - k * 1.3) * S
            d.rectangle([sx - w, hor + 2 * S + k * 2.6 * S, sx + w, hor + 3 * S + k * 2.6 * S], fill=(255, 220, 140))
    # Wolken aus Kreisen, unten flach
    rng = random.Random(5)
    lit, dark = ((255, 190, 160), (196, 104, 140)) if sunset else ((255, 255, 255), (214, 234, 246))
    for _ in range(11):
        cx, cy, s = rng.random() * W, 24 + rng.random() * 54, 0.6 + rng.random() * 0.8
        for ox in (-W, 0, W):
            for col, dy in ((dark, 2.2), (lit, 0)):
                for k in range(6):
                    x = (cx + ox + (k - 2.5) * 8 * s) * S
                    rr = (5.5 + 5 * math.sin(math.pi * (k + 0.5) / 6)) * s * S
                    y = (cy + dy) * S
                    d.pieslice([x - rr, y - rr, x + rr, y + rr], 180, 360, fill=col)
    # Inselchen am Horizont, eines sieht aus wie eine schlafende Katze
    isl = (112, 58, 108) if sunset else (92, 172, 150)
    for cx, w, h in ((60, 34, 7), (196, 22, 5), (452, 30, 8)):
        d.pieslice([(cx - w) * S, hor - h * S, (cx + w) * S, hor + h * S], 180, 360, fill=isl)
    d.pieslice([238 * S, hor - 12 * S, 282 * S, hor + 12 * S], 180, 360, fill=isl)
    d.pieslice([224 * S, hor - 9 * S, 246 * S, hor + 9 * S], 180, 360, fill=isl)
    for x in (227, 238):
        d.polygon([(x * S, hor - 6 * S), ((x + 2.5) * S, hor - 13 * S), ((x + 6) * S, hor - 7 * S)], fill=isl)
    return im.resize((W, H), Image.LANCZOS)


STRIPES = [(RED, WHITE), (TURQ, CREAM), (GOLD, PINK)]
SPRITES = {
    "palm_a": spr_palm(20, 3), "palm_b": spr_palm(-14, 8), "fern": spr_fern, "hibiscus": spr_hibiscus,
    "sun_a": spr_sunbather(FURS[0], STRIPES[0], True), "sun_b": spr_sunbather(FURS[3], STRIPES[1], False),
    "sun_c": spr_sunbather(FURS[1], STRIPES[2], True),
    "deckchair": spr_deckchair, "volley_a": spr_volley(False), "volley_b": spr_volley(True), "digger": spr_digger,
    "surfer": spr_surfer, "flamingo": spr_duckfloat, "icestand": spr_icestand, "fries": spr_fries,
    "lighthouse": spr_lighthouse, "tiki": spr_tiki, "scoop": spr_scoop, "heap": spr_heap, "castle": spr_minicastle,
    "boards": spr_boards, "boat": spr_boat, "whale": spr_whale, "gull": spr_gull, "crab": spr_crab, "coconut": spr_coconut,
    "dance_a": spr_dancer(0), "dance_b": spr_dancer(1), "dance_c": spr_dancer(3),
    "sign_pier": spr_sign("STEG|NICHT SCHUBSEN!", BLUE_DK, "paw"), "sign_jungle": spr_sign("DSCHUNGEL|VULKAN SCHNARCHT", GREEN_DK, "paw"),
    "sign_lagoon": spr_sign("LAGUNE|NUR BEI EBBE", TURQ_DK, "paw"), "sign_litter": spr_sign("GROSSES GESCHÄFT?|BITTE ZUSCHARREN!", (146, 96, 60, 255), "paw"),
    "banner": spr_banner,
}
TEXTURES = {
    "sand": tex_sand, "wet": tex_wet, "boards": tex_boards, "sea": tex_sea, "foam": tex_foam, "jungle": tex_jungle, "path": tex_path,
    "track": tex_track, "litter": tex_litter, "rock": tex_rock, "lava": tex_lava, "castle": tex_castle,
}


def build_all(out_dir: Path, sheet: Path | None = None):
    global RES
    made = []

    def save(im, name):
        p = out_dir / name
        im.save(p)
        if not name.startswith("tex_"):
            write_r565(p)

    for name, fn in SPRITES.items():
        RES = 2
        save(fn(), f"hd_s12_{name}.png")
        RES = 1
        im = fn()
        save(im, f"prop_s12_{name}.png")
        made.append((name, im))
    for name, fn in TEXTURES.items():
        im = fn()
        save(im, f"tex_s12_{name}.png")
        made.append((name, im.resize((96, 96), Image.NEAREST)))
    for name, sunset in (("pano_track12.png", False), ("pano_track12b.png", True)):
        im = pano(sunset)
        save(im, name)
        made.append((name, im))
    print(f"track12 assets: {len(SPRITES)} Sprites, {len(TEXTURES)} Texturen, 2 Himmel -> {out_dir}")
    if sheet:
        contact_sheet(made, None, sheet, cols=10, cell=150)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(SPR_DIR))
    ap.add_argument("--sheet", default=None)
    a = ap.parse_args()
    build_all(Path(a.out), Path(a.sheet) if a.sheet else None)
    return 0


if __name__ == "__main__":
    sys.exit(main())
