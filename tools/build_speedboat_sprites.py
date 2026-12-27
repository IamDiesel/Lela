#!/usr/bin/env python3
"""Kart 11 "Moewenschreck": rendert die 14 Sprites des Speedboots auf Raedern.

Gleicher Weg wie die Kaiserwanne: ein kleines 3D-Modell aus Distanzfunktionen, gerendert von
tools/build_duck_tub_sprites.py. Hier stehen nur Form und Farben des Boots.

  python tools/build_speedboat_sprites.py            schreibt sprites/body_boat*.png
  python tools/build_speedboat_sprites.py --sheet X  zusaetzlich ein Kontrollbild mit Fahrern
  danach: python tools/build_kart_anim.py (drehende Raeder)

Lackfarbe: Das Spiel faerbt gesaettigtes Rot um, also Rumpf, Motorhaube, Wimpel und Rettungsringe. Holz und
Messing halten deshalb R/G unter 1,45.
"""
import argparse
import math
from pathlib import Path

import numpy as np
from PIL import Image

import build_duck_tub_sprites as k3d
from build_duck_tub_sprites import ball, capsule, disc_x, ellipsoid, smooth

MATS = {
    "gold":   ((0.86, 0.89, 0.95), 1.0),      # Chrom; der Name steuert im Renderer den Metallglanz
    "goldhi": ((1.00, 0.76, 0.28), 1.0),      # Messing
    "paint":  ((0.90, 0.10, 0.22), 0.7), "white": ((0.97, 0.97, 0.98), 0.6), "wood": ((0.80, 0.575, 0.33), 0.5),
    "plank":  ((0.56, 0.40, 0.24), 0.2), "bubble": ((0.66, 0.88, 1.00), 1.0), "tyre": ((0.20, 0.21, 0.25), 0.15),
    "black":  ((0.07, 0.08, 0.12), 0.8), "bore": ((0.10, 0.09, 0.10), 0.0), "seat": ((0.93, 0.91, 0.84), 0.2),
    "cowl":   ((0.24, 0.27, 0.34), 0.7),
}
MAT_ID = {name: i for i, name in enumerate(MATS)}
WHEELS = [(s * 31.0, 11.5, -24.0, 11.5, 6.0) for s in (-1, 1)] + [(s * 27.5, 10.0, 24.0, 10.0, 5.0) for s in (-1, 1)]
STERN, BOW = -37.0, 47.0


def bow(z):
    """0 im Heck und Mittelteil, 1 an der Bugspitze"""
    return np.clip((z - 2.0) / (BOW - 2.0), 0.0, 1.0)


def beam(z):
    return 25.0 * np.sqrt(np.clip(1.0 - bow(z) ** 2.3, 0.0, 1.0)) + 0.6


def sheer(z):
    """Oberkante des Rumpfs: steigt zum Bug an."""
    return 33.0 + 8.0 * bow(z) ** 1.4


def keel(z):
    return 11.5 + 17.0 * bow(z) ** 2.2


