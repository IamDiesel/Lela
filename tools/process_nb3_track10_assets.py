#!/usr/bin/env python3
"""
Convert the 6 approved Nano Banana 3 artwork files into 17 production Track 10 ("Lolas Traum")
sprites + seamless 512x128 panorama, regenerate .r565 caches, and render a verification
contact sheet over a checkerboard background.
"""
from __future__ import annotations

import os
import subprocess
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ART_DIR = Path(r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad")
REPO_ROOT = Path(r"C:\Users\Lenovo\Documents\PlatformIO\Lela")
SPR_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart" / "sprites"
SCRATCH_SHEET = ART_DIR / "scratch" / "track10_nb3_verified.png"

SRC_BASKET_GREY = ART_DIR / "lola_sleeping_bed_sprite_1797648698233.jpg"
SRC_SKYBOX      = ART_DIR / "lolas_traum_skybox_v2_1797648999938.jpg"
SRC_MOONS       = ART_DIR / "moon_spritesheet_2x2_1797648958239.jpg"
SRC_HERO_ROW    = ART_DIR / "lola_rocket_catch_dobby_sprites_v2_1797648977665.jpg"
SRC_SHEEP_CLOCK = ART_DIR / "lolas_traum_dream_obstacles_sheet_v2_1797648971745.jpg"
SRC_PROPS_3X2   = ART_DIR / "lolas_traum_props_sheet_1797648953721.jpg"


def sample_bg_rgb(arr: np.ndarray) -> np.ndarray:
    h, w, _ = arr.shape
    m = max(4, min(14, min(h, w) // 25))
    patches = [
        arr[:m, :m].reshape(-1, 3),
        arr[:m, w - m:].reshape(-1, 3),
        arr[h - m:, :m].reshape(-1, 3),
        arr[h - m:, w - m:].reshape(-1, 3),
    ]
    return np.median(np.vstack(patches), axis=0).astype(np.float32)


def cutout_cell(
    im: Image.Image,
    tol_hard: float = 30.0,
    tol_soft: float = 54.0,
    clear_enclosed_holes: bool = False,
    hole_tol: float = 18.0,
    hole_min_area: int = 80,
) -> Image.Image:
    """Border-seeded flood-fill background removal with soft AA ramp & defringing."""
    rgb = np.asarray(im.convert("RGB"), dtype=np.float32)
    h, w, _ = rgb.shape
    bg = sample_bg_rgb(rgb)
    dist = np.sqrt(np.sum((rgb - bg[None, None, :]) ** 2, axis=2))

    # Border-seeded BFS on pixels within tol_hard
    bg_mask = np.zeros((h, w), dtype=bool)
    cand = dist <= tol_hard
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        if cand[0, x] and not bg_mask[0, x]:
            bg_mask[0, x] = True; q.append((0, x))
        if cand[h - 1, x] and not bg_mask[h - 1, x]:
            bg_mask[h - 1, x] = True; q.append((h - 1, x))
    for y in range(h):
        if cand[y, 0] and not bg_mask[y, 0]:
            bg_mask[y, 0] = True; q.append((y, 0))
        if cand[y, w - 1] and not bg_mask[y, w - 1]:
            bg_mask[y, w - 1] = True; q.append((y, w - 1))

    while q:
        y, x = q.popleft()
        if y > 0 and cand[y - 1, x] and not bg_mask[y - 1, x]:
            bg_mask[y - 1, x] = True; q.append((y - 1, x))
        if y + 1 < h and cand[y + 1, x] and not bg_mask[y + 1, x]:
            bg_mask[y + 1, x] = True; q.append((y + 1, x))
        if x > 0 and cand[y, x - 1] and not bg_mask[y, x - 1]:
            bg_mask[y, x - 1] = True; q.append((y, x - 1))
        if x + 1 < w and cand[y, x + 1] and not bg_mask[y, x + 1]:
            bg_mask[y, x + 1] = True; q.append((y, x + 1))

    # Optional enclosed pure-BG hole removal (e.g. alarm clock carry-handle & Saturn collar gap)
    if clear_enclosed_holes:
        hcand = (dist <= hole_tol) & (~bg_mask)
        visited = np.zeros((h, w), dtype=bool)
        ys, xs = np.where(hcand)
        for sy, sx in zip(ys, xs):
            if visited[sy, sx]:
                continue
            comp = [(int(sy), int(sx))]
            visited[sy, sx] = True
            hq = deque([(int(sy), int(sx))])
            while hq:
                y, x = hq.popleft()
                for ny, nx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
                    if 0 <= ny < h and 0 <= nx < w and hcand[ny, nx] and not visited[ny, nx]:
                        visited[ny, nx] = True
                        hq.append((ny, nx))
                        comp.append((ny, nx))
            if len(comp) >= hole_min_area:
                for cy, cx in comp:
                    bg_mask[cy, cx] = True

    # Build alpha: 0 inside bg_mask; soft ramp on 2px ring around bg_mask
    alpha = np.ones((h, w), dtype=np.float32)
    alpha[bg_mask] = 0.0

    # Dilate bg_mask by 2 px for edge-only AA ramp (protects dark interiors!)
    ring = bg_mask.copy()
    for _ in range(2):
        up = np.zeros_like(ring); up[1:] = ring[:-1]
        dn = np.zeros_like(ring); dn[:-1] = ring[1:]
        lt = np.zeros_like(ring); lt[:, 1:] = ring[:, :-1]
        rt = np.zeros_like(ring); rt[:, :-1] = ring[:, 1:]
        ring = ring | up | dn | lt | rt
    edge = ring & (~bg_mask) & (dist < tol_soft)
    edge_a = np.clip((dist - tol_hard) / max(1.0, (tol_soft - tol_hard)), 0.0, 1.0)
    alpha[edge] = edge_a[edge]

    # Defringe semi-transparent edge pixels away from bg RGB
    out_rgb = rgb.copy()
    semi = edge & (alpha > 0.05) & (alpha < 0.99)
    inv_a = np.where(semi, 1.0 / np.maximum(alpha, 0.25), 1.0)
    for ch in range(3):
        corr = (rgb[:, :, ch] - (1.0 - alpha) * bg[ch]) * inv_a
        out_rgb[:, :, ch] = np.where(semi, np.clip(corr, 0.0, 255.0), rgb[:, :, ch])

    rgba = np.dstack([
        np.clip(np.round(out_rgb), 0, 255).astype(np.uint8),
        np.clip(np.round(alpha * 255.0), 0, 255).astype(np.uint8),
    ])
    return Image.fromarray(rgba, mode="RGBA")


def tight_bbox(rgba: Image.Image, thresh: int = 24) -> tuple[int, int, int, int]:
    a = np.asarray(rgba.split()[-1])
    ys, xs = np.where(a > thresh)
    if len(xs) == 0:
        return (0, 0, rgba.width, rgba.height)
    return (int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1)


def resize_premul(im: Image.Image, tw: int, th: int) -> Image.Image:
    arr = np.asarray(im, dtype=np.float32)
    a = arr[:, :, 3:4] / 255.0
    pm = np.concatenate([arr[:, :, :3] * a, arr[:, :, 3:4]], axis=2)
    res = np.asarray(
        Image.fromarray(np.clip(np.round(pm), 0, 255).astype(np.uint8), "RGBA").resize((tw, th), Image.Resampling.LANCZOS),
        dtype=np.float32,
    )
    ra = res[:, :, 3:4] / 255.0
    out_rgb = np.where(ra > 1e-3, res[:, :, :3] / np.maximum(ra, 1e-3), 0.0)
    out = np.concatenate([np.clip(np.round(out_rgb), 0, 255), np.clip(np.round(res[:, :, 3:4]), 0, 255)], axis=2)
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def place_in_canvas(
    rgba: Image.Image,
    out_size: tuple[int, int],
    scale: float | None = None,
    pad: int = 3,
    align_y: str = "center",
    bbox: tuple[int, int, int, int] | None = None,
) -> Image.Image:
    bx0, by0, bx1, by1 = bbox if bbox is not None else tight_bbox(rgba)
    crop = rgba.crop((bx0, by0, bx1, by1))
    cw, ch = crop.size
    ow, oh = out_size
    if scale is None:
        scale = min((ow - 2 * pad) / max(1, cw), (oh - 2 * pad) / max(1, ch))
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    if nw > ow - 2:
        fit = (ow - 2) / nw
        nw, nh = ow - 2, max(1, int(round(nh * fit)))
    if nh > oh - 2:
        fit = (oh - 2) / nh
        nh, nw = oh - 2, max(1, int(round(nw * fit)))
    resized = resize_premul(crop, nw, nh)
    canvas = Image.new("RGBA", (ow, oh), (0, 0, 0, 0))
    px = (ow - nw) // 2
    if align_y == "bottom":
        py = oh - nh - max(1, pad // 2)
    else:
        py = (oh - nh) // 2
    canvas.paste(resized, (px, max(0, py)), resized)
    return canvas


def save_sprite(name: str, im: Image.Image):
    out_png = SPR_DIR / f"{name}.png"
    old_r565 = SPR_DIR / f"{name}.r565"
    if old_r565.exists():
        old_r565.unlink()
    im.save(out_png, "PNG")
    print(f"  SAVED {out_png.name:28s} {im.size[0]:3d}x{im.size[1]:<3d} {im.mode}")


def crop_grid(im: Image.Image, cols: int, rows: int, col: int, row: int, margin_frac: float = 0.0) -> Image.Image:
    w, h = im.size
    cw, ch = w / cols, h / rows
    mx, my = cw * margin_frac, ch * margin_frac
    x0 = max(0, int(round(col * cw - mx)))
    x1 = min(w, int(round((col + 1) * cw + mx)))
    y0 = max(0, int(round(row * ch - my)))
    y1 = min(h, int(round((row + 1) * ch + my)))
    return im.crop((x0, y0, x1, y1))


def build_checkerboard(w: int, h: int, tile: int = 12) -> Image.Image:
    yy, xx = np.indices((h, w))
    c = ((xx // tile) + (yy // tile)) % 2
    arr = np.where(c[:, :, None] == 0, 52, 74).astype(np.uint8)
    arr = np.repeat(arr, 3, axis=2)
    return Image.fromarray(arr, "RGB")


def main():
    saved: list[tuple[str, Image.Image]] = []

    print("[1/6] prop_k10_basket_grey (176x124)")
    bg_raw = Image.open(SRC_BASKET_GREY)
    bg_cut = cutout_cell(bg_raw, tol_hard=30.0, tol_soft=54.0)
    bg_fin = place_in_canvas(bg_cut, (176, 124), pad=3, align_y="bottom")
    save_sprite("prop_k10_basket_grey", bg_fin)
    saved.append(("prop_k10_basket_grey", bg_fin))

    print("[2/6] pano_track10 (512x128 seamless RGB)")
    sky = Image.open(SRC_SKYBOX).convert("RGB")
    sw, sh = sky.size
    sky_crop = sky.crop((0, int(sh * 0.08), sw, int(sh * 0.95)))
    half = sky_crop.resize((256, 128), Image.Resampling.LANCZOS)
    pano = Image.new("RGB", (512, 128))
    pano.paste(half, (0, 0))
    pano.paste(half.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (256, 0))
    save_sprite("pano_track10", pano)
    saved.append(("pano_track10", pano))

    print("[3/6] 4 Moon phases (176x176, uniform vertical diameter)")
    moons_im = Image.open(SRC_MOONS)
    moon_specs = [
        ("prop_k10_moon_milk",  0, 0),
        ("prop_k10_moon_blink", 1, 0),
        ("prop_k10_moon_dobby", 0, 1),
        ("prop_k10_moon_suck",  1, 1),
    ]
    moon_cuts = []
    for name, c, r in moon_specs:
        cell = crop_grid(moons_im, 2, 2, c, r)
        cut = cutout_cell(cell, tol_hard=30.0, tol_soft=54.0, clear_enclosed_holes=False)
        bb = tight_bbox(cut)
        moon_cuts.append((name, cut, bb))
    # Shared scale so all 4 moon discs have identical vertical diameter inside 176x176
    # while wide Dobby ears fit cleanly inside 176 width!
    max_h = max(bb[3] - bb[1] for _, _, bb in moon_cuts)
    max_w = max(bb[2] - bb[0] for _, _, bb in moon_cuts)
    moon_scale = min(156.0 / max_h, 170.0 / max_w)
    for name, cut, bb in moon_cuts:
        fin = place_in_canvas(cut, (176, 176), scale=moon_scale, pad=2, align_y="center", bbox=bb)
        save_sprite(name, fin)
        saved.append((name, fin))

    print("[4/6] Hero row: rocket (104x184), basket_blue (140x96), dobby_astro (104x104)")
    hero_im = Image.open(SRC_HERO_ROW)
    hw, hh = hero_im.size
    rocket_cut = cutout_cell(hero_im.crop((0, 0, int(hw * 0.33), hh)), tol_hard=30.0, tol_soft=54.0)
    rocket_fin = place_in_canvas(rocket_cut, (104, 184), pad=2, align_y="bottom")
    save_sprite("prop_k10_rocket", rocket_fin)
    saved.append(("prop_k10_rocket", rocket_fin))

    bblue_cut = cutout_cell(hero_im.crop((int(hw * 0.31), 0, int(hw * 0.68), hh)), tol_hard=30.0, tol_soft=54.0)
    bblue_fin = place_in_canvas(bblue_cut, (140, 96), pad=2, align_y="bottom")
    save_sprite("prop_k10_basket_blue", bblue_fin)
    saved.append(("prop_k10_basket_blue", bblue_fin))

    dobby_cut = cutout_cell(hero_im.crop((int(hw * 0.66), 0, hw, hh)), tol_hard=30.0, tol_soft=54.0)
    dobby_fin = place_in_canvas(dobby_cut, (104, 104), pad=2, align_y="center")
    save_sprite("prop_k10_dobby_astro", dobby_fin)
    saved.append(("prop_k10_dobby_astro", dobby_fin))

    print("[5/6] Sheep (72x60 shared scale) & Alarm Clocks (124x140 shared scale)")
    sc_im = Image.open(SRC_SHEEP_CLOCK)
    sheep_cuts = []
    for name, c in (("prop_k10_sheep_a", 0), ("prop_k10_sheep_b", 1)):
        cut = cutout_cell(crop_grid(sc_im, 2, 2, c, 0), tol_hard=30.0, tol_soft=54.0)
        sheep_cuts.append((name, cut, tight_bbox(cut)))
    s_scale = min(66.0 / max(b[2] - b[0] for _, _, b in sheep_cuts), 54.0 / max(b[3] - b[1] for _, _, b in sheep_cuts))
    for name, cut, bb in sheep_cuts:
        fin = place_in_canvas(cut, (72, 60), scale=s_scale, pad=2, align_y="bottom", bbox=bb)
        save_sprite(name, fin)
        saved.append((name, fin))

    clk_cuts = []
    for name, c in (("prop_k10_clock", 0), ("prop_k10_clock_ring", 1)):
        cut = cutout_cell(
            crop_grid(sc_im, 2, 2, c, 1),
            tol_hard=30.0,
            tol_soft=54.0,
            clear_enclosed_holes=True,
            hole_tol=22.0,
            hole_min_area=120,
        )
        clk_cuts.append((name, cut, tight_bbox(cut)))
    c_scale = min(118.0 / max(b[2] - b[0] for _, _, b in clk_cuts), 132.0 / max(b[3] - b[1] for _, _, b in clk_cuts))
    for name, cut, bb in clk_cuts:
        fin = place_in_canvas(cut, (124, 140), scale=c_scale, pad=2, align_y="bottom", bbox=bb)
        save_sprite(name, fin)
        saved.append((name, fin))

    print("[6/6] Yarn planets & dream toys (3x2 grid)")
    pr_im = Image.open(SRC_PROPS_3X2)
    pw3, ph2 = pr_im.size
    # Exact non-overlapping crop bounds so Saturn's right ring edge cannot spill into planet_pink
    props_specs = [
        ("prop_k10_saturn",      (0, 0, int(pw3 * 0.355), ph2 // 2),              (156, 104), "center", True),
        ("prop_k10_planet_pink", (int(pw3 * 0.365), 0, int(pw3 * 0.67), ph2 // 2),(96, 96),   "center", False),
        ("prop_k10_planet_teal", (int(pw3 * 0.67), 0, pw3, ph2 // 2),             (96, 96),   "center", False),
        ("prop_k10_mouse",       (0, ph2 // 2, int(pw3 * 0.34), ph2),             (76, 52),   "bottom", False),
        ("prop_k10_pillow",      (int(pw3 * 0.34), ph2 // 2, int(pw3 * 0.66), ph2),(76, 52),  "center", False),
        ("prop_k10_cloud",       (int(pw3 * 0.66), ph2 // 2, pw3, ph2),           (104, 56),  "center", False),
    ]
    for name, box, sz, ay, holes in props_specs:
        cut = cutout_cell(
            pr_im.crop(box),
            tol_hard=30.0,
            tol_soft=54.0,
            clear_enclosed_holes=holes,
            hole_tol=22.0,
            hole_min_area=120,
        )
        fin = place_in_canvas(cut, sz, pad=2, align_y=ay)
        save_sprite(name, fin)
        saved.append((name, fin))

    print("\nRegenerating .r565 caches via tools/gen_raw_sprites.py ...")
    subprocess.run([sys.executable, str(REPO_ROOT / "tools" / "gen_raw_sprites.py")], check=True)

    # Render verification contact sheet (2x zoom on checkerboard + full panorama at top)
    SCRATCH_SHEET.parent.mkdir(parents=True, exist_ok=True)
    sheet_w = 1280
    sheet_h = 1040
    sheet = build_checkerboard(sheet_w, sheet_h, tile=16)
    draw = ImageDraw.Draw(sheet)

    # Top panorama preview (1024x256 centered)
    pano_prev = pano.resize((1024, 256), Image.Resampling.NEAREST)
    sheet.paste(pano_prev, (128, 18))
    draw.rectangle([127, 17, 1152, 274], outline=(250, 206, 70), width=2)
    # Also draw a vertical dashed seam line at center (where half meets mirrored half)
    draw.text((134, 2), "pano_track10.png (512x128, seamless mirror wrap)", fill=(250, 220, 120))

    # Sprites in 4x5 grid below (excluding pano)
    grid_items = [(n, im) for n, im in saved if n != "pano_track10"]
    cols = 6
    cw, ch = sheet_w // cols, 240
    for idx, (name, im) in enumerate(grid_items):
        r = idx // cols
        c = idx % cols
        ox = c * cw + 8
        oy = 290 + r * ch
        draw.rectangle([ox - 2, oy - 2, ox + cw - 14, oy + ch - 20], outline=(110, 110, 140), width=1)
        scale = min(1.85, (cw - 26) / im.width, (ch - 48) / im.height)
        zw = max(1, int(round(im.width * scale)))
        zh = max(1, int(round(im.height * scale)))
        zoomed = im.resize((zw, zh), Image.Resampling.NEAREST)
        px = ox + (cw - 16 - zw) // 2
        py = oy + 16 + (ch - 48 - zh) // 2
        sheet.paste(zoomed, (px, py), zoomed)
        draw.text((ox + 2, oy + ch - 36), f"{name.replace('prop_k10_', '')} {im.width}x{im.height}", fill=(255, 255, 255))

    sheet.save(SCRATCH_SHEET, "PNG")
    print(f"\nContact sheet saved: {SCRATCH_SHEET}")


if __name__ == "__main__":
    main()
