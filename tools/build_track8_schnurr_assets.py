"""Erzeugt alle Grafiken fuer Lola-Kart Strecke 8 "Schnurrstueble-Weihnacht".

Komplett prozedural (nur Pillow + numpy, keine externen Bildquellen), damit die
Assets jederzeit reproduzierbar sind und ohne Lizenzfragen im Repo liegen.

Erzeugt in sd_games_examples/lola_kart/sprites/:
  Panorama (512x128, blaue Stunde):  pano_track8.png
  Billboard-Props (prop_j8_*.png):   Tannen, Christbaum, Schneemaenner, Geschenke,
                                     Laterne, Gluehweinstand, Rodler, Rentier,
                                     Rentierschlitten, verschneite Autos, Schilder,
                                     Ski, Schnee-Lola, Holzstapel, Schneehaufen,
                                     Hochsitz, Dachkatze, Start-Banner
  32x32-Kacheltexturen (tex_j8_*.png) fuer r3d.load_tex()

Zusaetzlich werden fuer prop_*/pano_* die .r565-Caches erzeugt (gleiches Format
wie tools/gen_raw_sprites.py).

Aufruf:
  python tools/build_track8_schnurr_assets.py            # erzeugt alle Dateien
  python tools/build_track8_schnurr_assets.py --sheet x.png  # zusaetzlich Kontaktbogen
"""

from __future__ import annotations

import argparse
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from lola_sprite_kit import Canvas, contact_sheet, mix, tex_noise, with_alpha, write_r565  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[1]
SPR_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart" / "sprites"


# ---------------------------------------------------------------------------
# Farbpalette "Blaue Stunde": kuehles Umgebungslicht, warme Lichtquellen
# ---------------------------------------------------------------------------
OUT = (24, 28, 48, 255)          # Comic-Kontur
SNOW_HI = (240, 246, 255, 255)
SNOW = (204, 218, 244, 255)
SNOW_SH = (150, 170, 214, 255)
SNOW_DEEP = (108, 128, 184, 255)
FIR = (36, 92, 84, 255)
FIR_DK = (20, 58, 60, 255)
FIR_HI = (62, 124, 104, 255)
WOOD = (124, 80, 50, 255)
WOOD_DK = (80, 50, 32, 255)
WOOD_HI = (166, 114, 70, 255)
WARM = (255, 208, 122, 255)
WARM_HI = (255, 244, 200, 255)
GLOW = (255, 168, 64, 255)
RED = (214, 44, 56, 255)
RED_DK = (146, 24, 40, 255)
RED_HI = (246, 104, 108, 255)
GREEN = (40, 146, 72, 255)
GREEN_DK = (24, 96, 52, 255)
GOLD = (246, 196, 62, 255)
GOLD_DK = (178, 124, 32, 255)
BLUE = (62, 112, 206, 255)
BLUE_DK = (36, 66, 140, 255)
COAL = (30, 30, 38, 255)
CARROT = (244, 128, 34, 255)
SKIN = (250, 214, 182, 255)
FUR = (146, 104, 72, 255)
FUR_DK = (98, 66, 44, 255)
FUR_LT = (206, 170, 128, 255)
TABBY = (150, 136, 122, 255)
TABBY_DK = (84, 74, 66, 255)
WHITE = (250, 250, 252, 255)
STEEL = (150, 160, 178, 255)
STEEL_DK = (90, 98, 116, 255)


# ---------------------------------------------------------------------------
# Wiederverwendbare Bauteile
# ---------------------------------------------------------------------------
def draw_snow_mound(c: Canvas, cx, by, rx, ry):
    c.ellipse(cx, by, rx, ry, SNOW, OUT, 1.2)
    c.ellipse(cx - rx * 0.25, by - ry * 0.25, rx * 0.55, ry * 0.45, SNOW_HI, None)


def draw_fir(c: Canvas, cx, top, bottom, half_w, tiers=5, snow=1.0, lights=False, rng=None):
    """Verschneite Tanne aus gestaffelten Zackenschichten mit Schneekappen."""
    rng = rng or random.Random(7)
    trunk_h = (bottom - top) * 0.10
    c.rect(cx - half_w * 0.12, bottom - trunk_h - 2, cx + half_w * 0.12, bottom, WOOD_DK, OUT, 1.2)
    body_bot = bottom - trunk_h
    tier_h = (body_bot - top) / (tiers * 0.78 + 0.22)
    ornaments = []
    for k in range(tiers):
        t0 = top + k * tier_h * 0.78
        t1 = t0 + tier_h * 1.05
        frac = (k + 1) / tiers
        hw = half_w * (0.30 + 0.70 * frac)
        teeth = 3 + k
        pts = [(cx, t0)]
        # rechte Flanke
        pts.append((cx + hw, t1))
        for i in range(teeth, -1, -1):
            x = cx - hw + (2 * hw) * i / teeth
            pts.append((x, t1 - (tier_h * 0.16 if i % 2 else 0)))
        pts.append((cx - hw, t1))
        c.poly(pts, FIR, OUT, 1.3)
        # Lichtkante links (Mondlicht) / Schatten rechts
        c.poly([(cx, t0 + 2), (cx - hw * 0.82, t1 - 2), (cx - hw * 0.35, t1 - 3)], FIR_HI, None)
        c.poly([(cx + 1, t0 + 3), (cx + hw * 0.85, t1 - 1), (cx + hw * 0.45, t1 - 2)], FIR_DK, None)
        # Schneekappe mit Tropfen
        if snow > 0:
            sh = tier_h * (0.42 * snow + 0.1)
            sp = [(cx, t0 - 0.5), (cx + hw * 0.62, t0 + sh * 1.15)]
            drips = 4 + k
            for i in range(drips, -1, -1):
                x = cx - hw * 0.62 + (1.24 * hw) * i / drips
                y = t0 + sh * (1.0 + (0.45 if i % 2 else 0.0)) * (0.75 + 0.25 * abs(i / drips - 0.5) * 2)
                sp.append((x, y))
            sp.append((cx - hw * 0.62, t0 + sh * 1.15))
            c.poly(sp, SNOW, OUT, 1.0)
            c.poly([(cx, t0 + 1), (cx - hw * 0.5, t0 + sh * 0.9), (cx - hw * 0.1, t0 + sh * 0.7)], SNOW_HI, None)
            c.poly([(cx + 1, t0 + 2), (cx + hw * 0.55, t0 + sh * 1.05), (cx + hw * 0.25, t0 + sh * 0.95)], SNOW_SH, None)
        if lights:
            for i in range(teeth):
                x = cx - hw * 0.8 + 1.6 * hw * (i + 0.5) / teeth
                y = t1 - tier_h * 0.28 + rng.uniform(-1.5, 1.5)
                ornaments.append((x, y, k))
    return ornaments


# ---------------------------------------------------------------------------
# Einzelne Sprites
# ---------------------------------------------------------------------------
def spr_fir():
    c = Canvas(80, 128)
    draw_fir(c, 40, 4, 126, 37, tiers=5)
    return c.result()


def spr_fir_small():
    c = Canvas(64, 92)
    draw_fir(c, 32, 4, 90, 29, tiers=4, snow=1.3)
    return c.result()


