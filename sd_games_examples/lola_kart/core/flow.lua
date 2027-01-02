-- Lola-Kart 3D · Ablauf im Raum: ein Bildschirm nach dem anderen, fuer Pfotenparty, Rennen und Grand Prix gleich
--
-- MP.lobbyStep sagt, wo der Raum gerade steht: 1 = Raum suchen (render/lobby.lua), danach
--   FIG    jeder waehlt mit eigenem Cursor seine Figur, hier kommen Spieler dazu   render/flow_figure.lua
--   LOOK   Kostuem, Name, Kart, Farbe im eigenen Bereich                           render/lobby_seats.lua
--   MODS   Fahrzeugmods, Schirm, Turbo im eigenen Bereich                          render/lobby_seats.lua
--   TEAMS  wer mit wem, nur Pfotenparty                                            party/teams.lua
--   GAME   der Gastgeber stellt das Spiel ein, dazu laeuft die Erklaerung          render/flow_game.lua
-- Bis TEAMS bestaetigt jeder mit A (MP.ready gilt fuer den jetzigen Schritt). Sind alle bereit, geht es nach kurzer Zeit
-- von selbst weiter, B haelt das auf. Den Schritt bestimmt der Gastgeber, die anderen Geraete folgen (LOBBY-Paket).
--
--   FLOW.screen(schritt, { input, touch, draw, hint, enter, update })   ein Bildschirm meldet sich an
--     input(p, l, r, u, d, A, B, Y)  Tasten eines Spielers p = { no, game, run }, siehe G.extraSeats in core/duo.lua
--                                    true = erledigt, sonst gilt A = bestaetigen, B = zurueck
--     touch(x, y)                    Finger, er gilt fuer FLOW.finger()
--     enter()                        darf fehlen: Der Bildschirm geht gerade auf
--     update(dt, touches, conf, back)   darf fehlen: true = er hat Finger und Tasten selbst verarbeitet
--   FLOW.input(p, ...)   dasselbe von aussen
--   FLOW.finger()        fuer wen gilt ein Tipp? Fuer den Touch-Spieler, sonst fuer den ersten an diesem Geraet
--   FLOW.ready(p, an)    bestaetigen oder zuruecknehmen
--   FLOW.inputName(p)    womit p spielt: Name seines Controllers oder "Touch". Das Wort "Controller" faellt weg, wo es geht
return function(G)
  local MP, PADS = G.MP, G.PADS
  local FLOW = { SEARCH = 1, FIG = 2, LOOK = 3, MODS = 4, TEAMS = 5, GAME = 6 }
  G.FLOW = FLOW
  local FIG, LOOK, MODS, TEAMS, GAME = FLOW.FIG, FLOW.LOOK, FLOW.MODS, FLOW.TEAMS, FLOW.GAME

  local AUTO = 1.9                                     -- s vom letzten "bereit" bis zum naechsten Bildschirm
  local ASK = 4.0                                      -- so lange gilt eine Rueckfrage
  local TITLE = { [FIG] = "Wer fährt heute?", [LOOK] = "Mach dich schick!", [MODS] = "Schraub dein Kart zusammen", [TEAMS] = "Wer mit wem?" }
  local TAB = { [FIG] = "Figur", [LOOK] = "Aussehen", [MODS] = "Mods", [TEAMS] = "Teams", [GAME] = "Spiel" }

  FLOW.BAR = { x = 12, y = 277, w = 616, h = 26 }      -- Leiste unten: wer ist bereit, wie geht es weiter
  FLOW.SIDE = { x = 12, y = 277, w = 146, h = 26 }     -- Knopf links daneben, wenn ein Bildschirm einen braucht
  local BAR_SLIM = { x = 166, y = 277, w = 462, h = 26 }

  FLOW.cursor = 1                                      -- FIG: Figur unter dem eigenen Cursor
  FLOW.focus = 1                                       -- LOOK, MODS: eigene Zeile, damit der Fernseher sie zeigt
  local screens = {}
  local fullSince, askNext, askLeave = nil, 0, 0
  local byTouch = false                                -- der erste Spieler hat seine Figur ohne Controller genommen

  function FLOW.screen(step, page) screens[step] = page end

  --- Alle Bildschirme dieses Raums in ihrer Reihenfolge
  local function steps()
    if MP.partyRoom and G.PARTY.tryRoom then return { FIG, GAME } end      -- Minispiele ueben
    return MP.partyRoom and { FIG, LOOK, MODS, TEAMS, GAME } or { FIG, LOOK, MODS, GAME }
  end
  local function indexOf(step) for i, s in ipairs(steps()) do if s == step then return i end end return 1 end

  function FLOW.on() return G.state == "mp_lobby" and (MP.role == "host" or MP.role == "client") and (MP.lobbyStep or 1) >= FIG end
  function FLOW.at(step) return FLOW.on() and MP.lobbyStep == step end

  --- Diese Figur meldet das Geraet dem Raum: bei der Figurenwahl die unter dem Cursor, sonst die eigene
  function FLOW.driver()
    if MP.lobbyStep == FIG and not MP.ready then return FLOW.cursor end
    return G.selDriver
  end

  function FLOW.inputName(p)
    if PADS.on then return (PADS.nameOf(p.no + 1):gsub("^(.+) Controller", "%1")) end
    if p.no > 0 then return "Controller " .. p.no + 1 end
    return #G.extraSeats() > 0 and "Controller 1" or ""
  end

  -- ===== Schritte =====

  --- Zum Bildschirm step. Jeder faengt dort unbestaetigt an.
  function FLOW.enter(step)
    -- Wurde weitergedrueckt, bevor dieser Spieler bestaetigt hat, faehrt die Figur unter seinem Cursor
    if MP.lobbyStep == FIG and step > FIG and not MP.ready and FLOW.cursor ~= G.selDriver then G.GARAGE.select(FLOW.cursor) end
    if MP.role == "host" and MP.lobbyStep == FIG and step > FIG then
      MP.lobbyStep = step
      for s = 2, 6 do local p = MP.peers[s]; if p and not p.ready then p.drv = MP.freeDriver(p.drv, s) end end
    end
    MP.lobbyStep, MP.ready = step, false
    FLOW.cursor, FLOW.focus, fullSince, askNext, askLeave = G.selDriver, 1, nil, 0, 0
    if step == FIG then byTouch = false end
    for s = 2, 6 do if MP.peers[s] then MP.peers[s].ready = false end end
    if screens[step] and screens[step].enter then screens[step].enter() end
    MP.resetMenuNav(0.15)
    if MP.role == "host" then MP.sendLobbyState() elseif MP.role == "client" then MP.sendClientCfg() end
  end

  local function go(dir)
    local to = steps()[indexOf(MP.lobbyStep) + dir]
    if to then sfx.play("click"); FLOW.enter(to) end
  end

  --- Ist jeder Mensch im Raum bereit? Liefert ja/nein, bereite, alle.
  function FLOW.count()
    local n, all = 0, G.SEATS.people()
    for _, a in ipairs(all) do if a.ready then n = n + 1 end end
    return n >= #all and #all > 0, n, #all
  end

  --- Allein bei der Figurenwahl geht es nicht von selbst weiter: Vielleicht wollen noch andere einsteigen.
  local function waitsForMore(humans) return MP.lobbyStep == FIG and humans < 2 end

  function FLOW.ready(p, on)
    if p.no == 0 and MP.lobbyStep == FIG then byTouch = on and PADS.touchDriver() == 1 end
    p.run(function() p.game.MP.setReady(on) end)
    sfx.play("click")
  end

  --- Der Gastgeber ist bereit und drueckt noch einmal A: weiter. Waehlt noch jemand, fragt die Leiste einmal nach.
  local function hurry()
    if MP.role ~= "host" then return end
    if FLOW.count() or game.time() < askNext then go(1) return end
    askNext = game.time() + ASK
    sfx.play("click")
  end

  --- Raum verlassen. Sind schon andere da, fragt die Zeile unten einmal nach: B ist schnell aus Versehen gedrueckt.
  local function leave()
    if MP.humanCount() < 2 or game.time() < askLeave then MP.leaveRoom() return end
    askLeave = game.time() + ASK
    sfx.play("spin")
  end

  -- ===== Bedienung =====

  function FLOW.finger() return G.fingerSeat() or G.SEATS.me() end

  --- Spieler p steigt aus. Ist er der erste an diesem Geraet, rueckt der naechste nach. Allein verlaesst er den Raum.
  function FLOW.quit(p)
    sfx.play("click")
    if p.no > 0 then p.leave() elseif not G.moveUp(1.0) then leave() end
  end

  --- Tasten von Spieler p
  function FLOW.input(p, l, r, u, d, ok, back, more)
    if not (l or r or u or d or ok or back or more) or not FLOW.on() then return end
    local page, step, isMe = screens[MP.lobbyStep], MP.lobbyStep, p.no == 0
    if page.input(p, l, r, u, d, ok, back, more) then return end
    if step == GAME then
      if back and isMe and MP.role == "host" then go(-1) end
    elseif p.game.MP.ready then
      if back then FLOW.ready(p, false) elseif ok and (isMe or p == G.fingerSeat()) then hurry() end
    elseif ok then FLOW.ready(p, true)
    elseif back then
      -- Weitere Spieler steigen ueber die Eingabewahl aus, nicht mit B: Wer A und B verwechselt, waere sonst gleich weg
      if isMe and step == FIG then leave() elseif isMe and MP.role == "host" then go(-1) end
    end
  end

  local function mine(...) FLOW.input(G.SEATS.me(), ...) end

  function FLOW.barRect() return (MP.lobbyStep == FIG or MP.lobbyStep == GAME and not G.PARTY.tryRoom) and BAR_SLIM or FLOW.BAR end

  local function touch(x, y)
    local tab = G.LOBBY.tabAt(x, y)
    if tab == 1 then leave() return end
    if tab then                                        -- zurueck darf der Gastgeber antippen, nach vorn geht es nur gemeinsam
      local to = steps()[tab - 1]
      if MP.role == "host" and to < MP.lobbyStep then sfx.play("click"); FLOW.enter(to) end
      return
    end
    if G.LOBBY.onOptions(x, y) then
      MP.openOptionsOverlay()
      G.menuTouchDown, G.touchCooldown = true, 0.2
      sfx.play("click")
    elseif MP.lobbyStep ~= GAME and G.KIT.inside(FLOW.barRect(), x, y) then
      -- Auf "Aussehen" und "Mods" bestaetigt der Knopf im eigenen Bereich, die Leiste draengt dort nur
      local p = FLOW.finger()
      if p.game.MP.ready or MP.lobbyStep == FIG or MP.lobbyStep == TEAMS then FLOW.input(p, false, false, false, false, true, false, false) end
    else screens[MP.lobbyStep].touch(x, y) end
  end

  --- Einmal je Bild, solange FLOW.on() gilt
  function FLOW.update(dt, touches, conf, back)
    local page = screens[MP.lobbyStep]
    if page.update and page.update(dt, touches, conf, back) then return end
    if #touches > 0 then
      if not G.menuTouchDown and G.touchCooldown <= 0 then
        G.menuTouchDown, G.touchCooldown = true, 0.05
        touch(touches[1].x, touches[1].y)
      end
    else
      G.menuTouchDown = false
      local l, r, u, d = MP.pollMenuNav(dt)
      mine(l, r, u, d, conf, back, MP.pollMore())
    end
    if not FLOW.on() or MP.lobbyStep == GAME then return end
    local full, _, humans = FLOW.count()
    if not full or waitsForMore(humans) then fullSince = nil return end
    fullSince = fullSince or game.time()
    if MP.role == "host" and game.time() - fullSince >= AUTO then go(1) end
  end

  -- ===== Netz =====

  --- Mitspieler: Der Gastgeber steht bei step. Dazu pruefen, ob er unseren Stand schon kennt.
  function FLOW.follow(step, now)
    step = G.clamp(step, FIG, GAME)
    if MP.lobbyStep ~= step then FLOW.enter(step) return end
    local row = MP.lobbyRows[MP.slot]
    if not row then return end
    if step == FIG and MP.ready and not row.ready then
      for s, o in pairs(MP.lobbyRows) do
        if s ~= MP.slot and o.ready and o.drv == G.selDriver then      -- jemand war schneller
          MP.ready = false
          sfx.play("spin")
          MP.notice(G.KIT.name(G.DRIVERS[o.drv].name) .. " ist schon vergeben", "Nimm eine andere Figur")
          MP.sendClientCfg()
          return
        end
      end
    end
    if (row.ready ~= MP.ready or (step == FIG and row.drv ~= FLOW.driver())) and now - (FLOW.sentAt or 0) > 0.3 then MP.sendClientCfg() end
  end

  --- Gastgeber: Mitspieler p auf Platz s meldet Figur drv und "bereit" fuer Schritt step.
  function FLOW.onConfig(p, s, drv, ready, step, focus)
    p.focus = focus
    p.ready = ready and step == MP.lobbyStep
    if MP.lobbyStep ~= FIG then p.drv = MP.freeDriver(drv, s) return end
    p.drv = G.clamp(drv, 1, #G.DRIVERS)
    if p.ready and FLOW.owner(p.drv, s) then p.ready = false end
  end

  --- Wer hat Figur d schon bestaetigt? Platz ausser except, nil = frei
  function FLOW.owner(d, except)
    for _, a in ipairs(G.SEATS.people()) do if a.slot ~= except and a.ready and a.drv == d then return a.slot end end
  end

  -- ===== Controller kommen und gehen =====

  --- Wie heisst der Fahrer driver an diesem Geraet?
  local function whoIs(driver)
    for _, a in ipairs(G.SEATS.people()) do
      if a.p and a.p.no + 1 == driver then return a.name ~= "" and a.name or "Spieler " .. a.slot end
    end
  end

  if PADS.on then
    function PADS.onEvent(what, e)
      if MP.role ~= "host" and MP.role ~= "client" then return end
      MP.notice(e.name .. (what == "lost" and " ist weg" or " ist wieder da"), whoIs(e.driver) or "")
    end

    --- Taste an einem Controller ohne Fahrer
    function PADS.onFree(e)
      if MP.role ~= "host" and MP.role ~= "client" then return false end
      local list = PADS.list()
      for _, x in ipairs(list) do                      -- einem Fahrer fehlt sein Controller: Dieser hier springt ein
        if x.kind == "pad" and x.driver and not x.connected and whoIs(x.driver) then
          MP.notice(e.name .. " springt ein", whoIs(x.driver))
          PADS.assign(e.id, x.driver)
          return true
        end
      end
      if not FLOW.on() then return false end
      -- Wer bisher nur getippt hat, nimmt jetzt den Controller. Hat er seine Figur schon, ist das hier jemand Neues.
      local first = list[1].driver == 1 and not (byTouch and PADS.touchMay())
      if MP.lobbyStep == FIG then
        if byTouch and list[1].driver == 1 then PADS.assign("touch", 1) end      -- geht nicht am Fernseher
        return false
      end
      if first then return false end
      MP.notice("Neue Spieler steigen bei „Figur“ ein", "Der Gastgeber geht mit B zurück")
      return true
    end
  end

  -- ===== Rahmen: Reiter, Leiste, Hinweise =====

  function FLOW.tabs()
    local names = { "‹ Verlassen" }
    for i, s in ipairs(steps()) do names[i + 1] = i .. "  " .. TAB[s] end
    return names, (616 - 8 * (#names - 1)) / #names
  end

  local function barText()
    local full, n, humans = FLOW.count()
    local again = G.IN.hint("Nochmal A", "Nochmal Enter", "Nochmal tippen")
    if game.time() < askNext then return "Es wählt noch jemand. " .. again .. ": trotzdem weiter", true end
    if full and waitsForMore(humans) then
      return MP.role == "host" and G.IN.hint("A  ", "Enter  ", "") .. "Allein weiter ›   oder auf andere warten" or "Bereit", true
    end
    if full then return "Alle bereit, weiter geht's!", true end
    local count = humans > 1 and n .. " von " .. humans .. " bereit" or ""
    if MP.ready then return count .. (MP.role == "host" and "" or ", gleich geht es weiter"), false end
    local title = MP.lobbyStep == FIG and G.PARTY.tryRoom and "Wer spielt mit?" or TITLE[MP.lobbyStep]
    return title .. (count ~= "" and "   ·   " .. count or ""), false
  end

  local function drawBar(now)
    local KIT, r = G.KIT, FLOW.barRect()
    local txt, lit = barText()
    KIT.panel(r.x, r.y, r.w, r.h, 8, lit and KIT.AMBER_DK or KIT.PANEL, lit and 255 or 225)
    if lit then
      local part = fullSince and G.clamp((now - fullSince) / AUTO, 0.04, 1) or 1
      KIT.panel(r.x, r.y, math.max(16, r.w * part), r.h - 3, 8, KIT.YELLOW)
    end
    KIT.title(r.x + r.w / 2, r.y + 7, KIT.fit(txt, 11, r.w - 16), 11, lit and KIT.INK or KIT.WHITE, nil, 0.5)
  end

  function FLOW.draw(now)
    local KIT, page = G.KIT, screens[MP.lobbyStep]
    KIT.backdrop("ui_lobby", 90)
    local own = page.draw(now)                         -- true = ein Unterbildschirm, der alles selbst zeichnet
    if own then return end
    local names, w = FLOW.tabs()
    KIT.tabs(names, indexOf(MP.lobbyStep) + 1, nil, w)
    if MP.lobbyStep ~= GAME then drawBar(now) end
    local hint = now < askLeave and (MP.role == "host" and "Dann ist der Raum für alle zu. " or "") .. G.IN.hint("Nochmal B", "Nochmal Rücktaste", "Nochmal tippen") .. ": wirklich verlassen"
      or page.hint and page.hint() or ""
    KIT.text(14, 314, KIT.fit(hint, 7.5, 516), 7.5, now < askLeave and KIT.YELLOW or KIT.WHITE)
    G.LOBBY.drawOptions()
  end
end
