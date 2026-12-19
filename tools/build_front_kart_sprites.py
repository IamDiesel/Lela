"""Builds modular 112x96 front-facing kart & driver PNG sprites from Nano Banana 3 sheets.

Generates in sd_games_examples/lola_kart/sprites/:
  1) 8 front kart layers:
       body_<kid>_front.png, body_<kid>_front_lip.png
     for kid in ("classic", "zoomie", "karton", "buggy")
  2) 9 front driver sprites:
       drv_<did>_front.png
     for did in ("lola", "snuggles", "fox", "duck", "orange", "baby", "dobby", "peng_m", "peng_f")
  3) QA contact sheet in scratch/front_kart_alignment_qa.png
"""

from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

from build_modular_kart_sprites import (
    ARTIFACTS_DIR,
    CANVAS_H,
    CANVAS_W,
    KART_COLORS,
    SCRATCH_DIR,
    SPR_DIR,
    draw_steering_wheel,
    fit_place,
    recolor_paint_exact,
    split_grid,
)

KARTS_FRONT_SHEET = ARTIFACTS_DIR / "modular_racing_karts_front_sheet_v2_1797608608573.jpg"
DRV_A_FRONT_SHEET = ARTIFACTS_DIR / "kart_drivers_final_1797608593469.jpg"
DRV_B_FRONT_SHEET = ARTIFACTS_DIR / "lola_kart_drivers_3x2_1797608598727.jpg"


def build_front_lip_mask(kid: str) -> np.ndarray:
    """Boolean (H, W) mask selecting only the front nose/hood/wheel rim in front of the driver."""
    yy, xx = np.mgrid[0:CANVAS_H, 0:CANVAS_W]
    lip_y = {
        "classic": 52,
        "zoomie":  52,
        "karton":  53,
        "buggy":   54,
    }[kid]
    return (yy >= lip_y) & (xx >= 24) & (xx <= 88)


