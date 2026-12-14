#!/usr/bin/env python3
"""
Builds LVGL 8.3 RGB565+Alpha (LV_IMG_CF_TRUE_COLOR_ALPHA) boot sprite assets
for Lela OS from the generated cartoon sprite sheets of Lola and sleeping baby.

Outputs:
  - src/gui/core/BootAssets.h
  - src/gui/core/BootAssets.c
  - optional preview PNGs for visual QA
"""

from __future__ import annotations
import os
import sys
from collections import deque
import numpy as np
from PIL import Image, ImageDraw, ImageFont

# Paths (adjust via args/env if needed)
REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT_DIR = os.path.join(REPO_ROOT, "src", "gui", "core")
ART_DIR = os.path.join(
    os.path.expanduser("~"),
    ".gemini", "antigravity", "brain",
    "a2a7204a-d105-47ca-9a8c-5f2e53a3edad",
)
SCRATCH_ART = os.path.join(ART_DIR, "scratch", "boot_art")

WALK_SHEET_PATH = os.path.join(ART_DIR, "lola_walk_sheet_1797284654589.jpg")
SIT_SHEET_PATH  = os.path.join(ART_DIR, "lola_sit_sheet_1797284779173.jpg")
BABY_IMG_PATH   = os.path.join(ART_DIR, "baby_sleep_1797284615814.jpg")


def key_chroma_green(img_rgb: Image.Image) -> Image.Image:
    """
    Converts a chroma-green (#00FF00) JPEG sprite image to clean straight-alpha RGBA:
    1. Identifies connected exterior chroma-green background via BFS from edges.
    2. Computes smooth anti-aliased alpha in transition band around outlines & whiskers.
    3. Despills green tint & unpremultiplies edge pixels so neither dark outlines
       nor white whiskers pick up halos on dark midnight-blue (#0B1224).
    """
    arr = np.asarray(img_rgb.convert("RGB"), dtype=np.float32)
    r = arr[:, :, 0]
    g = arr[:, :, 1]
    b = arr[:, :, 2]
    rb_max = np.maximum(r, b)
    g_ex = g - rb_max

    # Seed background from ANY strongly chroma-green pixel (catches both exterior
    # background and enclosed green pockets between tail/legs/paws, while leaving
    # all fur/skin/cloth colors untouched since none contain chroma green).
    h, w = r.shape
    bg_seed = (g_ex > 24.0) & (g > 80.0)
    pure_bg = (g_ex > 65.0) & (g > 115.0)
    visited = pure_bg.copy()
    visited[0, :] |= bg_seed[0, :]
    visited[h - 1, :] |= bg_seed[h - 1, :]
    visited[:, 0] |= bg_seed[:, 0]
    visited[:, w - 1] |= bg_seed[:, w - 1]
    ys0, xs0 = np.where(visited)
    q: deque[tuple[int, int]] = deque(zip(ys0.tolist(), xs0.tolist()))

    while q:
        cy, cx = q.popleft()
        if cy > 0 and not visited[cy - 1, cx] and bg_seed[cy - 1, cx]:
            visited[cy - 1, cx] = True
            q.append((cy - 1, cx))
        if cy + 1 < h and not visited[cy + 1, cx] and bg_seed[cy + 1, cx]:
            visited[cy + 1, cx] = True
            q.append((cy + 1, cx))
        if cx > 0 and not visited[cy, cx - 1] and bg_seed[cy, cx - 1]:
            visited[cy, cx - 1] = True
            q.append((cy, cx - 1))
        if cx + 1 < w and not visited[cy, cx + 1] and bg_seed[cy, cx + 1]:
            visited[cy, cx + 1] = True
            q.append((cy, cx + 1))

    # Dilate visited background by 3 px to catch soft anti-aliased fringe & JPEG halos
    fringe = visited.copy()
    for _ in range(3):
        p = fringe
        up    = np.vstack([p[1:, :], p[-1:, :]])
        down  = np.vstack([p[:1, :], p[:-1, :]])
        left  = np.hstack([p[:, 1:], p[:, -1:]])
        right = np.hstack([p[:, :1], p[:, :-1]])
        fringe = p | up | down | left | right

    # Smooth alpha from green excess in background & fringe band
    # Pure green has g_ex ~ 255 -> alpha = 0; neutral/warm/blue <= 16 -> alpha = 1
    t_low = 14.0
    t_high = 215.0
    alpha = np.ones((h, w), dtype=np.float32)
    mask_zone = fringe & (g_ex > t_low)
    alpha[mask_zone] = 1.0 - np.clip((g_ex[mask_zone] - t_low) / (t_high - t_low), 0.0, 1.0)
    alpha[visited & (g_ex > 110.0)] = 0.0
    alpha[alpha < 0.03] = 0.0

    # Despill green in fringe & semi-transparent pixels
    g_despilled = np.where(mask_zone, np.minimum(g, rb_max + 2.0), g)

    # Unpremultiply edge pixels mixed over (0, 255, 0) where green channel was stripped
    # Wait: observed rgb_obs = a * rgb_fg + (1 - a) * (0, 255, 0)
    # Since green_bg = 255 and rb_bg = 0, R_obs = a * R_fg and B_obs = a * B_fg!
    # Therefore R_fg = R_obs / a, B_fg = B_obs / a, and G_fg = min(G_despilled / a, max(R_fg, B_fg))!
    edge = mask_zone & (alpha > 0.03) & (alpha < 0.98)
    inv_a = np.where(edge, 1.0 / np.maximum(alpha, 0.14), 1.0)
    r_out = np.where(edge, np.clip(r * inv_a, 0.0, 255.0), r)
    b_out = np.where(edge, np.clip(b * inv_a, 0.0, 255.0), b)
    g_out = np.where(edge, np.clip(g_despilled * inv_a, 0.0, 255.0), g_despilled)
    # Clamp slight remaining green excess on edges
    rb_out_max = np.maximum(r_out, b_out)
    g_out = np.where(edge, np.minimum(g_out, rb_out_max + 2.0), g_out)

    rgba = np.stack([
        np.clip(np.rint(r_out), 0, 255).astype(np.uint8),
        np.clip(np.rint(g_out), 0, 255).astype(np.uint8),
        np.clip(np.rint(b_out), 0, 255).astype(np.uint8),
        np.clip(np.rint(alpha * 255.0), 0, 255).astype(np.uint8),
    ], axis=-1)
    return Image.fromarray(rgba, mode="RGBA")


