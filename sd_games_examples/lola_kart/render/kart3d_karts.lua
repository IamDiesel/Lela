-- Lola-Kart 3D · Die elf Karts als 3D-Modelle, nach den gemalten Vorlagen gebaut
--
--   KART.spec(id)               wo Raeder, Sitz, Lenkrad, Auspuff und Fahrzeugmods sitzen
--   KART.build(id, teil, lack)  Mesh eines Teils oder nil: "shell" Karosserie, "tail" Serienheck, "spin1", "spin2" Drehteile
--   KART.lamps                  Leuchtfarben
--
-- Masse: Meter, Boden bei y = 0, Fahrtrichtung +z, rechts +x. Das Lackfeld P ersetzt ueberall das Rot der Vorlagen.
return function(G)
  local sin, cos, pi, sqrt, floor, min, max, abs = math.sin, math.cos, math.pi, math.sqrt, math.floor, math.min, math.max, math.abs
  local K = G.K3KIT
  local rgb, seg, tint, tube, lathe, ball, outline, loft, hull = gfx.rgb, K.seg, K.tint, K.tube, K.lathe, K.ellipsoid, K.outline, K.loft, K.hull
  local KART = {}
  G.K3KART = KART

  local C = {
    STEEL = rgb(150, 156, 170), CHROME = rgb(214, 220, 230), DARK = rgb(44, 42, 52), GREY = rgb(98, 100, 114), WHITE = rgb(250, 250, 252),
    GOLD = rgb(246, 196, 56), GOLD2 = rgb(196, 140, 34), BLACK = rgb(24, 22, 30), SEAT = rgb(58, 58, 70), SEAT2 = rgb(78, 78, 92), LAMP = rgb(255, 236, 150),
    TAIL = rgb(255, 92, 78), CARD = rgb(208, 160, 104), CARD2 = rgb(178, 130, 80), TAPE = rgb(232, 200, 150), WOOD = rgb(178, 116, 62), WOOD2 = rgb(146, 90, 46), WOOD3 = rgb(206, 146, 84),
    LED = rgb(74, 220, 250), TREAD = rgb(106, 104, 114),
  }
  KART.C = C
  local STEEL, CHROME, DARK, GREY, WHITE, GOLD, GOLD2, BLACK = C.STEEL, C.CHROME, C.DARK, C.GREY, C.WHITE, C.GOLD, C.GOLD2, C.BLACK

  -- ===== Steckbriefe =====
  -- wheels: { halbe Spur, z, Groesse } vorn und hinten; rim: Felge ab Werk (kart3d_mods.lua); seat: Sitzflaeche { y, z }
  -- wheel: Lenkrad { y, z, Neigung, Radius, Art }; pipes: Muendungen { x, y, z }; tail / motor: Versatz { x, y, z, Groesse } fuer die Mods
  local SPEC = {
    classic = { wheels = { { 1.02, 1.06, 0.92 }, { 1.06, -1.00, 1.00 } }, rim = 1, seat = { 0.57, -0.20 }, wheel = { 1.06, 0.40, 0.46, 0.235 }, pipes = { { 0.40, 0.42, -1.66 }, { -0.40, 0.42, -1.66 } } },
    zoomie = { wheels = { { 0.98, 1.10, 0.93 }, { 1.02, -1.00, 0.97 } }, rim = 1, seat = { 0.53, -0.18 }, wheel = { 1.03, 0.40, 0.46, 0.235 }, pipes = { { 0.40, 0.42, -1.80 }, { -0.40, 0.42, -1.80 } }, tail = { 0, 0.06, -0.10 }, motor = { 0, 0.04, 0 } },
    karton = { wheels = { { 1.04, 0.98, 0.98 }, { 1.06, -0.98, 1.0 } }, rim = 7, seat = { 0.58, -0.22 }, wheel = { 1.10, 0.40, 0.40, 0.235 }, pipes = { { -0.34, 0.52, -1.72 } }, tail = { 0, 0.06, 0.12 }, motor = { 0, 0.14, 0.06 } },
    buggy = { wheels = { { 1.06, 1.06, 1.06 }, { 1.10, -1.00, 1.13 } }, rim = 8, seat = { 0.67, -0.18 }, wheel = { 1.18, 0.40, 0.44, 0.235 }, pipes = { { 0.36, 0.58, -1.70 }, { -0.36, 0.58, -1.70 } }, tail = { 0, 0.26, 0.00 }, motor = { 0, 0.20, 0.06 } },
    gokart = { wheels = { { 0.98, 0.98, 0.86 }, { 1.02, -1.00, 0.98 } }, rim = 7, seat = { 0.52, -0.20 }, wheel = { 1.04, 0.42, 0.50, 0.235 }, pipes = { { 0.40, 1.00, -1.50 }, { -0.40, 1.00, -1.50 } }, tail = { 0, 0.02, -0.06 }, motor = { 0, 0.10, -0.06 } },
    cart = { wheels = { { 0.98, 1.02, 0.86 }, { 1.04, -0.92, 1.0 } }, rim = 7, seat = { 0.60, -0.40 }, wheel = { 1.14, 0.18, 0.44, 0.225 }, pipes = { { 0.46, 0.30, -1.36 }, { -0.46, 0.30, -1.36 } }, tail = { 0, 0.52, 0.06 }, motor = { 0, 0.20, 0.00 } },
    sauger = { wheels = { { 0.98, 0.86, 0.84 }, { 1.06, -0.84, 0.98 } }, rim = 7, seat = { 0.40, -0.14 }, wheel = { 1.06, 0.46, 0.46, 0.235 }, pipes = { { 0.36, 1.05, -1.66 }, { -0.36, 1.05, -1.66 } }, tail = { 0, 0.04, 0.02 }, motor = { 0, 0.02, 0.10 } },
    sled = { seat = { 0.74, -0.32 }, runners = true, wheel = { 1.28, 0.28, 0.44, 0.235, "wood" }, pipes = { { -0.62, 1.66, -1.36 } }, tail = { 0, 0.30, 0.00 }, motor = { 0, 0.34, -0.02 } },
    rocket = { wheels = { { 0.96, 0.98, 0.88 }, { 1.02, -0.94, 1.02 } }, rim = 7, seat = { 0.77, -0.14 }, wheel = { 1.28, 0.38, 0.44, 0.225 }, pipes = { { 0, 0.74, -1.86 } }, tail = { 0, 0.30, 0.10 }, motor = { 0, 0.34, 0.20 } },
    tub = { wheels = { { 1.02, 0.92, 0.96 }, { 1.06, -0.90, 1.06 } }, rim = 9, seat = { 0.62, -0.24 }, wheel = { 1.26, 0.40, 0.44, 0.235 }, pipes = { { 0.32, 0.97, -1.62 }, { -0.32, 0.97, -1.62 } }, tail = { 0, 0.44, 0.00 }, motor = { 0, 0.46, 0.04 } },
    boat = { wheels = { { 1.00, 0.94, 0.90 }, { 1.06, -0.90, 1.02 } }, rim = 10, seat = { 0.84, -0.28 }, wheel = { 1.36, 0.28, 0.44, 0.225, "gold" }, pipes = { { 0.46, 0.66, -1.52 }, { -0.46, 0.66, -1.52 } }, tail = { 0, 0.26, 0.00 }, motor = { 0, 0.30, 0.10 } },
  }
  function KART.spec(id) return SPEC[id] end

  -- ===== Wiederkehrende Teile =====

  local function pipe(m, x, y, z, r, len, col)
    return lathe(m, "z", x, y, z, seg(10), { { len, r * 0.82, STEEL }, { len * 0.45, r * 0.90, STEEL }, { len * 0.40, r, col or CHROME }, { 0, r * 1.08, col or CHROME }, { -0.004, r * 0.76, BLACK } }, nil, BLACK)
  end

  --- Schalensitz: Lehne mit Polsterrillen hinter dem Fahrer
  local function seat(m, y, z, w, h, col, col2)
    col, col2 = col or C.SEAT, col2 or C.SEAT2
    loft(m, { { z - 0.08, 0, w * 0.94, y, y + h, 0.12 }, { z + 0.04, 0, w, y - 0.02, y + h - 0.02, 0.14 }, { z + 0.13, 0, w * 0.88, y, y + h - 0.08, 0.10 } }, function(_, i) return i == 1 and col2 or col end, col, col2)
    return m
  end
  --- Armaturenbrett unter dem Lenkrad
  local function dash(m, y, z, w)
    loft(m, { { z, 0, w, y - 0.22, y, 0.05 }, { z + 0.16, 0, w * 0.92, y - 0.18, y + 0.03, 0.05 } }, function(_, i) return i == 1 and C.SEAT2 or DARK end, DARK, DARK)
    return m
  end
  local function lights(m, y, z)
    for s = -1, 1, 2 do K.disc(m, s * 0.30, y, z, { 0, 0.1, -1 }, 0.045, 0.045, GREY, 8) K.disc(m, s * 0.18, y, z, { 0, 0.1, -1 }, 0.022, 0.022, s < 0 and C.TAIL or C.LAMP, 6) end
  end
  local function axle(m, x, y, z, col, r) return tube(m, { { -x, y, z, r or 0.045 }, { x, y, z, r or 0.045 } }, 6, col or GREY) end
  local function spring(m, x0, y0, z0, x1, y1, z1, r)      -- Schraubenfeder am Daempfer
    tube(m, { { x0, y0, z0, r * 0.45 }, { x1, y1, z1, r * 0.45 } }, 5, C.STEEL)
    if not K.fine then return m end
    local p, n = {}, 26
    for i = 0, n do local t, a = i / n, i / n * 4.5 * 2 * pi; p[i + 1] = { x0 + (x1 - x0) * t + cos(a) * r, y0 + (y1 - y0) * t, z0 + (z1 - z0) * t + sin(a) * r, 0.013 } end
    return tube(m, p, 4, CHROME)
  end
  local function quad(m, col, a, b, c, d) return G.FOLK.K.sheet(m, col, col, a, b, c, d) end
  --- Fluegel quer zur Fahrt
  local function wing(m, y, z, half, depth, thick, col, top, x)
    local rings, n = {}, x and 4 or 2
    local xs = x and { -half, -x, x, half } or { -half, half }
    for k = 1, n do
      local q = xs[k]
      rings[k] = { { q, y, z + depth / 2 }, { q, y + thick, z + depth * 0.15 }, { q, y + thick * 1.6, z - depth / 2 }, { q, y + thick * 0.8, z - depth / 2 }, { q, y - thick * 0.5, z } }
    end
    return K.skin(m, rings, function(k, i) if x and k == 2 then return WHITE end return (i == 1 or i == 2) and top or col end, col, col)
  end
  KART.wing = wing
  local function plates(m, half, y0, y1, z0, z1, col)
    for s = -1, 1, 2 do loft(m, { { z0, s * half, 0.032, y0, y1, 0.02 }, { z1, s * half, 0.032, y0 + 0.03, y1 - 0.05, 0.02 } }, col, col, tint(col, 0.25)) end
    return m
  end
  KART.plates = plates
  --- Alles oberhalb von y0 um den Faktor k strecken
  local function stretch(m, y0, k)
    local v = m.v
    for i = 2, m.n * 3, 3 do if v[i] > y0 then v[i] = y0 + (v[i] - y0) * k end end
    return m
  end

  --- Faerbung der Karosserie: Streifen, Haube hell, Flanken dunkler, innen Leder
  local function paint(P, stripe, inside)
    local hi, lo, lo2 = tint(P, 0.20), tint(P, -0.20), tint(P, -0.42)
    return function(_, i, open)
      if open and (i == 12 or i == 1 or i == 11) then return inside or DARK end
      if open and (i == 2 or i == 10) then return inside and tint(inside, 0.12) or C.SEAT end
      if i == 12 then return stripe or hi end
      if i == 1 or i == 11 then return hi end
      if i == 2 or i == 10 then return P end
      if i == 3 or i == 9 then return P end
      if i == 4 or i == 8 then return lo end
      return lo2
    end
  end

  -- ===== Karosserien =====

  local SHELL, TAIL, SPIN = {}, {}, {}
  KART.SHELL = SHELL                                   -- Zoomie und Buggy kommen aus kart3d_painted.lua
  KART.TOOLS = { pipe = pipe, seat = seat, dash = dash, lights = lights, axle = axle, spring = spring, quad = quad }

  function SHELL.classic(m, P)
    local hi, lo = tint(P, 0.20), tint(P, -0.22)
    hull(m, { { -1.40, 0.44, 0.38, 0.76 }, { -1.26, 0.58, 0.30, 0.90 }, { -1.00, 0.62, 0.24, 1.00 }, { -0.74, 0.62, 0.20, 1.12 }, { -0.62, 0.62, 0.20, 1.10 }, { -0.60, 0.64, 0.20, 1.06, 0.40 }, { -0.30, 0.66, 0.18, 0.86, 0.38 },
      { 0.20, 0.64, 0.18, 0.86, 0.38 }, { 0.46, 0.58, 0.20, 0.96, 0.40 }, { 0.48, 0.56, 0.20, 0.98 }, { 0.90, 0.42, 0.22, 0.86 }, { 1.34, 0.30, 0.26, 0.66 }, { 1.72, 0.21, 0.30, 0.47 } }, paint(P, WHITE), DARK, DARK, 0.17)
    -- Seitenkaesten mit dunklem Einlass
    for s = -1, 1, 2 do
      loft(m, { { -0.70, s * 0.74, 0.16, 0.24, 0.70, 0.06 }, { -0.30, s * 0.76, 0.21, 0.20, 0.72, 0.06 }, { 0.34, s * 0.76, 0.21, 0.20, 0.68, 0.06 }, { 0.46, s * 0.75, 0.18, 0.24, 0.64, 0.05 } }, function(_, i) return (i <= 2 or i == 8) and hi or (i == 5 and lo or P) end, P, P)
    end
    -- Frontfluegel
    loft(m, { { 1.46, 0, 0.68, 0.17, 0.23, 0.02 }, { 1.78, 0, 0.68, 0.17, 0.21, 0.02 } }, P, P, P)
    plates(m, 0.70, 0.12, 0.38, 1.40, 1.84, P)
    outline(m, 0.028, true)
    for s = -1, 1, 2 do
      local x = s * 0.974
      K.poly(m, s * 0.75, 0.44, 0.465, { 0, 0, 1 }, { { -0.12, -0.13 }, { 0.12, -0.13 }, { 0.12, 0.13 }, { -0.12, 0.13 } }, BLACK)
      -- weisser Blitz an der Flanke
      quad(m, WHITE, { x, 0.56, 0.30 }, { x, 0.56, -0.02 }, { x, 0.45, -0.02 }, { x, 0.45, 0.30 })
      quad(m, WHITE, { x, 0.56, -0.02 }, { x, 0.40, -0.18 }, { x, 0.29, -0.18 }, { x, 0.45, -0.02 })
      quad(m, WHITE, { x, 0.40, -0.18 }, { x, 0.40, -0.30 }, { x, 0.29, -0.30 }, { x, 0.29, -0.18 })
      quad(m, WHITE, { s * 0.30, 0.236, 1.48 }, { s * 0.60, 0.236, 1.48 }, { s * 0.60, 0.218, 1.76 }, { s * 0.30, 0.218, 1.76 })
      for _, z in ipairs({ 0.96, 1.16 }) do for _, y in ipairs({ 0.36, 0.52 }) do tube(m, { { s * 0.30, y + 0.04, z, 0.022 }, { s * 0.90, y - 0.04, 1.06, 0.022 } }, 4, GREY) end end
      axle(m, 0.95, 0.44, -1.00, GREY, 0.05)
      pipe(m, s * 0.40, 0.42, -1.66, 0.105, 0.34)
      m:limb(s * 0.50, 0.92, 0.46, 0.020, s * 0.66, 1.06, 0.48, 0.016, DARK, 4):box(s * 0.70 - 0.08, 1.02, 0.44, s * 0.70 + 0.08, 1.12, 0.52, P, hi)
    end
    -- Heckgitter, Nasengrill, Sitz, Armaturen
    m:box(-0.22, 0.44, -1.435, 0.22, 0.60, -1.40, DARK)
    for i = 0, 2 do m:box(-0.18, 0.465 + i * 0.045, -1.445, 0.18, 0.485 + i * 0.045, -1.43, STEEL) end
    K.disc(m, 0, 0.385, 1.728, { 0, 0, 1 }, 0.14, 0.055, BLACK, 10)
    seat(m, 0.42, -0.50, 0.34, 0.84) dash(m, 0.98, 0.42, 0.40) lights(m, 0.90, 0.412)
  end
  function TAIL.classic(m, P)
    wing(m, 1.12, -1.62, 0.74, 0.42, 0.05, P, tint(P, 0.22), 0.19) plates(m, 0.76, 0.98, 1.30, -1.86, -1.38, P)
    for s = -1, 1, 2 do loft(m, { { -1.60, s * 0.26, 0.035, 0.84, 1.13, 0.01 }, { -1.46, s * 0.26, 0.035, 0.72, 1.11, 0.01 } }, STEEL, STEEL, STEEL) end
    return outline(m, 0.024)
  end

  function TAIL.zoomie(m, P)
    local hi = tint(P, 0.22)
    wing(m, 1.18, -1.52, 0.70, 0.30, 0.05, P, hi)
    -- Endplatten sind Katzenohren
    for s = -1, 1, 2 do
      local r = {}
      for k, z in ipairs({ -1.72, -1.28 }) do r[k] = { { s * 0.66, 1.06, z }, { s * 0.80, 1.10, z }, { s * 0.84, k == 1 and 1.52 or 1.24, z - (k == 1 and 0.04 or 0) }, { s * 0.74, k == 1 and 1.46 or 1.22, z } } end
      K.skin(m, r, function(_, i) return i == 3 and hi or P end, P, P, true)
      loft(m, { { -1.52, s * 0.28, 0.035, 0.92, 1.18, 0.01 }, { -1.40, s * 0.28, 0.035, 0.90, 1.17, 0.01 } }, DARK, DARK, DARK)
    end
    outline(m, 0.024, true)
    for s = -1, 1, 2 do quad(m, rgb(255, 170, 178), { s * 0.72, 1.16, -1.735 }, { s * 0.80, 1.18, -1.735 }, { s * 0.82, 1.42, -1.77 }) end
    return m
  end

  function SHELL.karton(m, P)
    local CARD, CARD2, lo = C.CARD, C.CARD2, tint(P, -0.18)
    -- vier Waende, oben offen, innen Pappe
    local x, y0, y1, z0, z1 = 0.76, 0.26, 0.98, -1.34, 1.42
    local t = 0.05
    local function wall(ax, az, bx, bz, nx, nz, col, inn)
      local r = { { { ax, y0, az }, { ax, y1, az }, { ax - nx * t, y1, az - nz * t }, { ax - nx * t, y0, az - nz * t } }, { { bx, y0, bz }, { bx, y1, bz }, { bx - nx * t, y1, bz - nz * t }, { bx - nx * t, y0, bz - nz * t } } }
      K.skin(m, r, function(_, i) return i == 1 and col or i == 2 and CARD2 or inn end, col, col)
    end
    wall(x, z0, x, z1, 1, 0, P, CARD) wall(-x, z0, -x, z1, -1, 0, P, CARD) wall(-x, z0, x, z0, 0, -1, P, CARD) wall(-x, z1, x, z1, 0, 1, P, CARD)
    m:box(-x, y0, z0, x, y0 + 0.05, z1, CARD2)
    -- Klappen: Seiten und Heck haengen schraeg nach aussen, vorn liegt der Deckel
    local function flap(a, b, c, d)                        -- duenne Platte, 2 cm stark
      local function up(p) return { p[1], p[2] + 0.022, p[3] } end
      K.skin(m, { { a, b, up(b), up(a) }, { d, c, up(c), up(d) } }, function(_, i) return i == 3 and CARD or CARD2 end, CARD2, CARD2, true)
    end
    for s = -1, 1, 2 do flap({ s * x, y1, z0 + 0.04 }, { s * x, y1, 0.52 }, { s * (x + 0.20), y1 - 0.26, 0.48 }, { s * (x + 0.20), y1 - 0.26, z0 + 0.10 }) end
    flap({ -x, y1, z0 }, { x, y1, z0 }, { x + 0.02, y1 - 0.20, z0 - 0.26 }, { -x - 0.02, y1 - 0.20, z0 - 0.26 })
    loft(m, { { 0.50, 0, x + 0.02, y1 - 0.02, y1 + 0.03, 0.01 }, { 1.44, 0, x + 0.02, y1 - 0.02, y1 + 0.03, 0.01 }, { 1.72, 0, x + 0.03, y1 - 0.18, y1 - 0.14, 0.01 } }, function(_, i) return i == 1 and CARD or CARD2 end, CARD2, CARD2)
    outline(m, 0.022, true)
    -- weisser Farbstreifen, Klebeband und abgewetzte Stellen
    quad(m, WHITE, { -0.13, y1 + 0.036, 0.50 }, { 0.13, y1 + 0.036, 0.50 }, { 0.13, y1 + 0.036, 1.43 }, { -0.13, y1 + 0.036, 1.43 })
    quad(m, WHITE, { -0.12, y1 + 0.026, z0 - 0.005 }, { 0.12, y1 + 0.026, z0 - 0.005 }, { 0.13, y1 - 0.170, z0 - 0.262 }, { -0.13, y1 - 0.170, z0 - 0.262 })
    quad(m, WHITE, { -0.10, 0.90, z1 + 0.006 }, { 0.10, 0.92, z1 + 0.006 }, { 0.09, 0.40, z1 + 0.006 }, { -0.10, 0.38, z1 + 0.006 })
    local T = C.TAPE
    local function tape(s, y, z, w, h, side) if side then quad(m, T, { s, y, z }, { s, y + 0.02, z + w }, { s, y - h, z + w }, { s, y - h - 0.02, z }) else quad(m, T, { y, z, s }, { y + w, z + 0.02, s }, { y + w, z - h, s }, { y, z - h - 0.02, s }) end end
    for s = -1, 1, 2 do
      local e = s * (x + 0.006)
      tape(e, 0.62, -0.62, 0.30, 0.16, true) tape(e, 0.42, 0.20, 0.26, 0.14, true) tape(e, 0.74, 1.10, 0.30, 0.15, true) tape(e, 0.42, -1.32, 0.24, 0.13, true)
      quad(m, CARD, { e, 0.70, 0.58 }, { e, 0.76, 0.80 }, { e, 0.60, 0.86 }, { e, 0.52, 0.66 }) quad(m, lo, { e, 0.40, -0.30 }, { e, 0.40, 0.10 }, { e, 0.30, 0.10 }, { e, 0.30, -0.30 })
      -- Taschenlampen als Scheinwerfer
      lathe(m, "z", s * 0.46, 0.66, z1 + 0.02, seg(12), { { -0.02, 0.15, C.GOLD2 }, { 0.05, 0.155, GOLD }, { 0.055, 0.12, C.LAMP } }, nil, C.LAMP)
      K.disc(m, s * 0.46 - 0.03, 0.70, z1 + 0.082, { 0, 0, 1 }, 0.045, 0.035, WHITE, 7)
      axle(m, 1.0, 0.42, s * 0.98, GREY, 0.05)
    end
    tape(z0 - 0.006, 0.36, 0.44, 0.26, 0.15) tape(z0 - 0.006, -0.12, 0.60, 0.24, 0.13) tape(z0 - 0.006, -0.72, 0.40, 0.22, 0.12) tape(z1 + 0.006, -0.70, 0.42, 0.30, 0.13)
    -- mit Filzstift aufgemalter Katzenkopf
    local z = z0 - 0.012
    for s = -1, 1, 2 do quad(m, K.INK, { 0.42 + s * 0.10, 0.66, z }, { 0.42 + s * 0.03, 0.60, z }, { 0.42 + s * 0.10, 0.54, z }) K.disc(m, 0.42 + s * 0.045, 0.515, z - 0.004, { 0, 0, -1 }, 0.014, 0.022, WHITE, 6) end
    K.disc(m, 0.42, 0.515, z, { 0, 0, -1 }, 0.105, 0.080, K.INK, 12)
    -- Konservendose als Auspuff
    lathe(m, "z", -0.34, 0.52, -1.72, seg(12), { { 0.40, 0.13, STEEL }, { 0.28, 0.14, CHROME }, { 0.24, 0.13, STEEL }, { 0.18, 0.14, CHROME }, { 0.14, 0.13, STEEL }, { 0.08, 0.14, CHROME }, { 0, 0.15, CHROME }, { -0.004, 0.115, BLACK } }, nil, BLACK)
    seat(m, 0.40, -0.62, 0.40, 0.86) dash(m, 1.02, 0.44, 0.46) lights(m, 0.94, 0.432)
  end

  function TAIL.buggy(m)
    -- Ueberrollbuegel um den Sitz, nach hinten abgestuetzt
    local top = { { 0.50, 1.58 }, { 0.40, 1.68 }, { -0.40, 1.68 }, { -0.50, 1.58 } }
    local p = { { 0.62, 1.12, -0.48, 0.042 } }
    for _, q in ipairs(top) do p[#p + 1] = { q[1], q[2], -0.80, 0.042 } end
    p[#p + 1] = { -0.62, 1.12, -0.48, 0.042 }
    tube(m, p, 6, STEEL)
    for s = -1, 1, 2 do tube(m, { { s * 0.50, 1.58, -0.80, 0.036 }, { s * 0.54, 1.22, -1.24, 0.036 } }, 6, STEEL) end
    return outline(m, 0.018)
  end

  function SHELL.gokart(m, P)
    local hi, lo, FR = tint(P, 0.22), tint(P, -0.22), rgb(66, 68, 80)
    -- Seitenkaesten, Nasenkeil und breite Schuerze
    for s = -1, 1, 2 do loft(m, { { -0.52, s * 0.80, 0.17, 0.22, 0.54, 0.06 }, { -0.44, s * 0.82, 0.21, 0.18, 0.58, 0.07 }, { 0.44, s * 0.80, 0.19, 0.18, 0.60, 0.07 }, { 0.52, s * 0.78, 0.15, 0.22, 0.56, 0.06 } }, function(_, i) return (i <= 2 or i == 8) and hi or (i == 5 and lo or P) end, P, P) end
    loft(m, { { 0.62, 0, 0.16, 0.88, 1.02, 0.04 }, { 0.90, 0, 0.22, 0.66, 0.90, 0.07 }, { 1.24, 0, 0.30, 0.42, 0.68, 0.09 }, { 1.60, 0, 0.34, 0.26, 0.44, 0.08 } }, function(_, i) return (i == 1) and hi or (i > 3 and i < 7) and lo or P end, lo, P)
    local r = {}
    for k, q in ipairs({ { -1.02, 1.40 }, { -0.90, 1.58 }, { -0.50, 1.73 }, { 0, 1.78 }, { 0.50, 1.73 }, { 0.90, 1.58 }, { 1.02, 1.40 } }) do
      r[k] = { { q[1], 0.38, q[2] - 0.07 }, { q[1] * 1.03, 0.36, q[2] + 0.04 }, { q[1] * 1.05, 0.24, q[2] + 0.07 }, { q[1] * 1.03, 0.14, q[2] + 0.04 }, { q[1], 0.14, q[2] - 0.07 } }
    end
    K.skin(m, r, function(_, i) return i == 1 and hi or i >= 3 and lo or P end, P, P, true)
    outline(m, 0.026, true)
    -- Rohrrahmen
    for s = -1, 1, 2 do
      tube(m, { { s * 0.34, 0.26, 1.60, 0.035 }, { s * 0.40, 0.26, 0.60, 0.035 }, { s * 0.52, 0.26, -0.20, 0.035 }, { s * 0.50, 0.28, -1.36, 0.035 } }, 6, FR)
      tube(m, { { s * 0.46, 0.30, -1.10, 0.032 }, { s * 0.44, 0.26, -1.50, 0.032 }, { s * 0.44, 0.62, -1.54, 0.032 } }, 6, FR)
      tube(m, { { s * 0.38, 0.28, 0.62, 0.028 }, { s * 0.12, 0.96, 0.56, 0.028 } }, 5, FR)
      tube(m, { { s * 0.40, 0.30, 0.94, 0.03 }, { s * 0.90, 0.36, 0.98, 0.035 } }, 5, STEEL)
      -- schraeg nach oben gestellte Auspuffrohre
      tube(m, { { s * 0.20, 0.72, -1.02, 0.06 }, { s * 0.36, 0.86, -1.16, 0.07 }, { s * 0.40, 0.98, -1.36, 0.09 }, { s * 0.40, 1.04, -1.50, 0.10 } }, seg(9), function(k) return k == 3 and CHROME or STEEL end, nil, BLACK)
      K.disc(m, s * 0.40, 1.045, -1.51, { 0, 0.3, -1 }, 0.075, 0.075, BLACK, 9)
    end
    axle(m, 0.95, 0.41, -1.00, STEEL, 0.05) axle(m, 0.52, 0.26, 0.50, FR, 0.03) axle(m, 0.48, 0.60, -1.54, FR, 0.03) axle(m, 0.46, 0.27, -1.50, FR, 0.03)
    m:box(-0.50, 0.24, -0.62, 0.50, 0.28, 0.90, GREY, STEEL)
    -- verchromter Motor hinter dem Sitz
    m:box(-0.30, 0.34, -1.40, 0.30, 0.62, -0.92, STEEL, CHROME)
    lathe(m, "x", 0, 0.66, -1.20, seg(12), { { -0.34, 0.10, STEEL }, { -0.32, 0.17, CHROME }, { -0.10, 0.17, STEEL }, { -0.08, 0.15, CHROME }, { 0.08, 0.15, STEEL }, { 0.10, 0.17, CHROME }, { 0.32, 0.17, STEEL }, { 0.34, 0.10, CHROME } }, CHROME, CHROME)
    lathe(m, "x", 0, 0.42, -1.44, seg(10), { { -0.24, 0.08, CHROME }, { -0.22, 0.11, CHROME }, { 0.22, 0.11, STEEL }, { 0.24, 0.08, CHROME } }, CHROME, CHROME)
    -- Schalensitz
    seat(m, 0.32, -0.56, 0.40, 0.92) for s = -1, 1, 2 do loft(m, { { -0.52, s * 0.40, 0.06, 0.32, 0.92, 0.03 }, { -0.10, s * 0.41, 0.05, 0.32, 0.62, 0.03 }, { 0.10, s * 0.38, 0.05, 0.32, 0.44, 0.03 } }, C.SEAT, C.SEAT, C.SEAT) end
    m:box(-0.38, 0.30, -0.52, 0.38, 0.40, 0.10, C.SEAT, C.SEAT2)
    K.star(m, 0, 0.735, 1.13, { 0, 0.78, 0.62 }, 0.13, WHITE)
  end

  function SHELL.cart(m, P)
    local hi, lo, W = tint(P, 0.22), tint(P, -0.22), rgb(176, 182, 196)
    for s = -1, 1, 2 do loft(m, { { -0.42, s * 0.76, 0.15, 0.22, 0.52, 0.05 }, { 0.40, s * 0.74, 0.15, 0.22, 0.54, 0.05 } }, function(_, i) return (i <= 2 or i == 8) and hi or (i == 5 and lo or P) end, P, P) end
    -- Nase mit Schuerze
    loft(m, { { 1.12, 0, 0.26, 0.40, 0.74, 0.06 }, { 1.40, 0, 0.30, 0.30, 0.66, 0.08 }, { 1.64, 0, 0.34, 0.20, 0.42, 0.08 } }, function(_, i) return i == 1 and hi or (i > 3 and i < 7) and lo or P end, lo, P)
    local r = {}
    for k, q in ipairs({ { -0.98, 1.43 }, { -0.84, 1.57 }, { -0.45, 1.68 }, { 0, 1.72 }, { 0.45, 1.68 }, { 0.84, 1.57 }, { 0.98, 1.43 } }) do
      r[k] = { { q[1], 0.38, q[2] - 0.07 }, { q[1] * 1.03, 0.36, q[2] + 0.04 }, { q[1] * 1.05, 0.24, q[2] + 0.07 }, { q[1] * 1.03, 0.14, q[2] + 0.04 }, { q[1], 0.14, q[2] - 0.07 } }
    end
    K.skin(m, r, function(_, i) return i == 1 and hi or i >= 3 and lo or P end, P, P, true)
    -- Lachskiste im Korb
    loft(m, { { 0.50, 0, 0.44, 0.58, 0.98, 0.01 }, { 1.04, 0, 0.46, 0.58, 0.98, 0.01 } }, function(_, i) return i == 1 and C.WOOD2 or C.WOOD end, C.WOOD, C.WOOD)
    outline(m, 0.024, true)
    for i = 0, 2 do for s = -1, 1, 2 do quad(m, C.WOOD2, { -0.42, 0.68 + i * 0.12, 0.77 + s * 0.276 }, { 0.42, 0.68 + i * 0.12, 0.77 + s * 0.276 }, { 0.42, 0.66 + i * 0.12, 0.77 + s * 0.276 }, { -0.42, 0.66 + i * 0.12, 0.77 + s * 0.276 }) end end
    -- Gitterkorb: unten schmaler als oben
    local b0, b1 = { 0.44, 0.52, -0.98, 1.06 }, { 0.60, 1.18, -1.24, 1.18 }
    local function at(t, x, z) return x * (b0[1] + (b1[1] - b0[1]) * t), b0[2] + (b1[2] - b0[2]) * t, (z < 0 and b0[3] + (b1[3] - b0[3]) * t or b0[4] + (b1[4] - b0[4]) * t) end
    local function rail(t, w, back)
      local p = {}
      for i, c in ipairs({ { -1, -1 }, { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } }) do local x, y, z = at(t, c[1], c[2]); p[i] = { x, y, z, w } end
      for i = 1, 4 do tube(m, { p[i], p[i + 1] }, 4, W) end
    end
    local rows = K.fine and 4 or 2
    for i = 0, rows do rail(i / rows, (i == rows) and 0.030 or 0.013) end
    local n = K.fine and 9 or 4
    for s = -1, 1, 2 do
      for i = 0, n do
        local q = i / n
        local ax, ay = at(0, s, 0) local bx, by = at(1, s, 0)
        tube(m, { { ax, ay, b0[3] + (b0[4] - b0[3]) * q, 0.012 }, { bx, by, b1[3] + (b1[4] - b1[3]) * q, 0.012 } }, 3, W)
        if i <= 5 then local u = i / 5 * 2 - 1; local x0, y0, z0 = at(0, u, s); local x1, y1, z1 = at(1, u, s); tube(m, { { x0, y0, z0, 0.012 }, { x1, y1, z1, 0.012 } }, 3, W) end
      end
      tube(m, { { s * 0.40, 0.50, 0.90, 0.035 }, { s * 0.40, 0.34, 0.80, 0.035 }, { s * 0.42, 0.34, -0.90, 0.035 }, { s * 0.46, 0.30, -1.36, 0.05 } }, 6, STEEL)
      K.disc(m, s * 0.46, 0.30, -1.365, { 0, 0, -1 }, 0.038, 0.038, BLACK, 8)
      tube(m, { { s * 0.30, 0.34, 0.98, 0.035 }, { s * 0.92, 0.36, 1.02, 0.035 } }, 5, STEEL)
    end
    axle(m, 0.96, 0.42, -0.92, STEEL, 0.05)
    m:box(-0.42, 0.50, -0.96, 0.42, 0.53, 0.50, W)
    -- die Beute: Lachse schauen aus der Kiste
    local PINK, PINK2 = rgb(250, 142, 112), rgb(226, 98, 78)
    for i, q in ipairs({ { -0.24, 0.62, -0.5 }, { 0.02, 0.86, 0.35 }, { 0.26, 0.68, -0.25 }, { -0.10, 0.94, 0.9 }, { 0.20, 0.94, -0.9 } }) do
      local x, z, tilt = q[1], q[2], q[3]
      local up = i % 2 == 1
      local sx = sin(tilt) * 0.10
      tube(m, { { x, 0.92, z, 0.055 }, { x + sx * 0.5, 1.04, z, 0.085 }, { x + sx, 1.16, z, 0.080 }, { x + sx * 1.6, 1.25, z, up and 0.028 or 0.045 }, { x + sx * 1.8, 1.29, z, 0.012 } }, 7, function(_, a) return a % 3 == 0 and PINK2 or PINK end, nil, PINK2)
      if up then for s = -1, 1, 2 do quad(m, PINK2, { x + sx * 1.6, 1.22, z }, { x + sx * 1.6 + s * 0.11, 1.38, z }, { x + sx * 1.6 + s * 0.02, 1.33, z }) end
      else for s = -1, 1, 2 do K.disc(m, x + sx * 1.4 + s * 0.052, 1.21, z - 0.03, { s, 0, -0.7 }, 0.026, 0.026, WHITE, 7) K.disc(m, x + sx * 1.4 + s * 0.056, 1.21, z - 0.034, { s, 0, -0.7 }, 0.013, 0.013, BLACK, 6) end end
    end
    seat(m, 0.52, -0.82, 0.36, 0.86)
    -- Lenksaeule aus Rohr
    tube(m, { { 0, 0.52, 0.44, 0.03 }, { 0, 1.20, 0.22, 0.03 } }, 5, STEEL)
  end
  function TAIL.cart(m, P)
    local hi = tint(P, 0.22)
    lathe(m, "x", 0, 1.28, -1.36, seg(9), { { -0.68, 0.075, P }, { -0.60, 0.085, P }, { 0.60, 0.085, P }, { 0.68, 0.075, P } }, P, P)       -- Schiebegriff
    wing(m, 1.84, -1.52, 0.80, 0.42, 0.06, P, hi) plates(m, 0.82, 1.70, 2.04, -1.76, -1.28, P)
    for s = -1, 1, 2 do loft(m, { { -1.46, s * 0.34, 0.035, 1.14, 1.86, 0.01 }, { -1.32, s * 0.34, 0.035, 1.10, 1.85, 0.01 } }, DARK, DARK, DARK) end
    return outline(m, 0.024, true)
  end

  function SHELL.sauger(m, P)
    local hi, lo, SK = tint(P, 0.20), tint(P, -0.22), rgb(52, 62, 78)
    local n = seg(28)
    -- flache Scheibe: unten dunkel, Leuchtband, oben Lack, in der Mitte offen
    local prof = { { 0.22, 0.72 }, { 0.34, 0.92 }, { 0.50, 0.985 }, { 0.565, 0.99 }, { 0.60, 0.985 }, { 0.78, 0.90 }, { 0.92, 0.72 }, { 0.98, 0.56 }, { 0.96, 0.50 }, { 0.44, 0.44 } }
    local cols = { SK, SK, C.LED, SK, P, P, hi, DARK, C.SEAT }
    local rings = {}
    for k, p in ipairs(prof) do
      rings[k] = {}
      local ox = k >= 8 and 0 or 0
      for i = 1, n do
        local a = (i - 0.5) * 2 * pi / n
        local inn = k >= 8
        local rx, rz = p[2] * (inn and 1.0 or 1.0), p[2] * (inn and 1.24 or 1.38)
        rings[k][i] = { sin(a) * rx + ox, p[1] + (inn and cos(a) * -0.02 or 0), cos(a) * rz + (inn and -0.02 or 0) }
      end
    end
    local id = {}
    for k = 1, #rings do id[k] = {} for i, p in ipairs(rings[k]) do id[k][i] = m:vert(p[1], p[2], p[3]) end end
    for k = 1, #rings - 1 do
      for i = 1, n do
        local j = i % n + 1
        local a = i * 2 * pi / n
        if k <= 7 then m:face(0, 0.1, 0, cols[k], id[k][i], id[k][j], id[k + 1][j], id[k + 1][i])
        else m:face(sin(a) * 2, k == 8 and 0 or 0.7, cos(a) * 2, cols[k], id[k][i], id[k][j], id[k + 1][j], id[k + 1][i]) end
      end
    end
    for i = 2, n - 1, 2 do m:face(0, 1, 0, SK, id[1][1], id[1][i], id[1][i + 1], i + 2 <= n and id[1][i + 2] or nil) end
    G.FOLK.K.flat(m, 0, 0.45, -0.02, 0.45, 0.56, 12, BLACK)
    -- Motorhaube vorn etwas erhoben, zwei Duesen hinten
    loft(m, { { 0.70, 0, 0.34, 0.78, 0.99, 0.06 }, { 1.06, 0, 0.32, 0.66, 0.84, 0.06 }, { 1.22, 0, 0.26, 0.58, 0.68, 0.05 } }, function(_, i) return i == 1 and hi or P end, P, P)
    for s = -1, 1, 2 do
      lathe(m, "z", s * 0.36, 0.98, -1.66, seg(13), { { 0.74, 0.07, STEEL }, { 0.62, 0.14, STEEL }, { 0.34, 0.19, CHROME }, { 0.20, 0.20, GREY }, { 0.18, 0.18, CHROME }, { 0, 0.165, CHROME }, { -0.004, 0.13, BLACK }, { 0.10, 0.10, rgb(255, 150, 60) } }, STEEL)
    end
    stretch(m, 0.60, 1.18)
    outline(m, 0.026)
    for s = -1, 1, 2 do
      K.disc(m, s * 0.36, 1.05, -1.57, { 0, 0, -1 }, 0.105, 0.105, rgb(255, 170, 70), 10) K.disc(m, s * 0.36, 1.05, -1.575, { 0, 0, -1 }, 0.055, 0.055, rgb(255, 240, 180), 8)
      m:box(s * 0.66 - 0.09, 1.0, -0.10, s * 0.66 + 0.09, 1.03, 0.02, lo)
      -- Buerstenhalter
      loft(m, { { 1.08, s * 0.62, 0.12, 0.26, 0.46, 0.04 }, { 1.36, s * 0.70, 0.13, 0.24, 0.38, 0.04 } }, SK, SK, SK)
    end
    -- Buegel vorn und hinten
    for s = -1, 1, 2 do tube(m, { { -0.34, 0.34, s * 1.22, 0.032 }, { -0.28, 0.26, s * 1.48, 0.032 }, { 0.28, 0.26, s * 1.48, 0.032 }, { 0.34, 0.34, s * 1.22, 0.032 } }, 6, CHROME) end
    seat(m, 0.44, -0.46, 0.34, 0.96) dash(m, 1.00, 0.46, 0.38) lights(m, 0.92, 0.452)
  end
  --- Kehrbuerste vorn, dreht sich im Fahren
  function SPIN.sauger(m)
    local n = K.fine and 14 or 8
    lathe(m, "y", 0, 0, 0, seg(9), { { 0.20, 0.07, C.GREY }, { 0.08, 0.10, DARK } }, DARK, C.GREY)
    for i = 1, n do
      local a, b = i * 2 * pi / n, 0.13
      local function p(t, r, y) return { sin(a + t) * r, y, cos(a + t) * r } end
      quad(m, i % 2 == 0 and rgb(80, 82, 94) or rgb(54, 54, 64), p(-b, 0.11, 0.12), p(b, 0.11, 0.12), p(b * 1.2, 0.36, -0.10), p(-b * 1.2, 0.36, -0.10))
    end
    return m
  end

  function SHELL.sled(m, P)
    local W1, W2, W3, lo, hi = C.WOOD, C.WOOD2, C.WOOD3, tint(P, -0.2), tint(P, 0.22)
    -- Seitenwaende: hinten hoch, in der Mitte tief, vorn wieder hoch
    local top = { { -1.34, 1.30 }, { -1.05, 1.24 }, { -0.72, 1.10 }, { -0.36, 0.86 }, { 0.10, 0.82 }, { 0.34, 0.94 }, { 0.50, 1.22 }, { 0.66, 1.34 } }
    m:box(-0.74, 0.50, -1.46, 0.74, 0.60, 1.10, lo, W1)
    for s = -1, 1, 2 do
      local r = {}
      for k, q in ipairs(top) do
        local lean = (q[2] - 0.60) * 0.12
        r[k] = { { s * 0.66, 0.58, q[1] }, { s * (0.68 + lean), q[2], q[1] }, { s * (0.60 + lean), q[2], q[1] }, { s * 0.58, 0.58, q[1] } }
      end
      K.skin(m, r, function(_, i) return i == 1 and P or i == 3 and W1 or W2 end, P, P, true)
    end
    -- Heckwand aus Brettern
    for i = 0, 3 do m:box(-0.66 - i * 0.02, 0.60 + i * 0.165, -1.40, 0.66 + i * 0.02, 0.755 + i * 0.165, -1.30, i % 2 == 0 and lo or tint(P, -0.10)) end
    -- runde rote Schnauze
    ball(m, { 0, 0.88, 0.66, 0.70, 0.42, 0.78 }, seg(18), seg(11), function(nx, ny) return ny > 0.55 and hi or ny < -0.35 and lo or P end)
    outline(m, 0.026, true)
    -- Holzhandlauf auf der Kante, Spritzwand, Bodenleiste
    for s = -1, 1, 2 do
      local p = {}
      for i, q in ipairs(top) do p[i] = { s * (0.645 + (q[2] - 0.60) * 0.12), q[2] + 0.01, q[1], 0.052 } end
      p[#p + 1] = { s * 0.40, 1.42, 0.72, 0.052 } p[#p + 1] = { 0, 1.45, 0.74, 0.052 }
      tube(m, p, 6, function(_, i) return i % 2 == 0 and W1 or W3 end, W1, W1)
      -- Lichterkette
      if K.fine then
        for i = 1, #top - 1 do
          for k = 0, 1 do
            local a, b, t = top[i], top[i + 1], 0.25 + k * 0.5
            local z, y = a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t
            ball(m, { s * (0.72 + (y - 0.6) * 0.12), y - 0.13, z, 0.028, 0.036, 0.028 }, 5, 4, (i * 2 + k) % 3 == 0 and rgb(255, 176, 84) or rgb(255, 238, 160))
          end
        end
      end
    end
    tube(m, { { -0.76, 1.29, -1.36, 0.055 }, { 0.76, 1.29, -1.36, 0.055 } }, 6, W3, W2, W2)
    if K.fine then
      for i = -3, 3 do ball(m, { i * 0.21, 1.14 - cos(i * 0.5) * 0.05, -1.42, 0.030, 0.038, 0.028 }, 5, 4, i % 3 == 0 and rgb(255, 176, 84) or rgb(255, 238, 160)) end
      for i = -3, 3 do local a = i * 0.36; ball(m, { sin(a) * 0.64, 0.98 + cos(a) * 0.36, 0.88, 0.030, 0.036, 0.030 }, 5, 4, i % 3 == 0 and rgb(255, 176, 84) or rgb(255, 238, 160)) end
    end
    -- Ofenrohr
    tube(m, { { -0.62, 1.10, -1.24, 0.085 }, { -0.62, 1.42, -1.24, 0.085 }, { -0.62, 1.54, -1.27, 0.088 }, { -0.62, 1.62, -1.38, 0.10 } }, seg(9), rgb(82, 78, 88), nil, BLACK)
    lathe(m, "y", -0.62, 1.36, -1.24, seg(9), { { 0, 0.10, GREY }, { 0.05, 0.10, GREY } }, GREY, GREY)
    seat(m, 0.60, -0.84, 0.46, 0.80, rgb(112, 70, 48), rgb(138, 90, 62))
    m:box(-0.54, 0.60, -0.76, 0.54, 0.70, 0.10, rgb(112, 70, 48), rgb(138, 90, 62))
  end

  function SHELL.rocket(m, P)
    local W, W2, hi, lo = rgb(238, 240, 246), rgb(204, 210, 222), tint(P, 0.22), tint(P, -0.22)
    local n = seg(20)
    local prof = { { -1.44, 0.34 }, { -1.36, 0.40 }, { -1.10, 0.52 }, { -0.60, 0.62 }, { 0, 0.655 }, { 0.60, 0.62 }, { 1.10, 0.49 }, { 1.24, 0.43 }, { 1.52, 0.26 }, { 1.76, 0.10 }, { 1.86, 0.01 } }
    local p = {}
    for k, q in ipairs(prof) do p[k] = { q[1], q[2], function(i) if k == 1 then return P end if k >= 7 then return (i > n * 0.3 and i < n * 0.7) and lo or P end return (i > n * 0.30 and i < n * 0.72) and W2 or W end } end
    lathe(m, "z", 0, 0.80, 0, n, p, STEEL, P)
    -- Duese
    lathe(m, "z", 0, 0.80, -1.86, seg(16), { { 0.44, 0.30, STEEL }, { 0.36, 0.38, CHROME }, { 0.16, 0.37, STEEL }, { 0.14, 0.40, CHROME }, { 0, 0.40, CHROME }, { -0.004, 0.33, rgb(120, 84, 70) }, { 0.20, 0.20, rgb(255, 140, 50) } }, STEEL)
    -- drei geschwungene Flossen
    for i = -1, 1 do
      local a = i * 1.92
      local ca, sa = cos(a), sin(a)
      local r = {}
      for k, q in ipairs({ { 0.44, -0.62, -1.34, 0.055 }, { 0.66, -0.82, -1.42, 0.05 }, { 0.90, -1.16, -1.60, 0.04 }, { 1.02, -1.50, -1.74, 0.015 } }) do
        local function at(rr, side, z) return { sa * rr + ca * side, 0.80 + ca * rr - sa * side, z } end
        r[k] = { at(q[1], 0, q[2]), at(q[1], q[4], (q[2] + q[3]) / 2), at(q[1] - (k > 1 and 0.06 or 0), 0, q[3]), at(q[1], -q[4], (q[2] + q[3]) / 2) }
      end
      K.skin(m, r, function(_, q) return q <= 2 and hi or P end, P, P, true)
    end
    outline(m, 0.026, true)
    -- Einstieg mit rotem Wulst
    local rim, c = {}, seg(18)
    local function edge(t) local x, z = sin(t) * 0.46, -0.06 + cos(t) * 0.60; return x, 0.80 + sqrt(max(0, 0.655 ^ 2 - x * x)) + 0.04 + (cos(t) > 0 and cos(t) * 0.10 or 0), z end
    for i = 0, c do local x, y, z = edge(i * 2 * pi / c); rim[i + 1] = { x, y, z, 0.060 } end
    tube(m, rim, 6, function(_, i) return i % 3 == 0 and hi or P end)
    local mid = m:vert(0, 1.20, -0.06)
    local e = {}
    for i = 1, c do local x, y, z = edge(i * 2 * pi / c); e[i] = m:vert(x * 0.94, y + 0.005, -0.06 + (z + 0.06) * 0.94) end
    for i = 1, c do m:face(0, 0.4, 0, DARK, mid, e[i], e[i % c + 1]) end
    for s = -1, 1, 2 do
      -- Bullauge, Sterne, Nieten
      local x = s * 0.655
      lathe(m, "x", x, 0.80, 0.30, seg(13), s > 0 and { { -0.04, 0.17, C.GOLD2 }, { 0.03, 0.165, C.GOLD2 }, { 0.035, 0.12, rgb(70, 86, 104) } } or { { 0.04, 0.17, C.GOLD2 }, { -0.03, 0.165, C.GOLD2 }, { -0.035, 0.12, rgb(70, 86, 104) } }, nil, rgb(82, 104, 124))
      K.poly(m, x + s * 0.037, 0.80, 0.30, { s, 0, 0 }, { { -0.06, 0 }, { -0.01, -0.01 }, { 0.05, 0.07 }, { 0.0, 0.08 } }, rgb(190, 220, 236))
      K.star(m, s * 0.600, 0.88, 0.76, { s, 0.15, 0.25 }, 0.095, GOLD) K.star(m, s * 0.625, 0.92, -0.62, { s, 0.2, -0.2 }, 0.065, GOLD)
      if K.fine then for i = 0, 5 do local a = 0.5 + i * 0.4; K.disc(m, s * sin(a) * 0.622, 0.80 + cos(a) * 0.622, 0.62, { s * sin(a), cos(a), 0.2 }, 0.014, 0.014, W2, 5) end end
      tube(m, { { s * 0.44, 0.56, 0.98, 0.035 }, { s * 0.92, 0.38, 0.98, 0.035 } }, 5, GREY) tube(m, { { s * 0.44, 0.56, -0.94, 0.04 }, { s * 0.96, 0.42, -0.94, 0.04 } }, 5, GREY)
    end
    K.disc(m, 0, 0.80, -1.66, { 0, 0, -1 }, 0.21, 0.21, rgb(255, 150, 50), 12) K.disc(m, 0, 0.80, -1.67, { 0, 0, -1 }, 0.12, 0.12, rgb(255, 230, 140), 10)
    seat(m, 0.80, -0.56, 0.32, 0.68)
  end

  function SHELL.tub(m, P)
    local G1, G2, G3, hi = rgb(238, 184, 48), rgb(204, 146, 30), rgb(255, 222, 110), tint(P, 0.22)
    local n = seg(28)
    -- ovale Wanne, Rand hinten und vorn hochgezogen
    local prof = { { 0.36, 0.40, 0.72 }, { 0.44, 0.58, 0.98 }, { 0.62, 0.72, 1.16 }, { 0.80, 0.78, 1.24 }, { 1.00, 0.82, 1.30 } }
    local id = {}
    local function lip(t) return 0.10 * cos(t) ^ 2 + (cos(t) < 0 and 0.07 * -cos(t) or 0) end
    for k, p in ipairs(prof) do
      id[k] = {}
      for i = 1, n do local t = i * 2 * pi / n; id[k][i] = m:vert(sin(t) * p[2], p[1] + (k == 5 and lip(t) or k == 4 and lip(t) * 0.3 or 0), cos(t) * p[3]) end
    end
    for k = 1, 4 do for i = 1, n do m:face(0, 0.7, 0, ({ G2, P, G1, G1 })[k] == P and (K.fine and P or P) or ({ G2, G2, G1, G1 })[k], id[k][i], id[k][i % n + 1], id[k + 1][i % n + 1], id[k + 1][i]) end end
    for i = 2, n - 1, 2 do m:face(0, 1, 0, G2, id[1][1], id[1][i], id[1][i + 1], i + 2 <= n and id[1][i + 2] or nil) end
    outline(m, 0.028)
    local rim, band, gold = {}, {}, {}
    for i = 0, n do
      local t = i * 2 * pi / n
      rim[i + 1] = { sin(t) * 0.84, 1.01 + lip(t), cos(t) * 1.32, 0.066 } band[i + 1] = { sin(t) * 0.60, 0.46, cos(t) * 1.00, 0.040 } gold[i + 1] = { sin(t) * 0.775, 0.76, cos(t) * 1.225, 0.022 }
    end
    tube(m, rim, seg(8), function(_, i) return i % 3 == 0 and hi or P end) tube(m, band, 5, P) tube(m, gold, 4, G3)
    -- Badeschaum mit Seifenblasen
    local foam = {}
    G.FOLK.K.flat(m, 0, 0.98, 0, 0.78, 1.24, 14, rgb(226, 236, 248))
    for i = 1, K.fine and 26 or 12 do
      local t = i * 2 * pi / (K.fine and 26 or 12)
      foam[#foam + 1] = { sin(t) * 0.68, 1.03 + lip(t) * 0.8 + (i * 7 % 5) * 0.012, cos(t) * 1.12, 0.105 + (i * 5 % 4) * 0.018 }
    end
    for i = 1, 5 do foam[#foam + 1] = { 0.34 - i * 0.13, 1.04, 0.80 + (i % 2) * 0.10, 0.12 } end
    for i = 1, K.fine and 12 or 6 do local t = i * 2 * pi / (K.fine and 12 or 6); foam[#foam + 1] = { sin(t) * 0.50, 1.02, -0.20 + cos(t) * 0.52, 0.12 + (i * 3 % 4) * 0.015 } end
    for i, q in ipairs({ { 0.86, 0.90, 0.62, 0.10 }, { 0.90, 0.78, 0.56, 0.07 }, { 0.80, 0.98, 0.74, 0.09 }, { -0.86, 0.90, 0.20, 0.09 }, { -0.88, 0.80, 0.26, 0.06 } }) do foam[#foam + 1] = q end
    K.balls(m, foam, nil, function(i) return i % 3 == 0 and rgb(236, 243, 252) or WHITE end, 7)
    K.balls(m, { { 0.52, 1.28, 0.70, 0.055 }, { -0.56, 1.30, 0.46, 0.045 }, { -0.44, 1.38, 0.90, 0.035 } }, nil, rgb(168, 220, 240), 7)
    -- Entengesicht: grosse Augen und breiter Schnabel
    for s = -1, 1, 2 do
      local e = { s * 0.33, 0.90, 1.17, 0.135, 0.165, 0.10 }
      ball(m, e, seg(12), 8, WHITE) K.spot(m, e, -s * 0.10 + 0.10 * s, -0.05, 0.50, 0.55, 1.03, BLACK, 10) K.spot(m, e, s * 0.05 + 0.15, 0.25, 0.16, 0.16, 1.06, WHITE, 7)
      -- wache Brauen
      tube(m, { { s * 0.20, 1.05, 1.25, 0.022 }, { s * 0.46, 1.09, 1.16, 0.022 } }, 4, G2)
      -- Hahn-Auspuff
      lathe(m, "z", s * 0.32, 0.86, -1.62, seg(11), { { 0.44, 0.09, G2 }, { 0.20, 0.10, G1 }, { 0.10, 0.13, G3 }, { 0, 0.135, G1 }, { -0.004, 0.09, BLACK } }, nil, BLACK)
      lathe(m, "y", s * 0.32, 0.96, -1.44, 7, { { 0, 0.035, G2 }, { 0.12, 0.03, G1 } }, G1, G3)
      for a = 0, 1 do tube(m, { { s * 0.32 - 0.10 * (1 - a), 1.09, -1.44 - 0.10 * a, 0.024 }, { s * 0.32 + 0.10 * (1 - a), 1.09, -1.44 + 0.10 * a, 0.024 } }, 5, G3, G3, G3) end
      -- Loewenfuesse zur Achse
      for _, z in ipairs({ 0.92, -0.90 }) do tube(m, { { s * 0.56, 0.62, z * 0.86, 0.085 }, { s * 0.66, 0.48, z * 0.95, 0.065 }, { s * 0.92, 0.42, z, 0.055 } }, 6, G1) end
    end
    axle(m, 0.92, 0.42, 0.92, G2, 0.04) axle(m, 0.92, 0.44, -0.90, G2, 0.04)
    for i = -1, 1 do lathe(m, "y", i * 0.09, 0.84, -1.27, 6, { { 0, 0.018, G3 }, { 0.10, 0.018, G3 } }, nil, G3) ball(m, { i * 0.09, 0.97, -1.29, 0.028, 0.028, 0.028 }, 6, 4, rgb(220, 40, 50)) end
    ball(m, { 0, 0.70, 1.36, 0.26, 0.055, 0.22 }, seg(14), 6, rgb(222, 128, 24)) ball(m, { 0, 0.755, 1.38, 0.32, 0.070, 0.27 }, seg(16), 7, function(_, ny) return ny > 0 and rgb(255, 184, 50) or rgb(236, 146, 30) end)
    for s = -1, 1, 2 do K.disc(m, s * 0.07, 0.828, 1.44, { 0, 1, 0.3 }, 0.018, 0.022, rgb(150, 82, 16), 6) end
    stretch(m, 0.55, 1.36)                              -- hohe Wanne, die Ente sitzt tief im Schaum
  end

  function SHELL.boat(m, P)
    local W1, W2, WH, GR, lo = C.WOOD3, C.WOOD, rgb(248, 250, 252), rgb(196, 202, 212), tint(P, -0.22)
    -- V-Rumpf: { z, Breite Deck, Hoehe Deck, Breite Kiel, Hoehe Kiel }
    local st = { { -1.36, 0.70, 1.02, 0.52, 0.42 }, { -0.70, 0.76, 1.02, 0.50, 0.38 }, { 0.10, 0.78, 1.06, 0.42, 0.38 }, { 0.70, 0.70, 1.14, 0.30, 0.44 }, { 1.20, 0.48, 1.22, 0.16, 0.60 }, { 1.56, 0.22, 1.30, 0.06, 0.86 }, { 1.74, 0.04, 1.34, 0.02, 1.12 } }
    local r = {}
    for k, q in ipairs(st) do
      local z, w, y, b, k0 = q[1], q[2], q[3], q[4], q[5]
      local ym = k0 + (y - k0) * 0.48
      local wm = b + (w - b) * 0.62
      r[k] = { { w, y, z }, { wm, ym, z }, { b, k0 + 0.02, z }, { 0, k0 - 0.03, z }, { -b, k0 + 0.02, z }, { -wm, ym, z }, { -w, y, z } }
    end
    K.skin(m, r, function(_, i) return i == 7 and W1 or (i == 1 or i == 6) and P or (i == 2 or i == 5) and WH or GR end, P, P, true)
    outline(m, 0.028, true)
    -- Reling, Zierstreifen
    for s = -1, 1, 2 do
      local a, b = {}, {}
      for k, q in ipairs(st) do a[k] = { s * (q[2] + 0.01), q[3] + 0.02, q[1], 0.045 }; local ym = q[5] + (q[3] - q[5]) * 0.48; b[k] = { s * (q[4] + (q[2] - q[4]) * 0.62 + 0.008), ym, q[1], 0.018 } end
      tube(m, a, 6, WH, WH, WH) tube(m, b, 4, lo)
    end
    tube(m, { { -0.70, 1.04, -1.36, 0.045 }, { 0.70, 1.04, -1.36, 0.045 } }, 6, WH)
    -- Deckplanken vorn und hinten, rotes Cockpit
    local function planks(z0, z1, w0, w1, y0, y1)
      local n = 8
      for i = 0, n - 1 do local a, b = i / n * 2 - 1, (i + 1) / n * 2 - 1; quad(m, i % 2 == 0 and W1 or W2, { a * w0, y0, z0 }, { b * w0, y0, z0 }, { b * w1, y1, z1 }, { a * w1, y1, z1 }) end
    end
    planks(0.44, 1.20, 0.70, 0.45, 1.115, 1.235) planks(1.20, 1.62, 0.45, 0.14, 1.235, 1.325) planks(-1.34, -0.80, 0.66, 0.70, 1.032, 1.032)
    m:box(-0.62, 1.00, -0.80, 0.62, 1.045, 0.44, tint(P, -0.35), DARK)
    quad(m, tint(P, -0.30), { -0.60, 1.05, -0.78 }, { 0.60, 1.05, -0.78 }, { 0.60, 1.05, 0.44 }, { -0.60, 1.05, 0.44 })
    -- weisse Sitzbank
    loft(m, { { -1.02, 0, 0.56, 1.02, 1.34, 0.05 }, { -0.80, 0, 0.56, 1.02, 1.32, 0.05 } }, function(_, i) return i == 1 and WH or rgb(236, 232, 218) end, rgb(224, 220, 206), WH)
    -- gewoelbte Windschutzscheibe mit weissem Rahmen
    local GL, top, bot = rgb(160, 206, 230), {}, {}
    for i = -3, 3 do local x = i / 3; bot[#bot + 1], top[#top + 1] = { x * 0.60, 1.10, 0.66 - x * x * 0.20 }, { x * 0.54, 1.38, 0.50 - x * x * 0.20 } end
    for i = 1, 6 do quad(m, i % 3 == 1 and rgb(200, 230, 244) or GL, bot[i], bot[i + 1], top[i + 1], top[i]) end
    local fr = {} for i, p in ipairs(top) do fr[i] = { p[1], p[2], p[3], 0.020 } end tube(m, fr, 4, WH)
    for s = -1, 1, 2 do
      -- Haifischgrinsen am Bug
      local function side(z, v) -- Punkt auf der roten Bordwand, v = 0 unten, 1 oben
        for k = 1, #st - 1 do
          local a, b = st[k], st[k + 1]
          if z <= b[1] then
            local t = (z - a[1]) / (b[1] - a[1])
            local w, y, bb, k0 = a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, a[4] + (b[4] - a[4]) * t, a[5] + (b[5] - a[5]) * t
            local ym, wm = k0 + (y - k0) * 0.48, bb + (w - bb) * 0.62
            return { s * (wm + (w - wm) * v + 0.016), ym + (y - ym) * v, z + 0.006 }
          end
        end
      end
      local z0, z1, n = 0.50, 1.50, 7
      for i = 0, n - 1 do
        local a, b = z0 + (z1 - z0) * i / n, z0 + (z1 - z0) * (i + 1) / n
        local function low(z) local q = (z - z0) / (z1 - z0); return 0.62 - 0.52 * sin(min(1, q * 1.3) * pi * 0.62) end
        quad(m, BLACK, side(a, 0.66), side(b, 0.66), side(b, low(b)), side(a, low(a)))
        local function out(p) p[1] = p[1] + s * 0.010; p[3] = p[3] + 0.004; return p end
        if i > 0 then quad(m, WHITE, out(side(a, 0.66)), out(side(b, 0.66)), out(side((a + b) / 2, 0.66 - (0.66 - low((a + b) / 2)) * 0.62))) end
        if i > 0 and i < n - 1 then quad(m, WHITE, out(side(a, low(a))), out(side(b, low(b))), out(side((a + b) / 2, low((a + b) / 2) + 0.18))) end
      end
      -- Glubschaugen auf dem Deck
      local e = { s * 0.20, 1.46, 1.02, 0.155, 0.185, 0.155 }
      ball(m, e, seg(13), 9, function(_, ny) return ny < -0.6 and rgb(214, 222, 234) or WHITE end)
      K.spot(m, e, s * 0.10, -0.02, 0.50, 0.55, 1.02, BLACK, 11) K.spot(m, e, s * 0.10 + 0.18, 0.24, 0.16, 0.18, 1.05, WHITE, 7)
      -- Auspuff, Achsen
      lathe(m, "z", s * 0.46, 0.66, -1.52, seg(11), { { 0.20, 0.10, STEEL }, { 0.02, 0.12, CHROME }, { 0, 0.125, CHROME }, { -0.004, 0.08, BLACK } }, nil, BLACK)
      axle(m, 0.95, 0.42, s * 0.92, rgb(70, 78, 92), 0.06)
    end
    -- Rettungsring an der Seite
    for s = -1, 1, 2 do
      local p = {}
      for i = 0, 12 do local t = i * pi / 6; p[i + 1] = { s * 0.76, 0.76 + sin(t) * 0.17, -0.42 + cos(t) * 0.17, 0.055 } end
      tube(m, p, 6, function(k) return (k - 1) // 3 % 2 == 0 and P or WHITE end)
    end
    -- Aussenborder und Fahnenstange
    lathe(m, "y", 0, 0.94, -1.58, seg(12), { { -0.10, 0.17, DARK }, { -0.06, 0.23, DARK }, { 0.04, 0.24, P }, { 0.10, 0.24, DARK }, { 0.24, 0.17, DARK }, { 0.28, 0.06, DARK } }, DARK, DARK)
    m:box(-0.055, 0.40, -1.64, 0.055, 0.86, -1.50, GREY) m:box(-0.10, 0.94, -1.48, 0.10, 1.00, -1.30, GREY)
    lathe(m, "z", 0, 0.46, -1.72, 8, { { 0.20, 0.05, GREY }, { 0.06, 0.07, GREY } }, GREY, GREY)
    tube(m, { { 0.60, 1.04, -1.26, 0.016 }, { 0.60, 1.86, -1.30, 0.014 } }, 5, CHROME, nil, CHROME)
    for s = -1, 1, 2 do tube(m, { { s * 0.55, 1.10, -0.30, 0.02 }, { s * 0.55, 1.10, 0.20, 0.02 } }, 4, GOLD) end
  end
  --- goldener Propeller
  function SPIN.boat(m)
    for i = 0, 2 do
      local a = i * 2 * pi / 3
      local function p(t, r, z) return { sin(a + t) * r, cos(a + t) * r, z } end
      quad(m, i == 0 and rgb(255, 220, 110) or GOLD, p(-0.5, 0.05, 0.02), p(0.6, 0.05, -0.02), p(0.42, 0.25, -0.03), p(-0.30, 0.27, 0.03))
    end
    ball(m, { 0, 0, -0.02, 0.05, 0.05, 0.07 }, 7, 5, GOLD2)
    return m
  end
  --- Wimpel, flattert als eigenes Teil um die Stange
  local FLAG = {}
  function FLAG.boat(m, P)
    local a = {}
    for i = 0, 3 do a[i] = { sin(i * 1.5) * 0.03, i / 3 } end
    for i = 0, 2 do
      local p, q = a[i], a[i + 1]
      quad(m, i % 2 == 0 and P or tint(P, 0.2), { p[1], 0.13 * (1 - p[2]), -p[2] * 0.36 }, { q[1], 0.13 * (1 - q[2]), -q[2] * 0.36 }, { q[1], -0.13 * (1 - q[2]) - 0.001, -q[2] * 0.36 }, { p[1], -0.13 * (1 - p[2]), -p[2] * 0.36 })
    end
    return m
  end

  local PART = { shell = SHELL, tail = TAIL, spin1 = SPIN, flag = FLAG }
  KART.PARTS = { "shell", "tail", "spin1", "flag" }

  --- Kufen des Schlittens; die Raeder-Mods faerben sie um. art: 1 Serie (Silber), 2 Sport, 3 Stollen, 4 Drift, 5 Rallye, 6 Slicks
  local RUN = { { C.CHROME, C.STEEL }, { WHITE, rgb(226, 40, 60) }, { rgb(120, 92, 58), rgb(196, 164, 112) }, { rgb(150, 70, 200), rgb(222, 130, 250) }, { WHITE, rgb(64, 110, 214) }, { rgb(34, 32, 40), GOLD } }
  function KART.runners(art)
    local m, c = G.M3.newMesh(), RUN[art]
    for s = -1, 1, 2 do
      local p = { { -1.70, 0.06 }, { -1.30, 0.05 }, { -0.90, 0.05 }, { -0.50, 0.05 }, { -0.10, 0.05 }, { 0.30, 0.05 }, { 0.70, 0.05 }, { 1.10, 0.06 }, { 1.44, 0.13 }, { 1.68, 0.30 }, { 1.76, 0.52 }, { 1.68, 0.70 }, { 1.54, 0.74 } }
      local r = {}
      for k, q in ipairs(p) do
        local a, b = p[max(1, k - 1)], p[min(#p, k + 1)]
        local dz, dy = b[1] - a[1], b[2] - a[2]
        local l = sqrt(dz * dz + dy * dy)
        local nz, ny = -dy / l * 0.045, dz / l * 0.045
        r[k] = { { s * 0.78, q[2] + ny, q[1] + nz }, { s * 0.92, q[2] + ny, q[1] + nz }, { s * 0.92, q[2] - ny, q[1] - nz }, { s * 0.78, q[2] - ny, q[1] - nz } }
      end
      K.skin(m, r, function(k, i) return art > 1 and k % 2 == 0 and c[2] or i == 1 and c[1] or i == 3 and tint(c[1], -0.3) or tint(c[1], -0.12) end, c[2], c[2], true)
      for _, z in ipairs({ -0.86, 0.62 }) do tube(m, { { s * 0.85, 0.08, z, 0.05 }, { s * 0.80, 0.30, z, 0.045 }, { s * 0.62, 0.52, z, 0.05 } }, 6, art > 1 and c[2] or C.STEEL) end
    end
    K.outline(m, 0.020, true)
    return m
  end

  function KART.build(id, part, P)
    local fn = PART[part][id]
    if not fn then return nil end
    local m = G.M3.newMesh()
    fn(m, P)
    if part == "shell" then G.K3LOOK.lamps(m, id) end
    return m
  end
end
