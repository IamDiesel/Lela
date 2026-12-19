"""Builds modular 112x96 driver & recolorable kart RGBA PNG sprites from Nano Banana 3 sheets.

Generates:
  1) 16 kart layers in sd_games_examples/lola_kart/sprites/:
       body_<kid>.png, body_<kid>_lip.png, body_<kid>_turn.png, body_<kid>_turn_lip.png
     for kid in ("classic", "zoomie", "karton", "buggy")
  2) 18 driver sprites in sd_games_examples/lola_kart/sprites/:
       drv_<did>.png, drv_<did>_turn.png
     for did in ("lola", "snuggles", "fox", "duck", "orange", "baby", "dobby", "peng_m", "peng_f")
  3) Two verification contact sheets in conversation scratch/:
       - modular_kart_alignment_check.png (composited body + drv + lip across karts/drivers)
       - modular_kart_colors_preview.png (4 karts x 8 paint colors using exact C++ recolor logic)
"""

import argparse
from collections import deque
import http.client
import math
import os
from pathlib import Path
import urllib.parse
import uuid
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

REPO_ROOT = Path(__file__).resolve().parents[1]
SPR_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart" / "sprites"
ARTIFACTS_DIR = Path(
    r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad"
)
SCRATCH_DIR = ARTIFACTS_DIR / "scratch"

KARTS_SHEET = ARTIFACTS_DIR / "modular_racing_karts_sheet_v8_1797463005841.jpg"
KARTS_18_58_SHEET = ARTIFACTS_DIR / "modular_racing_karts_18_58_sheet_1797468514375.jpg"
DRV_A_SHEET = ARTIFACTS_DIR / "kart_drivers_concept_sheet_1797460078744.jpg"
DRV_A_18_58_SHEET = ARTIFACTS_DIR / "kart_drivers_a_18_58_sheet_1797468523320.jpg"
DRV_B_SHEET = ARTIFACTS_DIR / "kart_drivers_rear_sheet_v2_1797460093171.jpg"
DRV_B_18_58_SHEET = ARTIFACTS_DIR / "kart_drivers_b_18_58_clean_1797468723127.jpg"
DRV_C_SHEET = ARTIFACTS_DIR / "kart_drivers_rear_sheet_v2_1797460147694.jpg"
DRV_C_18_58_SHEET = ARTIFACTS_DIR / "kart_drivers_c_18_58_sheet_v2_1797468451559.jpg"

CANVAS_W = 112
CANVAS_H = 96

KART_COLORS = [
    ("Kirschrot",  (225, 29, 72)),
    ("Lola-Pink",  (236, 72, 153)),
    ("Ozeanblau",  (24, 144, 245)),
    ("Smaragd",    (28, 185, 84)),
    ("Sonnengelb", (245, 198, 22)),
    ("Tuerkis",    (20, 196, 196)),
    ("Lavendel",   (155, 89, 246)),
    ("Perlweiss",  (232, 238, 246)),
]


