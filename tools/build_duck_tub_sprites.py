#!/usr/bin/env python3
"""Kart 10 "Kaiserwanne": rendert die 14 Sprites der goldenen Badewanne auf Raedern.

Anders als die anderen Karts entsteht dieses nicht aus einer Bildvorlage, sondern aus einem kleinen
3D-Modell (Distanzfunktionen, per Raymarching mit numpy gerendert). So passen alle Blickwinkel zueinander,
und die vordere Ebene ("lip", liegt ueber dem Fahrer) ergibt sich aus der Tiefe statt aus einer Maske.

  python tools/build_duck_tub_sprites.py            schreibt sprites/body_tub*.png
  python tools/build_duck_tub_sprites.py --sheet X  zusaetzlich ein Kontrollbild mit Fahrern und Lackfarben

Lackfarbe: Das Spiel faerbt gesaettigtes Rot um (l_gfx_recolor_paint). Gold und Schnabel halten deshalb
R/G unter 1,45, damit sie Gold bleiben; rot sind nur Polsterrand, Zierstreifen und Radkappen.
"""
import argparse
import math
from pathlib import Path

import numpy as np
from PIL import Image

SPR_DIR = Path(__file__).resolve().parents[1] / "sd_games_examples" / "lola_kart" / "sprites"
W, H, SS = 112, 96, 4                 # Spritegroesse und Ueberabtastung
ELEV = math.radians(17.0)             # Kamera schaut leicht von oben
VIEWS = {"": 0, "_soft": 18, "_turn": 38, "_drift": 58, "_side": 90, "_front_turn": 135, "_front": 180}
ZOOM = 1.08
SEAT = np.array([0.0, 36.0, -7.0])    # Sitzplatz: was naeher an der Kamera ist, liegt vor dem Fahrer

# Farben je Material (0..1), dazu Glanz
MATS = {
    "gold":   ((1.00, 0.735, 0.24), 0.9), "goldhi": ((1.00, 0.80, 0.36), 1.0), "paint": ((0.90, 0.10, 0.22), 0.5),
    "foam":   ((0.93, 0.97, 1.00), 0.2), "bubble": ((0.70, 0.90, 1.00), 0.9), "tyre":  ((0.20, 0.21, 0.25), 0.15),
    "bill":   ((1.00, 0.715, 0.10), 0.5), "white":  ((0.97, 0.97, 0.98), 0.6), "black": ((0.07, 0.08, 0.12), 0.8),
    "enamel": ((0.90, 0.93, 0.97), 0.5), "bore":   ((0.10, 0.09, 0.10), 0.0), "wheel": ((0.13, 0.14, 0.18), 0.4),
}
MAT_ID = {name: i for i, name in enumerate(MATS)}

A, B, Y0 = 28.0, 39.0, 12.0           # Wanne: halbe Breite, halbe Laenge, Unterkante


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def rim_y(z):
    """Oberkante der Wanne: hinten als Lehne hochgezogen, vorn leicht."""
    return 36.5 + 7.0 * smooth(-12.0, -38.0, z) + 2.5 * smooth(18.0, 38.0, z)


def ellipse(x, z, a, b):
    """Naeherungsweiser Abstand zu einer Ellipse in der Ebene."""
    k = np.sqrt((x / a) ** 2 + (z / b) ** 2) + 1e-6
    g = np.sqrt((x / (a * a)) ** 2 + (z / (b * b)) ** 2) / k + 1e-6
    return (k - 1.0) / g


def ball(p, c, r):
    return np.sqrt((p[0] - c[0]) ** 2 + (p[1] - c[1]) ** 2 + (p[2] - c[2]) ** 2) - r


def ellipsoid(p, c, r):
    q = [(p[i] - c[i]) / r[i] for i in range(3)]
    k = np.sqrt(q[0] ** 2 + q[1] ** 2 + q[2] ** 2) + 1e-6
    g = np.sqrt(sum((q[i] / r[i]) ** 2 for i in range(3))) / k + 1e-6
    return (k - 1.0) / g


