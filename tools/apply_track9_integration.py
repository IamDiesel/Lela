"""Bindet Strecke 9 "Katzen-Grand-Prix" in die gemeinsamen Lola-Kart-Module ein.

Wiederholbar (idempotent): Jede Aenderung prueft zuerst, ob sie schon drin ist. Die Dateien
werden gezielt per Suchen/Ersetzen geaendert, damit parallele Arbeit an denselben Dateien
(z. B. Kart-Menue in ui.lua/main.lua) erhalten bleibt.

Aenderungen:
  main.lua            Daten- und Streckenmodul von Strecke 9 laden
  core/physics.lua    generischer Track-Hook `update(dt, now, pl)` je Physikschritt
  core/mp.lua         MP.trackCardRect(): gemeinsame Geometrie der Streckenkarten (Menue Schritt 4),
                      bei mehr als 8 Strecken kompakter; Touch-Auswahl nutzt sie
  render/ui.lua       Streckenkarten und Cup-Liste zeichnen mit derselben Geometrie

Aufruf:  python tools/apply_track9_integration.py [--game-dir sd_games_examples/lola_kart]
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]


def patch(path: Path, marker: str, old: str, new: str) -> str:
    """Ersetzt `old` genau einmal durch `new`, sofern `marker` noch nicht in der Datei steht."""
    text = path.read_text(encoding="utf-8")
    if marker in text:
        return f"  = {path.name}: schon eingebunden ({marker[:40]}...)"
    count = text.count(old)
    if count != 1:
        raise SystemExit(f"FEHLER {path}: Suchtext {count}x gefunden (erwartet 1): {old[:60]!r}")
    path.write_text(text.replace(old, new), encoding="utf-8", newline="")
    return f"  + {path.name}: {marker[:50]}"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--game-dir", default=str(REPO_ROOT / "sd_games_examples" / "lola_kart"))
    game = Path(ap.parse_args().game_dir)
    out = []

    # --- main.lua --------------------------------------------------------------------------
    main_lua = game / "main.lua"
    out.append(patch(main_lua, 'data/track9_catgp_data.lua',
                     'game.load_module("data/track8_schnurrstueble_data.lua")(G)\n',
                     'game.load_module("data/track8_schnurrstueble_data.lua")(G)\n'
                     'game.load_module("data/track9_catgp_data.lua")(G)\n'))
    out.append(patch(main_lua, 'tracks/track9_catgp.lua',
                     'game.load_module("tracks/track8_schnurrstueble.lua")(G)\n',
                     'game.load_module("tracks/track8_schnurrstueble.lua")(G)\n'
                     'game.load_module("tracks/track9_catgp.lua")(G)\n'))

    # --- core/physics.lua -------------------------------------------------------------------
    out.append(patch(game / "core" / "physics.lua", "tmUpd.update(dt, now, pl)",
                     "    if itemEdge and pl then PHYS.useRacerItem(pl, G.MP.localSlot()) end\n",
                     "    if itemEdge and pl then PHYS.useRacerItem(pl, G.MP.localSlot()) end\n"
                     "\n"
                     "    -- Strecken-Logik je Physikschritt (bewegte Elemente, Rundenwechsel): optionaler Track-Hook\n"
                     "    local tmUpd = G.TRACKS[G.trackIdx]\n"
                     "    if tmUpd and tmUpd.update then tmUpd.update(dt, now, pl) end\n"))

    # --- core/mp.lua ------------------------------------------------------------------------
    mp_lua = game / "core" / "mp.lua"
    out.append(patch(mp_lua, "function MP.trackCardRect",
                     "  MP.FOCUS_KART, MP.FOCUS_START = 101, 102\n",
                     "  MP.FOCUS_KART, MP.FOCUS_START = 101, 102\n"
                     "\n"
                     "  --- Streckenkarte `tr` in Menue-Schritt 4 (Einzelrennen): x, y, Breite, Hoehe.\n"
                     "  --- 2-spaltiges Raster; bei ungerader Anzahl ist die letzte Karte breit. Ab 9 Strecken\n"
                     "  --- ruecken die Karten zusammen, damit der Tipp-Text darunter frei bleibt.\n"
                     "  function MP.trackCardRect(tr, nTr)\n"
                     "    local row, col = math.floor((tr - 1) / 2), (tr - 1) % 2\n"
                     "    local step, h = 48, 42\n"
                     "    if nTr > 8 then step, h = 41, 37 end\n"
                     "    local bw = (tr == nTr and nTr % 2 == 1) and 384 or 188\n"
                     "    return 20 + col * 196, 58 + row * step, bw, h\n"
                     "  end\n"))
    out.append(patch(mp_lua, "MP.trackCardRect(tr, nTr)\n          if tx",
                     "          local row = math.floor((tr - 1) / 2); local col = (tr - 1) % 2\n"
                     "          local bx = 20 + col * 196; local by = 58 + row * 48\n"
                     "          local bw = (tr == nTr and nTr % 2 == 1) and 384 or 188\n"
                     "          if tx >= bx and tx <= bx + bw and ty >= by and ty <= by + 42 then\n",
                     "          local bx, by, bw, bh = MP.trackCardRect(tr, nTr)\n"
                     "          if tx >= bx and tx <= bx + bw and ty >= by and ty <= by + bh then\n"))

    # --- render/ui.lua ----------------------------------------------------------------------
    ui_lua = game / "render" / "ui.lua"
    out.append(patch(ui_lua, "local bx, by, bw, bh = MP.trackCardRect(tr, nTr)",
                     "          local row = math.floor((tr - 1) / 2); local col = (tr - 1) % 2\n"
                     "          local bx = 20 + col * 196; local by = 58 + row * 48\n"
                     "          local bw = (tr == nTr and nTr % 2 == 1) and 384 or 188\n",
                     "          local bx, by, bw, bh = MP.trackCardRect(tr, nTr)\n"))
    out.append(patch(ui_lua, "drawCursorBox(bx, by, bw, bh, foc",
                     "          drawCursorBox(bx, by, bw, 42, foc, active, C.card, is3d and C.blue or C.border)\n"
                     "          local lbl = (foc and \"> \" or \"\") .. tr .. \": \" .. G.TRACKS[tr].name\n"
                     "          gfx.text(bx + 8, by + 8, lbl, foc and C.padCyan or C.white, 1)\n",
                     "          drawCursorBox(bx, by, bw, bh, foc, active, C.card, is3d and C.blue or C.border)\n"
                     "          local lbl = (foc and \"> \" or \"\") .. tr .. \": \" .. G.TRACKS[tr].name\n"
                     "          local ty0 = (bh < 42) and 6 or 8\n"
                     "          gfx.text(bx + 8, by + ty0, lbl, foc and C.padCyan or C.white, 1)\n"))
    out.append(patch(ui_lua, "gfx.text(bx + 8, by + ty0 + 17, sub",
                     "          gfx.text(bx + 8, by + 25, sub, active and C.amber or C.muted, 1)\n",
                     "          gfx.text(bx + 8, by + ty0 + 17, sub, active and C.amber or C.muted, 1)\n"))
    # Cup-Liste: ab 9 Strecken enger, damit die Rekordzeile frei bleibt
    out.append(patch(ui_lua, "(#G.TRACKS > 8) and 21",
                     "        local rowH = (#G.TRACKS > 7) and 23 or 26\n",
                     "        local rowH = (#G.TRACKS > 8) and 21 or ((#G.TRACKS > 7) and 23 or 26)\n"))
    out.append(patch(ui_lua, "(#G.TRACKS > 8) and 70",
                     "          local ry = ((#G.TRACKS > 7) and 72 or 76) + (tr - 1) * rowH\n",
                     "          local ry = ((#G.TRACKS > 8) and 70 or ((#G.TRACKS > 7) and 72 or 76)) + (tr - 1) * rowH\n"))
    out.append(patch(ui_lua, "gfx.rect_outline(24, ry, 380, math.min(22, rowH - 1)",
                     "          gfx.rect_outline(24, ry, 380, 22, C.card, is3d and C.padCyan or C.border)\n",
                     "          gfx.rect_outline(24, ry, 380, math.min(22, rowH - 1), C.card, is3d and C.padCyan or C.border)\n"))
    out.append(patch(ui_lua, "local rowTy = (rowH < 23) and 6 or 7",
                     "          gfx.text(34, ry + 7, tr .. \". \" .. G.TRACKS[tr].name, C.white, 1)\n"
                     "          gfx.text(346, ry + 7, is3d and \"[3D]\" or \"[2D]\", is3d and C.padCyan or C.muted, 1)\n",
                     "          local rowTy = (rowH < 23) and 6 or 7\n"
                     "          gfx.text(34, ry + rowTy, tr .. \". \" .. G.TRACKS[tr].name, C.white, 1)\n"
                     "          gfx.text(346, ry + rowTy, is3d and \"[3D]\" or \"[2D]\", is3d and C.padCyan or C.muted, 1)\n"))

    print("Strecke 9 einbinden:")
    print("\n".join(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
