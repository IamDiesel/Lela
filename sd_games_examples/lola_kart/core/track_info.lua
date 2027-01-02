-- Lola-Kart 3D · Streckentafel vor dem Rennen: Was gibt es auf dieser Strecke, was ist gut, was schlecht?
--
-- Sie liegt ueber der Streckenvorstellung (G.state = "intro"). Ab Werk kommt sie nur, wenn die Strecke auf diesem Geraet neu
-- ist. Wer allein faehrt, startet mit einem Knopfdruck. Zu mehreren meldet sich jeder bereit; los geht es, wenn alle bereit
-- sind, wenn der Gastgeber ein zweites Mal drueckt oder nach LIMIT Sekunden.
-- In der Pfotenparty gibt es keine eigene Tafel, dort stehen die Karten auf der Seite vor dem Rennen (party/screens.lua).
--
-- WLAN: Jedes Geraet meldet dem Gastgeber, ob es die Tafel braucht und ob sein Fahrer bereit ist (TINFO). Der Gastgeber
-- antwortet mit dem gemeinsamen Stand. Kommt die Tafel, sehen sie alle. Inhalt: data/track_info.lua, Bild: render/track_info.lua
--
--   INFO.on          liegt die Tafel gerade ueber dem Bild?
--   INFO.canOpen()   darf man sie waehrend des Kameraflugs aufrufen?
return function(G)
  local MP, PHYS = G.MP, G.PHYS
  local DATA = game.load_module("data/track_info.lua")
  local INFO = { on = false, NAMES = { "Nur neue", "Immer", "Aus" }, mask = 0 }
  G.INFO = INFO
  INFO.SIGNS, INFO.TRACKS = DATA.SIGNS, DATA.TRACKS
  local NEW, ALWAYS, OFF = 1, 2, 3
  local LIMIT, TX = 20, 0.25                       -- Sekunden bis zum Start; Abstand der Meldungen
  local SIGNS_T = 2.2                              -- geteiltes Bild: so lange sieht danach jeder noch sein Schild

  INFO.mode = G.clamp(game.load_kv("tinfo", NEW), NEW, OFF)
  local seen = game.load_kv("tinfo_seen", 0)       -- ein Bit je Strecke
  local want, done, held, ready = false, false, true, false
  local t, readyAt, txAt, openT, allAt = 0, 0, 0, 0, nil
  local reading = false                            -- lag die Tafel zuletzt in der Pause offen?

  function INFO.label() return INFO.NAMES[INFO.mode] end
  function INFO.cycle(dir)
    INFO.mode = (INFO.mode - 1 + (dir or 1)) % #INFO.NAMES + 1
    game.save_kv("tinfo", INFO.mode)
  end

  function INFO.knows(track) return seen >> (track - 1) & 1 == 1 end
  local function remember(track)
    if INFO.knows(track) or G.isSeat then return end
    seen = seen | 1 << (track - 1)
    game.save_kv("tinfo_seen", seen)
  end

  local function party() return G.PARTY ~= nil and G.PARTY.on end
  local function seq() return MP.role == "client" and (MP.lastStartSeq or 0) or MP.raceSeq or 0 end

  --- Plaetze aller Menschen im Rennen
  function INFO.humans()
    local out = {}
    for s, r in ipairs(G.racers) do if r.isPlayer or r.isRemote then out[#out + 1] = s end end
    return out
  end
  function INFO.isReady(slot) return INFO.mask >> (slot - 1) & 1 == 1 end
  function INFO.timeLeft() return math.max(0, math.ceil(LIMIT - t)) end

  -- ===== Auf und zu =====

  local function open()
    if INFO.on or done or party() or not INFO.TRACKS[G.trackIdx] then return end
    G.state, G.introTimer, G.cam3dReady = "intro", 0, false
    local views = G.splitViews()
    INFO.views = G.isSplit(views) and views or nil      -- so liegen die Fenster gleich nach der Tafel
    INFO.on, INFO.mask, t, held, ready, openT = true, 0, 0, true, false, game.time()
    readyAt, txAt, allAt = 0, 0, nil
    G.cdWaitTimer, G.mpReadyPeers = 0, {}
  end

  local function sendState(on)
    MP.sendToHostOrAll(string.format("LKM|TINFO|%d|%d|%d|%.1f", seq(), on and 1 or 0, INFO.mask, t))
  end

  local function close()
    if not INFO.on then return end
    INFO.on, want, done = false, false, true
    remember(G.trackIdx)
    if MP.active and MP.role == "host" then for _ = 1, 3 do sendState(false) end end
    INFO.free()
    G.menuTouchDown, G.touchCooldown, G.introTouchHeld = true, 0.2, true
    G.inItemEdge, G.inDriftEdge = false, false
    sfx.play("click")
    if G.isSplit(G.splitViews()) then G.introTimer = math.max(0, G.introDur - SIGNS_T) return end
    G.cam3dReady = false
    PHYS.finishIntro()
  end

  --- Aufruf waehrend des Kameraflugs, nicht im geteilten Bild: Dort sucht jeder mit den Tasten sein Fenster.
  function INFO.canOpen()
    return G.state == "intro" and not INFO.on and not done and not party() and INFO.TRACKS[G.trackIdx] ~= nil and not G.isSplit(G.splitViews())
  end

  INFO.OPEN_HIT = { x = 0, y = 286, w = 250, h = 46 }      -- Tippflaeche um "Was gibt's hier?"

  -- ===== Eingaben =====

  --- Hat der Fahrer dieses Spiels gerade frisch gedrueckt? Irgendeine Taste oder ein Tipp aufs Bild
  local function pressed(touches, conf)
    local pad = input.pad and input.pad() or 0
    local tap = touches and #touches > 0 and not G.fingerSeat()      -- spielt ein anderer mit Touch, meint der Tipp ihn
    local down = pad & 0xFF ~= 0 or tap or conf or (input.confirm_pressed or input.jump_pressed)()
    local edge = down and not held
    held = down
    return edge
  end

  local startBase, introBase = PHYS.startRace, PHYS.updateIntro
  function PHYS.startRace(...)
    INFO.on, done, ready, INFO.mask, INFO.page = false, false, false, 0, nil
    INFO.free()
    startBase(...)
    if party() then want = false remember(G.trackIdx) return end
    want = not G.isSeat and (INFO.mode == ALWAYS or INFO.mode == NEW and not INFO.knows(G.trackIdx))
    if want then open() end
  end

  function PHYS.updateIntro(dt, touches, conf)
    if not INFO.on then
      if INFO.canOpen() and G.introTimer >= 0.25 then
        local p = touches and touches[1]
        local tap = p and not G.introTouchHeld and G.KIT.inside(INFO.OPEN_HIT, p.x, p.y)
        if tap or G.inCallEdge and not p then want = true open() sfx.play("click") return end
      end
      return introBase(dt, touches, conf)
    end
    if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
    t = t + dt
    G.introTimer = G.introDur * (0.45 - 0.45 * math.cos((game.time() - openT) * 0.35))      -- die Kamera pendelt langsam hin und her
    if MP.paused then touches, held = nil, true end      -- im WLAN laeuft die Zeit weiter, die Tasten gehoeren dem Pausenmenue
    local humans, press = INFO.humans(), pressed(touches, conf) and t > 0.5 and not MP.paused
    if #humans < 2 then if press then close() end return end
    if press and not ready then
      ready, readyAt, txAt = true, t, 0
      sfx.play("click")
      INFO.mask = INFO.mask | 1 << (MP.localSlot() - 1)
    elseif press and MP.role ~= "client" and t > readyAt + 1 then close() return end
    if MP.role == "client" then
      if t > LIMIT + 4 then close() end            -- der Gastgeber meldet sich nicht mehr
      return
    end
    local all = true
    for _, s in ipairs(humans) do all = all and INFO.isReady(s) end
    allAt = all and (allAt or t) or nil
    if allAt and t > allAt + 0.6 or t >= LIMIT then close() end
  end

  -- ===== WLAN =====

  local pollBase = MP.pollNet
  function MP.pollNet(dt)
    pollBase(dt)
    if INFO.on and G.state ~= "intro" then INFO.on = false INFO.free() end
    if reading and not INFO.paused() then INFO.free() end
    reading = INFO.paused()
    if not MP.active or party() or not (G.state == "intro" or G.state == "countdown" and not G.cdSyncReady) then return end
    txAt = txAt - dt
    if txAt > 0 then return end
    txAt = TX
    if MP.role == "host" then if INFO.on then sendState(true) end
    elseif MP.role == "client" and (want or INFO.on) then
      net.send(MP.hostIp, MP.PORT, string.format("LKM|TINFO|%d|%d|%d|%d", seq(), MP.slot, want and 1 or 0, INFO.on and ready and 1 or 0))
    end
  end

  --- Paket von core/mp.lua, f = Felder
  function INFO.receive(f)
    if tonumber(f[3]) ~= seq() or party() then return end
    local waiting = G.state == "intro" or G.state == "countdown" and not G.cdSyncReady
    if MP.role == "host" then
      local slot = tonumber(f[4]) or 0
      if done or not waiting then sendState(false) return end
      if f[5] == "1" then open() end
      if INFO.on and f[6] == "1" and slot >= 2 and slot <= 6 then INFO.mask = INFO.mask | 1 << (slot - 1) end
    elseif MP.role == "client" then
      if f[4] ~= "1" then close() done = true return end
      if waiting then open() end
      if INFO.on then INFO.mask, t = (tonumber(f[5]) or 0) | (ready and 1 << (MP.slot - 1) or 0), tonumber(f[6]) or t end
    end
  end

  -- ===== Pause und Einstellung =====

  local itemsBase, execBase, updateBase = MP.getPauseItems, MP.execPauseAction, MP.updatePauseMenu
  function MP.getPauseItems()
    local items = itemsBase()
    if (MP.overlayPage or "root") == "root" and INFO.TRACKS[G.trackIdx] then
      table.insert(items, 2, { id = "tinfo_show", kind = "sub", label = "Strecken-Info" })
    end
    return items
  end
  G.SET.add("race", { id = "tinfo", label = "Strecken-Info", hint = "Erklärt vor dem Start, was auf der Strecke wartet",
    value = INFO.label, press = INFO.cycle })
  function MP.execPauseAction(act, dir)
    if act ~= "tinfo_show" then return execBase(act, dir) end
    MP.overlayPage, held = "tinfo", true
    sfx.play("click")
    return act
  end
  function INFO.paused() return MP.paused and MP.overlayPage == "tinfo" end
  function MP.updatePauseMenu(dt, touches, conf, back)
    if not INFO.paused() then return updateBase(dt, touches, conf, back) end
    if not (pressed(touches, conf) or back) then return nil end
    MP.overlayPage, MP.pauseFocus = "root", 2
    MP.resetMenuNav(0.12)
    INFO.free()
    G.menuTouchDown, G.touchCooldown = true, 0.2
    sfx.play("click")
    return "tinfo"
  end
end