def capsule(p, a, b, r):
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    t = np.clip(sum((p[i] - a[i]) * d[i] for i in range(3)) / float(d @ d), 0.0, 1.0)
    return np.sqrt(sum((p[i] - a[i] - d[i] * t) ** 2 for i in range(3))) - r


def disc_x(p, c, r, half, rnd):
    """Scheibe mit Achse in x-Richtung (Rad)."""
    q = np.sqrt((p[1] - c[1]) ** 2 + (p[2] - c[2]) ** 2) - (r - rnd)
    w = np.abs(p[0] - c[0]) - (half - rnd)
    return np.sqrt(np.maximum(q, 0) ** 2 + np.maximum(w, 0) ** 2) + np.minimum(np.maximum(q, w), 0) - rnd


def foam_balls():
    """Schaumkronen: rund um den Fahrer, ein paar quellen ueber den Rand."""
    rng = np.random.default_rng(7)
    out = []
    for i in range(26):
        a = 2 * math.pi * i / 26
        rad = 0.80 + 0.07 * math.sin(i * 2.4)
        x, z = math.sin(a) * A * rad, math.cos(a) * B * rad
        out.append(((x, float(rim_y(np.array(z))) - 1.5 + rng.uniform(-1, 1.5), z), rng.uniform(3.4, 5.0)))
    for x, y, z, r in ((28, 34.5, 14, 4.4), (29, 30, 11, 3.2), (28.5, 33.5, 7, 3.2), (-28, 34.5, -2, 4.4),
                       (-29, 30, 2, 3.2), (-28, 34, 5, 3.0), (7, 41.5, 27, 5.2), (-7, 41, 25, 5.4), (0, 41.5, 20, 4.8)):
        out.append(((x, y, z), r))
    return out


FOAM = foam_balls()
WHEELS = [(s * 32.0, 11.5, -26.0, 11.5, 6.0) for s in (-1, 1)] + [(s * 30.0, 10.0, 26.0, 10.0, 5.0) for s in (-1, 1)]


