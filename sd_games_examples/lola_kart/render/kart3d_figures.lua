-- Lola-Kart 3D · Neue Figuren: Krachkauz (Eule), Frettchen und die Kostueme "Falsches Kueken" und "Dino-Baby"
--
-- Aufbau wie in kart3d_skins.lua: ein Steckbrief je Figur, gear = Zubehoer am Kopf, neckwear = Kragen, extra = am Rumpf.
-- Kopf, Rumpf und Ohren tragen die Zeichnung sprites/k3d_<figur>.png. Alle Stellen am Kopf sind Bildpunkte der Zeichnung.
return function(G)
  local sin, cos, pi, max, min, abs = math.sin, math.cos, math.pi, math.max, math.min, math.abs
  local K, DRV = G.K3KIT, G.K3DRV
  local rgb, seg, INK = gfx.rgb, K.seg, K.INK
  local onHead, atPixel = DRV.TOOLS.onHead, DRV.TOOLS.atPixel
  local ART = game.load_module("data/kart3d_figures_art.lua")
  local WHITE, BLACK = rgb(255, 255, 255), rgb(26, 20, 24)

  -- ===== Kleine Helfer =====

  --- Kegel von (x, y, z) in Richtung d, Laenge len
  local function cone(m, x, y, z, d, len, w, col, col2)
    return K.tube(m, { { x, y, z, w }, { x + d[1] * len * 0.5, y + d[2] * len * 0.5, z + d[3] * len * 0.5, w * 0.62 }, { x + d[1] * len, y + d[2] * len, z + d[3] * len, 0.004 } }, seg(7), function(k) return k == 1 and (col2 or col) or col end, col)
  end
  --- Wulst um das Gesichtsloch einer Kapuze: Mitte und halbe Achsen in Bildpunkten
  local function rim(r, m, cx, cy, a, b, thick, col)
    local p, n = {}, seg(26)
    for i = 0, n do local q = i * 2 * pi / n; local x, y, z = atPixel(r, cx + cos(q) * a, cy + sin(q) * b, 0.012); p[i + 1] = { x, y, z, thick } end
    return K.tube(m, p, seg(6), col)
  end
  --- Spielfigur aus Holz, flach, von beiden Seiten zu sehen
  local function meeple(m, x, y, z, k, col, col2)
    for s = -1, 1, 2 do
      local n, c = { 0, 0.1, s }, s > 0 and col or col2
      local function part(pts) local q = {} for i, p in ipairs(pts) do q[i] = { p[1] * k * s, p[2] * k } end K.poly(m, x, y, z + s * 0.022, n, q, c) end
      part({ { -0.35, 0.35 }, { 0.35, 0.35 }, { 1.05, 0.02 }, { 0.95, -0.36 }, { -0.95, -0.36 }, { -1.05, 0.02 } })
      part({ { -0.45, -0.3 }, { 0.45, -0.3 }, { 0.8, -1.05 }, { 0.2, -1.05 }, { 0, -0.66 } }) part({ { -0.45, -0.3 }, { 0, -0.66 }, { -0.2, -1.05 }, { -0.8, -1.05 } })
    end
    K.ellipsoid(m, { x, y + 0.62 * k, z, 0.42 * k, 0.42 * k, 0.05 }, seg(9), 6, col)
    return m:box(x - k * 0.5, y - k * 0.36, z - 0.02, x + k * 0.5, y + k * 0.34, z + 0.02, col2)
  end
  --- Wuerfel mit Augen auf der Vorderseite
  local function die(m, x, y, z, s, dot)
    m:box(x - s, y - s, z - s, x + s, y + s, z + s, rgb(255, 252, 244))
    K.outline(m, 0.010)
    for _, q in ipairs({ { -1, 1 }, { 0, 0 }, { 1, -1 } }) do K.disc(m, x + q[1] * s * 0.52, y + q[2] * s * 0.52, z + s + 0.004, { 0, 0, 1 }, s * 0.20, s * 0.20, dot, 8) end
  end
  local function plushRing(col) return function(_, m, ring, _, w) ring(col, 0.01, 0.058, w) return K.outline(m, 0.012) end end

  -- ===== Fuchs im Kuekenkostuem =====

  local YEL, YEL2, YEL3 = rgb(255, 214, 72), rgb(240, 172, 36), rgb(255, 238, 150)
  local FOX = {
    paint = "fox_skin2", scarf = false, check = false, bush = true, pad = rgb(60, 34, 28), lid = rgb(240, 112, 44),
    snout = { 0.66, 0.34, 0.16 }, upper = YEL, lower = YEL, tip = rgb(106, 58, 38), sleeve = YEL, sleeve2 = YEL2,
    neckwear = plushRing(YEL2), legs = { YEL, YEL2, rgb(255, 146, 34) },      -- Watschelfuesse aus Pluesch
  }
  function FOX.gear(r, m)
    -- Schnauze: Nase und die rausgestreckte Zunge
    local x, y, z = atPixel(r, 200, 226, 0)
    K.ellipsoid(m, { x, y, z + 0.01, 0.075, 0.052, 0.055 }, seg(9), 6, rgb(58, 34, 30))
    x, y, z = atPixel(r, 206, 282, 0)
    K.ellipsoid(m, { x, y - 0.01, z + 0.03, 0.075, 0.075, 0.04 }, seg(9), 6, rgb(255, 128, 138))
    rim(r, m, 200, 224, 99, 74, 0.030, YEL3)
    -- Schnabel als Muetzenschirm
    x, y, z = atPixel(r, 200, 146, 0)
    local top, low = rgb(255, 172, 52), rgb(226, 122, 24)
    K.ellipsoid(m, { x, y + 0.005, z + 0.06, 0.27, 0.050, 0.20 }, seg(16), seg(8), function(_, ny) return ny > -0.1 and top or low end)
    K.ellipsoid(m, { x, y + 0.045, z + 0.02, 0.13, 0.065, 0.12 }, seg(10), seg(6), rgb(255, 190, 80))
    for s = -1, 1, 2 do K.ellipsoid(m, { x + s * 0.045, y + 0.09, z + 0.10, 0.014, 0.010, 0.014 }, 5, 4, rgb(140, 70, 16)) end
    -- Pappkrone, schief aufgesetzt: Zacken von aussen und innen
    local n, C1, C2, IN = 9, rgb(240, 204, 104), rgb(222, 180, 80), rgb(184, 142, 66)
    local ox, oy, tilt = -0.05, r.head.h - 0.055, 0.20
    local function at(a, q, h) local px, pz = sin(a) * q, cos(a) * q * 0.95; return m:vert(ox + px * cos(tilt) - h * sin(tilt) * -1 * 0.6, oy + h * cos(tilt) - px * sin(tilt), pz - 0.02) end
    for side = -1, 1, 2 do
      for i = 0, n - 1 do
        local a0, a1 = i * 2 * pi / n, (i + 1) * 2 * pi / n
        local q = side > 0 and 0.262 or 0.245
        local am = (a0 + a1) / 2
        local b0, b1, t0, t1, tp = at(a0, q, 0), at(a1, q, 0), at(a0, q * 1.06, 0.13), at(a1, q * 1.06, 0.13), at(am, q * 1.14, 0.30)
        local cx, cy, cz = ox + (side > 0 and 0 or sin(am) * 3), oy + 0.1, side > 0 and 0 or cos(am) * 3
        m:face(cx, cy, cz, side > 0 and (i % 2 == 0 and C1 or C2) or IN, b0, b1, t1, t0)
        m:face(cx, cy, cz, side > 0 and (i % 2 == 0 and C1 or C2) or IN, t0, t1, tp)
      end
    end
    local GEM = { rgb(232, 68, 74), rgb(74, 163, 232), rgb(99, 184, 78) }
    for i = 0, n - 1 do
      local a = (i + 0.5) * 2 * pi / n
      local px, pz = sin(a) * 0.275, cos(a) * 0.262
      K.ellipsoid(m, { ox + px * cos(tilt) + 0.09 * sin(tilt) * 0.6, oy + 0.09 - px * sin(tilt), pz - 0.02, 0.034, 0.040, 0.026 }, seg(7), 5, GEM[i % 3 + 1])
    end
  end
  function FOX.extra(r, m)
    -- Plueschfluegel an den Schultern und der Waschzettel, der immer heraushaengt
    local w = r.half or 0.4
    for s = -1, 1, 2 do
      for i = 0, 2 do cone(m, s * (w * 0.92), 0.50 - i * 0.10, -0.10 - i * 0.03, { s * 0.75, -0.45, -0.45 }, 0.20 - i * 0.03, 0.075, YEL, YEL2) end
    end
    K.outline(m, 0.014)
    m:box(0.05, 0.60, -w * 0.84 - 0.05, 0.15, 0.72, -w * 0.84 - 0.035, WHITE)
    return m
  end

  -- ===== Dino-Baby =====

  local GRN, GRN2, GRN3 = rgb(108, 192, 74), rgb(74, 156, 60), rgb(150, 214, 104)
  local ORA, ORA2 = rgb(255, 158, 62), rgb(236, 104, 40)
  local DINO = {
    paint = "baby_skin2", hand = "fist", upper = GRN, lower = GRN, sleeve = GRN, sleeve2 = GRN2, tip = rgb(252, 205, 172), snout = { 0.62, 0.40, 0.03 },
    tail = { GRN, GRN2, GRN2, 0.17 }, taper = { 1.15, 1.0, 0.86, 0.70, 0.52, 0.20 }, spikes = ORA, neckwear = plushRing(GRN2), legs = { GRN, GRN, GRN2 },
  }
  function DINO.gear(r, m)
    rim(r, m, 200, 227, 95, 69, 0.030, GRN3)
    -- Zaehne am Kapuzenrand
    for i = -2, 2 do
      local px = 200 + i * 27
      local x, y, z = atPixel(r, px, 161 + i * i * 3.2, 0.035)
      cone(m, x, y + 0.02, z, { 0, -1, 0.10 }, 0.115, 0.046, rgb(255, 252, 240))
    end
    -- Zackenkamm von der Stirn bis in den Nacken
    for i, t in ipairs({ 0.05, 0.03, 0.12, 0.28, 0.47, 0.66 }) do
      local a = i == 1 and 0 or pi
      local x, y, z = onHead(r, t, a, -0.03)
      local up = max(0.05, 1 - (i - 2) * 0.24)
      if i == 1 then up = 1.0 end
      cone(m, x, y, z, { 0, up, i == 1 and 0.25 or -min(1, 0.15 + (i - 2) * 0.28) }, i == 6 and 0.17 or 0.24, 0.092, ORA, ORA2)
    end
    -- Kulleraugen auf der Kapuze
    for s = -1, 1, 2 do
      local x, y, z = onHead(r, 0.075, s * 0.75, 0)
      K.ellipsoid(m, { x, y + 0.035, z, 0.150, 0.150, 0.140 }, seg(12), seg(8), function(nx, ny, nz) return nz < 0.62 and GRN or WHITE end)
    end
    m.late = function()
      for s = -1, 1, 2 do
        local x, y, z = onHead(r, 0.075, s * 0.75, 0)
        local e = { x, y + 0.035, z, 0.150, 0.150, 0.140 }
        K.spot(m, e, 0, 0.05, 0.62, 0.62, 1.04, WHITE, 14)
        K.spot(m, e, s * -0.14, s * 0.16, 0.32, 0.34, 1.08, BLACK, 12)                -- eins schielt nach oben, eins nach unten
        K.spot(m, e, s * -0.14 + 0.10, s * 0.16 + 0.12, 0.10, 0.10, 1.12, WHITE, 8)
      end
    end
  end
  function DINO.extra(r, m)
    -- Er sitzt noch in der unteren Haelfte seiner Eierschale
    local n, w, S1, S2, IN = seg(18), (r.half or 0.4) + 0.075, rgb(252, 246, 228), rgb(232, 220, 192), rgb(214, 198, 164)
    if n % 2 == 1 then n = n + 1 end
    local rows = { { -0.06, 0.86 }, { 0.06, 0.99 }, { 0.20, 1.0 } }
    for side = 1, -1, -2 do
      local id = {}
      for k = 1, 4 do
        id[k] = {}
        for i = 1, n do
          local a = i * 2 * pi / n
          local y, q
          if k < 4 then y, q = rows[k][1], rows[k][2] else y, q = i % 2 == 0 and 0.40 or 0.26, 1.0 end
          q = q * w * (side > 0 and 1 or 0.965)
          id[k][i] = m:vert(sin(a) * q, y, cos(a) * q * 0.90)
        end
      end
      for k = 1, 3 do for i = 1, n do
        local a = (i + 0.5) * 2 * pi / n
        local j = i % n + 1
        m:face(side > 0 and 0 or sin(a) * 5, 0.1, side > 0 and 0 or cos(a) * 5, side > 0 and (k == 1 and S2 or S1) or IN, id[k][i], id[k][j], id[k + 1][j], id[k + 1][i])
      end end
    end
    for i, q in ipairs({ { 0.5, 0.15, 0.040 }, { 1.25, 0.05, 0.030 }, { -0.35, 0.03, 0.028 }, { -0.9, 0.16, 0.044 }, { 2.4, 0.14, 0.04 }, { -2.2, 0.08, 0.034 } }) do      -- Tupfen
      local d = { sin(q[1]), 0, cos(q[1]) }
      K.disc(m, d[1] * w * 1.012, q[2], d[3] * w * 0.912, d, q[3], q[3] * 0.8, rgb(168, 206, 128), 9)
    end
    if K.fine then
      local p = {}
      for i = 0, n do local a = i * 2 * pi / n; p[i + 1] = { sin(a) * w, i % 2 == 0 and 0.40 or 0.26, cos(a) * w * 0.90, 0.012 } end
      K.tube(m, p, 4, INK)
    end
    return m
  end

  -- ===== Krachkauz =====

  local BRN, BRN2, BRN3 = rgb(150, 110, 78), rgb(98, 68, 48), rgb(186, 146, 110)
  local OWL = {
    id = "owl", paint = "owl", headbang = true, deep = 0.90, hand = "wing", fan = true, ears = true, stiff = 0.45, upper = rgb(46, 48, 58), lower = BRN, tip = BRN2, lid = BRN, neck = 0.72, wide = 1,
    neckwear = function(_, m, ring, y, w)
      ring(rgb(34, 36, 44), -0.01, 0.045, 0.31)
      K.outline(m, 0.012)
      -- Schluesselband mit USB-Stick, er ist schliesslich Informatiker
      local LIME, z = rgb(123, 210, 62), w * 1.10
      for s = -1, 1, 2 do K.tube(m, { { s * 0.20, y + 0.02, w * 0.92, 0.018 }, { s * 0.11, y - 0.09, z + 0.03, 0.018 }, { 0, y - 0.13, z + 0.05, 0.018 } }, 5, LIME) end
      m:box(-0.026, y - 0.175, z + 0.035, 0.026, y - 0.125, z + 0.065, rgb(206, 212, 224)):box(-0.042, y - 0.29, z + 0.025, 0.042, y - 0.17, z + 0.075, LIME)
      return K.outline(m, 0.010)
    end,
    band = function(m, L)                                      -- zwei Festivalbaendchen
      for i, c in ipairs({ rgb(228, 72, 90), rgb(255, 216, 74) }) do K.lathe(m, "z", 0, 0, L * (0.12 + i * 0.17), seg(10), { { -0.020, 0.122, c }, { 0.020, 0.120, c } }, c, c) end
    end,
  }
  function OWL.gear(r, m)
    -- kurzer Hakenschnabel
    local x, y, z = atPixel(r, 200, 238, 0)
    K.tube(m, { { x, y + 0.075, z - 0.03, 0.03 }, { x, y + 0.045, z + 0.04, 0.066 }, { x, y - 0.03, z + 0.085, 0.048 }, { x, y - 0.115, z + 0.055, 0.004 } }, seg(8), function(k) return k == 1 and rgb(255, 200, 96) or k == 2 and rgb(248, 170, 56) or rgb(216, 124, 28) end)
  end

  -- ===== Frettchen: gross, schlank, hat ueber Wasserturbinen und Simulation promoviert, faehrt am liebsten Rennen =====

  local TEAL, TEAL2, TEAL3, SUN = rgb(31, 165, 155), rgb(20, 120, 114), rgb(74, 205, 192), rgb(246, 185, 46)
  local COAT, COAT2, STEEL, STEEL2 = rgb(244, 246, 250), rgb(206, 213, 226), rgb(207, 215, 228), rgb(132, 144, 166)
  local WATER = { rgb(28, 74, 156), rgb(244, 251, 255), rgb(47, 134, 214), rgb(244, 251, 255), rgb(28, 74, 156) }      -- Wasserblau mit weissen Stromlinien
  local FER = {
    id = "ferret", paint = "ferret", deep = 0.98, snout = { 0.76, 0.40, 0.17 }, hand = "paw", ears = true, whisker = WHITE, nose = rgb(255, 143, 150), bush = true,
    upper = COAT, lower = COAT, sleeve = COAT, sleeve2 = COAT, tip = rgb(112, 74, 52), pad = rgb(255, 178, 170), lid = rgb(122, 82, 58), neck = 0.98, wide = 1,
    tail = { rgb(243, 224, 194), rgb(226, 198, 158), rgb(112, 74, 52), 0.110 }, cuff = TEAL, stream = true, legs = { rgb(59, 66, 84), rgb(59, 66, 84), rgb(38, 42, 56) },
  }
  local function ferNose(r, m)
    local x, y, z = atPixel(r, 200, 176, 0)
    K.ellipsoid(m, { x, y + 0.01, z + 0.01, 0.054, 0.040, 0.044 }, seg(9), 6, r.nose)
  end
  function FER.gear(r, m)
    ferNose(r, m)
    -- Haarbueschel, vom Fahrtwind nach hinten gelegt
    local h, H1, H2 = r.head.h, rgb(185, 140, 98), rgb(216, 176, 132)
    for i = -1, 1 do
      local x = i * 0.085
      K.tube(m, { { x * 0.8, h - 0.05, 0.20 - abs(i) * 0.05, 0.02 }, { x, h + 0.035, 0.10, 0.075 }, { x * 1.25, h + 0.075 - abs(i) * 0.02, -0.08, 0.075 }, { x * 1.6, h + 0.085 - abs(i) * 0.03, -0.26, 0.042 }, { x * 1.8, h + 0.115 - abs(i) * 0.03, -0.40 + abs(i) * 0.06, 0.004 } }, seg(7), i == 0 and H2 or H1)
    end
    -- Bleistift hinterm Ohr
    local x, y, z = onHead(r, 0.30, -1.35, 0.05)
    K.tube(m, { { x, y - 0.06, z + 0.17, 0.004 }, { x, y - 0.04, z + 0.11, 0.028 }, { x, y + 0.08, z - 0.20, 0.028 } }, 6, function(k) return k == 1 and rgb(247, 227, 192) or SUN end, SUN, rgb(255, 143, 150))
    m.late = function()
      if not K.fine then return end
      for s = -1, 1, 2 do for i = -1, 1 do
        local wx, wy, wz = atPixel(r, 200 + s * 62, 187 + i * 11, 0)
        K.tube(m, { { wx, wy, wz, 0.008 }, { wx - s * 0.11, wy + 0.01 - i * 0.03, wz - 0.07, 0.007 }, { wx - s * 0.17, wy - i * 0.06, wz - 0.20, 0.003 } }, 3, WHITE)
      end end
    end
  end
  --- Schal in Wasserblau mit weissen Stromlinien, das Ende weht hinterher (stream)
  function FER.neckwear(_, m, ring, _, w)
    for i, c in ipairs(WATER) do ring(c, 0.075 - i * 0.030, 0.030, w * (0.98 + 0.05 * sin(i * pi / 6))) end
    return m
  end
  function FER.flap(_, m)
    for i, c in ipairs(WATER) do m:box(-0.14 + i * 0.040, -0.016, -0.118, -0.10 + i * 0.040, 0.016, 0, c) end
    return K.outline(m, 0.010)
  end

  -- ===== Frettchen als Rennfahrer: Helm mit offenem Visier =====

  local F1 = {
    paint = "ferret_skin", snout = { 0.70, 0.42, 0.10 }, upper = TEAL, lower = TEAL, sleeve = TEAL, sleeve2 = TEAL, cuff = SUN, stream = false, flap = false,
    legs = { TEAL, TEAL2, rgb(38, 42, 56) },
  }
  function F1.neckwear(_, m, ring, _, w)
    ring(TEAL2, 0.03, 0.060, w) ring(SUN, -0.035, 0.022, w * 1.06)
    return K.outline(m, 0.012)
  end
  function F1.gear(r, m)
    ferNose(r, m)
    -- Wulst um das Gesicht, Kinnbuegel mit Luftschlitzen
    rim(r, m, 200, 160, 85, 57, 0.032, TEAL3)
    local p, n = {}, seg(16)
    for i = 0, n do local a = (i / n * 2 - 1) * 1.15; local x, y, z = onHead(r, 0.925, a, 0.035); p[i + 1] = { x, y, z, 0.055 * cos(a * 0.9) + 0.012 } end
    K.tube(m, p, seg(7), rgb(247, 244, 234))
    for i = -1, 1 do local x, y, z = onHead(r, 0.925, i * 0.24, 0.092); m:box(x - 0.035, y - 0.018, z - 0.02, x + 0.035, y + 0.018, z + 0.006, INK) end
    -- Lufthutze auf dem Scheitel
    local h = r.head.h
    K.tube(m, { { 0, h - 0.06, 0.20, 0.03 }, { 0, h + 0.005, 0.08, 0.075 }, { 0, h + 0.015, -0.12, 0.080 }, { 0, h - 0.06, -0.32, 0.03 } }, seg(8), function(k) return k == 1 and INK or TEAL3 end)
  end
  --- Das Visier dreht sich um die Bolzen an den Seiten, siehe DRV.pose
  function F1.visor(r, m)
    local n, rows, py = seg(16), 5, r.visorAt
    local G1, G2, G3 = rgb(38, 52, 96), rgb(70, 118, 190), rgb(20, 26, 48)
    local id = {}
    for k = 0, rows do
      id[k] = {}
      for i = 0, n do
        local a = (i / n * 2 - 1) * 1.50
        local x, y, z = onHead(r, 0.30 + k / rows * 0.44, a, 0.065)
        id[k][i] = m:vert(x, y - py, z)
      end
    end
    for k = 0, rows - 1 do for i = 0, n - 1 do
      local shine = (n * 0.62 - i - k * 0.5)
      m:face(0, 0, 0, k == 0 and SUN or (k > 0 and k < 4 and (shine > 0 and shine < 1.3 or shine > 2.4 and shine < 3.0)) and WHITE or k == 1 and G2 or k < 4 and G1 or G3, id[k][i], id[k][i + 1], id[k + 1][i + 1], id[k + 1][i])
    end end
    -- Innenseite, zu sehen wenn es offen steht
    for i = 0, n - 1 do for k = 0, rows - 1 do
      local a = ((i + 0.5) / n * 2 - 1) * 1.50
      m:face(-sin(a) * 5, 0, cos(a) * 5, G3, id[k][i], id[k][i + 1], id[k + 1][i + 1], id[k + 1][i])
    end end
    for s = -1, 1, 2 do local x, y, z = onHead(r, 0.42, s * 1.50, 0.075); K.ellipsoid(m, { x, y - py, z, 0.035, 0.060, 0.060 }, seg(9), 6, SUN) end
    return m
  end

  -- ===== Einhorn: Kinderpaedagogin, spielt und zockt gern, behaelt gegen Krachkauz die Oberhand =====

  local UWHT, UWHT2 = rgb(253, 246, 251), rgb(222, 206, 234)
  local PINK, VIO, TUR = rgb(255, 143, 192), rgb(167, 123, 224), rgb(95, 207, 214)
  local PINK2, VIO2, TUR2 = rgb(236, 112, 170), rgb(140, 96, 200), rgb(70, 180, 192)
  local UNI = {
    id = "unicorn", paint = "unicorn", deep = 0.94, snout = { 0.82, 0.52, 0.17 }, hand = "hoof", ears = true, upper = UWHT, lower = UWHT, sleeve = rgb(255, 207, 74), sleeve2 = rgb(255, 238, 190),
    tip = rgb(116, 84, 164), pad = rgb(183, 155, 224), lid = rgb(250, 236, 246), neck = 0.76, wide = 0.95, bush = true, tail = { PINK, VIO, TUR, 0.130 },
  }
  --- Haarstraehne durch Punkte { x, y, z, dicke }, zwei Farben im Wechsel
  local function hair(m, pts, a, b) return K.tube(m, pts, seg(8), function(_, i) return i % 4 == 0 and b or a end, a, a) end
  function UNI.gear(r, m)
    local h = r.head.h
    -- Horn mit Rille, darauf zwei Wurfringe
    local x, y, z = atPixel(r, 202, 116, -0.04)
    local lean, len, n = 0.30, 0.50, K.fine and 9 or 5
    local p = {}
    for i = 0, n do local q = i / n; p[i + 1] = { x, y + len * q, z + len * q * lean, i == n and 0.006 or 0.098 * (1 - q) + (i % 2) * 0.010 } end
    K.tube(m, p, seg(9), function(k) return k % 2 == 0 and rgb(255, 226, 120) or rgb(244, 178, 52) end)
    for i, q in ipairs({ { 0.10, 0.155, rgb(74, 158, 232), 0.10 }, { 0.20, 0.135, rgb(244, 83, 95), -0.22 } }) do
      local c, k = {}, seg(16)
      for j = 0, k do local a = j * 2 * pi / k; c[j + 1] = { x + cos(a) * q[2], y + q[1] + sin(a) * q[2] * 0.12 + cos(a) * q[2] * q[4], z + 0.03 * i + sin(a) * q[2], 0.030 } end
      K.tube(m, c, seg(6), q[3])
    end
    -- Pony, faellt auf beiden Seiten nach aussen
    local function on(px, py, lift, w) local a, b, c = atPixel(r, px, py, lift); return { a, b, c, w } end
    hair(m, { on(206, 100, 0.0, 0.03), on(170, 108, 0.045, 0.075), on(128, 130, 0.045, 0.080), on(100, 164, 0.035, 0.060), on(90, 200, 0.02, 0.006) }, TUR, TUR2)
    hair(m, { on(206, 100, 0.0, 0.03), on(182, 116, 0.055, 0.060), on(154, 132, 0.055, 0.045), on(134, 146, 0.05, 0.006) }, PINK, PINK2)
    hair(m, { on(206, 100, 0.0, 0.03), on(246, 108, 0.045, 0.075), on(286, 134, 0.045, 0.080), on(308, 172, 0.035, 0.055), on(314, 212, 0.02, 0.006) }, VIO, VIO2)
    hair(m, { on(206, 100, 0.0, 0.03), on(232, 118, 0.055, 0.060), on(262, 136, 0.055, 0.045), on(286, 156, 0.05, 0.006) }, PINK, PINK2)
    -- Maehne: Straehnen ueber den Hinterkopf bis auf den Ruecken
    for i, q in ipairs({ { 0, VIO, VIO2, 0.165 }, { -0.42, PINK, PINK2, 0.150 }, { 0.42, PINK, PINK2, 0.150 }, { -0.86, TUR, TUR2, 0.125 }, { 0.86, TUR, TUR2, 0.125 } }) do
      local pts, a = {}, pi - q[1]
      for k, t in ipairs({ 0.04, 0.22, 0.45, 0.68, 0.88 }) do local px, py, pz = onHead(r, t, a + 0.10 * sin(k * 1.9 + i), -0.03); pts[k] = { px, py, pz, q[4] * (k == 1 and 0.6 or 1) } end
      local e = pts[5]
      pts[6] = { e[1] * 1.10, e[2] - 0.17, e[3] - 0.03, q[4] * 0.80 }
      pts[7] = { e[1] * 1.10 + 0.05 * (i % 2 * 2 - 1), e[2] - 0.30, e[3] - 0.10, 0.006 }
      hair(m, pts, q[2], q[3])
    end
    -- lange Locke ueber die Schulter
    local a, b, c = onHead(r, 0.50, -1.30, 0.02)
    hair(m, { { a, b, c, 0.03 }, { a + 0.05, b - 0.16, c + 0.03, 0.075 }, { a + 0.01, b - 0.34, c + 0.10, 0.085 }, { a - 0.03, b - 0.50, c + 0.13, 0.060 }, { a + 0.05, b - 0.62, c + 0.15, 0.006 } }, VIO, PINK)
    -- eine Feder von Krachkauz hinter dem Ohr
    local fx, fy, fz = onHead(r, 0.12, 1.12, 0.02)
    K.ellipsoid(m, { fx - 0.10, fy + 0.13, fz + 0.03, 0.055, 0.150, 0.018 }, seg(8), 7, function(_, ny) return ny > 0.45 and rgb(98, 68, 48) or rgb(150, 110, 78) end)
    m.late = function()
      -- Brauen liegen ueber dem Pony, eine ist immer skeptisch hochgezogen
      local BROW = rgb(110, 76, 136)
      K.tube(m, { on(224, 156, 0.08, 0.006), on(237, 139, 0.118, 0.018), on(253, 132, 0.122, 0.019), on(270, 141, 0.110, 0.006) }, 5, BROW)
      K.tube(m, { on(124, 169, 0.07, 0.006), on(138, 160, 0.095, 0.016), on(152, 158, 0.09, 0.016), on(170, 164, 0.06, 0.006) }, 5, BROW)
      -- Wimpern stehen ein Stueck vom Kopf ab
      if not K.fine then return end
      for s = -1, 1, 2 do for i = 0, 1 do
        local px, py, pz = atPixel(r, 200 + s * (74 - i * 7), 186 - i * 9, 0.004)
        K.tube(m, { { px, py, pz, 0.012 }, { px - s * 0.055, py + 0.035 + i * 0.012, pz + 0.01, 0.003 } }, 3, INK)
      end end
    end
    return h
  end

  -- ===== Anmelden =====

  local function add(id, base, t)
    local r = {}
    for k, v in pairs(base and DRV.rig(base) or {}) do r[k] = v end
    for k, v in pairs(t) do r[k] = v end
    r.art, r.half = ART[t.paint], nil
    if base then r.skin = true r.ears = r.art.ear ~= nil end
    DRV.measure(r)
    DRV.add(id, r)
  end
  add("fox_skin2", "fox", FOX)
  add("baby_skin2", "baby", DINO)
  add("owl", nil, OWL)
  add("unicorn", nil, UNI)
  add("ferret", nil, FER)
  F1.visorAt = DRV.rig("ferret").head.h * (1 - 0.42)                          -- Hoehe der Bolzen
  add("ferret_skin", "ferret", F1)
end
