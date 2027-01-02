#!/usr/bin/env python3
"""Animationsbilder fuer Lola Kart: drehende Raeder, erhobene Pfoten, geschlossene Augen.

Aufruf:  python tools/build_kart_anim.py     (nach Aenderungen an body_*.png oder drv_*.png), danach gen_raw_sprites.py
Ziel:    sprites/body_<kart><ansicht>_spin.png   zweites Bild der Raeder, wird im Wechsel ueber das Kart gelegt
         sprites/drv_<id>[_skin]_paws.png        erhobene Pfoten von hinten (Jubel)
         sprites/drv_<id>[_skin]_blink.png       geschlossene Augen fuer die Vorderansicht
Alle Bilder sind so gross wie ihr Original (112 x 96) und sonst durchsichtig: gleiche Stelle, gleicher Massstab.
"""
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

SPR = Path(__file__).resolve().parent.parent / "sd_games_examples" / "lola_kart" / "sprites"
W, H = 112, 96

# Radnaben (x, y) in den Ansichten, die Felgen zeigen: { kart: { ansicht: ((nah), (fern)) } }
HUBS = {
    "zoomie":  {"_turn": ((67, 77), (96, 67)), "_drift": ((52, 77), (94, 67)), "_side": ((26, 78), (83, 79))},
    "classic": {"_turn": ((67, 76), (97, 69)), "_drift": ((50, 76), (94, 67)), "_side": ((24, 78), (82, 78))},
    "karton":  {"_turn": ((67, 78), (97, 68)), "_drift": ((55, 77), (99, 68)), "_side": ((24, 79), (83, 79))},
    "buggy":   {"_turn": ((68, 77), (97, 66)), "_drift": ((54, 75), (99, 65)), "_side": ((24, 75), (87, 75))},
    "gokart":  {"_turn": ((71, 80), (101, 56)), "_drift": ((60, 80), (101, 57)), "_side": ((18, 81), (84, 81))},
    "cart":    {"_turn": ((75, 76), (101, 64)), "_drift": ((61, 77), (101, 65)), "_side": ((29, 79), (85, 77))},
    "sauger":  {"_turn": ((69, 81), (98, 63)), "_drift": ((53, 79), (92, 67)), "_side": ((26, 80), (78, 79))},
    "rocket":  {"_turn": ((70, 77), (101, 55)), "_drift": ((57, 78), (103, 60)), "_side": ((27, 78), (83, 78))},
    "boat":    {"_turn": ((69, 80), (100, 69)), "_drift": ((55, 80), (97, 72)), "_side": ((28, 80), (81, 80))},
    "tub":     {"_turn": ((70, 79), (103, 66)), "_drift": ((56, 79), (100, 70)), "_side": ((28, 79), (84, 79))},
}
HUB_R = 7.0

# Augen der Vorderansicht: ((x links, x rechts), y, Radius); Ente und Baby haben ohnehin geschlossene Augen
EYES = {
    "lola": ((43, 56.7), 28, 4), "lola_skin": ((50, 63.7), 32.7, 4),
    "snuggles": ((45.7, 60), 29, 4), "snuggles_skin": ((49, 63.7), 33.3, 4),
    "fox": ((44.7, 57.7), 29.7, 4), "fox_skin": ((50.7, 63.7), 31.7, 4),
    "orange": ((44.3, 58), 25.7, 4), "orange_skin": ((48, 62), 32, 3.4),
    "dobby": ((49.7, 62), 36.3, 5), "dobby_skin": ((50, 62), 36.5, 5),
    "peng_m": ((49.7, 63), 24.7, 3), "peng_m_skin": ((49.7, 62.7), 31, 3),
    "peng_f": ((49.7, 63), 29.3, 3.4), "peng_f_skin": ((51, 63.7), 31.7, 3.4),
    "girl": ((49, 62), 34, 3.4), "girl_skin": ((45.7, 58.3), 34.7, 3.4),
    "boy": ((50, 62.3), 34, 3.4), "boy_skin": ((50.3, 62.7), 34.3, 3.4),
}
LID = {"lola": (120, 104, 86), "snuggles": (150, 156, 166), "fox": (232, 112, 34), "orange": (240, 152, 48),
       "dobby": (214, 222, 232), "peng_m": (246, 246, 250), "peng_f": (246, 246, 250), "girl": (246, 206, 180), "boy": (246, 200, 168)}

