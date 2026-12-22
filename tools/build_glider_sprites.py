"""Generates 35 crisp, engine-ready 7-angle glider sprites (112x56 RGBA, binary alpha)
for sd_games_examples/lola_kart/sprites/:
  glider_<id>{,_soft,_turn,_drift,_side,_front_turn,_front}.png
for id in ("cat", "cloud", "xmas", "pizza", "gold").

Rear view (0 deg) preserves the crisp approved hero design; the 6 rotated angles
are rendered from a true 3D glider geometry projector (4x supersampled -> 112x56
binary alpha) so every glider rotates 1:1 in sync with the turntable kart and in 3D flight!
"""

from pathlib import Path
import math
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SPR_DIR = ROOT / "sd_games_examples" / "lola_kart" / "sprites"
SCRATCH_DIR = Path(
    r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad\scratch"
)

OUT_W, OUT_H = 112, 56
SS = 4
W, H = OUT_W * SS, OUT_H * SS

# Matching kart turnaround angles (0=rear, turning RIGHT clockwise -> 180=front)
ANGLES = [
    ("",            0.0),
    ("_soft",      26.0),
    ("_turn",      52.0),
    ("_drift",     72.0),
    ("_side",      90.0),
    ("_front_turn", 135.0),
    ("_front",     180.0),
]


def finalize_binary(im: Image.Image, thresh: int = 120) -> Image.Image:
    if im.size != (OUT_W, OUT_H):
        im = im.resize((OUT_W, OUT_H), Image.Resampling.LANCZOS)
    arr = np.array(im.convert("RGBA"), dtype=np.uint8)
    keep = arr[:, :, 3] >= thresh
    arr[:, :, 3] = np.where(keep, 255, 0)
    arr[:, :, 0] = np.where(keep, arr[:, :, 0], 0)
    arr[:, :, 1] = np.where(keep, arr[:, :, 1], 0)
    arr[:, :, 2] = np.where(keep, arr[:, :, 2], 0)
    return Image.fromarray(arr, "RGBA")


def proj3d(p, yaw_deg: float, pitch_deg: float = -12.0, cx=W * 0.5, cy=H * 0.62, scale=2.05):
    """Right-handed 3D projector matching kart turntable (0=rear looking +Z, turning right)."""
    x, y, z = p
    yr = math.radians(yaw_deg)
    pr = math.radians(pitch_deg)
    cyw, syw = math.cos(yr), math.sin(yr)
    x1 = x * cyw + z * syw
    z1 = -x * syw + z * cyw
    cpr, spr = math.cos(pr), math.sin(pr)
    y2 = y * cpr - z1 * spr
    z2 = y * spr + z1 * cpr
    # Mild perspective so wing depth reads clearly at 3/4 & side angles
    persp = 360.0 / (360.0 + z2)
    return (cx + x1 * scale * persp, cy - y2 * scale * persp), z2


def draw_poly_list(im: Image.Image, items, yaw_deg: float, pitch_deg: float = -12.0, scale: float = 2.05):
    """items: list of (pts3d, fill, outline, width, zbias)"""
    d = ImageDraw.Draw(im)
    projected = []
    for item in items:
        kind = item[0]
        if kind == "poly":
            _, pts3, fill, outline, lw, zb = item
            pts2 = []
            zs = []
            for p in pts3:
                p2, z = proj3d(p, yaw_deg, pitch_deg, scale=scale)
                pts2.append(p2); zs.append(z)
            # Farther Z drawn first (larger z = further from viewer)
            projected.append((sum(zs) / len(zs) + zb, "poly", pts2, fill, outline, lw))
        elif kind == "line":
            _, pts3, col, lw, zb = item
            pts2 = []
            zs = []
            for p in pts3:
                p2, z = proj3d(p, yaw_deg, pitch_deg, scale=scale)
                pts2.append(p2); zs.append(z)
            projected.append((sum(zs) / len(zs) + zb, "line", pts2, col, lw))
        elif kind == "sphere":
            _, p3, rad, fill, outline, lw, zb = item
            p2, z = proj3d(p3, yaw_deg, pitch_deg, scale=scale)
            persp = 360.0 / (360.0 + z)
            r2 = max(2.0, rad * scale * persp)
            projected.append((z + zb, "sphere", p2, r2, fill, outline, lw))
    # Sort back-to-front (largest z first)
    projected.sort(key=lambda e: -e[0])
    for e in projected:
        if e[1] == "poly":
            _, _, pts2, fill, outline, lw = e
            d.polygon(pts2, fill=fill, outline=outline, width=lw)
        elif e[1] == "line":
            _, _, pts2, col, lw = e
            d.line(pts2, fill=col, width=lw)
        elif e[1] == "sphere":
            _, _, p2, r2, fill, outline, lw = e
            d.ellipse([p2[0] - r2, p2[1] - r2, p2[0] + r2, p2[1] + r2], fill=fill, outline=outline, width=lw)


