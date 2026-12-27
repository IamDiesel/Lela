-- Lola-Kart 3D · Pfotenparty: Auswahl und Einstellungen des Gastgebers (G.state = "party", solange PARTY.S noch leer ist)
--
-- Der Weg zur Party ist eine Reihe von Bildschirmen: Spieler (render/lobby_seats.lua), Teams, Spiel,
-- Strecken, Start. Seiten hier:
--         "home"   Party starten, beitreten, Minispiele ueben
--         "join"   offene Partys im WLAN, sie erscheinen von selbst
--         "teams"  Schritt 2: wer mit wem, siehe teams.lua. Diese Seite haben auch Mitspieler auf ihrem Geraet.
--         "game"   Schritt 3: zwei Fragen; was man selten braucht, liegt auf "extra"
--         "extra"  weitere Einstellungen
--         "tracks" Schritt 4: erlaubte Strecken mit Bild (track_sets.lua), danach geht es los
-- Das Tab5 haengt nie am Fernseher und kann deshalb nur mitspielen, siehe PARTY.canHost.
return function(G)
  local PARTY, KIT, MP, PAGE = G.PARTY, G.KIT, G.MP, G.PARTY.PAGE
  local page, focus, down = "home", 1, true
  local steps = {}                                       -- Seiten aus dem Baukasten: teams, game, extra, tracks

  local guestTeams = false                               -- Mitspieler: Teamseite statt des Raums zeigen

  PARTY.canHost = gfx.split_begin ~= nil

  local function show(p, at)
    if p ~= "tracks" then PARTY.TRACKPICKER.free() end
    page, focus, down = p, at or 1, true
    if steps[p] then steps[p].open(at or p == "teams" and PARTY.teamsFocus() or "go") else MP.resetMenuNav(0.15) end
  end

  local function openGuestTeams() guestTeams = true; steps.teams.open(PARTY.teamsFocus()) end

  --- Vom Startbild die Auswahl, aus dem Raum die Seite p
  function PARTY.openSetup(p)
    G.state = "party"
    show(p or "home")
    game.set_hud("Pfotenparty")
  end

  -- ===== Auswahl =====

  local pingIn = 0
  local function ping()
    pingIn = 1
    if MP.netOpen then net.send("broadcast", MP.PORT, "LKM|PING"); net.send("255.255.255.255", MP.PORT, "LKM|PING") end
  end

  local HOME = {
    { name = "Party starten", sub = "Allein oder mit Freunden", host = true,
      go = function() MP.partyRoom = true; MP.enterLobby(); MP.startHosting() end },
    { name = "Party beitreten", sub = "Bei Freunden im gleichen WLAN mitspielen",
      go = function() MP.openNet(); MP.role, MP.slot, MP.found, MP.lobbyRows = "search", 1, {}, {}; ping(); show("join") end },
    { name = "Minispiele üben", sub = "Alle Spiele mit Anleitung ausprobieren", go = function() PARTY.openGuide(2) end },
  }
  local function homeItems()
    local out = {}
    for _, it in ipairs(HOME) do if PARTY.canHost or not it.host then out[#out + 1] = it end end
    return out
  end
  local function homeRect(i, n)
    if n == 2 or i == 3 then return { x = 24, y = 70 + (i - (n == 2 and 1 or 2)) * 92, w = 592, h = 82 } end
    return { x = 24 + (i - 1) * 302, y = 70, w = 290, h = 82 }
  end
  local FOOT = { { x = 24, y = 262, w = 130, h = 38 }, { x = 486, y = 262, w = 130, h = 38 } }

  local function toMenu() sfx.play("click"); MP.resetToSingle(); G.state = "menu"; MP.setMenuStep(1) end
  local function footPress(i) if i == 1 then toMenu() else MP.openOptionsOverlay(); sfx.play("click") end end

  local function updateHome(dt, touches, conf, back)
    local items = homeItems()
    local n = #items
    local cols = n == 2 and 1 or 2
    if #touches > 0 and not down then
      down = true
      local x, y = touches[1].x, touches[1].y
      for i, it in ipairs(items) do if KIT.inside(homeRect(i, n), x, y) then sfx.play("click"); it.go() return end end
      for i, r in ipairs(FOOT) do if KIT.inside(r, x, y) then footPress(i) return end end
    elseif #touches == 0 then down = false end
    local l, r, u, d = MP.pollMenuNav(dt)
    local was = focus
    if focus > n then
      if l then focus = n + 1 elseif r then focus = n + 2 elseif u then focus = n end
    elseif d then focus = (cols == 2 and focus < n) and n or focus < n and focus + 1 or n + 1
    elseif u and focus > 1 then focus = cols == 2 and 1 or focus - 1
    elseif cols == 2 and focus < n and (l or r) then focus = r and 2 or 1 end
    if focus ~= was then sfx.play("click") end
    if conf then
      if focus > n then footPress(focus - n) else sfx.play("click"); items[focus].go() end
    elseif back then toMenu() end
  end

  local function drawHome()
    KIT.backdrop("ui_lobby", 110)
    KIT.title(24, 16, "Pfotenparty", 24, KIT.YELLOW, KIT.INK)
    KIT.text(616, 28, "Rennen, Minispiele und verrückte Regeln", 8.5, KIT.WHITE, 1)
    local items = homeItems()
    for i, it in ipairs(items) do
      local r, first = homeRect(i, #items), i == 1
      KIT.button(r, "", 14, first and KIT.YELLOW or KIT.CARD, first and KIT.AMBER_DK or KIT.INK, KIT.INK, focus == i)
      KIT.title(r.x + 18, r.y + 22, it.name, 17, first and KIT.INK or KIT.WHITE)
      KIT.text(r.x + 18, r.y + 50, it.sub, 8, first and KIT.INK or KIT.SOFT)
    end
    for i, name in ipairs({ "‹ Zurück", "Optionen" }) do KIT.button(FOOT[i], name, 11, KIT.CARD, KIT.INK, KIT.WHITE, focus == #items + i) end
    KIT.text(320, 314, PARTY.canHost and G.IN.hint("A  Auswählen   ·   B  Zurück   ·   Start  Optionen", "Enter  Auswählen   ·   Rücktaste  Zurück", "")
      or "Dieses Gerät hängt nicht am Fernseher und spielt deshalb bei anderen mit", 7.5, KIT.WHITE, 0.5)
  end

  -- ===== Beitreten =====

  local ROOMS = 4
  local function rooms()
    local out = {}
    for _, h in ipairs(MP.getSortedFound()) do if h.mode == "party" and #out < ROOMS then out[#out + 1] = h end end
    return out
  end
  local function roomRect(i) return { x = 40, y = 66 + (i - 1) * 46, w = 560, h = 40 } end

  local function joinRoom(h)
    if h.proto ~= MP.PROTO then
      sfx.play("spin"); MP.notice("Andere Spielversion", "Bitte beide Geräte aktualisieren") return
    end
    sfx.play("click")
    PARTY.joining = game.time() + 3
    net.send(h.ip, h.port or MP.PORT, MP.joinPacket())
  end

  local function leaveJoin() sfx.play("click"); MP.resetToSingle(); show("home", PARTY.canHost and 2 or 1) end

  local function updateJoin(dt, touches, conf, back)
    if MP.role == "client" then                          -- der Gastgeber hat uns einen Platz gegeben
      PARTY.joining = nil
      MP.partyRoom = true
      MP.enterLobby()
      return
    end
    pingIn = pingIn - dt
    if pingIn <= 0 then ping() end
    for k, h in pairs(MP.found) do if game.time() - h.seen > 4 then MP.found[k] = nil end end
    local list = rooms()
    local n = #list
    focus = G.clamp(focus, 1, n + 1)
    if #touches > 0 and not down then
      down = true
      local x, y = touches[1].x, touches[1].y
      for i, h in ipairs(list) do if KIT.inside(roomRect(i), x, y) then joinRoom(h) return end end
      if KIT.inside(FOOT[1], x, y) then leaveJoin() return end
    elseif #touches == 0 then down = false end
    local _, _, u, d = MP.pollMenuNav(dt)
    if u and focus > 1 then focus = focus - 1; sfx.play("click") elseif d and focus <= n then focus = focus + 1; sfx.play("click") end
    if conf then if list[focus] then joinRoom(list[focus]) else leaveJoin() end elseif back then leaveJoin() end
  end

  local function drawJoin()
    KIT.backdrop("ui_lobby", 130)
    KIT.title(24, 16, "Party beitreten", 22, KIT.YELLOW, KIT.INK)
    KIT.panel(24, 54, 592, 198, 12, KIT.PANEL, 225)
    local list = rooms()
    for i, h in ipairs(list) do
      local r = roomRect(i)
      KIT.button(r, "", 12, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, focus == i)
      KIT.title(r.x + 16, r.y + 13, KIT.fit("Party bei " .. h.name, 13, 330), 13, KIT.INK)
      KIT.text(r.x + r.w - 16, r.y + 16, h.humans == 1 and "1 Mensch wartet" or h.humans .. " Menschen dabei", 8.5, KIT.INK, 1)
    end
    if #list == 0 then
      KIT.title(320, 118, "Suche nach Partys" .. string.rep(".", 1 + math.floor(game.time() * 2) % 3), 15, KIT.WHITE, nil, 0.5)
      KIT.text(320, 148, "Ein anderes Gerät im gleichen WLAN tippt auf „Party starten“.", 8.5, KIT.SOFT, 0.5)
      KIT.text(320, 164, "Dann erscheint die Party hier von selbst.", 8.5, KIT.SOFT, 0.5)
    end
    KIT.button(FOOT[1], "‹ Zurück", 11, KIT.CARD, KIT.INK, KIT.WHITE, focus == #list + 1)
    local wait = PARTY.joining and game.time() < PARTY.joining
    KIT.text(320, 314, wait and "Klopfe an ..." or #list == 0 and "" or G.IN.hint("A  Beitreten   ·   B  Zurück", "Enter  Beitreten   ·   Rücktaste  Zurück", "Antippen zum Beitreten"), 7.5, KIT.WHITE, 0.5)
  end

  -- ===== Schritte 2 bis 4 =====

  local function step(n) MP.setLobbyStep(n, true) end
  local function leave() MP.resetToSingle(); show("home") end

  --- Die Reiter oben und "Optionen" unten hat jeder Schritt; at = der offene Reiter
  function PARTY.addFrame(out, at)
    local names, w = G.LOBBY.tabs()
    for i in ipairs(names) do
      out[#out + 1] = { id = "tab" .. i, r = KIT.tabRect(i, w), area = { x = 12 + (i - 1) * (w + 8), y = 0, w = w, h = 28 },
        press = function() if i == 1 then leave() elseif i ~= at then step(i) end end, draw = function() KIT.tab(i, names[i], at, w) end }
    end
    out[#out + 1] = PAGE.button("options", { x = 540, y = 308, w = 88, h = 20 }, "Optionen", MP.openOptionsOverlay, nil, 8)
    return out
  end

  --- Unten klein: Wer ist fertig, wer waehlt noch? So kann der Gastgeber einstellen, waehrend die anderen waehlen.
  local function drawPeople()
    for i, a in ipairs(G.SEATS.people()) do
      local c, x = KIT.SLOT[a.slot], 12 + (i - 1) * 87
      KIT.panel(x, 308, 83, 20, 7, a.ready and c.fill or c.dark, a.ready and 255 or 190)
      KIT.head(a.drv, x + 2, 309, 18)
      local name = a.name ~= "" and a.name or KIT.name(G.DRIVERS[a.drv].name)
      KIT.title(x + 22, 314.5, KIT.fit(name, 7, 44), 7, KIT.WHITE, c.dark)
      if a.ready then KIT.mark(x + 70, 313, 9, true) else KIT.title(x + 80, 313, "...", 8, KIT.WHITE, nil, 1) end
    end
  end

  local function drawStep(p)
    KIT.backdrop("ui_lobby", 130)
    drawPeople()
    steps[p].draw()
  end

  --- "A  Weiter": Die Taste steht nur dabei, wenn der Knopf angewaehlt ist und jemand einen Controller benutzt.
  local function keyed(p, id, key, label) return (steps[p].focused(id) and G.IN.hint(key .. "  ", "", "") or "") .. label end

  steps.teams = PARTY.TEAMSPAGE

  -- Schritt 3. Minispiele auf einen Griff: value = Tore je Rennen, mit Eroeffnungs- und Pausenspielen oder ohne
  local MINI = { { 0, 0 }, { 1, 1 }, { 3, 1 } }
  local ASK = {
    { text = { "Wie viele", "Rennen?" }, now = function(i) return PARTY.cfg.races == ({ 2, 3, 5 })[i] end, set = function(i) PARTY.set("races", ({ 2, 3, 5 })[i]) end,
      { "2", "kurze Runde" }, { "3", "normal" }, { "5", "langer Abend" } },
    { text = { "Wie viele", "Minispiele?" },
      now = function(i) return PARTY.cfg.gates == MINI[i][1] and PARTY.cfg.opening == MINI[i][2] and PARTY.cfg.breaks == MINI[i][2] end,
      set = function(i) PARTY.set("gates", MINI[i][1]); PARTY.set("opening", MINI[i][2]); PARTY.set("breaks", MINI[i][2]) end,
      { "Keine", "nur Rennen" }, { "Normal", "ein Tor je Rennen, Pausenspiele" }, { "Viele", "drei Tore je Rennen" } },
  }
  local ASK_H = 84
  local function askY(q) return 48 + (q - 1) * 102 end

  local function gameItems()
    local out = {}
    for q, ask in ipairs(ASK) do
      for i, choice in ipairs(ask) do
        out[#out + 1] = { id = "ask" .. q .. i, r = { x = 130 + (i - 1) * 167, y = askY(q), w = 161, h = ASK_H }, press = function() ask.set(i) end, draw = function(r)
          local on = ask.now(i)
          KIT.button(r, "", 10, on and KIT.YELLOW or KIT.CARD, on and KIT.AMBER_DK or KIT.INK, KIT.INK)
          KIT.title(r.x + r.w / 2, r.y + 24, choice[1], 17, on and KIT.INK or KIT.WHITE, nil, 0.5)
          KIT.text(r.x + r.w / 2, r.y + 53, choice[2], 7.5, on and KIT.INK or KIT.SOFT, 0.5)
        end }
      end
    end
    out[#out + 1] = PAGE.button("back", { x = 12, y = 254, w = 100, h = 44 }, "Zurück", function() step(3) end, nil, 11)
    out[#out + 1] = PAGE.button("extra", { x = 130, y = 254, w = 190, h = 44 }, G.IN.hint("Y  ", "", "") .. "Weitere Einstellungen", function() show("extra") end, nil, 11)
    out[#out + 1] = PAGE.button("go", { x = 332, y = 254, w = 293, h = 44 }, keyed("game", "go", "A", "Weiter: Strecken ›"), function() step(5) end, "go", 17)
    return PARTY.addFrame(out, 4)
  end
  steps.game = PAGE.new({ items = gameItems, back = function() step(3) end, more = function() show("extra") end })

  local function drawGame()
    drawStep("game")
    for q, ask in ipairs(ASK) do for i, line in ipairs(ask.text) do KIT.title(14, askY(q) + 14 + i * 16, line, 13, KIT.WHITE) end end
    for i = 1, #MINI do if ASK[2].now(i) then return end end
    KIT.text(14, askY(2) + 66, "eigene Mischung", 7.5, KIT.YELLOW)      -- unter "Weitere Einstellungen" veraendert
  end

  -- Weitere Einstellungen: alles, was man selten braucht. Rennen, Modus und Strecken haben ihren eigenen Platz.
  local EXTRA = { "gates", "opening", "breaks", "explain", "tv" }
  local HINT = { gates = "Kleine Spiele mitten auf der Strecke", opening = "Der Sieger wählt das erste Rennen aus", breaks = "Der Sieger wählt das nächste Rennen aus",
    explain = "Vor jedem Spiel zeigen, wie es geht", tv = "Bis zu sechs Bilder auf einmal" }
  -- Letzte Zeile: die Auflösung aus den Grafikoptionen, hier in drei Stufen
  local RES = { { "Normal", 3 }, { "HD", 8 }, { "Full HD", 9 } }
  local function setting(key) for _, s in ipairs(PARTY.SETTINGS) do if s.key == key then return s end end end
  local function extraY(i) return 40 + (i - 1) * 35 end

  local function extraItems()
    local out = {}
    for i, key in ipairs(EXTRA) do
      local s, values = setting(key), {}
      for k, v in ipairs(s.values) do values[k] = v end
      table.sort(values)
      local w = 372 / #values
      for k, v in ipairs(values) do
        out[#out + 1] = PAGE.button(key .. v, { x = 256 + (k - 1) * w, y = extraY(i), w = w - 6, h = 29 }, s.labels and s.labels[v] or tostring(v),
          function() PARTY.set(key, v) end, PARTY.cfg[key] == v and "on" or nil)
      end
    end
    for k, r in ipairs(RES) do
      out[#out + 1] = PAGE.button("res" .. k, { x = 256 + (k - 1) * 124, y = extraY(#EXTRA + 1), w = 118, h = 29 }, r[1],
        function() G.MP.setResMode(r[2]) end, G.MP.resName() == r[1] and "on" or nil)
    end
    out[#out + 1] = PAGE.button("guide", { x = 12, y = 262, w = 150, h = 44 }, "So geht's", PARTY.openGuide, nil, 11)
    out[#out + 1] = PAGE.button("go", { x = 372, y = 262, w = 253, h = 44 }, keyed("extra", "go", "B", "Fertig"), function() show("game") end, "go", 17)
    return out
  end
  steps.extra = PAGE.new({ items = extraItems, back = function() show("game") end })

  local function drawExtra()
    KIT.backdrop("ui_lobby", 130)
    KIT.title(14, 10, "Weitere Einstellungen", 17, KIT.YELLOW, KIT.INK)
    for i, key in ipairs(EXTRA) do
      KIT.title(14, extraY(i) + 4, setting(key).name, 11, KIT.WHITE)
      KIT.text(14, extraY(i) + 19, HINT[key], 7.5, KIT.SOFT)
    end
    KIT.title(14, extraY(#EXTRA + 1) + 4, "Auflösung", 11, KIT.WHITE)
    KIT.text(14, extraY(#EXTRA + 1) + 19, "Gilt immer. Ruckelt es, eine Stufe weniger", 7.5, KIT.SOFT)
    steps.extra.draw()
  end

  -- Schritt 4. Waehlt noch jemand, fragt der Startknopf einmal nach.
  local askTill = 0
  local function anyoneBusy()
    for _, a in ipairs(G.SEATS.people()) do if a.slot > 1 and not a.ready then return true end end
    return false
  end
  local function start()
    if anyoneBusy() and game.time() > askTill then askTill = game.time() + 5 return end
    askTill = 0
    PARTY.TRACKPICKER.free()
    PARTY.start()
  end

  local function trackItems()
    local out = PARTY.TRACKPICKER.items(270, 33)
    local ask = anyoneBusy() and game.time() < askTill
    out[#out + 1] = PAGE.button("back", { x = 12, y = 270, w = 78, h = 33 }, "Zurück", function() step(4) end, nil, 9)
    out[#out + 1] = PAGE.button("go", { x = 332, y = 270, w = 293, h = 33 }, ask and "Es wählt noch jemand. Trotzdem?" or keyed("tracks", "go", "A", "Party starten!"), start, "go", ask and 12 or 16)
    return PARTY.addFrame(out, 5)
  end
  steps.tracks = PAGE.new({ items = trackItems, back = function() step(4) end })

  local function drawTracks()
    drawStep("tracks")
    KIT.title(293, 281, PARTY.TRACKPICKER.summary(), 9, KIT.WHITE, nil, 0.5)
  end

  -- ===== Verteiler =====

  local UPDATE = { home = updateHome, join = updateJoin }
  local DRAW = { home = drawHome, join = drawJoin, teams = PARTY.drawTeamsPage, game = drawGame, extra = drawExtra, tracks = drawTracks }

  --- Liegt etwas ueber dieser Seite? Dann darf der Finger, der es schliesst, hier nichts ausloesen.
  function PARTY.holdSetup()
    down = true
    if steps[page] then steps[page].hold() end
  end
  function PARTY.updateSetup(dt, touches, conf, back) (steps[page] and steps[page].update or UPDATE[page])(dt, touches, conf, back) end
  function PARTY.drawSetup() DRAW[page]() end

  -- Im Partyraum fuehrt beim Gastgeber alles ab Schritt 3 hierher statt zu Rennart und Strecke
  local STEP = { [3] = "teams", [4] = "game", [5] = "tracks" }
  local stepBase = MP.setLobbyStep
  function MP.setLobbyStep(n, silent)
    guestTeams = false
    if not MP.partyRoom then stepBase(n, silent)
    elseif MP.role == "host" and STEP[n] then PARTY.openSetup(STEP[n])
    elseif n == 3 and PARTY.teamChoices() > 0 then openGuestTeams()
    else G.state = "mp_lobby"; stepBase(n, silent) end
  end

  -- Mitspieler bleiben im Raum; wer fertig ist, sieht statt seines Bereichs die Teams, sobald es welche gibt.
  local function guestReady()
    if not MP.ready then return false end
    for _, p in ipairs(G.extraSeats()) do if not p.game.MP.ready then return false end end
    return true
  end
  local wasReady, hadTeams = false, false
  local lobbyBase, lobbyDrawBase = MP.updateLobby, G.LOBBY.draw
  function MP.updateLobby(dt, touches, conf, back)
    if MP.partyRoom and MP.role == "client" then
      local ready, teams = guestReady(), PARTY.teamChoices() > 0
      if ready and teams and not (wasReady and hadTeams) then openGuestTeams()
      elseif not teams or (wasReady and not ready) then guestTeams = false end
      wasReady, hadTeams = ready, teams
      if guestTeams then
        if G.menuTouchDown then steps.teams.hold() end
        G.menuTouchDown = #touches > 0
        steps.teams.update(dt, touches, conf, back)
        return
      end
    end
    lobbyBase(dt, touches, conf, back)
  end
  function G.LOBBY.draw() if PARTY.teamsOn() then PARTY.drawTeamsPage() else lobbyDrawBase() end end

  --- Ist gerade die Teamseite zu sehen, beim Gastgeber oder beim Mitspieler?
  function PARTY.teamsOn()
    if PARTY.S then return false end
    if MP.role == "client" then return guestTeams and G.state == "mp_lobby" and MP.partyRoom end
    return G.state == "party" and page == "teams" and MP.role == "host"
  end
  local resetBase = MP.resetToSingle
  function MP.resetToSingle() resetBase(); MP.partyRoom = false; PARTY.TRACKPICKER.free() end
end
