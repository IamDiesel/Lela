"""Slices and packages all new unlockable kart, driver costume skin, and Golden Treat sprites.

Generates in sd_games_examples/lola_kart/sprites/:
  - 70 kart PNGs: body_<kid>[_<ang>].png + body_<kid>[_<ang>]_lip.png
    for kid in ("gokart", "cart", "sauger", "sled", "rocket")
  - 63 driver costume PNGs: drv_<did>_skin[_<ang>].png
    for did in ("lola", "snuggles", "fox", "duck", "orange", "baby", "dobby", "peng_m", "peng_f")
  - 1 collectible icon PNG: prop_gold_treat.png (64x64 RGBA)
And two visual QA contact sheets in artifact scratch/:
  - qa_new_karts.png
  - qa_new_driver_skins.png
"""

import argparse
from collections import deque
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

from build_modular_kart_sprites import (
    ARTIFACTS_DIR,
    CANVAS_H,
    CANVAS_W,
    SCRATCH_DIR,
    SPR_DIR,
    chroma_key_extract,
    draw_steering_wheel,
    fit_place,
    recolor_paint_exact,
    split_grid,
)

# 4x2 cell order:
#   row 0: [rear, soft, turn, drift]
#   row 1: [side, front_turn, front, (unused dup)]
ANGLES = [
    ("rear",       "",            0, 0),
    ("soft",       "_soft",       0, 1),
    ("turn",       "_turn",       0, 2),
    ("drift",      "_drift",      0, 3),
    ("side",       "_side",       1, 0),
    ("front_turn", "_front_turn", 1, 1),
    ("front",      "_front",      1, 2),
]

KART_SHEETS = {
    "gokart": ARTIFACTS_DIR / "turbo_gokart_spritesheet_v2_1797819898809.jpg",
    "cart":   ARTIFACTS_DIR / "lachs_wagen_sheet_v2_1797819894830.jpg",
    "sauger": ARTIFACTS_DIR / "saug_jet_turnaround_sheet_v2_1797819887522.jpg",
    "sled":   ARTIFACTS_DIR / "kufen_express_turnaround_sheet_v3_1797819903041.jpg",
    "rocket": ARTIFACTS_DIR / "traum_rakete_turnaround_sheet_v3_1797819934824.jpg",
}

SKIN_SHEETS = {
    "lola":     ARTIFACTS_DIR / "astronauten_lola_turnaround_1797819946568.jpg",
    "snuggles": ARTIFACTS_DIR / "gentleman_snuggles_turnaround_sheet_v2_1797819993258.jpg",
    "fox":      ARTIFACTS_DIR / "rennfahrer_fuchs_turnaround_1797819954096.jpg",
    "duck":     ARTIFACTS_DIR / "kaiser_ente_spritesheet_v3_1797820007608.jpg",
    "orange":   ARTIFACTS_DIR / "kaeptn_lachs_kater_spritesheet_1797820019200.jpg",
    "baby":     ARTIFACTS_DIR / "super_kiddo_turnaround_sheet_1797820058931.jpg",
    "dobby":    ARTIFACTS_DIR / "freier_dobby_turnaround_sheet_1797820002152.jpg",
    "peng_m":   ARTIFACTS_DIR / "muay_thai_herr_pinguin_spritesheet_v2_1797820029075.jpg",
    "peng_f":   ARTIFACTS_DIR / "muay_thai_penguin_spritesheet_v2_1797819997689.jpg",
}

TREAT_SRC = ARTIFACTS_DIR / "golden_cat_treat_star_clean_1797819987447.jpg"


