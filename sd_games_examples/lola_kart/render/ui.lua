-- Lola-Kart 3D · Nach dem Rennen: Siegertreppe, Zielbild, Cup-Tabelle und Siegerehrung
return function(G)
  local C, MP, KIT = G.C, G.MP, G.KIT
  local clamp = G.clamp
  local UI = {}
  G.UI = UI

  --- Rennanzeige eines Spielers (Renderer rufen sie auf; core/dev_shot.lua schaltet sie hier stumm).
  function UI.drawRaceHudOverlay(pl, now) G.RACEHUD.draw(pl, now) end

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

  local shortMap = {
    lola = "Lola", snuggles = "Snugg.", fox = "Fuchs", duck = "Ente",
    orange = "Orange", baby = "Baby", dobby = "Dobby",
    peng_m = "Hr.Ping", peng_f = "Fr.Ping",
    girl = "Girl", boy = "Boy", owl = "Krachkauz", unicorn = "Fr.Einh.", ferret = "Frettchen",
  }

  --- Besetzung der Buehne aus einer Zielreihenfolge von Fahrern:
  --- pods[platz] = { drv = { fahrer, .. }, name, pts }, crowd = { { drv, lbl }, .. } (alle ab Platz 4)
  local function castOf(orderList, isGp)
    local pods, crowd = {}, {}
    for rk, drv in ipairs(orderList) do
      local def = G.DRIVERS[drv]
      local short = shortMap[def.id] or string.sub(def.name, 1, 7)
      if rk <= 3 then
        local under = isGp and string.format("%d Pkt", G.gpTotals[drv] or 0)
        if not isGp then
          local ft = 0
          for _, rc in ipairs(G.racers) do if rc.drv == drv then ft = rc.finishTime or 0; break end end
          under = (ft > 0) and G.fmtTime(ft) or "--:--.-"
        end
        pods[rk] = { drv = { drv }, name = short, pts = under, me = drv == G.selDriver }
      else crowd[#crowd + 1] = { drv = drv, lbl = rk .. ". " .. short } end
    end
    return { pods = pods, crowd = crowd }
  end

  local function drawAnimatedPodiumScene(cast, isGp, now)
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

    local catOnPodium = anim.catOnPodium == true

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
        signTxts = G.pickCeremonySigns(G.gpOrder)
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
          local lw = KIT.pxWidth(ln, 1)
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
          local lw = KIT.pxWidth(ln, 1)
          local tx = cx - math.floor(lw * 0.5)
          local ty = y0 + (li - 1) * 10
          if a.sh then KIT.px(tx + 1, ty + 1, ln, a.sh, 1) end
          KIT.px(tx, ty, ln, a.fg, 1)
        end
      end
    end

    -- 3) Konfetti-Regen (sanft hinter den vorderen Figuren)
    for _, cf in ipairs(G.confetti) do
      gfx.rect(math.floor(cf.x), math.floor(cf.y), cf.sz, cf.sz, cf.col)
    end

    -- 4) Alle uebrigen Charaktere symmetrisch um das Podium:
    -- 2-Frame Klatschen oder (Entenkueken) wuetendes Stampfen unter eigener 3D-Gewitterwolke + Regen!
    local crowdList, placed = {}, {}
    for _, p in pairs(cast.pods) do for _, d in ipairs(p.drv) do placed[d] = true end end
    for i, c in ipairs(cast.crowd) do crowdList[i] = c; placed[c.drv] = true end
    for d = 1, #G.DRIVERS do
      if not placed[d] then crowdList[#crowdList + 1] = { drv = d } end
    end
    -- Vorn und gross die drei Mitfahrer (Platz 4 bis 6), der Rest des Rosters klein dahinter
    local crowdSlots = {
      { x = 126, y = 280, sc = 0.92 }, { x = 514, y = 280, sc = 0.92 }, { x = 44, y = 280, sc = 0.88 },
      { x = 598, y = 280, sc = 0.66 },
      { x = 84, y = 246, sc = 0.52 }, { x = 556, y = 246, sc = 0.52 }, { x = 172, y = 244, sc = 0.50 }, { x = 468, y = 244, sc = 0.50 },
      { x = 17, y = 244, sc = 0.50 }, { x = 622, y = 244, sc = 0.50 }, { x = 587, y = 238, sc = 0.48 },
    }
    local drawOrder = { 11, 9, 10, 5, 6, 7, 8, 1, 2, 3, 4 }
    for _, si in ipairs(drawOrder) do
      local entry = crowdList[si]
      local cp = crowdSlots[si]
      if entry and cp then
        local drv = entry.drv
        local dDef = G.DRIVERS[drv]
        local phase = si + 3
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
        if entry.lbl then
          KIT.title(clamp(cp.x, 26, G.W - 26), cp.y + 2, KIT.fit(entry.lbl, 7.5, 84), 7.5, C.white, KIT.INK, 0.5)
        end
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
    if not anim.stage then
      for _, p in ipairs(pod) do gfx.rect_outline(p.x, p.y, p.w, p.h, p.fill, p.rim) end
    end
    for _, p in ipairs(pod) do
      local who = cast.pods[p.rk]
      local reveal = clamp((elapsed - p.showAt) / 0.30, 0, 1)
      local popOff = (reveal < 1) and math.floor((1 - reveal) * (1 - reveal) * 26) or 0
      local kx = p.cx
      if who and isGp and p.rk == 1 and G.sprTrophy and reveal > 0.1 then
        local beside = #who.drv == 1 and 26 or 46
        if #who.drv == 1 then kx = p.cx - 18 end
        local glow = 13 + math.floor(math.sin(now * 6.5) * 3)
        gfx.circle(p.cx + beside, p.topY - 22 + popOff, glow, C.amber)
        gfx.sprite_3d(G.sprTrophy, p.cx + beside, p.topY + 2 + popOff, 0.54, math.sin(now * 4.0) * 2.5, G.H, false)
      end
      -- Ein Team teilt sich die Stufe: je mehr Figuren, desto kleiner und enger
      local n = who and #who.drv or 0
      local gap, size = ({ 0, 40, 27 })[n] or 0, ({ 1, 0.82, 0.68 })[n] or 0.6
      for k = 1, reveal > 0 and n or 0 do
        local drv = who.drv[k]
        local x = kx + (k - (n + 1) / 2) * gap
        local isDuck = G.DRIVERS[drv].id == "duck"
        local flip, bounce, lean, isB = false, 0, 0, nil
        if isDuck and p.rk == 1 then
          isB = (math.floor(now * 5.0) % 2) == 1
          bounce = isB and -9 or -2
          lean = isB and 3.5 or -3.5
        elseif isDuck then
          isB = (math.floor(now * 2.4) % 2) == 1
          flip = (p.rk == 3) -- Platz 2 blickt rechts (-> 1.), Platz 3 gespiegelt links (<- 1.)!
          bounce = isB and -1 or 0
          lean = (p.rk == 2) and 1.5 or -1.5
        else
          isB = (math.floor(now * ((p.rk == 1) and 4.6 or 3.8) + p.rk + k) % 2) == 1
          bounce = isB and ((p.rk == 1) and -7 or -3) or 0
          lean = math.sin(now * 4.0 + p.rk + k) * ((p.rk == 1) and 2.5 or 1.5)
        end
        local sp = G.getCeremonyDriverFrame(drv, isB)
        if sp then gfx.sprite_3d(sp, math.floor(x), math.floor(p.topY + bounce + popOff), p.kSc * size, lean, G.H, flip) end
        if reveal > 0.8 and isDuck and p.rk == 1 and (math.floor(now * 6) % 2 == 0) then
          gfx.circle(math.floor(x) - 22, p.topY - 62, 2, C.gold)
          gfx.circle(math.floor(x) + 22, p.topY - 66, 2, C.white)
        elseif reveal > 0.8 and isDuck and p.rk > 1 then
          local eTxt = i18n.duckEnvy or "hmm..."
          local ex = math.floor(x) + ((p.rk == 2) and 10 or -38)
          local ey = p.topY - 74
          KIT.px(ex + 1, ey + 1, eTxt, C.black, 1)
          KIT.px(ex, ey, eTxt, C.white, 1)
        end
      end

      -- Rank-Zahl, Medaille, Name & Punkte/Zeit mit 1px Schatten fuer knackigen Kontrast auf Gold/Silber
      KIT.px(p.x + 8, p.y + 11, p.lbl, C.black, 2)
      KIT.px(p.x + 7, p.y + 10, p.lbl, C.white, 2)
      drawMedal(p.x + p.w - 13, p.y + 18, p.rk, now)
      if who then
        local ny = p.y + p.h - 24
        local function line(txt, y, col)
          while #txt > 1 and KIT.pxWidth(txt, 1) > p.w - 6 do txt = txt:sub(1, utf8.offset(txt, -1) - 1) end
          local x = p.x + math.floor((p.w - KIT.pxWidth(txt, 1)) / 2)
          KIT.px(x + 1, y + 1, txt, C.black, 1)
          KIT.px(x, y, txt, col, 1)
        end
        line(who.name, ny, who.me and C.amber or C.white)
        line(who.pts, ny + 11, isGp and C.white or C.padCyan)
      end
    end

    return catOnPodium
  end

  --- Grosse Siegerehrung mit eigener Besetzung (Pfotenparty), siehe castOf
  function UI.drawCeremony(cast, now) return drawAnimatedPodiumScene(cast, true, now) end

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

  --- Zeile unter dem Titel: Freischaltung oder Aufgabe im Wechsel mit den Ehrentiteln.
  local function finishBanner(now)
    local P, prog = G.PROG, nil
    if P and #P.lastUnlocks > 0 then prog = "Neu: " .. P.lastUnlocks[1]
    elseif P and #P.lastMissions > 0 then
      prog = #P.lastMissions == 1 and "Aufgabe geschafft: " .. P.lastMissions[1] or #P.lastMissions .. " Aufgaben geschafft!"
    end
    local award = G.FUN.awardText(now)
    if prog and (not award or math.floor(now / 3.2) % 2 == 0) then return prog, KIT.PINK end
    return award, KIT.BLUE
  end

  -- Grosser Titel mit Zeile darunter, schlaegt beim Erscheinen kurz ein; maxW haelt Platz fuer einen Knopf daneben
  local function headline(title, sub, col, now, maxW)
    local t = math.min(1, math.max(0, now - (G.ceremonyStartAt or now)) * 4)
    local size = 24
    while size > 14 and KIT.titleWidth(title, size) > (maxW or 560) do size = size - 1 end
    KIT.title(320, 6 - 40 * (1 - t) ^ 2, title, size, col, KIT.PINK_DK, 0.5)
    KIT.title(320, 35, KIT.fit(KIT.de(sub), 7.5, 600), 7.5, KIT.WHITE, KIT.INK, 0.5)
  end

  UI.headline = headline

  local function ribbon(txt, col)
    if not txt then return end
    txt = KIT.fit(txt, 7.5, 540)
    local w = KIT.textWidth(txt, 7.5) + 26
    KIT.panel(320 - w / 2, 47, w, 17, 8, col)
    KIT.text(320, 52, txt, 7.5, KIT.WHITE, 0.5)
  end

  local function button(r, label, focus, main, voted)
    local size = 11
    while size > 7 and KIT.titleWidth(label, size) > r.w - 12 do size = size - 0.5 end
    if voted then KIT.button(r, label, size, KIT.GREEN, KIT.GREEN_DK, KIT.WHITE, focus)
    elseif main then KIT.button(r, label, size, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, focus)
    else KIT.button(r, label, size, KIT.CARD, KIT.INK, KIT.WHITE, focus) end
  end

  local PLACE_COL = function(rank) return rank == 1 and KIT.YELLOW or (rank == 2 and C.silver or (rank == 3 and C.orange or KIT.WHITE)) end

  function UI.drawFinish()
    local now = game.time()
    local order = (#G.raceOrder >= 1) and G.raceOrder or {}
    if #order == 0 then
      for rk, r in ipairs(G.computeSortedRaceRanks()) do order[rk] = r.drv end
    end
    drawAnimatedPodiumScene(castOf(order, false), false, now)

    local pl = MP.localPlayer()
    local rank, time = pl and pl.rank or 1, pl and pl.finishTime or 0
    local sub = string.format("%s  ·  %s  ·  Runde %s  ·  %s", G.TRACKS[G.trackIdx].name, G.fmtTime(time), G.fmtTime(G.lapAvg(time)),
      G.getQuip(pl and pl.drv or G.selDriver, rank <= 3 and "win" or "lose"))
    headline(rank == 1 and "Gewonnen!" or "Platz " .. rank, sub, PLACE_COL(rank), now)
    ribbon(finishBanner(now))
    for i, b in ipairs(G.FUN.BTN) do button(b, G.FUN.buttonLabel(i), MP.endFocus == i, i == 1, G.FUN.myVote == i) end
  end

  function UI.enterPodium(isDevPreview)
    G.devPreview = (isDevPreview == true)
    if not G.devPreview then G.clearCupProgress() end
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

  local R_NEXT, R_QUIT = { x = 130, y = 260, w = 240, h = 42 }, { x = 386, y = 260, w = 124, h = 42 }

  function UI.drawGpStandings()
    KIT.backdrop("ui_start", 130)
    for _, cf in ipairs(G.confetti) do gfx.rect(math.floor(cf.x), math.floor(cf.y), cf.sz, cf.sz, cf.col) end
    local n = G.getActiveGpCount()
    KIT.title(320, 10, KIT.de(G.gpCupName or "Grand Prix"), 18, KIT.YELLOW, KIT.PINK_DK, 0.5)
    KIT.title(320, 36, string.format("Nach Rennen %d von %d: %s", G.gpRaceIdx, n, KIT.de(G.TRACKS[G.trackIdx].name)), 8, KIT.WHITE, KIT.INK, 0.5)

    local best = math.max(1, G.gpTotals[G.gpOrder[1]] or 1)
    for i, drv in ipairs(G.gpOrder) do
      local y, me = 52 + (i - 1) * 31, drv == G.selDriver
      local rgb, total = G.DRIVERS[drv].col, G.gpTotals[drv] or 0
      if me then KIT.panel(74, y - 2, 492, 31, 10, KIT.WHITE) end
      KIT.panel(76, y, 488, 27, 8, KIT.PANEL)
      -- Balken in der Farbe des Fahrers: wie nah ist er am Ersten?
      KIT.panel(76, y, 60 + 428 * total / best, 27, 8, gfx.rgb(rgb[1] * 6 // 10 + 14, rgb[2] * 6 // 10 + 14, rgb[3] * 6 // 10 + 22))
      KIT.title(96, y + 7.5, tostring(i), 12, PLACE_COL(i), nil, 0.5)
      KIT.head(drv, 112, y + 1, 25)
      KIT.title(146, y + 9, KIT.de(G.DRIVERS[drv].name), 9, KIT.WHITE)
      KIT.title(470, y + 9.5, "+" .. (G.gpLastPts[drv] or 0), 8, KIT.WHITE, KIT.INK, 1)
      KIT.title(552, y + 7.5, total .. " P", 12, KIT.YELLOW, KIT.INK, 1)
    end

    local award = G.FUN.awardText(game.time())
    if award then KIT.title(320, 243, KIT.fit(award, 7.5, 600), 7.5, KIT.WHITE, KIT.INK, 0.5) end
    button(R_NEXT, G.gpRaceIdx < n and "Nächstes Rennen" or "Zur Siegerehrung", MP.endFocus == 1, true)
    button(R_QUIT, "Menü", MP.endFocus == 2)
  end

  local R_AGAIN, R_MENU = { x = 164, y = 294, w = 148, h = 32 }, { x = 328, y = 294, w = 148, h = 32 }

  function UI.drawPodium()
    local now = game.time()
    local catOnPodium = drawAnimatedPodiumScene(castOf(G.gpOrder, true), true, now)
    local rank = 6
    for i, drv in ipairs(G.gpOrder) do if drv == G.selDriver then rank = i break end end

    local cup, medal = KIT.de(G.gpCupName or "Grand Prix"), ({ "Gold", "Silber", "Bronze" })[rank]
    local i18n = G.ceremonyI18n()
    headline(medal and medal .. " im " .. cup .. "!" or "Platz " .. rank .. " im " .. cup, string.format("%d von %d Punkten  ·  %s",
      G.gpTotals[G.selDriver] or 0, G.getActiveGpCount() * G.GP_POINTS[1], catOnPodium and i18n.cheerSub or i18n.booSub), PLACE_COL(rank), now)
    local P = G.PROG
    if P and #P.lastUnlocks > 0 then ribbon("Neu: " .. P.lastUnlocks[1], KIT.PINK)
    elseif P and #P.lastMissions > 0 then ribbon(#P.lastMissions == 1 and "Geschafft: " .. P.lastMissions[1] or #P.lastMissions .. " Erfolge!", KIT.PINK) end
    button(R_AGAIN, "Neuer Cup", MP.endFocus == 1, true)
    button(R_MENU, "Menü", MP.endFocus == 2)
  end

  --- Anzeige eines Splitscreen-Fensters. Im Rennen zeichnet main.lua alle Fenster am Ende auf einmal.
  function UI.drawSplitHud(racer, slotNum)
    if racer and not G.inSplit then G.SPLITHUD.view(racer, slotNum, 0, 0, G.W, G.H) end
  end
end