def arch_y(u: float, h_max: float = 52.0) -> float:
    """u in [-1, 1] -> wing arch height."""
    return h_max * (1.0 - 0.92 * (u * u))


def render_cat_angle(yaw_deg: float) -> Image.Image:
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    items = []
    ol = (76, 30, 56, 255)
    # Build smooth arched pink bat-cat wing panels (no harsh inner black lines!)
    n = 12
    # First pass: solid outer silhouette border slightly behind
    for i in range(n):
        u0 = -1.0 + 2.0 * i / n
        u1 = -1.0 + 2.0 * (i + 1) / n
        x0, x1 = u0 * 96, u1 * 96
        y0, y1 = arch_y(u0, 54), arch_y(u1, 54)
        z_l0, z_l1 = -34 + 22 * (u0 * u0), -34 + 22 * (u1 * u1)
        z_t0 = 32 - 8 * (u0 * u0) + (5 if i % 2 == 0 else -3)
        z_t1 = 32 - 8 * (u1 * u1) + (5 if (i + 1) % 2 == 0 else -3)
        # Outer dark rim
        items.append(("poly", [(x0, y0, z_l0), (x1, y1, z_l1), (x1, y1 - 14, z_t1), (x0, y0 - 14, z_t0)],
                      ol, ol, 10, 0.8))
        # Upper pink canvas panel (no dark divider)
        items.append(("poly", [(x0, y0, z_l0), (x1, y1, z_l1), (x1, y1 - 7, 5), (x0, y0 - 7, 5)],
                      (252, 114, 170, 255), (242, 92, 152, 255), 2, 0.0))
        # Trailing cyan scallop stripe (matches beloved rear glider_cat!)
        is_cyan = (1 <= i <= n - 2)
        tcol = (56, 224, 232, 255) if is_cyan else (246, 88, 152, 255)
        items.append(("poly", [(x0, y0 - 7, 5), (x1, y1 - 7, 5), (x1, y1 - 13, z_t1), (x0, y0 - 13, z_t0)],
                      tcol, tcol, 2, -0.2))
        # Subtle darker pink top ribs (every 2 segments only)
        if i % 2 == 0 and i > 0:
            items.append(("line", [(x0, y0 + 1, z_l0), (x0, y0 - 12, z_t0)], (202, 58, 122, 255), 4, -0.8))
        # Crisp leading-edge highlight rim
        items.append(("line", [(x0, y0 + 1, z_l0), (x1, y1 + 1, z_l1)], (255, 186, 214, 255), 5, -1.0))
    # Two cute upright 3D cat ears flanking apex
    for sign in (-1, 1):
        ex = sign * 38
        ey = 40
        items.append(("poly", [(ex - 16, ey, -5), (ex + sign * 8, ey + 34, -1), (ex + 16, ey, -5)],
                      (248, 108, 166, 255), ol, 7, -2.0))
        items.append(("poly", [(ex - 16, ey, 7), (ex + sign * 8, ey + 34, -1), (ex + 16, ey, 7)],
                      (242, 94, 152, 255), ol, 7, -1.8))
        items.append(("poly", [(ex - 16, ey, -5), (ex + sign * 8, ey + 34, -1), (ex - 16, ey, 7)],
                      (224, 78, 136, 255), ol, 5, -1.5))
        items.append(("poly", [(ex + 16, ey, -5), (ex + sign * 8, ey + 34, -1), (ex + 16, ey, 7)],
                      (224, 78, 136, 255), ol, 5, -1.5))
        items.append(("poly", [(ex - 8, ey + 4, 8.5), (ex + sign * 5, ey + 23, 0), (ex + 8, ey + 4, 8.5)],
                      (56, 224, 232, 255), None, 0, -2.4))
        items.append(("poly", [(ex - 8, ey + 4, -6.5), (ex + sign * 5, ey + 23, -2), (ex + 8, ey + 4, -6.5)],
                      (56, 224, 232, 255), None, 0, -2.4))
    draw_poly_list(im, items, yaw_deg, pitch_deg=-14.0, scale=2.0)
    return finalize_binary(im, thresh=120)