def scene(p):
    """Liefert je Material den kleinsten Abstand."""
    x, y, z = p
    out = []

    def add(mat, d):
        out.append((MAT_ID[mat], d))

    # Wanne: nach unten schmaler, innen hohl
    prof = 0.70 + 0.30 * np.sqrt(np.clip((y - Y0 + 1.0) / 26.0, 0.0, 1.0))
    e = ellipse(x, z, A, B)
    side = e + (1.0 - prof) * A
    ry = rim_y(z)
    outer = np.maximum(np.maximum(side, y - ry), Y0 - y)
    inner = np.maximum(side + 2.6, 26.0 - y)
    add("gold", np.maximum(outer, -inner))
    add("enamel", np.maximum(np.maximum(side + 2.2, 24.0 - y), np.maximum(-(side + 3.2), y - ry + 0.5)))
    add("paint", np.sqrt(e ** 2 + (y - ry) ** 2) - 2.5)                               # Polsterrand
    add("paint", np.sqrt((side - 0.2) ** 2 + ((y - 21.5) * 0.55) ** 2) - 1.0)         # Zierstreifen
    add("goldhi", np.sqrt((side - 0.4) ** 2 + (y - 26.0) ** 2) - 0.8)
    add("goldhi", np.sqrt((side - 0.4) ** 2 + (y - 17.0) ** 2) - 0.8)
    # Schaum
    f = np.full_like(x, 1e9)
    for c, r in FOAM:
        f = np.minimum(f, ball(p, c, r))
    add("foam", f)
    add("bubble", np.minimum(ball(p, (17, 46, 20), 2.8), np.minimum(ball(p, (-17, 47, 12), 2.2), ball(p, (-20, 45, 24), 1.8))))
    # Raeder: Reifen, goldene Speichenfelge, Radkappe in Lackfarbe; dazu die Achsen
    ax = np.abs(x)
    for c in (WHEELS[1], WHEELS[3]):
        q = (ax, y, z)
        add("tyre", np.maximum(disc_x(q, c, c[3], c[4], 2.0), -disc_x(q, (c[0] + c[4], c[1], c[2]), c[3] * 0.66, 2.0, 0.3)))
        ang = np.arctan2(y - c[1], z - c[2])
        rr = np.sqrt((y - c[1]) ** 2 + (z - c[2]) ** 2)
        spoke = np.maximum(np.abs(np.sin(ang * 3.0)) * rr / 3.0 - 0.9, rr - c[3] * 0.62)
        add("goldhi", np.maximum(spoke, np.abs(ax - c[0] - c[4] + 1.4) - 0.8))
        add("goldhi", np.sqrt((rr - c[3] * 0.64) ** 2 + (ax - c[0] - c[4] + 0.6) ** 2) - 0.9)
        add("paint", ball(q, (c[0] + c[4] - 0.8, c[1], c[2]), 2.5))
        add("goldhi", capsule(q, (0, c[1], c[2]), (c[0], c[1], c[2]), 2.2))
        add("gold", capsule(q, (c[0] - 9, 21, c[2] * 0.9), (c[0] - 7, c[1] + 2, c[2]), 2.6))   # Loewenfuesse
    # Vorn: Entenschnabel und Augen
    zc = z - 38.0
    lift = 0.012 * x ** 2
    add("bill", ellipsoid((x, y - 27.5 + lift, zc), (0, 0, 5.0), (13.5, 3.4, 11.5)))
    add("bill", ellipsoid((x, y - 23.0 + lift * 0.6, zc), (0, 0, 3.0), (10.0, 2.4, 9.0)))
    q = (ax, y, z)
    add("white", ellipsoid(q, (10.5, 35.0, 35.0), (5.6, 6.4, 3.8)))
    add("black", ellipsoid(q, (10.2, 35.3, 37.8), (3.0, 3.9, 2.0)))
    add("white", ball(q, (11.4, 37.2, 39.7), 1.0))
    add("bore", ball(q, (3.2, 30.2, 46.0), 0.8))
    # Hinten: zwei Wasserhaehne als Auspuff, mit Kreuzgriff
    add("goldhi", capsule(q, (12.5, 30.0, -32.0), (12.5, 30.0, -42.0), 3.0))
    tube = np.sqrt((ax - 12.5) ** 2 + (y - 30.0) ** 2)
    add("goldhi", np.maximum(np.abs(tube - 3.7) - 0.9, np.abs(z + 45.0) - 3.2))
    add("bore", np.maximum(tube - 3.2, np.abs(z + 44.0) - 2.4))
    add("goldhi", capsule(q, (12.5, 32.0, -39.5), (12.5, 37.5, -39.5), 1.4))
    add("goldhi", capsule(q, (8.6, 38.0, -39.5), (16.4, 38.0, -39.5), 1.3))
    add("goldhi", capsule(q, (12.5, 38.0, -43.2), (12.5, 38.0, -35.8), 1.3))
    add("white", ball(q, (12.5, 39.3, -39.5), 1.7))
    # Krone auf der Lehne
    add("goldhi", capsule(q, (0.0, 27.0, -39.6), (5.0, 27.0, -39.0), 1.3))
    for cx in (0.0, 5.0):
        add("goldhi", capsule(q, (cx * 0.9, 27.0, -39.4), (cx * 1.15, 32.0 + (1.4 if cx == 0 else 0), -40.0), 1.2))
        add("paint", ball(q, (cx * 1.15, 33.2 + (1.4 if cx == 0 else 0), -40.2), 1.3))
    # Lenkrad
    th = math.radians(28)
    yy, zz = y - 41.0, z - 9.0
    u, v = yy * math.cos(th) - zz * math.sin(th), yy * math.sin(th) + zz * math.cos(th)
    ring = np.sqrt((np.sqrt(x ** 2 + u ** 2) - 7.0) ** 2 + v ** 2) - 1.2
    add("wheel", np.minimum(ring, capsule(p, (0, 41, 9), (0, 34, 20), 1.2)))
    return out


