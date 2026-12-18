return function(G)
  local C, MP, FX = G.C, G.MP, G.FX
  local clamp = G.clamp
  local UI = {}
  G.UI = UI

  local function drawStatDots(x, y, val, col)
    for s = 1, 5 do
      gfx.rect(x + (s - 1) * 18, y, 15, 7, (s <= val) and col or C.card)
    end
  end

  local function drawCursorBox(x, y, w, h, focused, selected, baseFill, baseRim)
    local fill = selected and C.cardSel or (baseFill or C.card)
    local rim  = selected and C.orange or (baseRim or C.border)
    gfx.rect_outline(x, y, w, h, fill, rim)
    if focused then
      gfx.rect(x, y, w, 2, C.padCyan)
      gfx.rect(x, y + h - 2, w, 2, C.padCyan)
      gfx.rect(x, y, 2, h, C.padCyan)
      gfx.rect(x + w - 2, y, 2, h, C.padCyan)
    end
  end

  function UI.drawMenu()
    gfx.gradient(14, 24, 46, 26, 44, 82)
    local step = G.menuStep or 1
    local f    = MP.menuFocus or 1
    local now  = game.time()

    -- 1) Gemeinsame 4-Schritt-Leiste oben
    local stepTitles = { "1. MODUS", "2. FAHRER", "3. KART", "4. STRECKE" }
    for s = 1, 4 do
      local sx = 12 + (s - 1) * 156
      local act = (step == s)
      local done = (s < step)
      local fill = act and C.blue or (done and C.cardSel or C.card)
      local rim  = act and C.padCyan or (done and C.green or C.border)
      gfx.rect_outline(sx, 4, 148, 22, fill, rim)
      local prefix = act and "> " or (done and "OK " or "")
      local lbl = prefix .. stepTitles[s]
      gfx.text(sx + math.floor((148 - gfx.text_width(lbl, 1)) / 2), 11, lbl, act and C.white or (done and C.amber or C.muted), 1)
    end

    if step == 1 then
      -- Schritt 1: Modus (1=GP, 2=Einzel, 3=WLAN)
      local netIp = (net and net.local_ip) and net.local_ip() or ""
      local md = G.gpBestMedal[G.speedTier] or 0
      local mTxt = (md == 1) and "GOLD" or ((md == 2) and "SILBER" or ((md == 3) and "BRONZE" or "POKAL"))
      local bp = G.gpBestPts[G.speedTier] or 0
      local cards = {
        { title = "GRAND PRIX", sub = #G.TRACKS .. " Rennen · Lola-Cup", sub2 = (bp > 0) and string.format("Rekord: %d/%d (%s)", bp, #G.TRACKS * G.GP_POINTS[1], mTxt) or "Noch kein Pokal", sel = (G.gameMode == "gp"), col = C.orange },
        { title = "EINZELRENNEN", sub = "Freie Streckenwahl", sub2 = "4x 2D + 3x echte 3D-Welt", sel = (G.gameMode == "single"), col = C.blue },
        { title = "WLAN 2-6P", sub = "Mehrspieler im WLAN", sub2 = (netIp ~= "") and netIp or "Lokal verfuegbar", sel = false, col = C.greenDk },
      }
      for i = 1, 3 do
        local cx = 12 + (i - 1) * 208
        local c = cards[i]
        local foc = (f == i)
        drawCursorBox(cx, 38, 200, 146, foc, c.sel, C.panel, C.border)
        if c.sel then
          gfx.rect_outline(cx + 150, 44, 42, 16, C.greenDk, C.green)
          gfx.text(cx + 156, 48, "AKTIV", C.white, 1)
        end
        local ttl = (foc and "> " or "") .. c.title
        gfx.text(cx + math.floor((200 - gfx.text_width(ttl, 1)) / 2), 80, ttl, foc and C.padCyan or (c.sel and C.amber or C.white), 1)
        gfx.text(cx + math.floor((200 - gfx.text_width(c.sub, 1)) / 2), 106, c.sub, C.white, 1)
        gfx.text(cx + math.floor((200 - gfx.text_width(c.sub2, 1)) / 2), 126, c.sub2, C.muted, 1)
        local actHint = (i == 3) and "[A] LOBBY" or "[A] WEITER"
        gfx.text(cx + math.floor((200 - gfx.text_width(actHint, 1)) / 2), 160, actHint, foc and C.amber or C.silverDk, 1)
      end

      -- Reihe 2: Tempo (4), KI (5), Optionen (6)
      local tier = G.SPEED_TIERS[G.speedTier] or G.SPEED_TIERS[1]
      local diff = G.AI_DIFFS[G.aiDiff] or G.AI_DIFFS[2]
      local row2 = {
        { lbl = "TEMPOSTUFE", val = tier.name .. " (" .. tier.short .. ")", hint = "< / > wechseln", col = C.amber },
        { lbl = "KI-STAERKE", val = diff.short, hint = "< / > wechseln", col = (G.aiDiff == 3) and C.red or C.green },
        { lbl = "OPTIONEN", val = (MP.RES_NAMES[G.res3dMode] or "640p"), hint = (G.sharpFilter and "Scharf" or "Weich") .. (G.imuOn and " · IMU" or ""), col = C.padCyan },
      }
      for i = 1, 3 do
        local cx = 12 + (i - 1) * 208
        local foc = (f == 3 + i)
        drawCursorBox(cx, 196, 200, 66, foc, false, C.panel, C.border)
        gfx.text(cx + 12, 205, (foc and "> " or "") .. row2[i].lbl, C.muted, 1)
        gfx.text(cx + 12, 224, row2[i].val, row2[i].col, 1)
        gfx.text(cx + 12, 244, row2[i].hint, foc and C.white or C.silverDk, 1)
      end

      drawCursorBox(180, 270, 280, 34, f == 7, false, C.orange, C.amber)
      local nx = "WEITER ZU FAHRER >"
      gfx.text(180 + math.floor((280 - gfx.text_width(nx, 1)) / 2), 283, nx, C.white, 1)

    elseif step == 2 then
      -- Schritt 2: 3x3 Fahrer + rechte Vorschau mit Eingeloggt-Markierung
      local gx0, gy0, cw, ch, gap = 12, 36, 124, 84, 6
      for i = 1, #G.DRIVERS do
        local r = math.floor((i - 1) / 3); local c = (i - 1) % 3
        local x = gx0 + c * (cw + gap); local y = gy0 + r * (ch + gap)
        local sel = (i == G.selDriver)
        local foc = (f == i)
        drawCursorBox(x, y, cw, ch, foc, sel, C.panel, C.border)
        if sel then
          gfx.rect_outline(x + cw - 26, y + 4, 22, 13, C.greenDk, C.green)
          gfx.text(x + cw - 21, y + 7, "OK", C.white, 1)
        end
        G.drawModularKart2D(1, i, x + math.floor(cw * 0.5), y + 66, 0.62, 0, G.H, "front", false, 0)
        local nm = (foc and "> " or "") .. G.DRIVERS[i].name
        gfx.text(x + math.floor((cw - gfx.text_width(nm, 1)) / 2), y + ch - 13, nm, foc and C.padCyan or (sel and C.amber or C.white), 1)
      end

      local showDrv = (f >= 1 and f <= 9) and f or G.selDriver
      local drv = G.DRIVERS[showDrv] or G.DRIVERS[1]
      local isLogged = (showDrv == G.selDriver)
      gfx.rect_outline(408, 36, 220, 264, C.panel, C.border)
      gfx.text(420, 46, isLogged and "EINGELOGGT [OK]" or "VORSCHAU:", isLogged and C.green or C.padCyan, 1)
      gfx.rect_outline(418, 60, 200, 128, C.card, isLogged and C.orange or C.border)
      local bob = math.sin(now * 6) * 1.2
      G.drawModularKart2D(1, showDrv, 518, 166 + bob, 1.06, 0, G.H, "front", false, 0)
      gfx.text(420, 198, drv.name, C.amber, 2)
      local qp = G.getQuip(showDrv, "start")
      if #qp > 31 then qp = string.sub(qp, 1, 30) .. "." end
      gfx.text(420, 224, qp, C.white, 1)

      drawCursorBox(418, 254, 200, 38, f == 10, false, C.orange, C.amber)
      local bLbl = isLogged and "WEITER ZU KART >" or "EINLOGGEN & WEITER >"
      gfx.text(418 + math.floor((200 - gfx.text_width(bLbl, 1)) / 2), 269, bLbl, C.white, 1)

    elseif step == 3 then
      -- Schritt 3: Kart & Lackfarbe
      local showKart = (f >= 1 and f <= 4) and f or G.selKart
      local krt = G.KARTS[showKart] or G.KARTS[1]
      local col = G.KART_COLORS[G.selKartCol] or G.KART_COLORS[1]
      G.refreshKartSlot(2, showKart, G.selKartCol)
      local prevSlot = (showKart == G.selKart) and 1 or 2

      gfx.rect_outline(12, 36, 256, 264, C.panel, C.border)
      gfx.rect_outline(20, 44, 240, 122, C.card, (showKart == G.selKart) and C.orange or C.border)
      local bob = math.sin(now * 7) * 1.1
      local gPhase = math.floor(now * 0.72) % 3
      local gAng = (gPhase == 0) and "soft" or ((gPhase == 1) and "turn" or "drift")
      G.drawModularKart2D(prevSlot, G.selDriver, 80, 144 + bob, 1.02, 0, G.H, "front", false, 0)
      G.drawModularKart2D(prevSlot, G.selDriver, 198, 144 + bob, 1.02, 0, G.H, gAng, false, 0)
      gfx.text(22, 173, krt.name .. " · " .. col.name, C.white, 1)
      gfx.text(22, 187, krt.tag, C.amber, 1)

      local sLabels = { "Tempo", "Beschl.", "Drift", "Offroad" }
      local sCols   = { C.padCyan, C.green, C.pink, C.amber }
      for i = 1, 4 do
        local ry = 210 + (i - 1) * 21
        gfx.text(22, ry, sLabels[i], C.muted, 1)
        drawStatDots(84, ry + 1, krt.stats[i] or 3, sCols[i])
      end

      gfx.rect_outline(274, 36, 354, 264, C.panel, C.border)
      gfx.text(282, 45, "KART-MODELL WAEHLEN:", C.amber, 1)
      for k = 1, #G.KARTS do
        local row = math.floor((k - 1) / 2); local colI = (k - 1) % 2
        local bx = 282 + colI * 171; local by = 60 + row * 48
        local active = (G.selKart == k)
        local foc = (f == k)
        drawCursorBox(bx, by, 166, 42, foc, active, C.card, C.border)
        if active then
          gfx.rect_outline(bx + 140, by + 4, 22, 12, C.greenDk, C.green)
          gfx.text(bx + 145, by + 6, "OK", C.white, 1)
        end
        gfx.text(bx + 8, by + 8, (foc and "> " or "") .. G.KARTS[k].name, foc and C.padCyan or C.white, 1)
        gfx.text(bx + 8, by + 24, G.KARTS[k].tag, active and C.amber or C.muted, 1)
      end

      gfx.text(282, 164, "LACKFARBE: " .. col.name .. " (< / >)", C.amber, 1)
      for cI = 1, #G.KART_COLORS do
        local bx = 282 + (cI - 1) * 42
        local active = (G.selKartCol == cI)
        local foc = (f == 4 + cI)
        local kc2 = G.KART_COLORS[cI]
        drawCursorBox(bx, 180, 38, 38, foc, active, C.card, C.border)
        gfx.rect_outline(bx + 5, 185, 28, 28, kc2.c565 or C.pink, active and C.white or C.padDark)
        if active then gfx.text(bx + 13, 195, "OK", (cI == 8 or cI == 5) and C.black or C.white, 1) end
      end

      drawCursorBox(282, 250, 110, 42, f == 13, false, C.card, C.border)
      gfx.text(282 + math.floor((110 - gfx.text_width("< ZURUECK", 1)) / 2), 267, "< ZURUECK", C.white, 1)

      drawCursorBox(400, 250, 220, 42, f == 14, false, C.orange, C.amber)
      local nx = "WEITER ZU STRECKE >"
      gfx.text(400 + math.floor((220 - gfx.text_width(nx, 1)) / 2), 267, nx, C.white, 1)

    else
      -- Schritt 4: Strecke (Einzel) oder Lola-Cup (GP) + Start
      gfx.rect_outline(12, 36, 404, 264, C.panel, C.border)
      if G.gameMode == "gp" then
        gfx.text(24, 48, "LOLA-CUP · ALLE " .. #G.TRACKS .. " RENNEN", C.amber, 2)
        local rowH = (#G.TRACKS > 7) and 23 or 26
        for tr = 1, #G.TRACKS do
          local ry = ((#G.TRACKS > 7) and 72 or 76) + (tr - 1) * rowH
          local is3d = (tr >= 5)
          gfx.rect_outline(24, ry, 380, 22, C.card, is3d and C.padCyan or C.border)
          gfx.text(34, ry + 7, tr .. ". " .. G.TRACKS[tr].name, C.white, 1)
          gfx.text(346, ry + 7, is3d and "[3D]" or "[2D]", is3d and C.padCyan or C.muted, 1)
        end
        local md = G.gpBestMedal[G.speedTier] or 0
        local mTxt = (md == 1) and "GOLD" or ((md == 2) and "SILBER" or ((md == 3) and "BRONZE" or "KEIN POKAL"))
        local bp = G.gpBestPts[G.speedTier] or 0
        gfx.text(24, 268, string.format("Rekord (%s): %d/%d Pkt · %s", G.SPEED_TIERS[G.speedTier].short, bp, #G.TRACKS * G.GP_POINTS[1], mTxt), C.green, 1)
      else
        gfx.text(20, 44, "STRECKE WAEHLEN:", C.amber, 1)
        local nTr = #G.TRACKS
        for tr = 1, nTr do
          local row = math.floor((tr - 1) / 2); local col = (tr - 1) % 2
          local bx = 20 + col * 196; local by = 58 + row * 48
          local bw = (tr == nTr and nTr % 2 == 1) and 384 or 188
          local active = (G.trackIdx == tr)
          local foc = (f == tr)
          local is3d = (tr >= 5)
          drawCursorBox(bx, by, bw, 42, foc, active, C.card, is3d and C.blue or C.border)
          local lbl = (foc and "> " or "") .. tr .. ": " .. G.TRACKS[tr].name
          gfx.text(bx + 8, by + 8, lbl, foc and C.padCyan or C.white, 1)
          local bt = (G.bestTenths[tr] and G.bestTenths[tr][G.speedTier] or 0) / 10.0
          local sub = (is3d and "3D · " or "2D · ") .. "Best: " .. G.fmtTime(bt)
          gfx.text(bx + 8, by + 25, sub, active and C.amber or C.muted, 1)
        end
        gfx.text(20, 268, "Tipp: Mit D-Pad waehlen, [A] startet sofort!", C.muted, 1)
      end

      -- Rechte Zusammenfassung & Start-CTA
      local drv = G.DRIVERS[G.selDriver] or G.DRIVERS[1]
      local krt = G.KARTS[G.selKart] or G.KARTS[1]
      gfx.rect_outline(424, 36, 204, 264, C.panel, C.border)
      G.drawModularKart2D(1, G.selDriver, 526, 122, 0.88, 0, G.H, "front", false, 0)
      gfx.text(436, 134, drv.name, C.amber, 1)
      gfx.text(436, 149, krt.name, C.white, 1)
      gfx.text(436, 166, G.SPEED_TIERS[G.speedTier].short .. " · " .. G.AI_DIFFS[G.aiDiff].name, C.padCyan, 1)
      gfx.text(436, 182, MP.RES_NAMES[G.res3dMode] or "640p", C.muted, 1)

      drawCursorBox(434, 206, 184, 32, f == MP.FOCUS_KART, false, C.card, C.border)
      gfx.text(434 + math.floor((184 - gfx.text_width("< KART AENDERN", 1)) / 2), 218, "< KART AENDERN", C.white, 1)

      drawCursorBox(434, 246, 184, 46, f == MP.FOCUS_START, false, C.orange, C.amber)
      local st = (G.gameMode == "gp") and "CUP STARTEN!" or "STARTEN!"
      gfx.text(434 + math.floor((184 - gfx.text_width(st, 2)) / 2), 262, st, C.white, 2)
    end

    -- Gemeinsame Fusszeile
    local hint = MP.hasPad and "[D-PAD] Waehlen · [A] Weiter · [B] Zurueck" or "Antippen zum Waehlen · Oben Schritt antippen"
    gfx.text(14, 316, hint, C.muted, 1)
    gfx.rect_outline(526, 310, 102, 20, C.card, C.padCyan)
    gfx.text(526 + math.floor((102 - gfx.text_width("OPTIONEN", 1)) / 2), 316, "OPTIONEN", C.padCyan, 1)
  end

  function UI.drawGarage()
    UI.drawMenu()
  end

  function UI.drawRaceHudOverlay(pl, now, lastPlX, lastPlY)
    if (pl.boostTimer > 0) or (pl.starTimer > 0) or ((pl.draftTimer or 0) > 0.30) then
      local slCol = (pl.starTimer > 0) and C.gold
                 or (((pl.draftTimer or 0) > 0.30 and pl.boostTimer <= 0) and C.white
                 or ((G.trackIdx == 2) and C.t2Pad or ((G.trackIdx == 3) and C.t3Pad or ((G.trackIdx == 4) and C.t4Pad or C.padCyan))))
      local ph = math.floor(now * 28) % 24
      for i = 0, 3 do
        local yL = 136 + i * 38 + ph
        gfx.line(0, yL, 42, yL + 16, slCol)
        gfx.line(G.W, yL, G.W - 42, yL + 16, slCol)
      end
    end

    -- Minimap oben rechts
    gfx.rect_alpha(548, 8, 82, 74, C.padDark, 155)
    gfx.rect_outline(548, 8, 82, 74, C.padDark, C.border)
    local tmMap = G.TRACKS[G.trackIdx]
    if G.use3d and tmMap and tmMap.drawMinimapDecor then
      tmMap.drawMinimapDecor()
    elseif G.use3d and G.trackIdx == 7 then
      gfx.rect(592, 31, 6, 22, C.silverDk)
      gfx.rect(610, 26, 4, 24, C.silverDk)
      gfx.rect(580, 20, 12, 8, C.silverDk)
      gfx.rect(578, 63, 18, 7, C.blue)
    elseif G.use3d and G.trackIdx == 6 then
      gfx.rect(565, 11, 27, 8, C.silverDk)
      gfx.rect(561, 23, 9, 13, C.z5TunSofaBg)
      gfx.rect(589, 36, 11, 14, C.silverDk)
      gfx.rect(604, 12, 12, 14, C.silverDk)
      gfx.rect(569, 47, 12, 9, C.amber)
      gfx.rect(554, 61, 68, 6, C.blue)
      gfx.rect(562, 20, 36, 11, C.shadow)
    end
    local mStep = 12
    for i = 1, G.NUM_SEGS, mStep do
      local p1 = G.mapPts[i]
      local p2 = G.mapPts[((i + mStep - 1) % G.NUM_SEGS) + 1]
      if p1 and p2 then gfx.line(p1.x, p1.y, p2.x, p2.y, C.white) end
    end
    for ri = #G.racers, 1, -1 do
      local r = G.racers[ri]
      local mIdx = (math.floor(r.z / G.SEG_LEN) % G.NUM_SEGS) + 1
      local mp = G.mapPts[mIdx]
      if mp then gfx.circle(mp.x, mp.y, r.isPlayer and 4 or 2, r.isPlayer and C.orange or G.DRIVERS[r.drv].c565) end
    end

    -- HUD-Karte oben links
    local kmh = math.floor(pl.speed * G.SPEED_TIERS[G.speedTier].kmhScale)
    gfx.rect_alpha(8, 8, 198, 50, C.padDark, 165)
    local tmHud = G.TRACKS[G.trackIdx]
    local barC = (tmHud and tmHud.hudCol) and gfx.rgb(tmHud.hudCol[1], tmHud.hudCol[2], tmHud.hudCol[3]) or (G.trackIdx == 2 or G.trackIdx == 6) and C.green or (((G.trackIdx == 3) or (G.trackIdx == 5)) and C.pink or ((G.trackIdx == 4) and C.gold or C.amber))
    gfx.rect(8, 8, 3, 50, barC)
    if G._hudRk ~= pl.rank then G._hudRk = pl.rank; G._hudRankStr = string.format("%d. PLATZ", pl.rank) end
    gfx.text(16, 13, G._hudRankStr, C.amber, 2)
    local srcTag = MP.active and string.format("WLAN %dP", MP.humanCount())
                or ((G.imuOn and G.hasImu) and "IMU" or ((G.inSource == "gamepad") and "PAD" or ((G.inSource == "keyboard") and "KEY" or "TOUCH")))
    gfx.text(200 - gfx.text_width(srcTag, 1), 15, srcTag, (srcTag == "IMU" or srcTag == "PAD") and C.padCyan or C.muted, 1)

    local cLap = math.min(pl.lap, G.TOTAL_LAPS)
    if G._hudLap ~= cLap or G._hudKmh ~= kmh then
      G._hudLap = cLap; G._hudKmh = kmh
      G._hudSpdStr = string.format("Runde %d/%d  ·  %d km/h", cLap, G.TOTAL_LAPS, kmh)
    end
    gfx.text(16, 34, G._hudSpdStr, C.white, 1)
    if G.balGlide then
      gfx.text(16, 46, "GLEITSCHIRM OFFEN!", C.padCyan, 1)
    elseif G.gliderTimer > 0 then
      local gTxt = ((G.airPitch or 0) < -0.25) and "GLEITER: STURZFLUG +SPEED!"
                or (((G.airPitch or 0) > 0.25) and "GLEITER: HOCHZIEHEN" or "GLEITER AKTIV!")
      local gCol = ((G.airPitch or 0) < -0.25) and C.gold or C.padCyan
      gfx.text(16, 46, gTxt, gCol, 1)
    elseif G.imuOn and G.hasImu then
      local il = G.imuBraking and "IMU: BREMSE" or (G.drifting and "IMU: DRIFT!" or (G.imuDriftHeld and "IMU: HUEPF" or "IMU: AKTIV"))
      local ic = G.drifting and ((G.driftCharge >= 1.60) and C.gold or ((G.driftCharge >= 0.70) and C.orange or C.padCyan)) or (G.imuBraking and C.red or C.padCyan)
      gfx.text(16, 46, G.assistOn and (il .. " · HILFE: AN") or il, ic, 1)
    elseif (pl.shieldTimer or 0) > 0 then
      gfx.text(16, 46, "SCHILD AKTIV!", C.amber, 1)
    elseif math.abs(pl.x) > 1.06 and pl.starTimer <= 0 then
      local sgCur = G.segs[(math.floor(pl.z / G.SEG_LEN) % G.NUM_SEGS) + 1]
      local wallSide = sgCur and ((pl.x < 0 and sgCur.wallL) or (pl.x > 0 and sgCur.wallR))
      if not wallSide then
        local offTxt = (math.abs(pl.x) > 1.48) and (G.use3d and "WEIT ABSEITS!" or "ABSEITS! BREMSEN!") or (G.use3d and "RANDSTREIFEN!" or "ABSEITS!")
        gfx.text(16, 46, offTxt, (math.abs(pl.x) > 1.48) and C.red or C.amber, 1)
      end
    elseif G.assistOn then
      gfx.text(16, 46, "HILFE: AN", C.green, 1)
    end
    if G.use3d then
      local zIdx = (math.floor(pl.z / G.SEG_LEN) % G.NUM_SEGS) + 1
      local zn = (G.segs[zIdx] and G.segs[zIdx].zone) or 1
      if G._hudZoneTr ~= G.trackIdx or G._hudZoneId ~= zn then
        G._hudZoneTr = G.trackIdx; G._hudZoneId = zn
        local tmZn = G.TRACKS[G.trackIdx]
        local zNames = (tmZn and tmZn.zoneNames) or (G.trackIdx == 7) and G.Z7_NAMES or ((G.trackIdx == 6) and G.Z6_NAMES or G.Z5_NAMES)
        G._hudZoneStr = "EBENE: " .. (zNames[zn] or "")
      end
      gfx.rect_alpha(8, 60, 198, 16, C.padDark, 155)
      gfx.text(14, 64, G._hudZoneStr or "", C.padCyan, 1)
    end

    -- Countdown & Raketenstart-Leiste / Sprechblase
    if G.state == "countdown" then
      local step = math.floor(G.cdTimer / 0.9)
      local txt = (step == 0) and "3" or ((step == 1) and "2" or ((step == 2) and "1" or "LOS!"))
      local col = (step >= 3) and C.green or C.amber
      local tw = gfx.text_width(txt, 4)
      gfx.rect_outline(math.floor(G.W / 2 - tw / 2 - 16), 70, tw + 32, 46, C.panel, col)
      gfx.text(math.floor(G.W / 2 - tw / 2), 80, txt, col, 4)

      local cw, cx0, cy0 = 156, 242, 122
      gfx.rect_alpha(cx0, cy0, cw, 16, C.padDark, 190)
      gfx.rect(cx0 + math.floor(cw * 0.42), cy0, math.floor(cw * 0.36), 16, C.greenDk)
      local fillC = (G.startCharge > 1.06) and C.red or ((G.startCharge >= 0.55) and C.gold or C.padCyan)
      gfx.rect(cx0 + 2, cy0 + 3, math.floor((cw - 4) * clamp(G.startCharge / 1.25, 0.02, 1.0)), 10, fillC)
      gfx.text(cx0 + 18, cy0 + 4, "TURBO-START HALTEN", C.white, 1)
    elseif now < G.bubbleUntil and G.bubbleTxt ~= "" then
      local tw = gfx.text_width(G.bubbleTxt, 1)
      local bw = tw + 22
      local cx = clamp(math.floor(lastPlX), math.floor(bw / 2) + 10, G.W - math.floor(bw / 2) - 10)
      local bx = math.floor(cx - bw / 2)
      local by = clamp(math.floor(lastPlY - 104), 78, 168)
      gfx.rect_alpha(bx, by, bw, 20, C.padDark, 138)
      gfx.rect(bx, by, bw, 1, G.bubbleCol)
      gfx.rect(bx, by + 19, bw, 1, G.bubbleCol)
      gfx.rect(bx, by, 1, 20, G.bubbleCol)
      gfx.rect(bx + bw - 1, by, 1, 20, G.bubbleCol)
      gfx.rect(cx - 4, by + 20, 8, 2, G.bubbleCol)
      gfx.rect(cx - 2, by + 22, 4, 2, G.bubbleCol)
      gfx.text(math.floor(cx - tw / 2), by + 7, G.bubbleTxt, C.white, 1)
    end

    -- Windschatten-Anzeige unten mittig
    if (pl.draftTimer or 0) > 0.10 and G.state == "race" then
      local dw = 96
      local dx = 272
      gfx.rect_alpha(dx, 304, dw, 14, C.padDark, 180)
      gfx.rect(dx + 2, 306, math.floor((dw - 4) * clamp(pl.draftTimer / 0.85, 0.05, 1.0)), 10, C.padCyan)
      gfx.text(dx + 16, 307, "WINDSCHATTEN", C.white, 1)
    end

    -- Glas-Buttons + Item-Icons
    local hideTouch = MP.hideTouchButtons()
    local itemLbl, itemCol, itemSpr = "ITEM", C.border, nil
    if pl.rouletteTimer > 0 then itemLbl = "? ? ?"; itemCol = C.pink
    elseif pl.item == "boost" then itemLbl = "BOOST!"; itemCol = C.blue
    elseif pl.item == "star" then itemLbl = "UNVERW.!"; itemCol = C.gold
    elseif pl.item == "yarn" then itemLbl = "ABSCHUSS!"; itemCol = C.pink
    elseif pl.item == "napf" then itemLbl = "NAPF"; itemCol = C.orange
    elseif pl.item == "horn" then itemLbl = "HUPE!"; itemCol = C.gold; itemSpr = G.sprItems and G.sprItems.horn
    elseif pl.item == "shield" then itemLbl = "SCHILD!"; itemCol = C.amber; itemSpr = G.sprItems and G.sprItems.shield
    end

    if hideTouch then
      local ir = { x = 524, y = 286, w = 108, h = 36 }
      FX.drawGlassButton(ir, itemLbl, itemCol, itemCol, G.inItem or (pl.item ~= nil), (pl.item ~= nil) and 190 or 110, false)
      if itemSpr then gfx.sprite_3d(itemSpr, ir.x + 18, ir.y + 30, 0.48, 0, G.H, false) end
      if G.drifting then
        local dr = { x = 524, y = 258, w = 108, h = 22 }
        local dCol = (G.driftCharge >= 1.60) and C.gold or ((G.driftCharge >= 0.70) and C.orange or C.padCyan)
        FX.drawGlassButton(dr, (G.driftCharge >= 1.60) and "SUPER!" or ((G.driftCharge >= 0.70) and "TURBO!" or "DRIFT"), dCol, dCol, true, 165, false)
      end
    else
      FX.drawGlassButton(G.PAD_L, "<", C.border, C.blue, G.inLeft, 68, true)
      FX.drawGlassButton(G.PAD_R, ">", C.border, C.blue, G.inRight, 68, true)
      -- Beim Rampensprung-Schirm gibt es kein Hoch/Runter (Bahn liegt fest)
      local glideCtl = (G.gliderTimer > 0) and not G.balGlide
      local bLbl = glideCtl and "HOCH" or "BREMSE"
      local bCol = glideCtl and C.padCyan or C.red
      FX.drawGlassButton(G.PAD_BRAKE, bLbl, bCol, bCol, G.inBrake or ((G.gliderTimer <= 0) and G.imuBraking) or (G.gliderTimer > 0 and G.inDown), 120, false)
      local dCol = (G.gliderTimer > 0) and C.gold or (G.drifting and ((G.driftCharge >= 1.60) and C.gold or ((G.driftCharge >= 0.70) and C.orange or C.padCyan)) or C.blue)
      local dLbl = (G.gliderTimer > 0) and ((G.trickCooldown <= 0) and "TRICK!" or "STURZ") or (G.drifting and ((G.driftCharge >= 1.60) and "SUPER!" or ((G.driftCharge >= 0.70) and "TURBO!" or "DRIFT!")) or ((G.driftHopArmed > 0) and "RICHTUNG!" or "DRIFT"))
      FX.drawGlassButton(G.PAD_DRIFT, dLbl, dCol, C.orange, G.inDrift or G.drifting or (G.driftHopArmed > 0), 120, false)
      if G.drifting then
        local bw = math.floor((G.PAD_DRIFT.w - 8) * clamp(G.driftCharge / 1.60, 0.05, 1.0))
        gfx.rect(G.PAD_DRIFT.x + 4, G.PAD_DRIFT.y + G.PAD_DRIFT.h - 6, bw, 3, dCol)
      end
      FX.drawGlassButton(G.PAD_ITEM, itemLbl, itemCol, itemCol, G.inItem or (pl.item ~= nil), (pl.item ~= nil) and 175 or 95, false)
      if itemSpr then gfx.sprite_3d(itemSpr, G.PAD_ITEM.x + 16, G.PAD_ITEM.y + 34, 0.45, 0, G.H, false) end
    end
  end

  function UI.drawFinish()
    gfx.gradient(14, 24, 46, 26, 44, 82)
    for _, cf in ipairs(G.confetti) do gfx.rect(math.floor(cf.x), math.floor(cf.y), cf.sz, cf.sz, cf.col) end
    gfx.rect_outline(116, 40, 408, 240, C.panel, C.amber)

    local pl = MP.localPlayer()
    local ttl = string.format("%d. PLATZ ERREICHT!", pl.rank)
    gfx.text(math.floor(320 - gfx.text_width(ttl, 2) / 2), 56, ttl, pl.rank <= 3 and C.amber or C.white, 2)

    local quip = G.getQuip(pl.drv, (pl.rank <= 3) and "win" or "lose")
    gfx.text(320 - math.floor(gfx.text_width(quip, 1) / 2), 82, quip, C.green, 1)

    local tm = G.TRACKS[G.trackIdx].name .. " · " .. G.fmtTime(pl.finishTime) .. " (" .. G.SPEED_TIERS[G.speedTier].short .. ")"
    gfx.text(320 - math.floor(gfx.text_width(tm, 1) / 2), 98, tm, C.padCyan, 1)

    local fp = G.ensurePodiumSprite(pl.drv)
    if fp then gfx.sprite_3d(fp, 320, 208, 1.02, 0, G.H, false) end

    gfx.rect_outline(156, 218, 150, 44, C.orange, C.amber)
    gfx.text(192, 234, "NOCHMAL", C.white, 2)
    gfx.rect_outline(334, 218, 150, 44, C.card, C.border)
    gfx.text(378, 234, "MENUE", C.white, 2)
  end

  function UI.enterPodium()
    G.sortGpStandingsOrder()
    G.ensurePodiumSprite(G.gpOrder[1])
    G.ensurePodiumSprite(G.gpOrder[2])
    G.ensurePodiumSprite(G.gpOrder[3])
    local plRank, plPts = 6, 0
    for rk, drv in ipairs(G.gpOrder) do
      if drv == G.selDriver then plRank = rk; plPts = G.gpTotals[drv] or 0; break end
    end
    if plPts > (G.gpBestPts[G.speedTier] or 0) then
      G.gpBestPts[G.speedTier] = plPts
      game.save_kv("gp_best_" .. G.speedTier, plPts)
    end
    if plRank <= 3 then
      local prevM = G.gpBestMedal[G.speedTier] or 0
      if prevM == 0 or plRank < prevM then
        G.gpBestMedal[G.speedTier] = plRank
        game.save_kv("gp_medal_" .. G.speedTier, plRank)
      end
    end
    G.state = "podium"
    G.spawnConfetti()
    G.spawnFireworks()
    sfx.stop()
    sfx.play(plRank <= 3 and "victory" or "clear")
    game.set_hud(string.format("Lola-Cup Siegerehrung · %d. Platz!", plRank))
  end

  function UI.drawGpStandings()
    gfx.gradient(14, 24, 46, 26, 44, 82)
    for _, cf in ipairs(G.confetti) do gfx.rect(math.floor(cf.x), math.floor(cf.y), cf.sz, cf.sz, cf.col) end
    gfx.rect_outline(76, 16, 488, 298, C.panel, C.amber)

    local nTr = #G.TRACKS
    local ttl = string.format("RENNEN %d/%d: %s", G.gpRaceIdx, nTr, string.upper(G.TRACKS[G.trackIdx].name))
    gfx.text(320 - math.floor(gfx.text_width(ttl, 2) / 2), 26, ttl, C.amber, 2)
    local sub = "LOLA-CUP · AKTUELLER PUNKTESTAND"
    gfx.text(320 - math.floor(gfx.text_width(sub, 1) / 2), 48, sub, C.padCyan, 1)

    for idx, drv in ipairs(G.gpOrder) do
      local ry = 66 + (idx - 1) * 30
      local isPl = (drv == G.selDriver)
      gfx.rect_outline(92, ry, 456, 26, isPl and C.cardSel or C.card, isPl and C.amber or C.border)
      local rkCol = (idx == 1) and C.gold or ((idx == 2) and C.silver or ((idx == 3) and C.bronze or C.muted))
      gfx.text(104, ry + 6, string.format("%d.", idx), rkCol, 2)
      gfx.circle(142, ry + 13, 6, G.DRIVERS[drv].c565)
      local nm = G.DRIVERS[drv].name .. (isPl and " (DU)" or "")
      gfx.text(158, ry + 9, nm, isPl and C.amber or C.white, 1)
      gfx.text(348, ry + 9, string.format("+%d Pkt", G.gpLastPts[drv] or 0), C.green, 1)
      gfx.text(448, ry + 6, string.format("%2d Pkt", G.gpTotals[drv] or 0), isPl and C.amber or C.white, 2)
    end

    local nextLbl = (G.gpRaceIdx < nTr) and "NAECHSTES RENNEN >" or "ZUR SIEGEREHRUNG!"
    gfx.rect_outline(130, 260, 240, 42, C.orange, C.amber)
    gfx.text(130 + math.floor((240 - gfx.text_width(nextLbl, 1)) / 2), 277, nextLbl, C.white, 1)
    gfx.rect_outline(386, 260, 124, 42, C.card, C.border)
    gfx.text(386 + math.floor((124 - gfx.text_width("MENUE", 1)) / 2), 277, "MENUE", C.white, 1)
  end

  function UI.drawPodium()
    local now = game.time()
    gfx.gradient(14, 18, 56, 48, 28, 86)
    for i = 1, 24 do
      local sx = (i * 97 + 29) % (G.W - 20) + 10
      local sy = (i * 43 + 11) % 130 + 6
      if ((math.floor(now * 4) + i) % 3) ~= 0 then gfx.rect(sx, sy, 2, 2, (i % 2 == 0) and C.white or C.gold) end
    end
    for _, fw in ipairs(G.fireworks) do
      local ph = (now * 0.72 + fw.t) % 1.0
      local r = math.floor(ph * 32)
      if ph < 0.85 then
        for k = 0, 7 do
          local ang = k * (math.pi * 0.25)
          gfx.circle(math.floor(fw.x + math.cos(ang) * r), math.floor(fw.y + math.sin(ang) * r), 2, fw.col)
        end
      end
    end
    for _, cf in ipairs(G.confetti) do gfx.rect(math.floor(cf.x), math.floor(cf.y), cf.sz, cf.sz, cf.col) end

    local plRank, plPts = 6, 0
    for rk, drv in ipairs(G.gpOrder) do
      if drv == G.selDriver then plRank = rk; plPts = G.gpTotals[drv] or 0; break end
    end

    local banner = (plRank == 1) and "GOLD-POKAL! LOLA-CUP SIEGER!" or
                   ((plRank == 2) and "SILBER-POKAL! 2. PLATZ!" or
                   ((plRank == 3) and "BRONZE-POKAL! 3. PLATZ!" or string.format("%d. PLATZ IM LOLA-CUP!", plRank)))
    local bCol = (plRank == 1) and C.gold or ((plRank == 2) and C.silver or ((plRank == 3) and C.bronze or C.padCyan))
    gfx.rect_outline(52, 8, 536, 46, C.padDark, bCol)
    gfx.text(320 - math.floor(gfx.text_width(banner, 2) / 2), 14, banner, bCol, 2)
    local sub = string.format("Lola-Cup Siegerehrung · Du: %d / %d Pkt (%s)", plPts, #G.TRACKS * 10, G.SPEED_TIERS[G.speedTier].short)
    gfx.text(320 - math.floor(gfx.text_width(sub, 1) / 2), 37, sub, C.white, 1)

    local pod = {
      { rk = 2, x = 114, w = 120, y = 220, h = 50, fill = C.silverDk, rim = C.silver, lbl = "2.", kSc = 0.84 },
      { rk = 1, x = 250, w = 140, y = 198, h = 72, fill = C.goldDk,   rim = C.gold,   lbl = "1.", kSc = 0.94 },
      { rk = 3, x = 406, w = 120, y = 232, h = 38, fill = C.bronzeDk, rim = C.bronze, lbl = "3.", kSc = 0.80 },
    }
    for _, p in ipairs(pod) do
      local drv = G.gpOrder[p.rk]
      local kx = p.x + math.floor(p.w * 0.5)
      if p.rk == 1 and G.sprTrophy then
        kx = p.x + 48
        local glow = 20 + math.floor(math.sin(now * 6) * 3)
        gfx.circle(p.x + 104, p.y - 26, glow, C.amber)
        gfx.sprite_3d(G.sprTrophy, p.x + 104, p.y, 0.64, 0, G.H, false)
      end
      local bounce = (p.rk == 1) and math.abs(math.sin(now * 5.2)) * -5 or 0
      local pSp = G.ensurePodiumSprite(drv)
      if pSp then gfx.sprite_3d(pSp, kx, p.y + bounce, p.kSc, 0, G.H, false) end

      gfx.rect_outline(p.x, p.y, p.w, p.h, p.fill, p.rim)
      gfx.text(p.x + 7, p.y + 5, p.lbl, C.white, (p.rk == 3) and 1 or 2)
      if drv then
        local nm = G.DRIVERS[drv].name
        gfx.text(p.x + math.floor((p.w - gfx.text_width(nm, 1)) / 2), p.y + p.h - 22, nm, (drv == G.selDriver) and C.gold or C.white, 1)
        local pt = string.format("%d Pkt", G.gpTotals[drv] or 0)
        gfx.text(p.x + math.floor((p.w - gfx.text_width(pt, 1)) / 2), p.y + p.h - 11, pt, C.white, 1)
      end
    end

    local cDrv = G.gpOrder[1]
    local cTxt = cDrv and (G.DRIVERS[cDrv].name .. ": " .. G.getQuip(cDrv, "podium")) or "Schnurr-Champion!"
    local cw = gfx.text_width(cTxt, 1) + 20
    local bx = math.floor(320 - cw * 0.5)
    gfx.rect_outline(bx, 64, cw, 20, C.white, C.gold)
    gfx.rect(316, 83, 8, 4, C.gold)
    gfx.text(math.floor(320 - gfx.text_width(cTxt, 1) * 0.5), 70, cTxt, C.black, 1)

    local rest = string.format("4. %s (%d)   ·   5. %s (%d)   ·   6. %s (%d)",
      G.DRIVERS[G.gpOrder[4] or 1].name, G.gpTotals[G.gpOrder[4] or 1] or 0,
      G.DRIVERS[G.gpOrder[5] or 1].name, G.gpTotals[G.gpOrder[5] or 1] or 0,
      G.DRIVERS[G.gpOrder[6] or 1].name, G.gpTotals[G.gpOrder[6] or 1] or 0)
    gfx.text(320 - math.floor(gfx.text_width(rest, 1) / 2), 278, rest, C.muted, 1)

    gfx.rect_outline(172, 296, 140, 28, C.orange, C.amber)
    gfx.text(172 + math.floor((140 - gfx.text_width("NEUER CUP", 1)) / 2), 306, "NEUER CUP", C.white, 1)
    gfx.rect_outline(328, 296, 140, 28, C.card, C.border)
    gfx.text(328 + math.floor((140 - gfx.text_width("MENUE", 1)) / 2), 306, "MENUE", C.white, 1)
  end

  function UI.drawLobby()
    gfx.gradient(14, 24, 46, 26, 44, 82)
    gfx.text(14, 8, "LOLA-KART 3D  ·  WLAN MULTIPLAYER (2-6 SPIELER)", C.amber, 1)
    local myIp = (net and net.local_ip) and net.local_ip() or ""
    local devNm = (net and net.device_name) and net.device_name() or ""
    local ipTxt = (myIp ~= "") and (devNm .. " · " .. myIp) or (devNm .. " · KEIN WLAN")
    gfx.text(G.W - 14 - gfx.text_width(ipTxt, 1), 8, ipTxt, (myIp ~= "") and C.padCyan or C.red, 1)

    local isHost = (MP.role == "host")
    gfx.rect_outline(12, 24, 146, 28, isHost and C.orange or C.card, isHost and C.amber or C.border)
    gfx.text(12 + math.floor((146 - gfx.text_width("RAUM HOSTEN", 1)) / 2), 34, "RAUM HOSTEN", C.white, 1)
    gfx.rect_outline(166, 24, 146, 28, (not isHost) and C.blue or C.card, (not isHost) and C.padCyan or C.border)
    gfx.text(166 + math.floor((146 - gfx.text_width("RAUM SUCHEN", 1)) / 2), 34, "RAUM SUCHEN", C.white, 1)
    gfx.rect_outline(320, 24, 150, 28, C.card, C.border)
    local dNm = "FAHRER: " .. (G.DRIVERS[G.selDriver] and G.DRIVERS[G.selDriver].name or "Lola")
    gfx.text(320 + math.floor((150 - gfx.text_width(dNm, 1)) / 2), 34, dNm, C.amber, 1)
    gfx.rect_outline(478, 24, 150, 28, C.card, C.border)
    gfx.text(478 + math.floor((150 - gfx.text_width("ZURUECK", 1)) / 2), 34, "ZURUECK", C.white, 1)

    if isHost then
      gfx.rect_outline(12, 60, 310, 260, C.panel, C.border)
      gfx.text(22, 68, string.format("LOBBY (%d/6 SPIELER IM WLAN)", MP.humanCount()), C.amber, 1)
      for s = 1, 6 do
        local ry = 84 + (s - 1) * 38
        local isMe = (s == 1); local p = MP.peers[s]
        local drv = isMe and G.selDriver or (p and p.drv or ((s % #G.DRIVERS) + 1))
        local krt = isMe and G.selKart or (p and p.kart or ((s % #G.KARTS) + 1))
        local nm = isMe and ((MP.hostName or "Du") .. " (HOST)") or (p and p.name or "KI-Gegner (frei)")
        gfx.rect_outline(20, ry, 294, 32, (isMe or p) and C.cardSel or C.card, (isMe or p) and C.amber or C.border)
        gfx.circle(34, ry + 16, 6, G.DRIVERS[drv].c565)
        gfx.text(46, ry + 7, string.format("%d. %s", s, nm), (isMe or p) and C.white or C.muted, 1)
        gfx.text(46, ry + 19, G.DRIVERS[drv].name .. " · " .. (G.KARTS[krt] and G.KARTS[krt].name or "Kart"), C.padCyan, 1)
      end

      gfx.rect_outline(332, 60, 296, 260, C.panel, C.border)
      local isGp = (G.gameMode == "gp")
      gfx.rect_outline(342, 68, 134, 24, isGp and C.orange or C.card, isGp and C.amber or C.border)
      gfx.text(342 + math.floor((134 - gfx.text_width("GRAND PRIX", 1)) / 2), 77, "GRAND PRIX", C.white, 1)
      gfx.rect_outline(484, 68, 134, 24, (not isGp) and C.blue or C.card, (not isGp) and C.padCyan or C.border)
      gfx.text(484 + math.floor((134 - gfx.text_width("EINZELRENNEN", 1)) / 2), 77, "EINZELRENNEN", C.white, 1)

      gfx.text(342, 100, isGp and ("STRECKEN: ALLE " .. #G.TRACKS .. " (LOLA-CUP)") or "STRECKE WAEHLEN:", C.muted, 1)
      for tr = 1, #G.TRACKS do
        local bx = 342 + ((tr - 1) % 4) * 69
        local by = 112 + math.floor((tr - 1) / 4) * 24
        local act = (not isGp) and (G.trackIdx == tr)
        gfx.rect_outline(bx, by, 65, 20, act and C.blue or C.card, act and C.padCyan or C.border)
        local lb = tr .. ":" .. G.TRACKS[tr].short
        gfx.text(bx + math.floor((65 - gfx.text_width(lb, 1)) / 2), by + 6, lb, act and C.white or C.muted, 1)
      end

      gfx.text(342, 166, "TEMPO:", C.muted, 1)
      for t = 1, 3 do
        local bx = 342 + (t - 1) * 93
        local act = (G.speedTier == t)
        gfx.rect_outline(bx, 178, 89, 24, act and C.orange or C.card, act and C.amber or C.border)
        gfx.text(bx + math.floor((89 - gfx.text_width(G.SPEED_TIERS[t].short, 1)) / 2), 186, G.SPEED_TIERS[t].short, act and C.white or C.muted, 1)
      end

      local rm = clamp(G.res3dMode, 1, #MP.RES_NAMES)
      gfx.rect_outline(342, 212, 134, 24, C.card, C.padCyan)
      gfx.text(342 + math.floor((134 - gfx.text_width(MP.RES_NAMES[rm], 1)) / 2), 220, MP.RES_NAMES[rm], C.white, 1)
      gfx.rect_outline(484, 212, 134, 24, C.card, C.amber)
      local kLbl = "KART: " .. (G.KARTS[G.selKart] and G.KARTS[G.selKart].name or "")
      gfx.text(484 + math.floor((134 - gfx.text_width(kLbl, 1)) / 2), 220, kLbl, C.amber, 1)

      gfx.rect_outline(342, 250, 276, 58, C.orange, C.amber)
      gfx.text(342 + math.floor((276 - gfx.text_width("RENNEN STARTEN!", 2)) / 2), 271, "RENNEN STARTEN!", C.white, 2)
    elseif MP.role == "client" then
      gfx.rect_outline(12, 60, 310, 260, C.panel, C.padCyan)
      gfx.text(22, 68, "VERBUNDEN MIT: " .. (MP.hostName or "Host"), C.padCyan, 1)
      for s = 1, 6 do
        local ry = 86 + (s - 1) * 37; local row = MP.lobbyRows[s]; local isMe = (s == MP.slot)
        gfx.rect_outline(20, ry, 294, 31, isMe and C.cardSel or C.card, isMe and C.amber or C.border)
        if row then
          gfx.circle(34, ry + 15, 6, G.DRIVERS[row.drv] and G.DRIVERS[row.drv].c565 or C.white)
          gfx.text(46, ry + 6, string.format("%d. %s%s", s, row.name, isMe and " (DU)" or ""), isMe and C.amber or C.white, 1)
          gfx.text(46, ry + 18, G.DRIVERS[row.drv].name .. " · " .. (G.KARTS[row.kart] and G.KARTS[row.kart].name or ""), C.muted, 1)
        else
          gfx.text(46, ry + 11, string.format("%d. KI-Gegner", s), C.muted, 1)
        end
      end
      gfx.rect_outline(332, 60, 296, 260, C.panel, C.border)
      gfx.text(344, 74, "DEINE AUSWAHL:", C.amber, 1)
      gfx.rect_outline(344, 94, 272, 32, C.card, C.border); gfx.text(354, 106, "Fahrer wechseln: " .. G.DRIVERS[G.selDriver].name, C.white, 1)
      gfx.rect_outline(344, 134, 272, 32, C.card, C.border); gfx.text(354, 146, "Kart wechseln: " .. G.KARTS[G.selKart].name, C.white, 1)
      gfx.rect_outline(344, 174, 272, 32, C.card, C.border); gfx.text(354, 186, "Farbe wechseln: " .. G.KART_COLORS[G.selKartCol].name, C.amber, 1)
      gfx.text(344, 224, "Host-Setup: " .. G.TRACKS[G.trackIdx].short .. " · " .. G.SPEED_TIERS[G.speedTier].short, C.padCyan, 1)
      gfx.text(344, 246, "Warte bis Host startet...", C.green, 1)
      gfx.rect_outline(344, 274, 272, 34, C.card, C.red)
      gfx.text(344 + math.floor((272 - gfx.text_width("RAUM VERLASSEN", 1)) / 2), 287, "RAUM VERLASSEN", C.white, 1)
    else
      gfx.rect_outline(12, 60, 616, 260, C.panel, C.border)
      gfx.text(24, 70, "SUCHE LAUFENDE LOLA-KART HOST-RAEUME IM WLAN...", C.padCyan, 1)
      local list = {}
      for _, h in pairs(MP.found) do list[#list + 1] = h end
      table.sort(list, function(a, b) return a.ip < b.ip end)
      if #list == 0 then
        gfx.text(24, 118, "Noch kein Host gefunden.", C.white, 2)
        gfx.text(24, 146, "Starte auf dem anderen Geraet (Tab5/Android/RG353V) WLAN -> RAUM HOSTEN!", C.muted, 1)
        gfx.rect_outline(24, 184, 220, 38, C.orange, C.amber)
        gfx.text(56, 199, "SELBST RAUM HOSTEN", C.white, 1)
      else
        for idx, h in ipairs(list) do
          if idx <= 4 then
            local ry = 94 + (idx - 1) * 52
            gfx.rect_outline(24, ry, 590, 44, C.cardSel, C.padCyan)
            local lbl = string.format("%s (%s)  ·  %s  ·  %s  ·  %d/6 Spieler",
              h.name, h.ip, G.TRACKS[h.tr] and G.TRACKS[h.tr].short or "", G.SPEED_TIERS[h.tier] and G.SPEED_TIERS[h.tier].short or "", h.humans)
            gfx.text(36, ry + 10, lbl, C.white, 1)
            gfx.text(36, ry + 25, "TIPPEN ODER [A] DRUECKEN ZUM BEITRETEN", C.amber, 1)
          end
        end
      end
    end
  end

  function UI.drawPauseOverlay()
    gfx.rect_alpha(0, 0, G.W, G.H, C.black, 170)
    local px, py, pw, ph = 160, 46, 320, 240
    gfx.rect_outline(px, py, pw, ph, C.panel, C.amber)
    gfx.text(px + math.floor((pw - gfx.text_width("PAUSE", 2)) / 2), py + 12, "PAUSE", C.amber, 2)
    local sub = G.TRACKS[G.trackIdx].name .. " · " .. G.SPEED_TIERS[G.speedTier].short
    gfx.text(px + math.floor((pw - gfx.text_width(sub, 1)) / 2), py + 36, sub, C.muted, 1)

    local items = MP.getPauseItems()
    MP.pauseFocus = clamp(MP.pauseFocus, 1, #items)
    local bx, bw, bh, by0, step = MP.pauseLayout(#items)
    for i = 1, #items do
      local it = items[i]
      local by = by0 + (i - 1) * step
      local sel = (i == MP.pauseFocus)
      local fill = sel and C.blue or C.black
      local rim  = sel and C.padCyan or C.border
      if it.id == "exit" then fill = sel and C.red or C.card; rim = sel and C.amber or C.red
      elseif it.id == "menu" then rim = sel and C.padCyan or C.amber end
      gfx.rect_outline(bx, by, bw, bh, fill, rim)
      gfx.text(bx + math.floor((bw - gfx.text_width(it.label, 1)) / 2), by + 7, it.label, C.white, 1)
    end
  end

  function UI.drawMenuSystemOverlay()
    gfx.rect_alpha(0, 0, G.W, G.H, C.black, 175)
    local px, py, pw, ph = 136, 40, 368, 252
    gfx.rect_outline(px, py, pw, ph, C.panel, C.padCyan)
    gfx.text(px + math.floor((pw - gfx.text_width("OPTIONEN & SPIELMENUE", 2)) / 2), py + 12, "OPTIONEN & SPIELMENUE", C.amber, 2)

    local items = MP.getMenuOptionsItems()
    MP.pauseFocus = clamp(MP.pauseFocus, 1, #items)
    local bx, bw, bh, by0, step = MP.optionsLayout(#items)
    for i = 1, #items do
      local it = items[i]
      local by = by0 + (i - 1) * step
      local sel = (i == MP.pauseFocus)
      local fill = (it.id == "exit") and (sel and C.red or C.card) or (sel and C.blue or C.black)
      local rim  = (it.id == "exit") and (sel and C.amber or C.red) or (sel and C.padCyan or C.border)
      gfx.rect_outline(bx, by, bw, bh, fill, rim)
      gfx.text(bx + math.floor((bw - gfx.text_width(it.label, 1)) / 2), by + math.floor((bh - 8) / 2), it.label, C.white, 1)
    end
  end
end
