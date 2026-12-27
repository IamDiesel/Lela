-- Lola-Kart 3D · Pfotenparty: Der Boden ist Lava
-- Alle huepfen im Wohnzimmer von Moebel zu Moebel. Wackelt eines, geht es gleich unter: manche tauchen wieder auf, die
-- am Rand bleiben weg. Zum Schluss sind vier Moebel uebrig, die immer schneller wackeln. Wer in die Lava tritt, schiesst mit
-- angesengtem Schwanz wieder heraus und verliert eins von drei Leben. Der Letzte gewinnt.
return function(G)
  local PARTY = G.PARTY
  local COLS, ROWS, CELL_W, CELL_H, LEFT, TOP = 5, 3, 30.5, 26, 4, 18
  local LIVES, WALK, JUMP_T, JUMP_H = 3, 44, 0.42, 11
  local REACH, MISS = 27, 21                         -- so weit reicht ein Sprung von Kante zu Kante; so weit geht er ins Leere
  local HOT_T, HOT_H, OUT_T = 1.05, 30, 0.8          -- Flug aus der Lava zurueck, Untergehen beim letzten Leben
  local BODY, INSET = 5, 3.5                         -- Koerper der Katzen, Abstand der Pfoten zur Kante
  local OK, WOBBLE, GONE = 0, 1, 2                   -- Zustand eines Moebels
  local END_AT = 100                                 -- jetzt geht auch das letzte Moebel unter
  local KINDS = { { "sofa", 27, 17 }, { "tisch", 25, 15 }, { "hocker", 17, 16 }, { "kissen", 20, 15 }, { "kiste", 21, 16 },
                  { "buecher", 20, 14 }, { "koffer", 23, 15 }, { "bett", 27, 18 } }

  -- ===== Aufbau =====

  --- Moebel im Raster, leicht verrutscht. ring = Abstand zu den vier Moebeln, die bis zum Schluss bleiben.
  local function furnish(rng)
    local list, kinds = {}, {}
    local cx, cy = rng(1, COLS - 1), rng(1, ROWS - 1)
    for row = 1, ROWS do
      for col = 1, COLS do
        if #kinds == 0 then for i, k in ipairs(KINDS) do table.insert(kinds, rng(1, i), k) end end
        local k = table.remove(kinds)
        local dx, dy = math.max(cx - col, col - cx - 1, 0), math.max(cy - row, row - cy - 1, 0)
        list[#list + 1] = { kind = k[1], w = k[2], h = k[3], ring = dx + dy, mix = rng(), mode = OK, left = 0, k = 1,
          x = LEFT + (col - 0.5) * CELL_W + (rng() - 0.5) * 3, y = TOP + (row - 0.5) * CELL_H + (rng() - 0.5) * 3 }
      end
    end
    return list
  end

  local function new(ctx)
    local rng = PARTY.rng(ctx.seed)
    local st = { t = 0, warm = ctx.warm or 0, rng = rng, p = {}, spots = furnish(rng), nextAt = 3, turn = 0, lastWins = true }
    for i, pl in ipairs(ctx.players) do
      local s = st.spots[(i * 4 - 2) % #st.spots + 1]     -- weit verteilt
      st.p[i] = { drv = pl.drv, on = s, home = s, x = s.x, y = s.y, fx = 1, fy = 0, h = 0, lives = LIVES, hot = 0, out = 0, rest = 0 }
    end
    return st
  end

  -- ===== Moebel =====

  --- Naechster Punkt auf dem Moebel, auf dem man noch sicher steht
  local function stand(s, x, y)
    return G.clamp(x, s.x - s.w / 2 + INSET, s.x + s.w / 2 - INSET), G.clamp(y, s.y - s.h / 2 + INSET, s.y + s.h / 2 - INSET)
  end

  local function under(st, x, y)
    for _, s in ipairs(st.spots) do
      if s.mode ~= GONE and math.abs(x - s.x) < s.w / 2 + 1.5 and math.abs(y - s.y) < s.h / 2 + 1.5 then return s end
    end
  end

  local function isTaken(st, s)
    for _, p in ipairs(st.p) do if p.on == s and not p.doneAt then return true end end
    return false
  end

  --- Zufaelliges heiles Moebel, fuer das rate(s) am groessten ist
  local function choose(st, rate)
    local best, br
    for _, s in ipairs(st.spots) do
      if s.mode == OK then
        local r = rate(s) + st.rng() * 0.9
        if not br or r > br then best, br = s, r end
      end
    end
    return best
  end

  local function warnTime(st) return math.max(0.75, 2.3 - st.t * 0.025) end

  --- Laesst ein Moebel wackeln. forGood = es taucht nicht wieder auf
  local function shake(st, s, forGood)
    if s then s.mode, s.left, s.forGood = WOBBLE, warnTime(st), forGood end
  end

  --- Abwechselnd: ein Moebel am Rand verschwindet fuer immer, dann eines unter jemandes Pfoten auf Zeit.
  local function nextShake(st)
    st.turn = st.turn + 1
    st.nextAt = st.t + math.max(1.25, 2.4 - st.t * 0.018)
    local outer = choose(st, function(s) return s.ring end)
    if st.turn % 2 == 1 and outer and outer.ring > 0 then shake(st, outer, true) return end
    local ok = 0
    for _, s in ipairs(st.spots) do if s.mode == OK then ok = ok + 1 end end
    for _ = 1, (st.t > 70 and 3) or (st.t > 45 and 2) or 1 do
      if ok > 1 then shake(st, choose(st, function(s) return isTaken(st, s) and 0.6 or 0 end)); ok = ok - 1 end      -- eins bleibt immer
    end
  end

  local function moveFurniture(st, dt)
    if st.t >= END_AT then for _, s in ipairs(st.spots) do if s.mode == OK then shake(st, s, true) end end
    elseif st.t >= st.nextAt then nextShake(st) end
    for _, s in ipairs(st.spots) do
      if s.mode ~= OK and s.left > 0 then
        s.left = s.left - dt
        if s.left <= 0 then
          if s.mode == WOBBLE then s.mode, s.left = GONE, s.forGood and 0 or math.max(1.6, 3.2 - st.t * 0.02)
          else s.mode = OK end
        end
      end
    end
  end

  --- Auf- und Abtauchen fuers Bild, auch bei den Mitspielern
  local function float(st, dt)
    for _, s in ipairs(st.spots) do s.k = G.clamp(s.k + (s.mode == GONE and -4 or 4) * dt, 0, 1) end
    for _, p in ipairs(st.p) do if p.lives == 0 then p.out = math.min(1, p.out + dt / OUT_T) end end
  end

  -- ===== Springen =====

  --- Moebel in Richtung (dx, dy), das ein Sprung erreicht
  local function aim(st, p, dx, dy)
    local best, br
    for _, s in ipairs(st.spots) do
      if s ~= p.on and s.mode ~= GONE then
        local vx, vy = s.x - p.x, s.y - p.y
        local d = math.sqrt(vx * vx + vy * vy)
        local ex, ey = stand(s, p.x, p.y)
        local gap = math.sqrt((ex - p.x) ^ 2 + (ey - p.y) ^ 2) - INSET
        local cos = d > 0 and (vx * dx + vy * dy) / d or 0
        if gap < REACH and cos > 0.6 then
          local r = cos - gap * 0.012
          if not br or r > br then best, br = s, r end
        end
      end
    end
    return best
  end

  local function leap(p, x, y, time, high)
    p.jump = { x0 = p.x, y0 = p.y, x1 = x, y1 = y, t = 0, time = time, high = high }
    p.on = nil
  end

  --- In die Lava getreten: Leben weg, mit Schwung zurueck auf ein heiles Moebel
  local function burn(st, i, p)
    PARTY.emit(st, i, "fall")
    p.jump, p.on, p.h = nil, nil, 0
    if st.warm <= 0 then p.lives = p.lives - 1 end
    if p.lives == 0 then PARTY.finishPlayer(st, i, st.t) return end
    p.hot = 1
    local s = choose(st, function(o) return isTaken(st, o) and 0 or 1 end)
    if s then leap(p, s.x, s.y, HOT_T, HOT_H) else leap(p, p.x, p.y, HOT_T, HOT_H) end
  end

  local function fly(st, i, p, dt)
    local j = p.jump
    j.t = math.min(1, j.t + dt / j.time)
    p.x, p.y, p.h = j.x0 + (j.x1 - j.x0) * j.t, j.y0 + (j.y1 - j.y0) * j.t, math.sin(j.t * math.pi) * j.high
    if j.t < 1 then return end
    p.jump, p.h, p.rest = nil, 0, 0.08
    p.on = under(st, p.x, p.y)
    if not p.on then burn(st, i, p) return end
    p.x, p.y = stand(p.on, p.x, p.y)
  end

  local function walk(st, i, p, inp, dt)
    local x, y = inp.x, inp.y
    local len = math.sqrt(x * x + y * y)
    if len > 0.25 then p.fx, p.fy = x / len, y / len end
    if len > 1 then x, y = x / len, y / len end
    p.x, p.y = stand(p.on, p.x + x * WALK * dt, p.y + y * WALK * 0.8 * dt)
    if p.want > 0 and p.rest <= 0 then
      local s = aim(st, p, p.fx, p.fy)
      local ex, ey = p.x + p.fx * MISS, p.y + p.fy * MISS
      if s then ex, ey = stand(s, p.x, p.y); ex, ey = (ex + s.x) / 2, (ey + s.y) / 2 end
      leap(p, ex, ey, JUMP_T, JUMP_H)
      p.want = 0
      PARTY.emit(st, i, "flap")
    end
  end

  --- Zwei auf demselben Moebel stehen nicht ineinander.
  local function spread(st)
    for i, a in ipairs(st.p) do
      for j = i + 1, #st.p do
        local b = st.p[j]
        if a.on and a.on == b.on then
          local dx, dy = b.x - a.x + 0.01 * j, b.y - a.y
          local d = math.sqrt(dx * dx + dy * dy)
          if d < BODY * 1.8 then
            local push = (BODY * 1.8 - d) * 0.12 / d
            a.x, a.y = stand(a.on, a.x - dx * push, a.y - dy * push)
            b.x, b.y = stand(b.on, b.x + dx * push, b.y + dy * push)
          end
        end
      end
    end
  end

  local function endWarmUp(st)
    for _, p in ipairs(st.p) do p.jump, p.on, p.x, p.y, p.h, p.hot, p.want = nil, p.home, p.home.x, p.home.y, 0, 0, 0 end
  end

  local function step(st, inputs, dt)
    if st.warm > 0 then
      st.warm = math.max(0, st.warm - dt)
      if st.warm == 0 then endWarmUp(st) end
    else
      st.t = st.t + dt
      moveFurniture(st, dt)
    end
    local alive, last = 0, nil
    for i, p in ipairs(st.p) do
      if not p.doneAt then
        p.hot, p.rest = math.max(0, p.hot - dt * 0.6), math.max(0, p.rest - dt)
        p.want = inputs[i].press and 0.18 or math.max(0, (p.want or 0) - dt)      -- etwas zu frueh gedrueckt zaehlt auch
        if p.jump then fly(st, i, p, dt)
        elseif p.on.mode == GONE then burn(st, i, p)
        else walk(st, i, p, inputs[i], dt) end
        if not p.doneAt then alive, last = alive + 1, i end
      end
    end
    spread(st)
    float(st, dt)
    if #st.p > 1 and alive == 1 then
      PARTY.emit(st, last, "win"); PARTY.finishPlayer(st, last, st.t + 1)
    end
  end

  -- ===== Computergegner =====

  --- Springt, wenn das eigene Moebel wackelt, nach einer Schrecksekunde und nicht immer auf das beste.
  local function bot(st, i, brain)
    local p = st.p[i]
    if p.doneAt or p.jump or not p.on or st.warm > 0 then brain.scare = nil return nil end
    if p.on.mode ~= WOBBLE then
      brain.scare = nil
      if brain.rng() > 0.0016 then return nil end                     -- ab und zu aus Langeweile
    else
      brain.scare = brain.scare or st.t + (0.25 + brain.rng() * 1.15) * (1.35 - brain.skill)
      if st.t < brain.scare then return nil end
    end
    local best, br
    for _, s in ipairs(st.spots) do
      if s ~= p.on and s.mode ~= GONE then
        local vx, vy = s.x - p.x, s.y - p.y
        local d = math.sqrt(vx * vx + vy * vy)
        if aim(st, p, vx / d, vy / d) == s then
          local r = (s.mode == OK and 1 or 0) - s.ring * 0.15 + brain.rng() * (1.5 - brain.skill)
          if not br or r > br then best, br = { x = vx / d, y = vy / d, a = true }, r end
        end
      end
    end
    return best
  end

  -- ===== Zeichnen =====

  local DRAW = {}
  function DRAW.sofa(pen, c, x, y, w, h)
    pen.round(x, y - 3, w, h * 0.6, 4, c.plushDk); pen.round(x, y + 1, w, h - 1, 4, c.plush)
    pen.round(x + 3.5, y + 3.5, w / 2 - 4, h - 6, 2, c.pink); pen.round(x + w / 2 + 0.5, y + 3.5, w / 2 - 4, h - 6, 2, c.pink)
  end
  function DRAW.tisch(pen, c, x, y, w, h)
    pen.round(x, y, w, h, 2.5, c.wood); pen.round(x + 1.2, y + 1.2, w - 2.4, h - 3.4, 2, c.woodLt)
    pen.round(x + w * 0.25, y + 2.6, w * 0.5, h - 6, 1.5, c.cloth)
  end
  function DRAW.hocker(pen, c, x, y, w, h)
    pen.round(x, y, w, h, h / 2, c.woodDk); pen.round(x + 1, y + 0.6, w - 2, h - 3, h / 2, c.yellow); pen.dot(x + w / 2, y + h / 2 - 1, 1.2, c.orangeDk)
  end
  function DRAW.kissen(pen, c, x, y, w, h)
    pen.round(x, y, w, h, 5, c.clothDk); pen.round(x + 1, y + 0.8, w - 2, h - 3.4, 4.5, c.red)
    pen.dot(x + w / 2, y + h / 2 - 1, 1.3, c.yellow)
  end
  function DRAW.kiste(pen, c, x, y, w, h)
    pen.round(x, y, w, h, 1.5, c.ropeDk); pen.round(x + 1, y + 1, w - 2, h - 4, 1, c.rope)
    pen.round(x + w / 2 - 1.5, y + 1, 3, h - 4, 0, c.cream)
  end
  function DRAW.buecher(pen, c, x, y, w, h)
    pen.round(x, y + 3, w, h - 3, 1, c.green); pen.round(x + 1.5, y + 1, w - 3, h - 5, 1, c.cloud); pen.round(x + 0.5, y, w - 2, h - 5, 1, c.sky)
    pen.round(x + 3, y + 2, 2, h - 9, 0, c.white)
  end
  function DRAW.koffer(pen, c, x, y, w, h)
    pen.round(x + w / 2 - 4, y - 2.5, 8, 5, 2, c.ink)
    pen.round(x, y, w, h, 3, c.orangeDk); pen.round(x + 1, y + 1, w - 2, h - 4, 2.5, c.orange)
    pen.round(x + 4, y + 1, 2, h - 4, 0, c.cream); pen.round(x + w - 6, y + 1, 2, h - 4, 0, c.cream)
  end
  function DRAW.bett(pen, c, x, y, w, h)
    pen.round(x, y, w, h, 2.5, c.woodDk); pen.round(x + 1.2, y + 1, w - 2.4, h - 3.6, 2, c.cloth)
    pen.round(x + 2.4, y + 2.4, 6.5, h - 6.4, 2, c.cloud); pen.round(x + 10, y + 1, w - 11.2, h - 3.6, 2, c.floor)
  end

  local function drawLava(st, pen, c)
    pen.round(pen.left, pen.top, pen.right - pen.left, pen.bottom - pen.top, 0, c.lava)
    local w = pen.right - pen.left
    for n = 0, 25 do                                      -- traege Schlieren und Blasen
      local x = pen.left + (n * 47.3 + st.t * (1.5 + n % 3)) % w
      local y = 12 + (n * 23.7) % (pen.bottom - 12)
      local s = 0.5 + 0.5 * math.sin(st.t * 1.4 + n * 2.1)
      if n % 2 == 0 then pen.round(x - 9, y, 18, 2.4 + s * 1.4, 1.8, c.lavaLt)
      else pen.dot(x, y, 1 + s * 2.4, c.lavaHot); pen.dot(x, y, s * 1.5, c.lava) end
    end
    pen.round(pen.left, pen.top, w, 11 - pen.top, 0, c.wall)            -- Wand mit Tapetenstreifen und Fussleiste
    for x = math.floor(pen.left / 12) * 12, pen.right, 12 do pen.round(x, pen.top, 5, 9 - pen.top, 0, c.wallDk) end
    pen.round(pen.left, 8.5, w, 2.6, 0, c.woodDk)
  end

  local function drawSpot(st, pen, c, s)
    if s.k <= 0.05 then return end
    local shiver = s.mode == WOBBLE and math.sin(st.t * 42 + s.mix * 9) * 1.1 or 0
    local x, y = s.x - s.w / 2 + shiver, s.y - s.h / 2 + (1 - s.k) * 9
    pen.round(x - 2, y + 2, s.w + 4, s.h + 3.5, 5, s.mode == WOBBLE and st.t % 0.24 < 0.12 and c.white or c.lavaHot)
    if s.k < 0.6 then return end                          -- schon untergetaucht, nur noch das Leuchten
    pen.round(x, y + 3, s.w, s.h, 3, c.shadow)
    DRAW[s.kind](pen, c, x, y, s.w, s.h)
  end

  local function drawCat(st, pen, c, n, p)
    local slot = G.KIT.SLOT[(n - 1) % #G.KIT.SLOT + 1]
    if p.lives == 0 then
      if p.out < 1 then pen.head(p.drv, p.x, p.y + p.out * 5, 15 * (1 - p.out * 0.8)); pen.dot(p.x, p.y + 6, 7 * (1 - p.out), c.lavaHot) end
      return
    end
    local y = p.y - p.h
    pen.round(p.x - 5.5, p.y + 1.5, 11, 4, 2, slot.dark); pen.round(p.x - 4.6, p.y + 1.9, 9.2, 2.8, 1.4, slot.fill)
    if p.hot > 0 then                                    -- der Schwanz qualmt
      for k = 1, 4 do
        local f = (st.t * 2.2 + k / 4) % 1
        pen.dot(p.x + math.sin(k * 2.4 + st.t * 6) * 3, y + 5 - f * (p.h > 0 and -12 or 16), 2.6 * (1 - f), k % 2 == 0 and c.lavaHot or c.shadow)
      end
    end
    pen.head(p.drv, p.x, y - 4.5, 15)
    PARTY.tag(st, pen, n, p.x, y - 12.5)
    for l = 1, p.lives do pen.dot(p.x + (l - (p.lives + 1) / 2) * 3.8, p.y + 8, 1.3, c.white) end
  end

  local function draw(st, pen)
    local c = PARTY.colors()
    if not c.lava then c.lava, c.lavaLt, c.lavaHot = gfx.rgb(226, 74, 28), gfx.rgb(246, 124, 34), gfx.rgb(255, 206, 74) end
    drawLava(st, pen, c)
    for _, s in ipairs(st.spots) do drawSpot(st, pen, c, s) end
    local order = {}
    for n in ipairs(st.p) do order[n] = n end
    table.sort(order, function(a, b) return st.p[a].y < st.p[b].y end)
    for _, n in ipairs(order) do drawCat(st, pen, c, n, st.p[n]) end
    if st.warm > 0 then
      pen.title(80, 1.5, "Probelauf! Es zählt erst in " .. math.ceil(st.warm), 5.5, c.yellow, c.ink, 0.5)
    elseif st.t < 2.5 then pen.title(80, 1.5, "Was wackelt, geht gleich unter!", 5.5, c.yellow, c.ink, 0.5) end
  end

  -- ===== WLAN: je Moebel eine Ziffer, das Auf- und Abtauchen rechnet jeder selbst =====

  local function pack(st)
    local m = {}
    for i, s in ipairs(st.spots) do m[i] = s.mode end
    st.modes = "m" .. table.concat(m)
  end
  local function unpack(st)
    for i, s in ipairs(st.spots) do s.mode = tonumber(st.modes:sub(i + 1, i + 1)) or OK end
  end

  PARTY.addGame({ id = "lava", name = "Der Boden ist Lava", hint = "Spring weg, bevor dein Möbel untergeht!", shared = true, move = true, action = "Springen", warm = 6,
                  sync = { st = { { "warm", 1 }, { "modes" } }, p = { { "x", 1 }, { "y", 1 }, { "h", 1 }, { "lives" }, { "hot", 1 } }, pack = pack, unpack = unpack, follow = float },
                  new = new, step = step, bot = bot, draw = draw })
end
