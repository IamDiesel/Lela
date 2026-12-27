"""Lola-Kart 3D: Fallschirmformen der Fahrzeugmods in allen Schirm-Motiven.

Die Rundkappe ist das bisherige Bild (glider_<motiv>*.png aus build_glider_sprites.py). Jede andere Form ist ein
kleines Fluegelmodell, bespannt mit dem Muster des Motivs und aus den sieben Blickwinkeln der Karts gezeichnet.
Ausgabe: glider_<motiv>_<form>.png, ein Bogen mit sieben Ansichten zu je 112x56 (Reihenfolge wie VIEWS, vier je Zeile).

    python tools/build_glider_shapes.py [Bildordner]
"""
import math
import sys
from pathlib import Path

import numpy as np

from build_kart_mods import SPR, SS, VIEWS, YAW, Canvas, normals, pack, shade

W, H = 112, 56
LINE = (70, 72, 92)


class View:
    """Raum (x rechts, y vorwaerts, z hoch; 0 = Aufhaengung am Kart) -> Bild."""

    def __init__(self, yaw):
        s, c = math.sin(yaw), math.cos(yaw)
        tilt = math.radians(27 - 13 * abs(s))                    # quer flacher, sonst ragt die nahe Spitze aus dem Bild
        self.right = np.array([c, s, 0.0])
        self.up = np.array([-s * math.sin(tilt), c * math.sin(tilt), math.cos(tilt)])
        self.eye = np.array([s * math.cos(tilt), -c * math.cos(tilt), math.sin(tilt)])
        self.c = Canvas(W, H)

    def surf(self, p, rgb, gloss=0.0, bias=0.0, flat=False):
        n = normals(p)
        n = np.where((n @ self.eye)[..., None] < 0, -n, n)
        col = np.broadcast_to(np.asarray(rgb, np.float32), p.shape)
        col = col if flat else shade(col, n, self.eye, gloss)
        self.c.put(W / 2 + p @ self.right, H - 3 - p @ self.up, (p @ self.eye + bias).astype(np.float32), col)

    def line(self, a, b, r=0.32, rgb=LINE):
        a, b = np.asarray(a, float), np.asarray(b, float)
        t = np.linspace(0, 1, int(np.linalg.norm(b - a) * SS * 1.5) + 2)[:, None, None]
        o = np.linspace(-r, r, int(2 * r * SS) + 2)[None, :, None]
        self.surf(a + (b - a) * t + o * self.right, rgb)

    def ball(self, c, r, rgb, gloss=0.3):
        a = np.linspace(-math.pi / 2, math.pi / 2, int(r * SS * 5) + 6)[:, None]
        b = np.linspace(0, 2 * math.pi, int(r * SS * 9) + 8)[None, :]
        p = np.stack([np.cos(a) * np.cos(b), np.cos(a) * np.sin(b), np.broadcast_to(np.sin(a), (a.shape[0], b.shape[1]))], -1)
        self.surf(np.asarray(c, float) + r * p, rgb, gloss)


# ===== Formen: halbe Spannweite (entlang des Bogens), Bogen (rad), Tiefe und Pfeilung je Stelle u, Dicke, Kammern =====

SHAPES = {
    "flaeche": dict(span=50, arc=0.62, chord=lambda u: 31 + 0 * u, sweep=lambda u: 0 * u, thick=5.5, cells=9, z=30),
    "gleit": dict(span=60, arc=1.02, chord=lambda u: 21 * np.sqrt(1 - 0.86 * u * u), sweep=lambda u: 5 * u * u, thick=3.2, cells=15, z=41),
    "speed": dict(span=35, arc=0.80, chord=lambda u: 25 * (1 - 0.62 * abs(u) ** 1.5), sweep=lambda u: 13 * abs(u) ** 1.4, thick=3.0, cells=9, z=36),
    "delta": dict(span=53, arc=0.0, chord=lambda u: 45 - 37 * abs(u), sweep=lambda u: 33 * abs(u), thick=1.6, cells=8, z=20),
    "akro": dict(span=52, arc=1.42, chord=lambda u: 25 * np.sqrt(1 - 0.62 * u * u), sweep=lambda u: 3 * u * u, thick=3.4, cells=11, z=41),
}


def wing(kind, u, v, lift=0.0):
    """Punkt auf dem Fluegel; u: links -1 bis rechts 1, v: Vorderkante 0 bis Hinterkante 1, lift: senkrecht zur Haut."""
    s = SHAPES[kind]
    y = s["chord"](0 * u) / 2 - s["sweep"](u) - v * s["chord"](u)
    if s["arc"]:
        a, r = u * s["arc"], s["span"] / s["arc"]
        return np.stack([(r + lift) * np.sin(a), y, (r + lift) * np.cos(a) - r + s["z"]], -1)
    return np.stack([u * s["span"], y, s["z"] + 9 * abs(u) + lift + 5 * (1 - v)], -1)


# ===== Motive =====

GOLD, INK = (250, 204, 52), (72, 40, 52)


