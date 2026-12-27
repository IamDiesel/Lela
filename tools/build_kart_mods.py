#!/usr/bin/env python3
"""Sichtbare Fahrzeugmods fuer Lola Kart: Raeder, Motoren und Heckteile auf jedem Kart in jeder Ansicht.

Aufruf:  python tools/build_kart_mods.py [Bildordner] [Karts]     (nach Aenderungen an body_*.png oder Teilen)
         Danach immer tools/build_kart_mids.py: ergaenzt in den Boegen die beiden Zwischenansichten.
Ziel:    sprites/mod_<kart>_<rad|heck|motor>_<art>.png    Bogen: je Ansicht (VIEWS) eine Auflage in Kartgroesse (112 x 96)
         sprites/mod_<kart>_rad_<art>_spin.png           Bogen: zweites Radbild (drehende Raeder) der SPIN_VIEWS
Das Spiel legt die Auflagen vor dem Lackieren auf die Kartbilder (render/kart_mods.lua). Rote Flaechen nehmen deshalb
die Lackfarbe an, alles andere behaelt seine Farbe.

So geht es: Jede Ansicht hat Kaesten um die Raeder (WHEELS, abgelesen aus den Bildern). Die Mitten der Kaesten sagen,
wie Breite und Laenge des Karts in dieser Ansicht liegen. Damit laesst sich jede Form aus Kartmassen
(x rechts, y nach vorn ab Hinterachse, z hoch ab Achshoehe, in Bildpunkten) passend auf das Bild zeichnen.
"""
import math
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

SPR = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent / "sd_games_examples" / "lola_kart" / "sprites"
W, H, SS = 112, 96, 6
VIEWS = ("", "_soft", "_turn", "_drift", "_side", "_front_turn", "_front")
YAW = {"": 0, "_soft": 24, "_turn": 50, "_drift": 62, "_side": 90, "_front_turn": 132, "_front": 180}
SPIN_VIEWS = VIEWS[:5]
INK = (34, 26, 40)