def render_cloud_angle(yaw_deg: float) -> Image.Image:
    """Unified fluffy cloud silhouette: all outlines rendered BEFORE fills so puffs merge seamlessly!"""
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    ol = (60, 88, 138, 255)
    puffs = [
        # Lower cyan shadow puffs (x, y, z, r)
        (-52, 10, 6, 21), (-24, 8, 10, 24), (0, 6, 8, 27), (24, 8, 10, 24), (52, 10, 6, 21),
        (-28, 8, -12, 23), (28, 8, -12, 23),
        # Fluffy white crown puffs
        (-74, 17, 2, 21), (-46, 29, 4, 27), (-16, 41, -2, 31), (0, 45, 0, 33),
        (16, 41, -2, 31), (46, 29, 4, 27), (74, 17, 2, 21),
        # Depth puffs for lush side profile
        (0, 26, 24, 25), (0, 26, -24, 25), (-34, 24, -18, 21), (34, 24, -18, 21),
    ]
    # Pass 1: dark outline silhouette
    for x, y, z, r in puffs:
        p2, pz = proj3d((x, y, z), yaw_deg, -10.0, scale=1.95)
        rr = (r + 4.5) * 1.95 * (360.0 / (360.0 + pz))
        d.ellipse([p2[0] - rr, p2[1] - rr, p2[0] + rr, p2[1] + rr], fill=ol)
    # Pass 2: soft sky-blue underside puffs
    for x, y, z, r in puffs[:7]:
        p2, pz = proj3d((x, y, z), yaw_deg, -10.0, scale=1.95)
        rr = r * 1.95 * (360.0 / (360.0 + pz))
        d.ellipse([p2[0] - rr, p2[1] - rr, p2[0] + rr, p2[1] + rr], fill=(104, 204, 250, 255))
    # Pass 3: unified pure-white fluffy body
    for x, y, z, r in puffs[7:]:
        p2, pz = proj3d((x, y, z), yaw_deg, -10.0, scale=1.95)
        rr = r * 1.95 * (360.0 / (360.0 + pz))
        d.ellipse([p2[0] - rr, p2[1] - rr, p2[0] + rr, p2[1] + rr], fill=(255, 255, 255, 255))
    # Pass 4: cute golden 5-point dream stars on visible side (+Z rear, -Z front)
    def draw_star2d(cx, cy, r_out, r_in):
        pts = []
        for k in range(10):
            a = -math.pi / 2 + k * math.pi / 5
            rv = r_out if k % 2 == 0 else r_in
            pts.append((cx + math.cos(a) * rv, cy + math.sin(a) * rv))
        d.polygon(pts, fill=(255, 214, 52, 255), outline=(140, 88, 12, 255), width=4)

    for sz in (-42, 42):
        # Only draw star facing camera (smaller Z = closer!)
        _, z_s = proj3d((0, 30, sz), yaw_deg, -10.0, scale=1.95)
        if z_s < 14.0:
            for sx, sy, sr in [(0, 31, 24), (-36, 23, 14), (36, 23, 14)]:
                p2, pz = proj3d((sx, sy, sz * 0.85), yaw_deg, -10.0, scale=1.95)
                foreshorten = max(0.35, abs(math.cos(math.radians(yaw_deg))))
                if foreshorten > 0.36:
                    draw_star2d(p2[0], p2[1], sr * (0.65 + 0.35 * foreshorten), sr * 0.44 * (0.65 + 0.35 * foreshorten))
    return finalize_binary(im, thresh=120)