def spr_xmastree():
    c = Canvas(112, 150)
    rng = random.Random(11)
    c.glow(56, 80, 52, GLOW, 70)
    orn = draw_fir(c, 56, 18, 140, 50, tiers=5, snow=0.8, lights=True, rng=rng)
    # Lichterkette als Girlanden-Bogen
    for k in range(5):
        y = 40 + k * 19
        hw = 12 + k * 8
        pts = [(56 - hw + 2 * hw * t / 10, y + 6 * math.sin(math.pi * t / 10)) for t in range(11)]
        c.line(pts, (60, 40, 30, 255), 0.8)
        for i, (x, yy) in enumerate(pts[1:-1]):
            col = [WARM_HI, (255, 120, 120, 255), (140, 220, 255, 255), WARM][i % 4]
            c.glow(x, yy, 3.2, col, 150)
            c.ellipse(x, yy, 1.3, 1.3, col, None)
    # Kugeln
    cols = [RED, GOLD, BLUE, (220, 60, 160, 255)]
    for i, (x, y, k) in enumerate(orn):
        col = cols[i % len(cols)]
        c.ellipse(x, y, 3.0, 3.0, col, OUT, 0.9)
        c.ellipse(x - 1, y - 1, 1.0, 1.0, WHITE, None)
    # Stern mit Glanz
    c.glow(56, 14, 16, (255, 230, 120, 255), 200)
    star = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        r = 11 if i % 2 == 0 else 4.6
        star.append((56 + r * math.cos(a), 15 + r * math.sin(a)))
    c.poly(star, GOLD, OUT, 1.2)
    c.poly([(56, 5), (58, 13), (54, 13)], WARM_HI, None)
    # Geschenke unterm Baum
    draw_gift(c, 26, 128, 18, 14, RED, GOLD)
    draw_gift(c, 84, 130, 20, 12, BLUE, WHITE)
    draw_gift(c, 56, 136, 14, 10, GREEN, RED)
    return c.result()


def draw_gift(c: Canvas, cx, by, w, h, col, ribbon):
    dk = mix(col, (0, 0, 0), 0.35)
    x0, x1, y0 = cx - w / 2, cx + w / 2, by - h
    c.rect(x0, y0, x1, by, col, OUT, 1.2)
    c.rect(x1 - w * 0.28, y0, x1, by, dk, None)  # Schattenseite
    c.rect(x0 - 1, y0 - 3, x1 + 1, y0 + 1.5, mix(col, (255, 255, 255), 0.15), OUT, 1.1)  # Deckel
    c.rect(cx - w * 0.09, y0 - 3, cx + w * 0.09, by, ribbon, OUT, 0.8)
    c.rect(x0, y0 + h * 0.45, x1, y0 + h * 0.45 + w * 0.14, ribbon, OUT, 0.8)
    # Schleife
    c.ellipse(cx - w * 0.2, y0 - 5, w * 0.2, h * 0.18 + 1.5, ribbon, OUT, 1.0)
    c.ellipse(cx + w * 0.2, y0 - 5, w * 0.2, h * 0.18 + 1.5, ribbon, OUT, 1.0)
    c.ellipse(cx, y0 - 4, 2.2, 2.2, mix(ribbon, (0, 0, 0), 0.2), OUT, 0.8)
    # Schneehaube
    c.poly([(x0 - 1, y0 - 3), (x1 + 1, y0 - 3), (x1 - 1, y0 - 5), (cx + 3, y0 - 6.5), (x0 + 2, y0 - 5)], SNOW_HI, None)


def spr_gifts():
    c = Canvas(92, 72)
    draw_snow_mound(c, 46, 66, 44, 7)
    draw_gift(c, 28, 64, 30, 24, RED, GOLD)
    draw_gift(c, 66, 64, 26, 30, GREEN, (250, 80, 80, 255))
    draw_gift(c, 48, 66, 20, 14, BLUE, (236, 240, 255, 255))
    c.sparkle(80, 18, 3)
    c.sparkle(12, 30, 2.5)
    return c.result()


def draw_snowman_body(c: Canvas, cx, by, scale=1.0):
    r1, r2, r3 = 19 * scale, 14 * scale, 10.5 * scale
    y1 = by - r1
    y2 = y1 - r1 - r2 * 0.55
    y3 = y2 - r2 - r3 * 0.55
    for (y, r) in ((y1, r1), (y2, r2), (y3, r3)):
        c.ellipse(cx, y, r, r * 0.94, SNOW, OUT, 1.5)
        c.ellipse(cx + r * 0.32, y + r * 0.18, r * 0.62, r * 0.66, SNOW_SH, None)
        c.ellipse(cx - r * 0.32, y - r * 0.3, r * 0.42, r * 0.36, SNOW_HI, None)
    for k in range(3):
        c.ellipse(cx - 1, y2 - r2 * 0.45 + k * r2 * 0.42, 1.7 * scale, 1.7 * scale, COAL, None)
    return y1, y2, y3, r1, r2, r3


def spr_snowman():
    c = Canvas(76, 104)
    draw_snow_mound(c, 38, 100, 30, 5)
    y1, y2, y3, r1, r2, r3 = draw_snowman_body(c, 38, 100)
    # Stockarme mit Besen
    c.line([(26, y2 - 2), (10, y2 - 14), (6, y2 - 20)], WOOD_DK, 1.8)
    c.line([(10, y2 - 14), (4, y2 - 13)], WOOD_DK, 1.2)
    c.line([(50, y2 - 2), (64, y2 + 10)], WOOD_DK, 1.8)
    c.line([(66, y2 - 26), (60, y2 + 28)], WOOD, 2.0)
    c.poly([(56, y2 + 24), (66, y2 + 24), (70, y2 + 38), (52, y2 + 38)], GOLD_DK, OUT, 1.1)
    # Gesicht
    c.ellipse(34, y3 - 2, 1.6, 1.8, COAL, None)
    c.ellipse(42, y3 - 2, 1.6, 1.8, COAL, None)
    c.poly([(38, y3 + 1), (38, y3 + 4), (49, y3 + 3)], CARROT, OUT, 0.9)
    for i in range(5):
        a = math.pi * (0.2 + 0.6 * i / 4)
        c.ellipse(38 + 6 * math.cos(a), y3 + 3 + 3.5 * math.sin(a), 0.9, 0.9, COAL, None)
    # Schal rot/weiss geringelt
    c.poly([(26, y3 + r3 - 3), (50, y3 + r3 - 3), (50, y3 + r3 + 3), (26, y3 + r3 + 3)], RED, OUT, 1.0)
    c.poly([(44, y3 + r3 + 1), (50, y3 + r3 + 1), (53, y3 + r3 + 16), (46, y3 + r3 + 16)], RED, OUT, 1.0)
    for i in range(3):
        c.rect(30 + i * 7, y3 + r3 - 3, 33 + i * 7, y3 + r3 + 3, WHITE, None)
    # Zylinder mit Stechpalme
    c.rect(28, y3 - r3 - 1, 48, y3 - r3 + 2.5, COAL, OUT, 1.0)
    c.rect(31, y3 - r3 - 15, 45, y3 - r3, COAL, OUT, 1.0)
    c.rect(31, y3 - r3 - 5, 45, y3 - r3 - 2.5, RED, None)
    c.ellipse(43, y3 - r3 - 5, 2.4, 1.4, GREEN, OUT, 0.6)
    c.ellipse(45, y3 - r3 - 4, 1.1, 1.1, RED, None)
    return c.result()


