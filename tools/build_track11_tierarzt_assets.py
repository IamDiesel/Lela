"""Erzeugt alle Grafiken und Geraeusche fuer Lola-Kart Strecke 11 "Tierarztpraxis Dr. Pfote".

Komplett prozedural (Pillow + numpy), reproduzierbar und ohne Lizenzfragen. Lola will beim
Tierarzt nur eins: raus. Comic-Stil wie die Strecken 5, 8, 9 und 10; helle Praxisfarben (Mint,
Weiss, Holz), lustig statt gruselig (keine Spritzen, Dr. Pfote ist freundlich).

Erzeugt in sd_games_examples/lola_kart/:
  sprites/prop_k11_*.png (+ .r565-Cache)   Billboard-Figuren
    Transportboxen (offen / mit Katzenaugen), offene Haustuer (Runde 3, vier Streifen), Bello der Bernhardiner
    (schlafend / wach / bellend), Zeitschriften, Leckerli-Glas (steht / umgekippt), Leckerli,
    Papagei, Hamsterkugel, Schildkroete, Waagen-Anzeige, Schilder, Nass-Schild, Mopp-Eimer,
    Pflanze, Dobby mit Pflaster, Dr. Pfote (winkt / mit Thermometer / mit Kescher),
    Riesen-Thermometer, Katzengesichter (Katzenstation), Physio-Ball, Wassernapf,
    Wartezimmer-Patienten (Mops mit Halskrause, Kaninchen mit Verband)
    Grosse Figuren nah an der Fahrbahn werden mit Aufloesungsfaktor 2-3 gezeichnet, damit der
    3D-Renderer sie beim Vorbeifahren nicht verwirft (Skalierungsgrenze 4,5).
  sprites/wall_k11_*.png (+ .r565-Cache)   deckende Wand-Bilder fuer r3d.add_quad_sprite
    Haustuer, Aquarium, Poster (Zahnpflege, Pfoten-Fitness, Pfoten waschen), Roentgen-Leuchtkaesten
  sprites/tex_k11_*.png                    32x32-Kacheltexturen fuer r3d.load_tex()
    Boden, Tresen, Edelstahl, Hunderampe, Tunnel, Fussmatte, Parkett, Laufband, Regalholz, Fliesen
  audio/snd_k11_*.wav                      Geraeusche (22050 Hz, mono, 16 bit):
    Bellen, Lautsprecher-Gong, klirrendes Glas mit Leckerli, Wusch (Thermometer / Kescher)

Aufruf:
  python tools/build_track11_tierarzt_assets.py                # erzeugt alle Dateien
  python tools/build_track11_tierarzt_assets.py --sheet x.png  # zusaetzlich Kontaktbogen
"""

from __future__ import annotations

import argparse
import math
import random
import sys
import wave
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from lola_sprite_kit import Canvas, contact_sheet, mix, tex_noise, write_r565  # noqa: E402

# Aufloesungsfaktor der gerade erzeugten Grafik (siehe SPRITES: Eintraege (Funktion, Faktor)).
_RES = [1]


def canvas(w: int, h: int) -> Canvas:
    """Zeichenflaeche in Entwurfs-Pixeln; Ausgabe mit dem aktuellen Aufloesungsfaktor."""
    return Canvas(w, h, res=_RES[0])


REPO_ROOT = Path(__file__).resolve().parents[1]
GAME_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart"


# ---------------------------------------------------------------------------
# Farbpalette "Praxis": Mint, Weiss, Holz, Edelstahl
# ---------------------------------------------------------------------------
OUT = (34, 36, 44, 255)
WHITE = (252, 252, 250, 255)
OFFW = (236, 238, 236, 255)
MINT = (120, 206, 184, 255)
MINT_DK = (70, 156, 136, 255)
MINT_LT = (190, 236, 222, 255)
STEEL = (196, 204, 212, 255)
STEEL_DK = (140, 150, 162, 255)
WOOD = (196, 150, 98, 255)
WOOD_DK = (146, 104, 62, 255)
RED = (226, 64, 64, 255)
RED_DK = (160, 36, 40, 255)
BLUE = (70, 130, 220, 255)
BLUE_DK = (40, 84, 160, 255)
YELLOW = (250, 210, 70, 255)
ORANGE = (240, 140, 50, 255)
GREEN = (90, 180, 90, 255)
GREEN_DK = (50, 120, 56, 255)
PINK = (240, 150, 170, 255)
COAL = (40, 40, 48, 255)
GREY = (150, 150, 158, 255)
GREY_DK = (100, 100, 110, 255)
BROWN = (150, 96, 56, 255)
BROWN_DK = (100, 62, 34, 255)
TAN = (236, 206, 160, 255)
XRAY_BG = (20, 40, 44, 255)
XRAY = (180, 250, 230, 255)
XRAY_DIM = (90, 160, 150, 255)


def cat_eyes(c: Canvas, cx, cy, s, col=(250, 220, 80, 255)):
    """Zwei leuchtende Katzenaugen (schlitzfoermige Pupillen) im Dunkeln."""
    for side in (-1, 1):
        x = cx + side * s * 0.9
        c.ellipse(x, cy, s * 0.6, s * 0.45, col, None)
        c.ellipse(x, cy, s * 0.14, s * 0.4, COAL, None)


# ---------------------------------------------------------------------------
# Sprites
# ---------------------------------------------------------------------------
def carrier(with_cat: bool, body=BLUE, body_dk=BLUE_DK):
    """Transportbox (Kunststoff, Gittertuer). with_cat = Augen schauen aus dem Dunkeln."""
    def make():
        c = canvas(104, 80)
        c.ellipse(52, 76, 44, 4, (0, 0, 0, 60), None)
        c.rect(6, 20, 98, 74, body, OUT, 1.8, radius=10)
        c.rect(6, 20, 98, 30, mix(body, WHITE, 0.25), None, radius=10)
        c.rect(36, 6, 68, 20, GREY_DK, OUT, 1.4, radius=5)          # Griff
        c.rect(42, 10, 62, 20, (0, 0, 0, 0), None)
        c.line([(6, 47), (98, 47)], body_dk, 1.4)                   # Naht
        # Gittertuer
        c.rect(24, 28, 80, 70, (30, 32, 40, 255), OUT, 1.4, radius=6)
        if with_cat:
            cat_eyes(c, 52, 46, 7)
        for x in range(28, 80, 7):
            c.line([(x, 29), (x, 69)], STEEL, 1.4)
        c.line([(24, 49), (80, 49)], STEEL, 1.4)
        # Luftschlitze
        for k in range(3):
            c.line([(86, 30 + k * 8), (94, 30 + k * 8)], body_dk, 1.4)
        return c.result()
    return make



