-- Lola-Kart 3D · Raum, Bildschirm "Figur": alle Figuren auf einen Blick, jeder Spieler hat seinen eigenen Cursor
--
-- Der Cursor hat die Farbe des Spielers und seine Nummer. A nimmt die Figur, dann ist sie fuer die anderen gesperrt, B gibt
-- sie wieder her. Unten steht je Platz, wer dort womit spielt. Y oeffnet die Eingabewahl: eine andere freie Eingabe an
-- diesem Geraet nehmen, den eigenen Controller benennen oder aussteigen. Neue Spieler druecken einfach eine Taste, und wer
-- mit dem Handy selbst dazukommen will, tippt auf den freien Platz. Der Gastgeber kann hier Spieler entfernen (core/kick.lua).
return function(G)
  local KIT, MP, FLOW, PADS = G.KIT, G.MP, G.FLOW, G.PADS
  local COLS, GAP = 7, 8
  local N = #G.DRIVERS
  local LINES = math.ceil(N / COLS)
  local TILE_W, TILE_H, TOP = (616 - GAP * (COLS - 1)) / COLS, 84, 34
  local SEAT_Y, SEAT_H = TOP + LINES * (TILE_H + GAP), 54
  local MENU_ROW = 18
  local shakes = {}                                    -- [Figur] = Zeitpunkt: Jemand wollte sie, sie ist aber vergeben
  -- Offene Menues: [Nummer am Geraet] = { at = Zeile, page, peer }. page: nil = Eingabewahl, "who" = wen entfernen,
  -- "sure" = peer wirklich entfernen
  local menus = {}

  local function tileRect(d)
    return { x = 12 + (d - 1) % COLS * (TILE_W + GAP), y = TOP + (d - 1) // COLS * (TILE_H + GAP), w = TILE_W, h = TILE_H }
  end
  local function seatRect(s) return { x = 12 + (s - 1) * 103.3, y = SEAT_Y, w = 99.3, h = SEAT_H } end

  -- ===== Eingabewahl =====

  local function find(p)
    for _, a in ipairs(G.SEATS.people()) do if a.p == p then return a end end
  end

  local function openPage(p, page, peer) menus[p.no] = { at = 1, page = page, peer = peer } end

  --- Platz eines Mitspielers, solange er noch da ist
  local function seatOf(peer)
    for _, o in ipairs(G.KICK.others()) do if o.peer == peer then return o.slot, o.name end end
  end

  --- Zeilen fuer Spieler p: { txt, on = seine jetzige Eingabe, press }
  local function choices(p)
    local m = menus[p.no]
    if m and m.page == "sure" then
      if not seatOf(m.peer) then return {} end
      return { { txt = "Nein, bleibt hier", press = function() end }, { txt = "Ja, entfernen", press = function() G.KICK.remove(seatOf(m.peer)) end } }
    elseif m and m.page == "who" then
      local out = {}
      for i, o in ipairs(G.KICK.others()) do out[i] = { txt = o.name, press = function() openPage(p, "sure", o.peer) end } end
      return out
    end
    local out, driver, own = {}, p.no + 1, nil
    for _, e in ipairs(PADS.list()) do
      if e.driver == driver then
        own = e
        table.insert(out, 1, { txt = e.name, on = true, press = function() end })
      elseif e.connected and not e.driver and (e.kind == "pad" or PADS.touchMay()) then
        out[#out + 1] = { txt = e.name .. ", frei", press = function() PADS.assign(e.id, driver) end }
      end
    end
    if own and own.kind == "pad" and G.PADPAGE and G.PADPAGE.allowed() then
      out[#out + 1] = { txt = "Name und Tasten einstellen", press = function() G.PADPAGE.open(own.id) end }
    end
    if p.no == 0 and #G.KICK.others() > 0 then out[#out + 1] = { txt = "Spieler entfernen", press = function() openPage(p, "who") end } end
    local last = p.no == 0 and MP.role == "host" and #G.extraSeats() == 0      -- dann schliesst der Raum
    out[#out + 1] = { txt = last and "Raum verlassen" or "Aussteigen", press = function() FLOW.quit(p) end }
    return out
  end

  local function openMenu(p)
    if p.game.MP.ready then FLOW.ready(p, false) end
    openPage(p)
    sfx.play("click")
  end

  local function pick(p, i)
    local it = choices(p)[i]
    menus[p.no] = nil
    sfx.play("click")
    if it then it.press() end
  end

  --- Rechtecke der offenen Eingabewahl von p, ueber seinem Platz
  local function menuRect(p, count)
    local r, w, h = seatRect(seatOf(menus[p.no].peer) or find(p).slot), 190, 22 + count * MENU_ROW
    return { x = G.clamp(r.x, 12, 628 - w), y = SEAT_Y - h - 4, w = w, h = h }
  end
  local function menuRow(m, i) return { x = m.x + 6, y = m.y + 18 + (i - 1) * MENU_ROW, w = m.w - 12, h = MENU_ROW - 3 } end

  local function menuInput(p, u, d, ok, back, more)
    local n, m = #choices(p), menus[p.no]
    if n == 0 then menus[p.no] = nil return end        -- der andere ist schon weg
    m.at = math.min(m.at, n)                           -- eine freie Eingabe kann sich gerade jemand anders genommen haben
    if u or d then m.at = (m.at - 1 + (d and 1 or -1)) % n + 1; sfx.play("click")
    elseif ok then pick(p, m.at)
    elseif back or more then menus[p.no] = nil; sfx.play("click") end
  end

  -- ===== Bedienung =====

  local function moveTo(p, d)
    p.run(function() p.game.FLOW.cursor = d; p.game.MP.sendClientCfg() end)
    sfx.play("click")
  end

  --- Die Figur unter dem Cursor nehmen; true = sie ist schon vergeben
  local function take(p)
    local g = p.game
    local d = g.FLOW.cursor
    if FLOW.owner(d) then
      shakes[d] = game.time()
      sfx.play("spin")
      return true
    end
    p.run(function() if g.selDriver ~= d then g.GARAGE.select(d) end end)
  end

  local PAGE = {}

  function PAGE.enter() menus = {} end

  function PAGE.input(p, l, r, u, d, ok, back, more)
    if menus[p.no] then menuInput(p, u, d, ok, back, more) return true end
    if more then openMenu(p) return true end
    if p.game.MP.ready then return end
    local at = p.game.FLOW.cursor - 1
    local line, col = at // COLS, at % COLS
    if l or r then moveTo(p, line * COLS + (col + (r and 1 or -1)) % COLS + 1) return true end
    if u or d then moveTo(p, (at + (d and COLS or -COLS)) % N + 1) return true end
    if ok then return take(p) end
  end

  function PAGE.touch(x, y)
    local first, p = G.SEATS.me(), FLOW.finger()
    for _, o in ipairs(p == first and { p } or { p, first }) do      -- offene Menues zuerst, ein Tipp daneben schliesst sie
      if menus[o.no] then
        local m = menuRect(o, #choices(o))
        for i in ipairs(choices(o)) do if KIT.inside(menuRow(m, i), x, y) then pick(o, i) return end end
        menus[o.no] = nil
        return
      end
    end
    if KIT.inside(FLOW.SIDE, x, y) then openMenu(p) return end
    local at = {}
    for _, a in ipairs(G.SEATS.people()) do at[a.slot] = a end
    for s = 1, 6 do
      if KIT.inside(seatRect(s), x, y) then
        if at[s] and at[s].p == p then openMenu(p)
        elseif at[s] and MP.role == "host" and s > 1 then      -- der Gastgeber tippt auf jemand anderen
          openPage(first, "sure", MP.peers[s])
          sfx.play("click")
        elseif not at[s] and G.canJoinTouch() then G.joinTouch() end
        return
      end
    end
    for d = 1, N do
      if KIT.inside(tileRect(d), x, y) then
        local g = p.game
        if g.MP.ready then
          if d ~= g.selDriver then return end          -- erst wieder hergeben, dann eine andere nehmen
          FLOW.ready(p, false)
        elseif d == g.FLOW.cursor then FLOW.input(p, false, false, false, false, true, false, false)      -- zweiter Tipp nimmt sie
        else moveTo(p, d) end
        return
      end
    end
  end

  -- ===== Zeichnen =====

  --- Kleines Zeichen: Controller oder Handy
  local function drawInput(x, y, isPad)
    if isPad then
      KIT.panel(x, y + 1, 14, 8, 4, KIT.WHITE)
      KIT.panel(x + 2.5, y + 4, 4, 1.4, 0, KIT.INK); KIT.panel(x + 3.8, y + 2.7, 1.4, 4, 0, KIT.INK)
      KIT.panel(x + 9, y + 3.5, 2.6, 2.6, 1.3, KIT.INK)
    else
      KIT.panel(x + 3, y, 8, 11, 2, KIT.WHITE)
      KIT.panel(x + 4.2, y + 1.5, 5.6, 7, 1, KIT.INK)
    end
  end

  --- Schildchen mit der Spielernummer, je Platz an einer anderen Stelle des Rahmens
  local function drawTag(a, r)
    local c, txt = KIT.SLOT[a.slot], tostring(a.slot)
    local alone = MP.role == "client" and a.p and #G.extraSeats() == 0
    if alone then txt = "Du" end
    local w = KIT.titleWidth(txt, 9) + 9
    local x = a.slot % 2 == 1 and r.x - 7 or r.x + r.w + 7 - w
    local y = ({ r.y - 7, r.y + r.h - 8, r.y + r.h / 2 - 7 })[(a.slot + 1) // 2]
    KIT.panel(x - 1.2, y - 1.2, w + 2.4, 17.4, 6, KIT.WHITE)
    KIT.panel(x, y, w, 15, 5, c.fill)
    KIT.title(x + w / 2, y + 3, txt, 9, KIT.WHITE, c.dark, 0.5)
  end

  local function drawTile(d, here, owner, now)
    local r = tileRect(d)
    local shake = now - (shakes[d] or -9)
    if shake < 0.35 then r.x = r.x + math.sin(shake * 60) * 3 end
    local cols = {}
    for i, a in ipairs(here) do cols[i] = KIT.SLOT[a.slot].fill end
    if #cols > 0 then KIT.ring(r, cols) end
    local c = owner and KIT.SLOT[owner.slot]
    KIT.panel(r.x, r.y, r.w, r.h, 7, c and c.fill or KIT.CARD, 255)
    if c then KIT.panel(r.x, r.y + r.h - 24, r.w, 24, 7, c.dark) end
    local spr = G.ensurePodiumSprite(d)
    local size = 0.72
    local hop = owner and math.abs(math.sin(now * 5 + d)) * 2 or 0
    if spr then gfx.sprite_smooth(spr, r.x + r.w / 2 - 36 * size, r.y + r.h - 23 - 80 * size + 2 - hop, false, size) end
    local name, h = KIT.name(G.DRIVERS[d].name), 7
    while h > 5 and KIT.titleWidth(name, h) > r.w - 6 do h = h - 0.25 end
    KIT.title(r.x + r.w / 2, r.y + r.h - (owner and 20 or 14), name, h, KIT.WHITE, nil, 0.5)
    if owner then
      KIT.text(r.x + r.w / 2 - 5, r.y + r.h - 9.5, "Spieler " .. owner.slot, 6.5, KIT.WHITE, 0.5)
      KIT.mark(r.x + r.w - 16, r.y + r.h - 12, 9, true)
    end
  end

  --- Womit spielt a? Liefert Text und ob es ein Controller ist.
  local function inputOf(a)
    if not a.p then return "eigenes Gerät", false end
    local name = FLOW.inputName(a.p)
    if PADS.on then
      for _, e in ipairs(PADS.list()) do
        if e.driver == a.p.no + 1 then return e.connected and name or "Controller weg", e.kind == "pad" end
      end
    end
    return name ~= "" and name or "Touch", a.p.no > 0
  end

  --- phone = freier Platz als Knopf "Mit dem Handy mitspielen"
  local function drawSeat(s, a, now, phone)
    local r = seatRect(s)
    if not a then
      local call = G.pad2Waiting or math.floor(now / 0.8) % 4 > 0
      if phone then                                    -- das Handy selbst kann noch mitspielen
        KIT.panel(r.x, r.y, r.w, r.h, 7, KIT.AMBER_DK)
        KIT.panel(r.x, r.y, r.w, r.h - 3, 7, KIT.YELLOW)
        KIT.title(r.x + r.w / 2 + 6, r.y + 14, "Mit dem Handy", 8, KIT.INK, nil, 0.5)
        KIT.title(r.x + r.w / 2 + 6, r.y + 27, "mitspielen", 8, KIT.INK, nil, 0.5)
        drawInput(r.x + 3, r.y + 19, false)
        return
      end
      KIT.panel(r.x, r.y, r.w, r.h, 7, KIT.INK, 130)
      KIT.title(r.x + r.w / 2, r.y + 15, "Platz frei", 8, KIT.SOFT, nil, 0.5)
      if call then KIT.text(r.x + r.w / 2, r.y + 30, input.pad2 and "A drücken" or "beitreten", 7, KIT.SOFT, 0.5) end
      return
    end
    local c = KIT.SLOT[s]
    KIT.panel(r.x, r.y, r.w, r.h, 7, c.dark)
    KIT.panel(r.x, r.y, r.w, 17, 7, c.fill)
    KIT.title(r.x + 7, r.y + 4, "Spieler " .. s, 8.5, KIT.WHITE, c.dark)
    if a.ready then KIT.mark(r.x + r.w - 15, r.y + 3, 11, true) else KIT.title(r.x + r.w - 7, r.y + 2, "...", 9, KIT.WHITE, nil, 1) end
    local who = KIT.name(G.DRIVERS[a.drv].name)
    if a.name ~= "" then who = a.name .. ", " .. who end
    KIT.title(r.x + 7, r.y + 22, KIT.fit((a.ready and "" or "wählt: ") .. who, 7, r.w - 12), 7, KIT.WHITE)
    local txt, isPad = inputOf(a)
    drawInput(r.x + 6, r.y + 37, isPad)
    KIT.text(r.x + 24, r.y + 39, KIT.fit(txt, 7, r.w - 28), 7, KIT.WHITE)
  end

  local function drawMenu(p, open)
    local list, a = choices(p), find(p)
    if not a or #list == 0 then return end
    local m, c = menuRect(p, #list), KIT.SLOT[a.slot]
    KIT.panel(m.x - 2, m.y - 2, m.w + 4, m.h + 4, 9, KIT.WHITE)
    KIT.panel(m.x, m.y, m.w, m.h, 8, c.dark)
    local _, name = seatOf(open.peer)
    KIT.title(m.x + 8, m.y + 6, KIT.fit(name and name .. " entfernen?" or open.page and "Wer soll gehen?" or "Womit spielst du?", 8.5, m.w - 16), 8.5, KIT.WHITE)
    for i, it in ipairs(list) do
      local r, on = menuRow(m, i), i == math.min(open.at, #list)
      KIT.panel(r.x, r.y, r.w, r.h, 5, on and c.fill or KIT.INK, on and 255 or 150)
      KIT.title(r.x + 7, r.y + 4, KIT.fit(it.txt, 7.5, r.w - 26), 7.5, KIT.WHITE)
      if it.on then KIT.mark(r.x + r.w - 15, r.y + 2.5, 10, true) end
    end
  end

  function PAGE.draw(now)
    local at, here, owner = {}, {}, {}
    for d = 1, N do here[d] = {} end
    for _, a in ipairs(G.SEATS.people()) do
      at[a.slot] = a
      if a.ready then owner[a.drv] = a else table.insert(here[a.drv], a) end
    end
    for d = 1, N do if #here[d] == 0 then drawTile(d, here[d], owner[d], now) end end
    for d = 1, N do if #here[d] > 0 then drawTile(d, here[d], owner[d], now) end end      -- Rahmen liegen ueber den Nachbarn
    for d = 1, N do for _, a in ipairs(here[d]) do drawTag(a, tileRect(d)) end end
    local phone = G.canJoinTouch()                     -- nur der erste freie Platz wird zum Knopf
    for s = 1, 6 do
      drawSeat(s, at[s], now, phone and not at[s])
      phone = phone and at[s] ~= nil
    end
    KIT.button(FLOW.SIDE, G.IN.hint("Y  Eingabe wählen", "Eingabe wählen", "Eingabe wählen"), 9, KIT.CARD, KIT.INK, KIT.WHITE)
    for no, sel in pairs(menus) do
      if no == 0 then drawMenu(G.SEATS.me(), sel) else
        for _, p in ipairs(G.extraSeats()) do if p.no == no then drawMenu(p, sel) end end
      end
    end
  end

  function PAGE.hint()
    if G.pad2Waiting then return "Weiterer Controller: Eine Taste drücken und mitspielen" end
    if math.floor(game.time() / 5) % 2 == 1 and MP.role == "host" then
      return MP.partyRoom and "Mitspielen: am anderen Gerät „Pfotenparty“, dann „Party beitreten“" or "Mitspielen: am anderen Gerät „Gemeinsam“ wählen und beitreten"
    end
    return G.IN.hint("Steuerkreuz  Figur   ·   A  nehmen   ·   B  zurück   ·   Y  Eingabe", "Pfeile  Figur   ·   Enter  nehmen   ·   Rücktaste  zurück", "Figur antippen, noch einmal tippen: nehmen")
  end

  FLOW.screen(FLOW.FIG, PAGE)
end
