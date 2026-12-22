#!/usr/bin/env python3
"""Build all upgraded assets for Track 7 (Katzen-Supermarkt):
- 4 clean binary-alpha 96x96 prop sprites from AI-generated raw magenta-key images
- 6 crisp 32x32 tiled RGB textures (<= 48 palette colors each, ready for r3d.load_tex)
- 8 crisp opaque RGB wall/banner signs (German lettering + illustrated badges)
- Contact sheet audit_sm_assets.png in the scratch directory
"""
import argparse
import math
import os
import sys
from collections import deque
from PIL import Image, ImageDraw, ImageFont

OUT_DIR = r"C:\Users\Lenovo\Documents\PlatformIO\Lela\sd_games_examples\lola_kart\sprites"
AUDIT_PATH = r"C:\Users\Lenovo\.gemini\antigravity\brain\a2a7204a-d105-47ca-9a8c-5f2e53a3edad\scratch\audit_sm_assets.png"


def get_font(size, bold=True):
    candidates = [
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\segoeuib.ttf" if bold else r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\calibrib.ttf" if bold else r"C:\Windows\Fonts\calibri.ttf",
        r"C:\Windows\Fonts\verdanab.ttf",
    ]
    for p in candidates:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def fit_font(draw, text, max_w, start_sz, min_sz=8):
    sz = start_sz
    while sz >= min_sz:
        f = get_font(sz, bold=True)
        bb = draw.textbbox((0, 0), text, font=f)
        if (bb[2] - bb[0]) <= max_w:
            return f
        sz -= 1
    return get_font(min_sz, bold=True)


def draw_centered_text(draw, cx, cy, text, font, fill, shadow=None, stroke_w=0, stroke_fill=(0, 0, 0)):
    bb = draw.textbbox((0, 0), text, font=font, stroke_width=stroke_w)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    x = cx - tw // 2 - bb[0]
    y = cy - th // 2 - bb[1]
    if shadow is not None:
        draw.text((x + 1, y + 1), text, font=font, fill=shadow)
    draw.text((x, y), text, font=font, fill=fill, stroke_width=stroke_w, stroke_fill=stroke_fill)


def draw_paw(draw, cx, cy, r, fill, outline=None):
    # Main pad
    draw.ellipse([cx - r, cy - r * 0.4, cx + r, cy + r * 0.95], fill=fill, outline=outline)
    # 3 toes
    toes = [(-r * 0.95, -r * 0.72, r * 0.42), (0, -r * 1.05, r * 0.46), (r * 0.95, -r * 0.72, r * 0.42)]
    for dx, dy, tr in toes:
        draw.ellipse([cx + dx - tr, cy + dy - tr, cx + dx + tr, cy + dy + tr], fill=fill, outline=outline)