def kart_fit_spec(kid: str, ang: str) -> tuple[int, int, int, int]:
    """(max_w, max_h, anchor_cx, anchor_by) matching existing body_*.png cockpit widths."""
    if kid == "gokart":
        return {
            "rear":       (88, 66, 56, 90),
            "soft":       (98, 66, 56, 90),
            "turn":       (102, 66, 56, 90),
            "drift":      (104, 68, 56, 90),
            "side":       (106, 66, 56, 90),
            "front_turn": (104, 68, 56, 90),
            "front":      (86, 68, 56, 90),
        }[ang]
    if kid == "cart":
        return {
            "rear":       (88, 82, 56, 90),
            "soft":       (98, 82, 56, 90),
            "turn":       (100, 82, 56, 90),
            "drift":      (104, 82, 56, 90),
            "side":       (106, 80, 56, 90),
            "front_turn": (100, 82, 56, 90),
            "front":      (84, 82, 56, 90),
        }[ang]
    if kid == "sauger":
        return {
            "rear":       (88, 66, 56, 90),
            "soft":       (98, 66, 56, 90),
            "turn":       (102, 66, 56, 90),
            "drift":      (104, 68, 56, 90),
            "side":       (106, 66, 56, 90),
            "front_turn": (102, 68, 56, 90),
            "front":      (86, 68, 56, 90),
        }[ang]
    if kid == "sled":
        return {
            "rear":       (84, 76, 56, 90),
            "soft":       (98, 76, 56, 90),
            "turn":       (102, 76, 56, 90),
            "drift":      (104, 76, 56, 90),
            "side":       (106, 74, 56, 90),
            "front_turn": (102, 76, 56, 90),
            "front":      (82, 76, 56, 90),
        }[ang]
    # rocket
    return {
        "rear":       (84, 76, 56, 90),
        "soft":       (98, 76, 56, 90),
        "turn":       (102, 76, 56, 90),
        "drift":      (104, 76, 56, 90),
        "side":       (106, 74, 56, 90),
        "front_turn": (100, 76, 56, 90),
        "front":      (80, 78, 56, 90),
    }[ang]


# Per-kart, per-angle near-side cockpit rim polylines: (x_min, x_max, [(x, y), ...])
# Everything BELOW the polyline within [x_min..x_max] renders in front of the driver (_lip.png).
# Everything ABOVE stays only in body_*.png (behind the driver).
LIP_POLYLINES: dict[tuple[str, str], tuple[int, int, list[tuple[float, float]]]] = {
    # Go-Kart
    ("gokart", "rear"):       (12, 100, [(12, 52), (34, 51), (78, 51), (100, 52)]),
    ("gokart", "soft"):       (10, 100, [(10, 50), (38, 49), (64, 52), (100, 56)]),
    ("gokart", "turn"):       (10, 102, [(10, 50), (38, 49), (62, 53), (102, 56)]),
    ("gokart", "drift"):      (8,  102, [(8,  49), (40, 50), (60, 54), (102, 57)]),
    ("gokart", "side"):       (6,  106, [(6,  54), (36, 55), (60, 56), (106, 56)]),
    ("gokart", "front_turn"): (8,  106, [(8,  52), (38, 53), (62, 52), (106, 54)]),
    ("gokart", "front"):      (16, 96,  [(16, 49), (42, 49), (56, 48), (70, 49), (96, 49)]),

    # Lachs-Wagen (shopping cart wire basket)
    ("cart", "rear"):         (14, 98,  [(14, 39), (98, 39)]),
    ("cart", "soft"):         (12, 98,  [(12, 39), (58, 43), (98, 48)]),
    ("cart", "turn"):         (10, 98,  [(10, 40), (56, 44), (98, 49)]),
    ("cart", "drift"):        (8,  100, [(8,  41), (52, 45), (100, 51)]),
    ("cart", "side"):         (16, 106, [(16, 41), (66, 42), (74, 52), (106, 56)]),
    ("cart", "front_turn"):   (16, 102, [(16, 40), (34, 45), (62, 47), (78, 52), (102, 58)]),
    ("cart", "front"):        (24, 88,  [(24, 46), (88, 46)]),

    # Saug-Jet (hover vacuum)
    ("sauger", "rear"):       (14, 98,  [(14, 44), (56, 46), (98, 44)]),
    ("sauger", "soft"):       (10, 100, [(10, 46), (44, 48), (72, 50), (100, 52)]),
    ("sauger", "turn"):       (8,  102, [(8,  46), (40, 49), (68, 52), (102, 53)]),
    ("sauger", "drift"):      (8,  104, [(8,  46), (38, 49), (64, 52), (104, 53)]),
    ("sauger", "side"):       (6,  106, [(6,  46), (34, 49), (66, 49), (106, 51)]),
    ("sauger", "front_turn"): (8,  102, [(8,  48), (44, 48), (74, 46), (102, 48)]),
    ("sauger", "front"):      (16, 96,  [(16, 49), (36, 47), (56, 46), (76, 47), (96, 49)]),

    # Kufen-Express (wooden Santa sleigh)
    ("sled", "rear"):         (18, 94,  [(18, 40), (94, 40)]),
    ("sled", "soft"):         (10, 98,  [(10, 42), (42, 44), (74, 46), (98, 47)]),
    ("sled", "turn"):         (10, 102, [(10, 42), (40, 44), (70, 47), (102, 48)]),
    ("sled", "drift"):        (8,  104, [(8,  42), (38, 45), (68, 47), (104, 48)]),
    ("sled", "side"):         (6,  106, [(6,  41), (28, 42), (46, 48), (64, 48), (78, 44), (106, 45)]),
    ("sled", "front_turn"):   (10, 102, [(10, 44), (36, 46), (56, 48), (78, 43), (102, 46)]),
    ("sled", "front"):        (20, 92,  [(20, 46), (34, 45), (78, 45), (92, 46)]),

    # Traum-Rakete (rocket fuselage)
    ("rocket", "rear"):       (14, 98,  [(14, 46), (56, 47), (98, 46)]),
    ("rocket", "soft"):       (10, 100, [(10, 47), (44, 45), (76, 45), (100, 47)]),
    ("rocket", "turn"):       (8,  102, [(8,  47), (42, 45), (74, 45), (102, 47)]),
    ("rocket", "drift"):      (8,  104, [(8,  47), (40, 46), (72, 45), (104, 46)]),
    ("rocket", "side"):       (6,  106, [(6,  42), (38, 42), (48, 45), (62, 45), (72, 42), (106, 42)]),
    ("rocket", "front_turn"): (12, 98,  [(12, 45), (42, 45), (68, 42), (98, 44)]),
    ("rocket", "front"):      (18, 94,  [(18, 46), (40, 45), (56, 44), (72, 45), (94, 46)]),
}