def dog(pose: str):
    """Bello, gutmuetiger Bernhardiner. pose: sleep / awake / bark."""
    def make():
        c = canvas(160, 104)
        c.ellipse(80, 98, 66, 6, (0, 0, 0, 60), None)
        # Koerper liegend
        c.ellipse(96, 70, 56, 28, WHITE, OUT, 1.8)
        c.ellipse(104, 62, 34, 18, BROWN, None)
        c.ellipse(126, 74, 18, 14, BROWN, None)
        # Pfoten vorn
        c.ellipse(34, 92, 14, 7, WHITE, OUT, 1.2)
        c.ellipse(58, 94, 14, 7, WHITE, OUT, 1.2)
        # Schwanz
        wag = 6 if pose == "awake" else 0
        c.line([(150, 70), (156, 56 - wag), (150, 46 - wag)], BROWN, 6)
        # Kopf
        hy = 58 if pose != "sleep" else 66
        c.ellipse(44, hy, 30, 26, WHITE, OUT, 1.8)
        c.ellipse(44, hy - 12, 26, 14, BROWN, None)
        c.rect(40, hy - 26, 48, hy - 4, WHITE, None)                       # Blesse
        for side in (-1, 1):                                               # Schlappohren
            c.ellipse(44 + side * 28, hy + 2, 9, 16, BROWN_DK, OUT, 1.4)
        c.ellipse(44, hy + 12, 14, 9, WHITE, OUT, 1.2)                      # Schnauze
        c.ellipse(44, hy + 6, 5, 3.5, COAL, None)                           # Nase
        if pose == "sleep":
            for side in (-1, 1):
                c.line([(44 + side * 16, hy - 2), (44 + side * 10, hy + 1), (44 + side * 4, hy - 2)], COAL, 1.4)
            c.text(84, 20, "z", 12, (120, 140, 200, 255))
            c.text(96, 10, "Z", 16, (120, 140, 200, 255))
        else:
            for side in (-1, 1):
                c.ellipse(44 + side * 11, hy - 2, 4.5, 5, WHITE, OUT, 1.0)
                c.ellipse(44 + side * 11, hy - 1, 2.4, 3, COAL, None)
            if pose == "bark":
                c.ellipse(44, hy + 20, 9, 8, (120, 30, 40, 255), OUT, 1.2)     # offenes Maul
                c.ellipse(44, hy + 24, 5, 3, PINK, None)
                for k in range(3):                                               # Schallwellen
                    r = 16 + k * 10
                    c.d.arc([(10 - r) * c.ss, (hy + 16 - r) * c.ss, (10 + r) * c.ss, (hy + 16 + r) * c.ss], 140, 220,
                            fill=(250, 250, 250, 255), width=int(2 * c.ss))
                c.text(46, 12, "WUFF!", 15, RED, stroke=1.4, stroke_fill=WHITE)
            else:
                c.line([(36, hy + 16), (44, hy + 19), (52, hy + 16)], COAL, 1.2)
                c.ellipse(52, hy + 22, 4, 6, PINK, OUT, 0.8)                   # Zunge
        # Halsband mit Fass (Bernhardiner!)
        c.d.arc([(44 - 26) * c.ss, (hy + 4) * c.ss, (44 + 26) * c.ss, (hy + 30) * c.ss], 20, 160, fill=RED,
                 width=int(3.5 * c.ss))
        c.rect(36, hy + 26, 52, hy + 36, WOOD, OUT, 1.0, radius=3)
        return c.result()
    return make




def spr_magazines():
    c = canvas(64, 80)
    c.rect(10, 20, 54, 76, WOOD, OUT, 1.6)
    for k, col in enumerate((RED, BLUE, YELLOW)):
        c.rect(14 + k * 12, 6 + k * 3, 26 + k * 12, 40, col, OUT, 1.0)
    c.text(32, 58, "TIER", 8, WHITE)
    return c.result()


def jar(tipped: bool):
    """Leckerli-Glas auf dem Tresen (Deckel mit Pfote); umgekippt = Leckerli kullern raus."""
    def make():
        c = canvas(72, 64)
        if not tipped:
            c.rect(16, 12, 56, 60, (210, 236, 246, 255), OUT, 1.6, radius=8)
            for (x, y) in ((24, 50), (34, 52), (46, 50), (28, 42), (40, 44), (50, 40), (30, 34), (44, 32)):
                c.ellipse(x, y, 5, 4, BROWN, OUT, 0.8)
            c.rect(14, 4, 58, 14, RED, OUT, 1.4, radius=3)
            c.ellipse(36, 9, 3.4, 3, WHITE, None)
            c.text(36, 24, "LECKERLI", 6.5, RED_DK)
        else:
            c.poly([(6, 34), (46, 20), (58, 52), (18, 62)], (210, 236, 246, 255), OUT, 1.6)
            c.poly([(46, 20), (54, 16), (66, 48), (58, 52)], RED, OUT, 1.4)
            for (x, y) in ((22, 54), (30, 46), (12, 58), (64, 60), (4, 52), (40, 58)):
                c.ellipse(x, y, 5, 4, BROWN, OUT, 0.8)
            c.text(30, 8, "KLIRR!", 11, RED, stroke=1.2, stroke_fill=WHITE)
        return c.result()
    return make


def spr_treat():
    """Einzelnes Leckerli (Fischform) auf der Fahrbahn - Turbo-Happen."""
    c = canvas(40, 28)
    c.glow(20, 14, 10, (255, 220, 140, 255), 120)
    c.ellipse(18, 14, 12, 8, BROWN, OUT, 1.4)
    c.poly([(28, 14), (37, 7), (37, 21)], BROWN, OUT, 1.2)
    c.ellipse(12, 12, 1.6, 1.6, COAL, None)
    c.ellipse(16, 10, 4, 2, (196, 140, 92, 255), None)
    return c.result()


def spr_parrot():
    """Papagei (Patient des Tages): bunt, frech, mit Flugpose."""
    c = canvas(72, 64)
    c.poly([(20, 30), (2, 14), (10, 40)], BLUE, OUT, 1.2)                # Fluegel hinten
    c.ellipse(34, 34, 16, 13, RED, OUT, 1.6)
    c.poly([(46, 30), (68, 10), (58, 40)], GREEN, OUT, 1.2)              # Fluegel vorn
    c.poly([(22, 40), (6, 58), (18, 58), (28, 44)], YELLOW, OUT, 1.2)    # Schwanz
    c.ellipse(46, 22, 10, 9, RED, OUT, 1.4)
    c.ellipse(50, 20, 4, 4, WHITE, OUT, 0.8)
    c.ellipse(51, 20, 1.8, 1.8, COAL, None)
    c.poly([(54, 22), (64, 26), (54, 30)], (60, 60, 70, 255), OUT, 1.0)  # Schnabel
    return c.result()


def spr_hamster():
    """Hamster in der Laufkugel (rollt quer durch den Flur)."""
    c = canvas(64, 64)
    c.ellipse(32, 60, 22, 3, (0, 0, 0, 50), None)
    c.ellipse(32, 32, 28, 28, (200, 236, 250, 255), (120, 170, 200, 255), 2.0)
    c.ellipse(32, 38, 15, 12, (230, 170, 100, 255), OUT, 1.4)
    c.ellipse(32, 42, 9, 6, (250, 230, 200, 255), None)
    for side in (-1, 1):
        c.ellipse(32 + side * 10, 28, 4, 4, (230, 170, 100, 255), OUT, 1.0)
        c.ellipse(32 + side * 5, 36, 1.8, 1.8, COAL, None)
    c.ellipse(32, 40, 1.6, 1.2, PINK, None)
    c.ellipse(22, 16, 7, 4, (255, 255, 255, 255), None)                    # Glanz
    for a in (30, 150, 270):
        r = math.radians(a)
        c.line([(32 + math.cos(r) * 27, 32 + math.sin(r) * 27), (32 + math.cos(r) * 20, 32 + math.sin(r) * 20)],
               (120, 170, 200, 255), 1.2)
    return c.result()


