"""Generates 4x-supersampled straight rear & rear-3/4 turn comic PNG sprites for Lola-Kart 3D.

- Canvas for karts: 96x80 RGBA (4x SSAA -> 384x320 downsampled cleanly with LANCZOS).
- Two poses per driver:
  * kart_<id>.png       : Straight rear view (facing away down the track).
  * kart_<id>_turn.png  : Rear-3/4 right-turn view (angled front-right tire visible,
                          left side-pod exposed, head/ears/tail/accents turned into curve;
                          mirrored at runtime with flipX=true for left turns).
- Lola coat matches reference photos: cool ash-taupe fur with bold charcoal-black
  classic tabby markings, crisp snow-white neck ruff & cheeks, and dark ringed black-tipped tail.
"""

from pathlib import Path
from PIL import Image, ImageDraw

REPO_ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart"
SPR_DIR = OUT_DIR / "sprites"
PREVIEW_PATH = Path(
    r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad\scratch\lola_kart_sd_preview_v3.png"
)

SS = 4
DARK = (22, 27, 40, 255)


def S(v):
    return int(round(v * SS))


def rgba(hex_col, a=255):
    h = hex_col.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def mix(c1, c2, t):
    return tuple(int(round(c1[i] * (1 - t) + c2[i] * t)) for i in range(4))


def poly(d, pts, fill, outline=DARK, width=2.0):
    d.polygon([tuple(S(v) for v in p) for p in pts], fill=fill, outline=outline, width=max(1, S(width)) if outline else 0)


def ell(d, cx, cy, rx, ry, fill, outline=DARK, width=2.2):
    d.ellipse(
        [S(cx - rx), S(cy - ry), S(cx + rx), S(cy + ry)],
        fill=fill,
        outline=outline,
        width=max(1, S(width)) if outline else 0,
    )


def rrect(d, x0, y0, x1, y1, r, fill, outline=DARK, width=2.2):
    d.rounded_rectangle(
        [S(x0), S(y0), S(x1), S(y1)],
        radius=S(r),
        fill=fill,
        outline=outline,
        width=max(1, S(width)) if outline else 0,
    )


def draw_tire(d, x0, y0, x1, y1, r=4.2, rim_left=False, rim_right=False):
    rrect(d, x0, y0, x1, y1, r, rgba("#1E293B"), DARK, 2.1)
    h = y1 - y0
    gx0 = x0 + (6.8 if rim_left else 2.2)
    gx1 = x1 - (6.8 if rim_right else 2.2)
    if gx1 > gx0 + 1.5:
        for f in (0.28, 0.52, 0.76):
            gy = y0 + h * f
            d.line([S(gx0), S(gy), S(gx1), S(gy)], fill=rgba("#334155"), width=max(1, S(1.5)))
    if not rim_left:
        d.line([S(x0 + 2.6), S(y0 + 2.5), S(x0 + 2.6), S(y1 - 2.5)], fill=rgba("#64748B", 155), width=max(1, S(1.3)))
    if rim_left:
        cx, cy = x0 + 4.3, (y0 + y1) * 0.5
        ry = max(3.5, h * 0.33)
        ell(d, cx, cy, 3.6, ry, rgba("#334155"), DARK, 1.4)
        ell(d, cx - 0.2, cy, 2.0, ry * 0.62, rgba("#CBD5E1"), DARK, 1.1)
        ell(d, cx - 0.3, cy, 0.9, ry * 0.26, rgba("#64748B"), outline=None, width=0)
    if rim_right:
        cx, cy = x1 - 4.0, (y0 + y1) * 0.5
        ry = max(3.2, h * 0.32)
        ell(d, cx, cy, 3.2, ry, rgba("#334155"), DARK, 1.3)
        ell(d, cx + 0.2, cy, 1.8, ry * 0.60, rgba("#CBD5E1"), DARK, 1.0)


