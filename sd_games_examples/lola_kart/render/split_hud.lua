-- Lola-Kart 3D · Anzeigen im Splitscreen (und beim Zuschauen)
--
-- Gezeichnet wird erst, wenn alle Teilbilder zusammengesetzt sind: So liegen Schrift und Symbole unverzerrt
-- ueber dem ganzen Bildschirm, und die gemeinsame Karte darf auf den Trennlinien sitzen.
--   HUD.layout(n, nebeneinander)               gleich grosse Fenster fuer n Spieler als { x, y, w, h } in Anteilen, .free = freies Feld
--   HUD.outputSize(aufloesung)                 Pixel des ganzen Bilds zur eingestellten Auflösung, passend zum Bildschirm
--   HUD.view(racer, platz, x, y, w, h, rand)   ein Spielerfenster; rand = Aussparung fuer die Karte je Ecke
--   HUD.frame(views, fenster, breite)          alle Fenster samt Karte, im freien Feld mit Platzierung; breite = logische Breite des Bilds
return function(G)
  local KIT = G.KIT
  local HUD = {}
  G.SPLITHUD = HUD
  local MAP = 78                        -- Kantenlaenge der gemeinsamen Karte
  local clamp = G.clamp

  local SIDE_BY_SIDE = { { 0, 0, 1 / 2, 1 }, { 1 / 2, 0, 1 / 2, 1 } }
  local STACKED = { { 0, 0, 1, 1 / 2 }, { 0, 1 / 2, 1, 1 / 2 } }

  --- Alle Spieler sehen gleich viel: ab drei liegen gleich grosse Fenster in zwei Reihen. Bei ungerader Zahl bleibt unten
  --- rechts eines frei (free), dort stehen Karte und Platzierung.
  local LAYOUT = { { { 0, 0, 1, 1 } }, STACKED }
  for n = 3, 8 do
    local cols, cells = (n + 1) // 2, {}
    for i = 0, cols * 2 - 1 do cells[i + 1] = { i % cols / cols, i // cols / 2, 1 / cols, 1 / 2 } end
    if n % 2 == 1 then cells.free = table.remove(cells) end
    LAYOUT[n] = cells
  end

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

  --- Ampel oben im Fenster, ueber dem Namensschild (render/split_who.lua). In schmalen Fenstern kleiner und unter der Rundenzahl.
  function HUD.countdown(x, y, w, h)
    local narrow = w < 200
    local k, top = narrow and 0.55 or h > 200 and 1 or 0.72, y + (narrow and 24 or 3)
    G.RACEHUD.lamps(x + w / 2, top, k, game.time())
    if G.state == "race" then KIT.title(x + w / 2, top + 114 * k, "Los!", 34 * k, KIT.YELLOW, KIT.PINK_DK, 0.5) end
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
    KIT.title(x + w - size - 14 - tr, y + 11, string.format("Runde %d/%d", G.clamp(racer.lap or 1, 1, G.TOTAL_LAPS), G.TOTAL_LAPS),
      8, KIT.WHITE, KIT.INK, 1)

    -- Tempo
    local kmh = math.floor(math.max(racer.speed or 0, racer.rev or 0) * G.SPEED_TIERS[G.speedTier].kmhScale)
    KIT.title(x + w - 8 - br, y + h - 15, "km/h", 6, KIT.WHITE, KIT.INK, 1)
    KIT.title(x + w - 11 - br - KIT.titleWidth("km/h", 6), y + h - 20, tostring(kmh), 11, KIT.WHITE, KIT.INK, 1)

    -- Drehzahl mit Gang ueber dem Tempo; Mitspieler melden ihre, Computergegner haben keine
    local rpm, gear = racer.netRpm, racer.netGear
    if racer.isPlayer then rpm, gear = G.engRpm, G.engGear end
    if rpm and not racer.finished then
      G.RACEHUD.rpmBar(x + w - 60 - br, y + h - 31, 52, 7, rpm, rpm >= 1.0)
      KIT.title(x + w - 64 - br, y + h - 31, (racer.rev or 0) > 0 and "R" or "G" .. (gear or 1), 7, KIT.WHITE, KIT.INK, 1)
    end

    -- Driftladung, wie sie auch beim Kart steht
    local charge = HUD.driftOf(racer)
    -- Wegweiser, Sprechblase, letzte Runde und Wollwarnung dieses Fahrers
    if G.state == "race" and not racer.finished then
      local atGate = G.PARTY.on and (G.PARTY.GATE.isBusy(slot) or G.PARTY.GATE.isNear(slot))
      HUD.hints((atGate or G.RACEHUD.starting()) and {} or G.HINTS.of(slot), G.PARTY.notice(slot) or G.REPAIR.notice(slot), x, y, w, h, rand, now)
      G.REPAIR.hud(slot, x, y, w, h)
      if not atGate and not G.RACEHUD.starting() then G.FUN.drawWho(slot, x + w / 2, y + 44, w - 24, w > 400 and 8 or 7, now) end
    end
    if charge > 0 and not racer.finished then G.RACEHUD.driftBar(x + w / 2 - 36, y + h - 17, 72, 9, charge, now) end

    -- Start und Ziel
    local mx = x + w / 2
    if G.RACEHUD.starting() then HUD.countdown(x, y, w, h)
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

  local LOW_Y = 52                                  -- Oberkante der unteren Tafel: ueber Rang, Drehzahl und Tempo, damit nichts verdeckt wird

  --- Die Fahrbahn vor dem Kart bleibt frei: hoechstens eine Tafel im Himmel und eine unter dem Kart. Was man jetzt tun
  --- muss, steht unten. notice = Ansage der Partyregel { txt, col, lit }.
  function HUD.hints(t, notice, x, y, w, h, rand, now)
    local size, blink = w > 400 and 8 or 7, math.floor(now * 8) % 2 == 0
    local guide = t.guide and { txt = t.guide, col = t.guideCol, lit = t.urgent and blink }
    local low, high = notice or guide, nil
    if t.homing then high = { txt = "Achtung, Wolle!", col = KIT.RED }
    elseif t.final then high = { txt = "Letzte Runde!", col = KIT.YELLOW, lit = blink }
    elseif notice and guide then high = guide
    elseif t.bubble then high = { txt = t.bubble, col = t.bubbleCol } end
    if high then HUD.plate(high.txt, x, y + 23, w, w - 120, size, high.col, high.lit) end
    if low then HUD.plate(low.txt, x, y + h - LOW_Y, w, w - 2 * math.max(34 + (rand.bl or 0), 50 + (rand.br or 0)), size, low.col, low.lit) end
    if not t.guide then return end
    if (t.side or 0) ~= 0 then                          -- laufender Pfeil: hier geht es gleich ab
      local ax = t.side < 0 and x + 16 or x + w - 16
      local step = math.floor(now * 7) % 3
      for k = 0, 2 do KIT.title(ax - t.side * (2 - k) * 9, y + h * 0.42, t.side < 0 and "‹" or "›", 20, k == step and KIT.WHITE or t.guideCol, KIT.INK, 0.5) end
    end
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

  -- Die Linie aus dichten Punkten (x, y abwechselnd) fuer jede Stelle, an der gerade eine Karte steht: Sie liegt das ganze
  -- Rennen gleich, und je Bild waeren es mehrere hundert Punkte zu rechnen.
  local dots = setmetatable({}, { __mode = "k" })
  local function mapDots(b, ox, oy, k)
    local of = dots[b]
    if not of then of = {}; dots[b] = of end
    local key = ox .. "|" .. oy .. "|" .. k
    local L = of[key]
    if L then return L end
    L = {}
    of[key] = L
    local pts, step = b.pts, math.max(1, G.NUM_SEGS // 150)
    for i = 1, G.NUM_SEGS, step do
      local p, q = pts[i], pts[(i + step - 1) % G.NUM_SEGS + 1]
      if p and q then
        local n = math.max(1, math.ceil(math.max(math.abs(q.x - p.x), math.abs(q.y - p.y)) * k / 2))
        for j = 0, n - 1 do
          L[#L + 1] = ox + (p.x + (q.x - p.x) * j / n) * k
          L[#L + 1] = oy + (p.y + (q.y - p.y) * j / n) * k
        end
      end
    end
    return L
  end

  function HUD.map(x, y, size)
    local b, pts = mapBox(), G.mapPts
    if b.x0 > 1e8 then return end
    local k = (size - 12) / math.max(b.w, b.h)
    local ox, oy = x + (size - b.w * k) / 2 - b.x0 * k, y + (size - b.h * k) / 2 - b.y0 * k
    -- erst dunkel und breit, dann weiss
    local L, round = mapDots(b, ox, oy, k), gfx.round
    for pass = 1, 2 do
      local r, col = pass == 1 and 3.5 or 2, pass == 1 and KIT.INK or KIT.WHITE
      if gfx.dots then gfx.dots(L, r, col)
      else for i = 1, #L, 2 do round(L[i] - r, L[i + 1] - r, r * 2, r * 2, r, col) end end
    end
    if G.PARTY and G.PARTY.on then G.PARTY.GATE.onMap(function(p) return ox + p.x * k, oy + p.y * k end, 15) end
    for ri = #G.racers, 1, -1 do
      local r = G.racers[ri]
      local p = G.MEADOW.mapPoint(r) or pts[math.floor(r.z / G.SEG_LEN) % G.NUM_SEGS + 1]
      if p then
        local human = r.isPlayer or r.isRemote
        local rad = human and 5 or 3
        KIT.panel(ox + p.x * k - rad, oy + p.y * k - rad, rad * 2, rad * 2, rad, KIT.INK)
        rad = rad - 1
        KIT.panel(ox + p.x * k - rad, oy + p.y * k - rad, rad * 2, rad * 2, rad, human and KIT.SLOT[ri].fill or KIT.SOFT)
      end
    end
  end

  --- Bei sechs und acht Bildern ist fuer die Karte kein Platz: Streckenleiste auf der Trennlinie, links Start, rechts Ziel.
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

  --- Freies Feld: links alle Fahrer nach Rang, rechts die Karte: Dort liegen beim Touch-Spieler Drift und Lenkung darueber.
  --- In schmalen Feldern bleiben von den Namen nur die Koepfe.
  local order = {}
  local function board(x, y, w, h)
    KIT.panel(x, y, w, h, 0, KIT.PANEL)
    local n = #G.racers
    for i = #order, n + 1, -1 do order[i] = nil end
    for i, r in ipairs(G.racers) do order[i] = r end
    table.sort(order, function(a, b) return a.rank < b.rank end)
    local names = w > 180
    local size = math.min(h - 20, w * (w > 250 and 0.52 or names and 0.45 or 0.6))
    HUD.map(x + w - size - 6, y + (h - size) / 2, size)
    local lx, lw, step = x + 8, w - size - 20, math.min(24, (h - 16) / n)
    local top = y + (h - step * n) / 2
    for i, r in ipairs(order) do
      local ry, slot = top + (i - 1) * step, nil
      for s, o in ipairs(G.racers) do if o == r then slot = s end end
      local human = r.isPlayer or r.isRemote
      if human then KIT.panel(lx, ry + 1, lw, step - 2, 6, KIT.SLOT[(slot - 1) % #KIT.SLOT + 1].fill) end
      KIT.title(lx + 6, ry + step / 2 - 5, r.rank .. ".", 9, KIT.WHITE, KIT.INK)
      KIT.head(r.drv, lx + 21, ry + 2, step - 4)
      if names then
        local tx = lx + 21 + step
        KIT.title(tx, ry + step / 2 - 4, KIT.fit(human and G.MP.nameOf(slot) or G.DRIVERS[r.drv].name, 7, lx + lw - 4 - tx), 7, human and KIT.WHITE or KIT.SOFT)
      end
    end
  end

  --- Lage der gemeinsamen Karte und wie viel die Fenster ihr freihalten: Mitte x und y, je Fenster rand
  local function mapSpot(n, side, W)
    local half = MAP / 2 + 3
    if n == 2 and side then return W / 2, G.H - MAP / 2 - 4, { { br = half }, { bl = half } } end
    if n == 2 then return W - MAP / 2 - 6, G.H / 2, { { br = MAP + 6 }, { tr = MAP + 6 } } end
    if n == 4 then return W / 2, G.H / 2, { { br = half }, { bl = half }, { tr = half }, { tl = half } } end
  end

  function HUD.frame(views, cells, W)
    W = W or G.W
    local n, x0 = #views, (G.W - W) / 2                 -- das breite Bild ragt links und rechts gleich weit hinaus
    local mx, my, rand = mapSpot(n, cells == SIDE_BY_SIDE, W)
    local round = W > 660 and 7 or 0                    -- Handys haben runde Ecken
    for i, slot in ipairs(views) do
      local c = cells[i]
      local r = {}
      for _, k in ipairs({ "tl", "tr", "bl", "br" }) do
        local corner = (k == "tl" or k == "bl") and c[1] == 0 or (k == "tr" or k == "br") and c[1] + c[3] > 0.99
        corner = corner and ((k == "tl" or k == "tr") and c[2] == 0 or (k == "bl" or k == "br") and c[2] + c[4] > 0.99)
        r[k] = rand and rand[i][k] or (corner and round or 0)
      end
      HUD.view(G.racers[slot], slot, x0 + c[1] * W, c[2] * G.H, c[3] * W, c[4] * G.H, r)
    end
    if cells.free then
      local c = cells.free
      board(x0 + c[1] * W, c[2] * G.H, c[3] * W, c[4] * G.H)
    elseif mx then HUD.map(x0 + mx - MAP / 2, my - MAP / 2, MAP) else strip(x0 + 4, G.H / 2, W - 8) end
  end

  --- Rechteck eines Fensters auf dem gezeichneten Bild, fuer alles, was danach noch darueber kommt.
  function HUD.cellRect(cells, i, W)
    local c = cells[i]
    return (G.W - W) / 2 + c[1] * W, c[2] * G.H, c[3] * W, c[4] * G.H
  end
end
