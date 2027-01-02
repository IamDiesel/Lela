-- Lola-Kart 3D · Pfotenparty: Katzenstrand
-- Jeder ueberquert seine Bahn durch das groesste Katzenklo der Welt. Darunter liegen Katzenminen, die Zahlen sagen, wie viele
-- rundherum liegen (wie bei Minesweeper). Auf offenen Feldern laeuft man, auf ein neues kommt man nur mit dem Huepf-Knopf.
-- Treffer: Die Katze rennt angeekelt fuenf Reihen zurueck, und der Sand deckt alles davor wieder zu. Wer zuerst drueben ist,
-- gewinnt. Bei Zeitablauf: weiteste Reihe, weniger Minen, zuerst dort gewesen, sonst Stechen ums Leckerli (duel.lua).
--
-- Feld k = (Reihe - 1) * 7 + Spalte, Spalte 1..7, Reihe 1..14; Reihe 0 ist der sichere Strandweg, Reihe 15 das Ziel.
-- Gezeichnet wird in strand_view.lua.
return function(G)
  local DUEL = G.PARTY.DUEL
  local PARTY = G.PARTY
  local W, H, N = 7, 14, 98
  local BACK, SHAKE, YUCK, RUN = 5, 1.6, 1.2, 0.11      -- Reihen zurueck; Zittern vor unsicheren Feldern; Ekel; Sekunden je Feld auf der Flucht
  local WALK, DIG, FLAG = 0.19, 0.42, 0.32
  local LIMIT, COUNT, SHOW = 150, 3, 5                   -- Spielzeit, Anzaehlen, Siegerehrung
  local POSE = { "idle", "walk", "hop", "shake", "yuck", "run", "flag", "goal" }
  local NUM = {}
  for i, n in ipairs(POSE) do NUM[n] = i end
  local STRAND = { W = W, H = H, N = N, LIMIT = LIMIT, POSE = POSE, YUCK = YUCK, DIG = DIG }
  PARTY.STRAND = STRAND

  local function at(x, y) return (y - 1) * W + x end
  local NB = {}
  for y = 1, H do
    for x = 1, W do
      local l = {}
      for v = math.max(1, y - 1), math.min(H, y + 1) do
        for u = math.max(1, x - 1), math.min(W, x + 1) do if u ~= x or v ~= y then l[#l + 1] = at(u, v) end end
      end
      NB[at(x, y)] = l
    end
  end

  -- ===== Feld =====

  local function field(rows, flip)
    local f = { mine = {}, num = {} }
    for y = 1, H do for x = 1, W do f.mine[at(flip and W + 1 - x or x, y)] = rows[y] >> (x - 1) & 1 == 1 end end
    for k = 1, N do
      local n = 0
      for _, q in ipairs(NB[k]) do if f.mine[q] then n = n + 1 end end
      f.num[k] = n
    end
    return f
  end

  --- Feld k oeffnen; eine 0 oeffnet ihre Nachbarn mit
  local function open(p, k)
    local todo = { k }
    while #todo > 0 do
      local q = table.remove(todo)
      if not p.seen[q] and not p.f.mine[q] then
        p.seen[q], p.been[q], p.flag[q] = true, true, nil
        if p.f.num[q] == 0 then for _, n in ipairs(NB[q]) do todo[#todo + 1] = n end end
      end
    end
  end

  -- ===== Schliessen aus den Zahlen =====

  local function within(a, b)
    for _, q in ipairs(a) do
      local hit = false
      for _, r in ipairs(b) do if r == q then hit = true break end end
      if not hit then return false end
    end
    return true
  end

  --- Zwei Regeln, die auch Menschen benutzen: eine Zahl fuer sich, zwei Zahlen im Vergleich.
  --- know[k]: 1 = sicher, 2 = Mine. Liefert die Zahl der Schluesse.
  local function deduce(f, seen, know)
    local steps, again = 0, true
    while again do
      again = false
      local C = {}
      for k = 1, N do
        if seen[k] then
          local n, u = f.num[k], {}
          for _, q in ipairs(NB[k]) do
            if not seen[q] then if know[q] == 2 then n = n - 1 elseif not know[q] then u[#u + 1] = q end end
          end
          if #u > 0 then
            if n == 0 or n == #u then
              for _, q in ipairs(u) do know[q] = n > 0 and 2 or 1 end
              steps, again = steps + 1, true
            else C[#C + 1] = { u, n } end
          end
        end
      end
      if not again then
        for _, a in ipairs(C) do
          for _, b in ipairs(C) do
            if a ~= b and #b[1] > #a[1] and within(a[1], b[1]) then
              local d, r = {}, b[2] - a[2]
              for _, q in ipairs(b[1]) do if not within({ q }, a[1]) then d[#d + 1] = q end end
              if r == 0 or r == #d then
                for _, q in ipairs(d) do know[q] = r > 0 and 2 or 1 end
                steps, again = steps + 1, true
                break
              end
            end
          end
          if again then break end
        end
      end
    end
    return steps
  end

  --- Folgt aus den Zahlen zwingend, dass Feld k sicher ist? Sucht eine Verteilung mit einer Mine auf k.
  local function isSure(p, k)
    local f, seen, know = p.f, p.seen, {}
    deduce(f, seen, know)
    if know[k] then return know[k] == 1 end
    local of = {}
    for q = 1, N do
      if seen[q] then
        local u, n = {}, f.num[q]
        for _, r in ipairs(NB[q]) do
          if not seen[r] then if know[r] == 2 then n = n - 1 elseif not know[r] then u[#u + 1] = r end end
        end
        for _, r in ipairs(u) do of[r] = of[r] or {}; of[r][#of[r] + 1] = { u = u, n = n } end
      end
    end
    if not of[k] then return false end
    local val, todo, has, work = {}, { k }, { [k] = true }, 0
    local i = 1
    while todo[i] do                                    -- alle Felder, die ueber Zahlen mit k zusammenhaengen
      for _, c in ipairs(of[todo[i]]) do for _, n in ipairs(c.u) do if not has[n] then has[n] = true; todo[#todo + 1] = n end end end
      i = i + 1
    end
    local function fits(c)
      local m, free = 0, 0
      for _, n in ipairs(c.u) do if val[n] then m = m + val[n] else free = free + 1 end end
      return m <= c.n and m + free >= c.n
    end
    local function try(j)
      if not todo[j] then return true end
      work = work + 1
      if work > 4000 then return true end               -- zu verwickelt: gilt als unsicher
      for v = j == 1 and 1 or 0, 1 do
        local ok = true
        val[todo[j]] = v
        for _, c in ipairs(of[todo[j]]) do if not fits(c) then ok = false break end end
        if ok and try(j + 1) then return true end
      end
      val[todo[j]] = nil
      return false
    end
    return not try(1)
  end

  -- ===== Aufbau =====

  local function new(ctx)
    local rng = PARTY.rng(ctx.seed)
    local st = { t = 0, warm = COUNT, mode = "play", mt = 0, rng = rng, p = {}, seed = ctx.seed }
    local used, pool = {}, PARTY.STRAND_FIELDS
    for i, pl in ipairs(ctx.players) do
      local q
      repeat q = rng(1, #pool) until not used[q]
      used[q] = true
      local p = { drv = pl.drv, f = field(pool[q], rng() < 0.5), cx = 4, cy = 0, x = 4, y = 0, lx = 0, ly = 1, pose = 1, pt = 0, rest = 0,
                  seen = {}, been = {}, flag = {}, boom = {}, best = 0, mines = 0, since = 0, fx = 4, fy = 0, stick = {}, moves = 0 }
      for x = 1, W do open(p, x) end
      st.p[i] = p
    end
    st.goldAt = 1.8 + rng() * 2.6
    return st
  end

  -- ===== Ziehen =====

  local function pose(p, name) p.pose, p.pt = NUM[name], 0 end

  --- Fluchtweg ueber offene Felder, BACK Reihen zurueck
  local AWAY = { { 0, -1 }, { -1, -1 }, { 1, -1 }, { -1, 0 }, { 1, 0 }, { 0, 1 }, { -1, 1 }, { 1, 1 } }
  local function runBack(p)
    local goal = math.max(0, p.cy - BACK)
    local todo, from, i = { { p.cx, p.cy } }, { [p.cy * 8 + p.cx] = 0 }, 1
    while todo[i] do
      local c = todo[i]
      if c[2] == goal then
        local way = {}
        while c do table.insert(way, 1, c); c = c[3] end
        return way
      end
      for _, d in ipairs(AWAY) do
        local u, v = c[1] + d[1], c[2] + d[2]
        if u >= 1 and u <= W and v >= 0 and v <= H and not from[v * 8 + u] and (v == 0 or p.seen[at(u, v)]) then
          from[v * 8 + u] = 1
          todo[#todo + 1] = { u, v, c }
        end
      end
      i = i + 1
    end
    return { { p.cx, p.cy } }
  end

  local function hitMine(st, i, p, k, x, y)
    PARTY.emit(st, i, "fall")
    p.boom[k], p.flag[k], p.mines = true, nil, p.mines + 1
    p.way = runBack(p)
    local stop = p.way[#p.way]
    for q = (math.max(stop[2], 1)) * W + 1, N do p.seen[q] = nil end
    p.cx, p.cy, p.fx, p.fy = stop[1], stop[2], x, y
    p.rest = YUCK + (#p.way - 1) * RUN
    pose(p, "yuck")
  end

  --- Ein Schritt in Richtung (dx, dy). dared = das Zittern ist vorbei
  local function move(st, i, p, dx, dy, dared)
    local x, y = p.cx + dx, p.cy + dy
    if x < 1 or x > W or y < 0 then return false end
    p.lx, p.ly = dx, dy
    if y > H then
      p.fx, p.fy, p.cx, p.cy, p.best, p.since, p.home, p.rest = p.cx, p.cy, x, y, y, st.t, true, 0.3
      pose(p, "goal")
      return true
    end
    local k = y > 0 and at(x, y)
    if k and (p.flag[k] or p.boom[k]) then return false end
    if k and not p.seen[k] and not p.been[k] and not dared and not isSure(p, k) then
      p.dare, p.rest = { dx, dy }, SHAKE
      pose(p, "shake")
      return true
    end
    p.moves = p.moves + 1
    if k and p.f.mine[k] then hitMine(st, i, p, k, x, y) return true end
    p.fx, p.fy, p.cx, p.cy = p.cx, p.cy, x, y
    if k and not p.seen[k] then
      open(p, k)
      p.rest = DIG
      pose(p, "hop")
      PARTY.emit(st, i, "flap")
    else
      p.rest = WALK
      pose(p, "walk")
    end
    if y > p.best then p.best, p.since = y, st.t end
    return true
  end

  local function walkable(p, dx, dy)
    local x, y = p.cx + dx, p.cy + dy
    return x >= 1 and x <= W and y >= 0 and (y == 0 or y > H or p.seen[at(x, y)] or false)
  end

  local function plant(st, i, p)
    local x, y = p.cx + p.lx, p.cy + p.ly
    if x < 1 or x > W or y < 1 or y > H then return end
    local k = at(x, y)
    if p.seen[k] or p.boom[k] then return end
    p.flag[k] = not p.flag[k] or nil
    p.rest = 0.12
    pose(p, "flag")
    PARTY.emit(st, i, "ok")
  end

  -- ===== Steuern =====

  --- Ausschlag in eine von acht Richtungen, vorwaerts = oben
  local function eight(x, y)
    if x * x + y * y < 0.1 then return 0, 0 end
    local a = math.floor(math.atan(-y, x) / (math.pi / 4) + 0.5) * math.pi / 4
    return math.floor(math.cos(a) + 0.5), math.floor(math.sin(a) + 0.5)
  end

  --- Neue Richtung: kurz warten, ob noch eine zweite Taste dazukommt. Loest man eine Diagonale, bleibt der Blick diagonal,
  --- auch wenn die Finger nicht genau gleichzeitig loslassen. Ein kurzer Druck geht nicht verloren.
  local function turn(s, x, y)
    if x == (s.x or 0) and y == (s.y or 0) then return end
    local ox, oy = s.x or 0, s.y or 0
    s.x, s.y = x, y
    if x == 0 and y == 0 then
      if (s.part or 0) > 0 then s.part, s.tapT = 0, 0 end
      return
    end
    local less = ox ~= 0 and oy ~= 0 and (x == 0 or y == 0)
    s.part = less and 0.14 or 0
    if not less then s.tx, s.ty, s.tapT, s.settle = x, y, 0.3, (x ~= 0 and y ~= 0) and 0 or 0.07 end
  end

  local function control(st, i, p, inp, dt)
    local s, hit = p.stick, inp.hit or 0
    for _, n in ipairs({ "tapT", "part", "settle", "hop", "flag" }) do s[n] = math.max(0, (s[n] or 0) - dt) end
    turn(s, eight(inp.x or 0, inp.y or 0))
    if hit & 1 ~= 0 then s.hop = 0.25 end
    if hit & 2 ~= 0 then s.flag = 0.25 end
    if p.rest > 0 then return end
    local x, y = 0, 0
    if s.settle <= 0 or s.hop > 0 or s.flag > 0 then
      if s.tapT > 0 then x, y = s.tx, s.ty elseif s.part <= 0 then x, y = s.x or 0, s.y or 0 end
    end
    if x ~= 0 or y ~= 0 then s.tapT = 0; p.lx, p.ly = x, y end
    if s.flag > 0 then s.flag = 0; plant(st, i, p)
    elseif s.hop > 0 then s.hop = 0; if not move(st, i, p, p.lx, p.ly) then PARTY.emit(st, i, "bump") end
    elseif (x ~= 0 or y ~= 0) and walkable(p, x, y) then move(st, i, p, x, y) end
  end

  -- ===== Ablauf =====

  local function smooth(t) t = G.clamp(t, 0, 1) return t * t * (3 - 2 * t) end

  --- Wo ist die Figur gerade zu sehen, und wohin schaut sie? Mitspieler bekommen den fertigen Ort.
  local function place(p)
    local name, t = POSE[p.pose], p.pt
    if name == "walk" or name == "hop" or name == "goal" then
      local k = smooth(t / (name == "walk" and WALK or name == "hop" and 0.24 or 0.3))
      p.x, p.y = p.fx + (p.cx - p.fx) * k, p.fy + (p.cy - p.fy) * k
      if t >= (name == "walk" and WALK or name == "hop" and DIG + 0.12 or 0.3) then pose(p, "idle") end
    elseif name == "yuck" then                          -- vor Schreck zurueck auf das Feld davor, dann weg
      local a, k = p.way[1], smooth(t / 0.42)
      p.x, p.y = p.fx + (a[1] - p.fx) * k, p.fy + (a[2] - p.fy) * k
      if t >= YUCK then pose(p, "run") end
    elseif name == "run" then
      local n = math.floor(t / RUN)
      local a, b = p.way[n + 1], p.way[n + 2]
      if not b then
        p.x, p.y, p.lx, p.ly, p.way = p.cx, p.cy, 0, 1, nil
        pose(p, "idle")
      else
        local k = t / RUN - n
        p.x, p.y, p.lx, p.ly = a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, b[1] - a[1], b[2] - a[2]
      end
    else
      p.x, p.y = p.cx, p.cy
      if name == "flag" and t >= FLAG or name == "shake" and not p.dare then pose(p, "idle") end
    end
  end

  --- < 0: a liegt vor b (Daniel, 01.01.2027: weiteste Reihe, weniger Minen, zuerst dort gewesen), 0 = ganz gleich
  local function compare(a, b)
    if a.best ~= b.best then return b.best - a.best end
    if a.mines ~= b.mines then return a.mines - b.mines end
    return math.floor((a.since - b.since) * 60 + 0.5)
  end
  local function order(st)
    local list = {}
    for i in ipairs(st.p) do list[i] = i end
    table.sort(list, function(a, b)
      if a == st.win or b == st.win then return a == st.win and b ~= st.win end
      local c = compare(st.p[a], st.p[b])
      if c == 0 then return a < b end
      return c < 0
    end)
    return list
  end
  STRAND.order = order

  local function crown(st, i)
    st.win, st.mode, st.mt = i, "end", 0
    PARTY.emit(st, i, "win")
  end

  --- Zeit um oder jemand drueben: Sieger kueren, bei voelligem Gleichstand Stechen
  local function finish(st)
    local list = order(st)
    local a, b = st.p[list[1]], st.p[list[2]]
    if b and compare(a, b) == 0 then
      local tied = {}
      for i, p in ipairs(st.p) do if compare(p, a) == 0 then tied[#tied + 1] = i end end
      st.mode, st.mt = "duel", 0
      DUEL.start(st, tied)
    else crown(st, list[1]) end
  end

  --- Die Siegerehrung ist vorbei: Plaetze als Zeiten eintragen, damit PARTY.ranking sie uebernimmt
  local function close(st)
    for rk, i in ipairs(order(st)) do PARTY.finishPlayer(st, i, math.floor(st.t) + rk) end
  end

  local function step(st, inputs, dt)
    if st.warm > 0 then
      st.warm = math.max(0, st.warm - dt)
      for i, p in ipairs(st.p) do                       -- umsehen und die erste Richtung waehlen darf man schon
        local x, y = eight(inputs[i].x or 0, inputs[i].y or 0)
        if x ~= 0 or y ~= 0 then p.lx, p.ly = x, y end
        p.pt = p.pt + dt
      end
      return
    end
    st.mt = st.mt + dt
    if st.mode == "duel" then
      for _, p in ipairs(st.p) do p.pt = p.pt + dt end
      local w = DUEL.step(st, inputs, dt)
      if w then crown(st, w) end
      return
    elseif st.mode == "end" then
      for _, p in ipairs(st.p) do p.pt = p.pt + dt end
      if st.mt >= SHOW then close(st) end
      return
    end
    st.t = st.t + dt
    for i, p in ipairs(st.p) do
      p.pt, p.rest = p.pt + dt, math.max(0, p.rest - dt)
      if p.rest <= 0 and p.dare then
        local d = p.dare
        p.dare = nil
        move(st, i, p, d[1], d[2], true)
      end
      control(st, i, p, inputs[i], dt)
      place(p)
      if p.home then finish(st) return end
    end
    if st.t >= LIMIT then finish(st) end
  end

  -- ===== Computergegner =====

  --- Abstand ueber offene Felder von Feld `from` aus (0 und weniger: Strandweg, Spalte + 0)
  local function walk(seen, from)
    local d, q, i = {}, {}, 1
    if type(from) == "table" then
      for x = 1, W do d[x] = math.max(1, math.abs(x - from[1])); q[x] = x end
    else d[from] = 0; q[1] = from end
    while q[i] do
      for _, n in ipairs(NB[q[i]]) do if not d[n] and seen[n] then d[n] = d[q[i]] + 1; q[#q + 1] = n end end
      i = i + 1
    end
    return d
  end

  --- Naechster Schritt des Computers: dx, dy oder nil, solange er ueberlegt
  local function think(st, p, b)
    b.know = b.know or {}
    local know, rng = b.know, b.rng
    for k in pairs(p.boom) do know[k] = 2 end
    local steps = deduce(p.f, p.seen, know)
    if steps > 0 then
      local w = math.min(steps, 4) * (4.6 - 3.8 * b.skill) * (0.7 + rng() * 0.6)
      b.at = st.t + (p.cy > 0 and w or math.min(w, 2 + rng() * 2))      -- am Start nicht ewig gruebeln
      return nil
    end
    local d = walk(p.seen, p.cy > 0 and at(p.cx, p.cy) or { p.cx })
    local best, br
    local function rate(q, c) if not br or c < br then best, br = q, c end end
    for q = 1, N do
      local y = (q - 1) // W + 1
      if p.seen[q] then if y == H and d[q] then rate(q, d[q] * 0.35 - 40) end
      elseif know[q] ~= 2 then
        for _, n in ipairs(NB[q]) do if d[n] then rate(q, d[n] * 0.35 - y + (know[q] == 1 and 0 or 30)) end end    -- raten nur, wenn nichts sicher ist
      end
    end
    if not best then return nil end
    if not p.seen[best] and best ~= b.goal and rng() < 0.12 - b.skill * 0.06 then                                -- verguckt sich
      for _, q in ipairs(NB[best]) do
        if not p.seen[q] and not p.boom[q] then
          for _, n in ipairs(NB[q]) do if d[n] then best = q end end
        end
      end
    end
    b.goal = best
    if p.cy > 0 and best == at(p.cx, p.cy) then return 0, 1 end
    local was = p.seen[best]
    p.seen[best] = true
    local e = walk(p.seen, best)
    p.seen[best] = was
    local gx, gy, gd
    for dy = -1, 1 do
      for dx = -1, 1 do
        local x, y = p.cx + dx, p.cy + dy
        if x >= 1 and x <= W and y >= 1 and y <= H and (dx ~= 0 or dy ~= 0) then
          local v = e[at(x, y)]
          if v and (not gd or v < gd or v == gd and dx == 0) then gx, gy, gd = dx, dy, v end
        end
      end
    end
    if p.cy == 0 and gd and gd > 0 then                 -- auf dem Strandweg erst vor die richtige Spalte
      local bx, bv
      for x = 1, W do if e[x] and (not bv or e[x] + math.abs(x - p.cx) < bv) then bx, bv = x, e[x] + math.abs(x - p.cx) end end
      if math.abs(bx - p.cx) > 1 then return bx > p.cx and 1 or -1, 0 end
    end
    return gx, gy
  end

  local KEEP = {}
  local function bot(st, i, brain)
    local p = st.p[i]
    if p.doneAt or st.warm > 0 then return nil end
    if st.mode == "duel" then return DUEL.bot(st, i, brain) end
    if st.mode ~= "play" or p.rest > 0 then brain.go = nil return nil end
    if not brain.go then
      if st.t < (brain.at or 0) then return nil end
      local dx, dy = think(st, p, brain)
      if not dx then return nil end
      local k = p.cy + dy > 0 and p.cy + dy <= H and at(p.cx + dx, p.cy + dy)
      if k and p.flag[k] then p.flag[k] = nil end
      brain.go = { x = dx, y = -dy, k = walkable(p, dx, dy) and 0 or 1, till = st.t + 0.4 }
    end
    if st.t > brain.go.till then brain.go = nil return nil end       -- klemmt: neu ueberlegen
    return brain.go
  end

  -- ===== WLAN: je Feld vier Zustaende, drei Felder sind ein Zeichen =====

  local ABC = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+-"
  local VAL = {}
  for i = 1, 64 do VAL[ABC:byte(i)] = i - 1 end
  local function pack(st)
    for _, p in ipairs(st.p) do
      local out = {}
      for k = 1, N, 3 do
        local v = 0
        for q = k + 2, k, -1 do v = v * 4 + (p.boom[q] and 3 or p.seen[q] and 1 or p.flag[q] and 2 or 0) end
        out[#out + 1] = ABC:sub(v + 1, v + 1)
      end
      p.cells = "_" .. table.concat(out)
      p.look = (p.ly + 1) * 3 + p.lx + 1
    end
  end
  local function unpack(st)
    if st.mode == "duel" then DUEL.unpack(st) end
    for i, p in ipairs(st.p) do
      if type(p.cells) == "string" and #p.cells > 30 then
        for k = 1, N do
          local v = VAL[p.cells:byte((k - 1) // 3 + 2)] >> ((k - 1) % 3 * 2) & 3
          p.seen[k], p.flag[k], p.boom[k] = v == 1 or nil, v == 2 or nil, v == 3 or nil
        end
      end
      if p.look then p.lx, p.ly = p.look % 3 - 1, p.look // 3 - 1 end
      if p.pose ~= p.posed then
        if p.pose == NUM.yuck then PARTY.emit(st, i, "fall") elseif p.pose == NUM.hop then PARTY.emit(st, i, "flap") end
        p.posed = p.pose
      end
    end
    if st.win and st.cheered ~= st.win then st.cheered = st.win; PARTY.emit(st, st.win, "win") end
  end
  local function follow(st, dt)
    if st.mode == "duel" then DUEL.follow(st, dt) end
    if st.warm > 0 then st.warm, st.t = math.max(0, st.warm - dt), 0 else st.mt = st.mt + dt end
    if st.mode ~= "play" then st.t = st.t - dt end
    for _, p in ipairs(st.p) do p.pt = p.pt + dt end
  end

  PARTY.addGame({ id = "strand", name = "Katzenstrand", hint = "Die Zahlen zeigen, wie viele Katzenminen rundherum liegen!", shared = true, move = true, keys = 2, keysFor = 8, practice = LIMIT + 40, quiet = function(st) return st.mode end,
                  buttons = function(st) return st.mode == "duel" and { "Schnapp!" } or { "Hüpfen", "Fähnchen" } end,
                  sync = { st = { { "warm", 1 }, { "mode" }, { "mt", 2 }, { "win" }, table.unpack(DUEL.ST) },
                           p = { { "x", 2 }, { "y", 2 }, { "best" }, { "mines" }, { "pose" }, { "pt", 2 }, { "look" }, { "cells" }, table.unpack(DUEL.P) }, pack = pack, unpack = unpack, follow = follow },
                  new = new, step = step, bot = bot, draw = function(...) return STRAND.draw(...) end })
end