def draw_kart_base(d, body_hex, trim_hex, turn=False, seat_hex="#1E293B", white_chassis=False):
    """Draws rear (turn=False) or sculpted rear-3/4 right-turned (turn=True) comic kart on 96x80."""
    body = rgba(body_hex)
    body_hi = mix(body, (255, 255, 255, 255), 0.28)
    body_lo = mix(body, (15, 23, 42, 255), 0.28)
    trim = rgba(trim_hex)
    seat = rgba(seat_hex)

    if not turn:
        # Straight rear shadow
        d.ellipse([S(11), S(66), S(85), S(77)], fill=(12, 18, 30, 115))
        # Subtle outer front tires
        rrect(d, 11, 45, 21, 57, 3.2, rgba("#1E293B"), DARK, 1.8)
        rrect(d, 75, 45, 85, 57, 3.2, rgba("#1E293B"), DARK, 1.8)
        # Rear axle
        d.rectangle([S(19), S(57), S(77), S(63)], fill=rgba("#475569"), outline=DARK, width=max(1, S(1.6)))
        draw_tire(d, 6, 48, 21, 72)
        draw_tire(d, 75, 48, 90, 72)
        # Dual chrome exhausts
        for ex in (30, 59):
            rrect(d, ex, 58, ex + 7, 67, 2.5, rgba("#CBD5E1"), DARK, 1.8)
            d.ellipse([S(ex + 1.2), S(60.5), S(ex + 5.8), S(65.5)], fill=rgba("#334155"))
        # Rear bumper & body shell
        rrect(d, 22, 53, 74, 62, 4.0, rgba("#475569") if white_chassis else rgba("#334155"), DARK, 2.0)
        rrect(d, 19, 42, 77, 58, 8.0, body, DARK, 2.2)
        rrect(d, 23, 44, 73, 49, 3.0, body_hi, outline=None, width=0)
        d.rounded_rectangle([S(25), S(51), S(71), S(55.5)], radius=S(2), fill=trim)
        # Rear wing & bucket seatback
        d.rectangle([S(33), S(36), S(37), S(46)], fill=rgba("#475569"), outline=DARK, width=max(1, S(1.5)))
        d.rectangle([S(59), S(36), S(63), S(46)], fill=rgba("#475569"), outline=DARK, width=max(1, S(1.5)))
        rrect(d, 24, 31, 72, 39, 4.0, rgba("#F8FAFC") if white_chassis else body_lo, DARK, 2.0)
        d.rounded_rectangle([S(27), S(32.5), S(69), S(36.5)], radius=S(2), fill=trim)
        rrect(d, 33, 26, 63, 50, 8.0, seat, DARK, 2.0)
        d.rounded_rectangle([S(36), S(29), S(60), S(47)], radius=S(5), fill=mix(seat, (255, 255, 255, 255), 0.14))
    else:
        # 1) Ground shadow covering all 4 contact patches smoothly
        d.ellipse([S(7), S(62), S(88), S(77)], fill=(12, 18, 30, 118))

        # 2) Far-left front tire edge + Front-Right suspension wishbone & steered front tire separated cleanly forward!
        draw_tire(d, 17, 45, 27, 56, r=3.2)
        d.line([S(64), S(51), S(82), S(52)], fill=DARK, width=max(1, S(5.0)))
        d.line([S(64), S(51), S(82), S(52)], fill=rgba("#475569"), width=max(1, S(2.5)))
        draw_tire(d, 76, 44, 89, 60, r=4.0, rim_right=True)

        # 3) Tilted rear axle & dual angled chrome exhausts under diffuser
        poly(d, [(20, 58), (64, 56), (64, 61.5), (20, 63.5)], rgba("#475569"), DARK, 1.5)
        for ex, ey in [(29, 58.5), (46, 57.0)]:
            rrect(d, ex, ey, ex + 6.5, ey + 8.0, 2.3, rgba("#CBD5E1"), DARK, 1.7)
            d.ellipse([S(ex + 1.1), S(ey + 2.2), S(ex + 5.3), S(ey + 6.6)], fill=rgba("#334155"))

        # 4) Grounded REAR-RIGHT wheel cleanly tucked behind rear bumper (clear gap to front-right!)
        draw_tire(d, 56, 47, 69, 69, r=4.1)

        # 5) Cohesive 3/4 Sculpted Kart Chassis (left side-pod flank + rounded rear + angled front nose cowling)
        rrect(d, 21, 52, 64, 60.5, 3.8, rgba("#475569") if white_chassis else rgba("#334155"), DARK, 1.8)
        poly(d, [
            (18, 49), (22, 43), (46, 41), (68, 41), (80, 45),
            (81, 52), (65, 57), (34, 59), (19, 56),
        ], body, DARK, 2.2)
        # Smooth upper shoulder highlight & lower side-pod bevel
        poly(d, [(23, 44.5), (46, 42.5), (71, 43.0), (77, 46.5), (47, 46.8), (22, 47.8)], body_hi, outline=None, width=0)
        poly(d, [(20, 54.5), (35, 56.5), (64, 54.8), (63, 57.5), (34, 58.8), (19.5, 56.2)], body_lo, outline=None, width=0)
        # Single continuous curved racing stripe along left side-pod into nose
        d.line(
            [S(21), S(50.5), S(37), S(53.2), S(56), S(52.8), S(77), S(49.0)],
            fill=trim, width=max(1, S(3.2)), joint="curve",
        )

        # 6) Subtle angled steering wheel rim peeking forward-right above nose cowl
        d.line([S(59), S(44), S(64), S(36)], fill=DARK, width=max(1, S(2.8)))
        ell(d, 64.5, 35.5, 4.8, 2.6, rgba("#334155"), DARK, 1.5)

        # 7) Grounded foreground REAR-LEFT wheel with 3/4 metallic alloy rim!
        draw_tire(d, 7, 48, 24, 72, r=4.6, rim_left=True)

        # 8) Rear wing mounted with 2 sturdy pylons + left wing endplate
        poly(d, [(30, 38), (34, 38), (36, 46), (32, 46)], rgba("#475569"), DARK, 1.4)
        poly(d, [(51, 36), (55, 36), (57, 44), (53, 44)], rgba("#475569"), DARK, 1.4)
        wing_col = rgba("#F8FAFC") if white_chassis else body_lo
        poly(d, [(21, 32), (61, 29), (64, 36), (23, 39)], wing_col, DARK, 2.0)
        d.line([S(25), S(35.3), S(60), S(32.5)], fill=trim, width=max(1, S(2.6)))
        poly(d, [(20, 31.5), (25, 32.0), (26, 39.5), (21, 39.0)], wing_col, DARK, 1.6)

        # 9) Sculpted 3/4 Bucket Seatback cradling the driver
        rrect(d, 29, 26, 58, 50, 8.0, seat, DARK, 2.0)
        d.rounded_rectangle([S(32), S(29), S(54), S(47)], radius=S(5), fill=mix(seat, (255, 255, 255, 255), 0.14))


