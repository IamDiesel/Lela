-- Lola-Kart 3D · Anzeigen im Splitscreen (und beim Zuschauen)
--
-- Gezeichnet wird erst, wenn alle Teilbilder zusammengesetzt sind: So liegen Schrift und Symbole unverzerrt
-- ueber dem ganzen Bildschirm, und die gemeinsame Karte darf auf den Trennlinien sitzen.
--   HUD.layout(n, nebeneinander)               Fenster fuer n Spieler als { x, y, w, h } in Anteilen, ohne leere Flaeche
--   HUD.outputSize(aufloesung)                 Pixel des ganzen Bilds zur eingestellten Auflösung, passend zum Bildschirm
--   HUD.view(racer, platz, x, y, w, h, rand)   ein Spielerfenster; rand = Aussparung fuer die Karte je Ecke
--   HUD.frame(views, fenster, breite)          alle Fenster samt Karte; breite = logische Breite des Bilds
return function(G)
  local KIT = G.KIT
  local HUD = {}
  G.SPLITHUD = HUD
  local MAP = 78                        -- Kantenlaenge der gemeinsamen Karte
  local clamp = G.clamp

  local LAYOUT = {
    { { 0, 0, 1, 1 } },
    { { 0, 0, 1, 1 / 2 }, { 0, 1 / 2, 1, 1 / 2 } },
    { { 0, 0, 1 / 2, 1 / 2 }, { 1 / 2, 0, 1 / 2, 1 / 2 }, { 0, 1 / 2, 1, 1 / 2 } },
    { { 0, 0, 1 / 2, 1 / 2 }, { 1 / 2, 0, 1 / 2, 1 / 2 }, { 0, 1 / 2, 1 / 2, 1 / 2 }, { 1 / 2, 1 / 2, 1 / 2, 1 / 2 } },
    { { 0, 0, 1 / 2, 1 / 2 }, { 1 / 2, 0, 1 / 2, 1 / 2 }, { 0, 1 / 2, 1 / 3, 1 / 2 }, { 1 / 3, 1 / 2, 1 / 3, 1 / 2 }, { 2 / 3, 1 / 2, 1 / 3, 1 / 2 } },
    { { 0, 0, 1 / 3, 1 / 2 }, { 1 / 3, 0, 1 / 3, 1 / 2 }, { 2 / 3, 0, 1 / 3, 1 / 2 }, { 0, 1 / 2, 1 / 3, 1 / 2 }, { 1 / 3, 1 / 2, 1 / 3, 1 / 2 }, { 2 / 3, 1 / 2, 1 / 3, 1 / 2 } },
  }
  local SIDE_BY_SIDE = { { 0, 0, 1 / 2, 1 }, { 1 / 2, 0, 1 / 2, 1 } }

  function HUD.layout(n, side)
    if n == 2 and side then return SIDE_BY_SIDE end
    return LAYOUT[clamp(n, 1, #LAYOUT)]
  end

  -- Zeilen des ganzen Bilds je Einstellung "Auflösung" (MP.resName). Alle Fenster teilen sie sich, deshalb bekommen die
  -- kleinen Stufen hier mehr als im einzelnen Bild. Es gilt genau das Eingestellte, nichts verkleinert es unterwegs.
  local ROWS = { 498, 498, 664, 664, 664, 720, 720, 720, 1080 }

  function HUD.outputSize(mode)
    local aspect = clamp(gfx.screen_aspect and gfx.screen_aspect() or G.W / G.H, 1.3, 2.4)
    local h = math.min(ROWS[mode] or 664, 2048 / aspect)
    return math.floor(h * aspect + 0.5) // 8 * 8, math.floor(h + 0.5) // 2 * 2
  end

  local function rival(racer)
    local want, sign = racer.rank - 1, "+"
    if racer.rank == 1 then want, sign = 2, "-" end
    for _, r in ipairs(G.racers) do
      if r.rank == want then
        if r.finished or racer.finished then return nil end
        local front, back = sign == "+" and r or racer, sign == "+" and racer or r
        local ref = G.SPEED_TIERS[G.speedTier].maxSpd * 0.5   -- im Stand nicht ins Unendliche rechnen
        local s = math.max(0, front.totalZ - back.totalZ) / math.max(back.speed, ref)
        return r, sign .. string.format("%.1f s", math.min(s, 99.9)):gsub("%.", ",")
      end
    end
  end

  -- Abstaende nur viermal je Sekunde, sonst flimmern die Ziffern
  local gaps, gapAt = {}, 0
  local function gapOf(racer, slot, now)
    if now >= gapAt or now < gapAt - 1.0 then gaps, gapAt = {}, now + 0.25 end
    local g = gaps[slot]
    if not g then
      local r, txt = rival(racer)
      g = { r and r.drv, txt }
      gaps[slot] = g
    end
    return g[1], g[2]
  end

  local rankSeen = {}                   -- [Platz] = { Rang, Zeitpunkt des Wechsels }

  local function drawItem(racer, x, y, size)
    local item = (racer.rouletteTimer or 0) > 0 and "roulette" or racer.item
    KIT.panel(x, y, size, size, 9, item and KIT.WHITE or KIT.INK, item and 255 or 110)
    if not item then return end
    KIT.panel(x + 2, y + 2, size - 4, size - 4, 7, KIT.PANEL)
    KIT.icon(item, x + 4, y + 4, size - 8)
  end

  --- Startzahl oben im Fenster; top = in der Mitte liegt dort die Karte, dann steht sie links daneben
  function HUD.countdown(x, y, w, h, top)
    local n = math.ceil(G.cdTimer or 0)
    KIT.title(top and x + 34 or x + w / 2, y + h * 0.2, n > 0 and tostring(n) or "Los!", h > 200 and 56 or 42, KIT.YELLOW, KIT.INK, 0.5)
  end

  function HUD.view(racer, slot, x, y, w, h, rand)
    if not racer then return end
    rand = rand or {}
    local now, c = game.time(), KIT.SLOT[(slot - 1) % #KIT.SLOT + 1]
    local tl, tr, bl, br = rand.tl or 0, rand.tr or 0, rand.bl or 0, rand.br or 0
    -- Rahmen in Spielerfarbe
    gfx.rect(x, y, w, 2, c.fill) gfx.rect(x, y + h - 2, w, 2, c.fill)
    gfx.rect(x, y, 2, h, c.fill) gfx.rect(x + w - 2, y, 2, h, c.fill)

    -- Name mit Kopf
    local nm = KIT.fit(G.MP.nameOf(slot), 8, w - 130)
    local tw = KIT.titleWidth(nm, 8) + 34
    KIT.panel(x + 2 + tl, y + 1, tw, 20, 7, c.fill)
    gfx.rect(math.floor(x + 2 + tl), y, math.floor(tw), 8, c.fill)
    if tl == 0 then gfx.rect(x, y, 10, 21, c.fill) end
    KIT.head(racer.drv, x + 5 + tl, y + 1, 19)
    KIT.title(x + 27 + tl, y + 6.5, nm, 8, KIT.WHITE)

    -- Abstand zum Vordermann, als Fuehrender zum Verfolger
    if G.state == "race" then
      local d, txt = gapOf(racer, slot, now)
      if d then
        KIT.head(d, x + 6 + tl, y + 24, 17)
        KIT.title(x + 26 + tl, y + 29, txt, 7, KIT.WHITE, KIT.INK)
      end
    end

    G.REPAIR.bar(slot, x + 8 + tl, y + 45, 56, 7)

    -- Rang, beim Wechsel kurz groesser
    local seen = rankSeen[slot]
    if not seen or seen[1] ~= racer.rank then seen = { racer.rank, seen and now or -9 } rankSeen[slot] = seen end
    local pop = clamp(1 - (now - seen[2]) / 0.35, 0, 1)
    local rh = 27 + math.floor(pop * 5) * 2
    KIT.title(x + 9 + bl, y + h - 10 - rh, tostring(racer.rank), rh, KIT.WHITE, c.dark)
    KIT.title(x + 11 + bl + KIT.titleWidth(tostring(racer.rank), rh), y + h - 23, ".", 13, KIT.WHITE, c.dark)

    -- Item und Runde
    local size = h > 200 and 38 or 33
    drawItem(racer, x + w - size - 8 - tr, y + 7, size)
    KIT.title(x + w - size - 14 - tr, y + 11, string.format("Runde %d/%d", math.min(racer.lap or 1, G.TOTAL_LAPS), G.TOTAL_LAPS),
      8, KIT.WHITE, KIT.INK, 1)

    -- Tempo
    local kmh = math.floor((racer.speed or 0) * G.SPEED_TIERS[G.speedTier].kmhScale)
    KIT.title(x + w - 8 - br, y + h - 15, "km/h", 6, KIT.WHITE, KIT.INK, 1)
    KIT.title(x + w - 11 - br - KIT.titleWidth("km/h", 6), y + h - 20, tostring(kmh), 11, KIT.WHITE, KIT.INK, 1)

    -- Drehzahl mit Gang ueber dem Tempo; Mitspieler melden ihre, Computergegner haben keine
    local rpm, gear = racer.netRpm, racer.netGear
    if racer.isPlayer then rpm, gear = G.engRpm, G.engGear end
    if rpm and not racer.finished then
      G.RACEHUD.rpmBar(x + w - 60 - br, y + h - 31, 52, 7, rpm, rpm >= 1.0)
      KIT.title(x + w - 64 - br, y + h - 31, "G" .. (gear or 1), 7, KIT.WHITE, KIT.INK, 1)
    end

    -- Driftladung, wie sie auch beim Kart steht
    local charge = HUD.driftOf(racer)
    -- Wegweiser, Sprechblase, letzte Runde und Wollwarnung dieses Fahrers
    local low = false
    if G.state == "race" and not racer.finished then
      local atGate = G.PARTY.on and (G.PARTY.GATE.isBusy(slot) or G.PARTY.GATE.isNear(slot))
      low = HUD.hints(atGate and {} or G.HINTS.of(slot), G.PARTY.notice(slot) or G.REPAIR.notice(slot), x, y, w, h, rand, now)
      G.REPAIR.hud(slot, x, y, w, h)
    end
    if charge > 0 and not racer.finished then G.RACEHUD.driftBar(x + w / 2 - 36, y + h - (low and 32 or 17), 72, 9, charge, now) end

    -- Start und Ziel
    local mx = x + w / 2
    if G.state == "countdown" then HUD.countdown(x, y, w, h, rand.top)
    elseif racer.finished then
      local pw = math.min(w - 40, 190)
      KIT.panel(mx - pw / 2, y + h * 0.34, pw, 52, 10, c.dark)
      KIT.panel(mx - pw / 2, y + h * 0.34, pw, 49, 10, c.fill)
      KIT.title(mx, y + h * 0.34 + 9, string.format("Ziel: Platz %d", racer.rank), 15, KIT.WHITE, c.dark, 0.5)
      KIT.text(mx, y + h * 0.34 + 34, G.fmtTime(racer.finishTime or G.raceTime), 8, KIT.WHITE, 0.5)
    end
  end

  --- Tafel mittig im Fenster x, w, so gross wie der Text, hoechstens maxW breit.
  function HUD.plate(txt, x, y, w, maxW, size, rim, lit)
    while size > 5.5 and KIT.titleWidth(txt, size) > maxW - 14 do size = size - 0.5 end
    txt = KIT.fit(txt, size, maxW - 6)
    local tw, ph = KIT.titleWidth(txt, size) + 14, size * 2.1
    KIT.panel(x + (w - tw) / 2 - 1.5, y - 1.5, tw + 3, ph + 3, 6, rim)
    KIT.panel(x + (w - tw) / 2, y, tw, ph, 5, lit and rim or KIT.PANEL)
    KIT.title(x + w / 2, y + (ph - size) / 2, txt, size, lit and KIT.INK or KIT.WHITE, nil, 0.5)
  end

  --- Die Fahrbahn vor dem Kart bleibt frei: hoechstens eine Tafel im Himmel und eine unter dem Kart. Was man jetzt tun
  --- muss, steht unten. notice = Ansage der Partyregel { txt, col, lit }. Liefert, ob unten etwas steht.
  function HUD.hints(t, notice, x, y, w, h, rand, now)
    local size, blink = w > 400 and 8 or 7, math.floor(now * 8) % 2 == 0
    local guide = t.guide and { txt = t.guide, col = t.guideCol, lit = t.urgent and blink }
    local low, high = notice or guide, nil
    if t.homing then high = { txt = "Achtung, Wolle!", col = KIT.RED }
    elseif t.final then high = { txt = "Letzte Runde!", col = KIT.YELLOW, lit = blink }
    elseif notice and guide then high = guide
    elseif t.bubble then high = { txt = t.bubble, col = t.bubbleCol } end
    if high then HUD.plate(high.txt, x, y + (rand.top and MAP / 2 + 4 or 23), w, w - 120, size, high.col, high.lit) end
    if low then HUD.plate(low.txt, x, y + h - 19, w, w - 2 * math.max(34 + (rand.bl or 0), 50 + (rand.br or 0)), size, low.col, low.lit) end
    if not t.guide then return low ~= nil end
    if (t.side or 0) ~= 0 then                          -- laufender Pfeil: hier geht es gleich ab
      local ax = t.side < 0 and x + 16 or x + w - 16
      local step = math.floor(now * 7) % 3
      for k = 0, 2 do KIT.title(ax - t.side * (2 - k) * 9, y + h * 0.42, t.side < 0 and "‹" or "›", 20, k == step and KIT.WHITE or t.guideCol, KIT.INK, 0.5) end
    end
    return true
  end

  --- Driftladung eines Karts an diesem oder einem anderen Geraet; 0 = driftet nicht.
  function HUD.driftOf(racer)
    if racer.isPlayer then return G.drifting and math.max(0.02, G.driftCharge) or 0 end
    return racer.netDrift and racer.padCharge or 0
  end

  --- Strecke mit allen Karts in ein Quadrat (x, y, size) zeichnen.
  local box = {}
  local function mapBox()
    local pts = G.mapPts
    if box.pts == pts and box.n == G.NUM_SEGS then return box end
    local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
    for i = 1, G.NUM_SEGS do
      local p = pts[i]
      if p then x0, x1, y0, y1 = math.min(x0, p.x), math.max(x1, p.x), math.min(y0, p.y), math.max(y1, p.y) end
    end
    box = { pts = pts, n = G.NUM_SEGS, x0 = x0, y0 = y0, w = math.max(1, x1 - x0), h = math.max(1, y1 - y0) }
    return box
  end

  function HUD.map(x, y, size)
    local b, pts = mapBox(), G.mapPts
    if b.x0 > 1e8 then return end
    local k = (size - 12) / math.max(b.w, b.h)
    local ox, oy = x + (size - b.w * k) / 2 - b.x0 * k, y + (size - b.h * k) / 2 - b.y0 * k
    -- Linie aus dichten Punkten: erst dunkel und breit, dann weiss
    local step = math.max(1, G.NUM_SEGS // 150)
    for pass = 1, 2 do
      local r, col = pass == 1 and 3.5 or 2, pass == 1 and KIT.INK or KIT.WHITE
      for i = 1, G.NUM_SEGS, step do
        local p, q = pts[i], pts[(i + step - 1) % G.NUM_SEGS + 1]
        if p and q then
          local n = math.max(1, math.ceil(math.max(math.abs(q.x - p.x), math.abs(q.y - p.y)) * k / 2))
          for j = 0, n - 1 do
            KIT.panel(ox + (p.x + (q.x - p.x) * j / n) * k - r, oy + (p.y + (q.y - p.y) * j / n) * k - r, r * 2, r * 2, r, col)
          end
        end
      end
    end
    if G.PARTY and G.PARTY.on then G.PARTY.GATE.onMap(function(p) return ox + p.x * k, oy + p.y * k end, 15) end
    for ri = #G.racers, 1, -1 do
      local r = G.racers[ri]
      local p = pts[math.floor(r.z / G.SEG_LEN) % G.NUM_SEGS + 1]
      if p then
        local human = r.isPlayer or r.isRemote
        local rad = human and 5 or 3
        KIT.panel(ox + p.x * k - rad, oy + p.y * k - rad, rad * 2, rad * 2, rad, KIT.INK)
        rad = rad - 1
        KIT.panel(ox + p.x * k - rad, oy + p.y * k - rad, rad * 2, rad * 2, rad, human and KIT.SLOT[ri].fill or KIT.SOFT)
      end
    end
  end

  --- Bei sechs Bildern ist fuer die Karte kein Platz: Streckenleiste auf der Trennlinie, links Start, rechts Ziel.
  local function strip(x, y, w)
    KIT.panel(x, y - 4, w, 8, 4, KIT.INK)
    KIT.panel(x + 2, y - 1, w - 4, 2, 1, KIT.WHITE)
    local function at(seg) return x + 6 + (w - 12) * (seg - 1) / G.NUM_SEGS end
    if G.PARTY and G.PARTY.on then G.PARTY.GATE.onMap(function(_, seg) return at(seg), y end, 14) end
    for ri = #G.racers, 1, -1 do
      local r = G.racers[ri]
      if r.isPlayer or r.isRemote then
        local px = at(math.floor(r.z / G.SEG_LEN) % G.NUM_SEGS + 1)
        KIT.panel(px - 6, y - 6, 12, 12, 6, KIT.INK)
        KIT.panel(px - 5, y - 5, 10, 10, 5, KIT.SLOT[ri].fill)
      end
    end
  end

  --- Lage der gemeinsamen Karte und wie viel die Fenster ihr freihalten: Mitte x und y, je Fenster rand
  local function mapSpot(n, side, W)
    local half = MAP / 2 + 3
    if n == 2 and side then return W / 2, G.H - MAP / 2 - 4, { { br = half }, { bl = half } } end
    if n == 2 then return W - MAP / 2 - 6, G.H / 2, { { br = MAP + 6 }, { tr = MAP + 6 } } end
    if n == 3 then return W / 2, G.H / 2, { { br = half }, { bl = half }, { top = true } } end
    if n == 4 then return W / 2, G.H / 2, { { br = half }, { bl = half }, { tr = half }, { tl = half } } end
    if n == 5 then return W / 2, G.H / 2, { { br = half }, { bl = half }, {}, { top = true }, {} } end
  end

  function HUD.frame(views, cells, W)
    W = W or G.W
    local n, x0 = #views, (G.W - W) / 2                 -- das breite Bild ragt links und rechts gleich weit hinaus
    local mx, my, rand = mapSpot(n, cells == SIDE_BY_SIDE, W)
    local round = W > 660 and 7 or 0                    -- Handys haben runde Ecken
    for i, slot in ipairs(views) do
      local c = cells[i]
      local r = { top = rand and rand[i].top }
      for _, k in ipairs({ "tl", "tr", "bl", "br" }) do
        local corner = (k == "tl" or k == "bl") and c[1] == 0 or (k == "tr" or k == "br") and c[1] + c[3] > 0.99
        corner = corner and ((k == "tl" or k == "tr") and c[2] == 0 or (k == "bl" or k == "br") and c[2] + c[4] > 0.99)
        r[k] = rand and rand[i][k] or (corner and round or 0)
      end
      HUD.view(G.racers[slot], slot, x0 + c[1] * W, c[2] * G.H, c[3] * W, c[4] * G.H, r)
    end
    if mx then HUD.map(x0 + mx - MAP / 2, my - MAP / 2, MAP) else strip(x0 + 4, G.H / 2, W - 8) end
  end

  --- Rechteck eines Fensters auf dem gezeichneten Bild, fuer alles, was danach noch darueber kommt.
  function HUD.cellRect(cells, i, W)
    local c = cells[i]
    return (G.W - W) / 2 + c[1] * W, c[2] * G.H, c[3] * W, c[4] * G.H
  end
end
