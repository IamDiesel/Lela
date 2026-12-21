#!/usr/bin/env python3
"""
Slices and chroma-keys the 12 Nano Banana 3 ceremony sprite sheets into 44 production
PNGs (+ .r565 caches via gen_raw_sprites.py), detects exact blank signboard coordinates
on the cheer/boo grandstands, and outputs a checkerboard verification contact sheet.
"""
from __future__ import annotations

import subprocess
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ART_DIR = Path(r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad")
REPO_ROOT = Path(r"C:\Users\Lenovo\Documents\PlatformIO\Lela")
SPR_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart" / "sprites"
SCRATCH_SHEET = ART_DIR / "scratch" / "ceremony_nb3_verified.png"

CHAR_SHEETS = [
    ("lola",     ART_DIR / "lola_win_clap_spritesheet_1797664043629.jpg",          "green"),
    ("snuggles", ART_DIR / "mr_snuggles_win_clap_sheet_1797664033661.jpg",         "green"),
    ("fox",      ART_DIR / "fuchs_win_clap_spritesheet_refined_1797664060906.jpg", "magenta"),
    ("orange",   ART_DIR / "oranger_kater_win_clap_spritesheet_1797664034443.jpg", "green"),
    ("baby",     ART_DIR / "baby_sprite_sheet_win_clap_1797664035106.jpg",         "green"),
    ("dobby",    ART_DIR / "dobby_spritesheet_win_clap_v2_1797664068887.jpg",      "green"),
    ("peng_m",   ART_DIR / "herr_pinguin_win_clap_spritesheet_1797664054842.jpg",  "green"),
    ("peng_f",   ART_DIR / "frau_pinguin_sprite_sheet_1797664049302.jpg",          "green"),
]

DUCK_SHEET = ART_DIR / "enten_kueken_spritesheet_v2_1797664074045.jpg"
DUCK_ENVY_SHEET = ART_DIR / "enten_kueken_envy_2x1_spritesheet_v2_1797670162140.jpg"
STAND_CHEER_SHEET = ART_DIR / "cat_grandstand_cheer_frames_1797664065379.jpg"
STAND_BOO_SHEET = ART_DIR / "angry_cat_grandstand_frames_1797664062669.jpg"
STAGE_CLOUD_SHEET = ART_DIR / "podium_and_storm_cloud_1797664049799.jpg"


def chroma_key_cell(im: Image.Image, mode: str, clear_holes: bool = False) -> Image.Image:
    """Border-seeded flood-fill + chroma-dominance hole cleanup + AA ramp + despill."""
    rgb = np.asarray(im.convert("RGB"), dtype=np.float32)
    h, w, _ = rgb.shape
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]

    if mode == "green":
        # Pure bright green #00FF00 background score
        dom = g - np.maximum(r, b)
        hard_bg = (dom > 68.0) & (g > 110.0)
        soft_bg = (dom > 28.0) & (g > 90.0)
        hole_bg = (dom > 95.0) & (g > 155.0)
    else:
        # Pure bright magenta #FF00FF background score
        dom = np.minimum(r, b) - g
        hard_bg = (dom > 68.0) & (r > 110.0) & (b > 110.0)
        soft_bg = (dom > 28.0) & (r > 90.0) & (b > 90.0)
        hole_bg = (dom > 95.0) & (r > 155.0) & (b > 155.0)

    # Border-seeded flood-fill on hard_bg
    bg_mask = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        if hard_bg[0, x] and not bg_mask[0, x]:
            bg_mask[0, x] = True; q.append((0, x))
        if hard_bg[h - 1, x] and not bg_mask[h - 1, x]:
            bg_mask[h - 1, x] = True; q.append((h - 1, x))
    for y in range(h):
        if hard_bg[y, 0] and not bg_mask[y, 0]:
            bg_mask[y, 0] = True; q.append((y, 0))
        if hard_bg[y, w - 1] and not bg_mask[y, w - 1]:
            bg_mask[y, w - 1] = True; q.append((y, w - 1))

    while q:
        y, x = q.popleft()
        if y > 0 and hard_bg[y - 1, x] and not bg_mask[y - 1, x]:
            bg_mask[y - 1, x] = True; q.append((y - 1, x))
        if y + 1 < h and hard_bg[y + 1, x] and not bg_mask[y + 1, x]:
            bg_mask[y + 1, x] = True; q.append((y + 1, x))
        if x > 0 and hard_bg[y, x - 1] and not bg_mask[y, x - 1]:
            bg_mask[y, x - 1] = True; q.append((y, x - 1))
        if x + 1 < w and hard_bg[y, x + 1] and not bg_mask[y, x + 1]:
            bg_mask[y, x + 1] = True; q.append((y, x + 1))

    # Clear enclosed bright chroma holes (e.g. between sign sticks, cat-tree poles, robot brush gaps)
    if clear_holes:
        bg_mask = bg_mask | hole_bg

    alpha = np.ones((h, w), dtype=np.float32)
    alpha[bg_mask] = 0.0

    # 3px edge ring for soft AA & despill
    ring = bg_mask.copy()
    for _ in range(3):
        up = np.zeros_like(ring); up[1:] = ring[:-1]
        dn = np.zeros_like(ring); dn[:-1] = ring[1:]
        lt = np.zeros_like(ring); lt[:, 1:] = ring[:, :-1]
        rt = np.zeros_like(ring); rt[:, :-1] = ring[:, 1:]
        ring = ring | up | dn | lt | rt
    edge = ring & (~bg_mask)

    # Soft alpha falloff on edge pixels still tinted by chroma
    soft_edge = edge & soft_bg
    alpha[soft_edge] = np.clip((68.0 - dom[soft_edge]) / 40.0, 0.0, 1.0)

    # Despill ONLY on edge ring (preserves Fox's emerald-green scarf & Cheer's lime-green sign!)
    out_rgb = rgb.copy()
    if mode == "green":
        max_rb = np.maximum(out_rgb[:, :, 0], out_rgb[:, :, 2])
        spill = edge & (out_rgb[:, :, 1] > max_rb)
        out_rgb[spill, 1] = max_rb[spill]
    else:
        avg_g = out_rgb[:, :, 1]
        spill_r = edge & (out_rgb[:, :, 0] > avg_g + 15.0) & (out_rgb[:, :, 2] > avg_g + 15.0)
        cap = np.minimum(out_rgb[:, :, 0], out_rgb[:, :, 2])
        excess = np.maximum(0.0, cap - avg_g) * 0.75
        out_rgb[spill_r, 0] = np.clip(out_rgb[spill_r, 0] - excess[spill_r], 0, 255)
        out_rgb[spill_r, 2] = np.clip(out_rgb[spill_r, 2] - excess[spill_r], 0, 255)

    out_rgba = np.dstack([
        np.clip(out_rgb, 0, 255).astype(np.uint8),
        np.clip(alpha * 255.0, 0, 255).astype(np.uint8),
    ])
    return Image.fromarray(out_rgba, "RGBA")


