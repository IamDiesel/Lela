-- ============================================================================
-- Lola-Kart 3D (SD-Karte / Lua 5.4 Direct-PPA)
-- 6 Strecken · Lola-Cup Grand Prix & Siegerehrung · 9 Fahrer · 3 Tempostufen
-- ============================================================================

local W, H = 640, 332
local NUM_SEGS = 400
local SEG_LEN = 135
local TRACK_LEN = NUM_SEGS * SEG_LEN
local TOTAL_LAPS = 3
local DRAW_DIST = 44
local CAM_H = 260
local FOV = 285
local ROAD_HALF_W = 330
local CAM_BACK = 485
local KART_SCALE = 1.15
local LANES = { -0.55, 0.0, 0.55 }
local GP_POINTS = { 10, 8, 6, 4, 2, 1 }

-- 4 Strecken-Themen
local TRACKS = {
  {
    id = 1,
    name = "Pfoten-Ring",
    short = "Ring",
    gantry = "PFOTEN-RING",
    boostTxt = "MILCH-TURBO!!",
    startTxt = "Pfoten ans Lenkrad!",
    stallTxt = "Zurueck auf die Strecke!",
    puddleTxt = "Baaah! Nasse Pfoten!",
    bgFile = "sprites/bg_track1.png",
  },
  {
    id = 2,
    name = "Garten-Rallye",
    short = "Garten",
    gantry = "GARTEN-RALLYE",
    boostTxt = "KATZENMINZE-TURBO!!",
    startTxt = "Achtung, nasses Gras!",
    stallTxt = "Nasses Gras! Hochheben!",
    puddleTxt = "Baaah! Nasse Pfoten!",
    bgFile = "sprites/bg_track2.png",
  },
  {
    id = 3,
    name = "Wohnzimmer-Drift",
    short = "Wohnz.",
    gantry = "WOHNZIMMER-DRIFT",
    boostTxt = "VINYL-BEAT & SCHNURR-TURBO!",
    startTxt = "Vorsicht, Saugroboter!",
    stallTxt = "Im Teppich verheddert!",
    puddleTxt = "Huch! Verschuettete Milch!",
    bgFile = "sprites/bg_track3.png",
  },
  {
    id = 4,
    name = "Mondschein-Daecher",
    short = "Mond",
    gantry = "MONDSCHEIN-DAECHER",
    boostTxt = "STERNENSTAUB-TURBO!!",
    startTxt = "Ab ueber die Daecher!",
    stallTxt = "Vorsicht, Dachrinne!",
    puddleTxt = "Uii, kalter Nachttau!",
    bgFile = "sprites/bg_track4.png",
  },
  {
    id = 5,
    name = "Wohnzimmer-Zoomies",
    short = "Zoomies",
    gantry = "WOHNZIMMER-ZOOMIES",
    boostTxt = "ZOOMIES-TURBO!!",
    startTxt = "Ab durchs ganze Wohnzimmer!",
    stallTxt = "Unterm Moebel verheddert!",
    puddleTxt = "Huch! Umgekipptes Wasserglas!",
    bgFile = "sprites/bg_track5.png",
  },
  {
    id = 6,
    name = "Lolas grosser Ausflug",
    short = "Ausflug",
    gantry = "LOLAS GROSSER AUSFLUG",
    boostTxt = "BALKON-TURBO!!",
    startTxt = "Ab ueber die Katzenleiter!",
    stallTxt = "In der Hecke verheddert!",
    puddleTxt = "Platsch! Nass geworden!",
    bgFile = "sprites/bg_track5.png",
  },
}

-- 3 Tempostufen: 1 = Gemuetlich (Standard), 2 = Flott, 3 = Turbo (ehrlich ohne Rubberbanding)
local SPEED_TIERS = {
  { name = "1: Gemuetlich", short = "50cc",  maxSpd = 1650, accel = 980,  curvePush = 0.58, aiSkills = {0.72, 0.78, 0.83, 0.88, 0.93}, kmhScale = 0.036 },
  { name = "2: Flott",      short = "100cc", maxSpd = 2350, accel = 1350, curvePush = 0.64, aiSkills = {0.80, 0.85, 0.90, 0.95, 0.99}, kmhScale = 0.038 },
  { name = "3: Turbo",      short = "150cc", maxSpd = 3150, accel = 1780, curvePush = 0.70, aiSkills = {0.86, 0.91, 0.95, 0.99, 1.03}, kmhScale = 0.039 },
}

local DRIVERS = {
  { id = "lola",     name = "Lola",          drvFile = "sprites/drv_lola.png",     drvTurnFile = "sprites/drv_lola_turn.png",     podiumFile = "sprites/podium_lola.png",     col = {236, 72, 153}, defKart = 2, defCol = 2 },
  { id = "snuggles", name = "Mr. Snuggles",  drvFile = "sprites/drv_snuggles.png", drvTurnFile = "sprites/drv_snuggles_turn.png", podiumFile = "sprites/podium_snuggles.png", col = {59, 130, 246}, defKart = 1, defCol = 3 },
  { id = "fox",      name = "Fuchs",         drvFile = "sprites/drv_fox.png",      drvTurnFile = "sprites/drv_fox_turn.png",      podiumFile = "sprites/podium_fox.png",      col = {22, 163, 74},  defKart = 4, defCol = 4 },
  { id = "duck",     name = "Entenkueken",   drvFile = "sprites/drv_duck.png",     drvTurnFile = "sprites/drv_duck_turn.png",     podiumFile = "sprites/podium_duck.png",     col = {234, 179, 8},  defKart = 3, defCol = 5 },
  { id = "orange",   name = "Oranger Kater", drvFile = "sprites/drv_orange.png",   drvTurnFile = "sprites/drv_orange_turn.png",   podiumFile = "sprites/podium_orange.png",   col = {249, 115, 22}, defKart = 3, defCol = 1 },
  { id = "baby",     name = "Baby",          drvFile = "sprites/drv_baby.png",     drvTurnFile = "sprites/drv_baby_turn.png",     podiumFile = "sprites/podium_baby.png",     col = {139, 92, 246}, defKart = 1, defCol = 7 },
  { id = "dobby",    name = "Dobby",         drvFile = "sprites/drv_dobby.png",    drvTurnFile = "sprites/drv_dobby_turn.png",    podiumFile = "sprites/podium_dobby.png",    col = {226, 232, 240},defKart = 2, defCol = 6 },
  { id = "peng_m",   name = "Herr Pinguin",  drvFile = "sprites/drv_peng_m.png",   drvTurnFile = "sprites/drv_peng_m_turn.png",   podiumFile = "sprites/podium_peng_m.png",   col = {14, 165, 233}, defKart = 4, defCol = 3 },
  { id = "peng_f",   name = "Frau Pinguin",  drvFile = "sprites/drv_peng_f.png",   drvTurnFile = "sprites/drv_peng_f_turn.png",   podiumFile = "sprites/podium_peng_f.png",   col = {20, 184, 166}, defKart = 2, defCol = 8 },
}

-- 4 modulare Kart-Modelle (vorbereitet fuer spaetere gebalancte Fahreigenschaften, Summe = 12)
local KARTS = {
  { id = "classic", name = "Klassik-Flitzer", tag = "Allrounder-Racer",      stats = {3, 3, 3, 3} },
  { id = "zoomie",  name = "Zoomie-GT",       tag = "Pfotenlicht & Turbo",   stats = {4, 3, 3, 2} },
  { id = "karton",  name = "Karton-Racer",    tag = "Katzen-Lieblingsbox!",  stats = {2, 4, 4, 2} },
  { id = "buggy",   name = "Kratzbaum-Buggy", tag = "Stollen & Federn",      stats = {3, 2, 3, 4} },
}

local KART_COLORS = {
  { name = "Kirschrot",  rgb = {225, 29, 72}  },
  { name = "Lola-Pink",  rgb = {236, 72, 153} },
  { name = "Ozeanblau",  rgb = {24, 144, 245} },
  { name = "Smaragd",    rgb = {28, 185, 84}  },
  { name = "Sonnengelb", rgb = {245, 198, 22} },
  { name = "Tuerkis",    rgb = {20, 196, 196} },
  { name = "Lavendel",   rgb = {155, 89, 246} },
  { name = "Perlweiss",  rgb = {232, 238, 246}},
}

local CHAR_QUIPS = {
  lola = {
    start  = "Auf die Pfoten, los!",
    pass   = { "Miau! Tschuess!", "Platz da, kurze Beine!", "Schnurr-Ueberholmanoever!", "Miaow-Power!" },
    boost  = "KATZEN-TURBO!",
    star   = "FLAUSCH-SCHILD AN! (6s)",
    jump   = "HOPS! KURZE BEINE FLIEGEN!",
    puddle = "Iih! Nasses Pfotenbad!",
    stall  = "Miau! Stehen geblieben!",
    vacHit = "Aaaah! Der Saugroboter!",
    vacOk  = "Knapp am Robo-Feger vorbei!",
    win    = "Ab auf die Katzenmatte!",
    lose   = "Noch ne Runde Milch!",
    podium = "Miau! Kurze Beine, grosser Pokal!",
  },
  snuggles = {
    start  = "Snuggles startet! Lange Beine voraus!",
    pass   = { "Mit meinen langen Beinen locker vorbei!", "Kater-Tempo! Tschuess!", "Schnurr-Ueberholmanoever!", "Elegante Kater-Pfoten!" },
    boost  = "KATER-TURBO MIT EXTRA-SCHRITT!",
    star   = "KATER-SCHILD AN! UNANTASTBAR!",
    jump   = "ELEGANTER KATER-SATZ! LANGE BEINE!",
    puddle = "Bah! Meine schoenen langen Pfoten nass!",
    stall  = "Kurz die Schnurrhaare sortieren!",
    vacHit = "Fauch! Weg mit dem Saug-Dings!",
    vacOk  = "Drueberweg stolziert! Lange Beine!",
    win    = "Als Kater direkt aufs Kissen!",
    lose   = "Mehr Thunfisch, weniger Kurven!",
    podium = "Mit langen Beinen ganz nach oben!",
  },
  fox = {
    start  = "Schlauer Fuchs waehlt die Ideallinie!",
    pass   = { "Ausgetrickst und vorbei!", "Der Fuchs riecht den Sieg!", "Schlau abgekuerzt!", "Buschiger Schweif im Wind!" },
    boost  = "FUCHS-SPRINT DURCHS UNTERHOLZ!",
    star   = "WALD-MAGIE! VOLLER SCHUTZ!",
    jump   = "FUCHS-SPRUNG UEBER DEN ZAUN!",
    puddle = "Brrr! Nasses Fuchsfell!",
    stall  = "Mist, kurz die Faehrte verloren!",
    vacHit = "Das Ding jagt mir den Schweif ein!",
    vacOk  = "Flink um den Saug-Blechhaufen!",
    win    = "Herrchen grinst! Bau-Meister!",
    lose   = "Im naechsten Bau wird's besser!",
    podium = "Schlau gefahren, golden abgesahnt!",
  },
  duck = {
    start  = "Quak-Krone sitzt! Vollgas!",
    pass   = { "Quak! Watschel-Ueberholmanoever!", "Platz fuer Ihre Enten-Hoheit!", "Schnabel nach vorn, quak!", "Goldene Krone voraus!" },
    boost  = "TURBO-WATSCHELN! QUAK!",
    star   = "KOENIGLICHER ENTENSCHUTZ! (6s)",
    jump   = "FLUEGEL-FLUG! QUAK-HOCH!",
    puddle = "Planschen! Eigentlich voll mein Ding!",
    stall  = "Kurz im Watschelgang stecken geblieben!",
    vacHit = "QUAK! Der frisst meine Federn!",
    vacOk  = "Hoheitsvoll vorbeigewatschelt!",
    win    = "Majestaetisch ins Ziel gewatschelt!",
    lose   = "Quak... meine Krone verrutscht!",
    podium = "Quak! Die Kroenchen-Siegerin!",
  },
  orange = {
    start  = "Kein Napf sicher! Vollgas!",
    pass   = { "Platz da, ich bin der Boss!", "Ein Oranger bremst fuer nix!", "Eine Gehirnzelle, volles Gas!", "Ruppig vorbei! Mraaow!" },
    boost  = "ORANGE-CHAOS-TURBO!!",
    star   = "ICH BIN UNZERSTOERBAR! MRAAOW!",
    jump   = "WILDER KATER-KATAPULT!",
    puddle = "PFUI! WASSER! ICH HASSE WASSER!",
    stall  = "Wer hat die Mauer hier hingebaut?!",
    vacHit = "KAMPF DEM BLECHMONSTER!!",
    vacOk  = "Ha! Dem Ding hab ich's gezeigt!",
    win    = "Alle Leckerlis gehoeren jetzt mir!",
    lose   = "Gehirnzelle war kurz abgemeldet...",
    podium = "Der wilde Kater holt sich alles!",
  },
  baby = {
    start  = "Brumm brumm! Gaga-Vollgas!",
    pass   = { "Hihi! Alle ueberholt! Dada!", "Schnuller fest im Mund, brumm!", "Windel-Turbo vorbei!", "Gugu! Tschuess ihr Lahmen!" },
    boost  = "BREI-RAKETEN-BOOST!",
    star   = "KUSCHELDECKE AN! NIX PASSIERT!",
    jump   = "HUIII! FLIEGE-WAGEN!",
    puddle = "Plitsch platsch! Lustiges Wasser!",
    stall  = "Ups, Schnuller runtergefallen!",
    vacHit = "Uaaah! Boeses Brumm-Monster!",
    vacOk  = "Hihi, Brummi-Roboter ausgetrickst!",
    win    = "Gugu! Goldene Rassel verdient!",
    lose   = "Muede... brauche Mittagsschlaf...",
    podium = "Dada! Kleinster Fahrer, groesster Pokal!",
  },
  dobby = {
    start  = "Dobby hat eine Socke und 100% Akku!",
    pass   = { "Platz da! Dobby saugt vorbei!", "Dobby ist ein freies Renn-Kart!", "Glubschaugen auf die Ideallinie!", "Buersten auf Turbo, Meister!" },
    boost  = "SAUGKRAFT STUFE MAX! WRUUUM!",
    star   = "SOCKE DER UNVERWUNDBARKEIT!",
    jump   = "FLIEGENDER STAUBSAUGER! HUI!",
    puddle = "BZZZT! WASSER IM STAUBBEHAELTER!",
    stall  = "Fehler 404: Stuhlbein im Weg!",
    vacHit = "Huch! Ein Verwandter im Weg?!",
    vacOk  = "Kollegen freundlich umfahren!",
    win    = "Meister! Dobby hat gewonnen!",
    lose   = "Dobby muss erst zur Ladestation...",
    podium = "Dobby ist ein freier Champion!",
  },
  peng_m = {
    start  = "Herr Pinguin rueckt die Fliege zurecht!",
    pass   = { "Gestatten, Ueberholmanoever!", "Auf dem Bauch flutscht es besser!", "Eisige Praezision, Tschuess!", "Hervorragende Linienwahl!" },
    boost  = "ANTARKTIS-EXPRESS! VOLLDAMPF!",
    star   = "EISPANZER AKTIVIERT! KALTBLUTIG!",
    jump   = "ELEGANTER FRACK-SPRUNG!",
    puddle = "Endlich angenehme Eis-Temperatur!",
    stall  = "Halt! Kurz die Fliege gerichtet!",
    vacHit = "Unerhoert! Mein schoener Frack!",
    vacOk  = "Mit Contenance vorbeigeglitten!",
    win    = "Ein Triumph der Gentleman-Kunst!",
    lose   = "Ein wahrer Herr gratuliert hoeflich!",
    podium = "Meine Verehrung! Gold im Frack!",
  },
  peng_f = {
    start  = "Schleife sitzt, Piste frei!",
    pass   = { "Mit Charme und Tempo vorbei!", "Schick gewatschelt, Tschuess!", "Frau Pinguin zieht davon!", "Eleganz schlaegt Kurven!" },
    boost  = "GLITZER-EIS-TURBO!",
    star   = "WINTER-ZAUBER-SCHILD! (6s)",
    jump   = "PIROUETTE DURCH DIE LUFT!",
    puddle = "Herrlich erfrischendes Kuehlbad!",
    stall  = "Kurz die rosa Schleife geprueft!",
    vacHit = "Oh je, das zerzaust meine Schleife!",
    vacOk  = "Ganz grazioes vorbei getanzt!",
    win    = "Schleife, Eleganz und Sieg!",
    lose   = "Beim naechsten Rennen glaenze ich!",
    podium = "Koenigin auf Eis und Asphalt!",
  },
}

