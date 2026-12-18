"""Erzeugt die Grafiken fuer Lola-Kart Strecke 5 "Wohnzimmer-Zoomies" (Neuaufbau).

Prozedural (Pillow + numpy), angelehnt an das echte Wohnzimmer:
  32x32-Kacheltexturen (tex_z5_*.png, fuer r3d.load_tex):
    Vinylboden Eiche hell, Rauten-Teppich, Sisal (Kratzbaum), graues Fell (Kratzbaum-Liegemulde),
    rotes Sofagewebe
  Billboard-Props (prop_z5_*.png, + .r565):
    Gitarre, geometrische Stehlampe, Bogenhanf im roten Topf, Gummibaum, Kletterpflanze,
    Spielzeugkorb, Motorikschleife, Kratzbrett-Welle, Pinguin-Kuscheltier
  Flug-Wegweiser (Sprungstrecken): Luftballons rot/blau/gelb, Ballon-Ring (Turbo), Ballon-Ring (Items)

Das Balkonfenster (prop_window_living.png) bleibt unveraendert.

Aufruf:  python tools/build_track5_living_assets.py [--out DIR] [--sheet kontakt.png]
"""

from __future__ import annotations

import argparse
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from lola_sprite_kit import Canvas, contact_sheet, mix, tex_noise, write_r565  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[1]
SPR_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart" / "sprites"

# Tageslicht-Palette des Wohnzimmers
OUT = (30, 32, 40, 255)
WHITE = (248, 248, 250, 255)
BLACK = (34, 36, 42, 255)
LEAF = (52, 128, 62, 255)
LEAF_DK = (30, 86, 44, 255)
LEAF_HI = (110, 176, 90, 255)
WOOD = (196, 150, 98, 255)
WOOD_DK = (128, 86, 52, 255)
RED = (214, 40, 70, 255)
RED_DK = (150, 22, 48, 255)
GOLD = (246, 196, 62, 255)
BLUE = (56, 116, 210, 255)
GREEN = (60, 170, 80, 255)
WARM = (255, 214, 140, 255)
BEIGE = (226, 204, 160, 255)
BEIGE_DK = (182, 156, 110, 255)


# ---------------------------------------------------------------------------
# Texturen
# ---------------------------------------------------------------------------
def tex_floor():
    """Vinyl-Dielen in heller Eiche (zwei Dielen je Kachel, versetzte Stoesse)."""
    a = tex_noise(21, (206, 170, 124), (8, 7, 6))
    for x in range(32):
        a[:, x] = np.clip(a[:, x].astype(int) + int(6 * math.sin(x * 1.7)), 0, 255)
    a[:, 0] = (168, 132, 92)
    a[:, 16] = (168, 132, 92)
    a[10, 1:16] = (176, 140, 98)
    a[26, 17:32] = (176, 140, 98)
    return Image.fromarray(a, "RGB")


def tex_rug():
    """Kelim-Teppich: grau-blauer Grund mit Rauten in Tuerkis, Rot, Creme und Dunkelblau."""
    bg = np.array((132, 146, 168), dtype=np.uint8)
    a = np.zeros((32, 32, 3), dtype=np.uint8)
    a[:] = bg
    yy, xx = np.mgrid[0:32, 0:32]
    cols = [(70, 168, 170), (176, 82, 84), (238, 228, 206), (44, 56, 92)]
    for k, (cx, cy) in enumerate(((8, 8), (24, 8), (8, 24), (24, 24))):
        d = np.abs(xx - cx) + np.abs(yy - cy)
        a[d <= 7] = cols[k % 4]
        a[d <= 4] = cols[(k + 2) % 4]
        a[d <= 1] = cols[(k + 1) % 4]
    for i in range(0, 32, 4):  # feine Zickzack-Bordueren
        a[15:17, i:i + 2] = (238, 228, 206)
        a[i:i + 2, 15:17] = (44, 56, 92)
    return Image.fromarray(a, "RGB")