def crop_tight(im: Image.Image, alpha_thresh: int = 24) -> Image.Image:
    arr = np.asarray(im)
    ys, xs = np.where(arr[:, :, 3] > alpha_thresh)
    if len(xs) == 0:
        return im
    return im.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))


def fit_bottom_center(im: Image.Image, tw: int, th: int, pad_x: int = 2, pad_top: int = 2, pad_bot: int = 2) -> Image.Image:
    cropped = crop_tight(im)
    cw, ch = cropped.size
    avail_w = max(1, tw - pad_x * 2)
    avail_h = max(1, th - pad_top - pad_bot)
    scale = min(avail_w / cw, avail_h / ch)
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    ox = (tw - nw) // 2
    oy = th - pad_bot - nh
    canvas.paste(resized, (ox, oy), resized)
    return canvas


def fit_with_common_scale(cells: list[Image.Image], tw: int, th: int, pad_x: int = 2, pad_top: int = 2, pad_bot: int = 2) -> list[Image.Image]:
    """Scale related animation frames uniformly so head/body size stays rock-steady."""
    cropped = [crop_tight(c) for c in cells]
    max_w = max(c.size[0] for c in cropped)
    max_h = max(c.size[1] for c in cropped)
    scale = min((tw - pad_x * 2) / max_w, (th - pad_top - pad_bot) / max_h)
    out = []
    for c in cropped:
        nw = max(1, int(round(c.size[0] * scale)))
        nh = max(1, int(round(c.size[1] * scale)))
        r = c.resize((nw, nh), Image.Resampling.LANCZOS)
        canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
        canvas.paste(r, ((tw - nw) // 2, th - pad_bot - nh), r)
        out.append(canvas)
    return out


def detect_signboards(im: Image.Image, label: str):
    """Detect approximate (cx, cy, w, h) centers of the 4 blank signboards in upper half."""
    arr = np.asarray(im)
    h, w, _ = arr.shape
    r, g, b, a = arr[:, :, 0].astype(int), arr[:, :, 1].astype(int), arr[:, :, 2].astype(int), arr[:, :, 3]
    print(f"\n[{label}] {w}x{h} signboard probe (upper 52%):")
    # Search 4 horizontal bands
    if label.startswith("cheer"):
        tests = [
            ("pink",   (r > 200) & (g > 130) & (g < 210) & (b > 160) & (b < 235) & (a > 200)),
            ("yellow", (r > 210) & (g > 195) & (b < 110) & (a > 200)),
            ("cyan",   (r < 140) & (g > 190) & (b > 205) & (a > 200)),
            ("green",  (r > 100) & (r < 185) & (g > 195) & (b < 130) & (a > 200)),
        ]
    else:
        tests = [
            ("white_L",  (r > 215) & (g > 210) & (b > 200) & (a > 200)),
            ("yellow_L", (r > 210) & (g > 180) & (b < 100) & (a > 200)),
            ("yellow_R", (r > 210) & (g > 180) & (b < 100) & (a > 200)),
            ("white_R",  (r > 215) & (g > 210) & (b > 200) & (a > 200)),
        ]
    x_ranges = [
        (0, int(w * 0.25)),
        (int(w * 0.25), int(w * 0.50)),
        (int(w * 0.50), int(w * 0.75)),
        (int(w * 0.75), w),
    ]
    for (name, mask), (x0, x1) in zip(tests, x_ranges):
        sub = mask[:int(h * 0.55), x0:x1]
        ys, xs = np.where(sub)
        if len(xs) > 20:
            bx0, bx1 = int(xs.min()) + x0, int(xs.max()) + x0
            by0, by1 = int(ys.min()), int(ys.max())
            cx, cy = (bx0 + bx1) // 2, (by0 + by1) // 2
            print(f"  {name:9s}: cx={cx:3d} cy={cy:3d} w={bx1-bx0:2d} h={by1-by0:2d} (rel dx={cx - w//2:+4d}, dy={cy - h:+4d})")
        else:
            print(f"  {name:9s}: not found ({len(xs)} px)")


def make_checker(w: int, h: int, cell: int = 12) -> Image.Image:
    im = Image.new("RGB", (w, h), (42, 48, 60))
    dr = ImageDraw.Draw(im)
    for y in range(0, h, cell):
        for x in range(0, w, cell):
            if ((x // cell) + (y // cell)) % 2 == 0:
                dr.rectangle([x, y, x + cell - 1, y + cell - 1], fill=(58, 66, 82))
    return im


def main():
    SPR_DIR.mkdir(parents=True, exist_ok=True)
    saved: list[tuple[str, Image.Image]] = []

    # 1) 8 characters: 2x2 -> win_a, win_b, clap_a, clap_b (84x92)
    for cid, path, mode in CHAR_SHEETS:
        im = Image.open(path).convert("RGB")
        w, h = im.size
        hw, hh = w // 2, h // 2
        raw_cells = [
            chroma_key_cell(im.crop((0, 0, hw, hh)), mode, clear_holes=True),
            chroma_key_cell(im.crop((hw, 0, w, hh)), mode, clear_holes=True),
            chroma_key_cell(im.crop((0, hh, hw, h)), mode, clear_holes=True),
            chroma_key_cell(im.crop((hw, hh, w, h)), mode, clear_holes=True),
        ]
        fitted = fit_with_common_scale(raw_cells, 84, 92, pad_x=2, pad_top=2, pad_bot=2)
        names = [f"podium_{cid}_win_a", f"podium_{cid}_win_b", f"podium_{cid}_clap_a", f"podium_{cid}_clap_b"]
        for nm, spr in zip(names, fitted):
            dst = SPR_DIR / f"{nm}.png"
            spr.save(dst, "PNG")
            saved.append((nm, spr))
        print(f"OK {cid:8s}: 4 frames saved (84x92)")

    # 2) Entenkueken: 2x3 -> win_a/b, (envy_a/b overridden with dedicated scheming 2x1 sheet), angry_a/b (88x96)
    im = Image.open(DUCK_SHEET).convert("RGB")
    w, h = im.size
    hw, rh = w // 2, h // 3
    duck_raw = []
    for row in range(3):
        for col in range(2):
            duck_raw.append(chroma_key_cell(im.crop((col * hw, row * rh, (col + 1) * hw, (row + 1) * rh)), "green", clear_holes=True))
    im_envy = Image.open(DUCK_ENVY_SHEET).convert("RGB")
    ew, eh = im_envy.size
    ehw = ew // 2
    envy_raw = [
        chroma_key_cell(im_envy.crop((0, 0, ehw, eh)), "green", clear_holes=True),
        chroma_key_cell(im_envy.crop((ehw, 0, ew, eh)), "green", clear_holes=True),
    ]
    base_fit = fit_with_common_scale([duck_raw[0], duck_raw[1], duck_raw[4], duck_raw[5]], 88, 96, pad_x=2, pad_top=2, pad_bot=2)
    envy_fit = fit_with_common_scale(envy_raw, 88, 96, pad_x=2, pad_top=2, pad_bot=2)
    duck_fit = [base_fit[0], base_fit[1], envy_fit[0], envy_fit[1], base_fit[2], base_fit[3]]
    duck_names = [
        "podium_duck_win_a", "podium_duck_win_b",
        "podium_duck_envy_a", "podium_duck_envy_b",
        "podium_duck_angry_a", "podium_duck_angry_b",
    ]
    for nm, spr in zip(duck_names, duck_fit):
        spr.save(SPR_DIR / f"{nm}.png", "PNG")
        saved.append((nm, spr))
    print("OK duck    : 6 frames saved (88x96)")

    # 3) Grandstands: 1x2 stacked -> cheer_a/b, boo_a/b (360x136)
    for mode, path in (("cheer", STAND_CHEER_SHEET), ("boo", STAND_BOO_SHEET)):
        im = Image.open(path).convert("RGB")
        w, h = im.size
        hh = h // 2
        top = chroma_key_cell(im.crop((0, 0, w, hh)), "magenta", clear_holes=True)
        bot = chroma_key_cell(im.crop((0, hh, w, h)), "magenta", clear_holes=True)
        pair = fit_with_common_scale([top, bot], 360, 136, pad_x=2, pad_top=2, pad_bot=2)
        for suf, spr in zip(("a", "b"), pair):
            nm = f"podium_stand_{mode}_{suf}"
            spr.save(SPR_DIR / f"{nm}.png", "PNG")
            saved.append((nm, spr))
            detect_signboards(spr, f"{mode}_{suf}")
        print(f"OK stand_{mode}: 2 frames saved (360x136)")

    # 4) Stage + Storm Cloud: 1x2 stacked (stage=320x104, cloud=84x54)
    im = Image.open(STAGE_CLOUD_SHEET).convert("RGB")
    w, h = im.size
    split_y = int(h * 0.48)
    stage_raw = chroma_key_cell(im.crop((0, 0, w, split_y)), "magenta", clear_holes=True)
    cloud_raw = chroma_key_cell(im.crop((0, split_y, w, h)), "magenta", clear_holes=True)
    stage = fit_bottom_center(stage_raw, 320, 104, pad_x=2, pad_top=2, pad_bot=2)
    cloud = fit_bottom_center(cloud_raw, 84, 54, pad_x=2, pad_top=2, pad_bot=2)
    stage.save(SPR_DIR / "podium_stage.png", "PNG")
    cloud.save(SPR_DIR / "podium_stormcloud.png", "PNG")
    saved.append(("podium_stage", stage))
    saved.append(("podium_stormcloud", cloud))
    print("OK stage (320x104) & stormcloud (84x54) saved")

    # 5) Build verification contact sheet over checkerboard
    cw, ch = 1280, 920
    sheet = make_checker(cw, ch, 14)
    dr = ImageDraw.Draw(sheet)

    # Rows 1-4: 8 chars (8x4=32) at 8 cols
    x0, y0 = 14, 14
    cell_w, cell_h = 104, 114
    idx = 0
    for r in range(4):
        for c in range(8):
            nm, spr = saved[idx]
            idx += 1
            px, py = x0 + c * cell_w, y0 + r * cell_h
            sheet.paste(spr, (px + (cell_w - spr.width) // 2, py + 4), spr)
            dr.text((px + 4, py + 98), nm.replace("podium_", ""), fill=(240, 240, 240))

    # Row 5: Duck (6 frames) + stormcloud + stage label
    dy = y0 + 4 * cell_h + 6
    for i in range(6):
        nm, spr = saved[idx]
        idx += 1
        px = x0 + i * 108
        sheet.paste(spr, (px + 8, dy + 4), spr)
        dr.text((px + 4, dy + 102), nm.replace("podium_", ""), fill=(255, 230, 120))

    # Grandstands (4)
    gy = dy + 124
    for i in range(4):
        nm, spr = saved[idx]
        idx += 1
        col = i % 2
        row = i // 2
        px = x0 + col * 380
        py = gy + row * 156
        sheet.paste(spr, (px, py), spr)
        dr.text((px + 4, py + 138), nm, fill=(140, 235, 255))

    # Stage & Cloud on right side
    nm_st, sp_st = saved[idx]; idx += 1
    nm_cl, sp_cl = saved[idx]; idx += 1
    sheet.paste(sp_st, (860, gy + 10), sp_st)
    dr.text((864, gy + 120), nm_st, fill=(255, 215, 80))
    sheet.paste(sp_cl, (960, gy + 165), sp_cl)
    dr.text((964, gy + 225), nm_cl, fill=(200, 200, 255))

    SCRATCH_SHEET.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(SCRATCH_SHEET, "PNG")
    print(f"\nSaved {len(saved)} PNG sprites & verification sheet: {SCRATCH_SHEET}")

    # 6) Regenerate .r565 caches
    subprocess.run([sys.executable, str(REPO_ROOT / "tools" / "gen_raw_sprites.py")], check=True)


if __name__ == "__main__":
    main()
