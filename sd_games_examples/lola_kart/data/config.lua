return function(G)
  -- Voreinstellung Pipelining auf dem Tab5 (1 = an), festgelegt nach Messung am Geraet.
  -- Im Menue umschaltbar; die Wahl wird unter "pipe" gespeichert.
  G.PIPE_DEFAULT = 1
  G.APP_VERSION = "3.0"

  -- laps: empfohlene Runden je Tempostufe (50/100/150cc), Ziel etwa 2 bis 5 Minuten.
  -- Strecken 9 bis 12 setzen ihre Werte selbst, weil dort in bestimmten Runden etwas passiert.
  G.TRACKS = {
    {
      id = 1, name = "Pfoten-Ring", laps = { 5, 6, 7 }, short = "Ring", gantry = "PFOTEN-RING",
      boostTxt = "MILCH-TURBO!!", startTxt = "Pfoten ans Lenkrad!",
      stallTxt = "Zurueck auf die Strecke!", puddleTxt = "Baaah! Nasse Pfoten!",
      bgFile = "sprites/bg_track1.png",
    },
    {
      id = 2, name = "Garten-Rallye", laps = { 5, 6, 7 }, short = "Garten", gantry = "GARTEN-RALLYE",
      boostTxt = "KATZENMINZE-TURBO!!", startTxt = "Achtung, nasses Gras!",
      stallTxt = "Nasses Gras! Hochheben!", puddleTxt = "Baaah! Nasse Pfoten!",
      bgFile = "sprites/bg_track2.png",
    },
    {
      id = 3, name = "Wohnzimmer-Drift", laps = { 5, 6, 7 }, short = "Wohnz.", gantry = "WOHNZIMMER-DRIFT",
      boostTxt = "VINYL-BEAT & SCHNURR-TURBO!", startTxt = "Vorsicht, Saugroboter!",
      stallTxt = "Im Teppich verheddert!", puddleTxt = "Huch! Verschuettete Milch!",
      bgFile = "sprites/bg_track3.png",
    },
    {
      id = 4, name = "Mondschein-Daecher", laps = { 5, 6, 7 }, short = "Mond", gantry = "MONDSCHEIN-DAECHER",
      boostTxt = "STERNENSTAUB-TURBO!!", startTxt = "Ab ueber die Daecher!",
      stallTxt = "Vorsicht, Dachrinne!", puddleTxt = "Uii, kalter Nachttau!",
      bgFile = "sprites/bg_track4.png",
    },
    {
      id = 5, name = "Wohnzimmer-Zoomies", laps = { 2, 3, 3 }, short = "Zoomies", gantry = "WOHNZIMMER-ZOOMIES",
      boostTxt = "ZOOMIES-TURBO!!", startTxt = "Ab durchs ganze Wohnzimmer!",
      stallTxt = "Unterm Moebel verheddert!", puddleTxt = "Huch! Umgekipptes Wasserglas!",
      bgFile = "sprites/bg_track5.png",
    },
    {
      id = 6, name = "Lolas grosser Ausflug", laps = { 2, 3, 3 }, short = "Ausflug", gantry = "LOLAS GROSSER AUSFLUG",
      boostTxt = "BALKON-TURBO!!", startTxt = "Ab ueber die Katzenleiter!",
      stallTxt = "In der Hecke verheddert!", puddleTxt = "Platsch! Nass geworden!",
      bgFile = "sprites/bg_track5.png",
      drawDecorScreen = function(now) G.K6.drawDecorScreen(now) end,
    },
    {
      id = 7, name = "Katzen-Supermarkt", laps = { 2, 3, 3 }, short = "Markt", gantry = "LACHS-RAUBZUG",
      boostTxt = "LACHS-EXPRESS-TURBO!!", startTxt = "Rein in die Lachs-Allee!",
      stallTxt = "Zwischen den Regalen verheddert!", puddleTxt = "Platsch! Milch verschuettet!",
      bgFile = "sprites/bg_track5.png",
      update = function(dt, now) G.K7.update(dt, now) end,
      drawDecorScreen = function(now) G.K7.drawDecorScreen(now) end,
    },
  }

  G.CUSTOM_GP_DEFAULT = { 5, 8, 9, 10 }

  G.LANG = "de"
  G.CEREMONY_I18N = {
    de = {
      catShort      = { lola = "LOLA", snuggles = "SNUGGLES", orange = "ORANGER" },
      catDefault    = "KATZE",
      catForeverFmt = "%s\nFOREVER!",
      cheerPool     = {
        "MIAU!", "SUPER!", "HURRA!", "PURR-\nFEKT!",
        "SCHNURR!", "LECKERLI!", "MIAU-\nPOWER!", "KATZEN-\nPOWER!",
      },
      booShort      = {
        "SCHIEBUNG!", "BUUUH!", "FAUCH!!", "BETRUG!",
        "UNFAIR!", "REVANCHE!", "SKANDAL!",
      },
      booLong       = {
        "GASPEDAL\nMANIPULIERT!",
        "RENNLEITUNG\nBESTOCHEN!",
        "DOPING MIT\nLECKERLIS!",
        "ZU WENIG\nKATZENMINZE!",
        "HUNDE-LOBBY\nAM WERK!",
        "SAUGROBOTER\nWAR SCHULD!",
        "SONNE HAT\nGEBLENDET!",
        "WIR WOLLTEN\nEH SCHLAFEN!",
        "TURBO WAR\nILLEGAL!",
        "REIFEN\nGEZINKT!",
        "PFOTEN\nWAREN KALT!",
      },
      cheerSub      = "Katzen-Tribuene jubelt!",
      booSub        = "BUUUH! Keine Katze auf dem Podium!",
      duckEnvy      = "hmm...",
      medalGold     = "GOLD",
      medalSilver   = "SILBER",
      medalBronze   = "BRONZE",
    },
    en = {
      catShort      = { lola = "LOLA", snuggles = "SNUGGLES", orange = "GINGER" },
      catDefault    = "KITTY",
      catForeverFmt = "%s\nFOREVER!",
      cheerPool     = {
        "MEOW!", "AWESOME!", "HOORAY!", "PURR-\nFECT!",
        "PURRR!", "TREATS!", "MEOW-\nPOWER!", "KITTY-\nPOWER!",
      },
      booShort      = {
        "RIGGED!", "BOOOO!", "HISSS!!", "CHEAT!",
        "UNFAIR!", "REMATCH!", "SCANDAL!",
      },
      booLong       = {
        "GAS PEDAL\nTAMPERED!",
        "STEWARDS\nBRIBED!",
        "TREATS\nDOPING!",
        "NOT ENOUGH\nCATNIP!",
        "DOG LOBBY\nAT WORK!",
        "ROBO-VAC\nTO BLAME!",
        "SUN IN\nOUR EYES!",
        "WE WANTED\nTO NAP!",
        "ILLEGAL\nTURBO!",
        "RIGGED\nTIRES!",
        "COLD\nPAWS!",
      },
      cheerSub      = "Cat grandstand cheers!",
      booSub        = "BOOO! No cat on the podium!",
      duckEnvy      = "hmph...",
      medalGold     = "GOLD",
      medalSilver   = "SILVER",
      medalBronze   = "BRONZE",
    },
  }

  function G.ceremonyI18n()
    return G.CEREMONY_I18N[G.LANG or "de"] or G.CEREMONY_I18N.de
  end

  G.GP_CUPS = {
    { id = "retro",   name = "Retro-Cup",       short = "Retro",     tag = "4x 2D Klassiker",          tracks = { 1, 2, 3, 4 } },
    { id = "alltag",  name = "Abenteuer-Cup",   short = "Abenteuer", tag = "6x 3D Zuhause, Burg, Tempel", tracks = { 5, 6, 7, 11, 13, 14 } },
    { id = "spezial", name = "Traum-Cup",       short = "Traum",     tag = "6x 3D Winter, GP, Traum, Strand, Bad, Miaukyo", tracks = { 8, 9, 10, 12, 15, 16 } },
    { id = "all",     name = "Alle Grand Prix", short = "Alle Cups", tag = "Alle 16 Rennen!",          isAll = true, tracks = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 } },
    { id = "custom",  name = "Eigener Cup",     short = "Eigener",   tag = "Frei zusammenstellbar",   isCustom = true, tracks = { 5, 8, 9, 10 } },
  }

  G.SPEED_TIERS = {
    { name = "1: Gemuetlich", short = "50cc",  maxSpd = 1930, accel = 600,  curvePush = 0.58, aiSkills = {0.96, 0.97, 0.98, 0.99, 1.00}, kmhScale = 0.052, yarnSpd = 4400 },
    { name = "2: Flott",      short = "100cc", maxSpd = 2780, accel = 855,  curvePush = 0.64, aiSkills = {0.96, 0.97, 0.98, 0.99, 1.00}, kmhScale = 0.056, yarnSpd = 6100 },
    { name = "3: Turbo",      short = "150cc", maxSpd = 3710, accel = 1130, curvePush = 0.70, aiSkills = {0.96, 0.97, 0.98, 0.99, 1.00}, kmhScale = 0.059, yarnSpd = 8200 },
  }

  -- driftTurbo: Chance, einen sauber zu Ende gefahrenen Drift in einen Mini-Turbo zu verwandeln.
  -- draftGain: wie schnell sich die KI im Windschatten auflaedt (1 = wie der Spieler, 0 = gar nicht).
  G.AI_DIFFS = {
    { id = "easy",   name = "KI: Leicht", short = "Leicht", spdMul = 0.92, dodgeMul = 0.55, boostMul = 0.35, driftChance = 0.20, driftTurbo = 0.10, draftGain = 0.00, itemChance = 0.35 },
    { id = "normal", name = "KI: Normal", short = "Normal", spdMul = 1.00, dodgeMul = 0.82, boostMul = 0.65, driftChance = 0.60, driftTurbo = 0.45, draftGain = 0.50, itemChance = 0.65 },
    { id = "pro",    name = "KI: Profi",  short = "Profi",  spdMul = 1.00, dodgeMul = 0.96, boostMul = 0.95, driftChance = 0.92, driftTurbo = 0.95, draftGain = 1.00, itemChance = 0.92 },
  }

  -- exhaust: Muendung(en) des Auspuffs je Ansicht als { x, y [, x, y] } in Sprite-Pixeln, gemessen ab
  -- der unteren Mitte des Kart-Sprites (y nach oben). Gespiegelte Ansichten spiegeln auch die Punkte.
  -- Von vorn (front, front_turn) ist der Auspuff verdeckt und fehlt deshalb.
  -- pts: Punkte fuer Tempo, Antritt, Drift, Gelaende, zusammen immer 0 (Wirkung eines Punkts: core/mods.lua).
  -- steer: wie willig das Kart einlenkt (3 = normal), weight: Gewicht beim Rempeln.
  G.KARTS = {
    { id = "classic", name = "Klassik-Flitzer", tag = "Ausgewogener Allrounder",   pts = { 0, 0, 0, 0 }, steer = 3, weight = 1.00, soundBank = 1, exhaust = { mode = "twin",
      rear = { -16, 13, 16, 13 }, soft = { -27, 14, 1, 12 }, turn = { -37, 21, -16, 19 }, drift = { -45, 27, -41, 20 }, side = { -49, 24 } } },
    { id = "zoomie",  name = "Zoomie-GT",       tag = "Schnell auf der Geraden",  pts = { 3, -1, -1, -1 }, steer = 3, weight = 0.95, soundBank = 2, exhaust = { mode = "twin",
      rear = { -16, 12, 16, 12 }, soft = { -28, 14, 1, 11 }, turn = { -37, 19, -18, 16 }, drift = { -45, 24, -32, 19 }, side = { -50, 21 } } },
    { id = "karton",  name = "Karton-Racer",    tag = "Blitz-Start, oben zahm", pts = { -3, 3, 1, -1 }, steer = 4, weight = 0.70, soundBank = 3, exhaust = { mode = "single",
      rear = { -15, 16 }, soft = { -25, 19 }, turn = { -35, 23 }, drift = { -45, 30 }, side = { -50, 30 } } },
    { id = "buggy",   name = "Kratzbaum-Buggy", tag = "Schwer, im Gelaende zuhause",   pts = { -1, -2, 0, 3 }, steer = 4, weight = 1.25, soundBank = 4, exhaust = { mode = "twin",
      rear = { -12, 19, 11, 19 }, soft = { -22, 21, -2, 19 }, turn = { -34, 26, -17, 25 }, drift = { -42, 31, -30, 27 }, side = { -50, 32 } } },
    { id = "gokart",  name = "Turbo-Gokart",    tag = "Pures Rennkart-Feeling",    pts = { 1, 1, 1, -3 }, steer = 4, weight = 0.90, soundBank = 5, exhaust = { mode = "twin",
      rear = { -17, 34, 17, 34 }, soft = { -34, 42, -6, 37 }, turn = { -39, 44, -15, 38 }, drift = { -43, 49, -25, 41 }, side = { -49, 53, -49, 43 } } },
    { id = "cart",    name = "Lachs-Wagen",     tag = "Supermarkt-Sprinter!",      pts = { -2, 3, -1, 0 }, steer = 3, weight = 1.20, soundBank = 6, exhaust = { mode = "twin",
      rear = { -19, 12, 19, 12 }, soft = { -32, 20, 3, 17 }, turn = { -32, 22, -3, 17 }, drift = { -38, 30, -17, 20 }, side = { -39, 29 } } },
    { id = "sauger",  name = "Saug-Jet",        tag = "Drift- & Kurven-Koenig",    pts = { -1, 0, 3, -2 }, steer = 5, weight = 0.85, soundBank = 7, exhaust = { mode = "twin_jet",
      rear = { -14, 33, 14, 33 }, soft = { -38, 41, -18, 34 }, turn = { -42, 43, -22, 35 }, drift = { -48, 50, -36, 40 }, side = { -47, 59, -51, 48 } } },
    { id = "sled",    name = "Kufen-Express",   tag = "Robust und schnell, driftet ungern",   pts = { 1, -2, -2, 3 }, steer = 4, weight = 1.15, soundBank = 8, exhaust = { mode = "single", rise = true,
      rear = { -24, 70 }, soft = { -43, 73 }, turn = { -46, 73 }, drift = { -48, 74 }, side = { -50, 67 } } },
    { id = "rocket",  name = "Traum-Rakete",    tag = "Schnell, aber zart besaitet",pts = { 3, 1, -1, -3 }, steer = 4, weight = 1.05, soundBank = 9, exhaust = { mode = "center_jet",
      rear = { 0, 19 }, soft = { -31, 29 }, turn = { -35, 31 }, drift = { -42, 37 }, side = { -51, 44 } } },
    -- Das Kart der Ente: quakt statt zu knallen (core/quack.lua), Seifenblasen statt Rauch (bubbles)
    { id = "tub",     name = "Kaiserwanne",     tag = "Goldene Wanne mit Quak-Auspuff", pts = { -1, 0, 2, -1 }, steer = 4, weight = 1.10, soundBank = 10, bubbles = true,
      exhaust = { mode = "twin",
      rear = { -14, 31, 14, 31 }, soft = { -29, 36, -3, 33 }, turn = { -43, 41, -21, 36 }, drift = { -51, 46, -37, 40 }, side = { -52, 52, -52, 44 } } },
    -- Speedboot auf Raedern mit Haifischgrinsen, blubbert statt zu rauchen (tools/build_speedboat_sprites.py)
    { id = "boat",    name = "Moewenschreck",   tag = "Speedboot mit Biss",        pts = { 3, -2, -3, 2 }, steer = 2, weight = 1.15, soundBank = 11, bubbles = true,
      exhaust = { mode = "twin",
      rear = { -18, 24, 18, 24 }, soft = { -32, 29, 3, 26 }, turn = { -44, 35, -15, 28 }, drift = { -50, 40, -31, 31 }, side = { -48, 45, -48, 35 } } },
  }

  G.KART_COLORS = {
    { name = "Kirschrot",    rgb = {225, 29, 72}  },
    { name = "Lola-Pink",    rgb = {236, 72, 153} },
    { name = "Ozeanblau",    rgb = {24, 144, 245} },
    { name = "Smaragd",      rgb = {28, 185, 84}  },
    { name = "Sonnengelb",   rgb = {245, 198, 22} },
    { name = "Tuerkis",      rgb = {20, 196, 196} },
    { name = "Lavendel",     rgb = {155, 89, 246} },
    { name = "Perlweiss",    rgb = {232, 238, 246}},
    { name = "Nachtschwarz", rgb = {46, 54, 72}   },
    { name = "Eisblau",      rgb = {104, 212, 255}},
    { name = "Tiger-Orange", rgb = {249, 115, 22} },
    { name = "Rosagold",     rgb = {242, 156, 168}},
    { name = "Gold-Chrom",   rgb = {250, 196, 36} },
    { name = "Sternenstaub", rgb = {196, 92, 255}, animated = true },
  }

  G.EFFECT_SKINS = {
    { id = "std",     name = "Standard" },
    { id = "stars",   name = "Sternenstaub" },
    { id = "snow",    name = "Schneeflocken" },
    { id = "rainbow", name = "Regenbogen" },
    { id = "hearts",  name = "Herz & Pfote" },
  }

  G.GLIDER_SKINS = {
    { id = "cat",   name = "Katzen-Gleiter",   sprFile = "glider_cat.png" },
    { id = "cloud", name = "Traum-Wolke",      sprFile = "glider_cloud.png" },
    { id = "xmas",  name = "Weihnachts-Segel", sprFile = "glider_xmas.png" },
    { id = "pizza", name = "Pizzakarton",      sprFile = "glider_pizza.png" },
    { id = "gold",  name = "Gold-Fluegel",     sprFile = "glider_gold.png" },
  }

  G.Z5_NAMES = {
    "TEPPICH-START", "UNTERM ESSTISCH", "KRATZBAUM-ECKE", "SOFA-UNTERWELT",
    "HOLZBRETT-RAMPE", "ESSTISCH-SKYWAY", "KRATZBAUM-GIPFEL", "ROTES L-SOFA",
  }
  G.Z5_CALLOUTS = {
    [2] = "AB UNTER DEN ESSTISCH!",
    [3] = "SCHARF UM DEN KRATZBAUM!",
    [4] = "TUNNEL UNTERM ROTEN SOFA!",
    [5] = "HOCH AUF DEN ESSTISCH!",
    [6] = "UEBER DEN ESSTISCH! VORSICHT, WASSERGLAS!",
    [7] = "KATZENSPRUNG AUF DEN KRATZBAUM!",
    [8] = "SOFA, FENSTER & KISSEN-RUTSCHE!",
  }

  G.Z6_NAMES = {
    "BALKON", "KATZENLEITER", "WOHNANLAGE", "SPIELPLATZ",
    "FLUSS-SPRUNG", "FLUSSBRUECKE", "DUPLEX-GARAGE", "BALKON-SPRUNG",
  }
  G.Z6_CALLOUTS = {
    [2] = "KATZENLEITER! GLEITER AUF!",
    [3] = "DURCHS GRUENSTUECK!",
    [4] = "UM HOLZBURG & SANDKASTEN!",
    [5] = "MEGA-SPRUNG UEBER DEN FLUSS!",
    [6] = "UEBER DIE FLUSSBRUECKE!",
    [7] = "AB IN DIE DUPLEX-TIEFGARAGE!",
    [8] = "2. MEGA-SPRUNG AUF DEN BALKON!",
  }

  G.Z7_NAMES = {
    "KASSEN-START", "SNACK-KURVEN", "LACHS-ALLEE", "MILCH-KUEHLZONE",
    "KARTON-RAMPE", "HOCHLAGER-DECK", "FISCH-SPRUNG", "KASSEN-SCHIKANE",
  }
  G.Z7_CALLOUTS = {
    [2] = "SLALOM UM DIE EINKAUFSWAGEN!",
    [3] = "LACHS-ALLEE! BOOSTER JAGEN!",
    [4] = "EISGLATTE MILCH-KUEHLZONE!",
    [5] = "HOCH DIE KARTON-RAMPE!",
    [6] = "UEBER DEN DOSEN-TURM IM HOCHLAGER!",
    [7] = "MEGA-SPRUNG UEBER DIE FISCHTHEKE!",
    [8] = "SCHIKANE AN DEN KASSENBAENDERN!",
  }

  function G.initColors()
    local C = G.C
    C.black    = gfx.rgb(12, 18, 30)
    C.panel    = gfx.rgb(18, 28, 46)
    C.card     = gfx.rgb(34, 48, 72)
    C.cardSel  = gfx.rgb(66, 40, 18)
    C.border   = gfx.rgb(112, 134, 168)
    C.orange   = gfx.rgb(249, 115, 22)
    C.amber    = gfx.rgb(250, 204, 21)
    C.white    = gfx.rgb(255, 255, 255)
    C.muted    = gfx.rgb(168, 182, 204)
    C.green    = gfx.rgb(34, 197, 94)
    C.greenDk  = gfx.rgb(22, 163, 74)
    C.teal     = gfx.rgb(20, 184, 166)

    C.t1GrassA = gfx.rgb(44, 182, 76);  C.t1GrassB = gfx.rgb(34, 158, 62)
    C.t1CurbA  = gfx.rgb(239, 68, 68);  C.t1CurbB  = gfx.rgb(248, 250, 252)
    C.t1RoadA  = gfx.rgb(68, 78, 96);   C.t1RoadB  = gfx.rgb(58, 67, 84)
    C.t1Line   = gfx.rgb(226, 232, 240);C.t1Pad    = gfx.rgb(249, 115, 22)

    C.t2GrassA = gfx.rgb(54, 188, 78);  C.t2GrassB = gfx.rgb(42, 164, 66)
    C.t2CurbA  = gfx.rgb(217, 119, 6);  C.t2CurbB  = gfx.rgb(254, 243, 199)
    C.t2RoadA  = gfx.rgb(162, 118, 76); C.t2RoadB  = gfx.rgb(144, 102, 64)
    C.t2Line   = gfx.rgb(245, 214, 168);C.t2Pad    = gfx.rgb(250, 204, 21)
    C.woodArch = gfx.rgb(146, 86, 40)

    C.t3GrassA = gfx.rgb(176, 226, 204);C.t3GrassB = gfx.rgb(156, 210, 188)
    C.t3CurbA  = gfx.rgb(20, 184, 166); C.t3CurbB  = gfx.rgb(254, 243, 199)
    C.t3RoadA  = gfx.rgb(206, 148, 86); C.t3RoadB  = gfx.rgb(188, 132, 74)
    C.t3Line   = gfx.rgb(255, 246, 226);C.t3Pad    = gfx.rgb(249, 115, 22)
    C.t3Arch   = gfx.rgb(214, 112, 92)

    C.t4GrassA = gfx.rgb(38, 34, 86);   C.t4GrassB = gfx.rgb(30, 26, 72)
    C.t4CurbA  = gfx.rgb(245, 158, 11); C.t4CurbB  = gfx.rgb(74, 86, 138)
    C.t4RoadA  = gfx.rgb(86, 98, 134);  C.t4RoadB  = gfx.rgb(72, 84, 118)
    C.t4Line   = gfx.rgb(253, 230, 138);C.t4Pad    = gfx.rgb(250, 204, 21)
    C.t4Arch   = gfx.rgb(55, 48, 120)

    C.z5TunSofaBg  = gfx.rgb(138, 22, 26); C.z5TunSofaRim = gfx.rgb(248, 113, 113)
    C.z5TunTvBg    = gfx.rgb(220, 228, 238); C.z5TunTvRim = gfx.rgb(34, 211, 238)
    C.rampGold = gfx.rgb(251, 146, 60)
    -- Klare optische Trennung: Pfuetze = sattes Tiefblau mit Schaum, Boost = leuchtendes Orange-Gold!
    C.puddle   = gfx.rgb(24, 110, 224)
    C.milkPud  = gfx.rgb(30, 126, 236)
    C.boostOrg = gfx.rgb(249, 115, 22)
    C.silver   = gfx.rgb(203, 213, 225)
    C.silverDk = gfx.rgb(100, 116, 139)
    C.bronze   = gfx.rgb(217, 119, 6)
    C.bronzeDk = gfx.rgb(120, 53, 15)
    C.red      = gfx.rgb(239, 68, 68)
    C.blue     = gfx.rgb(56, 189, 248)
    C.pink     = gfx.rgb(236, 72, 153)
    C.gold     = gfx.rgb(250, 204, 21)
    C.goldDk   = gfx.rgb(154, 96, 14)
    C.padCyan  = gfx.rgb(34, 211, 238)
    C.kibble   = gfx.rgb(146, 64, 14)
    C.pole     = gfx.rgb(226, 232, 240)
    C.padDark  = gfx.rgb(15, 23, 42)
    C.shadow   = gfx.rgb(28, 34, 44)
    C.purple   = gfx.rgb(126, 34, 206)
    C.violet   = gfx.rgb(168, 85, 247)      -- schwere Abkuerzungen (3 Pfoten, ROUTES.PAW_COL)
    C.puff     = gfx.rgb(236, 242, 248)
    C.skyTop6  = gfx.rgb(22, 118, 222)
    C.lawnBot6 = gfx.rgb(74, 136, 56)
    C.smCeilTop= gfx.rgb(228, 234, 240)
    C.smFlrBot = gfx.rgb(198, 208, 222)

    for _, d in ipairs(G.DRIVERS) do d.c565 = gfx.rgb(d.col[1], d.col[2], d.col[3]) end
    for _, kc in ipairs(G.KART_COLORS) do kc.c565 = gfx.rgb(kc.rgb[1], kc.rgb[2], kc.rgb[3]) end
  end
end
