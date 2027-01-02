local G = {
  W = 640,
  H = 332,
  NUM_SEGS = 400,
  SEG_LEN = 135,
  TRACK_LEN = 400 * 135,
  TOTAL_LAPS = 3,       -- Runden des laufenden Rennens (setzt G.applyLaps beim Start)
  lapMode = 0,          -- 0 = passend zur Strecke, 2..9 = feste Rundenzahl
  DRAW_DIST = 44,
  CAM_H = 260,
  FOV = 285,
  ROAD_HALF_W = 330,
  CAM_BACK = 485,
  KART_SCALE = 1.15,
  LANES = { -0.55, 0.0, 0.55 },
  GP_POINTS = { 10, 8, 6, 4, 2, 1 },

  C = {},
  sprDrv = {}, sprDrvSoft = {}, sprDrvTurn = {}, sprDrvDrift = {}, sprDrvSide = {}, sprDrvFrontTurn = {}, sprDrvFront = {}, sprPodium = {},
  sprDrvMid1 = {}, sprDrvMid2 = {},
  sprDrvThumb = {}, drvLoaded = {}, drvSkinLoaded = {}, kartBaseLoaded = {},
  sprCeremony = {},
  sprCeremonyAnim = {},
  ceremonyStartAt = 0,
  ceremonySigns = {},
  devPreview = false,
  devPreviewMode = "cheer",
  devCheerCatIdx = 0,
  sprBody = {}, sprBodySoft = {}, sprBodyTurn = {}, sprBodyDrift = {}, sprBodySide = {}, sprBodyFrontTurn = {}, sprBodyFront = {},
  sprBodyLip = {}, sprBodySoftLip = {}, sprBodyTurnLip = {}, sprBodyDriftLip = {}, sprBodySideLip = {}, sprBodyFrontTurnLip = {}, sprBodyFrontLip = {},
  sprBodyMid1 = {}, sprBodyMid2 = {}, sprBodyMid1Lip = {}, sprBodyMid2Lip = {},
  sprGliders = {},
  racerKartSpr = {},
  homingWarnCd = 0,
  homingTrackCd = 0,
  homingWarnActive = false,
  homingWarnUrgency = 0,
  sprBg = {},
  sprTrackPrev = {},
  sprTrackPrevOrder = {},

  -- Runtime state
  state = "menu", -- menu | garage | mp_lobby | intro | countdown | race | finish | gp_standings | podium
  introTimer = 0,
  introDur = 4.2,
  introTouchHeld = false,
  gameMode = "gp",
  trackIdx = 1,
  selDriver = 1,
  selKart = 1,
  selKartCol = 2,
  speedTier = 1,
  aiDiff = 2,       -- 1=Leicht, 2=Normal, 3=Profi
  assistOn = false,
  imuOn = false,
  res3dMode = 3,
  drsOn = false, drsEffMode = 3, drsTimer = 0, drsHighTime = 0,
  sharpFilter = true,
  hasImu = false,
  engVolIdx = 3,    -- 1=AUS, 2=LEISE, 3=NORMAL, 4=LAUT
  bgmVolIdx = 3,    -- 1=AUS, 2=LEISE, 3=NORMAL, 4=LAUT
  sfxVolIdx = 3,    -- 1=AUS, 2=LEISE, 3=NORMAL, 4=LAUT
  curBgmTheme = nil,
  curBgmLoaded = false,
  curBgmTempo = 1.0,
  BGM_THEMES = {
    menu   = "audio/bgm_menu.wav",
    podium = "audio/bgm_podium.wav",
    retro  = "audio/bgm_retro.wav",  -- Strecken 1..4
    home   = "audio/bgm_home.wav",   -- Strecken 5, 6, 12
    shop   = "audio/bgm_shop.wav",   -- Strecken 7, 11
    xmas   = "audio/bgm_xmas.wav",   -- Strecke 8
    gp     = "audio/bgm_gp.wav",     -- Strecken 9..10
    miaukyo = "audio/bgm_miaukyo.wav", -- Strecke 16, gebaut mit tools/build_miaukyo_bgm.py
    freibad = "audio/bgm_freibad.wav", -- Strecke 15, gebaut mit tools/build_freibad_bgm.py
  },
  engGear = 1,
  engMaxGear = 5,
  engRpm = 0.14,
  engLoad = 0.20,
  engShiftCut = 0,
  engGearHold = 0,
  engBlipTimer = 0,
  engCruiseT = 0,
  engTopCreep = 0,
  engPrevSpd = 0,
  engPrevBoost = false,
  engLimiter = 0,
  engSamplesLoaded = {},
  menuStep = 1,
  menuFocus = 1,
  optionsOpen = false,
  optFocus = 1,
  bestTenths = { {0,0,0}, {0,0,0}, {0,0,0}, {0,0,0}, {0,0,0}, {0,0,0}, {0,0,0} },
  selGpCup = 1,
  customGpTracks = { 5, 8, 9, 10 },
  gpCupIdx = 1,
  gpCupName = "Retro-Cup",
  gpTrackList = {},
  gpBestPts = {},
  gpBestMedal = {},

  gpActive = false,
  gpRaceIdx = 1,
  gpDrivers = {},
  gpTotals = {},
  gpLastPts = {},
  gpLastRank = {},
  gpOrder = {},
  raceOrder = {},

  segs = {},
  mapPts = {},
  boxSegs = { 32, 92, 160, 228, 296, 360 },
  boxRespawn = {},
  vacuums = {},
  dynObs = {},
  gliderTimer = 0,
  shortGlide = false,          -- kurzes Gleiten nach einer Kuppe oder kleinen Rampe
  balGlide = false,            -- Gleitschirm bei einem Rampensprung (seg.ballistic) offen
  balFlight = nil,             -- Sekunden seit Verlassen der Rampenkante (nil = kein Rampenflug)
  BAL_GLIDE_DELAY = 0.40,      -- so lange nach dem Absprung oeffnet der Schirm
  ALL_BOX_SLOTS = { 1, 2, 3 }, -- Standard-Spuren der Item-Boxen (seg.boxSlots schraenkt ein)
  gliderDustTimer = 0,
  airAlt = 0, airVy = 0, airPitch = 0, airRoll = 0, gliderOpen = 0,
  fallTimer = 0, fallSide = 0, fallDropY = 0, fallVy = 0, fallZ = 0,
  finalLapBannerTimer = 0,
  homingWarnX = 0,
  stormCloudFx = {},
  onCurb = false, curbClickCd = 0,
  camFov3d = 268, camBack3d = 9.8, camH3d = 6.2,

  racers = {},
  yarns = {},
  traps = {},
  hornWaves = {},
  cdTimer = 0,
  cdLast = 4,
  raceTime = 0,
  bubbleTxt = "",
  bubbleUntil = 0,
  bubbleCol = 0,
  lastPassQuipAt = -10,
  prevPlRank = 6,
  lastZoneId = 1,

  -- Fun mechanics & traffic-light start state
  startCharge = 0,
  startFired = false,
  startPeak = false,
  startRevActive = false,
  startRevAt = nil,
  startRpm = 0,
  startBurnoutTimer = 0,
  startBlowSmoke = 0,
  cdGreenFade = 0,
  cdSyncReady = true,
  cdWaitTimer = 0,
  mpReadyPeers = {},
  mpReadyTxAccum = 0,
  mpFinishWaitTimer = 0,
  mpFinishSent = false,
  lastFinishSeq = 0,
  clientFinWait = 0,
  trickTimer = 0,
  trickCooldown = 0,
  camShake = 0,

  -- 3D state
  use3d = false,
  cam3dX = 22.0, cam3dY = 2.5, cam3dZ = 10.0,
  cam3dYaw = 0.0, cam3dPitch = -0.18,
  cam3dReady = false,

  -- TV Host Splitscreen (nur Android/Linux, wenn gfx.split_begin vorhanden)
  tvSplitAvail = (gfx and gfx.split_begin ~= nil) and true or false,
  tvSplitOn = (gfx and gfx.split_begin ~= nil and game.load_kv("tvsplit", 0) == 1) and true or false,
  tvSplitSide = game.load_kv("tvside", 1) == 1,      -- zwei Spieler: nebeneinander (Vorgabe) oder untereinander
  calm30 = game.load_kv("calm30", 0) == 1,           -- geteiltes Bild gleichmaessig mit 30 Bildern, siehe G.isCalm (main.lua)
  tvSplitDevIdx = 1, -- 1=AUS, 2=2P, 3=4P
  splitCams = {},

  -- Drift / Hop / Input
  hopZ = 0, hopVz = 0,
  drifting = false, driftDir = 0, driftCharge = 0, driftSource = "none",
  driftHopArmed = 0, driftHopAge = 0, driftWaits = false,
  driftNeutralTimer = 0, driftCounterTimer = 0,
  driftAnim = 0, driftPopTimer = 0, driftPopCol = 0,
  prevBothSteer = false,
  imuDriftHeld = false, prevImuDriftHeld = false,
  imuSteer = 0, imuPitch = 0, imuBraking = false,
  skyScroll = 0,

  confetti = {},
  fireworks = {},

  HIT_L     = { x = 0,   y = 228, w = 176, h = 104 },
  HIT_R     = { x = 464, y = 228, w = 176, h = 104 },
  PAD_L     = { x = 10,  y = 236, w = 108, h = 86  },
  PAD_R     = { x = 522, y = 236, w = 108, h = 86  },
  PAD_BRAKE = { x = 10,  y = 178, w = 104, h = 44  },
  PAD_DRIFT = { x = 526, y = 178, w = 104, h = 44  },
  PAD_ITEM  = { x = 266, y = 290, w = 108, h = 34  },

  inLeft = false, inRight = false, inUp = false, inDown = false, inBrake = false, inDrift = false, inItem = false,
  inDriftEdge = false, inDriftRelEdge = false, inItemEdge = false,
  inSource = "touch",
  prevDrift = false, prevItem = false,
  menuTouchDown = false,
  touchCooldown = 0,
  lastHudTick = -1,

  R3H = { props = {}, spr = {}, dupCars = {}, lookTy = 0.0, sprList = {}, sprPool = {}, sprN = 0 },
  MP = {},
}

function G.clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

function G.getTrackBgmTheme(tr)
  if tr == 8 then return "xmas"
  elseif tr == 9 or tr == 10 then return "gp"
  elseif tr == 7 or tr == 11 then return "shop"
  elseif tr == 5 or tr == 6 or tr == 12 or tr == 13 or tr == 14 then return "home"
  elseif tr == 15 then return "freibad"
  elseif tr == 16 then return "miaukyo"
  else return "retro" end
