-- Lola-Kart 3D · Pfotenparty: Rahmen fuer Minispiele
--
-- Ein Minispiel ist eine Tabelle:
--   id, name, hint          Kennung, Titel und ein Satz Anleitung
--   action                  Beschriftung des Knopfs auf dem Touchscreen, siehe touch.lua
--   buttons(st, i)          statt action: Beschriftung von vier Knoepfen { unten, links, oben, rechts }
--   move                    true = man bewegt eine Figur (Joystick oder Steuerkreuz)
--   warm                    Sekunden Probelauf vor einer gemeinsamen Runde (st.warm zaehlt herunter)
--   shared                  true = alle spielen in EINEM Bild, sonst hat jeder seinen eigenen Kasten
--   outro                   Sekunden vom Ende bis zur Tabelle, sonst 1,2; das Spiel zeichnet dann weiter (Jubel) und blendet aus
--   new(ctx)                legt den Zustand an; ctx = { seed, players = { { drv = .. }, .. }, joint }
--   step(st, inputs, dt)    ein fester Rechenschritt; inputs[i] = { a = gehalten, press = gerade gedrueckt, x, y }
--                           mit buttons dazu k = gehaltene und hit = gerade gedrueckte Knoepfe als Bits 1, 2, 4, 8
--   bot(st, i, brain)       liefert die Eingabe eines Computergegners; brain.skill = 0..1, brain.rng
--   draw(st, pen, i)        zeichnet das Bild von Spieler i
-- Der Zustand traegt st.done (alle fertig) und je Spieler st.p[i].doneAt (Sekunden, nil = noch dabei).
-- Meldungen fuer Ton und Vibration landen in st.events als { spieler, name }.
--
-- Gerechnet wird in festen Schritten und mit eigenem Zufall. Gleicher Startwert heisst deshalb auf jedem Geraet:
-- dieselben Hindernisse. Ueber WLAN muss so nur das Ergebnis laufen.
return function(G)
  local PARTY = G.PARTY
  local STEP = 1 / 60
  PARTY.GAMES, PARTY.GAME = {}, {}
  PARTY.GATE_LIMIT = 25           -- Sekunden, danach geht ein Tor von allein auf

  function PARTY.addGame(def)
    PARTY.GAMES[#PARTY.GAMES + 1] = def
    PARTY.GAME[def.id] = def
  end

  --- Eigener Zufall (Lehmer), auf allen Geraeten gleich. rng() = 0..1, rng(a, b) = ganze Zahl von a bis b.
  function PARTY.rng(seed)
    local s = math.floor(seed) % 2147483646 + 1
    return function(a, b)
      s = (s * 48271) % 2147483647
      local u = (s - 1) / 2147483646
      if a then return math.min(b, a + math.floor(u * (b - a + 1))) end
      return u
    end
  end

  local IDLE = { a = false, press = false, x = 0, y = 0 }

  --- Startet Minispiel `id`. opts = { seed, players = { { drv, bot = nil | 0..1 } }, joint, limit }
  function PARTY.startGame(id, opts)
    local def = assert(PARTY.GAME[id], "Minispiel fehlt: " .. tostring(id))
    local run = { def = def, players = opts.players, t = 0, acc = 0, limit = opts.limit, held = {}, press = {}, hit = {}, inputs = {}, brains = {} }
    run.st = def.new({ seed = opts.seed, players = opts.players, joint = opts.joint, limit = opts.limit, warm = opts.warm and def.warm, team = opts.team })
    run.st.teams = opts.teams
    run.st.events, run.st.live = {}, not opts.demo
    run.st.tags = opts.joint and run.st.live and PARTY.S ~= nil     -- Namen gibt es nur in einer Party, nicht beim Ueben
    for i, p in ipairs(opts.players) do
      if p.bot then run.brains[i] = { skill = p.bot, rng = PARTY.rng(opts.seed * 31 + i * 977) } end
    end
    return run
  end

  --- Ein Bild weiter. pads[i] = Eingabe von Spieler i ({ a, x, y }), Computergegner rechnen selbst.
  --- Kurze Tastendruecke gehen auch bei niedriger Bildrate nicht verloren.
  function PARTY.updateGame(run, pads, dt)
    local st, def = run.st, run.def
    if run.follow then PARTY.followGame(run, dt) return st.done end
    for i in ipairs(run.players) do
      local a = pads[i] and pads[i].a or false
      if pads[i] and pads[i].press or (a and not run.held[i]) then run.press[i] = true end
      if pads[i] and pads[i].hit then run.hit[i] = (run.hit[i] or 0) | pads[i].hit end
      run.held[i] = a
    end
    run.acc = math.min(run.acc + dt, 0.25)
    while run.acc >= STEP and not st.done do
      run.acc = run.acc - STEP
      run.t = run.t + STEP
      for i in ipairs(run.players) do
        local brain, pad = run.brains[i], pads[i]
        if brain then
          local want = def.bot(st, i, brain) or IDLE
          run.inputs[i] = { a = want.a or false, press = (want.a and not brain.was) or false, x = want.x or 0, y = want.y or 0, k = want.k or 0 }
          run.inputs[i].hit = run.inputs[i].k & ~(brain.wasK or 0)
          brain.was, brain.wasK = want.a or false, want.k or 0
        else
          run.inputs[i] = { a = run.held[i], press = run.press[i] or false, x = pad and pad.x or 0, y = pad and pad.y or 0, k = pad and pad.k or 0, hit = run.hit[i] or 0, mark = pad and pad.mark }
          run.press[i], run.hit[i] = nil, nil
        end
      end
      def.step(st, run.inputs, STEP)
      if run.limit and run.t >= run.limit then PARTY.timeUp(run) end
    end
    return st.done
  end

  --- Platz i wechselt zwischen Mensch (skill = nil) und Computergegner.
  function PARTY.setBot(run, i, skill)
    run.players[i].bot = skill
    run.brains[i] = skill and { skill = skill, rng = PARTY.rng(i * 977 + math.floor(run.t * 60)) } or nil
  end

  -- ===== Spielstand uebers WLAN =====
  -- Freiwillig: sync.pack(st) vor dem Packen, sync.unpack(st) nach dem Auspacken, sync.follow(st, dt) zwischen zwei Paketen.
  -- def.sync = { st = { felder }, p = { felder } }, je Feld { name, nachkommastellen }. Reihenfolge = Paketaufbau.

  local ALWAYS = { { "doneAt", 1 } }
  local function packRow(t, fields, out)
    for _, list in ipairs({ fields, ALWAYS }) do
      for _, fd in ipairs(list) do
        local v = t[fd[1]]
        if v == 0 then v = "0" elseif type(v) == "number" then v = string.format("%." .. (fd[2] or 0) .. "f", v) elseif type(v) == "boolean" then v = v and "T" or "F" end
        out[#out + 1] = v or ""
      end
    end
    return table.concat(out, ",")
  end

  function PARTY.packGame(run)
    if run.def.sync.pack then run.def.sync.pack(run.st) end
    local rows = { packRow(run.st, run.def.sync.st, { string.format("%.2f", run.st.t), run.st.done and 1 or 0 }) }
    for i, p in ipairs(run.st.p) do rows[i + 1] = packRow(p, run.def.sync.p, {}) end
    return table.concat(rows, ";")
  end

  local function unpackRow(t, fields, vals, at)
    for _, list in ipairs({ fields, ALWAYS }) do
      for _, fd in ipairs(list) do
        local v = vals[at]
        at = at + 1
        if v == "T" then v = true elseif v == "F" then v = false elseif v == "" then v = nil else v = tonumber(v) or v end
        if (fd[1] == "x" or fd[1] == "y") and v and t[fd[1]] and math.abs(v - t[fd[1]]) < 14 then
          t["to_" .. fd[1]] = v                     -- kleine Wege gleiten, grosse springen
        else t[fd[1]], t["to_" .. fd[1]] = v, nil end
      end
    end
  end

  function PARTY.unpackGame(run, str)
    local rows, st = G.MP.split(str, ";"), run.st
    local head = G.MP.split(rows[1], ",")
    st.t, st.done = tonumber(head[1]) or st.t, head[2] == "1"
    run.t = st.t
    unpackRow(st, run.def.sync.st, head, 3)
    for i, p in ipairs(st.p) do
      if rows[i + 1] then
        local lives, hits, swing = p.lives, p.passed or p.hits, p.swing
        unpackRow(p, run.def.sync.p, G.MP.split(rows[i + 1], ","), 1)
        if lives and p.lives < lives then PARTY.emit(st, i, "fall")
        elseif hits and (p.passed or p.hits) > hits then PARTY.emit(st, i, "ok")
        elseif swing and p.swing > swing + 0.3 then PARTY.emit(st, i, "flap") end
      end
    end
    if run.def.sync.unpack then run.def.sync.unpack(st) end
  end

  --- Zwischen zwei Paketen: Zeit laeuft weiter, Figuren gleiten zum gemeldeten Ort.
  function PARTY.followGame(run, dt)
    local k = math.min(1, dt * 20)
    run.t, run.st.t = run.t + dt, run.st.t + dt
    for _, p in ipairs(run.st.p) do
      if p.to_x then p.x = p.x + (p.to_x - p.x) * k end
      if p.to_y then p.y = p.y + (p.to_y - p.y) * k end
      if p.moving then p.walk = p.walk + dt * 14 end
    end
    if run.def.sync.follow then run.def.sync.follow(run.st, dt) end
  end

  --- Zeit abgelaufen: Wer noch spielt, ist jetzt mit der Hoechstzeit fertig.
  function PARTY.timeUp(run)
    for _, p in ipairs(run.st.p) do
      if not p.doneAt then p.doneAt, p.timedOut = run.limit, true end
    end
    run.st.done = true
  end

  --- Merkt einen Spieler als fertig und das Spiel als beendet, sobald alle fertig sind.
  function PARTY.finishPlayer(st, i, t)
    st.p[i].doneAt = st.p[i].doneAt or t
    for _, p in ipairs(st.p) do if not p.doneAt then return end end
    st.done = true
  end

  function PARTY.emit(st, i, name) st.events[#st.events + 1] = { i, name } end

  --- Rangfolge als Liste von Spielernummern. Torspiele: kuerzeste Zeit zuerst. Ausscheidungsspiele: wer am
  --- laengsten durchhielt, zuerst.
  function PARTY.ranking(run)
    local order, lastWins = {}, run.st.lastWins
    for i in ipairs(run.players) do order[i] = i end
    table.sort(order, function(a, b)
      local ta, tb = run.st.p[a].doneAt or math.huge, run.st.p[b].doneAt or math.huge
      if ta == tb then return a < b end
      if lastWins then return ta > tb end
      return ta < tb
    end)
    return order
  end

  --- Teilt eine Flaeche in Kaesten fuer n Bilder: 1, 2 nebeneinander, 2x2, 3x2, 3x3.
  function PARTY.boxes(n, x, y, w, h, gap)
    local cols = (n == 1) and 1 or ((n <= 4) and 2 or 3)
    local rows = math.ceil(n / cols)
    local cw, ch, out = (w - gap * (cols - 1)) / cols, (h - gap * (rows - 1)) / rows, {}
    for i = 1, n do
      local c, r = (i - 1) % cols, (i - 1) // cols
      out[i] = { x = x + c * (cw + gap), y = y + r * (ch + gap), w = cw, h = ch }
    end
    return out
  end
end
