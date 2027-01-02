return function(G)
  local C = G.C
  local clamp = G.clamp
  local FX = {}
  G.FX = FX
  local R2D = {}
  G.R2D = R2D

  function FX.drawRing(cx, cy, r, col, thick)
    if r < 2 then return end
    local segs = (r >= 18) and 16 or 12
    local step = (math.pi * 2.0) / segs
    local px0, py0 = math.floor(cx + r), math.floor(cy)
    local x1, y1 = px0, py0
    local maxT = thick or 1
    for i = 1, segs do
      local ang = i * step
      local x2 = math.floor(cx + math.cos(ang) * r)
      local y2 = math.floor(cy + math.sin(ang) * r)
      gfx.line(x1, y1, x2, y2, col)
      if maxT >= 2 then
        gfx.line(x1, y1 + 1, x2, y2 + 1, col)
      end
      x1, y1 = x2, y2
    end
  end

  --- Schillernde Seifenblase
  function FX.bubble(x, y, r)
    x, y, r = math.floor(x), math.floor(y), math.floor(r)
    if r < 3 then gfx.circle(x, y, math.max(1, r), C.white) return end
    FX.drawRing(x, y, r, C.padCyan, 1)
    FX.drawRing(x, y, r - 1, C.white, 1)
    gfx.circle(x - r // 3, y - r // 3, math.max(1, r // 4), C.white)
  end

  --- Faehrt dieses Kart mit Seifenblasen statt Rauch?
  local function blowsBubbles(r)
    local k = G.KARTS[G.getRacerKartId(r)]
    return k ~= nil and k.bubbles == true
  end
  FX.blowsBubbles = blowsBubbles

  -- Wo die Hinterreifen in den gemalten Ansichten den Boden beruehren: { linker x, y, rechter x, y } in Bildpunkten der
  -- Zeichnung, von der Mitte aus und vom unteren Rand nach oben. Passt fuer alle Karts, sie sind im selben Mass gezeichnet.
  local TIRES = {
    rear = { -31, 6, 31, 6 }, mid1 = { -33, 9, 28, 6 }, soft = { -36, 12, 24, 7 }, mid2 = { -38, 14, 15, 7 },
    turn = { -40, 15, 6, 7 }, drift = { -39, 15, -12, 7 }, side = { -35, 12, -35, 7 },
    front_turn = { 12, 13, 39, 14 }, front = { 30, 13, -30, 13 },
  }

  --- Dieselben Punkte fuer die gerade gezeichnete Ansicht von r, gespiegelt und gestreckt wie das Bild
  function FX.tireSpots(r)
    local p, wide = TIRES[r and r.fxAng or "rear"] or TIRES.rear, r and r.fxWide or 1
    if r and r.fxFlip then return -p[3] * wide, p[4], -p[1] * wide, p[2] end
    return p[1] * wide, p[2], p[3] * wide, p[4]
  end

  --- Bodenpunkte der Hinterreifen auf dem Bildschirm: links x, y, rechts x, y (vom Fahrer aus gesehen).
  --- sx, sy, sc = Kart wie an r3d.sprite, die Lage kommt aus FX.setKartPose.
  function FX.tires(r, sx, sy, sc)
    local t = r and r.mesh3d and G.K3D.shown(r) and r.mesh3d.tires      -- 3D-Kart: echte Lage der Raeder
    if t then
      local okL, lx, ly = r3d.project(t[1], t[2], t[3], false)
      local okR, rx, ry = r3d.project(t[4], t[5], t[6], false)
      if okL and okR then return math.floor(lx), math.floor(ly), math.floor(rx), math.floor(ry) end
    end
    local lx, ly, rx, ry = FX.tireSpots(r)
    return math.floor(sx + lx * sc), math.floor(sy - ly * sc), math.floor(sx + rx * sc), math.floor(sy - ry * sc)
  end

  function FX.drawDriftSkidMarks(r, kx, ky, scale, now)
    if not G.drifting or G.driftDir == 0 then return end
    local soft = G.TRAIL.active()                     -- Spuren und Rauch kommen dann aus render/drift_fx.lua
    if soft and not blowsBubbles(r) then return end
    local outDir = -G.driftDir
    local sc = clamp(scale or 1.0, 0.5, 1.5)
    local wL, yL, wR, yR = FX.tires(r, kx, ky, scale or 1.0)
    local dxTail = math.floor(outDir * 24 * sc)
    local dyTail = math.floor(14 * sc)
    local jitter = math.floor(math.sin(now * 40) * 1.5)
    for dx = 0, soft and -1 or 1 do
      gfx.line(wL + dx, yL, wL + dxTail + dx + jitter, yL + dyTail, C.shadow)
      gfx.line(wR + dx, yR, wR + dxTail + dx - jitter, yR + dyTail, C.shadow)
    end
    if blowsBubbles(r) then     -- Schaumbad: Blasen steigen hinter den Raedern auf
      for i = 0, 6 do
        local ph = (now * 1.7 + i * 0.143) % 1.0
        local bx = ((i % 2 == 0) and wL or wR) + outDir * (4 + ph * 34) * sc + math.sin(now * 7 + i * 2.1) * 4 * sc
        FX.bubble(bx, ((i % 2 == 0) and yL or yR) - (2 + ph * (26 + (i % 3) * 9)) * sc, (3 + (i * 5) % 4 + ph * 2) * sc)
      end
      return
    end
    for i = 0, 2 do
      local ph = (now * 7.5 + i * 0.33) % 1.0
      local sx = (i == 1 and wR or wL) + outDir * (6 + ph * 22) * sc
      local sy = (i == 1 and yR or yL) - (2 + ph * 14) * sc
      local pr = math.max(2, math.floor((5.5 - ph * 3.0) * sc))
      gfx.circle(math.floor(sx), math.floor(sy), pr, (ph < 0.45) and C.white or C.puff)
    end
  end

  --- Runder, zur Mitte hin dunklerer Bodenschatten aus ein paar halbdurchsichtigen Streifen.
  function FX.softShadow(cx, cy, rx, ry, alpha)
    for i = 1, 3 do
      local k = 1.0 - (i - 1) * 0.26                       -- drei Ellipsen ineinander
      local hh = math.max(1, math.floor(ry * k / 2.5))
      for s = -2, 2 do
        local w = math.floor(rx * k * math.sqrt(1.0 - (s / 2.6) * (s / 2.6)))
        gfx.rect_alpha(math.floor(cx - w), math.floor(cy + s * hh - hh * 0.5), w * 2, hh, C.padDark, math.floor(alpha * 0.45))
      end
    end
  end

  --- Farben der Driftfunken einer Stufe (0 bis 3) im gewaehlten Effekt-Skin: Funke, Kern
  function FX.sparkColors(tier, now)
    local fxId = (G.PROG and G.PROG.fxSkin) or 1
    local t = G.DRIFT_TIERS[tier]
    local sparkC = t and C[t.col] or C.padCyan
    local coreC  = (tier == 1) and C.amber or C.white
    if fxId == 2 then -- Sternenstaub
      sparkC = (math.floor(now * 14) % 2 == 0) and C.gold or C.purple
      coreC = C.white
    elseif fxId == 3 then -- Schneeflocken
      sparkC = (tier >= 2) and C.padCyan or C.white
      coreC = C.white
    elseif fxId == 4 then -- Regenbogen
      local rb = { C.red, C.orange, C.amber, C.green, C.padCyan, C.pink }
      sparkC = rb[(math.floor(now * 16) % #rb) + 1]
      coreC = rb[(math.floor(now * 16 + 3) % #rb) + 1]
    elseif fxId == 5 then -- Herz & Pfote
      sparkC = (math.floor(now * 12) % 2 == 0) and C.pink or C.amber
      coreC = C.white
    end
    return sparkC, coreC
  end

  function FX.drawDriftSparksAndBar(r, kx, ky, scale, now)
    local sc = clamp(scale or 1.0, 0.5, 1.5)
    if G.driftPopTimer > 0 then
      local u = 1.0 - (G.driftPopTimer / 0.26)
      local rPop = math.floor((14 + u * 26) * sc)
      local cy = math.floor(ky - 16 * sc)
      gfx.circle(math.floor(kx), cy, math.max(4, math.floor((14 - u * 10) * sc)), G.driftPopCol)
      for k = -2, 2 do
        local ang = k * 0.42
        local x1 = math.floor(kx + math.sin(ang) * rPop)
        local y1 = math.floor(cy - math.cos(ang) * rPop * 0.55)
        local x2 = math.floor(kx + math.sin(ang) * (rPop + 12 * sc))
        local y2 = math.floor(cy - math.cos(ang) * (rPop + 12 * sc) * 0.55)
        gfx.line(x1, y1, x2, y2, (k % 2 == 0) and C.white or G.driftPopCol)
      end
    end
    if not G.drifting or G.driftDir == 0 then return end

    local outDir = -G.driftDir
    local tier = G.driftTier(G.driftCharge)
    local sparkC, coreC = FX.sparkColors(tier, now)
    local lx, ly, rx, ry = FX.tires(r, kx, ky, scale or 1.0)
    local pulse  = math.floor(math.sin(now * 34) * 2)
    local rays   = not G.TRAIL.active()                -- sonst fliegen echte Funken (render/drift_fx.lua)

    for side = -1, rays and 1 or -2, 2 do
      local wx, yWheel = side < 0 and lx or rx, math.floor((side < 0 and ly or ry) - 2 * sc)
      local isOuter = (side == outDir)
      local glowR = math.max(3, math.floor(((isOuter and 5 or 4) + tier * 1.6) * sc)) + (pulse > 0 and 1 or 0)
      gfx.circle(wx, yWheel, glowR, sparkC)
      gfx.circle(wx, yWheel, math.max(2, math.floor(glowR * 0.55)), coreC)

      local nRays = (tier >= 2) and (tier + 2) or 3
      for j = 1, nRays do
        local ph = (now * (10 + j * 2.5) + j * 0.37 + (side > 0 and 0.5 or 0)) % 1.0
        local len = (10 + tier * 5 + ph * (12 + tier * 5)) * sc
        local spreadY = -((j - 1.4) * 5.5 + ph * 10.0) * sc
        local sx1 = wx + math.floor(outDir * ph * 6 * sc)
        local sy1 = yWheel + math.floor(spreadY * 0.25)
        local sx2 = wx + math.floor(outDir * len)
        local sy2 = yWheel + math.floor(spreadY)
        gfx.line(sx1, sy1, sx2, sy2, sparkC)
        gfx.circle(sx2, sy2, (tier >= 1 and isOuter) and 2 or 1, coreC)
      end
    end

    local bw = math.floor(48 * sc)
    local bx = math.floor(kx - bw * 0.5)
    local by = math.floor(ky + 5 * sc)
    gfx.rect_alpha(bx - 1, by - 1, bw + 2, 7, C.padDark, 190)
    local fillW = math.max(2, math.floor(bw * clamp(G.driftCharge / G.DRIFT_ULTRA, 0.04, 1.0)))
    gfx.rect(bx, by, fillW, 5, sparkC)
    for i = 1, 2 do   -- Marken fuer Mini- und Super-Turbo, ganz voll ist Miau-Max
      gfx.rect(bx + math.floor(bw * G.DRIFT_TIERS[i].at / G.DRIFT_ULTRA), by - 1, 1, 7, C.white)
    end
  end

  --- Dasselbe fuer einen Mitspieler im geteilten Bild: Sein Drift gilt fuer die Dauer des Zeichnens als der eigene.
  function FX.drawDriftOf(r, kx, ky, scale, now)
    local was = { G.drifting, G.driftDir, G.driftCharge, G.driftPopTimer, G.driftPopCol }
    local _, tier = G.driftTier(r.lastCharge or 0)
    G.drifting, G.driftDir, G.driftCharge = r.netDrift and r.padCharge ~= nil, r.padDir or 0, r.padCharge or 0
    -- Drift zu Ende und genug geladen: kurzer Blitz wie beim eigenen Kart
    if r.netDrift then r.lastCharge, r.popAt = r.padCharge, nil
    elseif r.lastCharge and not r.popAt then r.popAt = now end
    G.driftPopTimer = (tier and r.popAt) and math.max(0, r.popAt + 0.26 - now) or 0
    G.driftPopCol = tier and G.C[tier.col] or 0
    if r.popAt and now > r.popAt + 0.26 then r.lastCharge, r.popAt = nil, nil end
    FX.drawDriftSparksAndBar(r, kx, ky, scale, now)
    G.drifting, G.driftDir, G.driftCharge, G.driftPopTimer, G.driftPopCol = was[1], was[2], was[3], was[4], was[5]
  end

  function FX.drawStartRevEffects(r, kx, ky, scale, now)
    local sc = clamp(scale or 1.0, 0.5, 1.5)
    local revving = (G.state == "countdown" and G.startRevActive)
    local burnout = (G.state == "race" and (G.startBurnoutTimer or 0) > 0)
    local blowing = ((G.startBlowSmoke or 0) > 0)
    if not revving and not burnout and not blowing then return end

    local wL, yL, wR, yR = FX.tires(r, kx, ky, scale or 1.0)

    -- Bremsspuren / Burnout-Spuren hinter beiden Hinterreifen
    if burnout and not G.TRAIL.active() or revving and (G.startRpm or 0) > 0.68 then
      local tail = burnout and math.floor((24 + (G.startBurnoutTimer or 0) * 18) * sc) or math.floor(14 * sc)
      for dx = -1, 1 do
        gfx.line(wL + dx, yL, wL + dx - 3, yL + tail, C.shadow)
        gfx.line(wR + dx, yR, wR + dx + 3, yR + tail, C.shadow)
      end
    end

    -- Auspuff- & Reifenfunken beim Hochdrehen / Raketenstart
    if revving or burnout then
      local grade = revving and G.PHYS.startGrade()
      local inSweet, tooEarly = grade == "rocket", grade == "early"
      local spC = tooEarly and C.red or ((inSweet or burnout) and C.gold or C.orange)
      local nSp = (burnout or inSweet) and 4 or 3
      local exDef, nozzles = FX.getExhaustNozzles(r, kx, ky, scale or 1.0)
      for ni = 1, #nozzles do
        local ex = nozzles[ni].x
        local ey = nozzles[ni].y
        local sDir = (exDef.mode == "center_jet") and 0 or ((nozzles[ni].tx < 0) and -1 or 1)
        if exDef.mode == "center_jet" and (inSweet or burnout) then
          gfx.circle(ex, ey + math.floor(3 * sc), math.max(3, math.floor(5.5 * sc)), spC)
          gfx.circle(ex, ey + math.floor(2 * sc), math.max(2, math.floor(3.0 * sc)), C.white)
        end
        for j = 1, nSp do
          local ph = (now * (14 + j * 3) + j * 0.41 + ni * 0.33) % 1.0
          local len = (8 + ph * 18) * sc
          local spread = (exDef.mode == "center_jet") and (((j % 2 == 0) and 1 or -1) * (2 + ph * 10) * sc) or (sDir * (len * 0.65 + (j - 2) * 3))
          local sx2 = ex + math.floor(spread)
          local sy2 = ey + math.floor(((exDef.mode == "center_jet") and (4 + ph * 14) or (ph * 12 - 6)) * sc)
          gfx.line(ex, ey, sx2, sy2, (j % 2 == 0) and C.white or spC)
          if ph > 0.45 then gfx.circle(sx2, sy2, 2, spC) end
        end
      end
      if revving and (G.startRpm or 0) > 0.72 then
        for i = 0, 1 do
          local ph = (now * 8.5 + i * 0.5) % 1.0
          local px = (i == 0 and wL or wR) + math.floor((i == 0 and -1 or 1) * (4 + ph * 14) * sc)
          local py = (i == 0 and yL or yR) - math.floor((4 + ph * 16) * sc)
          gfx.circle(px, py, math.max(2, math.floor((5 - ph * 3) * sc)), tooEarly and C.silverDk or C.puff)
        end
      end
    end

    -- Motorplatzer: dichte Rauchwolke + PUFF!
    if blowing then
      local u = 1.0 - clamp((G.startBlowSmoke or 0) / 1.25, 0, 1)
      for i = 0, 4 do
        local ph = (u * 1.6 + i * 0.22) % 1.0
        local cx = math.floor(kx + math.sin(i * 2.1 + now * 6) * 20 * sc)
        local cy = math.floor(ky - (26 + ph * 42) * sc)
        local pr = math.max(4, math.floor((14 - ph * 8) * sc))
        gfx.circle(cx, cy, pr, (i % 2 == 0) and C.silverDk or C.puff)
      end
      if u < 0.72 then
        local pt = "PUFF!"
        local tw = G.KIT.pxWidth(pt, 2)
        G.KIT.px(math.floor(kx - tw * 0.5) + 1, math.floor(ky - 74 * sc - u * 18) + 1, pt, C.black, 2)
        G.KIT.px(math.floor(kx - tw * 0.5), math.floor(ky - 74 * sc - u * 18), pt, C.amber, 2)
      end
    end
  end

  -- Wohin die Flamme je Ansicht zeigt { x, y } (Bildschirm, y nach unten): von hinten auf uns zu, seitlich weg
  local FLAME_DIR = { rear = { 0, 1 }, soft = { -0.45, 0.85 }, turn = { -0.75, 0.62 }, drift = { -0.90, 0.42 }, side = { -1, 0.05 },
    mid1 = { -0.25, 0.94 }, mid2 = { -0.60, 0.75 } }

  --- Merkt sich, wie das Kart gerade gezeichnet wurde, damit Flammen und Rauch am Auspuff bleiben.
  --- lean = Scherung in Pixeln, roll = Drehung in Grad, wide = Breite (alles wie an r3d.sprite uebergeben).
  function FX.setKartPose(r, angKey, flip, lean, roll, wide)
    r.fxAng, r.fxFlip, r.fxLean, r.fxRoll, r.fxWide = angKey, flip, lean or 0, roll or 0, wide or 1
  end

  function FX.getKartExhaust(r, forceKartIdx)
    local kid = forceKartIdx or (G.getRacerKartId and G.getRacerKartId(r)) or G.selKart or 1
    return (G.KARTS[kid] or G.KARTS[1]).exhaust
  end

  --- Auspuffmuendungen auf dem Bildschirm: Liste aus { x, y, tx, ty } (tx, ty = Richtung der Flamme).
  --- Leer, wenn der Auspuff in dieser Ansicht verdeckt ist. Ohne r (Menue): Ansicht von hinten.
  function FX.getExhaustNozzles(r, sx, sy, sc, forceKartIdx)
    local ex = FX.getKartExhaust(r, forceKartIdx)
    local ang = r and r.fxAng or "rear"
    local pts, dir, list = ex[ang], FLAME_DIR[ang], {}
    if r and r.nozzles then return ex, r.nozzles end     -- 3D-Kart in der Garage, schon ausgerechnet
    if not pts then return ex, list end
    if r and r.mesh3d and G.K3D.shown(r) then            -- 3D-Kart (render/kart3d.lua): echte Lage der Rohre
      for i, p in ipairs(r.mesh3d.pipes) do
        local ok, x, y = r3d.project(p[1], p[2], p[3], false)
        if ok then list[#list + 1] = { x = math.floor(x), y = math.floor(y), tx = dir[1] * (r.fxFlip and -1 or 1), ty = dir[2] } end
      end
      return ex, list
    end
    local mir = ((r and r.fxFlip) and -1 or 1) * (r and r.fxWide or 1)
    local lean, roll = r and r.fxLean or 0, math.rad(r and r.fxRoll or 0)
    local cR, sR = math.cos(roll), math.sin(roll)
    for k = 1, #pts, 2 do
      local px, py = pts[k] * mir * sc + pts[k + 1] / 96 * lean, -pts[k + 1] * sc
      if roll ~= 0 then   -- gedreht wird um die Sprite-Mitte, 48 Pixel ueber dem Boden
        local qy = py + 48 * sc
        px, py = px * cR - qy * sR, px * sR + qy * cR - 48 * sc
      end
      local tx = dir[1] * (mir < 0 and -1 or 1)
      if tx == 0 and #pts > 2 then tx = pts[k] < 0 and -0.12 or 0.12 end
      list[#list + 1] = { x = math.floor(sx + px), y = math.floor(sy + py), tx = tx, ty = dir[2] }
    end
    return ex, list
  end

  --- Kleine Abgaswoelkchen: steigen auf und wehen vom Kart weg.
  function FX.drawKartExhaust(r, sx, sy, sc, now, puffCol, forceKartIdx)
    local ex, nozzles = FX.getExhaustNozzles(r, sx, sy, sc, forceKartIdx)
    local boost = r and (r.boostTimer or 0) > 0
    local pr = math.max(2, math.floor((boost and 4.2 or 3.0) * clamp(sc, 0.55, 1.35)))
    local jet = ex.mode == "center_jet" or ex.mode == "twin_jet"
    if (G.KARTS[forceKartIdx or 0] or {}).bubbles or (r and blowsBubbles(r)) then
      for ni, n in ipairs(nozzles) do
        local pf = (now * 1.6 + ni * 0.5) % 1.0
        FX.bubble(n.x + n.tx * pf * 12 * sc + math.sin(now * 6 + ni * 2) * 2, n.y - pf * 20 * sc, (2.2 + pf * 2.2) * clamp(sc, 0.5, 1.4))
      end
      return
    end
    for ni, n in ipairs(nozzles) do
      for i = 0, (#nozzles == 1) and 1 or 0 do
        local pf = (now * 11 + (ni - 1 + i) * 0.5) % 1.0
        local dy = jet and (n.ty * (2 + pf * 9)) or (ex.rise and -(2 + pf * 14) or -pf * 8)
        gfx.circle(math.floor(n.x + n.tx * pf * 9 * sc), math.floor(n.y + dy * sc),
                   math.max(2, math.floor(pr * (1.1 - pf * 0.4))), puffCol)
      end
    end
  end

  -- Aufbau der Flammen je Auspuffart: { Abstand, Radius, Farbe (1 aussen, 2 innen, 3 weiss), flackert }
  local FLAME = {
    center_jet = { { 2, 8.0, 1 }, { 8, 6.4, 1, true }, { 14, 4.2, 1, true }, { 4, 5.4, 2 }, { 10, 3.3, 2, true }, { 2, 3.2, 3 } },
    twin_jet   = { { 2, 5.2, 1 }, { 8, 3.8, 1, true }, { 4, 3.4, 2 }, { 2, 2.0, 3 } },
    single     = { { 3, 5.0, 1 }, { 7, 3.2, 2, true }, { 2, 1.8, 3 } },
    twin       = { { 3, 4.2, 1 }, { 5.5, 2.6, 2, true }, { 2, 1.4, 3 } },
  }

  --- Boost-Feuer: kommt in jeder Lage aus der Auspuffmuendung und zeigt vom Kart weg.
  function FX.drawBoostFlames(r, sx, sy, sc, now, forceFxId, forceKartIdx)
    local ex, nozzles = FX.getExhaustNozzles(r, sx, sy, sc, forceKartIdx)
    local fxId = forceFxId or (r and r.fx or 1)
    local cOut, cIn = C.orange, C.gold
    if fxId == 2 then cOut, cIn = C.purple, C.gold
    elseif fxId == 3 then cOut, cIn = C.padCyan, C.white
    elseif fxId == 4 then
      local rb = { C.red, C.amber, C.green, C.padCyan, C.pink }
      cOut = rb[(math.floor(now * 18) % #rb) + 1]
      cIn = rb[(math.floor(now * 18 + 2) % #rb) + 1]
    elseif fxId == 5 then cOut, cIn = C.pink, C.white end
    local cols = { cOut, cIn, C.white }

    for ni, n in ipairs(nozzles) do
      local flMul = 1.0 + math.sin(now * 52 + ni * 1.9) * 0.22 + math.sin(now * 31) * 0.12
      local tx, ty = n.tx, n.ty
      if ex.rise then tx, ty = n.tx * 0.3, -1 end      -- Ofenrohr des Schlittens: Funken steigen auf
      for _, f in ipairs(FLAME[ex.mode]) do
        local d = f[1] * sc * (f[4] and flMul or 1)
        gfx.circle(n.x + math.floor(tx * d), n.y + math.floor(ty * d), math.max(f[3] == 1 and 2 or 1, math.floor(f[2] * sc)), cols[f[3]])
      end
      if ex.mode == "center_jet" then                  -- Rakete: gluehende Funken im Strahl
        for si = 1, 3 do
          local ph = (now * 14 + si * 0.37) % 1.0
          local wob = math.sin(now * 24 + si * 2.2) * (2.5 + ph * 6.0) * sc
          local d = (6 + ph * 18) * sc
          gfx.circle(n.x + math.floor(tx * d - ty * wob), n.y + math.floor(ty * d + tx * wob), (ph < 0.5) and 2 or 1, (si == 2) and C.white or cIn)
        end
      end
    end
  end

  --- Zeichen fuer ein Kart mit Stern, das andere dreht: goldener Ring und, ausser beim eigenen Kart, ein Stern ueber dem Kopf.
  function FX.drawStarMark(r, sx, sy, sc, now, own)
    local cx, cy = math.floor(sx), math.floor(sy - 26 * sc)
    local sr = clamp(math.floor(38 * sc), 8, 46) + math.floor(math.sin(now * 12) * 2)
    FX.drawRing(cx, cy, sr, C.gold, 2)
    FX.drawRing(cx, cy, sr + 2, C.gold, 2)
    local spr = G.sprItems and G.sprItems.star
    if own or not spr or (r.emoteKind and (r.emoteUntil or 0) > now) then return end
    local k = clamp(sc * 0.60, 0.22, 0.80) * (1 + 0.10 * math.sin(now * 9))
    gfx.sprite_3d(spr, cx, math.floor(sy - 66 * sc), k, math.sin(now * 5) * 10, G.H, false)
  end

  function FX.drawKartExtras(r, sx, sy, sc, now, clipY)
    local limitY = clipY or G.H
    if sy > limitY + 12 then return end
    -- Super-Karton-Schild Blase (transparenter Ring statt gelbem Vollkreis)
    if (r.shieldTimer or 0) > 0 then
      local sr = clamp(math.floor(30 * sc), 10, 44)
      local cx, cy = math.floor(sx), math.floor(sy - 26 * sc)
      local ringCol = ((math.floor(now * 8) % 2) == 0) and C.amber or C.gold
      FX.drawRing(cx, cy, sr, ringCol, 2)
      FX.drawRing(cx, cy, math.max(6, sr - 3), C.white, 1)
    end
    -- Wandkollisions-Funken
    if (r.wallSparkTimer or 0) > 0 then
      local dir = -(r.wallSparkSide or 1)
      local lx, ly, rx, ry = FX.tires(r, sx, sy, sc)
      if (r.wallSparkSide or 1) > 0 then lx, ly = rx, ry end
      local wx, wy = lx, math.floor(ly - 10 * sc)
      for s = 0, 3 do
        local u = 1.0 - (r.wallSparkTimer / 0.28)
        local dx = math.floor(dir * (6 + u * 20 + s * 4) * sc)
        local dy = math.floor((-8 + s * 5) * sc)
        gfx.line(wx, wy, wx + dx, wy + dy, (s % 2 == 0) and C.amber or C.white)
      end
    end
    -- Auspuff-Boost-Flamme (kart-spezifisch inkl. Effekt-Skins!)
    if (r.boostTimer or 0) > 0 and r.speed > 120 then
      FX.drawBoostFlames(r, sx, sy, sc, now)
    end
    G.FUN.drawOverKart(r, sx, sy, sc, now)
    -- Schwebendes Emoji-Reaktions-Icon ueber dem Fahrer
    if r.emoteKind and (r.emoteUntil or 0) > now and G.sprEmotes and G.sprEmotes[r.emoteKind] then
      local es = clamp(sc * 0.56, 0.20, 0.95)
      local bobY = math.sin(now * 10.0) * 3.0 * sc
      gfx.sprite_3d(G.sprEmotes[r.emoteKind], math.floor(sx), math.floor(sy - 62 * sc + bobY), es, 0, G.H, false)
    end
  end

  function FX.drawHornWaves3D(camPy)
    local pY = camPy or G.cam3dY or 0
    for _, hw in ipairs(G.hornWaves) do
      local hx, hy, hz = G.evalTrack3D(hw.z, hw.x, hw.route)
      local dx, dz = hx - G.cam3dX, hz - G.cam3dZ
      if (dx * dx + dz * dz) < 4900 and math.abs(hy - pY) < 12.0 then
        local vis, sx, sy, sc = r3d.project(hx, hy + 0.6, hz, true)
        if vis and sc > 4 then
          local u = 1.0 - (hw.life / (hw.maxLife or 0.45))
          local rad = clamp(math.floor((1.6 + u * 2.4) * sc), 6, 46)
          FX.drawRing(math.floor(sx), math.floor(sy - math.floor(rad * 0.4)), rad, hw.col or C.gold, 2)
          FX.drawRing(math.floor(sx), math.floor(sy - math.floor(rad * 0.4)), math.max(3, math.floor(rad * 0.68)), C.amber, 1)
        end
      end
    end
  end

  function FX.drawCatGlider(sx, sy, sc, now, steerVis, isPlayer, forceGliderIdx, drawWind)
    local gs = forceGliderIdx or ((isPlayer and G.PROG and G.PROG.gliderSkin) or 1)
    local bob = math.sin(now * 6.5) * 2.2 * sc
    local cx = math.floor(sx + (steerVis or 0) * 5 * sc)
    local cy = math.floor(sy - math.floor(66 * sc) + bob)
    local strutCol = (gs == 5) and C.gold or C.silver
    local gSpr = G.ensureGliderSprite and G.ensureGliderSprite(gs) or nil
    gfx.line(cx - math.floor(18 * sc), cy - math.floor(12 * sc), math.floor(sx - 11 * sc), math.floor(sy - 36 * sc), strutCol)
    gfx.line(cx + math.floor(18 * sc), cy - math.floor(12 * sc), math.floor(sx + 11 * sc), math.floor(sy - 36 * sc), strutCol)
    if gSpr then
      local lean = (steerVis or 0) * 2.5 + math.sin(now * 5.0) * 1.4
      gfx.sprite_3d(gSpr, cx, cy, sc * 0.96, lean, G.H, false)
    else
      local w = math.max(20, math.floor(44 * sc))
      local h = math.max(7, math.floor(14 * sc))
      gfx.rect_outline(cx - w, cy - h, w * 2, h, C.pink, C.amber)
    end
    if isPlayer and (drawWind ~= false) then
      local wp = math.floor(now * 32) % 20
      for i = 0, 2 do
        local yL = 70 + i * 54 + wp
        gfx.line(18, yL, 48, yL + 10, C.white)
        gfx.line(G.W - 18, yL, G.W - 48, yL + 10, C.white)
      end
    end
  end

  function FX.drawDynObstacle3D(ob, sx, sy, sc, now, revBlink)
    local bx, by = math.floor(sx), math.floor(sy)
    local k = ob.kind
    if k == "mower" then
      local w = math.max(8, math.floor(0.75 * sc))
      local h = math.max(5, math.floor(0.45 * sc))
      gfx.rect_outline(bx - w, by - h, w * 2, h, C.greenDk, C.padDark)
      gfx.rect(bx - math.floor(w * 0.7), by - h - math.max(2, math.floor(h * 0.35)), math.floor(w * 1.4), math.max(2, math.floor(h * 0.35)), C.green)
      gfx.circle(bx, by - h, math.max(2, math.floor(3 * sc * 0.14)), (math.floor(now * 6) % 2 == 0) and C.green or C.amber)
    elseif k == "ball" then
      local r = clamp(math.floor(0.42 * sc), 4, 24)
      gfx.circle(bx, by - r, r, C.white)
      gfx.circle(bx - math.floor(r * 0.35), by - math.floor(r * 1.2), math.max(2, math.floor(r * 0.35)), C.padDark)
      gfx.circle(bx + math.floor(r * 0.35), by - math.floor(r * 0.75), math.max(2, math.floor(r * 0.30)), C.padDark)
    elseif k == "sandball" then
      local r = clamp(math.floor(0.50 * sc), 4, 28)
      local bounce = math.abs(math.sin(now * 4.5)) * math.floor(r * 0.5)
      gfx.circle(bx, by - r - bounce, r, C.amber)
      gfx.rect(bx - math.floor(r * 0.7), by - r - bounce - 2, math.floor(r * 1.4), 4, C.red)
      gfx.circle(bx, by - r - bounce, math.max(2, math.floor(r * 0.35)), C.white)
    elseif k == "beetle" then
      local r = clamp(math.floor(0.40 * sc), 4, 22)
      gfx.circle(bx, by - math.floor(r * 0.8), r, C.red)
      gfx.circle(bx - math.floor(r * 0.35), by - r, math.max(1, math.floor(r * 0.25)), C.padDark)
      gfx.circle(bx + math.floor(r * 0.35), by - r, math.max(1, math.floor(r * 0.25)), C.padDark)
    elseif k == "ducks" then
      local r = clamp(math.floor(0.32 * sc), 3, 18)
      local dir = (math.cos(now * ob.spd + ob.phase) >= 0) and 1 or -1
      gfx.circle(bx, by - r, r, C.white)
      gfx.circle(bx + dir * math.floor(r * 0.8), by - math.floor(r * 1.4), math.max(2, math.floor(r * 0.45)), C.orange)
      for d = 1, 2 do
        local kx = bx - dir * d * math.floor(r * 1.8)
        local kr = math.max(2, math.floor(r * 0.62))
        gfx.circle(kx, by - kr - math.abs(math.floor(math.sin(now * 12 + d) * 2)), kr, C.gold)
      end
    elseif k == "garageCar" then
      local w = math.max(12, math.floor(1.05 * sc))
      local h = math.max(8, math.floor(0.70 * sc))
      gfx.rect_outline(bx - w, by - h, w * 2, h, C.blue, C.padDark)
      gfx.rect(bx - math.floor(w * 0.72), by - h - math.max(4, math.floor(h * 0.45)), math.floor(w * 1.44), math.max(4, math.floor(h * 0.45)), C.silver)
      if revBlink and (math.floor(now * 8) % 2 == 0) then
        gfx.circle(bx - math.floor(w * 0.4), by - math.floor(h * 0.35), math.max(2, math.floor(w * 0.16)), C.white)
        gfx.circle(bx + math.floor(w * 0.4), by - math.floor(h * 0.35), math.max(2, math.floor(w * 0.16)), C.white)
      end
    else
      local w = math.max(10, math.floor(0.85 * sc))
      local h = math.max(8, math.floor(0.65 * sc))
      gfx.rect_outline(bx - w, by - h, w * 2, h, C.amber, C.padDark)
    end
  end

  local function drawKartWithEffects(r, kx, ky, scale, lean, clipY, now)
    local slideX = (r.isPlayer and G.driftAnim > 0.01) and (G.driftDir * 7.5 * G.driftAnim * scale + (G.drifting and math.sin(now * 46) * 1.4 or 0)) or 0
    local drawX = kx + slideX
    local sw = math.floor(42 * scale)
    local sh = math.floor(7 * scale)
    if sw > 10 and sh > 2 and ky - 2 < clipY then
      gfx.rect(math.floor(drawX - sw), math.floor(ky - sh), sw * 2, sh, C.shadow)
    end

    local sq = r.squashY or 0
    local revVibX = (r.isPlayer and G.state == "countdown" and G.startRevActive) and (math.sin(now * 86) * 1.6 * scale) or 0
    local revVibY = (r.isPlayer and G.state == "countdown" and G.startRevActive) and (math.sin(now * 98) * 1.4 * scale) or 0
    drawX = drawX + revVibX
    local bounce = ((r.speed > 40) and math.sin(now * 26 + r.drv * 1.7) * 1.1 or 0) + revVibY
    local trickPop = (r.isPlayer and G.trickTimer > 0) and (-math.sin((G.trickTimer / 0.55) * math.pi) * 16) or 0
    local yDraw = ky + bounce + sq * 12 * scale + trickPop

    local bTint = (G.trackIdx == 2) and C.t2Pad or ((G.trackIdx == 3) and C.t3Pad or ((G.trackIdx == 4) and C.t4Pad or C.padCyan))
    if r.starTimer > 0 then
      local pulse = math.floor(math.sin(now * 18) * 3)
      gfx.circle(drawX, yDraw - math.floor(32 * scale), math.max(10, math.floor(46 * scale)) + pulse, (math.floor(now * 12) % 2 == 0) and C.gold or C.amber)
    elseif r.boostTimer > 0 then
      gfx.circle(drawX, yDraw - math.floor(12 * scale), math.max(6, math.floor(26 * scale)), bTint)
    elseif r.blinkTimer > 0 and (math.floor(now * 14) % 2) == 0 then
      gfx.circle(drawX, yDraw - math.floor(26 * scale), math.max(8, math.floor(38 * scale)), C.white)
    end

    local angKey, flip, drvLeanExtra, wide = G.ANIM.angle(r, now, nil)
    local revTilt = (r.isPlayer and G.state == "countdown" and G.startRevActive) and (math.sin(now * 68) * (2.2 + (G.startRpm or 0) * 2.4)) or 0
    local effLean = lean + revTilt + (r.isPlayer and (G.driftDir * 4.0 * G.driftAnim) or 0)
    if r.isPlayer and G.trickTimer > 0 then
      effLean = effLean + math.sin((G.trickTimer / 0.55) * math.pi * 2.0) * 14.0
    end
    FX.setKartPose(r, angKey, flip, effLean, 0, wide)
    if r.isPlayer and r.speed > 180 and yDraw < clipY then
      local puffCol = (r.boostTimer > 0) and bTint or C.puff
      FX.drawKartExhaust(r, drawX, yDraw, scale, now, puffCol)
    end
    if r.isPlayer and yDraw < clipY then
      FX.drawDriftSkidMarks(r, drawX, yDraw, scale, now)
      FX.drawStartRevEffects(r, drawX, yDraw, scale, now)
    end

    local effSc = scale * (1.0 - sq * 0.25)
    G.drawModularKart2D(r.kartSlot or 1, r.drv, drawX, yDraw, effSc, effLean, clipY, angKey, flip, drvLeanExtra, r, wide)
    FX.drawKartExtras(r, drawX, yDraw, scale, now, clipY)
    if r.starTimer > 0 and yDraw < clipY then FX.drawStarMark(r, drawX, yDraw, scale, now, r.isPlayer) end
    G.REPAIR.over2D(r, drawX, yDraw, scale, clipY, now)
    if r.isPlayer and yDraw < clipY then
      FX.drawDriftSparksAndBar(r, drawX, yDraw, scale, now)
    end
  end

  function R2D.drawWorld2DForRacer(focusRacer, isSplit, slotNum)
    local pl = focusRacer or G.MP.localPlayer()
    local isLocalFocus = (pl == G.MP.localPlayer())
    local segs = G.segs
    local camBack = G.CAM_BACK
    local camH = G.CAM_H
    local camX = pl.x * 0.86
    if G.state == "intro" then
      local u = clamp((G.introTimer or 0) / math.max(0.5, G.introDur or 3.0), 0.0, 1.0)
      local s = u * u * (3.0 - 2.0 * u)
      camBack = 1350 + (G.CAM_BACK - 1350) * s
      camH = 520 + (G.CAM_H - 520) * s
      camX = pl.x * 0.86 + math.sin((1.0 - s) * math.pi) * 0.72
    end
    local camZ = (pl.z - camBack + G.TRACK_LEN) % G.TRACK_LEN
    local baseFloat = camZ / G.SEG_LEN
    local baseIdx = (math.floor(baseFloat) % G.NUM_SEGS) + 1
    local frac = baseFloat - math.floor(baseFloat)
    local nextIdx = (baseIdx % G.NUM_SEGS) + 1
    local camRoadY = segs[baseIdx].y + (segs[nextIdx].y - segs[baseIdx].y) * frac
    local camY = camRoadY + camH

    local horizonY = 120
    local now = game.time()
    if G.sprBg[G.trackIdx] then
      gfx.bg_scroll(G.sprBg[G.trackIdx], 0, math.floor(G.skyScroll), horizonY)
    else
      gfx.gradient(28, 108, 224, 186, 232, 255, 0, horizonY + 2)
    end

    if G.trackIdx == 4 then
      for s = 0, 1 do
        local ph = (now * 0.55 + s * 0.48) % 1.0
        if ph < 0.36 then
          local u = ph / 0.36
          local hx = 140 + s * 290 + u * 165
          local hy = 12 + s * 14 + u * 44
          gfx.line(hx - 24, hy - 8, hx, hy, C.gold)
          gfx.circle(hx, hy, 2, C.white)
        end
      end
    end

    local segByIdx = {}
    for ri = 1, #G.racers do
      local r = G.racers[ri]
      local dCam = (r.z - camZ + G.TRACK_LEN) % G.TRACK_LEN
      r._dCam = dCam
      if dCam >= 40 and dCam < G.DRAW_DIST * G.SEG_LEN then
        local segN = clamp(math.floor((dCam / G.SEG_LEN) + frac) + 1, 1, G.DRAW_DIST)
        local list = segByIdx[segN]
        if not list then segByIdx[segN] = { ri } else list[#list + 1] = ri end
      end
    end
    local hasTraps = (#G.traps > 0)
    local hasYarns = (#G.yarns > 0)
    local hasHorns = (#G.hornWaves > 0)

    local tGrassA, tGrassB, tCurbA, tCurbB, tRoadA, tRoadB, tLine, tPad
    local tPuddle = (G.trackIdx == 3) and C.milkPud or C.puddle
    if G.trackIdx == 2 then
      tGrassA, tGrassB, tCurbA, tCurbB = C.t2GrassA, C.t2GrassB, C.t2CurbA, C.t2CurbB
      tRoadA,  tRoadB,  tLine,  tPad    = C.t2RoadA,  C.t2RoadB,  C.t2Line,  C.t2Pad
    elseif G.trackIdx == 3 then
      tGrassA, tGrassB, tCurbA, tCurbB = C.t3GrassA, C.t3GrassB, C.t3CurbA, C.t3CurbB
      tRoadA,  tRoadB,  tLine,  tPad    = C.t3RoadA,  C.t3RoadB,  C.t3Line,  C.t3Pad
    elseif G.trackIdx == 4 then
      tGrassA, tGrassB, tCurbA, tCurbB = C.t4GrassA, C.t4GrassB, C.t4CurbA, C.t4CurbB
      tRoadA,  tRoadB,  tLine,  tPad    = C.t4RoadA,  C.t4RoadB,  C.t4Line,  C.t4Pad
    else
      tGrassA, tGrassB, tCurbA, tCurbB = C.t1GrassA, C.t1GrassB, C.t1CurbA, C.t1CurbB
      tRoadA,  tRoadB,  tLine,  tPad    = C.t1RoadA,  C.t1RoadB,  C.t1Line,  C.t1Pad
    end

    tPad = G.SIGNS.padColor(tPad)

    local dx = -segs[baseIdx].curve * frac
    local xOffset = -(dx * frac)
    local scaleBot = (G.H - horizonY) / G.CAM_H
    local prevSX = G.W * 0.5 - camX * G.ROAD_HALF_W * scaleBot
    local prevSY = G.H + 20
    local prevRW = G.ROAD_HALF_W * scaleBot
    local clipY = G.H
    local proj = {}
    local CL = G.CLASSIC
    local classic = CL.def ~= nil
    G.SIGNS.begin2D()

    for n = 1, G.DRAW_DIST do
      local sIdx = ((baseIdx + n - 1) % G.NUM_SEGS) + 1
      local sg = segs[sIdx]
      local relZ = (n - frac) * G.SEG_LEN
      if relZ < 65 then relZ = 65 end
      local scale = G.FOV / relZ
      local wx = xOffset - camX * G.ROAD_HALF_W
      local sy = horizonY + (camY - sg.y) * scale
      local sx = G.W * 0.5 + wx * scale
      local rw = math.max(3, G.ROAD_HALF_W * scale)

      xOffset = xOffset + dx
      dx = dx + sg.curve * 0.85

      local segClip = clipY
      if sy < clipY and n > 1 then
        local yTop = math.max(horizonY, math.floor(sy))
        local yBot = clipY
        local xFar, rwFar = sx, rw
        local xNear, rwNear = prevSX, prevRW
        if prevSY > yBot and (prevSY - sy) > 0.5 then
          local u = (yBot - sy) / (prevSY - sy)
          xNear = sx + (prevSX - sx) * u
          rwNear = rw + (prevRW - rw) * u
        end

        local alt = (math.floor((sIdx - 1) / 3) % 2 == 0)
        local grassC = alt and tGrassA or tGrassB
        local curbC  = alt and tCurbA  or tCurbB
        local roadC  = alt and tRoadA  or tRoadB
        if classic then roadC = CL.roadCol(sIdx, roadC, alt) end
        local lineC  = (math.floor((sIdx - 1) / 2) % 2 == 0) and tLine or 0
        local padC   = sg.jumpRamp and G.SIGNS.padColor(C.rampGold) or (sg.boost and tPad or 0)
        local padLn  = sg.jumpRamp and sg.rampLane or sg.boostLane
        local pudC   = sg.puddle and tPuddle or 0
        local check  = (sIdx <= 3)

        gfx.road_seg(yTop, yBot, xFar, rwFar, xNear, rwNear, grassC, curbC, roadC, lineC, padC, padLn, pudC, sg.puddleLane, check)
        if classic then CL.paintSeg(sIdx, yTop, yBot, xFar, rwFar, xNear, rwNear) end
        clipY = yTop
      end

      proj[n] = { idx = sIdx, sx = sx, sy = sy, rw = rw, scale = scale, clipY = segClip, wx = wx, ry = sg.y }
      prevSX, prevSY, prevRW = sx, sy, rw
    end

    if clipY > horizonY then
      gfx.rect(0, horizonY, G.W, clipY - horizonY, tGrassB)
    end

    local PROP_SPR = {
      [1] = G.sprTree, [2] = G.sprTires, [3] = G.sprFlag, [4] = G.sprBush,
      [5] = G.sprGnome, [6] = G.sprSun, [7] = G.sprCan, [8] = G.sprBird,
      [9] = G.sprCatTree, [10] = G.sprBasket, [11] = G.sprBlocks, [12] = G.sprRoboVac,
      [13] = G.sprLantern, [14] = G.sprOwl, [15] = G.sprStarLamp, [16] = G.sprTrophy,
      [17] = G.sprVinyl, [18] = G.sprRedSofa,
      [19] = G.sprSpeaker, [20] = G.sprTable,
    }
    local PROP_MULT = { 1.65, 0.85, 1.35, 1.05, 1.22, 1.30, 1.05, 1.35, 1.48, 1.08, 1.15, 0.85, 1.38, 1.30, 1.34, 1.28, 1.26, 1.40, 1.55, 1.38 }
    local PROP_OFF  = { 1.48, 1.24, 1.28, 1.42, 1.34, 1.42, 1.26, 1.46, 1.44, 1.30, 1.32, 1.28, 1.32, 1.38, 1.40, 1.36, 1.32, 1.46, 1.36, 1.44 }

    local lastPlX, lastPlY = G.W * 0.5, 250

    for n = G.DRAW_DIST, 1, -1 do
      local p = proj[n]
      local sIdx = p.idx
      local sg = segs[sIdx]

      if sIdx == 2 and p.sy > horizonY + 4 and p.sy < G.H + 30 then
        local archH = math.max(16, math.floor(134 * p.scale))
        local yTop = math.floor(p.sy - archH)
        local lx = math.floor(p.sx - p.rw * 1.12)
        local rx = math.floor(p.sx + p.rw * 1.12)
        local postC = (G.trackIdx == 2) and C.woodArch or ((G.trackIdx == 4) and C.gold or C.pole)
        local banC  = (G.trackIdx == 2) and C.woodArch or ((G.trackIdx == 3) and C.t3Arch or ((G.trackIdx == 4) and C.t4Arch or C.orange))
        local rimC  = (G.trackIdx == 1) and C.white or C.amber
        gfx.rect(lx - 2, yTop, 5, archH, postC)
        gfx.rect(rx - 2, yTop, 5, archH, postC)
        local bh = math.max(6, math.floor(archH * 0.26))
        gfx.rect_outline(lx, yTop, rx - lx, bh, banC, rimC)
        local eh = math.max(4, math.floor(bh * 0.65))
        gfx.rect_outline(lx + 4, yTop - eh, eh + 2, eh, banC, rimC)
        gfx.rect_outline(rx - 6 - eh, yTop - eh, eh + 2, eh, banC, rimC)
        if p.rw > 45 then
          local txt = G.TRACKS[G.trackIdx].gantry
          local tw = G.KIT.pxWidth(txt, 1)
          G.KIT.px(math.floor(p.sx - tw * 0.5), yTop + math.floor(bh * 0.28), txt, C.white, 1)
        end
      end

      if n <= 30 then
        if sg.propL > 0 and not (classic and CL.hidesProp(sIdx, -1)) then
          local sp = PROP_SPR[sg.propL]
          if sp then
            gfx.sprite_3d(sp, p.sx - p.rw * PROP_OFF[sg.propL], p.sy, clamp(p.scale * PROP_MULT[sg.propL], 0.06, 2.2), 0, p.clipY, false)
          end
        end
        if sg.propR > 0 and not (classic and CL.hidesProp(sIdx, 1)) then
          local sp = PROP_SPR[sg.propR]
          if sp then
            local flp = (sg.propR ~= 2 and sg.propR ~= 16 and sg.propR ~= 18 and sg.propR ~= 20)
            gfx.sprite_3d(sp, p.sx + p.rw * PROP_OFF[sg.propR], p.sy, clamp(p.scale * PROP_MULT[sg.propR], 0.06, 2.2), 0, p.clipY, flp)
          end
        end
      end

      if sg.hasBoxes and G.sprBox then
        local bob = math.sin(now * 5.0 + n) * 3.0 * p.scale
        local bSc = clamp(p.scale * 0.90, 0.07, 1.4)
        for slot = 1, 3 do
          if (G.boxRespawn[sIdx * 10 + slot] or 0) <= now then
            G.SIGNS.ground2D("good", p, G.LANES[slot], 38)
            gfx.sprite_3d(G.sprBox, p.sx + G.LANES[slot] * p.rw, p.sy - 6 * p.scale + bob, bSc, 0, p.clipY, false)
          end
        end
      end

      if classic then CL.signsAt(sIdx, p, now) CL.drawAt(sIdx, p, n, now) end

      if hasTraps then
        for _, tr in ipairs(G.traps) do
          local tIdx = (math.floor(tr.z / G.SEG_LEN) % G.NUM_SEGS) + 1
          if tIdx == sIdx then
            if tr.kind ~= "fake_box" or n <= G.SIGNS.LURE_SEGS then G.SIGNS.ground2D("bad", p, tr.x, 36, 44) end
            if tr.kind == "bricks" then
              local bw = math.max(3, math.floor(14 * p.scale))
              local bh = math.max(2, math.floor(9 * p.scale))
              local tx = p.sx + tr.x * p.rw
              gfx.rect(tx - bw * 1.4, p.sy - bh, bw, bh, C.red)
              gfx.rect(tx - bw * 0.2, p.sy - bh, bw, bh, C.gold)
              gfx.rect(tx + bw * 0.6, p.sy - bh * 1.2, bw, bh, C.blue)
            elseif tr.kind == "fake_box" then
              local bw = math.max(6, math.floor(28 * p.scale))
              local blink = (math.floor(now * 8) % 2 == 0)
              gfx.rect_outline(math.floor(p.sx + tr.x * p.rw - bw * 0.5), math.floor(p.sy - bw), bw, bw, blink and C.red or C.orange, C.gold)
            elseif tr.kind == "ice_patch" then
              local rw = math.max(6, math.floor(32 * p.scale))
              gfx.rect_alpha(math.floor(p.sx + tr.x * p.rw - rw), math.floor(p.sy - 4), rw * 2, 8, C.padCyan, 175)
            else
              local rad = math.max(2, math.floor(14 * p.scale))
              gfx.circle(p.sx + tr.x * p.rw, p.sy - rad, rad, C.kibble)
              gfx.circle(p.sx + tr.x * p.rw, p.sy - rad, math.max(1, math.floor(rad * 0.5)), C.amber)
            end
          end
        end
      end

      G.SHOT.draw2D(sIdx, p)
      if hasYarns then
        for _, y in ipairs(G.yarns) do
          local yIdx = (math.floor(y.z / G.SEG_LEN) % G.NUM_SEGS) + 1
          if yIdx == sIdx then
            if y.kind == "soccer" then
              local rad = math.max(3, math.floor(22 * p.scale))
              local bnc = math.abs(math.sin(now * 10.0)) * 18 * p.scale
              local cx = p.sx + y.x * p.rw
              local cy = p.sy - rad - bnc
              gfx.circle(cx, cy, rad, C.white)
              gfx.circle(cx, cy, math.max(1, math.floor(rad * 0.45)), C.black)
            elseif y.kind == "snowball" then
              local rad = math.max(3, math.floor(21 * p.scale))
              local cx = p.sx + y.x * p.rw
              local cy = p.sy - rad - 3 * p.scale
              gfx.circle(cx, cy, rad, C.padCyan)
              gfx.circle(cx, cy, math.max(1, math.floor(rad * 0.72)), C.white)
            else
              local rad = math.max(3, math.floor(20 * p.scale))
              local cx = p.sx + y.x * p.rw
              local cy = p.sy - rad - 3 * p.scale
              gfx.circle(cx, cy, rad, C.pink)
              gfx.circle(cx, cy, math.max(1, math.floor(rad * 0.5)), C.white)
            end
          end
        end
      end

      G.REPAIR.segment2D(sIdx, p)
      if hasHorns then
        for _, hw in ipairs(G.hornWaves) do
          local hIdx = (math.floor(hw.z / G.SEG_LEN) % G.NUM_SEGS) + 1
          if hIdx == sIdx then
            local u = 1.0 - (hw.life / (hw.maxLife or 0.45))
            local rad = math.max(6, math.floor((22 + u * 65) * p.scale))
            gfx.circle(math.floor(p.sx + hw.x * p.rw), math.floor(p.sy - rad * 0.4), rad, hw.col or C.gold)
          end
        end
      end

      local rList = segByIdx[n]
      if rList then
        if #rList > 1 then
          table.sort(rList, function(ia, ib)
            local da, db = G.racers[ia]._dCam, G.racers[ib]._dCam
            if da ~= db then return da > db end
            return ia < ib
          end)
        end
        for k = 1, #rList do
          local r = G.racers[rList[k]]
          local dCam = r._dCam
          local fSeg = (dCam / G.SEG_LEN) + frac
          local nLo = math.floor(fSeg)
          local t = fSeg - nLo
          local nHi = math.min(G.DRAW_DIST, nLo + 1)
          local pHi = proj[nHi]
          local wx, ry, rClip
          if nLo >= G.DRAW_DIST then
            local pLast = proj[G.DRAW_DIST]
            wx, ry, rClip = pLast.wx, pLast.ry, pLast.clipY
          elseif nLo >= 1 and proj[nLo] then
            local pLo = proj[nLo]
            wx = pLo.wx + (pHi.wx - pLo.wx) * t
            ry = pLo.ry + (pHi.ry - pLo.ry) * t
            rClip = pHi.clipY
          else
            local p1 = proj[1]
            local wx0 = -camX * G.ROAD_HALF_W
            local z1 = math.max(1, (1 - frac) * G.SEG_LEN)
            local u = clamp(dCam / z1, 0, 1)
            wx = wx0 + (p1.wx - wx0) * u
            ry = camRoadY + (p1.ry - camRoadY) * u
            rClip = G.H
          end
          local rScale = G.FOV / math.max(65, dCam)
          local rSx = G.W * 0.5 + wx * rScale
          local rSy = horizonY + (camY - ry) * rScale
          local rRw = G.ROAD_HALF_W * rScale
          local kSc = clamp(rScale * G.KART_SCALE, 0.07, 1.8)
          local kx = rSx + r.x * rRw
          if r.isPlayer then
            local yPl = rSy - math.floor(G.hopZ * 0.18)
            local lean = r.steerVis * 2.0 + (G.drifting and G.driftDir * 3.0 or 0)
            lastPlX, lastPlY = kx, yPl
            drawKartWithEffects(r, kx, yPl, kSc, lean, G.H, now)
          else
            local lean = r.steerVis * 1.8 * kSc
            drawKartWithEffects(r, kx, rSy + 2 * rScale, kSc, lean, rClip, now)
          end
        end
      end
    end

    G.SIGNS.badges2D()
    if classic then CL.drawOver(pl, lastPlX, horizonY, now) end

    if isSplit then
      G.UI.drawSplitHud(pl, slotNum or 1, now, isLocalFocus)
    elseif G.state == "intro" then
      G.OVERLAY.intro(now)
    else
      G.UI.drawRaceHudOverlay(pl, now, lastPlX, lastPlY)
    end
  end

  function R2D.drawWorld()
    R2D.drawWorld2DForRacer(G.MP.localPlayer(), false, G.MP.localSlot())
  end
end
