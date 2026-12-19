local G = {
  W = 640,
  H = 332,
  NUM_SEGS = 400,
  SEG_LEN = 135,
  TRACK_LEN = 400 * 135,
  TOTAL_LAPS = 3,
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
  sprCeremony = {},
  sprBody = {}, sprBodySoft = {}, sprBodyTurn = {}, sprBodyDrift = {}, sprBodySide = {}, sprBodyFrontTurn = {}, sprBodyFront = {},
  sprBodyLip = {}, sprBodySoftLip = {}, sprBodyTurnLip = {}, sprBodyDriftLip = {}, sprBodySideLip = {}, sprBodyFrontTurnLip = {}, sprBodyFrontLip = {},
  racerKartSpr = {},
  sprBg = {},

  -- Runtime state
  state = "menu", -- menu | garage | mp_lobby | countdown | race | finish | gp_standings | podium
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
  f1GearMode = 3,   -- 1=A: 4G ENG, 2=B: 4G SPORT, 3=C: 5G F1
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
  gpBestPts = { 0, 0, 0 },
  gpBestMedal = { 0, 0, 0 },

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
  balGlide = false,            -- Gleitschirm bei einem Rampensprung (seg.ballistic) offen
  balFlight = nil,             -- Sekunden seit Verlassen der Rampenkante (nil = kein Rampenflug)
  BAL_GLIDE_DELAY = 0.40,      -- so lange nach dem Absprung oeffnet der Schirm
  ALL_BOX_SLOTS = { 1, 2, 3 }, -- Standard-Spuren der Item-Boxen (seg.boxSlots schraenkt ein)
  gliderDustTimer = 0,
  airAlt = 0, airVy = 0, airPitch = 0, airRoll = 0, gliderOpen = 0,
  fallTimer = 0, fallSide = 0, fallDropY = 0, fallVy = 0, fallZ = 0,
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

  -- Drift / Hop / Input
  hopZ = 0, hopVz = 0,
  drifting = false, driftDir = 0, driftCharge = 0, driftSource = "none",
  driftHopArmed = 0, driftHopAge = 0,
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
  lastHudRank = -1,

  R3H = { props = {}, spr = {}, dupCars = {}, lookTy = 0.0, sprList = {}, sprPool = {}, sprN = 0 },
  MP = {},
}

function G.clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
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

function G.getKartPerf(kIdx)
  local krt = G.KARTS[kIdx]
  local st = (krt and krt.stats) or {3, 3, 3, 3}
  return {
    spdMul = 1.0 + (st[1] - 3) * 0.035,
    accMul = 1.0 + (st[2] - 3) * 0.08,
    hndMul = 1.0 + (st[3] - 3) * 0.07,
    offCap = 0.38 + (st[4] - 3) * 0.06,
  }
end

local KART_SLOT_ANGS = {
  { "rear",      "sprBody"          },
  { "soft",      "sprBodySoft"      },
  { "turn",      "sprBodyTurn"      },
  { "drift",     "sprBodyDrift"     },
  { "side",      "sprBodySide"      },
  { "frontTurn", "sprBodyFrontTurn" },
  { "front",     "sprBodyFront"     },
}

local function freeSprSlot(s)
  if s and gfx.free_sprite then gfx.free_sprite(s) end
  return nil
end

function G.refreshKartSlot(slot, kartIdx, colIdx)
  local cur = G.racerKartSpr[slot]
  if cur and cur.kartIdx == kartIdx and cur.colIdx == colIdx and cur.rear then
    return
  end
  cur = cur or {}
  local reuse = (cur.owned == true)
  if colIdx == 1 then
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
    end
    cur.owned = true
  end
  cur.kartIdx = kartIdx
  cur.colIdx  = colIdx
  G.racerKartSpr[slot] = cur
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
  elseif angleKey == "soft" then
    return ks.soft or ks.turn or ks.rear,
           G.sprDrvSoft[drvIdx] or G.sprDrvTurn[drvIdx] or G.sprDrv[drvIdx],
           ks.softLip or ks.turnLip or ks.rearLip
  end
  return ks.rear, G.sprDrv[drvIdx], ks.rearLip
end

local SPIN_RING = {
  { "rear",       false },
  { "soft",       false },
  { "turn",       false },
  { "drift",      false },
  { "side",       false },
  { "front_turn", false },
  { "front",      false },
  { "front_turn", true  },
  { "side",       true  },
  { "drift",      true  },
  { "turn",       true  },
  { "soft",       true  },
}

