-- Lola-Kart 3D · Strecke 14: Statue, Tempelhof, Bruecken, Wasserfaelle, Saeulen und Schilder
--
-- Die Statue sitzt auf dem Sockel, durch den die Bahn in die Schatzkammer fuehrt: eine stolze Katze, die ein
-- Wollknaeuel in den Himmel streckt. Koordinaten wie in track14_tempel.lua (x, z) um den Tempel, y = Hoehe.
return function(G, S14, K)
  local B = {}
  local floor, sqrt, sin, cos, abs, min, max, pi = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max, math.pi
  local OX, OZ, T, Z, zc = S14.OX, S14.OZ, K.T, S14.Z, S14.zc
  local full = S14.full
  local SUN = { .42, .72, -.55 }
  local GOLD, TURQ, RED, DARK = {}, { 44, 186, 186 }, { 206, 54, 52 }, { 58, 34, 20 }
  B.GOLD = GOLD
  local STONE, PALE = { 226, 216, 186 }, { 240, 232, 206 }
  B.STATUE = { x = 0, y = 26, z = 188, eyes = {}, ball = {} }

  --- Steg ueber der Schlucht: schmal, ohne Gelaender, nur eine niedrige Kante
  B.onSteg = S14.onSteg

  -- ===== Runde Koerper =====

  local RAMP = { { 0, 112, 60, 16 }, { .32, 184, 112, 26 }, { .60, 238, 172, 42 }, { .84, 255, 216, 86 }, { 1, 255, 246, 184 } }       -- Bronze bis Glanzlicht
  local function shade(col, nx, ny, nz)
    local d = nx * SUN[1] + ny * SUN[2] + nz * SUN[3]
    if col ~= GOLD then return K.rgb(col, .74 + .30 * max(-.6, d)) end
    local t = max(0, min(1, .5 + .5 * d))
    for i = 2, #RAMP do
      local a, b = RAMP[i - 1], RAMP[i]
      if t <= b[1] then local u = (t - a[1]) / (b[1] - a[1]) return K.rgb({ a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u, a[4] + (b[4] - a[4]) * u }) end
    end
  end
  --- Flaeche nach aussen (Mitte c des Koerpers), wird von hinten nicht gezeichnet
  local function face(c, col, a, b, d, e)
    local ux, uy, uz, vx, vy, vz = b[1] - a[1], b[2] - a[2], b[3] - a[3], d[1] - a[1], d[2] - a[2], d[3] - a[3]
    local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
    local l = sqrt(nx * nx + ny * ny + nz * nz)
    if l < 1e-7 then return end
    if nx * (a[1] + d[1] - 2 * c[1]) + ny * (a[2] + d[2] - 2 * c[2]) + nz * (a[3] + d[3] - 2 * c[3]) < 0 then nx, ny, nz = -nx, -ny, -nz if e then b, e = e, b else b, d = d, b end end
    local k = shade(col, nx / l, ny / l, nz / l)
    K.count = K.count + 1
    if e then r3d.add_quad(a[1] + OX, a[2], a[3] + OZ, b[1] + OX, b[2], b[3] + OZ, d[1] + OX, d[2], d[3] + OZ, e[1] + OX, e[2], e[3] + OZ, k, K.maxD, K.flags & ~1)
    else r3d.add_tri(a[1] + OX, a[2], a[3] + OZ, b[1] + OX, b[2], b[3] + OZ, d[1] + OX, d[2], d[3] + OZ, k, K.maxD, K.flags & ~1) end
  end
  --- Ellipsoid: Mitte, Halbachsen rx, ry, rz, Ecken, Ringe, Farbe (auch Funktion(Ring, Ecke)); half = nur obere Haelfte
  local function ell(c, rx, ry, rz, seg, rng, col, half)
    local top = half and pi / 2 or pi
    local function p(k, i) local t, a = top * k / rng, 2 * pi * i / seg return { c[1] + rx * sin(t) * cos(a), c[2] + ry * cos(t), c[3] + rz * sin(t) * sin(a) } end
    for k = 0, rng - 1 do for i = 0, seg - 1 do
      local cc = type(col) == "function" and col(k, i) or col
      if k == 0 then face(c, cc, p(0, 0), p(1, i), p(1, i + 1))
      elseif k == rng - 1 and not half then face(c, cc, p(k, i), p(k, i + 1), p(rng, 0))
      else face(c, cc, p(k, i), p(k, i + 1), p(k + 1, i + 1), p(k + 1, i)) end
    end end
  end
  local function limb(a, ra, b, rb, n, col)
    local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
    local l = sqrt(dx * dx + dy * dy + dz * dz)
    dx, dy, dz = dx / l, dy / l, dz / l
    local ux, uy, uz = 0, dz, -dy
    if abs(dx) > .9 then ux, uy, uz = -dz, 0, dx end
    local m = sqrt(ux * ux + uy * uy + uz * uz)
    ux, uy, uz = ux / m, uy / m, uz / m
    local vx, vy, vz = dy * uz - dz * uy, dz * ux - dx * uz, dx * uy - dy * ux
    local function p(c, r, i) local t = 2 * pi * i / n local s, k = sin(t) * r, cos(t) * r return { c[1] + ux * k + vx * s, c[2] + uy * k + vy * s, c[3] + uz * k + vz * s } end
    local c = { (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2 }
    for i = 0, n - 1 do face(c, type(col) == "function" and col(0, i) or col, p(a, ra, i), p(a, ra, i + 1), p(b, rb, i + 1), p(b, rb, i)) end
  end
  B.ell, B.limb = ell, limb

  -- ===== Statue =====

  local function statue()
    local S = B.STATUE
    local lite = not full()
    local sx, by, sz = S.x, S.y, S.z
    local s1, s2, s3, s4 = lite and 8 or 20, lite and 5 or 11, lite and 6 or 12, lite and 3 or 7
    local function p(x, y, z) return { sx + x, by + y, sz + z } end
    local function e(x, y, z, rx, ry, rz, a, b, c) ell(p(x, y, z), rx, ry, rz, a or s1, b or s2, c or GOLD) end
    K.maxD = lite and 265 or 0                     -- weiter weg steht dort auf dem Tab5 ein Bild (S14.drawFar), dafuer die zweite Gruppe
    if lite and r3d.interior then r3d.interior(true) end
    -- Rumpf: Brust heraus
    e(0, 24, 8, 24, 27, 21) e(0, 46, -1, 17.5, 22, 15)
    for s = -1, 1, 2 do e(s * 19, 12, 4, 12, 13, 17) e(s * 20, 3.6, -14, 7, 3.8, 9, s3, s4) end
    -- linkes Vorderbein steht, das rechte streckt die Wolle in den Himmel
    limb(p(-9, 42, -7), 7, p(-9, 5, -20), 5.6, lite and 6 or 12, GOLD) e(-9, 3.6, -24, 6.8, 3.8, 8.5, s3, s4)
    for k = -1, 1 do limb(p(-9 + k * 3, 5.6, -31.4), .5, p(-9 + k * 3, 1.2, -32), .5, 3, DARK) end
    local sh, el, pw = p(14, 54, -5), p(33, 70, -11), p(31, 97, -13)
    e(14, 54, -5, 8.6, 8.6, 8.6, s3, s4) limb(sh, 7.6, el, 6.4, lite and 6 or 12, GOLD) ell(el, 6.6, 6.6, 6.6, s3, s4, GOLD) limb(el, 6.4, pw, 5.2, lite and 6 or 12, GOLD) ell({ pw[1], pw[2] + 1.6, pw[3] }, 7, 5, 6.6, s3, s4, GOLD)
    for k = -1, 1 do ell({ pw[1] + k * 4.4, pw[2] + 5.4, pw[3] - 3.6 }, 2.4, 3, 2.4, lite and 4 or 9, lite and 3 or 6, GOLD) end
    -- Wollknaeuel mit losem Faden
    local by2 = 14.5
    local bc = { pw[1], pw[2] + 5 + by2, pw[3] }
    S.ball = bc
    ell(bc, by2, by2, by2, lite and 9 or 20, lite and 6 or 12, function(k, i) local q = (i + k * 2) % 6 return q < 2 and { 250, 96, 164 } or q < 4 and { 226, 56, 130 } or { 255, 140, 190 } end)
    if not lite then
      for w = 0, 2 do                                                                                    -- Wickelungen laufen kreuz und quer darueber
        local ax, ay = w * 1.05, .5 + w * .6
        for i = 0, 15 do
          local function q(t)
            local a = t * 2 * pi / 16
            local x, y, z = cos(a), sin(a) * cos(ax), sin(a) * sin(ax)
            x, y = x * cos(ay) - y * sin(ay), x * sin(ay) + y * cos(ay)
            return { bc[1] + x * by2 * 1.01, bc[2] + y * by2 * 1.01, bc[3] + z * by2 * 1.01 }
          end
          limb(q(i), .8, q(i + 1), .8, 3, { 255, 176, 210 })
        end
      end
    end
    local yarn, last = { { 12, -4, -6 }, { 15, -14, -4 }, { 9, -26, 0 }, { 13, -40, 3 }, { 8, -56, 5 }, { 12, -76, 2 }, { 17, -96, -8 }, { 13, -114, -16 }, { 4, -123, -20 } }, nil
    for _, q in ipairs(yarn) do local n = { bc[1] + q[1], bc[2] + q[2], bc[3] + q[3] } if last then limb(last, .9, n, .9, lite and 3 or 6, { 240, 84, 150 }) end last = n end
    -- Halsband mit Steinen
    local nk = lite and 8 or 16
    for i = 0, nk - 1 do
      local t = 2 * pi * i / nk
      ell(p(sin(t) * 15.5, 56 + cos(t) * 3.4, cos(t) * 13 - 5), 3.4, 2.8, 2.8, lite and 4 or 6, lite and 2 or 4, i % 3 == 0 and RED or TURQ)
    end
    ell(p(0, 47, -18.5), 4.6, 4.6, 1.8, s3, s4, TURQ)
    -- Schwanz ringelt sich stolz nach oben
    local tail = { { 0, 8, 26 }, { -18, 8, 32 }, { -34, 16, 30 }, { -42, 32, 26 }, { -38, 48, 24 }, { -28, 54, 24 }, { -24, 46, 24 } }
    for i = 1, #tail - 1 do
      local a, b, r = tail[i], tail[i + 1], 5 - i * .4
      limb(p(a[1], a[2], a[3]), r + .3, p(b[1], b[2], b[3]), r, lite and 5 or 9, i % 2 == 0 and { 206, 132, 34 } or GOLD) if not lite or i == #tail - 1 then e(b[1], b[2], b[3], r, r, r, lite and 5 or 9, lite and 3 or 6) end
    end
    -- Kopf leicht erhoben
    local hy, hz = 71, -8
    e(0, hy, hz, 20, 16.5, 16)
    for s = -1, 1, 2 do
      e(s * 11, hy - 4, hz - 6, 9.5, 8, 9, s3, s4)
      local ex, ey, ez = sx + s * 12.5, by + hy + 11, sz + hz
      local tip = { ex + s * 4.5, ey + 18, ez - 1 }
      local a, b, c, d = { ex - 8, ey - 1.5, ez - 4 }, { ex + 8, ey - 1.5, ez - 4 }, { ex + 6, ey - 2, ez + 6 }, { ex - 6, ey - 2, ez + 6 }
      local m = { ex, ey + 4, ez }
      face(m, GOLD, a, b, tip) face(m, GOLD, b, c, tip) face(m, GOLD, c, d, tip) face(m, GOLD, d, a, tip)
      face(m, TURQ, { ex - 4.8, ey + 1.6, ez - 4.4 }, { ex + 4.8, ey + 1.6, ez - 4.4 }, { ex + s * 3.4, ey + 13, ez - 2.6 })
      e(s * 4, hy - 6.6, hz - 14.6, 5, 4, 4.4, s3, s4)
      local gx, gy, gz = s * 8, hy + 2.4, hz - 14.1
      e(gx, gy, gz, 4.8, 4.0, 2.2, s3, s4, { 70, 200, 124 }) e(gx, gy, gz - 1.7, 1.1, 3.2, .9, lite and 5 or 8, lite and 4 or 6, { 14, 40, 36 })
      ell(p(gx, gy + 3.2, gz - .2), 5.6, 1.7, 2.6, s3, s4, GOLD)                                                 -- Lid: gelassen und sehr von sich ueberzeugt
      S.eyes[#S.eyes + 1] = p(gx, gy, gz - 3)
      for w = -1, 1, lite and 2 or 1 do limb(p(s * 8, hy - 6 + w * .9, hz - 16), .32, p(s * 28, hy - 4 + w * 4, hz - 14), .12, 3, { 255, 240, 190 }) end
      if not lite then for k = 0, 1 do limb(p(s * (4.6 + k * 3.6), hy + 14.4 - k, hz - 8), .7, p(s * (4 + k * 3), hy + 9.4, hz - 12.8), .4, 5, { 150, 88, 24 }) end end
    end
    e(0, hy - 3.4, hz - 18.4, 2.3, 1.6, 1.2, lite and 6 or 10, lite and 4 or 6, RED)
    if not lite then                                                                                             -- zufriedenes Laecheln
      for s = -1, 1, 2 do for k = 0, 3 do local function q(t) return p(s * t * 1.7, hy - 8.6 - sin(t * .8) * 1.1, hz - 18.6 + t * .5) end limb(q(k), .4, q(k + 1), .4, 4, DARK) end end
    end
    e(0, hy + 10.6, hz - 11.6, 2.6, 3.2, 1.6, lite and 6 or 12, lite and 4 or 7, RED)
    -- Ranken: Der Urwald holt sich, was er kriegen kann
    if not lite then
      for _, v in ipairs({ { -20, 60, 2, -26, 16, 4 }, { 18, 28, -12, 20, 1, -20 } }) do
        for k = 0, 6 do
          local function q(t) return p(v[1] + (v[4] - v[1]) * t + sin(t * 9) * 1.4, v[2] + (v[5] - v[2]) * t, v[3] + (v[6] - v[3]) * t) end
          limb(q(k / 7), .5, q((k + 1) / 7), .5, 4, { 58, 126, 52 })
          local c = q((k + 1) / 7) ell(c, 1.8, .6, 1.8, 5, 3, { 84, 170, 70 })
        end
      end
    end
  end

  --- Sockel mit dem Tor zur Schatzkammer. R = erster Ring der Kammer
  local function plinth(R)
    local W, y1, z0, z1 = 44, 26, R.z, 226
    local wl, h = R.wl, R.h
    B.front = z0
    K.maxD, K.solid = 0, true
    local n = { 0, 0, -1 }
    local function wall(xa, xb, ya, yb) K.quad({ xa, yb, z0 }, { xb, yb, z0 }, { xb, ya, z0 }, { xa, ya, z0 }, STONE, T.CARVE, abs(xb - xa) / 12, (yb - ya) / 12, n) end
    -- Vorderseite: Die Kammer ist aussen fast rechteckig (sq klein), rundherum bleibt ein Rahmen
    local w2, h2 = 9.2, 11
    wall(-W, -w2, 0, y1) wall(w2, W, 0, y1) wall(-w2, w2, 8 + h2, y1)
    for s = -1, 1, 2 do K.quad({ s * W, y1, z0 }, { s * W, y1, z1 }, { s * W, 0, z1 }, { s * W, 0, z0 }, STONE, T.CARVE, 7, 2, { s, 0, 0 }) end
    K.quad({ -W, y1, z1 }, { W, y1, z1 }, { W, y1, z0 }, { -W, y1, z0 }, PALE, T.STONE, 7, 7, { 0, 1, 0 })
    K.solid = false
    -- Laibung und Rueckwand rund um die Tuer, damit zwischen Tor und Kammer nichts offen steht
    local zi = z0 + 3
    K.flags = 3
    local dark = { 170, 140, 96 }
    for s = -1, 1, 2 do
      K.quad({ s * w2, 8 + h2, z0 }, { s * w2, 8 + h2, zi }, { s * w2, 7, zi }, { s * w2, 7, z0 }, dark, T.STONE, .4, 1, { -s, 0, 0 })
      K.quad({ s * w2, 8 + h + 1, zi }, { s * (wl + 1), 8 + h + 1, zi }, { s * (wl + 1), 7, zi }, { s * w2, 7, zi }, dark, T.STONE, 1, 1, { 0, 0, 1 })
    end
    K.quad({ -w2, 8 + h2, z0 }, { w2, 8 + h2, z0 }, { w2, 8 + h2, zi }, { -w2, 8 + h2, zi }, dark, T.STONE, 1.6, .4, { 0, -1, 0 })
    K.quad({ -w2, 8 + h + 1, zi }, { w2, 8 + h + 1, zi }, { w2, 8 + h2, zi }, { -w2, 8 + h2, zi }, dark, T.STONE, 1.6, .4, { 0, 0, 1 })
    K.flags = 1
    -- Gesims, Fries mit Katzenkoepfen, Rahmen aus Gold
    K.box(-W - 1.5, y1 - 2.4, z0 - 1.6, W + 1.5, y1 + .6, z0 + 2, PALE, T.CARVE)
    for s = -1, 1, 2 do K.box(s * (w2 + 1) - 1, 7, z0 - 1.2, s * (w2 + 1) + 1, 8 + h2 + 1.4, z0 + .4, { 244, 190, 62 }, T.GOLD, 5) end
    K.box(-w2 - 2, 8 + h2, z0 - 1.2, w2 + 2, 8 + h2 + 2, z0 + .4, { 244, 190, 62 }, T.GOLD, 5)
    for k = -3, 3 do
      if abs(k) > 1 then
        local x, f = k * 11.4 + (k > 0 and 2 or -2), z0 - .9
        K.quad({ x - 4.4, 21, f }, { x + 4.4, 21, f }, { x + 4.4, 11, f }, { x - 4.4, 11, f }, { 96, 84, 64 }, nil, 1, 1, n)
        K.quad({ x - 2.9, 17.6, f - .7 }, { x + 2.9, 17.6, f - .7 }, { x + 2.2, 12.6, f - .7 }, { x - 2.2, 12.6, f - .7 }, { 250, 204, 76 }, nil, 1, 1, n)
        for s = -1, 1, 2 do
          K.tri({ x + s * 2.9, 17.5, f - .7 }, { x + s * .7, 17.5, f - .7 }, { x + s * 2.4, 20.2, f - .7 }, { 250, 204, 76 }, n)
          K.quad({ x + s * 1.3 - .5, 16.2, f - 1.2 }, { x + s * 1.3 + .5, 16.2, f - 1.2 }, { x + s * 1.3 + .4, 14.8, f - 1.2 }, { x + s * 1.3 - .4, 14.8, f - 1.2 }, { 40, 120, 100 }, nil, 1, 1, n)
        end
      end
    end
    -- zwei kleine Waechterkatzen neben dem Tor
    for s = -1, 1, 2 do
      local x, z = s * 17, z0 - 9
      K.box(x - 4, 7, z - 4, x + 4, 11, z + 4, STONE, T.CARVE, 6)
      local a, b = full() and 12 or 6, full() and 7 or 4
      ell({ x, 15, z + .8 }, 3.2, 4.4, 3.6, a, b, GOLD) ell({ x, 20.6, z - .8 }, 3, 2.6, 2.6, a, b, GOLD)
      for q = -1, 1, 2 do face({ x + q * 1.8, 23, z - .4 }, GOLD, { x + q * 2.8, 22.2, z - 1 }, { x + q * .7, 22.6, z - 1 }, { x + q * 2.2, 25.6, z - .6 }) limb({ x + q * 1.4, 15, z - 2 }, .9, { x + q * 1.4, 11.4, z - 3.2 }, .9, full() and 7 or 4, GOLD) end
    end
  end

  --- Tempelhof: Pflaster, Milchbecken, Saeulen
  local function court()
    K.solid = true
    K.maxD = full() and 330 or 240
    local n = full() and 6 or 3
    for i = 0, n - 1 do for j = 0, n - 1 do
      local x0, x1, z0, z1 = -54 + 108 * i / n, -54 + 108 * (i + 1) / n, 44 + (B.front - 44) * j / n, 44 + (B.front - 44) * (j + 1) / n
      K.quad({ x0, 7.95, z1 }, { x1, 7.95, z1 }, { x1, 7.95, z0 }, { x0, 7.95, z0 }, (i + j) % 2 == 0 and { 226, 220, 196 } or { 206, 202, 176 }, T.STONE, 1.4, 1.4, { 0, 1, 0 })
    end end
    K.solid = false
    K.quad({ -54, 7.95, 44 }, { 54, 7.95, 44 }, { 54, 4, 42 }, { -54, 4, 42 }, STONE, T.CARVE, 9, .5, { 0, .3, -1 })
    for s = -1, 1, 2 do K.quad({ s * 54, 7.95, 44 }, { s * 54, 7.95, B.front }, { s * 56, 4, B.front }, { s * 56, 4, 44 }, STONE, T.CARVE, 9, .5, { s, .3, 0 }) end
    -- Milchbecken mit Seerosen aus Keksen
    local m = full() and 18 or 8
    for i = 0, m - 1 do
      local a, b = 2 * pi * i / m, 2 * pi * (i + 1) / m
      local function p(t, r, y) return { -30 + sin(t) * r, 8 + y, 98 + cos(t) * r * 1.3 } end
      K.quad(p(a, 9.4, 1.9), p(b, 9.4, 1.9), p(b, 11.4, 1.9), p(a, 11.4, 1.9), PALE, nil, 1, 1, { 0, 1, 0 })
      K.quad(p(a, 11.4, 1.9), p(b, 11.4, 1.9), p(b, 11.8, 0), p(a, 11.8, 0), STONE, nil, 1, 1, { sin(a), 0, cos(a) })
      K.tri(p(a, 9.4, 1.4), p(b, 9.4, 1.4), { -30, 9.4, 98 }, { 250, 250, 244 }, { 0, 1, 0 })
    end
  end

  --- Saeule mit goldenem Katzenkopf; broken = abgebrochen
  local function column(x, z, h, y, broken)
    y = y or S14.natur.lie(x, z)
    local n = full() and 7 or 4
    K.box(x - 2.6, y - 2, z - 2.6, x + 2.6, y + 1.4, z + 2.6, STONE, T.CARVE, 6)
    limb({ x, y + 1.4, z }, 1.8, { x, y + h, z }, 1.6, n, function(_, i) return i % 2 == 0 and { 222, 212, 182 } or { 202, 192, 162 } end)
    if full() then for k = 1, 3 do local t = y + 1.4 + (h - 1.4) * k / 4 limb({ x, t - .3, z }, 2.05, { x, t + .3, z }, 2.05, n, { 180, 168, 138 }) end end
    if broken then ell({ x + 4, y + 1, z + 3 }, 1.8, 1.7, 3.4, n, 5, { 206, 196, 166 }) return end
    K.box(x - 2.3, y + h, z - 2.3, x + 2.3, y + h + 1.4, z + 2.3, PALE, T.CARVE, 5)
    local a, b = full() and 9 or 6, full() and 6 or 4
    ell({ x, y + h + 3.4, z }, 2.6, 2.2, 2.3, full() and a or 5, full() and b or 3, GOLD)
    for s = -1, 1, 2 do local m = { x + s * 1.6, y + h + 5, z } face(m, GOLD, { x + s * 2.5, y + h + 4.6, z - .6 }, { x + s * .5, y + h + 5.2, z - .6 }, { x + s * 2.1, y + h + 7.8, z }) face(m, GOLD, { x + s * 2.5, y + h + 4.6, z + .6 }, { x + s * .5, y + h + 5.2, z + .6 }, { x + s * 2.1, y + h + 7.8, z }) end
  end

  --- Brueckenseile, Bretterkanten und Pfosten der Haengebruecke; niedrige Kante und Pfeiler des Pendelstegs
  local function bridges(segs)
    local first, last
    for i = 1, G.NUM_SEGS do local s = segs[i] if s.zone == Z.BRUECKE and S14.overGorge(s) then first = first or i last = i end end
    B.bridge = { first, last }
    local step = full() and 1 or 5
    local ROPE = { 202, 170, 110 }
    K.maxD = full() and 240 or 190
    for i = first, last, step do
      local a, b = segs[i], segs[min(last + 1, i + step)]
      local function sag(k) local t = (k - first) / (last + 1 - first) return 3 + 5.5 * (2 * t - 1) ^ 2 end
      for side = -1, 1, 2 do
        local function p(s, o, y) return { s.wx - OX + s.rx * side * (s.hw + o), s.wy + y, s.wz - OZ + s.rz * side * (s.hw + o) } end
        local ya, yb = sag(i), sag(min(last + 1, i + step))
        local rs = S14.riese.segs[i]
        local open = side < 0 and rs and i >= S14.riese.from and i <= S14.riese.to and rs.free < 2.6      -- Muendung des Baumriesen: weder Seil noch Kantenbrett quer ueber den Weg
        if open then
        elseif full() then
          limb(p(a, 1.1, ya), .26, p(b, 1.1, yb), .26, 5, ROPE) limb(p(a, 1.1, ya * .5), .14, p(b, 1.1, yb * .5), .14, 3, ROPE) limb(p(a, 1.1, 0), .15, p(a, 1.1, ya), .15, 3, { 172, 142, 90 })
        else
          K.quad(p(a, 1.1, ya + .3), p(b, 1.1, yb + .3), p(b, 1.1, yb - .3), p(a, 1.1, ya - .3), ROPE) K.quad(p(a, 1.1, ya), p(a, 1.5, ya), p(a, 1.5, 0), p(a, 1.1, 0), ROPE)
        end
        if not open then
        K.quad(p(a, .1, .3), p(b, .1, .3), p(b, .1, -1), p(a, .1, -1), { 120, 82, 50 }, nil, 1, 1, { side * a.rx, 0, side * a.rz })
        K.quad(p(a, .1, .31), p(b, .1, .31), p(b, 1.2, .31), p(a, 1.2, .31), { 150, 104, 62 }, nil, 1, 1, { 0, 1, 0 })
        end
      end
    end
    for _, i in ipairs({ first - 1, last + 1 }) do
      local s = segs[i]
      for side = -1, 1, 2 do
        local o = side * (s.hw + (side < 0 and 13 or 3))                  -- links Platz fuer den Weg ueber den Baumriesen
        local x, z = s.wx - OX + s.rx * o, s.wz - OZ + s.rz * o
        K.box(x - 1.7, s.wy - 5, z - 1.7, x + 1.7, s.wy + 9, z + 1.7, STONE, T.CARVE, 6)
        local a, b = full() and 12 or 5, full() and 7 or 3
        ell({ x, s.wy + 11, z }, 2.3, 2.1, 2.1, a, b, GOLD)
        for q = -1, 1, 2 do face({ x + q * 1.4, s.wy + 12.4, z }, GOLD, { x + q * 2.2, s.wy + 12, z - .5 }, { x + q * .4, s.wy + 12.6, z - .5 }, { x + q * 1.8, s.wy + 15, z }) face({ x + q * 1.4, s.wy + 12.4, z }, GOLD, { x + q * 2.2, s.wy + 12, z + .5 }, { x + q * .4, s.wy + 12.6, z + .5 }, { x + q * 1.8, s.wy + 15, z }) end
      end
    end
    -- Pendelsteg
    local rs, rt = S14.steg.segs, S14.steg
    local st, a0, a1 = full() and 1 or 4, nil, nil
    for i = rt.from, rt.to do if B.onSteg(rs[i]) then a0 = a0 or i a1 = i end end
    B.steg = { a0, a1 }
    for i = a0, a1, st do
      local a, b = rs[i], rs[min(a1 + 1, i + st)]
      for side = -1, 1, 2 do
        local function p(s, o, y) return { s.wx - OX + s.rx * side * (s.hw + o), s.wy + y, s.wz - OZ + s.rz * side * (s.hw + o) } end
        K.quad(p(a, 0, 1.3), p(b, 0, 1.3), p(b, 0, .2), p(a, 0, .2), PALE, T.CARVE, .5, .2, { -side * a.rx, 0, -side * a.rz })
        K.quad(p(a, 0, 1.3), p(b, 0, 1.3), p(b, 1.2, 1.3), p(a, 1.2, 1.3), PALE, nil, 1, 1, { 0, 1, 0 })
        K.quad(p(a, 1.2, 1.3), p(b, 1.2, 1.3), p(b, 1.2, -3), p(a, 1.2, -3), STONE, T.CARVE, .5, .6, { side * a.rx, 0, side * a.rz })
      end
    end
    for _, u in ipairs({ .28, .72 }) do
      local s = rs[floor(a0 + (a1 - a0) * u)]
      local x, z = s.wx - OX, s.wz - OZ
      K.box(x - 3.6, -46, z - 3.4, x + 3.6, s.wy - 1, z + 3.4, STONE, T.CARVE, 9)
    end
    S14.swings = {}
    local base = a0 - 2
    for k, u in ipairs({ .10, .50, .90 }) do                                                                 -- Joche, an denen die Graeten pendeln
      local i = floor(a0 + (a1 - a0) * u)
      local s = rs[i]
      local yaw = math.atan(s.tx, s.tz)
      local function p(o, y, d) return { s.wx - OX + s.rx * o + s.tx * (d or 0), s.wy + y, s.wz - OZ + s.rz * o + s.tz * (d or 0) } end
      for side = -1, 1, 2 do
        local n = full() and 6 or 4
        limb(p(side * 9.4, -7), 1.3, p(side * 9.4, 19), 1.1, n, STONE)
        if full() then limb(p(side * 9.4, -7), 1, p(side * 5, -2.5), 1, n, STONE) end
        ell(p(side * 9.4, 20.6), 2, 1.8, 1.8, full() and 10 or 5, full() and 6 or 2, GOLD)
      end
      limb(p(-9.4, 18), 1, p(9.4, 18), 1, full() and 6 or 4, { 150, 104, 62 })
      S14.swings[k] = { seg = i, z = (i - 1) * G.SEG_LEN, amp = .74, spd = 1.5 + .15 * k, ph = k * 1.9, x = s.wx, y = s.wy + 18, zz = s.wz, yaw = yaw, hw = s.hw }
    end
  end

  local BARK, BARK2, MOSS = { 128, 96, 68 }, { 108, 80, 56 }, { 92, 146, 62 }

  --- Der gestuerzte Urwaldriese: halbierter hohler Stamm, seine Raender sind die Wand. Erst zu sehen, wenn er liegt (interior)
  local function fallen()
    local rt = S14.riese
    local rs = rt.segs
    B.riese = { x = 113, y = S14.natur.lie(113, -53) - 1, z = -53, yaw = .10, lean = pi / 2 + .03 }
    if r3d.interior then r3d.interior(true) end
    local a0, a1
    for i = rt.from, rt.to do if rs[i].free > 2.4 then a0 = a0 or i a1 = i end end
    B.trunk = { a0, a1 }
    local st = full() and 2 or 4
    K.maxD = full() and 300 or 170
    local function sec(s, side) return { { side * s.hw, .28 }, { side * (s.hw + .5), 2.2 }, { side * (s.hw + 2.1), 1.7 }, { side * (s.hw + 2.0), -2.6 }, { side * s.hw * .5, -6.2 } } end
    for i = a0, a1 - 1, st do
      local a, b = rs[i], rs[min(a1, i + st)]
      for side = -1, 1, 2 do
        local p, q = sec(a, side), sec(b, side)
        for k = 1, #p - 1 do
          local function P(s, c) return { s.wx - OX + s.rx * c[1], s.wy + c[2], s.wz - OZ + s.rz * c[1] } end
          local n = k == 1 and { -side * a.rx, .4, -side * a.rz } or k == 2 and { 0, 1, 0 } or { side * a.rx, k == 4 and -.8 or 0, side * a.rz }
          K.quad(P(a, p[k]), P(b, q[k]), P(b, q[k + 1]), P(a, p[k + 1]), k == 2 and (i // st % 3 == 0 and { 120, 176, 76 } or MOSS) or (i // st + k) % 2 == 0 and BARK or BARK2, nil, 1, 1, n)
        end
        if full() and i // st % 4 == (side + 1) then                                                -- Pilze am Stamm
          local c = { a.wx - OX + a.rx * side * (a.hw + 2.3), a.wy + .2, a.wz - OZ + a.rz * side * (a.hw + 2.3) }
          ell(c, 1.5, .5, 1.5, 7, 3, { 250, 150, 74 }) ell({ c[1], c[2] - 1.3, c[3] + 1 }, 1.1, .4, 1.1, 7, 3, { 255, 196, 110 })
        end
      end
      if i == a0 or i + st >= a1 then                                                             -- Stirnseite mit Jahresringen
        local s = i == a0 and a or b
        local d = i == a0 and -1 or 1
        local function P(l, y) return { s.wx - OX + s.rx * l, s.wy + y, s.wz - OZ + s.rz * l } end
        K.quad(P(-s.hw - 2, .2), P(s.hw + 2, .2), P(s.hw * .5, -6.2), P(-s.hw * .5, -6.2), { 206, 164, 108 }, nil, 1, 1, { s.tx * d, 0, s.tz * d })
      end
    end
    -- Wurzelteller neben dem Anfang, Krone neben dem Ende
    local s = rs[a0]
    local rx, rz, ry = s.wx - OX - s.rx * 13, s.wz - OZ - s.rz * 13, s.wy
    for k = 0, full() and 9 or 5 do local t = k * 2 * pi / (full() and 10 or 6) limb({ rx, ry + 3, rz }, 2.6, { rx - s.tx * 4 + s.rx * cos(t) * 8, ry + 4 + sin(t) * 9, rz - s.tz * 4 + s.rz * cos(t) * 8 }, .4, full() and 6 or 3, k % 2 == 0 and BARK or BARK2) end
    local g = { { 60, 138, 62 }, { 92, 172, 76 }, { 42, 108, 54 }, { 128, 196, 88 } }
    local function leaves(x, y, z, r, q) ell({ x, y, z }, r, r * .6, r * .9, full() and 11 or 6, full() and 6 or 3, function(k, i) return k < 1 and g[4] or (i * 3 + k + q) % 4 == 0 and g[2] or (i + k) % 2 == 0 and g[1] or g[3] end) end
    leaves(98, 11, 32, 11, 1) leaves(106, 10, 26, 8, 2) leaves(92, 12, 22, 8, 3)
    -- ein dicker Ast ist quer auf die Haengebruecke gekracht
    limb({ 123.8, 4.4, -7 }, 1.6, { 131, 5.4, -9 }, 1.7, full() and 8 or 5, BARK) limb({ 131, 5.4, -9 }, 1.7, { 147, 3, -14 }, .8, full() and 8 or 5, BARK2)
    leaves(133, 6.4, -9, 5.4, 1) leaves(141, 4.6, -13, 5, 2) leaves(128, 5.8, -5, 3.6, 3)
    if r3d.interior then r3d.interior(false) end
    K.maxD = 0
  end

  --- Wipfelpfad: Bretterweg durch die Kronen, an dicken Staemmen aufgehaengt
  local function canopyWalk()
    local rt = S14.wipfel
    local rs = rt.segs
    local a0, a1
    for i = rt.from, rt.to do if rs[i].free > 2.4 then a0 = a0 or i a1 = i end end
    B.walk = { a0, a1 }
    local st = full() and 1 or 4
    local ROPE = { 202, 170, 110 }
    K.maxD = full() and 220 or 130
    for i = a0, a1 - 1, st do
      local a, b = rs[i], rs[min(a1, i + st)]
      for side = -1, 1, 2 do
        local function p(s, o, y) return { s.wx - OX + s.rx * side * (s.hw + o), s.wy + y, s.wz - OZ + s.rz * side * (s.hw + o) } end
        local ya, yb = 2.7 - .5 * abs(sin(i * pi / 8)), 2.7 - .5 * abs(sin((i + st) * pi / 8))
        K.quad(p(a, 1.0, ya + .22), p(b, 1.0, yb + .22), p(b, 1.0, yb - .22), p(a, 1.0, ya - .22), ROPE, nil, 1, 1, { -side * a.rx, 0, -side * a.rz })
        if full() then K.quad(p(a, 1.0, ya * .5 + .12), p(b, 1.0, yb * .5 + .12), p(b, 1.0, yb * .5 - .12), p(a, 1.0, ya * .5 - .12), ROPE, nil, 1, 1, { -side * a.rx, 0, -side * a.rz }) end
        K.quad(p(a, 1.1, .3), p(b, 1.1, .3), p(b, 1.1, -.9), p(a, 1.1, -.9), i % 2 == 0 and { 134, 92, 56 } or { 116, 78, 48 }, nil, 1, 1, { side * a.rx, 0, side * a.rz })
        K.quad(p(a, 0, .26), p(b, 0, .26), p(b, 1.1, .26), p(a, 1.1, .26), { 156, 110, 66 }, nil, 1, 1, { 0, 1, 0 })
        if i % (full() and 2 or 8) == 0 then K.box(p(a, 1.0, 0)[1] - .16, a.wy - .5, p(a, 1.0, 0)[3] - .16, p(a, 1.0, 0)[1] + .16, a.wy + ya + .3, p(a, 1.0, 0)[3] + .16, { 150, 108, 70 }, nil, nil, true) end
      end
    end
    local g = { { 60, 138, 62 }, { 92, 172, 76 }, { 42, 108, 54 }, { 128, 196, 88 } }
    for q, u in ipairs({ .16, .42, .68, .9 }) do                                                       -- Staemme mit Plattform und Krone
      local s = rs[floor(a0 + (a1 - a0) * u)]
      local side = q % 2 == 0 and 1 or -1
      local x, z = s.wx - OX + s.rx * side * (s.hw + 4.4), s.wz - OZ + s.rz * side * (s.hw + 4.4)
      if S14.natur.nearRoad(x, z) < 3 then side = -side x, z = s.wx - OX + s.rx * side * (s.hw + 4.4), s.wz - OZ + s.rz * side * (s.hw + 4.4) end
      if S14.natur.nearRoad(x, z) > 3 then
        local y = S14.natur.lie(x, z)
        limb({ x, y - 3, z }, 3.4, { x, s.wy + 16, z }, 2.0, full() and 10 or 5, function(_, i) return i % 3 == 0 and BARK2 or BARK end)
        for k = 0, full() and 2 or 0 do local t = k * 2.1 + q ell({ x + cos(t) * 5 * (k > 0 and 1 or 0), s.wy + 19 + k, z + sin(t) * 5 }, 9 - k, 5, 8, full() and 10 or 6, full() and 6 or 3, function(j, i) return j < 1 and g[4] or (i * 3 + j) % 4 == 0 and g[2] or (i + j) % 2 == 0 and g[1] or g[3] end) end
      end
      limb({ x, s.wy - 1, z }, .7, { s.wx - OX - s.rx * side * s.hw, s.wy - 1, s.wz - OZ - s.rz * side * s.hw }, .7, full() and 6 or 4, BARK2)
    end
    K.maxD = 0
  end

  --- Wasserfaelle: der, durch den man fliegt, und der grosse am Ende der Schlucht
  local function falls(segs)
    local lip = segs[S14.lip]
    local x0, y0, zl = lip.wx - OX, lip.wy, lip.wz - OZ
    local R
    for _, g in ipairs(S14.hoehle.portals) do if g.style == "fall" then R = g.R end end
    K.maxD = full() and 340 or 240
    -- Felsdach ueber dem Vorsprung
    local top, under = R.y + R.h + 18, R.y + 19
    local za, zb = R.z + 1, zl - 8
    local ROCKC = { 206, 198, 182 }
    K.quad({ x0 - 27, top, za }, { x0 + 27, top, za }, { x0 + 24, top - 5, zb }, { x0 - 24, top - 5, zb }, { 190, 214, 170 }, T.GRASS, 4, 1.6, { 0, 1, 0 })
    K.quad({ x0 - 26, under, za }, { x0 + 26, under, za }, { x0 + 24, under + 2, zb }, { x0 - 24, under + 2, zb }, { 150, 146, 150 }, T.ROCK, 4, 1.6, { 0, -1, 0 })
    K.quad({ x0 - 24, top - 5, zb }, { x0 + 24, top - 5, zb }, { x0 + 24, under + 2, zb }, { x0 - 24, under + 2, zb }, ROCKC, T.ROCK, 4, .8, { 0, 0, -1 })
    for s = -1, 1, 2 do
      K.quad({ x0 + s * 27, top, za }, { x0 + s * 24, top - 5, zb }, { x0 + s * 24, under + 2, zb }, { x0 + s * 26, under, za }, ROCKC, T.ROCK, 1.6, .8, { s, 0, 0 })
      -- Felspfeiler links und rechts der Absprungkante
      K.quad({ x0 + s * 13, under + 3, za - 1 }, { x0 + s * 15, under + 3, zb + 5 }, { x0 + s * 14, -6, zb + 4 }, { x0 + s * 12, -6, za - 1 }, { 176, 170, 166 }, T.ROCK, 1.4, 2.2, { -s, 0, 0 })
      K.quad({ x0 + s * 15, under + 3, zb + 5 }, { x0 + s * 27, under + 3, zb + 7 }, { x0 + s * 27, -20, zb + 7 }, { x0 + s * 14, -20, zb + 4 }, ROCKC, T.ROCK, 1.2, 3, { 0, 0, -1 })
    end
    K.flags = 3
    local n = full() and 14 or 6                                                                              -- Vorhang: in der Mitte duenne Straehnen
    for k = 0, n - 1 do
      local a, b = -22 + 44 * k / n, -22 + 44 * (k + 1) / n
      local mid = abs(a + b) / 2
      if mid < 7 then local c = (a + b) / 2 a, b = c - .5, c + .5 end
      if mid > 7 or full() then
        local j = 1.4 * sin(k * 2.1)
        local bright = mid < 7 and { 226, 244, 252 } or k % 2 == 0 and { 255, 255, 255 } or { 214, 236, 248 }
        K.quad({ x0 + a, top - 4.4, zb + 1 }, { x0 + b, top - 4.4, zb + 1 }, { x0 + b, top - 7, zb - 1.6 }, { x0 + a, top - 7, zb - 1.6 }, bright, T.FOAM, .4, .3, { 0, .4, -1 })
        K.quad({ x0 + a, top - 7, zb - 1.6 }, { x0 + b, top - 7, zb - 1.6 }, { x0 + b + j * .4, -43, zb - 4 + j }, { x0 + a + j * .4, -43, zb - 4 + j }, bright, T.FOAM, .4, 5, { 0, 0, -1 })
      end
    end
    -- grosser Fall am Westende
    local xw = -214
    local c = zc(xw)
    local m = full() and 8 or 3
    for k = 0, m - 1 do
      local z0, z1 = c - 32 + 64 * k / m, c - 32 + 64 * (k + 1) / m
      local j0, j1 = 3 * sin(k * 1.7), 3 * sin((k + 1) * 1.7)
      K.quad({ xw - 9, 16, z0 }, { xw - 9, 16, z1 }, { xw + j1 * .4, 12, z1 }, { xw + j0 * .4, 12, z0 }, { 230, 246, 252 }, T.FOAM, 1, .5, { .4, 1, 0 })
      K.quad({ xw + j0 * .4, 12, z0 }, { xw + j1 * .4, 12, z1 }, { xw + 5 + j1, -43, z1 }, { xw + 5 + j0, -43, z0 }, k % 2 == 0 and { 255, 255, 255 } or { 214, 238, 250 }, T.FOAM, 1, 4, { 1, 0, 0 })
    end
    K.quad({ xw - 46, 16, c - 36 }, { xw - 46, 16, c + 36 }, { xw - 8, 16, c + 36 }, { xw - 8, 16, c - 36 }, { 255, 255, 255 }, T.WATER, 3, 5, { 0, 1, 0 })
    K.flags = 1
    local WHITE = { 240, 249, 252 }
    for k = 0, full() and 13 or 1 do ell({ xw + 9 + K.rnd() * 7, -43 + K.rnd() * 3, c - 28 + 56 * k / (full() and 13 or 1) }, 5 + K.rnd() * 3, 3.4 + K.rnd() * 2, 5 + K.rnd() * 2, 7, 4, WHITE) end
    for k = 0, full() and 9 or 2 do ell({ x0 - 20 + 40 * k / (full() and 9 or 2), -43 + K.rnd() * 2, zb - 7 - K.rnd() * 4 }, 4 + K.rnd() * 2, 3 + K.rnd() * 2, 4 + K.rnd() * 2, 7, 4, WHITE) end
  end

  --- Riesenbaum an der Schlucht: An seinem Ast haengt die Liane
  local function vineTree()
    local n = full() and 12 or 6
    local y = S14.natur.lie(-96, -58)
    local ax, ay, az = -127, 74, -30
    B.vine = { x = ax + OX, y = ay, z = az + OZ }
    K.maxD = full() and 320 or 0
    local bark, bark2 = { 116, 88, 64 }, { 130, 102, 74 }
    limb({ -94, y - 3, -62 }, 7.4, { -96, 44, -52 }, 4.6, n, function(_, i) return i % 3 == 0 and bark2 or bark end)
    limb({ -96, 44, -52 }, 4.6, { -110, 68, -40 }, 3.4, n, bark) limb({ -110, 68, -40 }, 3.4, { -140, 80, -24 }, 1.4, n, bark) limb({ -96, 44, -52 }, 4, { -78, 70, -58 }, 2, n, bark)
    for k = 0, full() and 6 or 3 do local t = k * 2 * pi / (full() and 7 or 4) limb({ -94 + cos(t) * 15, S14.natur.lie(-94 + cos(t) * 15, -64 + sin(t) * 9) - 1, -64 + sin(t) * 9 }, 1.1, { -94 + cos(t) * 4, y + 13, -62 + sin(t) * 4 }, 3, full() and 6 or 3, bark) end
    local g = { { 60, 138, 62 }, { 92, 172, 76 }, { 42, 108, 54 }, { 128, 196, 88 } }
    for q, c in ipairs({ { -112, 84, -42, 20, 9 }, { -138, 90, -24, 17, 8 }, { -78, 80, -60, 18, 9 }, { -100, 96, -52, 18, 8 }, { -124, 96, -36, 14, 7 } }) do
      ell({ c[1], c[2], c[3] }, c[4], c[5], c[4] * .9, full() and 15 or 6, full() and 7 or 3, function(k, i) return k < 2 and g[4] or (i * 3 + k + q) % 4 == 0 and g[2] or (i + k) % 2 == 0 and g[1] or g[3] end)
    end
    if full() then for k = 0, 7 do local x, z = -140 + k * 8, -30 - k * 3 local yy = 80 - k * 1.2 limb({ x, yy, z }, .3, { x + 1, yy - 14 - (k * 7 % 12), z }, .15, 3, k % 2 == 0 and g[1] or g[2]) end end
  end

  --- Kurventafeln wie auf den anderen Strecken, aussen in engen Kurven
  local function signs(segs)
    local last, count = 0, 0
    for i = 6, G.NUM_SEGS - 4 do
      local s = segs[i]
      local bend = s.dYaw or 0
      local side = bend > 0 and -1 or 1
      if abs(bend) > .075 and not s.gap and i - last >= (full() and 5 or 9) and not (s.mouth and s.mouth.side == side) and not (side < 0 and s.noRailL) and not (side > 0 and s.noRailR) then
        last, count = i, count + 1
        local wide = not s.cave or (side < 0 and s.rockL or s.rockR or 0) > s.hw + 5         -- in engen Hoehlen schmalere Tafeln, nichts ragt ueber die Bahn
        local off = side * (s.hw + (wide and 3.2 or 1.5))
        G.SHAPES.curveSign(s.wx + s.rx * off, s.wz + s.rz * off, s, s.wy + 3.0, s.wy + (wide and 6.0 or 4.6), wide and 2.1 or 1.4, -side, count % 2 == 0 and G.C.amber or G.C.orange, 200, s.cave and 3 or 7)
      end
    end
  end

  function B.build(segs)
    B.STATUE.eyes = {}
    B.cnt = {}
    local c0 = K.count
    local function mark(n) B.cnt[#B.cnt + 1] = n .. "=" .. K.count - c0 c0 = K.count end
    local R
    for _, g in ipairs(S14.hoehle.portals) do if g.style == "sockel" then R = g.R end end
    plinth(R) mark("plinth")
    statue() if r3d.interior then r3d.interior(false) end mark("statue")
    court() mark("court")
    K.maxD = full() and 250 or 120
    for k = 0, full() and 7 or 3 do                                                                           -- Saeulen der Prachtallee
      local z = -286 + k * (full() and 19 or 40)
      column(-15.5, z, 17, nil, k == 3) column(15.5, z, 17, nil, k == 5)
    end
    for _, p in ipairs({ { -48, 58, 18 }, { -48, 92, 18 }, { -48, 126, 18 }, { 48, 128, 18 }, { 48, 100, 18 } }) do column(p[1], p[2], p[3], 8) end
    mark("saeulen")
    bridges(segs) mark("bridges")
    falls(segs) mark("falls")
    vineTree() mark("vineTree")
    fallen() mark("riese")
    canopyWalk() mark("wipfel")
    signs(segs) mark("signs")
    K.maxD = 0
  end
  return B
end
