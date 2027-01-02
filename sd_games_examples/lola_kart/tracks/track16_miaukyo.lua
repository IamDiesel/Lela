-- Lola-Kart 3D · Strecke 16: "Miaukyo"
--
-- Eine Katzengrossstadt am Abend und der Pass darueber, an dem das Driften erfunden wurde. Eine Runde:
--   Grosse Kreuzung -> Neongasse -> Parkhaus "Park & Kratz" (zwei Runden hinauf) -> Stadtautobahn -> Tunnel -> Katzentor-Allee ->
--   Teehaus am Pass -> drei Haarnadeln hinab -> Kirschbluetenwald -> unter der Autobahn hindurch -> Flussbruecke -> Ziel
--
-- Was sich veraendert (core/events.lua), die Hauptrolle hat Catzilla, eine sehr grosse orange Katze mit Pappzacken:
--   Mitte     Er schubst ein Stueck Autobahn herunter. Alle fahren auf der unteren Etage weiter (Umleitung S16.unten), es regnet.
--   Finale    Er schlaeft auf der Kreuzung. Sein Schwanz liegt vor dem Ziel quer ueber der Strasse: Schanze.
-- Abkuerzungen (core/routes.lua):
--   1 Pfote   DURCH DEN LADEN  ueber den Bordstein in den Miau Mart und hinten wieder hinaus
--   2 Pfoten  REGENRINNE       ganz innen durch die zweite Haarnadel, die Raeder in der Rinne
--   3 Pfoten  DAECHERSPRUNG    aus dem Parkhaus ueber zwei Daecher auf die Autobahn
--
-- Weitere Teile: track16_natur.lua (Boden, Berge, Fluss, Baeume), track16_stadt.lua (Haeuser, Neon, Parkhaus, Autobahn, Tempel),
-- track16_leben.lua (Hindernisse, Figuren, Catzilla, Ereignisse). Modelle: render/models3d_miaukyo.lua, render/folk_miaukyo.lua.
-- Bahnen und Bauteile: track14_wege.lua, track13_kit.lua. Registrierung und Sprueche: data/track16_miaukyo_data.lua.
return function(G)
  local R3H = G.R3H
  local floor, sqrt, sin, cos, abs, min, max, pi = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max, math.pi

  local S16 = {}
  G.S16 = S16

  local NUM_SEGS = 512
  local OX, OZ = 350, 320                  -- Stadt-Koordinaten -> Welt (die Kamera braucht positive Werte)
  local WORLD_PER_Z = .0073
  local SCALE = .385
  S16.OX, S16.OZ = OX, OZ

  --- Punkt des Streckenplans (1500 x 1130, Norden oben) -> Stadt-Koordinaten x, z
  local function P(px, py) return (px - 800) * SCALE, (530 - py) * SCALE end
  S16.P, S16.SCALE = P, SCALE

  local Z = { KREUZ = 1, GASSE = 2, PARK = 3, AUTO = 4, TUNNEL = 5, TORE = 6, PASS = 7, NADEL = 8, WALD = 9, UNTER = 10, FLUSS = 11, LADEN = 12, RINNE = 13, DACH = 14, UNTEN = 15 }
  S16.Z = Z

  -- Parkhausspirale und Haarnadeln sind Kreisbogen: Mitte, Radius (Planpunkte). Winkel 0 = Sueden, gegen den Uhrzeiger
  local PARK = { x = 372, y = 622, r = 72, storeys = 2, top = 17 }
  S16.PARK = PARK
  local function ring(C, a) return C.x + C.r * sin(a), C.y + C.r * cos(a) end

  -- Rundkurs: { px, py, y, halbe Breite, Zone }
  local ROAD = {
    { 872, 985, 0, 9.4, Z.KREUZ }, { 800, 985, 0, 10.4, Z.KREUZ }, { 730, 985, 0, 9.6, Z.KREUZ }, { 650, 985, 0, 7.8, Z.GASSE }, { 560, 985, 0, 7.6, Z.GASSE }, { 470, 981, 0, 7.6, Z.GASSE },
    { 380, 966, 0, 7.6, Z.GASSE }, { 292, 925, 0, 7.6, Z.GASSE }, { 236, 860, 0, 7.6, Z.GASSE }, { 226, 790, 0, 7.4, Z.GASSE }, { 256, 730, 0, 7, Z.GASSE }, { 312, 700, 0, 6.6, Z.PARK },
  }
  for k = 0, PARK.storeys * 8 do
    local x, y = ring(PARK, k * pi / 4)
    ROAD[#ROAD + 1] = { x, y, .3 + PARK.top * k / (PARK.storeys * 8), 6.2, Z.PARK }
  end
  for _, p in ipairs({
    { 440, 688, 17.6, 6.8, Z.PARK }, { 515, 650, 18, 8, Z.AUTO }, { 600, 607, 18, 8.4, Z.AUTO }, { 700, 583, 18, 8.6, Z.AUTO }, { 830, 576, 18, 8.6, Z.AUTO }, { 1000, 578, 18, 8.6, Z.AUTO }, { 1160, 584, 18, 8.6, Z.AUTO },
    { 1280, 565, 18, 8.4, Z.AUTO }, { 1360, 505, 18.6, 8, Z.AUTO }, { 1394, 420, 19.6, 7.6, Z.TUNNEL }, { 1380, 335, 21.4, 7.4, Z.TUNNEL }, { 1330, 262, 25, 7.2, Z.TORE }, { 1262, 200, 30, 7, Z.TORE }, { 1190, 138, 36, 7, Z.TORE },
    { 1112, 84, 42, 7.2, Z.PASS }, { 1025, 62, 45, 7.4, Z.PASS }, { 935, 58, 45.5, 7.2, Z.PASS }, { 850, 58, 44, 6.8, Z.NADEL },
  }) do ROAD[#ROAD + 1] = p end
  -- Haarnadel von Norden nach Sueden; links = -1 wendet im Westen, 1 im Osten
  local HAIR = { { x = 742, y = 120, r = 62, side = -1, y0 = 41, y1 = 36.5, zone = Z.NADEL }, { x = 956, y = 248, r = 66, side = 1, y0 = 31, y1 = 26, zone = Z.NADEL }, { x = 742, y = 376, r = 62, side = -1, y0 = 20.5, y1 = 16.5, zone = Z.WALD } }
  S16.HAIR = HAIR
  local function hairpin(H)
    for k = 0, 4 do
      local a = pi * k / 4
      ROAD[#ROAD + 1] = { H.x + H.side * H.r * sin(a), H.y - H.r * cos(a), H.y0 + (H.y1 - H.y0) * k / 4, 6.9, H.zone }
    end
  end
  hairpin(HAIR[1]) ROAD[#ROAD + 1] = { 850, 182, 33.5, 6.6, Z.NADEL }
  hairpin(HAIR[2]) ROAD[#ROAD + 1] = { 850, 314, 23, 6.6, Z.NADEL }
  hairpin(HAIR[3])
  for _, p in ipairs({
    { 850, 438, 13, 6.8, Z.WALD }, { 965, 440, 9, 7, Z.WALD }, { 1068, 462, 4.6, 7.2, Z.WALD }, { 1136, 526, .8, 7.4, Z.UNTER }, { 1162, 608, 0, 7.6, Z.UNTER }, { 1168, 695, 0, 7.6, Z.UNTER }, { 1198, 785, 0, 7.4, Z.FLUSS },
    { 1228, 868, 0, 7.4, Z.FLUSS }, { 1200, 945, 0, 7.6, Z.FLUSS }, { 1120, 984, 0, 7.8, Z.KREUZ }, { 1030, 986, 0, 8.4, Z.KREUZ }, { 945, 985, 0, 9, Z.KREUZ },
  }) do ROAD[#ROAD + 1] = p end

  local LADEN_PTS = { { 500, 946, 0 }, { 425, 893, 0 }, { 350, 842, 0 }, { 290, 812, 0 } }
  local RINNE_PTS = { { 940, 214, 31 }, { 968, 217, 30 }, { 987, 234, 29 }, { 990, 256, 28 }, { 976, 276, 27 }, { 940, 283, 25.6 } }
  local DACH_PTS = { { 452, 560, 12.6 }, { 482, 508, 14.6 }, { 545, 478, 16.4 }, { 630, 478, 17.6 }, { 712, 506, 18.4 } }
  local UNTEN_PTS = { { 918, 552, 13.5 }, { 980, 528, 9.6 }, { 1080, 526, 8.8 }, { 1180, 530, 8.8 }, { 1262, 520, 11 }, { 1320, 500, 15 } }

  local T = { ROAD = 1, PAVE = 2, FACA = 3, GRASS = 4, FACB = 5, WHITE = 6, CYAN = 7, WATER = 8, NEON = 9, GOLD = 10, ROOF = 11, SIGN = 12, ROCK = 13, PUDDLE = 14, SHELF = 15, TURBO = 16 }
  local K = game.load_module("tracks/track13_kit.lua")(G, OX, OZ)
  K.T = T
  --- Platz der Neonfarbe, die c am naechsten kommt
  function S16.neon(c)
    if min(c[1], c[2], c[3]) > 200 then return T.WHITE end
    if c[3] >= c[1] or c[2] > c[1] then return T.CYAN end
    return c[2] > 150 and c[3] < 140 and T.GOLD or T.NEON
  end
  local quad = K.quad
  function K.quad(a, b, c, d, col, tex, us, vs, n)             -- Farbe + T.NEON: leuchtet in dieser Farbe
    if tex == T.NEON then return quad(a, b, c, d, K.WHITE, S16.neon(col), 1, 1, n) end
    return quad(a, b, c, d, col, tex, us, vs, n)
  end
  S16.K = K
  local W = game.load_module("tracks/track14_wege.lua", true)(G, K, OX, OZ, NUM_SEGS)
  S16.wege = W
  local WHITE, RED = { 236, 238, 246 }, { 226, 66, 70 }
  W.KERB = {
    [Z.KREUZ] = { { 206, 208, 220 }, { 176, 178, 194 } }, [Z.GASSE] = { { 206, 208, 220 }, { 176, 178, 194 } }, [Z.PARK] = { { 255, 206, 60 }, { 46, 44, 58 } }, [Z.AUTO] = { WHITE, { 190, 196, 212 } },
    [Z.TORE] = { { 240, 122, 54 }, WHITE }, [Z.PASS] = { RED, WHITE }, [Z.NADEL] = { RED, WHITE }, [Z.WALD] = { { 244, 150, 186 }, WHITE }, [Z.UNTER] = { { 206, 208, 220 }, { 176, 178, 194 } },
    [Z.FLUSS] = { { 92, 190, 226 }, WHITE }, [Z.LADEN] = { { 60, 176, 96 }, WHITE }, [Z.DACH] = { { 150, 92, 214 }, WHITE }, [Z.UNTEN] = { { 255, 176, 40 }, { 46, 44, 58 } },
  }
  local function full() return G.detail3d >= 2 end
  S16.full = full
  S16.ZILLA, S16.BETT = { 100, -56 }, { 46, -151 }               -- hier steht Catzilla, hier schlaeft er (Stadt-Koordinaten)
  S16.taken = {}
  local LEBEN = game.load_module("tracks/track16_leben.lua", true)(G, S16, K)
  S16.leben = LEBEN

  ---------------------------------------------------------------------------
  -- Bilder und Texturen
  ---------------------------------------------------------------------------
  local PICS = { s16Pano = "pano_track16" }
  local LITE = { s16Zilla = "prop_s16_zilla", s16Schlaf = "prop_s16_schlaf", s16Van = "prop_s16_van", s16Sakura = "prop_s16_sakura", s16Schirm = "prop_s16_schirm", s16Zeder = "prop_s16_zeder" }
  function S16.loadAssets()
    local spr = R3H.spr
    if spr.s16Ready then return end
    spr.s16Ready, S16.own = true, {}
    spr.glider = spr.glider or gfx.load_sprite("sprites/prop_glider.png")
    local function load(list) for k, f in pairs(list) do if not spr[k] then spr[k] = gfx.load_sprite("sprites/" .. f .. ".png") S16.own[#S16.own + 1] = k end end end
    load(PICS)
    if not full() then load(LITE) end
  end
  function S16.unloadAssets()
    for _, k in ipairs({ "laden", "rinne", "dach", "unten", "mapXf" }) do S16[k] = nil end
    LEBEN.release()
    local spr = R3H.spr
    if not spr.s16Ready then return end
    spr.s16Ready = false
    for _, k in ipairs(S16.own) do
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
    tex(T.ROAD, "tex_t16_road", "asphalt", rgb(74, 76, 92), rgb(88, 90, 106))
    tex(T.PAVE, "tex_t16_pave", "concrete", rgb(128, 130, 146), rgb(146, 148, 164))
    tex(T.FACA, "tex_t16_fac_a", "concrete", rgb(52, 56, 92), rgb(250, 216, 140))
    tex(T.FACB, "tex_t16_fac_b", "concrete", rgb(66, 54, 84), rgb(160, 220, 250))
    tex(T.GRASS, "tex_d14_leaf", "lawn", rgb(66, 118, 66), rgb(84, 138, 76), "grass", .9)
    r3d.gen_tex(T.WATER, "water", rgb(24, 62, 108), rgb(70, 140, 190))
    if G.LIQUID then G.LIQUID.set(T.WATER, "lagoon") end
    -- Neonroehren: je Farbe ein eigener Platz, denn die Farbe einer Flaeche hellt eine Textur nur auf oder ab (Auswahl: S16.neon)
    for slot, c in pairs({ [T.NEON] = { 255, 84, 172 }, [T.CYAN] = { 70, 226, 255 }, [T.GOLD] = { 255, 206, 92 }, [T.WHITE] = { 255, 250, 236 } }) do
      r3d.gen_tex(slot, "concrete", rgb(c[1], c[2], c[3]), rgb(c[1], c[2], c[3]))
      if r3d.set_tex_surface then r3d.set_tex_surface(slot, "plain", 0, 0, 0) end
    end
    tex(T.ROOF, "tex_t16_dach", "wood", rgb(62, 72, 104), rgb(44, 52, 80))
    tex(T.SIGN, "tex_t16_werbung", "concrete", rgb(255, 120, 190), rgb(120, 230, 255))
    tex(T.ROCK, "tex_s12_rock", "sand", rgb(132, 122, 116), rgb(108, 100, 98), "stone", .9)
    tex(T.SHELF, "tex_sm_shelf", "concrete", rgb(230, 190, 120), rgb(120, 190, 220))
    if not full() then r3d.gen_tex(T.PUDDLE, "water", rgb(80, 110, 150), rgb(60, 90, 130)) end
    r3d.gen_tex(T.TURBO, "turbo_chevron", rgb(0, 176, 220), rgb(255, 244, 170))
    if r3d.set_tex_scroll then r3d.set_tex_scroll(T.TURBO, 0.0, 2.50) end
    -- Neon und erleuchtete Fenster behalten bei Nacht ihre Farbe und strahlen (nur mit der Grafikeinheit, sonst wirkungslos)
    if r3d.gl_glow_tex then
      for _, slot in ipairs({ T.NEON, T.CYAN, T.GOLD, T.WHITE }) do r3d.gl_glow_tex(slot, .88) end
      r3d.gl_glow_tex(T.SIGN, .8) r3d.gl_glow_tex(T.FACA, .6) r3d.gl_glow_tex(T.FACB, .6) r3d.gl_glow_tex(T.SHELF, .6)
    end
  end

  ---------------------------------------------------------------------------
  -- Bahn
  ---------------------------------------------------------------------------
  local function buildSegments()
    local L = {}
    for i, p in ipairs(ROAD) do local x, z = P(p[1], p[2]) L[i] = { x, z, p[3], p[4], p[5] } end
    local n = #L
    L[n + 1] = L[1]
    local line, total = W.dense(L, L[n], L[2], 50)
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
    S16.nextOf = nextOf
    W.tangents(segs, 1, NUM_SEGS, nextOf)
    for i = 1, NUM_SEGS do
      local d = (nextOf(i).yaw - segs[i].yaw + pi) % (2 * pi) - pi
      segs[i].dYaw, segs[i].curve = d, G.clamp(d * 24.0, -4.4, 4.4)
    end
    return segs, total
  end

  --- Segment der Hauptstrecke an einem Punkt des Plans; a, b = nur dort suchen (Parkhaus und Autobahn liegen uebereinander)
  local function at(px, py, a, b) local x, z = P(px, py) return W.near(G.segs, a or 1, b or NUM_SEGS, x, z) end
  S16.at = at

  local function addFeatures(segs)
    local top = at(440, 688, at(515, 650) - 14)                -- Ausfahrt des Parkhauses
    local floor0 = at(312, 700, 1, 140)                         -- Einfahrt
    S16.parkIn, S16.parkOut = floor0, top
    local pass = at(1112, 84)
    S16.pass = pass
    S16.under = at(1165, 580, pass)                              -- hier fuehrt die Strasse unter beiden Etagen durch
    S16.tunA, S16.tunB = at(1390, 448, top, pass), at(1362, 302, top, pass)
    for i = 1, NUM_SEGS do
      local s = segs[i]
      if s.zone == Z.PARK and i > floor0 + 2 then s.camMaxY, s.air, s.deck16 = s.wy + 5.9, s.wy > 2, true end
      if s.zone == Z.AUTO then s.air = true end
      if i >= S16.tunA and i <= S16.tunB then s.tunnel, s.camMaxY = 1, s.wy + 7.6 end
      s.dry = s.deck16 and s.wy < PARK.top - 8.5 or abs(i - S16.under) < 7 or nil      -- unter der naechsten Etage regnet es nicht
      if abs(i - S16.under) < 14 then s.camMaxY = s.wy + 6.6 + max(0, abs(i - S16.under) - 8) * .8 end
    end
    for i = top - 20, top do segs[i].camMaxY = nil end            -- auf dem Dach ist Platz nach oben

    G.boxSegs = {}
    for _, p in ipairs({ { 600, 985, 1, floor0 }, { 232, 815, 1, floor0 }, { 560, 627, top, pass }, { 1225, 578, top, pass }, { 1230, 172, top, pass }, { 900, 58, pass }, { 850, 314, pass }, { 1020, 450, pass }, { 1168, 680, pass }, { 1080, 986, pass } }) do
      local i = at(p[1], p[2], p[3], p[4])
      G.boxSegs[#G.boxSegs + 1] = i
      segs[i].hasBoxes = true
    end
    for _, p in ipairs({ { 690, 585, 0, top, pass }, { 1290, 560, .3, top, pass }, { 980, 60, 0, pass }, { 905, 182, 0, pass }, { 1166, 640, 0, pass } }) do
      local s = segs[at(p[1], p[2], p[4], p[5])]
      s.boost, s.boostLane = true, p[3]
    end
    for _, p in ipairs({ { 272, 905, -.35, 1, floor0 }, { 1205, 925, .35, pass } }) do
      local s = segs[at(p[1], p[2], p[4], p[5])]
      s.puddle, s.puddleLane = true, p[3]
    end
    -- Ankunft der Katzenkralle: Hier liegt in der letzten Runde der Schwanz
    S16.tail = at(1000, 986, pass)
    S16.haar = at(1168, 668, pass)
  end

  local function ease(u) u = G.clamp(u, 0, 1) return u * u * (3 - 2 * u) end
  local function pts(list) local o = {} for i, p in ipairs(list) do local x, z = P(p[1], p[2]) o[i] = { x + OX, z + OZ, p[3] } end return o end

  local function addRoutes(segs)
    local base = segs[10].ds
    local function finish(rt) for i = rt.from, rt.to do local s = rt.segs[i] s.zMul, s.solidGround, s.shadowY, s.tunnel = base / s.ds, true, nil, 0 end end
    local p0, top, pass = S16.parkIn, S16.parkOut, S16.pass
    local a0, a1 = at(598, 985, 1, p0), at(228, 775, 1, p0)
    local kick = a0 + floor((a1 - a0) * .26)
    S16.laden = G.ROUTES.add({ name = "Durch den Laden", paws = 1, from = a0, to = a1, side = 1, sideB = 1, hw = 4.8, walls = true, zone = Z.LADEN, archUp = 0, kickHalf = 1.3,
      leap = { kick = kick, from = kick + 2, to = kick + 3 }, solidKick = true, aheadTxt = "Ueber den Bordstein!", kickTxt = "HOPP! IN DEN MIAU MART!",
      endBoost = .6, winTxt = "DING-DONG! VIELEN DANK FUER DEN EINKAUF!", missTxt = "BORDSTEIN! ERST HUEPFEN!", pts = pts(LADEN_PTS) })
    finish(S16.laden)
    local b0, b1 = at(874, 182, pass), at(874, 314, pass)
    S16.rinne = G.ROUTES.add({ name = "Regenrinne", paws = 2, from = b0, to = b1, side = 1, sideB = 1, hw = 3.3, lead = .8, slideOff = true, zone = Z.RINNE, archUp = .6, aheadTxt = "Raeder in die Rinne!",
      edge = { b0 + 9, b1 - 9 }, endBoost = 1.2, winTxt = "WIE AUF SCHIENEN! PASSKOENIG!", missTxt = "RAUS AUS DER RINNE! LAUB IM FELL!", pts = pts(RINNE_PTS) })
    finish(S16.rinne)
    for i = b0, b1 do local s = S16.rinne.segs[i] s.curve = s.curve * .5 end                       -- die Rinne haelt die Raeder
    local x, z = ring(PARK, pi * 2.44)
    local c0 = W.near(segs, top - 50, top, (x - 800) * SCALE, (530 - z) * SCALE)
    while segs[c0].wy > 11 do c0 = c0 - 1 end
    local c1 = at(800, 577, top, pass)
    local lk = c0 + floor((c1 - c0) * .30)
    S16.dach = G.ROUTES.add({ name = "Daechersprung", paws = 3, from = c0, to = c1, side = 1, sideB = -1, hw = 3.9, lead = .5, zone = Z.DACH, archUp = -1.2, aheadTxt = "Gerade auf die Rampe!",
      leap = { kick = lk, from = lk + 2, to = lk + 6, grace = 3 }, kickHalf = 1.3, solidKick = true, kickTxt = "SPRUNG UEBER DIE DAECHER!",
      endBoost = 1.7, winTxt = "NEUN LEBEN, EIN DAECHERSPRUNG!", missTxt = "MARKISE! WEICH GEFALLEN!", pts = pts(DACH_PTS) })
    finish(S16.dach)
    for i = lk + 2, c1 do                                                                         -- breite Landeflaeche, erst kurz vor der Autobahn wieder schmal
      local s = S16.dach.segs[i]
      s.hw = s.hw + 1.7 * min(1, (i - lk - 1) / 4) * G.clamp((c1 - 14 - i) / 8, 0, 1)
    end
    local d0, d1 = at(848, 577, top, pass), at(1366, 498, top, pass)
    S16.unten = G.ROUTES.add({ name = "Untere Etage", paws = 1, detour = true, open = false, from = d0, to = d1, side = -1, sideB = -1, hw = 7.4, walls = true, lead = 0, zone = Z.UNTEN, pts = pts(UNTEN_PTS) })
    finish(S16.unten)
    S16.fall = { d0 + 14, d0 + 23 }                            -- dieses Stueck der oberen Etage schubst Catzilla herunter
    for _, u in ipairs({ .30, .62 }) do local s = S16.unten.segs[d0 + floor((d1 - d0) * u)] s.boost, s.boostLane = true, u > .5 and .35 or -.2 end
    for _, u in ipairs({ .55, .74 }) do S16.dach.segs[c0 + floor((c1 - c0) * u)].boost = true end
  end

  ---------------------------------------------------------------------------
  -- Bau
  ---------------------------------------------------------------------------
  --- Rechteck auf der Fahrbahn von Segment a nach b (Bruchteile erlaubt), quer von u nach v (-1..1)
  local function onRoad(a, b, u, v, col, lift, tex)
    local function p(f, o)
      local i = floor(f)
      local s, q, t = G.segs[(i - 1) % NUM_SEGS + 1], G.segs[i % NUM_SEGS + 1], f - i
      local function m(k) return s[k] + (q[k] - s[k]) * t end
      local w = o * m("hw")
      return { m("wx") - OX + m("rx") * w, m("wy") + (lift or .32), m("wz") - OZ + m("rz") * w }
    end
    K.solid = true
    K.quad(p(b, u), p(b, v), p(a, v), p(a, u), col, tex, 1, 1, { 0, 1, 0 })
    K.solid = false
  end
  S16.onRoad = onRoad

  local STOREY = { { 255, 92, 176 }, { 64, 224, 255 }, { 150, 255, 110 } }
  S16.STOREY = STOREY
  local function buildRoads(segs)
    local nextOf = S16.nextOf
    K.maxD = 260
    for i = 1, 3 do                                          -- Startlinie
      for k = 0, 7 do onRoad(i, i + 1, -1 + k / 4, -1 + (k + 1) / 4, (k + i) % 2 == 0 and { 250, 250, 248 } or { 44, 40, 54 }, .30) end
    end
    local function surf(s)
      local z = s.zone
      if z == Z.PARK and s.deck16 then return T.PAVE, { 178, 176, 196 }, 2 end
      if z == Z.LADEN then return T.PAVE, { 236, 240, 255 }, 3 end
      if z == Z.DACH then return T.PAVE, { 196, 176, 226 }, 2 end
      if z == Z.RINNE then return T.PAVE, { 232, 206, 130 }, 1 end
      return T.ROAD, K.WHITE, 2
    end
    -- In drei Stuecken: Das mittlere Stueck der Autobahn gehoert zur Gruppe, die in der Rennmitte verschwindet
    local road = { floorFrom = 4, surf = surf, skirt = { 66, 84, 62 }, noSkirt = function(i) local s = segs[i] return s.air or s.zone <= Z.TUNNEL or s.zone >= Z.UNTER end, maxD = 340 }
    W.paintRoad(segs, 1, S16.fall[1], nextOf, road)
    if r3d.interior then r3d.interior(true) end
    W.paintRoad(segs, S16.fall[1], S16.fall[2], nextOf, road)
    if r3d.interior then r3d.interior(false) end
    W.paintRoad(segs, S16.fall[2], NUM_SEGS + 1, nextOf, road)
    for _, rt in ipairs({ S16.laden, S16.unten, S16.dach, S16.rinne }) do
      local rs = rt.segs
      W.paintRoad(rs, rt.from + (rt.detour and 1 or 0), rt.to - (rt.detour and 1 or 0), function(i) return rs[i + 1] end, { lift = rt.detour and .25 or .27, maxD = 320, skirt = rt == S16.rinne and { 120, 112, 100 } or nil,
        use = rt.detour and function(_, s) return s.free > -11 end or rt.leap and function(i) return not (i >= rt.leap.from - 1 and i <= rt.leap.to) end or nil,
        surf = function(s, i)
          if s.kicker then return nil, i % 2 == 0 and (rt == S16.dach and { 156, 84, 226 } or { 60, 180, 96 }) or { 250, 250, 250 } end
          return surf(s)
        end })
      if not rt.detour then G.ROUTES.paint(rt, { signOnly = true, turbo = T.TURBO }) end
    end
    -- Markierungen
    K.maxD = full() and 150 or 70
    local function dash(z) return z == Z.AUTO or z == Z.TUNNEL or z == Z.UNTER or z == Z.FLUSS or z == Z.KREUZ or z == Z.GASSE end
    for i = 5, NUM_SEGS - 1, full() and 3 or 6 do
      local s = segs[i]
      if dash(s.zone) and not s.boost and not s.puddle and not (i < 24) then
        local off = i >= S16.fall[1] - 1 and i < S16.fall[2]
        if off and r3d.interior then r3d.interior(true) end
        if s.zone == Z.AUTO or s.zone == Z.TUNNEL then onRoad(i, i + 1.1, -.35, -.315, WHITE, .315) onRoad(i, i + 1.1, .315, .35, WHITE, .315)
        else onRoad(i, i + 1.1, -.018, .018, WHITE, .315) end
        if off and r3d.interior then r3d.interior(false) end
      elseif full() and s.zone >= Z.PASS and s.zone <= Z.WALD then onRoad(i, i + 1.6, -.016, .016, { 250, 208, 84 }, .315) end
    end
    if full() then                                           -- die gemalte Leitlinie der unteren Etage
      local rt = S16.unten
      for i = rt.from + 12, rt.to - 12, 3 do
        local s, q = rt.segs[i], rt.segs[i + 1]
        local function p(e, o) return { e.wx - OX + e.rx * o, e.wy + .29, e.wz - OZ + e.rz * o } end
        K.quad(p(q, -.16), p(q, .16), p(s, .16), p(s, -.16), { 255, 206, 90 }, nil, 1, 1, { 0, 1, 0 })
      end
    end
  end

  --- Zaeune und Grenzen: eine Rechnung fuer Kollision und Bild (track14_wege.lua), gezeichnet wird in track16_stadt.lua
  local function enclose(segs)
    local rts = { S16.laden, S16.rinne, S16.dach }
    local lists = { { segs, 1, NUM_SEGS } }
    for _, rt in ipairs(rts) do lists[#lists + 1] = { rt.segs, rt.from, rt.to, rt = rt } end
    W.borders(lists)
    for k, l in ipairs(lists) do
      W.limits(l)
      if k > 1 then W.openMouths(segs, l.rt) end
      for i = l[2], l[3] do local s = l[1][i] s.eL, s.eR = W.rim(s, -1) + 1.2, W.rim(s, 1) + 1.2 end
    end
    for i = 1, NUM_SEGS do local s = segs[i] s.curbH = .1 s.fenced = true end      -- fenced: auch huepfend kommt man nicht ueber den Zaun
    for i = S16.rinne.edge[1], S16.rinne.edge[2] do local s = S16.rinne.segs[i] s.wallL, s.wallR, s.closed = nil, nil, nil s.eL, s.eR, s.noRailL, s.noRailR = nil, nil, true, true end
    local lp = S16.dach.leap
    for i = lp.from - 1, lp.to do local s = S16.dach.segs[i] s.noRailL, s.noRailR = true, true end
    local rt = S16.unten
    for i = rt.from + 1, rt.to do W.walls(rt.segs[i], rt.hw + 1.1, rt.hw + 1.1) rt.segs[i].eL, rt.segs[i].eR = rt.hw + 1.2, rt.hw + 1.2 end
    W.detourLines(rt, segs)
    for i = rt.from - 1, rt.to + 1 do local s = segs[i] if s.noRailL then s.eL = nil end end
  end

  function G.buildMiaukyo3D()
    S16.taken = {}
    G.use3d = true
    G.roadTop = 0.30
    G.NUM_SEGS = NUM_SEGS
    if r3d.set_res then r3d.set_res(G.res3dMode) end
    r3d.clear()
    G.M3.applySun(G.TRACKS[G.trackIdx])
    S16.loadAssets()
    initTextures()
    K.reset()
    R3H.props = {}
    if not full() then collectgarbage("collect") end
    local segs, total = buildSegments()
    S16.total = total
    G.SEG_LEN = floor(total / NUM_SEGS / WORLD_PER_Z + .5)
    G.TRACK_LEN = NUM_SEGS * G.SEG_LEN
    addFeatures(segs)
    addRoutes(segs)
    local RTS = { S16.laden, S16.rinne, S16.dach }
    for _, rt in ipairs(RTS) do W.measureFree(rt, segs) W.settle(rt, segs, floor((rt.from + rt.to) / 2), rt.to) end
    for _, q in ipairs({ { S16.laden, 5, 1.7, { 1.2, .4 } }, { S16.dach, 6, 2.4, { 1.9, 1.3, .8, .4, .1 } } }) do      -- Rampen sind Fahrbahn: das Kart rollt wirklich hinauf
      local rs, lip = q[1].segs, q[1].leap.kick + 1
      W.kicker(rs, lip, q[2], q[3])
      for k, h in ipairs(q[4]) do local s = rs[lip + k] s.kickBase = s.wy s.wy = s.wy + h end
      W.slopes(rs, lip - q[2] - 1, lip)
    end
    W.measureFree(S16.unten, segs) W.settle(S16.unten, segs, floor((S16.unten.from + S16.unten.to) / 2), S16.unten.to)
    -- Abfahrt: Erst wenn die Umleitung ganz neben der oberen Fahrbahn liegt, geht es hinunter. Sonst taucht das Kart durch die Strasse.
    local us, dip, low = S16.unten.segs, S16.unten.from, S16.fall[2]
    while us[dip].free < .3 do dip = dip + 1 end
    for i = S16.unten.from, low do us[i].wy = segs[i].wy + (us[low].wy - segs[i].wy) * ease((i - dip) / (low - dip)) end
    W.slopes(us, S16.unten.from, low + 1)
    for _, rt in ipairs(RTS) do
      W.taper(rt, segs)
      for side, key in pairs({ [-1] = "outL", [1] = "outR" }) do  -- der Rand laeuft sanft zu, sonst steckt man am Ende kurz im Zaun
        local rs = rt.segs
        for i = rt.to - 1, rt.from, -1 do local w = W.rim(rs[i + 1], side) + .7 if W.rim(rs[i], side) > w then rs[i][key] = w end end
        for i = rt.from + 1, rt.to do local w = W.rim(rs[i - 1], side) + .7 if W.rim(rs[i], side) > w then rs[i][key] = w end end
      end
    end
    if r3d.set_track_spline then r3d.set_track_spline(segs, G.SEG_LEN) end
    enclose(segs)
    for _, rt in ipairs(G.ROUTES.list) do G.ROUTES.compact(rt.segs, rt.from, rt.to) end
    G.ROUTES.compact(segs, 1, NUM_SEGS)
    local n0 = K.count
    local function part(name) S16.parts[#S16.parts + 1] = name .. "=" .. K.count - n0 n0 = K.count if not full() then collectgarbage("collect") end end
    S16.parts = {}
    LEBEN.begin()
    local function load(name) local f = game.load_module("tracks/track16_" .. name .. ".lua", true) if name == "kit" then return f(G, K, full) end return f(G, S16, K, W) end
    local NATUR = load("natur")
    S16.natur = NATUR
    NATUR.build(segs) part("natur")
    buildRoads(segs) part("bahn")
    S16.kit = load("kit")
    local BAU = game.load_module("tracks/track16_bauwerk.lua", true)(G, S16, K, W, S16.kit, NATUR)
    S16.bau = BAU
    BAU.build(segs, part)
    local STADT = load("stadt")
    S16.stadt = STADT
    STADT.build(segs, part)
    LEBEN.build(segs) part("leben")
    NATUR.forest() part("baeume")
    for _, rt in ipairs(G.ROUTES.list) do local a, b = 0, 0 for i = rt.from, rt.to do a, b = a + rt.segs[i].ds, b + segs[i].ds end S16.parts[#S16.parts + 1] = string.format("%s %.0f statt %.0f", rt.name, a, b) end

    -- Uebersichtskarte
    local mnx, mxx, mnz, mxz = 1e9, -1e9, 1e9, -1e9
    for i = 1, NUM_SEGS do
      local s = segs[i]
      mnx, mxx, mnz, mxz = min(mnx, s.wx), max(mxx, s.wx), min(mnz, s.wz), max(mxz, s.wz)
    end
    local sc = min(64 / (mxx - mnx), 58 / (mxz - mnz))
    local ox, oy = 554 + (68 - (mxx - mnx) * sc) * 0.5, 75 - (62 - (mxz - mnz) * sc) * 0.5
    S16.mapXf = function(wx, wz) return ox + (wx - mnx) * sc, oy - (wz - mnz) * sc end
    G.mapPts = {}
    for i = 1, NUM_SEGS do
      local x, y = S16.mapXf(segs[i].wx, segs[i].wz)
      G.mapPts[i] = { x = x, y = y }
    end
    if r3d.set_fog then r3d.set_fog(210.0, 0.0008, 170) end
    LEBEN.reset()
    LEBEN.folk()
    S16.faces = K.count
    S16.natur, S16.stadt, S16.bau, S16.kit, S16.taken = nil, nil, nil, nil, {}
    if not full() then collectgarbage("collect") end
    if r3d.finalize then r3d.finalize() end
    S16.resetRuntime()
  end

  ---------------------------------------------------------------------------
  -- Laufzeit
  ---------------------------------------------------------------------------
  function S16.setSky()
    if r3d.set_sky_pano then r3d.set_sky_pano(R3H.spr.s16Pano, gfx.rgb(40, 34, 84), gfx.rgb(44, 48, 72), 0.02) end
  end

  function S16.resetRuntime()
    S16.setSky()
    LEBEN.restart()
    G.EVENTS.plan({
      mid = { say = "CATZILLA HAT LANGEWEILE! SCHAU ZUR AUTOBAHN!", run = LEBEN.shove },
      final = { say = "CATZILLA GAEHNT! ER SUCHT EIN BETT AM ZIEL!", sayShort = "CATZILLA AN DER AUTOBAHN! DANN WIRD ER MUEDE!", run = LEBEN.sleep },
    })
  end

  function S16.update(dt, now, pl) LEBEN.step(dt, now, pl) end

  function S16.pushMeshes(now, near3, cx, cy, cz)
    if r3d.view_group then r3d.view_group(LEBEN.fallen() and 0 or 1) end      -- 1 = mit dem oberen Autobahnstueck
    LEBEN.push(now, near3, cx, cy, cz)
    if r3d.set_dist_scale and (G.view or 1) > 0 then r3d.set_dist_scale((G.view or 1) * (full() and .95 or .7)) end
  end

  function S16.drawMinimapDecor()
    if not S16.mapXf then return end
    local x, z = LEBEN.where()
    if x then
      local cx, cy = S16.mapXf(x + OX, z + OZ)
      gfx.rect(floor(cx) - 2, floor(cy) - 2, 5, 5, gfx.rgb(255, 146, 48))
      gfx.rect(floor(cx) - 2, floor(cy) - 3, 1, 1, gfx.rgb(255, 146, 48)) gfx.rect(floor(cx) + 2, floor(cy) - 3, 1, 1, gfx.rgb(255, 146, 48))
    end
  end
end
