import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = r"C:\Users\Lenovo\Documents\PlatformIO\Lela"
BRAIN = r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad"
SPR_DIR = os.path.join(ROOT, "sd_games_examples", "lola_kart", "sprites")
ANDROID_RES = os.path.join(ROOT, "LelaKartAndroid", "app", "src", "main", "res")


def make_rounded_mask(size, radius):
    mask = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle((0, 0, size - 1, size - 1), radius=radius, fill=255)
    return mask


def process_icons():
    src = Image.open(os.path.join(BRAIN, "lola_kart_icon_v2_1797552855066.jpg")).convert("RGBA")
    # 1) Tab5 Launcher icon.png (96x96 rounded)
    ic96 = src.resize((96, 96), Image.Resampling.LANCZOS)
    ic96.putalpha(make_rounded_mask(96, 18))
    ic96.save(os.path.join(ROOT, "sd_games_examples", "lola_kart", "icon.png"), optimize=True)

    # 2) Android mipmaps
    sizes = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, px in sizes.items():
        d = os.path.join(ANDROID_RES, folder)
        os.makedirs(d, exist_ok=True)
        im = src.resize((px, px), Image.Resampling.LANCZOS)
        im.putalpha(make_rounded_mask(px, max(6, int(px * 0.2))))
        im.save(os.path.join(d, "ic_launcher.png"), optimize=True)

    # 3) Android TV Leanback banner (320x180)
    banner = Image.new("RGB", (320, 180), (15, 23, 42))
    arr = np.zeros((180, 320, 3), dtype=np.uint8)
    for y in range(180):
        t = y / 179.0
        arr[y, :, 0] = int(15 + t * 24)
        arr[y, :, 1] = int(30 + t * 38)
        arr[y, :, 2] = int(78 + t * 52)
    banner = Image.fromarray(arr, "RGB")
    draw = ImageDraw.Draw(banner)
    # Racing stripe accent
    draw.polygon([(140, 0), (175, 0), (115, 180), (80, 180)], fill=(245, 158, 11))
    draw.polygon([(180, 0), (194, 0), (134, 180), (120, 180)], fill=(56, 189, 248))

    ic140 = src.resize((136, 136), Image.Resampling.LANCZOS)
    ic140.putalpha(make_rounded_mask(136, 24))
    banner.paste(ic140, (18, 22), ic140)

    try:
        font_big = ImageFont.truetype(r"C:\Windows\Fonts\segoeuib.ttf", 28)
        font_sub = ImageFont.truetype(r"C:\Windows\Fonts\seguisb.ttf", 12)
    except Exception:
        font_big = ImageFont.load_default()
        font_sub = ImageFont.load_default()
    draw.text((170, 52), "LOLA", fill=(250, 204, 21), font=font_big)
    draw.text((170, 84), "KART 3D", fill=(255, 255, 255), font=font_big)
    draw.text((171, 122), "Tab5 · RG353V · Mobile", fill=(186, 200, 218), font=font_sub)

    os.makedirs(os.path.join(ANDROID_RES, "drawable"), exist_ok=True)
    banner.save(os.path.join(ANDROID_RES, "drawable", "ic_banner.png"), optimize=True)
    print("Icons & TV Banner updated cleanly.")


