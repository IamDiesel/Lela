"""Builds 112x96 90-deg side & 135-deg front-turn kart & driver PNGs + full 7-angle 360° QA sheet.

Generates in sd_games_examples/lola_kart/sprites/:
  1) 16 kart layers:
       body_<kid>_side.png, body_<kid>_side_lip.png
       body_<kid>_front_turn.png, body_<kid>_front_turn_lip.png
     for kid in ("classic", "zoomie", "karton", "buggy")
  2) 18 driver sprites:
       drv_<did>_side.png, drv_<did>_front_turn.png
     for did in ("lola", "snuggles", "fox", "duck", "orange", "baby", "dobby", "peng_m", "peng_f")
  3) QA contact sheet in scratch/full_360_turntable_qa.png showing all 7 angles (0..180 deg)
"""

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

KARTS_EXTRA_SHEET = ARTIFACTS_DIR / "modular_racing_karts_side_front3q_sheet_v1_1797614332251.jpg"
DRV_A_EXTRA_SHEET = ARTIFACTS_DIR / "kart_drivers_3x2_sheet_v3_1797614357389.jpg"
DRV_B_EXTRA_SHEET = ARTIFACTS_DIR / "kart_drivers_3x2_angles_1797614335677.jpg"
DRV_C_EXTRA_SHEET = ARTIFACTS_DIR / "dobby_penguins_kart_angles_3x2_v2_1797614380992.jpg"


def build_extra_lip_mask(kid: str, ang: str) -> np.ndarray:
    yy, xx = np.mgrid[0:CANVAS_H, 0:CANVAS_W]
    if ang == "side":
        lip_y = {
            "classic": 57,
            "zoomie":  56,
            "karton":  55,
            "buggy":   58,
        }[kid]
        return (yy >= lip_y) & (xx >= 22) & (xx <= 94)
    # "front_turn" (135° front-right)
    y0_left, y1_right = {
        "classic": (50, 56),
        "zoomie":  (50, 56),
        "karton":  (50, 56),
        "buggy":   (52, 57),
    }[kid]
    t = np.clip((xx - 26.0) / 56.0, 0.0, 1.0)
    line_y = y0_left + (y1_right - y0_left) * t
    return (yy >= line_y) & (xx >= 24) & (xx <= 92)


