-- Lola-Kart 3D · Strecke 10: "Lolas Traum"
--
-- Lola schlaeft in ihrem grauen Koerbchen ein und faehrt durch ihren Traum, hoch ueber einem
-- Wolkenmeer:
--   Koerbchen-Start (Pluesch, Velours-Wulst) -> Schaefchen-Wolken -> Wollfaden-Bruecke (ohne Rand!)
--   -> Milchstrasse (fliessende Milch als Foerderband) -> Karton-Rakete (Gleitschirm durch
--   Wollknaeuel-Planeten) -> Milchmond-Kurve -> Sternbild-Kurven -> Wecker-Zielkurve.
--
-- Was sich bewegt und je Runde wechselt (Z10.update ueber den Track-Hook `update`):
--   * Runde 1 "Einschlummern": friedlicher Milchmond, Schaefchen huepfen ueber die Wolken.
--   * Runde 2 "Tiefschlaf": Der Mond blinzelt ab und zu mit einem Glubschauge, die Milchstrasse
--     fliesst schneller, Sternschnuppen fallen (Schatten zeigt den Einschlag, Treffer = Item).
--   * Runde 3 "Gleich klingelt der Wecker": Der Mond wird zum Staubsauger-Mond (Dobby) und saugt
--     in Schueben alle Karts in der Mondkurve zum Abgrund hin; die Schaefchen werden hektisch,
--     der Wecker klingelt.
--   * Traum des Abends (pro Rennen gezogen): Fischregen, Spielzeugmaus-Jagd oder Kissenschlacht.
--     Ganz selten schwebt Dobby als Astronaut vorbei.
--   * Wer vom Wollfaden oder in der Mondkurve faellt, landet in Lolas blauem Korb und federt
--     zurueck auf die Strecke ("BOING!").
--
-- Aufbau dieses Moduls (alles strecken-lokal im Namensraum G.Z10):
--   1. Konstanten & Kontrollpunkte
--   2. Asset-Verwaltung (Sprites, Texturen, Geraeusche)
--   3. Streckenbau G.buildDream3D(): Spline, Merkmale, Wolkenmeer, Fahrbahn, Polster, Deko
--   4. Laufzeit: Rundenwechsel, Schaefchen, Sternschnuppen, Mond-Sog, Absturz-Korb, Traum-Motive
--   5. Laufzeit-Deko: Mond, Sternschnuppen, Zzz, Korb, Motive, Minimap
--
-- Die Registrierung in G.TRACKS (Name, Texte, Zonen, Hooks, Sprueche) steht in
-- data/track10_traum_data.lua.
return function(G)
  local C, R3H = G.C, G.R3H
  local floor, sqrt, sin, cos, abs, min, max = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max
  local clamp = G.clamp

  local Z10 = {}
  G.Z10 = Z10

  ---------------------------------------------------------------------------
  -- 1. Konstanten & Kontrollpunkte
  ---------------------------------------------------------------------------
  local NUM_SEGS = 420    -- ~3 Welt-Einheiten pro Segment (wie Strecke 6-9)
  Z10.NUM_SEGS = NUM_SEGS

  -- Kontrollpunkte in Welt-Einheiten { x, y, z }, gleichmaessig nach Bogenlaenge verteilt
  -- (erzeugt aus Schluesselpunkten, damit die Weltgeschwindigkeit nicht schwankt).
  -- y = Hoehe der Fahrbahn ueber dem Nullniveau; das Wolkenmeer liegt tief darunter.
  local CPS = {
    { 215.7, 8.00, 302.0 }, { 215.8, 8.00, 333.2 }, { 215.6, 8.00, 364.9 }, { 214.8, 8.00, 396.3 },
    { 219.1, 9.50, 427.2 }, { 227.7, 12.00, 457.2 }, { 217.6, 9.00, 486.5 }, { 209.9, 12.50, 516.4 },
    { 217.8, 9.00, 546.8 }, { 234.6, 11.00, 573.0 }, { 258.7, 13.50, 593.1 }, { 287.0, 13.00, 606.6 },
    { 317.9, 17.00, 610.7 }, { 347.5, 18.50, 600.8 }, { 371.0, 16.50, 580.5 }, { 385.6, 16.00, 552.7 },
    { 399.0, 16.00, 522.8 }, { 386.0, 16.00, 491.4 }, { 392.0, 16.00, 460.0 }, { 408.0, 16.00, 428.6 },
    { 408.0, 16.00, 397.3 }, { 398.2, 15.85, 365.8 }, { 395.9, 15.01, 334.5 }, { 392.6, 13.59, 303.2 },
    { 386.2, 12.76, 272.5 }, { 375.2, 12.00, 243.0 }, { 354.9, 12.00, 219.5 }, { 328.9, 12.00, 201.7 },
    { 299.8, 11.98, 190.0 }, { 272.0, 13.00, 172.0 }, { 247.0, 14.00, 181.0 }, { 219.0, 11.50, 164.0 },
    { 191.0, 9.00, 136.0 }, { 158.8, 8.02, 130.0 }, { 136.1, 8.00, 150.7 }, { 130.0, 8.00, 180.9 },
    { 140.8, 8.00, 210.0 }, { 163.5, 8.00, 231.5 }, { 190.5, 8.00, 247.8 }, { 210.9, 8.00, 271.2 },
  }
  local NCP = #CPS

  -- Zonen als Kontrollpunkt-Bereiche (Anfang jeder Zone) und halbe Fahrbahnbreite je Zone
  local ZONE_START = { 1.0, 5.6, 10.8, 16.0, 21.2, 25.6, 30.0, 34.0 }
  local ZONE_HW    = { 7.4, 7.0, 5.4, 7.6, 6.8, 6.8, 6.8, 7.2 }

  -- Streckenmerkmale (Kontrollpunkt-Positionen)
  local WOOL_A, WOOL_B                = 11.2, 15.6            -- Wollfaden ohne Rand (Absturzgefahr)
  local MILK_A, MILK_B                = 16.4, 21.0            -- Milchstrasse (Foerderband)
  local MILK_LANE                     = 0.45                  -- Spur des Milchflusses
  local KICK_START, KICK_LIP, GAP_END = 21.4, 22.2, 24.8      -- Karton-Rakete und Flugphase
  local MOON_A, MOON_B                = 25.9, 29.8            -- Mondkurve: Sog-Zone, innen offen
  local MOON_SIDE_CP, MOON_CP         = 27.5, 29.2            -- Kurven-Innenseite / Mondposition
  local SHEEP_CPS                     = { 7.0, 9.4 }          -- Schaefchen-Weiden
  local BASKET_DROP                   = -6.0                  -- Tiefe des Auffang-Korbs unter der Bahn
  local CLOUDSEA_Y                    = -30.0                 -- Wolkenmeer tief unter der Strecke
  local WALL                          = 1.12                  -- Polster-Bande (Querlage)

  ---------------------------------------------------------------------------
  -- 2. Asset-Verwaltung
  ---------------------------------------------------------------------------
  local SPRITE_FILES = {
    pano10       = "sprites/pano_track10.png",
    z10Basket    = "sprites/prop_k10_basket_grey.png",
    z10BasketB   = "sprites/prop_k10_basket_blue.png",
    z10MoonMilk  = "sprites/prop_k10_moon_milk.png",
    z10MoonBlink = "sprites/prop_k10_moon_blink.png",
    z10MoonDobby = "sprites/prop_k10_moon_dobby.png",
    z10MoonSuck  = "sprites/prop_k10_moon_suck.png",
    z10Zzz       = "sprites/prop_k10_zzz.png",
    z10StarFall  = "sprites/prop_k10_star_fall.png",
    z10StarMark  = "sprites/prop_k10_star_mark.png",
    z10PlanetP   = "sprites/prop_k10_planet_pink.png",
    z10PlanetT   = "sprites/prop_k10_planet_teal.png",
    z10Saturn    = "sprites/prop_k10_saturn.png",
    z10RingStar  = "sprites/prop_k10_ring_star.png",
    z10Rocket    = "sprites/prop_k10_rocket.png",
    z10Clock     = "sprites/prop_k10_clock.png",
    z10ClockRing = "sprites/prop_k10_clock_ring.png",
    z10Banner    = "sprites/prop_k10_banner.png",
    z10ConstFish = "sprites/prop_k10_const_fish.png",
    z10ConstMouse = "sprites/prop_k10_const_mouse.png",
    z10ConstLola = "sprites/prop_k10_const_lola.png",
    z10SignWolle = "sprites/prop_k10_sign_wolle.png",
    z10SignMilch = "sprites/prop_k10_sign_milch.png",
    z10Cloud     = "sprites/prop_k10_cloud.png",
    z10Astro     = "sprites/prop_k10_dobby_astro.png",
    -- Dynamische Hindernisse/Motive: Schluessel == ob.kind (Renderer sucht R3H.spr[kind])
    sheep        = "sprites/prop_k10_sheep_a.png",
    sheepJump    = "sprites/prop_k10_sheep_b.png",
    toyMouse     = "sprites/prop_k10_mouse.png",
    pillow       = "sprites/prop_k10_pillow.png",
    z10Fish      = "sprites/prop_k9_fish.png",
  }

  -- Geraeusche: einmal pro Spielsitzung laden (sfx.load_wav belegt dauerhaft einen WAV-Platz)
  local SOUND_FILES = {
    snore = "audio/snd_k10_snore.wav",
    boing = "audio/snd_k10_boing.wav",
    suck  = "audio/snd_k10_suck.wav",
    alarm = "audio/snd_k10_alarm.wav",
    maeh  = "audio/snd_k10_maeh.wav",
  }

  local function loadSounds()
    if G.z10Wav or not (sfx and sfx.load_wav) then return end
    G.z10Wav = {}
    for key, path in pairs(SOUND_FILES) do G.z10Wav[key] = sfx.load_wav(path) end
  end

  --- Spielt ein Strecken-Geraeusch ab (falls geladen), sonst den angegebenen Standard-Effekt.
  local function playSnd(key, fallback)
    local id = G.z10Wav and G.z10Wav[key]
    if id and sfx.play_wav then sfx.play_wav(id, false)
    elseif fallback then sfx.play(fallback) end
  end
  Z10.playSnd = playSnd

  --- Laedt alle Sprites und Geraeusche der Strecke (idempotent).
  function Z10.loadAssets()
    local spr = R3H.spr
    loadSounds()
    if spr.z10Ready then return end
    spr.z10Ready = true
    spr.glider = spr.glider or gfx.load_sprite("sprites/prop_glider.png")
    for key, path in pairs(SPRITE_FILES) do
      spr[key] = spr[key] or gfx.load_sprite(path)
    end
  end

  --- Gibt alle Sprites der Strecke wieder frei (Geraeusche bleiben, siehe loadSounds).
  function Z10.unloadAssets()
    local spr = R3H.spr
    if not spr.z10Ready then return end
    spr.z10Ready = false
    for key in pairs(SPRITE_FILES) do
      if spr[key] and gfx.free_sprite then gfx.free_sprite(spr[key]) end
      spr[key] = nil
    end
  end

  -- Texturslots 1..16
  local TX = {
    PLUSH = 1, CLOUD = 2, YARN = 3, SPACE = 4, MILK = 5, MOON = 6, CLOUDSEA = 7, CARTON = 8,
    TURBO = 16,
  }
  Z10.TX = TX

  local function initTextures()
    if not (r3d and r3d.gen_tex) then return end
    local function tex(slot, file, preset, cA, cB)
      local ok = r3d.load_tex and r3d.load_tex(slot, file)
      if not ok then r3d.gen_tex(slot, preset, cA, cB) end
    end
    tex(TX.PLUSH,    "sprites/tex_k10_plush.png",    "sand",   gfx.rgb(146, 144, 148), gfx.rgb(178, 176, 180))
    tex(TX.CLOUD,    "sprites/tex_k10_cloud.png",    "sand",   gfx.rgb(236, 228, 248), gfx.rgb(250, 246, 255))
    tex(TX.YARN,     "sprites/tex_k10_yarn.png",     "wood",   gfx.rgb(236, 84, 110),  gfx.rgb(90, 160, 230))
    tex(TX.SPACE,    "sprites/tex_k10_space.png",    "asphalt", gfx.rgb(40, 36, 96),   gfx.rgb(60, 56, 120))
    tex(TX.MILK,     "sprites/tex_k10_milk.png",     "water",  gfx.rgb(246, 244, 236), gfx.rgb(222, 216, 206))
    tex(TX.MOON,     "sprites/tex_k10_moon.png",     "sand",   gfx.rgb(226, 220, 200), gfx.rgb(196, 190, 172))
    tex(TX.CLOUDSEA, "sprites/tex_k10_cloudsea.png", "sand",   gfx.rgb(150, 124, 200), gfx.rgb(196, 172, 232))
    tex(TX.CARTON,   "sprites/tex_k9_carton.png",    "wood",   gfx.rgb(196, 150, 98),  gfx.rgb(170, 126, 80))
    -- Sternen-Turbo: goldene Chevrons
    r3d.gen_tex(TX.TURBO, "turbo_chevron", gfx.rgb(240, 180, 40), gfx.rgb(255, 248, 220))
    if r3d.set_tex_scroll then
      r3d.set_tex_scroll(TX.MILK, 0.0, 0.60)
      r3d.set_tex_scroll(TX.CLOUDSEA, 0.02, 0.01)
      r3d.set_tex_scroll(TX.TURBO, 0.0, 2.50)
    end
  end

  local col = {}
  local function initColors()
    col.plush    = gfx.rgb(236, 234, 240)
    col.cloud    = gfx.rgb(250, 248, 255)
    col.yarn     = gfx.rgb(250, 250, 250)
    col.space    = gfx.rgb(230, 230, 246)
    col.moon     = gfx.rgb(250, 248, 240)
    col.milk     = gfx.rgb(255, 255, 255)
    col.carton   = gfx.rgb(236, 226, 214)
    col.cartonDk = gfx.rgb(150, 108, 66)
    col.sea      = gfx.rgb(236, 230, 250)
    col.velour   = gfx.rgb(150, 150, 156)    -- Lolas grauer Korb: Wulst
    col.velourDk = gfx.rgb(108, 108, 116)
    col.piping   = gfx.rgb(214, 212, 214)
    col.puff     = gfx.rgb(244, 238, 252)    -- Wolken-Polster
    col.puffDk   = gfx.rgb(196, 182, 226)
    col.dust     = gfx.rgb(96, 84, 170)      -- Sternenstaub-Polster
    col.dustDk   = gfx.rgb(58, 50, 120)
    col.moonRim  = gfx.rgb(214, 206, 186)
    col.moonRimDk = gfx.rgb(160, 152, 134)
    col.skirt    = gfx.rgb(70, 56, 120)      -- Unterseite/Kante der schwebenden Bahn
    col.dash     = gfx.rgb(250, 214, 90)
    col.gridA    = gfx.rgb(214, 212, 216)
    col.gridB    = gfx.rgb(120, 118, 126)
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
  Z10.segAt = segAt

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

  --- Weltposition am Segment s mit Querversatz `lane` (-1 = linker, 1 = rechter Rand) plus `extra`
  --- Welteinheiten nach aussen (Vorzeichen von lane).
  local function sidePos(s, lane, extra)
    local off = s.hw * lane + (extra or 0) * ((lane < 0) and -1 or 1)
    return s.wx + s.rx * off, s.wz + s.rz * off
  end

  --- Belag und Polsterfarben je Zone: Koerbchen (Pluesch/Velours), Wolken, Wolle, Sternenstrasse, Mond.
  local function surfaceOf(s)
    if s.kicker then return TX.CARTON, col.carton end
    local z = s.zone
    if z == 1 or z == 8 then return TX.PLUSH, col.plush end
    if z == 2 then return TX.CLOUD, col.cloud end
    if z == 3 then return TX.YARN, col.yarn end
    if z == 6 then return TX.MOON, col.moon end
    return TX.SPACE, col.space
  end

  local function bumperCols(s)
    local z = s.zone
    if z == 1 or z == 8 then return col.velour, col.velourDk end
    if z == 2 then return col.puff, col.puffDk end
    if z == 6 then return col.moonRim, col.moonRimDk end
    return col.dust, col.dustDk
  end

  ---------------------------------------------------------------------------
  -- Abkuerzungen
  ---------------------------------------------------------------------------
  --   1 Pfote:  WOLKENSPUR     leuchtende Wolkenbahn, laesst den Schaefchen-Schlenker aus
  --   2 Pfoten: STERNENSPRUNG  enger Bogen vor dem Wecker, in der Mitte fehlt ein Stueck Himmel
  --   3 Pfoten: WOLLFADEN      ein einzelner Faden quer ueber den Abgrund
  -- Die Ereignisse der Strecke (Sternschnuppen, Staubsauger-Mond, Wecker) stehen in Z10.setLapState.
  local function addRoutes()
    Z10.cloud = G.ROUTES.add({
      name = "Wolkenspur", paws = 1, from = 40, to = 74, side = -1, hw = 4.0, walls = true,
      pts = { { 209, 436, 9.6 }, { 205, 452, 10.0 }, { 202, 470, 10.4 }, { 201, 488, 11.0 } },
      boosts = { 52, 64 }, winTxt = "WIE AUF WOLKEN!",
    })
    Z10.thread = G.ROUTES.add({
      name = "Wollfaden", paws = 3, from = 84, to = 160, side = 1, hw = 3.4,
      pts = { { 234, 556, 10.0 }, { 250, 567, 11.6 }, { 272, 573, 13.2 }, { 298, 572, 14.2 }, { 324, 574, 14.8 }, { 348, 571, 15.4 }, { 367, 560, 15.8 } },
      boosts = { 124 }, endBoost = 1.2, winTxt = "SEILTANZ IM SCHLAF!",
    })
    Z10.leap = G.ROUTES.add({
      name = "Sternensprung", paws = 2, from = 344, to = 390, side = 1, hw = 4.2, walls = true,
      pts = { { 156, 141, 8.0 }, { 147, 152, 8.0 }, { 142.5, 167, 8.0 }, { 143, 183, 8.0 }, { 147, 199, 8.0 }, { 156, 213, 8.0 } },
      leap = { kick = 363, from = 365, to = 369 }, kickHalf = 0.55, kickTxt = "HUPF ZU DEN STERNEN!",
      missTxt = "KEIN SCHWUNG! STERN VERPASST!", winTxt = "STERNENKLAR GEWONNEN!",
    })
  end

  local function paintRoutes()
    G.ROUTES.paint(Z10.cloud, { col = col.cloud, tex = TX.CLOUD, edge = C.gold, edge2 = col.milk, lift = 0.42, turbo = TX.TURBO,
                                wall = { h = 1.0, col = col.puff } })
    G.ROUTES.paint(Z10.thread, { col = col.yarn, tex = TX.YARN, edge = C.pink, edge2 = col.milk, lift = 0.42, turbo = TX.TURBO })
    G.ROUTES.paint(Z10.leap, { col = col.space, tex = TX.SPACE, edge = col.dash, edge2 = col.dust, lift = 0.42, turbo = TX.TURBO,
                               wall = { h = 1.0, col = col.dust } })
    -- Unterseite der frei schwebenden Bahnen (Bahndicke wie bei der Hauptstrecke)
    for _, rt in ipairs({ Z10.cloud, Z10.thread, Z10.leap }) do
      for i = rt.from, rt.to - 1 do
        local a, b = rt.segs[i], rt.segs[i + 1]
        if a.apart > 0.4 and not (rt.leap and i >= rt.leap.from and i <= rt.leap.to) then
          for side = -1, 1, 2 do
            local h = a.hw + 0.45
            r3d.add_quad(b.wx + b.rx * h * side, b.wy + 0.42, b.wz + b.rz * h * side, a.wx + a.rx * h * side, a.wy + 0.42, a.wz + a.rz * h * side,
                         a.wx + a.rx * h * side, a.wy - 0.8, a.wz + a.rz * h * side, b.wx + b.rx * h * side, b.wy - 0.8, b.wz + b.rz * h * side,
                         (rt == Z10.thread) and gfx.rgb(200, 120, 170) or col.skirt, 170, 1)
          end
        end
      end
    end
    -- Zwei Wollknaeuel halten den Faden an seinen Enden
    for _, i in ipairs({ Z10.thread.from + 12, Z10.thread.to - 14 }) do
      local s = Z10.thread.segs[i]
      R3H.addProp(R3H.spr.z10PlanetP, s.wx + s.rx * (s.hw + 5.5), s.wy - 5.0, s.wz + s.rz * (s.hw + 5.5), 9.0, 260, false)
    end
  end

  function G.buildDream3D()
    G.use3d = true
    G.roadTop = 0.30
    G.SEG_LEN = 480
    G.NUM_SEGS = NUM_SEGS
    G.TRACK_LEN = G.NUM_SEGS * G.SEG_LEN
    if r3d.set_res then r3d.set_res(G.res3dMode) end
    r3d.clear()
    G.M3.applySun(G.TRACKS[G.trackIdx])
    Z10.loadAssets()
    initColors()
    initTextures()
    R3H.props = {}
    local spr = R3H.spr
    if r3d.set_sky_pano then
      -- Himmel oben nachtblau, unter dem Horizont das lila Wolkenmeer (= Nebelfarbe)
      r3d.set_sky_pano(spr.pano10, gfx.rgb(14, 12, 44), gfx.rgb(118, 92, 170), 0.02)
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
      local wx, wy, wz = catmull(p0, p1, p2, p3, t, 1), catmull(p0, p1, p2, p3, t, 2), catmull(p0, p1, p2, p3, t, 3)
      local cpf = f + 1
      local zone = zoneOf(cpf)
      segs[i] = {
        wx = wx, wy = wy, wz = wz, hw = ZONE_HW[zone],
        tx = 0, ty = 0, tz = 1, rx = 1, rz = 0, yaw = 0, ds = 3.0, dYaw = 0,
        curve = 0, y = 0, propL = 0, propR = 0,
        boost = false, boostLane = 0, puddle = false, puddleLane = 0,
        jumpRamp = false, rampLane = 0, glide = false, gap = false, jumpId = nil, launchBoost = false,
        hasBoxes = false, zone = zone, tunnel = 0, cpf = cpf,
        wallL = WALL, wallR = WALL,   -- Polster-Banden; offene Abschnitte setzen sie unten auf nil
      }
    end
    -- Karton-Rakete: Flugphase (Gleiter) und Absprung-Keil. Vor der Tangentenberechnung,
    -- weil der Keil die Hoehen aendert.
    rangeSegs(segs, KICK_LIP + 0.05, GAP_END, function(s)
      s.glide = true; s.gap = true; s.jumpId = 1; s.wallL = nil; s.wallR = nil
    end)
    local Kicker = game.load_module("tracks/jump_kicker.lua")
    local kick = Kicker.shape(segs, NUM_SEGS, { start = segAt(KICK_START), lip = segAt(KICK_LIP), height = 3.0,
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
      [1] = { respawnSeg = segAt(20.8), minSpd = 0.0, landHalfX = 1.30,
              missTxt = "Plumps! Zurueck auf die Milchstrasse!" },
    }
    -- Wollfaden: kein Rand, wer danebenfaehrt, faellt (in den blauen Korb)
    rangeSegs(segs, WOOL_A, WOOL_B, function(s) s.wallL = nil; s.wallR = nil; s.wool = true end)
    -- Milchstrasse: fliessende Milch als Foerderband auf einer Spur
    rangeSegs(segs, MILK_A, MILK_B, function(s)
      s.milk = true; s.conveyorSpd = 300; s.conveyorLane = MILK_LANE
    end)
    -- Mondkurve: innen (zum Mond hin) offen, aussen Polster
    local moonSide = (segs[segAt(MOON_SIDE_CP)].dYaw > 0) and 1 or -1
    Z10.moonSide = moonSide
    Z10.moonSegs = {}
    rangeSegs(segs, MOON_A, MOON_B, function(s, i)
      s.moonZone = true
      if moonSide > 0 then s.wallR = nil else s.wallL = nil end
      Z10.moonSegs[#Z10.moonSegs + 1] = i
    end)
    -- Mondposition: innen am Kurvenausgang, schwebend. Von der Kurveneinfahrt aus liegt er schraeg
    -- vor dem Kart und wandert beim Durchfahren zur Seite (Abstand > halbe Mondbreite + Fahrbahn).
    do
      local ms = segs[segAt(MOON_CP)]
      local h = 56.0
      local off = ms.hw + h * 0.5 + 8.0
      Z10.moonPos = { x = ms.wx + ms.rx * off * moonSide, z = ms.wz + ms.rz * off * moonSide,
                      y = ms.wy - 16.0, h = h }
    end
    -- Item-Boxen, Sternen-Turbos, Milchkrater (Pfuetzen)
    G.boxSegs = {}
    for _, cp in ipairs({ 3.2, 8.2, 13.4, 18.2, 26.6, 31.2, 35.4, 38.8 }) do
      local si = segAt(cp)
      G.boxSegs[#G.boxSegs + 1] = si
      segs[si].hasBoxes = true
    end
    for _, b in ipairs({ { 9.0, 0.0 }, { 15.2, 0.0 }, { 31.8, -0.35 }, { 32.1, -0.35 }, { 37.0, 0.30 } }) do
      local s = segs[segAt(b[1])]
      s.boost = true; s.boostLane = b[2]
    end
    for _, d in ipairs({ { 27.0, -0.30 * moonSide }, { 28.6, 0.30 * moonSide } }) do
      local s = segs[segAt(d[1])]
      s.puddle = true; s.puddleLane = d[2]
    end
    -- Sternen-Ringe auf der Flugbahn (Durchflug = Turbo, einmal je Runde)
    Z10.rings = {}
    do
      local iA, iB = segAt(KICK_LIP), segAt(GAP_END)
      local n = (iB - iA) % NUM_SEGS
      for _, rg in ipairs({ { at = 0.30, lane = -0.35 }, { at = 0.62, lane = 0.40 } }) do
        local si = ((iA + floor(n * rg.at + 0.5) - 1) % NUM_SEGS) + 1
        segs[si].airRing = { kind = "turbo", lane = rg.lane, half = 0.42, txt = "STERNEN-TURBO!" }
        Z10.rings[#Z10.rings + 1] = { seg = si, lane = rg.lane }
      end
    end
    -- Schatten unter der Flugphase auf dem Wolkenmeer
    for i = 1, NUM_SEGS do
      if segs[i].gap then segs[i].shadowY = CLOUDSEA_Y + 0.3 end
    end
    if r3d.set_track_spline then r3d.set_track_spline(segs, G.SEG_LEN) end

    -- Bounding Box der Strecke (fuer Wolkenmeer und Minimap)
    local mnx, mxx, mnz, mxz = 1e9, -1e9, 1e9, -1e9
    for i = 1, NUM_SEGS do
      local s = segs[i]
      mnx, mxx = min(mnx, s.wx), max(mxx, s.wx)
      mnz, mxz = min(mnz, s.wz), max(mxz, s.wz)
    end

    -----------------------------------------------------------------------
    -- 3c) Wolkenmeer tief unter der Strecke (grosse Kacheln, verschwindet im Nebel)
    -----------------------------------------------------------------------
    do
      local CELL = 64
      local X0, X1 = floor((mnx - 150) / CELL) * CELL, floor((mxx + 214) / CELL) * CELL
      local Z0, Z1 = floor((mnz - 150) / CELL) * CELL, floor((mxz + 214) / CELL) * CELL
      X0, Z0 = max(X0, 6), max(Z0, 6)
      for x = X0, X1 - 1, CELL do
        for z = Z0, Z1 - 1, CELL do
          R3H.addQuadTex(x, CLOUDSEA_Y, z + CELL, x + CELL, CLOUDSEA_Y, z + CELL, x + CELL, CLOUDSEA_Y, z,
                         x, CLOUDSEA_Y, z, col.sea, 300, 0, TX.CLOUDSEA, 3.0, 3.0)
        end
      end
    end

    -----------------------------------------------------------------------
    -- 3d) Fahrbahn, Polster-Banden, Kanten, Turbo- und Pfuetzenfelder
    -----------------------------------------------------------------------
    --- Laengsband zwischen den Segmenten s0 und s1: Querlage a/b (in Fahrbahnbreiten) mit Hoehen
    --- ha/hb ueber der jeweiligen Segmenthoehe. Fuer Belag (ha == hb), Polsterflanken und Kanten.
    local function band(s0, s1, a, ha, b, hb, c, maxD, flags, tex)
      local a0x, a0z = s0.wx + s0.rx * a * s0.hw, s0.wz + s0.rz * a * s0.hw
      local b0x, b0z = s0.wx + s0.rx * b * s0.hw, s0.wz + s0.rz * b * s0.hw
      local a1x, a1z = s1.wx + s1.rx * a * s1.hw, s1.wz + s1.rz * a * s1.hw
      local b1x, b1z = s1.wx + s1.rx * b * s1.hw, s1.wz + s1.rz * b * s1.hw
      local ya0, yb0, ya1, yb1 = s0.wy + ha, s0.wy + hb, s1.wy + ha, s1.wy + hb
      if tex then
        R3H.addQuadTex(a1x, ya1, a1z, b1x, yb1, b1z, b0x, yb0, b0z, a0x, ya0, a0z, c, maxD, flags, tex, 1.0, 1.0)
      else
        r3d.add_quad(a1x, ya1, a1z, b1x, yb1, b1z, b0x, yb0, b0z, a0x, ya0, a0z, c, maxD, flags)
      end
    end

    for i = 1, NUM_SEGS do
      local s0, s1 = segs[i], segs[(i % NUM_SEGS) + 1]
      if not s0.gap then
        -- Belag: Start-Raster (Pluesch-Karos), sonst je Zone
        if i <= 3 then
          for k = 0, 5 do
            local a, b = -1 + k / 3, -1 + (k + 1) / 3
            band(s0, s1, a, 0.30, b, 0.30, ((k + i) % 2 == 0) and col.gridA or col.gridB, 200, 1)
          end
        else
          local tex, c = surfaceOf(s0)
          band(s0, s1, -1, 0.30, 1, 0.30, c, 220, 1, tex)
        end

        -- Milchfluss (eigene Spur, scrollt)
        if s0.milk then
          band(s0, s1, MILK_LANE - 0.42, 0.38, MILK_LANE + 0.42, 0.38, col.milk, 200, 1, TX.MILK)
        end

        -- Goldene Sternenstaub-Striche in der Mitte (Sternenstrasse und Mond)
        if (i % 4 == 0) and (s0.zone == 4 or s0.zone == 5 or s0.zone == 7) and not s0.milk and not s0.kicker then
          band(s0, s1, -0.03, 0.36, 0.03, 0.36, col.dash, 90, 1)
        end

        -- Turbo- und Pfuetzen-Felder (Pfuetzen sind hier Milchkrater)
        if s0.boost or s0.launchBoost or s0.puddle then
          local ln = s0.boost and s0.boostLane or (s0.puddle and s0.puddleLane or 0.0)
          local half = s0.launchBoost and 0.72 or 0.36
          if s0.puddle and G.SHAPES.puddle(s0, s1, ln, 0.40, 165, { col = col.milk }) then
          elseif s0.puddle then
            band(s0, s1, ln - half, 0.40, ln + half, 0.40, col.milk, 165, 1, TX.MILK)
          else
            band(s0, s1, ln - half, 0.42, ln + half, 0.42, C.white, 175, 3, TX.TURBO)
          end
        end

        -- Raender: Polster-Bande (zwei schraege Flaechen) oder offene Kante (Bahndicke)
        if i % 2 == 1 then
          local s2 = segs[((i + 1) % NUM_SEGS) + 1]
          if s2.gap then s2 = s1 end
          local cTop, cSide = bumperCols(s0)
          for _, side in ipairs({ -1, 1 }) do
            local hasWall = (side < 0) and s0.wallL or s0.wallR
            local e = side * 1.0
            if hasWall and not s0.kicker then
              local p = side * 1.12
              local o = side * 1.24
              -- Innenflanke: von der Fahrbahnkante hoch zum Polsterkamm
              band(s0, s2, e, 0.30, p, 1.15, cTop, 170, 1)
              -- Aussenflanke: vom Kamm hinunter unter die Bahn
              band(s0, s2, p, 1.15, o, -0.70, cSide, 170, 1)
            elseif not s0.kicker then
              -- Offene Kante: sichtbare Dicke der schwebenden Bahn
              local ec = s0.wool and gfx.rgb(200, 120, 170) or col.skirt
              band(s0, s2, e, 0.30, e, -0.70, ec, 160, 1)
            end
          end
        end
      end
    end
    Kicker.drawSides(segs, NUM_SEGS, kick, col.carton, col.cartonDk)
    addRoutes()
    paintRoutes()

    -----------------------------------------------------------------------
    -- 3e) Bauten & Deko: Lolas Korb am Start, Banner, Rakete, Planeten, Schilder, Wecker, Wolken
    -----------------------------------------------------------------------
    -- Lolas grauer Korb mit der schlafenden Lola: auf einer Wolke links der Startgeraden
    do
      local s = segs[segAt(2.4)]
      local px, pz = sidePos(s, -1, 13.0)
      R3H.addProp(spr.z10Cloud, px, s.wy - 7.0, pz, 11.0, 300, false)
      R3H.addProp(spr.z10Basket, px, s.wy - 1.0, pz, 15.0, 300, false)
      Z10.basketPos = { x = px, y = s.wy + 9.0, z = pz }
    end
    -- Start-Banner (Bettdecke) zwischen zwei Velours-Pfosten, etwas vor dem Startraster
    do
      local s = segs[segAt(2.0)]
      local lx, lz = sidePos(s, -1, 2.2)
      local rx_, rz_ = sidePos(s, 1, 2.2)
      local d = 0.7
      for _, p in ipairs({ { lx, lz }, { rx_, rz_ } }) do
        r3d.add_box(p[1] - d, s.wy - 1.0, p[2] - d, p[1] + d, s.wy + 11.6, p[2] + d,
                    col.velour, col.velour, col.velour, col.velourDk, 260, 61, 0)
      end
      R3H.addProp(spr.z10Banner, s.wx, s.wy + 7.6, s.wz, 3.4, 260, false)
    end
    -- Karton-Rakete neben der Absprungrampe
    do
      local s = segs[segAt(KICK_START + 0.2)]
      local px, pz = sidePos(s, -1, 5.0)
      R3H.addProp(spr.z10Rocket, px, s.wy - 2.0, pz, 15.0, 260, false)
    end
    -- Wollknaeuel-Planeten und Saturn rund um die Flugbahn
    do
      local function planet(key, cp, side, extra, dy, h)
        local s = segs[segAt(cp)]
        local px, pz = sidePos(s, side, extra)
        R3H.addProp(spr[key], px, s.wy + dy, pz, h, 320, false)
      end
      planet("z10PlanetP", 22.6, -1, 14, -10, 14)
      planet("z10PlanetT", 23.5, 1, 18, -4, 11)
      planet("z10Saturn", 24.2, -1, 24, 2, 16)
      planet("z10PlanetT", 18.0, 1, 40, 6, 9)
      planet("z10PlanetP", 13.0, 1, 36, 10, 8)
    end
    -- Schilder
    do
      local function signAt(key, cp, side)
        local s = segs[segAt(cp)]
        local px, pz = sidePos(s, side, 2.6)
        R3H.addProp(spr[key], px, s.wy - 0.4, pz, 3.6, 200, false)
      end
      signAt("z10SignWolle", WOOL_A - 0.5, 1)
      signAt("z10SignMilch", MILK_A - 0.4, -1)
    end
    -- Sternbilder hoch ueber den Sternbild-Kurven
    do
      local function constAt(key, cp, side, extra, h)
        local s = segs[segAt(cp)]
        local px, pz = sidePos(s, side, extra)
        R3H.addProp(spr[key], px, s.wy + 10.0, pz, h, 400, false)
      end
      constAt("z10ConstFish", 30.6, 1, 34, 18)
      constAt("z10ConstMouse", 32.2, -1, 30, 16)
      constAt("z10ConstLola", 33.4, 1, 26, 20)
    end
    -- Riesiger Wecker an der Zielkurve (Aussenseite)
    do
      local s = segs[segAt(36.4)]
      local outer = (s.dYaw > 0) and -1 or 1
      local px, pz = sidePos(s, outer, 9.0)
      Z10.clockPos = { x = px, y = s.wy - 3.0, z = pz }
      R3H.addProp(spr.z10Cloud, px, s.wy - 6.0, pz, 8.0, 300, false)
    end
    -- Schwebende Wolken entlang der Strecke (unterhalb der Bahn) und im Wolkenmeer
    do
      local rng = 11
      local function rnd()
        rng = (rng * 1103515245 + 12345) % 2147483648
        return rng / 2147483648
      end
      for i = 6, NUM_SEGS, 11 do
        local s = segs[i]
        if not s.gap then
          local side = (rnd() > 0.5) and 1 or -1
          local px, pz = sidePos(s, side, 8 + rnd() * 22)
          R3H.addProp(spr.z10Cloud, px, s.wy - 9 - rnd() * 10, pz, 6 + rnd() * 5, 260, rnd() > 0.5)
        end
      end
    end

    -----------------------------------------------------------------------
    -- 3f) Minimap, Nebel, Abschluss, Laufzeit-Zustand
    -----------------------------------------------------------------------
    local sc = min(64 / (mxx - mnx), 58 / (mxz - mnz))
    local ox = 554 + (68 - (mxx - mnx) * sc) * 0.5
    local oy = 75 - (62 - (mxz - mnz) * sc) * 0.5
    Z10.mapXf = function(wx, wz) return ox + (wx - mnx) * sc, oy - (wz - mnz) * sc end
    local mapPts = {}
    G.mapPts = mapPts
    for i = 1, NUM_SEGS do
      local x, y = Z10.mapXf(segs[i].wx, segs[i].wz)
      mapPts[i] = { x = x, y = y }
    end
    if r3d.set_fog then r3d.set_fog(90.0, 0.30, 190) end
    if r3d.finalize then r3d.finalize() end

    Z10.resetRuntime()
  end

  ---------------------------------------------------------------------------
  -- 4. Laufzeit
  ---------------------------------------------------------------------------
  local SOG_WARN, SOG_SUCK, SOG_REST = 2.0, 3.2, 2.6   -- Mond-Sog-Zyklus (Sekunden)
  local SOG_PULL     = 0.50     -- Querlage pro Sekunde in Richtung Mond
  local STAR_WARN    = 1.8      -- so lange zeigt der Schatten den Einschlag an
  local STAR_LIFE    = 4.5      -- so lange liegt die Sternschnuppe danach
  local MOTIFS = { "fish", "mouse", "pillow" }
  local MOTIF_TXT = {
    fish   = "TRAUM DES ABENDS: FISCHREGEN!",
    mouse  = "TRAUM DES ABENDS: FANG DIE SPIELZEUGMAUS!",
    pillow = "Traum des Abends: Kissenschlacht!",
  }

  local function segDist(a, b)
    local d = abs(a - b)
    if d > G.TRACK_LEN * 0.5 then d = G.TRACK_LEN - d end
    return d
  end

  local function hasDynObs(ob)
    for _, o in ipairs(G.dynObs) do
      if o == ob then return true end
    end
    return false
  end

  local function addDynObs(ob)
    if not hasDynObs(ob) then G.dynObs[#G.dynObs + 1] = ob end
  end

  --- Setzt alle Laufzeit-Zustaende zurueck (bei jedem Streckenbau, also auch bei Rennstart).
  function Z10.resetRuntime()
    local SL = G.SEG_LEN
    Z10.lapState, Z10.stage = 0, 1
    Z10.announceAt, Z10.announceTxt = nil, nil
    Z10.stars = {}
    Z10.nextStarAt = 0
    Z10.sog = { active = false, t = 0, phase = "rest" }
    Z10.fall = nil
    Z10.started = false
    Z10.alarmLap = 0
    -- Traum des Abends: im Mehrspieler fest (gleiches Bild auf allen Geraeten), sonst zufaellig
    -- (Z10.forceMotif: fester Wert fuer Tests/Vorfuehrung, sonst nil)
    Z10.motif = Z10.forceMotif or ((G.MP and G.MP.active) and "fish" or MOTIFS[math.random(1, #MOTIFS)])
    Z10.motifShown = false
    Z10.astro = (not (G.MP and G.MP.active)) and (math.random(1, 8) == 1)
    -- Schaefchen: springen quer ueber die Wolkenstrasse (ueberhuepfbar)
    Z10.sheep = {}
    for k, cp in ipairs(SHEEP_CPS) do
      local si = segAt(cp)
      local ob = {
        kind = "sheep", seg = si, z = (si - 0.5) * SL, amp = 0.92, spd = 1.05 + k * 0.15, phase = k * 1.7,
        low = true, h = 2.4, hitKey = "sheepHit", okKey = "sheepOk", hitTxt = "Ins Schaefchen gekuschelt!",
        okTxt = "Schaefchen gezaehlt!", alertedLap = 0,
      }
      Z10.sheep[k] = ob
      G.dynObs[#G.dynObs + 1] = ob
    end
    Z10.sheepCount = 0
    -- Motiv-Objekte
    Z10.fish = {}
    Z10.mouse = nil
    Z10.pillows = {}
    if Z10.motif == "pillow" then
      for k, cp in ipairs({ 18.8, 32.6, 37.6 }) do
        local si = segAt(cp)
        local ob = {
          kind = "pillow", seg = si, z = (si - 0.5) * SL, amp = 0.95, spd = 1.6 + k * 0.2, phase = k * 2.1,
          low = true, h = 1.8, hitKey = "pillowHit", okKey = "pillowOk", hitTxt = "Kissen ins Gesicht! Pfff!",
          okTxt = "Kissen ausgewichen!", alertedLap = 0,
        }
        Z10.pillows[k] = ob
        G.dynObs[#G.dynObs + 1] = ob
      end
    elseif Z10.motif == "mouse" then
      local si = segAt(3.0)
      Z10.mouse = { z = (si - 0.5) * SL, x = 0.0, caughtLap = 0, ph = 0 }
    end
  end

  --- Stellt die Zustaende fuer Runde `lap` her und kuendigt Wechsel an.
  function Z10.setLapState(lap, now)
    local stage = G.lapStage(lap)   -- 1 Anfang, 2 Mitte, 3 Finale
    local newStage = (stage ~= Z10.stage)
    Z10.lapState, Z10.stage = lap, stage
    local fast = (stage >= 2)
    for i = 1, NUM_SEGS do
      local s = G.segs[i]
      if s.milk then s.conveyorSpd = fast and 420 or 300 end
    end
    -- Schaefchen werden in der letzten Runde hektisch
    for k, ob in ipairs(Z10.sheep or {}) do
      ob.spd = (stage == 3) and (2.0 + k * 0.3) or (1.05 + k * 0.15)
    end
    if stage == 2 then
      Z10.announceTxt = "TIEFSCHLAF! STERNSCHNUPPEN FALLEN!"
    elseif stage == 3 then
      Z10.announceTxt = "DER MOND BRUMMT! GLEICH KLINGELT DER WECKER!"
      Z10.sog = { active = true, t = 0, phase = "rest", announced = false }
    end
    if lap > 1 and newStage and Z10.announceTxt then Z10.announceAt = now + 1.8 end
  end

  --- Neue Sternschnuppe ein Stueck vor dem Spieler (nicht ueber der Flugphase).
  local function spawnStar(pl, now, kind)
    local ahead = 9 + floor(((now * 7.3) % 1) * 6)
    local si0 = (floor(pl.z / G.SEG_LEN) % NUM_SEGS) + 1
    local si = ((si0 + ahead - 1) % NUM_SEGS) + 1
    local sg = G.segs[si]
    if not sg or sg.gap or sg.kicker then return end
    local lane = ((now * 3.7) % 1.4) - 0.7
    Z10.stars[#Z10.stars + 1] = { seg = si, z = (si - 0.5) * G.SEG_LEN, x = lane, t0 = now, kind = kind or "star" }
  end

  --- Belohnung fuer eine eingesammelte Sternschnuppe bzw. einen Fisch.
  local function collectStar(r, st)
    if st.kind == "fish" then
      r.boostTimer = max(r.boostTimer or 0, 1.4)
      if r.isPlayer then
        sfx.play("milk")
        G.spawnEmote(r, "cheer", 0.9)
        G.showBubble(G.trackQuip(r.drv, "fish", "FISCH VOM HIMMEL!"), 1.2, G.C.gold)
      end
      return
    end
    if not r.item then
      G.PHYS.giveRandomItem(r)
      if r.isPlayer then r.rouletteTimer = 0.55 end
    else
      r.boostTimer = max(r.boostTimer or 0, 1.3)
    end
    if r.isPlayer then
      sfx.play("milk")
      G.spawnEmote(r, "star", 0.9)
      G.showBubble(G.trackQuip(r.drv, "star", "WUNSCH ERFUELLT!"), 1.3, G.C.gold)
    end
  end

  --- Je Physikschritt: Rundenwechsel, Schaefchen, Sternschnuppen, Mond-Sog, Absturz-Korb, Motive.
  function Z10.update(dt, now, pl)
    if not G.segs then return end
    local lap = G.ROUTES.raceLap()   -- der Fuehrende bestimmt, wann sich die Strecke verwandelt
    if lap ~= Z10.lapState then Z10.setLapState(lap, now) end
    if not Z10.started then
      Z10.started = true
      playSnd("snore")
    end
    if not Z10.motifShown and (G.raceTime or 0) > 2.2 then
      Z10.motifShown = true
      G.showBubble(MOTIF_TXT[Z10.motif], 2.2, G.C.gold)
    end
    if Z10.announceAt and now >= Z10.announceAt then
      G.showBubble(Z10.announceTxt, 2.4, G.C.gold)
      Z10.announceAt, Z10.announceTxt = nil, nil
    end
    local racers = G.racers or {}

    -- Schaefchen: Pose wechselt (huepfen), "Maeh" wenn der Spieler eins ueberstanden hat
    local hopPose = (floor(now * 3.2) % 2 == 0)
    for _, ob in ipairs(Z10.sheep or {}) do
      ob.kind = hopPose and "sheepJump" or "sheep"
      if pl and ob.alertedLap == pl.lap and ob._maehLap ~= pl.lap then
        ob._maehLap = pl.lap
        Z10.sheepCount = Z10.sheepCount + 1
        playSnd("maeh")
      end
    end

    -- Sternschnuppen (ab Runde 2) bzw. Fischregen (Motiv, ab Runde 1)
    local wantStars = (Z10.stage >= 2)
    local wantFish = (Z10.motif == "fish")
    if pl and (wantStars or wantFish) and now >= Z10.nextStarAt and #Z10.stars < 3 then
      local kind = (wantFish and (not wantStars or (floor(now) % 2 == 0))) and "fish" or "star"
      spawnStar(pl, now, kind)
      Z10.nextStarAt = now + ((kind == "fish") and 3.2 or 5.5)
    end
    for k = #Z10.stars, 1, -1 do
      local st = Z10.stars[k]
      local age = now - st.t0
      if age > STAR_WARN + STAR_LIFE then
        table.remove(Z10.stars, k)
      elseif age >= STAR_WARN then
        for _, r in ipairs(racers) do
          if segDist(r.z, st.z) < 110 and abs(r.x - st.x) < 0.30 and (r.spinTimer or 0) <= 0 then
            collectStar(r, st)
            table.remove(Z10.stars, k)
            break
          end
        end
      end
    end

    -- Spielzeugmaus (Motiv): rennt vor dem Spieler her, wer sie faengt, bekommt Turbo
    local ms = Z10.mouse
    if ms and pl then
      ms.ph = ms.ph + dt
      local d = (ms.z - pl.z) % G.TRACK_LEN
      if d > G.TRACK_LEN * 0.5 or d > 6000 then
        -- zu weit weg oder ueberholt: wieder vor den Spieler setzen
        ms.z = (pl.z + 2600) % G.TRACK_LEN
      end
      ms.z = (ms.z + (pl.speed or 0) * 0.78 * dt) % G.TRACK_LEN
      local msg = G.segs[(floor(ms.z / G.SEG_LEN) % NUM_SEGS) + 1]
      if msg and (msg.gap or msg.kicker) then ms.z = (ms.z + G.SEG_LEN * 2) % G.TRACK_LEN end
      ms.x = sin(ms.ph * 1.3) * 0.6
      if ms.caughtLap ~= lap and segDist(pl.z, ms.z) < 120 and abs(pl.x - ms.x) < 0.32 then
        ms.caughtLap = lap
        pl.boostTimer = max(pl.boostTimer or 0, 2.4)
        sfx.play("boost")
        G.spawnEmote(pl, "cheer", 1.0)
        G.showBubble(G.trackQuip(pl.drv, "mouse", "MAUS GEFANGEN!"), 1.4, G.C.pink)
        ms.z = (pl.z + 9000) % G.TRACK_LEN
      end
    end

    -- Mond-Sog (Runde 3): Warnen (Augen gluehen) -> Saugen (Zug zur offenen Seite) -> Pause
    local sog = Z10.sog
    if sog and sog.active then
      sog.t = sog.t + dt
      local cyc = sog.t % (SOG_WARN + SOG_SUCK + SOG_REST)
      local phase = (cyc < SOG_REST) and "rest" or ((cyc < SOG_REST + SOG_WARN) and "warn" or "suck")
      if phase ~= sog.phase then
        sog.phase = phase
        local plNear = pl and Z10.moonSegs[1] and
                       ((Z10.moonSegs[1] - ((floor(pl.z / G.SEG_LEN) % NUM_SEGS) + 1)) % NUM_SEGS) < 60
        local plIn = pl and G.segs[(floor(pl.z / G.SEG_LEN) % NUM_SEGS) + 1].moonZone
        if phase == "suck" and (plNear or plIn) then
          playSnd("suck", "hiss")
          if not sog.announced then
            sog.announced = true
            G.showBubble(G.trackQuip(pl.drv, "moonSuck", "DER MOND IST EIN STAUBSAUGER!!"), 2.0, G.C.red)
          end
        end
      end
      if phase == "suck" then
        local side = Z10.moonSide or 1
        for _, r in ipairs(racers) do
          local sg = G.segs[(floor(r.z / G.SEG_LEN) % NUM_SEGS) + 1]
          if sg and sg.moonZone and (r.starTimer or 0) <= 0 then
            r.x = r.x + side * SOG_PULL * dt
            if r.isPlayer then
              G.camShake = max(G.camShake or 0, 0.10)
            else
              r.x = clamp(r.x, -1.05, 1.05)   -- KI faellt nicht, haelt sich am Rand
            end
          end
        end
      end
    end

    -- Absturz: Lolas blauer Korb faengt das Kart auf und federt es zurueck
    if (G.fallTimer or 0) > 0 then
      local f = Z10.fall
      if not f then
        f = { bounces = 0 }
        Z10.fall = f
      end
      -- Der Korb wandert unter dem abdriftenden Kart mit (weit genug neben der Bahn, sonst verdeckt
      -- sie ihn aus der Kamerasicht)
      if pl then
        local side = G.fallSide or 1
        f.x, f.y, f.z = G.evalTrack3D(pl.z, side * max(2.2, abs(pl.x)))
      end
      if (G.fallDropY or 0) <= BASKET_DROP and (G.fallVy or 0) < 0 and f.bounces < 2 then
        f.bounces = f.bounces + 1
        G.fallDropY = BASKET_DROP
        G.fallVy = (f.bounces == 1) and 17.0 or 9.0
        playSnd("boing", "hop")
        if f.bounces == 1 and pl then G.showBubble(G.trackQuip(pl.drv, "basket", "BOING! Lolas blauer Korb!"), 1.3, G.C.blue) end
      end
    elseif Z10.fall then
      Z10.fall.fade = (Z10.fall.fade or 0) + dt
      if Z10.fall.fade > 1.2 then Z10.fall = nil end
    end

    -- Wecker: klingelt in der letzten Runde, sobald der Spieler die Wecker-Kurve erreicht
    if pl and Z10.stage == 3 and Z10.alarmLap ~= lap then
      local sg = G.segs[(floor(pl.z / G.SEG_LEN) % NUM_SEGS) + 1]
      if sg and sg.zone == 8 then
        Z10.alarmLap = lap
        playSnd("alarm")
        G.showBubble(G.trackQuip(pl.drv, "wake", "RIIING! Nicht aufwachen... erst ins Ziel!"), 2.2, G.C.gold)
      end
    end
  end

  --- Zustand fuer die Deko: welches Mondbild gerade gilt.
  function Z10.moonSprite(now)
    local spr = R3H.spr
    local stage = Z10.stage or 1
    if stage == 3 then
      local ph = Z10.sog and Z10.sog.phase
      if ph == "suck" then return spr.z10MoonSuck end
      if ph == "warn" then return (floor(now * 6) % 2 == 0) and spr.z10MoonSuck or spr.z10MoonDobby end
      return spr.z10MoonDobby
    end
    if stage == 2 and (now % 4.2) < 0.7 then return spr.z10MoonBlink end
    return spr.z10MoonMilk
  end

  ---------------------------------------------------------------------------
  -- 5. Laufzeit-Deko
  ---------------------------------------------------------------------------
  --- 3D-Modelle vor r3d.render(): die Spielzeugmaus flitzt in Laufrichtung ueber die Bahn.
  function Z10.pushMeshes(now, near)
    local ms = Z10.mouse
    if not (ms and G.M3.has("mouse")) or ms.caughtLap == (Z10.lapState or 1) then return end
    local x, y, z, tx, _, tz, rx, rz = G.evalTrack3D(ms.z, ms.x)
    if not (x and near(x, y, z, 140)) then return end
    local dir = (cos(ms.ph * 1.3) < 0) and -1 or 1
    r3d.mesh(G.M3.id.mouse, x, y + 0.5 + abs(sin(now * 14)) * 0.15, z, math.atan(rx * dir + tx, rz * dir + tz), 1.7, 0, sin(now * 28) * 0.05)
  end

  --- Weltbezogene Deko nach r3d.render(): Mond, Zzz, Wecker, Ringe, Sternschnuppen, Maus, Korb, Astronaut.
  function Z10.drawDecorWorld(now)
    local spr = R3H.spr
    local camX, camY, camZ = G.cam3dX or 0, G.cam3dY or 0, G.cam3dZ or 0
    local cFx, cFz = sin(G.cam3dYaw or 0), cos(G.cam3dYaw or 0)
    local function vis(x, z, maxD2)
      local dx, dz = x - camX, z - camZ
      return (dx * cFx + dz * cFz) > 1.0 and (dx * dx + dz * dz) < maxD2 * G.view2
    end
    local lap = Z10.lapState or 1
    local segs = G.segs

    -- Milchmond (schwebt, wackelt leicht; beim Saugen staerker)
    local mp = Z10.moonPos
    if mp and vis(mp.x, mp.z, 330 * 330) then
      local img = Z10.moonSprite(now)
      local suck = Z10.sog and Z10.sog.active and Z10.sog.phase == "suck"
      local bob = sin(now * 0.8) * 1.2
      local shake = suck and sin(now * 40) * 2.0 or 0
      if img then r3d.sprite(img, mp.x, mp.y + bob, mp.z, mp.h, shake, false) end
      -- Waehrend des Saugens fliegen Zzz und Sterne von der Strecke in den Mond
      if suck and spr.z10Zzz then
        for k = 0, 5 do
          local si = Z10.moonSegs[((k * 7) % #Z10.moonSegs) + 1]
          local s = segs[si]
          local u = ((now * 0.9 + k * 0.17) % 1.0)
          local x = s.wx + (mp.x - s.wx) * u
          local z = s.wz + (mp.z - s.wz) * u
          local y = s.wy + 1.0 + (mp.y + mp.h * 0.45 - s.wy) * u
          local img2 = (k % 2 == 0) and spr.z10Zzz or spr.z10StarFall
          if img2 and vis(x, z, 200 * 200) then r3d.sprite(img2, x, y, z, 2.4 * (1.0 - u * 0.6), u * 30, false) end
        end
      end
    end

    -- Zzz steigen aus Lolas Korb auf
    local bp = Z10.basketPos
    if bp and spr.z10Zzz and vis(bp.x, bp.z, 200 * 200) then
      for k = 0, 2 do
        local u = (now * 0.35 + k / 3) % 1.0
        r3d.sprite(spr.z10Zzz, bp.x + u * 3.0, bp.y + u * 7.0, bp.z, 2.0 + u * 2.0, sin(now * 2 + k) * 6, false)
      end
    end

    -- Wecker: klingelt in der letzten Runde (wackelt)
    local cp = Z10.clockPos
    if cp and vis(cp.x, cp.z, 220 * 220) then
      local ring = (Z10.stage == 3) and (floor(now * 8) % 2 == 0)
      local img = ring and spr.z10ClockRing or spr.z10Clock
      if img then r3d.sprite(img, cp.x, cp.y, cp.z, 16.0, ring and 3 or 0, false) end
    end

    -- Sternen-Ringe auf der Flugbahn (abgeholte verschwinden bis zur naechsten Runde)
    local pl = G.MP.localPlayer()
    for _, rg in ipairs(Z10.rings or {}) do
      local sg = segs[rg.seg]
      local x, z = sg.wx + sg.rx * sg.hw * rg.lane, sg.wz + sg.rz * sg.hw * rg.lane
      local y = sg.wy + 1.2 - 3.5
      local done = pl and pl._ringLap and pl._ringLap[rg.seg] == pl.lap
      if spr.z10RingStar and not done and vis(x, z, 160 * 160) then
        r3d.sprite(spr.z10RingStar, x, y, z, 7.0 * (1.0 + sin(now * 4.0 + rg.seg) * 0.05), now * 20 % 360, false)
      end
    end

    -- Sternschnuppen / Fische: erst Markierung, dann Einschlag, dann liegt sie funkelnd da
    for _, st in ipairs(Z10.stars or {}) do
      local x, y, z = G.evalTrack3D(st.z, st.x)
      if x and vis(x, z, 150 * 150) then
        local age = now - st.t0
        if age < STAR_WARN then
          if spr.z10StarMark then
            r3d.sprite(spr.z10StarMark, x, y + 0.1, z, 1.2 + sin(now * 12) * 0.15, 0, false)
          end
          local u = age / STAR_WARN
          local img = (st.kind == "fish") and spr.z10Fish or spr.z10StarFall
          if img then r3d.sprite(img, x + (1 - u) * 10, y + (1 - u) * 26, z, 2.6, 0, st.kind == "fish") end
        else
          local img = (st.kind == "fish") and spr.z10Fish or spr.z10StarFall
          if img then r3d.sprite(img, x, y + 0.2 + abs(sin(now * 5)) * 0.4, z, 2.0, sin(now * 3) * 10, false) end
        end
      end
    end

    -- Sternenbogen ueber der Luecke des Sternensprungs
    local lp = Z10.leap
    if lp and spr.z10StarFall then
      for k = 0, 4 do
        local s = lp.segs[lp.leap.from + k]
        if s and vis(s.wx, s.wz, 130 * 130) then
          r3d.sprite(spr.z10StarFall, s.wx, s.wy + 3.0 + sin((k + 0.5) / 5 * math.pi) * 2.4, s.wz, 1.5, sin(now * 3 + k) * 14, false)
        end
      end
    end

    -- Spielzeugmaus (Motiv)
    local ms = Z10.mouse
    if ms and spr.toyMouse and ms.caughtLap ~= lap and not G.M3.has("mouse") then
      local x, y, z = G.evalTrack3D(ms.z, ms.x)
      if x and vis(x, z, 140 * 140) then
        r3d.sprite(spr.toyMouse, x, y + abs(sin(now * 14)) * 0.15, z, 1.6, 0, cos(ms.ph * 1.3) < 0)
      end
    end

    -- Auffang-Korb unter dem fallenden Kart
    local f = Z10.fall
    if f and spr.z10BasketB and f.x then
      local sink = (f.fade or 0) * 6.0
      r3d.sprite(spr.z10BasketB, f.x, f.y + BASKET_DROP - 1.6 - sink, f.z, 5.5, 0, false)
    end

    -- Seltene Ueberraschung: Dobby schwebt als Astronaut ueber die Milchstrasse
    if Z10.astro and spr.z10Astro then
      local s = segs[segAt(MILK_A + ((now * 0.05) % 1.0) * (MILK_B - MILK_A))]
      local x, z = s.wx + s.rx * (s.hw + 14), s.wz + s.rz * (s.hw + 14)
      if vis(x, z, 200 * 200) then r3d.sprite(spr.z10Astro, x, s.wy + 6 + sin(now * 1.3) * 2, z, 5.0, sin(now) * 12, false) end
    end
  end

  --- Bildschirm-Deko vor dem HUD: in der letzten Runde dunkelt der Traum beim Saugen leicht rot ab.
  function Z10.drawDecorScreen(now)
    local sog = Z10.sog
    if not (sog and sog.active) or not gfx.rect_alpha then return end
    local pl = G.MP.localPlayer()
    if not pl then return end
    local sg = G.segs[(floor(pl.z / G.SEG_LEN) % NUM_SEGS) + 1]
    if sg and sg.moonZone and sog.phase ~= "rest" then
      local a = (sog.phase == "suck") and 46 or ((floor(now * 6) % 2 == 0) and 30 or 0)
      if a > 0 then gfx.rect_alpha(0, 0, G.W or 640, G.H or 332, gfx.rgb(170, 40, 80), a) end
    end
  end

  --- Minimap-Hintergrund: Milchmond, Lolas Korb, Wecker.
  function Z10.drawMinimapDecor()
    if not Z10.mapXf then return end
    local mp = Z10.moonPos
    if mp then
      local x, y = Z10.mapXf(mp.x, mp.z)
      local c = ((Z10.stage or 1) == 3) and gfx.rgb(240, 80, 90) or gfx.rgb(250, 244, 222)
      gfx.circle(floor(x), floor(y), 4, c)
    end
    local bp = Z10.basketPos
    if bp then
      local x, y = Z10.mapXf(bp.x, bp.z)
      gfx.circle(floor(x), floor(y), 2, gfx.rgb(150, 150, 156))
    end
  end
end