def draw_salmon(draw, cx, cy, length, h, angle_flip=False):
    # Simple bold cute cartoon salmon facing right (or left if angle_flip)
    s = -1 if angle_flip else 1
    # Tail fin
    tx = cx - s * (length * 0.46)
    tail = [
        (tx, cy),
        (tx - s * (h * 0.65), cy - h * 0.55),
        (tx - s * (h * 0.35), cy),
        (tx - s * (h * 0.65), cy + h * 0.55),
    ]
    draw.polygon(tail, fill=(250, 128, 114), outline=(28, 42, 66))
    # Body
    draw.ellipse([cx - length * 0.46, cy - h * 0.48, cx + length * 0.46, cy + h * 0.48],
                 fill=(136, 198, 224), outline=(28, 42, 66), width=2)
    # Pink belly stripe
    draw.arc([cx - length * 0.38, cy - h * 0.10, cx + length * 0.38, cy + h * 0.42],
             0 if s == 1 else 0, 180, fill=(255, 168, 168), width=max(2, int(h * 0.22)))
    # Top fin
    dfin = [
        (cx - s * length * 0.12, cy - h * 0.42),
        (cx + s * length * 0.08, cy - h * 0.78),
        (cx + s * length * 0.20, cy - h * 0.40),
    ]
    draw.polygon(dfin, fill=(96, 162, 198), outline=(28, 42, 66))
    # Eye
    ex = cx + s * (length * 0.28)
    ey = cy - h * 0.12
    er = max(2, int(h * 0.13))
    draw.ellipse([ex - er, ey - er, ex + er, ey + er], fill=(255, 255, 255), outline=(28, 42, 66))
    draw.ellipse([ex - er // 2, ey - er // 2, ex + er // 2 + 1, ey + er // 2 + 1], fill=(18, 24, 38))


def draw_milk_bottle(draw, cx, cy, w, h):
    # Neck & cap
    nw = w * 0.46
    draw.rectangle([cx - nw // 2, cy - h // 2 + 3, cx + nw // 2, cy - h // 4], fill=(248, 252, 255), outline=(28, 62, 110), width=2)
    draw.rounded_rectangle([cx - nw // 2 - 2, cy - h // 2 - 2, cx + nw // 2 + 2, cy - h // 2 + 6], radius=2,
                           fill=(38, 132, 232), outline=(20, 48, 92), width=1)
    # Body
    draw.rounded_rectangle([cx - w // 2, cy - h // 4, cx + w // 2, cy + h // 2], radius=5,
                           fill=(248, 252, 255), outline=(28, 62, 110), width=2)
    # Label stripe
    draw.rectangle([cx - w // 2 + 2, cy - 2, cx + w // 2 - 2, cy + h // 4], fill=(56, 189, 248))
    draw_paw(draw, cx, cy + h // 8 - 1, max(3, int(w * 0.16)), (255, 255, 255))


def cut_magenta_sprite(src_path, out_path, size=96):
    im = Image.open(src_path).convert("RGBA")
    w, h = im.size
    px = im.load()

    def is_bg(r, g, b):
        # Generous magenta detector for AI sheets (handles slight JPEG/compression noise)
        return (r > 155 and b > 140 and g < 135 and (r - g) > 55 and (b - g) > 45) or (
            r > 190 and b > 175 and g < 165 and min(r, b) - g > 40
        )

    bg = [[False] * w for _ in range(h)]
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            r, g, b, _ = px[x, y]
            if is_bg(r, g, b) and not bg[y][x]:
                bg[y][x] = True
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            r, g, b, _ = px[x, y]
            if is_bg(r, g, b) and not bg[y][x]:
                bg[y][x] = True
                q.append((x, y))

    while q:
        cx, cy = q.popleft()
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h and not bg[ny][nx]:
                r, g, b, _ = px[nx, ny]
                if is_bg(r, g, b):
                    bg[ny][nx] = True
                    q.append((nx, ny))

    # Remove tiny enclosed magenta holes that look strongly magenta too
    for y in range(h):
        for x in range(w):
            if bg[y][x]:
                px[x, y] = (0, 0, 0, 0)
            else:
                r, g, b, _ = px[x, y]
                if r > 185 and b > 175 and g < 90 and (r - g) > 100 and (b - g) > 95:
                    bg[y][x] = True
                    px[x, y] = (0, 0, 0, 0)

    # 2px edge despill (neutralize magenta fringe on foreground border pixels)
    for _ in range(2):
        border = []
        for y in range(1, h - 1):
            for x in range(1, w - 1):
                if not bg[y][x]:
                    if bg[y - 1][x] or bg[y + 1][x] or bg[y][x - 1] or bg[y][x + 1]:
                        border.append((x, y))
        for x, y in border:
            r, g, b, a = px[x, y]
            if r > g + 25 and b > g + 25:
                # Clamp purple tint down to gray/brown outline
                avg = (r + b) // 2
                nr = min(r, max(g + 12, avg - 45))
                nb = min(b, max(g + 12, avg - 45))
                nr = max(0, int(nr * 0.65))
                ng = max(0, int(g * 0.80))
                nb = max(0, int(nb * 0.65))
                px[x, y] = (nr, ng, nb, 255)

    # Tight bbox crop + pad & fit cleanly into size x size
    bbox = im.getbbox()
    if bbox:
        im = im.crop(bbox)
    cw, ch = im.size
    inner = int(size * 0.90)
    scale = min(inner / max(1, cw), inner / max(1, ch))
    nw, nh = max(1, int(round(cw * scale))), max(1, int(round(ch * scale)))
    im_r = im.resize((nw, nh), Image.Resampling.LANCZOS)

    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    # Grounded at bottom margin (3px) so billboards stand firmly on floor/counters
    ox = (size - nw) // 2
    oy = size - 3 - nh
    canvas.paste(im_r, (ox, oy), im_r)

    # Binary alpha threshold for razor-sharp edges in 3D renderer
    cp = canvas.load()
    for y in range(size):
        for x in range(size):
            r, g, b, a = cp[x, y]
            if a < 120:
                cp[x, y] = (0, 0, 0, 0)
            else:
                cp[x, y] = (r, g, b, 255)

    canvas.save(out_path, "PNG")
    return canvas


def build_textures():
    tex = {}

    # 1) tex_sm_floor.png — Warm cream/light-terrazzo supermarket floor tiles
    im = Image.new("RGB", (32, 32), (236, 232, 222))
    d = ImageDraw.Draw(im)
    # 2x2 tiles
    d.rectangle([0, 0, 15, 15], fill=(242, 238, 228))
    d.rectangle([16, 16, 31, 31], fill=(242, 238, 228))
    d.rectangle([16, 0, 31, 15], fill=(228, 224, 214))
    d.rectangle([0, 16, 15, 31], fill=(228, 224, 214))
    # Subtle terrazzo flecks
    for fx, fy, fc in [
        (3, 5, (210, 204, 192)), (11, 10, (250, 248, 242)), (22, 4, (206, 200, 188)),
        (26, 12, (244, 240, 232)), (6, 22, (202, 196, 184)), (13, 27, (248, 244, 236)),
        (20, 24, (212, 206, 196)), (28, 19, (252, 250, 246)), (8, 3, (196, 204, 212)),
        (25, 29, (196, 204, 212)),
    ]:
        im.putpixel((fx, fy), fc)
    # Subtle grout lines
    for i in range(32):
        im.putpixel((0, i), (188, 184, 174))
        im.putpixel((16, i), (188, 184, 174))
        im.putpixel((i, 0), (188, 184, 174))
        im.putpixel((i, 16), (188, 184, 174))
    tex["tex_sm_floor.png"] = im

    # 2) tex_sm_ceil.png — Acoustic supermarket ceiling grid tiles
    im = Image.new("RGB", (32, 32), (228, 233, 238))
    d = ImageDraw.Draw(im)
    d.rectangle([1, 1, 14, 14], fill=(236, 240, 244))
    d.rectangle([17, 1, 30, 14], fill=(232, 236, 242))
    d.rectangle([1, 17, 14, 30], fill=(232, 236, 242))
    d.rectangle([17, 17, 30, 30], fill=(236, 240, 244))
    for i in range(32):
        for g in (0, 15, 16, 31):
            im.putpixel((g, i), (176, 186, 198))
            im.putpixel((i, g), (176, 186, 198))
    # Tiny acoustic stipples
    for y in range(4, 30, 6):
        for x in range(4, 30, 6):
            if x % 16 not in (0, 15) and y % 16 not in (0, 15):
                im.putpixel((x, y), (214, 220, 228))
    tex["tex_sm_ceil.png"] = im

    # 3) tex_sm_shelf.png — 4 tiers stocked with colorful boxes, cans, jars & price strips
    im = Image.new("RGB", (32, 32), (52, 62, 78))
    d = ImageDraw.Draw(im)
    item_rows = [
        [(232, 68, 68), (248, 200, 48), (56, 164, 238), (238, 128, 42), (48, 188, 98), (242, 244, 248)],
        [(56, 164, 238), (238, 86, 138), (248, 214, 58), (232, 68, 68), (156, 98, 224), (62, 198, 148)],
        [(246, 146, 44), (52, 188, 98), (236, 240, 246), (232, 68, 68), (248, 204, 48), (64, 150, 232)],
        [(168, 108, 224), (248, 200, 48), (232, 68, 68), (56, 182, 228), (246, 138, 42), (58, 192, 112)],
    ]
    for row_i, colors in enumerate(item_rows):
        y0 = row_i * 8
        # Dark recess back
        d.rectangle([0, y0, 31, y0 + 5], fill=(42, 50, 64))
        # Products
        x = 1
        for ci, col in enumerate(colors):
            w = 4 if (ci % 2 == 0) else 4
            ht = 5 if ((ci + row_i) % 3 != 0) else 4
            d.rectangle([x, y0 + 6 - ht, x + w - 1, y0 + 5], fill=col)
            # Little white label stripe
            d.line([(x + 1, y0 + 4), (x + w - 2, y0 + 4)], fill=(248, 248, 244))
            x += 5
        # White shelf plank + yellow/red price tag edge
        d.rectangle([0, y0 + 6, 31, y0 + 7], fill=(236, 240, 244))
        for px in (3, 13, 23):
            d.rectangle([px, y0 + 6, px + 3, y0 + 7], fill=(250, 210, 48))
    tex["tex_sm_shelf.png"] = im

    # 4) tex_sm_fridge.png — Illuminated glass-door dairy/milk cooler
    im = Image.new("RGB", (32, 32), (168, 218, 244))
    d = ImageDraw.Draw(im)
    # Interior lit cool gradient
    d.rectangle([0, 0, 31, 31], fill=(196, 234, 252))
    # 3 shelves of milk bottles & yogurt cups
    for sy in (8, 18, 27):
        d.rectangle([0, sy, 31, sy + 1], fill=(120, 168, 198))
    for bx in (2, 6, 10, 18, 22, 26):
        # Top row: blue milk bottles
        d.rectangle([bx, 2, bx + 2, 7], fill=(248, 252, 255))
        d.line([(bx, 2), (bx + 2, 2)], fill=(42, 132, 232))
        d.line([(bx, 5), (bx + 2, 5)], fill=(86, 182, 244))
        # Mid row: yogurt cups
        yc = (242, 92, 128) if (bx % 8 == 2) else (250, 196, 56)
        d.rectangle([bx, 13, bx + 2, 17], fill=yc)
        d.line([(bx, 12), (bx + 2, 12)], fill=(250, 252, 255))
        # Bot row: milk cartons
        d.rectangle([bx, 21, bx + 2, 26], fill=(240, 248, 255))
        d.line([(bx, 23), (bx + 2, 23)], fill=(52, 172, 118))
    # Chrome door frames (2 doors per tile)
    for fx in (0, 15, 16, 31):
        d.line([(fx, 0), (fx, 31)], fill=(96, 124, 152))
    for fy in (0, 31):
        d.line([(0, fy), (31, fy)], fill=(82, 112, 142))
    # Door handles
    d.rectangle([13, 12, 13, 19], fill=(56, 72, 92))
    d.rectangle([18, 12, 18, 19], fill=(56, 72, 92))
    # Subtle glass sheen diagonal
    for i in range(6):
        im.putpixel((4 + i, 2 + i), (236, 248, 255))
        im.putpixel((20 + i, 2 + i), (236, 248, 255))
    tex["tex_sm_fridge.png"] = im

    # 5) tex_sm_awning.png — Crisp ocean-blue & white striped deli/fish-counter awning
    im = Image.new("RGB", (32, 32), (244, 248, 252))
    d = ImageDraw.Draw(im)
    for sx in range(0, 32, 8):
        d.rectangle([sx, 0, sx + 3, 27], fill=(14, 142, 206))
        d.rectangle([sx + 4, 0, sx + 7, 27], fill=(246, 250, 255))
        # Subtle shadow near bottom edge
        d.rectangle([sx, 28, sx + 3, 31], fill=(10, 108, 162))
        d.rectangle([sx + 4, 28, sx + 7, 31], fill=(214, 224, 236))
    tex["tex_sm_awning.png"] = im

    # 6) tex_sm_pallet.png — Industrial warehouse steel racking + wooden pallets + brown cartons
    im = Image.new("RGB", (32, 32), (58, 66, 78))
    d = ImageDraw.Draw(im)
    for row_y in (0, 16):
        # Back shadow
        d.rectangle([0, row_y, 31, row_y + 12], fill=(54, 62, 74))
        # Corrugated boxes
        d.rectangle([2, row_y + 2, 11, row_y + 11], fill=(202, 150, 92))
        d.line([(6, row_y + 2), (6, row_y + 6)], fill=(232, 198, 146))  # packing tape
        d.rectangle([13, row_y + 4, 20, row_y + 11], fill=(184, 132, 76))
        d.line([(16, row_y + 4), (16, row_y + 8)], fill=(224, 188, 134))
        d.rectangle([22, row_y + 1, 29, row_y + 11], fill=(210, 158, 98))
        d.line([(25, row_y + 1), (25, row_y + 5)], fill=(236, 204, 154))
        # Wooden pallet
        d.rectangle([1, row_y + 12, 30, row_y + 13], fill=(156, 112, 64))
        # Orange steel rack beam
        d.rectangle([0, row_y + 14, 31, row_y + 15], fill=(240, 114, 24))
    # Blue vertical uprights
    for ux in (0, 31):
        d.line([(ux, 0), (ux, 31)], fill=(38, 92, 174))
    tex["tex_sm_pallet.png"] = im

    for name, img in tex.items():
        # Quantize lightly to keep vivid colors and well under MAX_PAL_COLORS=64
        q = img.quantize(colors=40, method=Image.Quantize.MEDIANCUT).convert("RGB")
        q.save(os.path.join(OUT_DIR, name), "PNG")
        tex[name] = q
    return tex


def build_wall_banners():
    banners = {}

    # 1) wall_sm_entrance.png (200x120) — Automatic glass sliding doors
    im = Image.new("RGB", (200, 120), (226, 232, 238))
    d = ImageDraw.Draw(im)
    # Header fascia
    d.rectangle([0, 0, 199, 28], fill=(214, 38, 42))
    d.rectangle([0, 26, 199, 30], fill=(250, 204, 21))
    draw_centered_text(d, 100, 14, "KATZEN-SUPERMARKT", fit_font(d, "KATZEN-SUPERMARKT", 184, 16), (255, 255, 255), shadow=(120, 16, 20))
    # Sub bar
    d.rectangle([8, 34, 191, 48], fill=(28, 42, 64))
    draw_centered_text(d, 80, 41, "EINGANG  0-24 UHR", get_font(10), (240, 248, 255))
    d.rounded_rectangle([144, 36, 188, 46], radius=3, fill=(34, 197, 94))
    draw_centered_text(d, 166, 41, "OFFEN", get_font(9), (12, 42, 20))
    # Sliding glass doors frame
    d.rectangle([12, 52, 187, 118], fill=(112, 126, 144))
    for dx0, dx1 in ((16, 56), (59, 99), (101, 141), (144, 183)):
        d.rectangle([dx0, 56, dx1, 118], fill=(166, 218, 244), outline=(56, 72, 92), width=2)
        # Diagonal glass reflection
        d.polygon([(dx0 + 4, 58), (dx0 + 16, 58), (dx0 + 6, 98), (dx0 + 2, 98)], fill=(224, 244, 255))
    # Door seam & cat paw decals
    d.line([(100, 54), (100, 118)], fill=(38, 46, 58), width=3)
    draw_paw(d, 79, 88, 8, (255, 255, 255), outline=(42, 112, 158))
    draw_paw(d, 121, 88, 8, (255, 255, 255), outline=(42, 112, 158))
    # Red safety stripe across glass
    d.rectangle([16, 98, 183, 102], fill=(239, 68, 68))
    # Mat at base
    d.rectangle([38, 112, 162, 119], fill=(54, 62, 72))
    banners["wall_sm_entrance.png"] = im

    # 2) wall_sm_banner_start.png (192x64) — Start/Finish Checkout Arch
    im = Image.new("RGB", (192, 64), (214, 34, 42))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 191, 63], fill=(214, 34, 42), outline=(250, 204, 21), width=4)
    # Checkered side tabs
    for sy in range(4, 60, 8):
        for sx in (4, 12, 172, 180):
            col = (255, 255, 255) if ((sx // 8 + sy // 8) % 2 == 0) else (20, 26, 38)
            d.rectangle([sx, sy, sx + 7, sy + 7], fill=col)
    draw_centered_text(d, 96, 20, "LACHS-RAUBZUG!", fit_font(d, "LACHS-RAUBZUG!", 146, 18), (255, 232, 72), shadow=(104, 12, 16))
    d.rounded_rectangle([26, 36, 166, 56], radius=4, fill=(24, 36, 58))
    draw_centered_text(d, 96, 46, "KASSEN 1 - 4  |  START", fit_font(d, "KASSEN 1 - 4  |  START", 132, 11), (255, 255, 255))
    banners["wall_sm_banner_start.png"] = im

    # 3) wall_sm_sign_snacks.png (192x64) — Hanging Aisle Sign
    im = Image.new("RGB", (192, 64), (245, 158, 11))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 191, 63], fill=(245, 158, 11), outline=(146, 64, 14), width=4)
    d.rectangle([6, 6, 185, 28], fill=(220, 38, 38))
    draw_centered_text(d, 96, 17, "GANG 1  •  SNACKS", get_font(14), (255, 255, 255))
    draw_centered_text(d, 96, 44, "THUNFISCH & LECKERLI", fit_font(d, "THUNFISCH & LECKERLI", 122, 12), (38, 22, 10))
    draw_paw(d, 16, 44, 6, (255, 250, 220), outline=(146, 64, 14))
    draw_paw(d, 176, 44, 6, (255, 250, 220), outline=(146, 64, 14))
    banners["wall_sm_sign_snacks.png"] = im

    # 4) wall_sm_sign_fish.png (192x80) — Fresh Fish Counter Banner
    im = Image.new("RGB", (192, 80), (14, 116, 178))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 191, 79], fill=(14, 116, 178), outline=(224, 246, 255), width=4)
    # Wave bottom trim
    for wx in range(0, 200, 16):
        d.ellipse([wx - 8, 66, wx + 8, 84], fill=(56, 189, 248))
    draw_salmon(d, 34, 21, 34, 15, angle_flip=False)
    draw_salmon(d, 158, 21, 34, 15, angle_flip=True)
    draw_centered_text(d, 96, 18, "FRISCH", get_font(12), (224, 248, 255))
    draw_centered_text(d, 96, 42, "FISCHTHEKE", fit_font(d, "FISCHTHEKE", 174, 20), (255, 255, 255), shadow=(8, 54, 92))
    d.rounded_rectangle([42, 56, 150, 72], radius=4, fill=(239, 68, 68))
    draw_centered_text(d, 96, 64, "LACHS  -50% !", get_font(11), (255, 242, 120))
    banners["wall_sm_sign_fish.png"] = im

    # 5) wall_sm_sign_milk.png (192x80) — Dairy & Cooling Banner
    im = Image.new("RGB", (192, 80), (186, 230, 253))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 191, 79], fill=(186, 230, 253), outline=(14, 116, 178), width=4)
    d.rectangle([6, 6, 185, 28], fill=(14, 116, 178))
    draw_centered_text(d, 96, 17, "KUEHLZONE  •  4°C", get_font(13), (255, 255, 255))
    draw_milk_bottle(d, 22, 52, 20, 34)
    draw_milk_bottle(d, 170, 52, 20, 34)
    draw_centered_text(d, 96, 44, "KATZENMILCH", fit_font(d, "KATZENMILCH", 104, 15), (12, 62, 108))
    d.rounded_rectangle([48, 57, 144, 71], radius=3, fill=(250, 204, 21))
    draw_centered_text(d, 96, 64, "ACHTUNG GLATT!", get_font(9), (60, 28, 8))
    banners["wall_sm_sign_milk.png"] = im

    # 6) wall_sm_sign_lager.png (192x64) — High-Bay Warehouse Sign
    im = Image.new("RGB", (192, 64), (250, 204, 21))
    d = ImageDraw.Draw(im)
    # Hazard stripes top & bottom
    for sx in range(-16, 208, 16):
        d.polygon([(sx, 0), (sx + 8, 0), (sx + 2, 10), (sx - 6, 10)], fill=(24, 28, 36))
        d.polygon([(sx, 54), (sx + 8, 54), (sx + 2, 64), (sx - 6, 64)], fill=(24, 28, 36))
    d.rectangle([0, 10, 191, 53], fill=(250, 204, 21))
    draw_centered_text(d, 96, 23, "HOCHREGAL-LAGER", fit_font(d, "HOCHREGAL-LAGER", 176, 16), (20, 24, 32))
    draw_centered_text(d, 96, 42, "NUR FUER KATZEN & KARTS!", fit_font(d, "NUR FUER KATZEN & KARTS!", 176, 11), (180, 32, 24))
    banners["wall_sm_sign_lager.png"] = im

    # 7) wall_sm_sign_promo.png (192x80) — Mega-Deal Hanging Banner over Jump
    im = Image.new("RGB", (192, 80), (220, 38, 38))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 191, 79], fill=(220, 38, 38), outline=(250, 204, 21), width=4)
    # Bright sunburst rays
    for a_i in range(0, 360, 30):
        a0 = math.radians(a_i)
        a1 = math.radians(a_i + 12)
        pts = [
            (96, 40),
            (96 + math.cos(a0) * 140, 40 + math.sin(a0) * 80),
            (96 + math.cos(a1) * 140, 40 + math.sin(a1) * 80),
        ]
        d.polygon(pts, fill=(239, 68, 68))
    d.rectangle([0, 0, 191, 79], outline=(250, 204, 21), width=4)
    draw_centered_text(d, 96, 20, "MEGA-ANGEBOT!", fit_font(d, "MEGA-ANGEBOT!", 174, 18), (255, 240, 82), shadow=(110, 12, 12))
    d.rounded_rectangle([18, 34, 174, 60], radius=6, fill=(250, 204, 21), outline=(146, 24, 16), width=2)
    draw_centered_text(d, 96, 47, "SUPER-LACHS 1,99€", fit_font(d, "SUPER-LACHS 1,99€", 148, 14), (168, 18, 18))
    draw_centered_text(d, 96, 69, "GRATIS BEI VOLLGAS!", get_font(10), (255, 255, 255))
    banners["wall_sm_sign_promo.png"] = im

    # 8) wall_sm_poster_ad.png (144x112) — Funny Wall Poster
    im = Image.new("RGB", (144, 112), (255, 250, 232))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 143, 111], fill=(255, 250, 232), outline=(220, 38, 38), width=4)
    d.rectangle([4, 4, 139, 30], fill=(220, 38, 38))
    draw_centered_text(d, 72, 17, "MITARBEITERIN", get_font(12), (255, 242, 120))
    draw_centered_text(d, 72, 39, "DES MONATS:", get_font(10), (42, 46, 58))
    draw_paw(d, 72, 64, 14, (245, 158, 11), outline=(120, 56, 14))
    draw_centered_text(d, 72, 85, "LOLA!", get_font(14), (190, 24, 34))
    d.rectangle([8, 95, 135, 107], fill=(28, 42, 64))
    draw_centered_text(d, 72, 101, "KEIN NASCHEN AM BAND!", fit_font(d, "KEIN NASCHEN AM BAND!", 122, 8), (255, 255, 255))
    banners["wall_sm_poster_ad.png"] = im

    for name, img in banners.items():
        img.save(os.path.join(OUT_DIR, name), "PNG")
    return banners