def nearest(p):
    parts = scene(p)
    d = np.stack([q[1] for q in parts])
    i = np.argmin(d, axis=0)
    return np.take_along_axis(d, i[None], 0)[0], np.array([q[0] for q in parts])[i]


def render(yaw_deg):
    """Rueckgabe: RGBA des ganzen Karts und der vorderen Ebene."""
    yaw = math.radians(yaw_deg)
    ce, se, cy, sy = math.cos(ELEV), math.sin(ELEV), math.cos(yaw), math.sin(yaw)
    # Kamerabasis im Kart-System: bei 0 Grad steht sie hinter dem Kart, bei 90 zeigt die Nase nach rechts
    fwd = np.array([-sy * ce, -se, cy * ce])
    right = np.array([cy, 0.0, sy])
    up = np.cross(fwd, right)
    n_x, n_y = W * SS, H * SS
    sx = (np.arange(n_x) + 0.5) / SS - 56.0
    # Tiefster Punkt (naechstes Rad) steht auf Zeile 89
    low = min(float(np.dot([wx, 0.0, wz], up)) for wx, _, wz, _, _ in WHEELS)
    syy = (89.0 - (np.arange(n_y) + 0.5) / SS) / ZOOM + low
    gx, gy = np.meshgrid(sx / ZOOM, syy)
    org = gx[..., None] * right + gy[..., None] * up - fwd * 130.0
    o = org.reshape(-1, 3)
    t = np.full(len(o), 45.0)
    live, mat, hit = np.arange(len(o)), np.zeros(len(o), int), np.zeros(len(o), bool)
    for _ in range(90):
        p = o[live] + fwd * t[live, None]
        d, m = nearest((p[:, 0], p[:, 1], p[:, 2]))
        done = d < 0.05
        hit[live[done]], mat[live[done]] = True, m[done]
        t[live] += np.where(done, 0.0, d * 0.75)
        live = live[(~done) & (t[live] < 220.0)]
        if len(live) == 0:
            break
    idx = np.nonzero(hit)[0]
    p = o[idx] + fwd * t[idx, None]
    nrm = np.zeros_like(p)
    for a in range(3):
        e = np.zeros(3); e[a] = 0.12
        q1, q2 = p + e, p - e
        nrm[:, a] = nearest((q1[:, 0], q1[:, 1], q1[:, 2]))[0] - nearest((q2[:, 0], q2[:, 1], q2[:, 2]))[0]
    nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-9
    base = np.array([m[0] for m in MATS.values()])[mat[idx]]
    gloss = np.array([m[1] for m in MATS.values()])[mat[idx]]
    light = -fwd * 0.55 + up * 0.75 - right * 0.38
    light /= np.linalg.norm(light)
    dif = np.clip(nrm @ light, 0, 1)
    view = np.clip(-(nrm @ fwd), 0, 1)
    hv = light - fwd
    hv /= np.linalg.norm(hv)
    spec = np.clip(nrm @ hv, 0, 1) ** 26
    metal = np.isin(mat[idx], [MAT_ID["gold"], MAT_ID["goldhi"]])
    # Gemalter Look: weiche Stufen statt voller Verlaeufe, Metall mit dunklem Horizontband
    shade = 0.52 + 0.40 * smooth(0.10, 0.55, dif) + 0.20 * smooth(0.70, 0.92, dif)
    refl = -fwd + 2 * view[:, None] * nrm
    band = smooth(-0.30, 0.02, refl[:, 1]) * (1 - smooth(0.02, 0.36, refl[:, 1]))
    shade = np.where(metal, shade * (1.0 - 0.18 * band) + 0.06, shade)
    col = base * shade[:, None]
    # Highlights nur zu Hellgold/Weiss mischen
    k = (np.clip(spec * 1.25, 0, 1) * gloss)[:, None]
    col = col * (1 - k) + np.array([1.0, 0.98, 0.90]) * k
    rgb = np.zeros((len(o), 3)); rgb[idx] = np.clip(col, 0, 1)
    depth = np.where(hit, t, 400.0).reshape(n_y, n_x)
    alpha = hit.reshape(n_y, n_x)
    rgb = rgb.reshape(n_y, n_x, 3)
    mats = np.where(hit, mat, -1).reshape(n_y, n_x)
    # Dunkle Kontur aussen und an Tiefenspruengen
    ink = np.zeros_like(alpha)
    for r in range(1, 4):
        for ax_, s in ((0, r), (0, -r), (1, r), (1, -r)):
            ink |= alpha & (np.roll(depth, s, ax_) - depth > 5.0)
    for ax_, s in ((0, 1), (0, -1), (1, 1), (1, -1)):
        ink |= alpha & (np.roll(mats, s, ax_) != mats) & (mats != MAT_ID["bubble"])
    rgb = np.where(ink[..., None], rgb * 0.30 + np.array([0.02, 0.02, 0.04]), rgb)
    # Bodenschatten unter Raedern und Wanne
    gnd = np.zeros((n_y, n_x))
    tg = -o[:, 1] / fwd[1]
    g = o + fwd * tg[:, None]
    blob = 1 - smooth(-2.0, 7.0, ellipse(g[:, 0], g[:, 2], 26.0, 33.0))
    gnd = (0.30 * blob).reshape(n_y, n_x) * (np.arange(n_y)[:, None] < 93.5 * SS)
    near_t = float(np.dot(SEAT - fwd * 0.0, fwd)) + 130.0
    front = alpha & (depth < near_t)

    def pack(mask, shadow):
        a = np.where(mask, 1.0, shadow)
        c = np.where(mask[..., None], rgb, np.array([0.04, 0.06, 0.11]))
        a4 = a.reshape(H, SS, W, SS).mean((1, 3))
        c4 = (c * a[..., None]).reshape(H, SS, W, SS, 3).mean((1, 3)) / np.maximum(a4, 1e-6)[..., None]
        return Image.fromarray((np.dstack([c4, a4]) * 255 + 0.5).astype(np.uint8), "RGBA")

    return pack(alpha, gnd), pack(front, np.zeros_like(gnd))