def tex_sisal():
    a = tex_noise(22, (214, 188, 140), (10, 9, 8))
    for y in range(0, 32, 3):
        a[y, :] = (170, 144, 100)
    for y in range(1, 32, 3):
        a[y, ::5] = (236, 214, 170)
    return Image.fromarray(a, "RGB")


def tex_fur():
    a = tex_noise(23, (150, 152, 158), (22, 22, 22), 0.05, (214, 216, 222))
    return Image.fromarray(a, "RGB")


def tex_sofa():
    a = tex_noise(24, (176, 30, 40), (12, 5, 6))
    a[::2, ::2] = np.clip(a[::2, ::2].astype(int) - 14, 0, 255)
    return Image.fromarray(a, "RGB")


def tex_books():
    """Ein Billy-Fach: weisser Boden und Seitenwand, ruhige Buchruecken in gedeckten Farben, eine Box."""
    rng = random.Random(55)
    a = np.zeros((32, 32, 3), dtype=np.uint8)
    a[:, :] = (226, 230, 236)                      # Rueckwand (leicht verschattet)
    spines = [(46, 62, 104), (128, 40, 52), (196, 150, 70), (112, 140, 110), (150, 154, 162),
              (232, 222, 200), (70, 96, 140), (176, 96, 70)]
    x = 2
    while x < 22:
        w = rng.choice((2, 2, 3))
        h = rng.randint(17, 25)
        c = rng.choice(spines)
        a[29 - h:29, x:x + w] = c
        a[29 - h, x:x + w] = tuple(min(255, v + 30) for v in c)    # Lichtkante oben
        x += w + (1 if rng.random() < 0.15 else 0)
    a[13:29, 23:31] = (238, 240, 244)              # Aufbewahrungsbox
    a[13, 23:31] = (250, 250, 252)
    a[20:22, 26:28] = (170, 176, 186)              # Griffloch
    a[29:32, :] = (246, 247, 250)                  # Fachboden
    a[29, :] = (255, 255, 255)
    a[:, 0:2] = (240, 242, 246)                    # Seitenwand
    a[0:2, :] = (206, 210, 218)                    # Schatten unter dem Fachboden darueber
    return Image.fromarray(a, "RGB")


# ---------------------------------------------------------------------------
# Billboard-Props
# ---------------------------------------------------------------------------
def spr_guitar():
    c = Canvas(56, 128)
    c.rect(24, 6, 32, 62, (92, 58, 36, 255), OUT, 1.2)                # Hals
    for y in range(12, 60, 6):
        c.line([(24.5, y), (31.5, y)], (210, 200, 180, 255), 0.5)
    c.rect(21, 2, 35, 12, (70, 44, 28, 255), OUT, 1.2, radius=2)      # Kopf
    c.ellipse(28, 76, 15, 14, (226, 176, 108, 255), OUT, 1.5)         # oberer Korpus
    c.ellipse(28, 104, 20, 19, (226, 176, 108, 255), OUT, 1.5)        # unterer Korpus
    c.ellipse(28, 78, 13, 11, (238, 192, 126, 255), None)
    c.ellipse(28, 104, 18, 17, (238, 192, 126, 255), None)
    c.ellipse(28, 88, 6, 6, (52, 34, 24, 255), OUT, 1.0)              # Schallloch
    c.rect(20, 110, 36, 114, (70, 44, 28, 255), OUT, 0.8)             # Steg
    for k in range(3):
        c.line([(26.5 + k * 1.5, 8), (26.5 + k * 1.5, 112)], (240, 240, 240, 255), 0.4)
    return c.result()


def spr_floorlamp():
    """Geometrische Drahtlampe (Polyeder) mit Gluehbirne, schwarzer Stab, runder Fuss."""
    c = Canvas(68, 176)
    c.glow(34, 34, 16, (255, 200, 120, 255), 120)
    pts = [(34, 6), (58, 22), (58, 48), (34, 64), (10, 48), (10, 22)]
    for i in range(6):
        c.line([pts[i], pts[(i + 1) % 6]], BLACK, 1.4)
    for p in (pts[1], pts[2], pts[4], pts[5]):
        c.line([pts[0], p], BLACK, 1.0)
        c.line([pts[3], p], BLACK, 1.0)
    c.line([(10, 35), (58, 35)], BLACK, 1.0)
    c.ellipse(34, 36, 6, 7, (255, 232, 170, 255), OUT, 1.0)
    c.ellipse(33, 34, 2.5, 3, WHITE, None)
    c.rect(32.6, 64, 35.4, 168, BLACK, None)
    c.ellipse(34, 170, 16, 4, BLACK, OUT, 1.0)
    return c.result()


