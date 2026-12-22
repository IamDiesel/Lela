-- Lola-Kart 3D · Langzeit-Fortschritt, Missionen, Gold-Leckerlis & Freischaltungen
-- Alle KV-Schluessel sind strikt <= 7 Zeichen (ESP32 NVS Limit).
-- Alle Bitmasken bleiben strikt in Bits 0..29 (safe signed 32-bit int).
return function(G)
  local PROG = {
    m1 = 0,       -- Bits 0..29: Strecken-Missionen T1..T10 (3 je Strecke)
    m2 = 0,       -- Bits 0..2: T11 Missionen | Bits 3..14: Karriere/Geheim-Erfolge
    t1 = 0,       -- Bits 0..20: Gold-Leckerlis T5..T11 (3 je 3D-Strecke)
    skinMask = 0, -- Bits 0..8: aktive Fahrer-Kostueme (1..9)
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
    DEV_ITEM_IDS = { "boost", "star", "yarn", "horn", "shield", "napf", "chi_wave", "book_turbo", "brick_trap", "soccer_shot", "paci_wave", "bottle_boost" },
    DEV_ITEM_NAMES = { "ZUFALL", "BOOST", "STERN", "KNAEUEL", "HUPE", "SCHILD", "NAPF", "CHI-STOSS", "ZAUBERBUCH", "BAUSTEINE", "FUSSBALL", "SCHNULLER", "FLAESCHCH." },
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

  -- 33 Strecken-Missionen (3 je Strecke fuer Tracks 1..11)
  PROG.MISSIONS = {
    -- T1: Pfoten-Ring (0..2)
    { tr = 1, slot = 1, title = "Saubere Pfoten",   desc = "Sieg ohne Pfuetze" },
    { tr = 1, slot = 2, title = "Blitz-Abflug",     desc = "Raketenstart + Sieg" },
    { tr = 1, slot = 3, title = "Ring-Meister",     desc = "Zielzeit <= 0:55.0" },
    -- T2: Garten-Rallye (3..5)
    { tr = 2, slot = 1, title = "Trocken durch",    desc = "Sieg ohne Pfuetze" },
    { tr = 2, slot = 2, title = "Garten-Rakete",    desc = "Raketenstart + Sieg" },
    { tr = 2, slot = 3, title = "Garten-Rekord",    desc = "Zielzeit <= 0:58.0" },
    -- T3: Wohnzimmer-Drift (6..8)
    { tr = 3, slot = 1, title = "Keine Milch!",     desc = "Sieg ohne Pfuetze" },
    { tr = 3, slot = 2, title = "Drift-Koenig",     desc = "2x Super-Drift im Lauf" },
    { tr = 3, slot = 3, title = "Vinyl-Tempo",      desc = "Zielzeit <= 0:58.0" },
    -- T4: Mondschein-Daecher (9..11)
    { tr = 4, slot = 1, title = "Trockenes Dach",   desc = "Sieg ohne Nachttau" },
    { tr = 4, slot = 2, title = "Nacht-Rakete",     desc = "Raketenstart + Sieg" },
    { tr = 4, slot = 3, title = "Mond-Sprint",      desc = "Zielzeit <= 0:55.0" },
    -- T5: Wohnzimmer-Zoomies (12..14)
    { tr = 5, slot = 1, title = "Sicherer Stand",   desc = "Rennen ohne Absturz" },
    { tr = 5, slot = 2, title = "Sofa-Akrobat",     desc = "3x Stunt-Trick im Lauf" },
    { tr = 5, slot = 3, title = "Sauger-Schreck",   desc = "Sieg ohne Sauger-Hit" },
    -- T6: Lolas grosser Ausflug (15..17)
    { tr = 6, slot = 1, title = "Balkon-Artist",    desc = "2x Stunt-Trick im Lauf" },
    { tr = 6, slot = 2, title = "Ohne Kratzer",     desc = "Kein Wandkontakt" },
    { tr = 6, slot = 3, title = "Ausflug-Sieger",   desc = "1. Platz holen" },
    -- T7: Katzen-Supermarkt (18..20)
    { tr = 7, slot = 1, title = "Kuehlzonen-Drift", desc = "3x Drift-Turbo im Lauf" },
    { tr = 7, slot = 2, title = "Fisch-Flieger",    desc = "Stunt-Trick + Sieg" },
    { tr = 7, slot = 3, title = "Lachs-Safe",       desc = "Rennen ohne Absturz" },
    -- T8: Jaegerstueble-Weihnacht (21..23)
    { tr = 8, slot = 1, title = "Schanzen-Held",    desc = "Rennen ohne Absturz" },
    { tr = 8, slot = 2, title = "Winter-Stunt",     desc = "Stunt-Trick + Sieg" },
    { tr = 8, slot = 3, title = "Schnee-Drift",     desc = "2x Drift-Turbo im Lauf" },
    -- T9: Katzen-Grand-Prix (24..26)
    { tr = 9, slot = 1, title = "Windschatten-Ass", desc = "2x Windschatten-Boost" },
    { tr = 9, slot = 2, title = "GP-Startschuss",   desc = "Raketenstart + Sieg" },
    { tr = 9, slot = 3, title = "Turbo-Champion",   desc = "Sieg auf 150cc" },
    -- T10: Lolas Traum (27..29)
    { tr = 10, slot = 1, title = "Wolken-Balance",  desc = "Rennen ohne Absturz" },
    { tr = 10, slot = 2, title = "Traum-Taenzer",   desc = "2x Stunt-Trick im Lauf" },
    { tr = 10, slot = 3, title = "Traum-Koenig",    desc = "Sieg auf 150cc" },
    -- T11: Tierarztpraxis (prg_m2 bits 0..2)
    { tr = 11, slot = 1, title = "Freiheit-Lauf",   desc = "Rennen ohne Absturz" },
    { tr = 11, slot = 2, title = "Napf-Ausweicher", desc = "Sieg ohne Pfuetze" },
    { tr = 11, slot = 3, title = "Praxis-Drift",    desc = "3x Drift-Turbo im Lauf" },
  }

  -- 12 Karriere- & Geheim-Meilensteine (prg_m2 bits 3..14)
  PROG.CAREER = {
    { id = "rk5",    bit = 3,  title = "5x Raketenstart",      stat = "rocket",     goal = 5,  reward = "Gokart & Pizzakarton" },
    { id = "rk15",   bit = 4,  title = "15x Raketenstart",     stat = "rocket",     goal = 15, reward = "Profi-Starter" },
    { id = "sd10",   bit = 5,  title = "10x Super-Drift",      stat = "superDrift", goal = 10, reward = "Saug-Jet & Regenbogen" },
    { id = "sd25",   bit = 6,  title = "25x Super-Drift",      stat = "superDrift", goal = 25, reward = "Drift-Legende" },
    { id = "yh8",    bit = 7,  title = "8x Wollknaeuel-Hit",   stat = "yarnHit",    goal = 8,  reward = "Tiger-Orange Lack" },
    { id = "hh5",    bit = 8,  title = "5x Miau-Hupen-Hit",    stat = "hornHit",    goal = 5,  reward = "Kaiser-Ente Skin" },
    { id = "st5",    bit = 9,  title = "5x Stunt-Trick",       stat = "stunt",      goal = 5,  reward = "Super-Baby & Sterne" },
    { id = "st15",   bit = 10, title = "15x Stunt-Trick",      stat = "stunt",      goal = 15, reward = "Luft-Akrobat" },
    { id = "win10",  bit = 11, title = "10x Rennsieg",         stat = "wins",       goal = 10, reward = "Gold-Chrom & Fr.Pinguin" },
    { id = "boo",    bit = 12, title = "Buuh-Konzert!",        secret = true,       desc = "GP ohne Katze am Podium", reward = "Katzen-Protest!" },
    { id = "duckgp", bit = 13, title = "Enten-Rache!",         secret = true,       desc = "GP-Sieg mit Entenkueken", reward = "Kaiser-Ente Skin" },
    { id = "dobby",  bit = 14, title = "Dobby ist frei!",      secret = true,       desc = "Sieg mit Dobby, kein Sauger-Hit", reward = "Gold-Socke Skin" },
  }

  -- 21 versteckte Gold-Leckerlis (3 je 3D-Strecke fuer Tracks 5..11)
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
  }

  local function missionBitPos(idx)
    if idx <= 30 then return 1, idx - 1 end
    return 2, idx - 31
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
      PROG.pushToast("MISSION: " .. string.upper(ms.title), ms.desc, G.C.green)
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
    PROG.pushToast("ERFOLG: " .. string.upper(title), reward or "Super gefahren!", G.C.gold)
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
    if tr < 5 or tr > 11 or slot < 1 or slot > 3 then return nil end
    return (tr - 5) * 3 + (slot - 1)
  end

  function PROG.isTreatCollected(tr, slot)
    local b = PROG.treatBit(tr, slot)
    if b == nil then return false end
    return hasBit(PROG.t1, b)
  end

  function PROG.trackTreatsCount(tr)
    if tr < 5 or tr > 11 then return 0, 0 end
    local n = 0
    for s = 1, 3 do
      if PROG.isTreatCollected(tr, s) then n = n + 1 end
    end
    return n, 3
  end

  function PROG.totalTreatsCollected()
    local n = 0
    for tr = 5, 11 do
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
      [5] = "3 Missionen od. 5x Rakete",
      [6] = "Markt-Miss. od. Abenteuer-Cup",
      [7] = "T5 Sauger-Miss. od. 10x Drift",
      [8] = "Stueble-Miss. od. Traum-Cup",
      [9] = "Traum-Miss. od. Alle GP",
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
      [9]  = "5 Missionen",
      [10] = "T8-Miss. od. 3 Leckerlis",
      [11] = "8x Wollknaeuel-Treffer",
      [12] = "10 Missionen",
      [13] = "10 Siege od. 18 Missionen",
      [14] = "15 Leckerlis od. Alle GP Gold",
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
      [2] = "5x Stunt-Trick",
      [3] = "1x Stueble-Mission",
      [4] = "10x Super-Drift",
      [5] = "6 Gold-Leckerlis",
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
      [2] = "T10-Miss. od. 3 Leckerlis",
      [3] = "1x Stueble-Mission",
      [4] = "5x Raketenstart",
      [5] = "12 Leckerlis od. 20 Miss.",
    }
    return hints[g] or ""
  end

  function PROG.isDriverSkinUnlocked(d)
    if PROG.devUnlockAll then return true end
    if d == 1 then return (PROG.totalTreatsCollected() >= 3) or (PROG.trackMissionCount(10) >= 1) end
    if d == 2 then return PROG.totalMissionsDone() >= 5 end
    if d == 3 then return (PROG.trackMissionCount(9) >= 1) or (PROG.stats.yarnHit >= 8) end
    if d == 4 then return PROG.isCareerDone(13) or (PROG.stats.hornHit >= 5) end
    if d == 5 then return (PROG.trackMissionCount(7) >= 1) or (PROG.totalTreatsCollected() >= 6) end
    if d == 6 then return PROG.stats.stunt >= 5 end
    if d == 7 then return PROG.isCareerDone(14) or (PROG.trackMissionCount(5) >= 1) end
    if d == 8 then return (PROG.stats.superDrift >= 10) or (PROG.stats.rocket >= 5) end
    if d == 9 then return (PROG.stats.wins >= 10) or (PROG.totalMissionsDone() >= 8) end
    if d == 10 then return (PROG.totalMissionsDone() >= 4) or (PROG.totalTreatsCollected() >= 3) end
    if d == 11 then return (PROG.stats.stunt >= 5) or (PROG.stats.wins >= 5) end
    return false
  end

  function PROG.getDriverSkinHint(d)
    local hints = {
      [1] = "3 Leckerlis od. T10-Miss.",
      [2] = "5 Missionen",
      [3] = "T9-Miss. od. 8x Wollknaeuel",
      [4] = "Enten-GP-Sieg od. 5x Hupe",
      [5] = "T7-Miss. od. 6 Leckerlis",
      [6] = "5x Stunt-Trick",
      [7] = "Dobby-Sieg od. T5-Miss.",
      [8] = "10x Super-Drift od. 5x Rakete",
      [9] = "10 Siege od. 8 Missionen",
      [10] = "4 Missionen od. 3 Leckerlis",
      [11] = "5x Stunt od. 5 Siege",
    }
    return hints[d] or ""
  end

  function PROG.isDriverSkinEnabled(d)
    return hasBit(PROG.skinMask, d - 1)
  end

  function PROG.toggleDriverSkin(d)
    if not PROG.isDriverSkinUnlocked(d) then return false end
    local bit = d - 1
    if hasBit(PROG.skinMask, bit) then
      PROG.skinMask = clearBit(PROG.skinMask, bit)
    else
      PROG.skinMask = setBit(PROG.skinMask, bit)
    end
    game.save_kv("prg_sk", PROG.skinMask)
    return true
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
    local s = { k = {}, c = {}, e = {}, g = {}, d = {} }
    for k = 5, (G.KARTS and #G.KARTS or 9) do s.k[k] = PROG.isKartUnlocked(k) end
    for c = 9, (G.KART_COLORS and #G.KART_COLORS or 14) do s.c[c] = PROG.isColorUnlocked(c) end
    for e = 2, (G.EFFECT_SKINS and #G.EFFECT_SKINS or 5) do s.e[e] = PROG.isEffectUnlocked(e) end
    for g = 2, (G.GLIDER_SKINS and #G.GLIDER_SKINS or 5) do s.g[g] = PROG.isGliderUnlocked(g) end
    for d = 1, (G.DRIVERS and #G.DRIVERS or 9) do s.d[d] = PROG.isDriverSkinUnlocked(d) end
    return s
  end

  local function announceNewUnlocks(before)
    if PROG.devUnlockAll or not before then return end
    for k = 5, (G.KARTS and #G.KARTS or 9) do
      if (not before.k[k]) and PROG.isKartUnlocked(k) then
        local nm = G.KARTS[k] and G.KARTS[k].name or ("Kart #" .. k)
        PROG.lastUnlocks[#PROG.lastUnlocks + 1] = "Kart: " .. nm
        PROG.pushToast("FREIGESCHALTET: " .. string.upper(nm), "Neues Kart in Schritt 3!", G.C.amber)
      end
    end
    for c = 9, (G.KART_COLORS and #G.KART_COLORS or 14) do
      if (not before.c[c]) and PROG.isColorUnlocked(c) then
        local nm = G.KART_COLORS[c] and G.KART_COLORS[c].name or ("Lack #" .. c)
        PROG.lastUnlocks[#PROG.lastUnlocks + 1] = "Lack: " .. nm
        PROG.pushToast("NEUER LACK: " .. string.upper(nm), "Waehlbar in Schritt 3!", G.C.padCyan)
      end
    end
    for e = 2, (G.EFFECT_SKINS and #G.EFFECT_SKINS or 5) do
      if (not before.e[e]) and PROG.isEffectUnlocked(e) then
        local nm = G.EFFECT_SKINS[e] and G.EFFECT_SKINS[e].name or ("Effekt #" .. e)
        PROG.lastUnlocks[#PROG.lastUnlocks + 1] = "Effekt: " .. nm
        PROG.pushToast("NEUER EFFEKT: " .. string.upper(nm), "Drift/Boost-Style aktiv!", G.C.pink)
      end
    end
    for g = 2, (G.GLIDER_SKINS and #G.GLIDER_SKINS or 5) do
      if (not before.g[g]) and PROG.isGliderUnlocked(g) then
        local nm = G.GLIDER_SKINS[g] and G.GLIDER_SKINS[g].name or ("Gleiter #" .. g)
        PROG.lastUnlocks[#PROG.lastUnlocks + 1] = "Gleiter: " .. nm
        PROG.pushToast("NEUER GLEITER: " .. string.upper(nm), "Waehlbar in Schritt 3!", G.C.gold)
      end
    end
    for d = 1, (G.DRIVERS and #G.DRIVERS or 9) do
      if (not before.d[d]) and PROG.isDriverSkinUnlocked(d) then
        local dn = G.DRIVERS[d] and G.DRIVERS[d].name or ("Fahrer #" .. d)
        local sn = G.DRIVERS[d] and G.DRIVERS[d].skinName or "Skin"
        PROG.lastUnlocks[#PROG.lastUnlocks + 1] = dn .. " (" .. sn .. ")"
        PROG.pushToast("SKIN: " .. string.upper(dn), sn .. " in Schritt 2!", G.C.amber)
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
    PROG.skinMask   = game.load_kv("prg_sk", 0)
    PROG.fxSkin     = G.clamp(game.load_kv("prg_fx", 1), 1, (G.EFFECT_SKINS and #G.EFFECT_SKINS) or 5)
    PROG.gliderSkin = G.clamp(game.load_kv("prg_gl", 1), 1, (G.GLIDER_SKINS and #G.GLIDER_SKINS) or 5)
    PROG.stats.rocket     = game.load_kv("prg_s1", 0)
    PROG.stats.superDrift = game.load_kv("prg_s2", 0)
    PROG.stats.yarnHit    = game.load_kv("prg_s3", 0)
    PROG.stats.hornHit    = game.load_kv("prg_s4", 0)
    PROG.stats.stunt      = game.load_kv("prg_s5", 0)
    PROG.stats.wins       = game.load_kv("prg_s6", 0)
    -- Ausgewaehlte gesperrte Items auf Standard zuruecksetzen (falls nicht Dev-Override)
    if not PROG.isKartUnlocked(G.selKart) then G.selKart = 1 end
    if not PROG.isColorUnlocked(G.selKartCol) then G.selKartCol = 1 end
    if not PROG.isEffectUnlocked(PROG.fxSkin) then PROG.fxSkin = 1 end
    if not PROG.isGliderUnlocked(PROG.gliderSkin) then PROG.gliderSkin = 1 end
  end

  function PROG.unlockAllPermanent()
    -- Bits 0..29 fuer T1..T10 (30 Missionen), Bits 0..14 fuer T11 (0..2) + Karriere/Geheim (3..14),
    -- Bits 0..20 fuer 21 Gold-Leckerlis
    PROG.m1 = 0x3FFFFFFF -- Bits 0..29 (1073741823, exakt in 32-Bit-Integer!)
    PROG.m2 = 0x7FFF     -- Bits 0..14 (32767)
    PROG.t1 = 0x1FFFFF   -- Bits 0..20 (2097151)
    PROG.stats.rocket     = math.max(PROG.stats.rocket or 0, 15)
    PROG.stats.superDrift = math.max(PROG.stats.superDrift or 0, 25)
    PROG.stats.yarnHit    = math.max(PROG.stats.yarnHit or 0, 8)
    PROG.stats.hornHit    = math.max(PROG.stats.hornHit or 0, 5)
    PROG.stats.stunt      = math.max(PROG.stats.stunt or 0, 15)
    PROG.stats.wins       = math.max(PROG.stats.wins or 0, 10)
    game.save_kv("prg_m1", PROG.m1)
    game.save_kv("prg_m2", PROG.m2)
    game.save_kv("prg_t1", PROG.t1)
    game.save_kv("prg_s1", PROG.stats.rocket)
    game.save_kv("prg_s2", PROG.stats.superDrift)
    game.save_kv("prg_s3", PROG.stats.yarnHit)
    game.save_kv("prg_s4", PROG.stats.hornHit)
    game.save_kv("prg_s5", PROG.stats.stunt)
    game.save_kv("prg_s6", PROG.stats.wins)
    PROG.pushToast("ALLES FREIGESCHALTET!", "33 Miss. · 21 Leckerlis · 12 Karriere", G.C.gold)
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
    for b = 0, 20 do
      if not hasBit(PROG.t1, b) then
        PROG.t1 = setBit(PROG.t1, b)
        addedT = addedT + 1
        if addedT >= 3 then break end
      end
    end
    if addedT > 0 then game.save_kv("prg_t1", PROG.t1) end
    PROG.pushToast(string.format("+%d MISSIONEN  +%d LECKERLIS", addedM, addedT),
                   string.format("Gesamt: %d/33 Miss. · %d/21 Leckerlis", PROG.totalMissionsDone(), PROG.totalTreatsCollected()),
                   G.C.green)
    announceNewUnlocks(before)
  end

  function PROG.resetAll()
    PROG.m1 = 0; PROG.m2 = 0; PROG.t1 = 0; PROG.skinMask = 0
    PROG.fxSkin = 1; PROG.gliderSkin = 1
    PROG.devUnlockAll = false
    PROG.devForceItem = 0
    PROG.stats = { rocket = 0, superDrift = 0, yarnHit = 0, hornHit = 0, stunt = 0, wins = 0 }
    game.save_kv("prg_m1", 0); game.save_kv("prg_m2", 0); game.save_kv("prg_t1", 0)
    game.save_kv("prg_sk", 0); game.save_kv("prg_fx", 1); game.save_kv("prg_gl", 1)
    game.save_kv("prg_s1", 0); game.save_kv("prg_s2", 0); game.save_kv("prg_s3", 0)
    game.save_kv("prg_s4", 0); game.save_kv("prg_s5", 0); game.save_kv("prg_s6", 0)
    if not PROG.isKartUnlocked(G.selKart) then G.selKart = 1; game.save_kv("kart", 1) end
    if not PROG.isColorUnlocked(G.selKartCol) then G.selKartCol = 1; game.save_kv("kcol", 1) end
    if G.prepareMenuSprites then G.prepareMenuSprites() end
    PROG.pushToast("FORTSCHRITT RESETTET", "Alle Missionen & Leckerlis auf 0", G.C.orange)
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
      { 8, 7, "8x Wollknaeuel-Hit", "Tiger-Orange Lack!" },
    })
  end

  function PROG.onHornHit()
    PROG.run.hornHits = (PROG.run.hornHits or 0) + 1
    incStat("hornHit", "prg_s4", {
      { 5, 8, "5x Miau-Hupen-Hit", "Kaiser-Ente Skin!" },
    })
  end

  function PROG.onDraftPass()   PROG.run.draftPasses = (PROG.run.draftPasses or 0) + 1 end
  function PROG.onFall()        PROG.run.fell = true end
  function PROG.onVacHit()      PROG.run.vacHit = true end
  function PROG.onWallHit()     PROG.run.wallHit = true end
  function PROG.onPuddleHit()   PROG.run.puddleHit = true end

  function PROG.onCollectTreat(tr, slot)
    local b = PROG.treatBit(tr, slot)
    if b == nil or hasBit(PROG.t1, b) then return false end
    local before = snapshotUnlocks()
    PROG.t1 = setBit(PROG.t1, b)
    game.save_kv("prg_t1", PROG.t1)
    local c, mx = PROG.trackTreatsCount(tr)
    local tot = PROG.totalTreatsCollected()
    if sfx and sfx.play then sfx.play("victory") end
    PROG.pushToast(string.format("GOLD-LECKERLI %d/%d!", c, mx), string.format("Gesamt: %d/21 gesammelt", tot), G.C.gold)
    announceNewUnlocks(before)
    return true
  end

  function PROG.onRaceFinish(pl)
    if not pl then return end
    local before = snapshotUnlocks()
    local r = PROG.run or {}
    local tr = G.trackIdx
    local won = (pl.rank == 1)
    local ft = pl.finishTime or 9999
    local tier = G.speedTier or 1

    if won then
      PROG.stats.wins = (PROG.stats.wins or 0) + 1
      game.save_kv("prg_s6", PROG.stats.wins)
      if PROG.stats.wins >= 10 then
        setCareerDone(11, "10x Rennsieg", "Gold-Chrom & Fr.Pinguin!")
      end
      local drv = G.DRIVERS[pl.drv]
      if drv and drv.id == "dobby" and not r.vacHit then
        setCareerDone(14, "Dobby ist frei!", "Gold-Socke Skin!")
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
      setCareerDone(13, "Enten-Rache!", "Kaiser-Ente Skin!")
    end
    announceNewUnlocks(before)
  end
end