# Pfoten von hinten: (Arm, Pfote); beim Kostuem traegt der Arm dessen Farbe
PAWS = {
    "lola": ((112, 96, 78), (250, 248, 244)), "lola_skin": ((236, 236, 240), (236, 128, 52)),
    "snuggles": ((150, 156, 166), (250, 250, 252)), "snuggles_skin": ((36, 36, 42), (240, 240, 244)),
    "fox": ((236, 110, 30), (96, 52, 36)), "fox_skin": ((104, 62, 36), (236, 110, 30)),
    "duck": ((250, 250, 250), (250, 250, 250)), "duck_skin": ((250, 250, 250), (250, 250, 250)),
    "orange": ((240, 146, 42), (252, 186, 96)), "orange_skin": ((240, 146, 42), (252, 186, 96)),
    "baby": ((120, 120, 200), (246, 200, 168)), "baby_skin": ((206, 48, 56), (246, 200, 168)),
    "dobby": ((96, 106, 122), (214, 222, 232)), "dobby_skin": ((96, 106, 122), (250, 196, 40)),
    "peng_m": ((52, 58, 74), (52, 58, 74)), "peng_m_skin": ((52, 58, 74), (214, 40, 44)),
    "peng_f": ((52, 52, 62), (52, 52, 62)), "peng_f_skin": ((52, 52, 62), (236, 72, 132)),
    "girl": ((178, 160, 214), (246, 206, 180)), "girl_skin": ((246, 244, 240), (246, 206, 180)),
    "boy": ((70, 130, 214), (246, 200, 168)), "boy_skin": ((52, 104, 214), (246, 200, 168)),
    "owl": ((46, 48, 58), (150, 110, 78)), "ferret": ((244, 246, 250), (112, 74, 52)), "ferret_skin": ((31, 165, 155), (112, 74, 52)),
    "unicorn": ((255, 207, 74), (116, 84, 164)),
    "fox_skin2": ((255, 214, 72), (106, 58, 38)), "baby_skin2": ((108, 192, 74), (252, 205, 172)),
    "lola_skin2": ((201, 160, 106), (250, 248, 244)), "snuggles_skin2": ((140, 100, 62), (250, 250, 252)),
    "duck_skin2": ((250, 250, 250), (250, 250, 250)), "duck_skin3": ((232, 112, 34), (250, 250, 250)),
    "orange_skin2": ((44, 50, 74), (252, 186, 96)), "dobby_skin2": ((96, 106, 122), (214, 222, 232)),
    "peng_m_skin2": ((226, 78, 40), (52, 58, 74)), "peng_f_skin2": ((44, 38, 54), (52, 52, 62)),
    "girl_skin2": ((74, 44, 134), (246, 206, 180)), "boy_skin2": ((240, 244, 250), (246, 200, 168)),
    "owl_skin": ((52, 78, 140), (150, 110, 78)), "unicorn_skin": ((60, 42, 130), (116, 84, 164)),
}


def load(name):
    return np.array(Image.open(SPR / f"{name}.png").convert("RGBA"))


def tyre_mask(img):
    """Reifen: dunkle, farblose, deckende Flaechen im unteren Teil. Sitze liegen hoeher, Stossstangen sind flach."""
    rgb, a = img[..., :3].astype(int), img[..., 3]
    top = rgb.max(2)
    m = ((a > 200) & (top < 96) & (top - rgb.min(2) < 26)).astype(np.uint8)
    m[:46] = 0
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, np.ones((4, 4), np.uint8))
    n, lab, st, mid = cv2.connectedComponentsWithStats(m)
    out = np.zeros((H, W), bool)
    for j in range(1, n):
        x, y, w, h, area = st[j]
        outer = abs(mid[j][0] - W / 2) > 14
        if area > 70 and h >= 10 and w < 30 and outer and mid[j][1] > 58:
            out |= lab == j
    return out


def refine(img, cx, cy):
    """Nabe genau treffen: der Punkt, um den das Rad am besten zu sich selbst passt."""
    grey = img[..., :3].astype(np.float32).mean(2)
    yy, xx = np.mgrid[-5:6, -5:6]
    best = None
    for dy in np.arange(-2, 2.1, 0.5):
        for dx in np.arange(-2, 2.1, 0.5):
            a = cv2.remap(grey, (cx + dx + xx).astype(np.float32), (cy + dy + yy).astype(np.float32), cv2.INTER_LINEAR)
            err = np.abs(a - a[::-1, ::-1]).mean() + 0.6 * np.hypot(dx, dy)
            if best is None or err < best[0]:
                best = (err, cx + dx, cy + dy)
    return best[1], best[2]


