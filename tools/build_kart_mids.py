#!/usr/bin/env python3
"""Zwischenansichten fuer Lola Kart: zwei zusaetzliche Blickwinkel je Kart, Fahrer und Fahrzeugmod.

Aufruf:  python tools/build_kart_mids.py [Bildordner]
         Nach build_kart_anim.py und build_kart_mods.py (liest deren Bilder), also immer als Letztes.
Ziel:    sprites/body_<kart>_mid<1|2>[_lip|_spin].png    Karosserie, Vorderkante, zweites Radbild
         sprites/drv_<id>[_skin]_mid<1|2>.png            Fahrer
         sprites/mod_<kart>_*.png                        Boegen bekommen eine dritte Zeile: mid1 in Feld 7, mid2 in Feld 8

So geht es: Eine gezeichnete Ansicht wird ein Stueck in Richtung ihrer Nachbarin gebogen. Raeder und Umriss sagen, welcher
Punkt wohin gehoert. Es wird nie ueberblendet, zwei gemischte Bilder saehen geisterhaft aus. Karosserie und Raeder eines
Karts laufen durch dieselbe Verbiegung und passen deshalb genau aufeinander. Motor und Heck ragen ueber den Umriss hinaus
und wuerden sich verziehen, sie werden fuer den Zwischenwinkel neu gezeichnet.
"""
import sys
from pathlib import Path

import cv2
import numpy as np

import build_kart_mods as mods

W, H, SPR, WHEELS = mods.W, mods.H, mods.SPR, mods.WHEELS
CELL = {"": 0, "_soft": 1, "_turn": 2}      # Felder der Quellansichten in den Mod-Boegen

# Je Zwischenansicht: (Quelle, Richtung, Anteil des Wegs). Bei den meisten Karts liegen rear, soft und turn etwa gleich
# weit auseinander. Bei den EARLY-Karts sieht soft schon fast aus wie turn, dort fehlen beide Bilder zwischen rear und soft.
# Dieselbe Liste steht in render/kart_anim.lua (EARLY).
EARLY = {"gokart", "cart", "sauger", "rocket"}
NORMAL_WAY = (("_soft", "", 0.42), ("_turn", "_soft", 0.45))
EARLY_WAY = (("", "_soft", 0.33), ("_soft", "", 0.33))
WAY = {"cart": (("", "_soft", 0.26), ("_soft", "", 0.32))}      # der lange Griff verbiegt sich sonst sichtbar
DRIVER_WAY = (("_soft", "", 0.5), ("_turn", "_soft", 0.45))     # EARLY-Karts nehmen fuer mid2 den Fahrer aus soft

BODY_ROWS = (0, 0.2, 0.4)                                       # Hoehen, in denen der Umriss verglichen wird
DRIVER_ROWS = (0, 0.12, 0.25, 0.4, 0.55, 0.7, 0.85, 1)
FRONT_SHARE = 0.35      # Vorderraeder wandern zwischen rear und soft hinter die Hinterraeder: ganz mitgezogen faltet sich das Bild


def load(name):
    return cv2.imread(str(SPR / f"{name}.png"), cv2.IMREAD_UNCHANGED)


def outline(alpha, heights):
    """Linker und rechter Rand in mehreren Hoehen (0 = Oberkante, 1 = Unterkante)."""
    ys = np.where((alpha > 60).any(1))[0]
    pts = []
    for f in heights:
        y = int(round(ys.min() + (ys.max() - ys.min()) * f))
        xs = np.where((alpha[max(0, y - 1):y + 2] > 60).any(0))[0]
        pts += [(xs.min(), y), (xs.max(), y)]
    return np.array(pts, float)


def bend(src, dst, stiff):
    """Karte Ziel -> Quelle, glatt durch die Punktpaare (Thin Plate Spline)."""
    def u(d):
        return np.where(d > 0, d * d * np.log(np.maximum(d, 1e-9)), 0)
    n = len(dst)
    k = u(np.linalg.norm(dst[:, None] - dst[None], axis=2)) + np.eye(n) * stiff * 20
    p = np.c_[np.ones(n), dst]
    c = np.linalg.solve(np.block([[k, p], [p.T, np.zeros((3, 3))]]), np.r_[src, np.zeros((3, 2))])
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    g = np.c_[xx.ravel(), yy.ravel()]
    m = u(np.linalg.norm(g[:, None] - dst[None], axis=2)) @ c[:n] + np.c_[np.ones(len(g)), g] @ c[n:]
    return m.reshape(H, W, 2).astype(np.float32)


