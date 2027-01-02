return function(G)
  local C, R3H, FX = G.C, G.R3H, G.FX
  local clamp = G.clamp
  local floor, sin, cos, atan, sqrt, abs, max, min, exp = math.floor, math.sin, math.cos, math.atan, math.sqrt, math.abs, math.max, math.min, math.exp
  local R3D = {}
  G.R3D = R3D

  function R3D.drawWorld3DForRacer(focusRacer, camState, isSplit, slotNum)
    local pl = focusRacer or G.MP.localPlayer()
    local isLocalFocus = (pl == G.MP.localPlayer())
    local segs = G.segs
    local now = game.time()
    local px, py, pz, tx, ty, tz, rx, rz, pSeg = G.evalTrack3D(pl.z, pl.x, pl.route)
    local seg = G.ROUTES.segFor(pl, pSeg)
    if pl.low then py = py + G.VERGE.lift(seg, pl.x, py, px, pz, pl.low) end      -- unten neben einer Rampe
    local targetYaw = atan(tx, tz) + (pl.relYaw or 0) * G.FREE.follow(pl)      -- im freien Raum und beim freien Fahren steht das Kart auch quer zur Strecke
    local airAlt, airHop, airSail = G.PHYS.airOf(pl)                 -- Flug dessen, dem die Kamera folgt
    local flying = airSail and (not isLocalFocus or airAlt > 0.10 or (G.gliderOpen or 0) > 0.10)
    local ownFall = (G.fallTimer or 0) > 0                            -- der eigene Fahrer stuerzt gerade
    local falling = isLocalFocus and ownFall
    local dropY = falling and G.fallDropY or 0
    if not isLocalFocus and airAlt < 0 then                           -- Mitspieler: stuerzt oder faehrt unten neben der Rampe
      if pl.netLow then py = py + airAlt elseif pl.netFall then falling, dropY = true, airAlt end
      airAlt = 0
    end
    local room = seg and seg.inside or false                            -- durch ein Tor an einen anderen Ort gesprungen: Kamera im selben Bild mit
    if (camState or G).camRoom ~= room then
      local c = camState or G
      c.camRoom = room
      local d = G.viewDoor
      if d and c.cam3dReady and not pl.camCut then                      -- offenes Tor: Kamera umrechnen, im Bild aendert sich nichts
        c.cam3dX, c.cam3dY, c.cam3dZ = d.cross(c.cam3dX, c.cam3dY, c.cam3dZ)
        c.cam3dYaw = c.cam3dYaw - d.dyaw c.rawX = nil
      else pl.camCut = true end
    end
    if pl.camCut then (camState or G).cam3dReady, pl.camCut = false, nil end
    local airPit = isLocalFocus and (G.airPitch or 0) or 0
    local cs = camState or G
    local tierDef = G.SPEED_TIERS and G.SPEED_TIERS[G.speedTier]
    local tierMax = (tierDef and tierDef.maxSpd) or 2600
    local spd01 = clamp((pl.speed or 0) / max(tierMax, 1), 0.0, 1.35)
    local hiU = clamp((spd01 - 0.35) / 0.65, 0.0, 1.0)
    local tgtBack = falling and 11.2 or (flying and (12.4 - airPit * 0.8) or (9.8 - 0.45 * clamp((spd01 - 0.72) / 0.28, 0.0, 1.0)))
    local tgtHeight = falling and 7.2 or (flying and (4.9 - airPit * 0.65) or 6.2)
    local tgtFov = flying and (296.0 - airPit * 10.0) or (264.0 + 13.0 * hiU * hiU + ((pl.boostTimer > 0) and 10.0 or 0.0))
    local lookAhead = 16.5
    local aside = 0
    if G.WEAR.parked(pl) then tgtBack, tgtHeight, lookAhead, aside = G.REPAIR.camera(pl) end      -- Panne: naeher heran, der Fahrer steigt aus
    local tMeta = G.TRACKS[G.trackIdx] or {}
    local limXMax = (G.trackIdx == 6) and 376.0 or ((G.trackIdx == 7) and 354.0 or 314.0)
    local limZMax = (G.trackIdx == 6) and 416.0 or ((G.trackIdx == 7) and 394.0 or 354.0)
    local limYMin = (G.trackIdx == 6) and -12.0 or 3.0
    local limYMax = (G.trackIdx == 6) and 95.0 or ((G.trackIdx == 7) and 54.0 or 134.0)
    if tMeta.camLim then
      limXMax, limZMax = tMeta.camLim.xMax, tMeta.camLim.zMax
      limYMin, limYMax = tMeta.camLim.yMin, tMeta.camLim.yMax
    end
    if seg and seg.camMinY then limYMin = seg.camMinY end
    local pTun = seg and seg.tunnel or 0
    local kdt = clamp(R3H.lastDt or 0.033, 0.004, 0.18)

    if (not isSplit) and G.state == "intro" then
      local endYaw = atan(tx, tz)
      local endX = clamp(px - sin(endYaw) * 9.8, 4.0, limXMax)
      local endY = clamp(py + 6.2, limYMin, limYMax)
      local endZ = clamp(pz - cos(endYaw) * 9.8, 4.0, limZMax)
      local endLookX = px + tx * lookAhead
      local endLookZ = pz + tz * lookAhead
      local endLookY = py + 1.5 + (ty or 0.0) * 6.5

      local u = clamp((G.introTimer or 0) / max(0.5, G.introDur or 4.2), 0.0, 1.0)
      local s = u * u * (3.0 - 2.0 * u)
      local inv = 1.0 - s

      local p0x, p0y, p0z, p1x, p1y, p1z
      local l0x, l0y, l0z, l1x, l1y, l1z
      if G.trackIdx == 5 then
        -- Indoor safe arc west of the TV bench (avoids East wall & sloped roof)
        p0x, p0y, p0z = 192.0, 82.0, 212.0
        l0x, l0y, l0z = 284.0, 46.0, 152.0
        p1x, p1y, p1z = 250.0, 56.0, 162.0
        l1x, l1y, l1z = 294.0, 44.0, 146.0
      else
        local x0, y0, z0, _, _, _, rx0, rz0 = G.evalTrack3D(pl.z + 24 * G.SEG_LEN, 0)
        local x1, y1, z1, _, _, _, rx1, rz1 = G.evalTrack3D(pl.z + 10 * G.SEG_LEN, 0)
        local hiMax = max(limYMin + 6.0, limYMax - 6.0)
        p0x = clamp(x0 + rx0 * 14.0, 8.0, limXMax - 4.0)
        p0y = clamp(y0 + 22.0, limYMin + 4.0, hiMax)
        p0z = clamp(z0 + rz0 * 14.0, 8.0, limZMax - 4.0)
        l0x, l0y, l0z = x1, y1 + 2.0, z1
        p1x = clamp(x1 + rx1 * 12.0, 8.0, limXMax - 4.0)
        p1y = clamp(y1 + 11.0, limYMin + 3.0, hiMax)
        p1z = clamp(z1 + rz1 * 12.0, 8.0, limZMax - 4.0)
        l1x, l1y, l1z = px + tx * 4.0, py + 1.8, pz + tz * 4.0
      end

      local w0, w1, w2 = inv * inv, 2.0 * inv * s, s * s
      local cx = clamp(w0 * p0x + w1 * p1x + w2 * endX, 4.0, limXMax)
      local cy = clamp(w0 * p0y + w1 * p1y + w2 * endY, limYMin, limYMax)
      local cz = clamp(w0 * p0z + w1 * p1z + w2 * endZ, 4.0, limZMax)
      local lx = w0 * l0x + w1 * l1x + w2 * endLookX
      local ly = w0 * l0y + w1 * l1y + w2 * endLookY
      local lz = w0 * l0z + w1 * l1z + w2 * endLookZ

      G.cam3dX, G.cam3dY, G.cam3dZ = cx, cy, cz
      G.cam3dYaw = atan(lx - cx, lz - cz)
      local dl = sqrt((lx - cx) * (lx - cx) + (lz - cz) * (lz - cz))
      G.cam3dPitch = clamp(atan(ly - cy, max(1.0, dl)), -1.15, 0.45)
      cs.camFov3d = 262.0 + 6.0 * s
      cs.camBack3d = 9.8
      cs.camH3d = 6.2
      cs.cam3dReady = true
      cs.lookTy = ty or 0.0
    elseif not cs.cam3dReady then
      cs.cam3dReady = true
      cs.camFov3d = 268.0
      cs.camBack3d = 9.8
      cs.camH3d = 6.2
      cs.cam3dYaw = targetYaw cs.rawX = nil
      cs.cam3dX = clamp(px - sin(cs.cam3dYaw) * 9.8, 4.0, limXMax)
      cs.cam3dY = clamp(py + 6.2, limYMin, limYMax)
      cs.cam3dZ = clamp(pz - cos(cs.cam3dYaw) * 9.8, 4.0, limZMax)
      cs.lookTy = ty or 0.0
      cs.cam3dPitch = -0.27
    else
      local dy = targetYaw - cs.cam3dYaw
      while dy > math.pi do dy = dy - 2 * math.pi end
      while dy < -math.pi do dy = dy + 2 * math.pi end
      local aYaw = 1.0 - exp(-7.5 * kdt)
      local aPos = 1.0 - exp(-15.0 * kdt)
      local aY   = 1.0 - exp(-10.5 * kdt)
      local aLk  = 1.0 - exp(-6.5 * kdt)
      local aPit = 1.0 - exp(-8.5 * kdt)
      local aCam = 1.0 - exp(-4.8 * kdt)
      cs.camFov3d  = (cs.camFov3d  or 268.0) + (tgtFov    - (cs.camFov3d  or 268.0)) * aCam
      cs.camBack3d = (cs.camBack3d or 9.8)   + (tgtBack   - (cs.camBack3d or 9.8))   * aCam
      cs.camH3d    = (cs.camH3d    or 6.2)   + (tgtHeight - (cs.camH3d    or 6.2))   * aCam
      cs.cam3dYaw = cs.cam3dYaw + dy * aYaw
      local camBack = cs.camBack3d
      local camHeight = cs.camH3d
      local turned = abs(pl.relYaw or 0) > math.pi / 2 and G.FREE.back(pl)       -- faehrt gegen die Richtung: Blick und Steigung umkehren
      if turned then tx, ty, tz = -tx, -ty, -tz end
      if seg and seg.coaster and ty < 0 then camHeight = camHeight - ty * camBack end   -- steil bergab: ueber der Bahn dahinter bleiben
      cs.camSide = (cs.camSide or 0) + (aside - (cs.camSide or 0)) * aCam
      local txCam = clamp(px - sin(cs.cam3dYaw) * camBack + rx * cs.camSide, 4.0, limXMax)
      local tzCam = clamp(pz - cos(cs.cam3dYaw) * camBack + rz * cs.camSide, 4.0, limZMax)
      local tyCam = clamp(py + airAlt * 0.62 + camHeight + airHop * 0.010, limYMin, limYMax)
      local maxCamY = limYMax
      if G.trackIdx == 6 and pSeg >= 384 and pSeg <= 446 then
        if pSeg <= 426 then
          maxCamY = -3.6
        else
          local frac = (pSeg - 426) / 20.0
          maxCamY = -3.6 + frac * frac * 42.0
        end
      elseif pTun == 1 or pTun == 2 then
        maxCamY = 16.0
      end
      if seg and seg.camMaxY and seg.camMaxY < maxCamY then maxCamY = seg.camMaxY end
      if tyCam > maxCamY then tyCam = maxCamY end
      if cs.rawX then cs.cam3dX, cs.cam3dZ = cs.rawX, cs.rawZ end
      cs.cam3dX = cs.cam3dX + (txCam - cs.cam3dX) * aPos
      cs.cam3dY = cs.cam3dY + (tyCam - cs.cam3dY) * aY
      cs.cam3dZ = cs.cam3dZ + (tzCam - cs.cam3dZ) * aPos
      if cs.cam3dY > maxCamY then cs.cam3dY = maxCamY end
      local inside = pl.free and 1 or G.FREE.sight(pl, seg, px, pz, cs.cam3dX, cs.cam3dZ, rx, rz)
      if pl.free or cs.rawX or inside < 1 then                         -- freier Raum: die Kamera rueckt heran, statt durch die Wand zu sehen
        local k, room = cs.roomK or 1, pl.free
        local see = room and G.ROUTES.roomSight(room, px, pz, cs.cam3dX, cs.cam3dZ) or inside
        k = see < k and see or k + (see - k) * (1 - math.exp(-kdt * 5))
        if k > .995 and see == 1 then k = 1 end
        if not room and k == 1 and inside == 1 then cs.rawX, cs.roomK = nil, nil
        else
          cs.rawX, cs.rawZ, cs.roomK = cs.cam3dX, cs.cam3dZ, k
          local x, z = px + (cs.cam3dX - px) * k, pz + (cs.cam3dZ - pz) * k
          if room and k <= see + .03 then x, z = G.ROUTES.roomPush(room, x, z) end
          cs.cam3dX, cs.cam3dZ = x, z
        end
      end
      cs.lookTy = (cs.lookTy or 0.0) + ((ty or 0.0) - (cs.lookTy or 0.0)) * aLk
      local lookX = px + tx * lookAhead
      local lookZ = pz + tz * lookAhead
      local lookY = falling and (py + dropY * 0.65 + 0.8) or (py + 1.5 + airAlt * 0.25 + (cs.lookTy or 0.0) * 6.5 - (flying and (1.1 + max(0, -airPit) * 0.8) or 0))
      local distL = sqrt((lookX - cs.cam3dX) * (lookX - cs.cam3dX) + (lookZ - cs.cam3dZ) * (lookZ - cs.cam3dZ))
      local tgtPitch = clamp(atan(lookY - cs.cam3dY, max(1.0, distL)), falling and -1.05 or -0.62, 0.34)
      cs.cam3dPitch = cs.cam3dPitch + (tgtPitch - cs.cam3dPitch) * aPit
      if cs.rawX then                                    -- dicht vor einer Wand: so steil hinunter, dass das Kart im Bild bleibt
        local ahead = (px - cs.cam3dX) * sin(cs.cam3dYaw) + (pz - cs.cam3dZ) * cos(cs.cam3dYaw)
        local need = clamp(0.36 - atan(cs.cam3dY - py - 0.6, max(ahead, 0.05)), -1.3, 0)
        if need < cs.cam3dPitch then cs.cam3dPitch = need end
      end
    end

    local shakeX, shakeY = 0, 0
    if isLocalFocus and (G.camShake or 0) > 0 then
      shakeX = sin(now * 58) * G.camShake * 0.45
      shakeY = cos(now * 47) * G.camShake * 0.30
    end

    local skyClear = (G.trackIdx == 6 and pTun == 0) and gfx.rgb(122, 198, 250)
                  or ((G.trackIdx == 7) and (C.smCeilTop or gfx.rgb(218, 228, 240)) or C.padDark)
    if tMeta.skyClear then
      tMeta._skyCol = tMeta._skyCol or gfx.rgb(tMeta.skyClear[1], tMeta.skyClear[2], tMeta.skyClear[3])
      skyClear = tMeta._skyCol
    end
    local prevCX, prevCY, prevCZ, prevYaw = G.cam3dX, G.cam3dY, G.cam3dZ, G.cam3dYaw
    if isSplit then
      G.cam3dX, G.cam3dY, G.cam3dZ, G.cam3dYaw = cs.cam3dX, cs.cam3dY, cs.cam3dZ, cs.cam3dYaw
    end
    G.viewer = pl            -- wessen Bild gerade entsteht
    G.K3D.pushAll(now, cs, pl, py, airPit, ownFall, isSplit)
    G.M3.pushWorld(now, cs.cam3dX, cs.cam3dY, cs.cam3dZ, cs.cam3dYaw, py)
    G.ATMO.before(now, cs, pl, isSplit)
    r3d.render(cs.cam3dX + shakeX, cs.cam3dY + shakeY, cs.cam3dZ, cs.cam3dYaw, cs.cam3dPitch, cs.camFov3d or 268, skyClear)
    G.TRAIL.draw(pl, now)
    G.SIGNS.draw(pl, now)
    if tMeta.drawDecorWorld then tMeta.drawDecorWorld(now) end

    -- Landezonen-Zielmarker voraus waehrend Gleiterflug
    if G.R3H.airJumpId and G.gliderTimer > 0 then
      R3H.jumpLandSeg = R3H.jumpLandSeg or {}
      local lSeg = R3H.jumpLandSeg[G.R3H.airJumpId]
      if not lSeg then
        for sOff = 1, 70 do
          local sIdx = ((pSeg + sOff - 1) % G.NUM_SEGS) + 1
          local sgT = segs[sIdx]
          if sgT and (not sgT.gap) and (not sgT.glide) and (not sgT.launchBoost) then
            lSeg = sIdx; break
          end
        end
        R3H.jumpLandSeg[G.R3H.airJumpId] = lSeg or 0
      end
      if lSeg and lSeg > 0 then
        local lx0, ly0, lz0 = G.evalTrack3D((lSeg + 0.5) * G.SEG_LEN, -0.55)
        local lx1, ly1, lz1 = G.evalTrack3D((lSeg + 0.5) * G.SEG_LEN,  0.55)
        local v0, sx0, sy0, sc0 = r3d.project(lx0, ly0 + 0.55, lz0, false)
        local v1, sx1, sy1 = r3d.project(lx1, ly1 + 0.55, lz1, false)
        if v0 and v1 and sc0 > 3 then
          local pulseCol = (floor(now * 8) % 2 == 0) and C.padCyan or C.gold
          gfx.line(floor(sx0), floor(sy0), floor(sx1), floor(sy1), pulseCol)
          gfx.line(floor(sx0), floor(sy0) - 2, floor((sx0 + sx1) * 0.5), floor((sy0 + sy1) * 0.5) - 7, C.white)
          gfx.line(floor(sx1), floor(sy1) - 2, floor((sx0 + sx1) * 0.5), floor((sy0 + sy1) * 0.5) - 7, C.white)
        end
      end
    end

    R3H.sprN = 0
    local KART_NEAR = 2.2
    local pushSpr = R3H.pushSpr
    local sid = 0
    local cFx, cFz = sin(G.cam3dYaw), cos(G.cam3dYaw)
    -- Im Flug haengt die Kamera weiter zurueck: Verfolger dazwischen wuerden den eigenen Fahrer verdecken
    if airAlt > 0.3 and pl then
      local px, _, pz = G.evalTrack3D(pl.z, pl.x, pl.route)
      KART_NEAR = math.max(KART_NEAR, 0.8 * ((px - G.cam3dX) * cFx + (pz - G.cam3dZ) * cFz))
    end
    for ri = 1, #G.racers do
      local r = G.racers[ri]
      local kx, ky, kz, rtx, _, rtz, _, _, rSegIdx = G.evalTrack3D(r.z, r.x, r.route)
      local rSgPre = G.ROUTES.segFor(r, rSegIdx)
      ky = ky + G.VERGE.lift(rSgPre, r.x, ky, kx, kz, r.low)      -- neben der Strecke: Randstein hoch, Rasen runter
      local groundY = ky
      if r.isPlayer then
        ky = ky + (ownFall and (G.fallDropY or 0) or (G.airAlt + G.hopZ * 0.012)) + G.SPLASH.dropY()
      else
        local alt, hop = G.PHYS.airOf(r)
        ky = ky + alt + hop * 0.012
      end
      local dx, dy, dz = kx - G.cam3dX, ky - G.cam3dY, kz - G.cam3dZ
      local relYaw3d = nil
      if (r ~= pl) or ((not isSplit) and G.state == "intro") then
        local rYaw = atan(rtx, rtz)
        local viewYaw = atan(dx, dz)
        local dyaw = rYaw - viewYaw
        while dyaw >  math.pi do dyaw = dyaw - 2 * math.pi end
        while dyaw < -math.pi do dyaw = dyaw + 2 * math.pi end
        relYaw3d = dyaw
      end
      -- Fremde Karts direkt vor der Linse wuerden das halbe Bild verdecken
      if r == pl or dx * cFx + dz * cFz > KART_NEAR then
        sid = sid + 1
        pushSpr(sid, "r", r, kx, ky, kz, dx*dx + dy*dy + dz*dz, groundY, rSegIdx, relYaw3d, false, false)
      end
    end
    -- Was als 3D-Modell gezeichnet wird (models3d.lua), braucht hier kein Sprite mehr
    local mesh3d = G.M3.on
    if G.sprRoboVac and not mesh3d then
      for _, v in ipairs(G.vacuums) do
        local vx = math.sin(G.EVENTS.now(now) * 1.45 + v.phase) * 0.72
        local x, y, z = G.evalTrack3D(v.z, vx)
        local dx, dy, dz = x - G.cam3dX, y - G.cam3dY, z - G.cam3dZ
        local fwd = dx * cFx + dz * cFz
        local d2 = dx*dx + dy*dy + dz*dz
        if fwd > 0.8 and d2 < 14400 * G.view2 then
          sid = sid + 1
          pushSpr(sid, "v", v, x, y, z, d2, nil, nil, nil, (math.cos(G.EVENTS.now(now) * 1.45 + v.phase) < 0), false)
        end
      end
    end
    if #G.dynObs > 0 then
      for _, ob in ipairs(G.dynObs) do
        local osg = segs[ob.seg]
        local doEval = not G.M3.drawsObstacle(ob)
        if osg and doEval then
          local odx, odz = osg.wx - G.cam3dX, osg.wz - G.cam3dZ
          if (odx * cFx + odz * cFz) < -3.0 or (odx*odx + odz*odz) > 16900 * G.view2 then doEval = false end
        end
        if doEval then
          local ox, revBlink = G.evalDynObsX(ob, now)
          local x, y, z = G.evalTrack3D(ob.z, ox)
          local dx, dy, dz = x - G.cam3dX, y - G.cam3dY, z - G.cam3dZ
          local fwd = dx * cFx + dz * cFz
          local d2 = dx*dx + dy*dy + dz*dz
          if fwd > 0.8 and d2 < 14400 * G.view2 then
            sid = sid + 1
            pushSpr(sid, "o", ob, x, y + 0.45, z, d2, nil, nil, nil, false, revBlink)
          end
        end
      end
    end
    if #R3H.props > 0 then
      for _, pr in ipairs(R3H.props) do
        if pr.spr then
          local dx, dy, dz = pr.wx - G.cam3dX, pr.wy - G.cam3dY, pr.wz - G.cam3dZ
          local fwd = dx * cFx + dz * cFz
          if fwd > 0.8 then
            local d2 = dx*dx + dy*dy + dz*dz
            if d2 < (pr.maxD2 or 14400) * G.view2 then
              sid = sid + 1
              pushSpr(sid, "p", pr, pr.wx, pr.wy, pr.wz, d2, nil, nil, nil, false, false)
            end
          end
        end
      end
    end
    -- Gold-Leckerli (uncollected collectibles on 3D tracks 5..11)
    local trTreats = G.GOLD_TREATS and G.GOLD_TREATS[G.trackIdx]
    if trTreats and G.sprGoldTreat and G.PROG and not mesh3d then
      for slot, trDef in ipairs(trTreats) do
        if not G.PROG.isTreatCollected(G.trackIdx, slot) then
          local tz = (trDef.segFrac or 0.25) * G.TRACK_LEN
          local gx, gy, gz = G.evalTrack3D(tz, trDef.x or 0)
          local dx, dy, dz = gx - G.cam3dX, gy - G.cam3dY, gz - G.cam3dZ
          local fwd = dx * cFx + dz * cFz
          local d2 = dx*dx + dy*dy + dz*dz
          if fwd > 0.8 and d2 < 22500 * G.view2 then
            sid = sid + 1
            local bob = math.sin(now * 5.2 + slot * 1.9) * 0.35
            pushSpr(sid, "gt", slot, gx, gy + (trDef.yOff or 1.2) + bob, gz, d2, nil, nil, nil, false, false)
          end
        end
      end
    end
    if G.sprBox and not mesh3d then
      for _, bSeg in ipairs(G.boxSegs) do
        local s = segs[bSeg]
        if s then
          local dx0, dy0, dz0 = s.wx - G.cam3dX, s.wy - G.cam3dY, s.wz - G.cam3dZ
          local fwd0 = dx0 * cFx + dz0 * cFz
          if fwd0 > -2.0 and (dx0*dx0 + dy0*dy0 + dz0*dz0 < 12100 * G.view2) then
            local bz = (bSeg - 0.5) * G.SEG_LEN
            for _, slot in ipairs(s.boxSlots or G.ALL_BOX_SLOTS) do
              if (G.boxRespawn[bSeg * 10 + slot] or 0) <= now then
                local bx, by, bzv = G.evalTrack3D(bz, G.LANES[slot])
                local bob = math.sin(now * 5.0 + bSeg + slot) * 0.22
                local dx, dy, dz = bx - G.cam3dX, by - G.cam3dY, bzv - G.cam3dZ
                if dx * cFx + dz * cFz > 0.8 then
                  sid = sid + 1
                  pushSpr(sid, "b", nil, bx, by + 0.48 + bob, bzv, dx*dx + dy*dy + dz*dz, nil, nil, nil, false, false)
                end
              end
            end
          end
        end
      end
    end

    local sprList = R3H.endSpr()
    local lastPlX, lastPlY = G.W * 0.5, 250
    for _, it in ipairs(sprList) do
      if it.kind == "r" then
        local r = it.obj
        local angKey, flip, drvLeanExtra, wide = G.ANIM.angle(r, now, it.relYaw3d)
        local spB, spD, spL = G.getModularAngleSprites(r.kartSlot or 1, r.drv, angKey)
        if spB then
          local rSeg = it.segIdx or ((math.floor(r.z / G.SEG_LEN) % G.NUM_SEGS) + 1)
          local rSg = G.ROUTES.segFor(r, rSeg)
          local tgtP = (rSg and rSg.ty or 0.0)
          r.pitchVis = (r.pitchVis or 0.0) + (tgtP - (r.pitchVis or 0.0)) * (1.0 - exp(-10.0 * kdt))
          local drvDy = -clamp((r.pitchVis or 0.0) * 0.72 + (r.isPlayer and (airPit * 0.18) or 0), -0.32, 0.32)
          local rAlt, rHop, rSail = G.PHYS.airOf(r)
          local isFly = not (r.isPlayer and ownFall) and (rAlt > 0.12 or rHop > 2)
          if isFly then
            local shY = (rSg and rSg.gap and not r.low) and (rSg.shadowY or ((G.trackIdx == 6 and rSg.jumpId == 2) and -1.0 or (G.trackIdx == 6 and 0.25 or ((G.trackIdx == 7) and 0.35 or 28.0)))) or ((it.groundY or it.wy) + 0.50)
            local svis, shx, shy, shsc = r3d.project(it.wx, shY, it.wz)
            if svis and shsc > 4 then
              local altH = rAlt + rHop * 0.012
              local altSc = clamp(1.0 - altH * 0.11, 0.34, 1.0)
              local sr = clamp(floor(0.95 * shsc * 0.58 * altSc), 4, 22)
              local shAlp = clamp(floor(155 * altSc), 50, 155)
              FX.softShadow(shx, shy, sr, max(3, sr * 0.42), shAlp)
            end
          end
          local sq = r.squashY or 0
          local curbBump = (r.isPlayer and G.onCurb and not ownFall and r.speed > 160) and sin(now * 62) * 0.12 or 0
          local curbTilt = (r.isPlayer and G.onCurb and not ownFall and r.speed > 160) and ((r.x < 0 and -2.2 or 2.2) * sin(now * 48)) or 0
          local revVib = (r.isPlayer and G.state == "countdown" and G.startRevActive) and (sin(now * 92) * 0.04) or 0
          local revTilt = (r.isPlayer and G.state == "countdown" and G.startRevActive) and (sin(now * 68) * (2.2 + (G.startRpm or 0) * 2.4)) or 0
          local bounce = ((r.speed > 40 and not ownFall and not (r.isPlayer and G.gliderTimer > 0)) and (sin(now * 26 + r.drv * 1.7) * 0.05 + curbBump) or 0) + revVib
          local vib = (r.isPlayer and G.drifting and not ownFall) and (sin(now * 46) * 1.4) or 0
          local flyLean = (r.isPlayer and flying) and ((G.airRoll or 0) * 12.0) or 0
          local fallLean = (r.isPlayer and ownFall) and ((G.fallSide or 1) * 18.0 * sin(now * 16.0)) or 0
          local lean = r.isPlayer and (r.steerVis * 1.5 + G.driftDir * 3.8 * G.driftAnim + flyLean + fallLean + curbTilt + vib + revTilt) or (r.steerVis * 1.3 + (r.netFall and 18.0 * sin(now * 16.0) or 0))
          if (r.isPlayer and G.trickTimer or r.trickAt and 0.55 - (now - r.trickAt) or 0) > 0 then
            local left = r.isPlayer and G.trickTimer or 0.55 - (now - r.trickAt)
            lean = lean + sin((left / 0.55) * math.pi * 2.0) * 15.0
          end
          local isGliding = rSail
          local rollDeg = 0
          if isGliding then
            rollDeg = r.isPlayer and ((G.airRoll or 0) * 22.0) or (clamp(r.steerVis or 0, -1, 1) * 14.0)
          end
          local salto = G.PHYS.flipAngle(r, now)
          if salto then rollDeg = math.deg(salto) end                -- Salto: das Bild dreht sich einmal herum
          local wyMod = it.wy + 0.42 + bounce - sq * 0.35
          local kH = 2.95 * (1.0 - sq * 0.22)
          local mesh = r.mesh3d and G.K3D.shown(r)          -- Kart steht schon als 3D-Modell im Bild
          local vis, sx, sy, sc
          if mesh then vis, sx, sy, sc = G.K3D.anchor(r, it.wx, wyMod, it.wz)
          else vis, sx, sy, sc = r3d.sprite(spB, it.wx, wyMod, it.wz, kH, lean, flip, rollDeg, wide) end
          if vis then
            if r == pl and not mesh then G.PARTS.behind(it.wx, it.wy, it.wz) end
            FX.setKartPose(r, angKey, flip, lean, rollDeg, abs(rollDeg) > 0.5 and 1 or wide)
            local wheels = not mesh and G.ANIM.wheels(r, angKey)
            if wheels then r3d.sprite(wheels, it.wx, wyMod, it.wz, kH, lean, flip, rollDeg, wide) end
            if r.isPlayer and isLocalFocus then
              FX.drawDriftSkidMarks(r, sx, sy, sc, now)
              FX.drawStartRevEffects(r, sx, sy, sc, now)
            end
            if spD and not mesh and not G.WEAR.isOut(r) then      -- sonst repariert er gerade (render/repair.lua)
              local dH, dW, sway = G.ANIM.driver(r, now)
              if abs(rollDeg) > 0.5 then dH, dW = 1, 1 end      -- im Gleiter dreht sich das Bild um die Mitte: gleich gross lassen
              local dLean = lean + drvLeanExtra + sway
              r3d.sprite(spD, it.wx, wyMod + drvDy, it.wz, kH * dH, dLean, flip, rollDeg, wide * dW)
              local extra, exLean = G.ANIM.extra(r, angKey, now)
              if extra then r3d.sprite(extra, it.wx, wyMod + drvDy, it.wz, kH * dH, dLean + exLean, flip, rollDeg, wide * dW) end
            end
            if spL and not mesh then r3d.sprite(spL, it.wx, wyMod, it.wz, kH, lean, flip, rollDeg, wide) end
            if r.isPlayer and isLocalFocus then
              lastPlX, lastPlY = sx, sy
              if ownFall and (G.fallTimer or 0) < 0.24 then
                local fp = (0.24 - G.fallTimer) / 0.24
                local fr = max(2, floor(6 * (1.0 - fp)))
                local lx, ly, rx, ry = FX.tires(r, sx, sy, sc)
                gfx.circle(floor(lx - fp * 10), ly - 2, fr, C.puff)
                gfx.circle(floor(rx + fp * 10), ry - 2, fr, C.puff)
              elseif G.onCurb and not ownFall and r.speed > 160 then
                local lx, ly, rx, ry = FX.tires(r, sx, sy, sc)
                if r.x > 0 then lx, ly = rx, ry end
                local cxSp = lx + ((floor(now * 30) % 3) - 1) * 2
                local cySp = ly - (floor(now * 24) % 4)
                gfx.circle(floor(cxSp), floor(cySp), 2, (floor(now * 20) % 2 == 0) and C.amber or C.white)
              end
              if r.speed > 180 and not ownFall and G.gliderTimer <= 0 then
                local pCol = (r.boostTimer > 0) and C.t3Pad or C.puff
                FX.drawKartExhaust(r, sx, sy, sc, now, pCol)
              end
              FX.drawDriftSparksAndBar(r, sx, sy, sc, now)
            elseif r == pl then
              FX.drawDriftOf(r, sx, sy, sc, now)
            end
            G.TRAIL.drawPuffs(r)
            if r.starTimer > 0 then
              local pulse = floor(sin(now * 18) * 3)
              local sr = clamp(floor(38 * sc), 8, 46) + pulse
              FX.drawRing(floor(sx), floor(sy - floor(26 * sc)), sr, (floor(now * 12) % 2 == 0) and C.gold or C.padCyan, 2)
            elseif r.boostTimer > 0 then
              local br = clamp(floor(14 * sc), 4, 22)
              FX.drawRing(floor(sx), floor(sy - floor(8 * sc)), br, C.padCyan, 1)
            end
            FX.drawKartExtras(r, sx, sy, max(0.30, sc), now, G.H)
            if isGliding then
              local openT = r.isPlayer and (G.gliderOpen or 1.0) or 1.0
              local openSc = (openT < 0.7) and (openT / 0.7 * 1.16) or (1.16 - (openT - 0.7) / 0.3 * 0.16)
              local gLean = lean * 1.10 + sin(now * 6.5 + r.drv) * 2.0
              local rollRad = rollDeg * 0.01745329
              local gY = wyMod + 2.05 * cos(rollRad) + (r.isPlayer and (airPit * 0.28) or 0)
              local gWx = it.wx + (rx or 0) * sin(rollRad) * 0.52
              local gWz = it.wz + (rz or 0) * sin(rollRad) * 0.52
              local glIdx = r.glider or 1
              local gSpr = (G.ensureGliderAngle and G.ensureGliderAngle(glIdx, angKey, G.KMODS.chuteOf(r.mods, r))) or (G.ensureGliderSprite and G.ensureGliderSprite(glIdx)) or R3H.spr.glider
              if mesh then                               -- vor den Kopf ziehen, das Modell hat Tiefe
                gWx, gWz, gY = gWx - sin(G.cam3dYaw) * 1.6, gWz - cos(G.cam3dYaw) * 1.6, gY + 0.75
              end
              if gSpr then
                r3d.sprite(gSpr, gWx, gY, gWz, 2.35 * openSc, gLean, flip, rollDeg)
                if r.isPlayer then
                  -- Rotierte Fluegelspitzen-Kondensstreifen & radiale Stroemungslinien
                  local tipDx = 34 * openSc
                  local tipDy = -46 * sc + (airPit * 6)
                  local cR, sR = cos(rollRad), sin(rollRad)
                  for wi = 0, 1 do
                    local pf = (now * 9.0 + wi * 0.5) % 1.0
                    local pr = max(1, floor(4.5 * (1.0 - pf)))
                    local lx = -tipDx - pf * 12
                    local rx2 = tipDx + pf * 12
                    gfx.circle(floor(sx + lx * cR + lean * 0.5), floor(sy + tipDy + lx * sR + pf * 14), pr, C.white)
                    gfx.circle(floor(sx + rx2 * cR + lean * 0.5), floor(sy + tipDy + rx2 * sR + pf * 14), pr, C.white)
                  end
                  local spdM = (airPit < -0.2) and 1.55 or 1.0
                  local wp = (now * 16.0 * spdM) % 1.0
                  for si = 0, 5 do
                    local ang = -2.4 + si * 0.36
                    if si >= 3 then ang = 0.7 + (si - 3) * 0.36 end
                    local u = (wp + (si % 2) * 0.5) % 1.0
                    local r1 = 80 + u * 210
                    local r2 = r1 + 38 + (airPit < -0.2 and 22 or 0)
                    local cx0, cy0 = G.W * 0.5, 118
                    local sA, cA = sin(ang), cos(ang)
                    gfx.line(floor(cx0 + cA * r1), floor(cy0 + sA * r1 * 0.65),
                             floor(cx0 + cA * r2), floor(cy0 + sA * r2 * 0.65),
                             (si % 2 == 0) and C.white or C.padCyan)
                  end
                end
              else
                FX.drawCatGlider(sx, sy, 0.95 * openSc, now, r.steerVis, r.isPlayer)
              end
            end
            if r.isPlayer and G.gliderDustTimer > 0 then
              local p = (1.0 - G.gliderDustTimer / 0.28)
              local dr = math.max(2, math.floor(7 * (1.0 - p)))
              gfx.circle(math.floor(sx - 18 - p * 18), math.floor(sy - 4 - p * 6), dr, C.puff)
              gfx.circle(math.floor(sx + 18 + p * 18), math.floor(sy - 4 - p * 6), dr, C.puff)
            end
          end
        end
      elseif it.kind == "v" then
        r3d.sprite(G.sprRoboVac, it.wx, it.wy + 0.48, it.wz, 1.65, 0, it.flip)
      elseif it.kind == "o" then
        local ob = it.obj
        local k = ob.kind
        local oSpr, oH, oLean = R3H.spr[k], 1.75, 0
        local flip = (math.cos(now * (ob.spd or 1.0) + (ob.phase or 0)) < 0)
        if k == "garageCar" then
          oSpr = (R3H.dupCars and R3H.dupCars[2]) or R3H.spr.carRed
          oH = 2.45; flip = false
        elseif k == "sandball" then
          oH = 1.95; oLean = math.sin(now * 6.0) * 6.0
        elseif k == "beetle" then oH = 1.45
        elseif k == "ducks" then oH = 1.65
        elseif k == "smCart" then oH = 2.25; oLean = math.sin(now * 4.5) * 3.0
        elseif k == "smCleaner" then oH = 1.85
        end
        if ob.h then oH = ob.h end -- Hindernis-Hoehe aus der Strecke
        if oSpr then
          local vis, osx, osy, osc = r3d.sprite(oSpr, it.wx, it.wy, it.wz, oH, oLean, flip)
          if vis and k == "garageCar" and it.revBlink and (math.floor(now * 8) % 2 == 0) then
            local rw = math.max(8, math.floor(0.75 * osc))
            gfx.circle(math.floor(osx - rw * 0.42), math.floor(osy - rw * 0.35), math.max(2, math.floor(rw * 0.16)), C.white)
            gfx.circle(math.floor(osx + rw * 0.42), math.floor(osy - rw * 0.35), math.max(2, math.floor(rw * 0.16)), C.white)
          end
        else
          local vis, osx, osy, osc = r3d.project(it.wx, it.wy, it.wz, true)
          if vis and osc > 5 then
            FX.drawDynObstacle3D(ob, osx, osy, osc, now, it.revBlink)
          end
        end
      elseif it.kind == "p" then
        local pr = it.obj
        r3d.sprite(pr.spr, it.wx, it.wy, it.wz, pr.h or 5.0, 0, pr.flip or false)
      elseif it.kind == "gt" then
        local flipGt = (math.floor(now * 3.5 + (it.obj or 1)) % 2 == 1)
        r3d.sprite(G.sprGoldTreat, it.wx, it.wy, it.wz, 2.35, 0, flipGt)
        local gvis, gsx, gsy, gsc = r3d.project(it.wx, it.wy, it.wz, true)
        if gvis and gsc > 5 and (math.floor(now * 8 + (it.obj or 1)) % 2 == 0) then
          gfx.circle(floor(gsx + sin(now * 7) * 0.6 * gsc), floor(gsy - 1.1 * gsc), math.max(2, floor(0.14 * gsc)), C.white)
        end
      else
        r3d.sprite(G.sprBox, it.wx, it.wy + 0.15, it.wz, 1.95, 0, false)
      end
    end

    for _, tr in ipairs(mesh3d and {} or G.traps) do
      local tx3, ty3, tz3 = G.evalTrack3D(tr.z, tr.x, tr.route)
      local dx3, dz3 = tx3 - G.cam3dX, tz3 - G.cam3dZ
      if dx3 * dx3 + dz3 * dz3 < 4900 and math.abs(ty3 - py) < 10.0 then
        local vis, sx, sy, sc = r3d.project(tx3, ty3 + 0.45, tz3, true)
        if vis and sc > 8 then
          if tr.kind == "bricks" then
            local bw = clamp(math.floor(0.26 * sc), 4, 14)
            local bh = clamp(math.floor(0.16 * sc), 3, 9)
            gfx.rect(math.floor(sx - bw * 1.4), math.floor(sy - bh), bw, bh, C.red)
            gfx.rect(math.floor(sx - bw * 0.2), math.floor(sy - bh), bw, bh, C.gold)
            gfx.rect(math.floor(sx + bw * 0.6), math.floor(sy - bh * 1.3), bw, bh, C.blue)
            gfx.rect(math.floor(sx - bw * 0.8), math.floor(sy - bh * 1.8), bw, bh, C.green)
          elseif tr.kind == "fake_box" then
            local bw = clamp(math.floor(0.75 * sc), 10, 32)
            local blink = (math.floor(now * 8) % 2 == 0)
            gfx.rect_outline(math.floor(sx - bw * 0.5), math.floor(sy - bw), bw, bw, blink and C.red or C.orange, C.gold)
            gfx.text(math.floor(sx - 3), math.floor(sy - bw * 0.68), "!", C.white, 1)
          elseif tr.kind == "crab" then
            local rad = clamp(math.floor(0.42 * sc), 4, 20)
            gfx.circle(math.floor(sx), math.floor(sy) - rad, rad, C.red)
            gfx.circle(math.floor(sx - rad), math.floor(sy) - rad * 2, math.max(2, rad // 2), C.red)
            gfx.circle(math.floor(sx + rad), math.floor(sy) - rad * 2, math.max(2, rad // 2), C.red)
          elseif tr.kind == "ice_patch" then
            local rw = clamp(math.floor(0.55 * sc), 6, 28)
            local rh = math.max(3, math.floor(rw * 0.38))
            gfx.rect_alpha(math.floor(sx - rw), math.floor(sy - rh), rw * 2, rh * 2, C.padCyan, 175)
            gfx.line(math.floor(sx - rw * 0.6), math.floor(sy - rh * 0.3), math.floor(sx + rw * 0.3), math.floor(sy - rh * 0.5), C.white)
          else
            local rad = clamp(math.floor(0.24 * sc), 2, 12)
            gfx.circle(math.floor(sx), math.floor(sy) - rad, rad, C.kibble)
            gfx.circle(math.floor(sx), math.floor(sy) - rad, math.max(1, math.floor(rad * 0.5)), C.amber)
          end
        end
      end
    end
    for _, y in ipairs(mesh3d and {} or G.yarns) do
      local yx3, yy3, yz3 = G.evalTrack3D(y.z, y.x, y.route)
      local dx3, dz3 = yx3 - G.cam3dX, yz3 - G.cam3dZ
      if dx3 * dx3 + dz3 * dz3 < 4900 and math.abs(yy3 - py) < 10.0 then
        local bounce = (y.kind == "soccer") and math.abs(math.sin(now * 10.0)) * 0.55 or 0
        local vis, sx, sy, sc = r3d.project(yx3, yy3 + 0.50 + bounce, yz3, true)
        if vis and sc > 8 then
          if y.kind == "beachball" then
            local rad = clamp(math.floor(0.9 * sc), 6, 40)
            gfx.circle(math.floor(sx), math.floor(sy) - rad, rad, C.white)
            gfx.circle(math.floor(sx), math.floor(sy) - rad, math.max(3, math.floor(rad * 0.6)), C.red)
          elseif y.kind == "soccer" then
            local rad = clamp(math.floor(0.36 * sc), 4, 18)
            gfx.circle(math.floor(sx), math.floor(sy) - rad, rad, C.white)
            gfx.circle(math.floor(sx), math.floor(sy) - rad, math.max(2, math.floor(rad * 0.45)), C.black)
          elseif y.kind == "snowball" then
            local rad = clamp(math.floor(0.34 * sc), 3, 16)
            gfx.circle(math.floor(sx), math.floor(sy) - rad, rad, C.padCyan)
            gfx.circle(math.floor(sx), math.floor(sy) - rad, math.max(2, math.floor(rad * 0.72)), C.white)
          else
            local rad = clamp(math.floor(0.30 * sc), 2, 14)
            gfx.circle(math.floor(sx), math.floor(sy) - rad, rad, C.pink)
            gfx.circle(math.floor(sx), math.floor(sy) - rad, math.max(1, math.floor(rad * 0.5)), C.white)
          end
        end
      end
    end
    FX.drawHornWaves3D(py)
    G.LASSO.draw(py)
    if G.stormCloudFx and #G.stormCloudFx > 0 then
      for _, scFx in ipairs(G.stormCloudFx) do
        local tgt = scFx.target and G.racers[scFx.target] or nil
        if tgt then
          local cx3, cy3, cz3 = G.evalTrack3D(tgt.z, tgt.x, tgt.route)
          local vis, sx, sy, sc = r3d.project(cx3, cy3 + 4.4, cz3, true)
          if vis and sc > 4 then
            local rP = clamp(math.floor(0.55 * sc), 8, 28)
            if not mesh3d then
              gfx.circle(math.floor(sx - rP * 0.65), math.floor(sy), math.floor(rP * 0.8), C.shadow)
              gfx.circle(math.floor(sx + rP * 0.65), math.floor(sy), math.floor(rP * 0.8), C.shadow)
              gfx.circle(math.floor(sx), math.floor(sy - rP * 0.35), rP, C.muted)
            end
            if scFx.zapped then
              gfx.line(math.floor(sx - 3), math.floor(sy + 4), math.floor(sx + 6), math.floor(sy + rP * 1.4), C.gold)
              gfx.line(math.floor(sx + 6), math.floor(sy + rP * 1.4), math.floor(sx - 4), math.floor(sy + rP * 2.8), C.white)
            end
          end
        end
      end
    end

    G.PARTS.draw()
    G.ATMO.after()
    G.SPLASH.draw(lastPlX, lastPlY - 72)
    if tMeta.drawDecorScreen then tMeta.drawDecorScreen(now) end
    if isSplit then
      G.cam3dX, G.cam3dY, G.cam3dZ, G.cam3dYaw = prevCX, prevCY, prevCZ, prevYaw
      G.UI.drawSplitHud(pl, slotNum or 1, now, isLocalFocus)
    elseif G.state == "intro" then
      G.OVERLAY.intro(now)
    else
      -- Tempolinien am Bildrand nur beim Turbo: kurz, wenige und in einer Farbe. Als Dauerzustand wirkten
      -- sie wie Bildfehler auf Waenden und Moebeln.
      if (not isSplit) and G.state == "race" and (pl.boostTimer or 0) > 0.05 then
        local tick = floor(now * 20)
        for li = 1, 4 do
          local ph = ((tick * 37 + li * 53) % 100) / 100.0
          local len = floor((14 + ph * 30) * clamp(pl.boostTimer * 2, 0.3, 1.0))
          local ly = 84 + ((li * 47 + (tick % 3) * 9) % 170)
          local dy = floor((ly - 166) * 0.10)
          if li % 2 == 0 then
            gfx.line(0, ly, len, ly - dy, C.padCyan)
          else
            gfx.line(639, ly, 639 - len, ly - dy, C.padCyan)
          end
        end
      end
      G.UI.drawRaceHudOverlay(pl, now, lastPlX, lastPlY)
    end
  end


  --- Steht der Fahrer vor einem Tor zwischen Aussenwelt und Innenraum, sieht man hindurch: Die Strecke nennt es mit
  --- viewDoor(pl), solange das Bild entsteht, steht es in G.viewDoor (Strecke 13, r3d.portal).
  local drawView = R3D.drawWorld3DForRacer
  function R3D.drawWorld3DForRacer(racer, cam, split, slot)
    local meta = G.TRACKS[G.trackIdx]
    G.viewDoor = meta and meta.viewDoor and r3d.portal and meta.viewDoor(racer or G.MP.localPlayer()) or nil
    drawView(racer, cam, split, slot)
    G.viewDoor = nil
  end

  function R3D.drawWorld3D()
    R3D.drawWorld3DForRacer(G.MP.localPlayer(), G, false, G.MP.localSlot())
  end
end