def spr_thrower():
    c = Canvas(88, 104)
    draw_snow_mound(c, 40, 100, 34, 5)
    for i, (x, y) in enumerate([(66, 96), (74, 96), (70, 91)]):
        c.ellipse(x, y, 4.2, 4.0, SNOW_HI, OUT, 1.0)
    y1, y2, y3, r1, r2, r3 = draw_snowman_body(c, 38, 100)
    # Wurfarm hoch mit Schneeball
    c.line([(50, y2 - 4), (62, y2 - 22), (66, y3 - 18)], WOOD_DK, 1.9)
    c.ellipse(68, y3 - 22, 5.5, 5.3, SNOW_HI, OUT, 1.2)
    c.line([(26, y2), (14, y2 + 8)], WOOD_DK, 1.8)
    c.line([(14, y2 + 8), (8, y2 + 6)], WOOD_DK, 1.2)
    c.line([(14, y2 + 8), (11, y2 + 13)], WOOD_DK, 1.2)
    # Freches Gesicht: Augenbrauen, schiefes Grinsen, Zwinkern
    c.line([(31, y3 - 6), (36, y3 - 4.5)], COAL, 1.0)
    c.line([(40, y3 - 4.5), (45, y3 - 7)], COAL, 1.0)
    c.ellipse(34, y3 - 2, 1.5, 1.8, COAL, None)
    c.line([(40, y3 - 2), (44, y3 - 2.5)], COAL, 1.0)
    c.poly([(37, y3 + 1), (37, y3 + 4), (47, y3 + 2)], CARROT, OUT, 0.9)
    c.line([(32, y3 + 5), (38, y3 + 7.5), (44, y3 + 5)], COAL, 1.1)
    # Pudelmuetze gruen/weiss
    c.pieslice(38, y3 - r3 + 4, r3 + 1, r3 + 1, 180, 360, GREEN, OUT, 1.1)
    c.rect(26.5, y3 - r3 + 1, 49.5, y3 - r3 + 5, WHITE, OUT, 1.0)
    c.ellipse(38, y3 - 2 * r3 + 2, 3.8, 3.8, WHITE, OUT, 1.0)
    # Bewegungsstriche
    for i in range(3):
        c.line([(74 + i * 2, y3 - 32 + i * 5), (82, y3 - 34 + i * 6)], SNOW_HI, 0.8)
    return c.result()


def spr_snowball():
    c = Canvas(44, 44)
    for i in range(3):
        c.ellipse(9 - i * 2.5, 24 + i * 3, 3 - i * 0.6, 3 - i * 0.6, with_alpha(SNOW_HI, 200), None)
    c.ellipse(26, 22, 14, 13.5, SNOW, OUT, 1.5)
    c.ellipse(30, 25, 9, 8, SNOW_SH, None)
    c.ellipse(22, 17, 6, 5, SNOW_HI, None)
    c.ellipse(20, 15, 1.5, 1.5, WHITE, None)
    return c.result()


def spr_lantern():
    c = Canvas(40, 100)
    c.glow(20, 22, 20, GLOW, 150)
    c.rect(18, 30, 22, 98, WOOD_DK, OUT, 1.2)
    c.rect(19, 30, 20, 98, WOOD, None)
    c.rect(11, 12, 29, 32, WARM, OUT, 1.4, radius=2)
    c.rect(14, 15, 26, 29, WARM_HI, None, radius=1)
    c.line([(20, 12), (20, 32)], OUT, 1.0)
    c.poly([(8, 12), (32, 12), (24, 4), (16, 4)], COAL, OUT, 1.1)
    c.poly([(9, 11), (31, 11), (27, 7), (13, 7)], SNOW_HI, None)
    c.ellipse(20, 3, 3, 2, COAL, OUT, 0.8)
    draw_snow_mound(c, 20, 98, 14, 3)
    return c.result()


def spr_stand():
    c = Canvas(132, 108)
    c.glow(66, 60, 54, GLOW, 70)
    # Bude
    c.rect(14, 40, 118, 100, WOOD, OUT, 1.6)
    for y in range(46, 100, 7):
        c.line([(15, y), (117, y)], WOOD_DK, 0.7)
    c.rect(22, 54, 110, 78, (60, 36, 26, 255), OUT, 1.2)  # Verkaufsoeffnung
    c.rect(24, 56, 108, 76, (255, 196, 120, 255), None)   # warmes Innenlicht
    c.glow(66, 66, 26, WARM, 120)
    c.rect(18, 76, 114, 82, WOOD_HI, OUT, 1.2)            # Tresen
    # Topf mit Dampf und Tassen
    c.rect(40, 66, 58, 76, RED_DK, OUT, 1.0, radius=2)
    for i in range(3):
        c.line([(46 + i * 4, 64), (44 + i * 4, 58), (47 + i * 4, 52)], with_alpha(SNOW_HI, 200), 1.1)
    for x in (70, 80, 90):
        c.rect(x, 70, x + 6, 76, WHITE, OUT, 0.8, radius=1)
        c.line([(x + 6, 72), (x + 8, 73), (x + 6, 75)], OUT, 0.8)
    # Dach mit Schnee
    c.poly([(4, 42), (66, 14), (128, 42), (122, 46), (66, 20), (10, 46)], WOOD_DK, OUT, 1.5)
    c.poly([(6, 41), (66, 13), (126, 41), (124, 34), (100, 26), (66, 9), (32, 25), (8, 35)], SNOW, OUT, 1.2)
    c.poly([(66, 11), (40, 23), (30, 30), (66, 15)], SNOW_HI, None)
    # Schild
    c.rect(36, 28, 96, 42, RED, OUT, 1.3, radius=3)
    c.text(66, 35.5, "GLÜHWEIN", 8.6, WHITE)
    # Lichterkette entlang Dachkante
    for i in range(11):
        x = 12 + i * 10.8
        y = 46 + 2.5 * math.sin(i * 1.1)
        col = [WARM_HI, (255, 110, 110, 255), (130, 220, 255, 255), (140, 255, 150, 255)][i % 4]
        c.glow(x, y, 3.0, col, 170)
        c.ellipse(x, y, 1.4, 1.4, col, None)
    # Tannenzweig-Deko
    c.ellipse(14, 44, 6, 4, FIR, OUT, 1.0)
    c.ellipse(118, 44, 6, 4, FIR, OUT, 1.0)
    c.ellipse(14, 45, 2, 2, RED, None)
    c.ellipse(118, 45, 2, 2, RED, None)
    draw_snow_mound(c, 66, 102, 62, 5)
    return c.result()


def spr_rodler():
    c = Canvas(84, 64)
    # Bewegungs-Schneespur
    for i in range(4):
        c.ellipse(8 + i * 5, 54 - i * 1.5, 4 - i * 0.7, 2.5 - i * 0.4, with_alpha(SNOW_HI, 210), None)
    # Rodel (Holz) mit Kufen
    c.line([(18, 56), (66, 56), (74, 50)], STEEL_DK, 2.2)
    c.rect(22, 44, 70, 50, WOOD_HI, OUT, 1.3, radius=2)
    for x in (28, 44, 60):
        c.line([(x, 50), (x - 2, 56)], WOOD_DK, 1.6)
    # Kind: rote Jacke, Pudelmuetze, Schal
    c.ellipse(44, 36, 13, 10, RED, OUT, 1.4)                   # Koerper
    c.ellipse(40, 33, 6, 4, RED_HI, None)
    c.line([(54, 38), (64, 44)], RED, 3.0)                      # Arm zur Lenkung
    c.ellipse(65, 44, 2.6, 2.6, GREEN, OUT, 0.8)                # Handschuh
    c.ellipse(36, 44, 8, 4, BLUE_DK, OUT, 1.1)                  # Beine
    c.ellipse(50, 20, 9, 9, SKIN, OUT, 1.3)                     # Kopf
    c.ellipse(54, 21, 1.3, 1.5, COAL, None)
    c.line([(52, 25), (56, 25.5)], COAL, 0.8)
    c.ellipse(57, 23, 2, 1.4, (250, 150, 150, 255), None)       # rote Wange
    c.pieslice(50, 18, 9.5, 9.5, 180, 360, GREEN, OUT, 1.2)     # Muetze
    c.rect(40.5, 16, 59.5, 19, WHITE, OUT, 0.9)
    c.ellipse(41, 8, 3.6, 3.6, WHITE, OUT, 0.9)
    c.poly([(42, 28), (52, 28), (30, 26), (24, 31), (32, 31)], GOLD, OUT, 1.0)  # Schal flattert
    for i in range(3):
        c.line([(4, 30 + i * 6), (14, 30 + i * 6)], SNOW_HI, 0.9)
    return c.result()


