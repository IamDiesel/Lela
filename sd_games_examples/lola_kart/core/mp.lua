return function(G)
  local MP = G.MP
  -- Fokusnummern der Streckenwahl (render/track_picker.lua): eigenen Cup aendern, Cup fortsetzen, Start.
  -- Strecken und Cups belegen 1..N, die Reiter oben 101..104.
  MP.FOCUS_EDIT, MP.FOCUS_KART, MP.FOCUS_START = 300, 301, 302
  MP.customCupOpen = false
  MP.customDraft = {}
  MP.customFocus = 1
  MP.customWarnUntil = 0
  MP.progOpen = false
  MP.PROG_ROW = 14.4   -- Zeilenhoehe der Streckenliste im Aufgabenfenster
  MP.progTab = 1       -- 1=STRECKEN, 2=KARRIERE, 3=BELOHNUNGEN
  MP.progScroll = 0
  MP.progTrack = 5
  MP.customLastTrack = 1

  MP.PORT = 42110
  MP.PROTO = 24        -- Paketformat; bei Aenderungen erhoehen. Nur gleiche Staende spielen zusammen.
  MP.active = false
  MP.role = "none"
  MP.lobbyView = "search"
  MP.slot = 1
  MP.netOpen = false
  MP.hostIp = ""
  MP.hostName = ""
  MP.raceSeq = 0
  MP.lastStartSeq = 0
  MP.lastGpSeq = 0
  MP.seq = 0
  MP.txAccum = 0
  MP.advAccum = 0
  MP.lobbyAccum = 0
  MP.pingAccum = 0
  MP.steerAxis = 0
  MP.lastTouchAt = -99
  MP.hasPad = false
  MP.menuFocus = 19 -- Start button
  MP.mpFocus = 1
  MP.lobbyStep = 1
  MP.endFocus = 1
  MP.navCd = 0
  MP.navPrevDir = nil
  MP.navLastDir = nil
  MP.navHoldT = 0
  MP.navRepT = 0
  MP.navRelT = 1.0
  MP.navGuard = 0
  MP.prevBack = false
  MP.prevConf = false
  MP.peers = {}
  MP.found = {}
  MP.gridCfg = {}
  MP.lobbyRows = {}
  MP.lastPacketAt = 0
  MP.maxResMode = 9
  MP.RES_NAMES = { "320p (Turbo)", "512p (Flott)", "640p (HD)", "800p (Fein)", "960p (Ultra)", "1280p Hybrid", "1280p CB", "1280p Nativ", "1080p (Full HD)" }
  -- Android und Linux: 6 bis 8 zeichnen dort dasselbe, angeboten wird nur 8
  local RES_PLAIN = { "Sehr klein", "Klein", "Normal", "Mittel", "Fein", "HD", "HD", "HD", "Full HD" }
  MP.VOL_NAMES = { "Aus", "Leise", "Normal", "Laut" }
  MP.VOL_GAINS = { 0.0, 0.35, 0.70, 1.0 }
  MP.overlayPage = "root" -- "root" | "settings" | "audio" | "gfx" | "ctrl"

  function MP.applyAudioLevels()
    local bg = MP.VOL_GAINS[G.clamp(G.bgmVolIdx or 3, 1, 4)] or 0.70
    local eg = MP.VOL_GAINS[G.clamp(G.engVolIdx or 3, 1, 4)] or 0.70
    local sg = MP.VOL_GAINS[G.clamp(G.sfxVolIdx or 3, 1, 4)] or 0.70
    local lv = G.TVSOUND.level()                       -- 0, wenn der Fernseher den Ton hat
    bg, eg, sg = bg * lv, eg * lv, sg * lv
    if sfx.set_levels then sfx.set_levels(bg, eg, sg) end
    if (G.state == "race" or G.state == "countdown" or G.state == "intro") and sfx.bgm then
      sfx.bgm(bg > 0.01)
    elseif (G.state == "menu" or G.state == "podium" or G.state == "finish") and sfx.bgm then
      sfx.bgm(G.curBgmLoaded and (bg > 0.01) or false)
    end
  end

  function MP.cycleEngVol(dir)
    G.engVolIdx = ((G.engVolIdx - 1 + (dir or 1)) % 4) + 1
    game.save_kv("eng_vol", G.engVolIdx)
    MP.applyAudioLevels()
    sfx.play("click")
  end

  function MP.cycleBgmVol(dir)
    G.bgmVolIdx = ((G.bgmVolIdx - 1 + (dir or 1)) % 4) + 1
    game.save_kv("bgm_vol", G.bgmVolIdx)
    MP.applyAudioLevels()
    sfx.play("click")
  end

  function MP.cycleSfxVol(dir)
    G.sfxVolIdx = ((G.sfxVolIdx - 1 + (dir or 1)) % 4) + 1
    game.save_kv("sfx_vol", G.sfxVolIdx)
    MP.applyAudioLevels()
    sfx.play("click")
  end
  -- Wo der Ton herauskommt (nur Handy-App, siehe AudioOut.java): 0 automatisch, 1 Fernseher, 2 Kopfhoerer, 3 Geraet
  local OUT_NAMES = { [0] = "Automatisch", "Fernseher", "Kopfhörer", "Gerät" }
  if game.audio_out then game.audio_out(G.clamp(game.load_kv("audio_out", 0), 0, 3)) end

  --- Beschriftung: bei "Automatisch" steht dabei, wo der Ton gerade landet. Fehlt das gewaehlte Ziel, steht das da.
  local function audioOutLabel()
    local wish, now, have = game.audio_out()
    if wish == 0 then return now > 0 and ("Auto: " .. OUT_NAMES[now]) or OUT_NAMES[0] end
    return have & (1 << wish) ~= 0 and OUT_NAMES[wish] or (OUT_NAMES[wish] .. " fehlt")
  end

  --- Weiterschalten, nur ueber Ziele, die gerade da sind.
  function MP.cycleAudioOut(dir)
    local wish, _, have = game.audio_out()
    repeat wish = (wish + (dir or 1)) % 4 until wish == 0 or have & (1 << wish) ~= 0
    game.audio_out(wish)
    game.save_kv("audio_out", wish)
    sfx.play("click")
  end
  MP.paused = false
  MP.pauseFocus = 1
  MP.pauseNavCd = 0
  MP.prevStart = false
  MP.menuQuitConfirm = false

  function MP.resetMenuNav(guardSec)
    MP.navPrevDir = nil
    MP.navLastDir = nil
    MP.navHoldT = 0
    MP.navRepT = 0
    MP.navRelT = 1.0
    MP.navGuard = guardSec or 0.12
    MP.navCd = MP.navGuard
    MP.pauseNavCd = MP.navGuard
  end

  -- Rising-Edge + Hold-Repeat Menu Navigation:
  -- Sofortige Reaktion auf neue Tipps (0 ms), kein Doppelsprung bei normalem Druck (360 ms Hold-Delay).
  --- Y am ersten Controller, nur im Augenblick des Drueckens: oeffnet in den Menues "Mehr"
  function MP.pollMore()
    local on = input.pad ~= nil and input.pad() & 8 ~= 0
    local edge = on and not MP.moreHeld
    MP.moreHeld = on
    return edge
  end

  function MP.pollMenuNav(dt)
    if (MP.navGuard or 0) > 0 then
      MP.navGuard = math.max(0, MP.navGuard - dt)
    end
    local ax = MP.steerAxis or 0
    local rawL = input.left() or (ax < -0.55)
    local rawR = input.right() or (ax > 0.55)
    local rawU = input.up()
    local rawD = input.down()
    local dir = nil
    if rawU and not rawD then dir = "u"
    elseif rawD and not rawU then dir = "d"
    elseif rawL and not rawR then dir = "l"
    elseif rawR and not rawL then dir = "r"
    end
    if not dir then
      MP.navRelT = (MP.navRelT or 0) + dt
      MP.navPrevDir = nil
      MP.navHoldT = 0
      MP.navRepT = 0
      return false, false, false, false
    end
    local fire = false
    if dir ~= MP.navPrevDir then
      local allowEdge = (MP.navGuard <= 0) and ((dir ~= MP.navLastDir) or ((MP.navRelT or 0) >= 0.045))
      if allowEdge then
        fire = true
      end
      MP.navPrevDir = dir
      MP.navLastDir = dir
      MP.navHoldT = 0
      MP.navRepT = 0
      MP.navRelT = 0
    else
      MP.navHoldT = (MP.navHoldT or 0) + dt
      if MP.navHoldT >= 0.36 then
        MP.navRepT = (MP.navRepT or 0) + dt
        if MP.navRepT >= 0.13 then
          MP.navRepT = MP.navRepT - 0.13
          fire = true
        end
      end
    end
    if not fire then return false, false, false, false end
    return (dir == "l"), (dir == "r"), (dir == "u"), (dir == "d")
  end

  function MP.localSlot()
    return (MP.active and MP.slot >= 1 and MP.slot <= 6) and MP.slot or 1
  end

  -- Eigener Platz in der Lobby (dort ist MP.active noch nicht gesetzt)
  function MP.localLobbySlot()
    return (MP.role == "client") and MP.slot or 1
  end

  function MP.localPlayer()
    return G.racers[MP.localSlot()]
  end

  function MP.hideTouchButtons()
    if G.IN.usesKeys() then return true end
    -- Alte App ohne input.pad(): wie bisher nach drei Sekunden ohne Beruehrung ausblenden
    if not G.IN.padApi then return MP.hasPad and ((game.time() - MP.lastTouchAt) > 3.0) end
    return MP.hasPad and G.IN.device == "pad"
  end

  function MP.openNet()
    if not net or not net.open then return false end
    if not MP.netOpen then MP.netOpen = net.open(MP.PORT) and true or false end
    return MP.netOpen
  end

  function MP.closeNet()
    if MP.netOpen and net and net.close then net.close() end
    MP.netOpen = false
  end

  -- ===== Plaetze im Raum =====
  -- Menschen sitzen immer lueckenlos auf 1, 2, 3 ... Was mit den uebrigen Plaetzen passiert, stellt der Gastgeber ein.

  local AI, OPEN, OFF = 0, 1, 2                          -- Computer faehrt mit / frei fuer einen Spieler / bleibt leer
  MP.PLACES = { [AI] = "KI", [OPEN] = "Spieler", [OFF] = "Aus" }
  local places = {}

  function MP.place(s)
    if not places[s] then places[s] = G.clamp(game.load_kv("place" .. s, AI), AI, OFF) end
    return places[s]
  end
  local function setPlace(s, kind) places[s] = kind; game.save_kv("place" .. s, kind) end
  function MP.cyclePlace(s, dir) setPlace(s, (MP.place(s) + dir) % 3); sfx.play("click") end

  --- Platz fuer jemanden, der gerade beitritt; nil = alles besetzt oder zu.
  local function seatForGuest()
    if G.state ~= "mp_lobby" and (G.state ~= "party" or G.PARTY.S) then      -- mitten im Spiel nur statt eines Computers
      for s = 2, G.PARTY.S and #G.PARTY.S.field or #G.racers do if not MP.peers[s] then return s end end
      return nil
    end
    local first
    for s = 2, 6 do if not MP.peers[s] then first = first or s end end
    for _, kind in ipairs({ OPEN, AI }) do
      for s = first or 7, 6 do
        if not MP.peers[s] and MP.place(s) == kind then
          setPlace(s, MP.place(first)); setPlace(first, kind)                 -- der Neue rueckt an die Menschen heran
          return first
        end
      end
    end
  end

  --- Geht jemand, ruecken die anderen auf. Ihren neuen Platz erfahren sie mit dem naechsten LOBBY-Paket.
  local function closeRanks()
    if G.state ~= "mp_lobby" then return end
    local to = 1
    for s = 2, 6 do
      local p = MP.peers[s]
      if p then to = to + 1; MP.peers[s] = nil; MP.peers[to] = p end
    end
  end

  --- So viele Karts fahren: alle Menschen und die Plaetze mit KI, mindestens zwei.
  function MP.gridSize()
    local top, n = 1, 1
    for s = 2, 6 do
      if MP.peers[s] then top, n = s, n + 1 elseif MP.place(s) == AI then n = n + 1 end
    end
    return math.max(2, top, n)
  end

  local function peerSlot(ip)
    for s = 2, 6 do if MP.peers[s] and MP.peers[s].ip == ip then return s end end
  end

  --- Haelt die Pause das Rennen an? Ja, solange kein anderer Mensch mitfaehrt.
  function MP.stopsTime() return not MP.active or (MP.role == "host" and MP.humanCount() == 1) end

  function MP.humanCount()
    if MP.role == "host" then
      local n = 1
      for s = 2, 6 do if MP.peers[s] then n = n + 1 end end
      return n
    elseif MP.role == "client" then
      local n = 0
      for s = 1, 6 do if MP.lobbyRows[s] and MP.lobbyRows[s].isHuman then n = n + 1 end end
      return math.max(1, n)
    end
    return 1
  end

  --- Ist ein anderes Geraet mit im Raum oder Rennen? Weitere Controller an diesem Geraet (Adresse "padN") zaehlen nicht.
  --- Schweigt der Gastgeber 20 Sekunden, ist er weg.
  function MP.hasCompany()
    if not MP.netOpen then return false end
    if MP.role == "client" then return game.time() - (MP.hostHeardAt or 0) < 20 end
    for s = 2, 6 do
      local peer = MP.role == "host" and MP.peers[s]
      if peer and peer.ip:find(".", 1, true) then return true end
    end
    return false
  end

  function MP.resetToSingle()
    if MP.role == "client" and MP.hostIp ~= "" and MP.netOpen then
      net.send(MP.hostIp, MP.PORT, "LKM|LEAVE|" .. tostring(MP.slot))
    elseif MP.role == "host" and MP.netOpen then
      for s = 2, 6 do
        local p = MP.peers[s]
        if p then net.send(p.ip, p.port, "LKM|LEAVE|1") end
      end
    end
    MP.active = false; MP.role = "none"; MP.slot = 1
    MP.hostIp = ""; MP.hostName = ""
    MP.peers = {}; MP.found = {}; MP.gridCfg = {}; MP.lobbyRows = {}
    MP.closeNet()
  end

  function MP.split(str, sep)
    local t = {}
    if not str then return t end
    local pat = "([^" .. sep .. "]*)"
    for part in string.gmatch(str .. sep, pat .. sep) do t[#t + 1] = part end
    return t
  end

  --- Kurzer Hinweis, der auch ausserhalb des Rennens zu sehen ist (Lobby, Menue).
  --- Derselbe Hinweis erscheint nicht mehrfach hintereinander.
  function MP.notice(title, sub)
    local now = game.time()
    if MP.lastNotice == title and (now - (MP.lastNoticeAt or 0)) < 4.0 then return end
    MP.lastNotice, MP.lastNoticeAt = title, now
    G.PROG.pushToast(title, sub, G.C.orange)
  end

  function MP.cleanName(s)
    if not s or s == "" then return "Spieler" end
    return (string.gsub(tostring(s), "[|;:\r\n]", ""))
  end

  --- Eigener Name fuer andere Geraete; ohne Eingabe leer, dann steht dort der Name der Katze.
  function MP.myName() return G.NAMES.mine end

  --- Name des Raums: der eigene, sonst das Geraet.
  local function roomName()
    if G.NAMES.mine ~= "" then return G.NAMES.mine end
    return MP.cleanName((net and net.device_name) and net.device_name() or "Tab5")
  end

  --- Anzeigename des Fahrers auf Platz slot: eingegebener Name, sonst seine Katze.
  function MP.nameOf(slot)
    local r, g = G.racers[slot], MP.active and MP.gridCfg[slot]
    if g and g.isHuman and (g.name or "") ~= "" then return g.name end
    if slot == MP.localSlot() and G.NAMES.mine ~= "" then return G.NAMES.mine end
    return r and G.KIT.name(G.DRIVERS[r.drv].name) or ""
  end

  --- Startplaetze der Menschen, die noch nicht im Ziel sind. Hinter jemandem, der weg ist, sitzt der Computer.
  function MP.stillDriving()
    local out = {}
    for s, r in ipairs(G.racers) do if (r.isPlayer or r.isRemote) and not r.finished then out[#out + 1] = s end end
    return out
  end

  --- Host im Ziel, aber noch nicht alle: dann darf er das Rennen von Hand beenden.
  function MP.canEndRace()
    local me = MP.localPlayer()
    return MP.active and MP.role == "host" and G.state == "race" and me and me.finished and #MP.stillDriving() > 0
  end

  --- Wie nennen wir jemanden in der Lobby? Ohne eigenen Namen nach dem Platz.
  function MP.guestName(name, slot) return (name or "") ~= "" and name or "Spieler " .. slot end

  function MP.getSortedFound()
    local list = {}
    for _, h in pairs(MP.found) do list[#list + 1] = h end
    table.sort(list, function(a, b) return a.ip < b.ip end)
    return list
  end

  function MP.setLobbyStep(step, silent)
    local maxS = (MP.role == "host") and 4 or ((MP.role == "client") and 2 or 1)
    local st = G.clamp(step or 1, 1, maxS)
    MP.lobbyStep = st
    if st == 1 then
      MP.mpFocus = 1
    elseif st == 2 then
      MP.mpFocus = (MP.role == "host") and 4 or 1
    elseif st == 3 then
      MP.mpFocus = 6                                   -- gleich auf "Weiter": Wer nichts aendern will, drueckt nur A
    else
      MP.mpFocus = (G.gameMode == "gp") and G.clamp(G.selGpCup or 1, 1, #G.GP_CUPS) or G.clamp(G.trackIdx or 1, 1, #G.TRACKS)
    end
    MP.resetMenuNav(0.12)
    if not silent then sfx.play("click") end
  end

  -- Fahrer, die gerade ein anderer Mensch im Raum hat (jede Katze gibt es nur einmal)
  local function takenDrivers(exceptSlot)
    local t = {}
    if MP.role == "host" then
      if exceptSlot ~= 1 then t[G.selDriver] = true end
      for s = 2, 6 do
        if s ~= exceptSlot and MP.peers[s] then t[MP.peers[s].drv] = true end
      end
    elseif MP.role == "client" then
      for s = 1, 6 do
        local row = MP.lobbyRows[s]
        if s ~= exceptSlot and row and row.isHuman then t[row.drv] = true end
      end
    end
    return t
  end

  --- Naechster freier Fahrer ab `want` in Richtung `dir` (want selbst zuerst).
  function MP.freeDriver(want, exceptSlot, dir)
    local taken, n = takenDrivers(exceptSlot), #G.DRIVERS
    local d = G.clamp(want or 1, 1, n)
    for _ = 1, n do
      if not taken[d] then return d end
      d = ((d - 1 + (dir or 1)) % n) + 1
    end
    return d
  end

  --- Client: uebernimmt den Fahrer, den der Host zugeteilt hat, wenn die Wunschkatze schon weg war.
  local function adoptAssignedDriver(now)
    local row = MP.lobbyRows[MP.slot]
    if not row or row.drv == G.selDriver or (now - (MP.cfgSentAt or 0)) < 1.2 then return end
    MP.notice(G.DRIVERS[G.selDriver].name .. " ist schon vergeben", "Du faehrst mit " .. G.DRIVERS[row.drv].name)
    G.GARAGE.take(row.drv)
    MP.sendClientCfg()
  end

  function MP.sendClientCfg()
    if MP.role == "client" and MP.hostIp ~= "" and MP.netOpen then
      net.send(MP.hostIp, MP.PORT, string.format("LKM|CFG|%d|%d|%d|%d|%d|%s|%d", MP.slot, G.selDriver, G.selKart, G.OUTFIT.pack(G.selKartCol, G.OUTFIT.code()), MP.ready and 1 or 0, MP.myName(), G.PARTY.teamPick))
    elseif MP.role == "host" then
      MP.sendLobbyState()
    end
  end

  --- Mitspieler: eigene Zusage umschalten; jede Aenderung am Kart nimmt sie zurueck.
  function MP.setReady(on)
    MP.ready = on
    MP.sendClientCfg()
  end

  function MP.enterLobby()
    G.state = "mp_lobby"
    G.MENU.garage = false
    MP.ready = false
    MP.menuQuitConfirm = false
    MP.openNet()
    if MP.role ~= "client" then MP.hostIp = (net and net.local_ip) and net.local_ip() or "" end    -- ein Mitspieler behaelt die Adresse seines Gastgebers
    if MP.role == "host" then
      MP.lobbyStep = 2; MP.mpFocus = 4
    elseif MP.role == "client" then
      MP.lobbyStep = 2; MP.mpFocus = MP.partyRoom and 4 or 1
    else
      MP.role = "search"; MP.slot = 1; MP.found = {}; MP.lobbyRows = {}
      MP.lobbyStep = 1; MP.mpFocus = 1
      if MP.netOpen then
        net.send("broadcast", MP.PORT, "LKM|PING")
        net.send("255.255.255.255", MP.PORT, "LKM|PING")
      end
    end
    MP.resetMenuNav(0.15)
    MP.pingAccum = 0; MP.advAccum = 0; MP.lobbyAccum = 0
    game.set_hud("WLAN Multiplayer · IP: " .. (MP.hostIp ~= "" and MP.hostIp or "Offline"))
  end

  function MP.joinPacket()
    return string.format("LKM|JOIN|%s|%d|%d|%d|%d", MP.myName(), G.selDriver, G.selKart, G.OUTFIT.pack(G.selKartCol, G.OUTFIT.code()), MP.PROTO)
  end

  function MP.startHosting()
    MP.openNet()
    MP.role = "host"; MP.slot = 1; MP.peers = {}; MP.found = {}
    MP.hostIp = (net and net.local_ip) and net.local_ip() or ""
    MP.hostName = roomName()
    MP.lobbyStep = 2; MP.mpFocus = 4; MP.resetMenuNav(0.15)
    MP.advAccum = 1.0; MP.lobbyAccum = 1.0
    sfx.play("click")
  end

  function MP.sendToHostOrAll(pkt)
    if not MP.netOpen then return end
    if MP.role == "host" then
      for s = 2, 6 do
        local p = MP.peers[s]
        if p then net.send(p.ip, p.port, pkt) end
      end
    elseif MP.role == "client" and MP.hostIp ~= "" then
      net.send(MP.hostIp, MP.PORT, pkt)
    end
  end

  --- Meldet ein Item an alle. srcSlot: wer es benutzt hat (der Host meldet auch die KI), vx: Seitwaerts-Tempo (Fussball).
  function MP.sendItem(kind, z, x, tgt, srcSlot, vx)
    MP.sendToHostOrAll(string.format("LKM|ITEM|%d|%s|%.1f|%.2f|%d|%.2f", srcSlot or MP.localSlot(), tostring(kind), z or 0, x or 0, tgt or 0, vx or 0))
  end

  --- Meldet einen Treffer. Ob Schild oder Stern schuetzen, entscheidet das Geraet des Getroffenen.
  function MP.sendHit(targetSlot, srcSlot)
    if targetSlot then MP.sendToHostOrAll(string.format("LKM|HIT|%d|%d", targetSlot, srcSlot or MP.localSlot())) end
  end

  --- Zustands-Bits eines Karts fuer die 30-Hz-Pakete.
  local function racerFlags(r, drifting)
    return (r.spinTimer > 0 and 1 or 0) + (r.starTimer > 0 and 2 or 0) + (r.boostTimer > 0 and 4 or 0) +
           (drifting and 8 or 0) + (r.finished and 16 or 0) + (((r.shieldTimer or 0) > 0) and 32 or 0) +
           (r.route and r.route.id * 64 or 0)
  end

  --- Gegenstueck zu racerFlags: uebernimmt die Bits (und ggf. die Zielzeit) auf ein entferntes Kart.
  local function applyRacerFlags(r, flg, finTime)
    local function bit(n) return (math.floor(flg / n) % 2) >= 1 end
    if bit(1) and not r.netSpin and not r.finished then
      G.spawnEmote(r, "dizzy", 1.2)
      G.PHYS.playAt("spin", r)
    end
    r.netSpin     = bit(1)
    r.spinTimer   = bit(1) and math.max(r.spinTimer, 0.25) or 0
    r.starTimer   = bit(2) and math.max(r.starTimer, 0.25) or 0
    r.boostTimer  = bit(4) and math.max(r.boostTimer, 0.25) or 0
    r.netDrift    = bit(8)
    r.shieldTimer = bit(32) and math.max(r.shieldTimer or 0, 0.25) or 0
    if bit(16) and not r.finished then r.finished = true; r.finishTime = finTime or G.raceTime end
  end

  --- Funkloch vorbei: Der Mitspieler faehrt sein Kart wieder selbst, nicht mehr der Computer.
  local function welcomeBack(r, slot, flg)
    r.isRemote, r.lostGuest, r.glide = true, nil, nil
    r.aiDrifting, r.rtGoal, r.camCut = nil, nil, true
    if flg // 16 % 2 == 0 then r.finished, r.finishTime = false, nil end
    if G.PARTY.on then G.PARTY.GATE.busy[slot] = nil end
  end

  --- Fahrdaten eines entfernten Karts ab Feld i (z, x, Tempo, Winkel, Lenkung, Runde, Hoehe, Bits, Zielzeit), sentAt = Uhr des Absenders
  -- Ab Feld i: z, x, Tempo, Drehung, Lenkung, Runde, Huepfer, Merker, Zielzeit; skip Felder spaeter Flughoehe und Zustand (PHYS.airReport)
  local function applyMotion(r, f, i, sentAt, skip)
    local flg = tonumber(f[i + 7]) or 0
    G.GLIDE.push(r, sentAt, tonumber(f[i]) or r.z, tonumber(f[i + 1]) or r.x, tonumber(f[i + 2]) or r.speed, tonumber(f[i + 3]) or 0,
      tonumber(f[i + 4]) or 0, tonumber(f[i + 5]) or r.lap, tonumber(f[i + 6]) or 0, G.ROUTES.list[math.floor(flg / 64)],
      tonumber(f[i + 9 + (skip or 0)]), tonumber(f[i + 10 + (skip or 0)]))
    applyRacerFlags(r, flg, tonumber(f[i + 8]))
  end

  function MP.sendGpSync(nextState)
    if MP.role ~= "host" or not MP.netOpen then return end
    MP.raceSeq = MP.raceSeq + 1
    local totParts = {}
    for d = 1, #G.DRIVERS do totParts[d] = tostring(G.gpTotals[d] or 0) end
    local pkt = string.format("LKM|GP|%d|%s|%d|%s", MP.raceSeq, nextState, G.gpRaceIdx, table.concat(totParts, ","))
    for _ = 1, 3 do MP.sendToHostOrAll(pkt) end
  end

  function MP.sendGoSync()
    if MP.role ~= "host" or not MP.netOpen then return end
    local pkt = string.format("LKM|GO_SYNC|%d", MP.raceSeq)
    for _ = 1, 4 do MP.sendToHostOrAll(pkt) end
  end

  function MP.sendClientReady()
    if MP.role ~= "client" or MP.hostIp == "" or not MP.netOpen then return end
    net.send(MP.hostIp, MP.PORT, string.format("LKM|READY|%d|%d", MP.lastStartSeq or 0, MP.slot))
  end

  function MP.sendFinishSync(sortedList)
    if MP.role ~= "host" or not MP.netOpen then return end
    MP.raceSeq = MP.raceSeq + 1
    local parts = {}
    for rk, sr in ipairs(sortedList) do
      local sl = sr.kartSlot or 1
      parts[#parts + 1] = string.format("%d:%d:%.2f:%d", sl, rk, sr.finishTime or 0, sr.finished and 1 or 0)
    end
    local pkt = string.format("LKM|FINISH|%d|%d|%s|%s", MP.raceSeq, G.gpActive and 1 or 0, table.concat(parts, ";"), G.FUN.packAwards())
    for _ = 1, 4 do MP.sendToHostOrAll(pkt) end
  end

  function MP.buildHostGrid(freshGp)
    MP.gridCfg = {}
    MP.gridCfg[1] = { drv = G.selDriver, kart = G.selKart, kcol = G.selKartCol, look = G.OUTFIT.code(), isHuman = true, name = MP.myName() }
    local usedDrv = { [G.selDriver] = true }
    for s = 2, 6 do
      local p = MP.peers[s]
      if p then
        MP.gridCfg[s] = { drv = p.drv, kart = p.kart, kcol = p.kcol, look = p.look, isHuman = true, name = p.name }
        usedDrv[p.drv] = true
      end
    end
    -- KI-Plaetze: im laufenden Cup bleibt das Feld gleich, sonst wird frisch ausgelost
    local pool, poolIdx = nil, 1
    local n = (G.gameMode == "gp" and not freshGp and #(G.gpDrivers or {}) > 1) and #G.gpDrivers or MP.gridSize()
    for s = 2, n do
      if not MP.gridCfg[s] then
        local keep = (G.gameMode == "gp") and (not freshGp) and G.gpDrivers and G.gpDrivers[s] or nil
        local nextAiDrv
        if keep and not usedDrv[keep] then
          nextAiDrv = keep
        else
          pool = pool or G.shuffledDrivers(usedDrv)
          while pool[poolIdx] and usedDrv[pool[poolIdx]] do poolIdx = poolIdx + 1 end
          nextAiDrv = pool[poolIdx] or 1
        end
        usedDrv[nextAiDrv] = true
        local kart, kcol = G.GARAGE.of(nextAiDrv)
        MP.gridCfg[s] = { drv = nextAiDrv, kart = kart, kcol = kcol, isHuman = false, name = "KI-" .. G.DRIVERS[nextAiDrv].name }
      end
    end
    if G.gameMode == "gp" then
      if freshGp then
        G.gpCupIdx = G.clamp(G.selGpCup or 1, 1, #G.GP_CUPS)
        G.gpTrackList = G.getGpTracks(G.gpCupIdx)
        G.gpCupName = G.getGpCup(G.gpCupIdx).name
        G.gpActive = true; G.gpRaceIdx = 1; G.trackIdx = G.gpTrackList[1] or 1
        G.gpDrivers = {}; G.gpTotals = {}; G.gpLastPts = {}; G.gpLastRank = {}
        for s = 1, n do
          local d = MP.gridCfg[s].drv
          G.gpDrivers[s] = d; G.gpTotals[d] = 0; G.gpLastPts[d] = 0; G.gpLastRank[d] = 6
        end
        G.sortGpStandingsOrder()
      else
        G.gpActive = true
      end
    else
      G.gpActive = false
    end
  end

  function MP.hostStartRace(freshGp)
    if MP.role ~= "host" then return end
    MP.active = true
    MP.buildHostGrid(freshGp)
    MP.hostGrid = G.PHYS.drawGrid(MP.gridCfg)   -- einmal auslosen, alle Geraete bekommen dieselbe
    for s = 2, 6 do if MP.peers[s] then MP.peers[s].ready = false end end
    MP.raceSeq = MP.raceSeq + 1
    local slotParts = {}
    for s = 1, #MP.gridCfg do
      local g = MP.gridCfg[s]
      slotParts[s] = string.format("%d:%d:%d:%d:%s", g.drv, g.kart, G.OUTFIT.pack(g.kcol, g.look), g.isHuman and 1 or 0, g.name)
    end
    local gpListStr = (G.gpActive and G.gpTrackList and #G.gpTrackList > 0) and table.concat(G.gpTrackList, ",") or ""
    local pkt = string.format("LKM|START|%d|%s|%d|%d|%d|%s|%d|%d|%s|%d|%s|%d|%d|%d",
      MP.raceSeq, G.gameMode, G.trackIdx, G.speedTier, G.gpActive and G.gpRaceIdx or 0, table.concat(slotParts, ";"), G.aiDiff or 2, G.gpCupIdx or G.selGpCup or 1, gpListStr, G.lapsFor(G.trackIdx, G.speedTier), table.concat(MP.hostGrid, ","), G.OBST.mode, G.WEAR.mode, G.WEATHER.roll())
    for _ = 1, 4 do MP.sendToHostOrAll(pkt) end
    G.PHYS.startRace()
  end

  function MP.sendAdv(dstIp, dstPort)
    if MP.role ~= "host" or not MP.netOpen then return end
    local myIp = (net and net.local_ip) and net.local_ip() or MP.hostIp
    local pkt = string.format("LKM|ADV|%s|%d|%d|%s|%d|%s|%d", roomName(), G.trackIdx, G.speedTier, (MP.partyRoom or G.PARTY.on) and "party" or G.gameMode, MP.humanCount(), myIp, MP.PROTO)
    net.send(dstIp or "broadcast", dstPort or MP.PORT, pkt)
    if not dstIp then net.send("255.255.255.255", MP.PORT, pkt) end
  end

  function MP.sendLobbyState()
    if MP.role ~= "host" or not MP.netOpen then return end
    closeRanks()
    local parts = { string.format("1:%s:%d:%d:%d:1:%d:%d", MP.myName(), G.selDriver, G.selKart, G.OUTFIT.pack(G.selKartCol, G.OUTFIT.code()), MP.ready and 1 or 0, G.PARTY.teamPick) }
    for s = 2, 6 do
      local p = MP.peers[s]
      if p then parts[#parts + 1] = string.format("%d:%s:%d:%d:%d:1:%d:%d", s, p.name, p.drv, p.kart, G.OUTFIT.pack(p.kcol, p.look), p.ready and 1 or 0, p.team or 0) end
    end
    local pkt = string.format("LKM|LOBBY|%s|%d|%d|%d|%s|%d|%d", G.gameMode, G.trackIdx, G.speedTier, G.gpRaceIdx, table.concat(parts, ";"), G.aiDiff or 2, G.selGpCup or 1)
    for s = 2, 6 do                                      -- dazu fuer jeden sein eigener Platz und die Teams der Party
      local p = MP.peers[s]
      if p then net.send(p.ip, p.port, pkt .. "|" .. s .. "|" .. G.PARTY.teamChoices() .. "|" .. G.PARTY.teamCap()) end
    end
  end

  -- Item im Paket als Nummer: 0 = keins, -1 = Kiste dreht noch
  local itemList, itemNo
  local function itemTable()
    if not itemList then
      itemList, itemNo = {}, {}
      for id in pairs(G.KIT.ITEMS) do itemList[#itemList + 1] = id end
      table.sort(itemList)
      for i, id in ipairs(itemList) do itemNo[id] = i end
    end
    return itemList, itemNo
  end
  local function itemCode(r)
    if (r.rouletteTimer or 0) > 0 then return -1 end
    local _, no = itemTable()
    return r.item and no[r.item] or 0
  end

  --- Was der Fernseher zusaetzlich ueber einen Mitspieler wissen muss: Item, Driftladung, Drift-Tor verdient.
  local function applyExtras(r, item, charge, proof)
    r.rouletteTimer = item == -1 and 0.2 or 0
    r.item = itemTable()[item]
    r.padCharge = charge ~= 0 and math.abs(charge) or nil
    r.padDir = charge < 0 and -1 or 1
    r.driftProof = proof
  end

  -- Haengt ein Geraet kurz, fehlt ihm danach Rennzeit: Hindernisse und Zielzeit wuerden nicht mehr passen.
  -- MP.raceGap = um so viel geht die eigene Rennuhr nach; massgeblich ist das schnellste Paket der letzten Zeit.
  local function hearRaceClock(t)
    if not t or t <= 0 or G.state ~= "race" then MP.raceGap = nil return end
    local gap = t - G.raceTime
    MP.raceGap = (not MP.raceGap or gap > MP.raceGap) and gap or MP.raceGap + (gap - MP.raceGap) * 0.02
  end

  --- Zusaetzliche Rennzeit fuer diesen Schritt (kann negativ sein, die Uhr laeuft aber nie rueckwaerts).
  function MP.raceClockStep(dt)
    local gap = MP.raceGap
    if not gap or MP.role ~= "client" or math.abs(gap) < 0.01 then return 0 end
    local most = (math.abs(gap) > 0.3 and 0.6 or 0.08) * dt
    local step = G.clamp(gap, -most, most)
    MP.raceGap = gap - step
    return step
  end

  -- Abstand der Fahrdaten (s). Neben Bluetooth-Controllern geht im 2,4-GHz-WLAN des Gastgebers viel verloren. Seine Mitspieler
  -- melden sich deshalb in jedem Bild; ihre Pakete sind klein. Das grosse Paket mit allen Karts bleibt bei rund 30 je Sekunde.
  local TX_GUEST, TX_HOST = 0.016, 0.032

  function MP.sendPlayerFrame()
    if not MP.netOpen or not MP.active then return end
    local pl = MP.localPlayer()
    if not pl then return end
    MP.seq = MP.seq + 1
    local flg = racerFlags(pl, G.drifting)
    if MP.role == "client" and MP.hostIp ~= "" then
      local alt, _, air = G.PHYS.airReport(pl)
      net.send(MP.hostIp, MP.PORT, string.format("LKM|K|%d|%d|%.1f|%.3f|%.1f|%.3f|%.2f|%d|%.1f|%d|%.2f|%d|%.2f|%d|%.3f|%.2f|%d|%.2f|%d",
        MP.slot, MP.seq, pl.z, pl.x, pl.speed, pl.relYaw or 0, pl.steerVis or 0, pl.lap or 1, G.hopZ or 0, flg, pl.finishTime or 0,
        itemCode(pl), G.drifting and math.max(0.02, G.driftCharge) * (G.driftDir < 0 and -1 or 1) or 0, G.ROUTES.driftProof() and 1 or 0, G.GLIDE.clock,
        G.engRpm or 0.14, G.engGear or 1, alt, air))
    elseif MP.role == "host" then
      local rows = {}
      for s = 1, #G.racers do
        local r = G.racers[s]
        local rf = racerFlags(r, r.isPlayer and G.drifting or r.netDrift or r.aiDrifting)
        local alt, hz, air = G.PHYS.airReport(r)
        rows[s] = string.format("%d:%.1f:%.3f:%.1f:%.3f:%.2f:%d:%.1f:%d:%.2f:%.2f:%d",
          s, r.z, r.x, r.speed, r.relYaw or 0, r.steerVis or 0, r.lap or 1, hz, rf, r.finishTime or 0, alt, air)
      end
      MP.sendToHostOrAll(string.format("LKM|W|%d|%.3f|%s|%.3f", MP.seq, G.GLIDE.clock, table.concat(rows, ";"), G.state == "race" and G.raceTime or 0))
    end
  end

  function MP.pollNet(dt)
    G.TVSOUND.update()
    if not MP.netOpen or not net or not net.recv then return end
    local now = game.time()
    for _ = 1, 48 do
      local msg, rip, rport = net.recv()
      if not msg then break end
      local f = MP.split(msg, "|")
      if f[1] == "LKM" then
        local cmd = f[2]
        if rip == MP.hostIp then MP.hostHeardAt = now end
        if G.FUN.onPacket(cmd, f, msg) then
          -- Miauen, Treffermeldungen, Abstimmung: erledigt
        elseif cmd == "HINT" then
          if MP.role == "host" then G.HINTS.receive(f) end
        elseif cmd == "PING" and MP.role == "host" and G.state == "mp_lobby" then
          MP.sendAdv(rip, rport)
        elseif cmd == "ADV" and MP.role == "search" then
          local ip = (f[8] and f[8] ~= "") and f[8] or rip
          MP.found[ip .. ":" .. tostring(rport or MP.PORT)] = {
            ip = ip, port = rport or MP.PORT, name = f[3] or "Host",
            tr = tonumber(f[4]) or 1, tier = tonumber(f[5]) or 1,
            mode = f[6] or "single", humans = tonumber(f[7]) or 1, seen = now, proto = tonumber(f[9]) or 1,
          }
        elseif cmd == "JOIN" and MP.role == "host" and (tonumber(f[7]) or 1) ~= MP.PROTO then
          net.send(rip, MP.PORT, "LKM|DENY|" .. MP.PROTO)
          MP.notice("Andere Spielversion", MP.guestName(G.NAMES.clean(f[3]), 2) .. " muss aktualisieren")
        elseif cmd == "FULL" and MP.role == "search" then
          MP.notice("Hier ist kein Platz mehr frei", "Der Gastgeber kann Plätze öffnen")
        elseif cmd == "DENY" and MP.role == "search" then
          MP.notice("Andere Spielversion", "Bitte beide Geraete aktualisieren")
        elseif cmd == "JOIN" and MP.role == "host" then
          local freeSlot = peerSlot(rip) or seatForGuest()
          if freeSlot then
            local wish = MP.freeDriver(tonumber(f[4]) or 1, freeSlot)
            MP.peers[freeSlot] = {
              ip = rip, port = MP.PORT, name = G.NAMES.clean(f[3]),
              drv = wish,
              kart = G.clamp(tonumber(f[5]) or 1, 1, #G.KARTS),
              lastRx = now,
            }
            MP.peers[freeSlot].kcol, MP.peers[freeSlot].look = G.OUTFIT.unpack(f[6])
            net.send(rip, MP.PORT, string.format("LKM|WELCOME|%d|%s", freeSlot, MP.hostName or "Host"))
            MP.sendLobbyState(); sfx.play("click")
          else net.send(rip, MP.PORT, "LKM|FULL") end
        elseif cmd == "WELCOME" and (MP.role == "search" or MP.role == "client") then
          MP.role = "client"; MP.slot = G.clamp(tonumber(f[3]) or 2, 2, 6)
          MP.hostIp = rip; MP.hostName = f[4] or "Host"; MP.lastPacketAt = now
          MP.lobbyStep = 2; MP.mpFocus = MP.partyRoom and 4 or 1; MP.resetMenuNav(0.15)
          sfx.play("click"); game.set_hud("Verbunden als Slot " .. MP.slot .. " · Warte auf Host")
        elseif cmd == "CFG" and MP.role == "host" then
          local s = peerSlot(rip)                         -- nicht f[3]: Er weiss vielleicht noch nicht, dass er aufgerueckt ist
          if s then
            MP.peers[s].drv  = MP.freeDriver(tonumber(f[4]) or 1, s)
            MP.peers[s].kart = G.clamp(tonumber(f[5]) or 1, 1, #G.KARTS)
            MP.peers[s].kcol, MP.peers[s].look = G.OUTFIT.unpack(f[6])
            MP.peers[s].ready = (f[7] == "1")
            MP.peers[s].name = G.NAMES.clean(f[8])
            G.PARTY.onTeamPick(MP.peers[s], tonumber(f[9]) or 0)
            MP.peers[s].lastRx = now; MP.sendLobbyState()
          end
        elseif cmd == "TVS" and MP.role == "client" then G.TVSOUND.onPacket(f[3] == "1")
        elseif cmd == "TEAM" and MP.role == "client" then G.PARTY.onTeamSet(tonumber(f[3]) or 0)
        elseif cmd == "LOBBY" and MP.role == "client" then
          MP.lastPacketAt = now
          G.gameMode  = (f[3] == "gp") and "gp" or "single"
          G.trackIdx  = G.clamp(tonumber(f[4]) or 1, 1, #G.TRACKS)
          G.speedTier = G.clamp(tonumber(f[5]) or 1, 1, #G.SPEED_TIERS)
          G.gpRaceIdx = tonumber(f[6]) or 1
          if f[8] then G.aiDiff = G.clamp(tonumber(f[8]) or G.aiDiff, 1, #G.AI_DIFFS) end
          if f[9] then G.selGpCup = G.clamp(tonumber(f[9]) or G.selGpCup or 1, 1, #G.GP_CUPS) end
          MP.slot = G.clamp(tonumber(f[10]) or MP.slot, 2, 6)
          MP.teamChoices, MP.teamCap = tonumber(f[11]) or 0, tonumber(f[12]) or 0
          MP.lobbyRows = {}
          for _, ent in ipairs(MP.split(f[7] or "", ";")) do
            local p = MP.split(ent, ":")
            local s = tonumber(p[1])
            if s and s >= 1 and s <= 6 then
              MP.lobbyRows[s] = { name = G.NAMES.clean(p[2]), drv = tonumber(p[3]) or 1, kart = tonumber(p[4]) or 1, isHuman = (p[6] == "1"), ready = (p[7] == "1"), team = tonumber(p[8]) or 0 }
              MP.lobbyRows[s].kcol, MP.lobbyRows[s].look = G.OUTFIT.unpack(p[5])
            end
          end
          adoptAssignedDriver(now)
        elseif cmd == "START" and MP.role == "client" then
          local seq = tonumber(f[3]) or 0
          if seq ~= MP.lastStartSeq then
            MP.lastStartSeq = seq; MP.lastPacketAt = now; MP.ready = false
            G.gameMode  = (f[4] == "gp") and "gp" or "single"
            G.trackIdx  = G.clamp(tonumber(f[5]) or 1, 1, #G.TRACKS)
            G.speedTier = G.clamp(tonumber(f[6]) or 1, 1, #G.SPEED_TIERS)
            if f[9] then G.aiDiff = G.clamp(tonumber(f[9]) or G.aiDiff, 1, #G.AI_DIFFS) end
            MP.hostLaps = tonumber(f[12])
            MP.hostObst, MP.hostWear, MP.hostSky = tonumber(f[14]), tonumber(f[15]), tonumber(f[16])
            local grid = {}
            for i, p in ipairs(MP.split(f[13] or "", ",")) do grid[i] = tonumber(p) end
            MP.hostGrid = #grid > 1 and grid or nil
            local gpr = tonumber(f[7]) or 0
            MP.gridCfg = {}
            for _, ent in ipairs(MP.split(f[8] or "", ";")) do
              local p = MP.split(ent, ":")
              local s = #MP.gridCfg + 1
              if s <= 6 then
                MP.gridCfg[s] = {
                  drv = G.clamp(tonumber(p[1]) or 1, 1, #G.DRIVERS),
                  kart = G.clamp(tonumber(p[2]) or 1, 1, #G.KARTS),
                  isHuman = (p[4] == "1"), name = G.NAMES.clean(p[5]),
                }
                MP.gridCfg[s].kcol, MP.gridCfg[s].look = G.OUTFIT.unpack(p[3])
              end
            end
            MP.active = true
            if MP.gridCfg[MP.slot] then G.selDriver = MP.gridCfg[MP.slot].drv end
            if gpr > 0 then
              G.gpActive = true; G.gpRaceIdx = gpr
              local cIdx = G.clamp(tonumber(f[10]) or G.selGpCup or 1, 1, #G.GP_CUPS)
              G.gpCupIdx = cIdx
              G.gpCupName = G.getGpCup(cIdx).name
              local parsed = {}
              if f[11] and f[11] ~= "" then
                for _, tok in ipairs(MP.split(f[11], ",")) do
                  local tid = tonumber(tok)
                  if tid then parsed[#parsed + 1] = tid end
                end
              end
              if #parsed >= 2 then
                G.gpTrackList = G.sanitizeTrackList(parsed, G.getGpTracks(cIdx))
              else
                G.gpTrackList = G.getGpTracks(cIdx)
              end
              if gpr == 1 then
                G.gpDrivers = {}; G.gpTotals = {}; G.gpLastPts = {}; G.gpLastRank = {}
                for s = 1, #MP.gridCfg do local d = MP.gridCfg[s].drv; G.gpDrivers[s] = d; G.gpTotals[d] = 0; G.gpLastPts[d] = 0; G.gpLastRank[d] = 6 end
              end
            else
              G.gpActive = false
            end
            G.PHYS.startRace()
          end
        elseif cmd == "K" and MP.role == "host" and #G.racers > 1 then
          local s = tonumber(f[3])
          if s and s >= 2 and s <= 6 and G.racers[s] then
            if MP.peers[s] then MP.peers[s].lastRx = now end
            local r = G.racers[s]
            if r.lostGuest and MP.peers[s] and MP.peers[s].ip == rip then welcomeBack(r, s, tonumber(f[12]) or 0) end
            applyMotion(r, f, 5, tonumber(f[17]) or now, 6)
            applyExtras(r, tonumber(f[14]) or 0, tonumber(f[15]) or 0, f[16] == "1")
            r.netRpm, r.netGear = tonumber(f[18]), tonumber(f[19])
            r.netRxAt = now
          end
        elseif cmd == "W" and MP.role == "client" and #G.racers > 1 then
          MP.lastPacketAt = now
          hearRaceClock(tonumber(f[6]))
          for _, ent in ipairs(MP.split(f[5] or "", ";")) do
            local p = MP.split(ent, ":")
            local s = tonumber(p[1])
            if s and s ~= MP.slot and G.racers[s] then
              local r = G.racers[s]
              applyMotion(r, p, 2, tonumber(f[4]) or now)
              r.netRxAt = now
            end
          end
        elseif cmd == "ITEM" then
          local srcSlot = tonumber(f[3])
          if srcSlot ~= MP.localSlot() then
            local kind, iz, ix, itgt = f[4], tonumber(f[5]) or 0, tonumber(f[6]) or 0, tonumber(f[7]) or 0
            local ivx = tonumber(f[8]) or ((ix > 0) and -0.55 or 0.55)
            local road = G.racers[srcSlot] and G.racers[srcSlot].route   -- faellt auf dieselbe Fahrbahn
            if kind == "napf" then G.traps[#G.traps + 1] = { z = iz, x = ix, owner = srcSlot, life = 18.0, route = G.ROUTES.at(road, iz) }
            elseif kind == "bricks" then G.traps[#G.traps + 1] = { z = iz, x = ix, owner = srcSlot, life = 22.0, kind = "bricks", route = G.ROUTES.at(road, iz) }
            elseif kind == "fake_box" then G.traps[#G.traps + 1] = { z = iz, x = ix, owner = srcSlot, life = 26.0, kind = "fake_box", route = G.ROUTES.at(road, iz) }
            elseif kind == "ice_patch" then G.traps[#G.traps + 1] = { z = iz, x = ix, owner = srcSlot, life = 20.0, kind = "ice_patch", route = G.ROUTES.at(road, iz) }
            elseif G.LASSO.receive(kind, iz, srcSlot, itgt) then
            elseif G.BEACH.place(kind, iz, ix, ivx, srcSlot, road) then      -- Strand-Items
            elseif kind == "soccer" then G.yarns[#G.yarns + 1] = { z = iz, x = ix, vx = ivx, kind = "soccer", owner = srcSlot, life = 5.2, route = G.ROUTES.at(road, iz) }
            elseif kind == "snowball" then
              local tSl = (itgt >= 1 and itgt <= 6) and itgt or nil
              G.yarns[#G.yarns + 1] = { z = iz, x = ix, target = tSl, owner = srcSlot, kind = "snowball", life = 5.2, route = G.ROUTES.at(road, iz) }
              if tSl == MP.localSlot() then sfx.play("homing_warn") end
            elseif kind == "storm" then
              local tSl = (itgt >= 1 and itgt <= 6) and itgt or nil
              if tSl then
                G.stormCloudFx[#G.stormCloudFx + 1] = { target = tSl, timer = 1.45, zapped = false, owner = srcSlot }
                if tSl == MP.localSlot() then sfx.play("homing_warn") end
              end
            elseif kind == "yarn" then
              local tSl = (itgt >= 1 and itgt <= 6) and itgt or nil
              G.yarns[#G.yarns + 1] = { z = iz, x = ix, target = tSl, owner = srcSlot, life = 5.5, route = G.ROUTES.at(road, iz) }
              if tSl == MP.localSlot() then sfx.play("homing_warn") end
            end
            if MP.role == "host" and srcSlot then
              for s = 2, 6 do if s ~= srcSlot and MP.peers[s] then net.send(MP.peers[s].ip, MP.peers[s].port, msg) end end
            end
          end
        elseif cmd == "HIT" then
          local tgtSlot = tonumber(f[3])
          if tgtSlot == MP.localSlot() then
            local pl = MP.localPlayer()
            if pl then G.PHYS.applyNetHit(pl, tonumber(f[4])) end
          elseif MP.role == "host" and tgtSlot and MP.peers[tgtSlot] then
            net.send(MP.peers[tgtSlot].ip, MP.peers[tgtSlot].port, msg)
          elseif MP.role == "host" and tgtSlot and G.racers[tgtSlot] and G.PHYS.ownsRacer(G.racers[tgtSlot]) then
            G.PHYS.applyNetHit(G.racers[tgtSlot], tonumber(f[4]))  -- Mitspieler trifft ein KI-Kart
          end
        elseif cmd == "READY" and MP.role == "host" then
          local seq = tonumber(f[3]) or 0
          local sl = tonumber(f[4]) or 0
          if sl >= 2 and sl <= 6 and (seq == 0 or seq == MP.raceSeq) then
            G.mpReadyPeers = G.mpReadyPeers or {}
            G.mpReadyPeers[sl] = true
          end
        elseif cmd == "GO_SYNC" and MP.role == "client" then
          if (G.state == "countdown" or G.state == "intro") and not G.cdSyncReady then
            if G.state == "intro" then
              G.state = "countdown"
              G.cam3dReady = false
            end
            G.cdSyncReady = true
            G.cdTimer = 0
            G.cdLast = 0
          end
        elseif cmd == "FINISH" and MP.role == "client" then
          local seq = tonumber(f[3]) or 0
          if seq ~= G.lastFinishSeq then
            G.lastFinishSeq = seq
            local isGp = (f[4] == "1")
            G.FUN.unpackAwards(f[6])
            local ordered = {}
            for _, ent in ipairs(MP.split(f[5] or "", ";")) do
              local p = MP.split(ent, ":")
              local sl = tonumber(p[1])
              local rk = tonumber(p[2])
              local ft = tonumber(p[3]) or 0
              local fin = (p[4] == "1")
              if sl and G.racers[sl] and rk then
                local r = G.racers[sl]
                r.rank = rk
                if fin or ft > 0 then r.finished = true; r.finishTime = ft end
                ordered[rk] = r
              end
            end
            G.raceOrder = {}
            for rk = 1, #ordered do
              if ordered[rk] then G.raceOrder[rk] = ordered[rk].drv end
            end
            G.PHYS.creditRace(MP.localPlayer())
            G.finishMenuSave()
            if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
            if isGp then
              local sorted = {}
              for rk = 1, #ordered do
                if ordered[rk] then
                  local sr = ordered[rk]
                  G.gpLastPts[sr.drv] = G.GP_POINTS[rk] or 1
                  G.gpLastRank[sr.drv] = rk
                  sorted[rk] = sr
                end
              end
              G.spawnConfetti()
              G.state = "gp_standings"
              MP.endFocus = 1
              local pl = MP.localPlayer()
              sfx.play((pl and pl.rank <= 3) and "victory" or "clear")
            else
              local sorted = {}
              for rk = 1, #ordered do if ordered[rk] then sorted[rk] = ordered[rk] end end
              G.UI.enterRaceFinish(sorted)
            end
          end
        elseif cmd == "GP" and MP.role == "client" then
          local seq = tonumber(f[3]) or 0
          if seq ~= MP.lastGpSeq then
            MP.lastGpSeq = seq
            local nxt = f[4]
            local totS = MP.split(f[6] or "", ",")
            for d = 1, #G.DRIVERS do if totS[d] then G.gpTotals[d] = tonumber(totS[d]) or G.gpTotals[d] or 0 end end
            G.sortGpStandingsOrder()
            if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
            if nxt == "gp_standings" then G.state = "gp_standings"; MP.endFocus = 1
            elseif nxt == "podium" then G.UI.enterPodium()
            elseif nxt == "lobby" then MP.enterLobby() end
          end
        elseif cmd == "LEAVE" then
          if MP.role == "host" then
            local s = peerSlot(rip)
            if s then
              MP.peers[s] = nil
              for o = 2, 6 do                      -- mit dem Handy gehen auch seine weiteren Controller
                if MP.peers[o] and MP.peers[o].ip:sub(1, #rip + 1) == rip .. "#" then MP.peers[o] = nil end
              end
              MP.sendLobbyState()
            end
          elseif G.state == "finish" or G.state == "gp_standings" or G.state == "podium" then
            MP.notice("Runde beendet", "Der Host ist gegangen")
          elseif G.state == "mp_lobby" then
            MP.role = "search"; MP.found = {}; MP.lobbyRows = {}
            MP.lobbyStep = 1; MP.mpFocus = 1; MP.resetMenuNav(0.15)
            MP.notice("Raum geschlossen", "Der Host ist weg")
          end
        end
      end
    end

    -- Der Raum lebt weiter, waehrend der Gastgeber schon die Party einstellt
    if G.state == "mp_lobby" or (MP.role == "host" and G.state == "party" and not G.PARTY.S) then
      if MP.role == "host" then
        MP.advAccum = MP.advAccum + dt
        if MP.advAccum >= 0.55 then MP.advAccum = 0; MP.sendAdv() end
        MP.lobbyAccum = MP.lobbyAccum + dt
        if MP.lobbyAccum >= 0.25 then MP.lobbyAccum = 0; MP.sendLobbyState() end
        for s = 2, 6 do if MP.peers[s] and (now - MP.peers[s].lastRx) > 12.0 then MP.peers[s] = nil end end
      elseif MP.role == "client" then
        MP.pingAccum = MP.pingAccum + dt
        if MP.pingAccum >= 3.0 then
          MP.pingAccum = 0
          MP.sendClientCfg()
        end
      elseif MP.role == "search" then
        MP.pingAccum = MP.pingAccum + dt
        if MP.pingAccum >= 1.0 then
          MP.pingAccum = 0
          if MP.netOpen then net.send("broadcast", MP.PORT, "LKM|PING"); net.send("255.255.255.255", MP.PORT, "LKM|PING") end
        end
        for k, h in pairs(MP.found) do if (now - h.seen) > 4.0 then MP.found[k] = nil end end
      end
    elseif MP.active and (G.state == "race" or G.state == "countdown" or G.state == "intro") then
      if G.state == "countdown" and not G.cdSyncReady then
        G.cdWaitTimer = (G.cdWaitTimer or 0) + dt
        if MP.role == "host" then
          local allReady = true
          for s = 2, 6 do
            if MP.peers[s] and not (G.mpReadyPeers and G.mpReadyPeers[s]) then
              allReady = false; break
            end
          end
          if allReady or G.cdWaitTimer >= 6.0 then
            G.cdSyncReady = true
            G.cdTimer = 0; G.cdLast = 0
            MP.sendGoSync()
          end
        elseif MP.role == "client" then
          G.mpReadyTxAccum = (G.mpReadyTxAccum or 0) + dt
          if G.mpReadyTxAccum >= 0.35 then
            G.mpReadyTxAccum = 0
            MP.sendClientReady()
          end
          if G.cdWaitTimer >= 6.8 then
            G.cdSyncReady = true
            G.cdTimer = 0; G.cdLast = 0
          end
        end
      end
      MP.txAccum = MP.txAccum + dt
      local every = MP.role == "client" and TX_GUEST or TX_HOST
      if MP.txAccum >= every then MP.txAccum = math.min(MP.txAccum - every, every * 0.5); MP.sendPlayerFrame() end
      G.HINTS.send(dt)
    end
    G.GLIDE.tick(dt)      -- erst nach dem Senden: die gemeldete Uhrzeit gehoert zum gemeldeten Stand
  end

  --- Name der eingestellten Auflösung, wie er im Menue steht
  function MP.resName() return (G.pipeAvail and MP.RES_NAMES or RES_PLAIN)[G.res3dMode] or "?" end

  --- Stellt die Auflösung ein. Sie gilt fuer das einzelne Bild und fuer das geteilte am Fernseher (HUD.outputSize).
  function MP.setResMode(mode)
    G.res3dMode, G.drsEffMode = mode, mode
    G.drsTimer, G.drsHighTime = 0, 0
    game.save_kv("res3d", mode)
    if r3d and r3d.set_res then r3d.set_res(mode) end
  end

  function MP.cycleResMode(dir)
    local d = dir or 1
    -- set_res meldet den Modus, der wirklich gilt: passt einer nicht in den Speicher, bleibt der alte.
    -- Dann weitersuchen (aufwaerts landet man so nach dem hoechsten moeglichen wieder bei 320p).
    local mode = G.res3dMode
    for _ = 1, MP.maxResMode do
      mode = ((mode - 1 + d) % MP.maxResMode) + 1
      local got = r3d and r3d.set_res and r3d.set_res(mode)
      if (not got or got == mode) and (G.pipeAvail or RES_PLAIN[mode] ~= RES_PLAIN[mode + 1]) then break end
    end
    MP.setResMode(mode)
    sfx.play("click")
  end

  function MP.toggleSharpFilter()
    G.sharpFilter = not G.sharpFilter
    game.save_kv("filter_smooth", G.sharpFilter and 0 or 1)
    if gfx.set_filter then gfx.set_filter(not G.sharpFilter) end
    sfx.play("click")
  end

  function MP.setMenuStep(step)
    G.menuStep = G.clamp(step or 1, 1, 4)
    if G.menuStep ~= 2 then G.GARAGE.freeThumbs() end
    MP.menuFocus = G.MENU.enter(G.menuStep)
    game.set_hud(({ "Willkommen bei Lola Kart!", "Wer faehrt heute?", "Womit faehrst du?", (G.gameMode == "gp") and "Welcher Cup?" or "Welche Strecke?" })[G.menuStep])
    MP.resetMenuNav(0.12)
  end

  function MP.customDraftIndex(trackId)
    for i, tid in ipairs(MP.customDraft) do
      if tid == trackId then return i end
    end
    return nil
  end

  function MP.toggleCustomDraftTrack(trackId)
    local idx = MP.customDraftIndex(trackId)
    if idx then
      table.remove(MP.customDraft, idx)
    elseif #MP.customDraft < 10 then
      MP.customDraft[#MP.customDraft + 1] = trackId
    end
    sfx.play("click")
  end

  function MP.openCustomCupEditor()
    MP.customDraft = G.getGpTracks(5)
    MP.customCupOpen = true
    MP.customFocus = 1
    MP.customLastTrack = (MP.customDraft and MP.customDraft[1]) or 1
    MP.customWarnUntil = 0
    MP.resetMenuNav(0.14)
    sfx.play("click")
  end

  function MP.updateCustomCupEditor(dt, touches, confEdge, backEdge)
    local nTr = #G.TRACKS
    local maxF = nTr + 3 -- LEEREN, ABBRECHEN, SPEICHERN
    MP.customFocus = G.clamp(MP.customFocus or 1, 1, maxF)

    local function saveDraft()
      if #MP.customDraft < 2 then
        MP.customWarnUntil = game.time() + 2.2
        sfx.play("click")
        return
      end
      if G.getCupProgress(5) then G.clearCupProgress() end  -- alter Zwischenstand passt nicht mehr
      G.saveCustomGp(MP.customDraft)
      G.selGpCup = 5
      game.save_kv("gpcup", 5)
      MP.customCupOpen = false
      if G.state == "mp_lobby" then
        MP.mpFocus = 5
        MP.sendLobbyState()
      else
        MP.menuFocus = 5
      end
      MP.resetMenuNav(0.14)
      sfx.play("victory")
      game.set_hud("Eigener Cup gespeichert (" .. #MP.customDraft .. " Rennen)!")
    end

    if #touches > 0 and not G.menuTouchDown and G.touchCooldown <= 0 then
      G.menuTouchDown = true; G.touchCooldown = 0.05
      local tx, ty = touches[1].x, touches[1].y
      -- Strecken links in zwei Spalten, Knoepfe darunter: Lage wie in render/overlays.lua
      for tr = 1, nTr do
        local row = math.floor((tr - 1) / 2)
        local col = (tr - 1) % 2
        local bx = 28 + col * 192
        local by = 50 + row * 30.5
        if tx >= bx and tx <= bx + 184 and ty >= by and ty <= by + 28 then
          MP.customFocus = tr
          MP.customLastTrack = tr
          MP.toggleCustomDraftTrack(tr)
          return
        end
      end
      -- Aktions-Leiste unten
      if ty >= 262 and ty <= 306 then
        if tx >= 28 and tx <= 148 then
          MP.customFocus = nTr + 1; MP.customDraft = {}; sfx.play("click"); return
        elseif tx >= 158 and tx <= 304 then
          MP.customFocus = nTr + 2; MP.customCupOpen = false; MP.resetMenuNav(0.14); sfx.play("click"); return
        elseif tx >= 314 and tx <= 612 then
          MP.customFocus = nTr + 3; saveDraft(); return
        end
      end
      if tx < 16 or tx > 624 or ty < 10 or ty > 322 then
        MP.customCupOpen = false; MP.resetMenuNav(0.14); sfx.play("click")
      end
      return
    elseif #touches == 0 then
      G.menuTouchDown = false
    end

    local mvL, mvR, mvU, mvD = MP.pollMenuNav(dt)
    local f = MP.customFocus
    if mvL or mvR or mvU or mvD then
      if f <= nTr then
        local r = math.floor((f - 1) / 2); local c = (f - 1) % 2
        local lastR = math.floor((nTr - 1) / 2)
        if mvL and c == 1 then f = f - 1
        elseif mvR and c == 0 and f < nTr then f = f + 1
        elseif mvU and r > 0 then f = f - 2
        elseif mvD then f = (r < lastR) and math.min(nTr, f + 2) or (nTr + 3) end
        if f >= 1 and f <= nTr then MP.customLastTrack = f end
      else
        local bi = f - nTr -- 1=LEEREN, 2=ABBRECHEN, 3=SPEICHERN
        if mvL and bi > 1 then f = f - 1
        elseif mvR and bi < 3 then f = f + 1
        elseif mvU then f = (bi == 1) and math.max(1, nTr - 1) or nTr; MP.customLastTrack = f end
      end
      MP.customFocus = f
      sfx.play("click")
    end

    if confEdge then
      if f <= nTr then
        MP.toggleCustomDraftTrack(f)
      elseif f == nTr + 1 then
        MP.customDraft = {}; sfx.play("click")
      elseif f == nTr + 2 then
        MP.customCupOpen = false; MP.resetMenuNav(0.14); sfx.play("click")
      else
        saveDraft()
      end
    elseif backEdge then
      MP.customCupOpen = false; MP.resetMenuNav(0.14); sfx.play("click")
    end
  end

  function MP.returnToMainMenu()
    MP.paused = false; MP.menuQuitConfirm = false; MP.overlayPage = "root"
    MP.progOpen = false
    MP.verTapCount = 0; G.devPreview = false
    if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
    sfx.bgm(false); sfx.stop(); G.gpActive = false
    if G.playBgmTheme then G.playBgmTheme("menu", true) end
    MP.resetToSingle()
    if G.prepareMenuSprites then G.prepareMenuSprites() end
    G.state = "menu"; G.menuTouchDown = true; G.touchCooldown = 0.24
    MP.setMenuStep(G.menuStep or 1)
  end

  function MP.openProgressModal(tab)
    MP.progOpen = true
    MP.progTab = G.clamp(tab or 1, 1, 3)
    MP.progTrack = G.clamp(G.trackIdx or 5, 1, #G.TRACKS)
    MP.resetMenuNav(0.12)
    sfx.play("click")
  end

  function MP.updateProgressModal(dt, touches, confEdge, backEdge)
    local nTr = #G.TRACKS
    if #touches > 0 and not G.menuTouchDown and G.touchCooldown <= 0 then
      G.menuTouchDown = true; G.touchCooldown = 0.05
      local tx, ty = touches[1].x, touches[1].y
      if ty >= 46 and ty <= 72 then
        if tx >= 32 and tx <= 214 then MP.progTab = 1; sfx.play("click"); return
        elseif tx >= 229 and tx <= 411 then MP.progTab = 2; sfx.play("click"); return
        elseif tx >= 426 and tx <= 608 then MP.progTab = 3; sfx.play("click"); return end
      end
      if MP.progTab == 1 and tx >= 32 and tx <= 242 and ty >= 80 and ty <= 80 + nTr * MP.PROG_ROW then
        local idx = math.floor((ty - 80) / MP.PROG_ROW) + 1
        if idx >= 1 and idx <= nTr then
          MP.progTrack = idx
          sfx.play("click")
          return
        end
      end
      if tx >= 240 and tx <= 400 and ty >= 274 and ty <= 312 then
        MP.progOpen = false; MP.resetMenuNav(0.12); sfx.play("click"); return
      end
      if tx < 16 or tx > 624 or ty < 10 or ty > 322 then
        MP.progOpen = false; MP.resetMenuNav(0.12); sfx.play("click"); return
      end
      return
    elseif #touches == 0 then
      G.menuTouchDown = false
    end

    local mvL, mvR, mvU, mvD = MP.pollMenuNav(dt)
    if mvL and MP.progTab > 1 then MP.progTab = MP.progTab - 1; sfx.play("click")
    elseif mvR and MP.progTab < 3 then MP.progTab = MP.progTab + 1; sfx.play("click")
    elseif MP.progTab == 1 and mvU and MP.progTrack > 1 then MP.progTrack = MP.progTrack - 1; sfx.play("click")
    elseif MP.progTab == 1 and mvD and MP.progTrack < nTr then MP.progTrack = MP.progTrack + 1; sfx.play("click")
    elseif backEdge or confEdge then
      MP.progOpen = false; MP.resetMenuNav(0.12); sfx.play("click")
    end
  end

  function MP.openOptionsOverlay()
    MP.menuQuitConfirm = true
    MP.overlayPage = "root"
    MP.verTapCount = 0
    MP.verTapAt = 0
    MP.pauseFocus = 1
    MP.pauseNavCd = 0.18
    G.menuTouchDown, G.touchCooldown = true, 0.2         -- der Tipp, der hierher fuehrte, zaehlt nicht noch einmal
  end

  function MP.launchDevCelebration(mode)
    MP.menuQuitConfirm = false
    MP.overlayPage = "root"
    MP.verTapCount = 0
    G.devPreviewMode = (mode == "boo") and "boo" or "cheer"
    if mode == "boo" then
      -- Demo ohne Katze auf dem Podium: Fuchs #1, Ente #2 (neidisch), Dobby #3 -> Buuh-Tribuene!
      G.gpCupIdx = 3
      G.gpCupName = "Traum-Cup"
      G.gpTrackList = { 8, 9, 10 }
      G.gpDrivers = { 3, 4, 7, 8, 9, 6 }
      G.gpTotals = { [3]=30, [4]=24, [7]=18, [8]=12, [9]=6, [6]=3 }
      G.gpLastRank = { [3]=1, [4]=2, [7]=3, [8]=4, [9]=5, [6]=6 }
    else
      -- Rotiert Sieger-Katze (Lola -> Mr. Snuggles -> Oranger Kater), damit alle "<NAME> FOREVER!" testbar sind!
      local catCycle = { 1, 2, 5 }
      G.devCheerCatIdx = ((G.devCheerCatIdx or 0) % #catCycle) + 1
      local winCat = catCycle[G.devCheerCatIdx]
      local rest = {}
      for _, d in ipairs({ 3, 1, 2, 5, 4, 6 }) do
        if d ~= winCat and #rest < 5 then rest[#rest + 1] = d end
      end
      G.gpCupIdx = G.clamp(G.selGpCup or 1, 1, #G.GP_CUPS)
      G.gpCupName = G.getGpCup(G.gpCupIdx).name
      G.gpTrackList = G.getGpTracks(G.gpCupIdx)
      G.gpDrivers = { winCat, rest[1], rest[2], rest[3], rest[4], rest[5] }
      G.gpTotals = { [winCat]=30, [rest[1]]=24, [rest[2]]=18, [rest[3]]=12, [rest[4]]=6, [rest[5]]=3 }
      G.gpLastRank = { [winCat]=1, [rest[1]]=2, [rest[2]]=3, [rest[3]]=4, [rest[4]]=5, [rest[5]]=6 }
    end
    G.UI.enterPodium(true)
  end

  function MP.getSubmenuItems(page)
    if page == "audio" then
      local items = {
        { id = "engvol", kind = "cycle", label = "Motoren", value = (MP.VOL_NAMES[G.engVolIdx or 3] or "Normal") },
        { id = "bgmvol", kind = "cycle", label = "Musik", value = (MP.VOL_NAMES[G.bgmVolIdx or 3] or "Normal") },
        { id = "sfxvol", kind = "cycle", label = "Geräusche", value = (MP.VOL_NAMES[G.sfxVolIdx or 3] or "Normal") },
        { id = "back",   kind = "back",  label = "Zurück" },
      }
      if game.audio_out then table.insert(items, 1, { id = "audioout", kind = "cycle", label = "Ausgabe", value = audioOutLabel() }) end
      if G.TVSOUND.canChoose() then table.insert(items, 1, { id = "ear", kind = "cycle", label = "Ton hier", value = G.TVSOUND.earOn() and "An" or "Am Fernseher" }) end
      return items
    elseif page == "gfx" then
      local items = {
        { id = "res", kind = "cycle", label = "Auflösung", value = MP.resName() },
        { id = "drs", kind = "cycle", label = "Bei Ruckeln verkleinern", value = (G.drsOn and "An" or "Aus") },
      }
      if not G.pipeAvail then
        items[#items + 1] = { id = "filter", kind = "cycle", label = "Bild glätten", value = (G.sharpFilter and "Aus" or "An") }
      end
      if G.tvSplitAvail then
        items[#items + 1] = { id = "tvsplit", kind = "cycle", label = "Geteilter Bildschirm", value = (G.tvSplitOn and "An" or "Aus") }
        items[#items + 1] = { id = "tvside", kind = "cycle", label = "Bei 2 Spielern", value = (G.tvSplitSide and "Nebeneinander" or "Untereinander") }
      end
      items[#items + 1] = { id = "view", kind = "cycle", label = "Sichtweite", value = G.M3.VIEW_NAMES[G.viewMode] }
      if G.M3.on then
        items[#items + 1] = { id = "det3d", kind = "cycle", label = "3D-Details", value = G.M3.DETAIL_NAMES[G.detailMode or 0] }
        items[#items + 1] = { id = "obs2d", kind = "cycle", label = "Tiere und Hindernisse", value = (G.flatObstacles and "2D" or "3D") }
      end
      if G.SURF.offered() then
        items[#items + 1] = { id = "fx", kind = "cycle", label = "Effekte", value = G.SURF.NAMES[G.SURF.mode] }
      end
      if G.ATMO.offered() then
        items[#items + 1] = { id = "wfx", kind = "cycle", label = "Himmel und Wetter", value = G.ATMO.NAMES[G.ATMO.mode] }
      end
      if G.K3D.available() then
        items[#items + 1] = { id = "kart3d", kind = "cycle", label = "Karts", value = G.K3D.NAMES[G.K3D.mode] }
      end
      if G.TRAIL.available() then
        items[#items + 1] = { id = "driftfx", kind = "cycle", label = "Drift und Spuren", value = G.TRAIL.NAMES[G.TRAIL.mode] }
      end
      items[#items + 1] = { id = "back", kind = "back", label = "Zurück" }
      return items
    elseif page == "sky" then
      local W = G.WEATHER
      return {
        { id = "wtime", kind = "cycle", label = "Tageszeit", value = W.timeLabel() },
        { id = "wsky",  kind = "cycle", label = "Wetter", value = W.SKIES[W.sky] },
        { id = "back",  kind = "back",  label = "Zurück" },
      }
    elseif page == "ctrl" then
      local items = {}
      if G.hasImu then
        items[#items + 1] = { id = "imu", kind = "cycle", label = "Lenken durch Neigen", value = (G.imuOn and "An" or "Aus") }
        if G.imuOn then
          items[#items + 1] = { id = "imuzero", kind = "sub", label = G.IN.justZeroed() and "Genullt! So geht es geradeaus" or "Neigung nullen" }
        end
      end
      if G.IN.padApi then
        items[#items + 1] = { id = "ctrlmod", kind = "cycle", label = "Steuerung", value = G.IN.MODE_NAMES[G.ctrlMode] }
        items[#items + 1] = { id = "gasman", kind = "cycle", label = "Gas am Controller", value = (G.gasManual and "Selbst geben" or "Von allein") }
      end
      local T = G.IN.TAB5
      if T.kbd.set then items[#items + 1] = { id = "kbd", kind = "cycle", label = "Tastatur", value = T.kbd.names[T.kbd.sel] } end
      if T.turn.set then items[#items + 1] = { id = "turn", kind = "cycle", label = "Bildschirm drehen", value = T.turn.names[T.turn.sel] } end
      items[#items + 1] = { id = "assist", kind = "cycle", label = "Lenkhilfe", value = (G.assistOn and "An" or "Aus") }
      items[#items + 1] = { id = "back",   kind = "back",  label = "Zurück" }
      return items
    elseif page == "info" then
      local ip = (net and net.local_ip) and net.local_ip() or ""
      local sysNm = G.pipeAvail and "M5Stack Tab5" or "Android"
      return {
        { id = "info_ver",   kind = "info", label = "Version", value = (G.APP_VERSION or "3.0") },
        { id = "info_sys",   kind = "info", label = "Gerät", value = sysNm .. ((ip ~= "") and (" · " .. ip) or "") },
        { id = "info_stats", kind = "info", label = string.format("%d Strecken  ·  %d Fahrer  ·  %d Cups", #G.TRACKS, #G.DRIVERS, #G.GP_CUPS) },
        { id = "back",       kind = "back", label = "Zurück" },
      }
    elseif page == "dev" then
      local items = {
        { id = "dev_cheer",    kind = "primary", label = "Siegerehrung mit Jubel" },
        { id = "dev_boo",      kind = "warn",    label = "Siegerehrung mit Buhrufen" },
        { id = "sub_dev_prog", kind = "sub",     label = "Fortschritt und Items" },
        { id = "dev_shot",     kind = "sub",     label = "Kamera-Modus" },
      }
      if G.tvSplitAvail then
        local spNames = { "Aus", "2 Fenster", "4 Fenster" }
        local si = G.clamp(G.tvSplitDevIdx or 1, 1, 3)
        items[#items + 1] = { id = "dev_split", kind = "cycle", label = "Test geteilter Bildschirm", value = spNames[si] }
      end
      items[#items + 1] = { id = "back", kind = "back", label = "Zurück" }
      return items
    elseif page == "dev_prog" then
      local ulOn = G.PROG and G.PROG.devUnlockAll
      local fIdx = (G.PROG and G.PROG.devForceItem) or 0
      local fNm  = (G.PROG and G.PROG.DEV_ITEM_NAMES and G.PROG.DEV_ITEM_NAMES[fIdx + 1]) or "Zufall"
      return {
        { id = "dev_unlock",      kind = "cycle",   label = "Alles offen (Test)", value = (ulOn and "An" or "Aus") },
        { id = "dev_grant_step",  kind = "primary", label = "5 Aufgaben und 3 Leckerlis schenken" },
        { id = "dev_unlock_perm", kind = "primary", label = "Alles dauerhaft freischalten" },
        { id = "dev_item",        kind = "cycle",   label = "Item erzwingen", value = fNm },
        { id = "dev_reset_prog",  kind = "danger",  label = "Fortschritt löschen" },
        { id = "back",            kind = "back",    label = "Zurück" },
      }
    end
    return {}
  end

  function MP.getOverlayHeader(isPause)
    local p = MP.overlayPage or "root"
    if isPause then
      if p == "settings" then return "Einstellungen"
      elseif p == "audio" then return "Ton"
      elseif p == "gfx" then return "Bild"
      elseif p == "ctrl" then return "Steuerung"
      elseif p == "sky" then return "Tageszeit und Wetter", "Nur für " .. G.WEATHER.WHERE
      end
      local sub = (G.TRACKS[G.trackIdx] and G.TRACKS[G.trackIdx].name or "") .. " · " .. G.PICK.valueOf(G.PICK.TIER)
      return "Pause", sub
    else
      if p == "audio" then return "Ton"
      elseif p == "gfx" then return "Bild"
      elseif p == "ctrl" then return "Steuerung"
      elseif p == "sky" then return "Tageszeit und Wetter", "Nur für " .. G.WEATHER.WHERE
      elseif p == "info" then return "Info"
      elseif p == "dev" then return "Werkstatt", "Zum Ausprobieren"
      elseif p == "dev_prog" then return "Fortschritt und Items"
      end
      return "Optionen"
    end
  end

  -- Tageszeit und Wetter gibt es nur, wo die App sie malen kann (nicht auf dem Tab5)
  local function withSky(items, at)
    if G.ATMO.available() then table.insert(items, at, { id = "sub_sky", kind = "sub", label = "Tageszeit und Wetter" }) end
    return items
  end

  function MP.getPauseItems()
    local p = MP.overlayPage or "root"
    if p == "settings" then
      return withSky({
        { id = "sub_audio", kind = "sub",  label = "Ton" },
        { id = "sub_gfx",   kind = "sub",  label = "Bild" },
        { id = "sub_ctrl",  kind = "sub",  label = "Steuerung" },
        { id = "obst",      kind = "cycle", label = "Hindernisse", value = G.OBST.label() },
        { id = "wear",      kind = "cycle", label = "Verschleiß", value = G.WEAR.label() },
        game.app_menu and { id = "app", kind = "sub", label = "Anderes Spiel, neu laden" } or { id = "back", kind = "back", label = "Zurück" },
        game.app_menu and { id = "back", kind = "back", label = "Zurück" } or nil,
      }, 6)
    elseif p == "audio" or p == "gfx" or p == "ctrl" or p == "sky" then
      return MP.getSubmenuItems(p)
    end
    if MP.active then
      if MP.canEndRace() then
        return {
          { id = "resume",       kind = "primary", label = "Weiter zuschauen" },
          { id = "endrace",      kind = "warn",    label = "Rennen jetzt beenden" },
          { id = "sub_settings", kind = "sub",     label = "Einstellungen" },
          { id = "menu",         kind = "warn",    label = "Zum Hauptmenü" },
        }
      end
      return {
        { id = "resume",       kind = "primary", label = "Weiterfahren" },
        { id = "sub_settings", kind = "sub",     label = "Einstellungen" },
        { id = "menu",         kind = "warn",    label = "Zum Hauptmenü" },
        { id = "exit",         kind = "danger",  label = "Spiel beenden" },
      }
    end
    return {
      { id = "resume",       kind = "primary", label = "Weiterfahren" },
      { id = "restart",      kind = "sub",     label = "Rennen neu starten" },
      { id = "sub_settings", kind = "sub",     label = "Einstellungen" },
      { id = "menu",         kind = "warn",    label = "Zum Hauptmenü" },
      { id = "exit",         kind = "danger",  label = "Spiel beenden" },
    }
  end

  function MP.getMenuOptionsItems()
    local p = MP.overlayPage or "root"
    if p == "audio" or p == "gfx" or p == "ctrl" or p == "sky" or p == "info" or p == "dev" or p == "dev_prog" then
      return MP.getSubmenuItems(p)
    end
    local items = {
      { id = "sub_audio", kind = "sub",    label = "Ton" },
      { id = "sub_gfx",   kind = "sub",    label = "Bild" },
      { id = "sub_ctrl",  kind = "sub",    label = "Steuerung" },
      { id = "obst",      kind = "cycle",  label = "Hindernisse", value = G.OBST.label() },
      { id = "wear",      kind = "cycle",  label = "Verschleiß", value = G.WEAR.label() },
      { id = "name",      kind = "cycle",  label = "Dein Name", value = G.NAMES.mine ~= "" and G.NAMES.mine or "Keiner" },
      { id = "sub_info",  kind = "sub",    label = "Info" },
      { id = "exit",      kind = "danger", label = "Spiel beenden" },
      { id = "close",     kind = "back",   label = "Zurück" },
    }
    withSky(items, 6)
    if G.PARTY and G.PARTY.on then table.remove(items, 6) end      -- der Name steht waehrend einer Party fest
    -- Handy-App: Spiel wechseln und neu laden liegen in ihrem eigenen Menue
    if game.app_menu then table.insert(items, #items - 1, { id = "app", kind = "sub", label = "Anderes Spiel, neu laden" }) end
    return items
  end

  -- Grosszuegige, touch- und D-Pad-freundliche Geometrie (ab 8 Buttons enger, darunter steht der Hinweis).
  function MP.overlayLayout(count)
    if count <= 4 then return 160, 320, 42, 74, 52 end
    if count == 5 then return 160, 320, 36, 68, 44 end
    if count == 6 then return 160, 320, 32, 64, 38 end
    if count == 7 then return 160, 320, 28, 64, 32 end
    local step = 226 // count
    return 160, 320, step - 3, 64, step
  end
  MP.pauseLayout = MP.overlayLayout
  MP.optionsLayout = MP.overlayLayout

  local function execSharedSetting(id, dir)
    if id == "app" then game.app_menu(); sfx.play("click"); return true
    elseif id == "name" then
      MP.editName(function() if G.state == "mp_lobby" then MP.sendClientCfg() end end)
      return true
    end
    if id == "engvol" then
      MP.cycleEngVol(dir or 1); return true
    elseif id == "bgmvol" then
      MP.cycleBgmVol(dir or 1); return true
    elseif id == "sfxvol" then
      MP.cycleSfxVol(dir or 1); return true
    elseif id == "ear" then
      G.TVSOUND.toggleEar(); G.TVSOUND.update(); sfx.play("click"); return true
    elseif id == "audioout" then
      MP.cycleAudioOut(dir or 1); return true
    elseif id == "res" then
      MP.cycleResMode(dir or 1); return true
    elseif id == "drs" then
      G.drsOn = not G.drsOn; game.save_kv("drs", G.drsOn and 1 or 0)
      G.drsEffMode = G.res3dMode; G.drsTimer = 0; G.drsHighTime = 0
      if r3d and r3d.set_res then r3d.set_res(G.res3dMode) end
      sfx.play("click"); return true
    elseif id == "filter" then
      MP.toggleSharpFilter(); return true
    elseif id == "tvsplit" then
      if G.tvSplitAvail then
        G.tvSplitOn = not G.tvSplitOn
        game.save_kv("tvsplit", G.tvSplitOn and 1 or 0)
      end
      sfx.play("click"); return true
    elseif id == "tvside" then
      G.tvSplitSide = not G.tvSplitSide
      game.save_kv("tvside", G.tvSplitSide and 1 or 0)
      sfx.play("click"); return true
    elseif id == "imu" then
      if G.hasImu then G.imuOn = not G.imuOn; game.save_kv("imu", G.imuOn and 1 or 0) end
      sfx.play("click"); return true
    elseif id == "imuzero" then
      G.IN.zeroTilt(); return true
    elseif id == "kbd" or id == "turn" then
      G.IN.cycleTab5(G.IN.TAB5[id], dir); sfx.play("click"); return true
    elseif id == "obs2d" then
      G.M3.toggleObstacles(); sfx.play("click"); return true
    elseif id == "fx" then
      G.SURF.cycle(dir); sfx.play("click"); return true
    elseif id == "wfx" then
      G.ATMO.cycle(dir); sfx.play("click"); return true
    elseif id == "wtime" then
      G.WEATHER.cycleTime(dir); sfx.play("click"); return true
    elseif id == "wsky" then
      G.WEATHER.cycleSky(dir); sfx.play("click"); return true
    elseif id == "kart3d" then
      G.K3D.cycle(dir); sfx.play("click"); return true
    elseif id == "driftfx" then
      G.TRAIL.cycle(dir); sfx.play("click"); return true
    elseif id == "det3d" then
      G.M3.cycleDetail(dir); sfx.play("click"); return true   -- Kulisse aendert sich ab dem naechsten Streckenstart
    elseif id == "view" then
      G.M3.cycleView(dir); sfx.play("click"); return true
    elseif id == "obst" then
      G.OBST.cycle(dir); sfx.play("click"); return true   -- gilt ab dem naechsten Rennstart
    elseif id == "wear" then
      G.WEAR.cycle(); sfx.play("click"); return true      -- ebenso
    elseif id == "ctrlmod" then
      G.IN.cycleMode(dir); sfx.play("click"); return true
    elseif id == "gasman" then
      G.gasManual = not G.gasManual; game.save_kv("gasman", G.gasManual and 1 or 0)
      sfx.play("click"); return true
    elseif id == "assist" then
      G.assistOn = not G.assistOn; game.save_kv("assist3", G.assistOn and 1 or 0)
      sfx.play("click"); return true
    end
    return false
  end

  local function stepPauseBack()
    local p = MP.overlayPage or "root"
    if p == "audio" or p == "gfx" or p == "ctrl" or p == "sky" then
      MP.overlayPage = "settings"; MP.pauseFocus = 1; MP.resetMenuNav(0.10); sfx.play("click"); return "settings"
    elseif p == "settings" then
      MP.overlayPage = "root"; MP.pauseFocus = 1; MP.resetMenuNav(0.10); sfx.play("click"); return "root"
    end
    MP.paused = false; MP.overlayPage = "root"; sfx.play("click"); return "resume"
  end

  function MP.execPauseAction(act, dir)
    if act == "back" then return stepPauseBack()
    elseif act == "sub_settings" then MP.overlayPage = "settings"; MP.pauseFocus = 1; MP.resetMenuNav(0.10); sfx.play("click"); return act
    elseif act == "sub_audio" then MP.overlayPage = "audio"; MP.pauseFocus = 1; MP.resetMenuNav(0.10); sfx.play("click"); return act
    elseif act == "sub_gfx" then MP.overlayPage = "gfx"; MP.pauseFocus = 1; MP.resetMenuNav(0.10); sfx.play("click"); return act
    elseif act == "sub_ctrl" then MP.overlayPage = "ctrl"; MP.pauseFocus = 1; MP.resetMenuNav(0.10); sfx.play("click"); return act
    elseif act == "sub_sky" then MP.overlayPage = "sky"; MP.pauseFocus = 1; MP.resetMenuNav(0.10); sfx.play("click"); return act
    elseif execSharedSetting(act, dir) then return act
    elseif act == "resume" then sfx.play("click"); MP.paused = false; MP.overlayPage = "root"; G.menuTouchDown = true; G.touchCooldown = 0.2; return "resume"
    elseif act == "endrace" then sfx.play("click"); MP.paused = false; MP.overlayPage = "root"; MP.endNow = MP.canEndRace(); return "endrace"
    elseif act == "restart" then sfx.play("click"); MP.paused = false; MP.overlayPage = "root"; G.PHYS.startRace(); return "restart"
    elseif act == "menu" then sfx.play("click"); MP.returnToMainMenu(); return "menu"
    elseif act == "exit" then sfx.play("click"); MP.paused = false; MP.overlayPage = "root"; sfx.bgm(false); sfx.stop(); game.exit(); return "exit" end
    return nil
  end

  function MP.updatePauseMenu(dt, touches, confEdge, backEdge)
    local items = MP.getPauseItems()
    local count = #items
    MP.pauseFocus = G.clamp(MP.pauseFocus, 1, count)
    MP.pauseNavCd = math.max(0, MP.pauseNavCd - dt)
    if #touches > 0 and not G.menuTouchDown and G.touchCooldown <= 0 then
      G.menuTouchDown = true; G.touchCooldown = 0.05
      local tx, ty = touches[1].x, touches[1].y
      local bx, bw, bh, by0, step = MP.overlayLayout(count)
      local hit = false
      for i = 1, count do
        local by = by0 + (i - 1) * step
        if tx >= bx and tx <= bx + bw and ty >= by and ty <= by + bh then
          -- Umschalter "< WERT >": links antippen = zurueck, rechts = weiter
          local dir = (items[i].kind == "cycle" and tx < bx + 235) and -1 or 1
          MP.pauseFocus = i; hit = true; return MP.execPauseAction(items[i].id, dir)
        end
      end
      if not hit and (tx < 136 or tx > 504 or ty < 20 or ty > 312) then
        return stepPauseBack()
      end
      return nil
    elseif #touches == 0 then G.menuTouchDown = false end

    local mvL, mvR, mvU, mvD = MP.pollMenuNav(dt)
    local cur = items[MP.pauseFocus]
    if mvU then MP.pauseFocus = (MP.pauseFocus > 1) and (MP.pauseFocus - 1) or count; sfx.play("click")
    elseif mvD then MP.pauseFocus = (MP.pauseFocus < count) and (MP.pauseFocus + 1) or 1; sfx.play("click")
    elseif cur and cur.kind == "cycle" and (mvL or mvR) then
      return MP.execPauseAction(cur.id, mvL and -1 or 1)
    elseif cur and cur.kind == "sub" and mvR then
      return MP.execPauseAction(cur.id, 1)
    elseif cur and cur.kind == "back" and mvL then
      return stepPauseBack()
    end
    if confEdge and cur then return MP.execPauseAction(cur.id, 1)
    elseif backEdge then return stepPauseBack() end
    return nil
  end

  local function stepOptionsBack()
    local p = MP.overlayPage or "root"
    MP.verTapCount = 0
    if p == "dev_prog" then
      MP.overlayPage = "dev"; MP.pauseFocus = 3; MP.resetMenuNav(0.10); sfx.play("click")
    elseif p == "dev" then
      MP.overlayPage = "info"; MP.pauseFocus = 1; MP.resetMenuNav(0.10); sfx.play("click")
    elseif p == "audio" or p == "gfx" or p == "ctrl" or p == "sky" or p == "info" then
      MP.overlayPage = "root"; MP.pauseFocus = 1; MP.resetMenuNav(0.10); sfx.play("click")
    else
      MP.menuQuitConfirm = false; MP.overlayPage = "root"; sfx.play("click")
    end
  end

  local function execMenuOption(id, dir)
    if id == "close" or id == "back" then
      stepOptionsBack()
    elseif id == "sub_audio" then MP.overlayPage = "audio"; MP.pauseFocus = 1; MP.verTapCount = 0; MP.resetMenuNav(0.10); sfx.play("click")
    elseif id == "sub_gfx" then MP.overlayPage = "gfx"; MP.pauseFocus = 1; MP.verTapCount = 0; MP.resetMenuNav(0.10); sfx.play("click")
    elseif id == "sub_ctrl" then MP.overlayPage = "ctrl"; MP.pauseFocus = 1; MP.verTapCount = 0; MP.resetMenuNav(0.10); sfx.play("click")
    elseif id == "sub_sky" then MP.overlayPage = "sky"; MP.pauseFocus = 1; MP.verTapCount = 0; MP.resetMenuNav(0.10); sfx.play("click")
    elseif id == "sub_info" then MP.overlayPage = "info"; MP.pauseFocus = 1; MP.verTapCount = 0; MP.resetMenuNav(0.10); sfx.play("click")
    elseif id == "info_ver" then
      local now = game.time()
      if (now - (MP.verTapAt or 0)) > 2.5 then MP.verTapCount = 0 end
      MP.verTapCount = (MP.verTapCount or 0) + 1
      MP.verTapAt = now
      if MP.verTapCount >= 3 then
        MP.verTapCount = 0
        MP.overlayPage = "dev"
        MP.pauseFocus = 1
        MP.resetMenuNav(0.12)
        sfx.play("victory")
      else
        sfx.play("click")
      end
    elseif id == "info_sys" or id == "info_stats" then
      MP.verTapCount = 0; sfx.play("click")
    elseif id == "sub_dev_prog" then
      MP.overlayPage = "dev_prog"; MP.pauseFocus = 1; MP.resetMenuNav(0.10); sfx.play("click")
    elseif id == "dev_cheer" then
      MP.launchDevCelebration("cheer")
    elseif id == "dev_boo" then
      MP.launchDevCelebration("boo")
    elseif id == "dev_unlock" then
      if G.PROG then
        G.PROG.devUnlockAll = not G.PROG.devUnlockAll
        if (not G.PROG.devUnlockAll) then
          G.GARAGE.sync()
          if not G.PROG.isEffectUnlocked(G.PROG.fxSkin) then G.PROG.fxSkin = 1 end
          if not G.PROG.isGliderUnlocked(G.PROG.gliderSkin) then G.PROG.gliderSkin = 1 end
        end
        if G.prepareMenuSprites then G.prepareMenuSprites() end
        sfx.play("click")
      end
    elseif id == "dev_grant_step" then
      if G.PROG then G.PROG.grantStepProgress() end
      sfx.play("victory")
    elseif id == "dev_unlock_perm" then
      if G.PROG then G.PROG.unlockAllPermanent() end
      sfx.play("victory")
    elseif id == "dev_reset_prog" then
      if G.PROG then G.PROG.resetAll() end
      sfx.play("spin")
    elseif id == "dev_item" then
      if G.PROG then
        local n = #(G.PROG.DEV_ITEM_IDS or {}) + 1
        G.PROG.devForceItem = (((G.PROG.devForceItem or 0) + (dir or 1)) % n)
        sfx.play("click")
      end
    elseif id == "dev_split" then
      if G.tvSplitAvail then
        G.tvSplitDevIdx = (((G.tvSplitDevIdx or 1) - 1 + (dir or 1)) % 3) + 1
        sfx.play("click")
      end
    elseif id == "dev_shot" then
      MP.menuQuitConfirm = false
      MP.overlayPage = "root"
      sfx.play("click")
      if G.DEVSHOT then G.DEVSHOT.start(G.DEVSHOT.customCfg) end
    elseif execSharedSetting(id, dir) then
      return
    elseif id == "exit" then
      sfx.play("click"); sfx.stop(); game.exit()
    end
  end

  function MP.updateMenuSystemOverlay(dt, touches, confEdge, backEdge)
    local items = MP.getMenuOptionsItems()
    local count = #items
    MP.pauseFocus = G.clamp(MP.pauseFocus, 1, count)
    MP.pauseNavCd = math.max(0, MP.pauseNavCd - dt)
    if #touches > 0 and not G.menuTouchDown and G.touchCooldown <= 0 then
      G.menuTouchDown = true; G.touchCooldown = 0.05
      local tx, ty = touches[1].x, touches[1].y
      local bx, bw, bh, by0, step = MP.overlayLayout(count)
      local hit = false
      for i = 1, count do
        local by = by0 + (i - 1) * step
        if tx >= bx and tx <= bx + bw and ty >= by and ty <= by + bh then
          local dir = (items[i].kind == "cycle" and tx < bx + 235) and -1 or 1
          MP.pauseFocus = i; execMenuOption(items[i].id, dir); hit = true; break
        end
      end
      if not hit and (tx < 136 or tx > 504 or ty < 20 or ty > 312) then
        stepOptionsBack()
      end
      return
    elseif #touches == 0 then G.menuTouchDown = false end

    local mvL, mvR, mvU, mvD = MP.pollMenuNav(dt)
    local cur = items[MP.pauseFocus]
    if mvU then MP.pauseFocus = (MP.pauseFocus > 1) and (MP.pauseFocus - 1) or count; sfx.play("click")
    elseif mvD then MP.pauseFocus = (MP.pauseFocus < count) and (MP.pauseFocus + 1) or 1; sfx.play("click")
    elseif cur and cur.kind == "cycle" and (mvL or mvR) then
      execMenuOption(cur.id, mvL and -1 or 1)
    elseif cur and cur.kind == "sub" and mvR then
      execMenuOption(cur.id, 1)
    elseif cur and cur.kind == "back" and mvL then
      stepOptionsBack()
    end
    if confEdge and cur then execMenuOption(cur.id, 1)
    elseif backEdge then stepOptionsBack() end
  end

  --- Eigenen Namen eintippen; done laeuft danach (z. B. um die anderen zu informieren).
  function MP.editName(done)
    G.NAMEPAD.open({ text = G.NAMES.mine, done = function(text) G.NAMES.save(text); if done then done() end end })
  end

  function MP.updateLobby(dt, touches, confEdge, backEdge)
    local step = MP.lobbyStep or 1
    if MP.role == "search" then step = 1; MP.lobbyStep = 1
    elseif MP.role == "client" and step > 2 then step = 2; MP.lobbyStep = 2 end

    local list = (step == 1) and MP.getSortedFound() or {}
    local maxListF = 4 + math.min(#list, 4)
    if step == 1 and (MP.mpFocus or 1) >= 5 and (MP.mpFocus > maxListF) then
      MP.mpFocus = (#list > 0) and maxListF or 1
    end

    local function leaveToSearch()
      local party = MP.partyRoom
      MP.resetToSingle()
      if party then G.PARTY.openSetup() else MP.enterLobby() end        -- jeder zurueck dorthin, wo er herkam
      sfx.play("click")
    end

    local function joinHost(h)
      if not h then return end
      if (h.proto or 1) ~= MP.PROTO then
        sfx.play("spin")
        MP.notice("Andere Spielversion", "Bitte beide Geraete aktualisieren")
        return
      end
      MP.partyRoom = h.mode == "party"
      net.send(h.ip, h.port or MP.PORT, MP.joinPacket())
      sfx.play("click")
    end

    local function openOptions()
      MP.openOptionsOverlay()
      G.menuTouchDown = true; G.touchCooldown = 0.2
      sfx.play("click")
    end

    -- Strecke, Tempo, Runden usw. gehen bei jeder Aenderung an die Mitspieler
    local host = { changed = MP.sendLobbyState, start = function() MP.hostStartRace(true) end }

    local function search()
      MP.found = {}
      if MP.netOpen then net.send("broadcast", MP.PORT, "LKM|PING"); net.send("255.255.255.255", MP.PORT, "LKM|PING") end
      sfx.play("click")
    end

    local function toMainMenu() MP.resetToSingle(); G.state = "menu"; G.MENU.garage = false; MP.setMenuStep(1) end

    --- Schritt 2: was der Bereich des ersten Spielers nicht selbst erledigt (render/lobby_seats.lua)
    local function ownSeat(act)
      if act == "next" and MP.role == "host" then MP.setLobbyStep(3)
      elseif act == "tabs" then MP.mpFocus = G.LOBBY.TAB + 2
      elseif act == "leave" then
        if MP.humanCount() < 2 or (MP.role == "client" and #G.extraSeats() == 0) then leaveToSearch()
        else MP.mpFocus = G.LOBBY.TAB + 1 end          -- erst auf "Verlassen" zeigen: Sonst fliegen alle aus dem Raum
      end
    end
    local seated = G.SEATS.on()
    if seated and G.SEATS.justReady() then MP.mpFocus = 1 end

    --- Fokus f ausloesen; dir = Richtung in Zeilen zum Durchschalten.
    local function activate(f, dir)
      MP.mpFocus = f
      if f == G.LOBBY.OPTIONS then openOptions()
      elseif f > G.LOBBY.TAB and f < G.LOBBY.OPTIONS then
        if f == G.LOBBY.TAB + 1 then if step > 1 then leaveToSearch() end else MP.setLobbyStep(f - G.LOBBY.TAB) end
      elseif step == 1 then
        if f == 1 then MP.startHosting()
        elseif f == 2 then search()
        elseif f == 3 then openOptions()
        elseif f == 4 then toMainMenu()
        else joinHost(list[f - 4]) end
      elseif step == 3 then
        if f == 1 then
          G.gameMode = (G.gameMode == "gp") and "single" or "gp"
          game.save_kv("mode", (G.gameMode == "gp") and 1 or 2); MP.sendLobbyState(); sfx.play("click")
        elseif f <= 4 then G.PICK.cycle(G.LOBBY.SETUP[f], dir, host)
        else MP.setLobbyStep(f == 5 and 2 or 4) end
      end
    end

    -- 1) Touch-Steuerung
    if #touches > 0 and not G.menuTouchDown and G.touchCooldown <= 0 then
      G.menuTouchDown = true; G.touchCooldown = 0.05
      local tx, ty = touches[1].x, touches[1].y
      local tab = G.LOBBY.tabAt(tx, ty)
      if tab == 1 then leaveToSearch()
      elseif tab then MP.setLobbyStep(tab)
      elseif G.LOBBY.onOptions(tx, ty) then openOptions()
      elseif seated then ownSeat(G.SEATS.touch(tx, ty))
      elseif step == 4 then MP.mpFocus = G.PICK.touch(tx, ty, host) or MP.mpFocus
      else
        local f, dir = G.LOBBY.hit(step, tx, ty)
        if f then activate(f, dir or 1) end
      end
      return
    elseif #touches == 0 then
      G.menuTouchDown = false
    end

    -- 2) Gamepad / D-Pad / Analog-Stick / Tastatur-Steuerung
    local mvL, mvR, mvU, mvD = MP.pollMenuNav(dt)
    local f = MP.mpFocus or 1
    if seated and f < G.LOBBY.TAB then
      ownSeat(G.SEATS.input(G.SEATS.me(), mvL, mvR, mvU, mvD, confEdge, backEdge, MP.pollMore()))
      return
    end
    if mvL or mvR or mvU or mvD then
      local was, dir = f, mvR and 1 or -1
      local first = ({ 1, MP.role == "host" and 4 or 1, 1, G.PICK.current and G.PICK.current() or 1 })[step]
      if f == G.LOBBY.OPTIONS then
        if mvU then f = ({ 4, 5, 6, MP.FOCUS_START })[step] end
      elseif f > G.LOBBY.TAB and f < G.LOBBY.OPTIONS then
        if mvD then f = first
        elseif mvL or mvR then f = G.LOBBY.TAB + G.clamp(f - G.LOBBY.TAB + dir, 1, G.LOBBY.tabCount()) end
      elseif step == 1 then
        if f <= 4 then
          if mvU then f = (f > 1) and f - 1 or "tabs"
          elseif mvD then f = (f < 4) and f + 1 or "foot"
          elseif mvR and #list > 0 then f = 5 end
        elseif mvL then f = 1
        elseif mvU then f = (f > 5) and f - 1 or "tabs"
        elseif mvD then f = (f < maxListF) and f + 1 or "foot" end
      elseif step == 3 then
        f = G.clamp(f, 1, 6)
        if f <= 4 then
          if mvU then f = (f > 1) and f - 1 or "tabs"
          elseif mvD then f = (f < 4) and f + 1 or 6
          else activate(f, dir) return end
        elseif mvU then f = 4
        elseif mvD then f = "foot"
        elseif mvL then f = 5
        elseif mvR then f = 6 end
      else
        f = G.PICK.move(f, mvL, mvR, mvU, mvD, host)
      end
      if f == "tabs" then f = G.LOBBY.TAB + step elseif f == "foot" then f = G.LOBBY.OPTIONS end
      MP.mpFocus = f
      if f ~= was then sfx.play("click") end
    end

    if confEdge then
      if step == 4 and (f < G.LOBBY.TAB or f > G.LOBBY.OPTIONS) then MP.mpFocus = G.PICK.confirm(f, host) or f
      else activate(f, 1) end
    elseif backEdge then
      if step == 1 then toMainMenu()
      elseif step == 2 then MP.mpFocus = 1             -- von den Reitern zurueck in den eigenen Bereich
      else MP.setLobbyStep(step - 1) end
    end
  end
end
