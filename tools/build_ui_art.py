#!/usr/bin/env python3
"""Bilder fuer Menue, Lobby und Renn-HUD von Lola Kart: Koepfe, Logo, Hintergruende, kleine Streckenbilder.

Aufruf:  python tools/build_ui_art.py     (nach Aenderungen an drv_*_front.png erneut ausfuehren)
Quelle:  sprites/drv_<id>_front.png, sprites/preview_track<n>.png, tools/fonts/LilitaOne.ttf,
         tools/sprite_base/lobby_szene.png und start_szene.png (Spielbilder)
Ziel:    sprites/head_<id>.png (40 x 40), sprites/ui_lobby.png und ui_start.png (320 x 166),
         sprites/ui_logo.png, sprites/thumb_track<n>.png (184 x 86, oben und unten beschnitten)
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
SPR = ROOT / "sd_games_examples" / "lola_kart" / "sprites"
HEAD = 40
# Hoehe des Kopfes im Verhaeltnis zu seiner Breite; Vorgabe 0.8, Muetze, Krone und Dutt brauchen mehr
HEAD_H = {"duck": 1.45, "baby": 1.3, "boy": 1.12, "girl": 1.25, "peng_m": 0.95, "peng_f": 0.95}


def head(path, ratio):
    im = Image.open(path).convert("RGBA")
    x0, y0, x1, y1 = im.getbbox()
    # Kopfbreite: breiteste Stelle im oberen Drittel, damit Arme und Schweif nicht mitzaehlen
    top = im.crop((x0, y0, x1, y0 + (y1 - y0) * 2 // 5)).getbbox()
    hx0, hx1 = x0 + top[0], x0 + top[2]
    w = hx1 - hx0
    cut = im.crop((hx0, y0, hx1, min(im.height, y0 + round(w * ratio))))
    k = HEAD / max(cut.size)
    cut = cut.resize((max(1, round(cut.width * k)), max(1, round(cut.height * k))), Image.LANCZOS)
    out = Image.new("RGBA", (HEAD, HEAD), (0, 0, 0, 0))
    out.paste(cut, ((HEAD - cut.width) // 2, (HEAD - cut.height) // 2))
    return out


def logo():
    """Schriftzug des Startmenues: gelb mit dunkler Kontur, leicht gekippt; vierfach gezeichnet und verkleinert."""
    k = 4
    font = ImageFont.truetype(str(ROOT / "tools" / "fonts" / "LilitaOne.ttf"), 104 * k)
    im = Image.new("RGBA", (470 * k, 160 * k), (42, 35, 80, 0))
    d = ImageDraw.Draw(im)
    for dy, fill in ((5, (42, 35, 80, 255)), (0, (255, 210, 31, 255))):       # erst der Schatten, dann die Schrift
        d.text((18 * k, (18 + dy) * k), "Lola Kart", font=font, fill=fill, stroke_width=5 * k, stroke_fill=(42, 35, 80, 255))
    im = im.rotate(3, Image.BICUBIC, expand=False)
    im = im.crop(im.getbbox())
    return im.resize((im.width // k, im.height // k), Image.LANCZOS)


def backdrop(name, blur, bright):
    """Spielbild als unscharfer Hintergrund; das Menue zieht es auf Bildschirmgroesse."""
    scene = Image.open(ROOT / "tools" / "sprite_base" / name).convert("RGB")
    scene = scene.resize((320, 166), Image.LANCZOS).filter(ImageFilter.GaussianBlur(blur))
    return ImageEnhance.Color(ImageEnhance.Brightness(scene).enhance(bright)).enhance(1.15)


def main():
    count = 0
    for path in sorted(SPR.glob("drv_*_front.png")):
        name = path.stem[4:-6]
        if name.endswith("_skin"):
            continue
        head(path, HEAD_H.get(name, 0.8)).save(SPR / f"head_{name}.png")
        count += 1
    backdrop("lobby_szene.png", 2.6, 0.72).save(SPR / "ui_lobby.png")
    backdrop("start_szene.png", 1.6, 1.0).save(SPR / "ui_start.png")
    logo().save(SPR / "ui_logo.png")
    for path in SPR.glob("preview_track*.png"):
        thumb = Image.open(path).convert("RGB").resize((184, 96), Image.LANCZOS).crop((0, 5, 184, 91))
        thumb.save(SPR / path.name.replace("preview_", "thumb_"))
    print(f"{count} Koepfe, Logo, Hintergruende und Streckenbilder nach {SPR}")


if __name__ == "__main__":
    main()
