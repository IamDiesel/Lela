-- Lola-Kart 3D · Strecke 11: "Tierarztpraxis Dr. Pfote"
--
-- Lola soll zum Tierarzt und will nur eins: raus. Jede Runde ist ein Fluchtversuch quer durch die
-- ganze Praxis. In Runde 1 und 2 ist die Haustuer am Ende zu, in Runde 3 steht sie offen.
--
-- Route (Innenraeume mit Decke, im Uhrzeigersinn, ~2 Minuten pro Runde):
--   1 Windfang (Start vor der Haustuer) -> 2 Wartezimmer-Slalom um zwei Stuhlinseln (Bello) ->
--   3 Empfang am Tresen mit Leckerli-Glas -> 4 Flur nach Sueden -> 5 Hunderampe auf den
--   Behandlungstisch (Waage) mit Absprung -> 6 Gleitflug -> 7 OP-Kehre um die Trennwand ->
--   8 Apotheke: oben ueber das Regalbrett (ohne Bande!) -> 4 Flur (Suedteil) -> 9 Hundephysio mit
--   Laufbaendern -> 10 Roentgen-Tunnel -> 11 Katzenstation mit Kratzbaum-Schikane -> Ziel.
--
-- Was sich bewegt und je Runde wechselt (Z11.update ueber den Track-Hook `update`):
--   * Runde 1: Bello schlaeft, Dr. Pfote winkt am Empfang, die Laufbaender laufen mit (Turbo).
--   * Runde 2 "Aufgerufen!": Gong, Bello bellt (schiebt Karts zur Seite), der Flur ist gewischt,
--     Dr. Pfote misst am Behandlungstisch mit dem Riesen-Thermometer Fieber, die Laufbaender
--     laufen gegen die Fahrtrichtung ("Training!").
--   * Runde 3 "Der Kescher!": Bello bellt oefter, Dr. Pfote jagt mit dem Kescher durch den Flur,
--     die Laufbaender laufen wieder mit, die Haustuer steht offen.
--   * Immer: Leckerli-Glas am Tresen (dicht vorbei = umgestossen, Leckerli geben Turbo), Waage,
--     Patient des Tages (Papagei, Hamsterkugel oder Schildkroete), selten Dobby mit Pflaster.
--
-- Bauweise: Grundriss, Waende und Hindernis-Kaesten sind Daten (Abschnitt 1). Daraus entstehen die
-- Geometrie (Abschnitt 4) und die Abstandspruefung fuer Tests (Abschnitt 7, Z11.debugPlan): Fahrbahn,
-- Kart und Kamera duerfen keine Wand schneiden; Billboards muessen hoch genug aufgeloest sein, damit
-- der Renderer sie nicht vor dem Vorbeifahren verwirft (SPRITE_MAX_SCALE: Tab5 6, App 10).
--
-- Aufbau dieses Moduls (alles strecken-lokal im Namensraum G.Z11):
--   1. Grundriss, Route & Spruenge
--   2. Assets (Sprites, Wand-Bilder, Texturen, Geraeusche)
--   3. Geometrie-Helfer und Segmente
--   4. Streckenbau: Raeume, Moebel je Raum, Fahrbahn, Deko
--   5. Laufzeit: Rundenwechsel, Bello, Glas & Leckerli, Waage, Laufbaender, Dr. Pfote, Patient
--   6. Laufzeit-Deko und Minimap
--   7. Test-Hilfen: Grundriss-Ausgabe und Abstandspruefung
--
-- Registrierung in G.TRACKS (Name, Texte, Zonen, Hooks, Sprueche): data/track11_tierarzt_data.lua.
return function(G)
  local C, R3H = G.C, G.R3H
  local floor, sqrt, sin, cos, abs, min, max = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max
  local clamp = G.clamp

  local Z11 = {}
  G.Z11 = Z11

  ---------------------------------------------------------------------------
  -- 1. Grundriss, Route & Spruenge
  ---------------------------------------------------------------------------
  -- Gebaeude (Aussenmasse) und Hoehen. x = Osten, z = Norden.
  local BX0, BX1, BZ0, BZ1 = 0.0, 620.0, 0.0, 560.0
  local CEIL = 96.0          -- Deckenhoehe
  local DOOR_H = 64.0        -- Hoehe der Durchgaenge (Tuersturz darueber)
  local WALL_T = 2.0         -- halbe Wanddicke
  local Y_TABLE = 30.0       -- Behandlungstisch
  local Y_SHELF = 18.0       -- Brett des Apothekenregals
  -- Die Engine fuehrt hoechstens 512 Strecken-Segmente (MAX_TRACK_SEGS im Renderer). Die Runde ist
  -- ~2550 Einheiten lang, also ~5 Einheiten je Segment; SEG_LEN wird passend dazu groesser gewaehlt
  -- (siehe G.buildVet3D), damit das Tempo in der Welt dem der anderen Strecken entspricht.
  local NUM_SEGS = 512
  local WORLD_PER_Z = 3.0 / 480.0   -- Welt-Einheiten je Strecken-z (wie Strecke 6-10)
  Z11.NUM_SEGS = NUM_SEGS

  -- Raeume { Schluessel, x0, z0, x1, z1 } (erster Treffer gilt): Boden, Wandfarbe, Minimap
  local ROOMS = {
    { "wf", 0,   380, 140, 560 },   -- Windfang mit Haustuer (Start/Ziel)
    { "wz", 140, 380, 400, 560 },   -- Wartezimmer
    { "em", 400, 380, 620, 560 },   -- Empfang
    { "fl", 540, 0,   620, 380 },   -- Flur
    { "op", 140, 160, 250, 380 },   -- OP-Kehre (Westende der Mitte)
    { "bh", 250, 270, 540, 380 },   -- Behandlungszimmer
    { "ap", 250, 160, 540, 270 },   -- Apotheke
    { "ph", 340, 0,   540, 160 },   -- Hundephysio
    { "rx", 140, 0,   340, 160 },   -- Roentgen
    { "ks", 0,   0,   140, 380 },   -- Katzenstation
  }

  -- Waende { Achse, Lage, von, bis, { Durchgaenge {von, bis}, ... } }.
  -- Achse "x": Wand bei x = Lage, sie reicht von z = von bis z = bis (Achse "z" entsprechend).
  local WALLS = {
    -- Aussenwaende
    { "z", BZ0, BX0, BX1, {} },
    { "z", BZ1, BX0, BX1, { { 40, 100 } } },                       -- Haustuer (Nordwand Windfang)
    { "x", BX0, BZ0, BZ1, {} },
    { "x", BX1, BZ0, BZ1, {} },
    -- Innenwaende
    { "x", 140, 380, 560, { { 448, 548 } } },                       -- Windfang | Wartezimmer
    { "x", 400, 380, 560, { { 425, 540 } } },                       -- Wartezimmer | Empfang
    { "z", 380, 0,   540, { { 22, 118 } } },                        -- Nordreihe | Mitte (Tuer Katzenst.)
    { "x", 540, 0,   380, { { 22, 138 }, { 176, 254 }, { 282, 370 } } },   -- Flur-Westwand
    { "z", 270, 250, 540, {} },                                     -- Trennwand Behandlung | Apotheke
    -- Ihre Verlaengerung in die OP-Kehre mit der Miau-Tuer baut buildCatDoor (niedriger, mit Klappe)
    { "z", 160, 140, 540, {} },                                     -- Suedreihe | Mitte
    { "x", 140, 0,   380, { { 30, 130 } } },                        -- Katzenstation | Mitte
    { "x", 340, 0,   160, { { 30, 130 } } },                        -- Roentgen | Physio
  }

  -- Kontrollpunkte { x, y, z, halbeBreite, zone, Belag [, Marke] }
  -- Belag: "mat" Fussmatte, "floor" Praxisboden, "ramp" Hunderampe (gerade Steigung),
  --        "table" Behandlungstisch, "kick" Absprungkante, "air" Flugphase (Wurfparabel),
  --        "shelfUp"/"shelfDn" Auf-/Abfahrt zum Regalbrett, "shelf" Regalbrett (ohne Bande!),
  --        "belt" Laufband-Abschnitt, "tunnel" Roentgen-Tunnel.
  local CPS = {
    -- Zone 1: Windfang - Start vor der Haustuer, dann Rechtskurve ins Wartezimmer
    { 70, 0, 420, 7.0, 1, "mat", "start" }, { 70, 0, 456, 7.0, 1, "floor" }, { 84, 0, 490, 7.0, 1, "floor" },
    { 114, 0, 504, 7.0, 1, "floor" },
    -- Zone 2: Wartezimmer - Slalom um zwei Stuhlinseln
    { 156, 0, 508, 7.0, 2, "floor", "wait" }, { 208, 0, 512, 7.0, 2, "floor" }, { 256, 0, 470, 7.0, 2, "floor", "dog" },
    { 300, 0, 428, 7.0, 2, "floor" }, { 348, 0, 442, 7.0, 2, "floor" }, { 384, 0, 476, 7.0, 2, "floor" },
    -- Zone 3: Empfang - dicht am Tresen (Nordwand) entlang, dann in den Flur
    { 428, 0, 496, 7.0, 3, "floor", "desk" }, { 486, 0, 512, 7.0, 3, "floor", "jar" }, { 536, 0, 506, 7.0, 3, "floor" },
    { 568, 0, 480, 7.0, 3, "floor" },
    -- Zone 4: Flur nach Sueden, scharf rechts ins Behandlungszimmer
    { 580, 0, 440, 7.0, 4, "floor", "hall" }, { 581, 0, 394, 7.0, 4, "floor" }, { 576, 0, 350, 7.0, 4, "floor" },
    { 552, 0, 328, 7.0, 4, "floor" },
    -- Zone 5: Behandlung - Hunderampe auf den Tisch, Waage, Absprung
    { 522, 0, 326, 6.4, 5, "ramp", "ramp" }, { 494, Y_TABLE * 0.5, 326, 6.4, 5, "ramp" },
    { 466, Y_TABLE, 326, 6.4, 5, "ramp" }, { 436, Y_TABLE, 326, 6.4, 5, "table", "table" },
    { 404, Y_TABLE + 1.2, 326, 6.4, 5, "kick", "lip" },
    -- Zone 6: Flug zurueck auf den Boden
    { 372, 16, 326, 6.6, 6, "air" }, { 328, 0, 324, 7.0, 6, "floor", "land" },
    -- Zone 7: OP-Kehre um das Ende der Trennwand
    { 286, 0, 322, 7.0, 7, "floor", "op" }, { 240, 0, 318, 7.0, 7, "floor" }, { 204, 0, 298, 7.0, 7, "floor" },
    { 190, 0, 262, 7.0, 7, "floor", "turn" }, { 204, 0, 228, 7.0, 7, "floor" }, { 240, 0, 212, 7.0, 7, "floor" },
    -- Zone 8: Apotheke - hinauf aufs Regalbrett und wieder hinunter
    { 276, 0, 212, 7.0, 8, "floor", "pharm" }, { 300, 0, 212, 6.0, 8, "shelfUp" },
    { 336, Y_SHELF, 212, 6.0, 8, "shelfUp", "shelfA" }, { 392, Y_SHELF, 212, 6.0, 8, "shelf" },
    { 448, Y_SHELF, 212, 6.0, 8, "shelf", "shelfB" }, { 484, 0, 212, 6.0, 8, "shelfDn" },
    { 508, 0, 212, 7.0, 8, "floor" },
    -- Zone 4 (Flur, Suedteil): aus der Apotheke in den Flur, nach Sueden, rechts ins Physio
    { 548, 0, 212, 7.0, 4, "floor", "hall2" }, { 574, 0, 192, 7.0, 4, "floor" }, { 580, 0, 152, 7.0, 4, "floor", "net" },
    { 576, 0, 106, 7.0, 4, "floor" }, { 552, 0, 82, 7.0, 4, "floor" },
    -- Zone 9: Hundephysio - Laufbaender
    { 518, 0, 80, 7.0, 9, "belt", "belt" }, { 472, 0, 80, 7.0, 9, "belt" }, { 426, 0, 80, 7.0, 9, "belt" },
    { 386, 0, 80, 7.0, 9, "floor", "beltEnd" },
    -- Zone 10: Roentgen - Tunnel durch das Geraet
    { 342, 0, 80, 7.0, 10, "floor", "xrayIn" }, { 304, 0, 80, 6.6, 10, "tunnel", "xray" },
    { 252, 0, 80, 6.6, 10, "tunnel" }, { 204, 0, 80, 6.6, 10, "tunnel" }, { 166, 0, 80, 7.0, 10, "floor", "xrayOut" },
    -- Zone 11: Katzenstation - Boxenreihen, Schikane um den Kratzbaum, zurueck in den Windfang
    { 122, 0, 82, 7.0, 11, "floor", "cats" }, { 88, 0, 100, 7.0, 11, "floor" }, { 72, 0, 140, 7.0, 11, "floor" },
    { 70, 0, 186, 7.0, 11, "floor" }, { 50, 0, 232, 7.0, 11, "floor", "tree" }, { 64, 0, 282, 7.0, 11, "floor" },
    { 70, 0, 330, 7.0, 11, "floor", "final" }, { 70, 0, 384, 7.0, 1, "mat" },
  }
  local NCP = #CPS

  -- Rampensprung vom Behandlungstisch (Wurfparabel, nach `deploy` Einheiten oeffnet der Schirm)
  local JUMP = {
    lip = "lip", land = "land", extraSlope = 0.18, minSpd = 0.0, landHalfX = 1.8, respawn = "table",
    deploy = 6.0, glide = 0.35, ringAt = 0.5,
    launchTxt = "VOM TISCH GESPRUNGEN! SCHIRM AUF!", missTxt = "Daneben! Zurueck auf den Tisch!",
  }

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
  Z11.segAt = segAt

  local CP_TAGS = {}
  for i, cp in ipairs(CPS) do
    if cp[7] then CP_TAGS[cp[7]] = i end
  end
  local function cpIdx(tag)
    return CP_TAGS[tag] or error("Strecke 11: Marke fehlt: " .. tostring(tag))
  end
  --- Segment an einer Marke, optional um `off` Kontrollpunkte verschoben.
  local function segAtTag(tag, off)
    return segAt(cpIdx(tag) + (off or 0))
  end
  Z11.segAtTag = segAtTag

  --- Raum-Schluessel an einer Bodenposition (nil = ausserhalb).
  local function roomAt(x, z)
    for _, r in ipairs(ROOMS) do
      if x >= r[2] and x <= r[4] and z >= r[3] and z <= r[5] then return r[1] end
    end
    return nil
  end
  Z11.roomAt = roomAt

  ---------------------------------------------------------------------------
  -- 2. Assets
  ---------------------------------------------------------------------------
  -- Billboards. Grosse Figuren nah an der Fahrbahn sind hoch aufgeloest gezeichnet: der Renderer
  -- verwirft Sprites, die mehr als 6-fach (Tab5) vergroessert wuerden (siehe Z11.debugPlan).
  local SPRITE_FILES = {
    z11DogSleep   = "sprites/prop_k11_dog_sleep.png",
    z11DogAwake   = "sprites/prop_k11_dog_awake.png",
    z11DogBark    = "sprites/prop_k11_dog_bark.png",
    z11Magazines  = "sprites/prop_k11_magazines.png",
    z11Jar        = "sprites/prop_k11_jar.png",
    z11JarTipped  = "sprites/prop_k11_jar_tipped.png",
    z11Treat      = "sprites/prop_k11_treat.png",
    z11Wet        = "sprites/prop_k11_wet.png",
    z11Bucket     = "sprites/prop_k11_bucket.png",
    z11Plant      = "sprites/prop_k11_plant.png",
    z11DobbyPat   = "sprites/prop_k11_dobby_patient.png",
    z11VetWave    = "sprites/prop_k11_vet_wave.png",
    z11VetThermo  = "sprites/prop_k11_vet_thermo.png",
    z11CatFaceA   = "sprites/prop_k11_catface_a.png",
    z11CatFaceB   = "sprites/prop_k11_catface_b.png",
    z11Ball       = "sprites/prop_k11_ball.png",
    z11DogCone    = "sprites/prop_k11_dog_cone.png",
    z11Rabbit     = "sprites/prop_k11_rabbit.png",
    -- Dynamische Hindernisse: Schluessel == ob.kind (der Renderer sucht R3H.spr[kind])
    thermo        = "sprites/prop_k11_thermo.png",
    vetnet        = "sprites/prop_k11_vet_net.png",
    bowl          = "sprites/prop_k11_bowl.png",
    parrot        = "sprites/prop_k11_parrot.png",
    hamster       = "sprites/prop_k11_hamster.png",
    turtle        = "sprites/prop_k11_turtle.png",
    bucket        = "sprites/prop_k11_bucket.png",
  }
  -- Wand-Bilder: flache, deckende Bild-Vierecke (r3d.add_quad_sprite, max. 24 je Strecke, MAX_SPR_TEX).
  -- Schilder, Boxenfronten und Waage baut tools/build_vet_wallpics.py aus den Sprites.
  local WALLPIC_FILES = {
    z11PicDoor    = "sprites/wall_k11_door.png",
    z11PicAquar   = "sprites/wall_k11_aquarium.png",
    z11PicTeeth   = "sprites/wall_k11_poster_teeth.png",
    z11PicFit     = "sprites/wall_k11_poster_fit.png",
    z11PicXrayCat = "sprites/wall_k11_xray_cat.png",
    z11PicXrayDob = "sprites/wall_k11_xray_dobby.png",
    z11PicXrayDog = "sprites/wall_k11_xray_dog.png",
    z11PicWash    = "sprites/wall_k11_poster_wash.png",
    z11PicDoorOpen = "sprites/wall_k11_door_open.png",   -- ersetzt z11PicDoor in Runde 3
    z11SignDesk   = "sprites/wall_k11_sign_desk.png",
    z11SignRoom   = "sprites/wall_k11_sign_room.png",
    z11SignXray   = "sprites/wall_k11_sign_xray.png",
    z11SignWait   = "sprites/wall_k11_sign_wait.png",
    z11SignPhysio = "sprites/wall_k11_sign_physio.png",
    z11SignPharm  = "sprites/wall_k11_sign_pharm.png",
    z11SignCats   = "sprites/wall_k11_sign_cats.png",
    z11SignClosed = "sprites/wall_k11_sign_closed.png",
    z11CageA      = "sprites/wall_k11_cage_a.png",
    z11CageB      = "sprites/wall_k11_cage_b.png",
    z11CageC      = "sprites/wall_k11_cage_c.png",
    z11CageEyes   = "sprites/wall_k11_cage_eyes.png",
    z11CageEmpty  = "sprites/wall_k11_cage_empty.png",
    z11Scale      = "sprites/wall_k11_scale.png",
  }

  -- Geraeusche: einmal pro Spielsitzung laden (sfx.load_wav belegt dauerhaft einen WAV-Platz)
  local SOUND_FILES = {
    bark    = "audio/snd_k11_bark.wav",
    chime   = "audio/snd_k11_chime.wav",
    clatter = "audio/snd_k11_clatter.wav",
    whoosh  = "audio/snd_k11_whoosh.wav",
  }

  local function loadSounds()
    if G.z11Wav or not (sfx and sfx.load_wav) then return end
    G.z11Wav = {}
    for key, path in pairs(SOUND_FILES) do G.z11Wav[key] = sfx.load_wav(path) end
  end

  --- Spielt ein Strecken-Geraeusch ab (falls geladen), sonst den angegebenen Standard-Effekt.
  local function playSnd(key, fallback)
    local id = G.z11Wav and G.z11Wav[key]
    if id and sfx.play_wav then sfx.play_wav(id, false)
    elseif fallback then sfx.play(fallback) end
  end

  function Z11.loadAssets()
    local spr = R3H.spr
    loadSounds()
    if spr.z11Ready then return end
    spr.z11Ready = true
    spr.glider = spr.glider or gfx.load_sprite("sprites/prop_glider.png")
    for key, path in pairs(SPRITE_FILES) do spr[key] = spr[key] or gfx.load_sprite(path) end
    for key, path in pairs(WALLPIC_FILES) do spr[key] = spr[key] or gfx.load_sprite(path) end
  end

  function Z11.unloadAssets()
    local spr = R3H.spr
    if not spr.z11Ready then return end
    spr.z11Ready = false
    for _, list in ipairs({ SPRITE_FILES, WALLPIC_FILES }) do
      for key in pairs(list) do
        if spr[key] and gfx.free_sprite then gfx.free_sprite(spr[key]) end
        spr[key] = nil
      end
    end
  end

  local TX = {
    FLOOR = 1, COUNTER = 3, STEEL = 4, RAMP = 5, TUNNEL = 6, MAT = 7, PARQUET = 8,
    BELT = 9, SHELF = 10, TILEBLUE = 11, BELT_R = 12, TURBO = 16,
  }
  Z11.TX = TX
  local BELT_SCROLL_FAST, BELT_SCROLL_SLOW = 1.9, -1.0   -- Laufband-Texturen je Sekunde, positiv = Fahrtrichtung
  local BELT_FILES = { fast = "sprites/tex_k11_belt_fast.png", slow = "sprites/tex_k11_belt_slow.png" }

  local function initTextures()
    if not (r3d and r3d.gen_tex) then return end
    local function tex(slot, file, preset, cA, cB)
      if not (r3d.load_tex and r3d.load_tex(slot, file)) then r3d.gen_tex(slot, preset, cA, cB) end
    end
    tex(TX.FLOOR,    "sprites/tex_k11_floor.png",    "tiles",   gfx.rgb(206, 228, 220), gfx.rgb(180, 204, 196))
    tex(TX.COUNTER,  "sprites/tex_k11_counter.png",  "wood",    gfx.rgb(200, 156, 104), gfx.rgb(170, 126, 80))
    tex(TX.STEEL,    "sprites/tex_k11_steel.png",    "asphalt", gfx.rgb(200, 206, 214), gfx.rgb(180, 186, 196))
    tex(TX.RAMP,     "sprites/tex_k11_ramp.png",     "asphalt", gfx.rgb(60, 66, 76),    gfx.rgb(40, 44, 52))
    tex(TX.TUNNEL,   "sprites/tex_k11_tunnel.png",   "asphalt", gfx.rgb(40, 60, 64),    gfx.rgb(90, 200, 170))
    tex(TX.MAT,      "sprites/tex_k11_mat.png",      "rug",     gfx.rgb(110, 84, 60),   gfx.rgb(96, 72, 50))
    tex(TX.PARQUET,  "sprites/tex_k11_parquet.png",  "wood",    gfx.rgb(214, 172, 120), gfx.rgb(190, 148, 98))
    tex(TX.BELT,     BELT_FILES.fast,                "asphalt", gfx.rgb(50, 54, 62),    gfx.rgb(70, 74, 84))
    Z11.beltTex = { [TX.BELT] = BELT_FILES.fast, [TX.BELT_R] = BELT_FILES.slow }   -- was gerade im Slot liegt
    tex(TX.BELT_R,   BELT_FILES.slow,                "asphalt", gfx.rgb(50, 54, 62),    gfx.rgb(70, 74, 84))
    tex(TX.SHELF,    "sprites/tex_k11_shelf.png",    "wood",    gfx.rgb(236, 214, 176), gfx.rgb(214, 190, 150))
    tex(TX.TILEBLUE, "sprites/tex_k11_tileblue.png", "tiles",   gfx.rgb(200, 222, 240), gfx.rgb(176, 200, 224))
    r3d.gen_tex(TX.TURBO, "turbo_chevron", gfx.rgb(70, 196, 170), gfx.rgb(250, 250, 240))
    if r3d.set_tex_scroll then
      r3d.set_tex_scroll(TX.TURBO, 0.0, 2.5)
    end
  end

  ---------------------------------------------------------------------------
  -- 3. Geometrie-Helfer und Segmente
  ---------------------------------------------------------------------------
  local col = {}
  -- Raumfarben { Wand oben, Wand unten (Lambris), Sockel, Boden-Textur, Bodenfarbe }
  local ROOM_STYLE = {}
  local function initColors()
    local rgb = gfx.rgb
    col.ceil    = rgb(248, 250, 250)
    col.light   = rgb(255, 255, 236)
    col.white   = rgb(246, 248, 248)
    col.mint    = rgb(120, 206, 184)
    col.mintDk  = rgb(70, 156, 136)
    col.steel   = rgb(214, 220, 228)
    col.steelSd = rgb(160, 168, 180)
    col.steelDk = rgb(110, 118, 130)
    col.wood    = rgb(236, 226, 214)
    col.woodSd  = rgb(170, 124, 78)
    col.woodDk  = rgb(120, 84, 50)
    col.frame   = rgb(150, 108, 66)
    col.rubber  = rgb(220, 224, 232)
    col.xray    = rgb(70, 80, 88)
    col.xraySd  = rgb(50, 58, 64)
    col.xrayIn  = rgb(200, 230, 220)
    col.tapeA   = rgb(70, 196, 170)
    col.tapeB   = rgb(250, 214, 70)
    col.black   = rgb(34, 36, 42)
    col.seat    = rgb(236, 120, 96)
    col.seatSd  = rgb(186, 84, 66)
    col.chrome  = rgb(180, 188, 196)
    col.bed     = rgb(200, 80, 70)
    col.bedSd   = rgb(150, 56, 50)
    col.kennel  = rgb(236, 236, 240)
    col.kennelSd = rgb(196, 198, 206)
    col.bars    = rgb(60, 64, 74)
    col.fur     = rgb(214, 196, 168)
    col.furSd   = rgb(176, 156, 126)
    col.sisal   = rgb(200, 170, 110)
    col.belt    = rgb(50, 54, 62)
    col.machine = rgb(90, 150, 210)
    col.machineSd = rgb(60, 110, 170)
    col.bottleA = rgb(230, 90, 80)
    col.bottleB = rgb(90, 150, 230)
    col.bottleC = rgb(250, 210, 80)
    col.bottleD = rgb(120, 200, 120)
    col.barrier = rgb(250, 200, 60)
    ROOM_STYLE = {
      wf = { rgb(242, 234, 216), rgb(196, 160, 112), rgb(120, 84, 50),  TX.FLOOR,    rgb(244, 240, 230) },
      wz = { rgb(214, 236, 228), rgb(120, 206, 184), rgb(70, 156, 136), TX.PARQUET,  rgb(240, 228, 210) },
      em = { rgb(226, 234, 242), rgb(120, 168, 214), rgb(70, 110, 160), TX.FLOOR,    rgb(244, 248, 246) },
      fl = { rgb(240, 244, 244), rgb(150, 214, 196), rgb(70, 156, 136), TX.FLOOR,    rgb(244, 248, 246) },
      op = { rgb(222, 240, 226), rgb(150, 204, 164), rgb(90, 150, 106), TX.FLOOR,    rgb(240, 248, 242) },
      bh = { rgb(222, 240, 226), rgb(150, 204, 164), rgb(90, 150, 106), TX.FLOOR,    rgb(240, 248, 242) },
      ap = { rgb(246, 240, 214), rgb(226, 196, 120), rgb(170, 140, 70), TX.FLOOR,    rgb(248, 246, 236) },
      ph = { rgb(214, 232, 246), rgb(96, 164, 222),  rgb(60, 110, 170), TX.TILEBLUE, rgb(236, 244, 250) },
      rx = { rgb(120, 136, 140), rgb(74, 86, 90),    rgb(40, 48, 52),   TX.TUNNEL,   rgb(150, 170, 170) },
      ks = { rgb(248, 228, 212), rgb(232, 160, 128), rgb(176, 104, 80), TX.FLOOR,    rgb(250, 242, 236) },
    }
  end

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

  -- Belaege mit linearer Hoehe zwischen Kontrollpunkten (Rampe, Keil) bzw. konstanter Hoehe
  local LINEAR = { ramp = true, kick = true, shelfUp = true, shelfDn = true }
  local LEVEL = { table = true, shelf = true }
  local FLAT = { floor = true, mat = true, tunnel = true, belt = true }
  local SLOPED = { ramp = true, shelfUp = true, shelfDn = true }

  --- Lage der Strecke am Kontrollpunkt-Parameter f (0-basiert): Position, Hoehe, Breite, Belag, Zone.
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
      wy = p1[2]
    elseif FLAT[s1] and FLAT[s2] then
      wy = 0.0
    elseif LINEAR[s1] or LINEAR[s2] then
      wy = p1[2] + (p2[2] - p1[2]) * t
    else
      wy = catmull(p0, p1, p2, p3, t, 2)
    end
    local surf = (t < 0.5) and s1 or s2
    -- Eine geneigte Spanne gehoert ganz zur Rampe (sonst Loch in der Auffahrt)
    if abs(p2[2] - p1[2]) > 1.0 then
      if SLOPED[s2] then surf = s2 elseif SLOPED[s1] then surf = s1 end
    end
    if s1 == "kick" or s2 == "kick" then surf = (s1 == "air" or s2 == "air") and "air" or "kick" end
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
      if cp[7] then
        local best, bestD = 1, math.huge
        for i = 1, NUM_SEGS do
          local d = abs(segF[i] - (ci - 1))
          d = min(d, NCP - d)
          if d < bestD then best, bestD = i, d end
        end
        segF[best] = ci - 1
      end
    end
    Z11.lapLength = total
  end

  --- Flugbahn zwischen Absprung- und Landesegment (Wurfparabel, danach flachere Gleitphase);
  --- gleiche Rechnung wie Strecke 5 (siehe dort fuer die Herleitung).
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

  local function buildSegments()
    computeSegParams()
    local segs = {}
    for i = 1, NUM_SEGS do
      local wx, wy, wz, hw, surf, zone = evalTrack(segF[i])
      segs[i] = {
        wx = wx, wy = wy, wz = wz, hw = hw,
        tx = 0, ty = 0, tz = 1, rx = 1, rz = 0, yaw = 0, ds = 3.0, dYaw = 0,
        curve = 0, y = wy * 25.0, propL = 0, propR = 0,
        boost = false, boostLane = 0, puddle = false, puddleLane = 0,
        jumpRamp = false, rampLane = 0, glide = false, gap = false, jumpId = nil, launchBoost = false,
        hasBoxes = false, zone = zone, tunnel = 0, surf = surf, cpf = segF[i] + 1,
      }
    end
    -- Rampensprung vom Tisch: Flugbahn als Wurfparabel ab der Absprungkante
    do
      local iA, iB = segAtTag(JUMP.lip), segAtTag(JUMP.land)
      local iPre = ((iA - 3) % NUM_SEGS) + 1
      local dx, dz = segs[iA].wx - segs[iPre].wx, segs[iA].wz - segs[iPre].wz
      local slope = (segs[iA].wy - segs[iPre].wy) / max(0.001, sqrt(dx * dx + dz * dz)) + JUMP.extraSlope
      ballisticArc(segs, iA, iB, slope, JUMP.deploy, JUMP.glide)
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
      cur.y = cur.wy * 25.0
    end
    for i = 1, NUM_SEGS do
      local dYaw = wrapAngle(segs[(i % NUM_SEGS) + 1].yaw - segs[i].yaw)
      segs[i].dYaw = dYaw
      segs[i].curve = clamp(dYaw * 24.0, -4.4, 4.4)
    end
    return segs
  end

  --- Ruft fn(seg, i) fuer alle Segmente zwischen zwei Kontrollpunkt-Positionen auf (inklusive).
  local function rangeSegs(segs, cpA, cpB, fn)
    local i, b = segAt(cpA), segAt(cpB)
    while true do
      fn(segs[i], i)
      if i == b then break end
      i = (i % NUM_SEGS) + 1
    end
  end

  --- Weltposition am Segment s mit Querlage `lane` (-1 = links, 1 = rechts) plus `extra` Einheiten
  --- nach aussen (in Richtung des Vorzeichens von lane).
  local function sidePos(s, lane, extra)
    local off = s.hw * lane + (extra or 0) * ((lane < 0) and -1 or 1)
    return s.wx + s.rx * off, s.wz + s.rz * off
  end

  --- Seite (-1 links, 1 rechts) eines Weltpunkts relativ zum Segment s.
  local function sideOf(s, x, z)
    return ((x - s.wx) * s.rx + (z - s.wz) * s.rz) >= 0 and 1 or -1
  end

  -- Banden (Querlage in Fahrbahnbreiten) je Belag; nil = keine Bande (Absturz moeglich, wo hoch)
  local WALL_OF = { floor = 1.22, mat = 1.22, belt = 1.22, ramp = 1.02, shelfUp = 1.04, shelfDn = 1.04,
                    tunnel = 1.04 }

  local function setupFeatures(segs)
    for _, s in ipairs(segs) do
      local w = WALL_OF[s.surf]
      if w then s.wallL, s.wallR = w, w end
      if s.surf == "table" or s.surf == "kick" then
        s.solidGround = true                    -- Tischplatte: kein Absturz
      elseif s.surf == "tunnel" then
        s.tunnel = 1; s.camMaxY = 9.6
      end
      s.camMaxY = s.camMaxY or (CEIL - 8.0)   -- Kamera bleibt unter der Decke
    end

    -- Rampensprung vom Tisch: Kante gibt Schwung, danach Flugphase
    R3H.jumps = {}
    rangeSegs(segs, cpIdx(JUMP.lip) - 0.2, cpIdx(JUMP.lip), function(s)
      s.launchBoost = true; s.ballistic = true; s.launchTxt = JUMP.launchTxt; s.jumpId = 1
    end)
    do
      local iA, iB = segAtTag(JUMP.lip), segAtTag(JUMP.land)
      local i = (iA % NUM_SEGS) + 1
      local n = (iB - iA) % NUM_SEGS
      local k = 0
      while i ~= iB do
        local s = segs[i]
        s.gap = true; s.ballistic = true; s.jumpId = 1; s.shadowY = 0.3
        s.launchBoost = false; s.solidGround = nil; s.wallL, s.wallR = nil, nil
        k = k + 1
        if k == floor(n * JUMP.ringAt + 0.5) then
          s.airRing = { kind = "turbo", lane = 0.0, half = 0.45, txt = "OP-LAMPEN-TURBO!" }
          Z11.ringSeg = i
        end
        i = (i % NUM_SEGS) + 1
      end
      R3H.jumps[1] = { respawnSeg = segAtTag(JUMP.respawn), minSpd = JUMP.minSpd,
                       landHalfX = JUMP.landHalfX, missTxt = JUMP.missTxt }
    end

    -- Item-Boxen, Turbos, Pfuetzen (umgekippter Wassernapf)
    G.boxSegs = {}
    for _, b in ipairs({ { "start", 1.2 }, { "wait", 0.5 }, { "desk", 0.4 }, { "hall", 0.6 }, { "table", 0.3 },
                         { "op", 0.4 }, { "hall2", 1.4 }, { "xrayIn", 0.2 }, { "cats", 2.2 }, { "final", 0.3 } }) do
      local si = segAtTag(b[1], b[2])
      G.boxSegs[#G.boxSegs + 1] = si
      segs[si].hasBoxes = true
    end
    for _, b in ipairs({ { "wait", 1.4, -0.3 }, { "wait", 0.9, -0.78 }, { "dog", 0.4, -0.78 },
                         { "jar", 1.3, 0.0 }, { "ramp", 0.6, 0.0 }, { "turn", 1.0, 0.0 },
                         { "shelfA", 1.0, 0.62 }, { "shelfA", 1.8, 0.62 },
                         { "xray", 1.2, 0.0 }, { "tree", 0.7, -0.68 }, { "tree", 1.2, -0.68 },
                         { "final", 1.2, 0.0 } }) do
      local s = segs[segAtTag(b[1], b[2])]
      s.boost = true; s.boostLane = b[3]
    end
    -- Alternative Express-Routen (breiter + Risiko-/Belohnungs-Spuren):
    Z11.expressWait, Z11.expressShelf, Z11.expressTree = {}, {}, {}
    rangeSegs(segs, cpIdx("wait"), cpIdx("dog"), function(s, i)
      s.hw = max(s.hw, 8.2)
      s.expressLane = -0.78
      s.conveyorLane = -0.78; s.conveyorSpd = 210
      Z11.expressWait[#Z11.expressWait + 1] = i
    end)
    rangeSegs(segs, cpIdx("shelfA"), cpIdx("shelfB"), function(s, i)
      s.expressLane = 0.62
      s.conveyorLane = 0.62; s.conveyorSpd = 240
      Z11.expressShelf[#Z11.expressShelf + 1] = i
    end)
    rangeSegs(segs, cpIdx("tree") - 0.5, cpIdx("tree") + 0.8, function(s, i)
      s.hw = max(s.hw, 8.0)
      s.expressLane = -0.68
      s.conveyorLane = -0.68; s.conveyorSpd = 230
      Z11.expressTree[#Z11.expressTree + 1] = i
    end)
    -- Umgekippte Wassernaepfe: Hindernis ueber G.dynObs (loest je Durchfahrt hoechstens einmal aus;
    -- eine Segment-Pfuetze wuerde auf den ~5 Einheiten langen Segmenten mehrfach schleudern lassen)
    Z11.bowlSegs = {}
    for _, b in ipairs({ { "dog", 1.3, 0.35 }, { "cats", 3.3, -0.35 } }) do
      local si = segAtTag(b[1], b[2])
      segs[si].waterLane = b[3]
      Z11.bowlSegs[#Z11.bowlSegs + 1] = { seg = si, lane = b[3] }
    end

    -- Bereiche fuer die Laufzeit merken
    Z11.hallSegs, Z11.dogSegs, Z11.tableSegs, Z11.beltA, Z11.beltB = {}, {}, {}, {}, {}
    rangeSegs(segs, cpIdx("hall") - 0.4, cpIdx("hall") + 2.6, function(_, i) Z11.hallSegs[#Z11.hallSegs + 1] = i end)
    rangeSegs(segs, cpIdx("dog") - 1.3, cpIdx("dog") + 1.3, function(s, i)
      Z11.dogSegs[#Z11.dogSegs + 1] = i; s.dogZone = true
    end)
    rangeSegs(segs, cpIdx("table") - 0.9, cpIdx("lip") - 0.15, function(s, i)
      Z11.tableSegs[#Z11.tableSegs + 1] = i; s.onTable = true
    end)
    -- Doppel-Laufbaender im Hundephysio: links (-0.52) & rechts (+0.52) parallel!
    -- Eine Spur ist schnell (+310), die andere rueckwaerts (-180) — wechselt in Runde 2!
    Z11.beltSegs = {}
    rangeSegs(segs, cpIdx("belt") + 0.1, cpIdx("beltEnd") - 0.1, function(s, i)
      s.hw = max(s.hw, 8.2)
      s.dualBelt = true
      Z11.beltSegs[#Z11.beltSegs + 1] = i
    end)
    local bMid = (cpIdx("belt") + cpIdx("beltEnd")) * 0.5
    rangeSegs(segs, cpIdx("belt") + 0.15, bMid - 0.1, function(_, i)
      Z11.beltA[#Z11.beltA + 1] = i
    end)
    rangeSegs(segs, bMid + 0.1, cpIdx("beltEnd") - 0.15, function(_, i)
      Z11.beltB[#Z11.beltB + 1] = i
    end)
    Z11.jarSeg = segAtTag("jar")
    Z11.scaleSeg = segAtTag("table", -0.75)
  end

  ---------------------------------------------------------------------------
  -- 4. Streckenbau
  ---------------------------------------------------------------------------
  --- Quader (Kurzform): Deckel, Seiten (X), Seiten (Z), Boden; mask wie r3d.add_box (61 = ohne Boden).
  local function box(x0, y0, z0, x1, y1, z1, cT, cX, cZ, cB, maxD, mask)
    r3d.add_box(x0, y0, z0, x1, y1, z1, cT, cX, cZ, cB or col.black, maxD or 0, mask or 61, 0)
  end

  --- Senkrechte Flaeche, sichtbar von der Seite `face` ("w"/"e"/"n"/"s" = Richtung der Normalen).
  --- a0..a1 laeuft entlang der Wand, d ist die Lage. Mit tex wird sie gekachelt.
  --- decal = true: liegt knapp vor einer anderen Flaeche und darf in der Ferne nicht mit ihr flimmern.
  local DECAL = 8
  local function panel(face, a0, a1, y0, y1, d, c, tex, uS, vS, maxD, decal)
    local fl = decal and DECAL or 0
    local function q(x1, y1_, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4)
      if tex then
        R3H.addQuadTex(x1, y1_, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4, c, maxD or 0, fl, tex, uS or 1, vS or 1)
      else
        r3d.add_quad(x1, y1_, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4, c, maxD or 0, fl)
      end
    end
    if face == "w" then q(d, y1, a1, d, y1, a0, d, y0, a0, d, y0, a1)
    elseif face == "e" then q(d, y1, a0, d, y1, a1, d, y0, a1, d, y0, a0)
    elseif face == "s" then q(a0, y1, d, a1, y1, d, a1, y0, d, a0, y0, d)
    else q(a1, y1, d, a0, y1, d, a0, y0, d, a1, y0, d) end
  end

  --- Flaches Wandbild (deckendes Bild-Viereck) an einer Wand; Rueckfall: farbige Flaeche.
  --- maxD begrenzt die Sichtweite (0 = immer). Den Tiefenversatz gegen Flimmern macht der Renderer selbst.
  local function wallPic(key, face, a0, a1, y0, y1, d, fallbackCol, maxD)
    local img = R3H.spr[key]
    local md = maxD or 260
    local function q(x1, y1_, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4)
      if img and r3d.add_quad_sprite then
        r3d.add_quad_sprite(img, x1, y1_, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4, md, 0)
      else
        r3d.add_quad(x1, y1_, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4, fallbackCol or col.white, md, 0)
      end
    end
    -- Bild-Koordinaten: Ecke 1 = oben links (aus Blickrichtung des Betrachters)
    if face == "w" then q(d, y1, a1, d, y1, a0, d, y0, a0, d, y0, a1)
    elseif face == "e" then q(d, y1, a0, d, y1, a1, d, y0, a1, d, y0, a0)
    elseif face == "s" then q(a0, y1, d, a1, y1, d, a1, y0, d, a0, y0, d)
    else q(a1, y1, d, a0, y1, d, a0, y0, d, a1, y0, d) end
  end

  --- Wandstueck mit Raumfarben: Lambris unten, heller Anstrich oben, Sockelleiste.
  local function wallPiece(face, a0, a1, d, st, yTop)
    yTop = yTop or CEIL
    local na = max(1, math.ceil((a1 - a0) / 112))
    for ia = 0, na - 1 do
      local b0, b1 = a0 + (a1 - a0) * ia / na, a0 + (a1 - a0) * (ia + 1) / na
      panel(face, b0, b1, 16, yTop, d, st[1])
      panel(face, b0, b1, 2, 16, d, st[2])
      panel(face, b0, b1, 0, 2, d, st[3])
    end
  end

  --- Normalen-Seite einer Wand: Achse "x" -> "w" (kleinere Seite) / "e"; Achse "z" -> "s" / "n".
  local function faceFor(axis, sideSign)
    if axis == "x" then return (sideSign < 0) and "w" or "e" end
    return (sideSign < 0) and "s" or "n"
  end

  --- Alle Waende mit Durchgaengen: Wandstuecke je Raum und Seite, Stuerze ueber den Durchgaengen,
  --- Tuerzargen. Aussenseiten der Aussenwaende entfallen.
  local function buildWalls()
    for _, w in ipairs(WALLS) do
      local axis, pos, a0, a1, opens = w[1], w[2], w[3], w[4], w[5]
      -- Bruchstellen: Durchgaenge und Raumgrenzen entlang der Wand
      local cuts = { a0, a1 }
      for _, o in ipairs(opens) do cuts[#cuts + 1] = o[1]; cuts[#cuts + 1] = o[2] end
      for _, r in ipairs(ROOMS) do
        local c0, c1 = (axis == "x") and r[3] or r[2], (axis == "x") and r[5] or r[4]
        if c0 > a0 and c0 < a1 then cuts[#cuts + 1] = c0 end
        if c1 > a0 and c1 < a1 then cuts[#cuts + 1] = c1 end
      end
      table.sort(cuts)
      for k = 1, #cuts - 1 do
        local b0, b1 = cuts[k], cuts[k + 1]
        if b1 - b0 > 0.5 then
          local mid = (b0 + b1) * 0.5
          local isOpen = false
          for _, o in ipairs(opens) do if mid > o[1] and mid < o[2] then isOpen = true end end
          for _, sgn in ipairs({ -1, 1 }) do
            local px, pz
            if axis == "x" then px, pz = pos + sgn * 3, mid else px, pz = mid, pos + sgn * 3 end
            local rk = roomAt(px, pz)
            local st = rk and ROOM_STYLE[rk]
            if st then
              local face = faceFor(axis, sgn)
              local d = pos + sgn * WALL_T
              if isOpen then
                panel(face, b0, b1, DOOR_H, CEIL, d, st[1])          -- Sturz ueber dem Durchgang
              else
                wallPiece(face, b0, b1, d, st)
              end
            end
          end
          if isOpen then
            -- Tuerzarge (Holz); Sturz-Unterseite wird bereits vom Quader (mask=62) gezeichnet (kein Z-Fighting!)
            if axis == "x" then
              box(pos - WALL_T - 0.6, 0, b0, pos + WALL_T + 0.6, DOOR_H, b0 + 2.4, col.frame, col.frame, col.woodSd, nil, 0, 61)
              box(pos - WALL_T - 0.6, 0, b1 - 2.4, pos + WALL_T + 0.6, DOOR_H, b1, col.frame, col.frame, col.woodSd, nil, 0, 61)
              box(pos - WALL_T - 0.6, DOOR_H - 2.4, b0, pos + WALL_T + 0.6, DOOR_H, b1, col.frame, col.frame, col.frame, col.woodSd, 0, 62)
            else
              box(b0, 0, pos - WALL_T - 0.6, b0 + 2.4, DOOR_H, pos + WALL_T + 0.6, col.frame, col.woodSd, col.frame, nil, 0, 61)
              box(b1 - 2.4, 0, pos - WALL_T - 0.6, b1, DOOR_H, pos + WALL_T + 0.6, col.frame, col.woodSd, col.frame, nil, 0, 61)
              box(b0, DOOR_H - 2.4, pos - WALL_T - 0.6, b1, DOOR_H, pos + WALL_T + 0.6, col.frame, col.frame, col.frame, col.woodSd, 0, 62)
            end
          end
        end
      end
    end
  end

  --- Boeden (je Raum eigene Textur), Decke mit Leuchtstoffroehren.
  local function buildFloorsAndCeiling()
    local CELL = 48
    for _, r in ipairs(ROOMS) do
      local st = ROOM_STYLE[r[1]]
      for x = r[2], r[4] - 0.01, CELL do
        for z = r[3], r[5] - 0.01, CELL do
          local x1, z1 = min(x + CELL, r[4]), min(z + CELL, r[5])
          R3H.addQuadTex(x, 0, z1, x1, 0, z1, x1, 0, z, x, 0, z, st[5], 0, 0, st[4], (x1 - x) / 16, (z1 - z) / 16)
        end
      end
      -- Decke (eine Flaeche je Raumkachel, nach unten sichtbar) und Lampen
      for x = r[2], r[4] - 0.01, 124 do
        for z = r[3], r[5] - 0.01, 124 do
          local x1, z1 = min(x + 124, r[4]), min(z + 124, r[5])
          r3d.add_quad(x, CEIL, z, x1, CEIL, z, x1, CEIL, z1, x, CEIL, z1, col.ceil, 0, 0)
          local cx, cz = (x + x1) * 0.5, (z + z1) * 0.5
          if (x1 - x) > 40 and (z1 - z) > 40 then
            box(cx - 5, CEIL - 1.6, cz - 22, cx + 5, CEIL, cz + 22, col.white, col.white, col.white, col.light, 0, 2 + 4 + 8 + 16 + 32)
          end
        end
      end
    end
  end

  -- Hindernis-Kaesten fuer die Abstandspruefung { x0, z0, x1, z1, yTop, Name } (Abschnitt 7)
  local SOLIDS = {}
  --- Moebel-Quader, der auch in der Abstandspruefung zaehlt.
  local function solid(name, x0, y0, z0, x1, y1, z1, cT, cX, cZ, mask)
    box(x0, y0, z0, x1, y1, z1, cT, cX, cZ, nil, 0, mask)
    SOLIDS[#SOLIDS + 1] = { x0, z0, x1, z1, y1, name, y0 }
  end

  --- Weisser Praxisschrank mit Glastueren; `face` ist die Seite zur Fahrbahn (Flaschen sichtbar).
  local function cabinet(name, x0, z0, x1, z1, h, face)
    solid(name, x0, 0, z0, x1, h, z1, col.white, col.steelSd, col.steelSd)
    local bottles = { col.bottleA, col.bottleB, col.bottleC, col.bottleD }
    local alongX = (face == "n" or face == "s")
    local a0, a1 = alongX and x0 or z0, alongX and x1 or z1
    local d = ((face == "n") and z1 + 0.75) or ((face == "s") and z0 - 0.75) or ((face == "e") and x1 + 0.75) or (x0 - 0.75)
    local mid = (a0 + a1) * 0.5
    for _, door in ipairs({ { a0 + 1.5, mid - 0.6 }, { mid + 0.6, a1 - 1.5 } }) do
      panel(face, door[1], door[2], 4, h - 3, d, gfx.rgb(200, 226, 236), nil, nil, nil, nil, true)
      for k, y in ipairs({ 10, 18, 26 }) do
        if y < h - 6 then
          local w = (door[2] - door[1]) / 4
          for j = 0, 3 do
            local c = bottles[((j + k) % 4) + 1]
            panel(face, door[1] + j * w + 0.6, door[1] + (j + 1) * w - 0.6, y - 5, y, d + ((face == "n" or face == "e") and 0.65 or -0.65), c, nil, nil, nil, 160)
          end
        end
      end
    end
  end

  --- Stuhlreihe (Rueckenlehne an Rueckenlehne): Sitze mit Lehne, Chrom-Beine.
  local function chairRow(x0, z0, x1, z1)
    local alongX = (x1 - x0) > (z1 - z0)
    local n = floor(((alongX and (x1 - x0)) or (z1 - z0)) / 12)
    for k = 0, n - 1 do
      for _, half in ipairs({ 0, 1 }) do
        local a0 = (alongX and x0 or z0) + k * 12 + 0.6
        local a1 = a0 + 10.8
        local mid = alongX and (z0 + z1) * 0.5 or (x0 + x1) * 0.5
        local b0 = half == 0 and ((alongX and z0) or x0) or mid
        local b1 = half == 0 and mid or ((alongX and z1) or x1)
        local seatB0 = half == 0 and b0 or b0 + 2.4
        local seatB1 = half == 0 and b1 - 2.4 or b1
        local backB0 = half == 0 and b1 - 2.4 or b0
        local backB1 = half == 0 and b1 or b0 + 2.4
        if alongX then
          box(a0, 6, seatB0, a1, 8.5, seatB1, col.seat, col.seatSd, col.seatSd, nil, 0, 61)
          box(a0, 6, backB0, a1, 20, backB1, col.seat, col.seatSd, col.seatSd, nil, 0, 61)
        else
          box(seatB0, 6, a0, seatB1, 8.5, a1, col.seat, col.seatSd, col.seatSd, nil, 0, 61)
          box(backB0, 6, a0, backB1, 20, a1, col.seat, col.seatSd, col.seatSd, nil, 0, 61)
        end
      end
    end
    -- Chrom-Traverse unter den Sitzen (traegt alles, zaehlt als Hindernis)
    solid("stuehle", x0, 0, z0, x1, 6, z1, col.chrome, col.chrome, col.chrome)
  end

  --- Katzen-Transportbox aus Quadern: helle Haube auf farbiger Wanne, Gittertuer zur Seite `face`, Tragegriff.
  --- (x, z) ist die Mitte der Tuerseite am Boden, `y` die Standflaeche. Liefert die Hoehe der Oberseite.
  local CARRIER_W, CARRIER_H, CARRIER_D = 12.0, 9.0, 13.0
  local function carrier(x, y, z, face, c, front, handle)
    local hw, h, t = CARRIER_W * 0.5, CARRIER_H, CARRIER_D
    local x0, x1, z0, z1
    if face == "s" then x0, x1, z0, z1 = x - hw, x + hw, z, z + t
    elseif face == "n" then x0, x1, z0, z1 = x - hw, x + hw, z - t, z
    elseif face == "e" then x0, x1, z0, z1 = x - t, x, z - hw, z + hw
    else x0, x1, z0, z1 = x, x + t, z - hw, z + hw end
    local dk = c[2]
    box(x0, y, z0, x1, y + h * 0.5, z1, c[1], dk, dk, nil, 0, 60)
    box(x0 - 0.4, y + h * 0.46, z0 - 0.4, x1 + 0.4, y + h * 0.54, z1 + 0.4, col.black, col.black, col.black, col.black, 0, 63)
    box(x0, y + h * 0.5, z0, x1, y + h, z1, c[3], c[1], c[1], nil, 0, 61)
    local mid, alongX = (face == "s" or face == "n") and x or z, (face == "s" or face == "n")
    local d = (face == "s") and z0 - 0.9 or (face == "n") and z1 + 0.9 or (face == "e") and x1 + 0.9 or x0 - 0.9
    wallPic(front, face, mid - 4.1, mid + 4.1, y + 0.5, y + h - 0.3, d, col.bars, 0)
    if handle then
      local mx, mz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
      local ex, ez = alongX and 0.6 or 2.6, alongX and 2.6 or 0.6
      box(mx - ex, y + h + 1.2, mz - ez, mx + ex, y + h + 2.0, mz + ez, dk, dk, dk, dk, 0, 63)
      for _, s in ipairs({ -1, 1 }) do
        local px, pz = alongX and mx or mx + s * 2.3, alongX and mz + s * 2.3 or mz
        box(px - 0.5, y + h, pz - 0.5, px + 0.5, y + h + 1.3, pz + 0.5, dk, dk, dk, nil, 0, 60)
      end
    end
    if y == 0 then SOLIDS[#SOLIDS + 1] = { x0, z0, x1, z1, h, "transportbox", 0 } end
    return y + h
  end

  --- Transportboxen im Windfang (eine davon gestapelt) und die zwei, aus denen Pfoten nach Karts angeln.
  local function buildCarriers(segs)
    local rgb = gfx.rgb
    local blue = { rgb(96, 142, 214), rgb(62, 98, 164), rgb(120, 164, 230) }
    local rose = { rgb(240, 132, 150), rgb(196, 88, 110), rgb(250, 160, 174) }
    local mint = { rgb(120, 206, 184), rgb(70, 156, 136), rgb(150, 224, 204) }
    carrier(38, 0, 470, "s", blue, "z11CageEyes", true)
    local top = carrier(110, 0, 454, "s", rose, "z11CageC", false)
    carrier(111, top, 454.6, "s", blue, "z11CageEmpty", true)
    carrier(36, 0, 352, "s", mint, "z11CageA", true)
    -- Schnapper (Z11.snappers): die Tuer steht direkt am Fahrbahnrand
    for tag, e in pairs({ cats = { 1.8, -1, blue, "z11CageA" }, tree = { 0.8, 1, rose, "z11CageB" } }) do
      local s = segs[segAtTag(tag, e[1])]
      local x, z = sidePos(s, e[2], s.hw * 0.22 + 1.6)
      carrier(x, 0, z, (x < s.wx) and "e" or "w", e[3], e[4], true)
    end
  end

  --- Raumschilder flach auf den Waenden ueber den Durchgaengen, lesbar fuer Entgegenkommende.
  local function buildSigns()
    local H, W = 9.0, 32.0
    local OUT = WALL_T + 1.3                    -- vor der Wand und vor der Zarge
    local y = DOOR_H + 2.0
    local function sign(key, face, a, d, y0, w, h)
      wallPic(key, face, a - (w or W) * 0.5, a + (w or W) * 0.5, y0 or y, (y0 or y) + (h or H), d, col.mint, 0)
    end
    sign("z11SignWait",   "w", 498, 140 - OUT)
    sign("z11SignDesk",   "s", 500, BZ1 - OUT, 40)
    sign("z11SignRoom",   "e", 326, 540 + OUT)
    sign("z11SignPharm",  "e", 215, 540 + OUT)
    sign("z11SignPhysio", "e", 80,  540 + OUT)
    sign("z11SignXray",   "e", 80,  340 + OUT)
    sign("z11SignCats",   "e", 80,  140 + OUT)
    -- Aufsteller auf der Absperrung im Flur, von beiden Seiten zu lesen
    box(567, 10, 266.4, 589, 18, 267.6, col.white, col.white, col.white, nil, 0, 61)
    sign("z11SignClosed", "n", 578, 267.6 + 0.4, 10.3, 21, 7.4)
    sign("z11SignClosed", "s", 578, 266.4 - 0.4, 10.3, 21, 7.4)
  end

  -- Waage: Platte am Anfang des Tischs, Anzeige als Tor ein Stueck weiter vorn, damit man sie beim Fahren liest
  local SCALE_GATE_X, SCALE_Y, SCALE_H = 414.0, Y_TABLE + 12.0, 9.0
  local function buildScale(segs)
    local s = segs[Z11.scaleSeg]
    local z, hw = s.wz, 9.6
    box(s.wx - 7, Y_TABLE, z - 6.2, s.wx + 7, Y_TABLE + 0.75, z + 6.2, col.steelDk, col.steelDk, col.steelDk, nil, 0, 61)
    box(s.wx - 5.6, Y_TABLE + 0.75, z - 5.2, s.wx + 5.6, Y_TABLE + 0.95, z + 5.2, col.mint, col.mint, col.mint, nil, 0, 1)
    for _, k in ipairs({ -1, 1 }) do
      box(SCALE_GATE_X - 0.7, Y_TABLE, z + k * hw - 0.7, SCALE_GATE_X + 0.7, SCALE_Y, z + k * hw + 0.7,
          col.steelSd, col.steelSd, col.steelDk, nil, 0, 60)
    end
    box(SCALE_GATE_X - 1.0, SCALE_Y - 1.2, z - hw - 0.7, SCALE_GATE_X + 1.0, SCALE_Y, z + hw + 0.7,
        col.steelSd, col.steelSd, col.steelDk, col.steelDk, 0, 63)
    box(SCALE_GATE_X - 1.0, SCALE_Y, z - 10.8, SCALE_GATE_X + 1.0, SCALE_Y + SCALE_H, z + 10.8,
        col.steel, col.steelSd, col.steelDk, nil, 0, 61)
    wallPic("z11Scale", "e", z - 10.8, z + 10.8, SCALE_Y, SCALE_Y + SCALE_H, SCALE_GATE_X + 1.8, col.black, 0)
    Z11.scaleDisp = { x = SCALE_GATE_X + 2.6, y = SCALE_Y + 2.0, z = z }
  end

  --- Moebel und Einbauten aller Raeume (3D-Quader; nur kleine Dinge als Billboards).
  local function buildFurniture(segs)
    SOLIDS = {}
    local rgb = gfx.rgb
    -- Windfang: Garderobenbank, Schuhmatte, Haustuer als flaches Wandbild
    solid("bank", 4, 0, 400, 22, 9, 460, col.wood, col.woodSd, col.woodSd)
    box(4, 9, 400, 8, 30, 460, col.woodSd, col.woodDk, col.woodDk, nil, 0, 61)
    wallPic("z11PicDoor", "s", 40, 100, 0, 62, BZ1 - 3.2, col.frame, 0)     -- immer sichtbar: dahinter ist die Wand offen

    -- Wartezimmer: zwei Stuhlinseln (Slalom), Aquarium-Schrank, Zeitschriftentisch, Hundebett
    chairRow(196, 380 + WALL_T, 230, 462)
    chairRow(282, 478, 316, 560 - WALL_T)
    solid("aquarium-schrank", 330, 0, 528, 380, 14, 556, col.woodSd, col.woodDk, col.woodSd)
    box(332, 14, 532, 378, 40, 554, rgb(120, 190, 230), rgb(90, 160, 210), rgb(90, 160, 210), nil, 0, 45)
    wallPic("z11PicAquar", "s", 333, 377, 15, 39, 527.6, rgb(120, 190, 230), 220)
    solid("zeitschriften", 236, 0, 536, 262, 7, 556, col.wood, col.woodSd, col.woodSd)
    box(176, 0, 386, 192, 7, 400, col.wood, col.woodSd, col.woodSd, nil, 0, 61)
    -- Bellos Hundebett (Bello selbst ist eine Figur, siehe Laufzeit-Deko)
    do
      local ds = segs[segAtTag("dog")]
      local bx, bz = 262, 530
      solid("hundebett", bx - 16, 0, bz - 10, bx + 16, 3.5, bz + 10, col.bed, col.bedSd, col.bedSd)
      Z11.dogPos = { x = bx, z = bz - 1 }
      Z11.dogPush = -sideOf(ds, bx, bz)     -- WUFF schiebt von Bello weg
    end

    -- Empfang: Tresen etwas nach Sueden gerueckt (z=524..542), damit Dr. Pfote frei dahinter steht!
    R3H.addBoxTex(440, 0, 524, 566, 15, 542, col.wood, col.wood, col.wood, col.woodDk, 0, 61, 0, TX.COUNTER, TX.COUNTER, 0.05)
    box(438, 15, 522, 568, 16.5, 544, col.white, col.white, col.white, col.woodDk, 0, 61)
    SOLIDS[#SOLIDS + 1] = { 438, 522, 568, 544, 16.5, "tresen", 0 }
    box(520, 16.5, 536, 540, 32, 540, col.black, col.black, rgb(70, 130, 200), col.black, 0, 61)
    do
      local js = segs[Z11.jarSeg]
      Z11.jarPos = { x = js.wx, z = 532.0 }
      Z11.jarSide = sideOf(js, js.wx, 532.0)
      Z11.vetDeskPos = { x = 472.0, z = 550.5 }
    end
    solid("empfang-sofa", 404, 0, 386, 470, 10, 404, col.seat, col.seatSd, col.seatSd)

    -- Flur: Absperrung zwischen den beiden Zimmertueren (Wischwagen, Boxen, Band)
    solid("absperrung", 548, 0, 258, 612, 10, 276, col.barrier, col.barrier, col.barrier)
    for _, zf in ipairs({ { 257.2, "s" }, { 276.8, "n" } }) do
      for x = 552, 604, 12 do panel(zf[2], x, x + 6, 1.5, 8.5, zf[1], col.black, nil, nil, nil, nil, true) end
    end
    box(552, 10, 262, 566, 26, 272, rgb(90, 150, 230), rgb(70, 120, 200), rgb(70, 120, 200), nil, 0, 61)
    box(590, 10, 262, 608, 22, 272, col.wood, col.woodSd, col.woodSd, nil, 0, 61)
    solid("flurbank", 610, 0, 300, 618, 9, 360, col.wood, col.woodSd, col.woodSd)
    wallPic("z11PicTeeth", "w", 402, 430, 16, 52, BX1 - 3.6, col.white, 220)
    wallPic("z11PicWash", "w", 121, 149, 16, 52, BX1 - 3.6, col.white, 220)

    -- Behandlung: Edelstahl-Tisch unter der Tisch-Strecke, Schraenke, OP-Lampe am Deckenarm
    do
      local sA, sB = segs[segAtTag("table", -0.95)], segs[segAtTag("lip")]
      local tx0, tx1 = min(sA.wx, sB.wx) - 1.0, max(sA.wx, sB.wx) + 1.0
      local tz0, tz1 = sA.wz - 11.0, sA.wz + 11.0
      R3H.addBoxTex(tx0, 0, tz0, tx1, Y_TABLE, tz1, col.steel, col.steelSd, col.steelSd, col.steelDk, 0, 61, 0,
                    TX.STEEL, TX.STEEL, 0.06)
      Z11.tableX0, Z11.tableX1, Z11.tableZ = tx0, tx1, sA.wz
      local ls = segs[Z11.ringSeg or Z11.scaleSeg]
      Z11.lampPos = { x = ls.wx, z = ls.wz }
      box(ls.wx - 1, 62, ls.wz - 1, ls.wx + 1, CEIL, ls.wz + 1, col.steelDk, col.steelDk, col.steelDk, nil, 0, 60)
      box(ls.wx - 9, 58, ls.wz - 9, ls.wx + 9, 62, ls.wz + 9, col.steel, col.steelSd, col.steelSd, col.light, 0, 63)
      Z11.vetTablePos = { x = 448.0, z = 354.0 }
    end
    cabinet("schrank-bh1", 300, 364, 360, 380 - WALL_T, 40, "s")
    cabinet("schrank-bh2", 256, 272 + WALL_T, 300, 290, 30, "n")
    -- Hundekaefige weiter westlich (endet x=420), damit Dr. Pfote frei daneben steht!
    for k = 0, 2 do
      local x0 = 362 + k * 20
      solid("hundekaefig", x0, 0, 360, x0 + 18, 18, 380 - WALL_T, col.steelSd, col.steelDk, col.steelDk)
      wallPic((k % 2 == 0) and "z11CageEmpty" or "z11CageEyes", "s", x0 + 0.6, x0 + 17.4, 0.6, 17.4, 359.2, col.bars, 0)
    end
    solid("waschbecken", 444, 0, 272 + WALL_T, 476, 20, 286, col.white, col.steelSd, col.steelSd)
    box(448, 20.4, 276, 472, 21.2, 284, col.steel, col.steel, col.steel, nil, 0, 1)
    box(458, 21, 276, 460, 28, 278, col.chrome, col.chrome, col.chrome, nil, 0, 61)
    -- OP-Kehre: OP-Tisch an der Westwand mit Lampe, Infusionsstaender, Monitor-Wagen
    solid("op-tisch", 146, 0, 244, 172, 24, 284, col.steel, col.steelSd, col.steelSd)
    box(152, 24, 250, 166, 27, 278, rgb(110, 190, 200), rgb(80, 150, 160), rgb(80, 150, 160), nil, 0, 61)
    box(158, 60, 262, 162, CEIL, 266, col.steelDk, col.steelDk, col.steelDk, nil, 0, 60)
    box(150, 56, 254, 170, 60, 274, col.steel, col.steelSd, col.steelSd, col.light, 0, 63)
    solid("infusion", 156, 0, 352, 160, 44, 356, col.chrome, col.chrome, col.chrome)
    box(152, 36, 350, 164, 44, 358, rgb(200, 230, 250), rgb(170, 210, 240), rgb(170, 210, 240), nil, 0, 61)
    solid("monitor", 148, 0, 172, 170, 30, 186, col.steelSd, col.steelDk, col.steelDk)
    panel("e", 174, 184, 18, 28, 170.8, col.black, nil, nil, nil, nil, true)
    panel("e", 176, 182, 22, 23, 171.8, col.mint, nil, nil, nil, nil, true)
    -- OP-Kehre: Stapel Hundeboxen an der Wandecke (Innenseite der Kehre)
    solid("boxenstapel", 250, 0, 258, 272, 18, 282, col.kennel, col.kennelSd, col.kennelSd)
    box(252, 18, 260, 270, 30, 280, col.kennel, col.kennelSd, col.kennelSd, nil, 0, 61)

    -- Apotheke: Regalbrett (befahrbar) mit Pfosten, hohes Wandregal mit Flaschen
    do
      local sA, sB = segs[segAtTag("shelfA")], segs[segAtTag("shelfB")]
      local x0, x1 = sA.wx - 0.5, sB.wx + 0.5
      local z0, z1 = sA.wz - 9.0, sA.wz + 9.0
      R3H.addBoxTex(x0, Y_SHELF - 2.0, z0, x1, Y_SHELF, z1, col.wood, col.woodSd, col.woodSd, col.woodDk, 0, 63, 0,
                    TX.SHELF, TX.SHELF, 0.08)
      for x = x0, x1 - 1, 28 do
        box(x, 0, z0, x + 1.6, Y_SHELF - 2, z0 + 1.6, col.woodSd, col.woodDk, col.woodDk, nil, 0, 60)
        box(x, 0, z1 - 1.6, x + 1.6, Y_SHELF - 2, z1, col.woodSd, col.woodDk, col.woodDk, nil, 0, 60)
      end
      box(x1 - 1.6, 0, z0, x1, Y_SHELF - 2, z0 + 1.6, col.woodSd, col.woodDk, col.woodDk, nil, 0, 60)
      box(x1 - 1.6, 0, z1 - 1.6, x1, Y_SHELF - 2, z1, col.woodSd, col.woodDk, col.woodDk, nil, 0, 60)
      Z11.shelfZ0, Z11.shelfZ1 = z0, z1
    end
    do
      -- Wandregal an der Suedwand mit Medizinflaschen (bunte Quader)
      local bottles = { col.bottleA, col.bottleB, col.bottleC, col.bottleD }
      R3H.addBoxTex(270, 0, 162, 520, 4, 176, col.wood, col.woodSd, col.woodSd, col.woodDk, 0, 61, 0, TX.SHELF, TX.SHELF, 0.08)
      SOLIDS[#SOLIDS + 1] = { 270, 162, 520, 176, 60, "wandregal", 0 }
      for k, y in ipairs({ 20, 38, 56 }) do
        box(270, y - 1.6, 162, 520, y, 176, col.wood, col.woodSd, col.woodSd, col.woodDk, 0, 63)
        for j = 0, 15 do
          local bx = 276 + j * 15.4 + ((k % 2) * 4)
          local c = bottles[((j + k) % 4) + 1]
          box(bx, y, 166, bx + 4, y + 8 + ((j * 3 + k) % 4), 172, c, c, c, nil, 180, 1 + 32)
        end
      end
      for x = 270, 520, 50 do box(x - 0.6, 0, 161.4, x + 1.6, 58, 176.6, col.woodSd, col.woodDk, col.woodDk, nil, 0, 60) end
      cabinet("pillenschrank", 498, 250, 538, 268 - WALL_T, 36, "s")
    end

    -- Physio: Laufband-Geraete (Rahmen, Handlauf und Pult aussen an der Bande), Sprossenwand
    do
      for _, part in ipairs({ { Z11.beltA, -0.5 }, { Z11.beltB, 0.5 } }) do
        local list, ln = part[1], part[2]
        local sA, sB = segs[list[1]], segs[list[#list]]
        local xa, xb = min(sA.wx, sB.wx), max(sA.wx, sB.wx)
        -- Geraeterahmen mit Handlauf und Bedienpult aussen neben der Bahn (nie in der Fahrbahn)
        local sgn = (ln < 0) and -1 or 1
        local zr = sA.wz + sA.rz * (sA.hw * 1.22 + 2.6) * sgn
        local zo = zr + sgn * 3.0
        box(xa, 0, min(zr, zo), xb, 3.0, max(zr, zo), col.machine, col.machineSd, col.machineSd, nil, 0, 61)
        box(xa, 0, zr - 0.3, xa + 0.6, 9.0, zr + 0.3, col.chrome, col.chrome, col.chrome, nil, 0, 60)
        box(xb - 0.6, 0, zr - 0.3, xb, 9.0, zr + 0.3, col.chrome, col.chrome, col.chrome, nil, 0, 60)
        box(xa, 8.4, zr - 0.3, xb, 9.0, zr + 0.3, col.chrome, col.chrome, col.chrome, nil, 0, 61)
        box(xa - 1, 9.0, min(zr, zo) - 1, xa + 5, 13.0, max(zr, zo) + 1, col.machineSd, col.machine, col.machine, nil, 0, 61)
        SOLIDS[#SOLIDS + 1] = { xa, min(zr, zo), xb, max(zr, zo), 9.0, "laufband-rahmen", 0 }
      end
      for x = 380, 520, 9 do box(x, 0, 2 + WALL_T, x + 1.2, 52, 4 + WALL_T, col.wood, col.woodSd, col.woodSd, nil, 200, 1 + 32) end
      for y = 6, 50, 7 do box(380, y, 2.6 + WALL_T, 521, y + 1.0, 3.4 + WALL_T, col.wood, col.woodSd, col.woodSd, nil, 200, 1 + 32) end
      SOLIDS[#SOLIDS + 1] = { 380, 0, 521, 6, 52, "sprossenwand", 0 }
      wallPic("z11PicFit", "s", 420, 470, 18, 50, 160 - WALL_T - 1.6, col.white, 220)
    end

    -- Roentgen: Geraet mit Tunnel (Innenwaende, Decke, Aussenhuelle), Bilder an den Innenwaenden
    do
      local tA, tB = segs[segAtTag("xray", -0.15)], segs[segAtTag("xrayOut", -0.2)]
      local x0, x1 = tB.wx, tA.wx
      local zi0, zi1 = 68.0, 92.0
      local H = 12.0
      solid("roentgen-sued", x0, 0, zi0 - 6, x1, H, zi0, col.xray, col.xraySd, col.xray)
      solid("roentgen-nord", x0, 0, zi1, x1, H, zi1 + 6, col.xray, col.xraySd, col.xray)
      box(x0, H, zi0 - 6, x1, H + 6, zi1 + 6, col.xray, col.xraySd, col.xraySd, col.xrayIn, 0, 63)
      panel("n", x0, x1, 0, H, zi0 + 0.45, col.xrayIn, TX.TUNNEL, (x1 - x0) / 24, 1)
      panel("s", x0, x1, 0, H, zi1 - 0.45, col.xrayIn, TX.TUNNEL, (x1 - x0) / 24, 1)
      -- Leuchtkaesten 24 x 10 (Bildformat 2,4 : 1), abwechselnd links und rechts
      local w = (x1 - x0) / 3
      local function lightbox(key, face, k, z)
        local mid = x1 - w * (k - 0.5)
        wallPic(key, face, mid - 12, mid + 12, 1.0, 11.0, z, col.xrayIn)
      end
      lightbox("z11PicXrayCat", "n", 1, zi0 + 1.05)
      lightbox("z11PicXrayDob", "s", 2, zi1 - 1.05)
      lightbox("z11PicXrayDog", "n", 3, zi0 + 1.05)
      Z11.xrayX0, Z11.xrayX1 = x0, x1
    end

    -- Katzenstation: Boxenreihen an beiden Laengswaenden (zwei Etagen), Kratzbaum in der Schikane
    do
      -- Belegung der Boxen: Katzen, leuchtende Augen und leere Boxen im Wechsel
      local FRONTS = { "z11CageA", "z11CageEmpty", "z11CageC", "z11CageEyes", "z11CageB", "z11CageEmpty", "z11CageEyes" }
      local n = 0
      for _, side in ipairs({ { 2.0, 24.0, "e" }, { 116.0, 138.0, "w" } }) do
        local xa, xb = side[1], side[2]
        SOLIDS[#SOLIDS + 1] = { xa, 150, xb, 370, 44, "katzenboxen", 0 }
        panel("s", xa, xb, 0, 43, 150, col.kennelSd)
        for z = 150, 350, 22 do
          for lvl = 0, 1 do
            local y0 = lvl * 22
            box(xa, y0, z, xb, y0 + 21, z + 21, col.kennel, col.kennelSd, col.kennelSd, nil, 0,
                1 + ((side[3] == "e") and 8 or 4))
            local fx = (side[3] == "e") and xb + 0.85 or xa - 0.85
            n = n + 1
            wallPic(FRONTS[(n * 3) % #FRONTS + 1], side[3], z + 0.4, z + 20.6, y0 + 0.4, y0 + 20.6, fx, col.bars, 0)
          end
        end
      end
      -- Kratzbaum (Sisal-Pfosten, Plattformen mit Fell)
      local ts = segs[segAtTag("tree")]
      local cx, cz = ts.wx + 40, ts.wz
      solid("kratzbaum", cx - 3, 0, cz - 3, cx + 3, 56, cz + 3, col.sisal, col.sisal, col.sisal)
      box(cx - 14, 0, cz - 12, cx + 14, 3, cz + 12, col.fur, col.furSd, col.furSd, nil, 0, 61)
      box(cx - 11, 22, cz - 10, cx + 11, 25, cz + 10, col.fur, col.furSd, col.furSd, col.furSd, 0, 63)
      box(cx - 9, 42, cz - 8, cx + 9, 45, cz + 8, col.fur, col.furSd, col.furSd, col.furSd, 0, 63)
      box(cx - 7, 56, cz - 7, cx + 7, 62, cz + 7, col.fur, col.furSd, col.furSd, col.furSd, 0, 63)
      SOLIDS[#SOLIDS + 1] = { cx - 14, cz - 12, cx + 14, cz + 12, 3, "kratzbaum-fuss", 0 }
      Z11.treePos = { x = cx, z = cz }
    end
  end

  local TAPED = { floor = true, mat = true, tunnel = true, table = true, belt = true }

  --- Fahrbahn: auf dem Praxisboden nur Klebeband-Raender und Mittelstriche (spart Fuellrate),
  --- eigene Flaechen fuer Fussmatte, Rampe, Absprungkeil, Regalauffahrt, Laufbaender, Tunnelboden.
  local function buildRoad(segs)
    local function lp(s, k, y) return s.wx + s.rx * s.hw * k, y, s.wz + s.rz * s.hw * k end
    for i = 1, NUM_SEGS do
      local s0, s1 = segs[i], segs[(i % NUM_SEGS) + 1]
      if not s0.gap then
        local hw0, hw1 = s0.hw, s1.hw
        local lift = 0.55
        local y0, y1 = s0.wy + lift, s1.wy + lift
        local l0x, l0z = s0.wx - s0.rx * hw0, s0.wz - s0.rz * hw0
        local r0x, r0z = s0.wx + s0.rx * hw0, s0.wz + s0.rz * hw0
        local l1x, l1z = s1.wx - s1.rx * hw1, s1.wz - s1.rz * hw1
        local r1x, r1z = s1.wx + s1.rx * hw1, s1.wz + s1.rz * hw1
        local surf = s0.surf
        local odd = (floor(i / 2) % 2 == 0)

        if i <= 2 then
          r3d.add_quad(l1x,y1+0.25,l1z, r1x,y1+0.25,r1z, r0x,y0+0.25,r0z, l0x,y0+0.25,l0z, (i == 1) and C.white or col.black, 200, 1)
        elseif surf == "mat" then
          R3H.addQuadTex(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, col.white, 200, 1, TX.MAT, 1.0, 1.0)
        elseif surf == "ramp" or surf == "shelfUp" or surf == "shelfDn" then
          -- Rampe: Belag, Seitenwangen bis zum Boden, Gelaender
          local tex = (surf == "ramp") and TX.RAMP or TX.SHELF
          R3H.addQuadTex(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, col.rubber, 200, 1, tex, 1.0, 1.0)
          if s0.wy > 0.5 or s1.wy > 0.5 then
            local side = (surf == "ramp") and col.mintDk or col.woodSd
            r3d.add_quad(l1x,y1,l1z, l0x,y0,l0z, l0x,0.1,l0z, l1x,0.1,l1z, side, 200, 1)
            r3d.add_quad(r0x,y0,r0z, r1x,y1,r1z, r1x,0.1,r1z, r0x,0.1,r0z, side, 200, 1)
          end
          local rc = odd and ((surf == "ramp") and col.mint or col.bottleC) or C.white
          r3d.add_quad(l1x,y1+1.6,l1z, l1x,y1+1.1,l1z, l0x,y0+1.1,l0z, l0x,y0+1.6,l0z, rc, 160, 1)
          r3d.add_quad(r1x,y1+1.1,r1z, r1x,y1+1.6,r1z, r0x,y0+1.6,r0z, r0x,y0+1.1,r0z, rc, 160, 1)
        elseif surf == "kick" then
          -- Absprungkeil aus Handtuechern am Tischende
          local c = odd and gfx.rgb(250, 190, 200) or gfx.rgb(170, 220, 250)
          r3d.add_quad(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, c, 200, 1)
          r3d.add_quad(l1x,y1,l1z, l0x,y0,l0z, l0x,Y_TABLE+0.15,l0z, l1x,Y_TABLE+0.15,l1z, c, 200, 1)
          r3d.add_quad(r0x,y0,r0z, r1x,y1,r1z, r1x,Y_TABLE+0.15,r1z, r0x,Y_TABLE+0.15,r0z, c, 200, 1)
          if s1.gap then
            r3d.add_quad(l1x,y1,l1z, r1x,y1,r1z, r1x,Y_TABLE+0.15,r1z, l1x,Y_TABLE+0.15,l1z, col.white, 200, 1)
          end
        elseif surf == "tunnel" then
          R3H.addQuadTex(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, col.xrayIn, 200, 1, TX.TUNNEL, 1.0, 1.0)
        elseif surf == "shelf" then
          -- Regalbrett: helle Kante als Warnung (keine Bande!)
          local ec = odd and col.bottleA or C.white
          local e0x, e0z = s0.wx - s0.rx * (hw0 + 1.2), s0.wz - s0.rz * (hw0 + 1.2)
          local e1x, e1z = s1.wx - s1.rx * (hw1 + 1.2), s1.wz - s1.rz * (hw1 + 1.2)
          local f0x, f0z = s0.wx + s0.rx * (hw0 + 1.2), s0.wz + s0.rz * (hw0 + 1.2)
          local f1x, f1z = s1.wx + s1.rx * (hw1 + 1.2), s1.wz + s1.rz * (hw1 + 1.2)
          r3d.add_quad(e1x,y1,e1z, l1x,y1,l1z, l0x,y0,l0z, e0x,y0,e0z, ec, 140, 1)
          r3d.add_quad(r1x,y1,r1z, f1x,y1,f1z, f0x,y0,f0z, r0x,y0,r0z, ec, 140, 1)
        end

        -- Doppel-Laufband im Physio: zwei parallele Gurte (-0.52 links / +0.52 rechts)
        if s0.dualBelt and s1.dualBelt then
          for _, ln in ipairs({ -0.52, 0.52 }) do
            local half = 0.36
            local a0x, _, a0z = lp(s0, ln - half)
            local b0x, _, b0z = lp(s0, ln + half)
            local a1x, _, a1z = lp(s1, ln - half)
            local b1x, _, b1z = lp(s1, ln + half)
            R3H.addQuadTex(a1x,s1.wy+0.90,a1z, b1x,s1.wy+0.90,b1z, b0x,s0.wy+0.90,b0z, a0x,s0.wy+0.90,a0z, col.belt, 175, 1, (ln < 0) and TX.BELT or TX.BELT_R, 1.0, 1.0)
          end
        end

        -- Alternative Express-Abkuerzung (gold-mint Streifen bei y+0.96, null Z-Fighting!)
        if s0.expressLane and s1.expressLane and i % 2 == 0 then
          local ln, half = s0.expressLane, 0.24
          local a0x, _, a0z = lp(s0, ln - half)
          local b0x, _, b0z = lp(s0, ln + half)
          local a1x, _, a1z = lp(s1, ln - half)
          local b1x, _, b1z = lp(s1, ln + half)
          local ec = (floor(i / 2) % 2 == 0) and col.tapeB or col.mint
          r3d.add_quad(a1x,s1.wy+0.96,a1z, b1x,s1.wy+0.96,b1z, b0x,s0.wy+0.96,b0z, a0x,s0.wy+0.96,a0z, ec, 165, 1)
        end

        -- Turbo-Felder (y+1.05) und Wasserlachen (y+0.82) sauber getrennt!
        if s0.boost or s0.waterLane then
          local ln = s0.boost and s0.boostLane or s0.waterLane
          local half = 0.36
          local a0x, _, a0z = lp(s0, ln - half)
          local b0x, _, b0z = lp(s0, ln + half)
          local a1x, _, a1z = lp(s1, ln - half)
          local b1x, _, b1z = lp(s1, ln + half)
          if s0.boost then
            R3H.addQuadTex(a1x,s1.wy+1.05,a1z, b1x,s1.wy+1.05,b1z, b0x,s0.wy+1.05,b0z, a0x,s0.wy+1.05,a0z, C.white, 175, 3, TX.TURBO, 1.0, 1.0)
          elseif not G.SHAPES.puddle(s0, s1, ln, 0.82, 165, { slot = 13, rim = gfx.rgb(146, 184, 186) }) then
            r3d.add_quad(a1x,s1.wy+0.82,a1z, b1x,s1.wy+0.82,b1z, b0x,s0.wy+0.82,b0z, a0x,s0.wy+0.82,a0z, gfx.rgb(150, 200, 240), 165, 1)
          end
        end

        -- Klebeband-Markierung: sauber ueber Boden/Belag getrennt (kein Z-Fighting mit Matte/Tunnel/Belt!)
        if TAPED[surf] and i > 2 and i % 2 == 1 then
          local s2 = segs[((i + 1) % NUM_SEGS) + 1]
          if TAPED[s2.surf] and not s2.gap then
            local tOff = (surf == "floor" or surf == "table") and 0.58 or 0.86
            local tOff2 = (s2.surf == "floor" or s2.surf == "table") and 0.58 or 0.86
            local ty0, ty1, ty2 = s0.wy + tOff, s1.wy + tOff, s2.wy + tOff2
            local tw = 0.9
            local tc = (floor(i / 4) % 2 == 0) and col.tapeA or col.tapeB
            local L0x, L0z = s0.wx - s0.rx * hw0, s0.wz - s0.rz * hw0
            local L2x, L2z = s2.wx - s2.rx * s2.hw, s2.wz - s2.rz * s2.hw
            local R0x, R0z = s0.wx + s0.rx * hw0, s0.wz + s0.rz * hw0
            local R2x, R2z = s2.wx + s2.rx * s2.hw, s2.wz + s2.rz * s2.hw
            r3d.add_quad(L2x - s2.rx * tw, ty2, L2z - s2.rz * tw, L2x, ty2, L2z, L0x, ty0, L0z,
                         L0x - s0.rx * tw, ty0, L0z - s0.rz * tw, tc, 120, 1)
            r3d.add_quad(R2x, ty2, R2z, R2x + s2.rx * tw, ty2, R2z + s2.rz * tw, R0x + s0.rx * tw, ty0, R0z + s0.rz * tw,
                         R0x, ty0, R0z, tc, 120, 1)
            if i % 4 == 1 and surf ~= "table" then
              local dw = 0.2
              r3d.add_quad(s1.wx-s1.rx*dw,ty1,s1.wz-s1.rz*dw, s1.wx+s1.rx*dw,ty1,s1.wz+s1.rz*dw,
                           s0.wx+s0.rx*dw,ty0,s0.wz+s0.rz*dw, s0.wx-s0.rx*dw,ty0,s0.wz-s0.rz*dw, C.white, 90, 1)
            end
          end
        end
      end
    end
  end

  -- Abkuerzungen (Technik: core/routes.lua). Eine Pfote sind die Express-Spuren auf der Fahrbahn.
  local CATDOOR_X0, CATDOOR_X1 = 202.0, 250.0   -- Wandstueck mit der Miau-Tuer (z = 270)
  local CATDOOR_H = 30.0                        -- so hoch ist es gemauert (oben offen, wie eine Stellwand)
  local CATDOOR_GAP = 12.0                      -- Hoehe der Tueroeffnung, damit auch die Kamera durchpasst

  --- Legt die Wege an. Braucht die fertigen Segmente (Tangenten).
  local function addRoutes()
    local R = G.ROUTES
    -- 2 Pfoten: durch die Katzenklappe in der Trennwand, statt aussen um die OP-Kehre
    Z11.catDoor = R.add({
      name = "Miau-Tuer", paws = 2, from = 226, to = 260, side = -1, hw = 3.4, walls = true, gore = 5.5,
      pts = { { 222.0, 297.0 }, { 213.0, 270.0 }, { 221.0, 241.0 } }, task = "miau", gate = 242,
      winTxt = "DR. PFOTE STAUNT: DIE KATZE KANN TUEREN!",
    })
    -- 3 Pfoten: ueber die Patientenliege durch die offene Roentgenroehre springen
    Z11.tube = R.add({
      name = "Roentgenroehre", paws = 3, from = 428, to = 472, side = 1, hw = 3.6, gore = 6.0,
      pts = { { 155.0, 91.0, 0.4 }, { 138.0, 102.5, 1.7 }, { 118.0, 121.0, 3.0 }, { 97.0, 148.0, 2.0 }, { 83.0, 178.0, 0.5 } },
      leap = { kick = 443, from = 445, to = 447 }, kickHalf = 0.55, kickTxt = "AB DURCH DIE ROEHRE!", endBoost = 0.8,
      missTxt = "DANEBEN! BITTE NOCH EINMAL AUFLEGEN!", winTxt = "DURCHLEUCHTET! ALLES GESUND!",
    })
  end

  --- Stellwand mit Katzenklappe: Pfosten, Sturz und Klappe folgen der Route.
  local function buildCatDoor()
    local rt = Z11.catDoor
    local s = rt.segs[rt.gate]
    local gx0, gx1 = s.wx - rt.hw - 1.4, s.wx + rt.hw + 1.4
    local z0, z1 = 270 - WALL_T, 270 + WALL_T
    local function wall(x0, y0, x1, y1, bottom)
      box(x0, y0, z0, x1, y1, z1, col.white, col.mintDk, col.mint, col.mintDk, 0, bottom and 63 or 61)
    end
    wall(CATDOOR_X0, 0, gx0, CATDOOR_H)
    wall(gx1, 0, CATDOOR_X1, CATDOOR_H)
    wall(gx0, CATDOOR_GAP, gx1, CATDOOR_H, true)
    SOLIDS[#SOLIDS + 1] = { CATDOOR_X0, z0, gx0, z1, CATDOOR_H, "miau-tuer-wand", 0 }
    SOLIDS[#SOLIDS + 1] = { gx1, z0, CATDOOR_X1, z1, CATDOOR_H, "miau-tuer-wand", 0 }
  end

  --- Offene Roehre: achteckiger Ring ueber der Luecke, quer zur Flugrichtung.
  local function buildTube()
    local rt = Z11.tube
    local mid = rt.segs[floor((rt.leap.from + rt.leap.to) / 2)]
    local RI, RO, HALF, CY = 7.2, 11.0, 5.0, mid.wy + 6.2     -- Innen-/Aussenradius, halbe Tiefe, Mittelhoehe
    local function pt(a, r, d)
      local u, v = cos(a) * r, sin(a) * r
      return mid.wx + mid.rx * u + mid.tx * d, max(0.1, CY + v), mid.wz + mid.rz * u + mid.tz * d
    end
    local function quad(a0, r0, d0, a1, r1, d1, a2, r2, d2, a3, r3_, d3, c)
      local ax, ay, az = pt(a0, r0, d0)
      local bx, by, bz = pt(a1, r1, d1)
      local cx, cy, cz = pt(a2, r2, d2)
      local dx, dy, dz = pt(a3, r3_, d3)
      r3d.add_quad(ax, ay, az, bx, by, bz, cx, cy, cz, dx, dy, dz, c, 0, 0)
    end
    for k = 0, 7 do
      local a, b = (k - 0.5) * math.pi / 4, (k + 0.5) * math.pi / 4
      local light = (k % 2 == 0) and col.xrayIn or col.light
      -- Stirnseiten (vorn und hinten), Innenseite leuchtet, Aussenhuelle weiss
      quad(b, RO, -HALF, a, RO, -HALF, a, RI, -HALF, b, RI, -HALF, (k % 2 == 0) and col.white or col.mint)
      quad(a, RO, HALF, b, RO, HALF, b, RI, HALF, a, RI, HALF, col.white)
      quad(a, RI, -HALF, b, RI, -HALF, b, RI, HALF, a, RI, HALF, light)
      quad(b, RO, -HALF, a, RO, -HALF, a, RO, HALF, b, RO, HALF, col.white)
    end
    Z11.tubePos = { x = mid.wx, y = CY, z = mid.wz, r = RI }
  end

  --- Fahrbahnen der Wege und Schilder fuer die Express-Spuren.
  local function paintRoutes(segs)
    local R = G.ROUTES
    R.paint(Z11.catDoor, { col = col.white, tex = TX.MAT, edge = col.mint, edge2 = C.white, turbo = TX.TURBO, lift = 0.70 })
    R.paint(Z11.tube, { col = col.white, tex = TX.STEEL, us = 0.6, edge = col.bottleA, edge2 = C.white, turbo = TX.TURBO,
                        lift = 0.70, skirt = col.steelSd })
    for _, e in ipairs({ { "wait", 0.0, -0.78 }, { "shelfA", -0.6, 0.62 }, { "tree", -0.7, -0.68 } }) do
      local s = segs[segAtTag(e[1], e[2])]
      local x, z = sidePos(s, e[3] < 0 and -1 or 1, 2.6)
      R.sign(x, s.wy, z, s, 1)
    end
  end

  -- Billboards fuer die Pruefung { x, y, z, Hoehe, Schluessel } (Abschnitt 7)
  local BILLBOARDS = {}

  --- Statische Deko (Billboards): nur kleine Dinge oder weit genug von der Fahrbahn.
  local function buildProps(segs)
    BILLBOARDS = {}
    local spr = R3H.spr
    local function bb(key, x, y, z, h, maxD)
      if not spr[key] then return end
      R3H.addProp(spr[key], x, y, z, h, maxD or 260, false)
      BILLBOARDS[#BILLBOARDS + 1] = { x, y, z, h, key }
    end
    bb("z11Plant", 124, 0, 548, 30.0)
    -- Wartezimmer: Patienten auf den Stuehlen, Zeitschriften auf dem Tisch, Pflanzen in den Ecken
    bb("z11Rabbit", 222, 8.5, 444, 8.0)
    bb("z11DogCone", 290, 8.5, 506, 9.0)
    bb("z11Magazines", 249, 7, 546, 10.0)
    bb("z11Plant", 152, 0, 392, 30.0); bb("z11Plant", 392, 0, 548, 30.0)
    -- Empfang, Flur, Physio
    bb("z11Plant", 612, 0, 548, 30.0)
    bb("z11Bucket", 604, 0, 284, 12.0)
    bb("z11Ball", 362, 0, 24, 14.0); bb("z11Ball", 530, 0, 140, 12.0)
  end

  ---------------------------------------------------------------------------
  -- 5. Laufzeit
  ---------------------------------------------------------------------------
  local BARK_REST = { 5.0, 4.2, 2.8 }   -- Pause zwischen zwei Bell-Attacken je Runde
  local BARK_WARN, BARK_ON = 1.0, 0.55   -- Luft holen / Bellen (Sekunden)
  local BARK_PUSH = 0.38                 -- Querversatz durch das WUFF (rutscht weich dorthin)
  local BELT_FWD, BELT_BACK = 310, -180  -- Doppel-Laufband: Express vs. Rueckwaerts-Training
  local NET_SPEED = 340                  -- Dr. Pfote mit Kescher: Laufgeschwindigkeit (Strecken-z/s)
  local PATIENTS = { "parrot", "hamster", "turtle" }
  local PATIENT_TXT = {
    parrot  = "PATIENT DES TAGES: EIN FRECHER PAPAGEI!",
    hamster = "PATIENT DES TAGES: HAMSTER IN DER LAUFKUGEL!",
    turtle  = "PATIENT DES TAGES: SCHILDKROETE MIT VORFAHRT!",
  }

  -- Gewicht je Fahrer in kg, passend zu den Spruechen (`scale`) in data/track11_tierarzt_data.lua
  local WEIGHTS = { lola = 4.2, snuggles = 5.1, fox = 6.3, duck = 1.2, orange = 8.9, baby = 9.0, dobby = 3.7,
                    peng_m = 22.0, peng_f = 18.0, girl = 27.5, boy = 29.0, owl = 2.1, unicorn = 31.0, ferret = 1.4 }
  function Z11.weightOf(r)
    local d = r and G.DRIVERS[r.drv]
    return d and WEIGHTS[d.id] or 5.0
  end

  local function segOf(z)
    return (floor(z / G.SEG_LEN) % NUM_SEGS) + 1
  end

  local function segDist(a, b)
    local d = abs(a - b)
    if d > G.TRACK_LEN * 0.5 then d = G.TRACK_LEN - d end
    return d
  end

  local function removeDynObs(ob)
    for k = #G.dynObs, 1, -1 do
      if G.dynObs[k] == ob then table.remove(G.dynObs, k) end
    end
  end

  local function addDynObs(ob)
    removeDynObs(ob)
    G.dynObs[#G.dynObs + 1] = ob
  end

  --- Setzt alle Laufzeit-Zustaende zurueck (bei jedem Streckenbau, also auch bei Rennstart).
  function Z11.resetRuntime()
    local SL = G.SEG_LEN
    Z11.lapState, Z11.stage = 0, 1
    Z11.announceAt, Z11.announceTxt = nil, nil
    Z11.patientShown, Z11.vetHello = false, false
    Z11.bark = { t = 0, phase = "rest", active = false, hitId = 0 }
    Z11.jarLap, Z11.treats = 0, {}
    Z11.doorOpen, Z11.weighAt = false, nil
    Z11.scaleLap, Z11.thermoLap, Z11.netLap, Z11.beltLap, Z11.doorShownLap3 = 0, 0, 0, 0, false
    -- Patient des Tages: im Mehrspieler fest (gleiches Bild auf allen Geraeten), sonst zufaellig.
    -- (Z11.forcePatient: fester Wert fuer Tests/Vorfuehrung, sonst nil)
    Z11.patient = Z11.forcePatient or ((G.MP and G.MP.active) and "hamster" or PATIENTS[math.random(1, #PATIENTS)])
    Z11.rare = (not (G.MP and G.MP.active)) and (math.random(1, 8) == 1)
    -- Riesen-Thermometer: ab Runde 1 aktiv (schneller in Runde 2/3!)
    local ts = Z11.tableSegs[floor(#Z11.tableSegs * 0.6) + 1]
    Z11.thermo = {
      kind = "thermo", seg = ts, z = (ts - 0.5) * SL, amp = 0.85, spd = 1.1, phase = 0.4,
      low = false, h = 12.0, hitKey = "thermoHit", okKey = "thermoOk", hitTxt = "PIEKS! Fieber gemessen!",
      okTxt = "Dem Thermometer entwischt!", alertedLap = 0,
    }
    addDynObs(Z11.thermo)
    -- Dr. Pfote mit Kescher (Runde 3): laeuft im suedlichen Flur auf und ab (kleiner & sauber im Gang!)
    local nA, nB = segAtTag("hall2", 0.9), segAtTag("net", 1.6)
    Z11.net = {
      kind = "vetnet", seg = nA, z = (nA - 0.5) * SL, zA = (nA - 0.5) * SL, zB = (nB - 0.5) * SL, dir = -1,
      amp = 0.62, spd = 1.45, phase = 0.0, low = false, h = 26.0,
      hitKey = "netHit", okKey = "netOk", hitTxt = "IM KESCHER! ... und wieder raus!",
      okTxt = "Dem Kescher entwischt!", alertedLap = 0,
    }
    -- Entgegenkommende Gefahren (rollen/fliegen dir direkt entgegen!)
    local oHamA, oHamB = segAtTag("desk", 0.2), segAtTag("hall", 2.2)
    local oParA, oParB = segAtTag("wait", 0.3), segAtTag("dog", 1.5)
    local oBucA, oBucB = segAtTag("hall2", 0.5), segAtTag("net", 1.2)
    Z11.oncoming = {
      {
        kind = "hamster", seg = oHamB, z = (oHamB - 0.5) * SL, zMin = (oHamA - 0.5) * SL, zMax = (oHamB - 0.5) * SL,
        vz = -215, amp = 0.68, spd = 1.7, phase = 0.0, low = true, h = 2.8,
        hitTxt = "FRONTAL! Hamsterkugel-Crash!", okTxt = "Super ausgewichen!", alertedLap = 0,
      },
      {
        kind = "parrot", seg = oParB, z = (oParB - 0.5) * SL, zMin = (oParA - 0.5) * SL, zMax = (oParB - 0.5) * SL,
        vz = -240, amp = 0.72, spd = 2.2, phase = 1.4, low = false, h = 3.2,
        hitTxt = "KRAECHZ! Papagei im Tiefflug!", okTxt = "Knapp am Papagei vorbei!", alertedLap = 0,
      },
    }
    Z11.oncomingBucket = {
      kind = "bucket", seg = oBucB, z = (oBucB - 0.5) * SL, zMin = (oBucA - 0.5) * SL, zMax = (oBucB - 0.5) * SL,
      vz = -195, amp = 0.60, spd = 1.1, phase = 2.1, low = true, h = 3.0,
      hitTxt = "PLATSCH! Putzeimer gerammt!", okTxt = "Am Putzeimer vorbei!", alertedLap = 0,
    }
    for _, ob in ipairs(Z11.oncoming) do G.dynObs[#G.dynObs + 1] = ob end
    G.dynObs[#G.dynObs + 1] = Z11.oncomingBucket

    -- Seitlich zuschnappende Gefahren (idle -> warn '!' -> snap!)
    Z11.snappers = {
      {
        seg = segAtTag("cats", 1.8), z = (segAtTag("cats", 1.8) - 0.5) * SL,
        side = -1, xIdle = -1.16, xSnap = -0.18, sprKey = "z11CatFaceA", mesh = "pawGrey", h = 7.5,
        idleDur = 2.2, warnDur = 0.85, snapDur = 0.65, offset = 0.0,
        hitTxt = "SCHNAPP! Neugierige Katzenpfote!", okTxt = "Knapp ausgewichen!",
      },
      {
        seg = segAtTag("tree", 0.8), z = (segAtTag("tree", 0.8) - 0.5) * SL,
        side = 1, xIdle = 1.16, xSnap = 0.18, sprKey = "z11CatFaceB", mesh = "pawRed", h = 7.5,
        idleDur = 2.0, warnDur = 0.80, snapDur = 0.65, offset = 1.4,
        hitTxt = "SCHNAPP! Kratzbaum-Falle!", okTxt = "Abkuerzung geschafft!",
      },
      {
        seg = segAtTag("dog", 0.6), z = (segAtTag("dog", 0.6) - 0.5) * SL,
        side = 1, xIdle = 1.16, xSnap = 0.22, sprKey = "z11DogCone", h = 8.0,
        idleDur = 2.4, warnDur = 0.85, snapDur = 0.65, offset = 2.6,
        hitTxt = "SCHNAPP! Halskrausen-Alarm!", okTxt = "Flott vorbei!",
      },
    }
    -- Patient des Tages als bewegtes Hindernis
    local p = Z11.patient
    local def
    if p == "parrot" then
      def = { kind = "parrot", seg = segAtTag("desk", 1.5), amp = 0.95, spd = 1.9, low = false, h = 3.0,
              hitTxt = "Papagei im Gesicht! Kraechz!", okTxt = "Dem Papagei ausgewichen!" }
    elseif p == "hamster" then
      def = { kind = "hamster", seg = segAtTag("hall", 1.4), amp = 0.92, spd = 1.2, low = true, h = 2.6,
              hitTxt = "Hamsterkugel-Strike!", okTxt = "Ueber die Hamsterkugel gehuepft!" }
    else
      def = { kind = "turtle", seg = segAtTag("cats", 3.0), amp = 0.55, spd = 0.35, low = false, h = 3.0,
              hitTxt = "Die Schildkroete hatte Vorfahrt!", okTxt = "An der Schildkroete vorbei!" }
    end
    def.z = (def.seg - 0.5) * SL
    def.phase = 1.1
    def.hitKey, def.okKey, def.alertedLap = p .. "Hit", p .. "Ok", 0
    Z11.patientOb = def
    G.dynObs[#G.dynObs + 1] = def
    -- Wassernaepfe: stehen fest auf ihrer Spur (Pendel mit spd = 0, Phase pi/2 -> Querlage = amp)
    for _, b in ipairs(Z11.bowlSegs or {}) do
      G.dynObs[#G.dynObs + 1] = {
        kind = "bowl", seg = b.seg, z = (b.seg - 0.5) * SL, amp = b.lane, spd = 0.0, phase = math.pi * 0.5,
        low = true, h = 2.4, hitKey = "puddle", hitTxt = "Wassernapf umgekippt! Nasse Pfoten!",
        okTxt = "Am Wassernapf vorbei!", alertedLap = 0,
      }
    end
  end

  --- Doppel-Laufband: Express-Seite (+310) & Rueckwaerts-Seite (-180) tauschen in Runde 2!
  local function setBelts(variant)
    Z11.beltVariant = variant
    Z11.fastBeltLane = (variant == 2) and 0.52 or -0.52
    Z11.slowBeltLane = -Z11.fastBeltLane
    -- Pfeile auf den Gurten: gruen und schnell nach vorn, orange und langsam zurueck
    if not (r3d and r3d.load_tex and r3d.set_tex_scroll) then return end
    for slot, lane in pairs({ [TX.BELT] = -0.52, [TX.BELT_R] = 0.52 }) do
      local fast = (lane == Z11.fastBeltLane)
      local file = BELT_FILES[fast and "fast" or "slow"]
      if Z11.beltTex[slot] ~= file then
        Z11.beltTex[slot] = file
        r3d.load_tex(slot, file)
      end
      r3d.set_tex_scroll(slot, 0.0, fast and BELT_SCROLL_FAST or BELT_SCROLL_SLOW)
    end
  end

  --- Stellt die Zustaende fuer Runde `lap` her und kuendigt Wechsel an.
  function Z11.setLapState(lap, now)
    local stage, short = G.lapStage(lap)   -- 1 Anfang, 2 Mitte, 3 Finale
    local newStage = (stage ~= Z11.stage)
    Z11.lapState, Z11.stage = lap, stage
    for _, i in ipairs(Z11.hallSegs or {}) do G.segs[i].slippery = (stage >= 2) or nil end
    Z11.bark.active = (stage >= 2)
    if Z11.thermo then
      Z11.thermo.spd = (stage == 1) and 1.1 or ((stage == 2) and 1.7 or 2.1)
      addDynObs(Z11.thermo)
    end
    if stage == 3 then
      addDynObs(Z11.net)
      if Z11.oncomingBucket then removeDynObs(Z11.oncomingBucket) end
    else
      removeDynObs(Z11.net)
      if Z11.oncomingBucket then addDynObs(Z11.oncomingBucket) end
    end
    setBelts((stage == 2 or short) and 2 or 1)
    if stage == 3 and not Z11.doorOpen and r3d.swap_quad_sprite then
      Z11.doorOpen = r3d.swap_quad_sprite(R3H.spr.z11PicDoor, R3H.spr.z11PicDoorOpen)
    end
    if stage == 2 then
      Z11.announceTxt = "GONG! FLUR NASS, EXPRESS-BAND JETZT RECHTS!"
    elseif stage == 3 then
      Z11.announceTxt = "GONG! DR. PFOTE MIT KESCHER! DIE TUER IST OFFEN!"
    end
    if lap > 1 and newStage and Z11.announceTxt then Z11.announceAt = now + 1.6 end
  end

  --- Glas umgestossen: Leckerli kullern auf die Fahrbahn (Zickzack ueber die naechsten Segmente).
  local function spillTreats(lap)
    Z11.treats = {}
    local lanes = { 0.55, 0.15, -0.25, -0.55, -0.15, 0.25 }   -- vom Tresen aus quer ueber die Bahn
    for k = 1, #lanes do
      local si = ((Z11.jarSeg + 2 + k * 2 - 1) % NUM_SEGS) + 1
      Z11.treats[k] = { seg = si, z = (si - 0.5) * G.SEG_LEN, x = lanes[k] * Z11.jarSide, lap = lap }
    end
  end

  --- Je Physikschritt: Rundenwechsel, Bello, Glas & Leckerli, Waage, Dr. Pfote, Ansagen.
  function Z11.update(dt, now, pl)
    if not G.segs then return end
    local lap = G.ROUTES.raceLap()   -- der Fuehrende bestimmt, wann sich die Strecke verwandelt
    if lap ~= Z11.lapState then Z11.setLapState(lap, now) end
    local rt = G.raceTime or 0
    if not Z11.patientShown and rt > 2.2 then
      Z11.patientShown = true
      G.showBubble(PATIENT_TXT[Z11.patient], 2.2, G.C.gold)
    end
    if not Z11.vetHello and rt > 5.0 then
      Z11.vetHello = true
      G.showBubble("DR. PFOTE: \"DER NAECHSTE BITTE!\" - NIX WIE WEG!", 2.0, G.C.padCyan or G.C.gold)
    end
    if Z11.announceAt and now >= Z11.announceAt then
      playSnd("chime", "lap")
      G.showBubble(Z11.announceTxt, 2.6, G.C.gold)
      Z11.announceAt, Z11.announceTxt = nil, nil
    end
    local racers = G.racers or {}
    local plSeg = pl and segOf(pl.z) or 1
    local plSg = G.segs[plSeg]

    -- Bello: Pause -> Luft holen (Warnung) -> WUFF (schiebt Karts im Wartezimmer zur Seite)
    local bk = Z11.bark
    if bk.active then
      bk.t = bk.t + dt
      local rest = BARK_REST[Z11.stage]
      local cyc = bk.t % (rest + BARK_WARN + BARK_ON)
      local phase = (cyc < rest) and "rest" or ((cyc < rest + BARK_WARN) and "warn" or "bark")
      if phase ~= bk.phase then
        bk.phase = phase
        if phase == "bark" then
          bk.hitId = bk.hitId + 1
          local d = Z11.dogSegs[floor(#Z11.dogSegs / 2) + 1]
          if pl and ((d - plSeg) % NUM_SEGS < 45 or plSg.dogZone) then playSnd("bark", "horn") end
        end
      end
      if phase == "bark" then
        for _, r in ipairs(racers) do
          local sg = G.segs[segOf(r.z)]
          if sg and sg.dogZone and r._z11Bark ~= bk.hitId and (r.starTimer or 0) <= 0 then
            r._z11Bark = bk.hitId
            G.PHYS.push(r, Z11.dogPush * BARK_PUSH)
            r.speed = (r.speed or 0) * 0.88
            if r.isPlayer then
              if (G.hopZ or 0) < 4 then G.hopVz = 150 end
              G.spawnEmote(r, "alert", 0.8)
              G.showBubble(G.trackQuip(r.drv, "bark", "WUFF!! Schreck!"), 1.2, G.C.orange)
            end
          end
        end
      end
    end

    -- Leckerli-Glas: dicht am Tresen entlang = Glas faellt um (einmal je Runde)
    if Z11.jarLap ~= lap then
      for _, r in ipairs(racers) do
        if segDist(r.z, (Z11.jarSeg - 0.5) * G.SEG_LEN) < G.SEG_LEN * 1.5 and r.x * Z11.jarSide > 0.55 then
          Z11.jarLap = lap
          spillTreats(lap)
          if pl and segDist(pl.z, r.z) < G.SEG_LEN * 30 then playSnd("clatter", "bump") end
          if r.isPlayer then
            G.showBubble(G.trackQuip(r.drv, "jar", "KLIRR! Leckerli fuer alle!"), 1.5, G.C.gold)
          end
          break
        end
      end
    end
    for k = #Z11.treats, 1, -1 do
      local tr = Z11.treats[k]
      for _, r in ipairs(racers) do
        if segDist(r.z, tr.z) < 100 and abs(r.x - tr.x) < 0.26 and (r.spinTimer or 0) <= 0 then
          r.boostTimer = max(r.boostTimer or 0, 0.8)
          if r.isPlayer then
            sfx.play("milk")
            G.showBubble(G.trackQuip(r.drv, "treat", "Mampf! Leckerli-Turbo!"), 0.9, G.C.gold)
          end
          table.remove(Z11.treats, k)
          break
        end
      end
    end

    -- Waage: meldet dem Spieler einmal je Runde sein Gewicht, die Anzeige weiter vorn zaehlt hoch
    if pl and Z11.scaleLap ~= lap and (plSeg - Z11.scaleSeg) % NUM_SEGS < 3 then
      Z11.scaleLap, Z11.weighAt = lap, now
      local txt = string.format("Die Waage sagt: %.1f kg!", Z11.weightOf(pl)):gsub("%.", ",")
      G.showBubble(G.trackQuip(pl.drv, "scale", txt), 1.8, G.C.padCyan or G.C.gold)
    end

    -- Dr. Pfote am Tisch (ab Runde 2): Ansage, sobald der Spieler die Rampe hinauffaehrt
    if pl and Z11.stage >= 2 and Z11.thermoLap ~= lap and plSg.surf == "ramp" then
      Z11.thermoLap = lap
      playSnd("whoosh", "hiss")
      G.showBubble(G.trackQuip(pl.drv, "thermo", "FIEBER MESSEN?! NIEMALS!"), 1.4, G.C.red)
    end

    -- Dr. Pfote mit Kescher (Runde 3): laeuft den Flur auf und ab, nach einem Fang kurz zurueck
    local nt = Z11.net
    if Z11.stage == 3 and nt then
      nt.z = nt.z + nt.dir * NET_SPEED * dt
      if nt.z < nt.zA then nt.z, nt.dir = nt.zA, 1 elseif nt.z > nt.zB then nt.z, nt.dir = nt.zB, -1 end
      nt.seg = segOf(nt.z)
      if pl and Z11.netLap ~= lap and plSg.zone == 4 and plSeg >= segAtTag("hall2") then
        Z11.netLap = lap
        playSnd("whoosh", "hiss")
        G.showBubble(G.trackQuip(pl.drv, "net", "DR. PFOTE MIT DEM KESCHER!"), 1.4, G.C.red)
      end
    end

    -- Doppel-Laufband-Physik: schnelle Express-Spur (+310) vs. Trainingsspur (-180)
    local fLane = Z11.fastBeltLane or -0.52
    for _, r in ipairs(racers) do
      local sg = G.segs[segOf(r.z)]
      if sg and sg.dualBelt and (r.spinTimer or 0) <= 0 then
        if abs(r.x - fLane) < 0.40 then
          r.speed = (r.speed or 0) + BELT_FWD * dt * 2.1
          r.boostTimer = max(r.boostTimer or 0, 0.25)
        elseif abs(r.x + fLane) < 0.40 then
          r.speed = max(120, (r.speed or 0) + BELT_BACK * dt * 1.9)
        end
      end
    end

    -- Entgegenkommende Gefahren bewegen (rollen/fliegen dir entgegen!)
    local spdMul = 1.0 + (Z11.stage - 1) * 0.22
    local function stepOncoming(ob)
      if not ob then return end
      ob.z = ob.z + ob.vz * spdMul * dt
      if ob.z < ob.zMin then ob.z = ob.zMax end
      ob.seg = segOf(ob.z)
    end
    for _, ob in ipairs(Z11.oncoming or {}) do stepOncoming(ob) end
    if Z11.stage < 3 then stepOncoming(Z11.oncomingBucket) end

    -- Seitlich zuschnappende Gefahren (idle -> warn -> snap!)
    for _, sn in ipairs(Z11.snappers or {}) do
      local cyc = (G.EVENTS.now(now) + (sn.offset or 0)) % (sn.idleDur + sn.warnDur + sn.snapDur)
      local phase, ext = "idle", 0.0
      if cyc >= sn.idleDur and cyc < sn.idleDur + sn.warnDur then
        phase = "warn"; ext = 0.08 + abs(sin(now * 26)) * 0.08
      elseif cyc >= sn.idleDur + sn.warnDur then
        phase = "snap"
        local u = (cyc - sn.idleDur - sn.warnDur) / sn.snapDur
        ext = (u < 0.22) and (u / 0.22) or ((u > 0.72) and ((1.0 - u) / 0.28) or 1.0)
      end
      sn.phase = phase
      sn.xNow = sn.xIdle + (sn.xSnap - sn.xIdle) * ext
      if phase == "snap" and ext > 0.55 then
        for _, r in ipairs(racers) do
          if segDist(r.z, sn.z) < 115 and (r.starTimer or 0) <= 0 and (r.blinkTimer or 0) <= 0 and (r.spinTimer or 0) <= 0 then
            local hitSide = (sn.side < 0) and (r.x < sn.xSnap + 0.14) or (r.x > sn.xSnap - 0.14)
            local hopped = (G.hopZ or 0) >= 24 and r.isPlayer
            if hitSide and not hopped and G.PHYS.ownsRacer(r) then
              r.spinTimer = G.SPIN.time(0.95); r.blinkTimer, r.safeTimer = 1.25, 1.25; r.speed = (r.speed or 0) * 0.50
              if r.isPlayer then
                sfx.play("hiss")
                G.showBubble(sn.hitTxt, 1.3, G.C.red)
              end
              sn.alertedLap = r.lap
            elseif r.isPlayer and sn.alertedLap ~= r.lap then
              sn.alertedLap = r.lap
              G.showBubble(sn.okTxt, 1.0, G.C.green)
            end
          end
        end
      end
    end

    -- Laufband: kurzer Hinweis beim ersten Betreten je Runde
    if pl and Z11.beltLap ~= lap and plSg.dualBelt then
      Z11.beltLap = lap
      local sideTxt = (Z11.beltVariant == 2) and "RECHTS" or "LINKS"
      G.showBubble("DOPPEL-LAUFBAND! SCHNELLE SPUR: " .. sideTxt .. "!", 1.5, G.C.gold)
    end

    -- Haustuer offen (Runde 3): Ansage in der Katzenstation
    if pl and Z11.stage == 3 and not Z11.doorShownLap3 and plSg.zone == 11 and plSeg >= segAtTag("final") then
      Z11.doorShownLap3 = true
      G.showBubble(G.trackQuip(pl.drv, "door", "DIE TUER IST OFFEN! IN DIE FREIHEIT!"), 2.0, G.C.gold)
    end
  end

  ---------------------------------------------------------------------------
  -- 6. Laufzeit-Deko und Minimap
  ---------------------------------------------------------------------------
  --- 3D-Modelle vor r3d.render(): Leuchtziffern der Waage und Katzenpfoten aus den Transportboxen.
  function Z11.pushMeshes(now, near)
    local d = Z11.scaleDisp
    if d and G.M3.id.digit0 and near(d.x, d.y, d.z, 130) then
      -- Nach dem Wiegen zaehlt die Anzeige hoch, zappelt kurz und bleibt dann stehen
      local kg, t = 0.0, Z11.weighAt and (now - Z11.weighAt) or -1
      if t >= 0 and t < 12 then
        local u = min(1, t / 0.30)
        kg = Z11.weightOf(G.MP.localPlayer()) * (u + sin(u * math.pi) * 0.25)
      end
      G.M3.drawNumber(kg, d.x, d.y, d.z + 3.5, math.pi * 0.5, 5.0)
    end
    for _, sn in ipairs(Z11.snappers or {}) do
      if sn.mesh and G.M3.has(sn.mesh) then
        local x, y, z, _, _, _, rx, rz = G.evalTrack3D(sn.z, sn.xNow or sn.xIdle)
        if x and near(x, y, z, 130) then
          local shake = (sn.phase == "warn") and sin(now * 44) * 0.10 or 0
          r3d.mesh(G.M3.id[sn.mesh], x, y + 2.9, z, math.atan(-sn.side * rx, -sn.side * rz) + shake, 2.2)
        end
      end
    end
  end

  --- Weltbezogene Deko nach r3d.render(): Bello, Dr. Pfote, Leckerli-Glas,
  --- Leckerli, Wischschilder, seltener Patient.
  function Z11.drawDecorWorld(now)
    local spr = R3H.spr
    local camX, camZ = G.cam3dX or 0, G.cam3dZ or 0
    local cFx, cFz = sin(G.cam3dYaw or 0), cos(G.cam3dYaw or 0)
    local function vis(x, z, maxD2)
      local dx, dz = x - camX, z - camZ
      return (dx * cFx + dz * cFz) > 1.0 and (dx * dx + dz * dz) < maxD2 * G.view2
    end
    local lap, stage = Z11.lapState or 1, Z11.stage or 1
    local segs = G.segs

    -- Bello: schlaeft (Runde 1), wach, holt Luft, bellt
    local bp = Z11.dogPos
    if bp and vis(bp.x, bp.z, 260 * 260) then
      local bk = Z11.bark
      local img = spr.z11DogSleep
      if bk.active then
        if bk.phase == "bark" then img = spr.z11DogBark
        elseif bk.phase == "warn" then img = (floor(now * 8) % 2 == 0) and spr.z11DogBark or spr.z11DogAwake
        else img = spr.z11DogAwake end
      end
      local shake = (bk.active and bk.phase == "bark") and sin(now * 50) * 3 or 0
      if img then r3d.sprite(img, bp.x, 3.0, bp.z, 22.0, shake, false) end
    end

    -- Dr. Pfote: Runde 1 winkt sie frei hinter dem Tresen, ab Runde 2 steht sie frei neben dem Tisch
    local vp = (stage >= 2) and Z11.vetTablePos or Z11.vetDeskPos
    local vImg = (stage >= 2) and spr.z11VetThermo or spr.z11VetWave
    if vp and vImg and vis(vp.x, vp.z, 300 * 300) then
      r3d.sprite(vImg, vp.x, 0.0, vp.z, 42.0, sin(now * 2.0) * 1.5, false)
    end

    -- Seitlich zuschnappende Gefahren (Hund springt vom Rand vor; Katzenpfoten siehe Z11.pushMeshes)
    for _, sn in ipairs(Z11.snappers or {}) do
      local sx, sy, sz = G.evalTrack3D(sn.z, sn.xNow or sn.xIdle)
      if sx and not (sn.mesh and G.M3.has(sn.mesh)) and vis(sx, sz, 210 * 210) and spr[sn.sprKey] then
        local shake = (sn.phase == "warn") and sin(now * 44) * 5.0 or ((sn.phase == "snap") and -sn.side * 10.0 or 0)
        r3d.sprite(spr[sn.sprKey], sx, sy + 0.3, sz, sn.h or 7.5, shake, sn.side > 0)
      end
    end

    -- Leckerli-Glas auf dem Tresen (umgekippt in der Runde, in der es umgestossen wurde)
    local jp = Z11.jarPos
    if jp and vis(jp.x, jp.z, 220 * 220) then
      local img = (Z11.jarLap == lap) and spr.z11JarTipped or spr.z11Jar
      if img then r3d.sprite(img, jp.x, 16.5, jp.z, 11.0, 0, false) end
    end
    -- Leckerli auf der Fahrbahn
    for _, tr in ipairs(Z11.treats or {}) do
      local x, y, z = G.evalTrack3D(tr.z, tr.x)
      if x and vis(x, z, 140 * 140) and spr.z11Treat then
        r3d.sprite(spr.z11Treat, x, y + 0.2 + abs(sin(now * 6 + tr.x * 3)) * 0.3, z, 1.4, 0, false)
      end
    end

    -- Wischschilder ab Runde 2 (am Rand des gewischten Flurs)
    if stage >= 2 and spr.z11Wet then
      for k, i in ipairs(Z11.hallSegs or {}) do
        if k % 9 == 4 then
          local s = segs[i]
          local side = (k % 18 == 4) and -1 or 1
          local x, z = sidePos(s, side, 5.0)
          if vis(x, z, 200 * 200) then r3d.sprite(spr.z11Wet, x, 0.0, z, 8.0, 0, false) end
        end
      end
    end

    -- Seltene Ueberraschung: Dobby mit Pflaster wartet auf einem Stuhl
    if Z11.rare and spr.z11DobbyPat and vis(213, 470, 220 * 220) then
      r3d.sprite(spr.z11DobbyPat, 213, 8.6, 470, 7.0, 0, false)
    end
  end

  --- Bildschirm-Deko: gruener Roentgen-Schimmer im Tunnel + blinkendes '!' vor Schnappern.
  function Z11.drawDecorScreen(now)
    if not gfx.rect_alpha then return end
    local pl = G.MP.localPlayer()
    if not pl then return end
    local sg = G.segs[segOf(pl.z)]
    if sg and sg.surf == "tunnel" then
      gfx.rect_alpha(0, 0, G.W or 640, G.H or 332, gfx.rgb(60, 220, 160), 34 + floor(sin(now * 9) * 6))
    end
    -- Pulsierendes Warn-Ausrufezeichen ueber aktiven/ladenden Schnappern
    if r3d.project and gfx.rect_outline and gfx.text then
      for _, sn in ipairs(Z11.snappers or {}) do
        if sn.phase == "warn" or sn.phase == "snap" then
          local sx, sy, sz = G.evalTrack3D(sn.z, sn.xNow or sn.xIdle)
          local vis, px, py, sc = r3d.project(sx, sy + (sn.h or 7.5) + 2.2, sz, true)
          if vis and sc > 2.5 and px > 12 and px < (G.W or 640) - 12 and py > 12 and py < (G.H or 332) - 12 then
            local wc = (sn.phase == "snap") and G.C.red or ((floor(now * 14) % 2 == 0) and G.C.gold or G.C.red)
            gfx.rect_outline(floor(px) - 8, floor(py) - 10, 16, 18, wc, G.C.white)
            gfx.text(floor(px) - 3, floor(py) - 5, "!", G.C.white, 1)
          end
        end
      end
    end
  end

  --- Minimap-Hintergrund: Raeume als Flaechen.
  function Z11.drawMinimapDecor()
    if not Z11.mapXf then return end
    local fill = gfx.rgb(40, 70, 64)
    for _, r in ipairs(ROOMS) do
      local ax, ay = Z11.mapXf(r[2] + 3, r[5] - 3)
      local bx, by = Z11.mapXf(r[4] - 3, r[3] + 3)
      gfx.rect(floor(ax), floor(ay), max(1, floor(bx - ax)), max(1, floor(by - ay)), fill)
    end
  end

  function G.buildVet3D()
    G.use3d = true
    G.roadTop, G.padTop = 0.55, 1.05
    G.SEG_LEN = 480
    G.NUM_SEGS = NUM_SEGS
    G.TRACK_LEN = G.NUM_SEGS * G.SEG_LEN
    if r3d.set_res then r3d.set_res(G.res3dMode) end
    r3d.clear()
    G.M3.applySun(G.TRACKS[G.trackIdx])
    if r3d.set_sky_pano then r3d.set_sky_pano(nil) end
    Z11.loadAssets()
    initColors()
    initTextures()
    R3H.props = {}

    local segs = buildSegments()
    G.segs = segs
    G.SEG_LEN = floor(Z11.lapLength / NUM_SEGS / WORLD_PER_Z + 0.5)
    G.TRACK_LEN = G.NUM_SEGS * G.SEG_LEN
    G.boxRespawn = {}
    G.vacuums = {}
    G.dynObs = {}
    setupFeatures(segs)
    if r3d.set_track_spline then r3d.set_track_spline(segs, G.SEG_LEN) end
    addRoutes()

    buildFloorsAndCeiling()
    buildWalls()
    buildFurniture(segs)
    buildCarriers(segs)
    buildScale(segs)
    buildSigns()
    buildCatDoor()
    buildTube()
    buildRoad(segs)
    paintRoutes(segs)
    buildProps(segs)
    -- Rasteranker (siehe Strecke 5): haelt Waende am Szenenrand mit aelteren Renderer-Staenden sichtbar
    r3d.add_tri(BX1 + 6, -30, BZ1 + 30, BX1 + 7, -30, BZ1 + 30, BX1 + 6, -30, BZ1 + 31, col.black, 1, 0)

    local sc = min(64 / (BX1 - BX0), 60 / (BZ1 - BZ0))
    local ox, oy = 556 + (68 - (BX1 - BX0) * sc) * 0.5, 75
    Z11.mapXf = function(wx, wz) return ox + (wx - BX0) * sc, oy - (wz - BZ0) * sc end
    local mapPts = {}
    G.mapPts = mapPts
    for i = 1, NUM_SEGS do
      local x, y = Z11.mapXf(segs[i].wx, segs[i].wz)
      mapPts[i] = { x = x, y = y }
    end
    if r3d.set_fog then r3d.set_fog(110.0, 0.30, 220) end
    if r3d.finalize then r3d.finalize() end
    Z11.resetRuntime()
  end

  ---------------------------------------------------------------------------
  -- 7. Test-Hilfen: Grundriss-Ausgabe und Abstandspruefung (nur fuer Tests, z. B. autotest)
  ---------------------------------------------------------------------------
  local KART_HALF = 2.2      -- halbe Kartbreite
  local CAM_BACK = 9.8       -- Kamera-Abstand hinter dem Kart (render/renderer3d.lua)
  local CAM_CLEAR = 1.2      -- Mindestabstand der Kamera zu einer Wand (Nahebene 0,85)
  local SPR_MAX_SCALE = 6.0  -- Tab5; Skalierungsgrenze des Renderers fuer Billboards
  local SCREEN_TAN = 320 / 268   -- halbe Bildbreite / Brennweite (seitlich ausserhalb des Bildes)

  --- Schnitt zweier Strecken in der Ebene (p1-p2 mit p3-p4).
  local function segCross(ax, az, bx, bz, cx, cz, dx, dz)
    local function orient(px, pz, qx, qz, rx, rz) return (qx - px) * (rz - pz) - (qz - pz) * (rx - px) end
    local o1, o2 = orient(ax, az, bx, bz, cx, cz), orient(ax, az, bx, bz, dx, dz)
    local o3, o4 = orient(cx, cz, dx, dz, ax, az), orient(cx, cz, dx, dz, bx, bz)
    return (o1 * o2 < 0) and (o3 * o4 < 0)
  end

  --- Wandstuecke als Strecken in der Ebene (Durchgaenge ausgespart, Zargen eingerechnet).
  local function wallLines()
    local lines = {}
    for _, w in ipairs(WALLS) do
      local axis, pos, a0, a1, opens = w[1], w[2], w[3], w[4], w[5]
      local cuts = { { a0, a1 } }
      for _, o in ipairs(opens) do
        local nxt = {}
        for _, c in ipairs(cuts) do
          if o[2] <= c[1] or o[1] >= c[2] then nxt[#nxt + 1] = c
          else
            if o[1] + 2.4 > c[1] then nxt[#nxt + 1] = { c[1], o[1] + 2.4 } end
            if o[2] - 2.4 < c[2] then nxt[#nxt + 1] = { o[2] - 2.4, c[2] } end
          end
        end
        cuts = nxt
      end
      for _, c in ipairs(cuts) do
        for _, off in ipairs({ -WALL_T, WALL_T }) do
          if axis == "x" then lines[#lines + 1] = { pos + off, c[1], pos + off, c[2] }
          else lines[#lines + 1] = { c[1], pos + off, c[2], pos + off } end
        end
      end
    end
    return lines
  end

  --- Gibt Grundriss und Route aus und prueft Abstaende. Ausgabe-Zeilen:
  ---   [PLAN] W x0 z0 x1 z1 | S x0 z0 x1 z1 yTop name | R i x y z hw surf zone wallL | B x z h key pngH
  ---   [CHECK] ... (Verstoesse) und [CHECK] OK n
  function Z11.debugPlan()
    local segs = G.segs
    local lines = wallLines()
    for _, l in ipairs(lines) do print(string.format("[PLAN] W %.1f %.1f %.1f %.1f", l[1], l[2], l[3], l[4])) end
    for _, s in ipairs(SOLIDS) do
      print(string.format("[PLAN] S %.1f %.1f %.1f %.1f %.1f %s", s[1], s[2], s[3], s[4], s[5], s[6]))
    end
    for i, s in ipairs(segs) do
      print(string.format("[PLAN] R %d %.2f %.2f %.2f %.2f %s %d %s", i, s.wx, s.wy, s.wz, s.hw, s.surf, s.zone,
                          tostring(s.wallL)))
    end
    print(string.format("[PLAN] LEN %.1f SEG_LEN %d", Z11.lapLength or 0, G.SEG_LEN))
    local tags = {}
    for tag in pairs(CP_TAGS) do tags[#tags + 1] = tag .. "=" .. segAtTag(tag) end
    table.sort(tags)
    print("[PLAN] TAGS " .. table.concat(tags, " "))
    local bad = 0
    local function report(fmt, ...)
      bad = bad + 1
      if bad <= 60 then print("[CHECK] " .. string.format(fmt, ...)) end
    end
    local function hitsWall(ax, az, bx, bz)
      for _, l in ipairs(lines) do
        if segCross(ax, az, bx, bz, l[1], l[2], l[3], l[4]) then return true end
      end
      return false
    end
    local function inSolid(x, z, y)
      for _, s in ipairs(SOLIDS) do
        if x > s[1] and x < s[3] and z > s[2] and z < s[4] and y < s[5] - 0.2 and y + 4 > (s[7] or 0) then
          return s[6]
        end
      end
      return nil
    end
    -- Kamera-Spur: Punkt CAM_BACK Einheiten hinter dem Segment entlang der Strecke
    local function backPoint(i, lane)
      local d, j = 0.0, i
      while d < CAM_BACK do
        local p = ((j - 2) % NUM_SEGS) + 1
        d = d + sqrt((segs[j].wx - segs[p].wx) ^ 2 + (segs[j].wz - segs[p].wz) ^ 2)
        j = p
      end
      local s = segs[j]
      return s.wx + s.rx * s.hw * lane, s.wz + s.rz * s.hw * lane
    end
    for i, s in ipairs(segs) do
      if not s.gap then
        local reach = (s.wallL or 1.78)
        for _, sgn in ipairs({ -1, 1 }) do
          local off = s.hw * reach + KART_HALF
          local ex, ez = s.wx + s.rx * off * sgn, s.wz + s.rz * off * sgn
          if hitsWall(s.wx, s.wz, ex, ez) then report("seg %d (%s) Fahrbahn %s schneidet Wand", i, s.surf, sgn < 0 and "links" or "rechts") end
          local so = inSolid(ex, ez, s.wy)
          if so then report("seg %d (%s) Fahrbahn %s in Moebel %s", i, s.surf, sgn < 0 and "links" or "rechts", so) end
          -- Kamera hinter einem Kart am Bahnrand
          local lane = sgn * (s.wallL or 1.2) * 0.9
          local kx, kz = s.wx + s.rx * s.hw * lane, s.wz + s.rz * s.hw * lane
          local cx, cz = backPoint(i, lane)
          if hitsWall(kx, kz, cx, cz) then report("seg %d (%s) Kamera %s hinter Wand", i, s.surf, sgn < 0 and "links" or "rechts") end
          for _, l in ipairs(lines) do
            -- Abstand Kamera zu Wandlinie (Achsen-parallel)
            local dd
            if l[1] == l[3] then
              if cz >= min(l[2], l[4]) and cz <= max(l[2], l[4]) then dd = abs(cx - l[1]) end
            else
              if cx >= min(l[1], l[3]) and cx <= max(l[1], l[3]) then dd = abs(cz - l[2]) end
            end
            if dd and dd < CAM_CLEAR then report("seg %d Kamera %.1f an Wand", i, dd) break end
          end
        end
      end
    end
    -- Billboards: Aufloesung reicht, bis das Bild seitlich aus dem Bildschirm laeuft
    for _, b in ipairs(BILLBOARDS) do
      local img = R3H.spr[b[5]]
      local _, ph = 0, 0
      if img and gfx.sprite_size then _, ph = gfx.sprite_size(img) end
      local dMin = math.huge
      for _, s in ipairs(segs) do
        local d = sqrt((b[1] - s.wx) ^ 2 + (b[3] - s.wz) ^ 2)
        if d < dMin then dMin = d end
      end
      -- Das Bild verlaesst den Bildschirm seitlich (Abstand zur Bahnmitte minus Kart-Querlage) oder
      -- nach oben (Unterkante ueber der Kamera); bis dahin darf es nicht zu stark vergroessert werden.
      local vzExit = max(max(1.0, dMin - 8.5) / SCREEN_TAN, (b[2] - 7.0) / 0.45, 1.0)
      local need = b[4] * 268 / (SPR_MAX_SCALE * vzExit)
      print(string.format("[PLAN] B %.1f %.1f %.1f %s %d %d", b[1], b[3], b[4], b[5], ph or 0, floor(need)))
      if (ph or 0) > 0 and ph < need then report("Billboard %s zu grob: %d px, braucht %d", b[5], ph, floor(need)) end
    end
    print(string.format("[CHECK] %s %d", (bad == 0) and "OK" or "FEHLER", bad))
  end
end