def build_new_lip_mask(kid: str, ang: str) -> np.ndarray:
    """Cockpit rim polyline mask that cleanly tucks driver lower torso inside the kart."""
    yy, xx = np.mgrid[0:CANVAS_H, 0:CANVAS_W]
    x_min, x_max, pts = LIP_POLYLINES[(kid, ang)]
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    line_y = np.interp(xx, xs, ys)
    return (yy >= line_y) & (xx >= x_min) & (xx <= x_max)


def skin_fit_spec(did: str, ang: str) -> tuple[int, int, int, int]:
    """(max_w, max_h, anchor_cx, anchor_by) aligned to seated cockpit anchor."""
    if did == "dobby":
        # Taller golden sock antenna -> allow extra height while keeping head anchored low
        if ang == "rear":
            return (54, 48, 56, 62)
        if ang == "side":
            return (52, 48, 50, 62)
        if ang == "front":
            return (54, 50, 56, 63)
        if ang == "front_turn":
            return (54, 49, 52, 62)
        return (54, 48, 53, 62)
    if did == "snuggles":
        # Top hat adds vertical headroom
        if ang == "side":
            return (54, 58, 49, 65)
        if ang == "front":
            return (56, 60, 56, 66)
        return (56, 58, 52, 65)
    if did == "duck":
        # Royal crown adds vertical headroom
        if ang == "side":
            return (52, 58, 49, 65)
        if ang == "front":
            return (54, 60, 56, 66)
        return (54, 58, 52, 65)
    # Standard driver proportions
    if ang == "rear":
        return (54, 52, 56, 65)
    if ang == "side":
        return (54, 52, 49, 65)
    if ang == "front":
        return (56, 54, 56, 66)
    if ang == "front_turn":
        return (55, 53, 51, 65)
    return (55, 52, 52, 65)


