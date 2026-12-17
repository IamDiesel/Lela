#!/usr/bin/env python3
"""
Creates 12 crisp 4x-supersampled comic sprites for Lola-Kart 3D using the existing
Jump & Run comic characters under assets/lola_sprites/ plus custom comic karts,
Herr & Frau Pinguin, and 3D roadside props.
Outputs PNGs -> assets/lola_kart_sprites/ and C assets -> src/gui/game/LolaKartAssets.{h,c}.
"""

from __future__ import annotations
import math
import os
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO_ROOT    = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CHAR_DIR     = os.path.join(REPO_ROOT, "assets", "lola_sprites")
OUT_PNG_DIR  = os.path.join(REPO_ROOT, "assets", "lola_kart_sprites")
GAME_SRC_DIR = os.path.join(REPO_ROOT, "src", "gui", "game")
PREVIEW_PATH = os.path.join(
    os.path.expanduser("~"), ".gemini", "antigravity", "brain",
    "a2a7204a-d105-47ca-9a8c-5f2e53a3edad", "scratch", "lola_kart_sprites_preview.png"
)

INK = (18, 22, 34, 255)


def ssaa(img: Image.Image, target_w: int, target_h: int) -> Image.Image:
    """Premultiplied LANCZOS downsample from 4x canvas to target size without dark fringes."""
    arr = np.asarray(img.convert("RGBA"), dtype=np.float32)
    a = arr[:, :, 3:4] / 255.0
    pm = arr.copy()
    pm[:, :, :3] *= a
    pm_u8 = Image.fromarray(np.clip(np.rint(pm), 0, 255).astype(np.uint8), mode="RGBA")
    scaled = pm_u8.resize((target_w, target_h), Image.Resampling.LANCZOS)
    sarr = np.asarray(scaled, dtype=np.float32)
    sa = sarr[:, :, 3:4] / 255.0
    rgb = np.where(sa > (2.0 / 255.0), sarr[:, :, :3] / np.maximum(sa, 2.0 / 255.0), 0.0)
    out = np.concatenate([
        np.clip(np.rint(rgb), 0, 255).astype(np.uint8),
        np.clip(np.rint(sarr[:, :, 3:4]), 0, 255).astype(np.uint8),
    ], axis=-1)
    return Image.fromarray(out, mode="RGBA")


def trim_and_place(src_path: str, max_w: int, max_h: int) -> Image.Image:
    im = Image.open(src_path).convert("RGBA")
    arr = np.asarray(im)
    ys, xs = np.where(arr[:, :, 3] >= 24)
    if len(xs) > 0:
        im = im.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))
    sc = min(max_w / max(1, im.width), max_h / max(1, im.height))
    nw, nh = max(1, int(round(im.width * sc))), max(1, int(round(im.height * sc)))
    return im.resize((nw, nh), Image.Resampling.LANCZOS)


def draw_kart_base(draw: ImageDraw.ImageDraw, W: int, H: int, body_col, dark_col, stripe_col, bobby: bool = False):
    """Draws rear-view racing kart chassis upper seat back + tires behind driver."""
    # Rear tires (left & right chunky rubber tires with tread lines)
    tire_col = (40, 46, 58, 255)
    tire_hi  = (72, 82, 100, 255)
    for lx in (38, W - 102):
        draw.rounded_rectangle([lx, 182, lx + 64, 286], radius=16, fill=tire_col, outline=INK, width=7)
        draw.rounded_rectangle([lx + 10, 194, lx + 30, 248], radius=8, fill=tire_hi)
        for ty in (206, 232, 258):
            draw.line([(lx + 8, ty), (lx + 56, ty)], fill=(20, 24, 32, 255), width=5)

    # Front peeking tires
    for fx in (60, W - 96):
        draw.rounded_rectangle([fx, 152, fx + 36, 196], radius=10, fill=tire_col, outline=INK, width=6)

    if bobby:
        # Classic red & yellow Bobby-Car body
        draw.rounded_rectangle([84, 156, W - 84, 254], radius=28, fill=body_col, outline=INK, width=7)
        draw.rounded_rectangle([136, 146, W - 136, 200], radius=18, fill=stripe_col, outline=INK, width=6)
    else:
        # Seat back behind character
        draw.rounded_rectangle([126, 132, W - 126, 212], radius=24, fill=(52, 60, 76, 255), outline=INK, width=6)


