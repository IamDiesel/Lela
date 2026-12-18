return function(G)
  local IN = {}
  G.IN = IN

  function IN.pollFrame(touches)
    local src = (input.source and input.source()) or "touch"
    local hasPad = (input.has_gamepad and input.has_gamepad()) and true or false
    local axis = (input.steer_axis and input.steer_axis()) or 0

    local l = input.left()
    local r = input.right()
    local up = (input.up and input.up()) or false
    local dn = (input.down and input.down()) or false
    local brk = (input.brake and input.brake()) or dn
    local drf = (input.drift and input.drift()) or input.jump()
    local itm = (input.item and input.item()) or input.action()

    -- Touch-Buttons ueberlagern
    local touchActive = (#touches > 0)
    if touchActive then
      src = "touch"
      G.MP.lastTouchAt = game.time()
      local hideTouch = G.MP.hideTouchButtons and G.MP.hideTouchButtons()
      for i = 1, #touches do
        local tx, ty = touches[i].x, touches[i].y
        if hideTouch then
          if tx >= 520 and tx <= 636 and ty >= 280 and ty <= 328 then itm = true end
        else
          if G.hitRect(G.PAD_BRAKE, tx, ty) then brk = true
          elseif G.hitRect(G.PAD_DRIFT, tx, ty) then drf = true
          elseif G.hitRect(G.PAD_ITEM, tx, ty)  then itm = true
          elseif G.hitRect(G.HIT_L, tx, ty)     then l = true
          elseif G.hitRect(G.HIT_R, tx, ty)     then r = true
          end
        end
      end
    elseif G.imuOn and G.hasImu and src ~= "gamepad" and src ~= "keyboard" then
      src = "imu"
    end

    G.MP.hasPad    = hasPad
    G.MP.steerAxis = axis
    G.inSource     = src
    G.inLeft       = l
    G.inRight      = r
    G.inUp         = up
    G.inDown       = dn
    G.inBrake      = brk
    G.inDrift      = drf
    G.inItem       = itm
    G.inDriftEdge  = drf and not G.prevDrift
    G.inDriftRelEdge = (not drf) and G.prevDrift
    G.inItemEdge   = itm and not G.prevItem
    G.prevDrift    = drf
    G.prevItem     = itm
  end

  function IN.gatherSteerAndActions(pl, dt, isFirstStep)
    if isFirstStep == nil then isFirstStep = true end
    local bothSteer = G.inLeft and G.inRight
    local bothEdge  = isFirstStep and (bothSteer and not G.prevBothSteer) or false
    if isFirstStep then G.prevBothSteer = bothSteer end

    local rawSteer = 0
    if not bothSteer then
      if G.inLeft then rawSteer = rawSteer - 1.0 end
      if G.inRight then rawSteer = rawSteer + 1.0 end
    end
    if math.abs(G.MP.steerAxis or 0) > 0.12 and not bothSteer then
      rawSteer = G.clamp(rawSteer + G.MP.steerAxis, -1.0, 1.0)
    end

    local tapItemEdge = false
    if G.imuOn and G.hasImu then
      if isFirstStep then
        local s, pitchBack, tapEdge = imu.read()
        G.imuSteer = -s
        G.imuPitch = pitchBack or 0.0
        G.imuBraking = (pitchBack > 0.24)
        if not G.imuDriftHeld and pitchBack < -0.22 then
          G.imuDriftHeld = true
        elseif G.imuDriftHeld and pitchBack > -0.11 then
          G.imuDriftHeld = false
        end
        if tapEdge and pl and pl.item then tapItemEdge = true end
      end
      if math.abs(G.imuSteer) > 0.05 then
        rawSteer = G.clamp(rawSteer + G.imuSteer, -1.0, 1.0)
      end
    else
      G.imuSteer = 0
      G.imuPitch = 0.0
      G.imuBraking = false
      G.imuDriftHeld = false
    end

    if (not G.use3d) and G.assistOn and math.abs(rawSteer) < 0.08 and pl and math.abs(pl.x) > 0.65 then
      rawSteer = G.clamp(-pl.x * 0.38, -0.45, 0.45)
    end

    return rawSteer, bothSteer, bothEdge, tapItemEdge
  end
end
