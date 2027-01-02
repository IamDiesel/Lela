-- Lola-Kart 3D · Strecke 8: "Schnurrstueble-Weihnacht"
--
-- Rundkurs am Schnurrstueble (erfundene Berghuette) zur blauen Stunde:
--   Start/Ziel auf dem Vorplatz -> zwischen Garage und Huette hindurch -> Gluehwein-Wiese
--   hinter der Huette -> Schnurrstueble-Schanze den Hang hinunter auf die Talstrasse -> Strasse
--   talwaerts -> rechts in die Auffahrt -> Zimtwald-Kehre -> Waldauffahrt mit Laternen
--   -> zurueck auf den Vorplatz.
--
-- Aufbau dieses Moduls (alles strecken-lokal im Namensraum G.J8):
--   1. Konstanten, Kontrollpunkte (Karten-Einheiten) & Gelaende-Hoehenfunktion
--   2. Asset-Verwaltung (Sprites laden/freigeben, eigene 32x32-Texturen)
--   3. Streckenbau G.buildSchnurr3D(): Spline, Gelaende, Fahrbahn, Gebaeude, Wald, Props
--   4. Laufzeit-Deko: Lichter-Funkeln, Kaminrauch, Rentierschlitten, Schneefall, Minimap
--
-- Die Registrierung in G.TRACKS (Name, Texte, Zonen, Hooks) steht in
-- data/track8_schnurrstueble_data.lua.
return function(G)
  local C, R3H = G.C, G.R3H
  local floor, sqrt, sin, cos, abs, min, max = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max
  local clamp = G.clamp

  local J8 = {}
  G.J8 = J8

  ---------------------------------------------------------------------------
  -- 1. Konstanten & Kartengeometrie
  ---------------------------------------------------------------------------
  local S        = 1.5    -- Kartenmassstab: 1 Karten-Einheit = 1.5 Welt-Einheiten
  local NUM_SEGS = 420    -- ~3 Welt-Einheiten pro Segment (wie Strecke 6/7)
  J8.NUM_SEGS = NUM_SEGS

  -- Kontrollpunkte in Karten-Einheiten: { x, z, halbeBreite, zone, festeHoehe? }
  -- Ohne feste Hoehe folgt der Punkt dem Gelaende (J8.baseTerrain).
  local CPS = {
    -- Zone 1: Vorplatz-Start, zwischen Garage (links) und Huette (rechts) nach Norden
    { 150, 196, 7.4, 1 }, { 150, 214, 7.4, 1 }, { 150, 232, 7.0, 1 }, { 148, 252, 6.6, 1 },
    -- Zone 2: Hinter dem Stueble ueber die Gluehwein-Wiese, Rechtsbogen nach Osten
    { 146, 272, 6.6, 2 }, { 138, 292, 6.8, 2 }, { 132, 314, 7.0, 2 }, { 142, 334, 7.2, 2 },
    { 166, 344, 7.2, 2 }, { 194, 340, 7.2, 2 },
    -- Zone 3: Schnurrstueble-Schanze: Anlauf, Schanzentisch, Flug, Landung auf der Talstrasse
    { 216, 330, 7.0, 3 }, { 232, 318, 6.6, 3, 16.6 }, { 244, 308, 6.4, 3, 17.2 },
    { 258, 296, 6.5, 3, 10.5 }, { 270, 282, 6.8, 3, 4.2 }, { 278, 266, 7.0, 3, 0.0 },
    -- Zone 4: Talstrasse talwaerts (Leitplanke zum Bach, Glatteis-S-Kurve, Rentier-Wechsel)
    { 282, 246, 7.0, 4 }, { 284, 222, 7.0, 4 }, { 278, 198, 7.0, 4 }, { 272, 176, 7.0, 4 },
    { 276, 152, 7.0, 4 }, { 284, 130, 7.0, 4 }, { 284, 108, 7.0, 4 },
    -- Zone 5: Abzweig rechts in die Auffahrt (gruenes Schild "Schnurrstueble")
    { 276, 90, 6.6, 5 }, { 258, 80, 6.2, 5 }, { 232, 76, 6.0, 5 }, { 204, 74, 6.0, 5 },
    -- Zone 6: Zimtwald-Kehre (Rodler, Eis im Schatten)
    { 176, 72, 6.0, 6 }, { 148, 68, 6.0, 6 }, { 122, 66, 6.0, 6 }, { 98, 72, 6.2, 6 },
    { 86, 90, 6.4, 6 }, { 92, 110, 6.4, 6 }, { 110, 122, 6.2, 6 }, { 132, 126, 6.0, 6 },
    -- Zone 7: Waldauffahrt mit Laternen und Hochsitz
    { 150, 138, 6.0, 7 }, { 158, 156, 6.0, 7 }, { 156, 174, 6.2, 7 },
    -- Zone 8: Lichter-Zieleinfahrt auf den Vorplatz
    { 152, 186, 6.8, 8 },
  }
  local NCP = #CPS

  -- Talstrasse-Verlauf (x der Strassenmitte je Karten-z) und Grundhoehe des Hangs je z
  local ROAD_X = { {-60, 296}, {0, 290}, {60, 286}, {108, 284}, {130, 284}, {152, 276}, {176, 272},
                   {198, 278}, {222, 284}, {246, 282}, {266, 278}, {300, 276}, {360, 270}, {440, 266}, {520, 262} }
  local HANG_Y = { {-60, 4.0}, {60, 5.5}, {126, 8.5}, {186, 11.4}, {210, 12.0}, {250, 12.6},
                   {290, 14.5}, {330, 16.0}, {520, 16.0} }

  local function lerpTable(tbl, z)
    if z <= tbl[1][1] then return tbl[1][2] end
    for i = 2, #tbl do
      if z <= tbl[i][1] then
        local a, b = tbl[i - 1], tbl[i]
        return a[2] + (b[2] - a[2]) * (z - a[1]) / (b[1] - a[1])
      end
    end
    return tbl[#tbl][2]
  end

  local function smooth01(t)
    t = clamp(t, 0, 1)
    return t * t * (3 - 2 * t)
  end

  -- Ebene Flaechen (Karten-Einheiten) fuer Gebaeude: { x0, z0, x1, z1, y }
  local PADS = {
    { 156, 236, 200, 266, 12.4 },  -- Schnurrstueble
    { 112, 230, 138, 256, 12.0 },  -- Garage
    { 98, 284, 126, 304, 14.2 },   -- Gluehweinstand
    { 62, 306, 96, 334, 16.6 },    -- Maisaess-Huette West
    { 176, 360, 208, 384, 16.6 },  -- Huette Nord
    { 236, 366, 262, 382, 16.4 },  -- Heustadel
    { 310, 196, 336, 222, 5.2 },   -- Nachbarhof jenseits des Bachs
    { 308, 110, 328, 130, 1.0 },   -- Kapelle
  }
  J8.PADS = PADS

  --- Grundgelaende in Karten-Einheiten (ohne Strecken-Einebnung).
  function J8.baseTerrain(mx, mz)
    local xr = lerpTable(ROAD_X, mz)
    local u = xr - mx                       -- Abstand westlich der Talstrasse
    local y
    if u >= 0 then
      y = lerpTable(HANG_Y, mz) * smooth01((u - 13) / 45)
    else
      local ub = -u
      if ub < 12 then y = 0
      elseif ub < 30 then y = -1.6 * smooth01(1 - abs(ub - 22) / 8)   -- Bachbett
      else y = min(46, (ub - 30) * 0.55) end                            -- Gegenhang Ost
    end
    if mx < 95 then y = y + (95 - mx) * 0.40 end                        -- Bergflanke West
    if mz > 372 then y = y + (mz - 372) * 0.50 end                      -- Bergflanke Nord
    for _, p in ipairs(PADS) do
      if mx >= p[1] and mx <= p[3] and mz >= p[2] and mz <= p[4] then return p[5] end
    end
    return y
  end

  -- Abfrage in Welt-Einheiten (wird nach dem Bau durch die eingeebnete Version ersetzt)
  local trackPinned = nil
  local function baseGroundY(wx, wz)
    local h = J8.baseTerrain(wx / S, wz / S)
    if trackPinned then h = trackPinned(wx, wz, h) end
    return h
  end
  J8.groundY = baseGroundY

  --- Vergisst das eingeebnete Gelaende. Es haelt sonst alle Segmente dieser Strecke im Speicher,
  --- auch wenn laengst eine andere gefahren wird. Aufgerufen vor jedem Streckenbau.
  function J8.releaseGround()
    trackPinned, J8.groundY = nil, baseGroundY
  end

  ---------------------------------------------------------------------------
  -- 2. Assets
  ---------------------------------------------------------------------------
  local SPRITE_FILES = {
    pano8       = "sprites/pano_track8.png",
    j8Fir       = "sprites/prop_j8_fir.png",
    j8FirSmall  = "sprites/prop_j8_fir_small.png",
    j8XmasTree  = "sprites/prop_j8_xmastree.png",
    j8Snowman   = "sprites/prop_j8_snowman.png",
    j8Thrower   = "sprites/prop_j8_thrower.png",
    j8Gifts     = "sprites/prop_j8_gifts.png",
    j8Lantern   = "sprites/prop_j8_lantern.png",
    j8Stand     = "sprites/prop_j8_stand.png",
    j8Sleigh    = "sprites/prop_j8_sleigh.png",
    j8CarA      = "sprites/prop_j8_car_a.png",
    j8CarB      = "sprites/prop_j8_car_b.png",
    j8RoadSign  = "sprites/prop_j8_roadsign.png",
    j8InnSign   = "sprites/prop_j8_innsign.png",
    j8Skis      = "sprites/prop_j8_skis.png",
    j8SnowCat   = "sprites/prop_j8_snowcat.png",
    j8Woodpile  = "sprites/prop_j8_woodpile.png",
    j8SnowPile  = "sprites/prop_j8_snowpile.png",
    j8RodelSign = "sprites/prop_j8_rodelsign.png",
    j8Hochsitz  = "sprites/prop_j8_hochsitz.png",
    j8RoofCat   = "sprites/prop_j8_roofcat.png",
    -- Dynamische Hindernisse: Schluessel == ob.kind (Renderer sucht R3H.spr[kind])
    snowball    = "sprites/prop_j8_snowball.png",
    reindeer    = "sprites/prop_j8_reindeer.png",
    rodler      = "sprites/prop_j8_rodler.png",
    j8HutSign   = "sprites/prop_j8_hutsign.png",
    j8Banner    = "sprites/prop_j8_banner.png",
  }

  --- Laedt alle Sprites der Strecke (idempotent).
  function J8.loadAssets()
    local spr = R3H.spr
    if spr.j8Ready then return end
    spr.j8Ready = true
    spr.glider = spr.glider or gfx.load_sprite("sprites/prop_glider.png")
    for key, path in pairs(SPRITE_FILES) do
      spr[key] = gfx.load_sprite(path)
    end
  end

  --- Gibt alle Sprites der Strecke wieder frei (gegen Slot- und PSRAM-Knappheit).
  function J8.unloadAssets()
    local spr = R3H.spr
    if not spr.j8Ready then return end
    spr.j8Ready = false
    for key in pairs(SPRITE_FILES) do
      if spr[key] and gfx.free_sprite then gfx.free_sprite(spr[key]) end
      spr[key] = nil
    end
  end

  -- Texturslots 1..16 (Aliase passend zu R3H.TEX, damit gemeinsame Helfer weiter stimmen)
  local TX = {
    ROAD = 1, SNOW = 2, PATH = 3, WATER = 4, TIMBER = 5, PLASTER = 6, ROOF = 7, FOREST = 8,
    ROCK = 9, SHED = 10, GIFT = 11, DRIFT = 12, WOOD = 13, ICE = 14, TILES = 15, TURBO = 16,
  }
  J8.TX = TX

  local function initTextures()
    if not (r3d and r3d.gen_tex) then return end
    local function tex(slot, file, preset, cA, cB)
      local ok = r3d.load_tex and r3d.load_tex(slot, file)
      if not ok then r3d.gen_tex(slot, preset, cA, cB) end
    end
    tex(TX.ROAD,    "sprites/tex_j8_road.png",    "asphalt",  gfx.rgb(66, 74, 94),    gfx.rgb(84, 92, 112))
    tex(TX.SNOW,    "sprites/tex_j8_snow.png",    "lawn",     gfx.rgb(196, 212, 240), gfx.rgb(176, 192, 228))
    G.PARTS.ground(0, "snow")                                 -- das Gelaende ist einfarbig
    tex(TX.PATH,    "sprites/tex_j8_path.png",    "sand",     gfx.rgb(174, 188, 222), gfx.rgb(150, 162, 198))
    tex(TX.WATER,   "sprites/tex_j8_water.png",   "water",    gfx.rgb(34, 58, 96),    gfx.rgb(90, 120, 170))
    tex(TX.TIMBER,  "sprites/tex_j8_timber.png",  "wood",     gfx.rgb(86, 56, 40),    gfx.rgb(64, 40, 28))
    tex(TX.PLASTER, "sprites/tex_j8_plaster.png", "concrete", gfx.rgb(214, 214, 220), gfx.rgb(196, 196, 204))
    tex(TX.ROOF,    "sprites/tex_j8_roof.png",    "roof",     gfx.rgb(206, 220, 246), gfx.rgb(170, 186, 222))
    tex(TX.FOREST,  "sprites/tex_j8_forest.png",  "hedge",    gfx.rgb(22, 52, 54),    gfx.rgb(34, 80, 74))
    tex(TX.ROCK,    "sprites/tex_j8_rock.png",    "concrete", gfx.rgb(96, 102, 120),  gfx.rgb(206, 218, 242))
    tex(TX.SHED,    "sprites/tex_j8_shed.png",    "wood",     gfx.rgb(206, 208, 214), gfx.rgb(150, 152, 164))
    tex(TX.GIFT,    "sprites/tex_j8_gift.png",    "checker",  gfx.rgb(200, 36, 52),   gfx.rgb(246, 196, 62))
    tex(TX.DRIFT,   "sprites/tex_j8_drift.png",   "water_ripple", gfx.rgb(196, 212, 240), gfx.rgb(240, 246, 255))
    tex(TX.ICE,     "sprites/tex_j8_ice.png",     "ice_tile", gfx.rgb(150, 206, 240), gfx.rgb(210, 236, 252))
    r3d.gen_tex(TX.WOOD,  "wood",  gfx.rgb(176, 124, 72), gfx.rgb(140, 96, 54))
    r3d.gen_tex(TX.TILES, "tiles", gfx.rgb(226, 232, 244), gfx.rgb(196, 206, 226))
    -- Zuckerstangen-Turbo: rot/weisse Chevrons
    r3d.gen_tex(TX.TURBO, "turbo_chevron", gfx.rgb(214, 36, 52), gfx.rgb(255, 236, 236))
    if r3d.set_tex_scroll then
      r3d.set_tex_scroll(TX.WATER, 0.0, 0.30)
      r3d.set_tex_scroll(TX.TURBO, 0.0, 2.50)
    end
    G.LIQUID.set(TX.WATER, "night")
  end

  ---------------------------------------------------------------------------
  -- 3. Streckenbau
  ---------------------------------------------------------------------------
  local function wrapAngle(a)
    while a > math.pi do a = a - 2 * math.pi end
    while a < -math.pi do a = a + 2 * math.pi end
    return a
  end

  local function catmull(p0, p1, p2, p3, t, k)
    local t2, t3 = t * t, t * t * t
    local a, b, c, d = p0[k], p1[k], p2[k], p3[k]
    return 0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3)
  end

  --- Segment-Index (1..NUM_SEGS) fuer eine Kontrollpunkt-Position (1.0 = CP1, 7.5 = zwischen CP7 und CP8).
  local function segAt(cpf)
    return (floor((cpf - 1) / NCP * NUM_SEGS) % NUM_SEGS) + 1
  end
  J8.segAt = segAt

  -- Gebaeude-Helfer ----------------------------------------------------------
  local col = {}
  local function initColors()
    col.snowLit   = gfx.rgb(206, 220, 246)
    col.snowMid   = gfx.rgb(172, 188, 226)
    col.snowShd   = gfx.rgb(128, 146, 196)
    col.snowDeep  = gfx.rgb(96, 112, 168)
    col.bank      = gfx.rgb(226, 236, 252)
    col.bankB     = gfx.rgb(176, 194, 232)
    col.timber    = gfx.rgb(84, 54, 38)
    col.timberDk  = gfx.rgb(58, 36, 26)
    col.plaster   = gfx.rgb(212, 212, 220)
    col.plasterSh = gfx.rgb(172, 174, 190)
    col.shutter   = gfx.rgb(34, 110, 66)
    col.warm      = gfx.rgb(255, 204, 118)
    col.warmHi    = gfx.rgb(255, 236, 178)
    col.steel     = gfx.rgb(150, 160, 178)
    col.steelDk   = gfx.rgb(92, 100, 118)
    col.wood      = gfx.rgb(150, 104, 62)
    col.woodDk    = gfx.rgb(98, 66, 40)
    col.red       = gfx.rgb(206, 40, 52)
    col.green     = gfx.rgb(40, 136, 70)
    col.gold      = gfx.rgb(246, 196, 62)
    col.asphalt   = gfx.rgb(62, 70, 90)
    col.line      = gfx.rgb(226, 232, 244)
    col.water     = gfx.rgb(40, 64, 104)
    col.ice       = gfx.rgb(170, 214, 244)
    col.dark      = gfx.rgb(20, 24, 40)
    col.rock      = gfx.rgb(92, 98, 118)
    col.orange    = gfx.rgb(250, 132, 30)
  end

  --- Satteldach-Haus mit Sockel auf Hoehe y0 (gableAxis "x": First entlang x).
  local function addHouse(x0, z0, x1, z1, y0, wallH, roofH, wallTex, wallCol, wallSh, gableAxis, maxD)
    local TEXR = TX.ROOF
    R3H.addBoxTex(x0, y0 - 2.5, z0, x1, y0 + wallH, z1, wallCol, wallSh, wallCol, col.dark, maxD, 60, 0, 0, wallTex, 0.10)
    local wy, ry, ov = y0 + wallH, y0 + wallH + roofH, 2.4
    if gableAxis == "x" then
      local mz = (z0 + z1) * 0.5
      R3H.addQuadTex(x0-ov,wy,z0-ov, x1+ov,wy,z0-ov, x1+ov,ry,mz, x0-ov,ry,mz, col.snowLit, maxD, 1, TEXR, 3.0, 2.0)
      R3H.addQuadTex(x0-ov,ry,mz, x1+ov,ry,mz, x1+ov,wy,z1+ov, x0-ov,wy,z1+ov, col.snowMid, maxD, 1, TEXR, 3.0, 2.0)
      r3d.add_tri(x0,wy,z0, x0,wy,z1, x0,ry,mz, wallSh, maxD, 1)
      r3d.add_tri(x1,wy,z0, x1,wy,z1, x1,ry,mz, wallSh, maxD, 1)
      -- Dachkante (dunkle Sparren-Unterseite)
      r3d.add_quad(x0-ov,wy-0.6,z0-ov, x1+ov,wy-0.6,z0-ov, x1+ov,wy,z0-ov, x0-ov,wy,z0-ov, col.timberDk, maxD, 1)
      r3d.add_quad(x0-ov,wy-0.6,z1+ov, x1+ov,wy-0.6,z1+ov, x1+ov,wy,z1+ov, x0-ov,wy,z1+ov, col.timberDk, maxD, 1)
    else
      local mx = (x0 + x1) * 0.5
      R3H.addQuadTex(x0-ov,wy,z0-ov, mx,ry,z0-ov, mx,ry,z1+ov, x0-ov,wy,z1+ov, col.snowLit, maxD, 1, TEXR, 2.0, 3.0)
      R3H.addQuadTex(mx,ry,z0-ov, x1+ov,wy,z0-ov, x1+ov,wy,z1+ov, mx,ry,z1+ov, col.snowMid, maxD, 1, TEXR, 2.0, 3.0)
      r3d.add_tri(x0,wy,z0, x1,wy,z0, mx,ry,z0, wallCol, maxD, 1)
      r3d.add_tri(x0,wy,z1, x1,wy,z1, mx,ry,z1, wallCol, maxD, 1)
      r3d.add_quad(x0-ov,wy-0.6,z0-ov, x0-ov,wy-0.6,z1+ov, x0-ov,wy,z1+ov, x0-ov,wy,z0-ov, col.timberDk, maxD, 1)
      r3d.add_quad(x1+ov,wy-0.6,z0-ov, x1+ov,wy-0.6,z1+ov, x1+ov,wy,z1+ov, x1+ov,wy,z0-ov, col.timberDk, maxD, 1)
    end
  end

  --- Rechteck senkrecht an einer Wand (face "s","n","w","e"), leicht vor die Wand gesetzt.
  local function wallQuad(face, cx, cy, cz, w, h, c, off, flags, maxD)
    local hw, hh = w * 0.5, h * 0.5
    off = off or 0.2
    flags = flags or 1
    if face == "s" then
      r3d.add_quad(cx-hw,cy+hh,cz-off, cx+hw,cy+hh,cz-off, cx+hw,cy-hh,cz-off, cx-hw,cy-hh,cz-off, c, maxD, flags)
    elseif face == "n" then
      r3d.add_quad(cx+hw,cy+hh,cz+off, cx-hw,cy+hh,cz+off, cx-hw,cy-hh,cz+off, cx+hw,cy-hh,cz+off, c, maxD, flags)
    elseif face == "w" then
      r3d.add_quad(cx-off,cy+hh,cz+hw, cx-off,cy+hh,cz-hw, cx-off,cy-hh,cz-hw, cx-off,cy-hh,cz+hw, c, maxD, flags)
    else
      r3d.add_quad(cx+off,cy+hh,cz-hw, cx+off,cy+hh,cz+hw, cx+off,cy-hh,cz+hw, cx+off,cy-hh,cz-hw, c, maxD, flags)
    end
  end

  --- Warm erleuchtetes Fenster mit weissem Rahmen, Sprossenkreuz und gruenen Laeden.
  -- Das Glas leuchtet (flags 3 = beidseitig + ohne Nebel), damit es in der Daemmerung strahlt.
  local function litWindow(face, cx, cy, cz, w, h, maxD, shutters)
    maxD = maxD or 170
    local horiz = (face == "s" or face == "n")
    local function at(dx) -- Verschiebung entlang der Wand
      if horiz then return cx + dx, cz end
      return cx, cz + dx
    end
    if shutters ~= false then
      local lx, lz = at(-(w * 0.5 + 0.55))
      local rx, rz = at(w * 0.5 + 0.55)
      wallQuad(face, lx, cy, lz, 1.0, h, col.shutter, 0.30, 1, maxD)
      wallQuad(face, rx, cy, rz, 1.0, h, col.shutter, 0.30, 1, maxD)
    end
    wallQuad(face, cx, cy, cz, w + 0.5, h + 0.5, C.white, 0.30, 1, maxD)
    wallQuad(face, cx, cy, cz, w, h, col.warm, 0.55, 3, maxD)
    wallQuad(face, cx, cy + h * 0.25, cz, w * 0.92, h * 0.40, col.warmHi, 0.75, 3, maxD)
    wallQuad(face, cx, cy, cz, 0.22, h, C.white, 0.90, 1, maxD)
    wallQuad(face, cx, cy, cz, w, 0.22, C.white, 0.90, 1, maxD)
    G.NIGHT.window(cx, cy, cz, face, w, h, "cross")
    local sx, sz = at(0)
    wallQuad(face, sx, cy - h * 0.5 - 0.3, sz, w + 0.8, 0.45, col.snowLit, 1.05, 1, maxD) -- Schnee auf dem Sims
  end

  -- Lichterliste fuer das Funkeln (wird in drawDecorWorld projiziert)
  local lights, smokes = {}, {}
  local function addLight(x, y, z, kind, nx, nz)
    lights[#lights + 1] = { x = x, y = y, z = z, k = kind or 0, nx = nx, nz = nz }
    if (kind or 0) >= 8 then G.NIGHT.lamp(x, y, z, "warm", 2.0, 13) end
  end
  --- Lichterkette zwischen zwei Weltpunkten (durchhaengend), n Birnen.
  local function addGarland(x0, y0, z0, x1, y1, z1, n, sag, nx, nz)
    for i = 0, n do
      local t = i / n
      addLight(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t - sag * sin(math.pi * t), z0 + (z1 - z0) * t, i % 4, nx, nz)
    end
  end

  ---------------------------------------------------------------------------
  -- Abkuerzungen und Rundenevents
  ---------------------------------------------------------------------------
  --   1 Pfote:  RODELSPUR   innen um die Wiesenkurve
  --   2 Pfoten: HOLZSTAPEL  quer durch die Kehre, schmale Rampe genau und mit Schwung treffen
  --   3 Pfoten: EISTEICH    ueber den zugefrorenen Teich, der nur ein paar Karts aushaelt
  --   Mitte:  es schneit, die Bahn wird stellenweise glatt und Schneemaenner stehen im Weg
  --   Finale: der Schlitten fliegt ueber die Strecke und wirft Pakete ab
  local POND_CROSSINGS = 4
  local SNOW_ICE = { { 86, 112 }, { 280, 300 }, { 396, 412 } }   -- Segmente, die beim Schneefall glatt werden

  local function addRoutes(segs)
    local function beside(i, off)
      local s = segs[i]
      return { s.wx + s.rx * off, s.wz + s.rz * off, s.wy }
    end
    J8.sled = G.ROUTES.add({
      name = "Rodelspur", paws = 1, from = 56, to = 96, side = 1, hw = 3.4, walls = true,
      pts = { beside(64, 10.5), beside(71, 13.5), beside(78, 14.0), beside(86, 12.5) },
      winTxt = "WIE AUF SCHIENEN!",
    })
    J8.pond = G.ROUTES.add({
      name = "Eisteich", paws = 3, from = 222, to = 284, side = 1, hw = 4.0, brittle = POND_CROSSINGS, slippery = true, edge = { 230, 250 },
      pts = { { 410, 198, 0.0 }, { 394, 176, 0.0 }, { 372, 154, 0.0 }, { 346, 134, 2.6 }, { 318, 119, 5.8 } },
      boosts = { 234, 254 }, endBoost = 2.0, winTxt = "ES HAT GEHALTEN!", missTxt = "KNACKS! EINGEBROCHEN!", brokenTxt = "KNIRSCH! DER TEICH IST OFFEN!",
    })
    J8.logs = G.ROUTES.add({
      name = "Holzstapel", paws = 2, from = 324, to = 358, side = 1, hw = 3.6, walls = true,
      pts = { { 149, 122, 7.8 }, { 146, 134, 8.6 }, { 147, 148, 8.8 }, { 154, 163, 8.6 } },
      leap = { kick = 336, from = 338, to = 341 }, kickHalf = 0.55, kickTxt = "HOLZ-HOPP!",
      winTxt = "SAUBER UEBER DAS HOLZ!", missTxt = "RUMMS! MITTEN IN DEN HOLZSTAPEL!",
    })
  end

  local function paintRoutes()
    G.ROUTES.paint(J8.sled, { col = col.snowLit, tex = TX.PATH, edge = col.bank, edge2 = col.bankB, wall = { h = 1.3, col = col.snowMid }, skirt = col.snowShd })
    G.ROUTES.paint(J8.logs, { col = col.snowMid, tex = TX.PATH, edge = col.wood, edge2 = col.woodDk, skirt = col.snowShd })
    G.ROUTES.paint(J8.pond, { col = C.white, tex = TX.ICE, edge = col.red, edge2 = C.white, lift = 0.45, turbo = TX.TURBO, skirt = col.snowShd })
    -- Teich: helle Eisflaeche um die Bahn
    do
      local a = J8.pond.segs[floor((J8.pond.edge[1] + J8.pond.edge[2]) / 2)]
      local y, n = a.wy + 0.12, 14
      for k = 0, n - 1 do
        local t0, t1 = k * 2 * math.pi / n, (k + 1) * 2 * math.pi / n
        local r0, r1 = 23 + (k % 3) * 2.2, 23 + ((k + 1) % n % 3) * 2.2
        r3d.add_tri(a.wx, y, a.wz, a.wx + cos(t0) * r0, y, a.wz + sin(t0) * r0, a.wx + cos(t1) * r1, y, a.wz + sin(t1) * r1,
                    (k % 2 == 0) and gfx.rgb(150, 200, 236) or gfx.rgb(166, 212, 244), 230, 1)
      end
    end
    -- Holzstapel quer ueber der Bahn, ein paar Scheite liegen lose davor
    local rt = J8.logs
    for i = rt.leap.from, rt.leap.to do
      local s = rt.segs[i]
      local g = s.wy
      for side = -1, 1 do
        local x, z = s.wx + s.rx * side * 2.7, s.wz + s.rz * side * 2.7
        local along = { tx = s.tx, tz = s.tz, len = 3.1, r = 0.95 }
        G.SHAPES.box("log", along, x - 1.7, g - 0.6, z - 1.1, x + 1.7, g + 1.0, z + 1.1, col.wood, col.woodDk, col.wood, col.dark, 170, 61, 0)
        if side ~= 0 and i % 2 == 1 then
          G.SHAPES.box("log", { tx = s.tx, tz = s.tz, len = 5.6, r = 0.75 }, x - 1.4, g + 1.0, z - 0.9, x + 1.4, g + 2.1, z + 0.9, col.snowLit, col.woodDk, col.wood, col.dark, 170, 61, 0)
        end
      end
    end
  end

  local function planEvents()
    local EV = G.EVENTS
    local function setIce(on)
      for _, rg in ipairs(SNOW_ICE) do
        for i = rg[1], rg[2] do G.segs[i].slippery = on or nil end
      end
    end
    local function snowman(seg, lane)
      EV.stand({ kind = "snowman", seg = seg, lane = lane, h = 4.2, half = 0.30, turnY = seg,
                 hitTxt = "SCHNEEMANN UMARMT!", okTxt = "KNAPP AM SCHNEEMANN VORBEI!" })
    end
    EV.plan({
      mid = {
        say = "Es schneit! Glatte Bahn und Schneemaenner!",
        run = function()
          J8.heavySnow = true
          setIce(true)
          for _, rg in ipairs(SNOW_ICE) do
            for i = rg[1], rg[2], 3 do EV.mark("ice", i, ((i * 7) % 5 - 2) * 0.36, 1.7, i) end
          end
          snowman(52, 0.45); snowman(104, -0.4); snowman(200, 0.35); snowman(292, -0.45); snowman(296, 0.5); snowman(402, 0.0)
        end,
        stop = function()
          setIce(false)
          EV.meshes = {}
          EV.remove("snowman")
        end,
      },
      final = {
        say = "Der Schlitten kommt! Fang die Pakete!",
        sayShort = "Schnee, Schlitten und Pakete!",
        run = function()
          J8.delivery = true
          for k, d in ipairs({ { 40, 0.4 }, { 92, -0.4 }, { 176, 0.0 }, { 214, 0.45 }, { 272, -0.35 }, { 306, 0.3 }, { 366, -0.4 }, { 392, 0.4 } }) do
            EV.drop({ kind = "parcel", seg = d[1], lanes = { d[2], -d[2], 0.0 }, period = 6.5, phase = k * 1.7, warn = 1.5, lie = 4.4, h = 2.4,
                      half = 0.36, prize = "PAKET GEFANGEN! FROHE WEIHNACHTEN!" })
          end
        end,
      },
    })
  end

  function G.buildSchnurr3D()
    G.use3d = true
    G.roadTop = 0.45
    G.SEG_LEN = 480
    G.NUM_SEGS = NUM_SEGS
    G.TRACK_LEN = G.NUM_SEGS * G.SEG_LEN
    if r3d.set_res then r3d.set_res(G.res3dMode) end
    r3d.clear()
    G.M3.applySun(G.TRACKS[G.trackIdx])
    J8.loadAssets()
    initColors()
    initTextures()
    R3H.props = {}
    lights, smokes = {}, {}
    J8.lights, J8.smokes = lights, smokes
    local spr = R3H.spr
    if r3d.set_sky_pano then
      r3d.set_sky_pano(spr.pano8, gfx.rgb(18, 26, 70), gfx.rgb(96, 112, 168), 0.02)
    end

    -----------------------------------------------------------------------
    -- 3a) Spline & Segmente
    -----------------------------------------------------------------------
    local pts = {}
    for i, c in ipairs(CPS) do
      local y = c[5] or J8.baseTerrain(c[1], c[2])
      pts[i] = { c[1] * S, y, c[2] * S, c[3], c[4] }
    end
    local segs = {}
    G.segs = segs
    G.boxRespawn = {}
    G.vacuums = {}
    G.dynObs = {}
    for i = 1, NUM_SEGS do
      local f = ((i - 1) / NUM_SEGS) * NCP
      local idx = floor(f)
      local t = f - idx
      local p0 = pts[((idx - 1) % NCP) + 1]
      local p1 = pts[(idx % NCP) + 1]
      local p2 = pts[((idx + 1) % NCP) + 1]
      local p3 = pts[((idx + 2) % NCP) + 1]
      local wx, wy = catmull(p0, p1, p2, p3, t, 1), catmull(p0, p1, p2, p3, t, 2)
      local wz, hw = catmull(p0, p1, p2, p3, t, 3), catmull(p0, p1, p2, p3, t, 4)
      segs[i] = {
        wx = wx, wy = wy, wz = wz, hw = clamp(hw, 5.6, 7.6),
        tx = 0, ty = 0, tz = 1, rx = 1, rz = 0, yaw = 0, ds = 3.0, dYaw = 0,
        curve = 0, y = wy * 25.0, propL = 0, propR = 0,
        boost = false, boostLane = 0, puddle = false, puddleLane = 0,
        jumpRamp = false, rampLane = 0, glide = false, gap = false, jumpId = nil, launchBoost = false,
        hasBoxes = false, zone = p1[5], tunnel = 0, cpf = f + 1,
        solidGround = true,   -- Gelaende neben der Fahrbahn: kein Plateau-Absturz
      }
    end
    -- Schanze: Flugphase und Schanzentisch als echter Absprung-Keil (Kicker) statt flachem Anlauf.
    -- Muss vor der Tangentenberechnung passieren, weil der Keil die Hoehen aendert.
    do
      local i, iEnd = segAt(13.0), segAt(15.95)
      while true do
        local s = segs[i]
        s.glide = true; s.gap = true; s.jumpId = 1
        if i == iEnd then break end
        i = (i % NUM_SEGS) + 1
      end
      local Kicker = game.load_module("tracks/jump_kicker.lua")
      Kicker.shape(segs, NUM_SEGS, { start = segAt(12.3), lip = segAt(12.98), height = 3.0, fade = 8, jumpId = 1 })
    end
    for i = 1, NUM_SEGS do
      local cur, nxt = segs[i], segs[(i % NUM_SEGS) + 1]
      local dx, dy, dz = nxt.wx - cur.wx, nxt.wy - cur.wy, nxt.wz - cur.wz
      local len = sqrt(dx * dx + dy * dy + dz * dz)
      if len < 0.001 then len = 1.0 end
      cur.ds = len
      cur.tx, cur.ty, cur.tz = dx / len, dy / len, dz / len
      local hLen = sqrt(dx * dx + dz * dz)
      if hLen < 0.001 then hLen = 1.0 end
      cur.rx, cur.rz = dz / hLen, -dx / hLen
      cur.yaw = math.atan(dx, dz)
    end
    for i = 1, NUM_SEGS do
      local dYaw = wrapAngle(segs[(i % NUM_SEGS) + 1].yaw - segs[i].yaw)
      segs[i].dYaw = dYaw
      segs[i].curve = clamp(dYaw * 24.0, -4.4, 4.4)
    end

    -- Streckenmerkmale (Positionen als Kontrollpunkt-Index, s. CPS)
    local function rangeSegs(cpA, cpB, fn)
      local a, b = segAt(cpA), segAt(cpB)
      local i = a
      while true do
        fn(segs[i], i)
        if i == b then break end
        i = (i % NUM_SEGS) + 1
      end
    end
    -- Talstrasse: Leitplanke zum Bach (links bei Fahrt talwaerts)
    rangeSegs(16.4, 24.2, function(s) s.wallL = 1.05; s.isRoad = true end)
    -- Durchfahrt zwischen Garage und Huette
    rangeSegs(3.3, 4.7, function(s) s.wallR = 1.06 end)
    -- Schanze: Anlauf mit Geländer, hier darf man seitlich abstuerzen
    rangeSegs(11.7, 13.0, function(s) s.ramp = true; s.solidGround = false end)
    -- (Flugphase und Absprung-Keil siehe oben, vor der Tangentenberechnung)
    R3H.jumps = {
      [1] = { respawnSeg = segAt(10.6), minSpd = 0.0, landHalfX = 1.30, missTxt = "Daneben! Zurueck auf die Wiese!" },
    }
    -- Glatteis (rutschig)
    rangeSegs(20.0, 21.5, function(s) s.slippery = true end)
    rangeSegs(30.2, 32.3, function(s) s.slippery = true end)
    -- Item-Boxen, Zuckerstangen-Boosts, Schneewehen
    G.boxSegs = {}
    for _, cp in ipairs({ 2.6, 6.0, 9.6, 17.6, 20.8, 23.3, 27.6, 31.4, 36.0, 38.6 }) do
      local si = segAt(cp)
      G.boxSegs[#G.boxSegs + 1] = si
      segs[si].hasBoxes = true
    end
    for _, b in ipairs({ {1.7, 0.0}, {5.4, -0.25}, {10.3, 0.0}, {18.4, 0.25}, {21.8, -0.2},
                         {22.8, 0.0}, {26.6, 0.0}, {34.6, 0.2}, {37.4, -0.2} }) do
      local s = segs[segAt(b[1])]
      s.boost = true; s.boostLane = b[2]
    end
    for _, d in ipairs({ {6.6, 0.35}, {8.5, -0.32}, {19.0, -0.35}, {29.5, 0.30}, {33.0, -0.30}, {38.0, 0.35} }) do
      local s = segs[segAt(d[1])]
      s.puddle = true; s.puddleLane = d[2]
    end

    -- Bewegte Hindernisse (Sprite = R3H.spr[kind], Spruch-Schluessel fuer G.trackQuip)
    local function dyn(kind, cp, amp, spd, phase, low, h, hitTxt, okTxt)
      local si = segAt(cp)
      G.dynObs[#G.dynObs + 1] = {
        kind = kind, seg = si, z = (si - 0.5) * G.SEG_LEN, amp = amp, spd = spd, phase = phase, low = low,
        h = h, hitKey = kind .. "Hit", okKey = kind .. "Ok", hitTxt = hitTxt, okTxt = okTxt, alertedLap = 0,
      }
    end
    dyn("snowball", 7.2, 0.86, 2.30, 0.4, true, 1.15, "Schneeball-Volltreffer!", "Schneeball ausgewichen!")
    dyn("reindeer", 19.6, 0.88, 0.62, 2.1, false, 3.0, "Rentier hat Vorfahrt!", "Am Rentier vorbei!")
    dyn("rodler", 33.6, 0.82, 1.25, 1.0, true, 1.7, "Rodler-Crash!", "Rodler ueberhuepft!")
    dyn("rodler", 36.8, 0.80, 1.55, 3.6, true, 1.7, "Rodler-Crash!", "Rodler ueberhuepft!")
    dyn("snowball", 9.2, 0.80, 2.60, 2.8, true, 1.15, "Schneeball-Volltreffer!", "Schneeball ausgewichen!")

    -- Schattenhoehe unter dem Sprung = Gelaende (Renderer nutzt seg.shadowY)
    for i = 1, NUM_SEGS do
      local s = segs[i]
      if s.gap then s.shadowY = J8.baseTerrain(s.wx / S, s.wz / S) + 0.3 end
    end
    if r3d.set_track_spline then r3d.set_track_spline(segs, G.SEG_LEN) end
    J8.heavySnow, J8.delivery = false, false
    addRoutes(segs)
    planEvents()

    -----------------------------------------------------------------------
    -- 3b) Gelaende: Hoehengitter, nahe der Strecke auf Fahrbahnniveau eingeebnet
    -----------------------------------------------------------------------
    -- Grobe Suche: jedes 2. Segment in einem 3x3-Raumgitter (haelt Tab5-Load unter 3M-Limit)
    local GRID_INV = 1.0 / 56.0
    local nearGrid = {}
    local grounded = {}
    for i = 1, NUM_SEGS, 2 do
      if not segs[i].gap then grounded[#grounded + 1] = segs[i] end
    end
    for _, rt in ipairs(G.ROUTES.list) do          -- auch die Abkuerzungen liegen auf dem Schnee
      for i = rt.from, rt.to, 2 do
        local s = rt.segs[i]
        if s.apart > -2.0 then
          local onPond = rt.edge and i >= rt.edge[1] and i <= rt.edge[2]
          grounded[#grounded + 1] = { wx = s.wx, wz = s.wz, wy = s.wy - (onPond and 0 or 0.7), hw = onPond and 20.0 or s.hw }
        end
      end
    end
    for _, s in ipairs(grounded) do
      do
        local scx = floor(s.wx * GRID_INV) + 512
        local scz = floor(s.wz * GRID_INV) + 512
        for ox = -1, 1 do
          local base = (scx + ox) * 2048
          for oz = -1, 1 do
            local key = base + (scz + oz)
            local cell = nearGrid[key]
            if not cell then
              nearGrid[key] = { s }
            else
              cell[#cell + 1] = s
            end
          end
        end
      end
    end
    local function nearestTrack(wx, wz)
      local cell = nearGrid[(floor(wx * GRID_INV) + 512) * 2048 + (floor(wz * GRID_INV) + 512)]
      if not cell then return 1e9, segs[1] end
      local best, bs = 1e9, segs[1]
      for k = 1, #cell do
        local s = cell[k]
        local dx, dz = wx - s.wx, wz - s.wz
        local d2 = dx * dx + dz * dz
        if d2 < best then best, bs = d2, s end
      end
      return sqrt(best), bs
    end
    trackPinned = function(wx, wz, h)
      local d, s = nearestTrack(wx, wz)
      local r1, r2 = s.hw + 9.0, s.hw + 30.0
      if d >= r2 then return h end
      local tY = s.wy - 0.55
      if s.ramp then tY = J8.baseTerrain(s.wx / S, s.wz / S) end
      local w = smooth01((d - r1) / (r2 - r1))
      local target = (d < r1) and tY or (tY + (h - tY) * w)
      -- Bergseite wird abgegraben, Talseite bleibt (Strasse liegt dann auf einem Damm)
      if h < tY and d > r1 then return min(target, h + (tY - h) * (1 - w)) end
      return target
    end
    -- Gebaeude-Flaechen gewinnen gegen die Strecken-Einebnung
    local nPads = #PADS
    local function finalGround(wx, wz)
      local mx, mz = wx / S, wz / S
      for pi = 1, nPads do
        local p = PADS[pi]
        if mx >= p[1] - 2 and mx <= p[3] + 2 and mz >= p[2] - 2 and mz <= p[4] + 2 then return p[5] end
      end
      return trackPinned(wx, wz, J8.baseTerrain(mx, mz))
    end
    J8.groundY = finalGround

    local GX0, GX1, GZ0, GZ1, CELL = 50 * S, 360 * S, 20 * S, 420 * S, 18.0
    J8.bounds = { GX0, GX1, GZ0, GZ1 }
    local nx = floor((GX1 - GX0) / CELL)
    local nz = floor((GZ1 - GZ0) / CELL)
    local H = {}
    for ix = 0, nx do
      H[ix] = {}
      local wx = GX0 + ix * CELL
      for iz = 0, nz do
        H[ix][iz] = finalGround(wx, GZ0 + iz * CELL)
      end
    end
    -- Hoehe des gezeichneten Gelaendes (zwei Dreiecke je Gitterzelle), fuer Karts neben der Strecke
    local function meshY(wx, wz)
      local u, v = clamp((wx - GX0) / CELL, 0, nx - 0.001), clamp((wz - GZ0) / CELL, 0, nz - 0.001)
      local ix, iz = floor(u), floor(v)
      local fx, fz = u - ix, v - iz
      local h00, h10, h01, h11 = H[ix][iz], H[ix + 1][iz], H[ix][iz + 1], H[ix + 1][iz + 1]
      if fx + fz > 1 then return h11 + (1 - fx) * (h01 - h11) + (1 - fz) * (h10 - h11) end
      return h00 + fx * (h10 - h00) + fz * (h01 - h00)
    end
    -- Mondlicht aus Westen: hellere Westhaenge, bläuliche Schatten
    local Lx, Ly, Lz = -0.55, 0.78, 0.30
    for ix = 0, nx - 1 do
      local x0, x1 = GX0 + ix * CELL, GX0 + (ix + 1) * CELL
      for iz = 0, nz - 1 do
        local z0, z1 = GZ0 + iz * CELL, GZ0 + (iz + 1) * CELL
        local h00, h10, h01, h11 = H[ix][iz], H[ix + 1][iz], H[ix][iz + 1], H[ix + 1][iz + 1]
        local gx = ((h10 - h00) + (h11 - h01)) * 0.5 / CELL
        local gz = ((h01 - h00) + (h11 - h10)) * 0.5 / CELL
        local nl = 1.0 / sqrt(gx * gx + 1 + gz * gz)
        local lit = clamp((-gx * Lx + Ly - gz * Lz) * nl, 0, 1)
        local hAvg = (h00 + h10 + h01 + h11) * 0.25
        local c
        if hAvg < -0.9 then c = col.ice
        elseif lit > 0.86 then c = col.snowLit
        elseif lit > 0.70 then c = col.snowMid
        elseif lit > 0.50 then c = col.snowShd
        else c = col.snowDeep end
        if ((ix + iz) % 2 == 0) and c == col.snowLit then c = gfx.rgb(198, 213, 242) end
        r3d.add_quad(x0, h01, z1, x1, h11, z1, x1, h10, z0, x0, h00, z0, c, 240, 0)
      end
    end

    -- Kulisse rund um das Gelaende (Waldwand + Fels), damit kein Horizont-Loch entsteht
    local function backdrop(xa, za, xb, zb, ox, oz)
      local ya, yb = finalGround(xa, za), finalGround(xb, zb)
      R3H.addQuadTex(xa + ox, ya + 20, za + oz, xb + ox, yb + 20, zb + oz, xb, yb - 1, zb, xa, ya - 1, za,
                     col.dark, 520, 1, TX.FOREST, 3.0, 1.5)
    end
    local step = 72
    for x = GX0, GX1 - step, step do
      backdrop(x, GZ0, x + step, GZ0, 0, -60)
      backdrop(x + step, GZ1, x, GZ1, 0, 60)
    end
    for z = GZ0, GZ1 - step, step do
      backdrop(GX0, z + step, GX0, z, -60, 0)
      backdrop(GX1, z, GX1, z + step, 60, 0)
    end

    local watch = G.VERGE.watch()     -- ab hier merken, was neben der Strecke steht
    -----------------------------------------------------------------------
    -- 3c) Fahrbahn, Schneewaelle, Leitplanke, Schanze, Markierungen
    -----------------------------------------------------------------------
    for i = 1, NUM_SEGS do
      local s0, s1 = segs[i], segs[(i % NUM_SEGS) + 1]
      if not s0.gap then
        local hw0, hw1 = s0.hw, s1.hw
        local y0, y1 = s0.wy + 0.45, s1.wy + 0.45
        local l0x, l0z = s0.wx - s0.rx * hw0, s0.wz - s0.rz * hw0
        local r0x, r0z = s0.wx + s0.rx * hw0, s0.wz + s0.rz * hw0
        local l1x, l1z = s1.wx - s1.rx * hw1, s1.wz - s1.rz * hw1
        local r1x, r1z = s1.wx + s1.rx * hw1, s1.wz + s1.rz * hw1
        local odd = (floor(i / 2) % 2 == 0)

        -- Fahrbahnbelag
        if i <= 3 then
          local cc = (i % 2 == 0) and C.white or C.padDark
          r3d.add_quad(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, cc, 200, 1)
        elseif s0.ramp then
          R3H.addQuadTex(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, col.wood, 200, 1, TX.WOOD, 1.0, 1.0)
        elseif s0.slippery then
          -- Glatteis liegt direkt als Belag (frueher: Fahrbahn + Eis-Viereck ueber 92 % der Breite)
          R3H.addQuadTex(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, col.ice, 200, 1, TX.ICE, 1.0, 1.0)
        elseif s0.isRoad or s0.zone == 4 then
          R3H.addQuadTex(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, col.asphalt, 200, 1, TX.ROAD, 1.0, 1.0)
        else
          R3H.addQuadTex(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, col.snowMid, 200, 1, TX.PATH, 1.0, 1.0)
        end

        -- Raender: Schneewaelle (gestreift fuer Lesbarkeit), Schanze rot/weiss
        local cw = s0.ramp and 0.55 or 0.80
        local chL, chR = 0.85, 0.85
        local cuA, cuB = col.bank, col.bankB
        if s0.ramp then chL, chR, cuA, cuB = 0.45, 0.45, col.red, C.white end
        if s0.wallL and s0.isRoad then chL = 0.18 end
        if s0.isRoad then chR = 0.5 end
        if s0.openL then chL = 0.10 end              -- an Abzweig und Einmuendung kein Wall quer ueber der Bahn
        if s0.openR then chR = 0.10 end
        local cuCol = odd and cuA or cuB
        local lo0x, lo0z = l0x - s0.rx * cw, l0z - s0.rz * cw
        local ro0x, ro0z = r0x + s0.rx * cw, r0z + s0.rz * cw
        local lo1x, lo1z = l1x - s1.rx * cw, l1z - s1.rz * cw
        local ro1x, ro1z = r1x + s1.rx * cw, r1z + s1.rz * cw
        local lCol = (s0.wallL and s0.isRoad) and col.line or cuCol
        r3d.add_quad(lo1x,y1+chL,lo1z, l1x,y1,l1z, l0x,y0,l0z, lo0x,y0+chL,lo0z, lCol, 120, 1)
        r3d.add_quad(r1x,y1,r1z, ro1x,y1+chR,ro1z, ro0x,y0+chR,ro0z, r0x,y0,r0z, cuCol, 120, 1)

        -- Boeschungen: Fahrbahnrand bis zum Gelaende (verhindert schwebende Strasse)
        if (i % 2 == 1) then
          local s2 = segs[((i + 1) % NUM_SEGS) + 1]
          for side = -1, 1, 2 do
            local ex0, ez0 = s0.wx + s0.rx * side * (hw0 + cw), s0.wz + s0.rz * side * (hw0 + cw)
            local ex1, ez1 = s2.wx + s2.rx * side * (s2.hw + cw), s2.wz + s2.rz * side * (s2.hw + cw)
            local g0 = finalGround(ex0 + s0.rx * side * 4, ez0 + s0.rz * side * 4)
            local g1 = finalGround(ex1 + s2.rx * side * 4, ez1 + s2.rz * side * 4)
            local top0, top1 = y0 + 0.3, s2.wy + 0.75
            local open = side < 0 and (s0.openL or s2.openL) or side > 0 and (s0.openR or s2.openR)
            if open then top0, top1 = y0 - 0.08, s2.wy + (y0 - s0.wy) - 0.08 end          -- hier rollt man hinueber
            if (top0 - g0) > 0.9 or (top1 - g1) > 0.9 then
              local cc = s0.ramp and col.woodDk or col.snowShd
              r3d.add_quad(ex1, top1, ez1, ex0, top0, ez0, ex0 + s0.rx*side*4, g0 - 0.4, ez0 + s0.rz*side*4,
                           ex1 + s2.rx*side*4, g1 - 0.4, ez1 + s2.rz*side*4, cc, 170, 1)
            end
          end
        end

        -- Mittellinie auf der Auffahrt (dezente Spur) – Talstrasse hat sie in der Textur
        if (not s0.isRoad) and (not s0.ramp) and i > 4 and (i % 4 == 0) then
          local dw = 0.22
          r3d.add_quad(s1.wx-s1.rx*dw,y1+0.13,s1.wz-s1.rz*dw, s1.wx+s1.rx*dw,y1+0.13,s1.wz+s1.rz*dw,
                       s0.wx+s0.rx*dw,y0+0.13,s0.wz+s0.rz*dw, s0.wx-s0.rx*dw,y0+0.13,s0.wz-s0.rz*dw, col.snowShd, 90, 1)
        end

        -- Leitplanke an der Talstrasse (Bachseite) mit Leitpfosten
        if s0.wallL and s0.isRoad then
          local gx0, gz0 = l0x - s0.rx * 1.6, l0z - s0.rz * 1.6
          local gx1, gz1 = l1x - s1.rx * 1.6, l1z - s1.rz * 1.6
          r3d.add_quad(gx1, y1 + 1.5, gz1, gx0, y0 + 1.5, gz0, gx0, y0 + 0.8, gz0, gx1, y1 + 0.8, gz1, col.steel, 150, 1)
          if i % 6 == 0 then
            r3d.add_box(gx0 - 0.2, y0 - 0.6, gz0 - 0.2, gx0 + 0.2, y0 + 1.4, gz0 + 0.2, col.steelDk, col.steelDk, col.steelDk, col.steelDk, 120, 60, 0)
          end
        end
        if s0.isRoad and (i % 10 == 5) then
          -- Leitpfosten (weiss mit schwarzem Band + orangem Reflektor) am Westrand
          local px, pz = r0x + s0.rx * 2.2, r0z + s0.rz * 2.2
          r3d.add_box(px - 0.25, y0 - 0.4, pz - 0.25, px + 0.25, y0 + 2.2, pz + 0.25, C.white, C.white, C.white, col.dark, 110, 60, 0)
          r3d.add_box(px - 0.27, y0 + 1.5, pz - 0.27, px + 0.27, y0 + 1.9, pz + 0.27, col.dark, col.dark, col.dark, col.dark, 110, 60, 0)
          addLight(px, y0 + 1.7, pz, 9)
        end

        -- Schanze: Holzgeruest unter dem Anlauf + Gelaender
        if s0.ramp and (i % 3 == 0) then
          local g = finalGround(s0.wx, s0.wz)
          for side = -1, 1, 2 do
            local px, pz = s0.wx + s0.rx * side * (hw0 - 0.6), s0.wz + s0.rz * side * (hw0 - 0.6)
            r3d.add_box(px - 0.45, g - 1, pz - 0.45, px + 0.45, y0 - 0.1, pz + 0.45, col.woodDk, col.wood, col.wood, col.woodDk, 170, 60, 0)
            r3d.add_box(px - 0.15, y0, pz - 0.15, px + 0.15, y0 + 1.6, pz + 0.15, col.red, col.red, col.red, col.red, 140, 60, 0)
          end
          r3d.add_quad(l0x, y0 - 0.2, l0z, r0x, y0 - 0.2, r0z, s0.wx + s0.rx * hw0, g, s0.wz + s0.rz * hw0,
                       s0.wx - s0.rx * hw0, g, s0.wz - s0.rz * hw0, col.woodDk, 170, 1)
        end

        -- Zuckerstangen-Boost / Schneewehe
        if s0.boost or s0.launchBoost or s0.puddle then
          local ln = s0.boost and s0.boostLane or (s0.puddle and s0.puddleLane or 0.0)
          local half = s0.launchBoost and 0.72 or 0.36
          local pL, pR = ln - half, ln + half
          local m0lx, m0lz = s0.wx + s0.rx * (pL * hw0), s0.wz + s0.rz * (pL * hw0)
          local m0rx, m0rz = s0.wx + s0.rx * (pR * hw0), s0.wz + s0.rz * (pR * hw0)
          local m1lx, m1lz = s1.wx + s1.rx * (pL * hw1), s1.wz + s1.rz * (pL * hw1)
          local m1rx, m1rz = s1.wx + s1.rx * (pR * hw1), s1.wz + s1.rz * (pR * hw1)
          if s0.puddle and G.SHAPES.puddle(s0, s1, ln, y0 - s0.wy, 165, { col = gfx.rgb(244, 248, 255), heap = 1.5 }) then
          elseif s0.puddle then
            R3H.addQuadTex(m1lx,y1+0.18,m1lz, m1rx,y1+0.18,m1rz, m0rx,y0+0.18,m0rz, m0lx,y0+0.18,m0lz, C.white, 165, 1, TX.DRIFT, 1.0, 1.0)
          else
            R3H.addQuadTex(m1lx,y1+0.16,m1lz, m1rx,y1+0.16,m1rz, m0rx,y0+0.16,m0rz, m0lx,y0+0.16,m0lz, C.white, 175, 3, TX.TURBO, 1.0, 1.0)
          end
        end

        -- Schneestangen (orange/schwarz) aussen an engen Kurven, wie an Alpenstrassen
        if (i % 4 == 0) and abs(s0.dYaw) > 0.045 and not s0.ramp then
          local side = (s0.dYaw > 0) and -1 or 1
          local px = s0.wx + s0.rx * (side * (hw0 + 2.0))
          local pz = s0.wz + s0.rz * (side * (hw0 + 2.0))
          r3d.add_box(px - 0.18, y0 - 0.5, pz - 0.18, px + 0.18, y0 + 3.4, pz + 0.18, col.orange, col.orange, col.orange, col.dark, 130, 60, 2)
          r3d.add_box(px - 0.20, y0 + 1.4, pz - 0.20, px + 0.20, y0 + 2.1, pz + 0.20, col.dark, col.dark, col.dark, col.dark, 120, 60, 0)
        end
      end
    end

    -----------------------------------------------------------------------
    -- 3d) Gebaeude
    -----------------------------------------------------------------------
    local function W(mx, mz) return mx * S, mz * S end

    -- Schnurrstueble: weisser Sockel, dunkles Holz-OG, flaches Schneedach (First entlang x)
    do
      local x0, z0 = W(160, 240)
      local x1, z1 = W(196, 262)
      local y0 = 12.4
      R3H.addBoxTex(x0, y0 - 3, z0, x1, y0 + 3.5, z1, col.plaster, col.plasterSh, col.plaster, col.dark, 260, 60, 0, 0, TX.PLASTER, 0.10)
      addHouse(x0 - 0.4, z0 - 0.4, x1 + 0.4, z1 + 0.4, y0 + 6.0, 6.5, 5.5, TX.TIMBER, col.timber, col.timberDk, "x", 280)
      -- Kamin mit Rauch
      local cx, cz = W(186, 254)
      r3d.add_box(cx - 1.4, y0 + 14, cz - 1.4, cx + 1.4, y0 + 20.5, cz + 1.4, col.snowLit, col.plasterSh, col.plaster, col.dark, 240, 61, 0)
      smokes[#smokes + 1] = { x = cx, y = y0 + 20.8, z = cz }
      -- Front (Sueden, zum Vorplatz): Fenster EG + OG, Tuer, Schild
      local fz = z0 - 0.4
      for _, fx in ipairs({ 166, 184, 192 }) do
        local wx = fx * S
        litWindow("s", wx, y0 + 2.6, fz, 3.4, 2.8, 170)
        litWindow("s", wx, y0 + 9.0, fz - 0.4, 3.2, 2.6, 170)
      end
      -- Haustuer (Holz) mit warmem Oberlicht und Adventskranz
      wallQuad("s", 175 * S, y0 + 2.2, fz, 3.0, 4.6, col.timberDk, 0.25, 1, 160)
      wallQuad("s", 175 * S, y0 + 3.7, fz, 2.0, 1.0, col.warm, 0.32, 3, 160)
      wallQuad("s", 175 * S, y0 + 2.0, fz, 1.4, 1.4, col.green, 0.34, 1, 140)
      wallQuad("s", 175 * S, y0 + 2.0, fz, 0.6, 0.6, col.red, 0.38, 3, 140)
      addLight(175 * S, y0 + 5.0, fz - 0.6, 8, 0, -1)
      -- Westseite (zur Strecke): Fenster
      for _, fzm in ipairs({ 246, 256 }) do
        litWindow("w", x0, y0 + 2.6, fzm * S, 3.4, 2.8, 170)
        litWindow("w", x0 - 0.4, y0 + 9.0, fzm * S, 3.2, 2.6, 170)
      end
      -- Ostseite (zur Strasse) ebenfalls beleuchtet
      for _, fzm in ipairs({ 246, 256 }) do
        litWindow("e", x1, y0 + 2.6, fzm * S, 3.4, 2.8, 190)
      end
      -- Schriftzug SCHNURRSTUEBLE am Obergeschoss (Billboard knapp vor der Front)
      R3H.addProp(spr.j8HutSign, 172 * S, y0 + 10.0, fz - 0.9, 2.8, 220, false)
      -- Aussentreppe vorne links bis zum OG-Podest
      for k = 0, 7 do
        local sx0 = x0 + 1.0 + k * 1.3
        r3d.add_box(sx0, y0 - 0.5, z0 - 4.6, sx0 + 1.3, y0 + 0.75 * (k + 1), z0 - 0.6, col.timberDk, col.snowShd, col.timber, col.dark, 200, 61, 0)
        r3d.add_quad(sx0, y0 + 0.75 * (k + 1) + 0.12, z0 - 4.6, sx0 + 1.3, y0 + 0.75 * (k + 1) + 0.12, z0 - 4.6,
                     sx0 + 1.3, y0 + 0.75 * (k + 1) + 0.12, z0 - 0.6, sx0, y0 + 0.75 * (k + 1) + 0.12, z0 - 0.6, col.snowLit, 160, 1)
      end
      r3d.add_box(x0 + 11.4, y0 + 5.6, z0 - 4.6, x0 + 20, y0 + 6.2, z0 - 0.6, col.snowLit, col.timberDk, col.timber, col.dark, 200, 61, 0)
      r3d.add_box(x0 + 1.0, y0 + 7.4, z0 - 4.8, x0 + 20, y0 + 7.8, z0 - 4.5, col.timberDk, col.timberDk, col.timberDk, col.dark, 170, 61, 0)
      -- Lampen neben der OG-Tuer, Fahnen-Wimpel-Lichterkette ueber die Front
      addLight(x0 + 16, y0 + 9.6, z0 - 0.8, 8, 0, -1)
      addLight(x1 - 3, y0 + 9.6, z0 - 0.8, 8, 0, -1)
      addGarland(x0 + 20, y0 + 11.4, z0 - 1.2, x1 - 1, y0 + 11.4, z0 - 1.2, 12, 1.0, 0, -1)
      addGarland(x0 - 2.6, y0 + 12.2, z0 - 2.6, x1 + 2.6, y0 + 12.2, z0 - 2.6, 18, 0.4, 0, -1)
      addGarland(x0 - 2.6, y0 + 12.2, z1 + 2.6, x0 - 2.6, y0 + 12.2, z0 - 2.6, 10, 0.4, -1, 0)
      R3H.addProp(spr.j8InnSign, x0 - 2.2, y0 + 6.5, z0 + 2.0, 4.0, 150, false)
      R3H.addProp(spr.j8RoofCat, x0 + 10, y0 + 15.8, (z0 + z1) * 0.5 - 2, 2.6, 140, false)
      R3H.addProp(spr.j8Skis, x0 - 1.6, y0, z0 + 12, 4.2, 110, false)
      R3H.addProp(spr.j8Woodpile, x1 + 3.0, y0, z0 + 8, 4.0, 130, false)
    end

    -- Garage (weiss, Flachdach mit Schnee, Tor zur Strecke)
    do
      local x0, z0 = W(118, 236)
      local x1, z1 = W(134, 252)
      local y0 = 12.0
      R3H.addBoxTex(x0, y0 - 3, z0, x1, y0 + 6.5, z1, col.snowLit, col.plasterSh, col.plaster, col.dark, 220, 61, 0, TX.ROOF, TX.SHED, 0.10)
      R3H.addBoxTex(x0 - 1, y0 + 6.5, z0 - 1, x1 + 1, y0 + 7.6, z1 + 1, col.snowLit, col.bankB, col.bankB, col.dark, 220, 61, 0, TX.ROOF, 0, 0.10)
      -- Zwei Holztore zur Strecke, darueber ein Tannenzweig
      local gz = (z0 + z1) * 0.5
      wallQuad("e", x1, y0 + 2.6, gz - 3.4, 6.0, 5.6, col.timber, 0.2, 1, 170)
      wallQuad("e", x1, y0 + 2.6, gz + 3.4, 6.0, 5.6, col.timber, 0.2, 1, 170)
      for k = 0, 3 do
        wallQuad("e", x1, y0 + 0.6 + k * 1.3, gz, 13.0, 0.18, col.timberDk, 0.28, 1, 140)
      end
      wallQuad("e", x1, y0 + 6.0, gz, 3.0, 0.9, col.green, 0.3, 1, 150)
      addGarland(x1 + 0.4, y0 + 7.0, z0, x1 + 0.4, y0 + 7.0, z1, 10, 0.6, 1, 0)
    end

    -- Weitere verschneite Holzhuetten (mit warmen Fenstern) und Heustadel
    local function cabin(mx0, mz0, mx1, mz1, y0, axis, lit, face)
      local x0, z0 = W(mx0, mz0)
      local x1, z1 = W(mx1, mz1)
      addHouse(x0, z0, x1, z1, y0, 6.0, 5.0, TX.TIMBER, col.timber, col.timberDk, axis, 300)
      if lit then
        local cx, cz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
        if face == "e" then litWindow("e", x1, y0 + 3.0, cz, 3.0, 2.6, 230)
        elseif face == "w" then litWindow("w", x0, y0 + 3.0, cz, 3.0, 2.6, 230)
        elseif face == "n" then litWindow("n", cx, y0 + 3.0, z1, 3.0, 2.6, 230)
        else litWindow("s", cx, y0 + 3.0, z0, 3.0, 2.6, 230) end
        r3d.add_box(x1 - 4, y0 + 8, cz - 1, x1 - 2, y0 + 12, cz + 1, col.snowLit, col.rock, col.rock, col.dark, 260, 61, 0)
        smokes[#smokes + 1] = { x = x1 - 3, y = y0 + 12.2, z = cz }
      end
    end
    cabin(66, 310, 92, 330, 16.6, "z", true, "e")       -- Maisaess West an der Wiese
    cabin(180, 364, 204, 380, 16.6, "x", true, "s")     -- Huette Nord hinter der Wiese
    cabin(240, 368, 260, 380, 16.4, "x", false, "s")    -- Heustadel oberhalb der Schanze
    cabin(312, 198, 334, 220, 5.2, "z", true, "w")      -- Nachbarhof jenseits des Bachs

    -- Kapelle (weiss, kleiner Turm) am Gegenhang
    do
      local x0, z0 = W(310, 112)
      local x1, z1 = W(326, 128)
      addHouse(x0, z0, x1, z1, 1.0, 7.5, 5.0, TX.PLASTER, col.plaster, col.plasterSh, "z", 320)
      local tx, tz = x0 + 2, (z0 + z1) * 0.5
      r3d.add_box(tx - 2.2, 1, tz - 2.2, tx + 2.2, 17, tz + 2.2, col.plaster, col.plasterSh, col.plaster, col.dark, 320, 60, 0)
      r3d.add_tri(tx - 2.6, 17, tz - 2.6, tx + 2.6, 17, tz - 2.6, tx, 23, tz, col.timberDk, 320, 1)
      r3d.add_tri(tx + 2.6, 17, tz - 2.6, tx + 2.6, 17, tz + 2.6, tx, 23, tz, col.timber, 320, 1)
      r3d.add_tri(tx + 2.6, 17, tz + 2.6, tx - 2.6, 17, tz + 2.6, tx, 23, tz, col.timberDk, 320, 1)
      r3d.add_tri(tx - 2.6, 17, tz + 2.6, tx - 2.6, 17, tz - 2.6, tx, 23, tz, col.timber, 320, 1)
      litWindow("w", x0, 6.0, (z0 + z1) * 0.5 + 3, 2.2, 3.4, 300, false)
      addLight(tx, 14.5, tz - 2.4, 8)
    end

    paintRoutes()

    -- Bach mit Eisschollen-Textur entlang der Talstrasse
    for mz = -40, 500, 30 do
      local xa = (lerpTable(ROAD_X, mz) + 18) * S
      local xb = (lerpTable(ROAD_X, mz + 30) + 18) * S
      local za, zb = mz * S, (mz + 30) * S
      R3H.addQuadTex(xa, -1.3, zb, xb + 12, -1.3, zb, xa + 12, -1.3, za, xa, -1.3, za, col.water, 220, 1, TX.WATER, 1.0, 2.0)
    end
    -- Talstrasse ausserhalb der Runde (nordwaerts bergauf und talwaerts)
    local function roadPiece(mzA, mzB)
      local xa, xb = lerpTable(ROAD_X, mzA) * S, lerpTable(ROAD_X, mzB) * S
      local za, zb = mzA * S, mzB * S
      R3H.addQuadTex(xa - 7, 0.45, za, xa + 7, 0.45, za, xb + 7, 0.45, zb, xb - 7, 0.45, zb, col.asphalt, 240, 1, TX.ROAD, 1.0, 2.0)
    end
    for mz = 272, 412, 20 do roadPiece(mz, mz + 20) end
    for mz = -40, 80, 20 do roadPiece(mz, mz + 20) end

    -----------------------------------------------------------------------
    -- 3e) Props: Weihnachten, Wiese, Wald, Strasse
    -----------------------------------------------------------------------
    local function prop(sp, mx, mz, h, maxD, flip, yOff)
      if not sp then return end
      local wx, wz = W(mx, mz)
      R3H.addProp(sp, wx, finalGround(wx, wz) + (yOff or 0), wz, h, maxD or 150, flip and true or false)
    end
    --- Prop neben der Strecke: cp-Position, Seite (-1 links / 1 rechts), Abstand ab Fahrbahnrand.
    local function sideProp(sp, cp, side, off, h, maxD, flip)
      if not sp then return end
      local s = segs[segAt(cp)]
      local wx = s.wx + s.rx * side * (s.hw + off)
      local wz = s.wz + s.rz * side * (s.hw + off)
      R3H.addProp(sp, wx, finalGround(wx, wz), wz, h, maxD or 150, flip and true or false)
      return wx, wz
    end

    -- Vorplatz: Christbaum, Geschenke, Schneemann-Familie, Schnee-Lola, Autos
    prop(spr.j8XmasTree, 128, 212, 16.0, 220)
    do
      local tx, tz = W(128, 212)
      local ty = finalGround(tx, tz)
      for k = 0, 14 do
        local a = k * 0.9
        local rr = 1.2 + 4.6 * (1 - k / 14)
        addLight(tx + cos(a) * rr, ty + 3 + k * 0.85, tz + sin(a) * rr, k % 4)
      end
    end
    prop(spr.j8Gifts, 134, 205, 3.4, 140)
    prop(spr.j8Gifts, 120, 220, 3.0, 140, true)
    prop(spr.j8Snowman, 122, 192, 5.2, 150)
    prop(spr.j8Snowman, 114, 199, 3.8, 140, true)
    prop(spr.j8SnowCat, 136, 182, 4.6, 140)
    prop(spr.j8CarA, 170, 226, 4.6, 170)
    prop(spr.j8CarB, 186, 224, 4.6, 170, true)
    -- Riesen-Geschenke als Kulisse am Vorplatz (Geometrie)
    for _, g in ipairs({ { 104, 206, 5, 4.0 }, { 110, 186, 4, 3.0 }, { 172, 206, 4.5, 3.6 } }) do
      local gx, gz = W(g[1], g[2])
      local gy = finalGround(gx, gz)
      local hs = g[3]
      R3H.addBoxTex(gx - hs, gy - 0.5, gz - hs, gx + hs, gy + g[4] * 2, gz + hs, col.red, col.red, col.red, col.dark, 200, 61, 0, TX.GIFT, TX.GIFT, 0.12)
      r3d.add_box(gx - 1.2, gy + g[4] * 2, gz - 1.2, gx + 1.2, gy + g[4] * 2 + 1.6, gz + 1.2, col.gold, col.gold, col.gold, col.gold, 180, 61, 0)
    end

    -- Wiese hinter der Huette: Gluehweinstand, Schneeball-Schneemann, Laternen
    prop(spr.j8Stand, 112, 294, 8.5, 200)
    do
      local sx, sz = W(112, 294)
      local sy = finalGround(sx, sz)
      G.NIGHT.stall(sx, sy, sz, 8.5)
      addGarland(sx - 5.5, sy + 5.6, sz, sx + 5.5, sy + 5.6, sz, 8, 0.3, 1, 0)
    end
    prop(spr.j8Thrower, 118, 318, 5.6, 160)
    prop(spr.j8Thrower, 120, 344, 5.0, 160, true)
    prop(spr.j8Snowman, 162, 356, 5.0, 160, true)
    prop(spr.j8Gifts, 176, 354, 3.0, 140)
    prop(spr.j8Skis, 104, 302, 4.0, 120)

    -- Laternen entlang der Strecke (warmes Licht)
    for _, l in ipairs({ {1.4, 1}, {1.4, -1}, {5.6, -1}, {8.2, 1}, {26.5, 1}, {28.5, -1},
                         {35.5, 1}, {35.5, -1}, {36.6, 1}, {36.6, -1}, {37.7, 1}, {37.7, -1}, {38.8, 1}, {38.8, -1} }) do
      local wx, wz = sideProp(spr.j8Lantern, l[1], l[2], 2.6, 5.4, 170)
      if wx then addLight(wx, finalGround(wx, wz) + 4.6, wz, 8) end
    end

    -- Strassen-Deko: gruenes Wegweiser-Schild, Rodelschild, Schneehaufen, Hochsitz
    sideProp(spr.j8RoadSign, 23.6, 1, 3.4, 5.6, 200)
    sideProp(spr.j8RodelSign, 27.4, 1, 2.6, 4.6, 150)
    sideProp(spr.j8RodelSign, 35.0, -1, 2.6, 4.6, 150, true)
    for _, sp in ipairs({ 17.4, 19.2, 21.2, 22.4 }) do sideProp(spr.j8SnowPile, sp, 1, 2.8, 3.2, 150) end
    prop(spr.j8Hochsitz, 190, 150, 11.0, 220)
    prop(spr.j8Snowman, 296, 236, 4.6, 160)   -- Schneemann am Bach als Gruss an die Strasse

    -- Wald: Tannen auf freien Flaechen (Abstand zu Strecke & Gebaeuden), deterministisch
    local rnd = 12345
    local function rand()
      rnd = (rnd * 1103515245 + 12345) % 2147483648
      return rnd / 2147483648
    end
    local function nearBuilding(mx, mz)
      for _, p in ipairs(PADS) do
        if mx > p[1] - 8 and mx < p[3] + 8 and mz > p[2] - 8 and mz < p[4] + 8 then return true end
      end
      if mx > 96 and mx < 196 and mz > 176 and mz < 230 then return true end   -- Vorplatz
      if mx > 96 and mx < 200 and mz > 280 and mz < 362 then return true end   -- offene Wiese
      return false
    end
    local firCount = 0
    local FOREST = {
      -- { mx0, mz0, mx1, mz1, Abstand, Dichte }
      { 168, 84, 262, 228, 15, 0.78 },  -- Zimtwald zwischen Auffahrt und Talstrasse
      { 96, 80, 140, 116, 13, 0.70 },   -- in der Kehre
      { 40, 20, 270, 60, 16, 0.70 },    -- suedlich der Auffahrt
      { 50, 60, 84, 180, 16, 0.70 },    -- westlich der Kehre
      { 98, 130, 142, 176, 16, 0.55 },  -- zwischen Kehre und Vorplatz
      { 306, 20, 356, 410, 16, 0.80 },  -- Gegenhang ueber dem Bach
      { 50, 190, 96, 300, 18, 0.55 },   -- Westhang
      { 90, 370, 270, 418, 18, 0.65 },  -- Nordhang ueber der Wiese
      { 206, 232, 258, 290, 15, 0.55 }, -- Hang unter der Schanze (lichter)
      { 250, 300, 300, 418, 17, 0.45 }, -- noerdlich der Landung
    }
    for _, fa in ipairs(FOREST) do
      local stepM = fa[5]
      for mx = fa[1], fa[3], stepM do
        for mz = fa[2], fa[4], stepM do
          local jx = mx + (rand() - 0.5) * stepM * 0.8
          local jz = mz + (rand() - 0.5) * stepM * 0.8
          if rand() < fa[6] and firCount < 165 and not nearBuilding(jx, jz) then
            local wx, wz = W(jx, jz)
            local d, s = nearestTrack(wx, wz)
            local rRoad = abs(lerpTable(ROAD_X, jz) - jx)
            if d > s.hw + 7 and rRoad > 16 then
              local big = rand()
              local sp = (big < 0.25) and spr.j8FirSmall or spr.j8Fir
              local h = (big < 0.25) and (7 + rand() * 3) or (11 + rand() * 6)
              R3H.addProp(sp, wx, finalGround(wx, wz), wz, h, 175, rand() < 0.5)
              firCount = firCount + 1
            end
          end
        end
      end
    end
    J8.firCount = firCount

    -----------------------------------------------------------------------
    -- 3f) Start-/Zielbogen mit Banner
    -----------------------------------------------------------------------
    do
      local s0 = segs[2]
      local y0 = s0.wy + 0.45
      local hw = s0.hw + 1.4
      local lx, lz = s0.wx - s0.rx * hw, s0.wz - s0.rz * hw
      local rx, rz = s0.wx + s0.rx * hw, s0.wz + s0.rz * hw
      local top = y0 + 10.5
      r3d.add_box(lx - 0.7, y0 - 1, lz - 0.7, lx + 0.7, top, lz + 0.7, col.wood, col.woodDk, col.wood, col.dark, 220, 61, 0)
      r3d.add_box(rx - 0.7, y0 - 1, rz - 0.7, rx + 0.7, top, rz + 0.7, col.wood, col.woodDk, col.wood, col.dark, 220, 61, 0)
      -- Banner als Billboard mittig unter dem Querbalken
      R3H.addProp(spr.j8Banner, (lx + rx) * 0.5, top - 4.2, (lz + rz) * 0.5, 4.2, 240, false)
      -- Tannengirlande mit Lichtern ueber dem Banner
      r3d.add_box(min(lx, rx) - 0.9, top, min(lz, rz) - 0.9, max(lx, rx) + 0.9, top + 1.0, max(lz, rz) + 0.9,
                  col.snowLit, gfx.rgb(30, 80, 70), gfx.rgb(30, 80, 70), col.dark, 220, 61, 0)
      addGarland(lx, top + 1.1, lz, rx, top + 1.1, rz, 14, 0.0)
      addGarland(lx, top - 3.8, lz, rx, top - 3.8, rz, 14, 1.2)
    end

    -- Tiefschnee neben der Strecke darf befahren werden, ausser an Leitplanke und Schanze
    watch.stop()
    G.VERGE.build(segs, {
      from = 1, to = NUM_SEGS, solids = watch.solids, ground = meshY, curbH = 0.8,
      use = function(s, _, side) return not s.ramp and not (side < 0 and s.wallL) end,
      inside = function(x, z) return x > GX0 + 12 and x < GX1 - 12 and z > GZ0 + 12 and z < GZ1 - 12 end,
    })

    -----------------------------------------------------------------------
    -- 3g) Minimap & Abschluss
    -----------------------------------------------------------------------
    local mnx, mxx, mnz, mxz = 1e9, -1e9, 1e9, -1e9
    for i = 1, NUM_SEGS do
      local s = segs[i]
      mnx, mxx = min(mnx, s.wx), max(mxx, s.wx)
      mnz, mxz = min(mnz, s.wz), max(mxz, s.wz)
    end
    local sc = min(64 / (mxx - mnx), 58 / (mxz - mnz))
    local ox = 554 + (68 - (mxx - mnx) * sc) * 0.5
    local oy = 75 - (62 - (mxz - mnz) * sc) * 0.5
    J8.mapXf = function(wx, wz) return ox + (wx - mnx) * sc, oy - (wz - mnz) * sc end
    local mapPts = {}
    G.mapPts = mapPts
    for i = 1, NUM_SEGS do
      local x, y = J8.mapXf(segs[i].wx, segs[i].wz)
      mapPts[i] = { x = x, y = y }
    end
    if r3d.set_fog then r3d.set_fog(46.0, 0.42, 132) end
    if r3d.finalize then r3d.finalize() end
    J8.snowSeed = {}
    for k = 1, 64 do
      J8.snowSeed[k] = { x = rand() * 640, y = rand() * 332, s = 0.5 + rand(), w = rand() * 6.28 }
    end
  end

  ---------------------------------------------------------------------------
  -- 4. Laufzeit-Deko
  ---------------------------------------------------------------------------
  local LIGHT_COLS = nil
  local function lightCols()
    if not LIGHT_COLS then
      LIGHT_COLS = {
        [0] = gfx.rgb(255, 228, 150), gfx.rgb(255, 96, 104), gfx.rgb(120, 216, 255), gfx.rgb(140, 255, 150),
        [8] = gfx.rgb(255, 196, 110), [9] = gfx.rgb(255, 150, 40),
      }
    end
    return LIGHT_COLS
  end

  --- Weltbezogene Deko nach r3d.render(): Lichter-Funkeln, Kaminrauch, Rentierschlitten.
  function J8.drawDecorWorld(now)
    local camX, camY, camZ = G.cam3dX or 0, G.cam3dY or 0, G.cam3dZ or 0
    local cFx, cFz = sin(G.cam3dYaw or 0), cos(G.cam3dYaw or 0)
    local cols = lightCols()
    local white = C.white
    local tick = floor(now * 2.5)
    local drawn = 0
    for i, L in ipairs(J8.lights or {}) do
      local dx, dz = L.x - camX, L.z - camZ
      local fwd = dx * cFx + dz * cFz
      if fwd > 1.0 and (dx * dx + dz * dz) < 7200 then
        if not L.nx or (-dx * L.nx - dz * L.nz) > 0 then
          local vis, sx, sy, scl = r3d.project(L.x, L.y, L.z, false)
          if vis and scl > 1.5 then
            local on = (L.k >= 8) or (((i + tick) % 5) ~= 0)
            if on then
              local c = cols[L.k] or cols[0]
              local r = clamp(floor(scl * 0.07), 1, 4)
              if L.k >= 8 then r = r + 1 end
              gfx.circle(floor(sx), floor(sy), r, c)
              if r >= 2 then gfx.circle(floor(sx), floor(sy), max(1, r - 1), white) end
              drawn = drawn + 1
              if drawn > 70 then break end
            end
          end
        end
      end
    end
    -- Kaminrauch: aufsteigende, verwehte Woelkchen
    local smokeCol = gfx.rgb(150, 162, 196)
    for _, sm in ipairs(J8.smokes or {}) do
      local dx, dz = sm.x - camX, sm.z - camZ
      if (dx * cFx + dz * cFz) > 2.0 and (dx * dx + dz * dz) < 32000 then
        for k = 0, 4 do
          local t = (now * 0.35 + k * 0.2) % 1.0
          local vis, sx, sy, scl = r3d.project(sm.x + t * 3.5 + sin(now + k) * 0.6, sm.y + t * 9.0, sm.z + t * 1.5, false)
          if vis and scl > 1 then
            gfx.circle(floor(sx), floor(sy), clamp(floor(scl * (0.10 + t * 0.16)), 1, 9), smokeCol)
          end
        end
      end
    end
    -- Rentierschlitten zieht weite Kreise ueber dem Tal
    local sl = R3H.spr.j8Sleigh
    local pl = G.MP.localPlayer()
    if G.M3.has("sleigh") then sl = nil end          -- als 3D-Gespann, siehe J8.pushMeshes
    if sl and J8.delivery and pl then
      -- Finale: er fliegt dicht vor dem eigenen Kart ueber die Strecke und wirft Pakete ab
      local ahead = pl.z + (24 + sin(now * 0.5) * 7) * G.SEG_LEN
      local x, y, z = G.evalTrack3D(ahead, sin(now * 0.8) * 0.5)
      r3d.sprite(sl, x, max(y, G.cam3dY - 6) + 15 + sin(now * 1.9), z, 8.5, sin(now * 1.7) * 5, sin(now * 0.8 + 1.57) < 0)
    elseif sl and J8.bounds then
      local b = J8.bounds
      local cx, cz = (b[1] + b[2]) * 0.5, (b[3] + b[4]) * 0.5
      local a = now * 0.11
      local wx, wz = cx + cos(a) * 230, cz + sin(a) * 300
      local wy = 62 + sin(now * 0.9) * 4
      local dx, dz = wx - camX, wz - camZ
      if (dx * cFx + dz * cFz) > 5 then
        local _, sx0 = r3d.project(wx, wy, wz, false)
        local _, sx1 = r3d.project(wx - sin(a) * 4, wy, wz + cos(a) * 4, false)
        r3d.sprite(sl, wx, wy, wz, 7.5, sin(now * 1.7) * 4, (sx1 or 0) < (sx0 or 0))
      end
    end
  end

  --- 3D-Modelle vor r3d.render(): der Rentierschlitten kreist ueber dem Tal, im Finale fliegt er vorneweg.
  function J8.pushMeshes(now, near)
    if not G.M3.has("sleigh") then return end
    local pl, b = G.MP.localPlayer(), J8.bounds
    local x, y, z, yaw, size
    if J8.delivery and pl then
      local ahead = pl.z + (24 + sin(now * 0.5) * 7) * G.SEG_LEN
      local px, py, pz, tx, _, tz, rx, rz = G.evalTrack3D(ahead, sin(now * 0.8) * 0.5)
      local side = cos(now * 0.8) * 0.5
      x, y, z, size = px, max(py, (G.cam3dY or 0) - 6) + 15 + sin(now * 1.9), pz, 5.0
      yaw = math.atan(tx + rx * side, tz + rz * side)
    elseif b then
      local a = now * 0.11
      x, y, z, size = (b[1] + b[2]) * 0.5 + cos(a) * 230, 62 + sin(now * 0.9) * 4, (b[3] + b[4]) * 0.5 + sin(a) * 300, 5.5
      yaw = math.atan(-sin(a) * 230, cos(a) * 300)
    end
    if not x or not near(x, y, z, 260) then return end
    local fx, fz, rx, rz = sin(yaw), cos(yaw), cos(yaw), -sin(yaw)
    r3d.mesh(G.M3.id.sleigh, x, y, z, yaw, size, sin(now * 1.7) * 0.08, sin(now * 1.3) * 0.06)
    for k, side in ipairs({ -1, 1 }) do
      local ahead = size * 1.9
      r3d.mesh(G.M3.id.reindeer, x + fx * ahead + rx * side * size * 0.32, y + abs(sin(now * 6 + k * 1.6)) * size * 0.12,
               z + fz * ahead + rz * side * size * 0.32, yaw, size * 1.1, sin(now * 6 + k * 1.6) * 0.14)
    end
  end

  --- Bildschirm-Deko vor dem HUD: sanfter Schneefall mit Kamera-Parallaxe.
  function J8.drawDecorScreen(now)
    local seeds = J8.snowSeed
    if not seeds or G.ATMO.level() > 0 then return end      -- sonst schneit es schon richtig (render/atmosphere.lua)
    local W, H = G.W or 640, G.H or 332
    local yawShift = (G.cam3dYaw or 0) * 260
    local cA, cB = C.white, gfx.rgb(196, 214, 246)
    for layer = 1, J8.heavySnow and 2 or 1 do      -- Schneegestoeber: zweite, schnellere Lage
      for k, f in ipairs(seeds) do
        local spd = (22 + f.s * 30) * (1 + (layer - 1) * 2.2)
        local y = (f.y + now * spd + layer * 71) % H
        local x = (f.x + sin(now * 0.8 + f.w) * 10 - yawShift * f.s + (layer - 1) * (now * 60 + 133)) % W
        gfx.circle(floor(x), floor(y), (f.s > 1.2) and 2 or 1, (k % 3 == 0) and cB or cA)
      end
    end
  end

  --- Minimap-Hintergrund: Talstrasse, Bach, Huette, Wiese.
  function J8.drawMinimapDecor()
    if not J8.mapXf then return end
    local road, water = gfx.rgb(96, 104, 126), gfx.rgb(70, 120, 200)
    local px, py
    for mz = 40, 420, 20 do
      local x, y = J8.mapXf(lerpTable(ROAD_X, mz) * S, mz * S)
      local wx, wy = J8.mapXf((lerpTable(ROAD_X, mz) + 22) * S, mz * S)
      if px then gfx.line(floor(px), floor(py), floor(x), floor(y), road) end
      gfx.rect(floor(wx), floor(wy), 1, 3, water)
      px, py = x, y
    end
    local hx, hy = J8.mapXf(160 * S, 262 * S)
    local hx1, hy1 = J8.mapXf(196 * S, 240 * S)
    gfx.rect(floor(hx), floor(hy), max(2, floor(hx1 - hx)), max(2, floor(hy1 - hy)), C.amber)
    local tx, ty = J8.mapXf(128 * S, 212 * S)
    gfx.circle(floor(tx), floor(ty), 2, C.green)
  end
end
