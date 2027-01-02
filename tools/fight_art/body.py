"""Die Figuren: Gesicht aus dem Spiel (drv_<id>_front_turn.png), Koerper als beweglicher Comic-Koerper.

pose(...) in poses.py sagt, wo Haende und Fuesse sind; Knie und Ellbogen rechnet joint() aus.
"""
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

from .draw import Sheet, S, curve, darker, ellipse, rot, tube
from .things import SS, thing

SPR = Path(__file__).resolve().parents[2] / "sd_games_examples" / "lola_kart" / "sprites"
WHITE, SKIN = (255, 252, 246), (253, 206, 170)

# Kopf: Umriss im Quellbild, Punkt am Hals (dort sitzt der Kopf auf), Einheiten je Bildpunkt
HEADS = {
    "lola": ([(36, 8), (74, 8), (71, 34), (67, 40), (61, 43), (52, 43), (46, 42), (41, 39), (37, 34)], (54, 42), 1.42),
    "snuggles": ([(36, 8), (74, 8), (71, 34), (67, 40), (61, 43), (52, 43), (46, 41), (41, 39), (37, 34)], (54, 42), 1.42),
    "fox": ([(36, 8), (72, 8), (70, 35), (64, 42), (58, 45), (53, 44.5), (47, 42), (42, 39.5), (36, 34)], (53, 42), 1.40),
    "duck": ([(38, 6), (66, 6), (66, 42), (62, 46), (56, 47.5), (46, 47.5), (40, 45), (37, 40), (37, 30)], (51, 46), 1.32),
    "orange": ([(36, 8), (74, 8), (71, 32), (67, 37), (62, 39.5), (55, 40), (46, 39), (41, 36.5), (37, 32)], (54, 39), 1.46),
    "baby": ([(30, 8), (66, 8), (64, 38), (61, 43), (56, 47), (50, 47.5), (44, 45), (40, 42.5), (33, 41), (31, 30)], (51, 45), 1.36),
    "peng_m": ([(31, 8), (68, 8), (67, 33), (63, 37.5), (53, 39), (43, 38), (36, 36), (32, 30)], (50, 37), 1.44),
    "peng_f": ([(32, 8), (66, 8), (65, 32), (62, 37), (52, 39.5), (42, 38), (36, 36), (33, 30)], (49, 37), 1.44),
    "girl": ([(28, 6), (74, 6), (74, 38), (68, 41), (62, 43), (56, 43), (50, 41), (47, 41), (45, 50), (36, 51), (28, 44)], (57, 41), 1.38),
    "boy": ([(30, 8), (70, 8), (66, 35), (62, 41), (57, 44.5), (50, 44.5), (44, 42), (38, 40), (31, 32)], (52, 42), 1.42),
    "owl": ([(36, 7), (70, 7), (70, 34), (66, 39.5), (60, 42.3), (52, 42.8), (45, 41.5), (40, 38), (36, 32)], (53, 41), 1.44),
    "unicorn": ([(33, 4), (73, 4), (72, 34), (67, 40.5), (62, 42.6), (53, 42.6), (46, 41), (43, 46), (41, 48.5), (38, 47), (34, 32)], (54, 41), 1.44),
    "ferret": ([(38, 6), (67, 6), (67, 31), (64, 33.6), (60, 35.4), (52, 35.6), (45, 34.2), (41, 32), (38, 29)], (52, 34.5), 1.62),
    "ferret_skin": ([(38, 6), (69, 6), (69, 28), (66, 33.5), (62.5, 36.6), (52, 37), (46, 36.4), (42, 33.5), (38, 29)], (53, 35.5), 1.62),
    "dobby": ([(20, 20), (90, 20), (90, 70), (20, 70)], (51, 52), 1.75),
}