local function getQuip(drvIdx, key)
  local d = DRIVERS[drvIdx]
  local cq = d and CHAR_QUIPS[d.id] or CHAR_QUIPS.lola
  local v = cq[key]
  if type(v) == "table" then
    local t = (raceTime or 0) + (game.millis and (game.millis() * 0.001) or 0)
    return v[(math.floor(t * 10 + drvIdx * 3) % #v) + 1]
  end
  return v or ""
end

-- Palette-Cache & Modulare 4-Winkel-Sprites (0/18/38/58 Grad, max ~144 <= 256 Slots)
local C = {}
local sprDrv, sprDrvSoft, sprDrvTurn, sprDrvDrift, sprPodium = {}, {}, {}, {}, {}
local sprBody, sprBodySoft, sprBodyTurn, sprBodyDrift = {}, {}, {}, {}
local sprBodyLip, sprBodySoftLip, sprBodyTurnLip, sprBodyDriftLip = {}, {}, {}, {}
local racerKartSpr = {} -- [1..6] -> { rear, turn, rearLip, turnLip } (Slot 1 = Spieler/Vorschau)
local sprBg = {}
local sprTree, sprTires, sprBox, sprFlag, sprBush
local sprGnome, sprSun, sprCan, sprBird
local sprCatTree, sprBasket, sprBlocks, sprRoboVac, sprVinyl, sprRedSofa
local sprLantern, sprOwl, sprStarLamp, sprTrophy
local sprSpeaker, sprTable

local Z6_NAMES = {
  "BALKON", "KATZENLEITER", "WOHNANLAGE", "SPIELPLATZ",
  "FLUSS-SPRUNG", "FLUSSBRUECKE", "DUPLEX-GARAGE", "BALKON-SPRUNG",
}
local Z6_CALLOUTS = {
  [2] = "KATZENLEITER! GLEITER AUF!",
  [3] = "DURCHS GRUENSTUECK!",
  [4] = "UM HOLZBURG & SANDKASTEN!",
  [5] = "MEGA-SPRUNG UEBER DEN FLUSS!",
  [6] = "UEBER DIE FLUSSBRUECKE!",
  [7] = "AB IN DIE DUPLEX-TIEFGARAGE!",
  [8] = "2. MEGA-SPRUNG AUF DEN BALKON!",
}
local Z5_NAMES = {
  "TEPPICH-START",
  "DOBBY-TUNNEL",
  "SOFA-UNTERWELT",
  "ESSTISCH-SKYWAY",
  "TV & VINYL",
  "BASS-BOX",
  "BALKON-SKYWAY",
  "ROTES L-SOFA",
}
local Z5_CALLOUTS = {
  [2] = "DOBBYS TV-TUNNEL! VOLLGAS!",
  [3] = "TUNNEL UNTERM ROTEN SOFA!",
  [4] = "HOCH AUF DEN ESSTISCH!",
  [5] = "TV-MOEBEL & PLATTENSPIELER!",
  [6] = "UEBER DIE BASS-BOX!",
  [7] = "PANORAMA AM BALKONFENSTER!",
  [8] = "AB AUFS ROTE L-SOFA!",
}

-- Menu / Einstellungen
local state = "menu" -- "menu", "garage", "countdown", "race", "finish", "gp_standings", "podium"
local gameMode = "gp" -- "gp" (Lola-Cup) oder "single"
local trackIdx = 1
local selDriver = 1
local selKart = 1
local selKartCol = 2
local speedTier = 1
local assistOn = false  -- KEIN Autosteuern als Standard
local imuOn = false     -- IMU-Lenkrad optional
local res3dMode = 2     -- 3D-Aufloesung: 1=320p, 2=480p (Standard), 3=640p
local hasImu = false
local bestTenths = { {0,0,0}, {0,0,0}, {0,0,0}, {0,0,0}, {0,0,0}, {0,0,0} }
local gpBestPts = { 0, 0, 0 }
local gpBestMedal = { 0, 0, 0 } -- 1=Gold, 2=Silber, 3=Bronze

-- Grand-Prix-Zustand
local gpActive = false
local gpRaceIdx = 1
local gpDrivers = {}
local gpTotals = {}
local gpLastPts = {}
local gpLastRank = {}
local gpOrder = {}

-- Streckendaten & Gimmicks
local segs = {}
local mapPts = {}
local boxSegs = { 32, 92, 160, 228, 296, 360 }
local boxRespawn = {}
local vacuums = {}
local dynObs = {}
local gliderTimer = 0
local gliderDustTimer = 0

-- Rennzustand
local racers = {}
local yarns = {}
local traps = {}
local cdTimer = 0
local cdLast = 4
local raceTime = 0
local bubbleTxt = ""
local bubbleUntil = 0
local bubbleCol = 0
local lastPassQuipAt = -10
local prevPlRank = 6
local lastZoneId = 1

-- Echter 3D-Modus (Strecke 5: Wohnzimmer-Zoomies ohne Hintergrundsprite)
local use3d = false
local cam3dX, cam3dY, cam3dZ = 22.0, 2.5, 10.0
local cam3dYaw, cam3dPitch = 0.0, -0.18
local cam3dReady = false

-- Spieler-Extras (Drift + Sprung + IMU)
local hopZ = 0
local hopVz = 0
local drifting = false
local driftDir = 0
local driftCharge = 0
local driftSource = "none"
local driftHopArmed = 0
local driftHopAge = 0
local driftNeutralTimer = 0
local driftCounterTimer = 0
local driftAnim = 0
local driftPopTimer = 0
local driftPopCol = 0
local prevBothSteer = false
local imuDriftHeld = false
local prevImuDriftHeld = false
local imuSteer = 0
local imuBraking = false
local skyScroll = 0

-- Konfetti & Feuerwerk
local confetti = {}
local fireworks = {}

-- Sauber getrennte Touch-Steuerung (Bremse/Drift loesen nie Lenken aus!)
local HIT_L     = { x = 0,   y = 228, w = 176, h = 104 }
local HIT_R     = { x = 464, y = 228, w = 176, h = 104 }
local PAD_L     = { x = 10,  y = 236, w = 108, h = 86  }
local PAD_R     = { x = 522, y = 236, w = 108, h = 86  }
local PAD_BRAKE = { x = 10,  y = 178, w = 104, h = 44  }
local PAD_DRIFT = { x = 526, y = 178, w = 104, h = 44  }
local PAD_ITEM  = { x = 266, y = 290, w = 108, h = 34  }

local inLeft, inRight, inBrake, inDrift, inItem = false, false, false, false, false
local prevDrift, prevItem = false, false
local menuTouchDown = false
local touchCooldown = 0
local lastHudTick = -1
local lastHudRank = -1

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function hitRect(r, tx, ty)
  return tx >= r.x and tx <= r.x + r.w and ty >= r.y and ty <= r.y + r.h
end

local function fmtTime(sec)
  if not sec or sec <= 0 then return "--:--.-" end
  local t10 = math.floor(sec * 10 + 0.5)
  local d = t10 % 10
  local totalS = math.floor(t10 / 10)
  local m = math.floor(totalS / 60)
  local s = totalS % 60
  return string.format("%d:%02d.%d", m, s, d)
end

local function showBubble(txt, dur, rimCol)
  bubbleTxt = txt or ""
  bubbleUntil = game.time() + (dur or 1.8)
  bubbleCol = rimCol or C.orange
end

local function initColors()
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

  -- Strecke 1: Pfoten-Ring
  C.t1GrassA = gfx.rgb(44, 182, 76)
  C.t1GrassB = gfx.rgb(34, 158, 62)
  C.t1CurbA  = gfx.rgb(239, 68, 68)
  C.t1CurbB  = gfx.rgb(248, 250, 252)
  C.t1RoadA  = gfx.rgb(68, 78, 96)
  C.t1RoadB  = gfx.rgb(58, 67, 84)
  C.t1Line   = gfx.rgb(226, 232, 240)
  C.t1Pad    = gfx.rgb(34, 211, 238)

  -- Strecke 2: Garten-Rallye
  C.t2GrassA = gfx.rgb(54, 188, 78)
  C.t2GrassB = gfx.rgb(42, 164, 66)
  C.t2CurbA  = gfx.rgb(217, 119, 6)
  C.t2CurbB  = gfx.rgb(254, 243, 199)
  C.t2RoadA  = gfx.rgb(162, 118, 76)
  C.t2RoadB  = gfx.rgb(144, 102, 64)
  C.t2Line   = gfx.rgb(245, 214, 168)
  C.t2Pad    = gfx.rgb(163, 230, 53)
  C.woodArch = gfx.rgb(146, 86, 40)

  -- Strecke 3: Wohnzimmer-Drift
  C.t3GrassA = gfx.rgb(176, 226, 204)
  C.t3GrassB = gfx.rgb(156, 210, 188)
  C.t3CurbA  = gfx.rgb(20, 184, 166)
  C.t3CurbB  = gfx.rgb(254, 243, 199)
  C.t3RoadA  = gfx.rgb(206, 148, 86)
  C.t3RoadB  = gfx.rgb(188, 132, 74)
  C.t3Line   = gfx.rgb(255, 246, 226)
  C.t3Pad    = gfx.rgb(236, 72, 153)
  C.t3Arch   = gfx.rgb(214, 112, 92)

  -- Strecke 4: Mondschein-Daecher
  C.t4GrassA = gfx.rgb(38, 34, 86)
  C.t4GrassB = gfx.rgb(30, 26, 72)
  C.t4CurbA  = gfx.rgb(245, 158, 11)
  C.t4CurbB  = gfx.rgb(74, 86, 138)
  C.t4RoadA  = gfx.rgb(86, 98, 134)
  C.t4RoadB  = gfx.rgb(72, 84, 118)
  C.t4Line   = gfx.rgb(253, 230, 138)
  C.t4Pad    = gfx.rgb(250, 204, 21)
  C.t4Arch   = gfx.rgb(55, 48, 120)

  -- Strecke 5: Wohnzimmer-Zoomies (7 Moebel-Ebenen & Tunnel)
  C.z5TunSofaBg  = gfx.rgb(138, 22, 26)
  C.z5TunSofaRim = gfx.rgb(248, 113, 113)
  C.z5TunTvBg    = gfx.rgb(220, 228, 238)
  C.z5TunTvRim   = gfx.rgb(34, 211, 238)
  C.z5Pal = {
    [1] = { gA = gfx.rgb(208, 182, 146), gB = gfx.rgb(192, 165, 128), cA = gfx.rgb(218, 118, 118), cB = gfx.rgb(82, 170, 174),  rA = gfx.rgb(132, 158, 176), rB = gfx.rgb(118, 144, 162), ln = gfx.rgb(236, 242, 248), pad = gfx.rgb(236, 72, 153) },
    [2] = { gA = gfx.rgb(44, 52, 68),    gB = gfx.rgb(36, 44, 58),    cA = gfx.rgb(34, 211, 238),  cB = gfx.rgb(226, 232, 240), rA = gfx.rgb(74, 86, 108),   rB = gfx.rgb(62, 74, 94),    ln = gfx.rgb(34, 211, 238),  pad = gfx.rgb(250, 204, 21) },
    [3] = { gA = gfx.rgb(58, 42, 46),    gB = gfx.rgb(48, 34, 38),    cA = gfx.rgb(153, 27, 27),   cB = gfx.rgb(248, 113, 113), rA = gfx.rgb(112, 92, 76),   rB = gfx.rgb(98, 80, 66),    ln = gfx.rgb(250, 204, 21),  pad = gfx.rgb(34, 211, 238) },
    [4] = { gA = gfx.rgb(118, 96, 76),   gB = gfx.rgb(104, 84, 66),   cA = gfx.rgb(30, 41, 59),    cB = gfx.rgb(100, 116, 139), rA = gfx.rgb(224, 188, 142), rB = gfx.rgb(208, 172, 126), ln = gfx.rgb(180, 134, 82),  pad = gfx.rgb(56, 189, 248) },
    [5] = { gA = gfx.rgb(110, 96, 82),   gB = gfx.rgb(98, 84, 72),    cA = gfx.rgb(30, 41, 59),    cB = gfx.rgb(56, 189, 248),  rA = gfx.rgb(226, 232, 240), rB = gfx.rgb(206, 214, 226), ln = gfx.rgb(34, 211, 238),  pad = gfx.rgb(236, 72, 153) },
    [6] = { gA = gfx.rgb(94, 82, 74),    gB = gfx.rgb(82, 70, 64),    cA = gfx.rgb(220, 38, 38),   cB = gfx.rgb(250, 204, 21),  rA = gfx.rgb(48, 58, 74),    rB = gfx.rgb(36, 44, 58),    ln = gfx.rgb(250, 204, 21),  pad = gfx.rgb(250, 204, 21) },
    [7] = { gA = gfx.rgb(198, 170, 132), gB = gfx.rgb(182, 154, 118), cA = gfx.rgb(226, 232, 240), cB = gfx.rgb(34, 211, 238),  rA = gfx.rgb(166, 136, 102), rB = gfx.rgb(152, 124, 92),  ln = gfx.rgb(244, 240, 228), pad = gfx.rgb(34, 211, 238) },
    [8] = { gA = gfx.rgb(146, 120, 92),  gB = gfx.rgb(132, 106, 80),  cA = gfx.rgb(127, 29, 29),   cB = gfx.rgb(248, 113, 113), rA = gfx.rgb(185, 28, 28),   rB = gfx.rgb(162, 24, 24),   ln = gfx.rgb(254, 226, 226), pad = gfx.rgb(250, 204, 21) },
  }

  C.rampGold = gfx.rgb(251, 146, 60)
  C.puddle   = gfx.rgb(56, 189, 248)
  C.milkPud  = gfx.rgb(244, 248, 255)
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
  C.puff     = gfx.rgb(236, 242, 248)
  for _, d in ipairs(DRIVERS) do
    d.c565 = gfx.rgb(d.col[1], d.col[2], d.col[3])
  end
  for _, kc in ipairs(KART_COLORS) do
    kc.c565 = gfx.rgb(kc.rgb[1], kc.rgb[2], kc.rgb[3])
  end
end

local function refreshKartSlot(slot, kartIdx, colIdx)
  local kc = KART_COLORS[colIdx] or KART_COLORS[1]
  local r, g, b = kc.rgb[1], kc.rgb[2], kc.rgb[3]
  local cur = racerKartSpr[slot] or {}
  local mR,  mS,  mT,  mD  = sprBody[kartIdx],    sprBodySoft[kartIdx],    sprBodyTurn[kartIdx],    sprBodyDrift[kartIdx]
  local mRL, mSL, mTL, mDL = sprBodyLip[kartIdx], sprBodySoftLip[kartIdx], sprBodyTurnLip[kartIdx], sprBodyDriftLip[kartIdx]
  cur.rear     = mR  and gfx.recolor_paint(mR,  r, g, b, cur.rear)     or nil
  cur.soft     = mS  and gfx.recolor_paint(mS,  r, g, b, cur.soft)     or nil
  cur.turn     = mT  and gfx.recolor_paint(mT,  r, g, b, cur.turn)     or nil
  cur.drift    = mD  and gfx.recolor_paint(mD,  r, g, b, cur.drift)    or nil
  cur.rearLip  = mRL and gfx.recolor_paint(mRL, r, g, b, cur.rearLip)  or nil
  cur.softLip  = mSL and gfx.recolor_paint(mSL, r, g, b, cur.softLip)  or nil
  cur.turnLip  = mTL and gfx.recolor_paint(mTL, r, g, b, cur.turnLip)  or nil
  cur.driftLip = mDL and gfx.recolor_paint(mDL, r, g, b, cur.driftLip) or nil
  racerKartSpr[slot] = cur
end

local function getModularAngleSprites(kartSlot, drvIdx, angleKey)
  local ks = racerKartSpr[kartSlot] or racerKartSpr[1]
  if not ks then return nil, nil, nil end
  if angleKey == "drift" then
    return ks.drift or ks.turn or ks.rear,
           sprDrvDrift[drvIdx] or sprDrvTurn[drvIdx] or sprDrv[drvIdx],
           ks.driftLip or ks.turnLip or ks.rearLip
  elseif angleKey == "turn" then
    return ks.turn or ks.rear,
           sprDrvTurn[drvIdx] or sprDrv[drvIdx],
           ks.turnLip or ks.rearLip
  elseif angleKey == "soft" then
    return ks.soft or ks.turn or ks.rear,
           sprDrvSoft[drvIdx] or sprDrvTurn[drvIdx] or sprDrv[drvIdx],
           ks.softLip or ks.turnLip or ks.rearLip
  end
  return ks.rear, sprDrv[drvIdx], ks.rearLip
end

local function selectKartAngle(r, now, relYaw3d)
  if r.spinTimer > 0 then
    local st = math.floor(now * 20) % 6
    if st == 0 then return "rear",  false, 0
    elseif st == 1 then return "soft",  false, 0
    elseif st == 2 then return "turn",  false, 0
    elseif st == 3 then return "drift", false, 0
    elseif st == 4 then return "drift", true,  0
    else return "soft", true, 0 end
  end
  if r.isPlayer and drifting and driftDir ~= 0 then
    return "drift", (driftDir < 0), driftDir * 2.2
  end
  local tv = r.steerVis or 0
  if (not r.isPlayer) and relYaw3d ~= nil then
    tv = clamp(relYaw3d * 1.15 + tv * 0.35, -1.2, 1.2)
  end
  local atv = math.abs(tv)
  local flip = (tv < 0)
  local drvLean = clamp(tv, -1.0, 1.0) * 1.8
  if atv >= 0.88 then
    return "drift", flip, drvLean
  elseif atv >= 0.46 then
    return "turn", flip, drvLean
  elseif atv >= 0.14 then
    return "soft", flip, drvLean
  end
  return "rear", false, drvLean
end

local function drawModularKart2D(kartSlot, drvIdx, cx, bottomY, scale, lean, clipY, angleKey, flip, drvLeanExtra)
  local spB, spD, spL = getModularAngleSprites(kartSlot, drvIdx, angleKey)
  if not spB then return end
  local dLean = lean + (drvLeanExtra or 0)
  gfx.sprite_3d(spB, cx, bottomY, scale, lean, clipY, flip)
  if spD then gfx.sprite_3d(spD, cx, bottomY, scale, dLean, clipY, flip) end
  if spL then gfx.sprite_3d(spL, cx, bottomY, scale, lean, clipY, flip) end
end

local function ensureTrackAssets(tIdx)
  if not (tIdx == 5 and r3d ~= nil) and not sprBg[tIdx] then
    sprBg[tIdx] = gfx.load_sprite(TRACKS[tIdx].bgFile)
  end
  if tIdx == 2 and not sprGnome then
    sprGnome = gfx.load_sprite("sprites/gnome.png")
    sprSun   = gfx.load_sprite("sprites/sunflower.png")
    sprCan   = gfx.load_sprite("sprites/watering_can.png")
    sprBird  = gfx.load_sprite("sprites/birdhouse.png")
  elseif tIdx == 3 and not sprCatTree then
    sprCatTree = gfx.load_sprite("sprites/cat_tree.png")
    sprBasket  = gfx.load_sprite("sprites/cat_basket.png")
    sprBlocks  = gfx.load_sprite("sprites/toy_blocks.png")
    sprRoboVac = gfx.load_sprite("sprites/robo_vac.png")
    sprVinyl   = gfx.load_sprite("sprites/record_player.png")
    sprRedSofa = gfx.load_sprite("sprites/red_sofa.png")
  elseif tIdx == 5 and not sprRoboVac then
    sprRoboVac = gfx.load_sprite("sprites/robo_vac.png")
  end
  if tIdx == 4 and not sprLantern then
    sprLantern  = gfx.load_sprite("sprites/cat_lantern.png")
    sprOwl      = gfx.load_sprite("sprites/sleepy_owl.png")
    sprStarLamp = gfx.load_sprite("sprites/star_lamp.png")
  end
end

local function evalTrack3D(zPos, laneX)
  local zMod = zPos % TRACK_LEN
  local fIdx = zMod / SEG_LEN
  local i0 = (math.floor(fIdx) % NUM_SEGS) + 1
  local t = fIdx - math.floor(fIdx)
  local i1 = (i0 % NUM_SEGS) + 1
  local s0, s1 = segs[i0], segs[i1]
  local wx = s0.wx + (s1.wx - s0.wx) * t
  local wy = s0.wy + (s1.wy - s0.wy) * t
  local wz = s0.wz + (s1.wz - s0.wz) * t
  local rx = s0.rx + (s1.rx - s0.rx) * t
  local rz = s0.rz + (s1.rz - s0.rz) * t
  local tx = s0.tx + (s1.tx - s0.tx) * t
  local ty = s0.ty + (s1.ty - s0.ty) * t
  local tz = s0.tz + (s1.tz - s0.tz) * t
  local hw = (s0.hw or 6.0) + ((s1.hw or 6.0) - (s0.hw or 6.0)) * t
  return wx + rx * (laneX * hw), wy, wz + rz * (laneX * hw), tx, ty, tz, rx, rz, i0
end

local function evalDynObsX(ob, now)
  if ob.kind == "garageCar" then
    local cyc = (now * ob.spd + ob.phase) % 6.283185
    if cyc < 1.8 then
      return 1.05, true -- blinkt weiss vor dem Ausparken
    elseif cyc < 3.1 then
      local t = (cyc - 1.8) / 1.3
      return 1.05 - t * 0.77, true
    elseif cyc < 4.2 then
      return 0.28, false
    elseif cyc < 5.5 then
      local t = (cyc - 4.2) / 1.3
      return 0.28 + t * 0.77, false
    end
    return 1.05, false
  end
  return math.sin(now * ob.spd + ob.phase) * ob.amp, false
end

local function buildOuting3D()
  use3d = true
  SEG_LEN = 480
  NUM_SEGS = 480
  TRACK_LEN = NUM_SEGS * SEG_LEN
  boxSegs = { 16, 62, 108, 154, 198, 250, 294, 334, 382, 424, 456 }
  if r3d.set_res then r3d.set_res(res3dMode) end
  r3d.clear()

  local function wrapAngle(a)
    while a > math.pi do a = a - 2 * math.pi end
    while a < -math.pi do a = a + 2 * math.pi end
    return a
  end

  local function catmull(p0, p1, p2, p3, t)
    local t2, t3 = t * t, t * t * t
    local function cr(a, b, c, d)
      return 0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3)
    end
    return cr(p0[1], p1[1], p2[1], p3[1]), cr(p0[2], p1[2], p2[2], p3[2]), cr(p0[3], p1[3], p2[3], p3[3]), cr(p0[4], p1[4], p2[4], p3[4])
  end

  -- 1) 380x420 Outdoor + Tiefgarage 3D-Rundkurs (50 Kontrollpunkte: x, y, z, halbe Breite hw)
  local cps = {
    -- Sektor 1: Balkon-Start & Ziel (Y=24, mittelbreit 5.5)
    { 196.0,  24.0, 344.0, 5.5 },
    { 176.0,  24.0, 344.0, 5.5 },
    { 156.0,  24.0, 344.0, 5.4 },
    -- Sektor 2: Katzenleiter-Abfahrt mit Gleiter-Flug (Y=24 -> 0, schmal 4.7 -> breit 6.2)
    { 138.0,  22.5, 336.0, 4.8 },
    { 128.0,  15.5, 312.0, 4.7 },
    { 126.0,   6.0, 286.0, 4.9 },
    { 128.0,   0.0, 260.0, 6.2 },
    -- Sektor 3: Wohnanlage & Gruenstueck (Y=0, sehr breit 7.2)
    { 148.0,   0.0, 240.0, 7.2 },
    { 170.0,   0.0, 218.0, 7.3 },
    { 172.0,   0.0, 194.0, 7.2 },
    { 152.0,   0.0, 176.0, 7.0 },
    { 120.0,   0.0, 174.0, 6.8 },
    {  88.0,   0.0, 172.0, 6.5 },
    -- Sektor 4: Spielplatz-Schleife aussen um Holzburg & Sandkasten (Y=0, 6.2-6.4)
    {  66.0,   0.0, 152.0, 6.2 },
    {  64.0,   0.0, 122.0, 6.2 },
    {  82.0,   0.0,  96.0, 6.2 },
    { 118.0,   0.0,  90.0, 6.3 },
    { 156.0,   0.0,  92.0, 6.4 },
    { 196.0,   0.0,  96.0, 6.4 },
    -- Sektor 5: Anlauf & 1. Megajump ueber den Fluss + Suedufer-Driftkurve (Y=0 -> 15.5 -> 0)
    { 234.0,   1.8,  92.0, 6.2 },
    { 264.0,  11.5,  82.0, 6.0 },
    { 282.0,  15.5,  64.0, 6.0 },
    { 282.0,  11.0,  44.0, 6.0 },
    { 268.0,   1.2,  26.0, 6.5 },
    { 238.0,   0.0,  16.0, 6.8 },
    { 194.0,   0.0,  14.0, 6.9 },
    { 146.0,   0.0,  14.0, 6.9 },
    {  98.0,   0.0,  16.0, 6.8 },
    {  54.0,   0.0,  22.0, 6.4 },
    {  30.0,   0.0,  34.0, 5.6 },
    -- Sektor 6: 3D-Bogenbruecke ueber den Fluss (schmaler 5.1) -> Westweg -> Entenfamilie
    {  24.0,   4.0,  48.0, 5.1 },
    {  24.0,   8.5,  60.0, 5.1 },
    {  24.0,   4.0,  72.0, 5.1 },
    {  24.0,   0.0,  98.0, 6.2 },
    {  24.0,   0.0, 134.0, 6.4 },
    {  24.0,   0.0, 170.0, 6.4 },
    {  30.0,   0.0, 200.0, 6.0 },
    -- Sektor 7: Abfahrt & Tiefgaragen-Tunnel mit Duplex-Garagen links & rechts (Y=0 -> -14, schmal 5.4)
    {  48.0,  -4.0, 222.0, 5.4 },
    {  76.0, -11.0, 234.0, 5.4 },
    { 108.0, -14.0, 240.0, 5.4 },
    { 146.0, -14.0, 244.0, 5.4 },
    { 184.0, -14.0, 250.0, 5.4 },
    { 218.0, -14.0, 260.0, 5.4 },
    { 240.0, -14.0, 276.0, 5.4 },
    { 246.0, -14.0, 298.0, 5.4 },
    -- Sektor 8: Steile Tiefgaragen-Ausfahrt & 2. Megajump rauf auf den Balkon! (Y=-14 -> +30 -> +24)
    { 246.0,  -8.0, 320.0, 5.5 },
    { 246.0,   4.0, 340.0, 5.6 },
    { 242.0,  18.0, 353.0, 5.7 },
    { 228.0,  29.5, 356.0, 5.8 },
    { 212.0,  28.0, 350.0, 5.7 },
  }

  local m = #cps
  segs = {}
  boxRespawn = {}
  vacuums = {}
  dynObs = {}
  for i = 1, NUM_SEGS do
    local f = ((i - 1) / NUM_SEGS) * m
    local idx = math.floor(f)
    local t = f - idx
    local p0 = cps[((idx - 1) % m) + 1]
    local p1 = cps[(idx % m) + 1]
    local p2 = cps[((idx + 1) % m) + 1]
    local p3 = cps[((idx + 2) % m) + 1]
    local wx, wy, wz, hw = catmull(p0, p1, p2, p3, t)
    local zId, tun = 1, 0
    if i <= 26 then
      zId = 1
    elseif i <= 68 then
      zId = 2
    elseif i <= 132 then
      zId = 3
    elseif i <= 194 then
      zId = 4
    elseif i <= 286 then
      zId = 5
    elseif i <= 356 then
      zId = 6
    elseif i <= 434 then
      zId = 7
      if i >= 368 and i <= 432 then tun = 3 end
    else
      zId = 8
    end
    segs[i] = {
      wx = clamp(wx, 10.0, 370.0),
      wy = wy,
      wz = clamp(wz, 8.0, 410.0),
      hw = clamp(hw, 4.6, 7.5),
      tx = 0, ty = 0, tz = 1, rx = 1, rz = 0, yaw = 0,
      ds = 4.8, dYaw = 0,
      curve = 0, y = wy * 25.0,
      propL = 0, propR = 0,
      boost = false, boostLane = 0,
      puddle = false, puddleLane = 0,
      jumpRamp = false, rampLane = 0,
      glide = false, launchBoost = false,
      hasBoxes = false, zone = zId, tunnel = tun,
    }
  end

  for i = 1, NUM_SEGS do
    local nxt = segs[(i % NUM_SEGS) + 1]
    local cur = segs[i]
    local dx, dy, dz = nxt.wx - cur.wx, nxt.wy - cur.wy, nxt.wz - cur.wz
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    if len < 0.001 then len = 1.0 end
    cur.ds = len
    cur.tx, cur.ty, cur.tz = dx / len, dy / len, dz / len
    local hLen = math.sqrt(dx * dx + dz * dz)
    if hLen < 0.001 then hLen = 1.0 end
    cur.rx = dz / hLen
    cur.rz = -dx / hLen
    cur.yaw = math.atan(dx, dz)
  end
  for i = 1, NUM_SEGS do
    local nxt = segs[(i % NUM_SEGS) + 1]
    local dYaw = wrapAngle(nxt.yaw - segs[i].yaw)
    segs[i].dYaw = dYaw
    segs[i].curve = clamp(dYaw * 24.0, -4.4, 4.4)
  end

  for _, bi in ipairs(boxSegs) do
    segs[bi].hasBoxes = true
  end
  for _, bs in ipairs({
    {12, 0.0}, {74, -0.22}, {122, 0.25}, {170, 0.0}, {210, 0.0},
    {264, 0.20}, {314, 0.0}, {396, -0.20}, {444, 0.0}, {456, 0.0},
  }) do
    segs[bs[1]].boost = true; segs[bs[1]].boostLane = bs[2]
  end
  for i = 28, 52 do segs[i].glide = true end
  segs[27].launchBoost = true; segs[28].launchBoost = true
  for i = 202, 228 do segs[i].glide = true end
  segs[199].launchBoost = true; segs[201].launchBoost = true
  for i = 456, 476 do segs[i].glide = true end
  segs[452].launchBoost = true; segs[455].launchBoost = true
  for _, ps in ipairs({ {98, -0.35}, {278, 0.32} }) do
    segs[ps[1]].puddle = true; segs[ps[1]].puddleLane = ps[2]
  end

  dynObs = {
    { kind = "mower",     seg = 84,  z =  83.5 * SEG_LEN, amp = 0.72, spd = 1.35, phase = 0.2, low = false, hitTxt = "Vorsicht, Maeh-Roboter!",          okTxt = "Schnipp-Schnapp umkurvt!",        alertedLap = 0 },
    { kind = "ball",      seg = 116, z = 115.5 * SEG_LEN, amp = 0.78, spd = 2.05, phase = 1.4, low = true,  hitTxt = "Boing! Vom Fussball gestoppt!",    okTxt = "Sauber am Ball vorbei!",          alertedLap = 0 },
    { kind = "sandball",  seg = 160, z = 159.5 * SEG_LEN, amp = 0.70, spd = 1.55, phase = 2.6, low = true,  hitTxt = "Huch, Riesen-Sandball!",           okTxt = "Spielplatz-Slalom!",              alertedLap = 0 },
    { kind = "beetle",    seg = 186, z = 185.5 * SEG_LEN, amp = 0.68, spd = 1.85, phase = 0.9, low = true,  hitTxt = "Autsch! Frecher Garten-Kaefer!",   okTxt = "Ueber den Kaefer gehuepft!",      alertedLap = 0 },
    { kind = "ducks",     seg = 330, z = 329.5 * SEG_LEN, amp = 0.76, spd = 0.85, phase = 3.1, low = false, hitTxt = "Quak! Entenfamilie hat Vorfahrt!", okTxt = "Entenfamilie brav vorbeigelassen!", alertedLap = 0 },
    { kind = "garageCar", seg = 404, z = 403.5 * SEG_LEN, amp = 0.56, spd = 0.95, phase = 0.5, low = false, hitTxt = "Vorsicht, Duplex-Ausparker!",      okTxt = "Am Ausparker vorbei!",            alertedLap = 0 },
  }

  local lawnA    = gfx.rgb(104, 174,  76)
  local lawnB    = gfx.rgb( 92, 162,  66)
  local meadowA  = gfx.rgb(118, 186,  82)
  local meadowB  = gfx.rgb(102, 172,  72)
  local wallLt   = gfx.rgb(236, 234, 228)
  local wallSd   = gfx.rgb(206, 204, 198)
  local roofBrn  = gfx.rgb(118,  86,  74)
  local roofBrnD = gfx.rgb( 92,  66,  56)
  local roofRed  = gfx.rgb(176,  82,  64)
  local roofRedD = gfx.rgb(142,  64,  50)
  local roofGry  = gfx.rgb( 84,  92, 104)
  local woodA    = gfx.rgb(186, 134,  78)
  local woodB    = gfx.rgb(154, 108,  60)
  local woodDk   = gfx.rgb(112,  76,  42)
  local hedgeC   = gfx.rgb( 52, 118,  48)
  local hedgeT   = gfx.rgb( 68, 138,  58)
  local concA    = gfx.rgb( 78,  86,  98)
  local concB    = gfx.rgb( 64,  72,  84)
  local concDk   = gfx.rgb( 46,  52,  62)
  local steelC   = gfx.rgb(142, 152, 166)
  local waterA   = gfx.rgb( 48, 148, 224)
  local waterB   = gfx.rgb( 76, 176, 242)
  local sandC    = gfx.rgb(236, 206, 132)
  local winC     = gfx.rgb( 56,  84, 118)

  local Z6_PAL = {
    [1] = { rA = gfx.rgb(198,194,186), rB = gfx.rgb(184,180,172), cA = gfx.rgb(220,38,38),   cB = gfx.rgb(248,250,252), ln = C.amber,    pad = C.padCyan },
    [2] = { rA = woodA,                rB = woodB,                cA = woodDk,               cB = C.amber,              ln = C.amber,    pad = C.padCyan },
    [3] = { rA = gfx.rgb(116,126,138), rB = gfx.rgb(104,114,126), cA = gfx.rgb(248,250,252), cB = gfx.rgb(34,197,94),   ln = C.white,    pad = C.padCyan },
    [4] = { rA = gfx.rgb(168,136, 98), rB = gfx.rgb(152,122, 86), cA = C.amber,              cB = C.red,                ln = C.white,    pad = C.gold    },
    [5] = { rA = gfx.rgb(122,134,146), rB = gfx.rgb(108,120,132), cA = C.padCyan,            cB = C.white,              ln = C.gold,     pad = C.padCyan },
    [6] = { rA = gfx.rgb(164,128, 92), rB = gfx.rgb(148,114, 80), cA = C.white,              cB = C.blue,               ln = C.white,    pad = C.padCyan },
    [7] = { rA = concA,                rB = concB,                cA = C.amber,              cB = concDk,               ln = C.padCyan,  pad = C.amber   },
    [8] = { rA = gfx.rgb(110,120,134), rB = gfx.rgb( 96,106,120), cA = C.orange,             cB = C.amber,              ln = C.gold,     pad = C.gold    },
  }

  for i = 1, NUM_SEGS do
    local s0 = segs[i]
    local s1 = segs[(i % NUM_SEGS) + 1]
    local hw0, hw1 = s0.hw, s1.hw
    local y0, y1 = s0.wy + 0.45, s1.wy + 0.45
    local l0x, l0z = s0.wx - s0.rx * hw0, s0.wz - s0.rz * hw0
    local r0x, r0z = s0.wx + s0.rx * hw0, s0.wz + s0.rz * hw0
    local l1x, l1z = s1.wx - s1.rx * hw1, s1.wz - s1.rz * hw1
    local r1x, r1z = s1.wx + s1.rx * hw1, s1.wz + s1.rz * hw1
    local zp = Z6_PAL[s0.zone] or Z6_PAL[3]
    local odd = ((math.floor(i / 2)) % 2 == 0)
    local roadCol = odd and zp.rA or zp.rB
    if i <= 3 then roadCol = (i % 2 == 0) and C.white or C.padDark end
    if s0.glide then roadCol = odd and gfx.rgb(56, 189, 248) or gfx.rgb(14, 165, 233) end
    r3d.add_quad(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, roadCol, 175, 1)

    if s0.zone == 2 and (i % 2 == 0) then
      local rl0x, rl0z = s0.wx - s0.rx * (hw0 * 0.85), s0.wz - s0.rz * (hw0 * 0.85)
      local rr0x, rr0z = s0.wx + s0.rx * (hw0 * 0.85), s0.wz + s0.rz * (hw0 * 0.85)
      local rl1x, rl1z = s1.wx - s1.rx * (hw1 * 0.85), s1.wz - s1.rz * (hw1 * 0.85)
      local rr1x, rr1z = s1.wx + s1.rx * (hw1 * 0.85), s1.wz + s1.rz * (hw1 * 0.85)
      r3d.add_quad(rl1x,y1+0.09,rl1z, rr1x,y1+0.09,rr1z, rr0x,y0+0.09,rr0z, rl0x,y0+0.09,rl0z, woodDk, 120, 1)
    elseif i % 2 == 0 and i > 4 then
      local dw = 0.28
      r3d.add_quad(s1.wx-s1.rx*dw,y1+0.06,s1.wz-s1.rz*dw, s1.wx+s1.rx*dw,y1+0.06,s1.wz+s1.rz*dw, s0.wx+s0.rx*dw,y0+0.06,s0.wz+s0.rz*dw, s0.wx-s0.rx*dw,y0+0.06,s0.wz-s0.rz*dw, zp.ln, 100, 1)
    end

    local cw = 0.72
    local ch = (s0.zone == 2 or s0.zone == 6 or s0.zone == 1) and 0.95 or 0.36
    local cuCol = ((math.floor(i / 2)) % 2 == 0) and zp.cA or zp.cB
    local lo0x, lo0z = l0x - s0.rx * cw, l0z - s0.rz * cw
    local ro0x, ro0z = r0x + s0.rx * cw, r0z + s0.rz * cw
    local lo1x, lo1z = l1x - s1.rx * cw, l1z - s1.rz * cw
    local ro1x, ro1z = r1x + s1.rx * cw, r1z + s1.rz * cw
    r3d.add_quad(lo1x,y1+ch,lo1z, l1x,y1,l1z, l0x,y0,l0z, lo0x,y0+ch,lo0z, cuCol, 100, 1)
    r3d.add_quad(r1x,y1,r1z, ro1x,y1+ch,ro1z, ro0x,y0+ch,ro0z, r0x,y0,r0z, cuCol, 100, 1)

    if (i % 4 == 0) and (math.abs(s0.dYaw) > 0.055 or s0.launchBoost) then
      local side = (s0.dYaw > 0) and -1 or 1
      local cx = s0.wx + s0.rx * (side * (hw0 + 1.8))
      local cz = s0.wz + s0.rz * (side * (hw0 + 1.8))
      local p0x, p0z = cx - s0.rx * 1.1, cz - s0.rz * 1.1
      local p1x, p1z = cx + s0.rx * 1.1, cz + s0.rz * 1.1
      local chCol = ((math.floor(i / 4)) % 2 == 0) and C.amber or C.orange
      r3d.add_quad(p0x, y0 + 3.4, p0z, p1x, y0 + 3.4, p1z, p1x, y0 + 0.8, p1z, p0x, y0 + 0.8, p0z, chCol, 130, 2)
    end

    if s0.tunnel == 3 and (i % 2 == 0) then
      local s2 = segs[((i + 1) % NUM_SEGS) + 1]
      local tw = hw0 + 6.5
      local ceilY = -2.2
      local tl0x, tl0z = s0.wx - s0.rx * tw, s0.wz - s0.rz * tw
      local tr0x, tr0z = s0.wx + s0.rx * tw, s0.wz + s0.rz * tw
      local tl1x, tl1z = s2.wx - s2.rx * tw, s2.wz - s2.rz * tw
      local tr1x, tr1z = s2.wx + s2.rx * tw, s2.wz + s2.rz * tw
      r3d.add_quad(tl0x, ceilY, tl0z, tr0x, ceilY, tr0z, tr1x, ceilY, tr1z, tl1x, ceilY, tl1z, concDk, 120, 1)
      r3d.add_quad(tl0x, ceilY, tl0z, tl1x, ceilY, tl1z, tl1x, y0 - 0.5, tl1z, tl0x, y0 - 0.5, tl0z, concB, 120, 1)
      r3d.add_quad(tr1x, ceilY, tr1z, tr0x, ceilY, tr0z, tr0x, y0 - 0.5, tr0z, tr1x, y0 - 0.5, tr1z, concB, 120, 1)
      if i % 8 == 0 then
        local nw = 2.6
        r3d.add_quad(s0.wx-s0.rx*nw, ceilY-0.18, s0.wz-s0.rz*nw, s0.wx+s0.rx*nw, ceilY-0.18, s0.wz+s0.rz*nw, s2.wx+s2.rx*nw, ceilY-0.18, s2.wz+s2.rz*nw, s2.wx-s2.rx*nw, ceilY-0.18, s2.wz-s2.rz*nw, C.white, 130, 3)
      end
      if i >= 376 and i <= 424 and (i % 12 == 0) then
        local carCols = { C.red, C.blue, C.amber, C.green, C.pink, C.white }
        for side = -1, 1, 2 do
          local px = s0.wx + s0.rx * (side * (hw0 + 3.6))
          local pz = s0.wz + s0.rz * (side * (hw0 + 3.6))
          local cBot = carCols[((math.floor(i / 12) + (side > 0 and 2 or 0)) % #carCols) + 1]
          local cTop = carCols[((math.floor(i / 12) + (side > 0 and 4 or 1)) % #carCols) + 1]
          r3d.add_box(px - 2.4, y0 + 3.8, pz - 2.4, px + 2.4, y0 + 4.4, pz + 2.4, steelC, steelC, concDk, concDk, 115, 61, 0)
          r3d.add_box(px - 1.9, y0 + 0.1, pz - 1.9, px + 1.9, y0 + 2.6, pz + 1.9, cBot, cBot, concDk, concDk, 115, 61, 0)
          r3d.add_box(px - 1.9, y0 + 4.4, pz - 1.9, px + 1.9, y0 + 6.9, pz + 1.9, cTop, cTop, concDk, concDk, 115, 61, 0)
        end
      end
    end

    if s0.boost or s0.launchBoost or s0.puddle then
      local ln = s0.boost and s0.boostLane or (s0.puddle and s0.puddleLane or 0.0)
      local mc = s0.launchBoost and C.gold or (s0.boost and zp.pad or C.puddle)
      local pL, pR = ln - 0.34, ln + 0.34
      local m0lx, m0lz = s0.wx + s0.rx * (pL * hw0), s0.wz + s0.rz * (pL * hw0)
      local m0rx, m0rz = s0.wx + s0.rx * (pR * hw0), s0.wz + s0.rz * (pR * hw0)
      local m1lx, m1lz = s1.wx + s1.rx * (pL * hw1), s1.wz + s1.rz * (pL * hw1)
      local m1rx, m1rz = s1.wx + s1.rx * (pR * hw1), s1.wz + s1.rz * (pR * hw1)
      r3d.add_quad(m1lx,y1+0.10,m1lz, m1rx,y1+0.10,m1rz, m0rx,y0+0.10,m0rz, m0lx,y0+0.10,m0lz, mc, 165, 3)
    end

    if i == 2 then
      local archY = y0 + 12.0
      r3d.add_box(l0x - 1.0, y0, l0z - 1.0, l0x + 0.4, archY, l0z + 0.4, C.amber, C.pole, C.pole, concDk, 190, 61, 0)
      r3d.add_box(r0x - 0.4, y0, r0z - 0.4, r0x + 1.0, archY, r0z + 1.0, C.amber, C.pole, C.pole, concDk, 190, 61, 0)
      r3d.add_quad(l0x, archY, l0z, r0x, archY, r0z, r0x, archY - 2.4, r0z, l0x, archY - 2.4, l0z, C.orange, 190, 3)
    end
  end

  r3d.add_box(56.0, 0.0, 362.0, 210.0, 44.0, 404.0, wallLt, wallSd, wallLt, concDk, 260, 61, 0)
  r3d.add_box(52.0, 44.0, 359.0, 214.0, 56.0, 407.0, roofBrn, roofBrnD, roofBrn, roofBrnD, 260, 61, 0)
  for wx = 72.0, 192.0, 24.0 do
    r3d.add_box(wx, 28.0, 361.4, wx + 11.0, 38.0, 362.2, winC, winC, winC, winC, 150, 16, 0)
    r3d.add_box(wx, 10.0, 361.4, wx + 11.0, 19.0, 362.2, winC, winC, winC, winC, 150, 16, 0)
  end
  r3d.add_box(132.0, 21.5, 334.0, 208.0, 24.0, 362.0, wallSd, wallLt, wallSd, concDk, 260, 63, 0)
  for _, px in ipairs({ 134.0, 168.0, 202.0 }) do
    r3d.add_box(px, 0.0, 335.0, px + 3.5, 21.5, 338.5, wallSd, wallSd, concB, concDk, 190, 60, 0)
  end
  r3d.add_box(144.0, 24.0, 353.0, 160.0, 27.5, 360.0, gfx.rgb(30,64,132), gfx.rgb(24,48,104), gfx.rgb(36,76,154), concDk, 140, 61, 0)
  r3d.add_box(184.0, 24.0, 353.0, 196.0, 29.0, 360.0, wallLt, wallSd, wallLt, concDk, 140, 61, 0)

  r3d.add_box(42.0, 0.0, 258.0, 92.0, 36.0, 332.0, wallLt, wallSd, wallLt, concDk, 260, 61, 0)
  r3d.add_box(39.0, 36.0, 255.0, 95.0, 46.0, 335.0, roofRed, roofRedD, roofRed, roofRedD, 260, 61, 0)
  r3d.add_box(278.0, 0.0, 274.0, 342.0, 40.0, 354.0, wallLt, wallSd, wallLt, concDk, 260, 61, 0)
  r3d.add_box(275.0, 40.0, 271.0, 345.0, 49.0, 357.0, roofGry, concDk, roofGry, concDk, 260, 61, 0)
  r3d.add_box(282.0, 0.0, 152.0, 346.0, 38.0, 244.0, wallLt, wallSd, wallLt, concDk, 260, 61, 0)
  r3d.add_box(279.0, 38.0, 149.0, 349.0, 47.0, 247.0, roofBrn, roofBrnD, roofBrn, roofBrnD, 260, 61, 0)
  r3d.add_box(196.0, 0.0, 138.0, 256.0, 34.0, 214.0, wallLt, wallSd, wallLt, concDk, 260, 61, 0)
  r3d.add_box(193.0, 34.0, 135.0, 259.0, 43.0, 217.0, roofBrn, roofBrnD, roofBrn, roofBrnD, 260, 61, 0)

  r3d.add_box(98.0, 0.0, 206.0, 136.0, 4.5, 216.0, hedgeT, hedgeC, hedgeC, concDk, 165, 61, 0)
  r3d.add_box(144.0, 0.0, 274.0, 198.0, 4.5, 284.0, hedgeT, hedgeC, hedgeC, concDk, 165, 61, 0)

  r3d.add_quad(86, 0.25, 156, 148, 0.25, 156, 148, 0.25, 108, 86, 0.25, 108, sandC, 210, 0)
  r3d.add_box(84.0, 0.0, 106.0, 150.0, 1.8, 109.0, woodA, woodB, woodDk, woodDk, 170, 61, 0)
  r3d.add_box(84.0, 0.0, 155.0, 150.0, 1.8, 158.0, woodA, woodB, woodDk, woodDk, 170, 61, 0)
  r3d.add_box(84.0, 0.0, 108.0,  87.0, 1.8, 156.0, woodA, woodB, woodDk, woodDk, 170, 61, 0)
  r3d.add_box(147.0, 0.0, 108.0, 150.0, 1.8, 156.0, woodA, woodB, woodDk, woodDk, 170, 61, 0)
  r3d.add_box(96.0, 0.0, 120.0, 110.0, 22.0, 134.0, woodA, woodB, woodDk, woodDk, 220, 61, 0)
  r3d.add_box(94.0, 22.0, 118.0, 112.0, 26.5, 136.0, C.red, roofRedD, C.red, roofRedD, 220, 61, 0)
  r3d.add_box(122.0, 0.0, 124.0, 136.0, 18.0, 138.0, woodA, woodB, woodDk, woodDk, 220, 61, 0)
  r3d.add_box(120.0, 18.0, 122.0, 138.0, 22.0, 140.0, C.blue, gfx.rgb(29,78,216), C.blue, concDk, 220, 61, 0)
  r3d.add_box(110.0, 10.0, 124.0, 122.0, 13.5, 134.0, woodB, woodDk, woodB, woodDk, 185, 63, 0)
  r3d.add_quad(96.0, 12.0, 120.0, 104.0, 12.0, 120.0, 104.0, 0.6, 110.0, 96.0, 0.6, 110.0, C.red, 180, 1)
  r3d.add_box(138.0, 0.2, 112.0, 142.5, 4.2, 116.5, C.amber, C.orange, C.amber, woodDk, 130, 61, 0)
  r3d.add_box(90.0, 0.0, 144.0, 92.5, 14.0, 146.5, woodDk, woodDk, woodDk, woodDk, 160, 61, 0)
  r3d.add_box(108.0, 0.0, 144.0, 110.5, 14.0, 146.5, woodDk, woodDk, woodDk, woodDk, 160, 61, 0)
  r3d.add_box(90.0, 13.0, 144.0, 110.5, 15.0, 146.5, C.red, C.red, C.red, woodDk, 160, 61, 0)

  for rx = 0, 340, 40 do
    local wc = ((math.floor(rx / 40)) % 2 == 0) and waterA or waterB
    r3d.add_quad(rx, -1.2, 74.0, rx + 40.0, -1.2, 74.0, rx + 40.0, -1.2, 42.0, rx, -1.2, 42.0, wc, 230, 0)
  end
  for _, bz in ipairs({ 48.0, 60.0, 72.0 }) do
    local bh = (bz == 60.0) and 17.5 or 13.5
    r3d.add_box(17.5, -1.2, bz - 1.0, 19.2, bh, bz + 1.0, C.white, steelC, C.white, concDk, 195, 61, 0)
    r3d.add_box(28.8, -1.2, bz - 1.0, 30.5, bh, bz + 1.0, C.white, steelC, C.white, concDk, 195, 61, 0)
    r3d.add_box(17.5, bh - 1.4, bz - 0.9, 30.5, bh, bz + 0.9, C.blue, steelC, C.blue, concDk, 195, 63, 0)
  end

  r3d.add_box(42.0, 0.0, 214.0, 56.0, 7.5, 224.0, C.amber, concDk, C.amber, concDk, 175, 61, 0)
  r3d.add_box(236.0, 0.0, 304.0, 256.0, 6.5, 314.0, concB, C.amber, concDk, concDk, 175, 61, 0)

  local treePts = {
    { 54, 78 }, { 112, 76 }, { 174, 76 }, { 228, 76 }, { 324, 76 },
    { 76, 36 }, { 148, 36 }, { 216, 36 }, { 318, 36 },
    { 46, 178 }, { 166, 146 }, { 268, 256 },
  }
  for _, tp in ipairs(treePts) do
    local tx, tz = tp[1], tp[2]
    r3d.add_box(tx - 1.4, 0.0, tz - 1.4, tx + 1.4, 11.0, tz + 1.4, woodDk, woodDk, woodDk, woodDk, 160, 60, 0)
    r3d.add_box(tx - 6.5, 10.5, tz - 6.5, tx + 6.5, 21.5, tz + 6.5, hedgeT, hedgeC, hedgeC, hedgeC, 185, 61, 0)
  end

  for ix = 0, 8 do
    local x0, x1 = ix * 42.0, (ix + 1) * 42.0
    for iz = 0, 9 do
      local z0, z1 = iz * 42.0, (iz + 1) * 42.0
      local skip = (iz == 1) or (ix == 1 and iz == 5) or (ix == 5 and (iz == 7 or iz == 8))
      if not skip then
        local fc = (iz == 0) and (((ix + iz) % 2 == 0) and meadowA or meadowB) or (((ix + iz) % 2 == 0) and lawnA or lawnB)
        r3d.add_quad(x0, 0, z1, x1, 0, z1, x1, 0, z0, x0, 0, z0, fc, 230, 0)
      end
    end
  end
  for ix = 0, 8 do
    local x0, x1 = ix * 42.0, (ix + 1) * 42.0
    r3d.add_quad(x0, 0, 84, x1, 0, 84, x1, 0, 74, x0, 0, 74, lawnA, 230, 0)
  end

  mapPts = {}
  for i = 1, NUM_SEGS do
    local s = segs[i]
    mapPts[i] = {
      x = 554 + (s.wx / 380.0) * 68,
      y = 75  - (s.wz / 420.0) * 62,
    }
  end
  if r3d.set_fog then r3d.set_fog(42.0, 0.28, 196) end
end

local function buildZoomies3D()
  use3d = true
  SEG_LEN = 480
  NUM_SEGS = 480
  TRACK_LEN = NUM_SEGS * SEG_LEN
  boxSegs = { 16, 58, 98, 138, 178, 218, 258, 296, 336, 378, 418, 456 }
  if r3d.set_res then r3d.set_res(res3dMode) end
  r3d.clear()

  local function wrapAngle(a)
    while a > math.pi do a = a - 2 * math.pi end
    while a < -math.pi do a = a + 2 * math.pi end
    return a
  end

  local function catmull(p0, p1, p2, p3, t)
    local t2, t3 = t * t, t * t * t
    local function cr(a, b, c, d)
      return 0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3)
    end
    return cr(p0[1], p1[1], p2[1], p3[1]), cr(p0[2], p1[2], p2[2], p3[2]), cr(p0[3], p1[3], p2[3], p3[3])
  end

  -- 1) Grosser 320x360x140 Mario-Kart Wohnzimmer-Rundkurs (56 Kontrollpunkte, ~2 Min/Runde)
  local cps = {
    -- Sektor 1: Teppich-Startgerade (+Z) -> Ostkurve
    { 166.0,  0.0, 118.0 },
    { 166.0,  0.0, 160.0 },
    { 166.0,  0.0, 202.0 },
    { 178.0,  0.0, 240.0 },
    { 214.0,  0.0, 256.0 },
    { 256.0,  0.0, 248.0 },
    { 280.0,  0.0, 218.0 },
    -- Sektor 2: Dobby TV-Lowboard Tunnel (X=282, Z=216->126, Decke Y=20)
    { 282.0,  0.0, 176.0 },
    { 282.0,  0.0, 134.0 },
    { 264.0,  0.0,  94.0 },
    { 232.0,  0.0,  54.0 },
    { 190.0,  0.0,  32.0 },
    { 144.0,  0.0,  28.0 },
    {  98.0,  0.0,  34.0 },
    {  64.0,  0.0,  58.0 },
    -- Sektor 3: West Sofa-Unterwelt Tunnel (X=56, Z=60->205, Decke Y=21) -> Nordschleife unterm Esstisch
    {  56.0,  0.0, 100.0 },
    {  56.0,  0.0, 144.0 },
    {  56.0,  0.0, 188.0 },
    {  58.0,  0.0, 232.0 },
    {  76.0,  0.0, 276.0 },
    { 110.0,  0.0, 316.0 },
    { 154.0,  0.0, 328.0 },
    { 196.0,  0.0, 310.0 },
    { 232.0,  0.0, 292.0 },
    -- Sektor 4: Rampe #1 -> Eiche-Esstisch Skyway (Platte Y=30.0, Fahrbahn Y=32.0)
    { 288.0,  4.5, 296.0 },
    { 304.0, 16.5, 324.0 },
    { 285.0, 28.5, 349.0 },
    { 228.0, 32.0, 348.0 },
    { 188.0, 32.0, 334.0 },
    { 144.0, 32.0, 315.0 },
    { 134.0, 32.0, 288.0 },
    { 156.0, 32.0, 260.0 },
    { 216.0, 32.0, 256.0 },
    -- Sektor 5: Rampe #2 -> TV-Lowboard & Plattenspieler (Platte Y=32.5, Fahrbahn Y=35.0)
    { 248.0, 33.2, 244.0 },
    { 278.0, 34.8, 214.0 },
    { 286.0, 35.0, 172.0 },
    { 286.0, 35.0, 130.0 },
    -- Sektor 6: Rampe #3 -> Standlautsprecher (Box Y=43.8, Fahrbahn Y=46.0, Mega-Sprung)
    { 288.0, 42.5,  92.0 },
    { 286.0, 46.0,  56.0 },
    -- Sektor 7: Balkonfenster-Skyway (Z=26..36, Y=44->31 am Katzenbett vorbei)
    { 256.0, 44.5,  30.0 },
    { 212.0, 40.0,  28.0 },
    { 168.0, 36.8,  28.0 },
    { 124.0, 33.5,  30.0 },
    {  84.0, 30.5,  44.0 },
    -- Sektor 8: Rotes L-Sofa (Y=26.8, Fahrbahn Y=29.0) -> Abfahrtsrampe #4 (Z>228) -> Start
    {  58.0, 29.0,  78.0 },
    {  56.0, 29.0, 120.0 },
    {  56.0, 29.0, 164.0 },
    {  56.0, 29.0, 206.0 },
    {  64.0, 28.8, 251.0 },
    {  92.0, 25.0, 261.0 },
    { 128.0, 13.5, 231.0 },
    { 124.0,  2.0, 182.0 },
    {  96.0,  0.0, 136.0 },
    {  98.0,  0.0,  93.0 },
    { 131.0,  0.0,  72.0 },
    { 156.0,  0.0,  82.0 },
  }

  local m = #cps
  segs = {}
  boxRespawn = {}
  vacuums = {}
  dynObs = {}
  for i = 1, NUM_SEGS do
    local f = ((i - 1) / NUM_SEGS) * m
    local idx = math.floor(f)
    local t = f - idx
    local p0 = cps[((idx - 1) % m) + 1]
    local p1 = cps[(idx % m) + 1]
    local p2 = cps[((idx + 1) % m) + 1]
    local p3 = cps[((idx + 2) % m) + 1]
    local wx, wy, wz = catmull(p0, p1, p2, p3, t)
    local zId, tun = 1, 0
    if i <= 48 then
      zId = 1
    elseif i <= 80 then
      zId = 2
      if i >= 51 and i <= 72 then tun = 2 end
    elseif i <= 198 then
      zId = 3
      if i >= 121 and i <= 152 then tun = 1 end
    elseif i <= 280 then
      zId = 4
    elseif i <= 314 then
      zId = 5
    elseif i <= 336 then
      zId = 6
    elseif i <= 374 then
      zId = 7
    else
      zId = 8
    end
    segs[i] = {
      wx = clamp(wx, 10.0, 310.0),
      wy = math.max(0.0, wy),
      wz = clamp(wz, 10.0, 352.0),
      hw = 6.0,
      tx = 0, ty = 0, tz = 1, rx = 1, rz = 0, yaw = 0,
      ds = 4.8, dYaw = 0,
      curve = 0, y = wy * 25.0,
      propL = 0, propR = 0,
      boost = false, boostLane = 0,
      puddle = false, puddleLane = 0,
      jumpRamp = false, rampLane = 0,
      hasBoxes = false, zone = zId, tunnel = tun,
    }
  end

  for i = 1, NUM_SEGS do
    local nxt = segs[(i % NUM_SEGS) + 1]
    local cur = segs[i]
    local dx, dy, dz = nxt.wx - cur.wx, nxt.wy - cur.wy, nxt.wz - cur.wz
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    if len < 0.001 then len = 1.0 end
    cur.ds = len
    cur.tx, cur.ty, cur.tz = dx / len, dy / len, dz / len
    local hLen = math.sqrt(dx * dx + dz * dz)
    if hLen < 0.001 then hLen = 1.0 end
    cur.rx = dz / hLen
    cur.rz = -dx / hLen
    cur.yaw = math.atan(dx, dz)
  end
  for i = 1, NUM_SEGS do
    local nxt = segs[(i % NUM_SEGS) + 1]
    local dYaw = wrapAngle(nxt.yaw - segs[i].yaw)
    segs[i].dYaw = dYaw
    segs[i].curve = clamp(dYaw * 24.0, -4.4, 4.4)
  end

  for _, bi in ipairs(boxSegs) do
    segs[bi].hasBoxes = true
  end
  for _, bs in ipairs({
    {10, 0.0}, {62, 0.25}, {108, -0.25}, {146, 0.0}, {192, 0.25},
    {244, 0.0}, {292, -0.25}, {352, 0.0}, {396, 0.25}, {448, 0.0},
  }) do
    segs[bs[1]].boost = true; segs[bs[1]].boostLane = bs[2]
  end
  for _, rs in ipairs({ {214, 0.0}, {284, 0.0}, {326, 0.0}, {414, 0.0} }) do
    segs[rs[1]].jumpRamp = true; segs[rs[1]].rampLane = rs[2]
  end
  for _, ps in ipairs({ {88, -0.35}, {266, 0.32}, {388, -0.30} }) do
    segs[ps[1]].puddle = true; segs[ps[1]].puddleLane = ps[2]
  end
  vacuums = {
    { seg = 66,  z = 65.5 * SEG_LEN,  phase = 0.8, alertedLap = 0 },
    { seg = 134, z = 133.5 * SEG_LEN, phase = 2.4, alertedLap = 0 },
  }

  -- 2) Early-Z-Reihenfolge: ZUERST Strecke + Moebel
  local wallC    = gfx.rgb(236, 235, 232)
  local wallSide = gfx.rgb(220, 220, 222)
  local ceilC    = gfx.rgb(244, 246, 250)
  local oakA     = gfx.rgb(214, 182, 138)
  local oakB     = gfx.rgb(196, 164, 120)
  local whiteCab = gfx.rgb(240, 244, 248)
  local whiteSh  = gfx.rgb(208, 214, 224)
  local darkLeg  = gfx.rgb(34, 42, 54)

  -- 2a) Breite 3D-Fahrbahn (hw=6.0 => 12.0 breit!) + gestrichelte Mittellinie + flache Curbs + Kurven-Chevrons
  local hw = 6.0
  local rampColA, rampColB = gfx.rgb(214,154,84), gfx.rgb(188,128,64)
  local railC = gfx.rgb(245, 158, 11)
  local pilColA, pilColB = gfx.rgb(112, 82, 54), gfx.rgb(88, 64, 42)
  for i = 1, NUM_SEGS do
    local s0 = segs[i]
    local s1 = segs[(i % NUM_SEGS) + 1]
    local y0, y1 = s0.wy + 0.45, s1.wy + 0.45
    local l0x, l0z = s0.wx - s0.rx * hw, s0.wz - s0.rz * hw
    local r0x, r0z = s0.wx + s0.rx * hw, s0.wz + s0.rz * hw
    local l1x, l1z = s1.wx - s1.rx * hw, s1.wz - s1.rz * hw
    local r1x, r1z = s1.wx + s1.rx * hw, s1.wz + s1.rz * hw

    local isRamp = math.abs(y1 - y0) > 0.22
    local alt = (i % 2 == 0)
    local zp = C.z5Pal[s0.zone or 1] or C.z5Pal[1]
    local rdCol = isRamp and (alt and rampColA or rampColB) or (alt and zp.rA or zp.rB)
    if i <= 2 then rdCol = C.white end
    local cuCol = isRamp and railC or (alt and zp.cA or zp.cB)

    -- Hauptfahrbahn (maxDist = 205, twoSided = 1)
    r3d.add_quad(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, rdCol, 205, 1)

    -- Gestrichelte weisse Mittellinie (0.36 breit, maxDist = 135)
    if alt then
      local cl0x, cl0z = s0.wx - s0.rx * 0.18, s0.wz - s0.rz * 0.18
      local cr0x, cr0z = s0.wx + s0.rx * 0.18, s0.wz + s0.rz * 0.18
      local cl1x, cl1z = s1.wx - s1.rx * 0.18, s1.wz - s1.rz * 0.18
      local cr1x, cr1z = s1.wx + s1.rx * 0.18, s1.wz + s1.rz * 0.18
      r3d.add_quad(cl1x,y1+0.05,cl1z, cr1x,y1+0.05,cr1z, cr0x,y0+0.05,cr0z, cl0x,y0+0.05,cl0z, C.white, 135, 1)
    end

    -- Niedrige Curbs (cw = 0.75, ch = 0.38 / 0.75, maxDist = 130)
    local ch = isRamp and 0.75 or 0.38
    local cw = 0.75
    local lo0x, lo0z = l0x - s0.rx * cw, l0z - s0.rz * cw
    local ro0x, ro0z = r0x + s0.rx * cw, r0z + s0.rz * cw
    local lo1x, lo1z = l1x - s1.rx * cw, l1z - s1.rz * cw
    local ro1x, ro1z = r1x + s1.rx * cw, r1z + s1.rz * cw
    r3d.add_quad(lo1x,y1+ch,lo1z, l1x,y1,l1z, l0x,y0,l0z, lo0x,y0+ch,lo0z, cuCol, 130, 1)
    r3d.add_quad(r1x,y1,r1z, ro1x,y1+ch,ro1z, ro0x,y0+ch,ro0z, r0x,y0,r0z, cuCol, 130, 1)

    -- Leuchtende gelb/orange Kurven-Chevrons aussen an Kurven (flags = 2, maxDist = 155)
    if (i % 4 == 0) and math.abs(s0.dYaw) > 0.055 then
      local side = (s0.dYaw > 0) and -1 or 1
      local cx = s0.wx + s0.rx * (side * (hw + 1.8))
      local cz = s0.wz + s0.rz * (side * (hw + 1.8))
      local p0x, p0z = cx - s0.rx * 1.15, cz - s0.rz * 1.15
      local p1x, p1z = cx + s0.rx * 1.15, cz + s0.rz * 1.15
      local chCol = ((math.floor(i / 4)) % 2 == 0) and C.amber or C.orange
      r3d.add_quad(p0x, y0 + 3.4, p0z, p1x, y0 + 3.4, p1z, p1x, y0 + 0.8, p1z, p0x, y0 + 0.8, p0z, chCol, 155, 2)
    end

    -- Schlanke Stuetzpfeiler nur unter freien Rampen (nie ueber Fahrbahn oder Moebel!)
    if (i % 12 == 0) and s0.wy > 2.0 and s0.tunnel == 0 and ((s0.zone == 4 and s0.wx > 238) or (s0.zone == 8 and s0.wx > 105 and s0.wz < 245)) then
      r3d.add_box(l0x - 0.35, 0.0, l0z - 0.35, l0x + 0.35, y0 - 0.15, l0z + 0.35, pilColA, pilColA, pilColB, pilColB, 145, 60, 0)
      r3d.add_box(r0x - 0.35, 0.0, r0z - 0.35, r0x + 0.35, y0 - 0.15, r0z + 0.35, pilColA, pilColA, pilColB, pilColB, 145, 60, 0)
    end

    -- Boost / Sprungrampe / Pfuetze als 3D-Bodenmarkierung
    if s0.boost or s0.jumpRamp or s0.puddle then
      local ln = s0.jumpRamp and s0.rampLane or (s0.boost and s0.boostLane or s0.puddleLane)
      local mc = s0.jumpRamp and C.rampGold or (s0.boost and zp.pad or C.puddle)
      local pL, pR = ln - 0.30, ln + 0.30
      local m0lx, m0lz = s0.wx + s0.rx * (pL * hw), s0.wz + s0.rz * (pL * hw)
      local m0rx, m0rz = s0.wx + s0.rx * (pR * hw), s0.wz + s0.rz * (pR * hw)
      local m1lx, m1lz = s1.wx + s1.rx * (pL * hw), s1.wz + s1.rz * (pL * hw)
      local m1rx, m1rz = s1.wx + s1.rx * (pR * hw), s1.wz + s1.rz * (pR * hw)
      r3d.add_quad(m1lx,y1+0.09,m1lz, m1rx,y1+0.09,m1rz, m0rx,y0+0.09,m0rz, m0lx,y0+0.09,m0lz, mc, 165, 3)
    end

    -- Start-/Zielbogen hoch & frei bei Segment 2
    if i == 2 then
      local archY = y0 + 13.5
      r3d.add_box(l0x - 1.2, y0, l0z - 1.2, l0x + 0.4, archY, l0z + 0.4, C.amber, C.pole, C.pole, darkLeg, 190, 61, 0)
      r3d.add_box(r0x - 0.4, y0, r0z - 0.4, r0x + 1.2, archY, r0z + 1.2, C.amber, C.pole, C.pole, darkLeg, 190, 61, 0)
      r3d.add_quad(l0x, archY, l0z, r0x, archY, r0z, r0x, archY - 2.6, r0z, l0x, archY - 2.6, l0z, C.t3Arch, 190, 1)
    end
  end

  -- 2b) Proportionale Wohnzimmer-Moebel im 320x360x140-Massstab (>=2.0 unter Fahrbahn, >=20.0 Tunnelhoehe)
  -- Rotes L-Ecksofa (Tunnel Y=0..21.0, Sitzflaeche Y=21.0..26.8, Lehne X=24..34 klar frei von X=56+-6!)
  local sofaTop = gfx.rgb(185, 28, 28)
  local sofaSd  = gfx.rgb(142, 20, 24)
  local sofaBot = gfx.rgb(92, 14, 18)
  local pilTop  = gfx.rgb(220, 38, 38)
  local pilSd   = gfx.rgb(165, 24, 28)
  for _, lg in ipairs({ {24.5,65.0}, {24.5,211.0}, {77.5,65.0}, {77.5,211.0}, {93.5,65.0}, {93.5,93.0} }) do
    r3d.add_box(lg[1], 0.0, lg[2], lg[1]+3.5, 21.0, lg[2]+3.5, darkLeg, darkLeg, darkLeg, darkLeg, 180, 60, 0)
  end
  r3d.add_box(24.0, 21.0, 64.0, 82.0, 26.8, 216.0, sofaTop, sofaSd, sofaSd, sofaBot, 0, 63, 0)
  r3d.add_box(82.0, 21.0, 64.0, 98.0, 26.8,  98.0, sofaTop, sofaSd, sofaSd, sofaBot, 0, 63, 0)
  r3d.add_box(24.0, 26.8, 64.0, 34.0, 42.0, 216.0, sofaTop, sofaSd, sofaSd, sofaBot, 0, 61, 0)
  for _, pz in ipairs({ 82.0, 114.0, 148.0, 184.0 }) do
    r3d.add_box(34.0, 26.8, pz, 41.5, 37.5, pz + 18.0, pilTop, pilSd, pilTop, sofaBot, 115, 61, 0)
  end
  r3d.add_box(83.0, 26.8, 65.0, 96.0, 33.5, 72.0, pilTop, pilSd, pilTop, sofaBot, 115, 61, 0)

  -- Eiche-Esstisch (X=124..234, Z=250..348, Platte Y=27.5..30.0 => Skyway Y=32.45 klar darueber!)
  for _, lg in ipairs({ {126.0,252.0}, {228.0,252.0}, {126.0,342.0}, {228.0,342.0} }) do
    r3d.add_box(lg[1], 0.0, lg[2], lg[1]+4.0, 27.5, lg[2]+4.0, darkLeg, darkLeg, darkLeg, darkLeg, 190, 60, 0)
  end
  r3d.add_box(124.0, 27.5, 250.0, 234.0, 30.0, 348.0, gfx.rgb(224,186,136), gfx.rgb(186,144,96), gfx.rgb(198,156,106), gfx.rgb(142,106,68), 0, 63, 0)
  -- Dunkle Esszimmer-Stuehle westlich aussen am Tisch (X=117..122, klar frei von Fahrbahn X>=134!)
  for _, cz in ipairs({ 272.0, 310.0 }) do
    r3d.add_box(117.0, 0.0, cz, 122.0, 38.0, cz + 14.0, darkLeg, darkLeg, darkLeg, darkLeg, 125, 61, 0)
  end
  -- Karaffe & Wasserglas mittig in der Esstisch-Schleife (X~180, Z~294)
  r3d.add_box(176.0, 30.0, 290.0, 181.0, 38.5, 295.0, gfx.rgb(125,211,252), gfx.rgb(56,189,248), gfx.rgb(56,189,248), darkLeg, 140, 61, 0)
  r3d.add_box(184.0, 30.0, 292.0, 187.5, 34.8, 295.5, gfx.rgb(186,230,253), gfx.rgb(125,211,252), gfx.rgb(125,211,252), darkLeg, 130, 61, 0)

  -- Ostwand (X=320): Dobby TV-Lowboard-Tunnel (Decke Y=20.0, Platte Y=32.5), Plattenspieler, AVR, Wand-TV, Portraet & Standlautsprecher!
  local spkBlk = gfx.rgb(32, 36, 44)
  local spkSd  = gfx.rgb(48, 54, 66)
  local spkCon = gfx.rgb(78, 86, 100)
  local cubeGrey = gfx.rgb(132, 142, 156)
  local cubeDk   = gfx.rgb(98, 108, 122)
  -- Linke Standbox hinten rechts (X=292..318, Z=256..280)
  r3d.add_box(292.0, 0.0, 256.0, 318.0, 68.0, 280.0, spkSd, spkBlk, spkSd, spkBlk, 0, 53, 0)
  for ci = 0, 2 do
    r3d.add_box(291.2, 12.0 + ci * 16.0, 262.0, 292.0, 23.0 + ci * 16.0, 274.0, spkCon, spkCon, spkCon, spkCon, 160, 4, 0)
    r3d.add_box(290.8, 15.0 + ci * 16.0, 265.0, 291.2, 20.0 + ci * 16.0, 271.0, C.silver, C.silver, C.silver, C.silver, 125, 4, 0)
  end
  -- Weisses TV-Lowboard ueber Dobby-Tunnel (Beine X=248..256 & 306..314, Tunnel X=256..306, Decke Y=20.0, Top Y=32.5!)
  r3d.add_box(248.0, 0.0, 126.0, 256.0, 20.0, 218.0, whiteCab, whiteCab, whiteSh, whiteSh, 190, 60, 0)
  r3d.add_box(306.0, 0.0, 126.0, 314.0, 20.0, 218.0, whiteCab, whiteCab, whiteSh, whiteSh, 190, 60, 0)
  r3d.add_box(248.0, 20.0, 126.0, 314.0, 32.5, 218.0, whiteCab, whiteCab, whiteSh, whiteSh, 0, 63, 0)
  -- Graue Aufbewahrungsboxen im TV-Lowboard
  for _, bz in ipairs({ 142.0, 174.0 }) do
    r3d.add_box(246.6, 21.5, bz, 248.2, 30.5, bz + 24.0, cubeGrey, cubeGrey, cubeDk, cubeDk, 120, 4, 0)
  end
  -- Plattenspieler (Plattenteller & Tonarm), Fotorahmen & AVR auf dem Lowboard (X=298..314)
  r3d.add_box(298.0, 32.5, 168.0, 314.0, 38.5, 198.0, darkLeg, gfx.rgb(72,82,98), gfx.rgb(72,82,98), darkLeg, 165, 61, 0)
  r3d.add_box(300.0, 38.5, 171.0, 312.0, 40.5, 195.0, gfx.rgb(20,24,32), gfx.rgb(168,182,204), gfx.rgb(168,182,204), darkLeg, 150, 61, 0)
  r3d.add_box(301.5, 40.5, 174.0, 310.5, 41.2, 192.0, C.silver, C.silverDk, C.silverDk, darkLeg, 115, 61, 0)
  r3d.add_box(302.0, 41.2, 190.5, 308.0, 42.0, 192.2, C.gold, C.gold, C.gold, C.gold, 110, 61, 0)
  r3d.add_box(298.0, 32.5, 134.0, 314.0, 41.0, 158.0, spkBlk, spkSd, spkSd, spkBlk, 165, 61, 0)
  r3d.add_box(301.0, 41.0, 156.0, 304.5, 47.0, 162.0, whiteCab, whiteCab, whiteSh, darkLeg, 110, 61, 0)
  -- Zweitueriger weisser Schrank rechts vom TV (X=304..319, Z=86..118, frei von Rampe X=288+-6)
  r3d.add_box(304.0, 0.0, 86.0, 319.0, 84.0, 118.0, whiteCab, whiteSh, whiteCab, darkLeg, 185, 53, 0)
  r3d.add_box(303.4, 10.0, 101.2, 304.1, 78.0, 102.8, cubeGrey, cubeGrey, cubeGrey, cubeGrey, 130, 4, 0)
  -- Grosser Wand-TV (Rahmen + dunkles Panel) & Pop-Art Portraet an der Ostwand
  r3d.add_box(315.5, 52.0, 132.0, 319.5, 102.0, 210.0, spkBlk, gfx.rgb(22,30,44), spkBlk, spkBlk, 0, 53, 0)
  r3d.add_box(314.9, 55.0, 136.0, 315.5,  99.0, 206.0, gfx.rgb(34,48,72), gfx.rgb(30,41,59), gfx.rgb(34,48,72), darkLeg, 200, 4, 0)
  r3d.add_box(316.5, 54.0, 224.0, 319.5,  94.0, 256.0, darkLeg, gfx.rgb(249,115,22), darkLeg, darkLeg, 185, 53, 0)
  r3d.add_box(315.8, 59.0, 228.0, 316.5,  89.0, 252.0, gfx.rgb(236,72,153), gfx.rgb(250,204,21), gfx.rgb(20,184,166), gfx.rgb(59,130,246), 175, 4, 0)
  -- Standlautsprecher fuer Mega-Sprung (X=272..314, Z=40..64, Top Y=43.8 => Fahrbahn Y=46.45!)
  r3d.add_box(272.0, 0.0, 40.0, 314.0, 43.8, 64.0, spkSd, spkBlk, spkSd, spkBlk, 0, 53, 0)
  for ci = 0, 2 do
    r3d.add_box(271.2, 8.0 + ci * 11.5, 46.0, 272.0, 16.5 + ci * 11.5, 58.0, spkCon, spkCon, spkCon, spkCon, 160, 4, 0)
    r3d.add_box(270.8, 10.5 + ci * 11.5, 48.5, 271.2, 14.0 + ci * 11.5, 55.5, C.silver, C.silver, C.silver, C.silver, 125, 4, 0)
  end

  -- Westwand (X=0): 3 hohe weisse Buecherregale (X=0.5..14) + Stehlampe + Balkonfensterbank/Katzenbett + Snowboard-Deckenlampe (Y=128)
  r3d.add_box(0.5, 0.0, 40.0, 14.0, 118.0, 220.0, whiteCab, whiteCab, whiteSh, whiteSh, 0, 57, 0)
  for shelfY = 24.0, 96.0, 24.0 do
    r3d.add_box(13.2, shelfY, 44.0, 15.0, shelfY + 1.8, 216.0, whiteSh, whiteSh, whiteSh, whiteSh, 175, 63, 0)
  end
  local bCols = { gfx.rgb(239,68,68), gfx.rgb(20,184,166), gfx.rgb(250,204,21), gfx.rgb(59,130,246) }
  for bi = 0, 7 do
    local bz = 48.0 + bi * 21.0
    local bc = bCols[(bi % #bCols) + 1]
    r3d.add_box(11.5, 49.0 + (bi % 2) * 24.0, bz, 14.8, 66.0 + (bi % 2) * 24.0, bz + 12.0, bc, bc, whiteSh, bc, 165, 61, 0)
  end
  r3d.add_box(10.0, 0.0, 234.0, 16.0, 86.0, 240.0, gfx.rgb(250,204,21), darkLeg, darkLeg, darkLeg, 170, 61, 0)

  -- Balkonfensterbank & Katzenbett (Z=0.5..13.0, weit suedlich der Balkon-Skyway Z=28!)
  r3d.add_box(60.0, 26.0, 0.5, 256.0, 29.0, 10.0, whiteCab, whiteSh, whiteCab, whiteSh, 220, 47, 0)
  r3d.add_box(142.0, 29.0, 1.5, 178.0, 36.0, 13.0, gfx.rgb(30,64,132), gfx.rgb(24,48,104), gfx.rgb(36,76,154), darkLeg, 195, 47, 0)

  -- Snowboard-Deckenlampe (Y=128)
  r3d.add_box(108.0, 126.5, 166.0, 212.0, 129.0, 184.0, gfx.rgb(236,72,153), gfx.rgb(14,165,233), gfx.rgb(249,115,22), gfx.rgb(20,184,166), 0, 63, 0)
  r3d.add_box(130.0, 129.0, 172.0, 138.0, 140.0, 178.0, darkLeg, darkLeg, darkLeg, darkLeg, 210, 60, 0)
  r3d.add_box(182.0, 129.0, 172.0, 190.0, 140.0, 178.0, darkLeg, darkLeg, darkLeg, darkLeg, 210, 60, 0)
  for bi = 0, 3 do
    local bx = 122.0 + bi * 22.0
    r3d.add_box(bx, 122.0, 173.0, bx + 4.5, 126.5, 177.0, gfx.rgb(254,240,138), gfx.rgb(250,204,21), gfx.rgb(250,204,21), gfx.rgb(254,240,138), 0, 63, 2)
  end

  -- Gitarre, Motorikschleife & Baeren-Spielzeugkorb oestlich neben dem Teppich (X=196..216, Z=108..176)
  r3d.add_box(196.0, 0.0, 108.0, 212.0, 8.5, 122.0, gfx.rgb(180,134,82), gfx.rgb(146,102,58), gfx.rgb(146,102,58), darkLeg, 175, 61, 0)
  r3d.add_box(200.0, 8.5, 111.0, 208.0, 13.5, 119.0, gfx.rgb(162,102,54), gfx.rgb(138,84,42), gfx.rgb(138,84,42), darkLeg, 165, 61, 0)
  r3d.add_box(203.0, 0.0, 132.0, 213.0, 11.0, 142.0, gfx.rgb(204,132,64), gfx.rgb(168,104,48), gfx.rgb(168,104,48), darkLeg, 175, 61, 0)
  r3d.add_box(206.5, 11.0, 135.5, 209.5, 23.0, 138.5, darkLeg, gfx.rgb(120,76,40), gfx.rgb(120,76,40), darkLeg, 175, 61, 0)
  -- Bunte Holz-Motorikschleife neben dem Korb
  r3d.add_box(198.0, 0.0, 152.0, 212.0, 2.5, 168.0, oakB, oakA, oakB, darkLeg, 115, 61, 0)
  r3d.add_box(200.0, 2.5, 155.0, 203.5, 11.5, 158.5, C.red, C.red, C.amber, darkLeg, 110, 61, 0)
  r3d.add_box(205.5, 2.5, 160.0, 209.5, 13.5, 164.0, C.blue, C.blue, C.padCyan, darkLeg, 110, 61, 0)

  -- Grosser Geometrie-Wohnzimmerteppich unter der Startgeraden (Y=0.10..0.19)
  r3d.add_quad(124,0.18,184, 208,0.18,184, 208,0.18,166, 124,0.18,166, gfx.rgb(218,118,118), 185, 0)
  r3d.add_quad(124,0.18,142, 208,0.18,142, 208,0.18,124, 124,0.18,124, gfx.rgb(78,168,172), 185, 0)
  r3d.add_quad(124,0.19,162, 154,0.19,154, 154,0.19,144, 124,0.19,152, gfx.rgb(236,196,120), 140, 0)
  r3d.add_quad(178,0.19,206, 208,0.19,198, 208,0.19,188, 178,0.19,196, gfx.rgb(236,196,120), 140, 0)
  r3d.add_quad(118,0.10,218, 214,0.10,218, 214,0.10,92, 118,0.10,92, gfx.rgb(154,174,186), 0, 0)

  -- 2c) Raumhuelle ZULETZT: 8x9 Parkett (je 40x40), Waende & Balkon-Aussicht (Z=-6.0 & -2.5)
  for ix = 0, 7 do
    local x0, x1 = ix * 40.0, (ix + 1) * 40.0
    for iz = 0, 8 do
      local z0, z1 = iz * 40.0, (iz + 1) * 40.0
      local fc = ((ix + iz) % 2 == 0) and oakA or oakB
      r3d.add_quad(x0,0,z1, x1,0,z1, x1,0,z0, x0,0,z0, fc, 0, 0)
    end
  end
  r3d.add_quad(0,140,0, 320,140,0, 320,140,360, 0,140,360, ceilC, 0, 0)
  r3d.add_quad(0,140,0, 0,140,360, 0,0,360, 0,0,0, wallSide, 0, 0)
  r3d.add_quad(320,140,360, 320,140,0, 320,0,0, 320,0,360, wallSide, 0, 0)
  r3d.add_quad(0,140,360, 320,140,360, 320,0,360, 0,0,360, wallC, 0, 0)
  r3d.add_quad(56,140,0, 0,140,0, 0,0,0, 56,0,0, wallC, 0, 0)
  r3d.add_quad(260,29,0, 56,29,0, 56,0,0, 260,0,0, wallC, 0, 0)
  r3d.add_quad(320,140,0, 56,140,0, 56,112,0, 320,112,0, wallC, 0, 0)
  r3d.add_quad(320,112,0, 260,112,0, 260,0,0, 320,0,0, wallC, 0, 0)
  -- Balkontuer-Sprossen & Balkon-Moebel draussen (Z=-4.5)
  r3d.add_quad(120,112,0.4, 123,112,0.4, 123,29,0.4, 120,29,0.4, whiteCab, 220, 1)
  r3d.add_quad(196,112,0.4, 199,112,0.4, 199,29,0.4, 196,29,0.4, whiteCab, 220, 1)
  local skyC  = gfx.rgb(104, 186, 250)
  local roofC = gfx.rgb(212, 106, 72)
  local treeC = gfx.rgb(74, 164, 72)
  r3d.add_quad(260,112,-6.0, 56,112,-6.0, 56,58,-6.0, 260,58,-6.0, skyC, 0, 2)
  r3d.add_quad(260,58,-6.0, 56,58,-6.0, 56,29,-6.0, 260,29,-6.0, roofC, 0, 2)
  r3d.add_quad(196,52,-2.5, 128,52,-2.5, 128,29,-2.5, 196,29,-2.5, treeC, 0, 2)
  r3d.add_quad(146,40,-4.5, 174,40,-4.5, 174,36,-4.5, 146,36,-4.5, spkSd, 220, 2)
  r3d.add_quad(134,46,-4.5, 142,46,-4.5, 142,32,-4.5, 134,32,-4.5, darkLeg, 220, 2)
  r3d.add_quad(178,46,-4.5, 186,46,-4.5, 186,32,-4.5, 178,32,-4.5, darkLeg, 220, 2)

  -- Minimap exakt auf den 320x360-Wohnzimmergrundriss abbilden
  mapPts = {}
  for i = 1, NUM_SEGS do
    local s = segs[i]
    mapPts[i] = {
      x = 556 + (s.wx / 320.0) * 64,
      y = 74  - (s.wz / 360.0) * 62,
    }
  end
  if r3d.set_fog then r3d.set_fog(28.0, 0.38, 178) end
end

local function buildTrack()
  ensureTrackAssets(trackIdx)
  if trackIdx == 6 and r3d ~= nil then
    buildOuting3D()
    return
  elseif trackIdx == 5 and r3d ~= nil then
    buildZoomies3D()
    return
  end
  use3d = false
  SEG_LEN = 135
  NUM_SEGS = 400
  TRACK_LEN = NUM_SEGS * SEG_LEN
  boxSegs = { 32, 92, 160, 228, 296, 360 }
  segs = {}
  boxRespawn = {}
  vacuums = {}
  dynObs = {}
  for i = 1, NUM_SEGS do
    segs[i] = {
      curve = 0, y = 0, propL = 0, propR = 0,
      boost = false, boostLane = 0,
      puddle = false, puddleLane = 0,
      jumpRamp = false, rampLane = 0,
      hasBoxes = false,
      zone = 1, tunnel = 0,
    }
  end

  local function setElev(a, b, y0, y1)
    local len = math.max(1, b - a)
    for i = a, b do
      local t = (i - a) / len
      local ease = 0.5 - 0.5 * math.cos(math.pi * t)
      local idx = ((i - 1) % NUM_SEGS) + 1
      segs[idx].y = y0 + (y1 - y0) * ease
    end
  end

  local function setZone(a, b, zId, tun)
    for i = a, b do
      local idx = ((i - 1) % NUM_SEGS) + 1
      segs[idx].zone = zId
      segs[idx].tunnel = tun or 0
    end
  end

  local function setRange(a, b, curve, hillAmp)
    local len = math.max(1, b - a)
    for i = a, b - 1 do
      local t = (i - a) / len
      local tri = (t < 0.5) and (t * 2.0) or ((1.0 - t) * 2.0)
      local ease = 0.5 - 0.5 * math.cos(math.pi * tri)
      local idx = ((i - 1) % NUM_SEGS) + 1
      segs[idx].curve = curve * ease
      if math.abs(hillAmp) > 0.1 then
        segs[idx].y = math.sin(t * math.pi) * hillAmp
      end
    end
  end

  if trackIdx == 1 then
    -- Strecke 1: Pfoten-Ring (klassischer Stadion-Rundkurs)
    setRange(1,   32,   0.0,   0.0)
    setRange(32,  86,   3.1,  75.0)
    setRange(86,  130,  0.4, 115.0)
    setRange(130, 166, -1.3, -25.0)
    setRange(166, 226,  3.8,  50.0)
    setRange(226, 286,  0.3,  20.0)
    setRange(286, 350,  3.5,  85.0)
    setRange(350, 401,  0.2,   0.0)
  elseif trackIdx == 2 then
    -- Strecke 2: Garten-Rallye (blumige S-Kurven, Rasenkuppe & Terrassen-Kehre)
    setRange(1,   28,   0.0,   0.0)
    setRange(28,  72,   2.4,  45.0)
    setRange(72,  112, -1.8,  85.0)
    setRange(112, 168,  3.9,  30.0)
    setRange(168, 222,  0.8, -35.0)
    setRange(222, 276,  2.8,  95.0)
    setRange(276, 314, -1.1,  20.0)
    setRange(314, 368,  3.5,   0.0)
    setRange(368, 401,  0.0,   0.0)
  elseif trackIdx == 3 then
    -- Strecke 3: Wohnzimmer-Drift (enge Teppich-Kehren rund ums Sofa)
    setRange(1,   26,   0.0,   0.0)
    setRange(26,  74,   3.6,  25.0)
    setRange(74,  118,  0.2,   0.0)
    setRange(118, 174, -2.6,  40.0)
    setRange(174, 224,  3.4, -20.0)
    setRange(224, 282,  2.2,  35.0)
    setRange(282, 336,  3.2,   0.0)
    setRange(336, 401,  0.3,   0.0)
  elseif trackIdx == 4 then
    -- Strecke 4: Mondschein-Daecher (Giebel-Wellen & Sternen-Kurven)
    setRange(1,   28,   0.0,   0.0)
    setRange(28,  78,   2.9, 105.0)
    setRange(78,  126, -1.9, -45.0)
    setRange(126, 182,  3.7, 115.0)
    setRange(182, 232,  0.5, -55.0)
    setRange(232, 290,  3.1,  95.0)
    setRange(290, 344, -1.4,  45.0)
    setRange(344, 401,  2.5,   0.0)
  else
    -- Strecke 5: Wohnzimmer-Zoomies (560 Segmente, 7 Ebenen, 2 Tunnel, Haarnadeln & Schikanen!)
    setZone(1,   68,  1, 0) -- Teppich & Parkett
    setZone(69,  142, 2, 1) -- Tunnel unterm roten L-Sofa
    setZone(143, 236, 3, 0) -- Rampe & Rotes L-Sofa
    setZone(237, 322, 4, 0) -- Esstisch-Ebene
    setZone(323, 392, 5, 0) -- TV-Moebel & Plattenspieler
    setZone(393, 448, 6, 0) -- Standlautsprecher
    setZone(449, 465, 7, 0) -- Sturzflug zum TV-Tunnel
    setZone(466, 506, 7, 2) -- Dobby-Tunnel unterm TV-Moebel
    setZone(507, 560, 7, 0) -- Parkett-Finale

    -- Hoehenprofil ueber 7 Moebel-Ebenen
    setElev(1,   68,    0.0,   0.0)
    setElev(69,  82,    0.0, -35.0)
    setElev(82,  142, -35.0, -35.0)
    setElev(143, 166, -35.0, 145.0)
    setElev(166, 236, 145.0, 145.0)
    setElev(237, 256, 145.0, 245.0)
    setElev(256, 312, 245.0, 245.0)
    setElev(312, 322, 245.0, 220.0)
    setElev(323, 342, 220.0, 115.0)
    setElev(342, 392, 115.0, 115.0)
    setElev(393, 410, 115.0, 185.0)
    setElev(410, 448, 185.0, 185.0)
    setElev(449, 464, 185.0,   0.0)
    setElev(464, 560,   0.0,   0.0)

    -- Kurven, Haarnadeln, S-Kurven & Schikanen (ohne y zu ueberschreiben)
    setRange(1,   22,   0.0, 0.0)
    setRange(22,  38,   3.2, 0.0)
    setRange(38,  54,  -3.5, 0.0)
    setRange(54,  78,   2.6, 0.0)
    setRange(78,  116, -4.2, 0.0) -- Enge Haarnadel unterm L-Sofa
    setRange(116, 164,  2.9, 0.0)
    setRange(164, 194,  4.3, 0.0) -- Scharfe 90-Grad-L-Ecke auf dem Sofa
    setRange(194, 214, -3.6, 0.0) -- Kissen-Slalom S-Kurve
    setRange(214, 254,  3.7, 0.0)
    setRange(254, 284,  4.2, 0.0) -- Enge Esstisch-Kehre
    setRange(284, 304, -3.4, 0.0) -- Wasserglas-Schikane
    setRange(304, 338,  3.0, 0.0)
    setRange(338, 360, -3.2, 0.0) -- Vinyl-Kurve
    setRange(360, 376,  3.6, 0.0) -- Kabel-Schikane
    setRange(376, 406, -3.4, 0.0)
    setRange(406, 436, -3.6, 0.0) -- Bass-Kehre
    setRange(436, 466,  0.4, 0.0) -- Mega-Absprung ins Bodenfinale
    setRange(466, 488,  2.8, 0.0) -- Dobby-TV-Tunnel Schikane
    setRange(488, 506, -2.8, 0.0)
    setRange(506, 534,  3.8, 0.0) -- Finales Parkett-S
    setRange(534, 552, -2.4, 0.0)
    setRange(552, 561,  0.0, 0.0)
  end

  -- Hoehenprofil sanft ueber die Schleife glaetten (Track 5 knackiger fuer steile Rampen)
  local tmpY = {}
  local smoothIters = (trackIdx == 5) and 2 or 5
  for _ = 1, smoothIters do
    for i = 1, NUM_SEGS do
      local prev = ((i - 2) % NUM_SEGS) + 1
      local next = (i % NUM_SEGS) + 1
      tmpY[i] = 0.25 * segs[prev].y + 0.5 * segs[i].y + 0.25 * segs[next].y
    end
    for i = 1, NUM_SEGS do segs[i].y = tmpY[i] end
  end

  -- Streckenrand-Props:
  -- 1=Baum, 2=Reifen, 3=Fahne, 4=Busch | 5=Zwerg, 6=Sonnenbl, 7=Giessk, 8=Vogelh
  -- 9=Kratzbaum, 10=Koerbchen, 11=Baukl, 12=Robo-Feger, 17=Plattenspieler, 18=Rotes Sofa
  -- 13=Katzenlat, 14=Eule, 15=Sternlat, 16=Pokal | 19=Standbox, 20=Esstisch
  for i = 1, NUM_SEGS do
    local s = segs[i]
    if trackIdx == 1 then
      if i >= 5 and i <= 26 then
        if i % 6 == 1 then s.propL = 3; s.propR = 3
        elseif i % 6 == 4 then s.propL = 2; s.propR = 2 end
      elseif math.abs(s.curve) > 2.1 then
        if i % 4 == 0 then s.propL = 2; s.propR = 2
        elseif i % 8 == 2 then s.propL = 3; s.propR = 4 end
      else
        if i % 6 == 0 then s.propL = 1; s.propR = 4
        elseif i % 6 == 3 then s.propL = 4; s.propR = (i % 12 == 3) and 3 or 1 end
      end
    elseif trackIdx == 2 then
      if i >= 5 and i <= 24 then
        if i % 6 == 1 then s.propL = 6; s.propR = 6
        elseif i % 6 == 4 then s.propL = 5; s.propR = 8 end
      elseif i % 4 == 0 then
        local m = i % 16
        if m == 0 then s.propL = 6; s.propR = 7
        elseif m == 4 then s.propL = 5; s.propR = 4
        elseif m == 8 then s.propL = 8; s.propR = 6
        else s.propL = 1; s.propR = 5 end
      end
    elseif trackIdx == 3 then
      if i >= 5 and i <= 22 then
        if i % 6 == 1 then s.propL = 18; s.propR = 17
        elseif i % 6 == 4 then s.propL = 9; s.propR = 10 end
      elseif i % 5 == 0 then
        local m = i % 20
        if m == 0 then s.propL = 18; s.propR = 17
        elseif m == 5 then s.propL = 9; s.propR = 11
        elseif m == 10 then s.propL = 17; s.propR = 10
        else s.propL = 11; s.propR = 18 end
      end
    elseif trackIdx == 4 then
      if i >= 5 and i <= 22 then
        if i % 6 == 1 then s.propL = 13; s.propR = 13
        elseif i % 6 == 4 then s.propL = 15; s.propR = 16 end
      elseif i % 4 == 0 then
        local m = i % 16
        if m == 0 then s.propL = 13; s.propR = 14
        elseif m == 4 then s.propL = 15; s.propR = 13
        elseif m == 8 then s.propL = 14; s.propR = 15
        else s.propL = 13; s.propR = 15 end
      end
    else
      if i >= 5 and i <= 24 then
        if i % 6 == 1 then s.propL = 18; s.propR = 19
        elseif i % 6 == 4 then s.propL = 20; s.propR = 17 end
      elseif i % 6 == 0 and s.tunnel == 0 then
        local z = s.zone
        if z == 1 then
          s.propL = (i % 12 == 0) and 10 or 9
          s.propR = (i % 12 == 0) and 11 or 18
        elseif z == 3 then
          s.propL = 18; s.propR = (i % 12 == 0) and 10 or 9
        elseif z == 4 then
          s.propL = 20; s.propR = (i % 12 == 0) and 11 or 20
        elseif z == 5 then
          s.propL = 17; s.propR = 19
        elseif z == 6 then
          s.propL = 19; s.propR = 17
        else
          s.propL = (i % 12 == 0) and 19 or 20
          s.propR = (i % 12 == 0) and 10 or 18
        end
      end
    end
  end

  for _, bi in ipairs(boxSegs) do
    segs[bi].hasBoxes = true
  end

  if trackIdx == 1 then
    segs[20].boost = true;   segs[20].boostLane = 0.0
    segs[104].boost = true;  segs[104].boostLane = -0.45
    segs[188].boost = true;  segs[188].boostLane = 0.45
    segs[254].boost = true;  segs[254].boostLane = 0.0
    segs[326].boost = true;  segs[326].boostLane = -0.45

    segs[62].puddle = true;  segs[62].puddleLane = 0.48
    segs[206].puddle = true; segs[206].puddleLane = -0.48
    segs[306].puddle = true; segs[306].puddleLane = 0.45
  elseif trackIdx == 2 then
    segs[18].boost = true;   segs[18].boostLane = -0.35
    segs[84].boost = true;   segs[84].boostLane = 0.40
    segs[176].boost = true;  segs[176].boostLane = 0.0
    segs[248].boost = true;  segs[248].boostLane = -0.45
    segs[334].boost = true;  segs[334].boostLane = 0.35

    segs[54].puddle = true;  segs[54].puddleLane = 0.45;  segs[54].propR = 7
    segs[142].puddle = true; segs[142].puddleLane = -0.45; segs[142].propL = 7
    segs[286].puddle = true; segs[286].puddleLane = 0.42;  segs[286].propR = 7
    segs[352].puddle = true; segs[352].puddleLane = -0.38; segs[352].propL = 7
  elseif trackIdx == 3 then
    -- Wohnzimmer-Drift: Katzenmatten-Turbos, Sofakissen-Sprungrampen, Milchpfuetzen & 2 Saugroboter!
    segs[18].boost = true;   segs[18].boostLane = 0.0
    segs[138].boost = true;  segs[138].boostLane = -0.45
    segs[238].boost = true;  segs[238].boostLane = 0.42
    segs[358].boost = true;  segs[358].boostLane = 0.0

    for _, rs in ipairs({ {56, 0.38}, {178, -0.35}, {316, 0.0} }) do
      segs[rs[1]].jumpRamp = true
      segs[rs[1]].rampLane = rs[2]
      segs[rs[1]].propL = 11
      segs[rs[1]].propR = 11
    end

    segs[78].puddle = true;  segs[78].puddleLane = -0.42
    segs[204].puddle = true; segs[204].puddleLane = 0.45
    segs[292].puddle = true; segs[292].puddleLane = -0.36

    vacuums = {
      { seg = 96,  z = (95.5) * SEG_LEN,  phase = 0.0, alertedLap = 0 },
      { seg = 264, z = (263.5) * SEG_LEN, phase = 2.1, alertedLap = 0 },
    }
  elseif trackIdx == 4 then
    -- Mondschein-Daecher: Sternenstaub-Turbos & leuchtende Dachsprung-Rampen!
    segs[22].boost = true;   segs[22].boostLane = -0.35
    segs[106].boost = true;  segs[106].boostLane = 0.45
    segs[206].boost = true;  segs[206].boostLane = 0.0
    segs[302].boost = true;  segs[302].boostLane = -0.42

    for _, rs in ipairs({ {44, 0.0}, {136, -0.36}, {236, 0.36}, {336, 0.0} }) do
      segs[rs[1]].jumpRamp = true
      segs[rs[1]].rampLane = rs[2]
      segs[rs[1]].propL = 15
      segs[rs[1]].propR = 15
    end

    segs[72].puddle = true;  segs[72].puddleLane = 0.42
    segs[264].puddle = true; segs[264].puddleLane = -0.45
  else
    -- Wohnzimmer-Zoomies: Multi-Level-Turbos, Sprungrampen, Wasserglas-Pfuetzen & 2 Robo-Feger!
    for _, bs in ipairs({ {18, 0.0}, {56, -0.40}, {314, 0.0}, {348, -0.35}, {544, 0.0} }) do
      segs[bs[1]].boost = true
      segs[bs[1]].boostLane = bs[2]
    end
    for _, rs in ipairs({ {144, 0.0}, {230, -0.25}, {442, 0.0} }) do
      segs[rs[1]].jumpRamp = true
      segs[rs[1]].rampLane = rs[2]
      segs[rs[1]].propL = 11
      segs[rs[1]].propR = 11
    end
    segs[294].puddle = true; segs[294].puddleLane = 0.35
    segs[520].puddle = true; segs[520].puddleLane = -0.38
    vacuums = {
      { seg = 136, z = (135.5) * SEG_LEN, phase = 0.4, alertedLap = 0 },
      { seg = 510, z = (509.5) * SEG_LEN, phase = 2.3, alertedLap = 0 },
    }
  end

  -- 2D Minimap sauber ueber 2*PI schliessen
  local sumCurve = 0
  for i = 1, NUM_SEGS do sumCurve = sumCurve + segs[i].curve end
  local turnScale = (math.abs(sumCurve) > 1.0) and ((2.0 * math.pi) / sumCurve) or 0.015
  local hd, cx, cy = 0, 0, 0
  local raw = {}
  for i = 1, NUM_SEGS do
    raw[i] = { x = cx, y = cy }
    hd = hd + segs[i].curve * turnScale
    cx = cx + math.sin(hd)
    cy = cy - math.cos(hd)
  end
  local minX, maxX, minY, maxY = 1e9, -1e9, 1e9, -1e9
  for i = 1, NUM_SEGS do
    local u = (i - 1) / NUM_SEGS
    raw[i].x = raw[i].x - cx * u
    raw[i].y = raw[i].y - cy * u
    if raw[i].x < minX then minX = raw[i].x end
    if raw[i].x > maxX then maxX = raw[i].x end
    if raw[i].y < minY then minY = raw[i].y end
    if raw[i].y > maxY then maxY = raw[i].y end
  end
  local span = math.max(1.0, math.max(maxX - minX, maxY - minY))
  local ox = (span - (maxX - minX)) * 0.5
  local oy = (span - (maxY - minY)) * 0.5
  mapPts = {}
  for i = 1, NUM_SEGS do
    mapPts[i] = {
      x = 556 + ((raw[i].x - minX + ox) / span) * 62,
      y = 12  + ((raw[i].y - minY + oy) / span) * 62,
    }
  end
end

local function spawnConfetti()
  confetti = {}
  local cols = { C.pink, C.amber, C.padCyan, C.green, C.orange, C.white }
  for i = 1, 24 do
    confetti[i] = {
      x = math.random(40, W - 40),
      y = math.random(-40, H),
      vy = math.random(45, 95),
      vx = math.random(-22, 22),
      col = cols[(i % #cols) + 1],
      sz = (i % 2 == 0) and 5 or 4,
    }
  end
end

local function spawnFireworks()
  fireworks = {}
  local cols = { C.amber, C.pink, C.padCyan, C.green, C.gold, C.white }
  for i = 1, 6 do
    fireworks[i] = {
      x = 45 + ((i - 1) * 108) + math.random(-18, 18),
      y = 32 + (i % 2) * 34 + math.random(-8, 12),
      t = (i - 1) * 0.35,
      col = cols[(i % #cols) + 1],
    }
  end
end

local function computeSortedRaceRanks()
  local list = {}
  for i = 1, #racers do list[i] = racers[i] end
  table.sort(list, function(a, b)
    if a.finished ~= b.finished then return a.finished end
    if a.finished then return a.finishTime < b.finishTime end
    return a.totalZ > b.totalZ
  end)
  for rk, r in ipairs(list) do
    r.rank = rk
  end
  return list
end

local function sortGpStandingsOrder()
  gpOrder = {}
  for i = 1, #gpDrivers do
    gpOrder[i] = gpDrivers[i]
  end
  table.sort(gpOrder, function(a, b)
    local ta, tb = gpTotals[a] or 0, gpTotals[b] or 0
    if ta ~= tb then return ta > tb end
    local ra, rb = gpLastRank[a] or 9, gpLastRank[b] or 9
    if ra ~= rb then return ra < rb end
    if a == selDriver and b ~= selDriver then return true end
    if b == selDriver and a ~= selDriver then return false end
    return a < b
  end)
end

local function getKartPerf(kIdx)
  local st = (KARTS[kIdx] and KARTS[kIdx].stats) or {3, 3, 3, 3}
  return {
    spdMul = 1.0 + (st[1] - 3) * 0.035,
    accMul = 1.0 + (st[2] - 3) * 0.08,
    hndMul = 1.0 + (st[3] - 3) * 0.07,
    offCap = 0.38 + (st[4] - 3) * 0.06,
  }
end

local function startRace()
  buildTrack()
  racers = {}
  yarns = {}
  traps = {}
  boxRespawn = {}
  hopZ, hopVz = 0, 0
  drifting, driftDir, driftCharge = false, 0, 0
  driftSource = "none"
  driftHopArmed, driftHopAge = 0, 0
  driftNeutralTimer, driftCounterTimer = 0, 0
  driftAnim, driftPopTimer, driftPopCol = 0, 0, 0
  gliderTimer, gliderDustTimer = 0, 0
  prevBothSteer, imuDriftHeld, prevImuDriftHeld = false, false, false
  imuSteer, imuBraking = 0, false
  skyScroll = 0
  cam3dReady = false
  bubbleTxt = ""
  lastPassQuipAt = -10
  prevPlRank = 6
  lastZoneId = 1

  local roster = {}
  if gpActive and #gpDrivers == 6 then
    roster = gpDrivers
  else
    roster = { selDriver }
    for d = 1, #DRIVERS do
      if d ~= selDriver and #roster < 6 then
        roster[#roster + 1] = d
      end
    end
  end

  racers[1] = {
    drv = roster[1], kartSlot = 1, kartIdx = selKart, isPlayer = true,
    z = 0, x = -0.35, relYaw = 0, speed = 0, steerVis = 0, targetLane = -0.35,
    skill = 1.0, lap = 1, finished = false, finishTime = 0,
    item = nil, spinTimer = 0, boostTimer = 0, starTimer = 0,
    stallTimer = 0, blinkTimer = 0, rouletteTimer = 0, rank = 6, totalZ = 0,
  }
  refreshKartSlot(1, selKart, selKartCol)

  local skills = SPEED_TIERS[speedTier].aiSkills
  for aiIdx = 1, 5 do
    local d = roster[aiIdx + 1]
    local drvDef = DRIVERS[d] or DRIVERS[1]
    local aiKart = drvDef.defKart or ((aiIdx % #KARTS) + 1)
    local aiCol  = drvDef.defCol  or (((aiIdx + 1) % #KART_COLORS) + 1)
    if aiKart == selKart and aiCol == selKartCol then
      aiCol = (aiCol % #KART_COLORS) + 1
    end
    refreshKartSlot(aiIdx + 1, aiKart, aiCol)
    local lane = (aiIdx % 2 == 1) and 0.42 or -0.42
    local sk = skills[aiIdx]
    racers[#racers + 1] = {
      drv = d, kartSlot = aiIdx + 1, kartIdx = aiKart, isPlayer = false,
      z = aiIdx * 115, x = lane, relYaw = 0, speed = 0, steerVis = 0, targetLane = lane * 0.7,
      skill = sk, lap = 1, finished = false, finishTime = 0,
      item = nil, spinTimer = 0, boostTimer = 0, starTimer = 0,
      stallTimer = 0, blinkTimer = 0, rouletteTimer = 0, rank = 6 - aiIdx, totalZ = aiIdx * 115,
    }
  end

  if imuOn and hasImu then
    imu.calibrate()
  end

  cdTimer = 0
  cdLast = 4
  raceTime = 0
  lastHudTick = -1
  lastHudRank = -1
  state = "countdown"
  sfx.bgm(true)
  sfx.play("countdown")
  if gpActive then
    game.set_hud(string.format("Cup %d/6 · %s · %s", gpRaceIdx, TRACKS[trackIdx].name, SPEED_TIERS[speedTier].short))
  else
    game.set_hud(TRACKS[trackIdx].name .. " · " .. SPEED_TIERS[speedTier].name)
  end
end

local function startGrandPrix()
  gpActive = true
  gpRaceIdx = 1
  gpDrivers = { selDriver }
  gpTotals = {}
  gpLastPts = {}
  gpLastRank = {}
  for d = 1, #DRIVERS do
    if d ~= selDriver and #gpDrivers < 6 then
      gpDrivers[#gpDrivers + 1] = d
    end
  end
  for _, d in ipairs(gpDrivers) do
    gpTotals[d] = 0
    gpLastPts[d] = 0
    gpLastRank[d] = 6
  end
  sortGpStandingsOrder()
  trackIdx = 1
  startRace()
end

local function giveRandomItem(r)
  local roll = math.random(1, 100)
  if r.rank >= 4 then
    if roll <= 42 then r.item = "star"
    elseif roll <= 74 then r.item = "boost"
    else r.item = "yarn" end
  elseif r.rank == 1 then
    if roll <= 46 then r.item = "napf"
    elseif roll <= 80 then r.item = "boost"
    else r.item = "star" end
  else
    if roll <= 34 then r.item = "yarn"
    elseif roll <= 64 then r.item = "boost"
    elseif roll <= 84 then r.item = "star"
    else r.item = "napf" end
  end
end

local function usePlayerItem()
  local pl = racers[1]
  if not pl or not pl.item or pl.rouletteTimer > 0 or state ~= "race" then return end
  local it = pl.item
  pl.item = nil
  if it == "boost" then
    pl.boostTimer = math.max(pl.boostTimer, 2.2)
    sfx.play("boost")
    local bTxt = (trackIdx == 1) and getQuip(pl.drv, "boost") or TRACKS[trackIdx].boostTxt
    showBubble(bTxt, 1.5, C.blue)
  elseif it == "star" then
    pl.starTimer = 6.0
    sfx.play("boost")
    showBubble(getQuip(pl.drv, "star"), 1.7, C.gold)
  elseif it == "napf" then
    local tz = (pl.z - 140 + TRACK_LEN) % TRACK_LEN
    traps[#traps + 1] = { z = tz, x = clamp(pl.x, -0.85, 0.85), life = 18.0 }
    sfx.play("hop")
    showBubble("Trockenfutter? Iiih!", 1.5, C.orange)
  elseif it == "yarn" then
    local bestIdx, bestDist = nil, 1e9
    for i = 2, #racers do
      local dz = (racers[i].z - pl.z + TRACK_LEN) % TRACK_LEN
      if dz > 40 and dz < 16000 and dz < bestDist then
        bestDist = dz
        bestIdx = i
      end
    end
    yarns[#yarns + 1] = {
      z = (pl.z + 110) % TRACK_LEN,
      x = pl.x,
      target = bestIdx,
      life = 4.2,
    }
    sfx.play("hop")
    showBubble("Wollknaeuel los!", 1.3, C.pink)
  end
end

local function releaseDrift(grantBoost)
  local pl = racers[1]
  if grantBoost and pl then
    if driftCharge >= 1.60 then
      pl.boostTimer = math.max(pl.boostTimer, 1.50)
      driftPopTimer = 0.26
      driftPopCol = C.gold
      sfx.play("boost")
      showBubble("SUPER-DRIFT TURBO!", 1.4, C.amber)
    elseif driftCharge >= 0.70 then
      pl.boostTimer = math.max(pl.boostTimer, 0.90)
      driftPopTimer = 0.22
      driftPopCol = C.orange
      sfx.play("boost")
      showBubble("MINI-TURBO!", 1.2, C.blue)
    end
  end
  drifting = false
  driftDir = 0
  driftCharge = 0
  driftSource = "none"
  driftHopArmed = 0
  driftHopAge = 0
  driftNeutralTimer = 0
  driftCounterTimer = 0
end

local function startDriftHop(src)
  if state ~= "race" then return end
  if hopZ < 2 then
    hopVz = 310
    sfx.play("hop")
  end
  driftHopArmed = 0.42
  driftHopAge = 0
  driftSource = src or "button"
end

local function finishMenuSave()
  local pl = racers[1]
  if not pl then return end
  local t10 = math.floor(pl.finishTime * 10 + 0.5)
  local prevBest = bestTenths[trackIdx][speedTier]
  if t10 > 0 and (prevBest == 0 or t10 < prevBest) then
    bestTenths[trackIdx][speedTier] = t10
    game.save_kv("best_" .. trackIdx .. "_" .. speedTier, t10)
  end
  local score = math.max(100, (7 - pl.rank) * 500 + speedTier * 150 + trackIdx * 100)
  game.save_score(score)
end

local function updateRacePhysics(dt)
  local tier = SPEED_TIERS[speedTier]
  local maxSpd = tier.maxSpd
  local accel = tier.accel
  local pl = racers[1]
  local now = game.time()

  -- 1) Spieler-Steuerung sammeln (Beid-Daumen-Sprung bleibt lenk-neutral!)
  local bothSteer = inLeft and inRight
  local bothEdge = bothSteer and not prevBothSteer
  prevBothSteer = bothSteer

  local rawSteer = 0
  if not bothSteer then
    if inLeft then rawSteer = rawSteer - 1.0 end
    if inRight then rawSteer = rawSteer + 1.0 end
  end

  local tapItemEdge = false
  if imuOn and hasImu then
    local s, pitchBack, tapEdge = imu.read()
    -- Tab5-Einbaulage: Links/Rechts-Lenkrad invertiert; Nach-vorne-Neigen = Drift mit Hysterese
    imuSteer = -s
    imuBraking = (pitchBack > 0.24)
    if not imuDriftHeld and pitchBack < -0.22 then
      imuDriftHeld = true
    elseif imuDriftHeld and pitchBack > -0.11 then
      imuDriftHeld = false
    end
    if math.abs(imuSteer) > 0.05 then
      rawSteer = clamp(rawSteer + imuSteer, -1.0, 1.0)
    end
    if tapEdge and pl and pl.item then tapItemEdge = true end
  else
    imuSteer = 0
    imuBraking = false
    imuDriftHeld = false
  end

  if (not use3d) and assistOn and math.abs(rawSteer) < 0.08 and math.abs(pl.x) > 0.65 then
    rawSteer = clamp(-pl.x * 0.38, -0.45, 0.45)
  end

  local brakeHeld = inBrake or imuBraking
  local driftEdge = inDrift and not prevDrift
  local itemEdge = (inItem and not prevItem) or tapItemEdge
  local imuDriftEdge = imuDriftHeld and not prevImuDriftHeld
  local imuDriftRel = (not imuDriftHeld) and prevImuDriftHeld
  prevDrift = inDrift
  prevItem = inItem
  prevImuDriftHeld = imuDriftHeld

  if itemEdge then usePlayerItem() end

  -- Einheitliche Drift-Ausloesung: 1) Zuerst Huepfer, 2) Danach Richtung -> Drift einrasten
  if driftEdge then
    if drifting then
      releaseDrift(true)
    else
      startDriftHop("button")
    end
  elseif bothEdge and not drifting and pl.speed > 520 then
    startDriftHop("dual")
  elseif imuDriftEdge and not drifting and pl.speed > 520 then
    startDriftHop("imu")
  end

  if imuDriftRel and drifting and driftSource == "imu" then
    releaseDrift(true)
  end

  if driftHopArmed > 0 and not drifting then
    driftHopArmed = math.max(0, driftHopArmed - dt)
    driftHopAge = driftHopAge + dt
    if pl.speed > 500 then
      if driftSource == "dual" and (not bothSteer) and (inLeft ~= inRight) then
        drifting = true
        driftDir = inRight and 1 or -1
        driftCharge = 0
        driftHopArmed = 0
        driftNeutralTimer = 0
        driftCounterTimer = 0
        if hopZ < 4 then hopVz = 135 end
      elseif driftSource == "button" and driftHopAge >= 0.08 and math.abs(rawSteer) > 0.22 then
        drifting = true
        driftDir = (rawSteer < 0) and -1 or 1
        driftCharge = 0
        driftHopArmed = 0
        driftNeutralTimer = 0
        driftCounterTimer = 0
        if hopZ < 4 then hopVz = 135 end
      elseif driftSource == "imu" and imuDriftHeld and driftHopAge >= 0.06 and math.abs(imuSteer) > 0.22 then
        drifting = true
        driftDir = (imuSteer < 0) and -1 or 1
        driftCharge = 0
        driftHopArmed = 0
        driftNeutralTimer = 0
        driftCounterTimer = 0
        if hopZ < 4 then hopVz = 135 end
      end
    end
  end

  if hopZ > 0 or hopVz > 0 then
    hopZ = hopZ + hopVz * dt
    local grav = (gliderTimer > 0) and 420 or 1350
    hopVz = hopVz - grav * dt
    if gliderTimer > 0 and hopZ > 10 then
      hopVz = math.max(hopVz, -45)
    end
    if hopZ <= 0 then hopZ = 0; hopVz = 0 end
  end
  if gliderDustTimer > 0 then
    gliderDustTimer = math.max(0, gliderDustTimer - dt)
  end
  if gliderTimer > 0 then
    gliderTimer = math.max(0, gliderTimer - dt)
    if gliderTimer <= 0 then
      gliderDustTimer = 0.28
      sfx.play("hop")
    end
  end

  if driftPopTimer > 0 then
    driftPopTimer = math.max(0, driftPopTimer - dt)
  end
  if drifting then
    driftAnim = math.min(1.0, driftAnim + dt * 8.5)
    if pl.speed < 480 or brakeHeld or (pl.spinTimer > 0) then
      releaseDrift(false)
    else
      local along = rawSteer * driftDir
      local chgRate = (along > 0.15) and 1.45 or ((along < -0.15) and 0.45 or 0.95)
      driftCharge = driftCharge + dt * chgRate
      if driftSource ~= "imu" then
        if math.abs(rawSteer) < 0.14 then
          driftNeutralTimer = driftNeutralTimer + dt
          driftCounterTimer = 0
          if driftNeutralTimer > 0.75 then releaseDrift(true) end
        elseif along < -0.22 then
          driftCounterTimer = driftCounterTimer + dt
          driftNeutralTimer = 0
          if driftCounterTimer > 0.65 then releaseDrift(true) end
        else
          driftNeutralTimer = 0
          driftCounterTimer = 0
        end
      end
    end
  else
    driftAnim = math.max(0.0, driftAnim - dt * 7.0)
  end

  -- 2) Alle Karts aktualisieren (inkl. Kart-Balance & 2-Zonen-Offroad)
  for idx = 1, #racers do
    local r = racers[idx]
    local kp = getKartPerf(r.kartIdx)
    local segIdx = (math.floor(r.z / SEG_LEN) % NUM_SEGS) + 1
    local sg = segs[segIdx]

    if r.spinTimer > 0 then r.spinTimer = math.max(0, r.spinTimer - dt) end
    if r.boostTimer > 0 then r.boostTimer = math.max(0, r.boostTimer - dt) end
    if r.starTimer > 0 then r.starTimer = math.max(0, r.starTimer - dt) end
    if r.blinkTimer > 0 then r.blinkTimer = math.max(0, r.blinkTimer - dt) end
    if r.rouletteTimer > 0 then r.rouletteTimer = math.max(0, r.rouletteTimer - dt) end

    local starActive = (r.starTimer > 0)
    local boostActive = (r.boostTimer > 0)
    local spinning = (r.spinTimer > 0)

    local cap = maxSpd * kp.spdMul
    local rAccel = accel * kp.accMul
    if starActive then cap = cap * 1.24 end
    if boostActive then cap = cap * 1.38 end

    local playerDzStep = r.speed * dt
    if r.isPlayer and not r.finished then
      local absX = math.abs(r.x)
      local offSoft = (absX > 1.06) and (absX <= 1.48) and (not starActive)
      local offHard = (absX > 1.48) and (not starActive)
      if spinning then
        r.speed = math.max(0, r.speed - maxSpd * 1.05 * dt)
      elseif brakeHeld then
        r.speed = math.max(0, r.speed - maxSpd * 1.45 * dt)
      elseif offHard then
        r.speed = math.max(0, r.speed - maxSpd * 1.15 * dt)
      elseif offSoft then
        local offFloor = maxSpd * kp.offCap
        if r.speed > offFloor then
          r.speed = math.max(offFloor, r.speed - maxSpd * 0.90 * dt)
        else
          r.speed = math.min(offFloor, r.speed + rAccel * 0.65 * dt)
        end
      elseif boostActive then
        r.speed = math.min(cap, r.speed + rAccel * 1.9 * dt)
      else
        if r.speed < cap then
          r.speed = math.min(cap, r.speed + rAccel * dt)
        else
          r.speed = math.max(cap, r.speed - maxSpd * 0.7 * dt)
        end
      end

      local steerInput = rawSteer
      if drifting then
        local along = steerInput * driftDir
        -- Sanfte Mario-Kart-Driftkurve: Neutral = weiter Bogen (0.28), Einlenken = enger Radius (bis 0.92), Gegenlenken = Bogen oeffnen (bis -0.20)
        if along >= 0 then
          steerInput = driftDir * (0.28 + 0.64 * along)
        else
          steerInput = driftDir * (0.28 + 0.48 * along)
        end
      end
      if spinning then steerInput = 0 end
      local spdFrac = clamp(r.speed / maxSpd, offSoft and 0.32 or 0.15, 1.1)
      if use3d then
        if assistOn then
          if math.abs(rawSteer) < 0.08 and math.abs(r.x) > 0.65 then
            r.x = r.x - clamp(r.x * 0.85, -0.9, 0.9) * dt
          end
          r.relYaw = r.relYaw * math.max(0, 1 - 1.6 * dt)
        end
        local turnSpd = (drifting and 1.18 or 1.25) * kp.hndMul
        r.relYaw = r.relYaw + steerInput * turnSpd * spdFrac * dt
        local cosR = math.cos(r.relYaw)
        local dzStep = r.speed * math.max(0.20, cosR) * dt
        local dTrackYaw = (sg.dYaw or 0) * (dzStep / SEG_LEN)
        local maxYaw = drifting and 0.82 or 1.15
        r.relYaw = clamp(r.relYaw - dTrackYaw, -maxYaw, maxYaw)
        local worldStep = r.speed * ((sg.ds or 4.8) / SEG_LEN) * dt
        r.x = clamp(r.x + (worldStep * math.sin(r.relYaw)) / (sg.hw or 6.0), -1.78, 1.78)
        playerDzStep = dzStep
      else
        local effCurvePush = assistOn and (tier.curvePush * 0.45) or tier.curvePush
        local latSpd = (drifting and 2.55 or 3.25) * kp.hndMul
        r.x = r.x + steerInput * latSpd * spdFrac * dt
        r.x = r.x - sg.curve * (r.speed / maxSpd) * effCurvePush * dt
        r.x = clamp(r.x, -1.78, 1.78)
      end
      local steerRate = (math.abs(steerInput) > 0.05) and 11.0 or 5.5
      r.steerVis = r.steerVis + (steerInput - r.steerVis) * math.min(1, steerRate * dt)

      -- 2-Zonen-Offroad Reset: weit draussen nach kurzem Stillstand, am Randstreifen erst nach ~2s Verweilen
      local doReset = false
      if offHard and r.speed < 45 then
        r.stallTimer = r.stallTimer + dt
        doReset = (r.stallTimer >= 0.40)
      elseif offSoft then
        r.stallTimer = r.stallTimer + dt * 0.45
        doReset = (r.stallTimer >= 1.15)
      else
        r.stallTimer = 0
      end
      if doReset then
        r.x = 0.0
        r.relYaw = 0.0
        r.speed = 500
        r.stallTimer = 0
        r.blinkTimer = 1.0
        releaseDrift(false)
        sfx.play("hop")
        showBubble((trackIdx >= 3) and TRACKS[trackIdx].stallTxt or getQuip(pl.drv, "stall"), 1.5, C.amber)
      end
    else
      -- Ehrliche KI komplett ohne Rubberbanding (unabhaengig von der Spieler-Position!)
      local rhythm = 1.0 + math.sin(now * 0.42 + idx * 1.9) * 0.015
      local curveEase = 1.0 - math.min(0.16, math.abs(sg.curve) * 0.042)
      local aiBaseCap = (boostActive and (cap * 1.20) or (starActive and (cap * 1.18) or cap))
      local aiCap = aiBaseCap * r.skill * rhythm * curveEase
      if spinning then
        r.speed = math.max(maxSpd * 0.14, r.speed - maxSpd * 0.85 * dt)
      elseif r.speed < aiCap then
        r.speed = math.min(aiCap, r.speed + rAccel * 0.92 * dt)
      else
        r.speed = math.max(aiCap, r.speed - maxSpd * 0.65 * dt)
      end
      if not r.finished and not spinning and r.speed < 80 then
        r.speed = 260
      end

      local next1Idx = (segIdx % NUM_SEGS) + 1
      local aheadIdx = ((segIdx + 1) % NUM_SEGS) + 1
      local curSg, next1Sg, aheadSg = segs[segIdx], segs[next1Idx], segs[aheadIdx]
      local vacAvoid = nil
      if #vacuums > 0 then
        for _, v in ipairs(vacuums) do
          if math.abs(v.seg - segIdx) <= 2 or math.abs(v.seg - aheadIdx) <= 2 then
            local vx = math.sin(now * 1.45 + v.phase) * 0.72
            if math.abs(r.targetLane - vx) < 0.44 then
              vacAvoid = (vx > 0) and -0.55 or 0.55
            end
          end
        end
      end
      if not vacAvoid and #dynObs > 0 then
        for _, ob in ipairs(dynObs) do
          if math.abs(ob.seg - segIdx) <= 3 or math.abs(ob.seg - aheadIdx) <= 3 then
            local ox = evalDynObsX(ob, now)
            if math.abs(r.targetLane - ox) < 0.48 then
              vacAvoid = (ox > 0) and -0.58 or 0.58
            end
          end
        end
      end
      local pudAvoid = nil
      for _, chkSg in ipairs({ curSg, next1Sg, aheadSg }) do
        if chkSg and chkSg.puddle and ((idx + segIdx) % 4 ~= 0) and math.abs(r.targetLane - chkSg.puddleLane) < 0.38 then
          pudAvoid = (chkSg.puddleLane > 0) and -0.55 or 0.55
          break
        end
      end
      if vacAvoid then
        r.targetLane = vacAvoid
      elseif pudAvoid then
        r.targetLane = pudAvoid
      elseif aheadSg.jumpRamp and ((idx + segIdx) % 5 == 0) then
        r.targetLane = aheadSg.rampLane
      elseif aheadSg.boost and ((idx + segIdx) % 5 == 0) then
        r.targetLane = aheadSg.boostLane
      elseif (segIdx % 29 == 0) then
        r.targetLane = (((idx * 7 + segIdx) % 5) - 2) * 0.28
      end

      local sx = (r.targetLane - r.x) * 2.0
      r.x = clamp(r.x + sx * dt, -0.88, 0.88)
      local turnHint = clamp(sx * 0.75 + sg.curve * 0.24, -1.0, 1.0)
      r.steerVis = r.steerVis + (turnHint - r.steerVis) * math.min(1, 8 * dt)
    end

    local oldZ = r.z
    r.z = r.z + ((r.isPlayer and use3d) and playerDzStep or r.speed * dt)
    if r.z >= TRACK_LEN then
      r.z = r.z - TRACK_LEN
      if not r.finished then
        r.lap = r.lap + 1
        if r.isPlayer then
          if r.lap > TOTAL_LAPS then
            r.finished = true
            r.finishTime = raceTime
            finishMenuSave()
            spawnConfetti()
            sfx.stop()
            if gpActive then
              local sorted = computeSortedRaceRanks()
              for rk, sr in ipairs(sorted) do
                local pts = GP_POINTS[rk] or 1
                gpTotals[sr.drv] = (gpTotals[sr.drv] or 0) + pts
                gpLastPts[sr.drv] = pts
                gpLastRank[sr.drv] = rk
              end
              sortGpStandingsOrder()
              state = "gp_standings"
              sfx.play(pl.rank <= 3 and "victory" or "clear")
              game.set_hud(string.format("Cup %d/6 beendet · %d. Platz!", gpRaceIdx, pl.rank))
            else
              state = "finish"
              sfx.play(r.rank <= 3 and "victory" or "clear")
            end
          else
            sfx.play("lap")
            showBubble(string.format("RUNDE %d / %d!", r.lap, TOTAL_LAPS), 1.6, C.amber)
          end
        elseif r.lap > TOTAL_LAPS then
          r.finished = true
          r.finishTime = raceTime
        end
      end
    elseif oldZ < 0 then
      r.z = r.z + TRACK_LEN
    end
    r.totalZ = (r.lap - 1) * TRACK_LEN + r.z

    if sg.boost and math.abs(r.x - sg.boostLane) < 0.34 and not spinning then
      if r.isPlayer and r.boostTimer <= 0.1 then
        sfx.play("boost")
        local bTxt = (trackIdx == 1) and getQuip(pl.drv, "boost") or TRACKS[trackIdx].boostTxt
        showBubble(bTxt, 1.4, (trackIdx == 4) and C.gold or C.padCyan)
      end
      r.boostTimer = math.max(r.boostTimer, 1.1)
    end

    if sg.launchBoost then
      r.boostTimer = math.max(r.boostTimer, 1.35)
      r.speed = math.max(r.speed, maxSpd * 1.05)
      if r.isPlayer and r._lastLaunchSeg ~= segIdx then
        r._lastLaunchSeg = segIdx
        gliderTimer = math.max(gliderTimer, 1.85)
        if hopZ < 10 then hopVz = 220 end
        sfx.play("boost")
        if sg.zone == 2 then
          showBubble("KATZENLEITER-GLEITER!", 1.5, C.padCyan)
        else
          showBubble("MEGA-FLUGSPRUNG!!", 1.6, C.gold)
        end
      end
    elseif sg.glide and r.isPlayer then
      gliderTimer = math.max(gliderTimer, 0.35)
    end
    if not sg.launchBoost and r.isPlayer then
      r._lastLaunchSeg = nil
    end

    -- Gimmick: Sprungrampen (Wohnzimmer, Mondschein & Wohnzimmer-Zoomies)
    if sg.jumpRamp and math.abs(r.x - sg.rampLane) < 0.38 and not spinning then
      if r.isPlayer and hopZ < 8 then
        local mega = (trackIdx == 5 and segIdx >= 320 and segIdx <= 334)
        hopVz = mega and 375 or ((trackIdx == 4) and 340 or 295)
        r.boostTimer = math.max(r.boostTimer, 0.95)
        sfx.play("hop")
        local jTxt = (trackIdx == 4) and "FLUG-SPRUNG IM MONDSCHEIN!" or
                     ((trackIdx == 5) and (mega and "BASS-MEGA-SPRUNG!" or "MOEBEL-RAMPE! HUI!") or getQuip(pl.drv, "jump"))
        showBubble(jTxt, 1.5, C.gold)
      elseif not r.isPlayer then
        r.boostTimer = math.max(r.boostTimer, 0.72)
      end
    end

    if sg.puddle and math.abs(r.x - sg.puddleLane) < 0.36 and not starActive and not spinning and r.blinkTimer <= 0 then
      r.spinTimer = 1.05
      r.speed = r.speed * 0.55
      r.blinkTimer = 2.0
      if not r.isPlayer then
        r.targetLane = (sg.puddleLane > 0) and -0.55 or 0.55
      else
        sfx.play("splash")
        showBubble((trackIdx >= 3) and TRACKS[trackIdx].puddleTxt or getQuip(pl.drv, "puddle"), 1.4, C.blue)
      end
    end

    if sg.hasBoxes then
      for slot = 1, 3 do
        local key = segIdx * 10 + slot
        if (boxRespawn[key] or 0) <= now and math.abs(r.x - LANES[slot]) < 0.28 then
          boxRespawn[key] = now + 4.5
          if not r.item then
            giveRandomItem(r)
            if r.isPlayer then
              r.rouletteTimer = 0.55
              sfx.play("milk")
            end
          end
        end
      end
    end
  end

  -- 3) Kart-Kollisionen
  for i = 1, #racers do
    for j = i + 1, #racers do
      local a, b = racers[i], racers[j]
      local dz = math.abs(a.z - b.z)
      if dz < 95 and math.abs(a.x - b.x) < 0.32 then
        if a.starTimer > 0 and b.spinTimer <= 0 then
          b.spinTimer = 1.4
          b.speed = b.speed * 0.4
          if a.isPlayer then sfx.play("spin"); showBubble("Flausch-Rammstoss!", 1.1, C.gold) end
        elseif b.starTimer > 0 and a.spinTimer <= 0 then
          a.spinTimer = 1.4
          a.speed = a.speed * 0.4
        else
          local push = (a.x < b.x) and -0.05 or 0.05
          a.x = clamp(a.x + push, -1.5, 1.5)
          b.x = clamp(b.x - push, -1.5, 1.5)
        end
      end
    end
  end

  -- 4) Zielsuchende Wollknaeuel
  for yi = #yarns, 1, -1 do
    local y = yarns[yi]
    y.life = y.life - dt
    y.z = (y.z + 4500 * dt) % TRACK_LEN
    if y.target and racers[y.target] then
      local tgt = racers[y.target]
      y.x = y.x + (tgt.x - y.x) * math.min(1, 5.5 * dt)
      local dz = math.abs(tgt.z - y.z)
      if dz > TRACK_LEN * 0.5 then dz = TRACK_LEN - dz end
      if dz < 140 and math.abs(tgt.x - y.x) < 0.42 then
        if tgt.starTimer <= 0 then
          tgt.spinTimer = 2.0
          tgt.speed = tgt.speed * 0.25
          sfx.play("spin")
          showBubble("Wollknaeuel-Volltreffer!", 1.5, C.pink)
        end
        y.life = 0
      end
    end
    if y.life <= 0 then table.remove(yarns, yi) end
  end

  -- 5) Futter-Fallen
  for ti = #traps, 1, -1 do
    local tr = traps[ti]
    tr.life = tr.life - dt
    for ri = 1, #racers do
      local r = racers[ri]
      if r.spinTimer <= 0 and r.starTimer <= 0 and r.blinkTimer <= 0 then
        local dz = math.abs(r.z - tr.z)
        if dz < 95 and math.abs(r.x - tr.x) < 0.34 then
          r.spinTimer = 1.35
          r.speed = r.speed * 0.42
          sfx.play("spin")
          if r.isPlayer then showBubble("Iiih, Trockenfutter!", 1.3, C.orange) end
          tr.life = 0
          break
        end
      end
    end
    if tr.life <= 0 then table.remove(traps, ti) end
  end

  -- 5b) Patrouillierende Saugroboter ("Robo-Feger" auf Wohnzimmer-Drift)
  if #vacuums > 0 then
    for _, v in ipairs(vacuums) do
      local vx = math.sin(now * 1.45 + v.phase) * 0.72
      for ri = 1, #racers do
        local r = racers[ri]
        local dz = math.abs(r.z - v.z)
        if dz > TRACK_LEN * 0.5 then dz = TRACK_LEN - dz end
        if r.isPlayer then
          if dz < 95 and math.abs(r.x - vx) < 0.34 and hopZ < 24 and not (r.starTimer > 0) and r.blinkTimer <= 0 and r.spinTimer <= 0 then
            r.spinTimer = 1.05
            r.speed = r.speed * 0.52
            r.blinkTimer = 0.8
            sfx.play("hiss")
            showBubble(getQuip(pl.drv, "vacHit"), 1.5, C.padCyan)
            v.alertedLap = r.lap
          elseif dz < 130 and math.abs(r.x - vx) >= 0.36 and v.alertedLap ~= r.lap then
            v.alertedLap = r.lap
            showBubble(getQuip(pl.drv, "vacOk"), 1.3, C.teal)
          end
        elseif dz < 88 and math.abs(r.x - vx) < 0.32 and r.starTimer <= 0 and r.spinTimer <= 0 and r.blinkTimer <= 0 then
          r.spinTimer = 0.9
          r.speed = r.speed * 0.62
          r.blinkTimer = 1.6
          r.targetLane = (vx > 0) and -0.55 or 0.55
        end
      end
    end
  end

  -- 5c) 6 dynamische 3D-Hindernisse ("Lolas grosser Ausflug")
  if #dynObs > 0 then
    for _, ob in ipairs(dynObs) do
      local ox = evalDynObsX(ob, now)
      local hitHalf = (ob.kind == "garageCar") and 0.42 or 0.34
      for ri = 1, #racers do
        local r = racers[ri]
        local dz = math.abs(r.z - ob.z)
        if dz > TRACK_LEN * 0.5 then dz = TRACK_LEN - dz end
        if r.isPlayer then
          local hopped = ob.low and hopZ >= 16
          if dz < 96 and math.abs(r.x - ox) < hitHalf and not hopped and gliderTimer <= 0 and not (r.starTimer > 0) and r.blinkTimer <= 0 and r.spinTimer <= 0 then
            r.spinTimer = 0.90
            r.speed = r.speed * 0.48
            r.blinkTimer = 1.6
            releaseDrift(false)
            sfx.play("hiss")
            showBubble(ob.hitTxt, 1.5, C.amber)
            ob.alertedLap = r.lap
          elseif dz < 130 and (math.abs(r.x - ox) >= hitHalf or hopped) and ob.alertedLap ~= r.lap then
            ob.alertedLap = r.lap
            showBubble(ob.okTxt, 1.3, C.green)
          end
        elseif dz < 90 and math.abs(r.x - ox) < hitHalf and r.starTimer <= 0 and r.spinTimer <= 0 and r.blinkTimer <= 0 then
          r.spinTimer = 0.85
          r.speed = r.speed * 0.62
          r.blinkTimer = 1.6
          r.targetLane = (ox > 0) and -0.58 or 0.58
        end
      end
    end
  end

  -- 6) Platzierungen sortieren & frecher Ueberhol-Spruch
  for i = 1, #racers do
    local rnk = 1
    for j = 1, #racers do
      if i ~= j and racers[j].totalZ > racers[i].totalZ then
        rnk = rnk + 1
      end
    end
    racers[i].rank = rnk
  end
  if pl.rank < prevPlRank and raceTime > 2.5 and (now - lastPassQuipAt) > 4.5 then
    lastPassQuipAt = now
    showBubble(getQuip(pl.drv, "pass"), 1.4, C.green)
  end
  prevPlRank = pl.rank

  local baseIdx = (math.floor(pl.z / SEG_LEN) % NUM_SEGS) + 1
  if (trackIdx == 5 or trackIdx == 6) and pl.lap == 1 then
    local zNow = segs[baseIdx].zone or 1
    if zNow ~= lastZoneId then
      lastZoneId = zNow
      local co = (trackIdx == 6) and Z6_CALLOUTS[zNow] or Z5_CALLOUTS[zNow]
      if co then
        showBubble(co, 1.5, C.amber)
      end
    end
  end
  skyScroll = skyScroll + segs[baseIdx].curve * (pl.speed / maxSpd) * dt * 22.0
end

local function drawMenu()
  gfx.gradient(14, 24, 46, 26, 44, 82)
  gfx.text(14, 8, "LOLA-KART 3D  ·  6 STRECKEN  ·  LOLA-CUP", C.amber, 1)
  gfx.text(14, 21, "Waehle deinen Fahrer:", C.muted, 1)

  -- 3x3 Fahrergitter links
  local gx0, gy0, cw, ch, gap = 12, 34, 130, 92, 6
  for i = 1, #DRIVERS do
    local r = math.floor((i - 1) / 3)
    local c = (i - 1) % 3
    local x = gx0 + c * (cw + gap)
    local y = gy0 + r * (ch + gap)
    local sel = (i == selDriver)
    gfx.rect_outline(x, y, cw, ch, sel and C.cardSel or C.card, sel and C.orange or C.border)
    if sel then
      gfx.rect_outline(x + 1, y + 1, cw - 2, ch - 2, C.cardSel, C.amber)
    end
    drawModularKart2D(1, i, x + 65, y + 72, 0.68, 0, H, "rear", false, 0)
    local nm = DRIVERS[i].name
    local nw = gfx.text_width(nm, 1)
    gfx.text(x + math.floor((cw - nw) / 2), y + ch - 14, nm, sel and C.amber or C.white, 1)
  end

  -- Rechtes Panel (Modus + Strecke/Cup + Tempo + Hilfen + Start)
  local px, pw = 420, 210
  gfx.rect_outline(px, 8, pw, 316, C.panel, C.border)

  -- Modus-Schalter: Grand Prix vs Einzelrennen
  local isGp = (gameMode == "gp")
  gfx.rect_outline(px + 8,  14, 94, 26, isGp and C.orange or C.card, isGp and C.amber or C.border)
  gfx.rect_outline(px + 106, 14, 94, 26, (not isGp) and C.blue or C.card, (not isGp) and C.padCyan or C.border)
  local gL, eL = "GRAND PRIX", "EINZEL"
  gfx.text(px + 8 + math.floor((94 - gfx.text_width(gL, 1)) / 2), 24, gL, isGp and C.white or C.muted, 1)
  gfx.text(px + 106 + math.floor((94 - gfx.text_width(eL, 1)) / 2), 24, eL, (not isGp) and C.white or C.muted, 1)

  if isGp then
    gfx.rect_outline(px + 8, 46, pw - 16, 56, C.card, C.amber)
    gfx.text(px + 16, 53, "LOLA-CUP · 6 RENNEN", C.amber, 1)
    gfx.text(px + 12, 68, "Ring·Garten·Wohnz·Mond·Zoom·Ausfl", C.white, 1)
    local md = gpBestMedal[speedTier] or 0
    local mTxt = (md == 1) and "GOLD" or ((md == 2) and "SILBER" or ((md == 3) and "BRONZE" or "POKAL"))
    local bp = gpBestPts[speedTier] or 0
    local rec = (bp > 0) and string.format("Rekord: %d/60 Pkt · %s", bp, mTxt) or "Noch kein Pokal erfahren"
    gfx.text(px + 16, 84, rec, (bp > 0) and C.green or C.muted, 1)
  else
    local trLabels = { "1: Ring", "2: Garten", "3: Wohnz.", "4: Mond", "5: Zoomies 3D", "6: Ausflug 3D" }
    local trCols   = { C.orange, C.greenDk, C.pink, C.blue, C.pink, C.greenDk }
    local trRims   = { C.amber,  C.green,   C.amber, C.padCyan, C.amber, C.padCyan }
    for tr = 1, 6 do
      local row = math.floor((tr - 1) / 2)
      local col = (tr - 1) % 2
      local bx = px + 8 + col * 98
      local by = 44 + row * 20
      local active = (trackIdx == tr)
      gfx.rect_outline(bx, by, 94, 18, active and trCols[tr] or C.card, active and trRims[tr] or C.border)
      local lbl = trLabels[tr]
      gfx.text(bx + math.floor((94 - gfx.text_width(lbl, 1)) / 2), by + 5, lbl, active and C.white or C.muted, 1)
    end
  end

  gfx.text(px + 10, 105, "TEMPOSTUFE (SCHWIERIGKEIT)", C.muted, 1)
  for t = 1, 3 do
    local ty = 115 + (t - 1) * 26
    local active = (speedTier == t)
    gfx.rect_outline(px + 8, ty, pw - 16, 23, active and C.orange or C.card, active and C.amber or C.border)
    gfx.text(px + 16, ty + 8, SPEED_TIERS[t].name, active and C.white or C.muted, 1)
    local sw = gfx.text_width(SPEED_TIERS[t].short, 1)
    gfx.text(px + pw - 16 - sw, ty + 8, SPEED_TIERS[t].short, active and C.amber or C.muted, 1)
  end

  -- Kompakte Hilfen + 3D-Aufloesung
  gfx.rect_outline(px + 8, 193, 94, 20, assistOn and C.greenDk or C.card, assistOn and C.green or C.border)
  local aLbl = assistOn and "Hilfe: AN" or "Hilfe: AUS"
  gfx.text(px + 8 + math.floor((94 - gfx.text_width(aLbl, 1)) / 2), 200, aLbl, C.white, 1)

  local iLbl = hasImu and (imuOn and "IMU: AN" or "IMU: AUS") or "Kein IMU"
  gfx.rect_outline(px + 106, 193, 94, 20, imuOn and C.blue or C.card, imuOn and C.padCyan or C.border)
  gfx.text(px + 106 + math.floor((94 - gfx.text_width(iLbl, 1)) / 2), 200, iLbl, hasImu and C.white or C.muted, 1)

  local resNames = { "3D: 320p", "3D: 480p", "3D: 640p" }
  local resCols = { C.card, C.blue, C.purple or C.greenDk }
  local resRims = { C.border, C.padCyan, C.amber }
  gfx.rect_outline(px + 8, 217, 94, 21, resCols[res3dMode], resRims[res3dMode])
  local rLbl = resNames[res3dMode]
  gfx.text(px + 8 + math.floor((94 - gfx.text_width(rLbl, 1)) / 2), 224, rLbl, C.white, 1)

  local kc = KART_COLORS[selKartCol] or KART_COLORS[1]
  gfx.rect_outline(px + 106, 217, 94, 21, C.card, C.amber)
  gfx.rect_outline(px + 111, 222, 11, 11, kc.c565 or C.pink, C.white)
  gfx.text(px + 126, 224, "KART/FARBE", C.amber, 1)

  if isGp then
    gfx.text(px + 10, 244, "6 Strecken · Cup-Wertung: 10-8-6-4-2-1", C.amber, 1)
  else
    local bt = bestTenths[trackIdx][speedTier] / 10.0
    gfx.text(px + 10, 244, TRACKS[trackIdx].short .. " " .. SPEED_TIERS[speedTier].short .. " · Best: " .. fmtTime(bt), C.amber, 1)
  end

  gfx.rect_outline(px + 8, 258, pw - 16, 56, C.orange, C.amber)
  local st = isGp and "CUP STARTEN!" or "STARTEN!"
  local stw = gfx.text_width(st, 2)
  gfx.text(px + math.floor((pw - stw) / 2), 279, st, C.white, 2)
end

local function drawStatDots(x, y, val, col)
  for s = 1, 5 do
    gfx.rect(x + (s - 1) * 11, y, 9, 5, (s <= val) and col or C.card)
  end
end

local function drawGarage()
  gfx.gradient(14, 24, 46, 26, 44, 82)
  local drv = DRIVERS[selDriver] or DRIVERS[1]
  local krt = KARTS[selKart] or KARTS[1]
  local col = KART_COLORS[selKartCol] or KART_COLORS[1]
  local now = game.time()

  gfx.text(14, 9, "GARAGE  ·  KART-MODELL & LACKFARBE", C.amber, 1)
  local dTag = "Fahrer: " .. drv.name
  gfx.text(W - 14 - gfx.text_width(dTag, 1), 9, dTag, C.padCyan, 1)

  -- Linke Live-Vorschau (Geradeaus & 35°-Kurve nebeneinander)
  gfx.rect_outline(12, 26, 276, 250, C.panel, C.border)
  gfx.rect_outline(20, 34, 260, 148, C.card, C.border)

  local bob = math.sin(now * 8) * 1.1
  local gPhase = math.floor(now * 0.72) % 3
  local gAng = (gPhase == 0) and "soft" or ((gPhase == 1) and "turn" or "drift")
  local gLbl = (gPhase == 0) and "LEICHT" or ((gPhase == 1) and "KURVE" or "DRIFT!")
  drawModularKart2D(1, selDriver, 84, 152 + bob, 1.14, 0, H, "rear", false, 0)
  drawModularKart2D(1, selDriver, 210, 152 + bob, 1.14, 0, H, gAng, false, 0)
  gfx.text(84 - math.floor(gfx.text_width("GERADE", 1) / 2), 166, "GERADE", C.muted, 1)
  gfx.text(210 - math.floor(gfx.text_width(gLbl, 1) / 2), 166, gLbl, C.amber, 1)

  gfx.text(22, 190, krt.name .. " · " .. col.name, C.white, 1)
  gfx.text(22, 203, krt.tag, C.amber, 1)

  -- Kompakte Balance-Info (aktiv: leichte Kart-Unterschiede im Rennen)
  local labels = { "Tempo", "Beschl.", "Kurven", "Offroad" }
  local cols = { C.padCyan, C.green, C.pink, C.amber }
  for i = 1, 4 do
    local rx = (i <= 2) and 22 or 154
    local ry = 224 + ((i - 1) % 2) * 20
    gfx.text(rx, ry, labels[i], C.muted, 1)
    drawStatDots(rx + 48, ry + 1, krt.stats[i] or 3, cols[i])
  end

  -- Rechts oben: 1. Kart-Modell (2x2)
  gfx.rect_outline(298, 26, 330, 126, C.panel, C.border)
  gfx.text(308, 34, "1. KART-MODELL WAEHLEN:", C.amber, 1)
  for k = 1, #KARTS do
    local row = math.floor((k - 1) / 2)
    local colI = (k - 1) % 2
    local bx = 308 + colI * 158
    local by = 48 + row * 48
    local active = (selKart == k)
    gfx.rect_outline(bx, by, 152, 42, active and C.cardSel or C.card, active and C.orange or C.border)
    gfx.text(bx + 8, by + 9, KARTS[k].name, active and C.white or C.muted, 1)
    gfx.text(bx + 8, by + 23, KARTS[k].tag, active and C.amber or C.silverDk, 1)
  end

  -- Rechts mitte: 2. Lackfarbe (4x2)
  gfx.rect_outline(298, 158, 330, 118, C.panel, C.border)
  gfx.text(308, 166, "2. LACKFARBE:", C.amber, 1)
  for cI = 1, #KART_COLORS do
    local row = math.floor((cI - 1) / 4)
    local colI = (cI - 1) % 4
    local bx = 308 + colI * 79
    local by = 180 + row * 44
    local active = (selKartCol == cI)
    local kc2 = KART_COLORS[cI]
    gfx.rect_outline(bx, by, 73, 38, active and C.cardSel or C.card, active and C.amber or C.border)
    gfx.rect_outline(bx + 6, by + 6, 61, 14, kc2.c565 or C.pink, active and C.white or C.border)
    gfx.text(bx + math.floor((73 - gfx.text_width(kc2.name, 1)) / 2), by + 25, kc2.name, active and C.white or C.muted, 1)
  end

  -- Unten: Zurueck & Starten
  gfx.rect_outline(12, 284, 276, 38, C.card, C.border)
  local bTxt = "ZURUECK ZUM MENUE"
  gfx.text(12 + math.floor((276 - gfx.text_width(bTxt, 1)) / 2), 299, bTxt, C.white, 1)

  gfx.rect_outline(298, 284, 330, 38, C.orange, C.amber)
  local gTxt = (gameMode == "gp") and "UEBERNEHMEN & CUP STARTEN!" or "UEBERNEHMEN & STARTEN!"
  gfx.text(298 + math.floor((330 - gfx.text_width(gTxt, 1)) / 2), 299, gTxt, C.white, 1)
end

local function drawGlassButton(r, lbl, rimCol, activeFillCol, pressed, alphaBase, useBigGlyph)
  local fillCol = pressed and activeFillCol or C.padDark
  local alp = pressed and 185 or alphaBase
  gfx.rect_alpha(r.x, r.y, r.w, r.h, fillCol, alp)
  gfx.rect(r.x, r.y, r.w, 2, rimCol)
  gfx.rect(r.x, r.y + r.h - 2, r.w, 2, rimCol)
  gfx.rect(r.x, r.y, 2, r.h, rimCol)
  gfx.rect(r.x + r.w - 2, r.y, 2, r.h, rimCol)
  local sc = useBigGlyph and 3 or 1
  local tw = gfx.text_width(lbl, sc)
  gfx.text(r.x + math.floor((r.w - tw) / 2), r.y + math.floor((r.h - 7 * sc) / 2), lbl, C.white, sc)
end

-- Drift-Animation: Reifenspuren + Reifenqualm (hinter dem Kart) & Funkenfontaene + Ladebalken (vor den Hinterraedern)
local function drawDriftSkidMarks(kx, ky, scale, now)
  if not drifting or driftDir == 0 then return end
  local outDir = -driftDir
  local sc = clamp(scale or 1.0, 0.5, 1.5)
  local y0 = math.floor(ky - 2 * sc)
  local wL = math.floor(kx - 18 * sc)
  local wR = math.floor(kx + 18 * sc)
  local dxTail = math.floor(outDir * 24 * sc)
  local dyTail = math.floor(14 * sc)
  local jitter = math.floor(math.sin(now * 40) * 1.5)
  -- Dunkle Gummi-Schleifspuren schraeg nach aussen-hinten
  gfx.line(wL, y0, wL + dxTail + jitter, y0 + dyTail, C.shadow)
  gfx.line(wL + 1, y0, wL + dxTail + 1 + jitter, y0 + dyTail, C.shadow)
  gfx.line(wR, y0, wR + dxTail - jitter, y0 + dyTail, C.shadow)
  gfx.line(wR + 1, y0, wR + dxTail + 1 - jitter, y0 + dyTail, C.shadow)
  -- Aufsteigende weisse Reifen-Rauchwoelkchen an beiden Hinterraedern
  for i = 0, 2 do
    local ph = (now * 7.5 + i * 0.33) % 1.0
    local sx = (i == 1 and wR or wL) + outDir * (6 + ph * 22) * sc
    local sy = y0 - (2 + ph * 14) * sc
    local pr = math.max(2, math.floor((5.5 - ph * 3.0) * sc))
    gfx.circle(math.floor(sx), math.floor(sy), pr, (ph < 0.45) and C.white or C.puff)
  end
end

local function drawDriftSparksAndBar(kx, ky, scale, now)
  local sc = clamp(scale or 1.0, 0.5, 1.5)
  -- Kurzer Turbo-Aufblitz beim Loesen eines geladenen Drifts
  if driftPopTimer > 0 then
    local u = 1.0 - (driftPopTimer / 0.26)
    local rPop = math.floor((14 + u * 26) * sc)
    local cy = math.floor(ky - 16 * sc)
    gfx.circle(math.floor(kx), cy, math.max(4, math.floor((14 - u * 10) * sc)), driftPopCol)
    for k = -2, 2 do
      local ang = k * 0.42
      local x1 = math.floor(kx + math.sin(ang) * rPop)
      local y1 = math.floor(cy - math.cos(ang) * rPop * 0.55)
      local x2 = math.floor(kx + math.sin(ang) * (rPop + 12 * sc))
      local y2 = math.floor(cy - math.cos(ang) * (rPop + 12 * sc) * 0.55)
      gfx.line(x1, y1, x2, y2, (k % 2 == 0) and C.white or driftPopCol)
    end
  end
  if not drifting or driftDir == 0 then return end

  local outDir = -driftDir
  local tier = (driftCharge >= 1.60) and 2 or ((driftCharge >= 0.70) and 1 or 0)
  local sparkC = (tier == 2) and C.gold or ((tier == 1) and C.orange or C.padCyan)
  local coreC  = (tier == 2) and C.white or ((tier == 1) and C.amber or C.white)
  local yWheel = math.floor(ky - 4 * sc)
  local pulse  = math.floor(math.sin(now * 34) * 2)

  -- Lebendige Funken-Fontaenen vor beiden Hinterraedern (schraeg entgegen Driftrichtung)
  for side = -1, 1, 2 do
    local wx = math.floor(kx + side * 18 * sc)
    local isOuter = (side == outDir)
    local glowR = math.max(3, math.floor(((isOuter and 5 or 4) + tier * 1.6) * sc)) + (pulse > 0 and 1 or 0)
    gfx.circle(wx, yWheel, glowR, sparkC)
    gfx.circle(wx, yWheel, math.max(2, math.floor(glowR * 0.55)), coreC)

    local nRays = (tier == 2) and 4 or 3
    for j = 1, nRays do
      local ph = (now * (10 + j * 2.5) + j * 0.37 + (side > 0 and 0.5 or 0)) % 1.0
      local len = (10 + tier * 5 + ph * (12 + tier * 5)) * sc
      local spreadY = -((j - 1.4) * 5.5 + ph * 10.0) * sc
      local sx1 = wx + math.floor(outDir * ph * 6 * sc)
      local sy1 = yWheel + math.floor(spreadY * 0.25)
      local sx2 = wx + math.floor(outDir * len)
      local sy2 = yWheel + math.floor(spreadY)
      gfx.line(sx1, sy1, sx2, sy2, sparkC)
      gfx.circle(sx2, sy2, (tier >= 1 and isOuter) and 2 or 1, coreC)
    end
  end

  -- Kompakter Drift-Ladebalken direkt unter dem Kart (inkl. Mini-Turbo-Markierung)
  local bw = math.floor(48 * sc)
  local bx = math.floor(kx - bw * 0.5)
  local by = math.floor(ky + 5 * sc)
  gfx.rect_alpha(bx - 1, by - 1, bw + 2, 7, C.padDark, 190)
  local fillW = math.max(2, math.floor(bw * clamp(driftCharge / 1.60, 0.04, 1.0)))
  gfx.rect(bx, by, fillW, 5, sparkC)
  local miniX = bx + math.floor(bw * (0.70 / 1.60))
  gfx.rect(miniX, by - 1, 1, 7, C.white)
end

local function drawKartWithEffects(r, kx, ky, scale, lean, clipY, now)
  local slideX = (r.isPlayer and driftAnim > 0.01) and (driftDir * 7.5 * driftAnim * scale + (drifting and math.sin(now * 46) * 1.4 or 0)) or 0
  local drawX = kx + slideX
  local sw = math.floor(42 * scale)
  local sh = math.floor(7 * scale)
  if sw > 10 and sh > 2 and ky - 2 < clipY then
    gfx.rect(math.floor(drawX - sw), math.floor(ky - sh), sw * 2, sh, C.shadow)
  end

  -- Lebendiges Motor-Huepfen waehrend der Fahrt
  local bounce = (r.speed > 40) and math.sin(now * 26 + r.drv * 1.7) * 1.1 or 0
  local yDraw = ky + bounce

  local bTint = (trackIdx == 2) and C.t2Pad or ((trackIdx == 3) and C.t3Pad or ((trackIdx == 4) and C.t4Pad or C.padCyan))
  if r.starTimer > 0 then
    local pulse = math.floor(math.sin(now * 18) * 3)
    gfx.circle(drawX, yDraw - math.floor(32 * scale), math.max(10, math.floor(46 * scale)) + pulse, (math.floor(now * 12) % 2 == 0) and C.gold or C.padCyan)
  elseif r.boostTimer > 0 then
    gfx.circle(drawX, yDraw - math.floor(12 * scale), math.max(6, math.floor(26 * scale)), bTint)
  elseif r.blinkTimer > 0 and (math.floor(now * 14) % 2) == 0 then
    gfx.circle(drawX, yDraw - math.floor(26 * scale), math.max(8, math.floor(38 * scale)), C.white)
  end

  -- Niedliche Auspuff-Woelkchen & Drift-Reifenspuren hinter dem Spieler-Kart
  if r.isPlayer and r.speed > 180 and yDraw < clipY then
    local pf = (now * 11) % 1.0
    local puffCol = (r.boostTimer > 0) and bTint or C.puff
    local pr = (r.boostTimer > 0) and 4 or 3
    gfx.circle(drawX - 12 - pf * 3, yDraw - 6 - pf * 8, pr, puffCol)
    gfx.circle(drawX + 12 + pf * 3, yDraw - 8 - ((pf + 0.5) % 1.0) * 8, pr, puffCol)
  end
  if r.isPlayer and yDraw < clipY then
    drawDriftSkidMarks(drawX, yDraw, scale, now)
  end

  local angKey, flip, drvLeanExtra = selectKartAngle(r, now, nil)
  local effLean = lean + (r.isPlayer and (driftDir * 4.0 * driftAnim) or 0)
  drawModularKart2D(r.kartSlot or 1, r.drv, drawX, yDraw, scale, effLean, clipY, angKey, flip, drvLeanExtra)
  if r.isPlayer and yDraw < clipY then
    drawDriftSparksAndBar(drawX, yDraw, scale, now)
  end
end

local function drawRaceHudOverlay(pl, now, lastPlX, lastPlY)
  if pl.boostTimer > 0 or pl.starTimer > 0 then
    local slCol = (pl.starTimer > 0) and C.gold or ((trackIdx == 2) and C.t2Pad or ((trackIdx == 3) and C.t3Pad or ((trackIdx == 4) and C.t4Pad or C.padCyan)))
    local ph = math.floor(now * 28) % 24
    for i = 0, 3 do
      local yL = 136 + i * 38 + ph
      gfx.line(0, yL, 42, yL + 16, slCol)
      gfx.line(W, yL, W - 42, yL + 16, slCol)
    end
  end

  -- 4) Minimap oben rechts (auf Strecke 5 inkl. 2D-Wohnzimmer-Moebelumriss!)
  gfx.rect_alpha(548, 8, 82, 74, C.padDark, 155)
  gfx.rect_outline(548, 8, 82, 74, C.padDark, C.border)
  if use3d and trackIdx == 6 then
    -- Wohnanlage, goldener Spielplatz-Sandkasten, Flussband & Tiefgarage auf Minimap
    gfx.rect(565, 11, 27, 8, C.silverDk)
    gfx.rect(561, 23, 9, 13, C.z5TunSofaBg)
    gfx.rect(589, 36, 11, 14, C.silverDk)
    gfx.rect(604, 12, 12, 14, C.silverDk)
    gfx.rect(569, 47, 12, 9, C.amber)
    gfx.rect(554, 61, 68, 6, C.blue)
    gfx.rect(562, 20, 36, 11, C.shadow)
  elseif use3d then
    -- Rotes L-Sofa, Esstisch, TV-Lowboard & Bass-Box im 320x360-Grundriss auf der Minimap
    gfx.rect(561, 37, 12, 26, C.z5TunSofaBg)
    gfx.rect(573, 57,  4,  6, C.z5TunSofaBg)
    gfx.rect(581, 14, 22, 17, C.kibble)
    gfx.rect(606, 36, 13, 16, C.silverDk)
    gfx.rect(610, 61,  9,  6, C.shadow)
  end
  local mStep = 4
  for i = 1, NUM_SEGS, mStep do
    local p1 = mapPts[i]
    local p2 = mapPts[((i + mStep - 1) % NUM_SEGS) + 1]
    gfx.line(p1.x, p1.y, p2.x, p2.y, C.white)
  end
  for ri = #racers, 1, -1 do
    local r = racers[ri]
    local mIdx = (math.floor(r.z / SEG_LEN) % NUM_SEGS) + 1
    local mp = mapPts[mIdx]
    gfx.circle(mp.x, mp.y, r.isPlayer and 4 or 2, r.isPlayer and C.orange or DRIVERS[r.drv].c565)
  end

  -- 5) HUD-Karte oben links
  local kmh = math.floor(pl.speed * SPEED_TIERS[speedTier].kmhScale)
  gfx.rect_alpha(8, 8, 162, 50, C.padDark, 165)
  local barC = (trackIdx == 2 or trackIdx == 6) and C.green or (((trackIdx == 3) or (trackIdx == 5)) and C.pink or ((trackIdx == 4) and C.gold or C.amber))
  gfx.rect(8, 8, 3, 50, barC)
  gfx.text(16, 13, string.format("%d. PLATZ", pl.rank), C.amber, 2)
  gfx.text(16, 34, string.format("Runde %d/%d  ·  %d km/h", math.min(pl.lap, TOTAL_LAPS), TOTAL_LAPS, kmh), C.white, 1)
  if imuOn and hasImu then
    local il = imuBraking and "IMU: BREMSE" or (drifting and "IMU: DRIFT!" or (imuDriftHeld and "IMU: HUEPF" or "IMU: AKTIV"))
    local ic = drifting and ((driftCharge >= 1.60) and C.gold or ((driftCharge >= 0.70) and C.orange or C.padCyan)) or (imuBraking and C.red or C.padCyan)
    gfx.text(16, 46, assistOn and (il .. " · HILFE: AN") or il, ic, 1)
  elseif gliderTimer > 0 then
    gfx.text(16, 46, "GLEITER AKTIV!", C.padCyan, 1)
  elseif math.abs(pl.x) > 1.06 and pl.starTimer <= 0 then
    local offTxt = (math.abs(pl.x) > 1.48) and (use3d and "WEIT ABSEITS!" or "ABSEITS! BREMSEN!") or (use3d and "RANDSTREIFEN!" or "ABSEITS!")
    gfx.text(16, 46, offTxt, (math.abs(pl.x) > 1.48) and C.red or C.amber, 1)
  elseif assistOn then
    gfx.text(16, 46, "HILFE: AN", C.green, 1)
  end
  if use3d then
    local zIdx = (math.floor(pl.z / SEG_LEN) % NUM_SEGS) + 1
    local zn = (segs[zIdx] and segs[zIdx].zone) or 1
    local zNames = (trackIdx == 6) and Z6_NAMES or Z5_NAMES
    gfx.rect_alpha(8, 60, 162, 16, C.padDark, 155)
    gfx.text(14, 64, "EBENE: " .. (zNames[zn] or ""), C.padCyan, 1)
  end

  -- 6) Countdown / Suesse halbtransparente Comic-Sprechblase
  if state == "countdown" then
    local step = math.floor(cdTimer / 0.9)
    local txt = (step == 0) and "3" or ((step == 1) and "2" or ((step == 2) and "1" or "LOS!"))
    local col = (step >= 3) and C.green or C.amber
    local tw = gfx.text_width(txt, 4)
    gfx.rect_outline(math.floor(W / 2 - tw / 2 - 16), 72, tw + 32, 46, C.panel, col)
    gfx.text(math.floor(W / 2 - tw / 2), 82, txt, col, 4)
  elseif now < bubbleUntil and bubbleTxt ~= "" then
    local tw = gfx.text_width(bubbleTxt, 1)
    local bw = tw + 22
    local cx = clamp(math.floor(lastPlX), math.floor(bw / 2) + 10, W - math.floor(bw / 2) - 10)
    local bx = math.floor(cx - bw / 2)
    local by = clamp(math.floor(lastPlY - 102), 78, 168)
    gfx.rect_alpha(bx, by, bw, 20, C.padDark, 148)
    gfx.rect(bx, by, bw, 1, bubbleCol)
    gfx.rect(bx, by + 19, bw, 1, bubbleCol)
    gfx.rect(bx, by, 1, 20, bubbleCol)
    gfx.rect(bx + bw - 1, by, 1, 20, bubbleCol)
    gfx.rect(cx - 4, by + 20, 8, 2, bubbleCol)
    gfx.rect(cx - 2, by + 22, 4, 2, bubbleCol)
    gfx.text(math.floor(cx - tw / 2), by + 7, bubbleTxt, C.white, 1)
  end

  -- 7) Glas-Buttons + Drift-Ladebalken
  drawGlassButton(PAD_L, "<", C.border, C.blue, inLeft, 68, true)
  drawGlassButton(PAD_R, ">", C.border, C.blue, inRight, 68, true)
  drawGlassButton(PAD_BRAKE, "BREMSE", C.red, C.red, inBrake or imuBraking, 120, false)
  local dCol = drifting and ((driftCharge >= 1.60) and C.gold or ((driftCharge >= 0.70) and C.orange or C.padCyan)) or C.blue
  local dLbl = drifting and ((driftCharge >= 1.60) and "SUPER!" or ((driftCharge >= 0.70) and "TURBO!" or "DRIFT!")) or ((driftHopArmed > 0) and "RICHTUNG!" or "DRIFT")
  drawGlassButton(PAD_DRIFT, dLbl, dCol, C.orange, inDrift or drifting or (driftHopArmed > 0), 120, false)
  if drifting then
    local bw = math.floor((PAD_DRIFT.w - 8) * clamp(driftCharge / 1.60, 0.05, 1.0))
    gfx.rect(PAD_DRIFT.x + 4, PAD_DRIFT.y + PAD_DRIFT.h - 6, bw, 3, dCol)
  end

  local itemLbl, itemCol = "ITEM", C.border
  if pl.rouletteTimer > 0 then
    itemLbl = "? ? ?"
    itemCol = C.pink
  elseif pl.item == "boost" then
    itemLbl = "BOOST!"
    itemCol = C.blue
  elseif pl.item == "star" then
    itemLbl = "UNVERW.!"
    itemCol = C.gold
  elseif pl.item == "yarn" then
    itemLbl = "ABSCHUSS!"
    itemCol = C.pink
  elseif pl.item == "napf" then
    itemLbl = "NAPF"
    itemCol = C.orange
  end
  drawGlassButton(PAD_ITEM, itemLbl, itemCol, itemCol, inItem or (pl.item ~= nil), (pl.item ~= nil) and 175 or 95, false)