def draw_cat_ear_back(d, pts, fur_col, dark_col):
    poly(d, pts, fur_col, DARK, 2.0)
    cx = sum(p[0] for p in pts) / 3.0
    cy = sum(p[1] for p in pts) / 3.0
    d.line(
        [S(pts[0][0] * 0.68 + cx * 0.32), S(pts[0][1] * 0.68 + cy * 0.32),
         S(pts[1][0] * 0.42 + pts[2][0] * 0.58), S(pts[1][1] * 0.42 + pts[2][1] * 0.58)],
        fill=dark_col,
        width=max(1, S(1.6)),
    )


def _cubic_bezier(p0, p1, p2, p3, t):
    u = 1.0 - t
    return (
        u * u * u * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t * t * t * p3[0],
        u * u * u * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t * t * t * p3[1],
    )


def draw_curled_tail(d, pts, col, dark_ring=None, tip_col=None, r_base=3.4, r_tip=2.4):
    """Draws a smooth tapered organic cubic-Bezier tail (replaces rigid polyline)."""
    p0, p1, p2, p3 = pts[0], pts[1], pts[2], pts[3]
    steps = 22
    samples = []
    for i in range(steps + 1):
        t = i / steps
        x, y = _cubic_bezier(p0, p1, p2, p3, t)
        # Gentle swell along mid-tail tapering smoothly toward rounded tip
        rad = r_base * (1.0 - t) + r_tip * t + 0.45 * (4.0 * t * (1.0 - t))
        samples.append((x, y, rad))

    # Dark comic outline pass
    for x, y, rad in samples:
        ro = rad + 1.8
        d.ellipse([S(x - ro), S(y - ro), S(x + ro), S(y + ro)], fill=DARK)

    # Smooth fur pass
    for x, y, rad in samples:
        d.ellipse([S(x - rad), S(y - rad), S(x + rad), S(y + rad)], fill=col)

    # Organic curved tabby rings across the middle segments (not circular dots!)
    if dark_ring:
        for idx in (7, 13, 18):
            if idx + 1 < len(samples):
                cx, cy, rad = samples[idx]
                nx, ny, _ = samples[idx + 1]
                px, py, _ = samples[idx - 1]
                tx, ty = nx - px, ny - py
                ln = (tx * tx + ty * ty) ** 0.5 or 1.0
                ux, uy = -ty / ln, tx / ln
                d.line(
                    [S(cx - ux * (rad * 0.88)), S(cy - uy * (rad * 0.88)),
                     S(cx + ux * (rad * 0.88)), S(cy + uy * (rad * 0.88))],
                    fill=dark_ring, width=max(1, S(1.8)),
                )

    if tip_col:
        tx, ty, trad = samples[-1]
        d.ellipse([S(tx - trad), S(ty - trad), S(tx + trad), S(ty + trad)], fill=tip_col)


def draw_rear_cat(d, fur_hex, stripe_hex, collar_hex, kart_hex, trim_hex, turn=False, big=False, white_ruff=False, tail_hex=None, pink_ear_edge=False):
    draw_kart_base(d, kart_hex, trim_hex, turn=turn)
    fur = rgba(fur_hex)
    fur_hi = mix(fur, (255, 255, 255, 255), 0.18)
    stripe = rgba(stripe_hex)
    snow = rgba("#F8FAFC")
    tail_c = rgba(tail_hex) if tail_hex else fur

    rx = 14.5 if big else 13.0
    ry = 12.0 if big else 11.2
    hx = (50.0 if big else 49.0) if turn else 48.0
    hy = 18.0 if big else 19.2

    # Smooth Bezier tail curling naturally with turn dynamics
    if turn:
        tpts = [(33, 44), (20, 41), (13, 30), (19, 19)]
    else:
        tpts = [(59, 45), (71, 42), (76, 31), (68, 21)]
    draw_curled_tail(d, tpts, tail_c, dark_ring=stripe, tip_col=stripe)

    # Shoulders / white neck ruff (+ reaching paw in 3/4 turn)
    shx = (hx - 2.5) if turn else hx
    if turn:
        ell(d, hx + 8.5, 34.5, 4.2, 3.4, snow if white_ruff else fur, DARK, 1.6)
    ell(d, shx, 33.5, rx * 0.94, 7.6, snow if white_ruff else fur, DARK, 2.0)

    # Collar
    rrect(d, shx - 9.5, 27.0, shx + 9.5, 30.8, 2.0, rgba(collar_hex), DARK, 1.5)

    # Ears (asymmetric when turning right)
    if not turn:
        draw_cat_ear_back(d, [(hx - rx * 0.84, hy - 3), (hx - rx * 0.94, hy - 17), (hx - rx * 0.16, hy - 8)], fur, stripe)
        draw_cat_ear_back(d, [(hx + rx * 0.16, hy - 8), (hx + rx * 0.94, hy - 17), (hx + rx * 0.84, hy - 3)], fur, stripe)
    else:
        draw_cat_ear_back(d, [(hx - rx * 0.82, hy - 2), (hx - rx * 1.05, hy - 16), (hx - rx * 0.22, hy - 8)], fur, stripe)
        pts_r = [(hx + rx * 0.14, hy - 8), (hx + rx * 0.80, hy - 17), (hx + rx * 0.88, hy - 4)]
        draw_cat_ear_back(d, pts_r, fur, stripe)
        if pink_ear_edge:
            d.line([S(hx + rx * 0.78), S(hy - 15), S(hx + rx * 0.85), S(hy - 6)], fill=rgba("#F9A8D4"), width=max(1, S(1.6)))

    # Head base
    ell(d, hx, hy, rx, ry, fur, DARK, 2.2)

    # White cheek tufts & cute 3/4 eye/nose detail
    if white_ruff:
        if not turn:
            d.chord([S(hx - rx + 0.8), S(hy - 1), S(hx - 1.5), S(hy + ry - 0.5)], start=75, end=215, fill=snow)
            d.chord([S(hx + 1.5), S(hy - 1), S(hx + rx - 0.8), S(hy + ry - 0.5)], start=325, end=105, fill=snow)
        else:
            d.chord([S(hx - rx + 0.8), S(hy), S(hx - 2.5), S(hy + ry - 0.5)], start=85, end=205, fill=snow)
            d.chord([S(hx + 1.0), S(hy - 2.0), S(hx + rx - 0.6), S(hy + ry - 0.5)], start=320, end=110, fill=snow)
            d.arc([S(hx - rx), S(hy - ry), S(hx + rx), S(hy + ry)], start=0, end=360, fill=DARK, width=max(1, S(2.1)))
            ell(d, hx + rx * 0.58, hy - 1.5, 1.8, 2.0, rgba("#FBBF24"), DARK, 1.0)
            ell(d, hx + rx * 0.94, hy + 2.0, 1.7, 1.4, rgba("#FB7185"), DARK, 1.0)

    # Organic classic-tabby blotch markings
    if not turn:
        d.line([S(hx), S(hy - ry + 2.5), S(hx), S(hy + 4.0)], fill=stripe, width=max(1, S(2.3)))
        d.arc([S(hx - rx + 2.5), S(hy - ry + 3.0), S(hx - 1.0), S(hy + 7.0)], start=150, end=295, fill=stripe, width=max(1, S(2.2)))
        d.arc([S(hx + 1.0), S(hy - ry + 3.0), S(hx + rx - 2.5), S(hy + 7.0)], start=245, end=30, fill=stripe, width=max(1, S(2.2)))
        d.arc([S(hx - rx * 0.55), S(hy - ry + 2.5), S(hx + rx * 0.55), S(hy + 1.0)], start=215, end=325, fill=fur_hi, width=max(1, S(1.5)))
    else:
        d.line([S(hx - 2.5), S(hy - ry + 2.8), S(hx - 4.0), S(hy + 4.5)], fill=stripe, width=max(1, S(2.3)))
        d.arc([S(hx - rx + 2.0), S(hy - ry + 3.2), S(hx - 3.5), S(hy + 7.5)], start=145, end=290, fill=stripe, width=max(1, S(2.2)))
        d.arc([S(hx - 1.5), S(hy - ry + 3.5), S(hx + rx - 4.0), S(hy + 5.5)], start=250, end=25, fill=stripe, width=max(1, S(2.0)))