def warp(img, m, fine=4):
    """Bild verbiegen: in feinerem Raster abtasten, danach die Kanten wieder schaerfen."""
    f = img.astype(np.float32)
    f[..., :3] *= f[..., 3:] / 255
    big = cv2.resize(f, None, fx=2, fy=2, interpolation=cv2.INTER_CUBIC)
    out = cv2.remap(big, cv2.resize(m, (W * fine, H * fine)) * 2 + 0.5, None, cv2.INTER_LINEAR)
    out = np.clip(cv2.resize(out, (W, H), interpolation=cv2.INTER_AREA), 0, 255)
    out[..., :3] = np.clip(out[..., :3] * 255 / np.maximum(out[..., 3:], 1), 0, 255)
    out[..., 3] = np.clip((out[..., 3] - 128) * 1.7 + 128, 0, 255)
    return out.astype(np.uint8)


def body_bend(kart, a, b, t):
    src, dst = [], []
    for i, (p, q) in enumerate(zip(WHEELS[kart][a], WHEELS[kart][b])):
        if p and q:
            s = t if i < 2 or "_turn" in (a, b) else t * FRONT_SHARE
            for x, y in ((0, 1), (2, 1), (0, 3), (2, 3)):
                src.append((p[x], p[y]))
                dst.append((p[x] + (q[x] - p[x]) * s, p[y] + (q[y] - p[y]) * s))

    def rim(v):
        return outline(np.maximum(load(f"body_{kart}{v}")[..., 3], load(f"body_{kart}{v}_lip")[..., 3]), BODY_ROWS)
    ra, rb = rim(a), rim(b)
    return bend(np.r_[src, ra], np.r_[dst, ra + (rb - ra) * t], 2)


def scene_between(to, t):
    """Wie mods.Scene, aber um den Anteil t in Richtung der Ansicht `to` gedreht."""
    def make(kart, view):
        s, b = mods.Scene(kart, view), mods.Scene(kart, to)
        for key in ("ax", "ay", "o", "up", "eye"):
            setattr(s, key, getattr(s, key) + (getattr(b, key) - getattr(s, key)) * t)
        s.eye /= np.linalg.norm(s.eye)
        return s
    return make


def part_drawer(file):
    """Zeichner und Art eines Motor- oder Heckbogens, None bei Raedern."""
    tag, kind = file.stem.split("_")[2:4]
    return {"motor": (mods.motor, kind), "heck": (mods.tail, kind)}.get(tag)


def karts():
    for kart in WHEELS:
        way = WAY.get(kart) or (EARLY_WAY if kart in EARLY else NORMAL_WAY)
        maps = [(src, body_bend(kart, src, to, t)) for src, to, t in way]
        for i, (src, m) in enumerate(maps, 1):
            for part in ("", "_lip", "_spin"):
                img = load(f"body_{kart}{src}{part}")
                if img is not None:                                       # der Schlitten hat kein zweites Radbild
                    cv2.imwrite(str(SPR / f"body_{kart}_mid{i}{part}.png"), warp(img, m))
        for file in sorted(SPR.glob(f"mod_{kart}_*.png")):
            old = cv2.imread(str(file), cv2.IMREAD_UNCHANGED)
            sheet = np.zeros((H * 3, W * 4, 4), np.uint8)
            sheet[:H * 2] = old[:H * 2]
            drawer = part_drawer(file)
            for i, ((src, m), (_, to, t)) in enumerate(zip(maps, way)):
                sx, (y, x) = CELL[src] * W, divmod(7 + i, 4)
                if drawer:
                    img = cv2.cvtColor(mods.fitted(kart, src, *drawer, scene_between(to, t)), cv2.COLOR_RGBA2BGRA)
                else:
                    img = warp(old[:H, sx:sx + W], m)
                sheet[y * H:(y + 1) * H, x * W:(x + 1) * W] = img
            cv2.imwrite(str(file), sheet)


def drivers():
    for file in sorted(SPR.glob("drv_*_soft.png")):
        name = file.stem[:-5]
        for i, (src, to, t) in enumerate(DRIVER_WAY, 1):
            a = load(name + src)
            pa, pb = outline(a[..., 3], DRIVER_ROWS), outline(load(name + to)[..., 3], DRIVER_ROWS)
            cv2.imwrite(str(SPR / f"{name}_mid{i}.png"), warp(a, bend(pa, pa + (pb - pa) * t, 3)))


if __name__ == "__main__":
    karts()
    drivers()
    print("Zwischenansichten:", len(list(SPR.glob("*_mid[12]*.png"))), "Bilder nach", SPR)
