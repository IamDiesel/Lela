"""Stellt die gemeinsamen Lola-Kart-Module auf den Neuaufbau von Strecke 5 (Wohnzimmer) um.

Strecke 5 nutzt jetzt die generischen Track-Hooks (build, Assets, Minimap) aus
tracks/track5_zoomies.lua. Dieses Skript
  * entfernt die alten Track-5-Sonderfaelle (Asset-Block, Build-Dispatch, Minimap,
    Sprungtexte nach festen Segmentnummern, Fahrbahn-Palette C.z5Pal),
  * ergaenzt vier generische Segment-Felder:
      seg.camMaxY    - Kameradeckel fuer niedrige Tunnel (Sofa-Unterwelt)
      seg.launchTxt  - Ansage je Absprung (statt einer pro Strecke)
      seg.rampTxt / seg.megaRamp - Text bzw. Mega-Hopser fuer Sprungrampen
      seg.ballistic  - Rampensprung: Flugbahn folgt der Strecke (Wurfparabel), kein Gleiter
  * aktualisiert Zonen-Namen und Ansagen von Strecke 5.

Jede Ersetzung prueft ihren Anker exakt; fehlt einer, wird nichts geschrieben.
Voraussetzung: tools/apply_track8_integration.py wurde bereits angewendet.

Aufruf:  python tools/apply_track5_integration.py [--dry-run]
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "sd_games_examples" / "lola_kart"

PATCHES: list[tuple[str, list[tuple[str, str, int]]]] = [
    ("data/config.lua", [
        ('''  G.Z5_NAMES = {
    "TEPPICH-START", "DOBBY-TUNNEL", "SOFA-UNTERWELT", "ESSTISCH-SKYWAY",
    "TV & VINYL", "BASS-BOX", "BALKON-SKYWAY", "ROTES L-SOFA",
  }
  G.Z5_CALLOUTS = {
    [2] = "DOBBYS TV-TUNNEL! VOLLGAS!",
    [3] = "TUNNEL UNTERM ROTEN SOFA!",
    [4] = "HOCH AUF DEN ESSTISCH!",
    [5] = "TV-MOEBEL & PLATTENSPIELER!",
    [6] = "UEBER DIE BASS-BOX!",
    [7] = "PANORAMA AM BALKONFENSTER!",
    [8] = "AB AUFS ROTE L-SOFA!",
  }''', '''  G.Z5_NAMES = {
    "TEPPICH-START", "UNTERM ESSTISCH", "KRATZBAUM-ECKE", "SOFA-UNTERWELT",
    "HOLZBRETT-RAMPE", "ESSTISCH-SKYWAY", "KRATZBAUM-GIPFEL", "ROTES L-SOFA",
  }
  G.Z5_CALLOUTS = {
    [2] = "AB UNTER DEN ESSTISCH!",
    [3] = "SCHARF UM DEN KRATZBAUM!",
    [4] = "TUNNEL UNTERM ROTEN SOFA!",
    [5] = "HOCH AUF DEN ESSTISCH!",
    [6] = "UEBER DEN ESSTISCH! VORSICHT, WASSERGLAS!",
    [7] = "KATZENSPRUNG AUF DEN KRATZBAUM!",
    [8] = "SOFA, FENSTER & KISSEN-RUTSCHE!",
  }''', 1),
    ]),
    ("core/state.lua", [
        ('''    if nextIdx ~= 5 and spr.z5Ready then
      spr.z5Ready = false
      spr.plant = freeSprSlot(spr.plant)
      spr.floorlamp = freeSprSlot(spr.floorlamp)
      spr.bearBasket = freeSprSlot(spr.bearBasket)
      spr.carafe = freeSprSlot(spr.carafe)
    end
''', '', 1),
        ('''  elseif tIdx == 5 then
    if not G.sprRoboVac then G.sprRoboVac = gfx.load_sprite("sprites/robo_vac.png") end
    if not G.sprCatTree then G.sprCatTree = gfx.load_sprite("sprites/cat_tree.png") end
''', '''  elseif tIdx == 5 then
    if not G.sprRoboVac then G.sprRoboVac = gfx.load_sprite("sprites/robo_vac.png") end
''', 1),
        ('''  if r3d ~= nil and tIdx == 5 and not G.R3H.spr.z5Ready then
    G.R3H.spr.z5Ready      = true
    G.R3H.spr.glider       = G.R3H.spr.glider or gfx.load_sprite("sprites/prop_glider.png")
    G.R3H.spr.windowLiving = gfx.load_sprite("sprites/prop_window_living.png")
    G.R3H.spr.plant        = gfx.load_sprite("sprites/prop_plant.png")
    G.R3H.spr.floorlamp  = gfx.load_sprite("sprites/prop_floorlamp.png")
    G.R3H.spr.bearBasket = gfx.load_sprite("sprites/prop_bear_basket.png")
    G.R3H.spr.carafe     = gfx.load_sprite("sprites/prop_carafe.png")
  end

''', '', 1),
    ]),
    ("tracks/track_classic.lua", [
        ('''    elseif r3d ~= nil and G.trackIdx == 5 then
      G.buildZoomies3D()
      return
    end''', '''    end''', 1),
    ]),
    ("core/physics.lua", [
        ('''          local tmLaunch = G.TRACKS[G.trackIdx]
          if tmLaunch and tmLaunch.launchTxt then
            G.showBubble(G.trackQuip(r.drv, "jump", tmLaunch.launchTxt), 1.6, G.C.gold)''',
         '''          local tmLaunch = G.TRACKS[G.trackIdx]
          local launchTxt = curSgAfter.launchTxt or (tmLaunch and tmLaunch.launchTxt)
          if launchTxt then
            G.showBubble(G.trackQuip(r.drv, "jump", launchTxt), 1.6, G.C.gold)''', 1),
        ('''          elseif G.trackIdx == 5 then
            G.showBubble("BASS-MEGA-SPRUNG!!", 1.6, G.C.gold)
''', '', 1),
        ('''          local mega = (G.trackIdx == 5 and segIdx >= 320 and segIdx <= 334)''',
         '''          local mega = (sg.megaRamp == true)''', 1),
        # Rampensprung (seg.ballistic): Flugbahn = Parabel der Strecke, kein Gleiter / Trampolin-Impuls
        ('''          G.R3H.airJumpId = nxtJId
          G.gliderTimer = math.max(G.gliderTimer, 2.8)
          G.airVy = math.max(G.airVy, 7.4)
          G.airAlt = math.max(G.airAlt, 0.55)
          G.gliderOpen = math.max(G.gliderOpen, 0.04)
          if G.hopZ < 14 then G.hopVz = 235 end
          sfx.play("glider")''',
         '''          G.R3H.airJumpId = nxtJId
          if curSgAfter.ballistic then
            -- Rampensprung: die Strecke gibt die Wurfparabel vor, nur ein kleiner Abstoss
            G.airVy = math.max(G.airVy, 1.6)
            sfx.play("hop")
          else
            G.gliderTimer = math.max(G.gliderTimer, 2.8)
            G.airVy = math.max(G.airVy, 7.4)
            G.airAlt = math.max(G.airAlt, 0.55)
            G.gliderOpen = math.max(G.gliderOpen, 0.04)
            if G.hopZ < 14 then G.hopVz = 235 end
            sfx.play("glider")
          end''', 1),
        ('''          else
            G.gliderTimer = math.max(G.gliderTimer, 0.45)
          end''',
         '''          elseif not curSgAfter.ballistic then
            G.gliderTimer = math.max(G.gliderTimer, 0.45)
          end''', 1),
        ('''          local jTxt = (G.trackIdx == 4) and "FLUG-SPRUNG IM MONDSCHEIN!" or
                       ((G.trackIdx == 5) and (mega and "BASS-MEGA-SPRUNG!" or "MOEBEL-RAMPE! HUI!") or G.getQuip(pl.drv, "jump"))''',
         '''          local jTxt = sg.rampTxt or ((G.trackIdx == 4) and "FLUG-SPRUNG IM MONDSCHEIN!" or G.trackQuip(pl.drv, "jump"))''', 1),
    ]),
    ("render/renderer3d.lua", [
        ('''        maxCamY = 16.0
      end
      if tyCam > maxCamY then tyCam = maxCamY end''', '''        maxCamY = 16.0
      end
      if seg and seg.camMaxY and seg.camMaxY < maxCamY then maxCamY = seg.camMaxY end
      if tyCam > maxCamY then tyCam = maxCamY end''', 1),
    ]),
    ("render/ui.lua", [
        ('''    elseif G.use3d then
      gfx.rect(561, 37, 12, 26, C.z5TunSofaBg)
      gfx.rect(573, 57,  4,  6, C.z5TunSofaBg)
      gfx.rect(581, 14, 22, 17, C.kibble)
      gfx.rect(606, 36, 13, 16, C.silverDk)
      gfx.rect(610, 61,  9,  6, C.shadow)
    end''', '''    end''', 1),
    ]),
]

# Die alte Fahrbahn-Palette C.z5Pal wird nur noch von der alten Strecke 5 genutzt.
Z5PAL_RE = re.compile(r"    C\.z5Pal = \{\n(?:      \[\d\] = \{[^\n]*\},\n){8}    \}\n\n")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--root", default=str(ROOT))
    a = ap.parse_args()
    root = Path(a.root)
    results, errors = {}, []
    for rel, reps in PATCHES:
        p = root / rel
        raw = p.read_bytes().decode("utf-8")
        crlf = "\r\n" in raw
        txt = raw.replace("\r\n", "\n")
        for old, new, cnt in reps:
            if old not in txt and (new == "" or new in txt):
                continue  # bereits angewendet
            n = txt.count(old)
            if n != cnt:
                errors.append(f"{rel}: Anker {n}x statt {cnt}x gefunden:\n    {old[:110]!r}")
                continue
            txt = txt.replace(old, new)
        if rel == "data/config.lua":
            txt, n = Z5PAL_RE.subn("", txt)
            if n != 1 and "C.z5Pal" in txt:
                errors.append("data/config.lua: Block C.z5Pal nicht eindeutig gefunden")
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
