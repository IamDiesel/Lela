-- Lola-Kart 3D · Pfotenparty: Stechen mit dem Leckerli, gemeinsam fuer alle Minispiele (Bild: duel_view.lua)
--
-- Unter der Servierglocke kommen nacheinander Dinge zum Vorschein, die Katzen nicht moegen. Erst das Leckerli ist richtig.
-- Wer vorher drueckt, ist raus; bleibt nur einer uebrig, hat er gewonnen. Beim Leckerli gewinnt der Schnellste.
-- Haben alle beim gleichen Ding falsch gedrueckt oder greift beim Leckerli niemand zu, wird wiederholt.
--
-- So benutzt es ein Minispiel (Beispiel: game_strand.lua):
--   DUEL.start(st, { 1, 3 })              Gleichstand zwischen Platz 1 und 3, st.rng muss es geben
--   local w = DUEL.step(st, inputs, dt)   je Rechenschritt statt des Spiels; liefert am Ende den Sieger
--   DUEL.bot(st, i, brain)                Eingabe der Computergegner, solange das Stechen laeuft
--   DUEL.draw(st, pen, now)               ganzes Bild, def.buttons dann { "Schnapp!" }
--   WLAN: DUEL.ST und DUEL.P an die Felder von def.sync anhaengen, in sync.follow DUEL.follow(st, dt) und in sync.unpack
--   DUEL.unpack(st) aufrufen.
-- Spiele mit nur einem Knopf (ohne def.buttons) geben DUEL.step und DUEL.bot als letztes `true` mit.
--
-- Zustand: st.dn laufende Nummer, st.dk was zu sehen ist (0 = Glocke zu, -1 = Ansage), st.dm Sekunden seitdem, st.dw Sieger.
-- Fairness im WLAN: Jedes Geraet meldet mit dem Druck, welche Nummer es gerade zeigte und wie lange schon (DUEL.mark).
return function(G)
  local PARTY = G.PARTY
  local DUEL = {}
  PARTY.DUEL = DUEL

  DUEL.THINGS = {                                       -- ok = mag jede Katze
    { id = "gurke", name = "Gurke" }, { id = "zitrone", name = "Zitrone" }, { id = "spray", name = "Sprühflasche" },
    { id = "sauger", name = "Staubsauger" }, { id = "wanne", name = "Badewanne" }, { id = "hund", name = "Hund" },
    { id = "fisch", name = "Fisch", ok = true }, { id = "napf", name = "Futternapf", ok = true }, { id = "stange", name = "Leckerli-Stange", ok = true },
  }
  local THINGS = DUEL.THINGS
  local BAD, GOOD = {}, {}
  for k, t in ipairs(THINGS) do local l = t.ok and GOOD or BAD; l[#l + 1] = k end
  local INTRO, TREAT, CATCH = 1.6, 2.5, 0.25            -- Ansage; so lange liegt das Leckerli da; so lange duerfen Druecke noch eintreffen
  DUEL.CHEER = 1.7                                      -- der Sieger greift zu

  DUEL.ST = { { "dn" }, { "dk" }, { "dm", 2 }, { "dw" } }
  DUEL.P = { { "duel" }, { "out" }, { "ms" } }

  function DUEL.ok(k) return k and k > 0 and THINGS[k].ok or false end

  local function show(st, k, sec)
    st.dn, st.dk, st.dm, st.dlen = st.dn + 1, k, 0, sec
    st.dlog[st.dn] = k
    if k > 0 then PARTY.emit(st, 1, "flap") end         -- bei allen Dingen derselbe Ton
  end

  --- Neue Runde: 2 bis 5 falsche Dinge, dann ein Leckerli, dazwischen ist die Glocke zu
  local function round(st)
    local rng, plan, last = st.rng, {}, nil
    for _ = 1, rng(2, 5) do
      local k = BAD[rng(1, #BAD)]
      while k == last do k = BAD[rng(1, #BAD)] end
      last = k
      plan[#plan + 1] = { k, 0.75 + rng() * 0.65 }
    end
    plan[#plan + 1] = { GOOD[rng(1, #GOOD)], TREAT }
    st.dplan, st.dat, st.dend = plan, 1, nil
    for _, p in ipairs(st.p) do p.ms = nil end
    show(st, -1, INTRO)
  end

  function DUEL.start(st, slots)
    st.dn, st.dlog, st.dw, st.dclock = st.dn or 0, {}, nil, 0
    for _, p in ipairs(st.p) do p.duel, p.out, p.outAt, p.ms = nil, nil, nil, nil end
    for _, i in ipairs(slots) do st.p[i].duel = true end
    for _ = 1, 3 do st.rng() end                        -- bei kleinen Startwerten sind die ersten Zahlen immer klein
    round(st)
  end

  local function advance(st)
    if st.dk == 0 or st.dk == -1 and st.dat == 1 then
      if st.dk == -1 then return show(st, 0, 0.3 + st.rng() * 0.3) end
      local e = st.dplan[st.dat]
      st.dat = st.dat + 1
      return show(st, e[1], e[2])
    elseif DUEL.ok(st.dk) then return round(st) end     -- niemand hat zugegriffen
    show(st, 0, 0.3 + st.rng() * 0.5)
  end

  --- Was hat Spieler i beim Druecken gesehen? Liefert Ding und Millisekunden
  local function sawWhat(st, input)
    local n = input.mark and input.mark // 10000
    if n and st.dlog[n] then return st.dlog[n], input.mark % 10000, n end
    return st.dk, st.dm * 1000, st.dn
  end

  local function win(st, i)
    st.dw, st.dm = i, 0
    PARTY.emit(st, i, "ok")
  end

  --- Wer beim Leckerli am schnellsten war; im selben Bild gedrueckt = die Gleichschnellen stechen weiter
  local function photo(st)
    local best, list
    for i, p in ipairs(st.p) do
      if p.duel and not p.out and p.ms then
        local v = math.floor(p.ms * 60 / 1000 + 0.5)
        if not best or v < best then best, list = v, { i } elseif v == best then list[#list + 1] = i end
      end
    end
    if #list == 1 then return win(st, list[1]) end
    for i, p in ipairs(st.p) do
      local on = false
      for _, q in ipairs(list) do on = on or q == i end
      if p.duel and not on and not p.out then p.out, p.outAt = true, 0 end
    end
    round(st)
  end

  function DUEL.step(st, inputs, dt, single)
    st.dm, st.dclock = st.dm + dt, st.dclock + dt
    if st.dw then return st.dm >= DUEL.CHEER and st.dw or nil end
    local left, one = 0, nil
    for i, p in ipairs(st.p) do
      if p.duel and not p.out then
        local input = inputs[i]
        if not p.ms and (single and input.press or not single and (input.hit or 0) & 1 ~= 0) then
          local k, ms, n = sawWhat(st, input)
          if DUEL.ok(k) then
            p.ms, st.dend = math.floor(ms + 0.5), st.dend or st.dclock + CATCH
          elseif k >= 0 then
            p.out, p.outAt = true, n - (k == 0 and 1 or 0)      -- in der Pause gedrueckt zaehlt zum Ding davor
            PARTY.emit(st, i, "fall")
          end
        end
        if not p.out then left, one = left + 1, i end
      end
    end
    if st.dend then                                     -- Zielfoto: gleich steht fest, wer am schnellsten war
      if st.dclock >= st.dend then photo(st) end
      return
    end
    if left == 0 then                                   -- alle beim gleichen Ding danebengegriffen: wiederholen
      local last = 0
      for _, p in ipairs(st.p) do if p.outAt then last = math.max(last, p.outAt) end end
      for _, p in ipairs(st.p) do if p.outAt == last then p.out, p.outAt = nil, nil end end
      return round(st)
    end
    -- Der Letzte gewinnt, sobald das naechste Ding kaeme: Bis dahin kann er beim gleichen Ding noch danebengreifen
    if left == 1 and (DUEL.ok(st.dk) or st.dk == 0 and st.dm >= st.dlen) then win(st, one) return end
    if st.dm >= st.dlen then advance(st) end
  end

  --- Computergegner: faellt selten auf etwas Falsches herein, beim Leckerli je nach Koennen schnell
  local OUT = {}
  function DUEL.bot(st, i, brain, single)
    local p = st.p[i]
    if not p.duel or p.out or st.dw then return nil end
    if brain.dn ~= st.dn then
      brain.dn, brain.dt = st.dn, nil
      if DUEL.ok(st.dk) then brain.dt = 0.50 - brain.skill * 0.18 + brain.rng() * 0.32
      elseif st.dk > 0 and brain.rng() < 0.07 - brain.skill * 0.05 then brain.dt = 0.25 + brain.rng() * 0.3 end
    end
    local now = brain.dt ~= nil and st.dm >= brain.dt
    OUT.x, OUT.y, OUT.k, OUT.a = 0, 0, now and 1 or 0, single and now or false
    return OUT
  end

  -- ===== WLAN =====

  function DUEL.follow(st, dt) if st.dm then st.dm = st.dm + dt end end
  local heard = setmetatable({}, { __mode = "k" })
  function DUEL.unpack(st)
    local h = heard[st] or { out = {} }
    heard[st] = h
    if st.dn ~= h.dn then h.dn = st.dn; if st.dk and st.dk > 0 then PARTY.emit(st, 1, "flap") end end
    for i, p in ipairs(st.p) do
      if p.out and not h.out[i] then PARTY.emit(st, i, "fall") end
      h.out[i] = p.out
    end
  end

  local shown, since = nil, 0
  --- Beim Zeichnen: Ab jetzt ist Nummer n auf diesem Geraet zu sehen.
  function DUEL.seen(st, now)
    if st.dn ~= shown then shown, since = st.dn, now end
    DUEL.at = now
  end
  --- Fuer das Tastenpaket: Nummer und Millisekunden in einer Zahl, nil ausserhalb eines Stechens
  function DUEL.mark(now)
    if not shown or not DUEL.at or now - DUEL.at > 0.5 then return nil end
    return shown * 10000 + math.min(9999, math.floor((now - since) * 1000))
  end
end
