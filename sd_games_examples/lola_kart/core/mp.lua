return function(G)
  local MP = G.MP
  -- Fokus-Indizes der Buttons in Menue-Schritt 4 (Strecken/Cups belegen 1..N)
  MP.FOCUS_EDIT, MP.FOCUS_KART, MP.FOCUS_START = 100, 101, 102
  MP.customCupOpen = false
  MP.customDraft = {}
  MP.customFocus = 1
  MP.customWarnUntil = 0
  MP.progOpen = false
  MP.progTab = 1       -- 1=STRECKEN, 2=KARRIERE, 3=BELOHNUNGEN
  MP.progScroll = 0
  MP.progTrack = 5
  MP.gpPreviewPinIdx = nil
  MP.gpPreviewPinCup = 0
  MP.customLastTrack = 1

  --- Streckenkarte `tr` in Menue-Schritt 4 (Einzelrennen): x, y, Breite, Hoehe.
  --- 2-spaltiges Raster; bei ungerader Anzahl ist die letzte Karte breit. Ab 9 Strecken
  --- ruecken die Karten zusammen, damit der Tipp-Text darunter frei bleibt.
  function MP.trackCardRect(tr, nTr)
    local row, col = math.floor((tr - 1) / 2), (tr - 1) % 2
    local step, h = 48, 42
    if nTr > 8 then step, h = 41, 37 end
    if nTr > 10 then step, h = 35, 32 end
    local bw = (tr == nTr and nTr % 2 == 1) and 384 or 188
    return 20 + col * 196, 58 + row * step, bw, h
  end

  --- Zeilen der Cup-Liste in Menue-Schritt 4: Zeilenhoehe und Textversatz je nach Streckenanzahl
  --- (ab 10 Strecken enger, damit die Rekord-Zeile darunter frei bleibt).
  function MP.gpRowMetrics(nTr)
    local rowH = (nTr > 9) and 19 or ((nTr > 8) and 21 or ((nTr > 7) and 23 or 26))
    return rowH, (rowH < 21) and 5 or ((rowH < 23) and 6 or 7)
  end
  MP.PORT = 42110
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
  MP.VOL_NAMES = { "AUS", "LEISE", "NORMAL", "LAUT" }
  MP.VOL_GAINS = { 0.0, 0.35, 0.70, 1.0 }
  MP.overlayPage = "root" -- "root" | "settings" | "audio" | "gfx" | "ctrl"

  function MP.applyAudioLevels()
    local bg = MP.VOL_GAINS[G.clamp(G.bgmVolIdx or 3, 1, 4)] or 0.70
    local eg = MP.VOL_GAINS[G.clamp(G.engVolIdx or 3, 1, 4)] or 0.70
    local sg = MP.VOL_GAINS[G.clamp(G.sfxVolIdx or 3, 1, 4)] or 0.70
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

  function MP.localPlayer()
    return G.racers[MP.localSlot()]
  end

  function MP.hideTouchButtons()
    return MP.hasPad and ((game.time() - MP.lastTouchAt) > 3.0)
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

  function MP.cleanName(s)
    if not s or s == "" then return "Spieler" end
    return (string.gsub(tostring(s), "[|;:\r\n]", ""))
  end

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
      MP.mpFocus = 1
    else
      MP.mpFocus = (G.gameMode == "gp") and G.clamp(G.selGpCup or 1, 1, #G.GP_CUPS) or G.clamp(G.trackIdx or 1, 1, #G.TRACKS)
    end
    MP.resetMenuNav(0.12)
    if not silent then sfx.play("click") end
  end

  function MP.sendClientCfg()
    if MP.role == "client" and MP.hostIp ~= "" and MP.netOpen then
      net.send(MP.hostIp, MP.PORT, string.format("LKM|CFG|%d|%d|%d|%d", MP.slot, G.selDriver, G.selKart, G.selKartCol))
    elseif MP.role == "host" then
      MP.sendLobbyState()
    end
  end

  function MP.enterLobby()
    G.state = "mp_lobby"
    MP.menuQuitConfirm = false
    MP.openNet()
    MP.hostIp = (net and net.local_ip) and net.local_ip() or ""
    if MP.role == "host" then
      MP.lobbyStep = 2; MP.mpFocus = 4
    elseif MP.role == "client" then
      MP.lobbyStep = 2; MP.mpFocus = 1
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

  function MP.startHosting()
    MP.openNet()
    MP.role = "host"; MP.slot = 1; MP.peers = {}; MP.found = {}
    MP.hostIp = (net and net.local_ip) and net.local_ip() or ""
    MP.hostName = MP.cleanName((net and net.device_name) and net.device_name() or "Host")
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

  function MP.sendItem(kind, z, x, tgt)
    MP.sendToHostOrAll(string.format("LKM|ITEM|%d|%s|%.1f|%.2f|%d", MP.localSlot(), tostring(kind), z or 0, x or 0, tgt or 0))
  end

  function MP.sendHit(targetSlot)
    if targetSlot then MP.sendToHostOrAll(string.format("LKM|HIT|%d|%d", targetSlot, MP.localSlot())) end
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
    local pkt = string.format("LKM|FINISH|%d|%d|%s", MP.raceSeq, G.gpActive and 1 or 0, table.concat(parts, ";"))
    for _ = 1, 4 do MP.sendToHostOrAll(pkt) end
  end

  function MP.buildHostGrid(freshGp)
    MP.gridCfg = {}
    local myName = MP.cleanName((net and net.device_name) and net.device_name() or "Host")
    MP.gridCfg[1] = { drv = G.selDriver, kart = G.selKart, kcol = G.selKartCol, isHuman = true, name = myName }
    local usedDrv = { [G.selDriver] = true }
    for s = 2, 6 do
      local p = MP.peers[s]
      if p then
        MP.gridCfg[s] = { drv = p.drv, kart = p.kart, kcol = p.kcol, isHuman = true, name = p.name }
        usedDrv[p.drv] = true
      end
    end
    local nextAiDrv = 1
    for s = 2, 6 do
      if not MP.gridCfg[s] then
        while usedDrv[nextAiDrv] and nextAiDrv < #G.DRIVERS do nextAiDrv = nextAiDrv + 1 end
        usedDrv[nextAiDrv] = true
        local def = G.DRIVERS[nextAiDrv] or G.DRIVERS[1]
        MP.gridCfg[s] = {
          drv = nextAiDrv,
          kart = def.defKart or (((s - 1) % #G.KARTS) + 1),
          kcol = def.defCol  or (((s + 1) % #G.KART_COLORS) + 1),
          isHuman = false, name = "KI-" .. def.name
        }
      end
    end
    if G.gameMode == "gp" then
      if freshGp then
        G.gpCupIdx = G.clamp(G.selGpCup or 1, 1, #G.GP_CUPS)
        G.gpTrackList = G.getGpTracks(G.gpCupIdx)
        G.gpCupName = G.getGpCup(G.gpCupIdx).name
        G.gpActive = true; G.gpRaceIdx = 1; G.trackIdx = G.gpTrackList[1] or 1
        G.gpDrivers = {}; G.gpTotals = {}; G.gpLastPts = {}; G.gpLastRank = {}
        for s = 1, 6 do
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
    MP.raceSeq = MP.raceSeq + 1
    local slotParts = {}
    for s = 1, 6 do
      local g = MP.gridCfg[s]
      slotParts[s] = string.format("%d:%d:%d:%d:%s", g.drv, g.kart, g.kcol, g.isHuman and 1 or 0, g.name)
    end
    local gpListStr = (G.gpActive and G.gpTrackList and #G.gpTrackList > 0) and table.concat(G.gpTrackList, ",") or ""
    local pkt = string.format("LKM|START|%d|%s|%d|%d|%d|%s|%d|%d|%s",
      MP.raceSeq, G.gameMode, G.trackIdx, G.speedTier, G.gpActive and G.gpRaceIdx or 0, table.concat(slotParts, ";"), G.aiDiff or 2, G.gpCupIdx or G.selGpCup or 1, gpListStr)
    for _ = 1, 4 do MP.sendToHostOrAll(pkt) end
    G.PHYS.startRace()
  end

  function MP.sendAdv(dstIp, dstPort)
    if MP.role ~= "host" or not MP.netOpen then return end
    local myIp = (net and net.local_ip) and net.local_ip() or MP.hostIp
    local myName = MP.cleanName((net and net.device_name) and net.device_name() or "Tab5")
    local pkt = string.format("LKM|ADV|%s|%d|%d|%s|%d|%s", myName, G.trackIdx, G.speedTier, G.gameMode, MP.humanCount(), myIp)
    net.send(dstIp or "broadcast", dstPort or MP.PORT, pkt)
    if not dstIp then net.send("255.255.255.255", MP.PORT, pkt) end
  end

  function MP.sendLobbyState()
    if MP.role ~= "host" or not MP.netOpen then return end
    local myName = MP.cleanName((net and net.device_name) and net.device_name() or "Tab5")
    local parts = { string.format("1:%s:%d:%d:%d:1", myName, G.selDriver, G.selKart, G.selKartCol) }
    for s = 2, 6 do
      local p = MP.peers[s]
      if p then parts[#parts + 1] = string.format("%d:%s:%d:%d:%d:1", s, p.name, p.drv, p.kart, p.kcol) end
    end
    MP.sendToHostOrAll(string.format("LKM|LOBBY|%s|%d|%d|%d|%s|%d|%d", G.gameMode, G.trackIdx, G.speedTier, G.gpRaceIdx, table.concat(parts, ";"), G.aiDiff or 2, G.selGpCup or 1))
  end

  function MP.sendPlayerFrame()
    if not MP.netOpen or not MP.active then return end
    local pl = MP.localPlayer()
    if not pl then return end
    MP.seq = MP.seq + 1
    local flg = (pl.spinTimer > 0 and 1 or 0) + (pl.starTimer > 0 and 2 or 0) + (pl.boostTimer > 0 and 4 or 0) +
                (G.drifting and 8 or 0) + (pl.finished and 16 or 0)
    if MP.role == "client" and MP.hostIp ~= "" then
      net.send(MP.hostIp, MP.PORT, string.format("LKM|K|%d|%d|%.1f|%.3f|%.1f|%.3f|%.2f|%d|%.1f|%d|%.2f",
        MP.slot, MP.seq, pl.z, pl.x, pl.speed, pl.relYaw or 0, pl.steerVis or 0, pl.lap or 1, G.hopZ or 0, flg, pl.finishTime or 0))
    elseif MP.role == "host" then
      local rows = {}
      for s = 1, #G.racers do
        local r = G.racers[s]
        local rf = (r.spinTimer > 0 and 1 or 0) + (r.starTimer > 0 and 2 or 0) + (r.boostTimer > 0 and 4 or 0) +
                   ((r.isPlayer and G.drifting or r.netDrift) and 8 or 0) + (r.finished and 16 or 0)
        local hz = r.isPlayer and (G.hopZ or 0) or (r.netHopZ or 0)
        rows[s] = string.format("%d:%.1f:%.3f:%.1f:%.3f:%.2f:%d:%.1f:%d:%.2f",
          s, r.z, r.x, r.speed, r.relYaw or 0, r.steerVis or 0, r.lap or 1, hz, rf, r.finishTime or 0)
      end
      MP.sendToHostOrAll(string.format("LKM|W|%d|%.2f|%s", MP.seq, G.raceTime, table.concat(rows, ";")))
    end
  end

  function MP.pollNet(dt)
    if not MP.netOpen or not net or not net.recv then return end
    local now = game.time()
    for _ = 1, 24 do
      local msg, rip, rport = net.recv()
      if not msg then break end
      local f = MP.split(msg, "|")
      if f[1] == "LKM" then
        local cmd = f[2]
        if cmd == "PING" and MP.role == "host" and G.state == "mp_lobby" then
          MP.sendAdv(rip, rport)
        elseif cmd == "ADV" and MP.role == "search" then
          local ip = (f[8] and f[8] ~= "") and f[8] or rip
          MP.found[ip .. ":" .. tostring(rport or MP.PORT)] = {
            ip = ip, port = rport or MP.PORT, name = f[3] or "Host",
            tr = tonumber(f[4]) or 1, tier = tonumber(f[5]) or 1,
            mode = f[6] or "single", humans = tonumber(f[7]) or 1, seen = now,
          }
        elseif cmd == "JOIN" and MP.role == "host" then
          local freeSlot = nil
          for s = 2, 6 do
            local p = MP.peers[s]
            if p and p.ip == rip then freeSlot = s; break end
            if not p and not freeSlot then freeSlot = s end
          end
          if freeSlot then
            MP.peers[freeSlot] = {
              ip = rip, port = MP.PORT, name = MP.cleanName(f[3]),
              drv = G.clamp(tonumber(f[4]) or 1, 1, #G.DRIVERS),
              kart = G.clamp(tonumber(f[5]) or 1, 1, #G.KARTS),
              kcol = G.clamp(tonumber(f[6]) or 1, 1, #G.KART_COLORS), lastRx = now,
            }
            net.send(rip, MP.PORT, string.format("LKM|WELCOME|%d|%s", freeSlot, MP.hostName or "Host"))
            MP.sendLobbyState(); sfx.play("click")
          end
        elseif cmd == "WELCOME" and (MP.role == "search" or MP.role == "client") then
          MP.role = "client"; MP.slot = G.clamp(tonumber(f[3]) or 2, 2, 6)
          MP.hostIp = rip; MP.hostName = f[4] or "Host"; MP.lastPacketAt = now
          MP.lobbyStep = 2; MP.mpFocus = 1; MP.resetMenuNav(0.15)
          sfx.play("click"); game.set_hud("Verbunden als Slot " .. MP.slot .. " · Warte auf Host")
        elseif cmd == "CFG" and MP.role == "host" then
          local s = tonumber(f[3])
          if s and MP.peers[s] then
            MP.peers[s].drv  = G.clamp(tonumber(f[4]) or 1, 1, #G.DRIVERS)
            MP.peers[s].kart = G.clamp(tonumber(f[5]) or 1, 1, #G.KARTS)
            MP.peers[s].kcol = G.clamp(tonumber(f[6]) or 1, 1, #G.KART_COLORS)
            MP.peers[s].lastRx = now; MP.sendLobbyState()
          end
        elseif cmd == "LOBBY" and MP.role == "client" then
          MP.lastPacketAt = now
          G.gameMode  = (f[3] == "gp") and "gp" or "single"
          G.trackIdx  = G.clamp(tonumber(f[4]) or 1, 1, #G.TRACKS)
          G.speedTier = G.clamp(tonumber(f[5]) or 1, 1, #G.SPEED_TIERS)
          G.gpRaceIdx = tonumber(f[6]) or 1
          if f[8] then G.aiDiff = G.clamp(tonumber(f[8]) or G.aiDiff, 1, #G.AI_DIFFS) end
          if f[9] then G.selGpCup = G.clamp(tonumber(f[9]) or G.selGpCup or 1, 1, #G.GP_CUPS) end
          MP.lobbyRows = {}
          for _, ent in ipairs(MP.split(f[7] or "", ";")) do
            local p = MP.split(ent, ":")
            local s = tonumber(p[1])
            if s and s >= 1 and s <= 6 then
              MP.lobbyRows[s] = { name = p[2] or ("P" .. s), drv = tonumber(p[3]) or 1, kart = tonumber(p[4]) or 1, kcol = tonumber(p[5]) or 1, isHuman = (p[6] == "1") }
            end
          end
        elseif cmd == "START" and MP.role == "client" then
          local seq = tonumber(f[3]) or 0
          if seq ~= MP.lastStartSeq then
            MP.lastStartSeq = seq; MP.lastPacketAt = now
            G.gameMode  = (f[4] == "gp") and "gp" or "single"
            G.trackIdx  = G.clamp(tonumber(f[5]) or 1, 1, #G.TRACKS)
            G.speedTier = G.clamp(tonumber(f[6]) or 1, 1, #G.SPEED_TIERS)
            if f[9] then G.aiDiff = G.clamp(tonumber(f[9]) or G.aiDiff, 1, #G.AI_DIFFS) end
            local gpr = tonumber(f[7]) or 0
            MP.gridCfg = {}
            for _, ent in ipairs(MP.split(f[8] or "", ";")) do
              local p = MP.split(ent, ":")
              local s = #MP.gridCfg + 1
              if s <= 6 then
                MP.gridCfg[s] = {
                  drv = G.clamp(tonumber(p[1]) or 1, 1, #G.DRIVERS),
                  kart = G.clamp(tonumber(p[2]) or 1, 1, #G.KARTS),
                  kcol = G.clamp(tonumber(p[3]) or 1, 1, #G.KART_COLORS),
                  isHuman = (p[4] == "1"), name = p[5] or ("Spieler " .. s),
                }
              end
            end
            MP.active = true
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
                for s = 1, 6 do local d = MP.gridCfg[s].drv; G.gpDrivers[s] = d; G.gpTotals[d] = 0; G.gpLastPts[d] = 0; G.gpLastRank[d] = 6 end
              end
            else
              G.gpActive = false
            end
            G.PHYS.startRace()
          end
        elseif cmd == "K" and MP.role == "host" and #G.racers >= 6 then
          local s = tonumber(f[3])
          if s and s >= 2 and s <= 6 and G.racers[s] then
            if MP.peers[s] then MP.peers[s].lastRx = now end
            local r = G.racers[s]
            r.netZ = tonumber(f[5]) or r.z; r.netX = tonumber(f[6]) or r.x; r.netSpeed = tonumber(f[7]) or r.speed
            r.netYaw = tonumber(f[8]) or 0; r.netSteerVis = tonumber(f[9]) or 0; r.netLap = tonumber(f[10]) or r.lap; r.netHopZ = tonumber(f[11]) or 0
            local flg = tonumber(f[12]) or 0
            r.spinTimer = ((flg % 2) >= 1) and math.max(r.spinTimer, 0.25) or 0
            r.starTimer = ((math.floor(flg / 2) % 2) >= 1) and math.max(r.starTimer, 0.25) or 0
            r.boostTimer = ((math.floor(flg / 4) % 2) >= 1) and math.max(r.boostTimer, 0.25) or 0
            r.netDrift = ((math.floor(flg / 8) % 2) >= 1)
            if (math.floor(flg / 16) % 2) >= 1 and not r.finished then r.finished = true; r.finishTime = tonumber(f[13]) or G.raceTime end
            r.netRxAt = now
          end
        elseif cmd == "W" and MP.role == "client" and #G.racers >= 6 then
          MP.lastPacketAt = now
          for _, ent in ipairs(MP.split(f[5] or "", ";")) do
            local p = MP.split(ent, ":")
            local s = tonumber(p[1])
            if s and s ~= MP.slot and G.racers[s] then
              local r = G.racers[s]
              r.netZ = tonumber(p[2]) or r.z; r.netX = tonumber(p[3]) or r.x; r.netSpeed = tonumber(p[4]) or r.speed
              r.netYaw = tonumber(p[5]) or 0; r.netSteerVis = tonumber(p[6]) or 0; r.netLap = tonumber(p[7]) or r.lap; r.netHopZ = tonumber(p[8]) or 0
              local flg = tonumber(p[9]) or 0
              r.spinTimer = ((flg % 2) >= 1) and math.max(r.spinTimer, 0.25) or 0
              r.starTimer = ((math.floor(flg / 2) % 2) >= 1) and math.max(r.starTimer, 0.25) or 0
              r.boostTimer = ((math.floor(flg / 4) % 2) >= 1) and math.max(r.boostTimer, 0.25) or 0
              r.netDrift = ((math.floor(flg / 8) % 2) >= 1)
              if (math.floor(flg / 16) % 2) >= 1 and not r.finished then r.finished = true; r.finishTime = tonumber(p[10]) or G.raceTime end
              r.netRxAt = now
            end
          end
        elseif cmd == "ITEM" then
          local srcSlot = tonumber(f[3])
          if srcSlot ~= MP.localSlot() then
            local kind, iz, ix, itgt = f[4], tonumber(f[5]) or 0, tonumber(f[6]) or 0, tonumber(f[7]) or 0
            if kind == "napf" then G.traps[#G.traps + 1] = { z = iz, x = ix, life = 18.0 }
            elseif kind == "bricks" then G.traps[#G.traps + 1] = { z = iz, x = ix, life = 22.0, kind = "bricks" }
            elseif kind == "soccer" then G.yarns[#G.yarns + 1] = { z = iz, x = ix, vx = (ix > 0) and -0.55 or 0.55, kind = "soccer", owner = srcSlot, life = 5.2 }
            elseif kind == "yarn" then
              local tSl = (itgt >= 1 and itgt <= 6) and itgt or nil
              G.yarns[#G.yarns + 1] = { z = iz, x = ix, target = tSl, owner = srcSlot, life = 5.5 }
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
            if pl and pl.starTimer <= 0 and pl.spinTimer <= 0 then
              pl.spinTimer = 1.4; pl.speed = pl.speed * 0.4; sfx.play("spin"); G.showBubble("Getroffen!", 1.3, G.C.pink)
            end
          elseif MP.role == "host" and tgtSlot and MP.peers[tgtSlot] then
            net.send(MP.peers[tgtSlot].ip, MP.peers[tgtSlot].port, msg)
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
            local s = tonumber(f[3])
            if s and MP.peers[s] then MP.peers[s] = nil; MP.sendLobbyState() end
          elseif cmd == "LEAVE" and G.state == "mp_lobby" then
            MP.role = "search"; MP.found = {}; MP.lobbyRows = {}
            MP.lobbyStep = 1; MP.mpFocus = 1; MP.resetMenuNav(0.15)
            G.showBubble("Host hat Raum geschlossen", 1.8, G.C.red)
          end
        end
      end
    end

    if G.state == "mp_lobby" then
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
      if MP.txAccum >= 0.033 then MP.txAccum = 0; MP.sendPlayerFrame() end
    end
  end

  function MP.cycleResMode(dir)
    local d = dir or 1
    G.res3dMode = ((G.res3dMode - 1 + d) % MP.maxResMode) + 1
    G.drsEffMode = G.res3dMode
    G.drsTimer = 0
    G.drsHighTime = 0
    game.save_kv("res3d", G.res3dMode)
    if r3d and r3d.set_res then r3d.set_res(G.res3dMode) end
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
    if G.menuStep == 1 then
      MP.menuFocus = (G.gameMode == "single") and 2 or 1
      game.set_hud("1/4: Modus & Tempo waehlen")
    elseif G.menuStep == 2 then
      MP.menuFocus = G.clamp(G.selDriver or 1, 1, #G.DRIVERS)
      game.set_hud("2/4: Fahrer waehlen & mit A einloggen")
    elseif G.menuStep == 3 then
      MP.menuFocus = G.clamp(G.selKart or 1, 1, #G.KARTS)
      game.set_hud("3/4: Kart & Lackfarbe waehlen")
    else
      MP.menuFocus = (G.gameMode == "gp") and G.clamp(G.selGpCup or 1, 1, #G.GP_CUPS) or G.clamp(G.trackIdx or 1, 1, #G.TRACKS)
      game.set_hud((G.gameMode == "gp") and ("4/4: " .. G.getGpCup(G.selGpCup).name .. " waehlen!") or "4/4: Strecke waehlen & los!")
    end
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
    local maxF = nTr + 3 -- 11=LEEREN, 12=ABBRECHEN, 13=SPEICHERN
    MP.customFocus = G.clamp(MP.customFocus or 1, 1, maxF)

    local function saveDraft()
      if #MP.customDraft < 2 then
        MP.customWarnUntil = game.time() + 2.2
        sfx.play("click")
        return
      end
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
      G.menuTouchDown = true; G.touchCooldown = 0.16
      local tx, ty = touches[1].x, touches[1].y
      -- 2x5 Strecken-Raster links (x=28, y=52, bw=184, bh=34, stepX=192, stepY=38)
      for tr = 1, nTr do
        local row = math.floor((tr - 1) / 2)
        local col = (tr - 1) % 2
        local bx = 28 + col * 192
        local by = 52 + row * 38
        if tx >= bx and tx <= bx + 184 and ty >= by and ty <= by + 34 then
          MP.customFocus = tr
          MP.customLastTrack = tr
          MP.toggleCustomDraftTrack(tr)
          return
        end
      end
      -- Aktions-Leiste unten (y=260..298)
      if ty >= 260 and ty <= 298 then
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
      G.menuTouchDown = true; G.touchCooldown = 0.14
      local tx, ty = touches[1].x, touches[1].y
      if ty >= 46 and ty <= 72 then
        if tx >= 32 and tx <= 214 then MP.progTab = 1; sfx.play("click"); return
        elseif tx >= 229 and tx <= 411 then MP.progTab = 2; sfx.play("click"); return
        elseif tx >= 426 and tx <= 608 then MP.progTab = 3; sfx.play("click"); return end
      end
      if MP.progTab == 1 and tx >= 32 and tx <= 242 and ty >= 80 and ty <= 80 + nTr * 17 then
        local idx = math.floor((ty - 80) / 17) + 1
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
      return {
        { id = "engvol", kind = "cycle", label = "MOTOR-SOUND: " .. (MP.VOL_NAMES[G.engVolIdx or 3] or "NORMAL") },
        { id = "bgmvol", kind = "cycle", label = "MUSIK: " .. (MP.VOL_NAMES[G.bgmVolIdx or 3] or "NORMAL") },
        { id = "sfxvol", kind = "cycle", label = "SOUNDS & UI: " .. (MP.VOL_NAMES[G.sfxVolIdx or 3] or "NORMAL") },
        { id = "back",   kind = "back",  label = "< ZURUECK" },
      }
    elseif page == "gfx" then
      local items = {
        { id = "res", kind = "cycle", label = "AUFLOESUNG: " .. (MP.RES_NAMES[G.res3dMode] or "640p (HD)") },
        { id = "drs", kind = "cycle", label = "AUTO-FPS (DRS): " .. (G.drsOn and "AN" or "AUS") },
      }
      if not G.pipeAvail then
        items[#items + 1] = { id = "filter", kind = "cycle", label = "TV-FILTER: " .. (G.sharpFilter and "SCHARF" or "WEICH") }
      end
      if G.tvSplitAvail then
        items[#items + 1] = { id = "tvsplit", kind = "cycle", label = "TV-SPLITSCREEN: " .. (G.tvSplitOn and "AN" or "AUS") }
      end
      items[#items + 1] = { id = "back", kind = "back", label = "< ZURUECK" }
      return items
    elseif page == "ctrl" then
      local items = {}
      if G.hasImu then
        items[#items + 1] = { id = "imu", kind = "cycle", label = "IMU-NEIGUNG: " .. (G.imuOn and "AN" or "AUS") }
      end
      items[#items + 1] = { id = "assist", kind = "cycle", label = "LENKHILFE: " .. (G.assistOn and "AN" or "AUS") }
      items[#items + 1] = { id = "back",   kind = "back",  label = "< ZURUECK" }
      return items
    elseif page == "info" then
      local ip = (net and net.local_ip) and net.local_ip() or ""
      local sysNm = G.pipeAvail and "M5STACK TAB5" or "ANDROID"
      return {
        { id = "info_ver",   kind = "info", label = "VERSION: " .. (G.APP_VERSION or "3.0") .. " (LOLA-KART 3D)" },
        { id = "info_sys",   kind = "info", label = "SYSTEM: " .. sysNm .. ((ip ~= "") and (" · " .. ip) or "") },
        { id = "info_stats", kind = "info", label = string.format("%d STRECKEN · %d FAHRER · %d CUPS", #G.TRACKS, #G.DRIVERS, #G.GP_CUPS) },
        { id = "back",       kind = "back", label = "< ZURUECK" },
      }
    elseif page == "dev" then
      local items = {
        { id = "dev_cheer",    kind = "primary", label = "SIEGEREHRUNG: JUBEL (KATZE)" },
        { id = "dev_boo",      kind = "warn",    label = "SIEGEREHRUNG: BUUH (PROTEST)" },
        { id = "sub_dev_prog", kind = "sub",     label = "FORTSCHRITT & ITEMS  >" },
        { id = "dev_shot",     kind = "sub",     label = "KAMERA / SCREENSHOT-MODUS" },
      }
      if G.tvSplitAvail then
        local spNames = { "AUS", "2P (1x2)", "4P (2x2)" }
        local si = G.clamp(G.tvSplitDevIdx or 1, 1, 3)
        items[#items + 1] = { id = "dev_split", kind = "cycle", label = "TV-SPLIT TEST: " .. spNames[si] }
      end
      items[#items + 1] = { id = "back", kind = "back", label = "< ZURUECK" }
      return items
    elseif page == "dev_prog" then
      local ulOn = G.PROG and G.PROG.devUnlockAll
      local fIdx = (G.PROG and G.PROG.devForceItem) or 0
      local fNm  = (G.PROG and G.PROG.DEV_ITEM_NAMES and G.PROG.DEV_ITEM_NAMES[fIdx + 1]) or "ZUFALL"
      return {
        { id = "dev_unlock",      kind = "cycle",   label = "FREISCHALT-TEST: " .. (ulOn and "AN" or "AUS") },
        { id = "dev_grant_step",  kind = "primary", label = "+5 MISSIONEN & +3 LECKERLIS" },
        { id = "dev_unlock_perm", kind = "primary", label = "ALLES DAUERHAFT FREISCHALTEN" },
        { id = "dev_item",        kind = "cycle",   label = "DEV-ITEM: " .. fNm },
        { id = "dev_reset_prog",  kind = "danger",  label = "FORTSCHRITT ZURUECKSETZEN" },
        { id = "back",            kind = "back",    label = "< ZURUECK" },
      }
    end
    return {}
  end

  function MP.getOverlayHeader(isPause)
    local p = MP.overlayPage or "root"
    if isPause then
      if p == "settings" then return "EINSTELLUNGEN", "PAUSE > EINSTELLUNGEN"
      elseif p == "audio" then return "AUDIO", "PAUSE > AUDIO"
      elseif p == "gfx" then return "GRAFIK", "PAUSE > GRAFIK"
      elseif p == "ctrl" then return "STEUERUNG", "PAUSE > STEUERUNG"
      end
      local sub = (G.TRACKS[G.trackIdx] and G.TRACKS[G.trackIdx].name or "") .. " · " .. (G.SPEED_TIERS[G.speedTier] and G.SPEED_TIERS[G.speedTier].short or "")
      return "PAUSE", sub
    else
      if p == "audio" then return "AUDIO", "OPTIONEN > AUDIO"
      elseif p == "gfx" then return "GRAFIK", "OPTIONEN > GRAFIK"
      elseif p == "ctrl" then return "STEUERUNG", "OPTIONEN > STEUERUNG"
      elseif p == "info" then return "INFO", "OPTIONEN > INFO"
      elseif p == "dev" then return "ENTWICKLER", "INFO > ENTWICKLERMODUS"
      elseif p == "dev_prog" then return "FORTSCHRITT & ITEMS", "ENTWICKLER > FORTSCHRITT"
      end
      return "OPTIONEN", "AUDIO · GRAFIK · STEUERUNG · INFO"
    end
  end

  function MP.getPauseItems()
    local p = MP.overlayPage or "root"
    if p == "settings" then
      return {
        { id = "sub_audio", kind = "sub",  label = "AUDIO  >" },
        { id = "sub_gfx",   kind = "sub",  label = "GRAFIK  >" },
        { id = "sub_ctrl",  kind = "sub",  label = "STEUERUNG  >" },
        { id = "back",      kind = "back", label = "< ZURUECK" },
      }
    elseif p == "audio" or p == "gfx" or p == "ctrl" then
      return MP.getSubmenuItems(p)
    end
    if MP.active then
      return {
        { id = "resume",       kind = "primary", label = "WEITERFAHREN" },
        { id = "sub_settings", kind = "sub",     label = "EINSTELLUNGEN  >" },
        { id = "menu",         kind = "warn",    label = "ZURUECK ZUM HAUPTMENUE" },
        { id = "exit",         kind = "danger",  label = "APP BEENDEN" },
      }
    end
    return {
      { id = "resume",       kind = "primary", label = "WEITERFAHREN" },
      { id = "restart",      kind = "sub",     label = "RENNEN NEUSTARTEN" },
      { id = "sub_settings", kind = "sub",     label = "EINSTELLUNGEN  >" },
      { id = "menu",         kind = "warn",    label = "ZURUECK ZUM HAUPTMENUE" },
      { id = "exit",         kind = "danger",  label = "APP BEENDEN" },
    }
  end

  function MP.getMenuOptionsItems()
    local p = MP.overlayPage or "root"
    if p == "audio" or p == "gfx" or p == "ctrl" or p == "info" or p == "dev" or p == "dev_prog" then
      return MP.getSubmenuItems(p)
    end
    return {
      { id = "sub_audio", kind = "sub",    label = "AUDIO  >" },
      { id = "sub_gfx",   kind = "sub",    label = "GRAFIK  >" },
      { id = "sub_ctrl",  kind = "sub",    label = "STEUERUNG  >" },
      { id = "sub_info",  kind = "sub",    label = "INFO  >" },
      { id = "exit",      kind = "danger", label = "APP BEENDEN" },
      { id = "close",     kind = "back",   label = "< ZURUECK" },
    }
  end

  -- Grosszuegige, touch- und D-Pad-freundliche Geometrie (max. 5 Buttons je Screen).
  function MP.overlayLayout(count)
    if count <= 4 then return 160, 320, 42, 74, 52 end
    if count == 5 then return 160, 320, 36, 68, 44 end
    return 160, 320, 32, 64, 38
  end
  MP.pauseLayout = MP.overlayLayout
  MP.optionsLayout = MP.overlayLayout

  local function execSharedSetting(id, dir)
    if id == "engvol" then
      MP.cycleEngVol(dir or 1); return true
    elseif id == "bgmvol" then
      MP.cycleBgmVol(dir or 1); return true
    elseif id == "sfxvol" then
      MP.cycleSfxVol(dir or 1); return true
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
    elseif id == "imu" then
      if G.hasImu then G.imuOn = not G.imuOn; game.save_kv("imu", G.imuOn and 1 or 0) end
      sfx.play("click"); return true
    elseif id == "assist" then
      G.assistOn = not G.assistOn; game.save_kv("assist3", G.assistOn and 1 or 0)
      sfx.play("click"); return true
    end
    return false
  end

  local function stepPauseBack()
    local p = MP.overlayPage or "root"
    if p == "audio" or p == "gfx" or p == "ctrl" then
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
    elseif execSharedSetting(act, dir) then return act
    elseif act == "resume" then sfx.play("click"); MP.paused = false; MP.overlayPage = "root"; G.menuTouchDown = true; G.touchCooldown = 0.2; return "resume"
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
      G.menuTouchDown = true; G.touchCooldown = 0.16
      local tx, ty = touches[1].x, touches[1].y
      local bx, bw, bh, by0, step = MP.overlayLayout(count)
      local hit = false
      for i = 1, count do
        local by = by0 + (i - 1) * step
        if tx >= bx and tx <= bx + bw and ty >= by and ty <= by + bh then
          MP.pauseFocus = i; hit = true; return MP.execPauseAction(items[i].id, 1)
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
    elseif p == "audio" or p == "gfx" or p == "ctrl" or p == "info" then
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
          if not G.PROG.isKartUnlocked(G.selKart) then G.selKart = 1 end
          if not G.PROG.isColorUnlocked(G.selKartCol) then G.selKartCol = 1 end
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
      G.menuTouchDown = true; G.touchCooldown = 0.16
      local tx, ty = touches[1].x, touches[1].y
      local bx, bw, bh, by0, step = MP.overlayLayout(count)
      local hit = false
      for i = 1, count do
        local by = by0 + (i - 1) * step
        if tx >= bx and tx <= bx + bw and ty >= by and ty <= by + bh then
          MP.pauseFocus = i; execMenuOption(items[i].id, 1); hit = true; break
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

  function MP.handleMenuTouch(tx, ty)
    -- Obere 4-Schritt-Leiste direkt antippbar
    if ty >= 4 and ty <= 28 then
      for s = 1, 4 do
        local sx = 12 + (s - 1) * 156
        if tx >= sx and tx <= sx + 148 then
          MP.setMenuStep(s); return
        end
      end
    end
    -- Aufgaben-Button & Optionen-Button unten rechts
    if G.menuStep == 1 and tx >= 366 and tx <= 518 and ty >= 306 and ty <= 332 then
      MP.openProgressModal(1); return
    end
    if tx >= 522 and tx <= 630 and ty >= 308 and ty <= 332 then
      MP.openOptionsOverlay(); sfx.play("click"); return
    end

    local step = G.menuStep or 1
    if step == 1 then
      if ty >= 38 and ty <= 184 then
        for i = 1, 3 do
          local cx = 12 + (i - 1) * 208
          if tx >= cx and tx <= cx + 200 then
            MP.menuFocus = i
            if i == 1 then
              G.gameMode = "gp"; game.save_kv("mode", 1); MP.setMenuStep(2)
            elseif i == 2 then
              G.gameMode = "single"; game.save_kv("mode", 2); MP.setMenuStep(2)
            else
              sfx.play("click"); MP.enterLobby()
            end
            return
          end
        end
      elseif ty >= 196 and ty <= 262 then
        for i = 1, 3 do
          local cx = 12 + (i - 1) * 208
          if tx >= cx and tx <= cx + 200 then
            MP.menuFocus = 3 + i
            if i == 1 then
              G.speedTier = (G.speedTier % #G.SPEED_TIERS) + 1; game.save_kv("tier", G.speedTier); sfx.play("click")
            elseif i == 2 then
              G.aiDiff = (G.aiDiff % #G.AI_DIFFS) + 1; game.save_kv("aidiff", G.aiDiff); sfx.play("click")
            else
              MP.openOptionsOverlay(); sfx.play("click")
            end
            return
          end
        end
      elseif tx >= 180 and tx <= 460 and ty >= 270 and ty <= 304 then
        MP.setMenuStep(2)
      end

    elseif step == 2 then
      local gx0, gy0, cw, ch, gap = 12, 36, 92, 84, 6
      for i = 1, 12 do
        local r = math.floor((i - 1) / 4); local c = (i - 1) % 4
        local x = gx0 + c * (cw + gap); local y = gy0 + r * (ch + gap)
        if tx >= x and tx <= x + cw and ty >= y and ty <= y + ch then
          if i <= #G.DRIVERS then
            local wasSame = (G.selDriver == i)
            G.selDriver = i; MP.menuFocus = i; game.save_kv("drv", G.selDriver)
            G.ensureDriverSprites(G.selDriver, G.getDriverSkinActive(G.selDriver))
            G.pruneDriverSprites({ [G.selDriver] = true })
            if wasSame then MP.setMenuStep(3) else sfx.play("click") end
          else
            local pick = math.random(1, #G.DRIVERS)
            G.selDriver = pick; MP.menuFocus = pick; game.save_kv("drv", pick)
            G.ensureDriverSprites(pick, G.getDriverSkinActive(pick))
            G.pruneDriverSprites({ [pick] = true })
            sfx.play("victory")
          end
          return
        end
      end
      if tx >= 418 and tx <= 618 and ty >= 216 and ty <= 248 then
        MP.menuFocus = 13
        if G.PROG and G.PROG.toggleDriverSkin(G.selDriver) then
          G.ensureDriverSprites(G.selDriver, G.getDriverSkinActive(G.selDriver))
          sfx.play("victory")
        else
          sfx.play("click")
        end
        return
      elseif tx >= 416 and tx <= 620 and ty >= 254 and ty <= 294 then
        MP.setMenuStep(3)
      elseif tx >= 416 and tx <= 620 and ty >= 36 and ty <= 214 then
        MP.setMenuStep(3)
      end

    elseif step == 3 then
      -- 3x3 Kart-Raster (alle 9 Karts)
      for k = 1, #G.KARTS do
        local row = math.floor((k - 1) / 3); local colI = (k - 1) % 3
        local bx = 282 + colI * 114; local by = 55 + row * 28
        if tx >= bx and tx <= bx + 110 and ty >= by and ty <= by + 25 then
          MP.menuFocus = k
          if (not G.PROG) or G.PROG.isKartUnlocked(k) then
            G.selKart = k; game.save_kv("kart", G.selKart)
            G.refreshKartSlot(1, G.selKart, G.selKartCol)
          end
          sfx.play("click"); return
        end
      end
      -- 2x7 Lackfarben (14 Farben)
      for cI = 1, #G.KART_COLORS do
        local r = math.floor((cI - 1) / 7); local c = (cI - 1) % 7
        local bx = 282 + c * 48; local by = 154 + r * 20
        if tx >= bx and tx <= bx + 44 and ty >= by and ty <= by + 18 then
          MP.menuFocus = 9 + cI
          if (not G.PROG) or G.PROG.isColorUnlocked(cI) then
            G.selKartCol = cI; game.save_kv("kcol", G.selKartCol)
            G.refreshKartSlot(1, G.selKart, G.selKartCol)
          end
          sfx.play("click"); return
        end
      end
      -- Boost-Effekt- & Gleitschirm-Auswahl (linke Pfeilzone = zurueck, Rest = weiter)
      if ty >= 212 and ty <= 242 then
        if tx >= 282 and tx <= 442 then
          MP.menuFocus = 24
          if G.PROG then G.PROG.cycleEffectSkin((tx < 330) and -1 or 1) end
          sfx.play("click"); return
        elseif tx >= 458 and tx <= 620 then
          MP.menuFocus = 25
          if G.PROG then G.PROG.cycleGliderSkin((tx < 508) and -1 or 1) end
          sfx.play("click"); return
        end
      end
      if tx >= 282 and tx <= 392 and ty >= 252 and ty <= 292 then
        MP.setMenuStep(2)
      elseif tx >= 400 and tx <= 620 and ty >= 252 and ty <= 292 then
        MP.setMenuStep(4)
      end

    else -- step == 4
      if G.gameMode == "gp" then
        for ci = 1, #G.GP_CUPS do
          local cy = 58 + (ci - 1) * 42
          if tx >= 20 and tx <= 206 and ty >= cy and ty <= cy + 38 then
            local wasSame = (G.selGpCup == ci)
            if not wasSame then
              MP.gpPreviewPinIdx = nil
              MP.gpPreviewPinCup = 0
            end
            G.selGpCup = ci; MP.menuFocus = ci; game.save_kv("gpcup", ci)
            game.set_hud("4/4: " .. G.getGpCup(ci).name .. " gewaehlt!")
            if wasSame then
              if ci == 5 then MP.openCustomCupEditor()
              else sfx.play("click"); G.PHYS.startGrandPrix() end
            else
              sfx.play("click")
            end
            return
          end
        end
        if tx >= 218 and tx <= 404 and ty >= 93 and ty <= 220 then
          local pvTracks = G.getGpTracks(G.selGpCup)
          local nTr = #pvTracks
          local pvCup = G.getGpCup(G.selGpCup)
          local maxH = (pvCup.isCustom or nTr <= 6) and 126 or 132
          local stepY = (nTr > 7) and 13 or ((nTr > 5) and 16 or 21)
          if 93 + nTr * stepY > 93 + maxH then stepY = math.max(12, math.floor(maxH / math.max(1, nTr))) end
          local rowIdx = math.floor((ty - 93) / math.max(1, stepY)) + 1
          if rowIdx >= 1 and rowIdx <= nTr then
            MP.gpPreviewPinCup = G.selGpCup
            MP.gpPreviewPinIdx = rowIdx
            sfx.play("click")
            return
          end
        end
        if G.selGpCup == 5 and tx >= 220 and tx <= 402 and ty >= 224 and ty <= 258 then
          MP.menuFocus = MP.FOCUS_EDIT
          MP.openCustomCupEditor()
          return
        end
      else
        local nTr = #G.TRACKS
        for tr = 1, nTr do
          local bx, by, bw, bh = MP.trackCardRect(tr, nTr)
          if tx >= bx and tx <= bx + bw and ty >= by and ty <= by + bh then
            local wasSame = (G.trackIdx == tr)
            G.trackIdx = tr; MP.menuFocus = tr; game.save_kv("track", G.trackIdx)
            if wasSame then sfx.play("click"); G.gpActive = false; G.PHYS.startRace() else sfx.play("click") end
            return
          end
        end
      end
      if tx >= 434 and tx <= 618 and ty >= 206 and ty <= 238 then
        MP.setMenuStep(3)
      elseif tx >= 434 and tx <= 618 and ty >= 246 and ty <= 292 then
        sfx.play("click")
        if G.gameMode == "gp" then G.PHYS.startGrandPrix() else G.gpActive = false; G.PHYS.startRace() end
      end
    end
  end

  -- 4-Schritt-Menue-Navigation fuer Gamepad / Steuerkreuz (100% Touch-frei!)
  -- Fokus-IDs: 101..104 = obere Tabs | 201 = AUFGABEN (Step 1) | 202 = OPTIONEN (alle Steps)
  function MP.handleMenuPad(dt, confEdge, backEdge)
    local mvL, mvR, mvU, mvD = MP.pollMenuNav(dt)
    local step = G.menuStep or 1
    local f = MP.menuFocus or 1

    if mvL or mvR or mvU or mvD then
      -- Obere Schritt-Tabs (101..104)
      if f >= 101 and f <= 104 then
        if mvL and f > 101 then f = f - 1
        elseif mvR and f < 104 then f = f + 1
        elseif mvD then
          if step == 1 then f = 1
          elseif step == 2 then f = G.clamp(G.selDriver or 1, 1, 12)
          elseif step == 3 then f = G.clamp(G.selKart or 1, 1, #G.KARTS)
          else f = (G.gameMode == "gp") and G.clamp(G.selGpCup or 1, 1, #G.GP_CUPS) or G.clamp(G.trackIdx or 1, 1, #G.TRACKS) end
        end
      -- Fusszeilen-Buttons (201 = AUFGABEN, 202 = OPTIONEN)
      elseif f == 201 or f == 202 then
        if step == 1 and mvL and f == 202 then f = 201
        elseif step == 1 and mvR and f == 201 then f = 202
        elseif mvU then
          if step == 1 then f = 7
          elseif step == 2 then f = 14
          elseif step == 3 then f = #G.KARTS + #G.KART_COLORS + 4
          else f = MP.FOCUS_START end
        end
      elseif step == 1 then
        if f <= 3 then
          if mvL and f > 1 then f = f - 1
          elseif mvR and f < 3 then f = f + 1
          elseif mvU then f = 100 + step
          elseif mvD then f = f + 3 end
        elseif f <= 6 then
          -- D-Pad bewegt nur den Cursor (kein Blockieren von Links/Rechts!) — [A] wechselt Werte.
          if mvL and f > 4 then f = f - 1
          elseif mvR and f < 6 then f = f + 1
          elseif mvU then f = f - 3
          elseif mvD then f = 7 end
        else
          if mvU then f = 4
          elseif mvD then f = 201 end
        end
      elseif step == 2 then
        if f <= 12 then
          local r = math.floor((f - 1) / 4); local c = (f - 1) % 4
          if mvL and c > 0 then f = f - 1
          elseif mvR then
            if c < 3 then f = f + 1
            else f = (r <= 1) and 13 or 14 end
          elseif mvU then
            if r > 0 then f = f - 4 else f = 100 + step end
          elseif mvD then
            if r < 2 then f = f + 4 else f = 202 end
          end
        elseif f == 13 then
          if mvL then f = G.clamp(G.selDriver or 4, 1, 8)
          elseif mvU then f = 100 + step
          elseif mvD then f = 14 end
        else -- f == 14
          if mvL then f = 12
          elseif mvU then f = 13
          elseif mvD then f = 202 end
        end
      elseif step == 3 then
        local nK = #G.KARTS
        local nC = #G.KART_COLORS
        local cBase = nK
        local fxF, glF, bkF, nxF = cBase + nC + 1, cBase + nC + 2, cBase + nC + 3, cBase + nC + 4
        if f <= nK then
          local r = math.floor((f - 1) / 3); local c = (f - 1) % 3
          if mvL and c > 0 then f = f - 1
          elseif mvR and c < 2 then f = f + 1
          elseif mvU then if r > 0 then f = f - 3 else f = 100 + step end
          elseif mvD then f = (r < 2) and math.min(nK, f + 3) or (cBase + G.clamp(G.selKartCol or 1, 1, nC)) end
        elseif f <= cBase + nC then
          local ci = f - cBase
          local r = math.floor((ci - 1) / 7); local c = (ci - 1) % 7
          if mvL then ci = (c > 0) and (ci - 1) or math.min(nC, r * 7 + 7)
          elseif mvR then ci = (c < 6 and ci < nC) and (ci + 1) or (r * 7 + 1)
          elseif mvU then if r > 0 then ci = ci - 7 else f = 7 + math.min(2, math.floor(c / 3)); ci = nil end
          elseif mvD then if r == 0 and ci + 7 <= nC then ci = ci + 7 else f = (c <= 3) and fxF or glF; ci = nil end end
          if ci then
            f = cBase + ci
            if (not G.PROG) or G.PROG.isColorUnlocked(ci) then
              G.selKartCol = ci; game.save_kv("kcol", G.selKartCol); G.refreshKartSlot(1, G.selKart, G.selKartCol)
            end
          end
        elseif f == fxF or f == glF then
          if mvL and f == glF then f = fxF
          elseif mvR and f == fxF then f = glF
          elseif mvU then f = cBase + math.min(nC, (f == fxF) and 9 or 13)
          elseif mvD then f = (f == fxF) and bkF or nxF end
        else
          if mvL and f == nxF then f = bkF
          elseif mvR and f == bkF then f = nxF
          elseif mvU then f = (f == bkF) and fxF or glF
          elseif mvD then f = 202 end
        end
      else -- step == 4
        local FE, FK, FS = MP.FOCUS_EDIT, MP.FOCUS_KART, MP.FOCUS_START
        local nTr = #G.TRACKS
        if G.gameMode == "gp" then
          local nCups = #G.GP_CUPS
          if f >= 1 and f <= nCups then
            if mvU then
              if f > 1 then f = f - 1; G.selGpCup = f; MP.gpPreviewPinIdx = nil; MP.gpPreviewPinCup = 0; game.save_kv("gpcup", f); game.set_hud("4/4: " .. G.getGpCup(f).name .. " gewaehlt!")
              else f = 100 + step end
            elseif mvD then
              if f < nCups then f = f + 1; G.selGpCup = f; MP.gpPreviewPinIdx = nil; MP.gpPreviewPinCup = 0; game.save_kv("gpcup", f); game.set_hud("4/4: " .. G.getGpCup(f).name .. " gewaehlt!")
              else f = 202 end
            elseif mvR then f = (G.selGpCup == 5) and FE or FS end
          elseif f == FE then
            if mvL or mvU then f = 5
            elseif mvR or mvD then f = FS end
          elseif f == FK then
            if mvL then f = G.clamp(G.selGpCup or 1, 1, nCups)
            elseif mvU then f = 100 + step
            elseif mvD then f = FS end
          else
            if mvL then f = (G.selGpCup == 5) and FE or G.clamp(G.selGpCup or 1, 1, nCups)
            elseif mvU then f = FK
            elseif mvD then f = 202 end
          end
        else
          if f <= nTr then
            local r = math.floor((f - 1) / 2); local c = (f - 1) % 2
            local lastRow = math.floor((nTr - 1) / 2)
            local wide = (f == nTr) and (nTr % 2 == 1)
            if mvL and c == 1 then f = f - 1
            elseif mvR then f = (c == 0 and not wide and f < nTr) and (f + 1) or FS
            elseif mvU then if r > 0 then f = f - 2 else f = 100 + step end
            elseif mvD then if r < lastRow then f = math.min(nTr, f + 2) else f = 202 end end
            if f <= nTr then G.trackIdx = f; game.save_kv("track", G.trackIdx) end
          elseif f == FK then
            if mvL then f = G.clamp(G.trackIdx or 2, 1, nTr)
            elseif mvU then f = 100 + step
            elseif mvD then f = FS end
          else
            if mvL then f = G.clamp(G.trackIdx or 2, 1, nTr)
            elseif mvU then f = FK
            elseif mvD then f = 202 end
          end
        end
      end
      MP.menuFocus = f
      sfx.play("click")
    end

    if confEdge then
      if f >= 101 and f <= 104 then
        MP.setMenuStep(f - 100); sfx.play("click")
      elseif f == 201 then
        MP.openProgressModal(1)
      elseif f == 202 then
        MP.openOptionsOverlay(); sfx.play("click")
      elseif step == 1 then
        if f == 1 then G.gameMode = "gp"; game.save_kv("mode", 1); MP.setMenuStep(2)
        elseif f == 2 then G.gameMode = "single"; game.save_kv("mode", 2); MP.setMenuStep(2)
        elseif f == 3 then sfx.play("click"); MP.enterLobby()
        elseif f == 4 then G.speedTier = (G.speedTier % #G.SPEED_TIERS) + 1; game.save_kv("tier", G.speedTier); sfx.play("click")
        elseif f == 5 then G.aiDiff = (G.aiDiff % #G.AI_DIFFS) + 1; game.save_kv("aidiff", G.aiDiff); sfx.play("click")
        elseif f == 6 then MP.openOptionsOverlay(); sfx.play("click")
        else MP.setMenuStep(2) end
      elseif step == 2 then
        if f >= 1 and f <= #G.DRIVERS then
          G.selDriver = f; game.save_kv("drv", G.selDriver)
          MP.setMenuStep(3)
        elseif f == 12 then
          local pick = math.random(1, #G.DRIVERS)
          G.selDriver = pick; MP.menuFocus = pick; game.save_kv("drv", pick)
          G.ensureDriverSprites(pick, G.getDriverSkinActive(pick))
          G.pruneDriverSprites({ [pick] = true })
          sfx.play("victory")
        elseif f == 13 then
          if G.PROG and G.PROG.toggleDriverSkin(G.selDriver) then
            G.ensureDriverSprites(G.selDriver, G.getDriverSkinActive(G.selDriver))
            sfx.play("victory")
          else
            sfx.play("click")
          end
        else
          MP.setMenuStep(3)
        end
      elseif step == 3 then
        local nK = #G.KARTS
        local nC = #G.KART_COLORS
        local cBase = nK
        local fxF, glF, bkF, nxF = cBase + nC + 1, cBase + nC + 2, cBase + nC + 3, cBase + nC + 4
        if f >= 1 and f <= nK then
          if (not G.PROG) or G.PROG.isKartUnlocked(f) then
            G.selKart = f; game.save_kv("kart", G.selKart); G.refreshKartSlot(1, G.selKart, G.selKartCol)
            MP.menuFocus = nxF
          end
          sfx.play("click")
        elseif f > cBase and f <= cBase + nC then
          local ci = f - cBase
          if (not G.PROG) or G.PROG.isColorUnlocked(ci) then
            G.selKartCol = ci; game.save_kv("kcol", G.selKartCol); G.refreshKartSlot(1, G.selKart, G.selKartCol)
            MP.menuFocus = nxF
          end
          sfx.play("click")
        elseif f == fxF then
          if G.PROG then G.PROG.cycleEffectSkin(1) end; sfx.play("click")
        elseif f == glF then
          if G.PROG then G.PROG.cycleGliderSkin(1) end; sfx.play("click")
        elseif f == bkF then
          MP.setMenuStep(2)
        else
          MP.setMenuStep(4)
        end
      else
        if f == MP.FOCUS_KART then
          MP.setMenuStep(3)
        elseif G.gameMode == "gp" and f == MP.FOCUS_EDIT then
          MP.openCustomCupEditor()
        else
          if G.gameMode == "gp" then
            if f >= 1 and f <= #G.GP_CUPS then G.selGpCup = f; game.save_kv("gpcup", f) end
            sfx.play("click"); G.PHYS.startGrandPrix()
          else
            if f >= 1 and f <= #G.TRACKS then G.trackIdx = f; game.save_kv("track", G.trackIdx) end
            sfx.play("click"); G.gpActive = false; G.PHYS.startRace()
          end
        end
      end
    elseif backEdge then
      if step > 1 then
        MP.setMenuStep(step - 1)
      else
        MP.openOptionsOverlay(); sfx.play("click")
      end
    end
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
      MP.resetToSingle()
      MP.enterLobby()
      sfx.play("click")
    end

    local function joinHost(h)
      if not h then return end
      local nm = MP.cleanName((net and net.device_name) and net.device_name() or "RG353V")
      net.send(h.ip, h.port or MP.PORT, string.format("LKM|JOIN|%s|%d|%d|%d", nm, G.selDriver, G.selKart, G.selKartCol))
      sfx.play("click")
    end

    local function openOptions()
      MP.openOptionsOverlay()
      G.menuTouchDown = true; G.touchCooldown = 0.2
      sfx.play("click")
    end

    local function cycleDrv(dir)
      G.selDriver = ((G.selDriver - 1 + dir) % #G.DRIVERS) + 1
      game.save_kv("drv", G.selDriver)
      G.ensureDriverSprites(G.selDriver, G.getDriverSkinActive(G.selDriver))
      G.pruneDriverSprites({ [G.selDriver] = true })
      MP.sendClientCfg()
      sfx.play("click")
    end

    local function cycleKart(dir)
      local n = #G.KARTS
      local cur = G.selKart or 1
      for _ = 1, n do
        cur = ((cur - 1 + dir) % n) + 1
        if (not G.PROG) or G.PROG.isKartUnlocked(cur) then break end
      end
      G.selKart = cur
      game.save_kv("kart", G.selKart)
      G.refreshKartSlot(1, G.selKart, G.selKartCol)
      MP.sendClientCfg()
      sfx.play("click")
    end

    local function cycleCol(dir)
      local n = #G.KART_COLORS
      local cur = G.selKartCol or 1
      for _ = 1, n do
        cur = ((cur - 1 + dir) % n) + 1
        if (not G.PROG) or G.PROG.isColorUnlocked(cur) then break end
      end
      G.selKartCol = cur
      game.save_kv("kcol", G.selKartCol)
      G.refreshKartSlot(1, G.selKart, G.selKartCol)
      MP.sendClientCfg()
      sfx.play("click")
    end

    -- 1) Touch-Steuerung
    if #touches > 0 and not G.menuTouchDown and G.touchCooldown <= 0 then
      G.menuTouchDown = true; G.touchCooldown = 0.16
      local tx, ty = touches[1].x, touches[1].y

      -- Obere Schritt-Leiste (Host: 1..4, Client: 1..2)
      if ty >= 4 and ty <= 28 then
        if MP.role == "host" then
          for s = 1, 4 do
            local sx = 12 + (s - 1) * 156
            if tx >= sx and tx <= sx + 148 then
              if s == 1 then leaveToSearch() else MP.setLobbyStep(s) end
              return
            end
          end
        elseif MP.role == "client" then
          if tx >= 12 and tx <= 316 then leaveToSearch(); return
          elseif tx >= 324 and tx <= 628 then MP.setLobbyStep(2); return end
        end
      end

      -- Optionen-Button unten rechts (in allen Schritten)
      if tx >= 522 and tx <= 630 and ty >= 306 and ty <= 332 then
        openOptions(); return
      end

      if step == 1 then
        if tx >= 16 and tx <= 228 then
          if ty >= 54 and ty <= 108 then MP.startHosting(); return
          elseif ty >= 118 and ty <= 172 then
            MP.mpFocus = 2; MP.found = {}
            if MP.netOpen then net.send("broadcast", MP.PORT, "LKM|PING"); net.send("255.255.255.255", MP.PORT, "LKM|PING") end
            sfx.play("click"); return
          elseif ty >= 180 and ty <= 232 then MP.mpFocus = 3; openOptions(); return
          elseif ty >= 242 and ty <= 290 then
            MP.resetToSingle(); G.state = "menu"; MP.setMenuStep(1); game.set_hud("Cup oder Strecke & Fahrer waehlen"); return
          end
        elseif tx >= 244 and tx <= 618 then
          for idx, h in ipairs(list) do
            if idx <= 4 then
              local ry = 66 + (idx - 1) * 56
              if ty >= ry and ty <= ry + 48 then
                MP.mpFocus = 4 + idx; joinHost(h); return
              end
            end
          end
        end

      elseif step == 2 then
        if tx >= 342 and tx <= 616 then
          if ty >= 124 and ty <= 156 then MP.mpFocus = 1; cycleDrv(1); return
          elseif ty >= 160 and ty <= 192 then MP.mpFocus = 2; cycleKart(1); return
          elseif ty >= 196 and ty <= 228 then MP.mpFocus = 3; cycleCol(1); return
          elseif ty >= 234 and ty <= 264 then
            MP.mpFocus = 4
            if MP.role == "host" then MP.setLobbyStep(3) else openOptions() end
            return
          elseif ty >= 268 and ty <= 294 then MP.mpFocus = 5; leaveToSearch(); return end
        end

      elseif step == 3 and MP.role == "host" then
        if tx >= 24 and tx <= 616 then
          if ty >= 58 and ty <= 98 then
            MP.mpFocus = 1; G.gameMode = (G.gameMode == "gp") and "single" or "gp"
            game.save_kv("mode", (G.gameMode == "gp") and 1 or 2); MP.sendLobbyState(); sfx.play("click"); return
          elseif ty >= 106 and ty <= 146 then
            MP.mpFocus = 2; G.speedTier = (G.speedTier % #G.SPEED_TIERS) + 1
            game.save_kv("tier", G.speedTier); MP.sendLobbyState(); sfx.play("click"); return
          elseif ty >= 154 and ty <= 194 then
            MP.mpFocus = 3; G.aiDiff = (G.aiDiff % #G.AI_DIFFS) + 1
            game.save_kv("aidiff", G.aiDiff); MP.sendLobbyState(); sfx.play("click"); return
          elseif ty >= 202 and ty <= 242 then
            MP.mpFocus = 4; openOptions(); return
          elseif ty >= 252 and ty <= 294 then
            if tx <= 216 then MP.setLobbyStep(2); return
            elseif tx >= 228 then MP.setLobbyStep(4); return end
          end
        end

      elseif step == 4 and MP.role == "host" then
        if G.gameMode == "gp" then
          for ci = 1, #G.GP_CUPS do
            local cy = 58 + (ci - 1) * 42
            if tx >= 20 and tx <= 206 and ty >= cy and ty <= cy + 38 then
              local wasSame = (G.selGpCup == ci)
              if not wasSame then
                MP.gpPreviewPinIdx = nil
                MP.gpPreviewPinCup = 0
              end
              G.selGpCup = ci; MP.mpFocus = ci; game.save_kv("gpcup", ci); MP.sendLobbyState()
              if wasSame then
                if ci == 5 then MP.openCustomCupEditor()
                else sfx.play("click"); MP.hostStartRace(true) end
              else
                sfx.play("click")
              end
              return
            end
          end
          if tx >= 218 and tx <= 404 and ty >= 93 and ty <= 220 then
            local pvTracks = G.getGpTracks(G.selGpCup)
            local nTr = #pvTracks
            local pvCup = G.getGpCup(G.selGpCup)
            local maxH = (pvCup.isCustom or nTr <= 6) and 126 or 132
            local stepY = (nTr > 7) and 13 or ((nTr > 5) and 16 or 21)
            if 93 + nTr * stepY > 93 + maxH then stepY = math.max(12, math.floor(maxH / math.max(1, nTr))) end
            local rowIdx = math.floor((ty - 93) / math.max(1, stepY)) + 1
            if rowIdx >= 1 and rowIdx <= nTr then
              MP.gpPreviewPinCup = G.selGpCup
              MP.gpPreviewPinIdx = rowIdx
              sfx.play("click")
              return
            end
          end
          if G.selGpCup == 5 and tx >= 220 and tx <= 402 and ty >= 224 and ty <= 258 then
            MP.mpFocus = MP.FOCUS_EDIT
            MP.openCustomCupEditor()
            return
          end
        else
          local nTr = #G.TRACKS
          for tr = 1, nTr do
            local bx, by, bw, bh = MP.trackCardRect(tr, nTr)
            if tx >= bx and tx <= bx + bw and ty >= by and ty <= by + bh then
              local wasSame = (G.trackIdx == tr)
              G.trackIdx = tr; MP.mpFocus = tr; game.save_kv("track", G.trackIdx); MP.sendLobbyState()
              if wasSame then sfx.play("click"); MP.hostStartRace(true) else sfx.play("click") end
              return
            end
          end
        end
        if tx >= 434 and tx <= 616 then
          if ty >= 186 and ty <= 220 then MP.setLobbyStep(3); return
          elseif ty >= 228 and ty <= 292 then sfx.play("click"); MP.hostStartRace(true); return end
        end
      end
      return
    elseif #touches == 0 then
      G.menuTouchDown = false
    end

    -- 2) Gamepad / D-Pad / Analog-Stick / Tastatur-Steuerung
    local mvL, mvR, mvU, mvD = MP.pollMenuNav(dt)
    local f = MP.mpFocus or 1

    if mvL or mvR or mvU or mvD then
      if step == 1 then
        if f <= 4 then
          if mvU and f > 1 then f = f - 1
          elseif mvD and f < 4 then f = f + 1
          elseif mvR and #list > 0 then f = 5 end
        else
          if mvL then f = 1
          elseif mvU and f > 5 then f = f - 1
          elseif mvD and f < maxListF then f = f + 1 end
        end
      elseif step == 2 then
        if f < 1 or f > 5 then f = 1 end
        if mvU and f > 1 then f = f - 1
        elseif mvD and f < 5 then f = f + 1
        elseif mvL or mvR then
          local dir = mvR and 1 or -1
          if f == 1 then cycleDrv(dir); MP.mpFocus = f; return
          elseif f == 2 then cycleKart(dir); MP.mpFocus = f; return
          elseif f == 3 then cycleCol(dir); MP.mpFocus = f; return end
        end
      elseif step == 3 and MP.role == "host" then
        if f < 1 or f > 6 then f = 1 end
        if f <= 4 then
          if mvU and f > 1 then f = f - 1
          elseif mvD then f = (f < 4) and (f + 1) or 6
          elseif mvL or mvR then
            local dir = mvR and 1 or -1
            if f == 1 then
              G.gameMode = (G.gameMode == "gp") and "single" or "gp"
              game.save_kv("mode", (G.gameMode == "gp") and 1 or 2); MP.sendLobbyState()
              MP.mpFocus = f; sfx.play("click"); return
            elseif f == 2 then
              G.speedTier = ((G.speedTier - 1 + dir) % #G.SPEED_TIERS) + 1
              game.save_kv("tier", G.speedTier); MP.sendLobbyState()
              MP.mpFocus = f; sfx.play("click"); return
            elseif f == 3 then
              G.aiDiff = ((G.aiDiff - 1 + dir) % #G.AI_DIFFS) + 1
              game.save_kv("aidiff", G.aiDiff); MP.sendLobbyState()
              MP.mpFocus = f; sfx.play("click"); return
            end
          end
        else
          if mvL and f == 6 then f = 5
          elseif mvR and f == 5 then f = 6
          elseif mvU then f = 4 end
        end
      elseif step == 4 and MP.role == "host" then
        local FE, FK, FS = MP.FOCUS_EDIT, MP.FOCUS_KART, MP.FOCUS_START
        local nTr = #G.TRACKS
        if G.gameMode == "gp" then
          local nCups = #G.GP_CUPS
          if f >= 1 and f <= nCups then
            if mvU and f > 1 then f = f - 1; G.selGpCup = f; MP.gpPreviewPinIdx = nil; MP.gpPreviewPinCup = 0; game.save_kv("gpcup", f); MP.sendLobbyState()
            elseif mvD and f < nCups then f = f + 1; G.selGpCup = f; MP.gpPreviewPinIdx = nil; MP.gpPreviewPinCup = 0; game.save_kv("gpcup", f); MP.sendLobbyState()
            elseif mvR then f = (G.selGpCup == 5) and FE or FS end
          elseif f == FE then
            if mvL or mvU then f = 5
            elseif mvR or mvD then f = FS end
          else
            if mvL then f = (G.selGpCup == 5) and FE or G.clamp(G.selGpCup or 1, 1, nCups)
            elseif mvU then f = FK
            elseif mvD then f = FS end
          end
        else
          if f <= nTr then
            local r = math.floor((f - 1) / 2); local c = (f - 1) % 2
            local lastRow = math.floor((nTr - 1) / 2)
            local wide = (f == nTr) and (nTr % 2 == 1)
            if mvL and c == 1 then f = f - 1
            elseif mvR then f = (c == 0 and not wide and f < nTr) and (f + 1) or FS
            elseif mvU and r > 0 then f = f - 2
            elseif mvD and r < lastRow then f = math.min(nTr, f + 2) end
            if f <= nTr then G.trackIdx = f; game.save_kv("track", G.trackIdx); MP.sendLobbyState() end
          else
            if mvL then f = G.clamp(G.trackIdx or 1, 1, nTr)
            elseif mvU then f = FK
            elseif mvD then f = FS end
          end
        end
      end
      MP.mpFocus = f
      sfx.play("click")
    end

    if confEdge then
      if step == 1 then
        if f == 1 then MP.startHosting()
        elseif f == 2 then
          MP.found = {}
          if MP.netOpen then net.send("broadcast", MP.PORT, "LKM|PING"); net.send("255.255.255.255", MP.PORT, "LKM|PING") end
          sfx.play("click")
        elseif f == 3 then openOptions()
        elseif f == 4 then MP.resetToSingle(); G.state = "menu"; MP.setMenuStep(1); game.set_hud("Cup oder Strecke & Fahrer waehlen")
        elseif f >= 5 then joinHost(list[f - 4]) end
      elseif step == 2 then
        if f == 1 then cycleDrv(1)
        elseif f == 2 then cycleKart(1)
        elseif f == 3 then cycleCol(1)
        elseif f == 4 then
          if MP.role == "host" then MP.setLobbyStep(3) else openOptions() end
        elseif f == 5 then leaveToSearch() end
      elseif step == 3 and MP.role == "host" then
        if f == 1 then
          G.gameMode = (G.gameMode == "gp") and "single" or "gp"
          game.save_kv("mode", (G.gameMode == "gp") and 1 or 2); MP.sendLobbyState(); sfx.play("click")
        elseif f == 2 then
          G.speedTier = (G.speedTier % #G.SPEED_TIERS) + 1
          game.save_kv("tier", G.speedTier); MP.sendLobbyState(); sfx.play("click")
        elseif f == 3 then
          G.aiDiff = (G.aiDiff % #G.AI_DIFFS) + 1
          game.save_kv("aidiff", G.aiDiff); MP.sendLobbyState(); sfx.play("click")
        elseif f == 4 then openOptions()
        elseif f == 5 then MP.setLobbyStep(2)
        else MP.setLobbyStep(4) end
      elseif step == 4 and MP.role == "host" then
        if f == MP.FOCUS_KART then MP.setLobbyStep(3)
        elseif G.gameMode == "gp" and f == MP.FOCUS_EDIT then MP.openCustomCupEditor()
        else
          if G.gameMode == "gp" and f >= 1 and f <= #G.GP_CUPS then
            G.selGpCup = f; game.save_kv("gpcup", f); MP.sendLobbyState()
          elseif G.gameMode == "single" and f >= 1 and f <= #G.TRACKS then
            G.trackIdx = f; game.save_kv("track", G.trackIdx); MP.sendLobbyState()
          end
          sfx.play("click"); MP.hostStartRace(true)
        end
      end
    elseif backEdge then
      if step == 1 then MP.resetToSingle(); G.state = "menu"; MP.setMenuStep(1); game.set_hud("Cup oder Strecke & Fahrer waehlen")
      elseif step == 2 then leaveToSearch()
      elseif step == 3 then MP.setLobbyStep(2)
      elseif step == 4 then MP.setLobbyStep(3) end
    end
  end
end