# Raeder je Kart und Ansicht: (links, oben, rechts, unten). Reihenfolge: hinten links, hinten rechts, vorn links, vorn
# rechts; None = verdeckt. Ein "f" dahinter: Rad liegt teils hinter der Karosserie und bleibt in der alten Radflaeche.
f = "f"
WHEELS = {
    "classic": {"": ((14, 63, 32, 89), (80, 63, 98, 89), (25, 41, 36, 56, f), (76, 41, 87, 56, f)),
                "_soft": ((11, 60, 29, 83, f), (70, 64, 89, 89), (40, 40, 53, 56, f), (90, 42, 102, 61, f)),
                "_turn": ((8, 59, 26, 81, f), (50, 63, 75, 89), None, (86, 59, 104, 77)),
                "_drift": ((1, 53, 18, 74, f), (33, 63, 60, 89), None, (81, 57, 101, 77)),
                "_side": (None, (11, 64, 35, 89), None, (72, 66, 93, 89)),
                "_front_turn": (None, (6, 48, 25, 72), (86, 53, 104, 71, f), (41, 64, 60, 89)),
                "_front": ((74, 39, 88, 58, f), (24, 39, 38, 58, f), (78, 63, 94, 87), (18, 63, 34, 87))},
    "zoomie": {"": ((14, 62, 30, 88, f), (82, 62, 98, 88, f), (24, 41, 34, 58, f), (78, 41, 88, 58, f)),
               "_soft": ((11, 61, 27, 84, f), (69, 65, 89, 89), None, (90, 44, 102, 63)),
               "_turn": ((8, 60, 24, 82, f), (50, 65, 74, 89), None, (86, 58, 102, 77)),
               "_drift": ((1, 55, 14, 76, f), (36, 64, 62, 89), None, (84, 58, 101, 77)),
               "_side": (None, (14, 67, 37, 89), None, (71, 67, 94, 89)),
               "_front_turn": (None, (8, 50, 24, 73), None, (41, 65, 58, 89)),
               "_front": ((76, 41, 87, 58, f), (25, 41, 36, 58, f), (80, 63, 94, 86, f), (19, 63, 34, 86, f))},
    "karton": {"": ((14, 65, 31, 89), (81, 65, 98, 89), (23, 44, 34, 63, f), (78, 44, 89, 63, f)),
               "_soft": ((11, 61, 27, 84, f), (72, 66, 89, 89), None, (88, 45, 102, 65)),
               "_turn": ((8, 60, 24, 82, f), (53, 65, 75, 89), None, (84, 60, 104, 78)),
               "_drift": ((1, 55, 16, 75, f), (39, 64, 65, 89), None, (82, 57, 107, 79)),
               "_side": (None, (14, 67, 36, 89), None, (71, 67, 94, 89)),
               "_front_turn": (None, (6, 52, 25, 74), (88, 54, 106, 75, f), (41, 66, 60, 89)),
               "_front": ((78, 41, 90, 60, f), (22, 41, 34, 60, f), (81, 65, 98, 89), (15, 65, 31, 89))},
    "buggy": {"": ((15, 61, 33, 89), (80, 61, 96, 89), (23, 42, 36, 60, f), (76, 42, 88, 60, f)),
              "_soft": ((11, 59, 30, 84, f), (69, 63, 88, 89), None, (88, 42, 102, 63)),
              "_turn": ((8, 57, 27, 81, f), (50, 61, 75, 89), None, (84, 55, 104, 76)),
              "_drift": ((1, 50, 20, 76, f), (33, 61, 66, 89), None, (81, 54, 108, 77)),
              "_side": (None, (10, 60, 39, 89), None, (74, 60, 102, 89)),
              "_front_turn": (None, (8, 50, 28, 75), (86, 54, 105, 79, f), (41, 62, 63, 89)),
              "_front": ((78, 40, 90, 60, f), (23, 40, 34, 60, f), (79, 60, 96, 89), (17, 60, 34, 89))},
    "gokart": {"": ((13, 63, 30, 89), (81, 63, 99, 89), (24, 43, 37, 56, f), (75, 43, 88, 56, f)),
               "_soft": ((8, 54, 28, 76), (62, 63, 84, 89), None, (90, 46, 104, 64)),
               "_turn": ((6, 50, 27, 74), (52, 62, 76, 89), None, (87, 47, 104, 65)),
               "_drift": ((1, 46, 22, 70), (40, 62, 68, 89), None, (87, 47, 107, 68)),
               "_side": (None, (8, 65, 31, 89), None, (72, 68, 94, 89)),
               "_front_turn": (None, (5, 47, 22, 69), (85, 52, 103, 71, f), (42, 66, 62, 89)),
               "_front": ((77, 35, 90, 50, f), (22, 35, 35, 50, f), (78, 61, 93, 82, f), (19, 61, 34, 82, f))},
    "cart": {"": ((13, 64, 31, 89), (81, 64, 99, 89), (24, 52, 36, 66, f), (76, 52, 88, 66, f)),
             "_soft": ((10, 54, 30, 78, f), (62, 63, 86, 89), None, (90, 53, 104, 71)),
             "_turn": ((11, 52, 30, 76, f), (55, 62, 80, 89), None, (88, 53, 106, 71)),
             "_drift": ((6, 48, 26, 71, f), (43, 62, 70, 89), None, (84, 54, 104, 74)),
             "_side": (None, (17, 65, 40, 89), None, (74, 67, 95, 88)),
             "_front_turn": (None, (10, 53, 29, 74), (85, 57, 100, 74, f), (43, 67, 60, 89)),
             "_front": ((76, 44, 88, 60, f), (25, 44, 37, 60, f), (76, 63, 90, 82, f), (22, 63, 36, 82, f))},
    "sauger": {"": ((13, 63, 30, 88), (82, 63, 99, 88), None, None),
               "_soft": ((8, 50, 24, 74, f), (56, 64, 76, 89), None, (89, 54, 101, 71)),
               "_turn": ((6, 50, 22, 74, f), (54, 64, 74, 89), None, (88, 53, 101, 71)),
               "_drift": (None, (39, 64, 64, 89), None, (80, 55, 98, 75)),
               "_side": (None, (14, 66, 37, 89), None, (66, 67, 89, 89)),
               "_front_turn": (None, (8, 48, 24, 66, f), None, (35, 62, 53, 81)),
               "_front": (None, None, (81, 58, 94, 80, f), (17, 58, 30, 80, f))},
    "rocket": {"": ((16, 65, 33, 89), (79, 65, 96, 89), (21, 37, 37, 57, f), (75, 37, 91, 57, f)),
               "_soft": ((8, 48, 26, 73, f), (54, 62, 77, 89), None, (87, 43, 104, 64)),
               "_turn": ((7, 47, 26, 73, f), (50, 62, 74, 89), None, (87, 44, 106, 65)),
               "_drift": (None, (42, 62, 67, 89), None, (88, 48, 107, 69)),
               "_side": (None, (15, 63, 38, 89), None, (71, 66, 92, 89)),
               "_front_turn": (None, (15, 50, 34, 70), (80, 54, 98, 73, f), (47, 69, 65, 89)),
               "_front": ((74, 45, 87, 66, f), (24, 45, 38, 66, f), (76, 70, 88, 89), (23, 70, 35, 89))},
    "tub": {"": ((14, 64, 28, 90), (84, 64, 98, 90), (18, 51, 29, 72, f), (83, 51, 94, 72, f)),
            "_soft": ((5, 58, 23, 83), (70, 64, 89, 90), None, (89, 51, 103, 73)),
            "_turn": ((1, 51, 20, 78, f), (54, 64, 78, 90), None, (88, 54, 108, 76)),
            "_drift": ((1, 50, 22, 74, f), (37, 64, 64, 90), None, (85, 58, 108, 81)),
            "_side": (None, (16, 64, 40, 90), None, (73, 66, 95, 89)),
            "_front_turn": (None, (0, 53, 23, 79), (90, 54, 109, 76, f), (43, 66, 63, 90)),
            "_front": ((84, 48, 97, 73, f), (15, 48, 28, 73, f), (81, 66, 92, 89), (20, 66, 31, 89))},
    "boat": {"": ((16, 65, 29, 90), (83, 65, 96, 90), (20, 53, 30, 72, f), (82, 53, 92, 72, f)),
             "_soft": ((7, 58, 23, 84), (70, 64, 88, 90), None, (88, 53, 104, 75)),
             "_turn": ((2, 54, 20, 77, f), (54, 64, 78, 90), None, (85, 54, 105, 76)),
             "_drift": (None, (38, 65, 65, 90), None, (81, 58, 105, 80)),
             "_side": (None, (18, 64, 42, 90), None, (71, 66, 94, 89)),
             "_front_turn": (None, (2, 54, 25, 80), (90, 54, 108, 76, f), (43, 67, 63, 90)),
             "_front": ((83, 49, 96, 75, f), (16, 49, 28, 75, f), (80, 68, 91, 89), (20, 68, 32, 89))},
    # Der Schlitten hat Kufen. Die Kaesten sagen nur, wo Raeder saessen, damit Heck und Motor richtig stehen.
    "sled": {"": ((16, 64, 34, 89), (78, 64, 96, 89), (24, 42, 36, 58), (76, 42, 88, 58)),
             "_soft": ((9, 57, 27, 81), (60, 64, 80, 89), None, (88, 46, 102, 66)),
             "_turn": ((8, 55, 26, 79), (52, 64, 74, 89), None, (86, 48, 102, 68)),
             "_drift": ((3, 52, 20, 75), (42, 64, 66, 89), None, (84, 53, 102, 74)),
             "_side": (None, (14, 65, 38, 89), None, (66, 65, 90, 89)),
             "_front_turn": (None, (9, 54, 29, 75), (80, 54, 98, 76), (41, 64, 61, 88)),
             "_front": ((76, 44, 90, 62), (22, 44, 36, 62), (77, 64, 93, 88), (19, 64, 35, 88))},
}

# Heck: (y, z, halbe Breite) der hinteren Oberkante; Motor: (y, z, halbe Breite) hinter dem Sitz
MOUNT = {
    "classic": ((-9, 21, 27), (2, 16, 25)), "zoomie": ((-9, 21, 27), (2, 18, 25)), "karton": ((-6, 24, 25), (3, 22, 25)),
    "buggy": ((-8, 24, 24), (2, 22, 25)), "gokart": ((-6, 26, 24), (4, 20, 25)), "cart": ((-10, 38, 27), (4, 24, 27)),
    "sauger": ((-6, 28, 27), (4, 26, 27)), "sled": ((-8, 34, 27), (4, 32, 29)), "rocket": ((-2, 32, 22), (6, 30, 22)),
    "tub": ((-8, 34, 27), (4, 30, 29)), "boat": ((-6, 28, 26), (4, 26, 27)),
}


