-- Lola-Kart 3D · Spieler entfernen
--
-- Der Gastgeber entfernt jemanden bei der Figurenwahl (render/flow_figure.lua) oder zwischen den Spielen einer Party ueber
-- die Optionen. Dort uebernimmt der Computer mit Figur und Punkten.
--
-- Ein anderes Geraet bekommt "KICK|nummer", bis es mit "KICKED|nummer|bleibt" antwortet oder zwei Sekunden um sind.
-- Spielen dort noch andere mit, rueckt einer von ihnen nach und das Geraet bleibt im Raum (bleibt = 1). Wie beim
-- freiwilligen Aussteigen meldet es das mit "MOVE|n": Der erste Spieler ist weg, sein weiterer Spieler n ist jetzt der erste.
--
--   KICK.remove(platz)       Gastgeber: diesen Menschen entfernen
--   KICK.others()            Gastgeber: wen er entfernen kann, { slot, name, peer }
--   KICK.items()             Zeilen der Optionenseite, KICK.press(id) = Zeile gedrueckt
--   KICK.locked()            true = dieses Geraet wurde gerade entfernt und wartet kurz
return function(G)
  local MP = G.MP
  local KICK = { LOCK = 5.0 }                          -- so lange darf ein entfernter Spieler nicht wieder beitreten
  G.KICK = KICK
  local RETRY, GIVE_UP, ASK = 0.2, 2.0, 4.0
  local open = {}                                      -- Gastgeber: [Nummer] = noch nicht bestaetigt
  local count = math.random(1, 10000)
  local lastNo, answer, lockTill = nil, {}, 0          -- Mitspieler: zuletzt erhalten, was wir geantwortet haben
  local asked, askTill = nil, 0

  function KICK.others()
    local out = {}
    for s = 2, 6 do
      local p = MP.role == "host" and MP.peers[s]
      if p then out[#out + 1] = { slot = s, name = MP.guestName(p.name, s), peer = p } end
    end
    return out
  end

  local function slotOf(ip) for s = 2, 6 do if MP.peers[s] and MP.peers[s].ip == ip then return s end end end

  --- Platz s ist frei. Im Raum ruecken die anderen auf, in der Party springt der Computer ein (party/link.lua).
  local function free(s)
    if s then MP.peers[s] = nil end
    if G.state == "mp_lobby" then MP.sendLobbyState() end
  end

  function KICK.remove(slot)
    local p = MP.role == "host" and MP.peers[slot]
    if not p then return end
    MP.notice(MP.guestName(p.name, slot) .. " ist raus", G.PARTY.on and "Der Computer übernimmt" or "")
    sfx.play("click")
    if G.dropSeat(p.ip) then free(slotOf(p.ip)) return end      -- weiterer Controller an diesem Geraet
    count = count + 1
    open[count] = { ip = p.ip, port = p.port, sendAt = 0, till = game.time() + GIVE_UP }
  end

  --- Einmal je Bild
  function KICK.update()
    local now = game.time()
    for no, k in pairs(open) do
      if MP.role ~= "host" then open[no] = nil
      elseif now >= k.till then open[no] = nil; free(slotOf(k.ip))      -- antwortet nicht mehr: trotzdem weg
      elseif now >= k.sendAt then
        k.sendAt = now + RETRY
        net.send(k.ip, k.port, "LKM|KICK|" .. no)
      end
    end
  end

  function KICK.locked() return game.time() < lockTill end

  local function reply(ip) for _, msg in ipairs(answer) do net.send(ip, MP.PORT, msg) end end

  --- Paket von rip; true = erledigt
  function KICK.onPacket(cmd, f, rip)
    if cmd == "KICK" then
      local no = tonumber(f[3])
      if no ~= lastNo then
        if MP.role ~= "client" then return true end
        lastNo = no
        local moved = G.moveUp()                       -- schickt selbst MOVE
        answer = { "LKM|KICKED|" .. no .. "|" .. (moved and 1 or 0) }
        if moved then table.insert(answer, 1, moved) end
        reply(rip)
        if moved then return true end
        lockTill = game.time() + KICK.LOCK
        if G.isSeat then G.isSeat.kicked = true        -- core/duo.lua raeumt auf
        elseif G.PARTY.on then G.PARTY.leave("Du bist raus", "Der Gastgeber hat dich entfernt")
        else MP.leaveRoom(); MP.notice("Du bist raus", "Der Gastgeber hat dich entfernt") end
      elseif MP.netOpen then reply(rip) end
      return true
    elseif cmd == "KICKED" then
      local no = tonumber(f[3])
      if MP.role == "host" and open[no] then
        open[no] = nil
        free(f[4] ~= "1" and slotOf(rip) or nil)
      end
      return true
    elseif cmd == "MOVE" then
      local from, to = slotOf(rip), slotOf(rip .. "#" .. (f[3] or ""))
      if MP.role == "host" and to then                 -- kommt das Paket doppelt, gibt es to nicht mehr
        MP.peers[to].ip, MP.peers[to].lastRx = rip, game.time()
        G.PARTY.forgetPad(to)
        free(from)
      end
      return true
    end
    return false
  end

  -- ===== Seite in den Optionen, nur zwischen den Spielen einer Party =====

  function KICK.offered()
    local S = G.PARTY.S
    return MP.role == "host" and G.state == "party" and S ~= nil and S.phase ~= "game" and #KICK.others() > 0
  end

  function KICK.items()
    local out = {}
    for _, o in ipairs(KICK.others()) do
      local sure = asked == o.peer and game.time() < askTill
      out[#out + 1] = { id = "kick" .. o.slot, kind = sure and "danger" or "sub", label = sure and o.name .. ": wirklich entfernen?" or o.name }
    end
    out[#out + 1] = { id = "back", kind = "back", label = "Zurück" }
    return out
  end

  --- true = es war eine Zeile dieser Seite
  function KICK.press(id)
    local slot = tonumber(id:match("^kick(%d)$") or "")
    if not slot then return false end
    local p = MP.peers[slot]
    if not p or not KICK.offered() then return true end
    if asked == p and game.time() < askTill then asked = nil; KICK.remove(slot)
    else asked, askTill = p, game.time() + ASK; sfx.play("click") end
    return true
  end
end