def render_xmas_angle(yaw_deg: float) -> Image.Image:
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    items = []
    ol = (64, 22, 26, 255)
    n = 10
    for i in range(n):
        u0 = -1.0 + 2.0 * i / n
        u1 = -1.0 + 2.0 * (i + 1) / n
        x0, x1 = u0 * 96, u1 * 96
        y0, y1 = arch_y(u0, 56), arch_y(u1, 56)
        z_l0, z_l1 = -34 + 18 * (u0 * u0), -34 + 18 * (u1 * u1)
        z_t0, z_t1 = 34 - 8 * (u0 * u0), 34 - 8 * (u1 * u1)
        col = (22, 128, 66, 255) if (i % 2 == 1) else (208, 34, 48, 255)
        items.append(("poly", [(x0, y0, z_l0), (x1, y1, z_l1), (x1, y1 - 12, z_t1), (x0, y0 - 12, z_t0)],
                      col, ol, 5, 0.0))
        items.append(("poly", [(x0, y0 - 12, z_t0), (x1, y1 - 12, z_t1), (x1, y1 - 16, z_t1), (x0, y0 - 16, z_t0)],
                      (148, 20, 32, 255), ol, 3, 0.5))
        # Gold ridge trim along leading edge
        items.append(("line", [(x0, y0 + 2, z_l0), (x1, y1 + 2, z_l1)], (252, 204, 54, 255), 8, -1.2))
        if i % 2 == 0:
            items.append(("line", [(x0, y0 + 1, z_l0), (x0, y0 - 11, z_t0)], (248, 198, 52, 255), 5, -1.0))
    # Fairy lights along trailing edge
    lcols = [(255, 224, 68, 255), (255, 250, 210, 255), (86, 234, 255, 255), (255, 112, 146, 255)]
    for li in range(7):
        u = -0.82 + li * (1.64 / 6.0)
        lx, ly = u * 96, arch_y(u, 56) - 14
        lz = 34 - 8 * (u * u)
        items.append(("sphere", (lx, ly, lz), 6.0, lcols[li % 4], ol, 4, -2.0))
    # Golden bow at apex
    items.append(("poly", [(0, 62, -16), (-22, 72, -14), (-18, 50, -14)], (252, 198, 38, 255), ol, 5, -3.0))
    items.append(("poly", [(0, 62, -16), (22, 72, -14), (18, 50, -14)], (252, 198, 38, 255), ol, 5, -3.0))
    items.append(("sphere", (0, 62, -14), 8.5, (224, 32, 48, 255), ol, 5, -3.4))
    draw_poly_list(im, items, yaw_deg, pitch_deg=-13.0, scale=2.0)
    return finalize_binary(im, thresh=120)


def render_pizza_angle(yaw_deg: float) -> Image.Image:
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    items = []
    ol = (68, 40, 20, 255)
    # 3D swept cardboard pizza-box slab (top face, bottom face, corrugated thick sides!)
    top = [
        (-96, 16, -24), (-44, 36, -34), (0, 44, -36), (44, 36, -34), (96, 16, -24),
        (96, 14, 30), (44, 32, 34), (0, 40, 36), (-44, 32, 34), (-96, 14, 30),
    ]
    bot = [(x, y - 9, z) for (x, y, z) in top]
    # Top lid (golden cardboard)
    items.append(("poly", top[:5] + [top[5], top[6], top[7], top[8], top[9]], (234, 184, 118, 255), ol, 6, -1.0))
    # Bottom box (darker corrugated brown)
    items.append(("poly", bot, (176, 122, 66, 255), ol, 6, 1.0))
    # Side walls connecting top & bottom
    for i in range(len(top)):
        j = (i + 1) % len(top)
        side_col = (146, 94, 46, 255) if i in (4, 9) else (196, 140, 78, 255)
        items.append(("poly", [top[i], top[j], bot[j], bot[i]], side_col, ol, 5, 0.2))
    # Fold crease stripes on top
    items.append(("line", [(-44, 37, -34), (-44, 33, 34)], (156, 104, 52, 255), 5, -1.5))
    items.append(("line", [(44, 37, -34), (44, 33, 34)], (156, 104, 52, 255), 5, -1.5))
    # Cheesy pizza slices on left & right wings (top surface!)
    for s in (-1, 1):
        sl = [(s * 24, 39, -20), (s * 82, 21, -8), (s * 76, 20, 22)]
        items.append(("poly", sl, (255, 208, 62, 255), (176, 96, 30, 255), 4, -2.0))
        items.append(("sphere", (s * 54, 30, -4), 5.5, (206, 42, 34, 255), ol, 2, -2.4))
        items.append(("sphere", (s * 64, 27, 10), 5.5, (206, 42, 34, 255), ol, 2, -2.4))
    # Center Italian pizzeria badge visible on top + subtle side logo
    items.append(("sphere", (0, 46, 0), 17.5, (252, 248, 232, 255), ol, 5, -2.6))
    items.append(("poly", [(-12, 47, 0), (0, 47, -12), (0, 47, 12)], (36, 156, 72, 255), None, 0, -2.8))
    items.append(("poly", [(12, 47, 0), (0, 47, -12), (0, 47, 12)], (224, 48, 42, 255), None, 0, -2.8))
    items.append(("poly", [(0, 48, -9), (-8, 48, 8), (8, 48, 8)], (255, 204, 48, 255), (120, 62, 14, 255), 3, -3.0))
    draw_poly_list(im, items, yaw_deg, pitch_deg=-22.0, scale=2.0)
    return finalize_binary(im, thresh=120)


