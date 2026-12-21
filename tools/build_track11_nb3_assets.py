"""Schneidet die 7 generierten Nano-Banana-3-Sheets fuer Strecke 11
('Tierarztpraxis Dr. Pfote') sauber zu, entfernt Chroma-Hintergruende
per Border-Floodfill + Despill, ergaenzt knackige deutsche Comic-Texte
und erzeugt alle PNGs + .r565-Caches in sd_games_examples/lola_kart/sprites/.

Erstellt zusaetzlich ein QA-Uebersichtsblatt unter scratch/qa_track11_rework.png.
"""
from __future__ import annotations

import argparse
from collections import deque
import os
from pathlib import Path
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[1]
GAME_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart"
SPR_DIR = GAME_DIR / "sprites"
DEFAULT_ART_DIR = Path(os.environ.get("LOLA_NB3_ART_DIR", str(REPO_ROOT / "scratch_assets")))

sys.path.insert(0, str(REPO_ROOT / "tools"))
from lola_sprite_kit import write_r565  # noqa: E402

SHEET_FILES = {
    "vet":     "dr_pfote_spritesheet_1797854871500.jpg",
    "bello":   "bello_sprite_sheet_3x1_v2_1797854896777.jpg",
    "pets":    "pets_and_bot_spritesheet_3x2_1797854878401.jpg",
    "cats":    "cat_game_spritesheet_v2_1797854898175.jpg",
    "props":   "vet_clinic_props_spritesheet_1797854871162.jpg",
    "panels":  "vet_clinic_2x2_panels_1797854871924.jpg",
    "posters": "vet_clinic_posters_2x1_3d_1797854885587.jpg",
}


def load_font(size: int, bold: bool = True) -> ImageFont.ImageFont:
    candidates = [
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\segoeuib.ttf" if bold else r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\comicbd.ttf",
    ]
    for p in candidates:
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def chroma_score_green(rgb: np.ndarray) -> np.ndarray:
    r = rgb[:, :, 0].astype(np.int16)
    g = rgb[:, :, 1].astype(np.int16)
    b = rgb[:, :, 2].astype(np.int16)
    mx = np.maximum(r, b)
    return (g > 135) & ((g - mx) > 48)


def chroma_score_magenta(rgb: np.ndarray) -> np.ndarray:
    r = rgb[:, :, 0].astype(np.int16)
    g = rgb[:, :, 1].astype(np.int16)
    b = rgb[:, :, 2].astype(np.int16)
    mn = np.minimum(r, b)
    return (mn > 130) & ((mn - g) > 55)


def flood_key(im: Image.Image, mode: str, inner_holes: bool = False) -> Image.Image:
    """Entfernt Chroma-Hintergrund (green/magenta) per Rand-Floodfill,
    optional auch klar neon-gruene/magentafarbene Innenloecher (z. B. Kescher-Netz).
    Mit weicher Kantenglaettung + leichtem Despill."""
    rgb = np.array(im.convert("RGB"))
    h, w, _ = rgb.shape
    mask_cand = chroma_score_green(rgb) if mode == "green" else chroma_score_magenta(rgb)

    bg = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        if mask_cand[0, x] and not bg[0, x]:
            bg[0, x] = True; q.append((0, x))
        if mask_cand[h - 1, x] and not bg[h - 1, x]:
            bg[h - 1, x] = True; q.append((h - 1, x))
    for y in range(h):
        if mask_cand[y, 0] and not bg[y, 0]:
            bg[y, 0] = True; q.append((y, 0))
        if mask_cand[y, w - 1] and not bg[y, w - 1]:
            bg[y, w - 1] = True; q.append((y, w - 1))

    while q:
        cy, cx = q.popleft()
        if cy > 0 and mask_cand[cy - 1, cx] and not bg[cy - 1, cx]:
            bg[cy - 1, cx] = True; q.append((cy - 1, cx))
        if cy + 1 < h and mask_cand[cy + 1, cx] and not bg[cy + 1, cx]:
            bg[cy + 1, cx] = True; q.append((cy + 1, cx))
        if cx > 0 and mask_cand[cy, cx - 1] and not bg[cy, cx - 1]:
            bg[cy, cx - 1] = True; q.append((cy, cx - 1))
        if cx + 1 < w and mask_cand[cy, cx + 1] and not bg[cy, cx + 1]:
            bg[cy, cx + 1] = True; q.append((cy, cx + 1))

    if inner_holes:
        r = rgb[:, :, 0].astype(np.int16)
        g = rgb[:, :, 1].astype(np.int16)
        b = rgb[:, :, 2].astype(np.int16)
        if mode == "green":
            # Nur sehr eindeutiges Neon-Gruen (damit Mint-Kittel nicht getroffen wird!)
            strong = (g > 180) & (r < 120) & (b < 120) & ((g - np.maximum(r, b)) > 85)
        else:
            strong = (r > 180) & (b > 180) & (g < 100) & ((np.minimum(r, b) - g) > 100)
        bg |= strong

    # Weicher Saum + Despill auf 1..2 px Randzone um den Hintergrund
    alpha = np.where(bg, 0, 255).astype(np.float32)
    # 1px Nachbarn zum Hintergrund finden
    pad = np.pad(bg, 1, mode="constant", constant_values=True)
    near1 = (
        pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:]
        | pad[:-2, :-2] | pad[:-2, 2:] | pad[2:, :-2] | pad[2:, 2:]
    ) & (~bg)
    pad2 = np.pad(near1 | bg, 1, mode="constant", constant_values=True)
    near2 = (pad2[:-2, 1:-1] | pad2[2:, 1:-1] | pad2[1:-1, :-2] | pad2[1:-1, 2:]) & (~bg) & (~near1)

    out = rgb.astype(np.float32)
    r, g, b = out[:, :, 0], out[:, :, 1], out[:, :, 2]
    if mode == "green":
        excess = np.clip(g - np.maximum(r, b), 0, 255)
        g[near1] = np.minimum(g[near1], np.maximum(r[near1], b[near1]) + 6)
        g[near2] = g[near2] - 0.35 * excess[near2]
        # Stark gruenstichige Halopixel leicht transparent machen
        halo = near1 & (excess > 30)
        alpha[halo] = np.clip(255.0 * (1.0 - (excess[halo] - 30.0) / 100.0), 40, 255)
    else:
        mn = np.minimum(r, b)
        excess = np.clip(mn - g, 0, 255)
        r[near1] = np.minimum(r[near1], g[near1] + 22)
        b[near1] = np.minimum(b[near1], g[near1] + 22)
        halo = near1 & (excess > 30)
        alpha[halo] = np.clip(255.0 * (1.0 - (excess[halo] - 30.0) / 110.0), 40, 255)

    out[:, :, 0] = r
    out[:, :, 1] = g
    out[:, :, 2] = b
    rgba = np.dstack([np.clip(out, 0, 255).astype(np.uint8), np.clip(alpha, 0, 255).astype(np.uint8)])
    return Image.fromarray(rgba, "RGBA")


