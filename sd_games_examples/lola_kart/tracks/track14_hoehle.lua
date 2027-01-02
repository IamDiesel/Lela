-- Lola-Kart 3D · Strecke 14: Hoehlen und Tempelgaenge, erzeugt aus der Bahn
--
-- Um jedes Stueck Bahn mit s.cave liegt ein Ring aus Fels (Umriss: outline). Ringe werden zu einer Roehre verbunden,
-- Rauschen macht sie unregelmaessig, Hallen weiten sie. Weil Breite und Hoehe jedes Rings bekannt sind, stehen auch
-- die Grenzen fuer die Karts genau an der Wand (H.walls).
-- Zweigt ein Gang ab, wird die Halle so breit, dass beide Bahnen darin liegen. Wo sie weit genug auseinander sind,
-- schliesst eine Felswand mit zwei Oeffnungen den Raum ab (fork).
-- Licht: Kristalle, Leuchtpilze, Fackeln und Goldglanz faerben jede Flaeche beim Bau ein (glow). Das kostet beim Fahren
-- nichts und geht auch auf dem Tab5. Auf dem Handy kommen flackernde Lampen dazu (track14_leben.lua).
return function(G, S14, K)
  local H = {}
  local floor, sqrt, sin, cos, abs, min, max, pi = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max, math.pi
  local OX, OZ, T, Z = S14.OX, S14.OZ, K.T, S14.Z
  local full = S14.full
  local LEDGE = 1.9                            -- so weit neben der Fahrbahn beginnt der Fels
  local rings, runs, lights

  function H.trim() rings, runs, H.rings, H.runs, H.things, H.forks, H.stopAt, H.portals, H.mouths = nil, nil, nil, nil, nil, nil, nil, nil, nil end      -- nach dem Bau
  function H.release() rings, runs, lights, H.mouths, H.portals = nil, nil, nil, nil, nil end

  -- Aussehen je Zone: Fels (Tonung), Grundlicht, Textur, Eckigkeit (klein = Tempel), Hoehe, Rauschen
  local LOOK = {
    [Z.FUNKEL] = { rock = { 1.0, 1.02, 1.16 }, amb = { .30, .36, .54 }, tex = T.ROCK, sq = .72, h = 13, noise = 1 },
    [Z.GALERIE] = { rock = { 1.06, .98, .86 }, amb = { .44, .36, .30 }, tex = T.CARVE, sq = .30, h = 16, noise = 0, extra = 3.4 },
    [Z.SCHATZ] = { rock = { 1.08, .98, .80 }, amb = { .50, .40, .26 }, tex = T.STONE, sq = .30, h = 14.5, noise = 0, extra = 9 },
    [Z.GROTTE] = { rock = { 1.04, .96, 1.14 }, amb = { .36, .28, .52 }, tex = T.ROCK, sq = .72, h = 13, noise = 1 },
    [Z.WURZEL] = { rock = { .96, 1.0, .82 }, amb = { .36, .42, .28 }, tex = T.DIRT, sq = .80, h = 11, noise = .8 },
  }
  LOOK[Z.STEG] = LOOK[Z.GROTTE]
  -- Hallen: { x, z, Reichweite, dazu links, dazu rechts, dazu Hoehe }
  local HALLS = { { 176, 148, 46, 1, 17, 17, lake = true }, { -104, 230, 40, 10, 3, 17 }, { -127, 96, 34, 6, 6, 9 }, { -80, -274, 26, 2, 2, 3 } }

  local function sm(a, b, v) local t = max(0, min(1, (v - a) / (b - a))) return t * t * (3 - 2 * t) end
  local function noise(a, b) return .5 + .25 * sin(a * 1.7 + b * 2.3) + .25 * sin(a * .63 - b * 4.1 + 1.7) end        -- 0..1

  -- ===== Licht =====

  --- Lichtquelle: Farbe 0..1.x, Reichweite; kind fuer die Laufzeit (track14_leben.lua)
  local dim
  function H.light(x, y, z, col, r, kind, halo)
    local l = { dim = dim, x = x, y = y, z = z, col = col, r = r, kind = kind, halo = halo or 2 }
    lights[#lights + 1] = l
    return l
  end
  function H.lights() return lights end

  local function glow(x, y, z, amb, rock)
    local lo, hi = full() and 1 or .8, full() and 1.5 or 1.9                 -- Tab5: ohne Lampen im Bild muss die gemalte Farbe alles tragen
    local r, g, b = amb[1] * lo, amb[2] * lo, amb[3] * lo
    for i = 1, #lights do
      local l = lights[i]
      local dx, dy, dz = l.x - x, l.y - y, l.z - z
      local d2 = dx * dx + dy * dy + dz * dz
      if d2 < l.r * l.r then
        local f = 1 - sqrt(d2) / l.r
        f = f * f * hi
        r, g, b = r + l.col[1] * f, g + l.col[2] * f, b + l.col[3] * f
      end
    end
    local top = full() and 235 or 205
    local function q(v, k) return max(10, min(255, top * v * (rock and rock[k] or 1))) end
    return { q(r, 1), q(g, 2), q(b, 3) }
  end
  function H.tint(s)
    local L = LOOK[s.zone] or LOOK[Z.GROTTE]
    return glow(s.wx - OX, s.wy + 2, s.wz - OZ, L.amb, { 1.12, 1.12, 1.12 })
  end

  -- ===== Ringe =====

  --- Umriss von rechts unten ueber die Decke nach links unten: { quer, hoch }
  local function outline(R, n)
    local o = {}
    for k = 0, n do
      local t = pi * k / n
      local c, s = cos(t), sin(t)
      local u, v = (abs(c) ^ R.sq) * (c < 0 and -1 or 1), max(0, s) ^ R.sq
      local lat, hi = u * (u > 0 and R.wr or R.wl), v * R.h
      if R.noise > 0 and k > 0 and k < n then
        local b = R.noise * noise(R.id * .9 + k * 1.3, k * 2.1 + R.seed)
        lat = lat + u * b * 2.6 * min(1, v * 2)
        hi = hi + v * b * 2.4
      end
      if k == 0 or k == n then hi = -.7 end
      o[k + 1] = { lat, hi }
    end
    return o
  end

  local function ringOf(s, i, seed)
    local L = LOOK[s.zone] or LOOK[Z.GROTTE]
    local w = s.hw + LEDGE + (L.extra or 0)
    local x, z = s.wx - OX, s.wz - OZ
    local R = { s = s, id = i, seed = seed, x = x, y = s.kickBase or s.wy, z = z, rx = s.rx, rz = s.rz, wl = w, wr = w, h = L.h, sq = L.sq, noise = L.noise, look = L, zone = s.zone }
    for _, c in ipairs(HALLS) do
      local u = 1 - sm(.35, 1, sqrt((x - c[1]) ^ 2 + (z - c[2]) ^ 2) / c[3])
      if u > 0 and (s.zone == Z.FUNKEL or s.zone == Z.GROTTE or s.zone == Z.WURZEL) then
        R.wl, R.wr, R.h = R.wl + c[4] * u, R.wr + c[5] * u, R.h + c[6] * u
        if c.lake and u > .30 then R.lake = u end
      end
    end
    R.dy = s.wy - R.y                          -- auf einer Schanze hebt sich nur die Bahn
    return R
  end

  local function P(R, lat, hi) return { R.x + R.rx * lat, R.y + hi, R.z + R.rz * lat } end

  --- Punkt der Bahn rs[lo..hi], der in der Querebene von Ring R liegt: Querlage, Index, Kosinus des Winkels
  local function crossing(R, rs, lo, hi)
    local tx, tz = -R.rz, R.rx
    for i = lo, hi - 1 do
      local a, b = rs[i], rs[i + 1]
      local da = (a.wx - OX - R.x) * tx + (a.wz - OZ - R.z) * tz
      local db = (b.wx - OX - R.x) * tx + (b.wz - OZ - R.z) * tz
      if da <= 0 and db > 0 then
        local u = -da / (db - da)
        local x, z = a.wx + (b.wx - a.wx) * u - OX - R.x, a.wz + (b.wz - a.wz) * u - OZ - R.z
        local lat = x * R.rx + z * R.rz
        if abs(lat) < 60 then return lat, i, max(.35, a.tx * tx + a.tz * tz), a.wy + (b.wy - a.wy) * u end
      end
    end
  end

  --- Vor dem Malen: Ringe, Hallen, Abzweige, Lichter, Tore
  function H.plan(segs)
    rings, runs, lights, H.mouths, H.portals, H.forks = {}, {}, {}, {}, {}, {}
    local from
    for i = 1, G.NUM_SEGS + 1 do
      local s = segs[i]
      if s and s.cave then
        from = from or i
        rings[i] = ringOf(s, i, 0)
      elseif from then
        runs[#runs + 1] = { segs = segs, from = from, to = i - 1, rings = rings }
        from = nil
      end
    end
    -- Gaenge, die abzweigen
    local function branch(rt, atEnd)
      local rs, side = rt.segs, rt.side
      local own = {}
      for i = rt.from, rt.to do if rs[i].cave then local R = ringOf(rs[i], i, 5) R.wr, own[i] = rt.hw + LEDGE, R end end          -- rechts liegt die Hauptstrecke, dorthin wird kein Gang weiter
      local a, b = rt.from, rt.to
      while b > a and not rs[b].cave do b = b - 1 end
      -- Abzweig: Ring fuer Ring breiter, bis der Gang frei liegt
      local function open(start, step)
        for n = 0, 40 do
          local i = start + n * step
          local R = rings[i]
          if not R then return nil end
          local lat, j, c = crossing(R, rs, rt.from, rt.to)
          if lat then
            local wb = own[j] and own[j].wl or rt.hw + LEDGE
            wb = wb / c
            local off = -lat                    -- alle Gaenge hier zweigen links ab
            if off - wb > R.s.hw + LEDGE + .9 then
              local f = { i = i, j = j, step = step, lat = lat, wb = wb, rt = rt, R = R }
              f.wide = { x = R.x, y = R.y, z = R.z, rx = R.rx, rz = R.rz, id = R.id, seed = R.seed, look = R.look, noise = R.noise, sq = R.sq, wl = max(R.wl, off + wb), wr = R.wr, h = R.h + 2.5, dy = 0, s = R.s, lake = R.lake }
              H.forks[#H.forks + 1] = f
              R.wl = R.s.hw + LEDGE
              return j
            end
            R.wl, R.h, R.joint = max(R.wl, off + wb + .3), R.h + 2.5 * min(1, n / 6), true
          else R.joint = true end
        end
      end
      local j0 = open(rt.from, 1)
      local j1 = atEnd and open(rt.to, -1) or b
      if j0 and j1 then runs[#runs + 1] = { segs = rs, from = j0 + 1, to = j1, rings = own, rt = rt, tail = atEnd } end
      return own
    end
    branch(S14.opfer, true)
    branch(S14.steg, false)
    H.runs, H.rings = runs, rings
    -- Wo es weit ist, steht ein Gelaender an der Bahn
    for _, r in ipairs(runs) do for i = r.from, r.to do
      local R = r.rings[i]
      if R then R.s.wide = (min(R.wl, R.wr) > R.s.hw + 4.5 or max(R.wl, R.wr) > R.s.hw + 9) or nil end
    end end
    -- Felstore an allen Muendungen { Ring, Richtung nach aussen, Art }
    for _, r in ipairs(runs) do
      local function gate(i, dir, style)
        local R = r.rings[i]
        H.portals[#H.portals + 1] = { R = R, dir = dir, style = style }
        H.mouths[#H.mouths + 1] = { R.x, R.z }
      end
      if not r.rt then
        local za, zb = r.segs[r.from].zone, r.segs[r.to].zone
        gate(r.from, -1, za == Z.FUNKEL and "katze" or za == Z.SCHATZ and "sockel" or "wurzel")
        gate(r.to, 1, zb == Z.GALERIE and "tempel" or zb == Z.GROTTE and "fall" or "wurzel")
      elseif not r.tail then gate(r.to, 1, "fels") end
    end
    H.plant()
  end

  --- Fuer das Gelaende: { x, z, Oberkante, Radius, Boden, bare = kein Berg darueber }
  function H.cover()
    local out = {}
    for _, r in ipairs(runs) do
      for i = r.from, r.to do
        local R = r.rings[i]
        if R then
          local near = min(i - r.from, r.to - i)
          if r.rt and r.tail then near = 9 elseif r.rt then near = r.to - i end
          out[#out + 1] = { R.x + R.rx * (R.wr - R.wl) / 2, R.z + R.rz * (R.wr - R.wl) / 2, R.y + R.h + 4.5, (R.wl + R.wr) / 2 + 2.5, R.y, bare = near < 5 or R.zone == Z.SCHATZ and R.z < 216 }
        end
      end
    end
    return out
  end

  --- Merkt je Segment, wie weit die Felswand links und rechts weg ist (rockL, rockR). Danach richten sich Gelaender und Grenzen.
  function H.rocks()
    for _, r in ipairs(runs) do for i = r.from - 1, r.to + 1 do
      local s = r.segs[i]
      if s and s.cave then
        local l, w = 99, 99
        for k = i - 1, i + 1 do local q = r.rings[k] if q then l, w = min(l, q.wl), min(w, q.wr) end end
        s.rockL, s.rockR = l, w
      end
    end end
    -- Abzweige, solange sie noch durch die Halle der Hauptstrecke fuehren: links die Hallenwand, rechts offen
    for _, r in ipairs(runs) do if r.rt then
      for i = r.rt.from, r.rt.to do
        local s = r.segs[i]
        if s.cave and (i < r.from or r.tail and i > r.to) then s.rockL, s.rockR = r.rings[i] and r.rings[i].wl or 99, 99 end
      end
    end end
  end

  -- ===== Bauen =====

  local function quad(R, a, b, c, d, n, rock)
    local L = R.look
    local x, y, z = (a[1] + c[1]) / 2, (a[2] + c[2]) / 2, (a[3] + c[3]) / 2
    local l = sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2 + (b[3] - a[3]) ^ 2)
    local w = sqrt((d[1] - a[1]) ^ 2 + (d[2] - a[2]) ^ 2 + (d[3] - a[3]) ^ 2)
    if l < .05 and w < .05 then return end
    local tex, solid = L.tex, K.solid
    -- Tab5: nackte Flaeche in der Farbe der Kristalle; nur was aus dem Berg ragt, sieht von aussen wie Fels aus
    if not full() then tex, K.solid = L ~= LOOK[Z.SCHATZ] and max(a[2], b[2], c[2], d[2]) > S14.natur.lie(x, z) - 6 and T.ROCK or nil, false end
    local far = K.maxD
    if not full() and tex and far > 0 then K.maxD = 300 end
    K.quad(a, b, c, d, glow(x, y, z, L.amb, rock or L.rock), tex, max(.3, l / 10), max(.3, w / 10), n)
    K.solid, K.maxD = solid, far
  end

  local function tube(r)
    local step = full() and 2 or 4
    local n = full() and 10 or 6
    local i = r.from
    local A, oa
    if r.first then A, oa = r.first, outline(r.first, n) else A = r.rings[i] oa = outline(A, n) end
    K.flags = 3
    K.maxD = full() and 230 or 135
    while i < r.to do
      local j = min(r.to, i + step)
      for f = i + 1, j - 1 do if r.segs == G.segs and H.stopAt[r.segs][f] then j = f break end end
      local B = r.rings[j]
      local last = r.last and j == r.to
      if last then B = r.last end
      local fork = r.segs == G.segs and H.stopAt[r.segs][j]
      if fork and fork.step > 0 then B = fork.wide end                  -- bis zur Gabelung bleibt die Halle breit
      local ob = outline(B, n)
      local ax, ay, az = (A.x + B.x) / 2, (A.y + B.y) / 2 + 4, (A.z + B.z) / 2
      local L = A.look
      K.solid = true
      for k = 1, n do
        local p, q, s, t = P(A, oa[k][1], oa[k][2]), P(B, ob[k][1], ob[k][2]), P(B, ob[k + 1][1], ob[k + 1][2]), P(A, oa[k + 1][1], oa[k + 1][2])
        local mx, my, mz = (p[1] + s[1]) / 2, (p[2] + s[2]) / 2, (p[3] + s[3]) / 2
        quad(A, p, q, s, t, { ax - mx, ay - my, az - mz })
      end
      -- Boden neben der Bahn, in der Seehalle rechts eine Uferkante und Wasser
      local fl = { 0, 1, 0 }
      if A.lake and B.lake then
        local ra, rb = A.s.hw + 3.4, B.s.hw + 3.4
        quad(A, P(B, -B.wl, -.12), P(B, rb, -.12), P(A, ra, -.12), P(A, -A.wl, -.12), fl)
        quad(A, P(B, rb, -.12), P(B, rb + 2, -4), P(A, ra + 2, -4), P(A, ra, -.12), { A.rx, .4, A.rz })
        K.flags = 1
        K.quad(P(B, rb, -1.7), P(B, B.wr + 1.5, -1.7), P(A, A.wr + 1.5, -1.7), P(A, ra, -1.7), { 150, 230, 255 }, T.POOL, 2, 1, fl)
        K.flags = 3
        quad(A, P(B, rb + 1, -4.6), P(B, B.wr + 1, -4.6), P(A, A.wr + 1, -4.6), P(A, ra + 1, -4.6), fl)
        quad(A, P(B, B.wr, -.7), P(A, A.wr, -.7), P(A, A.wr, -5), P(B, B.wr, -5), { -A.rx, 0, -A.rz })
      else
        quad(A, P(B, -B.wl - .6, -.12), P(B, B.wr + .6, -.12), P(A, A.wr + .6, -.12), P(A, -A.wl - .6, -.12), fl)
        for _, e in ipairs({ { B, B.lake and not A.lake }, { A, A.lake and not B.lake } }) do        -- Stirnseite des Sees
          if e[2] then local R = e[1] quad(R, P(R, R.s.hw + 3.4, 0), P(R, R.wr + 1.5, 0), P(R, R.wr + 1.5, -5), P(R, R.s.hw + 3.4, -5), nil) end
        end
      end
      K.solid = false
      A, oa, i = B, ob, j
      if last then break end
      if fork then                             -- Gabelung: Wand mit zwei Oeffnungen, dahinter die andere Breite
        H.endWall(fork, n)
        A = fork.step < 0 and fork.wide or fork.R
        oa = outline(A, n)
      end
    end
    K.flags, K.maxD = 1, 0
  end

  --- Hoehe des Umrisses o an der Querlage lat
  local function topAt(o, lat)
    for k = 1, #o - 1 do
      local a, b = o[k], o[k + 1]
      if lat <= a[1] and lat >= b[1] and a[1] - b[1] > 1e-6 then return a[2] + (b[2] - a[2]) * (a[1] - lat) / (a[1] - b[1]) end
    end
    return 0
  end

  --- Felswand mit zwei Oeffnungen, dort, wo Bahn und Gang sich trennen
  function H.endWall(f, n)
    local R, wide = f.R, f.wide
    local o = outline(wide, n)
    local main = outline(R, n)
    local B = f.ring
    local small = outline(B, n)
    local off = f.lat
    local function up(lat) return max(topAt(o, lat), 0) end
    K.flags, K.solid = 3, false
    local N = nil
    local function fill(list, shift)
      for k = 1, #list - 1 do
        local a, b = list[k], list[k + 1]
        local la, lb = a[1] + shift, b[1] + shift
        if abs(la - lb) > .02 then
          quad(wide, P(wide, la, max(up(la), a[2])), P(wide, lb, max(up(lb), b[2])), P(wide, lb, b[2]), P(wide, la, a[2]), N)
        end
      end
    end
    fill(main, 0) fill(small, off)
    local l0, l1 = main[#main][1], small[1][1] + off
    -- der Pfeiler zwischen beiden, in Streifen, damit er dem Umriss folgt
    for k = 0, 3 do
      local a, b = l0 + (l1 - l0) * k / 4, l0 + (l1 - l0) * (k + 1) / 4
      quad(wide, P(wide, a, up(a)), P(wide, b, up(b)), P(wide, b, -.7), P(wide, a, -.7), N)
    end
    local e0, e1 = small[#small][1] + off, o[#o][1]
    if e0 - e1 > .05 then quad(wide, P(wide, e0, up(e0)), P(wide, e1, up(e1)), P(wide, e1, -.7), P(wide, e0, -.7), N) end
  end

  --- Scheibe: Mitte, Achsen u und v (Vektoren), n Ecken
  local function disc(c, u, v, n, col, nrm)
    for k = 0, n - 1 do
      local a, b = k * 2 * pi / n, (k + 1) * 2 * pi / n
      local function p(t) return { c[1] + u[1] * cos(t) + v[1] * sin(t), c[2] + u[2] * cos(t) + v[2] * sin(t), c[3] + u[3] * cos(t) + v[3] * sin(t) } end
      K.tri(c, p(a), p(b), col, nrm)
    end
  end
  H.disc = disc

  -- Felstor: { halbe Breite, Hoehe ueber der Oeffnung, Tiefe, Textur, Farbe }
  local GATE = {
    katze = { 25, 15, 34, T.CARVE, { 232, 222, 194 } }, tempel = { 25, 10, 34, T.CARVE, { 236, 224, 192 } }, fall = { 26, 18, 34, T.ROCK, { 214, 206, 190 } },
    wurzel = { 23, 8, 34, T.ROCK, { 196, 186, 150 } }, fels = { 21, 9, 34, T.ROCK, { 214, 206, 190 } },
  }
  local function portal(g)
    local R, dir = g.R, g.dir
    local n = full() and 10 or 6
    local o = outline(R, n)
    local tx, tz = -R.rz, R.rx
    local G1 = GATE[g.style]
    if not G1 then return end                   -- den Sockel der Statue baut track14_bauten.lua
    local W, Hy, D, tex, col = G1[1], R.h + G1[2], G1[3], G1[4], G1[5]
    local function Q(lat, hi, d) return { R.x + R.rx * lat + tx * dir * d, R.y + hi, R.z + R.rz * lat + tz * dir * d } end
    local out = {}
    for k = 0, n do
      local t = pi * k / n
      local c, s = cos(t), sin(t)
      local f = min(W / max(1e-6, abs(c)), Hy / max(1e-6, s))
      out[k + 1] = { c * f, k == 0 and -4 or k == n and -4 or s * f }
    end
    local front = { tx * dir, .05, tz * dir }
    K.maxD = full() and 0 or 300
    for k = 1, n do
      local a, b, c, d = out[k], out[k + 1], o[k + 1], o[k]
      K.quad(Q(a[1], a[2], 0), Q(b[1], b[2], 0), Q(c[1], c[2], 0), Q(d[1], d[2], 0), k % 2 == 0 and col or { col[1] * .93, col[2] * .93, col[3] * .92 }, tex, 1.4, 1, front)
      local mx, my = (a[1] + b[1]) / 2, (a[2] + b[2]) / 2
      K.quad(Q(a[1], a[2], 0), Q(b[1], b[2], 0), Q(b[1], b[2], -D), Q(a[1], a[2], -D), col, tex, 1.4, 2.4, { R.rx * mx, my * 1.2, R.rz * mx })
    end
    -- Vorplatz: deckt die Kacheln ab, die das Tor aus dem Gelaende schneidet
    local ap = full() and 15 or 27
    if g.style ~= "fall" then
      for side = -1, 1, 2 do
        K.quad(Q(side * (R.s.hw - 1), -.25, 0), Q(side * (W + 6), -.35, 0), Q(side * (W + 6), -.6, ap), Q(side * (R.s.hw - 1), -.35, ap), g.style == "tempel" and { 236, 226, 200 } or { 190, 214, 170 }, g.style == "tempel" and T.STONE or T.GRASS, 2, 1.4, { 0, 1, 0 })
      end
    end
    if g.style == "katze" or g.style == "tempel" then
      local up, right = { 0, 1, 0 }, { R.rx, 0, R.rz }
      local flags = K.flags
      for s = -1, 1, 2 do
        -- Ohren
        local a, b, c = Q(s * 23, Hy - 1, .6), Q(s * 7, Hy - 1, .6), Q(s * 19, Hy + 14, .6)
        K.tri(a, b, c, col, front) K.tri(Q(s * 23, Hy - 1, -5), Q(s * 7, Hy - 1, -5), Q(s * 19, Hy + 14, -5), { 150, 142, 118 }, { -front[1], 0, -front[3] })
        K.quad(a, c, Q(s * 19, Hy + 14, -5), Q(s * 23, Hy - 1, -5), { 188, 178, 150 }, nil, 1, 1, { R.rx * s, .4, R.rz * s }) K.quad(b, c, Q(s * 19, Hy + 14, -5), Q(s * 7, Hy - 1, -5), { 200, 190, 160 }, nil, 1, 1, { -R.rx * s, .6, -R.rz * s })
        K.tri(Q(s * 20.6, Hy + .6, 1), Q(s * 10.4, Hy + .6, 1), Q(s * 18.4, Hy + 10.6, 1), { 220, 120, 120 }, front)
        -- Augen leuchten, auch bei Nacht
        local y = R.h + 7.4
        K.flags = 3
        local seg = full() and 14 or 7
        disc(Q(s * 9.5, y, .5), { R.rx * 5, 0, R.rz * 5 }, { 0, 3.6, 0 }, seg, { 40, 60, 52 }, front)
        disc(Q(s * 9.5, y, .8), { R.rx * 4.4, 0, R.rz * 4.4 }, { 0, 3.1, 0 }, seg, g.style == "katze" and { 90, 255, 190 } or { 255, 214, 90 }, front)
        disc(Q(s * 9.5, y, 1.1), { R.rx * .9, 0, R.rz * .9 }, { 0, 2.8, 0 }, 6, { 20, 34, 34 }, front)
        K.flags = flags
        H.eye = H.eye or {}
        local e = Q(s * 9.5, y, 2)
        H.light(e[1], e[2], e[3], { 0, 0, 0 }, 1, "eye", 4).tone = g.style == "katze" and "green" or "gold"
        for w = -1, 1 do                                                                                                      -- Schnurrhaare
          K.quad(Q(s * 5, R.h + 3.4 + w * .9, 1.2), Q(s * 24, R.h + 4 + w * 3.4, 2.4), Q(s * 24, R.h + 3.7 + w * 3.4, 2.4), Q(s * 5, R.h + 2.8 + w * .9, 1.2), { 92, 82, 66 }, nil, 1, 1, front)
        end
      end
      K.tri(Q(-2.4, R.h + 5, 1.2), Q(2.4, R.h + 5, 1.2), Q(0, R.h + 2.6, 1.2), { 214, 104, 108 }, front)
      -- Zaehne rund ums Maul, hoch genug fuer Karts und Kamera
      for k = 1, #o - 1 do
        local a, b = o[k], o[k + 1]
        for h = 0, 1 do
          local u, v = h / 2 + .08, h / 2 + .42
          local p, q = { a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u }, { a[1] + (b[1] - a[1]) * v, a[2] + (b[2] - a[2]) * v }
          if min(p[2], q[2]) > R.h * .72 then
            local big = (abs(p[1]) > 4 and abs(p[1]) < 8) and 3.4 or 1.7
            K.tri(Q(p[1], p[2] + .3, .3), Q(q[1], q[2] + .3, .3), Q((p[1] + q[1]) / 2, (p[2] + q[2]) / 2 - big, .5), { 250, 244, 222 }, front)
          end
        end
      end
    end
    if g.style == "wurzel" then                  -- Wurzeln des Riesenbaums haengen ums Tor
      for s = -1, 1, 2 do for k = 0, full() and 3 or 1 do
        local a, b, c = Q(s * (3 + k * 5), Hy + 2, 1), Q(s * (12 + k * 3.4), Hy * .55, 2.6), Q(s * (13 + k * 4), -1, 4 + k)
        for _, e in ipairs({ { a, b }, { b, c } }) do
          local p, q = e[1], e[2]
          K.quad({ p[1] - R.rx, p[2], p[3] - R.rz }, { p[1] + R.rx, p[2], p[3] + R.rz }, { q[1] + R.rx, q[2], q[3] + R.rz }, { q[1] - R.rx, q[2], q[3] - R.rz }, k % 2 == 0 and { 124, 94, 66 } or { 104, 78, 56 }, nil, 1, 1, front)
        end
      end end
    end
    K.maxD = 0
  end

  -- ===== Was in den Hoehlen waechst =====

  local TEAL, BLUE, VIOLET, PINK, FIRE, AMBER, GREEN = { .10, .85, .80 }, { .20, .50, 1.1 }, { .62, .26, 1.1 }, { 1.0, .30, .72 }, { 1.15, .62, .22 }, { 1.0, .76, .26 }, { .50, .95, .30 }
  H.TONES = { teal = TEAL, blue = BLUE, violet = VIOLET, pink = PINK, fire = FIRE, gold = AMBER, green = GREEN }

  --- Verteilt Kristalle, Pilze, Fackeln und Lichtstrahlen; hier entstehen nur Lichter und eine Liste, gebaut wird spaeter
  function H.plant()
    H.things = {}
    local function thing(kind, R, side, off, size, tone)
      local lim = side < 0 and R.wl or R.wr
      local lat = side * (min(lim, 99) - off)
      local p = P(R, lat, 0)
      H.things[#H.things + 1] = { kind = kind, R = R, x = p[1], y = R.y, z = p[3], side = side, size = size, tone = tone }
      return H.things[#H.things]
    end
    for _, r in ipairs(runs) do
      local nth = 0
      for i = r.from + 1, r.to - 1 do
        local R = r.rings[i]
        local z = R.zone
        dim = (z == Z.SCHATZ or z == Z.GROTTE) and .55 or nil          -- helle Steinplatten: dort leuchten die Lampen schwaecher
        if z == Z.GALERIE then
          if (i - r.from) % 7 == 0 and not R.joint then
            for side = -1, 1, 2 do thing("fackel", R, side, .9, 1, FIRE) local p = P(R, side * ((side < 0 and R.wl or R.wr) - 1.8), 6.4) H.light(p[1], p[2], p[3], FIRE, 19, "fire", 2.2) end
          end
        elseif z == Z.SCHATZ then
          if (i - r.from) % 6 == 2 then for side = -1, 1, 2 do local p = P(R, side * 13, 3) H.light(p[1], p[2], p[3], AMBER, 20, "gold", 0) end end
        elseif not R.joint and (i - r.from) % (r.rt and 6 or 5) == 0 and i > r.from + 2 then
          nth = nth + 1
          local side = nth % 2 == 0 and -1 or 1
          if R.lake then side = -1 end
          local tone, kind
          if z == Z.FUNKEL then kind = nth % 3 == 0 and "kristall" or "pilz" tone = nth % 3 == 0 and BLUE or nth % 3 == 1 and TEAL or VIOLET
          elseif z == Z.WURZEL then kind, tone = "pilz", GREEN
          else kind, tone = "kristall", nth % 3 == 0 and PINK or nth % 3 == 1 and VIOLET or BLUE end
          local t = thing(kind, R, side, -.6, .8 + .5 * noise(nth, i), tone)
          H.light(t.x - R.rx * side * 1.5, t.y + 3, t.z - R.rz * side * 1.5, tone, 21, kind == "pilz" and "pulse" or "glint", 1.6)
          if R.lake and nth % 2 == 0 then      -- am anderen Ufer spiegelt sich ein grosser Kristall
            local b = thing("kristall", R, 1, 1, 2.6, nth % 4 == 0 and TEAL or BLUE)
            H.light(b.x - R.rx * 4, b.y + 6, b.z - R.rz * 4, b.tone, 32, "glint", 3)
          end
        end
      end
    end
  end

  local function mix(c, f, w) return { min(255, c[1] * 255 * f + w), min(255, c[2] * 255 * f + w), min(255, c[3] * 255 * f + w) } end

  local function crystal(x, y, z, h, w, lx, lz, tone)
    local n = full() and 5 or 3
    local top = { x + lx * h, y + h, z + lz * h }
    for k = 0, n - 1 do
      local a, b = k * 2 * pi / n, (k + 1) * 2 * pi / n
      local function p(t, q, r) return { x + lx * h * q + cos(t) * w * r, y + h * q, z + lz * h * q + sin(t) * w * r } end
      local col = mix(tone, .62 + .3 * (k % 3) / 2, 40 + 30 * (k % 2))
      K.quad(p(a, .72, 1), p(b, .72, 1), p(b, -.1, .7), p(a, -.1, .7), col, nil, 1, 1, { cos(a), 0, sin(a) })
      K.tri(p(a, .72, 1), p(b, .72, 1), top, mix(tone, .8, 80), { cos(a), .4, sin(a) })
    end
  end

  local function things()
    K.flags = 3
    for n, t in ipairs(H.things) do
      local R, s = t.R, t.size
      local ix, iz = -R.rx * t.side, -R.rz * t.side                        -- nach innen
      local tx, tz = -R.rz, R.rx
      K.maxD = full() and 190 or 95
      if t.kind == "kristall" then
        for k = 0, full() and 4 or 1 do
          local o = (k - 1.6) * 1.1 * s
          crystal(t.x + tx * o + ix * .3 * (k % 2), t.y - .3, t.z + tz * o + iz * .3 * (k % 2), (4.6 - 1.4 * abs(k - 1.4) + (k % 2)) * s, .62 * s, ix * .1 + tx * (k - 1.6) * .16, iz * .1 + tz * (k - 1.6) * .16, t.tone)
        end
      elseif t.kind == "pilz" then
        for k = 0, full() and 3 or 0 do
          local o, h, w = (k - 1.4) * 1.3 * s, (2.8 - .6 * k) * s, (1.5 - .25 * k) * s
          local x, z = t.x + tx * o + ix * .5 * (k % 2), t.z + tz * o + iz * .5 * (k % 2)
          local m = full() and 7 or 4
          for q = 0, m - 1 do
            local a, b = q * 2 * pi / m, (q + 1) * 2 * pi / m
            local function p(u, r, y) return { x + cos(u) * r, t.y + y, z + sin(u) * r } end
            if q % 2 == 0 then K.quad(p(a, .3 * s, h), p(b + .4, .3 * s, h), p(b + .4, .36 * s, -.4), p(a, .36 * s, -.4), { 206, 226, 214 }, nil, 1, 1, { cos(a), 0, sin(a) }) end
            K.quad(p(a, w * .72, h + .7 * s), p(b, w * .72, h + .7 * s), p(b, w, h), p(a, w, h), mix(t.tone, .72, 40), nil, 1, 1, { cos(a), .5, sin(a) })
            K.tri(p(a, w * .72, h + .7 * s), p(b, w * .72, h + .7 * s), { x, t.y + h + 1.05 * s, z }, mix(t.tone, .95, 90), { 0, 1, 0 })
            if full() then K.tri(p(a, w, h), p(b, w, h), { x, t.y + h + .1, z }, mix(t.tone, .6, 20), { 0, -1, 0 }) end
          end
        end
      elseif t.kind == "fackel" then
        local x, z = t.x + ix * .9, t.z + iz * .9
        K.box(x - .28, t.y + 3.4, z - .28, x + .28, t.y + 5.4, z + .28, { 96, 64, 40 })
        K.box(x - .62, t.y + 5.2, z - .62, x + .62, t.y + 5.9, z + .62, { 176, 120, 44 })
        if not full() then for q = 0, 1 do local dx, dz = q == 0 and .6 or 0, q == 0 and 0 or .6 K.tri({ x - dx, t.y + 5.8, z - dz }, { x + dx, t.y + 5.8, z + dz }, { x, t.y + 8.2, z }, { 255, 176, 60 }, { 0, 1, 0 }) end end
      end
    end
    -- Tropfsteine
    if full() then
      for _, r in ipairs(runs) do for i = r.from + 3, r.to - 3, 3 do
        local R = r.rings[i]
        if R.zone == Z.FUNKEL or R.zone == Z.GROTTE then
          local o = outline(R, 10)
          for c = 1, R.lake and 3 or 2 do
            local k = 3 + floor(K.rnd() * 6)
            local p = P(R, o[k][1] * .96, o[k][2] - .2)
            local len = (R.h - 11) * (.3 + .5 * K.rnd()) + 1.6
            if p[2] - len > R.y + 8 then
              local w = .4 + len * .10
              for q = 0, 3 do
                local a, b = q * pi / 2, (q + 1) * pi / 2
                K.tri({ p[1] + cos(a) * w, p[2] + 1, p[3] + sin(a) * w }, { p[1] + cos(b) * w, p[2] + 1, p[3] + sin(b) * w }, { p[1], p[2] - len, p[3] }, glow(p[1], p[2] - len / 2, p[3], R.look.amb, R.look.rock), { cos(a), 0, sin(a) })
              end
            end
          end
        end
      end end
    end
    K.flags, K.maxD = 1, 0
  end

  function H.build(segs)
    H.stopAt = { [segs] = {} }
    for _, f in ipairs(H.forks) do
      H.stopAt[segs][f.i] = f
      -- erster oder letzter Ring des Gangs liegt in der Ebene dieser Wand
      local L = f.R.look
      f.ring = { x = f.R.x + f.R.rx * f.lat, y = f.R.y, z = f.R.z + f.R.rz * f.lat, rx = f.R.rx, rz = f.R.rz, wl = f.wb, wr = f.wb, h = 11.5, sq = L.sq, noise = L.noise, id = f.i, seed = 5, look = L, zone = f.R.zone, s = f.rt.segs[f.j], dy = 0 }
      for _, r in ipairs(runs) do
        if r.rt == f.rt then if f.step > 0 then r.first = f.ring else r.last = f.ring end end
      end
    end
    for _, r in ipairs(runs) do
      -- Gabelung nach vorn: bis zu ihrem Ring ist die Halle breit, danach schmal
      tube(r)
    end
    for _, g in ipairs(H.portals) do portal(g) end
    things()
  end
  return H
end