# ===== Zeichnen: Flaechen als dichte Punktwolke mit Tiefenpuffer =====

class Canvas:
    def __init__(self, w=W, h=H):
        self.w, self.h = w * SS, h * SS
        self.rgb = np.zeros((self.h, self.w, 3), np.float32)
        self.z = np.full((self.h, self.w), -1e9, np.float32)

    def put(self, x, y, z, rgb):
        """Punkte in Bildmassen (Gleitkomma), naehere gewinnen."""
        ix, iy = np.floor(x * SS).astype(int).ravel(), np.floor(y * SS).astype(int).ravel()
        z, rgb = z.ravel(), rgb.reshape(-1, 3)
        ok = (ix >= 0) & (iy >= 0) & (ix < self.w) & (iy < self.h)
        ix, iy, z, rgb = ix[ok], iy[ok], z[ok], rgb[ok]
        order = np.argsort(z, kind="stable")
        ix, iy, z, rgb = ix[order], iy[order], z[order], rgb[order]
        keep = z >= self.z[iy, ix]
        ix, iy, z, rgb = ix[keep], iy[keep], z[keep], rgb[keep]
        self.rgb[iy, ix], self.z[iy, ix] = rgb, z

    def image(self, outline=0.85, w=W, h=H):
        """Loecher schliessen, dunkler Rand, verkleinern -> RGBA uint8."""
        a = (self.z > -1e8).astype(np.uint8)
        full = cv2.morphologyEx(a, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8))
        rgb = self.rgb.copy()
        hole = (full == 1) & (a == 0)
        if hole.any():
            blur = cv2.blur(self.rgb * a[..., None], (5, 5)) / np.maximum(cv2.blur(a.astype(np.float32), (5, 5)), 1e-3)[..., None]
            rgb[hole] = blur[hole]
        k = max(1, round(outline * SS))
        big = cv2.dilate(full, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * k + 1, 2 * k + 1)))
        rgb[(big == 1) & (full == 0)] = INK
        am = big.astype(np.float32)
        small = cv2.resize(rgb * am[..., None], (w, h), interpolation=cv2.INTER_AREA)
        sa = cv2.resize(am, (w, h), interpolation=cv2.INTER_AREA)
        out = np.zeros((h, w, 4), np.uint8)
        out[..., :3] = np.clip(small / np.maximum(sa, 1e-3)[..., None], 0, 255)
        out[..., 3] = np.clip(sa * 255, 0, 255)
        out[out[..., 3] < 24] = 0
        return out


def shade(rgb, n, eye, gloss=0.0):
    """Licht von oben links hinter dem Betrachter."""
    side = np.array([eye[1], -eye[0], 0.0])
    l = 0.45 * eye + 0.35 * side + np.array([0, 0, 0.9])
    l /= np.linalg.norm(l)
    d = np.clip(n @ l, 0, 1)
    out = np.asarray(rgb, np.float32) * (0.42 + 0.66 * d)[..., None]
    return np.clip(out + (gloss * 255 * d ** 12)[..., None], 0, 255)


def normals(p):
    u, v = np.gradient(p, axis=0), np.gradient(p, axis=1)
    n = np.cross(u, v)
    return n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)


