-- Lola-Kart 3D · Strecke 14: Gelaende, Schlucht, Fluss, Berge und Urwald
--
-- Alles entsteht nach Regeln aus der Bahn: Der Boden schmiegt sich an sie an, ueber den Hoehlen waechst Berg
-- (HOEHLE.cover), Pflanzen stehen dort, wo Platz ist, am dichtesten nah an der Bahn.
-- Schluchtraender folgen S14.zc(x). v = Abstand von der Schluchtmitte in z.
-- Volle Fassung: Baeume und Farne als Modelle. Tab5: gemalte Waldwaende ("Tapeten") und wenige Bilder.
return function(G, S14, K)
  local N = {}
  local floor, sqrt, sin, cos, abs, min, max, pi = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max, math.pi
  local OX, OZ, T, zc = S14.OX, S14.OZ, K.T, S14.zc
  local EDGE, BED, DEEP = 33, 25, -44
  N.EDGE, N.DEEP = EDGE, DEEP
  local full = S14.full
  local BUCKET = 32
  local roads, caves, H                        -- Punkte je Kachel; Hoehen je Gitterpunkt

  function N.release() roads, caves, H = nil, nil, nil end

  local function sm(a, b, v) local t = max(0, min(1, (v - a) / (b - a))) return t * t * (3 - 2 * t) end
  N.sm = sm

  local function put(grid, x, z, p)
    local k = floor(x / BUCKET) * 1000 + floor(z / BUCKET)
    local l = grid[k]
    if not l then l = {} grid[k] = l end
    l[#l + 1] = p
  end
  --- fn(Punkt, Abstand) fuer alle Punkte im Umkreis von rund 64
  local function each(grid, x, z, fn)
    local a, b = floor(x / BUCKET), floor(z / BUCKET)
    for i = a - 2, a + 2 do for j = b - 2, b + 2 do
      local l = grid[i * 1000 + j]
      if l then for n = 1, #l do local p = l[n] fn(p, sqrt((p[1] - x) ^ 2 + (p[2] - z) ^ 2)) end end
    end end
  end

  --- Abstand vom Rand der naechsten offenen Bahn (hoechstens 60) und deren Hoehe
  function N.nearRoad(x, z)
    local best, y = 60, 0
    each(roads, x, z, function(p, d) if d - p[4] < best then best, y = d - p[4], p[3] end end)
    return best, y
  end

  -- Bergstoecke: { x, z, Radius, Hoehe }
  local HILLS = { { 146, 122, 66, 46 }, { 205, 190, 60, 60 }, { -112, 200, 74, 58 }, { -176, 100, 52, 48 }, { 0, 300, 100, 84 }, { 100, 262, 62, 58 }, { -72, -286, 34, 20 }, { -205, -40, 40, 34 } }

  local function height(x, z)
    local v = z - zc(x)
    local out, y = N.nearRoad(x, z)
    local h = (v > 0 and 8 or 0) + 1.5 * sin(x * .05 + z * .03) + 1.2 * cos(z * .06 - x * .02)
    local free = sm(10, 46, out)
    local hill = 0
    for _, p in ipairs(HILLS) do
      local d = ((x - p[1]) ^ 2 + (z - p[2]) ^ 2) / (p[3] * p[3])
      if d < 4 then hill = hill + p[4] * math.exp(-1.6 * d) end
    end
    local rough = 1 + .22 * sin(x * .11 + 1.3) * cos(z * .13) + .13 * sin(x * .23 - z * .19)
    h = h + hill * free * rough
    -- rundum Berge: von der Allee und der Bruecke aus der Horizont
    local rim = max(sm(196, 262, abs(x - 4)), sm(285, 350, z), sm(-352, -402, z))
    h = h + rim * (46 + 24 * sin(x * .037 + z * .021) + 14 * cos(z * .055)) * sm(6, 30, out)
    -- Teich am Dschungelufer
    local pond = sqrt((x + 190) ^ 2 + ((z + 160) * .8) ^ 2)
    h = h + (-5 - h) * (1 - sm(16, 30, pond)) * sm(3, 9, out)
    each(caves, x, z, function(p, d) h = max(h, p[3] - max(0, d - p[4]) * 2.1) end)
    if x > -46 and x < 46 and z > 134 and z < 224 then h = 7.2 end                     -- unter dem Sockel der Statue
    if x > -58 and x < 58 and z > 44 and z <= 134 then h = min(h, 8) end                 -- ebener Tempelhof
    return h + (y - .45 - h) * (1 - sm(3.5, 17, out))
  end

  local function node(x, v)
    local k = x * 4096 + v
    local p = H[k]
    if not p then local z = zc(x) + v p = { x, height(x, z), z } H[k] = p end
    return p
  end

  --- Hoehe des gebauten Bodens (zwischen den Gitterpunkten gemittelt), nil ueber der Schlucht
  function N.lie(x, z)
    local st, v = N.step, z - zc(x)
    if abs(v) < EDGE then return DEEP + 1 end
    local s = v > 0 and 1 or -1
    local x0 = floor((x - N.x0) / st) * st + N.x0
    local k = floor((abs(v) - EDGE) / st)
    local v0, v1 = s * (EDGE + k * st), s * (EDGE + (k + 1) * st)
    local fx, fv = (x - x0) / st, (abs(v) - EDGE) / st - k
    local a, b, c, d = node(x0, v0)[2], node(x0 + st, v0)[2], node(x0, v1)[2], node(x0 + st, v1)[2]
    return (a * (1 - fx) + b * fx) * (1 - fv) + (c * (1 - fx) + d * fx) * fv
  end

  --- Schneidet diese Kachel durch eine Hoehle? Dann bleibt sie weg, dort steht das Felstor (HOEHLE.portal)
  local function cuts(p, q, r, s, part)
    local cx, cz = (p[1] + r[1]) / 2, (p[3] + r[3]) / 2
    local lo, hi = min(p[2], q[2], r[2], s[2]), max(p[2], q[2], r[2], s[2])
    local reach, hit = N.step * (part or .72), false
    each(caves.all, cx, cz, function(c, d) if d < c[4] + reach and lo < c[3] + .5 and hi > c[5] - 1 then hit = true end end)
    return hit
  end

  local GREEN = { { 206, 232, 196 }, { 226, 240, 200 }, { 190, 222, 184 } }
  local function ground(p, q, r, s)
    local ux, uy, uz, vx, vy, vz = q[1] - p[1], q[2] - p[2], q[3] - p[3], s[1] - p[1], s[2] - p[2], s[3] - p[3]
    local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
    local up = abs(ny) / sqrt(nx * nx + ny * ny + nz * nz)
    local rock = up < .62
    local c = GREEN[(floor(p[1] / 13) * 7 + floor(p[3] / 13) * 3) % 3 + 1]
    local high = (p[2] + r[2]) / 2
    if rock then c = high > 50 and { 206, 206, 214 } or { 216, 206, 190 } end
    K.quad(p, q, r, s, c, rock and T.ROCK or T.GRASS, N.step / 12, rock and N.step / 9 or N.step / 12, { 0, 1, 0 })
  end

  function N.build(segs)
    roads, caves, H = {}, { all = {} }, {}
    local function road(list, a, b)
      for i = a, b do
        local s = list[i]
        if not s.cave and not s.gap and not S14.overGorge(s) then put(roads, s.wx - OX, s.wz - OZ, { s.wx - OX, s.wz - OZ, s.kickBase or s.wy, s.hw }) end
      end
    end
    road(segs, 1, G.NUM_SEGS)
    for _, rt in ipairs({ S14.klappe, S14.steg }) do road(rt.segs, rt.from, rt.to) end
    for _, c in ipairs(S14.hoehle.cover()) do
      put(caves.all, c[1], c[2], c)
      if not c.bare then put(caves, c[1], c[2], c) end
    end

    local st = full() and 13 or 26
    N.step, N.x0 = st, -260
    local xs = {}
    for x = N.x0, 260, st do xs[#xs + 1] = x end
    K.solid = true
    N.gaps = 0
    for i = 1, #xs - 1 do
      local a, b = xs[i], xs[i + 1]
      for side = -1, 1, 2 do
        local far = side > 0 and 345 or -385
        local v, x = side * EDGE, (a + b) / 2
        while abs(zc(x) + v) < abs(far) do
          local w = v + side * st
          local p, q, r, s = node(a, v), node(b, v), node(b, w), node(a, w)
          if cuts(p, q, r, s) then
            -- fein nachgeteilt, damit vor dem Tor und neben der Bruecke kein Loch bleibt
            local m = full() and 3 or 2
            local function g(i, j)
              local u, t = i / m, j / m
              local function mix(k) return (p[k] * (1 - u) + q[k] * u) * (1 - t) + (s[k] * (1 - u) + r[k] * u) * t end
              return { mix(1), mix(2), mix(3) }
            end
            K.maxD = full() and 230 or 300
            for i = 0, m - 1 do for j = 0, m - 1 do
              local a1, b1, c1, d1 = g(i, j), g(i + 1, j), g(i + 1, j + 1), g(i, j + 1)
              if not cuts(a1, b1, c1, d1, .72 / m) then ground(a1, b1, c1, d1) N.gaps = N.gaps + 1 end
            end end
          else
            local out = N.nearRoad(x, zc(x) + (v + w) / 2)
            K.maxD = full() and 0 or out < 30 and 290 or 400
            ground(p, q, r, s)
          end
          v = w
        end
        -- Felswand der Schlucht
        local bands = full() and 4 or 1
        K.maxD = full() and 0 or 360
        for k = 0, bands - 1 do
          local function Q(x, t)
            local top = node(x, side * EDGE)
            local j = t > 0 and t < 1 and sin(x * .9 + t * 7) * 2.6 or 0
            return { x, top[2] + (DEEP - top[2]) * t, zc(x) + side * (EDGE - (EDGE - BED) * t + j) }
          end
          K.quad(Q(a, k / bands), Q(b, k / bands), Q(b, (k + 1) / bands), Q(a, (k + 1) / bands), k % 2 == 0 and { 232, 220, 200 } or { 206, 194, 178 }, T.ROCK, st / 14, 14 / bands / 2, { 0, .25, -side })
        end
      end
      K.maxD = full() and 0 or 320
      K.quad({ a, DEEP + 1, zc(a) - BED - 3 }, { b, DEEP + 1, zc(b) - BED - 3 }, { b, DEEP + 1, zc(b) + BED + 3 }, { a, DEEP + 1, zc(a) + BED + 3 }, K.WHITE, T.WATER, st / 16, 3, { 0, 1, 0 })
    end
    -- Beide Enden der Schlucht: Felswand mit Wasserfall statt eines Blicks ins Leere
    K.maxD = 0
    for side = -1, 1, 2 do
      local x = side > 0 and xs[#xs] - .5 or xs[1] + .5
      local a, b = node(side > 0 and xs[#xs] or xs[1], -EDGE), node(side > 0 and xs[#xs] or xs[1], EDGE)
      local function P(t, y) local z = zc(x) - EDGE + 2 * EDGE * t return { x - side * (.1 + sin(t * 9) * .4), y, z } end
      local top = max(a[2], b[2]) + 9
      K.quad(P(0, top), P(1, top), P(1, DEEP), P(0, DEEP), { 196, 186, 172 }, T.ROCK, 4, 4, { -side, 0, 0 })
      local function F(t, y) local q = P(t, y) q[1] = q[1] - side * 1.4 return q end
      K.quad(F(.36, top - 1), F(.64, top - 1), F(.68, DEEP), F(.32, DEEP), K.WHITE, T.WATER, 1, 4, { -side, .1, 0 })
    end
    -- Teich
    K.maxD = 0
    local n = full() and 14 or 7
    for i = 0, n - 1 do
      local a, b = i / n * 2 * pi, (i + 1) / n * 2 * pi
      local function p(t, r) return { -190 + cos(t) * r, -1.0, -160 + sin(t) * r * 1.25 } end
      K.quad(p(a, 0), p(a, 28), p(b, 28), p(b, 0), K.WHITE, T.POOL, 2, 2, { 0, 1, 0 })
    end
    K.solid, K.maxD = false, 0
  end

  ---------------------------------------------------------------------------
  -- Pflanzen
  ---------------------------------------------------------------------------
  local mesh = G.S14Meshes                     -- name -> { Nummer, Flaechen }, einmal je Spielstart
  local function defs()
    if mesh then return end
    mesh = {}
    G.S14Meshes = mesh
    local new, rgb = G.M3.newMesh, gfx.rgb
    local g = { rgb(44, 118, 54), rgb(70, 156, 66), rgb(32, 92, 50), rgb(112, 188, 80), rgb(150, 206, 92) }
    local bark = { rgb(112, 86, 64), rgb(132, 104, 76), rgb(96, 74, 60) }
    local function add(name, m)
      mesh[name] = { r3d.mesh_def(m.v, m.f), #m.f // 5 }
      if G.PARTS and G.PARTS.plant then G.PARTS.plant(name, mesh[name][1]) end
    end
    local function sheet(m, col, a, b, c, d)                      -- beidseitiges Blatt
      local i = m:vert(a[1], a[2], a[3]) m:vert(b[1], b[2], b[3]) m:vert(c[1], c[2], c[3]) m:vert(d[1], d[2], d[3])
      local f = m.f
      for _, o in ipairs({ { 0, 1, 2, 3 }, { 3, 2, 1, 0 } }) do f[#f + 1], f[#f + 2], f[#f + 3], f[#f + 4], f[#f + 5] = i + o[1], i + o[2], i + o[3], i + o[4], col end
    end
    for v = 1, 4 do
      local m = new()
      m:limb(0, 0, 0, .05, .02 * v - .04, .64, .02, .028, bark[v % 3 + 1], 6)
      for k = 0, 3 do local a = k * pi / 2 + v m:limb(cos(a) * .15, -.02, sin(a) * .15, .012, cos(a) * .02, .20, sin(a) * .02, .03, bark[v % 3 + 1], 3) end      -- Brettwurzeln
      local L = ({ { { 0, .80, 0, .28, .42 }, { .22, .66, .06, .19, .45 }, { -.19, .70, -.09, .20, .45 } }, { { 0, .90, 0, .36, .28 }, { .06, .72, .1, .25, .32 } },
                   { { 0, .76, 0, .25, .75 }, { .1, .93, .03, .17, .6 }, { -.14, .62, .1, .14, .6 } }, { { .16, .84, 0, .24, .34 }, { -.18, .88, .06, .22, .34 }, { 0, .74, -.18, .20, .36 }, { 0, .97, 0, .18, .4 } } })[v]
      for j, q in ipairs(L) do m:ball(q[1], q[2], q[3], q[4], 7, 4, function(k, i) return k == 1 and g[5] or k == 2 and ((i + j) % 3 == 0 and g[4] or g[2]) or (i % 2 == 0 and g[1] or g[3]) end, q[5]) end
      for k = 0, 3 do local a = k * 1.7 + v m:limb(cos(a) * .2, .68, sin(a) * .2, .006, cos(a) * .21, .28 - .06 * (k % 2), sin(a) * .2, .004, g[4], 3) end       -- Lianen
      add("baum" .. v, m)
    end
    do                                         -- Bananenstaude
      local m = new()
      for k = 0, 6 do
        local a = k * 2 * pi / 7
        local dx, dz, c = cos(a), sin(a), k % 2 == 0 and g[2] or g[4]
        local function q(r, y, w) return { dx * r - dz * w, y, dz * r + dx * w }, { dx * r + dz * w, y, dz * r - dx * w } end
        local a1, a2 = q(.04, .05, .03) local b1, b2 = q(.38, .80, .17) local c1, c2 = q(.82, .60, .02)
        sheet(m, c, a1, a2, b2, b1) sheet(m, c, b1, b2, c2, c1)
      end
      add("staude", m)
    end
    do                                         -- Farn
      local m = new()
      for k = 0, 6 do
        local a = k * 2 * pi / 7
        local dx, dz, w = cos(a), sin(a), .09
        sheet(m, k % 2 == 0 and g[4] or g[2], { dx * .03 - dz * w, .05, dz * .03 + dx * w }, { dx * .03 + dz * w, .05, dz * .03 - dx * w }, { dx * .5 + dz * w, .52, dz * .5 - dx * w }, { dx * .5 - dz * w, .52, dz * .5 + dx * w })
        sheet(m, k % 2 == 0 and g[2] or g[1], { dx * .5 - dz * w, .52, dz * .5 + dx * w }, { dx * .5 + dz * w, .52, dz * .5 - dx * w }, { dx * .95, .30, dz * .95 }, { dx * .95, .30, dz * .95 })
      end
      add("farn", m)
    end
    for v, col in ipairs({ rgb(250, 96, 150), rgb(255, 176, 56), rgb(186, 110, 240) }) do                                        -- Blueten
      local m = new()
      for k = 0, 2 do
        local a = k * 2.1 + v
        local x, z, y = cos(a) * .3, sin(a) * .3, .6 + .14 * (k % 2)
        m:limb(x * .3, 0, z * .3, .03, x, y, z, .02, g[1], 3)
        for j = 0, 4 do
          local t = j * 2 * pi / 5
          local ex, ez = cos(t), sin(t)
          sheet(m, col, { x + ex * .03, y, z + ez * .03 }, { x + ex * .14 - ez * .09, y + .07, z + ez * .14 + ex * .09 }, { x + ex * .25, y + .05, z + ez * .25 }, { x + ex * .14 + ez * .09, y + .07, z + ez * .14 - ex * .09 })
        end
        m:prism(4, x, z, y, .06, y + .07, .03, rgb(255, 232, 110), rgb(255, 232, 110))
      end
      for k = 0, 4 do local a = k * 1.26 sheet(m, g[2], { cos(a) * .1, .02, sin(a) * .1 }, { cos(a + .5) * .3, .25, sin(a + .5) * .3 }, { cos(a) * .55, .32, sin(a) * .55 }, { cos(a - .5) * .3, .25, sin(a - .5) * .3 }) end
      add("bluete" .. v, m)
    end
    do                                         -- Bambusgruppe: hoch und schlank, steht vor den gemalten Waenden
      for v = 1, 2 do
        local m = new()
        local cane = { rgb(150, 178, 84), rgb(116, 156, 70), rgb(176, 190, 104) }
        for k = 0, 5 do
          local a = k * 2.4 + v
          local r = .07 + .035 * k
          local x, z, h = cos(a) * r, sin(a) * r, .80 + .2 * ((k * 3 + v) % 4) / 3
          local lx, lz = cos(a) * .10, sin(a) * .10
          m:limb(x, 0, z, .014, x + lx, h, z + lz, .009, cane[k % 3 + 1], 3)
          for j = 1, 2 do
            local t = .38 + .27 * j
            local b = a + j * 2.2
            local px, py, pz, dx, dz = x + lx * t, h * t, z + lz * t, cos(b), sin(b)
            sheet(m, (k + j) % 3 == 0 and g[5] or (k + j) % 3 == 1 and g[4] or g[2], { px, py, pz }, { px + dx * .15 - dz * .06, py + .07, pz + dz * .15 + dx * .06 }, { px + dx * .30, py - .05, pz + dz * .30 }, { px + dx * .15 + dz * .06, py + .02, pz + dz * .15 - dx * .06 })
          end
        end
        add("bambus" .. v, m)
      end
    end
    for v = 1, 4 do                            -- hoher Busch: dunkler Kern, darum grosse Blaetter; 3 und 4 mit Blueten
      local m = new()
      local dot = v == 3 and rgb(255, 122, 84) or v == 4 and rgb(255, 214, 92)
      m:ball(0, .34, 0, .34, 6, 3, function(k, i) return (i + v) % 2 == 0 and g[1] or g[3] end, 1.05)
      for ring, q in ipairs({ { 6, .22, .12, .52, .50, .80, .24, .20 }, { 5, .16, .40, .42, .84, .72, .62, .17 }, { 4, .05, .62, .20, 1.08, .44, 1.02, .13 } }) do      -- Zahl, innen (r, y), Mitte, Spitze, Breite
        for k = 0, q[1] - 1 do
          local a = (k + .5 * (ring % 2)) * 2 * pi / q[1] + v * 1.3 + ring
          local e = 1 + .14 * sin(k * 2.7 + v + ring)
          local dx, dz, w = cos(a), sin(a), q[8]
          local c = ring == 3 and (k % 2 == 0 and g[5] or g[4]) or ring == 2 and (k % 2 == 0 and g[2] or g[4]) or (k % 2 == 0 and g[1] or g[2])
          sheet(m, c, { dx * q[2], q[3], dz * q[2] }, { (dx * q[4] - dz * w) * e, q[5] * e, (dz * q[4] + dx * w) * e }, { dx * q[6] * e, q[7] * e, dz * q[6] * e }, { (dx * q[4] + dz * w) * e, q[5] * e, (dz * q[4] - dx * w) * e })
          if dot and ring < 3 and k % 2 == 0 then
            local x, y, z, u = dx * q[6] * .86, q[7] * e + .12, dz * q[6] * .86, .062
            m:prism(5, x, z, y - .03, u, y + .03, u * .35, dot, rgb(255, 240, 160))
          end
        end
      end
      add("busch" .. v, m)
    end
    for v = 1, 2 do                            -- Stamm bis ins Blaetterdach, mit Brettwurzeln und Liane
      local m = new()
      m:limb(0, 0, 0, .055, .03 * v - .045, 1, .02, .036, bark[v], 6)
      for k = 0, 3 do local a = k * pi / 2 + v m:limb(cos(a) * .15, -.02, sin(a) * .15, .012, cos(a) * .02, .24, sin(a) * .02, .03, bark[v % 3 + 1], 3) end
      m:limb(.075, .05, .02, .009, -.05, 1, .05, .008, g[4], 3)
      add("stamm" .. v, m)
    end
    for v = 1, 2 do                            -- Kronendach in der Ferne
      local m = new():ball(0, .1, 0, 1, 7, 4, function(k, i) return k == 1 and g[4] or k == 2 and ((i + v) % 3 == 0 and g[2] or g[1]) or g[3] end, .7)
      m:ball(.7, -.05, .4, .7, 6, 4, function(k, i) return k == 1 and g[2] or g[(i + v) % 2 * 2 + 1] end, .7)
      add("krone" .. v, m)
    end
  end

  --- Pflanze setzen; faces zaehlt mit
  function N.plant(name, x, z, h, y, maxD)
    local m = mesh[name]
    if not (m and m[1] and m[1] > 0) then return false end
    if r3d.add_mesh(m[1], x + OX, y or N.lie(x, z) - .4, z + OZ, K.rnd() * 6.28, h, maxD or 0) == false then return false end
    K.count = K.count + m[2]
    return true
  end

  local KEEP = {                               -- hier bleibt es frei: Blick auf Statue, Bruecke, Hof { x, z, Radius }
    { 0, -110, 26 }, { 0, -70, 24 }, { 0, 60, 60 }, { 0, 180, 62 }, { 92, 0, 26 }, { -96, -20, 26 }, { -190, -160, 27 }, { -66, 100, 16 }, { 40, 60, 20 }, { 32, 100, 40 },
  }
  local function open(x, z, r)
    if abs(z - zc(x)) < EDGE + 4 then return false end
    for _, c in ipairs(KEEP) do if (x - c[1]) ^ 2 + (z - c[2]) ^ 2 < c[3] ^ 2 then return false end end
    local d = N.nearRoad(x, z)
    if d < r then return false end
    local inside = false                        -- nicht vor ein Felstor
    for _, m in ipairs(S14.hoehle.mouths or {}) do if (x - m[1]) ^ 2 + (z - m[2]) ^ 2 < 24 ^ 2 then inside = true end end
    return not inside, d
  end

  --- Freier Platz bis zum naechsten Fahrbahnrand, alle Bahnen zaehlen
  local function clear(x, y, z)
    local best = 60
    local function test(list, a, b)
      for i = a, b, 2 do
        local s = list[i]
        if abs(s.wy - y) < 14 then best = min(best, sqrt((s.wx - OX - x) ^ 2 + (s.wz - OZ - z) ^ 2) - s.hw) end
      end
    end
    test(G.segs, 1, G.NUM_SEGS)
    for _, rt in ipairs(G.ROUTES.list) do test(rt.segs, rt.from, rt.to) end
    return best
  end

  function N.forest()
    N.thicket()
    if not full() then return N.forestLite() end
    defs()
    local spots, n = {}, 0
    local function gap(x, z, r) for _, q in ipairs(spots) do if (q[1] - x) ^ 2 + (q[2] - z) ^ 2 < r * r then return false end end return true end
    for _ = 1, 1500 do                         -- grosse Baeume an der Bahn
      local x, z = -235 + 470 * K.rnd(), -375 + 700 * K.rnd()
      local ok, d = open(x, z, 8)
      if ok and d < 46 and n < 66 and gap(x, z, 16) then
        spots[#spots + 1], n = { x, z }, n + 1
        N.plant("baum" .. 1 + floor(K.rnd() * 4), x, z, 30 + K.rnd() * 22, nil, 185)
      end
    end
    N.trees = n
    N.low = 0
    local far = 0
    for _ = 1, 1500 do                         -- dahinter nur das Kronendach
      local x, z = -258 + 516 * K.rnd(), -400 + 740 * K.rnd()
      local ok, d = open(x, z, 24)
      if ok then each(caves.all, x, z, function(c, d2) if d2 < c[4] + 15 then ok = false end end) end      -- sonst haengt die Krone durch die Hoehlendecke
      if ok and far < 60 and gap(x, z, 17) then
        spots[#spots + 1], far = { x, z }, far + 1
        local y = N.lie(x, z)
        N.plant("krone" .. 1 + far % 2, x, z, 9 + K.rnd() * 7, y + 4 + K.rnd() * 5, 260)
      end
    end
    -- Unterholz dicht am Rand, in kleinen Gruppen, je Gegend andere Pflanzen
    local MIX = { [S14.Z.ALLEE] = { "farn", "bluete1", "farn" }, [S14.Z.PFAD] = { "farn", "staude", "bluete2", "farn", "staude" }, [S14.Z.UFER] = { "staude", "farn", "bluete3", "staude" }, [S14.Z.STEG] = { "farn", "bluete3", "staude" } }
    N.low = 0
    local function fringe(list, from, to)
      for i = from, to, 2 do
        local s = list[i]
        local mixd = MIX[s.zone]
        if mixd and not s.cave and not s.gap then
          for side = -1, 1, 2 do
            if K.rnd() < (s.thick and .62 or .92) then
              local o = side * (s.hw + 3.4 + 7.5 * K.rnd() ^ 1.5)
              local x, z = s.wx - OX + s.rx * o, s.wz - OZ + s.rz * o
              if N.nearRoad(x, z) > 2.7 and abs(z - zc(x)) > EDGE + 3 and not N.inWay(x, N.lie(x, z) + 2, z, 2.4) then
                local kind = mixd[1 + floor(K.rnd() * #mixd)]
                local h = kind == "farn" and 3.4 + K.rnd() * 2.6 or kind == "staude" and 5.5 + K.rnd() * 3 or 2.6 + K.rnd() * 1.6
                local reach = h * (kind == "staude" and .62 or kind == "farn" and .7 or .5)          -- Blaetter haengen nicht ueber den Zaun
                for _ = 1, 5 do if clear(x, s.wy, z) > reach + .9 then break end x, z = x + s.rx * side, z + s.rz * side end
                if clear(x, s.wy, z) > reach + .9 and N.plant(kind, x, z, h, nil, 120) then N.low = N.low + 1 end
              end
            end
          end
        end
      end
    end
    fringe(G.segs, 1, G.NUM_SEGS)
    for _, rt in ipairs({ S14.klappe, S14.steg }) do fringe(rt.segs, rt.from + 4, rt.to - 4) end
    -- Lianenvorhaenge an den Felskanten
    for x = -230, 230, 8 do for s = -1, 1, 2 do
      if K.rnd() < .45 then
        local z = zc(x) + s * (EDGE - .6)
        if N.nearRoad(x, z) > 3 then
        local y, l = N.lie(x, zc(x) + s * (EDGE + .1)), 8 + K.rnd() * 22
        K.maxD = 240
        K.quad({ x - .35, y + .5, z }, { x + .35, y + .5, z }, { x + .5, y - l, z - s * l * .16 }, { x - .3, y - l, z - s * l * .16 }, K.rnd() < .5 and { 70, 140, 60 } or { 104, 166, 74 }, nil, 1, 1, { 0, .3, -s })
        end
      end
    end end
    K.maxD = 0
  end

  -- ===== Dickicht: Blaetterdach und gemalte Waldwaende =====
  -- Hier sieht man den Himmel nur durch Luecken. Der Blick geht erst an Schlucht, Tempelhof und Allee wieder auf.
  -- { Bahn, von (x, z), bis (x, z), Bild der Waende, halbe Breite }
  local THICKET = {
    { "main", 22, -118, 129, -92, "s14Wald", 25 }, { "main", -134, -112, -92, -234, "s14Bambus", 24 }, { "main", -46, -340, -14, -341, "s14Bluete", 22 },
    { "klappe", 40, -106, 110, -86, "s14Bluete", 16 }, { "steg", -72, -108, -86, -186, "s14Wald", 17 },
  }
  local ARCH = { { -1, 0 }, { -1, 12 }, { -.78, 19 }, { -.36, 24 }, { .06, 25.5 }, { .42, 23.5 }, { .80, 18.5 }, { 1, 12 }, { 1, 0 } }

  --- Liegt der Punkt (x, y, z) im Freiraum irgendeiner Bahn? own = Bahn, zu der er selbst gehoert
  local function inWay(x, y, z, r)
    local function test(list, a, b)
      for i = a, b, 2 do
        local s = list[i]
        local d = (s.wx - OX - x) ^ 2 + (s.wz - OZ - z) ^ 2
        if d < (s.hw + r) ^ 2 and y > s.wy - 3 and y < s.wy + 11 then return true end
      end
    end
    if test(G.segs, 1, G.NUM_SEGS) then return true end
    for _, rt in ipairs(G.ROUTES.list) do if test(rt.segs, rt.from, rt.to) then return true end end
    return false
  end
  N.inWay = inWay

  -- Volle Fassung: Vor jeder gemalten Wand stehen echte Pflanzen, das Bild fuellt nur die Luecken dazwischen.
  local HEDGE = {
    s14Wald = { "busch1", "stamm1", "busch2", "staude", "busch1", "stamm2", "bambus1" },
    s14Bambus = { "bambus1", "bambus2", "busch2", "bambus1", "bambus2", "stamm1" },
    s14Bluete = { "busch3", "stamm2", "busch4", "staude", "busch3", "busch1" },
  }
  local SIZE = { bus = { 7.5, 3, .62 }, sta = { 17, 3, .16 }, bam = { 12, 3, .26 } }                  -- Hoehe, Streuung, Radius je Hoehe
  local function hedge(kind, x0, z0, x1, z1, s, side)
    local len = sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2)
    local n = max(1, floor(len / 5.4 + .5))
    for k = 0, n - 1 do
      local t = (k + .5) / n
      N.hedgeNr = N.hedgeNr + 1
      local list = HEDGE[kind]
      local name = list[N.hedgeNr % #list + 1]
      local d = name == "staude" and { 6.5, 2, .6 } or SIZE[name:sub(1, 3)]
      local h = d[1] + d[2] * K.rnd()
      local inn = 2 + 2.2 * K.rnd()
      for _ = 1, 4 do                          -- notfalls naeher an die Wand
        local x, z = x0 + (x1 - x0) * t - s.rx * side * inn, z0 + (z1 - z0) * t - s.rz * side * inn
        if abs(z - zc(x)) > EDGE + 2 and clear(x, s.wy, z) > h * d[3] + 1.4 then
          if N.plant(name, x, z, h, nil, 135) then N.hedges = N.hedges + 1 end
          break
        end
        inn, h = inn - 1.2, h * .88
      end
    end
  end

  function N.thicket()
    local spr = G.R3H.spr
    if not r3d.add_quad_sprite then return end
    N.walls, N.leaves, N.beams, N.hedges, N.hedgeNr = 0, 0, {}, 0, 0
    local step = full() and 5 or 9
    if full() then defs() end
    for t, th in ipairs(THICKET) do
      local rt = th[1] ~= "main" and S14[th[1]]
      local list = rt and rt.segs or G.segs
      local lo, hi = rt and rt.from or 1, rt and rt.to or G.NUM_SEGS
      local i0, i1 = S14.wege.near(list, lo, hi, th[2], th[3]), S14.wege.near(list, lo, hi, th[4], th[5])
      local prev
      for i = i0, i1 + step - 1, step do
        local s = list[min(i, i1)]
        local ring = {}
        local push = { [-1] = 0, [1] = 0 }     -- so weit rueckt die Wand nach aussen, bis sie von jeder Bahn genug Abstand hat
        if full() then for side = -1, 1, 2 do
          for o = 0, 14, 2 do
            local w = side * (th[7] + o)
            push[side] = o
            if clear(s.wx - OX + s.rx * w, s.wy, s.wz - OZ + s.rz * w) > 11 then break end
          end
        end end
        for k, a in ipairs(ARCH) do
          s.thick = true
          local wob = (k > 2 and k < 8) and (sin(i * .7 + k * 2.1 + t) * 1.7) or 0
          local off = a[1] * th[7] + (abs(a[1]) == 1 and a[1] * push[a[1]] or 0)
          local x, z = s.wx - OX + s.rx * off + s.tx * wob, s.wz - OZ + s.rz * off + s.tz * wob
          local y = a[2] == 0 and N.lie(x, z) - 3 or s.wy + a[2] * (rt and .84 or 1) + wob
          ring[k] = { x, y, z }
        end
        if prev then
          for k = 1, #ARCH - 1 do
            local a, b, c, d = prev[k], prev[k + 1], ring[k + 1], ring[k]
            local mx, my, mz = (a[1] + b[1] + c[1] + d[1]) / 4, (a[2] + b[2] + c[2] + d[2]) / 4, (a[3] + b[3] + c[3] + d[3]) / 4
            local wall = k == 1 or k == #ARCH - 1
            local pic = wall and spr[th[6]] or spr.s14Laub
            local use = pic and abs(mz - zc(mx)) > EDGE + 3
            if wall then
              if k == 1 then a, b, c, d = b, c, d, a else a, b, c, d = c, b, a, d a, b, c, d = b, a, d, c end
              for q = 0, 6 do if use and inWay(b[1] + (a[1] - b[1]) * q / 6, s.wy + 3, b[3] + (a[3] - b[3]) * q / 6, 4) then use = false end end
              if use and (full() and clear(mx, s.wy, mz) < 7 or N.nearRoad(mx, mz) < 5) then use = false end
            elseif use then
              for _, q in ipairs({ a, b, c, d }) do for t = 0, 1, .5 do
                if inWay(mx + (q[1] - mx) * t, my + (q[2] - my) * t, mz + (q[3] - mz) * t, 2.5) then use = false end
              end end
              if not use or inWay(mx, my, mz, 7) then use = false
              elseif (i * 7 + k * 13 + t) % (full() and 6 or 1e6) == 0 then                         -- Luecke: hier faellt Licht herein
                use = false
                N.beams[#N.beams + 1] = { mx, my, mz, s.wy }
              end
            end
            if use then
              r3d.add_quad_sprite(pic, a[1] + OX, a[2], a[3] + OZ, b[1] + OX, b[2], b[3] + OZ, c[1] + OX, c[2], c[3] + OZ, d[1] + OX, d[2], d[3] + OZ, full() and 210 or 120, 1)
              K.count = K.count + 1
              if wall then
                N.walls = N.walls + 1
                if full() then hedge(th[6], a[1], a[3], b[1], b[3], s, k == 1 and -1 or 1) end
              else N.leaves = N.leaves + 1 end
            end
          end
        end
        prev = ring
      end
    end
  end

  --- Tab5: gemalter Wald als Tapete beiderseits der offenen Bahn, davor einzelne Bilder
  function N.forestLite()
    local spr = G.R3H.spr
    local segs, n = G.segs, 0
    N.panels = 0
    for side = -1, 1, 2 do
      local i = 6
      while i < G.NUM_SEGS - 8 do
        local a, b = segs[i], segs[i + 8]
        local step = 8
        if not a.cave and not b.cave and not a.gap and not b.gap and a.zone ~= S14.Z.HOF and a.zone ~= S14.Z.BRUECKE then
          local off = 24
          local x0, z0, x1, z1 = a.wx - OX + a.rx * side * (a.hw + off), a.wz - OZ + a.rz * side * (a.hw + off), b.wx - OX + b.rx * side * (b.hw + off), b.wz - OZ + b.rz * side * (b.hw + off)
          local ok = N.nearRoad(x0, z0) > 11 and N.nearRoad(x1, z1) > 11 and N.nearRoad((x0 + x1) / 2, (z0 + z1) / 2) > 11 and abs(z0 - zc(x0)) > EDGE + 2 and abs(z1 - zc(x1)) > EDGE + 2
          local w = sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2)
          if ok and w > 8 and spr.s14Wald and r3d.add_quad_sprite then
            local y0, y1, h = N.lie(x0, z0) - 2, N.lie(x1, z1) - 2, 24
            if side > 0 then x0, z0, x1, z1, y0, y1 = x1, z1, x0, z0, y1, y0 end
            r3d.add_quad_sprite(spr.s14Wald, x0 + OX, y0 + h, z0 + OZ, x1 + OX, y1 + h, z1 + OZ, x1 + OX, y1, z1 + OZ, x0 + OX, y0, z0 + OZ, 230, 1)
            K.count, N.panels = K.count + 1, N.panels + 1
          end
        end
        i = i + step
      end
    end
    for _ = 1, 1500 do
      local x, z = -230 + 460 * K.rnd(), -370 + 640 * K.rnd()
      local ok, d = open(x, z, 3.5)
      if ok and d < 14 and n < 150 then
        n = n + 1
        local big = d > 6 and n % 3 == 0
        local pic = big and spr.s14Baum or spr.s14Farn
        if pic then r3d.add_prop(pic, x + OX, N.lie(x, z) - .5, z + OZ, big and 24 + K.rnd() * 8 or 4.5 + K.rnd() * 3, big and 170 or 110) end
      end
    end
  end
  return N
end
