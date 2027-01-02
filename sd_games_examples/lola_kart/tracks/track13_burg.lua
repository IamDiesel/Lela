-- Lola-Kart 3D · Strecke 13: "Burg Schnurrstein"
--
-- Vorbild ist die Dischinger Burg bei Stuttgart-Weilimdorf: Grundriss nach der Tafel vor Ort, Gelaende nach dem
-- Hoehenmodell DGM1 (Datenquelle: LGL, www.lgl-bw.de, dl-de/by-2-0). Eine Runde durch die fertige Burg:
--   Turnierwiese auf der Ebene -> Holzbruecke ueber Waelle und Graben -> um den Hof und durchs Burgtor -> durch die Tuer
--   des Wohnhauses in den Rittersaal (innen groesser als aussen, ueber die gedeckte Tafel) -> Kueche -> Wendelrampe um den
--   Schatz im Turm hinauf -> Wehrgang -> Sprung mit dem Schirm auf den Biketrail am Nordhang -> in Kehren hinunter -> Sprung
--   ueber den breiten Bach -> am anderen Ufer entlang zum Hasenbruennele -> ueber den Steg und den Weinberg hinauf.
--
-- Was sich veraendert (core/events.lua):
--   Runde 1   Die Burg ist eine Ruine wie heute. Alle fahren die Umleitung: Treppe hinunter durch den Graben, dann von Westen
--             her auf den Biketrail. Von der letzten Kehre an faehrt man in jeder Runde denselben Weg.
--   Mitte     Die Burg wird in einer Staubwolke wieder aufgebaut, jetzt geht es hindurch.
--   Finale    Belagerung bei Fackellicht: Katapulte werfen Kohlkoepfe und Wollknaeuel.
-- Abkuerzungen (core/routes.lua):
--   3 Pfoten  MUTPROBE    vom Biketrail geradeaus ueber eine schmale Rampe und den Bach, eine Katzenjury gibt Noten
--   2 Pfoten  GEHEIMGANG  vom Hof durch die Mauer in die Kueche, die orange Katze verlangt als Raubritter Wegezoll
--   1 Pfote   HUEHNERHOF  am Weinberg durch den Stall, Miau oeffnet die Klappe
--
-- Innenraeume liegen tief unter der Burg an einem eigenen Ort (IN_Y). An den Tueren springt die Strecke dorthin (seg.cut,
-- G.trackCuts). Zu sehen ist davon nichts: Die Engine zeichnet durch die Oeffnung den anderen Ort (r3d.portal, Abschnitt 4b),
-- und die Kamera rechnet beim Durchfahren mit um.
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
  local NUM_SEGS = 512                  -- mehr fasst die Engine nicht (MAX_TRACK_SEGS)
  local OX, OZ = 260, 320                 -- Burg-Koordinaten -> Welt
  local IN_Y, IN_Z = -1000, -60           -- Boden der Innenraeume, Verschiebung des Saals in z
  S13.OX, S13.OZ, S13.IN_Y, S13.IN_Z = OX, OZ, IN_Y, IN_Z
  local JUMP_WALL, JUMP_DARE, JUMP_BROOK = 1, 2, 3
  local WORLD_PER_Z = .0073               -- Welt je Streckeneinheit, also das Fahrtempo. So schnell wie im Supermarkt (Strecke 7)
  local REBUILD, VIEW = { -184, -50 }, { 130, -271 } -- hier schliesst der Fuehrende die Umleitung, ab hier sieht der Spieler die Burg wachsen

  -- Zonen: Name in data/track13_burg_data.lua, halbe Fahrbahnbreite
  local MEADOW, BRIDGE, COURT, HALL, KITCHEN, TOWER, WALK, VALLEY, HILL, RUIN, TRAIL, SPRING = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12
  S13.Z = { MEADOW = MEADOW, BRIDGE = BRIDGE, COURT = COURT, HALL = HALL, KITCHEN = KITCHEN, TOWER = TOWER, WALK = WALK, VALLEY = VALLEY, HILL = HILL, RUIN = RUIN, TRAIL = TRAIL, SPRING = SPRING }

  -- Stuetzpunkte { x, z, y, halbe Breite, Zone } in Burg-Koordinaten. Drei Stuecke, dazwischen die beiden Schnitte.
  local OUT = {
    -- Die Wiese laeuft schnurgerade auf die Burg zu, sie und die Katapulte im Finale stehen dabei die ganze Zeit im Bild
    { 134, -180, 21, 8, MEADOW }, { 124, -163, 20.4, 7.6, MEADOW }, { 114, -145, 19.6, 7, BRIDGE }, { 103, -125, 17.4, 6.6, BRIDGE }, { 89, -100, 12.5, 6.6, BRIDGE }, { 76, -76, 6, 6.6, BRIDGE },
    { 67.5, -56, 1.4, 6.6, BRIDGE }, { 65, -42, .4, 6.6, BRIDGE },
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
    { 14, -31, 38.6, 5, WALK }, { 40, -29, 38.6, 5, WALK }, { 66, -27, 30, 6, WALK }, { 96, -24.6, 0, 7.4, TRAIL },
    -- Biketrail: vom Nordhang in Kehren nach Westen hinunter
    { 118, -22.8, -22, 7.6, TRAIL }, { 136, -15, -29.5, 7.2, TRAIL }, { 147, 6, -36, 6.6, TRAIL }, { 146, 33, -41, 6.4, TRAIL }, { 134, 58, -44, 6.4, TRAIL }, { 113, 79, -45, 6.6, TRAIL }, { 90, 95, -44.5, 6.8, TRAIL },
    { 67, 102, -44, 6.6, TRAIL }, { 50, 112, -47, 6.6, TRAIL }, { 43, 129, -55, 6.6, TRAIL }, { 49, 144, -61, 6.6, TRAIL }, { 66, 150, -64, 6.4, TRAIL }, { 86, 143, -65.5, 6.4, TRAIL }, { 103, 134, -66.5, 6.6, TRAIL }, { 116, 136, -67, 6.8, TRAIL },
    { 122.3, 149, -67, 7, TRAIL }, { 127.4, 174, -65, 7, TRAIL }, { 136, 216, -62, 7.6, TRAIL },                                          -- Sprung ueber den Bach
    { 143, 252, -75, 8.8, VALLEY }, { 145, 268, -74, 8.4, VALLEY }, { 135, 284, -72, 7.6, VALLEY }, { 112, 290, -71, 7, VALLEY }, { 84, 283, -72, 7, VALLEY }, { 52, 269, -73, 7, VALLEY }, { 16, 258, -73.5, 7, VALLEY },
    { -20, 251, -73, 7, VALLEY }, { -54, 240, -73, 7, SPRING }, { -84, 225, -75, 7, SPRING }, { -107, 205, -78, 6.8, SPRING }, { -124, 181, -78, 6.6, SPRING }, { -140, 154, -72, 6.8, HILL },
    { -154, 124, -63, 6.8, HILL }, { -167, 88, -54, 6.8, HILL }, { -177, 47, -45, 6.8, HILL }, { -182, 5, -34, 6.8, HILL }, { -184, -50, -17, 6.8, HILL }, { -176, -105, 0, 6.8, HILL }, { -160, -155, 13, 7, HILL },
    { -145, -192, 19.6, 7.2, HILL }, { -112, -222, 22, 7.4, HILL }, { -60, -240, 22.6, 7.6, MEADOW }, { 0, -249, 22.8, 7.6, MEADOW }, { 60, -259, 23, 7.8, MEADOW }, { 105, -270, 23, 8, MEADOW },
    { 136, -270, 23, 8, MEADOW }, { 155, -257, 22.8, 8, MEADOW }, { 160, -237, 22.4, 8, MEADOW }, { 153, -214, 21.8, 8, MEADOW }, { 134, -180, 21, 8, MEADOW },
  }
  local LIP, LANDING = { 40, -29 }, { 118, -22.8 }
  local BROOK_LIP, BROOK_LAND = { 127.4, 174 }, { 143, 252 }

  -- Umleitung in Runde 1: { x, z, y, Zone }
  local RUIN_PTS = {
    { 112, -147, 19.4, RUIN }, { 92, -140, 17, RUIN }, { 60, -137, 15.2, RUIN }, { 28, -137, 15, RUIN }, { 10, -131, 15.4, RUIN }, { 3, -116, 18, RUIN }, { 3, -98, 13.6, RUIN }, { 3, -82, 5.5, RUIN }, { 1, -66, -5, RUIN },
    { -6, -52, -11.6, RUIN }, { -20, -44, -11, RUIN }, { -40, -35, -9, RUIN }, { -60, -18, -7, RUIN }, { -70, 6, -7.5, TRAIL }, { -68, 30, -10, TRAIL }, { -56, 52, -13.5, TRAIL }, { -36, 68, -18, TRAIL }, { -12, 83, -24, TRAIL },
    { 13, 98, -32, TRAIL }, { 32, 111, -43, TRAIL }, { 41, 126, -53, TRAIL },
  }
  local DARE_PTS = { { 43, 143, -60 }, { 42.5, 158, -62 }, { 42, 180, -66 }, { 41, 204, -74 }, { 40, 228, -80 }, { 36, 244, -77.5 }, { 22, 255, -74.5 } }
  local DARE_LIP, DARE_LAND = { 42.5, 160 }, { 40, 228 }
  local COOP_PTS = { { -158, 10, -34 }, { -141, -30, -18 }, { -130, -75, -1 }, { -128, -120, 11 }, { -127, -155, 17 }, { -122, -185, 20 } }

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
  local DEKO = game.load_module("tracks/track13_deko.lua")(G, S13, K)
  S13.deko = DEKO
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
    for _, k in ipairs({ "ruin", "secret", "dare", "coop", "hops", "nextOf", "mapXf", "torches", "catapults", "shots", "balls", "shotAt", "doors" }) do S13[k] = nil end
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
    G.PARTS.ground(T.DIRT, "earth")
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
    return segs, total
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
    S13.rebuildAt, S13.viewAt = near(segs, b + 1, NUM_SEGS, REBUILD[1], REBUILD[2]), near(segs, b + 1, NUM_SEGS, VIEW[1], VIEW[2])
    kicker(segs, lip, 4, 3.2)
    flight(segs, lip, land, .42, 46, .45, JUMP_WALL, 0.4)
    for i = lip + 1, land - 1 do segs[i].shadowY = nil end
    slopes(segs, lip - 5, land + 1)
    segs[lip].launchTxt = "VOM WEHRGANG AUF DEN TRAIL!"
    -- Der Trail endet mit einem Sprung ueber den Bach, hier kommt jeder hinueber
    local bl, bn = near(segs, land, NUM_SEGS, BROOK_LIP[1], BROOK_LIP[2]), near(segs, land, NUM_SEGS, BROOK_LAND[1], BROOK_LAND[2])
    S13.brookLip, S13.brookLand = bl, bn
    kicker(segs, bl, 4, 4.4)
    flight(segs, bl, bn, .40, 40, .5, JUMP_BROOK, -83)
    slopes(segs, bl - 5, bn + 1)
    segs[bl].launchTxt = "HOPP! UEBER DEN BACH!"
    R3H.jumps = { [JUMP_WALL] = { respawnSeg = lip - 9, minSpd = 0, landHalfX = 9 }, [JUMP_BROOK] = { respawnSeg = bl - 9, minSpd = 0, landHalfX = 9 } }
    -- Schanze auf der langen Geraden zwischen den Kehren
    local h = near(segs, land, bl, 119, 74)
    segs[h].rampLift = 4
    for k = 3, 9 do segs[h + k].hw = max(segs[h + k].hw, 7.4) end
    segs[h].jumpRamp, segs[h].rampLane, segs[h].rampHalf, segs[h].rampTxt = true, 0, 1.3, "HOPP! NEUN LEBEN REICHEN!"
    S13.hops = { { segs, h } }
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
    for i = b + 1, b + 2 do segs[i].camMaxY = 38.6 + 7.4 end   -- unter dem Dach am Anfang des Wehrgangs

    G.boxSegs = {}
    local function at(x, z, lo, hi) return near(segs, lo or 1, hi or NUM_SEGS, x, z) end
    for _, i in ipairs({ at(40, -255, b + 1), at(92, -106, 1, a), at(63, 40, 1, a), at(0, 56 + IN_Z, a + 1, b), at(6, 156 + IN_Z, a + 1, b), at(-30, -31, b + 1), at(147, 14, b + 1), at(78, 147, b + 1),
                         at(100, 288, b + 1), at(-36, 247, b + 1), at(-158, 112, b + 1), at(-178, -92, b + 1), at(-154, -172, b + 1) }) do
      G.boxSegs[#G.boxSegs + 1] = i
      segs[i].hasBoxes = true
    end
    for _, p in ipairs({ { at(145, -200, b + 1), .3 }, { at(107, -132, 1, a), -.3 }, { at(65, 6, 1, a), .3 }, { at(0, 16 + IN_Z, a + 1, b), 0 }, { at(0, 104 + IN_Z, a + 1, b), 0 }, { lip - 6, 0 },
                         { at(144, 40, b + 1), 0 }, { bl - 6, 0 }, { at(66, 271, b + 1), -.35 }, { at(-146, 143, b + 1), .3 }, { at(-184, -30, b + 1), -.3 }, { at(-184, -36, b + 1), -.3 }, { at(-166, -138, b + 1), .3 } }) do
      segs[p[1]].boost, segs[p[1]].boostLane = true, p[2]
    end
    for _, p in ipairs({ { at(52, 60, 1, a), .3 }, { at(88, 96, b + 1), .35 }, { at(-6, 254, b + 1), -.3 } }) do
      segs[p[1]].puddle, segs[p[1]].puddleLane = true, p[2]
    end
  end

  local function pts(list, dy) local o = {} for i, p in ipairs(list) do o[i] = { p[1] + OX, p[2] + OZ, p[3] + (dy or 0), cut = p.cut } end return o end

  local KITCHEN_X = 24                       -- rechte Wand der Kueche, dahinter liegt der Geheimgang
  local function addRoutes(segs)
    local a, b = S13.cutIn, S13.cutOut
    local function at(x, z, lo, hi) return near(segs, lo or 1, hi or NUM_SEGS, x, z) end
    -- Umleitung durch Ruine und Wald, sie muendet in die letzte Kehre des Trails
    local from, join = at(125, -164, 1, a), at(44, 134, b + 1)
    local ruin = G.ROUTES.add({ name = "Ruine", paws = 1, detour = true, open = true, from = from, to = join, side = -1, sideB = -1, hw = 5.6, walls = true, lead = 0,
      pts = pts(RUIN_PTS), onEnter = function(r) if r.isPlayer then G.showBubble("BAUSTELLE SEIT 1290! UMLEITUNG!", 1.6, C.gold) end end })
    S13.ruin, S13.join = ruin, join
    local base = segs[from].ds
    for i = from, join do
      local s = ruin.segs[i]
      s.zMul, s.shadowY, s.coaster, s.tunnel, s.camMaxY, s.solidGround = base / s.ds, nil, true, 0, nil, true
      local x, z = s.wx - OX, s.wz - OZ
      s.zone = i < from + 6 and MEADOW or z < -14 and x < 8 and RUIN or x < -40 and RUIN or z > 0 and TRAIL or RUIN
      local u = min((i - from) / 14, (join - i) / 14, 1)       -- an beiden Enden so breit wie die Strasse
      s.hw = segs[u < .5 and i < from + 20 and i or join].hw * (1 - u) + 5.6 * u
      s.wallL, s.wallR = 1.05, 1.05
    end
    -- Schanze aus Staemmen
    local rs = ruin.segs
    -- Hinter jeder liegt ein gerades, breiteres Stueck zum Landen: Ein Sprung traegt je nach Tempo 30 bis 40 Einheiten weit,
    -- erst danach darf die naechste Schanze oder eine Kurve kommen. p[3] = Absprungtempo nach oben (sonst 4.5)
    for _, p in ipairs({ { -40, 65, 4 } }) do
      local i = near(rs, from, join, p[1], p[2])
      rs[i].rampLift = p[3]
      for k = 4, 20 do rs[i + k].hw = max(rs[i + k].hw, 5.6 + 1.2 * min(1, (k - 3) / 5, (21 - k) / 5)) end
      S13.hops[#S13.hops + 1] = { rs, i }
      rs[i].jumpRamp, rs[i].rampLane, rs[i].rampHalf, rs[i].rampTxt = true, 0, 1.3, "HOPP! NEUN LEBEN REICHEN!"
    end
    for _, p in ipairs({ { 40, -137 }, { -50, -27 }, { -69, 14 } }) do rs[near(rs, from, join, p[1], p[2])].boost = true end
    ruin.boxes = {}
    for _, p in ipairs({ { 84, -139 }, { -30, -39 }, { -66, 36 }, { 6, 94 } }) do
      local i = near(rs, from, join, p[1], p[2])
      rs[i].hasBoxes = true
      ruin.boxes[#ruin.boxes + 1] = i
    end

    -- Mutprobe: in der letzten Kehre geradeaus, ueber eine schmale Rampe und den Bach, am anderen Ufer wieder auf die Strasse
    local d0, d1 = at(45, 122, b + 1), at(4, 256, b + 1)
    local dare = G.ROUTES.add({ name = "Mutprobe", paws = 3, from = d0, to = d1, side = -1, sideB = -1, hw = 4.4, zone = TRAIL, archUp = 2.5, pts = pts(DARE_PTS), aheadTxt = "Mit Schwung ueber den Bach!",
      endBoost = 1.4, winTxt = "MUTPROBE BESTANDEN!", missTxt = "PLATSCH! DER BACH WAR BREITER!", lead = .5 })
    S13.dare = dare
    local ds = dare.segs
    for i = d0, d1 do ds[i].zMul, ds[i].coaster, ds[i].camMaxY, ds[i].tunnel, ds[i].solidGround, ds[i].shadowY = base / ds[i].ds, true, nil, 0, true, nil ds[i].wallL, ds[i].wallR = 1.05, 1.05 end
    local lip, land = near(ds, d0, d1, DARE_LIP[1], DARE_LIP[2]), near(ds, d0, d1, DARE_LAND[1], DARE_LAND[2])
    S13.dareLip, S13.dareLand = lip, land
    for i = land, d1 do                    -- nach der Landung zuegig hinauf: Die Strasse, in die sie muendet, liegt hoeher
      local s = ds[i]
      s.wy = max(s.wy, min(-73.45, -78.4 + (i - land) * s.ds * .21))
    end
    kicker(ds, lip, 5, 4)
    flight(ds, lip, land, .30, 36, .5, JUMP_DARE, -83)
    slopes(ds, lip - 6, d1)
    ds[lip].launchTxt = "MIAU! DIE JURY SCHAUT ZU!"
    ds[lip - 7].boost = true
    dare.lastEntry = lip - 6
    -- Einfahrt von Hand: Die Rampe faellt hier so steil, dass ROUTES.add die Oeffnung schon nach zwei Stuecken schliesst. In
    -- Runde 1 kommt man erst dahinter (bei join) auf die Strasse. Offen ist, wo der Rand der Strasse auf der Rampe liegt.
    for i = join - 1, d0 + 8 do
      local m, far = segs[i], nil
      for k = 0, 24 do
        local u, on = m.hw * (1 + k * .05), false
        local x, z = m.wx - m.rx * u, m.wz - m.rz * u
        for j = d0, dare.lastEntry do
          local s = ds[j]
          local dx, dz = x - s.wx, z - s.wz
          if abs(dx * s.rx + dz * s.rz) < s.hw * .95 and abs(dx * s.tx + dz * s.tz) < s.ds * .7 and abs(s.wy - m.wy) < 1.4 then on = true break end
        end
        if not on then break end
        far = u / m.hw
      end
      if not far then break end
      m.mouth = { rt = dare, side = -1, lim = far }
    end
    R3H.jumps[JUMP_DARE] = { respawnSeg = lip - 11, minSpd = .72, landHalfX = 1.5, thud = true, missTxt = "PLATSCH! DER BACH WAR BREITER!" }

    -- Geheimgang: vom Hof durch die Nordmauer, dahinter ein Gang neben dem Saal bis in die Kueche
    local g0, g1 = at(65, -42, 1, a), at(20, 172 + IN_Z, a + 1, b)
    local secret = G.ROUTES.add({ name = "Geheimgang", paws = 2, open = false, from = g0, to = g1, side = -1, sideB = -1, endLane = -.35, hw = 3.6, walls = true, task = "pfand", zone = HALL, gate = g0 + 25,
      endBoost = 1.2, winTxt = "DA WAR WAS IM KAMIN!", doneTxt = "WEGEZOLL BEZAHLT!",
      pts = pts({ { 61, -24, .2 }, { 54, -8, .2 }, { 47, 1.5, .2 }, { 39, 6, .2 }, { 34.8, 7, .2, cut = true }, { 38, 22 + IN_Z, IN_Y }, { 38, 40 + IN_Z, IN_Y }, { 38, 90 + IN_Z, IN_Y }, { 38, 118 + IN_Z, IN_Y }, { 33, 134 + IN_Z, IN_Y }, { 22, 143 + IN_Z, IN_Y },
                  { 8, 146.5 + IN_Z, IN_Y }, { -3, 152 + IN_Z, IN_Y }, { -6.5, 162 + IN_Z, IN_Y }, { -.5, 171 + IN_Z, IN_Y }, { 9, 174.5 + IN_Z, IN_Y } }) })
    S13.secret = secret
    for i = g0, g1 do
      local s = secret.segs[i]
      s.zMul, s.inside, s.tunnel = base / s.ds, s.part == 2 or nil, s.part == 2 and 3 or 0
      s.camMaxY = s.inside and IN_Y + 7.4 or nil
      s.solidGround = true
      if s.inside and s.wx - OX < KITCHEN_X then                  -- Kueche: weiter Bogen nach rechts, Platz bis zu Herd und Regalen
        s.open, s.softL, s.softR = true, nil, nil
        s.hw = 3.6 + 3.4 * min(1, (KITCHEN_X - s.wx + OX) / 10, (g1 - i) / 3)
        s.apart = 99                                              -- quer ueber die Strasse, ohne sie zu nehmen
      end
      if s.cut then
        s.stop = { wx = 34.8 + OX, wy = .2, wz = 7 + OZ, hw = 3.6, rx = s.rx, rz = s.rz, tx = s.tx, ty = s.ty, tz = s.tz }
        S13.secretCut = i
      end
    end
    for i = S13.secretCut - 2, S13.secretCut do secret.segs[i].camMaxY = 6.6 end
    secret.segs[S13.secretCut + 12].boost = true

    -- Huehnerhof: innen am Weinberg vorbei
    local h0, h1 = at(-173, 38, b + 1), at(-95, -230, b + 1)
    local coop = G.ROUTES.add({ name = "Huehnerhof", paws = 1, open = false, from = h0, to = h1, side = -1, sideB = -1, hw = 4, walls = true, task = "miau", gate = h0 + floor((h1 - h0) * .42), zone = HILL,
      endBoost = 1.0, winTxt = "GACK! ABGEKUERZT!", pts = pts(COOP_PTS) })
    S13.coop = coop
    coop.archUp, coop.rise = 4.2, 5
    for i = h0, h1 do local s = coop.segs[i] s.zMul, s.solidGround = base / s.ds, true end
    for _, k in ipairs({ .25, .7 }) do coop.segs[h0 + floor((h1 - h0) * k)].boost = true end
  end

  ---------------------------------------------------------------------------
  -- 4. Fahrbahn malen
  ---------------------------------------------------------------------------
  local KERB = {
    [MEADOW] = { { 226, 62, 58 }, { 250, 246, 236 } }, [COURT] = { { 206, 44, 52 }, { 250, 200, 62 } }, [VALLEY] = { { 92, 150, 78 }, { 244, 238, 214 } }, [HILL] = { { 140, 62, 120 }, { 246, 236, 214 } },
    [TRAIL] = { { 150, 108, 68 }, { 118, 84, 54 } }, [SPRING] = { { 92, 150, 78 }, { 250, 214, 120 } }, [RUIN] = { { 176, 168, 146 }, { 140, 134, 116 } },
  }
  local RAIL, POST = { 172, 124, 78 }, { 118, 82, 52 }

  --- Steilkurven: Aussen in den Kehren des Trails steigt der Belag zu einem Erdwall an, auf den man hinauffaehrt.
  --- s.berm = wie hoch (0 bis 1), Vorzeichen = Seite (1 rechts). An beiden Enden laeuft er ueber RAMP Segmente aus.
  local BERM_H, BERM_IN, BERM_OUT, RAMP = 3.2, 2.2, 2.6, 4      -- Hoehe, Anfang innerhalb und Krone ausserhalb des Fahrbahnrands
  local BERM_U = { 0, .35, .68, 1 }                             -- Knicke im Querschnitt, dazwischen gerade
  local function bermH(u) return u ^ 1.7 end
  function S13.bermAt(b, over)                                  -- over = Abstand vom Fahrbahnrand nach aussen
    local u = max(0, min(1, (over + BERM_IN) / (BERM_IN + BERM_OUT)))
    for k = 1, 3 do
      local p, q = BERM_U[k], BERM_U[k + 1]
      if u <= q then return BERM_H * b * (bermH(p) + (bermH(q) - bermH(p)) * (u - p) / (q - p)) end
    end
    return BERM_H * b
  end

  --- Malt segs[from..to-1]. o: surf(s) -> Textur, Farbe; hw (Rand), rail, skirt (Boeschungsfarbe), use(i), maxD
  local function paintRoad(segs, from, to, nextOf, o)
    local most, tight = full() and 2 or 5, full() and .05 or .3   -- wo es gerade ist, fasst ein Stueck mehrere Segmente zusammen (Tab5 bis zu fuenf)
    local lift, sincePost, reach = o.lift or .30, 99, full() and 1e9 or 165      -- Tab5: hoechstens 4200 Dreiecke im Bild
    local function plain(s) return not (s.cut or s.gap or s.boost or s.puddle or s.kicker) end
    local function p(e, off, y) return { e.wx - OX + e.rx * off, e.wy + y, e.wz - OZ + e.rz * off } end
    local tail = {}                                               -- je Seite: bis wohin das Gelaender reicht
    local function postAt(e, side)
      local w, d = side * (e.hw + 1.2), K.maxD
      K.maxD = full() and 170 or 80
      if full() then
        local x = p(e, w, 0)
        K.box(x[1] - .28, x[2] - 1, x[3] - .28, x[1] + .28, x[2] + 2.3, x[3] + .28, POST, nil, nil, true)
      else K.quad(p(e, w - .3, 2.2), p(e, w + .3, 2.2), p(e, w + .3, -1), p(e, w - .3, -1), POST) end
      K.maxD = d
    end
    local function stop(side) if tail[side] then postAt(tail[side], side) tail[side] = nil end end      -- kein Gelaender endet ohne Pfosten
    local i = from
    while i < to do
      local s, n, bend = segs[i], 1, abs(segs[i].dYaw or 0)
      while n < most and plain(s) and i + n < to and (not full() or i % 2 == 0) do
        local e = segs[i + n]
        bend = bend + abs(e.dYaw or 0) + abs(e.ty - s.ty)
        if not plain(e) or e.zone ~= s.zone or e.noRailL ~= s.noRailL or e.noRailR ~= s.noRailR or bend > tight then break end
        n = n + 1
      end
      local q = nextOf(i + n - 1)
      local shown = not s.gap and q and (not o.use or o.use(i, s))
      if not shown or not o.rail or o.noRail and o.noRail(i, s) then stop(-1) stop(1) end
      if shown then
        K.maxD = min(o.maxD or 300, reach)
        local tex, col, us = o.surf(s, i)
        K.solid = true
        if not o.bare then K.quad(p(q, -q.hw, lift), p(q, q.hw, lift), p(s, s.hw, lift), p(s, -s.hw, lift), col or K.WHITE, tex, us or 2, .5 * n, { 0, 1, 0 }) end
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
          K.maxD = full() and 170 or 80
          sincePost = sincePost + n
          local post = sincePost >= (full() and 3 or 12)
          if post then sincePost = 0 end
          -- Anlieger: aussen in den Kehren des Trails steht statt des Gelaenders ein Erdwall
          local b0, b1 = o.berm and s.berm or 0, o.berm and q.berm or 0
          local wall = b0 + b1 > 0 and 1 or b0 + b1 < 0 and -1 or 0
          b0, b1 = max(0, b0 * wall), max(0, b1 * wall)
          for side = -1, 1, 2 do
            local w = side * (s.hw + 1.2)
            if side == wall and not (s.mouth and s.mouth.side == side or side < 0 and s.noRailL or side > 0 and s.noRailR) then
              local post0 = K.maxD
              K.maxD = o.maxD or 260
              local span = BERM_IN + BERM_OUT
              for k = full() and 1 or 2, 3 do                    -- Tab5: zwei Flaechen genuegen
                local u, v = k == 2 and not full() and 0 or BERM_U[k], BERM_U[k + 1]
                local function e(g, b, w) local off = w * span - BERM_IN return p(g, side * (g.hw + off), lift + .03 + S13.bermAt(b, off)) end
                K.quad(e(q, b1, v), e(s, b0, v), e(s, b0, u), e(q, b1, u), k == 3 and { 226, 188, 142 } or { 244, 222, 190 }, T.DIRT, 1, .5, { -side * s.rx, 1, -side * s.rz })
              end
              if full() then K.quad(p(q, side * (q.hw + 5.4), -2.4), p(s, side * (s.hw + 5.4), -2.4), p(s, side * (s.hw + BERM_OUT), lift + BERM_H * b0), p(q, side * (q.hw + BERM_OUT), lift + BERM_H * b1), { 150, 116, 82 }, T.LEAF, 1, .8, { side * s.rx, .6, side * s.rz }) end
              K.maxD = post0
              stop(side)
            elseif not (s.mouth and s.mouth.side == side or side < 0 and s.noRailL or side > 0 and s.noRailR) then
              K.quad(p(q, side * (q.hw + 1.2), 1.9), p(s, w, 1.9), p(s, w, 1.45), p(q, side * (q.hw + 1.2), 1.45), RAIL, nil, 1, 1, { -side * s.rx, .5, -side * s.rz })
              if post or not tail[side] then postAt(s, side) end
              tail[side] = q
            else stop(side) end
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
    stop(-1) stop(1)
    K.maxD = 0
  end

  --- s.free = wie weit die Bahn seitlich neben der Hauptstrecke liegt (kleiner 0: sie ueberdecken sich noch)
  local function measureFree(rt, segs)
    for i = rt.from, rt.to do
      local s, best = rt.segs[i], 1e9
      for k = max(1, i - 45), min(NUM_SEGS, i + 45) do
        local m = segs[k]
        if not m.gap and not m.inside and abs(m.wy - s.wy) < 12 then      -- der Wehrgang hoch ueber der Ruine zaehlt nicht
          local d = sqrt((s.wx - m.wx) ^ 2 + (s.wz - m.wz) ^ 2) - m.hw - s.hw
          if d < best then best = d end
        end
      end
      s.free = best
    end
  end

  --- Gelaender fehlt nur dort, wo wirklich eine andere Bahn daneben liegt (noRailL, noRailR), je Seite fuer sich.
  --- Alles andere ist eingezaeunt: Wo keine Grenze zu sehen ist, darf auch keine sein.
  local function borders(segs)
    local lists = { { segs, 1, NUM_SEGS } }
    for _, rt in ipairs({ S13.ruin, S13.dare, S13.coop }) do lists[#lists + 1] = { rt.segs, rt.from, rt.to } end
    local function beside(own, i, x, z, y, reach)
      for _, l in ipairs(lists) do
        if l ~= own then
          for k = max(l[2], i - 45), min(l[3] - 1, i + 45) do
            local m = l[1][k]
            if not m.gap and not m.inside and not (l[1] == segs and k > 30 and k < S13.land) and abs(m.wy - y) < 5 then
              local dx, dz = x - m.wx, z - m.wz
              local along = dx * m.tx + dz * m.tz
              if along > -1.5 and along < m.ds + 1.5 and abs(dx * m.rx + dz * m.rz) < m.hw + reach then return true end
            end
          end
        end
      end
    end
    for _, l in ipairs(lists) do
      for i = l[2], l[3] do
        local s = l[1][i]
        if not s.gap and not s.inside then
          local q = l[1][min(i + 1, l[3])]                        -- das Stueck reicht bis zum naechsten Segment und darf dort nicht quer stehen
          local function open(side)
            local o, u = side * (s.hw + 1.2), side * (q.hw + 1.2)
            return beside(l, i, s.wx + s.rx * o, s.wz + s.rz * o, s.wy, 1.15) or beside(l, i, q.wx + q.rx * u, q.wz + q.rz * u, q.wy, -.3) or nil
          end
          s.noRailL, s.noRailR = open(-1), open(1)
        end
      end
    end
  end

  --- s.deck = wie weit die Hauptstrecke ueber der Bahn liegt, an fuenf Stellen quer (-1 bis 1). Darauf stehen dann die Karts,
  --- sonst versinken sie beim Ein- und Ausfahren (ROUTES.eval).
  local function deck(rt, segs)
    for i = rt.from, rt.to do
      local s, d = rt.segs[i], nil
      for k = 0, not s.gap and 4 or -1 do
        local off = (k / 2 - 1) * s.hw
        local x, z, top = s.wx + s.rx * off, s.wz + s.rz * off, 0
        for j = max(1, i - 14), min(NUM_SEGS, i + 14) do
          local m = segs[j]
          local dx, dz = x - m.wx, z - m.wz
          local along = dx * m.tx + dz * m.tz
          if not m.gap and not m.inside and along > -.1 and along < m.ds + .1 and abs(dx * m.rx + dz * m.rz) < m.hw then
            local h = m.wy + (segs[j % NUM_SEGS + 1].wy - m.wy) * along / m.ds - s.wy
            if h > top and h < 3 then top = h end
          end
        end
        if top > .05 then d = d or { 0, 0, 0, 0, 0 } d[k + 1] = top end
      end
      s.deck = d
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

  --- Schanze auf dem Trail: Der Weg selbst steigt ueber UP Segmente bis zur Absprungkante i und faellt dahinter flacher
  --- wieder ab. So rollen die Karts hinauf, statt durch ein Bauteil zu fahren, das nur auf der Bahn steht.
  local HUMP_UP, HUMP_DOWN, HUMP_H = 4, 6, 2.6
  function S13.humpAt(k) return k <= 0 and HUMP_H * max(0, 1 + k / HUMP_UP) ^ 1.3 or HUMP_H * (1 - min(1, k / HUMP_DOWN)) ^ 1.5 end
  S13.HUMP_UP, S13.HUMP_DOWN = HUMP_UP, HUMP_DOWN
  local function hump(rs, i)
    for k = -HUMP_UP, HUMP_DOWN do
      local s = rs[i + k]
      s.kickBase, s.kicker = s.wy, true
      s.wy = s.wy + S13.humpAt(k)
    end
    slopes(rs, i - HUMP_UP - 1, i + HUMP_DOWN + 1)
  end

  local function berms(segs)
    local free, h = {}, S13.hops[1][2]
    for i = S13.land + 2, S13.brookLip - 2 do
      local s = segs[i]
      local side = (s.dYaw or 0) > .05 and -1 or (s.dYaw or 0) < -.05 and 1 or nil
      if side and s.zone == TRAIL and not s.gap and not s.kicker and not (h - HUMP_UP - 2 <= i and i <= h + HUMP_DOWN + 2)
         and not (s.mouth and s.mouth.side == side) and not (side < 0 and s.noRailL) and not (side > 0 and s.noRailR) then free[i] = side end
    end
    -- Kurze Boegen (unter sechs Segmenten) bekommen einen Zaun: Ein Wall waere dort nur ein eckiger Stummel
    local run = nil
    for i = S13.land + 2, S13.brookLip - 1 do
      if run and free[i] ~= free[run] then
        if i - run < 6 then for k = run, i - 1 do free[k] = nil end end
        run = nil
      end
      if not run and free[i] then run = i end
    end
    for i, side in pairs(free) do
      local n = RAMP
      for k = 1, RAMP - 1 do if free[i - k] ~= side or free[i + k] ~= side then n = k break end end
      segs[i].berm = side * n / RAMP
      -- Am Wall prallt man nicht ab, man rutscht an ihm entlang, auch wo er auslaeuft
      for k = 0, 2 do segs[i + k][side < 0 and "softL" or "softR"] = true end
    end
  end

  --- Wo Mauern stehen: Das Kart haelt mit seiner halben Breite Abstand, und auch ein Huepfer fuehrt nicht hindurch (s.closed).
  local KART_HALF = 1.35
  -- Strecken ohne Gelaender, je Bahn: Hier fehlt es beiderseits (paintRoad laesst es weg, enclose setzt keine Grenze)
  local NO_RAIL = {
    main = function(i) return i > S13.cutIn - 14 and i < S13.land end,
  }
  local function enclose(segs)
    local function free(s, left, right)
      s.closed = true
      s.wallL = min(1.05, (left - KART_HALF) / s.hw)
      s.wallR = min(1.05, (right - KART_HALF) / s.hw)
    end
    local a, b = S13.cutIn, S13.cutOut
    for i = near(segs, 1, a, 13.6, 34), a do free(segs[i], 6, 6) end                    -- Torhaus bis zur Tuer des Wohnhauses
    for i = a + 1, b do
      local s = segs[i]
      local z = s.wz - OZ - IN_Z
      if s.zone == TOWER then free(s, s.hw + .2, i > b - 4 and 5.8 or 6.7)                                   -- links Gelaender, rechts die runde Mauer
      elseif z < 22 then free(s, 6.6, 6.6)                                              -- dunkler Gang, danach der schmale Laeufer
      elseif z < 92 then free(s, 6.9, 6.9)                                              -- Tafel, am Rand liegen die Baguettes
      elseif z < 134 then free(s, 7.2, 7.2)
      else free(s, 7.4, 7.4) end
    end
    for i = b + 1, S13.lip - 1 do local x = segs[i].wx - OX free(segs[i], segs[i].hw + (x > 18 and x < 40 and .1 or .8), segs[i].hw + .8) end   -- Wehrgang mit Brustwehr
    for _, i in ipairs({ S13.coop.from + 2, S13.coop.gate + 1 }) do                         -- Schild und Stall am Huehnerhof
      for k = i - 2, i + 3 do local s = S13.coop.segs[k] free(s, s.hw + .1, s.hw + .1) end
    end
    for i = S13.dare.from + 10, S13.dare.from + 15 do local s = S13.dare.segs[i] free(s, s.hw + .1, s.hw + .1) end     -- Schild der Mutprobe
    for _, h in ipairs(S13.hops) do                                                     -- Staemme und Pfloecke neben den Schanzen
      for k = -HUMP_UP, HUMP_DOWN do local s = h[1][h[2] + k] free(s, s.hw + .1, s.hw + .1) end
    end
    -- Gelaender stehen 1.2 neben der Fahrbahn: Dort haelt das Kart mit dem Rad daran
    local function fence(list, from, to, noRail)
      for i = from, to do
        local s = list[i]
        if not s.gap and not s.closed and not (noRail and noRail(i, s)) then
          local lim = 1 + (1.2 - .4 - KART_HALF) / s.hw
          s.closed = true
          if not s.noRailL and not (s.mouth and s.mouth.side < 0) then s.wallL = lim end
          if not s.noRailR and not (s.mouth and s.mouth.side > 0) then s.wallR = lim end
          -- Steilkurve: bis kurz unter die Krone des Walls
          local b = s.berm or 0
          if b < 0 and s.wallL then s.wallL = lim + (1.2 + .55) * -b / s.hw elseif b > 0 and s.wallR then s.wallR = lim + (1.2 + .55) * b / s.hw end
        end
      end
    end
    fence(segs, 1, NUM_SEGS, NO_RAIL.main)
    fence(S13.ruin.segs, S13.ruin.from, S13.join)
    fence(S13.dare.segs, S13.dare.from, S13.dare.to)
    fence(S13.coop.segs, S13.coop.from, S13.coop.to)
    -- Wo eine andere Bahn einmuendet und deshalb das Gelaender fehlt, prallt man auch nicht ab
    for _, l in ipairs({ { segs, 1, NUM_SEGS }, { S13.ruin.segs, S13.ruin.from, S13.join }, { S13.dare.segs, S13.dare.from, S13.dare.to }, { S13.coop.segs, S13.coop.from, S13.coop.to } }) do
      for i = l[2], l[3] do
        local s = l[1][i]
        if not s.inside then
          if l[1] ~= segs then s.softL, s.softR = nil, nil end
          if s.noRailL then s.softL = true end
          if s.noRailR then s.softR = true end
        end
      end
    end
    local rs = S13.secret.segs
    for i = S13.secret.from + 5, S13.secretCut - 5 do rs[i].closed = true end
    for i = S13.secretCut - 4, S13.secret.to do local z = rs[i].wz - OZ - IN_Z free(rs[i], z > 134 and z < 143 and rs[i].inside and 3 or rs[i].hw + .05, rs[i].hw + .05) end
    for i = S13.secretCut + 1, S13.secret.to do if rs[i].open then rs[i].wallL, rs[i].wallR = 1.05, 1.05 end end      -- in der Kueche steht rechts und links nichts im Weg
  end

  --- Steg ueber den Bach hinter dem Hasenbruennele: Hier bleibt der Boden, wie er ist
  function S13.onBridge(s)
    local x, z = s.wx - OX, s.wz - OZ
    return x < -85 and z > 100 and abs(z - CASTLE.bach(x)) < 17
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
    paintRoad(segs, 1, 4, nextOf, { surf = function() return nil end, bare = true, kerb = false, rail = true, skirt = EARTH })      -- Startfeld: nur Zaun und Boeschung
    paintRoad(segs, 4, split, nextOf, { surf = function() return T.DIRT end, rail = true, skirt = EARTH })
    local bridge = split
    while segs[bridge].zone == MEADOW do bridge = bridge + 1 end
    S13.stub = bridge                                             -- bis hierher gibt es die Strasse auch in Runde 1
    segs.hide = function(i) return i >= bridge and i < S13.land and not S13.stands() end
    paintRoad(segs, split, bridge, nextOf, { surf = function() return T.DIRT end, rail = true, skirt = EARTH })
    -- Ohne Bruecke (Runde 1) endet die Strasse hier: Stirnseite zu, sonst sieht man bei der Kamerafahrt am Start darunter durch
    do
      local e = segs[bridge]
      local function p(off, y) return { e.wx - OX + e.rx * off, e.wy + y, e.wz - OZ + e.rz * off } end
      K.maxD = full() and 260 or 120
      K.quad(p(-e.hw - .5, .30), p(e.hw + .5, .30), p(e.hw + 3.4, -4.6), p(-e.hw - 3.4, -4.6), EARTH, nil, 1, 1, { e.tx, 0, e.tz })
      K.maxD = 0
    end
    r3d.interior(true)
    paintRoad(segs, bridge, a + 1, nextOf, {
      surf = function(s) if s.zone == BRIDGE then return T.WOOD, nil, 2 end return T.COB end,
      rail = true, noRail = NO_RAIL.main, skirt = nil })
    r3d.interior(false)
    paintRoad(segs, S13.land, NUM_SEGS + 1, nextOf, { rail = true, skirt = EARTH, skirtTex = T.LEAF, noSkirt = function(i) return S13.onBridge(segs[i]) end, berm = true,
      surf = function(s)
        if S13.onBridge(s) then return T.WOOD, nil, 2 end
        if s.zone == TRAIL then return T.DIRT, { 250, 236, 210 } end
        return (s.zone == HILL or s.zone == MEADOW) and T.DIRT or T.COB, (s.zone == VALLEY or s.zone == SPRING) and { 232, 222, 200 } or nil
      end })
    for i = S13.ruin.from + 1, S13.join do if S13.ruin.segs[i].free > 2.5 then S13.ruinGate = i break end end
    local rs, ds, cs = S13.ruin.segs, S13.dare.segs, S13.coop.segs
    paintRoad(rs, S13.ruin.from + 3, S13.join - 2, function(i) return rs[i + 1] end, { use = function(_, s) return s.free > -11 end, lift = .24,
      surf = function(s) return T.DIRT, s.zone == RUIN and { 236, 226, 206 } or { 250, 240, 222 } end, rail = true, skirt = { 146, 116, 82 }, skirtTex = T.LEAF,
      noSkirt = function(i) return rs[i].free < 6 end })
    paintRoad(ds, S13.dare.from, S13.dare.to, function(i) return ds[i + 1] end, { surf = function() return T.DIRT, { 250, 236, 210 } end, rail = true, skirt = { 146, 116, 82 }, skirtTex = T.LEAF })
    paintRoad(cs, S13.coop.from, S13.coop.to, function(i) return cs[i + 1] end, { surf = function() return T.DIRT, { 244, 226, 180 } end, rail = true, skirt = EARTH, noSkirt = function(i) return cs[i].free < 1 end })
    -- Keile an Ein- und Ausfahrt: Die Abkuerzung waechst aus der Strasse heraus, statt mit einer Luecke daneben anzufangen
    for _, w in ipairs({ { S13.dare, { 250, 236, 210 } }, { S13.coop, { 244, 226, 180 } } }) do
      for e = 0, 1 do
        G.ROUTES.wedge(w[1], e == 0, .28, function(x0, y0, z0, x1, y1, z1, x2, y2, z2, x3, y3, z3)
          K.maxD, K.solid = 260, true
          K.quad({ x0 - OX, y0, z0 - OZ }, { x1 - OX, y1, z1 - OZ }, { x2 - OX, y2, z2 - OZ }, { x3 - OX, y3, z3 - OZ }, w[2], T.DIRT, 1, .5, { 0, 1, 0 })
          K.maxD, K.solid = 0, false
        end)
      end
    end
    -- ... und der Zwickel zwischen beiden Bahnen ist befestigt, bis das Gelaender beginnt
    for _, w in ipairs({ { S13.dare, { 250, 236, 210 } }, { S13.coop, { 244, 226, 180 } } }) do
      local rt = w[1]
      local prev
      for i = rt.from, rt.to do
        local s, q = rt.segs[i], nil
        if s.free > -.6 and s.free < 3.4 then
          local m = segs[near(segs, max(1, i - 30), min(NUM_SEGS, i + 30), s.wx - OX, s.wz - OZ)]
          local x, z = s.wx - OX + s.rx * (s.hw - .4), s.wz - OZ + s.rz * (s.hw - .4)
          local along = (x + OX - m.wx) * m.tx + (z + OZ - m.wz) * m.tz
          local o = -(m.hw - .4)
          q = { { x, s.wy + .27, z }, { m.wx - OX + m.rx * o + m.tx * along, m.wy + m.ty * along + .27, m.wz - OZ + m.rz * o + m.tz * along } }
          if abs(q[1][2] - q[2][2]) > 1.8 then q = nil end
        end
        if prev and q then
          K.maxD, K.solid = 260, true
          K.quad(q[1], q[2], prev[2], prev[1], w[2], T.DIRT, 1, .5, { 0, 1, 0 })
          K.maxD, K.solid = 0, false
        end
        prev = q
      end
    end
    r3d.interior(true)
    HALLE.paintRoads(paintRoad, segs, nextOf)
    local st = { signOnly = true, turbo = T.TURBO }
    G.ROUTES.paint(S13.secret, st)
    r3d.interior(false)
    G.ROUTES.paint(S13.coop, st)                -- draussen: Bogen und Tor stehen auch, solange die Burg noch Ruine ist
    G.ROUTES.paint(S13.dare, st)
  end

  ---------------------------------------------------------------------------
  -- 4b. Tore: Durch die Oeffnung sieht man den Ort, an dem die Strecke weitergeht
  ---------------------------------------------------------------------------
  -- Innenraeume liegen tief unten (IN_Y). Naehert sich ein Fahrer einem Tor, bekommt die Engine beide Seiten genannt
  -- (r3d.portal) und zeichnet durch die Oeffnung den anderen Ort. Karts, Figuren und Kamera rechnet map/cross um.
  -- Ein Tor: { out, inn = { x, y, z, yaw } derselbe Punkt draussen und drinnen, enter = geht es hinein?, Oeffnung, Segmente }
  local SPLIT, SHOW = -500, 95              -- darunter liegt der Innenraum; so nah muss man einem Tor sein

  local function door(from, to, enter, off, halfW, y0, y1, route)
    local function spot(p, s)
      local h = sqrt(s.tx * s.tx + s.tz * s.tz)
      return { x = p.wx + s.tx / h * off, y = p.wy, z = p.wz + s.tz / h * off, yaw = math.atan(s.tx, s.tz) }
    end
    local a, b = spot(from.stop, from), spot(to, to)
    return { out = enter and a or b, inn = enter and b or a, enter = enter, halfW = halfW, y0 = y0, y1 = y1, route = route }
  end

  local function buildDoors(segs)
    local a, b, c, rs = S13.cutIn, S13.cutOut, S13.secretCut, S13.secret.segs
    S13.doors = { door(segs[a], segs[a + 1], true, 0, 6, -1.2, 9.4), door(segs[b], segs[b + 1], false, 0, 6.2, -1, 9.6), door(rs[c], rs[c + 1], true, 2.6, 4.4, -.6, 7.2, S13.secret) }
  end

  local VD = {}                              -- Tor des Bildes, das gerade entsteht: here = Raum des Fahrers, there = der andere
  function VD.turn(x, z) return x * VD.c - z * VD.s, x * VD.s + z * VD.c end      -- Richtung aus dem anderen Raum
  --- Punkt aus dem anderen Raum an die Stelle, wo man ihn durch das Tor sieht. nil: liegt schon hier oder zu weit weg
  function VD.map(x, y, z)
    if (y < SPLIT) == VD.low then return nil end
    local h, t = VD.here, VD.there
    local dx, dz = x - t.x, z - t.z
    if dx * dx + dz * dz > SHOW * SHOW then return nil end
    dx, dz = VD.turn(dx, dz)
    return h.x + dx, h.y + y - t.y, h.z + dz
  end
  --- Kamera, die mit dem Kart gerade durch das Tor geht
  function VD.cross(x, y, z)
    local mx, my, mz = VD.map(x, y, z)
    if mx then return mx, my, mz end
    return x, y, z
  end

  --- Tor, durch das dieser Fahrer gerade sieht oder faehrt
  function S13.viewDoor(pl)
    S13.eye = pl
    if not (S13.stands() and S13.doors and pl) then return nil end
    local s = G.ROUTES.segFor(pl)
    if not s then return nil end
    local low, best, bd = s.inside or false, nil, SHOW
    for _, d in ipairs(S13.doors) do
      if not d.route or d.route == pl.route then
        local p = low and d.inn or d.out
        local dx, dz = s.wx - p.x, s.wz - p.z
        local dist = sqrt(dx * dx + dz * dz)
        local ahead = -(dx * sin(p.yaw) + dz * cos(p.yaw))                       -- noch davor?
        if dist < bd and (low == d.enter and ahead < 4 or low ~= d.enter and ahead > -4) and ahead > -24 and abs(s.wy - p.y) < 14 then best, bd = d, dist end
      end
    end
    if not best then return nil end
    VD.door, VD.low, VD.here, VD.there = best, low, low and best.inn or best.out, low and best.out or best.inn
    VD.dist = bd
    VD.dyaw = VD.there.yaw - VD.here.yaw
    VD.c, VD.s = cos(VD.dyaw), sin(VD.dyaw)
    return VD
  end

  local function pushDoor()
    local d = G.viewDoor
    if not d then return end
    local h, t, o = d.here, d.there, d.door
    -- vorn liegt, woher man kommt: draussen (0) beim Hineinfahren, der Innenraum (1) beim Hinausfahren
    r3d.portal(h.x, h.y, h.z, sin(h.yaw), cos(h.yaw), o.halfW, o.y0, o.y1, t.x, t.y, t.z, d.dyaw, o.enter and 0 or 1, d.low == o.enter, SPLIT)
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
        if s and not s.gap and not s.inside then out[#out + 1] = { s.wx - OX, s.wz - OZ, s.kickBase or s.wy, s.hw, over and over(s), list } end
      end
    end
    add(segs, 1, S13.cutIn, function(s) local z = s.wz - OZ return s.zone == BRIDGE and z > -150 and z < -48 end)
    add(segs, S13.land, NUM_SEGS, S13.onBridge)
    add(S13.ruin.segs, S13.ruin.from, S13.join)
    add(S13.dare.segs, S13.dare.from, S13.dare.to)
    add(S13.coop.segs, S13.coop.from, S13.coop.to)
    add(S13.secret.segs, S13.secret.from, S13.secretCut)
    return out
  end

  function G.buildCastle3D()
    G.use3d = true
    G.roadTop = 0.30
    G.NUM_SEGS = NUM_SEGS
    if r3d.set_res then r3d.set_res(G.res3dMode) end
    r3d.clear()
    G.M3.applySun(G.TRACKS[G.trackIdx])
    S13.loadAssets()
    initTextures()
    K.reset()
    R3H.props = {}
    local segs, total = buildSegments()
    G.SEG_LEN = floor(total / NUM_SEGS / WORLD_PER_Z + .5)       -- lange Segmente zaehlen mehr, sonst faehrt man hier schneller als anderswo
    G.TRACK_LEN = NUM_SEGS * G.SEG_LEN
    addFeatures(segs)
    addRoutes(segs)
    for _, rt in ipairs({ S13.ruin, S13.dare, S13.coop }) do measureFree(rt, segs) end
    settle(S13.ruin, segs, S13.join - 60, S13.join)
    for i = 1, NUM_SEGS do segs[i].y = 0 end                      -- Hoehe fuer die gemalte Ansicht, die es hier nicht gibt
    for _, h in ipairs(S13.hops) do hump(h[1], h[2]) end    -- erst jetzt: settle verschiebt den Weg noch
    for _, rt in ipairs({ S13.ruin, S13.dare, S13.coop }) do deck(rt, segs) end
    borders(segs)
    berms(segs)
    G.bermAt = S13.bermAt
    if r3d.set_track_spline then r3d.set_track_spline(segs, G.SEG_LEN) end
    for i = 1, S13.cutIn do if segs[i].zone == COURT and abs(segs[i].wz - OZ + 4) < 7 then segs[i].noRailL, segs[i].wallL = true, .92 end end      -- und hier der Geheimgang
    enclose(segs)
    for _, rt in ipairs({ S13.ruin, S13.dare, S13.secret, S13.coop }) do G.ROUTES.compact(rt.segs, rt.from, rt.to) end
    G.ROUTES.compact(segs, 1, NUM_SEGS)
    do                                                              -- Kueche und Vorraum zum Turm: frei fahren bis an die Waende
      local first, last = S13.cutIn + 1, S13.cutOut
      while segs[first].wz - OZ - IN_Z < 131 do first = first + 1 end
      last = first
      while segs[last + 1].wx - OX < 34 do last = last + 1 end
      HALLE.room(segs, first, last, S13.secret)
    end
    G.trackCuts = { [S13.cutIn] = segs[S13.cutIn], [S13.cutOut] = segs[S13.cutOut] }
    CASTLE.build(groundLines(segs))
    buildRoads(segs)
    LIFE.build()
    DEKO.build(segs)
    r3d.interior(true)
    HALLE.build(HELIX)
    r3d.interior(false)
    buildDoors(segs)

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
    S13.ruin.open, S13.secret.open, S13.coop.open = false, true, true
    LIFE.lights()
  end

  --- Zu sehen ist es erst, wenn der Spieler auf die Burg zufaehrt: Staubwolke, darin tauscht die Ruine mit der Burg.
  local function raise(r, now, pl)
    S13.raised[r] = now
    if r ~= pl then return end
    sfx.play("cheer")
    G.showBubble("DIE BURG STEHT WIEDER! HEREINSPAZIERT!", 2.6, C.gold)
  end

  function S13.resetRuntime()
    S13.built, S13.raised, S13.eye, S13.siege = false, {}, nil, false
    S13.ruin.open, S13.dare.open, S13.secret.open, S13.coop.open = true, true, false, true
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
        if not r.route and (r.lap or 1) >= G.ROUTES.raceLap() and r.z > S13.rebuildAt * G.SEG_LEN then S13.rebuild() break end
      end
    end
    if G.PROG and pl then                                  -- fuer die Aufgaben der Strecke
      local at = pl.z // G.SEG_LEN + 1
      if pl.route == S13.dare and at > S13.dareLand + 3 and (G.fallTimer or 0) <= 0 then G.PROG.run.brook = true end
      if pl.route == S13.secret and at > S13.secretCut + 4 then G.PROG.run.secret = true end
    end
    for _, r in ipairs(S13.built and G.racers or {}) do
      if not S13.raised[r] and not r.route then
        local at, lap = r.z // G.SEG_LEN + 1, r.lap or 1
        -- dazu wer in Runde 1 so spaet kommt, dass der Weg zur Ruine schon zu ist und er durch die Burg muss
        if lap > 1 or lap == 1 and (at > S13.viewAt or at > S13.ruin.from + 2 and at <= S13.cutOut) then raise(r, now, pl) end
      end
    end
    LIFE.step()
    for _, r in ipairs(G.racers or {}) do
      local s = G.ROUTES.segFor(r)
      local part = s and s.inside and 2 or 1
      if r.s13Part and r.s13Part ~= part then
        if r == pl and not r3d.portal then S13.fadeAt = now end       -- aeltere Engine ohne r3d.portal: kurz abblenden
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
    pushDoor()
    -- Tab5: Von der Ebene aus stehen Burg, Graben und Wiese zugleich im Bild, dafuer reicht die Sicht dort weniger weit.
    -- Im Torhaus sieht man nur Mauern und den Saal, dort noch weniger weit.
    -- Der Talboden (track13_castle.lua) liegt von hier aus ohnehin hinter dem Burgberg.
    if not full() and r3d.set_dist_scale then r3d.set_dist_scale((G.view or 1) * (G.viewDoor and G.viewDoor.dist < 60 and not G.viewDoor.low and .4 or (cz or 0) < OZ - 60 and .68 or 1)) end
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