def spr_reindeer():
    c = Canvas(104, 100)
    # Beine
    for x, lean in ((30, -3), (38, 3), (66, -3), (74, 4)):
        c.line([(x, 62), (x + lean, 86), (x + lean, 94)], FUR_DK, 3.4)
        c.rect(x + lean - 2.4, 92, x + lean + 2.6, 96, COAL, None)
    # Koerper
    c.ellipse(52, 58, 30, 15, FUR, OUT, 1.6)
    c.ellipse(46, 64, 20, 7, FUR_LT, None)
    c.ellipse(24, 54, 5, 4, WHITE, OUT, 1.0)                    # Stummelschwanz
    # Hals + Kopf
    c.poly([(70, 54), (80, 30), (90, 32), (84, 60)], FUR, OUT, 1.5)
    c.ellipse(87, 28, 9, 7, FUR, OUT, 1.4)
    c.ellipse(95, 31, 5, 4, FUR_LT, OUT, 1.1)                   # Schnauze
    c.ellipse(98, 30, 2, 1.8, COAL, None)                        # Nase (dunkel)
    c.ellipse(88, 25, 1.6, 1.8, COAL, None)
    c.ellipse(87.5, 24.5, 0.6, 0.6, WHITE, None)
    c.ellipse(80, 22, 4, 2, FUR_DK, OUT, 1.0)                   # Ohr
    # Geweih
    for side, dx in ((0, 0), (1, -6)):
        base = (84 + dx, 20)
        c.line([base, (82 + dx, 10), (76 + dx, 2)], (214, 186, 150, 255), 2.0)
        c.line([(82 + dx, 10), (88 + dx, 4)], (214, 186, 150, 255), 1.6)
        c.line([(79 + dx, 6), (73 + dx, 7)], (214, 186, 150, 255), 1.4)
    # Halsband mit Glocke + Schal
    c.line([(73, 44), (85, 48)], RED, 3.2)
    c.ellipse(79, 51, 3.2, 3.2, GOLD, OUT, 1.0)
    c.poly([(70, 44), (76, 46), (62, 54), (58, 50)], GREEN, OUT, 1.0)
    # Schnee auf dem Ruecken
    c.poly([(36, 44), (66, 44), (62, 47), (50, 46), (40, 48)], SNOW_HI, OUT, 0.9)
    draw_snow_mound(c, 52, 97, 40, 3)
    return c.result()


def spr_sleigh():
    c = Canvas(168, 76)
    # Zuggeschirr-Leinen
    c.line([(96, 44), (124, 40), (150, 36)], GOLD_DK, 1.1)
    # Zwei Rentiere im Galopp
    for ox, oy in ((112, 0), (138, -5)):
        c.ellipse(ox + 8, oy + 40, 13, 7, FUR, OUT, 1.3)
        for lx, a in ((0, -0.7), (6, 0.6), (14, -0.5), (18, 0.8)):
            x0 = ox + lx
            c.line([(x0, oy + 44), (x0 + 7 * math.sin(a), oy + 54)], FUR_DK, 2.2)
        c.poly([(ox + 16, oy + 38), (ox + 22, oy + 26), (ox + 27, oy + 28), (ox + 22, oy + 42)], FUR, OUT, 1.1)
        c.ellipse(ox + 26, oy + 25, 5, 4, FUR, OUT, 1.1)
        c.ellipse(ox + 31, oy + 26, 2, 1.6, COAL, None)
        c.line([(ox + 25, oy + 21), (ox + 22, oy + 13), (ox + 17, oy + 9)], (214, 186, 150, 255), 1.4)
        c.line([(ox + 22, oy + 15), (ox + 27, oy + 11)], (214, 186, 150, 255), 1.2)
        c.ellipse(ox + 20, oy + 36, 2, 2, GOLD, OUT, 0.6)
    # Schlitten
    c.line([(10, 62), (90, 62), (100, 54)], GOLD_DK, 2.0)
    c.line([(20, 62), (24, 56)], GOLD_DK, 1.5)
    c.line([(76, 62), (72, 56)], GOLD_DK, 1.5)
    c.poly([(12, 56), (16, 36), (40, 30), (44, 42), (86, 42), (94, 56)], RED, OUT, 1.5)
    c.poly([(14, 52), (18, 38), (36, 34), (38, 44), (84, 45), (88, 52)], RED_HI, None)
    c.line([(16, 54), (90, 54)], GOLD, 1.2)
    # Geschenkesack
    c.ellipse(28, 30, 12, 11, (150, 112, 74, 255), OUT, 1.3)
    c.rect(22, 18, 30, 24, RED, OUT, 0.8)
    c.rect(30, 16, 37, 23, GREEN, OUT, 0.8)
    # Fahrer: Katze mit Weihnachtsmuetze
    c.ellipse(62, 34, 10, 9, RED, OUT, 1.3)
    c.ellipse(62, 40, 10, 3, WHITE, OUT, 0.8)
    c.ellipse(66, 22, 8, 7, TABBY, OUT, 1.3)
    c.poly([(60, 18), (61, 10), (65, 16)], TABBY, OUT, 1.0)
    c.poly([(68, 16), (73, 11), (73, 18)], TABBY, OUT, 1.0)
    c.ellipse(69, 22, 1.2, 1.5, COAL, None)
    c.ellipse(72, 25, 1.4, 1.0, (240, 140, 150, 255), None)
    c.line([(73, 25), (78, 24)], WHITE, 0.6)
    c.line([(73, 26), (78, 27)], WHITE, 0.6)
    c.poly([(58, 16), (72, 14), (64, 4), (54, 6)], RED, OUT, 1.0)
    c.ellipse(53, 6, 2.6, 2.6, WHITE, OUT, 0.7)
    c.rect(57, 14, 73, 17, WHITE, OUT, 0.7)
    c.line([(70, 34), (96, 44)], TABBY_DK, 1.6)            # Pfote an den Zuegeln
    # Glitzerspur
    for i in range(6):
        c.sparkle(4 + i * 4, 66 - i * 2 + (i % 2) * 3, 1.6 + (i % 2), (255, 236, 160, 255))
    return c.result()