def build_all():
    SPR_DIR.mkdir(parents=True, exist_ok=True)
    SCRATCH_DIR.mkdir(parents=True, exist_ok=True)

    # 1) 4 front karts (2x2 magenta sheet)
    kart_ids = ["classic", "zoomie", "karton", "buggy"]
    kgrid = split_grid(KARTS_FRONT_SHEET, 2, 2, "magenta", inner_thresh=130)
    karts_raw = [
        ("classic", kgrid[0][0], 86, 66),
        ("zoomie",  kgrid[0][1], 86, 64),
        ("karton",  kgrid[1][0], 86, 62),
        ("buggy",   kgrid[1][1], 88, 66),
    ]
    karts_out = {}
    front_wheel_specs = {
        "classic": dict(cx=56.0, cy=49.5, rx=11.5, ry=6.5, tilt_deg=0.0, rim_w=2.3, mode="front", col_dx=0.0, col_dy=7.0),
        "zoomie":  dict(cx=56.0, cy=49.5, rx=11.5, ry=6.5, tilt_deg=0.0, rim_w=2.3, mode="front", col_dx=0.0, col_dy=7.0),
        "karton":  dict(cx=56.0, cy=49.0, rx=11.5, ry=6.5, tilt_deg=0.0, rim_w=2.3, mode="front", col_dx=0.0, col_dy=7.5),
        "buggy":   dict(cx=56.0, cy=49.5, rx=12.0, ry=6.8, tilt_deg=0.0, rim_w=2.5, mode="front", col_dx=0.0, col_dy=8.0),
    }
    for kid, cut_im, mw, mh in karts_raw:
        body = fit_place(cut_im, mw, mh, anchor_cx=56, anchor_by=90, contact_shadow=True)
        mask = build_front_lip_mask(kid)
        arr_b = np.array(body, dtype=np.uint8)
        lip = Image.fromarray(np.where(mask[:, :, None], arr_b, 0).astype(np.uint8), "RGBA")
        wheel = draw_steering_wheel(**front_wheel_specs[kid])
        combined_lip = wheel
        combined_lip.alpha_composite(lip)
        body.save(SPR_DIR / f"body_{kid}_front.png", "PNG")
        combined_lip.save(SPR_DIR / f"body_{kid}_front_lip.png", "PNG")
        karts_out[kid] = (body, combined_lip)

    # 2) 9 front drivers across 2 sheets (A = 2x2 magenta, B = 2x3 green)
    ga = split_grid(DRV_A_FRONT_SHEET, 2, 2, "magenta", inner_thresh=130)
    gb = split_grid(DRV_B_FRONT_SHEET, 2, 3, "green", inner_thresh=135)
    raw_drivers = [
        ("lola",     ga[0][0], 50, 56, 66),
        ("snuggles", ga[0][1], 50, 56, 66),
        ("fox",      ga[1][0], 52, 56, 66),
        ("duck",     ga[1][1], 48, 58, 66),
        ("orange",   gb[0][0], 52, 55, 66),
        ("baby",     gb[0][1], 48, 56, 66),
        ("dobby",    gb[0][2], 54, 36, 59),
        ("peng_m",   gb[1][0], 50, 56, 66),
        ("peng_f",   gb[1][1], 50, 56, 66),
    ]
    drv_out = {}
    for did, cut_im, mw, mh, by in raw_drivers:
        im = fit_place(cut_im, mw, mh, anchor_cx=56, anchor_by=by)
        im.save(SPR_DIR / f"drv_{did}_front.png", "PNG")
        drv_out[did] = im

    # 3) QA Contact Sheet: all 9 drivers across karts + 4 karts x 8 paint colors
    cols, rows = 3, 3
    qa_w = cols * (CANVAS_W + 24) + 20
    qa_h = rows * (CANVAS_H + 22) + 4 * (CANVAS_H + 14) + 44
    qa = Image.new("RGBA", (max(qa_w, 8 * CANVAS_W + 20), qa_h), (22, 30, 48, 255))
    qd = ImageDraw.Draw(qa)

    sample_assignments = [
        ("lola",     "zoomie",  1),
        ("snuggles", "classic", 2),
        ("fox",      "buggy",   3),
        ("duck",     "karton",  4),
        ("orange",   "karton",  0),
        ("baby",     "classic", 6),
        ("dobby",    "zoomie",  5),
        ("peng_m",   "buggy",   2),
        ("peng_f",   "zoomie",  7),
    ]
    for idx, (did, kid, c_idx) in enumerate(sample_assignments):
        r, c = divmod(idx, cols)
        ox = 10 + c * (CANVAS_W + 24)
        oy = 10 + r * (CANVAS_H + 22)
        qd.rectangle([ox, oy, ox + CANVAS_W + 16, oy + CANVAS_H + 16], fill=(42, 54, 78, 255), outline=(100, 116, 139, 255))
        qd.text((ox + 6, oy + 2), f"{did} + {kid}", fill=(248, 250, 252, 255))
        bk, lk = karts_out[kid]
        rgb = KART_COLORS[c_idx][1]
        comp = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
        comp.alpha_composite(recolor_paint_exact(bk, rgb))
        comp.alpha_composite(drv_out[did])
        comp.alpha_composite(recolor_paint_exact(lk, rgb))
        qa.alpha_composite(comp, (ox + 8, oy + 14))

    base_y = 10 + rows * (CANVAS_H + 22) + 12
    for ci, (cname, crgb) in enumerate(KART_COLORS):
        cx = 10 + ci * CANVAS_W
        qd.rectangle([cx + 4, base_y, cx + 18, base_y + 12], fill=crgb + (255,), outline=(255, 255, 255, 255))
        qd.text((cx + 22, base_y), cname, fill=(248, 250, 252, 255))
        for ri, kid in enumerate(kart_ids):
            cy = base_y + 18 + ri * (CANVAS_H + 12)
            qa.alpha_composite(recolor_paint_exact(karts_out[kid][0], crgb), (cx, cy))
            if ci == 0:
                qd.text((cx + 4, cy + CANVAS_H), kid, fill=(148, 163, 184, 255))

    out_qa = SCRATCH_DIR / "front_kart_alignment_qa.png"
    qa.save(out_qa, "PNG")
    print(f"Saved 8 front kart PNGs + 9 front driver PNGs to {SPR_DIR}")
    print(f"Saved QA sheet to {out_qa}")


if __name__ == "__main__":
    build_all()
