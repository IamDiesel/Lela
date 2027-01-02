-- Lola-Kart 3D · Strecke 15 (Freibad Wasserscheu): alles Gebaute
--
-- Eingang, Babybecken, Rutschen, Kanal, Kiosk, Liegewiese, Volleyballfeld, Spielplatz, Wellenbad, Zehner, Sprungbecken.
-- B.place(px, py, r) sucht zu einem Punkt des Streckenplans den naechsten freien Platz neben Bahn, Zaun und Becken.
-- frame(...) rechnet in Koordinaten des Bauteils: x = quer, y = hoch, z = nach vorn (Schauseite).
return function(G, S15, K, W)
  local B = { cnt = {} }
  local sin, cos, pi, abs, floor, min, max, sqrt, atan = math.sin, math.cos, math.pi, math.abs, math.floor, math.min, math.max, math.sqrt, math.atan
  local OX, OZ, T, Z, P, N, full = K.OX, K.OZ, K.T, S15.Z, S15.P, S15.natur, S15.full
  local RED, WHITE, BLUE, YEL, GREEN, PINK, TEAL, WOOD, DARK, STEEL = { 232, 70, 66 }, { 252, 250, 246 }, { 54, 142, 220 }, { 255, 204, 64 }, { 106, 190, 92 }, { 255, 134, 184 }, { 60, 196, 196 }, { 206, 160, 104 }, { 58, 50, 62 }, { 196, 212, 224 }
  local GAY = { RED, YEL, BLUE, GREEN, PINK, TEAL }

  ---------------------------------------------------------------------------
  -- Werkzeug
  ---------------------------------------------------------------------------
  local function ell(c, rx, ry, rz, seg, rng, col, half)
    local top = half and pi / 2 or pi
    local function p(k, i) local t, a = top * k / rng, 2 * pi * i / seg return { c[1] + rx * sin(t) * cos(a), c[2] + ry * cos(t), c[3] + rz * sin(t) * sin(a) } end
    local was = K.solid
    K.solid = true
    for k = 0, rng - 1 do for i = 0, seg - 1 do
      local a, b, d, e = p(k, i), p(k, i + 1), p(k + 1, i + 1), p(k + 1, i)
      local n = { (d[1] + e[1]) / 2 - c[1], ((a[2] + d[2]) / 2 - c[2]) * 1.2, (d[3] + e[3]) / 2 - c[3] }
      local cc = type(col) == "function" and col(k, i) or col
      if k == 0 then K.tri(a, d, e, cc, n) elseif k == rng - 1 and not half then K.tri(a, b, d, cc, n) else K.quad(a, b, d, e, cc, nil, 1, 1, n) end
    end end
    K.solid = was
  end
  local function limb(a, ra, b, rb, n, col)
    local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
    local l = sqrt(dx * dx + dy * dy + dz * dz)
    dx, dy, dz = dx / l, dy / l, dz / l
    local ux, uy, uz = 0, 1, 0
    if abs(dy) > .9 then ux, uy = 1, 0 end
    local vx, vy, vz = dy * uz - dz * uy, dz * ux - dx * uz, dx * uy - dy * ux
    local m = sqrt(vx * vx + vy * vy + vz * vz) vx, vy, vz = vx / m, vy / m, vz / m
    ux, uy, uz = vy * dz - vz * dy, vz * dx - vx * dz, vx * dy - vy * dx
    local function p(c, r, i) local t = 2 * pi * i / n local s, k = sin(t) * r, cos(t) * r return { c[1] + ux * k + vx * s, c[2] + uy * k + vy * s, c[3] + uz * k + vz * s } end
    local was = K.solid
    K.solid = true
    for i = 0, n - 1 do
      local t = 2 * pi * (i + .5) / n
      K.quad(p(b, rb, i), p(b, rb, i + 1), p(a, ra, i + 1), p(a, ra, i), type(col) == "function" and col(i) or col, nil, 1, 1, { ux * cos(t) + vx * sin(t), uy * cos(t) + vy * sin(t), uz * cos(t) + vz * sin(t) })
    end
    K.solid = was
  end
  B.ell, B.limb = ell, limb

  -- Buchstaben aus 5 x 5 Kaestchen, jede Zeile eine Zahl von 0 bis 31
  local FONT = { A = { 14, 17, 31, 17, 17 }, B = { 30, 17, 30, 17, 30 }, C = { 15, 16, 16, 16, 15 }, D = { 30, 17, 17, 17, 30 }, E = { 31, 16, 30, 16, 31 }, F = { 31, 16, 30, 16, 16 }, G = { 15, 16, 19, 17, 15 }, H = { 17, 17, 31, 17, 17 },
    I = { 14, 4, 4, 4, 14 }, J = { 15, 2, 2, 18, 12 }, Y = { 17, 10, 4, 4, 4 }, K = { 17, 18, 28, 18, 17 }, L = { 16, 16, 16, 16, 31 }, M = { 17, 27, 21, 17, 17 }, N = { 17, 25, 21, 19, 17 }, O = { 14, 17, 17, 17, 14 }, P = { 30, 17, 30, 16, 16 }, R = { 30, 17, 30, 18, 17 },
    S = { 15, 16, 14, 1, 30 }, T = { 31, 4, 4, 4, 4 }, U = { 17, 17, 17, 17, 14 }, W = { 17, 17, 21, 27, 17 }, Z = { 31, 2, 4, 8, 31 }, ["1"] = { 4, 12, 4, 4, 14 }, ["0"] = { 14, 19, 21, 25, 14 }, ["!"] = { 4, 4, 4, 0, 4 } }

  --- Bauplatz: cx, y, cz = Mitte am Boden, yaw = Blickrichtung der Schauseite
  local function frame(cx, y, cz, yaw)
    local F = { x = cx, y = y, z = cz, yaw = yaw }
    local c, s = cos(yaw), sin(yaw)
    local function p(x, h, z) return { cx + x * c + z * s, y + h, cz - x * s + z * c } end
    F.p = p
    local function dir(n) return n and { n[1] * c + n[3] * s, n[2], -n[1] * s + n[3] * c } end
    function F.quad(a, b, d, e, col, tex, us, vs, n) K.quad(p(a[1], a[2], a[3]), p(b[1], b[2], b[3]), p(d[1], d[2], d[3]), p(e[1], e[2], e[3]), col, tex, us, vs, dir(n)) end
    function F.tri(a, b, d, col, n) K.tri(p(a[1], a[2], a[3]), p(b[1], b[2], b[3]), p(d[1], d[2], d[3]), col, dir(n)) end
    function F.box(x0, y0, z0, x1, y1, z1, col, tex, sc, cap, capTex)
      local function q(x, z) local a = p(x, 0, z) return { a[1], a[3] } end
      K.prism({ q(x0, z0), q(x1, z0), q(x1, z1), q(x0, z1) }, y + y0, y + y1, col, tex, sc, cap, capTex, true)
    end
    function F.ell(x, h, z, rx, ry, rz, a, b, col, half) ell(p(x, h, z), rx, ry, rz, a, b, col, half) end
    function F.limb(x0, y0, z0, r0, x1, y1, z1, r1, n, col) limb(p(x0, y0, z0), r0, p(x1, y1, z1), r1, n, col) end
    --- Schrift auf der Schauseite, x = Mitte, h = Oberkante, z = Ebene, s = Groesse eines Kaestchens
    function F.text(txt, x, h, z, s, col)
      if not full() then return end
      local w = (#txt * 6 - 1) * s
      local was, md = K.solid, K.maxD
      K.maxD = min(md > 0 and md or 200, 200)
      for i = 1, #txt do
        local g = FONT[txt:sub(i, i)]
        for r = 1, g and 5 or 0 do
          local b = 0
          while b < 5 do
            local e = b
            while e < 5 and g[r] >> (4 - e) & 1 == 1 do e = e + 1 end
            if e > b then
              local x0, x1 = x + w / 2 - ((i - 1) * 6 + b) * s, x + w / 2 - ((i - 1) * 6 + e) * s
              F.quad({ x0, h - (r - 1) * s, z }, { x1, h - (r - 1) * s, z }, { x1, h - r * s - .02, z }, { x0, h - r * s - .02, z }, col, nil, 1, 1, { 0, 0, 1 })
            end
            b = max(e, b + 1)
          end
        end
      end
      K.solid, K.maxD = was, md
    end
    function F.near(d) K.maxD = full() and d or min(d, 150) end
    return F
  end

  --- Sucht ab (px, py) in Kreisen den naechsten freien Platz mit Radius r. Liefert x, z oder nil
  function B.place(px, py, r, far)
    local x, z = P(px, py)
    for d = 0, far or 40, 1.5 do
      for k = 0, d == 0 and 0 or 11 do
        local a = k * pi / 6 + d
        local u, v = x + cos(a) * d, z + sin(a) * d
        if N.free(u, v, r) then N.take(u, v, r) return u, v end
      end
    end
  end
  local function toRoad(x, z)
    local _, _, hit = N.nearRoad(x, z)
    if not hit then return 0 end
    return atan(hit[1] - x, hit[2] - z)
  end
  --- Bauteil mit Schauseite zur Bahn (oder fester Richtung)
  local function lot(px, py, r, yaw, far)
    local x, z = B.place(px, py, r, far)
    if not x then return end
    local y = 1e9
    for k = 0, 3 do y = min(y, N.lie(x + cos(k * pi / 2) * r * .6, z + sin(k * pi / 2) * r * .6)) end
    return frame(x, y, z, yaw or toRoad(x, z))
  end
  --- Modell fest hinstellen (nur volle Details)
  local function put(name, x, y, z, yaw, size, maxD)
    local id = G.M3.id and G.M3.id[name]
    if full() and id and r3d.add_mesh then r3d.add_mesh(id, x + OX, y, z + OZ, yaw or 0, size, maxD or 200) end
  end
  local function pic(key, x, y, z, h, maxD)                  -- gemaltes Bild, wo es keine Modelle gibt
    local spr = G.R3H.spr[key]
    if spr then G.R3H.addProp(spr, x + OX, y, z + OZ, h, maxD or 170, false) end
  end
  local function awning(F, x0, x1, y0, z0, y1, z1, n, a, b)  -- Markise in Streifen
    for k = 0, n - 1 do
      local u, v = x0 + (x1 - x0) * k / n, x0 + (x1 - x0) * (k + 1) / n
      local c = k % 2 == 0 and a or b
      F.quad({ u, y0, z0 }, { v, y0, z0 }, { v, y1, z1 }, { u, y1, z1 }, c, nil, 1, 1, { 0, 1, .4 })
      if full() then F.quad({ u, y1, z1 }, { v, y1, z1 }, { v, y1 - .7, z1 }, { u, y1 - .7, z1 }, c, nil, 1, 1, { 0, 0, 1 }) end
    end
  end

  ---------------------------------------------------------------------------
  -- Kleinkram: Liegen, Handtuecher, Sonnenschirme, Kratzbaeume, Laternen
  ---------------------------------------------------------------------------
  local function towel(x, z, yaw, k)
    local F = frame(x, N.lie(x, z) + .14, z, yaw)
    local a, b = GAY[k % 6 + 1], k % 3 == 0 and WHITE or GAY[(k + 2) % 6 + 1]
    F.near(130)
    local n = full() and 5 or 1
    for q = 0, n - 1 do
      local function h(t) return N.lie(x + sin(yaw) * t, z + cos(yaw) * t) - N.lie(x, z) end
      local u, v = -2.4 + 4.8 * q / n, -2.4 + 4.8 * (q + 1) / n
      F.quad({ -1.25, h(v), v }, { 1.25, h(v), v }, { 1.25, h(u), u }, { -1.25, h(u), u }, q % 2 == 0 and a or b, nil, 1, 1, { 0, 1, 0 })
    end
  end
  local function lounger(x, z, yaw, k)
    if not full() then return end
    local F = frame(x, N.lie(x, z), z, yaw)
    F.near(130)
    local c = GAY[k % 6 + 1]
    F.box(-1.1, .8, -2.2, 1.1, 1.0, 1.0, WHITE, nil, nil, c)
    F.quad({ -1.1, 2.5, 2.4 }, { 1.1, 2.5, 2.4 }, { 1.1, 1, 1 }, { -1.1, 1, 1 }, c, nil, 1, 1, { 0, 1, -1 })
    for _, q in ipairs({ { -1, -2 }, { .8, -2 }, { -1, .8 }, { .8, .8 } }) do F.box(q[1], -.3, q[2], q[1] + .2, .8, q[2] + .2, STEEL) end
  end
  local function shade(x, z, k)
    if full() then
      put(k % 2 == 0 and "parasolA" or "parasolB", x, N.lie(x, z), z, k, 7, 230)
    else pic(k % 2 == 0 and "s12SunA" or "s12SunB", x, N.lie(x, z), z, 7) end
  end
  local function cattree(x, z, k)                              -- Kratzbaum: Sisalstaemme, Liegebretter, Hoehle
    local y = N.lie(x, z)
    if not full() then pic("k9Cattree", x, y, z, 9) return end
    local F = frame(x, y, z, k * 1.3)
    F.near(170)
    local plush = GAY[(k + 3) % 6 + 1]
    F.box(-2.3, -.5, -2.3, 2.3, .5, 2.3, plush)
    local function pole(px, pz, y0, y1) local t = {} for i = 0, 7 do local a = F.p(px + cos(i * pi / 4) * .5, 0, pz + sin(i * pi / 4) * .5) t[i + 1] = { a[1], a[3] } end K.prism(t, y + y0, y + y1, K.WHITE, T.SISAL, 3, nil, nil, true) end
    pole(-1.2, -1, .5, 8) pole(1.3, .9, .5, 5.2) pole(-1.1, 1.1, .5, 3)
    F.box(-2.5, 3, -.4, .2, 3.4, 2.6, WHITE, nil, nil, plush) F.box(0, 5.2, -.4, 2.8, 5.6, 2.4, WHITE, nil, nil, plush) F.box(-2.6, 8, -2.4, .3, 8.4, .4, WHITE, nil, nil, plush)
    F.box(.2, .5, -2.2, 2.2, 2.6, -.3, plush) F.quad({ .7, 2.1, -2.22 }, { 1.7, 2.1, -2.22 }, { 1.7, .7, -2.22 }, { .7, .7, -2.22 }, DARK, nil, 1, 1, { 0, 0, -1 })
    F.limb(-2.2, 8, .2, .06, -2.2, 6.1, .2, .06, 4, WHITE) F.ell(-2.2, 5.8, .2, .42, .42, .42, 7, 5, RED)
  end
  local function lamp(x, z, h)
    local y = N.lie(x, z)
    K.maxD = full() and 200 or 110
    K.box(x - .2, y - 1, z - .2, x + .2, y + h, z + .2, WHITE, nil, nil, true)
    if full() then ell({ x, y + h + .6, z }, .8, .8, .8, 8, 5, { 255, 246, 214 }) end
    G.NIGHT.lamp(x + OX, y + h + .6, z + OZ, "warm", 1.1, 11)
  end

  ---------------------------------------------------------------------------
  -- Bogen ueber der Bahn: zwei Pfosten ausserhalb der Zaeune und ein Schild
  ---------------------------------------------------------------------------
  local function gate(i, txt, h, col, col2, post, size)
    local s = G.segs[i]
    local l, r = (s.eL or s.hw + 1.2) + 1.2, (s.eR or s.hw + 1.2) + 1.2
    local F = frame(s.wx - OX, s.wy, s.wz - OZ, atan(s.tx, s.tz) + pi)      -- Schauseite zu den Ankommenden: +x ist dort links
    F.near(260)
    for _, e in ipairs({ { l, -1 }, { -r, 1 } }) do
      F.box(e[1] - .8, -3, -.8, e[1] + .8, h, .8, post or WHITE)
      if full() then F.ell(e[1], h + 1.5, 0, 1.3, 1.3, 1.3, 10, 7, col2) for q = -1, 1, 2 do F.tri({ e[1] + q * 1.2, h + 1.9, 0 }, { e[1] + q * .3, h + 2.7, 0 }, { e[1] + q * 1.1, h + 3.6, 0 }, col2, { 0, 0, 1 }) end end
    end
    F.box(-r, h - 4, -.35, l, h, .35, col)
    local w = (#txt * 6 - 1) * (size or .42)
    F.text(txt, (l - r) / 2, h - 2 + (size or .42) * 2.5, .42, size or .42, WHITE)
    F.text(txt, (l - r) / 2, h - 2 + (size or .42) * 2.5, .42, size or .42, WHITE)
    return F, l, r, w
  end

  ---------------------------------------------------------------------------
  -- Eingang und Umkleiden
  ---------------------------------------------------------------------------
  local function entrance(segs)
    gate(S15.at(560, 1035, 1, 60), "FREIBAD WASSERSCHEU", 13, BLUE, YEL, WHITE, .24)
    local F = lot(560, 1115, 8)
    if F then                                                 -- Kassenhaeuschen
      F.near(260)
      F.box(-6, -2, -4, 6, 7, 3, { 255, 250, 236 }, T.PLASTER, 8)
      F.quad({ -4, 5.2, 3.05 }, { 1, 5.2, 3.05 }, { 1, 2.6, 3.05 }, { -4, 2.6, 3.05 }, { 70, 90, 120 }, nil, 1, 1, { 0, 0, 1 })
      F.quad({ 2.4, 5.2, 3.05 }, { 4.8, 5.2, 3.05 }, { 4.8, 0, 3.05 }, { 2.4, 0, 3.05 }, BLUE, nil, 1, 1, { 0, 0, 1 })
      if full() then F.box(-4.4, 2.2, 3, 1.4, 2.6, 4.4, WOOD) end
      F.box(-7, 7, -5, 7, 7.8, 5, RED, nil, nil, { 240, 96, 90 })
      F.box(-4.6, 7.8, 3.6, 4.6, 10.6, 4.1, WHITE) F.text("KASSE", 0, 10.1, 4.15, .28, RED)
    end
    -- Umkleiden: gestreifte Kabinen, unter einer Tuer schauen Pfoten heraus
    for j, q in ipairs({ { 860, 1105 }, { 1060, 1105 }, { 350, 1110 } }) do
      local F2 = lot(q[1], q[2], full() and 9 or 8)
      if F2 then
        local n = full() and 5 or 2
        local w = 15 / n
        for k = 0, n - 1 do
          local x, c = -7.5 + k * w, GAY[(k + j) % 6 + 1]
          F2.near(200)
          F2.box(x + .1, -1.5, -2.4, x + w - .1, 6.2, 2, WHITE, T.PLASTER, 8)
          F2.tri({ x - .1, 6.2, 2.3 }, { x + w / 2, 8.2, 2.3 }, { x + w + .1, 6.2, 2.3 }, c, { 0, 0, 1 })
          F2.quad({ x - .1, 6.1, -2.6 }, { x + w / 2, 8.2, -2.6 }, { x + w / 2, 8.2, 2.3 }, { x - .1, 6.1, 2.3 }, c, nil, 1, 1, { -1, 1, 0 })
          F2.quad({ x + w + .1, 6.1, -2.6 }, { x + w / 2, 8.2, -2.6 }, { x + w / 2, 8.2, 2.3 }, { x + w + .1, 6.1, 2.3 }, c, nil, 1, 1, { 1, 1, 0 })
          if full() then
            F2.near(120)
            for e = 0, 2 do F2.quad({ x + .5 + e * .7, 5.4, 2.05 }, { x + 1.05 + e * .7, 5.4, 2.05 }, { x + 1.05 + e * .7, 1, 2.05 }, { x + .5 + e * .7, 1, 2.05 }, c, nil, 1, 1, { 0, 0, 1 }) end
            F2.quad({ x + .5, 1, 2.04 }, { x + 2.5, 1, 2.04 }, { x + 2.5, 0, 2.04 }, { x + .5, 0, 2.04 }, DARK, nil, 1, 1, { 0, 0, 1 })
            if k % 3 == 1 then for e = 0, 1 do F2.ell(x + 1.1 + e * .8, .25, 2.3, .32, .25, .5, 6, 4, { 244, 170, 90 }) end end
          end
        end
      end
    end
    -- Duschen neben dem Fussbecken
    for _, q in ipairs({ { 320, 950 }, { 290, 1068 } }) do
      local F3 = lot(q[1], q[2], 2.6)
      if F3 and full() then
        F3.near(150)
        F3.box(-2, -.6, -2, 2, .16, 2, WHITE, T.TILE, 3) F3.limb(0, 0, -1.4, .16, 0, 6, -1.4, .16, 6, STEEL) F3.limb(0, 6, -1.4, .16, 0, 6.2, .2, .14, 6, STEEL)
        F3.ell(0, 6, .4, .7, .35, .7, 9, 4, STEEL)
        for k = 0, 5 do local a = k * 1.05 F3.limb(cos(a) * .4, 5.8, .4 + sin(a) * .4, .03, cos(a) * .9, .2, .4 + sin(a) * .9, .03, 3, { 190, 234, 250 }) end
      end
    end
  end

  ---------------------------------------------------------------------------
  -- Babybecken: Pilzbrunnen, Elefantenrutsche, Wassereimer ueber der Bahn
  ---------------------------------------------------------------------------
  local function baby()
    local p = N.pool("baby")
    local function inPool(px, py) local x, z = P(px, py) if N.fence(x, z) > 2.5 and N.poolAt(x, z, 3) then return x, N.ground(x, z), z end end
    local x, y, z = inPool(262, 770)
    if x then
      K.maxD = full() and 220 or 120
      limb({ x, y, z }, .9, { x, 4.4, z }, .7, full() and 9 or 5, WHITE)
      ell({ x, 4.2, z }, 4.4, 2.4, 4.4, full() and 16 or 8, full() and 5 or 2, function(k, i) return (i * 2 + k * 3) % 7 == 0 and WHITE or RED end, true)
      if full() then for k = 0, 17 do local a = k / 18 * 2 * pi local c, s = cos(a), sin(a) K.quad({ x + c * 4.3, 4.3, z + s * 4.3 }, { x + c * 4.3 - s * .5, 4.3, z + s * 4.3 + c * .5 }, { x + c * 4.9 - s * .5, -.3, z + s * 4.9 + c * .5 }, { x + c * 4.9, -.3, z + s * 4.9 }, { 196, 236, 250 }, nil, 1, 1, { c, .2, s }) end end
    end
    x, y, z = inPool(270, 870)
    if x then                                                 -- Elefant, der Ruessel ist die Rutsche
      local F = frame(x, y, z, -1.2)
      F.near(200)
      local g, g2 = { 120, 170, 226 }, { 150, 194, 240 }
      F.ell(0, 3, 0, 2.6, 2.5, 3, full() and 12 or 7, full() and 8 or 4, g) F.ell(0, 5.2, 2.4, 1.9, 1.8, 1.8, full() and 12 or 6, full() and 8 or 4, g2)
      if full() then
        for e = -1, 1, 2 do
          F.ell(e * 2.1, 5.3, 2, .4, 1.6, 1.3, 9, 6, PINK) F.ell(e * .8, 5.7, 3.9, .34, .42, .3, 7, 5, WHITE) F.ell(e * .8, 5.7, 4.15, .17, .22, .14, 6, 4, DARK)
          for q = -1, 1, 2 do F.limb(e * 1.4, 0, q * 1.6, .7, e * 1.4, 2.2, q * 1.6, .8, 7, g) end
        end
        for k = 0, 4 do F.box(-.8, 1 + k * .9, -3.6 + k * .25, .8, 1.25 + k * .9, -3.1 + k * .25, YEL) end
      end
      F.quad({ -.8, 4.9, 3.8 }, { .8, 4.9, 3.8 }, { .8, 1.3, 7.2 }, { -.8, 1.3, 7.2 }, PINK, nil, 1, 1, { 0, 1, 1 })
      for e = -1, 1, 2 do F.quad({ e * .8, 5.4, 3.8 }, { e * .8, 1.9, 7.2 }, { e * .8, 1.3, 7.2 }, { e * .8, 4.9, 3.8 }, g2, nil, 1, 1, { -e, 0, 0 }) end
    end
    -- Geruest mit Eimer (der Eimer selbst kippt: track15_leben.lua)
    local i = S15.at(160, 765, 1, 200)
    S15.eimer = i
    local s = G.segs[i]
    local F = frame(s.wx - OX, s.wy, s.wz - OZ, atan(s.tx, s.tz) + pi)
    local l, r = (s.eL or 8) + 1, (s.eR or 8) + 1
    F.near(230)
    for _, e in ipairs({ l, -r }) do F.limb(e, -2, 0, .5, e, 14, 0, .4, full() and 8 or 4, YEL) if full() then F.limb(e, 9, 0, .25, e > 0 and e - 4 or e + 4, 13.6, 0, .25, 6, BLUE) end end
    F.limb(-r, 14, 0, .4, l, 14, 0, .4, full() and 8 or 4, BLUE)
    if full() then for k = -1, 1, 2 do F.limb(0, 14, k * 1.6, .1, 0, 12.5, k * 1.6, .1, 5, STEEL) end F.box(-1, 14.2, -.4, 1, 15.6, .4, RED) end
  end

  ---------------------------------------------------------------------------
  -- Rutschen
  ---------------------------------------------------------------------------
  local function stilts(list, a, b, step, drop, col)
    for i = a, b, full() and step or step * 2 do
      local s = list[i]
      if s.air and not s.gap then
        for side = -1, 1, 2 do
          local x, z = s.wx - OX + s.rx * side * s.hw * .7, s.wz - OZ + s.rz * side * s.hw * .7
          local g = N.ground(x, z)
          if s.wy - g > drop and N.nearRoad(x, z) > 2.5 then
            K.maxD = full() and 230 or 130
            if full() then limb({ x, g - 1, z }, .42, { x, s.wy - .5, z }, .34, 7, col) else K.quad({ x - .4, s.wy, z }, { x + .4, s.wy, z }, { x + .4, g, z }, { x - .4, g, z }, col) end
          end
        end
      end
    end
  end

  --- Wannenrand und Unterseite einer offenen Rutsche
  local function trough(list, a, b, nextOf, col, col2, under, h)
    local step = full() and 1 or 3
    for i = a, b - 1, step do
      local s, q = list[i], list[min(b, i + step)]
      if not s.gap then
        local function p(e, o, y) return { e.wx - OX + e.rx * o, e.wy + y, e.wz - OZ + e.rz * o } end
        K.maxD = full() and 300 or 170
        for side = -1, 1, 2 do
          local L = side < 0
          local w, v = W.rim(s, side), W.rim(q, side)
          if not (L and (s.noRailL or q.noRailL) or not L and (s.noRailR or q.noRailR)) then
            local c = i // 2 % 2 == 0 and col or col2
            local inn = { -side * s.rx, .6, -side * s.rz }
            if h > 1 then
              K.quad(p(q, side * (v + .7), h * .45), p(s, side * (w + .7), h * .45), p(s, side * w, .28), p(q, side * v, .28), c, nil, 1, 1, inn)
              K.quad(p(q, side * (v + 1.1), h), p(s, side * (w + 1.1), h), p(s, side * (w + .7), h * .45), p(q, side * (v + .7), h * .45), c, nil, 1, 1, inn)
              if full() then K.quad(p(q, side * (v + 1.6), h), p(s, side * (w + 1.6), h), p(s, side * (w + 1.1), h), p(q, side * (v + 1.1), h), WHITE, nil, 1, 1, { 0, 1, 0 }) end
            end
            K.quad(p(q, side * (v + (h > 1 and 1.6 or .1)), h), p(s, side * (w + (h > 1 and 1.6 or .1)), h), p(s, side * w * .8, -1), p(q, side * v * .8, -1), under, nil, 1, 1, { side * s.rx, -.2, side * s.rz })
          end
        end
        K.quad(p(s, -s.hw * .8, -1), p(s, s.hw * .8, -1), p(q, q.hw * .8, -1), p(q, -q.hw * .8, -1), under, nil, 1, 1, { 0, -1, 0 })
      end
    end
  end

  --- Roehre ueber der Bahn: Halbrund von Rand zu Rand. cols(i) -> aussen, innen
  local function tube(list, a, b, h, cols, flag)
    local n, step = full() and 10 or 5, full() and 1 or 3
    for i = a, b do list[i][flag], list[i].tunnel = true, 3 end
    local function P2(s, k, grow)
      local t = pi * k / n
      local w = s.hw + 1.3 + (grow or 0)
      local o, y = -cos(t) * w, sin(t) * (h + (grow or 0)) - (k == 0 and 1 or k == n and 1 or 0)
      return { s.wx - OX + s.rx * o, s.wy + y, s.wz - OZ + s.rz * o }
    end
    for i = a, b - 1, step do
      local s, q = list[i], list[min(b, i + step)]
      local c, d = cols(i)
      K.maxD, K.solid = full() and 260 or 130, true
      for k = 0, n - 1 do
        local t = pi * (k + .5) / n
        local out = { -cos(t) * s.rx, sin(t), -cos(t) * s.rz }
        K.quad(P2(q, k, .5), P2(q, k + 1, .5), P2(s, k + 1, .5), P2(s, k, .5), c, nil, 1, 1, out)
        K.quad(P2(q, k), P2(q, k + 1), P2(s, k + 1), P2(s, k), d, nil, 1, 1, { -out[1], -out[2], -out[3] })
      end
      local function low(e, o) return { e.wx - OX + e.rx * o, e.wy - .1, e.wz - OZ + e.rz * o } end
      K.quad(low(q, -q.hw - 1.4), low(q, q.hw + 1.4), low(s, s.hw + 1.4), low(s, -s.hw - 1.4), d, nil, 1, 1, { 0, 1, 0 })
      K.solid = false
    end
    for _, e in ipairs({ a, b }) do                            -- dicker Wulst an beiden Enden
      local s = list[e]
      K.maxD = full() and 260 or 130
      for k = 0, n - 1 do K.quad(P2(s, k, 1.1), P2(s, k + 1, 1.1), P2(s, k + 1, -.1), P2(s, k, -.1), WHITE) end
    end
  end

  local function slides(segs)
    gate(S15.at(238, 298, 1, 260), "RUTSCHEN", 12, { 88, 170, 84 }, YEL, WOOD, .34)
    local r = S15.rutsche
    trough(segs, r[1], r[2], S15.nextOf, { 255, 104, 164 }, { 255, 138, 188 }, { 214, 76, 134 }, 2.6)
    stilts(segs, r[1] + 6, r[2], 9, 2.5, WHITE)
    local L = S15.loch
    local a, b = L.tubeA, L.tubeB
    tube(L.segs, a, b, 8.4, function(i) return i // 3 % 2 == 0 and { 62, 54, 104 } or { 84, 72, 136 }, i // 2 % 2 == 0 and { 30, 26, 56 } or { 38, 32, 70 } end, "tube")
    stilts(L.segs, L.from, L.to, 8, 2.5, { 120, 110, 160 })
    for i = a + 1, b - 1 do                                    -- Sternenlichter in der Roehre
      local s = L.segs[i]
      for k = 1, full() and 2 or 1 do
        local t = (.16 + .68 * ((i * 7 + k * 5) % 11) / 10) * pi
        local x, y, z = s.wx - OX - s.rx * cos(t) * (s.hw + 1.1), s.wy + sin(t) * 8.1, s.wz - OZ - s.rz * cos(t) * (s.hw + 1.1)
        local c, r = ({ YEL, WHITE, { 150, 220, 255 }, PINK })[(i + k) % 4 + 1], .34 + .1 * (i % 3)
        local ux, uy, uz = s.rx * sin(t), cos(t), s.rz * sin(t)
        K.maxD, K.flags = 150, 3
        K.quad({ x + s.tx * r, y, z + s.tz * r }, { x + ux * r, y + uy * r, z + uz * r }, { x - s.tx * r, y, z - s.tz * r }, { x - ux * r, y - uy * r, z - uz * r }, c)
        K.flags = 1
      end
    end
    local km = S15.kami
    trough(km.segs, km.edge[1] + 1, km.edge[2], nil, nil, nil, { 108, 60, 168 }, .25)
    stilts(km.segs, km.from + 8, km.to, 7, 3, { 190, 160, 230 })
  end

  ---------------------------------------------------------------------------
  -- Kanal und Kiosk
  ---------------------------------------------------------------------------
  local function canal()
    for _, q in ipairs({ { 760, 175 }, { 950, 162 } }) do       -- Schwimmreifen als Torbogen
      local s = G.segs[S15.at(q[1], q[2])]
      local F = frame(s.wx - OX, -.4, s.wz - OZ, atan(s.tx, s.tz) + pi)
      F.near(230)
      local R, m = 14.2, full() and 20 or 9
      for k = 0, m - 1 do
        local a, b = pi * k / m, pi * (k + 1) / m
        F.limb(cos(a) * R, sin(a) * 12.5 - .6, 0, 1.3, cos(b) * R, sin(b) * 12.5 - .6, 0, 1.3, full() and 8 or 4, (k // (full() and 2 or 1)) % 2 == 0 and (q[1] < 800 and YEL or RED) or WHITE)
      end
      if q[1] < 800 and full() then                          -- der vordere ist eine Ente
        F.ell(0, 15.4, .2, 2.6, 2.4, 2.4, 12, 8, YEL) F.ell(0, 14.9, 2.5, 1.5, .5, 1.2, 9, 5, { 255, 140, 50 })
        for e = -1, 1, 2 do F.ell(e * 1.1, 16.1, 1.9, .4, .5, .3, 7, 5, DARK) F.ell(e * 1.2, 16.3, 2.15, .13, .16, .1, 5, 3, WHITE) end
      end
    end
  end

  local function table4(x, z, k)
    local F = frame(x, N.lie(x, z), z, k * .8)
    if not full() then return end
    F.near(140)
    F.limb(0, -.2, 0, .18, 0, 2.3, 0, .18, 6, STEEL)
    local t = {} for i = 0, 9 do local a = F.p(cos(i * pi / 5) * 1.9, 0, sin(i * pi / 5) * 1.9) t[i + 1] = { a[1], a[3] } end
    K.prism(t, F.y + 2.3, F.y + 2.55, WHITE, nil, nil, GAY[k % 6 + 1], nil, true)
    for i = 0, 2 do local a = i * 2.1 F.box(cos(a) * 2.9 - .6, -.2, sin(a) * 2.9 - .6, cos(a) * 2.9 + .6, 1.35, sin(a) * 2.9 + .6, GAY[(k + 2) % 6 + 1]) end
    F.box(-.7, 2.55, -.3, .1, 3.2, .4, RED) for i = 0, 3 do F.box(-.6 + i * .17, 3.2, -.1, -.5 + i * .17, 3.75 + (i % 2) * .2, .05, YEL) end      -- Pommes
  end

  local function kiosk()
    local F = lot(1180, 268, 11)
    if F then
      B.kiosk = F
      F.near(280)
      F.box(-9, -2, -6, 9, 3, 3, { 255, 246, 226 }, T.WOOD, 8) F.box(-9, 3, -6, 9, 8, -5.4, { 255, 246, 226 }, T.WOOD, 8)
      for _, x in ipairs({ -9, 8.4 }) do F.box(x, 3, -6, x + .6, 8, 3, { 255, 246, 226 }, T.WOOD, 8) end
      F.quad({ -8.4, 8, -5.3 }, { 8.4, 8, -5.3 }, { 8.4, 3, -5.3 }, { -8.4, 3, -5.3 }, { 120, 84, 70 }, nil, 1, 1, { 0, 0, 1 })
      F.box(-9.6, 3, 2, 9.6, 3.5, 4.4, WOOD)
      F.box(-9.6, 8, -6.6, 9.6, 8.7, 3.2, RED)
      awning(F, -9.6, 9.6, 8.6, 3, 6.6, 7, full() and 12 or 4, RED, WHITE)
      F.box(-6.6, 8.7, 2.2, 6.6, 12.4, 2.8, BLUE) F.text("KIOSK", 0, 11.9, 2.86, .42, WHITE)
      if full() then
        -- Dach: riesiges Eis und riesige Pommes
        F.limb(-6, 8.7, -2.4, .3, -6, 13, -2.4, 1.7, 10, { 232, 176, 100 })
        F.ell(-6, 14, -2.4, 2.1, 1.9, 2.1, 12, 7, PINK) F.ell(-6, 16.4, -2.4, 1.7, 1.6, 1.7, 12, 7, { 250, 244, 220 }) F.ell(-6, 18.2, -2.4, .6, .6, .6, 8, 5, RED)
        F.box(3.4, 8.7, -4, 8, 12.4, -1, RED) for k = 0, 9 do local x, z = 3.8 + (k % 5) * .85, -3.5 + (k // 5) * 1.4 F.box(x, 12, z, x + .55, 14 + (k * 7 % 5) * .5, z + .55, YEL) end
        F.text("POMMES", 0, 7.9, -5.2, .2, YEL) F.text("EIS", 6, 2.4, 3.06, .24, BLUE)
        for k = 0, 5 do F.box(-7 + k * 1.1, 3.5, 2.6, -6.5 + k * 1.1, 4.5, 3.1, GAY[k % 6 + 1]) end
        F.box(3, 3.5, 2.4, 4.4, 4.2, 3.6, RED) for k = 0, 4 do F.box(3.1 + k * .24, 4.2, 2.9, 3.24 + k * .24, 4.9 + (k % 2) * .25, 3.05, YEL) end
      end
      G.NIGHT.stall(F.x + OX, F.y, F.z + OZ, 12)
    end
    for k, q in ipairs({ { 1110, 262 }, { 1250, 285 }, { 1080, 300 }, { 1215, 335 }, { 1140, 345 }, { 1180, 130 } }) do
      local x, z = B.place(q[1], q[2], 3.8, 24)
      if x then table4(x, z, k) shade(x, z, k) end
    end
    local M = lot(1040, 262, 3)
    if M and full() then                                       -- Muelleimer, eine Wespe wohnt schon darin
      M.near(130)
      M.limb(0, -.4, 0, 1, 0, 2.6, 0, 1.15, 10, { 90, 150, 90 }) M.ell(0, 2.6, 0, 1.2, .9, 1.2, 10, 4, { 110, 176, 106 }, true)
      S15.wasps = {} for k = 1, 3 do S15.wasps[k] = { M.x + OX, M.y + 4.4 + k * .3, M.z + OZ } end
    end
  end

  ---------------------------------------------------------------------------
  -- Liegewiese
  ---------------------------------------------------------------------------
  local function meadow()
    local n = 0
    local function group(px, py, k)
      local x, z = B.place(px, py, full() and 5.4 or 5, 22)
      if not x then return end
      n = n + 1
      local yaw = k * .35
      shade(x, z, k)
      for q = 0, 1 do
        local a = yaw + (q == 0 and -1 or 1) * .35
        local o = q == 0 and -2.5 or 2.5
        local u, v = x + cos(yaw) * o, z - sin(yaw) * o
        if (k + q) % 3 == 0 then lounger(u, v, a, k + q) else towel(u, v, a, k + q) end
      end
      if full() and k % 2 == 0 then
        local F = frame(x, N.lie(x, z), z, yaw)
        F.near(110)
        F.box(.9, -.2, -1.5, 2.2, .9, -.6, BLUE, nil, nil, WHITE) F.box(-1, -.2, 2.4, -.2, .7, 3, GAY[k % 6 + 1])    -- Kuehlbox, Tasche
      end
    end
    local spots = { { 1255, 330 }, { 1240, 400 }, { 1290, 440 }, { 1425, 330 }, { 1435, 420 }, { 1430, 250 }, { 1180, 400 }, { 1110, 420 }, { 1060, 365 }, { 1040, 440 }, { 400, 560 }, { 340, 610 }, { 400, 680 }, { 330, 500 }, { 410, 470 },
      { 430, 950 }, { 700, 690 }, { 720, 960 }, { 820, 965 }, { 400, 840 }, { 560, 660 }, { 640, 690 }, { 300, 420 }, { 1290, 1000 }, { 1300, 880 }, { 420, 400 }, { 940, 970 }, { 1090, 960 }, { 380, 760 }, { 480, 1100 }, { 100, 1000 }, { 720, 1100 }, { 950, 300 }, { 870, 270 }, { 760, 262 } }
    for k, q in ipairs(spots) do if full() or k % 2 == 1 and k < 24 then group(q[1], q[2], k) end end
    for k, q in ipairs({ { 1265, 365 }, { 1430, 380 }, { 1200, 440 }, { 370, 560 }, { 410, 620 }, { 660, 965 }, { 1400, 470 }, { 1075, 395 }, { 1265, 925 } }) do
      if full() or k < 4 then local x, z = B.place(q[1], q[2], 3.6, 24) if x then cattree(x, z, k) end end
    end
    -- Was danach noch leer ist, belegen die Fruehaufsteher: Schirm und zwei Handtuecher
    local free = {}
    for t = 1, full() and 900 or 300 do
      if #free >= (full() and 64 or 22) then break end
      local x, z = -228 + 456 * K.rnd(), -170 + 340 * K.rnd()
      local ok = N.free(x, z, 4.6)
      for _, f in ipairs(free) do if (f[1] - x) ^ 2 + (f[2] - z) ^ 2 < 17 ^ 2 then ok = false end end
      if ok then
        free[#free + 1] = { x, z }
        N.take(x, z, 4.6)
        local yaw = K.rnd() * 6
        shade(x, z, t)
        towel(x + cos(yaw) * 2.4, z - sin(yaw) * 2.4, yaw + .2, t)
        if full() then towel(x - cos(yaw) * 2.4, z + sin(yaw) * 2.4, yaw - .3, t + 2) end
      end
    end
    B.groups = n + #free
  end

  ---------------------------------------------------------------------------
  -- Beachvolleyball: das Feld liegt innen an der Bahn
  ---------------------------------------------------------------------------
  local function volley()
    local F = lot(1235, 495, 15, nil, 50)
    if not F then return end
    B.court = F
    F.near(300)
    local function flat(x0, z0, x1, z1, h, col, tex, n)
      n = full() and n or 1
      for i = 0, n - 1 do for j = 0, n - 1 do
        local function q(x, z) local a = F.p(x, 0, z) return { x, N.lie(a[1], a[3]) - F.y + h, z } end
        local a, b, c, d = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n, z0 + (z1 - z0) * j / n, z0 + (z1 - z0) * (j + 1) / n
        F.quad(q(a, d), q(b, d), q(b, c), q(a, c), col, tex, 1.2, 1.2, { 0, 1, 0 })
      end end
    end
    flat(-12, -9, 12, 9, .2, { 255, 246, 226 }, T.SAND, 5)
    for _, l in ipairs({ { -9, -6, -8.7, 6 }, { 8.7, -6, 9, 6 }, { -9, -6, 9, -5.7 }, { -9, 5.7, 9, 6 } }) do flat(l[1], l[2], l[3], l[4], .3, BLUE, nil, 3) end
    for _, z in ipairs({ -6.8, 6.8 }) do F.limb(0, -.5, z, .25, 0, 6, z, .22, full() and 7 or 4, YEL) end
    F.quad({ 0, 5.9, -6.8 }, { 0, 5.9, 6.8 }, { 0, 5.4, 6.8 }, { 0, 5.4, -6.8 }, WHITE)
    F.quad({ 0, 3.2, -6.8 }, { 0, 3.2, 6.8 }, { 0, 3, 6.8 }, { 0, 3, -6.8 }, WHITE)
    if full() then for k = 1, 11 do local z = -6.8 + 13.6 * k / 12 F.quad({ 0, 5.4, z - .05 }, { 0, 5.4, z + .05 }, { 0, 3.2, z + .05 }, { 0, 3.2, z - .05 }, { 226, 236, 244 }) end for k = 1, 3 do local y = 3.2 + k * .55 F.quad({ 0, y + .05, -6.8 }, { 0, y + .05, 6.8 }, { 0, y - .05, 6.8 }, { 0, y - .05, -6.8 }, { 226, 236, 244 }) end end
    -- kleine Tribuene
    if full() then for k = 0, 2 do F.box(-7, -.6, -11 - k * 1.5, 7, .9 + k * 1.1, -9.6 - k * 1.5, k % 2 == 0 and BLUE or YEL, nil, nil, WOOD, T.WOOD) end end
  end

  ---------------------------------------------------------------------------
  -- Spielplatz: Raupentunnel, Sandkasten, Wippe, Schaukel, Kletterburg
  ---------------------------------------------------------------------------
  local function playground()
    local rt = S15.raupe
    local a, b = rt.wormA, rt.wormB
    tube(rt.segs, a, b, 8.2, function(i) return (i - a) // 2 % 2 == 0 and { 120, 206, 84 } or { 246, 214, 72 }, (i - a) // 2 % 2 == 0 and { 84, 152, 66 } or { 190, 160, 60 } end, "worm")
    local s = rt.segs[a]
    local F = frame(s.wx - OX - s.tx, s.wy, s.wz - OZ - s.tz, atan(s.tx, s.tz) + pi)
    F.near(260)
    for e = -1, 1, 2 do                                        -- Gesicht ueber dem Maul
      F.ell(e * 2.6, 9.4, 0, 1.9, 2.1, 1.2, full() and 12 or 7, full() and 8 or 4, WHITE) F.ell(e * 2.3, 9.1, 1.0, .8, 1, .5, full() and 9 or 5, full() and 6 or 3, DARK)
      if full() then
        F.ell(e * 2.05, 9.6, 1.42, .28, .32, .2, 6, 4, WHITE)
        F.limb(e * 1.6, 11, -.6, .2, e * 3.2, 14, -.2, .16, 6, { 84, 152, 66 }) F.ell(e * 3.2, 14.4, -.2, .8, .8, .8, 8, 6, RED)
        F.ell(e * 5.6, 5.6, .5, .9, .8, .3, 9, 5, PINK)
      end
    end
    for i = a + 2, b - 2, 4 do local q = rt.segs[i] if full() then for e = -1, 1, 2 do ell({ q.wx - OX + q.rx * e * (q.hw + 2.4), .6, q.wz - OZ + q.rz * e * (q.hw + 2.4) }, .9, .9, 1.1, 8, 5, RED) end end end
    -- Sandkasten unter dem Sprung: liegt genau in der Luecke der Bahn
    local l = rt.leap
    for i = l.kick - 4, l.kick do                             -- Wangen der Rampe
      local u, v = rt.segs[i], rt.segs[i + 1]
      for e = -1, 1, 2 do
        local function q(s, y) return { s.wx - OX + s.rx * e * s.hw, y, s.wz - OZ + s.rz * e * s.hw } end
        K.quad(q(u, u.wy + .25), q(v, v.wy + .25), q(v, v.kickBase), q(u, u.kickBase or u.wy), { 255, 150, 50 }, nil, nil, nil, { u.rx * e, 0, u.rz * e })
      end
    end
    do
      local v = rt.segs[l.kick + 1]
      local function q(o, y) return { v.wx - OX + v.rx * o, y, v.wz - OZ + v.rz * o } end
      K.quad(q(-v.hw, v.wy + .25), q(v.hw, v.wy + .25), q(v.hw, v.kickBase), q(-v.hw, v.kickBase), { 255, 150, 50 }, nil, nil, nil, { v.tx, 0, v.tz })
    end
    for i = l.from - 1, l.to do
      local u, v = rt.segs[i], rt.segs[i + 1]
      local function p(e, o, y) return { e.wx - OX + e.rx * o, e.kickBase and e.kickBase + y or y, e.wz - OZ + e.rz * o } end
      K.maxD = 200
      K.quad(p(v, -v.hw - 1, .34), p(v, v.hw + 1, .34), p(u, u.hw + 1, .34), p(u, -u.hw - 1, .34), { 255, 240, 206 }, T.SAND, 1.5, .5, { 0, 1, 0 })
    end
    -- Geraete: Schaukel, Rutsche mit Kletterturm, Karussell
    local S = lot(1240, 790, 7)
    if S then
      S.near(220)
      for e = -1, 1, 2 do for q = -1, 1, 2 do S.limb(e * 5.4, -.6, q * 2.2, .25, e * 4.8, 8, 0, .2, full() and 6 or 3, RED) end end
      S.limb(-5, 8, 0, .25, 5, 8, 0, .25, full() and 6 or 3, YEL)
      B.swing = { x = S.x, y = S.y + 8, z = S.z, yaw = S.yaw }
    end
    local C = lot(1120, 790, 9)
    if C then
      C.near(240)
      for _, q in ipairs({ { -3, -3 }, { 2.4, -3 }, { -3, 2.4 }, { 2.4, 2.4 } }) do C.box(q[1], -.8, q[2], q[1] + .6, 10, q[2] + .6, WOOD) end
      C.box(-3.2, 5, -3.2, 3.2, 5.5, 3.2, WOOD, T.WOOD, 4)
      local top = { 0, 13.6, 0 }
      for k, q in ipairs({ { -3.6, -3.6, 3.6, -3.6 }, { 3.6, -3.6, 3.6, 3.6 }, { 3.6, 3.6, -3.6, 3.6 }, { -3.6, 3.6, -3.6, -3.6 } }) do C.tri({ q[1], 9.8, q[2] }, { q[3], 9.8, q[4] }, top, k % 2 == 0 and RED or YEL, { q[1] + q[3], 3, q[2] + q[4] }) end
      C.quad({ 3.2, 5.5, -1.3 }, { 3.2, 5.5, 1.3 }, { 9, .6, 1.3 }, { 9, .6, -1.3 }, BLUE, nil, 1, 1, { 1, 1, 0 })
      if full() then
        for e = -1, 1, 2 do C.quad({ 3.2, 6.4, e * 1.3 }, { 9, 1.4, e * 1.3 }, { 9, .6, e * 1.3 }, { 3.2, 5.5, e * 1.3 }, TEAL, nil, 1, 1, { 0, 0, -e }) end
        for k = 0, 5 do C.box(-4.4, .4 + k * .85, -.9, -4.2, .62 + k * .85, .9, YEL) end C.limb(-4.3, 0, -1, .14, -4.3, 6.6, -1, .14, 5, WOOD) C.limb(-4.3, 0, 1, .14, -4.3, 6.6, 1, .14, 5, WOOD)
        for k = 0, 4 do C.box(-3 + k * 1.3, 5.5, 2.8, -2.6 + k * 1.3, 7.4, 3, GAY[k + 1]) end
      end
    end
    -- Wippe: zwei Sitze neben der Bahn, das Brett ist die Bahn selbst
    local w = G.segs[S15.hops[1]]
    for e = -1, 1, 2 do
      local o = e * (w.hw + 1.9)
      local F2 = frame(w.wx - OX + w.rx * o, w.wy - (w.y or 0) * 0, w.wz - OZ + w.rz * o, atan(w.tx, w.tz))
      F2.near(170)
      F2.ell(0, 0, 0, .8, 2.6, 2.6, full() and 12 or 7, full() and 4 or 2, e > 0 and RED or BLUE, true)
    end
  end

  ---------------------------------------------------------------------------
  -- Wellenbad: Wellenmaschine, Hochsitz; auf dem Grund liegt, was in einem Sommer so verloren geht
  ---------------------------------------------------------------------------
  local function waves()
    local p = N.pool("welle")
    local far, yaw = 0, 0                                     -- die Maschine steht dort am Rand, wo am meisten Platz ist
    for k = 0, 35 do
      local a = k / 36 * 2 * pi
      local x, z = N.rimAt(p, a, 1, 4)
      local d = min(N.fence(x, z), N.fence(N.rimAt(p, a + .12, 1, 4)), N.fence(N.rimAt(p, a - .12, 1, 4)))
      if d > far then far, yaw = d, a end
    end
    if far > 5 then
      local x, z = N.rimAt(p, yaw, 1, 3.4)
      N.take(x, z, 9)
      local F = frame(x, 0, z, atan(p.x - x, p.z - z))
      F.near(280)
      F.box(-10, -1, -4, 10, 6, 0, { 236, 244, 248 }, T.PLASTER, 8) F.box(-10.6, 6, -4.6, 10.6, 6.8, .8, BLUE)
      for k = 0, full() and 4 or 1 do local w = full() and 4 or 10 F.quad({ -9.6 + k * w, 2.6, .06 }, { -9.6 + k * w + w - 1, 2.6, .06 }, { -9.6 + k * w + w - 1, -1, .06 }, { -9.6 + k * w, -1, .06 }, DARK, nil, 1, 1, { 0, 0, 1 }) end
      F.text("WELLENBAD", 0, 5.4, .08, .34, BLUE)
      B.machine = { x, z, yaw }
    end
    -- Fundsachen und Stoepsel
    local function onFloor(px, py) local x, z = P(px, py) return x, N.ground(x, z), z end
    local cx, cy, cz = p.x, N.ground(p.x, p.z), p.z
    S15.plug = { cx, cy, cz }
    K.maxD = 240
    if full() then
      local ring = {} for i = 0, 15 do ring[i + 1] = { cx + cos(i * pi / 8) * 2.6, cz + sin(i * pi / 8) * 2.6 } end
      K.prism(ring, cy - .5, cy + .22, DARK, nil, nil, { 30, 26, 34 }, nil, true)
      for k, q in ipairs({ { 690, 430 }, { 800, 440 }, { 850, 560 }, { 640, 560 }, { 720, 590 }, { 600, 470 }, { 900, 470 }, { 780, 570 }, { 860, 430 } }) do
        local x, y, z = onFloor(q[1], q[2])
        if N.fence(x, z) > 1.5 then
          local F = frame(x, y, z, k * 1.7)
          F.near(190)
          if k % 4 == 1 then                                   -- Badelatschen
            for e = 0, 1 do F.box(e * 1.6 - 1.2, 0, e * .8, e * 1.6, .4, e * .8 + 2.6, GAY[k % 6 + 1]) F.limb(e * 1.6 - 1.1, .4, e * .8 + 1.7, .12, e * 1.6 - .1, .4, e * .8 + 1.7, .5, 5, WHITE) end
          elseif k % 4 == 2 then                               -- Schatztruhe (wem gehoert die?)
            F.box(-1.8, -.3, -1.1, 1.8, 1.5, 1.1, WOOD, T.WOOD, 3) F.box(-1.8, 1.5, -1.1, 1.8, 1.9, -.7, { 150, 100, 60 }) F.ell(0, 1.4, 0, 1.5, .7, .9, 9, 3, { 255, 214, 80 }, true)
          elseif k % 4 == 3 then                               -- Taucherbrille mit Schnorchel
            F.box(-1.5, 0, -.5, -.15, 1, .3, BLUE, nil, nil, { 180, 230, 250 }) F.box(.15, 0, -.5, 1.5, 1, .3, BLUE, nil, nil, { 180, 230, 250 }) F.limb(1.8, .2, -2, .2, 1.8, .4, 2, .2, 6, YEL)
          else                                                 -- Gummiente, ratlos
            F.ell(0, .9, 0, 1.3, 1, 1.5, 10, 6, YEL) F.ell(0, 2.3, .7, .9, .85, .9, 10, 6, YEL) F.ell(0, 2.1, 1.6, .5, .2, .5, 7, 4, { 255, 140, 50 }) for e = -1, 1, 2 do F.ell(e * .42, 2.6, 1.4, .14, .17, .1, 5, 3, DARK) end
          end
        end
      end
    end
  end

  --- Hochsitz des Bademeisters
  local function chair(px, py)
    local F = lot(px, py, 3.2, nil, 26)
    if not F then return end
    F.near(230)
    local n = full() and 6 or 3
    for _, q in ipairs({ { -1.6, -1.6 }, { 1.6, -1.6 }, { -1.6, 1.6 }, { 1.6, 1.6 } }) do F.limb(q[1] * 1.25, -.6, q[2] * 1.25, .2, q[1] * .8, 7.4, q[2] * .8, .18, n, WHITE) end
    F.box(-1.7, 7, -1.7, 1.7, 7.5, 1.7, RED)
    F.box(-1.7, 7.5, -1.9, 1.7, 10.6, -1.5, RED)
    if full() then F.box(-4.1, 4.9, 1.75, 4.1, 6.5, 2.0, RED) F.text("BADEMEISTER", 0, 6.0, 2.04, .115, WHITE) end
    if full() then for k = 0, 6 do F.box(-1, .6 + k * .95, 1.6 - k * .06, 1, .8 + k * .95, 1.85 - k * .06, WHITE) end F.limb(1.6, 7.5, -1.6, .1, 1.6, 13, -1.6, .1, 5, WHITE) end
    return F.x, F.y + 7.5, F.z, F.yaw
  end

  ---------------------------------------------------------------------------
  -- Der Zehner
  ---------------------------------------------------------------------------
  local function tower(segs)
    local x, z = P(585, 838)
    local y = N.lie(x, z)
    N.take(x, z, 8)
    K.maxD = 0
    local n = full() and 14 or 7
    for k = 0, full() and 5 or 2 do                            -- der groesste Kratzbaum der Welt
      local h0, h1 = y - 2 + k * (full() and 6.8 or 13.6), y - 2 + (k + 1) * (full() and 6.8 or 13.6)
      local t = {} for i = 0, n - 1 do t[i + 1] = { x + cos(i / n * 2 * pi) * 5.4, z + sin(i / n * 2 * pi) * 5.4 } end
      K.prism(t, h0, h1, K.WHITE, T.SISAL, 6, nil, nil, true)
      if full() and k > 0 then local u = {} for i = 0, n - 1 do u[i + 1] = { x + cos(i / n * 2 * pi) * 5.9, z + sin(i / n * 2 * pi) * 5.9 } end K.prism(u, h0 - .5, h0 + .5, k % 2 == 0 and RED or BLUE, nil, nil, nil, nil, true) end
    end
    local H = y + 39.5
    ell({ x, H + 2.6, z }, 6.6, 5.4, 6.6, full() and 18 or 8, full() and 9 or 4, { 255, 176, 84 })                 -- oben thront ein Katzenkopf
    local F = frame(x, H, z, -2.4)
    F.near(0) K.maxD = 0
    for e = -1, 1, 2 do
      F.tri({ e * 5.6, 5, 0 }, { e * 1.4, 7.4, 0 }, { e * 5, 12, 0 }, { 236, 140, 60 }, { 0, 0, 1 })
      F.ell(e * 2.4, 4, 5.4, 1, 1.3, .6, full() and 9 or 5, full() and 6 or 3, DARK)
      if full() then F.ell(e * 2.1, 4.5, 5.9, .32, .4, .25, 6, 4, WHITE) for k = -1, 1 do F.limb(e * 3, 2.2 + k * .4, 5.6, .09, e * 8.4, 2.2 + k * 1.2, 5.4, .05, 4, WHITE) end end
    end
    F.ell(0, 2.8, 6.3, .7, .5, .4, full() and 8 or 5, full() and 5 or 3, PINK)
    -- Traeger von der Mitte unter die Bahn, Stelzen aussen
    local foot, lip = S15.foot, S15.lip
    for i = foot + 16, lip, full() and 6 or 14 do
      local s = segs[i]
      local sx, sz = s.wx - OX, s.wz - OZ
      local d = sqrt((sx - x) ^ 2 + (sz - z) ^ 2)
      if d < 36 and s.wy > 3 then
        K.maxD = full() and 260 or 150
        limb({ x + (sx - x) / d * 5, s.wy - 3, z + (sz - z) / d * 5 }, .5, { sx, s.wy - .7, sz }, .5, full() and 6 or 3, BLUE)
      end
    end
    for i = foot + 14, lip - 1, full() and 1 or 3 do           -- Unterseite der Bretterbahn
      local s, q = segs[i], segs[min(lip, i + (full() and 1 or 3))]
      local function p(e, o, h) return { e.wx - OX + e.rx * o, (e.kickBase or e.wy) + h, e.wz - OZ + e.rz * o } end
      K.maxD = full() and 260 or 150
      K.quad(p(s, -s.hw - 1, -.5), p(s, s.hw + 1, -.5), p(q, q.hw + 1, -.5), p(q, -q.hw - 1, -.5), { 150, 108, 68 }, nil, 1, 1, { 0, -1, 0 })
      if full() then for e = -1, 1, 2 do K.quad(p(q, e * (q.hw + 1), .25), p(s, e * (s.hw + 1), .25), p(s, e * (s.hw + 1), -.5), p(q, e * (q.hw + 1), -.5), i // 2 % 2 == 0 and WHITE or BLUE, nil, 1, 1, { e * s.rx, 0, e * s.rz }) end end
    end
    -- Absprung: das Brett ragt ueber die Kante
    local s = segs[lip]
    local function p(a, o, h) return { s.wx - OX + s.rx * o + s.tx * a, s.wy + h, s.wz - OZ + s.rz * o + s.tz * a } end
    K.maxD = 0
    K.quad(p(4, -s.hw * .7, .5), p(4, s.hw * .7, .5), p(-.4, s.hw * .7, .32), p(-.4, -s.hw * .7, .32), { 250, 250, 250 }, nil, 1, 1, { 0, 1, 0 })
    K.quad(p(4, -s.hw * .7, .5), p(4, s.hw * .7, .5), p(4, s.hw * .7, -.3), p(4, -s.hw * .7, -.3), RED, nil, 1, 1, { s.tx, 0, s.tz })
    gate(S15.at(486, 692, foot - 4, foot + 40), "ZUM ZEHNER", 11, BLUE, RED, WHITE, .26)
    gate(lip - 12, "10 M", 12, RED, YEL, WHITE, .4)
    -- Wolken rund um die Spitze
    if full() then
      for k = 0, 15 do
        local a = k * 2.4
        local r, h = 36 + (k * 13 % 30), 25 + (k * 7 % 15)
        local u, v = x + cos(a) * r, z + sin(a) * r
        local clear = true
        for i = foot, S15.land do local q = segs[i] if not q.gap and (q.wx - OX - u) ^ 2 + (q.wz - OZ - v) ^ 2 < 17 ^ 2 and abs(q.wy + 4 - h) < 11 then clear = false end end
        if clear then N.plant("wolke" .. 1 + k % 2, u, v, 15 + k % 4 * 4, 0, h, a) end
      end
    end
  end

  ---------------------------------------------------------------------------
  -- Sprungbecken: Jury, Startbloecke, Treppen
  ---------------------------------------------------------------------------
  local function diving()
    local F = lot(1010, 968, 8, nil, 40)
    if F then
      F.near(240)
      F.box(-7, -1, -1.2, 7, 2.6, 1.2, BLUE, nil, nil, WHITE) F.text("JURY", 0, 2.2, 1.26, .34, WHITE)
      F.box(-7, -1, -4, 7, 1.2, -2.4, WOOD)
      if full() then for e = -1, 1, 2 do F.limb(e * 6.8, 0, -3, .18, e * 6.8, 8, -3, .16, 6, STEEL) end awning(F, -7.4, 7.4, 9, -4.6, 7.6, 1.6, 10, YEL, WHITE) end
      S15.jury = { x = F.x, y = F.y + 1.2, z = F.z, yaw = F.yaw }
    end
    local p = N.pool("sprung")
    for k = 0, full() and 5 or 2 do                            -- Startbloecke an der Stirnseite
      local z = p.z - p.rz * .62 + k * p.rz * 1.24 / (full() and 5 or 2)
      local x = p.x + p.rx + 1.8
      if N.fence(x, z) > 1.4 then K.maxD = 170 K.box(x - 1, -.4, z - .9, x + 1, 1.5, z + .9, WHITE, nil, nil, true) K.box(x - 1.3, 1.5, z - 1, x + 1, 1.8, z + 1, GAY[k + 1], nil, nil, true) end
    end
    if full() then
      for _, name in ipairs({ "baby", "welle", "sprung" }) do     -- Leitern
        local q = N.pool(name)
        for k = 0, 3 do
          local a = .6 + k * 1.6
          local x, z = N.rimAt(q, a, 1, -.3)
          if N.fence(x, z) > 2 then
            local ox, oz = N.rimAt(q, a, 1, 1.6)
            local L = frame(x, 0, z, atan(ox - x, oz - z))
            L.near(130)
            for e = -1, 1, 2 do L.limb(e * .8, -2, 0, .12, e * .8, 2.2, 0, .12, 5, STEEL) L.limb(e * .8, 2.2, 0, .12, e * .8, 1.9, 1.5, .12, 5, STEEL) L.limb(e * .8, 1.9, 1.5, .12, e * .8, 0, 1.6, .12, 5, STEEL) end
          end
        end
      end
    end
  end

  ---------------------------------------------------------------------------
  -- Zaun um das Gelaende, Wege, Laternen
  ---------------------------------------------------------------------------
  local PATHS = { { { 640, 1085 }, { 720, 1000 }, { 740, 960 }, { 700, 900 } }, { { 1120, 232 }, { 1090, 330 }, { 1080, 400 }, { 1110, 470 }, { 1200, 560 } }, { { 1090, 330 }, { 1000, 320 }, { 985, 400 } }, { { 420, 1000 }, { 420, 900 }, { 400, 800 }, { 410, 700 }, { 380, 600 }, { 370, 500 }, { 420, 420 } },
    { { 400, 800 }, { 350, 790 } }, { { 410, 700 }, { 450, 650 } }, { { 1290, 800 }, { 1300, 900 }, { 1290, 990 } }, { { 720, 1000 }, { 850, 960 }, { 1000, 955 }, { 1130, 950 } }, { { 720, 700 }, { 820, 680 }, { 980, 690 }, { 1030, 740 } } }
  local function paths()
    K.maxD = full() and 260 or 120
    for _, line in ipairs(PATHS) do
      local pts = {}
      for i = 1, #line - 1 do
        local a, b = { P(line[i][1], line[i][2]) }, { P(line[i + 1][1], line[i + 1][2]) }
        local n = max(1, floor(sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) / (full() and 3 or 9)))
        for k = 0, n - (i < #line - 1 and 1 or 0) do local t = k / n pts[#pts + 1] = { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t } end
      end
      local function at(i, e)
        local p, q = pts[max(1, i - 2)], pts[min(#pts, i + 2)]
        local dx, dz = q[1] - p[1], q[2] - p[2]
        local l = sqrt(dx * dx + dz * dz) + 1e-6
        local x, z = pts[i][1] - dz / l * e * 1.9, pts[i][2] + dx / l * e * 1.9
        return { x, N.lie(x, z) + (full() and .16 or .4), z }
      end
      for i = 1, #pts - 1 do
        local ok = true
        for j = i, i + 1 do if N.fence(pts[j][1], pts[j][2]) < 2.2 or N.poolAt(pts[j][1], pts[j][2], -6) or N.nearRoad(pts[j][1], pts[j][2], true) < 1 and false then ok = false end end
        for _, t in ipairs(S15.taken) do if not t.path and (pts[i][1] - t[1]) ^ 2 + (pts[i][2] - t[2]) ^ 2 < (t[3] + 1.4) ^ 2 then ok = false end end
        pts[i].ok = ok
      end
      local run = 0                                           -- zu kurze Stuecke sehen nach vergessenen Platten aus
      for i = 1, #pts do
        if pts[i].ok then run = run + 1 else if run < (full() and 9 or 3) then for j = i - run, i - 1 do pts[j].ok = false end end run = 0 end
      end
      for i = 1, #pts - 1 do
        if pts[i].ok then K.quad(at(i + 1, 1), at(i + 1, -1), at(i, -1), at(i, 1), K.WHITE, T.PAVE, .8, .6, { 0, 1, 0 }) end
      end
      for i = 1, #pts - 1 do                                  -- wo ein Weg mitten im Gras aufhoert, liegt ein runder Platz mit Laterne
        local first, last = pts[i].ok and not (pts[i - 1] and pts[i - 1].ok), pts[i].ok and not (pts[i + 1].ok)
        for e = 1, 2 do
          local p = e == 1 and first and pts[i] or e == 2 and last and pts[i + 1]
          if p and N.fence(p[1], p[2]) > 4.5 and not N.poolAt(p[1], p[2], -5) then
            local m, r = full() and 10 or 6, 3.6
            local function rim(q) local a = q / m * 2 * pi local x, z = p[1] + cos(a) * r, p[2] + sin(a) * r return { x, N.lie(x, z) + (full() and .2 or .42), z } end
            local c = { p[1], N.lie(p[1], p[2]) + (full() and .2 or .42), p[2] }
            for q = 0, m - 1, 2 do K.quad(c, rim(q), rim(q + 1), rim(q + 2), K.WHITE, T.PAVE, .8, .8, { 0, 1, 0 }) end
            if full() and N.free(p[1], p[2], .5) then lamp(p[1], p[2], 6.5) end
            N.take(p[1], p[2], r)
            S15.taken[#S15.taken].path = true
          end
        end
      end
      for i = 1, #pts, 2 do if pts[i].ok then N.take(pts[i][1], pts[i][2], 1.9) S15.taken[#S15.taken].path = true end end
    end
  end

  local function grounds()
    local n = full() and 96 or 28
    local function q(k) local a = k / n * 2 * pi local c, s = cos(a), sin(a) local r = (abs(c) ^ 6 + abs(s) ^ 6) ^ (-1 / 6) return c * r * 280, s * r * 192 end
    K.maxD = full() and 300 or 0
    for k = 0, n - 1 do
      local x0, z0 = q(k) local x1, z1 = q(k + 1)
      local y0, y1 = N.lie(x0, z0), N.lie(x1, z1)
      local function bar(a, b, c) K.quad({ x0, y0 + b, z0 }, { x1, y1 + b, z1 }, { x1, y1 + a, z1 }, { x0, y0 + a, z0 }, c) end
      if full() then bar(3.7, 4.2, BLUE) bar(2, 2.4, WHITE) bar(.6, 1, WHITE) K.box(x0 - .35, y0 - 1, z0 - .35, x0 + .35, y0 + 5, z0 + .35, WHITE, nil, nil, true) else bar(.4, 3.8, k % 2 == 0 and BLUE or WHITE) end
    end
    local k = 0
    for i = 6, G.NUM_SEGS, full() and 22 or 44 do
      local s = G.segs[i]
      if not s.air and not s.gap then
        k = k + 1
        for _, side in ipairs({ k % 2 == 0 and 1 or -1, k % 2 == 0 and -1 or 1 }) do
          local e = side < 0 and s.eL or s.eR
          if e then
            local x, z = s.wx - OX + s.rx * side * (e + 1.5), s.wz - OZ + s.rz * side * (e + 1.5)
            if N.free(x, z, .8) then N.take(x, z, .8) lamp(x, z, 7.5) break end
          end
        end
      end
    end
  end

  function B.build(segs)
    local c0 = K.count
    local function mark(n, fn) fn(segs) K.maxD, K.solid = 0, false B.cnt[#B.cnt + 1] = n .. "=" .. K.count - c0 c0 = K.count end
    mark("zehner", tower) mark("eingang", entrance) mark("baby", baby) mark("rutschen", slides) mark("kanal", canal) mark("kiosk", kiosk) mark("volley", volley) mark("spiel", playground) mark("sprung", diving) mark("welle", waves)
    S15.chairs = { { chair(1215, 815) }, { chair(890, 300) } }
    mark("sitz", function() end) mark("wege", paths) mark("wiese", meadow) mark("zaun", grounds)
  end
  return B
end
