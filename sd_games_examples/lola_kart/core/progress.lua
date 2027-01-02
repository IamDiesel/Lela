-- Lola-Kart 3D · Langzeit-Fortschritt, Missionen, Gold-Leckerlis & Freischaltungen
-- Alle KV-Schluessel sind strikt <= 7 Zeichen (ESP32 NVS Limit).
-- Alle Bitmasken bleiben strikt in Bits 0..29 (safe signed 32-bit int).
return function(G)
  local PROG = {
    m1 = 0,       -- Bits 0..29: Strecken-Missionen T1..T10 (3 je Strecke)
    m2 = 0,       -- Bits 0..2: T11 Missionen | Bits 3..14: Karriere/Geheim-Erfolge | Bits 15..17: T12 Missionen | Bits 18..20: T13 Missionen
    t1 = 0,       -- Bits 0..29: Gold-Leckerlis T5..T14 (3 je 3D-Strecke)
    t2 = 0,       -- Bits 0..29: Gold-Leckerlis ab T15, Fortsetzung von t1
    skinMask = 0, -- Bit d-1: Fahrer d traegt sein erstes Kostuem
    skinMask2 = 0, -- ebenso sein zweites
    skinMask3 = 0, -- und sein drittes; hoechstens eines von allen
    stats = {
      rocket = 0,
      superDrift = 0,
      yarnHit = 0,
      hornHit = 0,
      stunt = 0,
      wins = 0,
    },
    fxSkin = 1,
    gliderSkin = 1,
    devUnlockAll = false,
    devForceItem = 0,
    DEV_ITEM_IDS = { "boost", "star", "yarn", "horn", "shield", "napf", "chi_wave", "book_turbo", "brick_trap", "soccer_shot", "paci_wave", "bottle_boost", "catnip_rush", "fluff_shield", "fake_box", "storm_cloud", "lasagna_turbo", "suck_vortex", "ice_trail", "snow_burst", "crab_trap", "beach_ball", "tidal_wave", "swim_ring", "lasso" },
    DEV_ITEM_NAMES = { "Zufall", "Rakete", "Stern", "Wollknäuel", "Hupe", "Schild", "Napf", "Chi-Stoß", "Zauberbuch", "Bausteine", "Fußball", "Schnuller", "Brei-Turbo", "Katzenminze", "Flausch", "Köderbox", "Gewitter", "Lasagne", "Saugwirbel", "Eisspur", "Schneeball", "Krabbe", "Wasserball", "Monsterwelle", "Flamingo", "Woll-Lasso" },
    run = {},
    toastQueue = {},
    toastTxt = "",
    toastSub = "",
    toastUntil = 0,
    toastCol = 0,
    lastUnlocks = {},
    lastMissions = {},
  }
  G.PROG = PROG

  -- Hilfsfunktionen fuer 30-Bit-Bitmasken mit exakten Lua-5.4-Integer-Operationen (LUA_32BITS-sicher!)
  local function hasBit(mask, bit)
    return (math.floor(mask or 0) & (1 << bit)) ~= 0
  end
  local function setBit(mask, bit)
    return math.floor(mask or 0) | (1 << bit)
  end
  local function clearBit(mask, bit)
    return math.floor(mask or 0) & (~(1 << bit))
  end

  -- 48 Strecken-Missionen (3 je Strecke fuer Tracks 1..16)
  PROG.MISSIONS = {
    -- T1: Pfoten-Ring (0..2)
    { tr = 1, slot = 1, title = "Saubere Pfoten",   desc = "Sieg ohne Pfuetze" },
    { tr = 1, slot = 2, title = "Blitz-Abflug",     desc = "Raketenstart + Sieg" },
    { tr = 1, slot = 3, title = "Ring-Meister",     desc = "Rundenschnitt <= 0:18.3" },
    -- T2: Garten-Rallye (3..5)
    { tr = 2, slot = 1, title = "Trocken durch",    desc = "Sieg ohne Pfuetze" },
    { tr = 2, slot = 2, title = "Garten-Rakete",    desc = "Raketenstart + Sieg" },
    { tr = 2, slot = 3, title = "Garten-Rekord",    desc = "Rundenschnitt <= 0:19.3" },
    -- T3: Wohnzimmer-Drift (6..8)
    { tr = 3, slot = 1, title = "Keine Milch!",     desc = "Sieg ohne Pfuetze" },
    { tr = 3, slot = 2, title = "Drift-Koenig",     desc = "2x Super-Drift im Rennen" },
    { tr = 3, slot = 3, title = "Vinyl-Tempo",      desc = "Rundenschnitt <= 0:19.3" },
    -- T4: Mondschein-Daecher (9..11)
    { tr = 4, slot = 1, title = "Trockenes Dach",   desc = "Sieg ohne Nachttau" },
    { tr = 4, slot = 2, title = "Nacht-Rakete",     desc = "Raketenstart + Sieg" },
    { tr = 4, slot = 3, title = "Mond-Sprint",      desc = "Rundenschnitt <= 0:18.3" },
    -- T5: Wohnzimmer-Zoomies (12..14)
    { tr = 5, slot = 1, title = "Sicherer Stand",   desc = "Rennen ohne Absturz" },
    { tr = 5, slot = 2, title = "Sofa-Akrobat",     desc = "3x Stunt-Trick im Rennen" },
    { tr = 5, slot = 3, title = "Sauger-Schreck",   desc = "Sieg ohne Sauger-Treffer" },
    -- T6: Lolas grosser Ausflug (15..17)
    { tr = 6, slot = 1, title = "Balkon-Artist",    desc = "2x Stunt-Trick im Rennen" },
    { tr = 6, slot = 2, title = "Ohne Kratzer",     desc = "Kein Wandkontakt" },
    { tr = 6, slot = 3, title = "Ausflug-Sieger",   desc = "1. Platz holen" },
    -- T7: Katzen-Supermarkt (18..20)
    { tr = 7, slot = 1, title = "Kuehlzonen-Drift", desc = "3x Drift-Turbo im Rennen" },
    { tr = 7, slot = 2, title = "Fisch-Flieger",    desc = "Stunt-Trick + Sieg" },
    { tr = 7, slot = 3, title = "Lachs-Safe",       desc = "Rennen ohne Absturz" },
    -- T8: Schnurrstueble-Weihnacht (21..23)
    { tr = 8, slot = 1, title = "Schanzen-Held",    desc = "Rennen ohne Absturz" },
    { tr = 8, slot = 2, title = "Winter-Stunt",     desc = "Stunt-Trick + Sieg" },
    { tr = 8, slot = 3, title = "Schnee-Drift",     desc = "2x Drift-Turbo im Rennen" },
    -- T9: Katzen-Grand-Prix (24..26)
    { tr = 9, slot = 1, title = "Windschatten-Ass", desc = "2x Windschatten-Boost" },
    { tr = 9, slot = 2, title = "Startschuss",   desc = "Raketenstart + Sieg" },
    { tr = 9, slot = 3, title = "Turbo-Champion",   desc = "Sieg mit Tempo Turbo" },
    -- T10: Lolas Traum (27..29)
    { tr = 10, slot = 1, title = "Wolken-Balance",  desc = "Rennen ohne Absturz" },
    { tr = 10, slot = 2, title = "Traum-Taenzer",   desc = "2x Stunt-Trick im Rennen" },
    { tr = 10, slot = 3, title = "Traum-Koenig",    desc = "Sieg mit Tempo Turbo" },
    -- T11: Tierarztpraxis (prg_m2 bits 0..2)
    { tr = 11, slot = 1, title = "Freiheit-Lauf",   desc = "Rennen ohne Absturz" },
    { tr = 11, slot = 2, title = "Napf-Ausweicher", desc = "Sieg ohne Pfuetze" },
    { tr = 11, slot = 3, title = "Praxis-Drift",    desc = "3x Drift-Turbo im Rennen" },
    -- T12: Schnurrstrand (prg_m2 bits 15..17)
    { tr = 12, slot = 1, title = "Trockene Pfoten", desc = "Rennen ohne Bad im Meer" },
    { tr = 12, slot = 2, title = "Wal-Akrobat",     desc = "2x Stunt-Trick im Rennen" },
    { tr = 12, slot = 3, title = "Strandkoenig",    desc = "Raketenstart + Sieg" },
    -- T13: Burg Schnurrstein (prg_m2 bits 18..20)
    { tr = 13, slot = 1, title = "Burgeroberer",    desc = "Sieg auf der Burg" },
    { tr = 13, slot = 2, title = "Mutprobe",        desc = "Sprung ueber den Bach geschafft" },
    { tr = 13, slot = 3, title = "Geheimer Koenig", desc = "Geheimgang gefunden + Sieg" },
    -- T14: Schnurrtempel (prg_m2 bits 21..23)
    { tr = 14, slot = 1, title = "Graetentaenzer",  desc = "Ueber den Pendelsteg geschafft" },
    { tr = 14, slot = 2, title = "Pfeilschnell",    desc = "Sieg ohne Pustepfeil-Treffer" },
    { tr = 14, slot = 3, title = "Tempelkoenig",    desc = "Sieg mit Tempo Turbo" },
    -- T15: Freibad Wasserscheu (prg_m2 bits 24..26)
    { tr = 15, slot = 1, title = "Kopfsprung",      desc = "Vom Zehner ohne Bauchplatscher" },
    { tr = 15, slot = 2, title = "Nervenkitzel",    desc = "Kamikatze ueberlebt + Sieg" },
    { tr = 15, slot = 3, title = "Kralles Liebling", desc = "Sieg ohne Rettungsring-Treffer" },
    -- T16: Miaukyo (prg_m2 bits 27..29, damit ist prg_m2 voll)
    { tr = 16, slot = 1, title = "Feinschmecker",   desc = "Lachs vom Sushi-Band + Sieg" },
    { tr = 16, slot = 2, title = "Dachkatze",       desc = "Daechersprung geschafft" },
    { tr = 16, slot = 3, title = "Hoeflich bleiben", desc = "Sieg ohne Schirmkatzen-Treffer" },
  }

  -- 12 Karriere- & Geheim-Meilensteine (prg_m2 bits 3..14)
  PROG.CAREER = {
    { id = "rk5",    bit = 3,  title = "5x Raketenstart",      stat = "rocket",     goal = 5,  reward = "Gokart & Pizzakarton" },
    { id = "rk15",   bit = 4,  title = "15x Raketenstart",     stat = "rocket",     goal = 15, reward = "Profi-Starter" },
    { id = "sd10",   bit = 5,  title = "10x Super-Drift",      stat = "superDrift", goal = 10, reward = "Saug-Jet & Regenbogen" },
    { id = "sd25",   bit = 6,  title = "25x Super-Drift",      stat = "superDrift", goal = 25, reward = "Drift-Legende" },
    { id = "yh8",    bit = 7,  title = "8 Wollknaeuel-Treffer",   stat = "yarnHit",    goal = 8,  reward = "Farbe Tiger-Orange" },
    { id = "hh5",    bit = 8,  title = "5 Miau-Hupen-Treffer",    stat = "hornHit",    goal = 5,  reward = "Kostuem Kaiser-Ente" },
    { id = "st5",    bit = 9,  title = "5x Stunt-Trick",       stat = "stunt",      goal = 5,  reward = "Super-Baby & Sterne" },
    { id = "st15",   bit = 10, title = "15x Stunt-Trick",      stat = "stunt",      goal = 15, reward = "Luft-Akrobat" },
    { id = "win10",  bit = 11, title = "10x Rennsieg",         stat = "wins",       goal = 10, reward = "Gold-Chrom & Fr.Pinguin" },
    { id = "boo",    bit = 12, title = "Buuh-Konzert!",        secret = true,       desc = "Cup ohne Katze auf dem Podium", reward = "Katzen-Protest!" },
    { id = "duckgp", bit = 13, title = "Enten-Rache!",         secret = true,       desc = "Cup-Sieg mit Entenkueken", reward = "Kostuem Kaiser-Ente" },
    { id = "dobby",  bit = 14, title = "Dobby ist frei!",      secret = true,       desc = "Sieg mit Dobby, kein Sauger-Treffer", reward = "Kostuem Gold-Socke" },
  }

  -- 36 versteckte Gold-Leckerlis (3 je 3D-Strecke fuer Tracks 5..16)
  -- segFrac: Anteil (0..1) entlang G.NUM_SEGS, x: Querlage (-0.95..0.95), yOff: Hoehe ueber Fahrbahn
  G.GOLD_TREATS = {
    [5] = {
      { segFrac = 0.20, x = -0.68, yOff = 1.1 },
      { segFrac = 0.54, x =  0.72, yOff = 1.1 },
      { segFrac = 0.84, x = -0.65, yOff = 1.1 },
    },
    [6] = {
      { segFrac = 0.22, x =  0.72, yOff = 1.2 },
      { segFrac = 0.52, x = -0.70, yOff = 1.2 },
      { segFrac = 0.80, x =  0.65, yOff = 1.2 },
    },
    [7] = {
      { segFrac = 0.24, x = -0.72, yOff = 1.2 },
      { segFrac = 0.56, x =  0.70, yOff = 1.2 },
      { segFrac = 0.82, x = -0.68, yOff = 1.2 },
    },
    [8] = {
      { segFrac = 0.20, x =  0.70, yOff = 1.2 },
      { segFrac = 0.50, x = -0.70, yOff = 1.2 },
      { segFrac = 0.78, x =  0.68, yOff = 1.2 },
    },
    [9] = {
      { segFrac = 0.22, x = -0.74, yOff = 1.2 },
      { segFrac = 0.54, x =  0.74, yOff = 1.2 },
      { segFrac = 0.84, x =  0.00, yOff = 1.4 },
    },
    [10] = {
      { segFrac = 0.25, x =  0.70, yOff = 1.2 },
      { segFrac = 0.55, x = -0.70, yOff = 1.2 },
      { segFrac = 0.82, x =  0.65, yOff = 1.2 },
    },
    [11] = {
      { segFrac = 0.22, x = -0.70, yOff = 1.2 },
      { segFrac = 0.52, x =  0.72, yOff = 1.2 },
      { segFrac = 0.82, x = -0.66, yOff = 1.2 },
    },
    [12] = {
      { segFrac = 0.12, x =  0.72, yOff = 1.2 },
      { segFrac = 0.30, x = -0.74, yOff = 1.2 },   -- dicht an der Kante vom Steg
      { segFrac = 0.93, x =  0.70, yOff = 1.2 },
    },
    [13] = {
      { segFrac = 0.13, x = -0.70, yOff = 1.2 },   -- auf der Grabenbruecke
      { segFrac = 0.36, x =  0.70, yOff = 1.2 },   -- im Schatzturm
      { segFrac = 0.90, x =  0.72, yOff = 1.2 },   -- im Weinberg
    },
    [14] = {
      { segFrac = 0.335, x = -0.70, yOff = 1.2 },  -- in der Funkelhoehle am See
      { segFrac = 0.545, x =  0.72, yOff = 1.2 },  -- in der Schatzkammer
      { segFrac = 0.925, x = -0.70, yOff = 1.2 },  -- im Wurzeltunnel
    },
    [15] = {
      { segFrac = 0.109, x = -0.72, yOff = 1.2 },  -- im Babybecken
      { segFrac = 0.391, x =  0.72, yOff = 1.2 },  -- an der Liegewiese
      { segFrac = 0.612, x = -0.72, yOff = 1.2 },  -- am Rand vom Wellenbad
    },
    [16] = {
      { segFrac = 0.205, x =  0.72, yOff = 1.2 },  -- in der Parkhausspirale
      { segFrac = 0.580, x = -0.72, yOff = 1.2 },  -- gegenueber vom Teehaus
      { segFrac = 0.800, x =  0.72, yOff = 1.2 },  -- unter den Kirschbaeumen
    },
  }

  local function missionBitPos(idx)
    if idx <= 30 then return 1, idx - 1 end
    if idx <= 33 then return 2, idx - 31 end
    return 2, idx - 34 + 15      -- hinter den Karriere-Bits 3..14
  end

  function PROG.isMissionDone(idx)
    local which, bit = missionBitPos(idx)
    return hasBit((which == 1) and PROG.m1 or PROG.m2, bit)
  end

  local function setMissionDone(idx)
    if PROG.isMissionDone(idx) then return false end
    local which, bit = missionBitPos(idx)
    if which == 1 then
      PROG.m1 = setBit(PROG.m1, bit)
      game.save_kv("prg_m1", PROG.m1)
    else
      PROG.m2 = setBit(PROG.m2, bit)
      game.save_kv("prg_m2", PROG.m2)
    end
    local ms = PROG.MISSIONS[idx]
    if ms then
      PROG.lastMissions[#PROG.lastMissions + 1] = ms.title
      PROG.pushToast("Aufgabe geschafft: " .. ms.title, ms.desc, G.C.green)
    end
    return true
  end

  function PROG.isCareerDone(bit)
    return hasBit(PROG.m2, bit)
  end

  local function setCareerDone(bit, title, reward)
    if hasBit(PROG.m2, bit) then return false end
    PROG.m2 = setBit(PROG.m2, bit)
    game.save_kv("prg_m2", PROG.m2)
    PROG.lastMissions[#PROG.lastMissions + 1] = title
    PROG.pushToast("Geschafft: " .. title, reward or "Super gefahren!", G.C.gold)
    return true
  end

  function PROG.trackMissionCount(tr)
    local done = 0
    for i, m in ipairs(PROG.MISSIONS) do
      if m.tr == tr and PROG.isMissionDone(i) then done = done + 1 end
    end
    return done
  end

  function PROG.totalMissionsDone()
    local n = 0
    for i = 1, #PROG.MISSIONS do
      if PROG.isMissionDone(i) then n = n + 1 end
    end
    return n
  end

  function PROG.totalCareerDone()
    local n = 0
    for _, c in ipairs(PROG.CAREER) do
      if PROG.isCareerDone(c.bit) then n = n + 1 end
    end
    return n
  end

  function PROG.totalProgressDone()
    return PROG.totalMissionsDone() + PROG.totalCareerDone()
  end

  function PROG.totalProgressMax()
    return #PROG.MISSIONS + #PROG.CAREER
  end

  function PROG.treatBit(tr, slot)
    if tr < 5 or tr > 16 or slot < 1 or slot > 3 then return nil end
    return (tr - 5) * 3 + (slot - 1)
  end
  local TREATS = 36

  -- Leckerli b = 0..TREATS-1: je 30 Stueck in einer Zahl, erst t1, dann t2
  local function hasTreat(b)
    if b < 30 then return hasBit(PROG.t1, b) end
    return hasBit(PROG.t2, b - 30)
  end
  local function setTreat(b)
    if b < 30 then
      PROG.t1 = setBit(PROG.t1, b)
      game.save_kv("prg_t1", PROG.t1)
    else
      PROG.t2 = setBit(PROG.t2, b - 30)
      game.save_kv("prg_t2", PROG.t2)
    end
  end

  function PROG.isTreatCollected(tr, slot)
    local b = PROG.treatBit(tr, slot)
    if b == nil then return false end
    return hasTreat(b)
  end

  function PROG.trackTreatsCount(tr)
    if tr < 5 or tr > 16 then return 0, 0 end
    local n = 0
    for s = 1, 3 do
      if PROG.isTreatCollected(tr, s) then n = n + 1 end
    end
    return n, 3
  end

  function PROG.totalTreatsCollected()
    local n = 0
    for tr = 5, 16 do
      n = n + PROG.trackTreatsCount(tr)
    end
    return n
  end

  local function hasAnyCupMedal(cupIdx)
    for t = 1, 3 do
      local _, md = G.getGpRecord(cupIdx, t)
      if md and md >= 1 and md <= 3 then return true end
    end
    return false
  end

  local function hasCupGold(cupIdx)
    for t = 1, 3 do
      local _, md = G.getGpRecord(cupIdx, t)
      if md == 1 then return true end
    end
    return false
  end

  -- Freischalt-Pruefungen (mit Dev-Override `devUnlockAll`)
  function PROG.isKartUnlocked(k)
    if PROG.devUnlockAll or (k <= 4) then return true end
    -- Kaiserwanne (10) und Moewenschreck (11) stehen allen von Anfang an offen
    if k == 5 then -- Turbo-Gokart
      return (PROG.totalMissionsDone() >= 3) or (PROG.stats.rocket >= 5)
    elseif k == 6 then -- Lachs-Wagen
      return (PROG.trackMissionCount(7) >= 1) or hasAnyCupMedal(2)
    elseif k == 7 then -- Saug-Jet
      return PROG.isMissionDone(15) or (PROG.stats.superDrift >= 10)
    elseif k == 8 then -- Kufen-Express
      return (PROG.trackMissionCount(8) >= 1) or hasAnyCupMedal(3)
    elseif k == 9 then -- Traum-Rakete
      return (PROG.trackMissionCount(10) >= 1) or hasAnyCupMedal(4) or (PROG.totalMissionsDone() >= 15)
    end
    return true
  end

  function PROG.getKartUnlockHint(k)
    local hints = {
      [5] = "3 Aufgaben oder 5 Raketenstarts",
      [6] = "1 Aufgabe im Supermarkt oder Pokal im Abenteuer-Cup",
      [7] = "Aufgabe Sauger-Schreck oder 10 Super-Drifts",
      [8] = "1 Aufgabe im Schnurrstüble oder Pokal im Traum-Cup",
      [9] = "1 Aufgabe in Lolas Traum oder 15 Aufgaben",
    }
    return hints[k] or ""
  end

  function PROG.isColorUnlocked(c)
    if PROG.devUnlockAll or (c <= 8) then return true end
    if c == 9  then return PROG.totalMissionsDone() >= 5 end
    if c == 10 then return (PROG.trackMissionCount(8) >= 1) or (PROG.totalTreatsCollected() >= 3) end
    if c == 11 then return PROG.stats.yarnHit >= 8 end
    if c == 12 then return PROG.totalMissionsDone() >= 10 end
    if c == 13 then return (PROG.stats.wins >= 10) or (PROG.totalMissionsDone() >= 18) end
    if c == 14 then return (PROG.totalTreatsCollected() >= 15) or hasCupGold(4) end
    return true
  end

  function PROG.getColorUnlockHint(c)
    local hints = {
      [9]  = "5 Aufgaben",
      [10] = "3 Leckerlis oder 1 Aufgabe im Schnurrstüble",
      [11] = "8 Treffer mit dem Wollknäuel",
      [12] = "10 Aufgaben",
      [13] = "10 Siege oder 18 Aufgaben",
      [14] = "15 Leckerlis oder Gold im Cup mit allen Strecken",
    }
    return hints[c] or ""
  end

  function PROG.isEffectUnlocked(e)
    if PROG.devUnlockAll or (e <= 1) then return true end
    if e == 2 then return PROG.stats.stunt >= 5 end
    if e == 3 then return PROG.trackMissionCount(8) >= 1 end
    if e == 4 then return PROG.stats.superDrift >= 10 end
    if e == 5 then return PROG.totalTreatsCollected() >= 6 end
    return true
  end

  function PROG.getEffectUnlockHint(e)
    local hints = {
      [2] = "5 Stunt-Tricks",
      [3] = "1 Aufgabe im Schnurrstüble",
      [4] = "10 Super-Drifts",
      [5] = "6 Leckerlis",
    }
    return hints[e] or ""
  end

  function PROG.isGliderUnlocked(g)
    if PROG.devUnlockAll or (g <= 1) then return true end
    if g == 2 then return (PROG.trackMissionCount(10) >= 1) or (PROG.totalTreatsCollected() >= 3) end
    if g == 3 then return PROG.trackMissionCount(8) >= 1 end
    if g == 4 then return PROG.stats.rocket >= 5 end
    if g == 5 then return (PROG.totalTreatsCollected() >= 12) or (PROG.totalMissionsDone() >= 20) end
    return true
  end

  function PROG.getGliderUnlockHint(g)
    local hints = {
      [2] = "3 Leckerlis oder 1 Aufgabe in Lolas Traum",
      [3] = "1 Aufgabe im Schnurrstüble",
      [4] = "5 Raketenstarts",
      [5] = "12 Leckerlis oder 20 Aufgaben",
    }
    return hints[g] or ""
  end

  -- Freischaltung der Kostueme: SKIN_RULES[Fahrer][Kostuem] = { Bedingung, Hinweis }
  local SKIN_RULES = {
    { { function() return PROG.totalTreatsCollected() >= 3 or PROG.trackMissionCount(10) >= 1 end, "3 Leckerlis oder 1 Aufgabe in Lolas Traum" },
      { function() return PROG.totalMissionsDone() >= 9 or PROG.totalTreatsCollected() >= 5 end, "9 Aufgaben oder 5 Leckerlis" } },
    { { function() return PROG.totalMissionsDone() >= 5 end, "5 Aufgaben" },
      { function() return PROG.totalMissionsDone() >= 9 or PROG.totalTreatsCollected() >= 5 end, "9 Aufgaben oder 5 Leckerlis" } },
    { { function() return PROG.trackMissionCount(9) >= 1 or PROG.stats.yarnHit >= 8 end, "8 Wollknäuel-Treffer oder 1 Aufgabe im Katzen-GP" },
      { function() return PROG.stats.hornHit >= 8 or PROG.totalMissionsDone() >= 7 end, "8 Hupen-Treffer oder 7 Aufgaben" } },
    { { function() return PROG.isCareerDone(13) or PROG.stats.hornHit >= 5 end, "Cup-Sieg mit der Ente oder 5 Hupen-Treffer" },
      { function() return PROG.trackMissionCount(12) >= 1 or PROG.stats.rocket >= 8 end, "8 Raketenstarts oder 1 Aufgabe am Schnurrstrand" },
      { function() return PROG.stats.yarnHit >= 8 or PROG.totalMissionsDone() >= 7 end, "8 Wollknäuel-Treffer oder 7 Aufgaben" } },
    { { function() return PROG.trackMissionCount(7) >= 1 or PROG.totalTreatsCollected() >= 6 end, "6 Leckerlis oder 1 Aufgabe im Supermarkt" },
      { function() return PROG.stats.wins >= 5 or PROG.totalTreatsCollected() >= 10 end, "5 Siege oder 10 Leckerlis" } },
    { { function() return PROG.stats.stunt >= 5 end, "5 Stunt-Tricks" },
      { function() return PROG.stats.stunt >= 10 or PROG.totalTreatsCollected() >= 8 end, "10 Stunt-Tricks oder 8 Leckerlis" } },
    { { function() return PROG.isCareerDone(14) or PROG.trackMissionCount(5) >= 1 end, "Sieg mit Dobby oder 1 Aufgabe bei den Zoomies" },
      { function() return PROG.stats.superDrift >= 15 or PROG.trackMissionCount(5) >= 2 end, "15 Super-Drifts oder 2 Aufgaben bei den Zoomies" } },
    { { function() return PROG.stats.superDrift >= 10 or PROG.stats.rocket >= 5 end, "10 Super-Drifts oder 5 Raketenstarts" },
      { function() return PROG.trackMissionCount(12) >= 2 or PROG.stats.rocket >= 10 end, "10 Raketenstarts oder 2 Aufgaben am Schnurrstrand" } },
    { { function() return PROG.stats.wins >= 10 or PROG.totalMissionsDone() >= 8 end, "10 Siege oder 8 Aufgaben" },
      { function() return PROG.stats.hornHit >= 8 or PROG.stats.wins >= 6 end, "6 Siege oder 8 Hupen-Treffer" } },
    { { function() return PROG.totalMissionsDone() >= 4 or PROG.totalTreatsCollected() >= 3 end, "4 Aufgaben oder 3 Leckerlis" },
      { function() return PROG.trackMissionCount(10) >= 2 or PROG.totalTreatsCollected() >= 8 end, "8 Leckerlis oder 2 Aufgaben in Lolas Traum" } },
    { { function() return PROG.stats.stunt >= 5 or PROG.stats.wins >= 5 end, "5 Stunt-Tricks oder 5 Siege" },
      { function() return PROG.trackMissionCount(13) >= 1 or PROG.stats.wins >= 8 end, "8 Siege oder 1 Aufgabe auf Burg Schnurrstein" } },
    { { function() return PROG.totalMissionsDone() >= 3 or PROG.stats.superDrift >= 5 end, "3 Aufgaben oder 5 Super-Drifts" } },
    { { function() return PROG.totalMissionsDone() >= 6 or PROG.totalTreatsCollected() >= 4 end, "6 Aufgaben oder 4 Leckerlis" } },
    { { function() return PROG.stats.wins >= 3 or PROG.trackMissionCount(9) >= 1 end, "3 Siege oder 1 Aufgabe im Katzen-GP" } },
  }

  --- Hat Fahrer d sein n-tes Kostuem schon verdient?
  function PROG.isDriverSkinUnlocked(d, n)
    if not (G.DRIVERS[d] and G.DRIVERS[d].skins[n]) then return false end
    if PROG.devUnlockAll then return true end
    local rule = SKIN_RULES[d] and SKIN_RULES[d][n]
    return rule ~= nil and rule[1]()
  end

  --- Name und Bedingung des naechsten Kostuems, das noch fehlt. nil, wenn der Schrank voll ist.
  function PROG.nextDriverSkin(d)
    for n, name in ipairs(G.DRIVERS[d].skins) do
      if not PROG.isDriverSkinUnlocked(d, n) then return name, SKIN_RULES[d][n][2] end
    end
  end

  --- Getragenes Kostuem: false = Original, sonst die Nummer in G.DRIVERS[d].skins
  function PROG.driverSkin(d)
    for n, mask in ipairs({ PROG.skinMask, PROG.skinMask2, PROG.skinMask3 }) do
      if hasBit(mask, d - 1) and PROG.isDriverSkinUnlocked(d, n) then return n end
    end
    return false
  end

  local function wearSkin(d, n)
    local bit = d - 1
    PROG.skinMask  = n == 1 and setBit(PROG.skinMask, bit) or clearBit(PROG.skinMask, bit)
    PROG.skinMask2 = n == 2 and setBit(PROG.skinMask2, bit) or clearBit(PROG.skinMask2, bit)
    PROG.skinMask3 = n == 3 and setBit(PROG.skinMask3, bit) or clearBit(PROG.skinMask3, bit)
    game.save_kv("prg_sk", PROG.skinMask)
    game.save_kv("prg_sk2", PROG.skinMask2)
    game.save_kv("prg_sk3", PROG.skinMask3)
  end

  --- Schaltet Original und freie Kostueme durch. false, wenn es nichts zu wechseln gibt.
  function PROG.cycleDriverSkin(d, dir)
    local count = #G.DRIVERS[d].skins + 1
    local cur = PROG.driverSkin(d) or 0
    for step = 1, count - 1 do
      local n = (cur + step * (dir or 1)) % count
      if n == 0 or PROG.isDriverSkinUnlocked(d, n) then
        if n == cur then return false end
        wearSkin(d, n)
        return true
      end
    end
    return false
  end

  function PROG.cycleEffectSkin(dir)
    local n = (G.EFFECT_SKINS and #G.EFFECT_SKINS) or 5
    local cur = G.clamp(PROG.fxSkin or 1, 1, n)
    for _ = 1, n do
      cur = ((cur - 1 + (dir or 1)) % n) + 1
      if PROG.isEffectUnlocked(cur) then break end
    end
    PROG.fxSkin = cur
    game.save_kv("prg_fx", cur)
    return cur
  end

  function PROG.cycleGliderSkin(dir)
    local n = (G.GLIDER_SKINS and #G.GLIDER_SKINS) or 5
    local cur = G.clamp(PROG.gliderSkin or 1, 1, n)
    for _ = 1, n do
      cur = ((cur - 1 + (dir or 1)) % n) + 1
      if PROG.isGliderUnlocked(cur) then break end
    end
    PROG.gliderSkin = cur
    game.save_kv("prg_gl", cur)
    return cur
  end

  -- Snapshot aller aktuell freigeschalteten Belohnungen fuer Delta-Toasts
  local function snapshotUnlocks()
    local s = { k = {}, c = {}, e = {}, g = {}, d = {}, m = {} }
    for _, key in ipairs(G.MODS.KEYS) do
      s.m[key] = {}
      for i = 1, #G.MODS.LIST[key] do s.m[key][i] = G.MODS.isUnlocked(key, i) end
    end
    for k = 5, (G.KARTS and #G.KARTS or 9) do s.k[k] = PROG.isKartUnlocked(k) end
    for c = 9, (G.KART_COLORS and #G.KART_COLORS or 14) do s.c[c] = PROG.isColorUnlocked(c) end
    for e = 2, (G.EFFECT_SKINS and #G.EFFECT_SKINS or 5) do s.e[e] = PROG.isEffectUnlocked(e) end
    for g = 2, (G.GLIDER_SKINS and #G.GLIDER_SKINS or 5) do s.g[g] = PROG.isGliderUnlocked(g) end
    for d, drv in ipairs(G.DRIVERS) do
      s.d[d] = {}
      for n = 1, #drv.skins do s.d[d][n] = PROG.isDriverSkinUnlocked(d, n) end
    end
    return s
  end

  local function announceNewUnlocks(before)
    if PROG.devUnlockAll or not before then return end
    for k = 5, (G.KARTS and #G.KARTS or 9) do
      if (not before.k[k]) and PROG.isKartUnlocked(k) then
        local nm = G.KARTS[k] and G.KARTS[k].name or ("Kart #" .. k)
        PROG.lastUnlocks[#PROG.lastUnlocks + 1] = "Kart: " .. nm
        PROG.pushToast("Neues Kart: " .. nm, "Steht jetzt in der Garage", G.C.amber)
      end
    end
    for c = 9, (G.KART_COLORS and #G.KART_COLORS or 14) do
      if (not before.c[c]) and PROG.isColorUnlocked(c) then
        local nm = G.KART_COLORS[c] and G.KART_COLORS[c].name or ("Lack #" .. c)
        PROG.lastUnlocks[#PROG.lastUnlocks + 1] = "Farbe: " .. nm
        PROG.pushToast("Neue Farbe: " .. nm, "Steht jetzt in der Garage", G.C.padCyan)
      end
    end
    for e = 2, (G.EFFECT_SKINS and #G.EFFECT_SKINS or 5) do
      if (not before.e[e]) and PROG.isEffectUnlocked(e) then
        local nm = G.EFFECT_SKINS[e] and G.EFFECT_SKINS[e].name or ("Effekt #" .. e)
        PROG.lastUnlocks[#PROG.lastUnlocks + 1] = "Turbo: " .. nm
        PROG.pushToast("Neuer Turbo: " .. nm, "Ab sofort dabei", G.C.pink)
      end
    end
    for g = 2, (G.GLIDER_SKINS and #G.GLIDER_SKINS or 5) do
      if (not before.g[g]) and PROG.isGliderUnlocked(g) then
        local nm = G.GLIDER_SKINS[g] and G.GLIDER_SKINS[g].name or ("Gleiter #" .. g)
        PROG.lastUnlocks[#PROG.lastUnlocks + 1] = "Schirm: " .. nm
        PROG.pushToast("Neuer Schirm: " .. nm, "Steht jetzt in der Garage", G.C.gold)
      end
    end
    for _, key in ipairs(G.MODS.KEYS) do
      for i, part in ipairs(G.MODS.LIST[key]) do
        if (not before.m[key][i]) and G.MODS.isUnlocked(key, i) then
          PROG.lastUnlocks[#PROG.lastUnlocks + 1] = "Teil: " .. part.name
          PROG.pushToast("Neues Teil: " .. part.name, "Garage, Kart, Mods", G.C.green)
        end
      end
    end
    for d, drv in ipairs(G.DRIVERS) do
      for n, skin in ipairs(drv.skins) do
        if (not before.d[d][n]) and PROG.isDriverSkinUnlocked(d, n) then
          PROG.lastUnlocks[#PROG.lastUnlocks + 1] = drv.name .. " (" .. skin .. ")"
          PROG.pushToast("Neues Kostüm: " .. skin, "Für " .. drv.name .. ", bei der Fahrerwahl", G.C.amber)
        end
      end
    end
  end

  function PROG.pushToast(title, sub, col)
    PROG.toastQueue[#PROG.toastQueue + 1] = {
      title = title or "",
      sub = sub or "",
      col = col or G.C.amber,
    }
  end

  function PROG.tickToast(now)
    if now < (PROG.toastUntil or 0) then return end
    if #PROG.toastQueue > 0 then
      local nxt = table.remove(PROG.toastQueue, 1)
      PROG.toastTxt = nxt.title
      PROG.toastSub = nxt.sub
      PROG.toastCol = nxt.col
      PROG.toastUntil = now + 3.0
    end
  end

  function PROG.load()
    PROG.m1         = game.load_kv("prg_m1", 0)
    -- Auto-Heilung fuer aeltere Saves, bei denen (2^30)-1 in 32-Bit-Float auf 0x40000000 gerundet wurde
    if PROG.m1 == 0x40000000 then
      PROG.m1 = 0x3FFFFFFF
      game.save_kv("prg_m1", PROG.m1)
    end
    PROG.m2         = game.load_kv("prg_m2", 0)
    PROG.t1         = game.load_kv("prg_t1", 0)
    PROG.t2         = game.load_kv("prg_t2", 0)
    PROG.skinMask   = game.load_kv("prg_sk", 0)
    PROG.skinMask2  = game.load_kv("prg_sk2", 0)
    PROG.skinMask3  = game.load_kv("prg_sk3", 0)
    PROG.fxSkin     = G.clamp(game.load_kv("prg_fx", 1), 1, (G.EFFECT_SKINS and #G.EFFECT_SKINS) or 5)
    PROG.gliderSkin = G.clamp(game.load_kv("prg_gl", 1), 1, (G.GLIDER_SKINS and #G.GLIDER_SKINS) or 5)
    PROG.stats.rocket     = game.load_kv("prg_s1", 0)
    PROG.stats.superDrift = game.load_kv("prg_s2", 0)
    PROG.stats.yarnHit    = game.load_kv("prg_s3", 0)
    PROG.stats.hornHit    = game.load_kv("prg_s4", 0)
    PROG.stats.stunt      = game.load_kv("prg_s5", 0)
    PROG.stats.wins       = game.load_kv("prg_s6", 0)
    -- Ausgewaehlte gesperrte Items auf Standard zuruecksetzen (falls nicht Dev-Override)
    G.GARAGE.load()
    G.MODS.load()
    G.TUNE.load()
    if not PROG.isEffectUnlocked(PROG.fxSkin) then PROG.fxSkin = 1 end
    if not PROG.isGliderUnlocked(PROG.gliderSkin) then PROG.gliderSkin = 1 end
  end

  function PROG.unlockAllPermanent()
    -- Bits 0..29 fuer T1..T10 (30 Missionen), Bits 0..17 fuer T11 (0..2), Karriere/Geheim (3..14) T12 (15..17), T13 (18..20), T14 (21..23), T15 (24..26) und T16 (27..29),
    -- t1 Bits 0..29 und t2 Bits 0..5 fuer 36 Gold-Leckerlis
    PROG.m1 = 0x3FFFFFFF -- Bits 0..29 (1073741823, exakt in 32-Bit-Integer!)
    PROG.m2 = 0x3FFFFFFF  -- Bits 0..29
    PROG.t1 = 0x3FFFFFFF -- Bits 0..29 (1073741823)
    PROG.t2 = 0x3F       -- Bits 0..5
    PROG.stats.rocket     = math.max(PROG.stats.rocket or 0, 15)
    PROG.stats.superDrift = math.max(PROG.stats.superDrift or 0, 25)
    PROG.stats.yarnHit    = math.max(PROG.stats.yarnHit or 0, 8)
    PROG.stats.hornHit    = math.max(PROG.stats.hornHit or 0, 5)
    PROG.stats.stunt      = math.max(PROG.stats.stunt or 0, 15)
    PROG.stats.wins       = math.max(PROG.stats.wins or 0, 10)
    game.save_kv("prg_m1", PROG.m1)
    game.save_kv("prg_m2", PROG.m2)
    game.save_kv("prg_t1", PROG.t1)
    game.save_kv("prg_t2", PROG.t2)
    game.save_kv("prg_s1", PROG.stats.rocket)
    game.save_kv("prg_s2", PROG.stats.superDrift)
    game.save_kv("prg_s3", PROG.stats.yarnHit)
    game.save_kv("prg_s4", PROG.stats.hornHit)
    game.save_kv("prg_s5", PROG.stats.stunt)
    game.save_kv("prg_s6", PROG.stats.wins)
    PROG.pushToast("Alles freigeschaltet!", "48 Aufgaben  ·  36 Leckerlis  ·  12 Erfolge", G.C.gold)
    if G.prepareMenuSprites then G.prepareMenuSprites() end
  end

  function PROG.grantStepProgress()
    local before = snapshotUnlocks()
    local addedM = 0
    for idx = 1, #PROG.MISSIONS do
      if not PROG.isMissionDone(idx) then
        setMissionDone(idx)
        addedM = addedM + 1
        if addedM >= 5 then break end
      end
    end
    local addedT = 0
    for b = 0, TREATS - 1 do
      if not hasTreat(b) then
        setTreat(b)
        addedT = addedT + 1
        if addedT >= 3 then break end
      end
    end
    PROG.pushToast(string.format("%d Aufgaben und %d Leckerlis geschenkt", addedM, addedT),
                   string.format("Gesamt: %d/48 Miss. · %d/36 Leckerlis", PROG.totalMissionsDone(), PROG.totalTreatsCollected()),
                   G.C.green)
    announceNewUnlocks(before)
  end

  function PROG.resetAll()
    PROG.m1 = 0; PROG.m2 = 0; PROG.t1 = 0; PROG.t2 = 0; PROG.skinMask = 0; PROG.skinMask2 = 0; PROG.skinMask3 = 0
    PROG.fxSkin = 1; PROG.gliderSkin = 1
    PROG.devUnlockAll = false
    PROG.devForceItem = 0
    PROG.stats = { rocket = 0, superDrift = 0, yarnHit = 0, hornHit = 0, stunt = 0, wins = 0 }
    game.save_kv("prg_m1", 0); game.save_kv("prg_m2", 0); game.save_kv("prg_t1", 0); game.save_kv("prg_t2", 0)
    game.save_kv("prg_sk", 0); game.save_kv("prg_sk2", 0); game.save_kv("prg_sk3", 0); game.save_kv("prg_fx", 1); game.save_kv("prg_gl", 1)
    game.save_kv("prg_s1", 0); game.save_kv("prg_s2", 0); game.save_kv("prg_s3", 0)
    game.save_kv("prg_s4", 0); game.save_kv("prg_s5", 0); game.save_kv("prg_s6", 0)
    G.MODS.reset()
    G.GARAGE.sync()
    if G.prepareMenuSprites then G.prepareMenuSprites() end
    PROG.pushToast("Fortschritt gelöscht", "Alles beginnt von vorn", G.C.orange)
  end

  function PROG.onRaceStart()
    PROG.lastUnlocks = {}
    PROG.lastMissions = {}
    PROG.run = {
      fell = false,
      vacHit = false,
      wallHit = false,
      puddleHit = false,
      rocketStart = false,
      drifts = 0,
      superDrifts = 0,
      stunts = 0,
      draftPasses = 0,
      yarnHits = 0,
      hornHits = 0,
    }
  end

  local function incStat(field, kvKey, checks)
    local before = snapshotUnlocks()
    PROG.stats[field] = (PROG.stats[field] or 0) + 1
    game.save_kv(kvKey, PROG.stats[field])
    local val = PROG.stats[field]
    for _, ch in ipairs(checks or {}) do
      if val >= ch[1] then setCareerDone(ch[2], ch[3], ch[4]) end
    end
    announceNewUnlocks(before)
  end

  function PROG.onRocketStart()
    PROG.run.rocketStart = true
    incStat("rocket", "prg_s1", {
      { 5,  3, "5x Raketenstart",  "Gokart & Pizzakarton!" },
      { 15, 4, "15x Raketenstart", "Profi-Starter!" },
    })
  end

  function PROG.onDriftBoost(isSuper)
    PROG.run.drifts = (PROG.run.drifts or 0) + 1
    if isSuper then
      PROG.run.superDrifts = (PROG.run.superDrifts or 0) + 1
      incStat("superDrift", "prg_s2", {
        { 10, 5, "10x Super-Drift", "Saug-Jet & Regenbogen!" },
        { 25, 6, "25x Super-Drift", "Drift-Legende!" },
      })
    end
  end

  function PROG.onStuntTrick()
    PROG.run.stunts = (PROG.run.stunts or 0) + 1
    incStat("stunt", "prg_s5", {
      { 5,  9,  "5x Stunt-Trick",  "Super-Baby & Sterne!" },
      { 15, 10, "15x Stunt-Trick", "Luft-Akrobat!" },
    })
  end

  function PROG.onYarnHit()
    PROG.run.yarnHits = (PROG.run.yarnHits or 0) + 1
    incStat("yarnHit", "prg_s3", {
      { 8, 7, "8 Wollknaeuel-Treffer", "Farbe Tiger-Orange!" },
    })
  end

  function PROG.onHornHit()
    PROG.run.hornHits = (PROG.run.hornHits or 0) + 1
    incStat("hornHit", "prg_s4", {
      { 5, 8, "5 Miau-Hupen-Treffer", "Kostuem Kaiser-Ente!" },
    })
  end

  function PROG.onDraftPass()   PROG.run.draftPasses = (PROG.run.draftPasses or 0) + 1 end
  function PROG.onFall()        PROG.run.fell = true end
  function PROG.onVacHit()      PROG.run.vacHit = true end
  function PROG.onWallHit()     PROG.run.wallHit = true end
  function PROG.onPuddleHit()   PROG.run.puddleHit = true end

  function PROG.onCollectTreat(tr, slot)
    local b = PROG.treatBit(tr, slot)
    if b == nil or hasTreat(b) then return false end
    local before = snapshotUnlocks()
    setTreat(b)
    local c, mx = PROG.trackTreatsCount(tr)
    local tot = PROG.totalTreatsCollected()
    if sfx and sfx.play then sfx.play("victory") end
    PROG.pushToast(string.format("Leckerli %d von %d!", c, mx), string.format("Insgesamt %d von 36", tot), G.C.gold)
    announceNewUnlocks(before)
    return true
  end

  function PROG.onRaceFinish(pl)
    if not pl then return end
    local before = snapshotUnlocks()
    local r = PROG.run or {}
    local tr = G.trackIdx
    local won = (pl.rank == 1)
    -- Zeit-Missionen sind fuer 3 Runden formuliert: auf den Rundenschnitt umgerechnet pruefen
    local ft = pl.finishTime and G.lapAvg(pl.finishTime) * 3 or 9999
    local tier = G.speedTier or 1

    if won then
      PROG.stats.wins = (PROG.stats.wins or 0) + 1
      game.save_kv("prg_s6", PROG.stats.wins)
      if PROG.stats.wins >= 10 then
        setCareerDone(11, "10x Rennsieg", "Gold-Chrom & Fr.Pinguin!")
      end
      local drv = G.DRIVERS[pl.drv]
      if drv and drv.id == "dobby" and not r.vacHit then
        setCareerDone(14, "Dobby ist frei!", "Kostuem Gold-Socke!")
      end
    end

    -- Strecken-Missionen pruefen
    if tr == 1 then
      if won and not r.puddleHit then setMissionDone(1) end
      if won and r.rocketStart then setMissionDone(2) end
      if ft <= 55.0 then setMissionDone(3) end
    elseif tr == 2 then
      if won and not r.puddleHit then setMissionDone(4) end
      if won and r.rocketStart then setMissionDone(5) end
      if ft <= 58.0 then setMissionDone(6) end
    elseif tr == 3 then
      if won and not r.puddleHit then setMissionDone(7) end
      if (r.superDrifts or 0) >= 2 then setMissionDone(8) end
      if ft <= 58.0 then setMissionDone(9) end
    elseif tr == 4 then
      if won and not r.puddleHit then setMissionDone(10) end
      if won and r.rocketStart then setMissionDone(11) end
      if ft <= 55.0 then setMissionDone(12) end
    elseif tr == 5 then
      if not r.fell then setMissionDone(13) end
      if (r.stunts or 0) >= 3 then setMissionDone(14) end
      if won and not r.vacHit then setMissionDone(15) end
    elseif tr == 6 then
      if (r.stunts or 0) >= 2 then setMissionDone(16) end
      if not r.wallHit then setMissionDone(17) end
      if won then setMissionDone(18) end
    elseif tr == 7 then
      if (r.drifts or 0) >= 3 then setMissionDone(19) end
      if won and (r.stunts or 0) >= 1 then setMissionDone(20) end
      if not r.fell then setMissionDone(21) end
    elseif tr == 8 then
      if not r.fell then setMissionDone(22) end
      if won and (r.stunts or 0) >= 1 then setMissionDone(23) end
      if (r.drifts or 0) >= 2 then setMissionDone(24) end
    elseif tr == 9 then
      if (r.draftPasses or 0) >= 2 then setMissionDone(25) end
      if won and r.rocketStart then setMissionDone(26) end
      if won and tier == 3 then setMissionDone(27) end
    elseif tr == 10 then
      if not r.fell then setMissionDone(28) end
      if (r.stunts or 0) >= 2 then setMissionDone(29) end
      if won and tier == 3 then setMissionDone(30) end
    elseif tr == 11 then
      if not r.fell then setMissionDone(31) end
      if won and not r.puddleHit then setMissionDone(32) end
      if (r.drifts or 0) >= 3 then setMissionDone(33) end
    elseif tr == 12 then
      if not r.fell then setMissionDone(34) end
      if (r.stunts or 0) >= 2 then setMissionDone(35) end
      if won and r.rocketStart then setMissionDone(36) end
    elseif tr == 13 then
      if won then setMissionDone(37) end
      if r.brook then setMissionDone(38) end
      if won and r.secret then setMissionDone(39) end
    elseif tr == 14 then
      if r.steg then setMissionDone(40) end
      if won and not r.dartHit then setMissionDone(41) end
      if won and tier == 3 then setMissionDone(42) end
    elseif tr == 15 then
      if r.diveClean then setMissionDone(43) end
      if won and r.kamikatze then setMissionDone(44) end
      if won and not r.ringHit then setMissionDone(45) end
    elseif tr == 16 then
      if won and r.lachs then setMissionDone(46) end
      if r.dach then setMissionDone(47) end
      if won and not r.schirmHit then setMissionDone(48) end
    end

    announceNewUnlocks(before)
  end

  function PROG.onGpPodium(orderList, isDevPreview)
    if isDevPreview or not orderList then return end
    local before = snapshotUnlocks()
    local catOnPodium = false
    for rk = 1, 3 do
      if G.isCatDriver(orderList[rk]) then catOnPodium = true end
    end
    if not catOnPodium then
      setCareerDone(12, "Buuh-Konzert!", "Katzen protestieren!")
    end
    local winDrv = orderList[1]
    if winDrv and G.DRIVERS[winDrv] and G.DRIVERS[winDrv].id == "duck" and winDrv == G.selDriver then
      setCareerDone(13, "Enten-Rache!", "Kostuem Kaiser-Ente!")
    end
    announceNewUnlocks(before)
  end
end