def draw_rear_fox(d, turn=False):
    draw_kart_base(d, "#16A34A", "#FDE047", turn=turn)
    orange = rgba("#F97316")
    dark_org = rgba("#C2410C")
    white = rgba("#F8FAFC")

    hx = 49.0 if turn else 48.0
    # Plush fluffy fox tail via smooth Bezier
    if turn:
        draw_curled_tail(d, [(32, 44), (17, 38), (11, 26), (17, 18)], orange, tip_col=white, r_base=4.2, r_tip=3.8)
    else:
        draw_curled_tail(d, [(58, 45), (73, 39), (79, 27), (73, 18)], orange, tip_col=white, r_base=4.2, r_tip=3.8)

    if turn:
        ell(d, hx + 8.5, 34.5, 4.2, 3.2, orange, DARK, 1.6)
    ell(d, hx - (2 if turn else 0), 33.5, 12.5, 7.5, orange, DARK, 2.0)
    poly(d, [(hx - 12, 17), (hx - (17 if turn else 15), 2), (hx - 3, 11)], rgba("#1E293B"), DARK, 2.0)
    poly(d, [(hx + 3, 11), (hx + (13 if turn else 15), 2), (hx + 11, 17)], rgba("#1E293B"), DARK, 2.0)

    if turn:
        # Soft rounded fox muzzle & white cheek in 3/4 turn
        rrect(d, hx + 5.5, 18.0, hx + 20.0, 26.5, 3.8, orange, DARK, 1.8)
        d.chord([S(hx + 6.5), S(21.5), S(hx + 19.5), S(26.2)], start=0, end=180, fill=white)
        ell(d, hx + 19.2, 20.8, 2.0, 1.6, DARK, outline=None, width=0)
    ell(d, hx, 19.2, 13.4, 11.2, orange, DARK, 2.2)
    if turn:
        d.arc([S(hx + 4.0), S(15.5), S(hx + 9.5), S(19.5)], start=15, end=165, fill=DARK, width=max(1, S(1.8)))
        d.arc([S(hx - 10), S(10.5), S(hx + 3), S(24)], start=170, end=275, fill=dark_org, width=max(1, S(1.9)))
    else:
        poly(d, [(34, 21), (30, 23), (36, 25)], orange, DARK, 1.4)
        poly(d, [(62, 21), (66, 23), (60, 25)], orange, DARK, 1.4)
        d.line([S(hx), S(10), S(hx), S(24)], fill=dark_org, width=max(1, S(2.0)))