def crop_x_slice(sheet: Image.Image, x0f: float, x1f: float, y0f: float = 0.0, y1f: float = 1.0) -> Image.Image:
    w, h = sheet.size
    return sheet.crop((int(round(w * x0f)), int(round(h * y0f)), int(round(w * x1f)), int(round(h * y1f))))


def crop_cell(sheet: Image.Image, rows: int, cols: int, row: int, col: int, inset: float = 0.0) -> Image.Image:
    w, h = sheet.size
    cw, ch = w / cols, h / rows
    x0 = int(round(col * cw + cw * inset))
    y0 = int(round(row * ch + ch * inset))
    x1 = int(round((col + 1) * cw - cw * inset))
    y1 = int(round((row + 1) * ch - ch * inset))
    return sheet.crop((x0, y0, x1, y1))


def trim_and_fit(im: Image.Image, tw: int, th: int, pad: int = 3, align: str = "bottom",
                 top_reserve: int = 0) -> Image.Image:
    """Schneidet leeren Alpharand weg und skaliert proportional in (tw, th)."""
    bbox = im.getbbox()
    if bbox:
        im = im.crop(bbox)
    avail_w = max(1, tw - pad * 2)
    avail_h = max(1, th - pad * 2 - top_reserve)
    sw, sh = im.size
    scale = min(avail_w / sw, avail_h / sh)
    nw = max(1, int(round(sw * scale)))
    nh = max(1, int(round(sh * scale)))
    rs = im.resize((nw, nh), Image.LANCZOS)
    canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    px = (tw - nw) // 2
    if align == "bottom":
        py = th - pad - nh
    elif align == "top":
        py = pad + top_reserve
    else:
        py = pad + top_reserve + (avail_h - nh) // 2
    canvas.alpha_composite(rs, (px, py))
    return canvas


def draw_stroke_text(im: Image.Image, xy: tuple[int, int], text: str, font_size: int,
                     fill=(255, 255, 255, 255), stroke_fill=(30, 32, 42, 255),
                     stroke_w: int = 3, anchor: str = "mm") -> None:
    d = ImageDraw.Draw(im)
    font = load_font(font_size, bold=True)
    d.text(xy, text, font=font, fill=fill, stroke_width=stroke_w, stroke_fill=stroke_fill, anchor=anchor)


def draw_badge(im: Image.Image, box: tuple[int, int, int, int], text: str, font_size: int,
               bg=(255, 236, 90, 255), border=(40, 36, 28, 255), fg=(36, 30, 22, 255),
               radius: int = 6) -> None:
    d = ImageDraw.Draw(im)
    d.rounded_rectangle(box, radius=radius, fill=bg, outline=border, width=2)
    cx = (box[0] + box[2]) // 2
    cy = (box[1] + box[3]) // 2
    font = load_font(font_size, bold=True)
    d.text((cx, cy), text, font=font, fill=fg, anchor="mm")


def fit_cover_rgb(im: Image.Image, tw: int, th: int) -> Image.Image:
    sw, sh = im.size
    scale = max(tw / sw, th / sh)
    nw = max(tw, int(round(sw * scale)))
    nh = max(th, int(round(sh * scale)))
    rs = im.convert("RGB").resize((nw, nh), Image.LANCZOS)
    x0 = (nw - tw) // 2
    y0 = (nh - th) // 2
    return rs.crop((x0, y0, x0 + tw, y0 + th))


def save_asset(name: str, im: Image.Image, spr_dir: Path, qa_items: list[tuple[str, Image.Image]]) -> None:
    out_path = spr_dir / name
    im.save(out_path)
    write_r565(out_path)
    qa_items.append((name, im))


