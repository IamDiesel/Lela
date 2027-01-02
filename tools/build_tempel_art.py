#!/usr/bin/env python3
"""Gemaltes fuer Strecke 14 (Schnurrtempel): Panorama mit Nebelbergen. Feste Startwerte, ergibt immer dasselbe Bild."""
import os, sys
import numpy as np
from PIL import Image
OUT = sys.argv[1] if len(sys.argv) > 1 else "."
W, H, S = 512, 128, 2
w, h = W * S, H * S
rng = np.random.default_rng(14)

def noise(per, amp, seed, pw=1.0):
    """periodisches 1D-Rauschen aus Sinuswellen, damit das Panorama rundum passt"""
    r = np.random.default_rng(seed)
    x = np.arange(w) / w * 2 * np.pi
    y = np.zeros(w)
    for k in range(per, per * 12):
        y += np.sin(x * k + r.uniform(0, 6.28)) / (k / per) ** pw * r.uniform(.4, 1)
    return y / np.abs(y).max() * amp

img = np.zeros((h, w, 3), float)
t = np.linspace(0, 1, h)[:, None]
top, mid, low = np.array([62, 150, 222.]), np.array([150, 208, 240.]), np.array([224, 240, 250.])
sky = np.where(t < .45, top + (mid - top) * (t / .45), mid + (low - mid) * np.clip((t - .45) / .3, 0, 1))
img[:] = sky[:, None, :]
yy = np.arange(h)[:, None]
def karst(n, seed, base, amp):
    """steile Karsttuerme"""
    r = np.random.default_rng(seed); x = np.arange(w); y = np.full(w, float(base))
    for _ in range(n):
        c, wd, hh = r.uniform(0, w), r.uniform(16, 52), r.uniform(.3, 1) * amp
        d = np.minimum(np.abs(x - c), w - np.abs(x - c)) / wd
        y = np.minimum(y, base - hh * np.clip(1.12 - d ** 2.0, 0, 1) ** .8)
    return y + noise(18, 2.2, seed + 1, .7)