# Farben und Bauart. arm / leg: Farbe oben, Farbe unten; hand, foot: Pfote, Schuh oder Latschen
LOOK = {
    "lola": dict(fur=(132, 110, 92), dark=(84, 66, 56), belly=WHITE, hand=WHITE, tip=(70, 54, 48), tail="cat"),
    "snuggles": dict(fur=(156, 163, 178), dark=(108, 114, 134), belly=WHITE, hand=WHITE, tip=WHITE, tail="cat", scarf=(48, 128, 214), shorts=((58, 60, 88), (58, 60, 88)), leg=(58, 60, 88), sock=(250, 250, 252), foot=(44, 40, 54), slim=False),
    "fox": dict(fur=(240, 112, 40), dark=(206, 82, 22), belly=(255, 240, 220), hand=(222, 44, 56), glove=True, sock=(110, 48, 30), foot=(110, 48, 30), tail="fox", scarf=(62, 160, 62), shorts=((44, 42, 66), (255, 206, 54))),
    "duck": dict(fur=(255, 253, 246), dark=(214, 212, 214), belly=(255, 253, 246), hand=(255, 253, 246), tail="duck", bird=True, wide=1.12),
    "orange": dict(fur=(246, 156, 56), dark=(206, 104, 28), belly=(255, 214, 150), hand=(255, 178, 84), tip=(255, 214, 150), tail="cat", collar=(196, 40, 40), wide=1.16),
    "baby": dict(fur=(158, 132, 206), dark=(126, 100, 180), belly=None, hand=SKIN, fore=SKIN, foot=SKIN),
    "peng_m": dict(fur=(58, 64, 82), dark=(40, 44, 60), belly=WHITE, hand=(58, 64, 82), foot=(250, 156, 40), wide=1.18, flipper=True, bow=(44, 120, 214), shorts=((206, 40, 52), (255, 206, 54))),
    "peng_f": dict(fur=(58, 58, 74), dark=(40, 40, 54), belly=WHITE, hand=(58, 58, 74), foot=(250, 156, 40), wide=1.12, flipper=True, stripes=((36, 158, 142), (244, 112, 140)), shorts=((240, 92, 140), (255, 255, 255))),
    "girl": dict(fur=(140, 212, 196), dark=(104, 180, 166), belly=None, arm=(196, 164, 220), hand=SKIN, leg=(70, 62, 98), foot=(250, 250, 250), skirt=(74, 96, 140), sash=(40, 38, 54)),
    "boy": dict(fur=(250, 250, 252), dark=(40, 104, 208), belly=None, arm=(40, 104, 208), fore=SKIN, hand=SKIN, leg=SKIN, sock=(250, 250, 252), foot=(40, 60, 120), jersey=True, pants=(250, 250, 252)),
    "owl": dict(fur=(46, 48, 58), dark=(30, 31, 38), belly=None, arm=(141, 103, 72), hand=(141, 103, 72), bird=True, sleeve=(46, 48, 58), wide=1.1, lanyard=(123, 210, 62)),
    "unicorn": dict(fur=(84, 130, 200), dark=(54, 92, 160), belly=None, arm=(255, 207, 74), fore=(253, 246, 251), hand=(126, 94, 176), leg=(84, 130, 200), sock=(253, 246, 251), foot=(126, 94, 176), tail="fox", brush=(255, 143, 192), brushtip=(95, 207, 214), slim=False),
    "ferret": dict(fur=(244, 246, 250), dark=(200, 208, 224), belly=None, hand=(107, 70, 48), leg=(59, 66, 84), foot=(38, 42, 56), tail="fox", brush=(243, 224, 194), brushtip=(107, 70, 48), scarf=(40, 112, 198), wide=0.90, long=25),
    # Kostuem Formel 1: Rennanzug mit Startbrett und Zielflaggen-Guertel, Handschuhe hat es keine, damit die Pfoten bleiben
    "ferret_skin": dict(fur=(31, 165, 155), dark=(16, 120, 114), belly=None, hand=(107, 70, 48), leg=(31, 165, 155), sock=(255, 206, 54), foot=(38, 42, 56), tail="fox", brush=(243, 224, 194), brushtip=(107, 70, 48), wide=0.90, long=25),
    "dobby": dict(fur=(196, 204, 216), dark=(120, 130, 148), hand=(84, 92, 112)),
}

_heads = {}


def head_image(d):
    """Kopf freigestellt, vergroessert, mit Comic-Rand. Liefert Bild, Einheiten je Bildpunkt und Halspunkt (Anteile)."""
    if d in _heads:
        return _heads[d]
    outline, neck, unit = HEADS[d]
    src = Image.open(SPR / f"drv_{d}_front_turn.png").convert("RGBA")
    k = 9
    big = src.resize((src.width * k, src.height * k), Image.BICUBIC)
    cut = Image.new("L", big.size, 0)
    ImageDraw.Draw(cut).polygon([(x * k, y * k) for x, y in outline], fill=255)
    cut = cut.filter(ImageFilter.GaussianBlur(k * 0.8)).point(lambda v: 255 if v > 127 else 0)
    alpha = big.getchannel("A").filter(ImageFilter.GaussianBlur(k * 0.45)).point(lambda v: max(0, min(255, (v - 100) * 5)))
    alpha = Image.composite(alpha, Image.new("L", big.size, 0), cut)
    solid = src.copy(); solid.putalpha(255)
    big = big.filter(ImageFilter.UnsharpMask(k * 0.9, 90, 2))
    big.putalpha(alpha)
    e = round(1.3 / unit * k)
    ink = alpha.filter(ImageFilter.GaussianBlur(e * 0.62)).point(lambda v: max(0, min(255, (v - 22) * 7)))
    out = Image.new("RGBA", big.size, (46, 34, 40, 0)); out.putalpha(ink)
    out.alpha_composite(big)
    box = out.getchannel("A").getbbox()
    out = out.crop(box)
    _heads[d] = out, unit / k, ((neck[0] * k - box[0]) / out.width, (neck[1] * k - box[1]) / out.height)
    return _heads[d]


