"""Waffen und Wurfgeschosse mit dickem Tuscherand. Griff bzw. Mitte liegt in der Bildmitte.

THINGS[name]() liefert ein grosses Bild; ein Bildpunkt sind 1 / SS Einheiten.
"""
import math

from PIL import Image, ImageDraw

INK = (46, 34, 40)
SS = 6
GOLD, GOLD_DK, RED, WHITE = (255, 206, 54), (214, 150, 20), (222, 60, 70), (255, 255, 255)
STEEL, STEEL_DK, WOOD = (214, 221, 230), (150, 162, 178), (178, 118, 70)


class Pen:
    """Sammelt Formen, malt erst alle Raender und dann alle Farben."""

    def __init__(self, w, h, edge=1.6):
        self.w, self.h, self.edge, self.todo = w, h, edge, []

    def dot(self, x, y, rx, ry, col): self.todo.append(("dot", (x, y, rx, ry), col, True))
    def gloss(self, x, y, rx, ry, col): self.todo.append(("dot", (x, y, rx, ry), col, False))
    def line(self, pts, thick, col, ink=True): self.todo.append(("line", (pts, thick), col, ink))
    def poly(self, pts, col, ink=True): self.todo.append(("poly", pts, col, ink))

    def _put(self, d, kind, a, col, grow):
        if kind == "dot":
            x, y, rx, ry = a
            d.ellipse([(x - rx - grow) * SS, (y - ry - grow) * SS, (x + rx + grow) * SS, (y + ry + grow) * SS], fill=col)
        elif kind == "line":
            pts, r = a[0], a[1] / 2 + grow
            d.line([(x * SS, y * SS) for x, y in pts], fill=col, width=round(2 * r * SS), joint="curve")
            for x, y in pts:
                d.ellipse([(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS], fill=col)
        else:
            d.polygon([(x * SS, y * SS) for x, y in a], fill=col)
            if grow:
                d.line([(x * SS, y * SS) for x, y in a + a[:2]], fill=col, width=round(2 * grow * SS), joint="curve")

    def image(self):
        im = Image.new("RGBA", (self.w * SS, self.h * SS), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        for kind, a, _, ink in self.todo:
            if ink:
                self._put(d, kind, a, INK, self.edge)
        for kind, a, col, _ in self.todo:
            self._put(d, kind, a, col, 0)
        return im


def gun():
    p = Pen(120, 64)
    p.poly([(28, 38), (42, 38), (37, 57), (23, 57)], WOOD); p.line([(29, 43), (36, 43)], 1.6, (138, 86, 48), False); p.line([(27, 49), (34, 49)], 1.6, (138, 86, 48), False)
    p.line([(18, 30), (48, 30)], 20, (240, 74, 155)); p.line([(48, 28), (98, 28)], 15, STEEL)
    p.dot(103, 28, 9, 13, STEEL_DK); p.gloss(106, 28, 5, 8.5, (40, 40, 60))
    p.line([(36, 14), (66, 14)], 6, GOLD); p.dot(52, 40, 8, 8, GOLD); p.gloss(49, 37, 2.4, 2, WHITE)
    p.line([(54, 23.5), (90, 23.5)], 2.6, WHITE, False); p.line([(14, 23.5), (40, 23.5)], 2.6, (255, 150, 200), False)
    p.gloss(18, 30, 5, 5, WHITE); p.gloss(18, 30, 2.2, 2.2, RED)
    for x in (62, 74, 86):
        p.line([(x, 22), (x, 34)], 1.8, STEEL_DK, False)
    return p.image()


def ducky():
    p = Pen(44, 40)
    p.dot(18, 26, 13, 9, (255, 214, 40)); p.dot(26, 14, 8, 8, (255, 214, 40)); p.dot(35, 16, 4, 2.4, (250, 130, 30))
    p.gloss(28, 12, 1.8, 1.8, INK); p.gloss(15, 25, 6, 3.6, (240, 180, 20))
    return p.image()


def staff():
    p = Pen(120, 120)
    p.line([(60, 70), (60, 24)], 5.5, GOLD); p.line([(58.6, 66), (58.6, 28)], 1.4, (255, 240, 170), False)
    p.line([(50, 25), (70, 25)], 4.5, GOLD_DK); p.dot(60, 14, 9, 9, RED); p.gloss(57, 11, 3, 3, (255, 170, 176))
    for x in (52, 68):
        p.dot(x, 19, 2, 2, GOLD)
    return p.image()


def turner():
    p = Pen(120, 120)
    p.line([(60, 68), (60, 36)], 5, (66, 60, 84)); p.poly([(49, 34), (71, 34), (75, 5), (45, 5)], STEEL)
    for x in (54, 60, 66):
        p.line([(x, 12), (x, 27)], 2.2, STEEL_DK, False)
    p.line([(48, 8), (72, 8)], 1.6, WHITE, False)
    return p.image()


def lid():
    p = Pen(56, 56)
    p.dot(28, 28, 23, 23, STEEL); p.gloss(28, 28, 17, 17, RED); p.gloss(28, 28, 11.5, 11.5, STEEL); p.dot(28, 28, 4.5, 4.5, (66, 60, 84)); p.gloss(17, 16, 5, 2.6, WHITE)
    return p.image()


def lidfly():
    p = Pen(56, 28)
    p.dot(28, 16, 23, 6, STEEL); p.gloss(28, 15, 15, 3, RED); p.dot(28, 9, 5, 3.5, (66, 60, 84)); p.gloss(14, 14, 5, 1.4, WHITE)
    return p.image()


def yarn():
    p = Pen(40, 40)
    p.dot(20, 20, 14, 14, (240, 74, 155))
    for a in (-30, 25, 80):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        for o in (-6, 0, 6):
            p.line([(20 - c * 10 - s * o, 20 - s * 10 + c * o), (20 + c * 10 - s * o, 20 + s * 10 + c * o)], 1.3, (176, 36, 110), False)
    return p.image()


def ball():
    p = Pen(36, 36)
    p.dot(18, 18, 13, 13, WHITE)
    p.poly([(18, 12.5), (23.5, 16.4), (21.5, 22.8), (14.5, 22.8), (12.5, 16.4)], INK, False)
    for a in range(-90, 270, 72):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        p.line([(18 + c * 6, 18 + s * 6), (18 + c * 12, 18 + s * 12)], 1.5, INK, False); p.gloss(18 + c * 11.5, 18 + s * 11.5, 2.2, 2.2, INK)
    return p.image()


def salmon():
    p = Pen(64, 38)
    p.poly([(15, 19), (4, 7), (4, 31)], (236, 110, 100)); p.dot(35, 19, 22, 11, (250, 140, 120))
    p.gloss(35, 23, 17, 6, (255, 205, 190)); p.gloss(48, 16, 3, 3, WHITE); p.gloss(48.8, 16, 1.6, 1.6, INK)
    p.line([(40, 10), (38, 27)], 1.8, (214, 84, 84), False)
    for x in (22, 28, 33):
        p.line([(x, 14), (x + 2, 17), (x, 20)], 1.2, (226, 104, 96), False)
    return p.image()


def sock():
    p = Pen(44, 44)
    p.line([(18, 9), (18, 26), (32, 32)], 13, WHITE); p.line([(12, 10), (24, 10)], 5, RED); p.gloss(34, 34, 5, 4, RED); p.gloss(17, 31, 5, 4, (190, 200, 150))
    p.line([(12.5, 17), (23.5, 17)], 2.6, (60, 130, 240), False)
    return p.image()


def hat():
    p = Pen(56, 44)
    p.line([(8, 34), (48, 34)], 6, (58, 52, 80)); p.poly([(16, 32), (14, 8), (42, 8), (40, 32)], (58, 52, 80))
    p.line([(17, 27), (39, 27)], 5, RED, False); p.line([(20, 12), (21, 22)], 2.6, (130, 124, 165), False)
    return p.image()


def guitar():
    """Gitarre in V-Form, der Griff liegt in der Bildmitte."""
    p = Pen(120, 130)
    p.line([(60, 88), (60, 40)], 5, WOOD); p.poly([(53, 92), (67, 92), (66, 106), (54, 106)], (60, 54, 72))
    p.poly([(54, 44), (66, 44), (84, 8), (74, 4), (60, 24), (46, 4), (36, 8)], RED)
    for x in (58.6, 61.4):
        p.line([(x, 98), (x, 30)], 0.9, (240, 236, 224), False)
    p.line([(54, 34), (66, 34)], 3, INK, False); p.gloss(44, 13, 2, 4, (255, 160, 166)); p.dot(50, 96, 2, 2, GOLD); p.dot(70, 96, 2, 2, GOLD)
    return p.image()


def bug():
    """Programmfehler: ein Kaefer mit gruenem Panzer."""
    p = Pen(48, 40)
    for x in (14, 23, 32):
        p.line([(x, 28), (x - 3, 36)], 2, INK, False); p.line([(x, 12), (x - 3, 5)], 2, INK, False)
    p.dot(22, 20, 14, 11, (123, 210, 62)); p.dot(37, 20, 6, 7, (52, 58, 70)); p.line([(9, 20), (31, 20)], 1.6, (52, 110, 30), False)
    for x, y in ((16, 14), (25, 14), (16, 26), (25, 26)):
        p.gloss(x, y, 2.4, 2, (52, 110, 30))
    p.gloss(39, 17, 2.4, 2.4, WHITE); p.gloss(40, 17, 1.2, 1.2, INK); p.line([(40, 13), (45, 7)], 1.6, INK, False)
    return p.image()


def stamp():
    """Der grosse Nein-Stempel: dicker Holzknauf, breiter Klotz mit rotem Kreuz, unten das Stempelkissen. Griff in der Bildmitte."""
    p = Pen(120, 120)
    p.poly([(55, 52), (65, 52), (71, 74), (49, 74)], WOOD); p.dot(60, 45, 12, 11, WOOD); p.gloss(56, 41, 4, 3, (228, 178, 128))
    p.poly([(31, 72), (89, 72), (89, 101), (31, 101)], (250, 240, 214)); p.poly([(27, 103), (93, 103), (93, 110), (27, 110)], RED)
    for a in (-1, 1):
        p.line([(60 - 10 * a, 77), (60 + 10 * a, 96)], 6, RED, False)
    for x in (38, 82):
        p.line([(x, 78), (x, 95)], 2, (222, 198, 150), False)
    return p.image()


def runner():
    """Turbinenlaufrad am Stiel, der Griff liegt in der Bildmitte."""
    p = Pen(120, 120)
    p.line([(60, 68), (60, 38)], 6, STEEL_DK); p.dot(60, 24, 21, 21, STEEL); p.gloss(60, 24, 17.5, 17.5, (28, 53, 80))
    for i in range(7):
        a = i * 2 * math.pi / 7
        pts = [(60 + r * math.cos(a + r * 0.055), 24 + r * math.sin(a + r * 0.055)) for r in (4, 9, 14, 17)]
        p.line(pts, 4.4, (232, 164, 74), False)
    p.gloss(60, 24, 5, 5, STEEL); p.gloss(58.6, 22.6, 1.8, 1.8, WHITE)
    return p.image()


def gust():
    """Windstoss: drei Boeen, die sich einrollen."""
    p = Pen(60, 44)
    for y, x0, x1, r, up in ((13, 12, 38, 6, -1), (22, 6, 46, 6.5, 1), (31, 14, 32, 5, 1)):
        curl = [(x1 + r * k * math.sin(t), y + up * (r - r * k * math.cos(t))) for t, k in ((i * 0.45, 1 - i * 0.045) for i in range(11))]
        p.line([(x0, y)] + curl, 3.4, (214, 240, 255) if y != 22 else (120, 196, 246))
    return p.image()


def ring():
    """Wurfring, kommt immer zu ihr zurueck."""
    p = Pen(52, 32)
    pts = [(26 + 18 * math.cos(a * math.pi / 12), 16 + 8.5 * math.sin(a * math.pi / 12)) for a in range(25)]
    p.line(pts, 6.5, (244, 83, 95)); p.line(pts[14:21], 2.2, (255, 190, 196), False)
    for k in (2, 8, 14, 20):
        p.gloss(*pts[k], 2.6, 2.6, WHITE)
    return p.image()


THINGS = {f.__name__: f for f in (gun, ducky, staff, turner, lid, lidfly, yarn, ball, salmon, sock, hat, guitar, bug, stamp, ring, runner, gust)}
FLYING = ("ducky", "lidfly", "yarn", "ball", "salmon", "sock", "hat", "bug", "ring", "gust")         # fliegen im Spiel als eigenes Bild
_store = {}


def thing(name):
    if name not in _store:
        _store[name] = THINGS[name]()
    return _store[name]
