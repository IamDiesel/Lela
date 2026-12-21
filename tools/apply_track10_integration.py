"""Bindet Lola-Kart Strecke 10 "Lolas Traum" in die gemeinsamen Spieldateien ein.

Gezielte, wiederholbare Aenderungen per Suchen/Ersetzen (bereits angewendete Stellen werden
erkannt und uebersprungen). Die Strecke selbst liegt in eigenen Dateien:
  tracks/track10_traum.lua, data/track10_traum_data.lua, Grafiken/Geraeusche aus
  tools/build_track10_traum_assets.py

Aenderungen:
  main.lua          Daten- und Streckenmodul laden (nach Strecke 9).
  core/physics.lua  Absturz-Sprechblase: optionaler Strecken-Text `fallTxt` bzw. Fahrer-Spruch "fall"
                    (generisch; ohne Eintrag bleibt "WHOA!! ABGESTUERZT!").
  core/mp.lua       MP.gpRowMetrics(): Zeilenhoehe/Textversatz der Cup-Liste (ab 10 Strecken enger).
  render/ui.lua     Beide Cup-Listen (Einzelgeraet und Mehrspieler-Host) nutzen MP.gpRowMetrics().

Aufruf:  python tools/apply_track10_integration.py [--check]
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
        'game.load_module("data/track9_catgp_data.lua")(G)\n',
        'game.load_module("data/track9_catgp_data.lua")(G)\n'
        'game.load_module("data/track10_traum_data.lua")(G)\n',
        "data/track10_traum_data.lua",
    ),
    (
        "main.lua",
        'game.load_module("tracks/track9_catgp.lua")(G)\n',
        'game.load_module("tracks/track9_catgp.lua")(G)\n'
        'game.load_module("tracks/track10_traum.lua")(G)\n',
        "tracks/track10_traum.lua",
    ),
    (
        "core/physics.lua",
        '            G.showBubble("WHOA!! ABGESTUERZT!", 1.3, G.C.orange)\n',
        '            -- Absturz-Text: Fahrer-Spruch "fall" bzw. Strecken-Text fallTxt (optional)\n'
        '            local tmFall = G.TRACKS[G.trackIdx]\n'
        '            G.showBubble(G.trackQuip(r.drv, "fall", (tmFall and tmFall.fallTxt) or "WHOA!! ABGESTUERZT!"),\n'
        '                         1.3, G.C.orange)\n',
        'tmFall.fallTxt',
    ),
    (
        "core/mp.lua",
        '    return 20 + col * 196, 58 + row * step, bw, h\n  end\n',
        '    return 20 + col * 196, 58 + row * step, bw, h\n  end\n'
        '\n'
        '  --- Zeilen der Cup-Liste in Menue-Schritt 4: Zeilenhoehe und Textversatz je nach Streckenanzahl\n'
        '  --- (ab 10 Strecken enger, damit die Rekord-Zeile darunter frei bleibt).\n'
        '  function MP.gpRowMetrics(nTr)\n'
        '    local rowH = (nTr > 9) and 19 or ((nTr > 8) and 21 or ((nTr > 7) and 23 or 26))\n'
        '    return rowH, (rowH < 21) and 5 or ((rowH < 23) and 6 or 7)\n'
        '  end\n',
        'function MP.gpRowMetrics',
    ),
    (
        "render/ui.lua",
        '        local rowH = (#G.TRACKS > 8) and 21 or ((#G.TRACKS > 7) and 23 or 26)\n',
        '        local rowH, rowTy = MP.gpRowMetrics(#G.TRACKS)\n',
        'MP.gpRowMetrics(#G.TRACKS)',
        2,
    ),
    (
        "render/ui.lua",
        '          local rowTy = (rowH < 23) and 6 or 7\n',
        '',
        None,
        2,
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
