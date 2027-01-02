return function(G)
  local AI = {}
  G.AI = AI

  -- Dieselben Turbos, die auch der Spieler bekommt: Drift und Windschatten (Regeln in physics.lua).
  function AI.updateTurbos(r, dt, maxSpd, diff, spinning, think)
    -- Drift: laedt sich waehrend der Kurve auf und zuendet am Kurvenausgang
    if r.aiDrifting then
      r.aiDriftCharge = (r.aiDriftCharge or 0) + dt * G.MODS.perf(r).charge
    elseif (r.aiDriftCharge or 0) > 0 then
      local charge = r.aiDriftCharge
      r.aiDriftCharge = 0
      if charge >= G.DRIFT_MINI and not spinning and math.random() < (diff.driftTurbo or 0) then
        local _, tier = G.driftTier(charge)
        r.boostTimer = math.max(r.boostTimer, tier.boost * G.MODS.perf(r).turbo)
        r.squashY = -0.14
      end
    end
    -- Windschatten
    if (diff.draftGain or 0) <= 0 or spinning or r.speed < maxSpd * 0.55 then return end
    if think then r.aiInDraft = G.PHYS.findDraft(r) ~= nil end
    if r.aiInDraft then
      r.draftTimer = (r.draftTimer or 0) + dt * diff.draftGain
      if r.draftTimer >= G.DRAFT_TIME then
        r.draftTimer = 0
        r.boostTimer = math.max(r.boostTimer, 1.60)
      end
    else
      r.draftTimer = math.max(0, (r.draftTimer or 0) - dt * 1.6)
    end
  end

  -- ===== Start: klug aggressiv =====
  -- Die Gegner zocken an der Ampel wie der Spieler (PHYS.startGrade) und suchen danach Luecken, statt alle auf dieselbe Spur
  -- zu ziehen. Wie dicht sie sich vorbeidraengeln, haengt vom Fahrer ab.
  local START_T = 8.0               -- so lange nach Gruen gilt das
  local LAUNCH = {                  -- je Gegnerstaerke: Anteil Raketenstart, Anteil Motorplatzer, Reaktion auf Gelb von/bis
    easy   = { rocket = 0.10, blow = 0.06, from = 0.35, to = 0.75 },
    normal = { rocket = 0.30, blow = 0.06, from = 0.25, to = 0.60 },
    pro    = { rocket = 0.55, blow = 0.05, from = 0.12, to = 0.45 },
  }

  local function blocked(r)
    for _, o in ipairs(G.racers) do
      if o ~= r and o.z > r.z and o.z - r.z < 900 and math.abs(o.x - r.x) < 0.36 then return true end
    end
    return false
  end

  --- Bei Gruen: Wer von den Computergegnern hat gut gepokert, wem platzt der Motor?
  function AI.launch()
    local diff = G.AI_DIFFS[G.aiDiff or 2] or G.AI_DIFFS[2]
    local L = LAUNCH[diff.id] or LAUNCH.normal
    for _, r in ipairs(G.racers) do
      if not r.isPlayer and not r.isRemote and G.PHYS.ownsRacer(r) then
        local dice = math.random()
        if dice < L.blow then G.PHYS.blowStart(r)
        elseif dice < L.blow + L.rocket then
          G.PHYS.rocketStart(r, L.from + math.random() * (L.to - L.from))
          -- Steht jemand direkt davor, wird erst ausgeschert und dann beschleunigt, statt ihm ins Heck zu schiessen
          if blocked(r) then r.speed = r.speed * 0.25 end
        end
      end
    end
  end

  --- Freie Spur nahe der gewuenschten: Neben und vor Kart `r` bleibt so viel Platz, dass niemand gerammt wird.
  local function findGap(r, prof, lane)
    local room = 0.50 - 0.12 * prof.boostHunt       -- Draengler (hoher Wert) lassen weniger Luft; Rempler gibt es unter 0,32
    local rate, half = G.PHYS.roadRate(r), G.TRACK_LEN * 0.5
    local lo, hi = -0.80, 0.80
    for _, o in ipairs(G.racers) do
      if o ~= r and G.ROUTES.sameRoad(r, o) then
        local ahead = ((o.z - r.z + half) % G.TRACK_LEN - half) / rate
        local closing = r.speed - o.speed           -- positiv: r holt auf
        if ahead > -130 + math.min(0, closing) * 0.35 and ahead < 150 + math.max(0, closing) * 0.9 then
          local side = r.x - o.x
          local right = side >= 0
          if math.abs(side) < 0.36 and ahead > 95 then      -- direkt davor: auf der breiteren Seite vorbei
            if o.x < -0.10 then right = true elseif o.x > 0.10 then right = false end
          end
          if right then lo = math.max(lo, o.x + room) else hi = math.min(hi, o.x - room) end
        end
      end
    end
    if lo > hi then return (lo + hi) * 0.5 end      -- links und rechts besetzt: dazwischen bleiben
    return G.clamp(lane, lo, hi)
  end

  --- `think` = false in den Zwischenschritten eines Bildes: dann nur fahren, das Ziel bleibt.
  function AI.updateKart(r, idx, dt, now, maxSpd, rAccel, cap, sg, segIdx, baseCap, think)
    local drvDef = G.DRIVERS[r.drv] or G.DRIVERS[1]
    local prof = drvDef.ai or { pace = 0.96, corner = 0.85, dodge = 0.80, boostHunt = 0.70, itemFreq = 0.70, jitter = 0.08, driftBias = 0.65 }
    local diff = G.AI_DIFFS[G.aiDiff or 2] or G.AI_DIFFS[2]

    local boostActive = (r.boostTimer > 0)
    local starActive  = (r.starTimer > 0)
    local spinning    = (r.spinTimer > 0)
    local refBaseCap  = baseCap or (maxSpd * G.MODS.perf(r).spdMul)

    -- Natuerlicher Fahr-Rhythmus + Kurven-Verlangsamung abhaengig vom Fahrer-Kurvenkoennen
    local cornerSkill = G.clamp(prof.corner * (0.88 + 0.14 * diff.spdMul), 0.55, 1.05)
    local rhythm = 1.0 + math.sin(now * 0.38 + idx * 1.9) * (0.014 + prof.jitter * 0.12)
    local curvePenalty = math.abs(sg.curve or 0) * (0.052 - 0.026 * cornerSkill)
    local curveEase = 1.0 - G.clamp(curvePenalty, 0.0, 0.19)

    local slopeNow = (sg and sg.ty) or 0
    local onJumpZone = sg and (sg.launchBoost or sg.jumpRamp or sg.gap or sg.glide)
    local effCap = cap
    if (not starActive) and (not boostActive) and (not onJumpZone) and slopeNow < -0.04 then
      effCap = cap * G.PHYS.slopeCap(slopeNow)
    end

    local aiCap
    if boostActive or starActive then
      aiCap = effCap * math.min(1.0, r.skill * diff.spdMul)
    else
      aiCap = math.min(effCap, effCap * r.skill * prof.pace * diff.spdMul * rhythm * curveEase)
    end

    if spinning then
      r.speed = math.max(0, r.speed - maxSpd * 1.05 * dt)
    elseif boostActive then
      local bsfc = G.clamp((r.speed - refBaseCap) / math.max(cap - refBaseCap, 1), 0.0, 1.0)
      local boostMul = 1.45 - 0.55 * bsfc
      r.speed = math.min(aiCap, r.speed + rAccel * boostMul * dt)
    elseif r.postBoostTarget then
      local coastTarget = math.min(aiCap, r.postBoostTarget)
      if r.speed > coastTarget + 0.5 then
        r.speed = math.max(coastTarget, r.speed - maxSpd * 0.65 * dt)
        if r.speed <= coastTarget + 0.5 then r.postBoostTarget = nil end
      else
        r.postBoostTarget = nil
        local sfc = G.clamp(r.speed / math.max(aiCap, 1), 0.0, 1.30)
        local gearTorque = math.max(0.82, 1.12 - 0.30 * math.min(1.0, sfc))
        local dragMul = (G.calcDragMul and G.calcDragMul(sfc)) or math.max(0.32, 1.0 - 0.68 * (sfc * sfc))
        r.speed = math.min(aiCap, r.speed + rAccel * gearTorque * dragMul * dt)
      end
    elseif r.speed < aiCap then
      local sfc = G.clamp(r.speed / math.max(aiCap, 1), 0.0, 1.30)
      local gearTorque = math.max(0.82, 1.12 - 0.30 * math.min(1.0, sfc))
      local dragMul = (G.calcDragMul and G.calcDragMul(sfc)) or math.max(0.32, 1.0 - 0.68 * (sfc * sfc))
      r.speed = math.min(aiCap, r.speed + rAccel * gearTorque * dragMul * dt)
    else
      r.speed = math.max(aiCap, r.speed - maxSpd * 0.65 * dt)
    end
    if (not spinning) and (not starActive) and (not boostActive) and (not onJumpZone) and slopeNow > 0.06 then
      r.speed = math.max(maxSpd * 0.35, r.speed - G.PHYS.slopeDrag(slopeNow) * maxSpd * dt)
    end

    if think then
      -- Vorausschauen ueber die naechsten Segmente (Ausweichen & Booster jagen)
      local avoidLane = nil
      local huntLane  = nil
      local dodgeSkill = G.clamp(prof.dodge * diff.dodgeMul, 0.25, 0.99)
      local boostHunt  = G.clamp(prof.boostHunt * diff.boostMul, 0.15, 0.98)

      -- Auf einer Abkuerzung mittig bleiben; davor rechtzeitig einordnen, wenn er sie nehmen will
      if r.route then
        avoidLane = G.ROUTES.planAI(r, segIdx) or r.route.aiLane and r.route.aiLane(r) or (r.route.detour and ((idx % 3) - 1) * 0.5) or 0
      else
        local track = G.TRACKS[G.trackIdx]
        avoidLane = G.ROUTES.planAI(r, segIdx) or track.aiLane and track.aiLane(r, segIdx)
      end

      if not avoidLane and #G.vacuums > 0 then
        for _, v in ipairs(G.vacuums) do
          local dseg = (v.seg - segIdx + G.NUM_SEGS) % G.NUM_SEGS
          if dseg <= 5 and not v.away then
            local vx = math.sin(G.EVENTS.now(now) * 1.45 + v.phase) * 0.72
            if math.abs(r.targetLane - vx) < 0.46 and dodgeSkill > 0.45 then
              avoidLane = (vx > 0) and -0.58 or 0.58
              break
            end
          end
        end
      end

      if not avoidLane and #G.dynObs > 0 then
        for _, ob in ipairs(G.dynObs) do
          local dseg = (ob.seg - segIdx + G.NUM_SEGS) % G.NUM_SEGS
          if dseg <= 6 then
            local ox, state = G.evalDynObsX(ob, now)
            if ob.pose and (state == "gone" or ob.prize) then
              if ob.prize and state ~= "gone" and not r.item then huntLane = ox end
            elseif math.abs(r.targetLane - ox) < 0.50 and (((idx + segIdx) % 100) / 100.0) < dodgeSkill then
              avoidLane = (ox > 0) and -0.60 or 0.60
              break
            end
          end
        end
      end

      avoidLane = avoidLane or G.EVENTS.avoidLane(segIdx) or G.CLASSIC.aiLane(r, segIdx)

      -- Fallen auf der Bahn: jeder schaut je Falle einmal hin und erkennt sie oder eben nicht.
      -- Die Koederbox des Fuchses faellt am seltensten auf, sie sieht ja auch aus wie eine Item-Box.
      if not avoidLane then
        for _, tr in ipairs(G.traps) do
          local dz = (tr.z - r.z + G.TRACK_LEN) % G.TRACK_LEN
          if dz < 900 and not tr.route and math.abs(r.targetLane - tr.x) < 0.62 then
            tr.spotted = tr.spotted or {}
            if tr.spotted[idx] == nil then
              tr.spotted[idx] = math.random() < dodgeSkill * ((tr.kind == "fake_box") and 0.40 or 0.65)
            end
            if tr.spotted[idx] then
              avoidLane = (tr.x > 0) and tr.x - 0.75 or tr.x + 0.75
              break
            end
          end
        end
      end

      if not avoidLane then
        for look = 1, 5 do
          local ls = G.segs[((segIdx + look - 1) % G.NUM_SEGS) + 1]
          if ls and ls.puddle and math.abs(r.targetLane - ls.puddleLane) < 0.40 then
            if ((idx * 13 + ls.zone) % 100) / 100.0 < dodgeSkill then
              avoidLane = (ls.puddleLane > 0) and -0.56 or 0.56
              break
            end
          elseif ls and not huntLane and (ls.jumpRamp or (ls.boost and not ls.boostHalf)) then
            local lane = ls.jumpRamp and ls.rampLane or ls.boostLane
            if ((idx * 17 + look * 7) % 100) / 100.0 < boostHunt then
              huntLane = lane
            end
          end
        end
      end

      huntLane = G.WEAR.toolLane(idx, segIdx) or huntLane
      if avoidLane then
        r.targetLane = avoidLane
      elseif huntLane then
        r.targetLane = huntLane
      elseif (segIdx % 29 == 0) then
        local jitterLane = (((idx * 7 + segIdx) % 5) - 2) * (0.20 + prof.jitter * 0.45)
        r.targetLane = G.clamp(jitterLane, -0.78, 0.78)
      end
    end

    if think and G.raceTime < START_T then r.targetLane = findGap(r, prof, r.targetLane) end

    -- Mauergrenzen auch fuer KI beachten
    local wL = (sg and sg.wallL) or 0.94
    local wR = (sg and sg.wallR) or 0.94
    local laneMin = math.max(-0.88, -wL + 0.14)
    local laneMax = math.min( 0.88,  wR - 0.14)
    r.targetLane = G.clamp(r.targetLane, laneMin, laneMax)

    local steerGain = 1.75 + cornerSkill * 0.85
    local sx = (r.targetLane - r.x) * steerGain
    r.x = G.clamp(r.x + sx * dt, -wL + 0.06, wR - 0.06)

    -- Kurven-Drift-Animation bei starken Kurven & driftfreudigen Fahrern
    local sharp = math.abs(sg.curve or 0) > 1.75 and r.speed > maxSpd * 0.65 and not (sg.gap or sg.glide)
    r.aiDrifting = sharp and (prof.driftBias * diff.driftChance > 0.42) and (not spinning)
    r.aiDriftDir = r.aiDrifting and ((sg.curve >= 0) and 1 or -1) or 0
    AI.updateTurbos(r, dt, maxSpd, diff, spinning, think)

    local turnHint = G.clamp(sx * 0.75 + (sg.curve or 0) * 0.24, -1.0, 1.0)
    r.steerVis = r.steerVis + (turnHint - r.steerVis) * (1.0 - math.exp(-8.0 * dt))

    -- KI nutzt Items taktisch!
    r.aiItemCd = math.max(0, (r.aiItemCd or 2.0) - dt)
    if r.item and r.aiItemCd <= 0 and not r.finished and not spinning then
      local pl = G.MP.localPlayer()
      local nearPl = pl and (math.abs(pl.z - r.z) < 950)
      local useIt = (math.random() < prof.itemFreq * diff.itemChance * 0.35)
      if r.item == "boost" or r.item == "star" or r.item == "shield" or r.item == "swim_ring" or r.item == "tidal_wave" then
        useIt = true
      elseif r.item == "horn" and nearPl then
        useIt = true
      elseif (r.item == "napf" or r.item == "crab_trap") and r.rank <= 3 then
        useIt = true
      elseif r.item == "yarn" and (r.rank >= 2) then
        useIt = true
      elseif r.item == "lasso" then
        useIt = G.LASSO.target(r, idx) ~= nil
      end
      if useIt then
        G.PHYS.useRacerItem(r, idx)
        r.aiItemCd = 2.6 + math.random() * 1.8
      else
        r.aiItemCd = 0.8
      end
    end
  end
end