end

function G.playBgmTheme(themeKey, startNow)
  if not (sfx and sfx.bgm) then return end
  if themeKey ~= G.curBgmTheme then
    G.curBgmTheme = themeKey
    local loaded = false
    if sfx.bgm_load then
      local path = G.BGM_THEMES and G.BGM_THEMES[themeKey]
      if path then loaded = (sfx.bgm_load(path) == true) end
      if (not loaded) and themeKey == "podium" and G.BGM_THEMES and G.BGM_THEMES.menu then
        loaded = (sfx.bgm_load(G.BGM_THEMES.menu) == true)
      end
    end
    G.curBgmLoaded = loaded
  end
  G.curBgmTempo = 1.0
  if sfx.bgm_tempo then sfx.bgm_tempo(1.0) end
  local bgGain = (G.MP and G.MP.VOL_GAINS and G.MP.VOL_GAINS[G.bgmVolIdx or 3]) or 0.70
  local allowStart = startNow and (bgGain > 0.01)
  if allowStart and (themeKey == "menu" or themeKey == "podium") and (not G.curBgmLoaded) then
    allowStart = false
  end
  sfx.bgm(allowStart)
end

function G.hitRect(r, tx, ty)
  return tx >= r.x and tx <= r.x + r.w and ty >= r.y and ty <= r.y + r.h
end

function G.fmtTime(sec)
  if not sec or sec <= 0 then return "--:--.-" end
  local t10 = math.floor(sec * 10 + 0.5)
  local d = t10 % 10
  local totalS = math.floor(t10 / 10)
  local m = math.floor(totalS / 60)
  local s = totalS % 60
  return string.format("%d:%02d.%d", m, s, d)
end

function G.showBubble(txt, dur, rimCol)
  G.bubbleTxt = txt or ""
  G.bubbleUntil = game.time() + (dur or 1.8)
  G.bubbleCol = rimCol or G.C.orange
end

function G.spawnEmote(r, kind, dur)
  if not r then return end
  r.emoteKind = kind
  r.emoteUntil = game.time() + (dur or 1.1)
end

function G.getRacerKartId(r)
  if r then
    local ks = G.racerKartSpr and G.racerKartSpr[r.kartSlot or 1]
    if ks and ks.kartIdx then return ks.kartIdx end
    if r.isPlayer and G.selKart then return G.selKart end
    if r.kart then return r.kart end
  end
  return G.selKart or 1
end

local GLIDER_ANG_SUF = {
  rear       = "",
  soft       = "_soft",
  turn       = "_turn",
  drift      = "_drift",
  side       = "_side",
  front_turn = "_front_turn",
  front      = "_front",
}

