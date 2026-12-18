return function(G)
  local C, R3H = G.C, G.R3H

  function G.buildSupermarkt3D()
    G.use3d = true
    G.SEG_LEN = 480
    G.NUM_SEGS = 480
    G.TRACK_LEN = G.NUM_SEGS * G.SEG_LEN
    G.boxSegs = { 18, 62, 108, 156, 204, 252, 304, 348, 398, 444 }
    if r3d.set_res then r3d.set_res(G.res3dMode) end
    r3d.clear()
    R3H.initTextures("supermarkt")
    local TEX = R3H.TEX
    R3H.props = {}
    if r3d.set_sky_pano and R3H.spr.pano7 then
      r3d.set_sky_pano(R3H.spr.pano7, C.smCeilTop or gfx.rgb(218,228,240), C.smFlrBot or gfx.rgb(184,196,210), 0.0)
    elseif r3d.set_sky_pano then
      r3d.set_sky_pano(nil)
    end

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
        local p0x, p0z = cx - s0.rx * 1.1, cz - s0.rz * 1.1
        local p1x, p1z = cx + s0.rx * 1.1, cz + s0.rz * 1.1
        local chCol = ((math.floor(i / 4)) % 2 == 0) and C.amber or C.orange
        r3d.add_quad(p0x, y0 + 3.4, p0z, p1x, y0 + 3.4, p1z, p1x, y0 + 0.8, p1z, p0x, y0 + 0.8, p0z, chCol, 130, 2)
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
        else
          R3H.addQuadTex(m1lx,y1+0.15,m1lz, m1rx,y1+0.15,m1rz, m0rx,y0+0.15,m0rz, m0lx,y0+0.15,m0lz, gfx.rgb(80,195,255), 165, 3, TEX.PUDDLE, 1.2, 1.2)
        end
      end

      if i == 2 then
        local archY = y0 + 13.0
        r3d.add_box(l0x - 1.1, y0, l0z - 1.1, l0x + 0.4, archY, l0z + 0.4, C.amber, shelfSd, shelfDk, shelfDk, 190, 61, 0)
        r3d.add_box(r0x - 0.4, y0, r0z - 0.4, r0x + 1.1, archY, r0z + 1.1, C.amber, shelfSd, shelfDk, shelfDk, 190, 61, 0)
        r3d.add_quad(l0x, archY, l0z, r0x, archY, r0z, r0x, archY - 2.6, r0z, l0x, archY - 2.6, l0z, gfx.rgb(239,68,68), 190, 3)
      end
    end

    -- Fischbecken unter dem Mega-Sprung (X=132..224, Z=20..52)
    R3H.addQuadTex(132, 0.2, 52, 224, 0.2, 52, 224, 0.2, 20, 132, 0.2, 20, gfx.rgb(56,189,248), 210, 1, TEX.WATER, 2.5, 1.5)
    R3H.addBoxTex(130.0, 0.0, 18.0, 226.0, 2.2, 22.0, shelfC, shelfSd, shelfSd, shelfDk, 175, 61, 0, TEX.TILES, TEX.TILES, 0.1)

    -- Schachbrett-Supermarktboden (8x9 Kacheln)
    for ix = 0, 8 do
      local x0, x1 = ix * 40.0, (ix + 1) * 40.0
      for iz = 0, 9 do
        local z0, z1 = iz * 40.0, (iz + 1) * 40.0
        local fc = ((ix + iz) % 2 == 0) and flrA or flrB
        R3H.addQuadTex(x0, 0, z1, x1, 0, z1, x1, 0, z0, x0, 0, z0, fc, 230, 0, TEX.TILES, 2.0, 2.0)
      end
    end

    -- Subdivided Hallenwaende (verhindert Near-Plane-Artefakte) & bunte Supermarkt-Regale ohne Fenster-Fassade
    local wallLt, wallSd = gfx.rgb(232,238,244), gfx.rgb(202,212,224)
    local bayCols = { gfx.rgb(239,68,68), gfx.rgb(245,158,11), gfx.rgb(34,197,94), gfx.rgb(59,130,246) }
    for b = 0, 3 do
      local a0, a1 = b * 90.0, (b + 1) * 90.0
      local z0, z1 = b * 100.0, (b + 1) * 100.0
      local bc = bayCols[b + 1]
      -- West-/Ost- & Nord-/Suedwand (Hoehe 34 -> volle Sicht auf 360-Grad Decken-Panorama!)
      r3d.add_quad(2.0,34,z0, 2.0,34,z1, 2.0,0,z1, 2.0,0,z0, wallLt, 0, 0)
      r3d.add_quad(358.0,34,z1, 358.0,34,z0, 358.0,0,z0, 358.0,0,z1, wallLt, 0, 0)
      r3d.add_quad(a0,34,398.0, a1,34,398.0, a1,0,398.0, a0,0,398.0, wallSd, 0, 0)
      r3d.add_quad(a1,34,2.0, a0,34,2.0, a0,0,2.0, a1,0,2.0, wallSd, 0, 0)
      -- Farbstreifen an Hallenwaenden
      r3d.add_quad(2.5,24,z0, 2.5,24,z1, 2.5,18,z1, 2.5,18,z0, bc, 240, 0)
      r3d.add_quad(357.5,24,z1, 357.5,24,z0, 357.5,18,z0, 357.5,18,z1, bc, 240, 0)
      r3d.add_quad(a0,24,397.5, a1,24,397.5, a1,18,397.5, a0,18,397.5, bc, 240, 0)
    end

    -- Bunte Supermarkt-Warenregale in der Hallenmitte (3 Ebenen Warenfarben)
    local function addGroceryShelf(x0, z0, x1, z1, topY)
      r3d.add_box(x0, 0.0, z0, x1, topY, z1, shelfC, shelfC, shelfC, shelfDk, 220, 61, 0)
      r3d.add_box(x0 - 0.3, topY - 2.5, z0 - 0.3, x1 + 0.3, topY, z1 + 0.3, gfx.rgb(239,68,68), gfx.rgb(220,38,38), gfx.rgb(239,68,68), shelfDk, 200, 61, 0)
      r3d.add_box(x0 - 0.2, 6.0, z0 - 0.2, x1 + 0.2, 10.5, z1 + 0.2, gfx.rgb(245,158,11), gfx.rgb(245,158,11), gfx.rgb(250,204,21), shelfDk, 180, 60, 0)
      r3d.add_box(x0 - 0.2, 13.0, z0 - 0.2, x1 + 0.2, 17.5, z1 + 0.2, gfx.rgb(34,197,94), gfx.rgb(59,130,246), gfx.rgb(34,197,94), shelfDk, 180, 60, 0)
    end
    addGroceryShelf(198.0, 128.0, 224.0, 242.0, 22.0)
    addGroceryShelf(296.0, 152.0, 312.0, 290.0, 22.0)
    addGroceryShelf(140.0, 286.0, 210.0, 326.0, 21.0)

    -- Kassen-Theken unter den gruenen Ampeln am Start
    if R3H.spr.smCheckout then
      for _, p in ipairs({ {166, 126}, {194, 126}, {166, 174}, {194, 174}, {166, 212}, {194, 212} }) do
        r3d.add_box(p[1] - 3.2, 0.0, p[2] - 4.5, p[1] + 3.2, 3.0, p[2] + 4.5, shelfC, shelfSd, gfx.rgb(239,68,68), shelfDk, 145, 61, 0)
        R3H.addProp(R3H.spr.smCheckout, p[1], 3.0, p[2], 5.5, 130.0, (p[1] > 180))
      end
    end
    if R3H.spr.smCans then
      for _, p in ipairs({ {212, 262}, {254, 246}, {262, 212}, {262, 152}, {102, 86}, {74, 62} }) do
        local py = (p[1] < 130) and 24.0 or 0.0
        R3H.addProp(R3H.spr.smCans, p[1], py, p[2], 8.2, 120.0, false)
      end
    end
    if R3H.spr.smFish then
      for _, p in ipairs({ {316, 160}, {316, 208}, {316, 256}, {162, 34}, {196, 34} }) do
        R3H.addProp(R3H.spr.smFish, p[1], 0.0, p[2], 7.4, 135.0, (p[1] > 280))
      end
    end
    if R3H.spr.smFridge then
      for _, p in ipairs({ {242, 372}, {194, 372}, {144, 372}, {94, 362}, {52, 336} }) do
        R3H.addProp(R3H.spr.smFridge, p[1], 0.0, p[2], 9.2, 145.0, false)
      end
    end
    if R3H.spr.smBoxes then
      for _, p in ipairs({ {22, 264}, {50, 246}, {24, 212}, {52, 192}, {26, 164} }) do
        R3H.addProp(R3H.spr.smBoxes, p[1], 0.0, p[2], 8.5, 130.0, false)
      end
    end
    if R3H.spr.smCone then
      for _, p in ipairs({ {262, 54}, {252, 92}, {214, 78}, {168, 66} }) do
        R3H.addProp(R3H.spr.smCone, p[1], 0.0, p[2], 4.2, 105.0, false)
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
    if r3d.set_fog then r3d.set_fog(42.0, 0.25, 216) end
    if r3d.finalize then r3d.finalize() end
  end
end
