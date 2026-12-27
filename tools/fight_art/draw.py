"""Comic-Stift: jede Form bekommt einen dunklen Rand, eine Schattenkante und Muster, die nicht ueber den Rand malen.

Gerechnet wird in Einheiten: x nach vorn, y nach oben, der Boden liegt auf y = 0. Eine Figur ist rund 100 hoch.
"""
import math

from PIL import Image, ImageChops, ImageDraw

S = 6                                        # Bildpunkte je Einheit beim Zeichnen
X0, X1, Y0, Y1 = -115, 135, -24, 150         # sichtbarer Bereich in Einheiten
W, H = (X1 - X0) * S, (Y1 - Y0) * S


def rot(x, y, deg):
    a = math.radians(deg)
    return x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)


def ellipse(cx, cy, rx, ry, deg=0, n=40):
    out = []
    for i in range(n):
        x, y = rot(rx * math.cos(i * math.tau / n), ry * math.sin(i * math.tau / n), deg)
        out.append((cx + x, cy + y))
    return out


def tube(pts, radii):
    """Schlauch durch die Punkte mit wechselnder Dicke; liefert Vielecke."""
    shapes = [ellipse(x, y, r, r, n=28) for (x, y), r in zip(pts, radii)]
    for (ax, ay), (bx, by), ra, rb in zip(pts, pts[1:], radii, radii[1:]):
        d = math.hypot(bx - ax, by - ay) or 1
        nx, ny = -(by - ay) / d, (bx - ax) / d
        shapes.append([(ax + nx * ra, ay + ny * ra), (bx + nx * rb, by + ny * rb), (bx - nx * rb, by - ny * rb), (ax - nx * ra, ay - ny * ra)])
    return shapes


def curve(pts, n=14):
    """Weiche Kurve (Catmull-Rom) durch die Punkte."""
    p = [pts[0]] + list(pts) + [pts[-1]]
    out = []
    for i in range(1, len(p) - 2):
        for k in range(n):
            t = k / n
            out.append(tuple(0.5 * (2 * p[i][a] + (p[i + 1][a] - p[i - 1][a]) * t + (2 * p[i - 1][a] - 5 * p[i][a] + 4 * p[i + 1][a] - p[i + 2][a]) * t * t
                                    + (3 * p[i][a] - p[i - 1][a] - 3 * p[i + 1][a] + p[i + 2][a]) * t ** 3) for a in (0, 1)))
    return out + [pts[-1]]


def darker(col, k=0.78):
    return tuple(int(c * k) for c in col[:3])