def spr_turtle():
    """Schildkroete (Patient des Tages): hat Vorfahrt."""
    c = canvas(88, 56)
    c.ellipse(44, 52, 34, 4, (0, 0, 0, 50), None)
    for x in (22, 64):
        c.ellipse(x, 46, 7, 6, (120, 170, 90, 255), OUT, 1.2)
    c.ellipse(76, 34, 10, 8, (120, 170, 90, 255), OUT, 1.4)                # Kopf
    c.ellipse(79, 31, 2, 2, COAL, None)
    c.line([(78, 37), (84, 36)], COAL, 1.0)
    c.pieslice(42, 42, 32, 30, 180, 360, (110, 140, 70, 255), OUT, 1.8)    # Panzer
    for (x, y) in ((30, 30), (44, 24), (58, 30), (44, 36)):
        c.ellipse(x, y, 7, 5, (150, 180, 90, 255), None)
    c.rect(8, 40, 76, 46, (150, 180, 90, 255), OUT, 1.2, radius=3)
    c.text(44, 8, "VORFAHRT", 8, RED, stroke=1.0, stroke_fill=WHITE)
    return c.result()



def spr_scale():
    """Digitale Waagen-Anzeige am Behandlungstisch."""
    c = canvas(96, 52)
    c.rect(4, 4, 92, 48, STEEL, OUT, 1.8, radius=6)
    c.rect(12, 10, 84, 34, (30, 50, 40, 255), OUT, 1.2, radius=3)
    c.text(48, 22, "?,? kg", 13, (120, 250, 160, 255))
    c.text(48, 42, "WAAGE", 7, COAL)
    return c.result()




def spr_sign(text, col, w=156):
    def make():
        c = canvas(w, 48)
        c.rect(4, 4, w - 4, 44, col, OUT, 1.8, radius=6)
        c.rect(8, 8, w - 8, 40, None, (255, 255, 255, 140), 1.0, radius=5)
        c.text(w / 2, 24, text, 12 if len(text) < 14 else 10, WHITE, stroke=1.2, stroke_fill=OUT)
        return c.result()
    return make


def spr_wet():
    """Gelbes Klappschild 'VORSICHT NASS!'."""
    c = canvas(64, 88)
    c.poly([(4, 86), (22, 6), (42, 6), (60, 86)], YELLOW, OUT, 1.8)
    c.poly([(28, 30), (32, 22), (37, 30), (34, 44), (30, 44)], COAL, None)    # Ausrutsch-Maennchen
    c.ellipse(33, 18, 3, 3, COAL, None)
    c.text(32, 60, "VORSICHT", 7.5, COAL)
    c.text(32, 73, "NASS!", 10, RED)
    return c.result()


def spr_bucket():
    c = canvas(64, 96)
    c.line([(40, 4), (34, 70)], WOOD, 3)                                      # Mopp-Stiel
    c.rect(10, 60, 54, 92, (60, 140, 220, 255), OUT, 1.6, radius=4)
    c.rect(10, 60, 54, 68, (140, 200, 250, 255), None)
    c.ellipse(34, 62, 12, 5, (230, 230, 220, 255), OUT, 1.0)                  # Mopp
    return c.result()



def spr_plant():
    c = canvas(64, 112)
    c.rect(18, 80, 46, 110, (210, 110, 70, 255), OUT, 1.6)
    for (a, ln) in ((-60, 50), (-30, 62), (-5, 70), (25, 60), (55, 48), (-80, 36), (80, 36)):
        r = math.radians(a - 90)
        x1, y1 = 32 + math.cos(r) * ln, 82 + math.sin(r) * ln
        c.line([(32, 82), (x1, y1)], GREEN, 6)
        c.line([(32, 82), (x1, y1)], (140, 210, 120, 255), 1.4)
    return c.result()


def spr_dobby_patient():
    """Seltene Ueberraschung: Dobby wartet mit Pflaster auf seine Inspektion."""
    c = canvas(88, 72)
    for side in (-1, 1):
        cx = 44 + side * 28
        c.poly([(cx, 30), (cx + side * 16, 22), (cx, 40)], (226, 176, 150, 255), OUT, 1.2)
    c.ellipse(44, 46, 30, 16, (186, 194, 206, 255), OUT, 1.6)
    c.ellipse(44, 40, 30, 14, (236, 240, 246, 255), OUT, 1.6)
    for side in (-1, 1):
        c.ellipse(44 + side * 9, 34, 7, 7, WHITE, OUT, 1.2)
        c.ellipse(44 + side * 9, 36, 3.5, 3.5, COAL, None)
    c.poly([(54, 22), (70, 30), (66, 36), (50, 28)], (250, 220, 180, 255), OUT, 1.0)   # Pflaster
    c.line([(58, 26), (62, 32)], (200, 160, 120, 255), 0.8)
    c.text(44, 66, "INSPEKTION", 7.5, COAL)
    return c.result()



# ---------------------------------------------------------------------------
# Dr. Pfote, ihr Riesen-Thermometer und die Bewohner der Katzenstation
# ---------------------------------------------------------------------------
SKIN = (248, 212, 184, 255)
SKIN_DK = (220, 170, 140, 255)
HAIR = (128, 76, 42, 255)
HAIR_DK = (90, 50, 26, 255)
SCRUB = (70, 176, 176, 255)
SCRUB_DK = (40, 130, 134, 255)
GLASS_T = (226, 242, 250, 255)


def _paw(c: Canvas, cx, cy, s, col):
    """Kleiner Pfotenabdruck (Ballen und vier Zehen)."""
    c.ellipse(cx, cy + s * 0.3, s * 0.55, s * 0.45, col, None)
    for k, (dx, dy) in enumerate(((-0.55, -0.35), (-0.2, -0.65), (0.2, -0.65), (0.55, -0.35))):
        c.ellipse(cx + dx * s, cy + dy * s, s * 0.2, s * 0.24, col, None)


def _thermometer(c: Canvas, x0, y0, x1, y1, bulb_r):
    """Glas-Thermometer senkrecht von (x0, y0) bis (x1, y1), Kugel unten."""
    cx = (x0 + x1) / 2
    c.rect(x0, y0, x1, y1, GLASS_T, OUT, 1.4, radius=(x1 - x0) / 2)
    c.rect(cx - (x1 - x0) * 0.18, y0 + (y1 - y0) * 0.30, cx + (x1 - x0) * 0.18, y1, RED, None)
    for k in range(7):
        ty = y0 + (y1 - y0) * (0.18 + k * 0.11)
        c.line([(x0 + 1, ty), (x0 + (x1 - x0) * 0.32, ty)], GREY_DK, 0.7)
    c.line([(x1 - (x1 - x0) * 0.25, y0 + 4), (x1 - (x1 - x0) * 0.25, y1 - 6)], WHITE, 1.0)
    c.ellipse(cx, y1 + bulb_r * 0.55, bulb_r, bulb_r, RED, OUT, 1.4)
    c.ellipse(cx - bulb_r * 0.35, y1 + bulb_r * 0.25, bulb_r * 0.28, bulb_r * 0.22, (255, 170, 170, 255), None)


