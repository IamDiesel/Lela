-- Lola-Kart 3D · Pfotenparty: Tuersteher-Kater
-- Taste halten oder schnell tippen = schleichen. Schaut der orange Kater her, muss man stehen. Vorher zuckt sein Schwanz.
-- Am Tor (jeder fuer sich): Wer erwischt wird, rutscht ein Stueck zurueck; an der Tuer ist es geschafft.
-- Gemeinsam (ctx.joint, Eroeffnung): Die Fussmatte laeuft rueckwaerts. Erwischt oder hinten heruntergefallen
-- heisst raus, der Letzte gewinnt. Kater und Matte werden dabei immer schneller.
return function(G)
  local PARTY = G.PARTY
  local WARN = 0.55                 -- so lange zuckt der Schwanz, bevor er sich umdreht
  local GRACE = 0.22                -- Reaktionszeit, in der man noch rollen darf
  local STRIDE = 0.2                -- so lange traegt ein Druck: Schnelles Tippen ist damit so flott wie Halten
  local START_X, DOOR_X = 16, 126
  local LANE = 7.2                  -- Abstand der Bahnen in der gemeinsamen Runde

  --- Tempo der Fussmatte in der gemeinsamen Runde
  local function matSpeed(st) return 6 + st.t * 0.6 end

  --- Naechster Abschnitt des Katers. Kurz bis mittellang wegschauen, dann warnen, dann hinschauen.
  local function nextPhase(st)
    local hurry = st.joint and math.max(0.45, 1 - st.t * 0.016) or 1
    if st.phase == "away" then st.phase, st.left = "warn", WARN * math.max(0.7, hurry)
    elseif st.phase == "warn" then st.phase, st.left, st.lookT = "look", (0.7 + st.rng() * 0.9) * hurry, 0
    else st.phase, st.left = "away", (0.9 + st.rng() * 1.6) * hurry end
  end

  local function new(ctx)
    local st = { t = 0, rng = PARTY.rng(ctx.seed), joint = ctx.joint, phase = "look", left = 0.8, lookT = 0, p = {}, lastWins = ctx.joint }
    for i, pl in ipairs(ctx.players) do st.p[i] = { drv = pl.drv, x = ctx.joint and 70 or START_X, caught = 0, walk = 0, stride = 0 } end
    return st
  end

  local function out(st, i)
    PARTY.emit(st, i, "oops")
    PARTY.finishPlayer(st, i, st.t)
  end

  local function step(st, inputs, dt)
    st.t = st.t + dt
    st.left = st.left - dt
    if st.phase == "look" then st.lookT = st.lookT + dt end
    if st.left <= 0 then nextPhase(st) end
    local watching = st.phase == "look" and st.lookT > GRACE
    local alive, lastAlive = 0, nil
    for i, p in ipairs(st.p) do
      if not p.doneAt then
        local pressed = inputs[i].a or inputs[i].press
        p.stride = pressed and STRIDE or math.max(0, p.stride - dt)
        -- Schaut er her, zaehlt nur noch die Taste selbst: Der Ausklang eines Schritts verraet niemanden
        p.moving = p.caught <= 0 and (pressed or (p.stride > 0 and not watching))
        p.caught = math.max(0, p.caught - dt)
        if p.moving then
          p.x, p.walk = p.x + (st.joint and 25 or 21) * dt, p.walk + dt * 14
          if watching then
            PARTY.emit(st, i, "oops")
            if st.joint then PARTY.finishPlayer(st, i, st.t); p.outBy = "kater"
            else p.caught, p.x = 0.9, math.max(START_X, p.x - 20) end
          end
        end
        if st.joint and not p.doneAt then
          p.x = math.min(DOOR_X - 14, p.x - matSpeed(st) * dt)
          if p.x < START_X - 8 then p.outBy = "matte"; out(st, i) end
        elseif p.x >= DOOR_X and not p.doneAt then
          PARTY.emit(st, i, "win"); PARTY.finishPlayer(st, i, st.t)
        end
        if not p.doneAt then alive, lastAlive = alive + 1, i end
      end
    end
    -- Gemeinsame Runde: Der Letzte hat gewonnen (allein gegen niemanden spielt man, bis man raus ist)
    if st.joint and #st.p > 1 and alive == 1 then
      PARTY.emit(st, lastAlive, "win")
      PARTY.finishPlayer(st, lastAlive, st.t + 1)
    end
  end

  --- Schleicht beim Wegschauen, haelt beim Zucken je nach Koennen frueher oder spaeter an.
  local function bot(st, i, brain)
    if brain.phase ~= st.phase then
      brain.phase, brain.at = st.phase, st.t
      brain.react = 0.2 + brain.rng() * (0.68 - brain.skill * 0.42)
      if brain.rng() > 0.81 + brain.skill * 0.16 then brain.react = brain.react + 0.5 end     -- getraeumt
    end
    local since = st.t - brain.at
    if st.phase == "away" then return { a = since > brain.react } end
    return { a = st.phase == "warn" and since < brain.react }
  end

  local function drawKater(st, pen, c, floor)
    local x, y, looking = 143, floor - 24, st.phase == "look"
    local twitch = st.phase == "warn" and math.sin(st.t * 38) * 6 or math.sin(st.t * 2) * 2
    pen.line(x + 9, y + 20, x + 14 + twitch * 0.4, y + 6 + twitch, 3, c.orangeDk)
    pen.round(x - 11, y + 2, 22, 25, 9, c.orange)
    pen.round(x - 6, y + 8, 12, 17, 6, c.cream)
    pen.line(x - 7, y - 14, x - 9, y - 20, 4, c.orange); pen.line(x + 7, y - 14, x + 9, y - 20, 4, c.orange)
    pen.dot(x, y - 6, 12, c.orange)
    for n = -1, 1 do pen.round(x - 0.8 + n * 4, y - 17, 1.6, 4.5, 0.8, c.orangeDk) end
    if looking then
      for _, s in ipairs({ -1, 1 }) do
        pen.dot(x + s * 5, y - 7, 3.2, c.white); pen.dot(x + s * 5 - 1.2, y - 6.6, 1.6, c.ink)
        pen.line(x + s * 8, y - 12.5, x + s * 2.5, y - 10, 1.4, c.orangeDk)          -- grimmige Brauen
      end
      pen.dot(x, y - 2, 1.4, c.pink); pen.line(x - 3, y + 1.8, x + 3, y + 1.8, 1, c.ink)
    else
      pen.round(x - 2.4, y - 9, 4.8, 8, 2.4, c.orangeDk)                             -- Hinterkopf
    end
    pen.round(x - 7, y + 1, 14, 3, 1.5, c.ink); pen.dot(x, y + 5, 1.8, c.yellow)     -- Halsband mit Marke
  end

  local function draw(st, pen, i)
    local c = PARTY.colors()
    local FLOOR = st.joint and 52 or 80                 -- gemeinsam braucht die Matte Platz fuer alle Bahnen
    pen.round(pen.left, pen.top, pen.right - pen.left, pen.bottom - pen.top, 0, c.night)
    for r = 0, 4 do
      for n = 0, 7 do pen.round(n * 24 - 14 + (r % 2) * 12, 6 + r * 15, 18, 8, 1, c.nightDk) end
    end
    pen.round(122, FLOOR - 54, 34, 56, 4, c.woodDk); pen.round(125, FLOOR - 51, 28, 53, 3, c.wood)
    if not st.joint then                                -- gemeinsam steht die Tuer zu hoch fuer das Schild
      pen.round(118, FLOOR - 60, 42, 10, 3, c.pink); pen.title(139, FLOOR - 57.5, "Miau-Club", 5, c.white, nil, 0.5)
    end
    pen.round(pen.left, FLOOR, pen.right - pen.left, pen.bottom - FLOOR, 0, c.brick)
    local matH = st.joint and #st.p * LANE + 4 or 5
    pen.round(8, FLOOR - 1, 112, matH, 2, c.matDk); pen.round(8, FLOOR - 1, 112, matH - 1.6, 1.7, c.mat)
    if st.joint then
      local run = st.t * 6 + st.t * st.t * 0.3            -- zurueckgelegter Weg der Matte
      for n = 0, 6 do 
        for lane = 0, #st.p - 1, 2 do pen.round(10 + (n * 16 - run) % 105, FLOOR + 3 + lane * LANE, 5, 1.4, 0.7, c.pink) end
      end
    end
    if st.phase == "look" then pen.round(8, FLOOR - 34, 116, 33, 10, c.lamp, 46) end   -- sein Blick
    drawKater(st, pen, c, FLOOR)
    local first, last = i, i
    if st.joint then first, last = 1, #st.p end
    for n = first, last do
      local p = st.p[n]
      if not (st.joint and p.outBy) then
        local lift = st.joint and n * LANE or 0
        local bob = p.moving and math.abs(math.sin(p.walk)) * 2.4 or 0
        local shake = (p.caught or 0) > 0 and math.sin(st.t * 50) * 1.4 or 0
        local x = math.min(p.x, DOOR_X + 6) + shake
        pen.round(x - 6, FLOOR - 2 + lift, 12, 2.4, 1.2, c.shadow, 120)
        if st.joint then pen.round(x - 6.5, FLOOR - 3 + lift, 13, 4, 2, G.KIT.SLOT[(n - 1) % #G.KIT.SLOT + 1].fill) end
        pen.head(p.drv, x, FLOOR - 9 - bob + lift, st.joint and 12 or 16)
        PARTY.tag(st, pen, n, x, FLOOR - 6 + lift, true)
        if (p.caught or 0) > 0 then pen.title(x, FLOOR - 30, "!", 9, c.red, c.white, 0.5) end
      end
    end
    if st.phase == "look" then pen.title(66, 8, "Stehen bleiben!", 7, c.white, c.red, 0.5)
    elseif st.phase == "warn" then pen.title(66, 8, "Hm?", 7, c.yellow, c.ink, 0.5) end
  end

  PARTY.addGame({ id = "kater", name = "Türsteher-Kater", hint = "Halten zum Schleichen, stehen, wenn er schaut!", gate = true, action = "Schleichen",
                  sync = { st = { { "phase" }, { "left", 1 } }, p = { { "x", 1 }, { "caught", 1 }, { "moving" }, { "outBy" } } },
                  new = new, step = step, bot = bot, draw = draw })
end