def nozzles():
    """Auspuffmuendungen je Blickwinkel fuer data/config.lua: { x ab Mitte, Hoehe ueber der Unterkante }."""
    ce, se = math.cos(ELEV), math.sin(ELEV)
    for suf, yaw in VIEWS.items():
        cy, sy = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
        right, fwd = np.array([cy, 0, sy]), np.array([-sy * ce, -se, cy * ce])
        up = np.cross(fwd, right)
        low = min(float(np.dot([w[0], 0.0, w[2]], up)) for w in WHEELS)
        pts = [np.array([s * 12.5, 30.0, -48.0]) for s in (-1, 1)]
        print(suf or "_rear", [(round(ZOOM * float(p @ right)), round(7 + ZOOM * (float(p @ up) - low))) for p in pts])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sheet")
    ap.add_argument("--out", default=str(SPR_DIR))
    args = ap.parse_args()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    for suf, yaw in VIEWS.items():
        body, lip = render(yaw)
        body.save(out / f"body_tub{suf}.png")
        lip.save(out / f"body_tub{suf}_lip.png")
    nozzles()
    if args.sheet:
        rows = ("duck", "lola", None)
        sheet = Image.new("RGB", (len(VIEWS) * 230, 200 * len(rows)), (90, 120, 90))
        for r, drv in enumerate(rows):
            for c, suf in enumerate(VIEWS):
                im = Image.open(out / f"body_tub{suf}.png")
                if drv:
                    im.alpha_composite(Image.open(SPR_DIR / f"drv_{drv}{suf}.png").convert("RGBA"))
                    im.alpha_composite(Image.open(out / f"body_tub{suf}_lip.png"))
                im = im.resize((224, 192), Image.NEAREST)
                sheet.paste(im, (c * 230, r * 200), im)
        sheet.save(args.sheet)


if __name__ == "__main__":
    main()