def spr_snakeplant():
    c = Canvas(64, 92)
    rng = random.Random(5)
    for k in range(7):
        x0 = 20 + k * 4 + rng.uniform(-2, 2)
        top = 6 + rng.uniform(0, 20)
        lean = rng.uniform(-10, 10)
        col = LEAF if k % 2 else mix(LEAF, (200, 210, 90), 0.25)
        c.poly([(x0 - 4, 62), (x0 + 4, 62), (x0 + lean + 1, top), (x0 + lean - 1, top + 2)], col, OUT, 1.0)
        c.line([(x0, 60), (x0 + lean * 0.9, top + 6)], LEAF_HI, 0.6)
    c.poly([(14, 58), (50, 58), (46, 90), (18, 90)], RED, OUT, 1.4)     # roter Glanztopf
    c.poly([(18, 60), (24, 60), (22, 88), (20, 88)], (250, 130, 150, 255), None)
    return c.result()


def spr_rubberplant():
    c = Canvas(76, 100)
    c.line([(38, 70), (38, 18)], WOOD_DK, 2.0)
    rng = random.Random(9)
    for k in range(9):
        y = 18 + k * 6
        side = -1 if k % 2 else 1
        cx = 38 + side * rng.uniform(10, 18)
        cy = y + rng.uniform(-2, 2)
        c.ellipse(cx, cy, 11, 5, LEAF, OUT, 1.1)
        c.line([(38, y + 2), (cx + side * 8, cy)], LEAF_DK, 0.7)
    c.ellipse(38, 12, 8, 4, LEAF_HI, OUT, 1.0)
    c.poly([(22, 68), (54, 68), (50, 98), (26, 98)], WHITE, OUT, 1.4)
    c.poly([(48, 70), (52, 70), (48, 96), (46, 96)], (214, 216, 224, 255), None)
    return c.result()


def spr_climber():
    """Grosse Kletterpflanze am Moosstab (Ecke beim Bücherregal)."""
    c = Canvas(92, 208)
    c.rect(43, 20, 49, 186, (110, 88, 60, 255), OUT, 1.0)
    rng = random.Random(13)
    for k in range(26):
        y = 14 + k * 6.6 + rng.uniform(-3, 3)
        side = -1 if k % 2 else 1
        cx = 46 + side * rng.uniform(8, 26)
        r = rng.uniform(8, 13)
        col = rng.choice([LEAF, LEAF_DK, mix(LEAF, LEAF_HI, 0.4)])
        c.pieslice(cx, y, r, r * 0.8, 200 if side > 0 else -20, 380 if side > 0 else 160, col, OUT, 1.0)
    c.poly([(26, 182), (66, 182), (60, 206), (32, 206)], (200, 196, 190, 255), OUT, 1.4)
    return c.result()


def spr_toybasket():
    c = Canvas(76, 68)
    c.ellipse(26, 20, 9, 9, (250, 200, 40, 255), OUT, 1.0)
    c.rect(40, 10, 56, 24, (64, 170, 220, 255), OUT, 1.0, radius=3)
    c.ellipse(50, 18, 4, 4, RED, None)
    c.ellipse(36, 26, 7, 7, (120, 200, 90, 255), OUT, 1.0)
    c.poly([(8, 30), (68, 30), (62, 64), (14, 64)], BEIGE, OUT, 1.6)
    for y in range(34, 62, 4):
        c.line([(10 + (y - 30) * 0.15, y), (66 - (y - 30) * 0.15, y)], BEIGE_DK, 0.8)
    c.ellipse(38, 30, 30, 5, mix(BEIGE, (255, 255, 255), 0.3), OUT, 1.2)
    c.ellipse(20, 46, 3, 2.5, BLACK, None)    # Baerchengesicht auf dem Korb
    c.ellipse(30, 46, 3, 2.5, BLACK, None)
    return c.result()