end

local function drawCatGlider(sx, sy, sc, now, steerVis, isPlayer)
  local w = math.max(20, math.floor(44 * sc))
  local h = math.max(7, math.floor(14 * sc))
  local bob = math.sin(now * 8.0) * 2.5 * sc
  local cx = math.floor(sx + (steerVis or 0) * 7 * sc)
  local cy = math.floor(sy - math.floor(48 * sc) + bob)
  -- Stuetzstreben vom Gleiter zum Kart
  gfx.line(cx - math.floor(w * 0.45), cy + math.floor(h * 0.6), math.floor(sx - 8 * sc), math.floor(sy - 14 * sc), C.silver)
  gfx.line(cx + math.floor(w * 0.45), cy + math.floor(h * 0.6), math.floor(sx + 8 * sc), math.floor(sy - 14 * sc), C.silver)
  -- Bunter Katzenschirm-Fluegel + Katzenohren
  gfx.rect_outline(cx - w, cy, w * 2, h, C.pink, C.amber)
  gfx.rect(cx - math.floor(w * 0.45), cy + 1, math.floor(w * 0.9), math.max(3, h - 2), C.padCyan)
  local ew = math.max(4, math.floor(9 * sc))
  local eh = math.max(4, math.floor(8 * sc))
  gfx.rect_outline(cx - math.floor(w * 0.7), cy - eh, ew, eh, C.pink, C.amber)
  gfx.rect_outline(cx + math.floor(w * 0.7) - ew, cy - eh, ew, eh, C.pink, C.amber)
  if isPlayer then
    local wp = math.floor(now * 32) % 20
    for i = 0, 2 do
      local yL = 70 + i * 54 + wp
      gfx.line(18, yL, 48, yL + 10, C.white)
      gfx.line(W - 18, yL, W - 48, yL + 10, C.white)
    end
  end