def vet(pose: str):
    """Dr. Pfote, die Tieraerztin: weisser Kittel, Stethoskop, Brille, Dutt.
    pose: wave (winkt am Empfang) / thermo (mit Riesen-Thermometer) / net (rennt mit Kescher)."""
    def make():
        c = canvas(100, 150)
        c.ellipse(50, 146, 30, 4, (0, 0, 0, 60), None)
        # Beine (Kasack-Hose) und Turnschuhe
        if pose == "net":
            c.poly([(40, 108), (50, 110), (36, 140), (26, 138)], SCRUB_DK, OUT, 1.4)
            c.poly([(52, 108), (62, 108), (74, 136), (64, 140)], SCRUB_DK, OUT, 1.4)
            c.ellipse(28, 142, 9, 4.5, WHITE, OUT, 1.2)
            c.ellipse(72, 141, 9, 4.5, WHITE, OUT, 1.2)
            for k in range(3):                                           # Tempo-Striche
                c.line([(4, 70 + k * 12), (16, 70 + k * 12)], GREY, 1.4)
        else:
            c.rect(37, 108, 48, 140, SCRUB_DK, OUT, 1.4)
            c.rect(52, 108, 63, 140, SCRUB_DK, OUT, 1.4)
            c.ellipse(42, 142, 9, 4.5, WHITE, OUT, 1.2)
            c.ellipse(58, 142, 9, 4.5, WHITE, OUT, 1.2)
        # Kittel mit Kasack darunter, Taschen, Namensschild, Pfoten-Anstecker
        c.poly([(30, 52), (70, 52), (77, 118), (23, 118)], WHITE, OUT, 1.8)
        c.poly([(42, 52), (58, 52), (50, 72)], SCRUB, None)
        c.line([(42, 52), (48, 92)], OFFW, 1.2)
        c.line([(58, 52), (52, 92)], OFFW, 1.2)
        c.rect(29, 94, 41, 106, OFFW, OUT, 1.0)
        c.rect(59, 94, 71, 106, OFFW, OUT, 1.0)
        c.line([(64, 94), (64, 88)], BLUE, 1.6)                          # Kuli in der Tasche
        c.rect(31, 62, 45, 69, MINT, OUT, 0.8, radius=1.5)
        c.text(38, 65.6, "DR.PFOTE", 2.6, WHITE)
        _paw(c, 62, 64, 4.2, PINK)
        # Stethoskop um den Hals
        c.line([(43, 53), (39, 64), (46, 76)], GREY_DK, 1.6)
        c.line([(57, 53), (61, 64), (54, 76)], GREY_DK, 1.6)
        c.ellipse(50, 79, 4, 4, STEEL, OUT, 1.0)
        # Arme je nach Pose
        if pose == "wave":
            c.poly([(30, 54), (36, 58), (30, 96), (22, 94)], WHITE, OUT, 1.6)      # linker Arm mit Klemmbrett
            c.rect(12, 82, 30, 106, WOOD, OUT, 1.2, radius=1.5)
            c.rect(15, 86, 27, 104, WHITE, None)
            for k in range(4):
                c.line([(17, 90 + k * 4), (25, 90 + k * 4)], GREY, 0.7)
            c.ellipse(26, 96, 4.5, 4.5, SKIN, OUT, 1.0)
            c.poly([(66, 56), (72, 52), (88, 20), (81, 16)], WHITE, OUT, 1.6)       # rechter Arm winkt
            c.ellipse(86, 13, 6, 6.5, SKIN, OUT, 1.2)
            for k in range(3):
                c.line([(93 + k * 2, 4 + k * 6), (97 + k * 2, 2 + k * 6)], GREY_DK, 1.0)
        elif pose == "thermo":
            c.poly([(30, 54), (36, 58), (32, 96), (24, 94)], WHITE, OUT, 1.6)
            c.ellipse(28, 97, 4.5, 4.5, SKIN, OUT, 1.0)
            _thermometer(c, 77, 6, 91, 88, 9)
            c.poly([(66, 56), (72, 52), (84, 68), (78, 74)], WHITE, OUT, 1.6)
            c.ellipse(83, 72, 5.5, 5.5, SKIN, OUT, 1.2)
            c.text(84, 112, "38,5!", 9, RED_DK, stroke=1.0, stroke_fill=WHITE)
        else:
            # Kescher: Stiel diagonal, Netz oben rechts
            c.line([(22, 112), (80, 20)], WOOD_DK, 3.0)
            c.ellipse(84, 16, 15, 11, (255, 255, 255, 70), OUT, 1.6)
            for k in range(-2, 3):
                c.line([(84 + k * 5, 6), (84 + k * 5, 26)], (200, 200, 210, 255), 0.6)
                c.line([(70, 16 + k * 4), (98, 16 + k * 4)], (200, 200, 210, 255), 0.6)
            c.poly([(30, 54), (36, 58), (48, 84), (42, 90)], WHITE, OUT, 1.6)
            c.ellipse(45, 88, 4.5, 4.5, SKIN, OUT, 1.0)
            c.poly([(66, 56), (72, 52), (64, 70), (58, 66)], WHITE, OUT, 1.6)
            c.ellipse(61, 68, 4.5, 4.5, SKIN, OUT, 1.0)
        # Kopf: Hals, Gesicht, Dutt, Brille
        c.rect(45, 42, 55, 54, SKIN, None)
        c.ellipse(50, 30, 15, 16, SKIN, OUT, 1.6)
        c.ellipse(35.5, 32, 3, 4, SKIN, OUT, 1.0)
        c.ellipse(64.5, 32, 3, 4, SKIN, OUT, 1.0)
        c.pieslice(50, 28, 16, 14, 180, 360, HAIR, OUT, 1.4)
        c.ellipse(50, 10, 8, 7, HAIR, OUT, 1.4)
        c.line([(43, 9), (57, 9)], HAIR_DK, 1.0)
        c.poly([(36, 28), (50, 20), (60, 27), (46, 24)], HAIR_DK, None)
        for side in (-1, 1):
            c.ellipse(50 + side * 6.5, 31, 4.6, 4.2, (240, 248, 252, 255), (60, 60, 80, 255), 1.0)
            c.ellipse(50 + side * 6.5, 31.5, 1.5, 1.8, COAL, None)
            c.ellipse(50 + side * 10, 37.5, 3, 1.8, (250, 170, 170, 255), None)
        c.line([(48, 31), (52, 31)], (60, 60, 80, 255), 0.8)
        if pose == "net":
            c.line([(41, 24), (47, 26)], HAIR_DK, 1.2)
            c.line([(59, 24), (53, 26)], HAIR_DK, 1.2)
            c.ellipse(50, 40, 3.4, 2.8, (150, 40, 50, 255), OUT, 0.8)
        else:
            c.pieslice(50, 37, 5.5, 4, 0, 180, (150, 40, 50, 255), OUT, 0.8)
        return c.result()
    return make


def spr_thermo():
    """Riesen-Thermometer (Runde 2/3 auf dem Behandlungstisch) - pendelt quer ueber die Bahn."""
    c = canvas(32, 120)
    _thermometer(c, 8, 4, 24, 96, 10)
    c.text(16, 26, "C", 7, RED_DK)
    return c.result()


def catface(fur, fur_dk, stripes: bool, tuxedo: bool = False):
    """Katzengesicht, das durch das Gitter der Box schaut (Katzenstation)."""
    def make():
        c = canvas(44, 40)
        for side in (-1, 1):
            c.poly([(22 + side * 6, 10), (22 + side * 17, 2), (22 + side * 16, 18)], fur, OUT, 1.2)
            c.poly([(22 + side * 9, 10), (22 + side * 15, 6), (22 + side * 14, 14)], PINK, None)
        c.ellipse(22, 22, 17, 14, fur, OUT, 1.4)
        if stripes:
            for k in (-1, 0, 1):
                c.line([(22 + k * 5, 9), (22 + k * 4, 15)], fur_dk, 1.4)
        if tuxedo:
            c.ellipse(22, 30, 9, 6, WHITE, None)
        for side in (-1, 1):
            c.ellipse(22 + side * 6.5, 20, 3.6, 4, (190, 230, 120, 255), OUT, 0.8)
            c.ellipse(22 + side * 6.5, 20, 1.0, 3.2, COAL, None)
            c.line([(22 + side * 6, 27), (22 + side * 19, 25)], WHITE, 0.5)
            c.line([(22 + side * 6, 28), (22 + side * 19, 30)], WHITE, 0.5)
        c.poly([(20, 25), (24, 25), (22, 27.5)], PINK, None)
        c.line([(19, 30), (22, 29), (25, 30)], OUT, 0.8)
        for side in (-1, 1):                                             # Pfoetchen am Gitter
            c.ellipse(22 + side * 10, 37, 5, 3.4, fur if not tuxedo else WHITE, OUT, 1.0)
        return c.result()
    return make


