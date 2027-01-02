-- Lola-Kart 3D · Pfotenparty: der Weg in die Party und ihre selteneren Einstellungen
--
-- Seiten vor dem Raum (G.state = "party", solange PARTY.S noch leer ist):
--         "home"   Party starten, beitreten, Minispiele ueben
--         "join"   offene Partys im WLAN, sie erscheinen von selbst
-- Im Raum fuehrt core/flow.lua. Sein letzter Bildschirm (render/flow_game.lua) oeffnet zwei Unterseiten von hier:
--   PARTY.extraPage(zu)    weitere Einstellungen; zu() schliesst sie
--   PARTY.tracksPage(zu)   erlaubte Strecken mit Bild (track_sets.lua)
-- Das Tab5 haengt nie am Fernseher und kann deshalb nur mitspielen, siehe PARTY.canHost.
return function(G)
  local PARTY, KIT, MP, PAGE = G.PARTY, G.KIT, G.MP, G.PARTY.PAGE
  local page, focus, down = "home", 1, true

  PARTY.canHost = gfx.split_begin ~= nil

  local function show(p, at)
    page, focus, down = p, at or 1, true
    MP.resetMenuNav(0.15)
  end

  function PARTY.openSetup()
    G.state = "party"
    show("home")
    game.set_hud("Pfotenparty")
  end

  -- ===== Auswahl =====

  local pingIn = 0
  local function ping()
    pingIn = 1
    if MP.netOpen then net.send("broadcast", MP.PORT, "LKM|PING"); net.send("255.255.255.255", MP.PORT, "LKM|PING") end
  end

  --- Raum zum gemeinsamen Ueben oeffnen: nur Figur und Spielwahl, siehe core/flow.lua. topic = Spiel, wie in render/flow_game.lua
  function PARTY.openTryRoom(topic)
    MP.partyRoom, PARTY.tryRoom, PARTY.tryTopic = true, true, topic
    MP.enterLobby()
    MP.startHosting()
  end

  local HOME = {
    { name = "Party starten", sub = "Allein oder mit Freunden", host = true,
      go = function() MP.partyRoom = true; MP.enterLobby(); MP.startHosting() end },
    { name = "Party beitreten", sub = "Bei Freunden im gleichen WLAN mitspielen",
      go = function() MP.openNet(); MP.role, MP.slot, MP.found, MP.lobbyRows = "search", 1, {}, {}; ping(); show("join") end },
    { name = "Minispiele üben", sub = "Alle Spiele mit Anleitung, allein oder mit anderen", go = function() PARTY.openGuide(2) end },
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

  -- ===== Unterseiten im Raum =====

  -- Weitere Einstellungen: alles, was man selten braucht. Rennen, Modus und Strecken haben ihren eigenen Platz.
  local EXTRA = { "gates", "opening", "breaks", "explain", "tv" }
  local HINT = { gates = "Kleine Spiele mitten auf der Strecke", opening = "Der Sieger wählt das erste Rennen aus", breaks = "Der Sieger wählt das nächste Rennen aus",
    explain = "Vor jedem Spiel zeigen, wie es geht", tv = "Bis zu sechs Bilder auf einmal" }
  -- Letzte Zeile: die Auflösung aus den Grafikoptionen, hier in drei Stufen
  local RES = { { "Normal", 3 }, { "HD", 8 }, { "Full HD", 9 } }
  local function setting(key) for _, s in ipairs(PARTY.SETTINGS) do if s.key == key then return s end end end
  local function extraY(i) return 40 + (i - 1) * 35 end

  local function extraItems(close)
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
    out[#out + 1] = PAGE.button("go", { x = 372, y = 262, w = 253, h = 44 }, G.IN.hint("B  ", "", "") .. "Fertig", close, "go", 17)
    return out
  end

  local function drawExtra()
    KIT.title(14, 10, "Weitere Einstellungen", 17, KIT.YELLOW, KIT.INK)
    for i, key in ipairs(EXTRA) do
      KIT.title(14, extraY(i) + 4, setting(key).name, 11, KIT.WHITE)
      KIT.text(14, extraY(i) + 19, HINT[key], 7.5, KIT.SOFT)
    end
    KIT.title(14, extraY(#EXTRA + 1) + 4, "Auflösung", 11, KIT.WHITE)
    KIT.text(14, extraY(#EXTRA + 1) + 19, "Gilt immer. Ruckelt es, eine Stufe weniger", 7.5, KIT.SOFT)
  end

  --- Seite aus dem Baukasten als Unterbildschirm: close() schliesst ihn, extra() zeichnet, was kein Knopf ist, free() raeumt auf
  local function subPage(items, close, extra, free)
    local p = PAGE.new({ items = function() return items(close) end, back = close })
    p.open("go")
    return { update = p.update, draw = function() extra(); p.draw() end, close = free }
  end
  function PARTY.extraPage(close) return subPage(extraItems, close, drawExtra) end

  local function trackItems(close)
    local out = PARTY.TRACKPICKER.items(270, 33)
    out[#out + 1] = PAGE.button("go", { x = 332, y = 270, w = 293, h = 33 }, G.IN.hint("B  ", "", "") .. "Fertig", close, "go", 16)
    return out
  end
  local function drawTracks()
    KIT.title(14, 9, "Welche Strecken dürfen drankommen?", 13, KIT.YELLOW, KIT.INK)
    KIT.title(293, 281, PARTY.TRACKPICKER.summary(), 9, KIT.WHITE, nil, 0.5)
  end
  function PARTY.tracksPage(close) return subPage(trackItems, close, drawTracks, PARTY.TRACKPICKER.free) end

  -- ===== Verteiler =====

  local UPDATE = { home = updateHome, join = updateJoin }
  local DRAW = { home = drawHome, join = drawJoin }

  --- Liegt etwas ueber dieser Seite? Dann darf der Finger, der es schliesst, hier nichts ausloesen.
  function PARTY.holdSetup() down = true end
  function PARTY.updateSetup(dt, touches, conf, back) UPDATE[page](dt, touches, conf, back) end
  function PARTY.drawSetup() DRAW[page]() end

  local resetBase = MP.resetToSingle
  function MP.resetToSingle() resetBase(); MP.partyRoom, PARTY.tryRoom = false, false; PARTY.TRACKPICKER.free() end
end
