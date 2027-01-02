-- Lola-Kart 3D · Strecke 16 (Miaukyo): alles, was zur Strasse gehoert
--
-- Seitenraender, Stadtautobahn mit zwei Etagen, Parkhaus "Park & Kratz", Flussbruecke, Katzentore, Teehaus, Miau Mart, die zwei
-- Daecher der Abkuerzung und die Kurventafeln. Was zwischen S16.fall[1] und [2] zur oberen Autobahn gehoert, liegt in der Gruppe
-- "interior": Ab der Rennmitte ist es weg (S16.pushMeshes), dann liegt es als Modell daneben (track16_leben.lua).
return function(G, S16, K, W, B, N)
  local A = {}
  local sin, cos, pi, abs, floor, min, max, atan, sqrt = math.sin, math.cos, math.pi, math.abs, math.floor, math.min, math.max, math.atan, math.sqrt
  local T, Z, P, OX, OZ, full, frame = K.T, S16.Z, S16.P, K.OX, K.OZ, S16.full, B.frame
  local WHITE, STEEL, DARK, RED, ORANGE, CONC = { 244, 244, 250 }, { 178, 188, 206 }, { 48, 46, 64 }, { 226, 66, 70 }, { 240, 116, 48 }, { 182, 184, 200 }
  local PINK, CYAN, LIME, GOLD, VIOLET = { 255, 92, 176 }, { 64, 224, 255 }, { 150, 255, 110 }, { 255, 208, 84 }, { 176, 110, 255 }
  A.C = { WHITE = WHITE, STEEL = STEEL, DARK = DARK, RED = RED, ORANGE = ORANGE, CONC = CONC, PINK = PINK, CYAN = CYAN, LIME = LIME, GOLD = GOLD, VIOLET = VIOLET }

  --- Punkt neben der Bahn: o = Abstand von der Mitte nach rechts, h = Hoehe ueber der Fahrbahn
  local function q3(s, o, h) return { s.wx - OX + s.rx * o, s.wy + h, s.wz - OZ + s.rz * o } end
  A.q3 = q3
  --- Bauplatz auf der Bahn, Schauseite zu den Ankommenden
  local function onSeg(s, far) local F = frame(s.wx - OX, s.wy, s.wz - OZ, atan(s.tx, s.tz) + pi) F.near(far or 260) return F end
  A.onSeg = onSeg

  ---------------------------------------------------------------------------
  -- Seitenraender. Lage und Luecken kommen aus track14_wege.lua (eL/eR, noRailL/R), dieselben Zahlen wie fuer die Kollision
  ---------------------------------------------------------------------------
  -- { Hoehe, { { von, bis, Farbe, Neon? }, ... }, Pfosten alle n, Pfostenfarbe }
  local STYLE = {
    stadt = { 1.5, { { 1.2, 1.5, WHITE }, { .55, .75, STEEL } }, 2, { 120, 126, 150 } },
    park = { 1.6, { { .2, 1.35, { 214, 212, 226 } }, { 1.35, 1.6, "storey", true } }, 4, { 150, 148, 168 } },
    auto = { 1.9, { { .2, 1.5, { 206, 210, 224 } }, { 1.5, 1.68, GOLD, true } }, 6, { 150, 156, 176 } },
    tore = { 1.6, { { 1.25, 1.55, ORANGE }, { .5, .75, ORANGE } }, 2, { 60, 52, 62 } },
    pass = { 1.55, { { .75, 1.45, "warn" } }, 2, STEEL },
    wald = { 1.5, { { 1.15, 1.4, { 176, 128, 84 } }, { .5, .72, { 150, 106, 70 } } }, 2, { 112, 78, 54 } },
    fluss = { 1.9, { { 1.6, 1.85, { 92, 200, 236 } }, { .9, 1.02, WHITE }, { .4, .52, WHITE } }, 2, { 70, 150, 200 } },
    unten = { 1.9, { { .2, 1.5, { 196, 196, 212 } }, { 1.5, 1.68, CYAN, true } }, 6, { 140, 146, 166 } },
  }
  local KIND = { [Z.KREUZ] = "stadt", [Z.GASSE] = "stadt", [Z.PARK] = "park", [Z.AUTO] = "auto", [Z.TORE] = "tore", [Z.PASS] = "pass", [Z.NADEL] = "pass", [Z.WALD] = "wald", [Z.UNTER] = "stadt", [Z.FLUSS] = "fluss", [Z.LADEN] = "stadt", [Z.RINNE] = "pass", [Z.DACH] = "auto", [Z.UNTEN] = "unten" }
  local function storey(y) return S16.STOREY[G.clamp(floor(y / 8.5) + 1, 1, 3)] end
  A.storey = storey

  local function rails(list, from, to, ring)
    local step = full() and 1 or 5
    local function open(s, sd)
      if not s or s.gap or s.zone == Z.TUNNEL or s.shop then return true end
      if sd < 0 then return s.noRailL or not s.eL end
      return s.noRailR or not s.eR
    end
    for sd = -1, 1, 2 do
      local i, was = from, false
      local function post(s, o, st, thick)
        local x = q3(s, o, 0)
        local w = thick and .30 or .16
        if full() then K.box(x[1] - w, x[2] - 1, x[3] - w, x[1] + w, x[2] + st[1] + (thick and .3 or .08), x[3] + w, thick and { 255, 176, 84 } or st[4], nil, nil, true)
        elseif thick then K.quad(q3(s, o - .3, 1.6), q3(s, o + .3, 1.6), q3(s, o + .3, -.5), q3(s, o - .3, -.5), st[4]) end
      end
      while i < to do
        local s = list[i]
        if open(s, sd) then i, was = i + 1, false
        else
          local n = 1
          while n < step and i + n < to and not open(list[i + n], sd) and list[i + n].zone == s.zone do n = n + 1 end
          local q = list[ring and i + n > G.NUM_SEGS and 1 or i + n]
          local st = STYLE[KIND[s.zone] or "stadt"]
          local a = sd * (sd < 0 and s.eL or s.eR)
          local b = sd * ((sd < 0 and q.eL or q.eR) or abs(a))
          local inn = { -sd * s.rx, .1, -sd * s.rz }
          K.maxD = full() and 200 or 110
          for _, r in ipairs(st[2]) do
            local c = r[3]
            if c == "storey" then c = storey(s.wy) elseif c == "warn" then c = (i // (full() and 2 or 5)) % 2 == 0 and WHITE or abs(s.dYaw) > .06 and RED or STEEL end
            K.quad(q3(q, b, r[2]), q3(s, a, r[2]), q3(s, a, r[1]), q3(q, b, r[1]), c, r[4] and T.NEON or nil, 1, 1, inn)
          end
          if not was then post(s, a, st, true) elseif i % st[3] == 0 then post(s, a, st) end
          if open(list[i + n], sd) then post(q, b, st, true) end
          i, was = i + n, true
        end
      end
    end
    K.maxD = 0
  end

  ---------------------------------------------------------------------------
  -- Fahrbahnplatten in der Luft: Unterseite und Seiten
  ---------------------------------------------------------------------------
  local function slab(list, a, b, thick, col, o)
    o = o or {}
    local step = o.step or full() and 2 or 5
    for i = a, b - 1, step do
      local s, q = list[i], list[min(b, i + step)]
      local w = o.w or 1.5
      K.maxD = o.far or 260
      if (o.low or 2) < max(s.wy, q.wy) - (o.ground or 0) then
        K.quad(q3(s, -s.hw - w, -thick), q3(s, s.hw + w, -thick), q3(q, q.hw + w, -thick), q3(q, -q.hw - w, -thick), col, full() and T.PAVE or nil, 2, 1, { 0, -1, 0 })
        if o.glow and full() then                               -- Leuchtband unter der Decke
          local c = o.glow(s)
          for sd = -1, 1, 2 do K.quad(q3(s, sd * (s.hw - .6), -thick - .03), q3(s, sd * (s.hw - 1.1), -thick - .03), q3(q, sd * (q.hw - 1.1), -thick - .03), q3(q, sd * (q.hw - .6), -thick - .03), c, T.NEON, 1, 1, { 0, -1, 0 }) end
        end
      end
      for sd = -1, 1, 2 do
        if not (sd < 0 and s.noRailL or sd > 0 and s.noRailR) or o.all then
          K.solid = true
          K.quad(q3(s, sd * (s.hw + w), o.top or 1.5), q3(q, sd * (q.hw + w), o.top or 1.5), q3(q, sd * (q.hw + w), -thick), q3(s, sd * (s.hw + w), -thick), o.side or col, nil, 1, 1, { sd * s.rx, 0, sd * s.rz })
          if full() then K.quad(q3(s, sd * (s.hw + w), o.top or 1.5), q3(q, sd * (q.hw + w), o.top or 1.5), q3(q, sd * (q.hw + .6), .31), q3(s, sd * (s.hw + .6), .31), col, nil, 1, 1, { 0, 1, 0 }) end
          K.solid = false
        end
      end
    end
    K.maxD = 0
  end

  --- Ist an der Stelle (x, z) bis zur Hoehe y keine Fahrbahn im Weg?
  local function clearAt(x, z, y, r)
    for i = 1, G.NUM_SEGS do local s = G.segs[i] if s.wy < y - 2 and (s.wx - OX - x) ^ 2 + (s.wz - OZ - z) ^ 2 < (s.hw + r + 1.6) ^ 2 then return false end end
    for _, rt in ipairs(G.ROUTES.list) do for i = rt.from, rt.to do local s = rt.segs[i] if s.wy < y - 2 and (s.wx - OX - x) ^ 2 + (s.wz - OZ - z) ^ 2 < (s.hw + r + 1.6) ^ 2 then return false end end end
    return true
  end
  A.clearAt = clearAt

  local function pier(s, thick, o)
    local x = q3(s, 0, 0)
    local y0, y1 = N.lie(x[1], x[3]) - 1, s.wy - thick
    if y1 - y0 < 2.5 or not clearAt(x[1], x[3], s.wy, 1.6) then return end
    local F = frame(x[1], 0, x[3], atan(s.tx, s.tz))
    F.near(300)
    N.take(x[1], x[3], 2.5)
    F.box(-1.5, y0, -1.2, 1.5, y1 - 1.6, 1.2, CONC)
    F.box(-s.hw * .8, y1 - 1.6, -1.3, s.hw * .8, y1, 1.3, { 166, 168, 186 })
    if full() and o then F.face(-1.2, 2.2, 1.2, 2.5, 1.24, o, T.NEON) F.quad({ -1.2, 2.5, -1.24 }, { 1.2, 2.5, -1.24 }, { 1.2, 2.2, -1.24 }, { -1.2, 2.2, -1.24 }, o, T.NEON, 1, 1, { 0, 0, -1 }) end
  end

  --- Schilderbruecke ueber der Autobahn. list = { { Text, Farbe } ... } von links nach rechts
  local function gantry(s, h, list, back)
    local F = onSeg(s, 280)
    local l, r = s.hw + 1.9, s.hw + 1.9
    F.box(l - .3, -1, -.3, l + .3, h + 3.2, .3, STEEL) F.box(-r - .3, -1, -.3, -r + .3, h + 3.2, .3, STEEL)
    F.box(-r, h + 2.6, -.2, l, h + 3, .2, STEEL)
    local n = #list
    for k, t in ipairs(list) do
      local w = (l + r - 1) / n
      local x = l - .5 - w * (k - .5)
      F.box(x - w / 2 + .2, h - .6, .2, x + w / 2 - .2, h + 2.5, .4, t[2])
      F.text(t[1], x, h + 1.7, .45, min(.30, (w - 1.2) / (#t[1] * 6)), back or WHITE)
    end
  end
  A.gantry = gantry

  ---------------------------------------------------------------------------
  -- Stadtautobahn
  ---------------------------------------------------------------------------
  local function highway(segs)
    local a, b = S16.parkOut - 2, S16.tunA
    local f0, f1 = S16.fall[1], S16.fall[2]
    local o = { side = { 158, 162, 184 }, far = 320 }
    local one = full() and 1 or nil
    slab(segs, a, f0, 1.1, CONC, o)
    if r3d.interior then r3d.interior(true) end
    slab(segs, f0, f1, 1.1, CONC, { side = { 158, 162, 184 }, far = 320, step = one })
    if r3d.interior then r3d.interior(false) end
    slab(segs, f1, b, 1.1, CONC, o)
    for i = a + 6, b - 4, full() and 8 or 16 do if i < f0 + 1 or i > f1 - 1 then pier(segs[i], 1.1, PINK) end end
    local rt = S16.unten
    local lo, hi
    for i = rt.from, rt.to do if rt.segs[i].free > -1.5 then lo = lo or i hi = i end end
    S16.deck = { lo, hi }
    slab(rt.segs, lo, hi, .9, { 170, 172, 192 }, { side = { 140, 144, 168 }, far = 300 })
    for i = lo + 3, hi - 3, full() and 6 or 12 do pier(rt.segs[i], .9, CYAN) end
    K.solid = true                                             -- offene Bruchkanten: gestreifte Stirnseiten
    for _, e in ipairs({ { f0, 1 }, { f1, -1 } }) do
      local s = segs[e[1]]
      for k = 0, 7 do local u, v = -s.hw - 1.5 + (2 * s.hw + 3) * k / 8, -s.hw - 1.5 + (2 * s.hw + 3) * (k + 1) / 8 K.maxD = 240 K.quad(q3(s, u, .28), q3(s, v, .28), q3(s, v, -1.1), q3(s, u, -1.1), k % 2 == 0 and GOLD or DARK, nil, 1, 1, { s.tx * e[2], 0, s.tz * e[2] }) end
    end
    K.solid = false
    if not full() then return end
    gantry(segs[a + 16], 8.2, { { "BERGE", { 34, 120, 84 } }, { "MIAU", { 34, 120, 84 } }, { "FISCH", { 40, 92, 170 } } })
    gantry(segs[f1 + 12], 8.2, { { "TEEHAUS", { 34, 120, 84 } }, { "PASS 1 KM", { 34, 120, 84 } } })
    for i = a + 12, b - 6, 9 do                                -- Peitschenlampen
      if i < f0 or i > f1 then
        local s, sd = segs[i], i % 2 == 0 and 1 or -1
        if not (sd < 0 and s.noRailL) and not (sd > 0 and s.noRailR) then
          local x, y = q3(s, sd * (s.hw + 1.5), 1.4), q3(s, sd * (s.hw - 1.4), 9.2)
          local top = q3(s, sd * (s.hw + 1.5), 8.6)
          K.maxD = 230
          B.limb(x, .2, top, .14, 4, STEEL) B.limb(top, .14, y, .12, 4, STEEL)
          G.NIGHT.lamp(y[1] + OX, y[2] - .2, y[3] + OZ, "white", 1.1, 12)
        end
      end
    end
  end

  ---------------------------------------------------------------------------
  -- Parkhaus: zwei Runden um einen Kratzbaum
  ---------------------------------------------------------------------------
  local SISAL, PLUSH = { 226, 190, 132 }, { { 255, 132, 176 }, { 116, 206, 255 }, { 168, 232, 120 }, { 255, 206, 96 } }
  local function garage(segs)
    local a, b = S16.parkIn, S16.parkOut
    local cx, cz = P(S16.PARK.x, S16.PARK.y)
    local R = S16.PARK.r * S16.SCALE
    slab(segs, a, b, .6, { 198, 196, 212 }, { side = { 176, 174, 196 }, low = 2.5, far = 280, glow = function(s) return storey(s.wy - 4) end })
    -- Saeulen innen und aussen, jede mit Leuchtringen in der Farbe ihrer Etage
    local n = full() and 12 or 6
    for k = 0, n - 1 do
      local t = (k + .5) / n * 2 * pi
      for _, r in ipairs({ R + 8.9, R - 8.9 }) do
        local x, z = cx + sin(t) * r, cz + cos(t) * r
        local top, best = 8, 1e9
        for i = a, b do local s = segs[i] local d = (s.wx - OX - x) ^ 2 + (s.wz - OZ - z) ^ 2 if d < best + 25 and s.wy > top - 3 then best, top = min(best, d), max(top, s.wy) end end
        if clearAt(x, z, 60, .2) then
          K.maxD = 280
          K.box(x - .7, -1, z - .7, x + .7, top + 1.2, z + .7, { 186, 184, 202 }, nil, nil, true)
          if full() then for h = 3.4, top, 8.5 do K.maxD = 200 K.box(x - .78, h, z - .78, x + .78, h + .35, z + .78, storey(h), T.NEON, 9, true) end end
        end
      end
    end
    -- der Kratzbaum in der Mitte
    local F = frame(cx, 0, cz, 0)
    F.near(330)
    F.limb(0, -1, 0, 4.2, 0, 31, 0, 4.2, full() and 12 or 6, function(i) return i % 2 == 0 and SISAL or { 208, 170, 112 } end)
    N.take(cx, cz, 20)
    for k, h in ipairs({ 4, 12.4, 21, 31 }) do
      local r, c = ({ 12, 10.5, 11.5, 8 })[k], PLUSH[k]
      local m, pts = full() and 16 or 8, {}
      for i = 1, m do local t = i / m * 2 * pi pts[i] = { cx + cos(t) * r, cz + sin(t) * r } end
      K.prism(pts, h, h + 1, { c[1] * .8 // 1, c[2] * .8 // 1, c[3] * .8 // 1 }, nil, nil, c, nil, true)
      A.boards = A.boards or {}
      A.boards[k] = { cx, h + 1, cz, r }
      if full() then
        F.limb(r * .7, h, r * .4, .06, r * .7, h - 3, r * .4, .06, 3, WHITE) F.ell(r * .7, h - 3.6, r * .4, .8, .8, .8, 8, 5, PLUSH[k % 4 + 1])
        for q = 0, 2 do                                        -- geparkt wird im Karton
          local t = q * 2.1 + k
          local C = frame(cx + cos(t) * r * .68, h + 1, cz + sin(t) * r * .68, pi / 2 - t)
          C.near(200)
          local c1, c2 = { 206, 160, 104 }, { 176, 130, 80 }
          C.box(-1.5, 0, -1.3, 1.5, 1.7, 1.3, c1, nil, nil, c2)
          for sd = -1, 1, 2 do C.quad({ sd * 1.5, 1.7, 1.3 }, { sd * 1.5, 1.7, -1.3 }, { sd * 2.4, 1.3, -1.3 }, { sd * 2.4, 1.3, 1.3 }, c1, nil, 1, 1, { 0, 1, 0 }) end
          C.text("P", 0, 1.35, 1.34, .18, { 60, 110, 220 })
        end
      end
    end
    -- grosses P auf dem Dach, nach Westen und Osten lesbar
    for q = -1, 1, 2 do
      local S = frame(cx, 32, cz, q * pi / 2 + .5) S.near(420)
      S.box(-4.5, 1, -.5, 4.5, 11.5, .4, { 44, 62, 150 }) S.tube(-4.5, 1, 4.5, 11.5, .5, .5, CYAN) S.text("P", 0, 10.2, .55, 1.5, WHITE, nil, 420) S.ears(4.5, 11.5, 0, 3, { 44, 62, 150 }, PINK)
    end
    -- Einfahrt
    local s = segs[a - 7]
    local E = onSeg(s, 300)
    local w = s.hw + 2
    E.box(w - .7, -1, -.7, w + .7, 12.5, .7, { 255, 206, 60 }) E.box(-w - .7, -1, -.7, -w + .7, 12.5, .7, { 255, 206, 60 })
    E.box(-w - .7, 8.2, -.6, w + .7, 12.6, .5, { 44, 40, 72 }) E.tube(-w - .5, 8.4, w + .5, 12.4, .56, .26, PINK)
    E.text("PARK & KRATZ", 0, 11.3, .6, .20, GOLD) E.text("2 M 50 SIND GENUG", 0, 9.75, .6, .105, WHITE) E.ears(w, 12.6, 0, 3, { 44, 40, 72 }, PINK)
  end

  ---------------------------------------------------------------------------
  -- Flussbruecke, Katzentore, Teehaus
  ---------------------------------------------------------------------------
  local function bridge(segs)
    local c, a, b = N.CANAL, nil, nil
    for i = S16.under, G.NUM_SEGS do local z = segs[i].wz - OZ if z < c.z1 + 5 and not a then a = i end if z > c.z0 - 5 then b = i end end
    S16.bridge = { a, b }
    slab(segs, a, b, 1.4, { 150, 176, 200 }, { side = { 92, 160, 206 }, low = -9, top = .8, all = true })
    local n = full() and 9 or 4
    for sd = -1, 1, 2 do                                       -- zwei Stahlboegen mit Haengern
      local last
      for k = 0, n do
        local u = a + (b - a) * k / n
        local s = segs[floor(u + .5)]
        local p = q3(s, sd * (s.hw + 2.1), -1 + 11 * sin(pi * k / n))
        K.maxD = 300
        if last then B.limb(last, .55, p, .55, full() and 6 or 3, { 80, 190, 236 }) end
        if full() and k > 0 and k < n then B.limb(q3(s, sd * (s.hw + 2.1), .2), .1, p, .1, 3, WHITE) G.NIGHT.bulb(p[1] + OX, p[2] + .6, p[3] + OZ, k, .9) end
        last = p
      end
    end
  end

  local function gates(segs)
    local last = S16.pass - 2
    local k = 0
    for i = S16.tunB + 4, last, full() and 4 or 8 do
      k = k + 1
      local s = segs[i]
      local F = onSeg(s, 300)
      local l, r = (s.eL or s.hw + 1.2) + .8, (s.eR or s.hw + 1.2) + .8
      local n = full() and 6 or 3
      F.limb(l, -2, 0, .62, l - .35, 9.6, 0, .5, n, ORANGE) F.limb(-r, -2, 0, .62, -r + .35, 9.6, 0, .5, n, ORANGE)
      if full() then F.box(l - .8, -1, -.8, l + .8, .9, .8, DARK) F.box(-r - .8, -1, -.8, -r + .8, .9, .8, DARK) F.box(-r - .6, 7.2, -.3, l + .6, 8, .3, ORANGE) end
      F.box(-r - 2, 9.4, -.6, l + 2, 10.4, .6, { 216, 92, 36 }) F.box(-r - 2.3, 10.4, -.75, l + 2.3, 10.9, .75, DARK)
      F.ears(l + 1.6, 10.9, 0, 2.6, ORANGE, { 255, 190, 196 })
      if k % 3 == 1 then F.box(-1, 7.9, .3, 1, 9.5, .5, DARK) F.text("MIAU", 0, 9, .55, .07, GOLD) end
      if full() and k % 2 == 0 then for sd = -1, 1, 2 do local p = F.p(sd < 0 and -r + 1.6 or l - 1.6, 6.6, 0) A.lantern(p[1], p[2], p[3], .55) end end
    end
  end

  --- Papierlaterne, haengt
  function A.lantern(x, y, z, r, col)
    K.maxD = 170
    B.ell({ x, y, z }, r, r * 1.2, r, 7, 4, function(k) return k == 0 and DARK or col or { 255, 96, 74 } end)
    G.NIGHT.lamp(x + OX, y, z + OZ, "red", r * 1.5, 6)
  end

  --- Geschwungenes Walmdach ueber einem Rechteck, Traufe auf Hoehe h
  local function temple(F, w, d, h, rise, col, over)
    local rows = full() and { { 1, 0 }, { .72, .26 }, { .42, .62 }, { .30, 1 } } or { { 1, 0 }, { .30, 1 } }
    for k = 1, #rows - 1 do
      local u, v = rows[k], rows[k + 1]
      local function c(r, sx, sz) local up = r == rows[1] and full() and .7 or 0 return { sx * (w + over) * max(.45, r[1]), h + rise * r[2] + up, sz * (d + over) * r[1] } end
      for q = 0, 3 do
        local a = ({ { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } })[q + 1]
        local b = ({ { 1, 1 }, { 1, -1 }, { -1, -1 }, { -1, 1 } })[q + 1]
        K.solid = false
        F.quad(c(v, a[1], a[2]), c(v, b[1], b[2]), c(u, b[1], b[2]), c(u, a[1], a[2]), col, T.ROOF, 3, 1, { (a[1] + b[1]) / 2, .8, (a[2] + b[2]) / 2 })
      end
    end
    F.box(-(w + over) * .5, h + rise - .2, -(d + over) * .30, (w + over) * .5, h + rise + .7, (d + over) * .30, { 62, 70, 100 })
  end
  A.temple = temple

  local function teahouse(segs)
    local i = S16.at(985, 60, S16.pass)
    local s = segs[i]
    local o = -(s.hw + 13)                                      -- Norden liegt beim Fahren nach Westen rechts
    if s.rz < 0 then o = -o end
    if s.rz * o < 0 then o = -o end
    local x, z = s.wx - OX + s.rx * o, s.wz - OZ + s.rz * o
    local F = frame(x, s.wy, z, pi)
    F.near(330)
    N.take(x, z, 13)
    S16.tea = F
    F.box(-11, -6, -5.5, 11, .5, 8.5, { 156, 150, 158 }, T.ROCK, 6)
    F.box(-9, .5, -4.5, 9, 6.2, 3.5, { 246, 232, 206 })
    for k = -3, 3 do F.box(k * 3 - .22, .5, 3.4, k * 3 + .22, 6.2, 3.75, { 120, 74, 52 }) end
    for k = -3, 2 do F.face(k * 3 + .35, 1.4, k * 3 + 2.65, 5.2, 3.56, k % 2 == 0 and { 255, 224, 150 } or { 255, 206, 128 }, T.NEON) if full() then F.face(k * 3 + 1.42, 1.4, k * 3 + 1.58, 5.2, 3.6, { 120, 74, 52 }) F.face(k * 3 + .35, 3.2, k * 3 + 2.65, 3.34, 3.6, { 120, 74, 52 }) end end
    temple(F, 9, 4.5, 6.2, 5, { 255, 255, 255 }, 3.2)
    F.ears(5.5, 11.6, 0, 2.4, { 62, 70, 100 }, PINK)
    F.box(-4.6, 6.9, 7.3, 4.6, 9, 7.7, { 120, 60, 44 }) F.text("TEEHAUS", 0, 8.5, 7.76, .19, GOLD)
    if full() then
      for k = -2, 2 do local p = F.p(k * 4, 5.6, 6.9) A.lantern(p[1], p[2], p[3], .6, k % 2 == 0 and { 255, 240, 214 } or nil) end
      for _, k in ipairs({ -6.5, 6.5 }) do F.box(k - 2, .5, 5.2, k + 2, 1.3, 7.2, { 186, 52, 60 }) F.box(k - .4, 1.3, 5.9, k + .4, 1.9, 6.6, { 90, 150, 110 }) end
    end
    -- Aussicht: Tafel auf der Talseite
    local V = frame(s.wx - OX - s.rx * (o / abs(o)) * (s.hw + 4), s.wy, s.wz - OZ - s.rz * (o / abs(o)) * (s.hw + 4), 0)
    V.near(200)
    V.box(-.15, -3, -.15, .15, 3, .15, STEEL) V.box(-2.4, 1.8, .15, 2.4, 3.6, .3, { 54, 120, 180 }) V.text("SCHOEN HIER!", 0, 3, .34, .06, WHITE)
  end

  ---------------------------------------------------------------------------
  -- Abkuerzungen: Miau Mart und die zwei Daecher
  ---------------------------------------------------------------------------
  local function shop()
    local rt, rs = S16.laden, S16.laden.segs
    local a, b = rt.leap.to + 2, nil
    for i = a, rt.to do if rs[i].free > 3.2 then b = i end end
    b = b - 1
    S16.shop = { a, b }
    local wall = function(s) return s.hw + 1.2 end
    for i = a, b - 1, full() and 1 or 3 do
      local s, q = rs[i], rs[min(b, i + (full() and 1 or 3))]
      for sd = -1, 1, 2 do
        K.maxD = 190 K.solid = true
        K.quad(q3(q, sd * wall(q), 5.4), q3(s, sd * wall(s), 5.4), q3(s, sd * wall(s), 0), q3(q, sd * wall(q), 0), { 255, 255, 255 }, T.SHELF, .9, 1, { -sd * s.rx, 0, -sd * s.rz })
        K.quad(q3(q, sd * (wall(q) + .4), 7.4), q3(s, sd * (wall(s) + .4), 7.4), q3(s, sd * (wall(s) + .4), -.2), q3(q, sd * (wall(q) + .4), -.2), { 232, 236, 246 }, nil, 1, 1, { sd * s.rx, 0, sd * s.rz })
        K.quad(q3(q, sd * (wall(q) + .42), 6.6), q3(s, sd * (wall(s) + .42), 6.6), q3(s, sd * (wall(s) + .42), 5.6), q3(q, sd * (wall(q) + .42), 5.6), i % 6 < 3 and { 60, 190, 110 } or { 255, 150, 60 }, T.NEON, 1, 1, { sd * s.rx, 0, sd * s.rz })
      end
      K.quad(q3(q, -wall(q) - .4, 7.4), q3(q, wall(q) + .4, 7.4), q3(s, wall(s) + .4, 7.4), q3(s, -wall(s) - .4, 7.4), { 120, 124, 148 }, nil, 1, 1, { 0, 1, 0 })
      K.quad(q3(s, -wall(s), 5.8), q3(s, wall(s), 5.8), q3(q, wall(q), 5.8), q3(q, -wall(q), 5.8), { 246, 248, 252 }, nil, 1, 1, { 0, -1, 0 })
      if i % 2 == 0 then K.quad(q3(s, -1.4, 5.76), q3(s, 1.4, 5.76), q3(q, 1.4, 5.76), q3(q, -1.4, 5.76), { 255, 250, 224 }, T.NEON, 1, 1, { 0, -1, 0 }) end
      K.solid = false
      s.camMaxY = s.wy + 5.3
      for k = i, min(b, i + 2) do rs[k].dry = true end                 -- unterm Dach des Ladens regnet es nicht
      if i % 2 == 0 then N.take(s.wx - OX, s.wz - OZ, 8) end
    end
    rs[b].camMaxY = rs[b].wy + 5.3
    for _, e in ipairs({ { rs[a], 1, "MIAU MART" }, { rs[b], -1, "DING-DONG" } }) do
      local s = e[1]
      local F = frame(s.wx - OX, s.wy, s.wz - OZ, atan(s.tx, s.tz) + (e[2] > 0 and pi or 0))
      F.near(280)
      local w = wall(s) + .5
      F.box(-w, 5.7, -.3, w, 9.4, .5, { 250, 250, 252 })
      F.face(-w, 5.7, w, 6.5, .56, { 60, 190, 110 }, T.NEON) F.face(-w, 8.9, w, 9.4, .56, { 255, 140, 60 }, T.NEON)
      F.text(e[3], 0, 8.55, .58, .20, { 226, 70, 70 }) F.ears(w, 9.4, 0, 2.2, { 250, 250, 252 }, PINK)
      F.box(w - .5, 0, -.3, w + .1, 5.7, .5, { 250, 250, 252 }) F.box(-w - .1, 0, -.3, -w + .5, 5.7, .5, { 250, 250, 252 })
    end
  end

  local function roofs()
    local rt, rs = S16.dach, S16.dach.segs
    local l0, l1 = rt.leap.from, rt.leap.to
    slab(rs, rt.from + 4, rt.leap.kick + 1, .7, { 186, 170, 214 }, { side = { 150, 92, 214 }, low = -9, top = .5, step = 2 })
    local e1 = rt.to for i = rt.to, l1, -1 do if rs[i].free > .5 then e1 = i break end end
    local m = floor(l1 + (e1 - l1) * .5)
    local step = full() and 1 or 3
    local function house(a, b, tex, col)                       -- ein Haus, dessen Dachfirst die Bahn ist
      for i = a, b - 1, step do
        local s, q = rs[i], rs[min(b, i + step)]
        K.maxD, K.solid = 300, true
        for sd = -1, 1, 2 do
          local w = 1.1
          local y0, y1 = N.lie(s.wx - OX, s.wz - OZ) - 1 - s.wy, N.lie(q.wx - OX, q.wz - OZ) - 1 - q.wy
          K.quad(q3(q, sd * (q.hw + w), .26), q3(s, sd * (s.hw + w), .26), q3(s, sd * (s.hw + w), y0), q3(q, sd * (q.hw + w), y1), col, tex, .42 * step, 1.5, { sd * s.rx, 0, sd * s.rz })
          K.quad(q3(q, sd * (q.hw + w), .26), q3(s, sd * (s.hw + w), .26), q3(s, sd * s.hw, .26), q3(q, sd * q.hw, .26), VIOLET, T.NEON, 1, 1, { 0, 1, 0 })
        end
        K.solid = false
        if i % 3 == 0 then N.take(s.wx - OX, s.wz - OZ, 6.5) end
      end
      for _, i in ipairs({ a, b }) do
        local s, sd = rs[i], i == a and -1 or 1
        K.solid = true
        local y = N.lie(s.wx - OX, s.wz - OZ) - 1 - s.wy
        K.quad(q3(s, -s.hw - 1.1, .26), q3(s, s.hw + 1.1, .26), q3(s, s.hw + 1.1, y), q3(s, -s.hw - 1.1, y), col, tex, .8, 1.5, { s.tx * sd, 0, s.tz * sd })
        K.solid = false
      end
    end
    house(l1 + 1, m - 2, T.FACB, WHITE)
    house(m + 2, e1 - 5, T.FACA, WHITE)
    slab(rs, m - 2, m + 2, .4, { 206, 160, 104 }, { w = .2, top = .26, all = true, low = -9, step = 1 })       -- Brett zwischen den Haeusern
    slab(rs, e1 - 5, e1 + 1, .7, CONC, { w = .5, top = .26, all = true, low = -9, step = 1 })
    -- Markise unter dem Sprung: Wer zu kurz springt, faellt weich
    local s = rs[floor((l0 + l1) / 2)]
    local F = frame(s.wx - OX, 0, s.wz - OZ, atan(s.tx, s.tz)) F.near(220)
    for k = -3, 2 do F.quad({ k * 2, 7.5, -4 }, { k * 2 + 2, 7.5, -4 }, { k * 2 + 2, 6, 4 }, { k * 2, 6, 4 }, k % 2 == 0 and RED or WHITE, nil, 1, 1, { 0, 1, 0 }) end
    for _, k in ipairs({ { -6, -4 }, { 6, -4 }, { -6, 4 }, { 6, 4 } }) do F.box(k[1] - .15, 0, k[2] - .15, k[1] + .15, k[2] < 0 and 7.5 or 6, k[2] + .15, STEEL) end
    N.take(F.x, F.z, 7)
  end

  --- Kurventafeln wie auf den anderen Strecken, aussen in engen Kurven
  local function signs(segs)
    local last, count = 0, 0
    for i = 6, G.NUM_SEGS - 4 do
      local s = segs[i]
      local bend = s.dYaw or 0
      local side = bend > 0 and -1 or 1
      if abs(bend) > .085 and not s.deck16 and s.zone ~= Z.TUNNEL and i - last >= (full() and 4 or 9) and not (s.mouth and s.mouth.side == side) and not (side < 0 and s.noRailL) and not (side > 0 and s.noRailR) then
        last, count = i, count + 1
        local off = side * (s.hw + 3.0)
        G.SHAPES.curveSign(s.wx + s.rx * off, s.wz + s.rz * off, s, s.wy + 2.6, s.wy + 5.4, 2.0, -side, count % 2 == 0 and G.C.amber or G.C.orange, 200, 5)
      end
    end
  end

  function A.build(segs, part)
    highway(segs) part("autobahn")
    garage(segs) part("parkhaus")
    shop() roofs() part("abkuerzungen")
    bridge(segs) gates(segs) teahouse(segs) part("bruecke")
    for i = S16.fall[1], S16.fall[2] - 1 do segs[i].shop = true end    -- der Rand dieses Stuecks faellt mit
    for i = S16.shop[1], S16.shop[2] - 1 do S16.laden.segs[i].shop = true end
    rails(segs, 1, G.NUM_SEGS, true)
    for i = S16.fall[1], S16.fall[2] - 1 do segs[i].shop = nil end
    if r3d.interior then r3d.interior(true) end
    rails(segs, S16.fall[1], S16.fall[2])
    if r3d.interior then r3d.interior(false) end
    for _, rt in ipairs({ S16.laden, S16.dach, S16.rinne }) do rails(rt.segs, rt.from, rt.to) end
    rails(S16.unten.segs, S16.unten.from, S16.unten.to)
    signs(segs)
    for i = S16.shop[1], S16.shop[2] - 1 do S16.laden.segs[i].shop = nil end
    part("rand")
  end
  return A
end