def scene(p):
    x, y, z = p
    ax, q = np.abs(x), (np.abs(x), y, z)
    out = []

    def add(mat, d):
        out.append((MAT_ID[mat], d))

    ry, ky = sheer(z), keel(z)
    t = np.clip((y - ky) / (ry - ky + 1e-3), 0.0, 1.0)
    side = (ax - beam(z) * (0.60 + 0.40 * np.sqrt(t))) * 0.62                      # Rumpfwand, nach unten schmaler
    ends = np.maximum(STERN - z, z - BOW)
    hull = np.maximum(np.maximum(side, ends), np.maximum((y - ry) * 0.9, (ky - y) * 0.8))
    pit = np.maximum(np.maximum(ax - 17.5, np.abs(z + 11.0) - 20.0), 23.0 - y)      # Sitzwanne
    hull = np.maximum(hull, -pit)
    stripe = ry - 9.5
    add("paint", np.maximum(hull, stripe - y))
    add("white", np.maximum(hull, y - stripe))
    add("gold", np.maximum(np.abs(side + 0.2) - 0.9, np.maximum(np.abs(y - stripe) - 0.8, ends)))
    # Holzdeck mit dunklen Fugen, dazu eine Reling aus Chrom
    deck = np.maximum(np.maximum(side + 1.4, np.abs(y - ry - 0.2) - 0.8), np.maximum(ends + 1.5, -pit))
    fuge = np.abs((ax + 2.6) % 5.2 - 2.6) < 0.55
    add("wood", np.where(fuge, deck + 0.35, deck))
    add("plank", np.where(fuge, deck, deck + 0.35))
    add("gold", np.sqrt(np.maximum(np.abs(side + 0.4) - 0.2, 0) ** 2 + (y - ry - 0.8) ** 2 + np.maximum(ends, 0) ** 2) - 1.3)
    add("seat", np.maximum(np.maximum(ax - 16.8, np.abs(z + 28.0) - 3.2), np.abs(y - 31.0) - 7.5))       # Lehne
    # Windschutzscheibe, schraeg und seitlich zurueckgezogen
    zs = z - (13.0 - 0.018 * ax ** 2) + (y - 36.0) * 0.55
    glass = np.maximum(np.maximum(np.abs(zs) - 0.9, ax - 17.5), np.abs(y - 38.5) - 4.8)
    add("bubble", glass * 0.8)
    add("gold", np.maximum(np.sqrt((zs * 0.8) ** 2 + (y - 43.6) ** 2) - 1.2, ax - 18.0) * 0.8)
    # Gesicht: Augen auf dem Bug, breites Haifischgrinsen
    add("white", ellipsoid(q, (8.6, 43.5, 27.0), (5.6, 6.4, 4.4)))
    add("black", ellipsoid(q, (8.4, 43.8, 30.2), (2.9, 3.8, 2.2)))
    add("white", ball(q, (9.6, 45.8, 32.0), 1.1))
    mouth_y = 27.0 + 6.0 * bow(z)
    open_ = 3.6 * smooth(12.0, 24.0, z)
    m = np.maximum(np.maximum(np.abs(side) - 0.5, np.abs(y - mouth_y) - open_), np.maximum(13.0 - z, ends + 2.5))
    add("bore", m)
    zahn = np.abs(((z + ax * 0.8) % 5.0) - 2.5) / 2.5                               # 0 = Spitze, 1 = Luecke
    add("white", np.maximum(np.maximum(np.abs(side) - 0.9, mouth_y + open_ - y - open_ * 1.25 * (1 - zahn)),
                            np.maximum(y - mouth_y - open_, np.maximum(14.0 - z, ends + 2.5))))
    # Rettungsringe an den Seiten, rot-weiss im Wechsel
    yy, zz = y - 25.5, z + 9.0
    ring = np.sqrt((np.sqrt(yy ** 2 + zz ** 2) - 6.3) ** 2 + (ax - 23.6) ** 2) - 2.3
    rot = np.sin(np.arctan2(yy, zz) * 2.0 + 0.8) > 0
    add("paint", np.where(rot, ring, ring + 0.6))
    add("white", np.where(rot, ring + 0.6, ring))
    # Raeder mit weissen Felgen, Achsen
    for c in (WHEELS[1], WHEELS[3]):
        add("tyre", np.maximum(disc_x(q, c, c[3], c[4], 2.0), -disc_x(q, (c[0] + c[4], c[1], c[2]), c[3] * 0.66, 2.0, 0.3)))
        rr = np.sqrt((y - c[1]) ** 2 + (z - c[2]) ** 2)
        ang = np.arctan2(y - c[1], z - c[2])
        spoke = np.maximum(np.abs(np.sin(ang * 2.5)) * rr / 2.5 - 1.3, rr - c[3] * 0.62)
        add("white", np.maximum(spoke, np.abs(ax - c[0] - c[4] + 1.4) - 0.8))
        add("gold", np.sqrt((rr - c[3] * 0.64) ** 2 + (ax - c[0] - c[4] + 0.6) ** 2) - 0.9)
        add("paint", ball(q, (c[0] + c[4] - 0.8, c[1], c[2]), 2.6))
        add("cowl", capsule(q, (0, c[1] + 2, c[2]), (c[0], c[1], c[2]), 2.4))
    # Aussenborder mit Schraube, daneben zwei Auspuffrohre
    add("cowl", ellipsoid(p, (0, 30.0, -43.0), (8.8, 6.8, 7.0)))
    add("paint", np.maximum(ellipsoid(p, (0, 30.0, -43.0), (9.2, 7.2, 7.4)), np.abs(y - 31.0) - 1.6))
    add("cowl", capsule(p, (0, 26.0, -43.0), (0, 13.5, -44.0), 2.9))
    add("goldhi", ellipsoid(p, (0, 13.5, -47.0), (2.4, 2.4, 4.0)))
    a = np.arctan2(x, y - 13.5)
    r = np.sqrt(x ** 2 + (y - 13.5) ** 2)
    add("goldhi", np.maximum(np.maximum(r - 8.2, np.abs(z + 48.5) - 1.0), r * np.abs(np.sin(a * 1.5)) * 0.66 - 2.6) * 0.8)
    pipe = np.sqrt((ax - 17.0) ** 2 + (y - 22.5) ** 2)
    add("gold", np.maximum(np.abs(pipe - 3.3) - 0.9, np.abs(z + 39.5) - 5.0))
    add("bore", np.maximum(pipe - 2.8, np.abs(z + 39.0) - 4.0))
    # Wimpel am Heck
    add("gold", capsule(p, (19.5, 33.0, -33.0), (19.5, 58.0, -35.5), 0.95))
    u = np.clip((-33.5 - z) / 13.0, 0.0, 1.0)
    add("paint", np.maximum(np.maximum(np.abs(x - 19.5 - 1.2 * np.sin(u * 5.0)) - 0.8, np.abs(y - 53.5) - 4.6 * (1 - u)), np.maximum(z + 35.0, -48.5 - z)) * 0.75)
    # Lenkrad
    th = math.radians(28)
    yy, zz = y - 40.0, z - 4.0
    u, v = yy * math.cos(th) - zz * math.sin(th), yy * math.sin(th) + zz * math.cos(th)
    add("goldhi", np.minimum(np.sqrt((np.sqrt(x ** 2 + u ** 2) - 6.6) ** 2 + v ** 2) - 1.2, capsule(p, (0, 40, 4), (0, 34, 12), 1.2)))
    return out


