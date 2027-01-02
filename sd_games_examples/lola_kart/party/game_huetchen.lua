-- Lola-Kart 3D · Pfotenparty: Wo ist die Maus?
-- Huetchenspiel fuer Katzen. Unter einem von vier Kartons sitzt eine Maus, die orange Katze mischt. Danach stehen unter den
-- Kartons die Buchstaben X, Y, A, B, ein Druck waehlt sofort und geheim. Bis die Zeit um ist, darf jeder beliebig oft wechseln, es
-- zaehlt der letzte Wechsel: Wer richtig liegt, bekommt nach dessen Tempo 4, 3, 2, 1 Punkte.
-- Fuenf Runden, die meisten Punkte gewinnen, bei Gleichstand an der Spitze Stechen ums Leckerli (duel.lua).
--
-- Platz 0..3 zaehlt von links, Karton 1..4 ist der, der am Anfang der Runde auf Platz Nummer - 1 stand. Der ganze Mischplan
-- entsteht vor dem ersten Tausch aus Startwert und Runde. Im WLAN sieht deshalb jedes Geraet dasselbe, uebertragen wird nur,
-- wie weit das Mischen ist. Gezeichnet wird in huetchen_view.lua.
return function(G)
  local PARTY = G.PARTY
  local DUEL = PARTY.DUEL
  local sin, cos, pi, abs, min, max, floor = math.sin, math.cos, math.pi, math.abs, math.min, math.max, math.floor
  local N, LAST = 4, 5
  local WARM, SHOW, PICK, WAIT, OPEN, REVEAL, CHEER = 1.3, 2.9, 5, 0.45, 0.75, 4, 5
  local GAP = 0.03                                      -- Pause zwischen zwei Bewegungen
  local POINTS = { 4, 3, 2 }                            -- alle weiteren Richtigen 1
  local SPEED = { 1.35, 1, 0.72 }                       -- Dauer jeder Bewegung nach der Staerke der Computergegner (G.aiDiff)
  -- d = Sekunden fuer einen Tausch nebenan, double = Anteil Doppeltausch, extra = was nebenbei ablenkt, dark = Licht kurz aus
  local ROUNDS = {
    { swaps = 7, d = 0.42, knock = 1 },
    { swaps = 8, d = 0.38, feint = 2, double = 0.2, extra = "falter" },
    { swaps = 8, d = 0.36, cycle = 2, run = 1, feint = 1, double = 0.3, extra = "laser" },
    { swaps = 8, d = 0.34, cycle = 2, spin = 1, decoy = 1, double = 0.4, dark = true, extra = "falter" },
    { swaps = 10, d = 0.28, cycle = 3, spin = 1, run = 1, decoy = 1, feint = 2, double = 0.5, dark = true, extra = "laser" },
  }
  local BIT = { [0] = 2, 4, 1, 8 }                      -- Knopf X, Y, A, B je Platz (Bits wie in hooks.lua)
  local MOUSE = { LETTERS = { [0] = "X", "Y", "A", "B" }, BIT = BIT, LAST = LAST, PICK = PICK, OPEN = OPEN, N = N }
  PARTY.MOUSE = MOUSE

  -- ===== Mischplan einer Runde =====
  -- mix    Kartons wechseln den Platz, items = { { id, to, z } }, z > 0 laeuft vorn herum: Tausch, Doppeltausch, Karussell
  -- feint  Finte: zwei Kartons laufen los und kehren wieder um
  -- spin   alle Kartons drehen sich gemeinsam um die Tischmitte
  -- run    die Maus flitzt sichtbar von Karton a zu Karton b daneben
  -- decoy  eine Aufziehmaus flitzt von a nach b, die echte Maus bleibt, wo sie ist
  -- knock  ein leerer Karton am Rand wird vom Tisch gestossen

  local function makePlan(seed, round, level)
    local r = PARTY.rng(seed + round * 7919)
    for _ = 1, 3 do r() end                             -- bei kleinen Startwerten sind die ersten Zahlen immer klein
    local c, f = ROUNDS[round], SPEED[level] or 1
    local at, gone, moves = { 0, 1, 2, 3 }, {}, {}
    local start = r(1, N)
    local mouse, t, last = start, 0.3, nil
    local function one(l) return l[r(1, #l)] end
    local function side() return r() < 0.5 and 1 or -1 end
    local function by(slot) for id = 1, N do if at[id] == slot then return id end end end
    local function far(a, b) return abs(at[a] - at[b]) end
    local function pickIds(ok) local out = {} for id = 1, N do if not gone[id] and (not ok or ok(id)) then out[#out + 1] = id end end return out end
    local function dur(way) return c.d * f * (1 + 0.16 * (way - 1)) end
    local function swap(a, b, z) return { { id = a, to = at[b], z = z }, { id = b, to = at[a], z = -z } } end
    local function mix(items, way, when)
      local d = dur(way)
      moves[#moves + 1] = { kind = "mix", items = items, t = when, d = d }
      for _, q in ipairs(items) do at[q.id] = q.to end
      return d
    end
    --- Zwei Kartons, oft der mit der Maus, nicht zweimal dasselbe Paar
    local function pair()
      local ids = pickIds()
      for try = 1, 99 do
        local a, b = one(ids), one(ids)
        if r() < 0.5 then a = mouse end
        local key = min(a, b) * 10 + max(a, b)
        if a ~= b and (key ~= last or try > 20) then
          last = key
          if r() < 0.5 then return a, b end
          return b, a
        end
      end
    end

    local beats = {}
    for i = 1, c.swaps do beats[i] = "swap" end
    for _, q in ipairs({ { "cycle", 2 }, { "feint", 2 }, { "spin", 4 }, { "run", 4 }, { "decoy", 4 }, { "knock", 3 } }) do
      for _ = 1, c[q[1]] or 0 do table.insert(beats, r(q[2], #beats), q[1]) end
    end

    local DO = {}
    function DO.swap()
      if c.double and #pickIds() == N and r() < c.double then              -- alle vier: nebeneinander oder aussen um die inneren herum
        last = nil
        local a, b
        if r() < 0.5 then
          a, b = swap(by(0), by(1), side() * 0.9), swap(by(2), by(3), side() * 0.9)
          return mix({ a[1], a[2], b[1], b[2] }, 1.6, t)
        end
        a, b = swap(by(0), by(3), side() * 1.5), swap(by(1), by(2), side() * 0.62)
        return mix({ a[1], a[2], b[1], b[2] }, 3, t)
      end
      local a, b = pair()
      return mix(swap(a, b, 1.2), far(a, b), t)
    end
    function DO.cycle()                                 -- zwei ruecken auf, der dritte laeuft hinten oder vorn zurueck
      local l = pickIds()
      table.sort(l, function(a, b) return at[a] < at[b] end)
      if #l == N then table.remove(l, r(1, N)) end
      if r() < 0.5 then l[1], l[3] = l[3], l[1] end
      last = nil
      local z = side() * 1.05
      return mix({ { id = l[1], to = at[l[2]], z = z }, { id = l[2], to = at[l[3]], z = z }, { id = l[3], to = at[l[1]], z = -z } }, 2.2, t)
    end
    function DO.feint()
      local a, b = pair()
      last = nil
      local d = dur(far(a, b)) * 1.15
      moves[#moves + 1] = { kind = "feint", items = swap(a, b, 1.2), t = t, d = d }
      return d
    end
    function DO.spin()
      local d = c.d * f * 2.6
      moves[#moves + 1] = { kind = "spin", dir = side(), t = t, d = d }
      for id = 1, N do at[id] = N - 1 - at[id] end
      last = nil
      return d
    end
    function DO.run()
      local to, d = one(pickIds(function(id) return far(id, mouse) == 1 end)), 0.75 * max(0.8, f)
      moves[#moves + 1] = { kind = "run", a = mouse, b = to, t = t, d = d }
      mouse, last = to, nil
      return d
    end
    function DO.decoy()
      local a, b = mouse, nil
      local l = pickIds(function(id) return id ~= mouse and #pickIds(function(q) return q ~= mouse and far(q, id) == 1 end) > 0 end)
      l[#l + 1] = mouse
      a = one(l)
      if a == mouse then a, b = one(pickIds(function(id) return far(id, mouse) == 1 end)), mouse      -- laeuft zur echten hinein
      else b = one(pickIds(function(id) return id ~= mouse and far(id, a) == 1 end)) end
      local d = 0.75 * max(0.8, f)
      moves[#moves + 1] = { kind = "decoy", a = a, b = b, t = t, d = d }
      return d
    end
    function DO.knock()                                 -- solange der Karton faellt, geht das Mischen weiter
      local a = one(pickIds(function(id) return id ~= mouse and (at[id] == 0 or at[id] == N - 1) end))
      moves[#moves + 1] = { kind = "knock", a = a, t = t, d = 1.7, side = at[a] > 0 and 1 or -1 }
      gone[a] = true
      local when = t
      for _ = 1, 2 do local p, q = pair(); when = when + mix(swap(p, q, 1.2), far(p, q), when) + GAP end
      return max(1.7, when - t)
    end
    for _, b in ipairs(beats) do t = t + DO[b]() + GAP end
    local len = t + 0.1
    local p = { round = round, start = start, moves = moves, len = len, extra = c.extra, slot = at, gone = gone, mouse = mouse, answer = at[mouse] }
    if c.dark then p.dark, p.light = len * 0.45, len * 0.45 + 2.6 end
    return p
  end
  MOUSE.makePlan = makePlan

  local function slotX(s) return (s - (N - 1) / 2) * 1.4 end
  local function unit(k) return min(1, max(0, k)) end
  local function ease(k) k = unit(k) return k * k * (3 - 2 * k) end
  MOUSE.slotX, MOUSE.ease = slotX, ease

  --- Wo steht zur Zeit t welcher Karton, wo ist die Maus? z > 0 = zur Kamera hin
  function MOUSE.look(p, t)
    local at, box = { 0, 1, 2, 3 }, {}
    for id = 1, N do box[id] = { x = 0, y = 0, z = 0, tilt = 0, roll = 0 } end
    local L = { box = box, mouse = p.start, dark = 0 }
    local now = {}
    for _, m in ipairs(p.moves) do
      if t < m.t then break end
      if t < m.t + m.d then now[#now + 1] = m
      elseif m.kind == "mix" then for _, q in ipairs(m.items) do at[q.id] = q.to end
      elseif m.kind == "spin" then for id = 1, N do at[id] = N - 1 - at[id] end
      elseif m.kind == "run" then L.mouse = m.b
      elseif m.kind == "knock" then box[m.a].gone = true end
    end
    for id = 1, N do box[id].x = slotX(at[id]) end
    for _, m in ipairs(now) do
      local k = (t - m.t) / m.d
      if m.items then
        local e = m.kind == "mix" and ease(k) or 0.45 * sin(pi * k) ^ 1.5
        for _, q in ipairs(m.items) do
          local x0, x1 = slotX(at[q.id]), slotX(q.to)
          box[q.id].x, box[q.id].z = x0 + (x1 - x0) * e, q.z * max(0, sin(pi * e)) ^ 0.4
        end
        L.busy, L.focus = true, box[m.items[1].id].x
      elseif m.kind == "spin" then
        local a = pi * ease(k) * m.dir
        for id = 1, N do local b = box[id]; b.x, b.z = b.x * cos(a), b.x * sin(a) * 0.68 end
        L.busy = true
      elseif m.kind == "knock" then
        local b, f = box[m.a], max(0, (k - 0.62) / 0.38)
        L.thief, L.thiefSide, L.thiefX = k, m.side, b.x
        b.x, b.y, b.roll = b.x + m.side * f * 2.6, f < 0.3 and 0 or -((f - 0.3) / 0.7) ^ 2 * 2.2, m.side * f * 2.4
      else
        local a, b, q = box[m.a], box[m.b], unit((k - 0.15) / 0.68)
        local up = ease(k / 0.2) * (1 - ease((k - 0.8) / 0.2))
        a.tilt, b.tilt = up * 0.62, up * 0.62
        local o = { x = a.x + (b.x - a.x) * ease(q), z = sin(pi * q) * 0.95, dir = b.x > a.x and 1 or -1, k = q }
        if m.kind == "run" then L.out, L.mouse = o, q > 0.5 and m.b or m.a else L.toy = o end
        L.busy, L.focus = true, o.x
      end
    end
    if p.dark then L.dark = ease((t - p.dark) / 0.15) * (1 - ease((t - p.light) / 0.25)) end
    return L
  end

  -- ===== Ablauf =====

  local function setMode(st, mode) st.mode, st.mt = mode, 0 end

  local function plan(st)
    local key = st.round * 10 + st.level
    if st.planned ~= key then st.planned, st.plan = key, makePlan(st.seed, st.round, st.level) end
  end

  local function new(ctx)
    local st = { seed = ctx.seed, rng = PARTY.rng(ctx.seed), t = 0, warm = WARM, mode = "show", mt = 0, round = 1, level = G.clamp(G.aiDiff or 2, 1, 3), p = {} }
    for i, q in ipairs(ctx.players) do st.p[i] = { drv = q.drv, pts = 0, gain = 0, sum = 0 } end
    plan(st)
    return st
  end

  local function openSlot(st, s) for id = 1, N do if st.plan.slot[id] == s then return not st.plan.gone[id] end end end

  --- Gedrueckten Knopf in einen Platz uebersetzen; nil = keiner davon oder dort steht kein Karton mehr
  local function slotOf(st, hit) for s = 0, N - 1 do if hit & BIT[s] ~= 0 and openSlot(st, s) then return s end end end

  --- Punkte nach Reihenfolge der Richtigen; im selben Bild gedrueckt = gleich viele
  local function score(st)
    local function frame(p) return floor(p.at * 60 + 0.5) end
    for _, p in ipairs(st.p) do
      p.gain = 0
      if p.pick == st.plan.answer then
        local before = 0
        for _, q in ipairs(st.p) do if q.pick == st.plan.answer and frame(q) < frame(p) then before = before + 1 end end
        p.gain = POINTS[before + 1] or 1
      end
      p.pts, p.sum = p.pts + p.gain, p.sum + (p.pick == st.plan.answer and p.at or PICK)
    end
  end

  --- Sieger, dann Punkte, dann die schnelleren Pfoten
  local function order(st)
    local list = {}
    for i in ipairs(st.p) do list[i] = i end
    table.sort(list, function(a, b)
      if a == b then return false end
      if a == st.win or b == st.win then return a == st.win end
      local p, q = st.p[a], st.p[b]
      if p.pts ~= q.pts then return p.pts > q.pts end
      if p.sum ~= q.sum then return p.sum < q.sum end
      return a < b
    end)
    return list
  end

  local function crown(st, i) st.win = i; setMode(st, "end") end

  local function afterReveal(st)
    for _, p in ipairs(st.p) do p.pick, p.at = nil, nil end
    if st.round < LAST then
      for _, p in ipairs(st.p) do p.gain = 0 end
      st.round = st.round + 1
      plan(st)
      return setMode(st, "show")
    end
    local top, tied = 0, {}
    for _, p in ipairs(st.p) do top = max(top, p.pts) end
    for i, p in ipairs(st.p) do if p.pts == top then tied[#tied + 1] = i end end
    if #tied == 1 then return crown(st, tied[1]) end
    setMode(st, "duel")
    DUEL.start(st, tied)
  end

  --- Klaenge aus dem Ablauf: laeuft auf jedem Geraet selbst, niemand muss sie uebertragen
  local MOVE = { mix = "tick", feint = "tick", spin = "spin", run = "flap", decoy = "flap", knock = "hiss" }
  local function sounds(st)
    local key = st.mode .. st.round
    if key ~= st.soundKey then st.soundKey, st.soundAt = key, -1 end
    local a, b = st.soundAt, st.mt
    st.soundAt = max(a, b)
    local function at(x, name) if a < x and b >= x then PARTY.emit(st, 1, name) end end
    if st.mode == "show" then at(2.28, "bump")
    elseif st.mode == "mix" then
      for _, m in ipairs(st.plan.moves) do
        if m.t > b then break end
        at(m.t, MOVE[m.kind])
        if m.kind == "knock" then at(m.t + m.d * 0.62, "bump") end
      end
    elseif st.mode == "pick" then at(0, "go")
    elseif st.mode == "reveal" then
      local right = false
      for _, p in ipairs(st.p) do right = right or p.gain > 0 end
      at(OPEN, right and "purr" or "fall")
    elseif st.mode == "end" then at(0, "win") end
  end

  local DIN = {}                                        -- Stechen: jeder Knopf gilt
  local function duelInputs(st, inputs)
    for i in ipairs(st.p) do
      local d = DIN[i] or {}
      DIN[i] = d
      d.hit, d.mark = (inputs[i].hit or 0) ~= 0 and 1 or 0, inputs[i].mark
    end
    return DIN
  end

  --- Wann hat der Spieler gedrueckt? Im WLAN zaehlt, wie lange die Buchstaben auf seinem Geraet schon zu sehen waren (MOUSE.mark).
  local function pressedAt(st, input)
    local m = input.mark
    if m and m // 10000 == st.round then return min(st.mt, m % 10000 / 1000) end
    return st.mt
  end

  local function step(st, inputs, dt)
    if st.warm > 0 then st.warm = max(0, st.warm - dt) return end
    st.mt, st.t = st.mt + dt, st.t + dt
    sounds(st)
    if st.mode == "show" then if st.mt >= SHOW then setMode(st, "mix") end
    elseif st.mode == "mix" then if st.mt >= st.plan.len then setMode(st, "pick") end
    elseif st.mode == "pick" then
      for i, p in ipairs(st.p) do
        local hit = inputs[i].hit or 0
        if hit ~= 0 then                                -- derselbe Karton noch einmal aendert nichts, auch nicht die Zeit
          local s, at = slotOf(st, hit), pressedAt(st, inputs[i])
          if s and s ~= p.pick and at <= PICK then p.pick, p.at = s, at; PARTY.emit(st, i, "ok") end
        end
      end
      if st.mt >= PICK + WAIT then score(st); setMode(st, "reveal") end       -- WAIT: so lange darf ein Druck uebers WLAN brauchen
    elseif st.mode == "reveal" then if st.mt >= REVEAL then afterReveal(st) end
    elseif st.mode == "duel" then
      local w = DUEL.step(st, duelInputs(st, inputs), dt)
      if w then crown(st, w) end
    elseif st.mt >= CHEER then                          -- Plaetze als Zeiten eintragen, damit PARTY.ranking sie uebernimmt
      for rk, i in ipairs(order(st)) do PARTY.finishPlayer(st, i, floor(st.t) + rk) end
    end
  end

  -- ===== Computergegner: verlieren die Maus je Runde leichter aus den Augen =====

  local SURE = { 0.85, 0.7, 0.55, 0.45, 0.35 }
  local OUT = {}
  local function bot(st, i, brain)
    if st.mode == "duel" then return DUEL.bot(st, i, brain) end
    if st.mode ~= "pick" or st.p[i].pick or st.warm > 0 then return nil end
    if brain.round ~= st.round then
      local r = brain.rng
      brain.round, brain.at, brain.slot = st.round, 0.9 - brain.skill * 0.5 + r() * 2.5, st.plan.answer
      if r() >= SURE[st.round] + (brain.skill - 0.5) * 0.45 then
        local open = {}
        for s = 0, N - 1 do if openSlot(st, s) then open[#open + 1] = s end end
        brain.slot = open[r(1, #open)]
      end
    end
    if st.mt < brain.at then return nil end
    OUT.k = BIT[brain.slot]
    return OUT
  end

  -- ===== WLAN =====

  local function pack(st) st.sent = st.mt end
  --- Die eigene Uhr laeuft weiter und wird nur sanft nachgestellt, sonst ruckeln die Kartons mit jedem Paket
  local function unpack(st)
    local off = st.sent - st.mt
    if st.mode ~= st.was or abs(off) > 0.2 then st.mt = st.sent else st.mt = st.mt + off * 0.1 end
    st.was = st.mode
    plan(st)
    if st.mode == "duel" then DUEL.unpack(st) end
    for i, p in ipairs(st.p) do
      if p.pick and p.pick ~= p.heard then PARTY.emit(st, i, "ok") end
      p.heard = p.pick
    end
  end
  local function follow(st, dt)
    if st.warm > 0 then st.warm = max(0, st.warm - dt) return end
    st.mt = st.mt + dt
    if st.mode == "duel" then DUEL.follow(st, dt) end
    sounds(st)
  end

  local shown, since, drawn = nil, 0, 0
  --- Beim Zeichnen: Ab jetzt sind die Buchstaben der Runde auf diesem Geraet zu sehen.
  function MOUSE.seen(st, now)
    if st.mode ~= "pick" then shown = nil return end
    if shown ~= st.round then shown, since = st.round, now end
    drawn = now
  end
  --- Fuer das Tastenpaket: Runde und Millisekunden in einer Zahl, nil ausserhalb des Tippens
  function MOUSE.mark(now)
    if not shown or now - drawn > 0.5 then return nil end
    return shown * 10000 + min(9999, floor((now - since) * 1000))
  end

  PARTY.addGame({ id = "huetchen", name = "Wo ist die Maus?", hint = "Lass die Maus nicht aus den Augen!", shared = true, practice = 150,
                  letters = true,                       -- X, Y, A, B gelten so, wie sie auf dem Controller stehen (core/pads.lua, hooks.lua)
                  keysFor = -1, quiet = function(st) return st.mode == "duel" and "duel" or "end" end,
                  buttons = function() return { "Schnapp!" } end,
                  tap = function(t) return MOUSE.tap(t) end,                             -- Touch: direkt auf den Karton
                  sync = { st = { { "warm", 1 }, { "mode" }, { "sent", 2 }, { "round" }, { "level" }, { "win" }, table.unpack(DUEL.ST) },
                           p = { { "pts" }, { "gain" }, { "pick" }, table.unpack(DUEL.P) }, pack = pack, unpack = unpack, follow = follow },
                  new = new, step = step, bot = bot, draw = function(...) return MOUSE.draw(...) end })
end
