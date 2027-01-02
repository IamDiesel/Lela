return function(G)
  --- Weltposition zu Streckenposition und Querlage; `route` = Abkuerzung, auf der sich das Ding befindet.
  local function evalRoad(zPos, laneX, route)
    if route then
      local x, y, z, tx, ty, tz, rx, rz, i0 = G.ROUTES.eval(route, zPos, laneX)
      if x then return x, y, z, tx, ty, tz, rx, rz, i0 end
    end
    local cut = G.trackCuts and G.trackCuts[(math.floor(zPos / G.SEG_LEN) % G.NUM_SEGS) + 1]
    if cut then                           -- Tor in einen Innenraum: bis zur Schwelle geradeaus, das naechste Segment liegt woanders
      local d, off = (zPos / G.SEG_LEN % 1) * cut.ds, laneX * cut.hw
      return cut.wx + cut.tx * d + cut.rx * off, cut.wy + cut.ty * d, cut.wz + cut.tz * d + cut.rz * off, cut.tx, cut.ty, cut.tz, cut.rx, cut.rz,
             (math.floor(zPos / G.SEG_LEN) % G.NUM_SEGS) + 1
    end
    if r3d and r3d.eval_track then
      local x, y, z, tx, ty, tz, rx, rz, i0 = r3d.eval_track(zPos, laneX)
      if x ~= nil then return x, y, z, tx, ty, tz, rx, rz, i0 end
    end
    local zMod = zPos % G.TRACK_LEN
    local fIdx = zMod / G.SEG_LEN
    local i0 = (math.floor(fIdx) % G.NUM_SEGS) + 1
    local t = fIdx - math.floor(fIdx)
    local i1 = (i0 % G.NUM_SEGS) + 1
    local s0, s1 = G.segs[i0], G.segs[i1]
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

  --- ... und auf dem Erdwall einer Steilkurve (s.berm, G.bermAt setzt die Strecke) entsprechend hoeher
  local function evalTrack(zPos, laneX, route)
    local x, y, z, tx, ty, tz, rx, rz, i0 = evalRoad(zPos, laneX, route)
    if G.bermAt and not route then
      local a, b = G.segs[i0], G.segs[i0 % G.NUM_SEGS + 1]
      local p, q = a.berm or 0, b.berm or 0
      if p * laneX > 0 or q * laneX > 0 then
        local t = zPos / G.SEG_LEN % 1
        local hw = a.hw + (b.hw - a.hw) * t
        y = y + G.bermAt(math.abs(p + (q - p) * t), (math.abs(laneX) - 1) * hw)
      end
    end
    if route and route.leap then y = y + G.ROUTES.rampLift(route, zPos, laneX) end        -- auf der Sprungrampe einer Abkuerzung
    return x, y, z, tx, ty, tz, rx, rz, i0
  end

  --- Waehrend ein Bild mit offenem Tor entsteht (G.viewDoor, render/renderer3d.lua), stehen Karts und Dinge aus dem anderen
  --- Raum dort, wo man sie durch das Tor sieht.
  function G.evalTrack3D(zPos, laneX, route)
    local d = G.viewDoor
    if not d then return evalTrack(zPos, laneX, route) end
    local x, y, z, tx, ty, tz, rx, rz, i0 = evalTrack(zPos, laneX, route)
    local mx, my, mz = d.map(x, y, z)
    if not mx then return x, y, z, tx, ty, tz, rx, rz, i0 end
    tx, tz = d.turn(tx, tz)
    rx, rz = d.turn(rx, rz)
    return mx, my, mz, tx, ty, tz, rx, rz, i0
  end

  --- Querlage eines beweglichen Hindernisses. Dinge aus core/events.lua liefern zusaetzlich ihren Zustand.
  function G.evalDynObsX(ob, now)
    if ob.away then return 9, "gone" end                      -- weggeschossen (core/shoot_off.lua)
    if ob.pose then return ob:pose() end
    now = G.EVENTS.now(now)
    if ob.kind == "garageCar" then
      local cyc = (now * ob.spd + ob.phase) % 6.283185
      if cyc < 1.8 then return 1.05, true
      elseif cyc < 3.1 then local t = (cyc - 1.8) / 1.3; return 1.05 - t * 0.77, true
      elseif cyc < 4.2 then return 0.28, false
      elseif cyc < 5.5 then local t = (cyc - 4.2) / 1.3; return 0.28 + t * 0.77, false end
      return 1.05, false
    end
    return math.sin(now * ob.spd + ob.phase) * ob.amp, false
  end

  function G.buildTrack()
    G.segs = {}
    G.bermAt = nil
    G.roadTop, G.padTop = nil, nil       -- Hoehe von Belag und Turbofeldern ueber seg.wy, setzt die Strecke (render/kart3d_ground.lua)
    G.ROUTES.clear()
    if G.J8 then G.J8.releaseGround() end
    G.VERGE.clear()
    G.SPLASH.clear()
    G.EVENTS.clear()
    G.FOLK.begin()
    G.CLASSIC.clear()
    G.R3H.props = {}
    if collectgarbage then collectgarbage("collect") end
    G.ensureTrackAssets(G.trackIdx)
    -- Generischer Track-Hook: Strecken mit eigenem build() (z. B. Strecke 8)
    local tMeta = G.TRACKS[G.trackIdx]
    if r3d ~= nil and tMeta and tMeta.build then
      tMeta.build()
      return
    end
    if r3d ~= nil and G.trackIdx == 7 then
      G.buildSupermarkt3D()
      return
    elseif r3d ~= nil and G.trackIdx == 6 then
      G.buildOuting3D()
      return
    end
    if r3d and r3d.set_sky_pano then r3d.set_sky_pano(nil) end

    G.use3d = false
    G.R3H.props = {}
    G.R3H.jumps = {}
    G.SEG_LEN = 135
    G.NUM_SEGS = 400
    G.TRACK_LEN = G.NUM_SEGS * G.SEG_LEN
    G.boxSegs = { 32, 92, 160, 228, 296, 360 }
    local segs = {}
    G.segs = segs
    G.boxRespawn = {}
    G.vacuums = {}
    G.dynObs = {}

    for i = 1, G.NUM_SEGS do
      segs[i] = {
        curve = 0, y = 0, propL = 0, propR = 0,
        boost = false, boostLane = 0,
        puddle = false, puddleLane = 0,
        jumpRamp = false, rampLane = 0,
        hasBoxes = false, zone = 1, tunnel = 0,
      }
    end

    local function setElev(a, b, y0, y1)
      local len = math.max(1, b - a)
      for i = a, b do
        local t = (i - a) / len
        local ease = 0.5 - 0.5 * math.cos(math.pi * t)
        local idx = ((i - 1) % G.NUM_SEGS) + 1
        segs[idx].y = y0 + (y1 - y0) * ease
      end
    end

    local function setZone(a, b, zId, tun)
      for i = a, b do
        local idx = ((i - 1) % G.NUM_SEGS) + 1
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
        local idx = ((i - 1) % G.NUM_SEGS) + 1
        segs[idx].curve = curve * ease
        if math.abs(hillAmp) > 0.1 then segs[idx].y = math.sin(t * math.pi) * hillAmp end
      end
    end

    if G.trackIdx == 1 then
      setRange(1, 32, 0.0, 0.0); setRange(32, 86, 3.1, 75.0); setRange(86, 130, 0.4, 115.0)
      setRange(130, 166, -1.3, -25.0); setRange(166, 226, 3.8, 50.0); setRange(226, 286, 0.3, 20.0)
      setRange(286, 350, 3.5, 85.0); setRange(350, 401, 0.2, 0.0)
    elseif G.trackIdx == 2 then
      setRange(1, 28, 0.0, 0.0); setRange(28, 72, 2.4, 45.0); setRange(72, 112, -1.8, 85.0)
      setRange(112, 168, 3.9, 30.0); setRange(168, 222, 0.8, -35.0); setRange(222, 276, 2.8, 95.0)
      setRange(276, 314, -1.1, 20.0); setRange(314, 368, 3.5, 0.0); setRange(368, 401, 0.0, 0.0)
    elseif G.trackIdx == 3 then
      setRange(1, 26, 0.0, 0.0); setRange(26, 74, 3.6, 25.0); setRange(74, 118, 0.2, 0.0)
      setRange(118, 174, -2.6, 40.0); setRange(174, 224, 3.4, -20.0); setRange(224, 282, 2.2, 35.0)
      setRange(282, 336, 3.2, 0.0); setRange(336, 401, 0.3, 0.0)
    elseif G.trackIdx == 4 then
      setRange(1, 28, 0.0, 0.0); setRange(28, 78, 2.9, 105.0); setRange(78, 126, -1.9, -45.0)
      setRange(126, 182, 3.7, 115.0); setRange(182, 232, 0.5, -55.0); setRange(232, 290, 3.1, 95.0)
      setRange(290, 344, -1.4, 45.0); setRange(344, 401, 2.5, 0.0)
    else
      setZone(1, 68, 1, 0); setZone(69, 142, 2, 1); setZone(143, 236, 3, 0); setZone(237, 322, 4, 0)
      setZone(323, 392, 5, 0); setZone(393, 448, 6, 0); setZone(449, 465, 7, 0); setZone(466, 506, 7, 2); setZone(507, 560, 7, 0)
      setElev(1, 68, 0, 0); setElev(69, 82, 0, -35); setElev(82, 142, -35, -35); setElev(143, 166, -35, 145)
      setElev(166, 236, 145, 145); setElev(237, 256, 145, 245); setElev(256, 312, 245, 245); setElev(312, 322, 245, 220)
      setElev(323, 342, 220, 115); setElev(342, 392, 115, 115); setElev(393, 410, 115, 185); setElev(410, 448, 185, 185)
      setElev(449, 464, 185, 0); setElev(464, 560, 0, 0)
      setRange(1, 22, 0, 0); setRange(22, 38, 3.2, 0); setRange(38, 54, -3.5, 0); setRange(54, 78, 2.6, 0)
      setRange(78, 116, -4.2, 0); setRange(116, 164, 2.9, 0); setRange(164, 194, 4.3, 0); setRange(194, 214, -3.6, 0)
      setRange(214, 254, 3.7, 0); setRange(254, 284, 4.2, 0); setRange(284, 304, -3.4, 0); setRange(304, 338, 3.0, 0)
      setRange(338, 360, -3.2, 0); setRange(360, 376, 3.6, 0); setRange(376, 406, -3.4, 0); setRange(406, 436, -3.6, 0)
      setRange(436, 466, 0.4, 0); setRange(466, 488, 2.8, 0); setRange(488, 506, -2.8, 0); setRange(506, 534, 3.8, 0)
      setRange(534, 552, -2.4, 0); setRange(552, 561, 0, 0)
    end

    local tmpY = {}
    for _ = 1, ((G.trackIdx >= 5) and 2 or 5) do
      for i = 1, G.NUM_SEGS do
        local prev = ((i - 2) % G.NUM_SEGS) + 1
        local nxt  = (i % G.NUM_SEGS) + 1
        tmpY[i] = 0.25 * segs[prev].y + 0.5 * segs[i].y + 0.25 * segs[nxt].y
      end
      for i = 1, G.NUM_SEGS do segs[i].y = tmpY[i] end
    end

    for i = 1, G.NUM_SEGS do
      local s = segs[i]
      if G.trackIdx == 1 then
        if i >= 5 and i <= 26 then
          if i % 6 == 1 then s.propL = 3; s.propR = 3 elseif i % 6 == 4 then s.propL = 2; s.propR = 2 end
        elseif math.abs(s.curve) > 2.1 then
          if i % 4 == 0 then s.propL = 2; s.propR = 2 elseif i % 8 == 2 then s.propL = 3; s.propR = 4 end
        else
          if i % 6 == 0 then s.propL = 1; s.propR = 4 elseif i % 6 == 3 then s.propL = 4; s.propR = (i % 12 == 3) and 3 or 1 end
        end
      elseif G.trackIdx == 2 then
        if i >= 5 and i <= 24 then
          if i % 6 == 1 then s.propL = 6; s.propR = 6 elseif i % 6 == 4 then s.propL = 5; s.propR = 8 end
        elseif i % 4 == 0 then
          local m = i % 16
          if m == 0 then s.propL = 6; s.propR = 7 elseif m == 4 then s.propL = 5; s.propR = 4
          elseif m == 8 then s.propL = 8; s.propR = 6 else s.propL = 1; s.propR = 5 end
        end
      elseif G.trackIdx == 3 then
        if i >= 5 and i <= 22 then
          if i % 6 == 1 then s.propL = 18; s.propR = 17 elseif i % 6 == 4 then s.propL = 9; s.propR = 10 end
        elseif i % 5 == 0 then
          local m = i % 20
          if m == 0 then s.propL = 18; s.propR = 17 elseif m == 5 then s.propL = 9; s.propR = 11
          elseif m == 10 then s.propL = 17; s.propR = 10 else s.propL = 11; s.propR = 18 end
        end
      else
        if i >= 5 and i <= 22 then
          if i % 6 == 1 then s.propL = 13; s.propR = 13 elseif i % 6 == 4 then s.propL = 15; s.propR = 16 end
        elseif i % 4 == 0 then
          local m = i % 16
          if m == 0 then s.propL = 13; s.propR = 14 elseif m == 4 then s.propL = 15; s.propR = 13
          elseif m == 8 then s.propL = 14; s.propR = 15 else s.propL = 13; s.propR = 15 end
        end
      end
    end

    for _, bi in ipairs(G.boxSegs) do segs[bi].hasBoxes = true end

    if G.trackIdx == 1 then
      segs[20].boost = true; segs[20].boostLane = 0.0; segs[104].boost = true; segs[104].boostLane = -0.45
      segs[188].boost = true; segs[188].boostLane = 0.45; segs[254].boost = true; segs[254].boostLane = 0.0
      segs[326].boost = true; segs[326].boostLane = -0.45
      segs[62].puddle = true; segs[62].puddleLane = 0.48; segs[206].puddle = true; segs[206].puddleLane = -0.48
      segs[306].puddle = true; segs[306].puddleLane = 0.45
    elseif G.trackIdx == 2 then
      segs[18].boost = true; segs[18].boostLane = -0.35; segs[84].boost = true; segs[84].boostLane = 0.40
      segs[176].boost = true; segs[176].boostLane = 0.0; segs[248].boost = true; segs[248].boostLane = -0.45
      segs[334].boost = true; segs[334].boostLane = 0.35
      segs[54].puddle = true; segs[54].puddleLane = 0.45; segs[54].propR = 7
      segs[142].puddle = true; segs[142].puddleLane = -0.45; segs[142].propL = 7
      segs[286].puddle = true; segs[286].puddleLane = 0.42; segs[286].propR = 7
      segs[352].puddle = true; segs[352].puddleLane = -0.38; segs[352].propL = 7
    elseif G.trackIdx == 3 then
      segs[18].boost = true; segs[18].boostLane = 0.0; segs[138].boost = true; segs[138].boostLane = -0.45
      segs[238].boost = true; segs[238].boostLane = 0.42; segs[358].boost = true; segs[358].boostLane = 0.0
      for _, rs in ipairs({ {56, 0.38}, {178, -0.35}, {316, 0.0} }) do
        segs[rs[1]].jumpRamp = true; segs[rs[1]].rampLane = rs[2]; segs[rs[1]].propL = 11; segs[rs[1]].propR = 11
      end
      segs[78].puddle = true; segs[78].puddleLane = -0.42
      segs[204].puddle = true; segs[204].puddleLane = 0.45
      segs[292].puddle = true; segs[292].puddleLane = -0.36
      G.vacuums = {
        { seg = 96,  z = 95.5 * G.SEG_LEN,  phase = 0.0, alertedLap = 0 },
        { seg = 264, z = 263.5 * G.SEG_LEN, phase = 2.1, alertedLap = 0 },
      }
    else
      segs[22].boost = true; segs[22].boostLane = -0.35; segs[106].boost = true; segs[106].boostLane = 0.45
      segs[206].boost = true; segs[206].boostLane = 0.0; segs[302].boost = true; segs[302].boostLane = -0.42
      for _, rs in ipairs({ {44, 0.0}, {136, -0.36}, {236, 0.36}, {336, 0.0} }) do
        segs[rs[1]].jumpRamp = true; segs[rs[1]].rampLane = rs[2]; segs[rs[1]].propL = 15; segs[rs[1]].propR = 15
      end
      segs[72].puddle = true; segs[72].puddleLane = 0.42
      segs[264].puddle = true; segs[264].puddleLane = -0.45
    end

    local sumCurve = 0
    for i = 1, G.NUM_SEGS do sumCurve = sumCurve + segs[i].curve end
    local turnScale = (math.abs(sumCurve) > 1.0) and ((2.0 * math.pi) / sumCurve) or 0.015
    local hd, cx, cy = 0, 0, 0
    local raw = {}
    for i = 1, G.NUM_SEGS do
      raw[i] = { x = cx, y = cy }
      hd = hd + segs[i].curve * turnScale
      cx = cx + math.sin(hd); cy = cy - math.cos(hd)
    end
    local minX, maxX, minY, maxY = 1e9, -1e9, 1e9, -1e9
    for i = 1, G.NUM_SEGS do
      local u = (i - 1) / G.NUM_SEGS
      raw[i].x = raw[i].x - cx * u; raw[i].y = raw[i].y - cy * u
      if raw[i].x < minX then minX = raw[i].x end; if raw[i].x > maxX then maxX = raw[i].x end
      if raw[i].y < minY then minY = raw[i].y end; if raw[i].y > maxY then maxY = raw[i].y end
    end
    local span = math.max(1.0, math.max(maxX - minX, maxY - minY))
    local ox = (span - (maxX - minX)) * 0.5; local oy = (span - (maxY - minY)) * 0.5
    G.mapPts = {}
    for i = 1, G.NUM_SEGS do
      G.mapPts[i] = { x = 556 + ((raw[i].x - minX + ox) / span) * 62, y = 12 + ((raw[i].y - minY + oy) / span) * 62 }
    end
    G.CLASSIC.build()      -- Abkuerzungen und Rundenevents der 2D-Strecken
  end
end
