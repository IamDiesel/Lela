-- Lola-Kart 3D · Pfotenparty: Flatterlola
-- Mit jedem Druck flattert die Katze am Luftballon nach oben. Durch sieben Luecken zwischen den Kratzbaeumen, dann
-- ist das Tor offen. Es zaehlt genau das, was man sieht: Katze UND Ballon duerfen nichts beruehren. Wer anstoesst, bleibt kurz benommen haengen und schwebt danach vor derselben Luecke weiter.
return function(G)
  local PARTY = G.PARTY
  local POSTS, SPACING, SPEED = 7, 50, 39          -- Zahl der Luecken, Abstand, Flugtempo (Punkte je Sekunde)
  local GRAV, FLAP, LOLA_X = 150, -53, 38
  local LIP_W, LIP_H, TRUNK_W, GROUND = 9.5, 5, 5, 92      -- Plueschplattform und Stamm (halbe Breite), Boden
  local SIZE = 15                                  -- Kopfgroesse der Katze
  local DIZZY = 0.6
  local HOVER = 2.5                                -- so lange schwebt sie am Anfang, bis zum ersten Druck
  local HOVER_AGAIN = 1.2                          -- dasselbe nach einem Rempler, etwas kuerzer
  local FALL_MAX = 64                              -- der Ballon bremst: schneller sinkt sie nie
  local WIDER, WIDER_MAX = 3, 12                   -- nach jedem Rempler geht dieselbe Luecke weiter auf

  -- ===== Katze am Ballon: Masse und Beruehrung; auch fuer game_wettflug.lua =====

  --- Zwei Kreise, abhaengig von der Kopfgroesse: Kopf auf (x, y), Ballon darueber. mid = Mitte der ganzen Figur
  local function shape(size) return { head = size * 0.42, ball = size * 0.36, up = size * 0.95, mid = -size * 0.445 } end

  local function near(x, y, r, x1, y1, x2, y2)
    local dx, dy = x - math.max(x1, math.min(x2, x)), y - math.max(y1, math.min(y2, y))
    return dx * dx + dy * dy < r * r
  end

  --- Beruehrt der Kreis den Kratzbaum bei gx mit der Luecke gy +- half?
  local function onPost(x, y, r, gx, gy, half)
    local up, low = gy - half, gy + half
    return near(x, y, r, gx - LIP_W, up - LIP_H, gx + LIP_W, up) or near(x, y, r, gx - LIP_W, low, gx + LIP_W, low + LIP_H)
        or near(x, y, r, gx - TRUNK_W, -99, gx + TRUNK_W, up) or near(x, y, r, gx - TRUNK_W, low, gx + TRUNK_W, GROUND)
  end

  --- Was stoesst an? "head" (Katze, auch am Boden), "ball" (Ballon) oder nil
  local function touching(x, y, size, gx, gy, half)
    local s = shape(size)
    if y > GROUND - s.head then return "head" end
    if not gx then return nil end
    if onPost(x, y, s.head, gx, gy, half) then return "head" end
    return onPost(x, y - s.up, s.ball, gx, gy, half) and "ball" or nil
  end

  local BODY = shape(SIZE)

  -- ===== Regeln =====

  local function gapOf(st, n) return st.gaps[n] end

  --- Halbe Hoehe der Luecke g fuer Spieler p: die naechste waechst mit seinen Remplern davor.
  local function halfOf(p, n, g)
    if n ~= p.passed + 1 then return g.half end
    return g.half + math.min(WIDER_MAX, (p.miss or 0) * WIDER)
  end

  local function new(ctx)
    local rng, st = PARTY.rng(ctx.seed), { t = 0, gaps = {}, p = {} }
    local y = 46
    for n = 1, POSTS do
      y = math.max(32, math.min(60, y + rng(-17, 17)))
      st.gaps[n] = { x = 90 + (n - 1) * SPACING, y = y, half = 30 - n * 0.7 }     -- wird nach hinten etwas enger
    end
    for i, pl in ipairs(ctx.players) do st.p[i] = { drv = pl.drv, x = 0, y = 46, vy = 0, passed = 0, dizzy = 0, flap = 0, miss = 0, hover = 0, pop = 0 } end
    return st
  end

  local function hits(st, p)
    local g = gapOf(st, p.passed + 1)
    return touching(p.x + LOLA_X, p.y, SIZE, g and g.x, g and g.y, g and halfOf(p, p.passed + 1, g))
  end

  local function step(st, inputs, dt)
    st.t = st.t + dt
    for i, p in ipairs(st.p) do
      p.flap = math.max(0, p.flap - dt * 4)
      if p.doneAt then
        p.y = p.y + (40 - p.y) * dt * 3
      elseif p.passed == 0 and p.x == 0 and st.t < HOVER and not inputs[i].press then
        p.y = 46 + math.sin(st.t * 5) * 2
      elseif p.dizzy > 0 then
        p.dizzy = p.dizzy - dt
        if p.dizzy <= 0 then p.vy, p.hover = 0, HOVER_AGAIN end
      elseif p.hover > 0 and not inputs[i].press then
        p.hover = p.hover - dt
      else
        p.hover = 0
        if inputs[i].press then p.vy, p.flap = FLAP, 1; PARTY.emit(st, i, "flap") end
        p.vy = math.min(FALL_MAX, p.vy + GRAV * dt)
        p.y = math.max(BODY.up + BODY.ball, p.y + p.vy * dt)
        p.x = p.x + SPEED * dt
        local bump = hits(st, p)
        if bump then
          -- zurueck vor die Luecke, auf ihre Hoehe: ein Fehler kostet Zeit, sperrt aber niemanden aus
          local g = gapOf(st, p.passed + 1)
          p.dizzy, p.vy, p.miss, p.pop = DIZZY, 0, p.miss + 1, bump == "ball" and 1 or 0
          p.x = math.max(0, math.min(p.x, g and (g.x - LOLA_X - 26) or p.x))
          p.y = (g and g.y or 46) - BODY.mid
          PARTY.emit(st, i, "oops")
        else
          local g = gapOf(st, p.passed + 1)
          if g and p.x + LOLA_X > g.x + LIP_W + BODY.head then
            p.passed, p.miss = p.passed + 1, 0
            PARTY.emit(st, i, "ok")
            if p.passed == POSTS then PARTY.emit(st, i, "win"); PARTY.finishPlayer(st, i, st.t) end
          end
        end
      end
    end
  end

  --- Flattert, sobald die Katze unter die Zielhoehe sinkt; Schwache zielen ungenauer.
  local function bot(st, i, brain)
    local p = st.p[i]
    local g = gapOf(st, p.passed + 1)
    if not g or p.dizzy > 0 then brain.aimFor = nil return nil end        -- nach einem Rempler neu zielen
    if brain.aimFor ~= p.passed then
      brain.aimFor, brain.off = p.passed, (brain.rng() - 0.5) * (1.35 - brain.skill) * 26
      brain.dozeTill = brain.rng() > 0.78 + brain.skill * 0.2 and st.t + 0.55 or 0        -- getraeumt
    end
    if brain.was or st.t < brain.dozeTill then return { a = false } end
    return { a = p.y > g.y - BODY.mid + 3.5 + brain.off and p.vy > -10 }
  end

  -- ===== Zeichnen; auch fuer game_wettflug.lua =====

  local function sky(pen, c, way)
    pen.round(pen.left, pen.top, pen.right - pen.left, pen.bottom - pen.top, 0, c.sky)
    for n = 0, 3 do
      local x = (n * 62 - way * 0.35) % 248 - 40
      pen.round(x, 14 + (n % 2) * 16, 34, 8, 4, c.cloud); pen.round(x + 8, 9 + (n % 2) * 16, 18, 10, 5, c.cloud)
    end
    pen.round(pen.left, GROUND, pen.right - pen.left, pen.bottom - GROUND, 0, c.green)
  end

  --- Kratzbaum oben und unten mit Plueschplattformen an der Luecke
  local function post(pen, c, x, y, half)
    if x < pen.left - 14 or x > pen.right + 14 then return end
    local up, low = y - half, math.min(GROUND, y + half)
    for _, seg in ipairs({ { pen.top, up }, { low, GROUND } }) do
      pen.round(x - 5, seg[1], 10, seg[2] - seg[1], 0, c.rope)
      for sy = seg[1] + 3, seg[2] - 3, 6 do pen.round(x - 5, sy, 10, 1.6, 0, c.ropeDk) end
    end
    for _, sy in ipairs({ up - 5, low }) do
      pen.round(x - LIP_W, sy, LIP_W * 2, LIP_H, 2.5, c.plushDk); pen.round(x - LIP_W, sy, LIP_W * 2, 3.6, 1.8, c.plush)
    end
  end

  --- Katze am Luftballon. Der helle Rand umfasst genau das, was anstossen kann; nach einem Rempler blinkt rot, was es
  --- war, und ein getroffener Ballon ist geplatzt. size = Kopfgroesse
  local function cat(pen, c, p, x, y, t, balloon, size)
    size = size or SIZE
    local s, dizzy = shape(size), p.dizzy > 0
    local popped = dizzy and p.pop == 1
    if dizzy then x = x + math.sin(t * 40) * 1.5 end
    local by = y - s.up
    local rim = dizzy and t % 0.2 < 0.12 and c.red or c.white
    if popped then
      for n = 0, 7 do
        local a = n * 0.785 + 0.3
        pen.line(x + math.cos(a) * s.ball * 0.7, by + math.sin(a) * s.ball * 0.7, x + math.cos(a) * s.ball * 1.7, by + math.sin(a) * s.ball * 1.7, 1.1, n % 2 == 0 and balloon or rim)
      end
      pen.dot(x, y, s.head + 1, c.white, 200)
    else
      pen.dot(x, by, s.ball + 1, c.white, 230); pen.dot(x, y, s.head + 1, rim, 230)
      pen.round(x - 1.6, by, 3.2, s.up, 0, c.white, 230)
      pen.dot(x, by, s.ball - 0.2 + p.flap * 0.4, balloon); pen.dot(x - s.ball * 0.35, by - s.ball * 0.35, s.ball * 0.25, c.white, 190)
      pen.line(x, by + s.ball, x, y - s.head * 0.8, 0.8, c.ink)
    end
    pen.head(p.drv, x, y, size)
    if dizzy then
      for n = 0, 2 do pen.dot(x + math.cos(t * 8 + n * 2.1) * 9, y - 7 + math.sin(t * 8 + n * 2.1) * 2.5, 1.4, c.yellow) end
    end
  end

  PARTY.FLATTER = { sky = sky, post = post, cat = cat, shape = shape, touching = touching, LIP_W = LIP_W, GROUND = GROUND }

  local function draw(st, pen, i)
    local c, p = PARTY.colors(), st.p[i]
    sky(pen, c, p.x)
    for n, g in ipairs(st.gaps) do post(pen, c, g.x - p.x, g.y, halfOf(p, n, g)) end
    cat(pen, c, p, LOLA_X, p.y, st.t, c.pink)
    if p.passed == 0 and p.x == 0 then pen.title(80, 80, "Katze und Ballon: Beides darf nicht anstoßen!", 5, c.white, c.ink, 0.5) end
    for n = 1, POSTS do pen.dot(80 + (n - (POSTS + 1) / 2) * 8, 6, 2.6, n <= p.passed and c.yellow or c.white, n <= p.passed and 255 or 130) end
  end

  PARTY.addGame({ id = "flatter", name = "Flatterlola", hint = "Drücken zum Flattern, durch sieben Lücken!", gate = true, action = "Flattern",
                  sync = { st = {}, p = { { "x", 1 }, { "y", 1 }, { "passed" }, { "dizzy", 1 }, { "flap", 1 }, { "miss" }, { "pop" } } },
                  new = new, step = step, bot = bot, draw = draw })
end
