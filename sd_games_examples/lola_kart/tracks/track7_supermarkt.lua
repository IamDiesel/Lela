return function(G)
  local C, R3H = G.C, G.R3H

  -- Rundenevents (schalten mit der Runde des Fuehrenden, siehe core/routes.lua):
  --   Mitte des Rennens: Kasse 3 macht auf (leichte Abkuerzung links der Kassen)
  --   Letzte Runde: Ladenschluss. Das Licht geht aus, herrenlose Einkaufswagen rollen durch die Gaenge.
  local K7 = {}
  G.K7 = K7

  local function lateCart(seg, amp, spd, phase)
    return { kind = "smCart", seg = seg, z = (seg - 0.5) * G.SEG_LEN, amp = amp, spd = spd, phase = phase, low = false,
             hitTxt = "Wer raeumt denn die Wagen weg?!", okTxt = "Wagen ausgewichen, Feierabend!", alertedLap = 0 }
  end

  --- Je Physikschritt: Rundenwechsel und Ansagen.
  function K7.update(_, now)
    if not (G.segs and K7.kasse3) then return end
    local lap = G.ROUTES.raceLap()
    if lap ~= K7.lap then
      K7.lap = lap
      local stage, short = G.lapStage(lap)
      if (stage == 2 or short) and not K7.kasse3.open then
        K7.kasse3.open = true
        K7.say, K7.sayAt = "Ding dong! Kasse 3 oeffnet fuer Sie!", now + 1.9
      end
      if stage == 3 and not K7.closing then
        K7.closing, K7.closingAt = true, now
        for _, c in ipairs({ lateCart(84, 0.62, 1.3, 1.0), lateCart(162, 0.66, 1.1, 2.6), lateCart(186, 0.60, 1.4, 0.2) }) do
          G.dynObs[#G.dynObs + 1] = c
        end
        K7.say, K7.sayAt = short and "Ladenschluss! Kasse 3 bleibt offen!" or "Ladenschluss! Licht aus, Wagen rollen!", now + 2.0
      end
    end
    if K7.sayAt and now >= K7.sayAt then
      sfx.play("lap")
      G.showBubble(K7.say, 2.4, C.gold)
      K7.say, K7.sayAt = nil, nil
    end
  end

  --- Ladenschluss: das Hallenlicht wird abgedreht (mit etwas Flackern beim Ausschalten).
  -- Liefert Dunkelheit und Staerke der Scheinwerfer, je 0..1. Die gehen an, sobald das Licht endgueltig aus ist.
  function K7.darkness(now)
    if not K7.closing then return 0, 0 end
    local t = now - K7.closingAt
    if t < 1.6 and math.floor(t * 9) % 2 == 0 then return 0, 0 end
    return 1, G.clamp((t - 1.6) / 0.3, 0, 1)
  end

  --- Dunkles Bild, wo die App kein Licht rechnet (Tab5, "Himmel und Wetter" auf Aus)
  function K7.drawDecorScreen(now)
    if G.ATMO.hallDark or K7.darkness(now) <= 0 then return end
    gfx.rect_alpha(0, 0, G.W or 640, G.H or 332, gfx.rgb(10, 16, 52), 96)
  end

  function G.buildSupermarkt3D()
    G.use3d = true
    G.roadTop = 0.45
    G.SEG_LEN = 480
    G.NUM_SEGS = 480
    G.TRACK_LEN = G.NUM_SEGS * G.SEG_LEN
    K7.lap, K7.closing, K7.say, K7.sayAt = nil, false, nil, nil
    G.ATMO.setHall(K7.darkness)
    G.boxSegs = { 18, 62, 108, 156, 204, 252, 304, 348, 398, 444 }
    if r3d.set_res then r3d.set_res(G.res3dMode) end
    r3d.clear()
    G.M3.applySun(G.TRACKS[G.trackIdx])
    R3H.initTextures("supermarkt")
    local TEX = R3H.TEX
    R3H.props = {}
    if r3d.set_sky_pano then
      r3d.set_sky_pano(nil)
    end
    local CEIL = 64.0

    local function wrapAngle(a)
      while a > math.pi do a = a - 2 * math.pi end
      while a < -math.pi do a = a + 2 * math.pi end
      return a
    end

    local function catmull(p0, p1, p2, p3, t)
      local t2, t3 = t * t, t * t * t
      local function cr(a, b, c, d)
        return 0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3)
      end
      return cr(p0[1], p1[1], p2[1], p3[1]), cr(p0[2], p1[2], p2[2], p3[2]), cr(p0[3], p1[3], p2[3], p3[3]), cr(p0[4], p1[4], p2[4], p3[4])
    end

    -- 360x400 Katzen-Supermarkt: Grosser Lachs-Raubzug (breite Gaenge, 2 Ebenen, 1 Megasprung)
    local cps = {
      -- Zone 1: Kassen-Startgerade & Foerderbaender (+Z)
      { 180.0,  0.0, 102.0, 6.8 },
      { 180.0,  0.0, 144.0, 6.8 },
      { 180.0,  0.0, 186.0, 6.8 },
      { 180.0,  0.0, 228.0, 6.8 },
      -- Zone 2: Snack-Regale S-Kurven (Mitte-Ost)
      { 196.0,  0.0, 268.0, 6.6 },
      { 234.0,  0.0, 286.0, 6.5 },
      { 276.0,  0.0, 272.0, 6.4 },
      { 294.0,  0.0, 232.0, 6.4 },
      { 274.0,  0.0, 194.0, 6.4 },
      { 242.0,  0.0, 174.0, 6.4 },
      { 244.0,  0.0, 134.0, 6.5 },
      { 282.0,  0.0, 110.0, 6.6 },
      -- Zone 3: Lachs-Gasse & Frischetheke (Ostgang hoch nach Norden)
      { 318.0,  0.0, 132.0, 6.8 },
      { 330.0,  0.0, 176.0, 6.8 },
      { 330.0,  0.0, 226.0, 6.8 },
      { 326.0,  0.0, 278.0, 6.8 },
      { 312.0,  0.0, 326.0, 6.8 },
      { 272.0,  0.0, 354.0, 6.8 },
      -- Zone 4: Milch-Kuehlregal Eiszone (Norden nach Westen)
      { 222.0,  0.0, 358.0, 7.0 },
      { 170.0,  0.0, 358.0, 7.0 },
      { 118.0,  0.0, 354.0, 7.0 },
      {  68.0,  0.0, 342.0, 6.8 },
      {  38.0,  0.0, 310.0, 6.6 },
      -- Zone 5: Karton-Rampe (Westgang hoch auf Y=24)
      {  36.0,  2.5, 272.0, 6.3 },
      {  36.0,  9.5, 234.0, 6.2 },
      {  38.0, 17.5, 196.0, 6.2 },
      {  42.0, 23.5, 160.0, 6.2 },
      {  54.0, 24.0, 130.0, 6.4 },
      -- Zone 6: Hochregal-Galerie (West-Empore Y=24)
      {  86.0, 24.0, 116.0, 6.2 },
      { 114.0, 24.0,  98.0, 6.2 },
      { 112.0, 24.0,  66.0, 6.2 },
      {  86.0, 24.0,  42.0, 6.4 },
      -- Zone 7: Fischtheken-Megasprung (Rampe & weiter Flug nach Osten)
      { 112.0, 25.5,  36.0, 6.4 },
      { 152.0, 21.0,  36.0, 6.6 },
      { 192.0, 12.0,  36.0, 6.8 },
      { 228.0,  2.5,  38.0, 6.8 },
      { 252.0,  0.0,  48.0, 6.8 },
      -- Zone 8: Nass-Schikane & Zielspurt
      { 278.0,  0.0,  64.0, 6.6 },
      { 270.0,  0.0,  86.0, 6.5 },
      { 234.0,  0.0,  84.0, 6.6 },
      { 196.0,  0.0,  68.0, 6.8 },
      { 180.0,  0.0,  82.0, 6.8 },
    }

    local m = #cps
    local segs = {}
    G.segs = segs
    G.boxRespawn = {}
    G.vacuums = {}
    G.dynObs = {}
    R3H.jumps = {
      [1] = { respawnSeg = 350, minSpd = 0.50, landHalfX = 1.32, missTxt = "Ab ins Fischbecken! Zurueck vor die Rampe!" },
    }
    for i = 1, G.NUM_SEGS do
      local f = ((i - 1) / G.NUM_SEGS) * m
      local idx = math.floor(f)
      local t = f - idx
      local p0 = cps[((idx - 1) % m) + 1]
      local p1 = cps[(idx % m) + 1]
      local p2 = cps[((idx + 1) % m) + 1]
      local p3 = cps[((idx + 2) % m) + 1]
      local wx, wy, wz, hw = catmull(p0, p1, p2, p3, t)
      local zId = 1
      if i <= 44 then zId = 1
      elseif i <= 122 then zId = 2
      elseif i <= 192 then zId = 3
      elseif i <= 254 then zId = 4
      elseif i <= 304 then zId = 5
      elseif i <= 354 then zId = 6
      elseif i <= 398 then zId = 7
      else zId = 8 end
      segs[i] = {
        wx = G.clamp(wx, 12.0, 348.0),
        wy = math.max(0.0, wy),
        wz = G.clamp(wz, 14.0, 386.0),
        hw = G.clamp(hw, 5.8, 7.2),
        tx = 0, ty = 0, tz = 1, rx = 1, rz = 0, yaw = 0,
        ds = 4.8, dYaw = 0,
        curve = 0, y = wy * 25.0,
        propL = 0, propR = 0,
        boost = false, boostLane = 0,
        puddle = false, puddleLane = 0,
        jumpRamp = false, rampLane = 0,
        glide = false, gap = false, jumpId = nil, launchBoost = false,
        slippery = (zId == 4),
        conveyorSpd = nil, conveyorLane = 0,
        hasBoxes = false, zone = zId, tunnel = 0,
        camMaxY = CEIL - 9.0,
      }
    end

    -- Fischtheken-Megasprung: Flugluecke 364..388, davor ein Absprung-Keil (Kicker) 356..362.
    -- Muss vor der Tangentenberechnung passieren, weil der Keil die Hoehen aendert.
    for i = 364, 388 do segs[i].glide = true; segs[i].gap = true; segs[i].jumpId = 1 end
    local Kicker = game.load_module("tracks/jump_kicker.lua")
    local kick = Kicker.shape(segs, G.NUM_SEGS, { start = 356, lip = 362, height = 4.0, fade = 8, jumpId = 1 })

    for i = 1, G.NUM_SEGS do
      local nxt = segs[(i % G.NUM_SEGS) + 1]
      local cur = segs[i]
      local dx, dy, dz = nxt.wx - cur.wx, nxt.wy - cur.wy, nxt.wz - cur.wz
      local len = math.sqrt(dx * dx + dy * dy + dz * dz)
      if len < 0.001 then len = 1.0 end
      cur.ds = len
      cur.tx, cur.ty, cur.tz = dx / len, dy / len, dz / len
      local hLen = math.sqrt(dx * dx + dz * dz)
      if hLen < 0.001 then hLen = 1.0 end
      cur.rx = dz / hLen
      cur.rz = -dx / hLen
      cur.yaw = math.atan(dx, dz)

      -- Gelaender nur an Hallen-Aussenwaenden, offene Innenkante von Zone 5/6 erlaubt Plateau-Absturz
      if cur.zone == 6 or cur.zone == 5 then
        local rxp = cur.wx + cur.rx * (cur.hw + 3.0)
        local rzp = cur.wz + cur.rz * (cur.hw + 3.0)
        local lxp = cur.wx - cur.rx * (cur.hw + 3.0)
        local lzp = cur.wz - cur.rz * (cur.hw + 3.0)
        if rxp < 24 or rzp < 24 then cur.wallR = 1.06 end
        if lxp < 24 or lzp < 24 then cur.wallL = 1.06 end
      elseif cur.zone == 3 or cur.zone == 4 then
        local rxp = cur.wx + cur.rx * (cur.hw + 3.0)
        local rzp = cur.wz + cur.rz * (cur.hw + 3.0)
        local lxp = cur.wx - cur.rx * (cur.hw + 3.0)
        local lzp = cur.wz - cur.rz * (cur.hw + 3.0)
        if rxp > 338 or rzp > 370 or rxp < 22 then cur.wallR = 1.08 end
        if lxp > 338 or lzp > 370 or lxp < 22 then cur.wallL = 1.08 end
      end
    end
    for i = 1, G.NUM_SEGS do
      local nxt = segs[(i % G.NUM_SEGS) + 1]
      local dYaw = wrapAngle(nxt.yaw - segs[i].yaw)
      segs[i].dYaw = dYaw
      segs[i].curve = G.clamp(dYaw * 24.0, -4.4, 4.4)
    end
    if r3d and r3d.set_track_spline then r3d.set_track_spline(segs, G.SEG_LEN) end

    -- Abkuerzungen (Technik: core/routes.lua)
    local R = G.ROUTES
    -- 1 Pfote: Expresskasse 3, oeffnet erst in der Mitte des Rennens (K7.update)
    K7.kasse3 = R.add({
      name = "Kasse 3", paws = 1, from = 9, to = 42, side = -1, hw = 3.3, walls = true, open = false, shutter = 14,
      pts = { { 160.0, 148.0 }, { 152.0, 166.0 }, { 151.0, 188.0 }, { 152.0, 210.0 }, { 160.0, 234.0 } },
      boosts = { 16, 22, 28, 35 }, winTxt = "OHNE ANSTEHEN DURCH KASSE 3!",
    })
    -- 2 Pfoten: durch das Lager der Fischtheke, Eintritt gegen Pfand (ein Item)
    K7.pfand = R.add({
      name = "Fischtheke", paws = 2, from = 167, to = 204, side = -1, hw = 3.4, walls = true,
      pts = { { 309.0, 282.0 }, { 290.0, 306.0 }, { 269.0, 330.0 } }, task = "pfand", gate = 176, boosts = { 181, 190 },
      winTxt = "PERSONALEINGANG! PSST!",
    })
    -- 3 Pfoten: ueber das Regalbrett im Hochlager, kein Gelaender
    K7.brett = R.add({
      name = "Regalbrett", paws = 3, from = 304, to = 361, side = 1, hw = 3.1, lead = 0.65,
      pts = { { 53.0, 104.0, 24.0 }, { 60.0, 82.0, 24.0 }, { 67.0, 62.0, 24.0 }, { 75.0, 46.0, 24.4 } },
      winTxt = "BALANCE WIE EINE KATZE!",
    })

    -- Kassen-Foerderbaender auf Zone 1
    for i = 12, 24 do segs[i].conveyorSpd = 220; segs[i].conveyorLane = 0.44 end
    for i = 28, 38 do segs[i].conveyorSpd = -170; segs[i].conveyorLane = -0.44 end

    for _, bi in ipairs(G.boxSegs) do segs[bi].hasBoxes = true end
    for _, bs in ipairs({
      {16, 0.44}, {76, 0.0}, {132, -0.25}, {174, 0.25}, {258, 0.0},
      {318, -0.20}, {418, 0.25}, {462, 0.0},
    }) do
      segs[bs[1]].boost = true; segs[bs[1]].boostLane = bs[2]
    end
    for _, ps in ipairs({ {208, -0.32}, {234, 0.34}, {430, -0.28}, {452, 0.30} }) do
      segs[ps[1]].puddle = true; segs[ps[1]].puddleLane = ps[2]
    end

    -- Dynamische Supermarkt-Hindernisse
    G.dynObs = {
      { kind = "smCart",    seg = 66,  z =  65.5 * G.SEG_LEN, amp = 0.72, spd = 1.45, phase = 0.4, low = false, hitTxt = "Hoppla, rollender Einkaufswagen!", okTxt = "Am Einkaufswagen vorbeigeschluepft!", alertedLap = 0 },
      { kind = "smCart",    seg = 104, z = 103.5 * G.SEG_LEN, amp = 0.68, spd = 1.75, phase = 2.1, low = false, hitTxt = "Klong! Einkaufswagen erwischt!",   okTxt = "Slalom um den Einkaufswagen!",      alertedLap = 0 },
      { kind = "smCleaner", seg = 148, z = 147.5 * G.SEG_LEN, amp = 0.74, spd = 1.35, phase = 1.1, low = false, hitTxt = "Putz-Roboter im Weg!",             okTxt = "Sauber am Putz-Bot vorbei!",         alertedLap = 0 },
      { kind = "smCleaner", seg = 224, z = 223.5 * G.SEG_LEN, amp = 0.76, spd = 1.65, phase = 2.9, low = false, hitTxt = "Rutschige Putz-Kollision!",        okTxt = "Cool ausgewichsen!",                  alertedLap = 0 },
      { kind = "smCart",    seg = 438, z = 437.5 * G.SEG_LEN, amp = 0.70, spd = 1.90, phase = 0.7, low = false, hitTxt = "Voll in den Wagen gedonnert!",     okTxt = "Finale Schikane gemeistert!",        alertedLap = 0 },
    }

    local Z7_PAL = {
      [1] = { rA = gfx.rgb(220,226,236), rB = gfx.rgb(206,214,226), cA = gfx.rgb(239,68,68),   cB = gfx.rgb(248,250,252), ln = C.amber,   pad = C.orange },
      [2] = { rA = gfx.rgb(232,226,214), rB = gfx.rgb(218,212,198), cA = gfx.rgb(245,158,11),  cB = gfx.rgb(248,250,252), ln = C.white,   pad = C.amber  },
      [3] = { rA = gfx.rgb(214,234,242), rB = gfx.rgb(198,224,236), cA = gfx.rgb(14,165,233),  cB = gfx.rgb(248,250,252), ln = C.padCyan, pad = C.gold   },
      [4] = { rA = gfx.rgb(196,234,252), rB = gfx.rgb(176,222,248), cA = gfx.rgb(56,189,248),  cB = gfx.rgb(240,249,255), ln = C.white,   pad = C.gold   },
      [5] = { rA = gfx.rgb(196,144, 86), rB = gfx.rgb(176,126, 72), cA = gfx.rgb(245,158,11),  cB = gfx.rgb(120,82,42),   ln = C.amber,   pad = C.gold   },
      [6] = { rA = gfx.rgb(168,176,190), rB = gfx.rgb(148,158,174), cA = gfx.rgb(250,204,21),  cB = gfx.rgb(34,197,94),   ln = C.amber,   pad = C.gold   },
      [7] = { rA = gfx.rgb(56,189,248),  rB = gfx.rgb(14,165,233),  cA = gfx.rgb(250,204,21),  cB = gfx.rgb(249,115,22),  ln = C.gold,    pad = C.gold   },
      [8] = { rA = gfx.rgb(224,228,236), rB = gfx.rgb(208,214,224), cA = gfx.rgb(250,204,21),  cB = gfx.rgb(30,41,59),    ln = C.white,   pad = C.orange },
    }

    local flrA    = gfx.rgb(236, 240, 244)
    local flrB    = gfx.rgb(220, 226, 234)
    local shelfC  = gfx.rgb(240, 244, 248)
    local shelfSd = gfx.rgb(74, 116, 164)
    local shelfDk = gfx.rgb(42, 62, 88)
    local ceilC   = gfx.rgb(226, 232, 240)
    local steelC  = gfx.rgb(148, 163, 184)

    for i = 1, G.NUM_SEGS do
      local s0 = segs[i]
      local s1 = segs[(i % G.NUM_SEGS) + 1]
      local hw0, hw1 = s0.hw, s1.hw
      local y0, y1 = s0.wy + 0.45, s1.wy + 0.45
      local l0x, l0z = s0.wx - s0.rx * hw0, s0.wz - s0.rz * hw0
      local r0x, r0z = s0.wx + s0.rx * hw0, s0.wz + s0.rz * hw0
      local l1x, l1z = s1.wx - s1.rx * hw1, s1.wz - s1.rz * hw1
      local r1x, r1z = s1.wx + s1.rx * hw1, s1.wz + s1.rz * hw1
      local zp = Z7_PAL[s0.zone] or Z7_PAL[1]
      local odd = ((math.floor(i / 2)) % 2 == 0)
      local rdCol = odd and zp.rA or zp.rB
      if i <= 3 then rdCol = (i % 2 == 0) and C.white or C.padDark end

      if not s0.gap then
        local zTex = TEX.TILES
        if s0.zone == 4 then zTex = TEX.ICE
        elseif s0.zone == 5 then zTex = TEX.WOOD
        elseif s0.zone == 6 then zTex = TEX.CONCRETE end

        -- Streifen der Fahrbahn zwischen den Querpositionen a..b (-1 = links, 1 = rechts).
        -- uScale: Texturwiederholung quer; fuer Belagstreifen anteilig zur Breite, damit
        -- die Fliesen gleich gross bleiben wie auf der vollen Fahrbahn.
        local function roadStrip(a, b, col, tex, uScale)
          local a0x, a0z = s0.wx + s0.rx * (a * hw0), s0.wz + s0.rz * (a * hw0)
          local b0x, b0z = s0.wx + s0.rx * (b * hw0), s0.wz + s0.rz * (b * hw0)
          local a1x, a1z = s1.wx + s1.rx * (a * hw1), s1.wz + s1.rz * (a * hw1)
          local b1x, b1z = s1.wx + s1.rx * (b * hw1), s1.wz + s1.rz * (b * hw1)
          R3H.addQuadTex(a1x,y1,a1z, b1x,y1,b1z, b0x,y0,b0z, a0x,y0,a0z, col, 185, 1, tex, uScale, 1.0)
        end

        if i <= 3 then
          r3d.add_quad(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, rdCol, 185, 1)
        elseif s0.conveyorSpd then
          -- Laufband liegt als eigener Streifen in der Fahrbahn statt als zweite Flaeche darueber
          local ln = s0.conveyorLane or 0.44
          local pL, pR = math.max(-1, ln - 0.34), math.min(1, ln + 0.34)
          local colC = (s0.conveyorSpd > 0) and gfx.rgb(160, 240, 180) or gfx.rgb(255, 160, 160)
          if pL > -1 then roadStrip(-1, pL, rdCol, zTex, (pL + 1) * 0.5) end
          roadStrip(pL, pR, colC, TEX.CONVEYOR, 1.0)
          if pR < 1 then roadStrip(pR, 1, rdCol, zTex, (1 - pR) * 0.5) end
        else
          R3H.addQuadTex(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, rdCol, 185, 1, zTex, 1.0, 1.0)
        end

        if s0.conveyorSpd then
          -- Laufband ist Teil der Fahrbahn (siehe oben)
        elseif i % 2 == 0 and i > 4 then
          local dw = 0.24
          r3d.add_quad(s1.wx-s1.rx*dw,y1+0.13,s1.wz-s1.rz*dw, s1.wx+s1.rx*dw,y1+0.13,s1.wz+s1.rz*dw, s0.wx+s0.rx*dw,y0+0.13,s0.wz+s0.rz*dw, s0.wx-s0.rx*dw,y0+0.13,s0.wz-s0.rz*dw, zp.ln, 95, 1)
        end

        local cw = 0.72
        local ch = (s0.zone == 5 or s0.zone == 6) and 0.90 or 0.36
        local cuCol = odd and zp.cA or zp.cB
        local lo0x, lo0z = l0x - s0.rx * cw, l0z - s0.rz * cw
        local ro0x, ro0z = r0x + s0.rx * cw, r0z + s0.rz * cw
        local lo1x, lo1z = l1x - s1.rx * cw, l1z - s1.rz * cw
        local ro1x, ro1z = r1x + s1.rx * cw, r1z + s1.rz * cw
        r3d.add_quad(lo1x,y1+ch,lo1z, l1x,y1,l1z, l0x,y0,l0z, lo0x,y0+ch,lo0z, cuCol, 110, 1)
        r3d.add_quad(r1x,y1,r1z, ro1x,y1+ch,ro1z, ro0x,y0+ch,ro0z, r0x,y0,r0z, cuCol, 110, 1)

        if (i % 10 == 0) and s0.wy > 2.0 and (s0.zone == 5 or s0.zone == 6) then
          r3d.add_box(l0x - 0.5, 0.0, l0z - 0.5, l0x + 0.5, y0 - 0.1, l0z + 0.5, steelC, steelC, shelfDk, shelfDk, 155, 60, 0)
          r3d.add_box(r0x - 0.5, 0.0, r0z - 0.5, r0x + 0.5, y0 - 0.1, r0z + 0.5, steelC, steelC, shelfDk, shelfDk, 155, 60, 0)
        end
      end

      if (i % 4 == 0) and (math.abs(s0.dYaw) > 0.055 or s0.launchBoost) then
        local side = (s0.dYaw > 0) and -1 or 1
        local cx = s0.wx + s0.rx * (side * (hw0 + 1.8))
        local cz = s0.wz + s0.rz * (side * (hw0 + 1.8))
        local chCol = ((math.floor(i / 4)) % 2 == 0) and C.amber or C.orange
        if not G.ROUTES.crosses(cx, cz, cx, cz, y0, y0, 0.8) then
          G.SHAPES.curveSign(cx, cz, s0, y0 + 0.25, y0 + 2.1, 0.45, -side, chCol, 130)
        end
      end

      if (s0.boost or s0.launchBoost or s0.puddle) and not s0.gap then
        local ln = s0.boost and s0.boostLane or (s0.puddle and s0.puddleLane or 0.0)
        local halfSpan = s0.launchBoost and 0.72 or 0.36
        local pL, pR = ln - halfSpan, ln + halfSpan
        local m0lx, m0lz = s0.wx + s0.rx * (pL * hw0), s0.wz + s0.rz * (pL * hw0)
        local m0rx, m0rz = s0.wx + s0.rx * (pR * hw0), s0.wz + s0.rz * (pR * hw0)
        local m1lx, m1lz = s1.wx + s1.rx * (pL * hw1), s1.wz + s1.rz * (pL * hw1)
        local m1rx, m1rz = s1.wx + s1.rx * (pR * hw1), s1.wz + s1.rz * (pR * hw1)
        if s0.boost or s0.launchBoost then
          local mc = s0.launchBoost and C.gold or C.padCyan
          R3H.addQuadTex(m1lx,y1+0.16,m1lz, m1rx,y1+0.16,m1rz, m0rx,y0+0.16,m0rz, m0lx,y0+0.16,m0lz, mc, 175, 3, TEX.TURBO, 1.0, 1.0)
        elseif not G.SHAPES.puddle(s0, s1, ln, y0 - s0.wy + 0.15, 165, { col = gfx.rgb(250, 248, 240), rim = gfx.rgb(196, 200, 210) }) then   -- verschuettete Milch
          R3H.addQuadTex(m1lx,y1+0.15,m1lz, m1rx,y1+0.15,m1rz, m0rx,y0+0.15,m0rz, m0lx,y0+0.15,m0lz, gfx.rgb(80,195,255), 165, 3, TEX.PUDDLE, 1.2, 1.2)
        end
      end

      if i == 2 then
        local archY = y0 + 12.2
        r3d.add_box(l0x - 1.4, y0, l0z - 1.4, l0x + 0.5, archY + 1.0, l0z + 0.5, gfx.rgb(220,38,38), shelfSd, shelfDk, shelfDk, 220, 61, 0)
        r3d.add_box(r0x - 0.5, y0, r0z - 0.5, r0x + 1.4, archY + 1.0, r0z + 1.4, gfx.rgb(220,38,38), shelfSd, shelfDk, shelfDk, 220, 61, 0)
        r3d.add_box(l0x - 1.6, archY, l0z - 1.2, r0x + 1.6, archY + 5.2, r0z + 1.2, gfx.rgb(220,38,38), gfx.rgb(190,28,32), gfx.rgb(220,38,38), shelfDk, 240, 62, 0)
        if R3H.spr.smWallStart and r3d.add_quad_sprite then
          -- Doppel-Banner (beide Fahrtrichtungen sauber sichtbar)
          r3d.add_quad_sprite(R3H.spr.smWallStart, l0x - 0.2, archY + 4.9, l0z - 1.5, r0x + 0.2, archY + 4.9, r0z - 1.5, r0x + 0.2, archY + 0.3, r0z - 1.5, l0x - 0.2, archY + 0.3, l0z - 1.5, 260, 0)
          r3d.add_quad_sprite(R3H.spr.smWallStart, r0x + 0.2, archY + 4.9, r0z + 1.5, l0x - 0.2, archY + 4.9, l0z + 1.5, l0x - 0.2, archY + 0.3, l0z + 1.5, r0x + 0.2, archY + 0.3, r0z + 1.5, 260, 0)
        else
          r3d.add_quad(l0x, archY + 4.8, l0z - 1.45, r0x, archY + 4.8, r0z - 1.45, r0x, archY + 0.4, r0z - 1.45, l0x, archY + 0.4, l0z - 1.45, gfx.rgb(239,68,68), 220, 3)
        end
      end
    end

    -- =====================================================================
    -- Vollstaendig ueberdachte Katzen-Supermarkt-Halle (X=2..358, Z=2..398, Y=0..64)
    -- =====================================================================
    local smRed    = gfx.rgb(220, 38, 38)
    local smRedDk  = gfx.rgb(172, 24, 28)
    local smAmber  = gfx.rgb(245, 158, 11)
    local smBlue   = gfx.rgb(14, 116, 178)
    local smIce    = gfx.rgb(186, 230, 253)
    local smGreen  = gfx.rgb(34, 197, 94)
    local smWarm   = gfx.rgb(244, 240, 230)
    local wallUp   = gfx.rgb(238, 240, 242)
    local wallMid  = gfx.rgb(226, 224, 214)
    local wallBump = gfx.rgb(122, 134, 148)
    local ceilGrid = gfx.rgb(228, 234, 240)
    local trussCol = gfx.rgb(138, 152, 170)
    local trussDk  = gfx.rgb(74, 86, 102)
    local lightCol = gfx.rgb(255, 252, 228)
    local lightRim = gfx.rgb(196, 204, 216)

    local function isClearOfTrack(x0, z0, x1, z1, y0, y1, margin)
      margin = margin or 1.6
      if G.ROUTES.crosses(x0, z0, x1, z1, y0, y1, margin) then return false end
      for si = 1, G.NUM_SEGS do
        local s = segs[si]
        if s.wy >= (y0 - 2.5) and s.wy <= (y1 + 2.0) then
          local pad = s.hw + margin
          if s.wx >= (x0 - pad) and s.wx <= (x1 + pad) and s.wz >= (z0 - pad) and s.wz <= (z1 + pad) then
            return false
          end
        end
      end
      return true
    end

    local function wallPic(img, face, a0, a1, y0, y1, d, fbCol, maxD)
      local md = maxD or 320
      local function q(x1, y1_, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4)
        if img and r3d.add_quad_sprite then
          r3d.add_quad_sprite(img, x1, y1_, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4, md, 0)
        elseif fbCol then
          r3d.add_quad(x1, y1_, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4, fbCol, md, 0)
        end
      end
      if face == "w" then q(d, y1, a1, d, y1, a0, d, y0, a0, d, y0, a1)
      elseif face == "e" then q(d, y1, a0, d, y1, a1, d, y0, a1, d, y0, a0)
      elseif face == "s" then q(a0, y1, d, a1, y1, d, a1, y0, d, a0, y0, d)
      else q(a1, y1, d, a0, y1, d, a0, y0, d, a1, y0, d) end
    end

    local function hangBannerDouble(img, x0, z0, x1, z1, y0, y1, trussY, fbCol)
      -- Stahlseile bis zum Dachtraeger
      r3d.add_box(x0 + 1.0, y1, z0 - 0.35, x0 + 1.8, trussY, z0 + 0.35, trussDk, trussDk, trussDk, trussDk, 260, 61, 0)
      r3d.add_box(x1 - 1.8, y1, z1 - 0.35, x1 - 1.0, trussY, z1 + 0.35, trussDk, trussDk, trussDk, trussDk, 260, 61, 0)
      local dx, dz = x1 - x0, z1 - z0
      local len = math.sqrt(dx * dx + dz * dz)
      if len < 0.01 then return end
      local nx, nz = -dz / len * 0.45, dx / len * 0.45
      if img and r3d.add_quad_sprite then
        r3d.add_quad_sprite(img, x0+nx,y1,z0+nz, x1+nx,y1,z1+nz, x1+nx,y0,z1+nz, x0+nx,y0,z0+nz, 300, 0)
        r3d.add_quad_sprite(img, x1-nx,y1,z1-nz, x0-nx,y1,z0-nz, x0-nx,y0,z0-nz, x1-nx,y0,z1-nz, 300, 0)
      elseif fbCol then
        r3d.add_quad(x0,y1,z0, x1,y1,z1, x1,y0,z1, x0,y0,z0, fbCol, 280, 0)
      end
    end

    -- Fischbecken unter dem Mega-Sprung (X=132..224, Z=20..52)
    R3H.addQuadTex(132, 0.25, 52, 224, 0.25, 52, 224, 0.25, 20, 132, 0.25, 20, gfx.rgb(56,189,248), 240, 1, TEX.WATER, 2.5, 1.5)
    R3H.addBoxTex(130.0, 0.0, 18.0, 226.0, 2.8, 22.0, shelfC, smBlue, smBlue, shelfDk, 200, 61, 0, TEX.TILES, TEX.TILES, 0.1)
    R3H.addBoxTex(130.0, 0.0, 50.0, 226.0, 2.4, 53.0, shelfC, smBlue, smBlue, shelfDk, 200, 61, 0, TEX.TILES, TEX.TILES, 0.1)
    hangBannerDouble(R3H.spr.smWallPromo, 148.0, 36.0, 212.0, 36.0, 41.0, 55.0, CEIL - 2.0, smRed)

    -- Terrazzo-Supermarktboden & vollgeschlossene Akustikdecke (6x7 Kacheln, 0 blauer Himmel!)
    for ix = 0, 5 do
      local x0, x1 = 2.0 + ix * 59.333, 2.0 + (ix + 1) * 59.333
      for iz = 0, 6 do
        local z0, z1 = 2.0 + iz * 56.571, 2.0 + (iz + 1) * 56.571
        local fc = ((ix + iz) % 2 == 0) and smWarm or gfx.rgb(232, 228, 218)
        R3H.addQuadTex(x0, 0, z1, x1, 0, z1, x1, 0, z0, x0, 0, z0, fc, 0, 0, TEX.ASPHALT, 2.2, 2.2)
        -- Decke (Normale nach unten -> lueckenloses Hallendach!)
        R3H.addQuadTex(x0, CEIL, z0, x1, CEIL, z0, x1, CEIL, z1, x0, CEIL, z1, ceilGrid, 0, 0, TEX.LAWN, 2.0, 2.0)
      end
    end

    -- Dachtraeger aus Stahl (6 Ost-West-Binder + 2 Nord-Sued-Laengstraeger)
    for _, tz in ipairs({ 60.0, 120.0, 180.0, 240.0, 300.0, 360.0 }) do
      r3d.add_box(2.0, CEIL - 4.4, tz - 1.8, 358.0, CEIL - 0.1, tz + 1.8, trussCol, trussCol, trussCol, trussDk, 0, 62, 0)
    end
    for _, tx in ipairs({ 120.0, 240.0 }) do
      r3d.add_box(tx - 1.4, CEIL - 3.0, 2.0, tx + 1.4, CEIL - 0.1, 398.0, trussCol, trussCol, trussCol, trussDk, 0, 62, 0)
    end

    -- 16 Helle Supermarkt-Leuchtstoffroehren in 4 Gang-Reihen unter der Decke
    for _, lx in ipairs({ 66.0, 148.0, 224.0, 300.0 }) do
      for _, lz in ipairs({ 84.0, 174.0, 264.0, 344.0 }) do
        r3d.add_box(lx - 4.2, CEIL - 7.0, lz - 20.0, lx + 4.2, CEIL - 5.4, lz + 20.0, lightRim, lightRim, lightRim, lightCol, 0, 62, 0)
        -- Kurze Aufhaengungen zur Decke
        r3d.add_box(lx - 0.4, CEIL - 5.4, lz - 13.0, lx + 0.4, CEIL - 0.1, lz - 12.2, trussDk, trussDk, trussDk, trussDk, 240, 60, 0)
        r3d.add_box(lx - 0.4, CEIL - 5.4, lz + 12.2, lx + 0.4, CEIL - 0.1, lz + 13.0, trussDk, trussDk, trussDk, trussDk, 240, 60, 0)
      end
    end

    -- Vollhohe Hallenwaende (0..64) mit Edelstahl-Rammschutz, Lambris & Abteilungsfries
    local bayCols = { smRed, smAmber, smGreen, smBlue, smRed, smAmber }
    for b = 0, 5 do
      local x0, x1 = 2.0 + b * 59.333, 2.0 + (b + 1) * 59.333
      local z0, z1 = 2.0 + b * 66.0, 2.0 + (b + 1) * 66.0
      local bc = bayCols[b + 1]
      -- Westwand (x=2.0)
      r3d.add_quad(2.0,2.5,z0,  2.0,2.5,z1,  2.0,0,z1,    2.0,0,z0,    wallBump, 0, 0)
      r3d.add_quad(2.0,14,z0,   2.0,14,z1,   2.0,2.5,z1,  2.0,2.5,z0,  wallMid,  0, 0)
      r3d.add_quad(2.0,52,z0,   2.0,52,z1,   2.0,14,z1,   2.0,14,z0,   wallUp,   0, 0)
      r3d.add_quad(2.0,CEIL,z0, 2.0,CEIL,z1, 2.0,52,z1,   2.0,52,z0,   smAmber,  0, 0)
      -- Ostwand (x=358.0)
      r3d.add_quad(358.0,2.5,z1,  358.0,2.5,z0,  358.0,0,z0,   358.0,0,z1,   wallBump, 0, 0)
      r3d.add_quad(358.0,14,z1,   358.0,14,z0,   358.0,2.5,z0, 358.0,2.5,z1, smIce,    0, 0)
      r3d.add_quad(358.0,52,z1,   358.0,52,z0,   358.0,14,z0,  358.0,14,z1,  wallUp,   0, 0)
      r3d.add_quad(358.0,CEIL,z1, 358.0,CEIL,z0, 358.0,52,z0,  358.0,52,z1,  smBlue,   0, 0)
      -- Nordwand (z=398.0)
      r3d.add_quad(x0,2.5,398.0,  x1,2.5,398.0,  x1,0,398.0,   x0,0,398.0,   wallBump, 0, 0)
      r3d.add_quad(x0,14,398.0,   x1,14,398.0,   x1,2.5,398.0, x0,2.5,398.0, smIce,    0, 0)
      r3d.add_quad(x0,52,398.0,   x1,52,398.0,   x1,14,398.0,  x0,14,398.0,  wallUp,   0, 0)
      r3d.add_quad(x0,CEIL,398.0, x1,CEIL,398.0, x1,52,398.0,  x0,52,398.0,  bc,       0, 0)
      -- Suedwand (z=2.0)
      r3d.add_quad(x1,2.5,2.0,  x0,2.5,2.0,  x0,0,2.0,   x1,0,2.0,   wallBump, 0, 0)
      r3d.add_quad(x1,14,2.0,   x0,14,2.0,   x0,2.5,2.0, x1,2.5,2.0, wallMid,  0, 0)
      r3d.add_quad(x1,52,2.0,   x0,52,2.0,   x0,14,2.0,  x1,14,2.0,  wallUp,   0, 0)
      r3d.add_quad(x1,CEIL,2.0, x0,CEIL,2.0, x0,52,2.0,  x1,52,2.0,  smRed,    0, 0)
    end

    -- Automatische Supermarkt-Eingangstuer an der Suedwand (z=3.8, sauber abgesetzt gegen Z-Fighting!)
    wallPic(R3H.spr.smWallEntrance, "n", 142.0, 218.0, 0.0, 42.0, 3.8, smRed, 340)
    -- Abteilungs-Wandbanner & witzige Lola-Poster (abgesetzt >= 1.5u gegen 16-bit Z-Fighting!)
    wallPic(R3H.spr.smWallFish, "w", 168.0, 256.0, 29.0, 52.0, 356.2, smBlue, 320)
    wallPic(R3H.spr.smWallMilk, "s", 122.0, 238.0, 28.0, 51.0, 396.0, smIce, 320)
    wallPic(R3H.spr.smWallPoster, "w", 72.0, 122.0, 18.0, 46.0, 356.2, smAmber, 280)
    wallPic(R3H.spr.smWallPoster, "s", 268.0, 318.0, 20.0, 48.0, 396.0, smAmber, 280)
    wallPic(R3H.spr.smWallPoster, "e", 264.0, 314.0, 22.0, 50.0, 3.8, smAmber, 280)

    -- Zone 2: Reichhaltige, gefuellte Supermarkt-Warenregale (TEX.FACADE = tex_sm_shelf.png!)
    local function addGroceryShelf(x0, z0, x1, z1, topY, headerCol)
      if not isClearOfTrack(x0, z0, x1, z1, 0.0, topY, 1.8) then return false end
      -- Sockel, Warenwand und Kopfblende stehen aufeinander statt ineinander: Zwei Flaechen im Abstand
      -- von wenigen Zentimetern kann der Tiefenpuffer weit weg nicht trennen, sie blitzen durcheinander.
      R3H.addBoxTex(x0, 1.8, z0, x1, topY - 2.6, z1, shelfC, shelfC, shelfC, shelfDk, 260, 60, 0, 0, TEX.FACADE, 0.085)
      -- Farbige Kopfblende & dunkler Sockel
      r3d.add_box(x0 - 0.35, topY - 2.6, z0 - 0.35, x1 + 0.35, topY + 0.3, z1 + 0.35, headerCol or smRed, headerCol or smRed, headerCol or smRed, shelfDk, 260, 63, 0)
      r3d.add_box(x0 - 0.15, 0.0, z0 - 0.15, x1 + 0.15, 1.8, z1 + 0.15, trussDk, trussDk, trussDk, trussDk, 260, 61, 0)
      return true
    end
    -- Zentrale Snack-Gaenge (ersetzen die alten einfarbigen Streifenkloetze!)
    addGroceryShelf(202.0, 128.0, 220.0, 240.0, 22.0, smRed)
    addGroceryShelf(296.0, 152.0, 312.0, 262.0, 22.0, smAmber)
    addGroceryShelf(140.0, 286.0, 212.0, 322.0, 21.0, smGreen)
    -- West-Mitte vorher komplett leer -> jetzt echte Supermarkt-Inselgaenge!
    addGroceryShelf( 76.0, 166.0,  94.0, 288.0, 22.0, smRed)
    addGroceryShelf(108.0, 166.0, 126.0, 288.0, 22.0, smBlue)
    addGroceryShelf(134.0, 148.0, 144.0, 250.0, 21.0, smAmber)
    addGroceryShelf(228.0, 304.0, 262.0, 322.0, 20.0, smRed)
    addGroceryShelf(242.0, 152.0, 258.0, 164.0, 18.0, smGreen)
    -- Haengendes Gang-Schild ueber den Snack-Kurven
    hangBannerDouble(R3H.spr.smWallSnacks, 216.0, 232.0, 272.0, 232.0, 37.0, 49.0, CEIL - 2.0, smAmber)

    -- Zone 3: Ost-Frischfisch- & Feinkosttheke (X=344..357) mit klar lesbarer gestreifter Markise
    R3H.addBoxTex(344.5, 0.0, 118.0, 357.2, 7.2, 312.0, smIce, shelfC, shelfC, shelfDk, 260, 61, 0, TEX.TILES, TEX.TILES, 0.08)
    -- Niedrige gekuehlte Auslage vorne (X=344.5..349.0), damit die Fischverkaeufer dahinter voll sichtbar sind!
    r3d.add_box(344.8, 7.2, 118.0, 349.2, 10.0, 312.0, smIce, gfx.rgb(152,216,246), smIce, shelfDk, 240, 61, 0)
    -- Gestreifte Fischtheken-Markise mit senkrechter Vorderkante (Volant)
    R3H.addQuadTex(340.0, 20.5, 116.0, 340.0, 20.5, 314.0, 357.0, 26.8, 314.0, 357.0, 26.8, 116.0, C.white, 260, 0, TEX.ROOF_RED, 1.0, 6.0)
    R3H.addQuadTex(340.0, 20.5, 314.0, 340.0, 20.5, 116.0, 357.0, 26.8, 116.0, 357.0, 26.8, 314.0, gfx.rgb(210,224,238), 260, 0, TEX.ROOF_RED, 1.0, 6.0)
    R3H.addQuadTex(340.0, 20.6, 314.0, 340.0, 20.6, 116.0, 340.0, 17.6, 116.0, 340.0, 17.6, 314.0, C.white, 260, 0, TEX.ROOF_RED, 6.0, 0.5)

    -- Zone 4: Nord-Milchkuehlwand (Z=378..396.5) mit Glas-Kuehlregalen
    R3H.addBoxTex(60.0, 0.0, 380.0, 304.0, 23.5, 396.8, shelfC, shelfC, shelfC, shelfDk, 260, 61, 0, 0, TEX.ROOF_BRN, 0.055)
    r3d.add_box(58.5, 23.5, 377.5, 305.5, 27.0, 396.8, smBlue, smIce, smBlue, lightCol, 260, 61, 0)

    -- Zone 5 & 6: West-Hochregallager (Paletten-Regale an der Westwand + Schild ueber Empore)
    local function addPalletRack(x0, z0, x1, z1, topY)
      if not isClearOfTrack(x0, z0, x1, z1, 0.0, topY, 1.6) then return end
      R3H.addBoxTex(x0, 0.0, z0, x1, topY, z1, gfx.rgb(202,150,92), shelfC, shelfC, trussDk, 260, 61, 0, 0, TEX.HEDGE, 0.065)
    end
    addPalletRack(3.2, 160.0, 17.5, 292.0, 38.0)
    addPalletRack(3.2,  52.0, 17.5, 148.0, 36.0)
    -- Palettenregal-Saeulen auch unter der Hochlager-Empore, wo Platz ist
    addPalletRack(62.0,  62.0, 86.0,  94.0, 18.0)
    hangBannerDouble(R3H.spr.smWallLager, 52.0, 118.0, 110.0, 118.0, 42.0, 53.0, CEIL - 2.0, smAmber)

    -- Zone 1: Kassen-Theken mit Kassier-Katzen, gruenen Kassenampeln & Obststaenden
    for _, p in ipairs({ {163, 122}, {197, 122}, {163, 166}, {197, 166}, {163, 210}, {197, 210} }) do
      local flipSide = (p[1] > 180)
      r3d.add_box(p[1] - 3.6, 0.0, p[2] - 5.2, p[1] + 3.6, 3.6, p[2] + 5.2, trussDk, smRed, shelfC, shelfDk, 180, 61, 0)
      r3d.add_box(p[1] - 3.8, 3.6, p[2] - 5.4, p[1] + 3.8, 4.1, p[2] + 5.4, wallBump, wallBump, wallBump, shelfDk, 160, 61, 0)
      if R3H.spr.smCheckout then
        R3H.addProp(R3H.spr.smCheckout, p[1], 4.1, p[2] + 2.8, 5.2, 135.0, flipSide)
      end
      if R3H.spr.smCashier then
        R3H.addProp(R3H.spr.smCashier, p[1] + (flipSide and 1.2 or -1.2), 3.6, p[2] - 1.8, 6.2, 135.0, flipSide)
      end
    end
    -- Abkuerzungen: Belag, Schranken-Pfosten, Pfotenschilder und der Pfand-Napf
    R.paint(K7.kasse3, { col = gfx.rgb(160, 240, 180), tex = TEX.CONVEYOR, us = 1.0, edge = smGreen, turbo = TEX.TURBO, boostCol = C.padCyan })
    R.paint(K7.pfand,  { col = smIce, tex = TEX.TILES, edge = smBlue, edge2 = C.white, turbo = TEX.TURBO, wall = { h = 4.2, col = shelfC, tex = TEX.CARTON or TEX.WOOD, thick = 0.4 } })
    R.paint(K7.brett,  { col = gfx.rgb(214, 160, 96), tex = TEX.WOOD, edge = C.amber, edge2 = C.padDark, lift = 0.50, thick = 1.2, side = steelC })
    if G.M3.on and r3d.add_mesh then
      local s = K7.pfand.segs[K7.pfand.gate - 1]
      r3d.add_mesh(G.M3.id.napf, s.wx - s.rx * 4.9, 0.0, s.wz - s.rz * 4.9, 0.0, 1.9, 140)
    end

    -- Frisches Obst & Gemuese an den Gang-Koepfen & beim Eingang
    if R3H.spr.smFruit then
      for _, p in ipairs({ {148, 92}, {212, 92}, {132, 266}, {164, 266}, {86, 152}, {118, 152} }) do
        R3H.addProp(R3H.spr.smFruit, p[1], 0.0, p[2], 7.4, 145.0, (p[1] > 180))
      end
    end
    -- Einkaufende Katzen-Kunden an den Regalen
    if R3H.spr.smShopper then
      for _, p in ipairs({ {154, 140}, {228, 250}, {101, 224}, {133, 212}, {244, 344}, {341, 200} }) do
        R3H.addProp(R3H.spr.smShopper, p[1], 0.0, p[2], 6.4, 135.0, ((p[1] + p[2]) % 2 == 0))
      end
    end
    -- Dosen-Pyramiden (Snack-Endcaps & Empore)
    if R3H.spr.smCans then
      for _, p in ipairs({ {212, 262}, {254, 246}, {262, 212}, {262, 152}, {102, 86}, {74, 62}, {198, 118}, {148, 276} }) do
        local py = (p[1] < 130 and p[2] < 110) and 24.0 or 0.0
        R3H.addProp(R3H.spr.smCans, p[1], py, p[2], 8.2, 135.0, false)
      end
    end
    -- Fisch-Eiskisten oben auf der Auslage & stolze Fisch-Verkaeuferkatzen frei dahinter
    if R3H.spr.smFish then
      for _, p in ipairs({ {346.8, 144}, {346.8, 192}, {346.8, 240}, {346.8, 288}, {162, 34}, {196, 34} }) do
        local py = (p[1] > 320) and 10.0 or 0.0
        R3H.addProp(R3H.spr.smFish, p[1], py, p[2], 6.4, 150.0, (p[1] > 280))
      end
    end
    if R3H.spr.smFishmonger then
      for _, p in ipairs({ {352.2, 168}, {352.2, 224}, {352.2, 272} }) do
        R3H.addProp(R3H.spr.smFishmonger, p[1], 7.2, p[2], 9.8, 165.0, true)
      end
    end
    -- Einzelne Kuehlregal-Aufsteller in der Nordkurve
    if R3H.spr.smFridge then
      for _, p in ipairs({ {242, 374}, {194, 374}, {144, 374}, {94, 366}, {52, 336} }) do
        R3H.addProp(R3H.spr.smFridge, p[1], 0.0, p[2], 9.2, 150.0, false)
      end
    end
    -- Kartonstapel an der Karton-Rampe & im Lager
    if R3H.spr.smBoxes then
      for _, p in ipairs({ {20, 264}, {52, 246}, {22, 212}, {52, 192}, {24, 164}, {20, 118}, {68, 140} }) do
        R3H.addProp(R3H.spr.smBoxes, p[1], 0.0, p[2], 8.5, 140.0, false)
      end
    end
    if R3H.spr.smCone then
      for _, p in ipairs({ {262, 54}, {252, 92}, {214, 78}, {168, 66} }) do
        R3H.addProp(R3H.spr.smCone, p[1], 0.0, p[2], 4.2, 115.0, false)
      end
    end

    local mapPts = {}
    G.mapPts = mapPts
    for i = 1, G.NUM_SEGS do
      local s = segs[i]
      mapPts[i] = {
        x = 554 + (s.wx / 360.0) * 68,
        y = 75  - (s.wz / 400.0) * 62,
      }
    end
    -- Seitenwaende des Absprung-Keils (Edelstahl wie die Theke)
    Kicker.drawSides(segs, G.NUM_SEGS, kick, steelC, shelfDk)
    -- Rampen, Hochlager-Deck und Landezone haben eine sichtbare Dicke
    G.VERGE.deck(segs, 1, G.NUM_SEGS, { thick = 1.4, col = steelC, under = shelfDk, curbH = 0.36,
                                        use = function(s) return s.wy > 0.6 and not s.kicker end })
    if r3d.set_fog then r3d.set_fog(42.0, 0.25, 216) end
    if r3d.finalize then r3d.finalize() end
  end
end
