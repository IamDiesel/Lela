-- Lola-Kart 3D · Wollknaeuel-Lasso: faengt den Vordermann ein und zieht einen an ihn heran und vorbei
--
-- Der Geworfene kann ausweichen: huepfen oder rechtzeitig zur Seite fahren. Dann hat der Werfer das Nachsehen:
--   Wollkugel         der Normalfall: Das Lasso schnappt zurueck und wickelt den Werfer ein. Lenken geht, Items und Turbo
--                     nicht. Schnelles Tippen auf Item befreit frueher. Wer ausgewichen ist, bekommt einen kleinen Turbo.
--   Falscher Fang     selten: Am Lasso haengt eine Muelltonne und bremst.
--   Leine verkehrt    im letzten Augenblick gehuepft: Der andere schnappt sich das Ende, saust davon und bremst den Werfer.
--
-- Ueber einen Wurf entscheidet das Geraet, das den Geworfenen steuert, und meldet das Ergebnis (Paket ITEM "lasso_end").
return function(G)
  local L = {}
  G.LASSO = L

  local CAUGHT, BALL, BIN, REVERSE = 1, 2, 3, 4          -- Ausgang eines Wurfs, steht auch im Paket
  local RANGE, MIN_AHEAD, EMPTY_THROW = 4200, 60, 1500   -- Reichweite nach vorn; Flugweite, wenn niemand da ist (alle mal PHYS.roadRate)
  local AIM_RATE, CATCH_X = 1.5, 0.36                    -- so traege zielt das Lasso nach, so nah muss es landen
  local PERFECT = 0.24                                   -- so kurz vorher gehuepft: Leine verkehrt
  local BIN_CHANCE, BOT_DODGE = 0.2, { 0.12, 0.22, 0.34 } -- je Schwierigkeit
  local TAP_FREE = 0.16                                  -- jeder Druck verkuerzt die Wollkugel
  local PASSED = 130                                     -- so weit vorbei: Lasso loslassen
  local BRAKE = 3600
  -- Was der Zustand mit dem Kart macht: Dauer, hoechstes Tempo (Anteil), Turbo gesperrt
  local KINDS = {
    caught = { time = 2.6, cap = 0.70, noBoost = true },
    pull   = { time = 2.6 },
    ball   = { time = 2.2, cap = 0.86, noBoost = true, noItem = true },
    bin    = { time = 2.0, cap = 0.76, noBoost = true },
    towed  = { time = 1.8, cap = 0.72, noBoost = true },
  }

  local throws, state, aloft = {}, {}, {}                -- fliegende Lassos; Zustand und Zeit in der Luft je Startplatz

  function L.clear() throws, state, aloft = {}, {}, {} end

  local function ahead(a, b) return (b.z - a.z + G.TRACK_LEN) % G.TRACK_LEN end
  local function atGate(slot) return G.PARTY and G.PARTY.on and G.PARTY.GATE.isBusy(slot) end
  local function bubble(r, txt, col, time) if r.isPlayer then G.showBubble(txt, time or 1.5, col) end end

  local function set(slot, kind, other)
    state[slot] = { kind = kind, t = KINDS[kind].time, other = other }
  end

  --- Vordermann in Reichweite, sonst nil
  function L.target(r, idx)
    local rate = G.PHYS.roadRate(r)
    local best, bd = nil, RANGE * rate
    for i, o in ipairs(G.racers) do
      local d = ahead(r, o)
      if i ~= idx and d > MIN_AHEAD * rate and d < bd and not o.finished and not atGate(i) and not G.WEAR.parked(o) and G.ROUTES.sameRoad(r, o)
         and not (state[i] and state[i].kind == "caught") then best, bd = i, d end
    end
    return best, bd
  end

  local function throw(slot, target)
    local r, t = G.racers[slot], G.racers[target or 0]
    if not r then return end
    local rate = G.PHYS.roadRate(r)
    local d = t and ahead(r, t) or EMPTY_THROW * rate
    throws[#throws + 1] = { by = slot, target = t and target, t = 0, time = 0.6 + d / (6500 * rate), aim = t and t.x or r.x, dist = d }
    if t and t.isPlayer then
      sfx.play("homing_warn")
      G.showBubble("LASSO VON HINTEN! SPRING!", 1.3, G.C.red)
    end
  end

  --- Item benutzt. sync(kind, z, x, ziel) meldet es den Mitspielern.
  function L.use(r, idx, sync, play)
    local target = L.target(r, idx)
    throw(idx, target)
    sync("lasso", r.z, r.x, target or 0)
    play("hop")
    bubble(r, "YIIIHAA!", G.C.pink, 1.0)
  end

  -- ===== Ausgang eines Wurfs, auf jedem Geraet gleich =====

  local function boost(r, sec) if G.PHYS.ownsRacer(r) then r.boostTimer = math.max(r.boostTimer, sec) end end

  local function finish(code, by, target)
    local w, t = G.racers[by], G.racers[target or 0]
    if not w then return end
    for i = #throws, 1, -1 do if throws[i].by == by then table.remove(throws, i) end end
    if code == CAUGHT and t then
      set(target, "caught", by); set(by, "pull", target)
      boost(w, KINDS.pull.time)
      t.squashY = 0.2
      G.PHYS.playAt("spin", t); G.PHYS.playAt("boost", w)
      bubble(t, "EINGEFANGEN!", G.C.pink); bubble(w, "HAB DICH! ZIEEEH!", G.C.gold)
      if G.PHYS.ownsRacer(t) then G.FUN.onHit(t, by, "lasso") end
    elseif code == REVERSE and t then
      set(by, "towed", target)
      boost(t, 1.8)
      G.PHYS.playAt("trick", t)
      G.spawnEmote(t, "cheer", 1.2)
      bubble(t, "LEINE GESCHNAPPT! TURBO!", G.C.gold); bubble(w, "HE! DAS IST MEIN LASSO!", G.C.red)
    else
      set(by, code == BIN and "bin" or "ball")
      G.PHYS.playAt(code == BIN and "bump" or "boo", w)
      G.spawnEmote(w, "dizzy", 1.2)
      bubble(w, code == BIN and "FALSCHER FANG! EINE MÜLLTONNE!" or "VERHEDDERT! SCHNELL ITEM TIPPEN!", G.C.orange, 2.0)
      if t then boost(t, 0.8); bubble(t, "AUSGEWICHEN! TURBO!", G.C.green, 1.2) end
    end
  end

  local function decide(th)
    local w, t = G.racers[th.by], G.racers[th.target or 0]
    local code = CAUGHT
    if not t or t.finished or t.starTimer > 0 or (t.safeTimer or 0) > 0 or atGate(th.target) or G.WEAR.parked(t) then code = BALL
    elseif (t.shieldTimer or 0) > 0 then t.shieldTimer, code = 0, BALL
    elseif G.PHYS.isAloft(t) then code = (aloft[th.target] or 9) < PERFECT and REVERSE or BALL
    elseif math.abs(t.x - th.aim) > CATCH_X then code = BALL
    elseif not t.isPlayer and math.random() < (BOT_DODGE[G.aiDiff or 2] or 0.22) then code = BALL end
    if code == BALL and math.random() < BIN_CHANCE then code = BIN end
    if G.MP.active then G.MP.sendItem("lasso_end", code, 0, th.target and th.by or 0, th.target or th.by) end
    finish(code, th.by, th.target)
  end

  --- Meldung aus dem Netz; true, wenn sie hierher gehoert. Beim Ergebnis ist src der Geworfene und tgt der Werfer
  --- (tgt = 0: es war niemand da, dann ist src der Werfer).
  function L.receive(kind, z, src, tgt)
    if kind == "lasso" then throw(src, tgt > 0 and tgt or nil)
    elseif kind == "lasso_end" then
      if tgt > 0 then finish(math.floor(z), tgt, src) else finish(math.floor(z), src) end
    else return false end
    return true
  end

  --- Itemtaste, waehrend der Fahrer in der Wollkugel steckt: befreit ein Stueck. true = es darf kein Item fliegen
  function L.tapFree(r)
    local s = state[r.kartSlot]
    if not s or not KINDS[s.kind].noItem then return false end
    s.t = s.t - TAP_FREE
    r.squashY = 0.12
    if r.isPlayer then sfx.play("click") end
    return true
  end

  --- "caught", "pull", "ball", "bin", "towed" oder nil und die Restzeit
  function L.stateOf(slot) local s = state[slot] if s then return s.kind, s.t end end

  -- ===== Je Physikschritt =====

  local function fly(dt)
    for i = #throws, 1, -1 do
      local th = throws[i]
      local t = G.racers[th.target or 0]
      th.t = th.t + dt
      if t then th.aim = th.aim + (t.x - th.aim) * math.min(1, AIM_RATE * dt) end
      if th.t >= th.time and not th.decided then
        th.decided = true
        if G.PHYS.ownsRacer(t or G.racers[th.by]) then decide(th) end
      elseif th.t > th.time + 1.2 then table.remove(throws, i) end      -- Ergebnis ging verloren
    end
  end

  local function hold(slot, s, dt)
    local r, k, o = G.racers[slot], KINDS[s.kind], G.racers[s.other or 0]
    s.t = s.t - dt
    if s.t <= 0 or r.finished or atGate(slot) or (o and (o.finished or atGate(s.other))) then state[slot] = nil return end
    if s.kind == "pull" and o then                       -- vorbeigezogen: loslassen, mit Restschwung weiter
      local past = ahead(o, r)
      local rate = G.PHYS.roadRate(r)
      if past > PASSED * rate and past < RANGE * rate then
        if G.PHYS.ownsRacer(r) then r.boostTimer = math.min(r.boostTimer, 0.6) end
        state[slot] = nil
        if state[s.other] and state[s.other].kind == "caught" then state[s.other] = nil end
        return
      end
    end
    if not G.PHYS.ownsRacer(r) then return end
    if k.noBoost then r.boostTimer = 0 end
    if k.cap and not G.PHYS.isAloft(r) then
      local cap = G.SPEED_TIERS[G.speedTier].maxSpd * k.cap
      if r.speed > cap then r.speed = math.max(cap, r.speed - BRAKE * dt) end
    end
  end

  function L.update(dt)
    for slot, r in ipairs(G.racers) do aloft[slot] = G.PHYS.isAloft(r) and (aloft[slot] or 0) + dt or 0 end
    fly(dt)
    for slot in ipairs(G.racers) do if state[slot] then hold(slot, state[slot], dt) end end
  end

  -- ===== Zeichnen (nach der 3D-Welt) =====

  local wool, woolDk

  --- Dicker Faden zwischen zwei Bildpunkten
  local function strand(x0, y0, x1, y1, thick)
    local steep = math.abs(y1 - y0) > math.abs(x1 - x0)
    for o = -thick - 1, thick + 1 do
      local col = math.abs(o) > thick and woolDk or wool
      if steep then gfx.line(x0 + o, y0, x1 + o, y1, col) else gfx.line(x0, y0 + o, x1, y1 + o, col) end
    end
  end

  local function handOf(r)
    local x, y, z = G.evalTrack3D(r.z, r.x, r.route)
    return x, y + 1.3 + (r.isPlayer and (G.hopZ or 0) * 0.012 or 0), z
  end

  --- Seil im Raum, haengt in der Mitte durch; wave = schlaengelt noch
  local function rope(ax, ay, az, bx, by, bz, wave, now)
    local px, py2
    for i = 0, 14 do
      local f = i / 14
      local belly = math.sin(f * math.pi)
      local vis, sx, sy, sc = r3d.project(ax + (bx - ax) * f + math.sin(f * 14 - now * 16) * wave * belly, ay + (by - ay) * f - belly * 0.35, az + (bz - az) * f, true)
      if vis and sc > 1 then
        if px then strand(px, py2, math.floor(sx), math.floor(sy), G.clamp(math.floor(sc * 0.06), 1, 4)) end
        px, py2 = math.floor(sx), math.floor(sy)
      else px = nil end
    end
  end

  --- Liegender Ring um einen Punkt, halbe Breite w und Hoehe h in Weltmass
  local function loop(x, y, z, w, h, tilt)
    local vis, sx, sy, sc = r3d.project(x, y, z, true)
    if not vis or sc <= 2 then return end
    local thick = G.clamp(math.floor(sc * 0.05), 1, 3)
    local lx, ly
    for i = 0, 16 do
      local a = i / 16 * math.pi * 2
      local nx, ny = math.floor(sx + math.cos(a) * w * sc), math.floor(sy + math.sin(a) * h * sc + math.cos(a) * tilt * sc)
      if lx then strand(lx, ly, nx, ny, thick) end
      lx, ly = nx, ny
    end
  end

  local function wrapped(r, now)
    local x, y, z = handOf(r)
    for k = -1, 1 do loop(x, y - 0.15 + k * 0.45, z, 1.35 - math.abs(k) * 0.2, 0.22, math.sin(now * 5 + k * 2) * 0.25) end
  end

  function L.draw(py)
    if #throws == 0 and not next(state) then return end
    local now = game.time()
    wool, woolDk = wool or gfx.rgb(255, 111, 181), woolDk or gfx.rgb(150, 28, 92)
    local function near(r) local x, y, z = G.evalTrack3D(r.z, r.x, r.route) return (x - G.cam3dX) ^ 2 + (z - G.cam3dZ) ^ 2 < 8100 and math.abs(y - py) < 12 end
    for _, th in ipairs(throws) do
      local w, t = G.racers[th.by], G.racers[th.target or 0]
      if near(w) then
        local f = math.min(1, th.t / th.time)
        local z = (w.z + (t and ahead(w, t) or th.dist) * f) % G.TRACK_LEN
        local x, y, wz = G.evalTrack3D(z, w.x + (th.aim - w.x) * f, t and t.route or w.route)
        local ax, ay, az = handOf(w)
        rope(ax, ay, az, x, y + 1.8, wz, 0.35, now)
        loop(x, y + 1.8, wz, 1.3, 0.45, math.sin(now * 18) * 0.3)
      end
    end
    for slot, s in pairs(state) do
      local r, o = G.racers[slot], G.racers[s.other or 0]
      if r and near(r) then
        if s.kind == "pull" or s.kind == "towed" then
          local ax, ay, az = handOf(r)
          local bx, by, bz = handOf(o)
          if near(o) then rope(ax, ay, az, bx, by, bz, 0.05, now) end
        elseif s.kind == "bin" then
          G.sprLassoBin = G.sprLassoBin or gfx.load_sprite("sprites/prop_lasso_bin.png")
          local x, y, z = G.evalTrack3D((r.z - 75) % G.TRACK_LEN, r.x + math.sin(now * 5) * 0.2, r.route)
          local ax, ay, az = handOf(r)
          rope(ax, ay, az, x, y + 0.8, z, 0.05, now)
          r3d.sprite(G.sprLassoBin, x, y + math.abs(math.sin(now * 11)) * 0.3, z, 1.9, math.sin(now * 9) * 14, false)
        else wrapped(r, now) end
      end
    end
  end
end
