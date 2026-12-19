"""Erzeugt alle Grafiken fuer Lola-Kart Strecke 9 "Katzen-Grand-Prix".

Komplett prozedural (Pillow + numpy), damit die Assets reproduzierbar sind und ohne
Lizenzfragen im Repo liegen. Sonniger Nachmittag im Garten, Comic-Stil wie Strecke 5 und 8.

Erzeugt in sd_games_examples/lola_kart/sprites/:
  Billboard-Props (prop_k9_*.png):
    Kratzbaum-Tribuene, Fan-Katzen mit Schildern (3x), Gurke, Wollknaeuel, Regenwurm,
    Laserpunkt, Katzenminze, Goldfisch, Futternapf, Start-Banner, Kurvenschilder (4x),
    Katzenklappe zu/offen, Gartenzwerg mit Zielflagge, Sonnenblume
  32x32-Kacheltexturen (tex_k9_*.png) fuer r3d.load_tex():
    Renn-Asphalt, gemaehter Rasen, Kiesbett (Katzenstreu), Karton, Katzenminze,
    Teichwasser, Holz (Gartenhuette), Hecke

Der Saugroboter Dobby nutzt die vorhandene Fahrerfigur drv_dobby_front.png, das
Himmelspanorama die Sommerkulisse pano_track6.png.

Zusaetzlich werden fuer prop_* die .r565-Caches erzeugt (gleiches Format wie
tools/gen_raw_sprites.py).

Aufruf:
  python tools/build_track9_catgp_assets.py               # erzeugt alle Dateien
  python tools/build_track9_catgp_assets.py --sheet x.png # zusaetzlich Kontaktbogen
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
from lola_sprite_kit import Canvas, contact_sheet, mix, tex_noise, write_r565  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[1]
SPR_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart" / "sprites"


# ---------------------------------------------------------------------------
# Farbpalette "Sonniger Nachmittag"
# ---------------------------------------------------------------------------
OUT = (34, 30, 44, 255)
WHITE = (252, 252, 250, 255)
CREAM = (250, 238, 210, 255)
RED = (226, 52, 64, 255)
RED_DK = (160, 30, 44, 255)
PINK = (240, 110, 170, 255)
PINK_LT = (250, 186, 210, 255)
ORANGE = (246, 140, 40, 255)
ORANGE_DK = (190, 92, 24, 255)
GOLD = (250, 204, 60, 255)
GREEN = (70, 170, 76, 255)
GREEN_DK = (36, 112, 52, 255)
GREEN_LT = (140, 210, 110, 255)
LAVENDER = (170, 140, 230, 255)
LAVENDER_DK = (118, 92, 186, 255)
BLUE = (64, 136, 230, 255)
BLUE_DK = (36, 84, 160, 255)
SKY = (130, 196, 246, 255)
SISAL = (214, 184, 132, 255)
SISAL_DK = (166, 132, 86, 255)
PLUSH = (176, 150, 214, 255)
PLUSH_DK = (124, 102, 168, 255)
WOOD = (176, 120, 70, 255)
WOOD_DK = (116, 76, 44, 255)
GREY = (120, 124, 134, 255)
COAL = (34, 34, 40, 255)
# Katzenfelle
GINGER = (238, 150, 66, 255)
GINGER_DK = (184, 98, 36, 255)
TABBY = (150, 138, 124, 255)
TABBY_DK = (90, 80, 72, 255)
BLACKCAT = (52, 50, 60, 255)
CALICO_W = (246, 240, 230, 255)
NOSE = (240, 140, 160, 255)


# ---------------------------------------------------------------------------
# Hilfen: Katzenkopf, Katze sitzend
# ---------------------------------------------------------------------------
def draw_cat_head(c: Canvas, cx, cy, r, fur, fur_dk, happy=True, eyes_col=GREEN):
    """Runder Comic-Katzenkopf mit Ohren; happy = geschlossene Lachaugen."""
    for s in (-1, 1):
        c.poly([(cx + s * r * 0.95, cy - r * 0.15), (cx + s * r * 0.75, cy - r * 1.35),
                (cx + s * r * 0.15, cy - r * 0.8)], fur, OUT, 1.1)
        c.poly([(cx + s * r * 0.78, cy - r * 0.35), (cx + s * r * 0.68, cy - r * 1.05),
                (cx + s * r * 0.35, cy - r * 0.75)], PINK_LT, None)
    c.ellipse(cx, cy, r, r * 0.88, fur, OUT, 1.3)
    c.ellipse(cx, cy + r * 0.32, r * 0.55, r * 0.38, mix(fur, (255, 255, 255), 0.45), None)
    if happy:
        for s in (-1, 1):
            c.line([(cx + s * r * 0.55, cy - r * 0.08), (cx + s * r * 0.38, cy - r * 0.24),
                    (cx + s * r * 0.2, cy - r * 0.08)], COAL, 1.0)
    else:
        for s in (-1, 1):
            c.ellipse(cx + s * r * 0.38, cy - r * 0.12, r * 0.2, r * 0.24, WHITE, OUT, 0.8)
            c.ellipse(cx + s * r * 0.38, cy - r * 0.08, r * 0.1, r * 0.16, eyes_col, None)
    c.poly([(cx - r * 0.1, cy + r * 0.12), (cx + r * 0.1, cy + r * 0.12), (cx, cy + r * 0.24)], NOSE, None)
    c.line([(cx, cy + r * 0.24), (cx - r * 0.14, cy + r * 0.38)], COAL, 0.8)
    c.line([(cx, cy + r * 0.24), (cx + r * 0.14, cy + r * 0.38)], COAL, 0.8)
    for s in (-1, 1):
        for k in (-1, 1):
            c.line([(cx + s * r * 0.45, cy + r * 0.25 + k * r * 0.06), (cx + s * r * 1.05, cy + r * 0.2 + k * r * 0.16)],
                   OUT, 0.6)
    if fur == GINGER or fur == TABBY:
        for k in (-1, 0, 1):
            c.line([(cx + k * r * 0.22, cy - r * 0.82), (cx + k * r * 0.18, cy - r * 0.5)], fur_dk, 1.0)


def draw_cat_sitting(c: Canvas, cx, by, r, fur, fur_dk, happy=True, tail=1):
    """Sitzende Katze von vorn (Koerper + Kopf), Unterkante by."""
    c.ellipse(cx + tail * r * 1.0, by - r * 0.35, r * 0.75, r * 0.22, fur, OUT, 1.1)
    c.ellipse(cx, by - r * 0.95, r * 0.9, r * 1.0, fur, OUT, 1.3)
    c.ellipse(cx, by - r * 0.8, r * 0.48, r * 0.62, mix(fur, (255, 255, 255), 0.45), None)
    for s in (-1, 1):
        c.ellipse(cx + s * r * 0.38, by - r * 0.1, r * 0.26, r * 0.16, mix(fur, (255, 255, 255), 0.3), OUT, 0.9)
    draw_cat_head(c, cx, by - r * 2.15, r * 0.82, fur, fur_dk, happy)


# ---------------------------------------------------------------------------
# Sprites
# ---------------------------------------------------------------------------
def spr_cattree():
    """Kratzbaum-Tribuene: Sisal-Stamm mit drei Pluesch-Ebenen, Katzen schauen zu."""
    c = Canvas(104, 208)
    c.rect(18, 192, 86, 204, PLUSH, OUT, 1.4, radius=3)
    for x in (34, 70):
        c.rect(x - 6, 40, x + 6, 194, SISAL, OUT, 1.3)
        for y in range(46, 192, 7):
            c.line([(x - 6, y), (x + 6, y + 3)], SISAL_DK, 0.8)
    for (y, x0, x1) in ((150, 10, 94), (98, 6, 70), (46, 34, 100)):
        c.rect(x0, y, x1, y + 9, PLUSH, OUT, 1.4, radius=3)
        c.rect(x0 + 2, y + 6, x1 - 2, y + 9, PLUSH_DK, None)
    # Pompon an einer Schnur
    c.line([(88, 55), (92, 92)], OUT, 0.8)
    c.ellipse(92, 96, 5, 5, PINK, OUT, 1.0)
    # Zuschauer-Katzen
    draw_cat_sitting(c, 30, 150, 11, GINGER, GINGER_DK, True, 1)
    draw_cat_sitting(c, 66, 150, 10, CALICO_W, TABBY_DK, False, -1)
    draw_cat_sitting(c, 40, 98, 10, BLACKCAT, COAL, False, 1)
    draw_cat_sitting(c, 72, 46, 11, TABBY, TABBY_DK, True, -1)
    # Wimpelkette
    for i in range(7):
        x = 12 + i * 12
        col = [RED, GOLD, BLUE, GREEN][i % 4]
        c.poly([(x, 112), (x + 10, 112), (x + 5, 120)], col, OUT, 0.7)
    c.line([(10, 112), (96, 112)], OUT, 0.7)
    return c.result()


def spr_fans(fur_a, fur_a_dk, fur_b, fur_b_dk, text, sign_col, text_col):
    """Zwei Fan-Katzen halten ein Schild hoch."""
    def make():
        c = Canvas(124, 92)
        # Schild an zwei Staeben
        for x in (36, 88):
            c.line([(x, 34), (x, 60)], WOOD_DK, 2.0)
        c.rect(8, 4, 116, 36, sign_col, OUT, 1.6, radius=4)
        c.text(62, 20.5, text, 15 if len(text) < 10 else 12, text_col, stroke=1.0)
        draw_cat_sitting(c, 34, 90, 11, fur_a, fur_a_dk, True, -1)
        draw_cat_sitting(c, 90, 90, 11, fur_b, fur_b_dk, True, 1)
        # Pfoten am Stab
        c.ellipse(36, 60, 4, 3.4, fur_a, OUT, 0.9)
        c.ellipse(88, 60, 4, 3.4, fur_b, OUT, 0.9)
        return c.result()
    return make


def spr_cucumber():
    """Die gefuerchtete Gurke (liegt am Kurveninnenrand)."""
    c = Canvas(80, 40)
    c.ellipse(40, 33, 34, 4, (0, 0, 0, 60), None)
    c.ellipse(40, 22, 34, 11, GREEN, OUT, 1.5)
    c.ellipse(40, 17, 28, 4, GREEN_LT, None)
    rng = random.Random(5)
    for _ in range(14):
        x, y = 12 + rng.random() * 56, 16 + rng.random() * 12
        c.ellipse(x, y, 1.1, 1.1, GREEN_DK, None)
    c.ellipse(7, 22, 4, 5, GREEN_DK, OUT, 1.0)
    c.text(62, 6, "!", 10, RED, stroke=0.8)
    return c.result()


def spr_yarn():
    """Rotes Wollknaeuel mit losem Faden."""
    c = Canvas(60, 60)
    c.ellipse(30, 55, 22, 4, (0, 0, 0, 60), None)
    c.ellipse(30, 30, 24, 24, RED, OUT, 1.6)
    for k in range(6):
        a = k * math.pi / 6
        dx, dy = math.cos(a) * 22, math.sin(a) * 22
        c.line([(30 - dx * 0.3 - dy * 0.9, 30 - dy * 0.3 + dx * 0.9),
                (30 + dx * 0.3 - dy * 0.2, 30 + dy * 0.3 + dx * 0.2),
                (30 - dx * 0.3 + dy * 0.9, 30 - dy * 0.3 - dx * 0.9)], RED_DK, 1.1)
    c.ellipse(22, 20, 6, 4, (248, 120, 128, 255), None)
    c.line([(50, 44), (56, 52), (50, 58)], RED, 1.4)
    return c.result()


def spr_worm():
    """Freundlicher Regenwurm."""
    c = Canvas(48, 26)
    pts = [(4 + i * 3.4, 16 + math.sin(i * 0.9) * 4) for i in range(12)]
    for i, (x, y) in enumerate(pts):
        c.ellipse(x, y, 4.2, 4.2, (232, 132, 140, 255), OUT if i in (0, 11) else None, 1.0)
    for i, (x, y) in enumerate(pts):
        if i % 2 == 0:
            c.line([(x - 1, y - 3), (x + 1, y + 3)], (196, 92, 108, 255), 0.8)
    hx, hy = pts[-1]
    c.ellipse(hx + 1, hy - 1, 1.3, 1.6, COAL, None)
    c.ellipse(hx - 2.5, hy - 1, 1.3, 1.6, COAL, None)
    c.line([(hx - 2, hy + 2), (hx + 1, hy + 2.5)], COAL, 0.7)
    return c.result()


def spr_laser():
    """Leuchtender roter Laserpunkt."""
    c = Canvas(36, 36)
    c.glow(18, 18, 10, (255, 40, 40, 255), 210)
    c.glow(18, 18, 6, (255, 90, 90, 255), 240)
    c.ellipse(18, 18, 4.2, 4.2, (255, 230, 230, 255), None)
    return c.result()


def spr_catnip():
    """Katzenminze-Busch mit Lavendelblueten."""
    c = Canvas(84, 60)
    c.ellipse(42, 55, 36, 4, (0, 0, 0, 60), None)
    rng = random.Random(9)
    for _ in range(26):
        x, y = 10 + rng.random() * 64, 28 + rng.random() * 26
        c.ellipse(x, y, 7, 5, GREEN if rng.random() > 0.4 else GREEN_DK, OUT, 0.8)
    for _ in range(11):
        x = 12 + rng.random() * 60
        top = 6 + rng.random() * 14
        c.line([(x, 40), (x, top + 6)], GREEN_DK, 1.0)
        for k in range(4):
            c.ellipse(x + (k % 2 - 0.5) * 2, top + k * 4, 2.6, 2.2, LAVENDER if k % 2 else LAVENDER_DK, None)
    return c.result()


def spr_fish():
    """Goldfisch im Sprung."""
    c = Canvas(48, 32)
    c.poly([(36, 16), (47, 6), (44, 16), (47, 27)], ORANGE_DK, OUT, 1.0)
    c.ellipse(22, 16, 15, 9, ORANGE, OUT, 1.3)
    c.ellipse(20, 13, 9, 3, (255, 190, 100, 255), None)
    c.poly([(18, 8), (26, 1), (28, 9)], ORANGE_DK, OUT, 0.9)
    c.ellipse(12, 14, 2.6, 2.6, WHITE, OUT, 0.7)
    c.ellipse(11.5, 14, 1.3, 1.3, COAL, None)
    c.line([(6, 18), (9, 19)], COAL, 0.8)
    return c.result()


def spr_bowl():
    """Futternapf mit Trockenfutter und Namen: der Napfwechsel in der Boxengasse."""
    c = Canvas(76, 44)
    c.ellipse(38, 40, 32, 4, (0, 0, 0, 60), None)
    c.poly([(6, 16), (70, 16), (62, 38), (14, 38)], PINK, OUT, 1.5)
    c.ellipse(38, 16, 32, 7, (226, 88, 150, 255), OUT, 1.4)
    rng = random.Random(4)
    for _ in range(18):
        x, y = 14 + rng.random() * 48, 12 + rng.random() * 7
        c.ellipse(x, y, 2.4, 1.8, (176, 110, 60, 255), OUT, 0.5)
    c.text(38, 29, "LOLA", 10, WHITE, stroke=0.8)
    return c.result()


def spr_banner():
    """Start-/Ziel-Banner unter dem Karton-Portal (sprachneutral, klare Checkered-Optik)."""
    c = Canvas(208, 52)
    c.rect(4, 8, 204, 44, WHITE, OUT, 1.8, radius=5)
    for i in range(24):
        col = COAL if i % 2 == 0 else WHITE
        x0 = 8 + i * 8
        c.rect(x0, 10, x0 + 8, 15, col, None)
        c.rect(x0, 38, x0 + 8, 43, WHITE if i % 2 == 0 else COAL, None)
    # Zier-Sterne und Katzenkoepfe klar innerhalb des Rahmens
    for sx in (48, 160):
        pts = []
        for k in range(10):
            a = -math.pi * 0.5 + k * math.pi / 5
            r = 5.2 if k % 2 == 0 else 2.3
            pts.append((sx + math.cos(a) * r, 26.5 + math.sin(a) * r))
        c.poly(pts, GOLD, OUT, 0.9)
    for x in (22, 186):
        draw_cat_head(c, x, 27.5, 6.8, GINGER, GINGER_DK, True)
    c.text(104, 27, "LOLA GP", 18, RED, stroke=1.2, stroke_fill=OUT)
    return c.result()


def spr_sign(col, icon):
    """Sprachneutrales Piktogramm-Warnschild auf zwei Holzpfosten."""
    def make():
        c = Canvas(156, 60)
        for x in (34, 122):
            c.rect(x - 2, 30, x + 2, 58, WOOD_DK, OUT, 0.8)
        c.rect(4, 4, 152, 36, col, OUT, 1.6, radius=6)
        c.rect(7, 7, 149, 33, None, WHITE, 1.0, radius=5)
        if icon == "yarn":
            # Links-rechts-links S-Schikane Pfeil + Wollknaeuel rechts
            c.line([(24, 28), (44, 14), (66, 26), (86, 14)], OUT, 5.2)
            c.line([(24, 28), (44, 14), (66, 26), (86, 14)], WHITE, 3.0)
            c.poly([(93, 12), (82, 11), (88, 20)], WHITE, OUT, 0.9)
            c.ellipse(122, 20, 10, 10, RED, OUT, 1.2)
            c.line([(115, 14), (129, 25)], RED_DK, 1.1)
            c.line([(115, 25), (129, 14)], (248, 120, 128, 255), 0.9)
        elif icon == "cucumber":
            # Haarnadel-Pfeil links + Gurke & rotes Ausrufezeichen rechts
            c.line([(22, 28), (22, 14), (44, 14), (44, 25)], OUT, 4.8)
            c.line([(22, 28), (22, 14), (44, 14), (44, 25)], WHITE, 2.6)
            c.poly([(44, 30), (38, 22), (50, 22)], WHITE, OUT, 0.9)
            c.ellipse(92, 22, 19, 6.5, GREEN, OUT, 1.3)
            c.ellipse(92, 19, 14, 2.2, GREEN_LT, None)
            c.ellipse(126, 20, 7.5, 7.5, GOLD, OUT, 1.1)
            c.text(126, 20.5, "!", 11, RED, stroke=0.6)
        elif icon == "catnip":
            # Katzenminze-Busch links + drei tanzende Wirbel-Sterne rechts
            c.ellipse(34, 25, 14, 7.5, GREEN, OUT, 1.1)
            for k in range(4):
                c.ellipse(24 + k * 6.5, 13 + (k % 2) * 3, 3.0, 4.2, LAVENDER, OUT, 0.7)
            for wx in (74, 100, 126):
                c.ellipse(wx, 20, 8, 8, None, GOLD, 2.0)
                c.ellipse(wx, 20, 3.2, 3.2, WHITE, None)
        elif icon == "fish":
            # Sprungschanze + Sprungbogen-Pfeil + Goldfisch & Wellen rechts
            c.poly([(16, 28), (44, 28), (44, 17)], GOLD, OUT, 1.0)
            c.line([(46, 15), (62, 11), (78, 17)], WHITE, 2.6)
            c.poly([(83, 20), (73, 19), (79, 12)], WHITE, OUT, 0.8)
            c.ellipse(114, 17, 10, 5.8, ORANGE, OUT, 1.1)
            c.poly([(123, 17), (130, 11.5), (130, 22.5)], ORANGE_DK, OUT, 0.9)
            c.ellipse(109, 16, 1.6, 1.6, WHITE, None)
            c.line([(96, 27), (105, 25), (114, 28), (123, 25), (132, 28)], SKY, 1.8)
        return c.result()
    return make


def spr_flap(open_):
    """Katzenklappe: zu (rotes X-Symbol) oder offen (gruenes Haekchen + Pfeil), sprachneutral."""
    def make():
        c = Canvas(64, 72)
        c.rect(6, 14, 58, 66, WOOD, OUT, 1.6, radius=6)
        c.rect(12, 20, 52, 62, (82, 60, 44, 255), OUT, 1.2, radius=5)
        if open_:
            c.poly([(12, 20), (52, 20), (56, 8), (16, 8)], (190, 216, 236, 220), OUT, 1.2)
            c.poly([(22, 48), (32, 30), (42, 48), (36, 48), (36, 58), (28, 58), (28, 48)], GREEN, OUT, 1.0)
            c.rect(14, 0, 50, 11, GREEN, OUT, 1.0, radius=3)
            c.line([(25, 6), (30, 9), (39, 2.5)], WHITE, 2.0)
        else:
            c.rect(12, 20, 52, 62, (196, 222, 240, 230), OUT, 1.2, radius=5)
            c.line([(18, 26), (46, 56)], (240, 250, 255, 255), 1.0)
            c.rect(14, 0, 50, 11, RED, OUT, 1.0, radius=3)
            c.line([(27, 3), (37, 8)], WHITE, 2.0)
            c.line([(37, 3), (27, 8)], WHITE, 2.0)
        return c.result()
    return make


def spr_gnome():
    """Gartenzwerg schwenkt die Zielflagge."""
    c = Canvas(56, 84)
    c.ellipse(26, 80, 16, 3.5, (0, 0, 0, 60), None)
    c.line([(40, 30), (44, 4)], WOOD_DK, 1.6)
    for i in range(4):
        for j in range(3):
            col = COAL if (i + j) % 2 == 0 else WHITE
            c.rect(44 + i * 3, 4 + j * 4, 47 + i * 3, 8 + j * 4, col, None)
    c.rect(44, 4, 56, 16, None, OUT, 0.8)
    c.poly([(12, 78), (40, 78), (36, 48), (16, 48)], BLUE, OUT, 1.3)
    c.rect(14, 54, 38, 58, COAL, None)
    c.ellipse(26, 42, 10, 9, CREAM, OUT, 1.2)
    c.poly([(14, 46), (38, 46), (26, 66)], WHITE, OUT, 1.1)
    c.poly([(14, 38), (38, 38), (26, 8)], RED, OUT, 1.3)
    c.ellipse(22, 40, 1.4, 1.6, COAL, None)
    c.ellipse(30, 40, 1.4, 1.6, COAL, None)
    c.ellipse(26, 44, 3, 2.4, (240, 150, 140, 255), None)
    c.ellipse(40, 32, 4, 4, CREAM, OUT, 1.0)
    return c.result()


def spr_sunflower():
    c = Canvas(44, 104)
    c.line([(22, 100), (22, 34)], GREEN_DK, 2.6)
    for s, y in ((-1, 70), (1, 56)):
        c.ellipse(22 + s * 9, y, 9, 4, GREEN, OUT, 1.0)
    for k in range(12):
        a = k / 12 * 2 * math.pi
        c.ellipse(22 + math.cos(a) * 12, 24 + math.sin(a) * 12, 6, 6, GOLD, OUT, 0.8)
    c.ellipse(22, 24, 9, 9, (120, 78, 40, 255), OUT, 1.1)
    for k in range(6):
        a = k / 6 * 2 * math.pi
        c.ellipse(22 + math.cos(a) * 4, 24 + math.sin(a) * 4, 1.1, 1.1, (80, 50, 24, 255), None)
    return c.result()


# ---------------------------------------------------------------------------
# Texturen (32x32, kachelbar)
# ---------------------------------------------------------------------------
def tex_asphalt():
    a = tex_noise(21, (78, 82, 92), (9, 9, 10), 0.03, (150, 152, 160))
    return Image.fromarray(a, "RGB")


def tex_lawn():
    a = tex_noise(22, (86, 168, 70), (8, 14, 8))
    a[:, 16:] = np.clip(a[:, 16:].astype(int) + (14, 18, 10), 0, 255)   # Maehstreifen
    rng = random.Random(22)
    for _ in range(5):
        x, y = rng.randrange(32), rng.randrange(32)
        a[y, x] = (250, 250, 240) if rng.random() > 0.5 else (250, 214, 70)  # Gaensebluemchen
    return Image.fromarray(a, "RGB")


def tex_gravel():
    a = tex_noise(23, (226, 212, 186), (16, 16, 14), 0.08, (176, 160, 136))
    return Image.fromarray(a, "RGB")


def tex_carton():
    a = tex_noise(24, (196, 150, 98), (8, 7, 6))
    for x in range(0, 32, 4):
        a[:, x] = (170, 126, 80)
    a[14:16, :] = (150, 108, 66)
    return Image.fromarray(a, "RGB")


def tex_catnip():
    a = tex_noise(25, (92, 150, 84), (10, 14, 10))
    rng = random.Random(25)
    for _ in range(26):
        x, y = rng.randrange(32), rng.randrange(32)
        a[y, x] = (186, 150, 236)
        a[(y + 1) % 32, x] = (140, 110, 200)
    return Image.fromarray(a, "RGB")


def tex_water():
    a = tex_noise(26, (64, 140, 196), (8, 12, 14))
    rng = random.Random(26)
    for _ in range(6):
        x, y = rng.randrange(32), rng.randrange(32)
        for dx in range(-3, 4):
            a[y, (x + dx) % 32] = (186, 226, 250)
    return Image.fromarray(a, "RGB")


def tex_wood():
    a = tex_noise(27, (170, 118, 70), (10, 8, 6))
    for x in range(0, 32, 8):
        a[:, x] = (110, 72, 42)
        a[:, x + 1] = (196, 144, 92)
    return Image.fromarray(a, "RGB")


def tex_hedge():
    rng = random.Random(28)
    im = Image.new("RGB", (32, 32), (40, 110, 52))
    d = ImageDraw.Draw(im)
    for _ in range(40):
        x, y = rng.randrange(32), rng.randrange(32)
        col = [(58, 140, 64), (30, 90, 44), (80, 160, 80)][rng.randrange(3)]
        for ox in (-32, 0, 32):
            for oy in (-32, 0, 32):
                d.ellipse([x + ox - 3, y + oy - 2, x + ox + 3, y + oy + 2], fill=col)
    return im


SPRITES = {
    "prop_k9_cattree.png": spr_cattree,
    "prop_k9_fans_a.png": spr_fans(GINGER, GINGER_DK, TABBY, TABBY_DK, "MEOW!", RED, WHITE),
    "prop_k9_fans_b.png": spr_fans(BLACKCAT, COAL, CALICO_W, TABBY_DK, "LOLA 4 EVER", PINK, WHITE),
    "prop_k9_fans_c.png": spr_fans(TABBY, TABBY_DK, GINGER, GINGER_DK, "GO GO GO!", BLUE, GOLD),
    "prop_k9_cucumber.png": spr_cucumber,
    "prop_k9_yarn.png": spr_yarn,
    "prop_k9_worm.png": spr_worm,
    "prop_k9_laser.png": spr_laser,
    "prop_k9_catnip.png": spr_catnip,
    "prop_k9_fish.png": spr_fish,
    "prop_k9_bowl.png": spr_bowl,
    "prop_k9_banner.png": spr_banner,
    "prop_k9_sign_schikane.png": spr_sign(RED, "yarn"),
    "prop_k9_sign_gurke.png": spr_sign(GREEN_DK, "cucumber"),
    "prop_k9_sign_minze.png": spr_sign(LAVENDER_DK, "catnip"),
    "prop_k9_sign_teich.png": spr_sign(BLUE_DK, "fish"),
    "prop_k9_flap_closed.png": spr_flap(False),
    "prop_k9_flap_open.png": spr_flap(True),
    "prop_k9_gnome.png": spr_gnome,
    "prop_k9_sunflower.png": spr_sunflower,
}

TEXTURES = {
    "tex_k9_asphalt.png": tex_asphalt,
    "tex_k9_lawn.png": tex_lawn,
    "tex_k9_gravel.png": tex_gravel,
    "tex_k9_carton.png": tex_carton,
    "tex_k9_catnip.png": tex_catnip,
    "tex_k9_water.png": tex_water,
    "tex_k9_wood.png": tex_wood,
    "tex_k9_hedge.png": tex_hedge,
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
    print(f"track9 assets: {len(SPRITES)} Sprites, {len(TEXTURES)} Texturen -> {out_dir}")
    if sheet:
        contact_sheet(made, None, sheet)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(SPR_DIR))
    ap.add_argument("--sheet", default=None)
    a = ap.parse_args()
    build_all(Path(a.out), Path(a.sheet) if a.sheet else None)
    return 0


if __name__ == "__main__":
    sys.exit(main())
