#!/usr/bin/env python3
"""Gemaltes fuer Strecke 16 (Miaukyo): Panorama (Skyline, schneebedeckter Berg mit Katzenohren) und Texturen 32x32.

Feste Startwerte, ergibt immer dieselben Bilder. Schreibt nach sprites/ und traegt die Horizontlinie in data/skylines.lua ein.
"""
import os
import re
import numpy as np
from PIL import Image, ImageDraw

GAME = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sd_games_examples", "lola_kart")
SPR = os.path.join(GAME, "sprites")
W, H, S = 512, 128, 2


def pano():
    w, h = W * S, H * S
    rng = np.random.default_rng(16)
    t = np.linspace(0, 1, h)[:, None]
    stops = [(0, (54, 48, 116)), (.35, (112, 78, 150)), (.6, (222, 122, 140)), (.78, (252, 178, 128)), (1, (255, 206, 150))]
    sky = np.zeros((h, 3))
    for k in range(3):
        sky[:, k] = np.interp(t[:, 0], [s[0] for s in stops], [s[1][k] for s in stops])
    img = np.repeat(sky[:, None, :], w, 1)
    edge = np.full(w, h - 1.0)
    x = np.arange(w)
    yy = np.arange(h)[:, None]
    # Der Berg: Fuji-Form, oben Schnee, ganz oben zwei kleine Ohren
    cx, base, top = 300, 214, 92
    d = np.abs(x - cx)
    line = base - (base - top) * np.clip(1 - d / 210, 0, 1) ** 1.55
    line = np.maximum(line, top + 5)
    for e in (-16, 16):
        ear = np.clip(13 - np.abs(x - cx - e) * 1.7, 0, 13)
        line = np.where(ear > 0, np.minimum(line, top + 7 - ear), line)
    m = yy >= line[None, :]
    snow = yy < (top + 34 + 7 * np.sin(x * .32) + 5 * np.sin(x * .71))[None, :]
    col = np.where(snow[..., None], np.array([246, 226, 236.]), np.array([118, 92, 148.]))
    col = col * (1 - .25 * np.clip((x - cx) / 120, 0, 1)[None, :, None])
    fog = np.clip((yy - 150) / 70, 0, 1)[..., None]
    col = col * (1 - fog * .6) + np.array([236, 156, 150.]) * fog * .6
    img = np.where(m[..., None] & (d < 205)[None, :, None], col, img)
    edge = np.where(d < 205, np.minimum(edge, line), edge)
    # Huegel
    hills = 206 - 10 * np.sin(x / w * 2 * np.pi * 3 + 1) - 6 * np.sin(x / w * 2 * np.pi * 7)
    img = np.where((yy >= hills[None, :])[..., None], np.array([104, 78, 134.]), img)
    edge = np.minimum(edge, hills)
    im = Image.fromarray(np.clip(img, 0, 255).astype("uint8"))
    dr = ImageDraw.Draw(im)
    lit = [(255, 214, 130), (255, 240, 190), (150, 226, 255), (255, 150, 200)]
    for lay, (body, lo, hi, dens) in enumerate([((86, 70, 126), 20, 76, .16), ((52, 46, 92), 12, 62, .30)]):
        p = 0
        while p < w:
            bw = int(rng.integers(14, 34))
            far = min(abs(p - cx), w - abs(p - cx))
            bh = int(rng.integers(lo, hi) * (.45 if far < 150 and lay == 0 else .8 if far < 150 else 1))
            y0 = 222 - bh + lay * 6
            x1 = min(w, p + bw)
            dr.rectangle([p, y0, x1 - 1, h], fill=body)
            if rng.random() < .28:                                       # Dachohren
                dr.polygon([(p, y0), (p + 2, y0 - 7), (p + 7, y0)], fill=body)
                dr.polygon([(x1 - 1, y0), (x1 - 3, y0 - 7), (x1 - 8, y0)], fill=body)
            edge[p:x1] = np.minimum(edge[p:x1], y0)
            for wy in range(y0 + 4, 236, 5):
                for wx in range(p + 3, x1 - 3, 5):
                    if rng.random() < dens:
                        dr.rectangle([wx, wy, wx + 1, wy + 1], fill=lit[int(rng.integers(0, 4))] if lay else (224, 160, 160))
            p = x1 + int(rng.integers(0, 5))
    dr.rectangle([0, 238, w, h], fill=(44, 48, 72))
    im = im.resize((W, H), Image.LANCZOS)
    im.save(os.path.join(SPR, "pano_track16.png"))
    top = np.clip(np.floor(edge.reshape(W, S).min(1) / S), 0, 127).astype(int)
    line = '  ["16"] = "%s",' % "".join("%02x" % v for v in top)
    path = os.path.join(GAME, "data", "skylines.lua")
    src = re.sub(r'  \["16"\] = "[0-9a-f]*",\n', "", open(path, encoding="utf-8").read())
    at = src.rindex("}")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(src[:at] + line + "\n" + src[at:])
    return im