def spr_beadmaze():
    c = Canvas(60, 68)
    c.rect(6, 56, 54, 66, WOOD, OUT, 1.3, radius=2)
    wires = [((12, 56), (10, 20), (30, 12), (34, 56)), ((22, 56), (24, 28), (48, 18), (50, 56)),
             ((40, 56), (36, 36), (14, 34), (16, 56))]
    cols = [RED, (250, 200, 40, 255), BLUE, GREEN]
    for wi, (p0, p1, p2, p3) in enumerate(wires):
        pts = []
        for i in range(21):
            t = i / 20
            x = (1 - t) ** 3 * p0[0] + 3 * (1 - t) ** 2 * t * p1[0] + 3 * (1 - t) * t * t * p2[0] + t ** 3 * p3[0]
            y = (1 - t) ** 3 * p0[1] + 3 * (1 - t) ** 2 * t * p1[1] + 3 * (1 - t) * t * t * p2[1] + t ** 3 * p3[1]
            pts.append((x, y))
        c.line(pts, cols[wi], 1.6)
        for k in (5, 9, 13):
            c.ellipse(pts[k][0], pts[k][1], 2.6, 2.6, cols[(wi + k) % 4], OUT, 0.6)
    return c.result()


def spr_scratcher():
    """Kratzbrett-Welle aus Pappe/Sisal (liegt auf dem Teppich)."""
    c = Canvas(100, 44)
    pts_top = [(4 + i * 4, 26 - 12 * math.sin(i / 23 * math.pi * 1.6)) for i in range(24)]
    poly = pts_top + [(96, 40), (4, 40)]
    c.poly(poly, BEIGE, OUT, 1.5)
    for i in range(0, 24, 2):
        x, y = pts_top[i]
        c.line([(x, y + 2), (x, 39)], BEIGE_DK, 0.8)
    c.line(pts_top, (246, 232, 200, 255), 1.4)
    return c.result()


def spr_plush():
    """Pinguin-Kuscheltier (liegt auf dem Teppich)."""
    c = Canvas(52, 56)
    c.ellipse(26, 32, 18, 21, BLACK, OUT, 1.4)
    c.ellipse(26, 36, 12, 15, WHITE, None)
    c.ellipse(20, 22, 3, 3.4, WHITE, None)
    c.ellipse(32, 22, 3, 3.4, WHITE, None)
    c.ellipse(20, 22, 1.4, 1.6, BLACK, None)
    c.ellipse(32, 22, 1.4, 1.6, BLACK, None)
    c.poly([(23, 27), (29, 27), (26, 32)], (250, 160, 40, 255), OUT, 0.8)
    c.ellipse(16, 53, 6, 3, (250, 160, 40, 255), OUT, 0.9)
    c.ellipse(36, 53, 6, 3, (250, 160, 40, 255), OUT, 0.9)
    c.poly([(10, 34), (28, 30), (14, 44)], RED, OUT, 1.0)                # roter Schal
    c.ellipse(40, 14, 5, 5, (120, 210, 90, 255), OUT, 0.9)               # gruene Bommel
    return c.result()


# ---------------------------------------------------------------------------
# Flug-Wegweiser: Luftballons und Ballon-Ringe ueber den langen Rampenspruengen
# ---------------------------------------------------------------------------
def _balloon(c, cx, cy, r, col, knot=True):
    """Ein Luftballon (leicht oval) mit Glanzpunkt und Knoten."""
    c.ellipse(cx, cy, r, r * 1.18, col, OUT, 1.2)
    c.ellipse(cx - r * 0.38, cy - r * 0.45, r * 0.26, r * 0.36, (255, 255, 255, 210), None)
    if knot:
        c.poly([(cx - r * 0.18, cy + r * 1.30), (cx + r * 0.18, cy + r * 1.30), (cx, cy + r * 1.12)], col, OUT, 0.8)