def draw_kart_foreground(draw: ImageDraw.ImageDraw, W: int, H: int, body_col, dark_col, stripe_col, bobby: bool = False):
    """Draws rear bumper, exhaust pipes & spoiler OVER lower driver edge so driver sits inside."""
    if bobby:
        draw.rounded_rectangle([86, 206, W - 86, 266], radius=24, fill=body_col, outline=INK, width=7)
        draw.rounded_rectangle([146, 220, W - 146, 252], radius=12, fill=stripe_col, outline=INK, width=5)
        draw.ellipse([104, 218, 134, 244], fill=(254, 240, 138, 255), outline=INK, width=5)
        draw.ellipse([W - 134, 218, W - 104, 244], fill=(254, 240, 138, 255), outline=INK, width=5)
        return

    # Main rear engine cowl & bumper
    draw.rounded_rectangle([88, 190, W - 88, 266], radius=22, fill=body_col, outline=INK, width=7)
    draw.rounded_rectangle([94, 230, W - 94, 262], radius=14, fill=dark_col)
    # Racing stripe in center
    draw.rectangle([W // 2 - 22, 192, W // 2 + 22, 262], fill=stripe_col)

    # Tail lights
    for tx in (106, W - 138):
        draw.rounded_rectangle([tx, 206, tx + 32, 224], radius=7, fill=(239, 68, 68, 255), outline=INK, width=4)

    # Twin chrome exhaust pipes
    for ex in (144, W - 170):
        draw.rounded_rectangle([ex, 244, ex + 26, 276], radius=8, fill=(203, 213, 225, 255), outline=INK, width=5)
        draw.ellipse([ex + 4, 258, ex + 22, 272], fill=(30, 41, 59, 255))

    # Rear wing spoiler struts + wing
    for sx in (122, W - 138):
        draw.rectangle([sx, 166, sx + 16, 198], fill=(71, 85, 105, 255), outline=INK, width=4)
    draw.rounded_rectangle([82, 152, W - 82, 178], radius=10, fill=body_col, outline=INK, width=6)
    draw.rounded_rectangle([96, 156, W - 96, 166], radius=4, fill=stripe_col)


def build_char_kart(char_png: str, body_col, dark_col, stripe_col,
                    bobby: bool = False, flip: bool = False,
                    char_scale: tuple[int, int] = (176, 168), char_y: int = 44) -> Image.Image:
    W, H = 368, 312
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)
    draw_kart_base(draw, W, H, body_col, dark_col, stripe_col, bobby=bobby)

    ch = trim_and_place(os.path.join(CHAR_DIR, char_png), *char_scale)
    if flip:
        ch = ch.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    cx = (W - ch.width) // 2
    canvas.paste(ch, (cx, char_y), ch)

    fg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw_kart_foreground(ImageDraw.Draw(fg), W, H, body_col, dark_col, stripe_col, bobby=bobby)
    canvas = Image.alpha_composite(canvas, fg)
    return ssaa(canvas, 92, 78)


def build_dobby_kart() -> Image.Image:
    W, H = 368, 312
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)
    draw_kart_base(draw, W, H, (56, 189, 248, 255), (2, 132, 199, 255), (250, 204, 21, 255))

    # Cute floppy Dobby elf ears poking out left and right
    ear_fill = (241, 194, 155, 255)
    ear_in   = (217, 148, 122, 255)
    draw.polygon([(112, 118), (28, 88), (44, 136), (110, 146)], fill=ear_fill, outline=INK)
    draw.line([(112, 118), (28, 88), (44, 136), (110, 146), (112, 118)], fill=INK, width=6)
    draw.polygon([(102, 124), (48, 102), (58, 128)], fill=ear_in)

    draw.polygon([(W - 112, 118), (W - 28, 88), (W - 44, 136), (W - 110, 146)], fill=ear_fill, outline=INK)
    draw.line([(W - 112, 118), (W - 28, 88), (W - 44, 136), (W - 110, 146), (W - 112, 118)], fill=INK, width=6)
    draw.polygon([(W - 102, 124), (W - 48, 102), (W - 58, 128)], fill=ear_in)

    # Mount actual VacBot comic sprite right on the chassis!
    vb = trim_and_place(os.path.join(CHAR_DIR, "vacbot.png"), 210, 150)
    canvas.paste(vb, ((W - vb.width) // 2, 74), vb)

    fg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw_kart_foreground(ImageDraw.Draw(fg), W, H, (51, 65, 85, 255), (30, 41, 59, 255), (34, 211, 238, 255))
    canvas = Image.alpha_composite(canvas, fg)
    return ssaa(canvas, 92, 78)


def draw_penguin_driver(draw: ImageDraw.ImageDraw, W: int, female: bool):
    cx = W // 2
    # Torso (black coat + crisp white front/shoulder edge)
    draw.ellipse([cx - 64, 96, cx + 64, 210], fill=(28, 34, 48, 255), outline=INK, width=6)
    draw.ellipse([cx - 42, 114, cx + 42, 206], fill=(248, 250, 252, 255), outline=INK, width=4)
    # Flippers gripping wheel
    draw.ellipse([cx - 82, 124, cx - 44, 178], fill=(28, 34, 48, 255), outline=INK, width=5)
    draw.ellipse([cx + 44, 124, cx + 82, 178], fill=(28, 34, 48, 255), outline=INK, width=5)
    # Head
    draw.ellipse([cx - 52, 28, cx + 52, 126], fill=(28, 34, 48, 255), outline=INK, width=6)
    # White cheek patches peeking 3/4 view
    draw.ellipse([cx - 40, 56, cx - 2, 108], fill=(248, 250, 252, 255))
    draw.ellipse([cx + 2, 56, cx + 42, 108], fill=(248, 250, 252, 255))
    # Cute expressive eyes
    for ex in (cx - 20, cx + 18):
        draw.ellipse([ex - 10, 62, ex + 10, 84], fill=(255, 255, 255, 255), outline=INK, width=4)
        draw.ellipse([ex - 4, 67, ex + 6, 79], fill=INK)
        draw.ellipse([ex - 2, 69, ex + 2, 73], fill=(255, 255, 255, 255))
    # Orange beak
    draw.polygon([(cx - 14, 86), (cx + 16, 86), (cx + 2, 104)], fill=(251, 146, 60, 255), outline=INK)
    draw.line([(cx - 14, 86), (cx + 16, 86), (cx + 2, 104), (cx - 14, 86)], fill=INK, width=5)

    if female:
        # Coral-red hair bow + white scarf!
        draw.polygon([(cx - 8, 28), (cx - 42, 10), (cx - 38, 42)], fill=(244, 63, 94, 255), outline=INK)
        draw.line([(cx - 8, 28), (cx - 42, 10), (cx - 38, 42), (cx - 8, 28)], fill=INK, width=5)
        draw.polygon([(cx + 8, 28), (cx + 42, 10), (cx + 38, 42)], fill=(244, 63, 94, 255), outline=INK)
        draw.line([(cx + 8, 28), (cx + 42, 10), (cx + 38, 42), (cx + 8, 28)], fill=INK, width=5)
        draw.ellipse([cx - 12, 18, cx + 12, 40], fill=(251, 113, 133, 255), outline=INK, width=4)
        # Scarf
        draw.rounded_rectangle([cx - 44, 114, cx + 44, 134], radius=10, fill=(253, 224, 71, 255), outline=INK, width=5)
    else:
        # Male penguin: brass aviator goggles on forehead + tiny red bow-tie!
        draw.rounded_rectangle([cx - 48, 36, cx + 48, 56], radius=6, fill=(146, 64, 14, 255), outline=INK, width=4)
        for gx in (cx - 24, cx + 22):
            draw.ellipse([gx - 18, 32, gx + 18, 62], fill=(125, 211, 252, 255), outline=(217, 119, 6, 255), width=6)
            draw.ellipse([gx - 18, 32, gx + 18, 62], outline=INK, width=3)
        # Bow-tie
        draw.polygon([(cx, 124), (cx - 22, 114), (cx - 22, 134)], fill=(239, 68, 68, 255), outline=INK)
        draw.polygon([(cx, 124), (cx + 22, 114), (cx + 22, 134)], fill=(239, 68, 68, 255), outline=INK)


def build_penguin_kart(female: bool) -> Image.Image:
    W, H = 368, 312
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)
    if female:
        bc, dc, sc = (20, 184, 166, 255), (15, 118, 110, 255), (254, 240, 138, 255)
    else:
        bc, dc, sc = (56, 189, 248, 255), (3, 105, 161, 255), (255, 255, 255, 255)
    draw_kart_base(draw, W, H, bc, dc, sc)
    draw_penguin_driver(draw, W, female=female)
    fg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw_kart_foreground(ImageDraw.Draw(fg), W, H, bc, dc, sc)
    canvas = Image.alpha_composite(canvas, fg)
    return ssaa(canvas, 92, 78)


def build_track_tree() -> Image.Image:
    W, H = 312, 368
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Trunk
    d.rounded_rectangle([126, 200, 186, 356], radius=14, fill=(134, 82, 44, 255), outline=INK, width=7)
    d.rectangle([142, 214, 158, 344], fill=(168, 108, 62, 255))
    # Layered leafy puffs
    blobs = [
        (36, 98, 276, 256, (22, 128, 61, 255)),
        (56, 48, 256, 212, (34, 197, 94, 255)),
        (92, 16, 220, 140, (74, 222, 128, 255)),
    ]
    for x0, y0, x1, y1, col in blobs:
        d.ellipse([x0, y0, x1, y1], fill=col, outline=INK, width=7)
    return ssaa(im, 78, 92)


def build_track_tires() -> Image.Image:
    W, H = 272, 256
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Checkered flag pole behind tires
    d.rectangle([196, 18, 208, 214], fill=(203, 213, 225, 255), outline=INK, width=4)
    fw, fh = 84, 56
    fx0, fy0 = 204, 20
    # Wait keep inside W=272
    fx0 = 178
    d.rectangle([170, 18, 182, 214], fill=(203, 213, 225, 255), outline=INK, width=4)
    cw, ch = 22, 16
    for r in range(3):
        for c in range(4):
            col = (248, 250, 252, 255) if ((r + c) % 2 == 0) else (20, 24, 36, 255)
            d.rectangle([fx0 + c * cw, fy0 + r * ch, fx0 + (c + 1) * cw, fy0 + (r + 1) * ch], fill=col)
    d.rectangle([fx0, fy0, fx0 + 4 * cw, fy0 + 3 * ch], outline=INK, width=5)

    # Stacked red & white painted racing tires
    stack = [
        (24, 192, 176, 242, (220, 38, 38, 255)),
        (28, 148, 180, 198, (248, 250, 252, 255)),
        (22, 104, 174, 154, (220, 38, 38, 255)),
    ]
    for x0, y0, x1, y1, col in stack:
        d.rounded_rectangle([x0, y0, x1, y1], radius=22, fill=col, outline=INK, width=6)
        d.ellipse([x0 + 38, y0 + 10, x1 - 38, y0 + 26], fill=(30, 41, 59, 255))
    return ssaa(im, 68, 64)


def build_item_box() -> Image.Image:
    W, H = 216, 216
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # 3D bevel cube (amber gold + bright highlights)
    d.rounded_rectangle([18, 18, 198, 198], radius=28, fill=(245, 158, 11, 255), outline=INK, width=8)
    d.rounded_rectangle([32, 32, 184, 184], radius=18, fill=(251, 191, 36, 255), outline=(254, 243, 199, 255), width=5)
    # Bold white '?' question mark drawn geometrically
    # Hook top + stem + dot
    d.arc([74, 50, 144, 118], start=195, end=45, fill=(255, 255, 255, 255), width=22)
    d.line([(134, 88), (108, 118), (108, 134)], fill=(255, 255, 255, 255), width=22)
    d.ellipse([96, 146, 120, 170], fill=(255, 255, 255, 255))
    return ssaa(im, 54, 54)


def encode_indexed_rgb565(img: Image.Image) -> tuple[list[int], bytes]:
    arr = np.asarray(img)
    alpha = arr[:, :, 3]
    opaque_mask = alpha >= 110

    rgb_img = Image.fromarray(arr[:, :, :3], mode="RGB")
    q_img = rgb_img.quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    raw_pal = q_img.getpalette()[: 255 * 3]
    pal565 = [0]
    for i in range(255):
        r, g, b = raw_pal[i * 3 + 0], raw_pal[i * 3 + 1], raw_pal[i * 3 + 2]
        pal565.append(((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3))
    q_idx = np.asarray(q_img, dtype=np.uint8) + 1
    out_px = np.where(opaque_mask, q_idx, 0).astype(np.uint8)
    return pal565, out_px.tobytes()


def write_c_assets(sprites: list[tuple[str, Image.Image]]) -> int:
    os.makedirs(GAME_SRC_DIR, exist_ok=True)
    h_path = os.path.join(GAME_SRC_DIR, "LolaKartAssets.h")
    c_path = os.path.join(GAME_SRC_DIR, "LolaKartAssets.c")

    with open(h_path, "w", encoding="utf-8") as hf:
        hf.write("#pragma once\n")
        hf.write('#include "LolaGameAssets.h"\n\n')
        hf.write("// Automatisch erzeugt durch tools/build_lola_kart_assets.py.\n")
        hf.write("#ifdef __cplusplus\nextern \"C\" {\n#endif\n\n")
        for name, _ in sprites:
            hf.write(f"extern const LolaSprite8 {name};\n")
        hf.write("\n#ifdef __cplusplus\n}\n#endif\n")

    total_bytes = 0
    with open(c_path, "w", encoding="utf-8") as cf:
        cf.write('#include "LolaKartAssets.h"\n\n')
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
    os.makedirs(OUT_PNG_DIR, exist_ok=True)
    os.makedirs(os.path.dirname(PREVIEW_PATH), exist_ok=True)

    sprites = [
        ("spr_kart_lola",     build_char_kart("lola_sit_0.png",      (56, 189, 248, 255),  (3, 105, 161, 255),  (255, 255, 255, 255), flip=False, char_scale=(170, 166), char_y=40)),
        ("spr_kart_snuggles", build_char_kart("mr_snuggles.png",     (30, 58, 138, 255),   (15, 23, 42, 255),   (203, 213, 225, 255), flip=False, char_scale=(185, 174), char_y=36)),
        ("spr_kart_fox",      build_char_kart("fox_friend.png",      (220, 38, 38, 255),   (153, 27, 27, 255),  (255, 255, 255, 255), flip=False, char_scale=(176, 170), char_y=38)),
        ("spr_kart_duck",     build_char_kart("duckling_friend.png", (245, 158, 11, 255),  (180, 83, 9, 255),   (254, 240, 138, 255), flip=False, char_scale=(168, 162), char_y=44)),
        ("spr_kart_orange",   build_char_kart("orange_cat_0.png",    (126, 34, 206, 255),  (88, 28, 135, 255),  (251, 146, 60, 255),  flip=False, char_scale=(176, 166), char_y=42)),
        ("spr_kart_baby",     build_char_kart("baby_chase_0.png",    (239, 68, 68, 255),   (185, 28, 28, 255),  (250, 204, 21, 255),  bobby=True, char_scale=(176, 168), char_y=44)),
        ("spr_kart_dobby",    build_dobby_kart()),
        ("spr_kart_peng_m",   build_penguin_kart(female=False)),
        ("spr_kart_peng_f",   build_penguin_kart(female=True)),
        ("spr_kart_tree",     build_track_tree()),
        ("spr_kart_tires",    build_track_tires()),
        ("spr_kart_itembox",  build_item_box()),
    ]

    for name, im in sprites:
        im.save(os.path.join(OUT_PNG_DIR, name.replace("spr_", "") + ".png"))

    total = write_c_assets(sprites)
    print(f"Archived PNGs -> {OUT_PNG_DIR}")
    print(f"Generated C assets -> {len(sprites)} sprites, {total/1024:.1f} KB Flash")

    sheet = Image.new("RGBA", (820, 380), (19, 32, 58, 255))
    draw = ImageDraw.Draw(sheet)
    x, y, row_h = 20, 20, 0
    for name, im in sprites:
        if x + im.width + 20 > 800:
            x = 20
            y += row_h + 26
            row_h = 0
        draw.rectangle([x - 2, y - 2, x + im.width + 2, y + im.height + 2], outline=(56, 189, 248, 120))
        sheet.paste(im, (x, y), im)
        draw.text((x, y + im.height + 4), name.replace("spr_kart_", ""), fill=(226, 232, 240, 255))
        x += im.width + 24
        row_h = max(row_h, im.height)
    sheet.save(PREVIEW_PATH)
    print(f"Saved preview -> {PREVIEW_PATH}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