def nozzles():
    """Auspuffmuendungen je Blickwinkel fuer data/config.lua: { x ab Mitte, Hoehe ueber der Unterkante }."""
    ce, se = math.cos(k3d.ELEV), math.sin(k3d.ELEV)
    for suf, yaw in k3d.VIEWS.items():
        cy, sy = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
        right, fwd = np.array([cy, 0, sy]), np.array([-sy * ce, -se, cy * ce])
        up = np.cross(fwd, right)
        low = min(float(np.dot([w[0], 0.0, w[2]], up)) for w in WHEELS)
        pts = [np.array([s * 17.0, 22.5, -44.0]) for s in (-1, 1)]
        print(suf or "_rear", [(round(k3d.ZOOM * float(p @ right)), round(7 + k3d.ZOOM * (float(p @ up) - low))) for p in pts])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sheet")
    ap.add_argument("--out", default=str(k3d.SPR_DIR))
    args = ap.parse_args()
    k3d.scene, k3d.WHEELS, k3d.MATS, k3d.MAT_ID = scene, WHEELS, MATS, MAT_ID       # Form und Farben austauschen
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    for suf, yaw in k3d.VIEWS.items():
        body, lip = k3d.render(yaw)
        body.save(out / f"body_boat{suf}.png")
        lip.save(out / f"body_boat{suf}_lip.png")
    nozzles()
    if args.sheet:
        rows = ("lola", "orange", None)
        sheet = Image.new("RGB", (len(k3d.VIEWS) * 230, 200 * len(rows)), (90, 120, 90))
        for r, drv in enumerate(rows):
            for c, suf in enumerate(k3d.VIEWS):
                im = Image.open(out / f"body_boat{suf}.png")
                if drv:
                    im.alpha_composite(Image.open(k3d.SPR_DIR / f"drv_{drv}{suf}.png").convert("RGBA"))
                    im.alpha_composite(Image.open(out / f"body_boat{suf}_lip.png"))
                im = im.resize((224, 192), Image.NEAREST)
                sheet.paste(im, (c * 230, r * 200), im)
        sheet.save(args.sheet)


if __name__ == "__main__":
    main()
