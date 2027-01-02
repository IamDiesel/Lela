-- Lola-Kart 3D · Strecke 16 (Miaukyo): die Stadt
--
-- Haeuserzeilen an der Strasse mit Leuchtschildern, Hochhaeuser dahinter, Grosse Kreuzung mit Bildschirmen und Denkmal, Laternen und
-- Schilder der Neongasse, Turm "Kratzbaum" mit Spielball, Trasse des Schnurrkansen. Alles sucht sich freie Plaetze (natur.free).
return function(G, S16, K, W)
  local C = {}
  local sin, cos, pi, abs, floor, min, max, atan, sqrt = math.sin, math.cos, math.pi, math.abs, math.floor, math.min, math.max, math.atan, math.sqrt
  local A, N, B = S16.bau, S16.natur, S16.kit
  local T, Z, P, OX, OZ, full, frame, rnd = K.T, S16.Z, S16.P, K.OX, K.OZ, S16.full, B.frame, K.rnd
  local WHITE, STEEL, DARK, RED, ORANGE, PINK, CYAN, GOLD = A.C.WHITE, A.C.STEEL, { 40, 36, 62 }, A.C.RED, A.C.ORANGE, A.C.PINK, A.C.CYAN, A.C.GOLD
  local NEON = { PINK, CYAN, GOLD, WHITE }
  local WALL = { { 84, 88, 132 }, { 112, 92, 138 }, { 132, 112, 124 }, { 74, 96, 128 }, { 120, 120, 150 } }

  ---------------------------------------------------------------------------
  -- Haeuser
  ---------------------------------------------------------------------------
  --- Kasten mit leuchtenden Fenstern: w breit, d tief, h hoch, ab Hoehe y0
  local function tower(F, w, d, y0, h, tex, cap, sides)
    local us, ud, vs = max(1, floor(w / 11 + .5)), max(1, floor(d / 11 + .5)), max(1, floor((h - y0) / 11 + .5))
    K.solid = true
    F.quad({ w, h, d }, { -w, h, d }, { -w, y0, d }, { w, y0, d }, K.WHITE, tex, us * 2, vs, { 0, 0, 1 })
    F.quad({ w, h, -d }, { -w, h, -d }, { -w, y0, -d }, { w, y0, -d }, K.WHITE, tex, us * 2, vs, { 0, 0, -1 })
    for q = -1, 1, 2 do F.quad({ q * w, h, d }, { q * w, h, -d }, { q * w, y0, -d }, { q * w, y0, d }, K.WHITE, tex, ud * 2, vs, { q, 0, 0 }) end
    F.quad({ w, h, d }, { -w, h, d }, { -w, h, -d }, { w, h, -d }, cap, nil, 1, 1, { 0, 1, 0 })
    K.solid = false
  end

  local function roofstuff(F, w, d, h, k)
    if k % 3 == 0 then F.ears(w, h, d - .4, min(w, 5) * .8, WALL[k % 5 + 1], PINK)
    elseif k % 3 == 1 and full() then                         -- Wassertank mit Katzengesicht
      F.limb(0, h + 1.2, 0, 1.9, 0, h + 4.4, 0, 1.9, 8, { 186, 150, 110 }) F.ell(0, h + 4.4, 0, 2, 1.2, 2, 8, 3, { 150, 110, 80 }, true)
      for q = 0, 3 do local a = q * pi / 2 F.box(cos(a) * 1.3 - .12, h, sin(a) * 1.3 - .12, cos(a) * 1.3 + .12, h + 1.3, sin(a) * 1.3 + .12, STEEL) end
    else
      F.box(-w * .5, h, -d * .4, 0, h + 1.8, d * .3, STEEL) if full() then F.limb(w * .5, h, 0, .14, w * .5, h + 7, 0, .05, 3, RED) F.box(w * .5 - .25, h + 6.6, -.25, w * .5 + .25, h + 7.1, .25, PINK, T.NEON, 9) end
    end
  end

  -- Ladenzeile: { Schrift, Farbe }. Kurze Worte stehen ueber der Tuer, lange haengen senkrecht am Haus
  local SHOPS = { "NUDELN", "LACHS", "MIAU", "KARTON", "SUSHI", "24 H", "SAKE-TEE", "FISCH", "SPIELE", "WOLLE", "KRALLEN", "KAFFEE" }
  local TALL = { "KARAOKE", "HOTEL", "SCHNURR", "DOSEN", "RAMEN", "NEKO", "KINO", "BALL", "MIAU", "LACHS" }
  local nshop, ntall = 0, 0

  local function sign(F, x, z, h, txt, c, c2)                  -- senkrechtes Schild, steht quer zur Strasse und ist von beiden Seiten lesbar
    local s = .46
    local H = #txt * 6 * s + .8
    for q = -1, 1, 2 do
      local p = F.p(x, h, z + 1.9)
      local V = frame(p[1], p[2], p[3], F.yaw + q * pi / 2)
      V.near(240)
      if q > 0 then V.box(-1.6, -H, -.22, 1.6, 0, .22, DARK) end
      V.tube(-1.6, -H, 1.6, 0, .26, .16, c2)
      if not full() then V.face(-1.1, -H + .5, 1.1, -.5, .28, c, T.NEON) end
      V.text(txt, 0, -.5, .28, s, c, true, 190)
    end
  end

  local function shop(F, w, d, k)
    nshop = nshop + 1
    local txt, c = SHOPS[nshop % #SHOPS + 1], NEON[nshop % 4 + 1]
    F.near(230)
    F.face(-w + .5, .4, w - .5, 3.5, d + .06, nshop % 3 == 0 and { 200, 240, 255 } or { 255, 214, 130 }, T.NEON)
    for q = -1, 1 do F.face(q * w * .6 - .16, .2, q * w * .6 + .16, 3.6, d + .12, DARK) end
    local a, b = ({ RED, { 70, 150, 220 }, { 90, 176, 110 }, { 250, 170, 60 } })[nshop % 4 + 1], WHITE
    local n = full() and 6 or 2
    for q = 0, n - 1 do local u, v = -w + 2 * w * q / n, -w + 2 * w * (q + 1) / n F.quad({ u, 4.7, d }, { v, 4.7, d }, { v, 3.7, d + 2.1 }, { u, 3.7, d + 2.1 }, q % 2 == 0 and a or b, nil, 1, 1, { 0, 1, .5 }) end
    F.box(-w + .2, 4.8, d, w - .2, 7, d + .4, DARK)
    if not full() then F.face(-w + .6, 5.2, w - .6, 6.6, d + .46, c, T.NEON) end      -- Tab5: leuchtet statt Buchstaben
    F.tube(-w + .2, 4.8, w - .2, 7, d + .45, .14, NEON[(nshop + 1) % 4 + 1])
    F.text(txt, 0, 6.7, d + .48, min(.32, (2 * w - 1.6) / (#txt * 6)), c)
    if full() and nshop % 2 == 0 then for q = -1, 1, 2 do local p = F.p(q * (w - .8), 3.1, d + 1.9) A.lantern(p[1], p[2], p[3], .48, nshop % 4 == 0 and { 255, 238, 206 } or nil) end end
  end

  --- Haeuserzeile links und rechts der Strasse von Segment a bis b
  local function row(a, b, hmin, hmax, o)
    o = o or {}
    local segs = G.segs
    for sd = -1, 1, 2 do
      local i = a
      while i < b do
        local s = segs[i]
        local w, d = 5.5 + 2.5 * rnd(), 5.5 + 2 * rnd()
        local off = sd * (s.hw + (o.gap or 5.4) + d)
        local x, z = s.wx - OX + s.rx * off, s.wz - OZ + s.rz * off
        local yaw = atan(-sd * s.rx, -sd * s.rz)
        local ok = true
        for _, q in ipairs({ { -w, -d }, { w, -d }, { -w, d }, { w, d }, { 0, d }, { 0, 0 } }) do
          local u, v = x + q[1] * cos(yaw) + q[2] * sin(yaw), z - q[1] * sin(yaw) + q[2] * cos(yaw)
          if not N.free(u, v, 1.2) then ok = false break end
        end
        if ok then
          local k = floor(rnd() * 90)
          local h = (hmin + (hmax - hmin) * rnd() ^ 1.4) * (o.slope and o.slope(i) or 1)
          local F = frame(x, 0, z, yaw)
          F.near(o.far or 330)
          F.box(-w, -.5, -d, w, 7.2, d, WALL[k % 5 + 1])
          F.near(o.far or 330)
          tower(F, w * .97, d * .97, 7.2, h, k % 2 == 0 and T.FACA or T.FACB, { 70, 66, 96 })
          roofstuff(F, w * .97, d * .97, h, k)
          shop(F, w, d, k)
          if full() and h > 18 and i % 2 == 0 or h > 30 then ntall = ntall + 1 local t = TALL[ntall % #TALL + 1] sign(F, (k % 2 == 0 and 1 or -1) * (w - 1), d, min(h - 1, 11 + #t * 2.9), t, NEON[ntall % 4 + 1], NEON[(ntall + 2) % 4 + 1]) end
          if full() and k % 4 == 0 and h > 20 then F.near(260) F.face(-w * .7, h * .55, w * .7, h * .55 + w * 1.2, d + .1, K.WHITE, T.SIGN, 1, 1) end
          N.take(x, z, max(w, d) * 1.15)
          i = i + floor(w * 2 / 4.5 + 1.4)
        else i = i + 1 end
      end
    end
  end

  --- Hochhaeuser hinter der ersten Reihe und als Kulisse nach Sueden und Westen
  local function towers()
    local n = 0
    for _ = 1, full() and 900 or 500 do
      if n >= (full() and 64 or 26) then break end
      local x, z = -330 + 640 * rnd(), -300 + 292 * rnd()
      local w, d = 6 + 5 * rnd(), 6 + 5 * rnd()
      local r = sqrt(w * w + d * d)
      local near = N.nearRoad(x, z)
      if near > r + 7 and N.free(x, z, r) and not (x > 205 and z > -60) then
        n = n + 1
        local inner = x > -215 and x < 155 and z > -160
        local h = inner and 14 + 22 * rnd() or 34 + 52 * rnd() ^ 1.5
        if x > -60 and x < 190 and z > -100 and z < 0 then h = min(h, 20) end        -- davor steht spaeter jemand Groesseres
        local F = frame(x, 0, z, floor(rnd() * 4) * pi / 2)
        F.near(0)
        local k = floor(rnd() * 90)
        tower(F, w, d, -1, h, k % 2 == 0 and T.FACA or T.FACB, { 66, 62, 92 })
        if k % 2 == 0 and h > 34 then tower(F, w * .6, d * .6, h, h + 9, T.FACB, { 66, 62, 92 }) h = h + 9 roofstuff(F, w * .6, d * .6, h, 0) else roofstuff(F, w, d, h, k) end
        if full() and k % 3 == 0 then local c = NEON[k % 4 + 1] for q = -1, 1, 2 do F.face(q * w - .2, 2, q * w + .2, h - 1, d + .08, c, T.NEON) end end
        N.take(x, z, r)
      end
    end
    S16.parts[#S16.parts + 1] = "Hochhaeuser " .. n
  end

  ---------------------------------------------------------------------------
  -- Grosse Kreuzung
  ---------------------------------------------------------------------------
  local function zebra(x0, z0, x1, z1, half, n)                -- Streifen laengs der Fahrtrichtung, aufgereiht von (x0,z0) nach (x1,z1)
    K.solid, K.maxD = true, full() and 200 or 110
    for k = 0, n - 1 do
      local t, u = (k + .2) / n, (k + .8) / n
      local ax, az, bx, bz = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t, x0 + (x1 - x0) * u, z0 + (z1 - z0) * u
      K.quad({ ax - half, .325, az }, { ax + half, .325, az }, { bx + half, .325, bz }, { bx - half, .325, bz }, WHITE, nil, 1, 1, { 0, 1, 0 })
    end
    K.solid = false
  end
  local function crossing(segs)
    local x0, x1, zc = -25, 6, segs[8].wz - OZ
    C.cross = { x0, x1, zc }
    local hw = segs[10].hw
    K.solid, K.maxD = true, 0
    for _, q in ipairs({ { zc + hw + .6, N.CANAL.z0 - .95 }, { -290, zc - hw - .6 } }) do      -- die Querstrasse, gesperrt fuer Karts
      K.quad({ x0 + 7, .06, q[2] }, { x1 - 7, .06, q[2] }, { x1 - 7, .06, q[1] }, { x0 + 7, .06, q[1] }, K.WHITE, T.ROAD, 2, abs(q[2] - q[1]) / 9, { 0, 1, 0 })
    end
    K.solid = false
    N.take((x0 + x1) / 2, zc + 20, 9) N.take((x0 + x1) / 2, zc - 20, 9) N.take((x0 + x1) / 2, zc - 38, 9) N.take((x0 + x1) / 2, zc - 56, 9) N.take((x0 + x1) / 2, zc - 74, 9)
    local n = full() and 9 or 5
    zebra(x0 + 1, zc - hw + .6, x0 + 1, zc + hw - .6, 2.2, n) zebra(x1 - 1, zc - hw + .6, x1 - 1, zc + hw - .6, 2.2, n)
    zebra(x0 + 6, zc - hw + .8, x1 - 6, zc + hw - .8, 1.5, n) zebra(x0 + 6, zc + hw - .8, x1 - 6, zc - hw + .8, 1.5, n)
    -- vier Eckhaeuser, zwei davon mit grossem Bildschirm (S16.screens: darauf laeuft die Nachrichtenkatze)
    S16.screens = {}
    for k, q in ipairs({ { x0 - 13, zc + 22, pi * .75, 36 }, { x0 - 13, zc - 23, pi * .25, 46 }, { x1 + 13, zc - 23, -pi * .25, 40 } }) do
      local r = 8.5
      if N.nearRoad(q[1], q[2]) > r then
        local F = frame(q[1], 0, q[2], k == 1 and pi or 0)      -- Schauseite zur Strasse
        F.near(0)
        F.box(-r, -1, -r, r, 7, r, WALL[k])
        tower(F, r, r, 7, q[4], k == 2 and T.FACB or T.FACA, { 70, 66, 96 })
        F.ears(r, q[4], r - .5, 5, WALL[k], PINK)
        shop(F, r, r, k) F.near(0)
        for h = 15, 15 do                                     -- Bildschirm zur Strasse und einer zu den Ankommenden
          local sgn = k == 1 and -1 or 1
          for _, e in ipairs({ { 0, 1 }, { sgn, 0 } }) do
            local yaw = F.yaw + (e[1] == 0 and 0 or e[1] * pi / 2)
            local S = frame(F.x + sin(yaw) * r, h, F.z + cos(yaw) * r, yaw)
            S.near(0)
            S.box(-7, -4.4, 0, 7, 4.4, .7, DARK) S.face(-6.6, -4, 6.6, 4, .74, K.WHITE, T.SIGN, 1, 1) S.tube(-7, -4.4, 7, 4.4, .76, .22, NEON[k])
            S16.screens[#S16.screens + 1] = { S.p(0, 0, .9), yaw }
          end
        end
        N.take(q[1], q[2], r * 1.25)
      end
    end
    -- Denkmal: Die Katze wartet noch immer auf ihren Dosenoeffner
    local F = frame(x1 + 15, 0, zc + 17.5, pi)
    F.near(240)
    local br, br2 = { 176, 124, 66 }, { 206, 154, 86 }
    F.box(-2.6, -.5, -2.6, 2.6, 2.6, 2.6, { 150, 148, 164 }, nil, nil, { 176, 174, 190 })
    F.ell(0, 4.1, 0, 1.25, 1.7, 1.1, 9, 6, br) F.ell(0, 6.4, .25, 1.05, .95, .95, 9, 6, br2)
    for q = -1, 1, 2 do F.tri({ q * .95, 6.9, .2 }, { q * .25, 7.25, .2 }, { q * .78, 8.1, .2 }, br2) F.limb(q * .5, 4.2, .9, .28, q * .5, 2.6, 1.3, .3, 5, br2) end
    F.limb(1, 2.9, -.4, .28, 2, 3.6, -1.2, .18, 5, br)
    F.text("FUER DEN TREUEN", 0, 2, 2.64, .05, GOLD) F.text("DOSENOEFFNER", 0, 1.5, 2.64, .065, GOLD)
    N.take(x1 + 15, zc + 17.5, 4)
    -- Katzenampeln
    S16.ampeln = {}
    for _, q in ipairs({ { x0 - 3, -1 }, { x1 + 3, 1 } }) do for sd = -1, 1, 2 do
      local x, z = q[1], zc + sd * (hw + 2.6)
      K.maxD = 190
      K.box(x - .18, -.5, z - .18, x + .18, 4.6, z + .18, STEEL, nil, nil, true) K.box(x - .6, 4.6, z - .5, x + .6, 7.4, z + .5, DARK, nil, nil, true)
      S16.ampeln[#S16.ampeln + 1] = { x, 4.6, z, sd }
    end end
  end

  --- Startbogen und Laternen, Schnuere und Automaten in der Neongasse
  local function alley(segs)
    local s = segs[1]
    local F = A.onSeg(s, 320)
    local w = s.hw + 2.2
    for q = -1, 1, 2 do F.box(q * w - .7, -1, -.7, q * w + .7, 14, .7, { 44, 40, 80 }) F.face(q * w - .25, .5, q * w + .25, 13, .76, q < 0 and PINK or CYAN, T.NEON) end
    F.box(-w - .7, 9.6, -.5, w + .7, 14, .5, { 44, 40, 80 }) F.tube(-w - .5, 9.8, w + .5, 13.8, .56, .24, CYAN) F.text("MIAUKYO", 0, 13, .6, .42, PINK) F.ears(w + .7, 14, 0, 4, { 44, 40, 80 }, PINK)
    for i = 26, S16.parkIn - 14, full() and 5 or 14 do         -- rote Laternen quer ueber der Gasse
      local e = segs[i]
      if not e.mouth then
        local a, b = A.q3(e, -(e.hw + 4), 11.6), A.q3(e, e.hw + 4, 11.6)
        local last = a
        for k = 1, 6 do
          local t = k / 6
          local p = { a[1] + (b[1] - a[1]) * t, a[2] - 1.7 * sin(pi * t), a[3] + (b[3] - a[3]) * t }
          K.maxD = 200
          if full() then B.limb(last, .05, p, .05, 3, DARK) end
          if k < 6 then A.lantern(p[1], p[2] - .9, p[3], .72, (i // 5 + k) % 3 == 0 and { 255, 236, 200 } or nil) end
          last = p
        end
      end
    end
    if not full() then return end
    for i = 12, G.NUM_SEGS - 8, 9 do                           -- Automaten und Strassenlampen am Gehweg
      local e = segs[i]
      if (e.zone == Z.GASSE or e.zone == Z.KREUZ or e.zone == Z.UNTER or e.zone == Z.FLUSS) then
        local sd = i % 2 == 0 and 1 or -1
        local p = A.q3(e, sd * (e.hw + 3.2), 0)
        if N.free(p[1], p[3], .6) then
          if i % 4 < 2 and e.zone <= Z.GASSE then
            local V = frame(p[1], 0, p[3], atan(-sd * e.rx, -sd * e.rz)) V.near(150)
            local c = ({ { 214, 60, 70 }, { 60, 120, 210 }, WHITE })[i % 3 + 1]
            V.box(-1, 0, -.8, 1, 3.6, .8, c) V.face(-.85, 1.7, .85, 3.4, .84, WHITE, T.NEON)
            for r = 0, 1 do for q = 0, 3 do V.face(-.72 + q * .38, 1.85 + r * .78, -.46 + q * .38, 2.4 + r * .78, .88, ({ RED, { 70, 150, 220 }, { 240, 170, 50 }, { 90, 176, 110 } })[(q + r) % 4 + 1]) end end
            V.text("DOSEN", 0, 1.45, .86, .055, WHITE)
          else
            K.maxD = 220
            K.box(p[1] - .15, -1, p[3] - .15, p[1] + .15, 7.6, p[3] + .15, { 70, 72, 96 }, nil, nil, true)
            B.ell({ p[1], 8.1, p[3] }, .75, .75, .75, 7, 4, { 255, 240, 206 })
            G.NIGHT.lamp(p[1] + OX, 8.1, p[3] + OZ, "warm", 1.1, 11)
          end
          N.take(p[1], p[3], 1.2)
        end
      end
    end
  end

  ---------------------------------------------------------------------------
  -- Turm "Kratzbaum": rot-weiss, in der Mitte Sisal, oben ein Ball an der Schnur
  ---------------------------------------------------------------------------
  local function tvtower()
    local x, z = -62, -72
    for d = 0, 60, 4 do if N.free(x - d, z, 11) then x = x - d break end end
    N.take(x, z, 12)
    local F = frame(x, 0, z, pi / 4)
    F.near(0)
    local H = 86
    local n = full() and 7 or 4
    local function r(h) return 9.5 * (1 - h / H) ^ 1.7 + .7 end
    for k = 0, n - 1 do
      local a, b = H * k / n, H * (k + 1) / n
      local c = k % 2 == 0 and ORANGE or WHITE
      for q = 0, 3 do local sx, sz = ({ 1, 1, -1, -1 })[q + 1], ({ 1, -1, -1, 1 })[q + 1] F.limb(sx * r(a), a, sz * r(a), .55, sx * r(b), b, sz * r(b), .45, full() and 4 or 3, c) end
      if full() and k > 0 and k < 5 then for q = 0, 3 do local m = ({ { 1, 1, 1, -1 }, { 1, -1, -1, -1 }, { -1, -1, -1, 1 }, { -1, 1, 1, 1 } })[q + 1] F.limb(m[1] * r(a), a, m[2] * r(a), .2, m[3] * r(b), b, m[4] * r(b), .2, 3, c) end end
    end
    for k = 0, 5 do F.limb(0, 6 + k * 6, 0, 2.3, 0, 12 + k * 6, 0, 2.3, full() and 9 or 5, k % 2 == 0 and { 226, 190, 132 } or { 204, 164, 104 }) end
    F.box(-5.4, 42, -5.4, 5.4, 46, 5.4, { 244, 240, 250 }) for q = 0, 3 do local V = frame(x, 42, z, pi / 4 + q * pi / 2) V.near(0) V.face(-5, 1, 5, 3, 5.44, q % 2 == 0 and CYAN or PINK, T.NEON) end
    F.ears(5.4, 46, 5, 3.6, { 244, 240, 250 }, PINK)
    F.limb(0, H - 2, 0, .4, 0, H + 8, 0, .1, 4, RED) F.limb(0, H + 2, 0, .12, 7, H + 1, 0, .12, 3, STEEL) F.limb(7, H + 1, 0, .05, 7, H - 7, 0, .05, 3, WHITE)
    F.ell(7, H - 8.4, 0, 1.8, 1.8, 1.8, 9, 6, function(_, i) return i % 3 == 0 and WHITE or RED end)
    for k = 0, 3 do G.NIGHT.lamp(x + OX, 30 + k * 18, z + OZ, k % 2 == 0 and "red" or "gold", 2.2, nil, "blink", k * .5) end
  end

  ---------------------------------------------------------------------------
  -- Trasse des Schnurrkansen neben dem Fluss
  ---------------------------------------------------------------------------
  local function railway()
    local x, y = 196, 7.5
    local z0, z1 = -300, 4
    S16.rail = { x = x, y = y + .55, z0 = z0, z1 = z1 + 14 }
    K.maxD = 0
    K.box(x - 3.4, y - 1, z0, x + 3.4, y, z1, { 176, 180, 198 }, nil, nil)
    for q = -1, 1, 2 do K.box(x + q * 3.2 - .25, y, z0, x + q * 3.2 + .25, y + 1.1, z1, { 206, 210, 224 }, nil, nil, true) K.maxD = 260 K.box(x + q * 1.2 - .12, y, z0, x + q * 1.2 + .12, y + .2, z1, { 120, 116, 130 }, nil, nil, true) K.maxD = 0 end
    for z = z0 + 10, z1 - 8, full() and 21 or 42 do if N.nearRoad(x, z) > 2 then K.box(x - 1.4, z > N.CANAL.z0 and z < N.CANAL.z1 and -5 or -1, z - 1.4, x + 1.4, y - 1, z + 1.4, { 150, 154, 176 }, nil, nil, true) N.take(x, z, 3) end end
    for z = z0, z1, 8 do N.take(x, z, 4.4) end
    local F = frame(x, y - 1, z1 + 1, pi)                      -- Tunnelmund im Hang
    F.near(0)
    F.box(-6, -4, -12, -3.6, 8, .6, { 168, 160, 172 }) F.box(3.6, -4, -12, 6, 8, .6, { 168, 160, 172 }) F.box(-6, 7, -12, 6, 10, .8, { 168, 160, 172 }) F.ears(6, 10, .4, 3.4, { 168, 160, 172 }, PINK)
    F.face(-3.6, -1, 3.6, 7.5, -5, { 12, 10, 20 })
  end

  function C.build(segs, part)
    local R = function(px, py, r) local x, z = P(px, py) N.take(x, z, r) end
    -- Plaetze fuer Catzilla: hier steht er, hier schlaeft er
    N.take(S16.ZILLA[1], S16.ZILLA[2], 17) N.take(S16.BETT[1], S16.BETT[2], 15) N.take(S16.BETT[1] + 14, S16.BETT[2], 12)
    railway() crossing(segs) tvtower() part("kreuzung")
    row(8, S16.parkIn - 8, 16, 46)
    row(S16.under + 4, G.NUM_SEGS - 4, 14, 32, { slope = function(i) return i > S16.bridge[2] and 1 or .8 end })
    part("zeilen")
    towers() part("hochhaus")
    alley(segs) part("gasse")
  end
  return C
end