def draw_rear_duck(d, turn=False):
    draw_kart_base(d, "#0284C7", "#FACC15", turn=turn)
    wht = rgba("#F8FAFC")
    wht_lo = rgba("#CBD5E1")
    wht_hi = rgba("#FFFFFF")
    gold = rgba("#FACC15")
    gold_lo = rgba("#CA8A04")
    hx = 48.5 if turn else 48.0

    # Little white wings: left wing on side, right wing reaching slightly forward to steer
    ell(d, hx - (15.0 if turn else 16.0), 33.5, 5.2, 7.0, wht_lo, DARK, 1.8)
    if turn:
        ell(d, hx + 10.5, 34.0, 5.4, 4.0, wht, DARK, 1.8)
    else:
        ell(d, hx + 16, 33.5, 5.2, 7.0, wht_lo, DARK, 1.8)
    ell(d, hx - (2 if turn else 0), 33.5, 12.0, 8.0, wht, DARK, 2.0)

    if turn:
        # Soft rounded 2-part comic duck bill facing right-forward (no sharp spike!)
        rrect(d, hx + 7.5, 19.2, hx + 19.8, 25.2, 2.9, rgba("#EA580C"), DARK, 1.6)
        rrect(d, hx + 7.5, 17.6, hx + 20.6, 22.8, 2.6, rgba("#FB923C"), DARK, 1.8)
        ell(d, hx + 15.2, 19.4, 2.6, 0.9, rgba("#FDBA74"), outline=None, width=0)
    ell(d, hx, 19.8, 12.8, 11.0, wht, DARK, 2.2)
    if turn:
        # Calm happy closed eye curve
        d.arc([S(hx + 3.2), S(16.0), S(hx + 9.2), S(20.2)], start=10, end=170, fill=DARK, width=max(1, S(2.0)))
    d.arc([S(hx - 7), S(12), S(hx + 7), S(24)], start=200, end=330, fill=wht_hi, width=max(1, S(2.0)))
    # Cute white tail feather tuft
    poly(d, [(hx - (7 if turn else 5), 41), (hx - (2 if turn else 0), 35), (hx + (3 if turn else 5), 41)], wht_hi, DARK, 1.6)

    # Ornate golden royal crown centered cleanly on top
    cx = hx - (0.5 if turn else 0.0)
    poly(d, [
        (cx - 8.0, 10.5),
        (cx - 9.5, 3.8), (cx - 4.2, 7.0),
        (cx, 1.8),
        (cx + 4.2, 7.0), (cx + 9.5, 3.8),
        (cx + 8.0, 10.5),
    ], gold, DARK, 1.8)
    rrect(d, cx - 8.5, 9.0, cx + 8.5, 12.5, 1.5, gold_lo, DARK, 1.5)
    ell(d, cx, 1.4, 1.5, 1.5, rgba("#FEF08A"), DARK, 1.0)


def draw_rear_baby(d, turn=False):
    draw_kart_base(d, "#8B5CF6", "#38BDF8", turn=turn)
    suit = rgba("#60A5FA")
    skin = rgba("#FDE68A")
    hair = rgba("#92400E")
    hat = rgba("#38BDF8")
    pom = rgba("#F8FAFC")
    hx = 49.0 if turn else 48.0

    if turn:
        ell(d, hx + 10.0, 34.5, 4.4, 3.5, hat, DARK, 1.6)
    ell(d, hx - (2 if turn else 0), 33.5, 13.0, 7.8, suit, DARK, 2.0)
    ell(d, hx, 22.0, 12.2, 10.2, skin, DARK, 2.0)
    if turn:
        ell(d, hx + 9.5, 23.0, 3.4, 3.6, skin, DARK, 1.5)
    d.ellipse([S(hx - 12), S(16), S(hx + 11), S(29)], fill=hair)
    d.chord([S(hx - 13), S(7), S(hx + 13), S(28)], start=165, end=15, fill=hat, outline=DARK, width=max(1, S(2.1)))
    rrect(d, hx - 13, 21, hx + 13, 25.5, 2.5, rgba("#BAE6FD"), DARK, 1.8)
    ell(d, hx - (3.5 if turn else 0.0), 6.2, 4.4, 4.0, pom, DARK, 1.8)


