"""Slices and packages ALL sprite assets for the two new child racers:
  Driver 10: Girl (5th-grader, curly light-brown ponytail, golden glasses, teal/lavender hoodie)
             Skin: Kung-Fu Master (white/gold Gi, black belt, red-gold headband)
  Driver 11: Boy  (straw-blond, blue/white #7 Bambini soccer kit)
             Skin: Gamer Champion (cyan-gold headset, pixel controller shirt, brick pin)

Outputs in sd_games_examples/lola_kart/sprites/:
  - 14 driver PNGs for girl  (7 std + 7 skin, 112x96 RGBA binary alpha)
  - 14 driver PNGs for boy   (7 std + 7 skin, 112x96 RGBA binary alpha)
  - 10 ceremony/podium PNGs:
      podium_girl.png (72x80), podium_girl_{win_a,win_b,clap_a,clap_b}.png (84x92)
      podium_boy.png  (72x80), podium_boy_{win_a,win_b,clap_a,clap_b}.png  (84x92)

Also writes visual QA sheet to scratch/audit_kids_sprites.png.
"""

from collections import deque
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SPR_DIR = ROOT / "sd_games_examples" / "lola_kart" / "sprites"
ART_DIR = Path(r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad")
SCRATCH_DIR = ART_DIR / "scratch"

ANGLES = [
    ("rear",       "",            0, 0),
    ("soft",       "_soft",       0, 1),
    ("turn",       "_turn",       0, 2),
    ("drift",      "_drift",      0, 3),
    ("side",       "_side",       1, 0),
    ("front_turn", "_front_turn", 1, 1),
    ("front",      "_front",      1, 2),
]

SHEETS = {
    "girl_std":  ART_DIR / "chibi_girl_racer_turnaround_sheet_v3_1797903169386.jpg",
    "girl_skin": ART_DIR / "girl_kungfu_turnaround_2x4_v3_1797903162627.jpg",
    "boy_std":   ART_DIR / "boy_kart_driver_turnaround_sheet_1797903193277.jpg",
    "boy_skin":  ART_DIR / "boy_gamer_champion_turnaround_sheet_v3_1797903132799.jpg",
}

CEREMONY_SHEETS = {
    "girl": ART_DIR / "chibi_girl_podium_spritesheet_1797903083480.jpg",
    "boy":  ART_DIR / "boy_podium_ceremony_spritesheet_1797903095561.jpg",
}

PODIUM_PREVIEWS = {
    "girl": ART_DIR / "chibi_girl_racer_preview_v2_1797902711816.jpg",
    "boy":  ART_DIR / "boy_soccer_preview_sprite_1797902689694.jpg",
}

CANVAS_W, CANVAS_H = 112, 96


def _dilate(mask: np.ndarray, iters: int = 1) -> np.ndarray:
    m = mask.copy()
    for _ in range(iters):
        p = np.pad(m, 1, mode="constant", constant_values=False)
        m = (
            p[:-2, :-2] | p[:-2, 1:-1] | p[:-2, 2:] |
            p[1:-1, :-2] | p[1:-1, 1:-1] | p[1:-1, 2:] |
            p[2:, :-2] | p[2:, 1:-1] | p[2:, 2:]
        )
    return m


def _erode4(mask: np.ndarray) -> np.ndarray:
    p = np.pad(mask, 1, mode="constant", constant_values=False)
    return p[1:-1, 1:-1] & p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]