def draw_car(c: Canvas, body, body_dk, roofbox=False, suv=False):
    """Verschneites Auto in 3/4-Frontansicht, bewusst ohne Marken-Logo."""
    top = 20 if suv else 24
    # Karosserie
    c.poly([(6, 44), (12, 34), (24, 30), (30, top), (74, top - 2), (88, 30), (98, 36), (100, 50), (96, 56),
            (8, 56)], body, OUT, 1.6)
    c.poly([(10, 46), (14, 38), (98, 40), (98, 50)], body_dk, None)
    # Scheiben (zugeschneit, Rand frei)
    c.poly([(32, top + 3), (72, top + 1), (84, 31), (28, 33)], (70, 90, 130, 255), OUT, 1.1)
    c.poly([(34, top + 4), (70, top + 2.5), (76, 29), (36, 31)], SNOW, None)
    # Scheinwerfer (Standlicht warm) und Kuehlergrill ohne Logo
    for x in (14, 88):
        c.ellipse(x, 44, 5.4, 3.2, WARM_HI, OUT, 1.0)
    c.rect(30, 42, 72, 47, (70, 76, 90, 255), OUT, 1.0, radius=1)
    for x in range(34, 70, 6):
        c.line([(x, 43), (x, 46)], (110, 118, 136, 255), 0.7)
    c.rect(36, 50, 66, 54, (230, 230, 230, 255), OUT, 0.8)          # leeres Kennzeichen
    # Raeder
    for x in (20, 82):
        c.ellipse(x, 57, 8, 6, COAL, OUT, 1.2)
        c.ellipse(x, 57, 4, 3, STEEL, None)
    # Schneedecke
    c.poly([(10, 34), (26, 30), (30, top - 3), (74, top - 5), (90, 30), (98, 35), (86, 33), (72, top + 1),
            (30, top + 2), (24, 33)], SNOW_HI, OUT, 1.0)
    c.poly([(8, 44), (12, 36), (24, 33), (28, 38), (16, 40)], SNOW, None)
    if roofbox:
        c.rect(36, top - 12, 72, top - 4, (54, 58, 70, 255), OUT, 1.2, radius=4)
        c.poly([(36, top - 11), (72, top - 11), (70, top - 17), (40, top - 17)], SNOW_HI, OUT, 1.0)
        c.line([(40, top - 4), (40, top - 1)], STEEL_DK, 1.0)
        c.line([(68, top - 4), (68, top - 1)], STEEL_DK, 1.0)
    draw_snow_mound(c, 52, 62, 50, 3)


def spr_car_a():
    c = Canvas(104, 66)
    draw_car(c, (236, 238, 244, 255), (196, 202, 216, 255), roofbox=True)
    return c.result()


def spr_car_b():
    c = Canvas(104, 66)
    draw_car(c, (150, 156, 170, 255), (112, 118, 134, 255), suv=True)
    return c.result()


def spr_roadsign():
    c = Canvas(88, 80)
    for x in (22, 66):
        c.rect(x - 1.6, 30, x + 1.6, 78, STEEL, OUT, 1.0)
    c.rect(6, 8, 82, 34, (22, 120, 74, 255), OUT, 1.6, radius=2)
    c.rect(9, 11, 79, 31, None, WHITE, 1.0, radius=1)
    c.text(39, 21, "Schnurrstüble", 7.6, WHITE)
    c.poly([(70, 15), (77, 21), (70, 27)], WHITE, None)
    c.poly([(6, 9), (82, 9), (80, 4), (50, 2), (10, 4)], SNOW_HI, OUT, 1.0)
    draw_snow_mound(c, 44, 78, 40, 3)
    return c.result()


def spr_innsign():
    c = Canvas(76, 70)
    c.glow(20, 18, 12, GLOW, 160)
    c.line([(2, 10), (70, 10)], COAL, 2.0)                    # Ausleger
    c.line([(6, 10), (16, 20), (30, 10)], COAL, 1.2)
    c.line([(18, 10), (18, 16)], COAL, 1.0)
    c.ellipse(18, 20, 4, 4, WARM_HI, OUT, 1.0)                 # Laempchen
    for x in (40, 66):
        c.line([(x, 10), (x, 22)], COAL, 1.0)
    c.rect(34, 22, 72, 58, WOOD_DK, OUT, 1.5, radius=3)
    c.rect(37, 25, 69, 55, WOOD, None, radius=2)
    # Geweih-Symbol
    c.line([(53, 44), (53, 38), (46, 30)], (236, 220, 190, 255), 1.4)
    c.line([(53, 38), (60, 30)], (236, 220, 190, 255), 1.4)
    c.line([(49, 34), (45, 35)], (236, 220, 190, 255), 1.0)
    c.line([(57, 34), (61, 35)], (236, 220, 190, 255), 1.0)
    c.text(53, 50, "SCHNURR", 5.0, WARM_HI)
    c.poly([(34, 22), (72, 22), (68, 18), (40, 18)], SNOW_HI, OUT, 0.8)
    return c.result()


def spr_skis():
    c = Canvas(48, 88)
    for x0, x1, col in ((12, 30, RED), (34, 18, (40, 110, 200, 255))):
        c.line([(x0, 82), (x1, 6)], OUT, 4.4)
        c.line([(x0, 82), (x1, 6)], col, 3.0)
    c.line([(8, 84), (40, 10)], STEEL_DK, 1.2)
    c.line([(40, 84), (10, 14)], STEEL_DK, 1.2)
    c.ellipse(40, 10, 2, 2, COAL, None)
    c.ellipse(10, 14, 2, 2, COAL, None)
    draw_snow_mound(c, 24, 84, 22, 6)
    return c.result()


def spr_snowcat():
    """Schneeskulptur einer sitzenden Katze: Hommage an Lola."""
    c = Canvas(84, 90)
    draw_snow_mound(c, 42, 86, 38, 5)
    c.ellipse(64, 74, 14, 6, SNOW, OUT, 1.3)                    # Schwanz um die Pfoten
    c.ellipse(42, 62, 24, 24, SNOW, OUT, 1.6)                   # Koerper
    c.ellipse(50, 66, 14, 16, SNOW_SH, None)
    c.ellipse(36, 54, 9, 10, SNOW_HI, None)
    c.ellipse(34, 82, 6, 3.5, SNOW, OUT, 1.1)
    c.ellipse(48, 82, 6, 3.5, SNOW, OUT, 1.1)
    c.poly([(24, 26), (26, 10), (36, 22)], SNOW, OUT, 1.3)      # Ohren
    c.poly([(48, 22), (58, 10), (60, 26)], SNOW, OUT, 1.3)
    c.ellipse(42, 32, 18, 15, SNOW, OUT, 1.6)                   # Kopf
    c.ellipse(36, 27, 8, 6, SNOW_HI, None)
    c.ellipse(35, 31, 2.2, 2.6, COAL, None)
    c.ellipse(49, 31, 2.2, 2.6, COAL, None)
    c.poly([(40, 37), (44, 37), (42, 39.5)], (240, 140, 160, 255), None)
    for s in (-1, 1):
        for k in range(2):
            c.line([(42 + s * 5, 39 + k * 2), (42 + s * 15, 37 + k * 4)], WOOD_DK, 0.6)
    c.poly([(28, 44), (56, 44), (57, 49), (27, 49)], RED, OUT, 1.0)  # Schal
    c.poly([(48, 48), (54, 48), (57, 60), (51, 60)], RED, OUT, 1.0)
    for i in range(3):
        c.rect(31 + i * 8, 44, 34 + i * 8, 49, WHITE, None)
    return c.result()