def draw_rear_dobby(d, turn=False):
    draw_kart_base(d, "#F8FAFC", "#06B6D4", turn=turn, seat_hex="#E2E8F0", white_chassis=True)
    w_main = rgba("#F8FAFC")
    w_mid = rgba("#E2E8F0")
    w_hi = rgba("#FFFFFF")
    ear_skin = rgba("#E8C6A8")
    ear_fold = rgba("#C9A07E")
    cyan = rgba("#22D3EE")
    bumper = rgba("#334155")
    metal = rgba("#94A3B8")
    vent = rgba("#475569")
    hx = 49.0 if turn else 48.0

    # Front-facing googly eye domes integrated cleanly inside top horizon
    if not turn:
        ell(d, hx - 5.8, 17.0, 4.4, 3.6, w_hi, DARK, 1.8)
        ell(d, hx + 5.8, 17.0, 4.4, 3.6, w_hi, DARK, 1.8)
    else:
        ell(d, hx + 3.2, 17.8, 4.0, 3.2, w_hi, DARK, 1.7)
        ell(d, hx + 10.6, 18.2, 4.3, 3.9, w_hi, DARK, 1.8)
        ell(d, hx + 12.8, 18.3, 1.6, 2.0, rgba("#0F172A"), outline=None, width=0)

    # Floppy pointed Dobby house-elf ears seen from BEHIND
    if not turn:
        poly(d, [(33, 22), (14, 16), (32, 30)], ear_skin, DARK, 1.9)
        d.line([S(31), S(25), S(19), S(18)], fill=ear_fold, width=max(1, S(1.8)))
        poly(d, [(63, 22), (82, 16), (64, 30)], ear_skin, DARK, 1.9)
        d.line([S(65), S(25), S(77), S(18)], fill=ear_fold, width=max(1, S(1.8)))
    else:
        poly(d, [(33, 22), (13, 18), (32, 30)], ear_skin, DARK, 1.9)
        d.line([S(31), S(25), S(18), S(20)], fill=ear_fold, width=max(1, S(1.8)))
        poly(d, [(63, 21), (81, 15), (64, 28)], ear_skin, DARK, 1.9)
        d.line([S(65), S(24), S(76), S(17)], fill=ear_fold, width=max(1, S(1.8)))

    # White round robot vacuum body seen from behind + cyan top LED ring
    ell(d, hx, 27.5, 17.2, 13.0, w_main, DARK, 2.3)
    d.arc([S(hx - 14.2), S(16.0), S(hx + 14.2), S(32.0)], start=205, end=335, fill=w_hi, width=max(1, S(2.0)))
    led_x = hx + (2.0 if turn else 0.0)
    ell(d, led_x, 22.8, 8.8, 4.6, w_mid, DARK, 1.4)
    d.arc([S(led_x - 8.0), S(18.6), S(led_x + 8.0), S(27.0)], start=15, end=345, fill=cyan, width=max(1, S(2.2)))

    # Rear dark bumper, ventilation grill, and two metallic charging contacts
    d.arc([S(hx - 16.2), S(19.5), S(hx + 16.2), S(39.5)], start=16, end=164, fill=bumper, width=max(1, S(3.4)))
    vx = hx - (1.5 if turn else 0.0)
    rrect(d, vx - 6.5, 31.5, vx + 6.5, 35.8, 1.5, vent, DARK, 1.3)
    rrect(d, vx - 4.5, 32.8, vx - 2.0, 34.6, 0.6, metal, outline=None, width=0)
    rrect(d, vx + 2.0, 32.8, vx + 4.5, 34.6, 0.6, metal, outline=None, width=0)

    # Cute striped "Dobby is free!" sock fluttering on the rear-left
    rrect(d, 20, 33, 25, 43, 1.5, rgba("#F43F5E"), DARK, 1.4)
    rrect(d, 20, 36, 25, 38.5, 0.5, rgba("#38BDF8"), outline=None, width=0)
    rrect(d, 17, 40, 25, 45.5, 1.8, rgba("#FDE047"), DARK, 1.4)


def draw_rear_penguin(d, female=False, turn=False):
    kart_hex = "#14B8A6" if female else "#0EA5E9"
    trim_hex = "#FB7185" if female else "#FACC15"
    draw_kart_base(d, kart_hex, trim_hex, turn=turn)

    blk = rgba("#1E293B")
    blk_hi = rgba("#475569")
    hx = 49.0 if turn else 48.0

    ell(d, hx - 15.0, 33.5, 4.8, 7.2, blk, DARK, 1.9)
    if turn:
        ell(d, hx + 10.5, 34.0, 4.8, 3.6, blk, DARK, 1.7)
    else:
        ell(d, hx + 15.5, 33.5, 4.8, 7.2, blk, DARK, 1.9)
    ell(d, hx - (2 if turn else 0), 33.5, 13.2, 8.2, blk, DARK, 2.1)

    if turn:
        # Warm softly rounded penguin beak in 3/4 turn
        rrect(d, hx + 8.0, 18.2, hx + 19.0, 23.8, 2.6, rgba("#F97316"), DARK, 1.7)
    ell(d, hx, 18.8, 12.2, 11.0, blk, DARK, 2.2)
    if turn:
        d.arc([S(hx + 3.8), S(14.8), S(hx + 8.8), S(18.8)], start=15, end=165, fill=rgba("#F8FAFC"), width=max(1, S(1.6)))
    d.arc([S(hx - 8), S(9.8), S(hx + 8), S(20)], start=215, end=325, fill=blk_hi, width=max(1, S(2.0)))

    if not female:
        rrect(d, hx - 12.2, 16.0, hx + 12.2, 20.8, 1.8, rgba("#D97706"), DARK, 1.6)
        rrect(d, hx - (1.0 if turn else 3.0), 15.4, hx + (5.0 if turn else 3.0), 21.4, 1.2, rgba("#FDE047"), DARK, 1.4)
        if turn:
            ell(d, hx + 8.2, 17.8, 3.4, 3.0, rgba("#FDE047"), DARK, 1.5)
        d.rounded_rectangle([S(hx - 9), S(27.5), S(hx + 9), S(31)], radius=S(2), fill=rgba("#38BDF8"), outline=DARK, width=max(1, S(1.4)))
    else:
        bow = rgba("#F43F5E")
        bow_hi = rgba("#FDA4AF")
        bx = hx - (2 if turn else 0)
        poly(d, [(bx, 11), (bx - 10, 5), (bx - 10, 15)], bow, DARK, 1.8)
        poly(d, [(bx, 11), (bx + 10, 5), (bx + 10, 15)], bow, DARK, 1.8)
        ell(d, bx, 11, 3.2, 2.8, bow_hi, DARK, 1.6)
        d.rounded_rectangle([S(hx - 10), S(26.8), S(hx + 10), S(30.8)], radius=S(2), fill=bow, outline=DARK, width=max(1, S(1.5)))
        if turn:
            poly(d, [(hx - 5, 30), (hx - 16, 40), (hx - 10, 42)], bow, DARK, 1.5)
            poly(d, [(hx - 1, 30), (hx - 9, 41), (hx - 3, 42)], bow_hi, DARK, 1.5)
        else:
            poly(d, [(hx - 3, 30), (hx - 8, 41), (hx - 2, 41)], bow, DARK, 1.5)
            poly(d, [(hx + 2, 30), (hx + 8, 40), (hx + 3, 41)], bow_hi, DARK, 1.5)