def keep_main_component(rgba: Image.Image, alpha_thresh: int = 24) -> Image.Image:
    """Removes tiny stray speck components far from the main sprite."""
    arr = np.asarray(rgba)
    a = arr[:, :, 3]
    mask = a >= alpha_thresh
    h, w = mask.shape
    comp = np.zeros((h, w), dtype=np.int32)
    sizes = [0]
    cid = 0
    for y in range(h):
        xs = np.flatnonzero(mask[y] & (comp[y] == 0))
        for x in xs:
            if comp[y, x] != 0:
                continue
            cid += 1
            cnt = 0
            q = deque([(y, x)])
            comp[y, x] = cid
            while q:
                cy, cx = q.popleft()
                cnt += 1
                for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and comp[ny, nx] == 0:
                        comp[ny, nx] = cid
                        q.append((ny, nx))
            sizes.append(cnt)
    if cid <= 1:
        return rgba
    main_id = int(np.argmax(sizes))
    # Keep components of significant size (>= 4% of main component, e.g. disconnected whisker tip)
    keep = np.zeros((h, w), dtype=bool)
    min_sz = max(30, int(sizes[main_id] * 0.015))
    for k in range(1, len(sizes)):
        if sizes[k] >= min_sz:
            keep |= (comp == k)
    # Dilate keep by 3px to preserve soft alpha fringe around main body
    for _ in range(3):
        p = keep
        keep = p | np.vstack([p[1:, :], p[-1:, :]]) | np.vstack([p[:1, :], p[:-1, :]]) | np.hstack([p[:, 1:], p[:, -1:]]) | np.hstack([p[:, :1], p[:, :-1]])
    out = arr.copy()
    out[~keep, 3] = 0
    return Image.fromarray(out, mode="RGBA")