def spr_woodpile():
    c = Canvas(96, 62)
    c.rect(6, 50, 90, 58, WOOD_DK, OUT, 1.3)
    rng = random.Random(4)
    for row in range(4):
        n = 7 - row
        for i in range(n):
            x = 14 + row * 5.5 + i * 11
            y = 46 - row * 9
            c.ellipse(x, y, 5.6, 4.8, WOOD_HI, OUT, 1.0)
            c.ellipse(x, y, 3.2, 2.6, (206, 160, 106, 255), None)
            c.ellipse(x + rng.uniform(-0.6, 0.6), y, 1.0, 0.8, WOOD, None)
    c.poly([(22, 18), (72, 18), (78, 22), (64, 19), (40, 21), (18, 22)], SNOW_HI, OUT, 1.0)
    # Hackklotz mit Axt
    c.rect(80, 40, 92, 56, WOOD, OUT, 1.2)
    c.ellipse(86, 40, 6, 2.2, (206, 160, 106, 255), OUT, 1.0)
    c.line([(86, 39), (78, 22)], WOOD_HI, 1.8)
    c.poly([(83, 40), (90, 40), (88, 34)], STEEL, OUT, 0.9)
    draw_snow_mound(c, 48, 58, 46, 3)
    return c.result()


def spr_snowpile():
    c = Canvas(104, 48)
    c.poly([(2, 46), (10, 30), (26, 22), (44, 14), (62, 18), (80, 16), (96, 28), (102, 46)], SNOW, OUT, 1.5)
    c.poly([(14, 32), (28, 24), (46, 17), (58, 22), (40, 26), (24, 32)], SNOW_HI, None)
    c.poly([(60, 40), (80, 24), (96, 30), (100, 45)], SNOW_SH, None)
    # Schneestange orange/schwarz
    for i in range(6):
        col = (250, 140, 30, 255) if i % 2 == 0 else COAL
        c.rect(84, 2 + i * 6, 88, 8 + i * 6, col, None)
    c.rect(84, 2, 88, 38, None, OUT, 1.0)
    return c.result()


def spr_rodelsign():
    c = Canvas(48, 84)
    c.rect(22.5, 34, 25.5, 82, STEEL, OUT, 1.0)
    c.poly([(24, 3), (45, 38), (3, 38)], WHITE, OUT, 1.6)
    c.poly([(24, 8), (40, 35), (8, 35)], WHITE, RED, 2.6)
    # Piktogramm: Rodler
    c.line([(14, 30), (32, 30), (35, 27)], COAL, 1.4)
    c.ellipse(21, 23, 4, 3, COAL, None)
    c.ellipse(26, 18, 2.6, 2.6, COAL, None)
    c.line([(24, 24), (30, 28)], COAL, 1.2)
    c.poly([(3, 38), (45, 38), (40, 36), (8, 35)], SNOW_HI, None)
    draw_snow_mound(c, 24, 82, 20, 3)
    return c.result()


def spr_hochsitz():
    """Jaeger-Hochsitz im Wald; oben guckt eine Katze mit Fernglas raus."""
    c = Canvas(84, 132)
    for x0, x1 in ((14, 26), (70, 58)):
        c.line([(x0, 130), (x1, 40)], WOOD_DK, 3.6)
    for y in range(120, 50, -14):
        t = (130 - y) / 90
        c.line([(14 + 12 * t, y), (70 - 12 * t, y)], WOOD, 2.2)
    c.rect(18, 22, 66, 50, WOOD, OUT, 1.5)
    for y in range(26, 50, 5):
        c.line([(19, y), (65, y)], WOOD_DK, 0.7)
    c.rect(24, 26, 60, 38, (36, 30, 34, 255), OUT, 1.0)
    # Katze mit Fernglas
    c.ellipse(42, 36, 9, 7, TABBY, OUT, 1.2)
    c.poly([(34, 32), (35, 24), (40, 30)], TABBY, OUT, 1.0)
    c.poly([(44, 30), (49, 24), (50, 32)], TABBY, OUT, 1.0)
    c.rect(36, 34, 41, 38, COAL, OUT, 0.6)
    c.rect(43, 34, 48, 38, COAL, OUT, 0.6)
    c.ellipse(38.5, 36, 1.3, 1.3, (140, 210, 255, 255), None)
    c.ellipse(45.5, 36, 1.3, 1.3, (140, 210, 255, 255), None)
    # Dach mit Schnee
    c.poly([(12, 24), (42, 8), (72, 24)], WOOD_DK, OUT, 1.5)
    c.poly([(12, 23), (42, 6), (72, 23), (66, 21), (42, 10), (18, 21)], SNOW_HI, OUT, 1.0)
    draw_snow_mound(c, 42, 130, 34, 3)
    return c.result()


def spr_roofcat():
    c = Canvas(60, 50)
    c.ellipse(30, 36, 20, 10, TABBY, OUT, 1.4)
    c.ellipse(26, 33, 9, 4, mix(TABBY, (255, 255, 255), 0.3), None)
    for i in range(3):
        c.line([(20 + i * 7, 28), (22 + i * 7, 34)], TABBY_DK, 1.0)
    c.ellipse(50, 40, 10, 3.5, TABBY, OUT, 1.1)                       # Schwanz
    c.ellipse(14, 28, 10, 9, TABBY, OUT, 1.4)                         # Kopf
    c.poly([(7, 24), (7, 15), (12, 21)], TABBY, OUT, 1.0)
    c.line([(9, 29), (12, 30)], COAL, 0.8)                            # schlaefrige Augen
    c.line([(16, 29), (19, 30)], COAL, 0.8)
    c.ellipse(14, 33, 1.3, 1.0, (240, 140, 150, 255), None)
    c.poly([(8, 22), (22, 18), (18, 6), (6, 12)], RED, OUT, 1.0)      # Weihnachtsmuetze
    c.ellipse(5, 12, 2.8, 2.8, WHITE, OUT, 0.8)
    c.rect(7, 18, 23, 22, WHITE, OUT, 0.8)
    for i in range(3):
        c.text(34 + i * 7, 14 - i * 5, "z", 5 + i, WHITE, stroke=0.6)
    return c.result()


def spr_banner():
    c = Canvas(192, 48)
    c.rect(4, 10, 188, 40, RED, OUT, 1.8, radius=4)
    c.rect(8, 14, 184, 36, None, GOLD, 1.2, radius=3)
    c.text(96, 25.5, "SCHNURRSTÜBLE-CUP", 12.2, WHITE, stroke=1.0)
    # Tannengirlande oben + Lichter
    for i in range(24):
        x = 4 + i * 8
        c.ellipse(x, 10 + 2 * math.sin(i), 5, 3.4, FIR, OUT, 0.9)
    for i in range(12):
        x = 10 + i * 15.5
        col = [WARM_HI, (255, 110, 110, 255), (130, 220, 255, 255)][i % 3]
        c.glow(x, 9, 3.4, col, 170)
        c.ellipse(x, 9, 1.6, 1.6, col, None)
    for x in (4, 188):
        c.ellipse(x, 25, 6, 6, GOLD, OUT, 1.2)
        c.ellipse(x, 25, 2.5, 2.5, RED, None)
    return c.result()


# ---------------------------------------------------------------------------
# Texturen (32x32, kachelbar)
# ---------------------------------------------------------------------------
def tex_snow():
    return Image.fromarray(tex_noise(1, (196, 212, 240), (16, 14, 10), 0.012), "RGB")


def tex_road():
    a = tex_noise(2, (66, 74, 94), (10, 10, 12))
    # Schneereste am Rand + Mittellinie gestrichelt
    a[:, 0:3] = (176, 190, 222)
    a[:, 29:32] = (176, 190, 222)
    a[:, 3:4] = (120, 132, 162)
    a[:, 28:29] = (120, 132, 162)
    a[4:16, 15:17] = (226, 232, 244)
    return Image.fromarray(a, "RGB")


