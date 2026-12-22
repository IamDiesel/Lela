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

  local function medalLabel(md)
    if md == 1 then return "GOLD"
    elseif md == 2 then return "SILBER"
    elseif md == 3 then return "BRONZE" end
    return "KEIN POKAL"
  end

  local function getActiveCupPreviewTrack(selIdx, pvTracks, now)
    local nTr = #pvTracks
    if nTr <= 0 then return 1, 1 end
    if MP.gpPreviewPinCup == selIdx and MP.gpPreviewPinIdx and pvTracks[MP.gpPreviewPinIdx] then
      return pvTracks[MP.gpPreviewPinIdx], MP.gpPreviewPinIdx
    end
    local idx = (math.floor(now / 2.2) % nTr) + 1
    return pvTracks[idx] or 1, idx
  end

  local function drawTrackPreviewBox(tid, x, y, w, h, rimCol, topBadge, botLeft, botRight)
    local sp = G.ensureTrackPreview(tid)
    gfx.rect(x, y, w, h, C.padDark)
    if sp then
      gfx.sprite(sp, x, y, false, w / 368.0)
    else
      local msg = "Vorschau #" .. tostring(tid)
      gfx.text(x + math.floor((w - gfx.text_width(msg, 1)) * 0.5), y + math.floor((h - 8) * 0.5), msg, C.muted, 1)
    end
    gfx.rect(x, y, w, 1, rimCol or C.border)
    gfx.rect(x, y + h - 1, w, 1, rimCol or C.border)
    gfx.rect(x, y, 1, h, rimCol or C.border)
    gfx.rect(x + w - 1, y, 1, h, rimCol or C.border)
    if topBadge and topBadge ~= "" then
      local bw = gfx.text_width(topBadge, 1) + 8
      local bx = x + w - bw - 3
      local by = y + 3
      local bCol = (topBadge == "3D") and C.padCyan or C.amber
      gfx.rect_alpha(bx, by, bw, 12, C.padDark, 195)
      gfx.rect(bx, by, bw, 1, bCol)
      gfx.rect(bx, by + 11, bw, 1, bCol)
      gfx.rect(bx, by, 1, 12, bCol)
      gfx.rect(bx + bw - 1, by, 1, 12, bCol)
      gfx.text(bx + 4, by + 3, topBadge, bCol, 1)
    end
    if (botLeft and botLeft ~= "") or (botRight and botRight ~= "") then
      gfx.rect_alpha(x + 1, y + h - 15, w - 2, 14, C.padDark, 190)
      if botLeft and botLeft ~= "" then
        local bl = botLeft
        local maxBl = w - ((botRight and botRight ~= "") and (gfx.text_width(botRight, 1) + 16) or 10)
        while #bl > 4 and gfx.text_width(bl, 1) > maxBl do
          bl = string.sub(bl, 1, #bl - 2)
        end
        if bl ~= botLeft then bl = bl .. "." end
        gfx.text(x + 5, y + h - 11, bl, C.white, 1)
      end
      if botRight and botRight ~= "" then
        gfx.text(x + w - gfx.text_width(botRight, 1) - 5, y + h - 11, botRight, C.padCyan, 1)
      end
    end
  end

  local function drawGpCupSelector(f, isLobby)
    gfx.text(20, 42, "GRAND PRIX CUP WAEHLEN:", C.amber, 1)
    local selIdx = G.clamp(G.selGpCup or 1, 1, #G.GP_CUPS)
    for ci = 1, #G.GP_CUPS do
      local cup = G.GP_CUPS[ci]
      local trList = G.getGpTracks(ci)
      local cy = 58 + (ci - 1) * 42
      local active = (selIdx == ci)
      local foc = (f == ci)
      drawCursorBox(20, cy, 186, 38, foc, active, C.card, cup.isAll and C.amber or (cup.isCustom and C.padCyan or C.border))
      local ttl = (foc and "> " or "") .. cup.name
      if #ttl > 22 then ttl = string.sub(ttl, 1, 21) .. "." end
      gfx.text(28, cy + 7, ttl, focusCol(foc, C.white), 1)
      local sub = cup.isAll and ("Alle " .. #trList .. " Rennen")
               or (cup.isCustom and (#trList .. " eigene Rennen")
               or (#trList .. " Rennen · " .. ((trList[1] and trList[1] >= 5) and "3D" or "2D")))
      gfx.text(28, cy + 22, sub, focusCol(foc, active and C.amber or C.muted), 1)
      if active then
        gfx.rect_outline(178, cy + 4, 22, 12, foc and C.black or C.greenDk, foc and C.white or C.green)
        gfx.text(183, cy + 6, "OK", foc and C.amber or C.white, 1)
      end
    end

    -- Rechte Vorschau-Karte mit Streckenliste & Rekord / Bearbeiten-Button
    local pvCup = G.getGpCup(selIdx)
    local pvTracks = G.getGpTracks(selIdx)
    local _, activeRowIdx = getActiveCupPreviewTrack(selIdx, pvTracks, game.time())
    gfx.rect_outline(214, 58, 194, 206, C.card, pvCup.isCustom and C.padCyan or (pvCup.isAll and C.amber or C.border))
    gfx.text(222, 65, pvCup.name, C.amber, 1)
    gfx.text(222, 78, pvCup.tag or "", C.muted, 1)

    local nTr = #pvTracks
    local listY0 = 93
    local maxH = (pvCup.isCustom or nTr <= 6) and 126 or 132
    local stepY = (nTr > 7) and 13 or ((nTr > 5) and 16 or 21)
    if listY0 + nTr * stepY > listY0 + maxH then stepY = math.max(12, math.floor(maxH / math.max(1, nTr))) end
    for i, tid in ipairs(pvTracks) do
      local tm = G.TRACKS[tid]
      if tm then
        local ry = listY0 + (i - 1) * stepY
        local is3d = (tid >= 5)
        local isPv = (i == activeRowIdx)
        if isPv then
          gfx.rect_alpha(217, ry - 2, 188, math.max(11, stepY - 1), C.blue, 140)
        end
        local nm = tm.name
        if #nm > 19 then nm = string.sub(nm, 1, 18) .. "." end
        local pref = isPv and "> " or "  "
        gfx.text(219, ry, string.format("%s%d. %s", pref, i, nm), isPv and C.amber or C.white, 1)
        gfx.text(382, ry, is3d and "3D" or "2D", is3d and C.padCyan or C.muted, 1)
      end
    end

    local bp, md = G.getGpRecord(selIdx, G.speedTier)
    if pvCup.isCustom then
      local focE = (f == MP.FOCUS_EDIT)
      drawCursorBox(220, 224, 182, 34, focE, false, C.blue, C.padCyan)
      local bl = "CUP BEARBEITEN"
      gfx.text(220 + math.floor((182 - gfx.text_width(bl, 1)) / 2), 237, bl, focusCol(focE, C.white), 1)
    else
      gfx.rect_outline(220, 228, 182, 28, C.panel, (md > 0) and C.gold or C.border)
      local recTxt = (bp > 0)
        and string.format("%d/%d · %s", bp, nTr * G.GP_POINTS[1], medalLabel(md))
        or "Noch kein Pokal"
      gfx.text(220 + math.floor((182 - gfx.text_width(recTxt, 1)) / 2), 238, recTxt, (md > 0) and C.green or C.muted, 1)
    end

    local tip
    if pvCup.isCustom then
      tip = (bp > 0)
        and string.format("Eigener Cup Rekord: %d/%d · %s", bp, nTr * G.GP_POINTS[1], medalLabel(md))
        or "Tipp: Zeile tippen = Vorschau · Cup bearbeiten"
    elseif isLobby then
      tip = "Alle fahren " .. nTr .. " Rennen · Zeile tippen = Vorschau"
    else
      tip = string.format("Rekord (%s): %d/%d Pkt · %s", G.SPEED_TIERS[G.speedTier].short, bp, nTr * G.GP_POINTS[1], medalLabel(md))
    end
    gfx.text(20, 274, tip, (bp > 0) and C.green or C.muted, 1)
  end

  function UI.drawMenu()
    gfx.gradient(14, 24, 46, 26, 44, 82)
    local step = G.menuStep or 1
    local f    = MP.menuFocus or 1
    local now  = game.time()

    -- 1) Gemeinsame 4-Schritt-Leiste oben (f = 101..104 per D-Pad erreichbar!)
    local stepTitles = { "1. MODUS", "2. FAHRER", "3. KART", "4. STRECKE" }
    for s = 1, 4 do
      local sx = 12 + (s - 1) * 156
      local act = (step == s)
      local done = (s < step)
      local focT = (f == 100 + s)
      local fill = focT and C.gold or (act and C.blue or (done and C.cardSel or C.card))
      local rim  = focT and C.white or (act and C.padCyan or (done and C.green or C.border))
      gfx.rect_outline(sx, 4, 148, 22, fill, rim)
      local prefix = act and "> " or (done and "OK " or "")
      local lbl = prefix .. stepTitles[s]
      gfx.text(sx + math.floor((148 - gfx.text_width(lbl, 1)) / 2), 11, lbl, focT and C.black or (act and C.white or (done and C.amber or C.muted)), 1)
    end

    if step == 1 then
      -- Schritt 1: Modus (1=GP, 2=Einzel, 3=WLAN)
      local netIp = (net and net.local_ip) and net.local_ip() or ""
      local gpCup = G.getGpCup(G.selGpCup)
      local gpTracks = G.getGpTracks(G.selGpCup)
      local bp, md = G.getGpRecord(G.selGpCup, G.speedTier)
      local mTxt = medalLabel(md)
      local cards = {
        { title = "GRAND PRIX", sub = gpCup.name .. " (" .. #gpTracks .. " Rennen)", sub2 = (bp > 0) and string.format("Rekord: %d/%d (%s)", bp, #gpTracks * G.GP_POINTS[1], mTxt) or (#G.GP_CUPS .. " Cups · Eigener Cup"), sel = (G.gameMode == "gp"), col = C.orange },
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
        { lbl = "TEMPOSTUFE", val = tier.name .. " (" .. tier.short .. ")", hint = "[A] wechseln", col = C.amber },
        { lbl = "KI-STAERKE", val = diff.short, hint = "[A] wechseln", col = (G.aiDiff == 3) and C.red or C.green },
        { lbl = "OPTIONEN", val = (MP.RES_NAMES[G.res3dMode] or "640p"), hint = ((not G.pipeAvail) and (G.sharpFilter and "Scharf" or "Weich") or "Audio · Grafik") .. (G.imuOn and " · IMU" or ""), col = C.padCyan },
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
      -- Schritt 2: 4x3 Fahrer (11 Fahrer + Zufall ?) + rechte Live-Vorschau inkl. fokussierbarem Skin-Umschalter (13) & Weiter (14)
      local gx0, gy0, cw, ch, gap = 12, 36, 92, 84, 6
      local ks1 = G.racerKartSpr[1]
      local nDrv = #G.DRIVERS
      for i = 1, 12 do
        local r = math.floor((i - 1) / 4); local c = (i - 1) % 4
        local x = gx0 + c * (cw + gap); local y = gy0 + r * (ch + gap)
        local foc = (f == i)
        if i <= nDrv then
          local sel = (i == G.selDriver)
          drawCursorBox(x, y, cw, ch, foc, sel, C.panel, C.border)
          if sel then
            gfx.rect_outline(x + cw - 24, y + 4, 20, 12, C.greenDk, C.green)
            gfx.text(x + cw - 19, y + 6, "OK", C.white, 1)
          end
          if G.PROG and G.PROG.isDriverSkinUnlocked(i) then
            local skOn = G.PROG.isDriverSkinEnabled(i)
            gfx.circle(x + 9, y + 10, 4, skOn and C.gold or C.padCyan)
          end
          local cxD, byD = x + math.floor(cw * 0.5), y + 66
          if not (G.sprDrvThumb and G.sprDrvThumb[i]) then
            G.sprDrvThumb = G.sprDrvThumb or {}
            G.sprDrvThumb[i] = G.sprDrvFront[i] or gfx.load_sprite("sprites/drv_" .. G.DRIVERS[i].id .. "_front.png")
          end
          local spDrvThumb = G.sprDrvThumb[i] or G.sprDrvFront[i]
          if ks1 and ks1.front then
            gfx.sprite_3d(ks1.front, cxD, byD, 0.58, 0, G.H, false)
          end
          if spDrvThumb then
            gfx.sprite_3d(spDrvThumb, cxD, byD, 0.58, 0, G.H, false)
          end
          if ks1 and ks1.frontLip then
            gfx.sprite_3d(ks1.frontLip, cxD, byD, 0.58, 0, G.H, false)
          end
          local nm = G.DRIVERS[i].name
          while #nm > 4 and gfx.text_width(nm, 1) > cw - 8 do nm = string.sub(nm, 1, #nm - 2) end
          gfx.text(x + math.floor((cw - gfx.text_width(nm, 1)) / 2), y + ch - 13, nm, focusCol(foc, C.white), 1)
        else
          -- Kachel 12: Zufalls-Fahrer
          drawCursorBox(x, y, cw, ch, foc, false, C.card, C.amber)
          gfx.text(x + math.floor((cw - gfx.text_width("?", 2)) / 2), y + 26, "?", focusCol(foc, C.amber), 2)
          local zLbl = "ZUFALL"
          gfx.text(x + math.floor((cw - gfx.text_width(zLbl, 1)) / 2), y + ch - 15, zLbl, focusCol(foc, C.white), 1)
        end
      end

      local showDrv = (f >= 1 and f <= nDrv) and f or G.selDriver
      local drv = G.DRIVERS[showDrv] or G.DRIVERS[1]
      local isLogged = (showDrv == G.selDriver)
      local skUnlocked = G.PROG and G.PROG.isDriverSkinUnlocked(showDrv)
      local skActive = G.getDriverSkinActive(showDrv)
      G.ensureDriverSprites(showDrv, skActive)
      G.pruneDriverSprites({ [G.selDriver] = true, [showDrv] = true })

      gfx.rect_outline(408, 36, 220, 264, C.panel, C.border)
      gfx.text(420, 46, isLogged and "EINGELOGGT [OK]" or "VORSCHAU:", isLogged and C.green or C.padCyan, 1)
      gfx.rect_outline(418, 60, 200, 124, C.card, isLogged and C.orange or C.border)
      local bob = math.sin(now * 6) * 1.2
      G.drawModularKart2D(1, showDrv, 518, 162 + bob, 1.04, 0, G.H, "front", false, 0)
      local hdrNm = drv.name .. (skActive and (" · " .. (drv.skinName or "Skin")) or "")
      while #hdrNm > 6 and gfx.text_width(hdrNm, 1) > 198 do
        hdrNm = string.sub(hdrNm, 1, #hdrNm - 2)
      end
      gfx.text(420, 189, hdrNm, C.amber, 1)
      local qp = G.getQuip(showDrv, "start")
      if #qp > 31 then qp = string.sub(qp, 1, 30) .. "." end
      gfx.text(420, 202, qp, C.white, 1)

      -- Skin-Umschalter (f == 13 per D-Pad erreichbar!)
      local skinNm = drv.skinName or "Skin"
      local focSk = (f == 13)
      if skUnlocked then
        drawCursorBox(418, 216, 200, 28, focSk, skActive, skActive and C.greenDk or C.card, skActive and C.green or C.amber)
        local sLbl = skActive and ("SKIN: " .. skinNm .. " [AN]") or ("SKIN: " .. skinNm .. " [AUS]")
        while #sLbl > 8 and gfx.text_width(sLbl, 1) > 190 do
          sLbl = string.sub(sLbl, 1, #sLbl - 2)
        end
        gfx.text(418 + math.floor((200 - gfx.text_width(sLbl, 1)) / 2), 226, sLbl, focusCol(focSk, skActive and C.white or C.amber), 1)
      else
        drawCursorBox(418, 216, 200, 28, focSk, false, C.card, C.border)
        local l1 = "SKIN: " .. skinNm .. " (GESP.)"
        while #l1 > 8 and gfx.text_width(l1, 1) > 190 do l1 = string.sub(l1, 1, #l1 - 2) end
        gfx.text(418 + math.floor((200 - gfx.text_width(l1, 1)) / 2), 220, l1, focusCol(focSk, C.muted), 1)
        local hint = G.PROG and G.PROG.getDriverSkinHint(showDrv) or ""
        while #hint > 8 and gfx.text_width(hint, 1) > 190 do hint = string.sub(hint, 1, #hint - 2) end
        gfx.text(418 + math.floor((200 - gfx.text_width(hint, 1)) / 2), 232, hint, focusCol(focSk, C.amber), 1)
      end

      drawCursorBox(418, 254, 200, 38, f == 14, false, C.orange, C.amber)
      local bLbl = isLogged and "WEITER ZU KART >" or "EINLOGGEN & WEITER >"
      gfx.text(418 + math.floor((200 - gfx.text_width(bLbl, 1)) / 2), 269, bLbl, focusCol(f == 14, C.white), 1)

    elseif step == 3 then
      -- Schritt 3: 3x3 Karts (9), 2x7 Lackfarben (14), Boost-Effekt & Gleitschirm
      local nK = #G.KARTS
      local nC = #G.KART_COLORS
      local cBase = nK
      local fxF, glF, bkF, nxF = cBase + nC + 1, cBase + nC + 2, cBase + nC + 3, cBase + nC + 4
      local showKart = (f >= 1 and f <= nK) and f or G.selKart
      local showCol  = (f > cBase and f <= cBase + nC) and (f - cBase) or G.selKartCol
      local krt = G.KARTS[showKart] or G.KARTS[1]
      local col = G.KART_COLORS[showCol] or G.KART_COLORS[1]
      local kUnl = (not G.PROG) or G.PROG.isKartUnlocked(showKart)
      local cUnl = (not G.PROG) or G.PROG.isColorUnlocked(showCol)
      local fxIdx = (G.PROG and G.PROG.fxSkin) or 1
      local glIdx = (G.PROG and G.PROG.gliderSkin) or 1
      local fxDef = (G.EFFECT_SKINS and G.EFFECT_SKINS[fxIdx]) or { name = "Standard" }
      local glDef = (G.GLIDER_SKINS and G.GLIDER_SKINS[glIdx]) or { name = "Katzen-Gleiter" }
      local prevSlot = (showKart == G.selKart and showCol == G.selKartCol) and 1 or 2
      if prevSlot == 2 then
        G.refreshKartSlot(2, showKart, showCol)
      end

      gfx.rect_outline(12, 36, 256, 264, C.panel, C.border)
      local pvRim = (not (kUnl and cUnl)) and C.red or ((f == glF) and C.padCyan or ((f == fxF) and C.pink or ((showKart == G.selKart) and C.orange or C.border)))
      gfx.rect_outline(20, 44, 240, 122, C.card, pvRim)
      local bob = math.sin(now * 6.5) * 1.3
      local strutCol = (glIdx == 5) and C.gold or C.silver
      local gSpr = G.ensureGliderSprite and G.ensureGliderSprite(glIdx) or nil

      if f == glF then
        -- Spotlight-Vorschau: Kart + Fahrer MIT ausgewaehltem Gleitschirm im Flug!
        gfx.rect_alpha(21, 45, 238, 120, C.padCyan, 38)
        for wi = 0, 2 do
          local wy = 78 + wi * 28
          local wx = 26 + ((math.floor(now * 72 + wi * 80)) % 180)
          gfx.line(wx, wy, math.min(254, wx + 22), wy, C.white)
        end
        local kx, ky = 140, 160 + bob
        local gx, gy = 140, 106 + bob * 1.3
        gfx.line(gx - 15, gy - 11, kx - 10, ky - 34, strutCol)
        gfx.line(gx + 15, gy - 11, kx + 10, ky - 34, strutCol)
        G.drawModularKart2D(prevSlot, G.selDriver, kx, ky, 0.82, math.sin(now * 2.2) * 1.5, G.H, "rear", false, 0)
        if gSpr then
          gfx.sprite_3d(gSpr, gx, gy, 0.80, math.sin(now * 3.0) * 1.8, G.H, false)
        end
        gfx.rect_alpha(21, 45, 238, 15, C.padDark, 210)
        local gHdr = "GLEITSCHIRM: " .. glDef.name
        while #gHdr > 8 and gfx.text_width(gHdr, 1) > 228 do gHdr = string.sub(gHdr, 1, #gHdr - 2) end
        gfx.text(26, 48, gHdr, C.padCyan, 1)
        gfx.text(216, 154, "< > / A", C.white, 1)
      elseif f == fxF then
        -- Live-Vorschau: Boost-Flammen direkt aus der echten Auspuffduese des Karts!
        gfx.rect_alpha(21, 45, 238, 120, C.pink, 24)
        local kx, ky = 140, 146 + bob * 0.6
        G.drawModularKart2D(prevSlot, G.selDriver, kx, ky, 0.96, 0, G.H, "rear", false, 0)
        if FX and FX.drawBoostFlames then
          FX.drawBoostFlames(nil, kx, ky, 0.96, now, fxIdx, showKart, 0)
        end
        gfx.rect_alpha(21, 45, 238, 15, C.padDark, 210)
        local fHdr = "BOOST-EFFEKT: " .. fxDef.name
        while #fHdr > 8 and gfx.text_width(fHdr, 1) > 228 do fHdr = string.sub(fHdr, 1, #fHdr - 2) end
        gfx.text(26, 48, fHdr, C.pink, 1)
        gfx.text(216, 154, "< > / A", C.white, 1)
      else
        -- Standard-Vorschau: links Frontansicht, rechts Turntable MIT synchron rotierendem Gleitschirm!
        local tt = TURNTABLE[(math.floor(now * 1.8) % #TURNTABLE) + 1]
        local gRotSpr = (G.ensureGliderAngle and G.ensureGliderAngle(glIdx, tt[1])) or gSpr
        local isSide = (tt[1] == "side" or tt[1] == "drift")
        local stSpread = isSide and 6 or 11
        G.drawModularKart2D(prevSlot, G.selDriver, 74, 150 + bob, 0.92, 0, G.H, "front", false, 0)
        local kx, ky = 196, 158 + bob
        local gx, gy = 196, 108 + bob * 1.2
        gfx.line(gx - stSpread, gy - 8, kx - 8, ky - 32, strutCol)
        gfx.line(gx + stSpread, gy - 8, kx + 8, ky - 32, strutCol)
        G.drawModularKart2D(prevSlot, G.selDriver, kx, ky, 0.80, 0, G.H, tt[1], tt[2], 0)
        if gRotSpr then
          gfx.sprite_3d(gRotSpr, gx, gy, 0.60, math.sin(now * 2.8) * 1.5, G.H, tt[2])
        end
        if not kUnl then
          gfx.rect_alpha(21, 45, 238, 18, C.padDark, 210)
          local lh = "GESP.: " .. (G.PROG and G.PROG.getKartUnlockHint(showKart) or "")
          while #lh > 8 and gfx.text_width(lh, 1) > 230 do lh = string.sub(lh, 1, #lh - 2) end
          gfx.text(26, 50, lh, C.amber, 1)
        elseif not cUnl then
          gfx.rect_alpha(21, 45, 238, 18, C.padDark, 210)
          local lh = "LACK GESP.: " .. (G.PROG and G.PROG.getColorUnlockHint(showCol) or "")
          while #lh > 8 and gfx.text_width(lh, 1) > 230 do lh = string.sub(lh, 1, #lh - 2) end
          gfx.text(26, 50, lh, C.padCyan, 1)
        else
          gfx.text(170, 49, "MIT GLEITER", C.padCyan, 1)
        end
      end

      local title3 = krt.name .. " · " .. col.name
      while #title3 > 8 and gfx.text_width(title3, 1) > 236 do title3 = string.sub(title3, 1, #title3 - 2) end
      gfx.text(22, 173, title3, C.white, 1)
      local tag3
      if f == glF then
        tag3 = "Oeffnet sich bei Spruengen!"
      elseif f == fxF then
        tag3 = "Boost-Flammen & Funken"
      else
        tag3 = (not kUnl) and (G.PROG and G.PROG.getKartUnlockHint(showKart) or "Gesperrt")
               or ((not cUnl) and (G.PROG and G.PROG.getColorUnlockHint(showCol) or "Gesperrt") or (krt.tag or ""))
      end
      while #tag3 > 8 and gfx.text_width(tag3, 1) > 236 do tag3 = string.sub(tag3, 1, #tag3 - 2) end
      gfx.text(22, 187, tag3, (f == glF) and C.padCyan or ((f == fxF) and C.pink or ((kUnl and cUnl) and C.amber or C.red)), 1)

      local sLabels = { "Tempo", "Beschl.", "Drift", "Offroad" }
      local sCols   = { C.padCyan, C.green, C.pink, C.amber }
      for i = 1, 4 do
        local ry = 210 + (i - 1) * 21
        gfx.text(22, ry, sLabels[i], C.muted, 1)
        drawStatDots(84, ry + 1, krt.stats[i] or 3, sCols[i])
      end

      gfx.rect_outline(274, 36, 354, 264, C.panel, C.border)
      gfx.text(282, 42, string.format("KART-MODELL (%d/%d):", (function()
        local u = 0; for ki = 1, nK do if (not G.PROG) or G.PROG.isKartUnlocked(ki) then u = u + 1 end end; return u
      end)(), nK), C.amber, 1)
      for k = 1, nK do
        local row = math.floor((k - 1) / 3); local colI = (k - 1) % 3
        local bx = 282 + colI * 114; local by = 55 + row * 28
        local active = (G.selKart == k)
        local foc = (f == k)
        local unl = (not G.PROG) or G.PROG.isKartUnlocked(k)
        drawCursorBox(bx, by, 110, 25, foc, active, unl and C.card or C.padDark, unl and C.border or C.silverDk)
        local nm = G.KARTS[k].name
        local maxW = active and 82 or (unl and 98 or 82)
        while #nm > 4 and gfx.text_width(nm, 1) > maxW do nm = string.sub(nm, 1, #nm - 2) end
        gfx.text(bx + 6, by + 9, nm, focusCol(foc, unl and C.white or C.muted), 1)
        if active then
          gfx.text(bx + 90, by + 9, "OK", foc and C.black or C.green, 1)
        elseif not unl then
          gfx.text(bx + 88, by + 9, "[X]", foc and C.black or C.red, 1)
        end
      end

      local colHdr = "LACK: " .. col.name .. (cUnl and "" or " (GESP.)")
      gfx.text(282, 142, colHdr, cUnl and C.amber or C.red, 1)
      for cI = 1, nC do
        local r = math.floor((cI - 1) / 7); local c = (cI - 1) % 7
        local bx = 282 + c * 48; local by = 154 + r * 20
        local active = (G.selKartCol == cI)
        local foc = (f == cBase + cI)
        local unl = (not G.PROG) or G.PROG.isColorUnlocked(cI)
        local kc2 = G.KART_COLORS[cI]
        drawCursorBox(bx, by, 44, 18, foc, active, C.card, C.border)
        if cI == 14 then
          -- Animierter Regenbogen-Schimmer fuer Sternenstaub
          local rCols = { C.pink, C.gold, C.padCyan, C.green, C.orange, C.blue }
          local sh = math.floor(now * 8)
          for bi = 0, 5 do
            gfx.rect(bx + 3 + bi * 6, by + 3, 6, 12, rCols[((bi + sh) % #rCols) + 1])
          end
        else
          gfx.rect(bx + 3, by + 3, 38, 12, kc2.c565 or C.pink)
        end
        if not unl then
          gfx.rect_alpha(bx + 3, by + 3, 38, 12, C.black, 140)
          gfx.text(bx + 19, by + 5, "L", C.amber, 1)
        elseif active then
          gfx.text(bx + 15, by + 5, "OK", (cI == 8 or cI == 5 or cI == 13 or cI == 10 or cI == 14) and C.black or C.white, 1)
        end
      end

      -- Klar beschriftete BOOST-EFFEKT & GLEITSCHIRM-Auswahl (24 / 25)
      local nFx = (G.EFFECT_SKINS and #G.EFFECT_SKINS) or 5
      local nGl = (G.GLIDER_SKINS and #G.GLIDER_SKINS) or 5
      local uFx, uGl = 0, 0
      for i = 1, nFx do if (not G.PROG) or G.PROG.isEffectUnlocked(i) then uFx = uFx + 1 end end
      for i = 1, nGl do if (not G.PROG) or G.PROG.isGliderUnlocked(i) then uGl = uGl + 1 end end
      gfx.text(282, 199, string.format("BOOST-EFFEKT (%d/%d):", uFx, nFx), C.pink, 1)
      gfx.text(458, 199, string.format("GLEITSCHIRM (%d/%d):", uGl, nGl), C.padCyan, 1)

      drawCursorBox(282, 212, 160, 30, f == fxF, false, C.card, C.pink)
      local fxNm = fxDef.name
      while #fxNm > 5 and gfx.text_width(fxNm, 1) > 128 do fxNm = string.sub(fxNm, 1, #fxNm - 2) end
      local fxCol = focusCol(f == fxF, C.white)
      gfx.text(288, 223, "<", fxCol, 1)
      gfx.text(282 + math.floor((160 - gfx.text_width(fxNm, 1)) / 2), 223, fxNm, fxCol, 1)
      gfx.text(429, 223, ">", fxCol, 1)

      drawCursorBox(458, 212, 162, 30, f == glF, false, C.card, C.padCyan)
      local glNm = glDef.name
      while #glNm > 5 and gfx.text_width(glNm, 1) > 130 do glNm = string.sub(glNm, 1, #glNm - 2) end
      local glCol = focusCol(f == glF, C.white)
      gfx.text(464, 223, "<", glCol, 1)
      gfx.text(458 + math.floor((162 - gfx.text_width(glNm, 1)) / 2), 223, glNm, glCol, 1)
      gfx.text(607, 223, ">", glCol, 1)

      drawCursorBox(282, 252, 110, 40, f == bkF, false, C.card, C.border)
      gfx.text(282 + math.floor((110 - gfx.text_width("< ZURUECK", 1)) / 2), 268, "< ZURUECK", focusCol(f == bkF, C.white), 1)

      drawCursorBox(400, 252, 220, 40, f == nxF, false, C.orange, C.amber)
      local nx = "WEITER ZU STRECKE >"
      gfx.text(400 + math.floor((220 - gfx.text_width(nx, 1)) / 2), 268, nx, focusCol(f == nxF, C.white), 1)

    else
      -- Schritt 4: Strecke (Einzel) oder Grand-Prix-Cup-Auswahl (GP) + Start
      gfx.rect_outline(12, 36, 404, 264, C.panel, C.border)
      if G.gameMode == "gp" then
        drawGpCupSelector(f, false)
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

      -- Rechte Vorschau, Zusammenfassung & Start-CTA
      local drv = G.DRIVERS[G.selDriver] or G.DRIVERS[1]
      local krt = G.KARTS[G.selKart] or G.KARTS[1]
      local resName = MP.RES_NAMES[G.res3dMode] or "640p"
      gfx.rect_outline(424, 36, 204, 264, C.panel, C.border)
      if G.gameMode == "gp" then
        local selIdx = G.clamp(G.selGpCup or 1, 1, #G.GP_CUPS)
        local pvCup = G.getGpCup(selIdx)
        local pvTracks = G.getGpTracks(selIdx)
        local pvTid, rowIdx = getActiveCupPreviewTrack(selIdx, pvTracks, now)
        local pvTm = G.TRACKS[pvTid] or {}
        drawTrackPreviewBox(pvTid, 434, 44, 184, 96, pvCup.isCustom and C.padCyan or C.amber,
          (pvTid >= 5) and "3D" or "2D",
          string.format("%d/%d · %s", rowIdx, #pvTracks, pvTm.short or pvTm.name or ""), nil)
        -- Kompakte Cup-Fortschrittspunkte unter der Vorschau
        local nDots = math.min(10, #pvTracks)
        local dotGap = (nDots > 7) and 9 or 12
        local dx0 = 526 - math.floor(((nDots - 1) * dotGap) * 0.5)
        for di = 1, nDots do
          gfx.circle(dx0 + (di - 1) * dotGap, 146, (di == rowIdx) and 3 or 2, (di == rowIdx) and C.amber or C.border)
        end
        gfx.text(434, 155, pvCup.name .. " (" .. #pvTracks .. " Rd)", C.amber, 1)
        gfx.text(434, 169, drv.name .. " · " .. krt.name, C.white, 1)
        gfx.text(434, 183, G.SPEED_TIERS[G.speedTier].short .. " · " .. G.AI_DIFFS[G.aiDiff].short .. " · " .. resName, C.padCyan, 1)
      else
        local showTr = (f >= 1 and f <= #G.TRACKS) and f or G.clamp(G.trackIdx or 1, 1, #G.TRACKS)
        local pvTm = G.TRACKS[showTr] or {}
        local bt = (G.bestTenths[showTr] and G.bestTenths[showTr][G.speedTier] or 0) / 10.0
        drawTrackPreviewBox(showTr, 434, 44, 184, 96, (showTr >= 5) and C.padCyan or C.amber,
          (showTr >= 5) and "3D" or "2D",
          pvTm.name or ("Strecke " .. showTr), nil)
        gfx.text(434, 148, "Best: " .. G.fmtTime(bt), C.amber, 1)
        gfx.text(434, 163, drv.name .. " · " .. krt.name, C.white, 1)
        gfx.text(434, 178, G.SPEED_TIERS[G.speedTier].short .. " · " .. G.AI_DIFFS[G.aiDiff].short, C.padCyan, 1)
        local prLine = resName
        if G.PROG then
          local mc = G.PROG.trackMissionCount(showTr)
          if showTr >= 5 then
            local tc, tmMax = G.PROG.trackTreatsCount(showTr)
            prLine = string.format("Miss: %d/3 · Leck: %d/%d", mc, tc, tmMax)
          else
            prLine = string.format("Miss: %d/3 · %s", mc, resName)
          end
        end
        gfx.text(434, 192, prLine, C.gold, 1)
      end

      drawCursorBox(434, 206, 184, 32, f == MP.FOCUS_KART, false, C.card, C.border)
      gfx.text(434 + math.floor((184 - gfx.text_width("< KART AENDERN", 1)) / 2), 218, "< KART AENDERN", focusCol(f == MP.FOCUS_KART, C.white), 1)

      drawCursorBox(434, 246, 184, 46, f == MP.FOCUS_START, false, C.orange, C.amber)
      local st = (G.gameMode == "gp") and "CUP STARTEN!" or "STARTEN!"
      gfx.text(434 + math.floor((184 - gfx.text_width(st, 2)) / 2), 262, st, focusCol(f == MP.FOCUS_START, C.white), 2)
    end

    -- Gemeinsame Fusszeile (f = 201 AUFGABEN, f = 202 OPTIONEN per D-Pad erreichbar!)
    if step == 1 and G.PROG then
      gfx.text(14, 316, MP.hasPad and "[D-PAD] Waehlen · [A] OK" or "Antippen · Schritt oben", C.muted, 1)
      local pLbl = string.format("AUFGABEN %d/%d", G.PROG.totalProgressDone(), G.PROG.totalProgressMax())
      local focT = (f == 201)
      gfx.rect_outline(366, 310, 152, 20, focT and C.gold or C.card, focT and C.white or C.amber)
      gfx.text(366 + math.floor((152 - gfx.text_width(pLbl, 1)) / 2), 316, pLbl, focT and C.black or C.amber, 1)
    else
      local hint = MP.hasPad and "[D-PAD] Waehlen · [A] Weiter · [B] Zurueck" or "Antippen zum Waehlen · Oben Schritt antippen"
      gfx.text(14, 316, hint, C.muted, 1)
    end
    local focO = (f == 202)
    gfx.rect_outline(526, 310, 102, 20, focO and C.gold or C.card, focO and C.white or C.padCyan)
    gfx.text(526 + math.floor((102 - gfx.text_width("OPTIONEN", 1)) / 2), 316, "OPTIONEN", focO and C.black or C.padCyan, 1)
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

    -- Zielsucher-Warnung (blinkt schneller, je naeher das Wollknaeuel kommt!)
    if G.homingWarnActive and G.state == "race" then
      local hz = 4.0 + (G.homingWarnUrgency or 0) * 10.0
      if (math.floor(now * hz) % 2) == 0 then
        gfx.rect_outline(248, 256, 144, 18, C.red, C.gold)
        local wt = "! ZIELSUCHER !"
        gfx.text(248 + math.floor((144 - gfx.text_width(wt, 1)) / 2), 261, wt, C.white, 1)
      end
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
    elseif pl.item == "chi_wave" then itemLbl = "CHI-STOSS!"; itemCol = C.gold
    elseif pl.item == "book_turbo" then itemLbl = "BUCH-TURBO!"; itemCol = C.padCyan
    elseif pl.item == "brick_trap" then itemLbl = "BAUSTEINE!"; itemCol = C.red
    elseif pl.item == "soccer_shot" then itemLbl = "FUSSBALL!"; itemCol = C.green
    elseif pl.item == "paci_wave" then itemLbl = "SCHNULLER!"; itemCol = C.purple
    elseif pl.item == "bottle_boost" then itemLbl = "BREI-TURBO!"; itemCol = C.pink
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
    local anim = G.sprCeremonyAnim or {}
    local i18n = G.ceremonyI18n()
    local elapsed = math.max(0, now - (G.ceremonyStartAt or now))

    -- 1) Buehnen-Hintergrund & sanft schwingende Scheinwerfer-Kegel
    if isGp then
      gfx.gradient(14, 24, 58, 34, 62, 122)
      for i = 1, 20 do
        local sx = (i * 97 + 29) % (G.W - 20) + 10
        local sy = (i * 41 + 11) % 92 + 6
        if ((math.floor(now * 4) + i) % 3) ~= 0 then
          gfx.rect(sx, sy, 2, 2, (i % 2 == 0) and C.white or C.gold)
        end
      end
    else
      gfx.gradient(18, 34, 78, 46, 86, 152)
    end

    -- Subtile Buehnen-Spots (ohne treppenfoermige oder olive Balken)
    for _, lx in ipairs({ 140, 320, 500 }) do
      gfx.circle(lx, 48, 5, C.amber)
      gfx.circle(lx, 48, 2, C.white)
    end

    -- Feuerwerk (Grand Prix)
    if isGp then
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
    end

    -- Roter Teppich & Buehnenboden mit Goldkante
    gfx.rect(0, 246, G.W, 86, gfx.rgb(34, 38, 62))
    gfx.rect(0, 246, G.W, 3, C.amber)
    gfx.rect(0, 249, G.W, 36, gfx.rgb(98, 22, 34))
    gfx.rect(0, 285, G.W, 2, C.goldDk)

    -- Wimpel-Girlande
    local bCols = { C.pink, C.amber, C.padCyan, C.green, C.orange }
    for bi = 0, 15 do
      local bx = bi * 40 + 4
      local by = 50 + math.floor(math.sin(now * 3.0 + bi * 0.7) * 2)
      gfx.rect(bx, by, 14, 6, bCols[(bi % #bCols) + 1])
      gfx.rect(bx + 3, by + 6, 8, 4, bCols[(bi % #bCols) + 1])
    end

    local catOnPodium = false
    for rk = 1, 3 do
      if G.isCatDriver(orderList[rk]) then catOnPodium = true end
    end

    -- 2) Grand Prix: 2-Frame-Katzentribuene + dynamische i18n-Schilder exakt auf den Blanko-Tafeln
    if isGp then
      local isStandB = (math.floor(now * (catOnPodium and 3.6 or 5.2)) % 2) == 1
      local stSpr = isStandB and (anim.standB or anim.standA) or anim.standA
      local stSc = 1.12
      local stBob = math.floor(math.sin(now * (catOnPodium and 7.2 or 12.0)) * (catOnPodium and 1.5 or 2.2))
      local standBotY = 186 + stBob
      if stSpr then
        -- Kein horizontales Kippen (stLean = 0), damit Text & gemalte Schilder 1:1 synchron sitzen!
        gfx.sprite_3d(stSpr, 320, standBotY, stSc, 0, G.H, false)
      end

      -- Lokalisierte 1- oder 2-zeilige Texte exakt pixelgenau auf Frame A und Frame B der Blanko-Schilder setzen
      local signTxts = G.ceremonySigns
      if (not signTxts) or #signTxts < 4 then
        signTxts = G.pickCeremonySigns(orderList)
      end
      local anchors
      if catOnPodium then
        if isStandB then
          anchors = {
            { dx = -155, dy = -80, bw = 40, bg = C.pink,    fg = C.white, sh = C.black },
            { dx = -40,  dy = -83, bw = 40, bg = C.amber,   fg = C.black },
            { dx = 50,   dy = -84, bw = 40, bg = C.padCyan, fg = C.black },
            { dx = 152,  dy = -80, bw = 40, bg = C.green,   fg = C.black },
          }
        else
          anchors = {
            { dx = -152, dy = -68, bw = 40, bg = C.pink,    fg = C.white, sh = C.black },
            { dx = -39,  dy = -70, bw = 40, bg = C.amber,   fg = C.black },
            { dx = 52,   dy = -70, bw = 40, bg = C.padCyan, fg = C.black },
            { dx = 151,  dy = -68, bw = 40, bg = C.green,   fg = C.black },
          }
        end
      else
        if isStandB then
          anchors = {
            { dx = -154, dy = -71, bw = 30, bg = C.white, fg = C.red   },
            { dx = -76,  dy = -86, bw = 33, bg = C.amber, fg = C.black },
            { dx = 76,   dy = -85, bw = 34, bg = C.amber, fg = C.black },
            { dx = 152,  dy = -71, bw = 28, bg = C.white, fg = C.red   },
          }
        else
          anchors = {
            { dx = -154, dy = -68, bw = 30, bg = C.white, fg = C.red   },
            { dx = -76,  dy = -82, bw = 34, bg = C.amber, fg = C.black },
            { dx = 76,   dy = -82, bw = 33, bg = C.amber, fg = C.black },
            { dx = 152,  dy = -68, bw = 28, bg = C.white, fg = C.red   },
          }
        end
      end
      local woodRimIn = gfx.rgb(168, 112, 60)
      for si = 1, 4 do
        local a = anchors[si]
        local rawTxt = signTxts[si] or ""
        local lines = {}
        for part in string.gmatch(rawTxt .. "\n", "([^\n]*)\n") do
          if part ~= "" then lines[#lines + 1] = part end
        end
        if #lines == 0 then lines[1] = "" end
        local maxW = 0
        for _, ln in ipairs(lines) do
          local lw = gfx.text_width(ln, 1)
          if lw > maxW then maxW = lw end
        end
        local nLines = #lines
        local needsBoard = (nLines > 1) or (maxW > (a.bw - 4))
        local halfNeed = needsBoard and (math.floor((math.max(a.bw + 4, maxW + 10)) * 0.5) + 4) or (math.floor(maxW * 0.5) + 6)
        local cx = clamp(320 + a.dx, halfNeed, G.W - halfNeed)
        local cy = standBotY + a.dy
        if needsBoard then
          -- Deckendes 1- oder 2-zeiliges Holzschild exakt ueber dem Stock-Anker (kein Doppelrahmen!)
          local sw = math.max(a.bw + 4, maxW + 10)
          local sh = (nLines > 1) and 24 or 18
          local bx = cx - math.floor(sw * 0.5)
          local by = cy - math.floor(sh * 0.5)
          gfx.rect_outline(bx - 1, by - 1, sw + 2, sh + 2, C.bronzeDk, C.bronzeDk)
          gfx.rect_outline(bx, by, sw, sh, woodRimIn, C.bronzeDk)
          gfx.rect(bx + 1, by + 1, sw - 2, sh - 2, a.bg)
        end
        local totalH = nLines * 10 - 2
        local y0 = cy - math.floor(totalH * 0.5)
        for li, ln in ipairs(lines) do
          local lw = gfx.text_width(ln, 1)
          local tx = cx - math.floor(lw * 0.5)
          local ty = y0 + (li - 1) * 10
          if a.sh then gfx.text(tx + 1, ty + 1, ln, a.sh, 1) end
          gfx.text(tx, ty, ln, a.fg, 1)
        end
      end
    end

    -- 3) Konfetti-Regen (sanft hinter den vorderen Figuren)
    for _, cf in ipairs(G.confetti) do
      gfx.rect(math.floor(cf.x), math.floor(cf.y), cf.sz, cf.sz, cf.col)
    end

    -- 4) Alle 6 uebrigen Charaktere (vollstaendiges 9er-Roster!) symmetrisch um das Podium:
    -- 2-Frame Klatschen oder (Entenkueken) wuetendes Stampfen unter eigener 3D-Gewitterwolke + Regen!
    local onPod = {}
    for rk = 1, 3 do
      if orderList[rk] then onPod[orderList[rk]] = true end
    end
    local crowdList = {}
    local seenCrowd = {}
    for rk = 4, #orderList do
      local d = orderList[rk]
      if d and G.DRIVERS[d] and not onPod[d] and not seenCrowd[d] then
        seenCrowd[d] = true
        crowdList[#crowdList + 1] = { drv = d, rk = rk }
      end
    end
    for d = 1, #G.DRIVERS do
      if not onPod[d] and not seenCrowd[d] then
        seenCrowd[d] = true
        crowdList[#crowdList + 1] = { drv = d, rk = nil }
      end
    end
    local crowdSlots = {
      { x = 32,  y = 278, sc = 0.66 }, -- 1: links aussen
      { x = 132, y = 278, sc = 0.66 }, -- 2: links innen
      { x = 508, y = 278, sc = 0.66 }, -- 3: rechts innen
      { x = 608, y = 278, sc = 0.66 }, -- 4: rechts aussen
      { x = 58,  y = 252, sc = 0.58 }, -- 5: links hinten aussen
      { x = 108, y = 252, sc = 0.58 }, -- 6: links hinten innen
      { x = 532, y = 252, sc = 0.58 }, -- 7: rechts hinten innen
      { x = 582, y = 252, sc = 0.58 }, -- 8: rechts hinten aussen
    }
    local shortMap = {
      lola = "Lola", snuggles = "Snugg.", fox = "Fuchs", duck = "Ente",
      orange = "Orange", baby = "Baby", dobby = "Dobby",
      peng_m = "Hr.Ping", peng_f = "Fr.Ping",
      girl = "Girl", boy = "Boy",
    }
    local drawOrder = { 5, 6, 7, 8, 1, 2, 3, 4 }
    for _, si in ipairs(drawOrder) do
      local entry = crowdList[si]
      local cp = crowdSlots[si]
      if entry and cp then
        local drv = entry.drv
        local dDef = G.DRIVERS[drv]
        local phase = entry.rk or (si + 6)
        local isDuck = (dDef.id == "duck")
        if isDuck then
          local isB = (math.floor(now * 5.2) % 2) == 1
          local stomp = isB and 0 or -3
          local shake = math.sin(now * 24.0) * 1.4
          local sp = G.getCeremonyDriverFrame(drv, isB)
          if sp then
            gfx.sprite_3d(sp, math.floor(cp.x + shake), math.floor(cp.y + stomp), cp.sc, isB and 1.8 or -1.8, G.H, false)
          end
          -- 3D-Gewitterwolke deutlich ueber dem Kopf + echter animierter Regen + Mini-Blitz!
          local clY = cp.y - math.floor(cp.sc * 102)
          local clBob = math.floor(math.sin(now * 3.0) * 2.0)
          -- Animierte blaue Regentropfen von der Wolke aufs Entenkueken
          local rainCol = gfx.rgb(96, 188, 255)
          for ri = 0, 7 do
            local rx0 = cp.x - 20 + ri * 6
            local fallP = (now * 2.9 + ri * 0.23) % 1.0
            local ry = clY + 4 + math.floor(fallP * (cp.y - clY - 10))
            local rx = rx0 - math.floor(fallP * 4)
            gfx.line(rx, ry, rx - 1, ry + 7, rainCol)
          end
          -- Kurzer Blitz-Effekt alle ~2 Sekunden
          local boltP = now % 2.1
          if boltP > 1.86 and boltP < 1.98 then
            gfx.line(cp.x - 4, clY + 2, cp.x + 3, clY + 12, C.gold)
            gfx.line(cp.x + 3, clY + 12, cp.x - 2, clY + 13, C.gold)
            gfx.line(cp.x - 2, clY + 13, cp.x + 5, clY + 24, C.white)
          end
          if anim.stormCloud then
            gfx.sprite_3d(anim.stormCloud, cp.x, clY + clBob, 0.72, math.sin(now * 2.4) * 2.0, G.H, false)
          else
            drawStormCloud(cp.x, clY + clBob - 10, now)
          end
        else
          local isB = (math.floor(now * 4.4 + phase * 0.37) % 2) == 1
          local hop = isB and -3 or 0
          local sp = G.getCeremonyDriverFrame(drv, isB)
          if sp then
            gfx.sprite_3d(sp, cp.x, math.floor(cp.y + hop), cp.sc, math.sin(now * 5.0 + phase) * 2.0, G.H, false)
          end
          if isB then
            local dx = math.floor(cp.sc * 22)
            local dy = math.floor(cp.sc * 54)
            gfx.line(cp.x - dx, cp.y - dy, cp.x - dx - 4, cp.y - dy - 4, C.gold)
            gfx.line(cp.x + dx, cp.y - dy, cp.x + dx + 4, cp.y - dy - 4, C.gold)
          end
        end
        local shortN = shortMap[dDef.id] or string.sub(dDef.name, 1, 7)
        local lbl = entry.rk and (entry.rk .. "." .. shortN) or shortN
        local lw = gfx.text_width(lbl, 1)
        local lx = clamp(cp.x - math.floor(lw * 0.5), 4, G.W - lw - 4)
        gfx.text(lx, cp.y + 2, lbl, entry.rk and C.white or C.muted, 1)
      end
    end

    -- 5) 3D-Siegertreppe + 1.5s Pop-In-Choreografie (Platz 3 -> 2 -> 1 + Pokal!)
    local stageY = 286
    if anim.stage then
      gfx.sprite_3d(anim.stage, 320, stageY, 1.04, 0, G.H, false)
    end
    local pod = {
      { rk = 3, cx = 410, topY = 221, x = 372, w = 78, y = 220, h = 58, fill = C.bronzeDk, rim = C.bronze, lbl = "3", kSc = 0.78, showAt = 0.25 },
      { rk = 2, cx = 228, topY = 208, x = 190, w = 78, y = 208, h = 70, fill = C.silverDk, rim = C.silver, lbl = "2", kSc = 0.80, showAt = 0.60 },
      { rk = 1, cx = 320, topY = 186, x = 280, w = 80, y = 186, h = 92, fill = C.goldDk,   rim = C.gold,   lbl = "1", kSc = 0.90, showAt = 1.00 },
    }
    for _, p in ipairs(pod) do
      local drv = orderList[p.rk]
      local reveal = clamp((elapsed - p.showAt) / 0.30, 0, 1)
      local popOff = (reveal < 1) and math.floor((1 - reveal) * (1 - reveal) * 26) or 0
      local kx = p.cx
      local isDuck = drv and G.DRIVERS[drv] and (G.DRIVERS[drv].id == "duck")
      local sp, flip, bounce, lean = nil, false, 0, 0
      if drv and reveal > 0 then
        if isDuck and p.rk == 1 then
          local isB = (math.floor(now * 5.0) % 2) == 1
          sp = G.getCeremonyDriverFrame(drv, isB)
          bounce = isB and -9 or -2
          lean = isB and 3.5 or -3.5
        elseif isDuck and (p.rk == 2 or p.rk == 3) then
          local isB = (math.floor(now * 2.4) % 2) == 1
          sp = G.getCeremonyDriverFrame(drv, isB)
          flip = (p.rk == 3) -- Platz 2 blickt rechts (-> 1.), Platz 3 gespiegelt links (<- 1.)!
          bounce = isB and -1 or 0
          lean = (p.rk == 2) and 1.5 or -1.5
        else
          local isB = (math.floor(now * ((p.rk == 1) and 4.6 or 3.8) + p.rk) % 2) == 1
          sp = G.getCeremonyDriverFrame(drv, isB)
          bounce = isB and ((p.rk == 1) and -7 or -3) or 0
          lean = math.sin(now * 4.0 + p.rk) * ((p.rk == 1) and 2.5 or 1.5)
        end
      end

      if not anim.stage then
        gfx.rect_outline(p.x, p.y, p.w, p.h, p.fill, p.rim)
      end

      if isGp and p.rk == 1 and G.sprTrophy and reveal > 0.1 then
        kx = p.cx - 18
        local glow = 13 + math.floor(math.sin(now * 6.5) * 3)
        gfx.circle(p.cx + 26, p.topY - 22 + popOff, glow, C.amber)
        gfx.sprite_3d(G.sprTrophy, p.cx + 26, p.topY + 2 + popOff, 0.54, math.sin(now * 4.0) * 2.5, G.H, false)
      end

      if sp then
        gfx.sprite_3d(sp, kx, math.floor(p.topY + bounce + popOff), p.kSc, lean, G.H, flip)
      end
      if reveal > 0.8 and isDuck and p.rk == 1 and (math.floor(now * 6) % 2 == 0) then
        gfx.circle(kx - 22, p.topY - 62, 2, C.gold)
        gfx.circle(kx + 22, p.topY - 66, 2, C.white)
      elseif reveal > 0.8 and isDuck and (p.rk == 2 or p.rk == 3) then
        local eTxt = i18n.duckEnvy or "hmm..."
        local ex = kx + ((p.rk == 2) and 10 or -38)
        local ey = p.topY - 74
        gfx.text(ex + 1, ey + 1, eTxt, C.black, 1)
        gfx.text(ex, ey, eTxt, C.white, 1)
      end

      -- Rank-Zahl, Medaille, Name & Punkte/Zeit mit 1px Schatten fuer knackigen Kontrast auf Gold/Silber
      gfx.text(p.x + 8, p.y + 11, p.lbl, C.black, 2)
      gfx.text(p.x + 7, p.y + 10, p.lbl, C.white, 2)
      drawMedal(p.x + p.w - 13, p.y + 18, p.rk, now)
      if drv and G.DRIVERS[drv] then
        local nm = shortMap[G.DRIVERS[drv].id] or G.DRIVERS[drv].name
        if #nm > 10 then nm = string.sub(nm, 1, 9) .. "." end
        local nx = p.x + math.floor((p.w - gfx.text_width(nm, 1)) / 2)
        local ny = p.y + p.h - 24
        gfx.text(nx + 1, ny + 1, nm, C.black, 1)
        gfx.text(nx, ny, nm, (drv == G.selDriver) and C.amber or C.white, 1)
        if isGp then
          local pt = string.format("%d Pkt", G.gpTotals[drv] or 0)
          local px = p.x + math.floor((p.w - gfx.text_width(pt, 1)) / 2)
          gfx.text(px + 1, ny + 12, pt, C.black, 1)
          gfx.text(px, ny + 11, pt, C.white, 1)
        else
          local ft = 0
          for _, rc in ipairs(G.racers) do
            if rc.drv == drv then ft = rc.finishTime or 0; break end
          end
          local tm = (ft > 0) and G.fmtTime(ft) or "--:--.-"
          local tx = p.x + math.floor((p.w - gfx.text_width(tm, 1)) / 2)
          gfx.text(tx + 1, ny + 12, tm, C.black, 1)
          gfx.text(tx, ny + 11, tm, C.padCyan, 1)
        end
      end
    end

    return catOnPodium
  end

  function UI.enterRaceFinish(sortedList)
    G.raceOrder = {}
    local list = sortedList or G.computeSortedRaceRanks()
    for rk, r in ipairs(list) do G.raceOrder[rk] = r.drv end
    -- On-Demand: Strecken-Sprites freigeben und exakt die benoetigten 2-Frame-Posen laden!
    G.loadCeremonySpritesForOrder(G.raceOrder, false)
    G.spawnConfetti()
    G.state = "finish"
    MP.endFocus = 1
    MP.resetMenuNav(0.15)
    local pl = MP.localPlayer()
    local plRank = (pl and pl.rank) or 1
    if G.playBgmTheme then G.playBgmTheme("podium", true) end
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
    if G.PROG and (#G.PROG.lastUnlocks > 0 or #G.PROG.lastMissions > 0) then
      local bTxt = (#G.PROG.lastUnlocks > 0)
        and ("NEU: " .. G.PROG.lastUnlocks[1])
        or string.format("+%d Mission%s erledigt!", #G.PROG.lastMissions, (#G.PROG.lastMissions > 1) and "en" or "")
      local bw = math.min(460, gfx.text_width(bTxt, 1) + 20)
      local bx = 320 - math.floor(bw * 0.5)
      gfx.rect_outline(bx, 48, bw, 17, C.padDark, (#G.PROG.lastUnlocks > 0) and C.gold or C.green)
      gfx.text(320 - math.floor(gfx.text_width(bTxt, 1) * 0.5), 53, bTxt, (#G.PROG.lastUnlocks > 0) and C.gold or C.green, 1)
    end

    drawCursorBox(164, 294, 148, 32, MP.endFocus == 1, false, C.orange, C.amber)
    gfx.text(164 + math.floor((148 - gfx.text_width("NOCHMAL", 1)) / 2), 306, "NOCHMAL", focusCol(MP.endFocus == 1, C.white), 1)
    drawCursorBox(328, 294, 148, 32, MP.endFocus == 2, false, C.card, C.border)
    gfx.text(328 + math.floor((148 - gfx.text_width("MENUE", 1)) / 2), 306, "MENUE", focusCol(MP.endFocus == 2, C.white), 1)
  end

  function UI.enterPodium(isDevPreview)
    G.devPreview = (isDevPreview == true)
    G.sortGpStandingsOrder()
    -- On-Demand: Strecken-Sprites freigeben und exakt die benoetigten 2-Frame-Posen + Tribuene laden!
    local catOnPodium = G.loadCeremonySpritesForOrder(G.gpOrder, true)
    G.pickCeremonySigns(G.gpOrder)
    local plRank, plPts = 6, 0
    for rk, drv in ipairs(G.gpOrder) do
      if drv == G.selDriver then plRank = rk; plPts = G.gpTotals[drv] or 0; break end
    end
    if not G.devPreview then
      G.saveGpRecord(G.gpCupIdx or G.selGpCup, G.speedTier, plPts, plRank)
      if G.PROG and G.PROG.onGpPodium then
        G.PROG.onGpPodium(G.gpOrder, G.devPreview)
      end
    end
    G.state = "podium"
    MP.endFocus = 1
    MP.resetMenuNav(0.15)
    G.spawnConfetti()
    G.spawnFireworks()
    sfx.stop()
    if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
    if G.playBgmTheme then G.playBgmTheme("podium", true) end
    sfx.play(catOnPodium and "cheer" or "boo")
    game.set_hud(string.format("%s Siegerehrung · %d. Platz!", G.gpCupName or "Grand Prix", plRank))
  end

  function UI.drawGpStandings()
    gfx.gradient(14, 24, 46, 26, 44, 82)
    for _, cf in ipairs(G.confetti) do gfx.rect(math.floor(cf.x), math.floor(cf.y), cf.sz, cf.sz, cf.col) end
    gfx.rect_outline(76, 16, 488, 298, C.panel, C.amber)

    local nTr = G.getActiveGpCount()
    local ttl = string.format("RENNEN %d/%d: %s", G.gpRaceIdx, nTr, string.upper(G.TRACKS[G.trackIdx].name))
    gfx.text(320 - math.floor(gfx.text_width(ttl, 2) / 2), 26, ttl, C.amber, 2)
    local sub = string.upper(G.gpCupName or "GRAND PRIX") .. " · AKTUELLER PUNKTESTAND"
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

    local cupLbl = string.upper(G.gpCupName or "GRAND PRIX")
    local banner = (plRank == 1) and ("GOLD! " .. cupLbl .. " SIEGER!") or
                   ((plRank == 2) and ("SILBER! " .. cupLbl .. " 2. PLATZ!") or
                   ((plRank == 3) and ("BRONZE! " .. cupLbl .. " 3. PLATZ!") or string.format("%d. PLATZ · %s!", plRank, cupLbl)))
    if gfx.text_width(banner, 2) > 516 then
      banner = (plRank == 1) and "GOLD-POKAL! CUP-SIEGER!" or
               ((plRank == 2) and "SILBER-POKAL! 2. PLATZ!" or
               ((plRank == 3) and "BRONZE-POKAL! 3. PLATZ!" or string.format("%d. PLATZ IM CUP!", plRank)))
    end
    local bCol = (plRank == 1) and C.gold or ((plRank == 2) and C.silver or ((plRank == 3) and C.bronze or C.padCyan))
    gfx.rect_outline(52, 6, 536, 40, C.padDark, bCol)
    gfx.text(320 - math.floor(gfx.text_width(banner, 2) / 2), 11, banner, bCol, 2)
    local i18n = G.ceremonyI18n()
    local sub = string.format("Du: %d/%d Pkt (%s) · %s", plPts, G.getActiveGpCount() * G.GP_POINTS[1], G.SPEED_TIERS[G.speedTier].short,
      catOnPodium and i18n.cheerSub or i18n.booSub)
    gfx.text(320 - math.floor(gfx.text_width(sub, 1) / 2), 32, sub, catOnPodium and C.green or C.amber, 1)
    if G.PROG and (#G.PROG.lastUnlocks > 0 or #G.PROG.lastMissions > 0) then
      local bTxt = (#G.PROG.lastUnlocks > 0)
        and ("NEU: " .. G.PROG.lastUnlocks[1])
        or string.format("+%d Erfolg%s!", #G.PROG.lastMissions, (#G.PROG.lastMissions > 1) and "e" or "")
      local bw = math.min(460, gfx.text_width(bTxt, 1) + 20)
      local bx = 320 - math.floor(bw * 0.5)
      gfx.rect_outline(bx, 48, bw, 17, C.padDark, (#G.PROG.lastUnlocks > 0) and C.gold or C.green)
      gfx.text(320 - math.floor(gfx.text_width(bTxt, 1) * 0.5), 53, bTxt, (#G.PROG.lastUnlocks > 0) and C.gold or C.green, 1)
    end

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
      local drvNm = G.DRIVERS[G.selDriver] and G.DRIVERS[G.selDriver].name or ""
      local krtNm = G.KARTS[G.selKart] and G.KARTS[G.selKart].name or ""
      local colNm = G.KART_COLORS[G.selKartCol] and G.KART_COLORS[G.selKartCol].name or ""
      if not isHost then
        local hTid = G.clamp(G.trackIdx or 1, 1, #G.TRACKS)
        local hLabel = G.TRACKS[hTid] and G.TRACKS[hTid].short or ""
        if G.gameMode == "gp" then
          local cTr = G.getGpTracks(G.selGpCup)
          hTid = cTr[1] or hTid
          hLabel = G.getGpCup(G.selGpCup).short or G.getGpCup(G.selGpCup).name
        end
        drawTrackPreviewBox(hTid, 348, 49, 120, 63, C.padCyan, (hTid >= 5) and "3D" or "2D", hLabel, nil)
        gfx.text(474, 48, "HOST: " .. (G.gameMode == "gp" and "GP" or "1x"), C.padCyan, 1)
        gfx.text(474, 62, (G.SPEED_TIERS[G.speedTier].short or "") .. " · " .. (G.AI_DIFFS[G.aiDiff].short or ""), C.muted, 1)
        gfx.text(474, 76, "WARTE...", C.green, 1)
        G.drawModularKart2D(1, G.selDriver, 566, 114 + bob, 0.56, 0, G.H, "front", false, 0)
      else
        G.drawModularKart2D(1, G.selDriver, 481, 112 + bob, 0.72, 0, G.H, "front", false, 0)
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
      local optVal = MP.RES_NAMES[rm] .. ((not G.pipeAvail) and (" · " .. (G.sharpFilter and "Scharf" or "Weich")) or "") .. (G.imuOn and " · IMU" or "")

      local items = {
        { lbl = "MODUS",      val = isGp and ("< GP: " .. G.getGpCup(G.selGpCup).name .. " >") or "< EINZELRENNEN >", col = isGp and C.amber or C.padCyan },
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
      -- Schritt 4: Strecke (Einzel) oder Grand-Prix-Cup-Auswahl (GP) + Start (Host)
      gfx.rect_outline(12, 34, 404, 266, C.panel, C.border)
      if G.gameMode == "gp" then
        drawGpCupSelector(f, true)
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
      gfx.text(434, 40, string.format("WLAN LOBBY: %d/6", MP.humanCount()), C.amber, 1)
      if G.gameMode == "gp" then
        local selIdx = G.clamp(G.selGpCup or 1, 1, #G.GP_CUPS)
        local pvTracks = G.getGpTracks(selIdx)
        local pvTid, rowIdx = getActiveCupPreviewTrack(selIdx, pvTracks, now)
        local pvTm = G.TRACKS[pvTid] or {}
        drawTrackPreviewBox(pvTid, 434, 52, 184, 96, C.amber,
          (pvTid >= 5) and "3D" or "2D",
          string.format("%d/%d · %s", rowIdx, #pvTracks, pvTm.short or pvTm.name or ""), nil)
      else
        local showTr = (f >= 1 and f <= #G.TRACKS) and f or G.clamp(G.trackIdx or 1, 1, #G.TRACKS)
        local pvTm = G.TRACKS[showTr] or {}
        drawTrackPreviewBox(showTr, 434, 52, 184, 96, (showTr >= 5) and C.padCyan or C.amber,
          (showTr >= 5) and "3D" or "2D",
          pvTm.name or ("Strecke " .. showTr), nil)
      end
      gfx.text(434, 153, G.DRIVERS[G.selDriver].name .. " · " .. G.KARTS[G.selKart].name, C.white, 1)
      gfx.text(434, 167, G.SPEED_TIERS[G.speedTier].short .. " · KI " .. G.AI_DIFFS[G.aiDiff].short .. " · " .. (MP.RES_NAMES[G.res3dMode] or "640p"), C.padCyan, 1)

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

  local function drawCategorizedOverlay(title, subtitle, rimCol, items)
    gfx.rect_alpha(0, 0, G.W, G.H, C.black, 182)
    local px, py, pw, ph = 140, 24, 360, 284
    gfx.rect_outline(px, py, pw, ph, C.panel, rimCol)
    gfx.text(px + math.floor((pw - gfx.text_width(title, 2)) / 2), py + 10, title, C.amber, 2)
    if subtitle and subtitle ~= "" then
      gfx.text(px + math.floor((pw - gfx.text_width(subtitle, 1)) / 2), py + 31, subtitle, C.muted, 1)
    end

    MP.pauseFocus = clamp(MP.pauseFocus, 1, #items)
    local bx, bw, bh, by0, step = MP.overlayLayout(#items)
    for i = 1, #items do
      local it = items[i]
      local by = by0 + (i - 1) * step
      local sel = (i == MP.pauseFocus)
      local k = it.kind or "sub"
      local baseF, baseR = C.black, C.border
      if k == "primary" then baseF, baseR = C.greenDk, C.green
      elseif k == "sub" then baseF, baseR = C.card, C.padCyan
      elseif k == "warn" then baseF, baseR = C.black, C.amber
      elseif k == "danger" then baseF, baseR = gfx.rgb(88, 22, 28), C.red
      elseif k == "info" then baseF, baseR = C.card, C.border
      elseif k == "back" then baseF, baseR = C.card, C.border
      end
      drawCursorBox(bx, by, bw, bh, sel, false, baseF, baseR)
      local lbl = (sel and k == "cycle") and ("< " .. it.label .. " >") or it.label
      gfx.text(bx + math.floor((bw - gfx.text_width(lbl, 1)) / 2), by + math.floor((bh - 8) / 2), lbl, focusCol(sel, C.white), 1)
    end
    local hint = MP.hasPad and "[D-PAD] Waehlen/Aendern · [A] OK · [B] Zurueck" or "Antippen · Aussen tippen = Zurueck"
    gfx.text(px + math.floor((pw - gfx.text_width(hint, 1)) / 2), py + ph - 14, hint, C.muted, 1)
  end

  function UI.drawPauseOverlay()
    local title, sub = MP.getOverlayHeader(true)
    drawCategorizedOverlay(title, sub, C.amber, MP.getPauseItems())
  end

  function UI.drawMenuSystemOverlay()
    local title, sub = MP.getOverlayHeader(false)
    drawCategorizedOverlay(title, sub, C.padCyan, MP.getMenuOptionsItems())
  end

  function UI.drawCustomCupEditor()
    gfx.rect_alpha(0, 0, G.W, G.H, C.black, 195)
    local px, py, pw, ph = 18, 12, 604, 308
    gfx.rect_outline(px, py, pw, ph, C.panel, C.padCyan)
    local ttl = "EIGENEN GRAND PRIX BAUEN"
    gfx.text(320 - math.floor(gfx.text_width(ttl, 2) / 2), py + 7, ttl, C.amber, 2)
    local cnt = #MP.customDraft
    local sub = string.format("Ausgewaehlt: %d / 10 Strecken (mind. 2) · Reihenfolge = Startfolge", cnt)
    gfx.text(320 - math.floor(gfx.text_width(sub, 1) / 2), py + 27, sub, (cnt >= 2) and C.green or C.muted, 1)

    local nTr = #G.TRACKS
    local f = MP.customFocus or 1
    for tr = 1, nTr do
      local row = math.floor((tr - 1) / 2)
      local col = (tr - 1) % 2
      local bx = 28 + col * 192
      local by = 52 + row * 38
      local ord = MP.customDraftIndex(tr)
      local sel = (ord ~= nil)
      local foc = (f == tr)
      local is3d = (tr >= 5)
      drawCursorBox(bx, by, 184, 34, foc, sel, C.card, is3d and C.blue or C.border)
      local badge = sel and string.format("[%d.]", ord) or "[ ]"
      gfx.text(bx + 6, by + 13, badge, focusCol(foc, sel and C.amber or C.muted), 1)
      local nm = G.TRACKS[tr].short or G.TRACKS[tr].name
      if #nm > 15 then nm = string.sub(nm, 1, 14) .. "." end
      gfx.text(bx + 34, by + 13, nm, focusCol(foc, C.white), 1)
      gfx.text(bx + 162, by + 13, is3d and "3D" or "2D", focusCol(foc, is3d and C.padCyan or C.muted), 1)
    end

    -- Rechte Live-Vorschau im Custom-Cup-Editor
    local showTr = (f >= 1 and f <= nTr) and f or G.clamp(MP.customLastTrack or 1, 1, nTr)
    local pvTm = G.TRACKS[showTr] or {}
    local pvOrd = MP.customDraftIndex(showTr)
    gfx.rect_outline(416, 52, 196, 190, C.card, pvOrd and C.green or C.border)
    drawTrackPreviewBox(showTr, 422, 58, 184, 96, (showTr >= 5) and C.padCyan or C.amber,
      (showTr >= 5) and "3D" or "2D",
      pvTm.short or ("T" .. showTr), nil)
    local pvName = pvTm.name or ("Strecke " .. showTr)
    if #pvName > 28 then pvName = string.sub(pvName, 1, 27) .. "." end
    gfx.text(424, 160, pvName, C.amber, 1)
    gfx.text(424, 176, pvOrd and string.format("IM CUP: RENNEN #%d", pvOrd) or "ANTIPPEN ZUM WAEHLEN", pvOrd and C.green or C.muted, 1)
    local ordStr = "Folge: -"
    if #MP.customDraft > 0 then
      local parts = {}
      for i = 1, #MP.customDraft do parts[i] = tostring(MP.customDraft[i]) end
      ordStr = "Folge: " .. table.concat(parts, ">")
    end
    gfx.text(424, 196, ordStr, C.padCyan, 1)
    gfx.text(424, 214, (showTr >= 5) and "3D-Welt · mit Sprung/Intro" or "Retro-2D · Klassiker", C.muted, 1)

    if game.time() < (MP.customWarnUntil or 0) then
      local wTxt = "Bitte mindestens 2 Strecken waehlen!"
      gfx.text(320 - math.floor(gfx.text_width(wTxt, 1) / 2), 247, wTxt, C.red, 1)
    else
      local hint = MP.hasPad and "[D-PAD] Waehlen · [A] An/Aus · [B] Abbrechen" or "Strecken antippen · Reihenfolge wird gespeichert"
      gfx.text(320 - math.floor(gfx.text_width(hint, 1) / 2), 247, hint, C.muted, 1)
    end

    local bClearF = (f == nTr + 1)
    local bCancelF = (f == nTr + 2)
    local bSaveF = (f == nTr + 3)

    drawCursorBox(28, 260, 120, 38, bClearF, false, C.card, C.red)
    gfx.text(28 + math.floor((120 - gfx.text_width("LEEREN", 1)) / 2), 275, "LEEREN", focusCol(bClearF, C.white), 1)

    drawCursorBox(158, 260, 146, 38, bCancelF, false, C.card, C.border)
    gfx.text(158 + math.floor((146 - gfx.text_width("ABBRECHEN", 1)) / 2), 275, "ABBRECHEN", focusCol(bCancelF, C.white), 1)

    local sFill = (cnt >= 2) and C.greenDk or C.card
    local sRim  = (cnt >= 2) and C.green or C.border
    local sLbl  = string.format("SPEICHERN (%d)", cnt)
    drawCursorBox(314, 260, 298, 38, bSaveF, false, sFill, sRim)
    gfx.text(314 + math.floor((298 - gfx.text_width(sLbl, 1)) / 2), 275, sLbl, focusCol(bSaveF, (cnt >= 2) and C.white or C.muted), 1)
  end

  function UI.drawIntroOverlay(now)
    local tm = G.TRACKS[G.trackIdx] or {}
    local title = string.upper(tm.name or ("STRECKE " .. tostring(G.trackIdx)))
    local tier = G.SPEED_TIERS[G.speedTier] or G.SPEED_TIERS[1]
    local modeTxt
    if G.gpActive then
      modeTxt = string.format("GRAND PRIX %d/%d · %s · %d RUNDEN", G.gpRaceIdx, G.getActiveGpCount(), tier.short or "", G.TOTAL_LAPS)
    else
      modeTxt = string.format("EINZELRENNEN · %s · %d RUNDEN", tier.short or "", G.TOTAL_LAPS)
    end

    -- Obere Kino-Leiste mit Streckenname
    gfx.rect_alpha(0, 0, G.W, 34, C.padDark, 180)
    gfx.rect(0, 34, G.W, 2, (G.trackIdx >= 5) and C.padCyan or C.amber)
    local tsc = (gfx.text_width(title, 2) > 580) and 1 or 2
    local tw = gfx.text_width(title, tsc)
    local ty = (tsc == 2) and 10 or 13
    gfx.text(math.floor((G.W - tw) * 0.5) + 1, ty + 1, title, C.black, tsc)
    gfx.text(math.floor((G.W - tw) * 0.5), ty, title, C.amber, tsc)

    -- Untere Kino-Leiste mit Modus & blinkendem Skip-Hinweis
    gfx.rect_alpha(0, 302, G.W, 30, C.padDark, 180)
    gfx.rect(0, 301, G.W, 1, C.border)
    gfx.text(14, 313, modeTxt, C.padCyan, 1)

    local blink = (math.floor(now * 4.0) % 2 == 0)
    local skipTxt = MP.hasPad and "[A] UEBERSPRINGEN >>" or "TIPPEN / [A] UEBERSPRINGEN >>"
    local sw = gfx.text_width(skipTxt, 1)
    gfx.text(G.W - sw - 14, 313, skipTxt, blink and C.amber or C.white, 1)
  end

  function UI.drawProgressModal()
    if not G.PROG then return end
    local PROG = G.PROG
    local tab = MP.progTab or 1
    gfx.rect_alpha(0, 0, G.W, G.H, C.black, 195)
    gfx.rect_outline(20, 14, 600, 304, C.panel, C.amber)

    gfx.text(32, 20, "AUFGABEN & BELOHNUNGEN", C.amber, 2)
    local sumTxt = string.format("%d/%d · %d/21 Leckerlis",
      PROG.totalProgressDone(), PROG.totalProgressMax(), PROG.totalTreatsCollected())
    gfx.text(608 - gfx.text_width(sumTxt, 1), 25, sumTxt, C.gold, 1)

    local tabs = {
      { x = 32,  lbl = string.format("STRECKEN (%d/33)", PROG.totalMissionsDone()) },
      { x = 229, lbl = string.format("KARRIERE (%d/12)", PROG.totalCareerDone()) },
      { x = 426, lbl = "BELOHNUNGEN" },
    }
    for ti = 1, 3 do
      local t = tabs[ti]
      local act = (tab == ti)
      drawCursorBox(t.x, 46, 182, 26, act, false, C.card, act and C.white or C.border)
      gfx.text(t.x + math.floor((182 - gfx.text_width(t.lbl, 1)) / 2), 55, t.lbl, focusCol(act, C.white), 1)
    end

    if tab == 1 then
      local nTr = #G.TRACKS
      local selTr = clamp(MP.progTrack or 1, 1, nTr)
      for i = 1, nTr do
        local ry = 80 + (i - 1) * 17
        local sel = (i == selTr)
        local mc = PROG.trackMissionCount(i)
        local allDone = (mc >= 3)
        gfx.rect_outline(32, ry, 210, 16, sel and C.blue or C.card, sel and C.white or (allDone and C.green or C.border))
        local nm = (G.TRACKS[i].short or G.TRACKS[i].name or ("T" .. i))
        if #nm > 13 then nm = string.sub(nm, 1, 12) .. "." end
        gfx.text(36, ry + 4, string.format("%2d. %s", i, nm), sel and C.white or C.white, 1)
        local badge = (i >= 5)
          and string.format("%d/3·%dL", mc, (PROG.trackTreatsCount(i)))
          or string.format("%d/3", mc)
        gfx.text(238 - gfx.text_width(badge, 1), ry + 4, badge, allDone and C.green or (sel and C.amber or C.muted), 1)
      end

      -- Rechte Detailkarte
      gfx.rect_outline(252, 80, 356, 188, C.card, C.border)
      local tm = G.TRACKS[selTr] or {}
      drawTrackPreviewBox(selTr, 262, 86, 152, 80, (selTr >= 5) and C.padCyan or C.amber,
        (selTr >= 5) and "3D" or "2D", nil, nil)
      local dName = tm.name or ("Strecke " .. selTr)
      while #dName > 8 and gfx.text_width(dName, 1) > 176 do dName = string.sub(dName, 1, #dName - 2) end
      gfx.text(422, 90, dName, C.amber, 1)
      gfx.text(422, 106, string.format("Missionen: %d / 3", PROG.trackMissionCount(selTr)), C.green, 1)
      if selTr >= 5 then
        local tc, tmMax = PROG.trackTreatsCount(selTr)
        gfx.text(422, 124, string.format("Leckerlis: %d / %d", tc, tmMax), C.gold, 1)
        for s = 1, 3 do
          local col = PROG.isTreatCollected(selTr, s) and C.gold or C.silverDk
          gfx.circle(430 + (s - 1) * 20, 145, 7, col)
          if PROG.isTreatCollected(selTr, s) then
            gfx.circle(428 + (s - 1) * 20, 143, 2, C.white)
          end
        end
      else
        gfx.text(422, 126, "2D-Strecke", C.muted, 1)
        gfx.text(422, 140, "(keine Leckerlis)", C.muted, 1)
      end

      local rowM = 0
      for mi, ms in ipairs(PROG.MISSIONS) do
        if ms.tr == selTr then
          local my = 172 + rowM * 30
          local done = PROG.isMissionDone(mi)
          gfx.rect_outline(262, my, 336, 26, done and C.greenDk or C.panel, done and C.green or C.border)
          gfx.text(268, my + 5, done and "[OK]" or "[  ]", done and C.green or C.muted, 1)
          gfx.text(300, my + 4, ms.title, done and C.white or C.amber, 1)
          local dsc = ms.desc or ""
          while #dsc > 8 and gfx.text_width(dsc, 1) > 290 do dsc = string.sub(dsc, 1, #dsc - 2) end
          gfx.text(300, my + 14, dsc, done and C.white or C.muted, 1)
          rowM = rowM + 1
        end
      end

    elseif tab == 2 then
      for idx, c in ipairs(PROG.CAREER) do
        local col = (idx - 1) % 2
        local row = math.floor((idx - 1) / 2)
        local bx = 32 + col * 292
        local by = 80 + row * 31
        local done = PROG.isCareerDone(c.bit)
        gfx.rect_outline(bx, by, 284, 28, done and C.greenDk or C.card, done and C.green or (c.secret and C.pink or C.border))
        local titleTxt = (c.secret and not done) and "??? Geheim-Erfolg" or c.title
        gfx.text(bx + 6, by + 4, (done and "[OK] " or "") .. titleTxt, done and C.white or (c.secret and C.pink or C.amber), 1)
        local rightTxt
        if done then rightTxt = "ERLEDIGT"
        elseif c.secret then rightTxt = "GEHEIM"
        else rightTxt = string.format("%d/%d", PROG.stats[c.stat] or 0, c.goal) end
        gfx.text(bx + 278 - gfx.text_width(rightTxt, 1), by + 4, rightTxt, done and C.green or C.padCyan, 1)
        local subTxt = (c.secret and not done) and (c.desc or "Geheim!") or (c.reward or "")
        while #subTxt > 8 and gfx.text_width(subTxt, 1) > 270 do subTxt = string.sub(subTxt, 1, #subTxt - 2) end
        gfx.text(bx + 6, by + 16, subTxt, done and C.white or C.muted, 1)
      end

    else
      -- Tab 3: Belohnungen-Uebersicht (4 kompakte Spalten)
      local cols = {
        { x = 32,  w = 140, title = "KARTS (5-9)" },
        { x = 178, w = 136, title = "LACKE (9-14)" },
        { x = 320, w = 140, title = "FX & GLEITER" },
        { x = 466, w = 142, title = "9 FAHRER-SKINS" },
      }
      for _, cc in ipairs(cols) do
        gfx.rect_outline(cc.x, 80, cc.w, 188, C.card, C.border)
        gfx.text(cc.x + 6, 86, cc.title, C.amber, 1)
      end
      -- Spalte 1: Karts 5..9
      for i = 5, #G.KARTS do
        local ry = 104 + (i - 5) * 31
        local unl = PROG.isKartUnlocked(i)
        gfx.text(38, ry, (unl and "OK " or "· ") .. G.KARTS[i].name, unl and C.green or C.white, 1)
        local h = unl and "Freigeschaltet" or PROG.getKartUnlockHint(i)
        while #h > 6 and gfx.text_width(h, 1) > 128 do h = string.sub(h, 1, #h - 2) end
        gfx.text(38, ry + 11, h, unl and C.padCyan or C.muted, 1)
      end
      -- Spalte 2: Lacke 9..14
      for i = 9, #G.KART_COLORS do
        local ry = 104 + (i - 9) * 26
        local unl = PROG.isColorUnlocked(i)
        gfx.text(184, ry, (unl and "OK " or "· ") .. G.KART_COLORS[i].name, unl and C.green or C.white, 1)
        local h = unl and "Freigeschaltet" or PROG.getColorUnlockHint(i)
        while #h > 6 and gfx.text_width(h, 1) > 124 do h = string.sub(h, 1, #h - 2) end
        gfx.text(184, ry + 10, h, unl and C.padCyan or C.muted, 1)
      end
      -- Spalte 3: Effekte (2..5) & Gleiter (2..5)
      local y3 = 104
      for i = 2, (G.EFFECT_SKINS and #G.EFFECT_SKINS or 5) do
        local unl = PROG.isEffectUnlocked(i)
        gfx.text(326, y3, (unl and "OK " or "· ") .. "FX: " .. G.EFFECT_SKINS[i].name, unl and C.green or C.pink, 1)
        y3 = y3 + 19
      end
      y3 = y3 + 8
      for i = 2, (G.GLIDER_SKINS and #G.GLIDER_SKINS or 5) do
        local unl = PROG.isGliderUnlocked(i)
        gfx.text(326, y3, (unl and "OK " or "· ") .. "Gleiter: " .. G.GLIDER_SKINS[i].name, unl and C.green or C.padCyan, 1)
        y3 = y3 + 19
      end
      -- Spalte 4: 9 Fahrer-Skins
      for i = 1, #G.DRIVERS do
        local ry = 103 + (i - 1) * 17
        local unl = PROG.isDriverSkinUnlocked(i)
        local nm = (G.DRIVERS[i].skinName or G.DRIVERS[i].name)
        while #nm > 6 and gfx.text_width(nm, 1) > 114 do nm = string.sub(nm, 1, #nm - 2) end
        gfx.text(472, ry, (unl and "OK " or "· ") .. nm, unl and C.green or C.white, 1)
      end
    end

    drawCursorBox(240, 276, 160, 32, false, false, C.orange, C.amber)
    local cl = "SCHLIESSEN"
    gfx.text(240 + math.floor((160 - gfx.text_width(cl, 1)) / 2), 288, cl, C.white, 1)
  end

  function UI.drawProgressToast(now)
    if not G.PROG then return end
    G.PROG.tickToast(now)
    if now >= (G.PROG.toastUntil or 0) or (G.PROG.toastTxt or "") == "" then return end
    local t1 = G.PROG.toastTxt or ""
    local t2 = G.PROG.toastSub or ""
    local wMax = math.max(gfx.text_width(t1, 1), gfx.text_width(t2, 1))
    local bw = clamp(wMax + 32, 180, 440)
    local bx = 320 - math.floor(bw * 0.5)
    local by = 38
    local rim = (G.PROG.toastCol and G.PROG.toastCol ~= 0) and G.PROG.toastCol or C.gold
    gfx.rect_alpha(bx, by, bw, 30, C.padDark, 220)
    gfx.rect(bx, by, bw, 2, rim)
    gfx.rect(bx, by + 28, bw, 2, rim)
    gfx.rect(bx, by, 2, 30, rim)
    gfx.rect(bx + bw - 2, by, 2, 30, rim)
    gfx.text(320 - math.floor(gfx.text_width(t1, 1) * 0.5), by + 6, t1, rim, 1)
    gfx.text(320 - math.floor(gfx.text_width(t2, 1) * 0.5), by + 17, t2, C.white, 1)
  end

  function UI.drawSplitHud(racer, slotNum, now, isLocal)
    if not racer then return end
    local drv = G.DRIVERS[racer.drv] or G.DRIVERS[1]
    local badgeC = isLocal and C.gold or C.padCyan
    -- Kompakter Name + Slot oben links
    gfx.rect_alpha(8, 8, 178, 28, C.padDark, 195)
    gfx.rect(8, 8, 178, 2, badgeC)
    gfx.rect(8, 34, 178, 2, badgeC)
    gfx.text(14, 16, string.format("P%d  %s", slotNum, string.upper(drv.name or "?")), badgeC, 1)
    -- Platz + Runde oben rechts
    local rk = racer.rank or 1
    local rkCol = (rk == 1) and C.gold or ((rk <= 3) and C.amber or C.white)
    gfx.rect_alpha(498, 8, 134, 42, C.padDark, 195)
    gfx.rect(498, 8, 134, 2, rkCol)
    gfx.text(508, 14, string.format("%d.", rk), rkCol, 2)
    gfx.text(544, 16, string.format("RD %d/%d", math.min(racer.lap or 1, G.TOTAL_LAPS), G.TOTAL_LAPS), C.white, 1)
    gfx.text(544, 30, string.format("%d km/h", math.floor((racer.speed or 0) * 0.145)), C.padCyan, 1)
    if racer.item then
      local itDef = G.ITEM_INFO and G.ITEM_INFO[racer.item]
      local nm = (itDef and itDef.short) or string.upper(tostring(racer.item))
      gfx.rect_alpha(260, 8, 120, 24, C.padDark, 210)
      gfx.rect(260, 8, 120, 2, C.amber)
      gfx.text(320 - math.floor(gfx.text_width(nm, 1) * 0.5), 16, nm, C.amber, 1)
    end
    if G.state == "countdown" then
      local n = math.ceil(G.cdTimer or 0)
      local txt = (n > 0) and tostring(n) or "LOS!"
      local tw = gfx.text_width(txt, 3)
      gfx.text(320 - math.floor(tw * 0.5), 130, txt, (n > 0) and C.gold or C.green, 3)
    elseif racer.finished then
      local ft = "ZIEL! " .. G.fmtTime(racer.finishTime or G.raceTime)
      gfx.rect_alpha(210, 146, 220, 36, C.padDark, 220)
      gfx.rect(210, 146, 220, 2, C.gold)
      gfx.text(320 - math.floor(gfx.text_width(ft, 1) * 0.5), 160, ft, C.gold, 1)
    end
  end

  function UI.drawSplitOverviewQuad(now)
    gfx.clear(C.panel)
    gfx.rect_outline(10, 10, 620, 312, C.card, C.border)
    local tr = G.TRACKS[G.trackIdx]
    local hdr = (tr and string.upper(tr.name) or "RENNEN") .. "  ·  " .. G.fmtTime(G.raceTime or 0)
    gfx.text(320 - math.floor(gfx.text_width(hdr, 2) * 0.5), 24, hdr, C.gold, 2)
    -- Rangliste links
    local sorted = {}
    for i, r in ipairs(G.racers) do sorted[#sorted + 1] = { r = r, idx = i } end
    table.sort(sorted, function(a, b) return (a.r.rank or 9) < (b.r.rank or 9) end)
    for k, e in ipairs(sorted) do
      local ry = 76 + (k - 1) * 34
      local drv = G.DRIVERS[e.r.drv] or G.DRIVERS[1]
      local isH = e.r.isPlayer or e.r.isRemote
      gfx.rect_outline(28, ry, 286, 28, isH and C.cardHi or C.panel, isH and C.gold or C.border)
      gfx.text(38, ry + 10, string.format("%d. %s", e.r.rank or k, drv.name or "?"), isH and C.gold or C.white, 1)
      local rt = e.r.finished and G.fmtTime(e.r.finishTime or 0) or string.format("Rd %d/%d", math.min(e.r.lap or 1, G.TOTAL_LAPS), G.TOTAL_LAPS)
      gfx.text(302 - gfx.text_width(rt, 1), ry + 10, rt, C.padCyan, 1)
    end
    -- Strecken-Minimap rechts (falls 3D-Strecke mit Spline oder Kreis-Fallback)
    local mx, my, mw, mh = 340, 76, 272, 200
    gfx.rect_outline(mx, my, mw, mh, C.padDark, C.blue)
    if G.trackIdx >= 5 and G.segs and #G.segs > 0 then
      local x0, x1, z0, z1 = 1e9, -1e9, 1e9, -1e9
      for i = 1, #G.segs, 4 do
        local s = G.segs[i]
        if s.wx and s.wz then
          if s.wx < x0 then x0 = s.wx end; if s.wx > x1 then x1 = s.wx end
          if s.wz < z0 then z0 = s.wz end; if s.wz > z1 then z1 = s.wz end
        end
      end
      local sx = (mw - 32) / math.max(1, x1 - x0)
      local sz = (mh - 32) / math.max(1, z1 - z0)
      local sc = math.min(sx, sz)
      local ox = mx + (mw - (x1 - x0) * sc) * 0.5
      local oz = my + (mh - (z1 - z0) * sc) * 0.5
      for i = 1, #G.segs, 3 do
        local a = G.segs[i]
        local b = G.segs[((i + 2) % #G.segs) + 1]
        if a.wx and b.wx then
          gfx.line(math.floor(ox + (a.wx - x0) * sc), math.floor(my + mh - 16 - (a.wz - z0) * sc),
                   math.floor(ox + (b.wx - x0) * sc), math.floor(my + mh - 16 - (b.wz - z0) * sc), C.silver)
        end
      end
      for _, e in ipairs(sorted) do
        local wx, _, wz = G.evalTrack3D(e.r.z, e.r.x)
        local px = math.floor(ox + (wx - x0) * sc)
        local pz = math.floor(my + mh - 16 - (wz - z0) * sc)
        local dc = e.r.isPlayer and C.gold or (e.r.isRemote and C.padCyan or C.red)
        gfx.circle(px, pz, (e.r.isPlayer or e.r.isRemote) and 6 or 4, dc)
      end
    end
  end
end