def green_key_cutout(cell: Image.Image) -> Image.Image:
    rgb = np.array(cell.convert("RGB"), dtype=np.int16)
    h, w, _ = rgb.shape
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    g_score = g - np.maximum(r, b)
    cand = (g_score > 34) & (g > 78)
    bg = np.zeros((h, w), dtype=bool)
    q = deque()
    for x in range(w):
        if cand[0, x] and not bg[0, x]:
            bg[0, x] = True; q.append((0, x))
        if cand[h - 1, x] and not bg[h - 1, x]:
            bg[h - 1, x] = True; q.append((h - 1, x))
    for y in range(h):
        if cand[y, 0] and not bg[y, 0]:
            bg[y, 0] = True; q.append((y, 0))
        if cand[y, w - 1] and not bg[y, w - 1]:
            bg[y, w - 1] = True; q.append((y, w - 1))
    while q:
        cy, cx = q.popleft()
        if cy > 0 and cand[cy - 1, cx] and not bg[cy - 1, cx]:
            bg[cy - 1, cx] = True; q.append((cy - 1, cx))
        if cy + 1 < h and cand[cy + 1, cx] and not bg[cy + 1, cx]:
            bg[cy + 1, cx] = True; q.append((cy + 1, cx))
        if cx > 0 and cand[cy, cx - 1] and not bg[cy, cx - 1]:
            bg[cy, cx - 1] = True; q.append((cy, cx - 1))
        if cx + 1 < w and cand[cy, cx + 1] and not bg[cy, cx + 1]:
            bg[cy, cx + 1] = True; q.append((cy, cx + 1))

    # Clear enclosed bright-green pockets (between hair curls / arms / glasses)
    bg |= (g_score > 68) & (g > 118)
    fg = ~bg
    border1 = fg & (~_erode4(fg))
    bg |= (border1 & (g_score > 24))

    # Despill 3px fringe near transparent background
    near = (~bg) & _dilate(bg, iters=3)
    cap = np.maximum(r, b) + 6
    g_out = np.where(near & (g > cap), cap, g)
    alpha = np.where(bg, 0, 255).astype(np.uint8)
    rgba = np.stack([r, g_out, b, alpha], axis=-1).astype(np.uint8)
    im = Image.fromarray(rgba, "RGBA")
    bbox = im.getbbox()
    if bbox:
        pad = 2
        im = im.crop((
            max(0, bbox[0] - pad), max(0, bbox[1] - pad),
            min(im.width, bbox[2] + pad), min(im.height, bbox[3] + pad),
        ))
    return im


def white_key_cutout(cell: Image.Image) -> Image.Image:
    rgb = np.array(cell.convert("RGB"), dtype=np.int16)
    h, w, _ = rgb.shape
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    is_white = (r > 234) & (g > 234) & (b > 234)
    bg = np.zeros((h, w), dtype=bool)
    q = deque()
    for x in range(w):
        if is_white[0, x] and not bg[0, x]: bg[0, x] = True; q.append((0, x))
        if is_white[h - 1, x] and not bg[h - 1, x]: bg[h - 1, x] = True; q.append((h - 1, x))
    for y in range(h):
        if is_white[y, 0] and not bg[y, 0]: bg[y, 0] = True; q.append((y, 0))
        if is_white[y, w - 1] and not bg[y, w - 1]: bg[y, w - 1] = True; q.append((y, w - 1))
    while q:
        cy, cx = q.popleft()
        if cy > 0 and is_white[cy - 1, cx] and not bg[cy - 1, cx]: bg[cy - 1, cx] = True; q.append((cy - 1, cx))
        if cy + 1 < h and is_white[cy + 1, cx] and not bg[cy + 1, cx]: bg[cy + 1, cx] = True; q.append((cy + 1, cx))
        if cx > 0 and is_white[cy, cx - 1] and not bg[cy, cx - 1]: bg[cy, cx - 1] = True; q.append((cy, cx - 1))
        if cx + 1 < w and is_white[cy, cx + 1] and not bg[cy, cx + 1]: bg[cy, cx + 1] = True; q.append((cy, cx + 1))
    alpha = np.where(bg, 0, 255).astype(np.uint8)
    im = Image.fromarray(np.stack([r, g, b, alpha], axis=-1).astype(np.uint8), "RGBA")
    bbox = im.getbbox()
    if bbox:
        im = im.crop((max(0, bbox[0] - 2), max(0, bbox[1] - 2), min(im.width, bbox[2] + 2), min(im.height, bbox[3] + 2)))
    return im