def tex_path():
    a = tex_noise(3, (174, 188, 222), (12, 12, 12), 0.006)
    for x0 in (7, 22):  # Reifenspuren
        a[:, x0:x0 + 4] = np.clip(a[:, x0:x0 + 4].astype(int) - (42, 40, 30), 0, 255)
        a[::4, x0:x0 + 4] = np.clip(a[::4, x0:x0 + 4].astype(int) - (14, 14, 10), 0, 255)
    return Image.fromarray(a, "RGB")


def tex_plaster():
    return Image.fromarray(tex_noise(4, (214, 214, 220), (10, 10, 10)), "RGB")


def tex_timber():
    a = tex_noise(5, (86, 56, 40), (12, 8, 6))
    for y in range(0, 32, 8):
        a[y, :] = (42, 26, 20)
        a[y + 1, :] = (110, 74, 52)
    return Image.fromarray(a, "RGB")


def tex_roofsnow():
    a = tex_noise(6, (206, 220, 246), (10, 10, 8), 0.01)
    for y in range(6, 32, 10):
        a[y, :] = (170, 186, 222)
    return Image.fromarray(a, "RGB")


def tex_forest():
    rng = random.Random(7)
    im = Image.new("RGB", (32, 32), (22, 52, 54))
    d = ImageDraw.Draw(im)
    for i in range(14):
        x, y = rng.randrange(32), rng.randrange(32)
        for ox in (-32, 0, 32):
            for oy in (-32, 0, 32):
                d.polygon([(x + ox, y + oy - 6), (x + ox + 4, y + oy + 3), (x + ox - 4, y + oy + 3)], fill=(34, 80, 74))
                d.polygon([(x + ox, y + oy - 6), (x + ox + 2, y + oy - 2), (x + ox - 2, y + oy - 2)], fill=(200, 214, 240))
    return im


def tex_ice():
    a = tex_noise(8, (150, 206, 240), (10, 10, 8))
    for i in range(32):
        a[i, (i * 2) % 32] = (240, 250, 255)
        a[(i + 9) % 32, (i + 5) % 32] = (210, 236, 252)
    return Image.fromarray(a, "RGB")


def tex_drift():
    """Schneewehe als 'Pfuetzen'-Marker: hell mit blauem Schattenring."""
    yy, xx = np.mgrid[0:32, 0:32]
    r = np.sqrt((xx - 15.5) ** 2 + (yy - 15.5) ** 2) / 15.5
    base = np.zeros((32, 32, 3), dtype=np.float32)
    lit = np.array((240, 246, 255), dtype=np.float32)
    shade = np.array((132, 154, 206), dtype=np.float32)
    t = np.clip((r - 0.35) / 0.6, 0, 1)[:, :, None]
    base = lit * (1 - t) + shade * t
    ring = (np.abs(r - 0.62) < 0.06)
    base[ring] = (110, 130, 190)
    return Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), "RGB")


def tex_gift():
    a = np.zeros((32, 32, 3), dtype=np.uint8)
    a[:] = (200, 36, 52)
    a[:, 13:19] = (246, 196, 62)
    a[13:19, :] = (246, 196, 62)
    for i in range(0, 32, 8):
        for j in range(0, 32, 8):
            if not (13 <= i <= 18 or 13 <= j <= 18):
                a[i + 3:i + 5, j + 3:j + 5] = (250, 230, 230)
    return Image.fromarray(a, "RGB")


def tex_water():
    a = tex_noise(9, (34, 58, 96), (8, 10, 14))
    rng = random.Random(3)
    for _ in range(5):
        x, y = rng.randrange(32), rng.randrange(32)
        for dy in range(-2, 3):
            for dx in range(-4, 5):
                if dx * dx / 16 + dy * dy / 4 <= 1:
                    a[(y + dy) % 32, (x + dx) % 32] = (186, 206, 236)
    return Image.fromarray(a, "RGB")


def tex_rock():
    a = tex_noise(10, (96, 102, 120), (18, 18, 18))
    m = tex_noise(11, (0, 0, 0), (60, 60, 60))[:, :, 0] > 40
    a[m] = (206, 218, 242)
    return Image.fromarray(a, "RGB")


def tex_shed():
    a = tex_noise(12, (206, 208, 214), (8, 8, 8))
    for x in range(0, 32, 6):
        a[:, x] = (150, 152, 164)
    return Image.fromarray(a, "RGB")