def render_kart(filename, draw_fn):
    w, h = 96, 80
    img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    draw_fn(d)
    out = img.resize((w, h), Image.Resampling.LANCZOS)
    out.save(SPR_DIR / filename, "PNG")
    return out


def render_tree():
    w, h = 78, 92
    img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([S(20), S(80), S(58), S(89)], fill=(15, 23, 42, 100))
    rrect(d, 31, 52, 47, 85, 3, rgba("#78350F"), DARK, 2.2)
    ell(d, 39, 47, 28, 19, rgba("#15803D"), DARK, 2.2)
    ell(d, 25, 42, 14, 13, rgba("#16A34A"), DARK, 2.0)
    ell(d, 53, 42, 14, 13, rgba("#16A34A"), DARK, 2.0)
    ell(d, 39, 28, 22, 18, rgba("#22C55E"), DARK, 2.2)
    ell(d, 39, 17, 14, 12, rgba("#4ADE80"), DARK, 2.0)
    out = img.resize((w, h), Image.Resampling.LANCZOS)
    out.save(SPR_DIR / "tree.png", "PNG")
    return out


def render_tires():
    w, h = 68, 64
    img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([S(6), S(52), S(62), S(61)], fill=(15, 23, 42, 105))
    rrect(d, 5, 36, 33, 56, 7, rgba("#EF4444"), DARK, 2.2)
    rrect(d, 35, 36, 63, 56, 7, rgba("#F8FAFC"), DARK, 2.2)
    rrect(d, 19, 18, 49, 39, 7, rgba("#DC2626"), DARK, 2.2)
    for cx, cy, col in [(19, 46, "#FCA5A5"), (49, 46, "#CBD5E1"), (34, 28.5, "#FCA5A5")]:
        ell(d, cx, cy, 5.5, 4.5, rgba(col), DARK, 1.5)
    out = img.resize((w, h), Image.Resampling.LANCZOS)
    out.save(SPR_DIR / "tires.png", "PNG")
    return out


def render_itembox():
    w, h = 54, 54
    img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rrect(d, 6, 6, 48, 48, 9, rgba("#F59E0B"), DARK, 2.4)
    rrect(d, 10, 10, 44, 44, 6, rgba("#EC4899"), rgba("#FEF08A"), 1.8)
    d.polygon([tuple(S(v) for v in p) for p in [(12, 12), (40, 12), (26, 27), (12, 27)]], fill=(255, 255, 255, 70))
    pts_q = [(21, 20), (23, 16), (29, 15), (33, 18), (33, 23), (27, 27), (27, 31)]
    d.line([tuple(S(v) for v in p) for p in pts_q], fill=DARK, width=S(6.5), joint="curve")
    d.line([tuple(S(v) for v in p) for p in pts_q], fill=rgba("#FEF9C3"), width=S(3.8), joint="curve")
    ell(d, 27, 37.5, 2.7, 2.7, rgba("#FEF9C3"), DARK, 1.5)
    out = img.resize((w, h), Image.Resampling.LANCZOS)
    out.save(SPR_DIR / "itembox.png", "PNG")
    return out


def render_flag():
    w, h = 48, 78
    img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([S(8), S(68), S(26), S(75)], fill=(15, 23, 42, 100))
    rrect(d, 13, 10, 19, 71, 2.5, rgba("#CBD5E1"), DARK, 1.8)
    ell(d, 16, 8, 4.2, 4.2, rgba("#FACC15"), DARK, 1.8)
    poly(d, [(18, 12), (43, 18), (38, 25), (43, 33), (18, 37)], rgba("#F97316"), DARK, 2.0)
    d.rectangle([S(19.5), S(14.5), S(24.5), S(20)], fill=rgba("#F8FAFC"))
    d.rectangle([S(24.5), S(14.5), S(29.5), S(20)], fill=rgba("#0F172A"))
    d.rectangle([S(19.5), S(20), S(24.5), S(25.5)], fill=rgba("#0F172A"))
    d.rectangle([S(24.5), S(20), S(29.5), S(25.5)], fill=rgba("#F8FAFC"))
    d.rectangle([S(19.5), S(25.5), S(24.5), S(31)], fill=rgba("#F8FAFC"))
    d.rectangle([S(24.5), S(25.5), S(29.5), S(31)], fill=rgba("#0F172A"))
    d.line([S(31), S(24), S(39), S(24)], fill=rgba("#FDE047"), width=max(1, S(3.0)))
    out = img.resize((w, h), Image.Resampling.LANCZOS)
    out.save(SPR_DIR / "flag.png", "PNG")
    return out


def render_bush():
    w, h = 74, 50
    img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([S(8), S(38), S(66), S(47)], fill=(15, 23, 42, 100))
    ell(d, 21, 30, 15, 13, rgba("#15803D"), DARK, 2.0)
    ell(d, 53, 30, 15, 13, rgba("#15803D"), DARK, 2.0)
    ell(d, 37, 25, 21, 17, rgba("#22C55E"), DARK, 2.2)
    ell(d, 35, 17, 13, 10, rgba("#4ADE80"), outline=None, width=0)
    for fx, fy, fcol in [(20, 27, "#F472B6"), (38, 18, "#FACC15"), (50, 28, "#FB7185"), (31, 31, "#FEF08A")]:
        ell(d, fx, fy, 4.0, 3.8, rgba(fcol), DARK, 1.4)
        ell(d, fx, fy, 1.5, 1.5, rgba("#FFFFFF"), outline=None, width=0)
    out = img.resize((w, h), Image.Resampling.LANCZOS)
    out.save(SPR_DIR / "bush.png", "PNG")
    return out


