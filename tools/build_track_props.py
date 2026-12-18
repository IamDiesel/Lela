"""Builds 18 2D comic billboard PNGs for Track 5 & Track 6 from Nano Banana 3 sheets + clean comic art.

Generates in sd_games_examples/lola_kart/sprites/:
  Outdoor (from track_props_outdoor_sheet):
    prop_tree_round.png, prop_tree_pine.png, prop_bush_flower.png,
    prop_lamp.png, prop_bench.png, prop_flowerbox.png
  Obstacles & vehicles (from track_props_obstacles_sheet):
    prop_mower.png, prop_ball.png, prop_sandball.png, prop_beetle.png,
    prop_ducks.png, prop_car_parked.png, prop_glider.png, prop_reed.png
  Living room (crisp comic vector sprites):
    prop_plant.png, prop_floorlamp.png, prop_bear_basket.png, prop_carafe.png

Also generates scratch/track_props_check.png and supports --upload <ip> (uploads main.lua + prop_*.png).
"""

import argparse
from collections import deque
import http.client
import os
from pathlib import Path
import urllib.parse
import uuid
import numpy as np
from PIL import Image, ImageDraw

REPO_ROOT = Path(__file__).resolve().parents[1]
SPR_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart" / "sprites"
ARTIFACTS_DIR = Path(
    r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad"
)
SCRATCH_DIR = ARTIFACTS_DIR / "scratch"

OUTDOOR_SHEET = ARTIFACTS_DIR / "track_props_outdoor_sheet_1797518228464.jpg"
OBSTACLES_SHEET = ARTIFACTS_DIR / "track_props_obstacles_sheet_1797518231197.jpg"


def chroma_key_extract(cell_img: Image.Image, mode: str) -> Image.Image:
    """BFS border flood-fill + safe inner pocket removal with green-safe threshold for foliage/mower."""
    arr = np.array(cell_img.convert("RGB"), dtype=np.int16)
    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
    h, w = r.shape

    if mode == "green_safe":
        bg_score = g - np.maximum(r, b)
        # Strict pure neon #00FF00 only so comic green mower/leaves stay 100% opaque!
        flood_cand = (bg_score > 135) & (g > 195) & (r < 110) & (b < 110)
        inner_seed = (bg_score > 155) & (g > 210) & (r < 85) & (b < 85)
        fringe_thr = 130
        ramp_lo, ramp_hi = 55.0, 135.0
    else:  # magenta
        bg_score = np.minimum(r, b) - g
        flood_cand = (bg_score > 85) & (r > 110) & (b > 110)
        inner_seed = (bg_score > 105) & (r > 130) & (b > 130)
        fringe_thr = 80
        ramp_lo, ramp_hi = 26.0, 82.0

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

    pure_bg = outer_bg | inner_seed
    iq = deque(zip(*np.where(pure_bg)))
    while iq:
        cy, cx = iq.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not pure_bg[ny, nx]:
                cond = (bg_score[ny, nx] > fringe_thr and g[ny, nx] > 175) if mode == "green_safe" else (bg_score[ny, nx] > fringe_thr and b[ny, nx] > 95)
                if cond:
                    pure_bg[ny, nx] = True
                    iq.append((ny, nx))

    near_bg = pure_bg.copy()
    near_bg[1:, :] |= pure_bg[:-1, :]
    near_bg[:-1, :] |= pure_bg[1:, :]
    near_bg[:, 1:] |= pure_bg[:, :-1]
    near_bg[:, :-1] |= pure_bg[:, 1:]

    soft_alpha = np.clip((ramp_hi - bg_score) / (ramp_hi - ramp_lo) * 255.0, 0, 255)
    alpha = np.where(pure_bg, 0, np.where(near_bg & (bg_score > ramp_lo), soft_alpha, 255)).astype(np.uint8)

    fringe = near_bg & (~pure_bg) & (bg_score > ramp_lo * 0.7)
    if mode == "green_safe":
        cap = np.maximum(r, b) + 12
        r_out, b_out = r, b
        g_out = np.where(fringe, np.minimum(g, cap), g)
    else:
        cap = np.maximum(g, 0) + 6
        r_out = np.where(fringe, np.minimum(r, cap), r)
        b_out = np.where(fringe, np.minimum(b, cap), b)
        g_out = g

    rgba = np.stack([
        np.clip(r_out, 0, 255).astype(np.uint8),
        np.clip(g_out, 0, 255).astype(np.uint8),
        np.clip(b_out, 0, 255).astype(np.uint8),
        alpha,
    ], axis=-1)
    rgba[alpha <= 10] = 0
    im = Image.fromarray(rgba, "RGBA")
    bbox = im.getbbox()
    return im.crop(bbox) if bbox else im


def split_grid(path: Path, rows: int, cols: int, mode: str) -> list[list[Image.Image]]:
    im = Image.open(path).convert("RGB")
    w, h = im.size
    cw = w // cols
    ch = h // rows
    out = []
    for r in range(rows):
        row = []
        for c in range(cols):
            cell = im.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch))
            row.append(chroma_key_extract(cell, mode))
        out.append(row)
    return out