function G.selectKartAngle(r, now, relYaw3d)
  if r.spinTimer > 0 then
    local st = (math.floor(now * 24) % 12) + 1
    local pair = SPIN_RING[st]
    return pair[1], pair[2], 0
  end
  if r.isPlayer and G.drifting and G.driftDir ~= 0 then
    return "drift", (G.driftDir < 0), G.driftDir * 2.2
  end
  if (not r.isPlayer) and relYaw3d ~= nil then
    local ang = relYaw3d + (r.steerVis or 0) * 0.28
    while ang > math.pi do ang = ang - 2 * math.pi end
    while ang < -math.pi do ang = ang + 2 * math.pi end
    if r.aiDrifting and (r.aiDriftDir or 0) ~= 0 and math.abs(relYaw3d) < 1.2 then
      return "drift", (r.aiDriftDir < 0), r.aiDriftDir * 1.9
    end
    local a = math.abs(ang)
    local flip = (ang < 0)
    local drvLean = G.clamp((r.steerVis or 0), -1.0, 1.0) * 1.4
    if a < 0.16 then
      return "rear", false, drvLean
    elseif a < 0.48 then
      return "soft", flip, drvLean
    elseif a < 0.84 then
      return "turn", flip, drvLean
    elseif a < 1.26 then
      return "drift", flip, drvLean
    elseif a < 1.92 then
      return "side", flip, 0
    elseif a < 2.68 then
      return "front_turn", flip, 0
    end
    return "front", false, 0
  end
  if (not r.isPlayer) and r.aiDrifting and (r.aiDriftDir or 0) ~= 0 then
    return "drift", (r.aiDriftDir < 0), r.aiDriftDir * 1.9
  end
  local tv = r.steerVis or 0
  local atv = math.abs(tv)
  local flip = (tv < 0)
  local drvLean = G.clamp(tv, -1.0, 1.0) * 1.8
  if atv >= 0.88 then
    return "drift", flip, drvLean
  elseif atv >= 0.46 then
    return "turn", flip, drvLean
  elseif atv >= 0.14 then
    return "soft", flip, drvLean
  end
  return "rear", false, drvLean
end

function G.drawModularKart2D(kartSlot, drvIdx, cx, bottomY, scale, lean, clipY, angleKey, flip, drvLeanExtra)
  local spB, spD, spL = G.getModularAngleSprites(kartSlot, drvIdx, angleKey)
  if not spB then return end
  local dLean = lean + (drvLeanExtra or 0)
  gfx.sprite_3d(spB, cx, bottomY, scale, lean, clipY, flip)
  if spD then gfx.sprite_3d(spD, cx, bottomY, scale, dLean, clipY, flip) end
  if spL then gfx.sprite_3d(spL, cx, bottomY, scale, lean, clipY, flip) end
end

function G.ensurePodiumSprite(drv)
  if not drv or not G.DRIVERS[drv] then return nil end
  if not G.sprPodium[drv] then
    G.sprPodium[drv] = gfx.load_sprite(G.DRIVERS[drv].podiumFile)
  end
  return G.sprPodium[drv] or G.sprDrv[drv]
end

function G.isCatDriver(drvIdx)
  local d = drvIdx and G.DRIVERS[drvIdx]
  if not d then return false end
  return d.id == "lola" or d.id == "snuggles" or d.id == "orange"
end

function G.ensureCeremonyAssets(isGp)
  G.sprCeremony = G.sprCeremony or {}
  if not G.sprCeremony.duckAngry then
    G.sprCeremony.duckAngry = gfx.load_sprite("sprites/podium_duck_angry.png")
  end
  if not G.sprCeremony.duckEnvy then
    G.sprCeremony.duckEnvy = gfx.load_sprite("sprites/podium_duck_envy.png")
  end
  if isGp then
    if not G.sprCeremony.standCheer then
      G.sprCeremony.standCheer = gfx.load_sprite("sprites/podium_stand_cheer.png")
    end
    if not G.sprCeremony.standBoo then
      G.sprCeremony.standBoo = gfx.load_sprite("sprites/podium_stand_boo.png")
    end
  end
end

