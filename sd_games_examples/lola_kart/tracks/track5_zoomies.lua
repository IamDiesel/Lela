-- Lola-Kart 3D · Strecke 5: "Wohnzimmer-Zoomies" (Neuaufbau nach echtem Grundriss)
--
-- Massstab: 80 Welt-Einheiten = 1 m. Raum 4,02 m x 4,20 m -> x 0..320 (West->Ost), z 0..336
-- (Balkon/Sued -> Flur/Nord), Decke 2,50 m (y 200) mit Dachschraege ueber der TV-Wand.
--
-- Moebel (Grundriss + Fotos):
--   West:  2 Billy-Regale (+ schmales), davor rotes L-Sofa mit Recamiere unter dem Fenster
--   Nord:  Esstisch mit zwei Stuehlen, runder Beistelltisch, Kratzbaum in der NW-Ecke,
--          Katzen-Wandstufe, Tuer zum Flur
--   Ost:   Standlautsprecher, Kommode (Tablet + Gemaelde), TV-Bank (Plattenspieler, AV-Receiver,
--          Center), Wand-TV, Subwoofer, Standlautsprecher, hohes Regal mit Pflanzen
--   Sued:  Balkontuer + Fenster (Fensterbild wie bisher), Heizkoerper, Fussmatte
--   Mitte: Kelim-Teppich, Snowboard-Deckenlampe, Spielzeug
--
-- Route (8 Zonen, mehrere Ebenen), Start/Ziel auf der TV-Bank:
--   1 Buegelbrett-Rampe auf die TV-Bank, ueber den Plattenspieler, Absprung vor der Kommode
--   -> 2 unter dem Esstisch durch -> 3 Kurve um den Kratzbaum -> 4 Tunnel unter dem L-Sofa
--   -> 5 Holzbrett-Rampe auf den Esstisch -> 6 ueber den Tisch -> 7 Buecher-Kicker, Sprung auf den
--   Kratzbaum und weiter aufs Sofa -> 8 Sofa, Recamiere am Fenster, Kissen-Rutsche.
--
-- Spruenge sind echte Rampenspruenge (seg.ballistic): die Flugbahn ist eine Wurfparabel, die an der
-- Absprungkante mit der Rampensteigung beginnt (kein Gleiter, kein Trampolin-Effekt).
--
-- Registriert sich ueber die generischen Track-Hooks in G.TRACKS[5] (build, Assets, Minimap).
return function(G)
  local C, R3H = G.C, G.R3H
  local floor, sqrt, sin, cos, abs, min, max = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max
  local clamp = G.clamp

  local Z5 = {}
  G.Z5 = Z5

  ---------------------------------------------------------------------------
  -- 1. Raum & Route
  ---------------------------------------------------------------------------
  local ROOM_W, ROOM_D, CEIL = 320.0, 336.0, 200.0
  local SLOPE_X, SLOPE_Y = 252.0, 172.0   -- Dachschraege: ab x=252 faellt die Decke bis 172 an der Ostwand
  local NUM_SEGS = 480

  -- Hoehen der Ebenen (y = Oberflaeche)
  local Y_TABLE, Y_SOFA, Y_TREE = 60.0, 36.0, 94.0

  local Y_BENCH, Y_VINYL = 42.0, 47.6

  -- Kontrollpunkte { x, y, z, halbeBreite, zone, Belag [, Marke] }
  -- Belag: "floor" Boden, "rug" Teppich, "tunnel" unter dem Sofa, "ramp" Holzbrett, "board" Buegelbrett,
  --        "table" Tischplatte, "bench" TV-Bank, "vinyl" Plattenspieler, "kick" Buecher-Kicker/Absprung,
  --        "tree" Kratzbaum-Liegemulde, "sofa" Polster, "slide" Kissen-Rutsche, "air" Flugphase
  --        (Hoehe wird als Wurfparabel berechnet, der Wert hier ist nur ein Platzhalter).
  -- Marken benennen Punkte, an denen Streckenelemente haengen (siehe setupFeatures).
  local CPS = {
    -- Zone 1: TV-Bank mit Plattenspieler (Start/Ziel), Absprung vor der Kommode
    { 293, Y_BENCH, 137, 5.5, 1, "bench", "start" }, { 297, Y_BENCH, 145.5, 5.5, 1, "bench" },
    { 297, Y_VINYL, 153, 5.5, 1, "vinyl", "vinyl" }, { 297, Y_VINYL, 166, 5.5, 1, "vinyl" },
    { 296, Y_BENCH, 173.5, 5.5, 1, "bench" }, { 289, Y_BENCH + 0.8, 183, 5.5, 1, "kick", "lip3" },
    { 272, 30, 201, 5.6, 1, "air" }, { 254, 14, 216, 5.8, 2, "air" },
    -- Zone 2: Landung, dann unter dem Esstisch nach Westen
    { 236, 0, 231, 6.0, 2, "floor", "land3" }, { 216, 0, 254, 6.0, 2, "floor" },
    { 192, 0, 268, 6.0, 2, "floor" }, { 160, 0, 274, 6.0, 2, "floor", "underTable" },
    { 128, 0, 276, 6.0, 2, "floor" }, { 102, 0, 276, 6.0, 2, "floor" },
    -- Zone 3: Kurve um den Kratzbaum (NW-Ecke) nach Sueden
    { 78, 0, 272, 6.0, 3, "floor", "treeCorner" }, { 64, 0, 252, 6.0, 3, "floor" }, { 62, 0, 224, 6.0, 3, "floor" },
    -- Zone 4: Tunnel unter dem L-Sofa: Sueden, dann unter der Recamiere nach Osten
    { 63, 0, 194, 5.8, 4, "tunnel", "tunnel" }, { 64, 0, 150, 5.8, 4, "tunnel" }, { 64, 0, 106, 5.8, 4, "tunnel" },
    { 66, 0, 64, 5.8, 4, "tunnel" }, { 84, 0, 40, 5.8, 4, "tunnel" }, { 120, 0, 34, 5.8, 4, "tunnel" },
    { 156, 0, 34, 5.8, 4, "tunnel" }, { 188, 0, 40, 6.0, 4, "floor" },
    -- Zone 5: Kurve nach Norden, Holzbrett-Rampe (gerade) bis exakt auf die Tischkante
    { 204, 0, 62, 6.0, 5, "rug", "rugCurve" }, { 190, 0, 84, 6.0, 5, "rug" }, { 168, 0, 100, 6.0, 5, "rug" },
    { 166, 20.1, 131, 6.0, 5, "ramp", "plank" }, { 165.5, 40.2, 161.5, 6.0, 5, "ramp" },
    { 165, Y_TABLE + 0.4, 192, 6.0, 5, "ramp" }, { 165, Y_TABLE, 210, 6.0, 5, "table" },
    -- Zone 6: Esstisch-Skyway nach Norden, Linksbogen zum Buecher-Kicker an der Tischkante
    { 166, Y_TABLE, 240, 6.0, 6, "table", "table" }, { 166, Y_TABLE, 270, 6.0, 6, "table" },
    { 160, Y_TABLE, 297, 6.0, 6, "table" }, { 148, Y_TABLE, 311, 6.0, 6, "table" },
    -- Zone 7: Sprung auf den Kratzbaum, Absprung aufs Sofa
    { 136, Y_TABLE + 10, 316, 6.0, 7, "kick", "lip1" }, { 100, 90, 315, 6.0, 7, "air" }, { 64, 96, 306, 6.0, 7, "air" },
    { 41, Y_TREE, 298, 6.0, 7, "tree", "land1" }, { 30, Y_TREE, 284, 6.0, 7, "tree", "lip2" },
    { 41, 80, 248, 6.0, 7, "air" }, { 58, 58, 207, 6.0, 7, "air" },
    -- Zone 8: Rotes L-Sofa nach Sueden, Recamiere am Fenster, Kissen-Rutsche
    { 74, Y_SOFA, 170, 6.0, 8, "sofa", "land2" }, { 74, Y_SOFA, 134, 6.0, 8, "sofa" }, { 74, Y_SOFA, 98, 6.0, 8, "sofa" },
    { 78, Y_SOFA, 62, 6.0, 8, "sofa" }, { 98, Y_SOFA, 42, 6.0, 8, "sofa", "chaise" }, { 130, Y_SOFA, 40, 6.0, 8, "sofa" },
    { 160, Y_SOFA, 40, 6.0, 8, "sofa" }, { 176, Y_SOFA, 40, 6.0, 8, "sofa" },
    { 196, 27, 40, 6.0, 8, "slide", "slide" }, { 216, 18, 41, 6.2, 8, "slide" }, { 234, 9, 44, 6.4, 8, "slide" },
    { 247, 2, 54, 6.6, 8, "slide" }, { 252, 0, 67, 6.4, 8, "floor" },
    -- Zone 1 (Anfang): Buegelbrett-Rampe vom Teppich auf die TV-Bank
    { 254, 0, 80, 6.0, 1, "rug", "board" }, { 264.5, 14.07, 97, 6.0, 1, "board" },
    { 275, 28.13, 114, 6.0, 1, "board" }, { 285.5, Y_BENCH + 0.2, 131, 6.0, 1, "board" },
  }
  local NCP = #CPS

  -- Rampenspruenge: Absprung-/Landemarke, Zusatzsteigung (Abstoss), Mindesttempo, Texte.
  -- Flug: erst Wurfparabel, nach `deploy` Welteinheiten (~0,4 s) oeffnet der Gleitschirm und die
  -- Bahn wird flacher (`glide` = Kruemmung der Gleitphase relativ zur Wurfphase).
  -- Wegweiser: Luftballon-Spur links/rechts der Bahn, Ballon-Ringe an Bahnanteil `at`
  -- ("turbo" = Durchflug gibt Turbo; "item" = Ring um drei schraeg zur Ideallinie gestellte Item-Boxen).
  Z5.JUMPS = {
    { lip = "lip1", land = "land1", extraSlope = 0.20, minSpd = 0.50, landHalfX = 1.30, respawn = "table",
      deploy = 6.0, glide = 0.35,
      rings = { { at = 0.36, kind = "turbo", lane = 0.0 }, { at = 0.70, kind = "turbo", lane = 0.0 } },
      launchTxt = "BUECHER-KICKER! AB AUF DEN KRATZBAUM!", missTxt = "Zu kurz gesprungen! Zurueck auf den Tisch!" },
    { lip = "lip2", land = "land2", extraSlope = 0.25, minSpd = 0.0, landHalfX = 1.30, respawn = "lip2",
      deploy = 6.0, glide = 0.35,
      rings = { { at = 0.28, kind = "turbo", lane = 0.0 }, { at = 0.62, kind = "item", lane = 0.0 } },
      launchTxt = "KRATZBAUM-ABSPRUNG AUFS SOFA!", missTxt = "Daneben! Nochmal vom Kratzbaum!" },
    { lip = "lip3", land = "land3", extraSlope = 0.10, minSpd = 0.0, landHalfX = 2.60, respawn = "lip3",
      deploy = 6.0, glide = 0.35,
      rings = { { at = 0.50, kind = "turbo", lane = 0.0 } },
      launchTxt = "VERBOTENER TV-BANK-ABSPRUNG!", missTxt = "Huch! Nochmal von der TV-Bank!" },
  }

  -- Kontrollpunkt-Parameter (0-basiert) je Segment. Die Segmente liegen nach Bogenlaenge gleichmaessig
  -- auf der Strecke (gleiche Weltgeschwindigkeit ueberall), siehe computeSegParams().
  local segF = {}

  --- Segment fuer eine Kontrollpunkt-Position (1.0 = CP1, 7.5 = zwischen CP7 und CP8).
  local function segAt(cpf)
    local f0 = (cpf - 1) % NCP
    local best, bestD = 1, math.huge
    for i = 1, NUM_SEGS do
      local d = abs(segF[i] - f0)
      d = min(d, NCP - d)
      if d < bestD then best, bestD = i, d end
    end
    return best
  end
  Z5.segAt = segAt

  --- Index des Kontrollpunkts mit der Marke `tag` (Fehler, wenn sie fehlt).
  local CP_TAGS = {}
  for i, cp in ipairs(CPS) do
    if cp[7] then CP_TAGS[cp[7]] = i end
  end
  local function cpIdx(tag)
    return CP_TAGS[tag] or error("Strecke 5: Marke fehlt: " .. tostring(tag))
  end
  --- Segment an einer Marke, optional um `off` Kontrollpunkte verschoben (z. B. 0.5 = halber Abschnitt).
  local function segAtTag(tag, off)
    return segAt(cpIdx(tag) + (off or 0))
  end
  Z5.segAtTag = segAtTag

  ---------------------------------------------------------------------------
  -- 2. Assets
  ---------------------------------------------------------------------------
  local SPRITE_FILES = {
    z5Window     = "sprites/prop_z5_window.png",       -- Fensterbild, an der Fensterbank beschnitten
    carafe       = "sprites/prop_carafe.png",
    z5Guitar     = "sprites/prop_z5_guitar.png",
    z5FloorLamp  = "sprites/prop_z5_floorlamp.png",
    z5SnakePlant = "sprites/prop_z5_snakeplant.png",
    z5RubberPlant = "sprites/prop_z5_rubberplant.png",
    z5Climber    = "sprites/prop_z5_climber.png",
    z5ToyBasket  = "sprites/prop_z5_toybasket.png",
    z5BeadMaze   = "sprites/prop_z5_beadmaze.png",
    z5Plush      = "sprites/prop_z5_plush.png",
    z5BalloonR   = "sprites/prop_z5_balloon_r.png",     -- Flug-Wegweiser
    z5BalloonB   = "sprites/prop_z5_balloon_b.png",
    z5BalloonY   = "sprites/prop_z5_balloon_y.png",
    z5RingTurbo  = "sprites/prop_z5_ring_turbo.png",
    z5RingItem   = "sprites/prop_z5_ring_item.png",
  }

  function Z5.loadAssets()
    local spr = R3H.spr
    if spr.z5Ready then return end
    spr.z5Ready = true
    spr.glider = spr.glider or gfx.load_sprite("sprites/prop_glider.png")
    for key, path in pairs(SPRITE_FILES) do spr[key] = gfx.load_sprite(path) end
    if not G.sprRoboVac then G.sprRoboVac = gfx.load_sprite("sprites/robo_vac.png") end
  end

  function Z5.unloadAssets()
    local spr = R3H.spr
    if not spr.z5Ready then return end
    spr.z5Ready = false
    for key in pairs(SPRITE_FILES) do
      if spr[key] and gfx.free_sprite then gfx.free_sprite(spr[key]) end
      spr[key] = nil
    end
  end

  local TX = { FLOOR = 1, RUG = 2, SISAL = 3, FUR = 4, WOOD = 5, SOFA = 6, BOOKS = 7, PLANK = 8,
               OAK = 9, TURBO = 16 }
  Z5.TX = TX

  local function initTextures()
    if not (r3d and r3d.gen_tex) then return end
    local function tex(slot, file, preset, cA, cB)
      if not (r3d.load_tex and r3d.load_tex(slot, file)) then r3d.gen_tex(slot, preset, cA, cB) end
    end
    tex(TX.FLOOR, "sprites/tex_z5_floor.png", "parquet", gfx.rgb(206, 170, 124), gfx.rgb(188, 152, 108))
    tex(TX.RUG,   "sprites/tex_z5_rug.png",   "rug",     gfx.rgb(132, 146, 168), gfx.rgb(70, 168, 170))
    tex(TX.SISAL, "sprites/tex_z5_sisal.png", "wood",    gfx.rgb(214, 188, 140), gfx.rgb(170, 144, 100))
    tex(TX.FUR,   "sprites/tex_z5_fur.png",   "sand",    gfx.rgb(150, 152, 158), gfx.rgb(200, 202, 208))
    tex(TX.SOFA,  "sprites/tex_z5_sofa.png",  "sofa",    gfx.rgb(176, 30, 40),   gfx.rgb(140, 20, 28))
    r3d.gen_tex(TX.WOOD,  "wood",      gfx.rgb(214, 182, 136), gfx.rgb(190, 156, 108))
    tex(TX.BOOKS, "sprites/tex_z5_books.png", "bookshelf", gfx.rgb(238, 242, 248), gfx.rgb(180, 190, 206))
    r3d.gen_tex(TX.PLANK, "wood",      gfx.rgb(176, 126, 74),  gfx.rgb(142, 98, 56))
    r3d.gen_tex(TX.OAK,   "wood",      gfx.rgb(226, 196, 150), gfx.rgb(204, 172, 126))
    r3d.gen_tex(TX.TURBO, "turbo_chevron", gfx.rgb(249, 115, 22), gfx.rgb(250, 204, 21))
    if r3d.set_tex_scroll then r3d.set_tex_scroll(TX.TURBO, 0.0, 2.5) end
  end

  ---------------------------------------------------------------------------
  -- 3. Geometrie-Helfer
  ---------------------------------------------------------------------------
  local col = {}
  local function initColors()
    col.wall     = gfx.rgb(238, 237, 234)
    col.wallSh   = gfx.rgb(222, 222, 224)
    col.ceil     = gfx.rgb(246, 247, 250)
    col.white    = gfx.rgb(244, 246, 248)
    col.whiteSh  = gfx.rgb(214, 218, 226)
    col.whiteDk  = gfx.rgb(190, 196, 206)
    col.black    = gfx.rgb(34, 36, 42)
    col.blackSd  = gfx.rgb(50, 54, 62)
    col.grille   = gfx.rgb(62, 66, 76)
    col.grey     = gfx.rgb(92, 98, 110)
    col.red      = gfx.rgb(186, 30, 40)
    col.redSd    = gfx.rgb(146, 20, 30)
    col.redDk    = gfx.rgb(96, 14, 22)
    col.oak      = gfx.rgb(220, 188, 142)
    col.oakSd    = gfx.rgb(184, 148, 102)
    col.plank    = gfx.rgb(176, 126, 74)
    col.plankSd  = gfx.rgb(128, 88, 50)
    col.frost    = gfx.rgb(202, 214, 220)
    col.tape     = gfx.rgb(56, 140, 220)
    col.screen   = gfx.rgb(24, 30, 42)
    col.fur      = gfx.rgb(150, 152, 158)
    col.sisal    = gfx.rgb(214, 188, 140)
    col.glass    = gfx.rgb(176, 206, 226)
    col.blanket  = gfx.rgb(232, 224, 206)
    col.blanketB = gfx.rgb(214, 206, 188)
    col.cover    = gfx.rgb(170, 206, 232)
    col.coverB   = gfx.rgb(236, 244, 250)
    col.hall     = gfx.rgb(150, 142, 132)
    col.vinyl    = gfx.rgb(22, 22, 26)
  end

  --- Quader (Kurzform): Deckel, Seiten (X), Seiten (Z), Boden.
  local function box(x0, y0, z0, x1, y1, z1, cT, cX, cZ, cB, maxD, mask)
    r3d.add_box(x0, y0, z0, x1, y1, z1, cT, cX, cZ, cB or col.black, maxD or 0, mask or 61, 0)
  end

  --- Achteckiges Prisma (runde Objekte: Kratzbaum-Mulde, Beistelltisch, Napf).
  local function octPrism(cx, cz, r, y0, y1, cTop, cSide, texTop, texSide, maxD)
    local px, pz = {}, {}
    for k = 0, 7 do
      local a = (k + 0.5) * math.pi / 4
      px[k], pz[k] = cx + cos(a) * r, cz + sin(a) * r
    end
    for k = 0, 7 do
      local n = (k + 1) % 8
      R3H.addQuadTex(px[k], y1, pz[k], px[n], y1, pz[n], px[n], y0, pz[n], px[k], y0, pz[k], cSide, maxD, 1, texSide, 1.0, 1.0)
      if texTop and texTop > 0 then
        r3d.add_tri(cx, y1, cz, px[k], y1, pz[k], px[n], y1, pz[n], cTop, maxD, 1, texTop,
                    0.5, 0.5, 0.5 + (px[k] - cx) / (2 * r), 0.5 + (pz[k] - cz) / (2 * r),
                    0.5 + (px[n] - cx) / (2 * r), 0.5 + (pz[n] - cz) / (2 * r))
      else
        r3d.add_tri(cx, y1, cz, px[k], y1, pz[k], px[n], y1, pz[n], cTop, maxD, 1)
      end
    end
  end

  --- Senkrechtes Rechteck an einer Wand; face "w"/"e"/"n"/"s" = Blickrichtung der Flaeche.
  local panel
  --- Grosse Wandflaeche in Kacheln (<= 112 Einheiten) zerlegen: gute Sortierung von vorn nach hinten,
  --- ohne unnoetig viele Dreiecke.
  local function wallTiles(face, a0, a1, y0, y1, d, c)
    local na = math.max(1, math.ceil((a1 - a0) / 112))
    local ny = math.max(1, math.ceil((y1 - y0) / 112))
    for ia = 0, na - 1 do
      for iy = 0, ny - 1 do
        panel(face, a0 + (a1 - a0) * ia / na, a0 + (a1 - a0) * (ia + 1) / na,
              y0 + (y1 - y0) * iy / ny, y0 + (y1 - y0) * (iy + 1) / ny, d, c, 1, 0)
      end
    end
  end

  panel = function(face, a0, a1, y0, y1, d, c, flags, maxD)
    flags = flags or 1
    if face == "w" then      -- Flaeche bei x = d, zeigt nach Westen (-x); a = z
      r3d.add_quad(d, y1, a1, d, y1, a0, d, y0, a0, d, y0, a1, c, maxD or 0, flags)
    elseif face == "e" then  -- bei x = d, zeigt nach Osten; a = z
      r3d.add_quad(d, y1, a0, d, y1, a1, d, y0, a1, d, y0, a0, c, maxD or 0, flags)
    elseif face == "s" then  -- bei z = d, zeigt nach Sueden; a = x
      r3d.add_quad(a0, y1, d, a1, y1, d, a1, y0, d, a0, y0, d, c, maxD or 0, flags)
    else                     -- "n": bei z = d, zeigt nach Norden; a = x
      r3d.add_quad(a1, y1, d, a0, y1, d, a0, y0, d, a1, y0, d, c, maxD or 0, flags)
    end
  end

  ---------------------------------------------------------------------------
  -- 4. Streckenbau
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

  -- Belaege, auf denen die Hoehe linear zwischen den Kontrollpunkten verlaeuft (gerade Bretter/Keile)
  local LINEAR = { ramp = true, board = true, kick = true, vinyl = true }
  -- Rampen, die ihre eigene Fahrbahnflaeche zeichnen (Holzbrett, Buegelbrett, Buecher-Kicker)
  local RAMP_SURF = { ramp = true, board = true, kick = true }
  -- Belaege, die auf konstanter Moebelhoehe liegen (keine Spline-Wellen)
  local LEVEL = { table = true, sofa = true, tree = true, bench = true, vinyl = true }
  local FLAT = { floor = true, rug = true, tunnel = true }

  --- Flugbahn zwischen Absprung- und Landesegment entlang der horizontalen Bogenlaenge d:
  ---   Wurfphase  (d <= dDep): y = y0 + s*d - k*d^2           (s = Steigung der Absprungkante)
  ---   Gleitphase (d >  dDep): y = yDep + vDep*e - g*k*e^2    (e = d - dDep, Schirm offen, g < 1)
  --- Beide Phasen gehen mit gleicher Hoehe und Steigung ineinander ueber; k folgt aus der Landehoehe:
  ---   y1 = y0 + s*D - k*(dDep^2 + 2*dDep*L + g*L^2),  L = D - dDep.
  local function ballisticArc(segs, iA, iB, slope, dDep, glideK)
    local dist, d = {}, 0.0
    local i = iA
    while i ~= iB do
      local n = (i % NUM_SEGS) + 1
      local dx, dz = segs[n].wx - segs[i].wx, segs[n].wz - segs[i].wz
      d = d + sqrt(dx * dx + dz * dz)
      dist[n] = d
      i = n
    end
    local y0, y1, D = segs[iA].wy, segs[iB].wy, d
    dDep = clamp(dDep or D, 0, D)
    glideK = glideK or 1.0
    local L = D - dDep
    local k = (y0 + slope * D - y1) / (dDep * dDep + 2 * dDep * L + glideK * L * L)
    local yDep, vDep = y0 + slope * dDep - k * dDep * dDep, slope - 2 * k * dDep
    i = (iA % NUM_SEGS) + 1
    while i ~= iB do
      local di = dist[i]
      if di <= dDep then
        segs[i].wy = y0 + slope * di - k * di * di
      else
        local e = di - dDep
        segs[i].wy = yDep + vDep * e - glideK * k * e * e
      end
      i = (i % NUM_SEGS) + 1
    end
  end

  --- Lage der Strecke am Kontrollpunkt-Parameter f (0-basiert): Position, Breite, Hoehe, Belag.
  local function evalTrack(f)
    local idx = floor(f)
    local t = f - idx
    local p0 = CPS[((idx - 1) % NCP) + 1]
    local p1 = CPS[(idx % NCP) + 1]
    local p2 = CPS[((idx + 1) % NCP) + 1]
    local p3 = CPS[((idx + 2) % NCP) + 1]
    local s1, s2 = p1[6], p2[6]
    local wy
    if s1 == s2 and LEVEL[s1] then
      wy = p1[2]                                   -- Moebeloberflaeche
    elseif FLAT[s1] and FLAT[s2] then
      wy = 0.0                                     -- Boden
    elseif LINEAR[s1] or LINEAR[s2] then
      wy = p1[2] + (p2[2] - p1[2]) * t             -- gerades Brett / Keil
    else
      wy = catmull(p0, p1, p2, p3, t, 2)
    end
    local surf = (t < 0.5) and s1 or s2
    -- Geneigte Spanne zwischen Moebel/Boden und einer Rampe gehoert ganz zur Rampe. Sonst wird ihre
    -- erste Haelfte als flache (nur abgeklebte) Moebelflaeche gezeichnet und die Auffahrt hat ein Loch.
    if (RAMP_SURF[s1] or RAMP_SURF[s2]) and not (RAMP_SURF[s1] and RAMP_SURF[s2])
       and abs(p2[2] - p1[2]) > 1.0 then
      surf = RAMP_SURF[s1] and s1 or s2
    end
    if s1 == "air" or s2 == "air" then surf = "air" end
    return catmull(p0, p1, p2, p3, t, 1), max(0.0, wy), catmull(p0, p1, p2, p3, t, 3),
           catmull(p0, p1, p2, p3, t, 4), surf, p1[5]
  end

  --- Segment-Parameter nach Bogenlaenge verteilen; markierte Kontrollpunkte liegen exakt auf einem Segment.
  local function computeSegParams()
    local NS = NCP * 24
    local cum, fs = { 0.0 }, { 0.0 }
    local px, py, pz = evalTrack(0)
    for k = 1, NS do
      local f = k / NS * NCP
      local x, y, z = evalTrack(f)
      cum[k + 1] = cum[k] + sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2)
      fs[k + 1] = f
      px, py, pz = x, y, z
    end
    local total, k = cum[NS + 1], 1
    for i = 1, NUM_SEGS do
      local target = (i - 1) / NUM_SEGS * total
      while cum[k + 1] < target do k = k + 1 end
      local span = cum[k + 1] - cum[k]
      local frac = (span > 0) and ((target - cum[k]) / span) or 0
      segF[i] = fs[k] + (fs[k + 1] - fs[k]) * frac
    end
    for ci, cp in ipairs(CPS) do
      if cp[7] then segF[segAt(ci)] = ci - 1 end
    end
    Z5.lapLength = total
  end

  local function buildSegments()
    computeSegParams()
    local segs = {}
    for i = 1, NUM_SEGS do
      local f = segF[i]
      local wx, wy, wz, hw, surf, zone = evalTrack(f)
      segs[i] = {
        wx = wx, wy = wy, wz = wz, hw = hw,
        tx = 0, ty = 0, tz = 1, rx = 1, rz = 0, yaw = 0, ds = 3.3, dYaw = 0,
        curve = 0, y = wy * 25.0, propL = 0, propR = 0,
        boost = false, boostLane = 0, puddle = false, puddleLane = 0,
        jumpRamp = false, rampLane = 0, glide = false, gap = false, jumpId = nil, launchBoost = false,
        hasBoxes = false, zone = zone, tunnel = 0, surf = surf, cpf = f + 1,
      }
    end
    -- Rampenspruenge: Flugbahn als Wurfparabel ab der Absprungkante
    for _, j in ipairs(Z5.JUMPS) do
      local iA, iB = segAtTag(j.lip), segAtTag(j.land)
      local iPre = ((iA - 3) % NUM_SEGS) + 1
      local dx, dz = segs[iA].wx - segs[iPre].wx, segs[iA].wz - segs[iPre].wz
      local slope = (segs[iA].wy - segs[iPre].wy) / max(0.001, sqrt(dx * dx + dz * dz)) + (j.extraSlope or 0)
      ballisticArc(segs, iA, iB, slope, j.deploy, j.glide)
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
    return segs
  end

  --- Ruft fn(seg, i) fuer alle Segmente zwischen zwei Kontrollpunkt-Positionen auf.
  local function rangeSegs(segs, cpA, cpB, fn)
    local i, b = segAt(cpA), segAt(cpB)
    while true do
      fn(segs[i], i)
      if i == b then break end
      i = (i % NUM_SEGS) + 1
    end
  end

  local function setupFeatures(segs)
    for _, s in ipairs(segs) do
      -- Tunnel unter dem Sofa: niedrige Decke (Sofarahmen bei y=12), Kamera bleibt darunter
      if s.surf == "tunnel" then
        s.tunnel = 1; s.wallL, s.wallR = 1.04, 1.04; s.camMaxY = 9.6
      end
      -- Breite Moebelflaechen: neben der markierten Spur weiterfahren (gebremst), kein Absturz
      if s.surf == "sofa" or s.surf == "table" or s.surf == "bench" or s.surf == "vinyl" then
        s.solidGround = true
      end
    end
    -- Rueckenlehne (Westen) beim Sofa, Wand/Heizkoerper (Sueden) bei der Recamiere
    rangeSegs(segs, cpIdx("land2") + 0.2, cpIdx("slide") - 0.1, function(s) s.wallR = 1.05 end)

    -- Rampenspruenge: Kicker-Segmente vor der Kante geben Schwung, danach Flugphase (ballistisch)
    R3H.jumps = {}
    for id, j in ipairs(Z5.JUMPS) do
      rangeSegs(segs, cpIdx(j.lip) - 0.45, cpIdx(j.lip), function(s)
        s.launchBoost = true; s.ballistic = true; s.launchTxt = j.launchTxt; s.jumpId = id
      end)
      local iA, iB = segAtTag(j.lip), segAtTag(j.land)
      local i = (iA % NUM_SEGS) + 1
      while i ~= iB do
        local s = segs[i]
        s.gap = true; s.ballistic = true; s.jumpId = id; s.shadowY = 0.3
        s.launchBoost = false; s.solidGround = nil
        i = (i % NUM_SEGS) + 1
      end
      local respawnSeg = (j.respawn == j.lip) and segAtTag(j.lip, -0.6) or segAtTag(j.respawn)
      R3H.jumps[id] = { respawnSeg = respawnSeg, minSpd = j.minSpd, landHalfX = j.landHalfX, missTxt = j.missTxt }
    end

    -- Kratzbrett-Hopser unter dem Esstisch. Die Welle steigt in den letzten 3 Einheiten vor dem
    -- Kamm (= Anfang von `hop`) an; ausgeloest wird schon ein Segment vorher und ueber die ganze
    -- Breite, sonst fuhr das Kart erst durch die Welle und sprang danach.
    local hopI = segAtTag("underTable", 0.5)
    segs[hopI].rampWave = true
    local pre = segs[((hopI - 2) % NUM_SEGS) + 1]
    pre.jumpRamp = true; pre.rampLane = 0.0; pre.rampHalf = 1.05; pre.rampTxt = "KRATZBRETT-HOPSER!"

    -- Item-Boxen, Boosts (Vinyl-Turbo auf dem Plattenspieler), Pfuetzen (Wasserglas, Wassernapf)
    G.boxSegs = {}
    for _, b in ipairs({ { "land3", 0.6 }, { "treeCorner", 0.5 }, { "tunnel", 3.0 }, { "rugCurve", 0.6 },
                         { "table", 1.4 }, { "chaise", 1.0 }, { "board", -0.5 } }) do
      local si = segAtTag(b[1], b[2])
      G.boxSegs[#G.boxSegs + 1] = si
      segs[si].hasBoxes = true
    end

    -- Flug-Wegweiser: Ballon-Ringe auf den Flugbahnen. Ein "item"-Ring rahmt drei Item-Boxen, die
    -- schraeg zur Ideallinie stehen (links -> Mitte -> rechts ueber je zwei Segmente).
    Z5.rings, Z5.balloons = {}, {}
    for _, j in ipairs(Z5.JUMPS) do
      local iA, iB = segAtTag(j.lip), segAtTag(j.land)
      local n = (iB - iA) % NUM_SEGS
      for _, rg in ipairs(j.rings or {}) do
        local si = ((iA + floor(n * rg.at + 0.5) - 1) % NUM_SEGS) + 1
        Z5.rings[#Z5.rings + 1] = { seg = si, lane = rg.lane, kind = rg.kind }
        if rg.kind == "turbo" then
          segs[si].airRing = { kind = "turbo", lane = rg.lane, half = 0.42, txt = "BALLON-TURBO!" }
        else
          for k, slot in ipairs({ 1, 2, 3 }) do
            local bi = ((si + (k - 2) * 2 - 1) % NUM_SEGS) + 1
            segs[bi].hasBoxes = true
            segs[bi].boxSlots = { slot }
            G.boxSegs[#G.boxSegs + 1] = bi
          end
        end
      end
      -- Luftballon-Spur: links und rechts der Bahn, jedes vierte Segment
      local k = 0
      local i = (iA % NUM_SEGS) + 1
      while i ~= iB do
        if k % 4 == 2 then
          Z5.balloons[#Z5.balloons + 1] = { seg = i, side = -1, col = (k // 4) % 3 + 1 }
          Z5.balloons[#Z5.balloons + 1] = { seg = i, side = 1, col = (k // 4 + 1) % 3 + 1 }
        end
        k = k + 1
        i = (i % NUM_SEGS) + 1
      end
    end
    for _, b in ipairs({ { "vinyl", 0.3, 0.0 }, { "underTable", -1.2, -0.25 }, { "tunnel", 1.2, 0.0 },
                         { "tunnel", 5.2, 0.0 }, { "plank", 0.2, 0.0 }, { "table", 0.6, 0.2 },
                         { "land2", 2.2, 0.0 }, { "slide", 1.0, 0.0 } }) do
      local s = segs[segAtTag(b[1], b[2])]
      s.boost = true; s.boostLane = b[3]
    end
    for _, p in ipairs({ { "treeCorner", 1.3, -0.32 }, { "table", 2.0, 0.32 }, { "underTable", 1.6, 0.3 } }) do
      local s = segs[segAtTag(p[1], p[2])]
      s.puddle = true; s.puddleLane = p[3]
    end
    -- Dobby & Kollegen (Saugroboter) patrouillieren unterm Tisch und auf dem Teppich
    G.vacuums = {}
    for k, b in ipairs({ { "underTable", 1.0 }, { "rugCurve", 1.2 } }) do
      local si = segAtTag(b[1], b[2])
      G.vacuums[k] = { seg = si, z = (si - 0.5) * G.SEG_LEN, phase = 0.8 + k * 1.6, alertedLap = 0 }
    end
  end

  --- Fahrbahn. Auf Boden, Teppich, Tisch und TV-Bank ist die Moebeloberflaeche selbst die Fahrbahn:
  --- dort nur Klebeband-Raender (spart Fuellrate). Eigene Flaechen bekommen nur Bretter, Keile,
  --- die Kissen-Rutsche und der Deckenlaeufer auf dem Sofa.
  local TAPED = { floor = true, rug = true, tunnel = true, table = true, bench = true }
  local bookCols = {}
  local function buildRoad(segs)
    bookCols = { gfx.rgb(214, 54, 70), gfx.rgb(56, 120, 210), gfx.rgb(246, 196, 62), gfx.rgb(60, 170, 90) }
    for i = 1, NUM_SEGS do
      local s0, s1 = segs[i], segs[(i % NUM_SEGS) + 1]
      if not s0.gap then
        local hw0, hw1 = s0.hw, s1.hw
        local lift = TAPED[s0.surf] and 0.30 or 0.45
        s0.top = lift
        local y0, y1 = s0.wy + lift, s1.wy + lift
        local l0x, l0z = s0.wx - s0.rx * hw0, s0.wz - s0.rz * hw0
        local r0x, r0z = s0.wx + s0.rx * hw0, s0.wz + s0.rz * hw0
        local l1x, l1z = s1.wx - s1.rx * hw1, s1.wz - s1.rz * hw1
        local r1x, r1z = s1.wx + s1.rx * hw1, s1.wz + s1.rz * hw1
        local surf = s0.surf
        local odd = (floor(i / 2) % 2 == 0)

        if i <= 2 then
          -- Start-/Ziellinie (schwarz-weiss)
          r3d.add_quad(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, (i == 1) and C.white or col.black, 200, 1)
        elseif surf == "ramp" then
          -- Holzbrett: Maserung, orange Leitkanten, Brettdicke (lehnt am Tisch)
          R3H.addQuadTex(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, col.plank, 200, 1, TX.PLANK, 1.0, 1.0)
          local rc = odd and C.orange or C.amber
          r3d.add_quad(l1x,y1+0.7,l1z, l1x,y1,l1z, l0x,y0,l0z, l0x,y0+0.7,l0z, rc, 200, 1)
          r3d.add_quad(r1x,y1,r1z, r1x,y1+0.7,r1z, r0x,y0+0.7,r0z, r0x,y0,r0z, rc, 200, 1)
          r3d.add_quad(l1x,y1-1.4,l1z, r1x,y1-1.4,r1z, r0x,y0-1.4,r0z, l0x,y0-1.4,l0z, col.plankSd, 200, 1)
        elseif surf == "board" then
          -- Buegelbrett: gestreifter Bezug, silberne Kante, Unterseite
          r3d.add_quad(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, odd and col.cover or col.coverB, 200, 1)
          r3d.add_quad(l1x,y1+0.5,l1z, l1x,y1-1.2,l1z, l0x,y0-1.2,l0z, l0x,y0+0.5,l0z, C.silver, 200, 1)
          r3d.add_quad(r1x,y1-1.2,r1z, r1x,y1+0.5,r1z, r0x,y0+0.5,r0z, r0x,y0-1.2,r0z, C.silver, 200, 1)
          r3d.add_quad(l1x,y1-1.2,l1z, r1x,y1-1.2,r1z, r0x,y0-1.2,r0z, l0x,y0-1.2,l0z, col.whiteDk, 200, 1)
        elseif surf == "kick" then
          -- Buecher-Kicker: bunte Buchruecken als Keil bis auf die Moebeloberflaeche. Seiten in
          -- kraeftigen Buchfarben und so weit sichtbar wie die Fahrbahn, damit der Keil nicht als
          -- schwebendes Band wirkt; an der Absprungkante schliesst eine Stirnseite den Keil.
          local base = s0.wy - 9.0
          local base1 = s1.wy - 9.0
          local c = bookCols[(floor(i / 2) % 4) + 1]
          r3d.add_quad(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, c, 200, 1)
          local cs = bookCols[((floor(i / 2) + 2) % 4) + 1]
          r3d.add_quad(l1x,y1,l1z, l0x,y0,l0z, l0x,base,l0z, l1x,base1,l1z, cs, 200, 1)
          r3d.add_quad(r0x,y0,r0z, r1x,y1,r1z, r1x,base1,r1z, r0x,base,r0z, cs, 200, 1)
          if s1.surf == "air" then
            r3d.add_quad(l1x,y1,l1z, r1x,y1,r1z, r1x,base1,r1z, l1x,base1,l1z, col.whiteDk, 200, 1)
          end
        elseif surf == "slide" then
          -- Kissen-Rutsche: schraeg liegendes Sofakissen (darunter faehrt man durch)
          R3H.addQuadTex(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, col.red, 200, 1, TX.SOFA, 1.0, 1.0)
          r3d.add_quad(l1x,y1,l1z, l0x,y0,l0z, l0x,y0-3,l0z, l1x,y1-3,l1z, col.redSd, 200, 1)
          r3d.add_quad(r0x,y0,r0z, r1x,y1,r1z, r1x,y1-3,r1z, r0x,y0-3,r0z, col.redSd, 200, 1)
          r3d.add_quad(l1x,y1-3,l1z, r1x,y1-3,r1z, r0x,y0-3,r0z, l0x,y0-3,l0z, col.redDk, 200, 1)
        elseif surf == "sofa" then
          -- Kuscheldecke als Laeufer: hell auf dem roten Polster, mit dunkler Naht
          r3d.add_quad(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, odd and col.blanket or col.blanketB, 200, 1)
          local tw = 0.7
          local lo0x, lo0z = l0x - s0.rx * tw, l0z - s0.rz * tw
          local lo1x, lo1z = l1x - s1.rx * tw, l1z - s1.rz * tw
          local ro0x, ro0z = r0x + s0.rx * tw, r0z + s0.rz * tw
          local ro1x, ro1z = r1x + s1.rx * tw, r1z + s1.rz * tw
          r3d.add_quad(lo1x,y1,lo1z, l1x,y1,l1z, l0x,y0,l0z, lo0x,y0,lo0z, col.black, 120, 1)
          r3d.add_quad(r1x,y1,r1z, ro1x,y1,ro1z, ro0x,y0,ro0z, r0x,y0,r0z, col.black, 120, 1)
        end

        if TAPED[surf] and i > 2 then
          -- Kinderzimmer-Rennstrecke: blau/weisses Klebeband als Rand, Mittellinie gestrichelt
          local tw = 0.9
          local tc = odd and col.tape or C.white
          local lo0x, lo0z = l0x - s0.rx * tw, l0z - s0.rz * tw
          local lo1x, lo1z = l1x - s1.rx * tw, l1z - s1.rz * tw
          local ro0x, ro0z = r0x + s0.rx * tw, r0z + s0.rz * tw
          local ro1x, ro1z = r1x + s1.rx * tw, r1z + s1.rz * tw
          r3d.add_quad(lo1x,y1,lo1z, l1x,y1,l1z, l0x,y0,l0z, lo0x,y0,lo0z, tc, 120, 1)
          r3d.add_quad(r1x,y1,r1z, ro1x,y1,ro1z, ro0x,y0,ro0z, r0x,y0,r0z, tc, 120, 1)
          if i % 4 == 0 then
            local dw = 0.2
            r3d.add_quad(s1.wx-s1.rx*dw,y1,s1.wz-s1.rz*dw, s1.wx+s1.rx*dw,y1,s1.wz+s1.rz*dw,
                         s0.wx+s0.rx*dw,y0,s0.wz+s0.rz*dw, s0.wx-s0.rx*dw,y0,s0.wz-s0.rz*dw, C.white, 90, 1)
          end
        end

        -- Boost (Turbo-Chevrons) / Pfuetze (verschuettetes Wasser)
        if s0.boost or s0.launchBoost or s0.puddle or s0.rampWave then
          local ln = s0.boost and s0.boostLane or (s0.puddle and s0.puddleLane or 0.0)
          local half = s0.launchBoost and 0.72 or 0.36
          local pL, pR = ln - half, ln + half
          local m0lx, m0lz = s0.wx + s0.rx * (pL * hw0), s0.wz + s0.rz * (pL * hw0)
          local m0rx, m0rz = s0.wx + s0.rx * (pR * hw0), s0.wz + s0.rz * (pR * hw0)
          local m1lx, m1lz = s1.wx + s1.rx * (pL * hw1), s1.wz + s1.rz * (pL * hw1)
          local m1rx, m1rz = s1.wx + s1.rx * (pR * hw1), s1.wz + s1.rz * (pR * hw1)
          if s0.puddle and G.SHAPES.puddle(s0, s1, ln, y0 - s0.wy + 0.16, 160, { slot = 10, rim = gfx.rgb(158, 116, 74) }) then
          elseif s0.puddle then
            r3d.add_quad(m1lx,y1+0.16,m1lz, m1rx,y1+0.16,m1rz, m0rx,y0+0.16,m0rz, m0lx,y0+0.16,m0lz, gfx.rgb(140, 200, 240), 160, 1)
          elseif s0.rampWave then
            -- Kratzbrett-Welle quer ueber die Fahrbahn: Anstieg, Kamm, Abfall
            local h, e = 1.6, 1.1
            local bx, bz = s0.tx * 3, s0.tz * 3
            local lwx, lwz, rwx, rwz = l0x - s0.rx * e, l0z - s0.rz * e, r0x + s0.rx * e, r0z + s0.rz * e
            r3d.add_quad(lwx,y0+h,lwz, rwx,y0+h,rwz, rwx-bx,y0,rwz-bz, lwx-bx,y0,lwz-bz, col.sisal, 160, 1)
            r3d.add_quad(lwx+bx,y0,lwz+bz, rwx+bx,y0,rwz+bz, rwx,y0+h,rwz, lwx,y0+h,lwz, gfx.rgb(196, 170, 124), 160, 1)
          else
            R3H.addQuadTex(m1lx,y1+0.16,m1lz, m1rx,y1+0.16,m1rz, m0rx,y0+0.16,m0rz, m0lx,y0+0.16,m0lz, C.white, 175, 3, TX.TURBO, 1.0, 1.0)
          end
        end
      end
    end

    -- Start-/Zielbogen aus zwei Buecherstapeln mit Wimpelband (auf der TV-Bank)
    local s = segs[2]
    local y0 = s.wy + 0.35
    local hw = s.hw + 0.9
    local lx, lz = s.wx - s.rx * hw, s.wz - s.rz * hw
    local rx, rz = s.wx + s.rx * hw, s.wz + s.rz * hw
    for k = 0, 5 do
      local c = bookCols[(k % 4) + 1]
      local h0, h1 = y0 + k * 2.2, y0 + k * 2.2 + 2.1
      box(lx - 1.3, h0, lz - 1.8, lx + 1.3, h1, lz + 1.8, c, col.white, c, c, 200)
      box(rx - 1.3, h0, rz - 1.8, rx + 1.3, h1, rz + 1.8, bookCols[((k + 2) % 4) + 1], col.white, c, c, 200)
    end
    local top = y0 + 13.2
    r3d.add_quad(lx, top + 2.2, lz, rx, top + 2.2, rz, rx, top, rz, lx, top, lz, C.pink, 200, 1)
    for k = 0, 7 do
      local t0, t1 = k / 8, (k + 1) / 8
      local ax, az = lx + (rx - lx) * t0, lz + (rz - lz) * t0
      local bx, bz = lx + (rx - lx) * t1, lz + (rz - lz) * t1
      local cc = (k % 2 == 0) and C.amber or C.padCyan
      r3d.add_tri(ax, top, az, bx, top, bz, (ax + bx) * 0.5, top - 2.4, (az + bz) * 0.5, cc, 160, 1)
    end
    box(lx - 0.4, y0 + 13.2, lz - 0.4, lx + 0.4, top + 2.2, lz + 0.4, col.white, col.white, col.white, col.white, 180)
    box(rx - 0.4, y0 + 13.2, rz - 0.4, rx + 0.4, top + 2.2, rz + 0.4, col.white, col.white, col.white, col.white, 180)
  end

  -- Raumhuelle --------------------------------------------------------------
  local RUG_X0, RUG_X1, RUG_Z0, RUG_Z1 = 120.0, 272.0, 44.0, 196.0
  local WIN_TOP, WIN_BOT = 142.0, 56.2     -- Fensterbild (unten an der Fensterbank beschnitten)

  local function buildRoom()
    -- Vinylboden (Eiche hell): grosse Felder um den Teppich herum (unter dem Teppich kein Boden,
    -- sonst doppelte Fuellrate). Texturwiederholung bleibt gleich dicht (1 Kachel je 16 Einheiten).
    local function floorRect(x0, z0, x1, z1, nx, nz)
      for ix = 0, nx - 1 do
        for iz = 0, nz - 1 do
          local ax, bx = x0 + (x1 - x0) * ix / nx, x0 + (x1 - x0) * (ix + 1) / nx
          local az, bz = z0 + (z1 - z0) * iz / nz, z0 + (z1 - z0) * (iz + 1) / nz
          R3H.addQuadTex(ax, 0, bz, bx, 0, bz, bx, 0, az, ax, 0, az, ((ix + iz) % 2 == 0) and col.oak or col.oakSd,
                         0, 0, TX.FLOOR, (bx - ax) / 16, (bz - az) / 16)
        end
      end
    end
    floorRect(0, 0, ROOM_W, RUG_Z0, 4, 1)                 -- Sueden (Fenster)
    floorRect(0, RUG_Z1, ROOM_W, ROOM_D, 4, 2)            -- Norden (Esstisch)
    floorRect(0, RUG_Z0, RUG_X0, RUG_Z1, 2, 2)            -- Westen (Sofa)
    floorRect(RUG_X1, RUG_Z0, ROOM_W, RUG_Z1, 1, 2)       -- Osten (TV-Bank)
    -- Kelim-Teppich: eine Flaeche, Muster dreimal wiederholt
    R3H.addQuadTex(RUG_X0, 0, RUG_Z1, RUG_X1, 0, RUG_Z1, RUG_X1, 0, RUG_Z0, RUG_X0, 0, RUG_Z0, col.grey, 0, 0, TX.RUG, 3, 3)

    -- Waende
    wallTiles("e", 0, ROOM_D, 0, CEIL, 0.0, col.wallSh)                -- Westwand
    wallTiles("w", 0, ROOM_D, 0, SLOPE_Y, ROOM_W, col.wallSh)          -- Ostwand (Kniestock)
    -- Nordwand mit Oeffnung fuer die Flurtuer (x 244..312, bis y 166)
    wallTiles("s", 0, 244, 0, CEIL, ROOM_D, col.wall)
    wallTiles("s", 244, SLOPE_X, 166, CEIL, ROOM_D, col.wall)
    wallTiles("s", SLOPE_X, 312, 166, SLOPE_Y, ROOM_D, col.wall)
    wallTiles("s", 312, ROOM_W, 0, SLOPE_Y, ROOM_D, col.wall)
    r3d.add_tri(SLOPE_X, CEIL, ROOM_D, ROOM_W, SLOPE_Y, ROOM_D, SLOPE_X, SLOPE_Y, ROOM_D, col.wall, 0, 1)
    r3d.add_tri(SLOPE_X, CEIL, 0, SLOPE_X, SLOPE_Y, 0, ROOM_W, SLOPE_Y, 0, col.wall, 0, 1)
    -- Flur hinter der Tuer: zurueckgesetzt (keine Flaeche dicht vor der Wand -> keine Tiefen-Artefakte)
    local hz = ROOM_D + 14
    panel("s", 244, 312, 0, 166, hz, col.hall, 1, 0)
    panel("e", ROOM_D, hz, 0, 166, 244, col.hall, 1, 0)
    panel("w", ROOM_D, hz, 0, 166, 312, col.hall, 1, 0)
    r3d.add_quad(244, 166, ROOM_D, 312, 166, ROOM_D, 312, 166, hz, 244, 166, hz, col.hall, 0, 1)
    r3d.add_quad(244, 0, hz, 312, 0, hz, 312, 0, ROOM_D, 244, 0, ROOM_D, gfx.rgb(150, 124, 96), 0, 1)

    -- Suedwand mit Fenster (x 55..246) und Balkontuer-Unterteil
    wallTiles("n", 0, 55, 0, CEIL, 0.0, col.wall)
    wallTiles("n", 246, SLOPE_X, 0, CEIL, 0.0, col.wall)
    wallTiles("n", SLOPE_X, ROOM_W, 0, SLOPE_Y, 0.0, col.wall)
    wallTiles("n", 55, 246, WIN_TOP, CEIL, 0.0, col.wall)
    wallTiles("n", 55, 191, 0, WIN_BOT, 0.0, col.wall)
    panel("n", 194, 243, 0, WIN_BOT, -0.6, col.glass)                    -- Glas der Balkontuer unten
    panel("n", 191, 194, 0, WIN_BOT, 0.0, col.white)
    panel("n", 243, 246, 0, WIN_BOT, 0.0, col.white)
    local spr = R3H.spr
    if r3d.add_quad_sprite and spr.z5Window then
      r3d.add_quad_sprite(spr.z5Window, 246, WIN_TOP, -0.6, 55, WIN_TOP, -0.6, 55, WIN_BOT, -0.6, 246, WIN_BOT, -0.6, 0, 2)
    else
      panel("n", 55, 246, WIN_BOT, WIN_TOP, -0.6, gfx.rgb(150, 200, 240), 2)
    end
    -- Decke flach + Dachschraege an der Ostwand
    for ix = 0, 1 do
      local x0, x1 = ix * SLOPE_X / 2, (ix + 1) * SLOPE_X / 2
      for iz = 0, 2 do
        local z0, z1 = iz * 112.0, (iz + 1) * 112.0
        r3d.add_quad(x0, CEIL, z0, x1, CEIL, z0, x1, CEIL, z1, x0, CEIL, z1, col.ceil, 0, 1)
      end
    end
    for iz = 0, 2 do
      local z0, z1 = iz * 112.0, (iz + 1) * 112.0
      r3d.add_quad(SLOPE_X, CEIL, z0, ROOM_W, SLOPE_Y, z0, ROOM_W, SLOPE_Y, z1, SLOPE_X, CEIL, z1, col.wallSh, 0, 0)
    end
    -- Sockelleisten
    box(0, 0, 0, 1.2, 5, ROOM_D, col.white, col.white, col.white, col.white, 160, 8)
    box(318.8, 0, 0, ROOM_W, 5, ROOM_D, col.white, col.white, col.white, col.white, 160, 4)
    -- Rasteranker: Aeltere Renderer-Staende (finalize) verlieren Flaechen, die genau auf der groessten
    -- X- bzw. Z-Koordinate der Szene liegen (Zellindex = GRID_N, Spanne 0). Ab dem Stand vom
    -- 18.12.2026 klemmt LuaRenderer3D.cpp die Zellindizes korrekt; das winzige Dreieck unter dem Boden
    -- haelt Ostwand und Flur aber auch mit aelterer Firmware/App sichtbar.
    r3d.add_tri(ROOM_W + 6, -30, ROOM_D + 30, ROOM_W + 7, -30, ROOM_D + 30, ROOM_W + 6, -30, ROOM_D + 31, col.black, 1, 0)
  end

  -- Moebel West: Regale, Sofa, Stehlampe, Gitarre, Kletterpflanze -----------
  local function buildWest()
    -- Billy-Regale (schmal 40 cm + 2 x 80 cm), Hoehe 2,02 m
    -- Ein Korpus fuer die ganze Regalwand, Buecherfront als eine Flaeche mit wiederholtem Muster,
    -- dazu nur die senkrechten Seitenwaende der drei Regale (gleich gebaut)
    box(0, 0, 34, 22, 162, 196, col.white, col.white, col.whiteSh, col.white, 0, 49)
    R3H.addQuadTex(21.5, 158, 34, 21.5, 158, 196, 21.5, 4, 196, 21.5, 4, 34, col.white, 0, 1, TX.BOOKS, 4, 5)
    for _, z in ipairs({ 34, 65, 130, 194.5 }) do
      box(21.5, 0, z, 23, 162, z + 1.5, col.white, col.white, col.white, col.white, 170, 8)
    end
    -- Rotes L-Sofa: Rahmen auf Fuessen (Tunnel darunter!), Sitzpolster, Lehne, Armlehne
    local legs = { {26, 4}, {98, 4}, {26, 196}, {98, 196}, {176, 4}, {176, 72}, {102, 72} }
    for _, l in ipairs(legs) do box(l[1], 0, l[2], l[1] + 4, 12, l[2] + 4, col.black, col.black, col.black, col.black, 150, 60) end
    R3H.addBoxTex(26, 12, 4, 102, 28, 200, col.red, col.redSd, col.redSd, col.redDk, 0, 63, 0, 0, TX.SOFA, 0.06)
    R3H.addBoxTex(102, 12, 4, 180, 28, 76, col.red, col.redSd, col.redSd, col.redDk, 0, 63 - 4, 0, 0, TX.SOFA, 0.06)
    R3H.addBoxTex(44, 28, 6, 102, Y_SOFA, 186, col.red, col.redSd, col.red, col.redDk, 0, 61, 0, TX.SOFA, TX.SOFA, 0.05)
    R3H.addBoxTex(102, 28, 6, 178, Y_SOFA, 74, col.red, col.redSd, col.red, col.redDk, 0, 61, 0, TX.SOFA, TX.SOFA, 0.05)
    R3H.addBoxTex(26, 28, 4, 44, 70, 200, col.red, col.redSd, col.redSd, col.redDk, 0, 61, 0, TX.SOFA, TX.SOFA, 0.06)
    R3H.addBoxTex(44, 28, 186, 102, 47, 200, col.red, col.redSd, col.redSd, col.redDk, 0, 61, 0, TX.SOFA, TX.SOFA, 0.06)
    -- Rueckenkissen & Deko-Kissen
    for _, k in ipairs({ {20, 56}, {60, 96}, {100, 140}, {144, 184} }) do
      R3H.addBoxTex(44, Y_SOFA, k[1], 52, 60, k[2], col.red, col.redSd, col.red, col.redDk, 130, 61, 0, TX.SOFA, TX.SOFA, 0.08)
    end
    box(52, Y_SOFA, 150, 58, 50, 166, gfx.rgb(236, 120, 60), gfx.rgb(210, 96, 44), gfx.rgb(236, 120, 60), col.redDk, 120, 61)
    box(52, Y_SOFA, 100, 58, 52, 118, col.white, col.whiteSh, gfx.rgb(220, 80, 80), col.redDk, 120, 61)
    -- Kuscheldecke (schwarzes Fell) auf der Recamiere
    box(110, Y_SOFA, 8, 176, Y_SOFA + 1.2, 24, gfx.rgb(30, 32, 38), gfx.rgb(44, 46, 54), gfx.rgb(44, 46, 54), col.black, 120, 61)
    local spr = R3H.spr
    R3H.addProp(spr.z5Climber, 12, 0, 16, 150, 220, false)        -- Kletterpflanze in der Fensterecke
    R3H.addProp(spr.z5FloorLamp, 14, 0, 210, 150, 220, false)     -- geometrische Stehlampe
    R3H.addProp(spr.z5Guitar, 16, 0, 226, 76, 180, false)         -- Gitarre am Regal
    R3H.addProp(spr.z5SnakePlant, 10, 162, 52, 22, 220, false)    -- Pflanzen oben auf dem Regal
    R3H.addProp(spr.z5RubberPlant, 10, 162, 112, 26, 220, true)
    R3H.addProp(spr.z5SnakePlant, 10, 162, 172, 20, 220, true)
  end

  -- Nord: Esstisch, Stuehle, Beistelltisch, Kratzbaum, Tuer, Bilder -----------
  local function buildNorth()
    -- Esstisch Eiche (0,65 x 1,80 m), Platte bei 75 cm
    for _, l in ipairs({ {131, 194}, {187, 194}, {131, 330}, {187, 330} }) do
      box(l[1], 0, l[2], l[1] + 4, Y_TABLE - 3, l[2] + 4, col.oakSd, col.oakSd, col.oak, col.oakSd, 190, 60)
    end
    R3H.addBoxTex(129, Y_TABLE - 3, 192, 193, Y_TABLE, 336, col.oak, col.oakSd, col.oakSd, col.oakSd, 0, 63, 0, TX.OAK, TX.OAK, 0.05)
    box(133, Y_TABLE - 8, 196, 189, Y_TABLE - 3, 199, col.oakSd, col.oakSd, col.oakSd, col.oakSd, 160, 28)
    -- Auf dem Tisch: Karaffe, Glas, Laptop (abseits der Fahrlinie)
    local spr = R3H.spr
    R3H.addProp(spr.carafe, 184, Y_TABLE, 222, 9.0, 160, false)
    box(181, Y_TABLE, 236, 185, Y_TABLE + 4.6, 240, col.glass, col.glass, col.glass, col.glass, 140)
    box(176, Y_TABLE, 292, 190, Y_TABLE + 0.6, 312, col.grey, col.black, col.black, col.black, 160)
    box(189, Y_TABLE + 0.6, 292, 190.2, Y_TABLE + 10, 312, col.black, col.black, col.screen, col.black, 160, 61)
    -- Stuehle (Sitz 45 cm, Lehne aussen)
    local function chair(x0, z0, backX0, backX1)
      for _, l in ipairs({ {x0, z0}, {x0 + 27, z0}, {x0, z0 + 28}, {x0 + 27, z0 + 28} }) do
        box(l[1], 0, l[2], l[1] + 3, 34, l[2] + 3, col.black, col.black, col.black, col.black, 150, 60)
      end
      box(x0, 34, z0, x0 + 30, 36, z0 + 31, col.blackSd, col.black, col.black, col.black, 170)
      box(backX0, 36, z0 + 2, backX1, 72, z0 + 29, col.black, col.blackSd, col.black, col.black, 170)
    end
    chair(81, 293, 81, 84)
    chair(208, 293, 235, 238)
    -- Runder schwarzer Beistelltisch mit Zeitschrift
    octPrism(101, 245, 17, 33, 35.5, col.black, col.blackSd, nil, nil, 160)
    for k = 0, 2 do
      local a = k * 2.094
      local lx, lz = 101 + cos(a) * 11, 245 + sin(a) * 11
      box(lx - 0.6, 0, lz - 0.6, lx + 0.6, 33, lz + 0.6, col.black, col.black, col.black, col.black, 130, 60)
    end
    box(92, 35.5, 238, 108, 36.0, 250, gfx.rgb(240, 180, 190), col.white, col.white, col.white, 120)
    -- Kratzbaum (NW-Ecke): Bodenplatte, Sisal-Stamm, Fell-Liegemulde oben, Spielball
    R3H.addBoxTex(8, 0, 276, 50, 4, 318, gfx.rgb(200, 202, 206), col.whiteSh, col.whiteSh, col.grey, 220, 61, 0, TX.FUR, 0, 0.08)
    R3H.addBoxTex(23.5, 4, 291.5, 34.5, Y_TREE - 10, 302.5, col.sisal, col.sisal, col.sisal, col.sisal, 240, 60, 0, 0, TX.SISAL, 0.12)
    octPrism(29, 297, 21, Y_TREE - 10, Y_TREE - 1.5, col.fur, col.fur, TX.FUR, TX.FUR, 260)
    octPrism(29, 297, 15, Y_TREE - 1.5, Y_TREE, gfx.rgb(176, 178, 186), col.fur, TX.FUR, TX.FUR, 260)
    box(40, 40, 296, 42, 60, 298, col.white, col.white, col.white, col.white, 150, 60)       -- Spielschnur
    box(39, 36, 295, 43, 40, 299, C.pink, C.pink, C.pink, C.pink, 150)                     -- Bommel
    -- Katzen-Wandstufe (schwarz) an der Nordwand + Wassernapf
    box(66, 106, 326, 96, 110, ROOM_D, col.black, col.blackSd, col.blackSd, col.black, 200)
    octPrism(44, 258, 6, 0, 3.5, gfx.rgb(90, 160, 220), col.black, nil, nil, 140)
    -- Tuer zum Flur (geoeffnet) mit dunklem Flur dahinter
    box(240, 0, 268, 243, 166, 336, col.white, col.whiteSh, col.white, col.white, 240, 61)
    box(239.2, 82, 300, 240, 84, 308, C.silver, C.silver, C.silver, C.silver, 120, 4)
    -- Bunte Bilder (abstrakt) an der Nordwand ueber dem Tisch
    box(140, 118, ROOM_D - 1.5, 220, 168, ROOM_D, col.white, col.whiteSh, gfx.rgb(56, 92, 186), col.white, 0, 61)
    panel("s", 148, 182, 124, 162, ROOM_D - 2.5, gfx.rgb(230, 112, 70), 1, 0)
    panel("s", 186, 214, 130, 158, ROOM_D - 2.5, gfx.rgb(236, 72, 120), 1, 0)
  end

  -- Ost (TV-Wand) -------------------------------------------------------------
  local function buildEast()
    local spr = R3H.spr
    local function speaker(z0, z1, h)
      box(296, 3, z0, ROOM_W, h, z1, col.black, col.blackSd, col.black, col.black, 0, 61)
      panel("w", z0 + 2, z1 - 2, 8, h - 6, 295.2, col.grille, 1, 200)
      box(296, 0, z0, 298, 3, z0 + 2, col.black, col.black, col.black, col.black, 120, 60)
    end
    speaker(250, 270, 86)                               -- Standlautsprecher Nord
    speaker(48, 68, 86)                                 -- Standlautsprecher Sued
    R3H.addProp(spr.z5RubberPlant, 308, 86, 58, 24, 220, false)
    -- Kommode (weiss, 2 Tueren) mit Regal-Lautsprecher, Tablet und Gemaelde
    box(286, 4, 190, ROOM_W, 76, 248, col.white, col.white, col.whiteSh, col.white, 0, 61)
    panel("w", 192, 218, 8, 72, 285.2, col.whiteSh, 1, 220)
    panel("w", 220, 246, 8, 72, 285.2, col.whiteSh, 1, 220)
    box(284.6, 36, 214, 285.6, 48, 216, col.whiteDk, col.whiteDk, col.whiteDk, col.whiteDk, 140, 4)
    box(284.6, 36, 222, 285.6, 48, 224, col.whiteDk, col.whiteDk, col.whiteDk, col.whiteDk, 140, 4)
    box(300, 76, 228, 318, 98, 244, col.black, col.blackSd, col.black, col.black, 200)
    -- Lela-Tablet (Tab5) auf dem Staender: Mini-Dashboard leuchtet
    box(304, 76, 200, 310, 78, 216, col.white, col.white, col.white, col.white, 150)
    box(306, 78, 201, 307, 88, 215, col.black, col.black, col.black, col.black, 150)
    panel("w", 202, 214, 79, 87, 305.8, gfx.rgb(30, 40, 60), 3, 160)
    panel("w", 203, 208, 83, 86, 305.6, C.amber, 3, 120)
    panel("w", 209, 213, 83, 86, 305.6, C.padCyan, 3, 120)
    panel("w", 203, 213, 80, 82, 305.6, C.green, 3, 120)
    R3H.addProp(spr.z5SnakePlant, 296, 76, 196, 20, 200, false)
    -- Gemaelde (bunt, abstrakt) angelehnt ueber der Kommode
    panel("w", 194, 236, 76, 140, 318.6, gfx.rgb(52, 96, 200), 1, 0)
    panel("w", 200, 226, 84, 132, 317.6, gfx.rgb(240, 96, 60), 1, 0)
    panel("w", 208, 220, 96, 124, 316.6, gfx.rgb(250, 210, 160), 1, 0)
    -- TV-Bank (weiss, Glasschubladen unten, offene Faecher oben) auf kurzen Fuessen. Die Oberseite
    -- ist Start/Ziel: vorne die Fahrspur, die Geraete stehen hinten an der Wand.
    for _, l in ipairs({ {287, 97}, {287, 186}, {316, 97}, {316, 186} }) do
      box(l[1], 0, l[2], l[1] + 3, 6, l[2] + 3, col.whiteDk, col.whiteDk, col.whiteDk, col.whiteDk, 140, 60)
    end
    box(286, 6, 96, ROOM_W, Y_BENCH, 190, col.white, col.white, col.whiteSh, col.white, 0, 61)
    panel("w", 98, 141, 9, 24, 285.2, col.frost, 1, 220)
    panel("w", 145, 188, 9, 24, 285.2, col.frost, 1, 220)
    panel("w", 98, 141, 27, 39, 285.2, gfx.rgb(150, 120, 170), 1, 200)     -- Faecher mit Decken
    panel("w", 145, 188, 27, 39, 285.2, gfx.rgb(220, 214, 200), 1, 200)
    -- Hinten: Center-Lautsprecher, AV-Receiver mit Display, Bilderrahmen
    box(308, Y_BENCH, 98, 320, Y_BENCH + 20, 112, col.black, col.blackSd, col.black, col.black, 200)
    box(308, Y_BENCH, 116, 320, Y_BENCH + 10, 146, col.black, col.blackSd, col.black, col.black, 200)
    panel("w", 122, 134, Y_BENCH + 5, Y_BENCH + 7.5, 307.4, gfx.rgb(90, 200, 255), 3, 140)
    box(309, Y_BENCH + 10, 118, 319, Y_BENCH + 16, 144, col.black, col.blackSd, col.black, col.black, 180)
    box(314, Y_BENCH, 176, 316, Y_BENCH + 12, 184, col.white, col.white, col.white, col.white, 140)
    -- Plattenspieler quer ueber der Fahrspur: Zarge, Plattenteller (Vinyl-Turbo), Tonarm hinten.
    -- Auf- und Abfahrt ueber zwei angelehnte Plattenhuellen. Die Zarge endet genau an ihnen, sonst steckt die Abfahrt darin.
    box(289, Y_BENCH, 152.8, 315, Y_VINYL - 0.6, 166.2, col.black, col.blackSd, col.black, col.black, 200)
    octPrism(299, 159.5, 6.7, Y_VINYL - 0.6, Y_VINYL, col.vinyl, col.black, nil, nil, 160)
    octPrism(299, 159.5, 2.4, Y_VINYL, Y_VINYL + 0.1, C.pink, C.pink, nil, nil, 120)
    box(310.5, Y_VINYL - 0.6, 153, 312.5, Y_VINYL + 2.4, 155, C.silver, C.silver, C.silver, C.silver, 140)
    box(310, Y_VINYL + 2.4, 153, 311, Y_VINYL + 3.2, 167, C.silver, C.silver, C.silver, C.silver, 140)
    local function sleeve(zLow, zHigh, c)
      local yL, yH = Y_BENCH + 0.2, Y_VINYL + 0.05
      r3d.add_quad(290, yH, zHigh, 304, yH, zHigh, 304, yL, zLow, 290, yL, zLow, c, 200, 1)
      r3d.add_tri(290, yL, zLow, 290, yH, zHigh, 290, yL, zHigh, col.white, 200, 1)
      r3d.add_tri(304, yL, zLow, 304, yH, zHigh, 304, yL, zHigh, col.white, 200, 1)
    end
    sleeve(145.3, 152.8, gfx.rgb(236, 72, 153))    -- Huelle 1 (Auffahrt)
    sleeve(173.7, 166.2, gfx.rgb(56, 189, 248))    -- Huelle 2 (Abfahrt)
    -- Wand-TV (65") – laeuft gerade Lola-Kart :)
    box(316.5, 72, 90, ROOM_W, 142, 208, col.black, col.black, col.black, col.black, 0, 4)
    panel("w", 93, 205, 100, 139, 315.8, gfx.rgb(90, 160, 235), 3, 0)         -- Himmel
    panel("w", 93, 205, 75, 100, 315.8, gfx.rgb(70, 160, 80), 3, 0)           -- Wiese
    r3d.add_quad(315.0, 100, 140, 315.0, 100, 158, 315.0, 75, 186, 315.0, 75, 112,
                 gfx.rgb(90, 96, 110), 0, 3)                                    -- Strasse in Perspektive
    panel("w", 144, 154, 80, 87, 314.2, C.pink, 3, 0)                          -- Lolas Kart
    box(316, 70, 140, 318, 72, 158, C.silver, C.silver, C.silver, C.silver, 160, 4)
    -- Subwoofer mit Motorikschleife obendrauf
    box(292, 0, 70, 316, 38, 94, col.grey, col.blackSd, col.grey, col.black, 0, 61)
    octPrism(291.4, 82, 4, 10, 18, col.black, col.black, nil, nil, 160)
    R3H.addProp(spr.z5BeadMaze, 304, 38, 82, 10, 160, false)
    -- Buegelbrett lehnt als Rampe an der TV-Bank: Stuetzbeine (silber) unter dem oberen Drittel
    do
      local ax, az, bx, bz = 254, 80, 285.5, 131
      local len = sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
      local nx, nz = (bz - az) / len, -(bx - ax) / len
      local px, pz, py = ax + (bx - ax) * 0.62, az + (bz - az) * 0.62, 42.2 * 0.62 - 1.2
      for _, sd in ipairs({ -4.2, 4.2 }) do
        local lx, lz = px + nx * sd, pz + nz * sd
        box(lx - 0.5, 0, lz - 0.5, lx + 0.5, py, lz + 0.5, C.silver, C.silver, C.silver, C.silver, 160, 60)
      end
    end
    -- Hohes Regal (weiss) neben der Balkontuer, Pflanzen obendrauf
    box(284, 0, 2, ROOM_W, 160, 46, col.white, col.white, col.whiteSh, col.white, 0, 61)
    panel("w", 4, 44, 4, 38, 283.2, col.whiteSh, 1, 220)
    for _, sy in ipairs({ 76, 104, 132 }) do
      box(286, sy - 26, 4, ROOM_W, sy - 25, 44, col.whiteDk, col.whiteDk, col.whiteDk, col.whiteDk, 200, 1)
    end
    box(288, 82, 8, 310, 100, 36, gfx.rgb(40, 96, 200), gfx.rgb(30, 76, 170), gfx.rgb(50, 110, 220), col.black, 180)  -- blaue Tasche
    box(296, 106, 12, 304, 128, 20, gfx.rgb(236, 72, 153), gfx.rgb(250, 204, 21), gfx.rgb(20, 184, 166), col.black, 160) -- bunte Katzenfigur
    R3H.addProp(spr.z5SnakePlant, 298, 160, 16, 26, 240, false)
    R3H.addProp(spr.z5RubberPlant, 308, 160, 34, 30, 240, true)
  end

  -- Sued & Mitte: Fensterbank, Heizkoerper, Fussmatte, Snowboard-Lampe, Spielzeug --
  local function buildSouthAndCenter()
    -- Fensterbank: Oberkante genau an der Unterkante des Fensterbilds (dort stehen Katzenbett & Co.)
    box(50, WIN_BOT - 3, 0, 190, WIN_BOT, 14, col.white, col.whiteSh, col.white, col.whiteSh, 220, 47)
    box(66, 14, 0.6, 176, 49, 5, col.white, col.whiteSh, col.white, col.whiteSh, 200, 61)
    for x = 70, 172, 6 do panel("n", x, x + 2, 15, 48, 6.2, col.whiteSh, 1, 140) end
    r3d.add_quad(196, 0.3, 30, 244, 0.3, 30, 244, 0.3, 4, 196, 0.3, 4, gfx.rgb(96, 100, 110), 0, 0)
    -- Snowboard-Deckenlampe ueber Sofa und Teppich
    local by = CEIL - 22
    box(82, by, 102, 206, by + 1.4, 126, gfx.rgb(30, 60, 120), gfx.rgb(20, 40, 90), gfx.rgb(30, 60, 120), gfx.rgb(220, 232, 246), 0, 63)
    for k = 0, 4 do
      local lx = 100 + k * 22
      r3d.add_quad(lx, by - 0.1, 109, lx + 8, by - 0.1, 109, lx + 8, by - 0.1, 119, lx, by - 0.1, 119, gfx.rgb(255, 246, 210), 0, 3)
    end
    box(110, by + 1.4, 113, 111, CEIL, 114, col.black, col.black, col.black, col.black, 220, 60)
    box(178, by + 1.4, 113, 179, CEIL, 114, col.black, col.black, col.black, col.black, 220, 60)
    -- Spielzeug auf dem Teppich (abseits der Fahrlinien)
    local spr = R3H.spr
    R3H.addProp(spr.z5ToyBasket, 128, 0.2, 92, 11, 170, false)
    R3H.addProp(spr.z5Plush, 214, 0.2, 128, 6, 150, false)
    R3H.addProp(spr.z5Plush, 112, 0.2, 160, 5, 150, true)
  end

  --- Flug-Wegweiser zeichnen: Luftballon-Spur und Ballon-Ringe ueber den Rampenspruengen.
  --- Nur was vor der Kamera und naeher als BALLOON_DIST liegt (spart Sprite-Aufrufe).
  local BALLOON_DIST2 = 150 * 150
  local RING_SIZE = 7.0          -- Ringdurchmesser in Welteinheiten (Kart ~2 hoch)
  local KART_MID = 1.2           -- Hoehe der Kartmitte ueber der Bahn
  function Z5.drawDecorWorld(now)
    if not (Z5.balloons and G.segs) then return end
    local spr = R3H.spr
    local segs = G.segs
    local camX, camY, camZ = G.cam3dX, G.cam3dY, G.cam3dZ
    local fx, fz = sin(G.cam3dYaw or 0), cos(G.cam3dYaw or 0)
    local function visible(x, y, z)
      local dx, dy, dz = x - camX, y - camY, z - camZ
      return (dx * fx + dz * fz) > 1.0 and (dx * dx + dy * dy + dz * dz) < BALLOON_DIST2 * G.view2
    end
    local cols = { spr.z5BalloonR, spr.z5BalloonB, spr.z5BalloonY }
    local pl = G.MP.localPlayer()
    for _, b in ipairs(Z5.balloons) do
      local sg = segs[b.seg]
      local off = sg.hw + 1.6
      local x, z = sg.wx + sg.rx * off * b.side, sg.wz + sg.rz * off * b.side
      local y = sg.wy + 1.0 + sin(now * 2.2 + b.seg * 0.7 + b.side) * 0.35
      local img = cols[b.col]
      if img and visible(x, y, z) then r3d.sprite(img, x, y, z, 3.4, 0, false) end
    end
    for _, rg in ipairs(Z5.rings) do
      local sg = segs[rg.seg]
      local x, z = sg.wx + sg.rx * sg.hw * rg.lane, sg.wz + sg.rz * sg.hw * rg.lane
      local y = sg.wy + KART_MID - RING_SIZE * 0.5
      local img = (rg.kind == "turbo") and spr.z5RingTurbo or spr.z5RingItem
      -- Abgeholte Turbo-Ringe verschwinden bis zur naechsten Runde
      local done = rg.kind == "turbo" and pl and pl._ringLap and pl._ringLap[rg.seg] == pl.lap
      if img and not done and visible(x, y, z) then
        r3d.sprite(img, x, y, z, RING_SIZE * (1.0 + sin(now * 4.0 + rg.seg) * 0.04), 0, false)
      end
    end
  end

  ---------------------------------------------------------------------------
  -- Abkuerzungen und Rundenevents
  ---------------------------------------------------------------------------
  --   1 Pfote:  STUHLBEINE  unterm Hocker und quer unter dem Esstisch durch
  --   2 Pfoten: SOFA-DRIFT  weiter Bogen durch die Sofa-Unterwelt, das Tor geht auf, sobald ein Drift funkelt
  --   3 Pfoten: REGALBRETT  schmales Haengebrett vom Esstisch direkt in den Flug zum Sofa
  --   Mitte:  Kissenschlacht (es regnet Sofakissen auf den Esstisch und den Boden darunter)
  --   Finale: Frauchen kommt heim, ihre Pantoffeln stapfen ueber den Teppich
  local HANG_SEGS = { 0.36, 0.72 }   -- Aufhaengungen des Regalbretts (Anteil der Route)

  local function addRoutes()
    Z5.stool = G.ROUTES.add({
      name = "Stuhlbeine", paws = 1, from = 48, to = 106, side = -1, hw = 3.6, walls = true,
      pts = { { 200, 243 }, { 180, 238 }, { 160, 236 }, { 140, 226 }, { 122, 226 }, { 108, 237 }, { 97, 245 }, { 85, 246 }, { 75, 239 } },
      boosts = { 64 }, winTxt = "ZWISCHEN DEN BEINEN DURCH!",
    })
    Z5.arc = G.ROUTES.add({
      name = "Sofa-Drift", paws = 2, from = 132, to = 180, side = -1, hw = 5.4, walls = true, task = "drift", gate = 168,
      pts = { { 70, 104 }, { 82, 80 }, { 100, 60 }, { 122, 45 } },
      boosts = { 172 }, winTxt = "QUER DURCH DIE SOFA-UNTERWELT!",
    })
    Z5.shelf = G.ROUTES.add({
      name = "Regalbrett", paws = 3, from = 266, to = 336, side = -1, sideB = -1, hw = 3.5,
      pts = { { 157, 270, 60 }, { 147, 282, 60 }, { 131, 288, 62.5 }, { 110, 288, 69 }, { 89, 285, 77 }, { 70, 279, 85.5 }, { 55, 266, 91 } }, boosts = { 294, 312 }, endBoost = 1.6,
      winTxt = "BALANCE WIE EINE KATZE!",
    })
  end

  local function paintRoutes()
    G.ROUTES.paint(Z5.stool, { col = col.oakSd, tex = TX.OAK, edge = C.white, edge2 = col.tape, lift = 0.42, turbo = TX.TURBO })
    G.ROUTES.paint(Z5.arc, { col = col.oakSd, tex = TX.OAK, edge = C.gold, edge2 = C.orange, lift = 0.42, turbo = TX.TURBO })
    G.ROUTES.paint(Z5.shelf, { col = col.plank, tex = TX.PLANK, edge = C.red, edge2 = C.white, lift = 0.45, turbo = TX.TURBO, thick = 1.4, side = col.plankSd })
    -- Hocker: der Weg fuehrt zwischen seinen Beinen hindurch
    for _, l in ipairs({ { 152, 228 }, { 166, 228 }, { 152, 243 }, { 166, 243 } }) do
      box(l[1], 0, l[2], l[1] + 2, 26, l[2] + 2, C.red, C.red, C.red, C.red, 170, 60)
    end
    box(150, 26, 226, 170, 29, 247, C.pink, C.red, C.red, col.redDk, 190)
    -- Regalbrett: Brettdicke und Seile zur Decke
    local rt = Z5.shelf
    for i = rt.from, rt.to - 1 do
      local a, b = rt.segs[i], rt.segs[i + 1]
      if a.apart > 0.5 then
        local h = a.hw + 0.45
        for side = -1, 1, 2 do
          local x0, z0 = a.wx + a.rx * h * side, a.wz + a.rz * h * side
          local x1, z1 = b.wx + b.rx * h * side, b.wz + b.rz * h * side
          if side > 0 then x0, z0, x1, z1 = x1, z1, x0, z0 end
          local y0, y1 = (side > 0) and b.wy or a.wy, (side > 0) and a.wy or b.wy
          r3d.add_quad(x1, y1 + 0.5, z1, x0, y0 + 0.5, z0, x0, y0 - 1.0, z0, x1, y1 - 1.0, z1, col.plankSd, 200, 1)
        end
        local al, ar = a.hw + 0.45, b.hw + 0.45
        r3d.add_quad(b.wx - b.rx * ar, b.wy - 1, b.wz - b.rz * ar, b.wx + b.rx * ar, b.wy - 1, b.wz + b.rz * ar,
                     a.wx + a.rx * al, a.wy - 1, a.wz + a.rz * al, a.wx - a.rx * al, a.wy - 1, a.wz - a.rz * al, col.plankSd, 200, 1)
      end
    end
    for _, u in ipairs(HANG_SEGS) do
      local s = rt.segs[rt.from + floor((rt.to - rt.from) * u)]
      for side = -1, 1, 2 do
        local x, z = s.wx + s.rx * (s.hw + 0.7) * side, s.wz + s.rz * (s.hw + 0.7) * side
        box(x - 0.3, s.wy - 1.2, z - 0.3, x + 0.3, CEIL, z + 0.3, col.sisal, col.sisal, col.sisal, col.sisal, 190, 60)
      end
    end
  end

  local function planEvents()
    local EV = G.EVENTS
    local function pillow(seg, lanes, phase)
      EV.drop({ kind = "pillow", seg = seg, lanes = lanes, period = 5.2, phase = phase, warn = 1.5, lie = 2.4, h = 2.6, low = true,
                turnY = phase, hitTxt = "KISSEN AUF DIE OHREN!", okTxt = "KISSEN AUSGEWICHEN!" })
    end
    local function slipper(seg, lanes, phase)
      EV.stomp({ kind = "slipper", seg = seg, lanes = lanes, period = 1.5, phase = phase, h = 3.0, half = 0.36,
                 hitTxt = "UNTER DEN PANTOFFEL GERATEN!", okTxt = "AN FRAUCHEN VORBEIGEWUSELT!" })
    end
    EV.plan({
      mid = {
        say = "Kissenschlacht! Achte auf die Schatten!",
        run = function()
          pillow(62, { -0.5, 0.4, 0.0 }, 0.0); pillow(80, { 0.45, -0.1, -0.55 }, 1.9)
          pillow(252, { 0.5, -0.5, 0.0 }, 3.2); pillow(264, { -0.4, 0.1, 0.55 }, 0.8)
          pillow(376, { 0.0, 0.5, -0.5 }, 2.4)
        end,
        stop = function() EV.remove("pillow") end,
      },
      final = {
        say = "Frauchen kommt heim! Vorsicht, Pantoffeln!",
        sayShort = "Frauchen kommt heim! Pantoffeln und Kissen!",
        run = function()
          slipper(198, { -0.75, 0.0, 0.7, 0.0 }, 0.0); slipper(203, { 0.0, 0.7, 0.0, -0.75 }, 0.75)
          slipper(452, { 0.7, 0.05, -0.7, 0.05 }, 0.4); slipper(457, { 0.05, -0.7, 0.05, 0.7 }, 1.15)
        end,
      },
    })
  end

  --- Minimap-Hintergrund: Sofa, Tisch, Kratzbaum, TV-Wand.
  function Z5.drawMinimapDecor()
    if not Z5.mapXf then return end
    local function r(x0, z0, x1, z1, c)
      local ax, ay = Z5.mapXf(x0, z1)
      local bx, by = Z5.mapXf(x1, z0)
      gfx.rect(floor(ax), floor(ay), max(1, floor(bx - ax)), max(1, floor(by - ay)), c)
    end
    r(26, 4, 102, 200, C.z5TunSofaBg)        -- L-Sofa
    r(102, 4, 180, 76, C.z5TunSofaBg)
    r(129, 192, 193, 336, C.kibble)          -- Esstisch
    r(286, 96, 320, 190, C.silverDk)         -- TV-Bank
    r(286, 190, 320, 248, C.shadow)          -- Kommode
    local cx, cy = Z5.mapXf(29, 297)         -- Kratzbaum
    gfx.circle(floor(cx), floor(cy), 3, C.white)
  end

  function G.buildZoomies3D()
    G.use3d = true
    G.roadTop = 0.45
    G.SEG_LEN = 480
    G.NUM_SEGS = NUM_SEGS
    G.TRACK_LEN = G.NUM_SEGS * G.SEG_LEN
    if r3d.set_res then r3d.set_res(G.res3dMode) end
    r3d.clear()
    G.M3.applySun(G.TRACKS[G.trackIdx])
    if r3d.set_sky_pano then r3d.set_sky_pano(nil) end
    Z5.loadAssets()
    initColors()
    initTextures()
    R3H.props = {}

    local segs = buildSegments()
    G.segs = segs
    G.boxRespawn = {}
    G.dynObs = {}
    setupFeatures(segs)
    if r3d.set_track_spline then r3d.set_track_spline(segs, G.SEG_LEN) end
    addRoutes()
    planEvents()

    buildRoom()
    buildWest()
    buildNorth()
    buildEast()
    buildSouthAndCenter()
    buildRoad(segs)
    paintRoutes()

    local sc = min(64 / ROOM_W, 60 / ROOM_D)
    local ox, oy = 556 + (68 - ROOM_W * sc) * 0.5, 75
    Z5.mapXf = function(wx, wz) return ox + wx * sc, oy - wz * sc end
    local mapPts = {}
    G.mapPts = mapPts
    for i = 1, NUM_SEGS do
      local x, y = Z5.mapXf(segs[i].wx, segs[i].wz)
      mapPts[i] = { x = x, y = y }
    end
    if r3d.set_fog then r3d.set_fog(70.0, 0.30, 190) end
    if r3d.finalize then r3d.finalize() end
  end

  -- Registrierung der Track-Hooks
  local tm = G.TRACKS[5]
  tm.build = function() G.buildZoomies3D() end
  tm.loadAssets = Z5.loadAssets
  tm.unloadAssets = Z5.unloadAssets
  tm.drawMinimapDecor = Z5.drawMinimapDecor
  tm.drawDecorWorld = Z5.drawDecorWorld
  tm.zoneNames = {
    "TV-BANK & VINYL", "UNTERM ESSTISCH", "KRATZBAUM-ECKE", "SOFA-UNTERWELT",
    "HOLZBRETT-RAMPE", "ESSTISCH-SKYWAY", "KRATZBAUM-GIPFEL", "ROTES L-SOFA",
  }
  tm.zoneCallouts = {
    [1] = "BUEGELBRETT HOCH AUF DIE TV-BANK!",
    [2] = "AB UNTER DEN ESSTISCH!",
    [3] = "SCHARF UM DEN KRATZBAUM!",
    [4] = "TUNNEL UNTERM ROTEN SOFA!",
    [5] = "HOCH AUF DEN ESSTISCH!",
    [6] = "UEBER DEN ESSTISCH! VORSICHT, WASSERGLAS!",
    [7] = "BUECHER-KICKER: AB AUF DEN KRATZBAUM!",
    [8] = "SOFA, FENSTER & KISSEN-RUTSCHE!",
  }
end