def spr_ball():
    """Physio-Ball (gross, blau mit hellen Segmenten)."""
    c = canvas(60, 60)
    c.ellipse(30, 57, 22, 3, (0, 0, 0, 60), None)
    c.ellipse(30, 30, 27, 27, (80, 150, 230, 255), OUT, 1.8)
    c.pieslice(30, 30, 26, 26, 200, 250, (150, 200, 250, 255), None)
    c.pieslice(30, 30, 26, 26, 20, 70, (50, 110, 200, 255), None)
    c.ellipse(20, 18, 6, 4, (220, 240, 255, 255), None)
    return c.result()


def spr_sign_closed():
    """Absperrschild im Flur: 'GESPERRT - FRISCH GEWISCHT'."""
    c = canvas(132, 64)
    c.rect(4, 4, 128, 60, WHITE, OUT, 1.8, radius=4)
    for k in range(6):
        x = 8 + k * 22
        c.poly([(x, 46), (x + 11, 46), (x + 21, 56), (x + 10, 56)], RED, None)
    c.text(66, 18, "GESPERRT!", 13, RED_DK)
    c.text(66, 34, "FRISCH GEWISCHT", 8, COAL)
    return c.result()


def spr_bowl():
    """Umgekippter Wassernapf mit Wasserlache (Hindernis im Wartezimmer und in der Katzenstation)."""
    c = canvas(64, 32)
    c.ellipse(32, 24, 30, 7, (150, 200, 240, 200), None)
    c.ellipse(26, 22, 14, 4, (200, 230, 250, 220), None)
    c.poly([(30, 22), (40, 6), (58, 10), (54, 26)], BLUE, OUT, 1.4)
    c.ellipse(49, 8, 9, 3.5, BLUE_DK, OUT, 1.2)
    c.text(46, 18, "WAU", 5, WHITE)
    for (x, y) in ((14, 12), (20, 6), (8, 18)):
        c.ellipse(x, y, 2, 2.4, (200, 230, 250, 255), OUT, 0.6)
    return c.result()


def spr_dog_cone():
    """Patient im Wartezimmer: Mops mit Halskrause (Leckschutz-Trichter)."""
    c = canvas(56, 56)
    c.ellipse(28, 52, 18, 3, (0, 0, 0, 60), None)
    c.ellipse(28, 40, 14, 12, TAN, OUT, 1.4)                               # Koerper sitzend
    c.ellipse(20, 50, 5, 3, TAN, OUT, 1.0)
    c.ellipse(36, 50, 5, 3, TAN, OUT, 1.0)
    c.poly([(8, 8), (48, 8), (38, 30), (18, 30)], (250, 250, 252, 200), OUT, 1.4)   # Halskrause
    c.ellipse(28, 24, 11, 10, TAN, OUT, 1.4)                               # Kopf
    c.ellipse(28, 28, 6, 4.5, BROWN_DK, None)                              # Schnauze
    for side in (-1, 1):
        c.ellipse(28 + side * 5, 21, 2.6, 2.8, WHITE, OUT, 0.8)
        c.ellipse(28 + side * 5, 21.6, 1.3, 1.5, COAL, None)
        c.ellipse(28 + side * 10, 18, 3, 4, BROWN_DK, OUT, 0.8)
    c.line([(25, 31), (28, 32.5), (31, 31)], COAL, 0.8)
    return c.result()


def spr_rabbit():
    """Patient im Wartezimmer: Kaninchen mit verbundenem Ohr."""
    c = canvas(44, 60)
    c.ellipse(22, 56, 14, 3, (0, 0, 0, 60), None)
    c.ellipse(22, 44, 13, 12, (236, 236, 240, 255), OUT, 1.4)
    c.ellipse(16, 8, 4, 12, (236, 236, 240, 255), OUT, 1.2)
    c.ellipse(28, 10, 4, 12, (236, 236, 240, 255), OUT, 1.2)
    c.rect(24, 6, 32, 12, WHITE, OUT, 0.8)                                 # Verband am Ohr
    c.line([(25, 9), (31, 9)], RED, 0.8)
    c.ellipse(22, 28, 10, 9, (236, 236, 240, 255), OUT, 1.4)
    for side in (-1, 1):
        c.ellipse(22 + side * 4.5, 27, 2, 2.4, COAL, None)
    c.poly([(20.5, 31), (23.5, 31), (22, 33)], PINK, None)
    c.ellipse(22, 46, 6, 5, (250, 250, 252, 255), None)
    return c.result()


# ---------------------------------------------------------------------------
# Wand-Bilder: deckende Rechtecke fuer r3d.add_quad_sprite (ohne Transparenz)
# ---------------------------------------------------------------------------
def _opaque(im: Image.Image, bg) -> Image.Image:
    """Legt ein RGBA-Bild auf eine deckende Grundfarbe (der Renderer kennt hier kein Alpha)."""
    base = Image.new("RGBA", im.size, tuple(bg[:3]) + (255,))
    return Image.alpha_composite(base, im).convert("RGB")


def wall_door():
    """Haustuer der Praxis (zu): Holztuer mit Milchglas, Praxisschild mit Pfote, Oeffnungszeiten."""
    c = canvas(120, 124)
    c.rect(0, 0, 120, 124, WOOD_DK, None)
    c.rect(6, 6, 114, 124, WOOD, OUT, 1.6)
    c.rect(18, 14, 102, 66, (220, 236, 240, 255), OUT, 1.6, radius=4)     # Milchglas mit Licht
    c.glow(60, 40, 22, (255, 250, 220, 255), 160)
    c.line([(60, 14), (60, 66)], WOOD_DK, 2.0)
    c.rect(26, 74, 94, 92, MINT_DK, OUT, 1.2, radius=3)                     # Praxisschild
    c.text(66, 80.5, "DR. PFOTE", 7.5, WHITE)
    c.text(66, 87.5, "TIERARZTPRAXIS", 4.5, WHITE)
    _paw(c, 33, 83, 4.5, WHITE)
    c.rect(78, 96, 104, 112, WHITE, OUT, 0.8)                              # Oeffnungszeiten
    for k in range(3):
        c.line([(81, 100 + k * 4), (101, 100 + k * 4)], GREY, 0.6)
    c.rect(14, 92, 20, 100, STEEL, OUT, 0.8, radius=1)                      # Tuergriff
    c.line([(14, 96), (26, 96)], STEEL_DK, 2.0)
    return _opaque(c.result(), WOOD_DK)


