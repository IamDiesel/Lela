-- Lola-Kart 3D · Namen eintippen: Tastatur auf dem Bildschirm, mit Finger, Steuerkreuz oder Joystick
--
--   NAMEPAD.new({ text, done }, area)        Tastatur im Rechteck area, z. B. im Bereich eines Spielers (render/lobby_seats.lua)
--     .input(links, rechts, hoch, runter, A, B)  .touch(x, y)  .draw()  .drawName(cx, y, groesse)  .closed = fertig oder abgebrochen
--   NAMEPAD.open({ title, text, done })      dieselbe Tastatur ueber den ganzen Bildschirm; update und draw, solange NAMEPAD.on gilt
-- done(text) bekommt den fertigen Namen, abgebrochen wird ohne Aufruf.
return function(G)
  local KIT, NAMES, MP = G.KIT, G.NAMES, G.MP
  local PAD = { on = false }
  G.NAMEPAD = PAD

  local ROWS = {}
  for i, s in ipairs({ "1234567890", "QWERTZUIOPÜ", "ASDFGHJKLÖÄ", "YXCVBNMß-" }) do ROWS[i] = NAMES.chars(s) end
  ROWS[5] = { "Leer", "Löschen", "Fertig" }
  local LAST, WIDEST = #ROWS, 11

  function PAD.new(o, area)
    local K = { closed = false }
    local row, col, chars = 2, 1, NAMES.chars(o.text or "")
    local big = area.w > 400
    local gap = big and 4 or 2
    local keyH = (area.h - gap * (LAST - 1)) / LAST

    local function keyRect(r, c)
      local n = #ROWS[r]
      local w = (area.w - gap * ((r == LAST and n or WIDEST) - 1)) / (r == LAST and n or WIDEST)
      return { x = area.x + (area.w - n * (w + gap) + gap) / 2 + (c - 1) * (w + gap), y = area.y + (r - 1) * (keyH + gap), w = w, h = keyH }
    end

    local function close(keep)
      K.closed = true
      sfx.play("click")
      if keep then o.done(NAMES.clean(K.text())) end
    end

    local function press(r, c)
      row, col = r, c
      if r < LAST or c == 1 then
        local key = r < LAST and ROWS[r][c] or " "
        if #chars < NAMES.MAX and not (key == " " and #chars == 0) then chars[#chars + 1] = key end
      elseif c == 2 then chars[#chars] = nil
      else close(true) return end
      sfx.play("click")
    end

    --- Beim Zeilenwechsel dorthin, wo die naechste Taste wirklich darueber oder darunter liegt.
    local function goRow(to)
      local from = keyRect(row, col)
      local mid, best = from.x + from.w / 2, nil
      row = (to - 1) % LAST + 1
      for c = 1, #ROWS[row] do
        local k = keyRect(row, c)
        local d = math.abs(k.x + k.w / 2 - mid)
        if not best or d < best then best, col = d, c end
      end
    end

    function K.text() return NAMES.pretty(table.concat(chars)) end

    function K.touch(x, y)
      for r in ipairs(ROWS) do
        for c in ipairs(ROWS[r]) do if KIT.inside(keyRect(r, c), x, y) then press(r, c) return end end
      end
    end

    function K.input(l, r, u, d, ok, back)
      if u then goRow(row - 1) elseif d then goRow(row + 1)
      elseif l or r then col = (col - 1 + (r and 1 or -1)) % #ROWS[row] + 1 end
      if l or r or u or d then sfx.play("click") end
      if ok then press(row, col)
      elseif back then if #chars > 0 then chars[#chars] = nil; sfx.play("click") else close(false) end end
    end

    --- Eingabezeile mit blinkendem Strich, Mitte bei cx
    function K.drawName(cx, y, size)
      local name = K.text()
      local w = KIT.titleWidth(name, size)
      KIT.title(cx - w / 2, y, name, size, KIT.WHITE)
      if math.floor(game.time() * 2.5) % 2 == 0 and #chars < NAMES.MAX then KIT.panel(cx + 2 + w / 2, y - size * 0.1, size * 0.15, size * 1.2, 1, KIT.YELLOW) end
    end

    function K.draw()
      for r, keys in ipairs(ROWS) do
        for c, key in ipairs(keys) do
          local k, foc, main = keyRect(r, c), r == row and c == col, r == LAST and c == 3
          local face, edge = foc and KIT.YELLOW or main and KIT.GREEN or KIT.CARD, foc and KIT.AMBER_DK or main and KIT.GREEN_DK or KIT.INK
          if big then KIT.button(k, key, r == LAST and 12 or 15, face, edge, foc and KIT.INK or KIT.WHITE, foc)
          else
            local size = r == LAST and 6.5 or 8
            KIT.panel(k.x, k.y, k.w, k.h, 3, face)
            KIT.title(k.x + k.w / 2, k.y + (k.h - size) / 2, key, size, foc and KIT.INK or KIT.WHITE, nil, 0.5)
          end
        end
      end
    end

    return K
  end

  -- ===== Ueber den ganzen Bildschirm =====

  local FULL = { x = 25, y = 112, w = 590, h = 186 }
  local pad, title, down

  function PAD.open(o)
    pad, title, down = PAD.new(o, FULL), o.title or "Wie heißt du?", true
    PAD.on = true
    MP.resetMenuNav(0.15)
    sfx.play("click")
  end

  function PAD.update(dt, touches, conf, back)
    if #touches > 0 then
      if not down then down = true; pad.touch(touches[1].x, touches[1].y) end
    else
      down = false
      local l, r, u, d = MP.pollMenuNav(dt)
      pad.input(l, r, u, d, conf, back)
    end
    if pad.closed then PAD.on = false; G.menuTouchDown = true end
  end

  function PAD.draw()
    KIT.backdrop("ui_lobby", 170)
    KIT.title(320, 12, title, 17, KIT.YELLOW, KIT.INK, 0.5)
    KIT.panel(120, 44, 400, 48, 12, KIT.WHITE)
    KIT.panel(123, 47, 394, 42, 10, KIT.PANEL)
    pad.drawName(320, 58, 20)
    pad.draw()
    KIT.text(320, 314, G.IN.hint("Steuerkreuz und A   ·   B löscht", "Pfeile und Enter   ·   Rücktaste löscht", "Antippen"), 7.5, KIT.WHITE, 0.5)
  end
end
