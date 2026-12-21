"""Bindet Lola-Kart Strecke 11 "Tierarztpraxis Dr. Pfote" in die gemeinsamen Spieldateien ein.

Gezielte, wiederholbare Aenderungen per Suchen/Ersetzen (bereits angewendete Stellen werden
erkannt und uebersprungen). Die Strecke selbst liegt in eigenen Dateien:
  tracks/track11_tierarzt.lua, data/track11_tierarzt_data.lua, Grafiken/Geraeusche aus
  tools/build_track11_tierarzt_assets.py

Aenderungen:
  main.lua          Daten- und Streckenmodul laden (nach Strecke 10).
  data/config.lua   Strecke 11 in den Abenteuer-Cup (Zuhause & Stadt) und in "Alle Grand Prix".
  core/mp.lua       MP.trackCardRect(): ab 11 Strecken ruecken die Streckenkarten weiter zusammen.

Aufruf:  python tools/apply_track11_integration.py [--check]
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
GAME = REPO_ROOT / "sd_games_examples" / "lola_kart"

PATCHES = [
    (
        "main.lua",
        'game.load_module("data/track10_traum_data.lua")(G)\n',
        'game.load_module("data/track10_traum_data.lua")(G)\n'
        'game.load_module("data/track11_tierarzt_data.lua")(G)\n',
        "data/track11_tierarzt_data.lua",
    ),
    (
        "main.lua",
        'game.load_module("tracks/track10_traum.lua")(G)\n',
        'game.load_module("tracks/track10_traum.lua")(G)\n'
        'game.load_module("tracks/track11_tierarzt.lua")(G)\n',
        "tracks/track11_tierarzt.lua",
    ),
    (
        "data/config.lua",
        'tag = "3x 3D Zuhause & Stadt",    tracks = { 5, 6, 7 } },',
        'tag = "4x 3D Zuhause & Stadt",    tracks = { 5, 6, 7, 11 } },',
        "tracks = { 5, 6, 7, 11 }",
    ),
    (
        "data/config.lua",
        'tag = "Alle 10 Rennen!",          isAll = true, tracks = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 } },',
        'tag = "Alle 11 Rennen!",          isAll = true, tracks = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 } },',
        "Alle 11 Rennen!",
    ),
    (
        "core/mp.lua",
        '    if nTr > 8 then step, h = 41, 37 end\n',
        '    if nTr > 8 then step, h = 41, 37 end\n'
        '    if nTr > 10 then step, h = 35, 32 end\n',
        "if nTr > 10 then step, h = 35, 32 end",
    ),
]


def apply(check_only: bool) -> int:
    failed = 0
    for patch in PATCHES:
        rel, old, new, marker = patch[:4]
        count = patch[4] if len(patch) > 4 else 1      # erwartete Anzahl Fundstellen
        path = GAME / rel
        raw = path.read_bytes()
        crlf = b"\r\n" in raw
        text = raw.decode("utf-8").replace("\r\n", "\n")
        if (marker and marker in text) or (marker is None and old not in text):
            print(f"= {rel}: bereits eingebunden ({marker or old.strip()[:40]})")
            continue
        if text.count(old) != count:
            print(f"! {rel}: Ankerstelle nicht eindeutig gefunden ({old.strip()[:60]})")
            failed += 1
            continue
        if check_only:
            print(f"? {rel}: wuerde einbinden ({marker or old.strip()[:40]})")
            continue
        text = text.replace(old, new)
        if crlf:
            text = text.replace("\n", "\r\n")
        path.write_bytes(text.encode("utf-8"))
        print(f"+ {rel}: eingebunden ({marker or old.strip()[:40]})")
    return 1 if failed else 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="nur pruefen, nichts schreiben")
    a = ap.parse_args()
    return apply(a.check)


if __name__ == "__main__":
    sys.exit(main())
