-- Lola-Kart 3D · Pfotenparty: Was am Katzenstrand neben der Bahn los ist (Regeln: game_strand.lua, Bahn: strand_view.lua)
--
-- Die dicke Schiedsrichterkatze rollt auf ihrem Hochstuhl neben der Bahn mit: Sie schaut der Figur nach, pfeift bei jeder Mine und zeigt
-- die rote Karte, nascht zwischendurch und schwenkt am Ende die Zielfahne. Ist neben der Bahn kein Platz (viele Spieler am
-- Fernseher), sitzt sie hinter dem Ziel. Alles rechnet sich aus dem Spielstand und der Zeit, niemand muss etwas uebertragen.
return function(G)
  local STRAND, K, M3 = G.PARTY.STRAND, G.K3KIT, G.M3
  local T = STRAND.tools
  if not T.solid then return end
  local MAKE, put, swing = T.MAKE, T.put, T.swing
  local W, H, POSE = STRAND.W, STRAND.H, STRAND.POSE
  local sin, cos, pi, abs, min, max = math.sin, math.cos, math.pi, math.abs, math.min, math.max
  local rgb = gfx.rgb
  local WHITE, INK, RED, GOLD = rgb(255, 255, 255), rgb(27, 31, 68), rgb(226, 52, 58), rgb(255, 201, 58)
  local FUR, FUR2, CREAM, NOSE = rgb(150, 156, 170), rgb(108, 114, 130), rgb(248, 240, 226), rgb(255, 143, 156)
  local WOOD, WOOD2, STEEL = rgb(196, 142, 86), rgb(160, 110, 62), rgb(170, 180, 196)
  local DRY, DAMP, DAMP2 = rgb(252, 228, 176), rgb(232, 198, 134), rgb(220, 184, 120)
  local UP = { 0, 1, 0.001 }

  -- ===== Schiedsrichterkatze, Vorderseite nach -z =====

  function MAKE.refstuhl()
    local m = M3.newMesh()
    for sx = -1, 1, 2 do
      for sz = -1, 1, 2 do
        m:box(sx * 0.46 - 0.05, 0.12, sz * 0.40 - 0.05, sx * 0.46 + 0.05, 0.86, sz * 0.40 + 0.05, WOOD2)
        m:ball(sx * 0.50, 0.14, sz * 0.42, 0.14, 8, 5, INK)
      end
      m:box(sx * 0.62 - 0.07, 1.10, -0.42, sx * 0.62 + 0.07, 1.18, 0.50, WOOD2, WOOD)
    end
    for i = 0, 1 do m:box(-0.46, 0.30 + i * 0.28, -0.47, 0.46, 0.37 + i * 0.28, -0.41, WOOD) end
    m:box(-0.64, 0.84, -0.50, 0.64, 0.94, 0.56, WOOD2, WOOD)
    m:box(-0.64, 0.94, 0.48, 0.64, 1.95, 0.58, RED, WOOD)
    return m
  end
  function MAKE.refbauch()
    local m = M3.newMesh()
    m:ball(0, 0.66, 0, 0.74, 18, 10, function(k, i) return k >= 9 and FUR or i % 3 == 0 and INK or WHITE end, 0.90, 0.92)      -- Streifenhemd spannt
    m:ball(0, 0.50, -0.46, 0.30, 10, 6, CREAM, 0.66, 0.9)                                                                     -- und hier schaut der Bauch heraus
    for s = -1, 1, 2 do
      m:ball(s * 0.40, 0.20, -0.66, 0.21, 9, 6, FUR, 0.95, 1.2); K.paw(m, s * 0.40, 0.24, -0.93, { 0, 0.5, -1 }, 0.14, NOSE)
    end
    m:box(-0.07, 0.30, -0.745, 0.07, 0.32, -0.72, NOSE)
    return m
  end
  function MAKE.refschwanz()
    local m = M3.newMesh()
    K.tube(m, { { 0, 0, 0, 0.11 }, { 0.30, -0.10, 0.10, 0.12 }, { 0.62, 0.02, 0.10, 0.12 }, { 0.78, 0.30, 0.06, 0.11 }, { 0.74, 0.50, 0.04, 0.05 } }, 8, function(k) return k % 2 == 0 and FUR2 or FUR end, FUR, FUR2)
    return m
  end
  local function kopf(blow, shut)
    local m = M3.newMesh()
    m:ball(0, 0.36, 0, 0.50, 16, 9, function(k, i) return k <= 3 and (i == 7 or i == 9 or i == 8 and k == 1) and FUR2 or FUR end, 0.84, 0.90)
    for s = -1, 1, 2 do
      m:prism(4, s * 0.30, 0.02, 0.62, 0.19, 0.96, 0, FUR2); m:prism(4, s * 0.30, -0.05, 0.64, 0.12, 0.88, 0, NOSE)
      m:ball(s * (blow and 0.23 or 0.17), 0.22, -0.36, blow and 0.24 or 0.19, 10, 6, CREAM, 0.80)                                 -- Backen
      if shut then m:box(s * 0.18 - 0.09, 0.44, -0.47, s * 0.18 + 0.09, 0.47, -0.42, INK)
      else m:ball(s * 0.18, 0.45, -0.39, 0.105, 9, 6, rgb(255, 222, 84)); m:ball(s * 0.17, 0.45, -0.475, 0.045, 6, 4, INK, 1.5) end
      local a = m:vert(s * 0.05, 0.54, -0.49); m:vert(s * 0.30, 0.62, -0.42); m:vert(s * 0.30, 0.56, -0.44); m:vert(s * 0.05, 0.48, -0.50)      -- strenge Brauen
      m:face(s * 0.17, 0.54, 0, INK, a, a + 1, a + 2, a + 3)
      for q = -1, 1 do K.tube(m, { { s * 0.28, 0.20 + q * 0.03, -0.48, 0.010 }, { s * 0.62, 0.22 + q * 0.10, -0.42, 0.006 } }, 3, WHITE, WHITE, WHITE) end
    end
    m:ball(0, 0.32, -0.54, 0.055, 7, 4, NOSE, 0.8)
    if blow then m:ball(0, 0.18, -0.64, 0.09, 8, 5, GOLD); m:box(-0.035, 0.18, -0.64, 0.035, 0.25, -0.50, GOLD) end
    m:ball(0, 0.10, -0.06, 0.38, 14, 5, RED, 0.24); m:ball(0, 0.02, -0.42, 0.075, 7, 5, GOLD)                                        -- Halsband
    return m
  end
  function MAKE.refkopf() return kopf(false, false) end
  function MAKE.refpfeif() return kopf(true, false) end
  function MAKE.refdoese() return kopf(false, true) end
  function MAKE.refarm()                                -- haengt vom Schultergelenk nach unten
    local m = M3.newMesh()
    K.tube(m, { { 0, 0.02, 0, 0.17 }, { 0, -0.14, 0, 0.18 }, { 0, -0.28, 0, 0.17 } }, 9, function(k) return k % 2 == 0 and INK or WHITE end, WHITE, INK)
    K.tube(m, { { 0, -0.26, 0, 0.14 }, { 0, -0.52, 0, 0.13 } }, 8, FUR, FUR, FUR)
    m:ball(0, -0.60, 0, 0.17, 9, 6, CREAM)
    return m
  end
  function MAKE.refkarte()
    local m = M3.newMesh()
    m:box(-0.24, 0, -0.03, 0.24, 0.66, 0.03, RED, RED)
    for s = -1, 1, 2 do K.paw(m, 0, 0.33, s * 0.035, { 0, 0, s }, 0.17, WHITE) end
    return m
  end
  function MAKE.reffahne()
    local m = M3.newMesh()
    m:box(-0.03, -0.15, -0.03, 0.03, 1.15, 0.03, WOOD)
    for x = 0, 4 do for y = 0, 3 do m:box(0.03 + x * 0.19, 0.42 + y * 0.18, -0.015, 0.22 + x * 0.19, 0.60 + y * 0.18, 0.015, (x + y) % 2 == 0 and INK or WHITE) end end
    return m
  end
  function MAKE.reffisch()
    local m, a = M3.newMesh(), rgb(92, 170, 232)
    m:ball(0, 0.20, 0, 0.17, 9, 6, a, 1.5, 0.6); m:prism(4, 0, 0, 0.42, 0.03, 0.62, 0.17, rgb(60, 128, 206), a)
    for s = -1, 1, 2 do m:ball(0.05, 0.08, s * 0.10, 0.03, 5, 4, INK) end
    return m
  end

  local function at(name, f, x, y, z, k)
    local a, b, c = K.angles(f)
    put(name, nil, x + f[10] * k, y + f[11] * k, z + f[12] * k, a, k, b, c, 0.45)
  end

  --- Stellt sie an den Platz x, z. Liefert den Punkt ueber ihrem Kopf und was gerade ist ("pfiff", "schlaf" oder nil).
  local function referee(st, i, p, now, x, z, yaw, size)
    local name, t = POSE[p.pose], p.pt
    local over = st.mode == "end"
    local hit = not over and (name == "yuck" or name == "run")
    local u = (now + i * 3.7) % 19                      -- Langeweile: erst naschen, spaeter kurz einnicken
    local eat, nap = not over and not hit and u > 7 and u < 10, not over and not hit and st.warm <= 0 and u > 14.5 and u < 17.5
    local breath = sin(now * (nap and 1.6 or 2.4)) * 0.02
    local shock = hit and name == "yuck" and t < 0.4 and sin(t / 0.4 * pi) or 0
    K.frames()
    local ground = K.frame(0, 0, 0, yaw, 0, 0)
    at("refstuhl", ground, x, 0, z, size)
    local body = K.on(ground, 0, 0.92 + shock * 0.35 + (over and abs(sin(now * 7)) * 0.07 or 0), 0.02, 0, 0.20 + breath, over and sin(now * 7) * 0.05 or 0)
    at("refbauch", body, x, 0, z, size)
    at("refschwanz", K.on(body, 0.30, 0.34, 0.52, sin(now * 2.2) * 0.25, 0, 0), x, 0, z, size)
    local look
    do                                                  -- Blick zur Figur, im Mass des Stuhls
      local a = math.atan(-(p.x - 4 - x), -(p.y - z)) - yaw
      look = G.clamp((a + pi) % (2 * pi) - pi, -0.9, 0.9)
    end
    if nap or eat or over then look = 0 end
    local blow = hit and (name == "run" or t > 0.3)
    at(nap and "refdoese" or blow and "refpfeif" or "refkopf", K.on(body, 0, 1.14, -0.10, look, (nap and -0.25 or 0.30) + sin(now * 1.3) * 0.04, nap and 0.16 or sin(now * 0.8) * 0.05), x, 0, z, size)
    for s = -1, 1, 2 do
      local pitch, roll, thing = 0.9, 0.30, nil         -- Pfoten auf dem Bauch
      if over then
        if s == 1 then pitch, roll, thing = 0.5, 2.5 + sin(now * 7) * 0.35, "reffahne" else pitch, roll = 0.2, 2.3 - sin(now * 7) * 0.3 end
      elseif hit then
        if s == 1 then pitch, roll, thing = 0.45, 0.4 + 2.3 * swing(t, 0, name == "yuck" and 0.35 or 0.01) + sin(now * 22) * 0.06, "refkarte" else pitch, roll = 1.9, -0.45 end
      elseif eat and s == 1 then pitch, roll, thing = 1.75 + sin(now * 9) * 0.10, -0.45, "reffisch" end
      local arm = K.on(body, s * 0.62, 1.00, -0.06, 0, pitch, s * roll)
      at("refarm", arm, x, 0, z, size)
      if thing then at(thing, K.on(arm, 0, -0.62, 0, 0, thing == "reffisch" and -0.6 or pi, 0), x, 0, z, size) end
    end
    return blow and "pfiff" or nap and "schlaf" or nil
  end

  -- ===== Kulisse neben der Bahn: steht fest, ein Modell fuer alle =====

  local function blotch(m, x, z, rx, rz, col, seed)
    local pts = {}
    for i = 1, 10 do local a, r = i * pi / 5, 0.82 + 0.18 * sin(i * 2.3 + seed); pts[i] = { sin(a) * rx * r, cos(a) * rz * r } end
    K.poly(m, x, -0.012, z, UP, pts, col)
  end
  local function palm(m, x, z, lean, h)
    local bark, bark2, lf, lf2 = rgb(169, 116, 66), rgb(143, 95, 52), rgb(63, 191, 104), rgb(40, 156, 84)
    local p = {}
    for i = 0, 6 do local u = i / 6; p[i + 1] = { x + lean * u * u, h * u, z + 0.25 * u, 0.22 - 0.09 * u } end
    K.tube(m, p, 8, function(k) return k % 2 == 0 and bark or bark2 end, bark, bark)
    local tx, ty, tz = x + lean, h, z + 0.25
    for i = 1, 9 do
      local a, c = i * 2 * pi / 9 + x, i % 2 == 0 and lf or lf2
      local dx, dz = sin(a), cos(a)
      local function rib(r, y, w) local v = m:vert(tx + dx * r - dz * w, ty + y, tz + dz * r + dx * w); m:vert(tx + dx * r + dz * w, ty + y, tz + dz * r - dx * w) return v end
      local r0, r1, r2, r3 = rib(0.05, 0.05, 0.05), rib(0.75, 0.22, 0.26), rib(1.40, 0, 0.22), rib(1.90, -0.45, 0.03)
      for _, q in ipairs({ { r0, r1 }, { r1, r2 }, { r2, r3 } }) do m:face(tx + dx, ty - 4, tz + dz, c, q[1], q[1] + 1, q[2] + 1, q[2]) end
    end
    for i = 0, 2 do m:ball(tx + sin(i * 2.1) * 0.20, ty - 0.10, tz + cos(i * 2.1) * 0.20, 0.13, 7, 5, rgb(122, 76, 42)) end
  end
  --- Badegast auf dem Handtuch, Bauch nach oben, Kopf nach +z
  local function sunner(m, x, z, a, b, towel)
    for i = 0, 7 do T.flat(m, x - 0.75, z - 1.3 + i * 0.36, x + 0.75, z - 0.94 + i * 0.36, 0.01, i % 2 == 0 and towel or WHITE) end
    m:ball(x, 0.20, z, 0.46, 12, 7, function(k) return k <= 3 and CREAM or a end, 0.75, 1.3)
    m:ball(x, 0.30, z + 0.86, 0.36, 12, 7, a, 0.85)
    for s = -1, 1, 2 do
      m:prism(4, x + s * 0.24, z + 1.10, 0.28, 0.13, 0.58, 0, b)
      m:ball(x + s * 0.48, 0.12, z + 0.72, 0.14, 7, 5, a, 0.8, 1.8); m:ball(x + s * 0.22, 0.16, z - 0.72, 0.16, 8, 5, a, 0.9, 1.5)
      K.paw(m, x + s * 0.22, 0.30, z - 0.84, { 0, 1, -0.4 }, 0.10, NOSE)
      m:ball(x + s * 0.14, 0.56, z + 0.76, 0.12, 9, 5, INK, 0.5)                                                                    -- Sonnenbrille
    end
    m:box(x - 0.06, 0.55, z + 0.74, x + 0.06, 0.59, z + 0.78, INK); m:ball(x, 0.52, z + 0.58, 0.045, 6, 4, NOSE)
    K.tube(m, { { x + 0.1, 0.10, z - 0.55, 0.09 }, { x + 0.5, 0.08, z - 0.85, 0.09 }, { x + 0.62, 0.08, z - 1.2, 0.05 } }, 7, b, b, b)
  end
  --- spiegel: links und rechts vertauscht, wenn die Schiedsrichterkatze links sitzt
  function MAKE.deko(spiegel)
    local m = M3.newMesh()
    if spiegel then
      local vert, face = m.vert, m.face
      function m:vert(x, y, z) return vert(self, -x, y, z) end
      function m:face(x, ...) return face(self, -x, ...) end
    end
    local c = { rgb(244, 74, 150), rgb(53, 130, 240), GOLD, rgb(60, 190, 110) }
    for i = 0, 22 do                                    -- Dellen und helle Flecken im Sand
      local s = i % 2 == 0 and 1 or -1
      blotch(m, s * (5.3 + (i * 0.618 % 1) * 5), -1.5 + i * 0.85, 0.5 + (i * 0.37 % 1) * 0.7, 0.25 + (i * 0.71 % 1) * 0.3, i % 3 == 0 and DRY or DAMP, i)
    end
    for s = -1, 1, 2 do T.flat(m, 4.85 + s * 0.46 - 0.07, -2.2, 4.85 + s * 0.46 + 0.07, H + 2.5, -0.008, DAMP2) end                       -- Radspur des Hochstuhls
    for i = 0, 13 do K.paw(m, -4.55 - 0.12 * (i % 2 * 2 - 1) - 0.30 * sin(i * 0.5), -0.008, -0.5 + i * 0.62, UP, 0.13, DAMP2) end          -- jemand war schon hier

    palm(m, -7.2, 1.8, -0.9, 2.9); palm(m, 7.9, 6.2, 0.9, 3.2); palm(m, -6.8, 11.6, -0.9, 3.2); palm(m, 7.7, 13.2, 0.8, 2.8)
    sunner(m, -6.1, 7.6, rgb(246, 158, 72), rgb(214, 116, 40), c[2]); sunner(m, 7.5, 9.9, rgb(74, 76, 92), rgb(48, 50, 66), c[1])

    local sand, sand2 = rgb(238, 190, 112), rgb(214, 162, 88)                                                                                -- Sandburg mit Klo-Schaufel als Fahne
    m:box(-6.3, 0, 3.6, -4.9, 0.42, 4.8, sand2, sand)
    for _, q in ipairs({ { -6.3, 3.6 }, { -4.9, 3.6 }, { -6.3, 4.8 }, { -4.9, 4.8 } }) do m:prism(8, q[1], q[2], 0, 0.30, 0.72, 0.24, sand, sand2); m:prism(8, q[1], q[2], 0.72, 0.28, 1.05, 0, sand2) end
    m:prism(10, -5.6, 4.2, 0.4, 0.38, 1.0, 0.32, sand, sand2)
    m:box(-5.63, 0.9, 4.17, -5.57, 1.55, 4.23, c[2]); for i = -2, 2 do m:box(-5.6 + i * 0.10 - 0.03, 1.5, 4.18, -5.6 + i * 0.10 + 0.03, 1.95, 4.22, c[2]) end
    m:box(-5.86, 1.46, 4.17, -5.34, 1.54, 4.23, c[2]); m:box(-5.86, 1.92, 4.17, -5.34, 2.0, 4.23, c[2])

    m:ball(-5.0, 0.42, 1.0, 0.42, 12, 8, function(_, i) return i % 4 < 2 and WHITE or c[(i // 4) % 3 + 1] end)                                -- Wasserball

    m:box(6.3, 0, 1.5, 7.2, 1.25, 2.1, c[1], WHITE); m:box(6.3, 0.95, 1.49, 7.2, 1.05, 2.11, WHITE); K.paw(m, 6.75, 0.56, 1.49, { 0, 0, -1 }, 0.30, WHITE)      -- ein Sack Nachschub
    K.paw(m, 6.75, 1.255, 1.8, UP, 0.20, c[1]); m:ball(6.2, 0, 1.3, 0.5, 10, 5, DRY, 0.4)

    m:ball(-5.6, 0, 10.0, 0.85, 14, 6, DRY, 0.5, 1.35)                                                                                        -- bis zum Hals eingebuddelt, sehr zufrieden
    m:ball(-5.6, 0.36, 11.1, 0.38, 12, 7, WHITE, 0.9)
    for s = -1, 1, 2 do
      m:prism(4, -5.6 + s * 0.24, 11.32, 0.38, 0.14, 0.72, 0, s < 0 and rgb(246, 158, 72) or rgb(74, 76, 92))
      m:box(-5.6 + s * 0.15 - 0.07, 0.62, 10.90, -5.6 + s * 0.15 + 0.07, 0.68, 10.94, INK); m:ball(-5.6 + s * 0.3, 0.46, 9.0, 0.14, 7, 5, WHITE)
    end
    m:ball(-5.6, 0.56, 10.74, 0.05, 6, 4, NOSE)
    for i, q in ipairs({ { -4.5, 9.0 }, { 6.2, 4.3 }, { -8.3, 5.2 }, { 6.0, 12.2 }, { -4.6, 13.4 } }) do                                        -- Seesterne
      for a = 0, 4 do local t = a * 2 * pi / 5 + i; K.tube(m, { { q[1], 0.05, q[2], 0.10 }, { q[1] + sin(t) * 0.30, 0.03, q[2] + cos(t) * 0.30, 0.03 } }, 5, i % 2 == 0 and c[3] or rgb(250, 130, 70), c[3], c[3]) end
    end
    return m
  end
  --- Krabbe mit Waescheklammer, denn hier riecht es
  function MAKE.krabbe()
    local m, a, b = M3.newMesh(), rgb(232, 80, 58), rgb(190, 50, 40)
    m:ball(0, 0.20, 0, 0.24, 10, 6, a, 0.65, 0.75)
    for s = -1, 1, 2 do
      m:box(s * 0.09 - 0.015, 0.30, -0.07, s * 0.09 + 0.015, 0.44, -0.04, a); m:ball(s * 0.09, 0.47, -0.06, 0.07, 7, 5, WHITE); m:ball(s * 0.09, 0.50, -0.115, 0.035, 5, 4, INK)
      m:ball(s * 0.36, 0.26, -0.10, 0.11, 7, 5, b)
      for q = -1, 1 do K.tube(m, { { s * 0.16, 0.16, q * 0.08, 0.025 }, { s * 0.34, 0.14, q * 0.12, 0.025 }, { s * 0.38, 0, q * 0.13, 0.015 } }, 4, b, b, b) end
    end
    m:box(-0.05, 0.12, -0.34, -0.01, 0.36, -0.15, GOLD); m:box(0.01, 0.12, -0.34, 0.05, 0.36, -0.15, GOLD)
    return m
  end

  -- ===== Aufruf je Bahn =====

  --- Vor T.scene: alles aufstellen. Merkt sich in p, was nachher gemalt wird.
  function STRAND.deco(st, i, p, b, now, dt)
    local wide = b.thumb or p.half > 4.6
    local side = b.thumb and -1 or 1                    -- am Fernseher mit Touch ist nur links Platz, ueber dem Laufkreis
    local knobs = not b.mini and G.PARTY.TOUCH.shown()   -- weiter oben, damit die Knoepfe sie nicht verdecken
    if (T.project(4.4, 0, p.camZ) or 1e9) < b.x + b.w or (T.project(-4.4, 0, p.camZ) or -1e9) > b.x then put("deko", b.thumb and 1 or nil, 0, 0, 0) end
    for q = 1, 2 do                                     -- auf jedem Balken spaziert eine Krabbe, auch im schmalen Bild zu sehen
      local s, v = q * 2 - 3, now * 0.35 + i * 1.3 + q * 2
      put("krabbe", nil, s * (W / 2 + 0.18), 0.32 + abs(sin(now * 9 + q)) * 0.03, 7.2 + sin(v) * 5.4, s * (cos(v) * s > 0 and 2.6 or 0.6), 0.85, 0.35, sin(now * 9 + q) * 0.08)
    end
    if st.mode == "end" then                            -- rollt neben die Siegerin und schwenkt die Zielfahne
      p.ref = nil
      if st.win == i then referee(st, i, p, now, p.x - 4 + 2.0 + (1 - swing(st.mt, 0.2, 1.3)) * 4, p.y + 1.3, 0.25, 0.72) end
    elseif wide then
      local want = knobs and p.camZ + 1.0 or G.clamp(p.y + 1.2, 1.2, H + 0.5)
      p.refZ = p.refZ or want
      local v = G.clamp((want - p.refZ) * 1.6, -3.5, 3.5)
      p.refZ = p.refZ + v * dt
      p.refS = b.thumb and 0.80 or min(0.86, 0.70 + max(0, p.half - 4.9) * 0.3)
      p.refX = side * (4.10 + p.refS * 0.82)
      p.ref = referee(st, i, p, now, p.refX, p.refZ, side * 0.55, p.refS)
    else
      p.refX, p.refZ, p.refS = 2.6, nil, 0.62            -- klein neben dem Ziel, rechts vom Namensschild
      p.ref = referee(st, i, p, now, 2.6, H + 1.8, 0.15, 0.62)
    end
  end
  --- Nach T.scene: Pfiff und Schnarchen
  function STRAND.decoPaint(pen, p, b, now)
    if not p.ref or b.w < 130 then return end
    local sx, sy, k = T.project(p.refX - 0.5 * p.refS, 2.6 * p.refS, p.refZ or H + 1.8)
    if not sx then return end
    sx, sy, k = sx - b.x, max(sy - b.y, 26 + k * p.refS), k * p.refS
    if p.ref == "pfiff" then pen.title(sx - k * 0.3, sy - k * 1.15 + sin(now * 40) * 1.2, "Tüüüt!", k * 0.50, WHITE, INK, 0.5)
    else for n = 0, 2 do local u = (now * 0.5 + n / 3) % 1; pen.title(sx + k * 0.5 + u * k * 0.6, sy - u * k * 0.9, "z", k * (0.2 + u * 0.25), WHITE, INK, 0.5) end end
  end
end
