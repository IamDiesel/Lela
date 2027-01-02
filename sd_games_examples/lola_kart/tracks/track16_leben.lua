-- Lola-Kart 3D · Strecke 16 (Miaukyo): Hindernisse, Figuren und Catzilla
--
-- Hindernisse:  Schirmkatzen an der Katzenampel, Sushi-Band quer ueber der Neongasse (Lachs = Turbo, Wasabi bremst), Lieferwagen auf
--               der Autobahn (blinken vor dem Spurwechsel, geben Windschatten), Haarball vor der Flussbruecke (erst nach der Mitte).
-- Nur nett:     Oma Drift kommt am Pass von hinten, ueberholt den ersten Mitspieler und driftet vor ihm die Haarnadeln hinab.
-- Catzilla:     Anfang: ragt hinter der Skyline auf, springt dann ueber die Stadt hinweg neben die Autobahn und haut dort mit der Pfote.
--               Mitte: schubst ein Stueck Autobahn herunter (L.shove). Finale: huepft auf die Kreuzung und schlaeft ein (L.sleep),
--               sein Schwanz wird zur Schanze vor dem Ziel. Beides wartet, bis ein Mitspieler (kein Computer) nahe genug ist, es zu sehen.
-- Alles haengt an G.raceTime. Ob etwas trifft, entscheidet nur das Geraet, dem das Kart gehoert (PHYS.trip).
return function(G, S16, K)
  local L = {}
  local sin, cos, pi, abs, min, max, floor, atan, sqrt = math.sin, math.cos, math.pi, math.abs, math.min, math.max, math.floor, math.atan, math.sqrt
  local OX, OZ = S16.OX, S16.OZ
  local full, rgb = S16.full, gfx.rgb
  local HOP = 14                                        -- ab dieser Sprunghoehe ist man drueber

  local function clock() return G.raceTime or 0 end
  local function segZ(i) return (i - .5) * G.SEG_LEN end
  local function mine(r) return G.PHYS.ownsRacer(r) and not r.finished end
  local function clean(r) return (r.spinTimer or 0) <= 0 and (r.blinkTimer or 0) <= 0 and (r.starTimer or 0) <= 0 end
  local function high(r) return r.isPlayer and (G.hopZ or 0) >= HOP end
  local function say(r, txt, col, t) if r.isPlayer then G.showBubble(txt, t or 1.3, col or G.C.cyan or G.C.blue) end end
  local function boost(r, t) r.boostTimer = max(r.boostTimer or 0, t) end
  local function smooth(u) u = G.clamp(u, 0, 1) return u * u * (3 - 2 * u) end

  local sushi, walk, vans, oma, haar, hump, Z             -- Z = Catzilla: { at, from, to, t0, dur, want, wantBed (bestellt), shoveAt, fallAt, sleepAt }
  function L.release() sushi, walk, vans, oma, haar, hump, Z = nil, nil, nil, nil, nil, nil, nil end
  function L.begin() sushi = nil end

  ---------------------------------------------------------------------------
  -- Fahrplaene
  ---------------------------------------------------------------------------
  local FREE = 14                                        -- die ersten Sekunden ist alles offen: Startgedraenge
  -- Sushi-Band: 5 Teller laufen von links nach rechts, jeder dritte ist Wasabi
  local SPAN, PLATES, BELT = 3.4, 5, .42
  local function plate(k, t) return (t * BELT + k * SPAN / PLATES) % SPAN - SPAN / 2, k % 3 == 1 and "wasabi" or "lachs" end
  -- Katzenampel
  local LIGHT, CROSS = 12, 5.2                           -- alle LIGHT Sekunden gehen sie CROSS Sekunden lang
  local function crossing(t) return t > FREE and not (Z and Z.sleepAt) and (t - FREE) % LIGHT or nil end

  function L.sushi() return sushi, plate, PLATES end       -- fuer render/signs.lua

  --- Spur fuer Computerfahrer (core/ai.lua fragt je Bild)
  function L.aiLane(r, i)
    if sushi and i > sushi - 12 and i <= sushi then
      local t = clock() + max(0, segZ(sushi) - r.z) / max(900, r.speed or 0)
      local best, bad = nil, nil
      for k = 0, PLATES - 1 do local x, kind = plate(k, t) if kind == "lachs" then if abs(x) < .7 and (not best or abs(x - r.x) < abs(best - r.x)) then best = x end elseif abs(x) < 1 then bad = x end end
      if (r.drv or 1) % 3 ~= 0 then return best or bad and (bad > 0 and -.5 or .5) end
    end
  end

  ---------------------------------------------------------------------------
  -- Gebautes
  ---------------------------------------------------------------------------
  function L.build()
    sushi = S16.at(432, 974, 1, S16.parkIn)
    S16.sushi = sushi
    L.fences(S16.unten, "s16unten")
  end

  local function add(ob)
    ob.z, ob.alertedLap = segZ(ob.seg), 0
    if G.OBST.wanted() then G.dynObs[#G.dynObs + 1] = ob end
    return ob
  end

  local function walkPose(ob)
    local u = crossing(clock())
    if not u then return 0, "gone", 0, 0, 0 end
    local v = (u - ob.late) / (CROSS - 1.4)
    if v < 0 or v > 1 then return -2 * ob.dir, "gone", 0, 0, 0 end
    local lane = ob.dir * (-1.65 + 3.3 * v)
    ob.v = v
    return lane, abs(lane) < 1.12 and "live" or "warn", 0, 0, 0
  end

  local VAN = { speed = 1250, from = 12, to = -8 }
  local function vanPose(ob)
    local a, b = (S16.parkOut + VAN.from) * G.SEG_LEN, (S16.tunA + VAN.to) * G.SEG_LEN
    local t = clock()
    local p = (t * VAN.speed + ob.phase * (b - a)) % (b - a)
    ob.z = a + p
    ob.seg = ob.z // G.SEG_LEN + 1
    ob.size = min(1, p / 1500, (b - a - p) / 1500)
    if t < FREE or Z and Z.shoveAt then ob.size = 0 return 0, "gone", 0, 0, 0 end
    -- Spuren im Wechsel, 1,2 Sekunden vorher blinken
    local n = (t + ob.phase * 9) / 6.5
    local k, u = floor(n), (n % 1) * 6.5
    local A, B = ob.lanes[k % #ob.lanes + 1], ob.lanes[(k + 1) % #ob.lanes + 1]
    ob.blink = u > 4.1 and u < 6.2 and (B > A and 1 or -1) or nil
    local lane = A + (B - A) * smooth((u - 5.3) / 1.2)
    return lane, ob.size > .6 and "live" or "gone", 0, 0, 0
  end

  function L.reset()
    walk, vans = {}, {}
    local seg = S16.at(752, 985, 1, 40)
    S16.zebra = seg
    for k, q in ipairs({ { 1, .2 }, { -1, .9 }, { 1, 1.4 } }) do
      walk[k] = add({ kind = "s16schirm", seg = seg + (k == 2 and 1 or 0), dir = q[1], late = q[2], half = .24, k = k, h = 3, pose = walkPose, hitKey = "schirmHit", okKey = "schirmOk", hitTxt = "HUCH! FUSSGAENGER!", okTxt = "DURCH DIE LUECKE!" })
    end
    vans[1] = add({ kind = "s16van", seg = S16.parkOut + 20, phase = .1, lanes = { -.5, .45 }, half = .30, h = 3.4, model = "s16vanA", pose = vanPose, hitKey = "vanHit", hitTxt = "RUMMS! LIEFERWAGEN!", okTxt = "VORBEI AM LIEFERWAGEN!" })
    vans[2] = add({ kind = "s16van", seg = S16.parkOut + 50, phase = .6, lanes = { .5, 0, .5, -.45 }, half = .30, h = 3.4, model = "s16vanB", pose = vanPose, hitKey = "vanHit", hitTxt = "RUMMS! LIEFERWAGEN!", okTxt = "VORBEI AM LIEFERWAGEN!" })
    oma = { a = (S16.pass + 6) * G.SEG_LEN, b = (S16.at(1068, 462, S16.pass)) * G.SEG_LEN }
  end

  ---------------------------------------------------------------------------
  -- Catzilla
  ---------------------------------------------------------------------------
  local SKY, STAND, BED = { -330, 0, -172 }, { S16.ZILLA[1], 0, S16.ZILLA[2] }, { S16.BETT[1], 0, S16.BETT[2] }
  local S = 1.35                                         -- Groesse im Stehen, rund 46 Einheiten hoch
  local JUMP, LEAP, WAKE = 1.7, 2.8, 6                   -- Sekunden: Huepfer, Sprung ueber die Stadt, Rennzeit dafuer

  --- Ist ein Mitspieler (kein Computergegner) zwischen Segment a und b? Faehrt keiner mehr, gilt es auch.
  local function seen(a, b)
    local any
    for _, r in ipairs(G.racers or {}) do
      if (r.isPlayer or r.isRemote) and not r.finished then
        any = true
        local i = r.z // G.SEG_LEN + 1
        if i >= a and i <= b then return true end
      end
    end
    return not any
  end

  --- Gibt es noch jemanden auf dem Stueck, das gleich faellt (oder kurz davor)?
  local function busy(a, b)
    for _, r in ipairs(G.racers or {}) do
      local i = r.z // G.SEG_LEN + 1
      if not r.route and i > a and i < b then return true end
    end
    return false
  end

  function L.restart()
    Z = { at = SKY }
    haar = nil
    if S16.unten then S16.unten.open = false end
    L.lower(0)
  end
  function L.fallen() return Z and Z.fallAt and clock() > Z.fallAt + .05 end
  function L.where() if not Z then return end local p = L.place() return p[1], p[3] end

  function L.shove()
    if not Z or Z.want then return end
    Z.want = clock()
    G.EVENTS.rain = true
  end
  local function push(t)                                 -- jetzt wirklich: ab hier fahren alle unten weiter
    Z.shoveAt, Z.at, Z.from = t, STAND, nil
    S16.unten.open = true
    G.camShake = max(G.camShake or 0, .2)
    sfx.play("homing_warn")
    local r = G.MP.localPlayer()
    if r and not r.finished then say(r, "CATZILLA SCHUBST DIE AUTOBAHN RUNTER!", G.C.gold, 2.4) end
    haar = G.EVENTS.drop({ kind = "s16haar", seg = S16.haar, lanes = { -.5, .5, 0, .5, -.5 }, period = 7.5, phase = 0, warn = 1.7, lie = 1.5, h = 2.5, half = .32, hitKey = "haarHit", hitTxt = "IGITT! EIN HAARBALL!", okTxt = "AM HAARBALL VORBEI!", quiet = function(n) return n < 1 or Z == nil or Z.sleepAt ~= nil end })
  end
  function L.sleep()
    if not Z then return end
    L.shove()                                            -- nur 2 Runden: erst schubsen, dann schlafen
    Z.wantBed = clock()
  end

  --- Ort in diesem Augenblick und der Huepfer dazwischen (0..1)
  function L.place()
    if Z.from and clock() >= Z.t0 then
      local u = min(1, (clock() - Z.t0) / Z.dur)
      local a, b, v = Z.from, Z.to, smooth(u)
      if u >= 1 then Z.at, Z.from = b, nil return b, 0 end
      return { a[1] + (b[1] - a[1]) * v, a[2] + (b[2] - a[2]) * v + (Z.dur > JUMP and 62 or 46) * 4 * u * (1 - u), a[3] + (b[3] - a[3]) * v }, u
    end
    return Z.at, 0
  end

  ---------------------------------------------------------------------------
  -- Schanze ueber dem Schwanz: Die Fahrbahn selbst hebt sich, sobald er liegt (wie W.hump, aber im Rennen)
  ---------------------------------------------------------------------------
  function L.lower(u)
    local segs, W = G.segs, S16.wege
    if not (segs and S16.tail) then return end
    if not hump then
      if u <= 0 then return end
      hump = { base = {}, u = 0 }
      for i = S16.tail - W.HUMP_UP - 2, S16.tail + W.HUMP_DOWN + 2 do local s = segs[i] hump.base[i] = { s.wy, s.tx, s.ty, s.tz } end
    end
    hump.u = u
    for i, b in pairs(hump.base) do
      local s, k = segs[i], i - S16.tail
      s.wy, s.tx, s.ty, s.tz = b[1] + (k >= -W.HUMP_UP and k <= W.HUMP_DOWN and W.humpAt(k) * u or 0), b[2], b[3], b[4]
    end
    if u > 0 then W.slopes(segs, S16.tail - W.HUMP_UP - 1, S16.tail + W.HUMP_DOWN + 1) end
    local s = segs[S16.tail]
    if u >= 1 then s.jumpRamp, s.rampLane, s.rampHalf, s.rampLift = true, 0, 1.3, 3.6 else s.jumpRamp, s.rampLane, s.rampHalf, s.rampLift = false, 0, nil, nil end
    r3d.set_track_spline(segs, G.SEG_LEN)
    if u <= 0 then hump = nil end
  end
  --- Modell der angehobenen Fahrbahn: Bretter, oben Fell
  local function rampMesh()
    G.S16Meshes = G.S16Meshes or {}
    local key = "schanze" .. (full() and "+" or "-")
    if G.S16Meshes[key] then return G.S16Meshes[key] end
    local m, W, segs = G.M3.newMesh(), S16.wege, G.segs
    local c = segs[S16.tail]
    local function P(i, o, y) local s = segs[i] return m:vert(s.wx - c.wx + s.rx * o, y + .36, s.wz - c.wz + s.rz * o) end
    local wood = { rgb(206, 160, 104), rgb(184, 138, 86) }
    for k = -W.HUMP_UP, W.HUMP_DOWN - 1 do
      local i = S16.tail + k
      local w, y0, y1 = c.hw, W.humpAt(k), W.humpAt(k + 1)
      local col = abs(k + .5) < 1.1 and rgb(255, 150, 54) or wood[k % 2 + 1]
      m:face(0, -20, 0, col, P(i, -w, y0), P(i, w, y0), P(i + 1, w, y1), P(i + 1, -w, y1))
      for sd = -1, 1, 2 do m:face(-sd * c.rx * 40, 0, -sd * c.rz * 40, wood[2], P(i, sd * w, y0), P(i + 1, sd * w, y1), P(i + 1, sd * w, -.4), P(i, sd * w, -.4)) end
    end
    G.S16Meshes[key] = r3d.mesh_def(m.v, m.f)
    return G.S16Meshes[key]
  end

  --- Das heruntergeschubste Stueck: dieselbe Bahn als Modell, Ursprung in der Mitte
  local function slabMesh()
    G.S16Meshes = G.S16Meshes or {}
    local key = "stueck" .. (full() and "+" or "-")
    if G.S16Meshes[key] then return G.S16Meshes[key] end
    local m, segs = G.M3.newMesh(), G.segs
    local a, b = S16.fall[1], S16.fall[2]
    local c = segs[(a + b) // 2]
    local step = full() and 1 or 3
    local road, side, gold, dark = rgb(74, 76, 92), rgb(190, 192, 208), rgb(255, 206, 92), rgb(48, 46, 64)
    for i = a, b - 1, step do
      local s, q = segs[i], segs[min(b, i + step)]
      local function P(e, o, y) return m:vert(e.wx - c.wx + e.rx * o, e.wy - c.wy + y, e.wz - c.wz + e.rz * o) end
      local w = s.hw + 1.5
      m:face(0, -30, 0, road, P(s, -w, .3), P(s, w, .3), P(q, w, .3), P(q, -w, .3)) m:face(0, 30, 0, side, P(s, -w, -1.1), P(s, w, -1.1), P(q, w, -1.1), P(q, -w, -1.1))
      if full() and i % 3 == 0 then for _, o in ipairs({ -.33, .33 }) do m:face(0, -30, 0, rgb(244, 244, 250), P(s, (o - .02) * w, .36), P(s, (o + .02) * w, .36), P(q, (o + .02) * w, .36), P(q, (o - .02) * w, .36)) end end
      for sd = -1, 1, 2 do
        m:face(-sd * c.rx * 60, 0, -sd * c.rz * 60, side, P(s, sd * w, 1.7), P(q, sd * w, 1.7), P(q, sd * w, -1.1), P(s, sd * w, -1.1))
        m:face(sd * c.rx * 60, 0, sd * c.rz * 60, side, P(s, sd * (w - .3), 1.7), P(q, sd * (w - .3), 1.7), P(q, sd * (w - .3), .3), P(s, sd * (w - .3), .3))
        m:face(0, -30, 0, gold, P(s, sd * w, 1.72), P(q, sd * w, 1.72), P(q, sd * (w - .3), 1.72), P(s, sd * (w - .3), 1.72))
      end
    end
    for _, e in ipairs({ { a, 1 }, { b, -1 } }) do
      local s = segs[e[1]]
      for k = 0, 7 do local w = s.hw + 1.5 local u, v = -w + 2 * w * k / 8, -w + 2 * w * (k + 1) / 8
        local function P(o, y) return m:vert(s.wx - c.wx + s.rx * o, s.wy - c.wy + y, s.wz - c.wz + s.rz * o) end
        m:face(0, 0, 0, k % 2 == 0 and gold or dark, P(u, .3), P(v, .3), P(v, -1.1), P(u, -1.1)) end
    end
    G.S16Meshes[key] = r3d.mesh_def(m.v, m.f)
    return G.S16Meshes[key]
  end

  ---------------------------------------------------------------------------
  -- Je Physikschritt
  ---------------------------------------------------------------------------
  local function thump(p, k, snd)                         -- spuerbar nur, wer in der Naehe ist
    local r = G.MP.localPlayer()
    if not r then return end
    local x, _, z = G.evalTrack3D(r.z, r.x, r.route)
    local d = sqrt((x - p[1] - OX) ^ 2 + (z - p[3] - OZ) ^ 2)
    if d < 260 then G.camShake = max(G.camShake or 0, k * (1 - d / 300)) end
    sfx.play(snd or "bump")
  end

  local function zilla(t)
    local me = G.MP.localPlayer()
    if Z.at == SKY and not Z.from and (t > WAKE or Z.want) then
      Z.from, Z.to, Z.t0, Z.dur = SKY, STAND, t, LEAP
      if me then say(me, "DA! HINTER DER SKYLINE! CATZILLA!", G.C.orange, 2.0) end
    end
    if Z.from and t - Z.t0 >= Z.dur and not Z.landed then Z.landed = Z.t0 thump(Z.to, .5, "stomp") L.place() end
    local d0 = S16.unten.from
    if Z.at == STAND and not Z.from and not Z.sleepAt and me and not me.finished then      -- wer vorbeifaehrt, bekommt einen Pfotenhieb neben die Bahn
      local i = me.z // G.SEG_LEN + 1
      if i >= d0 - 6 and i < d0 + 6 and Z.slapLap ~= me.lap and not Z.shoveAt then
        Z.slapLap, Z.slap = me.lap, t
        say(me, G.trackQuip(me.drv, "zilla", "CATZILLA!"), G.C.orange, 1.8)
      end
      if Z.slap and not Z.slapped and t > Z.slap + .55 then Z.slapped = true thump(STAND, .55, "stomp") end
      if Z.slap and t > Z.slap + 1.5 then Z.slap, Z.slapped = nil, nil end
    end
    if Z.want and not Z.shoveAt and Z.at == STAND and not Z.from and seen(d0 - 21, d0 - 6) then push(t) end
    if Z.shoveAt and not Z.fallAt and t > Z.shoveAt + 2.2 and not busy(S16.unten.from, S16.fall[2] + 1) then
      Z.fallAt = t
      thump(STAND, .6, "stomp")
    end
    if Z.fallAt and not Z.boomed and t > Z.fallAt + 1.0 then Z.boomed = true thump(STAND, .7, "bump") end
    if Z.wantBed and not Z.sleepAt and Z.fallAt and t > Z.fallAt + 3 and seen(S16.tail - 31, S16.tail - 20) then
      Z.sleepAt, Z.from, Z.to, Z.t0, Z.dur, Z.landed = t, STAND, BED, t, JUMP, nil
    end
    if Z.sleepAt then
      local u = smooth((t - Z.sleepAt - JUMP - .2) / 1.2)
      if u > 0 and (not hump or hump.u < 1) then L.lower(u) end
      if u >= 1 and not Z.zzz then Z.zzz = true local r = G.MP.localPlayer() if r and not r.finished then say(r, "PSSST! SCHWANZ LIEGT VOR DEM ZIEL!", G.C.gold, 1.6) end end
    end
  end

  local function pass(r, last, t)
    local function past(i) local z = segZ(i) return last < z and r.z >= z and r.z - last < 6 * G.SEG_LEN end
    if past(sushi) and not high(r) and mine(r) then
      for k = 0, PLATES - 1 do
        local x, kind = plate(k, t)
        if abs(r.x - x) < (r.isPlayer and .27 or .2) then
          if kind == "lachs" then boost(r, 1.3) say(r, "LACHS! MJAM-TURBO!", G.C.green) G.PHYS.playAt("trick", r) if r.isPlayer and G.PROG then G.PROG.run.lachs = true end
          elseif clean(r) then r.speed = r.speed * (r.isPlayer and .55 or .75) say(r, G.trackQuip(r.drv, "wasabiHit", "WASABI! SCHARF!"), G.C.amber) G.PHYS.playAt("hiss", r) if r.isPlayer then G.camShake = max(G.camShake or 0, .25) end end
          break
        end
      end
    end
  end

  --- Windschatten hinter einem fahrenden Ding bei z, Querlage x
  local function draft(r, z, x, txt, key)
    local d = z - r.z
    if r.route or d < 1.2 * G.SEG_LEN or d > 7 * G.SEG_LEN or abs(r.x - x) > .30 then r[key] = nil return end
    r[key] = (r[key] or 0) + 1
    if r[key] == 24 then
      r[key] = -220
      boost(r, 1.1) G.PHYS.playAt("boost", r)
      if r.s16Said ~= key .. r.lap then r.s16Said = key .. r.lap say(r, txt, G.C.green) end     -- der Schub kommt oefter, der Spruch nur einmal je Runde
    end
  end
  --- Oma Drift haengt sich an den ersten Mitspieler, der am Pass ankommt: Sie kommt von hinten, zieht vorbei und bleibt
  --- dann knapp vor ihm, bis zum Kirschwald. Je Runde einmal.
  local AHEAD, BEHIND = 5.5, 6                           -- Segmente: so weit vor ihm faehrt sie, so weit hinter ihm taucht sie auf
  local function stepOma(t)
    local dt = G.clamp(t - (oma.t or t), 0, .1)
    oma.t = t
    local top = G.SPEED_TIERS[G.speedTier].maxSpd
    if not oma.who then
      for _, r in ipairs(G.racers) do
        if (r.isPlayer or r.isRemote) and not r.finished and oma.lap ~= r.lap and r.z > oma.a and r.z < oma.a + 8 * G.SEG_LEN then
          oma.who, oma.lap, oma.z, oma.x, oma.v, oma.t0, oma.out = r, r.lap, r.z - BEHIND * G.SEG_LEN, r.x > 0 and -.6 or .6, top * 1.25, t, nil
          if r.isPlayer then say(r, "OMA DRIFT VON HINTEN! PLATZ DA!", G.C.pink, 1.6) G.PHYS.playAt("homing_warn", r) end
          break
        end
      end
      return
    end
    local r = oma.who
    local gap = oma.z - r.z
    if oma.z > oma.b or abs(gap) > 30 * G.SEG_LEN then oma.out = oma.out or t end
    local want = oma.out and top * 1.4 or G.clamp(max(r.speed or 0, top * .6) + (AHEAD * G.SEG_LEN - gap) * 1.1, top * .55, top * 1.5)
    oma.v = oma.v + (want - oma.v) * min(1, dt * 5)
    oma.z = oma.z + oma.v * dt
    if oma.out and t > oma.out + .8 or oma.z > G.TRACK_LEN - G.SEG_LEN then oma.who = nil return end
    local s = G.segs[min(G.NUM_SEGS, oma.z // G.SEG_LEN + 4)]
    oma.bend = (oma.bend or 0) + ((s.dYaw or 0) * 9 - (oma.bend or 0)) * min(1, dt * 4)
    local lane = G.clamp(-oma.bend * .55, -.5, .5)
    if abs(gap) < 2.5 * G.SEG_LEN then lane = oma.x < r.x and max(-.85, r.x - .75) or min(.85, r.x + .75) end      -- daneben vorbei
    oma.x = oma.x + (lane - oma.x) * min(1, dt * 3.5)
  end
  local function omaNow()
    if not (oma and oma.who) then return end
    local t = clock()
    return oma.z, oma.x, min(1, (t - oma.t0) / .3, oma.out and 1 - (t - oma.out) / .8 or 1)
  end

  function L.step()
    if not (walk and Z and G.racers) or G.state ~= "race" then return end
    local t = clock()
    zilla(t)
    stepOma(t)
    local oz, ox = omaNow()
    for _, r in ipairs(G.racers) do
      local last = r.s16Z
      if last and not r.finished and not r.route then
        pass(r, last, t)
        if mine(r) then
          if oz then draft(r, oz, ox, "WINDSCHATTEN VON OMA DRIFT!", "s16Oma") end
          for k, v in ipairs(vans) do if v.size and v.size > .6 and not v.away then draft(r, v.z, (v:pose()), "WINDSCHATTEN!", "s16Van" .. k) end end
        end
      end
      if r.isPlayer and Z.zzz and not r.finished then                    -- sein Schnurren spuert man, lenken laesst es einen trotzdem
        local d = abs(r.z // G.SEG_LEN + 1 - S16.tail + 4)
        if d < 14 then G.camShake = max(G.camShake or 0, .05) end
      end
      if r.isPlayer and G.PROG then                                       -- Aufgaben (core/progress.lua)
        local i = r.z // G.SEG_LEN + 1
        if r.route == S16.dach and i > S16.dach.leap.to + 2 then G.PROG.run.dach = true end
        local spin = (r.spinTimer or 0) > 0
        if spin and not r.s16Spin and not r.route and abs(i - S16.zebra) < 3 and crossing(t) then G.PROG.run.schirmHit = true end
        r.s16Spin = spin
      end
      r.s16Z = r.z
    end
  end

  ---------------------------------------------------------------------------
  -- Figuren am Rand
  ---------------------------------------------------------------------------
  function L.folk()
    if not (G.FOLK.capable and full()) then return end
    local N, stage = S16.natur, G.FOLK.stage
    local function side(i, sd, off, name, h, o)                -- neben der Bahn, schaut zur Strasse
      local s = G.segs[i]
      local u = sd * (s.hw + off)
      local x, z = s.wx + s.rx * u, s.wz + s.rz * u
      if N.nearRoad(x - OX, z - OZ) < 1.6 then return end
      o = o or {}
      o.yaw = o.yaw or atan(-sd * s.rx, -sd * s.rz)
      return stage(name, x, s.air and s.wy or N.lie(x - OX, z - OZ), z, h, o)
    end
    local zc = S16.zebra
    for k, q in ipairs({ { 5, 1, 3.4, "mia_schirmA" }, { 3, 1, 4.6, "mia_schirmB" }, { 8, -1, 3.2, "mia_schirmC" }, { 11, -1, 3.6, "mia_schirmA" }, { 12, 1, 3.3, "mia_foto" }, { 6, -1, 4.2, "mia_foto" }, { 2, -1, 3.4, "fansA" }, { 510, 1, 3.6, "mia_schirmC" }, { 507, -1, 3.5, "fansB" }, { 505, -1, 3.4, "mia_schirmB" } }) do side(q[1], q[2], q[3], q[4], 3.6 + k % 3 * .2) end
    side(zc + 6, 1, 3.5, "mia_reporter", 4)
    side(S16.sushi, 1, 3.2, "burg_koch", 4.4) side(S16.sushi, -1, 3.2, "burg_koch", 4.4)
    for k = 0, 6 do side(30 + k * 7, k % 2 == 0 and 1 or -1, 3.3, ({ "mia_schirmB", "fansC", "mia_foto", "danceA", "mia_schirmA", "fansB", "danceB" })[k + 1], 3.5 + k % 2 * .3) end
    side(S16.parkIn - 9, 1, 3.4, "mia_wart", 4.2) side(S16.parkIn - 5, -1, 3.6, "fansA", 3.6)
    for k, b in ipairs(S16.bau.boards or {}) do                -- auf dem Kratzbaum im Parkhaus
      for q = 0, 1 do local a = k * 1.7 + q * 2.6 + 1 stage(({ "bad_kartonA", "bad_kartonB", "sunB", "bad_kratzA" })[(k + q) % 4 + 1], b[1] + OX + cos(a) * b[4] * .6, b[2], b[3] + OZ + sin(a) * b[4] * .6, 3.4, { yaw = a, near = 120 }) end
    end
    local T = S16.tea
    if T then
      for _, q in ipairs({ { -6.5, 6.2, "mia_tee" }, { 6.5, 6.2, "mia_tee" }, { -2.2, 7, "mia_foto" }, { 2.4, 6.6, "fansC" } }) do local p = T.p(q[1], q[3] == "mia_tee" and 1.3 or .5, q[2]) stage(q[3], p[1] + OX, p[2], p[3] + OZ, 3.4, { yaw = T.yaw, near = 200 }) end
    end
    for _, H in ipairs(S16.HAIR) do                            -- Zuschauer aussen an den Kehren
      local i = S16.at(H.x + H.side * H.r, H.y, S16.pass)
      for k = -2, 2 do side(i + k * 2, 1 * (G.segs[i].dYaw > 0 and -1 or 1), 4.4 + k % 2, ({ "fansA", "mia_foto", "fansB", "danceC", "mia_tee" })[k + 3], 3.5) end
    end
    for k = 0, 5 do side(S16.under + 8 + k * 9, k % 2 == 0 and -1 or 1, 3.4, ({ "mia_schirmC", "bad_kartonA", "fansC", "mia_schirmB", "fansA", "mia_foto" })[k + 1], 3.5) end
  end

  ---------------------------------------------------------------------------
  -- Umleitung: Absperrungen (wie auf Strecke 15, siehe W.detourLines)
  ---------------------------------------------------------------------------
  local function barrier(list, i, near)
    local id, s = G.M3.id, list[i]
    if not (s and id.boom and near(s.wx, s.wy, s.wz, 190)) then return end
    local o, h = s.hw + .6, atan(s.tx, s.tz)
    r3d.mesh(id.boom, s.wx + s.rx * o, s.wy + 1.9, s.wz + s.rz * o, h, s.hw * 1.05, 0, 0)
    r3d.mesh(id.signNo, s.wx - s.tx * .5, s.wy + 3.6, s.wz - s.tz * .5, h, 1.5, 0, 0)
  end

  --- Gelaender als Modell. Es entsteht einmal je Spielstart und bleibt (G.S16Meshes), die Lage der Bahnen aendert sich nicht.
  local function railMesh(name, pieces, y0, y1, cols, post)
    local store = G.S16Meshes or {}
    G.S16Meshes = store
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
      store[name] = r3d.mesh_def(m.v, m.f)
    end
    return { store[name], x0, h0, z0 }
  end

  function L.fences(rt, key)
    local red, white, steel = G.C.red, G.C.white, rgb(196, 200, 216)
    local F = { shut = {}, lead = {} }
    for k = 1, 2 do
      if #rt.shut[k] > 0 then F.shut[#F.shut + 1] = railMesh(key .. "zu" .. k, rt.shut[k], .2, 1.6, { steel }, steel) end
      local line, p = k == 1 and rt.lead0 or rt.lead1, {}
      local step = full() and 1 or 2
      for i = 1, #line - 1, step do local a, b = line[i], line[min(#line, i + step)] p[#p + 1] = { a[1], a[2], a[3], b[1], b[2], b[3] } end
      if #p > 0 then F.lead[k] = railMesh(key .. "auf" .. k, p, 1.0, 1.75, { red, white }, steel) end
    end
    rt.shut, rt.lead0, rt.lead1 = nil, nil, nil
    for i = rt.from, rt.to do if rt.segs[i].free > 1 then F.at = i break end end
    rt.fences = F
  end

  local function detour(rt, near)
    local F = rt.fences
    if not F then return end
    local function put(m) if m and near(m[2], m[3], m[4], 190) then r3d.mesh(m[1], m[2], m[3] + .1, m[4], 0, 1, 0, 0) end end
    if not rt.open then for _, m in ipairs(F.shut) do put(m) end return end
    put(F.lead[1])
    barrier(G.segs, F.at, near)
    if L.fallen() then put(F.lead[2]) end                   -- wer beim Ereignis schon dahinter war, faehrt hier noch heraus
  end

  ---------------------------------------------------------------------------
  -- Je Bild: bewegliche Modelle
  ---------------------------------------------------------------------------
  local SPIKES = { { 0, 32.4, -6.3 }, { 0, 29, -8.4 }, { 0, 21, -7.9 }, { 0, 17.2, -11.1 }, { 0, 13, -12.1 }, { 0, 8.6, -10.4 } }
  local BULBS = { rgb(255, 92, 92), rgb(255, 208, 84), rgb(110, 224, 130), rgb(110, 178, 255) }
  local function pushZilla(now, near, cx, cz)
    local id, t = G.M3.id, clock()
    local p, air = L.place()
    local x, y, z = p[1] + OX, p[2], p[3] + OZ
    if not id.zRumpf then                                   -- Tab5: gemaltes Bild
      local spr = G.R3H.spr[Z.sleepAt and air == 0 and Z.at == BED and "s16Schlaf" or "s16Zilla"]
      if spr and r3d.sprite and near(x, y, z, 260) then r3d.sprite(spr, x, y, z, Z.at == BED and air == 0 and 17 or 46) end
      return
    end
    if not near(x, y, z, 430) then return end
    local yaw = atan(cx - x, cz - z)                         -- er schaut einem nach
    if Z.at == BED and air == 0 then
      local b = 1 + .022 * sin(now * 1.5)
      r3d.mesh(id.zSchlaf, x, y, z, pi, b, 0, 0)
      local hx, hz = x + 11.5, z - 3
      r3d.mesh(id.zSchlafkopf, hx, y + .25 * sin(now * 1.5), hz, pi, 1, 0, .05 * sin(now * 1.5))
      local r = G.MP.localPlayer()
      if r and r.finished then                                -- nach dem Ziel: ein Auge auf, hoch die Pfote
        r3d.mesh(id.zAuge, hx + 2.7, y + 5.7, hz - 5.9, pi, 1, 0, 0)
        r3d.mesh(id.zArm, hx - 8, y + 5, hz - 5, pi, .8, 0, 2.7 + .2 * sin(now * 5))
      end
      local s = G.segs[S16.tail]
      r3d.mesh(id.zQuer, s.wx, .3 + .1 * sin(now * 1.5), s.wz + 15, 0, 1, 0, 0)
      for k = 0, 3 do if r3d.flare then r3d.flare(x - 1.5 - ({ -4, .9, 5.7, 10.3 })[k + 1], y + ({ 18, 19.7, 18.7, 16 })[k + 1], z + 2.4, .9, BULBS[k % 4 + 1], .55 + .35 * sin(now * 1.5 + k)) end end
      return
    end
    local walkin, lean = 0, 0
    local push = 0                                           -- 0..1 die Pfote schubst
    if Z.at == STAND and air == 0 then
      yaw = pi * 2 - .05                                     -- zur Autobahn im Norden
      local c = G.segs[(S16.fall[1] + S16.fall[2]) // 2]
      local face = atan(c.wx - x, c.wz - z)
      if not Z.shoveAt then
        yaw = atan(cx - x, cz - z)
        local u = Z.slap and (t - Z.slap) / 1.5 or 1
        if u < 1 then push, lean = 1.1 * sin(min(1, u * 1.8) * pi), .18 * sin(u * pi) end
      elseif not Z.fallAt then yaw = face push = .5 + .12 * sin(now * 9) lean = .04 * sin(now * 9)
      elseif t < Z.fallAt + 2.2 then yaw = face push = max(0, 1 - max(0, t - Z.fallAt - .6)) lean = .16 * push
      else yaw = atan(cx - x, cz - z) end
    elseif air > 0 then yaw = atan(Z.to[1] - Z.from[1], Z.to[3] - Z.from[3]) lean = (.5 - air) * -.8 end
    -- Aus der Ferne waechst er mit dem Abstand: So ragt er vom Pass und vom Start aus ueber die Skyline
    local far = 1 + 1.1 * smooth((sqrt((cx - x) ^ 2 + (cz - z) ^ 2) - 120) / 110)
    local S = S * far
    local b = S * (1 + .012 * sin(now * 2))
    local sy, cy = sin(yaw), cos(yaw)
    local function at(ox, oy, oz)                            -- Punkt am Koerper, Neigung nach vorn um die Fuesse
      ox, oy, oz = ox * S, oy * S, oz * S
      local h, d = oy * cos(lean) - oz * sin(lean), oz * cos(lean) + oy * sin(lean)
      return x + ox * cy + d * sy, y + h, z - ox * sy + d * cy
    end
    r3d.mesh(id.zRumpf, x, y, z, yaw, b, lean, 0)
    local hx, hy, hz = at(0, 20.5, 1)
    local look = G.clamp((atan(cx - x, cz - z) - yaw + pi) % (2 * pi) - pi, -1.1, 1.1)
    r3d.mesh(id.zKopf, hx, hy, hz, yaw + look * .8, S, .05 + lean * .5, .05 * sin(now * .9))
    for q = -1, 1, 2 do
      local ax, ay, az = at(q * 7.2, 18, 1)
      local swing = q > 0 and push > 0 and -1.2 - push * .7 or air > 0 and -2.2 or -.35 - .12 * sin(now * 2 + q)
      r3d.mesh(id.zArm, ax, ay, az, yaw, S, swing, q * (push > 0 and .05 or .25))
    end
    local tx, ty, tz = at(0, 3, -6)
    r3d.mesh(id.zSchwanz, tx, ty, tz, yaw + .5 * sin(now * 1.3), S, 0, .2 * sin(now * 1.3))
    -- Lichterkette an den Pappzacken: blinkt schnell, bevor ein Haarball kommt
    if r3d.flare then
      local warn = haar and not haar.away and select(2, haar:pose()) == "warn"
      for k, q in ipairs(SPIKES) do
        local fx, fy, fz = at(q[1], q[2], q[3])
        local on = warn and ((now * 3 + k) % 2 < 1 and 1 or .25) or .7 + .2 * sin(now * 2 + k)
        r3d.flare(fx, fy, fz, (warn and 2.2 or 1.5) * far * far, BULBS[(k + (warn and floor(now * 3) or 0)) % 4 + 1], on)
      end
    end
  end

  function L.push(now, near, cx, cy, cz)
    local id, t = G.M3.id, clock()
    if not (id and Z and walk and sushi) then return end
    local function on(i, lane) local x, y, z, tx, _, tz = G.evalTrack3D(segZ(i), lane) return x, y, z, atan(tx, tz) end
    pushZilla(now, near, cx or 0, cz or 0)
    -- das gefallene Stueck Autobahn
    if L.fallen() then
      local c = G.segs[(S16.fall[1] + S16.fall[2]) // 2]
      if near(c.wx, 8, c.wz, 330) then
        local u = min(1, (t - Z.fallAt) / 1.0)
        local y = c.wy + (3.4 - c.wy) * u * u
        local wob = u < 1 and 0 or .03 * max(0, 1 - (t - Z.fallAt - 1)) * sin(t * 24)
        r3d.mesh(slabMesh(), c.wx, y, c.wz - 2.5 * u, 0, 1, .20 * u + wob, .05 * u)
      end
    end
    if hump and near(G.segs[S16.tail].wx, 0, G.segs[S16.tail].wz, 220) then
      local c = G.segs[S16.tail]
      r3d.mesh(rampMesh(), c.wx, hump.base[S16.tail][1] - (1 - hump.u) * 3.3, c.wz, 0, 1, 0, 0)
    end
    -- Sushi-Band
    local s = G.segs[sushi]
    if near(s.wx, s.wy, s.wz, 170) then
      local h = atan(s.tx, s.tz)
      if id.s16band then for q = -2, 2 do local o = q * 4.4 r3d.mesh(id.s16band, s.wx + s.rx * o, s.wy + .30, s.wz + s.rz * o, h, 2.2, 0, 0) end end
      for k = 0, PLATES - 1 do
        local x, kind = plate(k, t)
        local o = x * s.hw
        local m = kind == "wasabi" and (id.s16wasabi or id.ice) or id.s16lachs or id.treat
        if m then r3d.mesh(m, s.wx + s.rx * o, s.wy + .6 + .1 * abs(sin(now * 5 + k)), s.wz + s.rz * o, h + pi, 1.25, 0, 0) end
      end
    end
    -- Schirmkatzen und ihre Ampel
    local u = crossing(t)
    local go = u and u > -.5 and u < CROSS
    for _, ob in ipairs(walk) do
      if not ob.away then
        local lane, state = ob:pose()
        if state ~= "gone" then
          local x, y, z, h = on(ob.seg, lane)
          if near(x, y, z, 170) then
            local m = id[({ "s16schirmA", "s16schirmB", "s16schirmC" })[ob.k]]
            if m then r3d.mesh(m, x, y + .35 + .14 * abs(sin(now * 9 + ob.k)), z, h + (ob.dir > 0 and -pi / 2 or pi / 2) + pi, .95, 0, .07 * sin(now * 9 + ob.k))
            elseif G.R3H.spr.s16Schirm and r3d.sprite then r3d.sprite(G.R3H.spr.s16Schirm, x, y + .3, z, 3.4) end
          end
        end
      end
    end
    if id.s16rot then
      for _, a in ipairs(S16.ampeln or {}) do
        if near(a[1] + OX, a[2], a[3] + OZ, 150) then
          local soon = u and u > LIGHT - 1.6 and (now * 4) % 1 < .5
          local m, yy = go and id.s16gruen or id.s16rot, go and 5.3 or 6.6
          if not soon then for q = -1, 1, 2 do r3d.mesh(m, a[1] + OX + q * .6, yy, a[3] + OZ, q * pi / 2, 1, 0, 0) r3d.mesh(m, a[1] + OX, yy, a[3] + OZ + q * .5, q > 0 and 0 or pi, 1, 0, 0) end end
        end
      end
    end
    -- Lieferwagen: Blinker als Lichtpunkte
    for _, v in ipairs(vans) do
      local lane = v:pose()
      if v.size > .02 and not v.away then
        local x, y, z, tx, ty, tz, rx, rz = G.evalTrack3D(v.z, lane)
        if near(x, y, z, 200) then
          local h = atan(tx, tz)
          if id[v.model] then r3d.mesh(id[v.model], x, y + .32, z, h, v.size * 1.15, 0, 0)
          elseif G.R3H.spr.s16Van and r3d.sprite then r3d.sprite(G.R3H.spr.s16Van, x, y + .3, z, 4 * v.size) end
          if r3d.flare then
            if v.blink and (now * 2.5) % 1 < .6 then r3d.flare(x - tx * 3.5 + (rx or 0) * v.blink * 1.5, y + 2.2, z - tz * 3.5 + (rz or 0) * v.blink * 1.5, 1.3, rgb(255, 170, 40), .95) end
          end
        end
      end
    end
    -- Oma Drift
    local oz, ox, osz = omaNow()
    if oz and id.s16oma and osz > .02 then
      local x, y, z, tx, _, tz = G.evalTrack3D(oz, ox)
      if near(x, y, z, 190) then r3d.mesh(id.s16oma, x, y + .32 + .04 * sin(now * 30), z, atan(tx, tz) + G.clamp(oma.bend * 1.5, -.95, .95), 1.15 * osz, 0, G.clamp(oma.bend * .1, -.08, .08)) end
    end
    -- Schnurrkansen: alle 15 Sekunden
    local R = S16.rail
    if R and id.s16zug then
      local p = (now % 15) * 62 - 40
      for k = 0, 3 do
        local z = R.z0 + p - k * 18.6
        if z > R.z0 + 12 and z < R.z1 - 8 and near(R.x + OX, R.y, z + OZ, 260) then r3d.mesh(k == 0 and id.s16zug or k == 3 and id.s16zug or id.s16wagen, R.x + OX, R.y, z + OZ, k == 3 and pi or 0, 1, 0, 0) end
      end
    end
    -- Nachrichten: alle paar Sekunden er
    if id.s16news and (now % 9) < 5.5 then
      for _, q in ipairs(S16.screens or {}) do local p = q[1] if near(p[1] + OX, p[2], p[3] + OZ, 260) then r3d.mesh(id.s16news, p[1] + OX, p[2], p[3] + OZ, q[2], 1, 0, 0) end end
    end
    detour(S16.unten, near)
  end
  return L
end
