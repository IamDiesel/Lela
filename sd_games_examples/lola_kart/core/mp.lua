return function(G)
  local MP = G.MP
  -- Fokus-Indizes der Buttons in Menue-Schritt 4 (Strecken belegen 1..#G.TRACKS)
  MP.FOCUS_KART, MP.FOCUS_START = 101, 102

  --- Streckenkarte `tr` in Menue-Schritt 4 (Einzelrennen): x, y, Breite, Hoehe.
  --- 2-spaltiges Raster; bei ungerader Anzahl ist die letzte Karte breit. Ab 9 Strecken
  --- ruecken die Karten zusammen, damit der Tipp-Text darunter frei bleibt.
  function MP.trackCardRect(tr, nTr)
    local row, col = math.floor((tr - 1) / 2), (tr - 1) % 2
    local step, h = 48, 42
    if nTr > 8 then step, h = 41, 37 end
    local bw = (tr == nTr and nTr % 2 == 1) and 384 or 188
    return 20 + col * 196, 58 + row * step, bw, h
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
  MP.F1_GEAR_NAMES = { "A: 4G ENG", "B: 4G SPORT", "C: 5G F1" }

  function MP.cycleF1Gear(dir)
    G.f1GearMode = (((G.f1GearMode or 3) - 1 + (dir or 1)) % 3) + 1
    game.save_kv("f1_gear", G.f1GearMode)
    G.engTopCreep = 0
    G.engGearHold = 0
    G.engShiftCut = 0
    G.engBlipTimer = 0
    -- Gang sofort sauber an aktuelle Geschwindigkeit anpassen (beim Umschalten in der Pause!)
    local pl = G.MP and G.MP.localPlayer and G.MP.localPlayer()
    if pl then
      local tier = G.SPEED_TIERS[G.speedTier] or G.SPEED_TIERS[2]
      local spd01 = G.clamp((pl.speed or 0) / math.max(tier.maxSpd or 2620, 1), 0, 1.42)
      local f1Tables = {
        [1] = { 0.48, 0.76, 1.07, 1.36 },
        [2] = { 0.44, 0.69, 0.91, 1.10 },
        [3] = { 0.46, 0.72, 0.91, 1.09, 1.36 },
      }
      local gt = f1Tables[G.f1GearMode] or f1Tables[3]
      local bestG = 1
      for i = 1, #gt - 1 do
        if spd01 > gt[i] * 0.92 then bestG = i + 1 end
      end
      if (G.f1GearMode == 1 or G.f1GearMode == 3) and bestG == #gt and (pl.boostTimer or 0) <= 0 then
        bestG = #gt - 1
      end
      G.engGear = bestG
      G.engMaxGear = #gt
    else
      G.engGear = 1
    end
    sfx.play("click")
  end

  function MP.applyAudioLevels()
    local bg = MP.VOL_GAINS[G.clamp(G.bgmVolIdx or 3, 1, 4)] or 0.70
    local eg = MP.VOL_GAINS[G.clamp(G.engVolIdx or 3, 1, 4)] or 0.70
    local sg = MP.VOL_GAINS[G.clamp(G.sfxVolIdx or 3, 1, 4)] or 0.70
    if sfx.set_levels then sfx.set_levels(bg, eg, sg) end
    if (G.state == "race" or G.state == "countdown") and sfx.bgm then
      sfx.bgm(bg > 0.01)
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
      MP.mpFocus = (G.gameMode == "single") and G.clamp(G.trackIdx or 1, 1, #G.TRACKS) or MP.FOCUS_START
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
        G.gpActive = true; G.gpRaceIdx = 1; G.trackIdx = 1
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
    local pkt = string.format("LKM|START|%d|%s|%d|%d|%d|%s|%d",
      MP.raceSeq, G.gameMode, G.trackIdx, G.speedTier, G.gpActive and G.gpRaceIdx or 0, table.concat(slotParts, ";"), G.aiDiff or 2)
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
    MP.sendToHostOrAll(string.format("LKM|LOBBY|%s|%d|%d|%d|%s|%d", G.gameMode, G.trackIdx, G.speedTier, G.gpRaceIdx, table.concat(parts, ";"), G.aiDiff or 2))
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
            elseif kind == "yarn" then G.yarns[#G.yarns + 1] = { z = iz, x = ix, target = (itgt >= 1 and itgt <= 6) and itgt or nil, life = 4.2 } end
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
          if G.state == "countdown" and not G.cdSyncReady then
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
    elseif MP.active and (G.state == "race" or G.state == "countdown") then
      if G.state == "countdown" and not G.cdSyncReady then
        G.cdWaitTimer = (G.cdWaitTimer or 0) + dt
        if MP.role == "host" then
          local allReady = true
          for s = 2, 6 do
            if MP.peers[s] and not (G.mpReadyPeers and G.mpReadyPeers[s]) then
              allReady = false; break
            end
          end
          if allReady or G.cdWaitTimer >= 2.2 then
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
          if G.cdWaitTimer >= 2.8 then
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
      MP.menuFocus = (G.gameMode == "gp") and MP.FOCUS_START or G.clamp(G.trackIdx or 1, 1, #G.TRACKS)
      game.set_hud((G.gameMode == "gp") and "4/4: Lola-Cup bereit!" or "4/4: Strecke waehlen & los!")
    end
    MP.resetMenuNav(0.12)
  end

  function MP.returnToMainMenu()
    MP.paused = false; MP.menuQuitConfirm = false
    if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
    sfx.bgm(false); sfx.stop(); G.gpActive = false
    MP.resetToSingle()
    G.state = "menu"; G.menuTouchDown = true; G.touchCooldown = 0.24
    MP.setMenuStep(G.menuStep or 1)
  end

  function MP.getPauseItems()
    local rLbl = "AUFLOESUNG: " .. (MP.RES_NAMES[G.res3dMode] or "640p (HD)")
    local dLbl = "AUTO-FPS (DRS): " .. (G.drsOn and "AN" or "AUS")
    local fLbl = "TV-FILTER: " .. (G.sharpFilter and "SCHARF" or "WEICH")
    local eLbl = "MOTOR-SOUND: " .. (MP.VOL_NAMES[G.engVolIdx or 3] or "NORMAL")
    local gLbl = "F1-GETRIEBE: " .. (MP.F1_GEAR_NAMES[G.f1GearMode or 3] or "C: 5G F1")
    local bLbl = "MUSIK: " .. (MP.VOL_NAMES[G.bgmVolIdx or 3] or "NORMAL")
    local sLbl = "SOUNDS & UI: " .. (MP.VOL_NAMES[G.sfxVolIdx or 3] or "NORMAL")
    local items
    if MP.active then
      items = {
        { id = "resume", label = "WEITERFAHREN" },
        { id = "engvol", label = eLbl },
        { id = "f1gear", label = gLbl },
        { id = "bgmvol", label = bLbl },
        { id = "sfxvol", label = sLbl },
        { id = "res",    label = rLbl },
        { id = "drs",    label = dLbl },
        { id = "flt",    label = fLbl },
        { id = "menu",   label = "ZURUECK ZUM HAUPTMENUE" },
        { id = "exit",   label = "APP BEENDEN" },
      }
    else
      items = {
        { id = "resume",  label = "WEITERFAHREN" },
        { id = "restart", label = "RENNEN NEUSTARTEN" },
        { id = "engvol",  label = eLbl },
        { id = "f1gear",  label = gLbl },
        { id = "bgmvol",  label = bLbl },
        { id = "sfxvol",  label = sLbl },
        { id = "res",     label = rLbl },
        { id = "drs",     label = dLbl },
        { id = "flt",     label = fLbl },
        { id = "menu",    label = "ZURUECK ZUM HAUPTMENUE" },
        { id = "exit",    label = "APP BEENDEN" },
      }
    end
    MP.insertPipeItem(items, "flt")
    return items
  end

  -- Menuepunkt fuer das Pipelining hinter dem Eintrag `afterId` einfuegen (nur wenn verfuegbar)
  function MP.insertPipeItem(items, afterId)
    if not G.pipeAvail then return end
    for i = 1, #items do
      if items[i].id == afterId then
        table.insert(items, i + 1, { id = "pipe", label = "PIPELINE (2 KERNE): " .. (G.pipeOn and "AN" or "AUS") })
        return
      end
    end
  end

  function MP.togglePipeline()
    if not G.pipeAvail then return end
    G.pipeOn = r3d.set_pipeline(not G.pipeOn)
    game.save_kv("pipe", G.pipeOn and 1 or 0)
    sfx.play("click")
  end

  function MP.execPauseAction(act)
    sfx.play("click")
    if act == "resume" then MP.paused = false; G.menuTouchDown = true; G.touchCooldown = 0.2; return "resume"
    elseif act == "restart" then MP.paused = false; G.PHYS.startRace(); return "restart"
    elseif act == "engvol" then MP.cycleEngVol(1); return "engvol"
    elseif act == "f1gear" then MP.cycleF1Gear(1); return "f1gear"
    elseif act == "bgmvol" then MP.cycleBgmVol(1); return "bgmvol"
    elseif act == "sfxvol" then MP.cycleSfxVol(1); return "sfxvol"
    elseif act == "res" then MP.cycleResMode(1); return "res"
    elseif act == "drs" then
      G.drsOn = not G.drsOn; game.save_kv("drs", G.drsOn and 1 or 0)
      G.drsEffMode = G.res3dMode; G.drsTimer = 0; G.drsHighTime = 0
      if r3d and r3d.set_res then r3d.set_res(G.res3dMode) end
      return "drs"
    elseif act == "flt" then MP.toggleSharpFilter(); return "flt"
    elseif act == "pipe" then MP.togglePipeline(); return "pipe"
    elseif act == "menu" then MP.returnToMainMenu(); return "menu"
    elseif act == "exit" then MP.paused = false; sfx.bgm(false); sfx.stop(); game.exit(); return "exit" end
    return nil
  end

  function MP.updatePauseMenu(dt, touches, confEdge, backEdge)
    local items = MP.getPauseItems()
    MP.pauseFocus = G.clamp(MP.pauseFocus, 1, #items)
    MP.pauseNavCd = math.max(0, MP.pauseNavCd - dt)
    if #touches > 0 and not G.menuTouchDown and G.touchCooldown <= 0 then
      G.menuTouchDown = true; G.touchCooldown = 0.16
      local tx, ty = touches[1].x, touches[1].y
      local bx, bw, bh, by0, step = MP.pauseLayout(#items)
      for i = 1, #items do
        local by = by0 + (i - 1) * step
        if tx >= bx and tx <= bx + bw and ty >= by and ty <= by + bh then
          MP.pauseFocus = i; return MP.execPauseAction(items[i].id)
        end
      end
    elseif #touches == 0 then G.menuTouchDown = false end

    local mvL, mvR, mvU, mvD = MP.pollMenuNav(dt)
    if mvU then MP.pauseFocus = (MP.pauseFocus > 1) and (MP.pauseFocus - 1) or #items; sfx.play("click")
    elseif mvD then MP.pauseFocus = (MP.pauseFocus < #items) and (MP.pauseFocus + 1) or 1; sfx.play("click")
    elseif items[MP.pauseFocus].id == "res" and (mvL or mvR) then
      MP.cycleResMode(mvL and -1 or 1); return "res"
    elseif items[MP.pauseFocus].id == "engvol" and (mvL or mvR) then
      MP.cycleEngVol(mvL and -1 or 1); return "engvol"
    elseif items[MP.pauseFocus].id == "f1gear" and (mvL or mvR) then
      MP.cycleF1Gear(mvL and -1 or 1); return "f1gear"
    elseif items[MP.pauseFocus].id == "bgmvol" and (mvL or mvR) then
      MP.cycleBgmVol(mvL and -1 or 1); return "bgmvol"
    elseif items[MP.pauseFocus].id == "sfxvol" and (mvL or mvR) then
      MP.cycleSfxVol(mvL and -1 or 1); return "sfxvol"
    elseif items[MP.pauseFocus].id == "drs" and (mvL or mvR) then
      return MP.execPauseAction("drs")
    elseif items[MP.pauseFocus].id == "flt" and (mvL or mvR) then
      MP.toggleSharpFilter(); return "flt"
    elseif items[MP.pauseFocus].id == "pipe" and (mvL or mvR) then
      MP.togglePipeline(); return "pipe"
    end
    if confEdge then return MP.execPauseAction(items[MP.pauseFocus].id)
    elseif backEdge then MP.paused = false; sfx.play("click"); return "resume" end
    return nil
  end

  function MP.getMenuOptionsItems()
    local rLbl = "AUFLOESUNG: " .. (MP.RES_NAMES[G.res3dMode] or "640p (HD)")
    local dLbl = "AUTO-FPS (DRS): " .. (G.drsOn and "AN" or "AUS")
    local fLbl = "TV-FILTER: " .. (G.sharpFilter and "SCHARF (PIXEL)" or "WEICH")
    local eLbl = "MOTOR-SOUND: " .. (MP.VOL_NAMES[G.engVolIdx or 3] or "NORMAL")
    local gLbl = "F1-GETRIEBE: " .. (MP.F1_GEAR_NAMES[G.f1GearMode or 3] or "C: 5G F1")
    local bLbl = "MUSIK: " .. (MP.VOL_NAMES[G.bgmVolIdx or 3] or "NORMAL")
    local sLbl = "SOUNDS & UI: " .. (MP.VOL_NAMES[G.sfxVolIdx or 3] or "NORMAL")
    local iLbl = G.hasImu and ("IMU-NEIGUNG: " .. (G.imuOn and "AN" or "AUS")) or "IMU: KEIN SENSOR"
    local aLbl = "LENKHILFE: " .. (G.assistOn and "AN" or "AUS")
    local items = {
      { id = "close",  label = "WEITER" },
      { id = "engvol", label = eLbl },
      { id = "f1gear", label = gLbl },
      { id = "bgmvol", label = bLbl },
      { id = "sfxvol", label = sLbl },
      { id = "res",    label = rLbl },
      { id = "drs",    label = dLbl },
      { id = "filter", label = fLbl },
      { id = "imu",    label = iLbl },
      { id = "assist", label = aLbl },
      { id = "exit",   label = "APP BEENDEN" },
    }
    MP.insertPipeItem(items, "drs")
    return items
  end

  -- Gemeinsame Geometrie fuer Zeichnen und Antippen der beiden Menues (platzsparend fuer bis zu 12 Eintraege).
  function MP.pauseLayout(count)
    if count >= 12 then return 170, 300, 18, 52, 21 end
    if count >= 11 then return 170, 300, 19, 60, 22 end
    if count >= 10 then return 170, 300, 20, 66, 23 end
    if count >= 8  then return 170, 300, 21, 74, 24 end
    return 180, 280, 22, 84, 26
  end

  function MP.optionsLayout(count)
    if count >= 12 then return 156, 328, 18, 50, 21 end
    if count >= 11 then return 156, 328, 20, 52, 23 end
    if count >= 10 then return 156, 328, 21, 58, 24 end
    if count >= 8  then return 156, 328, 21, 64, 24 end
    return 160, 320, 22, 74, 26
  end

  local function execMenuOption(id, dir)
    if id == "close" then
      MP.menuQuitConfirm = false; sfx.play("click")
    elseif id == "engvol" then
      MP.cycleEngVol(dir or 1)
    elseif id == "f1gear" then
      MP.cycleF1Gear(dir or 1)
    elseif id == "bgmvol" then
      MP.cycleBgmVol(dir or 1)
    elseif id == "sfxvol" then
      MP.cycleSfxVol(dir or 1)
    elseif id == "res" then
      MP.cycleResMode(dir or 1)
    elseif id == "drs" then
      G.drsOn = not G.drsOn; game.save_kv("drs", G.drsOn and 1 or 0)
      G.drsEffMode = G.res3dMode; G.drsTimer = 0; G.drsHighTime = 0
      if r3d and r3d.set_res then r3d.set_res(G.res3dMode) end
      sfx.play("click")
    elseif id == "filter" then
      MP.toggleSharpFilter()
    elseif id == "pipe" then
      MP.togglePipeline()
    elseif id == "imu" then
      if G.hasImu then G.imuOn = not G.imuOn; game.save_kv("imu", G.imuOn and 1 or 0) end
      sfx.play("click")
    elseif id == "assist" then
      G.assistOn = not G.assistOn; game.save_kv("assist3", G.assistOn and 1 or 0); sfx.play("click")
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
      local bx, bw, bh, by0, step = MP.optionsLayout(count)
      local hit = false
      for i = 1, count do
        local by = by0 + (i - 1) * step
        if tx >= bx and tx <= bx + bw and ty >= by and ty <= by + bh then
          MP.pauseFocus = i; execMenuOption(items[i].id, 1); hit = true; break
        end
      end
      if not hit and (tx < 130 or tx > 510 or ty < 20 or ty > 312) then
        MP.menuQuitConfirm = false; sfx.play("click")
      end
      return
    elseif #touches == 0 then G.menuTouchDown = false end

    local mvL, mvR, mvU, mvD = MP.pollMenuNav(dt)
    if mvU then MP.pauseFocus = (MP.pauseFocus > 1) and (MP.pauseFocus - 1) or count; sfx.play("click")
    elseif mvD then MP.pauseFocus = (MP.pauseFocus < count) and (MP.pauseFocus + 1) or 1; sfx.play("click")
    elseif mvL or mvR then
      local curId = items[MP.pauseFocus].id
      if curId == "engvol" or curId == "f1gear" or curId == "bgmvol" or curId == "sfxvol" or curId == "res" or curId == "drs" or curId == "filter" or curId == "imu" or curId == "assist" or curId == "pipe" then
        execMenuOption(curId, mvL and -1 or 1)
      end
    end
    if confEdge then execMenuOption(items[MP.pauseFocus].id, 1)
    elseif backEdge then MP.menuQuitConfirm = false; sfx.play("click") end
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
    -- Optionen-Button unten rechts
    if tx >= 522 and tx <= 630 and ty >= 308 and ty <= 332 then
      MP.menuQuitConfirm = true; MP.pauseFocus = 1; MP.pauseNavCd = 0.18; sfx.play("click"); return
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
              MP.menuQuitConfirm = true; MP.pauseFocus = 1; MP.pauseNavCd = 0.18; sfx.play("click")
            end
            return
          end
        end
      elseif tx >= 180 and tx <= 460 and ty >= 270 and ty <= 304 then
        MP.setMenuStep(2)
      end

    elseif step == 2 then
      local gx0, gy0, cw, ch, gap = 12, 36, 124, 84, 6
      for i = 1, #G.DRIVERS do
        local r = math.floor((i - 1) / 3); local c = (i - 1) % 3
        local x = gx0 + c * (cw + gap); local y = gy0 + r * (ch + gap)
        if tx >= x and tx <= x + cw and ty >= y and ty <= y + ch then
          local wasSame = (G.selDriver == i)
          G.selDriver = i; MP.menuFocus = i; game.save_kv("drv", G.selDriver)
          if wasSame then MP.setMenuStep(3) else sfx.play("click") end
          return
        end
      end
      if tx >= 416 and tx <= 620 and ty >= 254 and ty <= 294 then
        MP.setMenuStep(3)
      elseif tx >= 416 and tx <= 620 and ty >= 36 and ty <= 250 then
        MP.setMenuStep(3)
      end

    elseif step == 3 then
      for k = 1, #G.KARTS do
        local row = math.floor((k - 1) / 2); local colI = (k - 1) % 2
        local bx = 282 + colI * 171; local by = 60 + row * 48
        if tx >= bx and tx <= bx + 166 and ty >= by and ty <= by + 42 then
          G.selKart = k; MP.menuFocus = k
          game.save_kv("kart", G.selKart); G.refreshKartSlot(1, G.selKart, G.selKartCol)
          sfx.play("click"); return
        end
      end
      for cI = 1, #G.KART_COLORS do
        local bx = 282 + (cI - 1) * 42
        if tx >= bx and tx <= bx + 38 and ty >= 180 and ty <= 218 then
          G.selKartCol = cI; MP.menuFocus = 4 + cI
          game.save_kv("kcol", G.selKartCol); G.refreshKartSlot(1, G.selKart, G.selKartCol)
          sfx.play("click"); return
        end
      end
      if tx >= 282 and tx <= 392 and ty >= 250 and ty <= 292 then
        MP.setMenuStep(2)
      elseif tx >= 400 and tx <= 620 and ty >= 250 and ty <= 292 then
        MP.setMenuStep(4)
      end

    else -- step == 4
      if G.gameMode == "single" then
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

  -- 4-Schritt-Menue-Navigation fuer Gamepad / Steuerkreuz
  function MP.handleMenuPad(dt, confEdge, backEdge)
    local mvL, mvR, mvU, mvD = MP.pollMenuNav(dt)
    local step = G.menuStep or 1
    local f = MP.menuFocus or 1

    if mvL or mvR or mvU or mvD then
      if step == 1 then
        if f <= 3 then
          if mvL and f > 1 then f = f - 1
          elseif mvR and f < 3 then f = f + 1
          elseif mvD then f = f + 3 end
        elseif f <= 6 then
          if f == 4 and mvL then
            G.speedTier = ((G.speedTier - 2) % #G.SPEED_TIERS) + 1; game.save_kv("tier", G.speedTier)
          elseif f == 4 and mvR then
            G.speedTier = (G.speedTier % #G.SPEED_TIERS) + 1; game.save_kv("tier", G.speedTier)
          elseif f == 5 and mvL then
            G.aiDiff = ((G.aiDiff - 2) % #G.AI_DIFFS) + 1; game.save_kv("aidiff", G.aiDiff)
          elseif f == 5 and mvR then
            G.aiDiff = (G.aiDiff % #G.AI_DIFFS) + 1; game.save_kv("aidiff", G.aiDiff)
          elseif mvL and f > 4 then f = f - 1
          elseif mvR and f < 6 then f = f + 1
          elseif mvU then f = f - 3
          elseif mvD then f = 7 end
        else
          if mvU then f = 4 end
        end
      elseif step == 2 then
        if f <= 9 then
          local r = math.floor((f - 1) / 3); local c = (f - 1) % 3
          if mvL and c > 0 then f = f - 1
          elseif mvR then f = (c < 2) and (f + 1) or 10
          elseif mvU and r > 0 then f = f - 3
          elseif mvD and r < 2 then f = f + 3 end
        else
          if mvL then f = G.clamp(G.selDriver or 3, 1, 9) end
        end
      elseif step == 3 then
        if f <= 4 then
          local r = math.floor((f - 1) / 2); local c = (f - 1) % 2
          if mvL and c > 0 then f = f - 1
          elseif mvR and c == 0 then f = f + 1
          elseif mvU and r > 0 then f = f - 2
          elseif mvD then f = (r == 0) and (f + 2) or (4 + G.selKartCol) end
        elseif f <= 12 then
          local ci = f - 4
          if mvL then ci = (ci > 1) and (ci - 1) or #G.KART_COLORS
          elseif mvR then ci = (ci < #G.KART_COLORS) and (ci + 1) or 1
          elseif mvU then f = (ci <= 4) and 3 or 4; ci = nil
          elseif mvD then f = 14; ci = nil end
          if ci then
            f = 4 + ci
            G.selKartCol = ci; game.save_kv("kcol", G.selKartCol); G.refreshKartSlot(1, G.selKart, G.selKartCol)
          end
        else
          if mvL and f == 14 then f = 13
          elseif mvR and f == 13 then f = 14
          elseif mvU then f = 4 + G.selKartCol end
        end
      else -- step == 4
        local FK, FS = MP.FOCUS_KART, MP.FOCUS_START
        local nTr = #G.TRACKS
        if G.gameMode == "gp" then
          if mvU then f = FK
          elseif mvD then f = FS end
        else
          if f <= nTr then
            -- 2-spaltiges Raster; bei ungerader Anzahl ist die letzte Strecke breit
            local r = math.floor((f - 1) / 2); local c = (f - 1) % 2
            local lastRow = math.floor((nTr - 1) / 2)
            local wide = (f == nTr) and (nTr % 2 == 1)
            if mvL and c == 1 then f = f - 1
            elseif mvR then f = (c == 0 and not wide and f < nTr) and (f + 1) or FS
            elseif mvU and r > 0 then f = f - 2
            elseif mvD and r < lastRow then f = math.min(nTr, f + 2) end
            if f <= nTr then G.trackIdx = f; game.save_kv("track", G.trackIdx) end
          else
            if mvL then f = G.clamp(G.trackIdx or 2, 1, nTr)
            elseif mvU then f = FK
            elseif mvD then f = FS end
          end
        end
      end
      MP.menuFocus = f
      sfx.play("click")
    end

    if confEdge then
      if step == 1 then
        if f == 1 then G.gameMode = "gp"; game.save_kv("mode", 1); MP.setMenuStep(2)
        elseif f == 2 then G.gameMode = "single"; game.save_kv("mode", 2); MP.setMenuStep(2)
        elseif f == 3 then sfx.play("click"); MP.enterLobby()
        elseif f == 4 then G.speedTier = (G.speedTier % #G.SPEED_TIERS) + 1; game.save_kv("tier", G.speedTier); sfx.play("click")
        elseif f == 5 then G.aiDiff = (G.aiDiff % #G.AI_DIFFS) + 1; game.save_kv("aidiff", G.aiDiff); sfx.play("click")
        elseif f == 6 then MP.menuQuitConfirm = true; MP.pauseFocus = 1; MP.pauseNavCd = 0.18; sfx.play("click")
        else MP.setMenuStep(2) end
      elseif step == 2 then
        if f >= 1 and f <= 9 then
          G.selDriver = f; game.save_kv("drv", G.selDriver)
        end
        MP.setMenuStep(3)
      elseif step == 3 then
        if f >= 1 and f <= 4 then
          G.selKart = f; game.save_kv("kart", G.selKart); G.refreshKartSlot(1, G.selKart, G.selKartCol)
          MP.menuFocus = 14; sfx.play("click")
        elseif f >= 5 and f <= 12 then
          G.selKartCol = f - 4; game.save_kv("kcol", G.selKartCol); G.refreshKartSlot(1, G.selKart, G.selKartCol)
          MP.menuFocus = 14; sfx.play("click")
        elseif f == 13 then
          MP.setMenuStep(2)
        else
          MP.setMenuStep(4)
        end
      else
        if f == MP.FOCUS_KART then
          MP.setMenuStep(3)
        else
          if G.gameMode == "single" and f >= 1 and f <= #G.TRACKS then G.trackIdx = f; game.save_kv("track", G.trackIdx) end
          sfx.play("click")
          if G.gameMode == "gp" then G.PHYS.startGrandPrix() else G.gpActive = false; G.PHYS.startRace() end
        end
      end
    elseif backEdge then
      if step > 1 then
        MP.setMenuStep(step - 1)
      else
        MP.menuQuitConfirm = true; MP.pauseFocus = 1; MP.pauseNavCd = 0.18; sfx.play("click")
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
      MP.menuQuitConfirm = true; MP.pauseFocus = 1; MP.pauseNavCd = 0.18
      G.menuTouchDown = true; G.touchCooldown = 0.2
      sfx.play("click")
    end

    local function cycleDrv(dir)
      G.selDriver = ((G.selDriver - 1 + dir) % #G.DRIVERS) + 1
      game.save_kv("drv", G.selDriver)
      MP.sendClientCfg()
      sfx.play("click")
    end

    local function cycleKart(dir)
      G.selKart = ((G.selKart - 1 + dir) % #G.KARTS) + 1
      game.save_kv("kart", G.selKart)
      G.refreshKartSlot(1, G.selKart, G.selKartCol)
      MP.sendClientCfg()
      sfx.play("click")
    end

    local function cycleCol(dir)
      G.selKartCol = ((G.selKartCol - 1 + dir) % #G.KART_COLORS) + 1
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
        if G.gameMode == "single" then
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
        local FK, FS = MP.FOCUS_KART, MP.FOCUS_START
        local nTr = #G.TRACKS
        if G.gameMode == "gp" then
          if mvU then f = FK
          elseif mvD then f = FS end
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
        else
          if G.gameMode == "single" and f >= 1 and f <= #G.TRACKS then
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
