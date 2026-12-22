return function(G)
  local PHYS = {}
  G.PHYS = PHYS

  local function emitWallBump(r, hitSide, isHard, isPlayer)
    local sg = G.segs[(math.floor(r.z / G.SEG_LEN) % G.NUM_SEGS) + 1]
    local wL = (sg and type(sg.wallL) == "number") and sg.wallL or 1.05
    local wR = (sg and type(sg.wallR) == "number") and sg.wallR or 1.05
    if hitSide < 0 then r.x = -wL + 0.06 else r.x = wR - 0.06 end
    if (r.wallBumpCd or 0) > 0 then
      r.relYaw = G.clamp((r.relYaw or 0) * 0.5 - hitSide * 0.05, -0.5, 0.5)
      return
    end
    r.wallBumpCd = 0.22
    r.relYaw = G.clamp(-(r.relYaw or 0) * 0.28 - hitSide * 0.14, -0.45, 0.45)
    r.wallSparkTimer = 0.26
    r.wallSparkSide  = hitSide
    if r.shieldTimer and r.shieldTimer > 0 then
      r.speed = r.speed * 0.94
      r.squashY = 0.10
    else
      r.speed = r.speed * (isHard and 0.76 or 0.88)
      r.squashY = isHard and 0.18 or 0.10
    end
    if isPlayer then
      if G.PROG then G.PROG.onWallHit() end
      G.camShake = math.max(G.camShake or 0, isHard and 0.26 or 0.12)
      if isHard then
        G.releaseDrift(false)
        sfx.play("bump")
        G.spawnEmote(r, "alert", 0.95)
        if G.raceTime > 1.5 then
          G.showBubble(G.trackQuip(r.drv, "wall"), 1.2, G.C.orange)
        end
      else
        sfx.play("click")
      end
    end
  end

  function G.releaseDrift(grantBoost)
    local pl = G.MP.localPlayer()
    if grantBoost and pl then
      if G.driftCharge >= 1.60 then
        pl.boostTimer = math.max(pl.boostTimer, 2.20)
        pl.squashY = -0.18
        G.driftPopTimer = 0.26
        G.driftPopCol = G.C.gold
        sfx.play("boost")
        G.spawnEmote(pl, "star", 1.1)
        G.showBubble("SUPER-DRIFT TURBO!", 1.4, G.C.amber)
        if G.PROG then G.PROG.onDriftBoost(true) end
      elseif G.driftCharge >= 0.70 then
        pl.boostTimer = math.max(pl.boostTimer, 1.40)
        pl.squashY = -0.14
        G.driftPopTimer = 0.22
        G.driftPopCol = G.C.orange
        sfx.play("boost")
        G.spawnEmote(pl, "star", 0.85)
        G.showBubble("MINI-TURBO!", 1.2, G.C.blue)
        if G.PROG then G.PROG.onDriftBoost(false) end
      end
    end
    G.drifting = false
    G.driftDir = 0
    G.driftCharge = 0
    G.driftSource = "none"
    G.driftHopArmed = 0
    G.driftHopAge = 0
    G.driftNeutralTimer = 0
    G.driftCounterTimer = 0
  end

  function G.startDriftHop(src)
    if G.state ~= "race" then return end
    local pl = G.MP.localPlayer()
    if G.hopZ < 2 then
      G.hopVz = 310
      if pl then pl.squashY = -0.16 end
      sfx.play("hop")
    end
    G.driftHopArmed = 0.44
    G.driftHopAge = 0
    G.driftSource = src or "button"
  end

  function PHYS.giveRandomItem(r)
    if r.isPlayer and G.PROG and (G.PROG.devForceItem or 0) > 0 and G.PROG.DEV_ITEM_IDS then
      local fid = G.PROG.DEV_ITEM_IDS[G.PROG.devForceItem]
      if fid then r.item = fid; return end
    end
    local drvDef = r.drv and G.DRIVERS[r.drv]
    local dId = drvDef and drvDef.id or ""
    local roll = math.random(1, 100)
    -- Exklusive Spezialitems nur fuer Girl, Boy und Baby!
    if dId == "girl" and roll <= 44 then
      r.item = (roll <= 22) and "chi_wave" or "book_turbo"
      return
    elseif dId == "boy" and roll <= 44 then
      r.item = (roll <= 22) and "brick_trap" or "soccer_shot"
      return
    elseif dId == "baby" and roll <= 44 then
      r.item = (roll <= 22) and "paci_wave" or "bottle_boost"
      return
    end
    if r.rank >= 4 then
      if roll <= 34 then r.item = "star"
      elseif roll <= 62 then r.item = "boost"
      elseif roll <= 80 then r.item = "horn"
      else r.item = "yarn" end
    elseif r.rank == 1 then
      if roll <= 32 then r.item = "napf"
      elseif roll <= 60 then r.item = "shield"
      elseif roll <= 82 then r.item = "boost"
      else r.item = "horn" end
    else
      if roll <= 24 then r.item = "yarn"
      elseif roll <= 46 then r.item = "boost"
      elseif roll <= 64 then r.item = "shield"
      elseif roll <= 80 then r.item = "horn"
      elseif roll <= 92 then r.item = "star"
      else r.item = "napf" end
    end
  end

  function PHYS.useRacerItem(r, rIdx)
    if not r or not r.item or r.rouletteTimer > 0 or G.state ~= "race" then return end
    local it = r.item
    r.item = nil
    local isPl = r.isPlayer

    if it == "boost" then
      r.boostTimer = math.max(r.boostTimer, 3.10)
      r.squashY = -0.18
      sfx.play("boost")
      if isPl then
        G.spawnEmote(r, "star", 1.1)
        local bTxt = G.trackQuip(r.drv, "boost", (G.trackIdx == 1) and G.getQuip(r.drv, "boost") or G.TRACKS[G.trackIdx].boostTxt)
        G.showBubble(bTxt, 1.5, G.C.blue)
      end
    elseif it == "star" then
      r.starTimer = 6.0
      r.squashY = -0.20
      sfx.play("boost")
      if isPl then
        G.spawnEmote(r, "cheer", 1.3)
        G.showBubble(G.getQuip(r.drv, "star"), 1.7, G.C.gold)
      end
    elseif it == "shield" then
      r.shieldTimer = 14.0
      r.squashY = -0.14
      sfx.play("shield")
      if isPl then
        G.spawnEmote(r, "cheer", 1.1)
        G.showBubble("SUPER-KARTON-SCHILD! (1x Schutz)", 1.6, G.C.amber)
      end
    elseif it == "horn" then
      G.hornWaves[#G.hornWaves + 1] = { z = r.z, x = r.x, life = 0.45, maxLife = 0.45 }
      sfx.play("horn")
      local hitAny = false
      for j = 1, #G.racers do
        if j ~= rIdx then
          local other = G.racers[j]
          local dz = math.abs(other.z - r.z)
          if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
          if dz < 560 and math.abs(other.x - r.x) < 1.35 and other.starTimer <= 0 then
            if other.shieldTimer and other.shieldTimer > 0 then
              other.shieldTimer = 0
              other.blinkTimer = 0.9
            else
              other.spinTimer = 1.25
              other.speed = other.speed * 0.45
              G.spawnEmote(other, "dizzy", 1.2)
            end
            hitAny = true
            if isPl and G.PROG then G.PROG.onHornHit() end
            if isPl and G.MP.active and other.isRemote then G.MP.sendHit(j) end
          end
        end
      end
      -- Schockwelle zerstoert auch nahe Wollknaeuel!
      for yi = #G.yarns, 1, -1 do
        local y = G.yarns[yi]
        local dz = math.abs(y.z - r.z)
        if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
        if dz < 650 then table.remove(G.yarns, yi) end
      end
      if isPl then
        G.camShake = math.max(G.camShake or 0, 0.22)
        G.spawnEmote(r, "star", 1.0)
        G.showBubble(hitAny and "MIAU-HUPE!! ALLE WEGGEBLAST!" or "MIAU-HUPE!! KNALLER!", 1.5, G.C.gold)
      end
    elseif it == "napf" then
      local tz = (r.z - 140 + G.TRACK_LEN) % G.TRACK_LEN
      local tx = G.clamp(r.x, -0.85, 0.85)
      G.traps[#G.traps + 1] = { z = tz, x = tx, life = 18.0 }
      if isPl and G.MP.active then G.MP.sendItem("napf", tz, tx, 0) end
      if isPl then
        sfx.play("hop")
        G.showBubble("Trockenfutter? Iiih!", 1.5, G.C.orange)
      end
    elseif it == "yarn" then
      local bestIdx, bestDist = nil, 1e9
      for i = 1, #G.racers do
        if i ~= rIdx then
          local dz = (G.racers[i].z - r.z + G.TRACK_LEN) % G.TRACK_LEN
          if dz > 40 and dz < 16000 and dz < bestDist then
            bestDist = dz
            bestIdx = i
          end
        end
      end
      local yz = (r.z + 110) % G.TRACK_LEN
      G.yarns[#G.yarns + 1] = { z = yz, x = r.x, target = bestIdx, owner = rIdx, life = 5.5 }
      if isPl and G.MP.active then G.MP.sendItem("yarn", yz, r.x, bestIdx or 0) end
      if isPl then
        sfx.play("homing_launch")
        G.showBubble("Wollknaeuel los!", 1.3, G.C.pink)
      elseif bestIdx == G.MP.localSlot() then
        sfx.play("homing_warn")
      end
    elseif it == "chi_wave" then
      G.hornWaves[#G.hornWaves + 1] = { z = r.z, x = r.x, life = 0.50, maxLife = 0.50, col = G.C.gold }
      r.boostTimer = math.max(r.boostTimer, 1.35)
      r.squashY = -0.18
      sfx.play("horn")
      for j = 1, #G.racers do
        if j ~= rIdx then
          local other = G.racers[j]
          local dz = math.abs(other.z - r.z)
          if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
          if dz < 620 and math.abs(other.x - r.x) < 1.45 and other.starTimer <= 0 then
            if (other.shieldTimer or 0) > 0 then other.shieldTimer = 0; other.blinkTimer = 0.9
            else other.spinTimer = 1.25; other.speed = other.speed * 0.45; G.spawnEmote(other, "dizzy", 1.2) end
            if isPl and G.MP.active and other.isRemote then G.MP.sendHit(j) end
          end
        end
      end
      for yi = #G.yarns, 1, -1 do
        local dz = math.abs(G.yarns[yi].z - r.z)
        if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
        if dz < 750 then table.remove(G.yarns, yi) end
      end
      if isPl then
        G.camShake = math.max(G.camShake or 0, 0.22)
        G.spawnEmote(r, "star", 1.2)
        G.showBubble("KUNG-FU CHI-STOSS!! HIIA!", 1.6, G.C.gold)
      end
    elseif it == "book_turbo" then
      r.boostTimer = math.max(r.boostTimer, 3.60)
      r.offroadImmTimer = math.max(r.offroadImmTimer or 0, 4.20)
      r.squashY = -0.18
      sfx.play("boost")
      if isPl then
        G.spawnEmote(r, "cheer", 1.3)
        G.showBubble("ABKUERZUNG NACHGELESEN! +TURBO", 1.7, G.C.padCyan)
      end
    elseif it == "brick_trap" then
      local tz = (r.z - 145 + G.TRACK_LEN) % G.TRACK_LEN
      local tx = G.clamp(r.x, -0.82, 0.82)
      G.traps[#G.traps + 1] = { z = tz, x = tx, life = 22.0, kind = "bricks" }
      if isPl and G.MP.active then G.MP.sendItem("bricks", tz, tx, 0) end
      if isPl then
        sfx.play("hop")
        G.showBubble("Klemmbausteine gelegt! Autsch!", 1.6, G.C.red)
      end
    elseif it == "soccer_shot" then
      local yz = (r.z + 115) % G.TRACK_LEN
      local vx = (r.steerVis or 0) * 1.15
      if math.abs(vx) < 0.25 then vx = (r.x > 0) and -0.55 or 0.55 end
      G.yarns[#G.yarns + 1] = { z = yz, x = r.x, vx = vx, kind = "soccer", owner = rIdx, life = 5.2 }
      if isPl and G.MP.active then G.MP.sendItem("soccer", yz, r.x, 0) end
      if isPl then
        sfx.play("stomp")
        G.showBubble("BAMBINI-SUPERSCHUSS!!", 1.5, G.C.green)
      end
    elseif it == "paci_wave" then
      G.hornWaves[#G.hornWaves + 1] = { z = r.z, x = r.x, life = 0.48, maxLife = 0.48, col = G.C.padCyan }
      r.shieldTimer = math.max(r.shieldTimer or 0, 5.0)
      sfx.play("shield")
      for j = 1, #G.racers do
        if j ~= rIdx then
          local other = G.racers[j]
          local dz = math.abs(other.z - r.z)
          if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
          if dz < 560 and math.abs(other.x - r.x) < 1.35 and other.starTimer <= 0 then
            if (other.shieldTimer or 0) > 0 then other.shieldTimer = 0; other.blinkTimer = 0.9
            else other.spinTimer = 1.15; other.speed = other.speed * 0.50; G.spawnEmote(other, "dizzy", 1.1) end
            if isPl and G.MP.active and other.isRemote then G.MP.sendHit(j) end
          end
        end
      end
      for yi = #G.yarns, 1, -1 do
        local dz = math.abs(G.yarns[yi].z - r.z)
        if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
        if dz < 680 then table.remove(G.yarns, yi) end
      end
      if isPl then
        G.spawnEmote(r, "cheer", 1.2)
        G.showBubble("SCHNULLER-WELLE! PLOP!", 1.6, G.C.purple)
      end
    elseif it == "bottle_boost" then
      r.boostTimer = math.max(r.boostTimer, 3.60)
      r.squashY = -0.20
      sfx.play("boost")
      if isPl then
        G.spawnEmote(r, "star", 1.3)
        G.showBubble("BREI-FLAESCHCHEN-TURBO!! DADA!", 1.6, G.C.pink)
      end
    end
  end

  local function absorbOrSpin(r, spinDur, spdMul, quipTxt, col)
    if r.starTimer > 0 then return false end
    if r.shieldTimer and r.shieldTimer > 0 then
      r.shieldTimer = 0
      r.blinkTimer = 1.1
      r.squashY = 0.22
      sfx.play("bump")
      if r.isPlayer then
        G.spawnEmote(r, "alert", 0.9)
        G.showBubble("Karton-Schild abgefangen!", 1.3, G.C.amber)
      end
      return false
    end
    r.spinTimer = spinDur
    r.speed = r.speed * spdMul
    r.blinkTimer = 1.6
    r.squashY = 0.25
    G.spawnEmote(r, "dizzy", spinDur)
    if r.isPlayer then
      G.releaseDrift(false)
      G.camShake = math.max(G.camShake or 0, 0.28)
      if quipTxt then G.showBubble(quipTxt, 1.5, col or G.C.blue) end
    end
    return true
  end

  local END_RAMP_FRAC = 0.89

  -- 3-Zonen-Beschleunigung:
  -- Zone 1 (0..72%): knackiger Antritt (1.28 -> 0.72) fuer direktes Fahrgefuehl
  -- Zone 2 (72..89%): sportlicher Durchzug (0.72 -> 0.16)
  -- Zone 3 (89..100%): langer asymptotischer Endspurt (0.16 -> 0.022), damit Vmax nicht abrupt brummt
  function G.calcDragMul(sfc)
    if sfc < 0.72 then
      local u = G.clamp(sfc / 0.72, 0.0, 1.0)
      return 1.28 - 0.56 * (u * math.sqrt(u))
    elseif sfc < END_RAMP_FRAC then
      local u = (sfc - 0.72) / (END_RAMP_FRAC - 0.72)
      local rem = 1.0 - u
      return 0.16 + 0.56 * (rem * math.sqrt(rem))
    else
      local v = G.clamp((sfc - END_RAMP_FRAC) / (1.0 - END_RAMP_FRAC), 0.0, 1.0)
      local rem = 1.0 - v
      return 0.022 + 0.138 * (rem * rem)
    end
  end

  local function kartSoundBank(kartIdx)
    local kdef = G.KARTS and G.KARTS[kartIdx or 1]
    return G.clamp((kdef and kdef.soundBank) or kartIdx or 1, 1, 4)
  end

  function G.ensureEngineSamples(kartIdx)
    if not (sfx and sfx.load_wav and sfx.set_engine_sample) then return end
    local k = kartSoundBank(kartIdx)
    G.engSamplesLoaded = G.engSamplesLoaded or {}
    if G.engSamplesLoaded[k] then return end
    -- Exact proportional baseRpms = renderedRpm / maxRpm (eliminates crossfade pitch jumps!)
    local BASE_RPM_MAP = {
      [1] = { 0.360, 0.680, 0.848, 1.000 }, -- F1 V10 (Cockpit-Aufnahme): 6480 / 12240 / 15265 / 18000 RPM
      [2] = { 0.496, 0.745, 0.892, 1.000 }, -- 6-Zyl GT (Aufnahme): 4201 / 6319 / 7560 / 8476 RPM
      [3] = { 0.579, 0.709, 0.882, 1.000 }, -- Karton-Racer 50cc Schalt-Moped (Aufnahme): 58.8 / 72.0 / 89.5 / 101.5 Hz
      [4] = { 0.486, 0.845, 0.927, 1.000 }, -- V8 Buggy (Aufnahme): 118.4 / 205.9 / 225.9 / 243.7 Hz
    }
    local rpms = BASE_RPM_MAP[k] or BASE_RPM_MAP[1]
    local suffixes = { "low", "mid", "high", "red" }
    local loaded = 0
    for b = 1, 4 do
      local path = string.format("audio/eng_k%d_%s.wav", k, suffixes[b])
      local wid = sfx.load_wav(path)
      if wid then
        sfx.set_engine_sample(k, b, wid, rpms[b])
        loaded = loaded + 1
      end
    end
    G.engSamplesLoaded[k] = (loaded > 0)
  end

  function PHYS.startRace()
    G.MP.paused = false
    G.MP.menuQuitConfirm = false
    G.MP.overlayPage = "root"
    G.buildTrack()
    G.racers = {}
    G.yarns = {}
    G.traps = {}
    G.hornWaves = {}
    G.boxRespawn = {}
    G.hopZ, G.hopVz = 0, 0
    G.drifting, G.driftDir, G.driftCharge = false, 0, 0
    G.driftSource = "none"
    G.driftHopArmed, G.driftHopAge = 0, 0
    G.driftNeutralTimer, G.driftCounterTimer = 0, 0
    G.driftAnim, G.driftPopTimer, G.driftPopCol = 0, 0, 0
    G.gliderTimer, G.gliderDustTimer = 0, 0
    G.airAlt, G.airVy, G.airPitch, G.airRoll, G.gliderOpen = 0, 0, 0, 0, 0
    G.balGlide, G.balFlight = false, nil
    G.fallTimer, G.fallSide, G.fallDropY, G.fallVy, G.fallZ = 0, 0, 0, 0, 0
    G.onCurb, G.curbClickCd = false, 0
    G.camFov3d, G.camBack3d, G.camH3d = 268, 9.8, 6.2
    G.drsEffMode = G.res3dMode
    G.drsTimer, G.drsHighTime = 0, 0
    if r3d and r3d.set_res then r3d.set_res(G.res3dMode) end
    G.prevBothSteer, G.imuDriftHeld, G.prevImuDriftHeld = false, false, false
    G.imuSteer, G.imuBraking = 0, false
    G.skyScroll = 0
    G.cam3dReady = false
    G.splitCams = {}
    G.R3H.lookTy = 0.0
    G.R3H.airJumpId = nil
    G.R3H.jumpLandSeg = {}
    G.R3H.lastDt = 0.033
    G.bubbleTxt = ""
    G.lastPassQuipAt = -10
    G.prevPlRank = 6
    G.lastZoneId = 1
    G.homingWarnCd = 0
    G.homingTrackCd = 0
    G.homingWarnActive = false
    G.homingWarnUrgency = 0
    G.startCharge = 0
    G.startFired = false
    G.startPeak = false
    G.startRevActive = false
    G.startRevAt = nil
    G.startRpm = 0
    G.startBurnoutTimer = 0
    G.startBlowSmoke = 0
    G.cdGreenFade = 0
    G.engGear = 1
    G.engRpm = 0.14
    G.engLoad = 0.18
    G.engShiftCut = 0
    G.engCruiseT = 0
    G.engTopCreep = 0
    G.engPrevSpd = 0
    G.mpFinishWaitTimer = 0
    G.mpFinishSent = false
    G.clientFinWait = 0
    G.raceOrder = {}
    G.trickTimer = 0
    G.trickCooldown = 0
    G.camShake = 0

    local diff = G.AI_DIFFS[G.aiDiff or 2] or G.AI_DIFFS[2]
    local skills = G.SPEED_TIERS[G.speedTier].aiSkills

    if G.MP.active and #G.MP.gridCfg == 6 then
      for s = 1, 6 do
        local cfg = G.MP.gridCfg[s]
        local d = cfg.drv or 1
        local k = cfg.kart or 1
        local kc = cfg.kcol or 1
        G.refreshKartSlot(s, k, kc, true)
        local isLocal = (s == G.MP.slot)
        local lane = ((s % 2) == 1) and -0.42 or 0.42
        local sk = (skills[((s - 1) % 5) + 1] or 0.90)
        G.racers[s] = {
          drv = d, kartSlot = s, kartIdx = k, isPlayer = isLocal,
          isRemote = (cfg.isHuman and not isLocal) or false,
          name = cfg.name or G.DRIVERS[d].name,
          z = (s - 1) * 115, x = lane, relYaw = 0, speed = 0, steerVis = 0, targetLane = lane * 0.7,
          skill = sk, lap = 1, finished = false, finishTime = 0,
          item = nil, spinTimer = 0, boostTimer = 0, starTimer = 0, shieldTimer = 0,
          stallTimer = 0, blinkTimer = 0, rouletteTimer = 0, draftTimer = 0,
          wallSparkTimer = 0, wallSparkSide = 0, squashY = 0, aiItemCd = 2.0 + s * 0.4,
          rank = 7 - s, totalZ = (s - 1) * 115,
          netZ = (s - 1) * 115, netX = lane, netSpeed = 0, netYaw = 0, netLap = 1, netHopZ = 0, netDrift = false, netRxAt = 0,
        }
      end
    else
      local roster = {}
      if G.gpActive and #G.gpDrivers == 6 then
        roster = G.gpDrivers
      else
        roster = { G.selDriver }
        local pool = {}
        for d = 1, #G.DRIVERS do
          if d ~= G.selDriver then pool[#pool + 1] = d end
        end
        for i = #pool, 2, -1 do
          local j = math.random(1, i)
          pool[i], pool[j] = pool[j], pool[i]
        end
        for i = 1, math.min(5, #pool) do
          roster[#roster + 1] = pool[i]
        end
      end

      G.racers[1] = {
        drv = roster[1], kartSlot = 1, kartIdx = G.selKart, isPlayer = true, isRemote = false,
        z = 0, x = -0.35, relYaw = 0, speed = 0, steerVis = 0, targetLane = -0.35,
        skill = 1.0, lap = 1, finished = false, finishTime = 0,
        item = nil, spinTimer = 0, boostTimer = 0, starTimer = 0, shieldTimer = 0,
        stallTimer = 0, blinkTimer = 0, rouletteTimer = 0, draftTimer = 0,
        wallSparkTimer = 0, wallSparkSide = 0, squashY = 0,
        rank = 6, totalZ = 0,
      }
      G.refreshKartSlot(1, G.selKart, G.selKartCol, true)

      for aiIdx = 1, 5 do
        local d = roster[aiIdx + 1]
        local drvDef = G.DRIVERS[d] or G.DRIVERS[1]
        local aiKart = drvDef.defKart or ((aiIdx % #G.KARTS) + 1)
        local aiCol  = drvDef.defCol  or (((aiIdx + 1) % #G.KART_COLORS) + 1)
        if aiKart == G.selKart and aiCol == G.selKartCol then
          aiCol = (aiCol % #G.KART_COLORS) + 1
        end
        G.refreshKartSlot(aiIdx + 1, aiKart, aiCol, true)
        local lane = (aiIdx % 2 == 1) and 0.42 or -0.42
        local sk = skills[aiIdx]
        G.racers[#G.racers + 1] = {
          drv = d, kartSlot = aiIdx + 1, kartIdx = aiKart, isPlayer = false, isRemote = false,
          z = aiIdx * 115, x = lane, relYaw = 0, speed = 0, steerVis = 0, targetLane = lane * 0.7,
          skill = sk, lap = 1, finished = false, finishTime = 0,
          item = nil, spinTimer = 0, boostTimer = 0, starTimer = 0, shieldTimer = 0,
          stallTimer = 0, blinkTimer = 0, rouletteTimer = 0, draftTimer = 0,
          wallSparkTimer = 0, wallSparkSide = 0, squashY = 0, aiItemCd = 1.8 + aiIdx * 0.6,
          rank = 6 - aiIdx, totalZ = aiIdx * 115,
        }
      end
    end

    if G.imuOn and G.hasImu then imu.calibrate() end
    if G.prepareRaceSprites then G.prepareRaceSprites(G.racers) end
    if G.PROG and G.PROG.onRaceStart then G.PROG.onRaceStart() end

    G.cdTimer = 0
    G.cdLast = 0
    G.raceTime = 0
    G.lastHudTick = -1
    G.lastHudRank = -1
    G.engGear = 1
    G.engRpm = 0.14
    G.engLoad = 0.20
    G.engShiftCut = 0
    G.engGearHold = 0
    G.engBlipTimer = 0
    G.engCruiseT = 0
    G.engTopCreep = 0
    G.engPrevSpd = 0
    G.engPrevBoost = false
    G.engLimiter = 0
    G.state = "intro"
    G.introTimer = 0
    G.introDur = G.use3d and 4.2 or 3.0
    G.introTouchHeld = true
    -- Alle 4 Motor-Soundbaenke laden, damit auch KI-Gegner echte Samples + Doppler nutzen
    for bk = 1, 4 do G.ensureEngineSamples(bk) end
    if G.MP.applyAudioLevels then G.MP.applyAudioLevels() end
    if G.playBgmTheme then
      G.playBgmTheme(G.getTrackBgmTheme(G.trackIdx), true)
    else
      sfx.bgm((G.MP.VOL_GAINS and (G.MP.VOL_GAINS[G.bgmVolIdx or 3] or 0.7) or 0.7) > 0.01)
    end
    if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
    G.cdSyncReady = false
    G.cdWaitTimer = 0
    G.mpReadyPeers = {}
    G.mpReadyTxAccum = 0
    if G.gpActive then
      game.set_hud(string.format("%s %d/%d · %s · %s", G.gpCupName or "Cup", G.gpRaceIdx, G.getActiveGpCount(), G.TRACKS[G.trackIdx].name, G.SPEED_TIERS[G.speedTier].short))
    else
      game.set_hud(G.TRACKS[G.trackIdx].name .. " · " .. G.SPEED_TIERS[G.speedTier].short .. " · " .. diff.short)
    end
  end

  function PHYS.finishIntro()
    G.state = "countdown"
    G.cdTimer = 0
    G.cdLast = 0
    if G.MP.active then
      G.cdSyncReady = false
      G.cdWaitTimer = 0
      G.mpReadyTxAccum = 0
      if G.MP.role == "client" then
        for _ = 1, 3 do G.MP.sendClientReady() end
      end
    else
      G.cdSyncReady = true
      G.cdWaitTimer = 0
    end
  end

  function PHYS.updateIntro(dt, touches, confEdge)
    G.introTimer = (G.introTimer or 0) + dt
    if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
    if (not touches) or #touches == 0 then
      G.introTouchHeld = false
    end
    local touchTap = (touches and #touches > 0 and not G.introTouchHeld)
    if G.introTimer >= 0.25 and (confEdge or G.inItemEdge or G.inDriftEdge or touchTap) then
      G.introTouchHeld = true
      G.inItemEdge = false
      G.inDriftEdge = false
      G.cam3dReady = false
      sfx.play("click")
      PHYS.finishIntro()
      return
    end
    if G.introTimer >= (G.introDur or 4.2) then
      PHYS.finishIntro()
    end
  end

  function PHYS.startGrandPrix()
    G.gpCupIdx = G.clamp(G.selGpCup or 1, 1, #G.GP_CUPS)
    G.gpTrackList = G.getGpTracks(G.gpCupIdx)
    G.gpCupName = G.getGpCup(G.gpCupIdx).name
    G.gpActive = true
    G.gpRaceIdx = 1
    G.gpDrivers = { G.selDriver }
    G.gpTotals = {}
    G.gpLastPts = {}
    G.gpLastRank = {}
    for d = 1, #G.DRIVERS do
      if d ~= G.selDriver and #G.gpDrivers < 6 then G.gpDrivers[#G.gpDrivers + 1] = d end
    end
    for _, d in ipairs(G.gpDrivers) do
      G.gpTotals[d] = 0; G.gpLastPts[d] = 0; G.gpLastRank[d] = 6
    end
    G.sortGpStandingsOrder()
    G.trackIdx = G.gpTrackList[1] or 1
    PHYS.startRace()
  end

  function PHYS.updateCountdown(dt)
    local pl = G.MP.localPlayer()
    if G.MP.active and not G.cdSyncReady then
      if sfx.engine then sfx.engine((pl and pl.kartIdx) or 1, 0, 0, 0, 0, 0, false) end
      return
    end
    G.cdTimer = G.cdTimer + dt

    -- Ampel-Phasen: 0..0.8 aus, 0.8..1.8 ROT, 1.8..2.8 GELB, >=2.8 GRUEN
    local phase = (G.cdTimer >= 2.80) and 3 or ((G.cdTimer >= 1.80) and 2 or ((G.cdTimer >= 0.80) and 1 or 0))
    if phase ~= G.cdLast then
      G.cdLast = phase
      if phase == 1 then sfx.play("cd_red")
      elseif phase == 2 then sfx.play("cd_yellow")
      elseif phase == 3 then sfx.play("go") end
    end

    -- Startboost ueber ITEM-Button: Motor starten, hochdrehen & bei hohem Drehmoment halten!
    if G.inItemEdge and not G.startRevActive and G.cdTimer >= 0.05 then
      G.startRevActive = true
      G.startRevAt = G.cdTimer
    end
    if G.startRevActive then
      G.startRpm = math.min(1.06, (G.startRpm or 0) + dt * 2.65)
      local lim = (G.startRpm > 0.90) and 1.0 or 0.0
      if sfx.engine then sfx.engine(kartSoundBank(pl and pl.kartIdx), G.startRpm, 0.95, 0.0, 0.0, 0.0, not G.MP.paused, 0.0, lim) end
    else
      G.startRpm = 0.12
      if sfx.engine then sfx.engine(kartSoundBank(pl and pl.kartIdx), 0.12, 0.16, 0.0, 0.0, 0.0, not G.MP.paused, 0.0, 0.0) end
    end

    if G.cdTimer >= 2.80 then
      G.state = "race"
      G.raceTime = 0
      G.cdGreenFade = 0.80
      local plDrv = (pl and pl.drv) or G.selDriver
      local bCol = (G.trackIdx == 2) and G.C.green or ((G.trackIdx == 3 or G.trackIdx == 5) and G.C.pink or ((G.trackIdx == 4 or G.trackIdx == 7) and G.C.gold or G.C.orange))
      if G.startRevActive and G.startRevAt and pl then
        if G.startRevAt < 1.55 then
          -- Zu frueh gedrueckt -> Motorplatzer!
          pl.spinTimer = 0.90
          pl.speed = 55
          G.startBlowSmoke = 1.25
          G.camShake = 0.36
          sfx.play("engine_blow")
          G.spawnEmote(pl, "dizzy", 1.15)
          G.showBubble("MOTOR GEPLATZT! ZU FRUEH!", 1.8, G.C.red)
        elseif G.startRevAt <= 2.35 then
          -- Perfektes Fenster zwischen Rot->Gelb (eher bei Gelb) -> Raketenstart!
          pl.boostTimer = 2.05
          pl.speed = G.SPEED_TIERS[G.speedTier].maxSpd * 0.96
          pl.squashY = -0.24
          G.startBurnoutTimer = 0.90
          sfx.play("boost")
          G.spawnEmote(pl, "star", 1.4)
          G.showBubble("RAKETENSTART!! VOLLGAS!", 1.8, G.C.gold)
          if G.PROG then G.PROG.onRocketStart() end
        else
          -- Zu spaet gedrueckt -> nur kleiner Bonus
          pl.boostTimer = 0.45
          pl.speed = G.SPEED_TIERS[G.speedTier].maxSpd * 0.52
          G.showBubble("MINI-START!", 1.3, G.C.padCyan)
        end
      else
        local sTxt = G.trackQuip(plDrv, "start", (G.trackIdx == 1) and G.getQuip(plDrv, "start") or G.TRACKS[G.trackIdx].startTxt)
        G.showBubble(sTxt, 1.8, bCol)
      end
      G.startRevActive = false
    end
  end

  function PHYS.updateRace(dt, isFirstStep)
    if isFirstStep == nil then isFirstStep = true end
    if not G.R3H.lastDt then G.R3H.lastDt = dt end
    local tier = G.SPEED_TIERS[G.speedTier]
    local maxSpd = tier.maxSpd
    local accel = tier.accel
    local pl = G.MP.localPlayer()
    local now = game.time()

    if G.camShake > 0 then G.camShake = math.max(0, G.camShake - dt * 1.4) end
    if (G.curbClickCd or 0) > 0 then G.curbClickCd = math.max(0, G.curbClickCd - dt) end
    if (G.startBurnoutTimer or 0) > 0 then G.startBurnoutTimer = math.max(0, G.startBurnoutTimer - dt) end
    if (G.startBlowSmoke or 0) > 0 then G.startBlowSmoke = math.max(0, G.startBlowSmoke - dt) end
    if (G.cdGreenFade or 0) > 0 then G.cdGreenFade = math.max(0, G.cdGreenFade - dt) end
    if G.trickTimer > 0 then G.trickTimer = math.max(0, G.trickTimer - dt) end
    if G.trickCooldown > 0 then G.trickCooldown = math.max(0, G.trickCooldown - dt) end

    local rawSteer, bothSteer, bothEdge, tapItemEdge = G.IN.gatherSteerAndActions(pl, dt, isFirstStep)
    local brakeHeld    = (G.gliderTimer <= 0) and (G.inBrake or G.imuBraking)
    local driftEdge    = G.inDriftEdge
    local driftRelEdge = G.inDriftRelEdge
    local itemEdge     = G.inItemEdge or tapItemEdge
    local imuDriftEdge = G.imuDriftHeld and not G.prevImuDriftHeld
    local imuDriftRel  = (not G.imuDriftHeld) and G.prevImuDriftHeld
    G.prevImuDriftHeld = G.imuDriftHeld

    if itemEdge and pl then PHYS.useRacerItem(pl, G.MP.localSlot()) end

    -- Strecken-Logik je Physikschritt (bewegte Elemente, Rundenwechsel): optionaler Track-Hook
    local tmUpd = G.TRACKS[G.trackIdx]
    if tmUpd and tmUpd.update then tmUpd.update(dt, now, pl) end

    -- Stunt-Trick Boost waehrend Rampe/Sprung!
    if pl and (G.hopZ > 18 or G.gliderTimer > 0.15) and G.trickCooldown <= 0 and (driftEdge or bothEdge) and G.trickTimer <= 0 and not G.drifting then
      G.trickTimer = 0.55
      G.trickCooldown = 1.6
      pl.boostTimer = math.max(pl.boostTimer, 1.65)
      pl.squashY = -0.22
      sfx.play("trick")
      G.spawnEmote(pl, "star", 1.1)
      G.showBubble("STUNT-TRICK!! +TURBO!", 1.3, G.C.gold)
      if G.PROG then G.PROG.onStuntTrick() end
    end

    -- Plattform-sauberes Driften: Gamepad/Keyboard = HOLD-TO-DRIFT! Loslassen = Sofort-Turbo!
    local isHoldMode = (G.inSource == "gamepad" or G.inSource == "keyboard")
    if isHoldMode then
      if driftEdge and not G.drifting and pl and pl.speed > 420 then
        G.startDriftHop("hold")
      elseif driftRelEdge and G.drifting and G.driftSource == "hold" then
        G.releaseDrift(true)
      elseif (not G.inDrift) and G.driftSource == "hold" then
        G.driftHopArmed = 0
        if G.drifting then G.releaseDrift(true) end
      end
    else
      if driftEdge then
        if G.drifting then
          G.releaseDrift(true)
        else
          G.startDriftHop("button")
        end
      elseif bothEdge and not G.drifting and pl and pl.speed > 500 then
        G.startDriftHop("dual")
      end
    end
    if imuDriftEdge and not G.drifting and pl and pl.speed > 500 then
      G.startDriftHop("imu")
    end
    if imuDriftRel and G.drifting and G.driftSource == "imu" then
      G.releaseDrift(true)
    end

    if G.driftHopArmed > 0 and not G.drifting and pl then
      G.driftHopArmed = math.max(0, G.driftHopArmed - dt)
      G.driftHopAge = G.driftHopAge + dt
      if pl.speed > 420 then
        if G.driftSource == "hold" and G.inDrift and math.abs(rawSteer) > 0.16 then
          G.drifting = true
          G.driftDir = (rawSteer < 0) and -1 or 1
          G.driftCharge = 0
          G.driftHopArmed = 0
          G.driftNeutralTimer = 0
          G.driftCounterTimer = 0
          if G.hopZ < 4 then G.hopVz = 135 end
        elseif G.driftSource == "dual" and (not bothSteer) and (G.inLeft ~= G.inRight) then
          G.drifting = true
          G.driftDir = G.inRight and 1 or -1
          G.driftCharge = 0
          G.driftHopArmed = 0
          G.driftNeutralTimer = 0
          G.driftCounterTimer = 0
          if G.hopZ < 4 then G.hopVz = 135 end
        elseif G.driftSource == "button" and G.driftHopAge >= 0.08 and math.abs(rawSteer) > 0.15 then
          G.drifting = true
          G.driftDir = (rawSteer < 0) and -1 or 1
          G.driftCharge = 0
          G.driftHopArmed = 0
          G.driftNeutralTimer = 0
          G.driftCounterTimer = 0
          if G.hopZ < 4 then G.hopVz = 135 end
        elseif G.driftSource == "imu" and G.imuDriftHeld and G.driftHopAge >= 0.06 and math.abs(G.imuSteer) > 0.15 then
          G.drifting = true
          G.driftDir = (G.imuSteer < 0) and -1 or 1
          G.driftCharge = 0
          G.driftHopArmed = 0
          G.driftNeutralTimer = 0
          G.driftCounterTimer = 0
          if G.hopZ < 4 then G.hopVz = 135 end
        end
      end
    end

    if G.gliderDustTimer > 0 then G.gliderDustTimer = math.max(0, G.gliderDustTimer - dt) end
    local plSgNow = pl and G.segs[(math.floor(pl.z / G.SEG_LEN) % G.NUM_SEGS) + 1] or nil
    local overGap = G.use3d and plSgNow and (plSgNow.glide or plSgNow.gap or plSgNow.launchBoost)

    -- Rampensprung (seg.ballistic): kurz nach dem Verlassen der Kante oeffnet der Gleitschirm
    if G.balFlight then
      if not (plSgNow and plSgNow.ballistic and (plSgNow.gap or plSgNow.launchBoost)) then
        G.balFlight = nil
      else
        G.balFlight = G.balFlight + dt
        if G.balFlight >= G.BAL_GLIDE_DELAY and not G.balGlide then
          G.balGlide = true
          G.gliderTimer = math.max(G.gliderTimer, 60.0)   -- haelt bis zur Landung (siehe unten)
          G.gliderOpen = math.max(G.gliderOpen, 0.04)
          sfx.play("glider")
        end
      end
    end

    if G.gliderTimer > 0 or (G.use3d and G.gliderOpen > 0 and G.airAlt > 0) then
      local diveIn = G.inUp or ((G.inSource == "touch") and G.inDrift)
      local flareIn = G.inDown or G.inBrake
      local tgtPitch = flareIn and 1.0 or (diveIn and -1.0 or 0.0)
      if G.imuOn and G.hasImu and math.abs(G.imuPitch or 0) > 0.10 and not flareIn and not diveIn then
        tgtPitch = -G.clamp((G.imuPitch or 0) * 2.5, -1.0, 1.0)
      end
      G.airPitch = G.airPitch + (tgtPitch - G.airPitch) * (1.0 - math.exp(-6.5 * dt))
      G.gliderOpen = math.min(1.0, G.gliderOpen + dt * 4.0)
      G.gliderTimer = math.max(0, G.gliderTimer - dt)

      if G.balGlide then
        -- Rampensprung mit Gleitschirm: die Flugbahn liegt in der Strecke (Wurfparabel mit
        -- flacher Gleitphase), der Schirm ist Optik. Hoehe ueber der Bahn bleibt 0.
        G.airVy, G.airAlt = 0, 0
      elseif overGap and G.gliderTimer > 0 then
        local thermal = math.sin(now * 2.2) * 0.45
        local lift = 5.5 + G.airPitch * 3.1 - (G.airAlt - 2.8) * 1.25 + thermal
        G.airVy = G.clamp(G.airVy + (lift - 4.8) * dt, -5.8, 8.8)
        G.airVy = G.airVy * math.exp(-1.35 * dt)
        G.airAlt = G.clamp(G.airAlt + G.airVy * dt, 0.35, 6.4)
      else
        local sinkRate = (G.airPitch > 0.15) and 2.2 or ((G.airPitch < -0.15) and 8.8 or 4.8)
        G.airVy = G.clamp(G.airVy - sinkRate * dt, -9.2, 5.2)
        G.airAlt = G.airAlt + G.airVy * dt
      end

      G.hopZ = math.max(0, math.floor(G.airAlt * 10.0))
      G.hopVz = 0
      if (not overGap) and G.airAlt <= 0 then
        G.airAlt = 0; G.airVy = 0; G.hopZ = 0
        G.gliderTimer = 0; G.gliderOpen = 0
        G.balGlide, G.balFlight = false, nil
        G.gliderDustTimer = 0.34
        G.camShake = math.max(G.camShake or 0, 0.20)
        if pl then pl.squashY = 0.25 end
        sfx.play("hop")
      end
    else
      if G.hopZ > 0 or G.hopVz > 0 then
        G.hopZ = G.hopZ + G.hopVz * dt
        G.hopVz = G.hopVz - 1350 * dt
        if G.hopZ <= 0 then
          if G.hopVz < -260 and pl then pl.squashY = 0.20 end
          G.hopZ = 0; G.hopVz = 0
        end
      end
      if G.airAlt > 0 or G.airVy > 0 then
        G.airAlt = G.airAlt + G.airVy * dt
        G.airVy = G.airVy - 19.0 * dt
        if G.airAlt <= 0 then
          G.airAlt = 0; G.airVy = 0
          if pl then pl.squashY = math.max(pl.squashY or 0, 0.16) end
        end
      end
    end

    if G.driftPopTimer > 0 then G.driftPopTimer = math.max(0, G.driftPopTimer - dt) end
    if G.drifting and pl then
      G.driftAnim = math.min(1.0, G.driftAnim + dt * 8.5)
      if pl.speed < 400 or brakeHeld or (pl.spinTimer > 0) then
        G.releaseDrift(false)
      else
        local along = rawSteer * G.driftDir
        local chgRate = (along > 0.15) and 1.45 or ((along < -0.15) and 0.45 or 0.95)
        G.driftCharge = G.driftCharge + dt * chgRate
        -- Im Hold- oder IMU-Modus beendet NUR das Loslassen/Aufrichten den Drift!
        if G.driftSource ~= "imu" and G.driftSource ~= "hold" then
          if math.abs(rawSteer) < 0.14 then
            G.driftNeutralTimer = G.driftNeutralTimer + dt
            G.driftCounterTimer = 0
            if G.driftNeutralTimer > 0.75 then G.releaseDrift(true) end
          elseif along < -0.22 then
            G.driftCounterTimer = G.driftCounterTimer + dt
            G.driftNeutralTimer = 0
            if G.driftCounterTimer > 0.65 then G.releaseDrift(true) end
          else
            G.driftNeutralTimer = 0
            G.driftCounterTimer = 0
          end
        end
      end
    else
      G.driftAnim = math.max(0.0, G.driftAnim - dt * 7.0)
    end

    -- Windschatten / Schnurr-Sog fuer den Spieler pruefen
    if pl and not pl.finished and pl.spinTimer <= 0 and pl.speed > maxSpd * 0.55 then
      local drafting = false
      for ri = 1, #G.racers do
        local other = G.racers[ri]
        if other ~= pl then
          local dz = (other.z - pl.z + G.TRACK_LEN) % G.TRACK_LEN
          if dz > 45 and dz < 340 and math.abs(other.x - pl.x) < 0.38 then
            drafting = true
            break
          end
        end
      end
      if drafting then
        pl.draftTimer = (pl.draftTimer or 0) + dt
        if pl.draftTimer >= 1.25 then
          pl.draftTimer = 0
          pl.boostTimer = math.max(pl.boostTimer, 1.60)
          pl.squashY = -0.18
          sfx.play("boost")
          G.spawnEmote(pl, "cheer", 1.1)
          G.showBubble("WINDSCHATTEN-TURBO!!", 1.3, G.C.padCyan)
          if G.PROG then G.PROG.onDraftPass() end
        end
      else
        pl.draftTimer = math.max(0, (pl.draftTimer or 0) - dt * 1.6)
      end
    end

    -- 2) Alle Karts aktualisieren
    for idx = 1, #G.racers do
      local r = G.racers[idx]
      local kp = G.getKartPerf(r.kartIdx)
      local segIdx = (math.floor(r.z / G.SEG_LEN) % G.NUM_SEGS) + 1
      local sg = G.segs[segIdx]

      if r.spinTimer > 0      then r.spinTimer      = math.max(0, r.spinTimer - dt) end
      if r.boostTimer > 0     then r.boostTimer     = math.max(0, r.boostTimer - dt) end
      if r.starTimer > 0      then r.starTimer      = math.max(0, r.starTimer - dt) end
      if r.shieldTimer and r.shieldTimer > 0 then r.shieldTimer = math.max(0, r.shieldTimer - dt) end
      if r.offroadImmTimer and r.offroadImmTimer > 0 then r.offroadImmTimer = math.max(0, r.offroadImmTimer - dt) end
      if r.blinkTimer > 0     then r.blinkTimer     = math.max(0, r.blinkTimer - dt) end
      if r.rouletteTimer > 0  then r.rouletteTimer  = math.max(0, r.rouletteTimer - dt) end
      if r.wallSparkTimer and r.wallSparkTimer > 0 then r.wallSparkTimer = math.max(0, r.wallSparkTimer - dt) end
      if r.wallBumpCd and r.wallBumpCd > 0 then r.wallBumpCd = math.max(0, r.wallBumpCd - dt) end
      if r.squashY and math.abs(r.squashY) > 0.002 then
        r.squashY = r.squashY * math.exp(-11.0 * dt)
      else
        r.squashY = 0
      end

      local starActive = (r.starTimer > 0)
      local boostActive = (r.boostTimer > 0)
      local spinning = (r.spinTimer > 0)

      local baseCap = maxSpd * kp.spdMul
      local cap = baseCap
      local rAccel = accel * kp.accMul
      if starActive then cap = cap * 1.24 end
      if boostActive then cap = cap * 1.38 end
      if G.gliderTimer > 0 and r.isPlayer then
        if G.airPitch < -0.15 then
          cap = cap * (1.0 + (-G.airPitch) * 0.22)
          rAccel = rAccel * 1.45
        elseif G.airPitch > 0.15 then
          cap = cap * (1.0 - G.airPitch * 0.08)
        end
      end
      local conveyorAdd = 0
      if sg and sg.conveyorSpd and math.abs(r.x - (sg.conveyorLane or 0)) < 0.45 then
        conveyorAdd = sg.conveyorSpd
        cap = cap + conveyorAdd
      end

      -- Merkt sich vor dem Boost die Rueckkehr-Geschwindigkeit:
      -- unter Endrampe -> Beginn der Endrampe (89%); in Endrampe -> exaktes Tempo vor Boost.
      -- Ketten-Boosts waehrend eines Boosts / Ausrollens behalten das urspruengliche Ziel!
      if boostActive and not r.wasBoosting then
        if not r.postBoostTarget then
          local rampFloor = baseCap * END_RAMP_FRAC
          r.postBoostTarget = G.clamp(math.max(r.speed - conveyorAdd, rampFloor), rampFloor, baseCap * 0.995)
        end
      end
      r.wasBoosting = boostActive
      if starActive or spinning then
        r.postBoostTarget = nil
      end

      local playerDzStep = r.speed * dt
      if r.isPlayer and not r.finished then
        if (G.fallTimer or 0) > 0 then
          G.onCurb = false
          G.fallTimer = G.fallTimer - dt
          G.fallVy = (G.fallVy or 0) - 48.0 * dt
          G.fallDropY = (G.fallDropY or 0) + G.fallVy * dt
          r.x = r.x + (G.fallSide or 1) * 0.95 * dt
          r.speed = math.max(0, r.speed - maxSpd * 0.65 * dt)
          r.steerVis = G.fallSide or 0
          playerDzStep = r.speed * math.max(0.15, math.cos(r.relYaw or 0)) * dt
          if G.fallTimer <= 0 then
            G.fallTimer = 0; G.fallDropY = 0; G.fallVy = 0
            r.z = G.fallZ or r.z
            r.x = 0.0; r.relYaw = 0.0; r.speed = maxSpd * 0.35
            r.stallTimer = 0; r.blinkTimer = 1.2
            r.postBoostTarget = nil; r.wasBoosting = false
            G.hopZ = 18; G.hopVz = 0
            G.cam3dReady = false
            G.releaseDrift(false)
            sfx.play("hop")
          end
        else
        local isAirborne = G.use3d and ((G.gliderTimer > 0) or sg.glide or sg.gap or (G.hopZ > 6) or (G.airAlt > 0.15))
        local wallHere = (not isAirborne) and ((r.x < 0 and sg.wallL ~= nil) or (r.x > 0 and sg.wallR ~= nil))
        local absX = math.abs(r.x)
        local onCurb  = (not isAirborne) and (not wallHere) and (absX > 0.96) and (absX <= 1.20)
        local offImm  = starActive or ((r.offroadImmTimer or 0) > 0)
        local offSoft = (not isAirborne) and (not wallHere) and (absX > 1.20) and (absX <= 1.54) and (not offImm)
        local offHard = (not isAirborne) and (not wallHere) and (absX > 1.54) and (not offImm)
        G.onCurb = onCurb and (r.speed > 140)
        if G.onCurb then
          G.camShake = math.max(G.camShake or 0, 0.06)
          r.squashY = (math.floor(now * 24) % 2 == 0) and 0.04 or -0.02
          if (G.curbClickCd or 0) <= 0 and r.speed > 180 then
            G.curbClickCd = 0.16
            sfx.play("click")
          end
        end

        if spinning then
          r.speed = math.max(0, r.speed - maxSpd * 1.05 * dt)
        elseif brakeHeld then
          r.postBoostTarget = nil
          r.speed = math.max(0, r.speed - maxSpd * 1.45 * dt)
        elseif offHard then
          r.postBoostTarget = nil
          r.speed = math.max(0, r.speed - maxSpd * 1.15 * dt)
        elseif offSoft then
          r.postBoostTarget = nil
          local offFloor = maxSpd * kp.offCap
          if r.speed > offFloor then r.speed = math.max(offFloor, r.speed - maxSpd * 0.90 * dt)
          else r.speed = math.min(offFloor, r.speed + rAccel * 0.95 * dt) end
        elseif boostActive then
          local bsfc = G.clamp((r.speed - baseCap) / math.max(cap - baseCap, 1), 0.0, 1.0)
          local boostMul = 1.45 - 0.55 * bsfc -- schneller Antritt, zieht oben sauber in ~1.1s durch G5 bis Limit
          r.speed = math.min(cap, r.speed + rAccel * boostMul * dt)
        else
          -- Realistische, nicht-lineare Gang-/Drehmoment-/Luftwiderstands-Physik (~5.5-6.5s bis 100% Vmax!)
          local slopeNow = (sg and sg.ty) or 0
          local onJumpZone = sg and (sg.launchBoost or sg.jumpRamp or sg.gap or sg.glide)
          local effCap = cap
          if (not isAirborne) and (not starActive) and (not onJumpZone) and slopeNow < -0.04 then
            effCap = cap * math.min(1.08, 1.0 + (-slopeNow - 0.04) * 0.55)
          end
          local coastTarget = r.postBoostTarget and math.min(effCap, r.postBoostTarget + conveyorAdd) or nil
          if coastTarget and r.speed > coastTarget + 0.5 then
            r.speed = math.max(coastTarget, r.speed - maxSpd * 0.65 * dt)
            if r.speed <= coastTarget + 0.5 then
              r.postBoostTarget = nil
            end
          else
            r.postBoostTarget = nil
            if (G.engShiftCut or 0) > 0.02 and (not isAirborne) then
              r.speed = math.max(0, r.speed - maxSpd * 0.04 * dt)
            else
              local sfc = G.clamp(r.speed / math.max(effCap, 1), 0.0, 1.30)
              local gNow = G.engGear or 1
              local gearTorque = math.max(0.82, 1.12 - 0.10 * (gNow - 1))
              local bandMul = 0.85 + 0.25 * math.sin(G.clamp(G.engRpm or 0.4, 0.15, 1.0) * math.pi)
              local dragMul = G.calcDragMul(sfc)
              if r.speed < effCap then
                r.speed = math.min(effCap, r.speed + rAccel * gearTorque * bandMul * dragMul * dt)
              else
                r.speed = math.max(effCap, r.speed - maxSpd * 0.65 * dt)
              end
            end
            -- Dezenter Steigungs- und Kurvenwiderstand (Kurven werfen leicht in den oberen Zugbereich zurueck)
            if (not isAirborne) and (not starActive) and (not onJumpZone) then
              if slopeNow > 0.06 then
                r.speed = math.max(maxSpd * 0.35, r.speed - (slopeNow - 0.06) * maxSpd * 0.28 * dt)
              end
              if (not G.drifting) and math.abs(rawSteer) > 0.55 and r.speed > effCap * 0.90 then
                r.speed = math.max(effCap * 0.91, r.speed - maxSpd * 0.14 * (math.abs(rawSteer) - 0.55) * dt)
              end
            end
          end
        end

        local steerInput = rawSteer
        if G.drifting then
          local along = steerInput * G.driftDir
          if along >= 0 then
            steerInput = G.driftDir * (0.28 + 0.64 * along)
          else
            steerInput = G.driftDir * (0.28 + 0.48 * along)
          end
        end
        if sg and sg.slippery and not isAirborne then
          -- Einmal pro Runde und Eis-Zone ein Hinweis, falls die Strecke einen iceTxt hat
          local iceKey = r.lap * 16 + (sg.zone or 0)
          local tmIce = G.TRACKS[G.trackIdx]
          if tmIce and tmIce.iceTxt and G._iceBubbleKey ~= iceKey then
            G._iceBubbleKey = iceKey
            G.showBubble(G.trackQuip(pl.drv, "ice", tmIce.iceTxt), 1.4, G.C.padCyan)
          end
        end
        if sg and sg.slippery and not isAirborne and not G.drifting then
          steerInput = steerInput * 1.24
        end
        if spinning then steerInput = 0 end
        local spdFrac = G.clamp(r.speed / maxSpd, offSoft and 0.32 or 0.15, 1.1)

        if G.use3d then
          if G.assistOn and not isAirborne then
            if math.abs(rawSteer) < 0.08 and math.abs(r.x) > 0.65 then
              r.x = r.x - G.clamp(r.x * 0.85, -0.9, 0.9) * dt
            end
            r.relYaw = r.relYaw * math.exp(-1.6 * dt)
          end
          if G.gliderTimer > 0 then
            -- Traeges, geschmeidiges Segel-Banking: Kurven entstehen aus der Schraeglage!
            local bankRate = (math.abs(steerInput) > 0.05) and 3.4 or 2.8
            G.airRoll = G.airRoll + (steerInput - G.airRoll) * (1.0 - math.exp(-bankRate * dt))
            local turnSpd = 0.78 * kp.hndMul
            r.relYaw = r.relYaw + G.airRoll * turnSpd * spdFrac * dt
          else
            G.airRoll = G.airRoll * math.exp(-8.0 * dt)
            G.airPitch = G.airPitch * math.exp(-8.0 * dt)
            local turnSpd = (G.drifting and 1.18 or 1.25) * kp.hndMul
            r.relYaw = r.relYaw + steerInput * turnSpd * spdFrac * dt
          end
          local cosR = math.cos(r.relYaw)
          local dzStep = r.speed * math.max(0.20, cosR) * dt
          local dTrackYaw = (sg.dYaw or 0) * (dzStep / G.SEG_LEN)
          local maxYaw = G.drifting and 0.82 or 1.15
          r.relYaw = G.clamp(r.relYaw - dTrackYaw, -maxYaw, maxYaw)
          local worldStep = r.speed * ((sg.ds or 4.8) / G.SEG_LEN) * dt
          local nextX = r.x + (worldStep * math.sin(r.relYaw)) / (sg.hw or 6.0)

          if not isAirborne and sg.wallL and nextX < -sg.wallL then
            local hard = (math.abs(r.relYaw) > 0.38 and r.speed > maxSpd * 0.55)
            r.x = nextX
            emitWallBump(r, -1, hard, true)
          elseif not isAirborne and sg.wallR and nextX > sg.wallR then
            local hard = (math.abs(r.relYaw) > 0.38 and r.speed > maxSpd * 0.55)
            r.x = nextX
            emitWallBump(r, 1, hard, true)
          else
            local maxAirX = isAirborne and 2.45 or 1.78
            r.x = G.clamp(nextX, -maxAirX, maxAirX)
          end
          playerDzStep = dzStep

          local canFall = (not isAirborne) and (not sg.gap) and (not sg.glide) and (not sg.launchBoost)
                          and (G.gliderTimer <= 0) and ((G.airAlt or 0) <= 0.15) and ((sg.wy or 0) >= 4.0)
                          and (not sg.solidGround) -- Gelaende neben der Fahrbahn: kein Absturz
          if canFall and ((r.x < -1.28 and not sg.wallL) or (r.x > 1.28 and not sg.wallR)) then
            G.fallTimer = 1.15
            if G.PROG then G.PROG.onFall() end
            G.fallSide = (r.x < 0) and -1 or 1
            G.fallDropY = 0.0
            G.fallVy = 2.0
            G.fallZ = r.z
            G.onCurb = false
            G.releaseDrift(false)
            sfx.play("spin")
            -- Absturz-Text: Fahrer-Spruch "fall" bzw. Strecken-Text fallTxt (optional)
            local tmFall = G.TRACKS[G.trackIdx]
            G.showBubble(G.trackQuip(r.drv, "fall", (tmFall and tmFall.fallTxt) or "WHOA!! ABGESTUERZT!"),
                         1.3, G.C.orange)
          end
        else
          local effCurvePush = G.assistOn and (tier.curvePush * 0.45) or tier.curvePush
          local latSpd = (G.drifting and 2.55 or 3.25) * kp.hndMul
          r.x = r.x + steerInput * latSpd * spdFrac * dt
          r.x = r.x - sg.curve * (r.speed / maxSpd) * effCurvePush * dt
          if (G.trackIdx == 3) and math.abs(r.x) > 1.38 then
            emitWallBump(r, (r.x < 0) and -1 or 1, math.abs(r.steerVis) > 0.65, true)
          else
            r.x = G.clamp(r.x, -1.78, 1.78)
          end
        end

        local steerRate = (math.abs(steerInput) > 0.05) and 11.0 or 5.5
        r.steerVis = r.steerVis + (steerInput - r.steerVis) * (1.0 - math.exp(-steerRate * dt))

        local doReset = false
        if isAirborne or (G.fallTimer or 0) > 0 then
          r.stallTimer = 0
        elseif offHard and r.speed < 45 then
          r.stallTimer = r.stallTimer + dt
          doReset = (r.stallTimer >= 0.40)
        elseif offSoft then
          r.stallTimer = r.stallTimer + dt * 0.45
          doReset = (r.stallTimer >= 1.15)
        else
          r.stallTimer = 0
        end
        if doReset then
          r.x = 0.0; r.relYaw = 0.0; r.speed = 500; r.stallTimer = 0; r.blinkTimer = 1.0
          G.releaseDrift(false)
          sfx.play("hop")
          G.showBubble(G.trackQuip(pl.drv, "stall", (G.trackIdx >= 3) and G.TRACKS[G.trackIdx].stallTxt or G.getQuip(pl.drv, "stall")), 1.5, G.C.amber)
        end
        end
      elseif r.isRemote or ((G.MP.role == "client") and not r.isPlayer) then
        local rxAgo = now - (r.netRxAt or 0)
        if r.isRemote and rxAgo > 5.0 and G.MP.role == "host" then
          r.isRemote = false
        else
          local predZ = ((r.netZ or r.z) + (r.netSpeed or 0) * math.min(rxAgo, 0.12)) % G.TRACK_LEN
          local dz = predZ - r.z
          if dz > G.TRACK_LEN * 0.5 then dz = dz - G.TRACK_LEN
          elseif dz < -G.TRACK_LEN * 0.5 then dz = dz + G.TRACK_LEN end
          local kLerp = 1.0 - math.exp(-16.0 * dt)
          r.z = (r.z + dz * kLerp + G.TRACK_LEN) % G.TRACK_LEN
          r.x = r.x + ((r.netX or r.x) - r.x) * kLerp
          r.speed = r.netSpeed or r.speed
          r.relYaw = r.netYaw or r.relYaw
          r.steerVis = r.netSteerVis or r.steerVis
          r.lap = r.netLap or r.lap
        end
      else
        G.AI.updateKart(r, idx, dt, now, maxSpd, rAccel, cap, sg, segIdx, baseCap)
      end

      -- Streckenfortschritt & Rundenwertung
      local oldZ = r.z
      if not r.isRemote and not ((G.MP.role == "client") and not r.isPlayer) then
        r.z = r.z + ((r.isPlayer and G.use3d) and playerDzStep or r.speed * dt)
        if r.z >= G.TRACK_LEN then
          r.z = r.z - G.TRACK_LEN
          if not r.finished then
            r.lap = r.lap + 1
            if r.isPlayer then
              if r.lap > G.TOTAL_LAPS then
                r.finished = true
                r.finishTime = G.raceTime
                r.totalZ = G.TOTAL_LAPS * G.TRACK_LEN + math.max(1, 50000 - r.finishTime * 100)
                local sortedNow = G.computeSortedRaceRanks()
                G.finishMenuSave()
                if G.MP.active then
                  -- Im Multiplayer weiter simulieren & senden, bis alle menschlichen Fahrer im Ziel sind!
                  G.clientFinWait = 0
                  G.releaseDrift(false)
                  if sfx.engine then sfx.engine(r.kartIdx or 1, 0, 0, 0, 0, 0, false) end
                  sfx.play(r.rank <= 3 and "victory" or "lap")
                  G.showBubble(string.format("IM ZIEL! %d. PLATZ! Warte...", r.rank), 4.0, G.C.gold)
                elseif G.gpActive then
                  G.spawnConfetti()
                  sfx.stop()
                  if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
                  for rk, sr in ipairs(sortedNow) do
                    local pts = G.GP_POINTS[rk] or 1
                    G.gpTotals[sr.drv] = (G.gpTotals[sr.drv] or 0) + pts
                    G.gpLastPts[sr.drv] = pts; G.gpLastRank[sr.drv] = rk
                  end
                  if G.PROG then G.PROG.onRaceFinish(r) end
                  G.sortGpStandingsOrder()
                  G.state = "gp_standings"
                  G.MP.endFocus = 1
                  sfx.play(r.rank <= 3 and "victory" or "clear")
                  game.set_hud(string.format("%s %d/%d beendet · %d. Platz!", G.gpCupName or "Cup", G.gpRaceIdx, G.getActiveGpCount(), r.rank))
                else
                  if G.PROG then G.PROG.onRaceFinish(r) end
                  sfx.stop()
                  if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
                  G.UI.enterRaceFinish(sortedNow)
                end
              else
                sfx.play("lap")
                if r.lap == G.TOTAL_LAPS then
                  if sfx.bgm_tempo then G.curBgmTempo = 1.10; sfx.bgm_tempo(1.10) end
                  G.showBubble("LETZTE RUNDE! TEMPO UP!", 1.8, G.C.orange)
                else
                  G.showBubble(string.format("RUNDE %d / %d!", r.lap, G.TOTAL_LAPS), 1.6, G.C.amber)
                end
              end
            elseif r.lap > G.TOTAL_LAPS then
              r.finished = true; r.finishTime = G.raceTime
            end
          end
        elseif oldZ < 0 then
          r.z = r.z + G.TRACK_LEN
        end
      end
      if r.finished then
        r.totalZ = G.TOTAL_LAPS * G.TRACK_LEN + math.max(1, 50000 - (r.finishTime or G.raceTime) * 100)
      else
        r.totalZ = (r.lap - 1) * G.TRACK_LEN + r.z
      end

      local plFalling = (r.isPlayer and (G.fallTimer or 0) > 0)
      if not plFalling and sg.boost and math.abs(r.x - sg.boostLane) < 0.36 and not spinning then
        if r.isPlayer and r.boostTimer <= 0.1 then
          sfx.play("boost")
          G.spawnEmote(r, "star", 0.9)
          local bTxt = G.trackQuip(pl.drv, "boost", (G.trackIdx == 1) and G.getQuip(pl.drv, "boost") or G.TRACKS[G.trackIdx].boostTxt)
          G.showBubble(bTxt, 1.4, G.C.gold)
        end
        r.boostTimer = math.max(r.boostTimer, 1.65)
        r.squashY = -0.14
      end

      -- Ballon-Ring auf einer Flugstrecke: Durchflug in seiner Spur gibt Turbo (einmal je Runde)
      local ring = sg.airRing
      if ring and ring.kind == "turbo" and not plFalling and math.abs(r.x - ring.lane) < (ring.half or 0.42) then
        r._ringLap = r._ringLap or {}
        if r._ringLap[segIdx] ~= r.lap then
          r._ringLap[segIdx] = r.lap
          r.boostTimer = math.max(r.boostTimer, 1.95)
          if r.isPlayer then
            sfx.play("boost")
            G.spawnEmote(r, "star", 0.9)
            G.showBubble(ring.txt or "BALLON-TURBO!", 1.2, G.C.gold)
          end
        end
      end

      local curSgAfter = G.segs[(math.floor(r.z / G.SEG_LEN) % G.NUM_SEGS) + 1] or sg
      if curSgAfter.launchBoost then
        if (not r.isPlayer) or math.abs(r.x) <= 0.85 then
          r.boostTimer = math.max(r.boostTimer, 1.95)
          r.speed = math.max(r.speed, maxSpd * 1.14)
        end
        if r.isPlayer and r._lastLaunchSeg ~= segIdx then
          r._lastLaunchSeg = segIdx
          local nxtJId = curSgAfter.jumpId
          if not nxtJId then
            for look = 1, 8 do
              local ls = G.segs[((segIdx + look - 1) % G.NUM_SEGS) + 1]
              if ls and ls.jumpId then nxtJId = ls.jumpId; break end
            end
          end
          G.R3H.airJumpId = nxtJId
          if curSgAfter.ballistic then
            -- Rampensprung: die Strecke gibt die Wurfparabel vor, nur ein kleiner Abstoss
            G.airVy = math.max(G.airVy, 1.6)
            sfx.play("hop")
          else
            G.gliderTimer = math.max(G.gliderTimer, 2.8)
            G.airVy = math.max(G.airVy, 7.4)
            G.airAlt = math.max(G.airAlt, 0.55)
            G.gliderOpen = math.max(G.gliderOpen, 0.04)
            if G.hopZ < 14 then G.hopVz = 235 end
            sfx.play("glider")
          end
          local tmLaunch = G.TRACKS[G.trackIdx]
          local launchTxt = curSgAfter.launchTxt or (tmLaunch and tmLaunch.launchTxt)
          if launchTxt then
            G.showBubble(G.trackQuip(r.drv, "jump", launchTxt), 1.6, G.C.gold)
          elseif G.trackIdx == 6 and curSgAfter.zone == 2 then
            G.showBubble("KATZENLEITER-GLEITER!", 1.5, G.C.padCyan)
          elseif G.trackIdx == 7 then
            G.showBubble("FISCHTHEKEN-MEGA-SPRUNG!!", 1.6, G.C.gold)
          else
            G.showBubble("MEGA-FLUGSPRUNG!!", 1.6, G.C.gold)
          end
        end
      elseif curSgAfter.glide or curSgAfter.gap then
        if r.isPlayer then
          local jId = curSgAfter.jumpId or G.R3H.airJumpId
          G.R3H.airJumpId = jId
          local jz = (G.R3H.jumps and jId) and G.R3H.jumps[jId] or nil
          if curSgAfter.gap and jz and jz.minSpd > 0 and r.speed < maxSpd * jz.minSpd and r.boostTimer <= 0 then
            r.z = (jz.respawnSeg - 1) * G.SEG_LEN; r.x = 0.0; r.relYaw = 0.0
            r.speed = maxSpd * 0.48; r.blinkTimer = 1.1; r.stallTimer = 0
            G.gliderTimer = 0; G.hopZ, G.hopVz = 0, 0; G.airAlt, G.airVy, G.airPitch, G.airRoll, G.gliderOpen = 0, 0, 0, 0, 0; G.R3H.airJumpId = nil; G.cam3dReady = false
            G.balGlide, G.balFlight = false, nil
            G.releaseDrift(false); sfx.play("spin"); G.showBubble(jz.missTxt, 1.8, G.C.orange)
          elseif not curSgAfter.ballistic then
            G.gliderTimer = math.max(G.gliderTimer, 0.45)
          elseif curSgAfter.gap and G.balFlight == nil and not G.balGlide then
            G.balFlight = 0.0   -- Kante verlassen: Uhr fuer das Oeffnen des Schirms
          end
        end
      elseif r.isPlayer and G.R3H.airJumpId then
        local jz = G.R3H.jumps and G.R3H.jumps[G.R3H.airJumpId] or nil
        if jz and math.abs(r.x) > jz.landHalfX then
          r.z = (jz.respawnSeg - 1) * G.SEG_LEN; r.x = 0.0; r.relYaw = 0.0
          r.speed = maxSpd * 0.48; r.blinkTimer = 1.1; r.stallTimer = 0
          G.gliderTimer = 0; G.hopZ, G.hopVz = 0, 0; G.airAlt, G.airVy, G.airPitch, G.airRoll, G.gliderOpen = 0, 0, 0, 0, 0; G.R3H.airJumpId = nil; G.cam3dReady = false
            G.balGlide, G.balFlight = false, nil
          G.releaseDrift(false); sfx.play("spin"); G.showBubble(jz.missTxt, 1.8, G.C.orange)
        else
          r.x = G.clamp(r.x, -1.02, 1.02)
          G.gliderTimer = math.min(G.gliderTimer, 0.95)
          G.R3H.airJumpId = nil
        end
      end
      if not curSgAfter.launchBoost and r.isPlayer then r._lastLaunchSeg = nil end

      if not plFalling and sg.jumpRamp and math.abs(r.x - sg.rampLane) < (sg.rampHalf or 0.38) and not spinning then
        if r.isPlayer and G.hopZ < 8 and G.airAlt < 0.25 then
          local mega = (sg.megaRamp == true)
          G.hopVz = mega and 375 or ((G.trackIdx == 4) and 340 or 295)
          G.airVy = math.max(G.airVy, mega and 6.2 or 4.5)
          G.airAlt = math.max(G.airAlt, 0.18)
          r.boostTimer = math.max(r.boostTimer, 1.35)
          sfx.play("hop")
          local jTxt = sg.rampTxt or ((G.trackIdx == 4) and "FLUG-SPRUNG IM MONDSCHEIN!" or G.trackQuip(pl.drv, "jump"))
          G.showBubble(jTxt, 1.5, G.C.gold)
        elseif not r.isPlayer then
          r.boostTimer = math.max(r.boostTimer, 1.35)
        end
      end

      if not plFalling and sg.puddle and math.abs(r.x - sg.puddleLane) < 0.36 and not starActive and not spinning and r.blinkTimer <= 0 then
        local spun = absorbOrSpin(r, 1.05, 0.55, G.trackQuip(r.drv, "puddle", (G.trackIdx >= 3) and G.TRACKS[G.trackIdx].puddleTxt or G.getQuip(r.drv, "puddle")), G.C.blue)
        if not r.isPlayer then r.targetLane = (sg.puddleLane > 0) and -0.55 or 0.55
        elseif spun then
          if G.PROG then G.PROG.onPuddleHit() end
          sfx.play("splash")
        end
      end

      if sg.hasBoxes then
        for _, slot in ipairs(sg.boxSlots or G.ALL_BOX_SLOTS) do
          local key = segIdx * 10 + slot
          if (G.boxRespawn[key] or 0) <= now and math.abs(r.x - G.LANES[slot]) < 0.28 then
            G.boxRespawn[key] = now + 4.5
            if not r.item then
              PHYS.giveRandomItem(r)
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
    for i = 1, #G.racers do
      for j = i + 1, #G.racers do
        local a, b = G.racers[i], G.racers[j]
        local dz = math.abs(a.z - b.z)
        if dz < 95 and math.abs(a.x - b.x) < 0.32 then
          if a.starTimer > 0 and b.spinTimer <= 0 then
            absorbOrSpin(b, 1.4, 0.4, nil, nil)
            if a.isPlayer then
              sfx.play("spin"); G.showBubble("Flausch-Rammstoss!", 1.1, G.C.gold)
              if G.MP.active and b.isRemote then G.MP.sendHit(j) end
            end
          elseif b.starTimer > 0 and a.spinTimer <= 0 then
            absorbOrSpin(a, 1.4, 0.4, nil, nil)
            if b.isPlayer then
              sfx.play("spin"); G.showBubble("Flausch-Rammstoss!", 1.1, G.C.gold)
              if G.MP.active and a.isRemote then G.MP.sendHit(i) end
            end
          else
            local push = (a.x < b.x) and -0.055 or 0.055
            a.x = G.clamp(a.x + push, -1.5, 1.5)
            b.x = G.clamp(b.x - push, -1.5, 1.5)
          end
        end
      end
    end

    -- 4) Zielsuchende Wollknaeuel & Miau-Hupen-Wellen
    for hi = #G.hornWaves, 1, -1 do
      G.hornWaves[hi].life = G.hornWaves[hi].life - dt
      if G.hornWaves[hi].life <= 0 then table.remove(G.hornWaves, hi) end
    end

    local localSl = G.MP.localSlot()
    local minWarnDist = 1e9
    local ownerTracking = false
    local baseYarnSpd = (tier and tier.yarnSpd) or math.max(4400, maxSpd * 2.30)
    for yi = #G.yarns, 1, -1 do
      local y = G.yarns[yi]
      y.life = y.life - dt
      local prevZ = y.z
      if y.kind == "soccer" then
        local ballSpd = math.max(baseYarnSpd * 1.10, maxSpd * 2.1)
        local stepZ = ballSpd * dt
        y.z = (y.z + stepZ) % G.TRACK_LEN
        y.x = y.x + (y.vx or 0.6) * dt
        if y.x > 0.92 then y.x = 0.92; y.vx = -math.abs(y.vx or 0.6)
        elseif y.x < -0.92 then y.x = -0.92; y.vx = math.abs(y.vx or 0.6) end
        for ri = 1, #G.racers do
          if ri ~= y.owner then
            local r = G.racers[ri]
            local prevRel = (r.z - prevZ + G.TRACK_LEN) % G.TRACK_LEN
            local dz = math.abs(r.z - y.z)
            if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
            if (dz < 150 or prevRel <= stepZ + 150) and math.abs(r.x - y.x) < 0.46 then
              if absorbOrSpin(r, 1.9, 0.30, "TOOOOR!! VOLLTREFFER!", G.C.green) then
                sfx.play("spin")
                if y.owner == localSl and G.PROG then G.PROG.onYarnHit() end
              end
              y.life = 0; break
            end
          end
        end
      else
        local tgt = (y.target and G.racers[y.target]) or nil
        local yarnSpd = baseYarnSpd
        if tgt then
          yarnSpd = math.max(baseYarnSpd, (tgt.speed or 0) + maxSpd * 0.95)
          local relD = (tgt.z - y.z + G.TRACK_LEN) % G.TRACK_LEN
          if y.target == localSl and relD < minWarnDist then minWarnDist = relD end
          if y.owner == localSl then ownerTracking = true end
        end
        local stepZ = yarnSpd * dt
        y.z = (y.z + stepZ) % G.TRACK_LEN
        if tgt then
          local prevRel = (tgt.z - prevZ + G.TRACK_LEN) % G.TRACK_LEN
          local latRate = (prevRel < 900) and 14.0 or 8.0
          y.x = y.x + (tgt.x - y.x) * (1.0 - math.exp(-latRate * dt))
          local dz = math.abs(tgt.z - y.z)
          if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
          if (dz < 140 or prevRel <= stepZ + 140) and math.abs(tgt.x - y.x) < 0.48 then
            if absorbOrSpin(tgt, 2.0, 0.25, "Wollknaeuel-Volltreffer!", G.C.pink) then
              sfx.play("spin")
              if y.owner == localSl and G.PROG then G.PROG.onYarnHit() end
            end
            y.life = 0
          end
        else
          for ri = 1, #G.racers do
            if ri ~= y.owner then
              local r = G.racers[ri]
              local prevRel = (r.z - prevZ + G.TRACK_LEN) % G.TRACK_LEN
              local dz = math.abs(r.z - y.z)
              if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
              if (dz < 140 or prevRel <= stepZ + 140) and math.abs(r.x - y.x) < 0.44 then
                if absorbOrSpin(r, 2.0, 0.25, "Wollknaeuel-Volltreffer!", G.C.pink) then
                  sfx.play("spin")
                  if y.owner == localSl and G.PROG then G.PROG.onYarnHit() end
                end
                y.life = 0
                break
              end
            end
          end
        end
      end
      if y.life <= 0 then table.remove(G.yarns, yi) end
    end

    -- Zielsucher-Audio fuer Ziel (dringliche Warnung) & Schuetzen (dezentes Tracking-Ping)
    G.homingWarnCd = math.max(0, (G.homingWarnCd or 0) - dt)
    G.homingTrackCd = math.max(0, (G.homingTrackCd or 0) - dt)
    if minWarnDist < 12000 then
      local urg = G.clamp(1.0 - (minWarnDist / 12000.0), 0.0, 1.0)
      G.homingWarnActive = true
      G.homingWarnUrgency = urg
      if G.homingWarnCd <= 0 then
        sfx.play("homing_warn")
        G.homingWarnCd = 0.48 - 0.34 * urg
      end
    else
      G.homingWarnActive = false
      G.homingWarnUrgency = 0
    end
    if ownerTracking and G.homingTrackCd <= 0 and not G.homingWarnActive then
      sfx.play("homing_track")
      G.homingTrackCd = 0.34
    end

    -- 5) Futter- & Klemmbaustein-Fallen
    for ti = #G.traps, 1, -1 do
      local tr = G.traps[ti]
      tr.life = tr.life - dt
      local isBrick = (tr.kind == "bricks")
      local hitW = isBrick and 0.48 or 0.34
      local msg = isBrick and "AUA! AUF EINEN BAUSTEIN GETRETEN!" or "Iiih, Trockenfutter!"
      local msgC = isBrick and G.C.red or G.C.orange
      for ri = 1, #G.racers do
        local r = G.racers[ri]
        if r.spinTimer <= 0 and r.starTimer <= 0 and r.blinkTimer <= 0 then
          local dz = math.abs(r.z - tr.z)
          if dz < (isBrick and 115 or 95) and math.abs(r.x - tr.x) < hitW then
            if absorbOrSpin(r, isBrick and 1.65 or 1.35, isBrick and 0.34 or 0.42, msg, msgC) then
              sfx.play("spin")
            end
            tr.life = 0
            break
          end
        end
      end
      if tr.life <= 0 then table.remove(G.traps, ti) end
    end

    -- 5b) Patrouillierende Saugroboter
    if #G.vacuums > 0 then
      for _, v in ipairs(G.vacuums) do
        local vx = math.sin(now * 1.45 + v.phase) * 0.72
        for ri = 1, #G.racers do
          local r = G.racers[ri]
          local dz = math.abs(r.z - v.z)
          if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
          if r.isPlayer then
            if dz < 95 and math.abs(r.x - vx) < 0.34 and G.hopZ < 24 and r.starTimer <= 0 and r.blinkTimer <= 0 and r.spinTimer <= 0 then
              if absorbOrSpin(r, 1.05, 0.52, G.getQuip(pl.drv, "vacHit"), G.C.padCyan) then
                sfx.play("hiss")
                if G.PROG then G.PROG.onVacHit() end
              end
              v.alertedLap = r.lap
            elseif dz < 130 and math.abs(r.x - vx) >= 0.36 and v.alertedLap ~= r.lap then
              v.alertedLap = r.lap
              G.showBubble(G.getQuip(pl.drv, "vacOk"), 1.3, G.C.teal)
            end
          elseif dz < 88 and math.abs(r.x - vx) < 0.32 and r.starTimer <= 0 and r.spinTimer <= 0 and r.blinkTimer <= 0 then
            absorbOrSpin(r, 0.9, 0.62, nil, nil)
            r.targetLane = (vx > 0) and -0.55 or 0.55
          end
        end
      end
    end

    -- 5c) Dynamische 3D-Hindernisse (Ausflug & Supermarkt!)
    if #G.dynObs > 0 then
      for _, ob in ipairs(G.dynObs) do
        local ox = G.evalDynObsX(ob, now)
        local hitHalf = (ob.kind == "garageCar" or ob.kind == "smCart") and 0.42 or 0.34
        for ri = 1, #G.racers do
          local r = G.racers[ri]
          local dz = math.abs(r.z - ob.z)
          if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
          if r.isPlayer then
            local hopped = ob.low and G.hopZ >= 16
            if dz < 96 and math.abs(r.x - ox) < hitHalf and not hopped and G.gliderTimer <= 0 and r.starTimer <= 0 and r.blinkTimer <= 0 and r.spinTimer <= 0 then
              local obHit = ob.hitKey and G.trackQuip(r.drv, ob.hitKey, ob.hitTxt) or ob.hitTxt
              if absorbOrSpin(r, 0.90, 0.48, obHit, G.C.amber) then sfx.play("hiss") end
              ob.alertedLap = r.lap
            elseif dz < 130 and (math.abs(r.x - ox) >= hitHalf or hopped) and ob.alertedLap ~= r.lap then
              ob.alertedLap = r.lap
              G.showBubble(ob.okKey and G.trackQuip(r.drv, ob.okKey, ob.okTxt) or ob.okTxt, 1.3, G.C.green)
            end
          elseif dz < 90 and math.abs(r.x - ox) < hitHalf and r.starTimer <= 0 and r.spinTimer <= 0 and r.blinkTimer <= 0 then
            absorbOrSpin(r, 0.85, 0.62, nil, nil)
            r.targetLane = (ox > 0) and -0.58 or 0.58
          end
        end
      end
    end

    -- 6) Platzierungen sortieren & Emote bei Ueberholen
    local sortedAll = G.computeSortedRaceRanks()

    -- Multiplayer: Autoritative Zielauswertung durch Host sobald alle menschlichen Spieler im Ziel sind (oder 15s Timeout)
    if G.MP.active and G.state == "race" then
      if G.MP.role == "host" and not G.mpFinishSent then
        local anyFin, allFin = false, true
        if G.racers[1] then
          if G.racers[1].finished then anyFin = true else allFin = false end
        end
        for s = 2, 6 do
          if G.MP.peers[s] and G.racers[s] then
            if G.racers[s].finished then anyFin = true else allFin = false end
          end
        end
        if anyFin then
          G.mpFinishWaitTimer = (G.mpFinishWaitTimer or 0) + dt
          if allFin or G.mpFinishWaitTimer >= 15.0 then
            G.mpFinishSent = true
            if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
            sfx.stop()
            G.MP.sendFinishSync(sortedAll)
            if G.gpActive then
              G.spawnConfetti()
              for rk, sr in ipairs(sortedAll) do
                local pts = G.GP_POINTS[rk] or 1
                G.gpTotals[sr.drv] = (G.gpTotals[sr.drv] or 0) + pts
                G.gpLastPts[sr.drv] = pts; G.gpLastRank[sr.drv] = rk
              end
              G.sortGpStandingsOrder()
              G.state = "gp_standings"
              G.MP.endFocus = 1
              G.MP.sendGpSync("gp_standings")
              sfx.play((pl and pl.rank <= 3) and "victory" or "clear")
              game.set_hud(string.format("WLAN %s %d/%d · %d. Platz!", G.gpCupName or "Cup", G.gpRaceIdx, G.getActiveGpCount(), (pl and pl.rank) or 1))
            else
              G.UI.enterRaceFinish(sortedAll)
            end
            return
          end
        end
      elseif G.MP.role == "client" and pl and pl.finished then
        G.clientFinWait = (G.clientFinWait or 0) + dt
        if G.clientFinWait >= 18.0 then
          if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
          sfx.stop()
          if G.gpActive then
            G.spawnConfetti(); G.state = "gp_standings"; G.MP.endFocus = 1
          else
            G.UI.enterRaceFinish(sortedAll)
          end
          return
        end
      end
    end

    if pl and (not pl.finished) and pl.rank < G.prevPlRank and G.raceTime > 2.5 and (now - G.lastPassQuipAt) > 4.5 then
      G.lastPassQuipAt = now
      G.spawnEmote(pl, "cheer", 1.1)
      G.showBubble(G.trackQuip(pl.drv, "pass"), 1.4, G.C.green)
    end
    if pl then G.prevPlRank = pl.rank end

    -- 4-Band Sportwagen-Getriebe + NOS / Blow-Off / Fehlzuendungen / Tunnel-Echo
    if sfx.engine and pl then
      if pl.finished or G.MP.paused or G.state ~= "race" then
        sfx.engine(pl.kartIdx or 1, 0, 0, 0, 0, 0, false, 0, 0)
        if sfx.engine_rival then
          sfx.engine_rival(1, 1, 0, 0, 1.0, false)
          sfx.engine_rival(2, 1, 0, 0, 1.0, false)
        end
        G.engPrevBoost = false
      else
        local KART_GEARS = {
          [1] = { 0.44, 0.68, 0.86, 1.06, 1.36 }, -- Klassik-Flitzer F1 V10 (4 lange + Boost-G5)
          [2] = { 0.46, 0.70, 0.90, 1.12, 1.44 }, -- Zoomie-GT 6-Zyl (4 lange + Boost-G5)
          [3] = { 0.43, 0.70, 1.04, 1.34 },       -- Karton-Racer 50cc Schalt-Moped (3 knackige Gaenge + Boost-G4)
          [4] = { 0.48, 0.75, 1.06, 1.38 },       -- Kratzbaum-Buggy V8 (3 lange + Boost-G4)
        }
        local kIdx = kartSoundBank(pl.kartIdx)
        local isF1    = (kIdx == 1)
        local isGT    = (kIdx == 2)
        local isMoped = (kIdx == 3)
        local isV8    = (kIdx == 4)
        local isProp  = true
        local shiftDur = isF1 and 0.048 or (isGT and 0.062 or (isMoped and 0.078 or 0.072))
        local blipDur  = isF1 and 0.085 or (isGT and 0.095 or (isMoped and 0.105 or 0.100))
        local loMul    = isF1 and 0.66  or 0.74
        local gears    = KART_GEARS[kIdx]
        G.engMaxGear = #gears
        local g = G.clamp(G.engGear or 1, 1, #gears)
        local spd01 = G.clamp(pl.speed / math.max(maxSpd, 1), 0, 1.50)
        local function calcGearRpm(gg)
          local hi = gears[gg]
          if isProp then
            return G.clamp(0.16 + 0.82 * (spd01 / math.max(hi, 0.10)), 0.16, 1.14)
          end
          local lo = (gg == 1) and 0.0 or (gears[gg - 1] * loMul)
          return G.clamp(0.24 + 0.74 * ((spd01 - lo) / math.max(0.08, hi - lo)), 0.14, 1.14)
        end
        local rawRpm = (pl.spinTimer > 0) and 0.16 or calcGearRpm(g)

        local isBoostingNow = (pl.boostTimer > 0)
        if isBoostingNow and not G.engPrevBoost then
          sfx.play("nos_hit")
        elseif (not isBoostingNow) and G.engPrevBoost then
          sfx.play("backfire")
        end
        G.engPrevBoost = isBoostingNow

        if (G.engGearHold or 0) > 0 then G.engGearHold = math.max(0, G.engGearHold - dt) end
        if (G.engShiftCut or 0) > 0 then G.engShiftCut = math.max(0, G.engShiftCut - dt) end
        if (G.engBlipTimer or 0) > 0 then G.engBlipTimer = math.max(0, G.engBlipTimer - dt) end
        local upThr = isProp and 0.95 or 0.94
        local dnThr = isProp and (brakeHeld and 0.64 or 0.56) or (brakeHeld and 0.50 or 0.38)
        local hasOverdrive = true
        local isAir = ((G.airAlt or 0) > 0.25 or G.gliderTimer > 0)
        local odBlock = hasOverdrive and (g == #gears - 1) and (not isBoostingNow) and (spd01 <= gears[g] * 0.97)
        local odDown  = hasOverdrive and (g == #gears) and (not isBoostingNow) and (spd01 <= (isMoped and 0.99 or (isGT and 1.10 or 1.03)))
        if (not isAir) and pl.spinTimer <= 0 and (not brakeHeld) and (G.engGearHold or 0) <= 0 and (not odBlock) and rawRpm > upThr and g < #gears then
          g = g + 1
          G.engShiftCut = shiftDur
          G.engGearHold = isProp and 0.38 or 0.48
          G.engCruiseT = 0
          if isGT and isBoostingNow then
            sfx.play("bov")
          elseif (kIdx == 1 or kIdx == 3 or kIdx == 4) and isBoostingNow then
            sfx.play("shift_pop")
          end
          if isProp then
            rawRpm = calcGearRpm(g)
          else
            local lo = (g == 1) and 0.0 or (gears[g - 1] * loMul)
            local hi = gears[g]
            rawRpm = G.clamp(0.50 + 0.26 * ((spd01 - lo) / math.max(0.08, hi - lo)), 0.48, 0.74)
          end
        elseif (not isAir) and pl.spinTimer <= 0 and (G.engGearHold or 0) <= 0 and (rawRpm < dnThr or odDown) and g > 1 then
          g = g - 1
          if not odDown then G.engBlipTimer = blipDur end
          G.engGearHold = odDown and 0.35 or (isProp and 0.22 or 0.32)
          G.engCruiseT = 0
          if odDown then G.engTopCreep = 0 end
          if brakeHeld and g >= 2 then sfx.play("shift_pop") end
          if isProp then
            rawRpm = calcGearRpm(g)
          else
            rawRpm = math.min(1.00, rawRpm + 0.22)
          end
        end
        G.engGear = g

        local dv = (pl.speed - (G.engPrevSpd or pl.speed)) / math.max(dt, 0.01)
        G.engPrevSpd = pl.speed
        local segNow = G.segs[(math.floor(pl.z / G.SEG_LEN) % G.NUM_SEGS) + 1]
        local slope = (segNow and segNow.ty) or 0
        local isAir = ((G.airAlt or 0) > 0.25 or G.gliderTimer > 0)
        local boost01 = isBoostingNow and 1.0 or 0.0
        local drift01 = G.drifting and G.clamp(0.45 + (G.driftCharge or 0) * 0.35, 0.0, 1.0) or 0.0
        local tunnel01 = (segNow and (segNow.tunnel or 0) > 0) and 1.0 or 0.0

        local loadTgt
        if brakeHeld then
          loadTgt = isProp and 0.12 or 0.10
          G.engCruiseT = 0
        elseif isAir then
          -- Ausgekuppeltes ruhiges Segeln (Ausnahme: Boost heult kurz auf!)
          loadTgt = isBoostingNow and 0.65 or 0.14
          if not isBoostingNow then
            local coastRpm = 0.30 + 0.06 * math.max(0, -(G.airPitch or 0))
            rawRpm = (G.engRpm or coastRpm) + (coastRpm - (G.engRpm or coastRpm)) * math.min(1.0, dt * 4.5)
          end
          G.engCruiseT = 0
        else
          loadTgt = G.clamp((isProp and 0.62 or 0.56) + (dv / math.max(accel, 1)) * 0.36 + slope * 1.4 + boost01 * 0.30, 0.24, 1.0)
          if math.abs(dv) < 48 and not G.drifting and boost01 <= 0 and math.abs(slope) < 0.04 then
            G.engCruiseT = math.min(3.5, (G.engCruiseT or 0) + dt)
            loadTgt = loadTgt * (1.0 - 0.22 * G.clamp((G.engCruiseT - 0.4) / 1.8, 0, 1))
          else
            G.engCruiseT = 0
          end
        end

        -- Langer asymptotischer Drehzahl-Anstieg bei Vollgas auf Geraden (alle 4 Karts, ohne Boost)
        if isProp and (not brakeHeld) and (not isBoostingNow) and (not pl.postBoostTarget) and (not isAir) and pl.spinTimer <= 0 and spd01 >= (isGT and 0.96 or (isMoped and 0.91 or 0.93)) and math.abs(rawSteer) < 0.55 then
          G.engTopCreep = (G.engTopCreep or 0) + (1.0 - (G.engTopCreep or 0)) * math.min(1.0, dt * 0.18)
        else
          G.engTopCreep = math.max(0.0, (G.engTopCreep or 0) - dt * 1.4)
        end
        if isProp and (not isBoostingNow) and (G.engTopCreep or 0) > 0.001 then
          rawRpm = math.min(0.985, rawRpm + (G.engTopCreep or 0) * 0.038)
        end
        if (G.engCruiseT or 0) > 0.5 and (not isBoostingNow) and (not brakeHeld) then
          rawRpm = rawRpm + math.sin(now * 2.15) * 0.0045 * math.min(1.0, (G.engCruiseT or 0) * 0.5)
        end

        if (G.engBlipTimer or 0) > 0 then
          local bu = G.engBlipTimer / blipDur
          rawRpm = math.min(isProp and 1.12 or 1.10, rawRpm + (isProp and 0.16 or 0.18) * bu)
          loadTgt = math.max(loadTgt, (isProp and 0.92 or 0.85) * bu)
        end
        if boost01 > 0 then rawRpm = math.min(1.14, rawRpm + (isProp and 0.05 or 0.06)) end
        G.engRpm  = G.clamp(rawRpm, 0.14, 1.14)
        G.engLoad = loadTgt
        -- Cooler Drehzahlbegrenzer beim Turboboost bleibt!
        local limiter01 = ((not brakeHeld) and ((isBoostingNow and G.engRpm >= 0.985) or G.engRpm >= 1.04)) and 1.0 or 0.0
        G.engLimiter = limiter01
        local shift01 = G.clamp((G.engShiftCut or 0) / shiftDur, 0, 1)
        local air01 = isAir and G.clamp(0.45 + spd01 * 0.35 + math.max(0, -(G.airPitch or 0)) * 0.30, 0.20, 1.0) or 0.0
        sfx.engine(kIdx, G.engRpm, G.engLoad, drift01, boost01, shift01, true, tunnel01, limiter01, air01)

        -- Gegner-Motoren (bis zu 2 naechste Karts: Distanz-Daempfung + Doppler)
        if sfx.engine_rival then
          local top1, top2 = nil, nil
          local pwx, pwy, pwz = 0, 0, 0
          if G.use3d then pwx, pwy, pwz = G.evalTrack3D(pl.z, pl.x) end
          local dMax = 58.0
          for _, rv in ipairs(G.racers) do
            if rv ~= pl and not rv.finished then
              local dz = rv.z - pl.z
              if dz > G.TRACK_LEN * 0.5 then dz = dz - G.TRACK_LEN
              elseif dz < -G.TRACK_LEN * 0.5 then dz = dz + G.TRACK_LEN end
              local dist
              if G.use3d then
                local rwx, rwy, rwz = G.evalTrack3D(rv.z, rv.x)
                local dxw, dyw, dzw = rwx - pwx, rwy - pwy, rwz - pwz
                dist = math.sqrt(dxw * dxw + dyw * dyw + dzw * dzw)
              else
                local d2z = dz * 0.015
                local d2x = (rv.x - pl.x) * 2.2
                dist = math.sqrt(d2z * d2z + d2x * d2x)
              end
              if dist < dMax then
                local u = 1.0 - (dist / dMax)
                local gain = (u * math.sqrt(u)) * 0.80
                local rvSpd = rv.speed or 0
                local approach = 0.0
                if math.abs(dz) > 20.0 then
                  local signZ = (dz > 0) and 1.0 or -1.0
                  approach = (pl.speed - rvSpd) * signZ / math.max(maxSpd, 1)
                end
                local dop = G.clamp(1.0 + approach * 0.28, 0.76, 1.30)
                local rSpd01 = G.clamp(rvSpd / math.max(maxSpd, 1), 0, 1.35)
                local rGears = { 0.46, 0.78, 1.08, 1.36 }
                local rg = (rSpd01 < 0.42) and 1 or ((rSpd01 < 0.72) and 2 or ((rSpd01 < 1.02) and 3 or 4))
                local rRpm = G.clamp(0.24 + 0.74 * (rSpd01 / rGears[rg]) + ((rv.boostTimer or 0) > 0 and 0.06 or 0), 0.16, 1.12)
                local rk = kartSoundBank(rv.kartIdx)
                local ent = { gain = gain, k = rk, rpm = rRpm, dop = dop }
                if (not top1) or gain > top1.gain then
                  top2 = top1; top1 = ent
                elseif (not top2) or gain > top2.gain then
                  top2 = ent
                end
              end
            end
          end
          if top1 then sfx.engine_rival(1, top1.k, top1.rpm, top1.gain, top1.dop, true)
          else sfx.engine_rival(1, 1, 0, 0, 1.0, false) end
          if top2 then sfx.engine_rival(2, top2.k, top2.rpm, top2.gain, top2.dop, true)
          else sfx.engine_rival(2, 1, 0, 0, 1.0, false) end
        end
      end
    end

    if pl then
      -- Gold-Leckerli Sammelpruefung auf 3D-Strecken (Tracks 5..11)
      local trTreats = G.use3d and G.GOLD_TREATS and G.GOLD_TREATS[G.trackIdx]
      if trTreats and G.PROG and not pl.finished then
        for slot, trDef in ipairs(trTreats) do
          if not G.PROG.isTreatCollected(G.trackIdx, slot) then
            local tz = (trDef.segFrac or 0.25) * G.TRACK_LEN
            local dz = math.abs(pl.z - tz)
            if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
            if dz < 165 and math.abs(pl.x - (trDef.x or 0)) < 0.52 then
              G.PROG.onCollectTreat(G.trackIdx, slot)
              G.spawnEmote(pl, "star", 1.1)
            end
          end
        end
      end
      local baseIdx = (math.floor(pl.z / G.SEG_LEN) % G.NUM_SEGS) + 1
      if G.use3d and pl.lap == 1 then
        local zNow = G.segs[baseIdx].zone or 1
        if zNow ~= G.lastZoneId then
          G.lastZoneId = zNow
          local tmZone = G.TRACKS[G.trackIdx]
          local tbl = (tmZone and tmZone.zoneCallouts) or (G.trackIdx == 7) and G.Z7_CALLOUTS or ((G.trackIdx == 6) and G.Z6_CALLOUTS or G.Z5_CALLOUTS)
          local co = tbl and tbl[zNow]
          if co then G.showBubble(co, 1.5, G.C.amber) end
        end
      end
      G.skyScroll = G.skyScroll + (G.segs[baseIdx].curve or 0) * (pl.speed / maxSpd) * dt * 22.0
    end
  end
end