def door_open():
    """Offene Haustuer (Runde 3): Blick in den Garten - FREIHEIT! (Billboard ueber dem Wandbild)."""
    c = canvas(120, 124)
    c.rect(0, 0, 120, 124, WOOD_DK, None)
    c.rect(6, 6, 114, 124, (140, 206, 250, 255), None)
    c.rect(6, 82, 114, 124, (110, 190, 90, 255), None)
    c.glow(84, 30, 18, (255, 240, 160, 255), 220)
    c.ellipse(84, 30, 11, 11, YELLOW, None)
    for (x, y) in ((24, 90), (46, 100), (96, 96), (70, 110)):
        c.ellipse(x, y, 3, 3, (250, 250, 250, 255), None)
        c.ellipse(x, y, 1.2, 1.2, YELLOW, None)
    c.ellipse(36, 50, 4, 3, PINK, OUT, 0.8)                                # Schmetterling
    c.ellipse(42, 50, 4, 3, PINK, OUT, 0.8)
    c.poly([(6, 6), (26, 14), (26, 124), (6, 124)], WOOD, OUT, 1.4)         # Tuerblatt aufgeklappt
    c.text(68, 64, "FREIHEIT!", 15, WHITE, stroke=1.6, stroke_fill=GREEN_DK)
    return c.result()


def wall_aquarium():
    """Aquarium-Front (Wartezimmer)."""
    c = canvas(176, 96)
    c.rect(0, 0, 176, 96, (70, 80, 90, 255), None)
    c.rect(4, 8, 172, 92, (110, 190, 230, 255), OUT, 1.6)
    c.rect(4, 76, 172, 92, (230, 210, 150, 255), None)
    for x in (16, 30, 120, 150, 162):
        c.line([(x, 88), (x - 5, 56), (x + 3, 40)], GREEN, 2.4)
        c.line([(x + 6, 88), (x + 9, 64)], GREEN_DK, 2.0)
    for (x, y, col) in ((56, 36, ORANGE), (92, 56, YELLOW), (128, 30, RED), (40, 62, BLUE)):
        c.ellipse(x, y, 9, 5.5, col, OUT, 1.0)
        c.poly([(x + 8, y), (x + 15, y - 6), (x + 15, y + 6)], col, OUT, 0.8)
        c.ellipse(x - 4, y - 1, 1.3, 1.3, COAL, None)
    c.ellipse(100, 82, 10, 6, GREY, OUT, 1.0)                               # Taucherhelm-Deko
    for k in range(6):
        c.ellipse(78 + k * 2, 70 - k * 9, 2, 2, WHITE, None)
    c.rect(4, 4, 172, 10, (60, 66, 76, 255), None)
    return _opaque(c.result(), (70, 80, 90))


def wall_poster_teeth():
    c = canvas(88, 112)
    c.rect(0, 0, 88, 112, WHITE, OUT, 1.6)
    c.text(44, 14, "ZAHNPFLEGE", 9, BLUE_DK)
    c.text(44, 26, "FUER KATZEN", 8, BLUE_DK)
    for side in (-1, 1):
        c.poly([(44 + side * 20, 52), (44 + side * 18, 34), (44 + side * 6, 46)], (150, 130, 110, 255), OUT, 1.2)
    c.ellipse(44, 62, 22, 19, WHITE, OUT, 1.4)
    c.pieslice(44, 62, 21, 18, 200, 340, (150, 130, 110, 255), None)
    for side in (-1, 1):
        c.ellipse(44 + side * 8, 60, 3, 3.4, COAL, None)
        c.line([(44 + side * 6, 68), (44 + side * 18, 66)], (150, 150, 150, 255), 0.6)
    c.poly([(41, 65), (47, 65), (44, 68)], PINK, None)
    c.pieslice(44, 70, 7, 6, 0, 180, WHITE, OUT, 1.0)
    c.line([(42, 70), (42, 74)], OUT, 0.6)
    c.line([(46, 70), (46, 74)], OUT, 0.6)
    c.rect(56, 82, 78, 88, BLUE, OUT, 0.8)
    c.text(44, 100, "2x TAEGLICH!", 7, RED)
    return _opaque(c.result(), WHITE)


def wall_poster_fit():
    """Physio-Poster: Dackel auf dem Laufband - 'PFOTEN-FITNESS'."""
    c = canvas(150, 96)
    c.rect(0, 0, 150, 96, (240, 248, 255, 255), OUT, 1.6)
    c.text(75, 13, "PFOTEN-FITNESS!", 11, BLUE_DK)
    c.rect(20, 70, 130, 80, (60, 64, 74, 255), OUT, 1.2, radius=3)          # Laufband
    c.line([(120, 70), (128, 34)], STEEL_DK, 2.4)
    c.rect(118, 30, 138, 40, BLUE, OUT, 1.0, radius=2)
    c.ellipse(70, 56, 30, 10, BROWN, OUT, 1.4)                             # Dackel
    c.ellipse(102, 48, 11, 9, BROWN, OUT, 1.4)
    c.ellipse(96, 50, 4, 7, BROWN_DK, OUT, 1.0)
    c.ellipse(106, 46, 1.8, 1.8, COAL, None)
    c.ellipse(112, 50, 2, 1.6, COAL, None)
    for x in (48, 58, 82, 92):
        c.line([(x, 62), (x + (4 if x % 20 else -4), 70)], BROWN_DK, 2.2)
    c.line([(40, 52), (30, 44)], BROWN, 2.4)
    for k in range(3):
        c.line([(12, 40 + k * 8), (24, 40 + k * 8)], GREY, 1.2)
    c.text(75, 88, "3x PRO WOCHE", 7, RED)
    return _opaque(c.result(), (240, 248, 255))


def wall_poster_wash():
    """Flur-Poster: 'PFOTEN WASCHEN!' mit Seife und Pfotenabdruecken."""
    c = canvas(88, 112)
    c.rect(0, 0, 88, 112, (255, 250, 236, 255), OUT, 1.6)
    c.text(44, 14, "PFOTEN", 11, MINT_DK)
    c.text(44, 28, "WASCHEN!", 11, MINT_DK)
    c.rect(26, 50, 62, 70, PINK, OUT, 1.4, radius=6)
    for (x, y, r) in ((30, 44, 5), (42, 40, 6), (56, 44, 4), (66, 50, 3)):
        c.ellipse(x, y, r, r, (220, 240, 255, 255), OUT, 0.8)
    for k, (x, y) in enumerate(((20, 84), (36, 94), (52, 84), (68, 94))):
        _paw(c, x, y, 5, (150, 130, 110, 255))
    return _opaque(c.result(), (255, 250, 236))


def wall_xray(kind: str):
    """Leuchtkasten mit Roentgenbild (Tunnel): Katze mit Maus, Dobby, Hund mit Socke."""
    def make():
        c = canvas(144, 60)
        c.rect(0, 0, 144, 60, (160, 170, 180, 255), None)
        c.rect(3, 3, 141, 57, XRAY_BG, OUT, 1.2, radius=2)
        if kind == "cat":
            c.ellipse(52, 30, 28, 13, None, XRAY, 1.6)
            for k in range(6):
                x = 34 + k * 7
                c.line([(x, 20), (x + 3, 40)], XRAY_DIM, 1.2)
            c.line([(24, 30), (82, 30)], XRAY, 1.6)
            c.ellipse(18, 22, 10, 9, None, XRAY, 1.6)
            c.poly([(11, 15), (12, 6), (18, 13)], None, XRAY, 1.2)
            c.poly([(21, 13), (25, 5), (27, 14)], None, XRAY, 1.2)
            c.line([(82, 30), (92, 14), (88, 6)], XRAY, 1.4)
            c.ellipse(56, 32, 8, 5, (250, 220, 120, 255), None)
            c.text(118, 24, "MAUS", 8, XRAY)
            c.text(118, 36, "VERSCHLUCKT?", 5.5, XRAY)
        elif kind == "dobby":
            c.ellipse(52, 30, 32, 18, None, XRAY, 1.8)
            for (x, y) in ((36, 24), (52, 22), (68, 24), (44, 36), (60, 36)):
                c.rect(x - 5, y - 3.5, x + 5, y + 3.5, None, XRAY_DIM, 1.0)
            c.line([(26, 30), (78, 30)], XRAY_DIM, 1.0)
            c.ellipse(52, 30, 5, 5, (250, 220, 120, 255), None)
            c.text(118, 24, "DOBBY:", 8, XRAY)
            c.text(118, 36, "ALLES OK", 7, XRAY)
        else:
            c.ellipse(56, 30, 30, 14, None, XRAY, 1.6)
            for k in range(7):
                x = 32 + k * 7
                c.line([(x, 18), (x + 3, 42)], XRAY_DIM, 1.2)
            c.ellipse(16, 26, 10, 10, None, XRAY, 1.6)
            c.poly([(50, 24), (64, 24), (66, 38), (57, 41), (52, 36)], (250, 220, 120, 255), None)
            c.text(118, 24, "WO IST", 7.5, XRAY)
            c.text(118, 36, "DIE SOCKE?", 6.5, XRAY)
        return _opaque(c.result(), (160, 170, 180))
    return make


