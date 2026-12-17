#!/usr/bin/env python3
"""
Extracts, chroma-keys, and archives all Lola Jump & Run sprites under assets/lola_sprites/
and builds compact 8-bit indexed RGB565 C assets in src/gui/game/LolaGameAssets.{h,c}.
"""

from __future__ import annotations
import os
import sys
from collections import deque
import numpy as np
from PIL import Image, ImageDraw

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ART_DIR = os.path.join(
    os.path.expanduser("~"),
    ".gemini", "antigravity", "brain",
    "a2a7204a-d105-47ca-9a8c-5f2e53a3edad",
)
SPRITE_ARCHIVE = os.path.join(REPO_ROOT, "assets", "lola_sprites")
GAME_SRC_DIR   = os.path.join(REPO_ROOT, "src", "gui", "game")
PREVIEW_PATH   = os.path.join(ART_DIR, "scratch", "lola_game_sprites_preview.png")

WALK_RAW    = os.path.join(SPRITE_ARCHIVE, "raw", "lola_walk_sheet_1797284710904.jpg")
SIT_RAW     = os.path.join(SPRITE_ARCHIVE, "raw", "lola_sit_sheet_1797284779173.jpg")
BABY_SL_RAW = os.path.join(SPRITE_ARCHIVE, "raw", "baby_sleep_1797284615814.jpg")

ACTIONS_RAW = os.path.join(SPRITE_ARCHIVE, "raw", "lola_actions_sheet_1797415237078.jpg")
BABY_RAW    = os.path.join(SPRITE_ARCHIVE, "raw", "baby_chase_sheet_1797415242607.jpg")
PROPS_RAW   = os.path.join(SPRITE_ARCHIVE, "raw", "lola_props_sheet_1797415230474.jpg")
DLC_CHR_RAW = os.path.join(SPRITE_ARCHIVE, "raw", "dlc_chars_sheet_1797421403292.jpg")
DLC_PRP_RAW = os.path.join(SPRITE_ARCHIVE, "raw", "dlc_props_sheet_1797421366923.jpg")
XXL_ANM_RAW = os.path.join(SPRITE_ARCHIVE, "raw", "xxl_animals_sheet_1797423021028.jpg")
XXL_TCH_RAW = os.path.join(SPRITE_ARCHIVE, "raw", "xxl_tech_birds_sheet_1797423023585.jpg")


def key_chroma_green(img_rgb: Image.Image) -> Image.Image:
    arr = np.asarray(img_rgb.convert("RGB"), dtype=np.float32)
    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
    rb_max = np.maximum(r, b)
    g_ex = g - rb_max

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
            visited[cy - 1, cx] = True; q.append((cy - 1, cx))
        if cy + 1 < h and not visited[cy + 1, cx] and bg_seed[cy + 1, cx]:
            visited[cy + 1, cx] = True; q.append((cy + 1, cx))
        if cx > 0 and not visited[cy, cx - 1] and bg_seed[cy, cx - 1]:
            visited[cy, cx - 1] = True; q.append((cy, cx - 1))
        if cx + 1 < w and not visited[cy, cx + 1] and bg_seed[cy, cx + 1]:
            visited[cy, cx + 1] = True; q.append((cy, cx + 1))

    fringe = visited.copy()
    for _ in range(3):
        p = fringe
        fringe = p | np.vstack([p[1:, :], p[-1:, :]]) | np.vstack([p[:1, :], p[:-1, :]]) | np.hstack([p[:, 1:], p[:, -1:]]) | np.hstack([p[:, :1], p[:, :-1]])

    t_low, t_high = 14.0, 215.0
    alpha = np.ones((h, w), dtype=np.float32)
    mask_zone = fringe & (g_ex > t_low)
    alpha[mask_zone] = 1.0 - np.clip((g_ex[mask_zone] - t_low) / (t_high - t_low), 0.0, 1.0)
    alpha[visited & (g_ex > 110.0)] = 0.0
    alpha[alpha < 0.03] = 0.0

    g_despilled = np.where(mask_zone, np.minimum(g, rb_max + 2.0), g)
    edge = mask_zone & (alpha > 0.03) & (alpha < 0.98)
    inv_a = np.where(edge, 1.0 / np.maximum(alpha, 0.14), 1.0)
    r_out = np.where(edge, np.clip(r * inv_a, 0.0, 255.0), r)
    b_out = np.where(edge, np.clip(b * inv_a, 0.0, 255.0), b)
    g_out = np.where(edge, np.clip(g_despilled * inv_a, 0.0, 255.0), g_despilled)
    rb_out_max = np.maximum(r_out, b_out)
    g_out = np.where(edge, np.minimum(g_out, rb_out_max + 2.0), g_out)

    rgba = np.stack([
        np.clip(np.rint(r_out), 0, 255).astype(np.uint8),
        np.clip(np.rint(g_out), 0, 255).astype(np.uint8),
        np.clip(np.rint(b_out), 0, 255).astype(np.uint8),
        np.clip(np.rint(alpha * 255.0), 0, 255).astype(np.uint8),
    ], axis=-1)
    return Image.fromarray(rgba, mode="RGBA")