def bbox_of_alpha(rgba: Image.Image, thresh: int = 20) -> tuple[int, int, int, int]:
    a = np.asarray(rgba)[:, :, 3]
    ys, xs = np.where(a >= thresh)
    if len(xs) == 0:
        return (0, 0, rgba.width, rgba.height)
    return (int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1)


def resize_premultiplied(rgba: Image.Image, new_w: int, new_h: int) -> Image.Image:
    """Premultiply RGB before LANCZOS downscaling to avoid dark edge bleeding, then unpremultiply."""
    arr = np.asarray(rgba, dtype=np.float32)
    a = arr[:, :, 3:4] / 255.0
    pm = arr.copy()
    pm[:, :, :3] *= a
    pm_u8 = Image.fromarray(np.clip(np.rint(pm), 0, 255).astype(np.uint8), mode="RGBA")
    scaled = pm_u8.resize((new_w, new_h), Image.Resampling.LANCZOS)
    sarr = np.asarray(scaled, dtype=np.float32)
    sa = sarr[:, :, 3:4] / 255.0
    rgb = np.where(sa > (2.0 / 255.0), sarr[:, :, :3] / np.maximum(sa, 2.0 / 255.0), 0.0)
    out = np.concatenate([
        np.clip(np.rint(rgb), 0, 255).astype(np.uint8),
        np.clip(np.rint(sarr[:, :, 3:4]), 0, 255).astype(np.uint8),
    ], axis=-1)
    return Image.fromarray(out, mode="RGBA")


def build_walk_sprites(path: str, out_w: int = 168, out_h: int = 126, baseline_y: int = 122) -> list[Image.Image]:
    sheet = Image.open(path).convert("RGB")
    sw, sh = sheet.size
    cw, ch = sw // 3, sh // 2

    raw_cells: list[Image.Image] = []
    bboxes: list[tuple[int, int, int, int]] = []
    for r in range(2):
        for c in range(3):
            crop = sheet.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch))
            keyed = keep_main_component(key_chroma_green(crop))
            bb = bbox_of_alpha(keyed, 24)
            raw_cells.append(keyed)
            bboxes.append(bb)

    # Uniform scale across all 6 frames so cat body/head size stays constant
    max_bw = max(bb[2] - bb[0] for bb in bboxes)
    max_bh = max(bb[3] - bb[1] for bb in bboxes)
    scale = min((out_w - 8) / max_bw, (baseline_y - 4) / max_bh)

    # Align horizontally by upper-body/head median X so head doesn't wobble when paws extend
    sprites: list[Image.Image] = []
    torso_cx_target = out_w // 2
    for keyed, (x0, y0, x1, y1) in zip(raw_cells, bboxes):
        # Extract tightly around sprite with 4px pad
        pad = 6
        px0 = max(0, x0 - pad)
        py0 = max(0, y0 - pad)
        px1 = min(keyed.width, x1 + pad)
        py1 = min(keyed.height, y1 + pad)
        sub = keyed.crop((px0, py0, px1, py1))
        nw = max(1, int(round(sub.width * scale)))
        nh = max(1, int(round(sub.height * scale)))
        scaled = resize_premultiplied(sub, nw, nh)

        sx0, sy0, sx1, sy1 = bbox_of_alpha(scaled, 24)
        # Measure torso horizontal centroid (middle 20%..65% vertical slice excludes tail tip & outstretched front paw)
        sa = np.asarray(scaled)[:, :, 3]
        band_y0 = sy0 + int((sy1 - sy0) * 0.25)
        band_y1 = sy0 + int((sy1 - sy0) * 0.65)
        bys, bxs = np.where(sa[band_y0:band_y1, :] >= 40)
        torso_cx = float(bxs.mean()) if len(bxs) > 0 else (sx0 + sx1) / 2.0

        dx = int(round(torso_cx_target - torso_cx))
        dy = baseline_y - sy1
        canvas = Image.new("RGBA", (out_w, out_h), (0, 0, 0, 0))
        canvas.paste(scaled, (dx, dy))
        sprites.append(canvas)

    return sprites


