"""Pre-converts prop_*.png and pano_*.png sprites into fast .r565 raw RGB565+alpha caches.

Matches GameMedia_DecodeRaw565 in src/gui/game/GameMediaDecode.h byte-for-byte.
"""

from __future__ import annotations

import glob
import os
import struct
import sys

from PIL import Image


def convert_png_to_r565(png_path: str, max_w: int = 512, max_h: int = 512) -> tuple[bool, str]:
    dst_path = png_path[:-4] + ".r565"
    if os.path.exists(dst_path) and os.path.getmtime(dst_path) >= os.path.getmtime(png_path):
        return False, dst_path

    with Image.open(png_path) as im:
        im = im.convert("RGBA")
        w, h = im.size
        if w <= 0 or h <= 0 or w > max_w or h > max_h:
            raise ValueError(f"{png_path}: size {w}x{h} exceeds {max_w}x{max_h}")
        raw = im.tobytes()

    row_x0 = [w] * h
    row_x1 = [0] * h
    crop_y0 = h
    crop_y1 = 0
    rgb565 = bytearray(w * h * 2)
    alpha = bytearray(w * h)

    for y in range(h):
        min_x = w
        max_x = 0
        row_off = y * w
        for x in range(w):
            i = row_off + x
            off4 = i * 4
            r = raw[off4]
            g = raw[off4 + 1]
            b = raw[off4 + 2]
            a = raw[off4 + 3]
            c = ((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3)
            struct.pack_into("<H", rgb565, i * 2, c)
            alpha[i] = a
            if a > 16:
                if x < min_x:
                    min_x = x
                max_x = x + 1
        if min_x < max_x:
            row_x0[y] = min_x
            row_x1[y] = max_x
            if y < crop_y0:
                crop_y0 = y
            crop_y1 = y + 1

    header = struct.pack("<4sHHHH", b"R565", w, h, crop_y0, crop_y1)
    spans = struct.pack(f"<{h}H", *row_x0) + struct.pack(f"<{h}H", *row_x1)
    payload = header + spans + rgb565 + alpha

    with open(dst_path, "wb") as f:
        f.write(payload)
    return True, dst_path


def main() -> int:
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    spr_dir = os.path.join(root, "sd_games_examples", "lola_kart", "sprites")
    patterns = [
        os.path.join(spr_dir, "prop_*.png"),
        os.path.join(spr_dir, "pano_*.png"),
        os.path.join(spr_dir, "podium_*.png"),
        os.path.join(spr_dir, "preview_*.png"),
    ]
    files = sorted({p for pat in patterns for p in glob.glob(pat)})
    converted = 0
    total_bytes = 0
    for p in files:
        did, dst = convert_png_to_r565(p)
        if did:
            converted += 1
        total_bytes += os.path.getsize(dst)
    print(f"gen_raw_sprites: {len(files)} sprites checked, {converted} generated ({total_bytes // 1024} KB total)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