class Scene:
    """Kartmasse -> Bild einer Ansicht."""

    def __init__(self, kart, view):
        box = WHEELS[kart][view]
        mid = [None if b is None else np.array([(b[0] + b[2]) / 2, (b[1] + b[3]) / 2]) for b in box]
        rear0 = WHEELS[kart][""]
        half = ((rear0[1][0] + rear0[1][2]) - (rear0[0][0] + rear0[0][2])) / 4
        side = WHEELS[kart]["_side"]
        base = ((side[3][0] + side[3][2]) - (side[1][0] + side[1][2])) / 2
        yaw = math.radians(YAW[view])
        rl, rr, fl, fr = mid
        # Breite: aus zwei Raedern einer Achse, sonst aus dem Winkel
        if rl is not None and rr is not None:
            ax = (rr - rl) / (2 * half)
        elif fl is not None and fr is not None:
            ax = (fr - fl) / (2 * half)
        else:
            ax = np.array([math.cos(yaw), 0.24 * math.sin(yaw)])
        if rr is not None and fr is not None:
            ay = (fr - rr) / base
        else:
            ay = np.array([math.sin(yaw), -0.35 * math.cos(yaw)])
        if rl is not None and rr is not None:
            o = (rl + rr) / 2
        elif rr is not None:
            o = rr - ax * half
        else:
            o = (fl + fr) / 2 - ay * base
        near = box[1] if view in SPIN_VIEWS else (box[3])
        self.up = (near[3] - near[1]) / (rear0[1][3] - rear0[1][1])
        if view == "_front":
            self.up *= 0.92
        self.ax, self.ay, self.o = ax, ay, o
        p = math.radians(18)
        self.eye = np.array([math.sin(yaw) * math.cos(p), -math.cos(yaw) * math.cos(p), math.sin(p)])
        self.c = Canvas()

    def surf(self, p, rgb, gloss=0.0, flat=False):
        """p: (n, m, 3) Punkte einer Flaeche."""
        p = np.asarray(p, np.float64)
        n = normals(p)
        n = np.where((n @ self.eye)[..., None] < 0, -n, n)
        col = np.broadcast_to(np.asarray(rgb, np.float32), p.shape)
        col = col.astype(np.float32) if flat else shade(col, n, self.eye, gloss)
        s = self.o + p[..., :1] * self.ax + p[..., 1:2] * self.ay
        self.c.put(s[..., 0], s[..., 1] - p[..., 2] * self.up, (p @ self.eye).astype(np.float32), col)

    def quad(self, a, b, c, d, rgb, **kw):
        a, b, c, d = (np.asarray(q, float) for q in (a, b, c, d))
        n = int(max(np.linalg.norm(b - a), np.linalg.norm(c - d)) * SS * 1.5) + 2
        m = int(max(np.linalg.norm(d - a), np.linalg.norm(c - b)) * SS * 1.5) + 2
        u, v = np.linspace(0, 1, n)[:, None, None], np.linspace(0, 1, m)[None, :, None]
        self.surf((a * (1 - u) + b * u) * (1 - v) + (d * (1 - u) + c * u) * v, rgb, **kw)

    def box(self, x0, x1, y0, y1, z0, z1, rgb, tilt=0.0, **kw):
        """Quader; tilt: hintere Kante um so viel hoeher als die vordere."""
        def p(x, y, z):
            return (x, y, z + tilt * (y1 - y) / max(y1 - y0, 1e-6))
        c = [p(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
        for q in ((0, 1, 3, 2), (4, 5, 7, 6), (0, 1, 5, 4), (2, 3, 7, 6), (0, 2, 6, 4), (1, 3, 7, 5)):
            self.quad(*(c[i] for i in q), rgb, **kw)

    def tube(self, pts, r, rgb, r1=None, open_end=True, **kw):
        """Rohr durch die Punkte; das Ende ist offen (dunkel) oder geschlossen."""
        pts = np.asarray(pts, float)
        r1 = r if r1 is None else r1
        total = sum(np.linalg.norm(b - a) for a, b in zip(pts, pts[1:]))
        done = 0.0
        for a, b in zip(pts, pts[1:]):
            d = b - a
            ln = np.linalg.norm(d)
            d /= ln
            e1 = np.cross(d, [0.31, 0.17, 0.93] if abs(d[2]) < 0.9 else [1.0, 0, 0])
            e1 /= np.linalg.norm(e1)
            e2 = np.cross(d, e1)
            t = np.linspace(-0.3 * r / ln if done else 0, 1, int(ln * SS * 1.5) + 3)[:, None, None]
            th = np.linspace(0, 2 * math.pi, int(r * SS * 9) + 8)[None, :, None]
            rad = r + (r1 - r) * (done + t * ln) / total
            self.surf(a + d * t * ln + rad * (np.cos(th) * e1 + np.sin(th) * e2), rgb, **kw)
            done += ln
        for end, col in ((b, (30, 26, 34) if open_end else rgb), (pts[0], rgb)):
            q = np.linspace(0, 1, int(r1 * SS * 1.5) + 3)[:, None, None]
            if end is b:
                self.surf(end + d * 0.05 + q * r1 * 0.72 * (np.cos(th) * e1 + np.sin(th) * e2), col, flat=open_end)
                self.surf(end + (0.72 + 0.28 * q) * r1 * (np.cos(th) * e1 + np.sin(th) * e2), rgb, **kw)

    def ball(self, c, r, rgb, sc=(1, 1, 1), **kw):
        a = np.linspace(-math.pi / 2, math.pi / 2, int(r * SS * 5) + 6)[:, None]
        b = np.linspace(0, 2 * math.pi, int(r * SS * 9) + 8)[None, :]
        p = np.stack([np.cos(a) * np.cos(b) * sc[0], np.cos(a) * np.sin(b) * sc[1], np.broadcast_to(np.sin(a), (a.shape[0], b.shape[1])) * sc[2]], -1)
        self.surf(np.asarray(c, float) + r * p, rgb, **kw)


# ===== Raeder =====

SILVER, CHROME, RUBBER = (206, 212, 222), (226, 232, 240), (58, 58, 66)
#          Groesse, Breite, Sturz (Grad), Felge (Anteil), Reifenfarbe
WHEEL = {
    "sport":   dict(size=1.05, wide=0.95, camber=7, rim=0.80, tyre=(52, 52, 60)),
    "stollen": dict(size=1.17, wide=1.12, camber=0, rim=0.50, tyre=(86, 74, 62)),
    "drift":   dict(size=1.04, wide=0.92, camber=17, rim=0.72, tyre=(50, 50, 60)),
    "rallye":  dict(size=1.07, wide=1.00, camber=2, rim=0.64, tyre=(66, 62, 64)),
    "slick":   dict(size=1.05, wide=1.30, camber=0, rim=0.60, tyre=(44, 44, 50)),
}


def rim_colour(kind, r, th, phase):
    """Farbe der Radaussenseite, r = 0..1 innerhalb der Felge."""
    th = th + phase
    col = np.empty(r.shape + (3,), np.float32)
    def spokes(n, w):
        return np.abs(((th * n / (2 * math.pi)) % 1) - 0.5) * 2 * math.pi / n * np.maximum(r, 0.05) < w
    if kind == "sport":
        col[:] = (46, 48, 58)
        col[(np.abs((th - 0.9 - phase + math.pi) % (2 * math.pi) - math.pi) < 0.5) & (r > 0.42) & (r < 0.86)] = (244, 206, 50)   # Bremssattel
        col[spokes(5, 0.15)] = CHROME
        col[(r > 0.86) | (r < 0.2)] = CHROME
    elif kind == "stollen":
        col[:] = (238, 214, 160)
        col[spokes(8, 0.10) & (r > 0.45) & (r < 0.8)] = (70, 60, 52)
        col[(r > 0.86)] = (206, 184, 138)
        col[r < 0.24] = (90, 82, 74)
    elif kind == "drift":
        col[:] = (104, 60, 150)
        col[spokes(6, 0.13)] = (252, 120, 232)
        col[(r > 0.84)] = (255, 170, 244)
        col[r < 0.2] = (250, 250, 255)
    elif kind == "rallye":
        col[:] = (92, 96, 106)
        col[spokes(8, 0.12)] = (246, 246, 248)
        col[(r > 0.86) | (r < 0.25)] = (246, 246, 248)
    else:
        col[:] = (40, 40, 48)
        col[spokes(10, 0.07)] = (118, 122, 134)
        col[r > 0.9] = (118, 122, 134)
        col[r < 0.22] = (244, 206, 50)
    return col


def wheel_image(kind, yaw, outer, camber_dir, phase, box):
    """Rad so gross wie sein Kasten, Unterkante auf der Strasse. outer: +1 = Aussenseite rechts (Kartmass x)."""
    s = WHEEL[kind]
    x0, y0, x1, y1 = box[:4]
    hgt = (y1 - y0) * s["size"]
    half = 0.36 * s["wide"]
    p = math.radians(17)
    eye = np.array([math.sin(yaw) * math.cos(p), -math.cos(yaw) * math.cos(p), math.sin(p)])
    right = np.array([math.cos(yaw), math.sin(yaw), 0])
    up = np.cross(right, -eye)
    if up[2] < 0:
        up = -up
    th = np.linspace(0, 2 * math.pi, 520)[None, :]
    parts = []
    # Lauffläche
    u = np.linspace(-1, 1, 90)[:, None]
    r = 1 - 0.10 * np.abs(u) ** 5 + np.zeros_like(th)
    col = np.empty(np.broadcast(u, th).shape + (3,), np.float32)
    col[:] = s["tyre"]
    uu, tt = np.broadcast_to(u, r.shape), np.broadcast_to(th + phase, r.shape)
    if kind == "stollen":
        lug = (((tt * 13 / (2 * math.pi) + (uu > 0) * 0.5 + np.abs(uu) * 0.25) % 1) < 0.55) & (np.abs(uu) > 0.10)
        r = r - np.where(lug, 0, 0.13)
        col[~lug] = (48, 40, 36)
        col[lug & (np.abs(uu) > 0.86)] = (112, 96, 78)
    elif kind == "rallye":
        block = (((tt * 15 / (2 * math.pi) + (np.abs(uu) < 0.4) * 0.5) % 1) < 0.62) & (np.abs(np.abs(uu) - 0.42) > 0.09)
        r = r - np.where(block, 0, 0.07)
        col[~block] = (38, 36, 40)
    elif kind == "slick":
        col[np.abs(np.abs(uu) - 0.86) < 0.09] = (244, 206, 50)
        col[(np.abs(uu) < 0.7) & ((tt * 3 / (2 * math.pi)) % 1 < 0.12)] = (62, 62, 70)
    elif kind == "drift":
        col[np.abs(np.abs(uu) - 0.90) < 0.10] = (252, 120, 232)
        col[(np.abs(uu) < 0.75) & (((tt * 9 / (2 * math.pi) + uu * 0.6) % 1) < 0.22)] = (30, 30, 36)
    else:
        col[np.abs(uu) > 0.88] = CHROME
        col[(np.abs(np.abs(uu) - 0.32) < 0.07)] = (26, 26, 32)
        col[(np.abs(uu) > 0.40) & (np.abs(uu) < 0.86) & (((tt * 16 / (2 * math.pi) + uu) % 1) < 0.25)] = (32, 32, 38)
    parts.append((np.stack([u * half + np.zeros_like(th), r * np.cos(th), r * np.sin(th)], -1), col, 0.10))
    # Seiten
    q = np.linspace(0, 0.93, 110)[:, None]
    for side in (-1, 1):
        dish = np.where(q < s["rim"], 0.10 * (1 - (q / s["rim"]) ** 2), 0)
        rr = np.broadcast_to(q / s["rim"], (110, 520))
        tw = np.broadcast_to(th, rr.shape)
        col = np.empty(rr.shape + (3,), np.float32)
        col[:] = s["tyre"]
        if side == outer:
            m = rr <= 1
            col[m] = rim_colour(kind, rr, tw, phase)[m]
            ring = (q + np.zeros_like(th))
            if kind == "slick":
                col[(ring > 0.74) & (ring < 0.85)] = (244, 206, 50)
            if kind == "rallye":
                col[(ring > 0.74) & (ring < 0.86) & ((((tw + phase) * 6 / (2 * math.pi)) % 1) < 0.5)] = (240, 240, 240)
        else:
            col[rr <= 1] = (40, 38, 46)
        parts.append((np.stack([side * (half - dish) + np.zeros_like(th), q * np.cos(th), q * np.sin(th)], -1), col, 0.25 if side == outer else 0))
    cam = math.radians(s["camber"]) * camber_dir
    ca, sa = math.cos(cam), math.sin(cam)
    scr = []
    for pt, col, gloss in parts:
        x, z = pt[..., 0] * ca - pt[..., 2] * sa, pt[..., 0] * sa + pt[..., 2] * ca
        pt = np.stack([x, pt[..., 1], z], -1)
        n = normals(pt)
        out = pt * [1, 1, 1]
        n = np.where((np.sum(n * out, -1))[..., None] < 0, -n, n)
        vis = (n @ eye) > -0.05
        scr.append((pt @ right, -(pt @ up), pt @ eye, shade(col, n, eye, gloss), vis))
    lo = min(a[0].min() for a in scr), min(a[1].min() for a in scr)
    hi = max(a[0].max() for a in scr), max(a[1].max() for a in scr)
    k = (hgt - 1.6) / (hi[1] - lo[1])
    # Breite an den Kasten angleichen: gezeichnete Raeder sind nicht alle gleich breit
    plain = 2 * abs(math.sin(yaw)) + 2 * 0.36 * abs(math.cos(yaw))
    kx = (x1 - x0 - 1.6) * (0.55 + 0.45 * s["size"]) / plain
    kx = min(max(kx, k * 0.8), k * 1.25)
    cx, foot = (x0 + x1) / 2, y1 - 0.8 + (s["size"] - 1) * 2
    c = Canvas()
    for x, y, z, col, vis in scr:
        c.put((x[vis] - (lo[0] + hi[0]) / 2) * kx + cx, (y[vis] - hi[1]) * k + foot, z[vis].astype(np.float32), col[vis])
    return c.image(0.7)


def over(dst, src):
    a, b = src[..., 3:].astype(np.float32) / 255, dst[..., 3:].astype(np.float32) / 255
    o = a + b * (1 - a)
    dst[..., :3] = np.where(o > 0, (src[..., :3] * a + dst[..., :3] * b * (1 - a)) / np.maximum(o, 1e-3), 0).astype(np.uint8)
    dst[..., 3] = np.clip(o[..., 0] * 255, 0, 255).astype(np.uint8)


def old_tyre(img, box):
    """Pixel im Kasten, die zum alten Rad gehoeren oder frei sind (dorthin darf ein verdecktes Rad malen)."""
    rgb, a = img[..., :3].astype(int), img[..., 3]
    top, low = rgb.max(2), rgb.min(2)
    m = ((a < 90) | ((top < 118) & (top - low < 34))).astype(np.uint8)
    x0, y0, x1, y1 = box[:4]
    area = np.zeros((H, W), np.uint8)
    area[max(0, y0 - 5):y1 + 2, max(0, x0 - 4):x1 + 4] = 1
    m &= area
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8))
    return m.astype(bool)


