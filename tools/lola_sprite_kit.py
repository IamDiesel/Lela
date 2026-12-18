"""Gemeinsames Zeichen-Kit fuer die prozeduralen Lola-Kart-Grafiken.

Wird von tools/build_track8_jaeger_assets.py und tools/build_track5_living_assets.py
genutzt: supersampelte Comic-Zeichenflaeche, Farbhelfer, kachelbares Rauschen,
.r565-Cache-Erzeugung (identisch zu tools/gen_raw_sprites.py) und Kontaktbogen.
"""

from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

SS = 4  # Supersampling-Faktor fuer weiche Kanten
OUT = (24, 28, 48, 255)          # Standard-Comic-Kontur
WARM_HI = (255, 244, 200, 255)   # Funkel-Farbe


def with_alpha(c, a):
    return (c[0], c[1], c[2], a)


def mix(c1, c2, t):
    return tuple(int(c1[i] + (c2[i] - c1[i]) * t) for i in range(3)) + (255,)


def load_font(px: int, bold: bool = True):
    """Sucht eine fette Systemschrift (Windows/Linux), sonst Pillow-Default."""
    names = ["arialbd.ttf", "Arial Bold.ttf", "DejaVuSans-Bold.ttf", "LiberationSans-Bold.ttf",
             "Poppins-Bold.ttf", "verdanab.ttf"]
    dirs = ["", "C:/Windows/Fonts/", "/usr/share/fonts/truetype/dejavu/",
            "/usr/share/fonts/truetype/liberation/", "/usr/share/fonts/truetype/google-fonts/"]
    for n in names:
        for d in dirs:
            try:
                return ImageFont.truetype(d + n, px)
            except OSError:
                continue
    try:
        return ImageFont.load_default(size=px)
    except TypeError:
        return ImageFont.load_default()


class Canvas:
    """Kleiner Zeichen-Helfer: Koordinaten in Ziel-Pixeln, intern supersampled."""

    def __init__(self, w: int, h: int):
        self.w, self.h = w, h
        self.img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    # -- Grundformen -------------------------------------------------------
    @staticmethod
    def _p(pts):
        return [(x * SS, y * SS) for x, y in pts]

    def poly(self, pts, fill, outline=OUT, width=1.4):
        self.d.polygon(self._p(pts), fill=fill, outline=outline if outline else None,
                       width=max(1, int(width * SS)) if outline else 0)

    def ellipse(self, cx, cy, rx, ry, fill, outline=OUT, width=1.4):
        box = [(cx - rx) * SS, (cy - ry) * SS, (cx + rx) * SS, (cy + ry) * SS]
        self.d.ellipse(box, fill=fill, outline=outline if outline else None,
                       width=max(1, int(width * SS)) if outline else 0)

    def rect(self, x0, y0, x1, y1, fill, outline=OUT, width=1.4, radius=0):
        box = [x0 * SS, y0 * SS, x1 * SS, y1 * SS]
        w = max(1, int(width * SS)) if outline else 0
        if radius > 0:
            self.d.rounded_rectangle(box, radius=radius * SS, fill=fill, outline=outline if outline else None, width=w)
        else:
            self.d.rectangle(box, fill=fill, outline=outline if outline else None, width=w)

    def line(self, pts, fill, width=1.4):
        self.d.line(self._p(pts), fill=fill, width=max(1, int(width * SS)), joint="curve")

    def pieslice(self, cx, cy, rx, ry, a0, a1, fill, outline=OUT, width=1.4):
        box = [(cx - rx) * SS, (cy - ry) * SS, (cx + rx) * SS, (cy + ry) * SS]
        self.d.pieslice(box, a0, a1, fill=fill, outline=outline if outline else None,
                        width=max(1, int(width * SS)) if outline else 0)

    def text(self, x, y, s, px, fill, anchor="mm", stroke=0, stroke_fill=OUT):
        f = load_font(int(px * SS))
        self.d.text((x * SS, y * SS), s, font=f, fill=fill, anchor=anchor,
                    stroke_width=int(stroke * SS), stroke_fill=stroke_fill)

    def glow(self, cx, cy, r, color, strength=170):
        """Weicher Lichthof (wird additiv-aehnlich unter die Zeichnung gelegt)."""
        layer = Image.new("RGBA", self.img.size, (0, 0, 0, 0))
        ld = ImageDraw.Draw(layer)
        rr = r * SS
        ld.ellipse([cx * SS - rr, cy * SS - rr, cx * SS + rr, cy * SS + rr], fill=with_alpha(color, strength))
        layer = layer.filter(ImageFilter.GaussianBlur(rr * 0.45))
        self.img = Image.alpha_composite(self.img, layer)
        self.d = ImageDraw.Draw(self.img)

    def sparkle(self, cx, cy, r, color=WARM_HI):
        self.line([(cx - r, cy), (cx + r, cy)], color, 0.8)
        self.line([(cx, cy - r), (cx, cy + r)], color, 0.8)

    # -- Ausgabe -------------------------------------------------------------
    def result(self) -> Image.Image:
        im = self.img.resize((self.w, self.h), Image.LANCZOS)
        arr = np.array(im)
        a = arr[:, :, 3]
        arr[a < 14] = 0  # Saubere Kanten fuer den Alpha-Test im Renderer
        return Image.fromarray(arr, "RGBA")



def tex_noise(seed, base, var, sparkle=0.0, spark_col=(255, 255, 255)):
    rng = np.random.default_rng(seed)
    n = rng.normal(0, 1, (32, 32))
    # weiche kachelbare Unschaerfe (Wrap)
    acc = np.zeros_like(n)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            acc += np.roll(np.roll(n, dy, 0), dx, 1)
    n = acc / 9.0
    img = np.zeros((32, 32, 3), dtype=np.float32)
    for i in range(3):
        img[:, :, i] = base[i] + n * var[i]
    if sparkle > 0:
        m = rng.random((32, 32)) < sparkle
        for i in range(3):
            img[:, :, i][m] = spark_col[i]
    return np.clip(img, 0, 255).astype(np.uint8)



def write_r565(png_path: Path):
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    try:
        from gen_raw_sprites import convert_png_to_r565  # type: ignore
    except ImportError:
        return
    convert_png_to_r565(str(png_path))



def contact_sheet(items, pano: Image.Image | None, path: Path, cols: int = 8, cell: int = 176):
    """Kontaktbogen aller erzeugten Grafiken (zur Sichtkontrolle)."""
    rows = (len(items) + cols - 1) // cols
    extra = 140 if pano is not None else 0
    sh = Image.new("RGB", (cols * cell, rows * cell + extra), (52, 60, 92))
    for i, (_, im) in enumerate(items):
        x, y = (i % cols) * cell, (i // cols) * cell
        s = min(1.5, (cell - 10) / max(im.size))
        imr = im.resize((max(1, int(im.width * s)), max(1, int(im.height * s))), Image.LANCZOS)
        sh.paste(imr, (x + (cell - imr.width) // 2, y + cell - imr.height - 4), imr if imr.mode == "RGBA" else None)
    if pano is not None:
        sh.paste(pano.resize((1024, 128)), (0, rows * cell + 6))
    sh.save(path)
