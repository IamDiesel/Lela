-- Lola-Kart 3D · Strecke 13: Gelaende, Wald, Ruine und wiederaufgebaute Burg
--
-- Grundriss nach der Tafel an der Dischinger Burg, Hoehen nach dem DGM1 (Datenquelle: LGL, www.lgl-bw.de, dl-de/by-2-0).
-- Koordinaten und Bauteile: tracks/track13_kit.lua. X(m), Z(m) rechnen Meter aus dem Grundriss um.
-- Drei Fassungen: volle Details (Android), sonst groberes Gelaende, wenige einfache Baeume, Burg ohne Fachwerk (Tab5).
return function(G, S13, KIT)
  local B = {}
  local floor, sqrt, sin, cos, abs, min, max, pi = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max, math.pi
  local K = 3.5
  local T, W = KIT.T, KIT.WHITE
  local quad, tri, prism, box, rect, strip, lerp, crenels, rnd = KIT.quad, KIT.tri, KIT.prism, KIT.box, KIT.rect, KIT.strip, KIT.lerp, KIT.crenels, KIT.rnd
  local wood, woodDk, white = { 150, 104, 64 }, { 96, 62, 38 }, { 244, 234, 210 }
  local RED, GOLD, DARK = { 206, 44, 52 }, { 250, 200, 62 }, { 46, 38, 40 }
  local function X(m) return (m - 11) * K end
  local function Z(m) return (m - 7) * K end
  local function full() return G.detail3d >= 2 end
  local function sm(a, b, v) local t = max(0, min(1, (v - a) / (b - a))) return t * t * (3 - 2 * t) end

  ---------------------------------------------------------------------------
  -- Gelaende
  ---------------------------------------------------------------------------
  function B.bach(x) return 192 + 12 * sin(x * 0.021) + 5 * sin(x * 0.05 + 1) + 20 * math.exp(-((x - 136) / 46) ^ 4) end
  --- Halbe Breite des Wassers: Unter den beiden Spruengen ist der Bach ein kleiner Weiher
  function B.bachW(x) return 5 + 26 * math.exp(-((x - 137) / 38) ^ 4) + 9 * math.exp(-((x - 41) / 24) ^ 2) end
  -- Profil nach Osten, gemessen in 3,5 Einheiten je Meter: Graben 4 m tief, Waelle 5 und 6 m ueber dem Burghof, Ebene
  local P = { { -24, -.4 }, { -28, -2 }, { -38, -11 }, { -45, -14 }, { -52, -13 }, { -63, -7 }, { -84, 6 }, { -98, 13.5 }, { -112, 18 }, { -119, 17.5 }, { -133, 14.5 }, { -147, 17.5 }, { -160, 22 }, { -174, 20 }, { -190, 20 }, { -290, 24 } }
  local function ground(x, z)
    -- Himmelsrichtungen im Modell: -z Osten, +z Westen, +x Norden, -x Sueden.
    -- Hoehen nach dem DGM1 des LGL (Datenquelle: LGL, www.lgl-bw.de): im Osten Ebene, im Westen und Norden steil ins Lindental (Bach), im Sueden etwas flacher
    local ex, ez = (x - 6) / 64, (z - 6) / 50
    local r = sqrt(ex * ex + ez * ez)
    local south = max(0, -ex / max(r, .01))
    local h = -0.4 - (84 - 40 * south * south) * sm(0.96, 3.5, r)
    local out = max(0, abs(x - 10) - 60)
    local w = sm(-25 - out * .3, -34 - out * .9, z)
    local side = 1 - sm(80, 130, abs(x - 5))
    local q = P[#P][2] for i = 2, #P do if z >= P[i][1] then local a, b = P[i - 1], P[i] q = b[2] + (a[2] - b[2]) * max(0, min(1, (z - b[1]) / (a[1] - b[1]))) break end end
    q = q - 10 * sm(-20, -90, x) * max(0, 1 - ((z + 47) / 22) ^ 2)
    local e = 20 * sm(-40, -175, z) + 4 * sm(-190, -290, z)
    h = h + (e + (q - e) * side - h) * w
    local bach = abs(z - B.bach(x)) h = min(h, 200) if z > 130 then local bw = B.bachW(x) + 2 local b = 1 - sm(bw, bw + 27, bach) h = h + (-85 - h) * b if z > B.bach(x) + 20 then h = h + 30 * sm(20, 90, z - B.bach(x)) end end
    return h + 0.8 * sin(x * 0.07 + z * 0.05) * sm(0.95, 1.5, r) + 0.6 * cos(z * 0.09 - x * 0.03) * sm(0.95, 1.5, r)
  end
  -- Fahrbahnen im Raster, damit die Suche nach der naechsten schnell geht
  local CELL, REACH, cells = 32, 30, {}
  local function setLines(list)
    cells = {}
    for _, p in ipairs(list) do
      for i = floor((p[1] - REACH) / CELL), floor((p[1] + REACH) / CELL) do
        for k = floor((p[2] - REACH) / CELL), floor((p[2] + REACH) / CELL) do
          local key = i * 1000 + k
          local c = cells[key]
          if not c then c = {} cells[key] = c end
          c[#c + 1] = p
        end
      end
    end
  end
  --- Abstand vom Rand der naechsten Fahrbahn (hoechstens REACH) und ihre Hoehe
  local function nearRoad(x, z)
    local best, y, over, own = REACH, 0, nil, nil
    local here = cells[floor(x / CELL) * 1000 + floor(z / CELL)] or {}
    for _, p in ipairs(here) do
      local d = sqrt((p[1] - x) ^ 2 + (p[2] - z) ^ 2) - p[4]
      if d < best then best, y, over, own = d, p[3], p[5], p[6] end
    end
    return best, y, over, own, here
  end
  B.nearRoad = nearRoad

  local X0, X1, Z0, Z1 = -232, 244, -344, 339
  local ST, H, nx, nz = 9, {}, 0, 0
  local function height(x, z)
    local h = ground(x, z)
    local d, y, over, own, here = nearRoad(x, z)
    if d < 6 and not over then                              -- liegt daneben ein anderer Weg tiefer, richtet sich der Boden nach ihm
      local low = y
      for _, p in ipairs(here) do
        if p[6] ~= own and not p[5] and p[3] < low and y - p[3] < 9 and sqrt((p[1] - x) ^ 2 + (p[2] - z) ^ 2) - p[4] < 6 then low = p[3] end
      end
      y = low
    end
    if over and h < y - 2 then return h end                -- unter der Bruecke bleibt der Graben, die Waelle werden durchstochen
    if over then y = y - 1 end
    local flat = ST * 1.05
    h = h + (y - 0.9 - h) * (1 - sm(flat, flat + 15, d))
    local bw = B.bachW(x)
    if bw > 10 and z > 130 and d > 1.5 then h = h + (-86 - h) * (1 - sm(bw - 4, bw + 6, abs(z - B.bach(x)))) end     -- Weiher unter den Spruengen, bis an die Bahn
    return h
  end

  --- Hoehe des Bodens, wie er gezeichnet ist
  function B.lie(x, z)
    local u, v = (x - X0) / ST, (z - Z0) / ST
    local i, k = max(0, min(nx - 1, floor(u))), max(0, min(nz - 1, floor(v)))
    u, v = u - i, v - k
    return (H[i][k] * (1 - u) + H[i + 1][k] * u) * (1 - v) + (H[i][k + 1] * (1 - u) + H[i + 1][k + 1] * u) * v
  end

  local function rim(a, q)                -- bewaldete Hoehen ringsum
    local e = sm(-.22, -.6, sin(a))                                        -- 1 = Osten, Ebene
    local w = max(0, sin(a))
    local tal = -72 + 17 * w * q + 9 * q + 5 * sin(a * 3 + 1) * q
    return tal + (20 + 6 * q + 3 * sin(a * 5) * q - tal) * e
  end
  local function far(a, q, k) local r = 265 + q * 75 return { 10 + cos(a) * r * 1.15, rim(a, q) + (k or 0), -5 + sin(a) * r * 1.1 } end

  --- Vergisst Hoehenraster und Fahrbahnen, sobald eine andere Strecke geladen wird
  function B.release() H, cells, nx, nz = {}, {}, 0, 0 end

  --- Wiese statt Laub: Turnierplatz auf der Ebene und die Ufer des Bachs
  local function isMeadow(x, z)
    return z < -165 and x > -138 and x < 192 or z > 96 and z > B.bach(x) - 34 - 12 * sin(x * .05) and z < B.bach(x) + 96 + 10 * sin(x * .06)
  end

  local function buildGround(lines)
    KIT.solid = true
    ST = full() and 9 or 18
    -- Tab5: Der Talboden verschwindet von der Ebene aus hinter dem Burgberg, ab 300 Einheiten faellt er weg
    local function quad(p, q, r, t, ...)
      KIT.maxD = not full() and max(p[2], q[2], r[2], t[2]) < -30 and 300 or 0
      KIT.quad(p, q, r, t, ...)
      KIT.maxD = 0
    end
    nx, nz = floor((X1 - X0) / ST), floor((Z1 - Z0) / ST)
    H = {}
    for i = 0, nx do H[i] = {} for k = 0, nz do H[i][k] = height(X0 + i * ST, Z0 + k * ST) end end
    -- Wo die Bahn steil faellt (Landung unter dem Wehrgang), staende das grobe Raster sonst durch sie hindurch
    for i, p in ipairs(lines) do
      local q = lines[i + 1]
      local dx, dz = q and q[1] - p[1] or 0, q and q[2] - p[2] or 0
      local l = sqrt(dx * dx + dz * dz)
      if q and q[6] == p[6] and not p[5] and l > .1 and l < 12 then
        for u = 0, .75, .25 do
          for w = -.9, .9, .3 do
            local o = w * p[4] / l
            local x, z, y = p[1] + dx * u - dz * o, p[2] + dz * u + dx * o, p[3] + (q[3] - p[3]) * u
            local d = B.lie(x, z) - (y - .35)
            if d > 0 then
              local a, b = floor((x - X0) / ST), floor((z - Z0) / ST)
              for m = 0, 1 do for n = 0, 1 do if H[a + m] and H[a + m][b + n] then H[a + m][b + n] = H[a + m][b + n] - d end end end
            end
          end
        end
      end
    end
    -- Fast ebene Stuecke aus 2 mal 2 Feldern werden zu einem. Die Zwischenpunkte ruecken genau auf die Kante, so bleibt der
    -- Boden auch neben feinen Feldern dicht.
    local CX0, CX1, CZ0, CZ1 = 5, 32, -23, 4                                 -- dort liegt der Keller des Wohnhauses frei, seinen Rand malt buildRuin
    local function inCellar(x, z, w) return x + w > CX0 and x < CX1 and z + w > CZ0 and z < CZ1 end
    --- Feld am Keller: nur die Streifen ausserhalb, Hoehen aus den vier Ecken, damit an den Kanten nichts klafft
    local function around(i, k, x, z)
      local function strip4(x0, x1, z0, z1)
        if x1 - x0 < .01 or z1 - z0 < .01 then return end
        local function p(px, pz)
          local u, v = (px - x) / ST, (pz - z) / ST
          return { px, (H[i][k] * (1 - u) + H[i + 1][k] * u) * (1 - v) + (H[i][k + 1] * (1 - u) + H[i + 1][k + 1] * u) * v, pz }
        end
        quad(p(x0, z1), p(x1, z1), p(x1, z0), p(x0, z0), W, T.LEAF, (x1 - x0) / 9, (z1 - z0) / 9, { 0, 1, 0 })
      end
      local a, b, c, d = max(x, CX0), min(x + ST, CX1), max(z, CZ0), min(z + ST, CZ1)
      strip4(x, a, z, z + ST) strip4(b, x + ST, z, z + ST) strip4(a, b, z, c) strip4(a, b, d, z + ST)
    end
    local big = {}
    for i = 0, nx - 2, 2 do
      for k = 0, nz - 2, 2 do
        local x, z = X0 + i * ST, Z0 + k * ST
        local a, b, c, d = H[i][k], H[i + 2][k], H[i][k + 2], H[i + 2][k + 2]
        local mid = { { 1, 0, (a + b) / 2 }, { 0, 1, (a + c) / 2 }, { 2, 1, (b + d) / 2 }, { 1, 2, (c + d) / 2 }, { 1, 1, (a + b + c + d) / 4 } }
        local ok, green = not inCellar(x, z, 2 * ST) and abs(a + d - b - c) < (full() and 1.2 or 2.4), isMeadow(x, z)
        for u = 0, 2 do for v = 0, 2 do ok = ok and isMeadow(x + u * ST, z + v * ST) == green end end
        local tol = ok and nearRoad(x + ST, z + ST) > (full() and 22 or 29) and (full() and .7 or 1.6) or .25
        for _, m in ipairs(mid) do ok = ok and abs(H[i + m[1]][k + m[2]] - m[3]) < tol end
        if ok then
          for _, m in ipairs(mid) do H[i + m[1]][k + m[2]] = m[3] end
          for u = 0, 1 do for v = 0, 1 do big[(i + u) * 1000 + k + v] = true end end
          quad({ x, c, z + 2 * ST }, { x + 2 * ST, d, z + 2 * ST }, { x + 2 * ST, b, z }, { x, a, z }, W, green and T.GRASS or T.LEAF, 2, 2, { 0, 1, 0 })
        end
      end
    end
    for i = 0, nx - 1 do
      for k = 0, nz - 1 do
        local x, z = X0 + i * ST, Z0 + k * ST
        if inCellar(x, z, ST) then around(i, k, x, z)
        elseif not big[i * 1000 + k] then
          -- Ecken der Reihe nach; steht nur eine anders als die uebrigen, wird das Feld schraeg geteilt (kein Treppenrand)
          local p = { { x, H[i][k + 1], z + ST }, { x + ST, H[i + 1][k + 1], z + ST }, { x + ST, H[i + 1][k], z }, { x, H[i][k], z } }
          local green, n = {}, 0
          for c = 1, 4 do green[c] = isMeadow(p[c][1], p[c][3]) if green[c] then n = n + 1 end end
          local u = ST / 9
          if n == 1 or n == 3 then
            local odd = 1
            for c = 2, 4 do if green[c] == (n == 1) then odd = c end end
            if n == 1 and not green[odd] or n == 3 and green[odd] then odd = 1 end
            local o, nx1, op, pv = p[odd], p[odd % 4 + 1], p[(odd + 1) % 4 + 1], p[(odd + 2) % 4 + 1]
            quad(pv, o, nx1, nx1, W, n == 1 and T.GRASS or T.LEAF, u, u, { 0, 1, 0 })
            quad(nx1, op, pv, pv, W, n == 1 and T.LEAF or T.GRASS, u, u, { 0, 1, 0 })
          else
            quad(p[1], p[2], p[3], p[4], W, n >= 2 and T.GRASS or T.LEAF, u, u, { 0, 1, 0 })
          end
        end
      end
    end
    local n, last = full() and 72 or 24, nil
    for i = 0, n do
      local a = i / n * 2 * pi
      local ca, sa = cos(a), sin(a)
      local x1, x0, z1, z0 = X0 + nx * ST - 3, X0 + 3, Z0 + nz * ST - 3, Z0 + 3
      local l = min(ca > 1e-6 and (x1 - 10) / ca or ca < -1e-6 and (x0 - 10) / ca or 1e9, sa > 1e-6 and (z1 + 5) / sa or sa < -1e-6 and (z0 + 5) / sa or 1e9)
      local pts = { [0] = { 10 + ca * l, B.lie(10 + ca * l, -5 + sa * l) - 1, -5 + sa * l }, far(a, 1), far(a, 2), far(a, 3) }
      if last then for q = 0, 2 do quad(last[q + 1], pts[q + 1], pts[q], last[q], { 200, 190, 170 }, T.LEAF, 4, 5, { 0, 1, 0 }) end end
      last = pts
    end
    -- Lindenbach
    local step = full() and 10 or 24
    for a = X0, X1 - step, step do
      local b = a + step
      local za, zb = B.bach(a), B.bach(b)
      local i = floor((a - X0) / step)
      local wa, wb = B.bachW(a), B.bachW(b)
      quad({ a, -83.6, za + wa }, { b, -83.6, zb + wb }, { b, -83.6, zb - wb }, { a, -83.6, za - wa }, i % 2 == 0 and { 92, 158, 186 } or { 84, 148, 178 }, nil, 1, 1, { 0, 1, 0 })
      if i % 3 == 0 then quad({ a + 2, -83.1, za + 1 }, { a + 8, -83.1, za + 1.4 }, { a + 8, -83.1, za + .6 }, { a + 2, -83.1, za + .2 }, { 214, 236, 242 }, nil, 1, 1, { 0, 1, 0 }) end
    end
    KIT.solid = false
  end

  ---------------------------------------------------------------------------
  -- Herbstwald
  ---------------------------------------------------------------------------
  local AUT = { { 222, 150, 48 }, { 200, 104, 40 }, { 232, 182, 66 }, { 176, 82, 42 }, { 150, 150, 58 }, { 104, 142, 62 } }

  --- Buche: hoher Stamm, unregelmaessige Krone mit n Ecken
  local function beech(x, y, z, s, c, n, crown)
    local tc = rnd() < .5 and { 112, 100, 82 } or { 88, 76, 62 }
    local lx, lz, ht = (rnd() - .5) * 3, (rnd() - .5) * 3, 24 * s
    local m = n > 4 and 4 or 2
    if crown ~= "only" then
      for i = 0, m - 1 do
        local a, b = i * 2 * pi / m + .6, (i + 1) * 2 * pi / m + .6
        quad({ x + lx + cos(a) * .35 * s, y + ht, z + lz + sin(a) * .35 * s }, { x + lx + cos(b) * .35 * s, y + ht, z + lz + sin(b) * .35 * s },
             { x + cos(b) * .85 * s, y - 2, z + sin(b) * .85 * s }, { x + cos(a) * .85 * s, y - 2, z + sin(a) * .85 * s }, tc, nil, 1, 1, { cos(a + .78), 0, sin(a + .78) })
      end
    end
    local r, cy, a0, ring, up = (4.6 + rnd() * 1.8) * s, y + ht * (.72 + rnd() * .1), rnd() * 6, {}, {}
    for i = 0, n - 1 do
      local a = a0 + i * 2 * pi / n
      local h, g, turn = (rnd() - .5) * 3, 6 + rnd() * 2, .4
      if not full() then h, g, turn = 0, 7, 0 end      -- Tab5: ebene Seiten, damit die Rueckseiten wegfallen koennen
      ring[i] = { x + lx + cos(a) * r, cy + h * s, z + lz + sin(a) * r }
      up[i] = { x + lx + cos(a + turn) * r * .74, cy + g * s, z + lz + sin(a + turn) * r * .74 }
    end
    for i = 0, n - 1 do
      local j = (i + 1) % n
      local p, o, u, v = ring[i], ring[j], up[i], up[j]
      local d = { p[1] + o[1] - 2 * (x + lx), 4 * s, p[3] + o[3] - 2 * (z + lz) }
      quad(u, v, o, p, c, nil, 1, 1, d)
      tri(u, v, { x + lx, cy + 11 * s, z + lz }, { c[1] * 1.08, c[2] * 1.08, c[3] * 1.04 }, { 0, 1, 0 })
      if n > 4 then tri(p, o, { x + lx, cy - 4 * s, z + lz }, { c[1] * .74, c[2] * .74, c[3] * .74 }, { d[1], -3, d[3] }) end
    end
    if n == 4 and full() then quad(ring[0], ring[1], ring[2], ring[3], { c[1] * .74, c[2] * .74, c[3] * .74 }, nil, 1, 1, { 0, -1, 0 }) end
  end

  local function buildForest()
    KIT.solid = true
    local most, tries = full() and 420 or 42, full() and 5200 or 700
    local placed = 0
    for t = 1, tries do
      local x, z = X0 + 8 + rnd() * (X1 - X0 - 16), Z0 + 8 + rnd() * (Z1 - Z0 - 16)
      if t % 4 > 0 then
        local a, q = rnd() * 6.283, 1.05 + rnd() * rnd() * 2.6
        x, z = 6 + cos(a) * 64 * q, 6 + sin(a) * 58 * q
      end
      local r = sqrt(((x - 6) / 64) ^ 2 + ((z - 6) / 50) ^ 2)
      local d = nearRoad(x, z)
      local ok = placed < most and abs(z - B.bach(x)) > B.bachW(x) + 5 and r > 1.5 and d > 6.5 and (full() or d < 26)
        and not (z < -24 and z > -62 and x > -62 and x < 66)                 -- Graben: freier Blick auf die Mauer
        and not (z < -168 and z > -300 and x > -146 and x < 190)
        and not (z < -60 and z > -170 and x > -24 and x < 142)                -- freier Blick von der Geraden auf die Burg
                    -- Turnierwiese
        and not (x > 50 and x < 150 and abs(z - (-29 + (x - 40) * .08)) < 22) -- Flugbahn vom Wehrgang
        and not (x < -190 and z > -102 and z < 46)                           -- Weinreben
        and not (abs(x - 42) < 13 and z > 140 and z < 236)                   -- Mutprobe
        and not (abs(x - 135) < 24 and z > 160 and z < 274)                  -- Sprung ueber den Bach
        and not (z > B.bach(x) and z < 262 and x > -70 and x < 150)          -- Blick vom anderen Ufer auf den Berg
      if ok then
        placed = placed + 1
        local n = not full() and 4 or d < 20 and 5 or 4
        KIT.maxD = full() and 0 or 200
        beech(x, B.lie(x, z), z, 0.85 + rnd() * 0.5, AUT[floor(rnd() * 6) + 1], n)
      end
    end
    KIT.maxD = 0
    for _ = 1, full() and 110 or 17 do                                       -- Waldrand auf den Hoehen
      local a, q = rnd() * 6.28, 1 + rnd() * 1.6
      local p, c = far(a, q, -2), AUT[floor(rnd() * 6) + 1]
      beech(p[1], p[2], p[3], 1.7 + rnd() * .8, { c[1] * .92 + 12, c[2] * .92 + 14, c[3] * .92 + 22 }, 4)
    end
    KIT.solid = false
  end

  ---------------------------------------------------------------------------
  -- Grundriss
  ---------------------------------------------------------------------------
  local TW = { { X(2.4), Z(9.3) }, { X(10.1), Z(7.3) }, { X(8.4), Z(0) }, { X(0), Z(2.5) } }
  local TI = { { X(4.5), Z(6.55) }, { X(7.6), Z(5.7) }, { X(6.9), Z(3.4) }, { X(3.9), Z(4.3) } }
  local gm = 7.0                                            -- Oberkante Schildmauer in m ist 11
  local function mix(p, q, t) local o = {} for i = 1, 4 do o[i] = lerp(p[i], q[i], t) end return o end
  local tc = { 0, 0 } for i = 1, 4 do tc[1], tc[2] = tc[1] + TW[i][1] / 4, tc[2] + TW[i][2] / 4 end
  local function grow(p, f) local o = {} for i = 1, #p do o[i] = { tc[1] + (p[i][1] - tc[1]) * f, tc[2] + (p[i][2] - tc[2]) * f } end return o end
  local GX0, GX1, NZW = X(12.6), X(17.2), Z(15.6)                 -- Tor und Nordmauer

  ---------------------------------------------------------------------------
  -- Ruine, wie sie heute dort liegt
  ---------------------------------------------------------------------------
  local function buildRuin()
    local MOSS = { 214, 222, 176 }
    local function low(p, hs, y0) prism(p, y0 or -2, hs, W, T.RUIN, 9, MOSS, T.RUIN) end
    -- Turm: flache Plattform aus Gras mit eingetieftem Schacht
    for i = 1, 4 do local j = i % 4 + 1 prism({ TW[i], TW[j], TI[j], TI[i] }, -6, { 3.4, 3.6, 3.4, 3.3 }, W, T.RUIN, 9, { 168, 226, 132 }, T.LEAF) end
    quad({ TI[1][1], .4, TI[1][2] }, { TI[2][1], .4, TI[2][2] }, { TI[3][1], .4, TI[3][2] }, { TI[4][1], .4, TI[4][2] }, { 120, 104, 92 }, T.LEAF, 1, 1, { 0, 1, 0 })
    -- Schildmauer: breite, fast ebene Krone, darueber laeuft der Pfad
    prism({ { X(8.4), Z(0) }, { X(20), Z(0) }, { X(20), Z(2.35) }, { X(8.95), Z(2.35) } }, -7, { 2.6, 2.0, 2.0, 2.6 }, W, T.RUIN, 9, W, T.DIRT)
    -- Keller des Wohnhauses, 2 m tiefer als der Hof
    KIT.maxD = full() and 0 or 160                                            -- Tab5: von der Ebene aus nicht zu erkennen, spaeter unter dem Haus
    local kx0, kx1, kz0, kz1, kf = X(12.6), X(18.2), Z(2.35), Z(6.6), -6.4
    local function floorq(a, b, c, d, y, t) quad({ a, y, d }, { c, y, d }, { c, y, b }, { a, y, b }, W, t, (c - a) / 9, (d - b) / 9, { 0, 1, 0 }) end
    floorq(5, kz1, 32, 4, -.4, T.LEAF) floorq(kx1, -23, 32, kz1, -.4, T.LEAF) floorq(5, -23, kx1, kz0, -.4, T.LEAF)
    floorq(kx0, kz0, kx1, kz1, kf, T.LEAF)
    low(rect(X(18.2), Z(2.35), X(19.8), Z(9.4)), { 1.6, 1.6, .9, 1.2 }, -7)
    low(rect(X(11.3), Z(6.6), 6, Z(7.9)), { 1.8, 1.5, 1.5, 1.8 }, -7) low(rect(21, Z(6.6), X(18.2), Z(7.9)), { 1.4, 1.2, 1.2, 1.3 }, -7)
    low(rect(6, Z(6.6), 21, Z(7.9)), { .1, .1, .1, .1 }, -7)                -- Schwelle: Hier faehrt man spaeter ins Wohnhaus
    low(rect(X(11.3), Z(4.7), X(12.6), Z(6.6)), { 1.2, 1.4, 1.8, 1.8 }, -7)
    low(rect(X(11.3), Z(2.35), X(12.6), Z(3.4)), { 1.0, .8, .6, .8 }, -7)
    KIT.maxD = full() and 0 or 150
    for i = 0, 3 do box(X(11.3) + i * 1.2, -7, Z(3.4), X(11.3) + i * 1.2 + 1.2, -.8 - i * 1.5, Z(4.7), W, T.RUIN) end      -- Stufen in den Keller
    for i = 0, 5 do local x, z = kx0 + 9 + rnd() * 5, kz0 + 4 + rnd() * 5 box(x, kf, z, x + 1.8, kf + .9 + rnd(), z + 1.3, W, T.RUIN) end
    KIT.maxD = 0
    low({ { X(2.5), Z(9.3) }, { X(4.5), Z(9.0) }, { X(4.5), Z(12.4) }, { X(3.4), Z(11.4) } }, { 3.2, 3.2, 1.2, 1.6 })
    -- grosse Buche am Grabenrand, Findlinge im Graben, Infotafel oben gegenueber
    local bx0, bz0 = -36, -70                                               -- neben der Mauer, damit sie von der Geraden aus frei steht
    for i = 0, 5 do local a, b = i * pi / 3, (i + 1) * pi / 3
      quad({ bx0 + cos(a) * 1.7 - 1, 30, bz0 + sin(a) * 1.7 }, { bx0 + cos(b) * 1.7 - 1, 30, bz0 + sin(b) * 1.7 }, { bx0 + cos(b) * 3.1, -12, bz0 + sin(b) * 3.1 }, { bx0 + cos(a) * 3.1, -12, bz0 + sin(a) * 3.1 }, { 188, 172, 128 }, nil, 1, 1, { cos(a + .5), .6, sin(a + .5) }) end
    local function limb(p, q, w) quad({ q[1], q[2] + w * .5, q[3] }, { q[1], q[2] - w * .5, q[3] }, { p[1], p[2] - w, p[3] }, { p[1], p[2] + w, p[3] }, { 150, 134, 100 }, nil, 1, 1, { 0, 1, -1 }) end
    for k, q in ipairs({ { -13, 33, -3, 9 }, { 11, 36, 4, 10 }, { 0, 46, -2, 11 }, { -4, 38, 9, 9 }, { 5, 35, -11, 8 } }) do
      local g = { bx0 - 1 + q[1], q[2], bz0 + q[3] } limb({ bx0 - 1, 24, bz0 }, g, .9)
      local c = AUT[({ 3, 2, 3, 5, 1 })[k]] local n, w = 7, q[4]
      for i = 0, n - 1 do local a, b = i * 2 * pi / n, (i + 1) * 2 * pi / n
        local function R(t, f, y) return { g[1] + cos(t) * w * f, g[2] + y, g[3] + sin(t) * w * f } end
        local m = { cos(a + .4), .6, sin(a + .4) }
        quad(R(a + .3, .7, 6), R(b + .3, .7, 6), R(b, 1, 0), R(a, 1, 0), c, nil, 1, 1, m)
        tri(R(a + .3, .7, 6), R(b + .3, .7, 6), { g[1], g[2] + 9, g[3] }, { c[1] * 1.06, c[2] * 1.06, c[3] }, { 0, 1, 0 })
        if full() then tri(R(a, 1, 0), R(b, 1, 0), { g[1], g[2] - 3.5, g[3] }, { c[1] * .74, c[2] * .74, c[3] * .74 }, { m[1], -1, m[3] }) end end end
    for _, q in ipairs({ { 13, -54, 3.4 }, { 18, -50, 2.6 } }) do
      local x, z, w = q[1], q[2], q[3]
      local y = B.lie(x, z)
      prism({ { x - w, z - 1 }, { x + .4 * w, z - w }, { x + w, z + .4 * w }, { x - .3 * w, z + w } }, y - 3, { y + w * .7, y + w, y + w * .6, y + w * .8 }, W, T.RUIN, 9)
    end
    local tx, tz = -13, -110 local ty = B.lie(tx, tz)
    box(tx - 2.6, ty - 1, tz - .4, tx - 2, ty + 9, tz + .4, { 120, 88, 58 }) box(tx + 2, ty - 1, tz - .4, tx + 2.6, ty + 9, tz + .4, { 120, 88, 58 })
    box(tx - 2, ty + 3, tz - .2, tx + 2, ty + 8, tz + .2, { 196, 150, 92 })
    for _, d in ipairs({ -1, 1 }) do quad({ tx - 3.6, ty + 11, tz }, { tx + 3.6, ty + 11, tz }, { tx + 3.6, ty + 8.6, tz + d * 2.4 }, { tx - 3.6, ty + 8.6, tz + d * 2.4 }, { 96, 78, 60 }, nil, 1, 1, { 0, 1, d }) end
    KIT.maxD = full() and 0 or 150
    for _ = 1, 10 do                                                        -- Steine im hohen Laub, spaeter vom Wohnhaus verdeckt
      local x, z, e = X(12 + rnd() * 6), Z(2.6 + rnd() * 4), .5 + rnd() * 1.1
      prism(strip({ x, z }, { x + e * 1.6, z + rnd() * e }, e * 1.4), -7, -5.4 + e * .7, W, T.RUIN, 9)
    end
    KIT.maxD = 0
    do local gx, gz = -62, -196 local y = B.lie(gx, gz)                    -- heutiger Grillplatz auf der Ebene
      for i = 0, 7 do local a = i * pi / 4 local x, z = gx + cos(a) * 4, gz + sin(a) * 4 box(x - 1.3, y - 1, z - 1.3, x + 1.3, y + 1.6, z + 1.3, W, T.RUIN) end
      for i = 0, 3 do local a = i * pi / 2 tri({ gx + cos(a) * 1.8, y + .4, gz + sin(a) * 1.8 }, { gx - cos(a) * 1.8, y + .4, gz - sin(a) * 1.8 }, { gx, y + 5 + i % 2, gz }, i % 2 == 0 and { 255, 150, 40 } or { 255, 208, 70 }, { 0, 1, 0 }) end
      box(gx - 14, y, gz - 6, gx - 11, y + 2.4, gz + 6, { 150, 108, 70 }) box(gx - 6, y, gz - 14, gx + 6, y + 2.4, gz - 11, { 150, 108, 70 }) end
  end

  local lehm = { 244, 238, 222 }
    --- Staemme und Pfloecke an einer Schanze, deren Buckel in der Fahrbahn selbst steckt (hump in track13_burg.lua). i = Absprungkante
    function B.logRamp(segs, i)
      local function p(s, o, y) return { s.wx - KIT.OX + s.rx * o, s.wy + y, s.wz - KIT.OZ + s.rz * o } end
      KIT.maxD = full() and 0 or 130
      local lip, tones = segs[i], { { 158, 122, 86 }, { 122, 92, 64 } }
      for side = -1, 1, 2 do
        for k = -S13.HUMP_UP, S13.HUMP_DOWN - 2, 2 do
          local a, b = segs[i + k], segs[i + k + 2]
          local ia, oa, ib, ob = side * (a.hw - .1), side * (a.hw + .9), side * (b.hw - .1), side * (b.hw + .9)
          local ha, hb = S13.humpAt(k), S13.humpAt(k + 2)
          for q = 0, ha + hb > 2 and 1 or 0 do                                  -- unter der Kante liegen zwei Staemme aufeinander
            local c, ya, yb = tones[(k // 2 + q) % 2 + 1], .75 - q * min(1.1, ha), .75 - q * min(1.1, hb)
            if q == 0 then quad(p(a, ia, ya), p(b, ib, yb), p(b, ob, yb - .3), p(a, oa, ya - .3), { c[1] + 26, c[2] + 22, c[3] + 18 }, T.WOOD, 1, 1, { side * a.rx, 2, side * a.rz }) end
            quad(p(a, oa, ya - .3), p(b, ob, yb - .3), p(b, ob, yb - 1.4), p(a, oa, ya - 1.4), c, T.WOOD, 1, 1, { side * a.rx, 0, side * a.rz })
          end
        end
        for _, k in ipairs({ -2, 0, 2 }) do local x = p(segs[i + k], side * (segs[i + k].hw + 1.25), 0) box(x[1] - .4, x[2] - 5, x[3] - .4, x[1] + .4, x[2] + 1.3, x[3] + .4, k == 0 and { 206, 160, 100 } or { 168, 124, 78 }, nil, nil, true) end
      end
      local e = segs[i + 1]                                                    -- heller Balken: hier geht es los
      quad(p(e, -e.hw, .36), p(e, e.hw, .36), p(lip, lip.hw, .36), p(lip, -lip.hw, .36), { 255, 236, 190 }, T.WOOD, 4, .5, { 0, 1, 0 })
      KIT.maxD = 0
    end

    -- Schanze wie auf den Fotos: Erde und Steine auf gestapelten Staemmen, von Pfloecken gehalten
    function B.schanze(x, y, z, yaw, len, hh, w)
      local dx, dz = sin(yaw), cos(yaw) local nx, nz = dz, -dx
      local function pt(t, o, yy) return { x + dx * len * t + nx * o, y + yy, z + dz * len * t + nz * o } end
      local n = 5 local function f(t) return hh * t ^ 1.5 + .3 end
      for i = 0, n - 1 do local a, b = i / n, (i + 1) / n local ww = w - (i % 2) * .4
        quad(pt(a, ww, f(a)), pt(b, ww, f(b)), pt(b, -ww, f(b)), pt(a, -ww, f(a)), i % 2 == 0 and lehm or { 230, 222, 204 }, T.DIRT, 1.4, .8, { 0, 1, 0 }) end
      quad(pt(1, w, f(1)), pt(1, -w, f(1)), pt(1, -w, -8), pt(1, w, -8), { 150, 126, 96 }, T.DIRT, 1, 1, { dx, 0, dz })
      for s = -1, 1, 2 do
        quad(pt(0, s * (w - .3), .2), pt(1, s * (w - .3), f(1)), pt(1, s * (w - .3), -8), pt(0, s * (w - .3), -8), { 150, 126, 96 }, T.DIRT, 1, 1, { nx * s, 0, nz * s })
        for q = 0, 2 do local h1 = hh * (.86 - q * .32) local t0 = .22 + (2 - q) * .16 if h1 > .3 then                -- Staemme
          local c = q % 2 == 0 and { 158, 122, 86 } or { 122, 92, 64 } local o0, o1 = s * (w - .2), s * (w + .8) local y0 = max(-.4, h1 - hh * .5)
          quad(pt(t0 - .3, o0, y0 + .7), pt(1.06, o0, h1 + .7), pt(1.06, o1, h1 + .3), pt(t0 - .3, o1, y0 + .3), { min(255, c[1] + 26), c[2] + 22, c[3] + 18 }, T.WOOD, 1, 1, { nx * s, 2, nz * s })
          quad(pt(t0 - .3, o1, y0 + .3), pt(1.06, o1, h1 + .3), pt(1.06, o1, h1 - .8), pt(t0 - .3, o1, y0 - .8), c, T.WOOD, 1, 1, { nx * s, 0, nz * s })
          quad(pt(1.06, o0, h1 + .7), pt(1.06, o1, h1 + .3), pt(1.06, o1, h1 - .8), pt(1.06, o0, h1 - .8), { 222, 190, 142 }, nil, 1, 1, { dx, 0, dz }) end end
        for i = 0, 1 do local q = pt(.55 + i * .4, s * (w + 1.3), 0) box(q[1] - .45, q[2] - 5, q[3] - .45, q[1] + .45, q[2] + f(.55 + i * .4) + .4, q[3] + .45, i == 0 and { 206, 160, 100 } or { 168, 124, 80 }) end end
    end

  ---------------------------------------------------------------------------
  -- Die Burg
  ---------------------------------------------------------------------------
  local function buildCastle()
  local roofC = W
  local WT, CR = 11 * K, 4.6                               -- Schildmauer 11 m
  prism({ { X(8.0), Z(0) }, { X(20), Z(0) }, { X(20), Z(2.35) }, { X(8.0), Z(2.35) } }, -4, WT, W, T.WALL, 9, W, T.COB)
  prism({ { X(7.6), Z(-.35) }, { X(20.4), Z(-.35) }, { X(20.4), Z(0) }, { X(7.6), Z(0) } }, -8, 5, { 224, 224, 224 }, T.WALL, 9)
  crenels({ X(9.0), Z(0.2) }, { X(20), Z(0.2) }, 1.6, WT, CR, W, T.WALL, 5.6)
  for i = 0, 5 do local x = X(10.3) + i * 6.6 quad({ x, WT - 9, Z(0) - .7 }, { x + 1, WT - 9, Z(0) - .7 }, { x + 1, WT - 14, Z(0) - .7 }, { x, WT - 14, Z(0) - .7 }, { 40, 34, 34 }) end
  -- Ostmauer, Nordmauer, Westmauer 7 m
  local LOW = 6.4 * K
  box(X(18.2), -3, Z(2.35), X(20), LOW, NZW, W, T.WALL)
  crenels({ X(19.8), Z(2.6) }, { X(19.8), NZW }, 1.4, LOW, 3.8, W, T.WALL, 5.6)
  box(X(2.4), -3, Z(9.2), X(4), LOW, NZW, W, T.WALL)
  KIT.maxD = full() and 0 or 150                                            -- Tab5: Zinnen auf den abgewandten Seiten nur aus der Naehe
  crenels({ X(2.6), Z(9.6) }, { X(2.6), NZW }, 1.4, LOW, 3.8, W, T.WALL, 5.6)
  box(X(2.4), -3, NZW, GX0, LOW, NZW + 5, W, T.WALL)
  crenels({ X(2.4), NZW + 4.3 }, { GX0, NZW + 4.3 }, 1.4, LOW, 3.8, W, T.WALL, 5.6)
  -- Torhaus
  local GH, GO = 10 * K, 15
  box(GX0 - 5, -3, NZW - 3, GX0, GH, NZW + 8, W, T.WALL) box(GX1, -3, NZW - 3, GX1 + 5, GH, NZW + 8, W, T.WALL)
  box(GX0, GO, NZW - 3, GX1, GH, NZW + 8, W, T.WALL)
  crenels({ GX0 - 5, NZW + 7.3 }, { GX1 + 5, NZW + 7.3 }, 1.4, GH, 3.8, W, T.WALL, 5) crenels({ GX0 - 5, NZW - 2.3 }, { GX1 + 5, NZW - 2.3 }, 1.4, GH, 3.8, W, T.WALL, 5)
  KIT.maxD = 0
  KIT.maxD = full() and 0 or 150
  for i = 0, 4 do local x = GX0 + 1.4 + i * (GX1 - GX0 - 2.8) / 4 box(x - .3, GO - 4.4, NZW + 6.6, x + .3, GO, NZW + 7.1, { 70, 62, 60 }) end
  KIT.maxD = 0
  -- Bergfried 20 m
  local TH = 20 * K
  prism(TW, -5, TH, W, T.WALL, 9, W, T.COB)
  prism(grow(TW, 1.05), -8, 4, { 224, 224, 224 }, T.WALL, 9)
  local up = grow(TW, 1.12)
  prism(up, TH - 7, TH + 1, { 236, 236, 236 }, T.WALL, 9, W, T.WOOD)
  for i = 1, 4 do crenels(up[i], up[i % 4 + 1], 1.8, TH + 1, 4.6, W, T.WALL, 6) end
  local rf, tip = grow(TW, .80), { tc[1], TH + 27, tc[2] }
  prism(grow(TW, .72), TH, TH + 8, white, T.PLASTER, 9)
  for i = 1, 4 do local a, b = rf[i], rf[i % 4 + 1]                                    -- Spitzdach
    local n = { (a[1] + b[1]) / 2 - tc[1], 8, (a[2] + b[2]) / 2 - tc[2] }
    for s = 0, 3 do local function q(p, t) return { p[1] + (tip[1] - p[1]) * t, TH + 7 + (tip[2] - TH - 7) * t, p[2] + (tip[3] - p[2]) * t } end
      quad(q(a, (s + 1) / 4), q(b, (s + 1) / 4), q(b, s / 4), q(a, s / 4), roofC, T.ROOF, 2.2 * (1 - s / 5), .8, n) end end
  local function flag(x, y, z, h, c1, c2, dx, dz)
    box(x - .25, y, z - .25, x + .25, y + h, z + .25, woodDk)
    local L, w = 9, 5.4 local e = { x + dx * L, z + dz * L }
    quad({ x, y + h, z }, { e[1], y + h - .6, e[2] }, { e[1], y + h - w, e[2] }, { x, y + h - w, z }, c1)
    local o = .45
    for _, s in ipairs({ -o, o }) do tri({ x - dz * s, y + h, z + dx * s }, { e[1] - dz * s, y + h - .6, e[2] + dx * s }, { x - dz * s, y + h - w, z + dx * s }, c2) end
  end
  B.flag = flag
  local RED, GOLD = { 206, 44, 52 }, { 250, 200, 62 }
  flag(tc[1], TH + 25, tc[2], 13, RED, GOLD, .94, -.34)
  flag(GX0 - 2.5, GH, NZW + 2, 13, RED, GOLD, .94, -.34) flag(GX1 + 2.5, GH, NZW + 2, 13, RED, GOLD, .94, -.34) flag(X(19), WT, Z(1.6), 13, RED, GOLD, .94, -.34)
  -- Fenster und Hocheingang am Turm
  local function onWall(p, q, t, y, w, h, col, out)
    local dx, dz = q[1] - p[1], q[2] - p[2] local l = sqrt(dx * dx + dz * dz) dx, dz = dx / l, dz / l
    local cx, cz = p[1] + dx * l * t, p[2] + dz * l * t
    local nx, nz = -dz, dx if (cx + nx - tc[1]) ^ 2 + (cz + nz - tc[2]) ^ 2 < (cx - tc[1]) ^ 2 + (cz - tc[2]) ^ 2 then nx, nz = -nx, -nz end
    out = out or .7 cx, cz = cx + nx * out, cz + nz * out
    quad({ cx - dx * w / 2, y + h, cz - dz * w / 2 }, { cx + dx * w / 2, y + h, cz + dz * w / 2 }, { cx + dx * w / 2, y, cz + dz * w / 2 }, { cx - dx * w / 2, y, cz - dz * w / 2 }, col, nil, 1, 1, { nx, 0, nz })
    return cx, cz, nx, nz
  end
  local DARK = { 46, 38, 40 }
  for i = 1, 4 do local a, b = TW[i], TW[i % 4 + 1] onWall(a, b, .5, 52, 2.0, 5, DARK) onWall(a, b, .3, 24, 1.2, 5, DARK) onWall(a, b, .72, 36, 1.2, 5, DARK) end
  -- Wappen: schraeg geteilter Schild mit Helm, hier mit Katzenohren, an der Suedseite
  do local a, b = TW[3], TW[4]
    local dx, dz = b[1] - a[1], b[2] - a[2] local l = sqrt(dx * dx + dz * dz) dx, dz = dx / l, dz / l
    local cx, cz = a[1] + dx * l * .5, a[2] + dz * l * .5
    local nx, nz = dz, -dx if nz > 0 then nx, nz = -nx, -nz end
    local function P(u, y, o) return { cx + dx * u + nx * o, y, cz + dz * u + nz * o } end
    local n = { nx, 0, nz }
    local s, y = 1.25, 11
    local function poly(pts, c, o) for i = 2, #pts - 1 do tri(P(pts[1][1] * s, y + pts[1][2] * s, o), P(pts[i][1] * s, y + pts[i][2] * s, o), P(pts[i + 1][1] * s, y + pts[i + 1][2] * s, o), c, n) end end
    poly({ { -4.6, 9.6 }, { 4.6, 9.6 }, { 4.6, 3.4 }, { 2.6, .2 }, { 0, -1.6 }, { -2.6, .2 }, { -4.6, 3.4 } }, { 54, 40, 40 }, .7)
    poly({ { -4, 9 }, { 4, 9 }, { 4, 3.4 }, { 2.3, .7 }, { 0, -.8 }, { -2.3, .7 }, { -4, 3.4 } }, GOLD, 1.3)
    poly({ { -4, 9 }, { 4, 9 }, { -4, 2.6 } }, RED, 1.9)
    poly({ { -2.6, 10 }, { 2.6, 10 }, { 2.8, 13 }, { 1.6, 15 }, { -1.6, 15 }, { -2.8, 13 } }, { 186, 192, 200 }, 1.4)
    poly({ { -2.8, 13 }, { -.8, 15 }, { -2.7, 17.2 } }, { 186, 192, 200 }, 1.4) poly({ { 2.8, 13 }, { .8, 15 }, { 2.7, 17.2 } }, { 186, 192, 200 }, 1.4)
    poly({ { -2, 12.4 }, { 2, 12.4 }, { 2, 13.2 }, { -2, 13.2 } }, { 30, 28, 36 }, 2.0)
  end
  -- Wohnhaus: Steinsockel, Fachwerk, Ziegeldach
  local hx0, hx1, hz0, hz1 = X(11.3), X(18.2), Z(2.35), Z(7.9)
  local y1, y2, y3 = 11, 21, 31
  -- Unten in der Westwand die Tuer: dahinter ein kurzer dunkler Gang, dort springt die Strecke in den Saal
  local dx0, dx1, dh, dz = 7.4, 19.4, 9.4, -9
  KIT.panel(dx0, dz, dx1, dz, -1, dh, { 20, 16, 16 }, nil, 1, 1)                    -- von weitem dunkel, davor oeffnet sich das Tor (S13.viewDoor)
  box(hx0, -2, hz0, dx0, y1, hz1, W, T.WALL) box(dx1, -2, hz0, hx1, y1, hz1, W, T.WALL) box(dx0, dh, hz0, dx1, y1, hz1, W, T.WALL)
  local SHADE = { 176, 166, 150 }
  KIT.panel(dx0 + .05, hz1, dx0 + .05, dz, -1, dh, SHADE, T.WALL, 1.2, 1) KIT.panel(dx1 - .05, hz1, dx1 - .05, dz, -1, dh, SHADE, T.WALL, 1.2, 1)     
  quad({ dx0, dh - .05, hz1 }, { dx1, dh - .05, hz1 }, { dx1, dh - .05, dz }, { dx0, dh - .05, dz }, { 104, 74, 50 }, T.WOOD, 1, 1)
  for _, x in ipairs({ dx0 - .9, dx1 }) do box(x, -1, hz1 - .2, x + .9, dh + .9, hz1 + .7, { 214, 200, 170 }, T.RUIN) end
  box(dx0 - .9, dh, hz1 - .2, dx1 + .9, dh + 1.1, hz1 + .7, { 214, 200, 170 }, T.RUIN)
  local o = 1.3
  box(hx0 - o, y1, hz0, hx1, y3, hz1 + o, white, T.PLASTER, 14)
  local TB = { 104, 62, 40 }
  local GLASS = { 250, 214, 120 }
  local function timber(ax, az, bx, bz, nx, nz)
    local l = sqrt((bx - ax) ^ 2 + (bz - az) ^ 2) local dx, dz = (bx - ax) / l, (bz - az) / l
    local function P(u, y, d) return { ax + dx * u + nx * d, y, az + dz * u + nz * d } end
    local function beam(u0, v0, u1, v1, w, c, d) local lx, ly = u1 - u0, v1 - v0 local q = sqrt(lx * lx + ly * ly) local px, py = -ly / q * w / 2, lx / q * w / 2
      quad(P(u0 + px, v0 + py, d or .35), P(u1 + px, v1 + py, d or .35), P(u1 - px, v1 - py, d or .35), P(u0 - px, v0 - py, d or .35), c or TB, nil, 1, 1, { nx, 0, nz }) end
    local n = max(2, floor(l / 6 + .5)) local s = l / n
    for f = 0, 1 do local a, b = y1 + f * 10, y1 + 10 + f * 10
      beam(0, a + .5, l, a + .5, 1.1) beam(0, b - .4, l, b - .4, .9)
      for i = 0, n do local u = min(l - .45, max(.45, i * s)) beam(u, a, u, b, .9) end
      for i = 0, n - 1 do
        if (i + f) % 2 == 0 then beam(i * s + s / 2, a + 3, i * s + s / 2, a + 8, 3.0, { 70, 44, 32 }, .6) beam(i * s + s / 2, a + 3.4, i * s + s / 2, a + 7.6, 2.3, GLASS, .9) beam(i * s + s / 2, a + 3.4, i * s + s / 2, a + 7.6, .3, { 70, 44, 32 }, 1.15)
        else beam(i * s + .4, a + 1, (i + 1) * s - .4, b - .8, .8) beam((i + 1) * s - .4, a + 1, i * s + .4, b - .8, .8, TB, .5) end
      end
    end
  end
  timber(hx0 - o, hz0, hx0 - o, hz1 + o, -1, 0) timber(hx0 - o, hz1 + o, hx1, hz1 + o, 0, 1)
  local ry, zm = 46, (hz0 + hz1 + o) / 2
  local ex0 = hx0 - o - 1.6
  for _, s in ipairs({ { hz0 - 0, -1 }, { hz1 + o + 1.6, 1 } }) do for i = 0, 3 do for j = 0, 1 do
    local xa, xb = ex0 + (hx1 - ex0) * i / 4, ex0 + (hx1 - ex0) * (i + 1) / 4
    local function q(t) return y3 - 1.4 + (ry - y3 + 1.4) * t, s[1] + (zm - s[1]) * t end
    local ya, za = q(j / 2) local yb, zb = q((j + 1) / 2)
    quad({ xa, yb, zb }, { xb, yb, zb }, { xb, ya, za }, { xa, ya, za }, roofC, T.ROOF, 1.3, 1.3, { 0, 1, s[2] }) end end end
  tri({ hx0 - o, y3, hz0 }, { hx0 - o, y3, hz1 + o }, { hx0 - o, ry - 1, zm }, white, { -1, 0, 0 }) tri({ hx1, y3, hz0 }, { hx1, y3, hz1 + o }, { hx1, ry - 1, zm }, white, { 1, 0, 0 })
  box(X(16), ry - 8, zm + 3, X(16) + 4, ry + 6, zm + 7, W, T.WALL)                                -- Schornstein: Ofenkacheln gefunden
  -- Kellereingang im Westen des Hauses
  local c0 = Z(4.2) quad({ hx0 - .6, 8, c0 }, { hx0 - .6, 8, c0 + 6 }, { hx0 - .6, 0, c0 + 6 }, { hx0 - .6, 0, c0 }, DARK, nil, 1, 1, { -1, 0, 0 })
  -- Grube im Osten mit Holzdeckel
  local gx, gz = X(21.3), Z(.3)
  KIT.maxD = full() and 0 or 150
  for i = 0, 5 do box(gx + i * 2, -5, gz, gx + i * 2 + 1.7, .8 + (i % 2) * .15, gz + 12, wood) end
  KIT.maxD = 0
  -- Turnierzelte vor dem Graben
  local function tent(x, z, rad, h, c1, c2) local y = B.lie(x, z) - .6 local n = full() and 10 or 6
    for i = 0, n - 1 do local a, b = i / n * 2 * pi, (i + 1) / n * 2 * pi local c = i % 2 == 0 and c1 or c2
      local p, q = { x + cos(a) * rad, z + sin(a) * rad }, { x + cos(b) * rad, z + sin(b) * rad }
      local m = { p[1] + q[1] - 2 * x, 0, p[2] + q[2] - 2 * z }
      quad({ p[1], y + h, p[2] }, { q[1], y + h, q[2] }, { q[1], y, q[2] }, { p[1], y, p[2] }, c, nil, 1, 1, m)
      local e = 1.14 tri({ x + (p[1] - x) * e, y + h - .6, z + (p[2] - z) * e }, { x + (q[1] - x) * e, y + h - .6, z + (q[2] - z) * e }, { x, y + h * 2.1, z }, c, { m[1], rad, m[3] }) end
    flag(x, y + h * 2.05, z, 5, RED, GOLD, .94, -.34) end
  local WH = { 250, 246, 236 }
  for _, t in ipairs({ { -92, -188, 7, 8, RED }, { -20, -218, 6.5, 7, { 58, 120, 200 } }, { 22, -224, 7.5, 8, GOLD }, { 58, -230, 6.5, 7, { 92, 164, 84 } }, { 92, -224, 6.5, 7, RED }, { 172, -186, 6, 7, { 58, 120, 200 } } }) do
    tent(t[1], t[2], t[3], t[4], t[5], WH)
  end
  local function pfahl(x, z, i) if nearRoad(x, z) > 3 then local y = B.lie(x, z) if not full() then KIT.panel(x - 1.6, z, x + 1.6, z, y - 2, y + 6.5 + i % 3 * .5, wood) return end box(x - .9, y - 3, z - .9, x + .9, y + 6.5 + (i % 3) * .5, z + .9, (i % 2 == 0) and wood or { 134, 92, 56 }) end end
  -- Palisaden auf den beiden Waellen vor dem Graben
  local many = full() and 1 or 2.4
  for i = 0, floor(38 / many) do pfahl(-80 + i * 2.6 * many, -112, i) end
  for i = 0, floor(40 / many) do local x = -78 + i * 3.6 * many if x < -20 then pfahl(x, -160, i) end end   -- vor der Geraden offen
  -- kleine Vorburg im Nordwesten
  for i = 0, floor(44 / many) do local a = pi * (.06 + i * many / 44 * .42) pfahl(6 + cos(a) * 64 * 1.62, 6 + sin(a) * 50 * 1.75, i) end
  -- Pflaster im Hof
  if not full() then quad({ -24, .05, 30 }, { 25.2, .05, 30 }, { 25.2, .05, 3 }, { -24, .05, 3 }, W, T.COB, 6, 3, { 0, 1, 0 })
  else for i = 0, 5 do for k = 0, 2 do local x, z = -24 + i * 8.2, 3 + k * 9 quad({ x, .05, z + 9 }, { x + 8.2, .05, z + 9 }, { x + 8.2, .05, z }, { x, .05, z }, W, T.COB, 1, 1, { 0, 1, 0 }) end end end
  -- Tuer zum Geheimgang in der Nordmauer
  local nx = X(20) + .08
  box(nx - .5, -1, 1.6, nx + .5, 8, 2.6, { 214, 200, 170 }, T.RUIN) box(nx - .5, -1, 11.4, nx + .5, 8, 12.4, { 214, 200, 170 }, T.RUIN) box(nx - .5, 7.2, 1.6, nx + .5, 8.2, 12.4, { 214, 200, 170 }, T.RUIN)
  end

  --- Treppe durch den Graben: Steinplatten auf der Umleitung
  local function buildStairs()
    local segs = S13.ruin.segs
    for i = S13.ruin.from, S13.join - 1 do
      local s, q = segs[i], segs[i + 1]
      local z = s.wz - KIT.OZ
      if z > -106 and z < -60 and s.wx - KIT.OX > -12 and (full() or i % 2 == 0) then
        local x, y, w = s.wx - KIT.OX, (s.wy + q.wy) / 2, s.hw - .5
        local ax, az, bx, bz = x - s.rx * w, z - s.rz * w, x + s.rx * w, z + s.rz * w
        local dx, dz = s.tx * s.ds * .62, s.tz * s.ds * .62
        prism({ { ax, az }, { bx, bz }, { bx + dx, bz + dz }, { ax + dx, az + dz } }, y - 3, max(s.wy, q.wy) + .36, { 236, 226, 206 }, T.RUIN, 9)
      end
    end
  end

  --- Hoelzerner Wehrgang um den Turm und vor der Schildmauer entlang bis zur Absprungkante
  local function buildWalk()
    local segs, a, b = G.segs, S13.cutOut + 1, S13.lip
    local function p(s, off, y) return { s.wx - KIT.OX + s.rx * off, s.wy + y, s.wz - KIT.OZ + s.rz * off } end
    for i = a, b - 1 do
      local s, q = segs[i], segs[i + 1]
      local w, v = s.hw + .8, q.hw + .8
      KIT.maxD = full() and 0 or 150                                          -- Tab5: vom Boden aus reichen Unterseite und Brustwehr
      quad(p(q, -v, .28), p(q, v, .28), p(s, w, .28), p(s, -w, .28), i % 2 == 0 and { 255, 246, 232 } or { 232, 216, 196 }, T.WOOD, 2, .5, { 0, 1, 0 })
      local small = KIT.maxD
      KIT.maxD = 0
      quad(p(q, -v, -.9), p(q, v, -.9), p(s, w, -.9), p(s, -w, -.9), woodDk, nil, 1, 1, { 0, -1, 0 })
      for side = -1, 1, 2 do
        local n = { side * s.rx, 0, side * s.rz }
        KIT.maxD = small
        quad(p(s, side * w, .5), p(q, side * v, .5), p(q, side * v, -.9), p(s, side * w, -.9), woodDk, nil, 1, 1, n)
        KIT.maxD = 0
        if s.kicker and i > b - 5 then
          for h = .9, 1.9, 1 do quad(p(s, side * w, h + .5), p(q, side * v, h + .5), p(q, side * v, h), p(s, side * w, h), wood, nil, 1, 1, n) end
        else                                                                  -- Brustwehr aus Brettern, jede zweite ist hoeher
          quad(p(s, side * w, i % 2 == 0 and 3.1 or 2.2), p(q, side * v, i % 2 == 0 and 3.1 or 2.2), p(q, side * v, .4), p(s, side * w, .4), i % 2 == 0 and wood or { 134, 92, 56 }, T.WOOD, 1, .6, n)
        end
      end
      if i % 3 == 0 then                                                      -- Stuetzen bis auf den Boden oder an die Mauer
        for side = -1, 1, 2 do
          local t = p(s, side * (w - .6), -.9)
          local foot = B.lie(t[1], t[3])
          if nearRoad(t[1], t[3]) < 1 then                                    -- steht sonst auf der Umleitung
          elseif not full() then KIT.panel(t[1] - .5, t[3], t[1] + .5, t[3], foot, t[2], woodDk) else box(t[1] - .45, foot - 1, t[3] - .45, t[1] + .45, t[2], t[3] + .45, woodDk) end
        end
        local l, r = p(s, -w + .6, -9), p(s, w - .6, -9)
        quad({ l[1], l[2] + .5, l[3] }, { r[1], r[2] + .5, r[3] }, { r[1], r[2] - .5, r[3] }, { l[1], l[2] - .5, l[3] }, wood)
      end
      if i < a + 2 then                                                       -- ueberdachter Anfang, hinten dunkel
        quad(p(s, 0, 10.4), p(q, 0, 10.4), p(q, v + 1, 7.4), p(s, w + 1, 7.4), W, T.ROOF, .6, .8, { s.rx, 1, s.rz })
        quad(p(s, 0, 10.4), p(q, 0, 10.4), p(q, -v - 1, 7.4), p(s, -w - 1, 7.4), W, T.ROOF, .6, .8, { -s.rx, 1, -s.rz })
        for side = -1, 1, 2 do quad(p(s, side * w, 7.6), p(q, side * v, 7.6), p(q, side * v, 2.2), p(s, side * w, 2.2), { 120, 84, 54 }, T.WOOD, 1, 1, { side * s.rx, 0, side * s.rz }) end
        if i == a then
          local function back(o, y) local e = p(s, o, y) return { e[1] - s.tx * 12, e[2], e[3] - s.tz * 12 } end
          for side = -1, 1, 2 do quad(back(side * w, 7.6), p(s, side * w, 7.6), p(s, side * w, -.9), back(side * w, -.9), { 84, 58, 40 }, T.WOOD, 2, 1, { side * s.rx, 0, side * s.rz })
            quad(back(0, 10.4), p(s, 0, 10.4), p(s, side * (w + 1), 7.4), back(side * (w + 1), 7.4), W, T.ROOF, 1.6, .8, { side * s.rx, 1, side * s.rz }) end
          quad(back(-w, 9), back(w, 9), back(w, -.9), back(-w, -.9), { 24, 18, 16 })
          quad(back(-w, .28), back(w, .28), p(s, w, .28), p(s, -w, .28), { 140, 110, 84 }, T.WOOD, 2, 2, { 0, 1, 0 })
        end
      end
    end
  end

  --- Alles bauen. lines = Fahrbahnen, unter denen der Boden angepasst wird
  function B.build(lines)
    setLines(lines)
    buildGround(lines)
    buildForest()
    buildRuin()
    buildStairs()
    for _, h in ipairs(S13.hops) do B.logRamp(h[1], h[2]) end
    r3d.interior(true)
    KIT.solid = true
    buildCastle()
    KIT.solid = false
    buildWalk()
    r3d.interior(false)
  end

  return B
end