def finalize_bin(im: Image.Image, thresh: int = 120) -> Image.Image:
    arr = np.array(im.convert("RGBA"), dtype=np.int16)
    keep = arr[:, :, 3] >= thresh
    bg = ~keep
    touch = keep & _dilate(bg, iters=1)
    g_sp = touch & (arr[:, :, 1] > np.maximum(arr[:, :, 0], arr[:, :, 2]) + 10)
    arr[:, :, 1] = np.where(g_sp, np.maximum(arr[:, :, 0], arr[:, :, 2]) + 4, arr[:, :, 1])
    out = np.stack([
        np.where(keep, arr[:, :, 0], 0),
        np.where(keep, arr[:, :, 1], 0),
        np.where(keep, arr[:, :, 2], 0),
        np.where(keep, 255, 0),
    ], axis=-1)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA")


def fit_driver_spec(did: str, ang: str) -> tuple[int, int, int, int]:
    """Matches existing drv_baby*.png seat placement inside 112x96 kart canvas."""
    if did == "girl":
        return {
            "rear":       (58, 56, 56, 66),
            "soft":       (58, 56, 54, 65),
            "turn":       (58, 56, 52, 65),
            "drift":      (58, 56, 52, 65),
            "side":       (58, 56, 48, 65),
            "front_turn": (58, 56, 54, 65),
            "front":      (58, 56, 56, 66),
        }[ang]
    return {
        "rear":       (54, 52, 56, 65),
        "soft":       (54, 52, 53, 65),
        "turn":       (55, 52, 52, 65),
        "drift":      (55, 52, 52, 65),
        "side":       (54, 52, 49, 65),
        "front_turn": (55, 53, 52, 65),
        "front":      (56, 54, 56, 66),
    }[ang]


def place_in_canvas(cut: Image.Image, cw: int, ch: int, mw: int, mh: int, anchor_cx: int, anchor_by: int) -> Image.Image:
    sc = min(mw / max(1, cut.width), mh / max(1, cut.height))
    nw = max(1, int(round(cut.width * sc)))
    nh = max(1, int(round(cut.height * sc)))
    rz = cut.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    canvas.alpha_composite(rz, (int(round(anchor_cx - nw * 0.5)), int(round(anchor_by - nh))))
    return finalize_bin(canvas, thresh=120)


def slice_grid_2x4(path: Path) -> list[list[Image.Image]]:
    sheet = Image.open(path).convert("RGB")
    cw = sheet.width / 4.0
    ch = sheet.height / 2.0
    mx = int(round(cw * 0.015))
    my = int(round(ch * 0.012))
    grid = []
    for r in range(2):
        row = []
        for c in range(4):
            x0 = int(round(c * cw)) + (mx if c > 0 else 2)
            x1 = int(round((c + 1) * cw)) - (mx if c < 3 else 2)
            y0 = int(round(r * ch)) + (my if r > 0 else 2)
            y1 = int(round((r + 1) * ch)) - (my if r < 1 else 2)
            row.append(green_key_cutout(sheet.crop((x0, y0, x1, y1))))
        grid.append(row)
    return grid


def slice_grid_2x2(path: Path) -> list[list[Image.Image]]:
    sheet = Image.open(path).convert("RGB")
    cw = sheet.width / 2.0
    ch = sheet.height / 2.0
    mx = int(round(cw * 0.015))
    my = int(round(ch * 0.015))
    grid = []
    for r in range(2):
        row = []
        for c in range(2):
            x0 = int(round(c * cw)) + (mx if c > 0 else 4)
            x1 = int(round((c + 1) * cw)) - (mx if c < 1 else 4)
            y0 = int(round(r * ch)) + (my if r > 0 else 4)
            y1 = int(round((r + 1) * ch)) - (my if r < 1 else 4)
            row.append(green_key_cutout(sheet.crop((x0, y0, x1, y1))))
        grid.append(row)
    return grid


