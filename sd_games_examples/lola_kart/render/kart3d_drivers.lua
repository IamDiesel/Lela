-- Lola-Kart 3D · Die elf Fahrer als bewegliche 3D-Modelle
--
-- Kopf und Rumpf sind runde Koerper mit dem Umriss der gemalten Figur und tragen deren Zeichnung (sprites/k3d_*.png und
-- data/kart3d_art.lua, gebaut von tools/build_kart3d_art.py). Ohren, Arme, Pfoten, Schwanz, Tuecher und Schnaebel sind
-- eigene Teile mit Gelenken. Dobby ist ganz aus Flaechen gebaut.
--
--   DRV.rig(fahrer)             Masse und Farben eines Fahrers
--   DRV.build(fahrer, teil)     Mesh eines Teils (K.fine: fein oder einfach) oder nil, wenn der Fahrer das Teil nicht hat
--   DRV.PARTS                   alle Teilnamen
--   DRV.pose(fahrer, o, seat, wheel, place)   ein Bild: ruft place(teil, lage) fuer jedes sichtbare Teil auf
--
-- Nullpunkt des Rumpfs: Sitzflaeche, Blick nach +z, rechts +x. Nullpunkt des Kopfs: Hals.
return function(G)
  local sin, cos, pi, sqrt, floor, min, max, abs, exp = math.sin, math.cos, math.pi, math.sqrt, math.floor, math.min, math.max, math.abs, math.exp
  local K = G.K3KIT
  local rgb, seg, INK = gfx.rgb, K.seg, K.INK
  local DRV = {}
  G.K3DRV = DRV

  local ART = game.load_module("data/kart3d_art.lua")
  local WHITE, BLACK, GOLD, GOLD2 = rgb(255, 255, 255), rgb(26, 22, 32), rgb(250, 196, 52), rgb(196, 132, 28)
  local SKIN, SKIN2 = rgb(252, 205, 172), rgb(238, 172, 138)

  -- ===== Steckbriefe =====
  -- deep: Tiefe des Kopfs zur Breite; snout: Woelbung der Schnauze { Hoehe des Mittelpunkts, Weite, Tiefe }
  -- hand: "paw", "wing", "fist"; upper/lower/tip: Farben von Ober-, Unterarm und Pfote; ring: Streifen am Arm
  -- lid: Farbe der Augenlider; neck: Halshoehe ueber dem Sitz; wide: Breite des Rumpfs; big: Kopfgroesse
  local CAT = { deep = 0.88, snout = { 0.70, 0.62, 0.11 }, hand = "paw", ears = true, whisker = WHITE, nose = rgb(244, 128, 128) }
  local BIRD = { deep = 0.92, hand = "wing" }
  local KID = { deep = 0.92, snout = { 0.70, 0.30, 0.02 }, hand = "fist", upper = SKIN, lower = SKIN, tip = SKIN, lid = rgb(250, 194, 160) }
  local function like(base, t) for k, v in pairs(base) do if t[k] == nil then t[k] = v end end return t end

  local RIG = {
    lola = like(CAT, { upper = rgb(140, 121, 98), ring = rgb(62, 50, 44), lower = rgb(252, 247, 238), tip = rgb(252, 247, 238), pad = rgb(255, 178, 170), lid = rgb(158, 138, 112),
      tail = { rgb(140, 121, 98), rgb(62, 50, 44), rgb(52, 42, 38), 0.105 } }),
    snuggles = like(CAT, { upper = rgb(158, 164, 178), ring = rgb(108, 116, 134), lower = rgb(158, 164, 178), tip = WHITE, pad = rgb(255, 178, 186), lid = rgb(164, 170, 184),
      tail = { rgb(158, 164, 178), rgb(108, 116, 134), WHITE, 0.095 }, scarf = { rgb(48, 130, 214), rgb(28, 92, 168) } }),
    fox = like(CAT, { deep = 0.90, snout = { 0.66, 0.40, 0.26 }, nose = rgb(58, 34, 30), noseSize = 1.5, whisker = false,
      upper = rgb(238, 108, 38), lower = rgb(112, 60, 36), tip = rgb(96, 50, 32), pad = rgb(60, 34, 28), lid = rgb(240, 112, 44),
      tail = { rgb(238, 108, 38), rgb(222, 88, 24), rgb(255, 242, 224), 0.17 }, scarf = { rgb(72, 164, 56), rgb(40, 118, 38) } }),
    orange = like(CAT, { nose = rgb(238, 116, 110), upper = rgb(250, 164, 62), ring = rgb(224, 116, 34), lower = rgb(250, 164, 62), tip = rgb(255, 196, 108), pad = rgb(240, 130, 110), lid = rgb(248, 160, 60),
      tail = { rgb(250, 164, 62), rgb(224, 116, 34), rgb(255, 214, 142), 0.10 }, collar = { rgb(216, 44, 44), GOLD } }),
    duck = like(BIRD, { upper = rgb(250, 251, 255), lower = rgb(250, 251, 255), tip = rgb(226, 232, 244), wide = 1.05 }),
    peng_m = like(BIRD, { deep = 0.94, upper = rgb(60, 66, 80), lower = rgb(60, 66, 80), tip = rgb(44, 48, 62), lid = rgb(250, 251, 255), beak = 0.17 }),
    peng_f = like(BIRD, { deep = 0.94, upper = rgb(60, 66, 80), lower = rgb(60, 66, 80), tip = rgb(44, 48, 62), lid = rgb(250, 251, 255), beak = 0.15 }),
    baby = like(KID, { sleeve = rgb(136, 132, 214), sleeve2 = rgb(108, 104, 192) }),
    girl = like(KID, { upper = rgb(196, 164, 226), lower = rgb(196, 164, 226), sleeve = rgb(196, 164, 226), sleeve2 = rgb(172, 138, 208) }),
    boy = like(KID, { sleeve = WHITE, sleeve2 = rgb(52, 108, 214) }),
    dobby = { hand = "brush", upper = rgb(44, 50, 60), lower = rgb(44, 50, 60), tip = rgb(44, 50, 60), neck = 0.50 },
  }
  --- Masse des Kopfs aus der Zeichnung r.art ableiten
  function DRV.measure(r)
    local a = r.art
    if a then
      r.s = 1.94 / a.size[2]                                    -- Meter je Bildpunkt
      r.head = { w = a.hf[4] * r.s, h = (a.hf[3] - a.hf[2]) * r.s }
      if r.head.w > 0.58 then local k = 0.58 / r.head.w; r.s = r.s * k; r.head.w, r.head.h = 0.58, r.head.h * k end
    end
  end
  for id, r in pairs(RIG) do
    r.id, r.neck, r.wide, r.art = id, r.neck or 0.72, r.wide or 1, ART[id]
    DRV.measure(r)
  end
  function DRV.rig(id) return RIG[id] end
  --- Weiteren Fahrer anmelden, siehe kart3d_skins.lua (r.id bleibt der Name der Grundfigur)
  function DRV.add(id, r) RIG[id] = r end
  --- Name des Bildes mit der Zeichnung oder nil
  function DRV.paint(id) local r = RIG[id] return r.id ~= "dobby" and (r.paint or id) or nil end

  -- ===== Kopf =====

  --- Halbe Breite des Kopfs bei Hoehe t (0 = Scheitel, 1 = Kinn), in Bildpunkten; gleiche Form wie im Werkzeug
  local function widthAt(a, t)
    local h, y = a.hf, a.hf[2] + t * (a.hf[3] - a.hf[2])
    local u, p
    if y < h[5] then u, p = (h[5] - y) / (h[5] - h[2]), a.form[1] else u, p = (y - h[5]) / (h[3] - h[5]), a.form[2] end
    return h[4] * max(0, 1 - max(0, min(1, u)) ^ p) ^ (1 / p)
  end

  --- Punkt auf dem Kopf: t = Hoehe, az = Winkel (0 = Gesicht, positiv = im Bild rechts), lift = Abstand zur Haut
  local function onHead(r, t, az, lift)
    local a = r.art
    local w, d = widthAt(a, t) * r.s, r.deep
    local y = (1 - t) * r.head.h
    local z = cos(az) * w * d
    local sn = r.snout
    if sn and abs(az) < 1.5 then
      local px, py = sin(az) * w / r.head.w, (t - sn[1]) / 0.26
      z = z + sn[3] * exp(-(px / sn[2]) ^ 2 * 2.2 - py * py * 1.2)
    end
    local x = -sin(az) * w
    lift = lift or 0
    return x + -sin(az) * lift, y + (0.5 - t) * lift, z + cos(az) * lift
  end

  --- Stelle der Zeichnung (Bildpunkte der Vorderansicht) auf dem Kopf
  local function atPixel(r, px, py, lift)
    local a = r.art
    local t = (py - a.hf[2]) / (a.hf[3] - a.hf[2])
    return onHead(r, t, math.asin(max(-0.98, min(0.98, (px - a.hf[1]) / (widthAt(a, t) * 0.94)))), lift)
  end

  local function headMesh(r, m)
    local n, rows = K.fine and 22 or 12, K.fine and 13 or 7
    K.grid(m, n, rows, function(i, k)
      local t, az = (1 - cos(pi * k / rows)) / 2, (i / n * 2 - 1) * pi
      t = max(0.002, min(0.998, t))
      local x, y, z = onHead(r, t, az)
      if k == 0 or k == rows then x, z = 0, 0 end
      return x, y, z, az / (2 * pi) + 0.5, max(0, min(1, (t - 0.015) / 0.965)) * 207 / 384
    end, function(k) return 0, r.head.h * 0.5, 0 end, r.lid or r.upper)
    return m
  end

  --- Ellipse auf der Haut des Gesichts, Mitte und halbe Achsen in Bildpunkten
  local function patch(r, m, px, py, a, b, lift, col, n)
    local c, p = m:vert(atPixel(r, px, py, lift)), {}
    for i = 1, n do local t = i * 2 * pi / n; p[i] = m:vert(atPixel(r, px + cos(t) * a, py + sin(t) * b, lift)) end
    for i = 1, n do m:face(0, r.head.h * 0.5, 0, col, c, p[i], p[i % n + 1]) end
  end
  --- Strich auf der Haut durch Bildpunkte { x, y, dicke }
  local function stroke(r, m, pts, lift, col)
    local q = {}
    for i, p in ipairs(pts) do local x, y, z = atPixel(r, p[1], p[2], lift); q[i] = { x, y, z, p[3] } end
    return K.tube(m, q, 4, col, col, col)
  end

  local HEAD = {}                       -- Zubehoer am Kopf je Fahrer, gehoert fest dazu
  DRV.TOOLS = { onHead = onHead, atPixel = atPixel, HEAD = HEAD }

  local function whiskers(r, m, y0)
    if not r.whisker or not K.fine then return end
    local a = r.art
    for s = -1, 1, 2 do
      for i = -1, 1 do
        local px = a.hf[1] + s * a.hf[4] * 0.72
        local x, y, z = atPixel(r, px, y0 + i * a.hf[4] * 0.13, 0.0)
        K.tube(m, { { x, y, z, 0.007 }, { x - s * 0.15, y + 0.012 - i * 0.03, z - 0.03, 0.006 }, { x - s * 0.29, y - i * 0.075 - 0.008, z - 0.09, 0.0025 } }, 3, r.whisker)
      end
    end
  end

  local function catFace(r, m, noseY, whiskY)
    local x, y, z = atPixel(r, r.art.hf[1], noseY, 0)
    local k = r.noseSize or 1
    K.ellipsoid(m, { x, y, z + 0.005, 0.050 * k, 0.034 * k, 0.034 * k }, seg(9), 5, r.nose)
    m.late = function() whiskers(r, m, whiskY) end      -- erst nach der Umrisslinie, sonst werden die duennen Haare schwarz
  end
  function HEAD.lola(r, m) catFace(r, m, 171, 200) end
  function HEAD.snuggles(r, m) catFace(r, m, 170, 198) end
  function HEAD.orange(r, m) catFace(r, m, 113, 130) end
  function HEAD.fox(r, m)
    catFace(r, m, 196, 210)
    -- Haarschopf und Backenfell
    for i, q in ipairs({ { -0.05, 0.09, 0.05 }, { 0.02, 0.13, 0.03 }, { 0.08, 0.08, 0.0 } }) do
      K.tube(m, { { q[1] * 0.5, r.head.h - 0.05, 0.06, 0.05 }, { q[1], r.head.h + q[2] * 0.5, 0.06 + q[3], 0.032 }, { q[1] * 1.7, r.head.h + q[2], 0.04 + q[3], 0.004 } }, 6, i == 2 and rgb(246, 124, 48) or r.upper)
    end
    for s = -1, 1, 2 do
      for i = 1, 2 do
        local t = 0.66 + i * 0.10
        local x, y, z = onHead(r, t, s * -1.45, -0.02)
        local tip = { x + s * (0.12 - i * 0.025), y - 0.03 - i * 0.03, z - 0.06 }
        local b = { { x, y + 0.075, z }, { x, y - 0.06, z + 0.07 }, { x, y - 0.05, z - 0.09 } }
        local col = rgb(255, 240, 222)
        local v = {}
        for q = 1, 3 do v[q] = m:vert(b[q][1], b[q][2], b[q][3]) end
        local e = m:vert(tip[1], tip[2], tip[3])
        for q = 1, 3 do m:face(x, y, z, col, v[q], v[q % 3 + 1], e) end
      end
    end
  end

  function HEAD.duck(r, m)
    -- Schnabel: breite Schaufel, oben heller, mit dunklem Spalt
    local x, y, z = atPixel(r, 134, 256, 0)
    local top, low = rgb(255, 174, 44), rgb(232, 128, 22)
    K.ellipsoid(m, { x, y - 0.045, z + 0.03, 0.145, 0.045, 0.15 }, seg(12), seg(6), low)
    K.ellipsoid(m, { x, y + 0.015, z + 0.05, 0.185, 0.062, 0.19 }, seg(14), seg(8), function(_, ny) return ny > -0.1 and top or low end)
    K.ellipsoid(m, { x, y + 0.055, z + 0.03, 0.085, 0.07, 0.10 }, seg(9), seg(6), rgb(255, 190, 70))
    for s = -1, 1, 2 do K.ellipsoid(m, { x + s * 0.04, y + 0.095, z + 0.105, 0.012, 0.012, 0.012 }, 5, 4, rgb(150, 82, 16)) end
    if r.crown then return r.crown(r, m) end
    -- Krone: gemalter Reif, dazu Buegel, Zacken mit Kugeln und das Kreuz
    local n, prof = seg(20), { { 0, 0.300, 1 }, { 0.10, 0.325, 0.80 }, { 0.20, 0.355, 0.55 }, { 0.255, 0.365, 0.40 } }
    local y0, rows = r.head.h - 0.085, #prof
    local id = {}
    for k, p in ipairs(prof) do
      id[k] = {}
      for i = 0, n do
        local az = (i / n * 2 - 1) * pi
        id[k][i] = K.uvert(m, -sin(az) * p[2], y0 + p[1], cos(az) * p[2] * 0.94, (352 + (az / (2 * pi) + 0.5) * 158 + 1) / 512, (208 + p[3] * 174) / 384)
      end
    end
    for k = 1, rows - 1 do for i = 0, n - 1 do m:face(0, y0 + 0.1, 0, GOLD, id[k][i], id[k][i + 1], id[k + 1][i + 1], id[k + 1][i]) end end
    K.ellipsoid(m, { 0, y0 + 0.20, 0, 0.30, 0.17, 0.28 }, seg(12), seg(7), rgb(170, 28, 60))
    for i = 0, 5 do
      local a = i * pi / 3
      local sx, sz = sin(a), cos(a) * 0.94
      K.tube(m, { { sx * 0.355, y0 + 0.22, sz * 0.355, 0.026 }, { sx * 0.40, y0 + 0.33, sz * 0.40, 0.024 }, { sx * 0.28, y0 + 0.44, sz * 0.28, 0.024 }, { sx * 0.06, y0 + 0.43, sz * 0.06, 0.024 } }, 5, GOLD)
      K.ellipsoid(m, { sx * 0.40, y0 + 0.35, sz * 0.40, 0.042, 0.042, 0.042 }, seg(7), 5, i % 2 == 0 and rgb(255, 232, 140) or rgb(226, 40, 70))
    end
    K.ellipsoid(m, { 0, y0 + 0.47, 0, 0.055, 0.055, 0.055 }, seg(8), 5, GOLD)
    m:box(-0.018, y0 + 0.50, -0.014, 0.018, y0 + 0.65, 0.014, GOLD, WHITE):box(-0.055, y0 + 0.56, -0.014, 0.055, y0 + 0.595, 0.014, GOLD, WHITE)
  end

  local function kidEars(r, m, py, px)
    for s = -1, 1, 2 do
      local x, y, z = onHead(r, (py - r.art.hf[2]) / (r.art.hf[3] - r.art.hf[2]), -s * pi / 2, 0)
      K.ellipsoid(m, { x + s * 0.02, y, z + 0.02, px, 0.095, 0.055 }, seg(8), 6, SKIN)
      K.ellipsoid(m, { x + s * 0.045, y, z + 0.045, px * 0.6, 0.055, 0.04 }, seg(6), 5, SKIN2)
    end
  end
  local function nub(r, m, px, py, k) local x, y, z = atPixel(r, px, py, 0); K.ellipsoid(m, { x, y, z, k, k * 0.8, k }, 6, 4, SKIN2) end

  function HEAD.baby(r, m)
    kidEars(r, m, 158, 0.055)
    nub(r, m, 100, 164, 0.026)
    -- Muetzenrand und Bommel
    local n, a, rim = seg(18), r.art, {}
    local t = 0.40
    for i = 0, n do local az = i * 2 * pi / n; local x, y, z = onHead(r, t + 0.06 * -cos(az), az, 0.012); rim[i + 1] = { x, y, z, 0.034 } end
    K.tube(m, rim, 5, function(k) return k % 2 == 0 and rgb(150, 208, 232) or rgb(176, 224, 242) end)
    local y = r.head.h + 0.075
    local b = { { 0, y, 0, 0.115 } }
    for i = 0, 6 do local q = i * 2.4; b[#b + 1] = { sin(q) * 0.085, y + cos(i * 1.9) * 0.07, cos(q) * 0.085, 0.062 } end
    K.balls(m, b, nil, function(i) return i % 3 == 0 and rgb(206, 232, 246) or WHITE end, 7)
  end

  function HEAD.girl(r, m)
    nub(r, m, 99, 166, 0.018)
    -- goldene Brille
    for s = -1, 1, 2 do
      local p = {}
      for i = 0, seg(14) do local q = i * 2 * pi / seg(14); local x, y, z = atPixel(r, 98 + s * 36 + cos(q) * 27, 145 + sin(q) * 27, 0.028); p[i + 1] = { x, y, z, 0.011 } end
      K.tube(m, p, 4, rgb(232, 184, 96))
    end
    stroke(r, m, { { 89, 141, 0.010 }, { 98, 137, 0.010 }, { 108, 141, 0.010 } }, 0.034, rgb(232, 184, 96))
    -- Haaransatz des Pferdeschwanzes
    local hair, hair2 = rgb(178, 130, 90), rgb(150, 104, 70)
    K.ellipsoid(m, { 0, r.head.h * 0.96, -0.26, 0.20, 0.15, 0.33 }, seg(10), 6, function(nx) return (floor(nx * 5) % 2 == 0) and hair or hair2 end)
    K.lathe(m, "z", 0, r.head.h * 0.97, -0.44, seg(8), { { 0.03, 0.10, rgb(196, 164, 226) }, { -0.05, 0.10, rgb(196, 164, 226) } }, hair, hair2)
    -- lose Straehnen rahmen das Gesicht
    for s = -1, 1, 2 do
      local x1, y1, z1 = onHead(r, 0.34, s * 1.22, -0.02)
      local x2, y2, z2 = onHead(r, 0.56, s * 1.20, 0.02)
      local x3, y3, z3 = onHead(r, 0.76, s * 1.18, 0.05)
      K.tube(m, { { x1, y1, z1, 0.02 }, { x2, y2, z2, 0.046 }, { x3, y3, z3, 0.044 }, { x3 - s * 0.01, y3 - 0.13, z3 + 0.01, 0.040 }, { x3 + s * 0.05, y3 - 0.21, z3 + 0.03, 0.005 } }, 6, function(_, i) return i % 3 == 0 and hair2 or i % 3 == 1 and rgb(202, 156, 112) or hair end)
    end
  end

  function HEAD.boy(r, m)
    nub(r, m, 101, 138, 0.020)
    kidEars(r, m, 136, 0.045)
    -- abstehende Haarbueschel
    local hair, hair2 = rgb(238, 200, 122), rgb(212, 166, 88)
    local function tuft(x, y, z, tx, ty, tz, w)
      K.tube(m, { { x, y, z, w }, { x + (tx - x) * 0.5, y + (ty - y) * 0.65, z + (tz - z) * 0.4, w * 0.8 }, { tx, ty, tz, 0.006 } }, 6, function(k, i) return i % 3 == 0 and hair2 or hair end)
    end
    local h = r.head.h
    tuft(0.02, h - 0.05, 0.02, -0.14, h + 0.13, -0.03, 0.085) tuft(0.04, h - 0.05, -0.06, 0.13, h + 0.15, -0.12, 0.075) tuft(-0.06, h - 0.06, -0.10, -0.05, h + 0.10, -0.26, 0.08)
    for s = -1, 1, 2 do local x, y, z = onHead(r, 0.40, s * 1.6, -0.03); tuft(x, y, z, x - s * 0.14, y - 0.06, z - 0.03, 0.08) end
  end

  local function pengBeak(r, m, px, py)
    local x, y, z = atPixel(r, px, py, 0)
    local top, low, k = rgb(255, 178, 52), rgb(226, 128, 30), r.beak
    for i, q in ipairs({ { 0.030, 0.105, 0.055, top }, { -0.040, 0.075, 0.035, low } }) do
      local v = { m:vert(x - q[2], y + q[1], z - 0.03), m:vert(x, y + q[1] + q[3], z - 0.02), m:vert(x + q[2], y + q[1], z - 0.03), m:vert(x, y + q[1] - q[3] * 0.4, z - 0.02) }
      local e = m:vert(x, y + q[1] - (i == 1 and 0.035 or 0), z + (i == 1 and k or k * 0.72))
      for j = 1, 4 do m:face(x, y + q[1], z, j > 2 and low or q[4], v[j], v[j % 4 + 1], e) end
    end
  end

  function HEAD.peng_m(r, m)
    pengBeak(r, m, 135, 122)
    -- Fliegerbrille auf der Stirn
    local BR, GL = r.strap or rgb(136, 90, 56), rgb(168, 224, 246)
    for s = -1, 1, 2 do
      local x, y, z = onHead(r, 0.13, s * 0.62, 0.02)
      local f = { -s * 0.40, 0.42, 0.80 }
      K.disc(m, x + f[1] * 0.02, y + f[2] * 0.02, z + f[3] * 0.02, f, 0.170, 0.125, BR, 14)
      K.disc(m, x + f[1] * 0.05, y + f[2] * 0.05, z + f[3] * 0.05, f, 0.150, 0.105, rgb(150, 156, 168), 14)
      K.disc(m, x + f[1] * 0.06, y + f[2] * 0.06, z + f[3] * 0.06, f, 0.122, 0.080, GL, 12)
      K.poly(m, x + f[1] * 0.068, y + f[2] * 0.068, z + f[3] * 0.068, f, { { -0.05, -0.05 }, { -0.01, -0.05 }, { 0.05, 0.05 }, { 0.01, 0.05 } }, WHITE)
      local p, n = {}, seg(14)
      local nx, ny, nz = f[1], f[2], f[3]
      for i = 0, n do local q = i * 2 * pi / n; p[i + 1] = { x + nz * cos(q) * 0.155 / 0.9, y + sin(q) * 0.115, z + nz * 0.05 - nx * cos(q) * 0.155 / 0.9 - ny * sin(q) * 0.05, 0.026 } end
      K.tube(m, p, 5, BR)
    end
  end

  function HEAD.peng_f(r, m)
    pengBeak(r, m, 131, 149)
    -- grosse rosa Schleife
    local P, P2 = rgb(248, 104, 148), rgb(214, 62, 112)
    local y = r.head.h + 0.035
    for s = -1, 1, 2 do
      K.ellipsoid(m, { s * 0.15, y + 0.02, 0.05, 0.13, 0.105, 0.075 }, seg(10), 6, function(nx) return nx * s < -0.4 and P2 or P end)
      K.ellipsoid(m, { s * 0.215, y + 0.07, 0.05, 0.075, 0.075, 0.06 }, seg(8), 5, P) K.ellipsoid(m, { s * 0.215, y - 0.03, 0.05, 0.07, 0.07, 0.06 }, seg(8), 5, P)
    end
    K.ellipsoid(m, { 0, y + 0.01, 0.07, 0.062, 0.070, 0.075 }, seg(8), 5, P2)
  end

  -- ===== Dobby: Saugroboter mit Elfenohren =====

  local LED = rgb(74, 220, 250)
  function HEAD.dobby(_, m)
    local W1, W2, G1 = rgb(244, 246, 250), rgb(214, 220, 230), rgb(74, 82, 96)
    local n = seg(28)
    K.lathe(m, "y", 0, 0, 0, n, {
      { 0.00, 0.50, G1 }, { 0.04, 0.60, function(i) return (i / n > 0.32 and i / n < 0.68) and W2 or G1 end }, { 0.20, 0.61, W1 }, { 0.265, 0.60, G1 }, { 0.285, 0.565, W1 }, { 0.31, 0.545, W1 } }, G1)
    return true
  end
  local function dobbyTop(r, m)
    local n = seg(28)
    local function ring(r0, r1, y, col)
      local a, b = {}, {}
      for i = 1, n do local t = i * 2 * pi / n; a[i], b[i] = m:vert(sin(t) * r0, y, cos(t) * r0), m:vert(sin(t) * r1, y, cos(t) * r1) end
      for i = 1, n do m:face(0, -1, 0, col, a[i], a[i % n + 1], b[i % n + 1], b[i]) end
    end
    G.FOLK.K.flat(m, 0, 0.311, 0, 0.545, 0.545, n, rgb(236, 239, 245))
    ring(0.30, 0.345, 0.314, r.led or LED) ring(0.505, 0.53, 0.314, rgb(120, 130, 146))
    -- die bunte Socke, seine Freiheit, haengt ueber den Rand
    local C = { rgb(226, 60, 60), rgb(250, 200, 60), rgb(70, 160, 210), rgb(250, 200, 60), rgb(226, 60, 60), rgb(250, 200, 60), rgb(70, 160, 210), rgb(250, 200, 60), rgb(226, 60, 60) }
    if r.sock then for i = 1, 9 do C[i] = r.sock[(i - 1) % #r.sock + 1] end end
    K.tube(m, { { 0.30, 0.335, -0.26, 0.075 }, { 0.33, 0.340, -0.31, 0.078 }, { 0.38, 0.335, -0.40, 0.075 }, { 0.42, 0.29, -0.49, 0.072 }, { 0.435, 0.21, -0.535, 0.070 }, { 0.445, 0.13, -0.55, 0.070 }, { 0.45, 0.07, -0.565, 0.074 }, { 0.49, 0.02, -0.60, 0.076 }, { 0.55, -0.01, -0.62, 0.066 }, { 0.60, -0.02, -0.63, 0.03 } }, seg(8), function(k) return C[k] end, C[1], C[9])
  end

  -- ===== Teile =====

  local PART = {}
  local NEW = G.M3.newMesh
  local THICK = 0.026                     -- Dicke der Umrisslinie am Kopf

  --- Kopf mit Zeichnung. Zubehoer bekommt seine Umrisslinie in einem eigenen Netz, sonst laege sie ueber dem Gesicht.
  function PART.head(r)
    local m = NEW()
    if r.id == "dobby" then HEAD.dobby(r, m) K.outline(m, 0.022) dobbyTop(r, m) return m end
    headMesh(r, m)
    K.outline(m, THICK)
    return m
  end
  function PART.gear(r)
    local make = r.gear or HEAD[r.id]
    if not make or r.id == "dobby" and not r.gear then return nil end
    local m = NEW()
    make(r, m)
    K.outline(m, 0.014)
    if m.late then m.late() end
    return m
  end

  --- Ohr, Gelenk an der Wurzel. s = 1: rechte Seite der Figur (im Bild links)
  local function ear(r, s)
    local m = NEW()
    if r.id == "dobby" then
      -- lange Elfenohren, stehen seitlich ab
      local S, S2 = rgb(250, 196, 160), rgb(236, 150, 124)
      local top = { { 0, 0.06 }, { 0.14, 0.17 }, { 0.30, 0.27 }, { 0.50, 0.30 } }
      local low = { { 0, -0.10 }, { 0.14, -0.10 }, { 0.28, 0.02 }, { 0.50, 0.30 } }
      local rings = {}
      for k = 1, 4 do
        local a, b = top[k], low[k]
        local cxx, cyy, h = (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, k == 4 and 0.012 or 0.05
        rings[k] = { { s * a[1], a[2], 0 }, { s * cxx, cyy, 0.018 }, { s * b[1], b[2], 0 }, { s * cxx, cyy, -h } }
      end
      K.skin(m, rings, function(_, i) return i <= 2 and S2 or S end, S, S, true)
      return K.outline(m, 0.018, true)
    end
    if not r.ears then return nil end
    local a, px = r.art, r.art.ear
    local box, n = a.earbox, #px
    local bx, by = (px[1][1] + px[n][1]) / 2, (px[1][2] + px[n][2]) / 2
    local front, back, mx, my = {}, {}, 0, 0
    for i, p in ipairs(px) do mx, my = mx + p[1] / n, my + p[2] / n end
    local function uv(p, rear)
      local u = 352 + (p[1] - box[1]) / (box[3] - box[1]) * 80 + (s < 0 and 80 or 0)
      return max(353, min(511, u)) / 512, (208 + (p[2] - box[2]) / (box[4] - box[2]) * 88 + (rear and 88 or 0)) / 384
    end
    local function put(p, z, rear)
      local u, v = uv(p, rear)
      return K.uvert(m, s * (bx - p[1]) * r.s, (by - p[2]) * r.s, z, u, v)
    end
    for i, p in ipairs(px) do
      local h = (by - p[2]) / (by - 2)                    -- Spitze neigt sich etwas nach vorn
      front[i], back[i] = put(p, 0.02 + 0.04 * h, false), put(p, 0.02 + 0.04 * h, true)
    end
    local c, d = put({ mx, my }, -0.015, false), put({ mx, by * 0.62 + my * 0.38 }, -0.30, true)      -- hinten koerperlich, nicht nur ein Blatt
    for i = 1, n do
      local j = i % n + 1
      m:face(s * (bx - mx) * r.s, (by - my) * r.s, -1, r.upper, c, front[i], front[j])
      m:face(s * (bx - mx) * r.s, (by - my) * r.s, 1, r.upper, d, back[i], back[j])
    end
    if K.fine then
      local q = {}
      for i, p in ipairs(px) do q[i] = { s * (bx - p[1]) * r.s, (by - p[2]) * r.s, 0.02 + 0.04 * (by - p[2]) / (by - 2), 0.014 } end
      for _, i in ipairs({ 1, n }) do q[i][3], q[i][4] = -0.05, 0.004 end          -- Enden verschwinden im Kopf
      K.tube(m, q, 4, INK)
    end
    return m
  end
  function PART.earR(r) return ear(r, 1) end
  function PART.earL(r) return ear(r, -1) end

  --- Rumpf mit Zeichnung, Nullpunkt Sitzflaeche
  local BODY = { { 0, 0.42 }, { 0.05, 0.62 }, { 0.14, 0.76 }, { 0.30, 0.88 }, { 0.50, 0.97 }, { 0.72, 1.0 }, { 0.90, 0.92 }, { 1, 0.70 } }
  function PART.torso(r)
    local m = NEW()
    if r.id == "dobby" then return m:box(-0.2, 0, -0.2, 0.2, 0.42, 0.2, rgb(60, 66, 78)) end
    local a = r.art
    local h = r.neck + 0.16
    local half = min(0.42, a.tb[4] * a.hf[4] / 107 * r.s * 1.02) * r.wide
    r.half = half
    local n, rows = seg(18), #BODY - 1
    local rings = {}
    for k = 0, rows do
      rings[k] = {}
      local t, w = BODY[k + 1][1], BODY[k + 1][2] * half
      for i = 0, n do
        local az = (i / n * 2 - 1) * pi
        rings[k][i] = K.uvert(m, -sin(az) * w, r.neck + 0.03 - t * h, cos(az) * w * 0.84, (az / (2 * pi) + 0.5) * 350 / 512 + 1 / 512, (208 + 1 + t * 174) / 384)
      end
    end
    for k = 0, rows - 1 do for i = 0, n - 1 do m:face(0, r.neck * 0.45, 0, r.upper, rings[k][i], rings[k][i + 1], rings[k + 1][i + 1], rings[k + 1][i]) end end
    K.outline(m, 0.022)
    return m
  end

  local STRIPES = { rgb(38, 178, 160), rgb(250, 128, 150) }
  --- Was am Hals sitzt: Halstuch, Schal, Halsband, Fliege, Kapuze
  function PART.collar(r)
    local m = NEW()
    local y, w = r.neck - 0.045, (r.half or 0.40) * 0.72
    local function ring(col, dy, thick, rr)
      local p, n = {}, seg(16)
      for i = 0, n do local q = i * 2 * pi / n; p[i + 1] = { -sin(q) * rr, y + dy, cos(q) * rr * 0.88, thick } end
      K.tube(m, p, seg(7), col)
    end
    if r.neckwear then return r.neckwear(r, m, ring, y, w) end
    if r.scarf then
      ring(r.scarf[1], 0, 0.060, w)
      -- Knoten hinten, Zipfel vorn auf der Brust
      K.ellipsoid(m, { 0, y, -w * 0.95 - 0.02, 0.075, 0.065, 0.06 }, seg(8), 5, r.scarf[2])
      local a, b, c = { -w * 0.85, y, w * 0.55 }, { w * 0.85, y, w * 0.55 }, { 0, y - 0.24, w * 1.12 }
      G.FOLK.K.sheet(m, r.scarf[1], r.scarf[2], a, { 0, y - 0.03, w * 1.08 }, c) G.FOLK.K.sheet(m, r.scarf[1], r.scarf[2], b, { 0, y - 0.03, w * 1.08 }, c)
      return K.outline(m, 0.014)
    elseif r.collar then
      ring(r.collar[1], 0.0, 0.040, w * 1.02)
      K.outline(m, 0.012)
      -- Schnalle hinten, Gloeckchen vorn
      m:box(-0.055, y - 0.05, -w * 0.90 - 0.060, 0.055, y + 0.05, -w * 0.90 - 0.036, r.collar[2]):box(-0.030, y - 0.025, -w * 0.90 - 0.066, 0.030, y + 0.025, -w * 0.90 - 0.058, r.collar[1])
      K.ellipsoid(m, { 0, y - 0.07, w * 0.95 + 0.03, 0.055, 0.055, 0.055 }, seg(8), 6, function(_, ny) return ny < -0.3 and GOLD2 or GOLD end)
      return m
    elseif r.id == "peng_f" then
      ring(function(k) return STRIPES[k // 2 % 2 + 1] end, 0.0, 0.070, w * 1.05)
      return K.outline(m, 0.014)
    elseif r.id == "peng_m" then
      local B, B2 = rgb(62, 142, 226), rgb(36, 98, 178)
      for s = -1, 1, 2 do
        local q = { { s * 0.02, y + 0.03 }, { s * 0.15, y + 0.085 }, { s * 0.15, y - 0.085 }, { s * 0.02, y - 0.03 } }
        local rings = { {}, {} }
        for i, p in ipairs(q) do rings[1][i], rings[2][i] = { p[1], p[2], w * 0.90 }, { p[1], p[2], w * 0.90 + 0.09 } end
        K.skin(m, rings, B2, B2, B)
      end
      K.ellipsoid(m, { 0, y, w * 0.90 + 0.07, 0.042, 0.05, 0.05 }, seg(8), 5, B2)
      return K.outline(m, 0.014)
    elseif r.id == "girl" then
      local T, T2 = rgb(112, 200, 188), rgb(78, 166, 158)
      ring(function(_, i) return i % 3 == 0 and T2 or T end, 0.01, 0.065, w * 0.98)
      K.ellipsoid(m, { 0, y - 0.10, -w * 0.78, 0.20, 0.16, 0.10 }, seg(10), 6, T2)            -- Kapuze
      return K.outline(m, 0.014)
    elseif r.id == "boy" then
      ring(WHITE, 0.0, 0.026, w * 0.80)
      return m
    end
    return nil
  end

  --- Haarstraehne des Pferdeschwanzes: drei lockige Bueschel nebeneinander, unten spitz
  local function strand(tip)
    local m = NEW()
    local hair = { rgb(178, 130, 90), rgb(206, 160, 116), rgb(154, 108, 74) }
    for i = -1, 1 do
      local x, k = i * 0.115, 1 - abs(i) * 0.12
      if tip then K.tube(m, { { x, 0, 0.04, 0.05 }, { x, 0.01 * i, -0.03, 0.155 * k }, { x * 1.2, 0.03, -0.12, 0.125 * k }, { x * 1.5, 0.08, -0.22, 0.050 }, { x * 1.2, 0.14, -0.28, 0.006 } }, seg(7), function(_, a) return hair[(a + i) % 3 + 1] end)
      else K.tube(m, { { x * 0.8, 0, 0.05, 0.05 }, { x, 0.012 * i, -0.02, 0.150 * k }, { x * 1.2, -0.02 * i, -0.12, 0.175 * k }, { x, 0, -0.23, 0.120 * k } }, seg(7), function(_, a) return hair[(a + i) % 3 + 1] end, hair[1], hair[1]) end
    end
    return K.outline(m, 0.014)
  end
  function PART.flapEnd(r) if r.id == "girl" then return strand(true) end end

  --- Flatterndes Ende am Tuch oder Schal, Gelenk am Knoten, haengt nach -z
  function PART.flap(r)
    local m = NEW()
    if r.flap then return r.flap(r, m) end
    if r.check and K.fine then
      -- Zipfel mit Karomuster, wird zum Ende hin breiter
      local V = {}
      for k = 0, 5 do V[k] = {} for i = 0, 3 do local w = 0.05 + k * 0.012; V[k][i] = { (i / 1.5 - 1) * w, 0.02 * sin(k * 1.4), -k * 0.066 } end end
      for k = 0, 4 do for i = 0, 2 do
        local c = r.scarf[(k + i) % 2 + 1]
        for side = -1, 1, 2 do
          local id = {}
          for q, p in ipairs({ V[k][i], V[k][i + 1], V[k + 1][i + 1], V[k + 1][i] }) do id[q] = m:vert(p[1], p[2] + side * 0.004, p[3]) end
          m:face(0, -side * 9, 0, c, id[1], id[2], id[3], id[4])
        end
      end end
      return m
    elseif r.scarf then
      local a, b = r.scarf[1], r.scarf[2]
      local S = G.FOLK.K.sheet
      S(m, a, b, { 0, 0.035, 0 }, { -0.085, 0.01, -0.15 }, { 0.085, 0.01, -0.15 })
      S(m, a, b, { -0.085, 0.01, -0.15 }, { 0.085, 0.01, -0.15 }, { 0.03, -0.01, -0.32 })
      if K.fine then K.tube(m, { { 0, 0.035, 0, 0.012 }, { -0.085, 0.01, -0.15, 0.012 }, { 0.03, -0.01, -0.32, 0.012 }, { 0.085, 0.01, -0.15, 0.012 }, { 0, 0.035, 0, 0.012 } }, 4, INK) end
      return m
    elseif r.id == "peng_f" and not r.skin then
      -- Schalstueck, vier davon haengen aneinander
      for i = 0, 1 do m:box(-0.075, -0.022, -0.055 * (i + 1), 0.075, 0.022, -0.055 * i, STRIPES[i + 1]) end
      return K.outline(m, 0.012)
    elseif r.id == "girl" then
      return strand(false)
    end
    return nil
  end

  -- Arme: Oberarm und Unterarm liegen laengs auf +z, die Hand sitzt am Ende des Unterarms
  DRV.UP, DRV.LOW = 0.29, 0.27
  function PART.upper(r)
    local m, L = NEW(), DRV.UP
    if r.hand == "brush" then return K.tube(m, { { 0, 0, 0, 0.034 }, { 0, 0, L, 0.034 } }, 6, r.upper, r.upper, r.upper) end
    if r.hand == "wing" or r.gloves then
      K.ellipsoid(m, { 0, 0, L * 0.48, 0.075, 0.135, L * 0.72 }, seg(10), seg(8), r.upper)
      if r.armlet then r.armlet(m, L) end                             -- was ein Kostuem um den Oberarm traegt
      return K.outline(m, 0.018)
    end
    local fur = r.sleeve or r.upper
    local w = r.sleeve and 0.112 or 0.105
    K.tube(m, { { 0, 0, -0.075, 0.055 }, { 0, 0, -0.03, w }, { 0, 0, 0.09, w }, { 0, 0, 0.18, w * 0.94 }, { 0, 0, L, w * 0.88 }, { 0, 0, L + 0.045, 0.05 } }, seg(9),
      function(k) return r.ring and (k == 2 or k == 4) and r.ring or r.sleeve and k >= 4 and r.sleeve2 or fur end, fur, fur)
    return K.outline(m, 0.018)
  end

  function PART.lower(r)
    local m, L, f = NEW(), DRV.LOW, r.tip
    if r.hand == "brush" then
      K.tube(m, { { 0, 0, 0, 0.034 }, { 0, 0, L - 0.05, 0.034 }, { 0, 0, L, 0.055 } }, 6, r.upper, r.upper, r.upper)
      for i = 0, 7 do
        local a = i * 2 * pi / 7
        K.tube(m, { { 0, 0, L, 0.013 }, { sin(a) * 0.055, cos(a) * 0.055, L + 0.10, 0.008 } }, 3, i % 2 == 0 and rgb(206, 220, 76) or rgb(150, 190, 60))
      end
      return m
    elseif r.gloves then
      -- Boxhandschuh mit weisser Manschette
      K.ellipsoid(m, { 0, 0, L * 0.30, 0.064, 0.105, L * 0.50 }, seg(10), seg(8), r.lower)
      r.gloves(m, L)
      return m
    elseif r.hand == "wing" then
      -- Fluegelspitze mit drei Federn, legt sich um den Lenkradkranz
      K.ellipsoid(m, { 0, 0, L * 0.45, 0.062, 0.125, L * 0.72 }, seg(10), seg(8), r.lower)
      if r.fan then
        -- Gefaecherte Federn, auch quer versetzt: sonst sieht der erhobene Fluegel von der Seite wie ein einzelner Finger aus
        for i = -1.5, 1.5 do
          local x = (i == -1.5 or i == 0.5) and 0.075 or -0.075
          K.tube(m, { { 0, i * 0.045, L * 0.72, 0.030 }, { x * 0.6, i * 0.080, L * 1.02, 0.044 }, { x, i * 0.112, L * 1.28, 0.034 }, { x * 1.1, i * 0.122, L * 1.38, 0.008 } }, seg(6), r.tip, r.tip, r.tip)
        end
      else
        for i = -1, 1 do K.ellipsoid(m, { 0, i * 0.062, L * 0.98, 0.040, 0.045, 0.10 }, seg(7), 5, i == 0 and r.lower or r.tip) end
      end
      if r.band then r.band(m, L) end
      return K.outline(m, 0.018)
    end
    local cuff = r.id == "girl"
    K.tube(m, { { 0, 0, -0.035, 0.06 }, { 0, 0, 0.0, 0.092 }, { 0, 0, L * 0.45, 0.090 }, { 0, 0, L * 0.82, cuff and 0.10 or 0.082 } }, seg(9),
      function(k) return r.ring and k == 2 and r.lower == r.upper and r.ring or r.lower end, r.lower, r.lower)
    if r.cuff then K.lathe(m, "z", 0, 0, L * 0.80, seg(9), { { -0.05, 0.100, r.cuff }, { 0.02, 0.100, r.cuff } }, r.cuff, r.cuff) end
    if r.hand == "paw" then
      -- runde Pfote mit Zehen und rosa Ballen
      K.ellipsoid(m, { 0, 0, L + 0.01, 0.115, 0.100, 0.110 }, seg(9), K.fine and 6 or 4, f)
      if K.fine then for i = -1, 1 do K.ellipsoid(m, { i * 0.062, -0.012 - abs(i) * 0.012, L + 0.085, 0.046, 0.052, 0.046 }, 6, 4, f) end end
      K.outline(m, 0.018)
      K.ellipsoid(m, { 0, -0.075, L + 0.02, 0.050, 0.035, 0.050 }, 7, 4, r.pad)
      for i = -1, 1, 2 do for q = 0, 0 do m:box(i * 0.031 - 0.005, -0.01, L + 0.126, i * 0.031 + 0.005, 0.045, L + 0.136, INK) end end
    elseif r.hand == "hoof" then
      -- Huf: nach vorn breiter, mit hellem Kronrand
      K.lathe(m, "z", 0, 0, L * 0.86, seg(10), { { -0.05, 0.088, r.pad }, { 0.0, 0.098, r.pad }, { 0.02, 0.094, f }, { 0.13, 0.122, f }, { 0.16, 0.104, f } }, f, f)
      K.outline(m, 0.018)
    else
      -- Kinderfaust mit vier Fingern und Daumen
      K.ellipsoid(m, { 0, 0, L + 0.01, 0.092, 0.082, 0.095 }, seg(9), K.fine and 6 or 4, f)
      for i = 0, K.fine and 3 or -1 do K.ellipsoid(m, { -0.060 + i * 0.040, -0.022, L + 0.080, 0.025, 0.046, 0.036 }, 6, 4, i % 2 == 0 and f or SKIN2) end
      K.outline(m, 0.015)
      if cuff then K.lathe(m, "z", 0, 0, L * 0.80, seg(9), { { -0.04, 0.098, r.sleeve2 }, { 0.03, 0.098, r.sleeve2 } }, r.sleeve2, r.sleeve2) end
    end
    return m
  end
  --- Daumen bzw. seitliche Zehe, liegt innen am Kranz
  function PART.thumb(r)
    if r.hand ~= "paw" and r.hand ~= "fist" then return nil end
    local m, f = NEW(), r.tip
    K.ellipsoid(m, { 0, 0, 0, 0.034, 0.040, 0.050 }, seg(7), 5, f)
    return K.outline(m, 0.013)
  end

  -- Schwanz: fuenf Glieder mit Gelenken, jedes laengs auf -z; das letzte ist die Spitze
  DRV.TAIL, DRV.LINK = 5, 0.20
  local function link(r, i)
    local t = r.tail
    if not t then return nil end
    local m, L = NEW(), DRV.LINK
    local bush = r.id == "fox" or r.bush
    local prof = r.taper or bush and { 0.55, 0.85, 1.05, 1.10, 0.95, 0.10 } or { 0.92, 0.96, 1.0, 1.02, 1.04, 0.45 }
    local w0, w1 = t[4] * prof[i], t[4] * prof[i + 1]
    local tip = i == DRV.TAIL
    local base, ring = tip and t[3] or t[1], tip and t[3] or t[2]
    if tip then
      K.tube(m, { { 0, 0, 0.05, w0 * 0.75 }, { 0, 0, 0.0, w0 }, { 0, 0, -L * 0.55, (w0 + w1) * 0.62 }, { 0, 0, -L * 0.95, w1 * 0.9 + 0.02 }, { 0, 0, -L * 1.12, 0.02 } }, seg(9), base, base, base)
    else
      K.tube(m, { { 0, 0, 0.05, w0 * 0.75 }, { 0, 0, 0.0, w0 }, { 0, 0, -L * 0.42, (w0 + w1) / 2 }, { 0, 0, -L * 0.95, w1 }, { 0, 0, -L - 0.05, w1 * 0.75 } }, seg(9), function(k) return not bush and (k == 3) and ring or base end, base, ring)
    end
    if r.spikes then                                                  -- Zacken auf dem Dinoschwanz
      K.tube(m, { { 0, w0 * 0.7, -L * 0.45, w0 * 0.55 }, { 0, w0 + 0.12 * (w0 / t[4] + 0.3), -L * 0.62, 0.004 } }, seg(6), r.spikes, r.spikes)
    end
    return K.outline(m, 0.018)
  end
  for i = 1, DRV.TAIL do PART["tail" .. i] = function(r) return link(r, i) end end

  --- Kleiner Buerzel von Ente und Pinguinen
  function PART.stub(r)
    if r.hand ~= "wing" and not r.gloves or r.noStub then return nil end
    local m = NEW()
    for i = -1, 1 do K.tube(m, { { i * 0.03, 0, 0.04, 0.06 }, { i * 0.06, 0.03, -0.07, 0.05 }, { i * 0.10, 0.11 - abs(i) * 0.04, -0.18, 0.012 } }, 6, i == 0 and r.upper or r.tip) end
    return K.outline(m, 0.014)
  end

  --- Umhang aus drei Bahnen, die aneinander haengen, laengs auf -z und zu den Schultern hin gewoelbt
  DRV.CAPE = 0.23
  --- Umhang mit eigener Zeichnung (r.capeArt): Sie liegt im Bild dort, wo andere Figuren ihre Ohren haben (352,208 bis 512,384).
  local function paintedCape(r, i)
    local m, L, n = NEW(), DRV.CAPE, seg(8)
    local w0, w1 = 0.30 + (i - 1) * 0.075, 0.30 + i * 0.075
    for side = -1, 1, 2 do
      local id = {}
      for k = 0, 1 do
        id[k] = {}
        for c = 0, n do
          local u = c / n * 2 - 1
          local x, y, z = u * (k == 0 and w0 or w1), -u * u * 0.10 + side * 0.006, -k * L
          id[k][c] = side > 0 and K.uvert(m, x, y, z, (354 + c / n * 156) / 512, (210 + (i - 1 + k) / 3 * 172) / 384) or m:vert(x, y, z)
        end
      end
      for c = 0, n - 1 do m:face(0, -side * 9, 0, r.cape[2], id[0][c], id[0][c + 1], id[1][c + 1], id[1][c]) end
    end
    return m
  end
  local function cape(r, i)
    if not r.cape then return nil end
    if r.capeArt then return paintedCape(r, i) end
    local m, L, n = NEW(), DRV.CAPE, seg(6)
    local w0, w1 = 0.26 + (i - 1) * 0.085, 0.26 + i * 0.085
    local rows = (i == 3 and r.cape[3]) and { { 0, w0 }, { -L * 0.72, w0 + (w1 - w0) * 0.72 }, { -L, w1 } } or { { 0, w0 }, { -L, w1 } }
    for side = -1, 1, 2 do
      local id = {}
      for k, q in ipairs(rows) do
        id[k] = {}
        for c = 0, n do local u = c / n * 2 - 1; id[k][c] = m:vert(u * q[2], -u * u * 0.10 + 0.012 * cos(u * 9) + side * 0.006, q[1]) end
      end
      for k = 1, #rows - 1 do for c = 0, n - 1 do
        local col = (k == 2 or r.cape[3] and (c == 0 or c == n - 1) and K.fine) and r.cape[3] or side > 0 and (c % 2 == 0 and r.cape[1] or K.tint(r.cape[1], -0.10)) or r.cape[2]
        m:face(0, -side * 9, 0, col, id[k][c], id[k][c + 1], id[k + 1][c + 1], id[k + 1][c])
      end end
    end
    return m
  end
  for i = 1, 3 do PART["cape" .. i] = function(r) return cape(r, i) end end

  --- Zubehoer, das fest am Rumpf sitzt
  --- Visier am Helm, dreht sich um die Bolzen an den Seiten
  function PART.visor(r) if r.visor then return r.visor(r, NEW()) end end
  function PART.extra(r) if r.extra then return r.extra(r, NEW()) end end

  --- Glashelm: Ring mit Glanzlichtern, von beiden Seiten sichtbar. pose() dreht ihn zur Kamera.
  function PART.bubble(r)
    if not r.bubble then return nil end
    local m = NEW()
    local function arc(r0, r1, a0, a1, n, col)
      for side = -1, 1, 2 do
        local a, b = {}, {}
        for i = 0, n do local t = a0 + (a1 - a0) * i / n; a[i], b[i] = m:vert(sin(t) * r0, cos(t) * r0, side * 0.003), m:vert(sin(t) * r1, cos(t) * r1, side * 0.003) end
        for i = 0, n - 1 do m:face(0, 0, -side * 9, col, a[i], a[i + 1], b[i + 1], b[i]) end
      end
    end
    arc(0.70, 0.725, 0, 2 * pi, seg(36), r.bubble)
    arc(0.60, 0.645, 0.70, 1.15, 5, WHITE) arc(0.60, 0.64, 0.42, 0.52, 2, WHITE) arc(0.62, 0.645, 3.7, 4.2, 5, r.bubble)
    return m
  end

  -- Augen: Lider zu, froehliche Boegen und Spiralen beim Dreher. Liegen ueber den gemalten Augen.
  local function eyes(r, m, draw)
    local e = r.art and r.art.eyes
    if not e then return nil end
    for s = -1, 1, 2 do draw(s < 0 and e[1] or e[2], e[3], e[4], e[5], s) end
    return m
  end
  function PART.shut(r)
    local m = NEW()
    return eyes(r, m, function(x, y, a, b)
      patch(r, m, x, y, a * 1.10, b * 1.10, 0.016, r.lid, 12)
      stroke(r, m, { { x - a * 0.9, y + b * 0.10, 0.010 }, { x - a * 0.4, y + b * 0.38, 0.013 }, { x + a * 0.4, y + b * 0.38, 0.013 }, { x + a * 0.9, y + b * 0.10, 0.010 } }, 0.022, INK)
    end)
  end
  function PART.happy(r)
    local m = NEW()
    return eyes(r, m, function(x, y, a, b)
      patch(r, m, x, y, a * 1.10, b * 1.10, 0.016, r.lid, 12)
      stroke(r, m, { { x - a * 0.9, y + b * 0.30, 0.012 }, { x - a * 0.45, y - b * 0.22, 0.016 }, { x + a * 0.45, y - b * 0.22, 0.016 }, { x + a * 0.9, y + b * 0.30, 0.012 } }, 0.022, INK)
    end)
  end
  function PART.dizzy(r)
    local m = NEW()
    return eyes(r, m, function(x, y, a, b, s)
      patch(r, m, x, y, a * 1.12, b * 1.12, 0.016, INK, 12) patch(r, m, x, y, a, b, 0.021, WHITE, 12)
      local p, k = {}, 14
      for i = 0, k do local q, w = i / k * 4.4 * pi * s, 0.10 + 0.72 * i / k; p[i + 1] = { x + cos(q) * a * w, y + sin(q) * b * w, 0.0085 } end
      stroke(r, m, p, 0.030, INK)
    end)
  end

  --- Sternchen, die nach einem Dreher um den Kopf kreisen
  function PART.star()
    local m = NEW()
    for s = -1, 1, 2 do K.star(m, 0, 0, s * 0.02, { 0, 0, s }, 0.13, GOLD) end
    return K.outline(m, 0.020)
  end

  -- Dobbys Kulleraugen: Augapfel und Pupille getrennt, die Pupille wandert
  function PART.ball(r)
    if r.id ~= "dobby" then return nil end
    local m = NEW()
    K.ellipsoid(m, { 0, 0, 0, 0.205, 0.205, 0.205 }, seg(16), seg(11), function(nx, ny, nz) return ny < -0.5 and rgb(206, 216, 232) or WHITE end)
    return K.outline(m, 0.022)
  end
  function PART.pupil(r)
    if r.id ~= "dobby" then return nil end
    local m = NEW()
    K.spot(m, { 0, 0, 0, 0.205, 0.205, 0.205 }, 0, 0, 0.40, 0.40, 1.02, BLACK, 12) K.spot(m, { 0, 0, 0, 0.205, 0.205, 0.205 }, 0.16, 0.18, 0.11, 0.11, 1.045, WHITE, 8)
    return m
  end

  DRV.TOOLS.PART = PART
  DRV.PARTS = {}
  for name in pairs(PART) do DRV.PARTS[#DRV.PARTS + 1] = name end
  table.sort(DRV.PARTS)
  -- der Rumpf legt die Breite fest, nach der sich der Kragen richtet
  table.sort(DRV.PARTS, function(a, b) if (a == "torso") ~= (b == "torso") then return a == "torso" end return a < b end)

  --- Traegt dieses Teil die Zeichnung?
  local PAINTED = { head = true, torso = true, earL = true, earR = true, gear = true }
  function DRV.painted(id, name) local base = RIG[id].id return base ~= "dobby" and (PAINTED[name] and (name ~= "gear" or base == "duck") or RIG[id].capeArt and name:sub(1, 4) == "cape" or RIG[id].skirt and name == "extra") or false end

  -- Flauschfell (nur Grafikeinheit, siehe render/gpu_particles.lua): Laenge in Metern je Teil. Fell haben die bemalten Flaechen und
  -- die einfarbigen in den Farben von Arm und Schwanz. Kleidung, Schnabel, Nase und Ballen bleiben glatt, Kinder und Dobby auch.
  local HAIR = { head = 0.060, torso = 0.058, earL = 0.034, earR = 0.034, tail1 = 0.085, tail2 = 0.085, tail3 = 0.085, tail4 = 0.085, upper = 0.040, lower = 0.032, thumb = 0.018 }
  local PLUME = { duck = 0.55, owl = 0.75, peng_m = 0.45, peng_f = 0.45, unicorn = 0.5 }      -- Gefieder und Ponyfell liegen an
  local BALD = { baby = true, girl = true, boy = true, dobby = true }
  function DRV.fur(mesh, id, name)
    local r, long = RIG[id], HAIR[name]
    if not long or BALD[r.id] then return end
    local base = RIG[r.id] or r
    if name == "torso" and r ~= base then return end                                  -- der Rumpf eines Kostuems ist Stoff
    local cols = {}
    if name ~= "head" and name ~= "torso" then
      local t = base.tail or {}
      for _, c in pairs({ base.upper, base.lower, base.tip, base.ring or base.upper, t[1], t[2], t[3] }) do if type(c) == "number" then cols[#cols + 1] = c end end
    end
    r3d.mesh_fur(mesh, long * (PLUME[r.id] or 1), name == "head" or name:sub(1, 3) == "ear", table.unpack(cols))
  end

  -- In der einfachen Fassung stecken Teile, die sich nicht gegeneinander bewegen, in einem Mesh. Das spart Rechenzeit je Bild.
  local INTO = { collar = "torso", gear = "head", tail2 = "tail1", tail4 = "tail3", thumb = "lower" }
  local WITH = { torso = "collar", head = "gear", tail1 = "tail2", tail3 = "tail4" }
  local CURL = 0.34
  function DRV.build(id, name)
    local r = RIG[id]
    if K.fine then return PART[name](r) end
    if INTO[name] then return nil end
    local m, more = PART[name](r), WITH[name]
    if m and more then
      -- keine Lage aus dem Vorrat: hier kann gerade ein Standbild entstehen, das seine Lagen noch braucht
      local c, s = cos(CURL), sin(CURL)
      K.join(m, PART[more](r), more:sub(1, 4) == "tail" and { 1, 0, 0, 0, c, -s, 0, s, c, 0, 0, -DRV.LINK } or nil, DRV.painted(id, more))
    end
    return m
  end

  -- ===== Bewegung =====

  local on, frame, point, aim = K.on, K.frame, K.point, K.aim
  local function mix(a, b, t) return a + (b - a) * t end

  --- Arm mit zwei Gelenken von der Schulter zum Griff. out: Ellbogen nach aussen
  local function armTo(place, s, ax, ay, az, bx, by, bz, out, drop)
    local U, L = DRV.UP, DRV.LOW
    local dx, dy, dz = bx - ax, by - ay, bz - az
    local d = max(0.08, sqrt(dx * dx + dy * dy + dz * dz))
    if d > U + L - 0.01 then local k = (U + L - 0.01) / d; bx, by, bz, d = ax + dx * k, ay + dy * k, az + dz * k, U + L - 0.01; dx, dy, dz = bx - ax, by - ay, bz - az end
    local along = (U * U - L * L + d * d) / (2 * d)
    local side = sqrt(max(0, U * U - along * along))
    -- Richtung des Ellbogens, senkrecht zur Strecke
    local ex, ey, ez = s * out, -drop, -0.25
    local q = (ex * dx + ey * dy + ez * dz) / (d * d)
    ex, ey, ez = ex - dx * q, ey - dy * q, ez - dz * q
    local l = max(0.001, sqrt(ex * ex + ey * ey + ez * ez))
    local mx, my, mz = ax + dx * along / d + ex / l * side, ay + dy * along / d + ey / l * side, az + dz * along / d + ez / l * side
    place(s < 0 and "upper" or "upper", aim(ax, ay, az, mx, my, mz))
    return aim(mx, my, mz, bx, by, bz)
  end

  --- o: steer, now, speed (0..1), lean, nod, look, tilt, cheer (0..1), scare (0..1), dizzy, air, far, seed, drift, visor (1 = zu)
  --- seat: Lage der Sitzflaeche; wheel: Lage des Lenkrads mit Radius o.rim. place(teil, lage)
  function DRV.pose(id, o, seat, wheel, place)
    local r = RIG[id]
    id = r.id
    local now, sp, cheer, scare = o.now, o.speed or 0, o.cheer or 0, o.scare or 0
    local air, steer = o.air and 1 or 0, o.steer or 0
    local seed = o.seed or 0
    local quick = now + seed * 1.7
    -- Atmen, Huepfen vor Freude, Ducken vor Schreck
    local up = cheer * 0.10 * abs(sin(quick * 9)) + air * 0.05 - scare * 0.07 + sin(quick * 2.4) * 0.006
    local lean = (o.lean or 0) + cheer * 0.10 * sin(quick * 9)
    local torso = on(seat, 0, up, 0, steer * 0.10, 0.04 + (o.nod or 0) * 0.5 + sp * 0.05, lean)
    place("torso", torso)
    if not o.far then place("collar", torso) end

    -- Kopf: schaut in die Kurve, wackelt, sieht sich ab und zu um, schuettelt sich nach dem Dreher
    local idle = sin(quick * 0.7) * sin(quick * 0.31)
    local look = (o.look or 0) + steer * 0.34 + (idle > 0.72 and (idle - 0.72) * 2.2 or 0) * (1 - sp * 0.6)
    local tilt = (o.tilt or 0) + lean * -0.5 + cheer * sin(quick * 9 + 0.6) * 0.16 + sin(quick * 1.3) * 0.02
    local nod = (o.nod or 0) * 0.9 - cheer * 0.18 - air * 0.14 + scare * 0.20
    if r.headbang then nod = nod + cheer * 0.42 * sin(quick * 11) end                  -- Headbangen
    if o.dizzy then look, tilt, nod = sin(quick * 7) * 0.30, cos(quick * 7) * 0.26, sin(quick * 14) * 0.08 end
    if scare > 0.3 then look = look + sin(now * 46) * 0.05 * scare end
    local head = on(torso, 0, r.neck - 0.035, 0.01, look, nod, tilt)
    place("head", head)
    if not o.far then place("gear", head) end
    if r.visor then
      -- offen steht es wie ein Dach ueber der Stirn, im Turbo klappt es zu und federt kurz nach
      local open = 1 - (o.visor or 0)
      place("visor", on(head, 0, r.visorAt - open * 0.015, -open * 0.05, 0, -0.98 * open, 0))
    end

    if id == "dobby" then
      -- Augen kullern der Lenkung nach und huepfen in den Kurven
      for s = -1, 1, 2 do
        local hop = 0.012 * sin(now * 17 + s) * sp + cheer * 0.06 * abs(sin(quick * 9 + s))
        local eye = on(head, s * 0.215, 0.49 + hop, 0.13)
        place("ball", eye)
        local a, b = (s < 0 and -0.20 or 0.15) + steer * 0.55, (s < 0 and 0.22 or -0.16) - air * 0.3
        if o.dizzy then a, b = sin(now * 15 + s) * 0.6, cos(now * 15 + s) * 0.6 end
        place("pupil", K.mul(eye, frame(0, 0, 0, a, -b, 0)))
        local flap = sin(quick * (4 + sp * 9) + s) * (0.05 + sp * 0.10 + air * 0.35) + cheer * 0.3 * sin(quick * 14)
        place(s > 0 and "earR" or "earL", on(head, s * 0.56, 0.24, 0.02, s * (0.25 + sp * 0.45), 0, s * (0.10 + flap + air * 0.35)))
      end
    elseif r.ears then
      local a, k = r.art, r.s
      local px = a.ear
      local bx, by = (px[1][1] + px[#px][1]) / 2, (px[1][2] + px[#px][2]) / 2
      -- Ohren: legen sich bei Tempo und Schreck an, zucken, flattern in der Luft
      local back = (sp * 0.22 + scare * 0.75 + (o.drift or 0) * 0.10) * (r.stiff or 1)
      for s = -1, 1, 2 do
        local tw = (quick * 0.9 + s * 1.3) % 4.1 < 0.22 and sin(now * 38) * 0.22 or 0
        local flap = air * sin(now * 24 + s) * 0.24 + sp * sin(now * 31 + s * 2) * 0.03
        place(s > 0 and "earR" or "earL", on(head, s * (a.hf[1] - bx) * k * 0.97, (a.hf[3] - by) * k - 0.02, 0.02, s * 0.50, -back - flap, s * -(tw + scare * 0.35 + back * 0.25)))
      end
    end

    if o.dizzy and o.stars then                                       -- im Rennen zeichnet renderer2d.lua die Sterne
      local top = id == "dobby" and 0.86 or r.head.h + (id == "duck" and 0.62 or 0.16)
      for i = 1, 4 do
        local a = now * 5.5 + i * pi / 2
        place("star", on(head, sin(a) * 0.52, top + sin(now * 9 + i * 2) * 0.05, cos(a) * 0.52, now * 6 + i, 0, 0.2))
      end
    end
    if not o.far then
      if o.dizzy then place("dizzy", head)
      elseif cheer > 0.45 then place("happy", head)
      elseif (quick + 2.7) % 3.3 < 0.13 or (quick % 11.0 < 0.10) or scare > 0.8 then place("shut", head) end
    end

    -- Arme: an den Kranz, hoch zum Jubeln, wild rudernd beim Dreher
    local rim, sw = o.rim or 0.235, (r.half or 0.40) * 0.80
    if id == "dobby" then sw = 0.55 end
    for s = -1, 1, 2 do
      local ax, ay, az = point(torso, s * sw, r.neck - (id == "dobby" and -0.10 or 0.17), 0.05)
      local gx, gy, gz = point(wheel, s * rim * 0.95, rim * 0.25, -0.03)
      local h = o.hold and s == o.hold and 1 or 0                         -- diese Hand wirft gerade etwas
      local wave = max(cheer, h, o.dizzy and 1 or 0)
      if wave > 0.01 then
        local ph = quick * 13 + s * 1.2
        local wx, wy, wz = point(torso, s * (sw + 0.24 + sin(ph) * 0.09), r.neck + 0.30 + cos(ph) * 0.08, 0.16)
        if o.dizzy then wx, wy, wz = point(torso, s * (sw + 0.30) + cos(quick * 15 + s * 2) * 0.14, r.neck + 0.08 + sin(quick * 15 + s * 2) * 0.28, 0.12) end
        gx, gy, gz = mix(gx, wx, wave), mix(gy, wy, wave), mix(gz, wz, wave)
      end
      if o.grip then gx, gy, gz = o.grip(s, torso) end                     -- steht neben dem Kart (kart3d_repair.lua)
      local f = armTo(place, s, ax, ay, az, gx, gy, gz, 1.0, 0.55)
      place("lower", f)
      if not o.far then place("thumb", on(f, -s * 0.085, 0.035, DRV.LOW + 0.03, -s * 0.3, 0, 0)) end
    end

    -- Schwanz: schwingt nach, wedelt vor Freude, straeubt sich in der Luft
    local wag = 0.16 + cheer * 0.40 + sp * 0.05
    if r.tail then
      local f = on(torso, r.swish and 0.20 or 0.10, 0.06, -(r.half or 0.4) * 0.74, r.swish or 0.35, 0, 0)      -- swish: zur Seite, damit man den Ruecken lesen kann
      for i = 1, DRV.TAIL do
        local curl = (i == 1 and 0.55 or 0.36) - sp * 0.10 + air * 0.10
        local a = sin(quick * (2.6 + cheer * 9) - i * 0.75) * wag - steer * 0.10 + 0.10
        local fixed = o.far and i % 2 == 0                               -- steckt schon im Glied davor
        f = K.mul(f, frame(0, 0, i == 1 and 0 or -DRV.LINK, fixed and 0 or a, fixed and CURL or curl, 0))
        if not fixed then place("tail" .. i, f) end
      end
    elseif r.hand == "wing" or r.gloves then
      place("stub", on(torso, 0, 0.20, -(r.half or 0.4) * 0.80, sin(quick * (3 + cheer * 14)) * (0.10 + cheer * 0.35), 0, 0))
    end

    if r.extra then place("extra", torso) end
    if r.bubble then
      local x, y, z = point(head, 0, r.head.h * 0.56, 0)
      local e = o.eye
      place("bubble", e and aim(x, y, z, e[1], e[2], e[3]) or frame(x, y, z, 0, 0, 0))
    end

    -- Tuecher, Schal und Haare im Fahrtwind
    local wind = 0.25 + sp * 0.75
    local function flutter(k) return sin(now * (7 + sp * 13) - k * 0.9) * (0.10 + sp * 0.16) end
    if r.cape then
      local f = on(torso, 0, r.neck + 0.02, -(r.half or 0.4) * 0.72, steer * -0.12, -0.05, 0)          -- erst ueber die Sitzlehne, dann faellt er
      for i = 1, 3 do
        f = K.mul(f, frame(0, 0, i == 1 and 0 or -DRV.CAPE, flutter(i) * 0.35, (i == 2 and -mix(1.15, 0.05, wind) or i == 3 and 0.12 or 0) + flutter(i + 1.5) * (i == 1 and 0.3 or 1.1), flutter(i + 0.7) * 0.5))
        place("cape" .. i, f)
      end
    end
    if r.scarf then
      for s = -1, 1, 2 do
        local z = -(r.half or 0.4) * 0.70 - 0.05
        place("flap", on(torso, s * 0.03, r.neck - (r.check and -0.02 or 0.05), z - (r.check and 0.08 or 0), s * -0.42 + flutter(s), -mix(1.15, 0.05, wind) + flutter(s + 2), s * 0.35))
      end
    elseif r.stream or id == "peng_f" and not r.skin then
      local f = on(torso, r.stream and 0.24 or 0.13, r.neck - 0.05, -(r.half or 0.4) * (r.stream and 0.55 or 0.78), r.stream and -0.75 or -0.12, -mix(1.35, 0.25, wind), 0)
      for i = 1, 4 do f = K.mul(f, frame(0, 0, i == 1 and 0 or -0.115, flutter(i) * 0.7, flutter(i + 1.5) * 1.2, 0)); place("flap", f) end
    elseif id == "girl" then
      local f = on(head, 0.05, r.head.h * 0.94, -0.54, 0.20 - steer * 0.25, -mix(1.30, 0.75, wind), 0)
      for i = 1, 4 do f = K.mul(f, frame(0, 0, i == 1 and 0 or -0.19, flutter(i) * 0.6 - steer * 0.10, (i == 2 and -0.22 or i == 4 and 0.25 or 0.03) + flutter(i + 2) * 0.4, 0)); place(i == 4 and "flapEnd" or "flap", f) end
    end
  end
end
