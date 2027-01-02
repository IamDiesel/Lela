-- Lola-Kart 3D · Pfotenparty: Bild zu "Wo ist die Maus?" (Regeln: game_huetchen.lua)
--
-- Hinterhof am Abend: Die orange Katze mischt mit Zylinder auf ihrem Filztisch, alle Spieler sitzen davor. Ein Bild fuer alle,
-- auch am Fernseher. Die Buchstaben stehen erst nach dem Mischen vor den Kartons. Wer schon getippt hat, sieht man, worauf erst
-- beim Aufdecken; nur wer allein am Geraet sitzt, sieht seinen eigenen Tipp gleich.
-- Alles hier liest nur den Spielstand. Ohne r3d.scene und auf dem Tab5 ist dieselbe Szene gemalt (sceneFlat).
--
-- Raum: x nach rechts, Boden y = 0, Tischplatte y = TOP, die Kamera schaut nach +z. Spieler bei z < 0, die orange Katze bei z > 0.
return function(G)
  local PARTY, KIT, K, M3 = G.PARTY, G.KIT, G.K3KIT, G.M3
  local MOUSE, T = PARTY.MOUSE, PARTY.STRAND.tools
  local sin, cos, pi, abs, min, max, floor = math.sin, math.cos, math.pi, math.abs, math.min, math.max, math.floor
  local rgb, swing, slotX, N = gfx.rgb, T.swing, MOUSE.slotX, MOUSE.N
  local TOP, SIDE, TALL = 1.0, 0.74, 0.78               -- Tischhoehe, Breite und Hoehe eines Kartons
  local AIM_Y, AIM_Z, TILT, WIDE, HIGH = 1.35, -0.55, 0.50, 7.9, 5.5      -- Kamera: Blickpunkt, Neigung, was mindestens ins Bild muss
  local WHITE, INK, YELLOW = rgb(255, 255, 255), rgb(27, 31, 68), rgb(255, 210, 31)
  local CARD, CARD2, TAPE, BROWN, INSIDE = rgb(201, 141, 78), rgb(215, 156, 92), rgb(233, 207, 159), rgb(91, 52, 23), rgb(107, 67, 32)
  local FELT, WOOD, DARK, WALL = rgb(31, 138, 104), rgb(143, 95, 52), rgb(110, 69, 38), rgb(93, 47, 69)
  local BRICK = { rgb(161, 79, 94), rgb(150, 72, 87), rgb(173, 90, 102) }
  local GROUND, STONE = rgb(59, 68, 104), { rgb(86, 96, 138), rgb(77, 87, 128), rgb(95, 106, 151) }
  local FUR, TOY, TOY2, PINK, GOLD = rgb(170, 178, 200), rgb(226, 44, 52), rgb(255, 214, 40), rgb(255, 159, 181), rgb(255, 201, 58)
  local BULB = { rgb(255, 214, 107), rgb(255, 143, 191), rgb(143, 224, 255), rgb(169, 240, 160) }

  -- ===== Modelle =====

  local MAKE = {}
  --- Flaeche aus vier Punkten, (cx, cy, cz) liegt dahinter
  local function quad(m, cx, cy, cz, col, ...)
    local id = {}
    for i, p in ipairs({ ... }) do id[i] = m:vert(p[1], p[2], p[3]) end
    m:face(cx, cy, cz, col, id[1], id[2], id[3], id[4])
  end
  --- Rechteck an der Wand, Vorderseite zur Kamera
  local function wall(m, x0, y0, x1, y1, z, col) quad(m, x0, y0, z + 9, col, { x0, y0, z }, { x1, y0, z }, { x1, y1, z }, { x0, y1, z }) end

  --- Umgedrehter Karton. Ursprung hinten unten, damit er beim Aufdecken nach hinten kippt.
  function MAKE.mkarton()
    local m, h, t = M3.newMesh(), SIDE / 2, 0.03
    for i = 0, 3 do
      local a = i * pi / 2
      local nx, nz = sin(a), cos(a)
      local function at(u, y, d) return { nx * d + nz * u, y, nz * d - nx * u - h } end
      quad(m, 0, TALL / 2, -h, i % 2 == 0 and CARD or rgb(184, 123, 62), at(-h, 0, h), at(h, 0, h), at(h, TALL, h), at(-h, TALL, h))
      quad(m, nx * 9, TALL / 2, nz * 9 - h, INSIDE, at(-h, 0, h - t), at(h, 0, h - t), at(h, TALL - t, h - t), at(-h, TALL - t, h - t))
      quad(m, 0, 9, -h, BROWN, at(-h, 0, h), at(h, 0, h), at(h - t, 0, h - t), at(t - h, 0, h - t))
      if i % 2 == 0 then quad(m, 0, TALL / 2, -h, TAPE, at(-0.07, TALL - 0.17, h + 0.006), at(0.07, TALL - 0.17, h + 0.006), at(0.07, TALL, h + 0.006), at(-0.07, TALL, h + 0.006)) end
      K.paw(m, nx * (h + 0.004), TALL * 0.44, nz * (h + 0.004) - h, { nx, 0, nz }, 0.20, BROWN)
    end
    quad(m, 0, 0, -h, CARD2, { -h, TALL, 0 }, { h, TALL, 0 }, { h, TALL, -SIDE }, { -h, TALL, -SIDE })
    quad(m, 0, 9, -h, INSIDE, { -h, TALL - t, 0 }, { h, TALL - t, 0 }, { h, TALL - t, -SIDE }, { -h, TALL - t, -SIDE })
    quad(m, 0, 0, -h, TAPE, { -0.07, TALL + 0.006, 0 }, { 0.07, TALL + 0.006, 0 }, { 0.07, TALL + 0.006, -SIDE }, { -0.07, TALL + 0.006, -SIDE })
    return m
  end

  --- Maus, Blick nach +z
  function MAKE.mmaus()
    local m, fur = M3.newMesh(), FUR
    m:ball(0, 0.15, 0, 0.16, 12, 7, fur, 0.9, 1.3); m:ball(0, 0.23, 0.19, 0.12, 11, 7, fur, 0.92, 1.05); m:ball(0, 0.23, 0.32, 0.027, 6, 4, rgb(255, 111, 145))
    for s = -1, 1, 2 do
      m:ball(s * 0.11, 0.36, 0.16, 0.09, 10, 6, fur, 1, 0.35); m:ball(s * 0.11, 0.36, 0.18, 0.06, 9, 5, PINK, 1, 0.4)
      m:ball(s * 0.05, 0.265, 0.29, 0.022, 6, 4, K.INK); m:ball(s * 0.09, 0.02, 0.12, 0.04, 6, 4, PINK, 0.6, 1.3)
    end
    K.tube(m, { { 0, 0.10, -0.18, 0.022 }, { 0.05, 0.05, -0.32, 0.02 }, { -0.06, 0.05, -0.44, 0.018 }, { 0.04, 0.09, -0.56, 0.012 } }, 6, PINK, PINK, PINK)
    return m
  end
  --- Spielzeugmaus: eckige Blechkiste auf Raedern, rot-gelb gestreift. Sie soll auf den ersten Blick falsch aussehen.
  function MAKE.mspielmaus()
    local m = M3.newMesh()
    for i = 0, 4 do local z = -0.26 + i * 0.104; m:box(-0.17, 0.10, z, 0.17, 0.36, z + 0.104, i % 2 == 0 and TOY or TOY2) end
    m:box(-0.12, 0.13, 0.26, 0.12, 0.32, 0.42, TOY); m:ball(0, 0.22, 0.45, 0.05, 7, 5, K.INK)
    for s = -1, 1, 2 do
      m:box(s * 0.13 - 0.07, 0.36, 0.13, s * 0.13 + 0.07, 0.53, 0.17, TOY2)
      K.disc(m, s * 0.07, 0.30, 0.425, { 0, 0, 1 }, 0.055, 0.055, WHITE, 9); K.disc(m, s * 0.07, 0.30, 0.43, { 0, 0, 1 }, 0.025, 0.025, K.INK, 7)
      for _, z in ipairs({ -0.16, 0.18 }) do
        K.disc(m, s * 0.20, 0.10, z, { s, 0, 0.001 }, 0.11, 0.11, K.INK, 12); K.disc(m, s * 0.205, 0.10, z, { s, 0, 0.001 }, 0.05, 0.05, TOY2, 8)
      end
    end
    K.tube(m, { { 0, 0.16, -0.26, 0.018 }, { 0, 0.12, -0.50, 0.018 } }, 5, WHITE, WHITE, WHITE); m:ball(0, 0.12, -0.53, 0.05, 7, 5, TOY2)
    return m
  end
  --- Ihr Aufziehschluessel, dreht sich
  function MAKE.mschluessel()
    local m = M3.newMesh()
    m:prism(7, 0, 0, 0, 0.03, 0.20, 0.03, GOLD)
    for s = -1, 1, 2 do m:ball(s * 0.12, 0.27, 0, 0.115, 11, 7, GOLD, 1, 0.3); m:ball(s * 0.12, 0.27, 0, 0.05, 7, 5, K.INK, 1, 0.8) end
    return m
  end

  function MAKE.mzylinder()
    local m, d = M3.newMesh(), rgb(40, 45, 92)
    m:prism(18, 0, 0, 0, 0.56, 0.05, 0.56, INK, d, INK); m:prism(18, 0, 0, 0.05, 0.305, 0.15, 0.312, rgb(240, 74, 155)); m:prism(18, 0, 0, 0.15, 0.312, 0.50, 0.35, INK, d)
    return m
  end
  function MAKE.mfluegel(s)
    local m = M3.newMesh()
    for _, q in ipairs({ { 0.14, 0.07, 0.13, 3 }, { 0.10, -0.10, 0.09, 2 } }) do
      for up = -1, 1, 2 do K.disc(m, s * q[1], 0, q[2], { 0, up, 0.001 }, q[3], q[3], BULB[q[4]], 10) end
    end
    return m
  end

  -- Blockschrift fuer die Zettel, je Zeichen Linienzuege, x 0..1, y 0..1
  local GLYPH = {
    ["1"] = { { 0.2, 0.75, 0.55, 1, 0.55, 0 } }, ["0"] = { { 0, 0, 0, 1, 0.8, 1, 0.8, 0, 0, 0 } }, ["%"] = { { 0, 0, 0.9, 1 }, { 0, 0.95, 0.2, 0.95 }, { 0.7, 0.05, 0.9, 0.05 } },
    E = { { 0.8, 1, 0, 1, 0, 0, 0.8, 0 }, { 0, 0.5, 0.6, 0.5 } }, H = { { 0, 0, 0, 1 }, { 0.8, 0, 0.8, 1 }, { 0, 0.5, 0.8, 0.5 } }, R = { { 0, 0, 0, 1, 0.75, 1, 0.75, 0.5, 0, 0.5 }, { 0.35, 0.5, 0.8, 0 } },
    L = { { 0, 1, 0, 0, 0.7, 0 } }, I = { { 0.4, 0, 0.4, 1 } }, C = { { 0.8, 1, 0, 1, 0, 0, 0.8, 0 } }, G = { { 0.8, 1, 0, 1, 0, 0, 0.8, 0, 0.8, 0.5, 0.45, 0.5 } },
    S = { { 0.8, 1, 0, 1, 0, 0.5, 0.8, 0.5, 0.8, 0, 0, 0 } }, U = { { 0, 1, 0, 0, 0.8, 0, 0.8, 1 } }, T = { { 0, 1, 0.8, 1 }, { 0.4, 1, 0.4, 0 } },
  }
  local function write(m, txt, x, y, h, z, col)
    local w, t = h * 0.72, h * 0.085
    x = x - (#txt * w * 1.28 - w * 0.28) / 2
    for i = 1, #txt do
      for _, s in ipairs(GLYPH[txt:sub(i, i)] or {}) do
        for q = 1, #s - 3, 2 do
          local ax, ay, bx, by = x + s[q] * w, y + s[q + 1] * h, x + s[q + 2] * w, y + s[q + 3] * h
          local l = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
          local dx, dy = (bx - ax) / l * t, (by - ay) / l * t
          ax, ay, bx, by = ax - dx, ay - dy, bx + dx, by + dy
          quad(m, ax, ay, z + 9, col, { ax - dy, ay + dx, z }, { ax + dy, ay - dx, z }, { bx + dy, by - dx, z }, { bx - dy, by + dx, z })
        end
      end
      x = x + w * 1.28
    end
  end

  --- Alles, was still steht: Pflaster, Ziegelwand, Fenster, Zettel, Tonnen, Kartonstapel, Lichterkette, Tisch
  function MAKE.mhof()
    local m, r = M3.newMesh(), PARTY.rng(4711)
    local cream, paper = rgb(243, 227, 200), rgb(255, 233, 168)
    T.flat(m, -16, -9, 16, 5.2, -0.01, GROUND)
    for row = -7, 5 do
      for q = -9, 9 do K.disc(m, (q + row % 2 * 0.5) * 1.12, 0, row * 0.92, { 0, 1, 0.001 }, 0.50, 0.38, STONE[r(1, 3)], 9) end
    end
    wall(m, -16, 0, 16, 9, 5.25, WALL)
    for row = 0, 15 do
      for q = -9, 8 do local x, y = (q + row % 2 * 0.5) * 1.1, row * 0.44; wall(m, x + 0.03, y + 0.03, x + 1.07, y + 0.41, 5.2, BRICK[r(1, 3)]) end
    end
    for _, x in ipairs({ -6.9, 6.9 }) do
      m:box(x - 0.95, 4.2, 5.1, x + 0.95, 6.6, 5.2, cream); wall(m, x - 0.8, 4.35, x + 0.8, 6.45, 5.09, rgb(255, 214, 107)); wall(m, x - 0.04, 4.35, x + 0.04, 6.45, 5.08, cream)
    end
    m:box(-5.05, 1.40, 5.10, -3.15, 2.70, 5.18, paper); write(m, "100 %", -4.1, 2.12, 0.34, 5.08, INK); write(m, "EHRLICH", -4.1, 1.62, 0.26, 5.08, INK)
    m:box(3.25, 1.20, 5.10, 4.75, 2.80, 5.18, cream); write(m, "GESUCHT", 4.0, 2.42, 0.22, 5.08, BROWN)
    local o, d = rgb(244, 138, 42), rgb(196, 94, 20)                       -- der Gesuchte
    K.disc(m, 4.0, 1.74, 5.07, { 0, 0, -1 }, 0.40, 0.36, o, 16)
    for s = -1, 1, 2 do
      quad(m, 4, 1.7, 14, o, { 4 + s * 0.38, 1.82, 5.07 }, { 4 + s * 0.36, 2.28, 5.07 }, { 4 + s * 0.08, 2.06, 5.07 })
      K.disc(m, 4 + s * 0.15, 1.78, 5.05, { 0, 0, -1 }, 0.07, 0.07, WHITE, 8); K.disc(m, 4 + s * 0.14, 1.77, 5.04, { 0, 0, -1 }, 0.04, 0.05, K.INK, 7)
      quad(m, 4, 1.7, 14, K.INK, { 4 + s * 0.04, 1.83, 5.03 }, { 4 + s * 0.24, 1.92, 5.03 }, { 4 + s * 0.24, 1.97, 5.03 }, { 4 + s * 0.04, 1.88, 5.03 })
    end
    for i = -1, 1 do wall(m, 4 + i * 0.1 - 0.025, 1.95, 4 + i * 0.1 + 0.025, 2.08, 5.05, d) end
    wall(m, 3.94, 1.60, 4.06, 1.66, 5.04, rgb(255, 111, 145))

    for _, b in ipairs({ { -6.1, 3.6, rgb(122, 132, 166) }, { -7.6, 3.9, rgb(111, 156, 138) }, { 6.9, 3.9, rgb(122, 132, 166) } }) do
      local rim, lid = rgb(94, 103, 136), rgb(154, 163, 189)
      m:prism(16, b[1], b[2], 0, 0.52, 1.4, 0.62, b[3]); m:prism(16, b[1], b[2], 1.4, 0.70, 1.52, 0.66, lid, rgb(180, 188, 210)); m:box(b[1] - 0.14, 1.52, b[2] - 0.03, b[1] + 0.14, 1.62, b[2] + 0.03, rim)
      for _, y in ipairs({ 0.35, 0.75, 1.1 }) do m:prism(16, b[1], b[2], y, 0.56 + y * 0.07, y + 0.05, 0.56 + y * 0.07, rim) end
    end
    for _, c in ipairs({ { 5.3, 0, 4.1, 0.2, 1.5 }, { 5.35, 1.17, 4.1, -0.3, 1.15 }, { -4.5, 0, 4.2, 0.4, 1.3 } }) do
      local ca, sa, k = cos(c[4]) * c[5], sin(c[4]) * c[5], c[5]
      K.join(m, MAKE.mkarton(), { ca, 0, -sa, 0, k, 0, sa, 0, ca, c[1], c[2], c[3] })
    end
    local px, py
    for i = 0, 40 do                                    -- Kabel der Lichterkette, die Lampen blinken (bulbs)
      local x = -13 + i * 0.65
      local y = 3.25 - sin((x + 13) % 5.2 / 5.2 * pi) * 0.45
      if px then quad(m, x, y, 14, INK, { px, py - 0.02, 4.8 }, { x, y - 0.02, 4.8 }, { x, y + 0.02, 4.8 }, { px, py + 0.02, 4.8 }) end
      px, py = x, y
    end
    m:box(-3.75, TOP - 0.16, -1.95, 3.75, TOP - 0.02, 1.95, WOOD)
    for i = 0, 5 do T.flat(m, -3.6 + i * 1.2, -1.82, -2.4 + i * 1.2, 1.82, TOP, FELT) end
    for _, x in ipairs({ -3.3, 3.3 }) do for _, z in ipairs({ -1.5, 1.5 }) do m:box(x - 0.14, 0, z - 0.14, x + 0.14, TOP - 0.16, z + 0.14, DARK) end end
    for i = 0, 2 do m:box(-3.5, 0.1 + i * 0.27, -1.67, 3.5, 0.3 + i * 0.27, -1.57, i % 2 == 1 and DARK or WOOD) end
    m:box(-1.3, 0, 2.2, 1.3, 0.36, 3.3, DARK)
    return m
  end
  for name, f in pairs(MAKE) do T.MAKE[name] = f end

  -- ===== Haltungen =====

  local P = T.poses
  function P.watch(_, _, n, _, hand, _, q)              -- gespannt zuschauen, Pfoten an der Tischkante
    for s = -1, 1, 2 do hand(s, 0.26, n - 0.16 + sin(q * 3 + s) * 0.02, 0.36) end
    return 0, 0.12, 0, 0
  end
  function P.paw(_, _, n, _, hand, _, q)                -- hat getippt: Pfote hoch
    hand(-1, 0.26, n - 0.16, 0.36); hand(1, 0.36, n + 0.42 + sin(q * 6) * 0.05, 0.06)
    return 0, 0.06, 0, 0
  end
  local function deal(wide, speed) return function(_, now, n, _, hand)
    for s = -1, 1, 2 do hand(s, 0.28 + sin(now * speed + s * 1.2) * wide, n - 0.14 + cos(now * speed + s) * 0.06, 0.48) end
    return 0, 0.20, sin(now * 2.1) * 0.05, 0
  end end
  P.deal, P.hover = deal(0.20, 11), deal(0.06, 2.2)     -- die Pfoten wirbeln ueber den Kartons
  function P.offer(_, now, n, _, hand)                  -- laedt zum Tippen ein
    for s = -1, 1, 2 do hand(s, 0.72, n - 0.05 + sin(now * 3 + s) * 0.05, 0.22) end
    return 0, -0.04, 0.08 * sin(now * 1.7), 0
  end
  function P.tickle(_, now, n, o, hand, leg)            -- kitzelt die Maus vor sich
    o.cheer = 0.6
    for s = -1, 1, 2 do hand(s, 0.10 + sin(now * 26 + s) * 0.05, n - 0.36 + cos(now * 26 + s) * 0.05, 0.50); leg(s, -1.3, 0.05) end
    return -0.26, 0.30, 0, 0
  end
  function P.boxed(_, now, n, o, hand, leg)             -- Karton ueber dem Kopf, tastet blind herum
    o.scare = 0.5
    for s = -1, 1, 2 do hand(s, 0.42 + sin(now * 7 + s * 1.5) * 0.12, n - 0.10 + cos(now * 6 + s) * 0.12, 0.38); leg(s, sin(now * 5) * s * 0.35) end
    return 0, 0, sin(now * 5) * 0.08, 0
  end
  function P.grin(_, now, n, o, hand)                   -- lacht sich ins Faeustchen
    o.cheer, o.nod = 0.5, 0.1
    hand(1, 0.02, n + 0.02, 0.42); hand(-1, 0.34, n - 0.36, 0.20)
    return abs(sin(now * 13)) * 0.05, 0.10, 0, 0
  end
  function P.push(t, _, n, _, hand)                     -- stoesst einen Karton vom Tisch
    hand(1, 0.46 + 0.22 * sin(t), n - 0.20, 0.34); hand(-1, 0.46 + 0.22 * sin(t), n - 0.20, 0.34)
    return 0, 0.10, 0, 0
  end

  -- ===== Wer ist was =====

  local ORANGE, STAFF = 1, nil
  for d, drv in ipairs(G.DRIVERS) do if drv.id == "orange" then ORANGE = d end end
  --- Die orange Katze mischt immer; faehrt jemand mit ihr, ist es ihr Zwilling. Karton-Raeuber ist eine Figur, die nicht mitspielt.
  local function staff(st)
    if STAFF and STAFF.of == st then return STAFF end
    local busy, free = { [ORANGE] = true }, {}
    for _, p in ipairs(st.p) do busy[p.drv] = true end
    for d in ipairs(G.DRIVERS) do if not busy[d] then free[#free + 1] = d end end
    STAFF = { of = st, p = { { drv = ORANGE }, { drv = free[st.seed % max(1, #free) + 1] or ORANGE } } }
    return STAFF
  end

  local function seatX(i, n) return (i - (n + 1) / 2) * min(1.55, 6.9 / n) end
  local function isHuman(st, i) if PARTY.S and st.tags then return PARTY.S.field[i].human end return st.live and i == 1 end
  --- Der eigene Tipp ist nur zu sehen, wenn auf diesem Bild kein anderer Mensch mitspielt (am Geraet oder am Fernseher)
  local function mine(st, slot)
    if not st.live or #G.localSlots() > 1 then return nil end
    if G.tvParty and G.tvParty.on and st.tags and G.MP.role ~= "client" then
      for i in ipairs(st.p) do if i ~= slot and isHuman(st, i) then return nil end end
    end
    return slot
  end

  --- Was jede Figur gerade tut: Haltung, Drehung, Ort
  local function act(st, i, L)
    local p, n, t = st.p[i], #st.p, st.mt
    local x, y, z, size = seatX(i, n), 0, -2.75, 0.62
    if st.mode == "reveal" and t > MOUSE.OPEN then
      if p.gain == 0 then return "boxed", x, y, z, pi, size end
      local best = 0
      for _, q in ipairs(st.p) do best = max(best, q.gain) end
      if p.gain == best then return "tickle", x, 0.42, z, pi, size end     -- hoeher, damit das Schild die Maus nicht verdeckt
      return "dance", x, y, z, pi, size
    elseif st.mode == "end" then
      if st.win ~= i then return "sulk", x, y, z, pi, size end
      local e = swing(t, 0.1, 0.8)                      -- auf den Tisch
      return "dance", x * (1 - e), TOP * e + sin(e * pi) * 0.9, z + (-0.5 - z) * e, pi, size + 0.28 * e
    end
    -- schraeg zur Tischmitte gedreht, den Kopf fast im Profil: Von hinten sind manche nicht zu erkennen (das Kueken war ein Schneemann)
    local look, side = L.busy and (L.focus or 0) * 0.6 + L.x * 0.4 or 0, x <= 0 and 1 or -1
    return p.pick and st.mode == "pick" and "paw" or "watch", x, y, z, side * 0.65, size, side * 0.6 + G.clamp((look - x) * 0.06, -0.2, 0.2)
  end

  -- ===== Kamera =====

  local function aim(b, zoom)
    local d = max((WIDE - zoom * 1.3) / 2 / (T.VIEW * b.w / b.h), (HIGH - zoom * 0.5) / 2 / T.VIEW)
    T.aimCamera(b, 0, AIM_Y + zoom * 0.25, AIM_Z, TILT - zoom * 0.2, d)
  end
  --- Gemalte Ansicht: Ort im Bild, k = Bildpunkte je Meter
  local function flatAt(b, x, y, z)
    local k = min(b.w / WIDE, b.h / 5.3) * (1 - z * 0.055)
    return b.x + b.w / 2 + x * k, b.y + b.h * 0.56 - ((y - TOP) * 0.95 + z * 0.44) * k, k
  end
  local at3D = function(_, x, y, z) return T.project(x, y, z) end

  --- Touch: naechster Karton als Knopf, sonst 16 (gilt nur im Stechen). Rechnet mit dem ganzen Bild, denn nur dort wird getippt.
  function MOUSE.tap(t)
    local b = { x = 0, y = 0, w = G.W, h = G.H }
    if T.solid then aim(b, 0) end
    local at, best, bd = T.solid and at3D or flatAt, nil, nil
    for s = 0, N - 1 do
      local x, y, k = at(b, slotX(s), TOP + 0.3, -0.25)
      local d = ((t.x - x) ^ 2 + ((t.y - y) * 0.75) ^ 2) ^ 0.5
      if d < k * 1.05 and (not bd or d < bd) then best, bd = s, d end
    end
    return best and MOUSE.BIT[best] or 16
  end

  -- ===== Die Szene =====

  --- Hoehe der Kartons beim Zeigen und Aufdecken, 0 = steht, 1 = offen
  local function lifted(st)
    if st.warm > 0 then return 1 elseif st.mode == "show" then return 1 - swing(st.mt, 1.9, 2.3) elseif st.mode == "reveal" then return swing(st.mt, 0.7, 0.9) end
    return 0
  end

  local function bossPose(st, L)
    if st.mode == "mix" then return L.busy and "deal" or "hover" end
    if st.mode == "end" then return "sulk" end
    if st.mode == "reveal" and st.mt > MOUSE.OPEN then
      for _, p in ipairs(st.p) do if p.gain > 0 then return "sulk" end end
      return "grin"
    end
    return "offer"
  end

  --- Karton-Raeuber: kommt hinter den Kartons hereingelaufen, stoesst zu und geht wieder. Haltung, x, Drehung
  local function thief(L)
    local e, s = L.thief, L.thiefSide
    local to, from = L.thiefX - s * 0.75, -s * 4.6
    if e < 0.5 then return "walk", from + (to - from) * e / 0.5, s * pi / 2 end
    if e < 0.74 then return "push", to, s * pi / 2 end
    return "walk", to + (from - to) * (e - 0.74) / 0.26, -s * pi / 2
  end

  local function laserAt(now)
    local q = floor(now * 2.2)
    local f = MOUSE.ease((now * 2.2 - q) * 2.2)
    local function spot(n) return sin(n * 12.9) * 3.1, -1.5 - sin(n * 7.7) * 0.17 end
    local ax, az = spot(q)
    local bx, bz = spot(q + 1)
    return ax + (bx - ax) * f + sin(now * 31) * 0.02, az + (bz - az) * f
  end

  local function wearHat(f, x, y, z, size)
    local h = K.on(f, 0, 0.84, -0.03, 0, 0, -0.14)
    local a, b, c = K.angles(h)
    T.put("mzylinder", nil, x + h[10] * size, y + h[11] * size, z + h[12] * size, a, size, b, c)
  end

  local function scene3D(st, b, now, dt, L, up)
    st.zoom = (st.zoom or 0) + ((st.mode == "end" and 0.9 or 0) - (st.zoom or 0)) * min(1, dt * 3)
    aim(b, st.zoom)
    T.put("mhof", nil, 0, 0, 0)
    local late, far = {}, #st.p > 2
    for id = 1, N do
      local q = L.box[id]
      if not q.gone and st.mode ~= "end" then
        local hop = st.mode == "pick" and max(0, sin(now * 9 + id * 2)) * 0.012 or 0
        T.put("mkarton", nil, q.x, TOP + q.y + hop, SIDE / 2 - q.z, 0, 1, q.tilt + up * 1.15, -q.roll)
      end
    end
    if (up > 0.02 or L.out) and st.mode ~= "end" then
      if L.out then T.put("mmaus", nil, L.out.x, TOP + abs(sin(L.out.k * pi * 5)) * 0.1, -L.out.z, L.out.dir * pi / 2, 1.25)
      else T.put("mmaus", nil, L.x, TOP + (up > 0.6 and abs(sin(now * 8)) * 0.06 or 0), 0, pi + sin(now * 3) * 0.5, 1.25) end
    end
    if L.toy then T.put("mspielmaus", nil, L.toy.x, TOP + abs(sin(L.toy.k * pi * 5)) * 0.05, -L.toy.z, L.toy.dir * pi / 2, 1.25); T.put("mschluessel", nil, L.toy.x - L.toy.dir * 0.08, TOP + 0.44, -L.toy.z, now * 9, 1.25) end
    if L.falter then
      for s = -1, 1, 2 do T.put("mfluegel", s, L.falter, 2.3 + sin(now * 3.1) * 0.25, 1.75, cos(now * 0.9) > 0 and 1.4 or -1.4, 1.3, 0, s * sin(now * 24) * 0.9) end
    end

    local S = staff(st)
    st.bossX = (st.bossX or 0) + ((st.mode == "end" and -2.5 or 0) - (st.bossX or 0)) * min(1, dt * 4)
    local pose, gaze = bossPose(st, L), nil
    if st.mode == "mix" then gaze = -G.clamp((L.focus or 0) * 0.25, -0.6, 0.6)
    elseif st.mode == "pick" then                       -- schielt mit Absicht auf einen falschen Karton
      for id = 1, N do local s = st.plan.slot[id]; if not st.plan.gone[id] and s ~= st.plan.answer then gaze = -math.atan(slotX(s), 2.7) * (sin(now * 2) > -0.3 and 1 or 0.1) break end end
    end
    if not T.cat(S, 1, pose, 1, now, st.bossX, pose == "sulk" and 0.66 or 0.36, 2.5, pi, 0.95, false, gaze, wearHat) then late[1] = { ORANGE, st.bossX, 1.5, 2.5, 1.1 } end
    if L.thief then
      local name, x, yaw = thief(L)
      if not T.cat(S, 2, name, L.thief * 40, now, x, TOP, 1.35, yaw, 0.6, far) then late[#late + 1] = { S.p[2].drv, x, 1.6, 1.35, 0.8 } end
    end
    for i, p in ipairs(st.p) do
      local name, x, y, z, yaw, size, look = act(st, i, L)
      p.yaw = p.yaw or yaw
      p.yaw = p.yaw + (yaw - p.yaw) * min(1, dt * 11)
      if not T.cat(st, i, name, st.mt, now, x, y, z, p.yaw, size, far, look) then late[#late + 1] = { p.drv, x, y + 0.7, z, size * 1.2 } end
      if name == "boxed" then
        local e = swing(st.mt, MOUSE.OPEN + 0.05, MOUSE.OPEN + 0.3)
        T.put("mkarton", nil, x + sin(now * 5) * 0.04, 0.55 + (1 - e) * 1.5, z + SIDE * 0.46, 0, 1.16, 0, sin(now * 5) * 0.09)
      elseif name == "tickle" then T.put("mmaus", nil, x + sin(now * 30) * 0.015, y + 0.34, z - 0.44, pi + sin(now * 22) * 0.25, 1.1, -1.15, sin(now * 17) * 0.2) end
    end
    T.scene(b, false)
    local pen = T.penFor(b)
    for i = 0, 20 do
      local x = -13 + i * 1.3
      local sx, sy, k = T.project(x, 3.09 - sin((x + 13) % 5.2 / 5.2 * pi) * 0.45, 4.8)
      if sx and sy - b.y > 3 then pen.dot(sx - b.x, sy - b.y, k * 0.11 * (0.85 + 0.25 * sin(now * 3 + i * 1.7)), BULB[i % 4 + 1]) end
    end
    for _, l in ipairs(late) do
      local sx, sy, k = T.project(l[2], l[3], l[4])
      if sx then pen.head(l[1], sx - b.x, sy - b.y, k * l[5]) end
    end
  end

  -- ===== Dieselbe Szene gemalt =====

  local function sceneFlat(st, b, now, _, L, up)
    local pen = T.penFor(b)
    local w, h = b.w, b.h
    local function at(x, y, z) local sx, sy, k = flatAt(b, x, y, z); return sx - b.x, sy - b.y, k end
    pen.round(0, 0, w, h * 0.46, 0, WALL)
    for row = 0, 6 do
      for q = -1, 9 do pen.round((q + row % 2 * 0.5) * w / 9 + 1, row * h * 0.066 + 1, w / 9 - 2, h * 0.066 - 2, 0, BRICK[(row * 7 + q * 5) % 3 + 1]) end
    end
    pen.round(0, h * 0.46, w, h * 0.54, 0, GROUND)
    for row = 0, 6 do for q = 0, 9 do pen.round((q + row % 2 * 0.5) * w / 9.5 - w / 19, h * (0.48 + row * 0.077), w / 10.5, h * 0.06, h * 0.03, STONE[(row * 5 + q * 7) % 3 + 1]) end end
    for i = 0, 11 do pen.dot(w * (i + 0.5) / 12, h * (0.05 + 0.03 * sin(i * 1.6)), h * 0.012 * (0.9 + 0.2 * sin(now * 3 + i)), BULB[i % 4 + 1]) end

    local bx, by, k = at(st.mode == "end" and -2.5 or 0, 1.75, 2.0)
    if L.busy then bx = bx + (L.focus or 0) * k * 0.08 end
    pen.round(bx - k * 0.5, by + k * 0.25, k, k * 1.2, k * 0.3, rgb(244, 138, 42))
    pen.head(ORANGE, bx, by, k * 1.25)
    pen.round(bx - k * 0.52, by - k * 0.62, k * 1.04, k * 0.12, k * 0.05, INK); pen.round(bx - k * 0.32, by - k * 1.0, k * 0.64, k * 0.42, k * 0.04, INK); pen.round(bx - k * 0.32, by - k * 0.72, k * 0.64, k * 0.1, 0, rgb(240, 74, 155))

    local x0, y0 = at(-3.5, TOP, 1.75)
    local x1, y1 = at(3.5, TOP, -1.75)
    x0, x1 = min(x0, w - x1), max(x1, w - x0)
    pen.round(x0 - 6, y0 - 6, x1 - x0 + 12, y1 - y0 + 24, 6, DARK); pen.round(x0 - 6, y0 - 6, x1 - x0 + 12, y1 - y0 + 12, 6, WOOD); pen.round(x0, y0, x1 - x0, y1 - y0, 4, FELT)

    local function vermin(x, y, z, col, dir)
      local sx, sy, s = at(x, TOP + y, -z)
      pen.line(sx - dir * s * 0.2, sy - s * 0.06, sx - dir * s * 0.5, sy - s * 0.02, s * 0.05, PINK)
      pen.round(sx - s * 0.24, sy - s * 0.26, s * 0.48, s * 0.28, s * 0.14, col)
      pen.dot(sx + dir * s * 0.20, sy - s * 0.22, s * 0.15, col); pen.dot(sx + dir * s * 0.14, sy - s * 0.38, s * 0.10, col); pen.dot(sx + dir * s * 0.14, sy - s * 0.38, s * 0.06, PINK)
      pen.dot(sx + dir * s * 0.26, sy - s * 0.24, s * 0.03, K.INK); pen.dot(sx + dir * s * 0.35, sy - s * 0.19, s * 0.035, rgb(255, 111, 145))
    end
    --- Spielzeugmaus: eckig, rot-gelb, mit Raedern und Schluessel
    local function toy(x, z, dir)
      local sx, sy, s = at(x, TOP, -z)
      local w = abs(cos(now * 9)) * s * 0.10
      pen.round(sx - s * 0.03, sy - s * 0.56, s * 0.06, s * 0.20, 0, GOLD); pen.dot(sx - w, sy - s * 0.62, s * 0.09, GOLD); pen.dot(sx + w, sy - s * 0.62, s * 0.09, GOLD)
      for i = 0, 4 do pen.round(sx + (i - 2.5) * s * 0.12, sy - s * 0.40, s * 0.12 + 0.5, s * 0.30, 0, i % 2 == 0 and TOY or TOY2) end
      pen.round(sx + dir * s * 0.40 - s * 0.11, sy - s * 0.34, s * 0.22, s * 0.22, 1, TOY); pen.round(sx + dir * s * 0.26 - s * 0.08, sy - s * 0.54, s * 0.16, s * 0.16, 0, TOY2)
      pen.dot(sx + dir * s * 0.42, sy - s * 0.27, s * 0.055, WHITE); pen.dot(sx + dir * s * 0.43, sy - s * 0.27, s * 0.025, K.INK); pen.dot(sx + dir * s * 0.53, sy - s * 0.22, s * 0.045, K.INK)
      for m = -1, 1, 2 do pen.dot(sx + m * s * 0.18, sy - s * 0.08, s * 0.11, K.INK); pen.dot(sx + m * s * 0.18, sy - s * 0.08, s * 0.05, TOY2) end
    end
    if L.thief then local _, x = thief(L); local sx, sy, s = at(x, TOP + 0.5, 1.35); pen.head(staff(st).p[2].drv, sx, sy - abs(sin(now * 12)) * s * 0.06, s * 0.9) end
    if st.mode ~= "end" then
      if up > 0.02 and not L.out then vermin(L.x, 0, 0, FUR, 1) end
      local list = {}
      for id = 1, N do if not L.box[id].gone then list[#list + 1] = L.box[id] end end
      table.sort(list, function(p, q) if p.z == q.z then return p.x < q.x end return p.z < q.z end)
      for _, q in ipairs(list) do
        local sx, sy, s = at(q.x, TOP + q.y + up * 0.62 + q.tilt * 0.45, -q.z)
        local a = s * SIDE / 2
        pen.round(sx - a, sy - s * 0.66, a * 2, s * 0.68, 2, CARD); pen.round(sx - a, sy - s * 0.90, a * 2, s * 0.26, 2, CARD2)
        pen.round(sx - s * 0.06, sy - s * 0.90, s * 0.12, s * 0.38, 0, TAPE)
        pen.dot(sx, sy - s * 0.18, s * 0.11, BROWN)
        for m = -1.5, 1.5 do pen.dot(sx + m * s * 0.09, sy - s * (0.36 - abs(m) * 0.04), s * 0.045, BROWN) end
      end
      if L.out then vermin(L.out.x, abs(sin(L.out.k * pi * 5)) * 0.1, L.out.z, FUR, L.out.dir) end
      if L.toy then toy(L.toy.x, L.toy.z, L.toy.dir) end
    end
    if L.falter then
      local sx, sy, s = at(L.falter, 2.6 + sin(now * 3.1) * 0.2, 1.0)
      local o = abs(sin(now * 24)) * s * 0.12 + 1
      pen.dot(sx - o, sy, s * 0.11, BULB[3]); pen.dot(sx + o, sy, s * 0.11, BULB[3]); pen.dot(sx - o * 0.8, sy + s * 0.12, s * 0.07, BULB[2]); pen.dot(sx + o * 0.8, sy + s * 0.12, s * 0.07, BULB[2])
    end
    for i, p in ipairs(st.p) do
      local name, x, y, z, _, size = act(st, i, L)
      local sx, sy, s = at(x, max(y, 0.35) + 0.45, z)
      if name == "dance" then sy = sy - abs(sin(now * 8)) * s * 0.15 elseif name == "paw" then sy = sy - s * 0.08 end
      pen.head(p.drv, sx, sy, s * size * 1.5)
      if name == "boxed" then
        local e = swing(st.mt, MOUSE.OPEN + 0.05, MOUSE.OPEN + 0.3)
        local q = sy - (1 - e) * s
        pen.round(sx - s * 0.46, q - s * 0.52, s * 0.92, s * 0.72, 3, CARD); pen.round(sx - s * 0.46, q - s * 0.62, s * 0.92, s * 0.18, 3, CARD2); pen.dot(sx, q - s * 0.10, s * 0.13, BROWN)
      elseif name == "tickle" then vermin(x, 0.35 - TOP, -z + 0.15, FUR, 1) end
    end
  end

  -- ===== Anzeige =====

  local QUIP = { "Nicht blinzeln!", "Alles ganz ehrlich!", "Hab nichts im Ärmel. Hab ja keinen.", "Schau mir auf die Pfoten!", "Jetzt wird es ernst." }
  local PAH = { "Glück gehabt.", "Pah, Anfängerglück.", "Wer spickt hier?" }
  --- Was die orange Katze gerade sagt
  local function quip(st, L)
    local t = st.mt
    if st.warm > 0 then return nil
    elseif st.mode == "show" then return t < 2.4 and QUIP[st.round]
    elseif st.mode == "end" then return t < 3 and "Meine Kartons … meine schönen Kartons!"
    elseif st.mode == "reveal" then
      if t < 0.6 then return "Uuund …" end
      if t < MOUSE.OPEN or t > MOUSE.OPEN + 2.2 then return nil end
      local n = 0
      for _, p in ipairs(st.p) do if p.gain > 0 then n = n + 1 end end
      return n == 0 and "Hehehe! Keiner!" or n == #st.p and n > 1 and "Alle?! Das gibt's doch nicht!" or PAH[(st.seed + st.round) % 3 + 1]
    elseif st.mode == "mix" then
      if st.plan.dark and t > st.plan.dark and t < st.plan.dark + 1.5 then return "Ups, Stromausfall!" end
      if L.thief then return "He! Runter vom Tisch!" end
      for _, m in ipairs(st.plan.moves) do
        if t >= m.t and t < m.t + 1.1 then
          if m.kind == "run" then return "Hoppla, eine Maus!" elseif m.kind == "decoy" then return "Tick, tack! Nur Spielzeug!" elseif m.kind == "spin" then return "Und alles dreht sich!" end
        end
      end
    end
  end

  local function bubble(txt, x, y, h, x0, x1, left)
    local w = KIT.textWidth(txt, h) + h * 1.6
    x = G.clamp(left and x or x - w / 2, x0 + 3, x1 - w - 3)
    KIT.panel(x - 1, y - 1, w + 2, h * 2.1 + 2, h * 1.05, INK); KIT.panel(x, y, w, h * 2.1, h * 1.05, WHITE)
    KIT.text(x + w / 2, y + h * 0.55, txt, h, INK, 0.5)
    return x + w
  end

  --- Buchstaben vor den Kartons; der eigene Tipp leuchtet gelb
  local function letters(st, b, at, own, now)
    local p = own and st.p[own]
    for s = 0, N - 1 do
      local there = false
      for id = 1, N do there = there or st.plan.slot[id] == s and not st.plan.gone[id] end
      if there then
        local x, y, k = at(b, slotX(s), TOP, -0.98)
        local hot = p and p.pick == s
        local r = k * 0.27 * swing(st.mt, 0, 0.15) * (hot and 1.2 + sin(now * 9) * 0.05 or 1)
        if r > 2 then
          KIT.panel(x - r - 1.5, y - r - 1.5, r * 2 + 3, r * 2 + 3, r + 1.5, INK); KIT.panel(x - r, y - r, r * 2, r * 2, r, hot and YELLOW or WHITE)
          KIT.title(x, y - r * 0.60, MOUSE.LETTERS[s], r * 1.2, INK, nil, 0.5)
        end
      end
    end
  end

  --- Namensschild, Punkte und was gerade gilt
  local function plates(st, b, at, u, own)
    local n, open = #st.p, st.mode == "reveal" and st.mt > MOUSE.OPEN
    local low = b.y + b.h - (PARTY.practising() and 40 or 20) * u
    local wide = 104 * u
    if n > 1 then wide = min(wide, (at(b, seatX(n, n), 0, -3.05) - at(b, seatX(1, n), 0, -3.05)) / (n - 1) - 4) end
    for i, p in ipairs(st.p) do
      if st.mode ~= "end" or st.win ~= i then
        local x, y = at(b, seatX(i, n), 0, -3.05)
        local c = T.slotOf(i)
        y = min(y, low)
        local pts = tostring(p.pts - (st.mode == "reveal" and not open and p.gain or 0))
        x = G.clamp(x, b.x + wide / 2 + 3, b.x + b.w - wide / 2 - 3)
        if i == own and n > 1 then KIT.panel(x - wide / 2 - 1.5, y - 1.5, wide + 3, 19 * u + 3, 7 * u, WHITE) end
        KIT.panel(x - wide / 2, y, wide, 19 * u, 6 * u, c.dark); KIT.panel(x - wide / 2, y, wide, 17.5 * u, 6 * u, c.fill)
        KIT.head(p.drv, x - wide / 2 + 2, y + u, 15.5 * u)
        local pw = KIT.titleWidth(pts, 10 * u)
        KIT.title(x - wide / 2 + 20 * u, y + 5.5 * u, KIT.fit(T.nameOf(st, i), 7 * u, wide - 27 * u - pw), 7 * u, WHITE)
        KIT.title(x + wide / 2 - 4 * u, y + 4 * u, pts, 10 * u, WHITE, nil, 1)
        if p.pick ~= p.shown then p.shown, p.turned = p.pick, p.shown and p.pick and st.mt or nil end
        local note = st.mode == "pick" and (p.turned and st.mt < p.turned + 0.9 and "Doch nicht!" or p.pick and "getippt" or "…") or open and "+" .. p.gain
        if note then
          local good = p.pick and st.mode == "pick" or open and p.gain > 0
          local nw = KIT.textWidth(note, 7 * u) + 10 * u
          KIT.panel(x - nw / 2, y - 13 * u, nw, 12 * u, 6 * u, good and WHITE or INK, good and 255 or 200); KIT.text(x, y - 10.5 * u, note, 7 * u, good and INK or WHITE, 0.5)
        end
      end
    end
  end

  --- Beim Aufdecken: Koepfe vor den Kartons, auf die getippt wurde
  local function picks(st, b, at, u)
    for s = 0, N - 1 do
      local who = {}
      for i, p in ipairs(st.p) do if p.pick == s then who[#who + 1] = i end end
      local x, y = at(b, slotX(s), TOP, -0.98)
      local step = min(17 * u, 60 * u / max(1, #who))
      for q, i in ipairs(who) do
        local hx = x + (q - (#who + 1) / 2) * step
        KIT.panel(hx - 9 * u, y - 9 * u, 18 * u, 18 * u, 9 * u, T.slotOf(i).fill); KIT.head(st.p[i].drv, hx - 7.5 * u, y - 7.5 * u, 15 * u)
      end
    end
  end

  local function banner(st, b, u, own)
    local a, sub, mid = nil, nil, b.x + b.w / 2
    if st.warm > 0 then a, sub = "Wo ist die Maus?", "Merk dir, wo sie sitzt!"
    elseif st.mode == "show" then a, sub = "Runde " .. st.round .. " von " .. MOUSE.LAST, st.round == MOUSE.LAST and "Letzte Chance auf 4 Punkte!" or nil
    elseif st.mode == "pick" then
      a = "Wo ist die Maus?"
      if st.live then sub = own and st.p[own].pick and "Getippt! Wechseln geht bis zum Schluss." or G.IN.hint("X, Y, A oder B drücken", "X, Y, A oder B drücken", "Tipp auf einen Karton!") end
    elseif st.mode == "end" then
      local name = T.nameOf(st, st.win)
      a, sub = name .. (name == "Du" and " gewinnst!" or " gewinnt!"), st.p[st.win].pts .. " Punkte"
    end
    if not a then return end
    KIT.title(mid, b.y + 9 * u, a, 22 * u, YELLOW, INK, 0.5)
    if sub then KIT.title(mid, b.y + 36 * u, sub, 9 * u, WHITE, INK, 0.5) end
    if st.mode == "pick" then
      local w = 190 * u
      KIT.panel(mid - w / 2 - 2, b.y + 49 * u, w + 4, 7 * u, 3.5 * u, WHITE); KIT.panel(mid - w / 2, b.y + 50.2 * u, w, 4.6 * u, 2.3 * u, INK)
      local left = w * max(0, 1 - st.mt / MOUSE.PICK)
      if left > 2 then KIT.panel(mid - w / 2, b.y + 50.2 * u, left, 4.6 * u, 2.3 * u, YELLOW) end
    end
  end

  local function confetti(b, now, t)
    local pen = T.penFor(b)
    for n = 1, 40 do
      local u = (t * 0.35 + n * 0.137) % 1
      pen.dot(b.w * ((n * 0.618) % 1) + sin(n * 2.4 + now * 2) * 8, b.h * u, b.h * 0.008 * (1 + n % 3 * 0.4), KIT.SLOT[n % #KIT.SLOT + 1].fill)
    end
  end

  function MOUSE.draw(st, pen, slot)
    local b, now = pen.box, game.time()
    local dt = G.clamp(now - (st.drawn or now), 0, 0.1)
    st.drawn = now
    MOUSE.seen(st, now)
    if st.mode == "duel" then return PARTY.DUEL.draw(st, pen, now) end
    T.beginFrame()
    if T.solid and not st.opened then st.opened = true; G.K3D.tidy(0.5) end
    local L = MOUSE.look(st.plan, st.mode == "mix" and st.mt or st.mode == "show" and 0 or st.plan.len + 9)
    L.x = L.box[L.mouse].x
    if st.mode == "mix" then
      if st.plan.extra == "falter" or st.round == MOUSE.LAST then L.falter = sin(now * 0.9) * 3 end
      L.laser = st.plan.extra == "laser"
    end
    local at, own = T.solid and at3D or flatAt, mine(st, slot)
    local u = min(b.w / 640, b.h / 332)
    T.penFor(b).round(0, 0, b.w, b.h, 0, WALL);
    (T.solid and scene3D or sceneFlat)(st, b, now, dt, L, lifted(st))
    if L.laser then
      local lx, lz = laserAt(now)
      local x, y, k = at(b, lx, TOP, lz)
      KIT.panel(x - k * 0.13, y - k * 0.09, k * 0.26, k * 0.18, k * 0.09, rgb(255, 90, 90), 110); KIT.panel(x - k * 0.07, y - k * 0.05, k * 0.14, k * 0.10, k * 0.05, rgb(255, 32, 48))
    end
    if L.dark > 0.01 then KIT.panel(b.x, b.y, b.w, b.h, 0, rgb(8, 10, 30), floor(L.dark * 189)) end
    if st.mode == "pick" then letters(st, b, at, own, now) elseif st.mode == "reveal" and st.mt > 0.3 then picks(st, b, at, u) end
    if st.mode == "end" then confetti(b, now, st.mt) end
    plates(st, b, at, u, own)
    if st.mode == "reveal" and st.mt > MOUSE.OPEN and st.mt < MOUSE.OPEN + 1.9 then
      local best, edge, up = 0, -1, false
      for _, p in ipairs(st.p) do best = max(best, p.gain) end
      for i, p in ipairs(st.p) do
        local txt = p.gain == best and best > 0 and "Hihihi!" or p.gain == 0 and isHuman(st, i) and (p.pick and "Wer hat das Licht ausgemacht?" or "Zu langsam!")
        if txt then
          local x, y = at(b, seatX(i, #st.p), 1.75, -2.75)
          local w = KIT.textWidth(txt, 7 * u) + 11.2 * u
          up = G.clamp(x - w / 2, b.x + 3, b.x + b.w - w - 3) < edge + 2 and not up             -- stiesse an die davor: eine Zeile hoeher
          edge = bubble(txt, x, y - (up and 22 or 6) * u, 7 * u, b.x, b.x + b.w)
        end
      end
    end
    local say = quip(st, L)
    if say and st.mode == "end" then local x, y = at(b, -3.0, TOP, 1.0); bubble(say, x, y, 8 * u, b.x, b.x + b.w)      -- vor ihr auf dem Tisch, oben tanzt der Sieger
    elseif say then local x, y = at(b, 0.85, 2.25, 2.4); bubble(say, x, max(y, b.y + 60 * u), 8 * u, b.x, b.x + b.w, true) end
    banner(st, b, u, own)
    if PARTY.practising() then KIT.panel(b.x, b.y + 312, b.w, b.h - 312, 0, INK, 190) end      -- fuer die Hilfezeile aus guide.lua
  end
end