def chroma_key_extract(cell_img: Image.Image, mode: str, inner_thresh: int = 135) -> Image.Image:
    """BFS border flood-fill + inner chroma pocket removal with soft alpha & edge despill."""
    arr = np.array(cell_img.convert("RGB"), dtype=np.int16)
    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
    h, w = r.shape

    if mode == "green":
        bg_score = g - np.maximum(r, b)
        flood_cand = bg_score > 80
        inner_seed_mask = (bg_score > inner_thresh) & (g > 155) & (r < 120) & (b < 120)
    else:
        bg_score = np.minimum(r, b) - g
        # Crimson kart paint (#E11D48) has bg_score ~43; keep flood_cand > 82 so it NEVER leaks into red paint!
        flood_cand = (bg_score > 82) & (r > 105) & (b > 105)
        inner_seed_mask = (bg_score > min(inner_thresh, 95)) & (r > 120) & (b > 120)

    outer_bg = np.zeros((h, w), dtype=bool)
    q = deque()
    for x in range(w):
        if flood_cand[0, x]:
            outer_bg[0, x] = True
            q.append((0, x))
        if flood_cand[h - 1, x] and not outer_bg[h - 1, x]:
            outer_bg[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(1, h - 1):
        if flood_cand[y, 0] and not outer_bg[y, 0]:
            outer_bg[y, 0] = True
            q.append((y, 0))
        if flood_cand[y, w - 1] and not outer_bg[y, w - 1]:
            outer_bg[y, w - 1] = True
            q.append((y, w - 1))

    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not outer_bg[ny, nx] and flood_cand[ny, nx]:
                outer_bg[ny, nx] = True
                q.append((ny, nx))

    pure_bg = outer_bg | inner_seed_mask
    # Expand inner/outer background 1px into strong chroma fringe (>75) for clean spokes/corners
    iq = deque(zip(*np.where(pure_bg)))
    while iq:
        cy, cx = iq.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not pure_bg[ny, nx] and (
                (bg_score[ny, nx] > 75) if mode == "green" else (bg_score[ny, nx] > 78 and b[ny, nx] > 95)
            ):
                pure_bg[ny, nx] = True
                iq.append((ny, nx))

    near_bg = pure_bg.copy()
    near_bg[1:, :] |= pure_bg[:-1, :]
    near_bg[:-1, :] |= pure_bg[1:, :]
    near_bg[:, 1:] |= pure_bg[:, :-1]
    near_bg[:, :-1] |= pure_bg[:, 1:]

    # 1px soft alpha ramp + despill only on pixels immediately bordering background
    soft_alpha = np.clip((78.0 - bg_score) / (78.0 - 24.0) * 255.0, 0, 255)
    alpha = np.where(pure_bg, 0, np.where(near_bg & (bg_score > 24), soft_alpha, 255)).astype(np.uint8)

    fringe = near_bg & (~pure_bg) & (bg_score > 16)
    if mode == "green":
        cap = np.maximum(r, b) + 6
        r_out, b_out = r, b
        g_out = np.where(fringe, np.minimum(g, cap), g)
    else:
        cap = np.maximum(g, 0) + 6
        r_out = np.where(fringe, np.minimum(r, cap), r)
        g_out = g
        b_out = np.where(fringe, np.minimum(b, cap), b)

    rgba = np.stack([r_out, g_out, b_out, alpha], axis=-1).astype(np.uint8)
    cut = Image.fromarray(rgba, "RGBA")
    bbox = cut.getbbox()
    if bbox:
        pad = 2
        cut = cut.crop((
            max(0, bbox[0] - pad),
            max(0, bbox[1] - pad),
            min(cut.width, bbox[2] + pad),
            min(cut.height, bbox[3] + pad),
        ))
    return cut


def split_grid(sheet_path: Path, rows: int, cols: int, mode: str, inner_thresh: int = 62):
    sheet = Image.open(sheet_path).convert("RGB")
    cw = sheet.width / cols
    ch = sheet.height / rows
    mx = cw * 0.02
    my = ch * 0.015
    grid = []
    for r in range(rows):
        row_items = []
        for c in range(cols):
            x0 = int(round(c * cw + (mx if c > 0 else 0)))
            x1 = int(round((c + 1) * cw - (mx if c + 1 < cols else 0)))
            y0 = int(round(r * ch + (my if r > 0 else 0)))
            y1 = int(round((r + 1) * ch - (my if r + 1 < rows else 0)))
            cell = sheet.crop((x0, y0, x1, y1))
            row_items.append(chroma_key_extract(cell, mode, inner_thresh=inner_thresh))
        grid.append(row_items)
    return grid


def fit_place(cut: Image.Image, target_w: int, target_h: int, anchor_cx: int, anchor_by: int, shadow_rx: int = 0, contact_shadow: bool = False) -> Image.Image:
    scale = min(target_w / max(1, cut.width), target_h / max(1, cut.height))
    nw = max(1, int(round(cut.width * scale)))
    nh = max(1, int(round(cut.height * scale)))
    resized = cut.resize((nw, nh), Image.Resampling.LANCZOS)

    canvas = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
    px = int(round(anchor_cx - nw * 0.5))
    py = int(round(anchor_by - nh))
    if contact_shadow:
        kart_layer = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
        kart_layer.alpha_composite(resized, (px, py))
        ka = np.array(kart_layer, dtype=np.uint8)[:, :, 3]
        shad = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
        sd = ImageDraw.Draw(shad)
        col_pts = []
        for x in range(CANVAS_W):
            ys = np.where(ka[:, x] > 128)[0]
            if len(ys) > 0:
                col_pts.append((x, int(ys.max())))
        for i, (x, my) in enumerate(col_pts):
            # Track lowest nearby column baseline so tires & underbody get an anchored perspective patch
            win = [p[1] for p in col_pts[max(0, i - 3):min(len(col_pts), i + 4)]]
            by = max(win) if win else my
            sd.rectangle([x - 1, max(0, by - 2), x + 1, min(CANVAS_H - 1, by + 3)], fill=(10, 15, 28, 128))
        shad = shad.filter(ImageFilter.GaussianBlur(1.4))
        canvas.alpha_composite(shad)
        canvas.alpha_composite(kart_layer)
        return canvas
    if shadow_rx > 0:
        d = ImageDraw.Draw(canvas)
        d.ellipse(
            [anchor_cx - shadow_rx, anchor_by - 6, anchor_cx + shadow_rx, anchor_by + 3],
            fill=(10, 15, 28, 120),
        )
    canvas.alpha_composite(resized, (px, py))
    return canvas


def build_lip_mask(kid: str, angle: str) -> np.ndarray:
    """Returns boolean (H, W) mask selecting only the rear/cockpit lip that covers the driver's lower hips."""
    yy, xx = np.mgrid[0:CANVAS_H, 0:CANVAS_W]
    if angle == "rear":
        lip_y = {
            "classic": 52,
            "zoomie":  53,
            "karton":  53,
            "buggy":   55,
        }[kid]
        return (yy >= lip_y) & (xx >= 22) & (xx <= 90)
    elif angle == "soft":
        y0_left, y1_right = {
            "classic": (50, 57),
            "zoomie":  (51, 58),
            "karton":  (51, 59),
            "buggy":   (53, 60),
        }[kid]
        t = np.clip((xx - 22.0) / 56.0, 0.0, 1.0)
        line_y = y0_left + (y1_right - y0_left) * t
        return (yy >= line_y) & (xx >= 18) & (xx <= 90)
    elif angle == "turn":
        y0_left, y1_right = {
            "classic": (48, 60),
            "zoomie":  (49, 61),
            "karton":  (49, 63),
            "buggy":   (51, 63),
        }[kid]
        t = np.clip((xx - 26.0) / 52.0, 0.0, 1.0)
        line_y = y0_left + (y1_right - y0_left) * t
        return (yy >= line_y) & (xx >= 18) & (xx <= 88)
    else:  # "drift" (~58 deg)
        y0_left, y1_right = {
            "classic": (49, 63),
            "zoomie":  (50, 64),
            "karton":  (50, 65),
            "buggy":   (52, 65),
        }[kid]
        t = np.clip((xx - 22.0) / 56.0, 0.0, 1.0)
        line_y = y0_left + (y1_right - y0_left) * t
        return (yy >= line_y) & (xx >= 14) & (xx <= 88)


def draw_steering_wheel(
    cx: float,
    cy: float,
    rx: float,
    ry: float,
    tilt_deg: float = 0.0,
    rim_w: float = 2.2,
    mode: str = "front",
    col_dx: float = 0.0,
    col_dy: float = 7.0,
) -> Image.Image:
    """Renders a 4x-supersampled hollow cartoon steering wheel on a 112x96 RGBA canvas.

    Uses strictly neutral ink/charcoal/brushed-silver colors so firmware recolor_paint
    never tints the steering wheel. Interior cutouts stay 100% transparent.
    """
    ss = 4
    w, h = CANVAS_W * ss, CANVAS_H * ss
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    rad = math.radians(tilt_deg)
    cos_a = math.cos(rad)
    sin_a = math.sin(rad)

    def xform(u: float, v: float) -> tuple[float, float]:
        x = cx + u * cos_a - v * sin_a
        y = cy + u * sin_a + v * cos_a
        return x * ss, y * ss

    def poly_pts(pts_uv: list[tuple[float, float]]) -> list[tuple[float, float]]:
        return [xform(u, v) for u, v in pts_uv]

    # Neutral ink & metallic palette (immune to red-paint detector)
    ink = (20, 24, 34, 255)
    col_dark = (36, 42, 54, 255)
    col_hi = (88, 98, 118, 255)
    rim_shadow = (28, 33, 43, 255)
    rim_base = (48, 55, 68, 255)
    rim_hi = (84, 94, 112, 255)
    rim_spec = (126, 138, 158, 255)
    spoke_dark = (78, 88, 104, 255)
    spoke_mid = (144, 156, 174, 255)
    spoke_hi = (196, 206, 222, 255)

    # 1) Steering column shaft from hub toward front cowl (tucks behind kart lip)
    sx0, sy0 = cx * ss, cy * ss
    sx1, sy1 = (cx + col_dx) * ss, (cy + col_dy) * ss
    d.line([(sx0, sy0), (sx1, sy1)], fill=ink, width=int(round(3.6 * ss)))
    d.line([(sx0, sy0), (sx1, sy1)], fill=col_dark, width=int(round(2.2 * ss)))
    d.line([(sx0 - 0.3 * ss, sy0 - 0.3 * ss), (sx1 - 0.3 * ss, sy1 - 0.3 * ss)], fill=col_hi, width=int(round(0.8 * ss)))

    # Helper to draw a spoke bar cleanly behind the rim outline
    def draw_spoke(u0: float, v0: float, u1: float, v1: float, half_t: float):
        dx = u1 - u0
        dy = v1 - v0
        ln = max(1e-4, math.hypot(dx, dy))
        nx, ny = -dy / ln, dx / ln
        pad = 0.75
        out_pts = poly_pts([
            (u0 + nx * (half_t + pad), v0 + ny * (half_t + pad)),
            (u1 + nx * (half_t + pad), v1 + ny * (half_t + pad)),
            (u1 - nx * (half_t + pad), v1 - ny * (half_t + pad)),
            (u0 - nx * (half_t + pad), v0 - ny * (half_t + pad)),
        ])
        d.polygon(out_pts, fill=ink)
        in_pts = poly_pts([
            (u0 + nx * half_t, v0 + ny * half_t),
            (u1 + nx * half_t, v1 + ny * half_t),
            (u1 - nx * half_t, v1 - ny * half_t),
            (u0 - nx * half_t, v0 - ny * half_t),
        ])
        d.polygon(in_pts, fill=spoke_mid)
        hi_pts = poly_pts([
            (u0 - nx * 0.25, v0 - ny * 0.25),
            (u1 - nx * 0.25, v1 - ny * 0.25),
            (u1 - nx * half_t, v1 - ny * half_t),
            (u0 - nx * half_t, v0 - ny * half_t),
        ])
        d.polygon(hi_pts, fill=spoke_hi)

    # 2) Spokes & center hub
    if mode == "side":
        # Slim side profile: central metal strut from near-side rim to far-side + hub boss
        draw_spoke(0.0, 0.0, -rx * 0.65, 0.5, half_t=0.85)
        draw_spoke(0.0, 0.0, 0.0, ry * 0.85, half_t=0.75)
    else:
        # 3-spoke sport racing wheel
        draw_spoke(0.0, 0.3, -rx * 0.88, 0.4, half_t=0.95)
        draw_spoke(0.0, 0.3, rx * 0.88, 0.4, half_t=0.95)
        draw_spoke(0.0, 0.3, 0.0, ry * 0.88, half_t=0.95)

    # Center hub cap (drawn at local origin)
    hrx = 2.0 if mode == "side" else 2.9
    hry = 2.5 if mode == "side" else 2.3
    hub_steps = 28
    def draw_local_ellipse(erx: float, ery: float, col: tuple[int, int, int, int], dy_off: float = 0.0):
        pts = [
            xform(erx * math.cos(2.0 * math.pi * k / hub_steps),
                  dy_off + ery * math.sin(2.0 * math.pi * k / hub_steps))
            for k in range(hub_steps)
        ]
        d.polygon(pts, fill=col)

    draw_local_ellipse(hrx + 0.8, hry + 0.8, ink)
    draw_local_ellipse(hrx, hry, spoke_mid)
    draw_local_ellipse(hrx * 0.58, hry * 0.55, col_dark)
    draw_local_ellipse(hrx * 0.32, hry * 0.28, col_hi, dy_off=-0.35)

    # 3) Hollow outer rim (thick ring via dense quad strips along ellipse -> hole stays 100% alpha=0)
    steps = 72
    rim_half = rim_w * 0.5
    ink_pad = 0.75

    def ring_band(r_in: float, r_out: float, t_start: int, t_end: int, fill_col: tuple[int, int, int, int]):
        for k in range(t_start, t_end):
            a0 = 2.0 * math.pi * k / steps
            a1 = 2.0 * math.pi * (k + 1) / steps
            c0, s0 = math.cos(a0), math.sin(a0)
            c1, s1 = math.cos(a1), math.sin(a1)
            p00 = xform((rx + r_out) * c0, (ry + r_out) * s0)
            p01 = xform((rx + r_out) * c1, (ry + r_out) * s1)
            p11 = xform((rx + r_in) * c1, (ry + r_in) * s1)
            p10 = xform((rx + r_in) * c0, (ry + r_in) * s0)
            d.polygon([p00, p01, p11, p10], fill=fill_col)

    # Outer & inner ink rim envelope
    ring_band(-(rim_half + ink_pad), +(rim_half + ink_pad), 0, steps, ink)
    # Main charcoal rim
    ring_band(-rim_half, +rim_half, 0, steps, rim_base)
    # Lower rim shadow (theta in [0..pi], positive sin -> bottom half)
    ring_band(-rim_half, +rim_half * 0.75, 0, steps // 2, rim_shadow)
    # Upper rim lighter grip (theta in [pi..2*pi], negative sin -> top half)
    ring_band(-rim_half * 0.85, +rim_half * 0.85, steps // 2, steps, rim_hi)
    # Top specular center highlight
    ring_band(-rim_half * 0.25, +rim_half * 0.50, int(steps * 0.58), int(steps * 0.92), rim_spec)

    return im.resize((CANVAS_W, CANVAS_H), Image.Resampling.LANCZOS)


def recolor_paint_exact(im: Image.Image, rgb: tuple[int, int, int]) -> Image.Image:
    """Exact replica of firmware ViewLuaGame::l_gfx_recolor_paint (via RGB565 roundtrip)."""
    arr = np.array(im.convert("RGBA"), dtype=np.int32)
    r, g, b, a = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2], arr[:, :, 3]
    # Simulate RGB565 quantization like ESP32 decoded PNGs
    r5 = (r >> 3) * 255 // 31
    g6 = (g >> 2) * 255 // 63
    b5 = (b >> 3) * 255 // 31

    max_gb = np.maximum(g6, b5)
    min_gb = np.minimum(g6, b5)

    # Match saturated crimson paint; preserve dark outlines, grey tires/rims, brown cardboard,
    # and bright glowing peach-pink paw-print taillights (where G/B are elevated).
    paint = (
        (a > 16)
        & (r5 > 68)
        & ((r5 - max_gb) > 28)
        & (r5 * 100 > g6 * 145)
        & (r5 * 100 > b5 * 135)
    )

    tr, tg, tb = rgb
    lum = np.clip(r5.astype(np.float32) / 212.0, 0.20, 1.22)
    denom = np.maximum(1, r5).astype(np.float32)
    sat = np.minimum(1.0, (r5 - min_gb).astype(np.float32) / denom)
    hi = min_gb.astype(np.float32)

    nr = np.clip(np.rint(hi * (1.0 - sat * 0.88) + tr * lum * sat + hi * 0.24), 0, 255).astype(np.uint8)
    ng = np.clip(np.rint(hi * (1.0 - sat * 0.88) + tg * lum * sat + hi * 0.24), 0, 255).astype(np.uint8)
    nb = np.clip(np.rint(hi * (1.0 - sat * 0.88) + tb * lum * sat + hi * 0.24), 0, 255).astype(np.uint8)

    out = arr.astype(np.uint8).copy()
    out[:, :, 0] = np.where(paint, nr, r)
    out[:, :, 1] = np.where(paint, ng, g)
    out[:, :, 2] = np.where(paint, nb, b)
    return Image.fromarray(out, "RGBA")


def build_all():
    SPR_DIR.mkdir(parents=True, exist_ok=True)
    SCRATCH_DIR.mkdir(parents=True, exist_ok=True)

    # 1) Karts (4 rows x 4 angles: rear 0°, soft 18°, turn 38°, drift 58°, magenta bg)
    kart_ids = ["classic", "zoomie", "karton", "buggy"]
    karts_grid = split_grid(KARTS_SHEET, 4, 2, "magenta", inner_thresh=130)
    karts_18_58 = split_grid(KARTS_18_58_SHEET, 4, 2, "magenta", inner_thresh=130)
    karts_out = {}
    for row_idx, kid in enumerate(kart_ids):
        raw_angles = {
            "rear":  (karts_grid[row_idx][0],  86, 62),
            "soft":  (karts_18_58[row_idx][0], 92, 62),
            "turn":  (karts_grid[row_idx][1],  98, 62),
            "drift": (karts_18_58[row_idx][1], 104, 62),
        }
        karts_out[kid] = {}
        for ang, (cut_im, mw, mh) in raw_angles.items():
            body = fit_place(cut_im, mw, mh, anchor_cx=56, anchor_by=90, contact_shadow=True)
            mask = build_lip_mask(kid, ang)
            arr_b = np.array(body, dtype=np.uint8)
            lip = Image.fromarray(np.where(mask[:, :, None], arr_b, 0).astype(np.uint8), "RGBA")
            suf = "" if ang == "rear" else f"_{ang}"
            body.save(SPR_DIR / f"body_{kid}{suf}.png", "PNG")
            lip.save(SPR_DIR / f"body_{kid}{suf}_lip.png", "PNG")
            karts_out[kid][ang] = (body, lip)

    # 2) Drivers (9 drivers x 4 angles across 6 sheets)
    grid_a = split_grid(DRV_A_SHEET, 2, 2, "green", inner_thresh=135)
    grid_a2 = split_grid(DRV_A_18_58_SHEET, 2, 2, "green", inner_thresh=135)
    grid_b = split_grid(DRV_B_SHEET, 4, 2, "magenta", inner_thresh=135)
    grid_b2 = split_grid(DRV_B_18_58_SHEET, 4, 2, "magenta", inner_thresh=135)
    grid_c = split_grid(DRV_C_SHEET, 3, 2, "green", inner_thresh=135)
    grid_c2 = split_grid(DRV_C_18_58_SHEET, 3, 2, "green", inner_thresh=135)

    raw_drivers = [
        ("lola",     grid_a[0][0], grid_a2[0][0], grid_a[0][1], grid_a2[0][1]),
        ("duck",     grid_a[1][0], grid_a2[1][0], grid_a[1][1], grid_a2[1][1]),
        ("snuggles", grid_b[0][0], grid_b2[0][0], grid_b[0][1], grid_b2[0][1]),
        ("fox",      grid_b[1][0], grid_b2[1][0], grid_b[1][1], grid_b2[1][1]),
        ("orange",   grid_b[2][0], grid_b2[2][0], grid_b[2][1], grid_b2[2][1]),
        ("baby",     grid_b[3][0], grid_b2[3][0], grid_b[3][1], grid_b2[3][1]),
        ("dobby",    grid_c[0][0], grid_c2[0][0], grid_c[0][1], grid_c2[0][1]),
        ("peng_m",   grid_c[1][0], grid_c2[1][0], grid_c[1][1], grid_c2[1][1]),
        ("peng_f",   grid_c[2][0], grid_c2[2][0], grid_c[2][1], grid_c2[2][1]),
    ]

    drv_out = {}
    for did, cut_r, cut_s, cut_t, cut_d in raw_drivers:
        if did == "dobby":
            im_r = fit_place(cut_r, 54, 34, anchor_cx=56, anchor_by=62)
            im_s = fit_place(cut_s, 55, 35, anchor_cx=55, anchor_by=62)
            im_t = fit_place(cut_t, 56, 36, anchor_cx=54, anchor_by=62)
            im_d = fit_place(cut_d, 58, 36, anchor_cx=51, anchor_by=62)
        elif did in ("duck", "peng_m", "peng_f"):
            im_r = fit_place(cut_r, 50, 56, anchor_cx=56, anchor_by=64)
            im_s = fit_place(cut_s, 53, 56, anchor_cx=55, anchor_by=64)
            im_t = fit_place(cut_t, 56, 56, anchor_cx=55, anchor_by=64)
            im_d = fit_place(cut_d, 62, 54, anchor_cx=52, anchor_by=64)
        elif did == "snuggles":
            im_r = fit_place(cut_r, 52, 55, anchor_cx=56, anchor_by=64)
            im_s = fit_place(cut_s, 56, 54, anchor_cx=55, anchor_by=64)
            im_t = fit_place(cut_t, 58, 54, anchor_cx=55, anchor_by=64)
            im_d = fit_place(cut_d, 66, 52, anchor_cx=50, anchor_by=64)
        else:
            im_r = fit_place(cut_r, 52, 53, anchor_cx=56, anchor_by=64)
            im_s = fit_place(cut_s, 56, 53, anchor_cx=55, anchor_by=64)
            im_t = fit_place(cut_t, 58, 53, anchor_cx=55, anchor_by=64)
            im_d = fit_place(cut_d, 66, 52, anchor_cx=50, anchor_by=64)

        im_r.save(SPR_DIR / f"drv_{did}.png", "PNG")
        im_s.save(SPR_DIR / f"drv_{did}_soft.png", "PNG")
        im_t.save(SPR_DIR / f"drv_{did}_turn.png", "PNG")
        im_d.save(SPR_DIR / f"drv_{did}_drift.png", "PNG")
        drv_out[did] = {"rear": im_r, "soft": im_s, "turn": im_t, "drift": im_d}

    # 3) 4-Angle Visual Alignment Contact Sheet (0° | 18° | 38° | 58° Drift)
    combos = [
        ("lola",     "zoomie",  KART_COLORS[1][1]),
        ("duck",     "karton",  KART_COLORS[2][1]),
        ("dobby",    "classic", KART_COLORS[5][1]),
        ("snuggles", "buggy",   KART_COLORS[3][1]),
        ("fox",      "zoomie",  KART_COLORS[4][1]),
        ("peng_f",   "classic", KART_COLORS[6][1]),
    ]
    cw, ch = CANVAS_W * 4 + 16, CANVAS_H + 22
    align_im = Image.new("RGBA", (cw + 20, len(combos) * ch + 20), (22, 30, 48, 255))
    ad = ImageDraw.Draw(align_im)
    ang_order = [("rear", "0 deg"), ("soft", "18 deg"), ("turn", "38 deg"), ("drift", "58 deg DRIFT")]
    for idx, (did, kid, col_rgb) in enumerate(combos):
        ox = 10
        oy = 10 + idx * ch
        ad.rectangle([ox, oy, ox + cw - 4, oy + ch - 6], fill=(54, 66, 88, 255), outline=(100, 116, 139, 255))
        ad.text((ox + 6, oy + 3), f"{did} + {kid}   (0 -> 18 -> 38 -> 58 DRIFT)", fill=(248, 250, 252, 255))
        for ai, (ang, _) in enumerate(ang_order):
            bk, lk = karts_out[kid][ang]
            dk = drv_out[did][ang]
            comp = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
            comp.alpha_composite(recolor_paint_exact(bk, col_rgb))
            comp.alpha_composite(dk)
            comp.alpha_composite(recolor_paint_exact(lk, col_rgb))
            align_im.alpha_composite(comp, (ox + 4 + ai * CANVAS_W, oy + 16))
    align_im.save(SCRATCH_DIR / "modular_kart_4angle_check.png", "PNG")

    # 4) Recoloring Verification Grid (4 karts x 8 paint colors at 58° drift!)
    col_im = Image.new("RGBA", (len(KART_COLORS) * CANVAS_W + 20, len(kart_ids) * (CANVAS_H + 14) + 28), (30, 41, 59, 255))
    cd = ImageDraw.Draw(col_im)
    for ci, (cname, crgb) in enumerate(KART_COLORS):
        cx = 10 + ci * CANVAS_W
        cd.rectangle([cx + 4, 4, cx + 18, 18], fill=crgb + (255,), outline=(255, 255, 255, 255))
        cd.text((cx + 22, 6), cname, fill=(248, 250, 252, 255))
        for ri, kid in enumerate(kart_ids):
            cy = 24 + ri * (CANVAS_H + 14)
            col_im.alpha_composite(recolor_paint_exact(karts_out[kid]["drift"][0], crgb), (cx, cy))
            if ci == 0:
                cd.text((cx + 4, cy + CANVAS_H), kid, fill=(148, 163, 184, 255))
    col_im.save(SCRATCH_DIR / "modular_kart_colors_preview.png", "PNG")
    print(f"Generated 32 kart PNGs + 36 driver PNGs in {SPR_DIR}")


def upload_to_tab5(ip: str):
    game_dir = REPO_ROOT / "sd_games_examples" / "lola_kart"
    files = [game_dir / "main.lua"]
    files.extend(sorted(SPR_DIR.glob("body_*.png")))
    files.extend(sorted(SPR_DIR.glob("drv_*.png")))
    print(f"Uploading {len(files)} files to http://{ip}/api/games/upload ...")
    for idx, fpath in enumerate(files, 1):
        rel = fpath.relative_to(game_dir).as_posix()
        payload = fpath.read_bytes()
        boundary = "----LelaBoundary" + uuid.uuid4().hex
        ctype = "text/plain" if rel.endswith(".lua") else "image/png"
        head = (
            f"--{boundary}\r\n"
            f'Content-Disposition: form-data; name="file"; filename="{os.path.basename(rel)}"\r\n'
            f"Content-Type: {ctype}\r\n\r\n"
        ).encode("utf-8")
        tail = f"\r\n--{boundary}--\r\n".encode("utf-8")
        body = head + payload + tail

        q = urllib.parse.urlencode({"id": "lola_kart", "path": rel})
        conn = http.client.HTTPConnection(ip, 80, timeout=15)
        conn.request(
            "POST",
            f"/api/games/upload?{q}",
            body=body,
            headers={
                "Content-Type": f"multipart/form-data; boundary={boundary}",
                "Content-Length": str(len(body)),
            },
        )
        resp = conn.getresponse()
        txt = resp.read().decode("utf-8", errors="replace")
        conn.close()
        if resp.status != 200 or '"target":"sd"' not in txt:
            raise RuntimeError(f"Upload failed for {rel}: HTTP {resp.status} {txt}")
        if idx % 10 == 0 or idx == len(files):
            print(f"  [{idx}/{len(files)}] {rel} -> OK")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--upload", help="Tab5 IP address to upload main.lua + modular sprites via WLAN")
    args = ap.parse_args()
    build_all()
    if args.upload:
        upload_to_tab5(args.upload)


if __name__ == "__main__":
    main()
