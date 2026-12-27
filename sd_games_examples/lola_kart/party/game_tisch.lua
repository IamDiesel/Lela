-- Lola-Kart 3D · Pfotenparty: Vom Tisch schubsen
-- Alle stehen auf einem Tisch. Lenken bewegt, die Taste holt zum Pfotenhieb aus. Katzen haben neun Leben, hier
-- sind es drei: Wer herunterfaellt, plumpst in der Mitte wieder auf den Tisch. Der Letzte gewinnt. Nach und nach werden Stuecke vom Rand abgesaegt, damit keine Runde ewig dauert.
return function(G)
  local PARTY = G.PARTY
  local CX, CY, RX, RY = 80, 54, 62, 36              -- Tischmitte und Halbachsen
  local ACC, DRAG, BODY = 235, 5, 5.6                -- griffig: steht nach einem Augenblick, statt zu rutschen
  local SLIDE = 2.4                                  -- weniger Reibung, solange ein Schubs wirkt
  local HIT_CD, HIT_R, HIT_PUSH = 0.75, 15, 96
  local SHRINK_AT, SHRINK_TO, SHRINK_T = 14, 0.42, 30
  local LIVES, FALL_T, SAFE_T = 3, 0.7, 1.2            -- Leben, Fallzeit, Schonzeit nach dem Zurueckkommen

  local function new(ctx)
    local rng, st = PARTY.rng(ctx.seed), { t = 0, size = 1, warm = ctx.warm or 0, p = {}, lastWins = true }
    local n, turn = #ctx.players, rng() * math.pi * 2
    for i, pl in ipairs(ctx.players) do
      local a = turn + (i - 1) / n * math.pi * 2
      st.p[i] = { drv = pl.drv, x = CX + math.cos(a) * RX * 0.6, y = CY + math.sin(a) * RY * 0.6, vx = 0, vy = 0, fx = -math.cos(a), fy = -math.sin(a), cd = 0.6, swing = 0, stun = 0, lives = LIVES, safe = 0, fall = 0 }
      st.p[i].homeX, st.p[i].homeY = st.p[i].x, st.p[i].y
    end
    return st
  end

  --- Abstand zum Rand: 0 = Mitte, 1 = genau auf der Kante
  local function edge(st, x, y)
    local rx, ry = RX * st.size, RY * st.size             -- gerade Seiten, runde Enden, genau wie gezeichnet
    local dx = math.max(0, math.abs(x - CX) - (rx - ry))
    return math.sqrt(dx * dx + (y - CY) ^ 2) / ry
  end

  --- Steht der Spieler gerade auf dem Tisch?
  local function onTable(p) return not p.doneAt and p.fall <= 0 end

  local function shove(a, b)
    local dx, dy = b.x - a.x, (b.y - a.y) * 1.3
    local d = math.sqrt(dx * dx + dy * dy)
    if d > 0.01 and d < BODY * 2 then
      local nx, ny = dx / d, dy / d
      local push, rel = (BODY * 2 - d) / 2, (a.vx - b.vx) * nx + (a.vy - b.vy) * ny
      a.x, a.y, b.x, b.y = a.x - nx * push, a.y - ny * push, b.x + nx * push, b.y + ny * push
      if rel > 0 then
        a.vx, a.vy, b.vx, b.vy = a.vx - nx * rel, a.vy - ny * rel, b.vx + nx * rel, b.vy + ny * rel
      end
    end
  end

  local function strike(st, i, p)
    p.cd, p.swing = HIT_CD, 1
    PARTY.emit(st, i, "flap")
    if st.warm > 0 then return end
    for j, q in ipairs(st.p) do
      if j ~= i and onTable(q) and q.safe <= 0 then
        local dx, dy = q.x - p.x, q.y - p.y
        local d = math.sqrt(dx * dx + dy * dy)
        if d < HIT_R and (dx * p.fx + dy * p.fy) > d * 0.25 then
          q.vx, q.vy, q.stun, q.by = dx / d * HIT_PUSH, dy / d * HIT_PUSH, 0.28, i
          PARTY.emit(st, j, "oops")
        end
      end
    end
  end

  --- Laufen, rutschen, zuhauen; ix, iy = Richtung -1..1
  local function walk(st, i, p, ix, iy, press, dt)
    local len = math.sqrt(ix * ix + iy * iy)
    if len > 1 then ix, iy, len = ix / len, iy / len, 1 end
    if len > 0.2 then p.fx, p.fy = ix / len, iy / len end
    if p.stun <= 0 then p.vx, p.vy = p.vx + ix * ACC * dt, p.vy + iy * ACC * 0.8 * dt end
    local keep = math.exp(-(p.stun > 0 and SLIDE or DRAG) * dt)
    p.vx, p.vy = p.vx * keep, p.vy * keep
    p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
    if press and p.cd <= 0 then strike(st, i, p) end
  end

  --- Probelauf: Jeder laeuft und haut fuer sich, niemand wird geschubst oder faellt. Danach alle auf Anfang.
  local function warmUp(st, inputs, dt)
    st.warm = math.max(0, st.warm - dt)
    for i, p in ipairs(st.p) do
      p.swing, p.cd = math.max(0, p.swing - dt * 5), math.max(0, p.cd - dt)
      local x, y = p.x, p.y
      walk(st, i, p, inputs[i].x, inputs[i].y, inputs[i].press, dt)
      if edge(st, p.x, p.y) > 0.95 then p.x, p.y, p.vx, p.vy = x, y, 0, 0 end
      if st.warm == 0 then
        p.x, p.y, p.vx, p.vy, p.cd, p.swing = p.homeX, p.homeY, 0, 0, 0.6, 0
        p.fx, p.fy = (CX - p.x) / RX, (CY - p.y) / RY
      end
    end
  end

  local function step(st, inputs, dt)
    if st.warm > 0 then warmUp(st, inputs, dt) return end
    st.t = st.t + dt
    st.size = 1 - (1 - SHRINK_TO) * math.max(0, math.min(1, (st.t - SHRINK_AT) / SHRINK_T))
    for i, p in ipairs(st.p) do
      p.swing, p.cd, p.stun = math.max(0, p.swing - dt * 5), math.max(0, p.cd - dt), math.max(0, p.stun - dt)
      p.safe = math.max(0, p.safe - dt)
      if p.fall > 0 then
        p.fall = math.min(1, p.fall + dt / FALL_T)
        p.x, p.y = p.x + p.vx * dt * 0.5, p.y + p.vy * dt * 0.5
        if p.fall >= 1 and not p.doneAt then        -- plumps, wieder da
          p.fall, p.safe, p.vx, p.vy = 0, SAFE_T, 0, 0
          p.x, p.y = CX + math.cos(i * 1.7) * 9, CY + math.sin(i * 1.7) * 6
        end
      else
        walk(st, i, p, inputs[i].x, inputs[i].y, inputs[i].press, dt)
      end
    end
    for i = 1, #st.p do
      for j = i + 1, #st.p do
        if onTable(st.p[i]) and onTable(st.p[j]) then shove(st.p[i], st.p[j]) end
      end
    end
    local alive, last = 0, nil
    for i, p in ipairs(st.p) do
      if not p.doneAt then
        if p.fall <= 0 and edge(st, p.x, p.y) > 1.03 then
          p.lives, p.fall = p.lives - 1, 0.01
          PARTY.emit(st, i, "fall")
          if p.lives == 0 then PARTY.finishPlayer(st, i, st.t) end
        end
        if not p.doneAt then alive, last = alive + 1, i end
      end
    end
    if #st.p > 1 and alive == 1 then
      PARTY.emit(st, last, "win"); PARTY.finishPlayer(st, last, st.t + 1)
      st.winner = last
    end
  end

  --- Sucht den Naechsten, stellt sich auf die Innenseite und haut zu; am Rand geht es zuerst zur Mitte.
  local function decide(st, i, brain)
    local p, best, bd = st.p[i], nil, 1e9
    if not onTable(p) then return nil end
    for j, q in ipairs(st.p) do
      if j ~= i and onTable(q) and q.safe <= 0 then
        local d = (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2
        if d < bd then best, bd = q, d end
      end
    end
    local danger = edge(st, p.x + p.vx * 0.25, p.y + p.vy * 0.25)
    if danger > 0.62 + brain.skill * 0.12 or not best then
      return { x = (CX - p.x) / 14, y = (CY - p.y) / 10, a = best and bd < 150 and brain.rng() < 0.25 }
    end
    if st.t >= (brain.wander or 0) then
      brain.wander = st.t + 0.5 + brain.rng() * 0.7
      brain.wx, brain.wy = (brain.rng() - 0.5) * (1.4 - brain.skill), (brain.rng() - 0.5) * (1.4 - brain.skill)
    end
    local d = math.sqrt(bd)
    return { x = (best.x - p.x) / d + brain.wx, y = (best.y - p.y) / d + brain.wy,
             a = d < HIT_R - 1 and p.cd <= 0 and brain.rng() < 0.12 + brain.skill * 0.5 }
  end

  --- Denkt nur alle paar Zehntel nach, wie ein Mensch mit Reaktionszeit, und haelt dazwischen seinen Kurs.
  local function bot(st, i, brain)
    if st.warm > 0 then return nil end
    if st.t < (brain.nextAt or 0) then
      if brain.plan then brain.plan.a = false end
      return brain.plan
    end
    brain.nextAt = st.t + (0.5 - brain.skill * 0.4) * (0.7 + brain.rng() * 0.6)
    brain.plan = decide(st, i, brain)
    return brain.plan
  end

  local function draw(st, pen)
    local c = PARTY.colors()
    pen.round(pen.left, pen.top, pen.right - pen.left, pen.bottom - pen.top, 0, c.floor)
    for y = math.floor(pen.top / 14) * 14, pen.bottom, 14 do
      for x = math.floor(pen.left / 28) * 28 + (y // 14 % 2) * 14, pen.right, 28 do pen.round(x, y, 14, 14, 0, c.floorDk) end
    end
    local falling = {}
    for _, p in ipairs(st.p) do if p.fall > 0 and p.fall < 1 then falling[#falling + 1] = p end end
    local rx, ry = RX * st.size, RY * st.size
    for _, p in ipairs(falling) do
      if p.y < CY then pen.head(p.drv, p.x, p.y + p.fall * 14, 16 * (1 - p.fall * 0.8)) end     -- faellt hinter den Tisch
    end
    -- Tisch als gestapelte Rundungen: Schatten, Kante, Platte, Tischdecke
    pen.round(CX - rx, CY - ry + 10, rx * 2, ry * 2, ry, c.shadow, 90)
    pen.round(CX - rx, CY - ry + 5, rx * 2, ry * 2, ry, c.woodDk)
    pen.round(CX - rx, CY - ry, rx * 2, ry * 2, ry, c.wood)
    pen.round(CX - rx + 3, CY - ry + 2.4, rx * 2 - 6, ry * 2 - 5, ry - 2.5, c.woodLt)
    pen.round(CX - rx * 0.55, CY - ry * 0.55, rx * 1.1, ry * 1.1, ry * 0.55, c.clothDk)
    pen.round(CX - rx * 0.55 + 2, CY - ry * 0.55 + 2, rx * 1.1 - 4, ry * 1.1 - 4, ry * 0.55 - 2, c.cloth)
    if st.t > SHRINK_AT - 2 and st.t < SHRINK_AT and st.t % 0.4 < 0.25 then
      pen.title(80, 4, "Der Tisch wird kleiner!", 6, c.white, c.red, 0.5)
    end
    if st.warm > 0 then
      pen.title(80, 3, "Probelauf! Noch passiert nichts", 6, c.yellow, c.ink, 0.5)
      pen.title(80, 11, "Gleich geht's los: " .. math.ceil(st.warm), 4.5, c.white, c.ink, 0.5)
    end
    local order = {}
    for n, p in ipairs(st.p) do if p.fall <= 0 then order[#order + 1] = n end end
    table.sort(order, function(a, b) return st.p[a].y < st.p[b].y end)       -- wer weiter vorn steht, verdeckt
    for _, n in ipairs(order) do
      local p = st.p[n]
      local slot = G.KIT.SLOT[(n - 1) % #G.KIT.SLOT + 1]
      pen.round(p.x - 6.5, p.y + 3, 13, 5, 2.5, slot.dark); pen.round(p.x - 5.5, p.y + 3.6, 11, 3.6, 1.8, slot.fill)
      if p.swing > 0 then
        local r = 7 + (1 - p.swing) * 7
        pen.dot(p.x + p.fx * r, p.y + p.fy * r, 4, c.white); pen.dot(p.x + p.fx * (r + 1), p.y + p.fy * (r + 1), 1.8, c.pink)
      end
      local drop = p.safe > 0.9 and (p.safe - 0.9) / 0.3 * 26 or 0              -- kommt von oben zurueck
      if p.safe <= 0 or st.t % 0.2 < 0.13 then pen.head(p.drv, p.x, p.y - 3 - drop, 16) end
      PARTY.tag(st, pen, n, p.x, p.y - 12 - drop)
      for l = 1, p.lives do pen.dot(p.x + (l - (p.lives + 1) / 2) * 4, p.y + 11, 1.4, c.red) end
    end
    for _, p in ipairs(falling) do
      if p.y >= CY then pen.head(p.drv, p.x, p.y + p.fall * 22, 16 * (1 - p.fall * 0.6)) end
    end
  end

  PARTY.addGame({ id = "tisch", name = "Vom Tisch schubsen", hint = "Lauf und schubs die anderen vom Tisch!", shared = true, move = true, action = "Schubsen", warm = 6,
                  sync = { st = { { "size", 2 }, { "warm", 1 } }, p = { { "x", 1 }, { "y", 1 }, { "fx", 1 }, { "fy", 1 }, { "swing", 1 }, { "lives" }, { "safe", 1 }, { "fall", 1 } } },
                  new = new, step = step, bot = bot, draw = draw })
end
