"""Processes Nano Banana 3 panoramas and 2x2 chroma-keyed prop sheets for Lola-Kart 3D."""

from collections import deque
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

REPO_ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart"
SPR_DIR = OUT_DIR / "sprites"

ARTIFACTS_DIR = Path(
    r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad"
)
TRACK1_SRC = ARTIFACTS_DIR / "pfoten_ring_horizon_v3_1797437225371.jpg"
TRACK2_SRC = ARTIFACTS_DIR / "garten_rallye_horizon_1797437144364.jpg"
TRACK3_SRC = ARTIFACTS_DIR / "wohnzimmer_drift_red_sofa_horizon_1797444294446.png"
TRACK4_SRC = ARTIFACTS_DIR / "mondschein_daecher_horizon_v2_1797443286496.jpg"
TRACK5_SRC = ARTIFACTS_DIR / "living_room_horizon_panorama_final_1797449683904.jpg"
PROPS2_SRC = ARTIFACTS_DIR / "garden_props_spritesheet_1797437138924.jpg"
PROPS3_SRC = ARTIFACTS_DIR / "livingroom_props_sheet_1797443241367.jpg"
PROPS3B_SRC = ARTIFACTS_DIR / "livingroom_vinyl_sofa_sheet_1797443974677.jpg"
PROPS4_SRC = ARTIFACTS_DIR / "moonlight_props_sheet_1797443239508.jpg"
PROPS5_SRC = ARTIFACTS_DIR / "props_speaker_table_sheet_1797449595390.jpg"
PODIUM1_SRC = ARTIFACTS_DIR / "podium_chars_sheet1_1797445887982.jpg"
PODIUM2_SRC = ARTIFACTS_DIR / "podium_chars_sheet2_1797445890207.jpg"
PODIUM3_SRC = ARTIFACTS_DIR / "podium_char_peng_f_1797445885302.jpg"
PODIUM_LOLA_SRC = ARTIFACTS_DIR / "podium_char_lola_real_1797446535171.jpg"
PODIUM_DUCK_SRC = ARTIFACTS_DIR / "podium_char_duck_crown_1797446541298.jpg"
PODIUM_DOBBY_SRC = ARTIFACTS_DIR / "podium_char_dobby_vac_1797447720605.jpg"
PREVIEW_PATH = ARTIFACTS_DIR / "scratch" / "lola_kart_v4_preview.png"
PREVIEW_V5_PATH = ARTIFACTS_DIR / "scratch" / "lola_kart_v5_preview.png"
PREVIEW_V5B_PATH = ARTIFACTS_DIR / "scratch" / "lola_kart_v5b_preview.png"
PREVIEW_PODIUM_PATH = ARTIFACTS_DIR / "scratch" / "lola_kart_v5_podium_chars_preview.png"


def make_seamless_panorama(
    src_path: Path, out_path: Path, w=512, h=120, crop_top_frac=0.0, crop_bottom_frac=0.0, seam=36
):
    im = Image.open(src_path).convert("RGB")
    if crop_top_frac > 0.0 or crop_bottom_frac > 0.0:
        y0 = int(round(im.height * crop_top_frac))
        y1 = int(round(im.height * (1.0 - crop_bottom_frac)))
        im = im.crop((0, y0, im.width, max(y0 + 16, y1)))
    # Resize to (w + seam, h) and overlap-blend [w..w+seam) over [0..seam) for smooth periodic wrap
    im = im.resize((w + seam, h), Image.Resampling.LANCZOS)
    arr = np.array(im, dtype=np.float32)

    out = arr[:, :w, :].copy()
    for i in range(seam):
        t = (i + 0.5) / seam  # 0 at left wrap edge -> 1 at interior seam end
        out[:, i, :] = t * arr[:, i, :] + (1.0 - t) * arr[:, w + i, :]

    res = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGB")
    res.save(out_path, "PNG")
    return res


