-- Lola-Kart 3D · Strecke 15 (Freibad Wasserscheu): Liegewiese, Huegel, Becken, Wasser, Baeume
--
-- Der Rasen ist ein Gitter, das sich an die Bahn anschmiegt. Wo ein Becken liegt, wird es mit dessen Umriss genau
-- ausgeschnitten (cut), darunter haengen gekachelter Boden und Waende, darueber liegt das Wasser.
-- N.ground(x, z) kennt Rasen und Beckenboden: danach fahren die Karts neben der Bahn (G.VERGE.ground).
-- Koordinaten: S15.P(px, py) rechnet die Punkte des Streckenplans um (docs, 1500 x 1130), y = 0 ist die Wiese.
return function(G, S15, K)
  local N = {}
  local floor, sqrt, sin, cos, abs, min, max, pi = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max, math.pi
  local T, P, full = K.T, S15.P, S15.full
  local WATER = -.32                                        -- Wasserspiegel
  N.WATER = WATER
  local BUCKET = 32
  local roads, H

  local function sm(a, b, v) local t = max(0, min(1, (v - a) / (b - a))) return t * t * (3 - 2 * t) end
  N.sm = sm

  ---------------------------------------------------------------------------
  -- Becken: runde Kaesten (Superellipse, n = 2 rund, groesser = eckiger). Alle Umrisse sind konvex.
  ---------------------------------------------------------------------------
  local function pool(name, px0, py0, px1, py1, n, deep, o)
    local x0, z1 = P(px0, py0)
    local x1, z0 = P(px1, py1)
    local p = { name = name, x = (x0 + x1) / 2, z = (z0 + z1) / 2, rx = (x1 - x0) / 2, rz = (z1 - z0) / 2, n = n, deep = deep }
    for k, v in pairs(o or {}) do p[k] = v end
    return p
  end
  N.POOLS = {
    pool("baby", 98, 690, 330, 912, 5, -1.5, { near = 99 }),
    pool("welle", 522, 322, 968, 628, 2.4, -5.2),
    pool("sprung", 765, 750, 1172, 922, 7, -8.5),
  }
  --- Wasserspiegel ueber dem Punkt der Welt, nil = trocken (fuer render/signs.lua)
  function N.waterOver(wx, wz)
    local p = N.poolAt(wx - K.OX, wz - K.OZ)
    return p and not (p.name == "welle" and S15.leben.drained()) and WATER or nil
  end
  function N.pool(name) for _, p in ipairs(N.POOLS) do if p.name == name then return p end end end
  --- Punkt auf dem Umriss, f = Anteil vom Mittelpunkt aus
  local function rimAt(p, a, f, out)
    local c, s = cos(a), sin(a)
    local r = (abs(c) ^ p.n + abs(s) ^ p.n) ^ (-1 / p.n) * (f or 1)
    local x, z = c * r * p.rx, s * r * p.rz
    if out then                                             -- senkrecht zum Rand nach aussen
      local nx, nz = (abs(x / p.rx) ^ (p.n - 1)) * (x < 0 and -1 or 1) / p.rx, (abs(z / p.rz) ^ (p.n - 1)) * (z < 0 and -1 or 1) / p.rz
      local l = sqrt(nx * nx + nz * nz) + 1e-9
      x, z = x + nx / l * out, z + nz / l * out
    end
    return p.x + x, p.z + z
  end
  N.rimAt = rimAt
  --- 1 = Rand, kleiner = im Becken
  local function depthAt(p, x, z) return (abs((x - p.x) / p.rx) ^ p.n + abs((z - p.z) / p.rz) ^ p.n) ^ (1 / p.n) end
  N.depthAt = depthAt

  --- In welchem Becken liegt der Punkt? pad = so viel kleiner (negativ: groesser) gerechnet. Rinnen: S15.BANDS
  function N.poolAt(x, z, pad)
    for _, p in ipairs(N.POOLS) do
      if abs(x - p.x) < p.rx + 9 and abs(z - p.z) < p.rz + 9 then
        local m = min(p.rx, p.rz)
        if depthAt(p, x, z) < 1 - (pad or 0) / m then return p end
      end
    end
  end

  ---------------------------------------------------------------------------
  -- Hoehen
  ---------------------------------------------------------------------------
  local function put(grid, x, z, p)
    local k = floor(x / BUCKET) * 1000 + floor(z / BUCKET)
    local l = grid[k]
    if not l then l = {} grid[k] = l end
    l[#l + 1] = p
  end
  local function each(grid, x, z, fn)
    local a, b = floor(x / BUCKET), floor(z / BUCKET)
    for i = a - 2, a + 2 do for j = b - 2, b + 2 do
      local l = grid[i * 1000 + j]
      if l then for n = 1, #l do local p = l[n] fn(p, sqrt((p[1] - x) ^ 2 + (p[2] - z) ^ 2)) end end
    end end
  end

  function N.plan(segs)
    roads, H = {}, {}
    local function add(list, a, b, rt)
      for i = a, b do
        local s = list[i]
        if not s.gap then
          local x, z = s.wx - K.OX, s.wz - K.OZ
          put(roads, x, z, { x, z, s.kickBase or s.wy, s.hw, air = s.air, rim = max(s.eL or 0, s.eR or 0, s.hw + 1.2), slope = abs(s.ty), rt = rt, seg = s, i = i })
        end
      end
    end
    add(segs, 1, G.NUM_SEGS)
    for _, rt in ipairs(G.ROUTES.list) do add(rt.segs, rt.from, rt.to, rt) end
  end
  function N.release() roads, H = nil, nil end

  --- Abstand vom Rand der naechsten Bahn am Boden (hoechstens 60), deren Hoehe und Punkt. air = true: auch Bahnen auf Stelzen
  function N.nearRoad(x, z, air)
    local best, hit = 60, nil
    each(roads, x, z, function(p, d) if (air or not p.air) and d - p[4] < best then best, hit = d - p[4], p end end)
    return best, hit and hit[3] or 0, hit
  end
  --- Abstand vom naechsten Zaun (negativ: innerhalb). Alles Gebaute haelt ihn ein.
  function N.fence(x, z, y)
    local best = 60
    each(roads, x, z, function(p, d) if not (y and (p[3] > y or p[3] < y - 14)) and d - p.rim < best then best = d - p.rim end end)
    return best
  end

  local HX, HZ = P(318, 262)                                -- Rutschenberg
  local function height(x, z)
    local out, y, hit = N.nearRoad(x, z)
    local h = .5 * sin(x * .045 + z * .03) + .4 * cos(z * .06 - x * .02)
    h = h + 21 * math.exp(-1.5 * (((x - HX) / 50) ^ 2 + ((z - HZ) / 46) ^ 2))
    local rim = max(sm(274, 360, abs(x)), sm(188, 270, abs(z)))      -- rundum bewaldete Huegel, dahinter das Panorama
    h = h + rim * (20 + 9 * sin(x * .031 + z * .019) + 6 * cos(z * .05 + x * .01))
    for _, p in ipairs(N.POOLS) do                            -- rund um die Becken ist es eben
      local d = (depthAt(p, x, z) - 1) * min(p.rx, p.rz)
      if d < 22 then h = h * sm(7, 22, d) end
    end
    if hit then
      local e = hit.rim - hit[4]
      local low = .05 + min(.4, hit.slope * 3)
      h = h + (max(y, 0) - low - h) * (1 - sm(e + 1, e + 15, out))
      if y < 0 then h = max(h, -.05) end                     -- Rinnen und Becken schneiden sich selbst aus
    end
    -- unter den Rutschen und dem Turm bleibt Luft
    each(roads, x, z, function(p, d) if p.air and d < p[4] + 8 then h = min(h, p[3] - 1.3) end end)
    return h
  end

  local function node(x, z)
    local k = floor(x + 2000) * 8192 + floor(z + 2000)
    local p = H[k]
    if not p then p = { x, height(x, z), z } H[k] = p end
    return p
  end

  --- Hoehe des gebauten Rasens
  function N.lie(x, z)
    local st = N.step
    local x0, z0 = floor((x - N.x0) / st) * st + N.x0, floor((z - N.z0) / st) * st + N.z0
    local fx, fz = (x - x0) / st, (z - z0) / st
    local a, b, c, d = node(x0, z0)[2], node(x0 + st, z0)[2], node(x0, z0 + st)[2], node(x0 + st, z0 + st)[2]
    return (a * (1 - fx) + b * fx) * (1 - fz) + (c * (1 - fx) + d * fx) * fz
  end

  --- Beckenboden: nah an der Bahn flach, sonst die Tiefe des Beckens
  local function floorY(p, x, z)
    local f = depthAt(p, x, z)
    local deep = -1.25 + (p.deep + 1.25) * (1 - sm(.35, .97, f))
    if p.name == "sprung" then deep = -2 + (p.deep + 2) * (1 - sm(.80, .99, f)) end
    local y, best = deep, 1
    each(roads, x, z, function(r, d)
      if not r.air and r[3] < .2 then
        local w = sm(1.5, r.rt and 7 or 9, d - r[4])
        if w < best then best, y = w, (r[3] - .35) * (1 - w) + deep * w end
      end
    end)
    return y
  end
  function N.ground(x, z)
    local p = N.poolAt(x, z)
    if p then return floorY(p, x, z) end
    local _, hit = S15.bandAt(x, z)
    if hit then return hit.wy - .35 end
    return N.lie(x, z)
  end

  --- Dieselbe Hoehe fuers Rennen (Weltkoordinaten), wenn die Bauplaene schon weggeraeumt sind: nur die Gitterpunkte und je
  --- Becken die Bahnpunkte darin. S15.bandAt haengt an der Bahn und bleibt.
  function N.bake()
    local st, x0, z0, OX, OZ = N.step, N.x0, N.z0, K.OX, K.OZ
    local nx, nz, g = (N.x1 - x0) // st, (N.z1 - z0) // st, {}
    for j = 0, nz do for i = 0, nx do g[#g + 1] = node(x0 + i * st, z0 + j * st)[2] end end
    local pools, inner = N.POOLS, {}
    for k, p in ipairs(pools) do
      local l = {}
      for _, cell in pairs(roads) do for _, r in ipairs(cell) do if not r.air and r[3] < .2 and depthAt(p, r[1], r[2]) < 1.1 then l[#l + 1] = r[1] l[#l + 1] = r[2] l[#l + 1] = r[3] - .35 l[#l + 1] = r[4] + 1.5 end end end
      inner[k] = l
    end
    local band = S15.bandAt
    return function(x, z)
      x, z = x - OX, z - OZ
      for k, p in ipairs(pools) do
        if abs(x - p.x) < p.rx and abs(z - p.z) < p.rz and depthAt(p, x, z) < 1 then
          local l, best, y = inner[k], 1e9, -1.2
          for i = 1, #l, 4 do local d = sqrt((l[i] - x) ^ 2 + (l[i + 1] - z) ^ 2) - l[i + 3] if d < best then best, y = d, l[i + 2] end end
          return y - max(0, min(1, best / 7)) * .9
        end
      end
      local _, s = band(x, z)
      if s then return s.wy - .35 end
      local fx, fz = (x - x0) / st, (z - z0) / st
      local i, j = max(0, min(nx - 1, floor(fx))), max(0, min(nz - 1, floor(fz)))
      fx, fz = fx - i, fz - j
      local q = j * (nx + 1) + i + 1
      return (g[q] * (1 - fx) + g[q + 1] * fx) * (1 - fz) + (g[q + nx + 1] * (1 - fx) + g[q + nx + 2] * fx) * fz
    end
  end

  ---------------------------------------------------------------------------
  -- Rasen mit ausgeschnittenen Becken
  ---------------------------------------------------------------------------
  --- Teilt ein konvexes Vieleck {x, z}-Punkte an der Geraden a -> b: links davon, rechts davon
  local function split(poly, a, b)
    local L, R = {}, {}
    local dx, dz = b[1] - a[1], b[2] - a[2]
    local function side(p) return dx * (p[2] - a[2]) - dz * (p[1] - a[1]) end
    for i = 1, #poly do
      local p, q = poly[i], poly[i % #poly + 1]
      local s, t = side(p), side(q)
      if s >= -1e-6 then L[#L + 1] = p end
      if s <= 1e-6 then R[#R + 1] = p end
      if s * t < -1e-9 then
        local u = s / (s - t)
        local m = { p[1] + (q[1] - p[1]) * u, p[2] + (q[2] - p[2]) * u }
        L[#L + 1], R[#R + 1] = m, m
      end
    end
    return L, R
  end
  local function area(p) local a = 0 for i = 1, #p do local q, r = p[i], p[i % #p + 1] a = a + q[1] * r[2] - r[1] * q[2] end return a / 2 end
  --- Zieht das konvexe Loch (gegen den Uhrzeigersinn) von allen Stuecken ab
  local function cut(pieces, hole)
    local out = {}
    for _, poly in ipairs(pieces) do
      local rest = poly
      for i = 1, #hole do
        if #rest < 3 then break end
        local L, R = split(rest, hole[i], hole[i % #hole + 1])
        if #R > 2 and abs(area(R)) > .02 then out[#out + 1] = R end
        rest = L
      end
    end
    return out
  end

  local GREEN = { { 236, 244, 224 }, { 255, 255, 244 }, { 222, 236, 210 } }
  local function grass(x, z)                                  -- gemaehte Bahnen
    return GREEN[(floor(x / 24) + floor(z / 24)) % 2 + 1 + (floor(x / 48) * 5 + floor(z / 48) * 3) % 2]
  end

  local function lawn()
    local holes = {}
    for _, p in ipairs(N.POOLS) do
      local h, n = {}, full() and 48 or 24
      for i = 0, n - 1 do local x, z = rimAt(p, i / n * 2 * pi) h[#h + 1] = { x, z } end
      holes[#holes + 1] = h
    end
    for _, b in ipairs(S15.bandQuads()) do holes[#holes + 1] = b end
    for _, h in ipairs(holes) do
      h.x0, h.z0, h.x1, h.z1 = 1e9, 1e9, -1e9, -1e9
      for _, p in ipairs(h) do h.x0, h.x1, h.z0, h.z1 = min(h.x0, p[1]), max(h.x1, p[1]), min(h.z0, p[2]), max(h.z1, p[2]) end
      if area(h) < 0 then local r = {} for i = #h, 1, -1 do r[#r + 1] = h[i] end for i = 1, #h do h[i] = r[i] end end
    end
    local st = N.step
    K.solid = true
    for x = N.x0, N.x1 - 1, st do for z = N.z0, N.z1 - 1, st do
      local hit = {}
      for _, h in ipairs(holes) do if h.x0 < x + st and h.x1 > x and h.z0 < z + st and h.z1 > z then hit[#hit + 1] = h end end
      if #hit == 0 then
        K.maxD = 0
        K.quad(node(x, z + st), node(x + st, z + st), node(x + st, z), node(x, z), grass(x, z), T.GRASS, st / 12, st / 12, { 0, 1, 0 })
      else
        local m = full() and 3 or 2
        local w = st / m
        K.maxD = 0
        for i = 0, m - 1 do for j = 0, m - 1 do
          local a, b = x + i * w, z + j * w
          local pieces, touched = { { { a, b }, { a + w, b }, { a + w, b + w }, { a, b + w } } }, false
          for _, h in ipairs(hit) do if h.x0 < a + w and h.x1 > a and h.z0 < b + w and h.z1 > b then pieces, touched = cut(pieces, h), true end end
          local function V(p) return { p[1], N.lie(p[1], p[2]), p[2] } end
          for _, p in ipairs(pieces) do
            if #p == 4 and not touched then K.quad(V(p[4]), V(p[3]), V(p[2]), V(p[1]), grass(x, z), T.GRASS, w / 12, w / 12, { 0, 1, 0 })
            else for k = 2, #p - 1 do local a1, b1, c1 = V(p[1]), V(p[k]), V(p[k + 1])
              local function len(u, v) return sqrt((u[1] - v[1]) ^ 2 + (u[3] - v[3]) ^ 2) / 12 end
              K.quad(c1, b1, a1, a1, grass(x, z), T.GRASS, len(b1, c1), len(a1, b1), { 0, 1, 0 }) end end
          end
        end end
      end
    end end
    K.solid, K.maxD = false, 0
  end

  ---------------------------------------------------------------------------
  -- Becken bauen
  ---------------------------------------------------------------------------
  local TILE, LIGHT = { 214, 240, 250 }, { 250, 252, 252 }
  local function basin(p)
    local n = full() and (p.name == "baby" and 40 or 56) or 16
    local rings = full() and (p.name == "baby" and { 0, .3, .5, .7, .86, 1 } or { 0, .2, .4, .55, .68, .8, .9, 1 }) or { 0, .6, 1 }
    K.maxD, K.solid = 0, true
    for k = 1, #rings - 1 do
      for i = 0, n - 1 do
        local a, b = i / n * 2 * pi, (i + 1) / n * 2 * pi
        local function F(t, f) local x, z = rimAt(p, t, f) return { x, floorY(p, x, z), z } end
        K.quad(F(a, rings[k]), F(a, rings[k + 1]), F(b, rings[k + 1]), F(b, rings[k]), TILE, T.TILE, 2, 2, { 0, 1, 0 })
      end
    end
    for i = 0, n - 1 do                                       -- Wand, blauer Strich, Ueberlaufrinne, Platten
      local a, b = i / n * 2 * pi, (i + 1) / n * 2 * pi
      local x0, z0 = rimAt(p, a) local x1, z1 = rimAt(p, b)
      local y0, y1 = floorY(p, x0, z0), floorY(p, x1, z1)
      local nx, nz = p.x - (x0 + x1) / 2, p.z - (z0 + z1) / 2
      K.quad({ x0, .1, z0 }, { x1, .1, z1 }, { x1, y1 - .1, z1 }, { x0, y0 - .1, z0 }, TILE, T.TILE, 2, 1, { nx, 0, nz })
      local u0, w0 = rimAt(p, a, 1, .7) local u1, w1 = rimAt(p, b, 1, .7)
      local o0, q0 = rimAt(p, a, 1, 4) local o1, q1 = rimAt(p, b, 1, 4)
      local inRoad = N.nearRoad((x0 + x1) / 2, (z0 + z1) / 2) < .6
      local top = inRoad and -.02 or .14
      K.quad({ x0, top, z0 }, { x1, top, z1 }, { u1, top, w1 }, { u0, top, w0 }, { 60, 150, 206 }, nil, 1, 1, { 0, 1, 0 })
      K.quad({ u0, top, w0 }, { u1, top, w1 }, { o1, top - .02, q1 }, { o0, top - .02, q0 }, LIGHT, T.PAVE, 1, 1, { 0, 1, 0 })
      if full() then K.quad({ o0, top - .02, q0 }, { o1, top - .02, q1 }, { o1, -.4, q1 }, { o0, -.4, q0 }, { 200, 196, 184 }, nil, 1, 1, { -nx, 0, -nz }) end
    end
    -- Wasser. Das Wellenbad gehoert zum zweiten Bild: In der letzten Runde ist es leer (view_group)
    local away = p.name == "welle" and r3d.interior
    if away then r3d.interior(true) end
    local wr = full() and { 0, .34, .67, 1 } or { 0, 1 }
    for k = 1, #wr - 1 do
      for i = 0, n - 1, 2 do
        local a, b = i / n * 2 * pi, (i + 2) / n * 2 * pi
        local function F(t, f) local x, z = rimAt(p, t, f) return { x, WATER, z } end
        local c = (a + b) / 2
        K.quad(F(a, wr[k]), F(a, wr[k + 1]), F(b, wr[k + 1]), F(b, wr[k]), K.WHITE, T.WATER, 2, 2, { 0, 1, 0 })
        if k == #wr - 1 then K.tri(F(a, 1), F(c, 1), F(b, 1), { 96, 206, 222 }, { 0, 1, 0 }) end
      end
    end
    if away then r3d.interior(false) end
    K.solid = false
  end

  --- Rinnen entlang der Bahn: Fussbecken und Stroemungskanal (S15.BANDS = { von, bis, halbe Breite })
  local function band(b)
    local segs, step = G.segs, full() and 1 or 3
    K.solid, K.maxD = true, 0
    for i = b.from, b.to - 1, step do
      local s, q = segs[i], segs[min(b.to, i + step)]
      local function p(e, o, y) return { e.wx - K.OX + e.rx * o, y, e.wz - K.OZ + e.rz * o } end
      local w, fs, fq = b.w, min(-.1, s.wy - .35), min(-.1, q.wy - .35)
      K.quad(p(q, -w, fq), p(q, w, fq), p(s, w, fs), p(s, -w, fs), TILE, T.TILE, 5, step * .9, { 0, 1, 0 })
      K.quad(p(q, -w, WATER), p(q, w, WATER), p(s, w, WATER), p(s, -w, WATER), K.WHITE, T.WATER, 2, 1, { 0, 1, 0 })
      for side = -1, 1, 2 do
        local o = side * w
        local inn = { -side * s.rx, 0, -side * s.rz }
        K.quad(p(q, o, .14), p(s, o, .14), p(s, o, fs - .1), p(q, o, fq - .1), TILE, T.TILE, 1, .5, inn)
        K.quad(p(q, o, .14), p(s, o, .14), p(s, o + side * .7, .14), p(q, o + side * .7, .14), { 60, 150, 206 }, nil, 1, 1, { 0, 1, 0 })
        K.quad(p(q, o + side * .7, .14), p(s, o + side * .7, .14), p(s, o + side * 3.4, .1), p(q, o + side * 3.4, .1), LIGHT, T.PAVE, .7, .8, { 0, 1, 0 })
      end
    end
    K.solid = false
  end

  function N.build(segs)
    N.step = full() and 12 or 30
    N.x0, N.x1, N.z0, N.z1 = -396, 396, -300, 300
    if not full() then N.x0, N.x1, N.z0, N.z1 = -375, 375, -285, 285 end
    lawn()
    for _, p in ipairs(N.POOLS) do basin(p) end
    for _, b in ipairs(S15.BANDS) do band(b) end
  end

  ---------------------------------------------------------------------------
  -- Baeume, Buesche, Blumen
  ---------------------------------------------------------------------------
  local mesh = G.S15Plants
  local function defs()
    if mesh then return end
    mesh = {}
    G.S15Plants = mesh
    local new, rgb = G.M3.newMesh, gfx.rgb
    local function add(name, m)
      mesh[name] = { r3d.mesh_def(m.v, m.f), #m.f // 5 }
      if G.PARTS and G.PARTS.plant then G.PARTS.plant(name, mesh[name][1]) end
    end
    local g = { rgb(70, 150, 62), rgb(98, 178, 76), rgb(50, 122, 56), rgb(140, 202, 88) }
    local bark = { rgb(132, 100, 72), rgb(112, 84, 62) }
    for v = 1, 3 do                                            -- Linden mit runder Krone
      local m = new():limb(0, -.02, 0, .034, .01 * v, .48, 0, .02, bark[v % 2 + 1], 6)
      m:limb(0, .30, 0, .014, .16, .52, .05, .008, bark[1], 4):limb(0, .34, 0, .014, -.15, .55, -.06, .008, bark[2], 4)
      local L = ({ { { 0, .70, 0, .27, 1 }, { .20, .60, .05, .17, .9 }, { -.18, .62, -.08, .18, .9 } },
                   { { 0, .66, 0, .30, .8 }, { .05, .84, .02, .18, .8 }, { -.1, .58, .16, .17, .8 } },
                   { { .04, .76, 0, .23, 1.1 }, { -.14, .60, .08, .20, .9 }, { .17, .58, -.09, .18, .9 } } })[v]
      for j, q in ipairs(L) do m:ball(q[1], q[2], q[3], q[4], 7, 4, function(k, i) return k == 1 and g[4] or k == 2 and ((i + j) % 3 == 0 and g[4] or g[2]) or (i + k) % 2 == 0 and g[1] or g[3] end, q[5]) end
      add("linde" .. v, m)
    end
    for v = 1, 2 do                                            -- Birke
      local m = new():limb(0, 0, 0, .022, .03, .92, 0, .008, rgb(240, 238, 228), 5)
      for k = 0, 3 do m:box(-.023, .1 + k * .14, -.023, .023, .115 + k * .14, .023, rgb(60, 56, 54)) end
      for k, q in ipairs({ { .02, .86, 0, .13 }, { .12, .70, .04, .14 }, { -.11, .66, -.03, .14 }, { .02, .58, .10, .12 }, { .0, .74, -.1, .13 } }) do m:ball(q[1], q[2], q[3], q[4], 6, 4, function(r, i) return (r + i + v) % 3 == 0 and g[4] or g[2] end, 1.25) end
      add("birke" .. v, m)
    end
    do                                                         -- Pappel
      local m = new():limb(0, 0, 0, .03, 0, .3, 0, .02, bark[2], 5)
      m:ball(0, .56, 0, .15, 7, 6, function(k, i) return (i + k) % 2 == 0 and g[1] or k < 3 and g[2] or g[3] end, 3)
      add("pappel", m)
    end
    for v, c in ipairs({ rgb(250, 110, 150), rgb(255, 204, 70), rgb(150, 120, 240), rgb(255, 255, 255) }) do                 -- Staudenbeet
      local m = new()
      for k = 0, 6 do
        local a, r = k * 2.4 + v, .12 + .07 * (k % 4)
        local x, z, h = cos(a) * r, sin(a) * r, .5 + .18 * (k % 3)
        m:limb(x, 0, z, .012, x * 1.15, h, z * 1.15, .01, g[1], 3)
        m:ball(x * 1.15, h, z * 1.15, .08, 5, 2, function(kk) return kk == 1 and rgb(255, 224, 90) or c end, .55)
      end
      m:ball(0, .12, 0, .30, 6, 2, function(k, i) return i % 2 == 0 and g[1] or g[2] end, .6)
      add("blume" .. v, m)
    end
    for v = 1, 2 do                                            -- Busch
      local m = new():ball(0, .32, 0, .36, 8, 4, function(k, i) return k == 1 and g[4] or (i + k) % 2 == 0 and g[1] or g[3] end, .95)
      m:ball(.30, .24, .08, .26, 7, 4, function(k, i) return k == 1 and g[2] or (i + k) % 2 == 0 and g[3] or g[1] end):ball(-.27, .22, -.1, .25, 7, 4, function(k, i) return k == 1 and g[4] or g[2] end)
      if v == 2 then for k = 0, 6 do local a = k * .9 m:ball(cos(a) * .30, .38 + .08 * (k % 3), sin(a) * .30, .05, 5, 3, rgb(255, 140, 180)) end end
      add("busch" .. v, m)
    end
    for v = 1, 2 do                                            -- Wolken am Zehner
      local m = new()
      for k, q in ipairs({ { 0, .1, 0, .42 }, { .45, 0, .06, .30 }, { -.46, .02, -.05, .33 }, { .18, .22, -.14, .30 }, { -.2, .05, .26, .27 }, { .78, -.05, 0, .17 } }) do if k <= 4 + v then m:ball(q[1] * (v == 1 and 1 or -1), q[2], q[3], q[4], 10, 6, function(r) return r < 3 and rgb(255, 255, 255) or r < 4 and rgb(240, 246, 255) or rgb(214, 226, 244) end, .72) end end
      add("wolke" .. v, m)
    end
    for v = 1, 3 do                                            -- Baeume im Guertel: aus der Ferne reicht weniger
      local m = new():limb(0, 0, 0, .03, 0, .42, 0, .02, bark[v % 2 + 1], 4)
      if v == 3 then m:ball(0, .58, 0, .15, 6, 4, function(k, i) return k == 1 and g[2] or (i + k) % 2 == 0 and g[1] or g[3] end, 2.7)
      else m:ball(0, .66, 0, .29, 6, 4, function(k, i) return k == 1 and g[4] or (i + k) % 2 == 0 and g[2] or g[1] end, .95):ball(v == 1 and .2 or -.2, .56, .06, .17, 5, 3, function(k, i) return i % 2 == 0 and g[3] or g[1] end) end
      add("fern" .. v, m)
    end
    do                                                         -- Waldrand in der Ferne
      for v = 1, 2 do
        local m = new()
        for k = 0, 3 do m:ball(-.75 + k * .5, .34 + .1 * ((k + v) % 2), .12 * (k % 2), .38, 6, 3, function(r, i) return r == 1 and g[2] or (i + r) % 2 == 0 and g[1] or g[3] end, 1.05) end
        add("hain" .. v, m)
      end
    end
  end

  function N.plant(name, x, z, h, maxD, y, yaw)
    if not full() then return false end
    defs()
    local m = mesh[name]
    if not (m and m[1] and m[1] > 0) then return false end
    if r3d.add_mesh(m[1], x + K.OX, (y or N.lie(x, z)) - .05, z + K.OZ, yaw or K.rnd() * 6.28, h, maxD or 0) == false then return false end
    K.count = K.count + m[2]
    return true
  end

  --- Ist um (x, z) im Umkreis r Platz? Zaeune, Becken und alles schon Gebaute (S15.taken) zaehlen
  function N.free(x, z, r)
    if N.fence(x, z) < r then return false end
    for _, p in ipairs(N.POOLS) do if (depthAt(p, x, z) - 1) * min(p.rx, p.rz) < r + 4.5 then return false end end
    for _, t in ipairs(S15.taken) do if (x - t[1]) ^ 2 + (z - t[2]) ^ 2 < (r + t[3]) ^ 2 then return false end end
    return true
  end
  function N.take(x, z, r) S15.taken[#S15.taken + 1] = { x, z, r } end

  function N.forest()
    local spr = G.R3H.spr
    N.trees = 0
    local function tree(x, z, h, far)
      N.take(x, z, far and 5 or 3.2)
      N.trees = N.trees + 1
      if full() then
        local k = floor(K.rnd() * 6)
        if far then return N.plant("fern" .. 1 + k % 3, x, z, h * (k % 3 == 2 and 1.2 or 1), 0) end
        return N.plant(k < 3 and "linde" .. k + 1 or k < 5 and "birke" .. k - 2 or "pappel", x, z, h * (k == 5 and 1.2 or 1), far and 420 or 260)
      end
      local pic = K.rnd() < .7 and spr.s15Tree or spr.s15Pine
      if pic then G.R3H.addProp(pic, x + K.OX, N.lie(x, z), z + K.OZ, h * .8, far and 400 or 200, K.rnd() < .5) end
    end
    -- dichter Guertel rund ums Freibad, davor der Zaun des Badegelaendes (S15.bauten)
    for _ = 1, full() and 900 or 500 do
      local x, z = -377 + 754 * K.rnd(), -287 + 574 * K.rnd()
      local out = max(abs(x) - 278, abs(z) - 190)
      if out > 0 and out < 70 and N.free(x, z, full() and 3 or 6) and N.trees < (full() and 175 or 84) then tree(x, z, 20 + 9 * K.rnd(), true) end
    end
    if full() then
      for k = 0, 75 do                                         -- Kamm der Huegel
        local a = k / 76 * 2 * pi
        local x, z = cos(a) * 377, sin(a) * 287
        N.plant("hain" .. 1 + k % 2, x, z, 15 + 6 * K.rnd(), 0)
      end
    end
    -- einzelne Schattenbaeume auf dem Gelaende
    local n0 = N.trees
    for _ = 1, 700 do
      local x, z = -274 + 548 * K.rnd(), -186 + 372 * K.rnd()
      if N.trees - n0 < (full() and 46 or 26) and N.free(x, z, 6) then
        local near = false
        for _, t in ipairs(S15.taken) do if t.tree and (x - t[1]) ^ 2 + (z - t[2]) ^ 2 < 18 ^ 2 then near = true end end
        if not near then tree(x, z, 15 + 8 * K.rnd()) S15.taken[#S15.taken].tree = true end
      end
    end
    if not full() then return end
    -- Beete und Buesche am Zaun, in Gruppen
    N.low = 0
    for i = 1, G.NUM_SEGS, 3 do
      local s = G.segs[i]
      if not s.air and not s.gap then
        for side = -1, 1, 2 do
          local e = side < 0 and s.eL or s.eR
          if e and sin(i * .11 + side) > -.35 then
            local o = side * (e + 1.7 + 2.6 * K.rnd())
            local x, z = s.wx - K.OX + s.rx * o, s.wz - K.OZ + s.rz * o
            if N.free(x, z, 1.1) then
              local k = floor(i / 24) % 5
              N.plant(k == 4 and "busch" .. 1 + i % 2 or "blume" .. k + 1, x, z, k == 4 and 3.2 + K.rnd() * 1.4 or 2 + K.rnd() * .8, 110)
              N.low = N.low + 1
            end
          end
        end
      end
    end
  end
  return N
end
