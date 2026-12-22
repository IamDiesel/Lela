return function(G)
  local AI = {}
  G.AI = AI

  function AI.updateKart(r, idx, dt, now, maxSpd, rAccel, cap, sg, segIdx, baseCap)
    local drvDef = G.DRIVERS[r.drv] or G.DRIVERS[1]
    local prof = drvDef.ai or { pace = 0.96, corner = 0.85, dodge = 0.80, boostHunt = 0.70, itemFreq = 0.70, jitter = 0.08, driftBias = 0.65 }
    local diff = G.AI_DIFFS[G.aiDiff or 2] or G.AI_DIFFS[2]

    local boostActive = (r.boostTimer > 0)
    local starActive  = (r.starTimer > 0)
    local spinning    = (r.spinTimer > 0)
    local refBaseCap  = baseCap or (maxSpd * ((G.getKartPerf and G.getKartPerf(r.kartIdx).spdMul) or 1.0))

    -- Natuerlicher Fahr-Rhythmus + Kurven-Verlangsamung abhaengig vom Fahrer-Kurvenkoennen
    local cornerSkill = G.clamp(prof.corner * (0.88 + 0.14 * diff.spdMul), 0.55, 1.05)
    local rhythm = 1.0 + math.sin(now * 0.38 + idx * 1.9) * (0.014 + prof.jitter * 0.12)
    local curvePenalty = math.abs(sg.curve or 0) * (0.052 - 0.026 * cornerSkill)
    local curveEase = 1.0 - G.clamp(curvePenalty, 0.0, 0.19)

    local slopeNow = (sg and sg.ty) or 0
    local onJumpZone = sg and (sg.launchBoost or sg.jumpRamp or sg.gap or sg.glide)
    local effCap = cap
    if (not starActive) and (not boostActive) and (not onJumpZone) and slopeNow < -0.04 then
      effCap = cap * math.min(1.08, 1.0 + (-slopeNow - 0.04) * 0.55)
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
      r.speed = math.max(maxSpd * 0.35, r.speed - (slopeNow - 0.06) * maxSpd * 0.28 * dt)
    end

    -- Vorausschauen ueber die naechsten Segmente (Ausweichen & Booster jagen)
    local avoidLane = nil
    local huntLane  = nil
    local dodgeSkill = G.clamp(prof.dodge * diff.dodgeMul, 0.25, 0.99)
    local boostHunt  = G.clamp(prof.boostHunt * diff.boostMul, 0.15, 0.98)

    if #G.vacuums > 0 then
      for _, v in ipairs(G.vacuums) do
        local dseg = (v.seg - segIdx + G.NUM_SEGS) % G.NUM_SEGS
        if dseg <= 5 then
          local vx = math.sin(now * 1.45 + v.phase) * 0.72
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
          local ox = G.evalDynObsX(ob, now)
          if math.abs(r.targetLane - ox) < 0.50 and (((idx + segIdx) % 100) / 100.0) < dodgeSkill then
            avoidLane = (ox > 0) and -0.60 or 0.60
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
        elseif ls and not huntLane and (ls.jumpRamp or ls.boost) then
          local lane = ls.jumpRamp and ls.rampLane or ls.boostLane
          if ((idx * 17 + look * 7) % 100) / 100.0 < boostHunt then
            huntLane = lane
          end
        end
      end
    end

    if avoidLane then
      r.targetLane = avoidLane
    elseif huntLane then
      r.targetLane = huntLane
    elseif (segIdx % 29 == 0) then
      local jitterLane = (((idx * 7 + segIdx) % 5) - 2) * (0.20 + prof.jitter * 0.45)
      r.targetLane = G.clamp(jitterLane, -0.78, 0.78)
    end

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

    local turnHint = G.clamp(sx * 0.75 + (sg.curve or 0) * 0.24, -1.0, 1.0)
    r.steerVis = r.steerVis + (turnHint - r.steerVis) * (1.0 - math.exp(-8.0 * dt))

    -- KI nutzt Items taktisch!
    r.aiItemCd = math.max(0, (r.aiItemCd or 2.0) - dt)
    if r.item and r.aiItemCd <= 0 and not r.finished and not spinning then
      local pl = G.MP.localPlayer()
      local nearPl = pl and (math.abs(pl.z - r.z) < 950)
      local useIt = (math.random() < prof.itemFreq * diff.itemChance * 0.35)
      if r.item == "boost" or r.item == "star" or r.item == "shield" then
        useIt = true
      elseif r.item == "horn" and nearPl then
        useIt = true
      elseif r.item == "napf" and (r.rank <= 3) then
        useIt = true
      elseif r.item == "yarn" and (r.rank >= 2) then
        useIt = true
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
