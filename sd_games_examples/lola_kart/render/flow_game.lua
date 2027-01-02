-- Lola-Kart 3D · Raum, Bildschirm "Spiel": Der Gastgeber stellt ein, darunter laeuft schon die Erklaerung
--
-- Beim Gastgeber steht oben je Einstellung eine Zeile: links/rechts aendert, A geht zur naechsten, am Ende "Los geht's!".
-- Die Erklaerung zeigt, wovon die angewaehlte Zeile handelt, und blaettert sonst von selbst. Alle anderen blaettern mit
-- links/rechts selbst. Auf ihren eigenen Geraeten steht nur die Erklaerung, gross.
-- Im Raum zum Ueben (PARTY.tryRoom) gibt es nur die Spielwahl: Das Thema der Erklaerung ist dann das gewaehlte Minispiel.
-- Unterbildschirme (Streckenbilder, weitere Einstellungen) liegen darueber, bis sie zugehen: sub = { update, draw }.
return function(G)
  local KIT, MP, FLOW, PICK = G.KIT, G.MP, G.FLOW, G.PICK
  local PAGE = {}
  local focus, sub, subDown = 1, nil, false
  local topic, turnAt = nil, 0                         -- Thema der Erklaerung und wann sie weiterblaettert
  local TURN, HOLD = 9, 16                             -- s je Seite; nach eigenem Blaettern laenger

  local function host() return { changed = MP.sendLobbyState } end
  local function party() return MP.partyRoom end
  local function trying() return MP.partyRoom and G.PARTY.tryRoom end
  local function isGp() return not party() and G.gameMode == "gp" end

  -- ===== Computergegner =====

  local function free() return 6 - MP.humanCount() end
  local function cycleBots(dir)
    local most, least = free(), free() == 5 and 1 or 0      -- ganz allein faehrt niemand
    if most == 0 then sfx.play("spin") return end
    MP.setBots((MP.bots() - least + dir) % (most - least + 1) + least)
  end
  local function botsLabel()
    local n, most = MP.bots(), free()
    if most == 0 then return "Alle sechs besetzt" end
    if n == 0 then return "Leer lassen" end
    return n == most and "Alle auffüllen (" .. n .. ")" or n .. " Computer"
  end

  -- ===== Einstellungen =====

  -- Minispiele auf einen Griff: Tore je Rennen, mit Eroeffnungs- und Pausenspielen oder ohne
  local MINI = { { 0, 0, "Keine" }, { 1, 1, "Normal" }, { 3, 1, "Viele" } }
  local RACES = { [2] = "2, kurze Runde", [3] = "3, normal", [5] = "5, langer Abend" }

  local function miniNow()
    local c = G.PARTY.cfg
    for i, m in ipairs(MINI) do if c.gates == m[1] and c.opening == m[2] and c.breaks == m[2] then return i end end
  end
  local function setMini(i)
    G.PARTY.set("gates", MINI[i][1]); G.PARTY.set("opening", MINI[i][2]); G.PARTY.set("breaks", MINI[i][2])
  end
  local function trackSets()
    local c, n = G.PARTY.cfg.tracks, #G.PARTY.allowedTracks()
    return c == 1 and "Alle in 3D" or n == #G.TRACKS and "Alle " .. n or "Eigene Auswahl (" .. n .. ")"
  end

  local function setRace(key, value, kv) G[key] = value; game.save_kv(kv, value) end
  local function pickRow(id, label, hint)
    return { label = label, hint = hint, value = function() return PICK.valueOf(id) end, turn = function(d) PICK.cycle(id, d, host()) end }
  end
  local ROWS = {
    races = { label = "Rennen", topic = "ablauf", hint = "So viele Rennen hat die Party", value = function() return RACES[G.PARTY.cfg.races] end,
      turn = function(d)
        local list, at = { 2, 3, 5 }, 1
        for i, n in ipairs(list) do if n == G.PARTY.cfg.races then at = i end end
        G.PARTY.set("races", list[(at - 1 + d) % 3 + 1])
      end },
    mini = { label = "Minispiele", topic = "kampf", hint = "Kleine Spiele auf der Strecke und in den Pausen",
      value = function() local i = miniNow() return i and MINI[i][3] or "Eigene Mischung" end,
      turn = function(d) setMini(((miniNow() or 2) - 1 + d) % #MINI + 1) end },
    tracks = { label = "Strecken", topic = "strecken", hint = "A zeigt alle Bilder. Vor jedem Rennen wählt der letzte Sieger",
      value = trackSets, turn = function(d) G.PARTY.set("tracks", (G.PARTY.cfg.tracks - 1 + d) % 3 + 1) end, open = function() PAGE.openTracks() end },
    try = { label = "Minispiel", hint = "Links oder rechts sucht ein anderes Spiel aus", value = function() return PAGE.tryName() end,
      turn = function(d) PAGE.turnTry(d) end },
    bots = { label = "Freie Plätze", topic = "rennen", hint = "Leer lassen oder mit Computergegnern auffüllen", value = botsLabel, turn = cycleBots },
    mode = { label = "Modus", hint = "Ein Rennen oder ein ganzer Cup", value = function() return isGp() and "Grand Prix" or "Einzelrennen" end,
      turn = function() G.gameMode = isGp() and "single" or "gp"; game.save_kv("mode", isGp() and 1 or 2) end },
    track = { label = "Strecke", topic = "strecke", hint = "A zeigt alle Bilder", value = function() return KIT.de(G.TRACKS[G.trackIdx].name) end,
      turn = function(d) setRace("trackIdx", (G.trackIdx - 1 + d) % #G.TRACKS + 1, "track") end, open = function() PAGE.openTracks() end },
    cup = { label = "Cup", topic = "cup", hint = "A zeigt alle Cups", value = function() return KIT.de(G.getGpCup(G.selGpCup).name) end,
      turn = function(d) setRace("selGpCup", (PICK.current() - 1 + d) % #G.GP_CUPS + 1, "gpcup") end, open = function() PAGE.openTracks() end },
    tier = pickRow(PICK.TIER, "Tempo", "Wie schnell die Karts fahren"),
    laps = pickRow(PICK.LAPS, "Runden", "Automatisch passt zur Strecke"),
    ai = pickRow(PICK.AI, "Computer", "Wie gut die Computergegner fahren"),
    time = { label = "Tageszeit", hint = "Gilt für die Strecken draußen", value = function() return G.WEATHER.timeLabel() end, turn = function(d) PICK.cycle(PICK.TIME, d, host()) end },
    sky = { label = "Wetter", hint = "Gilt für die Strecken draußen", value = function() return G.WEATHER.skyLabel() end, turn = function(d) PICK.cycle(PICK.SKY, d, host()) end },
  }

  --- Zeilen dieses Raums, erst die linke Spalte von oben nach unten, dann die rechte
  local function rows()
    if trying() then return { "try", "bots" } end
    local out = party() and { "races", "mini", "tracks", "bots" } or { "mode", isGp() and "cup" or "track", "tier", "laps", "bots", "ai" }
    if G.ATMO.available() then out[#out + 1] = "time"; out[#out + 1] = "sky" end
    return out
  end
  local function rowRect(i, n)
    local half = math.ceil(n / 2)
    return { x = 12 + (i > half and 312 or 0), y = 34 + ((i - 1) % half) * 26, w = 304, h = 23, labelW = 82 }
  end

  -- ===== Erklaerung =====

  local TEXT = {
    ablauf = { "So läuft die Party", "Rennen und Minispiele wechseln sich ab. Überall gibt es Leckerlis als Punkte.", "Wer ein Spiel gewinnt, sucht die nächste Strecke und eine verrückte Regel aus.", "Im Finale zählen die Leckerlis doppelt." },
    rennen = { "Im Rennen", "Lenken und ein Knopf reichen. In der Kurve halten: driften. Loslassen: Turbo.", "Kisten geben dir Quatsch zum Werfen.", "Nah hinter einem anderen Kart bekommst du Windschatten." },
    cup = { "So läuft der Grand Prix", "Auf jeder Strecke gibt es Punkte. Am Ende gewinnt, wer die meisten hat." },
    strecken = { "Diese Strecken sind dabei", "Vor jedem Rennen wählt der letzte Sieger eine davon aus." },
  }
  -- Minispiele am Tor spielt jeder fuer sich, die uebrigen alle gemeinsam in der Pause
  local GATE, BREAK = { "flatter", "dose", "kater", "mathe" }, { "huetchen", "kampf", "strand", "lava", "tisch", "wettflug", "matte" }
  local JOINT = {}
  for _, id in ipairs(BREAK) do JOINT[id] = true end

  local function topics()
    local out = {}
    if trying() then
      for _, list in ipairs({ BREAK, GATE }) do for _, id in ipairs(list) do out[#out + 1] = id end end
      return out
    end
    if not party() then return { isGp() and "cup" or "strecke", "rennen" } end
    local cfg, isHost = G.PARTY.cfg, MP.role == "host"
    out = { "ablauf", "rennen" }
    -- Mitspieler kennen die Einstellungen nicht und sehen deshalb alle Spiele
    if not isHost or cfg.breaks == 1 or cfg.opening == 1 then for _, id in ipairs(BREAK) do out[#out + 1] = id end end
    if not isHost or cfg.gates > 0 then for _, id in ipairs(GATE) do out[#out + 1] = id end end
    if isHost then out[#out + 1] = "strecken" end
    return out
  end

  local function setTopic(id, sec)
    local list = topics()
    topic = list[1]
    for _, t in ipairs(list) do if t == id then topic = id end end
    turnAt = game.time() + sec
  end
  local function turnTopic(dir, sec)
    local list, at = topics(), 1
    for i, t in ipairs(list) do if t == topic then at = i end end
    setTopic(list[(at - 1 + dir) % #list + 1], sec)
  end

  local function gameId() return topic == "matte" and "kater" or topic end
  local function gameName() return topic == "matte" and "Kater-Matte" or G.PARTY.GAME[gameId()].name end

  PAGE.tryName = gameName
  function PAGE.turnTry(dir) turnTopic(dir, HOLD) end

  local function drawPodium(x, y, w, h, now)
    local list = G.SEATS.people()
    local size = math.min(1.05, w / #list / 62, h / 84)
    for i, a in ipairs(list) do
      local spr = G.ensurePodiumSprite(a.drv)
      local cx = x + w / 2 + (i - (#list + 1) / 2) * math.min(w / #list, 70 * size)
      if spr then gfx.sprite_smooth(spr, cx - 36 * size, y + h - 80 * size - math.abs(math.sin(now * 4 + i)) * 4, false, size) end
    end
  end

  local function drawThumbs(list, x, y, w, h)
    local cols = #list == 1 and 1 or #list <= 4 and 2 or #list <= 9 and 3 or 4
    local lines = math.ceil(#list / cols)
    local tw = math.min((w - (cols - 1) * 4) / cols, ((h - (lines - 1) * 4) / lines) * 184 / 86)
    for i, t in ipairs(list) do
      PICK.thumb(t, x + (w - cols * (tw + 4) + 4) / 2 + (i - 1) % cols * (tw + 4), y + (h - lines * (tw * 86 / 184 + 4) + 4) / 2 + (i - 1) // cols * (tw * 86 / 184 + 4), tw)
    end
  end

  local function drawText(t, x, y, w, size)
    KIT.title(x, y, KIT.fit(t[1], size + 5, w), size + 5, KIT.YELLOW)
    y = y + size + 15
    for i = 2, #t do y = G.PARTY.wrap(t[i], x, y, w, size, size + 4) + 5 end
  end

  --- Erklaerung im Rechteck r
  local function drawTopic(r, now)
    KIT.panel(r.x, r.y, r.w, r.h, 12, KIT.PANEL, 230)
    local h = r.h - 20
    local x, y, w = r.x + 12, r.y + 10, h * 280 / 176
    local tx, tw = x + w + 16, r.w - w - 40
    local size = r.h > 180 and 9.5 or 8.5
    if TEXT[topic] or topic == "strecke" then
      local text = TEXT[topic]
      if topic == "strecke" then
        local tr = G.TRACKS[G.trackIdx]
        text = { KIT.de(tr.name), G.lapsFor(G.trackIdx) .. " Runden" }
        for i = 2, 4 do text[#text + 1] = TEXT.rennen[i] end
        if r.h < 180 then text[#text] = nil end
        drawThumbs({ G.trackIdx }, x, y, w, h)
      elseif topic == "cup" then drawThumbs(G.getGpTracks(PICK.current()), x, y, w, h)
      elseif topic == "strecken" then drawThumbs(G.PARTY.allowedTracks(), x, y, w, h)
      else drawPodium(x, y, w, h, now) end
      drawText(text, tx, y + 4, tw, size)
    else
      local id, joint = gameId(), JOINT[topic]
      G.PARTY.demo(id, x, y, w, h, joint)
      KIT.title(tx, y + 2, KIT.fit(gameName(), size + 4, tw), size + 4, KIT.YELLOW)
      KIT.text(tx, y + size + 11, joint and "Alle gemeinsam, in der Pause" or "Jeder für sich, am Tor auf der Strecke", 7, KIT.SOFT)
      local ty = y + size + 26
      for _, line in ipairs(G.PARTY.howto(id, joint)) do ty = G.PARTY.wrap(line, tx, ty, tw, size - 0.5, size + 2.5) + 5 end
    end
    -- Punkte: auf welcher Seite man ist
    local list = topics()
    local px = r.x + r.w - 12 - #list * 9
    for i, t in ipairs(list) do KIT.panel(px + (i - 1) * 9, r.y + r.h - 11, 6, 6, 3, t == topic and KIT.YELLOW or KIT.CARD) end
  end

  local function setFocus(i)
    focus = i
    local row = ROWS[rows()[i]]
    if row and row.topic and not trying() then setTopic(row.topic, HOLD) end
  end

  -- ===== Unterbildschirme =====

  local function close()
    if sub and sub.close then sub.close() end
    sub = nil
    local row = ROWS[rows()[focus]]
    if row and row.open then setFocus(focus + 1) end      -- dort ist jetzt alles gesagt
    G.menuTouchDown = true
    MP.resetMenuNav(0.15)
    MP.sendLobbyState()
    sfx.play("click")
  end

  --- Streckenbilder oder Cups fuer Rennen und Grand Prix (render/track_picker.lua)
  local function raceTracks()
    local f = PICK.current()
    local how = { changed = MP.sendLobbyState, start = close }
    return {
      update = function(dt, touches, conf, back)
        if #touches > 0 then
          if not subDown then subDown = true; f = PICK.touch(touches[1].x, touches[1].y, how) or f end
          return
        end
        subDown = false
        local l, r, u, d = MP.pollMenuNav(dt)
        if l or r or u or d then
          local to = PICK.move(f, l, r, u, d, how)
          if type(to) == "number" and to ~= f then f = to; sfx.play("click") end
        end
        if conf then f = PICK.confirm(f, how) or f elseif back then close() end
      end,
      draw = function()
        KIT.title(14, 9, isGp() and "Welcher Cup?" or "Welche Strecke?", 13, KIT.YELLOW, KIT.INK)
        PICK.draw(f, "Fertig")
        KIT.text(14, 314, G.IN.hint("A  nehmen   ·   B  zurück", "Enter  nehmen   ·   Rücktaste  zurück", "Antippen, noch einmal tippen: nehmen"), 7.5, KIT.WHITE)
      end,
    }
  end

  local function open(page)
    sub, subDown = page, true
    MP.resetMenuNav(0.15)
  end
  function PAGE.openTracks() open(party() and G.PARTY.tracksPage(close) or raceTracks()) end

  --- Knopf links unten und Y
  local function more() if party() then open(G.PARTY.extraPage(close)) else PAGE.openTracks() end end

  -- ===== Bedienung =====

  local function start()
    if trying() then
      G.PARTY.tryTopic = topic
      G.PARTY.startTry(gameId(), not JOINT[topic])
    elseif party() then G.PARTY.TRACKPICKER.free(); G.PARTY.start()
    else MP.hostStartRace(true) end
    G.PARTY.freeDemos()
  end

  local function turnRow(i, dir)
    ROWS[rows()[i]].turn(dir)
    setFocus(i)
    MP.sendLobbyState()
    sfx.play("click")
  end

  function PAGE.enter()
    focus, sub = 1, nil
    if trying() and MP.role == "client" then setTopic(MP.hostTopic, 0)      -- gleich zeigen, was der Gastgeber gewaehlt hat
    else setTopic(trying() and G.PARTY.tryTopic or nil, TURN) end
  end

  function PAGE.update(dt, touches, conf, back)
    local now = game.time()
    if not topic then setTopic(nil, TURN) end
    if MP.role == "client" then
      -- dem Gastgeber folgen, solange man nicht selbst geblaettert hat
      if now >= turnAt and MP.hostTopic and MP.hostTopic ~= topic then setTopic(MP.hostTopic, 0) end
    elseif now >= turnAt and not trying() then turnTopic(1, TURN) end
    FLOW.topic = topic
    if not sub then return end
    sub.update(dt, touches, conf, back)
    return true
  end

  function PAGE.input(p, l, r, u, d, ok, back, y)
    if sub then return true end                        -- der erste Spieler sucht gerade Strecken aus, siehe PAGE.update
    if p.no > 0 or MP.role ~= "host" then
      if l or r then turnTopic(r and 1 or -1, HOLD); sfx.play("click") end
      return
    end
    local n = #rows()
    focus = math.min(focus, n + 1)
    if y and not trying() then more() return true end
    if u or d then
      setFocus(G.clamp(focus + (d and 1 or -1), 1, n + 1))
      sfx.play("click")
    elseif focus > n then if ok then start() end
    elseif l or r then turnRow(focus, r and 1 or -1)
    elseif ok then
      local row = ROWS[rows()[focus]]
      sfx.play("click")
      if row.open then row.open() else setFocus(focus + 1) end
    end
  end

  function PAGE.touch(x, y)
    local n = #rows()
    if MP.role == "host" then
      for i = 1, n do
        local r = rowRect(i, n)
        if KIT.inside(r, x, y) then
          local row = ROWS[rows()[i]]
          local mid = r.x + (r.labelW + r.w) / 2
          if row.open and math.abs(x - mid) < 70 then setFocus(i); row.open() else turnRow(i, x < mid and -1 or 1) end
          return
        end
      end
      if not trying() and KIT.inside(FLOW.SIDE, x, y) then more() return end
      if KIT.inside(FLOW.barRect(), x, y) then start() return end
    end
    if y > 60 then turnTopic(x < 320 and -1 or 1, HOLD); sfx.play("click") end
  end

  -- ===== Zeichnen =====

  function PAGE.draw(now)
    if not topic then setTopic(nil, TURN) end
    if sub then sub.draw() return true end
    if MP.role ~= "host" then
      local a = G.SEATS.people()[1]
      local who = a and (a.name ~= "" and a.name or KIT.name(G.DRIVERS[a.drv].name)) or "Der Gastgeber"
      KIT.title(320, 40, who .. (trying() and " sucht das Minispiel aus" or " stellt gerade das Spiel ein"), 13, KIT.WHITE, KIT.INK, 0.5)
      drawTopic({ x = 12, y = 64, w = 616, h = 238 }, now)
      return
    end
    local list, mine = rows(), KIT.SLOT[1].fill
    for i, key in ipairs(list) do
      local r = rowRect(i, #list)
      if focus == i then KIT.ring(r, { mine }) end
      KIT.choice(r, ROWS[key].label, ROWS[key].value(), false)
    end
    local top = rowRect(math.ceil(#list / 2), #list).y + 30
    drawTopic({ x = 12, y = top, w = 616, h = 271 - top }, now)
    if not trying() then KIT.button(FLOW.SIDE, G.IN.hint("Y  ", "", "") .. (party() and "Weitere Einstellungen" or isGp() and "Cups ansehen" or "Strecken ansehen"), 8.5, KIT.CARD, KIT.INK, KIT.WHITE) end
    KIT.button(FLOW.barRect(), "Los geht's!", 14, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, focus > #list and mine)
  end

  function PAGE.hint()
    if MP.role ~= "host" then return G.IN.hint("Links/rechts  blättern", "Pfeile  blättern", "Antippen: blättern") end
    local row = ROWS[rows()[focus]]
    return row and row.hint or "A startet"
  end

  FLOW.screen(FLOW.GAME, PAGE)
end
