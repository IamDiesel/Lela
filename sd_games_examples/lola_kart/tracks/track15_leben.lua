-- Lola-Kart 3D · Strecke 15: Hindernisse, Figuren und alles, was sich im Rennen veraendert
--
-- Drehkreuz (eine von drei Spuren ist immer offen), Wassereimer, Volleyball quer ueber die Bahn, Strandbaelle, Kiosk-Snacks
-- mit Wespen hinterher (der Rasensprenger haelt sie ab), Rettungsringe von Bademeister Kralle, Haltungsnoten nach dem Zehner.
-- Umbau:   Mitte: Wellen im Wellenbad (huepfen!). Finale: Badeschluss, Kralle zieht den Stoepsel, alle fahren durch das
--          leere Becken (Umleitung S15.leer).
-- Alles haengt an G.raceTime. Ob etwas trifft, entscheidet nur das Geraet, dem das Kart gehoert (PHYS.trip).
return function(G, S15, K)
  local L = {}
  local sin, cos, pi, abs, min, max, floor, atan, sqrt = math.sin, math.cos, math.pi, math.abs, math.min, math.max, math.floor, math.atan, math.sqrt
  local OX, OZ = S15.OX, S15.OZ
  local full, rgb = S15.full, gfx.rgb
  local HOP = 14                                        -- ab dieser Sprunghoehe ist man drueber

  local function clock() return G.raceTime or 0 end
  local function beat() return G.EVENTS.now(game.time()) end
  local function segZ(i) return (i - .5) * G.SEG_LEN end
  local function mine(r) return G.PHYS.ownsRacer(r) and not r.finished end
  local function clean(r) return (r.spinTimer or 0) <= 0 and (r.blinkTimer or 0) <= 0 and (r.starTimer or 0) <= 0 end
  local function high(r) return r.isPlayer and (G.hopZ or 0) >= HOP end
  local function say(r, txt, col, t) if r.isPlayer then G.showBubble(txt, t or 1.3, col or G.C.cyan or G.C.blue) end end
  local function quip(r, key, txt) return r.isPlayer and G.trackQuip(r.drv, key, txt) or nil end
  local function hurt(r, key, txt, spin, keep)
    if G.PHYS.trip(r, spin or .6, keep or .6, quip(r, key, txt), G.C.amber) then G.PHYS.playAt("hiss", r) return true end
  end

  local snacks, rings, kreuz, sprenger, wave
  function L.release() snacks, rings, kreuz, sprenger, wave = nil, nil, nil, nil, nil end
  function L.begin() snacks, rings = {}, {} end
  function L.snacks() return snacks end                    -- fuer render/signs.lua
  function L.drained() return S15.dry ~= nil and clock() - S15.dry > 1.6 end

  ---------------------------------------------------------------------------
  -- Drehkreuz
  ---------------------------------------------------------------------------
  local LANES, ORDER, TURN, FREE = { -.64, 0, .64 }, { 2, 1, 3, 2, 3, 1 }, 3.6, 14      -- die ersten Sekunden ist alles offen: Startgedraenge
  local function openAt(t)
    if t < FREE then return nil end
    local u = (t - FREE) / TURN
    return ORDER[floor(u) % 6 + 1], u % 1 > .78 and ORDER[floor(u + 1) % 6 + 1] or nil        -- kurz vor dem Wechsel sind zwei offen
  end
  local function lane3(x) return x < -.32 and 1 or x > .32 and 3 or 2 end

  --- Spur fuer Computerfahrer (core/ai.lua fragt je Bild)
  function L.aiLane(r, i)
    if kreuz and i > kreuz - 26 and i <= kreuz then
      local eta = max(0, segZ(kreuz) - r.z) / max(600, r.speed or 0)
      local k = openAt(clock() + eta)
      return k and LANES[k]
    end
    if S15.land and i > S15.land - 24 and i < S15.land and (r.drv or 1) % 3 ~= 0 then return L.ringLane() end
    if sprenger and r.s15Wasp and i > sprenger - 14 and i <= sprenger then return -.35 end
  end

  ---------------------------------------------------------------------------
  -- Gebautes
  ---------------------------------------------------------------------------
  function L.build(segs)
    kreuz = S15.at(560, 1035, 1, 60)
    local s = segs[kreuz]
    for k = 1, 4 do                                       -- Pfosten zwischen den Spuren
      local o = (-.96 + (k - 1) * .64) * s.hw
      local x, z = s.wx - OX + s.rx * o, s.wz - OZ + s.rz * o
      K.maxD = 200
      if full() then K.box(x - .22, s.wy, z - .22, x + .22, s.wy + 2.6, z + .22, { 250, 250, 250 }, nil, nil, true) K.box(x - .3, s.wy + 2.6, z - .3, x + .3, s.wy + 3.1, z + .3, { 54, 142, 220 }, nil, nil, true)
      else K.quad({ x, s.wy + 2.8, z - .3 }, { x, s.wy + 2.8, z + .3 }, { x, s.wy, z + .3 }, { x, s.wy, z - .3 }, { 250, 250, 250 }) end
    end
    sprenger = S15.at(1352, 360)
    S15.enten = S15.at(985, 1036, S15.land, G.NUM_SEGS)
    local e = segs[S15.enten]
    for k = -4, 4 do                                       -- Zebrastreifen
      local a, b = k * e.hw * .21 - e.hw * .055, k * e.hw * .21 + e.hw * .055
      local function p(o, d) return { e.wx - OX + e.rx * o + e.tx * d, e.wy + .42, e.wz - OZ + e.rz * o + e.tz * d } end
      K.quad(p(a, 2.3), p(b, 2.3), p(b, -2.3), p(a, -2.3), k % 2 == 0 and { 30, 110, 190 } or { 255, 255, 255 }, nil, 1, 1, { 0, 1, 0 })
    end
    for _, q in ipairs({ { 1160, 192, -.5 }, { 1160, 192, .5 } }) do snacks[#snacks + 1] = { seg = S15.at(q[1], q[2]), lane = q[3], kind = #snacks % 2, got = -9 } end
    for _, q in ipairs({ { 1165, 861, S15.chairs[1] }, { 935, 163, S15.chairs[2] } }) do
      if q[3] and q[3][1] then rings[#rings + 1] = { seg = S15.at(q[1], q[2], q[1] > 1000 and S15.land or 1, q[1] > 1000 and G.NUM_SEGS or S15.foot), from = q[3], shot = -99, lane = 0 } end
    end
    L.fences(S15.leer, "leer")
    K.maxD = 0
  end

  ---------------------------------------------------------------------------
  -- Hindernisse aus der gemeinsamen Liste (G.dynObs)
  ---------------------------------------------------------------------------
  local function add(ob)
    ob.z, ob.alertedLap = segZ(ob.seg), 0
    if G.OBST.wanted() then G.dynObs[#G.dynObs + 1] = ob end
    return ob
  end

  local BUCKET = { period = 6.4, tip = 4.9, pour = .9 }
  local function bucketPose(ob)                            -- fuellt sich, bimmelt, kippt
    local u = (clock() + 2) % BUCKET.period
    ob.u = u
    return ob.lane, u > BUCKET.tip + .25 and u < BUCKET.tip + .25 + BUCKET.pour and "live" or u > BUCKET.tip - 1.2 and "warn" or "gone", 0, 0, 0
  end

  local BALL = { period = 2.7 }
  local function volleyPose(ob)                            -- fliegt von einer Seite zur anderen und tippt dazwischen einmal auf
    local u = clock() / BALL.period + ob.phase
    local n = floor(u)
    u = u - n
    local dir, spot = n % 2 == 0 and 1 or -1, ({ -.5, .45, 0, .5, -.3 })[n % 5 + 1]
    local lane, y
    if u < .5 then local v = u * 2 lane, y = -dir * 1.9 + (spot + dir * 1.9) * v, 8 * (1 - v * v) + 1
    else local v = u * 2 - 1 lane, y = spot + (dir * 1.9 - spot) * v, 1 + 8 * (1 - (1 - v) ^ 2) end
    ob.up, ob.at, ob.spot, ob.turn = y, lane, spot, u
    return lane, y < 2.6 and "live" or u < .5 and "warn" or "gone", y, 0, 0
  end

  -- Entenfamilie auf der Zielgeraden: watschelt im Gaensemarsch ueber den Zebrastreifen, wartet kurz und geht zurueck.
  -- Das letzte Kueken ist eine Katze im Entenreif und kommt nicht ganz hinterher.
  local DUCKS = { walk = 6.5, rest = 2.5, n = 5, lag = .40, out = 1.5 }
  local function duckAt(t)                                 -- Querlage und Laufrichtung zur Zeit t
    local u = t / (DUCKS.walk + DUCKS.rest)
    local dir, v = floor(u) % 2 == 0 and 1 or -1, min(1, u % 1 * (DUCKS.walk + DUCKS.rest) / DUCKS.walk)
    return dir * DUCKS.out * (2 * v - 1), dir, v < 1
  end
  local function ducksPose(ob)                             -- getroffen wird die Mitte der Reihe
    local lane = duckAt(clock() + 20 - 2 * DUCKS.lag)
    return lane, abs(lane) < 1.25 and "live" or "gone", 0, 0, 0
  end

  function L.reset()
    add({ kind = "s15eimer", seg = S15.eimer, lane = -.42, half = .44, pose = bucketPose, hitKey = "eimerHit", hitTxt = "PLATSCH! DER EIMER!", okTxt = "TROCKEN GEBLIEBEN!" })
    add({ kind = "s15volley", seg = S15.at(1368, 430), phase = 0, half = .36, pose = volleyPose, hitKey = "ballHit", okKey = "ballOk", hitTxt = "KOPFBALL!", okTxt = "AN DEN BAELLEN VORBEI!" })
    add({ kind = "s15enten", seg = S15.enten, half = .40, pose = ducksPose, hitTxt = "QUAAAK! WIR GEHEN HIER!", okTxt = "QUAK! DANKE FUERS AUSWEICHEN!" })
    local function swing(kind, i, amp, spd, phase, low, h, hit, ok, a, b) return add({ kind = kind, seg = i, amp = amp, spd = spd, phase = phase, low = low, h = h, hitKey = hit, okKey = ok, hitTxt = a, okTxt = b }) end
    swing("ball", S15.at(430, 1034, 1, 90), .74, 1.1, 0, true, 2.6, "ballHit", "ballOk", "BOING! STRANDBALL!", "UEBER DEN BALL GEHUEPFT!")
    swing(G.M3.id and G.M3.id.wespe and "wespen" or "beetle", S15.at(1108, 172), .66, 1.2, 1, false, 2.4, "wespeHit", nil, "PIEKS! WESPEN!", "AN DEN WESPEN VORBEI!")
  end

  ---------------------------------------------------------------------------
  -- Veraenderungen
  ---------------------------------------------------------------------------
  function L.waves() S15.waves = clock() wave = { a = segZ(S15.at(900, 424)), b = segZ(S15.at(590, 398)) } sfx.play("splash") end
  function L.calm() S15.waves = nil end
  function L.pull()
    S15.dry, S15.waves = clock(), nil
    S15.leer.open = true
    G.camShake = max(G.camShake or 0, .25)
    sfx.play("splash")
  end
  local WAVES, WSPD = 2, 420
  local function waveZ(k) return wave.b - ((clock() - S15.waves) * WSPD + k * (wave.b - wave.a) / WAVES) % (wave.b - wave.a) end

  function L.ringLane(t) return .5 * sin((t or clock()) * .6) end

  ---------------------------------------------------------------------------
  -- Salto vom Zehner: Absprung druecken (kurz vor der Kante oder im Flug), nochmal druecken = noch einer
  ---------------------------------------------------------------------------
  local function boost(r, t) r.boostTimer = max(r.boostTimer or 0, t) end
  local EARLY = .45                                       -- so frueh vor der Kante zaehlt der Druck schon
  local SALTO = { "SALTO!", "DOPPELSALTO!", "DREIFACHSALTO!", "KATER-PROPELLER!" }
  local function flying(r) local i = r.z // G.SEG_LEN + 1 return S15.lip and not r.route and i > S15.lip and r.z < segZ(S15.land - 1) and not r.low end
  function L.canFlip(r) return flying(r) and not r.finished end
  local function flip(r, now)
    r.flipAt, r.flips = now, (r.flips or 0) + 1
    G.PHYS.playAt("trick", r)
    if r.isPlayer then G.trickTimer = .55 G.spawnEmote(r, "star", .8) say(r, SALTO[min(#SALTO, r.flips)], G.C.gold, .9) end      -- trickTimer: die Mitspieler im WLAN sehen ihn auch
  end
  --- true = der Druck galt dem Salto
  function L.airTrick(pl, pressed, now)
    if pressed then pl.flipAsk = now end
    if not flying(pl) then pl.flips, pl.flipAt = 0, nil return false end
    local u = pl.flipAt and (now - pl.flipAt) / G.PHYS.FLIP or 9
    if pl.flipAsk and now - pl.flipAsk < EARLY and u >= 1 and (pl.spinTimer or 0) <= 0 then pl.flipAsk = nil flip(pl, now) end
    return pressed
  end

  ---------------------------------------------------------------------------
  -- Je Physikschritt
  ---------------------------------------------------------------------------

  local function crossing(r, last, t)
    local function past(i) local z = segZ(i) return last < z and r.z >= z and r.z - last < 6 * G.SEG_LEN end
    if past(kreuz) then
      local a, b = openAt(t)
      local k = lane3(r.x)
      if a and k ~= a and k ~= b then
        if high(r) then say(r, "SCHWARZSCHWIMMER! OHNE KARTE!", G.C.green)
        elseif clean(r) and mine(r) and hurt(r, "stall", "KLONK! DREHKREUZ!", .5, .55) then say(r, "KLONK! SPUR WAR ZU!", G.C.red) end
      end
    end
    if past(S15.land - 1) and mine(r) then                -- Haltungsnoten
      local n, now = r.flips or 0, game.time()
      local u = r.flipAt and (now - r.flipAt) / G.PHYS.FLIP or 9
      local flop = n > 0 and u < .74                       -- noch kopfueber: das gibt einen Bauchplatscher
      r.flips, r.flipAt, r.flipAsk = 0, nil, nil
      if r.isPlayer and n > 0 then G.perfectJump = false end    -- die Note steht allein da, der Turbo steckt schon drin
      local ring = abs(r.x - L.ringLane(t)) < (r.isPlayer and .30 or .22)
      if n > 0 and not flop then
        boost(r, min(2.6, (ring and 1.7 or .9) + .3 * n))
        if r.isPlayer and G.PROG then G.PROG.onStuntTrick() if ring then G.PROG.run.diveClean = true end end
        say(r, (ring and "10! 10! 10! " or "9! ") .. SALTO[min(#SALTO, n)], G.C.gold, 1.6) G.PHYS.playAt("boost", r)
        r.s15Note = t
      elseif ring and not flop then
        if r.isPlayer and G.PROG then G.PROG.run.diveClean = true end
        boost(r, 1.7) say(r, r.drv and G.DRIVERS[r.drv].id == "orange" and "PERFEKT! ORANGE JURY: 2 PUNKTE!" or "10! 9! PERFEKT EINGETAUCHT!", G.C.gold) G.PHYS.playAt("boost", r)
        r.s15Note = t
      else
        if r.isPlayer then r.speed = r.speed * .66 say(r, G.trackQuip(r.drv, "bauch", "BAUCHPLATSCHER!"), G.C.amber) G.camShake = max(G.camShake or 0, .3) else r.speed = r.speed * .8 end
      end
      G.PHYS.playAt("splash", r)
      S15.splashAt = { t, r.x }
    end
    if past(sprenger) and r.s15Wasp and r.x < .2 then r.s15Wasp = nil say(r, "ABGEDUSCHT! WESPEN WEG!", G.C.green) end
    for _, s in ipairs(snacks) do
      if past(s.seg) and t - s.got > 3 and abs(r.x - s.lane) < .30 and not high(r) then
        s.got = t
        if mine(r) then boost(r, 1.2) r.s15Wasp = t say(r, s.kind == 0 and "EIS! ABER DIE WESPEN AUCH!" or "POMMES! DIE WESPEN KOMMEN!", G.C.amber) G.PHYS.playAt("trick", r) end
      end
    end
    for _, q in ipairs(rings) do                           -- Kralle pfeift und wirft
      local z = segZ(q.seg)
      local early = z - 11 * G.SEG_LEN
      if last < early and r.z >= early and r.z - last < 6 * G.SEG_LEN and t - q.shot > 7 and t > 12 and (r.boostTimer or 0) + (r.isPlayer and 1 or 0) > 0 then
        q.shot, q.lane, q.eta = t, max(-.7, min(.7, r.x)), max(.75, 11 * G.SEG_LEN / max(900, r.speed or 0))
        say(r, "TRRRT! NICHT RENNEN!", G.C.orange)
        G.PHYS.playAt("homing_warn", r)
      end
      if past(q.seg) and abs(t - q.shot - (q.eta or 0)) < .45 and abs(r.x - q.lane) < .30 and mine(r) and clean(r) and not high(r) then
        if hurt(r, "pfiffHit", "RETTUNGSRING! ZU SCHNELL!", .7, .6) and r.isPlayer and G.PROG then G.PROG.run.ringHit = true end
      end
    end
  end

  function L.step(dt, now)
    if not (snacks and G.racers and kreuz) or G.state ~= "race" then return end
    local t = clock()
    for _, r in ipairs(G.racers) do
      local last = r.s15Z
      if not r.finished then
        if last and not r.route then crossing(r, last, t) end
        if r.isRemote then if r.trickAt and r.trickAt ~= r.flipSeen then r.flipSeen = r.trickAt if flying(r) then r.flipAt = r.trickAt end end
        elseif not r.isPlayer and last and flying(r) and last < segZ(S15.lip + 3) and r.z >= segZ(S15.lip + 3) and ((r.drv or 1) + (r.lap or 1)) % 2 == 0 then flip(r, now) end
        if r.s15Wasp and mine(r) then
          if t - r.s15Wasp > 9 or t < r.s15Wasp then r.s15Wasp = nil
          elseif t - r.s15Wasp > 6.2 then r.s15Wasp = nil if clean(r) then hurt(r, "wespeHit", "PIEKS! WESPENSTICH!", .5, .7) end end
        end
        if S15.waves and wave and not r.route then
          r.s15W = r.s15W or {}
          for k = 1, WAVES do
            local d = r.z - waveZ(k)
            local was = r.s15W[k]
            r.s15W[k] = d
            if was and was < 0 and d >= 0 and d - was < 400 and mine(r) then
              if high(r) then boost(r, .8) say(r, "WELLENREITER!", G.C.green)
              else r.speed = r.speed * (r.isPlayer and .70 or .86) if r.isPlayer then say(r, "PLATSCH! HUEPFEN HILFT!", G.C.blue) G.PHYS.playAt("splash", r) end end
            end
          end
        end
      end
      r.s15Z = r.z
    end
  end

  ---------------------------------------------------------------------------
  -- Figuren
  ---------------------------------------------------------------------------
  function L.folk()
    local N, stage, Bt = S15.natur, G.FOLK.stage, S15.bauten
    if not (G.FOLK.capable and full()) then return end
    local function late(n) return function() local r = G.racers and G.racers[1] return r and (r.lap or 1) >= n end end
    local function ground(x, z) local p = N.poolAt(x, z) return p and N.WATER or N.lie(x, z) end
    local function at(name, px, py, h, o, r)                 -- an Land, auf einem freien Platz, schaut zur Bahn
      local x, z = Bt.place(px, py, r or 1.3, 20)
      if not x then return end
      o = o or {}
      if not o.yaw then local _, _, hit = N.nearRoad(x, z) o.yaw = hit and atan(hit[1] - x, hit[2] - z) or 0 end
      return stage(name, x + OX, ground(x, z), z + OZ, h, o)
    end
    local function float(name, px, py, h, o)                 -- im Wasser, schaukelt und dreht sich langsam
      local x, z = S15.P(px, py)
      if not N.poolAt(x, z, 2) or N.fence(x, z) < 1.6 then return end
      o = o or {}
      local ph = x * .7
      if N.poolAt(x, z).name == "welle" then o.when = function() return not L.drained() end end
      o.move = function(f, now) local big = S15.waves and not o.calm and 1 or .25 f.y = N.WATER - .1 + sin(now * 1.6 + ph) * big f.yaw = ph + sin(now * .3 + ph) * 1.2 f.lean = sin(now * 1.6 + ph) * .1 * (1 + big) end
      return stage(name, x + OX, N.WATER, z + OZ, h, o)
    end
    -- Bademeister Kralle: auf beiden Hochsitzen und im Finale mit dem Stoepsel am leeren Becken
    for _, c in ipairs(S15.chairs) do if c[1] then stage("bad_kralle", c[1] + OX, c[2], c[3] + OZ, 5, { yaw = c[4], near = 230 }) end end
    stage("bad_stoepsel", S15.plug[1] + OX + 4, N.ground(S15.plug[1] + 4, S15.plug[3]) + .1, S15.plug[3] + OZ, 6.4, { yaw = 2.2, near = 260, when = L.drained })
    -- Babybecken
    for k, q in ipairs({ { 225, 730 }, { 292, 730 }, { 300, 790 }, { 240, 830 }, { 225, 880 }, { 310, 840 }, { 118, 720 }, { 290, 890 } }) do float(k % 3 == 0 and "bad_reifC" or k % 2 == 0 and "bad_kidA" or "bad_kidB", q[1], q[2], 2.5) end
    -- Wellenbad und Sprungbecken
    for k, q in ipairs({ { 700, 470 }, { 760, 520 }, { 640, 480 }, { 830, 500 }, { 900, 560 }, { 600, 530 }, { 690, 560 }, { 860, 590 } }) do float(({ "bad_reifA", "bad_schnorchel", "bad_reifB", "bad_kidA" })[k % 4 + 1], q[1], q[2], 3.4) end
    float("surfer", 730, 440, 5, {})
    for k, q in ipairs({ { 1100, 780 }, { 860, 770 }, { 880, 900 }, { 1150, 900 } }) do float(k % 2 == 0 and "bad_reifA" or "bad_schnorchel", q[1], q[2], 3.4) end
    -- Kiosk mit Schlange
    local k = Bt.kiosk
    if k then
      local p = k.p(0, .6, 0) stage("burg_koch", p[1] + OX, p[2] + .6, p[3] + OZ, 5, { yaw = k.yaw })
      for i, n in ipairs({ "bad_gastB", "volleyA", "bad_kidB" }) do local q = k.p(-2 + i * 2.4, 0, 6 + i % 2 * .8) stage(n, q[1] + OX, N.lie(q[1], q[3]), q[3] + OZ, i == 3 and 2.6 or 3.8, { yaw = k.yaw + pi }) end
    end
    -- Volleyball: auf dem Feld und beiderseits der Bahn
    local c = Bt.court
    if c then for i, q in ipairs({ { -5, 2, "volleyA" }, { -6, -3, "volleyB" }, { 5, -2, "volleyA" }, { 6, 3, "volleyB" } }) do local p = c.p(q[1], .3, q[2]) stage(q[3], p[1] + OX, N.lie(p[1], p[3]) + .2, p[3] + OZ, 4, { yaw = c.yaw + (q[1] < 0 and pi / 2 or -pi / 2) }) end end
    for _, ob in ipairs(G.dynObs) do
      if ob.kind == "s15volley" then
        local s = G.segs[ob.seg]
        for side = -1, 1, 2 do local o = side * ((side < 0 and s.eL or s.eR or s.hw + 1.2) + 1.4) stage(side < 0 and "volleyA" or "volleyB", s.wx + s.rx * o, N.lie(s.wx - OX + s.rx * o, s.wz - OZ + s.rz * o), s.wz + s.rz * o, 4.2, { yaw = atan(-s.rx * side, -s.rz * side) }) end
      end
    end
    -- Spielplatz
    if Bt.swing then stage("bad_schaukel", Bt.swing.x + OX, Bt.swing.y, Bt.swing.z + OZ, 4.4, { yaw = Bt.swing.yaw }) end
    at("dig", 1215, 640, 3.4) at("castle", 1235, 655, 3) at("bad_kidA", 1180, 640, 2.6) at("bad_kidB", 1120, 760, 2.6) at("bad_gastC", 1290, 760, 4)
    -- Jury
    local j = S15.jury
    if j then for i, n in ipairs({ "burg_jury10", "burg_jury9", "bad_jury2" }) do local a = (i - 2) * 4.2 stage(n, j.x + cos(j.yaw) * a - sin(j.yaw) * 2.2 + OX, j.y + .9, j.z - sin(j.yaw) * a - cos(j.yaw) * 2.2 + OZ, 4.6, { yaw = j.yaw, near = 260 }) end end
    -- Kralle lotst die Entenfamilie ueber die Strasse
    local e = G.segs[S15.enten + 2]
    local o = (e.eR or e.hw + 1.2) + 1.5
    stage("bad_kralle", e.wx + e.rx * o, N.lie(e.wx - OX + e.rx * o, e.wz - OZ + e.rz * o), e.wz + e.rz * o, 5, { yaw = atan(-e.rx, -e.rz), near = 200 })
    -- wer nicht springen mag, klammert sich oben fest
    local s = G.segs[S15.lip - 7]
    stage("bad_angst", s.wx - s.rx * (s.hw + .5), s.wy + .3, s.wz - s.rz * (s.hw + .5), 3.6, { yaw = atan(s.rx, s.rz) })
    -- Liegewiese: jede Runde werden es mehr
    for i, q in ipairs({ { 1280, 360, "sunA" }, { 1220, 370, "sunB" }, { 1410, 300, "deck" }, { 1420, 450, "sunC" }, { 1100, 400, "deck" }, { 420, 600, "sunA" }, { 360, 520, "deck" }, { 700, 975, "sunB" }, { 1290, 940, "sunC" }, { 440, 930, "deck" }, { 940, 290, "sunA" } }) do
      at(q[3], q[1], q[2], 3.4, { when = i % 3 == 0 and late(2) or i % 4 == 0 and late(3) or nil }, 2)
    end
    at("burg_nass", 350, 940, 3.4) at("burg_nass", 205, 655, 3.2) at("burg_nass", 1210, 930, 3.4) at("burg_nass", 480, 430, 3.4)
    at("bad_gastA", 590, 1085, 4) at("volleyB", 690, 1085, 4) at("bad_gastC", 800, 1085, 4) at("bad_kidA", 640, 1085, 2.6) at("bad_gastB", 1100, 1000, 4) at("bad_kidB", 960, 1080, 2.6) at("bad_gastA", 130, 560, 4) at("bad_gastB", 215, 380, 4) at("bad_gastC", 275, 300, 4)
    at("gnome", 260, 480, 2.6) at("gnome", 1400, 560, 2.6) at("bad_gastA", 1030, 720, 4) at("volleyA", 860, 320, 4) at("bad_gastB", 560, 380, 4)
    -- Katzen, die Katzensachen machen
    at("bad_glas", 1120, 330, 3.6, nil, 1.8) at("bad_glas", 660, 1070, 3.6, nil, 1.8)
    at("bad_kartonA", 530, 1060, 3.6) at("bad_kartonB", 1390, 620, 3.6) at("bad_kartonA", 320, 430, 3.6)
    at("bad_kreisel", 880, 1060, 3.4, nil, 1.6) at("bad_kreisel", 1330, 400, 3.4, nil, 1.6)
    at("bad_kratzA", 740, 1060, 3.8, nil, 1.6) at("bad_kratzB", 1010, 310, 3.8, nil, 1.6) at("bad_kratzA", 250, 560, 3.8, nil, 1.6)
    at("bad_falterA", 1040, 1060, 3.8) at("bad_falterB", 1400, 380, 3.8) at("bad_falterA", 410, 700, 3.8)
    local function run(name, px, py, h, r, v)                -- rennt im Kreis und schlaegt ab und zu einen Haken
      local x, z = Bt.place(px, py, r + 1.2, 30)
      if not x then return end
      local ph = px
      stage(name, x + OX, ground(x, z), z + OZ, h, { move = function(f, now)
        local a = ph + now * v / r
        local q = r * (.8 + .2 * sin(a * 3))
        local u, w = x + cos(a) * q, z + sin(a) * q
        f.x, f.z, f.y, f.yaw = u + OX, w + OZ, G.VERGE.ground and G.VERGE.ground(u + OX, w + OZ) or f.y, atan(-sin(a), cos(a))
      end })
    end
    run("bad_sausA", 1060, 560, 3.2, 5, 12) run("bad_sausB", 400, 820, 3.2, 4, 11) run("bad_dieb", 1260, 300, 3.4, 4, 3) run("bad_sausB", 1330, 880, 3.2, 4, 12)
    -- am Beckenrand: Arschbomben, und wer die Pfote hineinhaelt, findet Wasser weiterhin doof
    local function rim(name, pool, a, off, h, o)
      local p = N.pool(pool)
      if not p then return end
      for k = 0, 12 do
        local b = a + (k % 2 == 0 and 1 or -1) * (k // 2) * .12
        local x, z = N.rimAt(p, b, 1, off)
        local empty = N.fence(x, z) > 1.8 and not N.poolAt(x, z)
        for _, t in ipairs(S15.taken) do if (x - t[1]) ^ 2 + (z - t[2]) ^ 2 < (1 + t[3]) ^ 2 then empty = false end end
        if empty then
          local ix, iz = N.rimAt(p, b, 1, -2)
          N.take(x, z, 1.3)
          o = o or {} o.yaw = atan(ix - x, iz - z)
          return stage(name, x + OX, N.lie(x, z), z + OZ, h, o)
        end
      end
      S15.parts[#S15.parts + 1] = "kein Rand fuer " .. name
    end
    local function wet() return not L.drained() end
    rim("bad_bombeA", "welle", .5, .9, 3.6, { when = wet }) rim("bad_bombeB", "welle", 3.6, .9, 3.6, { when = wet }) rim("bad_zehA", "welle", 1.3, .9, 3.4, { when = wet }) rim("bad_zehB", "welle", 4.2, .9, 3.4, { when = wet })
    rim("bad_zehB", "baby", 1.2, .9, 3.2) rim("bad_bombeA", "baby", 4, .9, 2.8) rim("bad_bombeB", "sprung", 1.0, .9, 3.6) rim("bad_zehA", "sprung", 3.6, .9, 3.4)
  end

  ---------------------------------------------------------------------------
  -- Umleitung: Absperrungen (wie auf Strecke 14, siehe W.detourLines)
  ---------------------------------------------------------------------------
  local function barrier(list, i, near)
    local id, s = G.M3.id, list[i]
    if not (s and id.boom and near(s.wx, s.wy, s.wz, 190)) then return end
    local o, h = s.hw + .6, atan(s.tx, s.tz)
    r3d.mesh(id.boom, s.wx + s.rx * o, s.wy + 1.9, s.wz + s.rz * o, h, s.hw * 1.05, 0, 0)
    r3d.mesh(id.signNo, s.wx - s.tx * .5, s.wy + 3.6, s.wz - s.tz * .5, h, 1.5, 0, 0)
  end

  --- Gelaender als Modell. Es entsteht einmal je Spielstart und bleibt (G.S15Meshes), die Lage der Bahnen aendert sich nicht.
  local function railMesh(name, pieces, y0, y1, cols, post)
    local store = G.S15Meshes or {}
    G.S15Meshes = store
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
    local red, white, steel = G.C.red, G.C.white, rgb(196, 212, 224)
    local F = { shut = {}, lead = {} }
    for k = 1, 2 do
      if #rt.shut[k] > 0 then F.shut[#F.shut + 1] = railMesh(key .. "zu" .. k, rt.shut[k], 1.3, 1.9, { steel }, steel) end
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
    local busy = false                                       -- wer beim Ereignis schon dahinter war, faehrt hier noch heraus
    for _, r in ipairs(G.racers or {}) do
      local i = r.z // G.SEG_LEN + 1
      if not r.route and i > rt.from and i < rt.to + 1 then busy = true end
    end
    if not busy then put(F.lead[2]) end
  end

  ---------------------------------------------------------------------------
  -- Je Bild: bewegliche Modelle
  ---------------------------------------------------------------------------
  function L.push(now, near)
    local id, t = G.M3.id, clock()
    if not (id and snacks and kreuz) then return end
    local function on(i, lane) local x, y, z, tx, _, tz = G.evalTrack3D(segZ(i), lane) return x, y, z, atan(tx, tz) end
    -- Drehkreuz: Schranke vor den zwei geschlossenen Spuren
    local s = G.segs[kreuz]
    if near(s.wx, s.wy, s.wz, 190) then
      local a, b = openAt(t)
      for k = 1, 3 do
        local o = LANES[k] * s.hw
        local shut = a and k ~= a and k ~= b
        local h = atan(s.tx, s.tz)
        if shut and id.boom then r3d.mesh(id.boom, s.wx + s.rx * (o + 2.1), s.wy + 1.5, s.wz + s.rz * (o + 2.1), h, 2.05, 0, 0) end
        if id.ampel then r3d.mesh(shut and id.ampelRot or id.ampel, s.wx + s.rx * o, s.wy + 7.2, s.wz + s.rz * o, h + pi, 1.1, 0, 0) end
      end
    end
    for _, ob in ipairs(G.dynObs) do
      if ob.away then                                       -- weggeschossen (core/shoot_off.lua)
      elseif ob.kind == "s15volley" then
        local lane = ob:pose()
        local x, y, z = on(ob.seg, lane)
        if near(x, y, z, 150) then
          r3d.mesh(id.beachball, x, y + ob.up + .5, z, now * 2, 1.25, now * 5)
          local sx, sy, sz = on(ob.seg, ob.turn < .5 and ob.spot or lane)                   -- der Schatten wartet schon dort, wo er auftippt
          if abs(ob.turn < .5 and ob.spot or lane) < 1.1 then r3d.mesh(id.shade, sx, sy + .56, sz, 0, ob.turn < .5 and .6 + 1.5 * ob.turn or 1.3 - ob.turn * .6) end
        end
      elseif ob.kind == "s15enten" then
        local e = G.segs[ob.seg]
        if near(e.wx, e.wy, e.wz, 190) then
          for k = 0, id.entemama and DUCKS.n - 1 or 0 do
            local last = k == DUCKS.n - 1
            local lane, dir, go = duckAt(t + 20 - k * DUCKS.lag - (last and .25 or 0))
            local side = max(0, min(1, (abs(lane) - 1.05) / .45)) * (k - 2) * 1.5      -- am Rand stehen sie nebeneinander
            local x, y, z = on(ob.seg, lane)
            local step = t * (k == 0 and 9 or 13) + k
            local hop = go and abs(sin(step)) * (last and .34 or .16) or 0
            r3d.mesh(k == 0 and id.entemama or last and id.entekatze or id.entekind or id.ducks, x + e.tx * side, y + .32 + hop, z + e.tz * side,
              atan(e.rx * dir, e.rz * dir) + sin(step) * .10, k == 0 and 1.55 or last and 1.15 or 1, 0, go and sin(step) * .16 or 0)
          end
        end
      elseif ob.kind == "s15eimer" then
        ob:pose()
        local x, y, z, h = on(ob.seg, ob.lane)
        if near(x, y, z, 190) then
          local u = ob.u - BUCKET.tip
          local tip = u < 0 and (u > -1.2 and sin(now * 26) * .09 or 0) or u < .3 and u / .3 * 2.1 or u < 1.1 and 2.1 or max(0, 2.1 * (1 - (u - 1.1) / .4))
          r3d.mesh(id.eimer or id.bucket, x, y + 10.6, z, h, id.eimer and 1 or 3.6, tip, 0)
          if u > .2 and u < .25 + BUCKET.pour and id.schwall then r3d.mesh(id.schwall, x, y + 9.6 * (1 - min(1, (u - .2) * 4)), z, h + now, 1, 0, 0) end
          if u > -1.2 and u < 1.1 then r3d.mesh(id.shade, x, y + .56, z, 0, 2.6) end
        end
      end
    end
    for _, q in ipairs(snacks) do
      if t - q.got > 3 or t < q.got then
        local x, y, z = on(q.seg, q.lane)
        if near(x, y, z, 130) then r3d.mesh(q.kind == 1 and id.pommes or id.icecream or id.treat, x, y + 1.5 + sin(now * 3 + q.lane) * .25, z, now * 1.8, q.kind == 1 and id.pommes and 1.5 or 2.1) end
      end
    end
    if id.wespe then                                          -- Wespen hinter allen, die genascht haben
      for _, r in ipairs(G.racers or {}) do
        if r.s15Wasp then
          local x, y, z = G.evalTrack3D(r.z, r.x, r.route)
          if near(x, y, z, 110) then for k = 0, 2 do local a = now * 3.4 + k * 2.1 r3d.mesh(id.wespe, x + cos(a) * 1.7, y + 3.1 + sin(now * 7 + k) * .4, z + sin(a) * 1.7, -a, .75, 0, sin(now * 40 + k) * .15) end end
        end
      end
      for k, q in ipairs(S15.wasps or {}) do if near(q[1], q[2], q[3], 90) then local a = now * 2.2 + k * 2 r3d.mesh(id.wespe, q[1] + cos(a) * 1.5, q[2] + sin(now * 5 + k) * .5, q[3] + sin(a) * 1.5, -a, .6) end end
    end
    -- Rasensprenger
    local sp = G.segs[sprenger]
    if id.strahl and near(sp.wx, sp.wy, sp.wz, 150) then
      local o = -(sp.hw + 1.6)
      local x, z = sp.wx + sp.rx * o, sp.wz + sp.rz * o
      for k = 0, 2 do r3d.mesh(id.strahl, x, sp.wy + .5, z, atan(sp.rx, sp.rz) + sin(now * 1.4) * .5 + (k - 1) * .28, 1) end
    end
    -- Rettungsringe
    for _, q in ipairs(rings) do
      local u = (t - q.shot) / (q.eta or 1)
      if u >= 0 and u < 1.5 then
        local x, y, z = on(q.seg, q.lane)
        if near(x, y, z, 190) then
          local v = min(1, u)
          local a = q.from
          r3d.mesh(id.rettung or id.ring, a[1] + OX + (x - a[1] - OX) * v, a[2] + 2 + (y + .7 - a[2] - 2) * v + 9 * v * (1 - v), a[3] + OZ + (z - a[3] - OZ) * v, now * 6, id.rettung and 1 or 3, u < 1 and .5 or 0, 0)
          r3d.mesh(id.shade, x, y + .56, z, 0, .8 + v)
        end
      end
    end
    -- Zielring im Sprungbecken und Fontaene nach der Landung
    local x, y, z = on(S15.land, L.ringLane(t))
    if near(x, y, z, 260) then
      r3d.mesh(id.zielring or id.ring, x, y + .5, z, now * .5, id.zielring and 1 or 5)
      local q = S15.splashAt
      if q and t - q[1] < .7 and id.schwall then local u = (t - q[1]) / .7 local sx, sy, sz = on(S15.land, q[2]) r3d.mesh(id.schwall, sx, sy - 2 * u, sz, now * 3, .4 + .6 * sin(u * pi), 0, 0) end
    end
    -- Wellen
    if S15.waves and wave then
      for k = 1, WAVES do
        local wz = waveZ(k)
        local wx, wy, wz3, tx, _, tz = G.evalTrack3D(wz, 0)
        if near(wx, wy, wz3, 170) then
          local u = (wave.b - wz) / (wave.b - wave.a)
          local sc = min(1, u * 6, (1 - u) * 6)
          if sc > .03 then r3d.mesh(id.welle or id.tidal, wx, -.5 - (1 - sc) * 2, wz3, atan(-tx, -tz), id.welle and 1 or 2.4 * sc) end
        end
      end
    end
    detour(S15.leer, near)
  end
  return L
end