def despill_glass_helmet_green(im: Image.Image) -> Image.Image:
    """Gentle despill for Astronaut Lola's clear glass bubble helmet green tint."""
    arr = np.array(im.convert("RGBA"), dtype=np.int16)
    r, g, b, a = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2], arr[:, :, 3]
    tint = (a > 0) & (g > np.maximum(r, b) + 12)
    cap = np.maximum(r, b) + 8
    arr[:, :, 1] = np.where(tint, np.minimum(g, cap), g)
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")


def _dilate_mask(mask: np.ndarray, iters: int = 1) -> np.ndarray:
    m = mask.copy()
    for _ in range(iters):
        p = np.pad(m, 1, mode="constant", constant_values=False)
        m = (
            p[:-2, :-2] | p[:-2, 1:-1] | p[:-2, 2:] |
            p[1:-1, :-2] | p[1:-1, 1:-1] | p[1:-1, 2:] |
            p[2:, :-2] | p[2:, 1:-1] | p[2:, 2:]
        )
    return m


def _erode4(mask: np.ndarray) -> np.ndarray:
    p = np.pad(mask, 1, mode="constant", constant_values=False)
    return p[1:-1, 1:-1] & p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]


def clean_kart_cutout(cell_img: Image.Image) -> Image.Image:
    """Paint-safe magenta & dark-purple chroma extraction for all 5 new kart sheets.

    Protects crimson paint (r - b >> 55) while aggressively clearing dark-purple
    anti-aliasing around charcoal tires and inner magenta pockets (wire basket,
    tubular frame, wheel wells, sled runners).
    """
    rgb = np.array(cell_img.convert("RGB"), dtype=np.int16)
    h, w, _ = rgb.shape
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]

    bg_score = 0.5 * (r + b) - g
    rb_diff = r - b

    # Flood-fill candidate from outer edges (catches dark-purple tire AA)
    flood_cand = (
        (bg_score > 44) & (r > 56) & (b > 56)
        & (b > g + 24) & (rb_diff < 55)
    )
    bg = np.zeros((h, w), dtype=bool)
    q = deque()
    for x in range(w):
        if flood_cand[0, x] and not bg[0, x]:
            bg[0, x] = True; q.append((0, x))
        if flood_cand[h - 1, x] and not bg[h - 1, x]:
            bg[h - 1, x] = True; q.append((h - 1, x))
    for y in range(h):
        if flood_cand[y, 0] and not bg[y, 0]:
            bg[y, 0] = True; q.append((y, 0))
        if flood_cand[y, w - 1] and not bg[y, w - 1]:
            bg[y, w - 1] = True; q.append((y, w - 1))
    while q:
        cy, cx = q.popleft()
        if cy > 0 and flood_cand[cy - 1, cx] and not bg[cy - 1, cx]:
            bg[cy - 1, cx] = True; q.append((cy - 1, cx))
        if cy + 1 < h and flood_cand[cy + 1, cx] and not bg[cy + 1, cx]:
            bg[cy + 1, cx] = True; q.append((cy + 1, cx))
        if cx > 0 and flood_cand[cy, cx - 1] and not bg[cy, cx - 1]:
            bg[cy, cx - 1] = True; q.append((cy, cx - 1))
        if cx + 1 < w and flood_cand[cy, cx + 1] and not bg[cy, cx + 1]:
            bg[cy, cx + 1] = True; q.append((cy, cx + 1))

    # Interior magenta pocket removal (wire baskets, wheel struts, runners)
    inner_mag = (
        (bg_score > 50) & (r > 64) & (b > 64)
        & (b > g + 30) & (np.abs(rb_diff) < 58)
    )
    bg |= inner_mag

    # Flood one more step from newly-opened interior pockets into dark-purple AA
    inner_aa = (
        (bg_score > 38) & (r > 52) & (b > 52)
        & (b > g + 22) & (rb_diff < 52)
    )
    p_bg = np.pad(bg, 1, mode="constant", constant_values=False)
    adj_bg = p_bg[:-2, 1:-1] | p_bg[2:, 1:-1] | p_bg[1:-1, :-2] | p_bg[1:-1, 2:]
    bg |= (adj_bg & inner_aa)

    # Erode 1px on outer border pixels that still carry a magenta/purple cast
    fg = ~bg
    border1 = fg & (~_erode4(fg))
    purple_cast = (b > g + 14) & (r > g + 14) & (rb_diff < 50)
    bg |= (border1 & purple_cast)

    alpha = np.where(bg, 0, 255).astype(np.uint8)

    # 3-pixel border despill at high-res: neutralize purple fringes on dark tires
    near_bg = (~bg) & _dilate_mask(bg, iters=3)
    despill = near_bg & (b > g + 10) & (r > g + 10) & (rb_diff < 48)
    neutral_cap = np.minimum(np.minimum(r, b), g + 8)
    r_out = np.where(despill, np.minimum(r, neutral_cap), r)
    g_out = g
    b_out = np.where(despill, np.minimum(b, neutral_cap), b)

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


