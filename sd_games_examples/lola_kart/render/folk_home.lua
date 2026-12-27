-- Figuren und Kulisse fuer Wohnzimmer (5), Ausflug (6) und Supermarkt (7), siehe render/folk.lua
return function(G)
  local sin, cos, pi = math.sin, math.cos, math.pi
  local C, F = G.C, G.FOLK
  local K, M = F.K, F.mesh
  local FUR, DARK, WHITE, PINK, TEAL, WOOD, WOOD2 = K.FUR, K.DARK, K.WHITE, K.PINK, K.TEAL, K.WOOD, K.WOOD2
  local rgb = gfx.rgb
  local BLUE, GREEN, YELLOW, RED = rgb(58, 128, 236), rgb(66, 168, 72), rgb(252, 204, 56), rgb(226, 48, 58)
  local GREY, STEEL = rgb(120, 126, 142), rgb(196, 204, 218)
  local simple = K.simple

  -- ===== Wohnzimmer =====

  local function balloon(col, shine)
    return function(new)
      local m = new():ball(0, 0.70, 0, 0.25, 9, 6, function(k, i) return (k <= 2 and i <= 2) and shine or col end, 1.12)
      m:prism(5, 0, 0, 0.385, 0.045, 0.425, 0.012, col)
      return m:limb(0, 0.40, 0, 0.008, 0.04, 0.24, 0, 0.008, DARK, 3):limb(0.04, 0.24, 0, 0.008, -0.03, 0.10, 0, 0.008, DARK, 3):limb(-0.03, 0.10, 0, 0.008, 0.02, 0, 0, 0.006, DARK, 3)
    end
  end
  for key, c in pairs({ R = { RED, rgb(255, 150, 150) }, B = { BLUE, rgb(160, 206, 255) }, Y = { YELLOW, rgb(255, 244, 180) } }) do
    M["balloon" .. key] = balloon(c[1], c[2])
    F.add("balloon" .. key, { sway = 1, draw = function(p, now, ph) p("balloon" .. key, 0, 0, 0, now * 0.6 + ph, 0, sin(now * 1.6 + ph) * 0.05) end })
    F.map["z5Balloon" .. key] = "balloon" .. key
  end

  --- Ring aus Ballons um (0, 0.5), in der Mitte ein Zeichen
  local function ring(a, b)
    return function(new)
      local m = new()
      for i = 0, 11 do local t = i * pi / 6; m:ball(sin(t) * 0.41, 0.5 + cos(t) * 0.41, 0, 0.098, 7, 4, (i % 2 == 0) and a or b) end
      return m
    end
  end
  M.ringItem, M.ringTurbo = ring(TEAL, rgb(255, 96, 176)), ring(YELLOW, rgb(255, 146, 40))   -- C gibt es beim Laden noch nicht
  function M.signTurbo(new)
    local m = new()
    for k = 0, 1 do for s = -1, 1, 2 do m:limb(0, 0.60 - k * 0.13, 0, 0.022, s * 0.11, 0.51 - k * 0.13, 0, 0.022, YELLOW, 4) end end
    return m
  end
  function M.signItem(new)
    local P, m = { { -0.075, 0.585 }, { -0.03, 0.635 }, { 0.04, 0.635 }, { 0.08, 0.58 }, { 0.055, 0.525 }, { 0.0, 0.485 }, { 0.0, 0.445 } }, new()
    for i = 1, #P - 1 do m:limb(-P[i][1], P[i][2], 0, 0.022, -P[i + 1][1], P[i + 1][2], 0, 0.022, WHITE, 4) end
    return m:ball(0, 0.385, 0, 0.028, 5, 3, WHITE)
  end
  for _, n in ipairs({ "Item", "Turbo" }) do
    F.add("ring" .. n, { sway = 1, pivot = 0.5, draw = function(p, now) p("ring" .. n, 0, 0, 0, sin(now * 1.4) * 0.25); p("sign" .. n) end })
    F.map["z5Ring" .. n] = "ring" .. n
  end

  function M.beadmaze(new)
    local m = new():box(-0.44, 0, -0.17, 0.44, 0.17, 0.17, WOOD, rgb(204, 152, 100))
    for w, q in ipairs({ { -0.33, 0.10, 0.62, RED, -0.08 }, { -0.20, 0.36, 0.52, YELLOW, 0.06 }, { -0.26, 0.24, 0.36, BLUE, 0.0 } }) do
      local x0, x1, h, col, z = q[1], q[2], q[3], q[4], q[5]
      local px, py
      for i = 0, 8 do
        local t = i / 8
        local x, y = x0 + (x1 - x0) * t, 0.17 + sin(t * pi) ^ 0.6 * h
        if px then m:limb(px, py, z, 0.012, x, y, z, 0.012, col, 4) end
        if i == 3 or i == 4 or i == 6 then m:ball(x, y, z, 0.048, 7, 4, ({ YELLOW, BLUE, GREEN })[(i + w) % 3 + 1]) end
        px, py = x, y
      end
    end
    return m
  end
  function M.floorlamp(new)      -- Lampe aus einem Drahtkoerper
    local m = new():prism(12, 0, 0, 0, 0.095, 0.018, 0.085, DARK, GREY):limb(0, 0.015, 0, 0.010, 0, 0.66, 0, 0.010, DARK, 6)
    local top, bot, ringA = { 0, 0.98, 0 }, { 0, 0.66, 0 }, {}
    for i = 0, 5 do local t = i * pi / 3; ringA[i] = { sin(t) * 0.135, 0.89, cos(t) * 0.135, sin(t) * 0.135, 0.75, cos(t) * 0.135 } end
    for i = 0, 5 do
      local a, b = ringA[i], ringA[(i + 1) % 6]
      local function w(x0, y0, z0, x1, y1, z1) m:limb(x0, y0, z0, 0.005, x1, y1, z1, 0.005, DARK, 3) end
      w(a[1], a[2], a[3], a[4], a[5], a[6]); w(a[1], a[2], a[3], b[1], b[2], b[3]); w(a[4], a[5], a[6], b[4], b[5], b[6])
      w(top[1], top[2], top[3], a[1], a[2], a[3]); w(bot[1], bot[2], bot[3], a[4], a[5], a[6])
    end
    return m:ball(0, 0.82, 0, 0.045, 8, 6, rgb(255, 238, 170)):limb(0, 0.86, 0, 0.006, 0, 0.98, 0, 0.006, DARK, 3)
  end
  function M.guitar(new)
    local body, side, m = rgb(238, 190, 116), rgb(170, 104, 54), new()
    local function slab(y, r, sy)
      local n, a, b, z0, z1 = 14, {}, {}, -0.045, 0.045
      for i = 1, n do local t = i * 2 * pi / n; a[i] = m:vert(cos(t) * r, y + sin(t) * r * sy, z0); b[i] = m:vert(cos(t) * r, y + sin(t) * r * sy, z1) end
      local ca, cb = m:vert(0, y, z0), m:vert(0, y, z1)
      for i = 1, n do
        local j = i % n + 1
        m:face(0, y, 0, side, a[i], a[j], b[j], b[i]); m:face(0, y, 0, side, ca, a[i], a[j]); m:face(0, y, 0, body, cb, b[i], b[j])
      end
    end
    slab(0.17, 0.165, 0.95); slab(0.37, 0.125, 0.95)
    K.disc(m, 0, 0.29, 0.047, 0.042, 10, DARK)
    m:box(-0.055, 0.105, 0.045, 0.055, 0.125, 0.058, DARK):box(-0.024, 0.33, 0.045, 0.024, 0.86, 0.062, WOOD2):box(-0.036, 0.86, 0.030, 0.036, 0.99, 0.052, DARK)
    for k = 0, 7 do m:box(-0.024, 0.42 + k * 0.052, 0.062, 0.024, 0.425 + k * 0.052, 0.065, STEEL) end
    for k = 0, 2 do for s = -1, 1, 2 do m:box(s * 0.045 - 0.010, 0.88 + k * 0.035, 0.03, s * 0.045 + 0.010, 0.90 + k * 0.035, 0.05, STEEL) end end
    for k = -1, 1 do m:box(k * 0.012 - 0.001, 0.12, 0.066, k * 0.012 + 0.001, 0.88, 0.067, STEEL) end
    return m
  end
  function M.plush(new)          -- Pinguin zum Knuddeln
    local m = new():ball(0, 0.38, 0, 0.36, 12, 8, function(k, i) return (i >= 11 or i <= 1) and k > 2 and WHITE or DARK end, 1.05, 0.85)
    m:ball(0, 0.72, 0.02, 0.24, 10, 6, DARK, 0.95)
    for s = -1, 1, 2 do
      m:ball(s * 0.09, 0.73, 0.16, 0.10, 7, 4, WHITE, 1.1, 0.8); K.disc(m, s * 0.085, 0.76, 0.246, 0.036, 6, DARK); K.disc(m, s * 0.085 + 0.012, 0.775, 0.250, 0.013, 4, WHITE)
      m:ball(s * 0.13, 0.04, 0.14, 0.11, 7, 4, C.orange, 0.45, 1.4):limb(s * 0.28, 0.52, 0, 0.08, s * 0.42, 0.24, 0.03, 0.04, DARK, 6)
    end
    m:limb(0, 0.665, 0.22, 0.05, 0, 0.64, 0.33, 0.01, C.orange, 5):hoop(0, 0.55, 0, 0.235, 0.045, "y", 10, RED)
    return m:box(0.10, 0.30, 0.24, 0.20, 0.54, 0.31, RED):ball(0.17, 0.95, 0, 0.075, 7, 4, GREEN)
  end
  local leaf = K.leaf
  local G1, G2 = rgb(52, 148, 74), rgb(30, 108, 54)
  --- Topfpflanze: Blaetter in Quirlen am Stamm. rings = { hoehe, laenge, breite, anzahl }
  local function potted(m, col, rim, potH, potR, levels, stem)
    m:prism(10, 0, 0, 0, potR * 0.74, potH, potR, col, WOOD2):prism(10, 0, 0, potH * 0.84, potR * 1.10, potH, potR * 1.10, rim, WOOD2)
    if stem then m:limb(0, potH - 0.02, 0, 0.012, 0, stem, 0, 0.008, WOOD, 5) end
    for l, q in ipairs(levels) do
      for i = 0, q[4] - 1 do
        local first = #m.v
        leaf(m, i * 2 * pi / q[4] + l * 0.9, q[2], q[3], q[5] or 0.05, q[6] or 0.08, G1, G2)
        for v = first + 2, #m.v, 3 do m.v[v] = m.v[v] + q[1] end
      end
    end
    return m
  end
  K.potted = potted
  function M.rubberplant(new)
    return potted(new(), WHITE, rgb(224, 228, 236), 0.32, 0.165, { { 0.40, 0.30, 0.09, 3 }, { 0.52, 0.32, 0.10, 3 }, { 0.65, 0.30, 0.10, 3 }, { 0.78, 0.26, 0.09, 3 }, { 0.90, 0.14, 0.07, 3, 0.05, -0.02 } }, 0.93)
  end
  function M.climber(new)
    local lv = {}
    for k = 0, 12 do lv[k + 1] = { 0.15 + k * 0.064, 0.135 - k * 0.003, 0.045, 3, 0.01, 0.055 } end
    return potted(new(), STEEL, rgb(224, 228, 236), 0.13, 0.095, lv, 0.99)
  end
  function M.snakeplant(new)
    local m = new():prism(8, 0, 0, 0, 0.17, 0.38, 0.225, RED, WOOD2)
    for i = 0, 6 do
      local t, h = i * 2.4, 0.98 - (i % 4) * 0.13
      local x, z, e = sin(t) * 0.11, cos(t) * 0.11, 1.9
      K.sheet(m, G1, G2, { x - 0.045, 0.36, z }, { x + 0.045, 0.36, z }, { x * e + 0.035, h * 0.68, z * e }, { x * e - 0.035, h * 0.68, z * e })
      K.sheet(m, rgb(150, 190, 80), G2, { x * e - 0.035, h * 0.68, z * e }, { x * e + 0.035, h * 0.68, z * e }, { x * e * 1.2, h, z * e * 1.2 })
    end
    return m
  end
  function M.toybasket(new)
    local a, b = rgb(228, 200, 150), rgb(206, 172, 118)
    local m = new()
    for k = 0, 4 do m:prism(12, 0, 0, k * 0.12, 0.42 + k * 0.022, (k + 1) * 0.12, 0.442 + k * 0.022, (k % 2 == 0) and a or b, WOOD2) end
    for s = -1, 1, 2 do K.disc(m, s * 0.09, 0.36, 0.505, 0.045, 8, DARK, 1.2) end
    m:ball(-0.20, 0.72, 0.05, 0.19, 9, 6, YELLOW):ball(0.02, 0.62, 0.20, 0.13, 8, 5, GREEN)
    return m:box(0.10, 0.56, -0.12, 0.38, 0.86, 0.16, BLUE):ball(0.24, 0.72, 0.15, 0.07, 6, 4, RED):ball(0.0, 0.66, -0.22, 0.17, 8, 5, C.pink)
  end
  function M.carafe(new)
    local glass, water = rgb(196, 230, 250), rgb(86, 178, 240)
    local m = new():prism(12, -0.12, 0, 0, 0.27, 0.34, 0.20, water, water):prism(12, -0.12, 0, 0.34, 0.20, 0.64, 0.085, glass):prism(12, -0.12, 0, 0.64, 0.085, 0.92, 0.11, glass, water)
    return m:prism(10, 0.29, 0.06, 0, 0.11, 0.26, 0.13, water, water):prism(10, 0.29, 0.06, 0.26, 0.13, 0.38, 0.14, glass, water)
  end
  simple("beadmaze", { face = "cam" }); simple("floorlamp"); simple("guitar"); simple("rubberplant"); simple("snakeplant"); simple("climber"); simple("toybasket"); simple("carafe")
  simple("plush", { draw = function(p, now, ph, look) p("plush", 0, 0, 0, look, 0, sin(now * 1.5 + ph) * 0.04) end })

  -- ===== Ausflug =====

  local GLASS = rgb(60, 84, 112)
  --- Geparktes Auto, Front nach +z, Hoehe 1, Laenge rund 2.3. snow = verschneit, box = Dachbox
  local function car(col, low, snow, box)
    return function(new)
      local m = new():box(-0.50, 0.17, -1.10, 0.50, 0.56, 1.12, col, snow and WHITE or col):box(-0.51, 0.17, -1.14, 0.51, 0.27, 1.16, low)
      local function cab(y0, y1, z0, z1, z2, z3, w0, w1, side, front, top)
        local a, b, c, d = m:vert(-w0, y0, z0), m:vert(w0, y0, z0), m:vert(w0, y0, z3), m:vert(-w0, y0, z3)
        local e, f, g, h = m:vert(-w1, y1, z1), m:vert(w1, y1, z1), m:vert(w1, y1, z2), m:vert(-w1, y1, z2)
        local cy = (y0 + y1) / 2
        m:face(0, cy, 0, front, a, b, f, e); m:face(0, cy, 0, front, d, c, g, h)
        m:face(0, cy, 0, side, a, d, h, e); m:face(0, cy, 0, side, b, c, g, f); m:face(0, cy, 0, top, e, f, g, h)
      end
      cab(0.56, 0.90, -0.98, -0.74, 0.24, 0.66, 0.47, 0.38, GLASS, GLASS, col)
      m:box(-0.39, 0.90, -0.76, 0.39, snow and 1.0 or 0.94, 0.26, snow and WHITE or col)
      for s = -1, 1, 2 do
        m:box(s * 0.445 - 0.02, 0.56, -0.24, s * 0.445 + 0.02, 0.92, -0.16, col)
        for z = -0.68, 0.72, 1.40 do
          m:limb(s * 0.40, 0.18, z, 0.19, s * 0.53, 0.18, z, 0.19, DARK, 9, DARK, DARK):limb(s * 0.52, 0.18, z, 0.10, s * 0.54, 0.18, z, 0.10, STEEL, 6, STEEL, STEEL)
        end
        m:box(s * 0.36 - 0.10, 0.36, 1.11, s * 0.36 + 0.10, 0.48, 1.14, rgb(255, 246, 190)):box(s * 0.40 - 0.08, 0.36, -1.13, s * 0.40 + 0.08, 0.50, -1.09, rgb(255, 60, 50))
        m:box(s * 0.56 - 0.05, 0.60, 0.40, s * 0.56 + 0.05, 0.69, 0.50, col)
      end
      m:box(-0.20, 0.31, 1.15, 0.20, 0.40, 1.165, WHITE):box(-0.20, 0.31, -1.155, 0.20, 0.40, -1.13, WHITE):box(-0.24, 0.45, 1.115, 0.24, 0.51, 1.13, DARK)
      if box then m:box(-0.28, 0.98, -0.72, 0.28, 1.16, 0.22, DARK, WHITE) end
      return m
    end
  end
  for i, c in ipairs({ { 226, 52, 46 }, { 24, 144, 245 }, { 28, 185, 84 }, { 245, 198, 22 }, { 155, 89, 246 } }) do
    M["parked" .. i] = car(rgb(c[1], c[2], c[3]), rgb(c[1] // 2, c[2] // 2, c[3] // 2))
    -- Das Bild hat oben und unten Rand (0.12 der Hoehe); geparkt wird quer zur Bahn, die Front mal vor, mal zurueck
    F.add("parked" .. i, { face = "track", k = 0.76, draw = function(p, _, _, _, _, f) p("parked" .. i, 0, 0, 0, f.flip and pi or 0) end })
  end
  M.snowcarA, M.snowcarB = car(rgb(226, 230, 240), GREY, true, true), car(rgb(122, 128, 146), DARK, true)
  F.map.carRed = "parked1"
  function F.better.car(new)     -- Ausparker in der Tiefgarage, Hoehe wie sein einfaches Modell (render/models3d.lua)
    local m = M.parked1(new)
    for i = 1, #m.v do m.v[i] = m.v[i] * 1.72 end
    return m
  end
  F.extra[#F.extra + 1] = function(set) for i, h in ipairs(G.R3H.dupCars or {}) do set(h, "parked" .. i) end end

  function M.bench(new)
    local iron, m = rgb(58, 62, 76), new()
    for s = -1, 1, 2 do
      local x = s * 0.82
      m:box(x - 0.03, 0, 0.26, x + 0.03, 0.56, 0.32, iron):box(x - 0.03, 0, -0.22, x + 0.03, 0.44, -0.15, iron):box(x - 0.03, 0.38, -0.20, x + 0.03, 0.44, 0.32, iron)
      m:box(x - 0.035, 0.56, -0.20, x + 0.035, 0.61, 0.36, iron):limb(x, 0.42, -0.18, 0.035, x, 0.96, -0.32, 0.03, iron, 4)
    end
    for k = 0, 3 do m:box(-0.90, 0.44, -0.14 + k * 0.115, 0.90, 0.48, -0.05 + k * 0.115, (k % 2 == 0) and rgb(214, 132, 66) or rgb(190, 112, 52)) end
    for k = 0, 2 do m:box(-0.90, 0.56 + k * 0.14, -0.21 - k * 0.036, 0.90, 0.67 + k * 0.14, -0.17 - k * 0.036, (k % 2 == 0) and rgb(214, 132, 66) or rgb(190, 112, 52)) end
    return m
  end
  function M.flowerbox(new)
    local clay = rgb(206, 104, 62)
    local m = new():box(-0.58, 0.06, -0.22, 0.58, 0.44, 0.22, clay, WOOD2):box(-0.62, 0.36, -0.26, 0.62, 0.47, 0.26, rgb(226, 128, 82), WOOD2)
    for i = 0, 6 do m:ball(-0.48 + i * 0.16, 0.54, (i % 2 == 0) and 0.07 or -0.08, 0.17, 6, 4, (i % 2 == 0) and G1 or GREEN, 0.9) end
    for i = 0, 8 do
      local x, y, z = -0.52 + i * 0.13, 0.70 + (i * 5 % 3) * 0.08, (i % 3 - 1) * 0.13 + 0.03
      m:ball(x, y, z, 0.085, 6, 3, ({ C.pink, RED, YELLOW })[i % 3 + 1], 0.7):ball(x, y + 0.035, z + 0.05, 0.034, 4, 3, (i % 3 == 2) and C.orange or YELLOW)
    end
    return m
  end
  function M.lamp(new)
    local iron, m = rgb(52, 58, 74), new()
    m:prism(8, 0, 0, 0, 0.075, 0.05, 0.065, iron):prism(8, 0, 0, 0.05, 0.045, 0.24, 0.026, iron):prism(8, 0, 0, 0.24, 0.036, 0.26, 0.036, iron)
    m:limb(0, 0.26, 0, 0.018, 0, 0.74, 0, 0.014, iron, 6):box(-0.12, 0.70, -0.010, 0.12, 0.718, 0.010, iron)
    m:prism(6, 0, 0, 0.74, 0.040, 0.765, 0.055, iron):prism(6, 0, 0, 0.765, 0.048, 0.89, 0.078, rgb(255, 232, 150))
    for i = 0, 5 do local t = i * pi / 3; m:limb(sin(t) * 0.049, 0.765, cos(t) * 0.049, 0.006, sin(t) * 0.080, 0.89, cos(t) * 0.080, 0.006, iron, 3) end
    return m:prism(6, 0, 0, 0.89, 0.100, 0.955, 0.030, iron, iron, iron):ball(0, 0.972, 0, 0.022, 5, 3, iron)
  end
  function M.reed(new)
    local m = new()
    for i = 0, 9 do
      local t = i * 2.4
      local x, z, h, o = sin(t) * 0.12, cos(t) * 0.12, 0.45 + (i * 7 % 5) * 0.09, 2.1 + (i % 3) * 0.5
      K.sheet(m, GREEN, G2, { x - 0.030, 0, z }, { x + 0.030, 0, z }, { x * o + 0.022, h * 0.75, z * o }, { x * o - 0.022, h * 0.75, z * o })
      K.sheet(m, rgb(120, 190, 80), G1, { x * o - 0.022, h * 0.75, z * o }, { x * o + 0.022, h * 0.75, z * o }, { x * o * 1.5, h * 0.92, z * o * 1.5 })
    end
    for k, q in ipairs({ { -0.16, 0.95, -0.05 }, { 0.14, 0.99, -0.08 }, { -0.02, 0.82, 0.06 } }) do
      m:limb(q[1] * 0.4, 0, q[3], 0.012, q[1], q[2] - 0.24, q[3], 0.012, G2, 4):limb(q[1], q[2] - 0.24, q[3], 0.040, q[1] * 1.05, q[2] - 0.05, q[3], 0.040, rgb(140, 84, 44), 7):limb(q[1] * 1.05, q[2] - 0.05, q[3], 0.010, q[1] * 1.06, q[2], q[3], 0.006, WOOD, 3)
    end
    -- Seerose
    K.flat(m, 0.26, 0.03, 0.26, 0.22, 0.18, 9, G1); K.flat(m, -0.24, 0.025, 0.24, 0.13, 0.11, 8, GREEN)
    for r = 0, 1 do
      for i = 0, 5 do
        local t, a = i * pi / 3 + r * 0.5, 0.17 - r * 0.07
        local x, z = 0.26 + sin(t) * a, 0.26 + cos(t) * a
        K.sheet(m, r == 0 and rgb(255, 168, 206) or rgb(255, 206, 228), C.pink, { 0.26 + sin(t - 0.5) * a * 0.55, 0.06, 0.26 + cos(t - 0.5) * a * 0.55 }, { 0.26 + sin(t + 0.5) * a * 0.55, 0.06, 0.26 + cos(t + 0.5) * a * 0.55 }, { x, 0.14 + r * 0.08, z })
      end
    end
    return m:ball(0.26, 0.10, 0.26, 0.045, 6, 3, YELLOW)
  end
  simple("bench"); simple("flowerbox"); simple("lamp"); simple("reed", { face = "cam" })

  -- ===== Supermarkt =====

  function M.boxes(new)
    local a, b, tape = rgb(214, 158, 98), rgb(188, 130, 74), rgb(236, 200, 146)
    local m = new()
    for _, q in ipairs({ { -0.29, 0, 0.0, 0.28 }, { 0.29, 0, 0.02, 0.28 }, { 0.0, 0, -0.36, 0.25 }, { -0.16, 0.36, -0.04, 0.25 }, { 0.27, 0.36, -0.06, 0.18 }, { 0.02, 0.69, -0.05, 0.21 } }) do
      local x, y, z, r = q[1], q[2], q[3], q[4]
      local h = (y == 0) and 0.36 or r * 1.34
      m:box(x - r, y, z - r, x + r, y + h, z + r, (x < 0) and a or b, tape):box(x - 0.035, y + h * 0.55, z + r, x + 0.035, y + h + 0.002, z + r + 0.006, tape)
      K.disc(m, x + r * 0.45, y + h * 0.36, z + r + 0.008, 0.042, 6, WOOD2)
      for k = -1, 1 do K.disc(m, x + r * 0.45 + k * 0.045, y + h * 0.36 + 0.062 - math.abs(k) * 0.012, z + r + 0.008, 0.019, 4, WOOD2) end
    end
    return m
  end
  function M.cans(new)
    local m = new()
    for l = 0, 3 do
      for i = 0, 3 - l do
        for d = 0, (l < 3) and 1 or 0 do
          local x, y, z = (i - (3 - l) / 2) * 0.265, l * 0.235, (l < 3) and (d - 0.5) * 0.24 or 0
          m:prism(8, x, z, y, 0.118, y + 0.215, 0.118, ((i + l + d) % 2 == 0) and C.gold or TEAL, STEEL):prism(8, x, z, y + 0.212, 0.124, y + 0.232, 0.118, STEEL, STEEL)
          if d == 1 or l == 3 then K.disc(m, x, y + 0.11, z + 0.122, 0.052, 6, WHITE) end
        end
      end
    end
    return m
  end
  M.cap_ginger   = function(new) return K.head(new, FUR.ginger, "happy", "cap", GREEN) end
  M.sailor_white = function(new) return K.head(new, FUR.white, "open", "sailor") end
  M.greenbody    = function(new) return K.body(new, FUR.ginger, "apron", GREEN) end
  M.fishbody     = function(new) return K.body(new, FUR.white, "apron", rgb(52, 84, 160)) end
  M.shopbody     = function(new) return K.body(new, FUR.ginger, "scarf", C.pink) end
  function M.counter(new)        -- Kasse mit Band und Anzeige, Front nach +z
    local m = new():box(-0.44, 0, 0.0, 0.44, 0.36, 0.34, rgb(240, 228, 204), rgb(74, 80, 96)):box(-0.46, 0.33, -0.02, 0.46, 0.37, 0.36, TEAL, rgb(74, 80, 96)):box(-0.44, 0.08, 0.34, 0.44, 0.14, 0.345, RED)
    m:box(-0.40, 0.37, 0.06, -0.16, 0.48, 0.28, STEEL):box(-0.37, 0.48, 0.10, -0.19, 0.60, 0.16, DARK, STEEL):box(-0.35, 0.50, 0.16, -0.21, 0.58, 0.165, rgb(120, 236, 150))
    return m:box(0.16, 0.37, 0.12, 0.24, 0.47, 0.20, RED):ball(0.32, 0.41, 0.16, 0.045, 6, 4, GREEN)
  end
  F.add("cashier", { face = "track", draw = function(p, now, ph, look)
    p("counter"); p("greenbody", 0.02, 0.10, -0.18); p("cap_ginger", 0.02, 0.62, -0.16, look * 0.7, 0, sin(now * 2 + ph) * 0.08, 0.95)
    p("arm_ginger", 0.17, 0.57, -0.12, 0, -1.0 + sin(now * 6 + ph) * 0.35, 0.1); p("arm_ginger", -0.13, 0.57, -0.12, 0, -1.0 - sin(now * 6 + ph) * 0.35, -0.1)
    p("tail_ginger", 0.02, 0.32, -0.30, sin(now * 2 + ph) * 0.5)
  end })
  function M.fish1(new)          -- Lachs, Laenge 0.5 entlang x
    local a, b = rgb(150, 172, 196), rgb(246, 178, 170)
    local m = new():limb(-0.24, 0, 0, 0.03, -0.08, 0, 0, 0.085, a, 7, a):limb(-0.08, 0, 0, 0.085, 0.10, 0, 0, 0.070, b, 7):limb(0.10, 0, 0, 0.070, 0.22, 0, 0, 0.025, a, 7)
    K.sheet(m, a, a, { 0.20, 0, 0 }, { 0.30, 0.08, 0 }, { 0.27, 0, 0 }, { 0.30, -0.08, 0 })
    return m:ball(-0.17, 0.035, 0.048, 0.016, 4, 3, DARK):ball(-0.17, 0.035, -0.048, 0.016, 4, 3, DARK)
  end
  function M.fishbox(new)
    local ice, tub = rgb(222, 242, 255), rgb(150, 186, 214)
    local m = new():box(-0.52, 0.04, -0.34, 0.52, 0.52, 0.34, tub, ice):box(-0.55, 0.46, -0.37, 0.55, 0.55, 0.37, STEEL, ice)
    for i = 0, 17 do local x, z = -0.44 + (i % 6) * 0.176, -0.25 + (i // 6) * 0.25; m:prism(4, x, z, 0.54, 0.085, 0.60 + (i * 5 % 3) * 0.025, 0.045, (i % 2 == 0) and WHITE or ice, WHITE) end
    return m
  end
  F.add("fishbox", { face = "track", k = 0.95, draw = function(p, now, ph)
    p("fishbox"); p("fish1", -0.10, 0.69, -0.10, 0.3, 0, 0, 1.35); p("fish1", 0.10, 0.68, 0.14, 0.25, 0, sin(now * 9 + ph) * 0.10 * math.max(0, sin(now * 0.9 + ph)), 1.35)
  end })
  F.add("fishmonger", { draw = function(p, now, ph, look)
    p("fishbody"); p("sailor_white", 0, 0.53, 0.01, look, 0, sin(now * 2 + ph) * 0.08); p("tail_white", 0, 0.22, -0.10, sin(now * 2 + ph) * 0.5)
    p("arm_white", 0.14, 0.46, 0.05, 0, -1.25, 0.15); p("arm_white", -0.14, 0.46, 0.05, 0, -1.25, -0.15)
    p("fish1", 0, 0.42, 0.30, 0, 0, 0.15 + sin(now * 3 + ph) * 0.12, 1.3)
  end })
  function M.basket(new)
    local m = new():box(-0.15, 0, -0.10, 0.15, 0.03, 0.10, RED)
    for s = -1, 1, 2 do m:box(-0.16, 0.0, s * 0.105 - 0.008, 0.16, 0.15, s * 0.105 + 0.008, RED, rgb(255, 120, 120)):box(s * 0.155 - 0.008, 0, -0.10, s * 0.155 + 0.008, 0.15, 0.10, RED, rgb(255, 120, 120)) end
    m:limb(-0.14, 0.15, 0, 0.011, -0.05, 0.25, 0, 0.011, DARK, 4):limb(-0.05, 0.25, 0, 0.011, 0.05, 0.25, 0, 0.011, DARK, 4):limb(0.05, 0.25, 0, 0.011, 0.14, 0.15, 0, 0.011, DARK, 4)
    return m:prism(7, -0.08, 0.02, 0.03, 0.04, 0.20, 0.04, WHITE, BLUE):ball(0.07, 0.15, 0, 0.06, 6, 4, GREEN):box(-0.02, 0.03, -0.07, 0.05, 0.21, 0.0, YELLOW)
  end
  F.add("shopper", { draw = function(p, now, ph, look, wild)
    p("shopbody"); p((wild and "happy" or "open") .. "_ginger", 0, 0.53, 0.01, look, 0.05 * sin(now * 3 + ph), sin(now * 1.8 + ph) * 0.12)
    p("tail_ginger", 0, 0.22, -0.10, sin(now * 2 + ph) * 0.5)
    p("arm_ginger", -0.15, 0.47, 0.02, 0, -0.75, 0.1); p("basket", -0.10, 0.06, 0.26, 0, 0, sin(now * 2.2 + ph) * 0.12, 1.05)
    p("arm_ginger", 0.15, 0.47, 0, 0, 0, 2.3 + sin(now * 7 + ph) * (wild and 0.5 or 0.25))
  end })
  function M.fridge(new)
    local a, b, inner = rgb(170, 220, 240), rgb(132, 192, 220), rgb(232, 246, 252)
    local m = new():box(-0.30, 0, -0.26, 0.30, 0.17, 0.24, b, a):box(-0.30, 0.86, -0.26, 0.30, 1.0, 0.26, a, WHITE)
    m:box(-0.30, 0.17, -0.26, 0.30, 0.86, -0.20, b):box(-0.30, 0.17, -0.20, -0.26, 0.86, 0.22, a):box(0.26, 0.17, -0.20, 0.30, 0.86, 0.22, a)
    K.sheet(m, inner, inner, { -0.26, 0.17, -0.195 }, { 0.26, 0.17, -0.195 }, { 0.26, 0.86, -0.195 }, { -0.26, 0.86, -0.195 })
    m:box(-0.22, 0.90, 0.26, 0.22, 0.96, 0.268, WHITE):box(-0.24, 0.05, 0.24, 0.24, 0.07, 0.246, DARK):box(-0.24, 0.10, 0.24, 0.24, 0.12, 0.246, DARK)
    for r = 0, 3 do
      local y = 0.18 + r * 0.168
      m:box(-0.26, y - 0.012, -0.19, 0.26, y, 0.18, STEEL, WHITE)
      for i = 0, 5 do
        local x, col = -0.215 + i * 0.086, ({ WHITE, BLUE, RED, YELLOW, WHITE, C.pink })[(i + r * 2) % 6 + 1]
        m:prism(5, x, 0.10, y, 0.034, y + 0.095, 0.034, col, col):prism(5, x, 0.10, y + 0.095, 0.018, y + 0.125, 0.018, (i % 2 == 0) and BLUE or RED, WHITE)
      end
    end
    return m
  end
  function M.fruitstand(new)
    local m = new()
    for s = -1, 1, 2 do m:box(s * 0.44 - 0.03, 0, 0.26, s * 0.44 + 0.03, 0.34, 0.32, WOOD2):box(s * 0.44 - 0.03, 0, -0.32, s * 0.44 + 0.03, 0.74, -0.26, WOOD2) end
    local function tray(y, z, h)
      K.sheet(m, WOOD, WOOD2, { -0.47, y, z + 0.18 }, { 0.47, y, z + 0.18 }, { 0.47, y + h, z - 0.18 }, { -0.47, y + h, z - 0.18 })
      m:box(-0.48, y - 0.03, z + 0.16, 0.48, y + 0.09, z + 0.20, WOOD)
      for x = -0.48, 0.48, 0.48 do m:box(x - 0.015, y, z - 0.16, x + 0.015, y + h + 0.05, z + 0.17, WOOD2, WOOD) end
    end
    tray(0.34, 0.18, 0.12); tray(0.64, -0.16, 0.12)
    for i = 0, 11 do local r, x = i // 6, -0.40 + (i % 6) * 0.16; m:ball(x, 0.72 + r * 0.07, -0.07 - r * 0.13, 0.072, 6, 4, (i % 5 == 3) and rgb(255, 110, 80) or RED) end
    for i = 0, 5 do m:limb(-0.42 + i * 0.075, 0.42, 0.30, 0.012, -0.42 + i * 0.075, 0.49, 0.06, 0.036, C.orange, 5):limb(-0.42 + i * 0.075, 0.49, 0.06, 0.02, -0.42 + i * 0.075, 0.55, 0.02, 0.03, GREEN, 4) end
    for i = 0, 4 do local x = 0.10 + i * 0.075; m:limb(x, 0.45, 0.28, 0.018, x + 0.01, 0.52, 0.18, 0.034, YELLOW, 5):limb(x + 0.01, 0.52, 0.18, 0.034, x, 0.52, 0.05, 0.016, YELLOW, 5) end
    return m:limb(0, 0.76, -0.30, 0.012, 0, 0.90, -0.30, 0.012, WOOD2, 3):box(-0.10, 0.88, -0.31, 0.10, 1.0, -0.29, YELLOW)
  end
  function M.beacon(new)         -- Saeule mit gruener Lampe
    local m = new():box(-0.20, 0, -0.17, 0.20, 0.08, 0.17, YELLOW, DARK)
    for k = 0, 2 do m:box(-0.16 + k * 0.13, 0.0, 0.17, -0.09 + k * 0.13, 0.08, 0.173, DARK) end
    return m:limb(0, 0.08, 0, 0.032, 0, 0.70, 0, 0.028, STEEL, 7):prism(8, 0, 0, 0.70, 0.075, 0.76, 0.085, GREY):prism(8, 0, 0, 0.76, 0.078, 0.95, 0.070, rgb(96, 240, 110), rgb(200, 255, 200)):ball(0, 0.95, 0, 0.068, 8, 4, rgb(150, 255, 150), 0.7)
  end
  simple("boxes"); simple("cans"); simple("fridge"); simple("fruitstand"); simple("beacon")

  for key, name in pairs({ z5BeadMaze = "beadmaze", z5FloorLamp = "floorlamp", z5Guitar = "guitar", z5Plush = "plush", z5RubberPlant = "rubberplant",
    z5SnakePlant = "snakeplant", z5Climber = "climber", z5ToyBasket = "toybasket", carafe = "carafe", bench = "bench", flowerbox = "flowerbox", lamp = "lamp", reed = "reed",
    smBoxes = "boxes", smCans = "cans", smCashier = "cashier", smCheckout = "beacon", smFish = "fishbox", smFishmonger = "fishmonger", smFridge = "fridge",
    smFruit = "fruitstand", smShopper = "shopper" }) do F.map[key] = name end
end
