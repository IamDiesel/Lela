-- Lola-Kart 3D · Strecke 16 (Miaukyo): Stadtboden, Kanal, Berge, Tunnelhuegel, Baeume
--
-- Die Stadt ist eben (y = 0), der Kanal ein Graben darin. Noerdlich davon steigt das Gelaende: Jeder Punkt richtet sich nach den
-- Hoehen der Bahnen in seiner Naehe (N.ground) und bleibt knapp darunter, so liegt die Passstrasse ueberall auf dem Hang.
-- Koordinaten: Stadt-Koordinaten (S16.P rechnet Punkte des Streckenplans um), x = Osten, z = Norden.
return function(G, S16, K)
  local N = {}
  local sin, cos, pi, abs, floor, min, max, sqrt = math.sin, math.cos, math.pi, math.abs, math.floor, math.min, math.max, math.sqrt
  local T, P, Z, full = K.T, S16.P, S16.Z, S16.full
  local OX, OZ = K.OX, K.OZ

  N.CANAL = { x0 = -30, x1 = 330, z0 = -132, z1 = -102, y = -3.4 }        -- y = Wasserspiegel
  local X0, X1, Z0, ZM, Z1 = -340, 330, -306, -24, 264                      -- ab ZM beginnt das Huegelraster

  local function smooth(t) t = G.clamp(t, 0, 1) return t * t * (3 - 2 * t) end
  --- 0 = Stadt, 1 = Berg
  local function hilly(x, z)
    local a = -2 - 20 * smooth((x - 120) / 50)                 -- im Osten beginnt der Hang frueher, dort landet die Autobahn
    return smooth((z - a) / (x > 120 and 34 or 26))
  end

  local roads = {}                                             -- { x, z, Hoehe des Bodens, halbe Breite, Nummer }
  local function collect(segs)
    for i = 1, G.NUM_SEGS, 2 do
      local s = segs[i]
      local y = s.wy
      if i <= S16.parkOut or s.zone == Z.AUTO then y = G.clamp((i - S16.tunA + 20) / 14, 0, 1) * s.wy if i <= S16.parkOut then y = 0 end end
      roads[#roads + 1] = { s.wx - OX, s.wz - OZ, y, s.hw, i }
    end
    for i = S16.rinne.from, S16.rinne.to, 2 do local s = S16.rinne.segs[i] roads[#roads + 1] = { s.wx - OX, s.wz - OZ, s.wy, s.hw, i } end
  end

  local function wave(x, z) return sin(x * .043 + 1.3) * cos(z * .051 - .6) + .5 * sin(x * .11 + z * .07) end
  --- Hoehe des Bodens
  function N.ground(x, z)
    local m = hilly(x, z)
    if m <= 0 then return 0 end
    local sw, sy, best = 0, 0, 1e9
    for _, r in ipairs(roads) do
      local d = sqrt((x - r[1]) ^ 2 + (z - r[2]) ^ 2) - r[4] - 2
      if d < best then best = d end
      d = max(0, d) + 2
      local w = 1 / (d * d * d)
      sw, sy = sw + w, sy + w * r[3]
    end
    local y = sy / sw
    local out = max(smooth((z - 196) / 30), smooth((x - 238) / 30), smooth((-62 - x) / 40) * .6)
    y = y + out * smooth((best - 10) / 46) * (16 + 9 * wave(x, z)) + smooth((best - 6) / 20) * 1.6 * wave(x * 2, z * 2)
    return y * m - .9 * min(1, m * 2)
  end

  -- Die Hoehe zwischen den Rasterpunkten, so wie der Boden gezeichnet ist (damit nichts schwebt)
  local grid = {}
  local function node(i, j)
    local k = i * 4096 + j
    local y = grid[k]
    if not y then y = N.ground(X0 + i * N.step, ZM + j * N.step) grid[k] = y end
    return y
  end
  function N.lie(x, z)
    if z < ZM then return 0 end
    local u, v = (x - X0) / N.step, (z - ZM) / N.step
    local i, j = floor(u), floor(v)
    u, v = u - i, v - j
    return (node(i, j) * (1 - u) + node(i + 1, j) * u) * (1 - v) + (node(i, j + 1) * (1 - u) + node(i + 1, j + 1) * u) * v
  end

  --- Abstand zum naechsten Fahrbahnrand und der Punkt dort
  function N.nearRoad(x, z)
    local best, hit = 1e9, nil
    for _, r in ipairs(roads) do
      local d = sqrt((x - r[1]) ^ 2 + (z - r[2]) ^ 2) - r[4]
      if d < best then best, hit = d, r end
    end
    return best, hit
  end
  --- Ist um (x, z) im Umkreis r Platz?
  function N.free(x, z, r)
    if N.nearRoad(x, z) < r + 1.8 then return false end
    for _, rt in ipairs({ S16.laden, S16.dach, S16.unten }) do
      for i = rt.from, rt.to, 2 do local s = rt.segs[i] if (s.wx - OX - x) ^ 2 + (s.wz - OZ - z) ^ 2 < (s.hw + r + 2) ^ 2 then return false end end
    end
    local c = N.CANAL
    if x > c.x0 - r - 2 and x < c.x1 and z > c.z0 - r - 2 and z < c.z1 + r + 2 then return false end
    for _, t in ipairs(S16.taken) do if (x - t[1]) ^ 2 + (z - t[2]) ^ 2 < (r + t[3]) ^ 2 then return false end end
    return true
  end
  function N.take(x, z, r) S16.taken[#S16.taken + 1] = { x, z, r } end

  ---------------------------------------------------------------------------
  -- Boden
  ---------------------------------------------------------------------------
  local PAVE, PAVE2 = { 176, 180, 204 }, { 160, 164, 190 }
  local function city()
    local c, st = N.CANAL, full() and 42 or 84
    K.solid, K.maxD = true, 0
    local function tile(x0, z0, x1, z1, k)
      if x1 - x0 < .1 or z1 - z0 < .1 then return end
      K.quad({ x0, 0, z1 }, { x1, 0, z1 }, { x1, 0, z0 }, { x0, 0, z0 }, k % 2 == 0 and PAVE or PAVE2, T.PAVE, (x1 - x0) / 9, (z1 - z0) / 9, { 0, 1, 0 })
    end
    local function strip(z0, z1, x0, x1)
      local n = max(1, floor((z1 - z0) / st + .5))
      for j = 0, n - 1 do
        local k = 0
        for x = x0, x1 - 1, st do k = k + 1 tile(x, z0 + (z1 - z0) * j / n, min(x1, x + st), z0 + (z1 - z0) * (j + 1) / n, k + j) end
      end
    end
    strip(Z0, c.z0, X0, X1) strip(c.z0, c.z1, X0, c.x0) strip(c.z1, ZM, X0, X1)
    -- Kanal: Mauern, Wasser
    local q, w = { 132, 128, 150 }, c.y
    for x = c.x0, c.x1 - 1, full() and 24 or 60 do
      local e = min(c.x1, x + (full() and 24 or 60))
      K.quad({ x, w, c.z1 }, { e, w, c.z1 }, { e, w, c.z0 }, { x, w, c.z0 }, K.WHITE, T.WATER, 2, 2.5, { 0, 1, 0 })
      for _, s in ipairs({ { c.z0, 1 }, { c.z1, -1 } }) do
        K.panel(x, s[1], e, s[1], w - .4, .05, q, T.ROCK, (e - x) / 8, .5, { 0, s[2] })
        for u = x, e - 1, full() and 6 or 60 do local v = min(e, u + (full() and 6 or 60)) if N.nearRoad((u + v) / 2, s[1]) > 3.4 then K.box(u, .0, s[1] - (s[2] > 0 and .9 or 0), v, .45, s[1] + (s[2] > 0 and 0 or .9), { 196, 192, 210 }) end end
      end
    end
    K.panel(c.x0, c.z0, c.x0, c.z1, w - .4, .05, q, T.ROCK, 4, .5, { 1, 0 })
    K.solid = false
  end

  local GREEN, ROCK = { { 214, 232, 206 }, { 232, 244, 216 }, { 198, 220, 196 } }, { 214, 206, 210 }
  local function hills()
    local st = N.step
    local ni, nj = floor((X1 - X0) / st), floor((Z1 - ZM) / st)
    local a, b = S16.at(800, 438, S16.pass), S16.under
    K.solid, K.maxD = true, 0
    for i = 0, ni - 1 do for j = 0, nj - 1 do
      local x, z = X0 + i * st, ZM + j * st
      local y00, y10, y11, y01 = node(i, j), node(i + 1, j), node(i + 1, j + 1), node(i, j + 1)
      if not (S16.inTunnel and S16.inTunnel(x + st / 2, z + st / 2)) then
        local lo, hi = min(y00, y10, y11, y01), max(y00, y10, y11, y01)
        local flat = hi < .05 and lo > -.05
        local col, tex = GREEN[(i * 7 + j * 3) % 3 + 1], T.GRASS
        if flat then col, tex = PAVE, T.PAVE
        elseif hi - lo > st * .95 then col, tex = ROCK, T.ROCK
        else
          local d, hit = N.nearRoad(x + st / 2, z + st / 2)
          if hit[5] > a - 14 and hit[5] < b - 4 and d < 16 then col = (i + j) % 2 == 0 and { 255, 214, 232 } or { 246, 226, 226 } end      -- Blueten auf dem Waldboden
        end
        K.quad({ x, y01, z + st }, { x + st, y11, z + st }, { x + st, y10, z }, { x, y00, z }, col, tex, st / 12, st / 12, { 0, 1, 0 })
      end
    end end
    K.solid = false
  end

  ---------------------------------------------------------------------------
  -- Tunnel: innen Roehre mit Lichtbaendern, aussen ein Huegel darueber
  ---------------------------------------------------------------------------
  local function tunnel(segs)
    local a, b, step = S16.tunA, S16.tunB, full() and 2 or 4
    local function inner(w) return { { -w, -.2 }, { -w, 4.6 }, { -w * .62, 7.8 }, { w * .62, 7.8 }, { w, 4.6 }, { w, -.2 } } end
    local function outer(w) return { { -w - 17, -5 }, { -w - 8, 5 }, { -w * .7, 11 }, { w * .7, 11.5 }, { w + 8, 5 }, { w + 17, -5 } } end
    local function p(s, q) return { s.wx - OX + s.rx * q[1], s.wy + q[2], s.wz - OZ + s.rz * q[1] } end
    K.maxD = 0
    for i = a, b - 1, step do
      local s, q = segs[i], segs[min(b, i + step)]
      local I, J, O, Q = inner(s.hw + 1.3), inner(q.hw + 1.3), outer(s.hw), outer(q.hw)
      K.solid = true
      K.maxD = 230
      for k = 1, 5 do
        local mx, my = (I[k][1] + I[k + 1][1]) / 2, (I[k][2] + I[k + 1][2]) / 2
        K.quad(p(q, J[k]), p(q, J[k + 1]), p(s, I[k + 1]), p(s, I[k]), k == 3 and { 150, 146, 168 } or (k == 1 or k == 5) and { 232, 206, 160 } or { 196, 180, 168 }, T.PAVE, 1, 1, { -s.rx * mx, 4 - my, -s.rz * mx })
      end
      K.maxD = 0
      for k = 1, 5 do
        local mx = (O[k][1] + O[k + 1][1]) / 2
        K.quad(p(q, Q[k]), p(q, Q[k + 1]), p(s, O[k + 1]), p(s, O[k]), GREEN[(i // step + k) % 3 + 1], T.GRASS, 1.2, .8, { s.rx * mx, 8, s.rz * mx })
      end
      K.solid = false
      if full() then                                           -- Lichtbaender an beiden Schultern, jede Kammer eine andere Farbe
        K.maxD = 230
        local c = ({ { 255, 190, 90 }, { 255, 110, 190 }, { 90, 225, 255 } })[i // 6 % 3 + 1]
        for sd = -1, 1, 2 do
          local w = sd * (s.hw + 1.18)
          local v = sd * (q.hw + 1.18)
          K.quad(p(q, { v, 4.9 }), p(s, { w, 4.9 }), p(s, { w, 4.5 }), p(q, { v, 4.5 }), c, T.NEON, 1, 1, { -sd * s.rx, 0, -sd * s.rz })
        end
      end
    end
    K.maxD = 0
    for _, e in ipairs({ { segs[a], -1 }, { segs[b], 1 } }) do -- Portale: gemauert, oben zwei Ohren
      local s, sd = e[1], e[2]
      local I, O = inner(s.hw + 1.3), outer(s.hw)
      local n = { s.tx * sd, 0, s.tz * sd }
      for k = 1, 5 do K.quad(p(s, O[k]), p(s, O[k + 1]), p(s, I[k + 1]), p(s, I[k]), { 190, 178, 186 }, T.ROCK, 2, 1, n) end
      for q = -1, 1, 2 do
        K.tri(p(s, { q * (s.hw * .7 + .8), 11 }), p(s, { q * s.hw * .2, 11.2 }), p(s, { q * s.hw * .62, 15.4 }), { 255, 150, 70 }, n)
        K.tri(p(s, { q * (s.hw * .7 - .1), 11.4 }), p(s, { q * s.hw * .32, 11.5 }), p(s, { q * s.hw * .6, 14.2 }), { 255, 196, 200 }, n)
      end
    end
  end

  function N.build(segs)
    N.step = full() and 8.375 or 22.3
    collect(segs)
    local a, b = S16.tunA, S16.tunB
    S16.inTunnel = function(x, z)                               -- ueber der Roehre liegt kein Gelaende, dort ist der Huegel
      for i = a + 1, b - 1, 2 do local s = segs[i] if (s.wx - OX - x) ^ 2 + (s.wz - OZ - z) ^ 2 < (s.hw + 1) ^ 2 then return true end end
      return false
    end
    city() hills() tunnel(segs)
    S16.inTunnel = nil
  end

  ---------------------------------------------------------------------------
  -- Baeume: Kirschen, Zedern, Buesche
  ---------------------------------------------------------------------------
  local mesh = G.S16Plants                                     -- entstehen einmal je Spielstart
  local function defs()
    if mesh then return end
    mesh = {}
    G.S16Plants = mesh
    local new, rgb = G.M3.newMesh, gfx.rgb
    local function add(name, m)
      mesh[name] = { r3d.mesh_def(m.v, m.f), #m.f // 5 }
      if G.PARTS and G.PARTS.plant then G.PARTS.plant(name, mesh[name][1]) end
    end
    local pk, bark = { rgb(255, 176, 208), rgb(255, 204, 224), rgb(244, 146, 190), rgb(255, 228, 238) }, rgb(92, 62, 66)
    for v = 1, 3 do
      local d = v == 2 and -1 or 1
      local m = new():limb(0, -.03, 0, .040, .05 * d, .34, .02, .026, bark, 6):limb(.05 * d, .32, .02, .022, .26 * d, .58, .05, .010, bark, 4):limb(.05 * d, .33, .02, .022, -.20 * d, .56, -.08, .010, bark, 4)
      local L = ({ { { .05, .74, 0, .25, .8 }, { .28, .62, .06, .19, .8 }, { -.22, .62, -.10, .21, .75 }, { .02, .60, .22, .17, .8 } },
                   { { -.03, .76, .02, .24, .85 }, { -.28, .64, .05, .20, .75 }, { .20, .60, -.08, .20, .8 }, { -.02, .62, -.22, .16, .8 } },
                   { { .06, .70, .03, .28, .7 }, { .30, .58, .0, .17, .8 }, { -.24, .58, -.04, .19, .8 } } })[v]
      for j, q in ipairs(L) do m:ball(q[1], q[2], q[3], q[4], 7, 4, function(k, i) return k == 1 and pk[4] or (i + k + j) % 3 == 0 and pk[3] or (i + k) % 2 == 0 and pk[1] or pk[2] end, q[5]) end
      add("kirsche" .. v, m)
    end
    local g = { rgb(46, 104, 74), rgb(62, 128, 84), rgb(36, 84, 66) }
    for v = 1, 2 do                                            -- Zeder in drei Stufen
      local m = new():limb(0, -.03, 0, .035, 0, .3, 0, .025, rgb(104, 72, 56), 4)
      for k = 0, 2 do m:prism(6, 0, 0, .18 + k * .24, .24 - k * .055, .50 + k * .24, .02, function(i) return (i + k + v) % 2 == 0 and g[1] or i % 3 == 0 and g[3] or g[2] end, g[2]) end
      add("zeder" .. v, m)
    end
    do local m = new() for k = 0, 2 do m:prism(5, -.42 + k * .42, .1 * (k % 2), 0, .26, .74 + .2 * (k % 2), .02, function(i) return i % 2 == 0 and g[1] or g[3] end, g[2]) end add("fernwald", m) end
    do
      local m = new():ball(0, .30, 0, .40, 8, 4, function(k, i) return k == 1 and g[2] or (i + k) % 2 == 0 and g[1] or g[2] end, .8):ball(.34, .22, .06, .26, 6, 3, function(k, i) return i % 2 == 0 and g[2] or g[3] end)
      add("busch", m)
      m = new():ball(0, .28, 0, .36, 8, 4, function(k, i) return (i + k) % 3 == 0 and g[1] or (i + k) % 2 == 0 and pk[3] or rgb(226, 84, 140) end, .8)
      add("azalee", m)
    end
    for v = 1, 2 do                                            -- Bambus
      local m = new()
      for k = 0, 4 do
        local a = k * 1.3 + v
        local x, z = cos(a) * .10, sin(a) * .10
        local u, w = x * 2.2, z * 2.2
        m:limb(x, 0, z, .014, u, 1, w, .007, k % 2 == 0 and rgb(132, 182, 88) or rgb(108, 160, 80), 4)
        for q = 0, 2 do local t = .55 + q * .18 m:ball(x + (u - x) * t + cos(a + q * 2) * .08, t, z + (w - z) * t + sin(a + q * 2) * .08, .085, 4, 2, q % 2 == 0 and rgb(120, 176, 84) or rgb(150, 200, 104), .5) end
      end
      add("bambus" .. v, m)
    end
  end

  function N.plant(name, x, z, h, maxD, y, yaw)
    if not full() then return false end
    defs()
    local m = mesh[name]
    if not (m and m[1] and m[1] > 0) then return false end
    if r3d.add_mesh(m[1], x + OX, (y or N.lie(x, z)) - .05, z + OZ, yaw or K.rnd() * 6.28, h, maxD or 0) == false then return false end
    K.count = K.count + m[2]
    return true
  end
  local function sakura(x, z, h, maxD)
    N.take(x, z, 3)
    if full() then return N.plant("kirsche" .. 1 + floor(K.rnd() * 3), x, z, h, maxD or 180) end
    local spr = G.R3H.spr.s16Sakura
    if spr then G.R3H.addProp(spr, x + OX, N.lie(x, z), z + OZ, h * .95, 190, K.rnd() < .5) end
  end
  N.sakura = sakura

  function N.forest()
    local segs, lo = G.segs, S16.at(742, 314, S16.pass)
    local cnt = { 0, 0, 0 }
    -- Kirschen dicht an der Strasse im Wald, locker am Fluss
    for i = lo + 4, S16.under - 8, full() and 2 or 5 do
      local s = segs[i]
      for sd = -1, 1, 2 do
        for ring = 0, full() and 1 or 0 do
          local o = sd * (s.hw + 9.4 + ring * 8 + 2.5 * K.rnd())       -- Krone (bis 7 breit) bleibt neben der Kamera
          local x, z = s.wx - OX + s.rx * o, s.wz - OZ + s.rz * o
          if N.free(x, z, 2.6) then sakura(x, z, 11 + 5 * K.rnd()) cnt[1] = cnt[1] + 1 end
        end
      end
    end
    local c = N.CANAL
    for x = c.x0 + 6, 150, full() and 13 or 30 do for _, z in ipairs({ c.z0 - 4.5, c.z1 + 4.5 }) do if N.nearRoad(x, z) > 5 and (z > c.z1 or x > 90 or x < -25) then sakura(x, z, 10 + 3 * K.rnd()) cnt[1] = cnt[1] + 1 end end end
    -- Zedern und Ferne am Berg
    for _ = 1, full() and 2600 or 300 do
      local x, z = -210 + 530 * K.rnd(), 14 + 244 * K.rnd()
      local d, hit = N.nearRoad(x, z)
      if d > 5 and hilly(x, z) > .8 and cnt[2] < (full() and 230 or 60) and N.free(x, z, 3.4) then
        local view = hit[5] > S16.pass - 6 and hit[5] < S16.pass + 46 and d < 46 and z < hit[2]      -- am Teehaus bleibt der Blick auf die Stadt frei
        if not view then
          N.take(x, z, d > 30 and 5 or 3.2) cnt[2] = cnt[2] + 1
          if full() then
            if d > 34 then N.plant("fernwald", x, z, 15 + 6 * K.rnd(), 0) else N.plant("zeder" .. 1 + cnt[2] % 2, x, z, 14 + 8 * K.rnd(), 210) end
          elseif G.R3H.spr.s16Zeder then G.R3H.addProp(G.R3H.spr.s16Zeder, x + OX, N.lie(x, z), z + OZ, 14 + 7 * K.rnd(), 200, false) end
        end
      end
    end
    if full() then                                             -- Bambus an der Katzentor-Allee, Azaleen und Buesche an den Kehren
      for i = S16.tunB + 2, S16.pass + 120, 2 do
        local s = segs[i]
        for sd = -1, 1, 2 do
          local o = sd * (s.hw + 3.4 + 3 * K.rnd())
          local x, z = s.wx - OX + s.rx * o, s.wz - OZ + s.rz * o
          local tore = i < S16.pass
          if N.free(x, z, 1.2) and (tore or sin(i * .5) > -.2) and cnt[3] < 150 then
            N.take(x, z, 1.4) cnt[3] = cnt[3] + 1
            if tore then N.plant("bambus" .. 1 + i % 2, x, z, 10 + 5 * K.rnd(), 190) else N.plant(i // 12 % 2 == 0 and "azalee" or "busch", x, z, 2.6 + K.rnd(), 120) end
          end
        end
      end
    end
    S16.parts[#S16.parts + 1] = "Kirschen " .. cnt[1] .. " Zedern " .. cnt[2] .. " Buesche " .. cnt[3]
  end
  return N
end