def tex(name, f):
    a = np.zeros((32, 32, 3), float)
    f(a, np.random.default_rng(sum(map(ord, name))))
    Image.fromarray(np.clip(a, 0, 255).astype("uint8")).save(os.path.join(SPR, f"tex_t16_{name}.png"))


def grain(base, amp):
    def f(a, r):
        a[:] = base
        n = r.normal(0, amp, (32, 32, 1))
        a += n + .6 * np.roll(n, 1, 0)
    return f


def pave(a, r):
    grain((152, 154, 172), 4)(a, r)
    a[::16] *= .78
    for y in range(0, 32, 16):
        a[y:y + 16, (y // 16 * 8) % 32::16] *= .8


def facade(wall, lit, dark, w, h, share):
    """Fensterraster: Zellen w x h, Anteil share ist erleuchtet"""
    def f(a, r):
        a[:] = wall
        for y in range(0, 32, h):
            a[y] = np.array(wall) * 1.18                                 # Geschossdecke
            for x in range(0, 32, w):
                on = r.random() < share
                c = np.array(lit[int(r.integers(0, len(lit)))] if on else dark, float)
                a[y + 2:y + h - 1, x + 1:x + w - 1] = c
                if on and r.random() < .35:                              # Katze am Fenster
                    cx = x + w // 2
                    a[y + h - 4:y + h - 1, cx - 1:cx + 1] = (40, 32, 56)
                    a[y + h - 5, cx - 1] = (40, 32, 56)
    return f


def dach(a, r):                                                          # Ziegelreihen
    for y in range(32):
        for x in range(32):
            k = (x + (y // 8 % 2) * 4) % 8
            a[y, x] = np.array([70, 82, 120]) * (.72 + .30 * (y % 8) / 7 + .12 * (1 - abs(k - 3.5) / 3.5)) * (.7 if y % 8 == 0 else 1)


def werbung(a, r):                                                       # Leuchtreklame aus der Ferne
    cols = [(255, 96, 176), (70, 224, 255), (255, 220, 80), (150, 255, 120), (255, 140, 60)]
    a[:] = (30, 24, 52)
    k = 0
    for y in range(1, 24, 10):
        x = 1
        while x < 30:
            w = int(r.integers(6, 13))
            w = min(w, 31 - x)
            c = cols[k % 5]
            k += 1
            a[y:y + 8, x:x + w] = c
            if w > 5:
                for q in range(x + 2, x + w - 1, 3):
                    a[y + 2:y + 6, q:q + 1] = (255, 255, 250)
                    a[min(31, y + int(r.integers(2, 6))), q:q + 2] = (255, 255, 250)
            x += w + 1


if __name__ == "__main__":
    pano()
    tex("road", grain((92, 92, 112), 5))
    tex("pave", pave)
    tex("fac_a", facade((44, 46, 84), [(255, 222, 140), (255, 238, 190), (250, 190, 120)], (32, 36, 70), 8, 8, .58))
    tex("fac_b", facade((70, 52, 88), [(150, 226, 250), (210, 240, 255), (255, 176, 214)], (46, 38, 70), 16, 8, .62))
    tex("dach", dach)
    tex("werbung", werbung)