def build_sit_sprites(path: str, walk_torso_h_px: float, out_w: int = 168, out_h: int = 136, baseline_y: int = 132) -> list[Image.Image]:
    sheet = Image.open(path).convert("RGB")
    sw, sh = sheet.size
    hw = sw // 2
    halves = [
        keep_main_component(key_chroma_green(sheet.crop((0, 0, hw, sh)))),
        keep_main_component(key_chroma_green(sheet.crop((hw, 0, sw, sh)))),
    ]
    bbs = [bbox_of_alpha(h, 24) for h in halves]

    # Align half 1's bounding box bottom & X-center to half 0 for zero blink jitter
    bw0 = bbs[0][2] - bbs[0][0]
    bh0 = bbs[0][3] - bbs[0][1]
    # Scale sitting cat so its size harmonizes cleanly with walking cat (~1.06x walk height)
    target_h = min(baseline_y - 4, int(round(walk_torso_h_px * 1.12)))
    scale = min((out_w - 8) / bw0, target_h / bh0)

    out_sprites: list[Image.Image] = []
    for idx, (keyed, (x0, y0, x1, y1)) in enumerate(zip(halves, bbs)):
        pad = 6
        px0 = max(0, x0 - pad)
        py0 = max(0, y0 - pad)
        px1 = min(keyed.width, x1 + pad)
        py1 = min(keyed.height, y1 + pad)
        sub = keyed.crop((px0, py0, px1, py1))
        nw = max(1, int(round(sub.width * scale)))
        nh = max(1, int(round(sub.height * scale)))
        scaled = resize_premultiplied(sub, nw, nh)

        sx0, sy0, sx1, sy1 = bbox_of_alpha(scaled, 24)
        if idx == 0:
            dx_ref = (out_w - (sx1 + sx0)) // 2
            dy_ref = baseline_y - sy1
        canvas = Image.new("RGBA", (out_w, out_h), (0, 0, 0, 0))
        canvas.paste(scaled, (dx_ref if idx == 0 else (out_w - (sx1 + sx0)) // 2, baseline_y - sy1))
        out_sprites.append(canvas)

    return out_sprites


def build_baby_sprite(path: str, out_w: int = 210, out_h: int = 176) -> Image.Image:
    img = Image.open(path).convert("RGB")
    keyed = keep_main_component(key_chroma_green(img))
    x0, y0, x1, y1 = bbox_of_alpha(keyed, 20)
    pad = 8
    sub = keyed.crop((max(0, x0 - pad), max(0, y0 - pad), min(keyed.width, x1 + pad), min(keyed.height, y1 + pad)))
    scale = min((out_w - 10) / (x1 - x0), (out_h - 10) / (y1 - y0))
    nw = max(1, int(round(sub.width * scale)))
    nh = max(1, int(round(sub.height * scale)))
    scaled = resize_premultiplied(sub, nw, nh)

    sx0, sy0, sx1, sy1 = bbox_of_alpha(scaled, 20)
    dx = (out_w - (sx0 + sx1)) // 2
    dy = (out_h - (sy0 + sy1)) // 2
    canvas = Image.new("RGBA", (out_w, out_h), (0, 0, 0, 0))
    canvas.paste(scaled, (dx, dy))
    return canvas


def rgba_to_lvgl_rgb565_alpha(img: Image.Image) -> bytes:
    """Encodes RGBA into LVGL 8.3 LV_IMG_CF_TRUE_COLOR_ALPHA (LV_COLOR_DEPTH=16, SWAP=0)."""
    arr = np.asarray(img, dtype=np.uint16)
    r = (arr[:, :, 0] >> 3) & 0x1F
    g = (arr[:, :, 1] >> 2) & 0x3F
    b = (arr[:, :, 2] >> 3) & 0x1F
    a = arr[:, :, 3].astype(np.uint8)
    rgb565 = (r << 11) | (g << 5) | b
    lo = (rgb565 & 0xFF).astype(np.uint8)
    hi = ((rgb565 >> 8) & 0xFF).astype(np.uint8)
    packed = np.stack([lo, hi, a], axis=-1).reshape(-1)
    return packed.tobytes()


def write_c_assets(sprites: list[tuple[str, Image.Image]], walk_count: int) -> int:
    os.makedirs(OUT_DIR, exist_ok=True)
    h_path = os.path.join(OUT_DIR, "BootAssets.h")
    c_path = os.path.join(OUT_DIR, "BootAssets.c")

    # Header
    h_lines = [
        "#pragma once",
        "#include <lvgl.h>",
        "",
        "// Automatisch erzeugt durch tools/build_boot_assets.py.",
        "// Nicht von Hand editieren.",
        "",
        "#ifdef __cplusplus",
        'extern "C" {',
        "#endif",
        "",
    ]
    for name, _ in sprites:
        h_lines.append(f"LV_IMG_DECLARE({name});")
    h_lines += [
        "",
        f"#define BOOT_LOLA_WALK_COUNT {walk_count}",
        "extern const lv_img_dsc_t* const BOOT_LOLA_WALK_FRAMES[BOOT_LOLA_WALK_COUNT];",
        "",
        "#ifdef __cplusplus",
        "}",
        "#endif",
        "",
    ]
    with open(h_path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(h_lines))

    # C Source
    total_bytes = 0
    c_lines = [
        '#include "BootAssets.h"',
        "",
        "#ifndef LV_ATTRIBUTE_MEM_ALIGN",
        "#define LV_ATTRIBUTE_MEM_ALIGN",
        "#endif",
        "",
    ]

    for name, img in sprites:
        raw = rgba_to_lvgl_rgb565_alpha(img)
        total_bytes += len(raw)
        attr_macro = f"LV_ATTRIBUTE_IMG_{name.upper()}"
        c_lines += [
            f"#ifndef {attr_macro}",
            f"#define {attr_macro}",
            "#endif",
            "",
            f"const LV_ATTRIBUTE_MEM_ALIGN {attr_macro} uint8_t {name}_map[] = {{",
        ]
        # Format 18 bytes per line for readable, fast-compiling C source
        hex_bytes = [f"0x{byte:02x}" for byte in raw]
        for i in range(0, len(hex_bytes), 18):
            c_lines.append("    " + ", ".join(hex_bytes[i:i + 18]) + ",")
        c_lines += [
            "};",
            "",
            f"const lv_img_dsc_t {name} = {{",
            "    .header.cf = LV_IMG_CF_TRUE_COLOR_ALPHA,",
            "    .header.always_zero = 0,",
            "    .header.reserved = 0,",
            f"    .header.w = {img.width},",
            f"    .header.h = {img.height},",
            f"    .data_size = {len(raw)},",
            f"    .data = {name}_map,",
            "};",
            "",
        ]

    walk_ptrs = ", ".join(f"&boot_lola_walk_{i}" for i in range(walk_count))
    c_lines += [
        f"const lv_img_dsc_t* const BOOT_LOLA_WALK_FRAMES[BOOT_LOLA_WALK_COUNT] = {{ {walk_ptrs} }};",
        "",
    ]

    with open(c_path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(c_lines))

    return total_bytes


def render_previews(walk: list[Image.Image], sit: list[Image.Image], baby: Image.Image) -> None:
    os.makedirs(SCRATCH_ART, exist_ok=True)
    # 1. Sprite verification sheet on midnight blue (#0F1A33)
    bg_col = (15, 26, 51, 255)
    sheet = Image.new("RGBA", (960, 480), bg_col)
    draw = ImageDraw.Draw(sheet)

    x = 20
    y = 20
    for i, sp in enumerate(walk):
        cx = x + (i % 4) * 200
        cy = y + (i // 4) * 150
        draw.rectangle((cx - 1, cy - 1, cx + sp.width, cy + sp.height), outline=(56, 189, 248, 110))
        draw.line((cx, cy + 122, cx + sp.width, cy + 122), fill=(250, 204, 21, 140))
        sheet.alpha_composite(sp, (cx, cy))
        draw.text((cx + 4, cy + 2), f"W{i}", fill=(203, 213, 225, 255))

    for i, sp in enumerate(sit):
        cx = 20 + i * 200
        cy = 325
        draw.rectangle((cx - 1, cy - 1, cx + sp.width, cy + sp.height), outline=(56, 189, 248, 110))
        draw.line((cx, cy + 132, cx + sp.width, cy + 132), fill=(250, 204, 21, 140))
        sheet.alpha_composite(sp, (cx, cy))
        draw.text((cx + 4, cy + 2), f"S{i}", fill=(203, 213, 225, 255))

    bx, by = 460, 290
    draw.rectangle((bx - 1, by - 1, bx + baby.width, by + baby.height), outline=(56, 189, 248, 110))
    sheet.alpha_composite(baby, (bx, by))
    draw.text((bx + 4, by + 2), "BABY", fill=(203, 213, 225, 255))
    sheet.convert("RGB").save(os.path.join(SCRATCH_ART, "boot_preview_sheet.png"))

    # 2. Full 1280x720 Night Scene Mockup Preview
    scene = Image.new("RGBA", (1280, 720), (11, 18, 36, 255))
    sd = ImageDraw.Draw(scene)
    for row in range(720):
        t = row / 719.0
        cr = int(11 + t * (22 - 11))
        cg = int(18 + t * (36 - 18))
        cb = int(36 + t * (66 - 36))
        sd.line((0, row, 1279, row), fill=(cr, cg, cb, 255))

    # Crescent moon
    sd.ellipse((1060, 48, 1132, 120), fill=(253, 230, 138, 255))
    sd.ellipse((1082, 42, 1152, 112), fill=(12, 20, 40, 255))
    for sx, sy, sr in [(140, 72, 3), (260, 115, 2), (410, 56, 3), (890, 82, 2), (980, 140, 3), (1180, 145, 2)]:
        sd.ellipse((sx - sr, sy - sr, sx + sr, sy + sr), fill=(226, 232, 240, 190))

    # Bar + Mat
    sd.rounded_rectangle((310, 345, 970, 359), radius=7, fill=(30, 41, 59, 255), outline=(51, 65, 85, 255))
    sd.rounded_rectangle((310, 345, 760, 359), radius=7, fill=(56, 189, 248, 255))
    sd.rounded_rectangle((794, 344, 990, 368), radius=12, fill=(51, 65, 85, 255), outline=(100, 116, 139, 255), width=2)

    # Walking Lola at ~68% progress + Shadow
    sd.ellipse((612, 336, 706, 350), fill=(0, 0, 0, 95))
    scene.alpha_composite(walk[1], (575, 221))

    # Sitting Lola ghost preview on mat (dashed reference placement)
    # scene.alpha_composite(sit[0], (808, 218))

    # Baby at bottom center with soft translucent glow
    glow_layer = Image.new("RGBA", (1280, 720), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow_layer)
    gd.ellipse((495, 415, 785, 655), fill=(56, 189, 248, 28))
    scene = Image.alpha_composite(scene, glow_layer)
    scene.alpha_composite(baby, (535, 438))

    # Show Sitting Lola ghosted lightly on the mat on top-right edge for scale QA?
    # Better: show Walking Lola on track and Sitting Lola at 80% opa just beside/on mat!
    scene.alpha_composite(sit[0], (806, 211))
    scene.convert("RGB").save(os.path.join(SCRATCH_ART, "boot_scene_preview.png"))


def main() -> int:
    walk = build_walk_sprites(WALK_SHEET_PATH)
    # Compute visual body height of walk frame 0 to harmonize sit scale
    wb = bbox_of_alpha(walk[0], 24)
    walk_h = wb[3] - wb[1]
    sit = build_sit_sprites(SIT_SHEET_PATH, walk_torso_h_px=float(walk_h))
    baby = build_baby_sprite(BABY_IMG_PATH)

    # Check whether frame 3 in walk sheet differs enough or reorder cleanly:
    # Let's include all 6 initially and inspect boot_preview_sheet.png.
    sprites: list[tuple[str, Image.Image]] = []
    for i, sp in enumerate(walk):
        sprites.append((f"boot_lola_walk_{i}", sp))
    for i, sp in enumerate(sit):
        sprites.append((f"boot_lola_sit_{i}", sp))
    sprites.append(("boot_baby_sleep", baby))

    total_bytes = write_c_assets(sprites, walk_count=len(walk))
    render_previews(walk, sit, baby)
    print(f"Generated {len(sprites)} LVGL sprites ({total_bytes / 1024:.1f} KB flash) -> {OUT_DIR}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