def wheel_yaw(view, box):
    """Drehung des Rades aus dem Seitenverhaeltnis des Kastens (die Bilder folgen den Sollwinkeln nur grob)."""
    if view in ("", "_front", "_side"):
        return math.radians(YAW[view])
    want, best = (box[2] - box[0]) / (box[3] - box[1]), None
    lo, hi = (12, 80) if view != "_front_turn" else (100, 165)
    for d in range(lo, hi):
        y = math.radians(d)
        e = abs(abs(math.sin(y)) + 0.36 * abs(math.cos(y)) - want) + abs(d - YAW[view]) * 0.002
        if best is None or e < best[0]:
            best = (e, y)
    return best[1]


def wheels(kart, kind, view, phase):
    img = np.array(Image.open(SPR / f"body_{kart}{view}.png").convert("RGBA"))
    out = np.zeros((H, W, 4), np.uint8)
    order = (2, 3, 0, 1) if view in SPIN_VIEWS else (0, 1, 2, 3)
    for i in order:
        box = WHEELS[kart][view][i]
        if box is None:
            continue
        outer = -1 if i in (0, 2) else 1
        yaw = wheel_yaw(view, box)
        # Sturz: oben nach innen
        w = wheel_image(kind, yaw, outer, outer, phase, box)
        if len(box) == 5:
            w[~old_tyre(img, box)] = 0
        over(out, w)
        if kind == "rallye" and i in (0, 1) and view in SPIN_VIEWS and len(box) == 4:
            flap(out, view, box)
    return out


