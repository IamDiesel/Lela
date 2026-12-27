#!/usr/bin/env python3
"""Legt die gemalten Fahrer auf ihre 3D-Modelle (render/kart3d_drivers.lua).

Aufruf:  python tools/build_kart3d_art.py [ordner mit den grossen Zeichnungen]
Ziel:    sd_games_examples/lola_kart/sprites/k3d_<fahrer>.png und data/kart3d_art.lua

Jede Zeichnung gibt es von vorn und von hinten. Kopf und Rumpf sind im Spiel runde Koerper mit demselben Umriss wie im
Bild; hier wird fuer jeden Punkt ihrer Oberflaeche die passende Stelle der Zeichnung gesucht. So stimmen Fell, Augen und
Muster genau mit dem Original ueberein. Alle Masse unten sind Bildpunkte in den freigestellten Zeichnungen.

Aufbau des Bildes (512 x 576): oben die volle Fassung (512 x 384), darunter die halbe und rechts daneben die viertel.
  Kopf  0,0 .. 512,208    einmal rundum, Mitte = Gesicht, oben = Scheitel
  Rumpf 0,208 .. 352,384  ebenso
  Ohren 352,208 .. 512,384  vorn links, vorn rechts, hinten links, hinten rechts (je 80 x 88); bei der Ente die Krone
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "sd_games_examples" / "lola_kart"
ART = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(
    r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad")

SHEETS = {
    "A": ("kart_drivers_final_1797608593469.jpg", 2, 2), "A2": ("kart_drivers_concept_sheet_1797460078744.jpg", 2, 2),
    "B": ("lola_kart_drivers_3x2_1797608598727.jpg", 3, 2), "B2": ("kart_drivers_rear_sheet_v2_1797460093171.jpg", 2, 4),
    "C2": ("kart_drivers_rear_sheet_v2_1797460147694.jpg", 2, 3),
    "S1": ("kart_drivers_3x2_sheet_v3_1797614357389.jpg", 2, 3), "S2": ("kart_drivers_3x2_angles_1797614335677.jpg", 2, 3),
    "S3": ("dobby_penguins_kart_angles_3x2_v2_1797614380992.jpg", 2, 3),
    "G": ("chibi_girl_racer_turnaround_sheet_v3_1797903169386.jpg", 4, 2),
    "H": ("boy_kart_driver_turnaround_sheet_1797903193277.jpg", 4, 2),
    # Zweitoutfits: hinten Feld 0,0 und vorn Feld 3,1
    "lola_skin": ("astronauten_lola_turnaround_1797819946568.jpg", 4, 2),
    "snuggles_skin": ("gentleman_snuggles_turnaround_sheet_v2_1797819993258.jpg", 4, 2),
    "fox_skin": ("rennfahrer_fuchs_turnaround_1797819954096.jpg", 4, 2),
    "baby_skin": ("super_kiddo_turnaround_sheet_1797820058931.jpg", 4, 2),
    "peng_m_skin": ("muay_thai_herr_pinguin_spritesheet_v2_1797820029075.jpg", 4, 2),
    "peng_f_skin": ("muay_thai_penguin_spritesheet_v2_1797819997689.jpg", 4, 2),
    "girl_skin": ("girl_kungfu_turnaround_2x4_v3_1797903162627.jpg", 4, 2),
    "boy_skin": ("boy_gamer_champion_turnaround_sheet_v3_1797903132799.jpg", 4, 2),
}

# f / b: Vorder- und Rueckansicht (Blatt, Spalte, Zeile)
# hf / hb: Kopf dort: Mitte x, Scheitel y, Kinn y, halbe Breite, Hoehe der breitesten Stelle
# side: bis zu diesem Winkel (Bogenmass) zur Seite gilt die Zeichnung des Kopfs, dahinter wird ueberblendet
# tb: Rumpf hinten: Mitte x, Hals y, unten y, halbe Breite;  tf: Rumpf vorn: Mitte x, Hals y, unten y,
#     halbe Breite links und rechts, ab dieser Zeile liegen Pfoten davor, dort nur noch diese halbe Breite
# ear: linkes Ohr vorn (Umriss);  eyes: x links, x rechts, y, halbe Breite, halbe Hoehe;  form: Eckigkeit des Kopfs oben, unten
DRIVERS = {
    "lola": dict(f=("A", 0, 0), b=("A2", 0, 0), hf=(144, 42, 250, 128, 165), hb=(119, 32, 208, 107, 134), tb=(118, 200, 390, 94),
                 tf=(144, 262, 440, 60, 60, 292, 34), ear=[(28, 108), (24, 50), (33, 6), (46, 2), (74, 22), (102, 50), (70, 84)], eyes=(91, 198, 136, 28, 26), form=(2.5, 2.1)),
    "snuggles": dict(f=("A", 1, 0), b=("B2", 0, 0), hf=(178, 42, 252, 129, 168), hb=(87, 21, 118, 71, 86), tb=(87, 116, 262, 62),
                     tf=(178, 268, 440, 60, 60, 300, 34), ear=[(62, 108), (57, 50), (66, 6), (78, 2), (106, 22), (134, 52), (104, 84)], eyes=(131, 230, 135, 29, 28), form=(2.5, 2.1)),
    "fox": dict(f=("A", 0, 1), b=("B2", 0, 1), hf=(138, 60, 268, 128, 188), hb=(85, 27, 130, 73, 98), tb=(84, 128, 258, 56),
                tf=(138, 275, 450, 50, 50, 305, 28), ear=[(22, 118), (8, 60), (14, 10), (24, 2), (56, 28), (92, 62), (58, 100)], eyes=(88, 189, 160, 26, 29), form=(2.3, 1.7)),
    "duck": dict(side=1.1, f=("A", 1, 1), b=("A2", 0, 1), hf=(134, 130, 335, 119, 250), hb=(120, 112, 284, 104, 220), tb=(120, 282, 430, 92),
                 tf=(134, 345, 453, 60, 60, 335, 26), form=(2.4, 2.4)),
    "orange": dict(f=("B", 0, 0), b=("B2", 0, 2), hf=(118, 22, 168, 98, 115), hb=(90, 17, 110, 71, 75), tb=(90, 113, 258, 69),
                   tf=(118, 176, 343, 45, 45, 195, 26), ear=[(32, 72), (28, 38), (36, 4), (46, 2), (66, 18), (82, 30), (58, 52)], eyes=(78, 155, 87, 20, 18), form=(2.5, 2.1)),
    "baby": dict(side=1.10, f=("B", 1, 0), b=("B2", 0, 3), hf=(100, 35, 224, 86, 128), hb=(87, 35, 155, 67, 95), tb=(87, 153, 270, 56),
                 tf=(100, 226, 368, 40, 40, 245, 24), form=(2.1, 2.5)),
    "peng_m": dict(side=1.32, f=("B", 0, 1), b=("C2", 0, 1), hf=(135, 4, 166, 95, 104), hb=(113, 7, 134, 76, 84), tb=(113, 128, 282, 89),
                   tf=(135, 168, 335, 50, 50, 188, 30), eyes=(94, 176, 87, 15, 17), form=(2.1, 2.4)),
    "peng_f": dict(side=1.32, f=("B", 1, 1), b=("C2", 0, 2), hf=(131, 33, 190, 96, 130), hb=(112, 40, 150, 75, 104), tb=(112, 148, 296, 89),
                   tf=(131, 190, 358, 60, 60, 226, 13), eyes=(88, 173, 114, 18, 20), form=(2.1, 2.4)),
    "girl": dict(side=0.98, f=("G", 2, 1), b=("G", 0, 0), hf=(99, 21, 208, 87, 112), hb=(93, 12, 192, 83, 105), tb=(92, 196, 319, 58),
                 tf=(99, 212, 335, 40, 40, 256, 27), eyes=(62, 133, 145, 20, 21), form=(2.2, 2.3)),
    "boy": dict(side=1.02, f=("H", 2, 1), b=("H", 0, 0), hf=(101, 8, 189, 85, 104), hb=(95, 12, 181, 82, 102), tb=(95, 181, 297, 54),
                tf=(101, 190, 300, 45, 40, 240, 27), eyes=(70, 135, 128, 18, 20), form=(2.3, 2.4)),
}
# Seitenansicht des Kopfs (Blick nach rechts): Blatt, Spalte, Zeile; x hinter dem Auge, x am Hinterkopf, Scheitel y, Kinn y,
# ab dieser Zeile gilt sie (darueber sitzen die Ohren), tiefste Zeile am Hinterkopf (darunter kommt der Hals),
# um so viel hoeher rutscht die Zeichnung vorn und hinten, damit etwa der Muetzenrand anschliesst
SIDES = {
    "lola": ("S1", 0, 0, 214, 122, 42, 207, 96, 172, 0, 0), "snuggles": ("S1", 0, 1, 214, 124, 42, 205, 96, 164, 0, 0),
    "fox": ("S1", 0, 2, 226, 130, 52, 222, 112, 172, 0, 0), "orange": ("S2", 0, 1, 206, 118, 35, 185, 82, 150, 0, 0),
    "baby": ("S2", 0, 2, 132, 38, 30, 220, 0, 206, 3, 24), "girl": ("G", 0, 1, 172, 102, 18, 190, 0, 156, 0, 0),
    "peng_m": ("S3", 0, 1, 130, 48, 6, 160, 0, 136, 0, 0), "peng_f": ("S3", 0, 2, 152, 76, 42, 174, 0, 146, 0, 0),
    "boy": ("H", 0, 1, 122, 42, 12, 180, 0, 146, 0, 0),
}
# Zweitoutfits wie im gemalten Spiel (tools/build_costume_skins.py): Der Kopf bleibt, nur die Kleidung ist neu. Masse wie oben.
SKINS = {
    "lola": dict(tf=(102, 184, 300, 64, 64, 236, 27), tb=(102, 182, 300, 66)),
    "snuggles": dict(tf=(95, 206, 308, 60, 60, 238, 28), tb=(92, 208, 308, 56)),
    "fox": dict(tf=(113, 180, 292, 50, 50, 222, 31), tb=(112, 170, 290, 52)),
    "baby": dict(tf=(102, 210, 320, 45, 45, 222, 45), tb=(98, 206, 312, 52)),
    "peng_m": dict(tf=(115, 137, 255, 58, 58, 172, 28), tb=(115, 142, 255, 82)),
    "peng_f": dict(tf=(108, 130, 235, 55, 55, 156, 29), tb=(110, 132, 235, 75)),
    "girl": dict(tf=(105, 210, 310, 48, 48, 226, 19), tb=(100, 192, 308, 55)),
    "boy": dict(tf=(115, 224, 322, 50, 50, 258, 30), tb=(117, 220, 322, 58)),
}
W, H0, HEAD_H, BODY_W = 512, 384, 208, 352


def cut_out(sheet, col, row):
    """Ein Feld des Blatts, freigestellt (nur Hintergrund, der vom Rand her erreichbar ist) und eng beschnitten."""
    name, cols, rows = SHEETS[sheet]
    im = Image.open(ART / name).convert("RGB")
    w, h = im.width / cols, im.height / rows
    im = im.crop((int(col * w), int(row * h), int((col + 1) * w), int((row + 1) * h)))
    p = np.asarray(im).astype(int)
    r, g, b = p[..., 0], p[..., 1], p[..., 2]
    green = p[2, 2, 1] > 200
    key = (g - np.maximum(r, b) > 70) if green else (np.minimum(r, b) - g > 70)
    m = Image.fromarray(np.where(key, 255, 0).astype(np.uint8)).copy()
    for x in range(0, m.width, 4):
        for y in (0, m.height - 1):
            if m.getpixel((x, y)) == 255:
                ImageDraw.floodfill(m, (x, y), 128)
    solid = Image.fromarray(np.where(np.asarray(m) == 128, 0, 255).astype(np.uint8))
    # groesste zusammenhaengende Figur
    seen, best = solid.copy(), None
    for y in range(0, solid.height, 12):
        for x in range(0, solid.width, 12):
            if seen.getpixel((x, y)) == 255:
                ImageDraw.floodfill(seen, (x, y), 100)
                part = np.asarray(seen) == 100
                if best is None or part.sum() > best.sum():
                    best = part
                seen = Image.fromarray(np.where(part, 50, np.asarray(seen)).astype(np.uint8)).copy()
    ys, xs = np.where(best)
    box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
    # Farbsaum und eingeschlossener Hintergrund: Farbe der Umgebung
    a = p.astype(float)
    bad = key | ((g - np.maximum(r, b) > 30) if green else (np.minimum(r, b) - g > 45))
    fill = np.where(bad[..., None], 0, a)
    wgt = (~bad).astype(float)
    for _ in range(40):
        s = sum(np.roll(fill, d, (0, 1)) for d in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        n = sum(np.roll(wgt, d, (0, 1)) for d in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        new = bad & (wgt == 0) & (n > 0)
        fill[new] = s[new] / n[new][:, None]
        wgt[new] = 1
    solid = best[box[1]:box[3], box[0]:box[2]]
    rows = [np.where(line)[0] for line in solid]                       # je Zeile: Rand der Figur ohne die Umrisslinie
    ink = max(4, solid.shape[1] // 55)
    edge = np.array([(q.min() + ink, q.max() - ink) for q in rows], float)
    return fill[box[1]:box[3], box[0]:box[2]], edge


def sample(view, x, y, clip=True):
    """Farbe der Zeichnung an (x, y); clip: nie ueber den Rand der Figur hinaus."""
    img, edge = view
    if clip:
        row = edge[y.round().astype(int).clip(0, len(edge) - 1)]
        x = np.minimum(np.maximum(x, row[..., 0]), row[..., 1])
    x, y = np.clip(x, 0, img.shape[1] - 1.01), np.clip(y, 0, img.shape[0] - 1.01)
    xi, yi = x.astype(int), y.astype(int)
    fx, fy = (x - xi)[..., None], (y - yi)[..., None]
    return ((img[yi, xi] * (1 - fx) + img[yi, xi + 1] * fx) * (1 - fy) + (img[yi + 1, xi] * (1 - fx) + img[yi + 1, xi + 1] * fx) * fy)


def width_at(y, spec, form):
    """Halbe Breite des Kopfs in Zeile y (Superellipse mit eigener Eckigkeit oben und unten)."""
    _, top, chin, w, wide = spec
    u = np.where(y < wide, (wide - y) / (wide - top), (y - wide) / (chin - wide)).clip(0, 1)
    p = np.where(y < wide, form[0], form[1])
    return w * (1 - u ** p) ** (1 / p)


def smooth(a, lo, hi):
    t = ((a - lo) / (hi - lo)).clip(0, 1)
    return t * t * (3 - 2 * t)


def side_layer(d, t, az):
    """Farbe und Deckkraft der Seitenzeichnung: liegt zwischen Vorder- und Rueckansicht, links gespiegelt."""
    sheet, col, row, xf, xb, top, chin, start, nape, up0, up1 = d["profile"]
    a0, a1, soft = min(1.10, d.get("side", 1.2) - 0.07), 2.20, 0.10
    q = ((np.abs(az) - a0) / (a1 - a0)).clip(0, 1)
    y = np.minimum(top + t * (chin - top) + up0 + (up1 - up0) * q, chin - 5 + (nape - chin + 5) * q ** 1.5)
    img = sample(cut_out(sheet, col, row), xf + (xb - xf) * q, y)
    w = smooth(np.abs(az), a0 - soft, a0 + soft) * (1 - smooth(np.abs(az), a1 - soft, a1 + soft))
    if start:
        w = w * smooth(top + t * (chin - top), start - 16, start + 12)
    return img, w[..., None]


def bake_head(d, front, back):
    v, u = np.mgrid[0:HEAD_H, 0:W].astype(float)
    t, az = (v + 0.5) / HEAD_H, ((u + 0.5) / W * 2 - 1) * np.pi       # 0 = Gesicht
    t = 0.015 + t * 0.965
    out, limits = [], []
    for img, spec, ang in ((front, d["hf"], az), (back, d["hb"], np.where(az > 0, np.pi - az, -np.pi - az))):
        y = spec[1] + t.clip(0.065, 0.975) * (spec[2] - spec[1])       # Scheitel und Kinn: nicht bis in die Umrisslinie
        half = width_at(spec[1] + t * (spec[2] - spec[1]), spec, d["form"]) * 0.94
        x = np.sin(ang.clip(-1.45, 1.45)) * half
        lim = np.full(HEAD_H, d.get("side", 1.12))                     # bis zu diesem Winkel gilt die Zeichnung, dahinter verlaeuft sie flach
        if "ear" in d:                                                # Ohren sind eigene Teile, nicht auf den Kopf malen
            k = spec[3] / d["hf"][3]
            inner, low = 42 * k * (d["hf"][3] / 128), spec[1] + (spec[2] - spec[1]) * 0.36
            top = inner + (spec[3] - inner) * ((y[:, 0] - spec[1]) / (low - spec[1])).clip(0, 1) ** 1.5
            lim = np.minimum(lim, np.arcsin((top / half[:, 0].clip(1)).clip(0, 1)))
        limits.append(lim)
        # von hinten steht die linke Seite der Figur links im Bild, von vorn rechts
        out.append(sample(img, spec[0] + (x if img is front else -x) * 1.0, y))
    full = np.where((np.abs(az) < np.pi / 2)[..., None], out[0], out[1])
    # Seiten: zwischen Vorder- und Rueckansicht weich ueberblenden, Farben kurz vor der Grenze genommen
    cols = lambda a: ((a / np.pi + 1) / 2 * W).round().astype(int).clip(4, W - 5)
    rows = np.arange(HEAD_H)
    for sgn in (1, -1):
        a0, a1 = limits[0], np.pi - limits[1]
        def edge(view, a):
            c = cols(sgn * a)
            q = np.stack([view[rows, c + o] for o in range(-4, 5)]).mean(axis=0)
            pad = np.pad(q, ((5, 5), (0, 0)), mode="edge")
            return np.stack([pad[i:i + HEAD_H] for i in range(11)]).mean(axis=0)
        e0, e1 = edge(out[0], a0 - 0.05), edge(out[1], a1 + 0.05)
        m = smooth(np.abs(az), a0[:, None], a1[:, None])[..., None]
        mid = e0[:, None] * (1 - m) + e1[:, None] * m
        w0 = smooth(np.abs(az), (a0 - 0.10)[:, None], (a0 + 0.03)[:, None])
        w1 = 1 - smooth(np.abs(az), (a1 - 0.03)[:, None], (a1 + 0.10)[:, None])
        w = (np.minimum(w0, w1) * (az * sgn > 0))[..., None]
        full = full * (1 - w) + mid * w
    if "profile" in d:
        img, w = side_layer(d, t, az)
        full = full * (1 - w) + img * w
    return full


def bake_body(d, front, back):
    h = H0 - HEAD_H
    v, u = np.mgrid[0:h, 0:BODY_W].astype(float)
    t, az = (v + 0.5) / h, ((u + 0.5) / BODY_W * 2 - 1) * np.pi
    cx, y0, y1, left, right, paws, inner = d["tf"]
    k = (y1 - y0) / (d["tb"][2] - d["tb"][1])
    y = y0 + t * (y1 - y0) * 0.97
    lo, hi = np.where(y < paws, left, inner), np.where(y < paws, right, inner)
    f = sample(front, cx + np.clip(np.sin(az.clip(-1.5, 1.5)) * d["tb"][3] * k, -lo, hi), y)
    cx, y0, y1, w = d["tb"]
    ang = np.where(az > 0, np.pi - az, -np.pi - az)
    prof = 0.80 + 0.20 * np.sin(t.clip(0, 0.9) / 0.9 * np.pi / 2)
    # die Rueckenzeichnung reicht bis weit an die Seiten; der Schwanz liegt unten rechts davor und bleibt draussen
    bx = (ang / 2.1).clip(-1, 1) * w * prof * 0.90
    by = y0 + t * (y1 - y0) * 0.97
    if "ear" in d:
        bx = np.where((t > 0.80) & (bx < 0), -bx, bx)
    bk = sample(back, cx - bx, by)
    edge = 1.02 + 0.07 * np.abs(((t * 9) % 1) * 2 - 1)                 # Fellkante zackig statt schnurgerade
    m = smooth(np.abs(az), edge - 0.03, edge + 0.03)[..., None]
    return f * (1 - m) + bk * m


def bake_ears(d, front, back):
    out = np.zeros((H0 - HEAD_H, W - BODY_W, 3))
    px = np.array(d["ear"], float)
    x0, y0, x1, y1 = px[:, 0].min() - 3, px[:, 1].min() - 3, px[:, 0].max() + 3, px[:, 1].max() + 3
    v, u = np.mgrid[0:88, 0:80].astype(float)
    x, y = x0 + (u + 0.5) / 80 * (x1 - x0), y0 + (v + 0.5) / 88 * (y1 - y0)
    cx, top, chin, w, _ = d["hf"]
    bcx, btop, bchin, bw, _ = d["hb"]
    kx, ky = bw / w, (bchin - btop) / (chin - top)
    out[:88, :80] = sample(front, x, y, False)
    out[:88, 80:] = sample(front, 2 * cx - x, y, False)
    out[88:, :80] = sample(back, bcx + (x - cx) * kx, btop + (y - top) * ky, False)
    out[88:, 80:] = sample(back, bcx - (x - cx) * kx, btop + (y - top) * ky, False)
    d["earbox"] = (x0, y0, x1, y1)
    return out


def bake_crown(front):
    """Krone der Ente, einmal um den Reif gewickelt: Vorderseite und noch einmal gespiegelt."""
    h = H0 - HEAD_H
    v, u = np.mgrid[0:h, 0:W - BODY_W].astype(float)
    az = ((u + 0.5) / (W - BODY_W) * 2 - 1) * np.pi
    side = np.where(np.abs(az) > np.pi / 2, np.sign(az) * np.pi - az, az)
    y = 28 + (v + 0.5) / h * 112
    half = np.interp(y, [28, 50, 75, 100, 140], [40, 80, 88, 74, 66])
    return sample(front, 133 + np.sin(side) * half * 0.96, y)


def villain(view):
    """Der orange Kater ist der Boesewicht: schraege Lider, Brauen und ein Eckzahn wie in tools/build_orange_villain.py."""
    img, k = view[0], 4
    im = Image.fromarray(img.clip(0, 255).astype(np.uint8)).resize((img.shape[1] * k, img.shape[0] * k), Image.LANCZOS)
    dr = ImageDraw.Draw(im)
    for s, cx in ((1, 78), (-1, 155)):
        out, inn = cx - s * 25, cx + s * 23
        dr.polygon([(q[0] * k, q[1] * k) for q in ((out, 60), (inn, 60), (inn, 89), (out, 75))], fill=(247, 160, 58))
        dr.line([(out * k, 74 * k), (inn * k, 88 * k)], fill=(62, 22, 8), width=int(4.6 * k))
    dr.polygon([(q[0] * k, q[1] * k) for q in ((124, 128), (132, 126), (128.5, 137))], fill=(255, 255, 246), outline=(62, 22, 8))
    return np.asarray(im.resize((img.shape[1], img.shape[0]), Image.LANCZOS)).astype(float), view[1]


def mask(view):
    """Augenmaske des Banditen: dunkles Band mit zwei Loechern, ueber die Zeichnung gelegt."""
    img = view[0].copy()
    y, x = np.mgrid[0:img.shape[0], 0:img.shape[1]].astype(float)
    dx = np.abs(x - 116.5)
    band = (np.abs(y - 90 + dx * 0.10) < 23 - 9 * np.exp(-(dx / 16) ** 2)) & (dx < 104)
    hole = np.zeros_like(band)
    for ex in (78, 155):
        hole |= ((x - ex) / 23) ** 2 + ((y - 90) / 14.5) ** 2 < 1
    m = Image.fromarray(np.where(band & ~hole, 255, 0).astype(np.uint8)).resize((img.shape[1] * 2, img.shape[0] * 2), Image.BICUBIC)
    m = np.asarray(m.resize((img.shape[1], img.shape[0]), Image.LANCZOS)).astype(float)[..., None] / 255
    return img * (1 - m) + np.array([38, 44, 66.0]) * m, view[1]


def red_leather(view):
    """Herr Pinguin im Muay-Thai-Outfit: Brillenband rot statt braun."""
    r, g, b = (view[0][..., i] for i in range(3))
    brown = ((r - b).clip(0, 60) / 60 * ((195 - r) / 25).clip(0, 1) * (g > b))[..., None]
    red = np.stack([(r * 1.45).clip(0, 226), g * 0.36, b * 0.52], axis=-1)
    return view[0] * (1 - brown) + red * brown, view[1]


def bake(did, d, skin=None):
    """Bild eines Fahrers schreiben; skin: Masse des Zweitoutfits, dann kommt der Rumpf aus dessen Blatt."""
    front, back = cut_out(*d["f"]), cut_out(*d["b"])
    if did in SIDES:
        d["profile"] = SIDES[did]
    if did == "orange":
        front = villain(front)
        if skin is not None:
            front = mask(front)
    if did == "peng_m" and skin:
        front, back = red_leather(front), red_leather(back)
    d["size"] = (front[0].shape[1], front[0].shape[0])
    full = np.zeros((H0, W, 3))
    full[:HEAD_H] = bake_head(d, front, back)
    if did == "orange" and skin is not None:                           # Augenmaske: Band laeuft bis zum Hinterkopf herum
        v, u = np.mgrid[0:HEAD_H, 0:W].astype(float)
        off = np.abs(v / HEAD_H - 0.475)
        w = (1 - smooth(off, 0.055, 0.075)) * smooth(np.abs((u + 0.5) / W * 2 - 1) * np.pi, 0.85, 0.95)
        full[:HEAD_H] = full[:HEAD_H] * (1 - w[..., None]) + np.array([38, 44, 66.0]) * w[..., None]
    if skin:
        full[HEAD_H:, :BODY_W] = bake_body(skin, cut_out(f"{did}_skin", 3, 1), cut_out(f"{did}_skin", 0, 0))
    else:
        full[HEAD_H:, :BODY_W] = bake_body(d, front, back)
    full[HEAD_H:, BODY_W:] = bake_ears(d, front, back) if "ear" in d else bake_crown(front) if did == "duck" else full[HEAD_H:HEAD_H + 1, :1]
    im = Image.fromarray(full.clip(0, 255).astype(np.uint8))
    sheet = Image.new("RGB", (W, H0 * 3 // 2), tuple(int(c) for c in full[100, 0]))
    sheet.paste(im, (0, 0))
    sheet.paste(im.resize((W // 2, H0 // 2), Image.BOX), (0, H0))
    sheet.paste(im.resize((W // 4, H0 // 4), Image.BOX), (W // 2, H0))
    sheet.save(GAME / "sprites" / f"k3d_{did}{'' if skin is None else '_skin'}.png")


def lua(v):
    if isinstance(v, (tuple, list)):
        return "{ " + ", ".join(lua(x) for x in v) + " }"
    return f"{v:g}"


def main():
    rows = []
    for did, d in DRIVERS.items():
        bake(did, d)
        keys = [k for k in ("hf", "tb", "tf", "form", "ear", "earbox", "eyes", "size") if k in d]
        rows.append(f"  {did} = {{ " + ", ".join(f"{k} = {lua(d[k])}" for k in keys) + " },")
    for did, d in SKINS.items():
        bake(did, dict(DRIVERS[did]), d)
    bake("orange", dict(DRIVERS["orange"]), {})                        # nur die Augenmaske ist neu
    (GAME / "data" / "kart3d_art.lua").write_text(
        "-- Umrisse der gemalten Fahrer in Bildpunkten, erzeugt von tools/build_kart3d_art.py (dort steht die Bedeutung)\n"
        "return {\n" + "\n".join(rows) + "\n}\n", encoding="utf-8", newline="\n")
    print("fertig:", ", ".join(DRIVERS))


if __name__ == "__main__":
    main()
