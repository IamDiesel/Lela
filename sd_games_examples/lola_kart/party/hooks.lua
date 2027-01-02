-- Lola-Kart 3D · Pfotenparty: Verbindung zum uebrigen Spiel
--
-- Die Party haengt sich nur ein, statt Physik, Menue und WLAN umzuschreiben: Sie umhuellt wenige Funktionen und
-- gibt ausserhalb der Party alles unveraendert weiter. Laden ganz am Ende von main.lua.
return function(G)
  local PARTY, MP = G.PARTY, G.MP
  local held, heldK = false, 0

  --- Klaenge zu den Meldungen eines Minispiels; nur was hier jemanden betrifft.
  local SOUND = { flap = "hop", oops = "spin", ok = "click", win = "cheer", fall = "boo", hiss = "hiss", bump = "bump",
                  spin = "glider", tick = "click", go = "lap", purr = "trick" }
  function PARTY.playEvents(run)
    local ev = run.st.events
    for i = 1, #ev do
      local name = SOUND[ev[i][2]]
      if name then sfx.play(name) end
      ev[i] = nil
    end
  end

  --- Welches Minispiel bedient der eigene Spieler gerade? nil = keins
  local function playing()
    local S, b = PARTY.S, PARTY.on and PARTY.GATE.busy and PARTY.GATE.busy[MP.localSlot()]
    if PARTY.practising() then return PARTY.GAME[PARTY.practising()] end
    if G.state == "race" then return b and b.run.def or nil end
    return S and S.phase == "game" and PARTY.GAME[S.game] or nil
  end
  PARTY.playing = playing                                 -- core/pads.lua: dann gilt die Belegung der Minispiele

  --- Spiele mit vier Knoepfen. Bits wie in games.lua: 1 Sprung, 2 und 4 Angriffe, 8 Block. Controller: Sprung A oder R1, Angriffe
  --- X und Y, Block B oder L2; mit core/pads.lua steht die eigene Belegung schon auf A, X, Y und B.
  --- Ohne Controller: Leertaste, Item-Taste (oder X), C und V.
  --- letters (def.letters): Es zaehlt der Buchstabe auf der Taste, auf der Tastatur X, Y, A, B oder 1 bis 4 von links. Bit 16 =
  --- irgendeine andere Taste.
  local LETTER = { x = 2, y = 4, a = 1, b = 8, ["1"] = 2, ["2"] = 4, ["3"] = 1, ["4"] = 8 }
  local function keyBits(letters)
    local p = input.pad and input.pad() or 0
    if letters then
      if p & 255 ~= 0 then return p & 1 | (p & 4) >> 1 | (p & 8) >> 1 | (p & 2) << 2 | (p & 240 ~= 0 and 16 or 0) end
      if MP.hasPad and input.pad then return 0 end
      return LETTER[input.key and input.key() or ""] or input.jump() and 16 or 0
    end
    if p & 255 ~= 0 then return (p & 33 ~= 0 and 1 or 0) | (p & 4) >> 1 | (p & 8) >> 1 | (p & 66 ~= 0 and 8 or 0) end
    if MP.hasPad and input.pad then return 0 end
    local key = input.key and input.key() or ""
    return (input.jump() and 1 or 0) | ((key == "x" or input.item and input.item()) and 2 or 0) | (key == "c" and 4 or 0) | (key == "v" and 8 or 0)
  end

  --- Eingabe des eigenen Spielers. Touch: siehe touch.lua, ausserhalb der Spiele zaehlt jede Beruehrung.
  local function readPad()
    local def = playing()
    -- Im Spiel zaehlt nur der Touch-Spieler (core/input.lua), dazwischen der Finger fuer ihn oder sonst fuer den ersten Fahrer
    local touches = def and G.IN.touches or G.fingerSeat() and {} or input.touches()
    local a = (input.confirm_pressed or input.jump_pressed)() or false
    -- Im Minispiel zaehlt die Aktionstaste, solange sie gehalten wird (Schleichen, Rennen)
    if def and G.PADS.on and MP.hasPad then a = input.pad() & 1 ~= 0 or (a and input.source() == "keyboard") end
    local x = (input.right() and 1 or 0) - (input.left() and 1 or 0)
    local y = (input.down() and 1 or 0) - (input.up() and 1 or 0)
    if x == 0 and input.steer_axis then x = input.steer_axis() or 0 end
    local pad = { a = a, x = x, y = y }
    local S = PARTY.S
    if def and def.buttons and #touches == 0 then pad.k = keyBits(def.letters) end
    if #touches == 0 then PARTY.TOUCH.release()
    elseif def then
      local ta, tx, ty, bits = PARTY.TOUCH.read(def, touches)
      pad.k = def.buttons and bits
      pad.touch, pad.a = true, pad.a or ta
      if tx ~= 0 or ty ~= 0 then pad.x, pad.y = tx, ty end
    else
      pad.touch, pad.a = true, true
      if S and not held then pad.card = PARTY.choiceAt(S, touches[1].x, touches[1].y) end
    end
    pad.press = pad.a and not held
    held = pad.a
    pad.hit, heldK = (pad.k or 0) & ~heldK, pad.k or 0
    return pad
  end

  --- Eingaben aller Menschen, nach Plaetzen
  --- idle = der eigene Spieler ist gerade in den Optionen
  local function gatherPads(idle)
    local pads = PARTY.remotePads and PARTY.remotePads() or {}
    pads[MP.localSlot()] = idle and { a = false, press = false, x = 0, y = 0, k = 0, hit = 0 } or readPad()
    return pads
  end

  local TV_GONE, TV_BACK = 10, 5                          -- Sekunden
  local aspect, tvLost = nil, false
  --- Faellt der Fernseher aus oder kommt er wieder, aendert sich die Form des Bilds. Ein gemeinsames Spiel wartet dann:
  --- erst auf den Fernseher, danach noch, bis er wieder etwas zeigt.
  local function watchScreen(S)
    local now = gfx.screen_aspect and gfx.screen_aspect() or 0
    if aspect and now ~= aspect then
      tvLost = not tvLost and S.phase == "game"
      PARTY.holdGame(tvLost and TV_GONE or TV_BACK)
    end
    aspect = now
  end

  --- Party verlassen: Zurueck-Taste oder Knopf oben rechts, zweimal. Nicht mitten im Spiel, da wird wild gedrueckt.
  local backWas, tapWas = true, true
  local function askQuit(S, touches)
    local back, tap = input.back_pressed and input.back_pressed() or false, #touches > 0
    local q, hit = PARTY.QUIT, back and not backWas
    if tap and not tapWas and S.phase ~= "game" then
      local x = PARTY.quitAsk and 440 or q.x - 6
      if touches[1].x >= x and touches[1].y <= q.y + q.h + 10 then hit, held = true, true end
    end
    backWas, tapWas = back, tap
    if PARTY.quitAsk and game.time() > PARTY.quitAsk then PARTY.quitAsk = nil end
    if not hit or S.phase == "game" then return false end
    sfx.play("click")
    if PARTY.quitAsk then
      PARTY.quitAsk = nil
      if PARTY.trying() and MP.role == "host" then PARTY.endTry() else MP.returnToMainMenu() end
      return true
    end
    PARTY.quitAsk = game.time() + 2.5
    return false
  end

  --- Neu gedrueckte Tasten der Menues: Auswaehlen, Zurueck, Start
  local function menuEdges()
    local conf = (input.confirm_pressed or input.jump_pressed)()
    local back = input.back_pressed and input.back_pressed() or false
    local start = input.start_pressed and input.start_pressed() or false
    local c, b, s = conf and not MP.prevConf, back and not MP.prevBack, start and not MP.prevStart
    MP.prevConf, MP.prevBack, MP.prevStart = conf, back, start
    return c, b, s
  end

  --- Optionen in der laufenden Party: Start-Taste oder Menueknopf. true = sie sind offen, das Spiel bekommt keine Eingaben.
  local function partyOptions(touches, dt)
    local confEdge, backEdge, startEdge = menuEdges()
    if startEdge then
      if MP.menuQuitConfirm then MP.menuQuitConfirm, MP.overlayPage = false, "root" else MP.openOptionsOverlay() end
      sfx.play("click")
    elseif MP.menuQuitConfirm then MP.updateMenuSystemOverlay(dt, touches, confEdge, backEdge)
    else return false end
    held, backWas, tapWas = true, true, true               -- was hier gedrueckt wurde, gilt danach nicht noch einmal
    PARTY.TOUCH.release()
    return true
  end

  local rosterBase = G.drawRoster
  --- Im Rennen fahren genau die Partygaeste, in derselben Reihenfolge
  function G.drawRoster()
    if not PARTY.on then return rosterBase() end
    local out = {}
    for s, f in ipairs(PARTY.S.field) do out[s] = f.drv end
    return out
  end

  local gridBase = G.PHYS.drawGrid
  --- Startplaetze lost die Party jedes Mal neu aus
  function G.PHYS.drawGrid(entries)
    if not PARTY.on then return gridBase(entries) end
    local n, grid = #entries, {}
    for i = 1, n do grid[i] = i end
    for i = n, 2, -1 do local j = PARTY.S.rng(1, i); grid[i], grid[j] = grid[j], grid[i] end
    return grid
  end

  local builtFor                                         -- Startwert und Regel, fuer die Tore und Co. gerade stehen
  --- Tore und Regel des Rennens aufbauen.
  local function buildRace()
    local S, rule = PARTY.S, PARTY.rule()
    builtFor = tostring(S.gateSeed) .. "/" .. (S.rule or 0)
    PARTY.GATE.begin()
    G.WEAR.start(false)
    if rule and rule.start then rule.start() end
  end
  --- Mitspieler: Kam der Stand des Gastgebers erst nach dem Startsignal, stehen die Tore falsch. Dann noch einmal.
  function PARTY.checkRace()
    local S = PARTY.S
    if S.phase == "race" and (G.state == "race" or G.state == "countdown" or G.state == "intro")
      and builtFor ~= tostring(S.gateSeed) .. "/" .. (S.rule or 0) then buildRace() end
  end

  local startBase = G.PHYS.startRace
  function G.PHYS.startRace()
    if PARTY.on then
      PARTY.freeScreens()
      G.sprGate = G.sprGate or gfx.load_sprite("sprites/prop_party_gate.png")
      G.sprGatePin = G.sprGatePin or gfx.load_sprite("sprites/prop_party_pin.png")
      G.sprPotato = G.sprPotato or gfx.load_sprite("sprites/prop_party_potato.png")
    end
    startBase()
    if PARTY.on then
      PARTY.S.phase = "race"
      buildRace()
    end
  end

  local finishBase = G.UI.enterRaceFinish
  function G.UI.enterRaceFinish(list)
    if PARTY.on then PARTY.raceDone(list or G.computeSortedRaceRanks()) else finishBase(list) end
  end

  local menuBase = MP.returnToMainMenu
  function MP.returnToMainMenu(...)
    if PARTY.on then PARTY.stop() end
    return menuBase(...)
  end

  -- Tore, Kartoffel und Leckerlis liegen auf der Strecke: zusammen mit den Hupwellen zeichnen, einmal je Spielerbild
  local wavesBase, viewBase = G.FX.drawHornWaves3D, G.R3D.drawWorld3DForRacer
  local viewSlot = nil
  --- Breite des einzelnen Rennbilds: auf breiten Schirmen mehr als G.W, gerechnet wie l_r3d_render in LelaHostEngine.cpp
  local function pictureW()
    local wide = gfx.screen_aspect and gfx.screen_aspect() or 0
    return wide > 1.96 and math.min(math.floor(G.H * wide + 0.5), 760) or G.W
  end
  function G.R3D.drawWorld3DForRacer(racer, cam, split, slot)
    viewSlot = slot
    -- Beim Zuschauen (geteilt gezeichnet, aber ohne Fenster) und in der Pause fehlt das Torspiel im Bild
    if PARTY.on and G.state == "race" and not MP.paused and (G.inSplit or not split) then
      PARTY.GATE.cover(slot, G.inSplit and G.splitW or pictureW(), G.inSplit and G.splitH or G.H)
    end
    viewBase(racer, cam, split, slot)
    viewSlot = nil
  end
  function G.FX.drawHornWaves3D(py)
    wavesBase(py)
    if not PARTY.on then return end
    PARTY.GATE.world(py, viewSlot or MP.localSlot())
    local rule = PARTY.rule()
    if rule and rule.world then rule.world(py) end
  end

  -- Am Fernseher bekommt jedes Fenster sein eigenes Tor
  --- Ansage fuer einen Fahrer, nil = gerade nichts zu sagen. Das nahe Tor geht vor, dann die laufende Regel.
  function PARTY.notice(slot)
    if not PARTY.on or G.state ~= "race" then return nil end
    local rule = PARTY.rule()
    return PARTY.GATE.notice(slot) or rule and rule.notice and rule.notice(slot) or nil
  end

  local splitDrawn = false
  local frameBase = G.SPLITHUD.frame
  function G.SPLITHUD.frame(views, cells, width)
    G.inSplitFrame = true
    frameBase(views, cells, width)
    G.inSplitFrame = false
    if not PARTY.on then return end
    splitDrawn = true
    if G.state ~= "race" then return end
    local rule = PARTY.rule()
    for i, slot in ipairs(views) do
      local x, y, w, h = G.SPLITHUD.cellRect(cells, i, width)
      if rule and rule.hud then rule.hud(slot, x, y, w, h) end
      PARTY.GATE.draw(slot, x, y, w, h)
    end
  end

  local updateBase, drawBase, initBase = on_update, on_draw, on_init
  function on_init()
    initBase()
    PARTY.loadSettings()
  end

  function on_update(dt)
    if G.state == "party" then
      G.touchCooldown = math.max(0, G.touchCooldown - dt)
      G.LOADER.pump()
      local touches = input.touches()
      G.IN.pollFrame(touches)
      MP.pollNet(dt)
      if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
      local S = PARTY.S
      if not S then
        local confEdge, backEdge, startEdge = menuEdges()
        if G.NAMEPAD.on or PARTY.guideOpen or MP.menuQuitConfirm then PARTY.holdSetup() end
        if G.NAMEPAD.on then G.NAMEPAD.update(dt, touches, confEdge, backEdge)
        elseif PARTY.guideOpen then PARTY.updateGuide(dt, touches, confEdge, backEdge, readPad())
        elseif startEdge and MP.menuQuitConfirm then MP.menuQuitConfirm = false; sfx.play("click")
        elseif MP.menuQuitConfirm then MP.updateMenuSystemOverlay(dt, touches, confEdge, backEdge)
        elseif startEdge then MP.openOptionsOverlay(); sfx.play("click")
        else PARTY.updateSetup(dt, touches, confEdge, backEdge) end
        held = true
        return
      end
      for _, cf in ipairs(G.confetti or {}) do
        cf.y = cf.y + cf.vy * dt
        if cf.y > G.H then cf.y, cf.x = -6, math.random(20, G.W - 20) end
      end
      local options = partyOptions(touches, dt)
      if not options and not G.isSeat and askQuit(S, touches) then return end
      local pads = gatherPads(options)
      if PARTY.isHost() then
        watchScreen(S)
        if not options or MP.hasCompany() then PARTY.advance(pads, dt) end      -- ohne andere Geraete wartet die Party
      elseif S.run and not S.hold then PARTY.updateGame(S.run, {}, dt) end
      if PARTY.on then PARTY.linkUpdate(dt, pads[MP.localSlot()]) end
      if PARTY.on and S.run and S.phase == "game" then PARTY.playEvents(S.run) end
      return
    end
    updateBase(dt)
    if PARTY.on and G.state == "race" and not (MP.paused and MP.stopsTime()) then
      PARTY.GATE.update(gatherPads(), dt)
      local rule = PARTY.rule()
      if rule and rule.update then rule.update(dt) end
    end
    if PARTY.on and G.state ~= "party" then PARTY.linkUpdate(dt) end
  end

  function on_draw()
    if G.state == "party" then
      if gfx.begin_ui then gfx.begin_ui(0) end
      PARTY.draw()
      if PARTY.S and MP.menuQuitConfirm then G.OVERLAY.options(false) end
      G.OVERLAY.toast(game.time())
      G.IN.drawOffer()
      return
    end
    splitDrawn = false
    if PARTY.isWheel() and not MP.paused and (G.state == "race" or G.state == "countdown" or G.state == "intro") then PARTY.drawWheel()
    else drawBase() end
    if PARTY.on and G.state == "race" and not MP.paused and not splitDrawn then
      local slot, rule = G.soloView or MP.localSlot(), PARTY.rule()      -- soloView: siehe drawAlone in main.lua
      local n = PARTY.notice(slot)
      if n then G.SPLITHUD.plate(n.txt, 0, 290, G.W, 300, 12, n.col, n.lit) end
      if rule and rule.hud then rule.hud(slot, 0, 0, G.W, G.H) end
      PARTY.GATE.draw(slot, 0, 0, G.W, G.H)
    end
  end
end