end

local function drawDynObstacle3D(ob, sx, sy, sc, now, revBlink)
  local bx = math.floor(sx)
  local by = math.floor(sy)
  local k = ob.kind
  if k == "mower" then
    local w = math.max(8, math.floor(0.75 * sc))
    local h = math.max(5, math.floor(0.45 * sc))
    gfx.rect_outline(bx - w, by - h, w * 2, h, C.greenDk, C.padDark)
    gfx.rect(bx - math.floor(w * 0.7), by - h - math.max(2, math.floor(h * 0.35)), math.floor(w * 1.4), math.max(2, math.floor(h * 0.35)), C.green)
    local ledC = (math.floor(now * 6) % 2 == 0) and C.green or C.amber
    gfx.circle(bx, by - h, math.max(2, math.floor(3 * sc * 0.14)), ledC)
  elseif k == "ball" then
    local r = clamp(math.floor(0.42 * sc), 4, 24)
    gfx.circle(bx, by - r, r, C.white)
    gfx.circle(bx - math.floor(r * 0.35), by - math.floor(r * 1.2), math.max(2, math.floor(r * 0.35)), C.padDark)
    gfx.circle(bx + math.floor(r * 0.35), by - math.floor(r * 0.75), math.max(2, math.floor(r * 0.30)), C.padDark)
  elseif k == "sandball" then
    local r = clamp(math.floor(0.50 * sc), 4, 28)
    local bounce = math.abs(math.sin(now * 4.5)) * math.floor(r * 0.5)
    gfx.circle(bx, by - r - bounce, r, C.amber)
    gfx.rect(bx - math.floor(r * 0.7), by - r - bounce - 2, math.floor(r * 1.4), 4, C.red)
    gfx.circle(bx, by - r - bounce, math.max(2, math.floor(r * 0.35)), C.white)
  elseif k == "beetle" then
    local r = clamp(math.floor(0.40 * sc), 4, 22)
    gfx.circle(bx, by - math.floor(r * 0.8), r, C.red)
    gfx.circle(bx - math.floor(r * 0.35), by - r, math.max(1, math.floor(r * 0.25)), C.padDark)
    gfx.circle(bx + math.floor(r * 0.35), by - r, math.max(1, math.floor(r * 0.25)), C.padDark)
    local w1 = (math.floor(now * 14) % 2 == 0) and 2 or -2
    gfx.line(bx - r, by - 3, bx - r - 3, by + w1, C.padDark)
    gfx.line(bx + r, by - 3, bx + r + 3, by - w1, C.padDark)
  elseif k == "ducks" then
    local r = clamp(math.floor(0.32 * sc), 3, 18)
    local dir = (math.cos(now * ob.spd + ob.phase) >= 0) and 1 or -1
    -- Mama Ente + 2 Entenkueken im Gaensemarsch
    gfx.circle(bx, by - r, r, C.white)
    gfx.circle(bx + dir * math.floor(r * 0.8), by - math.floor(r * 1.4), math.max(2, math.floor(r * 0.45)), C.orange)
    for d = 1, 2 do
      local kx = bx - dir * d * math.floor(r * 1.8)
      local kr = math.max(2, math.floor(r * 0.62))
      local wob = math.floor(math.sin(now * 12 + d) * 2)
      gfx.circle(kx, by - kr - math.abs(wob), kr, C.gold)
    end
  elseif k == "garageCar" then
    local w = math.max(12, math.floor(1.05 * sc))
    local h = math.max(8, math.floor(0.70 * sc))
    gfx.rect_outline(bx - w, by - h, w * 2, h, C.blue, C.padDark)
    gfx.rect(bx - math.floor(w * 0.72), by - h - math.max(4, math.floor(h * 0.45)), math.floor(w * 1.44), math.max(4, math.floor(h * 0.45)), C.silver)
    gfx.rect(bx - w + 2, by - math.floor(h * 0.45), 4, 3, C.red)
    gfx.rect(bx + w - 6, by - math.floor(h * 0.45), 4, 3, C.red)
    if revBlink and (math.floor(now * 8) % 2 == 0) then
      gfx.circle(bx - math.floor(w * 0.4), by - math.floor(h * 0.35), math.max(2, math.floor(w * 0.16)), C.white)
      gfx.circle(bx + math.floor(w * 0.4), by - math.floor(h * 0.35), math.max(2, math.floor(w * 0.16)), C.white)
    end
  end
