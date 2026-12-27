#!/usr/bin/env python3
"""Horizontlinien der Panoramen fuer den gerechneten Himmel (render/atmosphere.lua).

Sucht je Bildspalte die oberste Zeile, die zur Landschaft gehoert. Darueber malt die App Wolken, Sonne und Sterne selbst.
Ausgabe: sd_games_examples/lola_kart/data/skylines.lua, je Spalte zwei Hexziffern.
Neues Panorama: Regel in RULES ergaenzen und das Skript noch einmal starten.
"""
import os
from PIL import Image

GAME = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sd_games_examples", "lola_kart")


def summer(row, p):          # Wiesen und Baeume: gruen vor hellem Himmel
    return row > 60 and p[2] < p[1] - 8


def winter(row, p):          # verschneite Berge heben sich hell vom Nachthimmel ab
    return row >= 40 and p[0] > 85


def beach(row, p):           # Inseln, sonst die Wasserlinie
    return row >= 102 or (row > 80 and (p[1] > p[2] or max(p) < 150))


RULES = {"6": summer, "8": winter, "12": beach}


def skyline(img, land):
    w, h = img.size
    px = img.convert("RGB").load()
    top = []
    for x in range(w):
        y = next((y for y in range(h - 2) if land(y, px[x, y]) and land(y + 1, px[x, y + 1])), h - 1)
        top.append(y)
    # Einzelne Funken (Sterne) sind keine Landschaft: weit ueber den Nachbarn gilt deren Mittelwert
    out = []
    for x in range(w):
        mid = sorted(top[(x + k) % w] for k in range(-4, 5))[4]
        out.append(mid if top[x] < mid - 5 else top[x])
    return out


def main():
    out = ["-- Lola-Kart 3D · Horizontlinien der Panoramen, erzeugt von tools/build_skylines.py", "return {"]
    for key, rule in RULES.items():
        top = skyline(Image.open(os.path.join(GAME, "sprites", f"pano_track{key}.png")), rule)
        out.append('  ["%s"] = "%s",' % (key, "".join("%02x" % y for y in top)))
    out.append("}")
    with open(os.path.join(GAME, "data", "skylines.lua"), "w", newline="\n") as f:
        f.write("\n".join(out) + "\n")


if __name__ == "__main__":
    main()
