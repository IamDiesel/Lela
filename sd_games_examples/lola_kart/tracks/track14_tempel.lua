-- Lola-Kart 3D · Strecke 14: "Schnurrtempel"
--
-- Eine Runde durch den Urwald, rund die Haelfte davon unter der Erde:
--   Prachtallee mit Blick auf die goldene Katze -> Dschungelpfad mit Trittplatten -> Haengebruecke ueber die Schlucht ->
--   Funkelhoehle mit See -> Tempelgalerie mit Fackeln -> Tempelhof zu Fuessen der Statue -> durch ihren Sockel in die
--   Schatzkammer -> Kristallgrotte -> Sprung an der Liane durch den Wasserfall -> Dschungelufer -> Wurzeltunnel -> Allee.
--
-- Was sich veraendert (core/events.lua):
--   Mitte     Die Statue erwacht: Ihre Augen leuchten, im Tempelhof huepfen Wollknaeuel.
--   Finale    Hochwasser: Regen, der Fluss tritt am Dschungelufer ueber die halbe Bahn.
--   Jederzeit Trittplatten: Wer darueberfaehrt, loest Pustepfeile aus (tracks/track14_leben.lua).
-- Abkuerzungen (core/routes.lua):
--   1 Pfote   KATZENKLAPPE   schneidet den Bogen des Dschungelpfads, Miau oeffnet die Klappe
--   2 Pfoten  OPFERGABE      Geheimgang in der Funkelhoehle, kostet ein Item
--   3 Pfoten  PENDELSTEG     schmal, aussen am Tempel vorbei und auf einem Steinsteg ueber die Schlucht, daran pendeln Fischgraeten
--
-- Die Hoehlen sind durchgehend mit der Aussenwelt verbunden (kein r3d.portal, das kostet auf dem Tab5 zu viel):
-- tracks/track14_hoehle.lua zieht Ringe aus Fels um die Bahn, tracks/track14_natur.lua legt Berge darueber.
-- Weitere Teile: track14_wege.lua (Bahnen), track14_bauten.lua (Statue, Tempel, Bruecke), track14_leben.lua (Fallen,
-- Schaetze, Lichter, Figuren). Registrierung und Sprueche: data/track14_tempel_data.lua.
return function(G)
  local C, R3H = G.C, G.R3H
  local floor, sqrt, sin, cos, abs, min, max, pi = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max, math.pi

  local S14 = {}
  G.S14 = S14

  local NUM_SEGS = 512
  local OX, OZ = 300, 420                  -- Tempel-Koordinaten -> Welt (die Kamera braucht positive Werte)
  local WORLD_PER_Z = .0073
  local JUMP_VINE = 1
  S14.OX, S14.OZ = OX, OZ

  local ALLEE, PFAD, BRUECKE, FUNKEL, GALERIE, HOF, SCHATZ, GROTTE, LIANE, UFER, WURZEL, STEG, RIESE, WIPFEL = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14
  local Z = { ALLEE = ALLEE, PFAD = PFAD, BRUECKE = BRUECKE, FUNKEL = FUNKEL, GALERIE = GALERIE, HOF = HOF, SCHATZ = SCHATZ, GROTTE = GROTTE, LIANE = LIANE, UFER = UFER, WURZEL = WURZEL, STEG = STEG, RIESE = RIESE, WIPFEL = WIPFEL }
  S14.Z = Z
  local CAVE = { [FUNKEL] = true, [GALERIE] = true, [SCHATZ] = true, [GROTTE] = true, [WURZEL] = true }
  S14.CAVE = CAVE

  --- Mitte der Schlucht (z) bei x
  function S14.zc(x) return -10 + 12 * sin(x * .017 + .6) end

  -- Rundkurs: { x, z, y, halbe Breite, Zone }
  local ROAD = {
    { 0, -296, 0, 7.6, ALLEE }, { 0, -262, 0, 7.6, ALLEE }, { 0, -226, 0, 7.6, ALLEE }, { 0, -188, 0, 7.4, ALLEE }, { 1, -154, 0, 7.2, ALLEE },
    { 12, -126, 0, 7, PFAD }, { 36, -113, 0, 7, PFAD }, { 60, -126, .4, 7, PFAD }, { 82, -147, .8, 7, PFAD }, { 108, -149, .8, 7, PFAD }, { 126, -133, .8, 7, PFAD }, { 131.4, -108, .8, 7, PFAD }, { 132, -82, .8, 7, PFAD }, { 132, -56, 1, 7, PFAD },
    { 132, -38, 1.4, 7, BRUECKE }, { 132, -6, 3.2, 7, BRUECKE }, { 132, 28, 7.4, 7, BRUECKE },
    { 132, 50, 8, 7, FUNKEL }, { 140, 80, 6, 7, FUNKEL }, { 162, 104, 2, 7, FUNKEL }, { 178, 134, -2, 7.2, FUNKEL }, { 166, 168, -4, 7.4, FUNKEL }, { 132, 180, -3, 7.2, FUNKEL }, { 104, 164, 1, 7, GALERIE },
    { 94, 132, 5, 7, GALERIE }, { 85, 100, 8, 7, GALERIE },
    { 66, 74, 8, 7.2, HOF }, { 38, 60, 8, 7.4, HOF }, { 12, 70, 8, 7.4, HOF }, { 1, 98, 8, 7.2, HOF }, { 0, 128, 8, 7, HOF },
    { 0, 150, 8, 7, SCHATZ }, { 0, 182, 8, 7, SCHATZ }, { 0, 212, 8, 7, SCHATZ }, { -10, 240, 8, 7, GROTTE }, { -36, 257, 9, 7, GROTTE }, { -72, 253, 10, 7, GROTTE }, { -104, 230, 11, 7, GROTTE },
    { -122, 194, 12, 7, GROTTE }, { -127, 150, 12, 7, GROTTE }, { -127, 104, 12, 7, GROTTE }, { -127, 58, 12, 7, GROTTE }, { -127, 16, 12, 7, GROTTE },
    { -127, -20, 12, 7.6, LIANE }, { -127, -72, 2, 8.6, UFER }, { -130, -106, .6, 8, UFER }, { -146, -138, .4, 7.4, UFER }, { -152, -172, .4, 7.2, UFER }, { -132, -202, .6, 7.2, UFER }, { -104, -222, .6, 7.2, UFER },
    { -84, -246, .4, 7, WURZEL }, { -78, -278, 0, 7, WURZEL }, { -70, -312, 0, 7, WURZEL }, { -48, -340, 0, 7.4, ALLEE }, { -18, -342, 0, 7.6, ALLEE }, { -1, -322, 0, 7.6, ALLEE },
  }
  local LIP, LAND = { -127, 13 }, { -127, -72 }
  local KLAPPE = { { 50, -98, .4 }, { 66, -81, .6 }, { 86, -83, .8 }, { 102, -96, .8 }, { 118, -92, .8 } }
  local OPFER = { { 169, 127, -1.3 }, { 160, 145, -1.2 }, { 143, 151, .2 }, { 126, 145, 2.0 }, { 110, 135, 3.8 } }
  local STEG_PTS = { { -72, 236, 10 }, { -69, 214, 10 }, { -68, 190, 9.4 }, { -68, 160, 8.4 }, { -68, 120, 8 }, { -68, 70, 8 }, { -68, 36, 8 }, { -68, -10, 5.4 }, { -68, -58, 1.4 }, { -70, -100, .4 }, { -78, -150, .4 }, { -88, -190, .5 } }

  -- Umleitungen: ueber den gestuerzten Urwaldriesen (ab der Mitte), durch die Wipfel (Hochwasser im Finale)
  local RIESE_PTS = { { 127, -51, 1.4 }, { 119, -36, 2.6 }, { 116, -12, 4.6 }, { 119, 10, 6.4 }, { 128, 26, 7.4 } }
  local WIPFEL_PTS = { { -120, -104, 3 }, { -111, -126, 8.4 }, { -109, -150, 10.5 }, { -114, -176, 8 }, { -124, -194, 3.4 } }

  local T = { STONE = 1, CARVE = 2, PATH = 3, GRASS = 4, ROCK = 5, WOOD = 6, FOAM = 7, WATER = 8, DIRT = 9, GOLD = 11, POOL = 12, LEAF = 13, PUDDLE = 14, TURBO = 16 }
  local K = game.load_module("tracks/track13_kit.lua")(G, OX, OZ)
  K.T = T
  S14.K = K
  local W = game.load_module("tracks/track14_wege.lua", true)(G, K, OX, OZ, NUM_SEGS)
  S14.wege = W
  W.KERB = {
    [ALLEE] = { { 226, 62, 58 }, { 250, 214, 90 } }, [PFAD] = { { 86, 126, 60 }, { 226, 214, 170 } }, [HOF] = { { 38, 156, 156 }, { 250, 206, 80 } }, [UFER] = { { 86, 126, 60 }, { 226, 214, 170 } },
    [FUNKEL] = { { 70, 214, 224 }, { 64, 70, 110 } }, [GALERIE] = { { 206, 60, 54 }, { 236, 190, 84 } }, [SCHATZ] = { { 250, 206, 80 }, { 150, 96, 34 } }, [GROTTE] = { { 196, 110, 240 }, { 70, 60, 116 } },
    [WURZEL] = { { 124, 88, 56 }, { 166, 220, 90 } }, [STEG] = { { 150, 142, 118 }, { 122, 114, 96 } },
    [RIESE] = { { 96, 150, 66 }, { 126, 92, 62 } }, [WIPFEL] = { { 226, 196, 120 }, { 120, 170, 70 } },
  }
  local near, NATUR, HOEHLE, BAUTEN, LEBEN = W.near, nil, nil, nil, nil
  local function full() return G.detail3d >= 2 end
  S14.full = full
  LEBEN = game.load_module("tracks/track14_leben.lua", true)(G, S14, K)
  S14.leben = LEBEN
  --- Die Bauplaene braucht nur der Bau. Sie kommen erst dann in den Speicher und gehen danach wieder (Tab5: 5 MB fuer alles)
  local function plans()
    local function part(name) return game.load_module("tracks/track14_" .. name .. ".lua", true)(G, S14, K) end
    collectgarbage("collect")
    NATUR = part("natur")
    HOEHLE = part("hoehle")
    S14.natur, S14.hoehle = NATUR, HOEHLE
    if not full() then collectgarbage("collect") end
    if S14.debugPlans or full() then S14.loadBauten() end
    if S14.debugPlans then S14.debugPlans(NATUR, HOEHLE, BAUTEN, LEBEN) end
  end
  --- Der groesste Plan kommt am Tab5 erst, wenn Bahn und Hoehlen stehen: dort reichen 5 MB sonst nur knapp
  function S14.loadBauten()
    if BAUTEN then return end
    collectgarbage("collect")
    BAUTEN = game.load_module("tracks/track14_bauten.lua", true)(G, S14, K)
    S14.bauten = BAUTEN
    if not full() then collectgarbage("collect") end
  end
  function S14.onSteg(s) return s.zone == STEG and S14.overGorge(s) end
  local function dropPlans()
    NATUR.release()
    HOEHLE.trim()
    if not full() then
      local lights = HOEHLE.lights()
      S14.natur, S14.hoehle = nil, { TONES = HOEHLE.TONES, lights = function() return lights end }
      S14.bauten = { cnt = BAUTEN.cnt, vine = BAUTEN.vine, riese = BAUTEN.riese, STATUE = { eyes = BAUTEN.STATUE.eyes } }
      NATUR, HOEHLE, BAUTEN = nil, nil, nil
    end
    collectgarbage("collect")
  end

  ---------------------------------------------------------------------------
  -- Bilder und Texturen
  ---------------------------------------------------------------------------
  local PICS = { s14Pano = "pano_track14", s14Wald = "wall_d14_wald", s14Baum = "prop_d14_baum", s14Farn = "prop_d14_farn", s14Bambus = "wall_d14_bambus", s14Bluete = "wall_d14_bluete", s14Laub = "tex_d14_leaf", s14Statue = "prop_d14_statue" }
  function S14.loadAssets()
    local spr = R3H.spr
    if spr.s14Ready then return end
    spr.s14Ready = true
    spr.glider = spr.glider or gfx.load_sprite("sprites/prop_glider.png")
    for k, f in pairs(PICS) do if (k ~= "s14Baum" and k ~= "s14Farn" and k ~= "s14Statue") or not full() then spr[k] = gfx.load_sprite("sprites/" .. f .. ".png") end end
  end

  function S14.unloadAssets()
    for _, k in ipairs({ "klappe", "opfer", "steg", "riese", "wipfel", "swings", "mapXf", "lights", "hops", "gems", "plates" }) do S14[k] = nil end
    if NATUR then NATUR.release() HOEHLE.release() end
    LEBEN.release()
    local spr = R3H.spr
    if not spr.s14Ready then return end
    spr.s14Ready = false
    for k in pairs(PICS) do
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
    tex(T.STONE, "tex_d14_stone", "concrete", rgb(214, 204, 172), rgb(186, 176, 146), "stone", .7)
    tex(T.CARVE, "tex_d14_carve", "concrete", rgb(196, 184, 150), rgb(160, 150, 120), "stone", .9)
    tex(T.PATH, "tex_d14_path", "concrete", rgb(206, 190, 156), rgb(176, 160, 128), "stone", .8)
    tex(T.GRASS, "tex_s12_jungle", "lawn", rgb(66, 134, 62), rgb(88, 158, 72), "grass", 1)
    tex(T.ROCK, "tex_s12_rock", "concrete", rgb(146, 136, 122), rgb(116, 108, 98), "stone", 1.1)
    tex(T.GOLD, "tex_b13_gold", "sand", rgb(250, 206, 70), rgb(214, 150, 40), "stone", .8)
    r3d.gen_tex(T.LEAF, "lawn", rgb(58, 128, 58), rgb(98, 172, 74))
    r3d.gen_tex(T.WOOD, "wood", rgb(176, 126, 80), rgb(142, 98, 60))
    tex(T.FOAM, "tex_d14_fall", "water", rgb(236, 248, 252), rgb(170, 216, 236))
    if r3d.set_tex_scroll then r3d.set_tex_scroll(T.FOAM, 0, -1.6) end
    r3d.gen_tex(T.WATER, "water", rgb(40, 126, 140), rgb(84, 176, 178))
    r3d.gen_tex(T.POOL, "water", rgb(24, 92, 140), rgb(70, 190, 214))
    if G.LIQUID then G.LIQUID.set(T.WATER, "river") G.LIQUID.set(T.POOL, "pond") end
    r3d.gen_tex(T.DIRT, "sand", rgb(162, 128, 88), rgb(152, 118, 79))
    G.PARTS.ground(T.DIRT, "earth")
    if not full() then r3d.gen_tex(T.PUDDLE, "water", rgb(130, 150, 130), rgb(96, 116, 96)) end
    r3d.gen_tex(T.TURBO, "turbo_chevron", rgb(255, 96, 140), rgb(255, 238, 200))
    if r3d.set_tex_scroll then r3d.set_tex_scroll(T.TURBO, 0.0, 2.50) end
  end

  ---------------------------------------------------------------------------
  -- Bahn
  ---------------------------------------------------------------------------
  local function buildSegments()
    local P = {}
    for i, p in ipairs(ROAD) do P[i] = p end
    P[#P + 1] = ROAD[1]
    local line, total = W.dense(P, ROAD[#ROAD], ROAD[2], 60)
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
    S14.nextOf = nextOf
    W.tangents(segs, 1, NUM_SEGS, nextOf)
    for i = 1, NUM_SEGS do
      local d = (nextOf(i).yaw - segs[i].yaw + pi) % (2 * pi) - pi
      segs[i].dYaw, segs[i].curve = d, G.clamp(d * 24.0, -4.4, 4.4)
    end
    return segs, total
  end

  local function at(x, z) return near(G.segs, 1, NUM_SEGS, x, z) end
  S14.at = at

  -- Schanzen: die Bahn selbst hebt sich (track14_wege.lua)
  local HOPS = { { 0, -208, "HOPP! GUTEN TAG, FRAU KATZE!" }, { 0, 184, "HUI! UEBER DEN GOLDBERG!" }, { -127, 80, "HOPP! TROPFSTEINE KITZELN!" } }

  local function addFeatures(segs)
    local lip, land = at(LIP[1], LIP[2]), at(LAND[1], LAND[2])
    S14.lip, S14.land = lip, land
    W.kicker(segs, lip, 5, 3.6)
    W.flight(segs, lip, land, .34, 34, .42, JUMP_VINE, -43)
    W.slopes(segs, lip - 6, land + 1)
    for i = lip, land - 1 do segs[i].noSail = true end        -- hier haengt man an der Liane, nicht am Schirm
    segs[lip].launchTxt = "AN DER LIANE DURCH DEN WASSERFALL!"
    R3H.jumps = { [JUMP_VINE] = { respawnSeg = lip - 9, minSpd = 0, landHalfX = 9 } }
    S14.hops = {}
    for _, h in ipairs(HOPS) do
      local i = at(h[1], h[2])
      segs[i].rampLift, segs[i].jumpRamp, segs[i].rampLane, segs[i].rampHalf, segs[i].rampTxt = 4, true, 0, 1.3, h[3]
      S14.hops[#S14.hops + 1] = i
    end
    for i = 1, NUM_SEGS do
      local s = segs[i]
      if CAVE[s.zone] and i <= lip then s.cave = true end
      if s.zone == WURZEL then s.cave = true end
      if s.cave then s.tunnel = 3 end
      if s.wy < -5 or s.ty < -.12 then s.coaster = true end
    end
    for i = lip - 3, lip do segs[i].cave = nil segs[i].tunnel = 0 end      -- die letzten Meter liegen auf dem Felsvorsprung
    G.boxSegs = {}
    for _, p in ipairs({ { 0, -170 }, { 74, -138 }, { 132, -50 }, { 152, 92 }, { 128, 180 }, { 92, 124 }, { 26, 62 }, { 0, 160 }, { -60, 256 }, { -125, 158 }, { -146, -140 }, { -104, -222 }, { -74, -300 } }) do
      local i = at(p[1], p[2])
      G.boxSegs[#G.boxSegs + 1] = i
      segs[i].hasBoxes = true
    end
    for _, p in ipairs({ { 0, -240, .3 }, { 24, -117, -.3 }, { 100, -149, .2 }, { 170, 162, .3 }, { 88, 112, -.3 }, { 0, 118, 0 }, { -90, 242, .3 }, { -127, 40, 0 }, { -152, -168, -.3 }, { -80, -266, 0 } }) do
      local s = segs[at(p[1], p[2])]
      s.boost, s.boostLane = true, p[3]
    end
    for _, p in ipairs({ { 116, -126, .3 }, { -140, -190, .35 }, { -148, -146, -.3 } }) do
      local s = segs[at(p[1], p[2])]
      s.puddle, s.puddleLane = true, p[3]
    end
  end

  local function pts(list) local o = {} for i, p in ipairs(list) do o[i] = { p[1] + OX, p[2] + OZ, p[3] } end return o end

  local function addRoutes(segs)
    local base = segs[10].ds
    local function finish(rt)
      for i = rt.from, rt.to do
        local s = rt.segs[i]
        s.zMul, s.solidGround, s.shadowY = base / s.ds, true, nil
        s.tunnel, s.coaster = 0, true
      end
    end
    local k0, k1 = at(30, -114), at(131, -76)
    S14.klappe = G.ROUTES.add({ name = "Katzenklappe", paws = 1, from = k0, to = k1, side = -1, sideB = -1, hw = 4.6, walls = true, task = "miau", gate = k0 + floor((k1 - k0) * .5), zone = PFAD,
      endBoost = .5, winTxt = "SCHLUPF! ABGEKUERZT!", pts = pts(KLAPPE), archUp = 1 })
    finish(S14.klappe)
    local o0, o1 = at(173, 118), at(93, 128)
    S14.opfer = G.ROUTES.add({ name = "Opfergabe", paws = 2, from = o0, to = o1, side = -1, sideB = -1, hw = 4.2, walls = true, task = "pfand", gate = o0 + floor((o1 - o0) * .42), zone = FUNKEL,
      endBoost = .5, winTxt = "DIE KATZE HAT ES GESEHEN!", doneTxt = "OPFERGABE ANGENOMMEN!", pts = pts(OPFER), archUp = .5 })
    finish(S14.opfer)
    for i = o0, o1 do local s = S14.opfer.segs[i] s.cave, s.tunnel, s.wallL = true, 3, .86 end
    local s0, s1 = at(-60, 256), at(-112, -217)
    S14.steg = G.ROUTES.add({ name = "Pendelsteg", paws = 3, from = s0, to = s1, side = -1, sideB = -1, hw = 4.4, walls = true, lead = .5, zone = STEG, archUp = 1.5,
      aheadTxt = "Schmal! Zwischen den Graeten durch!", endBoost = 1.4, winTxt = "PENDELSTEG GEMEISTERT!", missTxt = "BOING! VON DER GRAETE ERWISCHT!", pts = pts(STEG_PTS) })
    finish(S14.steg)
    for i = s0, s1 do
      local s = S14.steg.segs[i]
      if s.wz - OZ > 196 then s.cave, s.tunnel, s.wallL = true, 3, .88 end
      if i < s0 + 16 then s.zone = GROTTE end
    end
    -- Umleitungen fuer alle; bis zu ihrem Ereignis geschlossen (track14_leben.lua)
    local r0, r1 = max(at(132, -66), k1 + 2), at(132, 38)
    S14.riese = G.ROUTES.add({ name = "Urwaldriese", paws = 1, detour = true, open = false, from = r0, to = r1, side = -1, sideB = -1, hw = 5.8, walls = true, lead = 0, zone = RIESE, pts = pts(RIESE_PTS) })
    finish(S14.riese)
    local w0, w1 = S14.land + 5, at(-131, -203)
    S14.wipfel = G.ROUTES.add({ name = "Wipfelpfad", paws = 1, detour = true, open = false, from = w0, to = w1, side = -1, sideB = -1, hw = 6, walls = true, lead = 0, zone = WIPFEL, pts = pts(WIPFEL_PTS) })
    finish(S14.wipfel)
    S14.riese.segs[(r0 + r1) // 2].boost = true
    S14.wipfel.segs[(w0 + w1) // 2].boost = true
    for _, z in ipairs({ 150, -80, -140 }) do S14.steg.segs[near(S14.steg.segs, s0, s1, -68, z)].boost = true end
  end

  ---------------------------------------------------------------------------
  -- Bau
  ---------------------------------------------------------------------------
  --- Bruecken haben keinen Boden unter sich
  function S14.overGorge(s) local z = s.wz - OZ return abs(z - S14.zc(s.wx - OX)) < 35 end

  local function buildRoads(segs)
    local nextOf = S14.nextOf
    for i = 1, 3 do                                          -- Startlinie
      local s, q = segs[i], segs[i + 1]
      for k = 0, 7 do
        local u, v = -1 + k / 4, -1 + (k + 1) / 4
        local function p(e, o) return { e.wx - OX + e.rx * o * e.hw, e.wy + .30, e.wz - OZ + e.rz * o * e.hw } end
        K.quad(p(q, u), p(q, v), p(s, v), p(s, u), (k + i) % 2 == 0 and { 250, 250, 248 } or { 44, 40, 54 }, nil, 1, 1, { 0, 1, 0 })
      end
    end
    -- Hoehlenboden: am Tab5 traegt ein Bild auf der Flaeche keine Farbe, dort leuchtet die nackte Flaeche in der Farbe der Kristalle
    local function caveFloor(s)
      local c = HOEHLE.tint(s)
      if full() then return T.PATH, c end
      local k = (s.wz + s.wx) // 9 % 2 == 0 and 1 or .86
      return nil, { c[1] * k // 1, c[2] * k // 1, c[3] * k // 1 }
    end
    local function surf(s)
      if s.zone == BRUECKE and S14.overGorge(s) then return T.WOOD, nil, 2 end
      if s.cave then return caveFloor(s) end
      if s.zone == PFAD or s.zone == UFER then return T.DIRT, { 250, 240, 222 } end
      return T.PATH
    end
    local EARTH = { 104, 92, 60 }
    W.paintRoad(segs, 1, NUM_SEGS + 1, nextOf, { floorFrom = 4, surf = surf, rail = true, skirt = EARTH, skirtTex = T.GRASS,
      noSkirt = function(i) local s = segs[i] return s.cave or S14.overGorge(s) end })
    -- Landung nach dem Lianenschwung: ausgefahrene Erde vom Schluchtrand bis zur Strasse, sie wird zur Schlucht hin schmaler
    do
      local land, last = S14.land, nil
      local far = land
      while far > land - 9 and not S14.overGorge(segs[far - 1]) do far = far - 1 end
      local step = full() and 1 or 3
      for i = land, far, -step do
        local s, u = segs[i], (land - i) / max(1, land - far)
          local br = math.sqrt(max(0, 1 - .96 * u * u))          -- laeuft rund aus, keine gerade Kante
        local function p(o)
          local x, z = s.wx - OX + s.rx * o * s.hw * br, s.wz - OZ + s.rz * o * s.hw * br
          return { x, i == land and s.wy + .28 or NATUR.lie(x, z) + .22, z }
        end
        local row = { p(-1), p(0), p(1) }
        if last then
          K.maxD = 260
          if full() then for k = 1, 2 do K.quad(last[k], last[k + 1], row[k + 1], row[k], { 226, 214, 190 }, T.DIRT, 1, .5, { 0, 1, 0 }) end
          else K.quad(last[1], last[3], row[3], row[1], { 226, 214, 190 }, T.DIRT, 2, 1, { 0, 1, 0 }) end
        end
        last = row
      end
      S14.apron = land - far
      K.maxD = 0
    end
    for _, rt in ipairs({ S14.klappe, S14.opfer, S14.steg }) do
      local rs = rt.segs
      W.paintRoad(rs, rt.from, rt.to, function(i) return rs[i + 1] end, { lift = .27, rail = true, skirt = EARTH, skirtTex = T.GRASS,
        surf = function(s) if s.cave then return caveFloor(s) end return rt == S14.klappe and T.DIRT or T.PATH end,
        noSkirt = function(i) local s = rs[i] return s.cave or s.free < 4.5 or S14.overGorge(s) end })
      G.ROUTES.paint(rt, { signOnly = true, turbo = T.TURBO })
    end
    for _, rt in ipairs({ S14.riese, S14.wipfel }) do                -- Umleitungen; der liegende Stamm gehoert zum zweiten Bild (interior)
      local rs = rt.segs
      if rt == S14.riese and r3d.interior then r3d.interior(true) end
      W.paintRoad(rs, rt.from + 1, rt.to - 1, function(i) return rs[i + 1] end, { lift = .25, use = function(_, s) return s.free > -9.5 end, surf = function() return T.WOOD, rt == S14.riese and { 214, 190, 150 } or nil, 2 end, rail = true })
      if rt == S14.riese and r3d.interior then r3d.interior(false) end
    end
  end

  --- Seile, Fels und Gelaender: Grenzen genau dort, wo man sie sieht (W.borders, W.limits)
  local function enclose(segs)
    HOEHLE.rocks()
    for i = 1, NUM_SEGS do
      local s = segs[i]
      if s.zone == BRUECKE and S14.overGorge(s) then W.walls(s, s.hw + 1.1, s.hw + 1.1) end      -- Seile der Haengebruecke
    end
    for i = S14.lip - 3, S14.lip do W.walls(segs[i], segs[i].hw + 1.2, segs[i].hw + 1.2) end
    for _, rt in ipairs({ S14.riese, S14.wipfel }) do for i = rt.from + 1, rt.to do W.walls(rt.segs[i], rt.hw + 1.1, rt.hw + 1.1) end end
    for i, s in pairs(S14.steg.segs) do if S14.onSteg(s) then W.walls(s, s.hw + 1.2, s.hw + 1.2) end end
    local lists = { { segs, 1, NUM_SEGS } }
    for _, rt in ipairs({ S14.klappe, S14.opfer, S14.steg }) do lists[#lists + 1] = { rt.segs, rt.from, rt.to, rt = rt } end
    W.borders(lists)
    for _, l in ipairs(lists) do W.limits(l) end
    for _, rt in ipairs({ S14.riese, S14.wipfel }) do W.detourLines(rt, segs) end
    for i = 2, #lists do W.openMouths(segs, lists[i].rt) end
  end

  function G.buildTemple3D()
    plans()
    G.use3d = true
    G.roadTop = 0.30
    G.NUM_SEGS = NUM_SEGS
    if r3d.set_res then r3d.set_res(G.res3dMode) end
    r3d.clear()
    G.M3.applySun(G.TRACKS[G.trackIdx])
    S14.loadAssets()
    initTextures()
    K.reset()
    R3H.props = {}
    local segs, total = buildSegments()
    S14.total = total
    G.SEG_LEN = floor(total / NUM_SEGS / WORLD_PER_Z + .5)
    G.TRACK_LEN = NUM_SEGS * G.SEG_LEN
    addFeatures(segs)
    addRoutes(segs)
    local routes = { S14.klappe, S14.opfer, S14.steg }
    for _, rt in ipairs(routes) do
      W.measureFree(rt, segs)
      W.settle(rt, segs, floor((rt.from + rt.to) / 2), rt.to, rt == S14.opfer and 9)          -- dort teilen sich beide den Hoehlenboden
    end
    W.settleIn(S14.opfer, segs, 9) W.settleIn(S14.steg, segs, 9)
    for _, rt in ipairs({ S14.riese, S14.wipfel }) do W.measureFree(rt, segs) W.settle(rt, segs, floor((rt.from + rt.to) / 2), rt.to) end
    for _, rt in ipairs(routes) do W.taper(rt, segs) end
    for _, h in ipairs(S14.hops) do W.hump(segs, h) end
    if r3d.set_track_spline then r3d.set_track_spline(segs, G.SEG_LEN) end
    if not full() then collectgarbage("collect") end
    HOEHLE.plan(segs)
    enclose(segs)
    for _, rt in ipairs(G.ROUTES.list) do G.ROUTES.compact(rt.segs, rt.from, rt.to) end
    G.ROUTES.compact(segs, 1, NUM_SEGS)
    local n0 = K.count
    local function part(name) S14.parts[#S14.parts + 1] = name .. "=" .. K.count - n0 n0 = K.count if not full() then collectgarbage("collect") end end      -- Tab5: Abfall sofort weg, sonst stoesst der Bau an die 5 MB
    S14.parts = {}
    LEBEN.begin()
    NATUR.build(segs) part("natur")
    buildRoads(segs) part("bahn")
    HOEHLE.build(segs) part("hoehle")
    S14.loadBauten()
    BAUTEN.build(segs) part("bauten")
    LEBEN.build(segs) part("leben")
    NATUR.forest() part("wald")

    -- Uebersichtskarte
    local mnx, mxx, mnz, mxz = 1e9, -1e9, 1e9, -1e9
    for i = 1, NUM_SEGS do
      local s = segs[i]
      mnx, mxx, mnz, mxz = min(mnx, s.wx), max(mxx, s.wx), min(mnz, s.wz), max(mxz, s.wz)
    end
    local sc = min(64 / (mxx - mnx), 58 / (mxz - mnz))
    local ox, oy = 554 + (68 - (mxx - mnx) * sc) * 0.5, 75 - (62 - (mxz - mnz) * sc) * 0.5
    S14.mapXf = function(wx, wz) return ox + (wx - mnx) * sc, oy - (wz - mnz) * sc end
    G.mapPts = {}
    for i = 1, NUM_SEGS do
      local x, y = S14.mapXf(segs[i].wx, segs[i].wz)
      G.mapPts[i] = { x = x, y = y }
    end
    if r3d.set_fog then r3d.set_fog(150.0, 0.0010, 196) end
    LEBEN.reset()
    S14.steg.aiLane = LEBEN.stegLane
    LEBEN.folk()
    S14.faces = K.count
    S14.low = NATUR.low
    dropPlans()
    if r3d.finalize then r3d.finalize() end
    S14.resetRuntime()
  end

  ---------------------------------------------------------------------------
  -- Laufzeit
  ---------------------------------------------------------------------------
  function S14.setSky()
    if r3d.set_sky_pano then r3d.set_sky_pano(R3H.spr.s14Pano, gfx.rgb(70, 168, 232), gfx.rgb(62, 128, 80), 0.02) end
  end

  function S14.resetRuntime()
    S14.awake, S14.flood = nil, nil
    S14.setSky()
    G.EVENTS.plan({
      mid = { say = "DER URWALDRIESE FAELLT! NEUER WEG!", run = LEBEN.wake },
      final = { say = "HOCHWASSER! AB IN DIE WIPFEL!", run = function() LEBEN.wake() LEBEN.flood() end },
    })
  end

  function S14.update(dt, now, pl)
    LEBEN.step(dt, now, pl)
    if G.PROG and pl and pl.route == S14.steg and pl.z // G.SEG_LEN + 1 > S14.steg.to - 8 then G.PROG.run.steg = true end
  end

  local FULL = .78
  local FAR = .72                                 -- Tab5: Kleinkram verschwindet frueher, die Waldwaende verdecken es ohnehin
  local NEAR = { [ALLEE] = .58, [PFAD] = .6, [HOF] = .6, [FUNKEL] = .62, [GALERIE] = .62, [SCHATZ] = .62, [GROTTE] = .62, [WURZEL] = .62 }
  function S14.farStatue() return ((G.cam3dX or 0) - OX) ^ 2 + ((G.cam3dZ or 0) - OZ - 188) ^ 2 > 130 * 130 end

  function S14.pushMeshes(now, near3, cx, cy, cz)
    if r3d.view_group then r3d.view_group((S14.lies() or not full() and not S14.farStatue()) and 1 or 0) end       -- der liegende Stamm und die kaputte Bruecke
    LEBEN.push(now, near3, cx, cy, cz)
    if r3d.set_dist_scale and (G.view or 1) > 0 then
      local pl = G.racers and G.racers[1]
      local s = pl and pl.z and G.segs[(pl.z // G.SEG_LEN) % G.NUM_SEGS + 1]
      if full() then                                -- unter Tage sieht man den fernen Wald nur durchs Hoehlentor
        local goal = s and s.cave and .5 or s and s.thick and .62 or .78
        FULL = FULL + G.clamp(goal - FULL, -.012, .012)
        r3d.set_dist_scale(math.min(G.view or 1, 1.5) * FULL)
      else
        FAR = s and NEAR[s.zone] or .72
        r3d.set_dist_scale((G.view or 1) * FAR)
      end
    end
  end

  --- Einfache Fassung: aus der Ferne ist die Statue ein Bild, die 600 Dreiecke kommen erst am Tempel dazu
  function S14.drawFar()
    local spr = R3H.spr.s14Statue
    if full() or not spr then return end
    if S14.farStatue() then r3d.sprite(spr, OX + 4.6, 25.5, OZ + 182, 128) end
  end

  function S14.drawMinimapDecor()
    if not S14.mapXf then return end
    local x, y = S14.mapXf(OX, OZ + 190)
    local c = gfx.rgb(255, 206, 70)
    x, y = floor(x), floor(y)
    gfx.rect(x - 3, y - 2, 7, 5, c)
    gfx.rect(x - 3, y - 5, 2, 3, c)
    gfx.rect(x + 2, y - 5, 2, 3, c)
  end
end
