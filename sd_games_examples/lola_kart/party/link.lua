-- Lola-Kart 3D · Pfotenparty im WLAN
--
-- Der Gastgeber fuehrt den Ablauf und schickt seinen Stand immer wieder komplett, ein verlorenes Paket schadet also
-- nicht. Mitspieler rechnen nichts am Ablauf, sie zeichnen den Stand und melden ihre Tasten.
--
-- Pakete "LKM|PP|art|...":
--   F  Gaeste und Einstellungen (Gastgeber, jede Sekunde)       S  Ablauf und Punkte (Gastgeber, mehrmals je Sekunde)
--   X  Bild eines gemeinsamen Spiels (Gastgeber, 25-mal)        G  Bild eines Torspiels (jeder sein eigenes)
--   I  Tasten eines Mitspielers                                 K  heisse Kartoffel     T  Leckerli     E  Party vorbei
--   B  jemand ist am Blitzer vorbei (wer das Kart steuert; der Gastgeber reicht es weiter)
--
-- Torspiele rechnet jedes Geraet selbst, gleicher Startwert heisst gleiches Spiel. G dient nur dem Fernsehbild.
return function(G)
  local PARTY, MP = G.PARTY, G.MP
  local HEAD = "LKM|PP|"
  local STALE = 0.3                                      -- so lange gelten Stick und gehaltene Tasten ohne neues Paket
  local LOST_HOST, LOST_PEER = 12, 8                     -- Sekunden Stille, bis jemand als weg gilt
  local RATE = { field = 1, state = 0.12, stateRace = 0.4, joint = 0.04, gate = 0.066, pad = 0.033, padIdle = 0.25, potato = 0.2 }
  local due = {}                                         -- je Paketart: Zeit bis zum naechsten Senden
  local seen = {}                                        -- Gastgeber: zuletzt gemeldete Tastenzahl je Platz
  local remote = {}                                      -- Gastgeber: Tasten der Mitspieler je Platz
  local pressTouch = false                               -- kam der letzte Druck vom Finger?
  local presses, seq, lastSeq, heardAt = 0, 0, 0, 0
  local mark = nil                                       -- was beim letzten Druck zu sehen war (PARTY.DUEL.mark, PARTY.MOUSE.mark)
  local knocks = { 0, 0, 0, 0, 0 }                         -- Druecke auf Sprung, Angriff 1, Angriff 2, Block und "irgendwas" (hooks.lua)

  local function send(kind, body) MP.sendToHostOrAll(HEAD .. kind .. "|" .. (body or "")) end
  PARTY.send = send

  local function every(name, dt, rate)
    due[name] = (due[name] or 0) - dt
    if due[name] > 0 then return false end
    due[name] = rate
    return true
  end

  local function csv(list, n)
    local out = {}
    for i = 1, n or #list do out[i] = tostring(list[i] or "") end
    return table.concat(out, ",")
  end
  local function nums(str)
    local out = {}
    for i, v in ipairs(MP.split(str, ",")) do out[i] = tonumber(v) end
    return out
  end

  -- ===== Gastgeber =====

  local function packField(S)
    local ents = {}
    for s, f in ipairs(S.field) do
      ents[s] = string.format("%d:%d:%d:%d:%d:%s", f.drv, f.kart, G.OUTFIT.pack(f.kcol, f.look), f.human and 1 or 0, S.team[s], (f.name:gsub("[:;|,]", " ")))
    end
    return string.format("%d|%d|%d|%d|%s|%d", S.races, S.gates, S.teams, G.tvParty.on and 1 or 0, table.concat(ents, ";"), S.explain and 1 or 0)
  end

  -- Einfache Felder des Ablaufs, in dieser Reihenfolge im Paket; leer = nil
  local KEYS = { "phase", "t", "limit", "race", "game", "gameSeed", "chooser", "cursor", "vetoed", "veto", "track", "pick", "rule", "gateSeed", "readyMask", "hold", "vetoPick", "solo" }

  local function packState(S)
    seq = seq + 1
    local v, cards, n = {}, {}, #S.field
    for i, k in ipairs(KEYS) do v[i] = k == "t" and string.format("%.2f", S.t) or tostring(S[k] or "") end
    for i, c in ipairs(S.cards or {}) do cards[i] = c.used and -c.track or c.track end      -- minus = schon gefahren
    return table.concat({ seq, table.concat(v, ","), table.concat(cards, ",") .. ";" .. table.concat(S.rules or {}, ","), csv(S.pts, n), csv(S.gain, n), csv(S.order or {}), S.phase == "honors" and PARTY.packHonors(S) or "" }, "|")
  end

  --- Wer dazukommt oder verschwindet: Platz an einen Menschen oder an eine Aushilfskatze geben.
  local function syncGuests(S, now)
    for s = 2, #S.field do
      local p, f = MP.peers[s], S.field[s]
      if p and now - math.max(p.lastRx or 0, S.since or 0) > LOST_PEER then
        MP.notice(PARTY.nameOf(s) .. " ist weg", "Eine Aushilfskatze springt ein")
        MP.peers[s], p = nil, nil
      end
      if (p ~= nil) ~= f.human then
        f.human, due.field = p ~= nil, 0
        seen[s], remote[s] = nil, nil
        f.name = p and p.name or ""
        if S.run and S.phase == "game" then PARTY.setBot(S.run, s, not f.human and f.skill or nil) end
      end
      if p then p.drv, p.kart, p.kcol, p.look = f.drv, f.kart, f.kcol, f.look end      -- das Partyfeld steht fest
    end
  end

  local function hostSend(S, dt)
    if every("field", dt, RATE.field) then send("F", packField(S)) end
    if every("state", dt, G.state == "party" and RATE.state or RATE.stateRace) then send("S", packState(S)) end
    if S.phase == "game" and S.run and every("joint", dt, RATE.joint) then send("X", S.gameSeed .. "|" .. PARTY.packGame(S.run)) end
    if G.state == "race" and S.rule == 1 and every("potato", dt, RATE.potato) then
      send("K", string.format("%d|%.1f", PARTY.potato.holder or 0, PARTY.potato.left))
    end
  end

  --- Tasten der Mitspieler; ein Druck zaehlt genau einmal, auch wenn Pakete fehlen.
  --- Kommt eine Weile nichts, laesst der Mitspieler los, sonst liefe seine Figur bei einem Haenger ueber die Kante.
  function PARTY.remotePads()
    local out, now = {}, game.time()
    for s, r in pairs(remote) do
      if now - r.at > STALE and PARTY.S.phase == "game" then r.k, r.a, r.x, r.y = 0, false, 0, 0 end
      local hit = 0
      for n, count in ipairs(r.knocks or {}) do if count ~= r.known[n] then hit = hit | 1 << (n - 1) end end
      r.known = r.knocks
      local x, y = r.x, r.y
      if PARTY.S.phase ~= "game" then                    -- beim Auswaehlen zaehlt auch ein kurzer Druck zwischen zwei Bildern
        x, y = x ~= 0 and x or r.flickX or 0, y ~= 0 and y or r.flickY or 0
      end
      r.flickX, r.flickY = nil, nil
      out[s] = { k = r.k, hit = hit, a = r.a, x = x, y = y, touch = r.touch, press = seen[s] ~= nil and r.count ~= seen[s], card = r.card, mark = r.mark }
      seen[s], r.card = r.count, nil
    end
    return out
  end

  --- Auf Platz s spielt jetzt ein anderes Geraet: Seine Zaehler beginnen von vorn.
  function PARTY.forgetPad(s) seen[s], remote[s] = nil, nil end

  --- Stand sofort statt erst beim naechsten Takt melden (jemand hat "bereit" gedrueckt).
  function PARTY.sendStateSoon() due.state = 0 end

  -- ===== Mitspieler =====

  local function leaveParty(title, sub)
    PARTY.stop()
    MP.active, MP.paused = false, false
    if title then MP.notice(title, sub); MP.resetToSingle() end
    if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
    if G.playBgmTheme then G.playBgmTheme("menu", true) end
    if G.prepareMenuSprites then G.prepareMenuSprites() end
    if title then PARTY.openSetup() else MP.enterLobby() end
  end

  PARTY.leave = leaveParty                               -- mit Titel: ganz heraus, sonst zurueck in den Raum

  local function onField(f)
    if not PARTY.on then
      if G.state ~= "mp_lobby" then return end
      PARTY.on, PARTY.S = true, { phase = "wait", t = 0, race = 0, pts = {}, gain = {}, cards = {}, rule = 0, track = 1 }
      MP.active, MP.paused, MP.menuQuitConfirm = true, false, false
      G.state, G.gpActive, G.gameMode, lastSeq, presses = "party", false, "single", 0, 0
      if G.playBgmTheme then G.playBgmTheme("menu", true) end
    end
    local S = PARTY.S
    S.races, S.gates, S.teams, S.tv = tonumber(f[4]) or 3, tonumber(f[5]) or 1, tonumber(f[6]) or 6, f[7] == "1"
    S.explain = f[9] == "1"
    S.field, S.team = {}, {}
    for s, ent in ipairs(MP.split(f[8], ";")) do
      local p = MP.split(ent, ":")
      S.field[s] = { drv = tonumber(p[1]) or 1, kart = tonumber(p[2]) or 1, human = p[4] == "1", name = G.NAMES.clean(p[6]), skill = 0.5 }
      S.field[s].kcol, S.field[s].look = G.OUTFIT.unpack(p[3])
      S.team[s] = tonumber(p[5]) or s
    end
    local me = S.field[MP.slot]
    if me then G.selDriver = me.drv end
  end

  local function onState(f)
    local S = PARTY.S
    local n = tonumber(f[4]) or 0
    if not (PARTY.on and S.field) or n <= lastSeq then return end
    lastSeq = n
    local was, v = S.phase, MP.split(f[5], ",")
    for i, k in ipairs(KEYS) do
      if k == "phase" or k == "game" then S[k] = v[i] ~= "" and v[i] or nil
      elseif k ~= "t" then S[k] = tonumber(v[i]) end
    end
    S.rule, S.track, S.race = S.rule or 0, S.track or 1, S.race or 0
    local choice = MP.split(f[6], ";")
    S.cards, S.rules = {}, nums(choice[2] or "")
    for i, t in ipairs(nums(choice[1] or "")) do S.cards[i] = { track = math.abs(t), used = t < 0 } end
    S.pts, S.gain, S.order = nums(f[7]), nums(f[8]), nums(f[9])
    if S.phase == "honors" then S.honors = PARTY.unpackHonors(f[10]) end
    if S.phase ~= was then
      S.t, S.run = tonumber(v[2]) or 0, nil
      if S.phase == "honors" or S.phase == "podium" then PARTY.enterCeremony(S.phase)
      elseif S.phase == "scores" then sfx.play("applause") end
    end
    PARTY.checkRace()
    -- Zielpaket verpasst: trotzdem mit den anderen weiter
    if S.phase ~= "race" and G.state ~= "party" then S.stray = (S.stray or 0) + 1 else S.stray = 0 end
    if S.stray > 4 then
      if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
      G.state, MP.paused, S.stray = "party", false, 0
    end
  end

  local function clientSend(S, pad, dt)
    if pad.press then presses, pressTouch = presses + 1, pad.touch or false; due.pad = 0 end
    for n = 1, #knocks do                                -- je Knopf ein Zaehler, damit kein Druck verloren geht
      if (pad.hit or 0) >> (n - 1) & 1 == 1 then knocks[n] = knocks[n] + 1; due.pad = 0 end
    end
    if pad.press or (pad.hit or 0) ~= 0 then mark = PARTY.DUEL.mark(game.time()) or PARTY.MOUSE.mark(game.time()) end
    if pad.card then due.pad = 0 end
    local lively = S.phase == "game" or S.phase == "cards" or S.phase == "rules" or S.phase == "veto"
    if every("pad", dt, lively and RATE.pad or RATE.padIdle) then
      send("I", string.format("%d|%d|%.2f|%.2f|%d|%s|%d|%d|%s|%s", MP.slot, pad.a and 1 or 0, pad.x, pad.y, presses, pad.card or "", (pad.touch or pressTouch) and 1 or 0, pad.k or 0, table.concat(knocks, ","), mark or ""))
    end
  end

  -- ===== Beide =====

  --- Im Rennen: das eigene Torspiel fuers Fernsehbild melden.
  function PARTY.sendGate(slot, gateNo, run, dt)
    if MP.role == "client" and every("gate", dt, RATE.gate) then send("G", string.format("%d|%d|%s", slot, gateNo, PARTY.packGame(run))) end
  end

  --- Je Bild. pad = eigene Eingabe, im Rennen nil.
  function PARTY.linkUpdate(dt, pad)
    local S, now = PARTY.S, game.time()
    if not S or MP.role == "none" or MP.role == "search" then return end
    if MP.role == "host" then syncGuests(S, now); hostSend(S, dt) return end
    if pad then clientSend(S, pad, dt); S.t = S.t + dt end
    if now - heardAt > LOST_HOST then leaveParty("Verbindung weg", "Der Gastgeber antwortet nicht") end
  end

  --- Neue Phase beim Gastgeber: sofort melden, nicht erst beim naechsten Takt.
  function PARTY.onPhase()
    due.field, due.state = 0, 0
    PARTY.S.since = game.time()
    if MP.role == "host" then send("F", packField(PARTY.S)); send("S", packState(PARTY.S)) end
  end

  --- Party zu Ende: alle gehen zurueck in den Raum und koennen gleich noch eine spielen.
  function PARTY.backToRoom()
    if MP.role ~= "host" then return false end
    for _ = 1, 3 do send("E") end
    leaveParty()
    MP.partyRoom = true
    return true
  end

  local ON = {}
  function ON.F(f) if MP.role == "client" then heardAt = game.time(); onField(f) end end
  function ON.S(f) if MP.role == "client" then heardAt = game.time(); onState(f) end end
  function ON.E() if MP.role == "client" and PARTY.on then leaveParty() end end
  function ON.X(f)
    local S = PARTY.S
    if MP.role ~= "client" or not S or S.phase ~= "game" or tonumber(f[4]) ~= S.gameSeed then return end
    if not S.run then
      local players = {}
      for s, g in ipairs(S.field) do players[s] = { drv = g.drv, skin = G.OUTFIT.skin(g.look) } end
      S.run = PARTY.startGame(S.game, { seed = S.gameSeed, players = players, joint = S.solo ~= 1, team = S.team, teams = S.teams })
      S.run.follow = true
    end
    PARTY.unpackGame(S.run, f[5])
  end
  function ON.I(f)
    local s = tonumber(f[4])
    if MP.role ~= "host" or not s or not MP.peers[s] then return end
    MP.peers[s].lastRx = game.time()
    local r = remote[s] or {}
    r.a, r.x, r.y, r.count, r.touch = f[5] == "1", tonumber(f[6]) or 0, tonumber(f[7]) or 0, tonumber(f[8]) or 0, f[10] == "1"
    if math.abs(r.x) > 0.5 then r.flickX = r.x end
    if math.abs(r.y) > 0.5 then r.flickY = r.y end
    r.at = game.time()
    r.card = tonumber(f[9]) or r.card
    r.k = tonumber(f[11]) or 0
    r.knocks = nums(f[12])
    r.mark = tonumber(f[13])
    r.known = r.known or r.knocks
    seen[s] = seen[s] or r.count
    remote[s] = r
  end
  function ON.G(f)
    local s, n = tonumber(f[4]), tonumber(f[5])
    if MP.role == "host" and PARTY.on and s and n and G.state == "race" then PARTY.GATE.remoteFrame(s, n, f[6]) end
  end
  function ON.K(f)
    if MP.role == "client" and PARTY.on then PARTY.setPotato(tonumber(f[4]) or 0, tonumber(f[5]) or 0) end
  end
  function ON.B(f)
    local slot = tonumber(f[4])
    if not PARTY.on or not slot or not G.racers[slot] or G.PHYS.ownsRacer(G.racers[slot]) then return end
    PARTY.POLICE.result(slot, tonumber(f[5]), tonumber(f[6]) or 0, f[7] == "1", f[8] == "1")
    if MP.role == "host" then send("B", table.concat(f, "|", 4, 8)) end
  end
  function ON.T(f)
    if MP.role == "client" and PARTY.on then PARTY.dropTreat(tonumber(f[4]) or 0, tonumber(f[5]) or 0, G.ROUTES.list[tonumber(f[6]) or 0]) end
  end

  local packetBase = G.FUN.onPacket
  function G.FUN.onPacket(cmd, f, msg)
    if cmd == "PP" then
      if ON[f[3]] then ON[f[3]](f) end
      return true
    elseif cmd == "PING" and MP.role == "host" and G.state == "party" then
      MP.advPing = true                                  -- auch zwischen den Rennen kann noch jemand einsteigen
      return true
    elseif cmd == "LEAVE" and PARTY.on and MP.role == "client" then
      leaveParty("Party beendet", "Der Gastgeber ist gegangen")
      return true
    end
    return packetBase(cmd, f, msg)
  end

  local pollBase = MP.pollNet
  function MP.pollNet(dt)
    pollBase(dt)
    if MP.advPing then MP.advPing = nil; MP.sendAdv() end
  end

  -- Im Rennen fahren die Partygaeste, nicht frisch ausgeloste Computergegner
  local gridBase = MP.buildHostGrid
  function MP.buildHostGrid(freshGp)
    if not PARTY.on then gridBase(freshGp) return end
    MP.gridCfg = {}
    for s, f in ipairs(PARTY.S.field) do MP.gridCfg[s] = { drv = f.drv, kart = f.kart, kcol = f.kcol, look = f.look, isHuman = f.human, name = f.name } end
  end

  -- ===== Eigenes Geraet nur als Lenkrad =====
  -- Jedes Geraet zeigt sein eigenes Bild, auch wenn der Raum am Fernseher haengt. Wer lieber nur auf den Fernseher
  -- schaut, stellt in der Pause auf "Nur Lenkrad" um: dann zeigt das Geraet nur Tasten und Platz.

  function PARTY.isWheel()
    if not (PARTY.on and MP.role == "client" and PARTY.S.tv) or G.fingerSeat() then return false end
    if PARTY.wheelPref == nil then PARTY.wheelPref = game.load_kv("party_pad", 0) == 1 end
    return PARTY.wheelPref
  end

  local itemsBase, execBase = MP.getPauseItems, MP.execPauseAction
  function MP.getPauseItems()
    local items = itemsBase()
    if PARTY.on and MP.role == "client" and PARTY.S.tv and (MP.overlayPage or "root") == "root" then
      table.insert(items, 2, { id = "party_wheel", kind = "cycle", label = "Dieses Gerät", value = PARTY.isWheel() and "Nur Lenkrad" or "Ganzes Bild" })
    end
    return items
  end
  function MP.execPauseAction(act, dir)
    if act ~= "party_wheel" then return execBase(act, dir) end
    PARTY.wheelPref = not PARTY.isWheel()
    game.save_kv("party_pad", PARTY.wheelPref and 1 or 0)
    sfx.play("click")
    return act
  end
end
