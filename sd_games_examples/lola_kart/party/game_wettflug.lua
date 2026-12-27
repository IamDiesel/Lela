-- Lola-Kart 3D · Pfotenparty: Wettflattern
-- Flatterlola fuer alle zusammen: ein Bild, dieselben Kratzbaeume, das Tempo steigt. Jeder hat drei Leben, der Letzte
-- gewinnt. Wer raus ist, spukt weiter: Am rechten Rand schwebt sein Geist auf und ab, ein Druck pustet eine Feder
-- los. Sie kostet kein Leben, wirbelt die Getroffenen aber nach oben oder unten.
return function(G)
  local PARTY = G.PARTY
  local F = PARTY.FLATTER                                -- Himmel, Kratzbaum und Katze aus game_flatter.lua
  local LIVES, SPACING, FIRST = 3, 56, 150
  local V0, V_UP = 37, 1.25                              -- Tempo am Anfang und Zuwachs je Sekunde
  local GRAV, FLAP, FALL_MAX = 145, -52, 60
  local HALF0, HALF_DOWN, HALF_MIN = 31, 0.5, 18        -- die Luecken werden je Baum etwas enger
  local HOVER, DIZZY, SAFE = 2.5, 0.5, 1.6
  local FEATHER_V, FEATHER_CD, FEATHER_R, GUST = 60, 2.5, 8, 42
  local GHOST_X, HEAD, CEILING = 150, 12, 29             -- oben ist Platz fuer die Leben-Anzeige

  local BODY = F.shape(HEAD)

  --- Zurueckgelegter Weg; aus der Zeit gerechnet, damit er auf jedem Geraet gleich ist.
  local function scroll(st) local t = math.max(0, st.t - HOVER * 0.6) return V0 * t + V_UP * t * t / 2 end
  local function laneX(i) return 14 + (i - 1) * 13 end   -- versetzt, damit man sich im Pulk erkennt

  --- Kratzbaum n; sie entstehen erst, wenn sie gebraucht werden.
  local function gapAt(st, n)
    while #st.gaps < n do
      local k = #st.gaps + 1
      local y = k == 1 and 46 or st.gaps[k - 1].y
      y = math.max(36, math.min(66, y + st.rng(-19, 19)))
      st.gaps[k] = { x = FIRST + (k - 1) * SPACING, y = y, half = math.max(HALF_MIN, HALF0 - k * HALF_DOWN) }
    end
    return st.gaps[n]
  end

  --- Der naechste Baum, den jemand an der Stelle x (im Bild) noch vor sich hat
  local function nextGap(st, x)
    local n = math.max(1, math.ceil((x + scroll(st) - FIRST - F.LIP_W - BODY.head) / SPACING) + 1)
    return gapAt(st, n)
  end

  local function new(ctx)
    local st = { t = 0, rng = PARTY.rng(ctx.seed), gaps = {}, p = {}, lastWins = true }
    for i, pl in ipairs(ctx.players) do
      st.p[i] = { drv = pl.drv, x = laneX(i), y = 46 + i % 3 * 6, vy = 0, lives = LIVES, dizzy = 0, safe = 0, flap = 0, pop = 0, started = false, cd = 0 }
    end
    return st
  end

  local function crashed(st, p)
    local g = nextGap(st, p.x)
    return F.touching(p.x, p.y, HEAD, g.x - scroll(st), g.y, g.half)
  end

  --- Geist eines Ausgeschiedenen: schwebt auf und ab und pustet Federn
  local function haunt(st, i, p, press, dt)
    p.x, p.y = GHOST_X, 48 + math.sin(st.t * 1.7 + i) * 30
    p.cd = math.max(0, p.cd - dt)
    if press and p.cd <= 0 then
      p.cd, p.fx, p.fy = FEATHER_CD, GHOST_X - 6, p.y
      PARTY.emit(st, i, "flap")
    end
    if not p.fx then return end
    p.fx = p.fx - FEATHER_V * dt
    if p.fx < -10 then p.fx, p.fy = nil, nil return end
    for j, q in ipairs(st.p) do
      if not q.doneAt and q.safe <= 0 and q.dizzy <= 0 and math.abs(q.x - p.fx) < FEATHER_R and math.abs(q.y - p.fy) < FEATHER_R then
        q.vy = q.y < p.fy and -GUST or GUST
        p.fx, p.fy = nil, nil
        PARTY.emit(st, j, "hiss")
        return
      end
    end
  end

  local function fly(st, i, p, press, dt)
    p.safe = math.max(0, p.safe - dt)
    if p.dizzy > 0 then                                  -- benommen, danach vor der naechsten Luecke in der Luft
      p.dizzy = p.dizzy - dt
      local g = nextGap(st, p.x)
      p.y = p.y + (g.y - BODY.mid - p.y) * math.min(1, dt * 8)
      if p.dizzy <= 0 then p.safe, p.started, p.wait, p.vy = SAFE, false, 1, 0 end
      return
    end
    if not p.started then                                -- schwebt bis zum ersten Druck
      p.wait = (p.wait or HOVER) - dt
      if press or p.wait <= 0 then p.started = true end
      if not press then return end
    end
    if press then p.vy, p.flap = FLAP, 1; PARTY.emit(st, i, "flap") end
    p.vy = math.min(FALL_MAX, p.vy + GRAV * dt)
    p.y = math.max(CEILING, p.y + p.vy * dt)
    if p.safe > 0 then p.y = math.min(p.y, F.GROUND - BODY.head - 1) return end
    local bump = crashed(st, p)
    if bump then
      p.lives, p.dizzy, p.pop = p.lives - 1, DIZZY, bump == "ball" and 1 or 0
      PARTY.emit(st, i, "oops")
      if p.lives == 0 then PARTY.finishPlayer(st, i, st.t) end
    end
  end

  local function step(st, inputs, dt)
    st.t = st.t + dt
    local alive, last = 0, nil
    for i, p in ipairs(st.p) do
      p.flap = math.max(0, p.flap - dt * 4)
      if p.doneAt then haunt(st, i, p, inputs[i].press, dt) else fly(st, i, p, inputs[i].press, dt) end
      if not p.doneAt then alive, last = alive + 1, i end
    end
    if #st.p > 1 and alive == 1 then
      PARTY.emit(st, last, "win"); PARTY.finishPlayer(st, last, st.t + 1)
    end
  end

  --- Wie bei Flatterlola: faellt sie unter die Zielhoehe, flattert sie. Zielt je Baum neu und verschlaeft manchmal.
  local function bot(st, i, brain)
    local p = st.p[i]
    if p.doneAt or p.dizzy > 0 then brain.gap = nil return nil end        -- als Geist stoeren nur Menschen
    local g = nextGap(st, p.x)
    if brain.gap ~= g then
      brain.gap, brain.off = g, (brain.rng() - 0.5) * (1.35 - brain.skill) * 36
      brain.dozeTill = brain.rng() > 0.72 + brain.skill * 0.24 and st.t + 0.55 or 0
    end
    if brain.was or st.t < brain.dozeTill then return nil end
    return { a = p.y > g.y - BODY.mid + 3.5 + brain.off and p.vy > -10 }
  end

  local function draw(st, pen)
    local c, way = PARTY.colors(), scroll(st)
    local mine = {}
    for _, s in ipairs(st.live and G.localSlots() or {}) do mine[s] = true end
    F.sky(pen, c, way)
    for n = math.max(1, math.floor((way + pen.left - FIRST) / SPACING)), math.ceil((way + pen.right - FIRST) / SPACING) + 1 do
      local g = gapAt(st, n)
      F.post(pen, c, g.x - way, g.y, g.half)
    end
    for i, p in ipairs(st.p) do
      local slot = G.KIT.SLOT[(i - 1) % #G.KIT.SLOT + 1]
      if p.fx then
        for k = -2, 2 do pen.dot(p.fx + k * 1.8, p.fy - k * 0.9 + math.sin(st.t * 9) * 1.2, 2.2 - math.abs(k) * 0.4, c.white) end
      end
      if p.doneAt and p.lives <= 0 then
        pen.dot(GHOST_X, p.y, 8, c.white, 130); pen.round(GHOST_X - 8, p.y, 16, 9, 2, c.white, 130)
        pen.head(p.drv, GHOST_X, p.y, 11)
      elseif p.safe <= 0 or st.t % 0.2 < 0.13 then
        F.cat(pen, c, p, p.x, p.y, st.t, slot.fill, HEAD)
        if mine[i] then PARTY.tag(st, pen, i, p.x, p.y + 13) end          -- die anderen erkennt man an der Farbe
      end
    end
    for i, p in ipairs(st.p) do                            -- Name und Leben aller Spieler, zuletzt: verdeckt nie
      local slot, x = G.KIT.SLOT[(i - 1) % #G.KIT.SLOT + 1], 80 + (i - (#st.p + 1) / 2) * 25
      pen.round(x - 12, 1.5, 24, 11.5, 3, slot.fill, p.lives > 0 and 255 or 150)
      if st.tags then pen.text(x, 2.8, G.KIT.fit(PARTY.nameOf(i), 3.2, 21), 3.2, c.white, 0.5) end
      for l = 1, LIVES do pen.dot(x + (l - 2) * 5, st.tags and 9.6 or 7.2, 1.7, l <= p.lives and c.white or slot.dark) end
    end
    if st.t < HOVER then pen.title(80, 80, "Katze und Ballon: Beides darf nicht anstoßen!", 5, c.white, c.ink, 0.5) end
    local me = st.p[G.MP.localSlot()]
    if st.live and me and me.doneAt and me.lives <= 0 and not st.done then
      pen.title(80, 84, "Du spukst jetzt! Drück und puste Federn", 5, c.white, c.ink, 0.5)
    end
  end

  PARTY.addGame({ id = "wettflug", name = "Wettflattern", hint = "Flattern, bis nur noch einer fliegt!", shared = true, action = "Flattern",
                  sync = { st = {}, p = { { "x", 1 }, { "y", 1 }, { "lives" }, { "dizzy", 1 }, { "safe", 1 }, { "flap", 1 }, { "pop" }, { "fx", 1 }, { "fy", 1 } } },
                  new = new, step = step, bot = bot, draw = draw })
end