# Billboards { Dateiname: (Zeichenfunktion, Aufloesungsfaktor) }. Faktor 2 fuer Figuren, die nah an
# der Fahrbahn gross erscheinen (Pruefung: Z11.debugPlan in tracks/track11_tierarzt.lua).
SPRITES = {
    "prop_k11_carrier.png": (carrier(False), 1),
    "prop_k11_carrier_cat.png": (carrier(True, (226, 120, 150, 255), (170, 80, 110, 255)), 1),
    "prop_k11_dog_sleep.png": (dog("sleep"), 1),
    "prop_k11_dog_awake.png": (dog("awake"), 1),
    "prop_k11_dog_bark.png": (dog("bark"), 1),
    "prop_k11_magazines.png": (spr_magazines, 1),
    "prop_k11_jar.png": (jar(False), 1),
    "prop_k11_jar_tipped.png": (jar(True), 1),
    "prop_k11_treat.png": (spr_treat, 1),
    "prop_k11_parrot.png": (spr_parrot, 1),
    "prop_k11_hamster.png": (spr_hamster, 1),
    "prop_k11_turtle.png": (spr_turtle, 1),
    "prop_k11_scale.png": (spr_scale, 2),
    "prop_k11_sign_desk.png": (spr_sign("EMPFANG", MINT_DK), 1),
    "prop_k11_sign_room.png": (spr_sign("ZIMMER 2", BLUE), 1),
    "prop_k11_sign_xray.png": (spr_sign("ROENTGEN", (60, 80, 90, 255)), 1),
    "prop_k11_sign_wait.png": (spr_sign("WARTEZIMMER", MINT_DK, 176), 1),
    "prop_k11_sign_physio.png": (spr_sign("PHYSIO", (60, 130, 210, 255)), 1),
    "prop_k11_sign_pharm.png": (spr_sign("APOTHEKE", (200, 150, 40, 255)), 1),
    "prop_k11_sign_cats.png": (spr_sign("KATZENSTATION", (220, 120, 96, 255), 200), 1),
    "prop_k11_sign_closed.png": (spr_sign_closed, 1),
    "prop_k11_wet.png": (spr_wet, 2),
    "prop_k11_bucket.png": (spr_bucket, 1),
    "prop_k11_plant.png": (spr_plant, 1),
    "prop_k11_dobby_patient.png": (spr_dobby_patient, 1),
    "prop_k11_vet_wave.png": (vet("wave"), 2),
    "prop_k11_vet_thermo.png": (vet("thermo"), 2),
    "prop_k11_vet_net.png": (vet("net"), 3),
    "prop_k11_thermo.png": (spr_thermo, 2),
    "prop_k11_catface_a.png": (catface((160, 160, 170, 255), (110, 110, 120, 255), True), 1),
    "prop_k11_catface_b.png": (catface((240, 150, 70, 255), (200, 110, 40, 255), True), 1),
    "prop_k11_catface_c.png": (catface((50, 50, 58, 255), (30, 30, 36, 255), False, True), 1),
    "prop_k11_ball.png": (spr_ball, 1),
    "prop_k11_bowl.png": (spr_bowl, 2),
    "prop_k11_dog_cone.png": (spr_dog_cone, 1),
    "prop_k11_rabbit.png": (spr_rabbit, 1),
}

DOOR_STRIPS = 4   # offene Haustuer: Anzahl Streifen (siehe build_all)

# Wand-Bilder (deckend) fuer r3d.add_quad_sprite { Dateiname: (Zeichenfunktion, Faktor) }
WALLPICS = {
    "wall_k11_door.png": (wall_door, 2),
    "wall_k11_aquarium.png": (wall_aquarium, 1),
    "wall_k11_poster_teeth.png": (wall_poster_teeth, 1),
    "wall_k11_poster_fit.png": (wall_poster_fit, 1),
    "wall_k11_poster_wash.png": (wall_poster_wash, 1),
    "wall_k11_xray_cat.png": (wall_xray("cat"), 1),
    "wall_k11_xray_dobby.png": (wall_xray("dobby"), 1),
    "wall_k11_xray_dog.png": (wall_xray("dog"), 1),
}


# ---------------------------------------------------------------------------
# 32x32-Texturen
# ---------------------------------------------------------------------------
def tex_floor():
    """Praxis-Linoleum: helles Mint mit Sprenkeln und Fugen."""
    a = tex_noise(201, (206, 228, 220), (6, 6, 6), 0.03, (170, 196, 186))
    a[0, :] = (180, 204, 196)
    a[:, 0] = (180, 204, 196)
    return Image.fromarray(a, "RGB")



def tex_counter():
    a = np.zeros((32, 32, 3), dtype=np.uint8)
    rng = random.Random(203)
    for y in range(32):
        g = 0.9 + 0.1 * math.sin(y * 0.9 + rng.random())
        for x in range(32):
            a[y, x] = (int(200 * g), int(156 * g), int(104 * g))
    return Image.fromarray(a, "RGB")


def tex_steel():
    a = np.zeros((32, 32, 3), dtype=np.uint8)
    rng = np.random.default_rng(204)
    base = 200 + rng.normal(0, 6, (32, 1)).repeat(32, axis=1)
    for i, k in enumerate((0, 6, 14)):
        a[:, :, i] = np.clip(base + k - 6, 0, 255)
    return Image.fromarray(a, "RGB")


def tex_ramp():
    """Gummimatte der Hunderampe (Querrippen, rutschfest)."""
    a = np.zeros((32, 32, 3), dtype=np.uint8)
    for y in range(32):
        v = (60, 66, 76) if (y % 8) < 5 else (40, 44, 52)
        a[y, :] = v
    return Image.fromarray(a, "RGB")


def tex_tunnel():
    a = tex_noise(206, (40, 60, 64), (5, 6, 6))
    a[15:17, :] = (90, 200, 170)
    return Image.fromarray(a, "RGB")