def slice_kart_grid(sheet_path: Path, rows: int = 2, cols: int = 4) -> list[list[Image.Image]]:
    sheet = Image.open(sheet_path).convert("RGB")
    cw = sheet.width / cols
    ch = sheet.height / rows
    mx = max(10, int(round(cw * 0.02)))
    my = max(10, int(round(ch * 0.015)))
    grid = []
    for r in range(rows):
        row_items = []
        for c in range(cols):
            x0 = int(round(c * cw)) + (mx if c > 0 else 4)
            x1 = int(round((c + 1) * cw)) - (mx if c + 1 < cols else 4)
            y0 = int(round(r * ch)) + (my if r > 0 else 4)
            y1 = int(round((r + 1) * ch)) - (my if r + 1 < rows else 4)
            cell = sheet.crop((x0, y0, x1, y1))
            row_items.append(clean_kart_cutout(cell))
        grid.append(row_items)
    return grid


def finalize_binary_alpha_and_despill(im: Image.Image, alpha_thresh: int = 120) -> Image.Image:
    """Crisp binary alpha matching the engine's a>16 cutoff + 1px neutral edge despill."""
    arr = np.array(im.convert("RGBA"), dtype=np.int16)
    r, g, b, a = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2], arr[:, :, 3]
    keep = a >= alpha_thresh
    a_out = np.where(keep, 255, 0)
    bg = ~keep
    touch_bg = keep & _dilate_mask(bg, iters=1)
    edge_purple = touch_bg & (b > g + 10) & (r > g + 10) & ((r - b) < 45)
    b_out = np.where(edge_purple, np.minimum(b, g + 6), b)
    is_dark_neutral = np.maximum(np.maximum(r, g), b) < 140
    r_out = np.where(edge_purple & is_dark_neutral, np.minimum(r, g + 8), r)
    out = np.stack([
        np.where(keep, r_out, 0),
        np.where(keep, g, 0),
        np.where(keep, b_out, 0),
        a_out,
    ], axis=-1)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA")