def build_all():
    SPR_DIR.mkdir(parents=True, exist_ok=True)
    SCRATCH_DIR.mkdir(parents=True, exist_ok=True)

    # 1) 4 karts x 2 extra angles
    kart_ids = ["classic", "zoomie", "karton", "buggy"]
    kgrid = split_grid(KARTS_EXTRA_SHEET, 4, 2, "magenta", inner_thresh=130)
    karts_out = {}
    extra_wheel_specs = {
        ("classic",    "side"):       dict(cx=64.5, cy=50.5, rx=3.1, ry=6.8, tilt_deg=20.0, rim_w=2.0, mode="side",       col_dx=5.0, col_dy=6.5),
        ("zoomie",     "side"):       dict(cx=64.0, cy=49.5, rx=3.1, ry=6.8, tilt_deg=20.0, rim_w=2.0, mode="side",       col_dx=5.0, col_dy=6.5),
        ("karton",     "side"):       dict(cx=63.0, cy=48.0, rx=3.2, ry=7.0, tilt_deg=20.0, rim_w=2.0, mode="side",       col_dx=4.5, col_dy=7.5),
        ("buggy",      "side"):       dict(cx=64.5, cy=48.5, rx=3.4, ry=7.2, tilt_deg=20.0, rim_w=2.1, mode="side",       col_dx=5.0, col_dy=7.5),
        ("classic",    "front_turn"): dict(cx=61.5, cy=48.0, rx=8.2, ry=6.7, tilt_deg=13.0, rim_w=2.2, mode="front_turn", col_dx=3.5, col_dy=6.5),
        ("zoomie",     "front_turn"): dict(cx=62.0, cy=48.0, rx=8.2, ry=6.7, tilt_deg=13.0, rim_w=2.2, mode="front_turn", col_dx=3.5, col_dy=6.5),
        ("karton",     "front_turn"): dict(cx=60.5, cy=47.5, rx=8.2, ry=6.7, tilt_deg=12.0, rim_w=2.2, mode="front_turn", col_dx=3.5, col_dy=7.0),
        ("buggy",      "front_turn"): dict(cx=62.0, cy=47.5, rx=8.5, ry=6.9, tilt_deg=13.0, rim_w=2.3, mode="front_turn", col_dx=3.5, col_dy=7.0),
    }

    for row_idx, kid in enumerate(kart_ids):
        specs = {
            "side":       (kgrid[row_idx][0], 106, 62),
            "front_turn": (kgrid[row_idx][1], 102, 64),
        }
        karts_out[kid] = {}
        for ang, (cut_im, mw, mh) in specs.items():
            body = fit_place(cut_im, mw, mh, anchor_cx=56, anchor_by=90, contact_shadow=True)
            mask = build_extra_lip_mask(kid, ang)
            arr_b = np.array(body, dtype=np.uint8)
            lip = Image.fromarray(np.where(mask[:, :, None], arr_b, 0).astype(np.uint8), "RGBA")
            wheel = draw_steering_wheel(**extra_wheel_specs[(kid, ang)])
            combined_lip = wheel
            combined_lip.alpha_composite(lip)
            body.save(SPR_DIR / f"body_{kid}_{ang}.png", "PNG")
            combined_lip.save(SPR_DIR / f"body_{kid}_{ang}_lip.png", "PNG")
            karts_out[kid][ang] = (body, combined_lip)

    # 2) 9 drivers x 2 extra angles
    ga = split_grid(DRV_A_EXTRA_SHEET, 3, 2, "magenta", inner_thresh=130)
    gb = split_grid(DRV_B_EXTRA_SHEET, 3, 2, "green", inner_thresh=135)
    gc = split_grid(DRV_C_EXTRA_SHEET, 3, 2, "green", inner_thresh=135)

    # tuple: (did, cut_side, cut_ft, side_mw, side_mh, side_cx, side_by, ft_mw, ft_mh, ft_cx, ft_by)
    raw_drivers = [
        ("lola",     ga[0][0], ga[0][1], 55, 51, 48, 65, 54, 54, 51, 66),
        ("snuggles", ga[1][0], ga[1][1], 55, 51, 48, 65, 54, 54, 51, 66),
        ("fox",      ga[2][0], ga[2][1], 56, 51, 47, 65, 55, 54, 50, 66),
        ("duck",     gb[0][0], gb[0][1], 51, 53, 49, 64, 52, 55, 51, 65),
        ("orange",   gb[1][0], gb[1][1], 56, 51, 47, 64, 55, 54, 51, 65),
        ("baby",     gb[2][0], gb[2][1], 50, 52, 49, 65, 50, 54, 51, 66),
        ("dobby",    gc[0][0], gc[0][1], 50, 33, 50, 60, 52, 34, 52, 60),
        ("peng_m",   gc[1][0], gc[1][1], 51, 53, 49, 65, 52, 54, 51, 66),
        ("peng_f",   gc[2][0], gc[2][1], 53, 53, 49, 65, 52, 54, 51, 66),
    ]
    for did, c_side, c_ft, smw, smh, scx, sby, fmw, fmh, fcx, fby in raw_drivers:
        im_side = fit_place(c_side, smw, smh, anchor_cx=scx, anchor_by=sby)
        im_ft = fit_place(c_ft, fmw, fmh, anchor_cx=fcx, anchor_by=fby)
        im_side.save(SPR_DIR / f"drv_{did}_side.png", "PNG")
        im_ft.save(SPR_DIR / f"drv_{did}_front_turn.png", "PNG")

    # 3) Full 7-angle 360° QA sheet (0 -> 18 -> 38 -> 58 -> 90 -> 135 -> 180) across all 9 drivers
    angles = [
        ("rear",       ""),
        ("soft",       "_soft"),
        ("turn",       "_turn"),
        ("drift",      "_drift"),
        ("side",       "_side"),
        ("front_turn", "_front_turn"),
        ("front",      "_front"),
    ]
    combos = [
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
    row_w = len(angles) * CANVAS_W + 16
    row_h = CANVAS_H + 20
    qa = Image.new("RGBA", (row_w + 20, len(combos) * row_h + 20), (22, 30, 48, 255))
    qd = ImageDraw.Draw(qa)

    for ri, (did, kid, c_idx) in enumerate(combos):
        ox = 10
        oy = 10 + ri * row_h
        rgb = KART_COLORS[c_idx][1]
        qd.rectangle([ox, oy, ox + row_w - 4, oy + row_h - 6], fill=(42, 54, 78, 255), outline=(100, 116, 139, 255))
        qd.text((ox + 6, oy + 2), f"{did} + {kid} ({KART_COLORS[c_idx][0]})  0 -> 18 -> 38 -> 58 -> 90 -> 135 -> 180", fill=(248, 250, 252, 255))
        for ai, (_, suf) in enumerate(angles):
            bk = Image.open(SPR_DIR / f"body_{kid}{suf}.png").convert("RGBA")
            dk = Image.open(SPR_DIR / f"drv_{did}{suf}.png").convert("RGBA")
            lk = Image.open(SPR_DIR / f"body_{kid}{suf}_lip.png").convert("RGBA")
            comp = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
            comp.alpha_composite(recolor_paint_exact(bk, rgb))
            comp.alpha_composite(dk)
            comp.alpha_composite(recolor_paint_exact(lk, rgb))
            qa.alpha_composite(comp, (ox + 6 + ai * CANVAS_W, oy + 14))

    out_qa = SCRATCH_DIR / "full_360_turntable_qa.png"
    qa.save(out_qa, "PNG")
    print(f"Saved 16 kart PNGs + 18 driver PNGs in {SPR_DIR}")
    print(f"Saved full 360 QA sheet to {out_qa}")


if __name__ == "__main__":
    build_all()
