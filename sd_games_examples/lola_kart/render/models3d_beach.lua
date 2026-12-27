-- 3D-Modelle fuer den Schnurrstrand (Strecke 12): Krabbe, Moewe, Kokosnuss, Eis, Partykatze, Wal, Palme ...
--
-- Gleiche Regeln wie models3d_critters.lua: Hoehe 1, Boden bei y = 0, Blickrichtung +z. Das Modul haengt sich an
-- M3.defineCritters() und M3.CRITTERS an, die uebrigen Dateien muessen davon nichts wissen.
return function(G)
  local sin, cos, abs, pi, floor = math.sin, math.cos, math.abs, math.pi, math.floor
  local C, M3 = G.C, G.M3
  local rgb = gfx.rgb

  -- ===== Modelle =====

  local function crab(new)
    local a, b, dark = rgb(238, 74, 62), rgb(206, 48, 44), rgb(40, 34, 44)
    local m = new():ball(0, 0.40, 0, 0.42, 8, 4, function(k, i) return ((i + k) % 3 == 0) and b or a end, 0.62, 0.72)
    for _, s in ipairs({ -1, 1 }) do
      for k = -1, 1 do
        m:limb(s * 0.34, 0.34, k * 0.16, 0.045, s * 0.62, 0.40, k * 0.26, 0.04, b, 3)
        m:limb(s * 0.62, 0.40, k * 0.26, 0.04, s * 0.72, 0.0, k * 0.32, 0.02, b, 3)
      end
      m:limb(s * 0.30, 0.42, 0.16, 0.06, s * 0.52, 0.66, 0.30, 0.06, a, 4)
      m:ball(s * 0.55, 0.78, 0.32, 0.15, 6, 3, a, 1.1):limb(s * 0.48, 0.86, 0.34, 0.07, s * 0.42, 1.04, 0.38, 0.015, a, 3)
      m:limb(s * 0.62, 0.86, 0.34, 0.07, s * 0.68, 1.02, 0.38, 0.015, a, 3)
      m:limb(s * 0.12, 0.60, 0.20, 0.03, s * 0.12, 0.80, 0.24, 0.03, b, 3)
    end
    m:eyes(0.12, 0.86, 0.24, 0.075, C.white, dark)
    m:box(-0.12, 0.36, 0.29, 0.12, 0.41, 0.32, C.white)
    return m
  end

  local function gull(new)
    local w, grey, dark = C.white, rgb(182, 194, 212), rgb(46, 46, 58)
    local m = new():ball(0, 0, 0, 0.18, 7, 4, function(k) return (k == 1) and grey or w end, 0.9, 1.7)
    m:ball(0, 0.15, 0.28, 0.12, 7, 4, w):limb(0, 0.13, 0.38, 0.05, 0, 0.09, 0.56, 0.012, C.orange, 4)
    m:eyes(0.06, 0.19, 0.36, 0.028, w, dark):box(-0.12, -0.01, -0.46, 0.12, 0.03, -0.26, grey)
    return m
  end

  --- Moewenfluegel, Ursprung an der Schulter; k = 1 rechts, -1 links
  local function gullWing(new, k)
    local function piece(m, x0, x1, z0, z1, col)
      m:box(math.min(k * x0, k * x1), -0.015, z0, math.max(k * x0, k * x1), 0.02, z1, col)
    end
    local m = new()
    piece(m, 0.10, 0.46, -0.14, 0.14, rgb(196, 206, 222))
    piece(m, 0.46, 0.78, -0.18, 0.06, rgb(172, 184, 204))
    piece(m, 0.78, 0.94, -0.20, -0.04, rgb(56, 58, 72))
    return m
  end

  local function partycat(new, fur, furDk, hat)
    local dark, light = rgb(40, 36, 46), rgb(255, 240, 224)
    local m = new():ball(0, 0.34, 0, 0.19, 7, 4, function(k, i) return (i == 7 or i == 1) and light or ((k % 2 == 0) and fur or furDk) end, 1.25)
    m:ball(0, 0.68, 0.02, 0.17, 7, 4, fur, 0.92):hoop(0, 0.52, 0.02, 0.16, 0.03, "y", 8, C.pink)
    for _, s in ipairs({ -1, 1 }) do
      m:prism(3, s * 0.11, 0, 0.78, 0.07, 0.90, 0.0, furDk)
      m:limb(s * 0.09, 0.16, 0.02, 0.06, s * 0.11, 0.0, 0.05, 0.07, fur, 4)
      m:limb(s * 0.15, 0.46, 0, 0.045, s * 0.34, 0.66, 0.04, 0.05, fur, 4, nil, light)
    end
    m:prism(6, 0, 0, 0.82, 0.10, 1.10, 0, hat):eyes(0.065, 0.71, 0.17, 0.030, C.white, dark)
    m:box(-0.02, 0.63, 0.17, 0.02, 0.66, 0.20, C.red):limb(0, 0.22, -0.16, 0.035, 0, 0.52, -0.34, 0.03, furDk, 4)
    return m
  end

  --- Kleiner Fisch, Blick nach +z
  local function fish(new, a, b)
    local m = new():ball(0, 0, 0, 0.26, 7, 4, function(k, i) return (k >= 3) and b or a end, 1.1, 1.9)
    m:limb(0, 0, -0.42, 0.07, 0, 0.24, -0.78, 0.03, b, 3):limb(0, 0, -0.42, 0.07, 0, -0.20, -0.76, 0.03, b, 3)
    return m:limb(0, 0.24, 0.05, 0.05, 0, 0.42, -0.20, 0.02, b, 3):eyes(0.17, 0.08, 0.34, 0.05, C.white, rgb(28, 32, 50))
  end

  --- Wal zum Drueberhuepfen: der flache Ruecken liegt bei y = 0, alles andere haengt im Wasser. Blick nach +z.
  local function whale(new)
    local a, b, belly, dark = rgb(70, 128, 206), rgb(54, 106, 184), rgb(226, 236, 246), rgb(28, 32, 50)
    local m = new():ball(0, -0.42, 0, 0.62, 10, 6, function(k, i) return (k >= 5) and belly or (((i + k) % 2 == 0) and a or b) end, 0.62, 1.55)
    m:limb(0, -0.34, -0.80, 0.22, 0, -0.12, -1.18, 0.09, b, 5)
    for _, s in ipairs({ -1, 1 }) do
      m:limb(0, -0.12, -1.14, 0.08, s * 0.42, 0.10, -1.36, 0.02, a, 4)
      m:ball(s * 0.44, -0.24, 0.58, 0.085, 6, 4, C.white):ball(s * 0.49, -0.22, 0.63, 0.045, 5, 3, dark)
      m:limb(s * 0.52, -0.46, 0.18, 0.12, s * 0.92, -0.42, -0.10, 0.03, b, 4)
    end
    return m
  end

  local function palm(new)
    local t1, t2, g1, g2 = rgb(196, 142, 88), rgb(166, 114, 68), rgb(62, 172, 78), rgb(44, 140, 64)
    local m = new():limb(0, 0, 0, 0.040, 0.05, 0.36, 0, 0.032, t1, 5):limb(0.05, 0.36, 0, 0.032, 0.14, 0.72, 0, 0.024, t2, 5)
    local tx, ty = 0.14, 0.72
    for k = 0, 2 do m:ball(tx + cos(k * 2.1) * 0.035, ty - 0.04, sin(k * 2.1) * 0.035, 0.030, 5, 3, rgb(124, 78, 44)) end
    for k = 0, 6 do
      local a = k * 2 * pi / 7
      local dx, dz, col = cos(a), sin(a), (k % 2 == 0) and g1 or g2
      -- ein Wedel: steigt kurz an und haengt dann durch, in der Mitte gefaltet, von oben und unten sichtbar
      local P = { { 0, 0, 0.02 }, { 0.17, 0.09, 0.075 }, { 0.34, -0.03, 0.05 }, { 0.42, -0.15, 0.004 } }
      for i = 1, 3 do
        local p, q = P[i], P[i + 1]
        for _, s in ipairs({ -1, 1 }) do
          local v = {
            m:vert(tx + dx * p[1], ty + p[2], dz * p[1]), m:vert(tx + dx * q[1], ty + q[2], dz * q[1]),
            m:vert(tx + dx * q[1] - dz * s * q[3], ty + q[2] - q[3] * 0.5, dz * q[1] + dx * s * q[3]),
            m:vert(tx + dx * p[1] - dz * s * p[3], ty + p[2] - p[3] * 0.5, dz * p[1] + dx * s * p[3]) }
          m:face(tx + dx * p[1], ty - 9, dz * p[1], col, v[1], v[2], v[3], v[4])
          m:face(tx + dx * p[1], ty + 9, dz * p[1], g2, v[1], v[2], v[3], v[4])
        end
      end
    end
    return m
  end

  local function parasol(new, a, b)
    local m = new():limb(0, 0, 0, 0.018, 0.06, 0.92, 0, 0.018, C.white, 4)
    local n = 8
    for i = 0, n - 1 do
      local u, v = i * 2 * pi / n, (i + 1) * 2 * pi / n
      local col = (i % 2 == 0) and a or b
      local top = m:vert(0.06, 1.0, 0)
      local p, q = m:vert(0.06 + cos(u) * 0.52, 0.74, sin(u) * 0.52), m:vert(0.06 + cos(v) * 0.52, 0.74, sin(v) * 0.52)
      m:face(0.06, 0, 0, col, top, p, q)      -- von oben
      m:face(0.06, 3, 0, col, top, p, q)      -- von unten
    end
    return m
  end

  local function icecream(new)
    local w1, w2 = rgb(232, 180, 96), rgb(206, 148, 66)
    local m = new():limb(0, 0.0, 0, 0.02, 0, 0.52, 0, 0.21, w1, 7, w2, w2)
    m:ball(0, 0.60, 0, 0.25, 8, 4, rgb(255, 170, 200), 0.9):ball(0, 0.88, 0, 0.19, 7, 4, rgb(200, 240, 206), 0.9)
    return m:ball(0.02, 1.06, 0, 0.065, 5, 3, C.red)
  end

  local function coconut(new)
    local a, b, dark = rgb(142, 92, 54), rgb(116, 72, 42), rgb(54, 34, 24)
    local m = new():ball(0, 0.44, 0, 0.44, 8, 5, function(k, i) return ((i + k) % 2 == 0) and a or b end)
    return m:box(-0.17, 0.52, 0.36, -0.07, 0.62, 0.45, dark):box(0.07, 0.52, 0.36, 0.17, 0.62, 0.45, dark):box(-0.05, 0.32, 0.38, 0.05, 0.42, 0.46, dark)
  end

  --- Wasser der Lagune: 6 x 6 Felder in zwei Tuerkistoenen, Kantenlaenge 1, Mitte im Ursprung
  local function lagoon(new)
    local m, n, a, b, hi = new(), 6, rgb(64, 204, 206), rgb(50, 188, 198), rgb(128, 230, 226)
    for i = 0, n - 1 do
      for k = 0, n - 1 do
        local x0, z0, x1, z1 = i / n - 0.5, k / n - 0.5, (i + 1) / n - 0.5, (k + 1) / n - 0.5
        local col = ((i * 5 + k * 3) % 7 == 0) and hi or ((i + k) % 2 == 0) and a or b
        m:face((x0 + x1) / 2, -1, (z0 + z1) / 2, col, m:vert(x0, 0, z0), m:vert(x1, 0, z0), m:vert(x1, 0, z1), m:vert(x0, 0, z1))
      end
    end
    return m
  end

  --- Flamingo-Reifen: Schwimmring um das Kart, vorn Hals und Kopf
  local function flamingoRing(new)
    local p1, p2 = rgb(255, 132, 180), rgb(250, 104, 160)
    local m, n = new(), 12
    for i = 0, n - 1 do
      local a, b = i * 2 * pi / n - 0.09, (i + 1) * 2 * pi / n + 0.09      -- ueberlappt, damit keine Luecken bleiben
      m:limb(sin(a) * 1.45, 0, cos(a) * 1.75, 0.40, sin(b) * 1.45, 0, cos(b) * 1.75, 0.40, (i % 2 == 0) and p1 or p2, 5)
    end
    -- Hals und Kopf links vorn, damit das Kart sie nicht verdeckt
    m:limb(-1.25, 0.1, 1.2, 0.26, -1.75, 1.35, 1.35, 0.18, p1, 5):limb(-1.75, 1.35, 1.35, 0.18, -1.60, 1.95, 1.25, 0.17, p1, 5)
    m:ball(-1.60, 2.15, 1.40, 0.34, 7, 4, p1):limb(-1.60, 2.08, 1.68, 0.14, -1.60, 1.78, 2.10, 0.03, rgb(50, 44, 54), 4)
    for _, e in ipairs({ -1, 1 }) do m:ball(-1.60 + e * 0.27, 2.25, 1.50, 0.08, 5, 3, rgb(40, 34, 44)) end
    return m
  end

  --- Monsterwelle, quer ueber die Bahn (Breite 17), bricht nach vorn (+z)
  local function tidal(new)
    local m = new()
    local prof = { { 0.0, -1.6 }, { 1.5, -0.8 }, { 2.6, 0.2 }, { 3.4, 1.4 }, { 2.7, 2.5 } }       -- Hoehe, Tiefe
    local cols = { rgb(30, 128, 190), rgb(46, 160, 212), rgb(250, 254, 255), rgb(214, 242, 250) }
    local n = 7
    for i = 0, n - 1 do
      local x0, x1 = -8.5 + i * 17 / n, -8.5 + (i + 1) * 17 / n
      local h0, h1 = 0.86 + 0.14 * cos(i * 2.2), 0.86 + 0.14 * cos((i + 1) * 2.2)
      for k = 1, #prof - 1 do
        local p, q = prof[k], prof[k + 1]
        local a, b = m:vert(x0, p[1] * h0, p[2]), m:vert(x1, p[1] * h1, p[2])
        local c, d = m:vert(x1, q[1] * h1, q[2]), m:vert(x0, q[1] * h0, q[2])
        m:face((x0 + x1) / 2, -9, 9, cols[k], a, b, c, d)        -- Rueckseite, die der Surfer sieht
        m:face((x0 + x1) / 2, 9, -9, cols[k], a, b, c, d)        -- Vorderseite
      end
    end
    return m
  end

  local baseDefine = M3.defineCritters
  -- ----- Vulkanfahrt (tracks/track12_volcano.lua), Masse in Welteinheiten, Kristalle und Zapfen Hoehe 1 -----

  local function gem(new, ca, cb, n)
    local m = new()
    if n == 0 then                          -- Tab5: zwei schlichte Spitzen
      return m:limb(0, 0, 0, 0.15, 0.02, 1, 0, 0.008, ca, 5):limb(0.16, 0, 0.1, 0.12, 0.34, 0.6, 0.18, 0.008, cb, 4)
    end
    for i = 0, n - 1 do
      local t = i * 2.4
      local r, h, w = (i == 0) and 0 or 0.20, (i == 0) and 1 or 0.45 + (i * 7 % 5) * 0.07, (i == 0) and 0.17 or 0.11
      local bx, bz, tx, tz = sin(t) * r, cos(t) * r, sin(t) * r * 1.9, cos(t) * r * 1.9
      local mx, mz = bx + (tx - bx) * 0.75, bz + (tz - bz) * 0.75
      m:limb(bx, 0, bz, w * 0.8, mx, h * 0.75, mz, w, (i % 2 == 0) and ca or cb, 5)
      m:limb(mx, h * 0.75, mz, w, tx, h, tz, 0.008, C.white, 5)
    end
    return m
  end

  --- Schatzinsel: Fels, Goldhaufen, offene Truhe voller Edelsteine
  local function treasure(new, full)
    local gold, gold2, br, br2 = rgb(255, 212, 64), rgb(240, 170, 30), rgb(140, 82, 46), rgb(116, 64, 36)
    local jewel = { gold, rgb(90, 236, 255), gold2, rgb(255, 120, 220), gold, rgb(130, 255, 150) }
    local m = new():prism(full and 12 or 7, 0, 0, -2, 9.5, 1.6, 7.4, rgb(142, 82, 84), rgb(214, 150, 96))
    m:ball(0.5, 1.4, -1.0, 5.4, full and 11 or 6, full and 5 or 2, function(k, i) return ((i + k) % 2 == 0) and gold or gold2 end, 0.45)
    for i = 0, full and 20 or -1 do
      local a, r = i * 2.4, 5.2 + (i * 5 % 7) * 0.3
      m:prism(6, sin(a) * r, cos(a) * r, 1.6, 0.6, 1.95, 0.6, (i % 2 == 0) and gold or gold2, gold)
    end
    m:box(-3.2, 3.0, 0.4, 3.2, 5.8, 4.0, br, gold):box(-3.2, 5.8, -0.4, 3.2, 8.8, 0.4, br2)
    for _, s in ipairs(full and { -2.3, 2.3 } or {}) do m:box(s - 0.35, 2.9, 0.3, s + 0.35, 5.9, 4.1, gold2):box(s - 0.35, 5.8, -0.5, s + 0.35, 8.9, 0.5, gold2) end
    m:box(-0.6, 4.4, 4.0, 0.6, 5.6, 4.25, gold)
    for i = 0, full and 9 or 3 do m:ball(-2.4 + i * (full and 0.55 or 1.6), 6.0 + (i % 3) * 0.35, 1.6 + (i % 2) * 1.1, full and 0.65 or 0.9, full and 5 or 4, full and 3 or 2, jewel[i % 6 + 1]) end
    return m
  end

  --- Totenkopf mit Katzenohren
  local function catSkull(m, x, y, z, r, bone, dark, eye, seg, rings)
    m:ball(x, y, z, r, seg, rings, bone, 0.86, 0.45)
    for _, s in ipairs({ -1, 1 }) do
      m:prism(4, x + s * r * 0.62, z, y + r * 0.48, r * 0.36, y + r * 1.35, 0, bone)
      m:ball(x + s * r * 0.38, y + r * 0.10, z + r * 0.40, r * 0.24, 6, 4, dark, 1.1, 0.4)
      if eye then m:ball(x + s * r * 0.38, y + r * 0.10, z + r * 0.50, r * 0.10, 5, 3, eye, 1, 0.4) end
    end
    m:box(x - r * 0.42, y - r * 1.08, z - r * 0.1, x + r * 0.42, y - r * 0.62, z + r * 0.30, bone)
    for k = -1, 1 do m:box(x + k * r * 0.26 - r * 0.04, y - r * 1.06, z + r * 0.28, x + k * r * 0.26 + r * 0.04, y - r * 0.66, z + r * 0.34, dark) end
    return m
  end

  --- Gestrandetes Piratenschiff mit Katzenflagge, Bug nach -x
  local function wreck(new, full)
    local br, br2, wood, cloth, dark = rgb(140, 82, 46), rgb(116, 64, 36), rgb(178, 120, 70), rgb(250, 240, 216), rgb(34, 30, 42)
    local n = full and 8 or 5
    local m = new():limb(-13, 1.2, -1.5, 1.2, -6, 1.8, 0, 4.6, br, n):limb(-6, 1.8, 0, 4.6, 7, 2.0, 1, 4.9, br2, n)
    m:limb(7, 2.0, 1, 4.9, 14, 4.8, 2, 3.2, br, n, br2, br2)
    m:limb(-4, 3, 0, 0.55, -6, 25, -1, 0.4, wood, 5):limb(5, 3, 1, 0.5, 4, 20, 0, 0.35, wood, 5)
    m:limb(-12.5, 20, -0.5, 0.3, 1, 20.6, -0.5, 0.3, wood, 4):limb(-13, 1.5, -1.5, 0.6, -20, 7, -3, 0.3, wood, 4)
    m:box(-12, 11, -0.62, 0.5, 20.2, -0.40, cloth):box(-12.7, 21.0, -1.2, -6, 25.2, -1.0, dark)
    catSkull(m, -9.3, 23.2, -0.95, 1.2, C.white, dark, nil, full and 7 or 5, full and 4 or 3)
    return m
  end

  local function defineVolcano(new, def)
    local full = G.detail3d >= 2
    local n = full and 6 or 0
    def("gemA", gem(new, rgb(90, 236, 255), rgb(40, 180, 240), n)); def("gemB", gem(new, rgb(255, 120, 220), rgb(214, 60, 190), n))
    def("gemC", gem(new, rgb(130, 255, 150), rgb(40, 206, 110), n))
    if full and r3d.mesh_glass then for _, k in ipairs({ "gemA", "gemB", "gemC" }) do if M3.id[k] then r3d.mesh_glass(M3.id[k]) end end end
    def("treasure", treasure(new, full)); def("wreck", wreck(new, full))
    def("catskull", catSkull(new(), 0, 0, 0, 1, rgb(244, 226, 196), rgb(60, 20, 30), rgb(255, 190, 60), full and 12 or 7, full and 8 or 5))
    if full then
      def("spike", new():prism(6, 0, 0, -1, 0, 0.15, 0.28, rgb(112, 66, 82)))
      def("lantern", new():limb(0, -1, 0, 0.18, 0, 4.0, 0, 0.14, rgb(116, 74, 46), 4):box(-0.42, 3.9, -0.42, 0.42, 5.0, 0.42, rgb(255, 226, 130), rgb(116, 74, 46)))
    end
    -- Felstor: verschlafener Mund mitten im Stein
    local door = new():box(-8.6, -0.5, -0.8, 8.6, 10.9, 0.8, rgb(150, 116, 104), rgb(126, 98, 92))
    for _, z in ipairs({ -0.95, 0.80 }) do
      door:box(-3.4, 4.0, z, 3.4, 4.7, z + 0.15, rgb(44, 40, 54)):box(-4.1, 4.4, z, -3.4, 5.4, z + 0.15, rgb(44, 40, 54)):box(3.4, 4.4, z, 4.1, 5.4, z + 0.15, rgb(44, 40, 54))
    end
    def("rockdoor", door)
    -- Lore: offener Holzkasten mit Eisenrand und vier Raedern
    local w1, w2, iron = rgb(196, 124, 62), rgb(160, 96, 48), rgb(92, 96, 116)
    local lore = new()
    for _, s in ipairs({ -1, 1 }) do
      lore:box(s * 2.35 - 0.12, 0.55, -2.7, s * 2.35 + 0.12, 2.0, 2.7, w1, iron)
      lore:box(-2.35, 0.55, s * 2.7 - 0.12, 2.35, 1.8, s * 2.7 + 0.12, w2, iron)
      if full then for _, z in ipairs({ -1.7, 1.7 }) do lore:limb(s * 2.45, 0.5, z, 0.55, s * 2.75, 0.5, z, 0.55, iron, 7, rgb(196, 204, 222), rgb(196, 204, 222)) end end
    end
    lore:box(-2.35, 0.45, -2.7, 2.35, 0.6, 2.7, w2)
    def("lore", lore)
    -- Lava, die auf der Bruecke liegt: flacher Kuchen mit hellen Flecken
    local pool = new():prism(full and 14 or 8, 0, 0, 0, 13.5, 0.25, 12.5, rgb(255, 120, 30), rgb(255, 120, 30))
    for i = 0, full and 9 or 4 do
      local a, r = i * 2.4, 3 + (i * 5 % 8)
      pool:prism(6, sin(a) * r, cos(a) * r, 0.2, 1.9, 0.38, 1.6, rgb(255, 196, 60), rgb(255, 222, 100))
    end
    def("lavapool", pool)
  end

  function M3.defineCritters(def, new)
    baseDefine(def, new)
    def("crab", crab(new)); def("gull", gull(new)); def("gullWingR", gullWing(new, 1)); def("gullWingL", gullWing(new, -1))
    def("partycatA", partycat(new, rgb(244, 158, 74), rgb(206, 116, 44), C.padCyan))
    def("partycatB", partycat(new, rgb(168, 160, 158), rgb(124, 116, 118), C.gold))
    def("whale", whale(new)); def("palm", palm(new)); def("coconut", coconut(new)); def("icecream", icecream(new)); def("lagoon", lagoon(new))
    def("ring", flamingoRing(new)); def("tidal", tidal(new))
    defineVolcano(new, def)
    if G.detail3d >= 2 then               -- nur fuer klares Wasser bei vollen Details, siehe tracks/track12_sealife.lua
      def("fishA", fish(new, rgb(255, 146, 40), C.white)); def("fishB", fish(new, rgb(255, 222, 70), rgb(40, 110, 220)))
      def("fishC", fish(new, rgb(240, 96, 150), rgb(255, 214, 224)))
    end
    def("parasolA", parasol(new, C.red, C.white)); def("parasolB", parasol(new, rgb(70, 206, 208), rgb(255, 238, 200)))
  end

  -- ===== Zeichnen =====

  --- Moewe mit schlagenden Fluegeln; (x,y,z) = Koerpermitte, s = Groesse
  function M3.drawGull(x, y, z, yaw, s, now, roll)
    local flap = sin(now * 7) * 0.55
    r3d.mesh(M3.id.gull, x, y, z, yaw, s, 0, roll or 0)
    r3d.mesh(M3.id.gullWingR, x, y + 0.05 * s, z, yaw, s, 0, 0.12 + flap + (roll or 0))
    r3d.mesh(M3.id.gullWingL, x, y + 0.05 * s, z, yaw, s, 0, -0.12 - flap + (roll or 0))
  end

  -- Eintrag: Modell, Hoehe, fn(ob, x, y, z, yaw, h, now, sway)
  M3.CRITTERS.crab = { "crab", 2.0, function(_, x, y, z, yaw, h, now)     -- laeuft natuerlich seitwaerts
    r3d.mesh(M3.id.crab, x, y + abs(sin(now * 14)) * 0.08 * h, z, yaw + pi / 2, h, 0, sin(now * 14) * 0.10)
  end }
  M3.CRITTERS.gull = { "gull", 3.0, function(_, x, y, z, yaw, h, now)
    M3.drawGull(x, y + h * 0.42 + sin(now * 3) * 0.25, z, yaw, h * 0.95, now)
  end }
  -- Polonaese: der Vorderste ist das Hindernis, zwei Freunde huepfen dicht hinterher
  M3.CRITTERS.conga = { "partycatA", 3.0, function(ob, x, y, z, yaw, h, now)
    for k = 0, 2 do
      local back = k * h * 0.62
      local hop = abs(sin(now * 6 + k * 0.9)) * 0.16 * h
      r3d.mesh((k % 2 == 0) and M3.id.partycatA or M3.id.partycatB, x - sin(yaw) * back, y + hop, z - cos(yaw) * back, yaw + sin(now * 3 + k) * 0.3, h, 0, sin(now * 6 + k * 0.9) * 0.14)
    end
  end }
end
