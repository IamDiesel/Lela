"""Haengt Strecke 8 (Schnurrstueble-Weihnacht) in die gemeinsamen Lola-Kart-Module ein.

Statt weiterer `trackIdx == 8`-Sonderfaelle werden generische Track-Hooks eingebaut,
die jede Strecke ueber ihren G.TRACKS-Eintrag anbieten kann (build, loadAssets,
unloadAssets, camLim, skyClear, zoneNames, zoneCallouts, launchTxt, iceTxt, hudCol,
drawDecorWorld, drawDecorScreen, drawMinimapDecor) sowie G.trackQuip fuer
strecken-spezifische Fahrer-Sprueche. Menues und Navigation zaehlen die Strecken jetzt
ueber #G.TRACKS statt fest 7.

Jede Ersetzung prueft ihren Anker exakt; fehlt einer (weil die Datei inzwischen anders
aussieht), bricht das Skript ab, ohne irgendeine Datei zu schreiben.

Aufruf:  python tools/apply_track8_integration.py [--dry-run]
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "sd_games_examples" / "lola_kart"

# (Datei, [(alt, neu, erwartete_Anzahl), ...])
PATCHES: list[tuple[str, list[tuple[str, str, int]]]] = [
    ("main.lua", [
        ('game.load_module("data/drivers.lua")(G)\n',
         'game.load_module("data/drivers.lua")(G)\n'
         'game.load_module("data/track8_schnurrstueble_data.lua")(G)\n', 1),
        ('game.load_module("tracks/track7_supermarkt.lua")(G)\n',
         'game.load_module("tracks/track7_supermarkt.lua")(G)\n'
         'game.load_module("tracks/track8_schnurrstueble.lua")(G)\n', 1),
    ]),
    ("data/drivers.lua", [
        ('  function G.getQuip(drvIdx, key)\n',
         '  --- Strecken-Hook fuer Sprueche. Standard: `fallback` bzw. allgemeiner Fahrer-Spruch.\n'
         '  -- Strecken (z. B. Strecke 8) ueberschreiben dies verkettet in ihrem Daten-Modul.\n'
         '  function G.trackQuip(drvIdx, key, fallback)\n'
         '    if fallback ~= nil then return fallback end\n'
         '    return G.getQuip(drvIdx, key)\n'
         '  end\n\n'
         '  function G.getQuip(drvIdx, key)\n', 1),
    ]),
    ("tracks/track_classic.lua", [
        ('    G.ensureTrackAssets(G.trackIdx)\n    if r3d ~= nil and G.trackIdx == 7 then\n',
         '    G.ensureTrackAssets(G.trackIdx)\n'
         '    -- Generischer Track-Hook: Strecken mit eigenem build() (z. B. Strecke 8)\n'
         '    local tMeta = G.TRACKS[G.trackIdx]\n'
         '    if r3d ~= nil and tMeta and tMeta.build then\n'
         '      tMeta.build()\n'
         '      return\n'
         '    end\n'
         '    if r3d ~= nil and G.trackIdx == 7 then\n', 1),
    ]),
    ("core/state.lua", [
        ('  if r3d and r3d.set_sky_pano then r3d.set_sky_pano(nil) end\n  local spr = G.R3H and G.R3H.spr\n',
         '  if r3d and r3d.set_sky_pano then r3d.set_sky_pano(nil) end\n'
         '  -- Generischer Track-Hook: Strecken geben ihre Sprites selbst frei\n'
         '  for i, tm in ipairs(G.TRACKS) do\n'
         '    if i ~= nextIdx and tm.unloadAssets then tm.unloadAssets() end\n'
         '  end\n'
         '  local spr = G.R3H and G.R3H.spr\n', 1),
        ('  G.unloadUnusedTrackAssets(tIdx)\n',
         '  G.unloadUnusedTrackAssets(tIdx)\n'
         '  local tMeta = G.TRACKS[tIdx]\n'
         '  if r3d ~= nil and tMeta and tMeta.loadAssets then tMeta.loadAssets() end\n', 1),
    ]),
    ("render/renderer3d.lua", [
        ('    local limXMax = (G.trackIdx == 6)',
         '    local tMeta = G.TRACKS[G.trackIdx] or {}\n'
         '    local limXMax = (G.trackIdx == 6)', 1),
        ('    local limYMax = (G.trackIdx == 6) and 95.0 or ((G.trackIdx == 7) and 60.0 or 134.0)\n',
         '    local limYMax = (G.trackIdx == 6) and 95.0 or ((G.trackIdx == 7) and 60.0 or 134.0)\n'
         '    if tMeta.camLim then\n'
         '      limXMax, limZMax = tMeta.camLim.xMax, tMeta.camLim.zMax\n'
         '      limYMin, limYMax = tMeta.camLim.yMin, tMeta.camLim.yMax\n'
         '    end\n', 1),
        ('    r3d.render(G.cam3dX + shakeX, G.cam3dY + shakeY, G.cam3dZ, G.cam3dYaw, G.cam3dPitch, G.camFov3d or 268, skyClear)\n',
         '    if tMeta.skyClear then\n'
         '      tMeta._skyCol = tMeta._skyCol or gfx.rgb(tMeta.skyClear[1], tMeta.skyClear[2], tMeta.skyClear[3])\n'
         '      skyClear = tMeta._skyCol\n'
         '    end\n'
         '    r3d.render(G.cam3dX + shakeX, G.cam3dY + shakeY, G.cam3dZ, G.cam3dYaw, G.cam3dPitch, G.camFov3d or 268, skyClear)\n'
         '    if tMeta.drawDecorWorld then tMeta.drawDecorWorld(now) end\n', 1),
        ('local shY = (rSg and rSg.gap) and ((G.trackIdx == 6 and rSg.jumpId == 2) and -1.0 or (G.trackIdx == 6 and 0.25 or ((G.trackIdx == 7) and 0.35 or 28.0))) or ((it.groundY or it.wy) + 0.50)',
         'local shY = (rSg and rSg.gap) and (rSg.shadowY or ((G.trackIdx == 6 and rSg.jumpId == 2) and -1.0 or (G.trackIdx == 6 and 0.25 or ((G.trackIdx == 7) and 0.35 or 28.0)))) or ((it.groundY or it.wy) + 0.50)', 1),
        ('        elseif k == "smCleaner" then oH = 1.85\n        end\n',
         '        elseif k == "smCleaner" then oH = 1.85\n        end\n'
         '        if ob.h then oH = ob.h end -- Hindernis-Hoehe aus der Strecke\n', 1),
        ('    G.UI.drawRaceHudOverlay(pl, now, lastPlX, lastPlY)\n',
         '    if tMeta.drawDecorScreen then tMeta.drawDecorScreen(now) end\n'
         '    G.UI.drawRaceHudOverlay(pl, now, lastPlX, lastPlY)\n', 1),
    ]),
    ("core/physics.lua", [
        ('          G.showBubble(G.getQuip(r.drv, "wall"), 1.2, G.C.orange)',
         '          G.showBubble(G.trackQuip(r.drv, "wall"), 1.2, G.C.orange)', 1),
        ('        local bTxt = (G.trackIdx == 1) and G.getQuip(r.drv, "boost") or G.TRACKS[G.trackIdx].boostTxt\n',
         '        local bTxt = G.trackQuip(r.drv, "boost", (G.trackIdx == 1) and G.getQuip(r.drv, "boost") or G.TRACKS[G.trackIdx].boostTxt)\n', 1),
        ('        local sTxt = (G.trackIdx == 1) and G.getQuip(plDrv, "start") or G.TRACKS[G.trackIdx].startTxt\n',
         '        local sTxt = G.trackQuip(plDrv, "start", (G.trackIdx == 1) and G.getQuip(plDrv, "start") or G.TRACKS[G.trackIdx].startTxt)\n', 1),
        ('        if sg and sg.slippery and not isAirborne and not G.drifting then\n',
         '        if sg and sg.slippery and not isAirborne then\n'
         '          -- Einmal pro Runde und Eis-Zone ein Hinweis, falls die Strecke einen iceTxt hat\n'
         '          local iceKey = r.lap * 16 + (sg.zone or 0)\n'
         '          local tmIce = G.TRACKS[G.trackIdx]\n'
         '          if tmIce and tmIce.iceTxt and G._iceBubbleKey ~= iceKey then\n'
         '            G._iceBubbleKey = iceKey\n'
         '            G.showBubble(G.trackQuip(pl.drv, "ice", tmIce.iceTxt), 1.4, G.C.padCyan)\n'
         '          end\n'
         '        end\n'
         '        if sg and sg.slippery and not isAirborne and not G.drifting then\n', 1),
        ('and (G.gliderTimer <= 0) and ((G.airAlt or 0) <= 0.15) and ((sg.wy or 0) >= 4.0)',
         'and (G.gliderTimer <= 0) and ((G.airAlt or 0) <= 0.15) and ((sg.wy or 0) >= 4.0)\n'
         '                          and (not sg.solidGround) -- Gelaende neben der Fahrbahn: kein Absturz', 1),
        ('          G.showBubble((G.trackIdx >= 3) and G.TRACKS[G.trackIdx].stallTxt or G.getQuip(pl.drv, "stall"), 1.5, G.C.amber)',
         '          G.showBubble(G.trackQuip(pl.drv, "stall", (G.trackIdx >= 3) and G.TRACKS[G.trackIdx].stallTxt or G.getQuip(pl.drv, "stall")), 1.5, G.C.amber)', 1),
        ('          local bTxt = (G.trackIdx == 1) and G.getQuip(pl.drv, "boost") or G.TRACKS[G.trackIdx].boostTxt\n',
         '          local bTxt = G.trackQuip(pl.drv, "boost", (G.trackIdx == 1) and G.getQuip(pl.drv, "boost") or G.TRACKS[G.trackIdx].boostTxt)\n', 1),
        ('          if G.trackIdx == 6 and curSgAfter.zone == 2 then\n            G.showBubble("KATZENLEITER-GLEITER!", 1.5, G.C.padCyan)\n',
         '          local tmLaunch = G.TRACKS[G.trackIdx]\n'
         '          if tmLaunch and tmLaunch.launchTxt then\n'
         '            G.showBubble(G.trackQuip(r.drv, "jump", tmLaunch.launchTxt), 1.6, G.C.gold)\n'
         '          elseif G.trackIdx == 6 and curSgAfter.zone == 2 then\n'
         '            G.showBubble("KATZENLEITER-GLEITER!", 1.5, G.C.padCyan)\n', 1),
        ('(G.trackIdx >= 3) and G.TRACKS[G.trackIdx].puddleTxt or G.getQuip(r.drv, "puddle"), G.C.blue)',
         'G.trackQuip(r.drv, "puddle", (G.trackIdx >= 3) and G.TRACKS[G.trackIdx].puddleTxt or G.getQuip(r.drv, "puddle")), G.C.blue)', 1),
        ('              if absorbOrSpin(r, 0.90, 0.48, ob.hitTxt, G.C.amber) then sfx.play("hiss") end',
         '              local obHit = ob.hitKey and G.trackQuip(r.drv, ob.hitKey, ob.hitTxt) or ob.hitTxt\n'
         '              if absorbOrSpin(r, 0.90, 0.48, obHit, G.C.amber) then sfx.play("hiss") end', 1),
        ('              G.showBubble(ob.okTxt, 1.3, G.C.green)',
         '              G.showBubble(ob.okKey and G.trackQuip(r.drv, ob.okKey, ob.okTxt) or ob.okTxt, 1.3, G.C.green)', 1),
        ('      G.showBubble(G.getQuip(pl.drv, "pass"), 1.4, G.C.green)',
         '      G.showBubble(G.trackQuip(pl.drv, "pass"), 1.4, G.C.green)', 1),
        ('          local tbl = (G.trackIdx == 7) and G.Z7_CALLOUTS',
         '          local tmZone = G.TRACKS[G.trackIdx]\n'
         '          local tbl = (tmZone and tmZone.zoneCallouts) or (G.trackIdx == 7) and G.Z7_CALLOUTS', 1),
    ]),
    ("render/ui.lua", [
        ('sub = "7 Rennen · Lola-Cup", sub2 = (bp > 0) and string.format("Rekord: %d/70 (%s)", bp, mTxt)',
         'sub = #G.TRACKS .. " Rennen · Lola-Cup", sub2 = (bp > 0) and string.format("Rekord: %d/%d (%s)", bp, #G.TRACKS * G.GP_POINTS[1], mTxt)', 1),
        ('        gfx.text(24, 48, "LOLA-CUP · ALLE 7 RENNEN", C.amber, 2)\n        for tr = 1, #G.TRACKS do\n          local ry = 76 + (tr - 1) * 26\n',
         '        gfx.text(24, 48, "LOLA-CUP · ALLE " .. #G.TRACKS .. " RENNEN", C.amber, 2)\n'
         '        local rowH = (#G.TRACKS > 7) and 23 or 26\n'
         '        for tr = 1, #G.TRACKS do\n'
         '          local ry = ((#G.TRACKS > 7) and 72 or 76) + (tr - 1) * rowH\n', 1),
        ('string.format("Rekord (%s): %d/70 Pkt · %s", G.SPEED_TIERS[G.speedTier].short, bp, mTxt)',
         'string.format("Rekord (%s): %d/%d Pkt · %s", G.SPEED_TIERS[G.speedTier].short, bp, #G.TRACKS * G.GP_POINTS[1], mTxt)', 1),
        ('        for tr = 1, 7 do\n          local row = math.floor((tr - 1) / 2); local col = (tr - 1) % 2\n          local bx = 20 + col * 196; local by = 58 + row * 48\n          local bw = (tr == 7) and 384 or 188\n',
         '        local nTr = #G.TRACKS\n'
         '        for tr = 1, nTr do\n'
         '          local row = math.floor((tr - 1) / 2); local col = (tr - 1) % 2\n'
         '          local bx = 20 + col * 196; local by = 58 + row * 48\n'
         '          local bw = (tr == nTr and nTr % 2 == 1) and 384 or 188\n', 1),
        ('      drawCursorBox(434, 206, 184, 32, f == 8, false, C.card, C.border)',
         '      drawCursorBox(434, 206, 184, 32, f == MP.FOCUS_KART, false, C.card, C.border)', 1),
        ('      drawCursorBox(434, 246, 184, 46, f == 9, false, C.orange, C.amber)',
         '      drawCursorBox(434, 246, 184, 46, f == MP.FOCUS_START, false, C.orange, C.amber)', 1),
        ('    if G.use3d and G.trackIdx == 7 then\n',
         '    local tmMap = G.TRACKS[G.trackIdx]\n'
         '    if G.use3d and tmMap and tmMap.drawMinimapDecor then\n'
         '      tmMap.drawMinimapDecor()\n'
         '    elseif G.use3d and G.trackIdx == 7 then\n', 1),
        ('    local barC = (G.trackIdx == 2 or G.trackIdx == 6)',
         '    local tmHud = G.TRACKS[G.trackIdx]\n'
         '    local barC = (tmHud and tmHud.hudCol) and gfx.rgb(tmHud.hudCol[1], tmHud.hudCol[2], tmHud.hudCol[3]) or (G.trackIdx == 2 or G.trackIdx == 6)', 1),
        ('        local zNames = (G.trackIdx == 7) and G.Z7_NAMES',
         '        local tmZn = G.TRACKS[G.trackIdx]\n'
         '        local zNames = (tmZn and tmZn.zoneNames) or (G.trackIdx == 7) and G.Z7_NAMES', 1),
        ('isGp and "STRECKEN: ALLE 7 (LOLA-CUP)" or "STRECKE WAEHLEN:", C.muted, 1)\n      for tr = 1, 7 do\n',
         'isGp and ("STRECKEN: ALLE " .. #G.TRACKS .. " (LOLA-CUP)") or "STRECKE WAEHLEN:", C.muted, 1)\n'
         '      for tr = 1, #G.TRACKS do\n', 1),
    ]),
    ("core/mp.lua", [
        ('local MP = G.MP\n',
         'local MP = G.MP\n'
         '  -- Fokus-Indizes der Buttons in Menue-Schritt 4 (Strecken belegen 1..#G.TRACKS)\n'
         '  MP.FOCUS_KART, MP.FOCUS_START = 101, 102\n', 1),
        ('      MP.menuFocus = (G.gameMode == "gp") and 9 or G.clamp(G.trackIdx or 1, 1, #G.TRACKS)',
         '      MP.menuFocus = (G.gameMode == "gp") and MP.FOCUS_START or G.clamp(G.trackIdx or 1, 1, #G.TRACKS)', 1),
        ('        for tr = 1, 7 do\n          local row = math.floor((tr - 1) / 2); local col = (tr - 1) % 2\n          local bx = 20 + col * 196; local by = 58 + row * 48\n          local bw = (tr == 7) and 384 or 188\n',
         '        local nTr = #G.TRACKS\n'
         '        for tr = 1, nTr do\n'
         '          local row = math.floor((tr - 1) / 2); local col = (tr - 1) % 2\n'
         '          local bx = 20 + col * 196; local by = 58 + row * 48\n'
         '          local bw = (tr == nTr and nTr % 2 == 1) and 384 or 188\n', 1),
        ('''        if G.gameMode == "gp" then
          if mvU then f = 8
          elseif mvD then f = 9 end
        else
          if f <= 7 then
            if f == 7 then
              if mvR then f = 9
              elseif mvU then f = 5 end
            else
              local r = math.floor((f - 1) / 2); local c = (f - 1) % 2
              if mvL and c == 1 then f = f - 1
              elseif mvR then f = (c == 0) and (f + 1) or 9
              elseif mvU and r > 0 then f = f - 2
              elseif mvD then f = (r < 2) and (f + 2) or 7 end
            end
            if f <= 7 then G.trackIdx = f; game.save_kv("track", G.trackIdx) end
          else
            if mvL then f = G.clamp(G.trackIdx or 2, 1, 7)
            elseif mvU then f = 8
            elseif mvD then f = 9 end
          end
        end
''', '''        local FK, FS = MP.FOCUS_KART, MP.FOCUS_START
        local nTr = #G.TRACKS
        if G.gameMode == "gp" then
          if mvU then f = FK
          elseif mvD then f = FS end
        else
          if f <= nTr then
            -- 2-spaltiges Raster; bei ungerader Anzahl ist die letzte Strecke breit
            local r = math.floor((f - 1) / 2); local c = (f - 1) % 2
            local lastRow = math.floor((nTr - 1) / 2)
            local wide = (f == nTr) and (nTr % 2 == 1)
            if mvL and c == 1 then f = f - 1
            elseif mvR then f = (c == 0 and not wide and f < nTr) and (f + 1) or FS
            elseif mvU and r > 0 then f = f - 2
            elseif mvD and r < lastRow then f = math.min(nTr, f + 2) end
            if f <= nTr then G.trackIdx = f; game.save_kv("track", G.trackIdx) end
          else
            if mvL then f = G.clamp(G.trackIdx or 2, 1, nTr)
            elseif mvU then f = FK
            elseif mvD then f = FS end
          end
        end
''', 1),
        ('        if f == 8 then\n          MP.setMenuStep(3)\n        else\n          if G.gameMode == "single" and f >= 1 and f <= 7 then',
         '        if f == MP.FOCUS_KART then\n          MP.setMenuStep(3)\n        else\n          if G.gameMode == "single" and f >= 1 and f <= #G.TRACKS then', 1),
        ('          for tr = 1, 7 do\n            local bx = 342 + ((tr - 1) % 4) * 69',
         '          for tr = 1, #G.TRACKS do\n            local bx = 342 + ((tr - 1) % 4) * 69', 1),
    ]),
]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--root", default=str(ROOT))
    a = ap.parse_args()
    root = Path(a.root)
    results = {}
    errors = []
    for rel, reps in PATCHES:
        p = root / rel
        raw = p.read_bytes().decode("utf-8")
        crlf = "\r\n" in raw
        txt = raw.replace("\r\n", "\n")
        for old, new, cnt in reps:
            if new in txt and old not in txt:
                continue  # bereits angewendet
            n = txt.count(old)
            if n != cnt:
                errors.append(f"{rel}: Anker {n}x statt {cnt}x gefunden:\n    {old[:110]!r}")
                continue
            txt = txt.replace(old, new)
        results[p] = txt.replace("\n", "\r\n") if crlf else txt
    if errors:
        print("ABBRUCH - nichts geschrieben:\n  " + "\n  ".join(errors))
        return 1
    for p, txt in results.items():
        if not a.dry_run:
            p.write_bytes(txt.encode("utf-8"))
        print(("pruefe " if a.dry_run else "gepatcht ") + str(p.relative_to(root)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