def chroma_key_magenta(quad_img: Image.Image, target_w: int, target_h: int) -> Image.Image:
    arr = np.array(quad_img.convert("RGB"), dtype=np.int16)
    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]

    # Magenta strength: how much BOTH R and B exceed G
    mag = np.minimum(r, b) - g
    # Pure magenta bg: mag > 75 -> alpha 0; clean interior: mag <= 20 -> alpha 255
    alpha = np.clip((75.0 - mag) / (75.0 - 20.0) * 255.0, 0, 255).astype(np.uint8)

    # Despill edges where magenta exceeds green without touching warm reds/oranges (where b is low)
    fringe = mag > 16
    cap = np.maximum(g, 0) + 12
    r_out = np.where(fringe, np.minimum(r, cap), r)
    b_out = np.where(fringe, np.minimum(b, cap), b)

    rgba = np.stack([r_out, g, b_out, alpha], axis=-1).astype(np.uint8)
    cut = Image.fromarray(rgba, "RGBA")

    # Tight non-transparent bounding box with 2px safety pad
    bbox = cut.getbbox()
    if bbox:
        pad = 6
        x0 = max(0, bbox[0] - pad)
        y0 = max(0, bbox[1] - pad)
        x1 = min(cut.width, bbox[2] + pad)
        y1 = min(cut.height, bbox[3] + pad)
        cut = cut.crop((x0, y0, x1, y1))

    # Fit proportionally inside (target_w, target_h) bottom-centered!
    scale = min((target_w - 4) / max(1, cut.width), (target_h - 4) / max(1, cut.height))
    nw = max(1, int(round(cut.width * scale)))
    nh = max(1, int(round(cut.height * scale)))
    resized = cut.resize((nw, nh), Image.Resampling.LANCZOS)

    canvas = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    canvas.alpha_composite(resized, ((target_w - nw) // 2, target_h - nh - 1))
    return canvas


def chroma_key_flood(quad_img: Image.Image, mode: str, target_w: int, target_h: int, inner_thresh: int = 75, despill_interior: bool = False) -> Image.Image:
    """Border BFS flood-fill + high-purity inner-hole chroma-key with soft edge despill."""
    arr = np.array(quad_img.convert("RGB"), dtype=np.int16)
    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
    h, w = r.shape

    if mode == "green":
        bg_score = g - np.maximum(r, b)
    else:
        bg_score = np.minimum(r, b) - g

    # Outer connected background (catches gentle compression/fringe near edges)
    flood_cand = bg_score > 34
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

    # Also clear enclosed pure chroma pockets (trophy handles, ladder gaps, rope loops)
    pure_bg = outer_bg | (bg_score > inner_thresh)

    # Dilate pure_bg by 1px to soften only boundary pixels
    near_bg = pure_bg.copy()
    near_bg[1:, :] |= pure_bg[:-1, :]
    near_bg[:-1, :] |= pure_bg[1:, :]
    near_bg[:, 1:] |= pure_bg[:, :-1]
    near_bg[:, :-1] |= pure_bg[:, 1:]

    soft_alpha = np.clip((68.0 - bg_score) / (68.0 - 16.0) * 255.0, 0, 255)
    alpha = np.where(pure_bg, 0, np.where(near_bg & (bg_score > 16), soft_alpha, 255)).astype(np.uint8)

    fringe = (near_bg | despill_interior) & (~pure_bg) & (bg_score > 12)
    if mode == "green":
        cap = np.maximum(r, b) + 10
        r_out, b_out = r, b
        g_out = np.where(fringe, np.minimum(g, cap), g)
    else:
        cap = np.maximum(g, 0) + 12
        r_out = np.where(fringe, np.minimum(r, cap), r)
        g_out = g
        b_out = np.where(fringe, np.minimum(b, cap), b)

    rgba = np.stack([r_out, g_out, b_out, alpha], axis=-1).astype(np.uint8)
    cut = Image.fromarray(rgba, "RGBA")

    bbox = cut.getbbox()
    if bbox:
        pad = 6
        x0 = max(0, bbox[0] - pad)
        y0 = max(0, bbox[1] - pad)
        x1 = min(cut.width, bbox[2] + pad)
        y1 = min(cut.height, bbox[3] + pad)
        cut = cut.crop((x0, y0, x1, y1))

    scale = min((target_w - 4) / max(1, cut.width), (target_h - 4) / max(1, cut.height))
    nw = max(1, int(round(cut.width * scale)))
    nh = max(1, int(round(cut.height * scale)))
    resized = cut.resize((nw, nh), Image.Resampling.LANCZOS)

    canvas = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    canvas.alpha_composite(resized, ((target_w - nw) // 2, target_h - nh - 1))
    return canvas


def split_2x2_props(sheet_path: Path, mode: str, specs):
    sheet = Image.open(sheet_path).convert("RGB")
    mw, mh = sheet.width // 2, sheet.height // 2
    m = int(min(mw, mh) * 0.025)
    crops = [
        sheet.crop((0, 0, mw - m, mh - m)),
        sheet.crop((mw + m, 0, sheet.width, mh - m)),
        sheet.crop((0, mh + m, mw - m, sheet.height)),
        sheet.crop((mw + m, mh + m, sheet.width, sheet.height)),
    ]
    out = []
    for (fname, (tw, th)), qim in zip(specs, crops):
        im = chroma_key_flood(qim, mode, tw, th)
        im.save(SPR_DIR / fname, "PNG")
        out.append((fname, im))
    return out


def split_1x2_props(sheet_path: Path, mode: str, specs, inner_thresh: int = 75, despill_interior: bool = False):
    sheet = Image.open(sheet_path).convert("RGB")
    mw = sheet.width // 2
    m = int(mw * 0.025)
    crops = [
        sheet.crop((0, 0, mw - m, sheet.height)),
        sheet.crop((mw + m, 0, sheet.width, sheet.height)),
    ]
    out = []
    for (fname, (tw, th)), qim in zip(specs, crops):
        im = chroma_key_flood(qim, mode, tw, th, inner_thresh=inner_thresh, despill_interior=despill_interior)
        im.save(SPR_DIR / fname, "PNG")
        out.append((fname, im))
    return out


def main():
    SPR_DIR.mkdir(parents=True, exist_ok=True)
    bg1 = make_seamless_panorama(TRACK1_SRC, SPR_DIR / "bg_track1.png", w=512, h=120, crop_bottom_frac=0.18)
    bg2 = make_seamless_panorama(TRACK2_SRC, SPR_DIR / "bg_track2.png", w=512, h=120, crop_bottom_frac=0.05)
    bg3 = make_seamless_panorama(
        TRACK3_SRC, SPR_DIR / "bg_track3.png", w=512, h=120, crop_top_frac=0.0, crop_bottom_frac=0.015, seam=36
    )
    bg4 = make_seamless_panorama(
        TRACK4_SRC, SPR_DIR / "bg_track4.png", w=512, h=120, crop_top_frac=0.0, crop_bottom_frac=0.03, seam=48
    )
    bg5 = make_seamless_panorama(
        TRACK5_SRC, SPR_DIR / "bg_track5.png", w=512, h=120, crop_top_frac=0.06, crop_bottom_frac=0.22, seam=40
    )

    sheet = Image.open(PROPS2_SRC).convert("RGB")
    mw, mh = sheet.width // 2, sheet.height // 2
    m = int(min(mw, mh) * 0.02)
    quads = [
        ("gnome.png",        sheet.crop((0, 0, mw - m, mh - m)),           (64, 82)),
        ("sunflower.png",    sheet.crop((mw + m, 0, sheet.width, mh - m)), (64, 86)),
        ("watering_can.png", sheet.crop((0, mh + m, mw - m, sheet.height)),(68, 64)),
        ("birdhouse.png",    sheet.crop((mw + m, mh + m, sheet.width, sheet.height)), (64, 82)),
    ]

    props2_out = []
    for fname, qim, (tw, th) in quads:
        out_im = chroma_key_magenta(qim, tw, th)
        out_im.save(SPR_DIR / fname, "PNG")
        props2_out.append((fname, out_im))

    props3_out = split_2x2_props(
        PROPS3_SRC,
        "green",
        [
            ("cat_tree.png", (64, 88)),
            ("cat_basket.png", (68, 64)),
            ("toy_blocks.png", (64, 80)),
            ("robo_vac.png", (64, 46)),
        ],
    )
    props3b_out = split_1x2_props(
        PROPS3B_SRC,
        "green",
        [
            ("record_player.png", (68, 74)),
            ("red_sofa.png", (86, 62)),
        ],
    )
    props4_out = split_2x2_props(
        PROPS4_SRC,
        "magenta",
        [
            ("cat_lantern.png", (60, 88)),
            ("sleepy_owl.png", (64, 84)),
            ("star_lamp.png", (64, 84)),
            ("trophy_gold.png", (72, 84)),
        ],
    )
    p5_sheet = Image.open(PROPS5_SRC).convert("RGB")
    p5_mw = p5_sheet.width // 2
    p5_m = int(p5_mw * 0.025)
    chroma_key_flood(p5_sheet.crop((0, 0, p5_mw - p5_m, p5_sheet.height)), "green", 76, 104, inner_thresh=185, despill_interior=False).save(SPR_DIR / "speaker_tower.png", "PNG")
    chroma_key_flood(p5_sheet.crop((p5_mw + p5_m, 0, p5_sheet.width, p5_sheet.height)), "green", 104, 84, inner_thresh=140, despill_interior=True).save(SPR_DIR / "dining_table.png", "PNG")

    # Preview for v4 (Tracks 1-2)
    prev = Image.new("RGBA", (660, 420), (38, 172, 72, 255))
    d = ImageDraw.Draw(prev)
    tile1 = Image.new("RGBA", (640, 120))
    tile1.paste(bg1.crop((128, 0, 512, 120)), (0, 0))
    tile1.paste(bg1.crop((0, 0, 256, 120)), (384, 0))
    prev.paste(tile1, (10, 10))
    d.text((16, 14), "Track 1 Panorama (512px Wrap Across Seam)", fill=(15, 23, 42, 255))

    tile2 = Image.new("RGBA", (640, 120))
    tile2.paste(bg2.crop((128, 0, 512, 120)), (0, 0))
    tile2.paste(bg2.crop((0, 0, 256, 120)), (384, 0))
    prev.paste(tile2, (10, 142))
    d.text((16, 146), "Track 2 Garten Panorama (512px Wrap Across Seam)", fill=(15, 23, 42, 255))

    for i, (fname, im) in enumerate(props2_out):
        px = 20 + i * 160
        d.rounded_rectangle([px, 276, px + 144, 404], radius=12, fill=(44, 182, 76, 255), outline=(255, 255, 255, 180), width=2)
        prev.alpha_composite(im, (px + (144 - im.width) // 2, 286 + (96 - im.height) // 2))
        d.text((px + 12, 384), fname, fill=(255, 255, 255, 255))

    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    prev.save(PREVIEW_PATH, "PNG")

    # Preview for v5 (Tracks 3-4 panoramas wrapped + 8 new props)
    p5 = Image.new("RGBA", (660, 550), (24, 30, 58, 255))
    d5 = ImageDraw.Draw(p5)
    for idx_bg, (bg_im, lbl, y0) in enumerate(
        [(bg3, "Track 3 Wohnzimmer Panorama (512px Wrap)", 10), (bg4, "Track 4 Mondschein Panorama (512px Wrap)", 142)]
    ):
        tl = Image.new("RGBA", (640, 120))
        tl.paste(bg_im.crop((128, 0, 512, 120)), (0, 0))
        tl.paste(bg_im.crop((0, 0, 256, 120)), (384, 0))
        p5.paste(tl, (10, y0))
        d5.text((16, y0 + 4), lbl, fill=(255, 255, 255, 255) if idx_bg == 1 else (15, 23, 42, 255))

    for row_idx, (row_props, bg_col) in enumerate(
        [(props3_out, (190, 235, 210, 255)), (props4_out, (35, 42, 84, 255))]
    ):
        ry = 278 + row_idx * 134
        for i, (fname, im) in enumerate(row_props):
            px = 20 + i * 160
            d5.rounded_rectangle([px, ry, px + 144, ry + 122], radius=12, fill=bg_col, outline=(255, 255, 255, 190), width=2)
            p5.alpha_composite(im, (px + (144 - im.width) // 2, ry + 8 + (90 - im.height) // 2))
            d5.text((px + 10, ry + 104), fname, fill=(15, 23, 42, 255) if row_idx == 0 else (255, 255, 255, 255))

    p5.save(PREVIEW_V5_PATH, "PNG")

    # Preview v5b: updated Track 3 panorama + record_player & red_sofa
    p5b = Image.new("RGBA", (660, 290), (24, 30, 58, 255))
    d5b = ImageDraw.Draw(p5b)
    tl3 = Image.new("RGBA", (640, 120))
    tl3.paste(bg3.crop((128, 0, 512, 120)), (0, 0))
    tl3.paste(bg3.crop((0, 0, 256, 120)), (384, 0))
    p5b.paste(tl3, (10, 10))
    d5b.text((16, 14), "Track 3 Red Sofa & Plattenspieler Panorama (512px Wrap)", fill=(15, 23, 42, 255))
    for i, (fname, im) in enumerate(props3b_out):
        px = 120 + i * 240
        d5b.rounded_rectangle([px, 146, px + 180, 276], radius=12, fill=(176, 226, 204, 255), outline=(255, 255, 255, 190), width=2)
        p5b.alpha_composite(im, (px + (180 - im.width) // 2, 154 + (96 - im.height) // 2))
        d5b.text((px + 28, 254), fname, fill=(15, 23, 42, 255))
    p5b.save(PREVIEW_V5B_PATH, "PNG")

    # All 9 Front-View Podium Character Sprites (72x80)
    pod1 = split_2x2_props(
        PODIUM1_SRC,
        "magenta",
        [
            ("podium_lola.png", (72, 80)),
            ("podium_snuggles.png", (72, 80)),
            ("podium_fox.png", (72, 80)),
            ("podium_duck.png", (72, 80)),
        ],
    )
    pod2 = split_2x2_props(
        PODIUM2_SRC,
        "green",
        [
            ("podium_orange.png", (72, 80)),
            ("podium_baby.png", (72, 80)),
            ("podium_dobby.png", (72, 80)),
            ("podium_peng_m.png", (72, 80)),
        ],
    )
    pf_im = chroma_key_flood(Image.open(PODIUM3_SRC).convert("RGB"), "green", 72, 80)
    pf_im.save(SPR_DIR / "podium_peng_f.png", "PNG")

    # Override Lola, Entenkueken & Dobby (Robostaubsauger mit Glubschaugen & Elfenohren)
    lola_real_im = chroma_key_flood(Image.open(PODIUM_LOLA_SRC).convert("RGB"), "magenta", 72, 80)
    lola_real_im.save(SPR_DIR / "podium_lola.png", "PNG")
    duck_crown_im = chroma_key_flood(Image.open(PODIUM_DUCK_SRC).convert("RGB"), "green", 72, 80)
    duck_crown_im.save(SPR_DIR / "podium_duck.png", "PNG")
    dobby_vac_im = chroma_key_flood(Image.open(PODIUM_DOBBY_SRC).convert("RGB"), "green", 76, 76)
    dobby_vac_im.save(SPR_DIR / "podium_dobby.png", "PNG")

    pod1[0] = ("podium_lola.png", lola_real_im)
    pod1[3] = ("podium_duck.png", duck_crown_im)
    pod2[2] = ("podium_dobby.png", dobby_vac_im)
    all_pod = pod1 + pod2 + [("podium_peng_f.png", pf_im)]

    ppod = Image.new("RGBA", (540, 390), (24, 24, 62, 255))
    dpod = ImageDraw.Draw(ppod)
    for idx, (fname, im) in enumerate(all_pod):
        r_i, c_i = divmod(idx, 3)
        px = 18 + c_i * 172
        py = 16 + r_i * 124
        dpod.rounded_rectangle([px, py, px + 160, py + 112], radius=12, fill=(44, 38, 92, 255), outline=(250, 204, 21, 190), width=2)
        ppod.alpha_composite(im, (px + (160 - im.width) // 2, py + 8 + (82 - im.height) // 2))
        dpod.text((px + 14, py + 93), fname.replace(".png", ""), fill=(255, 255, 255, 255))
    ppod.save(PREVIEW_PODIUM_PATH, "PNG")
    print(f"Processed all 9 podium front sprites -> {PREVIEW_PODIUM_PATH}")


if __name__ == "__main__":
    main()
