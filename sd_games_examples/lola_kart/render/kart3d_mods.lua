-- Lola-Kart 3D · Raeder, Lenkrad, Heck- und Motor-Mods als 3D-Modelle (Nummern wie MODS.LIST in core/mods.lua)
--
--   MOD.wheel(art)            Rad: 1 bis 6 wie die Mods (1 = Serie), 7 bis 10 Serienraeder einzelner Karts
--   MOD.radius(art)           sein Halbmesser zu 0,42 m
--   MOD.steering(stil)        Lenkrad: nil Rennlenkrad, "wood", "gold"
--   MOD.tail(P, art) / MOD.motor(P, art)   Teile 2 bis 6, P = Lackfarbe, Masse fuer den Klassik-Flitzer
--   MOD.shadow()              dunkler Fleck unter dem Kart
return function(G)
  local sin, cos, pi, sqrt, floor, min, max, abs = math.sin, math.cos, math.pi, math.sqrt, math.floor, math.min, math.max, math.abs
  local K, KART = G.K3KIT, G.K3KART
  local rgb, seg, tint, skin, lathe, tube, ellipsoid, outline, section = gfx.rgb, K.seg, K.tint, K.skin, K.lathe, K.tube, K.ellipsoid, K.outline, K.section
  local wing, plates, C = KART.wing, KART.plates, KART.C
  local TYRE, TYRE2 = rgb(82, 82, 94), rgb(62, 61, 72)
  local STEEL, CHROME, DARK, GREY, WHITE, GOLD, BLACK = C.STEEL, C.CHROME, C.DARK, C.GREY, C.WHITE, C.GOLD, C.BLACK
  local MOD = {}
  G.K3MOD = MOD
  local new = G.M3.newMesh

  -- ===== Raeder =====

  -- { Felge, Farbe der Speichen, Zahl der Speichen, Breite, Radius, Stollen, Zierring, Nabe }
  local RED = rgb(222, 44, 52)
  local RIM = {
    { rgb(128, 132, 146), rgb(172, 176, 190), 5, 1.00, 1.00 },
    { rgb(196, 204, 218), WHITE, 10, 1.05, 1.03 },                                 -- Sportfelgen
    { rgb(150, 112, 58), GOLD, 6, 1.18, 1.14, 11 },                                -- Offroad-Stollen
    { rgb(150, 70, 200), rgb(222, 130, 250), 6, 1.10, 1.00 },                      -- Driftreifen
    { rgb(210, 214, 222), WHITE, 8, 1.00, 1.06, 14 },                              -- Rallyereifen
    { DARK, rgb(110, 112, 126), 7, 1.30, 1.02, nil, GOLD },                        -- Formel-1-Slicks
    { STEEL, CHROME, 0, 1.00, 1.00 },                                              -- schlichte Scheibe
    { GREY, STEEL, 0, 1.18, 1.00, 12 },                                            -- Buggy: grobe Stollen, Stahlfelge
    { GOLD, GOLD, 7, 1.00, 1.00, nil, nil, RED },                                  -- Kaiserwanne: goldene Speichen, rote Nabe
    { rgb(226, 230, 238), WHITE, 6, 1.00, 1.00, nil, nil, RED },                   -- Boot: weisse Speichen, rote Nabe
  }
  function MOD.radius(art) return RIM[art][5] end

  --- Rad um die Querachse, Aussenseite +x (links wird es umgedreht)
  function MOD.wheel(art)
    local q = RIM[art]
    local m, w, R, n = new(), 0.17 * q[4], 0.42 * q[5], seg(18)
    local ring = q[7] or TYRE
    lathe(m, "x", 0, 0, 0, n, { { -w, R * 0.80, TYRE }, { -w * 0.72, R * 0.97, TYRE2 }, { 0, R, TYRE2 }, { w * 0.72, R * 0.97, TYRE }, { w, R * 0.86, ring }, { w * 1.02, R * 0.78, TYRE }, { w, R * 0.64, q[1] } }, DARK)
    if q[6] then
      for i = 1, q[6] do
        local a = i * 2 * pi / q[6]
        for s = -1, 1, 2 do
          local b, r0, r1, x0, x1, h = a + s * pi / q[6] / 2, R * 0.94, R * 1.10, s * w * 0.10, s * w * 1.04, 0.42 * pi / q[6]
          local id = {}
          for _, p in ipairs({ { x0, r0, -h }, { x1, r0, -h }, { x1, r0, h }, { x0, r0, h }, { x0, r1, -h * 0.8 }, { x1, r1 * 0.97, -h * 0.8 }, { x1, r1 * 0.97, h * 0.8 }, { x0, r1, h * 0.8 } }) do
            id[#id + 1] = m:vert(p[1], cos(b + p[3]) * p[2], sin(b + p[3]) * p[2])
          end
          local cx, cy, cz = (x0 + x1) / 2, cos(b) * R, sin(b) * R
          m:face(cx, cy, cz, C.TREAD, id[5], id[6], id[7], id[8])
          m:face(cx, cy, cz, TYRE, id[1], id[2], id[6], id[5]) m:face(cx, cy, cz, TYRE, id[4], id[3], id[7], id[8])
          m:face(cx, cy, cz, TYRE, id[2], id[3], id[7], id[6]) m:face(cx, cy, cz, TYRE, id[1], id[4], id[8], id[5])
        end
      end
    end
    outline(m, 0.024)
    -- Felgenschuessel, Speichen, Nabe
    lathe(m, "x", 0, 0, 0, n, { { w * 1.01, R * 0.66, q[1] }, { w * 0.45, R * 0.58, tint(q[1], -0.55) } })
    local c = m:vert(w * 0.45, 0, 0)
    local p = {}
    for i = 1, n do local a = i * 2 * pi / n; p[i] = m:vert(w * 0.45, cos(a) * R * 0.60, sin(a) * R * 0.60) end
    for i = 1, n, 2 do m:face(-1, 0, 0, DARK, c, p[i], p[i % n + 1], p[(i + 1) % n + 1]) end
    if q[3] == 0 then                                  -- Scheibe mit Schraubenkranz
      lathe(m, "x", 0, 0, 0, n, { { w * 0.60, R * 0.50, q[1] }, { w * 0.92, R * 0.30, q[2] }, { w * 0.93, R * 0.24, tint(q[1], -0.35) } }, nil, tint(q[1], -0.35))
      for i = 1, K.fine and 5 or 0 do local a = i * 2 * pi / 5; ellipsoid(m, { w * 0.70, cos(a) * R * 0.44, sin(a) * R * 0.44, 0.02, 0.022, 0.022 }, 5, 3, DARK) end
    end
    for i = 1, q[3] do
      local a, h = i * 2 * pi / q[3], (q[3] == 5 and 1.25 or 0.9) / q[3]
      local function at(r, t, x) return m:vert(x, cos(a + t) * r, sin(a + t) * r) end
      m:face(-1, 0, 0, q[2], at(R * 0.16, -1.1, w * 0.98), at(R * 0.16, 1.1, w * 0.98), at(R * 0.63, h * 0.62, w * 0.94), at(R * 0.63, -h * 0.62, w * 0.94))
    end
    lathe(m, "x", 0, 0, 0, 7, { { w * 0.90, R * 0.19, q[8] or q[2] }, { w * 1.14, R * 0.13, q[8] or q[2] } }, nil, q[8] or q[7] or CHROME)
    return m
  end

  --- Schatten am Boden: deckend dunkel, deshalb nur zwischen den Raedern
  function MOD.shadow()
    local m, K = new(), G.FOLK.K
    K.flat(m, 0, 0, 0, 1.06, 1.26, seg(20), rgb(34, 36, 46))
    return m
  end

  -- ===== Lenkrad =====

  --- Kranz mit Polster, drei Speichen und Hupknopf (Pfote)
  function MOD.steering(style)
    local m, p, n = new(), {}, seg(16)
    local a, b = DARK, rgb(66, 66, 80)
    if style == "wood" then a, b = rgb(120, 72, 42), rgb(156, 98, 58) elseif style == "gold" then a, b = GOLD, rgb(255, 226, 130) end
    for i = 0, n do local t = i * 2 * pi / n; p[i + 1] = { sin(t) * 0.235, cos(t) * 0.235, 0, 0.036 } end
    tube(m, p, seg(8), function(k) return k % 4 < 2 and b or a end)
    outline(m, 0.012)
    for i = 0, 2 do local t = i * 2 * pi / 3 + pi; m:limb(0, 0, 0.01, 0.034, sin(t) * 0.22, cos(t) * 0.22, 0, 0.022, STEEL, 4) end
    lathe(m, "z", 0, 0, 0, seg(11), { { 0.10, 0.05, DARK }, { 0.04, 0.085, STEEL }, { -0.045, 0.080, CHROME } }, DARK, CHROME)
    K.paw(m, 0, 0, -0.048, { 0, 0, -1 }, 0.055, rgb(226, 52, 70))
    -- Lenksaeule
    tube(m, { { 0, 0, 0.08, 0.035 }, { 0, -0.03, 0.34, 0.035 } }, 5, GREY)
    return m
  end

  -- ===== Heck =====

  function MOD.tail(P, art)
    local m, hi, lo = new(), tint(P, 0.22), tint(P, -0.35)
    if art == 2 then
      local a, b = {}, {}
      for i = -4, 4 do
        local x = i / 4 * 0.66
        local y = 0.93 - abs(i) * 0.02
        a[#a + 1], b[#b + 1] = { x, y - 0.05, -1.12 }, { x, y + 0.20, -1.60 }
      end
      for i = 1, 8 do G.FOLK.K.sheet(m, abs(i - 4.5) < 1 and WHITE or hi, lo, a[i], a[i + 1], b[i + 1], b[i]) end
      m:box(-0.60, 0.72, -1.48, 0.60, 0.88, -1.34, lo)
      for i = 1, 8 do m:limb(b[i][1], b[i][2], b[i][3], 0.035, b[i + 1][1], b[i + 1][2], b[i + 1][3], 0.035, P, 4) end
    elseif art == 3 then
      local L = { { -0.62, 0.80, -1.02, 0.055 }, { -0.60, 1.55, -1.10, 0.055 }, { -0.42, 1.80, -1.12, 0.055 }, { 0.42, 1.80, -1.12, 0.055 }, { 0.60, 1.55, -1.10, 0.055 }, { 0.62, 0.80, -1.02, 0.055 } }
      tube(m, L, seg(8), STEEL)
      for s = -1, 1, 2 do tube(m, { { s * 0.58, 1.50, -1.10, 0.045 }, { s * 0.56, 0.74, -1.44, 0.045 } }, 6, STEEL) end
      -- Ersatzrad und Zusatzlampen (aussen und hinten hell, sonst sehen sie auf dem Hinterkopf wie Augen aus)
      lathe(m, "z", 0, 1.20, -1.32, seg(16), { { 0.12, 0.20, DARK }, { 0.11, 0.34, TYRE2 }, { 0, 0.38, TYRE }, { -0.11, 0.34, TYRE2 }, { -0.12, 0.20, rgb(150, 112, 58) } }, DARK, rgb(176, 136, 76))
      outline(m, 0.026)
      lathe(m, "z", 0, 1.20, -1.45, 6, { { 0, 0.09, GOLD }, { -0.04, 0.06, GOLD } }, nil, GOLD)
      for i = -1, 1, 2 do lathe(m, "z", i * 0.44, 1.86, -1.10, 8, { { -0.06, 0.05, STEEL }, { 0.04, 0.09, GOLD } }, STEEL, rgb(255, 244, 180)) end
    elseif art == 4 then
      wing(m, 1.52, -1.42, 0.98, 0.40, 0.06, DARK, GREY) plates(m, 0.99, 1.36, 1.74, -1.66, -1.18, P)
      for s = -1, 1, 2 do m:box(s * 0.36 - 0.035, 0.78, -1.44, s * 0.36 + 0.035, 1.52, -1.30, STEEL) end
      outline(m, 0.028)
      m:box(-0.95, 1.625, -1.635, 0.95, 1.665, -1.605, GOLD)
    elseif art == 5 then
      local r = {}
      for k, s in ipairs({ { -0.92, 0.60, 0.34, 0.98 }, { -1.30, 0.56, 0.34, 1.02 }, { -1.70, 0.40, 0.38, 0.94 }, { -2.05, 0.16, 0.48, 0.74 } }) do r[k] = section(s[1], s[2], s[3], s[4], nil, s[2] * 0.22) end
      skin(m, r, function(_, i) return i == 12 and WHITE or (i == 1 or i == 11) and hi or (i > 3 and i < 9) and lo or P end, P, lo)
      m:limb(0, 0.96, -1.10, 0.03, 0, 1.52, -1.78, 0.03, hi, 5):limb(0, 1.52, -1.78, 0.03, 0, 1.52, -1.98, 0.03, WHITE, 5)
      outline(m, 0.026)
      G.FOLK.K.sheet(m, P, P, { 0, 0.95, -1.10 }, { 0, 1.52, -1.78 }, { 0, 1.52, -1.98 }, { 0, 0.80, -1.92 })
    else
      wing(m, 1.44, -1.40, 0.80, 0.34, 0.05, P, hi) wing(m, 1.64, -1.56, 0.80, 0.24, 0.05, WHITE, WHITE) wing(m, 1.02, -1.46, 0.60, 0.24, 0.04, P, hi)
      plates(m, 0.82, 0.96, 1.80, -1.72, -1.20, P)
      m:box(-0.05, 0.76, -1.46, 0.05, 1.44, -1.30, DARK)
      outline(m, 0.028)
      m:box(-0.06, 0.62, -1.50, 0.06, 0.74, -1.42, rgb(255, 60, 90))
    end
    return m
  end

  -- ===== Motor =====

  function MOD.motor(P, art)
    local m = new()
    if art == 2 then                                  -- V6: Zylinderbaenke mit sechs Trichtern
      m:box(-0.40, 0.86, -1.34, 0.40, 1.04, -0.98, GREY, STEEL)
      for s = -1, 1, 2 do m:box(s * 0.27 - 0.13, 1.02, -1.32, s * 0.27 + 0.13, 1.16, -1.00, GOLD, tint(GOLD, 0.35)) end
      for i = -1, 1 do for s = -1, 1, 2 do lathe(m, "y", s * 0.12, 1.06, -1.16 + i * 0.12, seg(8), { { 0, 0.045, STEEL }, { 0.18, 0.05, CHROME }, { 0.25, 0.085, CHROME }, { 0.22, 0.04, BLACK } }, nil, BLACK) end end
      outline(m, 0.020)
    elseif art == 3 then                              -- Lkw-Diesel: Block mit zwei Schornsteinen
      m:box(-0.42, 0.84, -1.38, 0.42, 1.16, -0.98, GREY, tint(GREY, 0.2))
      for s = -1, 1, 2 do
        lathe(m, "y", s * 0.56, 0.62, -1.16, seg(9), { { 0, 0.07, STEEL }, { 0.40, 0.07, STEEL }, { 0.42, 0.10, GREY }, { 0.92, 0.10, GREY }, { 0.94, 0.07, CHROME }, { 1.30, 0.07, CHROME } }, STEEL)
        tube(m, { { s * 0.56, 1.90, -1.16, 0.07 }, { s * 0.57, 1.98, -1.19, 0.075 }, { s * 0.58, 2.06, -1.30, 0.085 } }, seg(9), CHROME, nil, BLACK)
      end
      outline(m, 0.022)
      for i = -3, 3 do m:box(i * 0.10 - 0.02, 0.90, -1.40, i * 0.10 + 0.02, 1.10, -1.38, DARK) end
    elseif art == 4 then                              -- Offroad-V8 mit Schnorchel
      m:box(-0.38, 0.86, -1.34, 0.38, 1.10, -0.98, DARK, GREY):box(-0.22, 1.08, -1.28, 0.22, 1.24, -1.04, STEEL, CHROME)
      tube(m, { { 0.40, 1.00, -1.10, 0.06 }, { 0.60, 1.02, -1.06, 0.06 }, { 0.68, 1.16, -1.02, 0.06 }, { 0.68, 1.92, -0.98, 0.06 } }, seg(8), DARK)
      m:box(0.58, 1.90, -1.06, 0.78, 2.10, -0.86, DARK, DARK)
      outline(m, 0.022)
      m:box(0.61, 1.93, -0.86, 0.75, 2.07, -0.84, GOLD):box(0.61, 1.93, -1.08, 0.75, 2.07, -1.06, GOLD)
      for i = -1, 1 do m:box(i * 0.13 - 0.03, 1.24, -1.26, i * 0.13 + 0.03, 1.27, -1.06, BLACK) end
    elseif art == 5 then                              -- Elektro: Akku mit Kabeln
      local CY, GR = rgb(96, 216, 236), rgb(52, 196, 84)
      m:box(-0.40, 0.86, -1.36, 0.40, 1.24, -1.00, CY, tint(CY, 0.45))
      for s = -1, 1, 2 do
        lathe(m, "y", s * 0.24, 1.24, -1.18, 8, { { 0, 0.06, STEEL }, { 0.08, 0.06, CHROME } }, nil, CHROME)
        tube(m, { { s * 0.24, 1.34, -1.18, 0.035 }, { s * 0.46, 1.36, -1.18, 0.035 }, { s * 0.56, 1.16, -1.16, 0.035 }, { s * 0.56, 0.72, -1.12, 0.035 } }, 6, GR)
      end
      outline(m, 0.022)
      m:box(-0.41, 0.98, -1.37, 0.41, 1.01, -0.99, tint(CY, -0.4))
      G.FOLK.K.sheet(m, GOLD, GOLD, { 0.05, 1.20, -1.375 }, { -0.11, 1.04, -1.375 }, { 0.00, 1.04, -1.375 })
      G.FOLK.K.sheet(m, GOLD, GOLD, { -0.05, 0.90, -1.375 }, { 0.11, 1.07, -1.375 }, { 0.00, 1.07, -1.375 })
    elseif art == 6 then                              -- Formel 1: hohe Airbox mit Finne
      local r = {}
      for k, s in ipairs({ { -0.80, 0.22, 1.10, 1.94 }, { -1.02, 0.22, 0.96, 1.90 }, { -1.30, 0.17, 0.86, 1.60 }, { -1.56, 0.08, 0.80, 1.12 } }) do
        r[k] = section(s[1], s[2], s[3], s[4], nil, s[2] * 0.40)
      end
      skin(m, r, function(_, i) return i == 12 and WHITE or i > 3 and i < 9 and tint(P, -0.2) or P end, BLACK, P)
      outline(m, 0.024)
      lathe(m, "z", 0, 0.62, -1.50, seg(10), { { 0.2, 0.12, STEEL }, { -0.08, 0.15, CHROME }, { -0.085, 0.11, BLACK } }, nil, BLACK)
    end
    return m
  end
end