def joint(a, b, l1, l2, bend):
    """Knie oder Ellbogen zwischen a und b. Reicht die Laenge nicht, wird das Glied gestreckt (Comic!)."""
    dx, dy = b[0] - a[0], b[1] - a[1]
    d = max(0.01, math.hypot(dx, dy))
    if d >= l1 + l2:
        k = l1 / (l1 + l2)
        return a[0] + dx * k, a[1] + dy * k
    d2 = max(d, abs(l1 - l2) + 0.01)
    x = (l1 * l1 - l2 * l2 + d2 * d2) / (2 * d2)
    h = math.sqrt(max(0, l1 * l1 - x * x)) * bend
    return a[0] + dx / d * x - dy / d * h, a[1] + dy / d * x + dx / d * h


def along(a, b, t):
    return a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t


def bands(a, b, col, ts, r=7, w=1.5):
    """Tigerstreifen quer ueber ein Glied"""
    d = math.hypot(b[0] - a[0], b[1] - a[1]) or 1
    nx, ny = -(b[1] - a[1]) / d, (b[0] - a[0]) / d
    out = []
    for t in ts:
        x, y = along(a, b, t)
        out += tube([(x - nx * r, y - ny * r), (x + nx * 0.5, y + ny * 0.5)], [w, w * 0.4])
    return [(out, col)]


def rings(path, gap, r, w, first=0.0, last=0.0):
    """Ringel quer zum Schlauch, alle gap Einheiten einer"""
    out, way, nxt = [], 0.0, first
    total = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(path, path[1:]))
    for a, b in zip(path, path[1:]):
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        while d and nxt <= way + d and nxt < total - last:
            x, y = along(a, b, (nxt - way) / d)
            ux, uy = (b[0] - a[0]) / d, (b[1] - a[1]) / d
            out.append([(x - uy * r, y + ux * r), (x - uy * r + ux * w, y + ux * r + uy * w), (x + uy * r + ux * w, y - ux * r + uy * w), (x + uy * r, y - ux * r)])
            nxt += gap
        way += d
    return out