def star(x, y, cx, cy, r):
    a, d = np.arctan2(x - cx, -(y - cy)), np.hypot(x - cx, y - cy)
    k = abs(((a / (2 * math.pi) * 5) % 1) - 0.5) * 2
    return d < r * (0.45 + 0.55 * k ** 1.3)


def cloth(motif, kind, u, v):
    """Farbe der Bespannung an (u, v)."""
    s = SHAPES[kind]
    n = s["cells"]
    f = (u + 1) / 2 * n
    cell, inc = np.clip(np.floor(f), 0, n - 1), f % 1
    x, y = u * s["span"], (v - 0.5) * s["chord"](u)              # Stelle in Bildpunkten, fuer Aufdrucke
    scallop = 0.62 + 0.13 * abs(2 * inc - 1) ** 2                # Bogenkante je Kammer
    zig = kind == "akro" and abs(((u * 3.5) % 1) - 0.5) * 0.9 + 0.28    # der Akro-Schirm traegt Zacken
    trim = v > (zig if kind == "akro" else scallop)
    if kind == "speed":                                          # der Speedflyer bunte Spitzen
        trim = abs(u) > 0.56 + 0.18 * v
    if kind == "delta":                                          # der Drachen einen Streifen quer durchs Segel
        trim = (v > 0.42) & (v < 0.42 + 0.34)
    c = np.zeros(u.shape + (3,), np.float32)

    def put(mask, rgb):
        c[np.broadcast_to(mask, u.shape)] = rgb

    rib = (inc < 0.07) | (inc > 0.93)
    if motif == "cat":
        put(True, (252, 116, 172)); put(rib, (206, 64, 128)); put(trim, (62, 224, 232)); put(trim & rib, (30, 168, 190))
        put(v < 0.07, (255, 190, 216))
    elif motif == "cloud":
        put(True, (252, 253, 255)); put(rib, (206, 224, 246)); put(trim, (110, 206, 250)); put(trim & rib, (76, 166, 226))
        for cx, r in ((0, 6.5), (-0.42 * s["span"], 4.4), (0.42 * s["span"], 4.4)):
            put(star(x, y * 1.0 + 2.5, cx, 0, r), (255, 208, 44))
    elif motif == "xmas":
        put(cell % 2 == 0, (214, 36, 50)); put(cell % 2 == 1, (24, 136, 70))
        put(rib, GOLD); put(trim & ~rib, (252, 246, 236)) if kind in ("akro", "speed", "delta") else put(v > 0.90, (252, 246, 236))
        put(v < 0.08, GOLD)
    elif motif == "pizza":
        put(True, (236, 190, 126)); put(rib, (170, 114, 58))
        put(trim, (255, 206, 66)); put(trim & (abs(v - (zig if kind == "akro" else scallop)) < 0.05), (200, 72, 40))
        for i in range(n):                                       # Salami auf dem Kaese
            for q in range(2):
                pu, pv = (i + 0.3 + 0.4 * q) / n * 2 - 1, (0.86, 0.76)[(i + q) % 2]
                if kind == "delta":
                    pv = (0.52, 0.67)[(i + q) % 2]
                if kind == "speed":
                    pv = (0.3, 0.68)[(i + q) % 2]
                on = np.hypot((u - pu) * s["span"], (v - pv) * s["chord"](u)) < 1.9
                put(on & trim, (206, 46, 36))
        d = np.hypot(x, y)
        put(d < 7.2, (110, 62, 24)); put(d < 6.3, (252, 248, 234))
        put((d < 5.4) & (x < -1.7), (36, 156, 72)); put((d < 5.4) & (x > 1.7), (224, 48, 42))
    else:                                                        # goldene Schwingen: Federreihen
        row = np.clip(np.floor(v * 3), 0, 2)
        for i, rgb in enumerate(((255, 232, 104), (252, 204, 50), (232, 162, 26))):
            put(row == i, rgb)
        g, edge = ((u + 1) / 2 * (n // 2 * 2) + 0.5 * (row % 2)) % 1, (v * 3) % 1
        tip = 0.92 - 0.42 * abs(2 * g - 1) ** 2.5                # runde Federspitzen, darunter Schatten
        put(edge > tip, (150, 88, 14)); put((g < 0.05) | (g > 0.95), (190, 122, 20))
        if kind in ("akro", "speed"):
            put(trim & (edge < tip) & (g > 0.05) & (g < 0.95), (255, 246, 190))
        put(abs(x) / 5.6 + abs(y) / 9 < 1, (128, 78, 14)); put(abs(x) / 4.2 + abs(y) / 7 < 1, (64, 220, 252))
        put((abs(x + 1) / 2 + abs(y + 1.4) / 3 < 1), (210, 250, 255))
    return c


def extras(view, motif, kind):
    """Was das Motiv oben drauf traegt: Ohren, Wolkenbausche, Schleife und Lichter."""
    s = SHAPES[kind]
    at = lambda u, v, lift=0.0: wing(kind, np.asarray(float(u)), np.asarray(float(v)), lift)
    if motif == "cat":
        for sg in (-1, 1):
            u = sg * (0.42 if kind != "delta" else 0.30)
            foot, out = at(u, 0.12, s["thick"] * 0.6), sg * 2.0
            for w, h, rgb, b in ((6.0, 12.5, (250, 112, 168), 0), (3.3, 7.8, (62, 224, 232), 0.8)):
                t, q = np.meshgrid(np.linspace(0, 1, 70), np.linspace(-1, 1, 70), indexing="ij")
                for y in (-1.3, 1.3):
                    p = np.stack([foot[0] + q * w * (1 - t) + out * t, foot[1] + y * (1 - t) * (1 + b), foot[2] + h * t - 0.6 + b * 0.8], -1)
                    view.surf(p, rgb, flat=True)
    elif motif == "cloud":
        n = 9 if kind != "speed" else 7
        for i in range(n):
            u = -0.94 + 1.88 * i / (n - 1)
            view.ball(at(u, 0.05, 0.5), (3.9, 5.0)[i % 2] * (1 - 0.25 * abs(u)), (255, 255, 255), 0)
    elif motif == "xmas":
        top = at(0, 0.10, s["thick"] * 0.6 + 2.5)
        for sg in (-1, 1):
            t, q = np.meshgrid(np.linspace(0, 1, 50), np.linspace(-1, 1, 50), indexing="ij")
            for y in (-1.0, 1.0):
                view.surf(np.stack([top[0] + sg * 9 * t, top[1] + y + 0 * t, top[2] + q * (1.2 + 4.2 * t) + 1.5 * t], -1), (252, 200, 44), flat=True)
        view.ball(top, 2.7, (226, 36, 50))
        for i in range(9):
            u = -0.92 + 1.84 * i / 8
            view.ball(at(u, 1.0, -1.4), 1.7, ((255, 226, 72), (255, 250, 214), (90, 232, 255), (255, 116, 150))[i % 4])


def rigging(view, kind):
    s = SHAPES[kind]
    at = lambda u, v: wing(kind, np.asarray(float(u)), np.asarray(float(v)), -0.4)
    if kind == "delta":                                          # Kielrohr, Querrohr und Trapez aus Alu
        alu = (196, 204, 216)
        nose, end = at(0, 0.0), at(0, 1.0)
        view.line(nose - (0, 0, 1), end - (0, 0, 1), 0.7, alu)
        view.line(at(-0.62, 0.35) - (0, 0, 1), at(0.62, 0.35) - (0, 0, 1), 0.6, alu)
        hang = at(0, 0.5) - (0, 0, 1)
        for sg in (-1, 1):
            view.line(hang, (sg * 11, 0, 1), 0.75, alu)
            view.line((sg * 11, 0, 1), at(sg * 0.62, 0.35), 0.28)
        view.line((-11, 0, 1), (11, 0, 1), 0.75, alu)
        return
    for sg in (-1, 1):
        for u in (0.2, 0.58, 0.95):
            view.line(at(sg * u, 0.4), (sg * 5.5, 0, 0), 0.2)


def draw(motif, kind, yaw):
    view, s = View(yaw), SHAPES[kind]
    rigging(view, kind)
    m = int(max(s["chord"](np.array(0.0)), 8) * SS * 1.7)
    v = np.linspace(0, 1, m)[None, :]
    u = np.linspace(-1, 1, int(2 * s["span"] * SS * 1.6))[:, None]
    u, v = np.broadcast_arrays(u, v)
    puff = 0.62 + 0.38 * np.sqrt(np.clip(1 - (2 * ((u + 1) / 2 * s["cells"] % 1) - 1) ** 2, 0, 1))      # pralle Kammern
    thick = s["thick"] * np.clip(np.sqrt(v / 0.16), 0, 1) * (1 - v) ** 0.55 * (puff if s["arc"] else 1)
    skin = cloth(motif, kind, u, v)
    view.surf(wing(kind, u, v, thick), skin, 0.10)
    view.surf(wing(kind, u, v, -0.25 * thick), skin * 0.62)        # Unterseite im Schatten
    if s["arc"]:                                                   # dunkle Lufteinlaesse vorn
        t = np.linspace(-0.25, 0.75, int(s["thick"] * SS * 2))[None, :]
        q = np.linspace(-0.97, 0.97, u.shape[0])[:, None]
        q, t = np.broadcast_arrays(q, t)
        open_ = abs(2 * ((q + 1) / 2 * s["cells"] % 1) - 1) < 0.72
        view.surf(wing(kind, q, 0.03 + 0 * q, t * s["thick"] * 0.75), np.where(open_[..., None], (48, 34, 56), (236, 226, 232)))
    extras(view, motif, kind)
    return view.c.image(0.75, W, H)


def build(job):
    motif, kind = job
    pack([draw(motif, kind, math.radians(YAW[v])) for v in VIEWS], f"glider_{motif}_{kind}")


if __name__ == "__main__":
    from concurrent.futures import ProcessPoolExecutor
    jobs = [(m, k) for m in ("cat", "cloud", "xmas", "pizza", "gold") for k in SHAPES]
    with ProcessPoolExecutor() as pool:
        list(pool.map(build, jobs))
    print("Schirmformen:", len(jobs), "Boegen nach", SPR)