layers = [(karst(26, 3, 214, 104), (150, 186, 178), .34), (karst(24, 8, 226, 84), (104, 158, 130), .5), (222 - np.abs(noise(9, 26, 21, .9)), (72, 140, 92), .7), (236 - np.abs(noise(24, 14, 33, .5)), (44, 112, 60), 1)]
for n, (line, col, depth) in enumerate(layers):
    m = yy >= line[None, :]
    d = np.clip((yy - line[None, :]) / 60, 0, 1)
    tex = np.repeat(np.repeat(np.random.default_rng(50 + n).uniform(-1, 1, (h // 2, w // 2)), 2, 0), 2, 1)
    stria = noise(60, 1, 70 + n, .3)[None, :]                       # Felsrippen
    c = np.array(col, float)[None, None, :] * (1 + .10 * tex[..., None] * depth + .13 * stria[..., None] * (n < 2))
    if n < 2:                                                      # Moos oben, Fels unten, Nebel am Fuss
        rock = np.array([176, 178, 164.] if n == 0 else [140, 146, 124.])
        f = np.clip((yy - line[None, :] - 10) / 18, 0, 1) * (.5 + .5 * (stria > -.1))
        c = c * (1 - f[..., None] * .55) + rock * f[..., None] * .55
        mist = np.clip((yy - (168 if n == 0 else 190)) / 44, 0, 1)[..., None] * .72
        c = c * (1 - mist) + np.array([222, 238, 232.]) * mist
    img = np.where(m[..., None], c, img)
for x0, y0, y1 in ((118, 150, 214), (410, 142, 206), (822, 156, 214), (640, 160, 210)):      # ferne Wasserfaelle
    for k in range(5): img[y0:y1, x0 + k] = img[y0:y1, x0 + k] * .25 + np.array([238, 248, 252.]) * .75
im = Image.fromarray(np.clip(img, 0, 255).astype("uint8")).resize((W, H), Image.LANCZOS)
im.save(os.path.join(OUT, "pano_track14.png"))
# Landschaft beginnt hier (fuer data/skylines.lua): oberste der Bergkanten
edge = np.min([l[0] for l in layers], axis=0).reshape(W, S).mean(1) / S
print('  ["14"] = "%s",' % "".join("%02x" % int(max(0, min(127, round(v)))) for v in edge))

# ===== Blaetter, Wasserfall, gemalter Wald =====
from PIL import ImageDraw, ImageFilter
import math

def leaf(d, x, y, a, l, wd, col, rib, wrap=None):
    pts = []
    for k in range(9):
        t = k / 8; s = math.sin(t * math.pi) ** .8 * wd
        pts.append((x + math.cos(a) * l * t - math.sin(a) * s, y + math.sin(a) * l * t + math.cos(a) * s))
    for k in range(8, -1, -1):
        t = k / 8; s = -math.sin(t * math.pi) ** .8 * wd
        pts.append((x + math.cos(a) * l * t - math.sin(a) * s, y + math.sin(a) * l * t + math.cos(a) * s))
    for ox in ((0,) if not wrap else (-wrap[0], 0, wrap[0])):
        for oy in ((0,) if not wrap else (-wrap[1], 0, wrap[1])):
            q = [(px + ox, py + oy) for px, py in pts]
            d.polygon(q, fill=col)
            d.line([(x + ox, y + oy), (x + math.cos(a) * l * .9 + ox, y + math.sin(a) * l * .9 + oy)], fill=rib, width=max(1, int(wd / 6)))

def mixc(a, b, t): return tuple(int(max(0, min(255, a[i] + (b[i] - a[i]) * t))) for i in range(3))

r = np.random.default_rng(5)
N = 512
im = Image.new("RGB", (N, N), (16, 52, 30)); d = ImageDraw.Draw(im)
for k in range(520):
    t = k / 520
    c = mixc((22, 74, 38), (96, 178, 66), t * r.uniform(.6, 1.05))
    leaf(d, r.uniform(0, N), r.uniform(0, N), r.uniform(0, 6.28), r.uniform(50, 105), r.uniform(12, 24), c, mixc(c, (190, 230, 130), .35), (N, N))
im.resize((128, 128), Image.LANCZOS).point(lambda v: int(v * .66)).save(os.path.join(OUT, "tex_d14_leaf.png"))    # von unten gesehen: im Schatten

# Wasserfall: senkrechte Straehnen, oben und unten nahtlos
x = np.arange(128); base = np.zeros((128, 128))
for k in range(1, 40):
    base += np.sin(x * 2 * np.pi * k / 128 + r.uniform(0, 6.28))[None, :] * r.uniform(.3, 1) / k ** .45
yy2 = np.arange(128)
for k in range(1, 6):
    for m in range(1, 8): base += (np.sin(yy2 * 2 * np.pi * k / 128 + r.uniform(0, 6.28))[:, None] * np.sin(x * 2 * np.pi * m * 3 / 128 + r.uniform(0, 6.28))[None, :]) * .42 / k ** .5
b = np.clip((base - base.min()) / (base.max() - base.min()), 0, 1) ** .9
col = np.array([96, 170, 206.])[None, None] * (1 - b[..., None]) + np.array([250, 254, 255.])[None, None] * b[..., None]
Image.fromarray(col.astype("uint8")).save(os.path.join(OUT, "tex_d14_fall.png"))

def wall(name, seed, kind):
    """dichter Wald als Bild, links und rechts passend. kind: Wald, Bambus, Bluetenwald"""
    r = np.random.default_rng(seed)
    w, h = 1024, 512
    im = Image.new("RGB", (w, h)); d = ImageDraw.Draw(im)
    for y in range(h):
        t = y / h
        d.line([(0, y), (w, y)], fill=mixc((20, 66, 44), (8, 26, 24), abs(t - .35) * 1.6) if t > .35 else mixc((44, 116, 58), (20, 66, 44), t / .35))
    def both(fn):
        for ox in (-w, 0, w): fn(ox)
    for layer in range(4):
        t = layer / 3
        fog = mixc((52, 110, 88), (0, 0, 0), t)
        n = (22, 15, 10, 6)[layer] * (2 if kind == "bambus" else 1)
        for _ in range(n):
            x, wd = r.uniform(0, w), (7 + 13 * t) * r.uniform(.7, 1.4) * (.55 if kind == "bambus" else 1)
            c = mixc((60, 112, 88), (118, 168, 62) if kind == "bambus" else (112, 84, 62), .25 + .75 * t)
            lean = r.uniform(-26, 26)
            def trunk(ox):
                d.polygon([(x + ox - wd, h), (x + ox + wd, h), (x + ox + wd * .7 + lean, 0), (x + ox - wd * .7 + lean, 0)], fill=c)
                d.polygon([(x + ox - wd, h), (x + ox - wd * .3, h), (x + ox - wd * .2 + lean, 0), (x + ox - wd * .7 + lean, 0)], fill=mixc(c, (220, 220, 150), .22))
                if kind == "bambus":
                    for q in range(0, h, 44): d.line([(x + ox - wd + lean * (1 - q / h), q), (x + ox + wd + lean * (1 - q / h), q)], fill=mixc(c, (20, 50, 20), .55), width=3)
                else: d.polygon([(x + ox - wd * 3.2, h), (x + ox + wd * 3.2, h), (x + ox + wd * .9, h - 90), (x + ox - wd * .9, h - 90)], fill=mixc(c, (30, 24, 20), .2))
            both(trunk)
        for _ in range(150 if layer < 3 else 240):                        # Laub oben, Farn unten
            top = r.uniform() < .55
            y = r.uniform(-20, h * (.42 - .05 * layer)) if top else h - abs(r.normal(0, 46 + 14 * t)) + 12
            x = r.uniform(0, w); a = r.uniform(.6, 2.5) if top else -r.uniform(.5, 2.6)
            c = mixc(mixc((40, 104, 70), (66, 158, 58), t), (150, 214, 84), r.uniform(0, .5) * t)
            c = mixc(c, (12, 40, 26), .35 * (y / h) if top else .1)
            both(lambda ox: leaf(d, x + ox, y, a, r.uniform(1, 1) * (34 + 46 * t), (6 if kind == "bambus" else 11) + 7 * t, c, mixc(c, (210, 240, 150), .3)))
        if layer > 1:
            for _ in range(9):                                            # Lianen
                x, l, s = r.uniform(0, w), r.uniform(.3, .8) * h, r.uniform(-30, 30)
                both(lambda ox: d.line([(x + ox + s * math.sin(q / 9), q * l / 14) for q in range(15)], fill=(92, 150, 66), width=5))
    if kind != "bambus":
        cols = [(250, 104, 160), (255, 190, 70), (196, 120, 246)] if kind == "bluete" else [(255, 120, 90), (255, 214, 90)]
        for _ in range(70 if kind == "bluete" else 22):
            x, y, c, s = r.uniform(0, w), h - abs(r.normal(0, 90)) - 14, cols[int(r.integers(len(cols)))], r.uniform(7, 13)
            def flower(ox):
                for q in range(5): d.ellipse([x + ox + math.cos(q * 1.257) * s - s * .7, y + math.sin(q * 1.257) * s - s * .7, x + ox + math.cos(q * 1.257) * s + s * .7, y + math.sin(q * 1.257) * s + s * .7], fill=c)
                d.ellipse([x + ox - s * .4, y - s * .4, x + ox + s * .4, y + s * .4], fill=(255, 240, 150))
            both(flower)
    for _ in range(3):                                                    # neugierige Katzenaugen im Dunkel
        x, y = r.uniform(80, w - 80), r.uniform(h * .5, h * .72)
        for s in (-1, 1): d.ellipse([x + s * 13 - 7, y - 6, x + s * 13 + 7, y + 6], fill=(236, 226, 96)); d.ellipse([x + s * 13 - 2, y - 6, x + s * 13 + 2, y + 6], fill=(16, 24, 20))
    im.filter(ImageFilter.GaussianBlur(.8)).resize((256, 128), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))

wall("wall_d14_wald", 3, "wald"); wall("wall_d14_bambus", 4, "bambus"); wall("wall_d14_bluete", 6, "bluete")