def key_chroma_magenta(img_rgb: Image.Image) -> Image.Image:
    """Flood-fill chroma-key for pure #FF00FF magenta backgrounds (preserves all green leaves!)."""
    arr = np.asarray(img_rgb.convert("RGB"), dtype=np.float32)
    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
    rb_min = np.minimum(r, b)
    mag_ex = rb_min - g

    h, w = r.shape
    bg_seed = (mag_ex > 24.0) & (r > 90.0) & (b > 90.0)
    pure_bg = (mag_ex > 65.0) & (r > 130.0) & (b > 130.0)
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
            visited[cy - 1, cx] = True; q.append((cy - 1, cx))
        if cy + 1 < h and not visited[cy + 1, cx] and bg_seed[cy + 1, cx]:
            visited[cy + 1, cx] = True; q.append((cy + 1, cx))
        if cx > 0 and not visited[cy, cx - 1] and bg_seed[cy, cx - 1]:
            visited[cy, cx - 1] = True; q.append((cy, cx - 1))
        if cx + 1 < w and not visited[cy, cx + 1] and bg_seed[cy, cx + 1]:
            visited[cy, cx + 1] = True; q.append((cy, cx + 1))

    fringe = visited.copy()
    for _ in range(3):
        p = fringe
        fringe = p | np.vstack([p[1:, :], p[-1:, :]]) | np.vstack([p[:1, :], p[:-1, :]]) | np.hstack([p[:, 1:], p[:, -1:]]) | np.hstack([p[:, :1], p[:, :-1]])

    t_low, t_high = 18.0, 210.0
    alpha = np.ones((h, w), dtype=np.float32)
    mask_zone = fringe & (mag_ex > t_low)
    alpha[mask_zone] = 1.0 - np.clip((mag_ex[mask_zone] - t_low) / (t_high - t_low), 0.0, 1.0)
    alpha[visited & (mag_ex > 105.0)] = 0.0
    alpha[alpha < 0.03] = 0.0

    edge = mask_zone & (alpha > 0.03) & (alpha < 0.98)
    inv_a = np.where(edge, 1.0 / np.maximum(alpha, 0.16), 1.0)
    r_des = np.where(mask_zone, np.minimum(r, g + 16.0), r)
    b_des = np.where(mask_zone, np.minimum(b, g + 16.0), b)
    r_out = np.where(edge, np.clip(r_des * inv_a, 0.0, 255.0), r_des)
    g_out = np.where(edge, np.clip(g * inv_a, 0.0, 255.0), g)
    b_out = np.where(edge, np.clip(b_des * inv_a, 0.0, 255.0), b_des)

    rgba = np.stack([
        np.clip(np.rint(r_out), 0, 255).astype(np.uint8),
        np.clip(np.rint(g_out), 0, 255).astype(np.uint8),
        np.clip(np.rint(b_out), 0, 255).astype(np.uint8),
        np.clip(np.rint(alpha * 255.0), 0, 255).astype(np.uint8),
    ], axis=-1)
    return Image.fromarray(rgba, mode="RGBA")


