-- Lola-Kart 3D · Strecke 9: "Katzen-Grand-Prix"
--
-- Ein Grand Prix, von Katzen fuer Katzen gebaut, an einem sonnigen Nachmittag im Garten:
--   Start-Ziel-Gerade mit Kratzbaum-Tribuene und Boxengasse (Futternapf-Turbo) -> Schnurr-Schikane
--   -> Gurken-Kurve mit Katzenklo-Kiesbett -> Katzenminze-Wiese -> Goldfisch-Schanze mit Gleitschirm
--   -> Gartenhuette mit Katzenklappe -> Dobby-Allee (Saugroboter) -> Zielkurve.
--
-- Was sich bewegt und je Runde wechselt (K9.update, ueber den Track-Hook `update`):
--   * Laserpunkt: huscht ueber einen Abschnitt, Treffer gibt Turbo. Jede Runde ein anderer Abschnitt.
--   * Dobby: Saugroboter faehrt in der Dobby-Allee hin und her (dynamisches Hindernis, G.dynObs).
--   * Runde 2: Katzenklappe offen (Schleichweg mit Turbo durch die Huette), Wollknaeuel rollt quer
--     durch die Schikane.
--   * Runde 3: Sommerregen, Regenwuermer kriechen ueber die Strecke. Wer einen faengt, bekommt Turbo.
--   * Statisch: Katzenminze (Turbo, danach rutschig), Gurke (Schreck-Hopser), Pfuetzen vom Rasensprenger.
--
-- Aufbau dieses Moduls (alles strecken-lokal im Namensraum G.K9):
--   1. Konstanten & Kontrollpunkte
--   2. Asset-Verwaltung (Sprites, 32x32-Texturen)
--   3. Streckenbau G.buildCatGP3D(): Spline, Merkmale, Rasen, Teich, Fahrbahn, Bauten, Deko
--   4. Laufzeit: Rundenwechsel, Laser, Dobby, Wuermer, Katzenklappe (K9.update)
--   5. Laufzeit-Deko: Laser, Fans, Goldfische, Wuermer, Klappe, Regen, Minimap
--
-- Die Registrierung in G.TRACKS (Name, Texte, Zonen, Hooks, Sprueche) steht in
-- data/track9_catgp_data.lua.
return function(G)
  local C, R3H = G.C, G.R3H
  local floor, sqrt, sin, cos, abs, min, max = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max
  local clamp = G.clamp

  local K9 = {}
  G.K9 = K9

  ---------------------------------------------------------------------------
  -- 1. Konstanten & Kontrollpunkte
  ---------------------------------------------------------------------------
  local NUM_SEGS = 440    -- ~3 Welt-Einheiten pro Segment (wie Strecke 6-8)
  K9.NUM_SEGS = NUM_SEGS

  -- Kontrollpunkte in Welt-Einheiten { x, z }, gleichmaessig nach Bogenlaenge verteilt
  -- (erzeugt aus Schluesselpunkten, damit die Weltgeschwindigkeit nicht schwankt). Flacher Garten.
  local CPS = {
    { 82.4, 144.0 }, { 82.6, 174.2 }, { 82.5, 204.2 }, { 82.4, 234.7 },
    { 82.4, 264.9 }, { 82.4, 295.2 }, { 82.3, 325.8 }, { 81.6, 356.2 },
    { 82.2, 386.3 }, { 88.4, 415.9 }, { 93.6, 445.5 }, { 82.2, 473.6 },
    { 74.2, 502.2 }, { 82.9, 531.0 }, { 96.5, 558.0 }, { 113.3, 583.4 },
    { 136.1, 603.1 }, { 163.4, 616.0 }, { 193.3, 615.9 }, { 220.5, 603.0 },
    { 235.9, 577.3 }, { 241.1, 547.5 }, { 241.4, 517.3 }, { 251.2, 488.7 },
    { 258.7, 459.7 }, { 248.9, 431.2 }, { 246.7, 401.5 }, { 258.0, 373.4 },
    { 265.4, 344.1 }, { 269.5, 314.1 }, { 271.8, 284.1 }, { 272.8, 253.8 },
    { 273.5, 223.4 }, { 272.7, 193.0 }, { 269.3, 162.9 }, { 260.4, 134.2 },
    { 244.7, 108.2 }, { 222.3, 88.0 }, { 195.8, 73.4 }, { 167.0, 63.6 },
    { 137.1, 59.6 }, { 107.5, 64.4 }, { 85.6, 84.7 }, { 79.5, 113.9 },
  }
  local NCP = #CPS

  -- Zonen als Kontrollpunkt-Bereiche (Anfang jeder Zone) und halbe Fahrbahnbreite je Zone
  local ZONE_START = { 1.0, 10.4, 16.2, 22.6, 29.4, 34.6, 38.5, 42.8 }
  local ZONE_HW    = { 7.4, 6.6, 6.8, 6.8, 6.6, 7.0, 7.0, 7.2 }

  -- Streckenmerkmale (Kontrollpunkt-Positionen)
  local KICK_START, KICK_LIP, GAP_END = 29.7, 30.45, 33.75   -- Goldfisch-Schanze
  local CATNIP_A, CATNIP_B, RAUSCH_B  = 23.3, 25.6, 27.6      -- Katzenminze-Belag, danach rutschig
  local SHED_A, SHED_B                = 35.6, 36.9            -- Gartenhuette ueber der rechten Haelfte
  local SHED_DIV                      = 0.12                  -- Spur der Trennwand in der Huette
  local DOBBY_A, DOBBY_B              = 38.4, 42.9            -- Patrouille des Saugroboters
  local GURKE_CP                      = 19.4                  -- Gurke am Kurveninnenrand
  local YARN_CP                       = 12.8                  -- Wollknaeuel (Runde 2)
  local LASER_ZONES = { { 3.0, 7.6 }, { 39.0, 42.4 }, { 23.6, 27.4 } }   -- je Runde 1, 2, 3
  local GROUND_Y, POND_Y = 0.0, -1.3

  ---------------------------------------------------------------------------
  -- 2. Asset-Verwaltung
  ---------------------------------------------------------------------------
  local SPRITE_FILES = {
    pano6       = "sprites/pano_track6.png",          -- Sommerhimmel (geteilt mit Strecke 6)
    k9Pine      = "sprites/prop_tree_pine.png",
    k9CatTree   = "sprites/prop_k9_cattree.png",
    k9FansA     = "sprites/prop_k9_fans_a.png",
    k9FansB     = "sprites/prop_k9_fans_b.png",
    k9FansC     = "sprites/prop_k9_fans_c.png",
    k9Cucumber  = "sprites/prop_k9_cucumber.png",
    k9Worm      = "sprites/prop_k9_worm.png",
    k9Laser     = "sprites/prop_k9_laser.png",
    k9Catnip    = "sprites/prop_k9_catnip.png",
    k9Fish      = "sprites/prop_k9_fish.png",
    k9Bowl      = "sprites/prop_k9_bowl.png",
    k9Banner    = "sprites/prop_k9_banner.png",
    k9SignSchikane = "sprites/prop_k9_sign_schikane.png",
    k9SignGurke    = "sprites/prop_k9_sign_gurke.png",
    k9SignMinze    = "sprites/prop_k9_sign_minze.png",
    k9SignTeich    = "sprites/prop_k9_sign_teich.png",
    k9FlapClosed   = "sprites/prop_k9_flap_closed.png",
    k9FlapOpen     = "sprites/prop_k9_flap_open.png",
    k9Gnome     = "sprites/prop_k9_gnome.png",
    k9Sunflower = "sprites/prop_k9_sunflower.png",
    yarn        = "sprites/prop_k9_yarn.png",
  }

  --- Laedt alle Sprites der Strecke (idempotent).
  function K9.loadAssets()
    local spr = R3H.spr
    if spr.k9Ready then return end
    spr.k9Ready = true
    spr.glider = spr.glider or gfx.load_sprite("sprites/prop_glider.png")
    -- Dauerhaft geladene Standard-Sprites direkt wiederverwenden (spart Slots & PSRAM)
    spr.k9Tree  = G.sprTree
    spr.k9Bush  = G.sprBush
    spr.k9Tires = G.sprTires
    for i, d in ipairs(G.DRIVERS) do
      if d.id == "dobby" then spr.dobby = G.sprDrvFront[i]; break end
    end
    for key, path in pairs(SPRITE_FILES) do
      spr[key] = spr[key] or gfx.load_sprite(path)
    end
  end

  --- Gibt alle strecken-eigenen Sprites wieder frei (permanente Aliase nur entkoppeln).
  function K9.unloadAssets()
    local spr = R3H.spr
    if not spr.k9Ready then return end
    spr.k9Ready = false
    spr.k9Tree, spr.k9Bush, spr.k9Tires, spr.dobby = nil, nil, nil, nil
    for key in pairs(SPRITE_FILES) do
      if spr[key] and gfx.free_sprite then gfx.free_sprite(spr[key]) end
      spr[key] = nil
    end
  end

  -- Texturslots 1..16
  local TX = {
    ASPHALT = 1, LAWN = 2, GRAVEL = 3, WATER = 4, WOOD = 5, CARTON = 6, CATNIP = 7, HEDGE = 8,
    TURBO = 16,
  }
  K9.TX = TX

  local function initTextures()
    if not (r3d and r3d.gen_tex) then return end
    local function tex(slot, file, preset, cA, cB)
      local ok = r3d.load_tex and r3d.load_tex(slot, file)
      if not ok then r3d.gen_tex(slot, preset, cA, cB) end
    end
    tex(TX.ASPHALT, "sprites/tex_k9_asphalt.png", "asphalt",  gfx.rgb(78, 82, 92),    gfx.rgb(96, 100, 110))
    tex(TX.LAWN,    "sprites/tex_k9_lawn.png",    "lawn",     gfx.rgb(86, 168, 70),   gfx.rgb(104, 186, 80))
    tex(TX.GRAVEL,  "sprites/tex_k9_gravel.png",  "sand",     gfx.rgb(226, 212, 186), gfx.rgb(196, 180, 150))
    tex(TX.WATER,   "sprites/tex_k9_water.png",   "water",    gfx.rgb(64, 140, 196),  gfx.rgb(150, 206, 240))
    tex(TX.WOOD,    "sprites/tex_k9_wood.png",    "wood",     gfx.rgb(170, 118, 70),  gfx.rgb(120, 80, 46))
    tex(TX.CARTON,  "sprites/tex_k9_carton.png",  "wood",     gfx.rgb(196, 150, 98),  gfx.rgb(170, 126, 80))
    tex(TX.CATNIP,  "sprites/tex_k9_catnip.png",  "lawn",     gfx.rgb(92, 150, 84),   gfx.rgb(186, 150, 236))
    tex(TX.HEDGE,   "sprites/tex_k9_hedge.png",   "hedge",    gfx.rgb(40, 110, 52),   gfx.rgb(70, 150, 70))
    -- Napf-Turbo: rot/weisse Chevrons
    r3d.gen_tex(TX.TURBO, "turbo_chevron", gfx.rgb(226, 52, 64), gfx.rgb(255, 240, 240))
    if r3d.set_tex_scroll then
      r3d.set_tex_scroll(TX.WATER, 0.0, 0.25)
      r3d.set_tex_scroll(TX.TURBO, 0.0, -2.50)
    end
  end

  local col = {}
  local function initColors()
    col.asphalt  = gfx.rgb(196, 198, 206)
    col.kerbR    = gfx.rgb(226, 52, 64)
    col.kerbW    = gfx.rgb(246, 246, 246)
    col.line     = gfx.rgb(250, 250, 250)
    col.lawn     = gfx.rgb(236, 246, 230)
    col.lawnDk   = gfx.rgb(70, 140, 60)
    col.water    = gfx.rgb(220, 236, 250)
    col.stone    = gfx.rgb(150, 150, 160)
    col.stoneDk  = gfx.rgb(110, 110, 122)
    col.lily     = gfx.rgb(70, 160, 76)
    col.carton   = gfx.rgb(236, 226, 214)
    col.cartonDk = gfx.rgb(150, 108, 66)
    col.wood     = gfx.rgb(236, 226, 214)
    col.woodDk   = gfx.rgb(116, 76, 44)
    col.roof     = gfx.rgb(170, 60, 56)
    col.roofDk   = gfx.rgb(120, 40, 40)
    col.plush    = gfx.rgb(176, 150, 214)
    col.plushDk  = gfx.rgb(124, 102, 168)
    col.seat     = gfx.rgb(64, 136, 230)
    col.seatDk   = gfx.rgb(36, 84, 160)
    col.pit      = gfx.rgb(160, 164, 174)
    col.litter   = gfx.rgb(240, 236, 226)
    col.litterBox = gfx.rgb(90, 180, 200)
    col.gravel   = gfx.rgb(236, 228, 210)
    col.puddle   = gfx.rgb(200, 226, 250)
    col.dark     = gfx.rgb(40, 40, 50)
    col.gold     = gfx.rgb(250, 204, 60)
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
  K9.segAt = segAt

  local function zoneOf(cpf)
    local z = 1
    for k = 1, #ZONE_START do
      if cpf >= ZONE_START[k] then z = k end
    end
    return z
  end

  --- Ruft fn(seg, index) fuer alle Segmente von cpA bis cpB (inklusive) auf.
  local function rangeSegs(segs, cpA, cpB, fn)
    local a, b = segAt(cpA), segAt(cpB)
    local i = a
    while true do
      fn(segs[i], i)
      if i == b then break end
      i = (i % NUM_SEGS) + 1
    end
  end

  --- Weltposition am Segment i mit Querversatz `lane` (-1 = linker, 1 = rechter Rand) plus `extra`
  --- Welteinheiten nach aussen (Vorzeichen von lane).
  local function sidePos(s, lane, extra)
    local off = s.hw * lane + (extra or 0) * ((lane < 0) and -1 or 1)
    return s.wx + s.rx * off, s.wz + s.rz * off
  end

  --- Flache Ellipse (Achteck-Faecher), z. B. Seerosenblatt oder Pfuetze.
  local function flatDisc(cx, y, cz, rx, rz, c, maxD, flags)
    local n = 8
    for k = 0, n - 1 do
      local a0, a1 = k / n * 2 * math.pi, (k + 1) / n * 2 * math.pi
      r3d.add_tri(cx, y, cz, cx + cos(a1) * rx, y, cz + sin(a1) * rz, cx + cos(a0) * rx, y, cz + sin(a0) * rz,
                  c, maxD, flags or 1)
    end
  end

  function G.buildCatGP3D()
    G.use3d = true
    G.SEG_LEN = 480
    G.NUM_SEGS = NUM_SEGS
    G.TRACK_LEN = G.NUM_SEGS * G.SEG_LEN
    if r3d.set_res then r3d.set_res(G.res3dMode) end
    r3d.clear()
    K9.loadAssets()
    initColors()
    initTextures()
    R3H.props = {}
    local spr = R3H.spr
    if r3d.set_sky_pano then
      r3d.set_sky_pano(spr.pano6, gfx.rgb(110, 180, 240), gfx.rgb(84, 148, 58), 0.02)
    end

    -----------------------------------------------------------------------
    -- 3a) Spline & Segmente
    -----------------------------------------------------------------------
    local segs = {}
    G.segs = segs
    G.boxRespawn = {}
    G.vacuums = {}
    G.dynObs = {}
    for i = 1, NUM_SEGS do
      local f = ((i - 1) / NUM_SEGS) * NCP
      local idx = floor(f)
      local t = f - idx
      local p0 = CPS[((idx - 1) % NCP) + 1]
      local p1 = CPS[(idx % NCP) + 1]
      local p2 = CPS[((idx + 1) % NCP) + 1]
      local p3 = CPS[((idx + 2) % NCP) + 1]
      local wx, wz = catmull(p0, p1, p2, p3, t, 1), catmull(p0, p1, p2, p3, t, 2)
      local cpf = f + 1
      local zone = zoneOf(cpf)
      segs[i] = {
        wx = wx, wy = GROUND_Y, wz = wz, hw = ZONE_HW[zone],
        tx = 0, ty = 0, tz = 1, rx = 1, rz = 0, yaw = 0, ds = 3.0, dYaw = 0,
        curve = 0, y = 0, propL = 0, propR = 0,
        boost = false, boostLane = 0, puddle = false, puddleLane = 0,
        jumpRamp = false, rampLane = 0, glide = false, gap = false, jumpId = nil, launchBoost = false,
        hasBoxes = false, zone = zone, tunnel = 0, cpf = cpf,
        solidGround = true,   -- flacher Rasen neben der Fahrbahn: kein Absturz
      }
    end
    -- Goldfisch-Schanze: Flugphase (Gleiter) und Absprung-Keil. Vor der Tangentenberechnung,
    -- weil der Keil die Hoehen aendert.
    rangeSegs(segs, KICK_LIP + 0.05, GAP_END, function(s)
      s.glide = true; s.gap = true; s.jumpId = 1; s.solidGround = false
    end)
    local Kicker = game.load_module("tracks/jump_kicker.lua")
    local kick = Kicker.shape(segs, NUM_SEGS, { start = segAt(KICK_START), lip = segAt(KICK_LIP), height = 3.4,
                                                fade = 8, jumpId = 1 })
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
      cur.y = cur.wy * 25.0
    end
    for i = 1, NUM_SEGS do
      local dYaw = wrapAngle(segs[(i % NUM_SEGS) + 1].yaw - segs[i].yaw)
      segs[i].dYaw = dYaw
      segs[i].curve = clamp(dYaw * 24.0, -4.4, 4.4)
    end

    -----------------------------------------------------------------------
    -- 3b) Streckenmerkmale
    -----------------------------------------------------------------------
    R3H.jumps = {
      [1] = { respawnSeg = segAt(28.6), minSpd = 0.0, landHalfX = 1.30, missTxt = "Platsch! Zurueck vor die Schanze!" },
    }
    -- Katzenminze: eigener Belag, zwei Turbo-Felder, danach rutschig (Rausch)
    rangeSegs(segs, CATNIP_A, CATNIP_B, function(s) s.catnip = true end)
    rangeSegs(segs, CATNIP_B + 0.05, RAUSCH_B, function(s) s.slippery = true end)
    -- Gurke: Schreck-Hopser nur wer dicht an ihr vorbeifaehrt
    do
      local gi = segAt(GURKE_CP)
      local s = segs[gi]
      local inner = (s.dYaw > 0) and 1 or -1
      s.jumpRamp = true; s.rampLane = inner * 0.62; s.rampHalf = 0.30; s.rampTxt = "IIIH! EINE GURKE!"
      K9.gurke = { seg = gi, lane = inner * 0.86 }
    end
    -- Gartenhuette: Schleichweg-Spur rechts der Trennwand (Klappe zu = Wand, siehe K9.setLapState)
    K9.shedSegs = {}
    rangeSegs(segs, SHED_A, SHED_B, function(s, i)
      s.shed = true
      K9.shedSegs[#K9.shedSegs + 1] = i
    end)
    -- Item-Boxen, Napf-Turbo (Boxengasse) und weitere Turbos, Rasensprenger-Pfuetzen
    G.boxSegs = {}
    for _, cp in ipairs({ 2.2, 6.6, 12.0, 15.6, 21.0, 27.0, 34.6, 38.6, 41.4 }) do
      local si = segAt(cp)
      G.boxSegs[#G.boxSegs + 1] = si
      segs[si].hasBoxes = true
    end
    for _, b in ipairs({ { 5.0, 0.62 }, { 5.3, 0.62 }, { 24.0, 0.0 }, { 24.8, -0.32 }, { 36.0, 0.58 }, { 36.4, 0.58 },
                         { 17.6, -0.3 }, { 43.6, 0.25 } }) do
      local s = segs[segAt(b[1])]
      s.boost = true; s.boostLane = b[2]
    end
    for _, d in ipairs({ { 20.6, 0.32 }, { 40.4, -0.30 }, { 9.0, -0.35 } }) do
      local s = segs[segAt(d[1])]
      s.puddle = true; s.puddleLane = d[2]
    end
    -- Schatten unter dem Sprung auf dem Teichwasser
    for i = 1, NUM_SEGS do
      if segs[i].gap then segs[i].shadowY = POND_Y + 0.2 end
    end
    if r3d.set_track_spline then r3d.set_track_spline(segs, G.SEG_LEN) end

    -- Bounding Box der Strecke (fuer Rasen, Hecke, Minimap)
    local mnx, mxx, mnz, mxz = 1e9, -1e9, 1e9, -1e9
    for i = 1, NUM_SEGS do
      local s = segs[i]
      mnx, mxx = min(mnx, s.wx), max(mxx, s.wx)
      mnz, mxz = min(mnz, s.wz), max(mxz, s.wz)
    end

    -- Teich: Rechteck um die Flugbahn
    local pond = { x0 = 1e9, x1 = -1e9, z0 = 1e9, z1 = -1e9 }
    for i = 1, NUM_SEGS do
      local s = segs[i]
      if s.gap then
        pond.x0, pond.x1 = min(pond.x0, s.wx - 16), max(pond.x1, s.wx + 16)
        pond.z0, pond.z1 = min(pond.z0, s.wz + 2), max(pond.z1, s.wz - 2)
      end
    end
    K9.pond = pond

    -----------------------------------------------------------------------
    -- 3c) Rasen (grosse Kacheln, Loch fuer den Teich) und Heckenrand
    -----------------------------------------------------------------------
    local GX0, GX1 = floor((mnx - 70) / 24) * 24, floor((mxx + 94) / 24) * 24
    local GZ0, GZ1 = floor((mnz - 70) / 24) * 24, floor((mxz + 94) / 24) * 24
    GX0, GZ0 = max(GX0, 6), max(GZ0, 6)
    K9.bounds = { GX0, GX1, GZ0, GZ1 }
    local CELL = 48
    for x = GX0, GX1 - 1, CELL do
      for z = GZ0, GZ1 - 1, CELL do
        local x1, z1 = min(x + CELL, GX1), min(z + CELL, GZ1)
        local inPond = (x1 > pond.x0 and x < pond.x1 and z1 > pond.z0 and z < pond.z1)
        if not inPond then
          R3H.addQuadTex(x, GROUND_Y, z1, x1, GROUND_Y, z1, x1, GROUND_Y, z, x, GROUND_Y, z, col.lawn, 260, 0, TX.LAWN, 4.0, 4.0)
        end
      end
    end
    -- Rasenstreifen rund um den Teich (schliesst das Kachel-Loch)
    do
      local px0, px1 = floor(pond.x0 / CELL) * CELL, floor(pond.x1 / CELL + 1) * CELL
      local pz0, pz1 = floor(pond.z0 / CELL) * CELL, floor(pond.z1 / CELL + 1) * CELL
      local function lawnRect(x0, z0, x1, z1)
        if x1 - x0 > 0.1 and z1 - z0 > 0.1 then
          R3H.addQuadTex(x0, GROUND_Y, z1, x1, GROUND_Y, z1, x1, GROUND_Y, z0, x0, GROUND_Y, z0, col.lawn, 260, 0, TX.LAWN,
                         (x1 - x0) / 12, (z1 - z0) / 12)
        end
      end
      lawnRect(px0, pz0, pond.x0, pz1)
      lawnRect(pond.x1, pz0, px1, pz1)
      lawnRect(pond.x0, pz0, pond.x1, pond.z0)
      lawnRect(pond.x0, pond.z1, pond.x1, pz1)
    end
    -- Teich: Wasser, Ufersteine, Seerosen
    R3H.addQuadTex(pond.x0, POND_Y, pond.z1, pond.x1, POND_Y, pond.z1, pond.x1, POND_Y, pond.z0, pond.x0, POND_Y, pond.z0,
                   col.water, 260, 1, TX.WATER, (pond.x1 - pond.x0) / 14, (pond.z1 - pond.z0) / 14)
    local function rimStone(x, z)
      r3d.add_box(x - 1.6, POND_Y - 0.5, z - 1.6, x + 1.6, GROUND_Y + 0.7, z + 1.6, col.stone, col.stoneDk, col.stone, col.stoneDk, 150, 61, 0)
    end
    for x = pond.x0, pond.x1, 6.5 do rimStone(x, pond.z0); rimStone(x, pond.z1) end
    for z = pond.z0 + 6.5, pond.z1 - 6.5, 6.5 do rimStone(pond.x0, z); rimStone(pond.x1, z) end
    -- Uferkante innen (Erdreich), damit der Rasen nicht ueber dem Wasser schwebt
    r3d.add_quad(pond.x0, GROUND_Y, pond.z0, pond.x1, GROUND_Y, pond.z0, pond.x1, POND_Y, pond.z0, pond.x0, POND_Y, pond.z0, col.stoneDk, 160, 1)
    r3d.add_quad(pond.x1, GROUND_Y, pond.z1, pond.x0, GROUND_Y, pond.z1, pond.x0, POND_Y, pond.z1, pond.x1, POND_Y, pond.z1, col.stoneDk, 160, 1)
    r3d.add_quad(pond.x0, GROUND_Y, pond.z1, pond.x0, GROUND_Y, pond.z0, pond.x0, POND_Y, pond.z0, pond.x0, POND_Y, pond.z1, col.stoneDk, 160, 1)
    r3d.add_quad(pond.x1, GROUND_Y, pond.z0, pond.x1, GROUND_Y, pond.z1, pond.x1, POND_Y, pond.z1, pond.x1, POND_Y, pond.z0, col.stoneDk, 160, 1)
    for k, lp in ipairs({ { 0.22, 0.18 }, { 0.78, 0.30 }, { 0.30, 0.66 }, { 0.70, 0.84 }, { 0.15, 0.90 } }) do
      local x = pond.x0 + (pond.x1 - pond.x0) * lp[1]
      local z = pond.z0 + (pond.z1 - pond.z0) * lp[2]
      flatDisc(x, POND_Y + 0.08, z, 2.6, 2.2, col.lily, 140, 1)
      if k % 2 == 1 then flatDisc(x + 0.8, POND_Y + 0.14, z - 0.4, 0.7, 0.7, C.pink, 110, 1) end
    end

    -- Hecke als Gartengrenze (kein Horizont-Loch)
    local function hedgeWall(xa, za, xb, zb)
      R3H.addQuadTex(xa, 9.0, za, xb, 9.0, zb, xb, -0.5, zb, xa, -0.5, za, col.lawn, 520, 1, TX.HEDGE,
                     sqrt((xb - xa) ^ 2 + (zb - za) ^ 2) / 10, 1.0)
    end
    local step = 72
    for x = GX0, GX1 - 1, step do
      hedgeWall(x, GZ0, min(x + step, GX1), GZ0)
      hedgeWall(min(x + step, GX1), GZ1, x, GZ1)
    end
    for z = GZ0, GZ1 - 1, step do
      hedgeWall(GX0, min(z + step, GZ1), GX0, z)
      hedgeWall(GX1, z, GX1, min(z + step, GZ1))
    end

    -----------------------------------------------------------------------
    -- 3d) Fahrbahn: Asphalt, Katzenminze, Start-Raster, Curbs, Linien, Pads, Kiesbett
    -----------------------------------------------------------------------
    local gurkeSide = nil
    for i = 1, NUM_SEGS do
      local s0, s1 = segs[i], segs[(i % NUM_SEGS) + 1]
      if not s0.gap then
        local hw0, hw1 = s0.hw, s1.hw
        local y0, y1 = s0.wy + 0.30, s1.wy + 0.30
        local l0x, l0z = s0.wx - s0.rx * hw0, s0.wz - s0.rz * hw0
        local r0x, r0z = s0.wx + s0.rx * hw0, s0.wz + s0.rz * hw0
        local l1x, l1z = s1.wx - s1.rx * hw1, s1.wz - s1.rz * hw1
        local r1x, r1z = s1.wx + s1.rx * hw1, s1.wz + s1.rz * hw1

        -- Belag: Start-Raster (Schachbrett), Katzenminze, sonst Asphalt
        if i <= 3 then
          for k = 0, 5 do
            local a, b = -1 + k / 3, -1 + (k + 1) / 3
            local cc = ((k + i) % 2 == 0) and C.white or col.dark
            local a0x, a0z = s0.wx + s0.rx * a * hw0, s0.wz + s0.rz * a * hw0
            local b0x, b0z = s0.wx + s0.rx * b * hw0, s0.wz + s0.rz * b * hw0
            local a1x, a1z = s1.wx + s1.rx * a * hw1, s1.wz + s1.rz * a * hw1
            local b1x, b1z = s1.wx + s1.rx * b * hw1, s1.wz + s1.rz * b * hw1
            r3d.add_quad(a1x,y1,a1z, b1x,y1,b1z, b0x,y0,b0z, a0x,y0,a0z, cc, 200, 1)
          end
        elseif s0.catnip then
          R3H.addQuadTex(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, col.lawn, 200, 1, TX.CATNIP, 1.0, 1.0)
        else
          R3H.addQuadTex(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, col.asphalt, 200, 1, TX.ASPHALT, 1.0, 1.0)
        end

        -- Raender: rot/weisse Curbs in Kurven und auf der Schanze, sonst weisse Randlinie auf dem Rasen
        local curvy = abs(s0.dYaw) > 0.022 or s0.launchBoost or (s0.kickBase ~= nil)
        local cw = curvy and 1.1 or 0.45
        local odd = (floor(i / 2) % 2 == 0)
        local cuCol = curvy and (odd and col.kerbR or col.kerbW) or col.line
        local ch = curvy and 0.18 or 0.05
        local lo0x, lo0z = l0x - s0.rx * cw, l0z - s0.rz * cw
        local ro0x, ro0z = r0x + s0.rx * cw, r0z + s0.rz * cw
        local lo1x, lo1z = l1x - s1.rx * cw, l1z - s1.rz * cw
        local ro1x, ro1z = r1x + s1.rx * cw, r1z + s1.rz * cw
        r3d.add_quad(lo1x,y1+ch,lo1z, l1x,y1,l1z, l0x,y0,l0z, lo0x,y0+ch,lo0z, cuCol, 130, 1)
        r3d.add_quad(r1x,y1,r1z, ro1x,y1+ch,ro1z, ro0x,y0+ch,ro0z, r0x,y0,r0z, cuCol, 130, 1)

        -- Mittellinie gestrichelt (nicht auf Start-Raster und Katzenminze)
        if i > 4 and (i % 4 == 0) and not s0.catnip and not s0.shed then
          local dw = 0.20
          r3d.add_quad(s1.wx-s1.rx*dw,y1+0.06,s1.wz-s1.rz*dw, s1.wx+s1.rx*dw,y1+0.06,s1.wz+s1.rz*dw,
                       s0.wx+s0.rx*dw,y0+0.06,s0.wz+s0.rz*dw, s0.wx-s0.rx*dw,y0+0.06,s0.wz-s0.rz*dw, col.line, 90, 1)
        end

        -- Turbo- und Pfuetzen-Felder
        if s0.boost or s0.launchBoost or s0.puddle then
          local ln = s0.boost and s0.boostLane or (s0.puddle and s0.puddleLane or 0.0)
          local half = s0.launchBoost and 0.72 or 0.36
          local pL, pR = ln - half, ln + half
          local m0lx, m0lz = s0.wx + s0.rx * (pL * hw0), s0.wz + s0.rz * (pL * hw0)
          local m0rx, m0rz = s0.wx + s0.rx * (pR * hw0), s0.wz + s0.rz * (pR * hw0)
          local m1lx, m1lz = s1.wx + s1.rx * (pL * hw1), s1.wz + s1.rz * (pL * hw1)
          local m1rx, m1rz = s1.wx + s1.rx * (pR * hw1), s1.wz + s1.rz * (pR * hw1)
          if s0.puddle then
            R3H.addQuadTex(m1lx,y1+0.10,m1lz, m1rx,y1+0.10,m1rz, m0rx,y0+0.10,m0rz, m0lx,y0+0.10,m0lz, col.puddle, 165, 1, TX.WATER, 1.0, 1.0)
          else
            R3H.addQuadTex(m1lx,y1+0.12,m1lz, m1rx,y1+0.12,m1rz, m0rx,y0+0.12,m0rz, m0lx,y0+0.12,m0lz, C.white, 175, 3, TX.TURBO, 1.0, 1.0)
          end
        end

        -- Reifenstapel an der Aussenseite enger Kurven
        if (i % 6 == 0) and abs(s0.dYaw) > 0.05 then
          local side = (s0.dYaw > 0) and -1 or 1
          local px, pz = sidePos(s0, side, 4.0)
          R3H.addProp(spr.k9Tires, px, GROUND_Y, pz, 2.4, 150, false)
        end
      end
    end
    Kicker.drawSides(segs, NUM_SEGS, kick, col.kerbR, col.kerbW)

    -- Kiesbett (Katzenklo) an der Aussenseite der Gurken-Kurve
    do
      local outer = -((segs[segAt(GURKE_CP)].dYaw > 0) and 1 or -1)
      gurkeSide = outer
      local a, b = segAt(17.4), segAt(21.4)
      local i = a
      while i ~= b do
        local s0, s1 = segs[i], segs[(i % NUM_SEGS) + 1]
        local i0x, i0z = sidePos(s0, outer, 1.2)
        local i1x, i1z = sidePos(s1, outer, 1.2)
        local o0x, o0z = sidePos(s0, outer, 11.0)
        local o1x, o1z = sidePos(s1, outer, 11.0)
        R3H.addQuadTex(i1x, 0.12, i1z, o1x, 0.12, o1z, o0x, 0.12, o0z, i0x, 0.12, i0z, col.gravel, 160, 1, TX.GRAVEL, 1.0, 1.0)
        if i % 2 == 0 then
          -- Katzenklo-Rand aussen (tuerkis)
          r3d.add_box(min(o0x, o1x) - 0.5, 0, min(o0z, o1z) - 0.5, max(o0x, o1x) + 0.5, 1.4, max(o0z, o1z) + 0.5,
                      col.litterBox, col.litterBox, col.litterBox, col.dark, 140, 61, 0)
        end
        i = (i % NUM_SEGS) + 1
      end
    end

    -----------------------------------------------------------------------
    -- 3e) Bauten: Karton-Startportal, Tribuene, Boxengasse, Gartenhuette
    -----------------------------------------------------------------------
    -- Karton-Startportal kurz hinter der Startlinie (Banner haengt frei unterhalb des Querbalkens)
    do
      local s = segs[segAt(1.35)]
      local lx, lz = sidePos(s, -1, 1.8)
      local rx_, rz_ = sidePos(s, 1, 1.8)
      local d = 1.6
      local function pillar(px, pz)
        R3H.addBoxTex(px - d, 0, pz - d, px + d, 12.2, pz + d, col.carton, col.carton, col.carton, col.cartonDk, 260, 61, 0, 0, TX.CARTON, 0.25)
      end
      pillar(lx, lz)
      pillar(rx_, rz_)
      -- Querbalken ueber dem Banner (y = 11.4 .. 12.8), damit nichts hinter dem Banner clippt
      local fx, fz = s.tx * 1.2, s.tz * 1.2
      R3H.addQuadTex(lx - fx, 12.8, lz - fz, rx_ - fx, 12.8, rz_ - fz, rx_ - fx, 11.4, rz_ - fz, lx - fx, 11.4, lz - fz,
                     col.carton, 260, 1, TX.CARTON, 4.0, 0.5)
      R3H.addQuadTex(lx + fx, 12.8, lz + fz, rx_ + fx, 12.8, rz_ + fz, rx_ + fx, 11.4, rz_ + fz, lx + fx, 11.4, lz + fz,
                     col.carton, 260, 1, TX.CARTON, 4.0, 0.5)
      r3d.add_quad(lx - fx, 12.8, lz - fz, rx_ - fx, 12.8, rz_ - fz, rx_ + fx, 12.8, rz_ + fz, lx + fx, 12.8, lz + fz, col.cartonDk, 260, 1)
      r3d.add_quad(lx - fx, 11.4, lz - fz, lx + fx, 11.4, lz + fz, rx_ + fx, 11.4, rz_ + fz, rx_ - fx, 11.4, rz_ - fz, col.cartonDk, 260, 1)
      R3H.addProp(spr.k9Banner, s.wx, 8.5, s.wz, 2.9, 260, false)
    end

    -- Kratzbaum-Tribuene links der Start-Ziel-Geraden: Sitzstufen, Kratzbaeume, Fans
    K9.fans = {}
    do
      local fanSpr = { spr.k9FansA, spr.k9FansB, spr.k9FansC }
      local k = 0
      local a, b = segAt(2.6), segAt(8.6)
      local i = a
      while i ~= b do
        local s0, s1 = segs[i], segs[(i % NUM_SEGS) + 1]
        if i % 2 == 0 then
          for step = 0, 2 do
            local inner, outer = 5.0 + step * 3.0, 8.0 + step * 3.0
            local y = 0.9 + step * 1.6
            local a0x, a0z = sidePos(s0, -1, inner)
            local b0x, b0z = sidePos(s0, -1, outer)
            local a1x, a1z = sidePos(segs[((i + 1) % NUM_SEGS) + 1], -1, inner)
            local b1x, b1z = sidePos(segs[((i + 1) % NUM_SEGS) + 1], -1, outer)
            local c = (step % 2 == 0) and col.seat or col.seatDk
            r3d.add_quad(a1x, y, a1z, b1x, y, b1z, b0x, y, b0z, a0x, y, a0z, c, 200, 1)
            r3d.add_quad(a0x, y, a0z, a1x, y, a1z, a1x, y - 1.6, a1z, a0x, y - 1.6, a0z, col.seatDk, 200, 1)
          end
        end
        if i % 8 == 0 then
          k = k + 1
          local px, pz = sidePos(s0, -1, 6.5 + (k % 3) * 3.0)
          K9.fans[#K9.fans + 1] = { x = px, y = 0.9 + (k % 3) * 1.6, z = pz, spr = fanSpr[(k % 3) + 1], ph = k * 1.3 }
        end
        if i % 14 == 3 then
          local px, pz = sidePos(s0, -1, 16.5)
          R3H.addProp(spr.k9CatTree, px, GROUND_Y, pz, 13.0, 240, (i % 28) == 3)
        end
        i = (i % NUM_SEGS) + 1
      end
    end

    -- Boxengasse rechts der Geraden: Asphaltstreifen, Karton-Garagen, Napf
    do
      local a, b = segAt(2.8), segAt(8.2)
      local i = a
      while i ~= b do
        local s0, s1 = segs[i], segs[(i % NUM_SEGS) + 1]
        local a0x, a0z = sidePos(s0, 1, 1.6)
        local b0x, b0z = sidePos(s0, 1, 8.5)
        local a1x, a1z = sidePos(s1, 1, 1.6)
        local b1x, b1z = sidePos(s1, 1, 8.5)
        R3H.addQuadTex(a1x, 0.22, a1z, b1x, 0.22, b1z, b0x, 0.22, b0z, a0x, 0.22, a0z, col.pit, 180, 1, TX.ASPHALT, 1.0, 1.0)
        if i % 5 == 0 then
          local gx, gz = sidePos(s0, 1, 12.0)
          R3H.addBoxTex(gx - 2.6, 0, gz - 2.6, gx + 2.6, 5.0, gz + 2.6, col.carton, col.carton, col.carton, col.cartonDk, 200, 61, 0, 0, TX.CARTON, 0.3)
        end
        i = (i % NUM_SEGS) + 1
      end
      local s = segs[segAt(5.15)]
      local nx, nz = sidePos(s, 1, 4.2)
      R3H.addProp(spr.k9Bowl, nx, GROUND_Y + 0.2, nz, 1.8, 160, false)
    end

    -- Gartenhuette ueber der rechten Fahrbahnhaelfte: Trennwand, Aussenwand, Dach, Front mit Klappe
    do
      local first, last = K9.shedSegs[1], K9.shedSegs[#K9.shedSegs]
      local H = 6.2
      for n = 1, #K9.shedSegs - 1 do
        local s0, s1 = segs[K9.shedSegs[n]], segs[K9.shedSegs[n + 1]]
        local d0x, d0z = s0.wx + s0.rx * SHED_DIV * s0.hw, s0.wz + s0.rz * SHED_DIV * s0.hw
        local d1x, d1z = s1.wx + s1.rx * SHED_DIV * s1.hw, s1.wz + s1.rz * SHED_DIV * s1.hw
        local o0x, o0z = sidePos(s0, 1, 1.6)
        local o1x, o1z = sidePos(s1, 1, 1.6)
        R3H.addQuadTex(d1x, H, d1z, d0x, H, d0z, d0x, 0, d0z, d1x, 0, d1z, col.wood, 200, 1, TX.WOOD, 1.0, 1.0)
        R3H.addQuadTex(o0x, H, o0z, o1x, H, o1z, o1x, 0, o1z, o0x, 0, o0z, col.wood, 200, 1, TX.WOOD, 1.0, 1.0)
        -- Satteldach
        local mx0, mz0 = (d0x + o0x) * 0.5, (d0z + o0z) * 0.5
        local mx1, mz1 = (d1x + o1x) * 0.5, (d1z + o1z) * 0.5
        r3d.add_quad(d1x - s1.rx * 0.6, H - 0.4, d1z - s1.rz * 0.6, mx1, H + 2.6, mz1, mx0, H + 2.6, mz0,
                     d0x - s0.rx * 0.6, H - 0.4, d0z - s0.rz * 0.6, col.roof, 220, 1)
        r3d.add_quad(mx1, H + 2.6, mz1, o1x + s1.rx * 0.6, H - 0.4, o1z + s1.rz * 0.6,
                     o0x + s0.rx * 0.6, H - 0.4, o0z + s0.rz * 0.6, mx0, H + 2.6, mz0, col.roofDk, 220, 1)
      end
      -- Frontwand mit Klappen-Oeffnung (Oeffnung zwischen Trennwand und Aussenwand, 3.6 hoch)
      local function front(s, sign)
        local d0x, d0z = s.wx + s.rx * SHED_DIV * s.hw, s.wz + s.rz * SHED_DIV * s.hw
        local o0x, o0z = sidePos(s, 1, 1.6)
        local mx, mz = (d0x + o0x) * 0.5, (d0z + o0z) * 0.5
        r3d.add_quad(d0x, H, d0z, o0x, H, o0z, o0x, 3.6, o0z, d0x, 3.6, d0z, col.woodDk, 200, 1)
        r3d.add_tri(d0x, H, d0z, mx, H + 2.6, mz, o0x, H, o0z, col.woodDk, 200, 1)
        return { x = mx, z = mz, s = s, sign = sign }
      end
      K9.flapFront = front(segs[first], -1)
      front(segs[last], 1)
      R3H.addProp(spr.k9Sunflower, K9.flapFront.x + segs[first].rx * 7, GROUND_Y, K9.flapFront.z + segs[first].rz * 7, 5.0, 160, false)
    end

    -----------------------------------------------------------------------
    -- 3f) Schilder, Pflanzen, Baeume, Gartenzwerg
    -----------------------------------------------------------------------
    local function signAt(sprKey, cp, side)
      local s = segs[segAt(cp)]
      local px, pz = sidePos(s, side, 3.0)
      R3H.addProp(spr[sprKey], px, GROUND_Y, pz, 3.6, 200, false)
    end
    signAt("k9SignSchikane", 10.2, 1)
    signAt("k9SignGurke", 16.0, gurkeSide or 1)
    signAt("k9SignMinze", 22.6, -1)
    signAt("k9SignTeich", 28.9, -1)
    if K9.gurke and spr.k9Cucumber then
      local gs = segs[K9.gurke.seg]
      local gx, gz = sidePos(gs, K9.gurke.lane, 0)
      R3H.addProp(spr.k9Cucumber, gx, GROUND_Y + 0.30, gz, 1.6, 160, false)
    end
    -- Katzenminze-Bueschel beidseits der Wiese
    rangeSegs(segs, CATNIP_A - 0.6, CATNIP_B + 0.6, function(s, i)
      if i % 3 == 0 then
        local side = (i % 6 == 0) and -1 or 1
        local px, pz = sidePos(s, side, 2.2 + (i % 4))
        R3H.addProp(spr.k9Catnip, px, GROUND_Y, pz, 2.2, 150, (i % 2) == 0)
      end
    end)
    -- Yarn-Pylone an den Schikanen-Scheiteln (statisch)
    for _, cp in ipairs({ 11.6, 12.9, 14.2 }) do
      local s = segs[segAt(cp)]
      local inner = (s.dYaw > 0) and 1 or -1
      local px, pz = sidePos(s, inner, 1.6)
      R3H.addProp(spr.yarn, px, GROUND_Y, pz, 1.6, 140, false)
    end
    -- Gartenzwerg mit Zielflagge, Sonnenblumen an der Zielkurve
    do
      local s = segs[segAt(44.6)]
      local px, pz = sidePos(s, 1, 3.5)
      R3H.addProp(spr.k9Gnome, px, GROUND_Y, pz, 3.0, 180, false)
      for k = 0, 3 do
        local s2 = segs[segAt(43.0 + k * 0.35)]
        local qx, qz = sidePos(s2, -1, 3.0 + (k % 2) * 2)
        R3H.addProp(spr.k9Sunflower, qx, GROUND_Y, qz, 5.0, 160, k % 2 == 0)
      end
    end
    -- Baeume und Bueschel: Raster ueber den Garten, mit Abstand zur Strecke
    do
      local function nearTrack(x, z, r)
        for i = 1, NUM_SEGS, 3 do
          local s = segs[i]
          local dx, dz = x - s.wx, z - s.wz
          if dx * dx + dz * dz < (s.hw + r) ^ 2 then return true end
        end
        return false
      end
      local function inPond(x, z)
        return x > pond.x0 - 6 and x < pond.x1 + 6 and z > pond.z0 - 6 and z < pond.z1 + 6
      end
      local rng = 7
      local function rnd()
        rng = (rng * 1103515245 + 12345) % 2147483648
        return rng / 2147483648
      end
      for x = GX0 + 18, GX1 - 18, 34 do
        for z = GZ0 + 18, GZ1 - 18, 34 do
          local jx, jz = x + (rnd() - 0.5) * 20, z + (rnd() - 0.5) * 20
          if not nearTrack(jx, jz, 18) and not inPond(jx, jz) then
            local r = rnd()
            if r < 0.40 then
              R3H.addProp(spr.k9Tree, jx, GROUND_Y, jz, 14 + rnd() * 5, 300, rnd() > 0.5)
            elseif r < 0.62 then
              R3H.addProp(spr.k9Pine, jx, GROUND_Y, jz, 16 + rnd() * 6, 300, false)
            elseif r < 0.86 then
              R3H.addProp(spr.k9Bush, jx, GROUND_Y, jz, 3.2, 200, rnd() > 0.5)
            end
          end
        end
      end
    end

    -----------------------------------------------------------------------
    -- 3g) Minimap, Nebel, Abschluss, Laufzeit-Zustand
    -----------------------------------------------------------------------
    local sc = min(64 / (mxx - mnx), 58 / (mxz - mnz))
    local ox = 554 + (68 - (mxx - mnx) * sc) * 0.5
    local oy = 75 - (62 - (mxz - mnz) * sc) * 0.5
    K9.mapXf = function(wx, wz) return ox + (wx - mnx) * sc, oy - (wz - mnz) * sc end
    local mapPts = {}
    G.mapPts = mapPts
    for i = 1, NUM_SEGS do
      local x, y = K9.mapXf(segs[i].wx, segs[i].wz)
      mapPts[i] = { x = x, y = y }
    end
    if r3d.set_fog then r3d.set_fog(70.0, 0.30, 150) end
    if r3d.finalize then r3d.finalize() end

    K9.resetRuntime()
  end

  ---------------------------------------------------------------------------
  -- 4. Laufzeit: Rundenwechsel, Laser, Dobby, Wuermer, Katzenklappe
  ---------------------------------------------------------------------------
  local DOBBY_SPEED = 360.0     -- Spiel-Einheiten/s (Karts: 1650 bei 50cc)
  local WORM_COUNT  = 12

  --- Setzt alle Laufzeit-Zustaende zurueck (bei jedem Streckenbau, also auch bei Rennstart).
  function K9.resetRuntime()
    local SL = G.SEG_LEN
    K9.lapState = 0
    K9.flapOpen = false
    K9.rain = false
    K9.worms = {}
    K9.announceAt, K9.announceTxt = nil, nil
    K9.laserCaughtLap = 0
    K9.laserZone = LASER_ZONES[1]
    -- Dobby faehrt in der Dobby-Allee hin und her
    local zA, zB = (segAt(DOBBY_A) - 0.5) * SL, (segAt(DOBBY_B) - 0.5) * SL
    K9.dobby = {
      kind = "dobby", seg = segAt(DOBBY_A), z = zA, amp = 0.42, spd = 0.9, phase = 0.0, low = false,
      h = 3.2, hitKey = "dobbyHit", okKey = "dobbyOk", hitTxt = "Dobby hat dich angesaugt!",
      okTxt = "Am Saugroboter vorbei!", alertedLap = 0, zA = zA, zB = zB, dir = 1,
    }
    G.dynObs[#G.dynObs + 1] = K9.dobby
    -- Wollknaeuel (nur Runde 2 in G.dynObs)
    local ys = segAt(YARN_CP)
    K9.yarn = {
      kind = "yarn", seg = ys, z = (ys - 0.5) * SL, amp = 0.85, spd = 1.5, phase = 0.6, low = true,
      h = 1.5, hitKey = "yarnHit", okKey = "yarnOk", hitTxt = "Im Wollknaeuel verheddert!",
      okTxt = "Ueber das Wollknaeuel!", alertedLap = 0,
    }
    K9.applyFlap(false)
  end

  --- Katzenklappe auf/zu: zu = Wand an der Trennspur (niemand kommt in die Huette),
  --- auf = Schleichweg rechts frei (Trennwand haelt K9.update pro Kart ein).
  function K9.applyFlap(open)
    K9.flapOpen = open
    for _, i in ipairs(K9.shedSegs or {}) do
      G.segs[i].wallR = open and 1.05 or (SHED_DIV - 0.06)
    end
  end

  local function hasDynObs(ob)
    for _, o in ipairs(G.dynObs) do
      if o == ob then return true end
    end
    return false
  end

  local function removeDynObs(ob)
    for k = #G.dynObs, 1, -1 do
      if G.dynObs[k] == ob then table.remove(G.dynObs, k) end
    end
  end

  --- Wuermer auf Rasen-nahe Abschnitte verteilen (Runde 3, nach dem Sommerregen).
  local function spawnWorms()
    K9.worms = {}
    local spots = { 4.2, 6.0, 8.0, 22.0, 26.2, 27.8, 37.8, 39.6, 41.0, 42.2, 43.6, 44.4 }
    for k = 1, min(WORM_COUNT, #spots) do
      K9.worms[k] = {
        seg = segAt(spots[k]), x = ((k * 37) % 100) / 100 * 1.4 - 0.7,
        vx = ((k % 2 == 0) and 1 or -1) * (0.10 + (k % 3) * 0.04), alive = true, ph = k * 0.9,
      }
    end
  end

  --- Stellt die Zustaende fuer Runde `lap` her und kuendigt Wechsel an.
  function K9.setLapState(lap, now)
    K9.lapState = lap
    K9.laserZone = LASER_ZONES[clamp(lap, 1, #LASER_ZONES)]
    K9.applyFlap(lap == 2)
    if lap == 2 then
      if not hasDynObs(K9.yarn) then G.dynObs[#G.dynObs + 1] = K9.yarn end
      K9.announceTxt = "RUNDE 2: KATZENKLAPPE OFFEN! WOLLKNAEUEL ROLLT!"
    else
      removeDynObs(K9.yarn)
    end
    if lap >= 3 and not K9.rain then
      K9.rain = true
      spawnWorms()
      K9.announceTxt = "LETZTE RUNDE: SOMMERREGEN! DIE WUERMER KOMMEN!"
    end
    if lap > 1 and K9.announceTxt then K9.announceAt = now + 1.8 end
  end

  local function segDist(a, b)
    local d = abs(a - b)
    if d > G.TRACK_LEN * 0.5 then d = G.TRACK_LEN - d end
    return d
  end

  --- Laserpunkt-Position (Spiel-z, Querlage) zur Zeit `now`.
  function K9.laserPos(now)
    local zA, zB = segAt(K9.laserZone[1]), segAt(K9.laserZone[2])
    local n = (zB - zA) % NUM_SEGS
    local p = 0.5 + 0.5 * sin(now * 0.55)
    local si = ((zA - 1 + floor(n * p)) % NUM_SEGS) + 1
    local x = sin(now * 2.1) * 0.55 + sin(now * 5.3 + 1.0) * 0.15
    return (si - 0.5) * G.SEG_LEN, x, si
  end

  --- Je Physikschritt: Rundenwechsel, Dobby, Laser, Wuermer, Katzenklappe.
  function K9.update(dt, now, pl)
    if not G.segs then return end
    local lap = pl and pl.lap or 1
    if lap ~= K9.lapState then K9.setLapState(lap, now) end
    if K9.announceAt and now >= K9.announceAt then
      G.showBubble(K9.announceTxt, 2.2, G.C.gold)
      K9.announceAt, K9.announceTxt = nil, nil
    end

    -- Dobby: hin und her durch die Dobby-Allee, die Querlage pendelt (evalDynObsX).
    -- Hat er gerade jemanden umgesaugt, erschrickt er und flitzt kurz davon (sonst trifft er
    -- das langsam wieder anfahrende Kart gleich noch einmal).
    local db = K9.dobby
    if db then
      if pl and (pl.spinTimer or 0) > 0 and segDist(pl.z, db.z) < 240 and (db.flee or 0) <= 0 then
        db.dir = (db.z >= pl.z) and 1 or -1
        db.flee = 2.5
      end
      local spd = DOBBY_SPEED
      if (db.flee or 0) > 0 then
        db.flee = db.flee - dt
        spd = DOBBY_SPEED * 3.2
      end
      db.z = db.z + db.dir * spd * dt
      if db.z > db.zB then db.z, db.dir = db.zB, -1 elseif db.z < db.zA then db.z, db.dir = db.zA, 1 end
      db.seg = (floor(db.z / G.SEG_LEN) % NUM_SEGS) + 1
    end

    local racers = G.racers or {}
    -- Laserpunkt: wer ihn trifft, bekommt Turbo (einmal je Runde und Kart)
    if K9.laserCaughtLap ~= lap then
      local lz, lx = K9.laserPos(now)
      for _, r in ipairs(racers) do
        if (r._k9LaserLap ~= lap) and segDist(r.z, lz) < 90 and abs(r.x - lx) < 0.26 and (r.spinTimer or 0) <= 0 then
          r._k9LaserLap = lap
          r.boostTimer = max(r.boostTimer or 0, 2.15)
          if r.isPlayer then
            K9.laserCaughtLap = lap
            sfx.play("boost")
            G.spawnEmote(r, "star", 0.9)
            G.showBubble(G.trackQuip(r.drv, "laser", "LASERPUNKT ERWISCHT!"), 1.4, G.C.red)
          end
        end
      end
    end

    -- Regenwuermer (Runde 3): kriechen quer, der Spieler faengt sie
    if K9.rain then
      for _, w in ipairs(K9.worms) do
        if w.alive then
          w.x = w.x + w.vx * dt
          if w.x > 0.85 then w.x, w.vx = 0.85, -abs(w.vx) elseif w.x < -0.85 then w.x, w.vx = -0.85, abs(w.vx) end
          if pl and segDist(pl.z, (w.seg - 0.5) * G.SEG_LEN) < 80 and abs(pl.x - w.x) < 0.22 then
            w.alive = false
            pl.boostTimer = max(pl.boostTimer or 0, 1.35)
            sfx.play("milk")
            G.spawnEmote(pl, "cheer", 0.9)
            G.showBubble(G.trackQuip(pl.drv, "worm", "WURM!"), 1.2, G.C.pink)
          end
        end
      end
    end

    -- Katzenklappe: offene Huette trennt Schleichweg und Hauptspur je Kart.
    -- Zu: KI weicht rechtzeitig nach links aus. Auf: jede zweite KI nimmt den Schleichweg.
    local shedA, shedB = K9.shedSegs[1], K9.shedSegs[#K9.shedSegs]
    for ri, r in ipairs(racers) do
      local si = (floor(r.z / G.SEG_LEN) % NUM_SEGS) + 1
      local sg = G.segs[si]
      if sg and sg.shed then
        if K9.flapOpen then
          if r._k9Side == nil then r._k9Side = (r.x > SHED_DIV) and 1 or -1 end
          if r._k9Side > 0 then r.x = max(r.x, SHED_DIV + 0.10) else r.x = min(r.x, SHED_DIV - 0.08) end
        end
      else
        r._k9Side = nil
        if not r.isPlayer then
          local ahead = (shedA - si) % NUM_SEGS
          if ahead > 0 and ahead < 14 then
            if not K9.flapOpen then
              if (r.targetLane or 0) > -0.05 then r.targetLane = -0.45 end
            elseif ri % 2 == 0 then
              r.targetLane = 0.58
            end
          end
        end
      end
    end
  end

  ---------------------------------------------------------------------------
  -- 5. Laufzeit-Deko
  ---------------------------------------------------------------------------
  --- Weltbezogene Deko nach r3d.render(): Laserpunkt, Fans, Goldfische, Wuermer, Katzenklappe.
  function K9.drawDecorWorld(now)
    local spr = R3H.spr
    local camX, camY, camZ = G.cam3dX or 0, G.cam3dY or 0, G.cam3dZ or 0
    local cFx, cFz = sin(G.cam3dYaw or 0), cos(G.cam3dYaw or 0)
    local function vis(x, z, maxD2)
      local dx, dz = x - camX, z - camZ
      return (dx * cFx + dz * cFz) > 1.0 and (dx * dx + dz * dz) < maxD2
    end
    local lap = K9.lapState or 1

    -- Laserpunkt (pulsierend), solange er in dieser Runde nicht vom Spieler erwischt wurde
    if spr.k9Laser and K9.laserCaughtLap ~= lap and K9.laserZone then
      local lz, lx = K9.laserPos(now)
      local x, y, z = G.evalTrack3D(lz, lx)
      if x and vis(x, z, 150 * 150) then
        r3d.sprite(spr.k9Laser, x, y + 0.25, z, 1.3 + sin(now * 14) * 0.15, 0, false)
      end
    end

    -- Fans auf der Tribuene: huepfen, wenn die Kamera (das Kart) nah ist
    for _, f in ipairs(K9.fans or {}) do
      if f.spr and vis(f.x, f.z, 160 * 160) then
        local dx, dz = f.x - camX, f.z - camZ
        local near = (dx * dx + dz * dz) < 45 * 45
        local hop = near and abs(sin(now * 9 + f.ph)) * 0.8 or abs(sin(now * 2 + f.ph)) * 0.15
        r3d.sprite(f.spr, f.x, f.y + hop, f.z, 4.2, 0, false)
      end
    end

    -- Goldfische springen aus dem Teich
    local pond = K9.pond
    if spr.k9Fish and pond then
      for k = 0, 2 do
        local period = 2.6 + k * 0.7
        local t = ((now + k * 1.1) % period) / period
        if t < 0.45 then
          local u = t / 0.45
          local fx = pond.x0 + (pond.x1 - pond.x0) * (0.25 + 0.25 * k)
          local fz = pond.z0 + (pond.z1 - pond.z0) * (0.3 + 0.2 * k) + (u - 0.5) * 6
          local fy = POND_Y + 4.0 * u * (1 - u) * 3.0
          if vis(fx, fz, 160 * 160) then r3d.sprite(spr.k9Fish, fx, fy, fz, 1.4, (u - 0.5) * 40, k % 2 == 0) end
        end
      end
    end

    -- Regenwuermer
    if K9.rain and spr.k9Worm then
      for _, w in ipairs(K9.worms) do
        if w.alive then
          local x, y, z = G.evalTrack3D((w.seg - 0.5) * G.SEG_LEN, w.x)
          if x and vis(x, z, 110 * 110) then
            r3d.sprite(spr.k9Worm, x, y + 0.15, z, 1.5, sin(now * 6 + w.ph) * 8, w.vx < 0)
          end
        end
      end
    end

    -- Katzenklappe an der Huettenfront
    local ff = K9.flapFront
    if ff and vis(ff.x, ff.z, 140 * 140) then
      local img = K9.flapOpen and spr.k9FlapOpen or spr.k9FlapClosed
      if img then
        local s = ff.s
        r3d.sprite(img, ff.x - s.tx * 0.3, 0.3, ff.z - s.tz * 0.3, 3.8, 0, false)
      end
    end
  end

  --- Bildschirm-Deko vor dem HUD: Sommerregen in der letzten Runde.
  function K9.drawDecorScreen(now)
    if not K9.rain then return end
    local W, H = G.W or 640, G.H or 332
    if gfx.rect_alpha then gfx.rect_alpha(0, 0, W, H, gfx.rgb(70, 90, 120), 40) end
    local cA = gfx.rgb(200, 220, 250)
    local yawShift = (G.cam3dYaw or 0) * 220
    for k = 1, 46 do
      local sx = (k * 97) % W
      local spd = 260 + (k % 5) * 40
      local y = (k * 53 + now * spd) % (H + 20) - 10
      local x = floor((sx - yawShift + y * 0.18) % W)
      gfx.line(x, floor(y), x - 3, floor(y + 9), cA)
    end
  end

  --- Minimap-Hintergrund: Teich, Huette, Tribuene, Dobby, Laser.
  function K9.drawMinimapDecor()
    if not K9.mapXf then return end
    local pond = K9.pond
    if pond then
      local x0, y0 = K9.mapXf(pond.x0, pond.z1)
      local x1, y1 = K9.mapXf(pond.x1, pond.z0)
      gfx.rect(floor(x0), floor(y0), max(2, floor(x1 - x0)), max(2, floor(y1 - y0)), gfx.rgb(64, 140, 196))
    end
    local ff = K9.flapFront
    if ff then
      local hx, hy = K9.mapXf(ff.x, ff.z)
      gfx.rect(floor(hx) - 2, floor(hy) - 2, 4, 4, K9.flapOpen and C.green or gfx.rgb(170, 60, 56))
    end
    local db = K9.dobby
    if db then
      local s = G.segs[db.seg]
      if s then
        local dx, dy = K9.mapXf(s.wx, s.wz)
        gfx.circle(floor(dx), floor(dy), 2, C.white)
      end
    end
  end
end