def build_audit(props, textures, banners):
    sheet = Image.new("RGB", (920, 560), (28, 34, 46))
    d = ImageDraw.Draw(sheet)
    d.text((16, 10), "Katzen-Supermarkt Asset Audit", font=get_font(16), fill=(255, 224, 80))

    # Row 1: 4 props on checkerboard
    d.text((16, 38), "Props (96x96 binary alpha):", font=get_font(12), fill=(180, 200, 220))
    for i, (name, im) in enumerate(props.items()):
        x0 = 16 + i * 130
        y0 = 58
        for cy in range(0, 96, 12):
            for cx in range(0, 96, 12):
                c = (90, 98, 112) if ((cx // 12 + cy // 12) % 2 == 0) else (62, 68, 82)
                d.rectangle([x0 + cx, y0 + cy, x0 + cx + 11, y0 + cy + 11], fill=c)
        sheet.paste(im, (x0, y0), im)
        d.text((x0, y0 + 100), name.replace("prop_sm_", ""), font=get_font(10), fill=(240, 244, 248))

    # Row 2: 6 tiled textures (2x2 tiled preview each = 64x64)
    d.text((540, 38), "Textures (32x32, shown 2x2):", font=get_font(12), fill=(180, 200, 220))
    for i, (name, im) in enumerate(textures.items()):
        x0 = 540 + (i % 3) * 120
        y0 = 58 + (i // 3) * 86
        for tx in (0, 32):
            for ty in (0, 32):
                sheet.paste(im, (x0 + tx, y0 + ty))
        d.text((x0, y0 + 66), name.replace("tex_sm_", ""), font=get_font(10), fill=(240, 244, 248))

    # Row 3+: 8 banners
    d.text((16, 200), "Wall & Hanging Banners (8 sprite-quad slots):", font=get_font(12), fill=(180, 200, 220))
    for i, (name, im) in enumerate(banners.items()):
        col = i % 4
        row = i // 4
        x0 = 16 + col * 224
        y0 = 224 + row * 156
        sheet.paste(im, (x0, y0))
        d.text((x0, y0 + im.height + 6), name.replace("wall_sm_", ""), font=get_font(10), fill=(240, 244, 248))

    os.makedirs(os.path.dirname(AUDIT_PATH), exist_ok=True)
    sheet.save(AUDIT_PATH, "PNG")
    print(f"OK audit sheet -> {AUDIT_PATH}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cashier", required=True)
    ap.add_argument("--fruit", required=True)
    ap.add_argument("--fishmonger", required=True)
    ap.add_argument("--shopper", required=True)
    args = ap.parse_args()

    os.makedirs(OUT_DIR, exist_ok=True)
    props = {}
    for out_name, src in [
        ("prop_sm_cashier.png", args.cashier),
        ("prop_sm_fruit.png", args.fruit),
        ("prop_sm_fishmonger.png", args.fishmonger),
        ("prop_sm_shopper.png", args.shopper),
    ]:
        props[out_name] = cut_magenta_sprite(src, os.path.join(OUT_DIR, out_name), 96)
        print(f"OK {out_name}")

    textures = build_textures()
    print(f"OK {len(textures)} textures")

    banners = build_wall_banners()
    print(f"OK {len(banners)} banners")

    build_audit(props, textures, banners)


if __name__ == "__main__":
    main()
