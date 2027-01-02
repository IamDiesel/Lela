-- Lola-Kart 3D · Schnurrstrand: Fahrt durch den Vulkan
--
-- In der letzten Runde versperrt Lava die Bruecke im Dschungel, dafuer geht der Berg auf: Alle fahren hindurch
-- (ROUTES mit detour = true). Innen eine Holz-Achterbahn: steile Abfahrt vom Tor in der Lore, einmal rund um die
-- Schatzinsel und unter der eigenen Abfahrt hindurch bis zum Lava-Abhang (Luecke in der Bahn). Beim Sprung huepft
-- das Kart aus der Lore, sie stuerzt in die Tiefe. Danach auf eigenen Raedern eine zweite Runde hinauf bis zum
-- Krater, oben hinaus und im Gleitflug zum Katzenklo.
-- An einer Weiche zweigt das Schatzgleis ab (3 Pfoten): kuerzer, mit Item-Boxen und Turbo, aber schmal, ohne
-- Gelaender und dicht ueber der Lava.
--
-- Ablauf:  vorletzte Runde  Der Berg grummelt (Rauch, leichtes Beben, Ansage).
--          letzte Runde     VOLC.erupt(): Felstore versinken, Lava steigt auf die Bruecke, Fontaene aus dem Krater.
--
-- Aufbau des Berges: Aussen ein Kegel mit einem Tor und offenem Krater, innen eine eigene Huelle, die unter den Boden reicht. Der
-- Inselboden hat dort ein Loch (VOLC.HOLE), das VOLC.ground() ringfoermig auffuellt.
-- Zwei Fassungen: G.detail3d = 1 (Tab5) nimmt grobe Huelle, jedes zweite Bahnstueck, wenige Kristalle.
return function(G, S12, env)
  local C, R3H = G.C, G.R3H
  local floor, sqrt, sin, cos, abs, min, max, pi, atan = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max, math.pi, math.atan
  local rgb = gfx.rgb
  local col, TX, segAt = env.col, env.TX, env.segAt

  local VOLC = { x = 292, z = 368, r = 72, h = 50 }
  local V = VOLC
  VOLC.HOLE = { x0 = 212, z0 = 297, x1 = 384, z1 = 456 }     -- dieses Rechteck laesst buildGround() frei

  local FROM_CP, TO_CP = 23.5, 39.4        -- Anfang und Ende der Umleitung auf der Hauptstrecke
  local LAVA_Y = -49
  local HALF, HEAD = 8.3, 10.5             -- Stollen: halbe Breite, Hoehe ueber der Bahn
  local RING1 = 0.22                       -- Hoehenanteil des untersten Kegelrings, darin liegen die Tore
  local OPEN_TIME = 2.4                    -- Sekunden, bis die Felstore versunken sind
  local LAVA_MOUTH = 14                    -- so viele Segmente nach der Abzweigung steht die Schranke
  local LORE = 0.62                        -- Groesse der Loren
  local GRUMBLE = 11.0                     -- Sekunden zwischen zwei Beben in der vorletzten Runde
  local CONE_IN = 0.36                     -- Radius des Kraters als Anteil des Fusses
  local NOTCH_AT, NOTCH = 2.95, 9.5        -- Richtung und Tiefe der Scharte im Kraterrand (dort geht es hinaus)
  local JUMP_LAVA, JUMP_TOP = 11, 12       -- Nummern der beiden Spruenge in R3H.jumps
  local LORE_FALL = 2.1                    -- Sekunden, die eine leere Lore in die Tiefe taumelt
  local LORE_SPEED, LORE_HIT = 36, 0.62    -- so schnell schiesst sie voraus, nach so vielen Sekunden prallt sie an die Felswand

  -- Innere Huelle von unten nach oben: { Radius, Hoehe }. Zeile HOLE_ROW hat das Loch fuer den Stollen, oben ist sie offen.
  local HULL = { { 57, -51 }, { 61, -38 }, { 63, -21 }, { 60, -4.6 }, { 55, 7.2 }, { 50.5, 16 }, { 39.5, 27 }, { 29.3, 39 }, { 24, 49.6 } }
  local HOLE_ROW = 4

  local function full() return G.detail3d >= 2 end
  local function polar(x, z) return sqrt((x - V.x) ^ 2 + (z - V.z) ^ 2), atan(z - V.z, x - V.x) end
  local function noise(a, b) return (sin(a * 12.9898 + b * 78.233) * 43758.5453) % 1 end

  ---------------------------------------------------------------------------
  -- Bahnen
  ---------------------------------------------------------------------------

  --- Flug von Segment iA nach iB: y folgt einer Wurfparabel mit Anfangssteigung slope. Ab der Strecke dDep traegt der
  --- Gleitschirm, dort wirkt nur noch glideK der Schwerkraft. Alle Segmente dazwischen haben keine Fahrbahn.
  local function flight(segs, iA, iB, slope, dDep, glideK, jump, shadowY)
    local dist, d = { [iA] = 0 }, 0
    for i = iA + 1, iB do
      d = d + sqrt((segs[i].wx - segs[i - 1].wx) ^ 2 + (segs[i].wz - segs[i - 1].wz) ^ 2)
      dist[i] = d
    end
    dDep = min(dDep, d)
    local y0, L = segs[iA].wy, d - dDep
    local k = (y0 + slope * d - segs[iB].wy) / (dDep * dDep + 2 * dDep * L + glideK * L * L)
    for i = iA + 1, iB - 1 do
      local s, e = segs[i], max(0, dist[i] - dDep)
      local t = min(dist[i], dDep)
      s.wy = y0 + slope * t - k * t * t + (slope - 2 * k * dDep) * e - glideK * k * e * e
      s.gap, s.ballistic, s.jumpId, s.shadowY = true, true, jump, shadowY
      s.solidGround, s.wallL, s.wallR = nil, nil, nil
    end
    segs[iA].launchBoost, segs[iA].ballistic, segs[iA].jumpId = true, true, jump
    for i = iA - 1, iB do                    -- Steigung neu, die Hoehen haben sich geaendert
      local p, q, s = segs[i - 1], segs[i + 1] or segs[i], segs[i]
      local dx, dy, dz = q.wx - p.wx, q.wy - p.wy, q.wz - p.wz
      local l = sqrt(dx * dx + dy * dy + dz * dz)
      s.tx, s.ty, s.tz = dx / l, dy / l, dz / l
    end
  end

  function VOLC.addRoutes()
    local rt = G.ROUTES.add({
      name = "Vulkan", paws = 1, detour = true, open = false, from = segAt(FROM_CP), to = segAt(TO_CP), side = 1, sideB = 1, hw = 6.9, walls = true,
      zone = 8, missSplash = "lava", aheadTxt = "Alle in den Berg!",
      pts = { { 415, 381, 0 }, { 394, 370, 0 }, { 376, 368, 0.1 }, { 363, 368, 0.1 }, { 350, 368, -3.2 }, { 331, 369, -12 }, { 307, 371, -24.5 }, { 283, 371, -34 },
              { 262, 362, -38 }, { 256, 343, -36 }, { 268, 328, -30.5 }, { 291, 325, -31 }, { 314, 331, -34.5 }, { 329, 350, -35 }, { 333, 372, -32 },
              { 324, 393, -25.5 }, { 305, 406, -20.5 }, { 284, 404, -17.5 }, { 274, 392, -15 }, { 272, 378, -12.5 }, { 272, 367, -8 },        -- Lippe des Lava-Abhangs
              { 273, 354, -7 }, { 274, 341, -8.6 }, { 280, 330, -5 }, { 291, 324, 0 }, { 304, 325.5, 5 }, { 316, 334, 11 }, { 322, 349, 16.5 },
              { 319, 366, 22.5 }, { 308, 380, 28.5 }, { 293, 384, 35 }, { 279, 378, 42 }, { 270, 368, 48.5 }, { 265, 359, 53.5 },      -- Kraterrand
              { 260, 340, 60 }, { 255, 316, 58 }, { 248, 292, 46 }, { 239, 270, 28 }, { 229, 252, 8 } },
      onEnter = function(r)
        if r.isPlayer then G.showBubble("AB IN DEN BERG! FESTHALTEN!", 1.6, C.gold) end
      end,
    })
    VOLC.route = rt
    local segs = rt.segs
    local function near(x, y, z)            -- Segment, das diesem Punkt am naechsten liegt
      local best, bi = 1e9, rt.from
      for i = rt.from, rt.to do
        local s = segs[i]
        local d = (s.wx - x) ^ 2 + (s.wy - y) ^ 2 + (s.wz - z) ^ 2
        if d < best then best, bi = d, i end
      end
      return bi
    end
    VOLC.gateIn = near(V.x + V.r, 0, 368)
    VOLC.cartIn = near(358, 0, 368)          -- ab hier steht das Kart in der Lore, bis zur Kante lip
    local lip, land, top, down = near(272, -8, 367), near(274, -8.6, 341), near(265, 53.5, 359), rt.to - 3
    VOLC.lip, VOLC.land, VOLC.top = lip, land, top
    segs[down].wy = 0
    flight(segs, lip, land, 0.42, 99, 1, JUMP_LAVA, LAVA_Y + 0.4)
    flight(segs, top, down, 0.55, 42, 0.4, JUMP_TOP, 0.4)
    segs[lip].launchTxt, segs[top].launchTxt = "SPRING! DA FEHLT DIE BAHN!", "HATSCHI! OBEN HINAUS!"
    for i = lip, land do segs[i].noSail = true end                 -- zu kurz fuer den Gleitschirm
    R3H.jumps = R3H.jumps or {}
    R3H.jumps[JUMP_LAVA] = { respawnSeg = lip - 5, minSpd = 0.55, landHalfX = 1.10, thud = true, splash = true, missTxt = "AUTSCH! HEISSE PFOTEN! NOCH MAL!" }
    R3H.jumps[JUMP_TOP] = { respawnSeg = top - 6, minSpd = 0, landHalfX = 9 }
    for i = rt.from, rt.to do
      local s = segs[i]
      s.coaster, s.camMinY = true, s.wy + 1.6
      if s.apart > 1 and s.wy < -1 then s.solidGround = nil end
      local d = polar(s.wx, s.wz)
      if i < VOLC.gateIn + 25 and d > 48 and d < V.r + 12 and s.wy > -9 and s.wy < 2 then s.camMaxY = s.wy + 8.2 end    -- unter der Stollendecke
    end
    for _, i in ipairs({ near(347, -5, 368), near(268, -30.5, 328), lip - 3, near(304, 5, 325.5), near(308, 28.5, 380) }) do segs[i].boost = true end
    rt.boxes = { near(291, -31, 325) + 3 }
    segs[rt.boxes[1]].hasBoxes = true

    -- Schatzgleis: links ab, quer durch die Mitte, dicht ueber der Lava
    local a, b = near(296, -31.5, 325), near(284, -17.5, 404)
    local gold = G.ROUTES.add({
      name = "Schatzgleis", paws = 3, parent = rt, open = false, from = a, to = b, side = -1, hw = 3.3, zone = 8, missSplash = "lava",
      pts = { { 309, 336, -36 }, { 311, 352, -39 }, { 307, 369, -37.5 }, { 302, 385, -30 }, { 294, 397, -22 } },
      edge = { a + floor((b - a) * 0.37), b - floor((b - a) * 0.26) }, endBoost = 1.6, aheadTxt = "Schmal! Mitte halten",
      winTxt = "SCHATZ GEPLUENDERT!", missTxt = "AUTSCH! HEISSE PFOTEN!",
    })
    VOLC.gold = gold
    local mid = floor((a + b) / 2)
    gold.boxes = { mid - 2 }
    gold.segs[mid - 2].hasBoxes, gold.segs[mid - 2].boxSlots = true, { 2 }
    gold.segs[mid + 4].boost = true
    for i = a, b do
      local s = gold.segs[i]
      s.coaster, s.camMinY = true, s.wy + 1.6
      if s.apart > 0.5 then s.solidGround = nil end
    end
  end

  ---------------------------------------------------------------------------
  -- Berg
  ---------------------------------------------------------------------------

  -- Winkelbereich, den das Tor zwischen den Radien rIn und rOut braucht: { {von, bis}, .. }
  local function openings(rIn, rOut, half)
    local out = {}
    for _, i in ipairs({ VOLC.gateIn }) do
      local s = VOLC.route.segs[i]
      -- Schnitt der Stollenwaende mit dem Kreis, vom Tor aus nach innen gesucht
      local a0, a1 = 9, -9
      for side = -1, 1, 2 do
        for k = -40, 40 do
          local x, z = s.wx + s.rx * half * side + s.tx * k, s.wz + s.rz * half * side + s.tz * k
          local d, a = polar(x, z)
          if d >= rIn and d <= rOut and abs((a - atan(s.wz - V.z, s.wx - V.x) + pi) % (2 * pi) - pi) < 0.7 then a0, a1 = min(a0, a), max(a1, a) end
        end
      end
      out[#out + 1] = { a0, a1 }
    end
    return out
  end

  -- n gleichmaessige Winkel, dazu die Kanten der Oeffnungen. Gibt Paare { a0, a1, offen } zurueck.
  local function sectors(n, holes)
    local list = {}
    for k = 0, n - 1 do
      local a = -pi + k * 2 * pi / n
      local free = true
      for _, h in ipairs(holes) do if a > h[1] - 0.04 and a < h[2] + 0.04 then free = false end end
      if free then list[#list + 1] = a end
    end
    for _, h in ipairs(holes) do list[#list + 1] = h[1]; list[#list + 1] = h[2] end
    table.sort(list)
    local out = {}
    for i, a in ipairs(list) do
      local b = list[i + 1] or list[1] + 2 * pi
      local m, open = (a + b) / 2, false
      for _, h in ipairs(holes) do if m > h[1] and m < h[2] then open = true end end
      out[i] = { a, b, open }
    end
    return out
  end

  -- Auf der Seite, auf der die Bahn hinausfuehrt, ist der Kraterrand weggebrochen: so viel tiefer liegt er dort
  local function notch(a)
    local d = abs((a - NOTCH_AT + pi) % (2 * pi) - pi)
    return NOTCH * G.clamp((1.25 - d) / 0.45, 0, 1)
  end

  --- Punkt auf dem Kegel: Winkel, Hoehenanteil 0..1, Abstand ueber der Oberflaeche
  function VOLC.conePoint(a, t, off)
    local r = V.r * ((1 - t) ^ 1.35 * (1 - CONE_IN) + CONE_IN) + (off or 0)
    return V.x + cos(a) * r, V.h * t + (off or 0) * 0.5 - (t >= 1 and notch(a) or 0), V.z + sin(a) * r
  end
  local conePoint = VOLC.conePoint

  --- Inselboden rund um den Berg: vom Rechteck HOLE bis an den Fuss des Kegels
  function VOLC.ground()
    local H, r = VOLC.HOLE, 71.4              -- knapp im Kegel (r = 72), davor taucht die Bahn unter den Boden
    local n = full() and 24 or 16
    local list = {}
    for k = 0, n - 1 do list[k + 1] = -pi + (k + 0.5) * 2 * pi / n end
    for _, c in ipairs({ { H.x0, H.z0 }, { H.x1, H.z0 }, { H.x1, H.z1 }, { H.x0, H.z1 } }) do list[#list + 1] = atan(c[2] - V.z, c[1] - V.x) end
    table.sort(list)
    local function rim(a)                   -- Punkt auf dem Rand des Rechtecks in dieser Richtung
      local c, s = cos(a), sin(a)
      local tx = (c > 0) and (H.x1 - V.x) / c or (c < 0) and (H.x0 - V.x) / c or 1e9
      local tz = (s > 0) and (H.z1 - V.z) / s or (s < 0) and (H.z0 - V.z) / s or 1e9
      local t = min(tx, tz)
      return V.x + c * t, V.z + s * t
    end
    for i, a in ipairs(list) do
      local b = list[i % #list + 1]
      if i == #list then b = b + 2 * pi end
      if b - a > 1e-3 then
        local x0, z0 = rim(a); local x1, z1 = rim(b)
        local x2, z2, x3, z3 = V.x + cos(b) * r, V.z + sin(b) * r, V.x + cos(a) * r, V.z + sin(a) * r
        local tex = (V.x + cos((a + b) / 2) * 80 > 332) and TX.JUNGLE or TX.SAND
        R3H.addQuadTex(x0, 0, z0, x1, 0, z1, x2, 0, z2, x3, 0, z3, C.white, 300, 1, tex, 2, 2)
      end
    end
  end

  --- Rahmen quer zur Bahn um eine Stollenoeffnung: innen passt das Kart durch, aussen verdeckt er die Naht.
  local function frame(s, along, out, up, down, c, c2, maxD)
    local function p(o, y) return s.wx + s.rx * o + s.tx * along, s.wy + y, s.wz + s.rz * o + s.tz * along end
    local function rect(o0, y0, o1, y1, cc)
      local x0, a0, z0 = p(o0, y1); local x1, a1, z1 = p(o1, y1); local x2, a2, z2 = p(o1, y0); local x3, a3, z3 = p(o0, y0)
      r3d.add_quad(x0, a0, z0, x1, a1, z1, x2, a2, z2, x3, a3, z3, cc, maxD, 3)
    end
    rect(-out, -down, -HALF, up, c); rect(HALF, -down, out, up, c)
    rect(-HALF, HEAD, HALF, up, c2)
    if down > 0.5 then rect(-HALF, -down, HALF, -0.6, c2) end
  end

  --- Tor von aussen: Felsrahmen als Katzengesicht, die Oeffnung ist das Maul.
  local function gate(i, dir)
    local s = VOLC.route.segs[i]
    local rock, rock2 = rgb(126, 98, 92), rgb(104, 78, 76)
    frame(s, 0, 12.5, 15.5, 0.4, rock, rock2, 320)
    frame(s, dir * 2.2, 12.5, 15.5, 0.4, rock, rock2, 320)
    local function p(o, y, l) return s.wx + s.rx * o + s.tx * l * dir, s.wy + y, s.wz + s.rz * o + s.tz * l * dir end
    local function quad(o0, y0, o1, y1, l, c)
      local a, b, d = p(o0, y1, l); local e, f, g = p(o1, y1, l); local h, k, m = p(o1, y0, l); local n, q, t = p(o0, y0, l)
      r3d.add_quad(a, b, d, e, f, g, h, k, m, n, q, t, c, 300, 3)
    end
    local function tri(o0, y0, o1, y1, o2, y2, l, c)
      local a, b, d = p(o0, y0, l); local e, f, g = p(o1, y1, l); local h, k, m = p(o2, y2, l)
      r3d.add_tri(a, b, d, e, f, g, h, k, m, c, 300, 3)
    end
    for side = -1, 1, 2 do                  -- Seiten des Rahmens, Ohren, Augen
      local a, b, d = p(side * 12.5, 15.5, 0); local e, f, g = p(side * 12.5, 15.5, 2.2)
      r3d.add_quad(a, b, d, e, f, g, e, s.wy - 0.4, g, a, s.wy - 0.4, d, rock2, 320, 3)
      tri(side * 12.0, 15.5, side * 4.5, 15.5, side * 9.6, 21.5, 2.2, rock)
      tri(side * 10.6, 15.5, side * 6.6, 15.5, side * 9.2, 19.4, 2.35, rgb(232, 110, 70))
      quad(side * 5.4 - 1.9, 11.9, side * 5.4 + 1.9, 14.4, 2.35, rgb(255, 214, 92))
      quad(side * 5.4 - 0.45, 11.9, side * 5.4 + 0.45, 14.4, 2.5, col.dark)
    end
    local a, b, d = p(-12.5, 15.5, 0); local e, f, g = p(12.5, 15.5, 0)
    local h, k, m = p(12.5, 15.5, 2.2); local n, q, t = p(-12.5, 15.5, 2.2)
    r3d.add_quad(a, b, d, e, f, g, h, k, m, n, q, t, rock2, 320, 3)
    tri(-1.0, 12.6, 1.0, 12.6, 0, 11.4, 2.4, rgb(232, 110, 70))
    for k2 = -3, 3 do tri(k2 * 2.3 - 1.0, HEAD, k2 * 2.3 + 1.0, HEAD, k2 * 2.3, HEAD - 1.5, 2.3, col.cream) end
  end

  --- Aussenseite: Kegel mit Tor, offener Krater, Lavazungen und schlafende Gesichter
  function VOLC.cone()
    local n, rings = full() and 16 or 10, { 0, RING1, 0.5, 0.8, 1.0 }
    for r = 1, #rings - 1 do
      for _, q in ipairs(sectors(n, (r == 1) and openings(55, 73, HALF + 0.3) or {})) do
        if not q[3] then
          local x0, y0, z0 = conePoint(q[1], rings[r + 1]); local x1, y1, z1 = conePoint(q[2], rings[r + 1])
          local x2, y2, z2 = conePoint(q[2], rings[r]); local x3, y3, z3 = conePoint(q[1], rings[r])
          R3H.addQuadTex(x0, y0, z0, x1, y1, z1, x2, y2 - 0.1, z2, x3, y3 - 0.1, z3, C.white, 460, 1, (r == 1) and TX.JUNGLE or TX.ROCK, 3, 2)
        end
      end
    end
    for _, l in ipairs({ { -0.42, 0.0, 0.10 }, { 2.3, 0.45, 0.08 }, { 4.0, 0.55, 0.09 } }) do     -- die erste fliesst nach Osten ins Meer
      local top = 1.0
      while top > l[2] + 0.01 do
        local low = max(l[2], top - 0.25)
        local x0, y0, z0 = conePoint(l[1] - l[3], top, 0.5); local x1, y1, z1 = conePoint(l[1] + l[3], top, 0.5)
        local x2, y2, z2 = conePoint(l[1] + l[3], low, 0.5); local x3, y3, z3 = conePoint(l[1] - l[3], low, 0.5)
        R3H.addQuadTex(x0, y0, z0, x1, y1, z1, x2, y2, z2, x3, y3, z3, C.white, 460, 3, TX.LAVA, 1, 2)
        top = low
      end
    end
    for _, a in ipairs({ pi * 1.02, 0.55, -pi * 0.5 }) do      -- geschlossene Augen und Mund nach Westen, Osten und Sueden
      local function mark(da0, t0, da1, t1, w)
        local x0, y0, z0 = conePoint(a + da0, t0 + w, 0.7); local x1, y1, z1 = conePoint(a + da1, t1 + w, 0.7)
        local x2, y2, z2 = conePoint(a + da1, t1 - w, 0.7); local x3, y3, z3 = conePoint(a + da0, t0 - w, 0.7)
        r3d.add_quad(x0, y0, z0, x1, y1, z1, x2, y2, z2, x3, y3, z3, col.dark, 420, 1)
      end
      for _, e in ipairs({ -0.32, 0.32 }) do
        mark(e - 0.17, 0.60, e, 0.555, 0.022); mark(e, 0.555, e + 0.17, 0.60, 0.022)
      end
      mark(-0.10, 0.40, 0, 0.375, 0.018); mark(0, 0.375, 0.10, 0.40, 0.018)
    end
    gate(VOLC.gateIn, -1)
  end

  ---------------------------------------------------------------------------
  -- Hoehle
  ---------------------------------------------------------------------------

  local function hull()
    local n, holes = full() and 26 or 12, openings(55, 60, HALF)
    local dark = { rgb(120, 70, 84), rgb(98, 56, 76), rgb(142, 82, 84) }
    local glow = { rgb(214, 98, 56), rgb(196, 86, 58), rgb(228, 116, 62) }        -- unten scheint die Lava herauf
    local warm = { rgb(168, 80, 68), rgb(150, 70, 70), rgb(182, 90, 72) }
    for j = 1, #HULL - 1 do
      local lo, hi = HULL[j], HULL[j + 1]
      local set = (j == 1) and glow or (j == 2) and warm or dark
      for i, q in ipairs(sectors(n, holes)) do
        if not (j == HOLE_ROW and q[3]) then
          local function p(a, ring, k)
            -- Zeilen ohne Stollen bekommen etwas Unregelmaessigkeit, die Kanten der Loecher bleiben genau
            local rr = ring[1] - ((k < HOLE_ROW or k > HOLE_ROW + 1) and noise(floor((a % (2 * pi)) * 100 + 0.5), k) * 2.5 or 0)
            return V.x + cos(a) * rr, ring[2] - (k == #HULL and notch(a) or 0), V.z + sin(a) * rr
          end
          local x0, y0, z0 = p(q[1], hi, j + 1); local x1, y1, z1 = p(q[2], hi, j + 1)
          local x2, y2, z2 = p(q[2], lo, j); local x3, y3, z3 = p(q[1], lo, j)
          local c = set[floor(noise(i * 3, j * 5) * 3) + 1]
          r3d.add_quad(x0, y0, z0, x1, y1, z1, x2, y2, z2, x3, y3, z3, c, 170, 3)
        end
      end
    end
  end

  --- Stollen vom Tor bis in die Hoehle: Waende und Decke entlang der Bahn, innen ein Rahmen vor der Naht
  local function tunnel(gateSeg, dir)
    local segs = VOLC.route.segs
    local wall, roof = rgb(112, 74, 72), rgb(92, 60, 66)
    local i, last = gateSeg, nil
    while true do
      local j = i + dir * (full() and 2 or 3)
      local a, b = segs[i], segs[j]
      local function p(s, o, y) return s.wx + s.rx * o, s.wy + y, s.wz + s.rz * o end
      for side = -1, 1, 2 do
        local x0, y0, z0 = p(a, side * HALF, HEAD); local x1, y1, z1 = p(b, side * HALF, HEAD)
        local x2, y2, z2 = p(b, side * HALF, -1.2); local x3, y3, z3 = p(a, side * HALF, -1.2)
        r3d.add_quad(x0, y0, z0, x1, y1, z1, x2, y2, z2, x3, y3, z3, wall, 130, 3)
      end
      local x0, y0, z0 = p(a, -HALF, HEAD); local x1, y1, z1 = p(a, HALF, HEAD)
      local x2, y2, z2 = p(b, HALF, HEAD); local x3, y3, z3 = p(b, -HALF, HEAD)
      r3d.add_quad(x0, y0, z0, x1, y1, z1, x2, y2, z2, x3, y3, z3, roof, 130, 3)
      i, last = j, b
      if polar(b.wx, b.wz) < 53.5 then break end
    end
    frame(last, 0, HALF + 3.2, HEAD + 2.2, 4.6, rgb(150, 96, 84), rgb(128, 80, 76), 150)
  end

  --- Holzbahn mit Schienen. st: tex/col des Belags, rails = Mitten der Gleise, wall = Hoehe der Bande (nil = keine)
  local function track(rt, st)
    local segs, step = rt.segs, full() and 1 or 2
    local iron, plank, under = rgb(196, 204, 222), rgb(150, 98, 56), rgb(104, 66, 44)
    local i = rt.from
    while i < rt.to do
      local j = min(rt.to, i + step)
      if not segs[i].gap and segs[j].gap and not segs[i].launchBoost then j = i + 1 end      -- bis genau an die Kante
      local a, b = segs[i], segs[j]
      if not (a.gap or b.gap) then              -- ueber den Spruengen liegt keine Bahn
        local ya, yb = a.wy + 0.36, b.wy + 0.36
        local function pa(o, y) return a.wx + a.rx * o, ya + (y or 0), a.wz + a.rz * o end
        local function pb(o, y) return b.wx + b.rx * o, yb + (y or 0), b.wz + b.rz * o end
        local function strip(o0, o1, p0, p1, y0, y1, c, maxD, flg, tex, us)
          local x0, h0, z0 = pb(p0, y0); local x1, h1, z1 = pb(p1, y1); local x2, h2, z2 = pa(o1, y1); local x3, h3, z3 = pa(o0, y0)
          -- In der Spirale ist ein Bahnstueck in sich verdreht. Zwei grosse Dreiecke laegen dort bis zu 0,3 m neben der Fahrflaeche und
          -- schnitten Schienen, Turbofeld und Reifenspuren an. Darum so viele Streifen, dass hoechstens 2 cm bleiben.
          local twist = abs((p1 - p0) * sqrt((b.rx - a.rx) ^ 2 + (b.rz - a.rz) ^ 2) * a.ty) / 4
          local n = (tex and full() and a.ty) and min(12, floor(twist / 0.02) + 1) or 1
          if n > 1 then
            for k = 0, n - 1 do
              local u0, u1 = k / n, (k + 1) / n
              local ax, ay, az = pa(o0 + (o1 - o0) * u0, y0 + (y1 - y0) * u0); local cx, cy, cz = pa(o0 + (o1 - o0) * u1, y0 + (y1 - y0) * u1)
              local bx, by, bz = pb(p0 + (p1 - p0) * u0, y0 + (y1 - y0) * u0); local dx, dy, dz = pb(p0 + (p1 - p0) * u1, y0 + (y1 - y0) * u1)
              r3d.add_tri(bx, by, bz, dx, dy, dz, cx, cy, cz, c, maxD, flg, tex, us * u0, 0, us * u1, 0, us * u1, step)
              r3d.add_tri(bx, by, bz, cx, cy, cz, ax, ay, az, c, maxD, flg, tex, us * u0, 0, us * u1, step, us * u0, step)
            end
          elseif tex then R3H.addQuadTex(x0, h0, z0, x1, h1, z1, x2, h2, z2, x3, h3, z3, c, maxD, flg, tex, us, step)
          else r3d.add_quad(x0, h0, z0, x1, h1, z1, x2, h2, z2, x3, h3, z3, c, maxD, flg) end
        end
        -- Wo die Bahn noch auf der anderen liegt, nur den Teil daneben zeichnen
        local side = (i < (rt.from + rt.to) * 0.5) and rt.side or rt.sideB
        local ia, ib = min(a.hw, a.hw + a.apart), min(b.hw, b.hw + b.apart)
        local la, ra, lb, rb = -a.hw, a.hw, -b.hw, b.hw
        if side > 0 then la, lb = -ia, -ib else ra, rb = ia, ib end
        strip(la, ra, lb, rb, 0, 0, C.white, 170, 1, st.tex, st.us)
        if a.apart > 0.3 then
          if a.wy < -1.5 or a.wy > 0.8 then strip(-a.hw, a.hw, -b.hw, b.hw, -0.9, -0.9, under, 130, 1) end      -- Unterseite
          for s = -1, 1, 2 do
            local o, p = s * a.hw, s * b.hw
            local out = s * (st.wall and 0.5 or 0.3)
            local edge = (floor(i / 2) % 2 == 0) and st.edge or st.edge2
            if full() then
              strip(o, o + out, p, p + out, st.wall or 0.12, st.wall or 0.12, edge, 130, 3)                         -- Oberkante
              strip(o, o, p, p, st.wall or 0.12, -0.9, st.side or plank, 130, 1)                                       -- Bande
            else strip(o, o, p, p, st.wall or 0.5, -0.9, edge, 130, 3) end                                             -- Tab5: nur eine bunte Bande
          end
          for _, m in ipairs(st.rails) do
            for s = -1, 1, 2 do
              local o = m + s * 1.05
              if full() or m == st.rails[1] then strip(o - 0.16, o + 0.16, o - 0.16, o + 0.16, 0.24, 0.24, iron, 95, 9) end
            end
          end
        end
        if a.boost then strip(-a.hw * 0.4, a.hw * 0.4, -b.hw * 0.4, b.hw * 0.4, 0.09, 0.09, C.white, 150, 11, TX.TURBO, 1) end
      end
      i = j
    end
  end

  -- Pfosten von der Bahn bis in die Lava, wo darunter keine andere Bahn verlaeuft
  local function pillars(rt, gap, off)
    local c, c2 = rgb(150, 98, 56), rgb(116, 74, 46)
    local function free(x, y, z)
      for _, o in ipairs({ VOLC.route, VOLC.gold }) do
        for k = o.from, o.to, 2 do
          local q = o.segs[k]
          if q.wy < y - 5 and (q.wx - x) ^ 2 + (q.wz - z) ^ 2 < (o.hw + 1.4) ^ 2 then return false end
        end
      end
      return true
    end
    for i = rt.from + 6, rt.to - 6, gap do
      local s = rt.segs[i]
      if (s.wy < -7 or s.wy > 3 and s.wy < 44) and not s.gap and polar(s.wx, s.wz) < 52 and s.apart > 1 then
        for _, o in ipairs(off) do
          local x, z = s.wx + s.rx * o, s.wz + s.rz * o
          if free(x, s.wy, z) then r3d.add_box(x - 0.45, LAVA_Y, z - 0.45, x + 0.45, s.wy - 0.5, z + 0.45, c, c, c2, c2, 120, 60, 0) end
        end
      end
    end
  end

  local function lava()
    local n = full() and 6 or 3
    local d = 134 / n
    for i = 0, n - 1 do
      for k = 0, n - 1 do
        local x, z = V.x - 67 + i * d, V.z - 67 + k * d
        R3H.addQuadTex(x, LAVA_Y, z + d, x + d, LAVA_Y, z + d, x + d, LAVA_Y, z, x, LAVA_Y, z, C.white, 170, 3, TX.LAVA, d / 14, d / 14)
      end
    end
    for _, a in ipairs(full() and { 2.55, -2.35, 1.1, -0.75 } or { 2.55, -2.35 }) do      -- Lavafaelle an der Wand
      local r = 57
      local x, z, w = V.x + cos(a) * r, V.z + sin(a) * r, 4.2
      local rx, rz = -sin(a) * w, cos(a) * w
      R3H.addQuadTex(x - rx, 4, z - rz, x + rx, 4, z + rz, x + rx * 1.3, LAVA_Y, z + rz * 1.3, x - rx * 1.3, LAVA_Y, z - rz * 1.3, C.white, 170, 3, TX.LAVA, 1, 5)
    end
  end

  --- Lava-Abhang: Unter der Landekante stuerzt zwischen zwei Felsen Lava in den See
  local function cliff()
    local s, rock = VOLC.route.segs[VOLC.land], rgb(112, 70, 72)
    local function wall(o0, o1, tex)
      local y1, back = s.wy - 0.6, -0.4
      local x0, z0 = s.wx + s.rx * o0 + s.tx * back, s.wz + s.rz * o0 + s.tz * back
      local x1, z1 = s.wx + s.rx * o1 + s.tx * back, s.wz + s.rz * o1 + s.tz * back
      R3H.addQuadTex(x0, y1, z0, x1, y1, z1, x1, LAVA_Y, z1, x0, LAVA_Y, z0, tex and C.white or rock, 170, 3, tex and TX.LAVA or TX.ROCK, tex and 1.5 or 1, 5)
    end
    wall(-8.4, -5.2); wall(-5.2, 5.2, true); wall(5.2, 8.4)
  end

  --- Kristalle, Schatzinsel, Piratenwrack, Katzenschaedel (Modelle aus models3d_beach.lua), Laternen
  local function furnish()
    local id, big = G.M3.id, full()
    local function put(name, x, y, z, yaw, scale, maxD)
      if r3d.add_mesh and id[name] then r3d.add_mesh(id[name], x, y, z, yaw, scale, maxD or 130) end
    end
    local gems = { "gemA", "gemB", "gemC" }
    local spots = big and 22 or 8
    for k = 0, spots - 1 do                 -- am Ufer des Lavasees
      local a = k * 2 * pi / spots + noise(k, 2) * 0.12
      local r = 53 - noise(k, 5) * 3
      put(gems[k % 3 + 1], V.x + cos(a) * r, LAVA_Y - 0.5, V.z + sin(a) * r, k * 1.9, 9 + noise(k, 7) * 9)
    end
    for k = 0, big and 9 or 2 do            -- hoch an der Wand
      local a = k * 2.399 + 0.6
      put(gems[(k + 1) % 3 + 1], V.x + cos(a) * 57, -30 + noise(k, 3) * 16, V.z + sin(a) * 57, k, 7 + noise(k, 9) * 4)
    end
    put("treasure", 288, LAVA_Y, 349, -0.5, 1.5)
    if big then put("treasure", 322, LAVA_Y, 366, 2.0, 1.0) end
    put("wreck", 251, LAVA_Y - 0.5, 392, 1.15, 1.25)
    put("catskull", V.x - 57, -14, 366, pi / 2, 12, 170)
    if big then
      local rt = VOLC.route
      for i = VOLC.gateIn + 9, VOLC.top - 4, 9 do
        local s = rt.segs[i]
        for side = -1, 1, 2 do
          local o = side * (s.hw + 0.8)
          local x, z, free = s.wx + s.rx * o, s.wz + s.rz * o, true
          for _, q in pairs(VOLC.gold.segs) do if abs(q.wy - s.wy) < 6 and (q.wx - x) ^ 2 + (q.wz - z) ^ 2 < 36 then free = false end end
          -- Auf der Innenseite der Kurve schoebe sich eine hohe Laterne zwischen Kamera und Kart: dort nur kniehoch
          local q = rt.segs[i + 3]
          local inner = side * (s.tz * (q.tx - s.tx) - s.tx * (q.tz - s.tz)) > 0.02
          if free and not s.gap then put("lantern", x, s.wy + 0.2, z, atan(s.tx, s.tz), inner and 0.42 or 1.0, 110) end
        end
      end
    end
  end

  --- Alles, was fest steht. Nach ROUTES.add und vor r3d.finalize() aufrufen.
  function VOLC.build()
    if r3d.interior then r3d.interior(true) end
    hull()
    lava()
    cliff()
    tunnel(VOLC.gateIn, 1)
    track(VOLC.route, { tex = TX.BOARDS, us = 2, rails = { -3.2, 3.2 }, wall = 1.0, edge = C.red, edge2 = col.cream })
    track(VOLC.gold, { tex = TX.BOARDS, us = 1, rails = { 0 }, edge = C.gold, edge2 = col.white, side = rgb(214, 150, 40) })
    G.ROUTES.paint(VOLC.gold, { col = C.white, edge = C.gold, signOnly = true })
    pillars(VOLC.route, full() and 7 or 16, full() and { -5.4, 5.4 } or { 0 })
    pillars(VOLC.gold, full() and 7 or 14, { 0 })
    furnish()
    if r3d.interior then r3d.interior(false) end
  end

  ---------------------------------------------------------------------------
  -- Laufzeit
  ---------------------------------------------------------------------------

  -- Geraeusche: einmal pro Spielsitzung laden (sfx.load_wav belegt dauerhaft einen WAV-Platz)
  function VOLC.loadSounds()
    if VOLC.wav or not (sfx and sfx.load_wav) then return end
    VOLC.wav = { rumble = sfx.load_wav("audio/snd_k12_rumble.wav"), burst = sfx.load_wav("audio/snd_k12_burst.wav") }
  end
  local function play(key, fallback)
    local id = VOLC.wav and VOLC.wav[key]
    if id and sfx.play_wav then sfx.play_wav(id, false) else sfx.play(fallback) end
  end

  function VOLC.reset()
    VOLC.active, VOLC.openT, VOLC.shakeAt, VOLC.warned = false, 0, nil, false
    VOLC.route.open, VOLC.gold.open = false, false
    for _, r in ipairs(G.racers or {}) do r.lore = nil end
  end

  --- Finale: Der Berg geht auf.
  function VOLC.erupt()
    VOLC.active = true
    VOLC.route.open, VOLC.gold.open = true, true
    G.camShake = max(G.camShake or 0, 0.5)
    play("burst", "bump")
  end

  --- Je Physikschritt: Tore, Grummeln in der vorletzten Runde, eigener Fahrer wird ausgespuckt
  function VOLC.update(dt, now, pl)
    if VOLC.active then
      VOLC.openT = min(1, VOLC.openT + dt / OPEN_TIME)
      local si = pl and pl.route == VOLC.route and floor(pl.z / G.SEG_LEN) + 1 or 0
      if si > VOLC.top and VOLC.spatLap ~= pl.lap then
        VOLC.spatLap = pl.lap
        G.camShake = max(G.camShake or 0, 0.45)
        play("burst", "boost")
      end
      return
    end
    VOLC.spatLap = nil
    if G.state ~= "race" or G.TOTAL_LAPS < 3 or G.ROUTES.raceLap() ~= G.TOTAL_LAPS - 1 then return end
    if not VOLC.shakeAt then VOLC.shakeAt = now + 7 end
    if now >= VOLC.shakeAt then
      VOLC.shakeAt = now + GRUMBLE
      VOLC.puffAt = now
      G.camShake = max(G.camShake or 0, 0.22)
      play("rumble", "hiss")
      if not VOLC.warned then
        VOLC.warned = true
        G.showBubble("GRUMMEL ... WAS HAT DER VULKAN?", 2.2, C.orange)
      end
    end
  end

  --- Hoehle und Insel sehen einander nur durch Tor und Krater. Je Kamera nur zeichnen, was sichtbar sein kann.
  function VOLC.chooseView(cx, cy, cz)
    if not r3d.view_group then return end
    local view = 0                                                    -- draussen
    local d = polar(cx, cz)
    local s = VOLC.route.segs[VOLC.gateIn]
    local toGate = sqrt((s.wx - cx) ^ 2 + (s.wz - cz) ^ 2)
    if cy < V.h and d < conePoint(0, G.clamp(cy / V.h, 0, 1)) - V.x then       -- im Berg
      view = (d < 62 and cy < -8 or (toGate > 45 or cy > 14) and cy < V.h - 6) and 2 or 1
    elseif VOLC.openT > 0 and (toGate < 75 or d < 45 and cy > V.h - 12) then view = 1
    end
    r3d.view_group(view)
  end

  -- Lore unter Kart r, vom Tor bis zur Kante des Lava-Abhangs. Sie steht wie das Kart darin (Lenken, Driften).
  -- Beim Sprung schiesst sie unter dem Kart voraus, prallt unter der Landekante an die Felswand und stuerzt in den
  -- Abgrund, so sieht man sie fallen. Wer danach noch einmal springen muss, faehrt schon ohne sie.
  local function pushLore(r, now, near)
    local id, si, L = G.M3.id.lore, floor(r.z / G.SEG_LEN) + 1, r.lore
    local inside = r.route and r.route.zone == 8
    if L and L.off and L.lap ~= r.lap then r.lore, L = nil, nil end
    if inside and si >= VOLC.cartIn and si < VOLC.lip and not (L and L.off) then
      local x, y, z, tx, ty, tz = G.evalTrack3D(r.z, r.x, r.route)
      local own = r == G.viewer
      local yaw = own and G.cam3dYaw + G.ANIM.yaw(r) or atan(tx, tz) + G.ANIM.yaw(r, 0)
      L = L or {}
      r.lore = L
      L.x, L.y, L.z, L.yaw, L.vx, L.vz, L.lap = x, y + 0.42, z, yaw, tx * LORE_SPEED, tz * LORE_SPEED, r.lap
      if near(x, y, z, 120) then
        r3d.mesh(id, x, L.y, z, yaw, LORE, -math.asin(G.clamp(ty, -1, 1)) * cos(yaw - atan(tx, tz)), sin(now * 21 + r.z) * 0.015)
      end
    elseif L then
      if not L.off then
        L.off = now
        if r.isPlayer and not r.finished then play("rumble", "bump") end
      end
      -- Erst nach der Landung melden, im Sprung steht dort noch der Hinweis der Rampe
      if inside and si > VOLC.land and not L.said then
        L.said = true
        if r.isPlayer and not r.finished then G.showBubble("TSCHUESS, LORE! JETZT AUF EIGENEN RAEDERN!", 1.6, C.gold) end
      end
      local t = now - L.off
      if t > LORE_FALL then return end
      local go = min(t, LORE_HIT) - max(0, t - LORE_HIT) * 0.12             -- Weg voraus, nach dem Aufprall etwas zurueck
      local off = min(t, LORE_HIT) * 0.24                                   -- leicht zur Seite, sonst verdeckt sie das Kart
      local x, y, z = L.x + L.vx * go + L.vz * off, max(LAVA_Y - 2, L.y + 6 * t - 14 * t * t), L.z + L.vz * go - L.vx * off
      if near(x, y, z, 120) then r3d.mesh(id, x, y, z, L.yaw + t * 0.6, LORE, t * 3.4, t * 1.1) end
    end
  end

  --- Bewegliche Modelle: Felstor, Lavasee im Krater, Lava auf der Bruecke mit Schranke, Loren unter den Karts
  function VOLC.pushMeshes(now, near)
    local id, rt = G.M3.id, VOLC.route
    if id.rockdoor and VOLC.openT < 1 then
      local shake = VOLC.active and sin(game.time() * 60) * 0.12 or 0
      do
        local s = rt.segs[VOLC.gateIn]
        if near(s.wx, 5, s.wz, 260) then r3d.mesh(id.rockdoor, s.wx + s.rx * shake, s.wy - VOLC.openT * 12, s.wz + s.rz * shake, atan(s.tx, s.tz), 1) end
      end
    end
    if id.lavapool and VOLC.openT < 1 then      -- beim Ausbruch laeuft der Krater leer, dann ist der Weg frei
      r3d.mesh(id.lavapool, V.x, V.h - 11 - VOLC.openT * 14, V.z, 0, 2.15)
    end
    local b = G.segs[rt.from + LAVA_MOUTH]
    if VOLC.active and near(b.wx, b.wy, b.wz, 190) then
      if id.boom then r3d.mesh(id.boom, b.wx + b.rx * (b.hw + 0.6), b.wy + 2.0, b.wz + b.rz * (b.hw + 0.6), atan(b.tx, b.tz), b.hw * 1.05, 0, -(1 - VOLC.openT) * 1.3) end
      if id.lavapool then
        local m = G.segs[segAt((env.BRIDGE_A + env.BRIDGE_B) / 2)]
        r3d.mesh(id.lavapool, m.wx, m.wy - 1.2 + 1.9 * VOLC.openT + sin(game.time() * 2) * 0.06, m.wz, atan(m.tx, m.tz), 1)
      end
    end
    if VOLC.active and id.lore then
      for _, r in ipairs(G.racers) do pushLore(r, now, near) end
    end
  end

  --- Lavafontaene ueber dem Krater, Blasen im See. dot(x, y, z, Groesse, Farbe, hoechstens) malt einen Punkt.
  function VOLC.draw(now, vis, dot)
    if VOLC.active and (G.cam3dY or 0) > -3 and vis(V.x, V.z, 330) then
      for k = 0, full() and 21 or 9 do
        local t = (now * 0.42 + k * 0.137) % 1
        local a, out = k * 2.399, 5 + (k * 7 % 11)
        dot(V.x + cos(a) * out * t * 1.8, V.h + 62 * t * (1.15 - t) - 2, V.z + sin(a) * out * t * 1.8, 1.7 - t * 0.9, (k % 3 == 0) and C.gold or (k % 3 == 1) and C.orange or C.red, 9)
      end
    end
    if (G.cam3dY or 0) < 2 and polar(G.cam3dX or 0, G.cam3dZ or 0) < 60 then
      for k = 0, full() and 25 or 8 do       -- Funken steigen auf
        local t = (now * (0.10 + (k % 4) * 0.02) + k * 0.23) % 1
        local a, r = k * 2.399, 8 + (k * 13 % 44)
        dot(V.x + cos(a) * r + sin(now + k) * 1.5, LAVA_Y + t * 52, V.z + sin(a) * r, 0.24 * (1 - t) + 0.05, (k % 2 == 0) and C.gold or C.orange, 4)
      end
    end
  end

  return VOLC
end