def tex_mat():
    """Fussmatte am Eingang (Startbereich)."""
    a = np.zeros((32, 32, 3), dtype=np.uint8)
    for y in range(32):
        for x in range(32):
            a[y, x] = (110, 84, 60) if ((x // 4 + y // 4) % 2 == 0) else (96, 72, 50)
    return Image.fromarray(a, "RGB")



def tex_parquet():
    """Wartezimmer-Parkett: versetzte Holzdielen mit Maserung."""
    a = np.zeros((32, 32, 3), dtype=np.uint8)
    rng = random.Random(211)
    for row in range(4):
        y0 = row * 8
        off = (row % 2) * 16
        tone = [(214, 172, 120), (204, 160, 108), (222, 182, 130), (198, 154, 104)][row]
        for y in range(y0, y0 + 8):
            for x in range(32):
                g = 6 * math.sin((x + off) * 0.7 + y * 0.3 + rng.random() * 0.4)
                a[y, x] = [int(max(0, min(255, c + g))) for c in tone]
        a[y0, :] = (160, 118, 74)
        a[y0:y0 + 8, (off + 31) % 32] = (160, 118, 74)
    return Image.fromarray(a, "RGB")


def tex_belt():
    """Laufband-Gurt: dunkler Gummi mit hellen Querrillen (Bewegung sichtbar beim Scrollen)."""
    a = tex_noise(212, (52, 56, 64), (4, 4, 4))
    for y in range(0, 32, 8):
        a[y:y + 2, :] = (96, 102, 114)
    a[:, 0] = (30, 32, 38)
    a[:, 31] = (30, 32, 38)
    return Image.fromarray(a, "RGB")


def tex_shelf():
    """Helles Regalholz (Apotheke)."""
    a = np.zeros((32, 32, 3), dtype=np.uint8)
    for y in range(32):
        for x in range(32):
            g = 8 * math.sin(x * 0.35 + 2.0 * math.sin(y * 0.4))
            a[y, x] = (int(236 + g * 0.5), int(214 + g), int(176 + g))
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB")


def tex_tileblue():
    """Hellblaue Fliesen (Hundephysio) mit weissen Fugen."""
    a = tex_noise(213, (200, 222, 240), (4, 4, 4))
    a[0, :] = (240, 246, 250)
    a[16, :] = (240, 246, 250)
    a[:, 0] = (240, 246, 250)
    a[:, 16] = (240, 246, 250)
    return Image.fromarray(a, "RGB")

TEXTURES = {
    "tex_k11_floor.png": tex_floor,
    "tex_k11_counter.png": tex_counter,
    "tex_k11_steel.png": tex_steel,
    "tex_k11_ramp.png": tex_ramp,
    "tex_k11_tunnel.png": tex_tunnel,
    "tex_k11_mat.png": tex_mat,
    "tex_k11_parquet.png": tex_parquet,
    "tex_k11_belt.png": tex_belt,
    "tex_k11_shelf.png": tex_shelf,
    "tex_k11_tileblue.png": tex_tileblue,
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


def _woof(t0_len=0.26, f0=420, f1=180, seed=1):
    """Ein 'Wuff': kurzer Tonstoss mit fallender Tonhoehe, rauer Saegezahn plus Hauchrauschen."""
    rng = np.random.default_rng(seed)
    n = int(t0_len * RATE)
    t = np.arange(n) / RATE
    f = f1 + (f0 - f1) * np.exp(-t * 14)
    ph = 2 * np.pi * np.cumsum(f) / RATE
    saw = (2 * ((ph / (2 * np.pi)) % 1.0) - 1).astype(np.float32)
    body = _lowpass(saw, 0.22) * 1.4
    breath = _lowpass(rng.normal(0, 1, n).astype(np.float32), 0.3) * 0.35
    return (body + breath) * _env(n, 0.01, 0.12)


def snd_bark():
    """Bello bellt zweimal."""
    gap = np.zeros(int(0.09 * RATE), dtype=np.float32)
    return np.concatenate([_woof(seed=1), gap, _woof(0.30, 460, 170, 2)])


def snd_chime():
    """Lautsprecher-Gong (zwei Toene, wie in einer Praxis)."""
    out = []
    for f, ln in ((784, 0.45), (622, 0.75)):
        n = int(ln * RATE)
        t = np.arange(n) / RATE
        y = (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * f * 2 * t) + 0.12 * np.sin(2 * np.pi * f * 3 * t))
        out.append((y * np.exp(-t * 3.2)).astype(np.float32) * _env(n, 0.005, 0.05))
    return np.concatenate(out)


def snd_clatter():
    """Glas faellt um: Klirren und kullernde Leckerli."""
    rng = np.random.default_rng(5)
    n = int(0.9 * RATE)
    t = np.arange(n) / RATE
    y = np.zeros(n, dtype=np.float32)
    # Klirr-Anschlag (metallisch-glasig)
    for f in (2900, 4300, 5600):
        y += (np.sin(2 * np.pi * f * t) * np.exp(-t * 18)).astype(np.float32) * 0.3
    y += (rng.normal(0, 1, n) * np.exp(-t * 30)).astype(np.float32) * 0.5
    # Leckerli kullern: viele kleine Klicks
    for _ in range(26):
        s = int(rng.uniform(0.06, 0.85) * RATE)
        ln = int(0.012 * RATE)
        if s + ln < n:
            tt = np.arange(ln) / RATE
            y[s:s + ln] += (np.sin(2 * np.pi * rng.uniform(1200, 2400) * tt) * np.exp(-tt * 300)).astype(np.float32) * 0.5
    return y


def snd_whoosh():
    """Handtuch-Wusch."""
    rng = np.random.default_rng(7)
    n = int(0.55 * RATE)
    t = np.arange(n) / RATE
    noise = rng.normal(0, 1, n).astype(np.float32)
    lo = _lowpass(noise, 0.04)
    hi = _lowpass(noise, 0.25)
    sweep = np.sin(np.pi * t / t[-1]) ** 2
    return ((lo * 2.0 + (hi - lo) * 0.6) * sweep).astype(np.float32)


SOUNDS = {
    "snd_k11_bark.wav": snd_bark,
    "snd_k11_chime.wav": snd_chime,
    "snd_k11_clatter.wav": snd_clatter,
    "snd_k11_whoosh.wav": snd_whoosh,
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
    for table in (SPRITES, WALLPICS):
        for name, (fn, res) in table.items():
            _RES[0] = res
            im = fn()
            p = spr_dir / name
            im.save(p)
            write_r565(p)
            made.append((name, im))
    # Offene Haustuer in vier waagerechten Streifen (unten = 1): ein Billboard hat nur eine Tiefe an
    # seinem Fusspunkt; bei leicht geneigter Kamera wuerde die Wand dahinter sonst den oberen Teil
    # verdecken. Jeder Streifen bekommt im Spiel seinen eigenen Fusspunkt.
    _RES[0] = 2
    door = door_open()
    sh = door.height // DOOR_STRIPS
    for k in range(DOOR_STRIPS):
        part = door.crop((0, door.height - (k + 1) * sh, door.width, door.height - k * sh))
        name = f"prop_k11_door_open_{k + 1}.png"
        part.save(spr_dir / name)
        write_r565(spr_dir / name)
        made.append((name, part))
    _RES[0] = 1
    for name, fn in TEXTURES.items():
        im = fn()
        im.save(spr_dir / name)
        made.append((name, im.resize((64, 64), Image.NEAREST)))
    for name, fn in SOUNDS.items():
        write_wav(aud_dir / name, fn())
    print(f"track11 assets: {len(SPRITES)} Sprites, {len(WALLPICS)} Wand-Bilder, {len(TEXTURES)} Texturen, "
          f"{len(SOUNDS)} Geraeusche -> {game_dir}")
    if sheet:
        contact_sheet(made, None, sheet)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(GAME_DIR), help="Spielordner (enthaelt sprites/ und audio/)")
    ap.add_argument("--sheet", default=None)
    a = ap.parse_args()
    build_all(Path(a.out), Path(a.sheet) if a.sheet else None)
    return 0


if __name__ == "__main__":
    sys.exit(main())