end

local function drawWorld3D()
  local pl = racers[1]
  local now = game.time()
  local px, py, pz, tx, ty, tz, rx, rz, pSeg = evalTrack3D(pl.z, pl.x)
  local seg = segs[pSeg]
  local targetYaw = (seg and seg.yaw or math.atan(tx, tz)) + (pl.relYaw or 0) * 0.55
  local camBack = 9.8
  local camHeight = 6.2
  local lookAhead = 16.5
  local limXMax = (trackIdx == 6) and 376.0 or 314.0
  local limZMax = (trackIdx == 6) and 416.0 or 354.0
  local limYMin = (trackIdx == 6) and -12.0 or 3.0
  local limYMax = (trackIdx == 6) and 95.0 or 134.0
  local pTun = seg and seg.tunnel or 0

  if not cam3dReady then
    cam3dReady = true
    cam3dYaw = targetYaw
    cam3dX = clamp(px - math.sin(cam3dYaw) * camBack, 4.0, limXMax)
    cam3dY = clamp(py + camHeight, limYMin, limYMax)
    cam3dZ = clamp(pz - math.cos(cam3dYaw) * camBack, 4.0, limZMax)
    cam3dPitch = -0.27
  else
    local dy = targetYaw - cam3dYaw
    while dy > math.pi do dy = dy - 2 * math.pi end
    while dy < -math.pi do dy = dy + 2 * math.pi end
    cam3dYaw = cam3dYaw + dy * 0.16
    local txCam = clamp(px - math.sin(cam3dYaw) * camBack, 4.0, limXMax)
    local tzCam = clamp(pz - math.cos(cam3dYaw) * camBack, 4.0, limZMax)
    local tyCam = clamp(py + camHeight + hopZ * 0.010, limYMin, limYMax)
    if pTun == 3 and tyCam > -3.6 then tyCam = -3.6
    elseif (pTun == 1 or pTun == 2) and tyCam > 16.0 then tyCam = 16.0 end
    cam3dX = cam3dX + (txCam - cam3dX) * 0.36
    cam3dY = cam3dY + (tyCam - cam3dY) * 0.28
    cam3dZ = cam3dZ + (tzCam - cam3dZ) * 0.36
    if pTun == 3 and cam3dY > -3.6 then cam3dY = -3.6
    elseif (pTun == 1 or pTun == 2) and cam3dY > 16.0 then cam3dY = 16.0 end
    local lookX = px + tx * lookAhead
    local lookZ = pz + tz * lookAhead
    local lookY = py + 1.5 + ty * 6.5
    local distL = math.sqrt((lookX - cam3dX) * (lookX - cam3dX) + (lookZ - cam3dZ) * (lookZ - cam3dZ))
    local tgtPitch = clamp(math.atan(lookY - cam3dY, math.max(1.0, distL)), -0.58, 0.34)
    cam3dPitch = cam3dPitch + (tgtPitch - cam3dPitch) * 0.22
  end

  local skyClear = (trackIdx == 6 and pTun == 0) and gfx.rgb(122, 198, 250) or C.padDark
  r3d.render(cam3dX, cam3dY, cam3dZ, cam3dYaw, cam3dPitch, 268, skyClear)

  -- Alle 3D-Sprites (Karts, Item-Boxen & Robo-Feger) von hinten nach vorne mit Z-Buffer zeichnen
  local sprList = {}
  local sid = 0
  for ri = 1, #racers do
    local r = racers[ri]
    local kx, ky, kz, rtx, _, rtz = evalTrack3D(r.z, r.x)
    if r.isPlayer then ky = ky + hopZ * 0.012 end
    sid = sid + 1
    local dx, dy, dz = kx - cam3dX, ky - cam3dY, kz - cam3dZ
    local relYaw3d = nil
    if not r.isPlayer then
      local rYaw = math.atan(rtx, rtz)
      local viewYaw = math.atan(dx, dz)
      local dyaw = rYaw - viewYaw
      while dyaw >  math.pi do dyaw = dyaw - 2 * math.pi end
      while dyaw < -math.pi do dyaw = dyaw + 2 * math.pi end
      relYaw3d = dyaw
    end
    sprList[#sprList + 1] = { id = sid, kind = "r", obj = r, wx = kx, wy = ky, wz = kz, d2 = dx*dx + dy*dy + dz*dz, relYaw3d = relYaw3d }
  end
  if sprRoboVac then
    for _, v in ipairs(vacuums) do
      local vx = math.sin(now * 1.45 + v.phase) * 0.72
      local x, y, z = evalTrack3D(v.z, vx)
      local dx, dy, dz = x - cam3dX, y - cam3dY, z - cam3dZ
      local d2 = dx*dx + dy*dy + dz*dz
      if d2 < 19600 then
        sid = sid + 1
        sprList[#sprList + 1] = { id = sid, kind = "v", obj = v, wx = x, wy = y, wz = z, d2 = d2, flip = (math.cos(now * 1.45 + v.phase) < 0) }
      end
    end
  end
  if #dynObs > 0 then
    for _, ob in ipairs(dynObs) do
      local ox, revBlink = evalDynObsX(ob, now)
      local x, y, z = evalTrack3D(ob.z, ox)
      local dx, dy, dz = x - cam3dX, y - cam3dY, z - cam3dZ
      local d2 = dx*dx + dy*dy + dz*dz
      if d2 < 22500 then
        sid = sid + 1
        sprList[#sprList + 1] = { id = sid, kind = "o", obj = ob, revBlink = revBlink, wx = x, wy = y + 0.45, wz = z, d2 = d2 }
      end
    end
  end
  if sprBox then
    for _, bSeg in ipairs(boxSegs) do
      local s = segs[bSeg]
      if s then
        local dx0, dy0, dz0 = s.wx - cam3dX, s.wy - cam3dY, s.wz - cam3dZ
        if dx0*dx0 + dy0*dy0 + dz0*dz0 < 19600 then
          local bz = (bSeg - 0.5) * SEG_LEN
          for slot = 1, 3 do
            if (boxRespawn[bSeg * 10 + slot] or 0) <= now then
              local bx, by, bzv = evalTrack3D(bz, LANES[slot])
              local bob = math.sin(now * 5.0 + bSeg + slot) * 0.22
              local dx, dy, dz = bx - cam3dX, by - cam3dY, bzv - cam3dZ
              sid = sid + 1
              sprList[#sprList + 1] = { id = sid, kind = "b", wx = bx, wy = by + 0.48 + bob, wz = bzv, d2 = dx*dx + dy*dy + dz*dz }
            end
          end
        end
      end
    end
  end

  if #sprList > 1 then
    table.sort(sprList, function(a, b)
      if a.d2 ~= b.d2 then return a.d2 > b.d2 end
      return a.id < b.id
    end)
  end

  local lastPlX, lastPlY = W * 0.5, 250
  for _, it in ipairs(sprList) do
    if it.kind == "r" then
      local r = it.obj
      local angKey, flip, drvLeanExtra = selectKartAngle(r, now, it.relYaw3d)
      local spB, spD, spL = getModularAngleSprites(r.kartSlot or 1, r.drv, angKey)
      if spB then
        local bounce = (r.speed > 40) and math.sin(now * 26 + r.drv * 1.7) * 0.05 or 0
        local vib = (r.isPlayer and drifting) and (math.sin(now * 46) * 1.4) or 0
        local lean = r.isPlayer and (r.steerVis * 1.5 + driftDir * 3.8 * driftAnim + vib) or (r.steerVis * 1.3)
        local wyMod = it.wy + 0.42 + bounce
        local vis, sx, sy, sc = r3d.sprite(spB, it.wx, wyMod, it.wz, 2.95, lean, flip)
        if vis then
          if r.isPlayer then
            drawDriftSkidMarks(sx, sy, 1.0, now)
          end
          if spD then r3d.sprite(spD, it.wx, wyMod, it.wz, 2.95, lean + drvLeanExtra, flip) end
          if spL then r3d.sprite(spL, it.wx, wyMod, it.wz, 2.95, lean, flip) end
          if r.isPlayer then
            lastPlX, lastPlY = sx, sy
            if r.speed > 180 then
              local pf = (now * 11) % 1.0
              local pCol = (r.boostTimer > 0) and C.t3Pad or C.puff
              local pr = (r.boostTimer > 0) and 4 or 3
              gfx.circle(sx - 12 - pf * 3, sy - 6 - pf * 8, pr, pCol)
              gfx.circle(sx + 12 + pf * 3, sy - 8 - ((pf + 0.5) % 1.0) * 8, pr, pCol)
            end
            drawDriftSparksAndBar(sx, sy, 1.0, now)
          end
          if r.starTimer > 0 then
            local pulse = math.floor(math.sin(now * 18) * 3)
            gfx.circle(sx, sy - math.floor(30 * sc), math.max(8, math.floor(40 * sc)) + pulse, (math.floor(now * 12) % 2 == 0) and C.gold or C.padCyan)
          elseif r.boostTimer > 0 then
            gfx.circle(sx, sy - math.floor(10 * sc), math.max(5, math.floor(20 * sc)), C.t3Pad)
          end
          local rSeg = (math.floor(r.z / SEG_LEN) % NUM_SEGS) + 1
          if (r.isPlayer and gliderTimer > 0) or ((not r.isPlayer) and segs[rSeg] and segs[rSeg].glide) then
            drawCatGlider(sx, sy, 0.95, now, r.steerVis, r.isPlayer)
          end
          if r.isPlayer and gliderDustTimer > 0 then
            local p = (1.0 - gliderDustTimer / 0.28)
            local dr = math.max(2, math.floor(7 * (1.0 - p)))
            gfx.circle(math.floor(sx - 18 - p * 18), math.floor(sy - 4 - p * 6), dr, C.puff)
            gfx.circle(math.floor(sx + 18 + p * 18), math.floor(sy - 4 - p * 6), dr, C.puff)
          end
        end
      end
    elseif it.kind == "v" then
      r3d.sprite(sprRoboVac, it.wx, it.wy + 0.48, it.wz, 1.65, 0, it.flip)
    elseif it.kind == "o" then
      local vis, osx, osy, osc = r3d.project(it.wx, it.wy, it.wz)
      if vis and osc > 5 then
        drawDynObstacle3D(it.obj, osx, osy, osc, now, it.revBlink)
      end
    else
      r3d.sprite(sprBox, it.wx, it.wy + 0.15, it.wz, 1.95, 0, false)
    end
  end

  for _, tr in ipairs(traps) do
    local tx3, ty3, tz3 = evalTrack3D(tr.z, tr.x)
    local dx3, dz3 = tx3 - cam3dX, tz3 - cam3dZ
    if dx3 * dx3 + dz3 * dz3 < 4900 and math.abs(ty3 - py) < 10.0 then
      local vis, sx, sy, sc = r3d.project(tx3, ty3 + 0.45, tz3)
      if vis and sc > 8 then
        local rad = clamp(math.floor(0.24 * sc), 2, 12)
        gfx.circle(math.floor(sx), math.floor(sy) - rad, rad, C.kibble)
        gfx.circle(math.floor(sx), math.floor(sy) - rad, math.max(1, math.floor(rad * 0.5)), C.amber)
      end
    end
  end
  for _, y in ipairs(yarns) do
    local yx3, yy3, yz3 = evalTrack3D(y.z, y.x)
    local dx3, dz3 = yx3 - cam3dX, yz3 - cam3dZ
    if dx3 * dx3 + dz3 * dz3 < 4900 and math.abs(yy3 - py) < 10.0 then
      local vis, sx, sy, sc = r3d.project(yx3, yy3 + 0.50, yz3)
      if vis and sc > 8 then
        local rad = clamp(math.floor(0.30 * sc), 2, 14)
        gfx.circle(math.floor(sx), math.floor(sy) - rad, rad, C.pink)
        gfx.circle(math.floor(sx), math.floor(sy) - rad, math.max(1, math.floor(rad * 0.5)), C.white)
      end
    end
  end

  drawRaceHudOverlay(pl, now, lastPlX, lastPlY)
end

local function drawWorld()
  local pl = racers[1]
  local camZ = (pl.z - CAM_BACK + TRACK_LEN) % TRACK_LEN
  local camX = pl.x * 0.86
  local baseFloat = camZ / SEG_LEN
  local baseIdx = (math.floor(baseFloat) % NUM_SEGS) + 1
  local frac = baseFloat - math.floor(baseFloat)
  local nextIdx = (baseIdx % NUM_SEGS) + 1
  local camRoadY = segs[baseIdx].y + (segs[nextIdx].y - segs[baseIdx].y) * frac
  local camY = camRoadY + CAM_H

  local horizonY = 120
  local now = game.time()
  -- 1) Nano Banana 3 Panorama (ultra-schnelles 512px Parallax-Scrolling)
  if sprBg[trackIdx] then
    gfx.bg_scroll(sprBg[trackIdx], 0, math.floor(skyScroll), horizonY)
  else
    gfx.gradient(28, 108, 224, 186, 232, 255, 0, horizonY + 2)
  end

  if trackIdx == 5 then
    local tunId = segs[baseIdx].tunnel or 0
    if tunId > 0 then
      local tCol = (tunId == 1) and C.z5TunSofaBg or C.z5TunTvBg
      local rCol = (tunId == 1) and C.z5TunSofaRim or C.z5TunTvRim
      gfx.rect(0, 0, W, 24, tCol)
      gfx.rect(0, 22, W, 3, rCol)
    end
  end

  -- Gimmick auf Mondschein-Daecher: Goldene Sternschnuppen am Nachthimmel!
  if trackIdx == 4 then
    for s = 0, 1 do
      local ph = (now * 0.55 + s * 0.48) % 1.0
      if ph < 0.36 then
        local u = ph / 0.36
        local hx = 140 + s * 290 + u * 165
        local hy = 12 + s * 14 + u * 44
        gfx.line(hx - 24, hy - 8, hx, hy, C.gold)
        gfx.circle(hx, hy, 2, C.white)
      end
    end
  end

  -- Alle Fahrer relativ zur Kamera-Position (0 .. TRACK_LEN) einordnen + _dCam merken
  local segByIdx = {}
  for ri = 1, #racers do
    local r = racers[ri]
    local dCam = (r.z - camZ + TRACK_LEN) % TRACK_LEN
    r._dCam = dCam
    if dCam >= 40 and dCam < DRAW_DIST * SEG_LEN then
      local segN = clamp(math.floor((dCam / SEG_LEN) + frac) + 1, 1, DRAW_DIST)
      local list = segByIdx[segN]
      if not list then segByIdx[segN] = { ri } else list[#list + 1] = ri end
    end
  end
  local hasTraps = (#traps > 0)
  local hasYarns = (#yarns > 0)

  -- Themenfarben waehlen
  local tGrassA, tGrassB, tCurbA, tCurbB, tRoadA, tRoadB, tLine, tPad
  local tPuddle = (trackIdx == 3) and C.milkPud or C.puddle
  if trackIdx == 2 then
    tGrassA, tGrassB, tCurbA, tCurbB = C.t2GrassA, C.t2GrassB, C.t2CurbA, C.t2CurbB
    tRoadA,  tRoadB,  tLine,  tPad    = C.t2RoadA,  C.t2RoadB,  C.t2Line,  C.t2Pad
  elseif trackIdx == 3 then
    tGrassA, tGrassB, tCurbA, tCurbB = C.t3GrassA, C.t3GrassB, C.t3CurbA, C.t3CurbB
    tRoadA,  tRoadB,  tLine,  tPad    = C.t3RoadA,  C.t3RoadB,  C.t3Line,  C.t3Pad
  elseif trackIdx == 4 then
    tGrassA, tGrassB, tCurbA, tCurbB = C.t4GrassA, C.t4GrassB, C.t4CurbA, C.t4CurbB
    tRoadA,  tRoadB,  tLine,  tPad    = C.t4RoadA,  C.t4RoadB,  C.t4Line,  C.t4Pad
  else
    tGrassA, tGrassB, tCurbA, tCurbB = C.t1GrassA, C.t1GrassB, C.t1CurbA, C.t1CurbB
    tRoadA,  tRoadB,  tLine,  tPad    = C.t1RoadA,  C.t1RoadB,  C.t1Line,  C.t1Pad
  end

  -- 2) 3D Strassensegmente von nah nach fern mit exakter Unterkanten-Interpolation
  local dx = -segs[baseIdx].curve * frac
  local xOffset = -(dx * frac)
  local scaleBot = (H - horizonY) / CAM_H
  local prevSX = W * 0.5 - camX * ROAD_HALF_W * scaleBot
  local prevSY = H + 20
  local prevRW = ROAD_HALF_W * scaleBot
  local clipY = H
  local proj = {}

  for n = 1, DRAW_DIST do
    local sIdx = ((baseIdx + n - 1) % NUM_SEGS) + 1
    local sg = segs[sIdx]
    local relZ = (n - frac) * SEG_LEN
    if relZ < 65 then relZ = 65 end
    local scale = FOV / relZ
    local wx = xOffset - camX * ROAD_HALF_W
    local sy = horizonY + (camY - sg.y) * scale
    local sx = W * 0.5 + wx * scale
    local rw = math.max(3, ROAD_HALF_W * scale)

    xOffset = xOffset + dx
    dx = dx + sg.curve * 0.85

    local segClip = clipY
    if sy < clipY and n > 1 then
      local yTop = math.max(horizonY, math.floor(sy))
      local yBot = clipY
      local xFar, rwFar = sx, rw
      local xNear, rwNear = prevSX, prevRW
      if prevSY > yBot and (prevSY - sy) > 0.5 then
        local u = (yBot - sy) / (prevSY - sy)
        xNear = sx + (prevSX - sx) * u
        rwNear = rw + (prevRW - rw) * u
      end

      local alt = (math.floor((sIdx - 1) / 3) % 2 == 0)
      local grassC, curbC, roadC, lineC, padUse
      if trackIdx == 5 then
        local zp = C.z5Pal[sg.zone or 1] or C.z5Pal[1]
        grassC = alt and zp.gA or zp.gB
        curbC  = alt and zp.cA or zp.cB
        roadC  = alt and zp.rA or zp.rB
        lineC  = (math.floor((sIdx - 1) / 2) % 2 == 0) and zp.ln or 0
        padUse = zp.pad
      else
        grassC = alt and tGrassA or tGrassB
        curbC  = alt and tCurbA  or tCurbB
        roadC  = alt and tRoadA  or tRoadB
        lineC  = (math.floor((sIdx - 1) / 2) % 2 == 0) and tLine or 0
        padUse = tPad
      end
      local padC   = sg.jumpRamp and C.rampGold or (sg.boost and padUse or 0)
      local padLn  = sg.jumpRamp and sg.rampLane or sg.boostLane
      local pudC   = sg.puddle and tPuddle or 0
      local check  = (sIdx <= 3)

      gfx.road_seg(yTop, yBot, xFar, rwFar, xNear, rwNear, grassC, curbC, roadC, lineC, padC, padLn, pudC, sg.puddleLane, check)
      clipY = yTop
    end

    proj[n] = { idx = sIdx, sx = sx, sy = sy, rw = rw, scale = scale, clipY = segClip, wx = wx, ry = sg.y }
    prevSX, prevSY, prevRW = sx, sy, rw
  end

  if clipY > horizonY then
    local fillC = tGrassB
    if trackIdx == 5 then
      local farSg = segs[proj[DRAW_DIST] and proj[DRAW_DIST].idx or baseIdx]
      local zp = C.z5Pal[(farSg and farSg.zone) or 1] or C.z5Pal[1]
      fillC = zp.gB
    end
    gfx.rect(0, horizonY, W, clipY - horizonY, fillC)
  end

  -- 3) Start-/Zielbogen, Streckenrand-Props, Gimmicks & alle Karts von hinten nach vorne
  local PROP_SPR = {
    [1] = sprTree, [2] = sprTires, [3] = sprFlag, [4] = sprBush,
    [5] = sprGnome, [6] = sprSun, [7] = sprCan, [8] = sprBird,
    [9] = sprCatTree, [10] = sprBasket, [11] = sprBlocks, [12] = sprRoboVac,
    [13] = sprLantern, [14] = sprOwl, [15] = sprStarLamp, [16] = sprTrophy,
    [17] = sprVinyl, [18] = sprRedSofa,
    [19] = sprSpeaker, [20] = sprTable,
  }
  local PROP_MULT = { 1.65, 0.85, 1.35, 1.05, 1.22, 1.30, 1.05, 1.35, 1.48, 1.08, 1.15, 0.85, 1.38, 1.30, 1.34, 1.28, 1.26, 1.40, 1.55, 1.38 }
  local PROP_OFF  = { 1.48, 1.24, 1.28, 1.42, 1.34, 1.42, 1.26, 1.46, 1.44, 1.30, 1.32, 1.28, 1.32, 1.38, 1.40, 1.36, 1.32, 1.46, 1.36, 1.44 }

  local lastPlX, lastPlY = W * 0.5, 250

  for n = DRAW_DIST, 1, -1 do
    local p = proj[n]
    local sIdx = p.idx
    local sg = segs[sIdx]

    -- Thema-spezifischer Start-/Zielbogen mit Katzenohren
    if sIdx == 2 and p.sy > horizonY + 4 and p.sy < H + 30 then
      local archH = math.max(16, math.floor(134 * p.scale))
      local yTop = math.floor(p.sy - archH)
      local lx = math.floor(p.sx - p.rw * 1.12)
      local rx = math.floor(p.sx + p.rw * 1.12)
      local postC = (trackIdx == 2) and C.woodArch or ((trackIdx == 4) and C.gold or C.pole)
      local banC  = (trackIdx == 2) and C.woodArch or (((trackIdx == 3) or (trackIdx == 5)) and C.t3Arch or ((trackIdx == 4) and C.t4Arch or C.orange))
      local rimC  = (trackIdx == 1) and C.white or C.amber
      gfx.rect(lx - 2, yTop, 5, archH, postC)
      gfx.rect(rx - 2, yTop, 5, archH, postC)
      local bh = math.max(6, math.floor(archH * 0.26))
      gfx.rect_outline(lx, yTop, rx - lx, bh, banC, rimC)
      local eh = math.max(4, math.floor(bh * 0.65))
      gfx.rect_outline(lx + 4, yTop - eh, eh + 2, eh, banC, rimC)
      gfx.rect_outline(rx - 6 - eh, yTop - eh, eh + 2, eh, banC, rimC)
      if p.rw > 45 then
        local txt = TRACKS[trackIdx].gantry
        local tw = gfx.text_width(txt, 1)
        gfx.text(math.floor(p.sx - tw * 0.5), yTop + math.floor(bh * 0.28), txt, C.white, 1)
      end
    end

    -- Sprungrampen-Leuchtpfosten seitlich der Rampe
    if sg.jumpRamp and p.sy > horizonY + 8 and p.rw > 18 then
      local rx = p.sx + sg.rampLane * p.rw
      local pw = math.max(8, math.floor(p.rw * 0.22))
      local ph = math.max(4, math.floor(18 * p.scale))
      gfx.rect(rx - pw, p.sy - ph, 4, ph, C.amber)
      gfx.rect(rx + pw - 4, p.sy - ph, 4, ph, C.amber)
    end

    -- 3D-Tunnel-Portale unterm Sofa & TV-Moebel (Strecke 5)
    if sg.tunnel > 0 and n <= 28 and (sIdx % 3 == 0) and p.sy > horizonY + 8 then
      local archH = math.max(14, math.floor(118 * p.scale))
      local yTop = math.max(horizonY, math.floor(p.sy - archH))
      local yEnd = math.min(p.clipY, math.floor(p.sy))
      local hClip = yEnd - yTop
      local lx = math.floor(p.sx - p.rw * 1.06)
      local rx = math.floor(p.sx + p.rw * 1.06)
      if hClip > 4 and lx < W and rx > 0 then
        local pw = math.max(3, math.floor(7 * p.scale))
        local beamH = math.max(5, math.floor(22 * p.scale))
        local tCol = (sg.tunnel == 1) and C.z5TunSofaBg or C.z5TunTvBg
        local rCol = (sg.tunnel == 1) and C.z5TunSofaRim or C.z5TunTvRim
        gfx.rect(lx - pw, yTop, pw, hClip, tCol)
        gfx.rect(rx, yTop, pw, hClip, tCol)
        gfx.rect_outline(lx - pw, yTop, (rx - lx) + pw * 2, beamH, tCol, rCol)
        local underH = math.max(2, math.floor(beamH * 0.28))
        gfx.rect(lx, yTop + beamH - underH, rx - lx, underH, C.shadow)
      end
    end

    -- Streckenrand-Props (bis Segment 30 fuer ruhiges Bild & 30+ FPS)
    if n <= 30 then
      if sg.propL > 0 then
        local sp = PROP_SPR[sg.propL]
        if sp then
          gfx.sprite_3d(sp, p.sx - p.rw * PROP_OFF[sg.propL], p.sy, clamp(p.scale * PROP_MULT[sg.propL], 0.06, 2.2), 0, p.clipY, false)
        end
      end
      if sg.propR > 0 then
        local sp = PROP_SPR[sg.propR]
        if sp then
          local flp = (sg.propR ~= 2 and sg.propR ~= 16 and sg.propR ~= 18 and sg.propR ~= 20)
          gfx.sprite_3d(sp, p.sx + p.rw * PROP_OFF[sg.propR], p.sy, clamp(p.scale * PROP_MULT[sg.propR], 0.06, 2.2), 0, p.clipY, flp)
        end
      end
    end

    -- Patrouillierender Robo-Feger auf Wohnzimmer-Drift
    if #vacuums > 0 and sprRoboVac then
      for _, v in ipairs(vacuums) do
        if v.seg == sIdx and p.sy > horizonY + 8 then
          local vx = math.sin(now * 1.45 + v.phase) * 0.72
          local px = p.sx + vx * p.rw
          local vSc = clamp(p.scale * 1.15, 0.08, 1.5)
          gfx.sprite_3d(sprRoboVac, px, p.sy, vSc, 0, p.clipY, math.cos(now * 1.45 + v.phase) < 0)
          if (math.floor(now * 6) % 2) == 0 and p.sy - 24 * vSc < p.clipY then
            gfx.circle(px, p.sy - math.floor(24 * vSc), math.max(2, math.floor(4 * p.scale)), C.padCyan)
          end
        end
      end
    end

    -- Item-Box-Reihen
    if sg.hasBoxes and sprBox then
      local bob = math.sin(now * 5.0 + n) * 3.0 * p.scale
      local bSc = clamp(p.scale * 0.90, 0.07, 1.4)
      for slot = 1, 3 do
        if (boxRespawn[sIdx * 10 + slot] or 0) <= now then
          gfx.sprite_3d(sprBox, p.sx + LANES[slot] * p.rw, p.sy - 6 * p.scale + bob, bSc, 0, p.clipY, false)
        end
      end
    end

    if hasTraps then
      for _, tr in ipairs(traps) do
        local tIdx = (math.floor(tr.z / SEG_LEN) % NUM_SEGS) + 1
        if tIdx == sIdx then
          local rad = math.max(2, math.floor(14 * p.scale))
          gfx.circle(p.sx + tr.x * p.rw, p.sy - rad, rad, C.kibble)
          gfx.circle(p.sx + tr.x * p.rw, p.sy - rad, math.max(1, math.floor(rad * 0.5)), C.amber)
        end
      end
    end

    if hasYarns then
      for _, y in ipairs(yarns) do
        local yIdx = (math.floor(y.z / SEG_LEN) % NUM_SEGS) + 1
        if yIdx == sIdx then
          local rad = math.max(3, math.floor(20 * p.scale))
          local cx = p.sx + y.x * p.rw
          local cy = p.sy - rad - 3 * p.scale
          gfx.circle(cx, cy, rad, C.pink)
          gfx.circle(cx, cy, math.max(1, math.floor(rad * 0.5)), C.white)
        end
      end
    end

    local rList = segByIdx[n]
    if rList then
      if #rList > 1 then
        table.sort(rList, function(ia, ib)
          local da, db = racers[ia]._dCam, racers[ib]._dCam
          if da ~= db then return da > db end
          return ia < ib
        end)
      end
      for k = 1, #rList do
        local r = racers[rList[k]]
        local dCam = r._dCam
        local fSeg = (dCam / SEG_LEN) + frac
        local nLo = math.floor(fSeg)
        local t = fSeg - nLo
        local nHi = math.min(DRAW_DIST, nLo + 1)
        local pHi = proj[nHi]
        local wx, ry, rClip
        if nLo >= DRAW_DIST then
          local pLast = proj[DRAW_DIST]
          wx, ry, rClip = pLast.wx, pLast.ry, pLast.clipY
        elseif nLo >= 1 and proj[nLo] then
          local pLo = proj[nLo]
          wx = pLo.wx + (pHi.wx - pLo.wx) * t
          ry = pLo.ry + (pHi.ry - pLo.ry) * t
          rClip = pHi.clipY
        else
          local p1 = proj[1]
          local wx0 = -camX * ROAD_HALF_W
          local z1 = math.max(1, (1 - frac) * SEG_LEN)
          local u = clamp(dCam / z1, 0, 1)
          wx = wx0 + (p1.wx - wx0) * u
          ry = camRoadY + (p1.ry - camRoadY) * u
          rClip = H
        end
        local rScale = FOV / math.max(65, dCam)
        local rSx = W * 0.5 + wx * rScale
        local rSy = horizonY + (camY - ry) * rScale
        local rRw = ROAD_HALF_W * rScale
        local kSc = clamp(rScale * KART_SCALE, 0.07, 1.8)
        local kx = rSx + r.x * rRw
        if r.isPlayer then
          local yPl = rSy - math.floor(hopZ * 0.18)
          local lean = r.steerVis * 2.0 + (drifting and driftDir * 3.0 or 0)
          lastPlX, lastPlY = kx, yPl
          drawKartWithEffects(r, kx, yPl, kSc, lean, H, now)
        else
          local lean = r.steerVis * 1.8 * kSc
          drawKartWithEffects(r, kx, rSy + 2 * rScale, kSc, lean, rClip, now)
        end
      end
    end
  end

  drawRaceHudOverlay(pl, now, lastPlX, lastPlY)
end

local function ensurePodiumSprite(drv)
  if not drv or not DRIVERS[drv] then return nil end
  if not sprPodium[drv] then
    sprPodium[drv] = gfx.load_sprite(DRIVERS[drv].podiumFile)
  end
  return sprPodium[drv] or sprDrv[drv]
end

local function drawFinish()
  gfx.gradient(14, 24, 46, 26, 44, 82)
  -- Froehliches Konfetti ueber der Zielkarte
  for _, cf in ipairs(confetti) do
    gfx.rect(math.floor(cf.x), math.floor(cf.y), cf.sz, cf.sz, cf.col)
  end

  gfx.rect_outline(116, 40, 408, 240, C.panel, C.amber)

  local pl = racers[1]
  local ttl = string.format("%d. PLATZ ERREICHT!", pl.rank)
  local tw = gfx.text_width(ttl, 2)
  gfx.text(math.floor(320 - tw / 2), 56, ttl, pl.rank <= 3 and C.amber or C.white, 2)

  local quip = getQuip(pl.drv, (pl.rank <= 3) and "win" or "lose")
  gfx.text(320 - math.floor(gfx.text_width(quip, 1) / 2), 82, quip, C.green, 1)

  local tm = TRACKS[trackIdx].name .. " · " .. fmtTime(pl.finishTime) .. " (" .. SPEED_TIERS[speedTier].short .. ")"
  gfx.text(320 - math.floor(gfx.text_width(tm, 1) / 2), 98, tm, C.padCyan, 1)

  local fp = ensurePodiumSprite(pl.drv)
  if fp then
    gfx.sprite_3d(fp, 320, 208, 1.02, 0, H, false)
  end

  gfx.rect_outline(156, 218, 150, 44, C.orange, C.amber)
  gfx.text(192, 234, "NOCHMAL", C.white, 2)
  gfx.rect_outline(334, 218, 150, 44, C.card, C.border)
  gfx.text(378, 234, "MENUE", C.white, 2)
end

local function enterPodium()
  sortGpStandingsOrder()
  ensurePodiumSprite(gpOrder[1])
  ensurePodiumSprite(gpOrder[2])
  ensurePodiumSprite(gpOrder[3])
  local plRank, plPts = 6, 0
  for rk, drv in ipairs(gpOrder) do
    if drv == selDriver then
      plRank = rk
      plPts = gpTotals[drv] or 0
      break
    end
  end
  if plPts > (gpBestPts[speedTier] or 0) then
    gpBestPts[speedTier] = plPts
    game.save_kv("gp_best_" .. speedTier, plPts)
  end
  if plRank <= 3 then
    local prevM = gpBestMedal[speedTier] or 0
    if prevM == 0 or plRank < prevM then
      gpBestMedal[speedTier] = plRank
      game.save_kv("gp_medal_" .. speedTier, plRank)
    end
  end
  state = "podium"
  spawnConfetti()
  spawnFireworks()
  sfx.stop()
  sfx.play(plRank <= 3 and "victory" or "clear")
  game.set_hud(string.format("Lola-Cup Siegerehrung · %d. Platz!", plRank))
end

local function drawGpStandings()
  gfx.gradient(14, 24, 46, 26, 44, 82)
  for _, cf in ipairs(confetti) do
    gfx.rect(math.floor(cf.x), math.floor(cf.y), cf.sz, cf.sz, cf.col)
  end

  gfx.rect_outline(76, 16, 488, 298, C.panel, C.amber)

  local ttl = string.format("RENNEN %d/6: %s", gpRaceIdx, string.upper(TRACKS[trackIdx].name))
  gfx.text(320 - math.floor(gfx.text_width(ttl, 2) / 2), 26, ttl, C.amber, 2)
  local sub = "LOLA-CUP · AKTUELLER PUNKTESTAND"
  gfx.text(320 - math.floor(gfx.text_width(sub, 1) / 2), 48, sub, C.padCyan, 1)

  for idx, drv in ipairs(gpOrder) do
    local ry = 66 + (idx - 1) * 30
    local isPl = (drv == selDriver)
    gfx.rect_outline(92, ry, 456, 26, isPl and C.cardSel or C.card, isPl and C.amber or C.border)
    local rkCol = (idx == 1) and C.gold or ((idx == 2) and C.silver or ((idx == 3) and C.bronze or C.muted))
    gfx.text(104, ry + 6, string.format("%d.", idx), rkCol, 2)
    gfx.circle(142, ry + 13, 6, DRIVERS[drv].c565)
    local nm = DRIVERS[drv].name .. (isPl and " (DU)" or "")
    gfx.text(158, ry + 9, nm, isPl and C.amber or C.white, 1)

    local gain = gpLastPts[drv] or 0
    gfx.text(348, ry + 9, string.format("+%d Pkt", gain), C.green, 1)
    local tot = gpTotals[drv] or 0
    gfx.text(448, ry + 6, string.format("%2d Pkt", tot), isPl and C.amber or C.white, 2)
  end

  local nextLbl = (gpRaceIdx < 6) and "NAECHSTES RENNEN >" or "ZUR SIEGEREHRUNG!"
  gfx.rect_outline(130, 260, 240, 42, C.orange, C.amber)
  gfx.text(130 + math.floor((240 - gfx.text_width(nextLbl, 1)) / 2), 277, nextLbl, C.white, 1)

  gfx.rect_outline(386, 260, 124, 42, C.card, C.border)
  gfx.text(386 + math.floor((124 - gfx.text_width("MENUE", 1)) / 2), 277, "MENUE", C.white, 1)
end

local function drawPodium()
  local now = game.time()
  gfx.gradient(14, 18, 56, 48, 28, 86)

  -- Funkelnde Sterne am Nachthimmel
  for i = 1, 24 do
    local sx = (i * 97 + 29) % (W - 20) + 10
    local sy = (i * 43 + 11) % 130 + 6
    if ((math.floor(now * 4) + i) % 3) ~= 0 then
      gfx.rect(sx, sy, 2, 2, (i % 2 == 0) and C.white or C.gold)
    end
  end

  -- Animiertes Feuerwerk
  for _, fw in ipairs(fireworks) do
    local ph = (now * 0.72 + fw.t) % 1.0
    local r = math.floor(ph * 32)
    if ph < 0.85 then
      for k = 0, 7 do
        local ang = k * (math.pi * 0.25)
        local px = math.floor(fw.x + math.cos(ang) * r)
        local py = math.floor(fw.y + math.sin(ang) * r)
        gfx.circle(px, py, 2, fw.col)
      end
    end
  end

  -- Fallendes Konfetti
  for _, cf in ipairs(confetti) do
    gfx.rect(math.floor(cf.x), math.floor(cf.y), cf.sz, cf.sz, cf.col)
  end

  local plRank, plPts = 6, 0
  for rk, drv in ipairs(gpOrder) do
    if drv == selDriver then plRank = rk; plPts = gpTotals[drv] or 0; break end
  end

  local banner = (plRank == 1) and "GOLD-POKAL! LOLA-CUP SIEGER!" or
                 ((plRank == 2) and "SILBER-POKAL! 2. PLATZ!" or
                 ((plRank == 3) and "BRONZE-POKAL! 3. PLATZ!" or string.format("%d. PLATZ IM LOLA-CUP!", plRank)))
  local bCol = (plRank == 1) and C.gold or ((plRank == 2) and C.silver or ((plRank == 3) and C.bronze or C.padCyan))
  gfx.rect_outline(52, 8, 536, 46, C.padDark, bCol)
  gfx.text(320 - math.floor(gfx.text_width(banner, 2) / 2), 14, banner, bCol, 2)
  local sub = string.format("Lola-Cup Siegerehrung · Du: %d / 50 Pkt (%s)", plPts, SPEED_TIERS[speedTier].short)
  gfx.text(320 - math.floor(gfx.text_width(sub, 1) / 2), 37, sub, C.white, 1)

  -- 3-Stufen-Siegertreppe (2. Platz links, 1. Platz mittig mit Pokal, 3. Platz rechts, alle von vorne!)
  local pod = {
    { rk = 2, x = 114, w = 120, y = 220, h = 50, fill = C.silverDk, rim = C.silver, lbl = "2.", kSc = 0.84 },
    { rk = 1, x = 250, w = 140, y = 198, h = 72, fill = C.goldDk,   rim = C.gold,   lbl = "1.", kSc = 0.94 },
    { rk = 3, x = 406, w = 120, y = 232, h = 38, fill = C.bronzeDk, rim = C.bronze, lbl = "3.", kSc = 0.80 },
  }
  for _, p in ipairs(pod) do
    local drv = gpOrder[p.rk]
    local kx = p.x + math.floor(p.w * 0.5)
    if p.rk == 1 and sprTrophy then
      kx = p.x + 48
      local glow = 20 + math.floor(math.sin(now * 6) * 3)
      gfx.circle(p.x + 104, p.y - 26, glow, C.amber)
      gfx.sprite_3d(sprTrophy, p.x + 104, p.y, 0.64, 0, H, false)
    end
    local bounce = (p.rk == 1) and math.abs(math.sin(now * 5.2)) * -5 or 0
    local pSp = ensurePodiumSprite(drv)
    if pSp then
      gfx.sprite_3d(pSp, kx, p.y + bounce, p.kSc, 0, H, false)
    end

    gfx.rect_outline(p.x, p.y, p.w, p.h, p.fill, p.rim)
    gfx.text(p.x + 7, p.y + 5, p.lbl, C.white, (p.rk == 3) and 1 or 2)
    if drv then
      local nm = DRIVERS[drv].name
      gfx.text(p.x + math.floor((p.w - gfx.text_width(nm, 1)) / 2), p.y + p.h - 22, nm, (drv == selDriver) and C.gold or C.white, 1)
      local pt = string.format("%d Pkt", gpTotals[drv] or 0)
      gfx.text(p.x + math.floor((p.w - gfx.text_width(pt, 1)) / 2), p.y + p.h - 11, pt, C.white, 1)
    end
  end

  -- Suesse Champion-Sprechblase ueber Platz 1
  local cDrv = gpOrder[1]
  local cTxt = cDrv and (DRIVERS[cDrv].name .. ": " .. getQuip(cDrv, "podium")) or "Schnurr-Champion!"
  local cw = gfx.text_width(cTxt, 1) + 20
  local bx = math.floor(320 - cw * 0.5)
  gfx.rect_outline(bx, 64, cw, 20, C.white, C.gold)
  gfx.rect(316, 83, 8, 4, C.gold)
  gfx.text(math.floor(320 - gfx.text_width(cTxt, 1) * 0.5), 70, cTxt, C.black, 1)

  -- Plaetze 4 bis 6 kompakt darunter
  local rest = string.format("4. %s (%d)   ·   5. %s (%d)   ·   6. %s (%d)",
    DRIVERS[gpOrder[4] or 1].name, gpTotals[gpOrder[4] or 1] or 0,
    DRIVERS[gpOrder[5] or 1].name, gpTotals[gpOrder[5] or 1] or 0,
    DRIVERS[gpOrder[6] or 1].name, gpTotals[gpOrder[6] or 1] or 0)
  gfx.text(320 - math.floor(gfx.text_width(rest, 1) / 2), 278, rest, C.muted, 1)

  gfx.rect_outline(172, 296, 140, 28, C.orange, C.amber)
  gfx.text(172 + math.floor((140 - gfx.text_width("NEUER CUP", 1)) / 2), 307, "NEUER CUP", C.white, 1)
  gfx.rect_outline(328, 296, 140, 28, C.card, C.border)
  gfx.text(328 + math.floor((140 - gfx.text_width("MENUE", 1)) / 2), 307, "MENUE", C.white, 1)
end

-- ============================================================================
-- Lua Lifecycle Callbacks
-- ============================================================================
function on_init()
  math.randomseed(12345)
  initColors()
  hasImu = imu.available()

  gameMode  = (game.load_kv("mode", 1) == 2) and "single" or "gp"
  trackIdx  = clamp(game.load_kv("track", 1), 1, #TRACKS)
  selDriver  = clamp(game.load_kv("drv", 1), 1, #DRIVERS)
  selKart    = clamp(game.load_kv("kart", 1), 1, #KARTS)
  selKartCol = clamp(game.load_kv("kcol", 2), 1, #KART_COLORS)
  speedTier  = clamp(game.load_kv("tier", 1), 1, #SPEED_TIERS)
  assistOn   = (game.load_kv("assist3", 0) ~= 0)
  imuOn      = hasImu and (game.load_kv("imu", 0) ~= 0) or false
  res3dMode  = clamp(game.load_kv("res3d", 2), 1, 3)
  for tr = 1, #TRACKS do
    for t = 1, 3 do
      bestTenths[tr][t] = game.load_kv("best_" .. tr .. "_" .. t, 0)
    end
  end
  for t = 1, 3 do
    gpBestPts[t]   = game.load_kv("gp_best_" .. t, 0)
    gpBestMedal[t] = game.load_kv("gp_medal_" .. t, 0)
  end

  for i, d in ipairs(DRIVERS) do
    sprDrv[i]      = gfx.load_sprite("sprites/drv_" .. d.id .. ".png")
    sprDrvSoft[i]  = gfx.load_sprite("sprites/drv_" .. d.id .. "_soft.png")
    sprDrvTurn[i]  = gfx.load_sprite("sprites/drv_" .. d.id .. "_turn.png")
    sprDrvDrift[i] = gfx.load_sprite("sprites/drv_" .. d.id .. "_drift.png")
  end
  for k, kr in ipairs(KARTS) do
    sprBody[k]         = gfx.load_sprite("sprites/body_" .. kr.id .. ".png")
    sprBodySoft[k]     = gfx.load_sprite("sprites/body_" .. kr.id .. "_soft.png")
    sprBodyTurn[k]     = gfx.load_sprite("sprites/body_" .. kr.id .. "_turn.png")
    sprBodyDrift[k]    = gfx.load_sprite("sprites/body_" .. kr.id .. "_drift.png")
    sprBodyLip[k]      = gfx.load_sprite("sprites/body_" .. kr.id .. "_lip.png")
    sprBodySoftLip[k]  = gfx.load_sprite("sprites/body_" .. kr.id .. "_soft_lip.png")
    sprBodyTurnLip[k]  = gfx.load_sprite("sprites/body_" .. kr.id .. "_turn_lip.png")
    sprBodyDriftLip[k] = gfx.load_sprite("sprites/body_" .. kr.id .. "_drift_lip.png")
  end
  refreshKartSlot(1, selKart, selKartCol)

  sprTree   = gfx.load_sprite("sprites/tree.png")
  sprTires  = gfx.load_sprite("sprites/tires.png")
  sprBox    = gfx.load_sprite("sprites/itembox.png")
  sprFlag   = gfx.load_sprite("sprites/flag.png")
  sprBush   = gfx.load_sprite("sprites/bush.png")
  sprTrophy = gfx.load_sprite("sprites/trophy_gold.png")

  buildTrack()
  state = "menu"
  sfx.bgm(false)
  game.set_hud("Cup oder Strecke & Fahrer waehlen")
end

function on_update(dt)
  if touchCooldown > 0 then touchCooldown = math.max(0, touchCooldown - dt) end
  local touches = input.touches()

  if state == "menu" then
    if #touches > 0 and not menuTouchDown and touchCooldown <= 0 then
      menuTouchDown = true
      touchCooldown = 0.16
      local tx, ty = touches[1].x, touches[1].y

      -- Fahrerkacheln links
      local gx0, gy0, cw, ch, gap = 12, 34, 130, 92, 6
      for i = 1, #DRIVERS do
        local r = math.floor((i - 1) / 3)
        local c = (i - 1) % 3
        local x = gx0 + c * (cw + gap)
        local y = gy0 + r * (ch + gap)
        if tx >= x and tx <= x + cw and ty >= y and ty <= y + ch then
          selDriver = i
          game.save_kv("drv", selDriver)
          sfx.play("click")
          return
        end
      end

      local px, pw = 420, 210
      -- Modus: Grand Prix / Einzelrennen
      if tx >= px + 8 and tx <= px + 102 and ty >= 14 and ty <= 40 then
        gameMode = "gp"
        game.save_kv("mode", 1)
        sfx.play("click")
        return
      elseif tx >= px + 106 and tx <= px + 200 and ty >= 14 and ty <= 40 then
        gameMode = "single"
        game.save_kv("mode", 2)
        sfx.play("click")
        return
      end

      -- 3x2 Streckenwahl im Einzelrennen (Strecken 1..6)
      if gameMode == "single" then
        for tr = 1, 6 do
          local row = math.floor((tr - 1) / 2)
          local col = (tr - 1) % 2
          local bx = px + 8 + col * 98
          local by = 44 + row * 20
          if tx >= bx and tx <= bx + 94 and ty >= by and ty <= by + 18 then
            trackIdx = tr
            game.save_kv("track", trackIdx)
            sfx.play("click")
            return
          end
        end
      end

      -- Tempostufen
      for t = 1, 3 do
        local ty0 = 115 + (t - 1) * 26
        if tx >= px + 8 and tx <= px + pw - 8 and ty >= ty0 and ty <= ty0 + 23 then
          speedTier = t
          game.save_kv("tier", speedTier)
          sfx.play("click")
          return
        end
      end

      -- Hilfe / IMU / 3D-Aufloesung
      if tx >= px + 8 and tx <= px + 102 and ty >= 193 and ty <= 213 then
        assistOn = not assistOn
        game.save_kv("assist3", assistOn and 1 or 0)
        sfx.play("click")
        return
      elseif hasImu and tx >= px + 106 and tx <= px + 200 and ty >= 193 and ty <= 213 then
        imuOn = not imuOn
        game.save_kv("imu", imuOn and 1 or 0)
        sfx.play("click")
        return
      elseif tx >= px + 8 and tx <= px + 102 and ty >= 217 and ty <= 238 then
        res3dMode = (res3dMode % 3) + 1
        game.save_kv("res3d", res3dMode)
        sfx.play("click")
        return
      elseif tx >= px + 106 and tx <= px + 200 and ty >= 217 and ty <= 238 then
        state = "garage"
        sfx.play("click")
        game.set_hud("Garage · Kart & Farbe waehlen")
        return
      end

      -- Starten
      if tx >= px + 8 and tx <= px + pw - 8 and ty >= 258 and ty <= 314 then
        sfx.play("click")
        if gameMode == "gp" then
          startGrandPrix()
        else
          gpActive = false
          startRace()
        end
        return
      end
    elseif #touches == 0 then
      menuTouchDown = false
    end

    if input.jump_pressed() or input.action_pressed() then
      if gameMode == "gp" then startGrandPrix() else gpActive = false; startRace() end
    end
    return
  end

  if state == "garage" then
    if #touches > 0 and not menuTouchDown and touchCooldown <= 0 then
      menuTouchDown = true
      touchCooldown = 0.16
      local tx, ty = touches[1].x, touches[1].y

      -- 1. Kart-Modell (2x2)
      for k = 1, #KARTS do
        local row = math.floor((k - 1) / 2)
        local colI = (k - 1) % 2
        local bx = 308 + colI * 158
        local by = 48 + row * 48
        if tx >= bx and tx <= bx + 152 and ty >= by and ty <= by + 42 then
          selKart = k
          game.save_kv("kart", selKart)
          refreshKartSlot(1, selKart, selKartCol)
          sfx.play("click")
          return
        end
      end

      -- 2. Lackfarbe (4x2)
      for cI = 1, #KART_COLORS do
        local row = math.floor((cI - 1) / 4)
        local colI = (cI - 1) % 4
        local bx = 308 + colI * 79
        local by = 180 + row * 44
        if tx >= bx and tx <= bx + 73 and ty >= by and ty <= by + 38 then
          selKartCol = cI
          game.save_kv("kcol", selKartCol)
          refreshKartSlot(1, selKart, selKartCol)
          sfx.play("click")
          return
        end
      end

      -- Zurueck / Starten
      if tx >= 12 and tx <= 288 and ty >= 284 and ty <= 322 then
        state = "menu"
        sfx.play("click")
        game.set_hud("Cup oder Strecke & Fahrer waehlen")
        return
      elseif tx >= 298 and tx <= 628 and ty >= 284 and ty <= 322 then
        sfx.play("click")
        if gameMode == "gp" then
          startGrandPrix()
        else
          gpActive = false
          startRace()
        end
        return
      end
    elseif #touches == 0 then
      menuTouchDown = false
    end

    if input.jump_pressed() or input.action_pressed() then
      if gameMode == "gp" then startGrandPrix() else gpActive = false; startRace() end
    end
    return
  end

  if state == "finish" or state == "gp_standings" or state == "podium" then
    for _, cf in ipairs(confetti) do
      cf.y = cf.y + cf.vy * dt
      cf.x = cf.x + cf.vx * dt
      if cf.y > H then cf.y = -6; cf.x = math.random(40, W - 40) end
    end
    if #touches > 0 and not menuTouchDown and touchCooldown <= 0 then
      menuTouchDown = true
      touchCooldown = 0.2
      local tx, ty = touches[1].x, touches[1].y
      if state == "finish" then
        if tx >= 156 and tx <= 306 and ty >= 218 and ty <= 262 then
          sfx.play("click"); startRace(); return
        elseif tx >= 334 and tx <= 484 and ty >= 218 and ty <= 262 then
          sfx.play("click"); state = "menu"; game.set_hud("Cup oder Strecke & Fahrer waehlen"); return
        end
      elseif state == "gp_standings" then
        if tx >= 130 and tx <= 370 and ty >= 260 and ty <= 302 then
          sfx.play("click")
          if gpRaceIdx < 6 then
            gpRaceIdx = gpRaceIdx + 1
            trackIdx = gpRaceIdx
            startRace()
          else
            enterPodium()
          end
          return
        elseif tx >= 386 and tx <= 510 and ty >= 260 and ty <= 302 then
          sfx.play("click"); gpActive = false; state = "menu"; game.set_hud("Cup oder Strecke & Fahrer waehlen"); return
        end
      else -- podium
        if tx >= 172 and tx <= 312 and ty >= 296 and ty <= 324 then
          sfx.play("click"); startGrandPrix(); return
        elseif tx >= 328 and tx <= 468 and ty >= 296 and ty <= 324 then
          sfx.play("click"); gpActive = false; state = "menu"; game.set_hud("Cup oder Strecke & Fahrer waehlen"); return
        end
      end
    elseif #touches == 0 then
      menuTouchDown = false
    end
    return
  end

  inLeft  = input.left()
  inRight = input.right()
  inBrake = input.down()
  inDrift = input.jump()
  inItem  = input.action()

  for i = 1, #touches do
    local tx, ty = touches[i].x, touches[i].y
    if hitRect(PAD_BRAKE, tx, ty) then inBrake = true
    elseif hitRect(PAD_DRIFT, tx, ty) then inDrift = true
    elseif hitRect(PAD_ITEM, tx, ty)  then inItem = true
    elseif hitRect(HIT_L, tx, ty)     then inLeft = true
    elseif hitRect(HIT_R, tx, ty)     then inRight = true
    end
  end

  if state == "countdown" then
    cdTimer = cdTimer + dt
    local step = math.floor(cdTimer / 0.9)
    if step ~= cdLast and step <= 3 then
      cdLast = step
      sfx.play(step == 3 and "go" or "countdown")
    end
    if cdTimer >= 2.95 then
      state = "race"
      raceTime = 0
      local bCol = (trackIdx == 2) and C.green or ((trackIdx == 3) and C.pink or ((trackIdx == 4) and C.gold or C.orange))
      local plDrv = (racers[1] and racers[1].drv) or selDriver
      local sTxt = (trackIdx == 1) and getQuip(plDrv, "start") or TRACKS[trackIdx].startTxt
      showBubble(sTxt, 1.8, bCol)
    end
    return
  end

  if state == "race" then
    raceTime = raceTime + dt
    updateRacePhysics(dt)

    local pl = racers[1]
    local hudS = math.floor(raceTime * 2)
    if pl and (hudS ~= lastHudTick or pl.rank ~= lastHudRank) then
      lastHudTick = hudS
      lastHudRank = pl.rank
      if gpActive then
        game.set_hud(string.format("Cup %d/6 · %s · %d. Pl · Rd %d/%d",
          gpRaceIdx, TRACKS[trackIdx].short, pl.rank, math.min(pl.lap, TOTAL_LAPS), TOTAL_LAPS))
      else
        game.set_hud(string.format("%s · %d. Pl · Rd %d/%d · %s",
          TRACKS[trackIdx].short, pl.rank, math.min(pl.lap, TOTAL_LAPS), TOTAL_LAPS, fmtTime(raceTime)))
      end
    end
  end
end

function on_draw()
  if state == "menu" then
    drawMenu()
  elseif state == "garage" then
    drawGarage()
  elseif state == "finish" then
    drawFinish()
  elseif state == "gp_standings" then
    drawGpStandings()
  elseif state == "podium" then
    drawPodium()
  elseif use3d then
    drawWorld3D()
  else
    drawWorld()
  end
end
