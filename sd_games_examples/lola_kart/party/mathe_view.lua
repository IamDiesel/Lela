-- Lola-Kart 3D · Pfotenparty: 3D-Bild zum Mathrunner (Regeln und gemalte Ansicht: game_mathe.lua)
--
-- Schulweg aus Rechenpapier, Zaun aus Buntstiften, Rechentore aus Pappe. Am Ende sitzt der Kater vor der Katzenklappe der
-- Katzenschule. Gilt nur, wenn die Karts als 3D-Modelle laufen (Schalter "Karts"); sonst bleibt die gemalte Bahn.
-- Alles hier liest nur den Spielstand. Zahlen und Anzeige sind geschrieben statt gebaut, damit sie auch klein scharf bleiben.
--
-- Raum: x nach rechts, Boden y = 0, gelaufen wird nach +z, LEN Meter je Sekunde normalen Laufens.
return function(G)
  local PARTY, KIT, K, M3, K3D = G.PARTY, G.KIT, G.K3KIT, G.M3, G.K3D
  local MATHE, T = PARTY.MATHE, PARTY.STRAND.tools
  if not T.solid then return end
  local sin, cos, pi, abs, min, max, floor = math.sin, math.cos, math.pi, math.abs, math.min, math.max, math.floor
  local rgb, swing, put = gfx.rgb, T.swing, T.put
  local LEN, LANE, HALF, TILE = 4, 1.25, 2.65, 6        -- Meter je Sekunde, Spur, halbe Wegbreite, Laenge eines Wegstuecks
  local SEE = 30                                        -- so weit reicht der Blick
  local WHITE, INK = rgb(255, 255, 255), rgb(27, 31, 68)
  local PAPER, LINE, MARGIN = rgb(250, 249, 240), rgb(168, 202, 232), rgb(232, 92, 104)
  local GRASS, GRASS2, WOOD, TIP = rgb(126, 196, 96), rgb(110, 181, 84), rgb(240, 208, 160), rgb(64, 60, 70)
  local SKY, HILL, CLOUD = rgb(142, 208, 245), rgb(150, 208, 120), rgb(236, 248, 253)
  local FISH, KIBBLE = rgb(250, 150, 110), rgb(160, 112, 72)
  local PENCIL = { rgb(228, 62, 72), rgb(255, 196, 46), rgb(52, 140, 226), rgb(56, 178, 92), rgb(240, 120, 40), rgb(160, 92, 206) }
  local BOARD = { ["+"] = { rgb(47, 180, 87), rgb(30, 132, 62) }, ["x"] = { rgb(44, 118, 214), rgb(28, 82, 158) },
                  ["-"] = { rgb(214, 58, 66), rgb(156, 36, 46) }, [":"] = { rgb(238, 128, 36), rgb(180, 88, 18) } }
  local SIGN = { ["+"] = "+", ["-"] = "-", ["x"] = "×", [":"] = ":" }

  -- ===== Modelle =====

  local MAKE, flat = {}, T.flat
  local function pencil(m, x, z, h, r, col)
    m:prism(6, x, z, 0, r, h, r, col)
    m:prism(6, x, z, h, r, h + r * 1.7, r * 0.38, WOOD); m:prism(6, x, z, h + r * 1.7, r * 0.38, h + r * 2.6, 0, col)
  end

  --- Ein Stueck Weg samt Wiese und Zaun; kind = 0..2 wechselt, was daneben steht
  function MAKE.cweg(kind)
    local m = M3.newMesh()
    for s = -1, 1, 2 do
      local a, b = s * HALF, s * 22
      flat(m, min(a, b), 0, max(a, b), TILE / 2, -0.03, GRASS); flat(m, min(a, b), TILE / 2, max(a, b), TILE, -0.03, GRASS2)
      for i = 0, 7 do pencil(m, s * (HALF + 0.32), 0.35 + i * 0.75, 0.52 + (i * 5 + kind * 3) % 4 * 0.07, 0.15, PENCIL[(i * 2 + kind * 2 + (s > 0 and 3 or 0)) % 6 + 1]) end
      m:box(s * (HALF + 0.32) - 0.05, 0.30, 0, s * (HALF + 0.32) + 0.05, 0.40, TILE, WOOD)
    end
    flat(m, -HALF, 0, HALF, TILE, 0, PAPER)
    for i = -5, 5 do flat(m, i * 0.5 - 0.02, 0, i * 0.5 + 0.02, TILE, 0.02, LINE) end
    for i = 0, 11 do flat(m, -HALF, i * 0.5 - 0.02, HALF, i * 0.5 + 0.02, 0.02, LINE) end
    flat(m, -0.045, 0, 0.045, TILE, 0.03, MARGIN)
    if kind == 0 then                                    -- Rechenschieber
      local x = -5.3
      m:box(x - 1.2, 0, 2.9, x - 1.05, 2.1, 3.1, PENCIL[1]); m:box(x + 1.05, 0, 2.9, x + 1.2, 2.1, 3.1, PENCIL[1]); m:box(x - 1.2, 2.0, 2.9, x + 1.2, 2.15, 3.1, PENCIL[1])
      for r = 0, 2 do
        m:box(x - 1.05, 0.5 + r * 0.55, 2.97, x + 1.05, 0.54 + r * 0.55, 3.03, TIP)
        for i = 0, 5 do m:ball(x - 0.85 + i * 0.27 + (i > 2 + r % 2 and 0.3 or 0), 0.52 + r * 0.55, 3, 0.15, 7, 5, PENCIL[r + 2]) end
      end
      m:ball(6.2, 0.55, 4, 0.55, 10, 7, PENCIL[6])
    elseif kind == 1 then                                -- Apfelbaum und Radiergummi
      m:prism(7, 5.4, 2.4, 0, 0.22, 1.5, 0.17, KIBBLE); m:ball(5.4, 2.3, 2.4, 1.15, 9, 6, rgb(70, 156, 78))
      for i = 0, 4 do m:ball(5.4 + cos(i * 2.2) * 0.85, 2.1 + sin(i * 1.7) * 0.5, 1.55, 0.14, 6, 4, PENCIL[1]) end
      m:box(-5.6, 0, 4, -4.4, 0.5, 4.7, PENCIL[3]); m:box(-4.4, 0, 4, -3.9, 0.5, 4.7, rgb(244, 150, 170))
    else                                                 -- Bausteine und Wollknaeuel
      for i, q in ipairs({ { 4.6, 0 }, { 5.5, 0 }, { 5.05, 0.8 } }) do m:box(q[1] - 0.4, q[2], 2.6, q[1] + 0.4, q[2] + 0.8, 3.4, PENCIL[i + 1], PENCIL[i + 2]) end
      m:prism(7, -5.6, 3.4, 0, 0.2, 1.3, 0.16, KIBBLE); m:ball(-5.6, 2.1, 3.4, 1.0, 9, 6, rgb(70, 156, 78)); m:ball(-5.0, 1.7, 3.0, 0.6, 8, 5, rgb(88, 172, 90))
    end
    return m
  end
  function MAKE.cberge()
    local m = M3.newMesh()
    for i, q in ipairs({ { -24, 9 }, { -11, 6 }, { 3, 8 }, { 15, 6 }, { 27, 9 } }) do m:ball(q[1], -q[2] * 0.45, 0, q[2], 14, 6, i % 2 == 0 and HILL or rgb(134, 196, 108), 0.85, 0.3) end
    return m
  end

  --- Rechentor: Papptafel an zwei Bleistiften
  function MAKE.ctor(sign)
    local m, c = M3.newMesh(), BOARD[sign]
    for s = -1, 1, 2 do pencil(m, s * 1.08, 0, 2.78, 0.085, c[1]) end
    m:box(-1.02, 1.52, -0.05, 1.02, 2.72, 0.05, WHITE); m:box(-0.95, 1.59, -0.08, 0.95, 2.65, -0.04, c[1])
    m:box(-0.95, 1.59, -0.09, 0.95, 1.69, -0.05, c[2])
    return m
  end

  --- Katzenschule: Wand mit Dach und Loch fuer die Klappe
  function MAKE.cschule()
    local m = M3.newMesh()
    local wall, roof, frame = rgb(250, 226, 178), rgb(206, 78, 70), rgb(150, 98, 58)
    m:box(-3.6, 0, 0, -1.0, 3.0, 2.4, wall); m:box(1.0, 0, 0, 3.6, 3.0, 2.4, wall); m:box(-1.0, 2.0, 0, 1.0, 3.0, 2.4, wall)
    flat(m, -1.0, 0, 1.0, 2.4, 0.01, rgb(92, 66, 60)); m:box(-1.0, 0, 2.2, 1.0, 2.0, 2.3, rgb(255, 214, 120))
    for s = -1, 1, 2 do
      m:box(s * 1.07 - 0.1, 0, -0.08, s * 1.07 + 0.1, 2.1, 0.04, frame)
      m:box(s * 2.3 - 0.62, 0.95, -0.06, s * 2.3 + 0.62, 2.15, 0.02, WHITE); m:box(s * 2.3 - 0.52, 1.05, -0.09, s * 2.3 + 0.52, 2.05, -0.02, rgb(122, 196, 236))
      m:box(s * 2.3 - 0.04, 1.05, -0.11, s * 2.3 + 0.04, 2.05, -0.04, WHITE)
    end
    m:box(-1.17, 2.0, -0.08, 1.17, 2.18, 0.04, frame)
    for i = 0, 5 do m:box(-3.95 + i * 0.5, 3.0 + i * 0.27, -0.25, 3.95 - i * 0.5, 3.28 + i * 0.27, 2.6, i % 2 == 0 and roof or rgb(184, 62, 58)) end
    for s = -1, 1, 2 do m:prism(4, s * 1.25, 1, 4.5, 0.75, 5.5, 0, roof); m:prism(4, s * 1.25, 0.62, 4.6, 0.38, 5.15, 0, rgb(255, 170, 170)) end      -- Ohren
    return m
  end
  --- Katzenklappe, haengt oben und schwingt nach innen
  function MAKE.cklappe()
    local m = M3.newMesh()
    m:box(-0.96, -1.96, 0, 0.96, 0, 0.07, PENCIL[3]); m:box(-0.78, -1.76, -0.02, 0.78, -0.2, 0.03, rgb(110, 176, 240))
    K.paw(m, 0, -0.95, -0.04, { 0, 0, -1 }, 0.42, WHITE)
    return m
  end
  --- Bauch des Katers, waechst beim Futtern
  function MAKE.cbauch()
    local m = M3.newMesh()
    m:ball(0, 0, 0, 0.5, 14, 9, rgb(244, 138, 42), 0.92, 0.85); m:ball(0, -0.01, -0.13, 0.42, 14, 9, rgb(255, 236, 206), 0.9, 0.80)
    return m
  end
  --- Leckerli-Sack, liegt auf dem Ruecken
  function MAKE.csack()
    local m, c = M3.newMesh(), rgb(206, 160, 100)
    m:ball(0, 0, 0, 0.42, 12, 8, c, 1.05, 0.85); m:prism(9, 0, 0, 0.36, 0.13, 0.46, 0.11, PENCIL[1]); m:prism(9, 0, 0, 0.46, 0.11, 0.62, 0.22, c)
    K.paw(m, 0, -0.02, -0.365, { 0, 0, -1 }, 0.19, rgb(128, 84, 44))
    return m
  end
  --- Fisch-Leckerli
  function MAKE.cfisch()
    local m = M3.newMesh()
    m:ball(0, 0, 0, 0.13, 9, 6, FISH, 0.72, 0.5); m:prism(3, 0.17, 0, -0.03, 0.10, 0.03, 0.10, FISH); m:ball(-0.06, 0.03, -0.05, 0.02, 5, 4, INK)
    return m
  end
  function MAKE.cbrocken() local m = M3.newMesh(); m:box(-0.05, -0.05, -0.05, 0.05, 0.05, 0.05, KIBBLE, rgb(186, 138, 92)); return m end
  function MAKE.cnapf()
    local m = M3.newMesh()
    m:prism(14, 0, 0, 0, 0.42, 0.26, 0.34, PENCIL[3], KIBBLE); m:ball(0, 0.24, 0, 0.28, 10, 5, KIBBLE, 0.5)
    return m
  end
  for name, f in pairs(MAKE) do T.MAKE[name] = f end

  -- ===== Haltungen =====

  local P = T.poses
  function P.jog(_, now, n, o, hand, leg)               -- laeuft, die Pfoten pumpen mit
    local p = now * 17
    o.cheer = 0.3
    for s = -1, 1, 2 do leg(s, cos(p) * s * 0.95, max(0, sin(p) * s) * 0.12); hand(s, 0.42, n - 0.24, 0.10 - cos(p) * s * 0.30) end
    return abs(sin(p)) * 0.09, 0.16, 0, 0
  end
  function P.feed(_, now, n, o, hand)                   -- wirft Leckerlis
    o.cheer = 0.5
    for s = -1, 1, 2 do hand(s, 0.30, n + 0.05 + sin(now * 15 + s * 1.6) * 0.28, 0.40) end
    return abs(sin(now * 7)) * 0.03, 0.04, 0, 0
  end
  function P.tap(_, now, n, o, hand, leg)               -- wartet ungeduldig, wippt mit dem Fuss
    for s = -1, 1, 2 do hand(s, 0.36, n - 0.42, 0.06) end
    leg(1, -0.35 - 0.25 * max(0, sin(now * 14)), 0.02); o.scare, o.tilt = 0.3, 0.10
    return 0, -0.02, 0, 0
  end
  local function sit(leg) for s = -1, 1, 2 do leg(s, -1.40, 0.04) end return -0.27 end
  function P.beg(_, now, n, o, hand, leg)               -- wartet hungrig, Pfoten auf dem Bauch
    for s = -1, 1, 2 do hand(s, 0.26, n - 0.34 + sin(now * 4) * 0.03, 0.46) end
    o.nod = -0.1
    return sit(leg), -0.04, 0, 0
  end
  function P.gulp(_, now, n, o, hand, leg)              -- schaufelt mit beiden Pfoten
    for s = -1, 1, 2 do local u = sin(now * 24 + s * 1.57); hand(s, 0.16 + 0.10 * (1 - u), n - 0.06 + u * 0.14, 0.50) end
    o.cheer, o.nod = 0.8, sin(now * 24) * 0.08
    return sit(leg), 0.02, 0, 0
  end
  function P.crunch(_, now, n, o, hand, leg)            -- kaut lustlos Trockenfutter
    local u = sin(now * 9)
    hand(1, 0.16, n - 0.10 + max(0, u) * 0.12, 0.62); hand(-1, 0.52, n - 0.20, 0.34)
    o.scare, o.look, o.nod = 0.25, sin(now * 1.6) * 0.25, 0.10 + 0.06 * sin(now * 18)
    return sit(leg), 0.06, 0, 0
  end
  function P.full(_, now, n, o, hand, leg)              -- pappsatt, kippt zur Seite und klopft sich auf den Bauch
    o.cheer = 1
    for s = -1, 1, 2 do hand(s, 0.50, n - 0.16 + max(0, sin(now * 10 + s * 1.57)) * 0.10, 0.52) end
    return sit(leg), -0.22, 0, 0
  end

  -- ===== Bild =====

  local GUARD = { p = { { drv = 1 } } }
  for d, drv in ipairs(G.DRIVERS) do if drv.id == "orange" then GUARD.p[1].drv = d end end

  local function at2D(pen, x, y, z)
    local sx, sy, k = T.project(x, y, z)
    if sx then return (sx - pen.box.x) / pen.k + pen.left, (sy - pen.box.y) / pen.k + pen.top, k / pen.k end
  end

  --- pen: Stift des Kastens, b: der Kasten selbst
  function MATHE.draw3D(st, pen, i, c)
    local p, b, now = st.p[i], pen.box, game.time()
    local dt = min(0.1, now - (p.seenAt or now))
    p.seenAt = now
    T.beginFrame()
    local small = b.h < 180
    local home, me = MATHE.HOME * LEN, p.z * LEN
    local arrived = MATHE.arrived(p)
    p.near = (p.near or 0) + ((arrived and 1 or 0) - (p.near or 0)) * min(1, dt * 7)
    if p.doneAt then p.gone = (p.gone or 0) + dt end
    local a, gone = p.near, p.timedOut and 0 or p.gone or 0

    -- Kamera: im Lauf dicht dahinter, beim Futtern tiefer und mit beiden im Bild
    T.aimCamera(b, p.lane * LANE * 0.35 * (1 - a), 1.30 - a * 0.12, me + 1.5 - a * 0.2, 0.27 - a * 0.10, 6.5 - a * 0.9)
    local _, low = at2D(pen, 0, 0, me + SEE)              -- darunter liegt ueberall Wiese
    pen.round(pen.left, pen.top, pen.right - pen.left, max(0, min(pen.bottom, (low or pen.bottom) + 6) - pen.top), 0, SKY)
    for n = 0, 4 do
      local x = pen.left + (n * 57 + 9 - me * 0.15) % (pen.right - pen.left + 30) - 26
      pen.round(x, 9 + n % 3 * 7, 24, 6, 3, CLOUD); pen.round(x + 6, 6 + n % 3 * 7, 11, 8, 4, CLOUD)
    end

    put("cberge", nil, 0, 0, max(me, 0) + 46)
    for n = floor((me - 5) / TILE), floor((me + SEE) / TILE) do put("cweg", n % 3, 0, 0, n * TILE) end
    for n = p.passed + 1, MATHE.ROUNDS do
      local z = MATHE.gateAt(n) * LEN
      if z - me < SEE then for e = 1, 2 do put("ctor", st.tasks[n][e].sign, (e == 1 and -1 or 1) * LANE, 0, z) end end
    end

    local gz = home + 2.5                                -- der Kater, dahinter die Schule
    local first, rest = MATHE.meal(st, p)
    if gz - me < SEE + 6 then
      put("cschule", nil, 0, 0, gz + 1.0)
      put("cklappe", nil, 0, 2.0, gz + 1.02, 0, 1, -swing(gone, 0, 0.25) * 1.5 + sin(now * 2) * 0.02)
      local roll = swing(gone, 0, 0.3)
      local pose = p.doneAt and "full" or p.eat <= 0 and "beg" or rest and "crunch" or "gulp"
      local gx = roll * 1.55
      T.cat(GUARD, 1, pose, now, now, gx, 0, gz, pi, 1.02, small)
      local fat = 0.62 + (p.eat > 0 and 0.62 * MATHE.belly(st, p) or 0)
      put("cbauch", nil, gx, 0.46 + fat * 0.06, gz - 0.26 - fat * 0.10, 0, fat * (1 + abs(sin(now * (p.eat > 0 and not p.doneAt and 12 or 3))) * 0.03))
      put("cnapf", nil, -1.35, 0, gz - 0.35)
    end

    -- Laeufer mit Sack
    local x, z, hop = p.lane * LANE, me, 0
    if arrived then x, z = p.lane * (LANE + 0.1), me + 0.2 * a end
    local pose, yaw, gaze = "jog", (p.side - p.lane) * 0.6 - p.lane * 0.16, -p.lane * (0.75 + 0.1 * sin(now * 3))
    if arrived then pose, yaw, gaze = rest and "tap" or "feed", -p.lane * 0.75, nil end
    if gone > 0 then                                     -- am Kater vorbei durch die Klappe
      local e = swing(gone, 0, 0.5)
      pose, yaw, x, z, gaze = "jog", -p.lane * 0.3 * (1 - e), x * (1 - e), z + (gz + 2 - z) * e, nil
    end
    p.yaw = (p.yaw or yaw) + (yaw - (p.yaw or yaw)) * min(1, dt * 14)
    local share = min(1, p.n / max(1, st.best))
    if p.eat > 0 then share = share * (1 - first) end
    local done3D = T.cat(st, i, pose, now, now, x, hop, z, p.yaw, 0.80, small, gaze)
    if share > 0.01 and gone == 0 then
      local s = (0.50 + 0.62 * share ^ 0.6 + p.pop * 0.10) * (G.DRIVERS[p.drv].id == "dobby" and 0.62 or 1)      -- Dobby ist klein, der Sack verdeckte ihn
      put("csack", nil, x - sin(p.yaw) * 0.38, 0.62 + abs(sin(now * 17)) * (arrived and 0 or 0.09), z - cos(p.yaw) * 0.38, p.yaw, s, 0, sin(now * 17) * (arrived and 0 or 0.05))
    end
    if p.eat > 0 and not p.doneAt then
      for k = 1, 6 do
        local f = (now * (rest and 1.1 or 3) + k / 6) % 1
        local sx, sy, sz, name = x, 1.05, z + 0.3, "cfisch"
        if rest then sx, sy, sz, name = -1.35, 0.3, gz - 0.35, "cbrocken" end
        if not rest or k < 4 then put(name, nil, sx + (0 - sx) * f, sy + (1.10 - sy) * f + sin(f * pi) * (rest and 0.5 or 0.7), sz + (gz - 0.42 - sz) * f, now * 5 + k, rest and 1.2 or 1.1, now * 4) end
      end
    end

    T.scene(b, false)
    if G.state ~= "party" and G.use3d then M3.applySun(G.TRACKS[G.trackIdx]) end      -- die Strecke behaelt ihr Licht

    if not done3D then local hx, hy, k = at2D(pen, x, 0.9, z); if hx then pen.head(p.drv, hx, hy, k * 1.0) end end
    -- Zahlen nur auf dem naechsten Paar: Dahinter laegen sie uebereinander. Immer gross genug zum Lesen.
    local task = st.tasks[p.passed + 1]
    if task then
      for e = 1, 2 do
        local hx, hy, k = at2D(pen, (e == 1 and -1 or 1) * LANE, 2.14, MATHE.gateAt(p.passed + 1) * LEN - 0.08)
        local h = k and max(k * 0.86, 9) or 0
        if not (r3d.gpu and r3d.gpu() == "") then h = 1.02 ^ floor(math.log(h + 0.01, 1.02)) end      -- in kleinen Stufen: Jede neue Schriftgroesse muss erst gerechnet werden
        if k and hx - h > pen.left and hx + h < pen.right and hy - h / 2 > pen.top then pen.title(hx, hy - h / 2, SIGN[task[e].sign] .. task[e].n, h, WHITE, INK, 0.5, true) end
      end
    end
    -- durchs Tor gelaufen: Papierschnipsel und der Gewinn
    if p.pop > 0 and p.gain then
      local u, hue = 1 - p.pop, p.gain > 0 and KIT.YELLOW or rgb(214, 58, 66)
      for n = 1, 14 do
        local hx, hy, k = at2D(pen, x + sin(n * 2.4) * (0.4 + u * 1.6), 1.5 + cos(n * 1.7) * 0.6 + u * 0.9 - u * u * 1.8, z + 0.4)
        if hx then pen.dot(hx, hy, k * 0.06, n % 2 == 0 and hue or WHITE, floor(255 * p.pop)) end
      end
      local hx, hy = at2D(pen, x, 1.75 + u * 0.5, z)
      if hx and p.gain ~= 0 then pen.title(hx, hy - 4, (p.gain > 0 and "+" or "") .. p.gain, 9, p.gain > 0 and c.yellow or c.white, p.gain > 0 and c.ink or c.red, 0.5) end
    end
  end
end
