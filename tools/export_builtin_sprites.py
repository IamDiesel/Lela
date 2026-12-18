import os
import re
import numpy as np
from PIL import Image

ROOT = r"C:\Users\Lenovo\Documents\PlatformIO\Lela"
OUT_DIR = os.path.join(ROOT, "sd_games_examples", "_shared_sprites")
os.makedirs(OUT_DIR, exist_ok=True)


def rgb565_to_rgb888(c):
    r = ((c >> 11) & 31) * 255 // 31
    g = ((c >> 5) & 63) * 255 // 63
    b = (c & 31) * 255 // 31
    return (r, g, b)


def export_lola_game_assets():
    path = os.path.join(ROOT, "src", "gui", "game", "LolaGameAssets.c")
    with open(path, "r", encoding="utf-8") as f:
        text = f.read()

    mapping = {
        "spr_lola_jump": "lola_jump",
        "spr_lola_climb": "lola_climb",
        "spr_lola_sleep_basket": "lola_sleep",
        "spr_lola_snooty": "lola_snooty",
        "spr_bowl_salmon": "salmon",
        "spr_bowl_kibble": "kibble",
        "spr_saucer_milk": "milk",
    }

    for sym, out_name in mapping.items():
        m_desc = re.search(
            rf"const\s+LolaSprite8\s+{sym}\s*=\s*\{{\s*(\d+)\s*,\s*(\d+)\s*,\s*(\w+)\s*,\s*(\w+)\s*\}};",
            text,
        )
        if not m_desc:
            print(f"[WARN] Missing desc {sym}")
            continue
        w, h, pal_sym, px_sym = int(m_desc.group(1)), int(m_desc.group(2)), m_desc.group(3), m_desc.group(4)
        m_pal = re.search(rf"{pal_sym}\[\d+\]\s*=\s*\{{(.*?)\}};", text, re.S)
        m_px = re.search(rf"{px_sym}\[\d+\]\s*=\s*\{{(.*?)\}};", text, re.S)
        if not m_pal or not m_px:
            print(f"[WARN] Missing arrays for {sym}")
            continue
        pal = [int(x, 16) for x in re.findall(r"0x[0-9A-Fa-f]+", m_pal.group(1))]
        px = [int(x, 16) for x in re.findall(r"0x[0-9A-Fa-f]+", m_px.group(1))]
        arr = np.zeros((h, w, 4), dtype=np.uint8)
        for y in range(h):
            for x in range(w):
                idx = px[y * w + x]
                if idx != 0:
                    r, g, b = rgb565_to_rgb888(pal[idx])
                    arr[y, x] = (r, g, b, 255)
        out_path = os.path.join(OUT_DIR, out_name + ".png")
        Image.fromarray(arr, "RGBA").save(out_path, optimize=True)
        print(f"Exported {out_name}.png ({w}x{h})")


def export_boot_assets():
    path = os.path.join(ROOT, "src", "gui", "core", "BootAssets.c")
    with open(path, "r", encoding="utf-8") as f:
        text = f.read()

    mapping = {
        "boot_lola_sit_0": "lola_sit",
        "boot_lola_sit_1": "lola_sit_wink",
        "boot_lola_walk_0": "lola_walk_0",
        "boot_lola_walk_1": "lola_walk_1",
        "boot_lola_walk_2": "lola_walk_2",
        "boot_lola_walk_3": "lola_walk_3",
        "boot_lola_walk_4": "lola_walk_4",
        "boot_lola_walk_5": "lola_walk_5",
        "boot_baby_sleep": "baby_sleep",
    }

    for sym, out_name in mapping.items():
        m_desc = re.search(
            rf"const\s+lv_img_dsc_t\s+{sym}\s*=\s*\{{.*?\.header\.w\s*=\s*(\d+),.*?\.header\.h\s*=\s*(\d+),.*?\.data\s*=\s*(\w+),",
            text,
            re.S,
        )
        if not m_desc:
            print(f"[WARN] Missing boot desc {sym}")
            continue
        w, h, map_sym = int(m_desc.group(1)), int(m_desc.group(2)), m_desc.group(3)
        m_map = re.search(rf"{map_sym}\[\]\s*=\s*\{{(.*?)\}};", text, re.S)
        if not m_map:
            print(f"[WARN] Missing boot array {map_sym}")
            continue
        raw = np.fromiter((int(x, 16) for x in re.findall(r"0x[0-9A-Fa-f]+", m_map.group(1))), dtype=np.uint8)
        raw = raw[: w * h * 3].reshape((h, w, 3))
        c565 = raw[:, :, 0].astype(np.uint16) | (raw[:, :, 1].astype(np.uint16) << 8)
        r = (((c565 >> 11) & 31) * 255 // 31).astype(np.uint8)
        g = (((c565 >> 5) & 63) * 255 // 63).astype(np.uint8)
        b = ((c565 & 31) * 255 // 31).astype(np.uint8)
        a = raw[:, :, 2]
        rgba = np.stack([r, g, b, a], axis=-1)
        out_path = os.path.join(OUT_DIR, out_name + ".png")
        Image.fromarray(rgba, "RGBA").save(out_path, optimize=True)
        print(f"Exported {out_name}.png ({w}x{h})")


if __name__ == "__main__":
    export_lola_game_assets()
    export_boot_assets()