def spr_balloon(col):
    """Einzelner Luftballon an einer Schnur (Spur entlang der Flugbahn)."""
    def make():
        c = Canvas(28, 52)
        c.line([(14, 33), (12, 40), (16, 46), (14, 51)], (90, 90, 100, 255), 0.9)
        _balloon(c, 14, 15, 11, col)
        return c.result()
    return make


def spr_ring(cols, center_col, sign):
    """Ring aus 14 Luftballons; in der Mitte ein Zeichen (Turbo-Pfeile bzw. Item-Fragezeichen).
    Die Mitte bleibt sonst frei, damit man den Durchflug sieht."""
    def make():
        c = Canvas(112, 112)
        n = 14
        for k in range(n):
            a = k / n * 2 * math.pi - math.pi / 2
            x, y = 56 + math.cos(a) * 44, 56 + math.sin(a) * 44
            _balloon(c, x, y, 9.5, cols[k % len(cols)], knot=False)
        if sign == "turbo":
            for dy in (-9, 3):
                c.poly([(44, 50 + dy), (56, 38 + dy), (68, 50 + dy), (68, 56 + dy), (56, 44 + dy), (44, 56 + dy)],
                       center_col, OUT, 1.0)
        else:
            c.text(56, 57, "?", 30, center_col, stroke=1.6)
        return c.result()
    return make


BALLOON_RED = (232, 52, 72, 255)
BALLOON_BLUE = (60, 132, 236, 255)
BALLOON_YEL = (250, 204, 50, 255)
BALLOON_PINK = (240, 96, 190, 255)
BALLOON_CYAN = (60, 210, 230, 255)


# Fensterbild: das bisherige Bild, unten an der gemalten Fensterbank beschnitten. Die 3D-Fensterbank
# liegt genau an der neuen Unterkante (Lua: WIN_BOT = 142 - 96 * 143 / 160 = 56.2), so stehen Katzenbett,
# Pflanze und Lampe aus jeder Blickrichtung auf der echten Fensterbank.
WINDOW_SRC = SPR_DIR / "prop_window_living.png"
WINDOW_KEEP_ROWS = 143


def spr_window():
    im = Image.open(WINDOW_SRC).convert("RGBA")
    return im.crop((0, 0, im.width, WINDOW_KEEP_ROWS))


SPRITES = {
    "prop_z5_window.png": spr_window,
    "prop_z5_guitar.png": spr_guitar,
    "prop_z5_floorlamp.png": spr_floorlamp,
    "prop_z5_snakeplant.png": spr_snakeplant,
    "prop_z5_rubberplant.png": spr_rubberplant,
    "prop_z5_climber.png": spr_climber,
    "prop_z5_toybasket.png": spr_toybasket,
    "prop_z5_beadmaze.png": spr_beadmaze,
    "prop_z5_scratcher.png": spr_scratcher,
    "prop_z5_plush.png": spr_plush,
    "prop_z5_balloon_r.png": spr_balloon(BALLOON_RED),
    "prop_z5_balloon_b.png": spr_balloon(BALLOON_BLUE),
    "prop_z5_balloon_y.png": spr_balloon(BALLOON_YEL),
    "prop_z5_ring_turbo.png": spr_ring([BALLOON_YEL, (255, 140, 40, 255)], (255, 236, 90, 255), "turbo"),
    "prop_z5_ring_item.png": spr_ring([BALLOON_PINK, BALLOON_CYAN], (255, 255, 255, 255), "item"),
}

TEXTURES = {
    "tex_z5_floor.png": tex_floor,
    "tex_z5_rug.png": tex_rug,
    "tex_z5_sisal.png": tex_sisal,
    "tex_z5_fur.png": tex_fur,
    "tex_z5_sofa.png": tex_sofa,
    "tex_z5_books.png": tex_books,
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
    print(f"track5 assets: {len(SPRITES)} Sprites, {len(TEXTURES)} Texturen -> {out_dir}")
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