def extract_grid_direct(path: str, cols: int, rows: int, names: list[str], out_w: int, out_h: int,
                        key_fn=key_chroma_green, bottom_align: bool = True) -> list[tuple[str, Image.Image]]:
    """Keys full sheet once and crops fixed grid cells (preserves sparkles/droplets cleanly)."""
    sheet = Image.open(path).convert("RGB")
    keyed = key_fn(sheet)
    cw, ch = keyed.width / cols, keyed.height / rows
    res: list[tuple[str, Image.Image]] = []
    idx = 0
    for r in range(rows):
        for c in range(cols):
            if idx >= len(names):
                break
            cell = keyed.crop((int(round(c * cw)), int(round(r * ch)), int(round((c + 1) * cw)), int(round((r + 1) * ch))))
            sx0, sy0, sx1, sy1 = bbox_of_alpha(cell, 24)
            trimmed = cell.crop((sx0, sy0, sx1, sy1))
            pad = 3
            scale = min((out_w - 2 * pad) / max(1, trimmed.width), (out_h - 2 * pad) / max(1, trimmed.height))
            nw = max(1, int(round(trimmed.width * scale)))
            nh = max(1, int(round(trimmed.height * scale)))
            scaled = resize_premultiplied(trimmed, nw, nh)
            canvas = Image.new("RGBA", (out_w, out_h), (0, 0, 0, 0))
            dx = (out_w - nw) // 2
            dy = (out_h - pad - nh) if bottom_align else (out_h - nh) // 2
            canvas.paste(scaled, (dx, dy))
            res.append((names[idx], canvas))
            idx += 1
    return res


def keep_main_component(rgba: Image.Image, alpha_thresh: int = 24) -> Image.Image:
    arr = np.asarray(rgba)
    mask = arr[:, :, 3] >= alpha_thresh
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
    keep = np.zeros((h, w), dtype=bool)
    min_sz = max(30, int(sizes[main_id] * 0.015))
    for k in range(1, len(sizes)):
        if sizes[k] >= min_sz:
            keep |= (comp == k)
    for _ in range(3):
        p = keep
        keep = p | np.vstack([p[1:, :], p[-1:, :]]) | np.vstack([p[:1, :], p[:-1, :]]) | np.hstack([p[:, 1:], p[:, -1:]]) | np.hstack([p[:, :1], p[:, :-1]])
    out = arr.copy()
    out[~keep, 3] = 0
    return Image.fromarray(out, mode="RGBA")


def bbox_of_alpha(rgba: Image.Image, thresh: int = 24) -> tuple[int, int, int, int]:
    a = np.asarray(rgba)[:, :, 3]
    ys, xs = np.where(a >= thresh)
    if len(xs) == 0:
        return (0, 0, rgba.width, rgba.height)
    return (int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1)


def resize_premultiplied(rgba: Image.Image, new_w: int, new_h: int) -> Image.Image:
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


def extract_cell(cell_img: Image.Image, out_w: int, out_h: int, pad: int = 4, bottom_align: bool = True) -> Image.Image:
    keyed = keep_main_component(key_chroma_green(cell_img))
    x0, y0, x1, y1 = bbox_of_alpha(keyed, 28)
    sub = keyed.crop((x0, y0, x1, y1))
    scale = min((out_w - 2 * pad) / max(1, sub.width), (out_h - 2 * pad) / max(1, sub.height))
    nw = max(1, int(round(sub.width * scale)))
    nh = max(1, int(round(sub.height * scale)))
    scaled = resize_premultiplied(sub, nw, nh)
    canvas = Image.new("RGBA", (out_w, out_h), (0, 0, 0, 0))
    dx = (out_w - nw) // 2
    dy = (out_h - pad - nh) if bottom_align else (out_h - nh) // 2
    canvas.paste(scaled, (dx, dy))
    return canvas