def _make_xray_silhouette(rgba_im: Image.Image, target_w: int, target_h: int) -> Image.Image:
    """Verwandelt ein RGBA-Charaktersprite in eine suesse, leuchtende Cyan-Roentgen-Silhouette
    ohne Skelett oder Knochen."""
    rgba = np.array(rgba_im.convert("RGBA"))
    a0 = rgba[:, :, 3]
    ys, xs = np.where(a0 > 18)
    if len(xs) > 0:
        crop = rgba_im.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))
    else:
        crop = rgba_im
    sw, sh = crop.size
    sc = min(target_w / max(1, sw), target_h / max(1, sh))
    nw, nh = max(1, int(round(sw * sc))), max(1, int(round(sh * sc)))
    rs = crop.convert("RGBA").resize((nw, nh), Image.LANCZOS)
    pad = 22
    canvas = Image.new("RGBA", (nw + pad * 2, nh + pad * 2), (0, 0, 0, 0))
    canvas.paste(rs, (pad, pad))

    arr = np.array(canvas, dtype=np.float32)
    alpha = arr[:, :, 3] / 255.0
    lum = (0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]) / 255.0
    # Sanfter Hologramm-Innenverlauf (weich, froehlich, kein Skelett!)
    glow_body_r = np.clip(24.0 + 95.0 * (lum ** 1.15), 0, 255)
    glow_body_g = np.clip(118.0 + 132.0 * (lum ** 0.90), 0, 255)
    glow_body_b = np.clip(185.0 + 70.0 * (lum ** 0.70), 0, 255)

    a_img = Image.fromarray((alpha * 255).astype(np.uint8), "L")
    outer_blur = np.array(a_img.filter(ImageFilter.GaussianBlur(10)), dtype=np.float32) / 255.0
    dil = np.array(a_img.filter(ImageFilter.MaxFilter(7)), dtype=np.float32) / 255.0
    ero = np.array(a_img.filter(ImageFilter.MinFilter(5)), dtype=np.float32) / 255.0
    rim = np.clip((dil - ero) * 1.25, 0.0, 1.0)
    rim_blur = np.array(Image.fromarray((rim * 255).astype(np.uint8), "L").filter(ImageFilter.GaussianBlur(3)), dtype=np.float32) / 255.0

    out = np.zeros_like(arr)
    # Aeusseres Halo
    halo_a = np.clip(outer_blur * 0.58, 0.0, 1.0)
    out[:, :, 0] = 32.0 * halo_a
    out[:, :, 1] = 195.0 * halo_a
    out[:, :, 2] = 255.0 * halo_a
    out[:, :, 3] = halo_a * 255.0

    # Halbtransparenter Koerper
    body_a = alpha * 0.78
    inv = 1.0 - body_a
    out[:, :, 0] = glow_body_r * body_a + out[:, :, 0] * inv
    out[:, :, 1] = glow_body_g * body_a + out[:, :, 1] * inv
    out[:, :, 2] = glow_body_b * body_a + out[:, :, 2] * inv
    out[:, :, 3] = np.clip((body_a + halo_a * inv) * 255.0, 0, 255)

    # Leuchtende Kontur (Rim-Light)
    ra = np.clip(rim * 0.78 + rim_blur * 0.60, 0.0, 1.0)
    inv_r = 1.0 - ra
    out[:, :, 0] = 152.0 * ra + out[:, :, 0] * inv_r
    out[:, :, 1] = 248.0 * ra + out[:, :, 1] * inv_r
    out[:, :, 2] = 255.0 * ra + out[:, :, 2] * inv_r
    out[:, :, 3] = np.clip((ra + (out[:, :, 3] / 255.0) * inv_r) * 255.0, 0, 255)
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def _new_xray_canvas(w: int = 768, h: int = 320) -> Image.Image:
    """Erstellt einen tiefblauen medizinischen Leuchtkasten-Hintergrund mit Cyan-Scan-Raster."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    dx = (xx - w * 0.5) / (w * 0.55)
    dy = (yy - h * 0.42) / (h * 0.62)
    rad = np.clip(np.sqrt(dx * dx + dy * dy), 0.0, 1.35)
    t = np.clip(1.0 - rad * 0.75, 0.0, 1.0)
    r = (6.0 + 14.0 * t).astype(np.uint8)
    g = (22.0 + 44.0 * t).astype(np.uint8)
    b = (44.0 + 70.0 * t).astype(np.uint8)
    a = np.full((h, w), 255, dtype=np.uint8)
    base = Image.fromarray(np.dstack([r, g, b, a]), "RGBA")

    ov = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    for gx in range(32, w, 32):
        d.line((gx, 14, gx, h - 14), fill=(72, 224, 255, 22), width=1)
    for gy in range(28, h, 32):
        d.line((14, gy, w - 14, gy), fill=(72, 224, 255, 22), width=1)
    # Feine Scan-Lines
    for sy in range(0, h, 8):
        d.line((0, sy, w, sy), fill=(120, 240, 255, 10), width=1)
    # Leuchtrahmen + Ecken-Winkel
    d.rounded_rectangle((10, 10, w - 11, h - 11), radius=24, outline=(72, 232, 255, 200), width=5)
    d.rounded_rectangle((18, 18, w - 19, h - 19), radius=18, outline=(160, 250, 255, 90), width=2)
    bl = 34
    for cx0, cy0, sx, sy in [(26, 26, 1, 1), (w - 27, 26, -1, 1), (26, h - 27, 1, -1), (w - 27, h - 27, -1, -1)]:
        d.line((cx0, cy0, cx0 + sx * bl, cy0), fill=(175, 252, 255, 235), width=5)
        d.line((cx0, cy0, cx0, cy0 + sy * bl), fill=(175, 252, 255, 235), width=5)
    return Image.alpha_composite(base, ov)


def _draw_glow_layer(base: Image.Image, draw_fn, blur: int = 8, halo_alpha: float = 0.72) -> Image.Image:
    layer = Image.new("RGBA", base.size, (0, 0, 0, 0))
    draw_fn(ImageDraw.Draw(layer))
    halo = layer.filter(ImageFilter.GaussianBlur(blur))
    ha = np.array(halo, dtype=np.float32)
    ha[:, :, 3] = np.clip(ha[:, :, 3] * halo_alpha, 0, 255)
    halo = Image.fromarray(ha.astype(np.uint8), "RGBA")
    tmp = Image.alpha_composite(base, halo)
    return Image.alpha_composite(tmp, layer)


def _draw_heart(d: ImageDraw.ImageDraw, cx: float, cy: float, size: float, fill, outline=None) -> None:
    pts = []
    for i in range(40):
        t = (i / 40.0) * 2.0 * np.pi
        x = 16.0 * (np.sin(t) ** 3)
        y = -(13.0 * np.cos(t) - 5.0 * np.cos(2 * t) - 2.0 * np.cos(3 * t) - np.cos(4 * t))
        pts.append((cx + x * size / 16.0, cy + y * size / 16.0))
    d.polygon(pts, fill=fill, outline=outline)


def _draw_star(d: ImageDraw.ImageDraw, cx: float, cy: float, r_out: float, r_in: float, n: int, fill, rot: float = -np.pi / 2) -> None:
    pts = []
    for i in range(n * 2):
        ang = rot + i * np.pi / n
        r = r_out if i % 2 == 0 else r_in
        pts.append((cx + r * np.cos(ang), cy + r * np.sin(ang)))
    d.polygon(pts, fill=fill)


def _draw_gear(d: ImageDraw.ImageDraw, cx: float, cy: float, r_out: float, r_in: float, teeth: int, fill, hole_fill) -> None:
    pts = []
    step = 2.0 * np.pi / teeth
    for i in range(teeth):
        a0 = i * step
        for da, rr in [(0.0, r_in), (0.14 * step, r_out), (0.44 * step, r_out), (0.58 * step, r_in)]:
            pts.append((cx + rr * np.cos(a0 + da), cy + rr * np.sin(a0 + da)))
    d.polygon(pts, fill=fill)
    rh = r_in * 0.44
    d.ellipse((cx - rh, cy - rh, cx + rh, cy + rh), fill=hole_fill)


def _draw_yarn_ball(d: ImageDraw.ImageDraw, cx: float, cy: float, r: float) -> None:
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(255, 132, 198, 255), outline=(255, 224, 242, 255), width=4)
    # Kurvige Wollfaeden
    d.arc((cx - r * 0.9, cy - r * 0.6, cx + r * 0.6, cy + r * 0.9), 200, 355, fill=(255, 232, 248, 255), width=4)
    d.arc((cx - r * 0.5, cy - r * 0.95, cx + r * 0.95, cy + r * 0.55), 110, 275, fill=(235, 76, 152, 255), width=4)
    d.arc((cx - r * 0.85, cy - r * 0.15, cx + r * 0.85, cy + r * 0.85), 195, 345, fill=(255, 240, 250, 255), width=3)
    # Kleines baumelndes Fadenende
    d.line((cx + r * 0.72, cy + r * 0.62, cx + r * 1.15, cy + r * 0.95, cx + r * 1.42, cy + r * 0.68),
           fill=(255, 185, 226, 255), width=5, joint="curve")


def _draw_rubber_duck(d: ImageDraw.ImageDraw, cx: float, cy: float, s: float) -> None:
    # Quietsche-Entchen (Koerper, Schwanzspitze, Kopf, Schnabel, Fluegel, Auge)
    d.polygon([
        (cx - 1.15 * s, cy + 0.05 * s),
        (cx - 0.82 * s, cy - 0.30 * s),
        (cx - 0.55 * s, cy + 0.02 * s),
    ], fill=(255, 232, 72, 255))
    d.ellipse((cx - 0.98 * s, cy - 0.16 * s, cx + 0.90 * s, cy + 0.92 * s), fill=(255, 228, 62, 255), outline=(255, 250, 175, 255), width=3)
    d.ellipse((cx + 0.06 * s, cy - 0.92 * s, cx + 1.00 * s, cy + 0.02 * s), fill=(255, 235, 80, 255), outline=(255, 250, 185, 255), width=3)
    # Schnabel
    d.polygon([
        (cx + 0.86 * s, cy - 0.52 * s),
        (cx + 1.38 * s, cy - 0.38 * s),
        (cx + 0.86 * s, cy - 0.22 * s),
    ], fill=(255, 136, 36, 255))
    # Fluegel
    d.arc((cx - 0.56 * s, cy + 0.06 * s, cx + 0.36 * s, cy + 0.66 * s), 18, 195, fill=(238, 168, 22, 255), width=6)
    # Auge + Glanzpunkt
    d.ellipse((cx + 0.56 * s, cy - 0.66 * s, cx + 0.78 * s, cy - 0.44 * s), fill=(24, 34, 54, 255))
    d.ellipse((cx + 0.62 * s, cy - 0.63 * s, cx + 0.70 * s, cy - 0.55 * s), fill=(255, 255, 255, 255))


def _draw_cute_sock(d: ImageDraw.ImageDraw, cx: float, cy: float, s: float) -> None:
    # Suesse Sternen-Socke fuer Dobby
    d.rounded_rectangle((cx - 0.42 * s, cy - 0.92 * s, cx + 0.28 * s, cy + 0.48 * s), radius=10, fill=(192, 162, 255, 255))
    d.rounded_rectangle((cx - 0.42 * s, cy + 0.14 * s, cx + 0.88 * s, cy + 0.72 * s), radius=18, fill=(192, 162, 255, 255))
    d.rounded_rectangle((cx - 0.46 * s, cy - 1.00 * s, cx + 0.32 * s, cy - 0.68 * s), radius=6, fill=(255, 232, 118, 255))
    d.ellipse((cx + 0.48 * s, cy + 0.18 * s, cx + 0.90 * s, cy + 0.68 * s), fill=(255, 166, 214, 255))
    _draw_star(d, cx - 0.08 * s, cy - 0.18 * s, 0.22 * s, 0.10 * s, 5, (255, 240, 128, 255))


def _draw_xray_lens(canvas: Image.Image, belly_xy: tuple[int, int], lens_xy: tuple[int, int], radius: int = 92) -> Image.Image:
    bx, by = belly_xy
    lx, ly = lens_xy
    def draw_fn(d: ImageDraw.ImageDraw):
        # Gestrichelte Scan-Verbindungslinie vom Bauch zur Befund-Lupe
        steps = 8
        for i in range(steps):
            t0 = i / steps
            t1 = min(1.0, t0 + 0.55 / steps)
            x0 = bx + (lx - radius - bx) * t0
            y0 = by + (ly - by) * t0
            x1 = bx + (lx - radius - bx) * t1
            y1 = by + (ly - by) * t1
            d.line((x0, y0, x1, y1), fill=(115, 245, 255, 230), width=4)
        # Kleiner Scan-Ring am Bauch
        d.ellipse((bx - 20, by - 20, bx + 20, by + 20), outline=(140, 250, 255, 240), width=4)
        d.ellipse((bx - 5, by - 5, bx + 5, by + 5), fill=(205, 255, 255, 255))
        # Grosse Lupe
        d.ellipse((lx - radius, ly - radius, lx + radius, ly + radius), fill=(10, 48, 86, 225), outline=(108, 242, 255, 255), width=6)
        d.ellipse((lx - radius + 10, ly - radius + 10, lx + radius - 10, ly + radius - 10), outline=(168, 252, 255, 110), width=2)
    return _draw_glow_layer(canvas, draw_fn, blur=7, halo_alpha=0.55)


def _draw_caption_pill(canvas: Image.Image, text: str, accent=(92, 236, 255, 255)) -> Image.Image:
    d = ImageDraw.Draw(canvas)
    font = load_font(34, bold=True)
    bbox = d.textbbox((0, 0), text, font=font)
    tw = bbox[2] - bbox[0]
    pw = max(380, tw + 72)
    x0 = (canvas.width - pw) // 2
    y0, y1 = 248, 300
    d.rounded_rectangle((x0, y0, x0 + pw, y1), radius=24, fill=(8, 24, 48, 238), outline=accent, width=4)
    d.text((canvas.width // 2, (y0 + y1) // 2), text, font=font, fill=(236, 252, 255, 255), anchor="mm")
    return canvas


def render_cute_xray_panels(spr_dir: Path, loaded: dict[str, Image.Image], qa: list[tuple[str, Image.Image]]) -> None:
    """Erstellt 3 suesse, nicht-makabre Roentgen-Leuchtkaesten (192x80 RGB + .r565)
    aus echten NB3-Charakter-Silhouetten mit 4x-Supersampling."""
    lens_xy = (530, 130)
    lens_r = 90

    # 1) Lola: Herz, Wollknaeuel, Stern-Leckerli & Glitzer
    lola_src = Image.open(spr_dir / "podium_lola.png").convert("RGBA")
    lola_xr = _make_xray_silhouette(lola_src, 240, 212)
    c1 = _new_xray_canvas()
    c1.alpha_composite(lola_xr, (220 - lola_xr.width // 2, 134 - lola_xr.height // 2))
    c1 = _draw_xray_lens(c1, (242, 150), lens_xy, lens_r)
    def icons_lola(d: ImageDraw.ImageDraw):
        _draw_heart(d, 498, 102, 34, (255, 112, 148, 255), (255, 224, 236, 255))
        _draw_yarn_ball(d, 553, 148, 32)
        _draw_star(d, 488, 168, 24, 11, 5, (255, 226, 86, 255))
        _draw_star(d, 574, 86, 15, 4, 4, (190, 252, 255, 255), rot=0)
        _draw_star(d, 526, 192, 11, 3, 4, (255, 244, 180, 255), rot=0)
    c1 = _draw_glow_layer(c1, icons_lola, blur=9, halo_alpha=0.72)
    c1 = _draw_caption_pill(c1, "LOLA: 100% FLAUSCH!", (255, 138, 196, 255))
    save_asset("wall_k11_xray_cat.png", c1.convert("RGB").resize((192, 80), Image.LANCZOS), spr_dir, qa)

    # 2) Dobby: Zahnraeder, voller gruener Akku, Herz-Chip & Sternen-Socke
    dobby_raw = flood_key(crop_cell(loaded["pets"], 2, 3, 1, 2), "magenta")
    dobby_xr = _make_xray_silhouette(dobby_raw, 250, 200)
    c2 = _new_xray_canvas()
    c2.alpha_composite(dobby_xr, (220 - dobby_xr.width // 2, 134 - dobby_xr.height // 2))
    c2 = _draw_xray_lens(c2, (222, 176), lens_xy, lens_r)
    def icons_dobby(d: ImageDraw.ImageDraw):
        _draw_gear(d, 492, 102, 28, 20, 8, (98, 234, 255, 255), (10, 48, 86, 255))
        _draw_gear(d, 536, 78, 18, 13, 6, (176, 248, 255, 255), (10, 48, 86, 255))
        # Voller Turbo-Akku (4 gruene Segmente)
        d.rounded_rectangle((468, 142, 540, 178), radius=6, outline=(190, 255, 220, 255), width=4)
        d.rectangle((540, 152, 548, 168), fill=(190, 255, 220, 255))
        for bi in range(4):
            bx0 = 475 + bi * 15
            d.rounded_rectangle((bx0, 149, bx0 + 11, 171), radius=2, fill=(76, 250, 138, 255))
        _draw_heart(d, 492, 102, 10, (255, 118, 164, 255))
        _draw_cute_sock(d, 566, 134, 34)
    c2 = _draw_glow_layer(c2, icons_dobby, blur=8, halo_alpha=0.68)
    c2 = _draw_caption_pill(c2, "DOBBY: TURBO-AKKU 100%", (76, 248, 162, 255))
    save_asset("wall_k11_xray_dobby.png", c2.convert("RGB").resize((192, 80), Image.LANCZOS), spr_dir, qa)

    # 3) Bello: Quietsche-Entchen, Tennisball, Musiknoten & warmes Herz
    bello_raw = flood_key(crop_x_slice(loaded["bello"], 0.365, 0.665), "green")
    bello_xr = _make_xray_silhouette(bello_raw, 286, 200)
    c3 = _new_xray_canvas()
    c3.alpha_composite(bello_xr, (218 - bello_xr.width // 2, 136 - bello_xr.height // 2))
    c3 = _draw_xray_lens(c3, (238, 142), lens_xy, lens_r)
    def icons_bello(d: ImageDraw.ImageDraw):
        _draw_rubber_duck(d, 502, 116, 36)
        # Tennisball
        tx, ty, tr = 568, 162, 25
        d.ellipse((tx - tr, ty - tr, tx + tr, ty + tr), fill=(196, 252, 72, 255), outline=(255, 255, 232, 255), width=3)
        d.arc((tx - tr * 1.32, ty - tr * 0.78, tx - tr * 0.18, ty + tr * 0.78), 295, 65, fill=(255, 255, 255, 255), width=4)
        d.arc((tx + tr * 0.18, ty - tr * 0.78, tx + tr * 1.32, ty + tr * 0.78), 115, 245, fill=(255, 255, 255, 255), width=4)
        _draw_heart(d, 492, 174, 21, (255, 112, 148, 255), (255, 224, 236, 255))
        # Musiknote (Achtel)
        d.ellipse((556, 86, 574, 100), fill=(130, 248, 255, 255))
        d.line((572, 92, 572, 62, 588, 69), fill=(130, 248, 255, 255), width=5, joint="curve")
        _draw_star(d, 592, 108, 11, 3, 4, (255, 246, 175, 255), rot=0)
    c3 = _draw_glow_layer(c3, icons_bello, blur=8, halo_alpha=0.70)
    c3 = _draw_caption_pill(c3, "BELLO: QUIETSCH-ALARM!", (255, 224, 88, 255))
    save_asset("wall_k11_xray_dog.png", c3.convert("RGB").resize((192, 80), Image.LANCZOS), spr_dir, qa)


def build_all(spr_dir: Path, qa_path: Path | None, only_xrays: bool = False, art_dir: Path = DEFAULT_ART_DIR) -> None:
    spr_dir.mkdir(parents=True, exist_ok=True)
    sheets = {k: art_dir / fname for k, fname in SHEET_FILES.items()}
    loaded = {k: Image.open(p) for k, p in sheets.items()}
    qa: list[tuple[str, Image.Image]] = []

    if only_xrays:
        render_cute_xray_panels(spr_dir, loaded, qa)
        print(f"Track 11 Cute X-Rays: {len(qa)} Dateien + .r565 -> {spr_dir}")
        return

    # 1. Dr. Pfote (3x1, #00FF00, benutzerdefinierte X-Schnitte damit Kescher-Rand sauber bleibt!)
    s_vet = loaded["vet"]
    vet_wave = trim_and_fit(flood_key(crop_x_slice(s_vet, 0.0, 0.335), "green"), 180, 240, pad=4, align="bottom")
    vet_thermo = trim_and_fit(flood_key(crop_x_slice(s_vet, 0.34, 0.618), "green"), 180, 240, pad=4, align="bottom")
    vet_net = trim_and_fit(flood_key(crop_x_slice(s_vet, 0.618, 1.0), "green", inner_holes=True), 200, 280, pad=4, align="bottom")
    save_asset("prop_k11_vet_wave.png", vet_wave, spr_dir, qa)
    save_asset("prop_k11_vet_thermo.png", vet_thermo, spr_dir, qa)
    save_asset("prop_k11_vet_net.png", vet_net, spr_dir, qa)

    # 2. Bello Bernhardiner (3x1, #00FF00, benutzerdefinierte X-Schnitte ohne Schwanz-Anschnitt)
    s_bello = loaded["bello"]
    b_sleep = trim_and_fit(flood_key(crop_x_slice(s_bello, 0.0, 0.365), "green"), 160, 104, pad=2, align="bottom", top_reserve=14)
    draw_stroke_text(b_sleep, (96, 22), "z", 16, fill=(130, 175, 255, 255), stroke_w=2)
    draw_stroke_text(b_sleep, (112, 13), "Z", 22, fill=(110, 155, 255, 255), stroke_w=3)
    b_awake = trim_and_fit(flood_key(crop_x_slice(s_bello, 0.365, 0.665), "green"), 160, 104, pad=2, align="bottom")
    b_bark = trim_and_fit(flood_key(crop_x_slice(s_bello, 0.665, 1.0), "green"), 160, 104, pad=2, align="bottom", top_reserve=12)
    draw_stroke_text(b_bark, (38, 16), "WUFF!", 18, fill=(255, 72, 62, 255), stroke_fill=(255, 255, 255, 255), stroke_w=3)
    save_asset("prop_k11_dog_sleep.png", b_sleep, spr_dir, qa)
    save_asset("prop_k11_dog_awake.png", b_awake, spr_dir, qa)
    save_asset("prop_k11_dog_bark.png", b_bark, spr_dir, qa)

    # 3. 6 Tierarzt-Patienten (3x2, #FF00FF)
    s_pets = loaded["pets"]
    p_cone = trim_and_fit(flood_key(crop_cell(s_pets, 2, 3, 0, 0), "magenta"), 72, 72, pad=2, align="bottom")
    p_rabbit = trim_and_fit(flood_key(crop_cell(s_pets, 2, 3, 0, 1), "magenta"), 60, 80, pad=2, align="bottom")
    p_hamster = trim_and_fit(flood_key(crop_cell(s_pets, 2, 3, 0, 2), "magenta"), 80, 80, pad=2, align="center")
    p_parrot = trim_and_fit(flood_key(crop_cell(s_pets, 2, 3, 1, 0), "magenta"), 88, 76, pad=2, align="center")
    p_turtle = trim_and_fit(flood_key(crop_cell(s_pets, 2, 3, 1, 1), "magenta"), 96, 64, pad=2, align="bottom", top_reserve=12)
    draw_badge(p_turtle, (10, 1, 86, 17), "VORFAHRT", 10, bg=(255, 214, 70, 255), border=(40, 34, 24, 255), fg=(32, 26, 18, 255), radius=4)
    p_dobby = trim_and_fit(flood_key(crop_cell(s_pets, 2, 3, 1, 2), "magenta"), 96, 78, pad=2, align="bottom")
    save_asset("prop_k11_dog_cone.png", p_cone, spr_dir, qa)
    save_asset("prop_k11_rabbit.png", p_rabbit, spr_dir, qa)
    save_asset("prop_k11_hamster.png", p_hamster, spr_dir, qa)
    save_asset("prop_k11_parrot.png", p_parrot, spr_dir, qa)
    save_asset("prop_k11_turtle.png", p_turtle, spr_dir, qa)
    save_asset("prop_k11_dobby_patient.png", p_dobby, spr_dir, qa)

    # 4. 3 Katzenkoepfe + 2 Transportboxen + Leckerli-Glas (3x2, #00FF00, Border-Floodfill schuetzt gruene Augen!)
    s_cats = loaded["cats"]
    c_a = trim_and_fit(flood_key(crop_cell(s_cats, 2, 3, 0, 0), "green"), 64, 58, pad=1, align="bottom")
    c_b = trim_and_fit(flood_key(crop_cell(s_cats, 2, 3, 0, 1), "green"), 64, 58, pad=1, align="bottom")
    c_c = trim_and_fit(flood_key(crop_cell(s_cats, 2, 3, 0, 2), "green"), 64, 58, pad=1, align="bottom")
    c_car = trim_and_fit(flood_key(crop_cell(s_cats, 2, 3, 1, 0), "green", inner_holes=True), 104, 80, pad=2, align="bottom")
    c_carc = trim_and_fit(flood_key(crop_cell(s_cats, 2, 3, 1, 1), "green", inner_holes=True), 104, 80, pad=2, align="bottom")
    c_jar = trim_and_fit(flood_key(crop_cell(s_cats, 2, 3, 1, 2), "green"), 80, 72, pad=2, align="bottom")
    save_asset("prop_k11_catface_a.png", c_a, spr_dir, qa)
    save_asset("prop_k11_catface_b.png", c_b, spr_dir, qa)
    save_asset("prop_k11_catface_c.png", c_c, spr_dir, qa)
    save_asset("prop_k11_carrier.png", c_car, spr_dir, qa)
    save_asset("prop_k11_carrier_cat.png", c_carc, spr_dir, qa)
    save_asset("prop_k11_jar.png", c_jar, spr_dir, qa)

    # 5. 6 Praxis-Props (3x2, #FF00FF)
    s_props = loaded["props"]
    pr_jar_t = trim_and_fit(flood_key(crop_cell(s_props, 2, 3, 0, 0), "magenta"), 80, 72, pad=1, align="bottom", top_reserve=10)
    draw_stroke_text(pr_jar_t, (40, 10), "KLIRR!", 12, fill=(255, 76, 60, 255), stroke_fill=(255, 255, 255, 255), stroke_w=2)
    pr_thermo = trim_and_fit(flood_key(crop_cell(s_props, 2, 3, 0, 1), "magenta"), 64, 200, pad=2, align="center")
    pr_bowl = trim_and_fit(flood_key(crop_cell(s_props, 2, 3, 0, 2), "magenta"), 128, 64, pad=2, align="bottom")
    pr_plant = trim_and_fit(flood_key(crop_cell(s_props, 2, 3, 1, 0), "magenta"), 76, 112, pad=2, align="bottom")
    pr_bucket = trim_and_fit(flood_key(crop_cell(s_props, 2, 3, 1, 1), "magenta"), 68, 96, pad=2, align="bottom")
    pr_wet = trim_and_fit(flood_key(crop_cell(s_props, 2, 3, 1, 2), "magenta", inner_holes=True), 112, 152, pad=2, align="bottom")
    # Scharfes Warn-Schild auf gelbem A-Ständer
    draw_stroke_text(pr_wet, (45, 78), "VORSICHT", 12, fill=(32, 28, 22, 255), stroke_fill=(255, 232, 110, 255), stroke_w=1)
    draw_stroke_text(pr_wet, (45, 96), "NASS!", 15, fill=(210, 32, 28, 255), stroke_fill=(255, 240, 150, 255), stroke_w=1)
    save_asset("prop_k11_jar_tipped.png", pr_jar_t, spr_dir, qa)
    save_asset("prop_k11_thermo.png", pr_thermo, spr_dir, qa)
    save_asset("prop_k11_bowl.png", pr_bowl, spr_dir, qa)
    save_asset("prop_k11_plant.png", pr_plant, spr_dir, qa)
    save_asset("prop_k11_bucket.png", pr_bucket, spr_dir, qa)
    save_asset("prop_k11_wet.png", pr_wet, spr_dir, qa)

    # 6. 4 Wand-Panels (2x2, deckendes RGB, leichte Rand-Beschneidung gegen schwarze Trennlinie)
    s_pan = loaded["panels"]
    w_door = fit_cover_rgb(crop_cell(s_pan, 2, 2, 0, 0, inset=0.018), 200, 208)
    d_dr = ImageDraw.Draw(w_door)
    d_dr.rounded_rectangle((62, 147, 138, 164), radius=2, fill=(240, 232, 206), outline=(126, 98, 56), width=2)
    f_dr = load_font(10, bold=True)
    d_dr.text((100, 155), "DR. PFOTE", font=f_dr, fill=(44, 52, 42), anchor="mm")
    save_asset("wall_k11_door.png", w_door, spr_dir, qa)

    w_open = fit_cover_rgb(crop_cell(s_pan, 2, 2, 0, 1, inset=0.018), 200, 208)
    d_op = ImageDraw.Draw(w_open)
    d_op.rounded_rectangle((40, 16, 160, 42), radius=8, fill=(255, 224, 70), outline=(42, 86, 44), width=3)
    f_op = load_font(16, bold=True)
    d_op.text((100, 29), "FREIHEIT!", font=f_op, fill=(32, 78, 34), anchor="mm")
    # 4 waagerechte Streifen (unten = 1)
    sh = w_open.height // 4
    for k in range(4):
        part = w_open.crop((0, w_open.height - (k + 1) * sh, w_open.width, w_open.height - k * sh))
        save_asset(f"prop_k11_door_open_{k + 1}.png", part.convert("RGBA"), spr_dir, qa)

    w_aq = fit_cover_rgb(crop_cell(s_pan, 2, 2, 1, 0, inset=0.018), 176, 96)
    save_asset("wall_k11_aquarium.png", w_aq, spr_dir, qa)

    w_teeth = fit_cover_rgb(crop_cell(s_pan, 2, 2, 1, 1, inset=0.018), 96, 120)
    d_te = ImageDraw.Draw(w_teeth)
    d_te.rounded_rectangle((6, 6, 90, 26), radius=5, fill=(44, 134, 122), outline=(255, 255, 255), width=2)
    d_te.text((48, 16), "ZAHNPFLEGE!", font=load_font(10, bold=True), fill=(255, 255, 255), anchor="mm")
    save_asset("wall_k11_poster_teeth.png", w_teeth, spr_dir, qa)

    # 7. 2 Poster (2x1, 16:9, deckendes RGB)
    s_pos = loaded["posters"]
    w_fit = fit_cover_rgb(crop_cell(s_pos, 1, 2, 0, 0, inset=0.022), 150, 96)
    d_fi = ImageDraw.Draw(w_fit)
    d_fi.rounded_rectangle((12, 4, 138, 22), radius=5, fill=(40, 126, 146), outline=(255, 255, 255), width=2)
    d_fi.text((75, 13), "PFOTEN-FITNESS!", font=load_font(11, bold=True), fill=(255, 255, 255), anchor="mm")
    save_asset("wall_k11_poster_fit.png", w_fit, spr_dir, qa)

    w_wash = fit_cover_rgb(crop_cell(s_pos, 1, 2, 0, 1, inset=0.022), 96, 120)
    d_wa = ImageDraw.Draw(w_wash)
    d_wa.rounded_rectangle((3, 5, 93, 27), radius=5, fill=(214, 92, 132), outline=(255, 255, 255), width=2)
    d_wa.text((48, 16), "PFOTEN WASCHEN!", font=load_font(8, bold=True), fill=(255, 255, 255), anchor="mm")
    save_asset("wall_k11_poster_wash.png", w_wash, spr_dir, qa)

    # 8. 3 suesse, nicht-makabre Roentgen-Leuchtkaesten (192x80 RGB + .r565)
    render_cute_xray_panels(spr_dir, loaded, qa)

    print(f"Track 11 NB3 Rework: {len(qa)} Dateien + .r565 -> {spr_dir}")

    if qa_path:
        qa_path.parent.mkdir(parents=True, exist_ok=True)
        cols = 6
        cell_w, cell_h = 180, 160
        rows = (len(qa) + cols - 1) // cols
        sheet = Image.new("RGB", (cols * cell_w, rows * cell_h), (46, 52, 66))
        d = ImageDraw.Draw(sheet)
        f = load_font(10, bold=False)
        for idx, (name, im) in enumerate(qa):
            r = idx // cols
            c = idx % cols
            x0, y0 = c * cell_w, r * cell_h
            # Schachbrett-Hintergrund gegen Transparenz-Artefakte
            for yy in range(y0 + 20, y0 + cell_h - 4, 16):
                for xx in range(x0 + 4, x0 + cell_w - 4, 16):
                    col = (84, 90, 106) if (((xx - x0) // 16 + (yy - y0) // 16) % 2 == 0) else (62, 68, 82)
                    d.rectangle((xx, yy, min(x0 + cell_w - 4, xx + 16), min(y0 + cell_h - 4, yy + 16)), fill=col)
            sw, sh_i = im.size
            sc = min((cell_w - 16) / sw, (cell_h - 32) / sh_i)
            nw, nh = max(1, int(sw * sc)), max(1, int(sh_i * sc))
            rs = im.convert("RGBA").resize((nw, nh), Image.LANCZOS)
            px = x0 + (cell_w - nw) // 2
            py = y0 + 22 + (cell_h - 28 - nh) // 2
            sheet.paste(rs, (px, py), rs)
            short = name.replace("prop_k11_", "p:").replace("wall_k11_", "w:").replace(".png", "")
            d.text((x0 + 6, y0 + 4), f"{short} ({sw}x{sh_i})", font=f, fill=(240, 244, 250))
        sheet.save(qa_path)
        print(f"QA-Sheet: {qa_path}")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--art-dir", default=str(DEFAULT_ART_DIR))
    ap.add_argument("--out", default=str(SPR_DIR))
    ap.add_argument("--qa", default=None)
    ap.add_argument("--only-xrays", action="store_true")
    args = ap.parse_args()
    build_all(Path(args.out), Path(args.qa) if args.qa else None, only_xrays=args.only_xrays, art_dir=Path(args.art_dir))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