def build_karts() -> dict[str, dict[str, tuple[Image.Image, Image.Image]]]:
    out = {}
    for kid, path in KART_SHEETS.items():
        if not path.exists():
            raise FileNotFoundError(f"Missing kart sheet: {path}")
        grid = slice_kart_grid(path, 2, 4)
        out[kid] = {}
        for ang, suf, r, c in ANGLES:
            cut = grid[r][c]
            mw, mh, cx, by = kart_fit_spec(kid, ang)
            body = fit_place(cut, mw, mh, anchor_cx=cx, anchor_by=by, contact_shadow=False)
            body = finalize_binary_alpha_and_despill(body, alpha_thresh=120)
            mask = build_new_lip_mask(kid, ang)
            arr_b = np.array(body, dtype=np.uint8)
            lip = Image.fromarray(np.where(mask[:, :, None], arr_b, 0).astype(np.uint8), "RGBA")
            if kid == "rocket" and ang in ("front", "front_turn", "side"):
                wh = draw_steering_wheel(cx=56 if ang == "front" else (62 if ang == "front_turn" else 64),
                                         cy=52 if ang == "front" else (51 if ang == "front_turn" else 48),
                                         rx=8.5 if ang == "front" else (7.5 if ang == "front_turn" else 2.8),
                                         ry=5.8,
                                         tilt_deg=0 if ang == "front" else (12 if ang == "front_turn" else 20),
                                         mode=ang)
                wh.alpha_composite(lip)
                lip = wh
            elif kid == "gokart" and ang in ("front", "front_turn", "side"):
                wh = draw_steering_wheel(cx=56 if ang == "front" else (62 if ang == "front_turn" else 64),
                                         cy=51 if ang == "front" else (50 if ang == "front_turn" else 50),
                                         rx=9.5 if ang == "front" else (7.8 if ang == "front_turn" else 3.0),
                                         ry=6.0,
                                         tilt_deg=0 if ang == "front" else (12 if ang == "front_turn" else 20),
                                         mode=ang)
                wh.alpha_composite(lip)
                lip = wh
            elif kid == "sauger" and ang in ("front", "front_turn", "side"):
                wh = draw_steering_wheel(cx=56 if ang == "front" else (62 if ang == "front_turn" else 64),
                                         cy=50 if ang == "front" else (49 if ang == "front_turn" else 48),
                                         rx=9.0 if ang == "front" else (7.5 if ang == "front_turn" else 2.8),
                                         ry=5.8,
                                         tilt_deg=0 if ang == "front" else (12 if ang == "front_turn" else 20),
                                         mode=ang)
                wh.alpha_composite(lip)
                lip = wh
            elif kid == "cart" and ang in ("front", "front_turn", "side"):
                wh = draw_steering_wheel(cx=56 if ang == "front" else (61 if ang == "front_turn" else 63),
                                         cy=50 if ang == "front" else (49 if ang == "front_turn" else 48),
                                         rx=8.5 if ang == "front" else (7.2 if ang == "front_turn" else 2.8),
                                         ry=5.5,
                                         tilt_deg=0 if ang == "front" else (12 if ang == "front_turn" else 20),
                                         mode=ang)
                wh.alpha_composite(lip)
                lip = wh
            elif kid == "sled" and ang in ("front", "front_turn", "side"):
                wh = draw_steering_wheel(cx=56 if ang == "front" else (61 if ang == "front_turn" else 63),
                                         cy=49 if ang in ("front", "front_turn") else 48,
                                         rx=8.8 if ang == "front" else (7.5 if ang == "front_turn" else 2.8),
                                         ry=5.6 if ang == "front" else 5.5,
                                         tilt_deg=0 if ang == "front" else (12 if ang == "front_turn" else 20),
                                         mode=ang)
                wh.alpha_composite(lip)
                lip = wh
            lip = finalize_binary_alpha_and_despill(lip, alpha_thresh=120)
            body.save(SPR_DIR / f"body_{kid}{suf}.png", "PNG")
            lip.save(SPR_DIR / f"body_{kid}{suf}_lip.png", "PNG")
            out[kid][ang] = (body, lip)
        print(f"OK kart: {kid} (14 PNGs)")
    return out


def build_driver_skins() -> dict[str, dict[str, Image.Image]]:
    out = {}
    for did, path in SKIN_SHEETS.items():
        if not path.exists():
            raise FileNotFoundError(f"Missing driver skin sheet: {path}")
        grid = split_grid(path, 2, 4, "green", inner_thresh=130)
        out[did] = {}
        for ang, suf, r, c in ANGLES:
            cut = grid[r][c]
            mw, mh, cx, by = skin_fit_spec(did, ang)
            im = fit_place(cut, mw, mh, anchor_cx=cx, anchor_by=by)
            if did == "lola":
                im = despill_glass_helmet_green(im)
            im.save(SPR_DIR / f"drv_{did}_skin{suf}.png", "PNG")
            out[did][ang] = im
        print(f"OK skin: {did} (7 PNGs)")
    return out