def render_icon(lola_img):
    w, h = 92, 92
    img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for y in range(h * SS):
        t = y / (h * SS - 1)
        col = mix(rgba("#F97316"), rgba("#0284C7"), t)
        d.line([(0, y), (w * SS, y)], fill=col)
    mask = Image.new("L", (w * SS, h * SS), 0)
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle([0, 0, w * SS - 1, h * SS - 1], radius=S(18), fill=255)
    img.putalpha(mask)
    d.ellipse([S(-18), S(56), S(110), S(120)], fill=rgba("#334155"), outline=rgba("#F8FAFC"), width=S(2.5))
    for i in range(9):
        col = rgba("#F8FAFC") if i % 2 == 0 else rgba("#0F172A")
        d.rectangle([S(6 + i * 9), S(4), S(15 + i * 9), S(11)], fill=col)
    out = img.resize((w, h), Image.Resampling.LANCZOS)
    lola_small = lola_img.resize((76, 63), Image.Resampling.LANCZOS)
    out.alpha_composite(lola_small, (8, 22))
    out.save(OUT_DIR / "icon.png", "PNG")
    return out


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    SPR_DIR.mkdir(parents=True, exist_ok=True)

    # Real-color Lola: cool grey-taupe (#8D867B), jet-black tabby swirls (#1E1D1C),
    # snow-white neck ruff & cheeks (white_ruff=True), dark charcoal tail (#4A4640)
    specs = [
        ("Lola",          "kart_lola.png",     "kart_lola_turn.png",
         lambda d, t: draw_rear_cat(d, "#8D867B", "#1E1D1C", "#FB7185", "#EC4899", "#FDE047", turn=t, big=False, white_ruff=True, tail_hex="#4A4640", pink_ear_edge=True)),
        ("Mr. Snuggles",  "kart_snuggles.png", "kart_snuggles_turn.png",
         lambda d, t: draw_rear_cat(d, "#94A3B8", "#334155", "#38BDF8", "#2563EB", "#FDE047", turn=t, big=True, white_ruff=True, tail_hex="#64748B")),
        ("Fuchs",         "kart_fox.png",      "kart_fox_turn.png",      draw_rear_fox),
        ("Entenkueken",   "kart_duck.png",     "kart_duck_turn.png",     draw_rear_duck),
        ("Oranger Kater", "kart_orange.png",   "kart_orange_turn.png",
         lambda d, t: draw_rear_cat(d, "#F97316", "#9A3412", "#FACC15", "#DC2626", "#F8FAFC", turn=t, big=False)),
        ("Baby",          "kart_baby.png",     "kart_baby_turn.png",     draw_rear_baby),
        ("Dobby",         "kart_dobby.png",    "kart_dobby_turn.png",    draw_rear_dobby),
        ("Herr Pinguin",  "kart_peng_m.png",   "kart_peng_m_turn.png",   lambda d, t: draw_rear_penguin(d, female=False, turn=t)),
        ("Frau Pinguin",  "kart_peng_f.png",   "kart_peng_f_turn.png",   lambda d, t: draw_rear_penguin(d, female=True, turn=t)),
    ]

    preview_tiles = []
    lola_turn_im = None
    for label, fn_s, fn_t, fn in specs:
        im_s = render_kart(fn_s, lambda d, f=fn: f(d, False))
        im_t = render_kart(fn_t, lambda d, f=fn: f(d, True))
        if label == "Lola":
            lola_turn_im = im_t
        preview_tiles.append((label + " (Gerade)", im_s))
        preview_tiles.append((label + " (Rechtskurve)", im_t))

    tree_img = render_tree()
    tires_img = render_tires()
    box_img = render_itembox()
    flag_img = render_flag()
    bush_img = render_bush()
    icon_img = render_icon(lola_turn_im)

    preview_tiles.extend([
        ("Baum", tree_img),
        ("Reifen", tires_img),
        ("Item-Box", box_img),
        ("Fahne", flag_img),
        ("Blumenbusch", bush_img),
        ("Icon (Lola neu)", icon_img),
    ])

    cols = 4
    rows = (len(preview_tiles) + cols - 1) // cols
    cw, ch = 172, 134
    sheet = Image.new("RGBA", (cols * cw, rows * ch), (30, 41, 59, 255))
    sd = ImageDraw.Draw(sheet)
    for idx, (label, im) in enumerate(preview_tiles):
        r, c = divmod(idx, cols)
        ox, oy = c * cw, r * ch
        sd.rounded_rectangle([ox + 5, oy + 5, ox + cw - 5, oy + ch - 5], radius=12, fill=(51, 65, 85, 255), outline=(100, 116, 139, 255), width=2)
        sheet.alpha_composite(im, (ox + (cw - im.width) // 2, oy + 10 + (94 - im.height) // 2))
        sd.text((ox + 12, oy + ch - 22), label, fill=(248, 250, 252, 255))

    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(PREVIEW_PATH, "PNG")
    print(f"Generated {len(preview_tiles)} sprites/tiles in {OUT_DIR} -> {PREVIEW_PATH}")


if __name__ == "__main__":
    main()
