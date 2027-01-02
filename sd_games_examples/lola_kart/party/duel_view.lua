-- Lola-Kart 3D · Pfotenparty: Bild zum Leckerli-Stechen (Regeln: duel.lua)
--
-- Alle Gleichstehenden sitzen um einen gedeckten Tisch, darauf eine Servierglocke. Was darunter liegt, steht in MAKE (3D) und
-- FLAT (gemalt, ohne r3d.scene und auf dem Tab5). Name, Groesse und Ton sind bei allen Dingen gleich: Nur das Ding selbst verraet,
-- ob man druecken soll. Bei etwas Falschem zucken die Figuren erst zurueck, wenn man laengst haette reagieren koennen.
return function(G)
  local PARTY, KIT, K, M3 = G.PARTY, G.KIT, G.K3KIT, G.M3
  local DUEL, T = PARTY.DUEL, PARTY.STRAND.tools
  local sin, cos, pi, abs, min, max, floor = math.sin, math.cos, math.pi, math.abs, math.min, math.max, math.floor
  local rgb = gfx.rgb
  local WHITE, INK, PINK, RED = rgb(255, 255, 255), rgb(27, 31, 68), rgb(244, 74, 150), rgb(226, 52, 58)
  local STEEL, STEEL2, STEEL3 = rgb(206, 216, 230), rgb(168, 180, 200), rgb(236, 242, 250)
  local WALL, WALL2, FLOOR, FLOOR2 = rgb(58, 62, 128), rgb(70, 75, 146), rgb(196, 140, 92), rgb(180, 124, 78)
  local TOP = 0.62                                      -- Hoehe des Tischs
  local swing = T.swing

  -- ===== Dinge in 3D, Vorderseite nach -z, Standflaeche y = 0 =====

  local MAKE = {}
  function MAKE.gurke()
    local m, a, b = M3.newMesh(), rgb(46, 134, 54), rgb(84, 176, 72)
    K.tube(m, { { -0.74, 0.34, 0, 0.05 }, { -0.68, 0.32, 0, 0.17 }, { -0.42, 0.25, 0, 0.23 }, { 0, 0.22, 0, 0.245 }, { 0.42, 0.25, 0, 0.23 }, { 0.68, 0.32, 0, 0.17 }, { 0.74, 0.34, 0, 0.05 } }, 12,
      function(_, i) return (i or 0) % 3 == 0 and b or a end, a, a)
    for i = -2, 2 do m:ball(i * 0.24, 0.40 + (i % 2) * 0.03, -0.14, 0.035, 5, 4, b) end
    m:prism(6, 0.80, 0, 0.32, 0.04, 0.44, 0.03, rgb(150, 116, 60))
    for i = -1, 1 do m:ball(-0.30 + i * 0.16, 0.05, -0.42, 0.13, 10, 4, rgb(206, 236, 160), 0.3); m:ball(-0.30 + i * 0.16, 0.085, -0.42, 0.07, 8, 3, rgb(236, 250, 206), 0.3) end      -- Scheiben
    return m
  end
  function MAKE.zitrone()
    local m, a, b = M3.newMesh(), rgb(255, 222, 46), rgb(246, 200, 28)
    m:ball(-0.10, 0.42, 0.06, 0.42, 14, 9, function(k) return k > 6 and b or a end, 0.95)
    m:ball(-0.10, 0.84, 0.06, 0.10, 8, 5, b); m:ball(0.02, 0.92, 0.06, 0.14, 7, 4, rgb(74, 168, 66), 0.3)
    local n = { 0.25, 0.2, -1 }                         -- halbe Zitrone davor
    m:ball(0.46, 0.27, -0.22, 0.27, 12, 7, a)
    K.disc(m, 0.52, 0.32, -0.475, n, 0.25, 0.25, WHITE, 14); K.disc(m, 0.523, 0.322, -0.487, n, 0.21, 0.21, rgb(255, 238, 120), 14)
    for i = 1, 6 do local t = i * pi / 3; K.disc(m, 0.526 + sin(t) * 0.11, 0.326 + cos(t) * 0.11, -0.50 + sin(t) * 0.03 + cos(t) * 0.02, n, 0.045, 0.045, rgb(255, 214, 40), 7) end
    return m
  end
  function MAKE.spray()
    local m, a, b = M3.newMesh(), rgb(88, 178, 246), rgb(54, 138, 220)
    m:prism(12, 0.08, 0, 0, 0.30, 0.50, 0.30, a, a); m:prism(12, 0.08, 0, 0.50, 0.30, 0.72, 0.11, a); m:prism(10, 0.08, 0, 0.72, 0.12, 0.84, 0.12, WHITE, WHITE)
    m:box(-0.30, 0.84, -0.10, 0.28, 1.04, 0.10, RED); m:box(-0.42, 0.90, -0.05, -0.30, 1.00, 0.05, WHITE)
    K.tube(m, { { -0.14, 0.84, 0, 0.04 }, { -0.20, 0.72, 0, 0.035 }, { -0.16, 0.62, 0, 0.03 } }, 6, RED, RED, RED)
    K.disc(m, 0.08, 0.28, -0.306, { 0, 0, -1 }, 0.15, 0.17, WHITE, 12)
    m:ball(0.08, 0.25, -0.32, 0.07, 8, 5, b); m:prism(6, 0.08, -0.32, 0.27, 0.06, 0.40, 0, b)
    for i, q in ipairs({ { -0.58, 1.00 }, { -0.60, 0.84 }, { -0.74, 1.08 }, { -0.78, 0.92 }, { -0.74, 0.76 } }) do m:ball(q[1], q[2], (i % 2) * 0.08, 0.055, 6, 4, b) end
    return m
  end
  function MAKE.sauger()
    local m, a, b = M3.newMesh(), rgb(232, 60, 72), rgb(178, 34, 50)
    for s = -1, 1, 2 do m:ball(0.20 + s * 0.30, 0.13, -0.16, 0.13, 10, 6, INK) end
    m:ball(0.20, 0.36, 0, 0.40, 14, 8, function(k) return k > 5 and b or a end, 0.80, 0.9); m:ball(0.20, 0.42, 0, 0.42, 14, 3, STEEL2, 0.10, 0.9)
    for s = -1, 1, 2 do m:ball(0.16 + s * 0.13, 0.50, -0.32, 0.085, 7, 5, WHITE); m:ball(0.15 + s * 0.12, 0.49, -0.39, 0.045, 6, 4, INK); m:box(0.16 + s * 0.13 - 0.09, 0.585, -0.42, 0.16 + s * 0.13 + 0.09, 0.625, -0.30, INK) end
    K.tube(m, { { 0.20, 0.64, 0, 0.07 }, { 0.10, 0.96, 0, 0.07 }, { -0.26, 1.06, 0, 0.07 }, { -0.52, 0.80, 0, 0.065 }, { -0.60, 0.30, 0, 0.06 }, { -0.62, 0.14, -0.02, 0.06 } }, 8, function(k) return k % 2 == 0 and STEEL2 or rgb(96, 104, 128) end, STEEL2, STEEL2)
    m:box(-0.86, 0, -0.18, -0.42, 0.13, 0.10, b, a)
    return m
  end
  function MAKE.wanne()
    local m, a, b = M3.newMesh(), rgb(250, 250, 255), rgb(214, 222, 238)
    for _, x in ipairs({ -0.48, 0.48 }) do for s = -1, 1, 2 do m:ball(x, 0.07, s * 0.20, 0.08, 7, 5, rgb(240, 190, 60)) end end
    local lo, hi, inn = {}, {}, {}
    for i = 1, 16 do
      local t = i * pi / 8
      lo[i] = m:vert(sin(t) * 0.60, 0.10, cos(t) * 0.30); hi[i] = m:vert(sin(t) * 0.80, 0.56, cos(t) * 0.42); inn[i] = m:vert(sin(t) * 0.72, 0.53, cos(t) * 0.35)
    end
    for i = 1, 16 do local j = i % 16 + 1; m:face(0, 0.3, 0, i % 2 == 0 and a or b, lo[i], lo[j], hi[j], hi[i]); m:face(0, 0, 0, WHITE, hi[i], hi[j], inn[j], inn[i]) end
    K.disc(m, 0, 0.50, 0, { 0, 1, 0.001 }, 0.72, 0.35, rgb(96, 192, 244), 16)
    for i, q in ipairs({ { -0.42, 0.05, 0.19 }, { -0.20, -0.12, 0.16 }, { -0.16, 0.12, 0.20 }, { 0.06, 0, 0.15 }, { -0.56, -0.08, 0.13 } }) do m:ball(q[1], 0.56 + (i % 2) * 0.04, q[2], q[3], 8, 5, i % 2 == 0 and rgb(232, 246, 255) or WHITE) end
    K.tube(m, { { 0.70, 0.50, 0.12, 0.045 }, { 0.72, 0.86, 0.12, 0.045 }, { 0.60, 0.94, 0.10, 0.045 }, { 0.48, 0.86, 0.06, 0.05 } }, 7, STEEL2, STEEL2, STEEL2)
    m:ball(0.30, 0.60, -0.06, 0.12, 9, 6, rgb(255, 214, 40), 0.8); m:ball(0.34, 0.74, -0.08, 0.075, 8, 5, rgb(255, 214, 40)); m:box(0.31, 0.71, -0.19, 0.37, 0.74, -0.14, rgb(250, 130, 30))      -- Entchen
    return m
  end
  function MAKE.hund()
    local m, a, b, c = M3.newMesh(), rgb(198, 142, 82), rgb(120, 76, 42), rgb(246, 232, 208)
    m:ball(0, 0.30, 0.16, 0.32, 12, 7, a, 1.0); m:ball(0, 0.27, -0.04, 0.20, 10, 6, c, 1.1)
    for s = -1, 1, 2 do m:ball(s * 0.19, 0.08, -0.16, 0.10, 8, 5, c, 0.8, 1.3) end
    m:ball(0, 0.80, 0, 0.34, 14, 8, a, 0.94)
    m:ball(0, 0.68, -0.28, 0.19, 10, 6, c, 0.78, 1.1); m:ball(0, 0.75, -0.48, 0.075, 8, 5, INK, 0.8)
    m:ball(0.03, 0.56, -0.38, 0.075, 7, 5, rgb(246, 110, 130), 1.5, 0.5)                                                                     -- Zunge
    for s = -1, 1, 2 do
      m:ball(s * 0.14, 0.88, -0.27, 0.075, 8, 5, WHITE); m:ball(s * 0.135, 0.88, -0.335, 0.042, 6, 4, INK)
      K.tube(m, { { s * 0.24, 1.04, 0.02, 0.07 }, { s * 0.38, 0.92, -0.02, 0.12 }, { s * 0.41, 0.66, -0.04, 0.12 }, { s * 0.38, 0.52, -0.04, 0.05 } }, 8, b, b, b)
    end
    m:prism(12, 0, 0.02, 0.48, 0.25, 0.56, 0.25, RED, RED); m:ball(0, 0.46, -0.24, 0.07, 7, 5, rgb(255, 201, 58))
    K.tube(m, { { 0.20, 0.26, 0.38, 0.06 }, { 0.42, 0.42, 0.42, 0.055 }, { 0.46, 0.66, 0.36, 0.03 } }, 7, a, a, a)
    return m
  end
  function MAKE.fisch()
    local m, a, b, c = M3.newMesh(), rgb(92, 170, 232), rgb(60, 128, 206), rgb(224, 240, 250)
    m:ball(-0.08, 0.44, 0, 0.56, 16, 9, function(k) return k <= 3 and b or k <= 5 and a or c end, 0.62, 0.42)
    for s = -1, 1, 2 do K.tube(m, { { 0.38, 0.44, 0, 0.09 }, { 0.58, 0.44 + s * 0.14, 0, 0.11 }, { 0.80, 0.44 + s * 0.34, 0, 0.03 } }, 7, b, b, b) end
    for s = -1, 1, 2 do m:ball(-0.40, 0.52, s * 0.185, 0.085, 8, 5, WHITE); m:ball(-0.42, 0.52, s * 0.235, 0.048, 6, 4, INK) end
    K.tube(m, { { -0.20, 0.76, 0, 0.03 }, { 0.02, 0.90, 0, 0.09 }, { 0.24, 0.72, 0, 0.03 } }, 6, b, b, b)
    m:ball(0.02, 0.40, -0.25, 0.14, 8, 5, b, 0.55, 0.3)
    return m
  end
  function MAKE.napf()
    local m, a, b = M3.newMesh(), PINK, rgb(190, 40, 110)
    m:prism(18, 0, 0, 0, 0.66, 0.34, 0.52, a); m:prism(18, 0, 0, 0.34, 0.52, 0.36, 0.44, WHITE, b)
    m:ball(0, 0.34, 0, 0.45, 16, 6, rgb(150, 88, 48), 0.42)
    local brown, lit = rgb(176, 108, 58), rgb(206, 140, 78)
    for i = 1, 15 do local t, r = i * 2.4, 0.09 * (i ^ 0.5); m:ball(sin(t) * r, 0.53 - r * 0.28, cos(t) * r, 0.075, 7, 4, i % 2 == 0 and brown or lit, 0.7) end
    K.paw(m, 0, 0.19, -0.605, { 0, 0.38, -1 }, 0.13, WHITE)
    return m
  end
  function MAKE.stange()
    local m, a, b = M3.newMesh(), rgb(206, 96, 54), rgb(168, 66, 38)
    for i = -1, 1 do
      local x, y = i * 0.20, i == 0 and 0.07 or 0
      K.tube(m, { { x - 0.38, 0.14 + y, -0.10 - i * 0.05, 0.10 }, { x - 0.20, 0.36 + y, 0, 0.115 }, { x + 0.02, 0.60 + y, 0.02, 0.115 }, { x + 0.24, 0.84 + y, 0.04, 0.115 }, { x + 0.32, 0.92 + y, 0.05, 0.06 } }, 9, function(k) return k % 2 == 0 and a or b end, a, a)
    end
    K.tube(m, { { -0.26, 0.50, -0.16, 0.05 }, { 0, 0.44, -0.20, 0.05 }, { 0.30, 0.36, -0.12, 0.05 } }, 7, PINK, PINK, PINK)                                   -- Schleife
    for s = -1, 1, 2 do m:ball(s * 0.13, 0.45 - s * 0.03, -0.25, 0.12, 8, 5, PINK, 0.75, 0.5) end
    m:ball(0, 0.45, -0.29, 0.06, 7, 5, WHITE)
    return m
  end

  function MAKE.dtisch()
    local m, a, b = M3.newMesh(), WHITE, rgb(255, 196, 222)
    m:prism(24, 0, 0, 0.10, 1.36, TOP - 0.03, 1.22, function(i) return i % 2 == 0 and a or b end); m:prism(24, 0, 0, TOP - 0.03, 1.24, TOP, 1.22, PINK, rgb(255, 246, 250))
    m:prism(20, 0, 0, TOP, 1.0, TOP + 0.05, 1.04, STEEL2, STEEL3)
    return m
  end
  function MAKE.dglocke()
    local m = M3.newMesh()
    m:prism(20, 0, 0, 0, 1.0, 0.10, 1.0, STEEL2)
    local w, h = {}, {}
    for k = 0, 5 do w[k], h[k] = 0.97 * cos(k * pi / 12), 0.10 + 1.12 * sin(k * pi / 12) end
    for k = 1, 5 do m:prism(20, 0, 0, h[k - 1], w[k - 1], h[k], w[k], function(i) return (i == 14 or i == 15) and WHITE or i % 2 == 0 and STEEL or STEEL3 end) end
    m:prism(20, 0, 0, h[5], w[5], 1.25, 0, STEEL3); m:ball(0, 1.32, 0, 0.11, 9, 6, rgb(255, 201, 58))
    return m
  end
  --- Saal: Dielen, Vorhang, Wimpelkette
  function MAKE.dsaal()
    local m, flat = M3.newMesh(), T.flat
    for i = -9, 8 do flat(m, i * 0.9, -6, i * 0.9 + 0.9, 5, 0, i % 2 == 0 and FLOOR or FLOOR2) end
    for i = -12, 11 do
      local x, z0, z1 = i * 0.7, i % 2 == 0 and 5 or 4.75, i % 2 == 0 and 4.75 or 5
      local a = m:vert(x, 0, z0); m:vert(x + 0.7, 0, z1); m:vert(x + 0.7, 7, z1); m:vert(x, 7, z0)
      m:face(x + 0.35, 3, 9, i % 2 == 0 and WALL or WALL2, a, a + 1, a + 2, a + 3)
    end
    for i = -7, 6 do
      local x, y = i * 0.9, 3.25 - 0.022 * i * i
      local a = m:vert(x, y, 4.5); m:vert(x + 0.8, y, 4.5); m:vert(x + 0.4, y - 0.62, 4.5)
      m:face(x, y, 9, KIT.SLOT[(i + 7) % 6 + 1].fill, a, a + 1, a + 2)
    end
    return m
  end
  for name, f in pairs(MAKE) do T.MAKE[name] = f end

  -- ===== Dieselben Dinge gemalt, Mitte (0, 0), rund 100 breit =====

  local FLAT = {}
  function FLAT.gurke(p) p.line(-34, 8, 34, -8, 30, rgb(46, 134, 54)); p.line(-30, 2, 28, -12, 6, rgb(104, 190, 84)); for i = -1, 1 do p.dot(i * 20, 26, 11, rgb(160, 214, 110)); p.dot(i * 20, 26, 8, rgb(232, 248, 200)) end end
  function FLAT.zitrone(p) p.dot(-44, 0, 10, rgb(246, 200, 28)); p.dot(40, 0, 10, rgb(246, 200, 28)); p.round(-42, -30, 80, 60, 30, rgb(255, 222, 46)); p.round(-26, -20, 26, 10, 5, rgb(255, 244, 160)); p.round(-12, -44, 28, 13, 6, rgb(74, 168, 66)) end
  function FLAT.spray(p)
    p.round(-18, -12, 42, 52, 10, rgb(88, 178, 246)); p.round(-6, -26, 18, 18, 3, WHITE); p.round(-26, -42, 46, 17, 4, RED); p.round(-34, -37, 9, 8, 2, WHITE); p.round(-16, -28, 6, 16, 3, RED)
    p.dot(3, 16, 13, WHITE); p.dot(3, 18, 7, rgb(54, 138, 220)); for i = -1, 1 do p.dot(-46, -33 + i * 12, 4, rgb(54, 138, 220)) end
  end
  function FLAT.sauger(p)
    p.line(20, -14, 2, -40, 9, STEEL2); p.line(2, -40, -30, -32, 9, STEEL2); p.line(-30, -32, -38, 26, 9, STEEL2); p.round(-54, 24, 34, 12, 4, rgb(178, 34, 50))
    p.round(-12, -14, 58, 44, 20, rgb(232, 60, 72)); p.dot(2, 30, 9, INK); p.dot(34, 30, 9, INK); for s = 0, 1 do p.dot(8 + s * 18, 2, 7, WHITE); p.dot(8 + s * 18, 3, 4, INK) end
  end
  function FLAT.wanne(p)
    p.dot(-28, 32, 7, rgb(240, 190, 60)); p.dot(28, 32, 7, rgb(240, 190, 60)); p.round(-44, -6, 88, 38, 18, rgb(236, 240, 250)); p.round(-50, -10, 100, 10, 5, WHITE)
    for i = 0, 4 do p.dot(-36 + i * 13, -14 - i % 2 * 5, 10, i % 2 == 0 and WHITE or rgb(206, 232, 250)) end
    p.dot(34, -16, 8, rgb(255, 214, 40)); p.dot(36, -26, 5, rgb(255, 214, 40)); p.round(40, -27, 7, 4, 2, rgb(250, 130, 30))
  end
  function FLAT.hund(p)
    local a, b = rgb(198, 142, 82), rgb(120, 76, 42)
    p.dot(0, 0, 34, a); p.round(-46, -24, 18, 46, 9, b); p.round(28, -24, 18, 46, 9, b); p.round(-18, 2, 36, 26, 13, rgb(246, 232, 208)); p.round(-5, 20, 12, 18, 6, rgb(246, 110, 130)); p.round(-8, 2, 16, 11, 5, INK)
    for s = -1, 1, 2 do p.dot(s * 13, -10, 7, WHITE); p.dot(s * 13, -9, 4, INK) end
  end
  function FLAT.fisch(p)
    local a = rgb(60, 128, 206)
    p.line(26, 0, 46, -20, 12, a); p.line(26, 0, 46, 20, 12, a); p.round(-46, -24, 80, 48, 24, rgb(92, 170, 232)); p.round(-34, 6, 54, 16, 8, rgb(224, 240, 250)); p.round(-12, -34, 24, 14, 6, a); p.dot(-26, -6, 7, WHITE); p.dot(-27, -6, 4, INK)
  end
  function FLAT.napf(p)
    for i = 0, 8 do p.dot(-28 + i * 7, -6 - min(i, 8 - i) * 3, 9, i % 2 == 0 and rgb(176, 108, 58) or rgb(206, 140, 78)) end
    p.round(-42, -4, 84, 14, 5, PINK); p.round(-50, 4, 100, 30, 10, PINK); p.dot(0, 21, 7, WHITE); for i = -1, 1 do p.dot(i * 8, 11, 3.2, WHITE) end
  end
  function FLAT.stange(p)
    for i = -1, 1 do p.line(-26 + i * 14, 32, 14 + i * 14, -34, 14, i == 0 and rgb(206, 96, 54) or rgb(168, 66, 38)) end
    p.line(-26, -8, 28, 8, 8, PINK); p.dot(-8, -6, 9, PINK); p.dot(10, 6, 9, PINK); p.dot(1, 0, 5, WHITE)
  end
  --- Stift mit eigener Mitte und Groesse
  local function shifted(pen, x, y, k)
    return { dot = function(a, b, r, c) pen.dot(x + a * k, y + b * k, r * k, c) end, round = function(a, b, w, h, r, c) pen.round(x + a * k, y + b * k, w * k, h * k, r * k, c) end,
             line = function(a, b, c, d, t, col) pen.line(x + a * k, y + b * k, x + c * k, y + d * k, t * k, col) end }
  end

  -- ===== Bild =====

  --- Platz m von n: links und rechts neben dem Tisch, damit niemand hinter der Glocke verschwindet. x, z, Drehung zum Tisch
  local function seat(m, n)
    local left = (n + 1) // 2
    local side, r = m <= left and -1 or 1, m <= left and left - m or m - left - 1
    local x, z = side * (1.75 + r * 0.98), 0.35 - (r % 2) * 0.75
    return x, z, side * -pi / 2 + side * 0.45
  end

  local function table3D(st, b, now, list, lift, thing)
    T.aimCamera(b, 0, 1.12, 0, 0.30, 6.0)
    T.put("dsaal", nil, 0, 0, 0); T.put("dtisch", nil, 0, 0, 0)
    if lift < 1 then T.put("dglocke", nil, lift * 0.9, TOP + 0.05 + lift * 3.2, lift * 0.4, 0, 1, 0, -lift * 0.5) end
    local w = st.dw and swing(st.dm, 0.1, 0.5) or 0
    local wx, wz
    local late = {}
    for m, i in ipairs(list) do
      local p, x, z, yaw = st.p[i], seat(m, #list)
      local pose, t, y = "crouch", 0, 0
      if st.dw == i then
        pose, t, y, yaw = "dance", st.dm, 0, pi
        wx, wz = x, z
      elseif st.dw or p.out then pose, yaw = "sulk", pi
      elseif st.dk > 0 and not DUEL.ok(st.dk) and st.dm > 0.42 and st.dm < 0.80 then                       -- Igitt: alle zucken zurueck
        local u = sin((st.dm - 0.42) / 0.38 * pi)
        pose, y, x, z = "shake", u * 0.35, x * (1 + u * 0.10), z + u * 0.25
      end
      if not T.cat(st, i, pose, t, now, x, y, z, yaw, 0.80, false) then late[#late + 1] = { p.drv, x, z } end
    end
    if thing then
      local e = st.dk > 0 and swing(st.dm, 0, 0.14) or 1
      if wx then T.put(thing, nil, wx * w, TOP + 0.05 + w * 1.25 + sin(w * pi) * 0.5, wz * w - 0.1 * w, sin(now * 2) * 0.3, 1 - w * 0.35)
      else T.put(thing, nil, 0, TOP + 0.05, 0, sin(now * 1.6) * 0.22, 1.22 * (0.8 + 0.2 * e)) end
    end
    T.scene(b, false)
    for _, l in ipairs(late) do
      local sx, sy, s = T.project(l[2], 0.7, l[3])
      if sx then local pen = T.penFor(b); pen.head(l[1], sx - b.x, sy - b.y, s * 1.2) end
    end
    return function(m) local x, z = seat(m, #list); return T.project(x * 1.04, 0, z - 0.45) end
  end

  local function tableFlat(st, b, now, list, lift, thing)
    local pen = T.penFor(b)
    for i = 0, 15 do pen.round(i * b.w / 16, 0, b.w / 16 + 1, b.h * 0.62, 0, i % 2 == 0 and WALL or WALL2) end
    pen.round(0, b.h * 0.62, b.w, b.h * 0.38, 0, FLOOR)
    local cx, cy = b.w / 2, b.h * 0.52
    local function at(m)
      local left = (#list + 1) // 2
      local side, r = m <= left and -1 or 1, m <= left and left - m or m - left - 1
      return cx + side * (b.w * 0.265 + r * b.w * 0.09), b.h * (0.62 + (r % 2) * 0.14)
    end
    pen.round(cx - 92, cy + 34, 184, 46, 20, rgb(255, 196, 222)); pen.round(cx - 96, cy + 30, 192, 22, 11, WHITE); pen.round(cx - 72, cy + 33, 144, 12, 6, STEEL2)
    if thing then FLAT[thing](shifted(pen, cx, cy + 2, 0.95)) end
    if lift < 1 then
      local y = cy - lift * 130
      pen.dot(cx, y - 43, 6, rgb(255, 201, 58)); pen.round(cx - 64, y - 36, 128, 74, 36, STEEL); pen.round(cx - 64, y + 10, 128, 28, 4, STEEL); pen.round(cx - 40, y - 22, 14, 36, 7, WHITE); pen.round(cx - 68, y + 32, 136, 9, 4, STEEL2)
    end
    for m, i in ipairs(list) do
      local x, y = at(m)
      local out, won = st.p[i].out or st.dw and st.dw ~= i, st.dw == i
      pen.head(st.p[i].drv, x, y - (won and abs(sin(now * 8)) * 12 or 0), won and 56 or out and 32 or 46)
    end
    return function(m) local x, y = at(m); return b.x + x, b.y + y + 28 end
  end

  --- Ganzes Bild. Zeichnet nur aus st, Gastgeber und Mitspieler sehen dasselbe.
  function DUEL.draw(st, pen, now)
    local b = { x = pen.box.x, y = pen.box.y, w = pen.box.w, h = pen.box.h }
    if not st.dn then return end
    DUEL.seen(st, now)
    T.beginFrame()
    if T.solid and not st.opened then st.opened = true; G.K3D.tidy(0.5) end
    local list = {}
    for i, p in ipairs(st.p) do if p.duel then list[#list + 1] = i end end
    local k = st.dk or 0
    if k > 0 then st.dlast = k end
    local thing = (k > 0 or st.dw) and st.dlast and DUEL.THINGS[st.dlast]
    if st.dw and k <= 0 then thing = DUEL.THINGS[8] end       -- als Letzter uebrig: Der Futternapf gehoert trotzdem dem Sieger
    local lift = k > 0 and (st.dw and 1 or swing(st.dm, 0, 0.14)) or st.dw and swing(st.dm, 0, 0.14) or 1 - swing(st.dm, 0, 0.14)
    if k == -1 or not st.dlast and not st.dw then lift = 0 end
    if k == 0 and not st.dw and lift > 0.35 and st.dlast then thing = DUEL.THINGS[st.dlast] end    -- die Glocke senkt sich ueber das Ding
    T.penFor(b).round(0, 0, b.w, b.h, 0, WALL)
    local foot = (T.solid and table3D or tableFlat)(st, b, now, list, lift, thing and thing.id)
    local mid = b.x + b.w / 2
    for m, i in ipairs(list) do
      local sx, sy = foot(m)
      if sx then
        local p = st.p[i]
        local txt = KIT.fit(T.nameOf(st, i), 7, 70)
        local note = p.ms and string.format("%.2f s", p.ms / 1000):gsub("%.", ",") or p.out and "raus" or nil
        local w = max(KIT.textWidth(txt, 7), note and KIT.textWidth(note, 7) or 0) + 12
        sx = G.clamp(sx, b.x + w / 2 + 2, b.x + b.w - w / 2 - 2); sy = min(sy, b.y + b.h - 27)
        if G.PARTY.TOUCH.shown() and sx + w / 2 > 538 and sy + 23 > 256 then sy = 232 end      -- ueber dem Knopf "Schnapp!"
        KIT.panel(sx - w / 2, sy, w, note and 23 or 13, 5, p.out and not note and INK or T.slotOf(i).fill)
        KIT.text(sx, sy + 2.5, txt, 7, KIT.WHITE, 0.5)
        if note then KIT.text(sx, sy + 12, note, 7, KIT.WHITE, 0.5) end
      end
    end
    if st.dw then KIT.title(mid, b.y + 10, T.nameOf(st, st.dw) .. (T.nameOf(st, st.dw) == "Du" and " hast" or " hat") .. " das Stechen!", 22, KIT.YELLOW, KIT.INK, 0.5)
    else
      KIT.title(mid, b.y + 8, "Stechen!", 26, KIT.YELLOW, KIT.INK, 0.5)
      KIT.title(mid, b.y + 40, "Drück erst, wenn Futter oder ein Leckerli kommt!", 9.5, KIT.WHITE, KIT.INK, 0.5)
      if k > 0 and thing then                           -- Name, bei allen Dingen gleich
        local w = KIT.titleWidth(thing.name, 15) + 28
        KIT.panel(mid - w / 2, b.y + b.h - 40, w, 28, 12, KIT.INK, 225)
        KIT.title(mid, b.y + b.h - 33, thing.name, 15, KIT.WHITE, nil, 0.5)
      end
    end
  end
end