def fit_canvas(cut: Image.Image, cw: int, ch: int, pad: int = 2, align_bottom: bool = True) -> Image.Image:
    max_w = cw - pad * 2
    max_h = ch - pad * 2
    sc = min(max_w / max(1, cut.width), max_h / max(1, cut.height))
    nw = max(1, int(round(cut.width * sc)))
    nh = max(1, int(round(cut.height * sc)))
    res = cut.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    px = (cw - nw) // 2
    py = (ch - pad - nh) if align_bottom else ((ch - nh) // 2)
    canvas.alpha_composite(res, (px, py))
    return canvas


def draw_livingroom_comic_props():
    """Creates 4 crisp outlined comic-style props (plant, floorlamp, bear_basket, carafe)."""
    props = {}

    # 1) prop_plant (80x88) - Lush Monstera in terracotta pot
    im = Image.new("RGBA", (160, 176), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Terracotta pot
    d.polygon([(52, 118), (108, 118), (100, 168), (60, 168)], fill=(196, 102, 56, 255), outline=(24, 24, 32, 255))
    d.rounded_rectangle([46, 108, 114, 124], radius=5, fill=(224, 122, 68, 255), outline=(24, 24, 32, 255), width=4)
    # Stems & comic leaves
    for pts in [((80, 110), (48, 66)), ((80, 110), (112, 64)), ((80, 110), (80, 42))]:
        d.line(pts, fill=(38, 116, 48, 255), width=7)
    leaves = [
        ([20, 44, 78, 96], (56, 168, 72, 255)),
        ([82, 42, 140, 94], (46, 148, 62, 255)),
        ([46, 14, 114, 78], (74, 192, 86, 255)),
    ]
    for box, col in leaves:
        d.ellipse(box, fill=col, outline=(24, 24, 32, 255), width=4)
        cx, cy = (box[0] + box[2]) // 2, (box[1] + box[3]) // 2
        d.line([(cx, box[1] + 8), (cx, box[3] - 8)], fill=(154, 232, 140, 255), width=3)
    props["prop_plant"] = im.resize((80, 88), Image.Resampling.LANCZOS)

    # 2) prop_floorlamp (64x96) - Sleek stand & warm glowing shade
    im = Image.new("RGBA", (128, 192), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([36, 170, 92, 186], fill=(64, 72, 86, 255), outline=(20, 24, 32, 255), width=4)
    d.rectangle([59, 68, 69, 176], fill=(104, 116, 134, 255), outline=(20, 24, 32, 255), width=4)
    d.polygon([(38, 18), (90, 18), (108, 72), (20, 72)], fill=(254, 224, 132, 255), outline=(24, 24, 32, 255))
    d.line([(38, 18), (90, 18), (108, 72), (20, 72), (38, 18)], fill=(24, 24, 32, 255), width=4)
    d.polygon([(46, 24), (82, 24), (92, 66), (36, 66)], fill=(255, 244, 196, 255))
    props["prop_floorlamp"] = im.resize((64, 96), Image.Resampling.LANCZOS)

    # 3) prop_bear_basket (80x72) - Cute woven basket with bear face & toys
    im = Image.new("RGBA", (160, 144), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Colorful toys peeking out
    d.rectangle([38, 28, 68, 66], fill=(239, 68, 68, 255), outline=(24, 24, 32, 255), width=4)
    d.ellipse([66, 20, 102, 58], fill=(56, 189, 248, 255), outline=(24, 24, 32, 255), width=4)
    d.rectangle([94, 32, 126, 68], fill=(250, 204, 21, 255), outline=(24, 24, 32, 255), width=4)
    # Basket body
    d.rounded_rectangle([24, 52, 136, 136], radius=16, fill=(198, 144, 88, 255), outline=(24, 24, 32, 255), width=4)
    # Bear ears + face patch
    d.ellipse([48, 60, 68, 80], fill=(166, 114, 62, 255), outline=(24, 24, 32, 255), width=4)
    d.ellipse([92, 60, 112, 80], fill=(166, 114, 62, 255), outline=(24, 24, 32, 255), width=4)
    d.ellipse([54, 70, 106, 118], fill=(234, 194, 142, 255), outline=(24, 24, 32, 255), width=4)
    d.ellipse([66, 84, 74, 92], fill=(24, 24, 32, 255))
    d.ellipse([86, 84, 94, 92], fill=(24, 24, 32, 255))
    d.ellipse([75, 94, 85, 102], fill=(24, 24, 32, 255))
    props["prop_bear_basket"] = im.resize((80, 72), Image.Resampling.LANCZOS)

    # 4) prop_carafe (64x64) - Blue glass carafe + water tumbler
    im = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(30, 54), (66, 54), (74, 118), (22, 118)], fill=(125, 211, 252, 255), outline=(24, 24, 32, 255))
    d.rectangle([38, 22, 58, 56], fill=(186, 230, 253, 255), outline=(24, 24, 32, 255), width=4)
    d.line([(30, 54), (74, 118), (22, 118), (30, 54)], fill=(24, 24, 32, 255), width=4)
    d.polygon([(80, 78), (108, 78), (104, 118), (84, 118)], fill=(186, 230, 253, 255), outline=(24, 24, 32, 255))
    d.line([(80, 78), (108, 78), (104, 118), (84, 118), (80, 78)], fill=(24, 24, 32, 255), width=4)
    d.rectangle([85, 92, 103, 114], fill=(56, 189, 248, 255))
    props["prop_carafe"] = im.resize((64, 64), Image.Resampling.LANCZOS)

    return props


def build_all():
    SPR_DIR.mkdir(parents=True, exist_ok=True)
    SCRATCH_DIR.mkdir(parents=True, exist_ok=True)

    g_out = split_grid(OUTDOOR_SHEET, 3, 2, "magenta")
    g_obs = split_grid(OBSTACLES_SHEET, 4, 2, "green_safe")

    specs = [
        ("prop_tree_round",  g_out[0][0], 88, 96, True),
        ("prop_tree_pine",   g_out[0][1], 72, 104, True),
        ("prop_bush_flower", g_out[1][0], 80, 64, True),
        ("prop_lamp",        g_out[1][1], 56, 96, True),
        ("prop_bench",       g_out[2][0], 80, 64, True),
        ("prop_flowerbox",   g_out[2][1], 72, 56, True),
        ("prop_mower",       g_obs[0][0], 72, 56, True),
        ("prop_ball",        g_obs[0][1], 56, 56, True),
        ("prop_sandball",    g_obs[1][0], 56, 56, True),
        ("prop_beetle",      g_obs[1][1], 64, 56, True),
        ("prop_ducks",       g_obs[2][0], 96, 60, True),
        ("prop_car_parked",  g_obs[2][1], 92, 68, True),
        ("prop_glider",      g_obs[3][0], 96, 48, False),
        ("prop_reed",        g_obs[3][1], 72, 72, True),
    ]

    saved = {}
    for name, cut, cw, ch, ab in specs:
        im = fit_canvas(cut, cw, ch, pad=2, align_bottom=ab)
        im.save(SPR_DIR / f"{name}.png", "PNG")
        saved[name] = im

    lr_props = draw_livingroom_comic_props()
    for name, im in lr_props.items():
        im.save(SPR_DIR / f"{name}.png", "PNG")
        saved[name] = im

    # Contact sheet preview
    cols = 6
    rows = 3
    cw, ch = 104, 118
    sheet = Image.new("RGBA", (cols * cw + 16, rows * ch + 16), (26, 36, 56, 255))
    sd = ImageDraw.Draw(sheet)
    for idx, (name, im) in enumerate(saved.items()):
        r, c = idx // cols, idx % cols
        ox, oy = 8 + c * cw, 8 + r * ch
        sd.rectangle([ox, oy, ox + cw - 6, oy + ch - 6], fill=(56, 70, 92, 255), outline=(110, 128, 152, 255))
        sheet.alpha_composite(im, (ox + (cw - 6 - im.width) // 2, oy + 96 - im.height))
        sd.text((ox + 4, oy + 98), name.replace("prop_", ""), fill=(248, 250, 252, 255))
    sheet.save(SCRATCH_DIR / "track_props_check.png", "PNG")
    print(f"Generated {len(saved)} comic prop PNGs in {SPR_DIR}")


def upload_to_tab5(ip: str):
    game_dir = REPO_ROOT / "sd_games_examples" / "lola_kart"
    files = [game_dir / "main.lua"]
    files.extend(sorted(SPR_DIR.glob("prop_*.png")))
    print(f"Uploading {len(files)} files to http://{ip}/api/games/upload ...")
    for idx, fpath in enumerate(files, 1):
        rel = fpath.relative_to(game_dir).as_posix()
        payload = fpath.read_bytes()
        boundary = "----LelaPropBoundary" + uuid.uuid4().hex
        ctype = "text/plain" if rel.endswith(".lua") else "image/png"
        head = (
            f"--{boundary}\r\n"
            f'Content-Disposition: form-data; name="file"; filename="{os.path.basename(rel)}"\r\n'
            f"Content-Type: {ctype}\r\n\r\n"
        ).encode("utf-8")
        tail = f"\r\n--{boundary}--\r\n".encode("utf-8")
        body = head + payload + tail

        q = urllib.parse.urlencode({"id": "lola_kart", "path": rel})
        conn = http.client.HTTPConnection(ip, 80, timeout=15)
        conn.request(
            "POST",
            f"/api/games/upload?{q}",
            body=body,
            headers={
                "Content-Type": f"multipart/form-data; boundary={boundary}",
                "Content-Length": str(len(body)),
            },
        )
        resp = conn.getresponse()
        txt = resp.read().decode("utf-8", errors="replace")
        conn.close()
        if resp.status != 200 or '"target":"sd"' not in txt:
            raise RuntimeError(f"Upload failed for {rel}: HTTP {resp.status} {txt}")
        print(f"  [{idx}/{len(files)}] {rel} -> OK")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--upload", help="Tab5 IP address to upload main.lua + prop_*.png via WLAN")
    args = ap.parse_args()
    build_all()
    if args.upload:
        upload_to_tab5(args.upload)


if __name__ == "__main__":
    main()