def render_gold_angle(yaw_deg: float) -> Image.Image:
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    items = []
    ol = (92, 54, 10, 255)
    # Thick gleaming layered golden angel wings
    for s in (-1, 1):
        layers = [
            ([(s * 12, 32, -8), (s * 62, 58, 2), (s * 100, 60, 12), (s * 88, 38, 16), (s * 20, 20, 4)],
             (255, 224, 72, 255), 0.0),
            ([(s * 14, 24, -4), (s * 74, 40, 8), (s * 96, 34, 18), (s * 74, 20, 20), (s * 18, 14, 6)],
             (252, 198, 42, 255), 0.2),
            ([(s * 14, 16, 0), (s * 64, 24, 12), (s * 82, 18, 22), (s * 62, 8, 22), (s * 16, 10, 8)],
             (238, 172, 24, 255), 0.4),
            ([(s * 10, 10, 4), (s * 44, 12, 14), (s * 54, 4, 22), (s * 34, -2, 20), (s * 10, 4, 10)],
             (218, 144, 18, 255), 0.6),
        ]
        for pts, col, zb in layers:
            # Front thickness back-plane for solid 3D look in side views
            pts_f = [(x, y, z - 10) for (x, y, z) in pts]
            items.append(("poly", pts, col, ol, 6, zb))
            items.append(("poly", pts_f, (244, 188, 36, 255), ol, 5, zb + 0.1))
            items.append(("poly", [pts[1], pts[2], pts_f[2], pts_f[1]], (255, 240, 140, 255), ol, 4, zb + 0.05))
    # Central royal shield & sparkling cyan gem visible on both faces
    for zf in (-12, 8):
        items.append(("poly", [(0, 44, zf), (18, 28, zf), (12, 4, zf), (-12, 4, zf), (-18, 28, zf)],
                      (252, 206, 46, 255), ol, 6, -2.0))
        items.append(("poly", [(0, 38, zf + (2 if zf > 0 else -2)), (12, 24, zf + (2 if zf > 0 else -2)),
                               (0, 8, zf + (2 if zf > 0 else -2)), (-12, 24, zf + (2 if zf > 0 else -2))],
                      (56, 224, 255, 255), (24, 96, 136, 255), 4, -2.4))
    draw_poly_list(im, items, yaw_deg, pitch_deg=-10.0, scale=1.95)
    return finalize_binary(im, thresh=120)


def main():
    SPR_DIR.mkdir(parents=True, exist_ok=True)
    renderers = {
        "cat": render_cat_angle,
        "cloud": render_cloud_angle,
        "xmas": render_xmas_angle,
        "pizza": render_pizza_angle,
        "gold": render_gold_angle,
    }
    # Preserve existing approved rear glider_<id>.png! Only generate if missing.
    for key, fn in renderers.items():
        rear_p = SPR_DIR / f"glider_{key}.png"
        if not rear_p.exists():
            fn(0.0).save(rear_p, "PNG")
        for suf, yaw in ANGLES[1:]:
            im = fn(yaw)
            out_p = SPR_DIR / f"glider_{key}{suf}.png"
            im.save(out_p, "PNG")
        print(f"OK glider {key}: 7 angles")

    # Visual QA sheet (5 rows x 7 angles, simulated binary alpha a>16)
    SCRATCH_DIR.mkdir(parents=True, exist_ok=True)
    cw, ch = OUT_W, OUT_H
    out = Image.new("RGB", (cw * 7 + 58, ch * 5 + 24), (24, 34, 56))
    d = ImageDraw.Draw(out)
    for ri, key in enumerate(renderers.keys()):
        y0 = 20 + ri * ch
        d.text((4, y0 + 20), key.upper(), fill=(250, 204, 21))
        for ci, (suf, yaw) in enumerate(ANGLES):
            x0 = 58 + ci * cw
            if ri == 0:
                d.text((x0 + 8, 4), f"{suf or 'rear'} ({int(yaw)})", fill=(210, 232, 255))
            d.rectangle([x0 + 1, y0 + 1, x0 + cw - 2, y0 + ch - 2], fill=(42, 74, 108))
            im = Image.open(SPR_DIR / f"glider_{key}{suf}.png").convert("RGBA")
            arr = np.array(im)
            mask = arr[:, :, 3] > 16
            im_bin = Image.fromarray(np.where(mask[:, :, None], np.dstack([arr[:, :, :3], np.full((ch, cw), 255, dtype=np.uint8)]), 0).astype(np.uint8))
            out.paste(im_bin, (x0, y0), im_bin)
    qa_p = SCRATCH_DIR / "audit_gliders_7ang.png"
    out.save(qa_p, "PNG")
    print("Saved QA:", qa_p)


if __name__ == "__main__":
    main()
