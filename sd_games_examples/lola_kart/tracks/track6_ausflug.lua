return function(G)
  local C, R3H = G.C, G.R3H
  local floor, max, abs = math.floor, math.max, math.abs

  -- Abkuerzungen (1 bis 3 Pfoten) und Rundenevents:
  --   1 Pfote:  RUTSCHE       ueber das Klettergeruest neben dem Sandkasten
  --   2 Pfoten: GARAGENKLAPPE innen um die Kurve und durch die Katzenklappe in die Tiefgarage
  --   3 Pfoten: BAUMSTAMM     schmal ueber den Fluss statt ueber Schanze und Uferstrasse
  --   Mitte:  Regen, die linke Haelfte der Flussbruecke steht unter Wasser
  --   Finale: das Garagentor geht auf und zu, die Katzenklappe daneben geht immer
  local K6 = {}
  G.K6 = K6
  local GARAGE_SEG = 384            -- hier beginnt die Decke der Tiefgarage
  local GATE_H = 6.0                -- Hoehe des Garagentors
  local FLAP_TOP = 5.7              -- Oberkante der Katzenklappe samt Balken
  local DIG_IN = { 360, GARAGE_SEG }   -- offene Einfahrt: ab hier liegt die Fahrbahn unter der Wiese, bis zur Stirnwand
  local DIG_OUT = { 428, 441 }         -- offene Ausfahrt: vom Ende der Decke, bis die Fahrbahn wieder oben ist
  local BANK = 1.3                  -- Randstein und Boeschung neben der Fahrbahn: dort beginnt die Wiese

  --- Punkt quer zur Strecke
  local function across(s, off) return s.wx + s.rx * off, s.wz + s.rz * off end

  --- Rand der offenen Einfahrt als Vieleck { {x, z} }: links die Boeschung, rechts die Aussenseite der Garagenklappe.
  local function digInOutline(segs)
    local pts, flap = {}, K6.flap.segs
    for i = DIG_IN[1], DIG_IN[2] do pts[#pts + 1] = { across(segs[i], -(segs[i].hw + BANK)) } end
    pts[#pts + 1] = { across(segs[GARAGE_SEG], segs[GARAGE_SEG].hw + 8.0) }        -- Ende der Stirnwand
    for i = GARAGE_SEG - 3, DIG_IN[1] - 1, -1 do pts[#pts + 1] = { across(flap[i], flap[i].hw + 0.5) } end
    return pts
  end

  --- So weit neben der Fahrbahnkante steht die Wand der Ausfahrt (side: -1 links, 1 rechts): unten breit wie die Garage,
  -- oben eng am Randstein. Links holt sie weiter aus, weil die Kamera in der Linkskurve dort hinter dem Kart herfaehrt.
  local DIG_WIDE = 6.4
  local function digOutBank(i, side)
    local last = DIG_OUT[2] - 1
    if side > 0 then return BANK + (DIG_WIDE - BANK) * G.clamp((last - i) / (last - DIG_OUT[1]), 0, 1) end
    return math.min(DIG_WIDE + (i - DIG_OUT[1]) * 0.7, 8.5, BANK + max(0, last - i) * 2.4)
  end

  --- Rand der offenen Ausfahrt
  local function digOutOutline(segs)
    local pts = {}
    for i = DIG_OUT[1], DIG_OUT[2] do pts[#pts + 1] = { across(segs[i], -(segs[i].hw + digOutBank(i, -1))) } end
    for i = DIG_OUT[2], DIG_OUT[1], -1 do pts[#pts + 1] = { across(segs[i], segs[i].hw + digOutBank(i, 1)) } end
    return pts
  end

  --- Von wo bis wo reicht das Vieleck auf der Geraden "Koordinate axis = at"? nil = gar nicht
  local function spanAt(pts, axis, at)
    local lo, hi
    for k = 1, #pts do
      local a, b = pts[k], pts[k % #pts + 1]
      local d = b[axis] - a[axis]
      if d ~= 0 and (at - a[axis]) * (at - b[axis]) <= 0 then
        local v = a[3 - axis] + (b[3 - axis] - a[3 - axis]) * (at - a[axis]) / d
        lo, hi = math.min(lo or v, v), max(hi or v, v)
      end
    end
    return lo, hi
  end

  --- Wiese im Rechteck x0..x1, z0..z1, ausgespart bleibt das Vieleck. Sie wird in Streifen quer zu `axis` gelegt
  -- (1 = x, 2 = z), damit sie der Kante folgt; das Vieleck darf jeden Streifen nur einmal schneiden.
  local function lawnAround(pts, axis, x0, z0, x1, z1, col, tex, dist)
    local a0, a1, b0, b1 = x0, x1, z0, z1
    if axis == 2 then a0, a1, b0, b1 = z0, z1, x0, x1 end
    local function strip(p, q, p0, p1, q0, q1)       -- Trapez: bei a = p von p0 bis p1, bei a = q von q0 bis q1
      if p1 - p0 < 0.01 and q1 - q0 < 0.01 then return end
      q1 = max(q1, q0 + 0.05)                        -- aus Nullbreite laesst sich keine Richtung bestimmen
      local along, wide = (q - p) * 0.06, (p1 - p0 + q1 - q0) * 0.03
      if axis == 1 then G.R3H.addQuadTex(p, 0, p1, q, 0, q1, q, 0, q0, p, 0, p0, col, dist, 1, tex, along, wide)
      else G.R3H.addQuadTex(q0, 0, q, q1, 0, q, p1, 0, p, p0, 0, p, col, dist, 1, tex, wide, along) end
    end
    local cuts = { a0, a1 }
    for _, p in ipairs(pts) do if p[axis] > a0 and p[axis] < a1 then cuts[#cuts + 1] = p[axis] end end
    table.sort(cuts)
    local p = a0
    for _, q in ipairs(cuts) do
      if q - p > 0.5 or (q == a1 and q > p) then
        local lo0, hi0 = spanAt(pts, axis, p + 0.001)
        local lo1, hi1 = spanAt(pts, axis, q - 0.001)
        if lo0 or lo1 then
          lo0, hi0, lo1, hi1 = lo0 or lo1, hi0 or lo1, lo1 or lo0, hi1 or lo0
          local function lim(v) return G.clamp(v, b0, b1) end
          strip(p, q, b0, lim(lo0), b0, lim(lo1))
          strip(p, q, lim(hi0), b1, lim(hi1), b1)
        else strip(p, q, b0, b1, b0, b1) end
        p = q
      end
    end
  end

  local function addRoutes(segs)
    --- Punkt neben der Hauptstrecke auf deren Hoehe
    local function beside(i, off, up)
      local s = segs[i]
      return { s.wx + s.rx * off, s.wz + s.rz * off, s.wy + (up or 0) }
    end
    K6.slide = G.ROUTES.add({
      name = "Rutsche", paws = 1, from = 121, to = 150, side = -1, hw = 3.4, walls = true,
      -- Erst flach um die Ecke des Sandkastens, hinauf geht es neben der Hauptstrecke
      pts = { { 87.6, 160.2, 0.0 }, { 81.0, 154.2, 0.25 }, { 78.0, 145, 3.0 }, { 77, 132, 5.8 }, { 77, 117, 1.4 }, { 77.5, 109, 0.0 } },
      archUp = 2.2, boosts = { 141 }, winTxt = "HUIII! RUTSCHEN GEHT IMMER!",
    })
    K6.log = G.ROUTES.add({
      name = "Baumstamm", paws = 3, from = 190, to = 244, side = 1, hw = 2.7,
      pts = { { 251, 88, 2.6 }, { 259, 77, 4.5 }, { 261, 63, 4.7 }, { 260, 49, 4.7 }, { 257, 36, 4.4 }, { 249, 25, 1.6 } },
      endBoost = 1.2, winTxt = "BALANCIERT WIE EIN EICHHOERNCHEN!",
    })
    K6.flap = G.ROUTES.add({
      name = "Garagenklappe", paws = 2, from = 348, to = 394, side = 1, hw = 3.1, walls = true, task = "miau", gate = GARAGE_SEG,
      pts = { beside(355, 9.5), beside(362, 10.8), beside(370, 11.2), beside(377, 10.4), beside(GARAGE_SEG, 9.2), beside(389, 8.0) },
      boosts = { 360, 388 }, winTxt = "SCHNELLER ALS JEDES GARAGENTOR!",
    })
  end

  --- Stirnwand der Tiefgarage: Oeffnung fuer das grosse Tor, rechts daneben die Katzenklappe.
  local function buildGarageFront(segs, col, colDk)
    local s = segs[GARAGE_SEG]
    local w, o = s.hw + 6.5, s.hw + 0.4
    local function panel(u0, u1, y0, y1, c)
      r3d.add_quad(s.wx + s.rx * u0, y1, s.wz + s.rz * u0, s.wx + s.rx * u1, y1, s.wz + s.rz * u1,
                   s.wx + s.rx * u1, y0, s.wz + s.rz * u1, s.wx + s.rx * u0, y0, s.wz + s.rz * u0, c, 200, 1)
    end
    local floorY = s.wy
    panel(-w, -o, floorY, 0, col)                              -- links zu
    panel(-o, o, floorY + GATE_H + 0.1, 0, colDk)              -- Sturz ueber dem Tor
    panel(o, w + 1.5, floorY + FLAP_TOP, 0, col)               -- ueber der Klappe
    for _, u in ipairs({ -o, o }) do
      local x, z = s.wx + s.rx * u, s.wz + s.rz * u
      r3d.add_box(x - 0.35, floorY, z - 0.35, x + 0.35, floorY + GATE_H + 0.4, z + 0.35, C.amber, C.amber, C.padDark, C.padDark, 190, 61, 0)
    end
  end

  --- Waende der offenen Einfahrt und Ausfahrt bis hinauf zur Wiese
  local function buildDigWalls(segs, col, under)
    local flap = K6.flap.segs
    for i = DIG_IN[1] - 1, GARAGE_SEG - 4 do                   -- Aussenseite der Garagenklappe
      local a, b = flap[i], flap[i + 1]
      local ax, az = across(a, a.hw + 0.45)
      local bx, bz = across(b, b.hw + 0.45)
      r3d.add_quad(ax, 0.02, az, bx, 0.02, bz, bx, b.wy - 0.4, bz, ax, a.wy - 0.4, az, col, 200, 1)
    end
    for i = DIG_OUT[1], DIG_OUT[2] - 1 do                      -- Ausfahrt, beide Seiten
      local a, b = segs[i], segs[i + 1]
      for side = -1, 1, 2 do
        local ax, az = across(a, side * (a.hw + digOutBank(i, side) + 0.02))
        local bx, bz = across(b, side * (b.hw + digOutBank(i + 1, side) + 0.02))
        r3d.add_quad(ax, 0.02, az, bx, 0.02, bz, bx, b.wy - 0.1, bz, ax, a.wy - 0.1, az, col, 200, 1)
      end
    end
    local s = segs[DIG_OUT[1]]                                 -- Sturz am Ende der Decke
    local ax, az = across(s, -(s.hw + 6.7))
    local bx, bz = across(s, s.hw + 6.7)
    r3d.add_quad(ax, 0, az, bx, 0, bz, bx, -2.3, bz, ax, -2.3, az, under, 200, 1)
  end

  local function paintRoutes(segs, pal)
    local TEX = R3H.TEX
    -- Rutsche: Holzrampe hinauf, rote Rutschbahn hinunter, Stuetzen darunter
    G.ROUTES.paint(K6.slide, { col = function(i) return (i >= 139) and C.red or pal.wood end,
                               tex = function(i) return (i < 139) and TEX.WOOD or nil end, edge = C.amber, edge2 = C.blue,
                               turbo = TEX.TURBO, wall = { h = 1.1, col = C.amber }, thick = 0.9, foot = 2.6, side = pal.woodDk })
    G.ROUTES.paint(K6.log, { col = pal.wood, tex = TEX.WOOD, edge = pal.woodDk, lift = 0.40 })
    G.ROUTES.paint(K6.flap, { col = pal.conc, tex = TEX.CONCRETE, edge = C.padCyan, edge2 = C.white, lift = 0.62, turbo = TEX.TURBO,
                              wall = { h = 1.6, col = pal.conc } })
    for _, rt in ipairs({ K6.slide, K6.log }) do
      for i = rt.from + 2, rt.to - 2, (rt == K6.slide) and 4 or 1 do
        local a, b = rt.segs[i], rt.segs[i + 1]
        if rt == K6.slide and a.wy > 1.5 then
          for side = -1, 1, 2 do
            local x, z = a.wx + a.rx * (a.hw - 0.2) * side, a.wz + a.rz * (a.hw - 0.2) * side
            local free = true                          -- keine Stuetze auf der Fahrbahn der Hauptstrecke
            for k = rt.from - 12, rt.to + 12 do
              local m = segs[k]
              if m and (m.wx - x) ^ 2 + (m.wz - z) ^ 2 < (m.hw + 1.4) ^ 2 and m.wy < a.wy then free = false break end
            end
            if free then r3d.add_box(x - 0.3, 0, z - 0.3, x + 0.3, a.wy + 0.2, z + 0.3, C.blue, C.blue, C.blue, C.blue, 150, 60, 0) end
          end
        elseif rt == K6.log and a.apart > 0.5 then
          -- runder Bauch des Stamms: zwei schraege Seiten bis zur Unterkante
          for side = -1, 1, 2 do
            local h = a.hw + 0.45
            local x0, z0, x1, z1 = a.wx + a.rx * h * side, a.wz + a.rz * h * side, b.wx + b.rx * h * side, b.wz + b.rz * h * side
            local c = (floor(i / 2) % 3 == 0) and pal.woodDk or pal.woodB
            r3d.add_quad(x1, b.wy + 0.48, z1, x0, a.wy + 0.48, z0, a.wx, max(-1.4, a.wy - 3.2), a.wz, b.wx, max(-1.4, b.wy - 3.2), b.wz, c, 190, 1)
          end
        end
      end
    end
    buildGarageFront(segs, pal.wall, pal.conc)
    buildDigWalls(segs, pal.conc, pal.concDk)
  end

  local function planEvents()
    local EV = G.EVENTS
    EV.plan({
      mid = {
        say = "Hochwasser! Auf der Bruecke rechts halten!",
        run = function()
          EV.rain = true
          EV.setFlood({ from = 303, to = 326, side = -1, hitTxt = "BLUBB! WASSER IM AUSPUFF!" })
        end,
        stop = function() EV.rain, EV.flood = false, nil end,
      },
      final = {
        say = "Das Garagentor spinnt! Ab durch die Klappe!",
        sayShort = "Regen und ein Garagentor, das spinnt!",
        run = function() EV.setDoor({ seg = GARAGE_SEG, h = GATE_H, open = 3.4, shut = 1.3, waitTxt = "TOR ZU! GLEICH GEHT ES WIEDER AUF!" }) end,
      },
    })
  end

  function K6.drawDecorScreen(now)
    if G.EVENTS.rain then G.EVENTS.drawRain(now) end
  end

  function G.buildOuting3D()
    G.use3d = true
    G.roadTop = 0.45
    G.SEG_LEN = 480
    G.NUM_SEGS = 480
    G.TRACK_LEN = G.NUM_SEGS * G.SEG_LEN
    G.boxSegs = { 16, 62, 108, 154, 198, 250, 294, 334, 382, 424, 456 }
    if r3d.set_res then r3d.set_res(G.res3dMode) end
    r3d.clear()
    G.M3.applySun(G.TRACKS[G.trackIdx])
    R3H.initTextures("outing")
    local TEX = R3H.TEX
    -- Sichtgrenzen fuer Boden und Garage: nur das Tab5 spart in der Ferne, sonst klafft dort bei kurzer Sichtweite ein Loch
    local groundDist, tunnelDist = G.pipeAvail and 230 or 0, G.pipeAvail and 120 or 260
    R3H.props = {}
    if r3d.set_sky_pano and R3H.spr.pano6 then
      r3d.set_sky_pano(R3H.spr.pano6, C.skyTop6 or gfx.rgb(88,162,238), C.lawnBot6 or gfx.rgb(84,148,58), 0.02)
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

    local cps = {
      -- Sektor 1 (1..4): Balkon-Start/Ziel
      { 214.0,  24.0, 346.0, 7.1 },
      { 192.0,  24.0, 346.0, 7.2 },
      { 168.0,  24.0, 346.0, 7.2 },
      { 144.0,  24.0, 345.0, 6.8 },
      -- Sektor 2 (5..8): Katzenleiter-Gleiterflug
      { 130.0,  23.0, 326.0, 6.0 },
      { 126.0,  18.0, 298.0, 6.0 },
      { 126.0,   9.5, 268.0, 6.2 },
      { 128.0,   0.0, 240.0, 6.8 },
      -- Sektor 3 (9..14): Wohnanlage & Gruenstueck
      { 148.0,   0.0, 222.0, 7.2 },
      { 170.0,   0.0, 206.0, 7.3 },
      { 172.0,   0.0, 186.0, 7.2 },
      { 152.0,   0.0, 172.0, 7.0 },
      { 120.0,   0.0, 170.0, 6.8 },
      {  88.0,   0.0, 168.0, 6.5 },
      -- Sektor 4 (15..20): Spielplatz-Schleife
      {  66.0,   0.0, 150.0, 6.2 },
      {  64.0,   0.0, 122.0, 6.2 },
      {  82.0,   0.0,  96.0, 6.2 },
      { 118.0,   0.0,  90.0, 6.3 },
      { 156.0,   0.0,  92.0, 6.4 },
      { 196.0,   0.0,  96.0, 6.4 },
      -- Sektor 5 (21..32): Fluss-Anlauf -> Sprungluecke -> Suedufer-Drift
      { 234.0,   1.2,  96.0, 6.2 },
      { 266.0,   6.5,  90.0, 6.0 },
      { 282.0,  12.2,  76.0, 6.0 },
      { 282.0,  14.5,  56.0, 6.2 },
      { 280.0,   7.0,  36.0, 6.5 },
      { 266.0,   0.0,  20.0, 6.8 },
      { 238.0,   0.0,  16.0, 6.8 },
      { 194.0,   0.0,  14.0, 6.9 },
      { 146.0,   0.0,  14.0, 6.9 },
      {  98.0,   0.0,  16.0, 6.8 },
      {  54.0,   0.0,  22.0, 6.4 },
      {  30.0,   0.0,  34.0, 5.6 },
      -- Sektor 6 (33..39): Bogenbruecke -> Westweg -> Tiefgarage-Zufahrt
      {  24.0,   4.0,  48.0, 5.1 },
      {  24.0,   8.5,  60.0, 5.1 },
      {  24.0,   4.0,  72.0, 5.1 },
      {  24.0,   0.0,  98.0, 6.2 },
      {  24.0,   0.0, 134.0, 6.4 },
      {  24.0,   0.0, 170.0, 6.4 },
      {  30.0,   0.0, 198.0, 6.0 },
      -- Sektor 7 (40..46): Garagen-Trog & Duplex-Tunnel
      {  46.0,  -3.5, 216.0, 5.8 },
      {  72.0, -10.0, 230.0, 5.6 },
      { 106.0, -14.0, 238.0, 5.5 },
      { 146.0, -14.0, 244.0, 5.5 },
      { 184.0, -14.0, 250.0, 5.5 },
      { 218.0, -14.0, 260.0, 5.5 },
      { 242.0, -14.0, 276.0, 5.5 },
      -- Sektor 8 (47..51): Ausfahrtsrampe -> Luecke -> Balkon
      { 260.0,  -7.8, 298.0, 5.8 },
      { 268.0,   2.2, 322.0, 6.0 },
      { 266.0,  13.5, 344.0, 6.2 },
      { 254.0,  22.0, 348.0, 6.5 },
      { 239.0,  25.5, 347.0, 6.8 },
    }

    local m = #cps
    local segs = {}
    G.segs = segs
    G.boxRespawn = {}
    G.vacuums = {}
    G.dynObs = {}
    R3H.jumps = {
      [1] = { respawnSeg = 22,  minSpd = 0.00, landHalfX = 1.28, missTxt = "Daneben! Zurueck auf den Balkon!" },
      [2] = { respawnSeg = 192, minSpd = 0.56, landHalfX = 1.28, missTxt = "Platsch! Zurueck zur Fluss-Rampe!" },
      [3] = { respawnSeg = 434, minSpd = 0.64, landHalfX = 1.26, missTxt = "Zu kurz! Zurueck vor die Rampe!" },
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
      -- Die Kurve durch die Stuetzpunkte schwingt nach dem Gefaelle kurz unter die Wiese: dort bleibt es eben
      if i >= 62 and i <= 360 then wy = max(wy, 0) end
      local zId, tun = 1, 0
      if i <= 34 then zId = 1
      elseif i <= 68 then zId = 2
      elseif i <= 128 then zId = 3
      elseif i <= 188 then zId = 4
      elseif i <= 296 then zId = 5
      elseif i <= 362 then zId = 6
      elseif i <= 432 then
        zId = 7
        if i >= 384 and i <= 426 and wy <= -10.5 then tun = 3 end
      else zId = 8 end
      segs[i] = {
        wx = G.clamp(wx, 10.0, 370.0),
        wy = wy,
        wz = G.clamp(wz, 8.0, 410.0),
        hw = G.clamp(hw, 4.8, 7.5),
        tx = 0, ty = 0, tz = 1, rx = 1, rz = 0, yaw = 0,
        ds = 4.8, dYaw = 0,
        curve = 0, y = wy * 25.0,
        propL = 0, propR = 0,
        boost = false, boostLane = 0,
        puddle = false, puddleLane = 0,
        jumpRamp = false, rampLane = 0,
        glide = false, gap = false, jumpId = nil, launchBoost = false,
        hasBoxes = false, zone = zId, tunnel = tun,
      }
    end

    -- Gleiter-Spruenge: Flugphasen, davor ein echter Absprung-Keil (Kicker) statt flachem Turbo-Streifen.
    -- Muss vor der Tangentenberechnung passieren, weil der Keil die Hoehen aendert.
    for i = 36, 61 do segs[i].glide = true; segs[i].gap = true; segs[i].jumpId = 1 end
    for i = 208, 230 do segs[i].glide = true; segs[i].gap = true; segs[i].jumpId = 2 end
    for i = 464, 475 do segs[i].glide = true; segs[i].gap = true; segs[i].jumpId = 3 end
    local Kicker = game.load_module("tracks/jump_kicker.lua")
    local kicks = {
      Kicker.shape(segs, G.NUM_SEGS, { start = 27, lip = 33, height = 4.0, fade = 8, jumpId = 1 }),   -- Balkon
      Kicker.shape(segs, G.NUM_SEGS, { start = 200, lip = 206, height = 3.5, fade = 8, jumpId = 2 }), -- Fluss
      Kicker.shape(segs, G.NUM_SEGS, { start = 457, lip = 462, height = 3.5, fade = 6, jumpId = 3 }), -- Balkon-Sprung
    }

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

      -- Waende fuer 3D-Kollisionen (Tunnel, Garagentrog, Bruecke, Balkon-Hauswand)
      if cur.tunnel == 3 or (cur.wy < 0.2 and cur.tunnel == 0) then
        cur.wallL, cur.wallR = 1.05, 1.05
      elseif i >= 304 and i <= 326 then
        cur.wallL, cur.wallR = 1.06, 1.06
      elseif i <= 24 then
        cur.wallR = 1.06
      end
    end
    for i = 1, G.NUM_SEGS do
      local nxt = segs[(i % G.NUM_SEGS) + 1]
      local dYaw = wrapAngle(nxt.yaw - segs[i].yaw)
      segs[i].dYaw = dYaw
      segs[i].curve = G.clamp(dYaw * 24.0, -4.4, 4.4)
    end
    if r3d and r3d.set_track_spline then r3d.set_track_spline(segs, G.SEG_LEN) end
    addRoutes(segs)
    planEvents()

    for _, bi in ipairs(G.boxSegs) do segs[bi].hasBoxes = true end
    for _, bs in ipairs({
      {12, 0.0}, {74, -0.22}, {122, 0.25}, {170, 0.0}, {198, 0.0},
      {264, 0.20}, {314, 0.0}, {404, -0.20}, {440, 0.0}, {450, 0.0}, {458, 0.0},
    }) do
      segs[bs[1]].boost = true; segs[bs[1]].boostLane = bs[2]
    end
    for _, ps in ipairs({ {98, -0.35}, {146, 0.30}, {278, 0.32}, {348, -0.28} }) do
      segs[ps[1]].puddle = true; segs[ps[1]].puddleLane = ps[2]
    end

    G.dynObs = {
      { kind = "mower",     seg = 84,  z =  83.5 * G.SEG_LEN, amp = 0.72, spd = 1.35, phase = 0.2, low = false, hitTxt = "Vorsicht, Maeh-Roboter!",          okTxt = "Schnipp-Schnapp umkurvt!",        alertedLap = 0 },
      { kind = "ball",      seg = 116, z = 115.5 * G.SEG_LEN, amp = 0.78, spd = 2.05, phase = 1.4, low = true,  hitTxt = "Boing! Vom Fussball gestoppt!",    okTxt = "Sauber am Ball vorbei!",          alertedLap = 0 },
      { kind = "sandball",  seg = 160, z = 159.5 * G.SEG_LEN, amp = 0.70, spd = 1.55, phase = 2.6, low = true,  hitTxt = "Huch, Riesen-Sandball!",           okTxt = "Spielplatz-Slalom!",              alertedLap = 0 },
      { kind = "beetle",    seg = 186, z = 185.5 * G.SEG_LEN, amp = 0.68, spd = 1.85, phase = 0.9, low = true,  hitTxt = "Autsch! Frecher Garten-Kaefer!",   okTxt = "Ueber den Kaefer gehuepft!",      alertedLap = 0 },
      { kind = "ducks",     seg = 330, z = 329.5 * G.SEG_LEN, amp = 0.76, spd = 0.85, phase = 3.1, low = false, hitTxt = "Quak! Entenfamilie hat Vorfahrt!", okTxt = "Entenfamilie brav vorbeigelassen!", alertedLap = 0 },
      { kind = "garageCar", seg = 404, z = 403.5 * G.SEG_LEN, amp = 0.56, spd = 0.95, phase = 0.5, low = false, hitTxt = "Vorsicht, Duplex-Ausparker!",      okTxt = "Am Ausparker vorbei!",            alertedLap = 0 },
    }

    local lawnA    = gfx.rgb(104, 174,  76)
    local lawnB    = gfx.rgb( 92, 162,  66)
    local meadowA  = gfx.rgb(118, 186,  82)
    local meadowB  = gfx.rgb(102, 172,  72)
    local wallLt   = gfx.rgb(236, 234, 228)
    local wallSd   = gfx.rgb(206, 204, 198)
    local roofBrn  = gfx.rgb(118,  86,  74)
    local roofBrnD = gfx.rgb( 92,  66,  56)
    local roofRed  = gfx.rgb(176,  82,  64)
    local roofRedD = gfx.rgb(142,  64,  50)
    local roofGry  = gfx.rgb( 84,  92, 104)
    local woodA    = gfx.rgb(186, 134,  78)
    local woodB    = gfx.rgb(154, 108,  60)
    local woodDk   = gfx.rgb(112,  76,  42)
    local hedgeC   = gfx.rgb( 52, 118,  48)
    local hedgeT   = gfx.rgb( 68, 138,  58)
    local concA    = gfx.rgb( 78,  86,  98)
    local concB    = gfx.rgb( 64,  72,  84)
    local concDk   = gfx.rgb( 46,  52,  62)
    local steelC   = gfx.rgb(142, 152, 166)
    local waterA   = gfx.rgb( 48, 148, 224)
    local waterB   = gfx.rgb( 76, 176, 242)
    local sandC    = gfx.rgb(236, 206, 132)

    local Z6_PAL = {
      [1] = { rA = gfx.rgb(198,194,186), rB = gfx.rgb(184,180,172), cA = gfx.rgb(220,38,38),   cB = gfx.rgb(248,250,252), ln = C.amber,    pad = C.padCyan },
      [2] = { rA = woodA,                rB = woodB,                cA = woodDk,               cB = C.amber,              ln = C.amber,    pad = C.padCyan },
      [3] = { rA = gfx.rgb(116,126,138), rB = gfx.rgb(104,114,126), cA = gfx.rgb(248,250,252), cB = gfx.rgb(34,197,94),   ln = C.white,    pad = C.padCyan },
      [4] = { rA = gfx.rgb(168,136, 98), rB = gfx.rgb(152,122, 86), cA = C.amber,              cB = C.red,                ln = C.white,    pad = C.gold    },
      [5] = { rA = gfx.rgb(122,134,146), rB = gfx.rgb(108,120,132), cA = C.padCyan,            cB = C.white,              ln = C.gold,     pad = C.padCyan },
      [6] = { rA = gfx.rgb(164,128, 92), rB = gfx.rgb(148,114, 80), cA = C.white,              cB = C.blue,               ln = C.white,    pad = C.padCyan },
      [7] = { rA = concA,                rB = concB,                cA = C.amber,              cB = concDk,               ln = C.padCyan,  pad = C.amber   },
      [8] = { rA = gfx.rgb(110,120,134), rB = gfx.rgb( 96,106,120), cA = C.orange,             cB = C.amber,              ln = C.gold,     pad = C.gold    },
    }

    for i = 1, G.NUM_SEGS do
      local s0 = segs[i]
      local s1 = segs[(i % G.NUM_SEGS) + 1]
      local hw0, hw1 = s0.hw, s1.hw
      local y0, y1 = s0.wy + 0.45, s1.wy + 0.45
      local l0x, l0z = s0.wx - s0.rx * hw0, s0.wz - s0.rz * hw0
      local r0x, r0z = s0.wx + s0.rx * hw0, s0.wz + s0.rz * hw0
      local l1x, l1z = s1.wx - s1.rx * hw1, s1.wz - s1.rz * hw1
      local r1x, r1z = s1.wx + s1.rx * hw1, s1.wz + s1.rz * hw1
      local zp = Z6_PAL[s0.zone] or Z6_PAL[3]
      local odd = ((math.floor(i / 2)) % 2 == 0)
      local roadCol = odd and zp.rA or zp.rB
      if i <= 3 then roadCol = (i % 2 == 0) and C.white or C.padDark end
      if s0.glide then roadCol = odd and gfx.rgb(56, 189, 248) or gfx.rgb(14, 165, 233) end
      -- Holzsteg (Zone 2): jede zweite Bohle dunkel. Frueher lag dafuer ein zweites Viereck
      -- ueber 85 % der Fahrbahn (doppelte Flaeche); jetzt traegt der Belag selbst die Farbe.
      local plank = (s0.zone == 2) and (i % 2 == 0) and i > 3 and not s0.glide
      if plank then roadCol = woodDk end
      if not s0.gap then
        if i <= 3 then
          r3d.add_quad(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, roadCol, 175, 1)
        else
          local rTex = TEX.ASPHALT
          if s0.zone == 2 or s0.zone == 4 or s0.zone == 6 then rTex = TEX.WOOD
          elseif s0.zone == 7 then rTex = TEX.CONCRETE end
          R3H.addQuadTex(l1x,y1,l1z, r1x,y1,r1z, r0x,y0,r0z, l0x,y0,l0z, roadCol, 175, 1, rTex, 1.0, 1.0)
        end

        if s0.zone == 2 then
          -- Bohlen sind schon im Belag eingefaerbt (siehe `plank`), keine Mittellinie auf dem Steg
        elseif i % 2 == 0 and i > 4 then
          local dw = 0.28
          r3d.add_quad(s1.wx-s1.rx*dw,y1+0.06,s1.wz-s1.rz*dw, s1.wx+s1.rx*dw,y1+0.06,s1.wz+s1.rz*dw, s0.wx+s0.rx*dw,y0+0.06,s0.wz+s0.rz*dw, s0.wx-s0.rx*dw,y0+0.06,s0.wz-s0.rz*dw, zp.ln, 100, 1)
        end

        local cw = 0.72
        local ch = (s0.zone == 1 or i <= 61 or (i >= 304 and i <= 326)) and 0.95 or 0.36
        local cuCol = ((math.floor(i / 2)) % 2 == 0) and zp.cA or zp.cB
        local lo0x, lo0z = l0x - s0.rx * cw, l0z - s0.rz * cw
        local ro0x, ro0z = r0x + s0.rx * cw, r0z + s0.rz * cw
        local lo1x, lo1z = l1x - s1.rx * cw, l1z - s1.rz * cw
        local ro1x, ro1z = r1x + s1.rx * cw, r1z + s1.rz * cw
        r3d.add_quad(lo1x,y1+ch,lo1z, l1x,y1,l1z, l0x,y0,l0z, lo0x,y0+ch,lo0z, cuCol, 100, 1)
        r3d.add_quad(r1x,y1,r1z, ro1x,y1+ch,ro1z, ro0x,y0+ch,ro0z, r0x,y0,r0z, cuCol, 100, 1)

        if s0.wy < 0.2 and s0.tunnel == 0 and i > 360 and i < DIG_OUT[1] - 1 then
          -- Boeschung hinter dem Randstein, sonst schaut man von aussen unter ihn
          local bw = 0.6
          r3d.add_quad(lo1x-s1.rx*bw,0.02,lo1z-s1.rz*bw, lo1x,y1+ch,lo1z, lo0x,y0+ch,lo0z, lo0x-s0.rx*bw,0.02,lo0z-s0.rz*bw, concB, 145, 1)
          r3d.add_quad(ro1x,y1+ch,ro1z, ro1x+s1.rx*bw,0.02,ro1z+s1.rz*bw, ro0x+s0.rx*bw,0.02,ro0z+s0.rz*bw, ro0x,y0+ch,ro0z, concB, 145, 1)
        end

        if s0.wy < -0.4 then     -- Garagenboden zwischen Randstein und Wand
          local fw = (i >= DIG_OUT[1]) and 8.6 or 6.5
          r3d.add_quad(l1x-s1.rx*fw,y1-0.15,l1z-s1.rz*fw, l1x,y1,l1z, l0x,y0,l0z, l0x-s0.rx*fw,y0-0.15,l0z-s0.rz*fw, concA, tunnelDist + 25, 0)
          r3d.add_quad(r1x,y1,r1z, r1x+s1.rx*fw,y1-0.15,r1z+s1.rz*fw, r0x+s0.rx*fw,y0-0.15,r0z+s0.rz*fw, r0x,y0,r0z, concA, tunnelDist + 25, 0)
        end

        if (i % 8 == 0) and s0.wy > 2.0 and s0.zone == 8 then
          r3d.add_box(l0x - 0.5, 0.0, l0z - 0.5, l0x + 0.5, y0 - 0.1, l0z + 0.5, steelC, steelC, concDk, concDk, 165, 60, 0)
          r3d.add_box(r0x - 0.5, 0.0, r0z - 0.5, r0x + 0.5, y0 - 0.1, r0z + 0.5, steelC, steelC, concDk, concDk, 165, 60, 0)
        end
      elseif (i % 4 == 0) and s0.jumpId == 1 and i < 60 then   -- das letzte Brett steckte im Huegel der Landezone
        local lx0, lz0 = s0.wx - s0.rx * 2.4, s0.wz - s0.rz * 2.4
        local rx0, rz0 = s0.wx + s0.rx * 2.4, s0.wz + s0.rz * 2.4
        local ly = math.max(0.2, y0 - 3.6)
        local ly1 = math.max(0.2, y1 - 3.6)
        R3H.addQuadTex(lx0,ly1,s1.wz, rx0,ly1,s1.wz, rx0,ly,s0.wz, lx0,ly,s0.wz, woodA, 155, 1, TEX.WOOD, 1.0, 1.0)
      end

      if (i % 4 == 0) and (i < 62 or i > 360 or s0.wy > 4.5) and (math.abs(s0.dYaw) > 0.055 or s0.launchBoost) then
        local side = (s0.dYaw > 0) and -1 or 1
        local cx = s0.wx + s0.rx * (side * (hw0 + 1.8))
        local cz = s0.wz + s0.rz * (side * (hw0 + 1.8))
        local chCol = ((math.floor(i / 4)) % 2 == 0) and C.amber or C.orange
        G.SHAPES.curveSign(cx, cz, s0, y0 + 0.8, y0 + 3.4, 1.1, -side, chCol, 130)
      end

      if s0.tunnel == 3 and (i % 2 == 0) then
        local s2 = segs[((i + 1) % G.NUM_SEGS) + 1]
        local tw, tw2 = hw0 + 6.5, s2.hw + 6.5
        local ceilY = -2.2
        local tl0x, tl0z = s0.wx - s0.rx * tw, s0.wz - s0.rz * tw
        local tr0x, tr0z = s0.wx + s0.rx * tw, s0.wz + s0.rz * tw
        local tl1x, tl1z = s2.wx - s2.rx * tw2, s2.wz - s2.rz * tw2
        local tr1x, tr1z = s2.wx + s2.rx * tw2, s2.wz + s2.rz * tw2
        r3d.add_quad(tl0x, ceilY, tl0z, tr0x, ceilY, tr0z, tr1x, ceilY, tr1z, tl1x, ceilY, tl1z, concDk, tunnelDist, 1)
        r3d.add_quad(tl0x, ceilY, tl0z, tl1x, ceilY, tl1z, tl1x, y0 - 0.5, tl1z, tl0x, y0 - 0.5, tl0z, concB, tunnelDist, 1)
        r3d.add_quad(tr1x, ceilY, tr1z, tr0x, ceilY, tr0z, tr0x, y0 - 0.5, tr0z, tr1x, y0 - 0.5, tr1z, concB, tunnelDist, 1)
        if i % 8 == 0 then
          local nw = 2.6
          r3d.add_quad(s0.wx-s0.rx*nw, ceilY-0.18, s0.wz-s0.rz*nw, s0.wx+s0.rx*nw, ceilY-0.18, s0.wz+s0.rz*nw, s2.wx+s2.rx*nw, ceilY-0.18, s2.wz+s2.rz*nw, s2.wx-s2.rx*nw, ceilY-0.18, s2.wz-s2.rz*nw, C.white, 130, 3)
        end
        if i >= 376 and i <= 424 and (i % 12 == 0) then
          local carCols = { C.red, C.blue, C.amber, C.green, C.pink, C.white }
          for side = -1, (i == GARAGE_SEG) and -1 or 1, 2 do     -- rechts vorn ist die Katzenklappe
            local px = s0.wx + s0.rx * (side * (hw0 + 3.6))
            local pz = s0.wz + s0.rz * (side * (hw0 + 3.6))
            local cBotIdx = ((math.floor(i / 12) + (side > 0 and 2 or 0)) % 5) + 1
            local cTopIdx = ((math.floor(i / 12) + (side > 0 and 4 or 1)) % 5) + 1
            r3d.add_box(px - 2.4, y0 + 3.8, pz - 2.4, px + 2.4, y0 + 4.4, pz + 2.4, steelC, steelC, concDk, concDk, 115, 61, 0)
            if R3H.dupCars and R3H.dupCars[cBotIdx] then
              R3H.addProp(R3H.dupCars[cBotIdx], px, y0 + 0.1, pz, 2.6, 120.0, (side > 0))
              R3H.addProp(R3H.dupCars[cTopIdx], px, y0 + 4.4, pz, 2.6, 120.0, (side > 0))
            else
              local cBot, cTop = carCols[cBotIdx], carCols[cTopIdx]
              r3d.add_box(px - 1.9, y0 + 0.1, pz - 1.9, px + 1.9, y0 + 2.6, pz + 1.9, cBot, cBot, concDk, concDk, 115, 61, 0)
              r3d.add_box(px - 1.9, y0 + 4.4, pz - 1.9, px + 1.9, y0 + 6.9, pz + 1.9, cTop, cTop, concDk, concDk, 115, 61, 0)
            end
          end
        end
      end

      -- Boost-Chevrons (Gold-Orange) vs Wasser-Pfuetzen (Blau-Wellen)
      if (s0.boost or s0.launchBoost or s0.puddle) and not s0.gap then
        local ln = s0.boost and s0.boostLane or (s0.puddle and s0.puddleLane or 0.0)
        local halfSpan = s0.launchBoost and 0.72 or 0.36
        local pL, pR = ln - halfSpan, ln + halfSpan
        local m0lx, m0lz = s0.wx + s0.rx * (pL * hw0), s0.wz + s0.rz * (pL * hw0)
        local m0rx, m0rz = s0.wx + s0.rx * (pR * hw0), s0.wz + s0.rz * (pR * hw0)
        local m1lx, m1lz = s1.wx + s1.rx * (pL * hw1), s1.wz + s1.rz * (pL * hw1)
        local m1rx, m1rz = s1.wx + s1.rx * (pR * hw1), s1.wz + s1.rz * (pR * hw1)
        if s0.boost or s0.launchBoost then
          local mc = s0.launchBoost and C.gold or C.white
          R3H.addQuadTex(m1lx,y1+0.10,m1lz, m1rx,y1+0.10,m1rz, m0rx,y0+0.10,m0rz, m0lx,y0+0.10,m0lz, mc, 175, 3, TEX.TURBO, 1.0, 1.0)
        elseif not G.SHAPES.puddle(s0, s1, ln, y0 - s0.wy + 0.10, 165, { slot = TEX.PUDDLE, rim = gfx.rgb(56, 66, 82), hole = true }) then
          R3H.addQuadTex(m1lx,y1+0.10,m1lz, m1rx,y1+0.10,m1rz, m0rx,y0+0.10,m0rz, m0lx,y0+0.10,m0lz, C.white, 165, 3, TEX.PUDDLE, 1.2, 1.2)
        end
      end

      if i == 378 or i == 428 then
        local pTop = 12.5
        local gL = l0x - s0.rx * 2.2
        local gLz = l0z - s0.rz * 2.2
        local gR = r0x + s0.rx * 2.2
        local gRz = r0z + s0.rz * 2.2
        r3d.add_box(gL - 0.9, y0, gLz - 0.9, gL + 0.9, pTop, gLz + 0.9, C.amber, concB, concDk, concDk, 185, 61, 0)
        r3d.add_box(gR - 0.9, y0, gRz - 0.9, gR + 0.9, pTop, gRz + 0.9, C.amber, concB, concDk, concDk, 185, 61, 0)
        r3d.add_quad(gL, pTop, gLz, gR, pTop, gRz, gR, pTop - 2.2, gRz, gL, pTop - 2.2, gLz, (i == 378) and C.amber or C.padCyan, 185, 3)
      end

      if i == 2 then
        local archY = y0 + 12.0
        r3d.add_box(l0x - 1.0, y0, l0z - 1.0, l0x + 0.4, archY, l0z + 0.4, C.amber, C.pole, C.pole, concDk, 190, 61, 0)
        r3d.add_box(r0x - 0.4, y0, r0z - 0.4, r0x + 1.0, archY, r0z + 1.0, C.amber, C.pole, C.pole, concDk, 190, 61, 0)
        r3d.add_quad(l0x, archY, l0z, r0x, archY, r0z, r0x, archY - 2.4, r0z, l0x, archY - 2.4, l0z, C.orange, 190, 3)
      end
    end

    local watch = G.VERGE.watch()     -- ab hier merken, was neben der Strecke steht
    paintRoutes(segs, { wood = woodA, woodB = woodB, woodDk = woodDk, conc = concA, concDk = concDk, wall = wallSd })

    -- Haupthaus + Balkon + Terassentuer-Fenster + Gelaender
    R3H.addPitchedHouse(56.0, 362.0, 226.0, 404.0, 44.0, 13.5, wallLt, wallSd, concDk, roofBrn, roofBrnD, TEX.ROOF_BRN, "x", 260, 24.0)
    r3d.add_box(164.0, 24.5, 361.4, 206.0, 40.5, 362.2, C.white, wallSd, gfx.rgb(54,84,122), concDk, 200, 61, 0)
    r3d.add_box(184.2, 25.0, 361.0, 185.8, 40.0, 361.6, C.white, C.white, C.white, concDk, 160, 61, 0)
    R3H.addBoxTex(124.0, 21.5, 328.0, 232.0, 24.0, 364.0, wallSd, wallLt, wallSd, concDk, 260, 63, 0, TEX.TILES, TEX.TILES, 0.08)
    for _, px in ipairs({ 128.0, 162.0, 196.0, 224.0 }) do
      r3d.add_box(px, 0.0, 329.5, px + 3.5, 21.5, 333.0, wallSd, wallSd, concB, concDk, 190, 60, 0)
    end
    -- Balkon-Gelaenderpfosten & Handlauf (Katzenleiter-Absprung X=124..145 bleibt offen!)
    for _, rxp in ipairs({ 152.0, 178.0, 204.0, 228.0 }) do
      r3d.add_box(rxp - 0.6, 24.0, 329.0, rxp + 0.6, 28.2, 330.2, steelC, steelC, concDk, concDk, 175, 61, 0)
    end
    r3d.add_box(150.0, 27.6, 329.0, 230.0, 28.6, 330.2, wallLt, steelC, steelC, concDk, 185, 61, 0)
    for k = 0, 2 do G.NIGHT.chain(152 + k * 26, 30.6, 330, 178 + k * 26, 30.6, 330, 7, 1.0) end          -- Balkonparty
    G.NIGHT.window(174.5, 32.5, 361.4, "s", 17, 13, "cat")
    G.NIGHT.lamp(170, 30, 352, "warm", 1.2, 26)
    r3d.add_box(144.0, 24.0, 355.5, 160.0, 27.5, 361.5, gfx.rgb(30,64,132), gfx.rgb(24,48,104), gfx.rgb(36,76,154), concDk, 140, 61, 0)
    r3d.add_box(184.0, 24.0, 355.5, 196.0, 28.5, 361.5, wallLt, wallSd, wallLt, concDk, 140, 61, 0)

    -- Wohnanlage + zusaetzliche Randhaeuser fuer geschlossene Silhouette
    R3H.addPitchedHouse(42.0, 258.0, 92.0, 332.0, 36.0, 11.5, wallLt, wallSd, concDk, roofRed, roofRedD, TEX.ROOF_RED, "z", 260)
    R3H.addPitchedHouse(282.0, 274.0, 346.0, 354.0, 40.0, 11.0, wallLt, wallSd, concDk, roofGry, concDk, TEX.ROOF_BRN, "z", 260)
    R3H.addPitchedHouse(282.0, 152.0, 346.0, 244.0, 38.0, 11.0, wallLt, wallSd, concDk, roofBrn, roofBrnD, TEX.ROOF_BRN, "z", 260)
    R3H.addPitchedHouse(196.0, 138.0, 256.0, 214.0, 34.0, 10.5, wallLt, wallSd, concDk, roofBrn, roofBrnD, TEX.ROOF_BRN, "z", 260)
    -- Nachbarhaeuser am Ost-/West-/Nord-Rand
    R3H.addPitchedHouse(348.0, 108.0, 382.0, 190.0, 32.0, 10.0, wallLt, wallSd, concDk, roofRed, roofRedD, TEX.ROOF_RED, "z", 260)
    R3H.addPitchedHouse(10.0, 282.0, 36.0, 364.0, 30.0, 9.0, wallLt, wallSd, concDk, roofGry, concDk, TEX.ROOF_BRN, "z", 260)

    -- Durchgaengige Rand-Hecken & Garten-Holzzaeune entlang aller 4 Grenzen (gegen blaue Leere!)
    for ix = 0, 5 do
      local bx0 = 10.0 + ix * 60.0
      R3H.addBoxTex(bx0, 0.0, 396.0, bx0 + 54.0, 6.2, 402.0, hedgeT, hedgeC, hedgeC, concDk, 220, 61, 0, TEX.HEDGE, TEX.HEDGE, 0.10)
      R3H.addBoxTex(bx0, 0.0, 1.0, bx0 + 52.0, 4.2, 3.8, woodA, woodB, woodDk, woodDk, 210, 61, 0, TEX.WOOD, TEX.WOOD, 0.14)
    end
    for iz = 0, 5 do
      local bz0 = 14.0 + iz * 62.0
      R3H.addBoxTex(2.0, 0.0, bz0, 6.5, 4.8, bz0 + 54.0, woodA, woodB, woodDk, woodDk, 210, 61, 0, TEX.WOOD, TEX.WOOD, 0.14)
      R3H.addBoxTex(368.0, 0.0, bz0, 374.0, 5.8, bz0 + 54.0, hedgeT, hedgeC, hedgeC, concDk, 220, 61, 0, TEX.HEDGE, TEX.HEDGE, 0.10)
    end

    R3H.addBoxTex(98.0, 0.0, 206.0, 136.0, 4.5, 216.0, hedgeT, hedgeC, hedgeC, concDk, 165, 61, 0, TEX.HEDGE, TEX.HEDGE, 0.12)
    R3H.addBoxTex(144.0, 0.0, 274.0, 198.0, 4.5, 284.0, hedgeT, hedgeC, hedgeC, concDk, 165, 61, 0, TEX.HEDGE, TEX.HEDGE, 0.12)

    -- Spielplatz + Holzburg + Sandkasten
    R3H.addQuadTex(92, 0.25, 154, 148, 0.25, 154, 148, 0.25, 108, 92, 0.25, 108, sandC, 210, 0, TEX.SAND, 3.0, 3.0)
    R3H.addBoxTex(90.0, 0.0, 106.0, 150.0, 1.8, 109.0, woodA, woodB, woodDk, woodDk, 170, 61, 0, TEX.WOOD, TEX.WOOD, 0.12)
    R3H.addBoxTex(90.0, 0.0, 153.0, 150.0, 1.8, 156.0, woodA, woodB, woodDk, woodDk, 170, 61, 0, TEX.WOOD, TEX.WOOD, 0.12)
    R3H.addBoxTex(90.0, 0.0, 108.0,  93.0, 1.8, 154.0, woodA, woodB, woodDk, woodDk, 170, 61, 0, TEX.WOOD, TEX.WOOD, 0.12)
    R3H.addBoxTex(147.0, 0.0, 108.0, 150.0, 1.8, 154.0, woodA, woodB, woodDk, woodDk, 170, 61, 0, TEX.WOOD, TEX.WOOD, 0.12)
    R3H.addBoxTex(96.0, 0.0, 120.0, 110.0, 22.0, 134.0, woodA, woodB, woodDk, woodDk, 220, 61, 0, TEX.WOOD, TEX.WOOD, 0.10)
    R3H.addBoxTex(122.0, 0.0, 124.0, 136.0, 18.0, 138.0, woodA, woodB, woodDk, woodDk, 220, 61, 0, TEX.WOOD, TEX.WOOD, 0.10)
    if r3d.add_tri then
      r3d.add_tri(94,22,118, 112,22,118, 103,29.5,127, C.red, 220, 1)
      r3d.add_tri(112,22,118, 112,22,136, 103,29.5,127, roofRedD, 220, 1)
      r3d.add_tri(112,22,136, 94,22,136, 103,29.5,127, C.red, 220, 1)
      r3d.add_tri(94,22,136, 94,22,118, 103,29.5,127, roofRedD, 220, 1)
      r3d.add_tri(120,18,122, 138,18,122, 129,24.5,131, C.blue, 220, 1)
      r3d.add_tri(138,18,122, 138,18,140, 129,24.5,131, gfx.rgb(29,78,216), 220, 1)
      r3d.add_tri(138,18,140, 120,18,140, 129,24.5,131, C.blue, 220, 1)
      r3d.add_tri(120,18,140, 120,18,122, 129,24.5,131, gfx.rgb(29,78,216), 220, 1)
    else
      r3d.add_box(94.0, 22.0, 118.0, 112.0, 26.5, 136.0, C.red, roofRedD, C.red, roofRedD, 220, 61, 0)
      r3d.add_box(120.0, 18.0, 122.0, 138.0, 22.0, 140.0, C.blue, gfx.rgb(29,78,216), C.blue, concDk, 220, 61, 0)
    end
    R3H.addBoxTex(110.0, 10.0, 124.0, 122.0, 13.5, 134.0, woodB, woodDk, woodB, woodDk, 185, 63, 0, TEX.WOOD, TEX.WOOD, 0.12)
    r3d.add_quad(96.0, 12.0, 120.0, 104.0, 12.0, 120.0, 104.0, 0.6, 110.0, 96.0, 0.6, 110.0, C.red, 180, 1)
    r3d.add_box(138.0, 0.2, 112.0, 142.5, 4.2, 116.5, C.amber, C.orange, C.amber, woodDk, 130, 61, 0)
    r3d.add_box(90.0, 0.0, 144.0, 92.5, 14.0, 146.5, woodDk, woodDk, woodDk, woodDk, 160, 61, 0)
    r3d.add_box(108.0, 0.0, 144.0, 110.5, 14.0, 146.5, woodDk, woodDk, woodDk, woodDk, 160, 61, 0)
    r3d.add_box(90.0, 13.0, 144.0, 110.5, 15.0, 146.5, C.red, C.red, C.red, woodDk, 160, 61, 0)

    -- Fluss & Bruecke
    local bedC = gfx.rgb(176, 150, 104)
    local function river(x0, x1, wc)
      local n = (x1 - x0) / 40.0
      R3H.addQuadTex(x0, -1.2, 74.0, x1, -1.2, 74.0, x1, -1.2, 42.0, x0, -1.2, 42.0, wc, groundDist, 1, TEX.WATER, 1.5 * n, 1.5)
      -- Flussbett: am Ufer Erde, in der Mitte zu tief zum Hineinsehen
      r3d.add_quad(x0, 0, 84.0, x1, 0, 84.0, x1, -5.0, 62.0, x0, -5.0, 62.0, bedC, groundDist, 1)
      r3d.add_quad(x0, -5.0, 54.0, x1, -5.0, 54.0, x1, 0, 42.0, x0, 0, 42.0, bedC, groundDist, 1)
    end
    for rx = 0, 320, 40 do river(rx, rx + 40.0, (floor(rx / 40) % 2 == 0) and waterA or waterB) end
    river(360.0, 378.0, waterB)
    -- Land jenseits der Zaeune: Vom Balkon und aus der Luft schaut man darueber hinweg
    if not G.pipeAvail then
      local W, D = 189.0, 210.0
      local function land(x0, z0, x1, z1)
        R3H.addQuadTex(x0, 0, z1, x1, 0, z1, x1, 0, z0, x0, 0, z0, lawnB, 0, 0, TEX.LAWN, (x1 - x0) * 0.06, (z1 - z0) * 0.06)
      end
      for ix = -2, 3 do
        local x0 = ix * W
        for iz = -2, 3 do
          local z0 = iz * D
          if (ix < 0 or ix > 1) and iz == 0 then                -- hier fliesst der Fluss weiter
            land(x0, 0, x0 + W, 42.0)
            land(x0, 84.0, x0 + W, D)
            river(x0, x0 + W, waterA)
          elseif ix < 0 or ix > 1 or iz < 0 or iz > 1 then land(x0, z0, x0 + W, z0 + D) end
        end
      end
    end
    for _, bz in ipairs({ 48.0, 60.0, 72.0 }) do
      local bh = (bz == 60.0) and 23.5 or 19.5   -- hoch genug, dass die Kamera unter dem Querbalken durchpasst
      r3d.add_box(17.5, -1.2, bz - 1.0, 19.2, bh, bz + 1.0, C.white, steelC, C.white, concDk, 195, 61, 0)
      r3d.add_box(28.8, -1.2, bz - 1.0, 30.5, bh, bz + 1.0, C.white, steelC, C.white, concDk, 195, 61, 0)
      r3d.add_box(17.5, bh - 1.4, bz - 0.9, 30.5, bh, bz + 0.9, C.blue, steelC, C.blue, concDk, 195, 63, 0)
      if r3d.add_tri then
        r3d.add_tri(18.5, bh - 1.0, bz, 18.5, 4.0, 48.0, 18.5, 8.5, 60.0, steelC, 185, 1)
        r3d.add_tri(29.5, bh - 1.0, bz, 29.5, 4.0, 72.0, 29.5, 8.5, 60.0, steelC, 185, 1)
      end
    end

    -- Rasenboden
    for ix = 0, 8 do
      local x0, x1 = ix * 42.0, (ix + 1) * 42.0
      for iz = 0, 9 do
        local z0, z1 = iz * 42.0, (iz + 1) * 42.0
        local skip = (iz == 1)
          or (ix <= 2 and iz == 5)
          or (ix == 0 and iz == 4)
          or (ix == 1 and iz == 4)
          or ((ix == 5 or ix == 6) and (iz >= 6 and iz <= 8))
        if not skip then
          local fc = (iz == 0) and (((ix + iz) % 2 == 0) and meadowA or meadowB) or (((ix + iz) % 2 == 0) and lawnA or lawnB)
          R3H.addQuadTex(x0, 0, z1, x1, 0, z1, x1, 0, z0, x0, 0, z0, fc, groundDist, 0, TEX.LAWN, 2.5, 2.5)
        end
      end
    end
    -- Wiese rund um die offene Einfahrt und Ausfahrt der Tiefgarage und ueber ihrer Decke
    local digIn, digOut = digInOutline(segs), digOutOutline(segs)
    lawnAround(digIn, 1, 0, 194, 84, 252, lawnA, TEX.LAWN, groundDist)
    lawnAround(digIn, 1, 84, 210, 126, 252, lawnA, TEX.LAWN, groundDist)
    lawnAround(digOut, 2, 210, 252, 294, 378, lawnA, TEX.LAWN, groundDist)
    R3H.addQuadTex(0, 0, 194, 84, 0, 194, 84, 0, 168, 0, 0, 168, lawnA, groundDist, 0, TEX.LAWN, 2.5, 1.5)
    for ix = 0, 8 do
      local x0, x1 = ix * 42.0, (ix + 1) * 42.0
      R3H.addQuadTex(x0, 0, 84, x1, 0, 84, x1, 0, 74, x0, 0, 74, lawnA, groundDist, 0, TEX.LAWN, 2.5, 0.8)
    end

    -- Baeume & Randbaeume gegen Horizon-Leere
    local treePts = {
      { 54, 78, true }, { 112, 76, false }, { 174, 76, true }, { 228, 76, false }, { 324, 76, true },
      { 76, 36, false }, { 148, 36, true }, { 216, 36, false }, { 318, 36, true },
      { 46, 178, true }, { 166, 146, false }, { 268, 256, true }, { 50, 248, false }, { 348, 260, true }, { 188, 200, false },
      { 14, 16, true }, { 132, 6, false }, { 290, 8, true }, { 362, 64, false }, { 356, 376, true }, { 24, 382, false },
    }
    for _, tp in ipairs(treePts) do
      local tx, tz, isRound = tp[1], tp[2], tp[3]
      local tspr = isRound and R3H.spr.treeRound or R3H.spr.treePine
      if tspr then
        R3H.addProp(tspr, tx, 0.0, tz, isRound and 13.0 or 14.5, 150.0, ((tx % 2) == 0))
      else
        r3d.add_box(tx - 1.4, 0.0, tz - 1.4, tx + 1.4, 11.0, tz + 1.4, woodDk, woodDk, woodDk, woodDk, 160, 60, 0)
        r3d.add_box(tx - 6.5, 10.5, tz - 6.5, tx + 6.5, 21.5, tz + 6.5, hedgeT, hedgeC, hedgeC, hedgeC, 185, 61, 0)
      end
    end
    if R3H.spr.bushFlower then
      for _, bp in ipairs({ {108,204}, {132,204}, {154,272}, {188,272}, {82,114}, {154,114}, {152,158}, {131,220} }) do
        R3H.addProp(R3H.spr.bushFlower, bp[1], 0.0, bp[2], 4.2, 100.0, false)
      end
    end
    if R3H.spr.lamp then
      for _, lp in ipairs({ {112,248}, {186,232}, {53,136}, {258,108}, {42,102}, {42,162} }) do
        R3H.addProp(R3H.spr.lamp, lp[1], 0.0, lp[2], 8.2, 110.0, false)
        G.NIGHT.lamp(lp[1], 7.1, lp[2], "warm", 2.6, 17)
      end
    end
    if R3H.spr.bench then
      for _, bp in ipairs({ {156,126}, {156,140}, {140,218} }) do
        R3H.addProp(R3H.spr.bench, bp[1], 0.0, bp[2], 3.8, 95.0, false)
      end
    end
    if R3H.spr.reed then
      for _, rp in ipairs({ {44,74}, {92,74}, {142,74}, {200,74}, {296,74}, {96,42}, {166,42}, {238,42}, {312,42} }) do
        R3H.addProp(R3H.spr.reed, rp[1], -0.8, rp[2], 4.4, 100.0, false)
        for k = 0, 1 do G.NIGHT.lamp(rp[1] + k * 5, 2.6, rp[2], "firefly", 0.4, nil, "fly", rp[1] + k * 2) end
      end
    end
    if R3H.spr.flowerbox then
      for _, fx in ipairs({ 134, 158, 182, 206 }) do
        R3H.addProp(R3H.spr.flowerbox, fx, 24.0, 332.5, 2.6, 95.0, false)
      end
      for _, fx in ipairs({ 138, 172 }) do
        R3H.addProp(R3H.spr.flowerbox, fx, 24.0, 357.5, 2.6, 95.0, false)
      end
    end

    watch.stop()
    -- Randstreifen: auf der Wiese darf man neben der Bahn fahren, auch neben den beiden Landezonen
    G.VERGE.build(segs, {
      from = 62, to = 360, solids = watch.solids, water = { { 0, 43, 380, 73 } },
      use = function(s, i) return s.wy <= 4.6 and (i < 302 or i > 328) end,
    })
    G.VERGE.paint(segs, 62, 360, lawnB, TEX.LAWN)
    -- Kurventafeln dahinter, wo man nicht hinkommt
    for i = 64, 360, 4 do
      local s = segs[i]
      if s.verge and abs(s.dYaw) > 0.055 then
        local side = (s.dYaw > 0) and -1 or 1
        local lim = (side < 0) and (s.limL or s.wallL) or (s.limR or s.wallR)
        local off = side * (s.hw + (lim and (lim - 1) * s.hw or 5.3) + 1.6)
        local cx, cz = s.wx + s.rx * off, s.wz + s.rz * off
        G.SHAPES.curveSign(cx, cz, s, 0.9, 3.6, 1.1, -side, (floor(i / 4) % 2 == 0) and C.amber or C.orange, 150)
      end
    end
    -- Alles, was hoeher liegt, bekommt eine sichtbare Dicke
    G.VERGE.deck(segs, 1, G.NUM_SEGS, { thick = 1.5, col = concB, under = concDk, curbH = 0.36,
                                        use = function(s, i) return s.wy > 0.3 and not s.verge and not s.kicker and not (i >= 304 and i <= 326) end })

    local mapPts = {}
    G.mapPts = mapPts
    for i = 1, G.NUM_SEGS do
      local s = segs[i]
      mapPts[i] = {
        x = 554 + (s.wx / 380.0) * 68,
        y = 75  - (s.wz / 420.0) * 62,
      }
    end
    -- Seitenwaende der Absprung-Keile (Holz)
    for _, kick in ipairs(kicks) do Kicker.drawSides(segs, G.NUM_SEGS, kick, woodA, woodDk) end
    if r3d.set_fog then r3d.set_fog(48.0, 0.22, 198) end
    if r3d.finalize then r3d.finalize() end
  end
end
