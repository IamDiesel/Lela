-- Lola-Kart 3D · Pfotenparty: Bedienung der Minispiele auf dem Touchscreen
--
-- Ueberall dieselbe Aufteilung: rechts ein grosser Knopf, der sagt, was er tut. Wo man eine Figur bewegt
-- (def.move = true), kommt links ein Joystick dazu. Er springt unter den Daumen und kommt mit, wenn der Daumen
-- weiter zieht; so reicht zum Umkehren immer ein kurzer Weg. Spiele ohne Joystick nehmen den ganzen Bildschirm
-- als Knopf, der gezeichnete zeigt dann nur, was der Druck bewirkt.
--
-- Spiele mit mehreren Knoepfen (def.buttons) bekommen rechts eine Raute wie auf einem Controller. Jeder Finger rechts
-- drueckt den naechsten Knopf, genau treffen muss man nicht. Mit def.tap(beruehrung) tippt man stattdessen direkt ins Bild,
-- die Funktion liefert die Bits (huetchen_view.lua).
--
--   TOUCH.read(def, beruehrungen)   liefert a, x, y und die gedrueckten Knoepfe als Bits
--   TOUCH.draw(def, st, i)          zeichnet Knopf und Joystick, wenn gerade per Touch gespielt wird
--   TOUCH.keys(def, st)             zeigt allen mit Controller oder Tastatur, welche Taste was tut
return function(G)
  local PARTY, KIT, MP = G.PARTY, G.KIT, G.MP
  local TOUCH = {}
  PARTY.TOUCH = TOUCH

  local REST = { x = 74, y = 250 }                      -- hier wartet der Joystick auf den Daumen
  local REACH, DEAD, KNOB = 32, 0.18, 17                -- Weg bis Vollausschlag, tote Zone, Groesse des Knaufs
  local BTN = { x = 572, y = 252, r = 46 }
  local RAUTE = { { x = 568, y = 286 }, { x = 524, y = 242 }, { x = 568, y = 198 }, { x = 612, y = 242 }, r = 26 }   -- unten, links, oben, rechts
  local SPLIT = 0.5                                     -- links davon Joystick, rechts davon Knopf

  local base, knob, pressed, bits = nil, { x = 0, y = 0 }, false, 0

  --- Neuer Ort des Daumens: Joystick dorthin holen, Ausschlag -1..1 berechnen.
  local function steer(t)
    base = base or { x = t.x, y = t.y }
    local dx, dy = t.x - base.x, t.y - base.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d > REACH then                                   -- der Sockel kommt mit
      base.x, base.y = t.x - dx / d * REACH, t.y - dy / d * REACH
      dx, dy, d = dx / d * REACH, dy / d * REACH, REACH
    end
    knob.x, knob.y = dx, dy
    if d < REACH * DEAD then return 0, 0 end
    return dx / REACH, dy / REACH
  end

  --- Bit des Knopfs, der dem Finger am naechsten liegt
  local function nearest(t, n)
    local best, bd = 1, math.huge
    for i = 1, n do
      local b = RAUTE[i]
      local d = (t.x - b.x) ^ 2 + (t.y - b.y) ^ 2
      if d < bd then best, bd = i, d end
    end
    return 1 << (best - 1)
  end

  function TOUCH.read(def, touches)
    local thumb, a, x, y = nil, false, 0, 0
    bits = 0
    for _, t in ipairs(touches) do
      if def.move and t.x < G.W * SPLIT then thumb = thumb or t
      else
        a = true
        if def.tap then bits = bits | def.tap(t)
        elseif def.buttons then bits = bits | nearest(t, def.keys or 4) end
      end
    end
    if thumb then x, y = steer(thumb) else base, knob.x, knob.y = nil, 0, 0 end
    pressed = a
    return a, x, y, bits
  end

  function TOUCH.release() base, knob.x, knob.y, pressed, bits = nil, 0, 0, false, 0 end

  local function disc(x, y, r, col, alpha) KIT.panel(x - r, y - r, 2 * r, 2 * r, r, col, alpha) end

  --- Spielt an diesem Geraet jemand mit dem Finger? Das muss nicht der erste Spieler sein.
  function TOUCH.shown() return G.fingerSeat() ~= nil or not MP.hideTouchButtons() end

  local function button(b, r0, label, h, on, faint)
    local r = on and r0 - 3 or r0
    disc(b.x, b.y, r + (faint and 2 or 3), KIT.WHITE, on and 255 or faint or 170)
    disc(b.x, b.y, r, on and KIT.PINK or KIT.INK, on and 255 or 175)
    while h > 6 and KIT.titleWidth(label, h) > r0 * 1.8 do h = h - 0.5 end
    KIT.title(b.x, b.y - h / 2, label, h, KIT.WHITE, KIT.INK, 0.5)
  end

  --- alone: st gehoert nur einem Spieler (Tor), sonst gilt dort der Platz des Touch-Spielers
  function TOUCH.draw(def, st, slot, alone)
    local quiet = def.quiet and def.quiet(st)               -- "end": nichts zu tun, "duel": nur der Knopf
    if not TOUCH.shown() or quiet == "end" then return end
    local p = G.fingerSeat()                              -- ein weiterer Spieler: Finger und Joystick kennt sein Spiel
    if p then p.game.PARTY.TOUCH.draw(def, st, alone and slot or p.game.MP.slot) return end
    if def.buttons then
      for i, label in ipairs(def.buttons(st, slot)) do button(RAUTE[i], RAUTE.r, label, 10, bits >> (i - 1) & 1 == 1, 130) end
    else button(BTN, BTN.r, def.action, 12, pressed) end
    if not def.move or quiet == "duel" then return end
    local b = base or REST
    disc(b.x, b.y, REACH + 12, KIT.WHITE, base and 130 or 90)
    disc(b.x, b.y, REACH + 9, KIT.INK, base and 175 or 130)
    disc(b.x + knob.x, b.y + knob.y, KNOB + 2, KIT.WHITE, 255)
    disc(b.x + knob.x, b.y + knob.y, KNOB, KIT.PINK, 255)
    if not base then KIT.title(REST.x, REST.y - REACH - 28, "Laufen", 10, KIT.WHITE, KIT.INK, 0.5) end
  end

  -- ===== Tasten fuer Controller und Tastatur =====

  local KEYS = { "Leer", "X", "C", "V", move = "Pfeile" }                  -- Tastatur: unten, links, oben, rechts
  local JOBS = { "jump", "hit1", "hit2", "guard" }
  --- Womit spielt Platz slot? Vier Beschriftungen aus dem Profil seines Controllers, sonst die Tastatur
  local function namesOf(slot)
    if not MP.hasPad then return KEYS end
    local out = { move = "Stick" }
    for i, job in ipairs(JOBS) do out[i] = G.PADS.keyFor(job, G.PADS.driverOf(slot) or 1) or "-" end
    return out
  end
  local CARD_H = 29

  --- Plaetze an diesem Geraet, die mit Tasten statt mit den Fingern spielen
  local function padSlots()
    local out = {}
    local p = G.fingerSeat()
    local finger = p and p.game.MP.slot or TOUCH.shown() and MP.localSlot()
    for _, s in ipairs(G.localSlots()) do if s ~= finger then out[#out + 1] = s end end
    table.sort(out)                                       -- wie die Felder oben im Bild
    return out
  end

  --- Taste als gelbes Schildchen mit Beschriftung daneben; ohne x nur messen. Liefert die Breite.
  local function key(x, y, name, label, h, maxW)
    local bw = math.max(h * 1.7, KIT.titleWidth(name, h) + h)
    local lh = h
    while maxW and lh > 4 and bw + 3 + KIT.textWidth(label, lh) > maxW do lh = lh - 0.5 end
    if x then
      KIT.panel(x, y, bw, h * 1.7, h * 0.85, KIT.YELLOW)
      KIT.title(x + bw / 2, y + h * 0.35, name, h, KIT.INK, nil, 0.5)
      KIT.text(x + bw + 3, y + h * 0.85 - lh / 2, label, lh, KIT.WHITE)
    end
    return bw + 3 + KIT.textWidth(label, lh)
  end

  --- Eine Zeile fuer Spiele mit einem Knopf: "A Flattern", bei Lauf-Spielen dazu der Stick. (x, y) = oben Mitte
  local function pill(def, slots, x, y, h)
    local names = namesOf(slots[1])
    for i = 2, #slots do                                  -- verschieden belegt: beide nennen
      local other = namesOf(slots[i])[1]
      if not names[1]:find(other, 1, true) then names[1] = names[1] .. " / " .. other end
    end
    local move, act = def.move and key(nil, 0, names.move, "Laufen", h) + h * 1.5 or 0, key(nil, 0, names[1], def.action, h)
    local w = move + act + h * 2
    KIT.panel(x - w / 2, y, w, h * 2.3, h * 1.15, KIT.INK, 200)
    x, y = x - w / 2 + h * 0.7, y + h * 0.3
    if def.move then key(x, y, names.move, "Laufen", h) end
    key(x + move, y, names[1], def.action, h)
  end

  --- Unten im gemeinsamen Spiel: was tut welche Taste? Mit vier Knoepfen bekommt jeder ein Feld in seiner Farbe,
  --- denn jede Figur hat eigene Angriffe. Wer am Touchscreen spielt, hat stattdessen seine Knoepfe.
  function TOUCH.keys(def, st)
    local slots = padSlots()
    local n = #slots
    if n == 0 or def.keysFor and st.t > def.keysFor then return end      -- am Anfang reicht, danach stoert es im Bild
    if not def.buttons then pill(def, slots, G.W / 2, G.H - 23, 8) return end
    local room = TOUCH.shown() and 366 or 624                -- zwischen Joystick und Raute oder ganze Breite
    local w = math.min(150, room / n - 4)
    local x = G.W / 2 - n * (w + 4) / 2 + 2
    for i, s in ipairs(slots) do
      local c, cx, y = KIT.SLOT[(s - 1) % #KIT.SLOT + 1], x + (i - 1) * (w + 4), G.H - CARD_H - 2
      KIT.panel(cx, y, w, CARD_H, 7, c.fill)
      KIT.panel(cx + 2, y + 2, w - 4, CARD_H - 4, 5, KIT.INK, 215)
      local names = namesOf(s)
      for b, label in ipairs(def.buttons(st, s)) do          -- Sprung und Block links, die Angriffe rechts
        local col, line = (b == 2 or b == 3) and 1 or 0, b > 2 and 1 or 0
        key(cx + 4 + col * (w - 4) / 2, y + 3.5 + line * 11.5, names[b], label, 6, (w - 10) / 2)
      end
    end
  end

  --- Dasselbe klein unter dem Minispiel am Tor, fuer das Fenster von Platz slot. (x, y) = oben Mitte
  function TOUCH.gateKeys(def, slot, x, y, h)
    for _, s in ipairs(padSlots()) do if s == slot then pill(def, { s }, x, y, h) end end
  end
end
