-- Lola-Kart 3D · Strecke 13: "Burg Schnurrstein"
--
-- Vorbild ist die Dischinger Burg bei Stuttgart-Weilimdorf: Grundriss nach der Tafel vor Ort, Gelaende nach dem
-- Hoehenmodell DGM1 (Datenquelle: LGL, www.lgl-bw.de, dl-de/by-2-0). Eine Runde durch die fertige Burg:
--   Turnierwiese auf der Ebene -> Holzbruecke ueber Waelle und Graben -> um den Hof und durchs Burgtor -> durch die Tuer
--   des Wohnhauses in den Rittersaal (innen groesser als aussen, ueber die gedeckte Tafel) -> Kueche -> Wendelrampe um den
--   Schatz im Turm hinauf -> Wehrgang -> Sprung mit dem Schirm ins Lindental -> am Bach entlang -> Weinberg hinauf.
--
-- Was sich veraendert (core/events.lua):
--   Runde 1   Die Burg ist eine Ruine wie heute. Alle fahren die Umleitung: Treppe hinunter durch den Graben, dann den
--             Biketrail am Westhang hinab (Schanzen aus Staemmen, Huehner, Foerster).
--   Mitte     Die Burg wird in einer Staubwolke wieder aufgebaut, jetzt geht es hindurch.
--   Finale    Belagerung bei Fackellicht: Katapulte werfen Kohlkoepfe und Wollknaeuel.
-- Abkuerzungen (core/routes.lua):
--   3 Pfoten  MUTPROBE    vom Biketrail mit einem Sprung ueber die Talstrasse und den Bach, eine Katzenjury gibt Noten
--   2 Pfoten  GEHEIMGANG  vom Hof durch die Mauer in die Kueche, die orange Katze verlangt als Raubritter Wegezoll
--   1 Pfote   HUEHNERHOF  am Weinberg durch den Stall, Miau oeffnet die Klappe
--
-- Zwei Schnitte: Innenraeume liegen tief unter der Burg an einem eigenen Ort (IN_Y). An der dunklen Tuer springt die Strecke
-- dorthin (seg.cut, G.trackCuts), im dunklen Gang merkt man davon nichts.
-- Ruine und Burg stehen am selben Fleck: Alles, was nur zur Burg gehoert, ist mit r3d.interior() markiert und wird in
-- Runde 1 mit r3d.view_group(0) weggelassen.
--
-- Weitere Teile: tracks/track13_kit.lua (Bauteile), track13_castle.lua (Gelaende, Wald, Ruine, Burg), track13_halle.lua
-- (Saal, Kueche, Turm), render/folk_castle.lua (Figuren). Registrierung und Sprueche: data/track13_burg_data.lua.
-- Aufbau: 1. Konstanten  2. Bilder, Texturen  3. Bahnen  4. Fahrbahn malen  5. Streckenbau  6. Laufzeit  7. Zeichnen
return function(G)
  local C, R3H = G.C, G.R3H
  local floor, sqrt, sin, cos, abs, min, max, pi = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max, math.pi

  local S13 = {}
  G.S13 = S13

  ---------------------------------------------------------------------------
  -- 1. Konstanten
  ---------------------------------------------------------------------------
  local NUM_SEGS = 500
  local OX, OZ = 260, 320                 -- Burg-Koordinaten -> Welt
  local IN_Y, IN_Z = -1000, -60           -- Boden der Innenraeume, Verschiebung des Saals in z
  S13.OX, S13.OZ, S13.IN_Y, S13.IN_Z = OX, OZ, IN_Y, IN_Z
  local JUMP_WALL, JUMP_DARE = 1, 2
  local REBUILD_AT = 446                  -- Segment auf dem Weinberg, an dem der Fuehrende die Umleitung schliesst
  local RAISE_AT = 24                     -- ab hier sieht der Spieler in Runde 2 die Burg aus der Staubwolke wachsen

  -- Zonen: Name in data/track13_burg_data.lua, halbe Fahrbahnbreite
  local MEADOW, BRIDGE, COURT, HALL, KITCHEN, TOWER, WALK, VALLEY, HILL, RUIN, TRAIL = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11
  S13.Z = { MEADOW = MEADOW, BRIDGE = BRIDGE, COURT = COURT, HALL = HALL, KITCHEN = KITCHEN, TOWER = TOWER, WALK = WALK, VALLEY = VALLEY, HILL = HILL, RUIN = RUIN, TRAIL = TRAIL }

  -- Stuetzpunkte { x, z, y, halbe Breite, Zone } in Burg-Koordinaten. Drei Stuecke, dazwischen die beiden Schnitte.
  local OUT = {
    { -90, -205, 22, 7.6, MEADOW }, { -55, -208, 21.4, 7.6, MEADOW }, { -15, -208, 21, 7.6, MEADOW }, { 25, -204, 20.6, 7.4, MEADOW }, { 60, -188, 20, 7, MEADOW },
    { 79, -160, 20, 6.8, BRIDGE }, { 76, -126, 18, 6.6, BRIDGE }, { 69, -96, 12, 6.6, BRIDGE }, { 66, -70, 5, 6.6, BRIDGE }, { 65, -46, .6, 6.6, BRIDGE },
    { 65, -28, .2, 6.6, COURT }, { 65, -6, .2, 6.6, COURT }, { 65, 18, .2, 6.6, COURT }, { 64.4, 38, .2, 6.4, COURT }, { 58.5, 57, .2, 6.2, COURT }, { 45, 68.5, .2, 6.2, COURT },
    { 30, 67, .2, 6.2, COURT }, { 19, 56, .2, 6, COURT }, { 14.6, 42, .2, 5.6, COURT }, { 13.6, 28, .2, 5.4, COURT }, { 13.4, 14, .2, 5, COURT }, { 13.4, -2, .2, 4.6, COURT },
  }
  local INSIDE = {                        -- Saalkoordinaten: x quer, z laengs, y ueber dem Boden
    { 0, -20, 0, 5, HALL }, { 0, -6, 0, 5.4, HALL }, { 0, 10, 0, 6.4, HALL }, { 0, 21, 0, 6.6, HALL }, { 0, 35, 5, 6.6, HALL }, { 0, 56, 5, 6.6, HALL }, { 0, 77, 5, 6.6, HALL },
    { 0, 92, 0, 6.6, HALL }, { 0, 110, 0, 6.4, HALL }, { 0, 128, 0, 5.8, HALL }, { 1, 146, 0, 6.2, KITCHEN }, { 10, 164, 0, 6.2, KITCHEN }, { 28, 175, 0, 6, KITCHEN }, { 50, 177, 0, 5.4, TOWER },
  }
  local HELIX = { x = 50, z = 206, r = 29, y = 36, turns = 1.25 }
  local ROOF = {
    { -53, 26, 38.6, 4.6, WALK }, { -53, 10, 38.6, 4.6, WALK }, { -52.4, -5, 38.6, 4.8, WALK }, { -46, -21, 38.6, 5, WALK }, { -31, -30.4, 38.6, 5, WALK }, { -9, -32, 38.6, 5, WALK },
    { 14, -31, 38.6, 5, WALK }, { 40, -29, 38.6, 5, WALK }, { 66, -23, 34, 6, WALK }, { 98, -12, 10, 7, VALLEY }, { 132, 0, -32, 7.4, VALLEY },
    { 154, 10, -44, 7.2, VALLEY }, { 174, 30, -54, 7, VALLEY }, { 188, 62, -65, 7, VALLEY }, { 186, 100, -74, 7, VALLEY }, { 166, 134, -79, 7, VALLEY }, { 130, 151, -80, 7, VALLEY },
    { 85, 152, -80, 7, VALLEY }, { 40, 148, -80.5, 7, VALLEY }, { -5, 150, -80, 7, VALLEY }, { -50, 148, -77, 7, VALLEY }, { -95, 130, -70, 7, VALLEY },
    { -135, 98, -60, 6.8, HILL }, { -166, 55, -48, 6.8, HILL }, { -182, 5, -34, 6.8, HILL }, { -184, -50, -17, 6.8, HILL }, { -176, -105, 0, 6.8, HILL }, { -158, -155, 13, 7, HILL },
    { -128, -188, 20, 7.4, HILL }, { -90, -205, 22, 7.6, MEADOW },
  }
  local LIP, LANDING = { 40, -29 }, { 132, 0 }

  -- Umleitung in Runde 1: { x, z, y, Zone }
  local RUIN_PTS = {
    { -30, -203, 21, RUIN }, { -10, -186, 20.6, RUIN }, { -2, -162, 21.6, RUIN }, { 0, -136, 15.8, RUIN }, { 2, -114, 18.2, RUIN }, { 3, -98, 13.6, RUIN }, { 3, -82, 5.5, RUIN }, { 1, -66, -5, RUIN },
    { -6, -52, -11.6, RUIN }, { -20, -44, -11, RUIN }, { -40, -35, -9, RUIN }, { -60, -18, -7, RUIN }, { -70, 6, -7.5, TRAIL }, { -67, 32, -10, TRAIL }, { -50, 56, -14, TRAIL }, { -24, 74, -18, TRAIL },
    { 6, 84, -22, TRAIL }, { 38, 90, -28, TRAIL }, { 70, 93, -37, TRAIL }, { 102, 96, -48, TRAIL }, { 130, 103, -58, TRAIL }, { 150, 117, -67, TRAIL }, { 153, 133, -74, TRAIL }, { 138, 146, -78, TRAIL },
  }
  local DARE_PTS = {
    { -12, 92, -27 }, { -8, 112, -40 }, { -10, 132, -50 }, { -13, 156, -58 }, { -18, 184, -70 }, { -24, 208, -80 }, { -36, 222, -81 }, { -54, 225, -81 }, { -70, 208, -80 }, { -77, 184, -78 }, { -90, 160, -75 },
  }
  local DARE_LIP, DARE_LAND = { -10, 132 }, { -24, 208 }
  local COOP_PTS = { { -158, 10, -34 }, { -141, -30, -18 }, { -130, -75, -1 }, { -128, -120, 11 }, { -127, -152, 17 } }

  ---------------------------------------------------------------------------
  -- 2. Bilder, Texturen
  ---------------------------------------------------------------------------
  local K = game.load_module("tracks/track13_kit.lua")(G, OX, OZ)
  local T = K.T
  S13.K = K
  local CASTLE = game.load_module("tracks/track13_castle.lua")(G, S13, K)
  local HALLE = game.load_module("tracks/track13_halle.lua")(G, S13, K)
  S13.castle, S13.halle = CASTLE, HALLE
  local LIFE = game.load_module("tracks/track13_leben.lua")(G, S13, K)
  S13.towerX, S13.towerZ = HELIX.x, HELIX.z + IN_Z

  local function full() return G.detail3d >= 2 end

  function S13.loadAssets()
    local spr = R3H.spr
    if spr.s13Ready then return end
    spr.s13Ready = true
    spr.glider = spr.glider or gfx.load_sprite("sprites/prop_glider.png")
    spr.s13Pano = gfx.load_sprite("sprites/pano_track6.png")
    if not G.FOLK.active() then                              -- ohne 3D-Figuren: gemalte Zuschauer und ein gemaltes Huhn
      for _, k in ipairs({ "a", "b", "c" }) do spr["s13Fans" .. k] = gfx.load_sprite("sprites/prop_k9_fans_" .. k .. ".png") end
      spr.huhn = gfx.load_sprite("sprites/prop_b13_huhn.png")
    end
  end

  function S13.unloadAssets()
    -- Gelaende, Wege und Belagerung freigeben, das Tab5 hat nur 5 MB fuer Lua
    for _, k in ipairs({ "ruin", "secret", "dare", "coop", "hops", "nextOf", "mapXf", "torches", "catapults", "shots" }) do S13[k] = nil end
    CASTLE.release()
    local spr = R3H.spr
    if not spr.s13Ready then return end
    spr.s13Ready = false
    for _, k in ipairs({ "s13Pano", "s13Fansa", "s13Fansb", "s13Fansc", "huhn" }) do
      if spr[k] and gfx.free_sprite then gfx.free_sprite(spr[k]) end
      spr[k] = nil
    end
  end

  local function initTextures()
    if not (r3d and r3d.gen_tex) then return end
    local rgb = gfx.rgb
    local function tex(slot, name, preset, a, b, kind, relief)
      if not (r3d.load_tex and r3d.load_tex(slot, "sprites/tex_b13_" .. name .. ".png")) then r3d.gen_tex(slot, preset, a, b) end
      if kind and r3d.set_tex_surface then r3d.set_tex_surface(slot, kind, relief, 0, 0) end
    end
    tex(T.WALL, "wall", "concrete", rgb(206, 190, 160), rgb(180, 164, 136), "stone", 0.35)
    tex(T.RUIN, "ruin", "concrete", rgb(170, 158, 134), rgb(140, 130, 112), "stone", 1.1)
    tex(T.LEAF, "leaf", "lawn", rgb(170, 122, 70), rgb(196, 146, 84), "grass", 0.9)
    tex(T.GRASS, "grass", "lawn", rgb(126, 160, 80), rgb(144, 178, 92), "grass", 1.0)
    tex(T.CARPET, "carpet", "concrete", rgb(200, 50, 54), rgb(180, 40, 46), "grass", 0.3)
    tex(T.GOLD, "gold", "sand", rgb(250, 206, 70), rgb(214, 150, 40), "stone", 0.8)
    tex(T.COB, "cobble", "concrete", rgb(170, 162, 150), rgb(146, 138, 128), "stone", 0.9)
    r3d.gen_tex(T.WOOD, "wood", rgb(176, 126, 80), rgb(142, 98, 60))
    r3d.gen_tex(T.ROOF, "roof", rgb(196, 82, 54), rgb(172, 66, 46))
    r3d.gen_tex(T.PLASTER, "concrete", rgb(246, 238, 218), rgb(236, 226, 202))
    r3d.gen_tex(T.DIRT, "sand", rgb(190, 160, 118), rgb(170, 138, 98))
    if not full() then r3d.gen_tex(T.PUDDLE, "water", rgb(150, 176, 190), rgb(112, 140, 156)) end      -- auf Android malt SHAPES.puddle
    r3d.gen_tex(T.TURBO, "turbo_chevron", rgb(255, 96, 140), rgb(255, 238, 200))
    if r3d.set_tex_scroll then r3d.set_tex_scroll(T.TURBO, 0.0, 2.50) end
  end

  ---------------------------------------------------------------------------
  -- 3. Bahnen
  ---------------------------------------------------------------------------
  local function catmull(p0, p1, p2, p3, t, k)
    local t2, t3 = t * t, t * t * t
    return 0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2 + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3)
  end
  local function mirror(a, b) local o = {} for k = 1, 4 do o[k] = 2 * a[k] - b[k] end return o end

  --- Linie dicht abtasten: { x, z, y, hw, Zone, Weg }. before/after = Nachbarpunkte ausserhalb (sonst gerade verlaengert),
  --- round = so oft wird sie geglaettet, damit enge Kurven gleichmaessig rund werden
  local function dense(P, before, after, round)
    local out, len = {}, 0
    local function add(x, z, y, hw, zone)
      local l = out[#out]
      if l then len = len + sqrt((x - l[1]) ^ 2 + (z - l[2]) ^ 2 + (y - l[3]) ^ 2) end
      out[#out + 1] = { x, z, y, hw, zone, len }
    end
    for i = 1, #P - 1 do
      local a, b = P[i], P[i + 1]
      local p0, p3 = P[i - 1] or before or mirror(a, b), P[i + 2] or after or mirror(b, a)
      for s = 0, 15 do
        local t = s / 16
        add(catmull(p0, a, b, p3, t, 1), catmull(p0, a, b, p3, t, 2), catmull(p0, a, b, p3, t, 3), a[4] + (b[4] - a[4]) * t, t < .5 and a[5] or b[5])
      end
    end
    local e = P[#P]
    add(e[1], e[2], e[3], e[4], e[5])
    if round then
      for _ = 1, round do
        local px, pz = out[14][1], out[14][2]          -- die Enden bleiben, dort schliesst das naechste Stueck an
        for i = 15, #out - 15 do
          local o, q = out[i], out[i + 1]
          local x, z = o[1], o[2]
          o[1], o[2] = x * .5 + (px + q[1]) * .25, z * .5 + (pz + q[2]) * .25
          px, pz = x, z
        end
      end
      len = 0
      for i = 2, #out do
        local a, b = out[i - 1], out[i]
        len = len + sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2 + (b[3] - a[3]) ^ 2)
        b[6] = len
      end
    end
    return out, len
  end

  local function insideLine()
    local P = {}
    for i, p in ipairs(INSIDE) do P[i] = { p[1], p[2] + IN_Z, p[3] + IN_Y, p[4], p[5] } end
    -- die Tafel hat gerade Rampen: Hoehen zwischen den Punkten nicht ueberschwingen lassen
    local line = dense(P)
    for _, q in ipairs(line) do
      local z = q[2] - IN_Z
      if z < 128 then q[3] = IN_Y + 5 * G.clamp((z - 22) / 12, 0, 1) * G.clamp((92 - z) / 12, 0, 1) else q[3] = IN_Y end
    end
    local H, n = HELIX, 90
    for k = 1, n do                       -- im Turm links herum hinauf, um den Schatz
      local a = -pi / 2 + k / n * H.turns * 2 * pi
      line[#line + 1] = { H.x + cos(a) * H.r, H.z + sin(a) * H.r + IN_Z, IN_Y + H.y * k / n, 5.2, TOWER, 0 }
    end
    local a = -pi / 2 + H.turns * 2 * pi
    local x, z, dx, dz = H.x + cos(a) * H.r, H.z + sin(a) * H.r, -sin(a), cos(a)
    for k = 1, 9 do line[#line + 1] = { x + dx * k * 2, z + dz * k * 2 + IN_Z, IN_Y + H.y, 5.0, TOWER, 0 } end
    local len = 0
    for i = 2, #line do
      local p, q = line[i - 1], line[i]
      len = len + sqrt((q[1] - p[1]) ^ 2 + (q[2] - p[2]) ^ 2 + (q[3] - p[3]) ^ 2)
      q[6] = len
    end
    return line, len
  end

  --- Punkt einer dichten Linie bei Weg d, j = Suchbeginn
  local function pointAt(line, d, j)
    while j < #line - 1 and line[j + 1][6] < d do j = j + 1 end
    local a, b = line[j], line[j + 1]
    local t = G.clamp((d - a[6]) / max(1e-4, b[6] - a[6]), 0, 1)
    return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, a[4] + (b[4] - a[4]) * t, t < .5 and a[5] or b[5], j
  end

  local function tangents(segs, from, to, nextOf)
    for i = from, to do
      local s, q = segs[i], nextOf(i)
      local dx, dy, dz = q.wx - s.wx, q.wy - s.wy, q.wz - s.wz
      local len, h = max(0.001, sqrt(dx * dx + dy * dy + dz * dz)), max(0.001, sqrt(dx * dx + dz * dz))
      s.ds, s.tx, s.ty, s.tz, s.rx, s.rz = len, dx / len, dy / len, dz / len, dz / h, -dx / h
      s.yaw, s.y = math.atan(dx, dz), s.wy * 25.0
    end
  end

  local function buildSegments()
    local A, lenA = dense(OUT, ROOF[#ROOF - 1], nil, 120)
    local B, lenB = insideLine()
    local D, lenD = dense(ROOF, nil, OUT[2], 40)
    local total = lenA + lenB + lenD
    local nA = floor(lenA / total * NUM_SEGS + .5)
    local nB = floor(lenB / total * NUM_SEGS + .5)
    local segs = {}
    G.segs, G.boxRespawn, G.vacuums, G.dynObs = segs, {}, {}, {}
    for part, e in ipairs({ { A, lenA, nA }, { B, lenB, nB }, { D, lenD, NUM_SEGS - nA - nB } }) do
      local line, len, n, j, base = e[1], e[2], e[3], 1, #segs
      for k = 0, n - 1 do
        local x, z, y, hw, zone
        x, z, y, hw, zone, j = pointAt(line, len * k / n, j)
        local inside = part == 2
        segs[base + k + 1] = {
          wx = x + OX, wy = y, wz = z + OZ, hw = hw, tx = 0, ty = 0, tz = 1, rx = 1, rz = 0, yaw = 0, ds = 3.0, dYaw = 0, curve = 0, y = 0, propL = 0, propR = 0,
          boost = false, boostLane = 0, puddle = false, puddleLane = 0, jumpRamp = false, rampLane = 0, glide = false, gap = false, jumpId = nil, launchBoost = false,
          hasBoxes = false, zone = zone, tunnel = inside and 3 or 0, inside = inside or nil, part = part, solidGround = true, wallL = 1.05, wallR = 1.05,
        }
      end
      if part < 3 then                    -- Schwelle am Ende des Stuecks
        local x, z, y, hw = pointAt(line, len, 1)
        local s = segs[#segs]
        s.cut, s.stop = true, { wx = x + OX, wy = y, wz = z + OZ, hw = hw }
      end
    end
    S13.cutIn, S13.cutOut = nA, nA + nB
    local function nextOf(i) return segs[i].stop or segs[i % NUM_SEGS + 1] end
    S13.nextOf = nextOf
    tangents(segs, 1, NUM_SEGS, nextOf)
    for i = 1, NUM_SEGS do
      local d = segs[i].cut and 0 or (segs[i % NUM_SEGS + 1].yaw - segs[i].yaw + pi) % (2 * pi) - pi
      segs[i].dYaw, segs[i].curve = d, G.clamp(d * 24.0, -4.4, 4.4)
      local e = segs[i].stop
      if e then e.rx, e.rz, e.tx, e.ty, e.tz = segs[i].rx, segs[i].rz, segs[i].tx, segs[i].ty, segs[i].tz end
    end
    G.trackCuts = { [S13.cutIn] = segs[S13.cutIn], [S13.cutOut] = segs[S13.cutOut] }
    return segs
  end

  --- Segment von segs[lo..hi], das dem Punkt (x, z) in Burg-Koordinaten am naechsten liegt
  local function near(segs, lo, hi, x, z)
    local best, bi = 1e18, lo
    for i = lo, hi do
      local s = segs[i]
      local d = s and (s.wx - OX - x) ^ 2 + (s.wz - OZ - z) ^ 2 or 1e18
      if d < best then best, bi = d, i end
    end
    return bi
  end
  S13.near = near

  --- Sprung von iA nach iB: Wurfparabel mit der Steigung slope, ab dem Weg dDep traegt der Schirm (dann wirkt nur noch
  --- glideK der Schwerkraft). Dazwischen gibt es keine Fahrbahn. Wie im Vulkan (tracks/track12_volcano.lua).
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
      local s, e, t = segs[i], max(0, dist[i] - dDep), min(dist[i], dDep)
      s.wy = y0 + slope * t - k * t * t + (slope - 2 * k * dDep) * e - glideK * k * e * e
      s.gap, s.ballistic, s.jumpId, s.shadowY = true, true, jump, shadowY
      s.solidGround, s.wallL, s.wallR = nil, nil, nil
    end
    segs[iA].launchBoost, segs[iA].ballistic, segs[iA].jumpId = true, true, jump
  end

  --- Rampe vor einer Kante: hebt die letzten n Segmente bis zur Hoehe h an, unten sanft, oben gerade
  local function kicker(segs, lip, n, h)
    for k = 0, n do
      local s, t = segs[lip - n + k], k / n
      s.kickBase, s.kicker = s.wy, true
      s.wy = s.wy + h * t ^ 1.5
    end
  end

  local function slopes(segs, from, to)
    for i = from, to do
      local p, q, s = segs[i - 1], segs[i + 1], segs[i]
      if p and q and not s.cut and p.part == s.part and q.part == s.part then
        local dx, dy, dz = q.wx - p.wx, q.wy - p.wy, q.wz - p.wz
        local l = sqrt(dx * dx + dy * dy + dz * dz)
        s.tx, s.ty, s.tz = dx / l, dy / l, dz / l
      end
    end
  end

  local function addFeatures(segs)
    local a, b = S13.cutIn, S13.cutOut
    local lip, land = near(segs, b + 1, NUM_SEGS, LIP[1], LIP[2]), near(segs, b + 1, NUM_SEGS, LANDING[1], LANDING[2])
    S13.lip, S13.land = lip, land
    kicker(segs, lip, 4, 3.2)
    flight(segs, lip, land, .42, 46, .45, JUMP_WALL, 0.4)
    for i = lip + 1, land - 1 do segs[i].shadowY = nil end
    slopes(segs, lip - 5, land + 1)
    segs[lip].launchTxt = "VOM WEHRGANG INS TAL!"
    R3H.jumps = { [JUMP_WALL] = { respawnSeg = lip - 9, minSpd = 0, landHalfX = 9 } }
    for i = b + 1, b + 7 do segs[i].kicker = true end          -- hinter dem Schnitt keine Absprungstelle suchen
    for i = 1, NUM_SEGS do
      local s = segs[i]
      if s.wy < -5 and not s.inside or s.ty < -0.12 then s.coaster = true end
      if s.inside then
        local z = s.wz - OZ - IN_Z
        s.camMaxY = z < 4 and IN_Y + 7.6 or s.zone == KITCHEN and IN_Y + 15 or s.zone == TOWER and s.wy + 6.8 or IN_Y + 24
        if z >= 116 and z < 140 and s.zone ~= TOWER then s.camMaxY = IN_Y + 8.4 end
      end
    end
    for i = a - 3, a do segs[i].camMaxY = 7.0 end              -- unter dem Tuersturz
    local outs = near(segs, 1, a, 13.6, 28)
    for i = outs - 4, outs + 6 do segs[i].camMaxY = min(segs[i].camMaxY or 99, 9.5) end       -- unter dem Torhaus
    for i = b + 1, b + 5 do segs[i].camMaxY = 38.6 + 7.4 end   -- unter dem Dach am Anfang des Wehrgangs

    G.boxSegs = {}
    local function at(x, z, lo, hi) return near(segs, lo or 1, hi or NUM_SEGS, x, z) end
    for _, i in ipairs({ at(6, -206, 1, a), at(68, -92, 1, a), at(63, 40, 1, a), at(0, 56 + IN_Z, a + 1, b), at(6, 156 + IN_Z, a + 1, b), at(-30, -31, b + 1), at(180, 45, b + 1), at(106, 152, b + 1),
                         at(-30, 149, b + 1), at(-150, 77, b + 1), at(-178, -92, b + 1), at(-143, -172, b + 1) }) do
      G.boxSegs[#G.boxSegs + 1] = i
      segs[i].hasBoxes = true
    end
    for _, p in ipairs({ { at(-30, -208, 1, a), .35 }, { at(79, -150, 1, a), -.3 }, { at(65, 6, 1, a), .3 }, { at(0, 16 + IN_Z, a + 1, b), 0 }, { at(0, 104 + IN_Z, a + 1, b), 0 }, { lip - 6, 0 },
                         { at(164, 18, b + 1), .3 }, { at(60, 150, b + 1), -.35 }, { at(-72, 141, b + 1), .3 }, { at(-184, -30, b + 1), -.3 }, { at(-184, -36, b + 1), -.3 }, { at(-166, -138, b + 1), .3 } }) do
      segs[p[1]].boost, segs[p[1]].boostLane = true, p[2]
    end
    for _, p in ipairs({ { at(52, 60, 1, a), .3 }, { at(16, 149, b + 1), .35 }, { at(-110, 119, b + 1), -.3 } }) do
      segs[p[1]].puddle, segs[p[1]].puddleLane = true, p[2]
    end
  end

  local function pts(list, dy) local o = {} for i, p in ipairs(list) do o[i] = { p[1] + OX, p[2] + OZ, p[3] + (dy or 0), cut = p.cut } end return o end

  local function addRoutes(segs)
    local a, b = S13.cutIn, S13.cutOut
    local function at(x, z, lo, hi) return near(segs, lo or 1, hi or NUM_SEGS, x, z) end
    -- Umleitung durch Ruine und Wald. Hinter der Einmuendung zaehlt sie noch ein Stueck auf der Talstrasse weiter, damit
    -- die Mutprobe wieder auf sie treffen kann.
    local from, join, last = at(-55, -208, 1, a), at(112, 152, b + 1), at(-150, 77, b + 1)
    local ruin = G.ROUTES.add({ name = "Ruine", paws = 1, detour = true, open = true, from = from, to = join, side = -1, sideB = -1, hw = 5.6, walls = true, lead = 0,
      pts = pts(RUIN_PTS), onEnter = function(r) if r.isPlayer then G.showBubble("BAUSTELLE SEIT 1290! UMLEITUNG!", 1.6, C.gold) end end })
    S13.ruin, S13.join = ruin, join
    local base = segs[from].ds
    for i = from, join do
      local s = ruin.segs[i]
      s.zMul, s.shadowY, s.coaster, s.tunnel, s.camMaxY, s.solidGround = base / s.ds, nil, true, 0, nil, true
      local x, z = s.wx - OX, s.wz - OZ
      s.zone = i < from + 6 and MEADOW or z < -14 and x < 8 and RUIN or x < -40 and RUIN or z > 0 and TRAIL or RUIN
      if i > join - 6 then s.zone = VALLEY end
      local u = min((i - from) / 14, (join - i) / 14, 1)       -- an beiden Enden so breit wie die Strasse
      s.hw = segs[u < .5 and i < from + 20 and i or join].hw * (1 - u) + 5.6 * u
      s.wallL, s.wallR = 1.05, 1.05
    end
    for i = join + 1, last do
      local s = {}
      for k, v in pairs(segs[i]) do s[k] = v end
      s.route, s.zMul, s.apart = ruin, 1, -14
      ruin.segs[i] = s
    end
    ruin.to = last
    -- zwei Schanzen aus Staemmen
    local rs = ruin.segs
    S13.hops = {}
    for _, p in ipairs({ { 47, 91 }, { 96, 95 } }) do
      local i = near(rs, from, join, p[1], p[2])
      S13.hops[#S13.hops + 1] = i
      rs[i].jumpRamp, rs[i].rampLane, rs[i].rampHalf, rs[i].rampTxt = true, 0, .62, "HOPP! NEUN LEBEN REICHEN!"
    end
    for _, p in ipairs({ { -1, -150 }, { -50, -27 }, { -56, 48 }, { 16, 86 }, { 142, 110 } }) do rs[near(rs, from, join, p[1], p[2])].boost = true end
    ruin.boxes = {}
    for _, p in ipairs({ { -9, -184 }, { -30, -39 }, { -10, 79 }, { 120, 99 } }) do
      local i = near(rs, from, join, p[1], p[2])
      rs[i].hasBoxes = true
      ruin.boxes[#ruin.boxes + 1] = i
    end

    -- Mutprobe: vom Trail geradeaus in den Hang, ueber Talstrasse und Bach, am anderen Ufer zurueck
    local d0, d1 = near(rs, from, join, -30, 71), at(-122, 109, b + 1)
    local dare = G.ROUTES.add({ name = "Mutprobe", paws = 3, parent = ruin, from = d0, to = d1, side = -1, sideB = 1, hw = 4.4, zone = TRAIL, pts = pts(DARE_PTS), aheadTxt = "Mit Schwung ueber den Bach!",
      endBoost = 1.4, winTxt = "MUTPROBE BESTANDEN!", missTxt = "PLATSCH! DER BACH WAR BREITER!", lead = .5 })
    S13.dare = dare
    local ds = dare.segs
    for i = d0, d1 do ds[i].zMul, ds[i].coaster, ds[i].camMaxY, ds[i].tunnel, ds[i].solidGround, ds[i].shadowY = base / ds[i].ds, true, nil, 0, true, nil ds[i].wallL, ds[i].wallR = 1.05, 1.05 end
    local lip, land = near(ds, d0, d1, DARE_LIP[1], DARE_LIP[2]), near(ds, d0, d1, DARE_LAND[1], DARE_LAND[2])
    S13.dareLip, S13.dareLand = lip, land
    kicker(ds, lip, 5, 4)
    flight(ds, lip, land, .30, 40, .5, JUMP_DARE, -83)
    slopes(ds, lip - 6, land + 1)
    ds[lip].launchTxt = "MIAU! DIE JURY SCHAUT ZU!"
    ds[lip - 7].boost = true
    dare.lastEntry = lip - 12
    R3H.jumps[JUMP_DARE] = { respawnSeg = lip - 11, minSpd = .72, landHalfX = 1.5, thud = true, missTxt = "PLATSCH! DER BACH WAR BREITER!" }

    -- Geheimgang: vom Hof durch die Nordmauer, dahinter ein Gang neben dem Saal bis in die Kueche
    local g0, g1 = at(65, -42, 1, a), at(5, 154 + IN_Z, a + 1, b)
    local secret = G.ROUTES.add({ name = "Geheimgang", paws = 2, open = false, from = g0, to = g1, side = -1, sideB = 1, hw = 3.6, walls = true, task = "pfand", zone = HALL, gate = g0 + 25,
      endBoost = 1.2, winTxt = "DA WAR WAS IM KAMIN!", doneTxt = "WEGEZOLL BEZAHLT!",
      pts = pts({ { 61, -24, .2 }, { 54, -8, .2 }, { 47, 1.5, .2 }, { 39, 6, .2 }, { 31, 7, .2, cut = true }, { 38, 22 + IN_Z, IN_Y }, { 38, 40 + IN_Z, IN_Y }, { 38, 90 + IN_Z, IN_Y }, { 38, 118 + IN_Z, IN_Y }, { 33, 134 + IN_Z, IN_Y }, { 20, 146 + IN_Z, IN_Y } }) })
    S13.secret = secret
    for i = g0, g1 do
      local s = secret.segs[i]
      s.zMul, s.inside, s.tunnel = base / s.ds, s.part == 2 or nil, s.part == 2 and 3 or 0
      s.camMaxY = s.inside and IN_Y + 7.4 or nil
      s.solidGround = true
      if s.cut then
        s.stop = { wx = 31 + OX, wy = .2, wz = 7 + OZ, hw = 3.6, rx = s.rx, rz = s.rz, tx = s.tx, ty = s.ty, tz = s.tz }
        S13.secretCut = i
      end
    end
    for i = S13.secretCut - 2, S13.secretCut do secret.segs[i].camMaxY = 6.6 end
    secret.segs[S13.secretCut + 12].boost = true

    -- Huehnerhof: innen am Weinberg vorbei
    local h0, h1 = at(-173, 38, b + 1), at(-131, -186, b + 1)
    local coop = G.ROUTES.add({ name = "Huehnerhof", paws = 1, open = false, from = h0, to = h1, side = -1, sideB = -1, hw = 4, walls = true, task = "miau", gate = h0 + floor((h1 - h0) * .42), zone = HILL,
      endBoost = 1.0, winTxt = "GACK! ABGEKUERZT!", pts = pts(COOP_PTS) })
    S13.coop = coop
    coop.archUp = 4.2
    for i = h0, h1 do local s = coop.segs[i] s.zMul, s.solidGround = base / s.ds, true end
    for _, k in ipairs({ .25, .7 }) do coop.segs[h0 + floor((h1 - h0) * k)].boost = true end
  end

  ---------------------------------------------------------------------------
  -- 4. Fahrbahn malen
  ---------------------------------------------------------------------------
  local KERB = {
    [MEADOW] = { { 226, 62, 58 }, { 250, 246, 236 } }, [COURT] = { { 206, 44, 52 }, { 250, 200, 62 } }, [VALLEY] = { { 92, 150, 78 }, { 244, 238, 214 } }, [HILL] = { { 140, 62, 120 }, { 246, 236, 214 } },
    [TRAIL] = { { 150, 108, 68 }, { 118, 84, 54 } }, [RUIN] = { { 176, 168, 146 }, { 140, 134, 116 } },
  }
  local RAIL, POST = { 172, 124, 78 }, { 118, 82, 52 }

  --- Malt segs[from..to-1]. o: surf(s) -> Textur, Farbe; hw (Rand), rail, skirt (Boeschungsfarbe), use(i), maxD
  local function paintRoad(segs, from, to, nextOf, o)
    local most, tight = full() and 2 or 5, full() and .05 or .2   -- wo es gerade ist, fasst ein Stueck mehrere Segmente zusammen (Tab5 bis zu fuenf)
    local lift, sincePost, reach = o.lift or .30, 99, full() and 1e9 or 200      -- Tab5: hoechstens 4200 Dreiecke im Bild
    local function plain(s) return not (s.cut or s.gap or s.boost or s.puddle or s.kicker) end
    local i = from
    while i < to do
      local s, n, bend = segs[i], 1, abs(segs[i].dYaw or 0)
      while n < most and plain(s) and i + n < to and (not full() or i % 2 == 0) do
        local e = segs[i + n]
        bend = bend + abs(e.dYaw or 0) + abs(e.ty - s.ty)
        if not plain(e) or e.zone ~= s.zone or bend > tight then break end
        n = n + 1
      end
      local q = nextOf(i + n - 1)
      if not s.gap and q and (not o.use or o.use(i, s)) then
        local function p(e, off, y) return { e.wx - OX + e.rx * off, e.wy + y, e.wz - OZ + e.rz * off } end
        K.maxD = min(o.maxD or 300, reach)
        local tex, col, us = o.surf(s, i)
        K.solid = true
        K.quad(p(q, -q.hw, lift), p(q, q.hw, lift), p(s, s.hw, lift), p(s, -s.hw, lift), col or K.WHITE, tex, us or 2, .5 * n, { 0, 1, 0 })
        local kerb = o.kerb ~= false and KERB[s.zone]
        if kerb and full() then
          local c = kerb[i // 2 % 2 + 1]
          local w = abs(s.dYaw or 0) > .03 and 1.1 or .6
          K.maxD = 190
          for side = -1, 1, 2 do
            if side < 0 or not s.free or s.free > .5 then      -- Abzweige liegen links: rechts laege der Randstein auf der Hauptstrecke
              K.quad(p(q, side * q.hw, lift), p(q, side * (q.hw + w), lift + .1), p(s, side * (s.hw + w), lift + .1), p(s, side * s.hw, lift), c, nil, 1, 1, { 0, 1, 0 })
            end
          end
        end
        if o.skirt and not (o.noSkirt and o.noSkirt(i)) then
          K.maxD = full() and 260 or 120
          for side = -1, 1, 2 do
            local out = { side * s.rx, .6, side * s.rz }
            K.quad(p(q, side * (q.hw + .5), lift), p(s, side * (s.hw + .5), lift), p(s, side * (s.hw + 3.4), -4.6), p(q, side * (q.hw + 3.4), -4.6), o.skirt, o.skirtTex, 1, 1, out)
          end
        end
        K.solid = false
        if o.rail and not (o.noRail and o.noRail(i, s)) then
          K.maxD = full() and 170 or 120
          sincePost = sincePost + n
          local post = sincePost >= (full() and 3 or 7)
          if post then sincePost = 0 end
          for side = -1, 1, 2 do
            local w = side * (s.hw + 1.2)
            if not (s.mouth and s.mouth.side == side or side < 0 and s.noRailL) then
              K.quad(p(q, side * (q.hw + 1.2), 1.9), p(s, w, 1.9), p(s, w, 1.45), p(q, side * (q.hw + 1.2), 1.45), RAIL, nil, 1, 1, { -side * s.rx, .5, -side * s.rz })
              if post then
                local x = p(s, w, 0)
                if full() then K.box(x[1] - .28, x[2] - 1, x[3] - .28, x[1] + .28, x[2] + 2.3, x[3] + .28, POST, nil, nil, true)
                else K.quad(p(s, w - .3, 2.2), p(s, w + .3, 2.2), p(s, w + .3, -1), p(s, w - .3, -1), POST) end
              end
            end
          end
        end
        if s.boost or s.puddle then
          local ln, half = s.boost and s.boostLane or s.puddleLane, .36
          local flags = K.flags
          K.maxD = 190
          if s.boost then
            K.flags = 3
            K.quad(p(q, (ln - half) * q.hw, lift + .12), p(q, (ln + half) * q.hw, lift + .12), p(s, (ln + half) * s.hw, lift + .12), p(s, (ln - half) * s.hw, lift + .12), K.WHITE, T.TURBO, 1, 1, { 0, 1, 0 })
          elseif not G.SHAPES.puddle(s, q, ln, lift + .11, 175, { slot = T.PUDDLE, hole = true, rim = gfx.rgb(120, 88, 56) }) then
            K.quad(p(q, (ln - half) * q.hw, lift + .11), p(q, (ln + half) * q.hw, lift + .11), p(s, (ln + half) * s.hw, lift + .11), p(s, (ln - half) * s.hw, lift + .11), K.WHITE, T.PUDDLE, 1, 1, { 0, 1, 0 })
          end
          K.flags = flags
        end
      end
      i = i + n
    end
    K.maxD = 0
  end

  --- s.free = wie weit die Bahn seitlich neben der Hauptstrecke liegt (kleiner 0: sie ueberdecken sich noch)
  local function measureFree(rt, segs)
    for i = rt.from, rt.to do
      local s, best, at = rt.segs[i], 1e9, nil
      for k = max(1, i - 45), min(NUM_SEGS, i + 45) do
        local m = segs[k]
        if not m.gap and not m.inside then
          local d = sqrt((s.wx - m.wx) ^ 2 + (s.wz - m.wz) ^ 2) - m.hw - s.hw
          if d < best then best, at = d, m end
        end
      end
      s.free = best
      if best > -9 and best < 2.5 then at.noRailL = true end      -- hier muendet sie ein, links kein Gelaender
    end
  end

  --- Laesst eine Bahn schon neben der Hauptstrecke auf deren Hoehe ankommen, statt sie schraeg von oben zu ueberdecken
  local function settle(rt, segs, from, to)
    local rs, first = rt.segs, nil
    for i = from, to do if rs[i].free < 1.5 then first = i break end end
    if not first then return end
    local function mainY(s)
      local best, m = 1e9, nil
      for k = max(1, to - 45), to do
        local d = (s.wx - segs[k].wx) ^ 2 + (s.wz - segs[k].wz) ^ 2
        if d < best then best, m = d, segs[k] end
      end
      return m.wy + ((s.wx - m.wx) * m.tx + (s.wz - m.wz) * m.tz) * m.ty / max(.2, 1 - m.ty * m.ty)
    end
    local off, run = mainY(rs[first]) - rs[first].wy, min(32, first - from)
    for i = first - run, first - 1 do
      local u = (i - first + run) / run
      rs[i].wy = rs[i].wy + off * u * u * (3 - 2 * u)
    end
    for i = first, to do rs[i].wy = mainY(rs[i]) end
    slopes(rs, first - run, to)
  end

  local function buildRoads(segs)
    local a, b, nextOf = S13.cutIn, S13.cutOut, S13.nextOf
    local EARTH = { 150, 124, 90 }
    -- Turnierwiese: gehoert zu Ruine und Burg. Die Bruecke gibt es erst, wenn die Burg steht.
    local split = S13.ruin.from + 8
    for i = 1, 3 do
      local s, q = segs[i], segs[i + 1]
      for k = 0, 7 do
        local u, v = -1 + k / 4, -1 + (k + 1) / 4
        local function p(e, o) return { e.wx - OX + e.rx * o * e.hw, e.wy + .30, e.wz - OZ + e.rz * o * e.hw } end
        K.quad(p(q, u), p(q, v), p(s, v), p(s, u), (k + i) % 2 == 0 and { 250, 250, 248 } or { 44, 40, 54 }, nil, 1, 1, { 0, 1, 0 })
      end
    end
    paintRoad(segs, 4, split, nextOf, { surf = function() return T.DIRT end, rail = true, skirt = EARTH, noRail = function(i) return i > S13.ruin.from - 2 end })
    local bridge = split
    while segs[bridge].zone == MEADOW do bridge = bridge + 1 end
    paintRoad(segs, split, bridge, nextOf, { surf = function() return T.DIRT end, rail = true, skirt = EARTH, noRail = function(i) return i < split + 10 end })
    r3d.interior(true)
    paintRoad(segs, bridge, a + 1, nextOf, {
      surf = function(s) if s.zone == BRIDGE then return T.WOOD, nil, 2 end return T.COB end,
      rail = true, noRail = function(i) return i > a - 14 end, skirt = nil })
    r3d.interior(false)
    paintRoad(segs, S13.land, NUM_SEGS + 1, nextOf, { surf = function(s) return (s.zone == HILL or s.zone == MEADOW) and T.DIRT or T.COB, s.zone == VALLEY and { 232, 222, 200 } or nil end, rail = true, skirt = EARTH, skirtTex = T.LEAF })
    for i = S13.ruin.from + 1, S13.join do if S13.ruin.segs[i].free > 2.5 then S13.ruinGate = i break end end
    local rs, ds, cs = S13.ruin.segs, S13.dare.segs, S13.coop.segs
    paintRoad(rs, S13.ruin.from + 3, S13.join - 2, function(i) return rs[i + 1] end, { use = function(_, s) return s.free > -11 end, lift = .24,
      surf = function(s) return T.DIRT, s.zone == RUIN and { 236, 226, 206 } or { 250, 240, 222 } end, rail = true, skirt = { 146, 116, 82 }, skirtTex = T.LEAF,
      noSkirt = function(i) return rs[i].free < 6 or i >= S13.dare.from and i < S13.dare.from + 14 end,
      noRail = function(i, s) return s.free < 2.6 or i > S13.join - 12 or i >= S13.dare.from and i < S13.dare.from + 8 end })
    paintRoad(ds, S13.dare.from + 3, S13.dare.to - 1, function(i) return ds[i + 1] end, { surf = function() return T.DIRT, { 250, 236, 210 } end, rail = true, skirt = { 146, 116, 82 }, skirtTex = T.LEAF,
      noRail = function(_, s) return s.apart < 2 or s.free < 2.6 end })
    paintRoad(cs, S13.coop.from + 3, S13.coop.to - 1, function(i) return cs[i + 1] end, { surf = function() return T.DIRT, { 244, 226, 180 } end, rail = true, skirt = EARTH, noSkirt = function(i) return cs[i].free < 1 end, noRail = function(_, s) return s.apart < 2 or s.free < 2.6 end })
    r3d.interior(true)
    HALLE.paintRoads(paintRoad, segs, nextOf)
    local st = { signOnly = true, turbo = T.TURBO }
    G.ROUTES.paint(S13.secret, st)
    G.ROUTES.paint(S13.coop, st)
    r3d.interior(false)
    G.ROUTES.paint(S13.dare, st)
  end

  ---------------------------------------------------------------------------
  -- 5. Streckenbau
  ---------------------------------------------------------------------------

  --- Alle Bahnen, unter denen der Boden angepasst wird: { x, z, y, halbe Breite, Bruecke = nur abtragen }
  local function groundLines(segs)
    local out = {}
    local function add(list, lo, hi, over)
      for i = lo, hi do
        local s = list[i]
        if s and not s.gap and not s.inside then out[#out + 1] = { s.wx - OX, s.wz - OZ, s.kickBase or s.wy, s.hw, over and over(s) } end
      end
    end
    add(segs, 1, S13.cutIn, function(s) local z = s.wz - OZ return s.zone == BRIDGE and z > -150 and z < -48 end)
    add(segs, S13.land, NUM_SEGS)
    add(S13.ruin.segs, S13.ruin.from, S13.join)
    add(S13.dare.segs, S13.dare.from, S13.dare.to)
    add(S13.coop.segs, S13.coop.from, S13.coop.to)
    add(S13.secret.segs, S13.secret.from, S13.secretCut)
    return out
  end

  function G.buildCastle3D()
    G.use3d = true
    G.roadTop = 0.30
    G.SEG_LEN, G.NUM_SEGS = 480, NUM_SEGS
    G.TRACK_LEN = NUM_SEGS * G.SEG_LEN
    if r3d.set_res then r3d.set_res(G.res3dMode) end
    r3d.clear()
    G.M3.applySun(G.TRACKS[G.trackIdx])
    S13.loadAssets()
    initTextures()
    K.reset()
    R3H.props = {}
    local segs = buildSegments()
    addFeatures(segs)
    if r3d.set_track_spline then r3d.set_track_spline(segs, G.SEG_LEN) end
    addRoutes(segs)
    for _, rt in ipairs({ S13.ruin, S13.dare, S13.coop }) do measureFree(rt, segs) end
    settle(S13.ruin, segs, S13.join - 80, S13.join)
    for i = 1, NUM_SEGS do segs[i].y = 0 end                      -- Hoehe fuer die gemalte Ansicht, die es hier nicht gibt
    for _, rt in ipairs({ S13.ruin, S13.dare, S13.secret, S13.coop }) do G.ROUTES.compact(rt.segs, rt.from, rt.to) end
    G.ROUTES.compact(segs, 1, NUM_SEGS)
    G.trackCuts = { [S13.cutIn] = segs[S13.cutIn], [S13.cutOut] = segs[S13.cutOut] }
    CASTLE.build(groundLines(segs))
    buildRoads(segs)
    LIFE.build()
    r3d.interior(true)
    HALLE.build(HELIX)
    r3d.interior(false)

    -- Uebersichtskarte
    local mnx, mxx, mnz, mxz = 1e9, -1e9, 1e9, -1e9
    for i = 1, NUM_SEGS do
      local s = segs[i]
      mnx, mxx, mnz, mxz = min(mnx, s.wx), max(mxx, s.wx), min(mnz, s.wz), max(mxz, s.wz)
    end
    mxz = max(mxz, S13.dare.segs[S13.dareLand + 4].wz)
    local sc = min(64 / (mxx - mnx), 58 / (mxz - mnz))
    local ox, oy = 554 + (68 - (mxx - mnx) * sc) * 0.5, 75 - (62 - (mxz - mnz) * sc) * 0.5
    S13.mapXf = function(wx, wz) return ox + (wx - mnx) * sc, oy - (wz - mnz) * sc end
    G.mapPts = {}
    for i = 1, NUM_SEGS do
      local x, y = S13.mapXf(segs[i].wx, segs[i].wz)
      G.mapPts[i] = { x = x, y = y }
    end
    if r3d.set_fog then r3d.set_fog(200.0, 0.0006, 186) end
    LIFE.reset()
    LIFE.folk()
    S13.faces = K.count
    if r3d.finalize then r3d.finalize() end
    S13.resetRuntime()
  end

  ---------------------------------------------------------------------------
  -- 6. Laufzeit
  ---------------------------------------------------------------------------
  function S13.setSky()
    if r3d.set_sky_pano then r3d.set_sky_pano(R3H.spr.s13Pano, gfx.rgb(23, 126, 227), gfx.rgb(112, 128, 84), 0.02) end
  end

  --- Die Burg steht wieder: Umleitung zu, Abkuerzungen in der Burg auf.
  function S13.rebuild()
    if S13.built then return end
    S13.built = true
    S13.ruin.open, S13.dare.open, S13.secret.open, S13.coop.open = false, false, true, true
    LIFE.lights()
  end

  --- Zu sehen ist es erst, wenn der Spieler auf die Burg zufaehrt: Staubwolke, darin tauscht die Ruine mit der Burg.
  local function raise(now)
    S13.raisedAt = now
    sfx.play("cheer")
    G.showBubble("DIE BURG STEHT WIEDER! HEREINSPAZIERT!", 2.6, C.gold)
  end

  function S13.resetRuntime()
    S13.built, S13.raisedAt, S13.siege = false, nil, false
    S13.ruin.open, S13.dare.open, S13.secret.open, S13.coop.open = true, true, false, false
    S13.setSky()
    G.EVENTS.plan({
      mid = { run = S13.rebuild },
      final = { say = "BELAGERUNG! ACHTUNG, KOHLKOEPFE!", run = function() S13.rebuild() LIFE.siege() end },
    })
  end

  --- Je Physikschritt: Wer durch eine dunkle Tuer faehrt, steht sofort am anderen Ort, die Kamera springt mit.
  function S13.update(dt, now, pl)
    -- Aufgebaut wird schon auf dem Weinberg, bevor der Fuehrende wieder an der Abzweigung ist
    if not S13.built and G.lapStage((G.ROUTES.raceLap() or 1) + 1) > 1 then
      for _, r in ipairs(G.racers or {}) do
        if not r.route and (r.lap or 1) >= G.ROUTES.raceLap() and r.z > REBUILD_AT * G.SEG_LEN then S13.rebuild() break end
      end
    end
    if G.PROG and pl then                                  -- fuer die Aufgaben der Strecke
      local at = pl.z // G.SEG_LEN + 1
      if pl.route == S13.dare and at > S13.dareLand + 3 and (G.fallTimer or 0) <= 0 then G.PROG.run.brook = true end
      if pl.route == S13.secret and at > S13.secretCut + 4 then G.PROG.run.secret = true end
    end
    if S13.built and not S13.raisedAt and pl and (pl.lap or 1) > 1 and pl.z > RAISE_AT * G.SEG_LEN then raise(now) end
    for _, r in ipairs(G.racers or {}) do
      local s = G.ROUTES.segFor(r)
      local part = s and s.inside and 2 or 1
      if r.s13Part and r.s13Part ~= part then
        r.camCut = true
        if r == pl then S13.fadeAt = now end
      end
      r.s13Part = part
    end
  end

  ---------------------------------------------------------------------------
  -- 7. Zeichnen
  ---------------------------------------------------------------------------
  function S13.pushMeshes(now, near3, cx, cy, cz)
    if r3d.view_group then r3d.view_group((S13.stands() or (cy or 0) < -500) and 1 or 0) end
    LIFE.push(now, near3)
  end

  function S13.drawDecorWorld(now) end

  function S13.drawDecorScreen(now)
    local t = S13.fadeAt and now - S13.fadeAt or 9
    if t < .32 and gfx.rect_alpha then gfx.rect_alpha(0, 0, G.W or 640, G.H or 332, 0, floor(255 * (1 - t / .32))) end
  end

  function S13.drawMinimapDecor()
    if not S13.mapXf then return end
    local x, y = S13.mapXf(OX, OZ)
    local c = S13.built and gfx.rgb(214, 196, 160) or gfx.rgb(150, 146, 132)
    gfx.rect(floor(x) - 4, floor(y) - 3, 8, 6, c)
    if S13.built then
      gfx.rect(floor(x) - 5, floor(y) - 6, 3, 4, c)
      gfx.rect(floor(x) + 2, floor(y) - 6, 3, 4, c)
    end
  end
end
