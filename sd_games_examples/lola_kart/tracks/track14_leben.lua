-- Lola-Kart 3D · Strecke 14: Fallen, Lichter, Figuren und alles, was sich im Rennen veraendert
--
-- Fallen:  Trittplatten (S14.plates) loesen Pustepfeile aus, Fischgraeten pendeln in der Galerie (G.dynObs) und am Pendelsteg.
-- Umbau:   Mitte: Der Urwaldriese stuerzt um. Er versperrt die Haengebruecke, sein hohler Stamm ist die neue Bruecke
--          (Route S14.riese, detour). Finale: Hochwasser am Dschungelufer, alle fahren oben durch die Wipfel (S14.wipfel).
-- Alles haengt an G.raceTime. Ob eine Falle trifft, entscheidet nur das Geraet, dem das Kart gehoert (PHYS.trip),
-- im WLAN muss dafuer nichts gesendet werden.
return function(G, S14, K)
  local L = {}
  local sin, cos, pi, abs, min, max, floor, atan, asin, sqrt = math.sin, math.cos, math.pi, math.abs, math.min, math.max, math.floor, math.atan, math.asin, math.sqrt
  local OX, OZ, T, Z = S14.OX, S14.OZ, K.T, S14.Z
  local full = S14.full
  local rgb = gfx.rgb
  local FALL = 2.6                                   -- so lange faellt der Urwaldriese (Sekunden)
  local DART = { delay = .42, fly = .55, rows = 3, gap = .24, load = 2.6 }
  local plates, gems, flies

  local function clock() return G.raceTime or 0 end
  local function at(x, z) return S14.at(x, z) end
  local function segZ(i) return (i - .5) * G.SEG_LEN end

  function L.release() plates, gems, flies = nil, nil, nil end
  function L.begin() plates, gems, flies = {}, {}, {} end

  ---------------------------------------------------------------------------
  -- Gebautes: Schaetze in der Kammer, Blasrohre neben den Trittplatten
  ---------------------------------------------------------------------------
  local JEWEL = { { 232, 52, 74 }, { 60, 210, 130 }, { 70, 140, 250 }, { 206, 92, 240 }, { 255, 150, 40 } }
  local function pile(x, y, z, r, h)
    local n, m = full() and 14 or 6, full() and 5 or 2
    local GOLD = S14.bauten.GOLD
    K.maxD = full() and 150 or 90
    S14.bauten.ell({ x, y - .4, z }, r, h, r * .9, n, m, function(k, i) return (i * 5 + k * 3) % 7 == 0 and { 255, 240, 150 } or (i + k) % 3 == 0 and { 226, 158, 44 } or GOLD end, true)
    if full() then
      for k = 1, 16 do                                                                          -- lose Muenzen
        local a, d = k * 2.4, r * (.35 + .75 * K.rnd())
        local px, pz = x + cos(a) * d, z + sin(a) * d * .9
        local py = y - .3 + h * sqrt(max(0, 1 - (d / r) ^ 2)) + .12
        local q, t = .55, K.rnd() * .5
        K.quad({ px - q, py, pz - q }, { px + q, py + t, pz - q }, { px + q, py + t, pz + q }, { px - q, py, pz + q }, { 255, 226, 110 }, nil, 1, 1, { 0, 1, 0 })
      end
    end
    for k = 1, full() and 5 or 1 do                                                             -- Edelsteine
      local a = k * 1.9 + x
      local d = r * .55
      local px, pz = x + cos(a) * d, z + sin(a) * d
      local py = y + h * .8
      local c, w = JEWEL[(k + floor(z)) % 5 + 1], .75
      for q = 0, 3 do
        local b, e = q * pi / 2, (q + 1) * pi / 2
        K.tri({ px + cos(b) * w, py, pz + sin(b) * w }, { px + cos(e) * w, py, pz + sin(e) * w }, { px, py + 1.3, pz }, { min(255, c[1] + q * 14), min(255, c[2] + q * 14), min(255, c[3] + q * 14) }, { cos(b), .5, sin(b) })
      end
      gems[#gems + 1] = { px, py + 1, pz }
    end
    gems[#gems + 1] = { x, y + h + .4, z }
  end

  local function chest(x, y, z, side)
    K.box(x - 1.7, y, z - 2.6, x + 1.7, y + 2.2, z + 2.6, { 150, 92, 48 }, T.WOOD)
    K.box(x - 1.8, y + .9, z - 2.7, x + 1.8, y + 1.3, z + 2.7, { 246, 196, 70 })
    K.quad({ x + side * 1.7, y + 2.2, z - 2.6 }, { x + side * 1.7, y + 2.2, z + 2.6 }, { x + side * 2.9, y + 5, z + 2.6 }, { x + side * 2.9, y + 5, z - 2.6 }, { 176, 112, 60 }, T.WOOD, 2, 1, { -side, .4, 0 })
    pile(x, y + 1.7, z, 1.9, 1.5)
  end

  local function treasure()
    for i, p in ipairs({ { -13.6, 158, 4.4, 4.6 }, { 13.8, 162, 4.8, 5.4 }, { -14, 176, 5, 6 }, { 13.6, 181, 4.2, 4.2 }, { -13.4, 196, 4.4, 4.8 }, { 14, 201, 5, 6.2 } }) do
      if full() or i % 2 == 0 then pile(p[1], 8, p[2], p[3], p[4]) end
    end
    chest(-13.2, 8, 167, -1)
    if full() then chest(13.4, 8, 171.5, 1) chest(13.2, 8, 191, 1) chest(-13.2, 8, 186, -1) end
    -- der Goldberg unter der Schanze: Die Bahn springt darueber (S14.hops)
    for k = 0, full() and 7 or 2 do local z = 180 + k * (full() and 1.6 or 4) pile(-8.6, 7.6, z, 1.5, 1.2) pile(8.6, 7.6, z, 1.5, 1.2) end
  end

  --- Trittplatte auf der Bahn; die Pfeile fliegen `ahead` Segmente dahinter quer, aus zwei steinernen Katzenmaeulern
  local function plate(x, z, lanes, ahead)
    local i = at(x, z)
    local p = { seg = i, lanes = lanes, aim = i + ahead, shot = -9, dir = #plates % 2 == 0 and 1 or -1 }
    plates[#plates + 1] = p
    local s = G.segs[p.aim]
    K.maxD = 190
    for side = -1, 1, 2 do
      local o = side * (s.hw + 3.2)
      local px, pz = s.wx - OX + s.rx * o, s.wz - OZ + s.rz * o
      for _ = 1, 30 do if S14.natur.nearRoad(px, pz) > 4.8 and not S14.natur.inWay(px, s.wy + 2.5, pz, 3) then break end px, pz = px + s.rx * side, pz + s.rz * side end      -- nicht in den Nebenweg
      local y = s.wy
      K.box(px - 1.5, y - 3, pz - 1.5, px + 1.5, y + 4.4, pz + 1.5, { 218, 206, 172 }, T.CARVE, 6)
      local nx, nz = -s.rx * side, -s.rz * side
      local fx, fz = px + nx * 2.2, pz + nz * 2.2
      local function q(a, b, u, v, col, d) K.quad({ fx + s.tx * a + nx * d, y + v, fz + s.tz * a + nz * d }, { fx + s.tx * b + nx * d, y + v, fz + s.tz * b + nz * d }, { fx + s.tx * b + nx * d, y + u, fz + s.tz * b + nz * d }, { fx + s.tx * a + nx * d, y + u, fz + s.tz * a + nz * d }, col, nil, 1, 1, { nx, 0, nz }) end
      q(-.9, .9, .9, 2.0, { 40, 30, 34 }, 0) q(-1.1, -.4, 2.6, 3.3, { 250, 210, 70 }, 0) q(.4, 1.1, 2.6, 3.3, { 250, 210, 70 }, 0)
      for e = -1, 1, 2 do K.tri({ px + s.tx * e * 1.4 - s.tx * .7, y + 4.4, pz + s.tz * e * 1.4 - s.tz * .7 }, { px + s.tx * e * 1.4 + s.tx * .4, y + 4.4, pz + s.tz * e * 1.4 + s.tz * .4 }, { px + s.tx * e * 1.6, y + 6.4, pz + s.tz * e * 1.6 }, { 206, 194, 160 }, { nx, 0, nz }) end
    end
    K.maxD = 0
  end

  function L.build()
    L.fences(S14.riese, "zaunR")
    L.fences(S14.wipfel, "zaunW")
    treasure()
    plate(60, -126, { -.5, .5 }, 9)
    plate(-127, 132, { -.45, .45 }, 9)
    plate(-150, -168, { -.45, .45 }, 9)
    S14.plates = plates
    for k = 1, full() and 34 or 0 do                                                            -- Gluehwuermchen im Dickicht
      local s = G.segs[at(({ 24, 84, 118, -140, -150, -120 })[k % 6 + 1], ({ -118, -146, -132, -130, -176, -210 })[k % 6 + 1]) + k % 9 - 4]
      local o = (k % 2 == 0 and 1 or -1) * (s.hw + 2 + 9 * K.rnd())
      flies[k] = { s.wx + s.rx * o, s.wy + 1.5 + 5 * K.rnd(), s.wz + s.rz * o, k * 1.7 }
    end
  end

  ---------------------------------------------------------------------------
  -- Hindernisse und Figuren
  ---------------------------------------------------------------------------
  local function swing(kind, i, amp, spd, phase, low, h, hitKey, okKey, hit, ok)
    return { kind = kind, seg = i, z = segZ(i), amp = amp, spd = spd, phase = phase, low = low, h = h, hitKey = hitKey, okKey = okKey, hitTxt = hit, okTxt = ok, alertedLap = 0 }
  end

  function L.reset()
    local D = G.dynObs
    local kind = G.M3.id and G.M3.id.graete and "graete" or "yarn"
    local hit, ok = "KLONK! FISCHGRAETE!", "DURCH DIE GRAETE GEMOGELT!"
    D[#D + 1] = swing(kind, at(99, 150), .78, 1.5, 0, false, 2.4, "graeteHit", "graeteOk", hit, ok)
    D[#D + 1] = swing(kind, at(90, 116), .78, 1.7, 2.1, false, 2.4, "graeteHit", "graeteOk", hit, ok)
  end

  function L.folk()
    local N, stage = S14.natur, G.FOLK.stage
    local function by(name, i, off, h, o, y)                                                    -- neben die Bahn, schaut zur Strecke
      local s = type(i) == "table" and S14[i[1]].segs[i[2]] or G.segs[i]
      local x, z = s.wx + s.rx * off, s.wz + s.rz * off
      o = o or {}
      if o.yaw == nil then o.yaw = atan(-s.rx * off, -s.rz * off) end
      return stage("tempel_" .. name, x, y or N.lie(x - OX, z - OZ), z, h, o)
    end
    by("forscher", at(0, -214), 13.5, 4.4) by("graeber", at(0, -236), -13, 4)
    by("affe", at(38, -113), 10.6, 4.2) by("affeBeute", at(96, -147), 10.8, 4.4) by("affeWink", at(-150, -160), 11, 4.2) by("affe", at(-122, -209), 11, 4)
    by("faultier", at(-134, -108), 12, 6, { move = function(f, now) f.y0 = f.y0 or f.y f.y = f.y0 + sin(now * .7) * .3 end }) 
    by("papagei", at(74, -138), -11, 3) by("papagei", at(130, -96), 11, 3) by("papagei", at(-146, -140), -11, 3)
    -- Tempelkatzen verehren die Statue
    for k, p in ipairs({ { -20, 122, "A" }, { -16, 114, "B" }, { -22, 108, "C" }, { 24, 110, "B" }, { 30, 118, "A" }, { 20, 124, "C" } }) do
      stage("tempel_priester" .. p[3], p[1] + OX, 7.95, p[2] + OZ, 3.8, { yaw = atan(-p[1], 60) + (k % 2 == 0 and .3 or -.3) + pi })
    end
    -- Affen bewohnen die Wipfel und den gestuerzten Riesen
    local w = S14.wipfel
    for k = 1, 3 do by(k == 2 and "affeBeute" or "affeWink", { "wipfel", w.from + floor((w.to - w.from) * k / 4) }, (k % 2 == 0 and 1 or -1) * (w.hw + 1.6), 4, nil, w.segs[w.from + floor((w.to - w.from) * k / 4)].wy + .3) end
    -- Papageien ziehen Kreise ueber der Schlucht
    for k = 1, 3 do stage("tempel_papagei", OX + 60, 34, OZ - 6, 3.4, { near = 300, move = function(f, now)
      local a = now * .35 + k * 2.1
      f.x, f.z, f.y, f.yaw = OX + 50 + cos(a) * 52, OZ - 8 + sin(a) * 22, 30 + 6 * sin(a * 2 + k), -a
    end }) end
  end

  ---------------------------------------------------------------------------
  -- Veraenderungen
  ---------------------------------------------------------------------------
  --- Mitte: Die Augen der Statue leuchten auf, der Urwaldriese kippt ueber die Schlucht
  function L.wake()
    if S14.awake then return end
    S14.awake = clock()
    G.camShake = max(G.camShake or 0, .2)
    sfx.play("stomp")
    local D = G.dynObs
    D[#D + 1] = swing("yarn", at(24, 64), .7, 1.0, 0, true, 2.4, "wolleHit", "wolleOk", "EINGEWICKELT! STATUENWOLLE!", "AN DER WOLLE VORBEI!")
    D[#D + 1] = swing("yarn", at(0, 112), .7, 1.2, 1.7, true, 2.4, "wolleHit", "wolleOk", "EINGEWICKELT! STATUENWOLLE!", "AN DER WOLLE VORBEI!")
  end

  function L.flood()
    S14.flood = clock()
    S14.wipfel.open = true
    G.EVENTS.rain = true
    if G.EVENTS.wetDoor then G.EVENTS.wetDoor() end
  end

  --- Liegt der Stamm schon? Danach gilt die neue Bruecke
  function S14.lies() return S14.awake and clock() - S14.awake >= FALL end

  ---------------------------------------------------------------------------
  -- Je Physikschritt
  ---------------------------------------------------------------------------
  local function hurt(r, key, txt)
    if G.PHYS.trip(r, .85, .5, r.isPlayer and G.trackQuip(r.drv, key, txt) or nil, G.C.amber) and r.isPlayer then sfx.play("hiss") if key == "pfeilHit" and G.PROG then G.PROG.run.dartHit = true end end
  end

  local function stepPlates(now)
    for _, p in ipairs(plates) do
      local z, za = segZ(p.seg), segZ(p.aim)
      for _, r in ipairs(G.racers) do
        if not r.route and not r.finished then
          local last = r.s14Z
          local low = not r.isPlayer or (G.hopZ or 0) < 16
          if last and last < z and r.z >= z and r.z - last < 6 * G.SEG_LEN and low and now - p.shot > DART.load then
            for _, lane in ipairs(p.lanes) do
              if abs(r.x - lane) < .26 then
                p.shot = now
                G.PHYS.playAt("hop", r)
                if r.isPlayer then G.showBubble("KLICK! PFEILE! HUEPFEN!", 1.1, G.C.orange) end
              end
            end
          end
          local t = now - p.shot - DART.delay
          if t > 0 and t < DART.fly + DART.rows * DART.gap and low and G.PHYS.ownsRacer(r) and (r.spinTimer or 0) <= 0 and (r.blinkTimer or 0) <= 0 then
            for k = 0, DART.rows - 1 do
              local u = (t - k * DART.gap) / DART.fly
              local x = p.dir * (k % 2 == 0 and 1 or -1) * (1.3 - 2.6 * u)
              if u > 0 and u < 1 and abs(r.z - (za + (k - 1) * 1.6 * G.SEG_LEN)) < 70 and abs(r.x - x) < .24 then hurt(r, "pfeilHit", "PIEKS! PUSTEPFEIL!") end
            end
          end
        end
      end
    end
  end

  local function lateral(w, ahead) return w.amp * sin((G.EVENTS.now(game.time()) + (ahead or 0)) * w.spd + w.ph) end
  L.lateral = lateral
  local STEG_HALF = .46                               -- halbe Trefferbreite: Fischkopf und halbes Kart, der Steg ist nur 4.4 breit je Seite
  --- Computerfahrer schauen voraus und nehmen die Seite, auf der die Graete bei ihrer Ankunft nicht ist (core/ai.lua)
  function L.stegLane(r)
    for _, w in ipairs(S14.swings) do
      local dz = w.z - r.z
      if dz > -90 and dz < 900 then return lateral(w, max(0, dz) / max(600, r.speed or 0)) > 0 and -.62 or .62 end
    end
  end
  local function stepSteg()
    for _, r in ipairs(G.racers) do
      if r.route == S14.steg and not r.finished and G.PHYS.ownsRacer(r) then
        for _, w in ipairs(S14.swings) do
          if abs(r.z - w.z) < 85 and (r.spinTimer or 0) <= 0 and (r.blinkTimer or 0) <= 0 and abs(r.x - lateral(w)) < (r.isPlayer and STEG_HALF or .34) then hurt(r, "graeteHit", "KLONK! FISCHGRAETE!") end
        end
      end
    end
  end

  function L.step(dt, now)
    if not (plates and G.racers) or G.state ~= "race" then return end
    local t = clock()
    stepPlates(t)
    stepSteg()
    for _, r in ipairs(G.racers) do r.s14Z = r.z end
    if S14.awake and not S14.riese.open and t - S14.awake >= FALL then
      S14.riese.open = true
      G.camShake = max(G.camShake or 0, .45)
      sfx.play("stomp")
    end
  end

  ---------------------------------------------------------------------------
  -- Lichter: render/atmosphere.lua ruft das je Bild auf. roof = 1 unter Tage, power = Staerke der Lampen
  ---------------------------------------------------------------------------
  local KIND = { teal = 5, blue = 6, violet = 7, pink = 8, green = 9, fire = 10, gold = 3 }
  local HALO
  local function toneOf(l)
    for name, c in pairs(S14.hoehle.TONES) do if c == l.col then return name end end
    return l.tone or "gold"
  end

  local GLOW
  function L.lights(now, cs, roof, power, split)
    local list = S14.hoehle.lights()
    if not list then return end
    if not HALO then
      HALO = { teal = rgb(60, 240, 226), blue = rgb(90, 140, 255), violet = rgb(180, 104, 255), pink = rgb(255, 110, 200), green = rgb(140, 255, 110), fire = rgb(255, 156, 60), gold = rgb(255, 214, 100) }
    end
    local cx, cy, cz = cs.cam3dX, cs.cam3dY, cs.cam3dZ
    local fx, fz = sin(cs.cam3dYaw or 0), cos(cs.cam3dYaw or 0)
    local best, lamps = {}, split and 6 or 10
    for i = 1, #list do
      local l = list[i]
      l.name = l.name or toneOf(l)
      local x, y, z = l.x + OX, l.y, l.z + OZ
      local dx, dy, dz = x - cx, y - cy, z - cz
      local d2 = dx * dx + dy * dy + dz * dz
      local eye = l.kind == "eye"
      if d2 < (eye and 230 or 130) ^ 2 and dx * fx + dz * fz > -l.r then
        local f = 1
        if l.kind == "fire" then f = .82 + .10 * sin(now * 11 + i * 2.1) + .08 * sin(now * 23 + i)
        elseif l.kind == "pulse" then f = .72 + .28 * sin(now * 1.6 + i * 1.3)
        elseif l.kind == "glint" then f = .8 + .2 * sin(now * 3.1 + i * 2.7) end
        if l.halo > 0 and dx * fx + dz * fz > 1 then
          r3d.flare(x, y + (l.kind == "fire" and .3 or 0), z, l.halo * (l.kind == "fire" and .85 + .2 * f or 1), HALO[l.name], (eye and (S14.awake and .9 or .45) or .62) * f)
          if l.kind == "fire" then r3d.flare(x, y + .5, z, l.halo * .42, HALO.gold, .95 * f) end
        end
        if not eye and power > .03 and d2 < 105 * 105 then best[#best + 1] = { d2, x, y, z, KIND[l.name], l.r * 1.25, f * (l.dim or 1) } end
      end
    end
    table.sort(best, function(a, b) return a[1] < b[1] end)
    for i = 1, min(lamps, #best) do local b = best[i] r3d.lamp(b[5], b[2], b[3], b[4], 0, 0, 0, b[6], 0, .84 * b[7]) end
    if gems then                                                                                 -- Schaetze funkeln
      for i, g in ipairs(gems) do
        local x, y, z = g[1] + OX, g[2], g[3] + OZ
        local dx, dz = x - cx, z - cz
        if dx * dx + dz * dz < 90 * 90 and dx * fx + dz * fz > 1 then
          local s = sin(now * (1.7 + i % 5 * .4) + i * 2.3)
          if s > .55 then r3d.flare(x, y, z, 1.5 * (s - .5) * 2, i % 3 == 0 and HALO.teal or i % 7 == 0 and HALO.pink or HALO.gold, (s - .55) * 2.2) end
        end
      end
    end
    if flies then
      for _, q in ipairs(flies) do
        local x, y, z = q[1] + sin(now * .8 + q[4]) * 1.6, q[2] + sin(now * 1.3 + q[4] * 2) * .9, q[3] + cos(now * .7 + q[4]) * 1.6
        local dx, dz = x - cx, z - cz
        if dx * dx + dz * dz < 80 * 80 and dx * fx + dz * fz > 1 then r3d.flare(x, y, z, .55, HALO.green, .75 * max(0, sin(now * 2 + q[4] * 3))) end
      end
    end
    -- die Augen der Statue, sobald sie erwacht ist
    for k, e in ipairs(S14.bauten.STATUE.eyes) do
      local dx, dz = e[1] + OX - cx, e[3] + OZ - cz
      if S14.awake and roof < .5 and dx * dx + dz * dz < 420 * 420 and dx * fx + dz * fz > 1 then
        r3d.flare(e[1] + OX, e[2], e[3] + OZ, 6 + sin(now * 3 + k) * .6, HALO.green, .95)
      end
    end
  end

  ---------------------------------------------------------------------------
  -- Je Bild: bewegliche Modelle
  ---------------------------------------------------------------------------
  local function barrier(list, i, near)
    local id, s = G.M3.id, list[i]
    if not (s and id.boom and near(s.wx, s.wy, s.wz, 190)) then return end
    local o = s.hw + .6
    local h = atan(s.tx, s.tz)
    r3d.mesh(id.boom, s.wx + s.rx * o, s.wy + 1.9, s.wz + s.rz * o, h, s.hw * 1.05, 0, 0)
    r3d.mesh(id.signNo, s.wx - s.tx * .5, s.wy + 3.6, s.wz - s.tz * .5, h, 1.5, 0, 0)
  end

  --- Umleitung: vorher das Gelaender der Hauptstrecke quer davor, danach rot-weisse Bretter, die auf den neuen Weg lenken.
  --- Die Modelle entstehen einmal je Spielstart und bleiben (G.S14Meshes), die Lage der Bahnen aendert sich ja nicht.
  local function railMesh(name, pieces, y0, y1, cols, post)
    local store = G.S14Meshes or {}
    G.S14Meshes = store
    name = name .. (full() and "+" or "-")
    local x0, h0, z0 = pieces[1][1], pieces[1][2], pieces[1][3]
    if not store[name] then
      local m = G.M3.newMesh()
      local function quad(a, b, c, d, col)
        local i = m.n
        m:vert(a[1], a[2], a[3]) m:vert(b[1], b[2], b[3]) m:vert(c[1], c[2], c[3]) m:vert(d[1], d[2], d[3])
        local f = m.f
        for _, o in ipairs({ { 1, 2, 3, 4 }, { 4, 3, 2, 1 } }) do f[#f + 1], f[#f + 2], f[#f + 3], f[#f + 4], f[#f + 5] = i + o[1], i + o[2], i + o[3], i + o[4], col end
      end
      for k, p in ipairs(pieces) do
        local a, b = { p[1] - x0, p[2] - h0, p[3] - z0 }, { p[4] - x0, p[5] - h0, p[6] - z0 }
        quad({ a[1], a[2] + y1, a[3] }, { b[1], b[2] + y1, b[3] }, { b[1], b[2] + y0, b[3] }, { a[1], a[2] + y0, a[3] }, cols[k % #cols + 1])
        if k % (full() and 2 or 4) == 1 then m:box(a[1] - .24, a[2] - .6, a[3] - .24, a[1] + .24, a[2] + y1 + .35, a[3] + .24, post) end
        if k == #pieces then m:box(b[1] - .24, b[2] - .6, b[3] - .24, b[1] + .24, b[2] + y1 + .35, b[3] + .24, post) end
      end
      store[name] = { r3d.mesh_def(m.v, m.f), #m.f // 5 }
    end
    return { store[name][1], x0, h0, z0 }
  end

  function L.fences(rt, key)
    local wood, dark, red, white = rgb(172, 124, 78), rgb(118, 82, 52), G.C.red, G.C.white
    local F = { shut = {}, lead = {} }
    for k = 1, 2 do
      if #rt.shut[k] > 0 then F.shut[#F.shut + 1] = railMesh(key .. "zu" .. k, rt.shut[k], 1.45, 1.9, { wood }, dark) end
      local line, p = k == 1 and rt.lead0 or rt.lead1, {}
      local step = full() and 1 or 2
      for i = 1, #line - 1, step do local a, b = line[i], line[min(#line, i + step)] p[#p + 1] = { a[1], a[2], a[3], b[1], b[2], b[3] } end
      if #p > 0 then F.lead[k] = railMesh(key .. "auf" .. k, p, 1.0, 1.75, { red, white }, dark) end
    end
    rt.shut, rt.lead0, rt.lead1 = nil, nil, nil
    -- erste und letzte Stelle, an der beide Bahnen nebeneinander liegen: dahinter steht die Schranke
    for i = rt.from, rt.to do if rt.segs[i].free > 1 then F.at = i break end end
    rt.fences = F
  end

  local function detour(rt, near)
    local F = rt.fences
    if not F then return end
    local function put(m) if m and near(m[2], m[3], m[4], 190) then r3d.mesh(m[1], m[2], m[3] + .1, m[4], 0, 1, 0, 0) end end
    if not rt.open then
      for _, m in ipairs(F.shut) do put(m) end
      barrier(rt.segs, F.at, near)
      return
    end
    put(F.lead[1])
    barrier(G.segs, F.at, near)
    local busy = false                                       -- wer beim Ereignis schon dahinter war, faehrt hier noch heraus
    for _, r in ipairs(G.racers or {}) do
      local i = r.z // G.SEG_LEN + 1
      if not r.route and i > rt.from and i < rt.to + 1 then busy = true end
    end
    if not busy then put(F.lead[2]) end
  end

  local function puff(x, y, z, u, size, n)
    local id = G.M3.id.staub
    if not id or u <= 0 or u >= 1 then return end
    for q = 0, n - 1 do
      local a = q * 2 * pi / n
      r3d.mesh(id, x + cos(a) * size * (.4 + u), y + u * size * .5, z + sin(a) * size * (.4 + u), a, size * sin(pi * min(1, .3 + u * .7)), q, 0)
    end
  end

  local FLOOD = { "floodA", "floodB" }
  function L.push(now, near, cx, cy, cz)
    local M3, id, t = G.M3, G.M3.id, clock()
    if not (id and plates) then return end
    -- Trittplatten und Pfeile
    for _, p in ipairs(plates) do
      local s = G.segs[p.seg]
      if near(s.wx, s.wy, s.wz, 120) then
        local down = t - p.shot < .5
        for _, lane in ipairs(p.lanes) do
          local x, y, z, tx, _, tz = G.evalTrack3D(segZ(p.seg), lane)
          if id.platte then r3d.mesh(id.platte, x, y + (down and .20 or .36), z, atan(tx, tz), 1, 0, 0) end
        end
      end
      local u0 = t - p.shot - DART.delay
      if u0 > -.4 and u0 < 2 then
        for k = 0, DART.rows - 1 do
          local u = (u0 - k * DART.gap) / DART.fly
          if u > 0 and u < 1 then
            local dir = p.dir * (k % 2 == 0 and 1 or -1)
            local x, y, z, _, _, _, rx, rz = G.evalTrack3D(segZ(p.aim) + (k - 1) * 1.6 * G.SEG_LEN, dir * (1.3 - 2.6 * u))
            if id.pfeil then r3d.mesh(id.pfeil, x, y + 1.25, z, atan(-rx * dir, -rz * dir), 1.7, 0, now * 9)
            else r3d.mesh(id.yarn, x, y + 1, z, now * 9, .5, 0, 0) end
          end
        end
      end
    end
    -- Graeten am Pendelsteg
    for _, w in ipairs(S14.swings or {}) do
      if near(w.x, w.y, w.zz, 170) then
        local lat = lateral(w) * w.hw
        local a = asin(max(-.7, min(.7, lat / (13.7 * 1.14))))       -- +a: Kopf schwingt dahin, wo auch der Treffer rechnet
        if id.graete then r3d.mesh(id.graete, w.x, w.y, w.zz, w.yaw, 1.14, 0, a)
        else r3d.mesh(id.yarn, w.x + sin(a) * 14 * cos(w.yaw), w.y - 15.6, w.zz - sin(a) * 14 * sin(w.yaw), w.yaw, 1.7, 0, a * 4) end
      end
    end
    -- Liane: vom Kart hinauf zum Ast
    local v = S14.bauten.vine
    if id.liane and v then
      local z0, z1 = segZ(S14.lip) - .5 * G.SEG_LEN, segZ(S14.land) - 1.5 * G.SEG_LEN
      local free = true
      for _, r in ipairs(G.racers or {}) do
        if not r.route and r.z > z0 and r.z < z1 then
          local x, y, z = G.evalTrack3D(r.z, r.x, nil)
          y = y + (r.isPlayer and (G.airAlt or 0) or 0) + 3
          local dx, dy, dz = v.x - x, v.y - y, v.z - z
          local h = sqrt(dx * dx + dz * dz)
          r3d.mesh(id.liane, x, y, z, atan(dx, dz), 1, atan(h, dy), 0)
          free = false
        end
      end
      if free and near(v.x, v.y - 40, v.z, 260) then r3d.mesh(id.liane, v.x, v.y - 58, v.z, .4, 1, sin(now * .9) * .05, sin(now * .7) * .05) end
    end
    -- Absperrungen: Was gerade zu ist, traegt eine Schranke
    local R, W = S14.riese, S14.wipfel
    detour(R, near)
    detour(W, near)
    -- Der Urwaldriese steht, kippt und staubt
    local b = S14.bauten.riese
    if b then
      local u = S14.awake and (t - S14.awake) / FALL or 0
      if u < 1 and id.riese and near(b.x + OX, b.y, b.z + OZ, 330) then
        local a = u <= 0 and sin(now * .6) * .006 or b.lean * min(1, u) ^ 3
        r3d.mesh(id.riese, b.x + OX, b.y, b.z + OZ, b.yaw, 1, a, 0)
      end
      if u >= .9 and u < 2 then
        for k = 1, full() and 5 or 2 do puff(b.x + OX + sin(b.yaw) * k * 15, b.y + 1, b.z + OZ + cos(b.yaw) * k * 15, (u - .9) / 1.1, 9, full() and 5 or 2) end
      end
    end
    -- Hochwasser ueber dem Dschungelufer
    if S14.flood then
      local rise = min(1, (t - S14.flood) / 4)
      for i = W.from + 3, W.to - 3 do
        local s = G.segs[i]
        if near(s.wx, s.wy, s.wz, full() and 170 or 90) then
          local y, h = s.wy - 1 + 1.9 * rise + sin(t * 2.4 + i * .8) * .07 + i % 2 * .03, atan(s.tx, s.tz)
          if id.flutA then r3d.mesh(i % 2 == 0 and id.flutA or id.flutB, s.wx, y, s.wz, h, s.hw, -asin(s.ty), 0)
          else for side = -1, 1, 2 do r3d.mesh(id[FLOOD[(i + (side + 1) // 2) % 2 + 1]], s.wx + s.rx * side * s.hw * .5, y, s.wz + s.rz * side * s.hw * .5, h, s.hw, -asin(s.ty), 0) end end
        end
      end
    end
    -- Fledermaeuse in den Hallen
    if id.fledermaus then
      for k = 1, 7 do
        local c = k <= 4 and { 176, 12, 148, 16 } or { -104, 29, 230, 11 }
        local a = now * (.7 + k % 3 * .16) + k * 1.9
        local x, y, z = c[1] + OX + cos(a) * c[4], c[2] + sin(a * 2.3 + k) * 2, c[3] + OZ + sin(a) * c[4]
        if near(x, y, z, 110) then r3d.mesh(id.fledermaus, x, y, z, -a, 1.5, sin(now * 17 + k) * .30, sin(a) * .3) end
      end
    end
  end
  return L
end