def spin(kart, view):
    img = load(f"body_{kart}{view}")
    out = np.zeros_like(img)
    mask = tyre_mask(img)
    if view != "_side":      # Profil: jede vierte Zeile heller, dazwischen dunkler
        yy = np.mgrid[0:H, 0:W][0]
        tone = np.where(yy % 4 < 2, 34, -14)[..., None]
        rgb = np.clip(img[..., :3].astype(int) + tone, 0, 255).astype(np.uint8)
        out[mask, :3], out[mask, 3] = rgb[mask], 255
    for i, (hx, hy) in enumerate(HUBS[kart].get(view, ())):
        cx, cy = refine(img, hx, hy)
        r = HUB_R if i == 0 or view == "_side" else HUB_R - 1.5
        rot = cv2.warpAffine(img, cv2.getRotationMatrix2D((cx, cy), 36, 1), (W, H), flags=cv2.INTER_LINEAR)
        yy, xx = np.mgrid[0:H, 0:W]
        near = (np.hypot(xx - cx, yy - cy) <= r) & (img[..., 3] > 200) & (rot[..., 3] > 200)
        out[near, :3], out[near, 3] = rot[near, :3], 255
    Image.fromarray(out).save(SPR / f"body_{kart}{view}_spin.png")


def soft(draw_fn, k=6):
    """In k-facher Groesse zeichnen und verkleinern, damit Kanten weich werden."""
    big = Image.new("RGBA", (W * k, H * k), (0, 0, 0, 0))
    draw_fn(ImageDraw.Draw(big), k)
    a = np.array(big).astype(np.float32)
    a[..., :3] *= a[..., 3:] / 255
    a = cv2.resize(a, (W, H), interpolation=cv2.INTER_AREA)
    a[..., :3] /= np.maximum(a[..., 3:] / 255, 1e-3)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def paws(name):
    body = load(f"drv_{name}")[..., 3] > 128
    rows = np.where(body.any(1))[0]
    top, bottom = rows[0], rows[-1]
    sh = round(top + (bottom - top) * 0.66)      # Schulterhoehe
    xs = np.where(body[sh])[0]
    arm, paw = PAWS[name]
    dark = tuple(int(c * 0.38) for c in arm)
    ends = []
    for side, x in ((-1, xs[0] + 3), (1, xs[-1] - 3)):
        x = min(max(x, 34), 78)      # Schweif und Schal zaehlen nicht als Schulter
        ends.append(((x, sh + 1), (x + side * 8, sh - 7), (x + side * 10, sh - 17)))

    def draw(d, k):
        for grow, a, p in ((1.0, dark, dark), (0, arm, paw)):
            for pts in ends:
                q = [(px * k, py * k) for px, py in pts]
                w = (3.0 + grow) * k
                for u, v in zip(q, q[1:]):
                    d.line([u, v], fill=a + (255,), width=round(w * 2))
                for u in q[:2]:
                    d.ellipse([u[0] - w, u[1] - w, u[0] + w, u[1] + w], fill=a + (255,))
                r = (4.1 + grow) * k
                u = q[2]
                d.ellipse([u[0] - r, u[1] - r, u[0] + r, u[1] + r], fill=p + (255,))
    soft(draw).save(SPR / f"drv_{name}_paws.png")


def blink(name):
    (xl, xr), y, r = EYES[name]
    lid = LID[name.replace("_skin", "")]

    def draw(d, k):
        for x in (xl, xr):
            d.ellipse([(x - r) * k, (y - r) * k, (x + r) * k, (y + r) * k], fill=lid + (255,))
            d.arc([(x - r * 0.85) * k, (y - r * 0.9) * k, (x + r * 0.85) * k, (y + r * 0.7) * k], 15, 165,
                  fill=(44, 32, 34, 255), width=round(1.3 * k))
    soft(draw).save(SPR / f"drv_{name}_blink.png")


def main():
    for kart in HUBS:
        for view in ("", "_soft", "_turn", "_drift", "_side"):
            spin(kart, view)
    for name in PAWS:
        paws(name)
    for name in EYES:
        blink(name)
    print(f"{len(HUBS) * 5} Radbilder, {len(PAWS)} Pfotenbilder, {len(EYES)} Augenbilder nach {SPR}")


if __name__ == "__main__":
    main()