def extract_sheet_clusters(path: str, cols: int, rows: int, names: list[str], out_w: int, out_h: int,
                           bottom_align: bool = True) -> list[tuple[str, Image.Image]]:
    """Keys the whole sheet once, finds connected opaque components, and groups them by nearest cell center."""
    sheet = Image.open(path).convert("RGB")
    keyed = key_chroma_green(sheet)
    arr = np.asarray(keyed)
    mask = arr[:, :, 3] >= 28
    h, w = mask.shape
    comp = np.zeros((h, w), dtype=np.int32)
    comps = []  # (cid, size, x0, y0, x1, y1)
    cid = 0
    for y in range(h):
        xs = np.flatnonzero(mask[y] & (comp[y] == 0))
        for x in xs:
            if comp[y, x] != 0:
                continue
            cid += 1
            cnt = 0
            x0 = x1 = x
            y0 = y1 = y
            q = deque([(y, x)])
            comp[y, x] = cid
            while q:
                cy, cx = q.popleft()
                cnt += 1
                if cx < x0: x0 = cx
                if cx > x1: x1 = cx
                if cy < y0: y0 = cy
                if cy > y1: y1 = cy
                for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and comp[ny, nx] == 0:
                        comp[ny, nx] = cid
                        q.append((ny, nx))
            if cnt >= 80:
                comps.append((cid, cnt, x0, y0, x1 + 1, y1 + 1))

    # Pick the largest `cols * rows` primary bodies and merge nearby small parts (e.g. whisker/sparkle)
    comps.sort(key=lambda t: t[1], reverse=True)
    primaries = comps[: cols * rows]
    cell_centers = [((c + 0.5) * w / cols, (r + 0.5) * h / rows) for r in range(rows) for c in range(cols)]

    # Assign each primary component greedily to closest cell center
    assigned: list[tuple[int, int, tuple[int, int, int, int, float, float]]] = []
    used_cells = set()
    # Build all (dist, p_idx, cell_idx) pairs sorted ascending
    pairs = []
    for pi, (cid_p, cnt_p, x0, y0, x1, y1) in enumerate(primaries):
        cx_p = (x0 + x1) * 0.5
        cy_p = (y0 + y1) * 0.5
        for ci, (tx, ty) in enumerate(cell_centers):
            pairs.append(((cx_p - tx) ** 2 + (cy_p - ty) ** 2, pi, ci))
    pairs.sort()
    p_to_c: dict[int, int] = {}
    for _, pi, ci in pairs:
        if pi not in p_to_c and ci not in used_cells:
            p_to_c[pi] = ci
            used_cells.add(ci)

    out_map: dict[int, Image.Image] = {}
    for pi, (cid_p, _, x0, y0, x1, y1) in enumerate(primaries):
        ci = p_to_c[pi]
        # Dilate component mask slightly by 3px inside bounding pad
        px0 = max(0, x0 - 8)
        py0 = max(0, y0 - 8)
        px1 = min(w, x1 + 8)
        py1 = min(h, y1 + 8)
        sub_mask = (comp[py0:py1, px0:px1] == cid_p)
        for _ in range(3):
            p = sub_mask
            sub_mask = p | np.vstack([p[1:, :], p[-1:, :]]) | np.vstack([p[:1, :], p[:-1, :]]) | np.hstack([p[:, 1:], p[:, -1:]]) | np.hstack([p[:, :1], p[:, :-1]])
        sub_arr = arr[py0:py1, px0:px1].copy()
        sub_arr[~sub_mask, 3] = 0
        spr_raw = Image.fromarray(sub_arr, mode="RGBA")
        sx0, sy0, sx1, sy1 = bbox_of_alpha(spr_raw, 24)
        trimmed = spr_raw.crop((sx0, sy0, sx1, sy1))
        pad = 3
        scale = min((out_w - 2 * pad) / max(1, trimmed.width), (out_h - 2 * pad) / max(1, trimmed.height))
        nw = max(1, int(round(trimmed.width * scale)))
        nh = max(1, int(round(trimmed.height * scale)))
        scaled = resize_premultiplied(trimmed, nw, nh)
        canvas = Image.new("RGBA", (out_w, out_h), (0, 0, 0, 0))
        dx = (out_w - nw) // 2
        dy = (out_h - pad - nh) if bottom_align else (out_h - nh) // 2
        canvas.paste(scaled, (dx, dy))
        out_map[ci] = canvas

    return [(names[i], out_map[i]) for i in range(len(names))]


