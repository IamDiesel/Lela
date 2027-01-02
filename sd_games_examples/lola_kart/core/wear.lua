-- Lola-Kart 3D · Zustand der Karts: Stoesse nutzen ab, am Ende steht eine Panne, und der Fahrer greift zum Hammer
--
-- Jedes Kart startet heil (h = 1). Treffer kosten viel, Rempler und Waende etwas, Turbo nur ein bisschen. Vor der Panne wird
-- immer gewarnt: erst klappert es (Stufe 1), dann qualmt es (Stufe 2) mindestens SMOKE_MIN Sekunden lang. Werkzeugkisten auf
-- der Strecke flicken ein Stueck. Eine Panne hat drei Abschnitte:
--   ROLL   das Kart rollt an den Rand und steht dort, niemand kann es rammen
--   FIX    der Fahrer steigt aus und haemmert, jeder Druck aufs Gas ist ein Schlag (ohne Druecken langsam von allein)
--   KICK   der letzte Druck ist der Tritt, danach geht es mit einem kleinen Turbo weiter
-- Nach einer Panne haelt das Kart viel laenger durch, mehr als eine je Rennen ist selten.
--
-- An ist das in der Partyregel "Schrottkart" und mit dem Schalter "Verschleiß" (Optionen, ab Werk aus) in allen Rennen. Im WLAN gilt
-- der Schalter des Hosts (START-Paket). Jedes Geraet entscheidet ueber seine eigenen Karts und meldet deren Stand:
--   WEAR|slot|abschnitt|zustand in %|schlaege|x des Karts|x des Fahrers
-- Gezeichnet wird alles in render/repair.lua.
return function(G)
  local MP, IN = G.MP, G.IN
  local W = { on = false, mode = 0, state = {}, boxes = {} }
  G.WEAR = W

  local ROLL, FIX, KICK = 1, 2, 3
  W.ROLL, W.FIX, W.KICK = ROLL, FIX, KICK

  -- Was wie viel kostet. bump und wall: Grundwert und Zuschlag bei voller Wucht; boost je Sekunde
  local COST = { hit = { 0.16, 0 }, bump = { 0.012, 0.045 }, wall = { 0.025, 0.045 } }
  local BOOST_COST, WALL_CD = 0.010, 0.9
  local TOUGH = 0.3                                       -- Kosten nach der ersten Panne
  local RATTLE, SMOKE, SMOKE_MIN = 0.45, 0.20, 4
  local PACK = 6                                          -- das Gedraenge am Start zaehlt noch nicht (Sekunden)
  local FROM, UNTIL = 12, 0.9                             -- keine Panne in den ersten Sekunden und kurz vor dem Ziel (Anteil)
  local ROLL_TIME, OUT_TIME, KICK_TIME, KICK_HIT = 0.85, 0.35, 0.65, 0.25
  local HITS, SELF_TAP, QUICK = 8, 0.5, 3.4               -- Schlaege samt Tritt; Abstand ohne Druecken; so schnell zaehlt als flink
  local TURBO, TURBO_QUICK, SAFE = 0.8, 1.3, 1.2
  local CLEAR_AHEAD = 26                                  -- so viele Segmente ohne Sprung voraus
  local BOXES, BOX_BACK, BOX_HEAL, BOX_LANES = 3, 10, 0.35, { -0.5, 0.45, 0.0 }      -- Werkzeugkisten je Runde
  local SHAKE = 0.2                                       -- so weit muss der Ausschlag umkehren, damit ein Schuetteln zaehlt
  W.HITS, W.KICK_HIT, W.OUT_TIME = HITS, KICK_HIT, OUT_TIME
  W.PEDAL = { x = 372, y = 200, w = 92, h = 86 }          -- Pedal auf dem Touchscreen

  -- Alle tragen es mit Fassung. Nur die Ente nicht.
  local CALM = {
    lola = "Passiert den Besten.", snuggles = "Haben wir gleich.", fox = "Nur eine Kleinigkeit.", orange = "Halb so wild.",
    baby = "Heile, heile!", peng_m = "Ganz ruhig, Frack sitzt.", peng_f = "Atmen, Schatz.", girl = "Tief einatmen.",
    boy = "Weiter geht's gleich.", dobby = "Socke hoch, weiter.", owl = "Ein Konstruktionsfehler.", unicorn = "Wir bleiben jetzt alle ruhig.",
    ferret = "Das rechnen wir kurz durch.",
  }
  local RANT = { "Quaaak! Was ist DAS?!", "Du elende Rostlaube!", "So ein Mistkarren!", "Wer hat das gebaut?!", "Quak! Quak! QUAAAK!",
    "Schrott! Alles Schrott!", "Ich will den Chef!", "Bei meiner Krone!", "Unerhört! Quak!" }
  local RANT_EVERY = 0.85

  -- ===== Einstellung =====

  function W.load() W.mode = game.load_kv("wear", 0) ~= 0 and 1 or 0 end
  function W.cycle() W.mode = 1 - W.mode; game.save_kv("wear", W.mode) end
  function W.label() return W.mode == 1 and "An" or "Aus" end

  local function plainLane(i)
    for k = -3, 2 do
      local s = G.segs[(i - 1 + k) % G.NUM_SEGS + 1]
      if s.hasBoxes or s.puddle or s.slippery or s.kicker then return false end
    end
    for _, b in ipairs(W.boxes) do if math.abs(b.seg - i) < 20 then return false end end
    return true
  end

  --- Vor jedem Rennen, wenn die Strecke steht. byRule: eine Partyregel schaltet es ein, egal was eingestellt ist.
  function W.start(byRule)
    local mode = MP.active and MP.role == "client" and MP.hostWear or W.mode
    W.on, W.state, W.boxes = byRule or mode == 1, {}, {}
    if not W.on then return end
    for n = 1, BOXES do                                   -- ueberall dieselben Stellen, ohne Zufall
      local seg = G.OBST.findSpot(math.floor((n - 0.35) / BOXES * G.NUM_SEGS) + 1, plainLane)
      if seg then W.boxes[#W.boxes + 1] = { seg = seg, z = (seg - 0.5) * G.SEG_LEN, x = BOX_LANES[n], back = 0 } end
    end
  end

  local function stateOf(slot)
    local st = W.state[slot]
    if not st then st = { h = 1, phase = 0, t = 0, taps = 0, smoked = 0, wallCd = 0, fixes = 0, sent = 1, sentAt = 0 }; W.state[slot] = st end
    return st
  end

  -- ===== Auskunft =====

  local function live(slot) return W.on and W.state[slot] or nil end
  --- Zustand 0 bis 1, nil wenn Verschleiss aus ist
  function W.health(slot) return W.on and stateOf(slot).h or nil end
  --- 0 heil, 1 klappert, 2 qualmt, 3 steht am Rand
  function W.stage(slot)
    local st = live(slot)
    if not st then return 0 end
    return st.phase > 0 and 3 or st.h <= SMOKE and 2 or st.h <= RATTLE and 1 or 0
  end
  --- Abschnitt der Panne, Sekunden darin, Stand; nil = faehrt
  function W.scene(slot)
    local st = live(slot)
    if st and st.phase > 0 then return st.phase, st.t, st end
  end
  --- Steht dieses Kart mit Panne am Rand? Dann rammt, trifft und faengt es niemand.
  function W.parked(r) local st = live(r.kartSlot) return st ~= nil and st.phase > 0 end
  --- Ist der Fahrer ausgestiegen?
  function W.isOut(r)
    local st = live(r.kartSlot)
    return st ~= nil and (st.phase == FIX and st.t > OUT_TIME * 0.5 or st.phase == KICK)
  end
  --- Spur einer nahen Werkzeugkiste fuer einen Computergegner, dessen Kart sie braucht
  function W.toolLane(slot, segIdx)
    local st = live(slot)
    if not st or st.h > 0.6 then return nil end
    for _, b in ipairs(W.boxes) do
      if b.back <= game.time() and (b.seg - segIdx) % G.NUM_SEGS <= 9 then return b.x end
    end
  end

  -- ===== Ablauf, auf jedem Geraet =====

  local function own(r) return G.PHYS.ownsRacer(r) end
  local function maxSpd() return G.SPEED_TIERS[G.speedTier].maxSpd end

  local function send(slot, st)
    st.sent, st.sentAt = st.h, game.time()
    if not MP.active then return end
    MP.sendToHostOrAll(string.format("LKM|WEAR|%d|%d|%d|%d|%.2f|%.2f", slot, st.phase, math.floor(st.h * 100 + 0.5), st.taps, st.x or 0, st.man or 0))
  end

  local function enter(slot, phase)
    local r, st = G.racers[slot], stateOf(slot)
    st.phase, st.t = phase, 0
    if phase == ROLL then
      st.taps, st.hitAt, st.ranted, st.kicked = 0, nil, -9, false
      G.PHYS.playAt("engine_blow", r)
      G.spawnEmote(r, "alert", 1.0)
    elseif phase == FIX then
      local id = G.DRIVERS[r.drv].id
      if id ~= "duck" then G.FUN.say(r, CALM[id] or CALM.lola, 2.6) end
      G.PHYS.playAt("hop", r)
    end
  end

  --- Ein Schlag mit dem Hammer
  local function strike(slot, st)
    local r = G.racers[slot]
    st.hitAt, r.squashY = game.time(), 0.12
    G.PHYS.playAt("bump", r)
  end

  local function done(slot, st)
    local r, quick = G.racers[slot], (st.took or 9) <= QUICK
    st.phase, st.h, st.smoked, st.fixes = 0, 1, 0, st.fixes + 1
    if own(r) then
      r.boostTimer, r.postBoostTarget = quick and TURBO_QUICK or TURBO, nil
      r.speed = maxSpd() * 0.4
      r.safeTimer, r.blinkTimer = SAFE, SAFE
      if W.onFixed then W.onFixed(slot, quick) end
      send(slot, st)
    end
    G.PHYS.playAt("boost", r)
    if r.isPlayer then G.showBubble(quick and "FLINK REPARIERT! TURBO!" or "WIE NEU! FAST!", 1.4, G.C.gold) end
  end

  --- Meldung eines anderen Geraets ueber sein Kart
  function W.receive(f)
    local slot, phase = tonumber(f[3]), tonumber(f[4]) or 0
    local r = slot and G.racers[slot]
    if not W.on or not r or own(r) then return end
    local st, taps = stateOf(slot), tonumber(f[6]) or 0
    st.x, st.man, st.sentAt = tonumber(f[7]), tonumber(f[8]), game.time()
    if phase ~= st.phase then
      if phase > 0 then enter(slot, phase) elseif st.phase > 0 then done(slot, st) end
    end
    if taps > st.taps and phase == FIX then strike(slot, st) end
    st.taps, st.h = taps, (tonumber(f[5]) or 100) / 100
  end

  -- ===== Abnutzung =====

  local function lose(slot, st, r, amount)
    local before = W.stage(slot)
    st.h = math.max(0, st.h - amount * (st.fixes > 0 and TOUGH or 1))
    local now = W.stage(slot)
    if now > before and r.isPlayer then
      sfx.play(now == 2 and "homing_warn" or "bump")
      G.showBubble(now == 2 and "ES QUALMT! SCHNELL ZUR WERKZEUGKISTE!" or "DAS KART KLAPPERT!", 1.8, now == 2 and G.C.red or G.C.orange)
    end
    if now > before or st.sent - st.h > 0.05 then send(slot, st) end
  end

  --- Aus der Physik: Kart r hat etwas abbekommen. kind = "hit", "bump" oder "wall", force = Wucht 0 bis 1
  function W.hurt(r, kind, force)
    local slot = r.kartSlot
    if not W.on or not slot or G.state ~= "race" or G.raceTime < PACK or r.finished or r.starTimer > 0 or not own(r) then return end
    local st, c = stateOf(slot), COST[kind]
    if st.phase > 0 or kind == "wall" and st.wallCd > 0 then return end
    if kind == "wall" then st.wallCd = WALL_CD end
    lose(slot, st, r, c[1] + c[2] * (force or 0))
  end

  -- ===== Panne =====

  --- Wie weit draussen kann auf dieser Seite jemand stehen? Gilt fuer die Segmente, auf denen das Kart ausrollt.
  local function room(r, side)
    if not G.use3d then return 1.5 end
    local i, best = math.floor(r.z / G.SEG_LEN), 1.42
    for k = 0, 10 do
      local s = G.segs[(i + k) % G.NUM_SEGS + 1]
      local wall = side < 0 and s.wallL or side > 0 and s.wallR
      if wall then best = math.min(best, (type(wall) == "number" and wall or 1.05) - 0.06)
      elseif s.verge then
        local lim = side < 0 and s.limL or side > 0 and s.limR
        if lim then best = math.min(best, lim - 0.12) end
      elseif not s.solidGround and (s.wy or 0) >= 4 then best = math.min(best, 0.98) end      -- daneben geht es hinunter
    end
    return best
  end

  local function jumpAhead(r)
    local i = math.floor(r.z / G.SEG_LEN)
    for k = 0, CLEAR_AHEAD do
      local s = G.segs[(i + k) % G.NUM_SEGS + 1]
      if s.jumpId or s.glide or s.gap or s.launchBoost or s.jumpRamp or s.coaster then return true end
    end
    return false
  end

  local function mayBreak(slot, r, st)
    if G.raceTime < FROM or st.smoked < SMOKE_MIN then return false end
    if ((r.lap - 1) * G.TRACK_LEN + r.z % G.TRACK_LEN) / (G.TOTAL_LAPS * G.TRACK_LEN) > UNTIL then return false end
    if G.PARTY.on and (G.PARTY.GATE.isBusy(slot) or G.PARTY.GATE.isNear(slot)) then return false end
    if G.PHYS.isAloft(r) or r.route or r.low or r.starTimer > 0 or r.spinTimer > 0 or G.LASSO.stateOf(slot) then return false end
    if r.isPlayer and (G.gliderTimer > 0 or (G.fallTimer or 0) > 0 or G.SPLASH.busy()) then return false end
    return not jumpAhead(r)
  end

  local function breakDown(slot, r, st)
    local left, right = room(r, -1), room(r, 1)
    local side = r.x < 0 and -1 or 1
    if math.abs(r.x) < 0.3 and math.abs(left - right) > 0.2 then side = left > right and -1 or 1 end
    local far = side < 0 and left or right
    st.x = side * math.min(1.04, far - 0.36)
    st.man = side * math.min(far, math.abs(st.x) + 0.38)
    st.v, st.x0, st.took = r.speed, r.x, nil
    if r.isPlayer then G.releaseDrift(false) end
    enter(slot, ROLL)
    send(slot, st)
  end

  --- Ein Druck. Der letzte ist der Tritt.
  local function tap(slot)
    local st = live(slot)
    if not st or st.phase ~= FIX or st.t < OUT_TIME then return end
    st.taps, st.tapAt = st.taps + 1, st.t
    if st.taps >= HITS then st.took = ROLL_TIME + st.t + KICK_TIME; enter(slot, KICK) else strike(slot, st) end
    send(slot, st)
  end

  --- Eigenes Kart mit Panne: Physik und Lenkung haben Pause, es geht nur noch an den Rand und dort bleibt es stehen.
  local function hold(slot, r, st, dt)
    r.boostTimer, r.spinTimer, r.postBoostTarget = 0, 0, nil
    G.FREE.straighten(r, math.exp(-6 * dt))
    if st.phase == ROLL then
      local f = math.min(1, st.t / ROLL_TIME)
      r.speed = st.v * (1 - f) * 0.8
      r.x = st.x0 + (st.x - st.x0) * f * f * (3 - 2 * f)
      r.steerVis = (st.x - st.x0) * (1 - f)
      if f >= 1 then st.z = r.z; enter(slot, FIX); st.tapAt = OUT_TIME; send(slot, st) end
      return
    end
    r.speed, r.x, r.z, r.steerVis = 0, st.x, st.z, 0
    if st.phase == FIX then
      if not r.isPlayer then                              -- Computergegner klopfen unterschiedlich schnell
        st.bot = (st.bot or 0) + dt * (2.2 + (r.skill or 0.9) * 2)
        if st.bot >= 1 then st.bot = 0; tap(slot) end
      elseif st.t - (st.tapAt or 0) > SELF_TAP then tap(slot) end
    end
  end

  local function rant(r, st)
    if st.phase == ROLL or st.phase == FIX and st.t < OUT_TIME * 0.6 or G.DRIVERS[r.drv].id ~= "duck" then return end
    local now = game.time()
    if now - st.ranted < RANT_EVERY then return end
    st.ranted, st.rant = now, (st.rant or math.random(#RANT)) % #RANT + 1
    G.FUN.say(r, RANT[st.rant], RANT_EVERY + 0.15)
    G.PHYS.playAt("quack", r)
  end

  local function pickTools(slot, r, st)
    if st.phase > 0 or st.h > 0.97 or r.route or r.finished or G.PHYS.isAloft(r) then return end
    for _, b in ipairs(W.boxes) do
      if b.back <= game.time() and G.PHYS.zDist(r.z, b.z) < 95 and math.abs(r.x - b.x) < 0.30 then
        b.back = game.time() + BOX_BACK                   -- auf jedem Geraet, das ihn vorbeifahren sieht
        if own(r) then
          st.h, st.smoked = math.min(1, st.h + BOX_HEAL), 0
          send(slot, st)
          if r.isPlayer then sfx.play("milk"); G.showBubble("WERKZEUG! KART GEFLICKT!", 1.3, G.C.green) end
        end
      end
    end
  end

  --- Je Physikschritt, nach der Bewegung
  function W.update(dt)
    if not W.on or G.state ~= "race" then return end
    local now = game.time()
    for slot, r in ipairs(G.racers) do
      local st = stateOf(slot)
      st.t, st.wallCd = st.t + dt, math.max(0, st.wallCd - dt)
      if r.finished then st.phase = 0
      elseif st.phase > 0 then
        if own(r) then hold(slot, r, st, dt)
        elseif now - st.sentAt > 3 then st.phase = 0 end  -- Meldung ging im WLAN verloren
        rant(r, st)
        if st.phase == KICK and st.t >= KICK_HIT and not st.kicked then
          st.kicked, r.squashY = true, 0.3
          G.PHYS.playAt("backfire", r)
          if r.isPlayer then G.camShake = math.max(G.camShake or 0, 0.3) end
        end
        if st.phase == KICK and st.t >= KICK_TIME and own(r) then done(slot, st)
        elseif own(r) and now - st.sentAt > 0.5 then send(slot, st) end
      else
        local stage = W.stage(slot)
        if stage > 0 and r.speed > 200 then               -- es klappert
          r.squashY = math.max(r.squashY or 0, math.abs(math.sin(now * 23 + slot)) * 0.035 * stage)
          if r.isPlayer and now > (st.clackAt or 0) then st.clackAt = now + (stage == 2 and 0.28 or 0.5) + math.random() * 0.2; sfx.play("click") end
        end
        if own(r) then
          if r.boostTimer > 0 and r.starTimer <= 0 then lose(slot, st, r, BOOST_COST * dt) end
          st.smoked = stage == 2 and st.smoked + dt or 0
          if st.h <= 0 and mayBreak(slot, r, st) then breakDown(slot, r, st) end
        end
      end
      pickTools(slot, r, st)
    end
  end

  -- ===== Tasten, Pedal und Schuetteln =====

  local function mine() local st = G.state == "race" and live(MP.localSlot()) return st and st.phase > 0 end

  local pollBase, steerBase = IN.pollFrame, IN.gatherSteerAndActions
  local fingers = 0

  --- Im geteilten Bild ist das Pedal nur halb so gross und steht im Fenster des Fahrers. Er muss es nicht treffen, sein Kart
  --- steht ja: Dort zaehlt jeder Tipp. sharedPhone = so sieht es ein weiterer Fahrer, gesetzt in core/duo.lua.
  local function onPedal(t)
    return G.sharedPhone or #G.phoneViews() >= 2 or G.hitRect(W.PEDAL, t.x, t.y)
  end

  --- Waehrend der Panne gehoeren die Gastaste und das grosse Pedal der Reparatur.
  function IN.pollFrame(touches)
    if not mine() then fingers = 9 return pollBase(touches) end
    local rest, on = {}, 0
    if MP.hideTouchButtons() then rest = touches
    else
      for _, t in ipairs(touches) do
        if onPedal(t) then on = on + 1 else rest[#rest + 1] = t end
      end
    end
    if on > 0 then MP.lastTouchAt = game.time() end
    pollBase(rest)
    local pressed = on > fingers
    fingers = on
    -- Die Taste selbst, nicht G.inGasEdge: Das Gas gilt hier als gedrueckt (unten), eine Flanke gaebe es dort nie
    if G.inSource == "gamepad" and IN.padApi then pressed = pressed or IN.pedalEdge
    elseif G.inSource == "gamepad" or G.inSource == "keyboard" then pressed = pressed or G.inDriftEdge end
    G.inDriftEdge, G.inDrift = false, false
    G.inGas, G.inGasEdge = true, false
    if pressed then tap(MP.localSlot()) end
  end

  local last, dir = 0, 0
  --- Schuetteln: Jede Umkehr des Ausschlags zaehlt wie ein Druck, Klopfen aufs Gehaeuse auch.
  function IN.gatherSteerAndActions(pl, dt, first)
    local steer, both, bothEdge, knock = steerBase(pl, dt, first)
    if not mine() then last, dir = G.imuSteer or 0, 0 return steer, both, bothEdge, knock end
    if IN.tilting and first ~= false then
      local now = G.imuSteer or 0
      local turn = now - last > SHAKE and 1 or now - last < -SHAKE and -1 or 0
      if turn ~= 0 then
        last = now
        if turn ~= dir then dir = turn; tap(MP.localSlot()) end
      elseif (now - last) * dir > 0 then last = now end
      if knock then tap(MP.localSlot()) end
    end
    return 0, false, false, false
  end
end
