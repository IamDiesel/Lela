-- Figuren und Kulisse fuer Schnurrstueble (8), Katzen-GP (9), Lolas Traum (10) und Tierarzt (11), siehe render/folk.lua
return function(G)
  local sin, cos, pi, max = math.sin, math.cos, math.pi, math.max
  local C, F = G.C, G.FOLK
  local K, M = F.K, F.mesh
  local FUR, DARK, WHITE, PINK, TEAL, WOOD, WOOD2 = K.FUR, K.DARK, K.WHITE, K.PINK, K.TEAL, K.WOOD, K.WOOD2
  local rgb = gfx.rgb
  local BLUE, GREEN, YELLOW, RED = rgb(58, 128, 236), rgb(66, 168, 72), rgb(252, 204, 56), rgb(226, 48, 58)
  local SNOW, ICE, FIR, FIR2, STEEL = rgb(250, 252, 255), rgb(214, 228, 250), rgb(38, 116, 78), rgb(26, 90, 62), rgb(196, 204, 218)
  local LIGHT = rgb(255, 226, 130)
  local simple = K.simple

  -- ===== Kleinteile =====

  -- Strichschrift: je Zeichen Striche { x0, y0, x1, y1 } in einem Feld 0..1
  local GLYPH = {
    M = { { 0, 0, 0, 1 }, { 0, 1, .5, .4 }, { .5, .4, 1, 1 }, { 1, 1, 1, 0 } }, E = { { 0, 0, 0, 1 }, { 0, 1, 1, 1 }, { 0, .5, .8, .5 }, { 0, 0, 1, 0 } },
    O = { { 0, 0, 0, 1 }, { 0, 1, 1, 1 }, { 1, 1, 1, 0 }, { 1, 0, 0, 0 } }, W = { { 0, 1, .2, 0 }, { .2, 0, .5, .6 }, { .5, .6, .8, 0 }, { .8, 0, 1, 1 } },
    L = { { 0, 1, 0, 0 }, { 0, 0, .9, 0 } }, A = { { 0, 0, .5, 1 }, { .5, 1, 1, 0 }, { .22, .38, .78, .38 } }, V = { { 0, 1, .5, 0 }, { .5, 0, 1, 1 } },
    R = { { 0, 0, 0, 1 }, { 0, 1, .9, 1 }, { .9, 1, .9, .5 }, { .9, .5, 0, .5 }, { .4, .5, 1, 0 } }, G = { { 1, 1, 0, 1 }, { 0, 1, 0, 0 }, { 0, 0, 1, 0 }, { 1, 0, 1, .5 }, { 1, .5, .55, .5 } },
    ["4"] = { { .8, 0, .8, 1 }, { .8, 1, 0, .35 }, { 0, .35, 1, .35 } }, ["!"] = { { .5, 1, .5, .35 }, { .5, .12, .5, 0 } }, ["1"] = { { .5, 0, .5, 1 }, { .5, 1, .2, .75 } }, ["-"] = { { .1, .5, .9, .5 } },
  }
  --- Schrift mittig um x auf eine Flaeche bei z, schaut nach +z. Buchstaben laufen fuer den Betrachter von links nach rechts.
  local function text(m, str, x, y, z, h, col)
    local w, gap = h * 0.62, h * 0.30
    local t = h * 0.085
    local x0 = x - (#str * (w + gap) - gap) / 2
    for i = 1, #str do
      local ox = x0 + (i - 1) * (w + gap)
      for _, s in ipairs(GLYPH[str:sub(i, i)] or {}) do
        -- Wer von vorn draufschaut, hat +x zur Linken
        local ax, ay, bx, by = 2 * x - ox - s[1] * w, y + s[2] * h, 2 * x - ox - s[3] * w, y + s[4] * h
        local l = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
        local ux, uy = (bx - ax) / l * t, (by - ay) / l * t
        ax, ay, bx, by = ax - ux, ay - uy, bx + ux, by + uy
        m:face(ax, ay, z - 1, col, m:vert(ax - uy, ay + ux, z), m:vert(bx - uy, by + ux, z), m:vert(bx + uy, by - ux, z), m:vert(ax + uy, ay - ux, z))
      end
    end
    return m
  end
  local function plinth(m, rx, rz) return m:prism(12, 0, 0, 0, rx, 0.035, rx * 0.86, SNOW, SNOW) end
  local function gift(m, x, y, z, r, h, col, band)
    m:box(x - r, y, z - r, x + r, y + h, z + r, col):box(x - r * 0.18, y, z - r * 1.02, x + r * 0.18, y + h * 1.02, z + r * 1.02, band):box(x - r * 1.02, y, z - r * 0.18, x + r * 1.02, y + h * 1.02, z + r * 0.18, band)
    m:box(x - r * 1.07, y + h * 0.78, z - r * 1.07, x + r * 1.07, y + h * 1.0, z + r * 1.07, col)
    for s = -1, 1, 2 do m:ball(x + s * r * 0.34, y + h + r * 0.22, z, r * 0.34, 6, 4, band, 0.7, 0.5) end
    return m
  end

  -- ===== Schnurrstueble =====

  F.add("snowcarA", { face = "track", k = 0.72, draw = function(p, _, _, _, _, f) p("snowcarA", 0, 0, 0, f.flip and 0.4 or -0.4) end })
  F.add("snowcarB", { face = "track", k = 0.72, draw = function(p, _, _, _, _, f) p("snowcarB", 0, 0, 0, f.flip and 0.4 or -0.4) end })
  function M.gifts(new)
    local m = plinth(new(), 0.62)
    gift(m, -0.28, 0.03, -0.02, 0.21, 0.50, RED, YELLOW); gift(m, 0.28, 0.03, -0.05, 0.19, 0.62, GREEN, RED); gift(m, 0.02, 0.03, 0.26, 0.15, 0.30, BLUE, WHITE)
    return m
  end
  function M.hochsitz(new)
    local m = plinth(new(), 0.27)
    for sx = -1, 1, 2 do
      for sz = -1, 1, 2 do m:limb(sx * 0.21, 0, sz * 0.19, 0.020, sx * 0.13, 0.66, sz * 0.12, 0.020, WOOD2, 4) end
      m:limb(sx * 0.195, 0.10, 0.18, 0.010, -sx * 0.145, 0.55, 0.13, 0.010, WOOD, 3)
    end
    for k = 0, 6 do m:box(-0.055, 0.06 + k * 0.09, 0.185 - k * 0.008, 0.055, 0.076 + k * 0.09, 0.20 - k * 0.008, WOOD) end
    m:box(-0.20, 0.64, -0.17, 0.20, 0.665, 0.17, WOOD2):box(-0.19, 0.665, -0.16, 0.19, 0.745, 0.16, WOOD):box(-0.19, 0.745, -0.16, 0.19, 0.88, -0.13, WOOD2)
    for sx = -1, 1, 2 do m:box(sx * 0.175 - 0.015, 0.745, -0.16, sx * 0.175 + 0.015, 0.88, 0.16, WOOD) end
    for s = -1, 1, 2 do K.sheet(m, SNOW, WOOD2, { 0, 1.0, -0.21 }, { 0, 1.0, 0.21 }, { s * 0.25, 0.87, 0.21 }, { s * 0.25, 0.87, -0.21 }) end
    K.sheet(m, WOOD, WOOD, { -0.19, 0.88, 0.16 }, { 0.19, 0.88, 0.16 }, { 0, 0.985, 0.16 })
    return m
  end
  F.add("hochsitz", { face = "track", draw = function(p, now, ph, look)
    p("hochsitz"); p("open_grey", 0, 0.70, 0.03, look * 0.8 + sin(now * 0.7) * 0.4, 0, sin(now * 1.4) * 0.08, 0.46)
  end })
  function M.snowlamp(new)
    local m = plinth(new(), 0.10):limb(0, 0.02, 0, 0.022, 0, 0.72, 0, 0.018, WOOD2, 6)
    m:prism(4, 0, 0, 0.72, 0.050, 0.745, 0.085, DARK):prism(4, 0, 0, 0.745, 0.075, 0.90, 0.098, LIGHT, LIGHT)
    for i = 0, 3 do local t = i * pi / 2 + pi / 2; m:limb(sin(t) * 0.076, 0.745, cos(t) * 0.076, 0.008, sin(t) * 0.100, 0.90, cos(t) * 0.100, 0.008, DARK, 3) end
    return m:prism(4, 0, 0, 0.90, 0.135, 0.965, 0.03, SNOW, SNOW, DARK):ball(0, 0.975, 0, 0.022, 5, 3, DARK)
  end
  M.santa_grey = function(new) return K.head(new, FUR.grey, "happy", "santa") end
  function M.sleeper(new)        -- zusammengerollte Katze
    local f = FUR.grey
    local m = new():ball(0.12, 0.24, 0, 0.27, 10, 6, function(k, i) return (i % 3 == 0 and k < 4) and f.b or f.a end, 0.85, 0.9):ball(0.34, 0.20, 0, 0.22, 9, 5, f.a, 0.85)
    m:limb(0.50, 0.08, 0.05, 0.07, 0.30, 0.07, 0.27, 0.06, f.b, 6):limb(0.30, 0.07, 0.27, 0.06, 0.02, 0.07, 0.28, 0.045, f.a, 6, nil, f.belly)
    for s = 0, 1 do m:limb(-0.02, 0.10, 0.10 - s * 0.16, 0.055, -0.24, 0.05, 0.14 - s * 0.16, 0.05, f.a, 5, nil, f.belly) end
    return m
  end
  F.add("roofcat", { face = "track", k = 0.9, draw = function(p, now, ph)
    local b = sin(now * 1.3 + ph)
    p("sleeper", 0, 0, 0, 0, 0, 0, 1 + b * 0.02); p("santa_grey", -0.24, 0.05 + b * 0.01, 0.05, 0.1, 0.15, 0.25, 1.15)
  end })
  function M.skis(new)
    local m = plinth(new(), 0.24)
    for s = -1, 1, 2 do
      local col = (s == 1) and RED or BLUE
      m:limb(s * 0.13, 0.02, 0, 0.028, -s * 0.11, 0.94, 0.02 * s, 0.028, col, 4):limb(-s * 0.11, 0.94, 0.02 * s, 0.028, -s * 0.115, 1.0, 0.07, 0.012, col, 4)
      m:limb(s * 0.17, 0.02, -0.05, 0.010, -s * 0.20, 0.88, -0.05, 0.010, STEEL, 4):ball(-s * 0.205, 0.90, -0.05, 0.028, 5, 3, DARK)
    end
    return m
  end
  function M.snowcat(new)
    local m = plinth(new(), 0.46):ball(0, 0.30, 0, 0.29, 12, 7, function(_, i) return (i % 4 == 0) and ICE or SNOW end, 1.02):ball(0, 0.68, 0.02, 0.205, 12, 7, SNOW, 0.95)
    for s = -1, 1, 2 do
      m:prism(4, s * 0.125, 0.01, 0.82, 0.075, 0.99, 0.0, ICE):ball(s * 0.11, 0.06, 0.24, 0.075, 7, 4, SNOW, 0.8, 1.2)
      m:ball(s * 0.075, 0.71, 0.200, 0.026, 6, 4, DARK)
      for k = 0, 1 do m:limb(s * 0.07, 0.645 - k * 0.025, 0.205, 0.006, s * 0.24, 0.665 - k * 0.055, 0.17, 0.004, WOOD2, 3) end
    end
    m:box(-0.020, 0.650, 0.21, 0.020, 0.672, 0.235, PINK):limb(0.18, 0.12, -0.12, 0.09, 0.40, 0.10, 0.04, 0.07, SNOW, 7, nil, ICE)
    return m:prism(12, 0, 0.01, 0.485, 0.20, 0.55, 0.19, K.stripes(RED, WHITE)):box(0.07, 0.30, 0.255, 0.15, 0.50, 0.29, RED):box(0.07, 0.30, 0.262, 0.15, 0.34, 0.294, WHITE)
  end
  --- Schneemann; hat = Farbe der Muetze (nil = Zylinder)
  local function snowman(hat)
    return function(new)
      local m = plinth(new(), 0.30):ball(0, 0.21, 0, 0.205, 11, 6, SNOW, 0.95):ball(0, 0.48, 0, 0.150, 10, 6, SNOW):ball(0, 0.70, 0, 0.115, 10, 6, SNOW)
      for s = -1, 1, 2 do m:ball(s * 0.040, 0.73, 0.102, 0.017, 5, 3, DARK) end
      m:limb(0, 0.70, 0.10, 0.022, 0.02, 0.69, 0.22, 0.004, C.orange, 5)
      for k = -2, 2 do m:ball(k * 0.022, 0.652 + k * k * 0.005, 0.105, 0.009, 4, 3, DARK) end
      for k = 0, 2 do m:ball(0, 0.40 + k * 0.075, 0.150 - math.abs(k - 1) * 0.012, 0.015, 4, 3, DARK) end
      m:prism(10, 0, 0, 0.575, 0.118, 0.625, 0.112, K.stripes(RED, WHITE)):box(0.04, 0.42, 0.125, 0.10, 0.60, 0.155, RED)
      if hat then
        m:prism(10, 0, 0, 0.755, 0.110, 0.79, 0.108, WHITE):ball(0, 0.79, 0, 0.104, 9, 4, hat, 0.85):ball(0, 0.895, 0, 0.032, 6, 4, WHITE)
      else
        m:prism(10, 0, 0, 0.785, 0.140, 0.80, 0.140, DARK):prism(10, 0, 0, 0.80, 0.088, 0.95, 0.092, DARK):prism(10, 0, 0, 0.80, 0.091, 0.835, 0.092, RED)
      end
      m:limb(-0.13, 0.53, 0, 0.012, -0.32, 0.63, 0.02, 0.008, WOOD2, 4):limb(-0.27, 0.605, 0.015, 0.007, -0.30, 0.69, 0.02, 0.005, WOOD2, 3)
      return m
    end
  end
  M.snowmanA, M.snowmanB = snowman(nil), snowman(GREEN)
  function M.broom(new)
    return new():limb(0, -0.42, 0, 0.012, 0, 0.36, 0, 0.012, WOOD, 4):limb(0, -0.40, 0, 0.03, 0, -0.58, 0, 0.075, rgb(222, 176, 74), 6):limb(0.02, 0, 0, 0.010, -0.18, 0.02, 0, 0.012, WOOD2, 4)
  end
  function M.throwarm(new) return new():limb(0, 0, 0, 0.013, 0, 0.30, 0, 0.009, WOOD2, 4):limb(0, 0.27, 0, 0.007, 0.06, 0.33, 0, 0.005, WOOD2, 3):ball(0, 0.34, 0, 0.052, 7, 4, SNOW) end
  function M.ballpile(new) return new():ball(-0.06, 0.05, 0, 0.05, 6, 4, SNOW):ball(0.05, 0.05, 0.03, 0.05, 6, 4, ICE):ball(0.0, 0.05, -0.07, 0.05, 6, 4, SNOW):ball(0, 0.12, 0, 0.05, 6, 4, SNOW) end
  F.add("snowman", { face = "track", draw = function(p, now, ph, look) p("snowmanA", 0, 0, 0, look * 0.5); p("broom", 0.31, 0.56, 0.05, 0, 0, sin(now * 2.2 + ph) * 0.12) end })
  F.add("thrower", { draw = function(p, now, ph)
    local t = (now * 0.8 + ph) % 1
    p("snowmanB"); p("throwarm", 0.12, 0.55, 0.02, 0, (t < 0.7) and -0.5 - t * 0.6 or -0.92 + (t - 0.7) * 6, -0.45); p("ballpile", 0.32, 0.02, 0.10)
  end })
  function M.snowpile(new)
    local m = new():ball(-0.28, 0.0, 0, 0.72, 12, 5, function(k, i) return ((i + k) % 3 == 0) and ICE or SNOW end, 0.80, 0.8):ball(0.42, 0.0, 0.05, 0.58, 10, 5, SNOW, 0.72, 0.9)
    m:limb(0.55, 0.2, 0.18, 0.030, 0.55, 1.0, 0.18, 0.030, C.orange, 5)
    for k = 0, 2 do m:limb(0.55, 0.50 + k * 0.18, 0.18, 0.033, 0.55, 0.58 + k * 0.18, 0.18, 0.033, DARK, 5) end
    return m
  end
  function M.gluehstand(new)     -- Punschbude mit Lichterkette
    local m = new():prism(12, 0, 0, 0, 0.60, 0.03, 0.56, SNOW, SNOW)
    m:box(-0.46, 0.02, -0.24, 0.46, 0.30, 0.22, WOOD2)
    for k = 0, 3 do m:box(-0.46, 0.05 + k * 0.065, 0.22, 0.46, 0.095 + k * 0.065, 0.228, WOOD) end
    m:box(-0.50, 0.30, -0.26, 0.50, 0.335, 0.30, WOOD, rgb(206, 156, 104)):box(-0.46, 0.335, -0.26, 0.46, 0.66, -0.21, LIGHT)
    for s = -1, 1, 2 do m:box(s * 0.44 - 0.03, 0.335, -0.24, s * 0.44 + 0.03, 0.66, 0.22, WOOD2) end
    m:box(-0.47, 0.60, 0.19, 0.47, 0.68, 0.23, WOOD2)
    for s = -1, 1, 2 do
      K.sheet(m, SNOW, WOOD2, { 0, 0.96, -0.32 }, { 0, 0.96, 0.34 }, { s * 0.58, 0.64, 0.34 }, { s * 0.58, 0.64, -0.32 })
      for k = 0, 4 do m:ball(s * (0.05 + k * 0.115), 0.915 - k * 0.0635, 0.35, 0.024, 5, 3, ({ RED, YELLOW, GREEN, BLUE, C.pink })[k + 1]) end
    end
    K.sheet(m, WOOD, WOOD2, { -0.46, 0.66, 0.22 }, { 0.46, 0.66, 0.22 }, { 0, 0.92, 0.22 }); K.sheet(m, WOOD, WOOD, { -0.46, 0.66, -0.25 }, { 0.46, 0.66, -0.25 }, { 0, 0.92, -0.25 })
    -- Schild: dampfender Becher
    m:box(-0.13, 0.67, 0.225, 0.13, 0.83, 0.245, RED, WHITE):box(-0.045, 0.69, 0.245, 0.045, 0.76, 0.252, WHITE):box(0.045, 0.70, 0.245, 0.068, 0.74, 0.252, WHITE)
    for s = -1, 1, 2 do m:limb(s * 0.022, 0.77, 0.25, 0.006, s * 0.022 + 0.012, 0.815, 0.25, 0.004, WHITE, 3) end
    m:prism(8, -0.20, 0.12, 0.335, 0.075, 0.44, 0.080, RED, rgb(120, 20, 50))
    for k = 0, 2 do m:prism(6, 0.10 + k * 0.10, 0.20, 0.335, 0.026, 0.395, 0.030, WHITE, rgb(150, 30, 60)) end
    return m
  end
  F.add("gluehstand", { face = "track", draw = function(p, now, ph, look)
    p("gluehstand"); p("santa_grey", 0.04, 0.33, -0.05, look * 0.7, 0, sin(now * 1.8 + ph) * 0.12, 0.60); p("arm_grey", 0.18, 0.42, -0.05, 0, 0, 2.4 + sin(now * 5) * 0.4, 0.6)
    p("steam", -0.20, 0.45 + (now * 0.12) % 0.12, 0.12, 0, 0, 0, 1.0 - (now % 1) * 0.6)
  end })
  function M.steam(new) return new():ball(0, 0, 0, 0.035, 5, 3, WHITE):ball(0.03, 0.06, 0, 0.026, 5, 3, WHITE) end
  function M.woodpile(new)
    local m, cut = plinth(new(), 0.86), rgb(226, 176, 116)
    for l = 0, 3 do
      for i = 0, 5 - l do
        local x, y = (i - (5 - l) / 2) * 0.235, 0.13 + l * 0.20
        m:limb(x, y, -0.26, 0.112, x, y, 0.26, 0.112, (i % 2 == 0) and WOOD or WOOD2, 7, cut, cut); K.disc(m, x, y, 0.265, 0.045, 6, WOOD)
      end
    end
    for i = 0, 2 do m:ball((i - 1) * 0.24, 0.85, 0, 0.13, 6, 3, SNOW, 0.45, 2.0) end
    return m
  end
  function M.xmastree(new)
    local m = plinth(new(), 0.36):limb(0, 0, 0, 0.045, 0, 0.16, 0, 0.040, WOOD2, 6)
    for k, q in ipairs({ { 0.13, 0.32, 0.40, 0.15 }, { 0.31, 0.265, 0.56, 0.12 }, { 0.47, 0.205, 0.71, 0.08 }, { 0.62, 0.145, 0.90, 0.0 } }) do
      m:prism(12, 0, 0, q[1], q[2], q[3], q[4], K.stripes(FIR, FIR2), FIR, FIR2)
      for i = 0, 6 do
        local t = i * 2 * pi / 7 + k * 0.5
        m:ball(sin(t) * q[2] * 0.94, q[1] + 0.012, cos(t) * q[2] * 0.94, 0.021, 5, 3, ({ RED, YELLOW, BLUE, C.pink, SNOW })[(i + k) % 5 + 1])
      end
    end
    for i = 0, 4 do                 -- Stern
      local t = i * 2 * pi / 5
      K.sheet(m, YELLOW, LIGHT, { 0, 0.935, 0.012 }, { sin(t - 0.5) * 0.028, 0.935 + cos(t - 0.5) * 0.028, 0 }, { sin(t) * 0.070, 0.935 + cos(t) * 0.070, 0 }, { sin(t + 0.5) * 0.028, 0.935 + cos(t + 0.5) * 0.028, 0 })
    end
    gift(m, -0.22, 0.03, 0.22, 0.060, 0.10, RED, YELLOW); gift(m, 0.02, 0.03, 0.30, 0.055, 0.085, GREEN, RED); gift(m, 0.24, 0.03, 0.18, 0.062, 0.11, BLUE, WHITE)
    return m
  end
  for _, n in ipairs({ "gifts", "snowlamp", "skis", "snowcat", "snowpile", "woodpile" }) do simple(n) end
  simple("xmastree", { face = "cam", draw = function(p, now) p("xmastree", 0, 0, 0, sin(now * 0.4) * 0.3) end })

  -- ===== Katzen-GP =====

  function M.lolabowl(new)
    local a, b, kib = rgb(244, 104, 170), rgb(214, 70, 140), rgb(178, 116, 62)
    local m = new():prism(14, 0, 0, 0.0, 0.62, 0.78, 0.82, a, b):prism(14, 0, 0, 0.78, 0.86, 0.88, 0.84, rgb(255, 160, 206), kib)
    for i = 0, 10 do local t = i * 2.4; local r = 0.18 + (i % 4) * 0.15; m:ball(sin(t) * r, 0.90, cos(t) * r, 0.11, 5, 3, (i % 2 == 0) and kib or rgb(206, 142, 84), 0.8) end
    return text(m, "LOLA", 0, 0.24, 0.76, 0.32, WHITE)
  end
  function M.cattree(new)
    local plush, rope, rope2 = rgb(170, 140, 216), rgb(226, 194, 136), rgb(204, 168, 106)
    local m = new():box(-0.20, 0, -0.14, 0.20, 0.035, 0.14, plush)
    for s = -1, 1, 2 do
      local h = (s == 1) and 0.77 or 0.82
      for k = 0, 9 do m:limb(s * 0.10, 0.03 + k * h / 10, 0, 0.030, s * 0.10, 0.03 + (k + 1) * h / 10, 0, 0.030, (k % 2 == 0) and rope or rope2, 7) end
    end
    m:box(-0.24, 0.24, -0.13, 0.24, 0.265, 0.13, plush):box(-0.24, 0.51, -0.12, 0.06, 0.535, 0.12, plush):box(-0.06, 0.775, -0.12, 0.26, 0.80, 0.12, plush)
    m:limb(0.23, 0.78, 0.10, 0.004, 0.23, 0.60, 0.10, 0.004, DARK, 3):ball(0.23, 0.575, 0.10, 0.028, 6, 4, C.pink)
    for i = 0, 5 do local x = -0.20 + i * 0.075; K.sheet(m, ({ RED, YELLOW, BLUE })[i % 3 + 1], WHITE, { x, 0.505, 0.125 }, { x + 0.05, 0.505, 0.125 }, { x + 0.025, 0.455, 0.125 }) end
    return m
  end
  F.add("cattree", { face = "track", draw = function(p, now, ph, look, wild)
    p("cattree")
    local face = wild and "happy" or "open"
    K.sitter(p, "ginger", "happy", -0.13, 0.265, 0.04, 0.22, now, ph, look); K.sitter(p, "white", face, 0.12, 0.265, 0.04, 0.22, now, ph + 2, look)
    K.sitter(p, "black", "open", -0.09, 0.535, 0.02, 0.21, now, ph + 1, look); K.sitter(p, "grey", face, 0.10, 0.80, 0.02, 0.24, now, ph + 3, look)
  end })
  function M.catnip(new)
    local a, b, v = rgb(74, 160, 78), rgb(46, 122, 60), rgb(176, 122, 232)
    local m = new()
    for k = 0, 7 do K.leaf(m, k * pi / 4, 0.70, 0.17, 0.28, 0.16, a, b) end
    for i = 0, 6 do
      local t = i * 2.4
      local x, z, h = sin(t) * 0.22, cos(t) * 0.22, 0.66 + (i * 5 % 4) * 0.08
      m:limb(x * 0.5, 0, z * 0.5, 0.016, x * 1.5, h, z * 1.5, 0.012, b, 3)
      for k = 0, 2 do m:ball(x * (1.5 + k * 0.06), h + k * 0.08, z * (1.5 + k * 0.06), 0.070 - k * 0.012, 5, 3, (k == 1) and rgb(202, 160, 246) or v) end
    end
    return m
  end
  function M.cucumber(new)
    local a, b, m = rgb(92, 176, 66), rgb(62, 140, 50), new()
    local P = { { -0.90, 0.08 }, { -0.72, 0.24 }, { -0.25, 0.30 }, { 0.30, 0.30 }, { 0.75, 0.23 }, { 0.92, 0.08 } }
    for i = 1, 5 do m:limb(P[i][1], 0.32, 0, P[i][2], P[i + 1][1], 0.32, 0, P[i + 1][2], (i % 2 == 0) and a or b, 9, b, a) end
    for i = 0, 11 do local t = i * 2.4; m:ball(-0.60 + i * 0.11, 0.32 + cos(t) * 0.28, sin(t) * 0.28, 0.035, 4, 3, rgb(150, 214, 110)) end
    return m:limb(-0.90, 0.32, 0, 0.05, -1.0, 0.38, 0, 0.03, WOOD, 4)
  end
  F.add("cucumber", { face = "track", draw = function(p) p("cucumber"); p("alarm") end })
  function M.alarm(new) return new():box(0.52, 0.72, -0.05, 0.62, 0.92, 0.05, RED):box(0.52, 0.62, -0.05, 0.62, 0.68, 0.05, RED) end
  local function banner(col, str, h, tcol)
    return function(new)
      local m = new():box(-0.62, 0, -0.02, 0.62, 0.36, 0.02, col):box(-0.64, -0.015, -0.015, 0.64, 0.375, 0.015, DARK)
      return text(m, str, 0, 0.18 - h / 2, 0.024, h, tcol)
    end
  end
  M.bannerA, M.bannerB, M.bannerC = banner(RED, "MEOW!", 0.19, WHITE), banner(rgb(244, 104, 170), "LOLA 4 EVER", 0.115, WHITE), banner(BLUE, "GO GO GO!", 0.135, YELLOW)
  function M.pole(new) return new():limb(0, 0, 0, 0.014, 0, 0.44, 0, 0.014, WOOD, 4) end
  local function fans(sign, fa, fb)
    return { k = 0.95, draw = function(p, now, ph, look, wild)
      local sp = wild and 9 or 4
      local ha, hb = max(0, sin(now * sp + ph)) * (wild and 0.10 or 0.03), max(0, sin(now * sp + ph + 1.6)) * (wild and 0.10 or 0.03)
      K.sitter(p, fa, "happy", -0.36, ha, 0, 0.62, now, ph, look); K.sitter(p, fb, wild and "happy" or "open", 0.36, hb, 0, 0.62, now, ph + 2, look)
      p("pole", -0.36, 0.22 + ha, 0.13); p("pole", 0.36, 0.22 + hb, 0.13); p("banner" .. sign, 0, 0.62 + (ha + hb) * 0.5, 0.13, 0, 0, (hb - ha) * 1.2)
    end }
  end
  F.add("fansA", fans("A", "ginger", "grey")); F.add("fansB", fans("B", "black", "white")); F.add("fansC", fans("C", "grey", "ginger"))
  function M.gnome(new)
    local skin, m = rgb(250, 206, 168), new()
    m:prism(10, 0, 0, 0.04, 0.19, 0.36, 0.14, BLUE):prism(10, 0, 0, 0.17, 0.178, 0.21, 0.172, DARK):box(-0.03, 0.17, 0.155, 0.03, 0.21, 0.185, YELLOW)
    for s = -1, 1, 2 do m:ball(s * 0.08, 0.035, 0.05, 0.075, 6, 3, DARK, 0.6, 1.5) end
    m:ball(0, 0.46, 0, 0.125, 9, 6, skin):ball(0, 0.445, 0.125, 0.032, 5, 3, rgb(240, 150, 130))
    for s = -1, 1, 2 do m:ball(s * 0.045, 0.485, 0.113, 0.014, 4, 3, DARK) end
    K.sheet(m, WHITE, WHITE, { -0.115, 0.43, 0.075 }, { 0.115, 0.43, 0.075 }, { 0, 0.22, 0.19 }); K.sheet(m, WHITE, WHITE, { -0.115, 0.43, 0.075 }, { 0, 0.42, 0.135 }, { 0, 0.22, 0.19 }); K.sheet(m, WHITE, WHITE, { 0.115, 0.43, 0.075 }, { 0, 0.42, 0.135 }, { 0, 0.22, 0.19 })
    m:prism(10, 0, 0, 0.52, 0.145, 0.95, 0.0, RED, RED, RED):limb(-0.13, 0.33, 0, 0.045, -0.19, 0.18, 0.06, 0.04, BLUE, 5, nil, skin)
    return m:limb(0.12, 0.33, 0, 0.045, 0.22, 0.52, 0.04, 0.04, BLUE, 5):ball(0.23, 0.55, 0.04, 0.045, 5, 3, skin)
  end
  function M.checkflag(new)
    local m = new():limb(0, -0.12, 0, 0.012, 0, 0.42, 0, 0.010, WOOD, 4)
    for r = 0, 2 do for c = 0, 3 do local x, y = 0.01 + c * 0.062, 0.22 + r * 0.062; local col = ((r + c) % 2 == 0) and DARK or WHITE; K.sheet(m, col, col, { x, y, 0 }, { x + 0.062, y, 0 }, { x + 0.062, y + 0.062, 0 }, { x, y + 0.062, 0 }) end end
    return m
  end
  F.add("gnome", { face = "track", draw = function(p, now, ph) p("gnome"); p("checkflag", 0.24, 0.56, 0.05, 0.2, 0, sin(now * 5 + ph) * 0.35) end })
  function M.sunflower(new)
    local m = new():limb(0, 0, 0, 0.016, 0.01, 0.80, 0, 0.012, GREEN, 5)
    K.leaf(m, 0.4, 0.22, 0.07, 0.36, 0.02, GREEN, FIR); K.leaf(m, 3.4, 0.22, 0.07, 0.48, 0.02, GREEN, FIR)
    for i = 0, 11 do
      local t = i * pi / 6
      local function at(a, r, z) return { 0.01 + sin(a) * r, 0.81 + cos(a) * r, z } end
      K.sheet(m, (i % 2 == 0) and YELLOW or C.orange, YELLOW, at(t, 0.07, 0.03), at(t - 0.22, 0.13, 0.045), at(t, 0.185, 0.02), at(t + 0.22, 0.13, 0.045))
    end
    m:ball(0.01, 0.81, 0.03, 0.085, 9, 5, rgb(116, 72, 40), 1.0, 0.45)
    for s = -1, 1, 2 do m:ball(0.01 + s * 0.03, 0.825, 0.066, 0.011, 4, 3, WHITE) end
    return m
  end
  simple("lolabowl", { face = "cam", k = 0.8 }); simple("catnip")
  simple("sunflower", { draw = function(p, now, ph) p("sunflower", 0, 0, 0, sin(now * 0.7 + ph) * 0.3, 0, sin(now * 1.1 + ph) * 0.05) end, face = "cam" })

  -- ===== Lolas Traum =====

  --- Wollknaeuel mit gewickelten Baendern, Mitte bei y = 0.5
  local function woolball(a, b, d)
    return function(new)
      local m = new():ball(0, 0.5, 0, 0.44, 14, 10, function(k, i) return ((i + k * 2) % 5 < 2) and b or a end)
      for w = 0, 4 do                 -- umlaufende Faeden
        local px, py, pz
        for i = 0, 12 do
          local t, c = i * pi / 6, 0.35 + w * 0.62
          local x, y, z = sin(t) * 0.445, cos(t) * 0.445 * cos(c), cos(t) * 0.445 * sin(c)
          if px then m:limb(px, 0.5 + py, pz, 0.018, x, 0.5 + y, z, 0.018, d, 3) end
          px, py, pz = x, y, z
        end
      end
      return m
    end
  end
  M.woolP, M.woolT = woolball(rgb(244, 126, 164), rgb(230, 98, 142), rgb(190, 62, 108)), woolball(rgb(96, 206, 196), rgb(66, 178, 170), rgb(36, 134, 132))
  M.woolG, M.woolR = woolball(rgb(240, 172, 62), rgb(222, 146, 40), rgb(178, 106, 22)), woolball(rgb(232, 66, 74), rgb(208, 44, 56), rgb(156, 24, 42))
  for _, q in ipairs({ { "planetP", "woolP" }, { "planetT", "woolT" }, { "yarnball", "woolR" } }) do
    F.add(q[1], { face = "track", draw = function(p, now, ph) p(q[2], 0, 0, 0, (q[1] == "yarnball") and ph or now * 0.25 + ph) end })
  end
  function M.saturnring(new)
    local m, n = new(), 20
    for i = 0, n - 1 do
      local t, u = i * 2 * pi / n, (i + 1) * 2 * pi / n
      K.sheet(m, RED, rgb(170, 30, 44), { sin(t) * 0.60, 0, cos(t) * 0.60 }, { sin(u) * 0.60, 0, cos(u) * 0.60 }, { sin(u) * 0.72, 0, cos(u) * 0.72 }, { sin(t) * 0.72, 0, cos(t) * 0.72 })
      m:limb(sin(t) * 0.72, 0, cos(t) * 0.72, 0.02, sin(u) * 0.72, 0, cos(u) * 0.72, 0.02, rgb(255, 120, 120), 3)
    end
    return m:ball(0, -0.10, 0.70, 0.09, 8, 5, YELLOW):box(-0.05, -0.13, 0.77, 0.05, -0.115, 0.80, DARK)
  end
  F.add("saturn", { draw = function(p, now) p("woolG", 0, 0.05, 0, now * 0.2, 0, 0, 0.90); p("saturnring", 0, 0.5, 0, now * 0.35, 0.28, 0.24) end })
  function M.dreamcloud(new)
    local a, b, c = rgb(255, 246, 255), rgb(252, 228, 248), rgb(226, 204, 248)
    local m = new()
    for _, q in ipairs({ { -0.55, 0.30, 0, 0.30 }, { -0.20, 0.55, -0.05, 0.38 }, { 0.22, 0.60, 0.02, 0.34 }, { 0.58, 0.33, 0, 0.28 }, { 0.05, 0.28, 0.16, 0.34 }, { -0.28, 0.25, 0.14, 0.27 } }) do
      m:ball(q[1], q[2], q[3], q[4], 11, 7, function(k) return (k <= 2) and a or (k <= 4) and b or c end, 0.92)
    end
    return m
  end
  F.add("dreamcloud", { face = "track", shade = 0.10, draw = function(p, now, ph) p("dreamcloud", 0, 0.02 * sin(now * 0.8 + ph), 0) end })
  function M.catbasket(new)      -- grauer Korb
    local a, b, inner = rgb(168, 158, 166), rgb(146, 136, 146), rgb(232, 226, 226)
    local m = new():prism(14, 0, 0, 0.0, 0.52, 0.16, 0.60, b, inner)
    for i = 0, 13 do
      local t, u = i * 2 * pi / 14, (i + 1) * 2 * pi / 14
      local function h(v) return 0.36 + (cos(v) < 0 and -cos(v) * 0.16 or -cos(v) * 0.10) end   -- vorn niedriger
      m:limb(sin(t) * 0.55, h(t), cos(t) * 0.50, 0.125, sin(u) * 0.55, h(u), cos(u) * 0.50, 0.125, (i % 2 == 0) and a or b, 6)
      m:face(0, 0.2, 0, b, m:vert(sin(t) * 0.60, 0.05, cos(t) * 0.56), m:vert(sin(u) * 0.60, 0.05, cos(u) * 0.56), m:vert(sin(u) * 0.62, h(u), cos(u) * 0.57), m:vert(sin(t) * 0.62, h(t), cos(t) * 0.57))
    end
    return m
  end
  -- Lola: grau getigert mit weisser Schnauze und Brust
  FUR.lola = { a = rgb(186, 160, 130), b = rgb(120, 96, 74), belly = WHITE, eye = rgb(116, 190, 90) }
  function M.lolasleep(new)
    local f, m = FUR.lola, new()
    m:ball(0.10, 0.24, 0, 0.30, 11, 6, function(k, i) return (k < 5 and (i + k) % 3 == 0) and f.b or f.a end, 0.72, 0.85)
    m:limb(0.34, 0.16, 0.10, 0.075, 0.10, 0.13, 0.30, 0.060, f.b, 6):limb(0.10, 0.13, 0.30, 0.060, -0.14, 0.13, 0.30, 0.042, f.a, 6, nil, f.b)
    for s = 0, 1 do m:limb(-0.10, 0.16, 0.14 - s * 0.1, 0.055, -0.36, 0.15, 0.24 - s * 0.12, 0.050, WHITE, 6, nil, WHITE) end
    return m
  end
  M.happy_lola = function(new) return K.head(new, FUR.lola, "happy") end
  M.open_lola = function(new) return K.head(new, FUR.lola, "open") end
  F.add("catbasket", { k = 1.02, draw = function(p, now)
    local b = sin(now * 1.2)
    p("catbasket"); p("lolasleep", 0.04, 0.17, 0, 0, 0, 0, 1 + b * 0.025); p("happy_lola", -0.20, 0.32 + b * 0.008, 0.16, 0.05, 0.20, 0.18, 1.0)
  end })
  function M.rocket(new)
    local cb, cb2 = rgb(204, 156, 104), rgb(178, 128, 78)
    local m = new():prism(10, 0, 0, 0.17, 0.135, 0.30, 0.150, K.stripes(cb, cb2), DARK, DARK):prism(10, 0, 0, 0.30, 0.150, 0.60, 0.145, K.stripes(cb, cb2)):prism(10, 0, 0, 0.60, 0.145, 0.76, 0.125, K.stripes(cb, cb2))
    m:prism(10, 0, 0, 0.75, 0.140, 0.88, 0.085, K.stripes(BLUE, rgb(44, 96, 196)), BLUE, BLUE):prism(10, 0, 0, 0.88, 0.085, 1.0, 0.0, K.stripes(BLUE, rgb(44, 96, 196)))
    for i = 0, 3 do
      local t = i * pi / 2 + pi / 4
      local s, c = sin(t), cos(t)
      K.sheet(m, RED, rgb(180, 30, 44), { s * 0.13, 0.42, c * 0.13 }, { s * 0.13, 0.19, c * 0.13 }, { s * 0.29, 0.08, c * 0.29 }, { s * 0.27, 0.27, c * 0.27 })
    end
    for i = 0, 4 do local t = i * 1.3 - 2.4; m:ball(sin(t) * 0.112, 0.82, cos(t) * 0.112, 0.016, 4, 3, YELLOW) end
    m:hoop(0, 0.56, 0.135, 0.092, 0.016, "z", 12, STEEL); K.disc(m, 0, 0.56, 0.149, 0.088, 12, rgb(60, 76, 116))
    return text(m, "LOLA-1", 0, 0.33, 0.152, 0.040, DARK)
  end
  function M.flame(new)
    return new():prism(8, 0, 0, -0.16, 0.0, -0.02, 0.080, C.orange, C.orange):prism(8, 0, 0, -0.02, 0.080, 0.02, 0.060, C.orange):prism(6, 0, 0.0, -0.09, 0.0, 0.0, 0.086, YELLOW, YELLOW)
  end
  F.add("rocket", { sway = 1, draw = function(p, now)
    local y = sin(now * 1.1) * 0.012
    p("rocket", 0, y, 0, sin(now * 0.5) * 0.2); p("flame", 0, 0.17 + y, 0, now * 9, 0, 0, 0.9 + sin(now * 27) * 0.18); p("open_lola", 0, 0.505 + y, 0.115, sin(now * 0.5) * 0.2, 0, sin(now * 1.5) * 0.1, 0.36)
  end })
  local function star(m, x, y, r, a, col, col2)
    for i = 0, 4 do
      local t = a + i * 2 * pi / 5
      local function at(v, q, z) return { x + sin(v) * q, y + cos(v) * q, z } end
      K.sheet(m, (i % 2 == 0) and col or col2, col, at(t, 0, 0.012), at(t - 0.63, r * 0.45, 0), at(t, r, 0), at(t + 0.63, r * 0.45, 0))
    end
  end
  function M.ringstar(new)
    local m = new()
    for i = 0, 13 do local t = i * pi / 7; star(m, sin(t) * 0.44, 0.5 + cos(t) * 0.44, 0.075, t, (i % 2 == 0) and YELLOW or rgb(255, 250, 206), (i % 2 == 0) and C.orange or LIGHT) end
    return m
  end
  F.add("ringstar", { sway = 1, pivot = 0.5, draw = function(p) p("ringstar") end })

  -- ===== Tierarzt =====

  function M.gymball(new)
    return new():ball(0, 0.50, 0, 0.48, 14, 9, function(k, i) return (k == 2 or k == 5 or k == 8) and rgb(48, 112, 220) or ((i + k) % 7 == 0 and k < 4) and rgb(150, 196, 255) or rgb(76, 146, 240) end)
  end
  function M.mopbucket(new)
    local m = new():prism(12, 0, 0, 0, 0.23, 0.50, 0.31, BLUE):prism(12, 0, 0, 0.50, 0.335, 0.56, 0.335, rgb(110, 170, 250), rgb(220, 244, 255))
    for i = 0, 7 do local t = i * 2.4; m:ball(sin(t) * (0.08 + i * 0.022), 0.56 + (i % 3) * 0.03, cos(t) * (0.08 + i * 0.022), 0.095, 6, 4, (i % 2 == 0) and WHITE or rgb(226, 244, 255)) end
    m:limb(0.05, 0.40, 0, 0.026, 0.30, 0.99, -0.05, 0.026, WOOD, 5)
    for i = 0, 5 do local t, u = i * pi / 6 - pi / 2, (i + 1) * pi / 6 - pi / 2; m:limb(sin(t) * 0.34, 0.50 - cos(t) * 0.20, cos(t) * 0.12 + 0.24, 0.012, sin(u) * 0.34, 0.50 - cos(u) * 0.20, cos(u) * 0.12 + 0.24, 0.012, STEEL, 3) end
    return m
  end
  function M.magazines(new)
    local a = rgb(206, 156, 100)
    local m = new():box(-0.28, 0, -0.14, 0.28, 0.04, 0.16, WOOD):box(-0.28, 0.04, 0.12, 0.28, 0.50, 0.16, a):box(-0.28, 0.04, -0.14, -0.25, 0.70, 0.13, a):box(0.25, 0.04, -0.14, 0.28, 0.70, 0.13, a):box(-0.28, 0.04, -0.17, 0.28, 0.74, -0.14, WOOD)
    for i, c in ipairs({ RED, BLUE, YELLOW }) do m:box(-0.23 + (i - 1) * 0.155, 0.06, -0.10 + i * 0.05, -0.09 + (i - 1) * 0.155, 1.0 - i * 0.045, -0.07 + i * 0.05, c, WHITE) end
    K.disc(m, 0, 0.24, 0.165, 0.065, 8, WOOD2, 1.1)          -- Pfote
    for k = -1, 1 do K.disc(m, k * 0.075, 0.345 - math.abs(k) * 0.02, 0.165, 0.030, 6, WOOD2) end
    return m
  end
  function M.monstera(new)
    local G1, G2 = rgb(58, 160, 80), rgb(34, 118, 60)
    return K.potted(new(), rgb(222, 122, 76), rgb(238, 146, 98), 0.33, 0.185,
      { { 0.36, 0.36, 0.13, 4, 0.10, 0.10 }, { 0.44, 0.33, 0.13, 4, 0.18, 0.06 }, { 0.52, 0.25, 0.11, 4, 0.22, -0.02 }, { 0.56, 0.16, 0.08, 3, 0.24, -0.14 } }, 0.62)
  end
  function M.rabbit(new)
    local w, g, m = rgb(254, 252, 250), rgb(232, 226, 228), new()
    m:ball(0, 0.20, -0.02, 0.20, 11, 6, function(_, i) return (i % 5 == 0) and g or w end, 1.0, 0.9)
    for s = -1, 1, 2 do m:ball(s * 0.12, 0.055, 0.12, 0.075, 7, 4, w, 0.72, 1.7):ball(s * 0.12, 0.065, 0.235, 0.030, 5, 3, PINK, 1, 0.5):limb(s * 0.07, 0.27, 0.12, 0.045, s * 0.05, 0.14, 0.18, 0.038, w, 5, nil, g) end
    return m:ball(0, 0.16, -0.21, 0.07, 6, 4, w)
  end
  function M.rabbithead(new)
    local w, m = rgb(254, 252, 250), new():ball(0, 0.13, 0, 0.175, 12, 7, rgb(254, 252, 250), 0.88, 0.92)
    for s = -1, 1, 2 do
      m:ball(s * 0.068, 0.14, 0.138, 0.036, 7, 4, DARK, 1.15, 0.6):ball(s * 0.068 + 0.012, 0.158, 0.158, 0.011, 4, 3, WHITE):ball(s * 0.10, 0.075, 0.128, 0.026, 5, 3, PINK, 0.7, 0.4)
    end
    return m:ball(0, 0.088, 0.162, 0.016, 5, 3, K.NOSE)
  end
  function M.rabbitear(new)
    local m = new():ball(0, 0.16, 0, 0.17, 7, 6, rgb(254, 252, 250), 1.0, 0.36)
    for i = 3, #m.v, 3 do m.v[i - 2] = m.v[i - 2] * 0.36 end
    m:face(0, 0.16, -1, PINK, m:vert(-0.025, 0.06, 0.057), m:vert(0.025, 0.06, 0.057), m:vert(0.022, 0.24, 0.052), m:vert(-0.022, 0.24, 0.052))
    return m
  end
  function M.patch(new) return new():box(-0.045, 0.13, 0.055, 0.045, 0.175, 0.068, rgb(240, 196, 150)):box(-0.013, 0.13, 0.066, 0.013, 0.175, 0.071, rgb(255, 224, 190)) end
  F.add("rabbit", { face = "track", draw = function(p, now, ph, look)
    local tw = max(0, sin(now * 1.1 + ph)) ^ 6 * sin(now * 22) * 0.16
    p("rabbit"); p("rabbithead", 0, 0.36, 0.05, look, 0, sin(now * 0.9) * 0.05)
    p("rabbitear", 0.075, 0.60, 0.04, look, 0, -0.14 + tw); p("rabbitear", -0.075, 0.60, 0.04, look, 0, 0.14 - tw); p("patch", 0.075, 0.60, 0.04, look, 0, -0.14 + tw)
  end })
  simple("gymball"); simple("mopbucket"); simple("magazines"); simple("monstera")

  for key, name in pairs({ j8CarA = "snowcarA", j8CarB = "snowcarB", j8Gifts = "gifts", j8Hochsitz = "hochsitz", j8Lantern = "snowlamp", j8RoofCat = "roofcat", j8Skis = "skis",
    j8SnowCat = "snowcat", j8SnowPile = "snowpile", j8Snowman = "snowman", j8Stand = "gluehstand", j8Thrower = "thrower", j8Woodpile = "woodpile", j8XmasTree = "xmastree",
    k9Bowl = "lolabowl", k9CatTree = "cattree", k9Catnip = "catnip", k9Cucumber = "cucumber", k9FansA = "fansA", k9FansB = "fansB", k9FansC = "fansC", k9Gnome = "gnome",
    k9Sunflower = "sunflower", yarn = "yarnball", z10Basket = "catbasket", z10Cloud = "dreamcloud", z10PlanetP = "planetP", z10PlanetT = "planetT", z10RingStar = "ringstar",
    z10Rocket = "rocket", z10Saturn = "saturn", z11Ball = "gymball", z11Bucket = "mopbucket", z11Magazines = "magazines", z11Plant = "monstera", z11Rabbit = "rabbit" }) do F.map[key] = name end
end