def flap(out, view, box):
    """Schmutzfaenger hinter den Hinterraedern."""
    x0, y0, x1, y1 = box
    c = Image.new("RGBA", (W * 4, H * 4), (0, 0, 0, 0))
    from PIL import ImageDraw
    d = ImageDraw.Draw(c)
    w = (x1 - x0) * (0.70 if view == "" else 0.44 if view == "_soft" else 0.28 if view in ("_turn", "_drift") else 0.14)
    cx = (x0 + x1) / 2 if view == "" else x0 + w * (0.62 if view == "_soft" else 0.30)
    top, bot = y0 + (y1 - y0) * 0.70, y1 + 1
    d.rectangle([(cx - w / 2) * 4, top * 4, (cx + w / 2) * 4, bot * 4], fill=INK + (255,))
    d.rectangle([(cx - w / 2 + 0.8) * 4, (top + 0.8) * 4, (cx + w / 2 - 0.8) * 4, (bot - 0.8) * 4], fill=(250, 208, 52, 255))
    if view in ("", "_soft"):
        d.rectangle([(cx - w / 2 + 0.8) * 4, (bot - 4.2) * 4, (cx + w / 2 - 0.8) * 4, (bot - 2.4) * 4], fill=(250, 250, 250, 255))
    over(out, np.array(c.resize((W, H), Image.BOX)))


# Kufen des Schlittens: nur das Metall wird umgefaerbt. (Grundton, Akzent, Verdickung)
RUNNER = {"sport": ((236, 240, 248), (244, 206, 50), 0), "stollen": ((92, 78, 62), (198, 178, 134), 1),
          "drift": ((112, 66, 158), (252, 120, 232), 0), "rallye": ((246, 246, 248), (250, 208, 52), 0),
          "slick": ((48, 48, 56), (244, 206, 50), 1)}


def runners(kind, view, phase):
    img = np.array(Image.open(SPR / f"body_sled{view}.png").convert("RGBA"))
    rgb = img[..., :3].astype(np.float32)
    top, low = rgb.max(2), rgb.min(2)
    m = (img[..., 3] > 120) & (top - low < 30) & (top > 70)
    m[:{"": 70, "_front": 64, "_front_turn": 54, "_side": 56}.get(view, 38)] = False
    if view in ("_soft", "_turn", "_drift"):
        yy, xx = np.mgrid[0:H, 0:W]
        m &= (yy > 70) | (xx > 84)
    base, accent, thick = RUNNER[kind]
    lum = (top / 200.0)[..., None]
    out = np.zeros((H, W, 4), np.uint8)
    col = np.clip(np.array(base, np.float32) * lum, 0, 255)
    yy, xx = np.mgrid[0:H, 0:W]
    stripe = ((xx + (yy if view not in ("_side",) else 0) + phase * 6) % 12) < (4 if kind != "drift" else 6)
    col[stripe] = np.clip(np.array(accent, np.float32) * lum, 0, 255)[stripe]
    out[m, :3], out[m, 3] = col[m], 255
    if thick:
        big = cv2.dilate(m.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool) & ~m
        big &= (img[..., 3] < 60)
        out[big] = tuple(int(c * 0.6) for c in base) + (255,)
    return out


# ===== Heck =====

RED, DARK, WHITE, YELLOW = (214, 34, 62), (52, 54, 64), (240, 242, 248), (248, 208, 54)


def wing(s, y, z, half, chord, thick, tilt, rgb, plate=None, ph=8.0, pc=RED):
    s.box(-half, half, y - chord, y, z, z + thick, rgb, tilt=tilt, gloss=0.2)
    if plate:
        for x in (-half, half):
            s.box(x - 0.7, x + 0.7, y - chord - 1.5, y + 1.5, z - ph * 0.55, z + ph * 0.45 + tilt, pc)


