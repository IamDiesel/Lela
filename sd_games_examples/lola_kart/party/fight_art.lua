-- Lola-Kart 3D · Katzbalgerei: Bilder. Jede Figur hat 18 Einzelbilder (sprites/fight/<fahrer>_<bild>.png), darunter je
-- vier fuer ihre beiden Angriffe. Gezeichnet werden sie von tools/build_fight_sprites.py, das auch fight_frames.lua
-- schreibt. Das Tab5 nimmt dieselben Bilder halb so gross aus sprites/fight_s.
return function(G)
  local PARTY = G.PARTY
  local KIT = G.KIT
  local ART = {}
  PARTY.FIGHTART = ART

  local FRAMES = game.load_module("party/fight_frames.lua")      -- { breite, hoehe, standpunkt x, standpunkt y } in Einheiten
  local SCALE = 0.25                                     -- gedachte Punkte je Einheit: Figur rund 25 hoch
  local store, budget, budgetAt = {}, 0, -1

  -- ===== Bilder laden =====

  --- Bild holen; je Bild der Anzeige werden nur wenige geladen, damit nichts ruckelt. nil = kommt noch, false = fehlt.
  local function sprite(name)
    local s = store[name]
    if s ~= nil then return s end
    local now = game.time()
    if now ~= budgetAt then budget, budgetAt = 4, now end
    if budget <= 0 then return nil end
    budget = budget - 1
    s = gfx.load_sprite("sprites/" .. (PARTY.canHost == false and "fight_s/" or "fight/") .. name .. ".png") or false
    store[name] = s
    return s
  end

  --- Alles wieder freigeben (Party zu Ende oder Rennen beginnt).
  function ART.free()
    for name, s in pairs(store) do if s then gfx.free_sprite(s) end; store[name] = nil end
  end

  local POSES = { "idle1", "idle2", "run1", "run2", "run3", "run4", "jump", "fall", "guard", "hurt", "a1_1", "a1_2", "a1_3", "a1_4", "a2_1", "a2_2", "a2_3", "a2_4" }
  --- Schon vor dem Kampf laden, waehrend alle die Anleitung lesen. field = Partygaeste mit .drv
  function ART.preload(field)
    if next(store) == nil then G.freeRaceSprites() end
    for _, pose in ipairs(POSES) do
      for _, f in ipairs(field) do if sprite(G.stageId(f.drv, G.OUTFIT.skin(f.look)) .. "_" .. pose) == nil then return end end
    end
  end

  -- ===== Figur =====

  --- Bild eines Angriffs: 1 ausholen, 2 und 3 zuschlagen (Wirbel und Serien im Wechsel), 4 auslaufen
  local function strikeFrame(p, a)
    local t = p.at - a.wind
    if t < 0 then return 1 end
    if t < a.act then
      if a.loop then return 2 + math.floor(t * a.loop) % 2 end
      if (a.hits or 1) > 1 then return 2 + math.floor(t / a.act * a.hits) % 2 end
      return 2
    end
    return t < a.act + a.rec * 0.45 and 3 or 4
  end

  local function poseOf(p, a, t, i)
    if p.stun > 0 then return "hurt" end
    if a then return "a" .. p.act .. "_" .. strikeFrame(p, a) end
    if p.guard then return "guard" end
    if not p.ground then return p.rising and "jump" or "fall" end
    if math.abs(p.vx or 0) > 12 then return "run" .. (math.floor(t * 11 + i) % 4 + 1) end
    return math.floor(t * 2.4 + i * 0.37) % 2 == 0 and "idle1" or "idle2"
  end

  --- Zeichnet Bild `pose` mit den Fuessen auf (x, y). false, wenn es noch nicht geladen ist.
  local function figure(pen, id, pose, x, y, left)
    local f, img = FRAMES[id .. "_" .. pose], sprite(id .. "_" .. pose)
    if not f or not img then return false end
    local side = left and -1 or 1
    return pen.image(img, x + side * (f[1] / 2 - f[3]) * SCALE, y + (f[2] / 2 - f[4]) * SCALE, f[1] * SCALE, left)
  end

  local function thing(pen, name, x, y, size, flip) local s = sprite("x_" .. name); if s then pen.image(s, x, y, size, flip) end end

  --- Teamfarbe von Spieler i, nil wenn jeder fuer sich kaempft
  local function teamCol(st, i)
    if (st.teams or #st.p) >= #st.p then return nil end
    return G.PARTY.teamColor(st.team[i]).fill
  end

  local function fighter(st, pen, c, i, p, MOVES, K)
    local id, slot = G.stageId(p.drv, p.skin), KIT.SLOT[(i - 1) % #KIT.SLOT + 1]
    local a = p.act > 0 and MOVES.of(p.drv)[p.act] or nil
    local s, x, y = p.dir, p.x, p.y
    if p.y ~= p.seenY then p.rising, p.seenY = p.y < (p.seenY or p.y), p.y end      -- steigt sie oder faellt sie?
    if p.stun > 0 and p.hurt > 0.3 then x = x + math.sin(st.t * 90) * 0.9 end
    if p.ground then
      local ring = teamCol(st, i) or slot.fill             -- im Team zeigt der Ring, wer zusammengehoert
      pen.round(x - 8, y - 1.2, 16, 3.6, 1.8, c.ink, 200); pen.round(x - 7, y - 0.9, 14, 2.6, 1.3, ring, 240)
    end
    if p.safe > 0 and st.t % 0.2 > 0.12 then return end
    local left = s < 0
    if not figure(pen, id, poseOf(p, a, st.t, i), x, y, left) and not figure(pen, id, "idle1", x, y, left) then pen.head(p.drv, x, y - 14, 18) end
    if p.guard then
      for k = -4, 4 do pen.dot(x + s * (13 - k * k * 0.18), y - 12 + k * 2.6, 1.2, k % 2 == 0 and c.white or slot.fill, 220) end
    end
    if p.stun > 0.25 then
      for n = 0, 2 do pen.dot(x + math.cos(st.t * 8 + n * 2.1) * 7, y - 27 + math.sin(st.t * 8 + n * 2.1) * 2, 1.3, c.yellow) end
    end
    if st.warm <= 0 then                       -- Energie ueber dem Kopf
      local w = 16
      pen.round(x - w / 2 - 0.6, y - 32, w + 1.2, 3, 1.4, c.ink)
      local hp = math.max(0, p.hp) / K.HP
      if hp > 0 then pen.round(x - w / 2, y - 31.5, w * hp, 2, 1, hp > 0.5 and c.green or hp > 0.25 and c.yellow or c.red) end
    end
    if st.tags then PARTY.tag(st, pen, i, x, y - 33)
    elseif st.live and i == 1 then                        -- beim Ueben: gelber Pfeil ueber der eigenen Figur
      local bob = math.abs(math.sin(st.t * 5)) * 2.5
      for n = 0, 3 do pen.round(x - 3.6 + n, y - 38 - bob + n, 7.2 - n * 2, 1.2, 0.3, c.yellow) end
    end
  end

  --- Comic-Sprechblase mit Zacken: das Wort des Treffers
  local function bang(pen, c, x, y, word, t, slot)
    local r = 5 + math.min(1, t * 8) * 2.5
    for k = 0, 9 do
      local a = k * 0.628
      pen.line(x, y, x + math.cos(a) * (r + 5) * 1.35, y + math.sin(a) * (r + 1.5) * 0.8, 3, c.ink)
    end
    for k = 0, 9 do
      local a = k * 0.628
      pen.line(x, y, x + math.cos(a) * (r + 4) * 1.35, y + math.sin(a) * (r + 0.8) * 0.8, 2.2, c.yellow)
    end
    pen.round(x - r * 1.2, y - r * 0.55, r * 2.4, r * 1.1, r * 0.5, c.yellow)
    if word and word ~= "" then pen.title(x, y - 2.3, word, 4.4, c.white, slot, 0.5) end
  end

  -- ===== Arena =====

  local function arena(st, pen, c, floor, K)
    pen.round(pen.left, pen.top, pen.right - pen.left, pen.bottom - pen.top, 0, c.wall)
    for y = math.floor(pen.top / 9) * 9, pen.bottom, 9 do                     -- Rasterpunkte wie im Comicheft, nach unten groesser
      for x = math.floor(pen.left / 9) * 9 + (y // 9 % 2) * 4.5, pen.right, 9 do pen.dot(x, y, 0.8 + math.max(0, y) * 0.018, c.wallDk) end
    end
    for n = -1, 13 do                                                         -- Publikum: Katzenkoepfe im Schatten
      local x, hop = n * 15 - 10, math.abs(math.sin(st.t * 3 + n * 1.3)) * 2
      pen.dot(x, 108 - hop, 8, c.brick, 150); pen.round(x - 7, 97 - hop, 4, 8, 1.5, c.brick, 150); pen.round(x + 3, 97 - hop, 4, 8, 1.5, c.brick, 150)
    end
    for n, f in ipairs(floor) do
      local x, y, w = f[1], f[2], f[3]
      if n == 1 then
        local shake = st.t > K.CRUMBLE_AT - 2 and st.t < K.CRUMBLE_AT + 28 and math.sin(st.t * 50) * 0.35 or 0
        pen.round(x - w * 0.55, y + 6, w * 1.1, 30, 2, c.ropeDk); pen.round(x - w * 0.55 + 1.5, y + 6, w * 1.1 - 3, 30, 1, c.rope)
        for sy = y + 9, y + 24, 5 do pen.round(x - w * 0.55 + 1.5, sy, w * 1.1 - 3, 1.5, 0, c.ropeDk) end
        pen.round(x - w - 1 + shake, y - 1, w * 2 + 2, 9, 4, c.ink); pen.round(x - w + shake, y, w * 2, 7, 3.4, c.plushDk); pen.round(x - w + shake, y, w * 2, 4.6, 2.3, c.plush)
      else
        pen.round(x - w - 0.8, y - 0.8, w * 2 + 1.6, 6.4, 3, c.ink); pen.round(x - w, y, w * 2, 4.8, 2.3, c.matDk); pen.round(x - w, y, w * 2, 3, 1.5, c.pink)
      end
    end
  end

  --- Der Kampf ist etwas weiter weg als die Anzeige: Welt mit `pen`, Leben und Texte mit `hud`.
  function ART.draw(st, hud, floor, MOVES, WORDS, K)
    local c, pen = PARTY.colors(), PARTY.pen(hud.box, 176, 110, -8)
    if st.done then                                       -- entschieden: Jubel, siehe fight_finale.lua
      local f, vw, vh, left, top = PARTY.FINALE.update(st, floor)
      pen = PARTY.pen(hud.box, vw, vh, left, top)
      arena(st, pen, c, f.floor, K)
      return PARTY.FINALE.draw(st, f, pen, hud, c, figure)
    end
    arena(st, pen, c, floor, K)
    for i, p in ipairs(st.p) do if not p.doneAt and p.out <= 0 then fighter(st, pen, c, i, p, MOVES, K) end end
    for _, s in ipairs(st.shots) do
      local art, dir = s.art or s.a.shot.art, s.vx >= 0 and 1 or -1
      for k = 1, 3 do pen.dot(s.x - dir * (4 + k * 3), s.y, 1.6 - k * 0.35, c.white, 200 - k * 40) end
      thing(pen, art, s.x, s.y + math.sin(st.t * 30) * 0.4, ({ ducky = 11, yarn = 10, ball = 9, salmon = 16, lidfly = 14, hat = 14, sock = 11, bug = 11, ring = 13, gust = 15 })[art], dir < 0)
    end
    for i, p in ipairs(st.p) do
      if p.hurt > 0 and p.out <= 0 and not p.doneAt then
        bang(pen, c, p.x + (i % 2 == 0 and 14 or -14), p.y - 32 - i % 3 * 5, WORDS[p.word] or "BLOCK!", 0.45 - p.hurt, KIT.SLOT[(i - 1) % #KIT.SLOT + 1].dark)
      end
    end
    pen = hud
    local n = #st.p                                       -- Leben aller Spieler oben, Teamfarbe als Rand
    local w = math.min(25, 150 / n)
    for i, p in ipairs(st.p) do
      local slot, x = KIT.SLOT[(i - 1) % #KIT.SLOT + 1], 80 + (i - (n + 1) / 2) * w
      local team = teamCol(st, i)
      if team then pen.round(x - w / 2 - 0.4, 0.5, w - 0.2, 13.5, 3.8, team) end
      pen.round(x - w / 2 + 0.5, 1.5, w - 2, 11.5, 3, p.doneAt and p.lives <= 0 and slot.dark or slot.fill)
      pen.head(p.drv, x - w / 2 + 6, 7, 10)
      for l = 1, K.LIVES do pen.dot(x + (l - (K.LIVES + 1) / 2) * 4 + 4.4, 5, 1.6, l <= p.lives and c.white or c.ink) end
      pen.round(x - 1.5, 8.6, w / 2 - 2, 2.4, 1.2, c.ink)
      local left = p.lives > 0 and math.max(0, p.hp) / K.HP or 0
      if left > 0.06 then pen.round(x - 1.5, 8.6, (w / 2 - 2) * left, 2.4, 1.2, c.white) end
    end
    if st.warm > 0 then
      pen.title(80, 17, "Probelauf! Treffer zählen noch nicht", 5.5, c.yellow, c.ink, 0.5)
      pen.title(80, 24, "Gleich geht's los: " .. math.ceil(st.warm), 4.5, c.white, c.ink, 0.5)
    elseif st.t > K.CRUMBLE_AT - 2.5 and st.t < K.CRUMBLE_AT + 0.5 and st.t % 0.4 < 0.25 then
      pen.title(80, 17, "Der Boden bröckelt!", 6, c.white, c.red, 0.5)
    end
  end
end
