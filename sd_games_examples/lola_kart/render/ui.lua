return function(G)
  local C, MP, FX = G.C, G.MP, G.FX
  local clamp = G.clamp
  local UI = {}
  G.UI = UI
  local TURNTABLE = {
    { "front", false }, { "front_turn", false }, { "side", false }, { "drift", false },
    { "turn",  false }, { "soft",       false }, { "rear", false }, { "soft",  true  },
    { "turn",  true  }, { "drift",      true  }, { "side", true  }, { "front_turn", true },
  }

  local function drawStatDots(x, y, val, col)
    for s = 1, 5 do
      gfx.rect(x + (s - 1) * 18, y, 15, 7, (s <= val) and col or C.card)
    end
  end

  local function drawCursorArrow(ax, cy, col)
    -- Kompaktes, hochkontrastiges Dreieck ▶ links am fokussierten Element
    local px = math.floor(ax)
    local py = math.floor(cy)
    gfx.rect(px, py - 6, 3, 12, col)
    gfx.rect(px + 3, py - 4, 3, 8, col)
    gfx.rect(px + 6, py - 2, 3, 4, col)
    gfx.rect(px + 9, py - 1, 2, 2, col)
  end

  local function drawCursorBox(x, y, w, h, focused, selected, baseFill, baseRim)
    if focused then
      -- 3-Stufen-Kontrast: FOKUS = leuchtendes Amber-Gold + 3px reinweisser Rahmen + ▶ Pfeil
      gfx.rect_outline(x, y, w, h, C.amber, C.white)
      gfx.rect(x - 1, y - 1, w + 2, 3, C.white)
      gfx.rect(x - 1, y + h - 2, w + 2, 3, C.white)
      gfx.rect(x - 1, y - 1, 3, h + 2, C.white)
      gfx.rect(x + w - 2, y - 1, 3, h + 2, C.white)
      local pulse = math.floor(math.sin(game.time() * 10.0) * 1.5)
      if x >= 14 then
        drawCursorArrow(x - 12 + pulse, y + math.floor(h * 0.5), C.white)
      end
    elseif selected then
      -- AKTIV / EINGELOGGT = klares Smaragdgruen
      gfx.rect_outline(x, y, w, h, C.greenDk, C.green)
      gfx.rect(x, y, w, 2, C.green)
      gfx.rect(x, y + h - 2, w, 2, C.green)
    else
      -- INAKTIV = dunkles Schieferblau
      gfx.rect_outline(x, y, w, h, baseFill or C.card, baseRim or C.border)
    end
  end

  local function focusCol(focused, normalCol)
    return focused and C.black or normalCol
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
        { title = "EINZELRENNEN", sub = "Freie Streckenwahl", sub2 = "4x 2D + " .. (#G.TRACKS - 4) .. "x echte 3D-Welt", sel = (G.gameMode == "single"), col = C.blue },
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
        gfx.text(cx + math.floor((200 - gfx.text_width(ttl, 1)) / 2), 80, ttl, focusCol(foc, c.sel and C.white or C.white), 1)
        gfx.text(cx + math.floor((200 - gfx.text_width(c.sub, 1)) / 2), 106, c.sub, focusCol(foc, C.white), 1)
        gfx.text(cx + math.floor((200 - gfx.text_width(c.sub2, 1)) / 2), 126, c.sub2, focusCol(foc, C.muted), 1)
        local actHint = (i == 3) and "[A] LOBBY" or "[A] WEITER"
        gfx.text(cx + math.floor((200 - gfx.text_width(actHint, 1)) / 2), 160, actHint, focusCol(foc, C.amber), 1)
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
        gfx.text(cx + 12, 205, (foc and "> " or "") .. row2[i].lbl, focusCol(foc, C.muted), 1)
        gfx.text(cx + 12, 224, row2[i].val, focusCol(foc, row2[i].col), 1)
        gfx.text(cx + 12, 244, row2[i].hint, focusCol(foc, C.muted), 1)
      end

      drawCursorBox(180, 270, 280, 34, f == 7, false, C.orange, C.amber)
      local nx = "WEITER ZU FAHRER >"
      gfx.text(180 + math.floor((280 - gfx.text_width(nx, 1)) / 2), 283, nx, focusCol(f == 7, C.white), 1)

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
        gfx.text(x + math.floor((cw - gfx.text_width(nm, 1)) / 2), y + ch - 13, nm, focusCol(foc, sel and C.white or C.white), 1)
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
      gfx.text(418 + math.floor((200 - gfx.text_width(bLbl, 1)) / 2), 269, bLbl, focusCol(f == 10, C.white), 1)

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
      local tt = TURNTABLE[(math.floor(now * 1.8) % #TURNTABLE) + 1]
      G.drawModularKart2D(prevSlot, G.selDriver, 80, 144 + bob, 1.02, 0, G.H, "front", false, 0)
      G.drawModularKart2D(prevSlot, G.selDriver, 198, 144 + bob, 1.02, 0, G.H, tt[1], tt[2], 0)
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
        gfx.text(bx + 8, by + 8, (foc and "> " or "") .. G.KARTS[k].name, focusCol(foc, C.white), 1)
        gfx.text(bx + 8, by + 24, G.KARTS[k].tag, focusCol(foc, active and C.amber or C.muted), 1)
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
      gfx.text(282 + math.floor((110 - gfx.text_width("< ZURUECK", 1)) / 2), 267, "< ZURUECK", focusCol(f == 13, C.white), 1)

      drawCursorBox(400, 250, 220, 42, f == 14, false, C.orange, C.amber)
      local nx = "WEITER ZU STRECKE >"
      gfx.text(400 + math.floor((220 - gfx.text_width(nx, 1)) / 2), 267, nx, focusCol(f == 14, C.white), 1)

    else
      -- Schritt 4: Strecke (Einzel) oder Lola-Cup (GP) + Start
      gfx.rect_outline(12, 36, 404, 264, C.panel, C.border)
      if G.gameMode == "gp" then
        gfx.text(24, 48, "LOLA-CUP · ALLE " .. #G.TRACKS .. " RENNEN", C.amber, 2)
        local rowH = (#G.TRACKS > 8) and 21 or ((#G.TRACKS > 7) and 23 or 26)
        for tr = 1, #G.TRACKS do
          local ry = ((#G.TRACKS > 8) and 70 or ((#G.TRACKS > 7) and 72 or 76)) + (tr - 1) * rowH
          local is3d = (tr >= 5)
          gfx.rect_outline(24, ry, 380, math.min(22, rowH - 1), C.card, is3d and C.padCyan or C.border)
          local rowTy = (rowH < 23) and 6 or 7
          gfx.text(34, ry + rowTy, tr .. ". " .. G.TRACKS[tr].name, C.white, 1)
          gfx.text(346, ry + rowTy, is3d and "[3D]" or "[2D]", is3d and C.padCyan or C.muted, 1)
        end
        local md = G.gpBestMedal[G.speedTier] or 0
        local mTxt = (md == 1) and "GOLD" or ((md == 2) and "SILBER" or ((md == 3) and "BRONZE" or "KEIN POKAL"))
        local bp = G.gpBestPts[G.speedTier] or 0
        gfx.text(24, 268, string.format("Rekord (%s): %d/%d Pkt · %s", G.SPEED_TIERS[G.speedTier].short, bp, #G.TRACKS * G.GP_POINTS[1], mTxt), C.green, 1)
      else
        gfx.text(20, 44, "STRECKE WAEHLEN:", C.amber, 1)
        local nTr = #G.TRACKS
        for tr = 1, nTr do
          local bx, by, bw, bh = MP.trackCardRect(tr, nTr)
          local active = (G.trackIdx == tr)
          local foc = (f == tr)
          local is3d = (tr >= 5)
          drawCursorBox(bx, by, bw, bh, foc, active, C.card, is3d and C.blue or C.border)
          local lbl = (foc and "> " or "") .. tr .. ": " .. G.TRACKS[tr].name
          local ty0 = (bh < 42) and 6 or 8
          gfx.text(bx + 8, by + ty0, lbl, focusCol(foc, C.white), 1)
          local bt = (G.bestTenths[tr] and G.bestTenths[tr][G.speedTier] or 0) / 10.0
          local sub = (is3d and "3D · " or "2D · ") .. "Best: " .. G.fmtTime(bt)
          gfx.text(bx + 8, by + ty0 + 17, sub, focusCol(foc, active and C.amber or C.muted), 1)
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
      gfx.text(434 + math.floor((184 - gfx.text_width("< KART AENDERN", 1)) / 2), 218, "< KART AENDERN", focusCol(f == MP.FOCUS_KART, C.white), 1)

      drawCursorBox(434, 246, 184, 46, f == MP.FOCUS_START, false, C.orange, C.amber)
      local st = (G.gameMode == "gp") and "CUP STARTEN!" or "STARTEN!"
      gfx.text(434 + math.floor((184 - gfx.text_width(st, 2)) / 2), 262, st, focusCol(f == MP.FOCUS_START, C.white), 2)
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

    -- HUD-Karte oben links (inkl. Gang + Mini-RPM-Balken)
    local kmh = math.floor(pl.speed * G.SPEED_TIERS[G.speedTier].kmhScale)
    gfx.rect_alpha(8, 8, 206, 62, C.padDark, 165)
    local tmHud = G.TRACKS[G.trackIdx]
    local barC = (tmHud and tmHud.hudCol) and gfx.rgb(tmHud.hudCol[1], tmHud.hudCol[2], tmHud.hudCol[3]) or (G.trackIdx == 2 or G.trackIdx == 6) and C.green or (((G.trackIdx == 3) or (G.trackIdx == 5)) and C.pink or ((G.trackIdx == 4) and C.gold or C.amber))
    gfx.rect(8, 8, 3, 62, barC)
    if G._hudRk ~= pl.rank then G._hudRk = pl.rank; G._hudRankStr = string.format("%d. PLATZ", pl.rank) end
    gfx.text(16, 12, G._hudRankStr, C.amber, 2)
    local srcTag = MP.active and string.format("WLAN %dP", MP.humanCount())
                or ((G.imuOn and G.hasImu) and "IMU" or ((G.inSource == "gamepad") and "PAD" or ((G.inSource == "keyboard") and "KEY" or "TOUCH")))
    gfx.text(208 - gfx.text_width(srcTag, 1), 14, srcTag, (srcTag == "IMU" or srcTag == "PAD") and C.padCyan or C.muted, 1)

    local cLap = math.min(pl.lap, G.TOTAL_LAPS)
    local gCur = G.engGear or 1
    if G._hudLap ~= cLap or G._hudKmh ~= kmh or G._hudGear ~= gCur then
      G._hudLap = cLap; G._hudKmh = kmh; G._hudGear = gCur
      G._hudSpdStr = string.format("Rd %d/%d · G%d · %d km/h", cLap, G.TOTAL_LAPS, gCur, kmh)
    end
    gfx.text(16, 32, G._hudSpdStr, (pl.boostTimer > 0) and C.gold or C.white, 1)

    -- Mini-RPM-Balken (Gruen -> Gelb -> Rot -> Blitz am Begrenzer!)
    local rpmFrac = G.clamp(G.engRpm or 0.14, 0.0, 1.0)
    local rpmW = math.floor(190 * rpmFrac + 0.5)
    local limFlash = ((G.engLimiter or 0) > 0.2) and (math.floor(game.time() * 18) % 2 == 0)
    local rpmCol = limFlash and C.white or ((rpmFrac > 0.88) and C.red or ((rpmFrac > 0.70) and C.amber or C.green))
    gfx.rect(16, 44, 190, 5, C.border)
    if rpmW > 0 then gfx.rect(16, 44, rpmW, 5, rpmCol) end

    if G.balGlide then
      gfx.text(16, 53, "GLEITSCHIRM OFFEN!", C.padCyan, 1)
    elseif G.gliderTimer > 0 then
      local gTxt = ((G.airPitch or 0) < -0.25) and "GLEITER: STURZFLUG +SPEED!"
                or (((G.airPitch or 0) > 0.25) and "GLEITER: HOCHZIEHEN" or "GLEITER AKTIV!")
      local gCol = ((G.airPitch or 0) < -0.25) and C.gold or C.padCyan
      gfx.text(16, 53, gTxt, gCol, 1)
    elseif G.imuOn and G.hasImu then
      local il = G.imuBraking and "IMU: BREMSE" or (G.drifting and "IMU: DRIFT!" or (G.imuDriftHeld and "IMU: HUEPF" or "IMU: AKTIV"))
      local ic = G.drifting and ((G.driftCharge >= 1.60) and C.gold or ((G.driftCharge >= 0.70) and C.orange or C.padCyan)) or (G.imuBraking and C.red or C.padCyan)
      gfx.text(16, 53, G.assistOn and (il .. " · HILFE: AN") or il, ic, 1)
    elseif (pl.shieldTimer or 0) > 0 then
      gfx.text(16, 53, "SCHILD AKTIV!", C.amber, 1)
    elseif math.abs(pl.x) > 1.06 and pl.starTimer <= 0 then
      local sgCur = G.segs[(math.floor(pl.z / G.SEG_LEN) % G.NUM_SEGS) + 1]
      local wallSide = sgCur and ((pl.x < 0 and sgCur.wallL) or (pl.x > 0 and sgCur.wallR))
      if not wallSide then
        local offTxt = (math.abs(pl.x) > 1.48) and (G.use3d and "WEIT ABSEITS!" or "ABSEITS! BREMSEN!") or (G.use3d and "RANDSTREIFEN!" or "ABSEITS!")
        gfx.text(16, 53, offTxt, (math.abs(pl.x) > 1.48) and C.red or C.amber, 1)
      end
    elseif G.assistOn then
      gfx.text(16, 53, "HILFE: AN", C.green, 1)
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
      gfx.rect_alpha(8, 72, 206, 16, C.padDark, 155)
      gfx.text(14, 76, G._hudZoneStr or "", C.padCyan, 1)
    end

    -- Ampelstart (Rot -> Gelb -> Gruen) & Item-Boost-Anzeige / Sprechblase
    if G.state == "countdown" or (G.state == "race" and (G.cdGreenFade or 0) > 0) then
      UI.drawTrafficLight(now)
    elseif now < G.bubbleUntil and G.bubbleTxt ~= "" then
      -- Kompaktes Funk-Banner oben mittig zwischen HUD-Karte (x<=206) und Minimap (x>=548)
      local txt = G.bubbleTxt
      local maxTxtW = 294
      while #txt > 8 and gfx.text_width(txt, 1) > maxTxtW do
        txt = string.sub(txt, 1, #txt - 2)
      end
      if txt ~= G.bubbleTxt then txt = txt .. "." end
      local tw = gfx.text_width(txt, 1)
      local bw = clamp(tw + 28, 120, 324)
      local bx = math.floor(377 - bw * 0.5)
      local by = 8
      local bh = 20
      gfx.rect_alpha(bx, by, bw, bh, C.padDark, 185)
      gfx.rect(bx, by, bw, 1, G.bubbleCol)
      gfx.rect(bx, by + bh - 1, bw, 1, G.bubbleCol)
      gfx.rect(bx, by, 4, bh, G.bubbleCol)
      gfx.rect(bx + bw - 1, by, 1, bh, G.bubbleCol)
      local dotCol = (pl and G.DRIVERS[pl.drv] and G.DRIVERS[pl.drv].c565) or G.bubbleCol
      gfx.circle(bx + 11, by + 10, 4, dotCol)
      gfx.text(bx + 20 + math.floor((bw - 26 - tw) * 0.5), by + 7, txt, C.white, 1)
    end

    -- Windschatten-Anzeige sauber ueber dem ITEM-Button
    if (pl.draftTimer or 0) > 0.10 and G.state == "race" then
      local dw = 96
      local dx = 272
      gfx.rect_alpha(dx, 276, dw, 14, C.padDark, 180)
      gfx.rect(dx + 2, 278, math.floor((dw - 4) * clamp(pl.draftTimer / 0.85, 0.05, 1.0)), 10, C.padCyan)
      gfx.text(dx + 16, 279, "WINDSCHATTEN", C.white, 1)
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

  function UI.drawTrafficLight(now)
    local isGreen = (G.state == "race")
    local t = G.cdTimer or 0
    local redOn = (not isGreen) and (t >= 0.80 and t < 1.80)
    local yelOn = (not isGreen) and (t >= 1.80 and t < 2.80)
    local grnOn = isGreen or (t >= 2.80)

    -- Ueberkopf-Galgen & Gehaeuse
    gfx.rect(240, 0, 160, 6, C.silverDk)
    gfx.rect(314, 6, 12, 10, C.silverDk)
    local gx, gy, gw, gh = 294, 14, 52, 114
    gfx.rect_outline(gx, gy, gw, gh, C.padDark, C.silver)
    gfx.rect(gx + 2, gy + 2, gw - 4, 4, C.border)

    local lamps = {
      { cy = gy + 22, on = redOn, col = C.red,   dim = gfx.rgb(72, 22, 24) },
      { cy = gy + 57, on = yelOn, col = C.gold,  dim = gfx.rgb(78, 62, 18) },
      { cy = gy + 92, on = grnOn, col = C.green, dim = gfx.rgb(20, 66, 36) },
    }
    for _, lp in ipairs(lamps) do
      local cx = gx + 26
      if lp.on then
        local pulse = math.floor(math.sin(now * 16.0) * 2)
        gfx.circle(cx, lp.cy, 15 + pulse, lp.col)
        gfx.circle(cx, lp.cy, 11, lp.col)
        gfx.circle(cx - 3, lp.cy - 3, 4, C.white)
      else
        gfx.circle(cx, lp.cy, 13, C.black)
        gfx.circle(cx, lp.cy, 10, lp.dim)
      end
    end

    if isGreen then
      local gt = "LOS!"
      local tw = gfx.text_width(gt, 2)
      gfx.rect_outline(320 - math.floor(tw * 0.5) - 10, 134, tw + 20, 24, C.greenDk, C.white)
      gfx.text(320 - math.floor(tw * 0.5), 139, gt, C.white, 2)
      return
    end

    local bx, by, bw, bh = 224, 134, 192, 22
    if G.MP.active and not G.cdSyncReady then
      gfx.rect_outline(bx, by, bw, bh, C.padDark, C.padCyan)
      local wt = "WARTE AUF MITSPIELER..."
      gfx.text(320 - math.floor(gfx.text_width(wt, 1) * 0.5), by + 7, wt, C.padCyan, 1)
    elseif G.startRevActive then
      local inSweet = G.startRevAt and (G.startRevAt >= 1.55 and G.startRevAt <= 2.35)
      local tooEarly = G.startRevAt and (G.startRevAt < 1.55)
      local barCol = tooEarly and C.red or (inSweet and C.gold or C.padCyan)
      local fW = math.floor((bw - 6) * clamp((G.startRpm or 0) / 1.10, 0.04, 1.0))
      gfx.rect_outline(bx, by, bw, bh, C.black, C.white)
      gfx.rect(bx + 3, by + 3, fW, bh - 6, barCol)
      local rTxt = tooEarly and "ZU FRUEH!! HITZE!" or (inSweet and "VOLLES DREHMOMENT!" or "GAS GEGEBEN!")
      local tx = 320 - math.floor(gfx.text_width(rTxt, 1) * 0.5)
      gfx.text(tx + 1, by + 8, rTxt, C.black, 1)
      gfx.text(tx, by + 7, rTxt, C.white, 1)
    else
      local blink = (math.floor(now * 5.0) % 2 == 0)
      gfx.rect_outline(bx, by, bw, bh, C.padDark, blink and C.amber or C.border)
      local ht = "ITEM = MOTOR & BOOST!"
      gfx.text(320 - math.floor(gfx.text_width(ht, 1) * 0.5), by + 7, ht, blink and C.amber or C.white, 1)
    end
  end

  local function drawMedal(cx, cy, rk, now)
    local rim = (rk == 1) and C.gold or ((rk == 2) and C.silver or C.bronze)
    local inner = (rk == 1) and C.amber or ((rk == 2) and C.white or C.orange)
    gfx.line(cx - 4, cy - 11, cx, cy - 4, C.red)
    gfx.line(cx + 4, cy - 11, cx, cy - 4, C.blue)
    gfx.circle(cx, cy, 8, rim)
    gfx.circle(cx, cy, 5, inner)
    if (math.floor(now * 4 + rk) % 3) == 0 then
      gfx.rect(cx - 3, cy - 3, 2, 2, C.white)
    end
  end

  local function drawStormCloud(cx, cy, now)
    local ox = math.floor(math.sin(now * 5.2) * 3)
    local c = gfx.rgb(74, 82, 96)
    local d = gfx.rgb(46, 52, 64)
    gfx.circle(cx + ox - 12, cy + 2, 9, d)
    gfx.circle(cx + ox + 12, cy + 2, 9, d)
    gfx.circle(cx + ox, cy - 3, 12, c)
    gfx.circle(cx + ox - 8, cy, 8, c)
    gfx.circle(cx + ox + 8, cy, 8, c)
    if math.sin(now * 11.5) > 0.72 then
      -- Kleiner Comic-Blitz
      gfx.line(cx + ox - 2, cy + 10, cx + ox + 3, cy + 16, C.gold)
      gfx.line(cx + ox + 3, cy + 16, cx + ox - 3, cy + 22, C.gold)
    end
  end

  local function drawAnimatedPodiumScene(orderList, isGp, now)
    -- Himmel + bunte Wimpelkette
    if isGp then
      gfx.gradient(18, 34, 82, 54, 96, 168)
      for i = 1, 20 do
        local sx = (i * 97 + 29) % (G.W - 20) + 10
        local sy = (i * 41 + 11) % 108 + 6
        if ((math.floor(now * 4) + i) % 3) ~= 0 then gfx.rect(sx, sy, 2, 2, (i % 2 == 0) and C.white or C.gold) end
      end
      for _, fw in ipairs(G.fireworks) do
        local ph = (now * 0.72 + fw.t) % 1.0
        local r = math.floor(ph * 28)
        if ph < 0.85 then
          for k = 0, 7 do
            local ang = k * (math.pi * 0.25)
            gfx.circle(math.floor(fw.x + math.cos(ang) * r), math.floor(fw.y + math.sin(ang) * r), 2, fw.col)
          end
        end
      end
    else
      gfx.gradient(24, 52, 108, 76, 128, 198)
    end

    -- Bodenflaeche
    gfx.rect(0, 250, G.W, 82, gfx.rgb(58, 72, 92))
    gfx.rect(0, 250, G.W, 3, C.amber)

    -- Wimpel-Girlande
    local bCols = { C.pink, C.amber, C.padCyan, C.green, C.orange }
    for bi = 0, 15 do
      local bx = bi * 40 + 4
      local by = 52 + math.floor(math.sin(now * 3.0 + bi * 0.7) * 2)
      gfx.rect(bx, by, 14, 7, bCols[(bi % #bCols) + 1])
      gfx.rect(bx + 3, by + 7, 8, 4, bCols[(bi % #bCols) + 1])
    end

    -- Konfetti-Regen
    for _, cf in ipairs(G.confetti) do
      gfx.rect(math.floor(cf.x), math.floor(cf.y), cf.sz, cf.sz, cf.col)
    end

    local catOnPodium = false
    for rk = 1, 3 do
      if G.isCatDriver(orderList[rk]) then catOnPodium = true end
    end

    -- Grand Prix: Katzentribuene im Hintergrund (Jubel vs. Protest-Plakate!)
    if isGp then
      G.ensureCeremonyAssets(true)
      local stSpr = catOnPodium and G.sprCeremony.standCheer or G.sprCeremony.standBoo
      local stBob = math.floor(math.sin(now * (catOnPodium and 8.5 or 13.0)) * 2.0)
      if stSpr then
        gfx.sprite_3d(stSpr, 320, 224 + stBob, 1.04, 0, G.H, false)
      end
      local signs
      if catOnPodium then
        local catName = "KATZE"
        for rk = 1, 3 do
          if G.isCatDriver(orderList[rk]) then
            catName = string.upper(G.DRIVERS[orderList[rk]].name)
            break
          end
        end
        if #catName > 9 then catName = "MEOW" end
        signs = {
          { x = 148, y = 90,  txt = catName .. "!", bg = C.pink,    fg = C.white },
          { x = 250, y = 76,  txt = "MEOW!",        bg = C.amber,   fg = C.black },
          { x = 396, y = 76,  txt = "SUPER!",       bg = C.padCyan, fg = C.black },
          { x = 492, y = 90,  txt = "HURRA!",       bg = C.green,   fg = C.black },
        }
      else
        signs = {
          { x = 128, y = 88,  txt = "SCHIEBUNG!",             bg = C.white, fg = C.red },
          { x = 248, y = 70,  txt = "GASPEDAL MANIPULIERT!",  bg = C.amber, fg = C.black },
          { x = 404, y = 70,  txt = "RENNLEITUNG BESTOCHEN!", bg = C.amber, fg = C.black },
          { x = 516, y = 88,  txt = "BUUUH!",                 bg = C.white, fg = C.red },
        }
      end
      for si, sg in ipairs(signs) do
        local sw = gfx.text_width(sg.txt, 1) + 12
        local swayX = math.floor(math.sin(now * (catOnPodium and 4.5 or 7.5) + si * 1.4) * 3)
        local swayY = math.floor(math.cos(now * (catOnPodium and 5.2 or 8.2) + si * 1.1) * 3)
        local sx = clamp(sg.x + swayX - math.floor(sw * 0.5), 8, G.W - sw - 8)
        local sy = sg.y + swayY
        gfx.rect(sx + math.floor(sw * 0.5) - 1, sy + 16, 3, 20, C.bronzeDk)
        gfx.rect_outline(sx, sy, sw, 17, sg.bg, C.black)
        gfx.text(sx + 6, sy + 5, sg.txt, sg.fg, 1)
      end
    else
      G.ensureCeremonyAssets(false)
    end

    -- Zuschauer um das Podium (Plaetze 4-6): applaudieren, ausser Entenkueken -> Gewitterwolke!
    local crowdPos = {
      { rk = 4, x = 62,  y = 282 },
      { rk = 5, x = 114, y = 286 },
      { rk = 6, x = 564, y = 284 },
    }
    for _, cp in ipairs(crowdPos) do
      local drv = orderList[cp.rk]
      if drv and G.DRIVERS[drv] then
        local isDuck = (G.DRIVERS[drv].id == "duck")
        if isDuck then
          local stomp = math.abs(math.sin(now * 10.5)) * -4.0
          local shake = math.sin(now * 26.0) * 1.8
          local sp = G.sprCeremony.duckAngry or G.ensurePodiumSprite(drv)
          if sp then gfx.sprite_3d(sp, math.floor(cp.x + shake), math.floor(cp.y + stomp), 0.78, math.sin(now * 18) * 3.0, G.H, false) end
          drawStormCloud(cp.x, cp.y - 74, now)
          -- Wut-Dampfwoelkchen
          local puffP = (now * 2.2) % 1.0
          gfx.circle(math.floor(cp.x + 18 + puffP * 8), math.floor(cp.y - 44 - puffP * 14), 3, C.white)
        else
          local hop = math.abs(math.sin(now * 6.5 + cp.rk)) * -3.5
          local sp = G.ensurePodiumSprite(drv)
          if sp then gfx.sprite_3d(sp, cp.x, math.floor(cp.y + hop), 0.76, math.sin(now * 6.0 + cp.rk) * 3.0, G.H, false) end
          -- Klatschen-Funken
          if (math.floor(now * 8.0 + cp.rk) % 2) == 0 then
            gfx.line(cp.x - 16, cp.y - 36, cp.x - 22, cp.y - 42, C.gold)
            gfx.line(cp.x + 16, cp.y - 36, cp.x + 22, cp.y - 42, C.gold)
          end
        end
        local shortN = string.sub(G.DRIVERS[drv].name, 1, 7)
        gfx.text(cp.x - math.floor(gfx.text_width(shortN, 1) * 0.5), cp.y + 2, cp.rk .. "." .. shortN, C.white, 1)
      end
    end

    -- Siegertreppe (1. / 2. / 3.)
    local pod = {
      { rk = 2, x = 166, w = 98,  y = 228, h = 58, fill = C.silverDk, rim = C.silver, lbl = "2", kSc = 0.80 },
      { rk = 1, x = 266, w = 108, y = 204, h = 82, fill = C.goldDk,   rim = C.gold,   lbl = "1", kSc = 0.90 },
      { rk = 3, x = 376, w = 98,  y = 240, h = 46, fill = C.bronzeDk, rim = C.bronze, lbl = "3", kSc = 0.76 },
    }
    for _, p in ipairs(pod) do
      local drv = orderList[p.rk]
      local kx = p.x + math.floor(p.w * 0.5)
      local isDuck = drv and G.DRIVERS[drv] and (G.DRIVERS[drv].id == "duck")
      local sp, flip, bounce, lean = nil, false, 0, 0
      if drv then
        if isDuck and p.rk == 1 then
          sp = G.ensurePodiumSprite(drv)
          bounce = math.abs(math.sin(now * 7.8)) * -10.0
          lean = math.sin(now * 7.8) * 4.5
        elseif isDuck and (p.rk == 2 or p.rk == 3) then
          -- Entenkueken auf Platz 2/3: verhaltene Freude + neidischer Seitenblick zu Platz 1!
          sp = G.sprCeremony.duckEnvy or G.ensurePodiumSprite(drv)
          flip = (p.rk == 3) -- Platz 2 blickt rechts (-> 1.), Platz 3 gespiegelt links (<- 1.)!
          bounce = math.abs(math.sin(now * 2.8)) * -1.8
          lean = (p.rk == 2) and 2.0 or -2.0
        else
          sp = G.ensurePodiumSprite(drv)
          bounce = math.abs(math.sin(now * ((p.rk == 1) and 6.2 or 4.8) + p.rk)) * ((p.rk == 1) and -7.5 or -3.5)
          lean = math.sin(now * 4.2 + p.rk) * ((p.rk == 1) and 3.5 or 2.0)
        end
      end

      if isGp and p.rk == 1 and G.sprTrophy then
        kx = p.x + 38
        local glow = 16 + math.floor(math.sin(now * 6.5) * 3)
        gfx.circle(p.x + 86, p.y - 24, glow, C.amber)
        gfx.sprite_3d(G.sprTrophy, p.x + 86, p.y, 0.58, math.sin(now * 4.0) * 3.0, G.H, false)
      end

      if sp then
        gfx.sprite_3d(sp, kx, math.floor(p.y + bounce), p.kSc, lean, G.H, flip)
      end
      if isDuck and p.rk == 1 and (math.floor(now * 6) % 2 == 0) then
        gfx.circle(kx - 20, p.y - 58, 2, C.gold)
        gfx.circle(kx + 20, p.y - 62, 2, C.white)
      elseif isDuck and (p.rk == 2 or p.rk == 3) then
        gfx.text(kx + ((p.rk == 2) and 14 or -28), p.y - 58, "hmm...", C.white, 1)
      end

      -- Treppenblock + Medaille + Name
      gfx.rect_outline(p.x, p.y, p.w, p.h, p.fill, p.rim)
      gfx.text(p.x + 6, p.y + 4, p.lbl, C.white, 2)
      drawMedal(p.x + p.w - 14, p.y + 16, p.rk, now)
      if drv and G.DRIVERS[drv] then
        local nm = G.DRIVERS[drv].name
        if #nm > 11 then nm = string.sub(nm, 1, 10) .. "." end
        gfx.text(p.x + math.floor((p.w - gfx.text_width(nm, 1)) / 2), p.y + p.h - 22, nm, (drv == G.selDriver) and C.gold or C.white, 1)
        if isGp then
          local pt = string.format("%d Pkt", G.gpTotals[drv] or 0)
          gfx.text(p.x + math.floor((p.w - gfx.text_width(pt, 1)) / 2), p.y + p.h - 11, pt, C.white, 1)
        else
          local ft = 0
          for _, rc in ipairs(G.racers) do
            if rc.drv == drv then ft = rc.finishTime or 0; break end
          end
          local tm = (ft > 0) and G.fmtTime(ft) or "Im Rennen"
          gfx.text(p.x + math.floor((p.w - gfx.text_width(tm, 1)) / 2), p.y + p.h - 11, tm, C.padCyan, 1)
        end
      end
    end

    return catOnPodium
  end

  function UI.enterRaceFinish(sortedList)
    G.raceOrder = {}
    local list = sortedList or G.computeSortedRaceRanks()
    for rk, r in ipairs(list) do G.raceOrder[rk] = r.drv end
    G.ensureCeremonyAssets(false)
    for rk = 1, math.min(6, #G.raceOrder) do G.ensurePodiumSprite(G.raceOrder[rk]) end
    G.spawnConfetti()
    G.state = "finish"
    MP.endFocus = 1
    MP.resetMenuNav(0.15)
    local pl = MP.localPlayer()
    local plRank = (pl and pl.rank) or 1
    sfx.play((plRank <= 3) and "victory" or "applause")
    game.set_hud(string.format("%s · %d. Platz!", G.TRACKS[G.trackIdx].name, plRank))
  end

  function UI.drawFinish()
    local now = game.time()
    local order = (#G.raceOrder >= 1) and G.raceOrder or {}
    if #order == 0 then
      for rk, r in ipairs(G.computeSortedRaceRanks()) do order[rk] = r.drv end
    end
    drawAnimatedPodiumScene(order, false, now)

    local pl = MP.localPlayer()
    local ttl = string.format("%d. PLATZ · %s", (pl and pl.rank) or 1, string.upper(G.TRACKS[G.trackIdx].short or ""))
    gfx.rect_outline(92, 6, 456, 38, C.padDark, (pl and pl.rank <= 3) and C.gold or C.padCyan)
    gfx.text(320 - math.floor(gfx.text_width(ttl, 2) / 2), 11, ttl, (pl and pl.rank <= 3) and C.gold or C.white, 2)
    local sub = G.fmtTime(pl and pl.finishTime or 0) .. " · " .. G.SPEED_TIERS[G.speedTier].short .. " · " .. G.getQuip((pl and pl.drv) or G.selDriver, (pl and pl.rank <= 3) and "win" or "lose")
    gfx.text(320 - math.floor(gfx.text_width(sub, 1) / 2), 31, sub, C.green, 1)

    drawCursorBox(164, 294, 148, 32, MP.endFocus == 1, false, C.orange, C.amber)
    gfx.text(164 + math.floor((148 - gfx.text_width("NOCHMAL", 1)) / 2), 306, "NOCHMAL", focusCol(MP.endFocus == 1, C.white), 1)
    drawCursorBox(328, 294, 148, 32, MP.endFocus == 2, false, C.card, C.border)
    gfx.text(328 + math.floor((148 - gfx.text_width("MENUE", 1)) / 2), 306, "MENUE", focusCol(MP.endFocus == 2, C.white), 1)
  end

  function UI.enterPodium()
    G.sortGpStandingsOrder()
    G.ensureCeremonyAssets(true)
    for rk = 1, math.min(6, #G.gpOrder) do G.ensurePodiumSprite(G.gpOrder[rk]) end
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
    local catOnPodium = G.isCatDriver(G.gpOrder[1]) or G.isCatDriver(G.gpOrder[2]) or G.isCatDriver(G.gpOrder[3])
    G.state = "podium"
    MP.endFocus = 1
    MP.resetMenuNav(0.15)
    G.spawnConfetti()
    G.spawnFireworks()
    sfx.stop()
    if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
    sfx.play(catOnPodium and "cheer" or "boo")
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
      gfx.rect_outline(92, ry, 456, 26, isPl and C.greenDk or C.card, isPl and C.green or C.border)
      local rkCol = (idx == 1) and C.gold or ((idx == 2) and C.silver or ((idx == 3) and C.bronze or C.muted))
      gfx.text(104, ry + 6, string.format("%d.", idx), rkCol, 2)
      gfx.circle(142, ry + 13, 6, G.DRIVERS[drv].c565)
      local nm = G.DRIVERS[drv].name .. (isPl and " (DU)" or "")
      gfx.text(158, ry + 9, nm, C.white, 1)
      gfx.text(348, ry + 9, string.format("+%d Pkt", G.gpLastPts[drv] or 0), isPl and C.amber or C.green, 1)
      gfx.text(448, ry + 6, string.format("%2d Pkt", G.gpTotals[drv] or 0), isPl and C.amber or C.white, 2)
    end

    local nextLbl = (G.gpRaceIdx < nTr) and "NAECHSTES RENNEN >" or "ZUR SIEGEREHRUNG!"
    drawCursorBox(130, 260, 240, 42, MP.endFocus == 1, false, C.orange, C.amber)
    gfx.text(130 + math.floor((240 - gfx.text_width(nextLbl, 1)) / 2), 277, nextLbl, focusCol(MP.endFocus == 1, C.white), 1)
    drawCursorBox(386, 260, 124, 42, MP.endFocus == 2, false, C.card, C.border)
    gfx.text(386 + math.floor((124 - gfx.text_width("MENUE", 1)) / 2), 277, "MENUE", focusCol(MP.endFocus == 2, C.white), 1)
  end

  function UI.drawPodium()
    local now = game.time()
    local catOnPodium = drawAnimatedPodiumScene(G.gpOrder, true, now)

    local plRank, plPts = 6, 0
    for rk, drv in ipairs(G.gpOrder) do
      if drv == G.selDriver then plRank = rk; plPts = G.gpTotals[drv] or 0; break end
    end

    local banner = (plRank == 1) and "GOLD-POKAL! LOLA-CUP SIEGER!" or
                   ((plRank == 2) and "SILBER-POKAL! 2. PLATZ!" or
                   ((plRank == 3) and "BRONZE-POKAL! 3. PLATZ!" or string.format("%d. PLATZ IM LOLA-CUP!", plRank)))
    local bCol = (plRank == 1) and C.gold or ((plRank == 2) and C.silver or ((plRank == 3) and C.bronze or C.padCyan))
    gfx.rect_outline(52, 6, 536, 40, C.padDark, bCol)
    gfx.text(320 - math.floor(gfx.text_width(banner, 2) / 2), 11, banner, bCol, 2)
    local sub = string.format("Du: %d/%d Pkt (%s) · %s", plPts, #G.TRACKS * 10, G.SPEED_TIERS[G.speedTier].short,
      catOnPodium and "Katzen-Tribuene jubelt!" or "BUUUH! Keine Katze auf dem Podium!")
    gfx.text(320 - math.floor(gfx.text_width(sub, 1) / 2), 32, sub, catOnPodium and C.green or C.amber, 1)

    drawCursorBox(164, 294, 148, 32, MP.endFocus == 1, false, C.orange, C.amber)
    gfx.text(164 + math.floor((148 - gfx.text_width("NEUER CUP", 1)) / 2), 306, "NEUER CUP", focusCol(MP.endFocus == 1, C.white), 1)
    drawCursorBox(328, 294, 148, 32, MP.endFocus == 2, false, C.card, C.border)
    gfx.text(328 + math.floor((148 - gfx.text_width("MENUE", 1)) / 2), 306, "MENUE", focusCol(MP.endFocus == 2, C.white), 1)
  end

  function UI.drawLobby()
    gfx.gradient(14, 24, 46, 26, 44, 82)
    local now = game.time()
    local step = MP.lobbyStep or 1
    if MP.role == "search" then step = 1
    elseif MP.role == "client" and step > 2 then step = 2 end
    local f = MP.mpFocus or 1
    local myIp = (net and net.local_ip) and net.local_ip() or ""
    local devNm = (net and net.device_name) and net.device_name() or ""

    -- 1) Obere Schritt-Leiste (Host: 4 Schritte, Client: 2 Schritte, Suche: 1..4 Vorschau)
    if MP.role == "client" then
      local cTitles = { "1. LOBBY", "2. BEREIT" }
      for s = 1, 2 do
        local sx = 12 + (s - 1) * 312
        local act = (step == s); local done = (s < step)
        gfx.rect_outline(sx, 4, 304, 22, act and C.blue or (done and C.cardSel or C.card), act and C.padCyan or (done and C.green or C.border))
        local lbl = (act and "> " or (done and "OK " or "")) .. cTitles[s]
        gfx.text(sx + math.floor((304 - gfx.text_width(lbl, 1)) / 2), 11, lbl, act and C.white or (done and C.amber or C.muted), 1)
      end
    else
      local hTitles = { "1. LOBBY", "2. SPIELER", "3. SETUP", "4. STRECKE" }
      for s = 1, 4 do
        local sx = 12 + (s - 1) * 156
        local act = (step == s); local done = (s < step)
        gfx.rect_outline(sx, 4, 148, 22, act and C.blue or (done and C.cardSel or C.card), act and C.padCyan or (done and C.green or C.border))
        local lbl = (act and "> " or (done and "OK " or "")) .. hTitles[s]
        gfx.text(sx + math.floor((148 - gfx.text_width(lbl, 1)) / 2), 11, lbl, act and C.white or (done and C.amber or C.muted), 1)
      end
    end

    if step == 1 then
      -- Schritt 1: WLAN Lobby (Links Aktionen, Rechts gefundene Raeume)
      gfx.rect_outline(12, 34, 222, 266, C.panel, C.border)
      local ipTxt = (myIp ~= "") and myIp or "KEIN WLAN"
      gfx.text(20, 38, "WLAN: " .. ipTxt, (myIp ~= "") and C.padCyan or C.red, 1)

      local actions = {
        { lbl = "RAUM HOSTEN", sub = "Neues Spiel eroeffnen", fill = C.orange, rim = C.amber,   fg = C.white, subCol = C.white },
        { lbl = "NEU SUCHEN",  sub = "Broadcast im WLAN",     fill = C.blue,   rim = C.padCyan, fg = C.black, subCol = C.black },
        { lbl = "OPTIONEN",    sub = (MP.RES_NAMES[G.res3dMode] or "640p"), fill = C.card, rim = C.border, fg = C.white, subCol = C.muted },
        { lbl = "< HAUPTMENUE", sub = "Zurueck zur Auswahl",  fill = C.card,   rim = C.border,  fg = C.white, subCol = C.muted },
      }
      local ys = { 54, 118, 180, 242 }
      local hs = { 54, 54, 52, 48 }
      for i = 1, 4 do
        local foc = (f == i)
        drawCursorBox(16, ys[i], 212, hs[i], foc, false, actions[i].fill, actions[i].rim)
        local t = (foc and "> " or "") .. actions[i].lbl
        gfx.text(16 + math.floor((212 - gfx.text_width(t, 1)) / 2), ys[i] + math.floor(hs[i] * 0.28), t, focusCol(foc, actions[i].fg), 1)
        gfx.text(16 + math.floor((212 - gfx.text_width(actions[i].sub, 1)) / 2), ys[i] + math.floor(hs[i] * 0.60), actions[i].sub, focusCol(foc, actions[i].subCol), 1)
      end

      gfx.rect_outline(240, 34, 388, 266, C.panel, C.border)
      gfx.text(250, 44, "GEFUNDENE RAEUME IM WLAN (2-6 SPIELER):", C.amber, 1)
      local list = MP.getSortedFound()
      if #list == 0 then
        gfx.text(250, 110, "Noch kein Host gefunden...", C.white, 2)
        gfx.text(250, 144, "Auf anderem Geraet: WLAN -> RAUM HOSTEN", C.muted, 1)
        gfx.text(250, 162, "Oder links selbst einen Raum starten!", C.padCyan, 1)
      else
        for idx, h in ipairs(list) do
          if idx <= 4 then
            local ry = 66 + (idx - 1) * 56
            local foc = (f == 4 + idx)
            drawCursorBox(246, ry, 372, 48, foc, true, C.greenDk, C.green)
            local l1 = (foc and "> " or "") .. string.format("%s (%s)", h.name, h.ip)
            local l2 = string.format("%s · %s · %d/6 Spieler · [A] Beitreten",
              G.TRACKS[h.tr] and G.TRACKS[h.tr].short or "", G.SPEED_TIERS[h.tier] and G.SPEED_TIERS[h.tier].short or "", h.humans)
            gfx.text(256, ry + 10, l1, focusCol(foc, C.white), 1)
            gfx.text(256, ry + 28, l2, focusCol(foc, C.amber), 1)
            gfx.rect_outline(564, ry + 14, 46, 18, foc and C.black or C.green, foc and C.white or C.white)
            gfx.text(572, ry + 19, "AKTIV", foc and C.amber or C.black, 1)
          end
        end
      end

    elseif step == 2 then
      -- Schritt 2: Live-Spielerliste (links) + Fahrer/Kart/Farbe + Vorschau (rechts)
      local isHost = (MP.role == "host")
      gfx.rect_outline(12, 34, 316, 266, C.panel, isHost and C.amber or C.padCyan)
      local hTxt = isHost
        and string.format("LOBBY (%d/6) · %s", MP.humanCount(), (myIp ~= "") and myIp or "Host")
        or ("VERBUNDEN: " .. (MP.hostName or "Host"))
      gfx.text(22, 42, hTxt, isHost and C.amber or C.padCyan, 1)
      for s = 1, 6 do
        local ry = 58 + (s - 1) * 39
        local isMe = isHost and (s == 1) or ((not isHost) and s == MP.slot)
        local p = isHost and MP.peers[s] or nil
        local row = (not isHost) and MP.lobbyRows[s] or nil
        local occupied = isMe or (p ~= nil) or (row and row.isHuman)
        local drv = isMe and G.selDriver or (p and p.drv or (row and row.drv or ((s % #G.DRIVERS) + 1)))
        local krt = isMe and G.selKart or (p and p.kart or (row and row.kart or ((s % #G.KARTS) + 1)))
        local nm = isMe and ((isHost and (MP.hostName or "Du") .. " (HOST)") or ((row and row.name or devNm) .. " (DU)"))
          or (p and p.name or (row and row.name or "KI-Gegner (frei)"))
        gfx.rect_outline(20, ry, 300, 34, occupied and C.cardSel or C.card, isMe and C.amber or (occupied and C.padCyan or C.border))
        gfx.circle(34, ry + 17, 6, G.DRIVERS[drv] and G.DRIVERS[drv].c565 or C.white)
        gfx.text(46, ry + 7, string.format("%d. %s", s, nm), isMe and C.amber or (occupied and C.white or C.muted), 1)
        gfx.text(46, ry + 20, G.DRIVERS[drv].name .. " · " .. (G.KARTS[krt] and G.KARTS[krt].name or "Kart"), occupied and C.padCyan or C.muted, 1)
      end

      gfx.rect_outline(334, 34, 294, 266, C.panel, C.border)
      gfx.rect_outline(342, 42, 278, 76, C.card, C.orange)
      local bob = math.sin(now * 6) * 1.0
      G.drawModularKart2D(1, G.selDriver, 481, 112 + bob, 0.72, 0, G.H, "front", false, 0)
      local drvNm = G.DRIVERS[G.selDriver] and G.DRIVERS[G.selDriver].name or ""
      local krtNm = G.KARTS[G.selKart] and G.KARTS[G.selKart].name or ""
      local colNm = G.KART_COLORS[G.selKartCol] and G.KART_COLORS[G.selKartCol].name or ""
      if not isHost then
        gfx.text(350, 48, "HOST: " .. (G.TRACKS[G.trackIdx].short or ""), C.padCyan, 1)
        gfx.text(350, 62, (G.SPEED_TIERS[G.speedTier].short or "") .. " · KI " .. (G.AI_DIFFS[G.aiDiff].short or ""), C.muted, 1)
        gfx.text(544, 48, "WARTE...", C.green, 1)
      end

      local rows = {
        { y = 124, h = 32, lbl = "FAHRER:  < " .. drvNm .. " >", fill = C.card, rim = C.border, col = C.white },
        { y = 160, h = 32, lbl = "KART:    < " .. krtNm .. " >", fill = C.card, rim = C.border, col = C.white },
        { y = 196, h = 32, lbl = "FARBE:   < " .. colNm .. " >", fill = C.card, rim = C.border, col = C.amber },
        { y = 234, h = 30, lbl = isHost and "WEITER ZU SETUP >" or "OPTIONEN", fill = isHost and C.orange or C.card, rim = isHost and C.amber or C.padCyan, col = C.white },
        { y = 268, h = 26, lbl = isHost and "< RAUM SCHLIESSEN" or "< RAUM VERLASSEN", fill = C.card, rim = C.red, col = C.white },
      }
      for i = 1, #rows do
        local r = rows[i]
        local foc = (f == i)
        drawCursorBox(342, r.y, 278, r.h, foc, false, r.fill, r.rim)
        local t = (foc and "> " or "") .. r.lbl
        gfx.text(342 + math.floor((278 - gfx.text_width(t, 1)) / 2), r.y + math.floor((r.h - 8) / 2), t, focusCol(foc, r.col), 1)
      end

    elseif step == 3 and MP.role == "host" then
      -- Schritt 3: Spiel-Setup (vertikal -> Hoch/Runter waehlt, Links/Rechts aendert Wert!)
      gfx.rect_outline(12, 34, 616, 266, C.panel, C.border)
      gfx.text(24, 42, "RENN-SETUP EINSTELLEN", C.amber, 1)
      local pBadge = string.format("%d/6 SPIELER IN LOBBY", MP.humanCount())
      gfx.text(616 - gfx.text_width(pBadge, 1), 42, pBadge, C.padCyan, 1)

      local isGp = (G.gameMode == "gp")
      local tier = G.SPEED_TIERS[G.speedTier] or G.SPEED_TIERS[1]
      local diff = G.AI_DIFFS[G.aiDiff] or G.AI_DIFFS[2]
      local rm = clamp(G.res3dMode, 1, #MP.RES_NAMES)
      local optVal = MP.RES_NAMES[rm] .. " · " .. (G.sharpFilter and "Scharf" or "Weich") .. (G.imuOn and " · IMU" or "")

      local items = {
        { lbl = "MODUS",      val = isGp and ("< GRAND PRIX (" .. #G.TRACKS .. " Rennen) >") or "< EINZELRENNEN >", col = isGp and C.amber or C.padCyan },
        { lbl = "TEMPOSTUFE", val = "< " .. tier.name .. " (" .. tier.short .. ") >", col = C.amber },
        { lbl = "KI-STAERKE", val = "< " .. diff.short .. " >", col = (G.aiDiff == 3) and C.red or C.green },
        { lbl = "OPTIONEN",   val = optVal .. "   [A] Oeffnen", col = C.white },
      }
      for i = 1, 4 do
        local ry = 58 + (i - 1) * 48
        local foc = (f == i)
        drawCursorBox(24, ry, 592, 40, foc, false, C.card, C.border)
        gfx.text(38, ry + 16, (foc and "> " or "") .. items[i].lbl, focusCol(foc, C.muted), 1)
        gfx.text(602 - gfx.text_width(items[i].val, 1), ry + 16, items[i].val, focusCol(foc, items[i].col), 1)
      end

      drawCursorBox(24, 252, 192, 42, f == 5, false, C.card, C.border)
      gfx.text(24 + math.floor((192 - gfx.text_width("< ZURUECK", 1)) / 2), 269, "< ZURUECK", focusCol(f == 5, C.white), 1)
      drawCursorBox(228, 252, 388, 42, f == 6, false, C.orange, C.amber)
      local nx = isGp and "WEITER ZU CUP-START >" or "WEITER ZU STRECKE >"
      gfx.text(228 + math.floor((388 - gfx.text_width(nx, 1)) / 2), 269, nx, focusCol(f == 6, C.white), 1)

    else
      -- Schritt 4: Strecke (Einzel) oder Lola-Cup (GP) + Start (Host)
      gfx.rect_outline(12, 34, 404, 266, C.panel, C.border)
      if G.gameMode == "gp" then
        gfx.text(24, 46, "LOLA-CUP · ALLE " .. #G.TRACKS .. " RENNEN", C.amber, 2)
        local rowH = (#G.TRACKS > 8) and 21 or ((#G.TRACKS > 7) and 23 or 26)
        for tr = 1, #G.TRACKS do
          local ry = ((#G.TRACKS > 8) and 68 or 72) + (tr - 1) * rowH
          local is3d = (tr >= 5)
          gfx.rect_outline(24, ry, 380, math.min(22, rowH - 1), C.card, is3d and C.padCyan or C.border)
          local rowTy = (rowH < 23) and 6 or 7
          gfx.text(34, ry + rowTy, tr .. ". " .. G.TRACKS[tr].name, C.white, 1)
          gfx.text(346, ry + rowTy, is3d and "[3D]" or "[2D]", is3d and C.padCyan or C.muted, 1)
        end
        gfx.text(24, 268, "Alle Spieler fahren alle " .. #G.TRACKS .. " Rennen nacheinander!", C.muted, 1)
      else
        gfx.text(20, 42, "STRECKE WAEHLEN:", C.amber, 1)
        local nTr = #G.TRACKS
        for tr = 1, nTr do
          local bx, by, bw, bh = MP.trackCardRect(tr, nTr)
          local active = (G.trackIdx == tr)
          local foc = (f == tr)
          local is3d = (tr >= 5)
          drawCursorBox(bx, by, bw, bh, foc, active, C.card, is3d and C.blue or C.border)
          local lbl = (foc and "> " or "") .. tr .. ": " .. G.TRACKS[tr].name
          local ty0 = (bh < 42) and 6 or 8
          gfx.text(bx + 8, by + ty0, lbl, focusCol(foc, C.white), 1)
          local bt = (G.bestTenths[tr] and G.bestTenths[tr][G.speedTier] or 0) / 10.0
          local sub = (is3d and "3D · " or "2D · ") .. "Best: " .. G.fmtTime(bt)
          gfx.text(bx + 8, by + ty0 + 17, sub, focusCol(foc, active and C.amber or C.muted), 1)
        end
        gfx.text(20, 268, "Tipp: Mit D-Pad waehlen, [A] startet fuer alle!", C.muted, 1)
      end

      gfx.rect_outline(424, 34, 204, 266, C.panel, C.amber)
      gfx.text(434, 44, string.format("WLAN LOBBY: %d/6", MP.humanCount()), C.amber, 1)
      G.drawModularKart2D(1, G.selDriver, 526, 126, 0.72, 0, G.H, "front", false, 0)
      gfx.text(434, 134, G.DRIVERS[G.selDriver].name .. " · " .. G.KARTS[G.selKart].name, C.white, 1)
      gfx.text(434, 148, G.SPEED_TIERS[G.speedTier].short .. " · KI " .. G.AI_DIFFS[G.aiDiff].short, C.padCyan, 1)
      gfx.text(434, 162, (MP.RES_NAMES[G.res3dMode] or "640p"), C.muted, 1)

      drawCursorBox(434, 186, 182, 34, f == MP.FOCUS_KART, false, C.card, C.border)
      gfx.text(434 + math.floor((182 - gfx.text_width("< SETUP AENDERN", 1)) / 2), 199, "< SETUP AENDERN", focusCol(f == MP.FOCUS_KART, C.white), 1)

      drawCursorBox(434, 228, 182, 64, f == MP.FOCUS_START, false, C.orange, C.amber)
      local st = "RENNEN STARTEN!"
      gfx.text(434 + math.floor((182 - gfx.text_width(st, 1)) / 2), 255, st, focusCol(f == MP.FOCUS_START, C.white), 1)
    end

    -- 3) Untere Hinweis-Leiste + Optionen-Button
    local hint = MP.hasPad and "[D-PAD] Waehlen · [A] OK · [B] Zurueck · [START] Optionen" or "Antippen zum Waehlen · Oben Schritt antippen"
    gfx.text(12, 314, hint, C.muted, 1)
    gfx.rect_outline(522, 306, 106, 24, C.card, C.padCyan)
    gfx.text(522 + math.floor((106 - gfx.text_width("OPTIONEN", 1)) / 2), 314, "OPTIONEN", C.padCyan, 1)
  end

  function UI.drawPauseOverlay()
    gfx.rect_alpha(0, 0, G.W, G.H, C.black, 175)
    local px, py, pw, ph = 152, 22, 336, 288
    gfx.rect_outline(px, py, pw, ph, C.panel, C.amber)
    gfx.text(px + math.floor((pw - gfx.text_width("PAUSE", 2)) / 2), py + 10, "PAUSE", C.amber, 2)
    local sub = G.TRACKS[G.trackIdx].name .. " · " .. G.SPEED_TIERS[G.speedTier].short
    gfx.text(px + math.floor((pw - gfx.text_width(sub, 1)) / 2), py + 32, sub, C.muted, 1)

    local items = MP.getPauseItems()
    MP.pauseFocus = clamp(MP.pauseFocus, 1, #items)
    local bx, bw, bh, by0, step = MP.pauseLayout(#items)
    for i = 1, #items do
      local it = items[i]
      local by = by0 + (i - 1) * step
      local sel = (i == MP.pauseFocus)
      local baseF = (it.id == "exit") and gfx.rgb(88, 22, 28) or C.black
      local baseR = (it.id == "exit") and C.red or ((it.id == "menu") and C.amber or C.border)
      drawCursorBox(bx, by, bw, bh, sel, false, baseF, baseR)
      gfx.text(bx + math.floor((bw - gfx.text_width(it.label, 1)) / 2), by + math.floor((bh - 8) / 2), it.label, focusCol(sel, C.white), 1)
    end
  end

  function UI.drawMenuSystemOverlay()
    gfx.rect_alpha(0, 0, G.W, G.H, C.black, 180)
    local px, py, pw, ph = 132, 18, 376, 296
    gfx.rect_outline(px, py, pw, ph, C.panel, C.padCyan)
    gfx.text(px + math.floor((pw - gfx.text_width("OPTIONEN & SPIELMENUE", 2)) / 2), py + 12, "OPTIONEN & SPIELMENUE", C.amber, 2)

    local items = MP.getMenuOptionsItems()
    MP.pauseFocus = clamp(MP.pauseFocus, 1, #items)
    local bx, bw, bh, by0, step = MP.optionsLayout(#items)
    for i = 1, #items do
      local it = items[i]
      local by = by0 + (i - 1) * step
      local sel = (i == MP.pauseFocus)
      local baseF = (it.id == "exit") and gfx.rgb(88, 22, 28) or C.black
      local baseR = (it.id == "exit") and C.red or C.border
      drawCursorBox(bx, by, bw, bh, sel, false, baseF, baseR)
      gfx.text(bx + math.floor((bw - gfx.text_width(it.label, 1)) / 2), by + math.floor((bh - 8) / 2), it.label, focusCol(sel, C.white), 1)
    end
  end
end
