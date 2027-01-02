-- Lola-Kart 3D · Pfotenparty: Bild zum Katzenstrand (Regeln: game_strand.lua)
--
-- Auf Handy, Linux und Fernseher steht alles als 3D-Modell im Bild, auf dem Tab5 und ohne r3d.scene gibt es dieselbe Bahn
-- gemalt von oben. Am Fernseher sind immer alle Spieler zu sehen, gleich gross: 2 bis 4 nebeneinander, 5 und 6 in zwei Reihen.
-- Auf dem eigenen Geraet ist die eigene Bahn gross, die anderen laufen klein rechts oben mit.
-- Alles hier liest nur den Spielstand, damit Gastgeber und Mitspieler dasselbe sehen. Sandkoerner, Stinkewolken und Konfetti
-- rechnen sich aus der Zeit, niemand muss sie uebertragen.
--
-- Raum einer Bahn: x = Spalte - 4, z = Reihe, Boden y = 0, die Kamera schaut von hinten oben nach +z.
return function(G)
  local PARTY, KIT = G.PARTY, G.KIT
  local STRAND = PARTY.STRAND
  local W, H, N, POSE, YUCK = STRAND.W, STRAND.H, STRAND.N, STRAND.POSE, STRAND.YUCK
  local sin, cos, pi, abs, min, max, floor, sqrt = math.sin, math.cos, math.pi, math.abs, math.min, math.max, math.floor, math.sqrt
  local rgb = gfx.rgb
  local BAND = 24                                       -- Leiste oben
  local TILT, VIEW, ROWS = 1.08, 0.36, 8.6              -- Neigung der Kamera, halber Bildwinkel (Tangens), mindestens sichtbare Reihen
  -- Licht schraeg von links hinten statt der Sonne der letzten Strecke: Von oben gesehen waere sonst jede helle Figur nur ein weisser Fleck
  local SUN, SHADE = { -0.72, 0.52, -0.46, 0.22 }, 0.56
  local CAT = 0.56                                      -- Groesse der Figuren
  local NUMCOL = { rgb(23, 105, 224), rgb(14, 138, 62), rgb(211, 32, 47), rgb(122, 43, 196), rgb(160, 74, 0), rgb(0, 125, 133), rgb(34, 34, 34), rgb(85, 85, 85) }
  local WHITE, INK, SAND, SAND2, WET, WET2 = rgb(255, 255, 255), rgb(27, 31, 68), rgb(250, 216, 148), rgb(240, 198, 126), rgb(181, 123, 64), rgb(168, 111, 56)
  local GRAIN, STINK, STINK2, GOLD, SWEAT = rgb(217, 167, 101), rgb(155, 208, 92), rgb(195, 230, 138), rgb(255, 201, 58), rgb(110, 198, 245)
  local BEACH, SKY, SEA = rgb(246, 217, 156), rgb(142, 214, 242), rgb(53, 182, 216)

  local function swing(x, a, b) x = G.clamp((x - a) / (b - a), 0, 1) return x * x * (3 - 2 * x) end
  local function slotOf(i) return KIT.SLOT[(i - 1) % #KIT.SLOT + 1] end
  local K3D, K, DRV, M3 = G.K3D, G.K3KIT, G.K3DRV, G.M3
  local solid = K3D and K3D.store and r3d and r3d.scene and r3d.mesh_def and true or false

  -- ===== Modelle =====

  local MAKE = {}
  local function flat(m, x0, z0, x1, z1, y, col)        -- liegendes Rechteck
    local a = m:vert(x0, y, z0); m:vert(x1, y, z0); m:vert(x1, y, z1); m:vert(x0, y, z1)
    m:face((x0 + x1) / 2, y - 1, (z0 + z1) / 2, col, a, a + 1, a + 2, a + 3)
  end

  --- Alles, was sich auf einer Bahn nie bewegt: nasser Sand, Balken, Badetuch, Strand mit Meer, Schirm und Napf
  function MAKE.lane(slot)
    local m, c, d = M3.newMesh(), KIT.SLOT[slot].fill, KIT.SLOT[slot].dark
    local white, foam, shore, mat = WHITE, rgb(232, 250, 255), rgb(224, 184, 120), rgb(251, 230, 184)
    for z = -10, H + 2, 4 do
      for _, s in ipairs({ -1, 1 }) do flat(m, s < 0 and -40 or W / 2, z, s < 0 and -W / 2 or 40, z + 4, -0.02, BEACH) end
    end
    flat(m, -W / 2, -10, W / 2, -0.45, -0.02, BEACH); flat(m, -W / 2, H + 1.5, W / 2, H + 6, -0.02, BEACH)
    flat(m, -40, H + 6, 40, H + 8, -0.03, shore); flat(m, -40, H + 8, 40, H + 8.5, -0.02, foam); flat(m, -40, H + 8.5, 40, H + 40, -0.04, SEA)
    flat(m, -W / 2, -0.55, W / 2, 0.5, 0, mat)
    for y = 1, H do for x = 1, W do flat(m, x - 4.5, y - 0.5, x - 3.5, y + 0.5, 0, (x + y) % 2 == 0 and WET or WET2) end end
    for x = 1, W do flat(m, x - 4.5, H + 0.5, x - 3.5, H + 1.5, 0.02, x % 2 == 1 and c or white) end
    for _, s in ipairs({ -1, 1 }) do m:box(s * (W / 2 + 0.18) - 0.11, 0, -0.6, s * (W / 2 + 0.18) + 0.11, 0.32, H + 1.5, d, c) end
    m:prism(6, 0.5, H + 4.2, 0, 0.06, 2.3, 0.06, white)
    m:prism(10, 0.5, H + 4.2, 2.2, 1.5, 2.9, 0, function(i) return i % 2 == 0 and white or c end)
    m:prism(12, -1.6, H + 3.2, 0, 0.8, 0.42, 0.62, c, white)
    return m
  end

  --- Ein geschlossenes Sandfeld: flacher Huegel, im Schachbrett zwei Toene
  local function mound(top, side)
    local m, a, b, h = M3.newMesh(), 0.485, 0.41, 0.30
    local lo, hi = {}, {}
    for i, q in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do lo[i] = m:vert(q[1] * a, 0, q[2] * a); hi[i] = m:vert(q[1] * b, h, q[2] * b) end
    m:face(0, 0.1, 0, top, hi[1], hi[2], hi[3], hi[4])
    for i = 1, 4 do local j = i % 4 + 1; m:face(0, 0.1, 0, side, lo[i], lo[j], hi[j], hi[i]) end
    return m
  end
  function MAKE.mound0() return mound(SAND, rgb(222, 168, 108)) end
  function MAKE.mound1() return mound(SAND2, rgb(208, 150, 92)) end

  -- Ziffern als Striche, x nach rechts, y nach oben, je -1..1
  local STROKE = {
    { { -0.35, 0.62, 0.08, 1, 0.08, -1 }, { -0.4, -1, 0.5, -1 } },
    { { -0.6, 0.6, -0.3, 1, 0.3, 1, 0.6, 0.62, 0.5, 0.15, -0.6, -1, 0.65, -1 } },
    { { -0.6, 0.75, -0.25, 1, 0.3, 1, 0.55, 0.6, 0.3, 0.1, -0.1, 0.1 }, { 0.3, 0.1, 0.62, -0.45, 0.3, -1, -0.3, -1, -0.62, -0.7 } },
    { { 0.3, -1, 0.3, 1, -0.65, -0.35, 0.7, -0.35 } },
    { { 0.55, 1, -0.5, 1, -0.55, 0.15, 0.25, 0.2, 0.6, -0.35, 0.25, -1, -0.55, -0.9 } },
    { { 0.5, 0.9, 0, 1, -0.5, 0.4, -0.58, -0.5, -0.2, -1, 0.3, -1, 0.58, -0.45, 0.25, 0.05, -0.5, -0.1 } },
    { { -0.6, 1, 0.6, 1, -0.1, -1 } },
    { { 0, 0.05, -0.5, 0.5, 0, 1, 0.5, 0.5, 0, 0.05, -0.58, -0.5, 0, -1, 0.58, -0.5, 0, 0.05 } },
  }
  local function strokes(m, n, thick, y, col)
    for _, s in ipairs(STROKE[n]) do
      for i = 1, #s - 1, 2 do
        local ax, az = s[i] * 0.27, s[i + 1] * 0.27
        local r = {}
        for q = 1, 8 do local a = (q - 0.5) * pi / 4; r[q] = m:vert(ax + sin(a) * thick * 1.08, y, az + cos(a) * thick * 1.08) end      -- runde Enden und Ecken
        for q = 2, 6, 2 do m:face(ax, y - 1, az, col, r[1], r[q], r[q + 1], r[q + 2]) end
        if s[i + 2] then
          local bx, bz = s[i + 2] * 0.27, s[i + 3] * 0.27
          local dx, dz = bx - ax, bz - az
          local l = sqrt(dx * dx + dz * dz)
          dx, dz = dx / l * thick, dz / l * thick
          local a = m:vert(ax - dz, y, az + dx); m:vert(ax + dz, y, az - dx); m:vert(bx + dz, y, bz - dx); m:vert(bx - dz, y, bz + dx)
          m:face((ax + bx) / 2, y - 1, (az + bz) / 2, col, a, a + 1, a + 2, a + 3)
        end
      end
    end
  end
  function MAKE.digit(n) local m = M3.newMesh(); strokes(m, n, 0.118, 0.03, WHITE); strokes(m, n, 0.062, 0.06, NUMCOL[n]); return m end

  --- Katzenmine: Haeufchen mit Oehrchen und schlechter Laune
  function MAKE.mine()
    local m, a, b = M3.newMesh(), rgb(154, 106, 60), rgb(124, 82, 48)
    for i, r in ipairs({ { 0.37, 0.10 }, { 0.30, 0.25 }, { 0.21, 0.39 }, { 0.12, 0.51 } }) do m:ball(0, r[2], 0, r[1], 10, 6, i % 2 == 0 and b or a, 0.36) end
    for _, s in ipairs({ -1, 1 }) do
      m:ball(s * 0.11, 0.33, -0.27, 0.085, 7, 5, WHITE); m:ball(s * 0.10, 0.33, -0.345, 0.04, 5, 4, INK)
      m:prism(4, s * 0.15, 0, 0.48, 0.09, 0.68, 0, a)
      m:box(s * 0.11 - 0.08, 0.41, -0.36, s * 0.11 + 0.08, 0.445, -0.30, INK)
    end
    m:ball(0, 0.24, -0.34, 0.035, 5, 4, rgb(255, 143, 156))
    return m
  end
  function MAKE.flag(slot)
    local m, c = M3.newMesh(), KIT.SLOT[slot].fill
    m:prism(5, 0, 0, 0, 0.035, 0.85, 0.03, WHITE)
    m:box(0.03, 0.50, -0.02, 0.46, 0.84, 0.02, c)
    return m
  end
  function MAKE.aim()
    local m, a, b = M3.newMesh(), 0.47, 0.37
    flat(m, -a, -a, a, -b, 0, WHITE); flat(m, -a, b, a, a, 0, WHITE); flat(m, -a, -b, -b, b, 0, WHITE); flat(m, b, -b, a, b, 0, WHITE)
    return m
  end
  --- Klo-Schaufel, Griff zur Kamera
  local function scoop(c, d)
    local m = M3.newMesh()
    for i = -3, 3 do m:box(i * 0.25 - 0.06, 0, -0.75, i * 0.25 + 0.06, 0.07, 0.75, c) end
    m:box(-0.81, 0, 0.70, 0.81, 0.34, 0.80, c); m:box(-0.81, 0, -0.80, 0.81, 0.07, -0.62, c)
    for _, s in ipairs({ -1, 1 }) do m:box(s * 0.84 - 0.05, 0, -0.78, s * 0.84 + 0.05, 0.30, 0.80, d) end
    K.tube(m, { { 0, 0.12, -0.7, 0.10 }, { 0, 0.34, -1.3, 0.12 }, { 0, 0.62, -2.0, 0.14 } }, 7, d, d, c)
    return m
  end
  function MAKE.silver() return scoop(rgb(190, 202, 218), rgb(150, 162, 182)) end
  function MAKE.gold() return scoop(GOLD, rgb(232, 166, 24)) end
  --- Sandwalze, die nach einem Treffer alles wieder zudeckt
  function MAKE.wave()
    local m = M3.newMesh()
    for i = -3, 3 do m:ball(i, 0.10, sin(i * 1.9) * 0.14, 0.62, 8, 5, i % 2 == 0 and SAND or SAND2, 0.85, 0.8) end
    return m
  end
  function MAKE.heap() local m = M3.newMesh(); m:ball(0, 0, 0, 1.5, 16, 8, SAND, 0.55); return m end

  --- Modell holen, beim ersten Mal bauen. Die Nummern liegen im Fach der 3D-Karts und gehen mit ihm.
  local function mesh(name, arg)
    return K3D.store("zstrand" .. name .. (arg or ""), function() return MAKE[name](arg) end)
  end
  local function put(name, arg, x, y, z, yaw, size, pitch, roll, shade)
    local id = mesh(name, arg)
    if id then r3d.mesh(id, x, y, z, yaw or 0, size or 1, pitch or 0, roll or 0, shade or 0.2) end
  end

  -- ===== Figuren =====

  local HIP = 0.44
  local hands = { [-1] = { 0, 0, 0 }, [1] = { 0, 0, 0 } }
  local function grip(s, torso) local g = hands[s] return K.point(torso, g[1], g[2], g[3]) end
  local function hand(s, x, y, z) local g = hands[s]; g[1], g[2], g[3] = s * x, y, z end
  local legs = { [-1] = { 0, 0 }, [1] = { 0, 0 } }
  local function leg(s, a, up) legs[s][1], legs[s][2] = a, up or 0 end

  local POSES = {}                                      -- weitere Haltungen aus anderen Dateien (STRAND.tools.poses)
  --- Haltung: fuellt o, Haende und Beine; liefert Hoehe, Neigung, Rollen, Drehung um die eigene Achse
  local function stand(name, t, now, r, o)
    local n, y, bow, roll, spin = r.neck, 0, 0.06, 0, 0
    o.cheer, o.scare, o.nod, o.look, o.tilt, o.dizzy, o.air, o.speed = 0, 0, 0, 0, 0, nil, false, 0
    for s = -1, 1, 2 do hand(s, 0.40, n - 0.34, 0.14); leg(s, 0) end
    local q = now + (o.seed or 0) * 1.7
    if POSES[name] then return POSES[name](t, now, n, o, hand, leg, q)
    elseif name == "idle" then
      local s = q % 5.2
      if s < 1.5 then local k = swing(s, 0, 0.25) * (1 - swing(s, 1.2, 1.5)); bow = bow + k * 0.34; o.nod = k * (0.35 + 0.1 * sin(now * 26))      -- schnueffelt am Sand
      elseif s > 3 and s < 4.2 then o.look = sin((s - 3) / 1.2 * pi * 2) * 0.7 end
    elseif name == "walk" then
      local p = now * 16
      y, bow = abs(sin(p)) * 0.05, 0.14
      for s = -1, 1, 2 do leg(s, cos(p) * s * 0.75, max(0, sin(p) * s) * 0.08); hand(s, 0.38, n - 0.30, 0.16 - cos(p) * s * 0.2) end
    elseif name == "hop" and t < 0.24 or name == "goal" then
      local k = min(1, t / (name == "goal" and 0.3 or 0.24))
      y, bow = sin(k * pi) * 0.9, 0.22 - k * 0.3
      o.air = true
      for s = -1, 1, 2 do hand(s, 0.52, n + 0.20 * sin(k * pi), 0.10); leg(s, 0.3 + s * 0.28 * cos(k * pi), 0.10) end
    elseif name == "hop" then                          -- buddelt
      bow, y = 0.72, -0.02
      o.nod = -0.2
      for s = -1, 1, 2 do hand(s, 0.16, n - 0.42 + 0.12 * sin(now * 34 + s * pi / 2), 0.40 + 0.12 * cos(now * 34 + s * pi / 2)); leg(s, s * 0.12) end
    elseif name == "flag" then
      local h = sin(min(1, t * 4) * pi)
      bow = 0.1 + h * 0.3
      hand(1, 0.22, n + 0.35 - min(1, t * 5) * 0.6, 0.40)
      o.tilt = 0.12
    elseif name == "shake" then                        -- traut sich nicht, tippt mit einem Fuss vor
      local k = t / 1.6
      o.scare, bow = k > 0.78 and 0.9 or 0.6, -0.10
      o.look = (k > 0.3 and k < 0.72) and 2.2 * swing(k, 0.3, 0.42) * (1 - swing(k, 0.62, 0.72)) or 0
      for s = -1, 1, 2 do hand(s, 0.10, n - 0.02 + sin(now * 50 + s) * 0.02, 0.36) end
      leg(1, -0.85 - 0.25 * abs(sin(now * 9)), 0.06)
      roll = sin(now * 62) * 0.03
    elseif name == "yuck" then
      if t < 0.42 then                                  -- Schreck: senkrecht in die Luft
        local k = t / 0.42
        y, spin, o.dizzy, o.air = sin(k * pi) * 1.2, k * pi, true, true
        for s = -1, 1, 2 do leg(s, s * 0.7, 0.1) end
      else                                              -- Ekel: zeigt der Kamera, was sie davon haelt
        spin, o.scare, bow, o.nod, o.look = pi, 0.9, -0.15, -0.35, -0.3 + sin(now * 5) * 0.1
        hand(-1, 0.04, n + 0.10, 0.46)
        hand(1, 0.50 + sin(now * 44) * 0.08, n - 0.05 + cos(now * 44) * 0.14, 0.20)
        leg(1, -0.75 + sin(now * 40) * 0.25, 0.10)
        roll = 0.12
      end
    elseif name == "run" then
      local p = now * 30
      y, bow, o.scare = abs(sin(p)) * 0.10, 0.30, 0.7
      for s = -1, 1, 2 do
        hand(s, 0.42 + cos(p * 1.3 + s) * 0.08, n + 0.42 + sin(p * 1.3 + s) * 0.10, 0.12)
        leg(s, sin(p + (s > 0 and pi or 0)) * 1.15, max(0, cos(p + (s > 0 and pi or 0))) * 0.12)
      end
    elseif name == "dance" then
      local b, ph = now * 7.5, floor(now / 2.2) % 3
      o.cheer, y = 1, abs(sin(b)) * 0.16
      for s = -1, 1, 2 do hand(s, 0.50, n + 0.42 + sin(b * 2 + s) * 0.08, 0.06); leg(s, s * sin(b) * 0.5, max(0, s * sin(b)) * 0.14) end
      if ph == 1 then spin = now * 6 elseif ph == 2 then roll = sin(b) * 0.2; hand(sin(b) > 0 and 1 or -1, 0.30, n - 0.30, 0.16) end
    elseif name == "sift" then                         -- wird mitgesiebt
      y, roll, o.dizzy = abs(sin(now * 23)) * 0.14, sin(now * 23) * 0.3, true
      for s = -1, 1, 2 do leg(s, -1.2 + sin(now * 31 + s) * 0.4, 0.18) end
    elseif name == "sulk" then                         -- sitzt beleidigt auf dem Hosenboden
      y, bow, o.scare, o.nod, o.look = -0.28, -0.10, 0.9, 0.25, -0.5
      for s = -1, 1, 2 do hand(-s, -0.14, n - 0.24, 0.34); leg(s, -1.45, 0.05) end
    elseif name == "crouch" then
      bow, y, o.nod = 0.42, -0.08, -0.3
      for s = -1, 1, 2 do hand(s, 0.24, n - 0.20 + sin(now * 5 + s) * 0.02, 0.44) end
    elseif name == "grab" then
      bow, o.cheer, y = 0.1, 1, abs(sin(now * 9)) * 0.2
      for s = -1, 1, 2 do hand(s, 0.25, n + 0.40, 0.25) end
    end
    return y, bow, roll, spin
  end

  local function driverId(st, i)
    local own = st.p[i].skin                             -- Torspiele kennen das Outfit selbst (false = Original), dort ist i nicht der Platz
    local f = own == nil and st.live and PARTY.S and PARTY.S.field and PARTY.S.field[i]
    local base = G.DRIVERS[st.p[i].drv].id
    local id = base .. G.skinSuffix(own or f and (f.look or 0) % 4 > 0 and f.look % 4 or nil)
    return DRV.rig(id) and id or base
  end

  local function light() if solid and r3d.set_sun then r3d.set_sun(SUN[1], SUN[2], SUN[3], SUN[4]) end end

  local budget = 0                                      -- so viele Teile duerfen in diesem Bild noch gebaut werden
  --- Sind alle Teile dieser Figur da? Gebaut wird ueber mehrere Bilder, sonst stockt der Anfang.
  local ready = {}
  local function prepared(id, far)
    local key = id .. (far and "-" or "+")
    local r = ready[key]
    if not r or r.gen ~= K3D.gen then r = { gen = K3D.gen, n = 0 }; ready[key] = r end
    while r.n < #DRV.PARTS and budget > 0 do
      r.n, budget = r.n + 1, budget - 1
      K3D.driverPart(id, DRV.PARTS[r.n], far)
    end
    return r.n >= #DRV.PARTS
  end

  local O = {}
  --- Figur stellen. false = noch nicht fertig gebaut, dann kommt der gemalte Kopf
  --- gaze: dorthin dreht sie den Kopf (Bogenmass); wear(kopf, x, y, z, size): etwas an den Kopf haengen
  local function cat(st, i, name, t, now, x, y, z, yaw, size, far, gaze, wear)
    local id = driverId(st, i)
    if not prepared(id, far) then return false end
    local r, paint = DRV.rig(id), K3D.paintOf(id)
    O.now, O.seed, O.far, O.grip, O.stars = now, i, far, grip, false
    local up, bow, roll, spin = stand(name, t, now, r, O)
    O.look = gaze or O.look
    K.frames()
    local ground = K.frame(0, up, 0, yaw + spin, 0, roll)
    local hip = r.id == "dobby" and 0.24 or HIP
    local seat = K.on(ground, 0, hip, 0, 0, bow, 0)
    local function place(part, f)
      if wear and part == "head" then wear(f, x, y, z, size) end
      local mid = K3D.driverPart(id, part, far)
      if not mid then return end
      local a, b, c = K.angles(f)
      r3d.mesh(mid, x + f[10] * size, y + f[11] * size, z + f[12] * size, a, size, b, c, SHADE, paint and DRV.painted(id, part) and paint or nil)
    end
    DRV.pose(id, O, seat, seat, place)
    for s = -1, 1, 2 do place("leg", K.on(ground, s * (r.id == "dobby" and 0.20 or 0.17), hip + legs[s][2], 0, s * 0.12, legs[s][1], 0)) end
    return true
  end

  -- ===== Kamera eines Kastens =====

  local cam = {}
  local function project(x, y, z)
    local dy, dz = y - cam.y, z - cam.z
    local vz = dz * cam.ct - dy * cam.st
    if vz < 0.3 then return nil end
    local k = cam.f / vz
    return cam.cx + (x - cam.x) * k, cam.cy - (dy * cam.ct + dz * cam.st) * k, k
  end
  local function dot(pen, x, y, z, r, col, alpha)
    local sx, sy, k = project(x, y, z)
    if sx then pen.dot((sx - pen.ox) / pen.k, (sy - pen.oy) / pen.k, r * k / pen.k, col, alpha) end
  end

  local function aimCamera(b, x, y, z, tilt, d)
    cam.st, cam.ct = sin(tilt), cos(tilt)
    cam.x, cam.y, cam.z = x, y + cam.st * d, z - cam.ct * d
    cam.cx, cam.cy, cam.f, cam.tilt = b.x + b.w / 2, b.y + b.h / 2, b.h / 2 / VIEW, tilt
  end

  --- Genau eine Bahnbreite, steiler Blick, damit die Zahlen gross sind. Passt die ganze Bahn hinein, steht das Bild still,
  --- sonst folgt es der Katze und zeigt mehr von dem, was vor ihr liegt.
  local function laneCamera(st, p, b, dt)
    local e = st.mode == "end" and swing(st.mt, 0, 1.2) or 0
    local d = max((W + 0.75) / 2 / (VIEW * (b.w - (b.thumb or 0)) / b.h), ROWS * sin(TILT) / 2 / VIEW) * (1 - e * 0.45) + 0.6
    local rows = 2 * d * VIEW / sin(TILT)
    local slim = b.w < b.h * 0.75                      -- schmales Bild: unten knapper, damit hinter dem Ziel die Schiedsrichterkatze zu sehen ist
    local lo, hi = rows / 2 - (slim and 1.8 or 2.2), H + (slim and 3.0 or 2.4) - rows / 2
    local want = e > 0 and p.y + 0.4 or lo > hi and (lo + hi) / 2 or G.clamp(p.y + rows * 0.16, lo, hi)
    p.camZ = p.camZ and p.camZ + (want - p.camZ) * min(1, dt * (POSE[p.pose] == "yuck" and 9 or 5)) or want
    local shift = (b.thumb or 0) / 2 * d * VIEW * 2 / b.h      -- links frei lassen fuer den Laufkreis
    p.half = d * VIEW * b.w / b.h                     -- halbe Breite des Bildes in Feldern
    if not b.thumb and p.half > 4.6 then shift = -min(0.7, p.half - 4.2) end      -- rechts sitzt die Schiedsrichterkatze
    aimCamera(b, (p.x - 4) * e - shift * (1 - e), e * 0.9, p.camZ, TILT - e * 0.5, d)
  end

  -- ===== Sand =====

  --- Hoehe jedes Feldes (1 = zu, 0 = offen) laeuft dem Spielstand nach. Bei einem Treffer deckt die Walze erst hinter der Katze zu.
  local function settle(p, dt)
    local name = POSE[p.pose]
    p.vis = p.vis or {}
    for k = 1, N do
      local open = p.seen[k] or p.boom[k]
      local h = p.vis[k] or (open and 0 or 1)
      if open then h = max(0, h - dt * 6)
      elseif h < 1 and not (name == "yuck" or name == "run" and (k - 1) // W + 1 <= p.y + 0.6) then h = min(1, h + dt * 7) end
      p.vis[k] = h
    end
  end

  local function pushLane(st, i, p, now)
    local slot = (i - 1) % #KIT.SLOT + 1
    put("lane", slot, 0, 0, 0)
    local front, back = cam.z + 0.5, H + 1
    for k = 1, N do
      local col, row = (k - 1) % W - 3, (k - 1) // W + 1
      if row >= front - 1 and row <= back then
        local h = p.vis[k]
        if h > 0.02 then put((col + row) % 2 == 0 and "mound0" or "mound1", nil, col, -(1 - h) * 0.3, row, 0, 0.6 + 0.4 * h)
        elseif not p.boom[k] and p.f.num[k] > 0 then put("digit", p.f.num[k], col, 0, row) end
        if p.boom[k] then put("mine", nil, col, 0, row, sin(now * 1.6 + k) * 0.25, 0.95) end
        if p.flag[k] then put("flag", slot, col, 0.25, row, sin(now * 5 + k) * 0.3, 0.9) end
      end
    end
    put("flag", slot, W / 2 + 0.18, 0.3, p.best, sin(now * 5 + i) * 0.3, 1.1)                     -- so weit war ich schon
  end

  -- ===== Was fliegt =====

  local function grains(pen, x, z, t, n, v, col)
    for i = 1, n do
      local a, s = i * 2.4, v * (0.35 + (i * 0.618) % 1 * 0.65)
      local y = 0.2 + s * 1.1 * t - 4.5 * t * t
      if y > 0 then dot(pen, x + cos(a) * s * 0.5 * t, y, z + sin(a) * s * 0.5 * t, 0.04 + (i % 3) * 0.02, i % 2 == 0 and col or GRAIN) end
    end
  end
  local function stink(pen, x, z, t, n, wide)
    for i = 1, n do
      local u = (t * 0.55 + i / n) % 1
      dot(pen, x + sin(i * 2.4 + t) * wide * (0.3 + u), 0.4 + u * 1.3, z + cos(i * 2.4) * wide * 0.5, 0.07 + u * 0.12, i % 3 == 0 and STINK2 or STINK, floor(230 * (1 - u)))
    end
  end

  local function effects(st, i, p, pen, now, name)
    local x, z = p.x - 4, p.y
    for k in pairs(p.boom) do if st.mode == "play" then stink(pen, (k - 1) % W - 3, (k - 1) // W + 1, now + k, 2, 0.15) end end
    if name == "hop" and p.pt > 0.2 and p.pt < 0.6 then grains(pen, x - p.lx * 0.3, z - p.ly * 0.3, p.pt - 0.2, 9, 3, SAND)
    elseif name == "yuck" then
      grains(pen, x, z + 0.5, p.pt, 26, 6, SAND)
      stink(pen, x, z, p.pt, 9, 0.7)
    elseif name == "run" then
      stink(pen, x, z + 0.6, p.pt, 6, 0.4)
      for n = 1, 9 do dot(pen, n * 0.75 - 3.75, 0.5 + 0.35 * abs(sin(now * 14 + n * 2)), z + 1.0, 0.06, n % 2 == 0 and SAND or GRAIN) end
    elseif name == "shake" then
      for n = 1, 3 do local u = (now * 1.8 + n / 3) % 1; dot(pen, x + (n - 2) * 0.35 * (1 + u), 1.1 + sin(u * pi) * 0.3, z, 0.05, SWEAT, floor(255 * (1 - u))) end
    end
    if st.win == i and st.mode == "end" and st.mt > 1 then
      for n = 1, 22 do
        local u = (st.mt * 0.45 + n * 0.137) % 1
        dot(pen, x + sin(n * 2.4 + now) * 1.7, 3.4 - u * 3.2, z + cos(n * 1.7) * 0.8, 0.055, KIT.SLOT[n % #KIT.SLOT + 1].fill)
      end
    end
  end

  -- ===== Ein Bild =====

  --- Stift fuer den Kasten b in Bildschirmpunkten: schneidet am Rand ab
  local function penFor(b)
    local pen = PARTY.pen(b, b.w, b.h)
    pen.ox, pen.oy = b.x, b.y
    return pen
  end

  local function bubble(pen, sx, sy, r, n)
    local x, y = sx - pen.ox, sy - pen.oy
    pen.dot(x, y, r + 1, INK)
    pen.dot(x, y, r, WHITE)
    pen.title(x, y - r * 0.62, tostring(n), r * 1.3, NUMCOL[n], nil, 0.5)
  end

  --- Siegerin auf der goldenen Schaufel, alle anderen holt der Putzdienst
  local function finale(st, i, p)
    local t, x, z = st.mt, p.x - 4, p.y
    if st.win == i then
      local e, up, sway = swing(t, 0.3, 1.1), swing(t, 0.9, 1.8) * 1.1, sin(t * 2.2) * 0.12 * swing(t, 1.5, 2.5)
      put("gold", nil, x + sway, 0.05 + up, z - (1 - e) * 5, sin(t * 0.8) * 0.15, 1, 0, sway)
      return t > 0.5 and "dance" or "idle", x + sway, up + 0.12 * e, pi
    end
    local q = t - 0.6 - i % 4 * 0.2
    if q <= 0 or q >= 3.6 then return q > 0 and "sulk" or "idle", x, 0, pi end
    local e, up, out = swing(q, 0, 0.5), swing(q, 0.5, 0.9) * 0.95 * (1 - swing(q, 2.5, 2.8)), swing(q, 2.8, 3.5)
    local sh = q > 0.9 and q < 2.4 and sin(q * 46) * 0.09 or 0
    put("silver", nil, x + sh, 0.04 + up, z - (1 - e) * 6 - out * 6)
    return q < 0.5 and "shake" or q < 2.6 and "sift" or "sulk", x + sh, up + 0.1 * e * (1 - swing(q, 2.6, 2.8)), pi
  end

  local function scene(b, fine) r3d.scene(b.x, b.y, b.w, b.h, cam.x, cam.y, cam.z, 0, -cam.tilt, cam.f, fine) end

  local function drawLane(st, i, b, dt, now, far)
    local p, pen = st.p[i], penFor(b)
    settle(p, dt)
    laneCamera(st, p, b, dt)
    pen.round(0, 0, b.w, b.h, 0, SKY)
    pushLane(st, i, p, now)
    local name, x, y, z, yaw = POSE[p.pose], p.x - 4, 0, p.y, math.atan(p.lx, p.ly)
    if st.mode == "end" then name, x, y, yaw = finale(st, i, p)
    elseif name == "run" then put("wave", nil, 0, 0, z + 1.1, 0, 1, now * 9 % 0.5 - 0.2) end
    p.yaw = p.yaw or yaw
    p.yaw = p.yaw + ((yaw - p.yaw + pi) % (2 * pi) - pi) * min(1, dt * 16)
    local built = cat(st, i, name, p.pt, now, x, y, z, p.yaw, CAT, far)
    local ax, ay = p.cx + p.lx, p.cy + p.ly
    if not st.host then ax, ay = floor(p.x + 0.5) + p.lx, floor(p.y + 0.5) + p.ly end
    local k = ax >= 1 and ax <= W and ay >= 1 and ay <= H and (ay - 1) * W + ax
    if st.mode == "play" and name == "idle" and not b.mini and k and not p.seen[k] and not p.boom[k] then
      put("aim", nil, ax - 4, 0.33, ay, 0, 0.94 + sin(now * 7) * 0.05)
    end
    if STRAND.deco and st.live then STRAND.deco(st, i, p, b, now, dt) end
    scene(b, false)
    if not built then
      local sx, sy, s = project(x, 0.5, z)
      if sx then pen.head(p.drv, sx - b.x, sy - b.y, s * 1.1) end
    end
    effects(st, i, p, pen, now, name)
    if STRAND.deco and st.live then STRAND.decoPaint(pen, p, b, now) end
    local cx, cy = floor(p.x + 0.5), floor(p.y + 0.5)       -- die Figur steht auf ihrer Zahl, deshalb schwebt sie ueber dem Kopf
    local n = cy >= 1 and cy <= H and p.f.num[(cy - 1) * W + cx] or 0
    if n > 0 and b.w > 130 and st.mode == "play" and (name == "idle" or name == "shake" or name == "flag" or name == "hop" and p.pt > 0.24) then
      local sx, sy, s = project(x, y + 1.3, z)
      if sx then bubble(pen, sx, sy, max(4, s * 0.21), n) end
    end
  end

  -- ===== Gemalt von oben (Tab5) =====

  local function drawFlat(st, i, b, dt, now)
    local p, pen = st.p[i], penFor(b)
    settle(p, dt)
    pen.round(0, 0, b.w, b.h, 0, BEACH)
    local s = max(b.h / (H + 2.4), min((b.w - (b.thumb or 0)) / (W + 0.4), b.h / 9))
    local rows = b.h / s
    local want = rows >= H + 2.3 and (H + 1) / 2 or G.clamp(p.y + rows * 0.14, rows / 2 - 1, H + 1.6 - rows / 2)
    p.camZ = p.camZ and p.camZ + (want - p.camZ) * min(1, dt * 6) or want
    local function at(x, y) return (b.w + (b.thumb or 0)) / 2 + (x - 4) * s, b.h / 2 - (y - p.camZ) * s end
    local c = slotOf(i)
    local lx, ty = at(0.5, H + 0.5)
    pen.round(lx - s * 0.2, ty - s, s * (W + 0.4), s * (H + 2), s * 0.2, c.fill)
    pen.round(lx, ty - s * 0.9, s * W, s * 0.85, 0, WHITE)
    for x = 0, W - 1, 2 do pen.round(lx + x * s, ty - s * 0.9, s, s * 0.85, 0, c.fill) end
    pen.round(lx, ty + s * H, s * W, s, 0, rgb(251, 230, 184))
    for k = 1, N do
      local col, row = (k - 1) % W + 1, (k - 1) // W + 1
      local x, y = at(col, row)
      if y > -s and y < b.h + s then
        local h = p.vis[k]
        pen.round(x - s / 2, y - s / 2, s, s, 0, (col + row) % 2 == 0 and WET or WET2)
        if h > 0.05 then
          pen.round(x - s * 0.47, y - s * 0.47 + (1 - h) * s * 0.4, s * 0.94, s * 0.94 * h, s * 0.14, GRAIN)
          pen.round(x - s * 0.47, y - s * 0.47 + (1 - h) * s * 0.4, s * 0.94, s * 0.84 * h, s * 0.14, (col + row) % 2 == 0 and SAND or SAND2)
        elseif p.boom[k] then pen.dot(x, y + s * 0.1, s * 0.32, rgb(124, 82, 48)); pen.dot(x, y - s * 0.1, s * 0.2, rgb(154, 106, 60))
        elseif p.f.num[k] > 0 then pen.title(x, y - s * 0.32, tostring(p.f.num[k]), s * 0.66, NUMCOL[p.f.num[k]], WHITE, 0.5) end
        if p.flag[k] then pen.round(x - s * 0.14, y - s * 0.34, s * 0.06, s * 0.62, 0, WHITE); pen.round(x - s * 0.08, y - s * 0.34, s * 0.34, s * 0.24, 1, c.fill) end
      end
    end
    local name = POSE[p.pose]
    local x, y = at(p.x, p.y)
    if name == "idle" and st.mode == "play" and not b.mini then
      local ax, ay = at(floor(p.x + 0.5) + p.lx, floor(p.y + 0.5) + p.ly)
      pen.round(ax - s * 0.1, ay - s * 0.1, s * 0.2, s * 0.2, s * 0.1, WHITE)
    end
    local lift = (name == "hop" and p.pt < 0.24 and sin(p.pt / 0.24 * pi) or name == "yuck" and p.pt < 0.42 and sin(p.pt / 0.42 * pi) * 1.5 or 0) * s * 0.5
    if name == "run" then local _, wy = at(4, p.y + 1); pen.round(lx, wy - s * 0.4, s * W, s * 0.8, s * 0.4, SAND) end
    pen.round(x - s * 0.34, y + s * 0.2, s * 0.68, s * 0.24, s * 0.12, c.dark)
    if st.win == i and st.mode == "end" then pen.round(x - s * 0.7, y - s * 0.3, s * 1.4, s * 0.9, s * 0.15, GOLD) end
    pen.head(p.drv, x + (name == "shake" and sin(now * 60) * s * 0.04 or 0), y - lift - s * 0.1, s * 1.0)
    if name == "yuck" or name == "run" then for n = 1, 4 do local u = (now + n / 4) % 1; pen.dot(x + sin(n * 2.4) * s * 0.5, y - s * (0.4 + u * 0.7), s * 0.14 * (1 - u * 0.5), n % 2 == 0 and STINK or STINK2) end end
  end

  -- ===== Stechen =====

  local function nameOf(st, i)
    if PARTY.S and st.tags then return PARTY.nameOf(i) end
    return i == 1 and "Du" or KIT.name(G.DRIVERS[st.p[i].drv].name or "")
  end

  --- Werkzeug fuer andere Bilder mit denselben Figuren (duel_view.lua): MAKE ergaenzen, dann put(name, ...)
  STRAND.tools = { poses = POSES, VIEW = VIEW, solid = solid, MAKE = MAKE, flat = flat, put = put, cat = cat, aimCamera = aimCamera, project = project, scene = scene, penFor = penFor,
                   swing = swing, slotOf = slotOf, nameOf = nameOf, beginFrame = function() budget = 3; light() end }

  -- ===== Aufteilung =====

  local function onTv(st)
    return G.tvParty and G.tvParty.on and G.MP.role ~= "client" and st.live and PARTY.S ~= nil and not PARTY.practising()
  end
  --- Zeigt dieses Geraet alle Spieler gleich gross? Der Gastgeber am Fernseher und jeder bei der
  --- Siegerehrung. Spielt dort nur einer, und zwar mit dem Finger, wird seine Bahn gross; die anderen bleiben gut sichtbar daneben.
  local function showsAll(st)
    if #st.p == 1 or st.mode == "end" then return true end
    return onTv(st) and not (PARTY.TOUCH.shown() and #G.localSlots() == 1)
  end

  --- Spalten so waehlen, dass ein Feld moeglichst gross wird. Fast gleich gut: lieber wenig Leerraum, dann lieber nebeneinander.
  local function columns(n, w, h)
    local best, all = 0, {}
    for c = 1, n do
      local rows = math.ceil(n / c)
      all[c] = { c = c, free = rows * c - n, cell = min(w / c / (W + 0.75), h / rows / ROWS) }
      best = max(best, all[c].cell)
    end
    local pick
    for _, a in ipairs(all) do if a.cell > best * 0.94 and (not pick or a.free < pick.free or a.free == pick.free and a.c > pick.c) then pick = a end end
    return pick.c
  end

  local function grid(out, list, x, y, w, h, cols, gap, mini)
    local rows = math.ceil(#list / cols)
    local cw, ch = (w - gap * (cols - 1)) / cols, (h - gap * (rows - 1)) / rows
    for n, i in ipairs(list) do out[#out + 1] = { i = i, x = x + (n - 1) % cols * (cw + gap), y = y + (n - 1) // cols * (ch + gap), w = cw, h = ch, mini = mini } end
    return rows * cols > #list and { x = x + (#list % cols) * (cw + gap), y = y + (rows - 1) * (ch + gap), w = (rows * cols - #list) * (cw + gap) - gap, h = ch } or nil
  end

  local function layout(st, b, slot)
    local out, all = {}, {}
    for i in ipairs(st.p) do all[i] = i end
    if not st.live then return { { i = slot, x = b.x, y = b.y, w = b.w, h = b.h, mini = true } } end
    local y, h = b.y + BAND, b.h - BAND
    if showsAll(st) then return out, grid(out, all, b.x, y, b.w, h, columns(#all, b.w, h), 2) end
    local mine, here, rest = {}, {}, {}
    for _, s in ipairs(PARTY.S and st.tags and G.localSlots() or { slot }) do if st.p[s] then mine[#mine + 1] = s; here[s] = true end end
    table.sort(mine)
    for _, i in ipairs(all) do if not here[i] then rest[#rest + 1] = i end end
    if #mine == 0 then mine, rest = all, {} end
    local wide = onTv(st) and h - 4 or nil             -- drei Reihen zu zweit, unten rechts bleibt Platz fuer die Knoepfe
    local free = not PARTY.TOUCH.shown()                -- ohne Knoepfe im Bild nutzen die anderen die ganze Hoehe
    local side = #rest > 0 and (wide and 252 or free and #rest > 3 and 168 or 128) or 0
    if side > 0 then KIT.panel(b.x + b.w - side, y, side, h, 0, KIT.INK) end
    grid(out, mine, b.x, y, b.w - side, h, columns(#mine, b.w - side, h), 2)
    if wide or not free and #mine == 1 then out[1].thumb = 84 end      -- die Bahn weicht dem Laufkreis aus
    if #rest > 0 and free then grid(out, rest, b.x + b.w - side + 2, y, side - 2, h, #rest > 3 and 2 or 1, 2, true)
    elseif #rest > 0 then grid(out, rest, b.x + b.w - side + 2, y, side - 2, wide and h * math.ceil(#rest / 2) / 3 or min(h, #rest > 2 and 152 or 96), 2, 2, true) end
    return out
  end

  local function rowText(p) return p.best > H and "Ziel" or "Reihe " .. p.best end

  local function plate(st, b)
    local p, c = st.p[b.i], slotOf(b.i)
    if b.mini then
      local w = b.w - 4
      KIT.panel(b.x + 2, b.y + 2, w, 9, 3, c.fill)
      KIT.text(b.x + 5, b.y + 3.5, KIT.fit(nameOf(st, b.i), 5.5, w - 16), 5.5, KIT.WHITE)
      KIT.title(b.x + w - 1, b.y + 3, p.best > H and "Ziel" or tostring(p.best), 6, KIT.WHITE, nil, 1)
      return
    end
    local w = min(b.w - 8, 96)
    if PARTY.practising() then b = { i = b.i, x = b.x, y = b.y + 16, w = b.w } end      -- unter dem Knopf "Zurueck"
    KIT.panel(b.x + 4, b.y + 4, w, 23, 6, c.dark); KIT.panel(b.x + 4, b.y + 4, w, 21, 6, c.fill)
    KIT.head(p.drv, b.x + 5, b.y + 5, 19)
    KIT.title(b.x + 27, b.y + 6.5, KIT.fit(nameOf(st, b.i), 7.5, w - 26), 7.5, KIT.WHITE)
    KIT.text(b.x + 27, b.y + 16, rowText(p) .. " · " .. p.mines .. (p.mines == 1 and " Mine" or " Minen"), 5.8, KIT.WHITE)
  end

  --- Oben: alle Koepfe auf dem Weg zum Ziel und die Zeit. Koepfe auf gleicher Hoehe ruecken etwas auseinander.
  local function band(st, b)
    KIT.panel(b.x, b.y, b.w, BAND, 0, KIT.INK)
    if st.mode == "end" then
      KIT.title(b.x + b.w / 2, b.y + 5, nameOf(st, st.win) .. (st.p[st.win].best > H and " ist zuerst drüben!" or " gewinnt!"), 14, KIT.YELLOW, nil, 0.5)
      return
    end
    local x0, x1, y = b.x + 112, b.x + b.w - 66, b.y + BAND / 2
    KIT.panel(x0, y - 2.5, x1 - x0, 5, 2.5, rgb(74, 79, 130))
    for q = 0, 3 do KIT.panel(x1 - 2 + q % 2 * 3, y - 7 + q * 3.5, 3, 3.5, 0, KIT.WHITE) end
    local function at(v) return x0 + (x1 - x0) * min(1, v / (H + 1)) end
    for i, p in ipairs(st.p) do KIT.panel(at(p.best) - 1, y - 2, 2, 4, 0, slotOf(i).fill) end
    for i = #st.p, 1, -1 do
      local p, same = st.p[i], 0
      for q = 1, i - 1 do if abs(st.p[q].y - p.y) < 0.6 then same = same + 1 end end
      local x = at(p.y) + same * 9
      KIT.panel(x - 9.5, y - 9.5, 19, 19, 9.5, slotOf(i).fill)
      KIT.head(p.drv, x - 8, y - 8, 16)
    end
    local left = max(0, math.ceil(STRAND.LIMIT - st.t))
    KIT.title(b.x + b.w - 10, b.y + 4, tostring(left), 16, left <= 10 and KIT.YELLOW or KIT.WHITE, nil, 1)
  end

  local function ranks(st, f)
    KIT.panel(f.x, f.y, f.w, f.h, 0, KIT.INK)
    local n = #st.p
    local h = min(18, (f.h - 8) / n)
    for rk, i in ipairs(STRAND.order(st)) do
      local c, y = slotOf(i), f.y + (f.h - n * h) / 2 + (rk - 1) * h
      KIT.panel(f.x + 8, y, f.w - 16, h - 2, 5, c.fill)
      KIT.head(st.p[i].drv, f.x + 10, y, h - 2)
      KIT.title(f.x + 12 + h, y + h * 0.24, KIT.fit(rk .. ". " .. nameOf(st, i), h * 0.42, f.w - 60), h * 0.42, KIT.WHITE)
      KIT.title(f.x + f.w - 14, y + h * 0.24, st.p[i].best > H and "Ziel" or tostring(st.p[i].best), h * 0.42, KIT.WHITE, nil, 1)
    end
  end

  function STRAND.draw(st, pen, slot)
    local b, now = pen.box, game.time()
    local dt = G.clamp(now - (st.drawn or now), 0, 0.1)
    st.drawn = now
    st.host = not (PARTY.S and st.live and G.MP.role == "client")
    budget = 3
    if not st.opened then st.opened = true; if solid then K3D.tidy(0.5) end end
    light()
    if st.mode == "duel" then
      PARTY.DUEL.draw(st, pen, now)
      return
    end
    local list, free = layout(st, b, slot)
    for _, q in ipairs(list) do
      if solid then drawLane(st, q.i, q, dt, now, q.h < 150) else drawFlat(st, q.i, q, dt, now) end
    end
    if not st.live then return end
    for _, q in ipairs(list) do plate(st, q) end
    if free then ranks(st, free) end
    band(st, b)
    if PARTY.practising() then KIT.panel(b.x, b.y + 312, b.w, b.h - 312, 0, KIT.INK, 190) end      -- fuer die Hilfezeile aus guide.lua
    if st.warm > 0 then
      KIT.title(b.x + b.w / 2, b.y + 120, tostring(math.ceil(st.warm)), 54, KIT.YELLOW, KIT.INK, 0.5)
      KIT.title(b.x + b.w / 2, b.y + 182, "Die Zahl sagt, wie viele Minen rundherum liegen.", 10, KIT.WHITE, KIT.INK, 0.5)
    elseif st.t < 0.8 and st.mode == "play" then KIT.title(b.x + b.w / 2, b.y + 120, "Los!", 54, KIT.YELLOW, KIT.INK, 0.5) end
  end
end
