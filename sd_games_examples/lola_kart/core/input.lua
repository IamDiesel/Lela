return function(G)
  local IN = {}
  G.IN = IN

  -- Tastenbits aus input.pad() (nur Android/Linux mit aktueller App; auf dem Tab5 gibt es kein Pad)
  local PAD_A, PAD_B, PAD_X, PAD_Y, PAD_L1, PAD_R1, PAD_L2, PAD_R2 = 1, 2, 4, 8, 16, 32, 64, 128
  local GAS_BITS, BRAKE_BITS = PAD_A | PAD_R2, PAD_B
  local DRIFT_BITS, ITEM_BITS = PAD_R1, PAD_X | PAD_L1

  local CALL_BITS = PAD_L2 | PAD_Y    -- Miau! Oeffnet auch Tore und Tueren (siehe core/fun.lua)
  local CALL_ZONE = { x = 262, y = 176, w = 116, h = 104 }   -- Touch: Tipp aufs eigene Kart

  IN.padApi    = (input.pad ~= nil)   -- kann die App einzelne Controller-Tasten melden?
  IN.device    = nil                  -- "pad" oder "touch": womit Fahrer 1 gerade spielt
  IN.manualGas = false                -- gibt der Fahrer gerade selbst Gas?
  G.inGas, G.inGasEdge = true, false

  -- Nur Tab5: Tastatur und Bildlage. Beides gilt nur im Spiel; danach zaehlt wieder die Einstellung von
  -- Lela OS. Wahl 1 laesst diese auch im Spiel stehen.
  IN.TAB5 = {
    kbd  = { key = "kbmode", names = { "Wie Lela OS", "An", "Aus" }, args = { -1, 1, 0 }, set = game.keyboard_mode },
    turn = { key = "turnmode", names = { "Wie Lela OS", "Automatisch", "Normal", "Gedreht" }, args = { -1, 0, 1, 2 }, set = game.screen_turn },
  }

  local function applyTab5(o) if o.set then o.set(o.args[o.sel]) end end

  function IN.loadTab5()
    for _, o in pairs(IN.TAB5) do
      o.sel = G.clamp(game.load_kv(o.key, 1), 1, #o.names)
      applyTab5(o)
    end
  end

  function IN.cycleTab5(o, dir)
    o.sel = (o.sel - 1 + (dir or 1)) % #o.names + 1
    game.save_kv(o.key, o.sel)
    applyTab5(o)
  end

  --- Bedienhinweis passend zum zuletzt benutzten Geraet.
  function IN.hint(pad, keys, touch)
    if G.MP.hasPad then return pad end
    return IN.usesKeys() and keys or touch
  end

  -- Tastatur gilt als benutzt, bis wieder jemand tippt
  function IN.usesKeys() return IN.keysAt ~= nil and IN.keysAt > (G.MP.lastTouchAt or 0) end

  --- Spielt Fahrer 1 mit Controller oder mit Touch? Wem Touch gehoert, weiss core/pads.lua. Ohne diese Auskunft (Linux, alte
  -- App) gilt ein verbundener Controller, bis jemand mit IN.useTouch() wechselt; der naechste Druck holt ihn zurueck.
  local function pickDevice(hasPad, padUsed)
    if G.PADS.on then IN.device = G.PADS.touchDriver() == 1 and "touch" or "pad"
    elseif not hasPad then IN.device = "touch"
    elseif padUsed or IN.device ~= "touch" or not IN.hadPad then IN.device = "pad" end
    IN.hadPad = hasPad
    return IN.device
  end

  -- ===== Mit Touch weiterfahren =====
  -- Faehrt ein Controller, tut ein Tipp ins Bild nichts. Spielt sonst niemand an diesem Geraet, fragt er, ob es mit Touch
  -- weitergehen soll, und erst der zweite Tipp wechselt. Ist der Controller weg, steht dafuer ein Knopf da.

  local OFFER, OFFER_T = { x = 215, y = 112, w = 210, h = 30 }, 3.0
  local offerTill, tapHeld = 0, false

  local function playing()
    return (G.state == "race" or G.state == "countdown" or G.PARTY and G.PARTY.playing and G.PARTY.playing() ~= nil)
      and not G.MP.paused and not G.MP.menuQuitConfirm and not G.NAMEPAD.on and not G.FIN.active
  end

  --- "lost" = Controller weg, "ask" = es wurde schon einmal getippt, "quiet" = ein Tipp wuerde fragen, nil = kein Wechsel
  local function offer()
    if IN.device ~= "pad" or not playing() or not G.PADS.touchMay() or G.fingerSeat() then return nil end
    if G.PADS.lost(1) then return "lost" end
    if #G.extraSeats() > 0 then return nil end
    return game.time() < offerTill and "ask" or "quiet"
  end

  --- Fahrer 1 spielt ab jetzt mit Touch, bis er wieder eine Taste drueckt.
  function IN.useTouch()
    for _, e in ipairs(G.PADS.list()) do if e.kind == "pad" and e.driver == 1 then G.PADS.release(e.id) end end
    IN.device, offerTill = "touch", 0
  end

  --- Beruehrungen, die beim Spielen zaehlen: nur die des Touch-Spielers.
  local function playTouches(touches)
    local tap = #touches > 0 and not tapHeld
    tapHeld = #touches > 0
    if IN.device == "touch" then
      if IN.switching then IN.switching = tapHeld return {} end      -- der Finger vom Wechsel lenkt noch nicht
      return touches
    end
    local what = tap and offer()
    if what == "quiet" then offerTill = game.time() + OFFER_T
    elseif what == "ask" or what == "lost" and G.KIT.inside(OFFER, touches[1].x, touches[1].y) then
      IN.useTouch()
      IN.switching = true
      sfx.play("click")
    end
    return {}
  end

  --- Ganz zuletzt gezeichnet, ueber jedem Bild
  function IN.drawOffer()
    local what = offer()
    if what ~= "ask" and what ~= "lost" then return end
    G.KIT.button(OFFER, "Mit Touch weiterfahren", 11, G.KIT.YELLOW, G.KIT.AMBER_DK, G.KIT.INK)
    G.KIT.title(320, OFFER.y - 13, what == "lost" and "Controller ist weg" or "Noch einmal tippen", 9, G.KIT.WHITE, G.KIT.INK, 0.5)
  end

  -- Teilen sich mehrere das Bild auf dem Handy, ist die Neigung zunaechst aus: Der Touch-Spieler wuerde den anderen das Bild
  -- wegkippen. Wer sie dann einschaltet, schaltet sie nur fuer diese Runde ein, die gespeicherte Einstellung bleibt.
  local tiltShared = false
  local function shared() return #G.phoneViews() >= 2 end
  function IN.tiltOn() if shared() then return tiltShared end return G.imuOn end
  function IN.toggleTilt()
    if shared() then tiltShared = not tiltShared return end
    G.imuOn = not G.imuOn
    game.save_kv("imu", G.imuOn and 1 or 0)
  end

  -- Knopf "Nullen" ueber der Bremse; das Trefferfeld ist groesser als das Bild
  IN.ZERO_BTN = { x = 10, y = 146, w = 76, h = 26 }
  local ZERO_HIT = { x = 0, y = 138, w = 96, h = 38 }

  --- Gibt es den Knopf gerade? Nur, wenn die Neigung lenkt.
  function IN.canZero()
    return IN.tilting and (G.state == "race" or G.state == "countdown") and not G.MP.paused
      and not G.FIN.active and not G.MP.hideTouchButtons()
  end

  --- Die jetzige Haltung ist ab sofort geradeaus. Sie gilt, bis das Spiel neu startet: Ein Rennstart misst dann nicht neu.
  function IN.zeroTilt()
    imu.calibrate(true)
    IN.zeroed, IN.zeroAt = true, game.time()
    G.imuSteer, G.imuPitch, G.imuBraking, G.imuDriftHeld = 0, 0.0, false, false
    sfx.play("click")
  end

  --- Rennstart: Haltung von selbst uebernehmen, ausser der Fahrer hat schon selbst genullt.
  function IN.startTilt()
    if G.imuOn and G.hasImu and not IN.zeroed then imu.calibrate() end
  end

  --- Kurz nach dem Nullen: Knopf und Menuezeile bestaetigen es.
  function IN.justZeroed() return IN.zeroAt ~= nil and game.time() - IN.zeroAt < 1.5 end

  --- Freundliche Erinnerung, wenn das Kart laenger ohne Gas herumsteht.
  function IN.remindGas(pl, offGas, dt)
    if not (offGas and pl and pl.speed < 60 and pl.spinTimer <= 0 and not pl.finished) then
      IN.idleT = 0
      return
    end
    IN.idleT = (IN.idleT or 0) + dt
    if IN.idleT > 2.5 then
      IN.idleT = -4
      G.showBubble("Schon geparkt? Gas gibst du mit " .. (G.PADS.keyFor("gas") or "Gas") .. "!", 2.2, G.C.gold)
    end
  end

  --- Gibt es einen Neigungssensor? Android meldet ihn oft erst kurz nach dem Spielstart. Deshalb fragt das Spiel nach,
  -- bis er da ist. Vorher fehlten Menuezeile und Neigungslenkung bis zum naechsten Start der App.
  local function findTilt()
    if G.hasImu or not imu.available() then return end
    G.hasImu = true
    G.imuOn = game.load_kv("imu", 0) ~= 0
  end

  function IN.pollFrame(touches)
    findTilt()
    local src = (input.source and input.source()) or "touch"
    local hasPad = (input.has_gamepad and input.has_gamepad()) and true or false
    local axis = (input.steer_axis and input.steer_axis()) or 0

    local l = input.left()
    local r = input.right()
    local up = (input.up and input.up()) or false
    local dn = (input.down and input.down()) or false
    local brk = (input.brake and input.brake()) or dn
    local drf = (input.drift and input.drift()) or input.jump()
    local itm = (input.item and input.item()) or input.action()

    -- Das Steuerkreuz steht nicht in input.pad(), zaehlt aber genauso als benutzter Controller
    local crossUsed = src == "gamepad" and (l or r or up or dn)

    local call, zero = false, false
    if src == "keyboard" then
      IN.keysAt = game.time()
      call = input.key ~= nil and input.key() == "q"
    end

    -- Eigenes Gas: Die Tasten werden dann direkt gelesen, weil A sonst auch Drift waere
    local bits = IN.padApi and input.pad() or 0
    local dev = pickDevice(hasPad, bits ~= 0 or math.abs(axis) > 0.25 or crossUsed)
    if dev == "touch" and src == "gamepad" then src = "touch" end      -- verbunden, aber nicht benutzt
    if #touches > 0 then G.MP.lastTouchAt = game.time() end
    touches = playTouches(touches)
    IN.touches = touches

    -- Touch-Buttons ueberlagern
    local touchActive = (#touches > 0)
    if touchActive then
      src = "touch"
      local hideTouch = G.MP.hideTouchButtons and G.MP.hideTouchButtons()
      for i = 1, #touches do
        local tx, ty = touches[i].x, touches[i].y
        if G.hitRect(CALL_ZONE, tx, ty) then call = true end
        if G.hitRect(ZERO_HIT, tx, ty) then zero = true end
        if hideTouch then
          if tx >= 520 and tx <= 636 and ty >= 280 and ty <= 328 then itm = true end
        else
          if G.hitRect(G.PAD_BRAKE, tx, ty) then brk = true
          elseif G.hitRect(G.PAD_DRIFT, tx, ty) then drf = true
          elseif G.hitRect(G.PAD_ITEM, tx, ty)  then itm = true
          elseif G.hitRect(G.HIT_L, tx, ty)     then l = true
          elseif G.hitRect(G.HIT_R, tx, ty)     then r = true
          end
        end
      end
    end

    IN.tilting = IN.tiltOn() and G.hasImu and dev == "touch"      -- sonst liegt das Handy auf dem Tisch oder haengt am Controller
    if IN.tilting and not touchActive and src ~= "gamepad" and src ~= "keyboard" then src = "imu" end
    if zero and not IN.prevZero and IN.canZero() then IN.zeroTilt() end
    IN.prevZero = zero
    IN.manualGas = IN.padApi and G.gasManual and dev == "pad"
    -- Die Gastaste selbst, auch wenn das Gas von allein geht: Mit ihr repariert man (core/wear.lua)
    local pedal = bits & GAS_BITS ~= 0
    IN.pedalEdge, IN.pedal = pedal and not IN.pedal, pedal
    if IN.manualGas then
      local function held(mask) return (bits & mask) ~= 0 end
      if src ~= "keyboard" then
        drf, brk = held(DRIFT_BITS), held(BRAKE_BITS)
        itm = held(ITEM_BITS) or (touchActive and itm)
        src = "gamepad"
      end
      local gas = held(GAS_BITS) or (src == "keyboard")
      G.inGasEdge = gas and not G.inGas
      G.inGas = gas
    else
      G.inGas, G.inGasEdge = true, false
    end
    if (bits & CALL_BITS) ~= 0 then call, itm = true, (bits & ITEM_BITS) ~= 0 end
    G.inCallEdge = call and not G.prevCall
    G.prevCall   = call

    G.MP.hasPad    = hasPad
    G.MP.steerAxis = axis
    G.inSource     = src
    G.inLeft       = l
    G.inRight      = r
    G.inUp         = up
    G.inDown       = dn
    G.inBrake      = brk
    G.inDrift      = drf
    G.inItem       = itm
    G.inDriftEdge  = drf and not G.prevDrift
    G.inDriftRelEdge = (not drf) and G.prevDrift
    G.inItemEdge   = itm and not G.prevItem
    G.prevDrift    = drf
    G.prevItem     = itm
  end

  function IN.gatherSteerAndActions(pl, dt, isFirstStep)
    if isFirstStep == nil then isFirstStep = true end
    local bothSteer = G.inLeft and G.inRight
    local bothEdge  = isFirstStep and (bothSteer and not G.prevBothSteer) or false
    if isFirstStep then G.prevBothSteer = bothSteer end

    local rawSteer = 0
    if not bothSteer then
      if G.inLeft then rawSteer = rawSteer - 1.0 end
      if G.inRight then rawSteer = rawSteer + 1.0 end
    end
    if math.abs(G.MP.steerAxis or 0) > 0.12 and not bothSteer then
      rawSteer = G.clamp(rawSteer + G.MP.steerAxis, -1.0, 1.0)
    end

    local tapItemEdge = false
    if IN.tilting then
      if isFirstStep then
        local s, pitchBack, tapEdge = imu.read()
        if not IN.wasTilting then tapEdge = false end      -- ein Klopfen von vorhin gilt nicht mehr
        IN.wasTilting = true
        G.imuSteer = -s
        G.imuPitch = pitchBack or 0.0
        G.imuBraking = (pitchBack > 0.25)
        if not G.imuDriftHeld and pitchBack < -0.18 then
          G.imuDriftHeld = true
        elseif G.imuDriftHeld and pitchBack > -0.09 then
          G.imuDriftHeld = false
        end
        if tapEdge and pl and pl.item then tapItemEdge = true end
      end
      if math.abs(G.imuSteer) > 0.05 then
        rawSteer = G.clamp(rawSteer + G.imuSteer, -1.0, 1.0)
      end
    else
      IN.wasTilting = false
      G.imuSteer = 0
      G.imuPitch = 0.0
      G.imuBraking = false
      G.imuDriftHeld = false
    end

    if (not G.use3d) and G.assistOn and math.abs(rawSteer) < 0.08 and pl and math.abs(pl.x) > 0.65 then
      rawSteer = G.clamp(-pl.x * 0.38, -0.45, 0.45)
    end

    return rawSteer, bothSteer, bothEdge, tapItemEdge
  end
end