def encode_indexed_rgb565(img: Image.Image) -> tuple[list[int], bytes]:
    """Quantizes opaque pixels (alpha >= 128) to <= 255 RGB565 colors; index 0 is transparent."""
    arr = np.asarray(img)
    h, w, _ = arr.shape
    alpha = arr[:, :, 3]
    opaque_mask = alpha >= 128

    rgb_img = Image.fromarray(arr[:, :, :3], mode="RGB")
    # Reserve index 0 for transparency -> quantize image to 255 colors
    q_img = rgb_img.quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    raw_pal = q_img.getpalette()[: 255 * 3]
    pal565 = [0]  # index 0 = transparent placeholder
    for i in range(255):
        r = raw_pal[i * 3 + 0]
        g = raw_pal[i * 3 + 1]
        b = raw_pal[i * 3 + 2]
        c565 = ((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3)
        pal565.append(c565)

    q_idx = np.asarray(q_img, dtype=np.uint8) + 1  # shift by 1 so 0 is transparent
    out_px = np.where(opaque_mask, q_idx, 0).astype(np.uint8)
    return pal565, out_px.tobytes()


def write_game_c_assets(sprites: list[tuple[str, Image.Image]]) -> int:
    os.makedirs(GAME_SRC_DIR, exist_ok=True)
    h_path = os.path.join(GAME_SRC_DIR, "LolaGameAssets.h")
    c_path = os.path.join(GAME_SRC_DIR, "LolaGameAssets.c")

    with open(h_path, "w", encoding="utf-8") as hf:
        hf.write("#pragma once\n")
        hf.write("#include <stdint.h>\n\n")
        hf.write("// Automatisch erzeugt durch tools/build_lola_game_assets.py.\n")
        hf.write("#ifdef __cplusplus\nextern \"C\" {\n#endif\n\n")
        hf.write("typedef struct {\n")
        hf.write("    uint16_t w;\n")
        hf.write("    uint16_t h;\n")
        hf.write("    const uint16_t* palette; // 256 RGB565-Eintraege; Index 0 = transparent\n")
        hf.write("    const uint8_t*  pixels;  // w * h Indizes\n")
        hf.write("} LolaSprite8;\n\n")
        for name, _ in sprites:
            hf.write(f"extern const LolaSprite8 {name};\n")
        hf.write("\n#ifdef __cplusplus\n}\n#endif\n")

    total_bytes = 0
    with open(c_path, "w", encoding="utf-8") as cf:
        cf.write('#include "LolaGameAssets.h"\n\n')
        for name, img in sprites:
            pal565, px = encode_indexed_rgb565(img)
            total_bytes += 512 + len(px)
            cf.write(f"// {name}: {img.width}x{img.height} ({len(px) + 512} Bytes)\n")
            cf.write(f"static const uint16_t {name}_pal[256] = {{\n")
            for off in range(0, 256, 16):
                cf.write("    " + ",".join(f"0x{v:04X}" for v in pal565[off:off + 16]) + ",\n")
            cf.write("};\n")
            cf.write(f"static const uint8_t {name}_px[{len(px)}] = {{\n")
            for off in range(0, len(px), 24):
                cf.write("    " + ",".join(f"0x{b:02X}" for b in px[off:off + 24]) + ",\n")
            cf.write("};\n")
            cf.write(f"const LolaSprite8 {name} = {{ {img.width}, {img.height}, {name}_pal, {name}_px }};\n\n")

    return total_bytes


def main() -> int:
    os.makedirs(SPRITE_ARCHIVE, exist_ok=True)
    os.makedirs(os.path.dirname(PREVIEW_PATH), exist_ok=True)

    # 1) Also export existing walk/sit/baby_sleep sprites cleanly as PNGs in assets/lola_sprites/
    from build_boot_assets import build_walk_sprites, build_sit_sprites, build_baby_sprite
    if os.path.exists(WALK_RAW):
        walks = build_walk_sprites(WALK_RAW, out_w=168, out_h=126, baseline_y=122)
        for i, im in enumerate(walks):
            im.save(os.path.join(SPRITE_ARCHIVE, f"lola_walk_{i}.png"))
        sits = build_sit_sprites(SIT_RAW, 118, out_w=168, out_h=136, baseline_y=132)
        for i, im in enumerate(sits):
            im.save(os.path.join(SPRITE_ARCHIVE, f"lola_sit_{i}.png"))
    if os.path.exists(BABY_SL_RAW):
        build_baby_sprite(BABY_SL_RAW, 210, 176).save(os.path.join(SPRITE_ARCHIVE, "baby_sleep.png"))

    # 2) Extract newly generated comic game sheets
    game_sprites: list[tuple[str, Image.Image]] = []

    if os.path.exists(ACTIONS_RAW):
        act = extract_sheet_clusters(ACTIONS_RAW, 2, 2, [
            "spr_lola_jump",
            "spr_lola_climb",
            "spr_lola_sleep_basket",
            "spr_lola_snooty",
        ], out_w=116, out_h=96, bottom_align=True)
        game_sprites.extend(act)

    if os.path.exists(BABY_RAW):
        baby = extract_sheet_clusters(BABY_RAW, 2, 1, [
            "spr_baby_chase_0",
            "spr_baby_chase_1",
        ], out_w=116, out_h=96, bottom_align=True)
        game_sprites.extend(baby)

    if os.path.exists(PROPS_RAW):
        props = extract_sheet_clusters(PROPS_RAW, 3, 2, [
            "spr_bowl_salmon",
            "spr_bowl_kibble",
            "spr_saucer_milk",
            "spr_cat_flap",
            "spr_basket_empty",
            "spr_catmat",
        ], out_w=64, out_h=56, bottom_align=True)
        game_sprites.extend(props)

    if os.path.exists(DLC_CHR_RAW):
        chars = extract_grid_direct(DLC_CHR_RAW, 2, 2, [
            "spr_fox_friend",
            "spr_duckling_friend",
            "spr_orange_cat_0",
            "spr_orange_cat_1",
        ], out_w=92, out_h=82, key_fn=key_chroma_green, bottom_align=True)
        game_sprites.extend(chars)

    if os.path.exists(DLC_PRP_RAW):
        dprp = extract_grid_direct(DLC_PRP_RAW, 2, 1, [
            "spr_grass_tuft",
            "spr_towel_station",
        ], out_w=72, out_h=64, key_fn=key_chroma_magenta, bottom_align=True)
        game_sprites.extend(dprp)

    if os.path.exists(XXL_ANM_RAW):
        # Extract each cell with its target comic size
        anm_raw = extract_grid_direct(XXL_ANM_RAW, 2, 2, [
            "spr_mr_snuggles",
            "spr_worm",
            "spr_beetle",
            "spr_hedgehog",
        ], out_w=122, out_h=102, key_fn=key_chroma_green, bottom_align=True)
        sizes_anm = {
            "spr_mr_snuggles": (122, 102),
            "spr_worm":        (58, 48),
            "spr_beetle":      (66, 52),
            "spr_hedgehog":    (74, 56),
        }
        for sname, im in anm_raw:
            tw, th = sizes_anm[sname]
            if (im.width, im.height) != (tw, th):
                x0, y0, x1, y1 = bbox_of_alpha(im, 24)
                sub = im.crop((x0, y0, x1, y1))
                sc = min((tw - 6) / max(1, sub.width), (th - 6) / max(1, sub.height))
                nw, nh = max(1, int(round(sub.width * sc))), max(1, int(round(sub.height * sc)))
                scaled = resize_premultiplied(sub, nw, nh)
                canv = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
                canv.paste(scaled, ((tw - nw) // 2, th - 3 - nh))
                im = canv
            game_sprites.append((sname, im))

    if os.path.exists(XXL_TCH_RAW):
        tch_raw = extract_grid_direct(XXL_TCH_RAW, 2, 2, [
            "spr_vacbot",
            "spr_magpie_0",
            "spr_magpie_1",
        ], out_w=84, out_h=72, key_fn=key_chroma_magenta, bottom_align=True)
        for sname, im in tch_raw:
            if sname == "spr_vacbot":
                x0, y0, x1, y1 = bbox_of_alpha(im, 24)
                sub = im.crop((x0, y0, x1, y1))
                sc = min(76 / max(1, sub.width), 48 / max(1, sub.height))
                nw, nh = max(1, int(round(sub.width * sc))), max(1, int(round(sub.height * sc)))
                scaled = resize_premultiplied(sub, nw, nh)
                canv = Image.new("RGBA", (82, 54), (0, 0, 0, 0))
                canv.paste(scaled, ((82 - nw) // 2, 54 - 3 - nh))
                im = canv
            game_sprites.append((sname, im))

    for name, im in game_sprites:
        clean_name = name.replace("spr_", "") + ".png"
        im.save(os.path.join(SPRITE_ARCHIVE, clean_name))

    total = write_game_c_assets(game_sprites)
    print(f"Archived PNGs -> {SPRITE_ARCHIVE}")
    print(f"Generated C assets -> {len(game_sprites)} sprites, {total/1024:.1f} KB Flash")

    # Preview contact sheet
    sheet = Image.new("RGBA", (960, 660), (19, 32, 58, 255))
    draw = ImageDraw.Draw(sheet)
    x, y = 20, 20
    row_h = 0
    for name, im in game_sprites:
        if x + im.width + 20 > 940:
            x = 20
            y += row_h + 26
            row_h = 0
        draw.rectangle([x - 2, y - 2, x + im.width + 2, y + im.height + 2], outline=(56, 189, 248, 120))
        sheet.paste(im, (x, y), im)
        draw.text((x, y + im.height + 4), name.replace("spr_", ""), fill=(226, 232, 240, 255))
        x += im.width + 26
        row_h = max(row_h, im.height)
    sheet.save(PREVIEW_PATH)
    print(f"Saved preview -> {PREVIEW_PATH}")
    return 0


if __name__ == "__main__":
    sys.path.insert(0, os.path.dirname(__file__))
    raise SystemExit(main())
