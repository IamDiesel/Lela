-- Baukasten fuer die Katzen am Strassenrand (render/folk.lua): Kopf, Arm, Schwanz und Koerper je Fell, dazu Kleinteile.
--
-- Masse: Laengen in Koerperhoehen, Boden bei y = 0, Blickrichtung +z. Kopf, Arm und Schwanz haben ihr Gelenk im
-- Ursprung, damit sie winken, nicken und wedeln koennen. Teile heissen "teil_fell", zum Beispiel "arm_ginger".
return function(G)
  local sin, cos, pi, abs = math.sin, math.cos, math.pi, math.abs
  local C, F = G.C, G.FOLK
  local rgb = gfx.rgb
  local K = {}
  F.K = K

  K.DARK, K.WHITE, K.PINK, K.NOSE = rgb(34, 30, 42), rgb(255, 255, 255), rgb(255, 176, 190), rgb(232, 96, 120)
  K.TEAL, K.SAND, K.WOOD, K.WOOD2 = rgb(64, 206, 210), rgb(244, 212, 146), rgb(176, 122, 72), rgb(142, 94, 54)
  local DARK, WHITE, PINK = K.DARK, K.WHITE, K.PINK
  K.FUR = {
    ginger = { a = rgb(246, 158, 70), b = rgb(214, 116, 40), belly = rgb(255, 222, 184), eye = rgb(70, 190, 90) },
    grey   = { a = rgb(156, 148, 150), b = rgb(112, 104, 110), belly = rgb(222, 216, 214), eye = rgb(240, 196, 60) },
    white  = { a = rgb(252, 248, 240), b = rgb(226, 216, 204), belly = rgb(255, 255, 255), eye = rgb(80, 170, 230) },
    black  = { a = rgb(66, 62, 78), b = rgb(44, 40, 54), belly = rgb(120, 114, 132), eye = rgb(240, 196, 60) },
    snow   = { a = rgb(240, 246, 255), b = rgb(214, 226, 246), belly = rgb(250, 252, 255), eye = rgb(60, 70, 100) },
  }

  -- ===== Kleinteile =====

  --- Runde Scheibe, schaut nach +z (zz = -1: nach -z); sx staucht sie in der Breite
  function K.disc(m, x, y, z, r, n, col, sx, zz)
    local c, e = m:vert(x, y, z), {}
    for i = 1, n do local t = i * 2 * pi / n; e[i] = m:vert(x + cos(t) * r * (sx or 1), y + sin(t) * r, z) end
    for i = 1, n, 2 do m:face(x, y, z - (zz or 1), col, c, e[i], e[i % n + 1], e[(i + 1) % n + 1]) end
    return m
  end

  --- Scheibe am Boden, von oben sichtbar: Schatten, Schnee, Pfuetzen
  function K.flat(m, x, y, z, rx, rz, n, col)
    local c, e = m:vert(x, y, z), {}
    for i = 1, n do local t = i * 2 * pi / n; e[i] = m:vert(x + cos(t) * rx, y, z + sin(t) * rz) end
    for i = 1, n, 2 do m:face(x, y - 1, z, col, c, e[i], e[i % n + 1], e[(i + 1) % n + 1]) end
    return m
  end

  --- Flaeche aus 3 oder 4 Punkten {x,y,z}, von beiden Seiten sichtbar
  function K.sheet(m, col, col2, a, b, c, d)
    local cx, cy, cz = (a[1] + b[1] + c[1]) / 3, (a[2] + b[2] + c[2]) / 3, (a[3] + b[3] + c[3]) / 3
    local ux, uy, uz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
    local vx, vy, vz = c[1] - a[1], c[2] - a[2], c[3] - a[3]
    local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
    local i, j, k = m:vert(a[1], a[2], a[3]), m:vert(b[1], b[2], b[3]), m:vert(c[1], c[2], c[3])
    local l = d and m:vert(d[1], d[2], d[3]) or nil
    m:face(cx - nx, cy - ny, cz - nz, col, i, j, k, l)
    m:face(cx + nx, cy + ny, cz + nz, col2 or col, i, j, k, l)
    return m
  end

  --- Kuppel oder Schirm aus Ringen { radius, hoehe }, Streifen in zwei Farben, von beiden Seiten sichtbar
  function K.canopy(m, x, z, n, rings, ca, cb)
    for i = 0, n - 1 do
      local u, v = i * 2 * pi / n, (i + 1) * 2 * pi / n
      local col = (i % 2 == 0) and ca or cb
      for k = 1, #rings - 1 do
        local p, q = rings[k], rings[k + 1]
        local function at(t, r) return { x + cos(t) * r[1], r[2], z + sin(t) * r[1] } end
        if p[1] == 0 then K.sheet(m, col, col, at(u, p), at(v, q), at(u, q)) else K.sheet(m, col, col, at(u, p), at(v, p), at(v, q), at(u, q)) end
      end
    end
    return m
  end

  --- Eichstrich fuer Muster: Farbe a mit Streifen b
  function K.stripes(a, b) return function(i) return (i % 2 == 0) and a or b end end

  -- ===== Katzenteile =====

  --- Kopf, Gelenk am Hals. look: "open", "happy" (Augen zu Boegen), "shades" (Sonnenbrille), "grim" (boese)
  function K.head(new, f, look, hat, hatCol)
    local r = 0.185
    local m = new():ball(0, r * 0.86, 0, r, 10, 7, function(k, i) return (k <= 3 and i % 3 == 0) and f.b or f.a end, 0.88, 0.92)
    for _, s in ipairs({ -1, 1 }) do
      local bx, by = s * 0.115, r * 1.42
      m:prism(4, bx, -0.01, by, 0.072, by + 0.145, 0, f.b)
      m:face(bx, by, -1, PINK, m:vert(bx - 0.034, by + 0.01, 0.050), m:vert(bx + 0.034, by + 0.01, 0.050), m:vert(bx, by + 0.105, 0.016))
      m:ball(s * 0.045, 0.092, 0.150, 0.058, 6, 3, f.belly, 0.82, 0.8)
      for k = 0, 1 do m:limb(s * 0.075, 0.105 - k * 0.028, 0.17, 0.005, s * 0.235, 0.122 - k * 0.062, 0.14, 0.003, (f == K.FUR.white or f == K.FUR.snow) and f.b or WHITE, 3) end
      if look == "open" or look == "grim" then
        K.disc(m, s * 0.074, 0.200, 0.1665, 0.043, 8, WHITE, 0.92); K.disc(m, s * 0.071, 0.200, 0.1700, 0.033, 8, f.eye, 0.9)
        K.disc(m, s * 0.069, 0.200, 0.1735, 0.022, 6, DARK, 0.8); K.disc(m, s * 0.069 + 0.010, 0.214, 0.1760, 0.009, 4, WHITE)
        if look == "grim" then m:limb(s * 0.125, 0.262, 0.166, 0.013, s * 0.030, 0.228, 0.182, 0.013, DARK, 4) end
      elseif look == "happy" then
        for k = -1, 1, 2 do m:limb(s * 0.074, 0.214, 0.170, 0.009, s * 0.074 + k * 0.036, 0.186, 0.163, 0.007, DARK, 3) end
      end
    end
    if look == "shades" then
      m:box(-0.135, 0.158, 0.150, -0.012, 0.236, 0.186, DARK, rgb(80, 76, 104)):box(0.012, 0.158, 0.150, 0.135, 0.236, 0.186, DARK, rgb(80, 76, 104))
      m:box(-0.165, 0.205, 0.04, 0.165, 0.226, 0.176, DARK)
      for _, s in ipairs({ -1, 1 }) do m:box(s * 0.074 - 0.040, 0.206, 0.1862, s * 0.074 - 0.006, 0.224, 0.1868, rgb(190, 220, 255)) end
    end
    m:box(-0.020, 0.116, 0.186, 0.020, 0.142, 0.212, K.NOSE):ball(0, 0.062, 0.150, 0.030, 5, 3, f.belly, 0.7)
    if hat then K.hat(m, hat, hatCol) end
    return m
  end

  --- Kopfbedeckung auf einem Kopf: "party", "straw", "cap", "paper" (Eisverkaeufer), "santa", "bobble", "sailor"
  function K.hat(m, kind, col)
    if kind == "straw" then
      local a, b = rgb(244, 206, 116), rgb(222, 176, 84)
      m:prism(12, 0, 0, 0.300, 0.265, 0.322, 0.265, K.stripes(a, b), a, b)
      m:prism(10, 0, 0, 0.322, 0.150, 0.352, 0.148, C.red):prism(10, 0, 0, 0.352, 0.146, 0.430, 0.105, a, a)
    elseif kind == "party" then
      m:prism(8, 0, -0.01, 0.300, 0.112, 0.560, 0.012, K.stripes(col, WHITE)):ball(0, 0.575, -0.01, 0.036, 6, 3, C.gold)
    elseif kind == "santa" or kind == "bobble" then
      local c = col or C.red
      m:prism(10, 0, 0, 0.268, 0.170, 0.325, 0.165, WHITE)
      if kind == "santa" then m:limb(0, 0.32, 0, 0.150, 0.03, 0.44, -0.02, 0.095, c, 8):limb(0.03, 0.44, -0.02, 0.095, 0.15, 0.50, -0.05, 0.03, c, 8):ball(0.19, 0.48, -0.05, 0.045, 6, 4, WHITE)
      else m:ball(0, 0.325, 0, 0.158, 10, 5, c, 0.75):ball(0, 0.455, 0, 0.048, 6, 4, WHITE) end
    elseif kind == "cap" then
      m:ball(0, 0.285, -0.01, 0.150, 10, 4, col, 0.62):box(-0.10, 0.285, 0.10, 0.10, 0.302, 0.26, col)
    elseif kind == "paper" then
      m:prism(10, 0, 0, 0.300, 0.125, 0.400, 0.140, WHITE, rgb(230, 236, 246)):prism(10, 0, 0, 0.300, 0.128, 0.330, 0.132, col or C.pink)
    elseif kind == "sailor" then
      m:prism(10, 0, 0, 0.295, 0.150, 0.345, 0.165, WHITE):ball(0, 0.345, 0, 0.125, 10, 4, WHITE, 0.55)
    end
    return m
  end

  --- Arm, Gelenk an der Schulter, haengt nach unten
  function K.arm(new, f, sleeve)
    local m = new():limb(0, 0.02, 0, 0.046, 0, -0.20, 0.02, 0.040, sleeve or f.a, 6, sleeve or f.a)
    return m:ball(0, -0.225, 0.02, 0.054, 6, 4, f.belly, 0.95)
  end

  --- Schwanz, Gelenk am Po, zeigt nach hinten oben
  function K.tail(new, f)
    local P = { { 0, -0.02, 0.042 }, { 0.06, -0.16, 0.040 }, { 0.20, -0.24, 0.036 }, { 0.34, -0.22, 0.032 }, { 0.44, -0.15, 0.020 } }
    local m = new()
    for i = 1, #P - 1 do
      local p, q = P[i], P[i + 1]
      m:limb(0, p[1], p[2], p[3], 0, q[1], q[2], q[3], (i % 2 == 0) and f.b or f.a, 5, nil, (i == #P - 1) and f.belly or nil)
    end
    return m
  end

  --- Stehender Koerper mit Beinen, Schulterhoehe 0.50. wear: Farbe = Badehose, "lei" = Blumenkette, "apron" = Schuerze
  function K.body(new, f, wear, col)
    local m = new()
    m:ball(0, 0.335, 0, 0.175, 10, 7, function(k, i)
      if type(wear) == "number" and k >= 5 then return (i % 3 == 0) and WHITE or wear end
      return (i >= 9 or i <= 1) and f.belly or ((k % 3 == 0) and f.b or f.a)
    end, 1.28, 0.86)
    for _, s in ipairs({ -1, 1 }) do
      m:limb(s * 0.085, 0.20, 0, 0.066, s * 0.10, 0.05, 0.01, 0.052, f.a, 6):ball(s * 0.105, 0.045, 0.045, 0.062, 6, 3, f.belly, 0.72, 1.35)
    end
    if wear == "lei" then
      local cols = { C.pink, C.gold, K.TEAL, WHITE }
      for i = 0, 9 do
        local t = i * 2 * pi / 10
        m:ball(sin(t) * 0.155, 0.475 - cos(t) * 0.045, cos(t) * 0.135 + 0.012, 0.040, 4, 2, cols[i % 4 + 1])
      end
    elseif wear == "apron" then
      local z = 0.168
      for k = 0, 4 do m:box(-0.115 + k * 0.046, 0.16, z - 0.06, -0.069 + k * 0.046, 0.45, z, (k % 2 == 0) and col or WHITE) end
      m:hoop(0, 0.33, 0, 0.180, 0.014, "y", 8, col)
    elseif wear == "scarf" then
      m:prism(9, 0, 0, 0.465, 0.135, 0.525, 0.125, K.stripes(col, WHITE)):box(0.03, 0.30, 0.13, 0.10, 0.49, 0.165, col)
    end
    return m
  end

  --- Sitzende Katze (Hoehe rund 0.75 ohne Kopf 0.42), Pfoten vorn; Kopfgelenk bei (0, 0.40, 0.03)
  function K.sit(new, f)
    local m = new():ball(0, 0.20, -0.02, 0.20, 10, 6, function(k, i) return (i >= 9 or i <= 1) and f.belly or ((k % 3 == 0) and f.b or f.a) end, 1.12, 0.95)
    for _, s in ipairs({ -1, 1 }) do
      m:ball(s * 0.135, 0.075, 0.05, 0.085, 6, 4, f.a, 0.85, 1.3)
      m:limb(s * 0.055, 0.30, 0.13, 0.044, s * 0.060, 0.04, 0.175, 0.038, f.a, 5):ball(s * 0.060, 0.035, 0.195, 0.045, 5, 3, f.belly, 0.7, 1.2)
    end
    return m
  end

  for name, f in pairs(K.FUR) do
    F.mesh["arm_" .. name] = function(new) return K.arm(new, f) end
    F.mesh["tail_" .. name] = function(new) return K.tail(new, f) end
    F.mesh["sit_" .. name] = function(new) return K.sit(new, f) end
    for _, look in ipairs({ "open", "happy", "shades", "grim" }) do
      F.mesh[look .. "_" .. name] = function(new) return K.head(new, f, look) end
    end
  end
  F.mesh.shadow = function(new) return K.flat(new(), 0, 0.012, 0, 1, 1, 10, rgb(150, 132, 104)) end

  -- ===== Fertige Bewegungen =====

  --- Stehende, winkende Katze. armUp: beide Arme oben; torso, face = Teile
  function K.stander(fur, torso, face, armUp)
    return function(p, now, ph, look, wild)
      local beat = now * (wild and 9 or 5) + ph
      p(torso)
      p(face, 0, 0.53, 0.01, look, 0.05 * sin(beat * 2), 0.10 * sin(beat))
      p("tail_" .. fur, 0, 0.22, -0.10, sin(now * 2.3 + ph) * 0.5)
      local wave = sin(beat * 1.5) * 0.45
      p("arm_" .. fur, 0.15, 0.47, 0, 0, 0, armUp and (2.75 + wave * 0.3) or (2.3 + wave))
      p("arm_" .. fur, -0.15, 0.47, 0, 0, 0, armUp and -(2.75 - wave * 0.3) or -(wild and 2.3 - wave or 0.7))
    end
  end

  --- Sitzende Katze an der Stelle (x, y, z) einer Szene, k = Groesse
  function K.sitter(p, fur, face, x, y, z, k, now, ph, look, turn)
    turn = turn or 0
    p("sit_" .. fur, x, y, z, turn, 0, 0, k)
    p((face or "open") .. "_" .. fur, x + sin(turn) * 0.03 * k, y + 0.39 * k, z + cos(turn) * 0.03 * k, turn + look * 0.8, 0, sin(now * 1.7 + ph) * 0.07, k)
    p("tail_" .. fur, x - sin(turn) * 0.15 * k, y + 0.05 * k, z - cos(turn) * 0.15 * k, turn + sin(now * 2 + ph) * 0.6, 0, 0, k * 0.9)
  end
end