--- shape: Schirmform aus den Fahrzeugmods (render/kart_mods.lua), 1 oder nil = Rundkappe
function G.ensureGliderAngle(idx, angleKey, shape)
  local n = (G.GLIDER_SKINS and #G.GLIDER_SKINS) or 5
  local gi = G.clamp(math.floor(idx or 1), 1, n)
  if angleKey == "mid1" or angleKey == "mid2" then angleKey = "soft" end      -- Schirme haben keine Zwischenansichten
  local ak = (angleKey and GLIDER_ANG_SUF[angleKey] ~= nil) and angleKey or "rear"
  if (shape or 1) > 1 then
    local set = G.shapedGlider(gi, shape, { ak })
    if set[ak] then return set[ak] end
  end
  local bucket = G.sprGliders[gi]
  if type(bucket) ~= "table" then
    bucket = {}
    G.sprGliders[gi] = bucket
  end
  if bucket[ak] then return bucket[ak] end
  local def = G.GLIDER_SKINS and G.GLIDER_SKINS[gi]
  local baseFile = (def and def.sprFile) or "glider_cat.png"
  local stem = string.gsub(baseFile, "%.png$", "")
  local suf = GLIDER_ANG_SUF[ak] or ""
  local sp = gfx.load_sprite("sprites/" .. stem .. suf .. ".png")
  if not sp and ak ~= "rear" then
    sp = bucket.rear or gfx.load_sprite("sprites/" .. stem .. ".png")
  end
  if not sp then
    sp = (G.R3H and G.R3H.spr and G.R3H.spr.glider) or gfx.load_sprite("sprites/prop_glider.png")
  end
  bucket[ak] = sp
  return sp
end

local GLIDER_VIEWS = {}
for key in pairs(GLIDER_ANG_SUF) do GLIDER_VIEWS[#GLIDER_VIEWS + 1] = key end

local shaped = {}      -- [Motiv * 10 + Form][Ansicht], Schirmformen ausser der Rundkappe

--- Bilder eines Motivs in einer Form; fehlende der gewuenschten Ansichten werden geladen
function G.shapedGlider(gi, shape, views)
  local key = gi * 10 + shape
  local set, need = shaped[key] or {}, {}
  shaped[key] = set
  for _, v in ipairs(views) do if set[v] == nil then need[#need + 1] = v end end
  if #need > 0 then
    local got = G.KMODS.chute(G.GLIDER_SKINS[gi].id, shape, need)
    for _, v in ipairs(need) do set[v] = got[v] or false end      -- false: fehlt, nicht jedes Bild neu versuchen
  end
  return set
end

--- Laedt alle Ansichten der Gleitschirme, die in diesem Rennen fliegen (Computergegner nehmen Motiv 1), und gibt andere
--- Formen frei. Beim ersten Flug nachgeladen, kostete jede auf dem Tab5 einen Aussetzer von 120 ms.
function G.preloadGliders()
  if not G.use3d then return end
  local used, forms = {}, {}
  for _, r in ipairs(G.racers or {}) do
    local shape, gi = G.KMODS.chuteOf(r.mods, r), G.clamp(r.glider or 1, 1, #G.GLIDER_SKINS)
    if shape > 1 then forms[gi * 10 + shape] = true else used[gi] = true end
  end
  for key, set in pairs(shaped) do
    if not forms[key] then
      for _, spr in pairs(set) do if spr then gfx.free_sprite(spr) end end
      shaped[key] = nil
    end
  end
  for idx in pairs(used) do
    for _, view in ipairs(GLIDER_VIEWS) do G.ensureGliderAngle(idx, view) end
  end
  for key in pairs(forms) do G.shapedGlider(key // 10, key % 10, GLIDER_VIEWS) end
end

function G.ensureGliderSprite(idx, shape)
  return G.ensureGliderAngle(idx, "rear", shape)
end

-- { Schluessel im Kartplatz, Tabelle in G, Dateizusatz [, true = Zwischenansicht] }, siehe render/kart_anim.lua
local KART_SLOT_ANGS = {
  { "rear",      "sprBody",          ""            },
  { "soft",      "sprBodySoft",      "_soft"       },
  { "turn",      "sprBodyTurn",      "_turn"       },
  { "drift",     "sprBodyDrift",     "_drift"      },
  { "side",      "sprBodySide",      "_side"       },
  { "frontTurn", "sprBodyFrontTurn", "_front_turn" },
  { "front",     "sprBodyFront",     "_front"      },
  { "mid1",      "sprBodyMid1",      "_mid1", true },
  { "mid2",      "sprBodyMid2",      "_mid2", true },
}

local DRV_ANG_TBLS = {
  { "sprDrv",          ""            },
  { "sprDrvSoft",      "_soft"       },
  { "sprDrvTurn",      "_turn"       },
  { "sprDrvDrift",     "_drift"      },
  { "sprDrvSide",      "_side"       },
  { "sprDrvFrontTurn", "_front_turn" },
  { "sprDrvFront",     "_front"      },
  { "sprDrvMid1",      "_mid1", true },
  { "sprDrvMid2",      "_mid2", true },
}

--- Zwischenansichten kosten je Kart rund 250 KB. Auf dem Tab5 bekommt sie deshalb nur das eigene Kart (Platz 1).
local function wantsMids(isMine) return isMine or G.FOLK.capable end

local function freeSprSlot(s)
  if s and gfx.free_sprite then gfx.free_sprite(s) end
  return nil
end

--- Kostueme heissen ueberall gleich: false = Original, sonst die Nummer in G.DRIVERS[d].skins.
--- Nachsilbe fuer Bilder (drv_<id>_skin2) und Modelle.
function G.skinSuffix(skin)
  if not skin then return "" end
  return skin > 1 and "_skin" .. skin or "_skin"
end

--- Vorsilbe der Bilder fuer Podium und Katzbalgerei: im Kostuem nur, wenn es dafuer eigene gibt, sonst das Original
function G.stageId(drvIdx, skin)
  local def = G.DRIVERS[drvIdx]
  return def.id .. (skin and def.stage and def.stage[skin] and G.skinSuffix(skin) or "")
end

function G.getDriverSkinActive(drvIdx) return G.PROG and G.PROG.driverSkin(drvIdx) or false end

function G.freeDriverSprites(drvIdx)
  if not drvIdx then return end
  for _, pair in ipairs(DRV_ANG_TBLS) do
    local tbl = G[pair[1]]
    if tbl and tbl[drvIdx] then
      tbl[drvIdx] = freeSprSlot(tbl[drvIdx])
    end
  end
  G.drvLoaded[drvIdx] = false
  G.drvSkinLoaded[drvIdx] = false
end

function G.ensureDriverSprites(drvIdx, forceSkin)
  local def = drvIdx and G.DRIVERS[drvIdx]
  if not def then return end
  local wantSkin = (forceSkin ~= nil) and forceSkin or G.getDriverSkinActive(drvIdx)
  if G.drvLoaded[drvIdx] and (G.drvSkinLoaded[drvIdx] == wantSkin) and G.sprDrv[drvIdx] then
    return
  end
  local prefix = "sprites/drv_" .. def.id
  local new, mids = {}, wantsMids(drvIdx == G.selDriver)
  for _, pair in ipairs(DRV_ANG_TBLS) do
    if mids or not pair[3] then
      local tbl, suf = G[pair[1]], pair[2]
      local sp = nil
      if wantSkin then
        sp = gfx.load_sprite(prefix .. G.skinSuffix(wantSkin) .. suf .. ".png")
      end
      if not sp then
        sp = gfx.load_sprite(prefix .. suf .. ".png")
      end
      new[tbl] = sp
      G.LOADER.pause()
    end
  end
  -- erst tauschen, wenn alles da ist: so bleibt im Menue bis dahin der bisherige Stand sichtbar
  G.freeDriverSprites(drvIdx)
  for tbl, sp in pairs(new) do tbl[drvIdx] = sp end
  G.drvLoaded[drvIdx] = true
  G.drvSkinLoaded[drvIdx] = wantSkin
end

function G.pruneDriverSprites(keepMap)
  for d = 1, #G.DRIVERS do
    if G.drvLoaded[d] and (not keepMap or not keepMap[d]) then
      G.freeDriverSprites(d)
    end
  end
end

function G.freeKartBase(kartIdx)
  if not kartIdx then return end
  for _, pair in ipairs(KART_SLOT_ANGS) do
    local tbl = pair[2]
    if G[tbl] and G[tbl][kartIdx] then G[tbl][kartIdx] = freeSprSlot(G[tbl][kartIdx]) end
    local ltbl = tbl .. "Lip"
    if G[ltbl] and G[ltbl][kartIdx] then G[ltbl][kartIdx] = freeSprSlot(G[ltbl][kartIdx]) end
  end
  G.kartBaseLoaded[kartIdx] = false
end

--- mids: auch die Zwischenansichten; sind nur sie noch nicht da, werden nur sie nachgeladen
function G.ensureKartBase(kartIdx, mids)
  local kr = kartIdx and G.KARTS[kartIdx]
  if not kr then return end
  local loaded = G.kartBaseLoaded[kartIdx] and G.sprBody[kartIdx]
  if loaded and (not mids or G.sprBodyMid1[kartIdx]) then return end
  local prefix = "sprites/body_" .. kr.id
  for _, pair in ipairs(KART_SLOT_ANGS) do
    local tbl, suf, mid = pair[2], pair[3], pair[4]
    if (mid and mids) or (not mid and not loaded) then
      G[tbl][kartIdx]          = gfx.load_sprite(prefix .. suf .. ".png")
      G.LOADER.pause()
      G[tbl .. "Lip"][kartIdx] = gfx.load_sprite(prefix .. suf .. "_lip.png")
      G.LOADER.pause()
    end
  end
  G.kartBaseLoaded[kartIdx] = true
end

--- keepKart: dieses Kart behalten (im Menue wechselt man oft nur die Farbe und braucht es gleich wieder)
function G.pruneUnusedKartBases(keepKart)
  local shared = {}
  if keepKart then shared[keepKart] = true end
  for _, cur in pairs(G.racerKartSpr) do
    if cur and (not cur.owned) and cur.kartIdx then
      shared[cur.kartIdx] = true
    end
  end
  for k = 1, #G.KARTS do
    if G.kartBaseLoaded[k] and not shared[k] then
      G.freeKartBase(k)
    end
  end
end

function G.freeKartSlot(slot)
  local cur = G.racerKartSpr[slot]
  if not cur then return end
  if cur.owned then
    for _, pair in ipairs(KART_SLOT_ANGS) do
      local k = pair[1]
      cur[k]          = freeSprSlot(cur[k])
      cur[k .. "Lip"] = freeSprSlot(cur[k .. "Lip"])
    end
  end
  G.racerKartSpr[slot] = nil
end

function G.freeRaceKartSlots()
  for slot = 2, 6 do
    G.freeKartSlot(slot)
  end
  G.pruneUnusedKartBases()
end

--- Alle Ansichten eines Karts in den Startplatz laden: Lack und Fahrzeugmods (code aus core/mods.lua).
function G.refreshKartSlot(slot, kartIdx, colIdx, code, skipPrune)
  local cur, look = G.racerKartSpr[slot], G.KMODS.look(code)
  if cur and cur.kartIdx == kartIdx and cur.colIdx == colIdx and cur.look == look and cur.rear then
    return
  end
  G.ensureKartBase(kartIdx, wantsMids(slot == 1))
  -- Im Menue verteilt sich das Umfaerben ueber mehrere Bilder: dann in neue Bilder malen und am Ende
  -- tauschen. Sonst (Rennstart) die vorhandenen uebermalen, das spart Speicher.
  local old = G.LOADER.stepping() and cur or nil
  cur = (not old) and cur or {}
  local reuse = (cur.owned == true)
  if look > 0 then
    local parts = G.KMODS.open(kartIdx, look)
    for _, pair in ipairs(KART_SLOT_ANGS) do
      local k, tbl = pair[1], pair[2]
      local body, lip = G.KMODS.dressed(parts, k, G[tbl][kartIdx], G[tbl .. "Lip"][kartIdx])
      cur[k]          = G.KMODS.paint(body, colIdx, reuse and cur[k] or nil)
      cur[k .. "Lip"] = G.KMODS.paint(lip, colIdx, reuse and cur[k .. "Lip"] or nil)
      G.LOADER.pause()
    end
    G.KMODS.close(parts)
    cur.owned = true
  elseif colIdx == 1 then
    -- Base paint is already Kirschrot: share base sprites directly without extra slots.
    if reuse then
      for _, pair in ipairs(KART_SLOT_ANGS) do
        local k = pair[1]
        cur[k]          = freeSprSlot(cur[k])
        cur[k .. "Lip"] = freeSprSlot(cur[k .. "Lip"])
      end
    end
    for _, pair in ipairs(KART_SLOT_ANGS) do
      local k, tbl = pair[1], pair[2]
      cur[k]          = G[tbl][kartIdx]
      cur[k .. "Lip"] = G[tbl .. "Lip"][kartIdx]
    end
    cur.owned = false
  else
    local kc = G.KART_COLORS[colIdx] or G.KART_COLORS[1]
    local r, g, b = kc.rgb[1], kc.rgb[2], kc.rgb[3]
    for _, pair in ipairs(KART_SLOT_ANGS) do
      local k, tbl = pair[1], pair[2]
      local mB, mL = G[tbl][kartIdx], G[tbl .. "Lip"][kartIdx]
      cur[k]          = mB and gfx.recolor_paint(mB, r, g, b, reuse and cur[k] or nil) or nil
      cur[k .. "Lip"] = mL and gfx.recolor_paint(mL, r, g, b, reuse and cur[k .. "Lip"] or nil) or nil
      G.LOADER.pause()
    end
    cur.owned = true
  end
  cur.kartIdx = kartIdx
  cur.colIdx  = colIdx
  cur.look    = look
  if old then G.freeKartSlot(slot) end
  G.racerKartSpr[slot] = cur
  if not skipPrune then G.pruneUnusedKartBases(kartIdx) end
end

function G.prepareMenuSprites()
  G.LOADER.finish()
  G.ANIM.free()
  G.freeRaceKartSlots()
  G.ensureDriverSprites(G.selDriver, G.getDriverSkinActive(G.selDriver))
  G.pruneDriverSprites({ [G.selDriver] = true })
  G.refreshKartSlot(1, G.selKart, G.selKartCol, G.MODS.code(G.selDriver))
end

--- Bilder des letzten Rennens freigeben, wenn etwas Grosses folgt (Siegerehrung, Katzbalgerei): Strecke, Karts und
--- Fahrer der Gegner. Das eigene Kart bleibt, der naechste Rennstart laedt den Rest neu. Es gibt nur 512 Bildplaetze.
function G.freeRaceSprites()
  G.LOADER.finish()
  G.ANIM.free()
  G.freeRaceKartSlots()
  G.pruneDriverSprites({ [G.selDriver] = true })
  G.unloadUnusedTrackAssets(0)
end

--- Menuebilder freigeben. Muss VOR dem Laden der Strecke laufen: Am Tab5 passte sonst beides zusammen nicht ins
--- PSRAM, zwei Kartbilder landeten im internen Speicher, und WLAN und Bildkopie hatten keinen Platz mehr.
function G.freeMenuSprites()
  G.GARAGE.freeThumbs()
  G.MENU.free()
  if collectgarbage then collectgarbage("collect") end
end

function G.prepareRaceSprites(racers)
  -- Erst freigeben, dann laden: sonst liegen die Bilder zweier Rennen kurz gleichzeitig im Speicher
  local keepDrv = {}
  for _, r in ipairs(racers) do if r.drv then keepDrv[r.drv] = true end end
  G.pruneDriverSprites(keepDrv)
  G.pruneUnusedKartBases()
  G.ANIM.free()
  for _, r in ipairs(racers) do if r.drv then G.ensureDriverSprites(r.drv, r.skin or false) end end
end

function G.getModularAngleSprites(kartSlot, drvIdx, angleKey)
  local ks = G.racerKartSpr[kartSlot] or G.racerKartSpr[1]
  if not ks then return nil, nil, nil end
  if angleKey == "front" then
    return ks.front or ks.rear,
           G.sprDrvFront[drvIdx] or G.sprDrv[drvIdx],
           ks.frontLip or ks.rearLip
  elseif angleKey == "front_turn" then
    return ks.frontTurn or ks.side or ks.front or ks.rear,
           G.sprDrvFrontTurn[drvIdx] or G.sprDrvSide[drvIdx] or G.sprDrvFront[drvIdx] or G.sprDrv[drvIdx],
           ks.frontTurnLip or ks.sideLip or ks.frontLip or ks.rearLip
  elseif angleKey == "side" then
    return ks.side or ks.drift or ks.turn or ks.rear,
           G.sprDrvSide[drvIdx] or G.sprDrvDrift[drvIdx] or G.sprDrvTurn[drvIdx] or G.sprDrv[drvIdx],
           ks.sideLip or ks.driftLip or ks.turnLip or ks.rearLip
  elseif angleKey == "drift" then
    return ks.drift or ks.turn or ks.rear,
           G.sprDrvDrift[drvIdx] or G.sprDrvTurn[drvIdx] or G.sprDrv[drvIdx],
           ks.driftLip or ks.turnLip or ks.rearLip
  elseif angleKey == "turn" then
    return ks.turn or ks.rear,
           G.sprDrvTurn[drvIdx] or G.sprDrv[drvIdx],
           ks.turnLip or ks.rearLip
  elseif angleKey == "mid1" or (angleKey == "mid2" and G.ANIM.isEarly(ks)) then
    -- mid2 der EARLY-Karts liegt vor soft: Dort passt der Fahrer aus soft
    return ks[angleKey] or ks.soft or ks.rear,
           angleKey == "mid1" and G.sprDrvMid1[drvIdx] or G.sprDrvSoft[drvIdx] or G.sprDrv[drvIdx],
           ks[angleKey .. "Lip"] or ks.softLip or ks.rearLip
  elseif angleKey == "mid2" then
    return ks.mid2 or ks.turn or ks.rear,
           G.sprDrvMid2[drvIdx] or G.sprDrvTurn[drvIdx] or G.sprDrv[drvIdx],
           ks.mid2Lip or ks.turnLip or ks.rearLip
  elseif angleKey == "soft" then
    return ks.soft or ks.turn or ks.rear,
           G.sprDrvSoft[drvIdx] or G.sprDrvTurn[drvIdx] or G.sprDrv[drvIdx],
           ks.softLip or ks.turnLip or ks.rearLip
  end
  return ks.rear, G.sprDrv[drvIdx], ks.rearLip
end

--- r (nur im Rennen): Raeder, Fahrerbewegung und Breite aus render/kart_anim.lua dazunehmen.
function G.drawModularKart2D(kartSlot, drvIdx, cx, bottomY, scale, lean, clipY, angleKey, flip, drvLeanExtra, r, wide)
  if not G.drvLoaded[drvIdx] and not G.LOADER.busy("driver") then G.ensureDriverSprites(drvIdx, false) end
  local spB, spD, spL = G.getModularAngleSprites(kartSlot, drvIdx, angleKey)
  if not spB then return end
  local dLean = lean + (drvLeanExtra or 0)
  local now, dH, dW, wheels, extra, exLean = game.time(), 1, 1, nil, nil, 0
  wide = wide or 1
  if r then
    local sway
    dH, dW, sway = G.ANIM.driver(r, now)
    dLean = dLean + sway * (flip and -1 or 1)
    wheels = G.ANIM.wheels(r, angleKey)
    extra, exLean = G.ANIM.extra(r, angleKey, now)
    if G.WEAR.isOut(r) then spD, extra = nil, nil end      -- er steht daneben und repariert
  end
  gfx.sprite_3d(spB, cx, bottomY, scale, lean, clipY, flip, wide)
  if wheels then gfx.sprite_3d(wheels, cx, bottomY, scale, lean, clipY, flip, wide) end
  if spD then gfx.sprite_3d(spD, cx, bottomY, scale * dH, dLean, clipY, flip, wide * dW) end
  if extra then gfx.sprite_3d(extra, cx, bottomY, scale * dH, dLean + exLean, clipY, flip, wide * dW) end
  if spL then gfx.sprite_3d(spL, cx, bottomY, scale, lean, clipY, flip, wide) end
end

function G.ensurePodiumSprite(drv)
  if not drv or not G.DRIVERS[drv] then return nil end
  if not G.sprPodium[drv] then
    G.sprPodium[drv] = gfx.load_sprite(G.DRIVERS[drv].podiumFile)
  end
  return G.sprPodium[drv] or G.sprDrvFront[drv] or G.sprDrv[drv]
end

function G.getGpCup(idx)
  local cups = G.GP_CUPS
  if not cups or #cups == 0 then
    return { id = "all", name = "Lola-Cup", short = "Cup", tag = "", isAll = true, tracks = { 1, 2, 3, 4 } }
  end
  return cups[G.clamp(idx or G.selGpCup or 1, 1, #cups)]
end

function G.sanitizeTrackList(list, fallback)
  local maxT = (G.TRACKS and #G.TRACKS) or 10
  local seen, out = {}, {}
  if type(list) == "table" then
    for _, v in ipairs(list) do
      local id = tonumber(v)
      if id then
        id = math.floor(id)
        if id >= 1 and id <= maxT and not seen[id] and #out < 10 then
          seen[id] = true
          out[#out + 1] = id
        end
      end
    end
  end
  if #out < 2 and type(fallback) == "table" then
    seen, out = {}, {}
    for _, v in ipairs(fallback) do
      local id = math.floor(tonumber(v) or 0)
      if id >= 1 and id <= maxT and not seen[id] and #out < 10 then
        seen[id] = true
        out[#out + 1] = id
      end
    end
  end
  if #out < 2 then
    out = {}
    for i = 1, math.min(maxT, 4) do out[i] = i end
  end
  return out
end

function G.getGpTracks(idx)
  local maxT = (G.TRACKS and #G.TRACKS) or 10
  local cup = G.getGpCup(idx)
  if cup.isAll then
    local all = {}
    for i = 1, maxT do all[i] = i end
    return all
  elseif cup.isCustom then
    return G.sanitizeTrackList(G.customGpTracks, G.CUSTOM_GP_DEFAULT or { 5, 8, 9, 10 })
  end
  return G.sanitizeTrackList(cup.tracks, { 1, 2, 3, 4 })
end

function G.getActiveGpCount()
  if G.gpTrackList and #G.gpTrackList > 0 then return #G.gpTrackList end
  return #G.getGpTracks(G.selGpCup)
end

function G.getGpRecord(cupIdx, tier)
  local c = G.clamp(cupIdx or G.selGpCup or 1, 1, (G.GP_CUPS and #G.GP_CUPS) or 5)
  local t = G.clamp(tier or G.speedTier or 1, 1, 3)
  local pts = (G.gpBestPts[c] and G.gpBestPts[c][t]) or 0
  local med = (G.gpBestMedal[c] and G.gpBestMedal[c][t]) or 0
  return pts, med
end

-- ---------------------------------------------------------------------------
-- Angefangener Cup (Einzelspieler): Zwischenstand fuer spaeter, gepackt in fuenf Zahlen
-- ---------------------------------------------------------------------------
local function pack(list, base)
  local v = 0
  for i = #list, 1, -1 do v = v * base + math.floor(list[i] or 0) end
  return v
end

local function unpackNum(v, base, n)
  local t = {}
  for i = 1, n do t[i] = v % base; v = v // base end
  return t
end

--- Sichert den Stand nach Rennen G.gpRaceIdx (nur wenn noch eins folgt).
function G.saveCupProgress()
  if G.MP.active or not G.gpActive or G.gpRaceIdx >= G.getActiveGpCount() then return end
  local pts, ranks = {}, {}
  for i = 1, 6 do
    pts[i] = G.gpTotals[G.gpDrivers[i]] or 0
    ranks[i] = G.gpLastRank[G.gpDrivers[i]] or i
  end
  game.save_kv("cup_a", pack({ G.gpCupIdx, G.gpRaceIdx, G.speedTier, G.aiDiff }, 16))
  game.save_kv("cup_d", pack(G.gpDrivers, 16))
  game.save_kv("cup_p", pack({ pts[1], pts[2], pts[3] }, 128))
  game.save_kv("cup_q", pack({ pts[4], pts[5], pts[6] }, 128))
  game.save_kv("cup_r", pack(ranks, 16))   -- letzter Zieleinlauf = naechste Startplaetze
end

function G.clearCupProgress()
  if game.load_kv("cup_a", 0) ~= 0 then game.save_kv("cup_a", 0) end
  G._cupSaveAt = nil
end

--- Gesicherter Stand fuer Cup `cupIdx` oder nil. Kurz gepuffert, weil das Menue ihn jedes Bild fragt.
function G.getCupProgress(cupIdx)
  local now = game.time()
  if not G._cupSaveAt or now - G._cupSaveAt > 1.0 then
    G._cupSaveAt, G._cupSave = now, nil
    local a = unpackNum(game.load_kv("cup_a", 0), 16, 4)
    local drv = unpackNum(game.load_kv("cup_d", 0), 16, 6)
    local ok = a[1] >= 1 and a[1] <= #G.GP_CUPS and a[2] >= 1 and G.SPEED_TIERS[a[3]] and G.AI_DIFFS[a[4]]
    for i = 1, 6 do ok = ok and G.DRIVERS[drv[i]] ~= nil end
    if ok and a[2] < #G.getGpTracks(a[1]) then
      local p, q = unpackNum(game.load_kv("cup_p", 0), 128, 3), unpackNum(game.load_kv("cup_q", 0), 128, 3)
      G._cupSave = { cup = a[1], race = a[2], tier = a[3], ai = a[4], drivers = drv,
                     ranks = unpackNum(game.load_kv("cup_r", 0), 16, 6), pts = { p[1], p[2], p[3], q[1], q[2], q[3] } }
    end
  end
  local s = G._cupSave
  return (s and s.cup == cupIdx) and s or nil
end

function G.saveGpRecord(cupIdx, tier, pts, rank)
  local c = G.clamp(cupIdx or G.gpCupIdx or G.selGpCup or 1, 1, (G.GP_CUPS and #G.GP_CUPS) or 5)
  local t = G.clamp(tier or G.speedTier or 1, 1, 3)
  G.gpBestPts[c] = G.gpBestPts[c] or { 0, 0, 0 }
  G.gpBestMedal[c] = G.gpBestMedal[c] or { 0, 0, 0 }
  if (pts or 0) > (G.gpBestPts[c][t] or 0) then
    G.gpBestPts[c][t] = pts
    game.save_kv("gb" .. c .. "_" .. t, pts)
  end
  if rank and rank >= 1 and rank <= 3 then
    local prevM = G.gpBestMedal[c][t] or 0
    if prevM == 0 or rank < prevM then
      G.gpBestMedal[c][t] = rank
      game.save_kv("gm" .. c .. "_" .. t, rank)
    end
  end
end

function G.loadCustomGp()
  local cnt = game.load_kv("cgpn", 0)
  local loaded = {}
  if cnt >= 2 and cnt <= 10 then
    local p1 = game.load_kv("cgp1", 0)
    local p2 = game.load_kv("cgp2", 0)
    for i = 1, cnt do
      local packed = (i <= 5) and p1 or p2
      local shift = ((i - 1) % 5) * 4
      local tid = math.floor(packed / (2 ^ shift)) % 16
      if tid >= 1 and tid <= #G.TRACKS then
        loaded[#loaded + 1] = tid
      end
    end
  end
  G.customGpTracks = G.sanitizeTrackList((#loaded >= 2) and loaded or G.CUSTOM_GP_DEFAULT, G.CUSTOM_GP_DEFAULT)
  if G.GP_CUPS and G.GP_CUPS[5] then G.GP_CUPS[5].tracks = G.customGpTracks end
end

function G.saveCustomGp(list)
  local clean = G.sanitizeTrackList(list, G.CUSTOM_GP_DEFAULT)
  G.customGpTracks = clean
  if G.GP_CUPS and G.GP_CUPS[5] then G.GP_CUPS[5].tracks = clean end
  local p1, p2 = 0, 0
  for i = 1, #clean do
    local mul = 2 ^ (((i - 1) % 5) * 4)
    if i <= 5 then p1 = p1 + clean[i] * mul
    else p2 = p2 + clean[i] * mul end
  end
  game.save_kv("cgpn", #clean)
  game.save_kv("cgp1", p1)
  game.save_kv("cgp2", p2)
end

function G.isCatDriver(drvIdx)
  local d = drvIdx and G.DRIVERS[drvIdx]
  if not d then return false end
  return d.id == "lola" or d.id == "snuggles" or d.id == "orange"
end

function G.freeCeremonyAnim()
  if G.sprCeremonyAnim then
    if G.sprCeremonyAnim.drivers then
      for _, entry in pairs(G.sprCeremonyAnim.drivers) do
        if entry then
          if entry.b and entry.b ~= entry.a then freeSprSlot(entry.b) end
          freeSprSlot(entry.a)
        end
      end
    end
    freeSprSlot(G.sprCeremonyAnim.stage)
    freeSprSlot(G.sprCeremonyAnim.stormCloud)
    freeSprSlot(G.sprCeremonyAnim.standA)
    if G.sprCeremonyAnim.standB and G.sprCeremonyAnim.standB ~= G.sprCeremonyAnim.standA then
      freeSprSlot(G.sprCeremonyAnim.standB)
    end
  end
  G.sprCeremonyAnim = {}
end

--- skins: getragene Kostueme { [Fahrer] = Nummer }, ohne Angabe die aus dem letzten Rennen
function G.loadCeremonySpritesForOrder(orderList, isGp, skins)
  if not skins then
    skins = {}
    for _, r in ipairs(G.racers or {}) do if r.drv then skins[r.drv] = r.skin end end
  end
  G.ANIM.free()
  if isGp then G.freeRaceSprites() else G.unloadUnusedTrackAssets(0) end      -- nach einem Einzelrennen bleibt das Feld fuer "Nochmal"
  local anim = { drivers = {} }
  G.sprCeremonyAnim = anim

  anim.stage = gfx.load_sprite("sprites/podium_stage.png")
  anim.stormCloud = gfx.load_sprite("sprites/podium_stormcloud.png")

  local catOnPodium = false
  for rk = 1, 3 do
    if G.isCatDriver(orderList[rk]) then catOnPodium = true end
  end
  anim.catOnPodium = catOnPodium

  if isGp then
    local mode = catOnPodium and "cheer" or "boo"
    anim.standMode = mode
    anim.standA = gfx.load_sprite("sprites/podium_stand_" .. mode .. "_a.png")
    anim.standB = gfx.load_sprite("sprites/podium_stand_" .. mode .. "_b.png")
    if not anim.standA then
      anim.standA = gfx.load_sprite("sprites/podium_stand_" .. mode .. ".png")
    end
  end

  local rankOf = {}
  for rk = 1, #orderList do
    local d = orderList[rk]
    if d and not rankOf[d] then rankOf[d] = rk end
  end

  for d = 1, #G.DRIVERS do
    local def = G.DRIVERS[d]
    local rk = rankOf[d]
    local isDuck = (def.id == "duck")
    local pose
    if rk == 1 then
      pose = "win"
    elseif rk == 2 or rk == 3 then
      pose = isDuck and "envy" or "win"
    else
      pose = isDuck and "angry" or "clap"
    end
    local pa = "sprites/podium_" .. G.stageId(d, skins[d]) .. "_" .. pose .. "_a.png"
    local pb = "sprites/podium_" .. G.stageId(d, skins[d]) .. "_" .. pose .. "_b.png"
    local sa = gfx.load_sprite(pa)
    local sb = sa and gfx.load_sprite(pb) or nil
    if not sa then
      local fb = (pose == "angry" and "sprites/podium_duck_angry.png")
              or (pose == "envy"  and "sprites/podium_duck_envy.png")
              or def.podiumFile
      sa = gfx.load_sprite(fb)
    end
    anim.drivers[d] = { pose = pose, a = sa, b = sb or sa }
  end
  G.ceremonyStartAt = game.time()
  return catOnPodium
end

function G.pickCeremonySigns(orderList)
  local i18n = G.ceremonyI18n()
  local function pickUnique(pool, n)
    local copy, out = {}, {}
    for i = 1, #pool do copy[i] = pool[i] end
    for i = 1, math.min(n, #copy) do
      local j = i + math.random(0, #copy - i)
      copy[i], copy[j] = copy[j], copy[i]
      out[i] = copy[i]
    end
    return out
  end

  -- Seed leicht aus Laufzeit variieren, damit Vorschauen immer frische Sprueche ziehen
  local seed = math.floor((game.time() or 1) * 1000) % 100000
  if seed > 0 then math.randomseed(seed + (#orderList * 37) + (G.devCheerCatIdx or 0) * 13) end

  local winCatId = nil
  for rk = 1, 3 do
    local dIdx = orderList[rk]
    if G.isCatDriver(dIdx) and G.DRIVERS[dIdx] then
      winCatId = G.DRIVERS[dIdx].id
      break
    end
  end

  if winCatId then
    local catLbl = (i18n.catShort and i18n.catShort[winCatId]) or (i18n.catDefault or "KATZE")
    local s1
    if winCatId == "lola" then
      s1 = catLbl .. "!"
    else
      s1 = string.format(i18n.catForeverFmt or "%s\nFOREVER!", catLbl)
    end
    local extras = pickUnique(i18n.cheerPool or { "MIAU!", "SUPER!", "HURRA!" }, 3)
    G.ceremonySigns = { s1, extras[1] or "MIAU!", extras[2] or "SUPER!", extras[3] or "HURRA!" }
  else
    local shorts = pickUnique(i18n.booShort or { "SCHIEBUNG!", "BUUUH!" }, 2)
    local longs  = pickUnique(i18n.booLong  or { "GASPEDAL\nMANIPULIERT!", "RENNLEITUNG\nBESTOCHEN!" }, 2)
    G.ceremonySigns = { shorts[1] or "SCHIEBUNG!", longs[1] or "GASPEDAL\nMANIPULIERT!", longs[2] or "RENNLEITUNG\nBESTOCHEN!", shorts[2] or "BUUUH!" }
  end
  return G.ceremonySigns
end

function G.getCeremonyDriverFrame(drv, isFrameB)
  local entry = G.sprCeremonyAnim and G.sprCeremonyAnim.drivers and G.sprCeremonyAnim.drivers[drv]
  if entry then
    return (isFrameB and entry.b) or entry.a
  end
  return G.ensurePodiumSprite(drv)
end

function G.freeTrackPreviews()
  if G.sprTrackPrev then
    for k, s in pairs(G.sprTrackPrev) do
      if s then freeSprSlot(s) end
      G.sprTrackPrev[k] = nil
    end
  end
  G.sprTrackPrevOrder = {}
end

function G.ensureTrackPreview(tid)
  if not tid or tid < 1 or tid > ((G.TRACKS and #G.TRACKS) or 10) then return nil end
  G.sprTrackPrev = G.sprTrackPrev or {}
  G.sprTrackPrevOrder = G.sprTrackPrevOrder or {}
  local ord = G.sprTrackPrevOrder
  if G.sprTrackPrev[tid] then
    for i = #ord, 1, -1 do
      if ord[i] == tid then table.remove(ord, i) end
    end
    ord[#ord + 1] = tid
    return G.sprTrackPrev[tid]
  end
  while #ord >= 4 do
    local oldId = table.remove(ord, 1)
    if oldId and G.sprTrackPrev[oldId] then
      freeSprSlot(G.sprTrackPrev[oldId])
      G.sprTrackPrev[oldId] = nil
    end
  end
  local sp = gfx.load_sprite("sprites/preview_track" .. tostring(tid) .. ".png")
  if sp then
    G.sprTrackPrev[tid] = sp
    ord[#ord + 1] = tid
  end
  return sp
end

function G.unloadUnusedTrackAssets(nextIdx)
  if r3d and r3d.set_sky_pano then r3d.set_sky_pano(nil) end
  G.freeTrackPreviews()
  -- Generischer Track-Hook: Strecken geben ihre Sprites selbst frei
  for i, tm in ipairs(G.TRACKS) do
    if i ~= nextIdx and tm.unloadAssets then tm.unloadAssets() end
  end
  for bi = 1, 5 do
    if bi ~= nextIdx and G.sprBg[bi] then G.sprBg[bi] = freeSprSlot(G.sprBg[bi]) end
  end
  if nextIdx ~= 2 and G.sprGnome then
    G.sprGnome = freeSprSlot(G.sprGnome); G.sprSun = freeSprSlot(G.sprSun)
    G.sprCan   = freeSprSlot(G.sprCan);   G.sprBird = freeSprSlot(G.sprBird)
  end
  if nextIdx ~= 3 and G.sprCatTree then
    G.sprCatTree = freeSprSlot(G.sprCatTree); G.sprBasket = freeSprSlot(G.sprBasket)
    G.sprBlocks  = freeSprSlot(G.sprBlocks);  G.sprVinyl  = freeSprSlot(G.sprVinyl)
    G.sprRedSofa = freeSprSlot(G.sprRedSofa)
  end
  if nextIdx ~= 3 and nextIdx ~= 5 and G.sprRoboVac then
    G.sprRoboVac = freeSprSlot(G.sprRoboVac)
  end
  if nextIdx ~= 4 and G.sprLantern then
    G.sprLantern = freeSprSlot(G.sprLantern); G.sprOwl = freeSprSlot(G.sprOwl)
    G.sprStarLamp = freeSprSlot(G.sprStarLamp)
  end
  for pi = 1, #G.DRIVERS do
    if G.sprPodium[pi] then G.sprPodium[pi] = freeSprSlot(G.sprPodium[pi]) end
  end
  if G.sprCeremony then
    for k, s in pairs(G.sprCeremony) do
      G.sprCeremony[k] = freeSprSlot(s)
    end
  end
  G.freeCeremonyAnim()
  local spr = G.R3H and G.R3H.spr
  if spr then
    if nextIdx ~= 6 and spr.z6Ready then
      spr.z6Ready = false
      spr.pano6 = freeSprSlot(spr.pano6)
      spr.treeRound = freeSprSlot(spr.treeRound)
      spr.treePine = freeSprSlot(spr.treePine)
      spr.bushFlower = freeSprSlot(spr.bushFlower)
      spr.lamp = freeSprSlot(spr.lamp)
      spr.bench = freeSprSlot(spr.bench)
      spr.flowerbox = freeSprSlot(spr.flowerbox)
      spr.mower = freeSprSlot(spr.mower)
      spr.ball = freeSprSlot(spr.ball)
      spr.sandball = freeSprSlot(spr.sandball)
      spr.beetle = freeSprSlot(spr.beetle)
      spr.ducks = freeSprSlot(spr.ducks)
      spr.reed = freeSprSlot(spr.reed)
      if G.R3H.dupCars then
        for i = 2, #G.R3H.dupCars do
          freeSprSlot(G.R3H.dupCars[i])
        end
        G.R3H.dupCars = nil
      end
      spr.carRed = freeSprSlot(spr.carRed)
    end
    if nextIdx ~= 7 and spr.smReady then
      spr.smReady = false
      spr.pano7 = freeSprSlot(spr.pano7)
      spr.smCart = freeSprSlot(spr.smCart)
      spr.smCleaner = freeSprSlot(spr.smCleaner)
      spr.smFish = freeSprSlot(spr.smFish)
      spr.smFridge = freeSprSlot(spr.smFridge)
      spr.smBoxes = freeSprSlot(spr.smBoxes)
      spr.smCheckout = freeSprSlot(spr.smCheckout)
      spr.smCans = freeSprSlot(spr.smCans)
      spr.smCone = freeSprSlot(spr.smCone)
      spr.smCashier = freeSprSlot(spr.smCashier)
      spr.smFruit = freeSprSlot(spr.smFruit)
      spr.smFishmonger = freeSprSlot(spr.smFishmonger)
      spr.smShopper = freeSprSlot(spr.smShopper)
      spr.smWallEntrance = freeSprSlot(spr.smWallEntrance)
      spr.smWallStart = freeSprSlot(spr.smWallStart)
      spr.smWallSnacks = freeSprSlot(spr.smWallSnacks)
      spr.smWallFish = freeSprSlot(spr.smWallFish)
      spr.smWallMilk = freeSprSlot(spr.smWallMilk)
      spr.smWallLager = freeSprSlot(spr.smWallLager)
      spr.smWallPromo = freeSprSlot(spr.smWallPromo)
      spr.smWallPoster = freeSprSlot(spr.smWallPoster)
    end
  end
  if collectgarbage then collectgarbage("collect") end
end

function G.ensureTrackAssets(tIdx)
  G.unloadUnusedTrackAssets(tIdx)
  local tMeta = G.TRACKS[tIdx]
  if r3d ~= nil and tMeta and tMeta.loadAssets then tMeta.loadAssets() end
  if tIdx <= 4 and not G.sprBg[tIdx] then
    G.sprBg[tIdx] = gfx.load_sprite(G.TRACKS[tIdx].bgFile)
  elseif tIdx == 5 and (r3d == nil) and not G.sprBg[5] then
    G.sprBg[5] = gfx.load_sprite(G.TRACKS[5].bgFile)
  end

  if tIdx == 2 and not G.sprGnome then
    G.sprGnome = gfx.load_sprite("sprites/gnome.png")
    G.sprSun   = gfx.load_sprite("sprites/sunflower.png")
    G.sprCan   = gfx.load_sprite("sprites/watering_can.png")
    G.sprBird  = gfx.load_sprite("sprites/birdhouse.png")
  elseif tIdx == 3 and not G.sprCatTree then
    G.sprCatTree = gfx.load_sprite("sprites/cat_tree.png")
    G.sprBasket  = gfx.load_sprite("sprites/cat_basket.png")
    G.sprBlocks  = gfx.load_sprite("sprites/toy_blocks.png")
    G.sprRoboVac = gfx.load_sprite("sprites/robo_vac.png")
    G.sprVinyl   = gfx.load_sprite("sprites/record_player.png")
    G.sprRedSofa = gfx.load_sprite("sprites/red_sofa.png")
  elseif tIdx == 5 then
    if not G.sprRoboVac then G.sprRoboVac = gfx.load_sprite("sprites/robo_vac.png") end
  elseif tIdx == 4 and not G.sprLantern then
    G.sprLantern  = gfx.load_sprite("sprites/cat_lantern.png")
    G.sprOwl      = gfx.load_sprite("sprites/sleepy_owl.png")
    G.sprStarLamp = gfx.load_sprite("sprites/star_lamp.png")
  end

  if r3d ~= nil and tIdx == 6 and not G.R3H.spr.z6Ready then
    G.R3H.spr.z6Ready    = true
    G.R3H.spr.pano6      = gfx.load_sprite("sprites/pano_track6.png")
    G.R3H.spr.glider     = G.R3H.spr.glider or gfx.load_sprite("sprites/prop_glider.png")
    G.R3H.spr.treeRound  = gfx.load_sprite("sprites/prop_tree_round.png")
    G.R3H.spr.treePine   = gfx.load_sprite("sprites/prop_tree_pine.png")
    G.R3H.spr.bushFlower = gfx.load_sprite("sprites/prop_bush_flower.png")
    G.R3H.spr.lamp       = gfx.load_sprite("sprites/prop_lamp.png")
    G.R3H.spr.bench      = gfx.load_sprite("sprites/prop_bench.png")
    G.R3H.spr.flowerbox  = gfx.load_sprite("sprites/prop_flowerbox.png")
    G.R3H.spr.mower      = gfx.load_sprite("sprites/prop_mower.png")
    G.R3H.spr.ball       = gfx.load_sprite("sprites/prop_ball.png")
    G.R3H.spr.sandball   = gfx.load_sprite("sprites/prop_sandball.png")
    G.R3H.spr.beetle     = gfx.load_sprite("sprites/prop_beetle.png")
    G.R3H.spr.ducks      = gfx.load_sprite("sprites/prop_ducks.png")
    G.R3H.spr.reed       = gfx.load_sprite("sprites/prop_reed.png")
    G.R3H.spr.carRed     = gfx.load_sprite("sprites/prop_car_parked.png")
    if G.R3H.spr.carRed then
      G.R3H.dupCars = {
        G.R3H.spr.carRed,
        gfx.recolor_paint(G.R3H.spr.carRed, 24, 144, 245),
        gfx.recolor_paint(G.R3H.spr.carRed, 28, 185, 84),
        gfx.recolor_paint(G.R3H.spr.carRed, 245, 198, 22),
        gfx.recolor_paint(G.R3H.spr.carRed, 155, 89, 246),
      }
    end
  end

  if r3d ~= nil and tIdx == 7 and not G.R3H.spr.smReady then
    G.R3H.spr.smReady        = true
    G.R3H.spr.pano7          = nil
    G.R3H.spr.glider         = G.R3H.spr.glider or gfx.load_sprite("sprites/prop_glider.png")
    G.R3H.spr.smCart         = gfx.load_sprite("sprites/prop_sm_cart.png")
    G.R3H.spr.smCleaner      = gfx.load_sprite("sprites/prop_sm_cleaner.png")
    G.R3H.spr.smFish         = gfx.load_sprite("sprites/prop_sm_fish.png")
    G.R3H.spr.smFridge       = gfx.load_sprite("sprites/prop_sm_fridge.png")
    G.R3H.spr.smBoxes        = gfx.load_sprite("sprites/prop_sm_boxes.png")
    G.R3H.spr.smCheckout     = gfx.load_sprite("sprites/prop_sm_checkout.png")
    G.R3H.spr.smCans         = gfx.load_sprite("sprites/prop_sm_cans.png")
    G.R3H.spr.smCone         = gfx.load_sprite("sprites/prop_sm_cone.png")
    G.R3H.spr.smCashier      = gfx.load_sprite("sprites/prop_sm_cashier.png")
    G.R3H.spr.smFruit        = gfx.load_sprite("sprites/prop_sm_fruit.png")
    G.R3H.spr.smFishmonger   = gfx.load_sprite("sprites/prop_sm_fishmonger.png")
    G.R3H.spr.smShopper      = gfx.load_sprite("sprites/prop_sm_shopper.png")
    G.R3H.spr.smWallEntrance = gfx.load_sprite("sprites/wall_sm_entrance.png")
    G.R3H.spr.smWallStart    = gfx.load_sprite("sprites/wall_sm_banner_start.png")
    G.R3H.spr.smWallSnacks   = gfx.load_sprite("sprites/wall_sm_sign_snacks.png")
    G.R3H.spr.smWallFish     = gfx.load_sprite("sprites/wall_sm_sign_fish.png")
    G.R3H.spr.smWallMilk     = gfx.load_sprite("sprites/wall_sm_sign_milk.png")
    G.R3H.spr.smWallLager    = gfx.load_sprite("sprites/wall_sm_sign_lager.png")
    G.R3H.spr.smWallPromo    = gfx.load_sprite("sprites/wall_sm_sign_promo.png")
    G.R3H.spr.smWallPoster   = gfx.load_sprite("sprites/wall_sm_poster_ad.png")
  end
end

function G.spawnConfetti()
  local C = G.C
  G.confetti = {}
  local cols = { C.pink, C.amber, C.padCyan, C.green, C.orange, C.white }
  for i = 1, 36 do
    G.confetti[i] = {
      x = math.random(20, G.W - 20),
      y = math.random(-40, G.H),
      vy = math.random(42, 102),
      vx = math.random(-20, 20),
      ph = i * 0.73,
      col = cols[(i % #cols) + 1],
      sz = (i % 3 == 0) and 6 or ((i % 2 == 0) and 5 or 4),
    }
  end
end

function G.spawnFireworks()
  local C = G.C
  G.fireworks = {}
  local cols = { C.amber, C.pink, C.padCyan, C.green, C.gold, C.white }
  for i = 1, 6 do
    G.fireworks[i] = {
      x = 45 + ((i - 1) * 108) + math.random(-18, 18),
      y = 32 + (i % 2) * 34 + math.random(-8, 12),
      t = (i - 1) * 0.35,
      col = cols[(i % #cols) + 1],
    }
  end
end

function G.computeSortedRaceRanks()
  local list = {}
  for i = 1, #G.racers do list[i] = G.racers[i] end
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

function G.sortGpStandingsOrder()
  G.gpOrder = {}
  for i = 1, #G.gpDrivers do G.gpOrder[i] = G.gpDrivers[i] end
  table.sort(G.gpOrder, function(a, b)
    local ta, tb = G.gpTotals[a] or 0, G.gpTotals[b] or 0
    if ta ~= tb then return ta > tb end
    local ra, rb = G.gpLastRank[a] or 9, G.gpLastRank[b] or 9
    if ra ~= rb then return ra < rb end
    if a == G.selDriver and b ~= G.selDriver then return true end
    if b == G.selDriver and a ~= G.selDriver then return false end
    return a < b
  end)
end

-- ---------------------------------------------------------------------------
-- Runden: Vorgabe je Strecke (config.lua) oder feste Wahl im Menue, nie unter 2
-- ---------------------------------------------------------------------------
G.MIN_LAPS, G.MAX_LAPS = 2, 9

--- Rundenzahl fuer Strecke/Tempostufe nach aktueller Einstellung.
function G.lapsFor(track, tier)
  if (G.lapMode or 0) >= G.MIN_LAPS then return G.clamp(G.lapMode, G.MIN_LAPS, G.MAX_LAPS) end
  local t = G.TRACKS[track or G.trackIdx]
  local l = t and t.laps
  return G.clamp(l and l[tier or G.speedTier] or 3, G.MIN_LAPS, G.MAX_LAPS)
end

--- Setzt die Rundenzahl fuer das startende Rennen (im WLAN gibt sie der Host vor).
function G.applyLaps(fromHost)
  G.TOTAL_LAPS = G.clamp(fromHost or G.lapsFor(G.trackIdx, G.speedTier), G.MIN_LAPS, G.MAX_LAPS)
end

--- Schaltet die Rundenwahl weiter: AUTO, 2, 3 ... 9.
function G.cycleLapMode(dir)
  local m = G.lapMode or 0
  if (dir or 1) > 0 then
    m = (m == 0) and G.MIN_LAPS or ((m >= G.MAX_LAPS) and 0 or m + 1)
  else
    m = (m == 0) and G.MAX_LAPS or ((m <= G.MIN_LAPS) and 0 or m - 1)
  end
  G.lapMode = m
  game.save_kv("laps", m)
end

--- Abschnitt des Rennens fuer Strecken-Ereignisse: 1 = erste, 3 = letzte, 2 = alle dazwischen.
--- So passiert auf Strecke 9 bis 12 bei jeder Rundenzahl alles, das Finale immer am Schluss.
--- Zweiter Wert: true bei nur 2 Runden. Dann gibt es keine Mitte, und das Finale bringt deren
--- Ereignisse gleich mit.
function G.lapStage(lap)
  if lap >= G.TOTAL_LAPS then return 3, G.TOTAL_LAPS <= 2 end
  return (lap <= 1) and 1 or 2, false
end

--- Bestzeiten stehen als "Zeit fuer 3 Runden" im Speicher (so waren es frueher alle Rennen).
--- Angezeigt wird der Rundenschnitt, damit Rennen verschiedener Laenge vergleichbar bleiben.
function G.lapAvg(finishTime) return (finishTime or 0) / math.max(1, G.TOTAL_LAPS) end

function G.bestLapAvg(track, tier)
  return (G.bestTenths[track] and G.bestTenths[track][tier or G.speedTier] or 0) / 30.0
end

function G.finishMenuSave()
  local pl = G.MP.localPlayer()
  if not pl then return end
  local t10 = math.floor(G.lapAvg(pl.finishTime) * 30 + 0.5)
  local prevBest = G.bestTenths[G.trackIdx][G.speedTier]
  if t10 > 0 and (prevBest == 0 or t10 < prevBest) then
    G.bestTenths[G.trackIdx][G.speedTier] = t10
    game.save_kv("best_" .. G.trackIdx .. "_" .. G.speedTier, t10)
  end
  local score = math.max(100, (7 - pl.rank) * 500 + G.speedTier * 150 + G.trackIdx * 100)
  game.save_score(score)
end

-- R3H Geometry & Sprite Sort Helpers
local R3H = G.R3H
R3H.sprCmp = function(a, b)
  if a.d2 ~= b.d2 then return a.d2 > b.d2 end
  return a.id < b.id
end
function R3H.pushSpr(sid, kind, obj, wx, wy, wz, d2, groundY, segIdx, relYaw3d, flip, revBlink)
  local n = R3H.sprN + 1
  R3H.sprN = n
  local t = R3H.sprPool[n]
  if not t then
    t = {}
    R3H.sprPool[n] = t
  end
  t.id = sid; t.kind = kind; t.obj = obj
  t.wx = wx; t.wy = wy; t.wz = wz; t.d2 = d2
  t.groundY = groundY; t.segIdx = segIdx
  t.relYaw3d = relYaw3d; t.flip = flip; t.revBlink = revBlink
  R3H.sprList[n] = t
end
function R3H.endSpr()
  local list = R3H.sprList
  local n = R3H.sprN
  for i = #list, n + 1, -1 do list[i] = nil end
  if n > 1 then table.sort(list, R3H.sprCmp) end
  return list
end
function R3H.addProp(spr, wx, wy, wz, h, maxD, flip)
  if not spr then return end
  if G.ROUTES.crosses(wx, wz, wx, wz, wy, wy, 0.8) then return end   -- keine Deko mitten auf einer Abkuerzung
  if G.FOLK.place(spr, wx, wy, wz, h, maxD, flip) then return end   -- wird von nahem zur 3D-Figur
  if G.M3.addScenery(spr, wx, wy, wz, h, maxD) then return end   -- auf starken Geraeten als echtes 3D-Modell
  if r3d and r3d.add_prop then
    r3d.add_prop(spr, wx, wy, wz, h, maxD or 130.0, flip and true or false)
  else
    local d = maxD or 130.0
    R3H.props[#R3H.props + 1] = { spr = spr, wx = wx, wy = wy, wz = wz, h = h, flip = flip, maxD2 = d * d }
  end
end

R3H.TEX = {
  ASPHALT   = 1,  LAWN     = 2,  SAND     = 3,  WATER   = 4,
  WOOD      = 5,  FACADE   = 6,  ROOF_BRN = 7,  ROOF_RED = 8,
  CONCRETE  = 9,  HEDGE    = 10, PARQUET  = 11, RUG     = 12,
  SOFA_RED  = 13, BOOKS    = 14, TILES    = 15, TURBO   = 16,
  -- Track-local aliases (reuse unused slots cleanly inside 16-slot limit)
  PUDDLE    = 12,
  CONVEYOR  = 13,
  ICE       = 14,
}

function R3H.initTextures(mode)
  if not (r3d and r3d.gen_tex) then return end
  local TEX = R3H.TEX
  if mode == "supermarkt" then
    local function loadTex(slot, path, preset, cA, cB)
      if not (r3d.load_tex and r3d.load_tex(slot, path)) then
        r3d.gen_tex(slot, preset, cA, cB)
      end
    end
    loadTex(TEX.ASPHALT,  "sprites/tex_sm_floor.png",  "tiles",    gfx.rgb(236,232,222), gfx.rgb(224,218,208))
    loadTex(TEX.LAWN,     "sprites/tex_sm_ceil.png",   "tiles",    gfx.rgb(232,236,242), gfx.rgb(214,220,228))
    r3d.gen_tex(TEX.SAND,     "tiles",         gfx.rgb(212,236,246), gfx.rgb(174,218,238))
    r3d.gen_tex(TEX.WATER,    "water_ripple",  gfx.rgb(24,104,214),  gfx.rgb(112,216,255))
    r3d.gen_tex(TEX.WOOD,     "wood",          gfx.rgb(188,136,80),  gfx.rgb(148,102,54))
    loadTex(TEX.FACADE,   "sprites/tex_sm_shelf.png",  "facade",   gfx.rgb(238,242,248), gfx.rgb(74,116,164))
    loadTex(TEX.ROOF_BRN, "sprites/tex_sm_fridge.png", "tiles",    gfx.rgb(186,230,253), gfx.rgb(120,168,198))
    loadTex(TEX.ROOF_RED, "sprites/tex_sm_awning.png", "checker",  gfx.rgb(14,142,206),  gfx.rgb(246,250,255))
    r3d.gen_tex(TEX.CONCRETE, "concrete",      gfx.rgb(86,96,110),   gfx.rgb(68,78,90))
    loadTex(TEX.HEDGE,    "sprites/tex_sm_pallet.png", "wood",     gfx.rgb(202,150,92),  gfx.rgb(240,114,24))
    r3d.gen_tex(TEX.PARQUET,  "parquet",       gfx.rgb(214,180,134), gfx.rgb(194,158,112))
    r3d.gen_tex(TEX.PUDDLE,   "water_ripple",  gfx.rgb(24,104,214),  gfx.rgb(125,222,255))
    r3d.gen_tex(TEX.CONVEYOR, "conveyor",      gfx.rgb(38,44,56),    gfx.rgb(250,204,21))
    r3d.gen_tex(TEX.ICE,      "ice_tile",      gfx.rgb(186,230,253), gfx.rgb(125,211,252))
    r3d.gen_tex(TEX.TILES,    "tiles",         gfx.rgb(236,238,242), gfx.rgb(206,214,224))
    r3d.gen_tex(TEX.TURBO,    "turbo_chevron", gfx.rgb(249,115,22),  gfx.rgb(250,204,21))
    if r3d.set_tex_scroll then
      r3d.set_tex_scroll(TEX.WATER,    0.35, 0.16)
      r3d.set_tex_scroll(TEX.PUDDLE,   0.25, 0.12)
      r3d.set_tex_scroll(TEX.CONVEYOR, 0.0, 1.80)
      r3d.set_tex_scroll(TEX.TURBO,    0.0, 2.60)
    end
    G.LIQUID.set(TEX.WATER, "basin")
  elseif mode == "outing" then
    r3d.gen_tex(TEX.ASPHALT,  "asphalt",       gfx.rgb(108,118,132), gfx.rgb(86,96,110))
    r3d.gen_tex(TEX.LAWN,     "lawn",          gfx.rgb(98,168,70),   gfx.rgb(82,148,58))
    r3d.gen_tex(TEX.SAND,     "sand",          gfx.rgb(234,202,126), gfx.rgb(214,180,104))
    r3d.gen_tex(TEX.WATER,    "water",         gfx.rgb(44,142,222),  gfx.rgb(78,178,244))
    r3d.gen_tex(TEX.WOOD,     "wood",          gfx.rgb(184,132,78),  gfx.rgb(148,100,56))
    r3d.gen_tex(TEX.FACADE,   "facade",        gfx.rgb(234,230,222), gfx.rgb(54,84,122))
    r3d.gen_tex(TEX.ROOF_BRN, "roof",          gfx.rgb(120,86,74),   gfx.rgb(92,64,54))
    r3d.gen_tex(TEX.ROOF_RED, "roof",          gfx.rgb(176,80,62),   gfx.rgb(142,60,46))
    r3d.gen_tex(TEX.CONCRETE, "concrete",      gfx.rgb(78,86,98),    gfx.rgb(62,70,82))
    r3d.gen_tex(TEX.HEDGE,    "hedge",         gfx.rgb(58,128,50),   gfx.rgb(44,104,40))
    r3d.gen_tex(TEX.PARQUET,  "parquet",       gfx.rgb(214,180,134), gfx.rgb(194,158,112))
    r3d.gen_tex(TEX.PUDDLE,   "water_ripple",  gfx.rgb(24,104,214),  gfx.rgb(125,222,255))
    r3d.gen_tex(TEX.SOFA_RED, "sofa",          gfx.rgb(185,28,28),   gfx.rgb(142,20,24))
    r3d.gen_tex(TEX.BOOKS,    "bookshelf",     gfx.rgb(238,242,248), gfx.rgb(180,190,206))
    r3d.gen_tex(TEX.TILES,    "tiles",         gfx.rgb(202,198,190), gfx.rgb(178,174,166))
    r3d.gen_tex(TEX.TURBO,    "turbo_chevron", gfx.rgb(249,115,22),  gfx.rgb(250,204,21))
    if r3d.set_tex_scroll then
      r3d.set_tex_scroll(TEX.WATER,  0.42, 0.14)
      r3d.set_tex_scroll(TEX.PUDDLE, 0.25, 0.10)
      r3d.set_tex_scroll(TEX.TURBO,  0.0, 2.50)
    end
    G.LIQUID.set(TEX.WATER, "river")
  else
    r3d.gen_tex(TEX.ASPHALT,  "asphalt",       gfx.rgb(108,118,132), gfx.rgb(86,96,110))
    r3d.gen_tex(TEX.LAWN,     "lawn",          gfx.rgb(98,168,70),   gfx.rgb(82,148,58))
    r3d.gen_tex(TEX.SAND,     "water_ripple",  gfx.rgb(24,104,214),  gfx.rgb(125,222,255)) -- Slot 3 als PUDDLE im Wohnzimmer!
    r3d.gen_tex(TEX.WATER,    "water",         gfx.rgb(44,142,222),  gfx.rgb(78,178,244))
    r3d.gen_tex(TEX.WOOD,     "wood",          gfx.rgb(184,132,78),  gfx.rgb(148,100,56))
    r3d.gen_tex(TEX.FACADE,   "facade",        gfx.rgb(234,230,222), gfx.rgb(54,84,122))
    r3d.gen_tex(TEX.ROOF_BRN, "roof",          gfx.rgb(120,86,74),   gfx.rgb(92,64,54))
    r3d.gen_tex(TEX.ROOF_RED, "roof",          gfx.rgb(176,80,62),   gfx.rgb(142,60,46))
    r3d.gen_tex(TEX.CONCRETE, "concrete",      gfx.rgb(78,86,98),    gfx.rgb(62,70,82))
    r3d.gen_tex(TEX.HEDGE,    "hedge",         gfx.rgb(58,128,50),   gfx.rgb(44,104,40))
    r3d.gen_tex(TEX.PARQUET,  "parquet",       gfx.rgb(214,180,134), gfx.rgb(194,158,112))
    r3d.gen_tex(TEX.RUG,      "rug",           gfx.rgb(214,116,116), gfx.rgb(238,198,118))
    r3d.gen_tex(TEX.SOFA_RED, "sofa",          gfx.rgb(185,28,28),   gfx.rgb(142,20,24))
    r3d.gen_tex(TEX.BOOKS,    "bookshelf",     gfx.rgb(238,242,248), gfx.rgb(180,190,206))
    r3d.gen_tex(TEX.TILES,    "tiles",         gfx.rgb(202,198,190), gfx.rgb(178,174,166))
    r3d.gen_tex(TEX.TURBO,    "turbo_chevron", gfx.rgb(249,115,22),  gfx.rgb(250,204,21))
    if r3d.set_tex_scroll then
      r3d.set_tex_scroll(TEX.WATER, 0.42, 0.14)
      r3d.set_tex_scroll(3,         0.25, 0.10)
      r3d.set_tex_scroll(TEX.TURBO, 0.0, 2.50)
    end
  end
end

function R3H.addBoxTex(x0,y0,z0, x1,y1,z1, cT,cX,cZ,cB, maxD, mask, flg, tT,tS, uvS)
  if r3d.add_box_tex then
    r3d.add_box_tex(x0,y0,z0, x1,y1,z1, cT,cX,cZ,cB, maxD, mask, flg, tT or 0, tS or 0, uvS or 0.06)
  else
    r3d.add_box(x0,y0,z0, x1,y1,z1, cT,cX,cZ,cB, maxD, mask, flg)
  end
end

function R3H.addQuadTex(x1,y1,z1, x2,y2,z2, x3,y3,z3, x4,y4,z4, col, maxD, flg, texId, us, vs)
  if r3d.add_quad_tex and texId and texId > 0 then
    r3d.add_quad_tex(x1,y1,z1, x2,y2,z2, x3,y3,z3, x4,y4,z4, col, maxD, flg, texId, us or 1.0, vs or 1.0)
  else
    r3d.add_quad(x1,y1,z1, x2,y2,z2, x3,y3,z3, x4,y4,z4, col, maxD, flg)
  end
end

local STOREY = 9.1         -- uebliche Hoehe eines Stockwerks
local STOREYS_IN_TEX = 2   -- so viele Fensterreihen (und Fenster nebeneinander) hat TEX.FACADE
local PLINTH = 1.6         -- Sockel ohne Fenster

--- Vier Hauswaende aus ganzen Stockwerken, darunter ein glatter Sockel: So steckt keine Fensterreihe im Boden.
-- floorAt: Hoehe, auf der ein Stockwerk beginnen muss (Balkon); sonst beginnt das unterste gleich ueber dem Sockel.
local function houseWalls(x0, z0, x1, z1, wallH, wallCol, wallSh, plinthCol, maxD, floorAt)
  local from = floorAt or PLINTH
  local storey = (wallH - from) / math.max(1, math.floor((wallH - from) / STOREY + 0.5))
  local base = from
  while base - storey >= PLINTH do base = base - storey end
  local rows = (wallH - base) / storey / STOREYS_IN_TEX
  local o = 0.12                                                    -- der Sockel steht etwas vor
  local function wall(ax, az, bx, bz, nx, nz, col)                  -- von aussen gesehen von a nach b
    local cols = (math.abs(bx - ax) + math.abs(bz - az)) * 0.055
    R3H.addQuadTex(ax, wallH, az, bx, wallH, bz, bx, base, bz, ax, base, az, col, maxD, 0, R3H.TEX.FACADE, cols, rows)
    G.NIGHT.wall(ax, az, bx, bz, nx, nz, base, wallH, storey)
    local px, pz, qx, qz = ax + (nx - nz) * o, az + (nz + nx) * o, bx + (nx + nz) * o, bz + (nz - nx) * o
    r3d.add_quad(px, base, pz, qx, base, qz, qx, 0, qz, px, 0, pz, plinthCol, maxD, 1)
    r3d.add_quad(ax, base, az, bx, base, bz, qx, base, qz, px, base, pz, plinthCol, maxD, 1)
  end
  wall(x0, z1, x0, z0, -1, 0, wallSh)
  wall(x1, z0, x1, z1, 1, 0, wallSh)
  wall(x0, z0, x1, z0, 0, -1, wallCol)
  wall(x1, z1, x0, z1, 0, 1, wallCol)
  r3d.add_box(x0, 0.0, z0, x1, wallH, z1, wallCol, wallCol, wallCol, wallCol, maxD, 0, 0)     -- unsichtbar, nur als Hindernis (VERGE.watch)
end

function R3H.addPitchedHouse(x0, z0, x1, z1, wallH, roofH, wallCol, wallSh, concDk, roofCol, roofColD, roofTex, gableAxis, maxD, floorAt)
  local TEX = R3H.TEX
  houseWalls(x0, z0, x1, z1, wallH, wallCol, wallSh, wallSh, maxD, floorAt)
  local ov = 2.4
  if r3d.add_tri then
    if gableAxis == "x" then
      local mz = (z0 + z1) * 0.5
      local ry = wallH + roofH
      R3H.addQuadTex(x0-ov,wallH,z0-ov, x1+ov,wallH,z0-ov, x1+ov,ry,mz, x0-ov,ry,mz, roofCol,  maxD, 1, roofTex, 4.0, 2.0)
      R3H.addQuadTex(x0-ov,ry,mz, x1+ov,ry,mz, x1+ov,wallH,z1+ov, x0-ov,wallH,z1+ov, roofColD, maxD, 1, roofTex, 4.0, 2.0)
      r3d.add_tri(x0,wallH,z0, x0,wallH,z1, x0,ry,mz, wallSh, maxD, 1)
      r3d.add_tri(x1,wallH,z0, x1,wallH,z1, x1,ry,mz, wallSh, maxD, 1)
    else
      local mx = (x0 + x1) * 0.5
      local ry = wallH + roofH
      R3H.addQuadTex(x0-ov,wallH,z0-ov, mx,ry,z0-ov, mx,ry,z1+ov, x0-ov,wallH,z1+ov, roofCol,  maxD, 1, roofTex, 2.0, 4.0)
      R3H.addQuadTex(mx,ry,z0-ov, x1+ov,wallH,z0-ov, x1+ov,wallH,z1+ov, mx,ry,z1+ov, roofColD, maxD, 1, roofTex, 2.0, 4.0)
      r3d.add_tri(x0,wallH,z0, x1,wallH,z0, mx,ry,z0, wallCol, maxD, 1)
      r3d.add_tri(x0,wallH,z1, x1,wallH,z1, mx,ry,z1, wallCol, maxD, 1)
    end
  else
    R3H.addBoxTex(x0-ov, wallH, z0-ov, x1+ov, wallH + roofH, z1+ov, roofCol, roofColD, roofCol, roofColD, maxD, 61, 0, roofTex, roofTex, 0.08)
  end
end

return G