def make_seamless_pano(src_name, out_name, target_w=512, target_h=128):
    im = Image.open(os.path.join(BRAIN, src_name)).convert("RGB")
    # Crop vertically to nice horizon band if needed, keep full width then blend seam
    w, h = im.size
    # Take middle-to-full vertical range preserving sky + horizon + ground frieze
    # For 16:9 image, 4:1 panoramic strip sits nicely with full vertical context squeezed slightly or slight trim
    # Using full height into 512x160 then center-cropping 512x128 keeps good proportions without distortion!
    im_scaled = im.resize((target_w + 32, int(target_h * 1.15)), Image.Resampling.LANCZOS)
    sw, sh = im_scaled.size
    y0 = max(0, (sh - target_h) // 2)
    cropped = im_scaled.crop((0, y0, sw, y0 + target_h))
    arr = np.array(cropped, dtype=np.float32)

    # Crossfade the extra 32px overlap seamlessly into the left edge for 360-degree wrap
    seam = 32
    main = arr[:, :target_w, :].copy()
    tail = arr[:, target_w : target_w + seam, :]
    for x in range(seam):
        alpha = x / float(seam - 1)  # 0 at x=0 (use tail), 1 at x=seam-1 (use main)
        main[:, x, :] = tail[:, x, :] * (1.0 - alpha) + main[:, x, :] * alpha

    out = Image.fromarray(np.clip(main, 0, 255).astype(np.uint8), "RGB")
    out_path = os.path.join(SPR_DIR, out_name)
    out.save(out_path, optimize=True)
    print(f"Saved seamless panorama {out_name} ({target_w}x{target_h})")


def key_magenta_cell(cell_rgb, out_size):
    arr = np.array(cell_rgb.convert("RGB"), dtype=np.int16)
    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]

    # Distance to magenta (255, 0, 255) & magenta dominance measure:
    # Magenta has high R & B and low G -> mag_score = min(R, B) - G
    mag_score = np.minimum(r, b) - g
    bg_mask = (mag_score > 68) & (r > 135) & (b > 135)

    # Flood-fill background from cell border so interior pink/purple (like salmon shimmer) is never erased!
    from collections import deque
    h, w = bg_mask.shape
    vis = np.zeros((h, w), dtype=bool)
    q = deque()
    for x in range(w):
        if bg_mask[0, x]:
            vis[0, x] = True; q.append((0, x))
        if bg_mask[h - 1, x]:
            vis[h - 1, x] = True; q.append((h - 1, x))
    for y in range(h):
        if bg_mask[y, 0] and not vis[y, 0]:
            vis[y, 0] = True; q.append((y, 0))
        if bg_mask[y, w - 1] and not vis[y, w - 1]:
            vis[y, w - 1] = True; q.append((y, w - 1))

    # Also allow soft halo pixels within 1px of background
    while q:
        cy, cx = q.popleft()
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            ny, nx = cy + dy, cx + dx
            if 0 <= ny < h and 0 <= nx < w and not vis[ny, nx] and bg_mask[ny, nx]:
                vis[ny, nx] = True
                q.append((ny, nx))

    # Also erase closed interior pure-magenta holes (e.g. inside cart basket/handle loops)
    pure_hole = (mag_score > 78) & (r > 150) & (b > 150) & (g < 105)
    vis = vis | pure_hole

    alpha = np.where(vis, 0, 255).astype(np.uint8)

    # Soft edge despill on boundary pixels neighboring transparent bg
    padded = np.pad(vis, 1, mode="constant", constant_values=True)
    near_bg = (
        padded[:-2, 1:-1] | padded[2:, 1:-1] | padded[1:-1, :-2] | padded[1:-1, 2:]
        | padded[:-2, :-2] | padded[:-2, 2:] | padded[2:, :-2] | padded[2:, 2:]
    ) & (~vis)
    edge_mag = near_bg & (mag_score > 12)
    alpha = np.where(edge_mag & (mag_score > 38), 72, alpha)
    alpha = np.where(edge_mag & (mag_score > 18) & (mag_score <= 38), 165, alpha)

    # Neutralize purple/pink spill on edge pixels
    spill = edge_mag
    g_clamp = np.clip((r + b) // 2, 0, 255)
    r_out = np.where(spill, np.minimum(r, np.maximum(g, 35) + 25), r)
    b_out = np.where(spill, np.minimum(b, np.maximum(g, 35) + 25), b)
    rgba = np.stack([np.clip(r_out, 0, 255), g, np.clip(b_out, 0, 255), alpha], axis=-1).astype(np.uint8)

    # Tight crop to opaque bbox
    ys, xs = np.where(alpha > 16)
    if len(ys) == 0:
        return Image.new("RGBA", (out_size, out_size), (0, 0, 0, 0))
    y0, y1 = max(0, int(ys.min()) - 2), min(h, int(ys.max()) + 3)
    x0, x1 = max(0, int(xs.min()) - 2), min(w, int(xs.max()) + 3)
    cropped = Image.fromarray(rgba[y0:y1, x0:x1], "RGBA")

    # Fit inside square out_size x out_size preserving aspect ratio, bottom-aligned for 3D props
    cw, ch = cropped.size
    sc = min((out_size - 4) / float(cw), (out_size - 4) / float(ch))
    nw, nh = max(1, int(round(cw * sc))), max(1, int(round(ch * sc)))
    resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (out_size, out_size), (0, 0, 0, 0))
    canvas.paste(resized, ((out_size - nw) // 2, out_size - nh - 1), resized)
    return canvas


def slice_sheet(src_name, cols, rows, names, out_size):
    im = Image.open(os.path.join(BRAIN, src_name)).convert("RGB")
    w, h = im.size
    cw, ch = w / cols, h / rows
    idx = 0
    for r in range(rows):
        for c in range(cols):
            if idx >= len(names):
                break
            x0, y0 = int(round(c * cw)), int(round(r * ch))
            x1, y1 = int(round((c + 1) * cw)), int(round((r + 1) * ch))
            cell = im.crop((x0, y0, x1, y1))
            spr = key_magenta_cell(cell, out_size)
            out_path = os.path.join(SPR_DIR, names[idx])
            spr.save(out_path, optimize=True)
            print(f"Sliced {names[idx]} ({out_size}x{out_size})")
            idx += 1


def build_contact_sheet():
    files = [
        "prop_sm_cart.png", "prop_sm_cleaner.png", "prop_sm_fish.png", "prop_sm_fridge.png",
        "prop_sm_boxes.png", "prop_sm_checkout.png", "prop_sm_cans.png", "prop_sm_cone.png",
        "item_horn.png", "item_shield.png", "emote_star.png", "emote_alert.png", "emote_dizzy.png", "emote_cheer.png",
    ]
    sheet = Image.new("RGBA", (4 * 120, 4 * 120), (30, 41, 59, 255))
    for i, fn in enumerate(files):
        im = Image.open(os.path.join(SPR_DIR, fn)).convert("RGBA").resize((104, 104), Image.Resampling.LANCZOS)
        x = (i % 4) * 120 + 8
        y = (i // 4) * 120 + 8
        sheet.paste(im, (x, y), im)
    qa_path = os.path.join(BRAIN, "qa_new_sprites_contact.png")
    sheet.save(qa_path)
    print(f"Saved contact sheet: {qa_path}")


if __name__ == "__main__":
    process_icons()
    make_seamless_pano("pano_track6_raw_1797552818990.jpg", "pano_track6.png", 512, 128)
    make_seamless_pano("pano_track7_raw_1797552817370.jpg", "pano_track7.png", 512, 128)
    slice_sheet(
        "supermarket_props_sheet_1797552819172.jpg",
        4, 2,
        [
            "prop_sm_cart.png", "prop_sm_cleaner.png", "prop_sm_fish.png", "prop_sm_fridge.png",
            "prop_sm_boxes.png", "prop_sm_checkout.png", "prop_sm_cans.png", "prop_sm_cone.png",
        ],
        112,
    )
    slice_sheet(
        "hud_reaction_icons_sheet_1797552815891.jpg",
        3, 2,
        [
            "item_horn.png", "item_shield.png", "emote_star.png",
            "emote_alert.png", "emote_dizzy.png", "emote_cheer.png",
        ],
        64,
    )
    build_contact_sheet()
