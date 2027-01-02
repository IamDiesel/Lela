-- Lola-Kart 3D · Strecke 14 (Schnurrtempel): Bahnen
--
-- Linien abtasten, Segmente setzen, Spruenge und Schanzen formen, Fahrbahn malen, Grenzen setzen. Die Rechenwege sind die
-- der Burg (tracks/track13_burg.lua) und dort erprobt: Schanzen und Absprungkanten heben die Bahn selbst an, die Karts
-- rollen also hinauf und nie durch ein aufgestelltes Bauteil.
return function(G, K, OX, OZ, NUM_SEGS)
  local floor, sqrt, abs, min, max, pi = math.floor, math.sqrt, math.abs, math.min, math.max, math.pi
  local W = {}
  local T = K.T
  local function full() return G.detail3d >= 2 end

  local function catmull(p0, p1, p2, p3, t, k)
    local t2, t3 = t * t, t * t * t
    return 0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2 + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3)
  end
  local function mirror(a, b) local o = {} for k = 1, 4 do o[k] = 2 * a[k] - b[k] end return o end

  --- Linie dicht abtasten: { x, z, y, hw, Zone, Weg }. before/after = Nachbarpunkte ausserhalb (sonst gerade verlaengert),
  --- round = so oft wird sie geglaettet, damit enge Kurven gleichmaessig rund werden
  local function dense(P, before, after, round)
    local out, len = {}, 0
    local function add(x, z, y, hw, zone)
      local l = out[#out]
      if l then len = len + sqrt((x - l[1]) ^ 2 + (z - l[2]) ^ 2 + (y - l[3]) ^ 2) end
      out[#out + 1] = { x, z, y, hw, zone, len }
    end
    for i = 1, #P - 1 do
      local a, b = P[i], P[i + 1]
      local p0, p3 = P[i - 1] or before or mirror(a, b), P[i + 2] or after or mirror(b, a)
      for s = 0, 15 do
        local t = s / 16
        add(catmull(p0, a, b, p3, t, 1), catmull(p0, a, b, p3, t, 2), catmull(p0, a, b, p3, t, 3), a[4] + (b[4] - a[4]) * t, t < .5 and a[5] or b[5])
      end
    end
    local e = P[#P]
    add(e[1], e[2], e[3], e[4], e[5])
    if round then
      for _ = 1, round do
        local px, pz = out[14][1], out[14][2]          -- die Enden bleiben, dort schliesst das naechste Stueck an
        for i = 15, #out - 15 do
          local o, q = out[i], out[i + 1]
          local x, z = o[1], o[2]
          o[1], o[2] = x * .5 + (px + q[1]) * .25, z * .5 + (pz + q[2]) * .25
          px, pz = x, z
        end
      end
      len = 0
      for i = 2, #out do
        local a, b = out[i - 1], out[i]
        len = len + sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2 + (b[3] - a[3]) ^ 2)
        b[6] = len
      end
    end
    return out, len
  end

  --- Punkt einer dichten Linie bei Weg d, j = Suchbeginn
  local function pointAt(line, d, j)
    while j < #line - 1 and line[j + 1][6] < d do j = j + 1 end
    local a, b = line[j], line[j + 1]
    local t = G.clamp((d - a[6]) / max(1e-4, b[6] - a[6]), 0, 1)
    return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, a[4] + (b[4] - a[4]) * t, t < .5 and a[5] or b[5], j
  end

  local function tangents(segs, from, to, nextOf)
    for i = from, to do
      local s, q = segs[i], nextOf(i)
      local dx, dy, dz = q.wx - s.wx, q.wy - s.wy, q.wz - s.wz
      local len, h = max(0.001, sqrt(dx * dx + dy * dy + dz * dz)), max(0.001, sqrt(dx * dx + dz * dz))
      s.ds, s.tx, s.ty, s.tz, s.rx, s.rz = len, dx / len, dy / len, dz / len, dz / h, -dx / h
      s.yaw, s.y = math.atan(dx, dz), s.wy * 25.0
    end
  end

  --- Segment von segs[lo..hi], das dem Punkt (x, z) in Burg-Koordinaten am naechsten liegt
  local function near(segs, lo, hi, x, z)
    local best, bi = 1e18, lo
    for i = lo, hi do
      local s = segs[i]
      local d = s and (s.wx - OX - x) ^ 2 + (s.wz - OZ - z) ^ 2 or 1e18
      if d < best then best, bi = d, i end
    end
    return bi
  end
  

  --- Sprung von iA nach iB: Wurfparabel mit der Steigung slope, ab dem Weg dDep traegt der Schirm (dann wirkt nur noch
  --- glideK der Schwerkraft). Dazwischen gibt es keine Fahrbahn. Wie im Vulkan (tracks/track12_volcano.lua).
  local function flight(segs, iA, iB, slope, dDep, glideK, jump, shadowY)
    local dist, d = { [iA] = 0 }, 0
    for i = iA + 1, iB do
      d = d + sqrt((segs[i].wx - segs[i - 1].wx) ^ 2 + (segs[i].wz - segs[i - 1].wz) ^ 2)
      dist[i] = d
    end
    dDep = min(dDep, d)
    local y0, L = segs[iA].wy, d - dDep
    local k = (y0 + slope * d - segs[iB].wy) / (dDep * dDep + 2 * dDep * L + glideK * L * L)
    for i = iA + 1, iB - 1 do
      local s, e, t = segs[i], max(0, dist[i] - dDep), min(dist[i], dDep)
      s.wy = y0 + slope * t - k * t * t + (slope - 2 * k * dDep) * e - glideK * k * e * e
      s.gap, s.ballistic, s.jumpId, s.shadowY = true, true, jump, shadowY
      s.solidGround, s.wallL, s.wallR = nil, nil, nil
    end
    segs[iA].launchBoost, segs[iA].ballistic, segs[iA].jumpId = true, true, jump
  end

  --- Rampe vor einer Kante: hebt die letzten n Segmente bis zur Hoehe h an, unten sanft, oben gerade
  local function kicker(segs, lip, n, h)
    for k = 0, n do
      local s, t = segs[lip - n + k], k / n
      s.kickBase, s.kicker = s.wy, true
      s.wy = s.wy + h * t ^ 1.5
    end
  end

  local function slopes(segs, from, to)
    for i = from, to do
      local p, q, s = segs[i - 1], segs[i + 1], segs[i]
      if p and q and not s.cut and p.part == s.part and q.part == s.part then
        local dx, dy, dz = q.wx - p.wx, q.wy - p.wy, q.wz - p.wz
        local l = sqrt(dx * dx + dy * dy + dz * dz)
        s.tx, s.ty, s.tz = dx / l, dy / l, dz / l
      end
    end
  end

  --- Farben je Zone: Randsteine, dazu Gelaender. Setzt track14_tempel.lua
  W.KERB = {}
  local RAIL, POST = { 172, 124, 78 }, { 118, 82, 52 }

  -- Ein Kart haelt mit seiner halben Breite Abstand zur Wand, und auch ein Huepfer fuehrt nicht hindurch (s.closed)
  local KART_HALF = 1.35

  -- ===== Raender: Wo steht ein Gelaender, wo ist offen? =====
  -- Eine einzige Rechnung fuer Gelaender, Randsteine und Kollision, damit nirgends ein Zaun ueber einer Fahrbahn haengt
  -- und nirgends eine Wand wirkt, die man nicht sieht.
  local TAPER = 9                                  -- ueber so viele Segmente wird ein Abzweig von null auf volle Breite gezogen
  local RAILOFF = 1.2

  --- Aeusserer Rand einer Bahn auf dieser Seite, Abstand von ihrer Mitte
  local function rim(s, side) return side < 0 and s.outL or side > 0 and s.outR or s.hw end
  W.rim = rim

  --- Abzweige wachsen am Anfang aus der Hauptstrecke heraus und laufen am Ende in sie hinein, statt breit danebenzustehen
  function W.taper(rt, segs)
    for i = rt.from, rt.to do
      local s, k = rt.segs[i], min(i - rt.from, rt.to - i)
      if k < TAPER then
        local m = segs[W.near(segs, max(1, i - 12), min(NUM_SEGS, i + 12), s.wx - OX, s.wz - OZ)]
        local sd = i < (rt.from + rt.to) / 2 and rt.side or rt.sideB or rt.side
        local d = sd * ((s.wx - m.wx) * m.rx + (s.wz - m.wz) * m.rz)      -- Mitte des Abzweigs neben der Mitte der Hauptstrecke
        local t = k / TAPER
        local flush = m.hw - d
        s[sd < 0 and "outL" or "outR"] = max(.05, min(s.hw, flush + (s.hw - flush) * t * t * (3 - 2 * t)))
      end
    end
  end

  --- Liegt (x, z) in Weltkoordinaten auf der Fahrbahn von list[lo..hi]? pad = so viel breiter gerechnet
  local function onRoad(list, lo, hi, x, y, z, pad)
    for i = lo, hi - 1 do
      local a, b = list[i], list[i + 1]
      if b and not a.gap and abs(a.wx - x) < 18 and abs(a.wz - z) < 18 and abs(a.wy - y) < 2.4 then
        local dx, dz = b.wx - a.wx, b.wz - a.wz
        local t = ((x - a.wx) * dx + (z - a.wz) * dz) / max(1e-6, dx * dx + dz * dz)
        if t > -.05 and t < 1.05 then
          local lat = (x - a.wx - dx * t) * a.rx + (z - a.wz - dz * t) * a.rz
          if lat > -(rim(a, -1) + (rim(b, -1) - rim(a, -1)) * t) - pad and lat < rim(a, 1) + (rim(b, 1) - rim(a, 1)) * t + pad then return true end
        end
      end
    end
    return false
  end

  --- lists = { { segs, from, to, rt = nil oder Abzweig } }. Setzt je Segment und Seite open (dort liegt eine andere Bahn),
  --- kerb (kein Randstein) und noRail (offen oder Felswand direkt daneben).
  function W.borders(lists)
    local function covered(own, i, side, off)
      local s = own[1][i]
      local o = side * (rim(s, side) + off)
      local x, z = s.wx + s.rx * o, s.wz + s.rz * o
      for _, l in ipairs(lists) do
        if l ~= own then
          local lo, hi = max(l[2], i - 40), min(l[3], i + 40)
          if onRoad(l[1], lo, hi, x, s.wy, z, off > .8 and .75 or -.05) then return true end
        end
      end
      return false
    end
    for _, l in ipairs(lists) do
      local segs = l[1]
      for side = -1, 1, 2 do
        local near = {}
        for i = l[2], l[3] do                                   -- nur wo es Nachbarn gibt, wird gerechnet
          near[i] = l.rt and true or false
        end
        if not l.rt then
          for _, o in ipairs(lists) do if o.rt then for i = max(l[2], o[2] - 14), min(l[3], o[3] + 14) do near[i] = true end end end
        end
        local rail, kerb = {}, {}
        for i = l[2], l[3] do
          rail[i] = near[i] and covered(l, i, side, RAILOFF)
          kerb[i] = near[i] and covered(l, i, side, .3)
        end
        local L = side < 0
        for i = l[2], l[3] do
          local j = min(l[3], i + 1)
          local s = segs[i]
          s[L and "openL" or "openR"] = (rail[i] or rail[j]) or nil
          s[L and "noKerbL" or "noKerbR"] = (kerb[i] or kerb[j]) or nil
          local rock = L and s.rockL or not L and s.rockR
          s[L and "noRailL" or "noRailR"] = (rail[i] or rail[j] or s.gap or s.cave and rock and rock < s.hw + 2.6 or s.ownWall) and true or nil
        end
      end
    end
  end

  --- Grenzen fuer die Karts, genau dort, wo Gelaender oder Fels zu sehen sind. Wo es offen ist, schiebt der Rand nur sanft (soft).
  function W.limits(l)
    local segs = l[1]
    for i = l[2], l[3] do
      local s = segs[i]
      if not s.gap and not s.ownWall then
        for side = -1, 1, 2 do
          local L = side < 0
          local rock, open, noRail = L and s.rockL or not L and s.rockR, L and s.openL or not L and s.openR, L and s.noRailL or not L and s.noRailR
          local lim
          if open then
            lim = l.rt and 1.0 or 1.05
            s[L and "softL" or "softR"] = true
          elseif noRail and rock then lim = min(1.05, (rock - .1 - KART_HALF) / s.hw)
          else lim = (rim(s, side) + RAILOFF - .4 - KART_HALF) / s.hw end
          s[L and "wallL" or "wallR"] = max(.05, lim)
        end
        s.closed = not (s.openL or s.openR) or nil
      end
    end
  end

  --- Einfahrten: Auf den offenen Segmenten vor dem Tor darf man bis auf den Abzweig hinueberfahren
  function W.openMouths(segs, rt)
    for i = max(1, rt.from - 14), min(NUM_SEGS, rt.to + 14) do local s = segs[i] if s.mouth and s.mouth.rt == rt then s.mouth = nil end end
    local last = G.ROUTES.entryEnd(rt)
    for i = rt.from, min(last, rt.from + 40) do
      local m = segs[i]
      local sd = rt.side
      if sd < 0 and m.openL or sd > 0 and m.openR then
        local s = rt.segs[W.near(rt.segs, rt.from, last, m.wx - OX, m.wz - OZ)]
        local d = sd * ((s.wx - m.wx) * m.rx + (s.wz - m.wz) * m.rz)
        m.mouth = { rt = rt, side = sd, lim = max(1.05, (d + rim(s, sd) - KART_HALF * .5) / m.hw) }
      elseif i > rt.from + 2 then break end
    end
  end

  --- Umleitung (rt.detour) und Hauptstrecke kreuzen sich: Solange sie zu ist, gehoert das Gelaender der Hauptstrecke quer
  --- davor, danach muss es weg und eine Absperrung lenkt auf den neuen Weg. Beides sind bewegliche Modelle (track14_leben.lua).
  --- Hier entstehen die Linien: rt.shut = Gelaender, rt.lead0/rt.lead1 = Absperrung an der Gabelung und an der Einmuendung.
  function W.detourLines(rt, segs)
    local function point(s, side, off)
      local o = side * (rim(s, side) + off)
      return s.wx + s.rx * o, s.wy, s.wz + s.rz * o
    end
    rt.shut, rt.lead0, rt.lead1 = { {}, {} }, {}, {}
    local mid = (rt.from + rt.to) // 2
    local flag = {}
    for i = rt.from - 1, rt.to + 2 do
      local x, y, z = point(segs[i], -1, RAILOFF)
      flag[i] = not segs[i].gap and onRoad(rt.segs, rt.from, rt.to, x, y, z, 1.9)
    end
    for i = rt.from - 1, rt.to + 1 do
      local s = segs[i]
      if flag[i] or flag[i + 1] then
        if not s.noRailL or s.ownWall then                    -- Seile der Bruecke bleiben, dort gibt es kein Gelaender
          if not s.ownWall then
            local g = rt.shut[i < mid and 1 or 2]
            local x, y, z = point(s, -1, RAILOFF)
            local x1, y1, z1 = point(segs[i + 1], -1, RAILOFF)
            g[#g + 1] = { x, y, z, x1, y1, z1 }
          end
        end
        s.noRailL, s.noKerbL = true, true
      end
    end
    -- rechter Rand der Umleitung, solange er auf der Hauptstrecke liegt
    for i = rt.from + 1, rt.to do
      local s = rt.segs[i]
      local x, y, z = point(s, 1, RAILOFF)
      if onRoad(segs, max(1, i - 40), min(NUM_SEGS, i + 40), x, y, z, 1.4) then
        local g = i < mid and rt.lead0 or rt.lead1
        g[#g + 1] = { x, y, z }
      end
    end
    -- linker Rand, wo die Umleitung schon neben der Hauptstrecke liegt: dort steht ein festes Gelaender
    for i = rt.from, rt.to do
      local s = rt.segs[i]
      local x, y, z = point(s, -1, RAILOFF)
      local x1, y1, z1 = point(rt.segs[min(rt.to, i + 1)], -1, RAILOFF)
      local lo, hi = max(1, i - 40), min(NUM_SEGS, i + 40)
      s.noRailL = (s.free > 2.4 or onRoad(segs, lo, hi, x, y, z, .75) or onRoad(segs, lo, hi, x1, y1, z1, .75)) or nil
      s.noRailR = true
      local kx, ky, kz = point(s, -1, .3)
      s.noKerbL = onRoad(segs, lo, hi, kx, ky, kz, 0) or nil
      kx, ky, kz = point(s, 1, .3)
      s.noKerbR = onRoad(segs, lo, hi, kx, ky, kz, 0) or nil
    end
  end

  --- Malt segs[from..to-1]. o: surf(s) -> Textur, Farbe; hw (Rand), rail, skirt (Boeschungsfarbe), use(i), maxD
  local function paintRoad(segs, from, to, nextOf, o)
    local most, tight = full() and 2 or 5, full() and .05 or .3   -- wo es gerade ist, fasst ein Stueck mehrere Segmente zusammen (Tab5 bis zu fuenf)
    local lift, sincePost, reach = o.lift or .30, 99, full() and 1e9 or 165      -- Tab5: hoechstens 4200 Dreiecke im Bild
    local function plain(s) return not (s.outL or s.outR or s.cut or s.gap or s.boost or s.puddle or s.kicker) end
    local i = from
    while i < to do
      local s, n, bend = segs[i], 1, abs(segs[i].dYaw or 0)
      while n < most and plain(s) and i + n < to and i + n ~= o.floorFrom and (not full() or i % 2 == 0) do
        local e = segs[i + n]
        bend = bend + abs(e.dYaw or 0) + abs(e.ty - s.ty)
        if not plain(e) or e.zone ~= s.zone or e.noRailL ~= s.noRailL or e.noRailR ~= s.noRailR or e.noKerbL ~= s.noKerbL or e.noKerbR ~= s.noKerbR or e.outL or e.outR or bend > tight then break end
        n = n + 1
      end
      local q = nextOf(i + n - 1)
      if not s.gap and q and (not o.use or o.use(i, s)) then
        local function p(e, off, y) return { e.wx - OX + e.rx * off, e.wy + y, e.wz - OZ + e.rz * off } end
        K.maxD = min(o.maxD or 300, reach)
        local tex, col, us = o.surf(s, i)
        K.solid = true
        if i >= (o.floorFrom or 0) then K.quad(p(q, -rim(q, -1), lift), p(q, rim(q, 1), lift), p(s, rim(s, 1), lift), p(s, -rim(s, -1), lift), col or K.WHITE, tex, us or 2, .5 * n, { 0, 1, 0 }) end
        local kerb = o.kerb ~= false and W.KERB[s.zone]
        if kerb and full() then
          local c = kerb[i // 2 % 2 + 1]
          local w = abs(s.dYaw or 0) > .03 and 1.1 or .6
          K.maxD = 190
          for side = -1, 1, 2 do
            if not (side < 0 and s.noKerbL or side > 0 and s.noKerbR) then      -- nicht quer ueber eine andere Fahrbahn
              local a, b = rim(q, side), rim(s, side)
              K.quad(p(q, side * a, lift), p(q, side * (a + w), lift + .1), p(s, side * (b + w), lift + .1), p(s, side * b, lift), c, nil, 1, 1, { 0, 1, 0 })
            end
          end
        end
        if o.skirt and not (o.noSkirt and o.noSkirt(i)) then
          K.maxD = full() and 260 or 120
          for side = -1, 1, 2 do
            local out = { side * s.rx, .6, side * s.rz }
            local a, b = rim(q, side), rim(s, side)
            K.quad(p(q, side * (a + .5), lift), p(s, side * (b + .5), lift), p(s, side * (b + 3.4), -4.6), p(q, side * (a + 3.4), -4.6), o.skirt, o.skirtTex, 1, 1, out)
          end
        end
        K.solid = false
        if o.rail and not (o.noRail and o.noRail(i, s)) then
          K.maxD = full() and 170 or 80
          sincePost = sincePost + n
          local post = sincePost >= (full() and 3 or 7)
          if post then sincePost = 0 end
          -- Anlieger: aussen in den Kehren steht statt des Gelaenders ein Erdwall
          local bend = o.berm and s.berm and (s.dYaw or 0) or 0
          local wall = bend > .05 and -1 or bend < -.05 and 1 or 0
          for side = -1, 1, 2 do
            local w, wq = side * (rim(s, side) + 1.2), side * (rim(q, side) + 1.2)
            if side == wall and not (side < 0 and s.noRailL or side > 0 and s.noRailR) then
              local post0 = K.maxD
              K.maxD = o.maxD or 260
              K.quad(p(q, side * (q.hw + 2.6), 3), p(s, side * (s.hw + 2.6), 3), p(s, side * (s.hw - .2), lift), p(q, side * (q.hw - .2), lift), { 150, 118, 84 }, T.DIRT, 1, .6, { -side * s.rx, 1, -side * s.rz })
              if full() then K.quad(p(q, side * (q.hw + 5.4), -2.4), p(s, side * (s.hw + 5.4), -2.4), p(s, side * (s.hw + 2.6), 3), p(q, side * (q.hw + 2.6), 3), { 96, 84, 60 }, T.GRASS, 1, .8, { side * s.rx, .6, side * s.rz }) end
              K.maxD = post0
            elseif not (side < 0 and s.noRailL or side > 0 and s.noRailR) then
              K.quad(p(q, wq, 1.9), p(s, w, 1.9), p(s, w, 1.45), p(q, wq, 1.45), RAIL, nil, 1, 1, { -side * s.rx, .5, -side * s.rz })
              local prev, key = segs[i - 1], side < 0 and "noRailL" or "noRailR"
              if post or prev and prev[key] then
                local x = p(s, w, 0)
                if full() then K.box(x[1] - .28, x[2] - 1, x[3] - .28, x[1] + .28, x[2] + 2.3, x[3] + .28, POST, nil, nil, true)
                else K.quad(p(s, w - .3, 2.2), p(s, w + .3, 2.2), p(s, w + .3, -1), p(s, w - .3, -1), POST) end
              end
              local after = segs[i + n]                -- auch das Ende haengt nicht frei
              if full() and (i + n >= to or after and (after[key] or after.gap)) then
                local x = p(q, wq, 0)
                K.box(x[1] - .28, x[2] - 1, x[3] - .28, x[1] + .28, x[2] + 2.3, x[3] + .28, POST, nil, nil, true)
              end
            end
          end
        end
        if s.boost or s.puddle then
          local ln, half = s.boost and s.boostLane or s.puddleLane, .36
          local flags = K.flags
          K.maxD = 190
          if s.boost then
            K.flags = 3
            K.quad(p(q, (ln - half) * q.hw, lift + .12), p(q, (ln + half) * q.hw, lift + .12), p(s, (ln + half) * s.hw, lift + .12), p(s, (ln - half) * s.hw, lift + .12), K.WHITE, T.TURBO, 1, 1, { 0, 1, 0 })
          elseif not G.SHAPES.puddle(s, q, ln, lift + .11, 175, { slot = T.PUDDLE, hole = true, rim = gfx.rgb(120, 88, 56) }) then
            K.quad(p(q, (ln - half) * q.hw, lift + .11), p(q, (ln + half) * q.hw, lift + .11), p(s, (ln + half) * s.hw, lift + .11), p(s, (ln - half) * s.hw, lift + .11), K.WHITE, T.PUDDLE, 1, 1, { 0, 1, 0 })
          end
          K.flags = flags
        end
      end
      i = i + n
    end
    K.maxD = 0
  end

  --- s.free = wie weit die Bahn seitlich neben der Hauptstrecke liegt (kleiner 0: sie ueberdecken sich noch)
  local function measureFree(rt, segs)
    for i = rt.from, rt.to do
      local s, best = rt.segs[i], 1e9
      for k = max(1, i - 45), min(NUM_SEGS, i + 45) do
        local m = segs[k]
        if not m.gap and not m.inside then
          local d = sqrt((s.wx - m.wx) ^ 2 + (s.wz - m.wz) ^ 2) - m.hw - s.hw
          if d < best then best = d end
        end
      end
      s.free = best
    end
  end

  --- Laesst eine Bahn schon neben der Hauptstrecke auf deren Hoehe ankommen, statt sie schraeg von oben zu ueberdecken
  local function settle(rt, segs, from, to, wide)      -- wide = ab diesem Abstand gilt schon die Hoehe der Hauptstrecke
    local rs, first = rt.segs, nil
    for i = from, to do if rs[i].free < (wide or 1.5) then first = i break end end
    if not first then return end
    local function mainY(s)
      local best, m = 1e9, nil
      for k = max(1, to - 45), to do
        local d = (s.wx - segs[k].wx) ^ 2 + (s.wz - segs[k].wz) ^ 2
        if d < best then best, m = d, segs[k] end
      end
      return m.wy + ((s.wx - m.wx) * m.tx + (s.wz - m.wz) * m.tz) * m.ty / max(.2, 1 - m.ty * m.ty)
    end
    local off, run = mainY(rs[first]) - rs[first].wy, min(32, first - from)
    for i = first - run, first - 1 do
      local u = (i - first + run) / run
      rs[i].wy = rs[i].wy + off * u * u * (3 - 2 * u)
    end
    for i = first, to do rs[i].wy = mainY(rs[i]) end
    slopes(rs, first - run, to)
  end

  --- Dasselbe am Anfang: In einer gemeinsamen Halle liegt der Abzweig auf dem Hoehlenboden der Hauptstrecke
  local function settleIn(rt, segs, wide)
    local rs, last = rt.segs, nil
    for i = rt.from, (rt.from + rt.to) // 2 do if rs[i].free > wide then last = i break end end
    if not last then return end
    local function mainY(s)
      local m = segs[W.near(segs, max(1, rt.from - 5), last + 25, s.wx - OX, s.wz - OZ)]
      return m.wy + ((s.wx - m.wx) * m.tx + (s.wz - m.wz) * m.tz) * m.ty / max(.2, 1 - m.ty * m.ty)
    end
    local off = mainY(rs[last]) - rs[last].wy
    for i = rt.from, last do rs[i].wy = mainY(rs[i]) end
    for k = 1, 14 do local u = 1 - k / 15 rs[last + k].wy = rs[last + k].wy + off * u * u * (3 - 2 * u) end
    slopes(rs, rt.from, last + 15)
  end

  --- Schanze: Der Weg selbst steigt ueber UP Segmente bis zur Absprungkante i und faellt dahinter flacher
  --- wieder ab. So rollen die Karts hinauf, statt durch ein Bauteil zu fahren, das nur auf der Bahn steht.
  local HUMP_UP, HUMP_DOWN, HUMP_H = 5, 7, 2.8
  function W.humpAt(k) return k <= 0 and HUMP_H * max(0, 1 + k / HUMP_UP) ^ 1.3 or HUMP_H * (1 - min(1, k / HUMP_DOWN)) ^ 1.5 end
  W.HUMP_UP, W.HUMP_DOWN = HUMP_UP, HUMP_DOWN
  local function hump(rs, i)
    for k = -HUMP_UP, HUMP_DOWN do
      local s = rs[i + k]
      s.kickBase, s.kicker = s.wy, true
      s.wy = s.wy + W.humpAt(k)
    end
    slopes(rs, i - HUMP_UP - 1, i + HUMP_DOWN + 1)
  end


  W.dense, W.pointAt, W.tangents, W.near, W.flight, W.kicker, W.slopes = dense, pointAt, tangents, near, flight, kicker, slopes
  W.paintRoad, W.measureFree, W.settle, W.settleIn, W.hump = paintRoad, measureFree, settle, settleIn, hump

  --- Wand im Abstand left/right von der Fahrbahnmitte
  function W.walls(s, left, right)
    s.closed, s.ownWall = true, true
    s.wallL, s.wallR = min(1.05, (left - KART_HALF) / s.hw), min(1.05, (right - KART_HALF) / s.hw)
  end

  return W
end
