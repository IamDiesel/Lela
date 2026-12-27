-- Figuren am Schnurrstrand (Strecke 12) fuer render/folk.lua
return function(G)
  local sin, cos, pi, abs = math.sin, math.cos, math.pi, math.abs
  local C, F = G.C, G.FOLK
  local K, M = F.K, F.mesh
  local FUR, DARK, WHITE, PINK, TEAL = K.FUR, K.DARK, K.WHITE, K.PINK, K.TEAL
  local rgb = gfx.rgb
  local SHADE = rgb(206, 176, 122)       -- Schatten auf hellem Sand

  -- ===== Teile =====

  M.party_ginger = function(new) return K.head(new, FUR.ginger, "happy", "party", TEAL) end
  M.party_grey   = function(new) return K.head(new, FUR.grey, "happy", "party", C.pink) end
  M.party_white  = function(new) return K.head(new, FUR.white, "happy", "party", C.red) end
  M.straw_grey   = function(new) return K.head(new, FUR.grey, "happy", "straw") end
  M.icecap_white = function(new) return K.head(new, FUR.white, "happy", "paper", C.pink) end
  for name in pairs({ ginger = 1, grey = 1, white = 1 }) do M["lei_" .. name] = function(new) return K.flat(K.body(new, FUR[name], "lei"), 0, 0.012, 0, 0.24, 0.17, 10, SHADE) end end
  M.trunks_ginger = function(new) return K.flat(K.body(new, FUR.ginger, TEAL), 0, 0.012, 0, 0.24, 0.17, 10, SHADE) end
  M.trunks_grey   = function(new) return K.flat(K.body(new, FUR.grey, C.pink), 0, 0.012, 0, 0.24, 0.17, 10, SHADE) end

  --- Badetuch, liegende Katze (Kopf bei x < 0), Limo und Schirm. Breite rund 1.15, Hoehe 1
  local function lounger(new, f, ca, cb)
    local m = new()
    for i = 0, 6 do
      local x0 = -0.58 + i * 0.155
      m:box(x0, 0.0, -0.20, x0 + 0.155, 0.022, 0.24, (i % 2 == 0) and ca or cb)
    end
    m:limb(-0.24, 0.10, 0, 0.080, 0.02, 0.105, 0, 0.108, f.a, 9):limb(0.02, 0.105, 0, 0.108, 0.24, 0.095, 0, 0.080, f.b, 9, nil, f.a)
    m:ball(0.02, 0.155, 0, 0.085, 8, 4, f.belly, 0.7, 1.0)
    for _, s in ipairs({ -1, 1 }) do
      m:limb(0.23, 0.09, s * 0.05, 0.045, 0.345, 0.060, s * 0.075, 0.034, f.a, 5)
      m:ball(0.375, 0.095, s * 0.08, 0.042, 6, 4, f.belly, 1.4, 0.9):ball(0.402, 0.105, s * 0.08, 0.024, 4, 3, PINK)
      m:limb(-0.20, 0.14, s * 0.06, 0.036, -0.34, 0.090, s * 0.155, 0.030, f.a, 5)
    end
    m:prism(7, -0.52, 0.17, 0.02, 0.030, 0.145, 0.040, C.orange, rgb(255, 214, 130)):limb(-0.52, 0.12, 0.17, 0.007, -0.485, 0.225, 0.17, 0.007, C.red, 3)
    m:limb(0.13, 0.0, -0.16, 0.013, 0.05, 0.96, -0.10, 0.011, WHITE, 5)
    K.canopy(m, 0.05, -0.10, 10, { { 0.0, 1.0 }, { 0.22, 0.95 }, { 0.38, 0.84 }, { 0.47, 0.70 } }, ca, cb)
    return m:ball(0.05, 1.01, -0.10, 0.026, 5, 3, C.gold)
  end
  M.lounge_ginger = function(new) return lounger(new, FUR.ginger, C.red, WHITE) end
  M.lounge_white  = function(new) return lounger(new, FUR.white, TEAL, rgb(255, 240, 206)) end
  M.lounge_grey   = function(new) return lounger(new, FUR.grey, C.gold, C.pink) end

  --- Liegestuhl mit Opa Katz und seiner Zeitung, Blick nach +z
  function M.deckchair(new)
    local f, wood, blue, m = FUR.grey, K.WOOD, rgb(66, 132, 226), new()
    K.flat(m, 0, 0.012, 0, 0.36, 0.52, 10, SHADE)
    for _, s in ipairs({ -1, 1 }) do
      m:limb(s * 0.25, 0.0, 0.42, 0.022, s * 0.25, 0.80, -0.46, 0.022, wood, 4):limb(s * 0.25, 0.0, -0.40, 0.022, s * 0.25, 0.42, 0.30, 0.022, wood, 4)
    end
    local P = { { 0.36, 0.40 }, { 0.22, 0.14 }, { 0.26, -0.08 }, { 0.50, -0.26 }, { 0.78, -0.44 } }
    for i = 1, #P - 1 do
      local p, q = P[i], P[i + 1]
      for s = 0, 4 do
        local x0, x1, col = -0.24 + s * 0.096, -0.144 + s * 0.096, (s % 2 == 0) and blue or WHITE
        K.sheet(m, col, col, { x0, p[1], p[2] }, { x1, p[1], p[2] }, { x1, q[1], q[2] }, { x0, q[1], q[2] })
      end
    end
    m:ball(0, 0.42, -0.06, 0.20, 10, 6, function(k, i) return (i >= 9 or i <= 1 or k == 1) and f.belly or f.a end, 0.95, 1.05)
    for _, s in ipairs({ -1, 1 }) do
      m:limb(s * 0.10, 0.36, 0.08, 0.075, s * 0.11, 0.42, 0.36, 0.050, f.a, 6):ball(s * 0.11, 0.455, 0.40, 0.066, 7, 4, f.belly, 1.25, 0.8)
      m:ball(s * 0.11, 0.455, 0.448, 0.030, 4, 3, PINK):limb(s * 0.17, 0.54, -0.08, 0.046, s * 0.15, 0.58, 0.17, 0.040, f.a, 5, nil, f.belly)
    end
    m:box(-0.17, 0.50, 0.185, 0.0, 0.72, 0.195, rgb(250, 246, 232)):box(0.0, 0.50, 0.185, 0.17, 0.72, 0.195, rgb(236, 230, 214))
    for k = 0, 3 do m:box(-0.145, 0.535 + k * 0.04, 0.195, -0.02, 0.547 + k * 0.04, 0.198, rgb(120, 116, 122)) end
    return m:box(0.02, 0.60, 0.195, 0.145, 0.69, 0.198, C.pink)
  end

  function M.sandcastle(new)
    local a, b, d, gate = K.SAND, rgb(228, 190, 118), rgb(206, 166, 98), rgb(120, 84, 52)
    local m = new():prism(12, 0, 0, 0, 0.66, 0.075, 0.54, K.stripes(b, d), a)
    m:box(-0.36, 0.07, -0.16, 0.36, 0.36, 0.16, a, b)
    for i = 0, 4 do m:box(-0.35 + i * 0.155, 0.36, 0.06, -0.27 + i * 0.155, 0.43, 0.16, a, b) end
    local function tower(x, z, r, h, flag)
      m:prism(10, x, z, 0.06, r * 1.12, h, r, K.stripes(a, b), d):prism(10, x, z, h, r * 1.16, h + 0.035, r * 1.16, d, b)
      for i = 0, 4 do local t = i * 2 * pi / 5; local tx, tz = x + cos(t) * r * 0.95, z + sin(t) * r * 0.95; m:box(tx - 0.03, h + 0.03, tz - 0.03, tx + 0.03, h + 0.10, tz + 0.03, a, b) end
      if flag then m:limb(x, h, z, 0.009, x, h + 0.33, z, 0.009, WHITE, 3); K.sheet(m, C.red, C.red, { x, h + 0.33, z }, { x, h + 0.20, z }, { x + 0.19, h + 0.265, z }) end
      K.disc(m, x, h * 0.70, z + r * 1.08, 0.030, 6, gate)
    end
    tower(-0.42, 0.04, 0.125, 0.50); tower(0.42, 0.04, 0.125, 0.50); tower(0, -0.10, 0.165, 0.66, true)
    K.disc(m, 0, 0.20, 0.166, 0.085, 10, gate); m:box(-0.085, 0.07, 0.160, 0.085, 0.20, 0.167, gate)
    m:prism(8, 0.40, 0.44, 0.02, 0.060, 0.17, 0.085, C.pink, rgb(236, 200, 130)):hoop(0.40, 0.17, 0.44, 0.080, 0.007, "z", 8, WHITE)
    return m:limb(-0.34, 0.05, 0.46, 0.012, -0.20, 0.19, 0.42, 0.012, TEAL, 4):box(-0.42, 0.02, 0.42, -0.32, 0.055, 0.52, TEAL)
  end

  --- Buddler: Po in der Luft, Nase im Sandhaufen bei +x
  function M.digger(new)
    local f, sand, sand2 = FUR.ginger, K.SAND, rgb(226, 190, 122)
    local m = new():prism(10, 0.46, 0, 0, 0.34, 0.30, 0.04, K.stripes(sand, sand2), sand)
    m:ball(-0.16, 0.40, 0, 0.30, 10, 7, function(k) return (k >= 6) and f.belly or (((k + 1) % 3 == 0) and f.b or f.a) end, 0.92, 0.86)
    m:limb(0.0, 0.36, 0, 0.21, 0.24, 0.24, 0, 0.13, f.a, 8)
    for _, s in ipairs({ -1, 1 }) do
      m:limb(-0.22, 0.24, s * 0.16, 0.10, -0.20, 0.06, s * 0.17, 0.07, f.a, 6):ball(-0.14, 0.055, s * 0.18, 0.082, 7, 3, f.belly, 0.7, 0.8)
    end
    return m
  end

  --- Bude mit Markise, Tresen und Dach; Front nach +z, Breite 1, Hoehe rund 0.72 (darueber der Aufbau)
  local function stand(new, ca, cb, wall, inner)
    local m = new():box(-0.45, 0, -0.26, 0.45, 0.31, 0.24, wall)
    for k = 0, 8, 2 do m:box(-0.45 + k * 0.1, 0.0, 0.24, -0.35 + k * 0.1, 0.30, 0.246, cb) end
    m:box(-0.49, 0.31, -0.28, 0.49, 0.355, 0.32, WHITE, rgb(236, 238, 246))
    m:box(-0.45, 0.355, -0.26, 0.45, 0.63, -0.22, inner):box(-0.45, 0.355, -0.22, -0.39, 0.63, 0.20, cb):box(0.39, 0.355, -0.22, 0.45, 0.63, 0.20, cb)
    local n, w = 8, 1.02 / 8
    for i = 0, n - 1 do
      local x0, x1, col = -0.51 + i * w, -0.51 + (i + 1) * w, (i % 2 == 0) and ca or WHITE
      m:face((x0 + x1) / 2, 0, -0.1, col, m:vert(x0, 0.76, -0.28), m:vert(x1, 0.76, -0.28), m:vert(x1, 0.62, 0.40), m:vert(x0, 0.62, 0.40))
      K.sheet(m, col, col, { x0, 0.62, 0.40 }, { x1, 0.62, 0.40 }, { x1 - w * 0.15, 0.545, 0.41 }, { x0 + w * 0.15, 0.545, 0.41 })
    end
    m:box(-0.51, 0.62, -0.28, 0.51, 0.755, -0.27, ca)
    for _, s in ipairs({ -1, 1 }) do K.sheet(m, ca, ca, { s * 0.51, 0.76, -0.28 }, { s * 0.51, 0.62, 0.40 }, { s * 0.51, 0.62, -0.28 }) end
    return m
  end
  function M.icestand(new)
    local m = stand(new, C.pink, rgb(255, 214, 230), C.pink, rgb(96, 82, 128))
    m:box(-0.27, 0.10, 0.246, 0.27, 0.225, 0.262, C.gold, C.red)
    local a, b = rgb(232, 180, 96), rgb(206, 148, 66)
    m:limb(0, 0.72, 0, 0.012, 0, 0.92, 0, 0.115, a, 9, b, b)
    for k, c in ipairs({ rgb(255, 170, 200), rgb(182, 238, 196), rgb(255, 244, 214) }) do
      m:ball((k == 3) and 0 or (k * 2 - 3) * 0.085, (k == 3) and 1.12 or 0.99, 0, 0.105, 9, 6, c)
    end
    m:ball(0, 1.235, 0, 0.032, 6, 4, C.red)
    for k = 0, 2 do m:limb(0.16 + k * 0.08, 0.36, 0.20, 0.006, 0.16 + k * 0.08, 0.43, 0.20, 0.025, a, 5):ball(0.16 + k * 0.08, 0.45, 0.20, 0.032, 6, 4, ({ C.pink, TEAL, C.gold })[k + 1]) end
    return m
  end
  function M.friesstand(new)
    local m = stand(new, C.red, rgb(255, 232, 150), C.red, rgb(104, 62, 50))
    m:box(-0.33, 0.10, 0.246, 0.33, 0.225, 0.262, WHITE, C.gold)
    for k = 0, 4 do m:box(-0.27 + k * 0.12, 0.145, 0.262, -0.20 + k * 0.12, 0.18, 0.266, C.red) end
    -- grosse Pommestuete auf dem Tresen
    m:prism(4, -0.26, 0.16, 0.355, 0.075, 0.47, 0.115, C.red)
    for i = 0, 8 do local x = -0.33 + (i % 3) * 0.07; local z = 0.11 + (i // 3) * 0.05; m:box(x - 0.014, 0.42, z - 0.014, x + 0.014, 0.52 + (i * 7 % 5) * 0.012, z + 0.014, rgb(255, 214, 76), rgb(255, 236, 150)) end
    return m
  end
  --- Moewe mit geklauter Fritte, sitzt auf der Pommesbude
  function M.thiefgull(new)
    local w, g = WHITE, rgb(182, 194, 212)
    local m = new():ball(0, 0.20, 0, 0.13, 9, 6, function(k) return (k <= 2) and g or w end, 0.85, 1.7)
    m:limb(0, 0.24, 0.12, 0.07, 0, 0.36, 0.19, 0.055, w, 6):ball(0, 0.40, 0.20, 0.080, 8, 5, w)
    m:limb(0, 0.39, 0.26, 0.028, 0, 0.365, 0.40, 0.008, C.orange, 5):box(-0.012, 0.29, 0.355, 0.012, 0.45, 0.379, rgb(255, 214, 76))
    for _, s in ipairs({ -1, 1 }) do
      m:limb(s * 0.05, 0.12, 0.02, 0.012, s * 0.05, 0, 0.03, 0.012, C.orange, 3):limb(s * 0.12, 0.24, 0.02, 0.05, s * 0.09, 0.20, -0.30, 0.012, g, 4)
      m:box(s * 0.066 - 0.012, 0.405, 0.245, s * 0.066 + 0.012, 0.435, 0.268, DARK)
      m:limb(s * 0.085, 0.462, 0.23, 0.010, s * 0.035, 0.445, 0.27, 0.010, DARK, 3)
    end
    return m
  end

  function M.surfer(new)
    local f, m = FUR.black, new()
    for _, q in ipairs({ { -0.62, -0.30, 0.02, 0.17 }, { -0.30, 0.30, 0.17, 0.17 }, { 0.30, 0.62, 0.17, 0.02 } }) do
      m:limb(q[1], 0.09, 0, q[3], q[2], 0.09, 0, q[4], C.gold, 8)
    end
    local v = m.v
    for i = 2, #v, 3 do v[i] = 0.09 + (v[i] - 0.09) * 0.22 end          -- Brett: ein flach gedruecktes Rohr
    m:box(-0.52, 0.118, -0.018, 0.52, 0.130, 0.018, C.red)
    m:limb(-0.20, 0.13, 0, 0.05, -0.09, 0.36, 0, 0.065, f.a, 6):limb(0.20, 0.13, 0, 0.05, 0.09, 0.36, 0, 0.065, f.a, 6)
    m:ball(-0.21, 0.15, 0.03, 0.055, 6, 3, f.belly, 0.6, 1.3):ball(0.21, 0.15, 0.03, 0.055, 6, 3, f.belly, 0.6, 1.3)
    m:ball(0, 0.50, 0, 0.155, 10, 6, function(_, i) return (i >= 9 or i <= 1) and f.belly or f.a end, 1.25, 0.88)
    return m
  end
  function M.wave(new)          -- Welle unter dem Surfer
    local m, a, b = new(), TEAL, rgb(30, 150, 176)
    local P = { { -0.95, 0.06 }, { -0.5, 0.0 }, { 0.0, 0.05 }, { 0.5, 0.18 }, { 0.95, 0.05 } }
    for i = 1, 4 do
      local p, q = P[i], P[i + 1]
      K.sheet(m, a, a, { p[1], p[2], -0.10 }, { q[1], q[2], -0.10 }, { q[1], -0.45, 0.42 }, { p[1], -0.45, 0.42 })
      K.sheet(m, b, b, { p[1], p[2], -0.10 }, { q[1], q[2], -0.10 }, { q[1], -0.45, -0.42 }, { p[1], -0.45, -0.42 })
    end
    for i, x in ipairs({ -0.85, -0.66, 0.5, 0.68, 0.86 }) do m:ball(x, (i > 2) and 0.14 or 0.05, -0.08, 0.09, 6, 4, WHITE, 0.8) end
    return m
  end

  function M.flamingo(new)
    local a, b, d = rgb(255, 120, 176), rgb(255, 156, 200), rgb(226, 84, 146)
    local m, n = new(), 12
    for i = 0, n - 1 do
      local u, v = i * 2 * pi / n, (i + 1) * 2 * pi / n
      m:limb(cos(u) * 0.33, 0.15, sin(u) * 0.33, 0.13, cos(v) * 0.33, 0.15, sin(v) * 0.33, 0.13, (i % 2 == 0) and a or b, 7)
    end
    m:limb(-0.33, 0.18, 0, 0.085, -0.52, 0.46, 0, 0.060, a, 7):limb(-0.52, 0.46, 0, 0.060, -0.36, 0.72, 0, 0.052, b, 7):limb(-0.36, 0.72, 0, 0.052, -0.42, 0.88, 0, 0.055, a, 7)
    m:ball(-0.46, 0.92, 0, 0.085, 8, 5, a):limb(-0.53, 0.91, 0, 0.040, -0.64, 0.83, 0, 0.012, DARK, 5)
    for _, s in ipairs({ -1, 1 }) do m:ball(-0.49, 0.945, s * 0.070, 0.020, 4, 3, DARK) end
    m:ball(0.40, 0.30, 0, 0.09, 6, 4, d, 0.9, 1.5)
    return K.flat(m, 0, 0.05, 0, 0.62, 0.56, 12, rgb(150, 236, 240))
  end

  --- Totempfahl mit Katzengesicht, Front nach +z
  function M.tiki(new)
    local a, b, d = rgb(178, 118, 68), rgb(152, 96, 52), rgb(112, 66, 38)
    local m = new():prism(8, 0, 0, 0, 0.215, 0.235, 0.205, K.stripes(a, b)):prism(8, 0, 0, 0.235, 0.225, 0.80, 0.215, K.stripes(a, b), a)
    for k, c in ipairs({ C.red, C.gold, TEAL }) do m:prism(8, 0, 0, 0.025 + (k - 1) * 0.07, 0.222, 0.070 + (k - 1) * 0.07, 0.222, c) end
    for _, s in ipairs({ -1, 1 }) do
      m:prism(4, s * 0.145, 0, 0.79, 0.085, 1.0, 0, d); K.sheet(m, C.orange, C.orange, { s * 0.145 - 0.035, 0.81, 0.062 }, { s * 0.145 + 0.035, 0.81, 0.062 }, { s * 0.145, 0.93, 0.03 })
      m:ball(s * 0.095, 0.62, 0.175, 0.078, 8, 5, WHITE, 1.1, 0.7):box(s * 0.095 - 0.020, 0.575, 0.215, s * 0.095 + 0.020, 0.665, 0.238, DARK)
      m:limb(s * 0.185, 0.755, 0.17, 0.024, s * 0.025, 0.700, 0.225, 0.024, d, 4)
    end
    m:box(-0.030, 0.515, 0.20, 0.030, 0.555, 0.245, C.red):box(-0.145, 0.33, 0.185, 0.145, 0.465, 0.222, rgb(90, 28, 40))
    for k = 0, 4 do
      local x = -0.112 + k * 0.056
      K.sheet(m, WHITE, WHITE, { x - 0.026, 0.465, 0.226 }, { x + 0.026, 0.465, 0.226 }, { x, 0.408, 0.226 }); K.sheet(m, WHITE, WHITE, { x - 0.026, 0.33, 0.226 }, { x + 0.026, 0.33, 0.226 }, { x, 0.387, 0.226 })
    end
    return m
  end

  function M.lighthouse(new)
    local r, w, g = C.red, WHITE, rgb(150, 154, 168)
    local m = new():prism(12, 0, 0, 0, 0.20, 0.05, 0.175, g, g)
    for k = 0, 4 do
      local y0, y1 = 0.05 + k * 0.144, 0.05 + (k + 1) * 0.144
      m:prism(12, 0, 0, y0, 0.150 - k * 0.013, y1, 0.137 - k * 0.013, (k % 2 == 0) and r or w)
    end
    m:prism(12, 0, 0, 0.77, 0.125, 0.79, 0.125, DARK, g):prism(8, 0, 0, 0.79, 0.070, 0.90, 0.070, rgb(255, 244, 170)):prism(10, 0, 0, 0.90, 0.098, 0.975, 0.012, r, r, DARK):ball(0, 0.985, 0, 0.016, 5, 3, C.gold)
    for i = 0, 7 do local t = i * pi / 4; m:limb(cos(t) * 0.118, 0.79, sin(t) * 0.118, 0.004, cos(t) * 0.118, 0.835, sin(t) * 0.118, 0.004, w, 3) end
    m:hoop(0, 0.835, 0, 0.118, 0.004, "y", 12, w):box(-0.030, 0.05, 0.13, 0.030, 0.14, 0.158, K.WOOD2)
    for k = 1, 3 do m:box(-0.014, 0.10 + k * 0.17, 0.09, 0.014, 0.14 + k * 0.17, 0.146 - k * 0.013, DARK) end
    return m
  end

  function M.scoop(new)          -- Riesenschaufel, steckt im Klo
    local a, b, d = TEAL, rgb(40, 172, 182), rgb(24, 128, 142)
    local m = new():prism(10, 0, 0, 0, 0.36, 0.10, 0.10, K.stripes(K.SAND, rgb(228, 190, 118)), K.SAND)
    m:box(-0.21, 0.03, -0.03, 0.21, 0.52, 0.0, a, b)
    for k = 0, 4 do m:box(-0.155 + k * 0.072, 0.12, 0.0, -0.133 + k * 0.072, 0.44, 0.006, d); m:box(-0.155 + k * 0.072, 0.12, -0.036, -0.133 + k * 0.072, 0.44, -0.030, d) end
    m:box(-0.235, 0.03, -0.03, -0.205, 0.50, 0.075, b):box(0.205, 0.03, -0.03, 0.235, 0.50, 0.075, b):box(-0.235, 0.50, -0.03, 0.235, 0.535, 0.075, b)
    return m:limb(0, 0.53, -0.01, 0.042, 0, 0.96, -0.03, 0.036, a, 7, nil, b):ball(0, 0.96, -0.03, 0.045, 7, 4, b)
  end
  function M.heap(new)          -- ja, genau das
    local a, b = rgb(134, 84, 48), rgb(112, 66, 38)
    local m = new():prism(12, 0, 0, 0, 0.62, 0.36, 0.20, K.stripes(K.SAND, rgb(230, 192, 122)), K.SAND)
    for k, q in ipairs({ { 0.42, 0.215 }, { 0.565, 0.165 }, { 0.69, 0.115 } }) do m:ball((k % 2 == 0) and 0.02 or -0.01, q[1], 0, q[2], 10, 5, (k % 2 == 0) and b or a, 0.55) end
    return m:limb(0, 0.72, 0, 0.07, 0.035, 0.86, 0, 0.012, a, 6)
  end
  function M.surfboards(new)
    local m = new()
    for k, c in ipairs({ { C.red, WHITE }, { TEAL, C.gold }, { C.gold, C.pink } }) do
      local x, r0 = -0.62 + k * 0.31, #m.v
      local m2 = m
      for _, q in ipairs({ { 0, 0.30, 0.08, 0.15, c[1] }, { 0.30, 0.68, 0.15, 0.14, c[1] }, { 0.68, 1.0, 0.14, 0.01, c[2] } }) do m2:limb(x, q[1], 0, q[3], x + 0.03, q[2], -0.02, q[4], q[5], 8) end
      local v = m.v
      for i = r0 + 3, #v, 3 do v[i] = v[i] * 0.22 + (k - 2) * 0.03 end
      m:box(x - 0.012, 0.10, 0.0, x + 0.012, 0.70, 0.045 + (k - 2) * 0.03, c[2])
    end
    return K.flat(m, 0, 0.012, 0, 0.55, 0.2, 10, SHADE)
  end

  local function leaf(m, a, len, w, up, droop, col, col2)          -- Blatt mit Mittelrippe
    local dx, dz = cos(a), sin(a)
    local P = { { 0.02, 0.02, 0.2 }, { len * 0.5, up, 1 }, { len, up - droop, 0 } }
    for i = 1, 2 do
      local p, q = P[i], P[i + 1]
      for _, s in ipairs({ -1, 1 }) do
        local function at(r, e) return { dx * r[1] - dz * s * w * r[3] * e, r[2] - w * 0.4 * r[3] * e, dz * r[1] + dx * s * w * r[3] * e } end
        if q[3] == 0 then K.sheet(m, (s == 1) and col or col2, col2, at(p, 0), at(q, 0), at(p, 1)) else K.sheet(m, (s == 1) and col or col2, col2, at(p, 0), at(q, 0), at(q, 1), at(p, 1)) end
      end
    end
  end
  K.leaf = leaf
  function M.fern(new)
    local m = new()
    for k = 0, 8 do leaf(m, k * 2 * pi / 9 + (k % 2) * 0.2, (k % 2 == 0) and 0.95 or 0.65, 0.10, (k % 2 == 0) and 0.55 or 0.85, (k % 2 == 0) and 0.42 or 0.15, rgb(62, 172, 72), rgb(38, 128, 56)) end
    return m
  end
  function M.hibiscus(new)
    local g1, g2 = rgb(56, 150, 66), rgb(38, 118, 54)
    local m = new():ball(0, 0.34, 0, 0.46, 9, 5, function(k, i) return ((i + k) % 2 == 0) and g1 or g2 end, 0.80, 0.95)
    for i, q in ipairs({ { 0.10, 0.62, 0.30 }, { -0.28, 0.50, 0.28 }, { 0.34, 0.38, 0.28 }, { 0.0, 0.70, -0.10 }, { -0.36, 0.40, -0.24 }, { 0.30, 0.55, -0.26 }, { -0.05, 0.36, 0.43 } }) do
      local l = math.sqrt(q[1] ^ 2 + q[3] ^ 2 + (q[2] - 0.3) ^ 2)
      m:ball(q[1], q[2], q[3], 0.095, 5, 3, ({ C.pink, C.red, C.orange })[i % 3 + 1], 0.8):ball(q[1] + q[1] / l * 0.07, q[2] + (q[2] - 0.3) / l * 0.07, q[3] + q[3] / l * 0.07, 0.036, 4, 3, C.gold)
    end
    return m
  end

  -- ===== Figuren =====

  F.add("danceA", { draw = K.stander("ginger", "lei_ginger", "party_ginger"), k = 0.95 })
  F.add("danceB", { draw = K.stander("grey", "lei_grey", "party_grey"), k = 0.95 })
  F.add("danceC", { draw = K.stander("white", "lei_white", "party_white"), k = 0.95 })
  F.add("volleyA", { draw = K.stander("ginger", "trunks_ginger", "open_ginger", true), k = 1.05 })
  F.add("volleyB", { draw = K.stander("grey", "trunks_grey", "open_grey", true), k = 1.05 })

  local function sunner(fur, face)
    return { face = "track", k = 0.96, draw = function(p, now, ph, look)
      p("lounge_" .. fur)
      p(face .. "_" .. fur, -0.325, 0.075, 0, look * 0.7, -0.25, sin(now * 1.3 + ph) * 0.10, 0.86)
      p("tail_" .. fur, 0.30, 0.07, -0.06, -1.2 + sin(now * 1.7 + ph) * 0.35, 0, 0, 0.8)
    end }
  end
  F.add("sunA", sunner("ginger", "shades")); F.add("sunB", sunner("white", "happy")); F.add("sunC", sunner("grey", "shades"))
  F.add("deck", { face = "track", turn = 0.5, draw = function(p, now, ph, look)
    p("deckchair"); p("straw_grey", 0, 0.57, -0.16, look * 0.6, 0.06 * sin(now * 1.1 + ph), 0, 1.15)
  end })
  F.add("castle", { face = "track", k = 1.25, draw = function(p) p("sandcastle") end })
  F.add("dig", { face = "track", draw = function(p, now, ph)
    local w = sin(now * 13 + ph) * 0.07
    p("digger", 0, 0, 0, w); p("happy_ginger", 0.34, 0.20, 0.05, 0.9 + w * 2, 0, 0, 1.05)
    for s = -1, 1, 2 do p("arm_ginger", 0.26, 0.26, s * 0.15, 1.2, -0.9 + s * sin(now * 13 + ph) * 0.7, 0, 1.2) end
    p("tail_ginger", -0.38, 0.52, 0, pi / 2 + sin(now * 6 + ph) * 0.4, 0, 0, 1.2)
  end })
  F.add("icestand", { face = "track", k = 0.80, draw = function(p, now, ph, look)
    p("icestand"); p("icecap_white", -0.12, 0.34, -0.02, look * 0.7, 0, sin(now * 2 + ph) * 0.12, 0.72)
    p("arm_white", 0.02, 0.45, -0.02, 0, 0, 2.4 + sin(now * 5) * 0.4, 0.72)
  end })
  F.add("friesstand", { face = "track", k = 0.80, draw = function(p, now, ph, look)
    p("friesstand"); p("grim_ginger", 0.10, 0.34, -0.02, look * 0.7, 0, sin(now * 2 + ph) * 0.08, 0.72)
    p("thiefgull", -0.05, 0.70, -0.04, 1.2 + sin(now * 0.8) * 0.5, 0.08 * sin(now * 7), 0, 1.0)
  end })
  F.add("surfer", { sway = 1, draw = function(p, now, ph, look, wild, f)
    p("wave"); p("surfer", 0, 0.05, 0, 0.35)
    p("shades_black", 0, 0.72, 0, look * 0.5, 0, 0, 0.95)
    for s = -1, 1, 2 do p("arm_black", s * 0.14, 0.64, 0, 0, 0, s * (1.6 + sin(now * 3 + ph) * 0.3), 1.0) end
    p("tail_black", 0, 0.40, -0.10, sin(now * 3) * 0.5)
  end, k = 0.85, still = true })
  F.add("flamingo", { sway = 1, still = true, k = 0.95, draw = function(p, now, ph, look)
    p("flamingo", 0, 0, 0, 0.5); K.sitter(p, "white", "happy", 0.02, 0.16, 0, 0.62, now, ph, look)
  end })
  local function simple(name, art) art = art or {}; art.face = art.face or "track"; art.draw = art.draw or function(p) p(name) end; F.add(name, art) end
  K.simple = simple
  simple("tiki", { k = 1.02 }); simple("lighthouse"); simple("scoop"); simple("heap"); simple("surfboards")
  simple("fern", { k = 1.05 }); simple("hibiscus", { k = 1.1 })

  for key, name in pairs({ conga = "danceA", s12DanceB = "danceB", s12DanceC = "danceC", s12VolleyA = "volleyA", s12VolleyB = "volleyB", s12Digger = "dig",
    s12SunA = "sunA", s12SunB = "sunB", s12SunC = "sunC", s12Deck = "deck", s12Castle = "castle", s12Ice = "icestand", s12Fries = "friesstand", s12Surfer = "surfer",
    s12Flamingo = "flamingo", s12Tiki = "tiki", s12Lighthouse = "lighthouse", s12Scoop = "scoop", s12Heap = "heap", s12Boards = "surfboards",
    s12Fern = "fern", s12Hibiscus = "hibiscus" }) do F.map[key] = name end
end