class Sheet:
    """Leinwand mit einer Verschiebung und Drehung fuer die ganze Figur."""

    def __init__(self, ink=(46, 34, 40)):
        self.im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        self.ink, self.turn, self.about, self.mirror = ink, 0, (0, 0), False

    def at(self, p):
        x, y = p
        if self.turn:
            x, y = rot(x - self.about[0], y - self.about[1], self.turn)
            x, y = x + self.about[0], y + self.about[1]
        if self.mirror:
            x = -x
        return (x - X0) * S, (Y1 - y) * S

    def mask(self, shapes, grow=0.0):
        m = Image.new("L", (W, H), 0)
        d = ImageDraw.Draw(m)
        for s in shapes:
            q = [self.at(p) for p in s]
            d.polygon(q, fill=255)
            if grow:
                r = grow * S
                d.line(q + q[:2], fill=255, width=round(2 * r), joint="curve")
                for x, y in q[::max(1, len(q) // 24)]:
                    d.ellipse([x - r, y - r, x + r, y + r], fill=255)
        return m

    def part(self, shapes, col, details=(), edge=1.5, shade=2.2, dark=0.80):
        """shapes = Vielecke einer Farbe; details = [(vielecke, farbe)] nur innerhalb der Form."""
        if edge:
            self.im.paste(self.ink + (255,), (0, 0), self.mask(shapes, edge))
        m = self.mask(shapes)
        self.im.paste(tuple(col) + (255,), (0, 0), m)
        for shp, c in details:
            self.im.paste(tuple(c) + (255,), (0, 0), ImageChops.multiply(m, self.mask(shp)))
        if shade:                                              # Licht von oben links: unten rechts bleibt ein Schattenrand
            k = round(shade * S)
            rim = ImageChops.subtract(m, ImageChops.offset(m, -k, -k))
            layer = Image.new("RGBA", (W, H), (30, 16, 40, round(255 * (1 - dark))))
            low = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            low.paste(layer, (0, 0), rim)
            self.im.alpha_composite(low)

    def lines(self, paths, width, col=None):
        d = ImageDraw.Draw(self.im)
        for p in paths:
            q = [self.at(a) for a in p]
            d.line(q, fill=(col or self.ink) + (255,), width=round(width * S), joint="curve")
            r = width * S / 2
            for x, y in (q[0], q[-1]):
                d.ellipse([x - r, y - r, x + r, y + r], fill=(col or self.ink) + (255,))

    def glow(self, shapes, col, alpha):
        low = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        low.paste(tuple(col) + (alpha,), (0, 0), self.mask(shapes))
        self.im.alpha_composite(low)

    def image(self, im, unit, pos, deg=0, pivot=(0.5, 0.5)):
        """Bild einsetzen: unit = Einheiten je Bildpunkt, pivot = Anteil von links oben, der auf pos liegt."""
        im = im.resize((max(1, round(im.width * unit * S)), max(1, round(im.height * unit * S))), Image.LANCZOS)
        px, py = im.width * pivot[0], im.height * pivot[1]
        r = math.ceil(math.hypot(max(px, im.width - px), max(py, im.height - py))) + 2
        big = Image.new("RGBA", (2 * r, 2 * r), (0, 0, 0, 0))
        big.alpha_composite(im, (round(r - px), round(r - py)))
        if self.mirror:
            big = big.transpose(Image.FLIP_LEFT_RIGHT)
        big = big.rotate((-1 if self.mirror else 1) * (deg + self.turn), Image.BICUBIC)
        x, y = self.at(pos)
        x, y = round(x) - r, round(y) - r
        sx, sy = max(0, -x), max(0, -y)
        big = big.crop((sx, sy, min(big.width, W - x), min(big.height, H - y)))
        if big.width > 0 and big.height > 0:
            self.im.alpha_composite(big, (x + sx, y + sy))

    # ----- Bewegungszeichen -----

    def swoosh(self, cx, cy, r, a0, a1, thick=9, col=(255, 255, 255), alpha=215):
        """Sichel hinter einem Schlag: duenn am Anfang (a0), dick am Ende (a1), Winkel in Grad."""
        n = 26
        out, back = [], []
        for i in range(n + 1):
            a, t = math.radians(a0 + (a1 - a0) * i / n), i / n
            w = thick * math.sin(math.pi * min(1, t * 1.02)) ** 0.7 * (0.3 + 0.7 * t)
            out.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
            back.append((cx + math.cos(a) * (r - w), cy + math.sin(a) * (r - w)))
        self.glow([out + back[::-1]], col, alpha)

    def speed(self, x, y, n=3, length=22, gap=7, col=(255, 255, 255)):
        for i in range(n):
            yy, k = y + (i - (n - 1) / 2) * gap, 1 - 0.25 * abs(i - (n - 1) / 2)
            self.glow([[(x, yy + 1.3), (x, yy - 1.3), (x - length * k, yy)]], col, 215)

    def flash(self, x, y, r=11, col=(255, 214, 40), spikes=8):
        """Gezackter Stern am Treffpunkt"""
        def star(k):
            return [[(x + math.cos(i * math.pi / spikes) * r * k * (1 if i % 2 == 0 else 0.48), y + math.sin(i * math.pi / spikes) * r * k * (1 if i % 2 == 0 else 0.48))
                     for i in range(2 * spikes)]]
        self.part(star(1), col, [(star(0.6), (255, 255, 255))], edge=1.3, shade=0)