# ---------------------------------------------------------------------------
# Panorama 512x128 (blaue Stunde ueber den Bergen)
# ---------------------------------------------------------------------------
def pano_track8():
    W, H = 512, 128
    ss = 2
    im = Image.new("RGB", (W * ss, H * ss))
    px = np.zeros((H * ss, W * ss, 3), dtype=np.float32)
    ys = np.linspace(0, 1, H * ss)[:, None]
    top = np.array((14, 22, 66), dtype=np.float32)
    mid = np.array((46, 72, 150), dtype=np.float32)
    low = np.array((132, 150, 206), dtype=np.float32)
    glow = np.array((236, 170, 170), dtype=np.float32)
    for i in range(3):
        c = np.where(ys < 0.55, top[i] + (mid[i] - top[i]) * (ys / 0.55),
                     mid[i] + (low[i] - mid[i]) * ((ys - 0.55) / 0.45))
        px[:, :, i] = np.repeat(c, W * ss, axis=1)
    # Rosiger Nachgluehen-Streifen am Horizont (eine Seite staerker)
    xs = np.linspace(0, 1, W * ss)[None, :]
    band = np.exp(-((ys - 0.80) / 0.09) ** 2) * (0.35 + 0.65 * np.exp(-((xs - 0.30) / 0.22) ** 2))
    for i in range(3):
        px[:, :, i] = px[:, :, i] * (1 - band * 0.55) + glow[i] * band * 0.55
    im = Image.fromarray(np.clip(px, 0, 255).astype(np.uint8), "RGB")
    d = ImageDraw.Draw(im)
    rng = random.Random(42)
    # Sterne
    for _ in range(160):
        x, y = rng.randrange(W * ss), rng.randrange(int(H * ss * 0.55))
        b = rng.randrange(150, 256)
        r = 1 if rng.random() < 0.85 else 2
        d.ellipse([x - r / 2, y - r / 2, x + r / 2, y + r / 2], fill=(b, b, min(255, b + 20)))
    # Mondsichel
    mx, my = 380 * ss, 26 * ss
    d.ellipse([mx - 11 * ss, my - 11 * ss, mx + 11 * ss, my + 11 * ss], fill=(252, 244, 214))
    d.ellipse([mx - 6 * ss, my - 13 * ss, mx + 14 * ss, my + 8 * ss], fill=im.getpixel((mx + 16 * ss, my - 14 * ss)))

    def alp_ridge(base_y, peak_min, peak_max, n_peaks, seed, rock, rock_lit, snow, snow_lit, snowline):
        """Alpine Kette: schroffe Gipfel, mondbeschienene Westflanken, Schneefelder."""
        r = random.Random(seed)
        xs_p = sorted(r.uniform(0, W) for _ in range(n_peaks))
        peaks = []
        for x in xs_p:
            peaks.append((x, base_y - r.uniform(peak_min, peak_max)))
        # Kammlinie: Gipfel -> Sattel -> Gipfel, mit Zacken; nahtlos ueber 0/W
        ext = [(px - W, py) for px, py in peaks[-2:]] + peaks + [(px + W, py) for px, py in peaks[:2]]
        line = []
        for i in range(len(ext) - 1):
            (x0, y0), (x1, y1) = ext[i], ext[i + 1]
            sx = (x0 + x1) / 2 + r.uniform(-0.15, 0.15) * (x1 - x0)
            sy = max(y0, y1) + r.uniform(0.25, 0.55) * (base_y - max(y0, y1))
            for (ax, ay), (bx, by) in (((x0, y0), (sx, sy)), ((sx, sy), (x1, y1))):
                steps = max(2, int(abs(bx - ax) / 6))
                for k in range(steps):
                    t = k / steps
                    line.append((ax + (bx - ax) * t, ay + (by - ay) * t + (r.uniform(-1.6, 1.6) if 0 < k else 0)))
        line.append(ext[-1])
        P = lambda pts: [(x * ss, y * ss) for x, y in pts]
        d.polygon(P(line + [(line[-1][0], H), (line[0][0], H)]), fill=rock)
        # Flanken: links vom Gipfel = beleuchtet (Mond im Westen), Schnee oberhalb der Schneegrenze
        for i in range(len(line) - 1):
            (x0, y0), (x1, y1) = line[i], line[i + 1]
            lit = y1 < y0  # Anstieg nach rechts => Westflanke
            for yb, col in ((H, rock_lit if lit else None),):
                if col:
                    d.polygon(P([(x0, y0), (x1, y1), (x1 + (base_y - y1) * 0.35, base_y), (x0 + (base_y - y0) * 0.35, base_y)]), fill=col)
            if y0 < snowline or y1 < snowline:
                dep = (snowline - min(y0, y1)) * 0.9 + 2
                sc = snow_lit if lit else snow
                d.polygon(P([(x0, y0), (x1, y1), (x1 + dep * 0.2, y1 + dep * (0.8 if lit else 0.55)),
                             (x0 + dep * 0.2, y0 + dep * (0.8 if lit else 0.55))]), fill=sc)
        return line

    alp_ridge(98, 34, 58, 9, 1, (104, 112, 168), (128, 132, 186), (190, 196, 232), (236, 214, 228), 70)
    alp_ridge(106, 18, 34, 12, 2, (66, 80, 134), (82, 96, 150), (156, 172, 220), (200, 206, 240), 86)
    # Bewaldete Talhaenge mit Tannenspitzen
    r3 = random.Random(3)
    hill = []
    for i in range(65):
        x = i * W / 64
        hill.append((x, 110 - 7 * (0.5 + 0.5 * math.sin(i * 0.45)) - r3.uniform(0, 2)))
    hill[-1] = (W, hill[0][1])
    d.polygon([(x * ss, y * ss) for x, y in hill] + [(W * ss, H * ss), (0, H * ss)], fill=(30, 44, 80))
    for i in range(300):
        x = rng.uniform(0, W)
        j = min(len(hill) - 2, int(x / W * 64))
        y = (hill[j][1] + rng.uniform(-1, 12)) * ss
        h = rng.uniform(4, 9) * ss
        x *= ss
        d.polygon([(x, y - h), (x + h * 0.33, y), (x - h * 0.33, y)], fill=(20, 34, 62))
        d.polygon([(x, y - h), (x + h * 0.12, y - h * 0.6), (x - h * 0.12, y - h * 0.6)], fill=(170, 186, 224))
    # Dorflichter im Tal
    for _ in range(26):
        x = rng.uniform(0, W * ss)
        y = rng.uniform(112, 124) * ss
        d.rectangle([x, y, x + 2 * ss, y + 1.5 * ss], fill=(255, 208, 120))
    # Verschneiter Talboden ganz unten
    d.rectangle([0, 122 * ss, W * ss, H * ss], fill=(92, 110, 164))
    return im.resize((W, H), Image.LANCZOS)




def spr_hutsign():
    """Schriftzug fuer das Obergeschoss (Billboard vor der Fassade)."""
    c = Canvas(168, 30)
    c.rect(2, 3, 166, 27, (70, 44, 32, 255), OUT, 1.4, radius=2)
    c.text(84, 15.5, "SCHNURRSTÜBLE", 15, (250, 250, 252, 255), stroke=0.6, stroke_fill=(30, 20, 16, 255))
    c.poly([(2, 4), (166, 4), (160, 1), (8, 1)], SNOW_HI, None)
    return c.result()


SPRITES = {
    "prop_j8_fir.png": spr_fir,
    "prop_j8_fir_small.png": spr_fir_small,
    "prop_j8_xmastree.png": spr_xmastree,
    "prop_j8_snowman.png": spr_snowman,
    "prop_j8_thrower.png": spr_thrower,
    "prop_j8_snowball.png": spr_snowball,
    "prop_j8_gifts.png": spr_gifts,
    "prop_j8_lantern.png": spr_lantern,
    "prop_j8_stand.png": spr_stand,
    "prop_j8_rodler.png": spr_rodler,
    "prop_j8_reindeer.png": spr_reindeer,
    "prop_j8_sleigh.png": spr_sleigh,
    "prop_j8_car_a.png": spr_car_a,
    "prop_j8_car_b.png": spr_car_b,
    "prop_j8_roadsign.png": spr_roadsign,
    "prop_j8_innsign.png": spr_innsign,
    "prop_j8_skis.png": spr_skis,
    "prop_j8_snowcat.png": spr_snowcat,
    "prop_j8_woodpile.png": spr_woodpile,
    "prop_j8_snowpile.png": spr_snowpile,
    "prop_j8_rodelsign.png": spr_rodelsign,
    "prop_j8_hochsitz.png": spr_hochsitz,
    "prop_j8_roofcat.png": spr_roofcat,
    "prop_j8_banner.png": spr_banner,
    "prop_j8_hutsign.png": spr_hutsign,
}

TEXTURES = {
    "tex_j8_snow.png": tex_snow,
    "tex_j8_road.png": tex_road,
    "tex_j8_path.png": tex_path,
    "tex_j8_plaster.png": tex_plaster,
    "tex_j8_timber.png": tex_timber,
    "tex_j8_roof.png": tex_roofsnow,
    "tex_j8_forest.png": tex_forest,
    "tex_j8_ice.png": tex_ice,
    "tex_j8_drift.png": tex_drift,
    "tex_j8_gift.png": tex_gift,
    "tex_j8_water.png": tex_water,
    "tex_j8_rock.png": tex_rock,
    "tex_j8_shed.png": tex_shed,
}


def build_all(out_dir: Path, sheet: Path | None = None):
    out_dir.mkdir(parents=True, exist_ok=True)
    made = []
    for name, fn in SPRITES.items():
        im = fn()
        p = out_dir / name
        im.save(p)
        write_r565(p)
        made.append((name, im))
    for name, fn in TEXTURES.items():
        im = fn()
        im.save(out_dir / name)
        made.append((name, im.resize((64, 64), Image.NEAREST)))
    pano = pano_track8()
    pano.save(out_dir / "pano_track8.png")
    write_r565(out_dir / "pano_track8.png")
    print(f"track8 assets: {len(SPRITES)} Sprites, {len(TEXTURES)} Texturen, 1 Panorama -> {out_dir}")
    if sheet:
        contact_sheet(made, pano, sheet)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(SPR_DIR))
    ap.add_argument("--sheet", default=None)
    a = ap.parse_args()
    build_all(Path(a.out), Path(a.sheet) if a.sheet else None)
    return 0


if __name__ == "__main__":
    sys.exit(main())