def build_gold_treat() -> Image.Image:
    im = Image.open(TREAT_SRC).convert("RGB")
    cut = chroma_key_extract(im, "magenta", inner_thresh=110)
    scale = min(58 / max(1, cut.width), 58 / max(1, cut.height))
    nw = max(1, int(round(cut.width * scale)))
    nh = max(1, int(round(cut.height * scale)))
    resized = cut.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    canvas.alpha_composite(resized, ((64 - nw) // 2, (64 - nh) // 2))
    canvas.save(SPR_DIR / "prop_gold_treat.png", "PNG")
    print("OK prop_gold_treat.png (64x64)")
    return canvas


def build_qa_sheets(karts, skins, treat):
    SCRATCH_DIR.mkdir(parents=True, exist_ok=True)
    # 1) QA new karts (5 rows x 7 angles + recolor check column)
    cell_w, cell_h = 112, 96
    kids = list(karts.keys())
    sheet_k = Image.new("RGB", (cell_w * 8 + 16, cell_h * len(kids) + 32), (24, 32, 52))
    dk = ImageDraw.Draw(sheet_k)
    sample_drvs = ["lola", "orange", "dobby", "peng_m", "lola"]
    paints = [(24, 144, 245), (28, 185, 84), (245, 198, 22), (155, 89, 246), (250, 196, 36)]
    for ri, kid in enumerate(kids):
        did = sample_drvs[ri]
        y0 = 24 + ri * cell_h
        dk.text((6, y0 + 4), kid.upper(), fill=(250, 204, 21))
        for ci, (ang, _, _, _) in enumerate(ANGLES):
            body, lip = karts[kid][ang]
            drv = skins[did][ang]
            comp = Image.new("RGBA", (cell_w, cell_h), (0, 0, 0, 0))
            comp.alpha_composite(body)
            comp.alpha_composite(drv)
            comp.alpha_composite(lip)
            sheet_k.paste(comp, (8 + ci * cell_w, y0), comp)
        # Col 7: recolor test (front view)
        body_f, lip_f = karts[kid]["front"]
        re_b = recolor_paint_exact(body_f, paints[ri])
        re_l = recolor_paint_exact(lip_f, paints[ri])
        comp_r = Image.new("RGBA", (cell_w, cell_h), (0, 0, 0, 0))
        comp_r.alpha_composite(re_b)
        comp_r.alpha_composite(skins[did]["front"])
        comp_r.alpha_composite(re_l)
        sheet_k.paste(comp_r, (8 + 7 * cell_w, y0), comp_r)
    treat_big = treat.resize((40, 40), Image.Resampling.NEAREST)
    sheet_k.paste(treat_big, (sheet_k.width - 48, 2), treat_big)
    pk = SCRATCH_DIR / "qa_new_karts.png"
    sheet_k.save(pk, "PNG")
    print("Saved QA:", pk)

    # 2) QA all 9 driver skins seated in gokart/classic across 4 key angles
    dids = list(skins.keys())
    qa_angs = ["rear", "drift", "side", "front"]
    cols = 4
    rows = (len(dids) + 1) // 2
    pair_w = cols * cell_w + 18
    sheet_s = Image.new("RGB", (pair_w * 2 + 12, rows * cell_h + 28), (24, 32, 52))
    ds = ImageDraw.Draw(sheet_s)
    for i, did in enumerate(dids):
        px = 6 + (i % 2) * pair_w
        py = 22 + (i // 2) * cell_h
        kid = "gokart" if i % 2 == 0 else "rocket"
        ds.text((px + 4, py + 2), f"{did.upper()} SKIN", fill=(56, 189, 248))
        for ai, ang in enumerate(qa_angs):
            body, lip = karts[kid][ang]
            comp = Image.new("RGBA", (cell_w, cell_h), (0, 0, 0, 0))
            comp.alpha_composite(body)
            comp.alpha_composite(skins[did][ang])
            comp.alpha_composite(lip)
            sheet_s.paste(comp, (px + ai * cell_w, py), comp)
    ps = SCRATCH_DIR / "qa_new_driver_skins.png"
    sheet_s.save(ps, "PNG")
    print("Saved QA:", ps)


def build_diag_fixed_sheet(karts):
    """Renders 5 karts x 3 rows (BODY+cyan polyline, COMP lola std, COMP peng_m skin) x 7 angles."""
    SCRATCH_DIR.mkdir(parents=True, exist_ok=True)
    kids = list(karts.keys())
    W, H = CANVAS_W, CANVAS_H
    sheet = Image.new("RGB", (7 * W + 62, len(kids) * (3 * H + 14) + 20), (20, 26, 40))
    d = ImageDraw.Draw(sheet)
    drv_lola = {ang: Image.open(SPR_DIR / f"drv_lola{suf}.png").convert("RGBA") for ang, suf, _, _ in ANGLES}
    drv_peng = {ang: Image.open(SPR_DIR / f"drv_peng_m_skin{suf}.png").convert("RGBA") for ang, suf, _, _ in ANGLES}
    for ki, kid in enumerate(kids):
        yb = 14 + ki * (3 * H + 14)
        d.text((4, yb + 4), f"{kid.upper()}\nRIM", fill=(0, 255, 255))
        d.text((4, yb + H + 4), "LOLA\nSTD", fill=(74, 222, 128))
        d.text((4, yb + 2 * H + 4), "PENG_M\nMUAY", fill=(251, 146, 60))
        for ai, (ang, _, _, _) in enumerate(ANGLES):
            x = 62 + ai * W
            if ki == 0:
                d.text((x + 6, 2), ang, fill=(230, 235, 245))
            body, lip = karts[kid][ang]
            # Row A: body + bright cyan polyline
            b_vis = body.copy()
            bd = ImageDraw.Draw(b_vis)
            x_min, x_max, pts = LIP_POLYLINES[(kid, ang)]
            bd.line(pts, fill=(0, 255, 255, 230), width=1)
            bd.line([(x_min, 24), (x_min, 72)], fill=(255, 255, 0, 120), width=1)
            bd.line([(x_max, 24), (x_max, 72)], fill=(255, 255, 0, 120), width=1)
            sheet.paste(b_vis, (x, yb), b_vis)
            # Row B: lola std
            cl = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            cl.alpha_composite(body)
            cl.alpha_composite(drv_lola[ang])
            cl.alpha_composite(lip)
            d.rectangle([x, yb + H, x + W - 1, yb + 2 * H - 1], fill=(32, 44, 66))
            sheet.paste(cl, (x, yb + H), cl)
            # Row C: peng_m Muay Thai
            cp = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            cp.alpha_composite(body)
            cp.alpha_composite(drv_peng[ang])
            cp.alpha_composite(lip)
            d.rectangle([x, yb + 2 * H, x + W - 1, yb + 3 * H - 1], fill=(42, 34, 56))
            sheet.paste(cp, (x, yb + 2 * H), cp)
    out_p = SCRATCH_DIR / "diag_new_karts_fixed.png"
    sheet.save(out_p, "PNG")
    print("Saved DIAG:", out_p)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--karts-only", action="store_true", help="Only rebuild 70 kart body/lip PNGs and QA sheets")
    args = ap.parse_args()
    SPR_DIR.mkdir(parents=True, exist_ok=True)
    karts = build_karts()
    if args.karts_only:
        skins = {did: {ang: Image.open(SPR_DIR / f"drv_{did}_skin{suf}.png").convert("RGBA") for ang, suf, _, _ in ANGLES} for did in SKIN_SHEETS}
        treat = Image.open(SPR_DIR / "prop_gold_treat.png").convert("RGBA")
    else:
        skins = build_driver_skins()
        treat = build_gold_treat()
    build_qa_sheets(karts, skins, treat)
    build_diag_fixed_sheet(karts)
    print("DONE:", "70 kart PNGs" if args.karts_only else "70 kart PNGs + 63 driver skin PNGs + prop_gold_treat.png")


if __name__ == "__main__":
    main()
