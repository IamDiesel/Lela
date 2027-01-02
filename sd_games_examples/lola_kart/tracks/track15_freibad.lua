-- Lola-Kart 3D · Strecke 15: "Freibad Wasserscheu"
--
-- Ein Freibad fuer Katzen, die kein Wasser moegen. Eine Runde:
--   Drehkreuz -> Fussbecken -> Babybecken -> den Rutschenberg hinauf und die rosa Rutsche hinunter -> Stroemungskanal ->
--   Kiosk -> Liegewiese -> Beachvolleyball -> Spielplatz -> Wellenbad -> Zehner (durch die Wolken) -> Sprungbecken -> Ziel
--
-- Was sich veraendert (core/events.lua):
--   Mitte     "Wellengang!" Im Wellenbad rollen Wellen ueber die Bahn.
--   Finale    "Badeschluss!" Bademeister Kralle zieht den Stoepsel, alle fahren quer durch das leere Wellenbecken.
-- Abkuerzungen (core/routes.lua):
--   1 Pfote   RAUPENTUNNEL    mit der Wippe ueber den Sandkasten in das Maul der Raupe
--   2 Pfoten  SCHWARZES LOCH  dunkle Roehrenrutsche mit zwei engen Kurven
--   3 Pfoten  KAMIKATZE       steile, schmale Rutsche ohne Rand: daneben macht es Platsch
--
-- Neben der Bahn liegen Rasen, Sand und flaches Wasser. Dort darf man fahren, es bremst (core/verge.lua).
-- Weitere Teile: track15_rand.lua (Zaeune und Grenzen), track15_natur.lua (Gelaende, Becken, Baeume),
-- track15_bauten.lua (Rutschen, Turm, Kiosk ...), track15_leben.lua (Hindernisse, Lichter, Figuren, Ereignisse).
-- Bahnen und Bauteile: track14_wege.lua, track13_kit.lua. Registrierung und Sprueche: data/track15_freibad_data.lua.
return function(G)
  local R3H = G.R3H
  local floor, sqrt, sin, cos, abs, min, max, pi = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max, math.pi

  local S15 = {}
  G.S15 = S15

  local NUM_SEGS = 512
  local OX, OZ = 420, 336                  -- Freibad-Koordinaten -> Welt (die Kamera braucht positive Werte)
  local WORLD_PER_Z = .0073
  local SCALE = .32
  local JUMP = 1
  S15.OX, S15.OZ = OX, OZ

  --- Punkt des Streckenplans (1500 x 1130) -> Freibad-Koordinaten x, z
  -- Der Plan wird an vier Stellen auseinandergezogen. Daraus entstehen die Geraden: an der Rutschenkuppe (x 345 bis 455),
  -- zwischen Kanal und Kiosk, am Spielplatz und hinter dem Sprungbecken (x 1100 bis 1140), rund um die Kehre vor dem Ziel
  -- (y 928 bis 1000) und am Volleyballfeld (y 330 bis 470, nur rechts). Gebautes und Figuren wandern von selbst mit.
  local function ramp(v, a, b) return max(0, min(1, (v - a) / (b - a))) end
  local function P(px, py)
    local x = px + 90 * ramp(px, 345, 455) + 100 * ramp(px, 1100, 1140)
    local y = py + 60 * ramp(py, 928, 1000) - 110 * ramp(px, 1030, 1190) * (1 - ramp(py, 330, 470))
    return (x - 845) * SCALE, (590 - y) * SCALE
  end
  S15.P = P

  local Z = { EINGANG = 1, FUSS = 2, BABY = 3, BERG = 4, RUTSCHE = 5, KANAL = 6, KIOSK = 7, WIESE = 8, VOLLEY = 9, SPIEL = 10, WELLE = 11, TURM = 12, SPRUNG = 13, RAUPE = 14, LOCH = 15, KAMI = 16, LEER = 17 }
  S15.Z = Z

  -- Rundkurs: { px, py, y, halbe Breite, Zone }
  local ROAD = {
    { 640, 1035, 0, 7.6, Z.EINGANG }, { 500, 1035, 0, 7.6, Z.EINGANG }, { 360, 1030, 0, 7.4, Z.EINGANG }, { 236, 988, -.3, 7.2, Z.FUSS }, { 170, 890, -.55, 7.2, Z.BABY },
    { 158, 800, -1, 7.2, Z.BABY }, { 160, 730, -.9, 7.2, Z.BABY }, { 168, 660, 0, 7, Z.BERG }, { 170, 560, 2, 7, Z.BERG }, { 176, 460, 6.5, 7, Z.BERG }, { 200, 370, 12, 7, Z.BERG }, { 246, 285, 18, 7, Z.BERG }, { 310, 212, 22.5, 7, Z.BERG },
    { 385, 192, 23.5, 7, Z.RUTSCHE }, { 440, 262, 19.5, 6.6, Z.RUTSCHE }, { 530, 322, 12, 6.6, Z.RUTSCHE }, { 632, 292, 5, 6.6, Z.RUTSCHE }, { 706, 204, -.7, 6.8, Z.KANAL },
    { 800, 158, -.95, 7, Z.KANAL }, { 905, 155, -.95, 7, Z.KANAL }, { 1010, 140, -.5, 7.2, Z.KANAL }, { 1120, 176, 0, 7.4, Z.KIOSK }, { 1190, 204, 0, 7.4, Z.KIOSK }, { 1286, 246, 0, 7.4, Z.WIESE }, { 1348, 330, 0, 7.4, Z.WIESE }, { 1368, 400, 0, 7.4, Z.WIESE },
    { 1368, 500, 0, 7.4, Z.VOLLEY }, { 1355, 600, 0, 7.2, Z.VOLLEY }, { 1298, 690, 0, 7.2, Z.SPIEL }, { 1190, 715, 0, 7.2, Z.SPIEL }, { 1082, 665, 0, 7.2, Z.SPIEL }, { 1000, 560, 0, 7.2, Z.WELLE },
    { 920, 445, -.6, 7.2, Z.WELLE }, { 820, 376, -.95, 7.2, Z.WELLE }, { 700, 362, -.95, 7.2, Z.WELLE }, { 585, 400, -.7, 7.2, Z.WELLE }, { 505, 490, 0, 7, Z.WELLE },
    { 474, 600, .6, 6.6, Z.TURM }, { 486, 692, 3.2, 6, Z.TURM }, { 526, 745, 6, 5.8, Z.TURM }, { 585, 760, 9, 5.8, Z.TURM }, { 641, 783, 12, 5.8, Z.TURM }, { 665, 838, 15, 5.8, Z.TURM }, { 642, 894, 18, 5.8, Z.TURM }, { 585, 918, 21, 5.8, Z.TURM },
    { 528, 894, 24, 5.8, Z.TURM }, { 505, 838, 27, 5.8, Z.TURM }, { 528, 783, 30, 5.8, Z.TURM }, { 585, 759, 33, 5.8, Z.TURM }, { 640, 770, 34.5, 6, Z.TURM }, { 700, 790, 35, 6.4, Z.TURM }, { 830, 820, 20, 7.6, Z.TURM },
    { 960, 839, -1, 8.4, Z.SPRUNG }, { 1060, 850, -1, 8, Z.SPRUNG }, { 1130, 860, -.9, 7.6, Z.SPRUNG }, { 1196, 866, .1, 7.4, Z.SPRUNG }, { 1281, 901, .2, 7.4, Z.SPRUNG }, { 1316, 957, 0, 7.4, Z.EINGANG }, { 1281, 1000, 0, 7.4, Z.EINGANG }, { 1196, 1035, 0, 7.6, Z.EINGANG }, { 1000, 1036, 0, 7.6, Z.EINGANG }, { 820, 1035, 0, 7.6, Z.EINGANG },
  }
  local LIP, LAND = { 712, 793 }, { 952, 838 }
  S15.LIPPX, S15.LANDPX = LIP, LAND
  local RAUPE_PTS = { { 1318, 582, 0 }, { 1262, 598, 0 }, { 1205, 604, 0 }, { 1150, 618, 0 } }
  local LOCH_PTS = { { 374, 168, 23.4 }, { 406, 164, 22.4 }, { 440, 169, 20 }, { 485, 186, 16 }, { 535, 205, 11.5 }, { 590, 186, 7 }, { 640, 166, 3.4 }, { 690, 168, .6 } }
  local KAMI_PTS = { { 275, 193, 22.3 }, { 290, 160, 23.3 }, { 318, 128, 23.6 }, { 360, 106, 22.6 }, { 420, 94, 18.8 }, { 550, 87, 9 }, { 680, 91, 3.2 }, { 760, 99, .9 }, { 830, 126, -.2 } }
  local LEER_PTS = { { 940, 515, -1.8 }, { 870, 495, -4.1 }, { 760, 486, -4.9 }, { 650, 492, -4.1 }, { 555, 505, -1.6 } }

  local T = { TILE = 1, PAVE = 2, GRAVEL = 3, GRASS = 4, SAND = 5, WOOD = 6, AWNING = 7, WATER = 8, HEDGE = 9, SISAL = 10, PLASTER = 11, CLOUD = 12, ROOF = 13, PUDDLE = 14, MAT = 15, TURBO = 16 }
  local K = game.load_module("tracks/track13_kit.lua")(G, OX, OZ)
  K.T = T
  S15.K = K
  local W = game.load_module("tracks/track14_wege.lua", true)(G, K, OX, OZ, NUM_SEGS)
  S15.wege = W
  local RED, WHITE, BLUE, YEL = { 232, 70, 66 }, { 252, 250, 246 }, { 54, 142, 220 }, { 255, 204, 64 }
  W.KERB = {
    [Z.EINGANG] = { BLUE, WHITE }, [Z.FUSS] = { { 60, 170, 200 }, WHITE }, [Z.BABY] = { YEL, WHITE }, [Z.BERG] = { { 92, 176, 84 }, WHITE }, [Z.KANAL] = { { 30, 120, 190 }, { 150, 226, 244 } },
    [Z.KIOSK] = { RED, WHITE }, [Z.WIESE] = { { 255, 150, 90 }, WHITE }, [Z.VOLLEY] = { BLUE, YEL }, [Z.SPIEL] = { { 110, 196, 92 }, YEL }, [Z.WELLE] = { { 40, 130, 200 }, WHITE },
    [Z.TURM] = { BLUE, WHITE }, [Z.SPRUNG] = { RED, WHITE }, [Z.LEER] = { { 40, 130, 200 }, WHITE }, [Z.RAUPE] = { { 110, 196, 92 }, YEL },
  }
  local function full() return G.detail3d >= 2 end
  S15.full = full
  S15.taken, S15.BANDS = {}, {}
  local NATUR, RAND, BAUTEN
  local LEBEN = game.load_module("tracks/track15_leben.lua", true)(G, S15, K)
  S15.leben = LEBEN

  --- Rinne (Fussbecken, Kanal) an diesem Punkt? Liefert Rinne und Segment. pad = so viel breiter gerechnet
  function S15.bandAt(x, z, pad)
    for _, b in ipairs(S15.BANDS) do
      if x > b.x0 - 4 and x < b.x1 + 4 and z > b.z0 - 4 and z < b.z1 + 4 then
        local bi = W.near(G.segs, b.from, b.to, x, z)
        local s = G.segs[bi]
        local dx, dz = x + OX - s.wx, z + OZ - s.wz
        if abs(dx * s.rx + dz * s.rz) < b.w + (pad or 0) and abs(dx * s.tx + dz * s.tz) < s.ds * 1.2 then return b, s end
      end
    end
  end
  --- Umriss der Rinnen als konvexe Vierecke (zum Ausschneiden aus dem Rasen)
  function S15.bandQuads()
    local out = {}
    for _, b in ipairs(S15.BANDS) do
      for i = b.from, b.to - 1, 2 do
        local s, q = G.segs[i], G.segs[min(b.to, i + 2)]
        local function p(e, o) return { e.wx - OX + e.rx * o, e.wz - OZ + e.rz * o } end
        out[#out + 1] = { p(s, -b.w), p(s, b.w), p(q, b.w), p(q, -b.w) }
      end
    end
    return out
  end

  local function plans()
    local function part(name) return game.load_module("tracks/track15_" .. name .. ".lua", true)(G, S15, K, W) end
    collectgarbage("collect")
    NATUR = part("natur")
    S15.natur = NATUR
    RAND = part("rand")
    S15.rand = RAND
  end
  local function dropPlans()
    NATUR.release()
    S15.bauten = { cnt = BAUTEN.cnt }
    S15.chairs, S15.jury, S15.plug = nil, nil, nil
    BAUTEN, RAND, S15.rand = nil, nil, nil
    if not full() then collectgarbage("collect") end
  end

  ---------------------------------------------------------------------------
  -- Bilder und Texturen
  ---------------------------------------------------------------------------
  local PICS = { s15Pano = "pano_track6" }
  local LITE = { s12SunA = "prop_s12_sun_a", s12SunB = "prop_s12_sun_b", s12SunC = "prop_s12_sun_c", s12Ice = "prop_s12_icestand", s12Fries = "prop_s12_fries", s12VolleyA = "prop_s12_volley_a", s12VolleyB = "prop_s12_volley_b",
    s12Flamingo = "prop_s12_flamingo", s12Castle = "prop_s12_castle", k9Cattree = "prop_k9_cattree" }
  function S15.loadAssets()
    local spr = R3H.spr
    if spr.s15Ready then return end
    spr.s15Ready, S15.own = true, {}
    spr.glider = spr.glider or gfx.load_sprite("sprites/prop_glider.png")
    local function load(list) for k, f in pairs(list) do if not spr[k] then spr[k] = gfx.load_sprite("sprites/" .. f .. ".png") S15.own[#S15.own + 1] = k end end end
    load(PICS)
    load(LITE)
    if not full() then load({ s15Tree = "prop_tree_round", s15Pine = "prop_tree_pine" }) end
  end
  function S15.unloadAssets()
    for _, k in ipairs({ "raupe", "loch", "kami", "leer", "mapXf", "hops" }) do S15[k] = nil end
    LEBEN.release()
    local spr = R3H.spr
    if not spr.s15Ready then return end
    spr.s15Ready = false
    for _, k in ipairs(S15.own) do
      if spr[k] and gfx.free_sprite then gfx.free_sprite(spr[k]) end
      spr[k] = nil
    end
  end

  local function initTextures()
    if not (r3d and r3d.gen_tex) then return end
    local rgb = gfx.rgb
    local function tex(slot, name, preset, a, b, kind, relief)
      if not (r3d.load_tex and r3d.load_tex(slot, "sprites/" .. name .. ".png")) then r3d.gen_tex(slot, preset, a, b) end
      if kind and r3d.set_tex_surface then r3d.set_tex_surface(slot, kind, relief, 0, 0) end
    end
    tex(T.TILE, "tex_k11_tileblue", "concrete", rgb(150, 210, 236), rgb(190, 230, 246))
    tex(T.PAVE, "tex_sm_floor", "concrete", rgb(232, 226, 210), rgb(214, 206, 188), "stone", .4)
    G.PARTS.ground(T.PAVE, "stone")
    tex(T.GRAVEL, "tex_k9_gravel", "sand", rgb(226, 212, 184), rgb(204, 188, 158), "stone", .7)
    tex(T.GRASS, "tex_k9_lawn", "lawn", rgb(96, 176, 74), rgb(118, 196, 88), "grass", .9)
    tex(T.SAND, "tex_s12_sand", "sand", rgb(246, 220, 154), rgb(232, 200, 130))
    tex(T.WOOD, "tex_s12_boards", "wood", rgb(196, 150, 98), rgb(164, 120, 74), "stone", .6)
    tex(T.AWNING, "tex_sm_awning", "concrete", rgb(40, 130, 210), rgb(250, 250, 250))
    r3d.gen_tex(T.WATER, "water", rgb(40, 158, 196), rgb(120, 214, 232))
    if G.LIQUID then G.LIQUID.set(T.WATER, "lagoon") end
    tex(T.HEDGE, "tex_k9_hedge", "lawn", rgb(40, 110, 50), rgb(76, 150, 66), "grass", 1.1)
    tex(T.SISAL, "tex_z5_sisal", "wood", rgb(214, 184, 130), rgb(190, 158, 104), "stone", .8)
    tex(T.PLASTER, "tex_j8_plaster", "concrete", rgb(244, 242, 236), rgb(226, 224, 218))
    tex(T.CLOUD, "tex_j8_snow", "concrete", rgb(250, 252, 255), rgb(230, 238, 250))
    tex(T.ROOF, "tex_j8_shed", "wood", rgb(210, 210, 214), rgb(180, 180, 186))
    tex(T.MAT, "tex_k10_plush", "sand", rgb(150, 150, 156), rgb(170, 170, 176))
    if not full() then r3d.gen_tex(T.PUDDLE, "water", rgb(130, 190, 220), rgb(110, 170, 204)) end
    r3d.gen_tex(T.TURBO, "turbo_chevron", rgb(0, 176, 220), rgb(255, 244, 170))
    if r3d.set_tex_scroll then r3d.set_tex_scroll(T.TURBO, 0.0, 2.50) end
  end

  ---------------------------------------------------------------------------
  -- Bahn
  ---------------------------------------------------------------------------
  local function buildSegments()
    local L = {}
    for i, p in ipairs(ROAD) do local x, z = P(p[1], p[2]) L[i] = { x, z, p[3], p[4], p[5] } end
    local n = #L
    L[n + 1] = L[1]
    local line, total = W.dense(L, L[n], L[2], 24)
    local segs, j = {}, 1
    G.segs, G.boxRespawn, G.vacuums, G.dynObs = segs, {}, {}, {}
    for k = 0, NUM_SEGS - 1 do
      local x, z, y, hw, zone
      x, z, y, hw, zone, j = W.pointAt(line, total * k / NUM_SEGS, j)
      segs[k + 1] = {
        wx = x + OX, wy = y, wz = z + OZ, hw = hw, tx = 0, ty = 0, tz = 1, rx = 1, rz = 0, yaw = 0, ds = 3.0, dYaw = 0, curve = 0, y = 0, propL = 0, propR = 0,
        boost = false, boostLane = 0, puddle = false, puddleLane = 0, jumpRamp = false, rampLane = 0, glide = false, gap = false, jumpId = nil, launchBoost = false,
        hasBoxes = false, zone = zone, tunnel = 0, part = 1, solidGround = true, wallL = 1.05, wallR = 1.05,
      }
    end
    local function nextOf(i) return segs[i % NUM_SEGS + 1] end
    S15.nextOf = nextOf
    W.tangents(segs, 1, NUM_SEGS, nextOf)
    for i = 1, NUM_SEGS do
      local d = (nextOf(i).yaw - segs[i].yaw + pi) % (2 * pi) - pi
      segs[i].dYaw, segs[i].curve = d, G.clamp(d * 24.0, -4.4, 4.4)
    end
    return segs, total
  end

  --- Segment der Hauptstrecke an einem Punkt des Plans; a, b = nur in diesem Bereich suchen (am Turm liegt die Bahn uebereinander)
  local function at(px, py, a, b) local x, z = P(px, py) return W.near(G.segs, a or 1, b or NUM_SEGS, x, z) end
  S15.at = at

  local function addFeatures(segs)
    local top = at(585, 918)                                                 -- hinterste Stelle der Turmschleife
    local foot, lip = at(474, 600), at(LIP[1], LIP[2], top)
    local land = at(LAND[1], LAND[2], lip)
    S15.foot, S15.lip, S15.land = foot, lip, land
    W.kicker(segs, lip, 4, 1.6)
    W.flight(segs, lip, land, .22, 46, .30, JUMP, -3)
    W.slopes(segs, lip - 5, land + 1)
    for i = lip, land - 1 do segs[i].noSail, segs[i].airLim = true, 1 end
    segs[lip].launchTxt = "AAAB... SPRUNG!"
    R3H.jumps = { [JUMP] = { respawnSeg = lip - 9, minSpd = 0, landHalfX = 9 } }

    -- Turm und Rutschen stehen auf Stelzen: eigener Rand, darunter bleibt Luft
    local r0, r1 = at(400, 204), at(672, 250)
    S15.rutsche = { r0, r1 }
    for i = 1, NUM_SEGS do
      local s = segs[i]
      if i > foot + 14 and i < land then s.air = true end
      if i >= r0 and i <= r1 then s.air, s.slide = i > r0 + 12 and i < r1 - 2, true end
      if s.ty < -.12 then s.coaster = true end
    end

    -- Wippe auf dem Spielplatz und Huegelkuppe: die Bahn selbst hebt sich
    S15.hops = {}
    for _, h in ipairs({ { 1140, 700, "HOPP! DIE WIPPE!" } }) do
      local i = at(h[1], h[2])
      segs[i].rampLift, segs[i].jumpRamp, segs[i].rampLane, segs[i].rampHalf, segs[i].rampTxt = 4, true, 0, 1.3, h[3]
      S15.hops[#S15.hops + 1] = i
    end

    G.boxSegs = {}
    for _, p in ipairs({ { 352, 1029 }, { 174, 480 }, { 1040, 150 }, { 1362, 358 }, { 1040, 615 }, { 760, 365 }, { 476, 640 }, { 1110, 1036 } }) do
      local i = at(p[1], p[2], nil, foot + 30)
      if p[1] > 1100 and p[2] > 900 then i = at(p[1], p[2], land) end
      G.boxSegs[#G.boxSegs + 1] = i
      segs[i].hasBoxes = true
    end
    for _, p in ipairs({ { 171, 620, -.3 }, { 664, 256, 0 }, { 1090, 669, -.3 }, { 640, 372, .3 } }) do
      local s = segs[at(p[1], p[2], nil, foot)]
      s.boost, s.boostLane = true, p[3]
    end
    for _, i in ipairs({ at(1020, 846, land), at(940, 1036, land), lip - 5 }) do segs[i].boost, segs[i].boostLane = true, 0 end
    for _, p in ipairs({ { 1020, 1036, .35 } }) do
      local s = segs[at(p[1], p[2], p[1] > 1000 and land or nil, p[1] < 1000 and foot or nil)]
      s.puddle, s.puddleLane = true, p[3]
    end

    -- Rinnen: Fussbecken quer ueber die Bahn, Stroemungskanal (die Stroemung schiebt in der Mitte)
    local function band(name, a, b, w, deep)
      local d = { name = name, from = a, to = b, w = w, x0 = 1e9, x1 = -1e9, z0 = 1e9, z1 = -1e9 }
      for i = a, b do
        local s = segs[i]
        local k = min(i - a, b - i)
        s.wy = (k == 0 and 0 or k == 1 and .45 or k == 2 and .85 or 1) * deep
        d.x0, d.x1, d.z0, d.z1 = min(d.x0, s.wx - OX - w), max(d.x1, s.wx - OX + w), min(d.z0, s.wz - OZ - w), max(d.z1, s.wz - OZ + w)
      end
      W.slopes(segs, a - 1, b + 1)
      S15.BANDS[#S15.BANDS + 1] = d
    end
    for i = at(330, 1020), at(180, 912) do segs[i].wy = 0 end
    band("fuss", at(268, 1003), at(208, 958), 11, -.85)
    local k0, k1 = at(700, 212), at(1000, 142)
    band("kanal", k0, k1, 12, -.95)
    for i = k0, k1 do segs[i].conveyorSpd, segs[i].conveyorLane = 170, 0 end
  end

  local function pts(list) local o = {} for i, p in ipairs(list) do local x, z = P(p[1], p[2]) o[i] = { x + OX, z + OZ, p[3] } end return o end

  local function addRoutes(segs)
    local base = segs[10].ds
    local function finish(rt) for i = rt.from, rt.to do local s = rt.segs[i] s.zMul, s.solidGround, s.shadowY = base / s.ds, true, nil end end
    local a0, a1 = at(272, 250), at(880, 155)
    S15.kami = G.ROUTES.add({ name = "Kamikatze", paws = 3, from = a0, to = a1, side = -1, sideB = -1, hw = 3.9, lead = .6, zone = Z.KAMI, archUp = 1.2, aheadTxt = "Mitte halten!",
      edge = { a0 + 16, a1 - 16 }, endBoost = 1.5, winTxt = "KAMIKATZE UEBERLEBT!", missTxt = "PLATSCH! DANEBEN GERUTSCHT!", pts = pts(KAMI_PTS) })
    finish(S15.kami)
    local b0, b1 = at(345, 201), at(760, 176)
    S15.loch = G.ROUTES.add({ name = "Schwarzes Loch", paws = 2, from = b0, to = b1, side = -1, sideB = -1, hw = 4.2, walls = true, lead = .35, zone = Z.LOCH, archUp = .8, aheadTxt = "Dunkel!",
      endBoost = .9, winTxt = "WIEDER LICHT! ABGEKUERZT!", pts = pts(LOCH_PTS) })
    finish(S15.loch)
    local c0, c1 = at(1364, 545), at(1078, 662)
    S15.raupe = G.ROUTES.add({ name = "Raupentunnel", paws = 1, from = c0, to = c1, side = 1, sideB = 1, hw = 4.8, walls = true, zone = Z.RAUPE, archUp = 0, kickHalf = 1.3,
      leap = { kick = c0 + floor((c1 - c0) * .30), from = c0 + floor((c1 - c0) * .30) + 2, to = c0 + floor((c1 - c0) * .30) + 3 }, solidKick = true, aheadTxt = "Mit Schwung!", kickTxt = "HOPP! AB INS MAUL!", back = nil,
      endBoost = .6, winTxt = "SCHLUPF! DURCH DIE RAUPE!", missTxt = "SAND IM FELL! ERST HUEPFEN!", pts = pts(RAUPE_PTS) })
    finish(S15.raupe)
    local d0, d1 = at(992, 548), at(492, 520)
    S15.leer = G.ROUTES.add({ name = "Leeres Becken", paws = 1, detour = true, open = false, from = d0, to = d1, side = -1, sideB = -1, hw = 8, walls = true, lead = 0, zone = Z.LEER, pts = pts(LEER_PTS) })
    finish(S15.leer)
    for _, u in ipairs({ .36, .62 }) do S15.leer.segs[d0 + floor((d1 - d0) * u)].boost = true end
    S15.leer.segs[d0 + floor((d1 - d0) * .62)].boostLane = .4
    for _, u in ipairs({ .30, .50, .70 }) do S15.kami.segs[a0 + floor((a1 - a0) * u)].boost = true end
  end

  ---------------------------------------------------------------------------
  -- Bau
  ---------------------------------------------------------------------------
  local EARTH = { 104, 152, 78 }
  local function buildRoads(segs)
    local nextOf = S15.nextOf
    for i = 1, 3 do                                          -- Startlinie
      local s, q = segs[i], segs[i + 1]
      for k = 0, 7 do
        local u, v = -1 + k / 4, -1 + (k + 1) / 4
        local function p(e, o) return { e.wx - OX + e.rx * o * e.hw, e.wy + .30, e.wz - OZ + e.rz * o * e.hw } end
        K.quad(p(q, u), p(q, v), p(s, v), p(s, u), (k + i) % 2 == 0 and { 250, 250, 248 } or { 44, 40, 54 }, nil, 1, 1, { 0, 1, 0 })
      end
    end
    local PINK, PINK2 = { 255, 134, 184 }, { 255, 158, 200 }
    local RUBBER = { { 226, 112, 92 }, { 236, 126, 100 } }
    local BLUE2, BLUE3 = { 120, 200, 232 }, { 138, 212, 240 }
    local function surf(s, i)
      local z, k = s.zone, i // 2 % 2
      if s.slide then return nil, k == 0 and PINK or PINK2 end
      if z == Z.BABY or z == Z.KANAL or z == Z.FUSS or z == Z.SPRUNG or z == Z.WELLE then
        if s.wy < -.25 then return T.TILE, K.WHITE, 5 end
        return T.PAVE, K.WHITE, 2
      end
      if z == Z.BERG or z == Z.WIESE then return T.GRAVEL, { 255, 250, 238 }, 2 end
      if z == Z.VOLLEY then return T.SAND, { 255, 246, 226 }, 2 end
      if z == Z.SPIEL then return nil, RUBBER[k + 1] end
      if z == Z.TURM then return T.WOOD, K.WHITE, 2 end
      if z == Z.LEER then return T.TILE, { 236, 246, 250 }, 5 end
      return T.PAVE, K.WHITE, 2
    end
    local function wet(s) return s.wy < -.2 end
    W.paintRoad(segs, 1, NUM_SEGS + 1, nextOf, { floorFrom = 4, surf = surf, skirt = EARTH, noSkirt = function(i) local s = segs[i] return s.air or s.slide or wet(s) or segs[i % NUM_SEGS + 1].gap end, maxD = 320 })
    for _, rt in ipairs({ S15.raupe, S15.leer, S15.kami, S15.loch }) do
      local rs = rt.segs
      W.paintRoad(rs, rt.from + (rt.detour and 1 or 0), rt.to - (rt.detour and 1 or 0), function(i) return rs[i + 1] end, { lift = rt.detour and .25 or .27, maxD = 320,
        use = rt.detour and function(_, s) return s.free > -9.5 end or rt.leap and function(i) return not (i >= rt.leap.from - 1 and i <= rt.leap.to) end or nil,
        surf = function(s, i)
          if rt == S15.kami then return nil, i // 2 % 2 == 0 and { 150, 92, 214 } or { 172, 116, 232 } end
          if rt == S15.loch then return nil, i // 2 % 2 == 0 and { 54, 48, 88 } or { 70, 62, 112 } end
          if rt == S15.raupe and s.kicker then return nil, i % 2 == 0 and { 226, 52, 52 } or { 250, 250, 250 } end
          if rt == S15.raupe then return nil, i // 2 % 2 == 0 and { 120, 200, 98 } or { 142, 214, 112 } end
          return T.TILE, { 236, 246, 250 }, 5
        end })
      if not rt.detour then G.ROUTES.paint(rt, { signOnly = true, turbo = T.TURBO }) end
    end
  end

  --- Zaeune und Grenzen: track15_rand.lua misst, W.borders oeffnet die Einfahrten, daraus entstehen Kollision und Bild
  local function enclose(segs)
    RAND.measure(segs)
    local rts = { S15.raupe, S15.loch, S15.kami }
    for _, rt in ipairs(rts) do
      for i = rt.from, rt.to do local s = rt.segs[i] s.eL, s.eR = W.rim(s, -1) + 1.2, W.rim(s, 1) + 1.2 s.air = s.wy > 1 end
    end
    local lists = { { segs, 1, NUM_SEGS } }
    for _, rt in ipairs(rts) do lists[#lists + 1] = { rt.segs, rt.from, rt.to, rt = rt } end
    W.borders(lists)
    RAND.limits(segs)
    for i = 2, #lists do W.limits(lists[i]) W.openMouths(segs, lists[i].rt) end
    for i = S15.kami.edge[1], S15.kami.edge[2] do local s = S15.kami.segs[i] s.wallL, s.wallR, s.closed = nil, nil, nil s.eL, s.eR = nil, nil end
    local rt = S15.leer
    for i = rt.from + 1, rt.to do W.walls(rt.segs[i], rt.hw + 1.1, rt.hw + 1.1) end
    W.detourLines(rt, segs)
    for i = rt.from - 1, rt.to + 1 do local s = segs[i] if s.noRailL then s.eL = nil end end
  end

  function G.buildFreibad3D()
    S15.taken, S15.BANDS = {}, {}
    G.use3d = true
    G.roadTop = 0.30
    G.NUM_SEGS = NUM_SEGS
    if r3d.set_res then r3d.set_res(G.res3dMode) end
    r3d.clear()
    G.M3.applySun(G.TRACKS[G.trackIdx])
    S15.loadAssets()
    initTextures()
    K.reset()
    R3H.props = {}
    plans()
    local segs, total = buildSegments()
    S15.total = total
    G.SEG_LEN = floor(total / NUM_SEGS / WORLD_PER_Z + .5)
    G.TRACK_LEN = NUM_SEGS * G.SEG_LEN
    addFeatures(segs)
    addRoutes(segs)
    for _, rt in ipairs({ S15.raupe, S15.loch, S15.kami }) do W.measureFree(rt, segs) W.settle(rt, segs, floor((rt.from + rt.to) / 2), rt.to) end
    do                                                                       -- die Rampe vor der Raupe ist Fahrbahn: das Kart rollt wirklich hinauf
      local rs, lip = S15.raupe.segs, S15.raupe.leap.kick + 1
      W.kicker(rs, lip, 5, 1.9)
      for k, h in ipairs({ 1.3, .45 }) do local s = rs[lip + k] s.kickBase = s.wy s.wy = s.wy + h end      -- dahinter faellt die Flugbahn ab
      W.slopes(rs, lip - 6, lip)
    end
    W.measureFree(S15.leer, segs) W.settle(S15.leer, segs, floor((S15.leer.from + S15.leer.to) / 2), S15.leer.to)
    for _, rt in ipairs({ S15.raupe, S15.loch, S15.kami }) do
      W.taper(rt, segs)
      for side, key in pairs({ [-1] = "outL", [1] = "outR" }) do  -- der Rand laeuft sanft zu, sonst steckt man am Ende kurz im Zaun
        local rs = rt.segs
        for i = rt.to - 1, rt.from, -1 do local w = W.rim(rs[i + 1], side) + .7 if W.rim(rs[i], side) > w then rs[i][key] = w end end
        for i = rt.from + 1, rt.to do local w = W.rim(rs[i - 1], side) + .7 if W.rim(rs[i], side) > w then rs[i][key] = w end end
      end
    end
    for _, h in ipairs(S15.hops) do W.hump(segs, h) end
    if r3d.set_track_spline then r3d.set_track_spline(segs, G.SEG_LEN) end
    enclose(segs)
    NATUR.plan(segs)
    for _, rt in ipairs(G.ROUTES.list) do G.ROUTES.compact(rt.segs, rt.from, rt.to) end
    G.ROUTES.compact(segs, 1, NUM_SEGS)
    local n0 = K.count
    local function part(name) S15.parts[#S15.parts + 1] = name .. "=" .. K.count - n0 n0 = K.count if not full() then collectgarbage("collect") end end
    S15.parts = {}
    LEBEN.begin()
    -- Roehren beginnen dort, wo die Abkuerzung frei neben der Hauptstrecke liegt
    for _, t in ipairs({ { S15.loch, "tubeA", "tubeB", "tube", 2.6 }, { S15.raupe, "wormA", "wormB", "worm", 3.6 } }) do
      local rt, a, b = t[1], nil, nil
      for i = rt.leap and rt.leap.to + 3 or rt.from, rt.to do if rt.segs[i].free > t[5] then a = a or i b = i elseif a then break end end
      rt[t[2]], rt[t[3]] = a, b
      for i = a, b - 1 do rt.segs[i][t[4]] = true end
    end
    NATUR.build(segs) part("natur")
    buildRoads(segs) part("bahn")
    RAND.draw(segs, 1, NUM_SEGS, true, function(s) return s.slide end)
    for _, rt in ipairs({ S15.raupe, S15.loch }) do RAND.draw(rt.segs, rt.from, rt.to, false, function(s) return rt == S15.loch and s.tube or s.worm end) end
    RAND.draw(S15.kami.segs, S15.kami.from, S15.kami.to) part("zaun")
    BAUTEN = game.load_module("tracks/track15_bauten.lua", true)(G, S15, K, W)
    S15.bauten = BAUTEN
    BAUTEN.build(segs) part("bauten")
    LEBEN.build(segs) part("leben")
    for _, rt in ipairs(G.ROUTES.list) do local a, b = 0, 0 for i = rt.from, rt.to do a, b = a + rt.segs[i].ds, b + segs[i].ds end S15.parts[#S15.parts + 1] = string.format("%s %.0f statt %.0f", rt.name, a, b) end
    NATUR.forest() part("baeume")
    G.VERGE.ground, G.VERGE.water = NATUR.bake(), nil

    -- Uebersichtskarte
    local mnx, mxx, mnz, mxz = 1e9, -1e9, 1e9, -1e9
    for i = 1, NUM_SEGS do
      local s = segs[i]
      mnx, mxx, mnz, mxz = min(mnx, s.wx), max(mxx, s.wx), min(mnz, s.wz), max(mxz, s.wz)
    end
    local sc = min(64 / (mxx - mnx), 58 / (mxz - mnz))
    local ox, oy = 554 + (68 - (mxx - mnx) * sc) * 0.5, 75 - (62 - (mxz - mnz) * sc) * 0.5
    S15.mapXf = function(wx, wz) return ox + (wx - mnx) * sc, oy - (wz - mnz) * sc end
    G.mapPts = {}
    for i = 1, NUM_SEGS do
      local x, y = S15.mapXf(segs[i].wx, segs[i].wz)
      G.mapPts[i] = { x = x, y = y }
    end
    if r3d.set_fog then r3d.set_fog(190.0, 0.0008, 206) end
    LEBEN.reset()
    LEBEN.folk()
    S15.faces = K.count
    dropPlans()
    if r3d.finalize then r3d.finalize() end
    S15.resetRuntime()
  end

  ---------------------------------------------------------------------------
  -- Laufzeit
  ---------------------------------------------------------------------------
  function S15.setSky()
    if r3d.set_sky_pano then r3d.set_sky_pano(R3H.spr.s15Pano, gfx.rgb(84, 176, 240), gfx.rgb(96, 168, 84), 0.02) end
  end

  function S15.resetRuntime()
    S15.waves, S15.dry = nil, nil
    S15.setSky()
    G.EVENTS.plan({
      mid = { say = "GONG! WELLENGANG IM WELLENBAD!", run = LEBEN.waves, stop = LEBEN.calm },
      final = { say = "BADESCHLUSS! DER STOEPSEL IST RAUS!", sayShort = "BADESCHLUSS! DER STOEPSEL IST RAUS!", run = LEBEN.pull },
    })
  end

  function S15.update(dt, now, pl)
    LEBEN.step(dt, now, pl)
    if G.PROG and pl and pl.route == S15.kami and pl.z // G.SEG_LEN + 1 > S15.kami.to - 8 then G.PROG.run.kamikatze = true end
  end

  function S15.pushMeshes(now, near3, cx, cy, cz)
    if r3d.view_group then r3d.view_group(LEBEN.drained() and 0 or 1) end      -- 1 = mit dem Wasser im Wellenbad
    LEBEN.push(now, near3, cx, cy, cz)
    if r3d.set_dist_scale and (G.view or 1) > 0 then r3d.set_dist_scale((G.view or 1) * (full() and .9 or .75)) end
  end

  function S15.drawMinimapDecor()
    if not S15.mapXf then return end
    local x, z = P(745, 475)
    local cx, cy = S15.mapXf(x + OX, z + OZ)
    gfx.rect(floor(cx) - 5, floor(cy) - 3, 11, 7, LEBEN.drained() and gfx.rgb(200, 220, 230) or gfx.rgb(70, 190, 230))
  end
end
