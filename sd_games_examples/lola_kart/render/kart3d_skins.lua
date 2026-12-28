-- Lola-Kart 3D · Zweitoutfits der elf ersten Fahrer als 3D-Modell
--
-- Wie im gemalten Spiel bleibt der Kopf, nur Kleidung und Zubehoer wechseln. Ein Outfit ist ein eigener Fahrer "<id>_skin":
-- Er erbt den Steckbrief aus kart3d_drivers.lua und ueberschreibt, was anders ist. Den Rumpf malt tools/build_kart3d_art.py.
--   gear(r, m)                    Zubehoer am Kopf          neckwear(r, m, ring, y, w)   Kragen, ring(farbe, hoehe, dicke, radius)
--   extra(r, m)                   Zubehoer am Rumpf         cape = { aussen, innen, saum }   Umhang, flattert im Fahrtwind
--   bubble = Farbe                Glashelm, als Ring gezeichnet, der immer zur Kamera schaut
return function(G)
  local sin, cos, pi, min, max = math.sin, math.cos, math.pi, math.min, math.max
  local K, DRV = G.K3KIT, G.K3DRV
  local rgb, seg = gfx.rgb, K.seg
  local T = DRV.TOOLS                  -- onHead, atPixel, HEAD (Zubehoer der Grundfiguren)
  local onHead, HEAD = T.onHead, T.HEAD
  local WHITE, INK, GOLD, GOLD2 = rgb(255, 255, 255), K.INK, rgb(250, 196, 52), rgb(196, 132, 28)
  local RED, RED2, NAVY, NAVY2 = rgb(222, 44, 40), rgb(170, 26, 34), rgb(38, 44, 66), rgb(56, 64, 92)

  --- Band rund um den Kopf auf Hoehe t (0 = Scheitel), lift = Abstand zur Haut, dip = hinten tiefer
  local function band(r, m, t, thick, lift, dip, col)
    local n, p = seg(20), {}
    for i = 0, n do local a = i * 2 * pi / n; local x, y, z = onHead(r, t - dip * cos(a), a, lift); p[i + 1] = { x, y, z, thick } end
    return K.tube(m, p, 5, col)
  end
  --- Zwei Baender, die hinten vom Knoten haengen
  local function tassels(r, m, t, len, col, col2)
    local x, y, z = onHead(r, t, pi, 0.03)
    K.ellipsoid(m, { x, y, z, 0.055, 0.05, 0.045 }, seg(8), 5, col2)
    for s = -1, 1, 2 do
      K.tube(m, { { s * 0.02, y, z, 0.030 }, { s * 0.08, y - len * 0.5, z - 0.05, 0.030 }, { s * 0.10, y - len, z - 0.02, 0.034 }, { s * 0.11, y - len - 0.10, z - 0.01, 0.050 }, { s * 0.11, y - len - 0.13, z - 0.01, 0.02 } }, 6,
        function(k) return k == 3 and col2 or col end, col, col)
    end
  end
  --- Brille auf der Stirn, zwei Glaeser mit Rand
  local function goggles(r, m, t, az, w, h, rim, glass)
    for s = -1, 1, 2 do
      local x, y, z = onHead(r, t, s * az, 0.035)
      local f = { -s * 0.32, 0.25, 0.90 }
      K.disc(m, x, y, z, f, w, h, rim, 14)
      K.disc(m, x + f[1] * 0.012, y + f[2] * 0.012, z + f[3] * 0.012, f, w * 0.78, h * 0.76, glass, 12)
      K.poly(m, x + f[1] * 0.02, y + f[2] * 0.02, z + f[3] * 0.02, f, { { -0.05, -0.04 }, { -0.02, -0.04 }, { 0.03, 0.04 }, { 0.0, 0.04 } }, WHITE)
      local p, n = {}, seg(12)
      for i = 0, n do local q = i * 2 * pi / n; p[i + 1] = { x + cos(q) * w * 0.94, y + sin(q) * h * 0.96, z + s * cos(q) * w * 0.33 - sin(q) * h * 0.26 + 0.01, 0.022 } end
      K.tube(m, p, 5, rim)
    end
  end
  --- Karomuster fuer Halstuecher
  local function check(a, b) return function(k, i) return (k + i) % 2 == 0 and a or b end end

  local CHECK, CHECK2 = rgb(248, 246, 240), rgb(38, 36, 40)
  local SUIT, SUIT2, ORANGE = rgb(238, 232, 222), rgb(206, 196, 184), rgb(240, 112, 36)
  local FROCK = rgb(42, 42, 46)
  local LEATHER, LEATHER2 = rgb(112, 68, 40), rgb(80, 46, 28)

  local function scarf(r, m, ring, y, w)
    ring(check(CHECK, CHECK2), 0, 0.062, w)
    K.ellipsoid(m, { 0, y, -w * 0.95 - 0.02, 0.075, 0.065, 0.06 }, seg(8), 5, function(nx, ny) return nx * ny > 0 and CHECK or CHECK2 end)
    return K.outline(m, 0.014)
  end
  local function gloves(r, m, L, col, col2, cuff)
    K.lathe(m, "z", 0, 0, L * 0.55, seg(10), { { -0.05, 0.088, WHITE }, { 0.05, 0.098, WHITE } }, cuff, cuff)
    K.ellipsoid(m, { 0, 0.005, L + 0.03, 0.128, 0.128, 0.145 }, seg(12), seg(8), function(nx, ny, nz) return ny < -0.55 and col2 or ny > 0.55 and nz < 0.5 and K.tint(col, 0.25) or col end)
    K.outline(m, 0.018)
  end

  local SKINS = {
    lola = { upper = SUIT, ring = ORANGE, lower = SUIT, tip = ORANGE, pad = rgb(200, 84, 24), bubble = rgb(178, 236, 228),
      neckwear = function(r, m, ring) ring(ORANGE, 0.02, 0.060, (r.half or 0.4) * 0.86) ring(rgb(206, 214, 222), 0.085, 0.030, (r.half or 0.4) * 0.92) return K.outline(m, 0.014) end },

    snuggles = { upper = FROCK, ring = false, lower = FROCK, tip = WHITE, scarf = false,
      gear = function(r, m)
        HEAD.snuggles(r, m)
        -- Zylinder mit Goldband
        local y, n, B, B2 = r.head.h - 0.07, seg(20), rgb(40, 38, 42), rgb(74, 72, 80)
        K.lathe(m, "y", 0, y, -0.02, n, { { 0.0, 0.10, B }, { 0.005, 0.40, B2 }, { 0.035, 0.40, B }, { 0.045, 0.255, GOLD }, { 0.125, 0.250, B }, { 0.29, 0.262, B }, { 0.43, 0.295, B2 }, { 0.445, 0.27, B } }, B, B)
        m:box(-0.045, y + 0.04, 0.225, 0.045, y + 0.13, 0.262, GOLD2)
      end,
      neckwear = function(r, m, _, y, w)
        for s = -1, 1, 2 do
          local rings = { {}, {} }
          for i, p in ipairs({ { 0.02, 0.03 }, { 0.15, 0.085 }, { 0.15, -0.085 }, { 0.02, -0.03 } }) do rings[1][i], rings[2][i] = { s * p[1], y + p[2], w * 0.98 }, { s * p[1], y + p[2], w * 0.98 + 0.09 } end
          K.skin(m, rings, RED2, RED2, RED)
        end
        K.ellipsoid(m, { 0, y, w * 0.98 + 0.07, 0.042, 0.05, 0.05 }, seg(8), 5, RED2)
        return K.outline(m, 0.014)
      end },

    fox = { lower = LEATHER, tip = LEATHER2, pad = rgb(58, 32, 20), scarf = { CHECK, CHECK2 }, check = true, neckwear = scarf,
      gear = function(r, m)
        HEAD.fox(r, m)
        band(r, m, 0.20, 0.036, 0.012, 0.10, LEATHER2)
        goggles(r, m, 0.17, 0.42, 0.155, 0.125, LEATHER, rgb(126, 214, 246))
        local x, y, z = onHead(r, 0.30, pi, 0.045)
        m:box(x - 0.05, y - 0.045, z - 0.012, x + 0.05, y + 0.045, z + 0.02, GOLD)
      end },

    orange = { collar = false, scarf = { NAVY, CHECK }, check = true, paint = "orange_skin",
      neckwear = function(r, m, ring, y, w)
        ring(check(NAVY, CHECK), 0, 0.056, w)
        K.ellipsoid(m, { 0, y, -w * 0.95 - 0.02, 0.075, 0.065, 0.06 }, seg(8), 5, NAVY)
        return K.outline(m, 0.014)
      end,
      gear = function(r, m)
        HEAD.orange(r, m)
        -- Strickmuetze sitzt frech schief nach hinten
        local h, n = r.head.h, seg(14)
        local cx, cz = 0.03, -0.10
        K.lathe(m, "y", cx, h - 0.115, cz, n, { { 0, 0.31, NAVY2 }, { 0.075, 0.325, NAVY }, { 0.08, 0.30, function(i) return i % 2 == 0 and NAVY2 or NAVY end }, { 0.17, 0.255, function(i) return i % 2 == 0 and NAVY2 or NAVY end }, { 0.235, 0.14, NAVY2 }, { 0.25, 0.04, NAVY2 } }, NAVY, NAVY2)
        K.ellipsoid(m, { cx, h + 0.145, cz, 0.04, 0.035, 0.04 }, seg(7), 5, NAVY)
      end },

    baby = { cape = { rgb(236, 58, 48), rgb(184, 34, 36) },
      neckwear = function(r, m, ring) ring(rgb(236, 58, 48), 0.01, 0.045, (r.half or 0.4) * 0.80) return K.outline(m, 0.012) end },

    duck = { cape = { rgb(170, 26, 48), rgb(116, 16, 34), WHITE }, paint = "duck",
      neckwear = function(r, m, ring)
        local FUR, DOT = rgb(250, 246, 238), rgb(52, 44, 52)
        ring(function(k, i) return (k % 3 == 1 and i % 3 == 0) and DOT or FUR end, -0.02, 0.095, (r.half or 0.4) * 0.82)
        return K.outline(m, 0.014)
      end,
      crown = function(r, m)
        -- Kaiserkrone: acht goldene Platten mit Juwelen, darueber ein Buegel von vorn nach hinten und ein Kreuz
        local y0, BLUE, GREEN, RUBY = r.head.h - 0.085, rgb(40, 104, 226), rgb(26, 158, 84), rgb(224, 38, 56)
        local LIGHT = rgb(255, 222, 108)
        for i = 0, 7 do
          local a, w, h = i * pi / 4, 0.150, i % 2 == 0 and 0.42 or 0.34
          local sx, cz = sin(a), cos(a)
          local function at(u, v, d) local q = 0.335 + d + v * 0.05; return { sx * q + cz * u, y0 + v, (cz * q - sx * u) * 0.94 } end
          local front, back = {}, {}
          for k, p in ipairs({ { -w, 0 }, { -w, h * 0.74 }, { -w * 0.62, h * 0.95 }, { 0, h }, { w * 0.62, h * 0.95 }, { w, h * 0.74 }, { w, 0 } }) do front[k], back[k] = at(p[1], p[2], 0.02), at(p[1], p[2], -0.02) end
          K.skin(m, { back, front }, GOLD2, GOLD2, i % 2 == 0 and GOLD or LIGHT)
          -- grosser Stein in der Mitte, kleine in den Ecken
          local main = i % 4 == 0 and BLUE or i % 2 == 0 and GREEN or RUBY
          local function gem(u, v, s, col) local p = at(u, v, 0.022) K.ellipsoid(m, { p[1], p[2], p[3], s, s, s }, seg(7), 5, col) end
          gem(0, h * 0.50, 0.050, main)
          if K.fine then
            for q = -1, 1, 2 do gem(q * 0.088, h * 0.24, 0.024, main == RUBY and GREEN or RUBY) gem(q * 0.088, h * 0.70, 0.022, rgb(255, 250, 236)) end
          end
        end
        K.ellipsoid(m, { 0, y0 + 0.16, 0, 0.29, 0.13, 0.27 }, seg(12), seg(7), RED2)
        local arch = {}
        for k = 0, 6 do local q = k / 6 * pi; arch[k + 1] = { 0, y0 + 0.36 + sin(q) * 0.20, cos(q) * 0.335, 0.036 } end
        K.tube(m, arch, 6, function(k) return k % 2 == 0 and LIGHT or GOLD end, GOLD, GOLD)
        m:box(-0.022, y0 + 0.58, 0.02, 0.022, y0 + 0.78, 0.06, GOLD, LIGHT):box(-0.070, y0 + 0.665, 0.02, 0.070, y0 + 0.71, 0.06, GOLD, LIGHT)
        K.ellipsoid(m, { 0, y0 + 0.687, 0.062, 0.024, 0.024, 0.018 }, seg(6), 4, RUBY)
      end,
      extra = function(r, m)
        -- Zepter an der linken, Reichsapfel an der rechten Seite
        local w = r.half or 0.4
        K.tube(m, { { -w - 0.04, 0.10, -0.12, 0.026 }, { -w - 0.10, 0.95, -0.20, 0.026 } }, 6, GOLD, GOLD2, GOLD2)
        K.ellipsoid(m, { -w - 0.105, 1.02, -0.206, 0.075, 0.085, 0.075 }, seg(9), 6, RED)
        for i = 0, 3 do local a = i * pi / 2; K.tube(m, { { -w - 0.10, 0.93, -0.20, 0.02 }, { -w - 0.105 + sin(a) * 0.095, 1.02, -0.206 + cos(a) * 0.095, 0.018 }, { -w - 0.11, 1.13, -0.212, 0.018 } }, 4, GOLD) end
        K.ellipsoid(m, { w + 0.10, 0.66, -0.12, 0.105, 0.105, 0.105 }, seg(10), 7, function(_, ny) return math.abs(ny) < 0.18 and RED or GOLD end)
        m:box(w + 0.086, 0.75, -0.134, w + 0.114, 0.90, -0.106, GOLD):box(w + 0.05, 0.81, -0.134, w + 0.15, 0.84, -0.106, GOLD)
        return K.outline(m, 0.012)
      end },

    dobby = { led = GOLD, sock = { rgb(255, 214, 80), rgb(226, 160, 30), rgb(255, 238, 150) } },

    peng_m = { hand = "glove", glove = { RED, RED2, GOLD },
      neckwear = function(r, m, ring) ring(function(k) return k % 2 == 0 and RED or RED2 end, 0.0, 0.036, (r.half or 0.4) * 0.84) return K.outline(m, 0.012) end,
      gear = function(r, m)
        r.strap = RED
        HEAD.peng_m(r, m)
        r.strap = nil
        band(r, m, 0.24, 0.034, 0.012, 0.10, function(k) return k % 2 == 0 and RED or GOLD end)
        tassels(r, m, 0.36, 0.26, RED, GOLD)
      end },
    peng_f = { hand = "glove", glove = { rgb(242, 84, 142), rgb(206, 48, 108), GOLD },
      neckwear = function(r, m, ring) ring(function(k) return k % 2 == 0 and rgb(242, 84, 142) or rgb(206, 48, 108) end, 0.0, 0.036, (r.half or 0.4) * 0.84) return K.outline(m, 0.012) end,
      gear = function(r, m)
        HEAD.peng_f(r, m)
        local P = rgb(236, 74, 134)
        band(r, m, 0.17, 0.034, 0.012, 0.08, function(k) return k % 2 == 0 and P or rgb(248, 170, 110) end)
        tassels(r, m, 0.28, 0.24, P, GOLD)
      end },

    girl = { sleeve = WHITE, sleeve2 = rgb(214, 208, 212), upper = WHITE, lower = WHITE, tip = rgb(252, 205, 172), flapRed = true,
      neckwear = function() return nil end,
      gear = function(r, m)
        HEAD.girl(r, m)
        -- rotes Stirnband, nur vorn und an den Seiten zu sehen
        band(r, m, 0.27, 0.036, 0.014, 0.03, function(k) return k % 5 == 0 and RED2 or RED end)
        tassels(r, m, 0.30, 0.34, RED, RED2)
      end },

    boy = { sleeve = rgb(52, 108, 230), sleeve2 = rgb(70, 220, 236), neckwear = function(r, m, ring) ring(rgb(70, 220, 236), 0, 0.026, (r.half or 0.4) * 0.80) return m end,
      gear = function(r, m)
        HEAD.boy(r, m)
        -- Kopfhoerer mit Leuchtring
        local w, h, B, A = r.head.w, r.head.h, rgb(40, 118, 214), rgb(244, 180, 60)
        local p, n = {}, seg(16)
        for i = 0, n do local a = (i / n * 2 - 1) * 1.75; p[i + 1] = { sin(a) * (w + 0.05), h * 0.47 + cos(a) * (h * 0.60), -0.02, 0.036 } end
        K.tube(m, p, 6, function(k) return (k <= 2 or k >= n - 1) and A or B end, A, A)
        for s = -1, 1, 2 do
          K.lathe(m, "x", 0, h * 0.40, 0.0, seg(14), { { s * (w - 0.05), 0.15, B }, { s * (w + 0.05), 0.165, A }, { s * (w + 0.09), 0.135, rgb(70, 226, 246) }, { s * (w + 0.105), 0.085, B } }, B, B)
        end
      end },
  }

  for id, t in pairs(SKINS) do
    local r = {}
    for k, v in pairs(DRV.rig(id)) do r[k] = v end
    for k, v in pairs(t) do r[k] = v end
    r.skin = true
    if not r.paint then r.paint = id .. "_skin" end
    if r.glove then r.gloves = function(m, L) gloves(r, m, L, r.glove[1], r.glove[2], r.glove[3]) end end
    DRV.add(id .. "_skin", r)
  end
end
