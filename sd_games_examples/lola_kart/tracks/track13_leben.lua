-- Lola-Kart 3D · Strecke 13: Leben an der Burg, Wiederaufbau und Belagerung
--
-- Figuren (render/folk_castle.lua), Huehner und Wolle auf der Bahn, Weinreben, Huehnerstall, Absperrungen, Fackeln,
-- die Staubwolke beim Wiederaufbau und die Katapulte im Finale. Koordinaten wie in tracks/track13_kit.lua.
-- Der Takt der Katapulte haengt an G.raceTime, im WLAN fliegt also ueberall derselbe Kohlkopf.
return function(G, S13, KIT)
  local L = {}
  local sin, cos, pi, abs, min, max, floor, atan = math.sin, math.cos, math.pi, math.abs, math.min, math.max, math.floor, math.atan
  local OX, OZ, IY, IZ = S13.OX, S13.OZ, S13.IN_Y, S13.IN_Z
  local B = S13.castle
  local SWITCH, DUST = 1.3, 4.2          -- Sekunden nach dem Start des Wiederaufbaus: Burg steht, Staub ist weg
  local PERIOD, FLY = 5.2, 1.7           -- Takt eines Katapults, Flugzeit
  -- Schleudern auf dem Wehrgang: Segment der Trittplatten, ihre Querlagen, halbe Breite, Flugzeit der Wolle, Nachladen,
  -- so lange schweigt ein getroffenes Katapult (Sekunden, reicht bis zu seiner letzten Einschlagstelle der Runde)
  local BAT = { seg = 174, lanes = { -.6, 0, .6 }, half = .25, fly = 1.3, load = 1.5, quiet = 10 * PERIOD, at = { 2, 1, 3 } }

  local function full() return G.detail3d >= 2 end
  local function ruine() return not S13.stands() end
  local function burg() return S13.stands() end
  local function sturm() return S13.siege end

  --- Steht die Burg schon zu sehen? Sie erscheint erst mitten in der Staubwolke.
  -- Jeder Fahrer sieht die Ruine, bis er selbst auf die Burg zufaehrt: Im geteilten Bild kann einer schon in der Burg sein,
  -- waehrend der andere noch durch die Ruine faehrt. S13.eye = Fahrer des Bildes, das gerade entsteht (S13.viewDoor).
  S13.raised = {}                        -- [Fahrer] = Zeit, zu der die Burg fuer ihn aufgebaut wurde
  function S13.raisedAt() return S13.raised[S13.eye or G.MP.localPlayer() or 0] end
  function S13.stands()
    local at = S13.raisedAt()
    return at ~= nil and game.time() - at > SWITCH
  end

  --- Segment der Hauptstrecke bei (x, z), in Innenraeumen mit inside = true
  local function at(x, z, inside)
    local a, b = S13.cutIn, S13.cutOut
    if inside then return S13.near(G.segs, a + 1, b, x, z + IZ) end
    local i, k = S13.near(G.segs, 1, a, x, z), S13.near(G.segs, b + 1, G.NUM_SEGS, x, z)
    local function d(j) return (G.segs[j].wx - OX - x) ^ 2 + (G.segs[j].wz - OZ - z) ^ 2 end
    return d(i) < d(k) and i or k
  end

  --- Sekunden im laufenden Takt des Katapults k, Nummer des Wurfs und ob er ausfaellt, weil Wolle im Getriebe steckt
  local function turn(k)
    local t = max(0, (G.raceTime or 0) - (S13.siegeAt or 0)) + k.phase
    local n = floor(t / PERIOD)
    return t - n * PERIOD, n, k.off(n)
  end

  ---------------------------------------------------------------------------
  -- Gebautes
  ---------------------------------------------------------------------------
  --- Weinreben am Hang aussen an der Bergstrecke
  local function vines()
    local green, wood = { { 116, 150, 58 }, { 150, 158, 56 }, { 176, 128, 50 } }, { 120, 86, 56 }
    local len = full() and 11 or 26
    for row = 0, full() and 3 or 0 do
      for z = -96, 40 - len, len + 1.5 do
        local x = -198 - row * 8 + 6 * sin(z * .02)
        if B.nearRoad(x, z) > 3 and B.nearRoad(x, z + len) > 3 then
          local a, b = B.lie(x, z), B.lie(x, z + len)
          KIT.maxD = 210
          local c = green[(row + floor(z / 12)) % 3 + 1]
          KIT.quad({ x, a + 4.2, z }, { x, b + 4.2, z + len }, { x, b + 1.2, z + len }, { x, a + 1.2, z }, c, KIT.T.GRASS, 3, 1, { 1, .4, 0 })
          if full() then
            KIT.quad({ x - .9, a + 3.6, z }, { x - .9, b + 3.6, z + len }, { x + .9, b + 3.6, z + len }, { x + .9, a + 3.6, z }, c, KIT.T.GRASS, 3, 1, { 0, 1, 0 })
            KIT.box(x - .2, a - 1, z - .2, x + .2, a + 4.8, z + .2, wood)
          end
        end
      end
    end
    KIT.maxD = 0
  end

  --- Huehnerstall neben der Abkuerzung
  local function coopHouse()
    local s = S13.coop.segs[S13.coop.gate + 9]
    local x, z = s.wx - OX - s.rx * -9.5, s.wz - OZ - s.rz * -9.5
    if B.nearRoad(x, z) < 4.5 then x, z = s.wx - OX - s.rx * 10, s.wz - OZ - s.rz * 10 end
    local y = B.lie(x, z)
    KIT.maxD = 200
    for _, d in ipairs({ { -2.6, -3 }, { 2.6, -3 }, { -2.6, 3 }, { 2.6, 3 } }) do KIT.box(x + d[1] - .3, y - 3, z + d[2] - .3, x + d[1] + .3, y + 2.4, z + d[2] + .3, { 120, 86, 56 }) end
    KIT.box(x - 3.2, y + 2.4, z - 4, x + 3.2, y + 6.6, z + 4, { 206, 70, 58 }, KIT.T.WOOD)
    for side = -1, 1, 2 do KIT.quad({ x, y + 9.6, z - 4.8 }, { x, y + 9.6, z + 4.8 }, { x + side * 4.2, y + 6.2, z + 4.8 }, { x + side * 4.2, y + 6.2, z - 4.8 }, KIT.WHITE, KIT.T.ROOF, 1.4, .8, { side, 1, 0 }) end
    for side = -1, 1, 2 do KIT.tri({ x - 3.2, y + 6.6, z + side * 4 }, { x + 3.2, y + 6.6, z + side * 4 }, { x, y + 9.4, z + side * 4 }, { 246, 238, 218 }, { 0, 0, side }) end
    for side = -1, 1, 2 do KIT.panel(x - 1, z + side * 4.1, x + 1, z + side * 4.1, y + 2.5, y + 5.2, { 60, 40, 34 }) end
    KIT.maxD = 0
    S13.coopAt = { x, y, z }
  end

  --- Fackel an einer Mauer oder auf einem Pfosten; die Lichter dazu gehen beim Wiederaufbau an
  local function torch(x, y, z, post)
    KIT.maxD = 200
    if post then KIT.box(x - .3, y - 6, z - .3, x + .3, y, z + .3, { 104, 70, 46 }) end
    KIT.box(x - .45, y - 1.2, z - .45, x + .45, y + .3, z + .45, { 70, 62, 60 })
    local flags = KIT.flags
    KIT.flags = 3
    for i = 0, 1 do
      local dx, dz = cos(i * pi / 2) * .7, sin(i * pi / 2) * .7
      KIT.tri({ x - dx, y + .3, z - dz }, { x + dx, y + .3, z + dz }, { x, y + 2.6, z }, i == 0 and { 255, 206, 70 } or { 255, 140, 40 }, { 0, 1, 0 })
    end
    KIT.flags, KIT.maxD = flags, 0
    S13.torches[#S13.torches + 1] = { x, y + 1.2, z }
  end

  function L.build()
    vines()
    coopHouse()
    S13.torches = {}
    r3d.interior(true)
    for _, x in ipairs({ 3.2, 24.2 }) do torch(x, 8.4, 39) end                          -- Burgtor
    for _, x in ipairs({ 5.2, 21.6 }) do torch(x, 7.6, 11.4) end                        -- Haustuer
    for _, z in ipairs({ -1, 14.5 }) do torch(32.6, 8.4, z) end                         -- Geheimgang
    for _, p in ipairs({ { 70, -150 }, { 76, -100 }, { 57.5, -62 }, { 74.6, -20 }, { 74.6, 22 }, { 52, 76 }, { 14, 66 } }) do
      if B.nearRoad(p[1], p[2]) > 1 then torch(p[1], max(B.lie(p[1], p[2]), -30) + 6, p[2], true) end
    end
    r3d.interior(false)
  end

  ---------------------------------------------------------------------------
  -- Figuren
  ---------------------------------------------------------------------------
  --- Biker neben dem Trail: nimmt Anlauf, springt ueber eine Schanze, landet und faehrt ausser Sicht
  local function stunt(name, x0, z0, dx, dz, phase)
    local l = math.sqrt(dx * dx + dz * dz)
    dx, dz = dx / l, dz / l
    local y0, y1 = B.lie(x0, z0), B.lie(x0 + dx * 26, z0 + dz * 26)
    B.schanze(x0 - dx * 8, B.lie(x0 - dx * 8, z0 - dz * 8), z0 - dz * 8, atan(dx, dz), 8, 3.2, 2.2)
    local top = B.lie(x0 - dx * 8, z0 - dz * 8) + 3.4
    local f = G.FOLK.stage(name, x0 + OX, y0, z0 + OZ, 3.6, { yaw = atan(dx, dz), move = function(f, now)
      local t = (now + phase) % 4.4
      local d, y, lean = 0, 0, 0
      if t < 1.0 then
        d = -8 - 14 * (1 - t)
        y = B.lie(x0 + dx * d, z0 + dz * d) + .2
      elseif t < 1.45 then
        local u = (t - 1.0) / .45
        d = -8 + 8 * u
        y = top - 3.4 + 3.4 * u ^ 1.5
      elseif t < 2.9 then
        local u = (t - 1.45) / 1.45
        d = 26 * u
        y = top + (y1 - top) * u + 22 * u * (1 - u)
      else
        d = 26 + 14 * (t - 2.9)
        y = B.lie(x0 + dx * d, z0 + dz * d) + .2
      end
      f.x, f.y, f.z = x0 + dx * d + OX, y, z0 + dz * d + OZ
    end })
    return f
  end

  local function folk()
    local F = G.FOLK
    if not F.active() then                                   -- schwache Geraete: gemalte Gruppen an den belebten Stellen
      local spr, n = G.R3H.spr, 0
      for _, p in ipairs({ { 134, -211 }, { 118, -184 }, { 163, -204 }, { 146, -176 }, { -12, -232 }, { -9, -108 }, { -60, 24 }, { 160, 44 }, { 60, 90 }, { 120, 262 }, { -58, 256 }, { -198, -62 }, { -196, 12 }, { 73, 47 } }) do
        n = n + 1
        G.R3H.addProp(spr["s13Fans" .. ("abc"):sub(n % 3 + 1, n % 3 + 1)], p[1] + OX, B.lie(p[1], p[2]), p[2] + OZ, 4.2, 170, n % 2 == 0)
      end
      return
    end
    --- p = { x, z [, y] }, to = Blickpunkt { x, z }
    local function put(name, x, z, h, to, when, y)
      return F.stage("burg_" .. name, x + OX, y or B.lie(x, z), z + OZ, h, { yaw = to and atan(to[1] - x, to[2] - z), when = when })
    end
    -- Turnierwiese: Publikum mit Wimpeln
    local fans = { "fanA", "fanB", "fanC", "fanD" }
    for i = 0, 10 do
      local z, side = -222 + (i // 2) * 9, i % 2 * 2 - 1                     -- beiderseits der Geraden
      local x = 134 - .554 * (z + 180) + side * 13
      put(fans[i % 4 + 1], x, z + side * 7, 3.6, { x - side * 13, z - 8 })
    end
    for i = 0, 2 do put(fans[(i + 2) % 4 + 1], -20 + i * 8, -233 - i, 3.6, { -24 + i * 8, -250 }) end
    -- Ruine
    put("wandererA", -9, -112, 3.6, { 2, -118 }, ruine) put("wandererB", -8, -104, 3.4, { -13, -110 }, ruine)
    put("staunt", 14, -84, 3.4, { 3, -90 }, ruine) put("laubkatze", 10, -47, 3.8, { -4, -56 }, ruine)
    put("schlaf", -26, -9, 3.4, { -60, -12 }, ruine, 3.6) put("staunt", -30, -26, 3.4, { -45, -34 }, ruine)
    -- Biketrail
    put("foerster", 26, 92, 3.9, { 10, 90 }) put("bikerC", 160, 36, 3.6, { 146, 24 }) put("fanC", 160, 42, 3.5, { 146, 30 }) put("fanA", 159, 48, 3.5, { 142, 44 }) put("wandererA", -76, 34, 3.5, { -67, 26 })
    stunt("burg_bikerA", 104, 116, -1, .30, 0) stunt("burg_bikerB", 172, 20, -.1, 1, 2.1)
    for i, p in ipairs({ { -58, 22 }, { -56, 28 }, { 84, 84 }, { 80, 86 }, { 30, 128 }, { 88, 168 } }) do put(i % 2 == 0 and "huhnB" or "huhnA", p[1], p[2], 2.4, { p[1] + 5, p[2] + 3 }) end
    -- Bach und Mutprobe
    put("angler", 84, B.bach(84) - B.bachW(84) - 3, 3.6, { 84, B.bach(84) + 10 }) put("angler", 0, B.bach(0) - 8, 3.4, { 0, B.bach(0) + 10 })
    put("nass", 58, B.bach(58) + B.bachW(58) + 4, 3.5, { 42, 200 })
    for i, n in ipairs({ "fanB", "fanD", "fanA", "fanC" }) do put(n, 124 - i % 2 * 5, 246 + i * 6, 3.6, { 138, 214 }) end     -- Zuschauer am breiten Bach
    local ring = put("badekatze", 145, 228, 5, { 131, 178 }, nil, -83.6)               -- treibt unter der Flugbahn
    local rx, rz = ring.x, ring.z
    ring.move = function(f, now) f.x, f.y, f.z, f.yaw = rx + sin(now * .4) * 3, -83.4 + sin(now * 1.7) * .3, rz + cos(now * .3) * 2, pi + sin(now * .5) * .5 end
    -- Hasenbruennele
    local q = S13.deko.SPRING
    for i, n in ipairs({ "hasenkatzeA", "hasenkatzeB", "hasenkatzeC" }) do local a = ({ .3, 1.9, -1.0 })[i] put(n, q[1] + cos(a) * 11.5, q[2] + sin(a) * 11.5, 3.7, { -60, 236 }) end
    for i = 0, 2 do put("hase", q[1] + cos(2.6 + i) * 11, q[2] + sin(2.6 + i) * 11, 2.6, { -60, 236 }) end
    for i, n in ipairs({ "jury10", "jury9", "jury3" }) do put(n, 26 - i * 6, 232 + i * 1.6, 4.2, { 41, 200 }) end
    -- Weinberg
    put("heuritter", -196, 12, 3.6, { -183, 6 }) put("fanB", -198, -62, 3.5, { -185, -62 }) put("fanD", -196, -66, 3.5, { -185, -64 })
    for i = 0, 4 do
      local a = i * 1.26
      put(i % 2 == 0 and "huhnA" or "huhnB", S13.coopAt[1] + cos(a) * 6.5, S13.coopAt[3] + sin(a) * 6.5, 2.4, { S13.coopAt[1] + cos(a) * 12, S13.coopAt[3] + sin(a) * 9 })
    end
    -- Burghof
    put("wache", 1.2, 41, 3.7, { 14, 62 }, burg, .1) put("wacheMuede", 26.4, 41, 3.7, { 14, 62 }, burg, .1)
    put("fischstand", -4, 21, 5.6, { 14, 24 }, burg, .1) put("waesche", -17, 26, 7, { 14, 20 }, burg, .1) put("staunt", 3, 14, 3.4, { 14, 22 }, burg, .1)
    put("raubritter", 41, -5, 3.9, { 52, -8 }, burg) put("fanA", 74, 44, 3.5, { 62, 44 }, burg) put("fanC", 72, 50, 3.5, { 60, 50 }, burg)
    -- Rittersaal: Tafelrunde, Rueststungen, Koenig auf der Empore
    local inside = { near = 150 }
    local function innen(name, x, y, z, h, to)
      return F.stage("burg_" .. name, x + OX, y + IY, z + IZ + OZ, h, { yaw = atan(to[1] - x, to[2] - z), near = inside.near })
    end
    local gast = { "gastA", "gastB", "gastC", "gastD" }
    for i = 0, 4 do for side = -1, 1, 2 do innen(gast[(i * 2 + (side + 1) // 2) % 4 + 1], side * 13, 2.9, 38.5 + i * 9.2, 4.4, { side * 6, 38 + i * 9.2 }) end end
    for _, z in ipairs({ 14, 48, 96 }) do for side = -1, 1, 2 do if not (z == 96 and side > 0) then innen("ruestung", side * 26.5, 0, z, 5.4, { 0, z }) end end end
    innen("koenig", 0, 14.2, 124, 5, { 0, 60 }) innen("fanB", -8, 12.6, 121, 3.6, { 0, 60 }) innen("fanD", 8, 12.6, 121, 3.6, { 0, 60 })
    innen("koch", -14.2, 0, 160, 4.4, { 2, 150 }) innen("staunt", -8, 0, 187.6, 3.8, { -10, 192 }) innen("huhnA", -21.8, 0, 130.2, 2.4, { 6, 154 })
    innen("schatzkatze", S13.towerX, 31, S13.towerZ - IZ, 6.5, { S13.towerX + 10, 170 })
    innen("fanC", S13.towerX - 9, 21, S13.towerZ - IZ - 6, 3.4, { S13.towerX - 30, 190 })
    -- Belagerung
    for i, k in ipairs(S13.catapults) do
      local f = put("katapult", k.x, k.z, 9, { 20, 0 }, sturm)
      f.wurf = function() local t, _, off = turn(k) return off and 9 or t end
      put(({ "fanA", "gastB", "fanB" })[i], k.x + 7, k.z + 3, 3.8, { 20, 0 }, sturm)
    end
    -- Angreifer rennen auf die Mauer zu, ueberlegen es sich am Graben anders und rennen zurueck
    for i = 0, 3 do
      local f = put(({ "gastB", "fanB", "gastD", "fanA" })[i + 1], 60, -120, 3.8, nil, sturm)
      f.move = function(f, now)
        local t = (now * .13 + i * .27) % 1
        local u = t < .5 and t * 2 or 2 - t * 2
        local x, z = 70 - 24 * u - i * 9, -122 + 50 * u
        f.x, f.y, f.z = x + OX, B.lie(x, z) + abs(sin(now * 9 + i)) * .5, z + OZ
        f.yaw = atan(-24, 50) + (t < .5 and 0 or pi)
      end
    end
    -- Die Geschuetzmeisterin an den Schleudern
    local s = G.segs[BAT.seg]
    local x, z = s.wx - OX + s.rx * 9 + s.tx * 2.6, s.wz - OZ + s.rz * 9 + s.tz * 2.6
    put("wache", x, z, 3.4, { 62, -110 }, sturm, s.wy + .4)
    F.stage("burg_sturmleiter", 36 + OX, B.lie(36, -14), -14 + OZ, 4.4, { yaw = pi / 2, lean = 0, when = sturm, near = 220 })
    F.stage("burg_sturmleiter", 37 + OX, B.lie(37, 23), 23 + OZ, 4.4, { yaw = pi / 2, lean = 0, when = sturm })
  end

  ---------------------------------------------------------------------------
  -- Hindernisse und Ereignisse
  ---------------------------------------------------------------------------
  local function pendler(kind, seg, amp, spd, phase, low, h, key, hitTxt, okTxt)
    return { kind = kind, seg = seg, z = (seg - 0.5) * G.SEG_LEN, amp = amp, spd = spd, phase = phase, low = low, h = h,
             hitKey = key and key .. "Hit", okKey = key and key .. "Ok", hitTxt = hitTxt, okTxt = okTxt, alertedLap = 0 }
  end

  -- Wohin die Katapulte zielen: { x, z, innen, Art, Querlagen }
  local TARGETS = {
    { 97, -114, "kraut", { -.4, .4, 0 } }, { 65, 12, "kraut", { .4, 0, -.45 } }, { 30, 67, "yarn", { 0, .4, -.4 } },
    { 100, 288, "kraut", { .4, -.4, 0 } }, { -153, 126, "yarn", { -.4, .1, .4 } }, { -181, -8, "kraut", { 0, -.45, .4 } },
  }

  -- Wo die Katapulte an der Burg einschlagen, je Katapult eine Stelle { x, y, z }
  local WALL = { { 12, 27, -26 }, { 33, 16, -6 }, { -14, 30, -26 } }

  function L.reset()
    S13.catapults = { { x = 62, z = -110, phase = 0 }, { x = 128, z = -130, phase = PERIOD / 3 }, { x = 30, z = -112, phase = PERIOD * 2 / 3 } }
    for _, k in ipairs(S13.catapults) do
      -- Wuerfe, die beim Treffer schon in der Luft sind, kommen noch an
      k.off = function(n)
        local start = (S13.siegeAt or 0) + n * PERIOD - k.phase
        return k.from ~= nil and start >= k.from and start < k.to
      end
    end
    S13.shots, S13.balls, S13.shotAt = {}, {}, {}
    local D = G.dynObs
    local hit, ok = "GACK! VORFAHRT FUER HUEHNER!", "HUHN MIT HELM. VORBILDLICH!"
    D[#D + 1] = pendler("huhn", at(-172, -112), .74, 1.0, .4, true, 2.3, "huhn", hit, ok)
    D[#D + 1] = pendler("huhn", at(30, 261), .70, 1.15, 2.0, true, 2.3, "huhn", hit, ok)
    D[#D + 1] = pendler("yarn", at(0, 112, true), .72, .9, 0, true, 2.4, nil, "WOLLE IM RITTERSAAL!", "AN DER WOLLE VORBEI!")
  end

  function L.siege()
    S13.siege, S13.siegeAt = true, G.raceTime or 0
    local hit, ok = "BONK! KOHL AUS DEM KATAPULT!", "DANEBEN! KRAUT UND RUEBEN!"
    for i, t in ipairs(TARGETS) do
      local k = S13.catapults[(i - 1) % 3 + 1]
      local wool = t[3] == "yarn"
      local ob = G.EVENTS.drop({ kind = t[3], seg = at(t[1], t[2]), lanes = t[4], period = PERIOD, phase = k.phase, quiet = k.off, warn = FLY, lie = 2.0, h = wool and 2.6 or 2.3, low = true, half = .36,
        hitKey = not wool and "krautHit" or nil, okKey = not wool and "krautOk" or nil, hitTxt = wool and "EINGEWICKELT! RIESENWOLLE!" or hit, okTxt = wool and "WOLLE VERFEHLT!" or ok })
      S13.shots[i] = { from = k, ob = ob, mesh = wool and "yarn" or "kraut" }
    end
  end

  ---------------------------------------------------------------------------
  -- Zurueckschiessen: Wer auf dem Wehrgang ueber eine Platte faehrt, loest die Schleuder daneben aus
  ---------------------------------------------------------------------------
  -- Jede Platte gehoert zu einem Katapult, von links nach rechts so, wie sie draussen stehen (BAT.at). Jeder Schuss sitzt, wer
  -- zwischen den Platten faehrt, schiesst nicht. Im WLAN meldet der Schuetze den Schuss (LKM|ITEM, Art "schleuder") mit der
  -- Rennzeit des Einschlags, damit ueberall dieselben Wuerfe ausfallen. Computergegner schiessen nicht, sonst schwiege die
  -- Belagerung die ganze Schlussrunde.
  function S13.shoot(r, i, hitAt)
    local k = S13.siege and S13.catapults and S13.catapults[BAT.at[i] or 0]
    if not k then return end
    for _, b in ipairs(S13.balls) do if b.i == i and abs(b.hit - hitAt) < .05 then return end end      -- doppelt gemeldet
    S13.balls[#S13.balls + 1] = { i = i, k = k, hit = hitAt, r = r }
    S13.shotAt[i] = hitAt - BAT.fly
    if not (k.to and hitAt < k.to) then k.from = hitAt end
    k.to = hitAt + BAT.quiet
    if r then G.PHYS.playAt("trick", r) end
  end

  function L.step()
    if not S13.siege then return end
    local now, zp = G.raceTime or 0, (BAT.seg - .5) * G.SEG_LEN
    for _, r in ipairs(G.racers or {}) do
      if r.isPlayer and not r.route and not r.finished then
        local zone = G.segs[floor(r.z / G.SEG_LEN) % G.NUM_SEGS + 1].zone
        if zone == S13.Z.WALK and r.s13Zone ~= zone then G.showBubble("WEHRGANG! UEBER DIE PLATTEN, ZURUECKSCHIESSEN!", 1.8, G.C.amber) end
        if r.s13Z and r.s13Z < zp and r.z >= zp and r.z - r.s13Z < 4 * G.SEG_LEN and (G.hopZ or 0) < 16 then
          for i, lane in ipairs(BAT.lanes) do
            if abs(r.x - lane) < BAT.half and now - (S13.shotAt[i] or -9) > BAT.load then
              local hit = floor((now + BAT.fly) * 10 + .5) / 10
              S13.shoot(r, i, hit)
              if G.MP.active then for _ = 1, 2 do G.MP.sendItem("schleuder", hit, lane, i) end end
            end
          end
        end
        r.s13Z, r.s13Zone = r.z, zone
      end
    end
    for j = #S13.balls, 1, -1 do
      local b = S13.balls[j]
      if not b.done and now >= b.hit then
        b.done = true
        if b.r and b.r.isPlayer then
          sfx.play("cheer")
          G.showBubble(G.trackQuip(b.r.drv, "treff", "VOLLTREFFER! EIN KATAPULT WENIGER!"), 1.6, G.C.gold)
        end
      elseif now > b.hit + 1 then table.remove(S13.balls, j) end
    end
  end

  --- Schleudern, fliegende Wolle und eingewickelte Katapulte
  local function battery(near)
    local M3, s, now = G.M3, G.segs[BAT.seg], G.raceTime or 0
    local yarn, dust = M3.id.yarn, M3.id.staub
    local yaw = atan(s.tx, s.tz)
    local function place(p) return s.wx + s.rx * p[1] + s.tx * p[3], s.wy + p[2], s.wz + s.rz * p[1] + s.tz * p[3] end
    if M3.id.schleuder and near(s.wx, s.wy, s.wz, full() and 130 or 75) then
      r3d.mesh(M3.id.schleuder, s.wx, s.wy, s.wz, yaw, 1, 0, 0)
      for i, p in ipairs(M3.SLINGS) do
        local x, y, z = place(p)
        if now - (S13.shotAt[i] or -9) > BAT.load then r3d.mesh(yarn, x, y, z, yaw, .95, 0, 0) end
      end
    end
    for _, b in ipairs(S13.balls) do
      local u = 1 - (b.hit - now) / BAT.fly
      local x1, y1, z1 = b.k.x + OX, B.lie(b.k.x, b.k.z) + 6, b.k.z + OZ
      if u >= 0 and u < 1 then
        local x, y, z = place(M3.SLINGS[b.i])
        r3d.mesh(yarn, x + (x1 - x) * u, y + (y1 - y) * u + 60 * u * (1 - u), z + (z1 - z) * u, u * 5, 1 + 3.2 * u, u * 12, 0)
      elseif u >= 1 and near(x1, y1, z1, 260) then
        local v = min(1, now - b.hit)
        for q = 0, full() and 5 or 1 do r3d.mesh(dust, x1 + cos(q * 1.1) * 9 * v, y1 + sin(q * 1.1) * 6 * v, z1 + 3, q, 8 * sin(pi * min(1, .25 + v * .75)), q, 0) end
      end
    end
    for _, k in ipairs(S13.catapults) do
      if k.from and now >= k.from and now < k.to and near(k.x + OX, 0, k.z + OZ, 260) then       -- die Wolle rollt sich am Ende ab
        r3d.mesh(yarn, k.x + OX, B.lie(k.x, k.z) + 6.2, k.z + OZ, 1, 5.4 * min(1, (k.to - now) / 2), sin(now * 3) * .1, 0)
      end
    end
  end

  --- Fackeln und Fenster der Burg leuchten erst, wenn sie steht
  function L.lights()
    local N = G.NIGHT
    for i, t in ipairs(S13.torches) do N.lamp(t[1] + OX, t[2], t[3] + OZ, "fire", 1.9, 15, "fire", i * 1.7) end
    for _, w in ipairs(B.windows or {}) do N.lamp(w[1] + OX, w[2], w[3] + OZ, "warm", 1.0) end
  end

  ---------------------------------------------------------------------------
  -- Je Bild
  ---------------------------------------------------------------------------
  local function dust(t, near)
    local id = G.M3.id.staub
    if not id then return end
    local n = full() and 34 or 14
    for i = 0, n - 1 do
      local a, start = i * 2.4, (i * 7 % 10) * .06
      local u = (t - start) / (DUST - start - .2)
      if u > 0 and u < 1 then
        local r = 16 + (i * 13 % 30) + u * 22
        local size = 26 * sin(min(1, u * 2.6) * pi / 2) * (u > .55 and max(0, 1 - (u - .55) / .45) or 1)
        r3d.mesh(id, OX + cos(a) * r, 6 + (i * 11 % 46) * min(1, .4 + u) + u * 10, OZ + 2 + sin(a) * r, a + u, size, u * .5, 0)
      end
    end
  end

  function L.push(now, near)
    local M3 = G.M3
    if not M3.id then return end
    -- Absperrung: in Runde 1 vor der Bruecke, danach vor dem Weg zur Ruine
    local segs, i = G.segs, S13.built and S13.ruinGate or S13.stub - 1
    if S13.built then segs = S13.ruin.segs end
    local s = segs[i]
    if M3.id.boom and near(s.wx, s.wy, s.wz, 170) then
      local o = s.hw + .6
      r3d.mesh(M3.id.boom, s.wx + s.rx * o, s.wy + 1.9, s.wz + s.rz * o, atan(s.tx, s.tz), s.hw * 1.05, 0, 0)
      r3d.mesh(M3.id.signNo, s.wx - s.tx * .5, s.wy + 3.6, s.wz - s.tz * .5, atan(s.tx, s.tz), 1.5, 0, 0)
    end
    local at = S13.raisedAt()
    if at and now - at < DUST then dust(now - at, near) end
    if S13.siege then battery(near) end
    if S13.siege then                                      -- was gerade durch die Luft fliegt
      -- Jeder Wurf trifft auch die Mauer. Das ist nur zum Ansehen, vor allem von der Geraden auf der Turnierwiese aus.
      for i, k in ipairs(S13.catapults) do
        local t, _, off = turn(k)
        local w = WALL[i]
        local x, y, z = w[1] + OX, w[2], w[3] + OZ
        if off or i > 1 and not full() then                      -- Tab5: nur ein Katapult trifft die Mauer
        elseif t > .12 and t < FLY and M3.id.kraut and near(x, y, z, 260) then
          local u = (t - .12) / (FLY - .12)
          local x0, y0, z0 = k.x + OX, B.lie(k.x, k.z) + 14, k.z + OZ
          r3d.mesh(M3.id.kraut, x0 + (x - x0) * u, y0 + (y - y0) * u + 90 * u * (1 - u), z0 + (z - z0) * u, u * 5, 4.4, u * 9)
        elseif t >= FLY and t < FLY + .7 and M3.id.staub and near(x, y, z, 260) then
          local u = (t - FLY) / .7
          for q = 0, full() and 4 or 1 do r3d.mesh(M3.id.staub, x + cos(q * 1.3) * 7 * u, y + sin(q * 1.3) * 5 * u, z - 2 - 4 * u, q, 7 * sin(pi * min(1, .25 + u * .75)), q, 0) end
        end
      end
      for _, q in ipairs(S13.shots) do
        local t, n, off = turn(q.from)
        if not off and t > .12 and t < FLY - .45 and M3.id[q.mesh] then
          local ob, u = q.ob, (t - .12) / (FLY - .57)
          local x, y, z = G.evalTrack3D(ob.z, ob.lanes[n % #ob.lanes + 1])
          local x0, y0, z0 = q.from.x + OX, B.lie(q.from.x, q.from.z) + 11, q.from.z + OZ
          r3d.mesh(M3.id[q.mesh], x0 + (x - x0) * u, y0 + (y + 15.5 - y0) * u + 120 * u * (1 - u), z0 + (z - z0) * u, u * 5, ob.h * 1.5, u * 9)
        end
      end
    end
  end

  L.folk = folk
  return L
end
