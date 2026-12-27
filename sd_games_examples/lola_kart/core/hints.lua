-- Lola-Kart 3D · Hinweise eines Fahrers fuers geteilte Bild
--
-- Auf dem eigenen Schirm zeichnet render/race_hud.lua Wegweiser ("Pommesbude: Nur mit Item"), Sprechblase, letzte Runde
-- und Wollwarnung. Am Fernseher braucht jedes Fenster die Hinweise SEINES Fahrers. Nur dessen Geraet kennt sie; es
-- schickt sie dem Gastgeber als Text (LKM|HINT), weitere Controller am selben Geraet lesen sie direkt aus.
return function(G)
  local MP = G.MP
  local HINTS = {}
  G.HINTS = HINTS
  local EVERY = 0.15
  local wait, last = 0, ""

  local function plain(s) return (G.KIT.de(s or ""):gsub("[|\r\n]", " ")) end

  --- Was der Fahrer an diesem Geraet gerade lesen soll.
  function HINTS.own()
    local now, h, pl = game.time(), {}, MP.localPlayer()
    if not pl or G.state ~= "race" or pl.finished then return h end
    local txt, col, urgent, side, paws = G.ROUTES.guide(pl)
    if txt then h.guide, h.guideCol, h.urgent, h.side = plain(txt), col or 0, urgent and true or false, (paws or urgent) and side or 0 end
    if now < (G.bubbleUntil or 0) and (G.bubbleTxt or "") ~= "" then h.bubble, h.bubbleCol = plain(G.bubbleTxt), G.bubbleCol or 0 end
    h.final = (G.finalLapBannerTimer or 0) > 0
    h.homing = G.homingWarnActive and true or false
    return h
  end

  --- Hinweise fuer das Fenster von Platz slot.
  function HINTS.of(slot)
    if slot == MP.localSlot() then return HINTS.own() end
    local seat = G.seatGame and G.seatGame(slot)
    if seat then return seat.HINTS.own() end
    local r = G.racers[slot]
    return r and r.hints and game.time() - r.hints.at < 1.5 and r.hints or {}
  end

  --- Mitspieler: dem Gastgeber melden, sobald sich etwas aendert, und ab und zu zur Sicherheit.
  function HINTS.send(dt)
    wait = wait - dt
    if MP.role ~= "client" or wait > 0 then return end
    local h = HINTS.own()
    local body = string.format("%s|%d|%d|%d|%s|%d|%d|%d", h.guide or "", h.guideCol or 0, h.urgent and 1 or 0, h.side or 0,
      h.bubble or "", h.bubbleCol or 0, h.final and 1 or 0, h.homing and 1 or 0)
    if body == last and wait > -0.8 then return end
    last, wait = body, EVERY
    MP.sendToHostOrAll("LKM|HINT|" .. MP.slot .. "|" .. body)
  end

  function HINTS.receive(f)
    local r = G.racers[tonumber(f[3]) or 0]
    if not r or not r.isRemote then return end
    local function text(s) return s ~= "" and s or nil end
    r.hints = { at = game.time(), guide = text(f[4]), guideCol = tonumber(f[5]) or 0, urgent = f[6] == "1", side = tonumber(f[7]) or 0,
      bubble = text(f[8]), bubbleCol = tonumber(f[9]) or 0, final = f[10] == "1", homing = f[11] == "1" }
  end
end