def tail(s, kart, kind):
    (y, z, hw), _ = MOUNT[kart]
    if kind == "buerzel":
        n = 40
        x = np.linspace(-1, 1, n * 9)[:, None]
        for lo, hi, c in ((0.0, 1.0, RED), (0.82, 1.0, WHITE)):
            t = np.linspace(lo, hi, 60)[None, :]
            hgt = 9.0 * t ** 1.6 * (1 - 0.35 * x ** 4)
            p = np.stack([x * hw * 0.92 * np.ones_like(t), y + 5 - 11 * t + 3 * x ** 2 * np.ones_like(t), z - 1 + hgt], -1)
            s.surf(p, c, gloss=0.15)
        t = np.linspace(0, 1, 50)[None, :]
        p = np.stack([x * hw * 0.92 * np.ones_like(t), y - 6 + 3 * x ** 2 * np.ones_like(t), z - 3 + t * (11.0 * np.ones_like(x) - 3.2 * x ** 4)], -1)
        s.surf(p, RED)
    elif kind == "buegel":
        c = (232, 236, 242)
        w = hw * 0.80
        s.tube([(-w, y + 5, z - 6), (-w, y + 4, z + 10), (-w * 0.72, y + 4, z + 17), (w * 0.72, y + 4, z + 17), (w, y + 4, z + 10), (w, y + 5, z - 6)], 1.7, c, gloss=0.3, open_end=False)
        for x in (-w, w):
            s.tube([(x, y + 4, z + 9), (x * 0.96, y + 17, z - 3)], 1.3, c, gloss=0.3, open_end=False)
        spare(s, (0, y - 1.5, z + 6), 11.5, 5.0)
        for x in (-w * 0.6, w * 0.6):
            s.ball((x, y + 3.2, z + 20), 3.0, YELLOW, sc=(1, 0.7, 1), gloss=0.5)
    elif kind == "gt":
        zz = z + 13
        for x in (-hw * 0.45, hw * 0.45):
            s.box(x - 0.9, x + 0.9, y - 5, y - 1, z - 5, zz + 1, (150, 156, 168))
        wing(s, y + 1, zz, hw * 1.18, 10, 2.0, 2.6, DARK, plate=True, ph=12)
        s.box(-hw * 1.1, hw * 1.1, y - 9.4, y - 8.6, zz + 4.4, zz + 6.0, YELLOW)
    elif kind == "strom":
        a = np.linspace(0, math.pi, 160)[None, :]
        t = np.linspace(0, 1, 160)[:, None]
        rad = (1 - t ** 2.2 * 0.86)
        p = np.stack([np.cos(a) * hw * 0.74 * rad, np.broadcast_to(y + 8 - 18 * t, (160, 160)), z - 5 + np.sin(a) * 11 * rad - 3 * t], -1)
        col = np.empty((160, 160, 3), np.float32)
        col[:] = RED
        col[:, 68:92] = WHITE
        s.surf(p, col, gloss=0.25)
        b = np.linspace(math.pi, 2 * math.pi, 80)[None, :]
        s.surf(np.stack([np.cos(b) * hw * 0.74 * rad, np.broadcast_to(y + 8 - 18 * t, (160, 80)), z - 5 + np.sin(b) * 5 * rad - 3 * t], -1), DARK)
        for x in (-0.8, 0.8):                                   # Finne
            s.quad((x, y + 9, z + 4), (x, y - 5, z + 21), (x, y - 10, z + 21), (x, y - 9, z - 1), RED, gloss=0.1)
        s.quad((-0.8, y - 10, z + 21), (0.8, y - 10, z + 21), (0.8, y - 9, z - 1), (-0.8, y - 9, z - 1), WHITE)
        s.quad((-0.8, y + 9, z + 4), (0.8, y + 9, z + 4), (0.8, y - 5, z + 21), (-0.8, y - 5, z + 21), WHITE)
    elif kind == "f1":
        zz = z + 9
        s.box(-1.4, 1.4, y - 7, y + 1, z - 6, zz + 2, DARK)
        s.box(-hw * 0.94, hw * 0.94, y - 9, y - 1, zz, zz + 1.8, WHITE, tilt=2.0)
        s.box(-hw * 0.94, hw * 0.94, y - 11, y - 5, zz + 8, zz + 9.8, RED, tilt=3.0, gloss=0.2)
        for x in (-hw * 0.98, hw * 0.98):
            s.box(x - 0.8, x + 0.8, y - 13, y + 2, zz - 6, zz + 14, RED)
            s.box(x - 0.95, x + 0.95, y - 13, y + 2, zz + 2.5, zz + 4.5, WHITE)
        s.box(-2.2, 2.2, y - 8.5, y - 7, z - 5, z - 1, (255, 120, 215), flat=True)


def spare(s, c, r, w):
    """Ersatzrad, Achse nach hinten."""
    th = np.linspace(0, 2 * math.pi, 420)[None, :]
    c = np.asarray(c, float)
    u = np.linspace(0, 1, 60)[:, None]
    lug = ((th * 12 / (2 * math.pi)) % 1) < 0.55
    rr = r * (1 - np.where(lug, 0, 0.08))
    s.surf(c + np.stack([rr * np.cos(th) * np.ones_like(u), -w * u * np.ones_like(th), rr * np.sin(th) * np.ones_like(u)], -1), (78, 72, 72))
    q = np.linspace(0, 1, 140)[:, None]
    col = np.empty((140, 420, 3), np.float32)
    col[:] = (78, 72, 72)
    m = np.broadcast_to(q < 0.56, col.shape[:2])
    col[m] = rim_colour("stollen", np.broadcast_to(q / 0.56, col.shape[:2]), np.broadcast_to(th, col.shape[:2]), 0.2)[m]
    s.surf(c + np.stack([rr * q * np.cos(th), -w * np.ones_like(q * th), rr * q * np.sin(th)], -1), col)


# ===== Motor =====