def main():
    SPR_DIR.mkdir(parents=True, exist_ok=True)
    built = {}

    for key, path in SHEETS.items():
        if not path.exists():
            raise FileNotFoundError(f"Missing sheet: {path}")
        did, kind = key.split("_")
        suf_mid = "_skin" if kind == "skin" else ""
        grid = slice_grid_2x4(path)
        built[key] = {}
        for ang, suf, r, c in ANGLES:
            mw, mh, cx, by = fit_driver_spec(did, ang)
            im = place_in_canvas(grid[r][c], CANVAS_W, CANVAS_H, mw, mh, cx, by)
            out_p = SPR_DIR / f"drv_{did}{suf_mid}{suf}.png"
            im.save(out_p, "PNG")
            built[key][ang] = im
        print(f"OK {key} (7 PNGs)")

    ceremony = {}
    for did, path in CEREMONY_SHEETS.items():
        grid = slice_grid_2x2(path)
        frames = {
            "win_a":  place_in_canvas(grid[0][0], 84, 92, 74, 84, 42, 88),
            "win_b":  place_in_canvas(grid[0][1], 84, 92, 74, 84, 42, 85),
            "clap_a": place_in_canvas(grid[1][0], 84, 92, 74, 84, 42, 88),
            "clap_b": place_in_canvas(grid[1][1], 84, 92, 74, 84, 42, 88),
        }
        for fk, fim in frames.items():
            fim.save(SPR_DIR / f"podium_{did}_{fk}.png", "PNG")
        ceremony[did] = frames
        # Standalone podium_<did>.png (72x80) from approved white-bg preview!
        pv_cut = white_key_cutout(Image.open(PODIUM_PREVIEWS[did]).convert("RGB"))
        pod = place_in_canvas(pv_cut, 72, 80, 64, 74, 36, 77)
        pod.save(SPR_DIR / f"podium_{did}.png", "PNG")
        print(f"OK ceremony/podium {did} (5 PNGs)")

    # Visual QA sheet
    SCRATCH_DIR.mkdir(parents=True, exist_ok=True)
    classic_b = {ang: Image.open(SPR_DIR / f"body_classic{suf}.png").convert("RGBA") for ang, suf, _, _ in ANGLES}
    classic_l = {ang: Image.open(SPR_DIR / f"body_classic{suf}_lip.png").convert("RGBA") for ang, suf, _, _ in ANGLES}
    rows = ["girl_std", "girl_skin", "boy_std", "boy_skin"]
    qa = Image.new("RGB", (7 * CANVAS_W + 76, 4 * CANVAS_H + 126), (26, 36, 58))
    d = ImageDraw.Draw(qa)
    for ri, key in enumerate(rows):
        y0 = 18 + ri * CANVAS_H
        d.text((4, y0 + 38), key.upper(), fill=(250, 204, 21))
        for ci, (ang, _, _, _) in enumerate(ANGLES):
            x0 = 76 + ci * CANVAS_W
            if ri == 0:
                d.text((x0 + 8, 3), ang, fill=(210, 232, 255))
            d.rectangle([x0 + 1, y0 + 1, x0 + CANVAS_W - 2, y0 + CANVAS_H - 2], fill=(48, 66, 98))
            comp = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
            comp.alpha_composite(classic_b[ang])
            comp.alpha_composite(built[key][ang])
            comp.alpha_composite(classic_l[ang])
            qa.paste(comp, (x0, y0), comp)
    # Bottom ceremony row
    yb = 18 + 4 * CANVAS_H + 10
    d.text((4, yb + 34), "CEREMONY", fill=(120, 238, 255))
    cx = 76
    for did in ("girl", "boy"):
        for fk in ("win_a", "win_b", "clap_a", "clap_b"):
            d.rectangle([cx + 1, yb + 1, cx + 82, yb + 90], fill=(38, 52, 82))
            im = ceremony[did][fk]
            qa.paste(im, (cx, yb), im)
            d.text((cx + 4, yb + 92), f"{did}_{fk}", fill=(220, 235, 255))
            cx += 88
    p = SCRATCH_DIR / "audit_kids_sprites.png"
    qa.save(p, "PNG")
    print("Saved QA:", p)


if __name__ == "__main__":
    main()
