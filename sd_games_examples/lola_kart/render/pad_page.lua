-- Lola-Kart 3D · Optionen > Steuerung > Controller: benennen, Beschriftung einlernen, Tasten belegen
--
--   PADPAGE.open()     Liste aller Controller, die dieses Geraet kennt
--   PADPAGE.open(id)   gleich zu den Tasten eines Controllers, Zurueck schliesst dann ganz
-- Auf der Seite der Tasten stehen zwei Bloecke, Rennen und Minispiele, mit zwei Feldern je Aufgabe. A belegt ein Feld neu, Y leert
-- es. Keine Taste wird vergeben, die niemand gedrueckt hat; gehoert sie schon einer anderen Aufgabe, fragt die Seite nach.
-- Jeder angeschlossene Controller darf die Seite bedienen, nicht nur der von Fahrer 1.
-- Liegt wie die Namenstastatur ueber dem ganzen Bild (NAMEPAD.show). Was gemerkt wird, steht in core/pads.lua.
return function(G)
  local KIT, MP, PADS, NAMEPAD = G.KIT, G.MP, G.PADS, G.NAMEPAD
  local PAGE = { anyPad = true }
  G.PADPAGE = PAGE
  local WAIT = 6.0                                       -- s, so lange wartet eine Abfrage auf eine Taste
  local LETTERS = { "A", "B", "X", "Y" }

  local view, id, direct, focus                          -- "list", "keys" oder "learn"; welcher Controller; wohin Zurueck fuehrt
  local lead                                             -- Kennung des Controllers, der die Seite gerade bedient
  local ask                                              -- laufende Abfrage: { cell = Feld }, dazu move = { Taste, andere Aufgabe }, oder { step = 1..4, got = {} }
  local note, noteAt, lit = nil, 0, {}                   -- kurze Meldung; wann welcher Controller zuletzt gedrueckt wurde

  local function say(text) note, noteAt = text, game.time() end
  local function find(want) for _, p in ipairs(PADS.known()) do if p.id == want then return p end end end

  -- ===== Aufbau: liefert je Ansicht die Felder { x, y, w, h, id }; bei Tastenfeldern ist id { block, Aufgabe, Feld } =====

  local X, W = 92, 456
  local PX = 18                                          -- Seite der Tasten: fast die ganze Breite
  local COL = { race = PX, mini = 326 }                  -- linker Rand der beiden Bloecke
  local COL_W, KEY_W, ROW_Y, ROW_H, ROW_STEP = 296, 52, 122, 23, 26
  local ASK_YES, ASK_NO = { id = "yes", x = 110, y = 176, w = 200, h = 34 }, { id = "no", x = 330, y = 176, w = 200, h = 34 }

  local function rowRect(block, i) return { x = COL[block], y = ROW_Y + (i - 1) * ROW_STEP, w = COL_W, h = ROW_H } end
  --- Das kleine Kreuz am belegten Feld, nur fuer den Finger
  local function crossRect(r) return { x = r.x + r.w - 15, y = r.y - 2, w = 19, h = r.h + 4 } end

  local function fields(all)
    local out = {}
    local function add(name, x, y, w, h) out[#out + 1] = { id = name, x = x, y = y, w = w, h = h } end
    if ask and ask.move and not all then return { ASK_YES, ASK_NO } end
    if view == "list" then
      local list = PADS.known()
      local step = math.min(56, 178 / math.max(1, #list))
      for i, p in ipairs(list) do add(p.id, X, 64 + (i - 1) * step, W, step - 6) end
      add("back", X, 248, W, 30)
    elseif view == "keys" then
      add("name", PX, 62, 296, 27)
      add("learn", 326, 62, 296, 27)
      for _, block in ipairs({ "race", "mini" }) do
        for i = 1, #PADS.JOBS[block] do
          local r = rowRect(block, i)
          for f = 1, 2 do add({ block = block, job = i, f = f }, r.x + r.w - (3 - f) * (KEY_W + 5), r.y + 2.5, KEY_W, r.h - 5) end
        end
      end
      add("factory", PX, 256, 296, 26)
      add("back", 326, 256, 296, 26)
    else add("cancel", 209, 252, 222, 28) end
    return out
  end

  --- Naechstes Feld in Richtung (dx, dy): das naechste in dieser Richtung, seitlicher Versatz zaehlt mehr
  local function neighbour(list, at, dx, dy)
    local a, best, score = list[at], at, math.huge
    local ax, ay = a.x + a.w / 2, a.y + a.h / 2
    for i, b in ipairs(list) do
      local ox, oy = b.x + b.w / 2 - ax, b.y + b.h / 2 - ay
      local ahead, side = ox * dx + oy * dy, math.abs(ox * dy) + math.abs(oy * dx)
      if dy ~= 0 then side = math.max(0, side - math.max(a.w, b.w) / 2) end       -- breite Knoepfe liegen ueber mehreren Feldern
      if ahead > 4 and ahead + side * 4 < score then best, score = i, ahead + side * 4 end
    end
    return best
  end

  -- ===== Ablauf =====

  local function go(to, f)
    view, focus, ask = to, f or 1, nil
    PADS.learn()
    MP.resetMenuNav(0.12)
  end

  --- Beschriftung fertig: gilt nur, wenn alle vier gedrueckt wurden. Welche Tasten dabei auf A, B, X, Y liegen, ist frei;
  --- die uebrigen Tasten behalten ihre Beschriftung.
  local function finishLabels(got)
    local map, used = {}, {}
    for i = 0, 3 do map[i], used[got[i]] = got[i], true end
    local old = PADS.profile(id).label
    for i = 4, 7 do map[i] = tonumber(old:sub(i + 1, i + 1)) end
    for i = 4, 7 do if used[map[i]] then say("Bitte nur A, B, X und Y drücken, nichts geändert"); go("keys", 2) return end end
    PADS.setLabel(id, table.concat(map, "", 0, 7))
    say("Beschriftung gemerkt")
    sfx.play("victory")
    go("keys", 2)
  end

  local listen
  local function nextLabel()
    ask.step = ask.step + 1
    if ask.step <= 4 then listen() return end
    finishLabels(ask.got)
  end

  --- Taste k (Nummer der Beschriftung) in das gefragte Feld legen; move = die Rueckfrage wurde bejaht
  local function putKey(k, move)
    local c = ask.cell
    local what, other = PADS.put(id, c.block, c.job, c.f, k, move)
    local key = PADS.KEYS[k + 1]
    if what == "taken" then
      ask.move, ask.back, focus = { k, other }, focus, 1
      MP.resetMenuNav(0.12)
      sfx.play("click")
      return
    end
    if ask.back then focus = ask.back end
    ask = nil
    if what == "ok" then say(key .. " gemerkt")
    elseif what == "same" then say(key .. " liegt hier schon")
    else say(other.name .. " braucht mindestens eine Taste") end
    sfx.play(what == "ok" and "click" or "spin")
  end

  local function clearKey(c)
    local what = PADS.clear(id, c.block, c.job, c.f)
    if what == "ok" then say("Feld geleert"); sfx.play("click")
    elseif what == "last" then say(PADS.JOBS[c.block][c.job].name .. " braucht mindestens eine Taste"); sfx.play("spin") end
  end

  --- Abfrage eines Felds beenden, ohne etwas zu aendern
  local function dropAsk()
    if ask and ask.back then focus = ask.back end
    ask = nil
    PADS.learn()
  end

  function listen()
    ask.at = game.time()
    PADS.learn(id, function(raw)
      if ask.cell then putKey(PADS.profile(id).label:find(tostring(raw), 1, true) - 1) return end
      for _, n in pairs(ask.got) do
        if n == raw then say("Diese Taste war schon dran"); listen() return end
      end
      ask.got[ask.step - 1] = raw
      sfx.play("click")
      nextLabel()
    end)
  end

  local function close()
    PADS.learn()
    ask = nil
    NAMEPAD.close()
    sfx.play("click")
  end

  local function back()
    if view == "learn" then sfx.play("click"); go("keys", 2)
    elseif view == "keys" and not direct then
      sfx.play("click")
      local at = 1
      for i, p in ipairs(PADS.known()) do if p.id == id then at = i end end
      go("list", at)
    else close() end
  end

  local function press(what)
    if what == "back" or what == "cancel" then back() return end
    if what == "yes" then putKey(ask.move[1], true) return end
    sfx.play("click")
    if what == "no" then dropAsk(); say("Nichts geändert") return end
    if view == "list" then id = what; go("keys") return end
    if what == "name" then
      local p = find(id)
      NAMEPAD.open({ title = "Wie heißt dieser Controller?", text = p and p.own or "", done = function(text) PADS.setName(id, text) end, after = PAGE.resume, anyPad = true })
    elseif what == "factory" then
      PADS.reset(id)
      say("Tasten wie ab Werk")
    elseif not (find(id) or {}).connected then say("Dafür den Controller erst verbinden")
    elseif what == "learn" then
      view, focus, ask = "learn", 1, { step = 0, got = {} }
      nextLabel()
    else ask = { cell = what }; listen() end
  end

  --- Nimmt ein anderer Controller die Liste in die Hand, springt die Auswahl zuerst auf ihn selbst. true = Druck verbraucht
  local function takeOver()
    for _, e in ipairs(PADS.edges()) do
      if e.id ~= lead then
        lead = e.id
        if view == "list" then
          for i, p in ipairs(PADS.known()) do if p.id == e.id and i ~= focus then focus = i; sfx.play("click") return true end end
        end
      end
    end
    return false
  end

  local touching = true
  function PAGE.update(dt, touches, conf, backEdge)
    local now, list = game.time(), fields()
    for _, p in ipairs(PADS.known()) do if p.pressed then lit[p.id] = now end end
    if ask then
      if not (find(id) or {}).connected then say("Controller ist weg"); go("keys", 2)
      elseif not ask.move and now - ask.at > WAIT then
        say("Keine Taste gedrückt, nichts geändert")
        if ask.cell then dropAsk() else go("keys", 2) end
      end
    end
    if #touches > 0 then
      if touching then return end
      touching = true
      for i, r in ipairs(list) do
        if KIT.inside(r, touches[1].x, touches[1].y) then
          if ask and ask.cell and not ask.move then dropAsk() end
          focus = i
          local c = type(r.id) == "table" and r.id
          if c and PADS.keyOf(id, c.block, c.job, c.f) and KIT.inside(crossRect(r), touches[1].x, touches[1].y) then clearKey(c)
          else press(r.id) end
          return
        end
      end
      return
    end
    touching = false
    local l, r, u, d = NAMEPAD.nav(dt)
    local more = false
    for _, e in ipairs(PADS.edges()) do more = more or e.more end
    if ask and not ask.move then                         -- der gefragte Controller antwortet; ein anderer darf abbrechen
      if backEdge then if ask.cell then dropAsk() else back() end end
      return
    end
    focus = math.min(focus, #list)
    if takeOver() then return end
    if view == "keys" or ask then
      if l or r then focus = neighbour(list, focus, l and -1 or 1, 0) elseif u or d then focus = neighbour(list, focus, 0, u and -1 or 1) end
    elseif u then focus = (focus - 2) % #list + 1 elseif d then focus = focus % #list + 1
    else l, r = false, false end
    if l or r or u or d then sfx.play("click") end
    local cell = not ask and list[focus].id
    if more and type(cell) == "table" then clearKey(cell) return end
    if conf then press(list[focus].id) elseif backEdge then if ask then press("no") else back() end end
  end

  -- ===== Bild =====

  local function icon(x, y, on)
    local c = on and KIT.WHITE or KIT.SOFT
    KIT.panel(x, y, 40, 20, 9, c); KIT.panel(x, y + 6, 13, 20, 6, c); KIT.panel(x + 27, y + 6, 13, 20, 6, c)
    KIT.panel(x + 6, y + 5, 8, 8, 4, KIT.INK)
    for _, p in ipairs({ { 30, 3 }, { 30, 11 }, { 26, 7 }, { 34, 7 } }) do KIT.panel(x + p[1], y + p[2], 4, 4, 2, KIT.INK) end
  end

  local function colorOf(p) return p.connected and p.driver and KIT.SLOT[p.driver].fill or KIT.SOFT end

  local function drawCard(r, p, foc, now)
    local flash = now - (lit[p.id] or -1) < 0.35
    if foc then KIT.ring(r, { p.driver and colorOf(p) or KIT.YELLOW }) end
    KIT.panel(r.x, r.y, r.w, r.h, 9, flash and KIT.BLUE or p.connected and KIT.CARD or KIT.INK, (flash or p.connected) and 255 or 170)
    KIT.panel(r.x, r.y, 7, r.h, 3, colorOf(p))
    local mid, big = r.y + r.h / 2, r.h > 36
    if big then icon(r.x + 20, mid - 13, p.connected) end
    local x, text = r.x + (big and 74 or 18), p.connected and KIT.WHITE or KIT.SOFT
    KIT.title(x, big and mid - 13 or mid - 4.5, KIT.fit(p.name, big and 11 or 9, 230), big and 11 or 9, text)
    if big then
      local own = PADS.changed(p.id)
      KIT.text(x, mid + 5, (p.own ~= "" and p.model .. "  ·  " or "") .. (own and "Eigene Tasten" or "Tasten wie ab Werk"), 7.5, own and KIT.YELLOW or KIT.SOFT)
    end
    local state = not p.connected and "Nicht verbunden" or p.driver and "Spieler " .. p.driver or "Bereit"
    KIT.title(r.x + r.w - 26, mid - 4.5, state, 9, p.connected and (p.driver and colorOf(p) or KIT.WHITE) or KIT.SOFT, nil, 1)
    KIT.title(r.x + r.w - 10, mid - 6, "›", 12, KIT.WHITE, nil, 1)
  end

  local HEAD = { race = "Im Rennen", mini = "In Minispielen" }

  local function drawCell(r, foc, now, ring)
    local c = r.id
    local key = PADS.keyOf(id, c.block, c.job, c.f)
    if foc then KIT.ring(r, { ring }) end
    KIT.panel(r.x, r.y, r.w, r.h, r.h / 2, key and KIT.WHITE or KIT.INK, key and 255 or 150)
    local mid = r.y + r.h / 2
    if ask and not ask.move and ask.cell.block == c.block and ask.cell.job == c.job and ask.cell.f == c.f then
      KIT.panel(r.x, r.y, r.w, r.h, r.h / 2, KIT.YELLOW)
      if math.floor(now * 3) % 2 == 0 then KIT.title(r.x + r.w / 2, mid - 4, "drücken", 8, KIT.INK, nil, 0.5) end
    elseif key then
      KIT.title(r.x + r.w / 2 - 4, mid - 4.5, key, 9, KIT.INK, nil, 0.5)
      KIT.title(r.x + r.w - 8, mid - 3.5, "x", 7, KIT.CARD, nil, 0.5)
    else KIT.text(r.x + r.w / 2, mid - 3.5, "leer", 7, KIT.SOFT, 0.5) end
  end

  --- Rueckfrage: Die Taste gehoert schon einer anderen Aufgabe
  local function drawMove(list)
    local c = ask.cell
    KIT.panel(70, 100, 500, 126, 12, KIT.WHITE)
    KIT.panel(73, 103, 494, 120, 10, KIT.PANEL)
    KIT.title(320, 118, PADS.KEYS[ask.move[1] + 1] .. " liegt schon auf „" .. ask.move[2].name .. "“", 13, KIT.YELLOW, nil, 0.5)
    KIT.text(320, 146, "Zu „" .. PADS.JOBS[c.block][c.job].name .. "“ verschieben? Das alte Feld wird dann leer.", 9, KIT.WHITE, 0.5)
    KIT.button(list[1], "Verschieben", 12, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, focus == 1)
    KIT.button(list[2], "Nichts ändern", 12, KIT.CARD, KIT.INK, KIT.WHITE, focus == 2)
  end

  local function drawKeys(list, p, now)
    local ring = p and p.driver and colorOf(p) or KIT.YELLOW
    local asking = ask and ask.move
    for block, title in pairs(HEAD) do
      KIT.title(COL[block] + 4, ROW_Y - 19, title, 10.5, KIT.YELLOW)
      for f = 1, 2 do KIT.text(COL[block] + COL_W - (3 - f) * (KEY_W + 5) + KEY_W / 2, ROW_Y - 13, "Taste " .. f, 6.5, KIT.SOFT, 0.5) end
      for i, j in ipairs(PADS.JOBS[block]) do
        local r = rowRect(block, i)
        KIT.panel(r.x, r.y, r.w, r.h, 7, KIT.CARD)
        local idle = j.id == "gas" and not G.gasManual
        KIT.title(r.x + 12, r.y + r.h / 2 - 4.5, j.name, 9, idle and KIT.SOFT or KIT.WHITE)
        if idle then KIT.text(r.x + 46, r.y + r.h / 2 - 3, "geht von allein", 6.5, KIT.SOFT) end
      end
    end
    for i, r in ipairs(asking and fields(true) or list) do
      local foc = i == focus and not asking
      if type(r.id) == "table" then drawCell(r, foc, now, ring)
      elseif r.id == "learn" then KIT.button(r, "Beschriftung einlernen: A, B, X, Y", 9.5, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, foc)
      elseif r.id == "factory" then KIT.button(r, "Wie ab Werk", 10.5, KIT.CARD, KIT.INK, KIT.WHITE, foc)
      elseif r.id == "back" then KIT.button(r, "Zurück", 10.5, KIT.CARD, KIT.INK, KIT.WHITE, foc)
      else
        if foc then KIT.ring(r, { ring }) end
        KIT.panel(r.x, r.y, r.w, r.h, 7, KIT.CARD)
        local mid = r.y + r.h / 2
        KIT.title(r.x + 12, mid - 4.5, "Name", 9, KIT.WHITE)
        KIT.title(r.x + r.w - 12, mid - 5, p and p.own ~= "" and p.own or "eintippen", 10, p and p.own ~= "" and KIT.YELLOW or KIT.SOFT, nil, 1)
      end
    end
    if asking then drawMove(list) end
  end

  local function drawLearn(list, now)
    local s = math.min(ask and ask.step or 4, 4)
    KIT.title(320, 78, "Drück die Taste, auf der " .. LETTERS[s] .. " steht", 17, KIT.WHITE, nil, 0.5)
    local r = 32 + math.sin(now * 6)
    KIT.panel(320 - r, 146 - r, 2 * r, 2 * r, r, KIT.YELLOW)
    KIT.title(320, 131, LETTERS[s], 32, KIT.INK, nil, 0.5)
    for i, b in ipairs(LETTERS) do
      local x, got = 320 + (i - 2.5) * 56, ask and ask.got[i - 1]
      KIT.panel(x - 14, 198, 28, 28, 14, got and KIT.GREEN or i == s and KIT.YELLOW or KIT.SOFT)
      KIT.title(x, 205, b, 14, KIT.INK, nil, 0.5)
      if i < s then KIT.text(x, 231, "gemerkt", 7, KIT.GREEN, 0.5) end
    end
    KIT.button(list[1], "Abbrechen", 10, KIT.CARD, KIT.INK, KIT.WHITE, false)
  end

  function PAGE.draw()
    local now, list, p = game.time(), fields(), find(id)
    KIT.backdrop("ui_lobby", 170)
    local px, pw = view == "keys" and 8 or 70, view == "keys" and 624 or 500
    KIT.panel(px, 22, pw, 292, 14, KIT.INK, 200)
    KIT.panel(px, 18, pw, 292, 14, KIT.PANEL)
    local title, sub, foot
    if view == "list" then
      title, sub = "Controller", "Drück an einem Controller eine Taste, dann leuchtet er hier auf"
      foot = G.IN.hint("A  Name und Tasten   ·   B  Zurück", "Enter  Name und Tasten   ·   Rücktaste  Zurück", "Antippen: Name und Tasten")
      local known = PADS.known()
      if #known == 0 then KIT.title(320, 140, "Noch kein Controller verbunden", 13, KIT.SOFT, nil, 0.5) end
      for i, q in ipairs(known) do drawCard(list[i], q, i == focus, now) end
      KIT.button(list[#list], "Zurück", 11, KIT.CARD, KIT.INK, KIT.WHITE, focus == #list)
    elseif view == "keys" then
      title, sub = p and p.name or "Controller", "Wird für diesen Controller gemerkt, auch nach einem Neustart"
      foot = ask and not ask.move and "Drück jetzt die Taste, die du hier haben willst"
        or G.IN.hint("A  Feld neu belegen   ·   Y  Feld leeren   ·   B  Zurück   ·   In Menüs bleibt A Auswählen und B Zurück", "Enter  Feld neu belegen   ·   Rücktaste  Zurück", "Feld antippen und Taste drücken   ·   x leert das Feld")
      drawKeys(list, p, now)
    else
      title, sub = p and p.name or "Controller", "Beschriftung einlernen, Schritt " .. math.min(ask and ask.step or 4, 4) .. " von 4"
      foot = "Erst wenn alle vier gedrückt sind, wird etwas geändert"
      drawLearn(list, now)
    end
    KIT.title(320, 27, title, 15, KIT.YELLOW, nil, 0.5)
    KIT.text(320, 47, sub, 7.5, KIT.SOFT, 0.5)
    if note and now - noteAt < 2.2 then KIT.title(320, 291, note, 9.5, KIT.YELLOW, nil, 0.5)
    else KIT.text(320, 293, foot, 7, KIT.SOFT, 0.5) end
  end

  --- Nach dem Eintippen des Namens zurueck auf dieselbe Seite
  function PAGE.resume()
    touching = true
    NAMEPAD.show(PAGE)
  end

  function PAGE.open(want)
    if not PADS.on then return end
    id, direct, note, lead = want, want ~= nil, nil, nil
    for _, p in ipairs(PADS.known()) do if p.driver == 1 then lead = p.id end end
    go(want and "keys" or "list")
    PAGE.resume()
    sfx.play("click")
  end

  --- In einem laufenden Rennen im WLAN oder in der Party bliebe dieses Geraet sonst stehen
  function PAGE.allowed() return PADS.on and not G.PARTY.S and (not MP.active or MP.stopsTime()) end
end
