-- Lola-Kart 3D · Auf welchem Untergrund faehrt ein Kart, und was wirbelt es dort auf? (reine Anzeige, nur Grafikeinheit)
--
-- Regel von Daniel: Nicht die Strecke entscheidet, sondern der Untergrund. Gras ist ueberall Gras, Sand ueberall Sand. Was unter den
-- Reifen liegt, sagt die Textur der Flaeche (r3d.ground_at), wie nass es ist, das Wetter. Gezeichnet wird in render/gpu_particles.lua.
--
--   COVER.step()            einmal je Rechenbild: wie nass ist der Boden gerade (core/weather.lua)?
--   COVER.at(r, s, sg)      Untergrund des Karts r, das bei s.x, s.y, s.z steht; nil = nichts Bekanntes. Felder:
--     bed     Eintrag aus GROUNDS        name    sein Name
--     water   Spiegel des Wassers, durch das es faehrt, sonst nil
--     wet     0..1 wie nass der Boden ist, drinnen 0
--     much    wie viel Loses liegt: neben der Bahn 1, auf ihr weniger
--   COVER.puddle(sg)        womit spritzt die Pfuetze in diesem Segment? nil = Loch ohne Wasser
--   COVER.air()             was auf dieser Strecke von selbst durch die Luft segelt (Kulisse, kein Untergrund)
--   COVER.mark(platz, name) fuer Texturen, deren Muster nicht sagt, was es ist (Erde mit dem Muster "sand"). Platz 0: einfarbige Flaechen
--
-- Neue Bodentextur: Eintrag in FILES. Neuer Untergrund: Eintrag in GROUNDS, gilt dann auf allen Strecken.
return function(G, KIND)
  local COVER = {}
  local abs, min, max, floor = math.abs, math.min, math.max, math.floor
  local rgb = gfx.rgb
  local CONFETTI, FEATHER, FUR, LEAF, SNOW, SAND, BLADE = KIND.CONFETTI, KIND.FEATHER, KIND.FUR, KIND.LEAF, KIND.SNOW, KIND.SAND, KIND.BLADE

  local WHITE = rgb(255, 255, 255)
  local FLAKES = { WHITE, rgb(226, 240, 255) }
  local DOWN = { WHITE, rgb(255, 226, 244), rgb(226, 232, 255) }
  local BEACH = { rgb(238, 208, 148), rgb(214, 178, 118), rgb(250, 228, 178) }
  local AUTUMN = { rgb(222, 120, 34), rgb(200, 72, 30), rgb(232, 178, 52), rgb(150, 92, 40) }
  local MUD = { SAND, 150, 0.095, { rgb(104, 74, 46), rgb(76, 52, 32), rgb(132, 98, 62) } }
  local CLUMPS = { SAND, 110, 0.080, { rgb(168, 132, 84), rgb(142, 108, 66), rgb(188, 152, 102) } }
  local SPARKS = { SAND, 130, 0.060, { rgb(255, 196, 64), rgb(255, 140, 32), rgb(255, 232, 150) } }
  local SPLINTERS = { CONFETTI, 120, 0.095, { rgb(214, 240, 255), WHITE, rgb(160, 212, 246) } }

  -- loose, mud, drift: { Art, Stueck je Sekunde bei vollem Tempo, Groesse, Farben }
  --   loose  liegt lose herum            dust, cloud  Farbe und Wolken je Sekunde, wenn es trocken ist
  --   mud    fliegt, wenn es nass ist    spray        nass wird Gischt daraus
  --   drift  nur beim Driften            smear        nasse Reifen ziehen danach Spuren in dieser Farbe ueber festen Boden
  local GROUNDS = {
    asphalt = { spray = true },
    grass   = { loose = { BLADE, 24, 0.075, { rgb(96, 168, 62), rgb(122, 190, 74), rgb(70, 138, 50), rgb(150, 204, 92) } }, dust = rgb(186, 162, 118), cloud = 34, mud = MUD, smear = true },
    leaves  = { loose = { LEAF, 42, 0.14, AUTUMN }, dust = rgb(188, 156, 112), cloud = 32, mud = MUD, smear = true },
    earth   = { loose = { SAND, 34, 0.034, { rgb(168, 130, 88), rgb(140, 104, 68), rgb(190, 154, 110) } }, dust = rgb(196, 164, 120), cloud = 38, mud = MUD, smear = true },
    gravel  = { loose = { SAND, 50, 0.042, { rgb(206, 196, 176), rgb(176, 166, 148), rgb(228, 220, 204) } }, dust = rgb(214, 204, 184), cloud = 28, spray = true },
    sand    = { loose = { SAND, 90, 0.024, BEACH }, dust = rgb(240, 216, 166), cloud = 36, mud = CLUMPS },
    wetsand = { mud = CLUMPS, soaked = true },
    snow    = { loose = { SNOW, 60, 0.065, FLAKES }, dust = rgb(244, 250, 255), cloud = 22, cold = true },
    ice     = { loose = { SNOW, 8, 0.045, FLAKES }, drift = SPLINTERS, cold = true },
    wood    = { dust = rgb(214, 190, 156), cloud = 5, spray = true },
    stone   = { dust = rgb(206, 196, 176), cloud = 6, drift = SPARKS, spray = true },
    metal   = { drift = SPARKS, spray = true },
    tiles   = { spray = true },
    fabric  = { loose = { FUR, 8, 0.10, { rgb(222, 214, 204), rgb(190, 182, 176) } } },
    cloud   = { loose = { FEATHER, 10, 0.10, DOWN } },
  }
  -- Die Engine kennt nur Nummern: 1 = Wasser, 0 = unbekannt
  local NAMES, CODE = { "water" }, { water = 1 }
  for name in pairs(GROUNDS) do NAMES[#NAMES + 1] = name CODE[name] = #NAMES end

  -- Muster von r3d.gen_tex -> Untergrund
  local PRESETS = { asphalt = "asphalt", lawn = "grass", sand = "sand", wood = "wood", parquet = "wood", concrete = "stone", tiles = "tiles", ice_tile = "ice",
    rug = "fabric", sofa = "fabric", water = "water", water_ripple = "water" }
  -- Dateiname ohne "sprites/tex_" und ".png" -> Untergrund. Was fehlt, ist kein Boden (Regal, Wand, Turbofeld)
  local FILES = {
    k9_asphalt = "asphalt", k9_lawn = "grass", k9_gravel = "gravel", k9_wood = "wood", k9_carton = "wood", k9_catnip = "grass", k9_water = "water",
    j8_road = "asphalt", j8_snow = "snow", j8_path = "snow", j8_drift = "snow", j8_roof = "snow", j8_timber = "wood", j8_rock = "stone", j8_plaster = "stone", j8_ice = "ice",
    j8_water = "water", k10_plush = "fabric", k10_cloud = "cloud", k10_yarn = "fabric", k10_moon = "sand", k10_cloudsea = "cloud", k10_milk = "water",
    k11_floor = "tiles", k11_counter = "wood", k11_steel = "metal", k11_ramp = "metal", k11_tunnel = "metal", k11_shelf = "wood", k11_mat = "fabric", k11_parquet = "wood", k11_tileblue = "tiles",
    s12_sand = "sand", s12_wet = "wetsand", s12_boards = "wood", s12_jungle = "grass", s12_path = "earth", s12_track = "sand", s12_litter = "sand", s12_rock = "stone",
    s12_castle = "stone", s12_sea = "water", s12_foam = "water", sm_floor = "tiles", sm_pallet = "wood",
    z5_floor = "wood", z5_rug = "fabric", z5_sisal = "fabric", z5_fur = "fabric", z5_sofa = "fabric",
    b13_cobble = "stone", b13_ruin = "stone", b13_wall = "stone", b13_carpet = "fabric", b13_grass = "grass", b13_leaf = "leaves", b13_gold = "metal",
    d14_stone = "stone", d14_carve = "stone", d14_path = "stone", d14_leaf = "grass", d14_fall = "water",
    t16_road = "asphalt", t16_pave = "stone", t16_dach = "stone",
  }
  local AIR = {                        -- { Art, je Sekunde, Groesse, Farben, Hoehe }
    [10] = { FEATHER, 12, 0.10, DOWN, 7 },
    [13] = { LEAF, 26, 0.13, { rgb(222, 120, 34), rgb(200, 72, 30), rgb(232, 178, 52), rgb(206, 150, 40) }, 8 },
    [14] = { LEAF, 18, 0.14, { rgb(96, 160, 58), rgb(140, 184, 70), rgb(190, 170, 70) }, 9 },
    [16] = { LEAF, 20, 0.11, { rgb(255, 196, 220), rgb(255, 226, 238), rgb(246, 160, 200) }, 8 },      -- Kirschblueten
  }
  local EDGE, ON_ROAD = 1.18, 0.45     -- ab dieser Querlage rollen die Reifen neben der Fahrbahn; auf ihr liegt nur so viel Loses
  local FLOOD_TOP = 0.74               -- Hochwasser (core/events.lua) ueber der Streckenlinie

  function COVER.mark(slot, name) r3d.tex_ground(slot, CODE[name] or 0) end
  local genTex, loadTex, clear = r3d.gen_tex, r3d.load_tex, r3d.clear
  function r3d.clear(...) COVER.mark(0) return clear(...) end
  function r3d.gen_tex(slot, preset, ...)
    genTex(slot, preset, ...)
    COVER.mark(slot, PRESETS[preset])
  end
  function r3d.load_tex(slot, file, ...)
    local ok = loadTex(slot, file, ...)
    if ok then COVER.mark(slot, FILES[file:match("tex_([%w_]+)%.png$") or ""]) end
    return ok
  end

  local wet = 0
  function COVER.step()
    wet = 0
    if G.WEATHER.on and G.ATMO.level() > 0 then wet = G.WEATHER.state().wet end
  end
  function COVER.air() return AIR[G.trackIdx] end

  function COVER.puddle(sg)
    if not sg or sg.pothole and G.ATMO.fill() < 0.3 then return nil end
    return sg.puddleOf or "water"
  end

  --- Das Hochwasser aus core/events.lua besteht aus beweglichen Modellen, r3d.ground_at sieht es nicht
  local function flood(r, sg)
    local f = G.EVENTS.flood
    if not f or r.route or r.x * f.side <= 0.06 then return nil end
    local i = floor(r.z / G.SEG_LEN) % G.NUM_SEGS + 1
    return i >= f.from and i <= f.to and sg.wy + FLOOD_TOP or nil
  end

  local out = {}
  function COVER.at(r, s, sg)
    if not sg then return nil end
    local code, water = r3d.ground_at(s.x, s.y, s.z)
    out.water = flood(r, sg) or water
    out.name = NAMES[code]
    out.bed = GROUNDS[out.name]
    if not out.bed then return out.water and out or nil end
    out.wet = out.bed.soaked and 1 or (out.bed.cold or sg.inside or (sg.tunnel or 0) > 0) and 0 or wet
    out.much = not r.route and (abs(r.x) > EDGE or r.low) and 1 or ON_ROAD
    return out
  end
  return COVER
end