def motor(s, kart, kind):
    _, (y, z, hw) = MOUNT[kart]
    ty, tz, tw = MOUNT[kart][0]
    if kind == "sport":
        s.box(-hw * 0.52, hw * 0.52, y - 6, y + 5, z - 4, z + 3, (150, 156, 168), gloss=0.2)
        for x in (-1, 1):
            s.box(x * hw * 0.36 - 4.6, x * hw * 0.36 + 4.6, y - 5, y + 4, z + 3, z + 5.5, YELLOW, gloss=0.2)
        for x in (-0.36, 0, 0.36):                              # Ansaugtrichter
            for yy in (-3.4, 2.4):
                s.tube([(x * hw, y + yy, z + 5), (x * hw, y + yy, z + 11)], 1.6, CHROME, r1=2.7, gloss=0.4)
        for x in (-0.66, -0.42, 0.42, 0.66):                    # vier Endrohre
            s.tube([(x * hw, ty + 2, tz - 17), (x * hw, ty - 5, tz - 17)], 2.6, CHROME, gloss=0.4)
    elif kind == "lkw":
        for x in (-1, 1):
            xx = x * hw * 0.98
            s.tube([(xx, y, z - 12), (xx, y, z + 22), (xx + x * 1.0, y - 5, z + 28)], 3.1, CHROME, gloss=0.45)
            s.tube([(xx, y, z - 6), (xx, y, z + 10)], 4.2, (150, 156, 168), open_end=False)
            for k in range(4):
                s.tube([(xx, y, z - 4 + k * 3.6), (xx, y, z - 2.6 + k * 3.6)], 4.4, (52, 54, 64), open_end=False)
        s.box(-hw * 0.55, hw * 0.55, y - 5, y + 5, z - 5, z + 4, (92, 98, 110))
    elif kind == "offroad":
        x = hw * 1.02
        s.tube([(x, y + 14, z - 14), (x, y + 10, z + 2), (x, y + 8, z + 21)], 2.6, (62, 64, 74), open_end=False)
        s.box(x - 4.0, x + 4.0, y + 4, y + 13, z + 20, z + 28, (62, 64, 74))
        s.box(x - 3.0, x + 3.0, y + 12.8, y + 13.4, z + 21.5, z + 26.5, YELLOW, flat=True)
        s.box(x - 3.0, x + 3.0, y + 3.6, y + 4.2, z + 21.5, z + 26.5, YELLOW, flat=True)
        s.box(-hw * 0.50, hw * 0.50, y - 6, y + 5, z - 5, z + 4, (150, 156, 168), gloss=0.2)
        s.box(-hw * 0.26, hw * 0.26, y - 5, y + 4, z + 4, z + 11, (52, 54, 64))
        for k in (-1, 0, 1):
            s.box(-hw * 0.22, hw * 0.22, y - 5.4, y - 4.8, z + 6.8 + k * 1.9, z + 7.6 + k * 1.9, CHROME)
        for sx in (-1, 1):
            for k in range(3):
                s.tube([(sx * hw * 0.46, y - 4 + k * 3.6, z + 1), (sx * hw * 0.74, y - 5 + k * 3.6, z + 6)], 1.7, CHROME, gloss=0.4)
    elif kind == "elektro":
        s.box(-hw * 0.60, hw * 0.60, y - 7, y + 5, z - 5, z + 8, (232, 238, 246), gloss=0.1)
        for k in range(3):
            s.box(-hw * 0.62, hw * 0.62, y - 7.3, y + 5.3, z - 3.6 + k * 4, z - 2.0 + k * 4, (70, 226, 250), flat=True)
        bolt = [(1.5, 7.4), (-4.2, 0.8), (-0.6, 0.8), (-1.8, -5), (4.4, 2.6), (0.8, 2.6)]
        for a, b, c, d in ((0, 1, 2, 5), (5, 2, 3, 4)):
            q = [(bolt[i][0], y - 7.6, z + bolt[i][1]) for i in (a, b, c, d)]
            s.quad(*q, YELLOW, flat=True)
        for x in (-1, 1):
            s.tube([(x * hw * 0.62, y - 2, z + 5), (x * hw * 0.86, y - 2, z + 9), (x * hw * 0.98, y - 1, z + 2), (x * hw, y, z - 8)], 1.5, (120, 240, 90), open_end=False)
            s.ball((x * hw * 0.34, y - 1, z + 9), 3.0, (70, 226, 250), gloss=0.6)
    elif kind == "f1":
        t = np.linspace(0, 1, 170)[:, None]                     # Airbox: Haube mit Lufteinlass, laeuft nach hinten aus
        a = np.linspace(0, 2 * math.pi, 260)[None, :]
        w, hh = 7.5 * (1 - 0.72 * t), 9.0 * (1 - 0.60 * t)
        mid = z + 16 - 12 * t ** 1.5
        p = np.stack([np.cos(a) * w, np.broadcast_to(y + 9 - 24 * t, (170, 260)), mid + np.sin(a) * hh], -1)
        col = np.empty((170, 260, 3), np.float32)
        col[:] = RED
        col[:, 50:80] = WHITE
        s.surf(p, col, gloss=0.25)
        q = np.linspace(0, 1, 60)[:, None]
        s.surf(np.stack([np.cos(a) * 5.6 * q, np.full((60, 260), y + 9.2), z + 16 + np.sin(a) * 7.0 * q], -1), (26, 24, 32), flat=True)
        s.box(-7, 7, y - 6, y + 7, z - 4, z + 12, DARK)
        s.tube([(0, ty + 3, tz - 9), (0, ty - 6, tz - 7)], 4.0, CHROME, gloss=0.4)


TAILS, MOTORS = ("buerzel", "buegel", "gt", "strom", "f1"), ("sport", "lkw", "offroad", "elektro", "f1")


def fitted(kart, view, draw, kind, scene=Scene):
    """Zeichnen; was oben oder links aus dem Bild ragt, rueckt ein paar Punkte herein. scene: siehe build_kart_mids.py."""
    move = np.zeros(2)
    while True:
        s = scene(kart, view)
        s.o = s.o + move
        draw(s, kart, kind)
        img = s.c.image()
        top, left = img[0, :, 3].max() > 60 and move[1] < 9, img[:, 0, 3].max() > 60 and move[0] < 4
        if not (top or left):
            return img
        move += (1.5 if left else 0, 1.5 if top else 0)


def pack(images, name):
    """Ansichten als Bogen speichern, vier je Zeile: eine Datei je Teil statt sieben."""
    h, w = images[0].shape[:2]
    sheet = np.zeros((h * ((len(images) + 3) // 4), w * 4, 4), np.uint8)
    for i, img in enumerate(images):
        y, x = i // 4 * h, i % 4 * w
        sheet[y:y + h, x:x + w] = img
    Image.fromarray(sheet).save(SPR / f"{name}.png")


def build(kart):
    for kind in WHEEL:
        draw = (lambda v, ph: runners(kind, v, ph)) if kart == "sled" else (lambda v, ph: wheels(kart, kind, v, ph))
        pack([draw(v, 0.0) for v in VIEWS], f"mod_{kart}_rad_{kind}")
        pack([draw(v, 0.24) for v in SPIN_VIEWS], f"mod_{kart}_rad_{kind}_spin")
    for draw, kinds, tag in ((tail, TAILS, "heck"), (motor, MOTORS, "motor")):
        for kind in kinds:
            pack([fitted(kart, v, draw, kind) for v in VIEWS], f"mod_{kart}_{tag}_{kind}")


if __name__ == "__main__":
    from concurrent.futures import ProcessPoolExecutor
    with ProcessPoolExecutor() as pool:
        list(pool.map(build, sys.argv[2:] or WHEELS))
    print("Kart-Mods:", len(list(SPR.glob("mod_*.png"))), "Boegen nach", SPR)