function G.unloadUnusedTrackAssets(nextIdx)
  if r3d and r3d.set_sky_pano then r3d.set_sky_pano(nil) end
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
    G.R3H.spr.smReady     = true
    G.R3H.spr.pano7       = gfx.load_sprite("sprites/pano_track7.png")
    G.R3H.spr.glider      = G.R3H.spr.glider or gfx.load_sprite("sprites/prop_glider.png")
    G.R3H.spr.smCart      = gfx.load_sprite("sprites/prop_sm_cart.png")
    G.R3H.spr.smCleaner   = gfx.load_sprite("sprites/prop_sm_cleaner.png")
    G.R3H.spr.smFish      = gfx.load_sprite("sprites/prop_sm_fish.png")
    G.R3H.spr.smFridge    = gfx.load_sprite("sprites/prop_sm_fridge.png")
    G.R3H.spr.smBoxes     = gfx.load_sprite("sprites/prop_sm_boxes.png")
    G.R3H.spr.smCheckout  = gfx.load_sprite("sprites/prop_sm_checkout.png")
    G.R3H.spr.smCans      = gfx.load_sprite("sprites/prop_sm_cans.png")
    G.R3H.spr.smCone      = gfx.load_sprite("sprites/prop_sm_cone.png")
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

function G.finishMenuSave()
  local pl = G.MP.localPlayer()
  if not pl then return end
  local t10 = math.floor(pl.finishTime * 10 + 0.5)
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
    r3d.gen_tex(TEX.ASPHALT,  "tiles",         gfx.rgb(226,232,240), gfx.rgb(198,210,224))
    r3d.gen_tex(TEX.LAWN,     "tiles",         gfx.rgb(246,242,232), gfx.rgb(226,218,204))
    r3d.gen_tex(TEX.SAND,     "tiles",         gfx.rgb(212,236,246), gfx.rgb(174,218,238))
    r3d.gen_tex(TEX.WATER,    "water_ripple",  gfx.rgb(24,104,214),  gfx.rgb(112,216,255))
    r3d.gen_tex(TEX.WOOD,     "wood",          gfx.rgb(188,136,80),  gfx.rgb(148,102,54))
    r3d.gen_tex(TEX.FACADE,   "facade",        gfx.rgb(238,242,248), gfx.rgb(74,116,164))
    r3d.gen_tex(TEX.ROOF_BRN, "wood",          gfx.rgb(196,150,94),  gfx.rgb(156,112,62))
    r3d.gen_tex(TEX.ROOF_RED, "checker",       gfx.rgb(239,68,68),   gfx.rgb(254,242,242))
    r3d.gen_tex(TEX.CONCRETE, "concrete",      gfx.rgb(86,96,110),   gfx.rgb(68,78,90))
    r3d.gen_tex(TEX.HEDGE,    "checker",       gfx.rgb(34,197,94),   gfx.rgb(250,204,21))
    r3d.gen_tex(TEX.PARQUET,  "parquet",       gfx.rgb(214,180,134), gfx.rgb(194,158,112))
    r3d.gen_tex(TEX.PUDDLE,   "water_ripple",  gfx.rgb(24,104,214),  gfx.rgb(125,222,255))
    r3d.gen_tex(TEX.CONVEYOR, "conveyor",      gfx.rgb(38,44,56),    gfx.rgb(250,204,21))
    r3d.gen_tex(TEX.ICE,      "ice_tile",      gfx.rgb(186,230,253), gfx.rgb(125,211,252))
    r3d.gen_tex(TEX.TILES,    "tiles",         gfx.rgb(236,238,242), gfx.rgb(206,214,224))
    r3d.gen_tex(TEX.TURBO,    "turbo_chevron", gfx.rgb(249,115,22),  gfx.rgb(250,204,21))
    if r3d.set_tex_scroll then
      r3d.set_tex_scroll(TEX.WATER,    0.35, 0.16)
      r3d.set_tex_scroll(TEX.PUDDLE,   0.25, 0.12)
      r3d.set_tex_scroll(TEX.CONVEYOR, 0.0, -1.80)
      r3d.set_tex_scroll(TEX.TURBO,    0.0, -2.60)
    end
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
      r3d.set_tex_scroll(TEX.TURBO,  0.0, -2.50)
    end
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
      r3d.set_tex_scroll(TEX.TURBO, 0.0, -2.50)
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

function R3H.addPitchedHouse(x0, z0, x1, z1, wallH, roofH, wallCol, wallSh, concDk, roofCol, roofColD, roofTex, gableAxis, maxD)
  local TEX = R3H.TEX
  R3H.addBoxTex(x0, 0.0, z0, x1, wallH, z1, wallCol, wallSh, wallCol, concDk, maxD, 60, 0, 0, TEX.FACADE, 0.055)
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
