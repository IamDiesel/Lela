-- Lola-Kart 3D · Pfotenparty: Tore auf der Strecke
--
-- Jedes Kart haelt an jedem Tor einmal an und loest dasselbe Spiel mit demselben Startwert. Wer fertig ist, faehrt
-- mit einem Turbo weiter; nach PARTY.GATE_LIMIT Sekunden geht das Tor von allein auf. Mehr bringt das Tor nicht,
-- Punkte gibt es nur im Ziel.
return function(G)
  local PARTY = G.PARTY
  local GATE = { list = {}, busy = {}, remote = {} }     -- remote: Torspiele der Mitspieler, nur fuers Fernsehbild
  PARTY.GATE = GATE
  local GAMES = { "flatter", "dose", "kater", "mathe" }
  local TURBO = 1.4

  local findSpot = G.OBST.findSpot

  --- Welche Spiele kommen im naechsten Rennen? Steht mit dem Startwert schon vorher fest.
  function GATE.gamesFor(S)
    local out, shift = {}, PARTY.rng(S.gateSeed or 1)(0, #GAMES - 1)
    for n = 1, S.gates do out[n] = GAMES[(n + shift) % #GAMES + 1] end
    return out
  end

  --- Verteilt die Tore gleichmaessig ueber die ganze Renndistanz.
  function GATE.begin()
    GATE.list, GATE.busy, GATE.remote = {}, {}, {}
    local S = PARTY.S
    local rng = PARTY.rng(S.gateSeed or 1)                -- fehlt nur, bis der erste Stand des Gastgebers da ist
    local shift = rng(0, #GAMES - 1)
    for n = 1, S.gates do
      local at = n / (S.gates + 1) * G.TOTAL_LAPS
      local lap = math.floor(at)
      local seg = findSpot(math.floor((at - lap) * G.NUM_SEGS) + 1)
      if seg then GATE.list[n] = { lap = lap + 1, z = seg * G.SEG_LEN, game = GAMES[(n + shift) % #GAMES + 1], seed = rng(1, 1000000) } end
    end
    for _, r in ipairs(G.racers) do r.gateNo = 1 end
  end

  local function reached(r, g) return not r.strayZ and (r.lap > g.lap or (r.lap == g.lap and r.z >= g.z and r.z < g.z + G.TRACK_LEN * 0.5)) end

  local function enter(slot, r, g)
    local f = PARTY.S.field[slot]
    GATE.busy[slot] = { gate = g, x = -0.75 + (slot - 1) % 6 * 0.3, item = r.item, wait = 0.5,
      run = PARTY.startGame(g.game, { seed = g.seed, limit = PARTY.GATE_LIMIT, players = { { drv = r.drv, skin = r.skin, bot = not f.human and f.skill or nil } } }) }
    r.item = nil
    if r.isPlayer then sfx.play("hiss") end
  end

  local function leave(slot, r)
    r.item = GATE.busy[slot].item or r.item
    r.gateNo = r.gateNo + 1
    r.boostTimer = math.max(r.boostTimer, TURBO)
    GATE.busy[slot] = nil
    if r.isPlayer then sfx.play("boost"); G.showBubble("TOR OFFEN! TURBO!", 1.3, G.C.gold) end
  end

  --- Haelt ein Kart vor dem Tor fest, egal was Physik und Items gerade wollten.
  local function hold(r, b)
    r.z, r.speed, r.relYaw, r.steerVis = b.gate.z, 0, 0, 0
    r.x = r.x + (b.x - r.x) * 0.2
    r.spinTimer, r.boostTimer, r.blinkTimer = 0, 0, math.max(r.blinkTimer, 0.1)
    if r.isPlayer then G.hopZ, G.hopVz, G.gliderTimer = 0, 0, 0 end
  end

  --- Ein Mitspieler meldet den Stand an seinem Tor.
  function GATE.remoteFrame(slot, gateNo, str)
    local g, r = GATE.list[gateNo], G.racers[slot]
    if not g or not r or not r.isRemote then return end
    local b = GATE.remote[slot]
    if not b or b.gate ~= g then
      b = { gate = g, run = PARTY.startGame(g.game, { seed = g.seed, limit = PARTY.GATE_LIMIT, players = { { drv = r.drv, skin = r.skin } } }) }
      b.run.follow = true
      GATE.remote[slot] = b
    end
    b.at = game.time()
    PARTY.unpackGame(b.run, str)
    r.gateNo = gateNo + (b.run.st.done and 1 or 0)
  end

  --- Steht dieses Kart gerade an einem Tor?
  function GATE.isBusy(slot) return GATE.busy[slot] ~= nil or GATE.remote[slot] ~= nil end

  local function updateRemote(slot, r, dt)
    local b, g = GATE.remote[slot], GATE.list[r.gateNo or 1]
    if b then
      PARTY.updateGame(b.run, {}, dt)
      if game.time() - b.at > 0.6 then GATE.remote[slot] = nil end
    elseif g and reached(r, g) and (r.lap > g.lap or r.z > g.z + 200) then r.gateNo = r.gateNo + 1 end
  end

  --- Nach der Physik. pads wie in PARTY.advance.
  function GATE.update(pads, dt)
    for slot, r in ipairs(G.racers) do
      local b, g = GATE.busy[slot], GATE.list[r.gateNo or 1]
      if GATE.isBusy(slot) then PARTY.count(slot, "gateTime", dt) end
      if b then
        hold(r, b)
        b.wait = b.wait - dt
        if b.wait <= 0 then
          PARTY.updateGame(b.run, { pads[slot] }, dt)
          if r.isPlayer then PARTY.sendGate(slot, r.gateNo, b.run, dt) end
          if r.isPlayer then PARTY.playEvents(b.run) end
          if b.run.st.done then
            b.endT = (b.endT or 0) + dt
            if b.endT > 0.5 then leave(slot, r) end
          end
        end
      elseif not G.PHYS.ownsRacer(r) then updateRemote(slot, r, dt)
      elseif g and not r.finished and G.PHYS.ownsRacer(r) and reached(r, g) then
        enter(slot, r, g)
        hold(r, GATE.busy[slot])
      end
    end
  end

  local WARN_SEGS = 45                                   -- so weit vorher kuendigt sich das Tor an

  --- Naechstes Tor dieses Fahrers in dieser Runde und der Abstand in Segmenten.
  local function ahead(slot)
    local r = G.racers[slot]
    local g = r and GATE.list[r.gateNo or 1]
    if not g or r.lap ~= g.lap or r.finished or GATE.isBusy(slot) then return nil end
    local d = (g.z - r.z) / G.SEG_LEN
    return d > 0 and g or nil, d
  end

  --- Tore auf der Strecke; ein offenes verschwindet aus dem Bild seines Fahrers. Davor Pfoten auf der Fahrbahn.
  function GATE.world(py, slot)
    local me = G.racers[slot]
    for n, g in ipairs(GATE.list) do
      if me and n >= (me.gateNo or 1) and math.abs(me.lap - g.lap) < 1 then
        PARTY.sprite3D(G.sprGate, g.z + 60, 0, nil, 0, 9, py)
        local hop = math.abs(math.sin(game.time() * 4))
        PARTY.sprite3D(G.sprGatePin, g.z + 40, 0, nil, 9.4 + hop * 1.2, 4.2, py)
        for k = 1, 5 do                                  -- laufende Kette zum Tor hin
          local lit = math.floor(game.time() * 8) % 5 == 5 - k
          for _, x in ipairs({ -0.8, 0.8 }) do PARTY.sprite3D(G.sprGatePin, g.z - k * 5 * G.SEG_LEN, x, nil, 0.3, lit and 2.6 or 1.7, py) end
        end
      end
    end
  end

  --- Symbol auf der Karte fuer jedes Tor, das dieses Geraet noch vor sich hat. place(punkt, segment) -> x, y
  function GATE.onMap(place, size)
    if not G.sprGatePin then return end
    local open = 99
    for _, s in ipairs(G.localSlots()) do if G.racers[s] then open = math.min(open, G.racers[s].gateNo or 1) end end
    if G.inSplitFrame then for s, r in ipairs(G.racers) do if r.isRemote then open = math.min(open, r.gateNo or 1) end end end
    local pop = size * (1 + 0.12 * math.sin(game.time() * 6))
    for n, g in ipairs(GATE.list) do
      local seg = math.floor(g.z / G.SEG_LEN) + 1
      if n >= open and G.mapPts[seg] then
        local x, y = place(G.mapPts[seg], seg)
        gfx.sprite_smooth(G.sprGatePin, x - pop / 2, y - pop + 2, false, pop / 64)
      end
    end
  end

  --- Kuendigt sich gerade ein Tor an? Dann schweigen die anderen Hinweise.
  function GATE.isNear(slot)
    local g, d = ahead(slot)
    return g ~= nil and d <= WARN_SEGS
  end

  --- Ansage unter dem Kart: wie weit es noch bis zum Tor ist
  function GATE.notice(slot)
    local g, d = ahead(slot)
    if not g or d > WARN_SEGS then return end
    local close = d < WARN_SEGS / 2 and math.floor(game.time() * 8) % 2 == 0
    return { txt = "Minispiel-Tor!  " .. math.max(1, math.floor(d * 2)) .. " m", col = close and G.KIT.YELLOW or G.KIT.PINK, lit = close }
  end

  --- Torspiel von Platz slot, wie es gezeichnet wird. Sitzt er an diesem Geraet (core/duo.lua), zaehlt sein eigenes Spiel direkt:
  --- Die Meldungen in GATE.remote kommen nur 15-mal je Sekunde, da hinkt das Bild seinem Druck hinterher.
  local function shownAt(slot)
    local seat = G.seatGame and G.seatGame(slot)
    if seat then return seat.PARTY.GATE.busy[slot] end
    return GATE.busy[slot] or GATE.remote[slot]
  end

  --- Minispiel ueber das Fenster (x, y, w, h) des Fahrers legen.
  --- Fenster des Torspiels im Bild x, y, w, h eines Spielers: Platz, Groesse und ob es ein kleines Bild ist
  local function window(x, y, w, h)
    local small = w < 400 or h < 280                     -- bei drei Spielern ist das untere Bild breit, aber niedrig
    local bw = small and w * 0.86 or 460
    local bh = small and h * 0.66 or 250
    return x + (w - bw) / 2, y + (h - bh) / 2 + (small and 6 or 10), bw, bh, small
  end

  --- Vor dem Rennbild dieses Spielers: Was gleich hinter dem Fenster liegt, muss die Engine nicht zeichnen.
  --- Ein schmaler Rand bleibt, damit Schatten und Spiegelungen bis an das Fenster stimmen.
  function GATE.cover(slot, w, h)
    if not r3d.cover or not shownAt(slot) then return end
    local bx, by, bw, bh = window(0, 0, w, h)
    local m = bh * 0.04
    r3d.cover((bx + m) / w, (by + m) / h, (bx + bw - m) / w, (by + bh - m) / h)
  end

  function GATE.draw(slot, x, y, w, h)
    local b = shownAt(slot)
    if not b then return end
    local def = PARTY.GAME[b.run.def.id]                 -- nicht b.run.def: Das eines Sitzes zeichnet ins Leere
    local KIT, c = G.KIT, G.KIT.SLOT[(slot - 1) % #G.KIT.SLOT + 1]
    local bx, by, bw, bh, small = window(x, y, w, h)
    KIT.panel(bx - 4, by - (small and 15 or 26), bw + 8, bh + (small and 19 or 30), 8, c.fill)
    KIT.title(x + w / 2, by - (small and 11 or 19), def.name, small and 7 or 12, KIT.WHITE, c.dark, 0.5)
    def.draw(b.run.st, PARTY.pen({ x = bx, y = by, w = bw, h = bh }), 1)
    KIT.title(bx + bw - (small and 5 or 8), by - (small and 11 or 18), tostring(math.max(0, math.ceil(PARTY.GATE_LIMIT - b.run.t))), small and 7 or 11, KIT.WHITE, c.dark, 1)
    if b.run.t < (small and 5 or 4) and not b.run.st.done then      -- was ist zu tun?
      local size = small and 6.5 or 10
      while size > 4 and KIT.titleWidth(def.hint, size) > bw - 14 do size = size - 0.5 end
      KIT.panel(bx + 3, by + bh - size * 2.1, bw - 6, size * 2, size, KIT.INK, 190)
      KIT.title(x + w / 2, by + bh - size * 1.6, def.hint, size, KIT.YELLOW, nil, 0.5)
    end
    if not small and (G.soloView == slot or GATE.busy[slot]) then PARTY.TOUCH.draw(def, b.run.st, 1, true) end
    if not PARTY.notice(slot) then PARTY.TOUCH.gateKeys(def, slot, x + w / 2, by + bh + (small and 5 or 6), small and 6 or 8) end
  end
end