class Body:
    def __init__(self, name, pose):
        self.n, self.p, self.look = name, pose, LOOK[name]
        self.sh = Sheet()
        self.wide = self.look.get("wide", 1.0)

    # ----- Glieder -----

    def arm(self, root, hand, bend, back, kind):
        L, sh = self.look, self.sh
        elbow = joint(root, hand, 13, 12, bend)
        top = L.get("arm", L["fur"])
        low = L.get("fore", top)
        k = 0.9 if back else 1
        tone = (lambda c: darker(c, k)) if back else (lambda c: c)
        if L.get("flipper"):                                    # Flosse: breit, laeuft spitz zu
            sh.part(tube(curve([root, elbow, hand], 8), [5.6 - 2.2 * i / 16 for i in range(17)]), tone(top))
            return elbow
        if L.get("bird"):                                       # Fluegel mit drei Federn am Ende
            a = math.atan2(hand[1] - elbow[1], hand[0] - elbow[0])
            tips = [t for o in (-0.55, 0, 0.55) for t in tube([hand, (hand[0] + math.cos(a + o) * 6, hand[1] + math.sin(a + o) * 6)], [3.4, 2.2])]
            sh.part(tube([root, elbow, hand], [5.6, 5.4, 4.6]) + tips, tone(top))
            if L.get("sleeve"):                                 # kurzer Shirtaermel
                sh.part(tube([root, along(root, elbow, 0.8)], [6.6, 7.0]), tone(L["sleeve"]))
            return elbow
        marks = bands(root, elbow, tone(L["dark"]), (0.5, 0.85)) + bands(elbow, hand, tone(L["dark"]), (0.35,)) if L.get("tail") == "cat" else []
        sh.part(tube([root, elbow, hand], [4.9, 4.4, 3.9]), tone(top), marks)
        if low != top:                                          # Aermel endet am Ellbogen
            sh.part(tube([along(elbow, hand, 0.12), hand], [3.8, 3.5]), tone(low))
            sh.part(tube([along(root, elbow, 0.2), along(root, elbow, 0.95)], [5.0, 5.2]), tone(top))
        self.hand(hand, elbow, tone(L["hand"]), kind)
        return elbow

    def hand(self, at, frm, col, kind):
        sh, L = self.sh, self.look
        a = math.degrees(math.atan2(at[1] - frm[1], at[0] - frm[0]))
        r = 6.6 if L.get("glove") else 5.2
        if L.get("glove"):                                      # Boxhandschuh mit weissem Bund
            sh.part(tube([along(frm, at, 0.6), along(frm, at, 0.85)], [4.8, 5]), (255, 255, 255))
            t = rot(1, 5.2, a)
            sh.part([ellipse(at[0], at[1], r * 1.12, r, a), ellipse(at[0] + t[0], at[1] + t[1], 3.4, 2.6, a)], col, [([ellipse(at[0] - 2, at[1] + 3, 2, 1.2, a)], (255, 150, 156))])
            return
        if kind == "claw":
            for o in (-28, 0, 28):
                x, y = rot(r + 6.5, 0, a + o); u, v = rot(r - 1, 1.8, a + o); s, t = rot(r - 1, -1.8, a + o)
                sh.part([[(at[0] + x, at[1] + y), (at[0] + u, at[1] + v), (at[0] + s, at[1] + t)]], (255, 255, 255), edge=0.9, shade=0)
        sh.part([ellipse(at[0], at[1], r * 1.08, r, a)], col)
        for o in (-1.7, 1.7):                                   # Zehen bzw. Finger
            x, y = rot(r * 0.55, o, a); u, v = rot(r * 1.0, o * 1.1, a)
            sh.lines([[(at[0] + x, at[1] + y), (at[0] + u, at[1] + v)]], 0.8)

    def leg(self, root, foot, bend, deg, back):
        L, sh = self.look, self.sh
        tone = (lambda c: darker(c, 0.86)) if back else (lambda c: c)
        d = math.radians(deg)
        ankle = (foot[0] - math.sin(d) * 3.6 - math.cos(d) * 1.5, foot[1] + math.cos(d) * 3.6 - math.sin(d) * 1.5)
        knee = joint(root, ankle, 13.5, 13, bend)
        heel = foot[0] - math.sin(d) * 2.6, foot[1] + math.cos(d) * 2.6
        if L.get("bird"):                                       # duenne Beine, Schwimmfuesse
            sh.part(tube([root, knee, ankle], [3.4, 2.2, 1.9]), tone((250, 156, 40)), shade=1)
            self.web(heel, deg, tone((250, 156, 40)))
            return
        col = L.get("leg", L["fur"])
        marks = bands(root, knee, tone(L["dark"]), (0.7,), 9) + bands(knee, ankle, tone(L["dark"]), (0.3, 0.7), 8) if L.get("tail") == "cat" and not L.get("leg") else []
        fat = 1.12 if L.get("flipper") else 0.86 if L.get("leg") and L.get("slim", True) else 1
        sh.part(tube([root, knee, ankle], [6.6 * fat, 5.3 * fat, 4.5 * fat]), tone(col), marks)
        if L.get("sock"):
            sh.part(tube([along(knee, ankle, 0.3), ankle], [4.9 * fat, 4.6 * fat]), tone(L["sock"]))
        if L.get("shorts") or L.get("pants"):
            c, trim = L["shorts"] if L.get("shorts") else (L["pants"], (40, 104, 208))
            hem = bands(root, knee, tone(trim), (1.0,), 10, 1.5)[0][0] + bands(knee, root, tone(trim), (0.0,), 10, 1.5)[0][0]
            sh.part(tube([root, along(root, knee, 0.55)], [7.6 * fat, 7.4 * fat]), tone(c), [(hem, tone(trim))])
        if L.get("flipper"):
            self.web(heel, deg, tone(L["foot"]))
            return
        fx, fy = rot(3.0, 0, deg)
        c = tone(L.get("foot", L["hand"]))
        shape = [ellipse(heel[0] + fx, heel[1] + fy, 7.6, 4.3, deg), ellipse(heel[0] - fx * 0.7, heel[1] - fy * 0.7 + 0.4, 4.4, 4.2, deg)]
        shoe = L.get("leg")
        sole = [([[tuple(map(sum, zip(heel, rot(x, y, deg)))) for x, y in ((-10, -5), (14, -5), (14, -2.4), (-10, -2.4))]], (240, 120, 160) if self.n == "girl" else (255, 255, 255))] if shoe else []
        sh.part(shape, c, sole)
        if not shoe:
            for o in (-1.4, 1.5):
                u, v = rot(7.6, o, deg); s, t = rot(10, o, deg)
                sh.lines([[(heel[0] + u, heel[1] + v), (heel[0] + s, heel[1] + t)]], 0.8)

    def web(self, heel, deg, col):
        pts = [(-5, -2), (-4, 2.4), (3, 3), (11.5, 0.6), (13, -2.2), (9.5, -1.5), (8, -2.8), (4.5, -1.8), (2, -2.8)]
        self.sh.part([[tuple(map(sum, zip(heel, rot(x, y, deg)))) for x, y in pts]], col, shade=1.2)

    # ----- Rumpf -----

    def tail(self, hip):
        kind, L, sh, p = self.look.get("tail"), self.look, self.sh, self.p
        if p.get("tailpath"):
            path = curve([(hip[0], hip[1])] + p["tailpath"], 10)
        else:
            w = p.get("tail", 0)
            path = curve([(hip[0] - 5, hip[1] - 1), (hip[0] - 18, hip[1] - 5 + w * 0.2), (hip[0] - 27, hip[1] + 7 + w * 0.6), (hip[0] - 25 - w * 0.3, hip[1] + 21 + w)], 10)
        m = len(path)
        if kind == "cat":
            sh.part(tube(path, [4.4 - 0.6 * i / m for i in range(m)]), L["fur"], [(rings(path, 7.5, 7, 3, 6, 9), L["dark"]), (tube(path[-6:], [6] * 6), L["tip"])])
        elif kind == "fox":
            rad = [3.6 + 6.4 * math.sin(math.pi * min(1, (i / m) * 1.02) ** 1.5) for i in range(m)]
            tip = 5 if L.get("brush") else 10
            sh.part(tube(path, rad), L.get("brush", L["fur"]), [(tube(path[-tip:], [12] * tip), L.get("brushtip", (255, 246, 232)))])
        elif kind == "duck":
            sh.part([[(hip[0] - 6, hip[1] + 8), (hip[0] - 21, hip[1] + 12), (hip[0] - 17, hip[1] + 4), (hip[0] - 20, hip[1] - 1), (hip[0] - 5, hip[1] - 6)]], L["fur"])

    def torso(self, hip, chest):
        L, sh, w = self.look, self.sh, self.wide
        if L.get("skirt"):
            dx = chest[0] - hip[0]
            sh.part([[(hip[0] - 8, hip[1] + 5), (hip[0] + 8, hip[1] + 5), (hip[0] + 14 - dx * 0.2, hip[1] - 9), (hip[0] - 14 - dx * 0.2, hip[1] - 9)]], L["skirt"])
        slim = L.get("leg") and L.get("slim", True)
        rh, rc = (9.6 if slim else 11.4) * w, (9.0 if slim else 9.6) * w
        shape = tube([hip, along(hip, chest, 0.5), chest], [rh, (rh + rc) / 2 * 1.02, rc])
        marks = []
        fx, fy = rot(1, 0, math.degrees(math.atan2(chest[1] - hip[1], chest[0] - hip[0])) - 90)
        if L.get("belly"):
            b = 5.4 * w
            marks.append((tube([(hip[0] + fx * b, hip[1] + fy * b - 1), (chest[0] + fx * b, chest[1] + fy * b)], [rh * 0.78, rc * 0.72]), L["belly"]))
        if L.get("tail") == "cat":
            back = (hip[0] - fx * rh, hip[1] - fy * rh), (chest[0] - fx * rc, chest[1] - fy * rc)
            for t in (0.15, 0.5, 0.85):
                x, y = along(*back, t)
                marks.append((tube([(x, y), (x + fx * 7, y + fy * 7 - 1)], [1.7, 0.5]), L["dark"]))
        if L.get("jersey"):
            for o in (-6, 0.5, 7):
                marks.append((tube([(hip[0] + fx * o, hip[1] + fy * o - 9), (chest[0] + fx * o, chest[1] + fy * o + 9)], [1.7, 1.7]), L["dark"]))
        if self.n == "girl":                                    # Bauchtasche
            x, y = along(hip, chest, 0.2)
            marks.append(([ellipse(x + 4, y, 6.5, 4.2)], (196, 164, 220)))
        if self.n == "owl":                                     # Bandlogo: Eulengesicht mit roten Augen
            x, y = along(hip, chest, 0.42)
            marks += [([ellipse(x + 5, y, 4.6, 5.2)], (233, 226, 210)), ([ellipse(x + 3.2, y + 0.8, 1.5, 1.6), ellipse(x + 7, y + 0.8, 1.5, 1.6)], (200, 34, 54))]
        if self.n == "unicorn":                                 # gelbes Shirt unter dem Latz, Tasche, bunte Handabdruecke
            x, y = along(hip, chest, 0.62)
            marks += [([ellipse(x, y + 13, 20, 9)], (255, 207, 74)), (tube([(x + 1, y + 2), (x + 2, y + 16)], [1.8, 1.8]), (54, 92, 160)),
                      ([ellipse(hip[0] + 6, hip[1] + 3, 5, 4.4)], (124, 166, 226)), ([ellipse(hip[0] + 6, hip[1] + 4, 2.6, 1.7)], (255, 246, 214)), ([ellipse(hip[0] - 6, hip[1] - 1, 2.6, 2.8)], (255, 143, 192))]
        if self.n == "ferret":                                  # offener Kittel, darunter der Pulli mit Stromlinie
            x, y = along(hip, chest, 0.5)
            marks += [(tube([(hip[0] + fx * 5, hip[1] + fy * 5 - 9), (chest[0] + fx * 5, chest[1] + fy * 5 + 8)], [4.2, 5.2]), (31, 165, 155)), (tube([(x + 1, y - 1), (x + 5, y + 1.5), (x + 10, y - 1)], [1.2, 1.2, 1.2]), (244, 251, 255))]
        if self.n == "ferret_skin":                             # Startbrett auf der Brust, Guertel im Karomuster der Zielflagge
            x, y = along(hip, chest, 0.72)
            marks += [([[(x + 0.5, y - 4), (x + 12, y - 3), (x + 12, y + 4.4), (x + 0.5, y + 4)]], (255, 255, 255)), (tube([(x + 2.5, y + 1.7), (x + 10, y + 1.8)], [0.7, 0.7]), (40, 60, 150)), (tube([(x + 2.5, y - 1.2), (x + 10, y - 1)], [1.2, 1.2]), (222, 44, 56))]
            x, y = along(hip, chest, 0.14)
            marks.append((tube([(x - 14, y), (x + 14, y)], [2.8, 2.8]), (250, 250, 252)))
            marks.append(([[(x - 12 + 2.8 * i, y - 2.8 * (i % 2)), (x - 9.2 + 2.8 * i, y - 2.8 * (i % 2)), (x - 9.2 + 2.8 * i, y + 2.8 - 2.8 * (i % 2)), (x - 12 + 2.8 * i, y + 2.8 - 2.8 * (i % 2))] for i in range(9)], (34, 34, 44)))
            marks.append(([ellipse(x + 6.5, y, 2.6, 2.6)], (255, 190, 40)))
        if self.n == "baby":                                    # Knopfleiste
            marks += [([ellipse(*along((hip[0] + 5, hip[1]), (chest[0] + 5, chest[1]), t), 1.1, 1.1)], (236, 226, 255)) for t in (0.1, 0.45, 0.8)]
        if L.get("shorts") or L.get("pants"):
            c, trim = L["shorts"] if L.get("shorts") else (L["pants"], (40, 104, 208))
            up, k = along(hip, chest, 0.12), rh * 1.6
            low = [[(up[0] - fx * k, up[1] - fy * k), (up[0] + fx * k, up[1] + fy * k), (up[0] + fx * k + fy * 40, up[1] + fy * k - fx * 40), (up[0] - fx * k + fy * 40, up[1] - fy * k - fx * 40)]]
            band = tube([(up[0] - fx * k, up[1] - fy * k), (up[0] + fx * k, up[1] + fy * k)], [1.7, 1.7])
            sh.part(shape, L["fur"], marks + [(low, c), (band, trim)])
        else:
            sh.part(shape, L["fur"], marks)
        if L.get("sash"):
            x, y = along(hip, chest, 0.02)
            sh.part(tube([(x - 9, y + 3), (x + 9, y + 3)], [2.3, 2.3]), L["sash"], shade=0.8)
            k = self.p.get("tail", 0)
            for o in (0, 4):
                sh.part(tube([(x - 8, y + 3), (x - 15 - k * 0.3, y - 1 - o + k * 0.3), (x - 20 - k * 0.4, y - 8 - o + k * 0.7)], [1.8, 1.7, 1.9]), L["sash"], shade=0)

    def neck(self, chest):
        """Halsband, Halstuch, Fliege und Schal; kommt nach dem Kopf."""
        L, sh, (x, y) = self.look, self.sh, chest
        y += 7.5
        if L.get("collar"):
            sh.part(tube([(x - 8, y), (x + 1, y - 2.4), (x + 10, y - 0.6)], [1.8, 1.8, 1.8]), L["collar"], shade=0.7)
            sh.part([ellipse(x + 4, y - 5, 2.4, 2.4)], (255, 206, 54), shade=0.7)
        if L.get("lanyard"):                                    # Schluesselband mit USB-Stick
            sh.lines([[(x - 7, y - 1), (x + 3, y - 7), (x + 10, y - 1)]], 1.6, L["lanyard"])
            sh.part([[(x + 1, y - 6), (x + 5, y - 6), (x + 5, y - 13), (x + 1, y - 13)]], L["lanyard"], shade=0.6)
        if L.get("scarf"):
            k = self.p.get("tail", 0)
            sh.part([[(x - 9, y + 1), (x - 21 - k * 0.2, y + 4 + k * 0.4), (x - 17, y - 1 + k * 0.2), (x - 21, y - 5 + k * 0.4), (x - 8, y - 3)]], darker(L["scarf"], 0.88), shade=1)
            sh.part([[(x - 11, y + 2), (x + 1, y - 0.5), (x + 12, y + 1.5), (x + 11, y - 3), (x + 5, y - 13), (x - 6, y - 6)]], L["scarf"], shade=1.6)
        if L.get("bow"):
            sh.part([[(x + 4, y - 3), (x - 4, y + 1.6), (x - 4, y - 7.6)], [(x + 4, y - 3), (x + 12, y + 1.6), (x + 12, y - 7.6)], ellipse(x + 4, y - 3, 2.3, 2.3)], L["bow"], shade=1)
        if L.get("stripes"):
            a, b = L["stripes"]
            y -= 2.5
            path = curve([(x - 11, y + 1.5), (x + 1, y - 2.5), (x + 12, y + 0.5)], 8)
            sh.part(tube(path, [3.3] * len(path)), a, [(rings(path, 7, 6, 3.5, 2), b)], shade=1.2)
            k = self.p.get("tail", 0)
            fly = curve([(x - 9, y), (x - 15, y - 5 + k * 0.4), (x - 20 - k * 0.2, y - 13 + k)], 8)
            sh.part(tube(fly, [3] * len(fly)), a, [(rings(fly, 7, 6, 3.5, 3), b)], shade=1.2)

    # ----- Alles zusammen -----

    def props(self, layer):
        """Waffen: (name, wo, winkel, groesse, ebene); wo = 'fh', 'bh' (in der Hand) oder ein Punkt"""
        for name, where, deg, size, at in self.p.get("props", ()):
            if at == layer:
                pos = self.spots.get(where, where) if isinstance(where, str) else where
                self.sh.image(thing(name), size / SS, pos, deg)

    def draw(self):
        p, sh = self.p, self.sh
        hip = p["hip"]
        sh.turn, sh.about, sh.mirror = p.get("rot", 0), hip, p.get("mirror", False)
        if self.n == "dobby":
            self.dobby(hip)
        else:
            u = rot(0, p.get("long", self.look.get("long", 21)), -p["lean"])
            chest = hip[0] + u[0], hip[1] + u[1]
            sf, sb = (chest[0] - 5, chest[1] + 1), (chest[0] + 7, chest[1] + 1)
            hx, hy = p["fh"]
            if -2 < hx < 19 and hy > -3 and not p.get("props") and not p.get("free"):    # die vordere Hand verdeckt sonst das Gesicht
                hy = -3 + (hy + 3) * 0.25
            fh, bh = (sf[0] + hx, sf[1] + hy), (sb[0] + p["bh"][0], sb[1] + p["bh"][1])
            self.spots = {"fh": fh, "bh": bh}
            hf, hb = (hip[0] - 3.5, hip[1] - 4), (hip[0] + 4.5, hip[1] - 4)
            for f in p.get("under", ()):
                getattr(sh, f[0])(*f[1:])
            self.tail(hip)
            self.props("back")
            self.arm(sb, bh, p["be"], True, p.get("hands"))
            self.leg(hb, p["bf"], p["bk"], p["bfa"], True)
            if p.get("legup") and (self.look.get("shorts") or self.look.get("pants")):                                  # das hohe Bein liegt vor dem Rumpf
                self.torso(hip, chest); self.leg(hf, p["ff"], p["fk"], p["ffa"], False)
            else:
                self.leg(hf, p["ff"], p["fk"], p["ffa"], False); self.torso(hip, chest)
            behind = hx <= -2 and hy > 4                         # ausgeholt: Arm hinter dem Kopf
            if behind:
                self.props("mid"); self.arm(sf, fh, p["fe"], False, p.get("hands"))
            im, unit, pivot = head_image(self.n)
            n = rot(2.5, 6.5, -p["lean"])
            sh.image(im, unit, (chest[0] + n[0] + p.get("hx", 0), chest[1] + n[1] + p.get("hy", 0)), p["head"], pivot)
            self.neck(chest)
            if not behind:
                self.props("mid"); self.arm(sf, fh, p["fe"], False, p.get("hands"))
            self.props("front")
        for f in p.get("fx", ()):
            getattr(sh, f[0])(*f[1:])
        return sh.im

    def dobby(self, hip):
        """Saugroboter: das ganze Geraet ist der Kopf, dazu Raeder, Greifarme und bei Bedarf der Schlauch."""
        p, sh, L = self.p, self.sh, self.look
        x, y = hip
        root = x + 14, y + 2
        fh = root[0] + p["fh"][0], root[1] + p["fh"][1]
        bh = x - 16 + p["bh"][0], y + 2 + p["bh"][1]
        self.spots = {"fh": fh, "bh": bh}
        for f in p.get("under", ()):
            getattr(sh, f[0])(*f[1:])
        for ox, deg in ((-19, p.get("wheel", 0)), (17, p.get("wheel", 0) + 40)):
            sh.part(tube([(x + ox * 0.8, y - 6), (x + ox, y - 15)], [3, 2.6]), L["dark"])
            sh.part([ellipse(x + ox, y - 17, 6.4, 6.4)], (62, 62, 80), [([ellipse(x + ox, y - 17, 2.6, 2.6)], (226, 232, 240))], shade=1.4)
            a = rot(5, 0, deg)
            sh.lines([[(x + ox - a[0] * 0.8, y - 17 - a[1] * 0.8), (x + ox + a[0] * 0.8, y - 17 + a[1] * 0.8)]], 1, (150, 156, 176))
        self.props("back")
        self.flex((x - 16, y + 2), bh, 1)
        im, unit, pivot = head_image("dobby")
        k = p.get("puff", 1.0)
        big = im.resize((round(im.width * (2 - k)), round(im.height * k)), Image.LANCZOS)
        sh.image(big, unit, (x + 1, y - 7), p["head"] - p["lean"], pivot)
        if p.get("hose"):
            self.hose(root, p["hose"])
        else:
            self.props("mid")
            self.flex(root, fh, -1)
        self.props("front")

    def flex(self, a, b, bend):
        """Greifarm aus Ringen mit Zange"""
        sh, L = self.sh, self.look
        m = joint(a, b, 15, 13, bend)
        path = curve([a, m, b], 7)
        sh.part(tube(path, [3.1] * len(path)), L["fur"], [(rings(path, 4.5, 5, 1.6, 3), L["dark"])], shade=0.9)
        d = math.degrees(math.atan2(b[1] - m[1], b[0] - m[0]))
        for o in (34, -34):
            u, v = rot(7, 0, d + o); s, t = rot(11, 0, d + o * 0.35)
            sh.part(tube([b, (b[0] + u, b[1] + v), (b[0] + s, b[1] + t)], [2.6, 2.3, 1.6]), L["hand"], shade=0.8)
        sh.part([ellipse(b[0], b[1], 4, 4)], L["hand"], shade=1)

    def hose(self, a, end):
        sh = self.sh
        path = curve([a, (a[0] + 10, a[1] - 12), (end[0] - 16, end[1] - 6), end], 8)
        sh.part(tube(path, [5] * len(path)), (112, 122, 144), [(rings(path, 5, 8, 2, 4), (84, 92, 112))])
        x, y = end
        sh.part([[(x - 2, y + 5), (x + 13, y + 14), (x + 16, y + 14), (x + 16, y - 14), (x + 13, y - 14), (x - 2, y - 5)]], (222, 60, 70), [([[(x + 12, y + 16), (x + 18, y + 16), (x + 18, y - 16), (x + 12, y - 16)]], (60, 56, 76))])
