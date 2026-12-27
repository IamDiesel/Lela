-- Lola-Kart 3D · Pfotenparty: Mathrunner
-- Lola rennt auf Rechentore zu und sammelt Leckerlis: links +5, rechts x2, was ist gerade besser? Hinter dem letzten Tor
-- futtert ein Kater den Weg frei. Je mehr Leckerlis man mitbringt, desto schneller ist er satt. Mit der Taste rennt man schneller.
return function(G)
  local PARTY = G.PARTY
  local ROUNDS, START = 6, 4                         -- Torpaare und Leckerlis am Anfang
  local GAP, FIRST = 1.75, 2.1                       -- Weg zwischen zwei Paaren und bis zum ersten, in Sekunden normalen Laufens
  local SPRINT = 1.55
  local FEED_MIN, FEED_MAX = 0.5, 6.0                -- so lange futtert der Kater: alle Leckerlis, gar keine
  local SIDE_X = 0.62                                -- Laufspur links und rechts der Mitte
  local FAR = 2.4                                    -- so weit voraus sieht man ein Tor

  -- ===== Aufgaben =====

  local OPS = {
    ["+"] = function(v, n) return v + n end,
    ["-"] = function(v, n) return math.max(1, v - n) end,
    ["x"] = function(v, n) return v * n end,
    [":"] = function(v, n) return math.max(1, v // n) end,
  }
  local function apply(op, v) return OPS[op.sign](v, op.n) end

  --- Rechenaufgabe zum Stand v; malnehmen nur, solange die Zahlen klein bleiben
  local function randomOp(rng, good, v)
    local r = rng()
    if good then
      if r < 0.55 or v > 40 then return { sign = "+", n = rng(2, 10 + v // 4) } end
      return { sign = "x", n = (r < 0.9 or v > 15) and 2 or 3 }
    end
    if r < 0.6 then return { sign = "-", n = rng(1, 4 + v // 8) } end
    return { sign = ":", n = 2 }
  end

  --- Hoechster erreichbarer Stand nach allen Paaren
  local function best(pairs_, n, v)
    if n > #pairs_ then return v end
    return math.max(best(pairs_, n + 1, apply(pairs_[n][1], v)), best(pairs_, n + 1, apply(pairs_[n][2], v)))
  end

  --- Torpaare, bei denen es sich lohnt zu rechnen: meist zwei gute Seiten, manchmal eine schlechte. Fuer alle gleich.
  local function makeTasks(rng)
    local list, v = {}, START
    for n = 1, ROUNDS do
      local a, b
      repeat
        a, b = randomOp(rng, true, v), randomOp(rng, rng() < 0.7, v)
        local ra, rb = apply(a, v), apply(b, v)
        local lead = math.abs(ra - rb)
      until lead >= 2 and lead >= math.min(6, v * 0.15) and math.max(ra, rb) > v
      if rng() < 0.5 then a, b = b, a end
      list[n] = { a, b }
      v = math.max(apply(a, v), apply(b, v))
    end
    return list
  end

  local function gateAt(n) return FIRST + (n - 1) * GAP end
  local HOME = gateAt(ROUNDS) + 1.1                  -- hier sitzt der Kater

  local function new(ctx)
    local st = { t = 0, tasks = makeTasks(PARTY.rng(ctx.seed)), p = {} }
    st.best = best(st.tasks, 1, START)
    for i, pl in ipairs(ctx.players) do
      st.p[i] = { drv = pl.drv, z = 0, side = -1, lane = -1, n = START, passed = 0, eat = 0, pop = 0 }
    end
    return st
  end

  -- ===== Laufen =====

  local function feedTime(st, p) return FEED_MIN + (FEED_MAX - FEED_MIN) * (1 - math.min(1, p.n / st.best)) end

  local function pass(st, i, p)
    local task = st.tasks[p.passed + 1]
    local mine, other = task[p.side < 0 and 1 or 2], task[p.side < 0 and 2 or 1]
    local good = apply(mine, p.n) >= apply(other, p.n)
    p.gain = apply(mine, p.n) - p.n
    p.n, p.passed, p.pop = p.n + p.gain, p.passed + 1, 1
    PARTY.emit(st, i, good and "ok" or "oops")
  end

  --- Figur gleitet auf ihre Spur, Zahl huepft zurueck; auch bei den Mitspielern
  local function glide(st, dt)
    for _, p in ipairs(st.p) do
      p.lane = p.lane + (p.side - p.lane) * math.min(1, dt * 13)
      p.pop = math.max(0, p.pop - dt * 2.2)
    end
  end

  local function step(st, inputs, dt)
    st.t = st.t + dt
    for i, p in ipairs(st.p) do
      if not p.doneAt then
        local inp = inputs[i]
        if inp.x < -0.3 then p.side = -1 elseif inp.x > 0.3 then p.side = 1 end
        if p.z < HOME then
          p.z = math.min(HOME, p.z + (inp.a and SPRINT or 1) * dt)
          if p.passed < ROUNDS and p.z >= gateAt(p.passed + 1) then pass(st, i, p) end
        else
          p.eat = math.min(1, p.eat + dt / feedTime(st, p))
          if p.eat >= 1 then PARTY.emit(st, i, "win"); PARTY.finishPlayer(st, i, st.t) end
        end
      end
    end
    glide(st, dt)
  end

  --- Rechnet je Paar einmal, irrt sich manchmal und braucht einen Moment.
  local function bot(st, i, brain)
    local p = st.p[i]
    local task = st.tasks[p.passed + 1]
    if not task then return { a = true } end
    if brain.at ~= p.passed then
      brain.at, brain.ready = p.passed, st.t + 0.5 + brain.rng() * (1.3 - brain.skill)
      local right = apply(task[2], p.n) > apply(task[1], p.n)
      if brain.rng() > 0.62 + brain.skill * 0.33 then right = not right end
      brain.want = right and 1 or -1
    end
    local known = st.t >= brain.ready
    return { x = known and brain.want or 0, a = known and brain.skill > 0.4 }
  end

  -- ===== Zeichnen =====

  local SKY, ROAD_Y, ROAD_NEAR = 34, 36, 78          -- Horizont, Beginn der Bahn, Hoehe der laufenden Katze

  --- Punkt auf der Bahn: d = Weg voraus, lane = -1..1. Liefert x, y und Groesse (1 = direkt vor der Kamera).
  local function project(d, lane)
    local s = 1 / (1 + math.max(-0.35, d) * 1.7)
    return 80 + lane * SIDE_X * 62 * s, ROAD_Y + (ROAD_NEAR - ROAD_Y) * s, s
  end

  local LOOK = { ["+"] = "green", ["x"] = "blue", ["-"] = "red", [":"] = "orange" }
  local SIGN = { ["+"] = "+", ["-"] = "-", ["x"] = "×", [":"] = ":" }

  local function drawBoard(pen, c, op, x, y, w, h, size)
    pen.round(x - w / 2 - 1, y - 1, w + 2, h + 2, 4, c.white)
    pen.round(x - w / 2, y, w, h, 3.4, c[LOOK[op.sign]])
    pen.title(x, y + (h - size) / 2, SIGN[op.sign] .. op.n, size, c.white, c.ink, 0.5)
  end

  local function drawTrack(st, pen, c, p)
    local w = pen.right - pen.left
    pen.round(pen.left, pen.top, w, SKY - pen.top + 3, 0, c.sky)
    for n = 0, 4 do pen.round(pen.left + (n * 57 + 9) % w, 20 + n % 3 * 4, 22, 6, 3, c.cloud) end
    pen.round(pen.left, SKY, w, pen.bottom - SKY, 0, c.grass)
    for y = SKY, pen.bottom, 1.3 do                       -- Bahn: nach vorn breiter, Streifen laufen auf einen zu
      local s = (y - ROAD_Y) / (ROAD_NEAR - ROAD_Y)
      local half = 6 + math.max(0, s) * 62
      local d = s > 0.05 and (1 / s - 1) / 1.7 or 9
      pen.round(80 - half - 2, y, half * 2 + 4, 1.6, 0, c.white)
      pen.round(80 - half, y, half * 2, 1.6, 0, (d + p.z) * 3 % 2 < 1 and c.woodLt or c.rope)
    end
  end

  local function drawGuard(st, pen, c, p)
    local x, y, s = project(HOME + 0.25 - p.z, 0)
    if s < 0.2 then return end
    local fat = 1 + p.eat * 0.7
    local r = 17 * s * fat
    pen.round(x - r * 1.25, y - r * 0.4, r * 2.5, r * 1.1, r * 0.5, c.orangeDk)
    pen.round(x - r, y - r * 1.5, r * 2, r * 1.9, r * 0.9, c.orange)
    pen.round(x - r * 0.6, y - r * 1.05, r * 1.2, r * 1.3, r * 0.6, c.cream)
    local hy, hr = y - r * 1.5 - 7 * s, 11 * s
    for e = -1, 1, 2 do pen.round(x + e * hr * 0.65 - hr * 0.3, hy - hr * 1.25, hr * 0.6, hr * 0.8, hr * 0.2, c.orangeDk) end
    pen.dot(x, hy, hr, c.orange)
    local chew = p.eat > 0 and p.eat < 1 and math.abs(math.sin(st.t * 16)) or 0
    for e = -1, 1, 2 do
      if p.eat >= 1 then pen.round(x + e * hr * 0.4 - hr * 0.25, hy - hr * 0.15, hr * 0.5, hr * 0.14, 0.4, c.ink)
      else pen.dot(x + e * hr * 0.4, hy - hr * 0.15, hr * 0.17, c.ink) end
    end
    pen.dot(x, hy + hr * 0.42, hr * (0.16 + chew * 0.26), c.matDk)
    if p.eat > 0 and p.eat < 1 then                      -- Leckerlis fliegen ins Maul
      for k = 1, 5 do
        local f = (st.t * 2.4 + k / 5) % 1
        pen.dot(80 + p.lane * 30 * (1 - f) + (x - 80) * f, 70 + (hy - 66) * f - math.sin(f * math.pi) * 14, 2.2, c.fish)
      end
    end
  end

  local function draw(st, pen, i)
    local c, p = PARTY.colors(), st.p[i]
    if not c.grass then c.grass, c.blue = gfx.rgb(126, 196, 96), gfx.rgb(44, 118, 214) end
    drawTrack(st, pen, c, p)
    drawGuard(st, pen, c, p)
    for n = ROUNDS, p.passed + 1, -1 do                  -- hinten zuerst; das naechste Paar ist immer gross genug zum Lesen
      local d = gateAt(n) - p.z
      if d < FAR then
        for e = 1, 2 do
          local x, y, s = project(d, e == 1 and -1 or 1)
          local size = n == p.passed + 1 and math.max(0.76, s) or s
          if n == p.passed + 1 then x = 80 + (e == 1 and -1 or 1) * math.max(27, math.abs(x - 80)) end
          drawBoard(pen, c, st.tasks[n][e], x, y - 30 * size, 40 * size, 25 * size, 16 * size)
          pen.round(x - 19 * size, y - 5 * size, 2.5 * size, 7 * size, 1, c.white); pen.round(x + 16.5 * size, y - 5 * size, 2.5 * size, 7 * size, 1, c.white)
        end
      end
    end
    -- Katze mit ihrem Leckerli-Sack
    local x = 80 + p.lane * SIDE_X * 62
    if p.z >= HOME then x = 80 + p.lane * 30 end
    local run = p.z < HOME and math.abs(math.sin(st.t * 13)) * 3 or 0
    pen.round(x - 8, 86, 16, 4, 2, c.shadow, 110)
    for e = -1, 1, 2 do pen.dot(x + e * 4, 86 - math.max(0, math.sin(st.t * 13 + e * 1.6)) * 3, 2.4, c.white) end
    pen.head(p.drv, x, 74 - run, 26)
    -- Zaehler: springt, wenn sich etwas aendert
    local big = 9 + p.pop * 4
    local left = p.eat > 0 and math.max(0, math.ceil(p.n * (1 - p.eat))) or p.n
    pen.round(80 - 25, 2, 50, 14, 7, c.ink)
    pen.dot(80 - 16, 9, 4, c.fish); pen.dot(80 - 14.6, 7.8, 1.2, c.cream)
    pen.title(80 + 4, 9 - big / 2, tostring(left), big, c.yellow, nil, 0.5)
    if p.pop > 0 and p.gain and p.gain ~= 0 then
      pen.title(x, 58 - (1 - p.pop) * 14, (p.gain > 0 and "+" or "") .. p.gain, 8, p.gain > 0 and c.yellow or c.white, p.gain > 0 and c.ink or c.red, 0.5)
    end
    if p.z >= HOME and not p.doneAt then pen.title(80, 18, "Fütter ihn satt!", 6, c.white, c.ink, 0.5)
    elseif p.doneAt and not p.timedOut then pen.title(80, 18, p.n >= st.best and "Perfekt gerechnet!" or "Satt! Weiter geht's!", 7, c.yellow, c.ink, 0.5) end
  end

  PARTY.addGame({ id = "mathe", name = "Mathrunner", hint = "Lauf durch die Seite, die mehr Leckerlis bringt!", action = "Rennen", move = true, gate = true,
                  sync = { st = {}, p = { { "z", 2 }, { "side" }, { "n" }, { "passed" }, { "eat", 2 }, { "gain" } }, follow = function(st, dt)
                    for _, p in ipairs(st.p) do if not p.doneAt and p.z < HOME then p.z = p.z + dt end end
                    glide(st, dt)
                  end },
                  new = new, step = step, bot = bot, draw = draw })
end
