-- Lola-Kart 3D · Pfotenparty: Dosenoeffner
-- Ein Zeiger kreist auf dem Dosenrand. Viermal im gruenen Stueck druecken, dann ist die Dose offen. Jeder Treffer
-- dreht die Richtung um und macht den Zeiger schneller; daneben gibt es ein "Klonk" und eine kurze Sperre.
return function(G)
  local PARTY = G.PARTY
  local HITS, LOCK, TAU = 4, 0.5, math.pi * 2
  local CX, CY, R = 80, 54, 33

  local function new(ctx)
    local rng, st = PARTY.rng(ctx.seed), { t = 0, zones = {}, p = {} }
    local at = rng() * TAU
    for n = 1, HITS do
      at = (at + TAU * (0.3 + rng() * 0.4)) % TAU        -- nie direkt neben dem vorigen Stueck
      st.zones[n] = { at = at, half = 0.55 - n * 0.04 }
    end
    for i, pl in ipairs(ctx.players) do st.p[i] = { drv = pl.drv, a = 0, dir = 1, hits = 0, lock = 0, pop = 0 } end
    return st
  end

  local function dist(a, b) return math.abs((a - b + math.pi) % TAU - math.pi) end
  local function speed(p) return 2.4 + p.hits * 0.3 end

  local function step(st, inputs, dt)
    st.t = st.t + dt
    for i, p in ipairs(st.p) do
      p.pop = math.max(0, p.pop - dt * 3)
      if p.doneAt then
        -- Deckel ist offen, nichts mehr zu tun
      elseif p.lock > 0 then
        p.lock = p.lock - dt
      else
        p.a = (p.a + p.dir * speed(p) * dt) % TAU
        if inputs[i].press then
          local z = st.zones[p.hits + 1]
          if dist(p.a, z.at) <= z.half + 0.04 then
            p.hits, p.dir, p.pop = p.hits + 1, -p.dir, 1
            PARTY.emit(st, i, "ok")
            if p.hits == HITS then PARTY.emit(st, i, "win"); PARTY.finishPlayer(st, i, st.t) end
          else
            p.lock = LOCK
            PARTY.emit(st, i, "oops")
          end
        end
      end
    end
  end

  --- Zielt auf die Mitte des Stuecks, je nach Koennen mit Streuung, und laesst manche Runde aus.
  local function bot(st, i, brain)
    local p = st.p[i]
    local z = st.zones[p.hits + 1]
    if not z or p.lock > 0 then return nil end
    local near = dist(p.a, z.at)
    if near > 1.2 then
      brain.off = (brain.rng() - 0.5) * (1.25 - brain.skill) * 0.9
      brain.skip = brain.rng() > 0.45 + brain.skill * 0.5
    end
    return { a = not brain.skip and near < 1.0 and dist(p.a, z.at + (brain.off or 0)) < 0.06 }
  end

  local function draw(st, pen, i)
    local c, p = PARTY.colors(), st.p[i]
    pen.round(pen.left, pen.top, pen.right - pen.left, pen.bottom - pen.top, 0, c.wall)
    for x = math.floor(pen.left / 16) * 16, pen.right, 32 do pen.round(x, pen.top, 16, pen.bottom - pen.top, 0, c.wallDk) end
    local shake = p.lock > 0 and math.sin(st.t * 60) * 1.2 or 0
    local cx = CX + shake
    pen.dot(cx, CY + 5, R + 7, c.tinDk); pen.dot(cx, CY, R + 7, c.tin)
    pen.dot(cx, CY, R - 5, c.tinIn)
    if p.hits >= HITS then
      pen.dot(cx, CY, R - 6, c.fish)
      pen.head(p.drv, cx, CY, 34)
    else
      -- Fischbild auf dem Deckel
      pen.round(cx - 13, CY - 6, 22, 12, 6, c.fish); pen.line(cx + 9, CY, cx + 15, CY - 5, 3, c.fish)
      pen.line(cx + 9, CY, cx + 15, CY + 5, 3, c.fish); pen.dot(cx - 7, CY - 1.5, 1.3, c.ink)
      local z = st.zones[p.hits + 1]
      for n = -6, 6 do
        local a = z.at + z.half * n / 6
        pen.dot(cx + math.cos(a) * R, CY + math.sin(a) * R, 4, c.green)
      end
      local px, py = cx + math.cos(p.a) * R, CY + math.sin(p.a) * R
      pen.dot(px, py, 5.4, c.ink); pen.dot(px, py, 4, p.lock > 0 and c.red or c.yellow)
    end
    if p.lock > 0 then pen.title(80, 6, "Klonk!", 9, c.red, c.white, 0.5) end
    for n = 1, HITS do
      local on = n <= p.hits
      pen.dot(pen.right - 9, 30 + n * 10, on and 3.4 or 2.6, on and c.green or c.tinDk)
    end
  end

  PARTY.addGame({ id = "dose", name = "Dosenöffner", hint = "Viermal im grünen Stück drücken!", gate = true, action = "Drücken",
                  sync = { st = {}, p = { { "a", 2 }, { "hits" }, { "lock", 1 }, { "pop", 1 } },
                           follow = function(st, dt)                      -- zwischen zwei Paketen kreist der Zeiger weiter
                             for _, p in ipairs(st.p) do
                               p.dir, p.pop = p.hits % 2 == 0 and 1 or -1, math.max(0, p.pop - dt * 3)
                               if p.lock > 0 then p.lock = p.lock - dt elseif not p.doneAt then p.a = (p.a + p.dir * speed(p) * dt) % TAU end
                             end
                           end },
                  new = new, step = step, bot = bot, draw = draw })
end
