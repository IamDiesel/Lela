-- Lola-Kart 3D · Raum vor dem Rennen: jeder Spieler hat seinen eigenen Bereich
--
-- In seinem Bereich waehlt ein Spieler Figur, Kart, Farbe und Namen, unter "Mehr" auch Kostuem und Mods, und drueckt am
-- Ende "Fertig". Bedienen kann ihn nur sein Controller; beim ersten Spieler eines Geraets geht auch der Finger. Gross zu
-- sehen sind nur die Spieler dieses Geraets. Die Leiste darueber zeigt alle sechs Plaetze und live, was dort gerade
-- gewaehlt ist. Der Gastgeber schaltet dort freie Plaetze um: Spieler / KI / Aus.
--
--   SEATS.on()                    zeigt das Geraet gerade die Bereiche?
--   SEATS.input(p, l,r,u,d,A,B,Y) Tasten eines Spielers p = { no, game, run }, siehe G.extraSeats in core/duo.lua
--   SEATS.touch(x, y)             Finger des ersten Spielers
--   SEATS.people()                alle Menschen im Raum nach Platz, siehe unten
-- Beide liefern, was der Bereich nicht selbst kann: "leave", "next" oder "tabs".
return function(G)
  local KIT, MP = G.KIT, G.MP
  local SEATS = {}
  G.SEATS = SEATS

  local READY = "ready"                                -- Knopf "Fertig" unter der Liste
  local BOTTOM, GAP, HEAD, ROW_MIN, ROW_MAX = 304, 8, 18, 15.5, 25
  local NEXT = { x = 12, y = 271, w = 616, h = 32 }    -- "Weiter" beim Gastgeber, siehe canGo
  local STRIP = { y = 32, h = 34 }                     -- die Leiste mit den Plaetzen
  local MAIN, EXTRA = { "drv", "kart", "col" }, { "skin", "motor", "wheels", "tail", "chute", "glider", "fx" }

  local me = { no = 0, game = G, run = function(fn, ...) return fn(...) end }
  local states = {}                                    -- [Nummer am Geraet] = { key = Zeile, more = Seite "Mehr", pad = Tastatur, note, noteTill }
  local place                                          -- Gastgeber: angewaehlter Platz in der Leiste oben, sonst nil

  --- Zeilen der Liste: das Wichtige zuerst, der Rest auf der Seite "Mehr"
  local function rows(st)
    if st.more then return EXTRA end
    local out = { "name" }
    for _, key in ipairs(MAIN) do out[#out + 1] = key end
    out[#out + 1] = "more"
    return out
  end
  local function indexOf(list, key)
    for i, k in ipairs(list) do if k == key then return i end end
    return #list + 1                                   -- der Knopf unter der Liste
  end

  local function state(p)
    local st = states[p.no]
    if not st or st.game ~= p.game then
      st = { game = p.game, key = p == me and READY or "drv" }
      states[p.no] = st
    end
    return st
  end

  function SEATS.me() return me end

  function SEATS.on() return G.state == "mp_lobby" and MP.lobbyStep == 2 and not G.PARTY.teamsOn() and (MP.role == "host" or MP.role == "client") end

  --- Der Gastgeber blaettert zum Raum zurueck, damit ein neuer Spieler seine Auswahl auch sieht.
  function SEATS.showRoom()
    if MP.role ~= "host" or SEATS.on() then return end
    G.state = "mp_lobby"
    MP.setLobbyStep(2, true)
  end

  -- ===== Wer sitzt wo =====

  --- Spieler auf Platz s, wie ihn der Raum kennt; nil = frei
  local function known(s)
    if MP.role == "host" then
      local p = MP.peers[s]
      return p and { name = p.name, drv = p.drv, kart = p.kart, col = p.kcol, look = p.look, ready = p.ready, team = p.team or 0 }
    end
    local row = MP.lobbyRows[s]
    return row and row.isHuman and { name = row.name, drv = row.drv, kart = row.kart, col = row.kcol, look = row.look, ready = row.ready, team = row.team } or nil
  end

  --- Alle Menschen im Raum nach Platz: { slot, name, drv, kart, col, look, ready, team, p = Spieler, falls er hier sitzt }
  function SEATS.people()
    local here, out = { [MP.localLobbySlot()] = me }, {}
    for _, p in ipairs(G.extraSeats()) do here[p.game.MP.slot] = p end
    for s = 1, 6 do
      local p, a = here[s], nil
      if p then
        local g = p.game                               -- direkt aus seinem Spiel, ohne Umweg uebers Netz
        a = { p = p, name = g.NAMES.mine, drv = g.selDriver, kart = g.selKart, col = g.selKartCol, look = g.OUTFIT.code(), ready = g.MP.ready, team = g.PARTY.teamPick }
      else a = known(s) end
      if a then a.slot = s; out[#out + 1] = a end
    end
    return out
  end

  --- Die Bereiche dieses Geraets
  local function areas()
    local out = {}
    for _, a in ipairs(SEATS.people()) do if a.p then out[#out + 1] = a end end
    return out
  end

  local function nameOf(a) return a.name ~= "" and a.name or KIT.name(G.DRIVERS[a.drv].name) end

  --- Wie viele Menschen sind fertig? Liefert fertig, alle.
  local function readyCount()
    local ready = MP.role == "host" and MP.ready and 1 or 0      -- der Gastgeber steht nicht in MP.peers
    for s = 1, 6 do
      local a = known(s)
      if a and a.ready then ready = ready + 1 end
    end
    return ready, MP.humanCount()
  end

  --- Darf der Gastgeber weiter? In der Party, sobald an seinem Geraet alle fertig sind: Wer woanders sitzt, waehlt in Ruhe
  --- weiter, waehrend er schon einstellt. Sonst erst, wenn alle fertig sind.
  local function canGo()
    if MP.role ~= "host" or not MP.ready then return false end
    if MP.partyRoom then
      for _, p in ipairs(G.extraSeats()) do if not p.game.MP.ready then return false end end
      return true
    end
    local ready, humans = readyCount()
    return ready >= humans
  end

  local wasGo = false
  --- Ist der Weg gerade frei geworden? Dann springt der Fokus auf "Weiter".
  function SEATS.justReady()
    local before = wasGo
    wasGo = canGo()
    if wasGo and not before then place = nil return true end
  end

  -- ===== Aufteilung =====

  --- Bereich i von n und seine Teile: fig (Figur), stats, list, btn, pad; count = Zeilen in der Liste
  local function layout(i, n, count)
    local cols = n == 4 and 2 or math.min(n, 3)
    local lines = math.ceil(n / cols)
    local top0 = STRIP.y + STRIP.h + 6
    local w, h = (616 - GAP * (cols - 1)) / cols, ((canGo() and NEXT.y - 7 or BOTTOM) - top0 - GAP * (lines - 1)) / lines
    local x, y = 12 + (i - 1) % cols * (w + GAP), top0 + (i - 1) // cols * (h + GAP)
    local L = { x = x, y = y, w = w, h = h }
    local top, padW = y + HEAD + 4, math.min(w - 10, 520)
    L.pad = { x = x + (w - padW) / 2, y = top + 20, w = padW, h = y + h - 5 - top - 20 }
    if cols == 1 then                                  -- ganz fuer sich: grosse Figur, Werte und was das Teil bringt
      local foot = y + math.min(158, h - 82)
      L.fig = { cx = x + 130, by = foot, scale = 1.25 }
      L.stats = { x = x + 40, y = foot + 7, w = 180, h = 42 }
      L.info = { x = x + 14, y = y + h - 18, w = 240 }
      L.list = { x = x + 262, y = top, w = w - 268 }
    elseif lines == 1 and cols == 2 then               -- hoch und breit: Figur und Werte links, alle Zeilen rechts
      local foot = y + math.min(136, h - 66)
      L.fig = { cx = x + 64, by = foot, scale = 1 }
      L.stats = { x = x + 8, y = foot + 10, w = 112, h = 54 }
      L.list = { x = x + 128, y = top, w = w - 134 }
    elseif lines == 1 then                             -- hoch und schmal: Figur und Werte oben, Zeilen darunter
      L.fig = { cx = x + 50, by = y + 100, scale = 0.76 }
      L.stats = { x = x + 98, y = y + 34, w = w - 106, h = 56 }
      L.list = { x = x + 6, y = y + 108, w = w - 12 }
    else                                               -- flach: Fuer die Werte rueckt die Figur zusammen, solange man am Kart schraubt
      local fw = w > 250 and 92 or 70
      L.fig = { cx = x + fw / 2 + 2, by = y + h - 12, scale = fw / 118 }
      L.small = { cx = L.fig.cx, by = y + HEAD + 55, scale = 0.54 }
      L.stats = { x = x + 6, y = y + HEAD + 57, w = fw - 6, h = 34 }
      L.list = { x = x + fw + 4, y = top, w = w - fw - 10 }
    end
    L.btn = { x = L.list.x, y = y + h - 28, w = L.list.w, h = 23 }
    local room = L.btn.y - 2 - L.list.y
    L.show = math.min(count, math.floor(room / ROW_MIN))
    L.rowH = math.min(ROW_MAX, room / L.show)
    if L.show < count then                             -- nicht alle Zeilen passen: rechts daneben zeigt ein Balken, wo man ist
      L.rail = { x = L.list.x + L.list.w - 5, y = L.list.y, w = 4, h = L.show * L.rowH - 1.5 }
    end
    return L
  end

  local function rowRect(L, k) return { x = L.list.x, y = L.list.y + (k - 1) * L.rowH, w = L.list.w - (L.rail and 8 or 0), h = L.rowH - 1.5 } end
  --- Erste sichtbare Zeile: Die gewaehlte bleibt in der Mitte, solange die Liste laenger ist als der Platz.
  local function firstRow(L, list, at) return G.clamp(at - L.show // 2, 1, #list - L.show + 1) end
  local function placeRect(s) return { x = 12 + (s - 1) * 103.3, y = STRIP.y, w = 99.3, h = STRIP.h } end
  local function halves(b)
    local w = (b.w - 6) / 2
    return { x = b.x, y = b.y, w = w, h = b.h }, { x = b.x + w + 6, y = b.y, w = w, h = b.h }
  end

  --- Bereich von Spieler p und die Anzahl aller Bereiche
  local function placeOf(p)
    local all = areas()
    for i, a in ipairs(all) do if a.p == p then return layout(i, #all, #rows(state(p))), #all end end
  end

  -- ===== Bedienung =====

  local function openPad(p, st)
    local g, L, n = p.game, placeOf(p)
    if not L then return end
    st.pad, st.padFor = G.NAMEPAD.new({ text = g.NAMES.mine, done = function(text)
      p.run(function() g.NAMES.save(text); g.MP.sendClientCfg() end)
    end }, L.pad), n
    sfx.play("click")
  end

  --- Offene Tastatur. Kommt oder geht ein Spieler, verschieben sich die Bereiche: Dann schliesst sie sich.
  local function padOf(st, n)
    if st.pad and (st.pad.closed or st.padFor ~= n) then st.pad = nil end
    return st.pad
  end

  local function change(p, st, dir)
    local g, key = p.game, st.key
    if key == "name" then openPad(p, st) return end
    if key == "more" then st.more, st.key = true, EXTRA[1]; sfx.play("click") return end
    p.run(function()
      local hint = g.OUTFIT.cycle(key, dir)
      if hint then st.note, st.noteTill = "Kostüm gibt es für " .. hint, game.time() + 3 end
    end)
    sfx.play("click")
  end

  --- Von der Seite "Mehr" zurueck
  local function closeMore(st) st.more, st.key = nil, "more"; sfx.play("click") end

  local function setReady(p, on)
    p.run(function() p.game.MP.setReady(on) end)
    sfx.play("click")
  end

  --- Knopf unter der Liste
  local function pressButton(p, st)
    if st.more then closeMore(st) else setReady(p, true) end
  end

  --- Naechster unbesetzter Platz ab s in Richtung dir, sonst nil
  local function freePlace(s, dir)
    s = s + dir
    while s >= 2 and s <= 6 do
      if not MP.peers[s] then return s end
      s = s + dir
    end
  end

  --- Nach oben aus dem Bereich heraus: beim Gastgeber erst zu den Plaetzen, dann zu den Reitern
  local function goUp()
    place = MP.role == "host" and freePlace(1, 1) or nil
    if not place then return "tabs" end
    sfx.play("click")
  end

  local function inputPlaces(l, r, u, d, ok, back)
    if u then place = nil return "tabs"
    elseif d or back then place = nil; sfx.play("click")
    elseif l or r then place = freePlace(place, r and 1 or -1) or place; sfx.play("click")
    elseif ok then MP.cyclePlace(place, 1) end
  end

  function SEATS.input(p, l, r, u, d, ok, back, more)
    local st = state(p)
    local list = rows(st)
    local pad = padOf(st, #areas())
    if pad then pad.input(l, r, u, d, ok, back) return end
    if place and (MP.role ~= "host" or MP.peers[place]) then place = nil end      -- dort sitzt jetzt jemand
    if p == me and place then return inputPlaces(l, r, u, d, ok, back) end
    if p.game.MP.ready then
      if back then setReady(p, false) elseif ok then return (p == me or canGo()) and "next" or nil      -- vorzeitig nur der Gastgeber
      elseif p == me and u then return goUp() end
      return
    end
    if more or (back and st.more) then
      if st.more then closeMore(st) else st.key = "more"; change(p, st, 1) end
      return
    end
    if back then return "leave" end
    if u or d then
      local to, last = indexOf(list, st.key) + (d and 1 or -1), #list + 1
      if p == me and to < 1 then return goUp() end
      st.key = list[(to - 1) % last + 1] or READY
      sfx.play("click")
    elseif st.key == READY then
      if ok then pressButton(p, st) end
    elseif l or r or ok then change(p, st, l and -1 or 1) end
  end

  function SEATS.touch(x, y)
    for s = 2, 6 do
      if MP.role == "host" and not MP.peers[s] and KIT.inside(placeRect(s), x, y) then MP.cyclePlace(s, 1) return end
    end
    place = nil
    if canGo() and KIT.inside(NEXT, x, y) then return "next" end
    local L, n = placeOf(me)
    if not L or not KIT.inside(L, x, y) then return end
    local st = state(me)
    local pad = padOf(st, n)
    if pad then pad.touch(x, y) return end
    if MP.ready then
      local a, b = halves(L.btn)
      local split = MP.role == "host" and not canGo()
      if split and KIT.inside(b, x, y) then return "next" end
      if KIT.inside(split and a or L.btn, x, y) then setReady(me, false) end
      return
    end
    if KIT.inside(L.btn, x, y) then st.key = READY; pressButton(me, st) return end
    local list = rows(st)
    local first = firstRow(L, list, indexOf(list, st.key))
    for k = 1, L.show do
      local r = rowRect(L, k)
      if KIT.inside(r, x, y) then
        st.key = list[first + k - 1]
        change(me, st, x < r.x + r.w / 2 and -1 or 1)
        return
      end
    end
  end

  -- ===== Zeichnen =====

  local LAYERS = { "body", "drv", "lip" }

  --- Figur im Kart auf dem Drehteller; am Schirm haengt oder zuendet sie, solange Zeile key davon handelt.
  local function drawFigure(a, L, fig, key, now)
    local t = G.GARAGE.look("lobby" .. a.slot, a.drv, a.kart, a.col, (a.look or 0) % 2 == 1, G.OUTFIT.modCode(a.look), true)
    local bob = a.ready and 0 or math.floor(math.sin(now * 5 + a.slot) * 2 + 0.5) / 2      -- wer noch waehlt, wippt
    -- Bis alle Ansichten da sind, dreht sich das vorige Kart weiter. Dauert es laenger, zeigt sich das neue schon von vorn.
    if not t.done and t.old and (now - t.at < 0.25 or not t.drv) then t = t.old end
    if not t.done then G.ANIM.seated(t, fig.cx, fig.by + bob, fig.scale, now, a.slot) return end      -- das erste Kart laedt noch
    local wear = {}
    G.OUTFIT.wear(wear, a.look)
    G.SHOW.draw({
      what = (key == "chute" or key == "glider") and "glide" or key == "fx" and "turbo" or "turn",
      cx = fig.cx, by = fig.by + bob, scale = fig.scale, now = now, wind = fig.cx - L.x - 4,
      model = G.K3D.on and { kart = G.KARTS[a.kart].id, driver = G.DRIVERS[a.drv].id .. (wear.skin and "_skin" or ""),
        col = G.KART_COLORS[a.col].c565, mods = wear.mods } or nil,
      glider = wear.glider, chute = G.KMODS.chuteOf(wear.mods), fx = wear.fx, kart = t.kart,
      paint = function(view, flip, x, y, scale, lean, wide)
        local v = view == "front" and t or t.views[view]
        for _, part in ipairs(LAYERS) do
          if v[part] then gfx.sprite_3d(v[part], x, y, scale, lean, G.H, flip, wide) end
        end
        if view == "front" and t.blink and G.ANIM.closed(now, a.slot) then gfx.sprite_3d(t.blink, x, y, scale, lean, G.H, flip, wide) end
      end,
    })
  end

  local function valueOf(a, key)
    if key == "name" then return a.name ~= "" and a.name or "eintippen"
    elseif key == "more" then return "Kostüm, Mods, Turbo" end
    return G.OUTFIT.describe(key, a)
  end

  local function drawRow(a, key, r, on)
    local c = KIT.SLOT[a.slot]
    if on then KIT.panel(r.x - 1.5, r.y - 1.5, r.w + 3, r.h + 3, 5, KIT.WHITE) end
    KIT.panel(r.x, r.y, r.w, r.h, 4, on and c.fill or KIT.INK, on and 255 or 120)
    local mid = r.y + r.h / 2
    local label = key == "name" and "Name" or key == "more" and G.IN.hint("Mehr (Y)", "Mehr", "Mehr") or G.OUTFIT.label(key)
    local value = valueOf(a, key)
    KIT.text(r.x + 5, mid - 3, label, 6, on and KIT.WHITE or KIT.SOFT)
    local x0 = r.x + 9 + KIT.textWidth(label, 6)
    local x1 = r.x + r.w - 5
    if on and key ~= "name" and key ~= "more" then
      KIT.title(x0, mid - 4.5, "‹", 9, KIT.WHITE, c.dark); KIT.title(x1, mid - 4.5, "›", 9, KIT.WHITE, c.dark, 1)
      x0, x1 = x0 + 8, x1 - 8
    end
    if key == "col" then
      KIT.panel(x1 - 13, mid - 4.5, 13, 9, 3, KIT.WHITE); KIT.panel(x1 - 12, mid - 3.5, 11, 7, 2, G.KART_COLORS[a.col].c565)
      x1 = x1 - 17
    end
    local size = r.h > 21 and 9 or r.h > 17.5 and 8 or 7
    KIT.title(x1, mid - size / 2, KIT.fit(value, size, x1 - x0), size, KIT.WHITE, on and c.dark or nil, 1)
  end

  --- Was das angewaehlte Teil bringt, kostet und ab wann es weitere gibt
  local function drawPart(a, key, r)
    local i = G.OUTFIT.mods(a.look)[key]
    local part, need = G.MODS.nextHint(key)
    KIT.title(r.x, r.y - 13, KIT.fit(G.MODS.effect(key, i), 7.5, r.w), 7.5, KIT.YELLOW)
    KIT.text(r.x, r.y, KIT.fit(part and part .. " gibt es ab " .. need or G.MODS.LIST[key][i].txt, 6.5, r.w), 6.5, KIT.WHITE)
  end

  --- Gehoert der Fokus gerade diesem Bereich? Beim ersten Spieler kann er auch auf den Reitern oder Plaetzen stehen.
  local function isActive(p) return p ~= me or ((MP.mpFocus or 1) < G.LOBBY.TAB and not place) end
  --- Rahmen fuer einen Knopf von a in seiner Farbe, false = nicht angewaehlt
  local function frameOf(a, on) return on and KIT.SLOT[a.slot].fill end
  local function myFrame() return isActive(me) and KIT.SLOT[MP.localLobbySlot()].fill end

  local function drawReady(a, L, count)
    local split = a.p == me and MP.role == "host" and not canGo()      -- jemand waehlt noch: Der Gastgeber muss nicht warten
    local cx, mid = L.list.x + L.list.w / 2, (L.list.y + L.btn.y) / 2
    KIT.panel(L.list.x, L.list.y, L.list.w, L.btn.y - L.list.y - 5, 8, KIT.INK, 120)
    KIT.title(cx, mid - 18, "Fertig!", 17, KIT.YELLOW, KIT.INK, 0.5)
    KIT.text(cx, mid + 6, count, 7, KIT.WHITE, 0.5)
    local left, right = halves(L.btn)
    KIT.button(split and left or L.btn, G.IN.hint("B  Ändern", "Ändern", "Ändern"), 8, KIT.CARD, KIT.INK, KIT.WHITE)
    if split then KIT.button(right, "Trotzdem ›", 8, KIT.CARD, KIT.INK, KIT.WHITE, myFrame()) end
  end

  local function drawArea(a, L, n, now, count)
    local c, st = KIT.SLOT[a.slot], state(a.p)
    KIT.panel(L.x, L.y + 3, L.w, L.h, 10, KIT.INK, 170)
    KIT.panel(L.x, L.y, L.w, L.h, 10, c.dark)
    KIT.panel(L.x, L.y, L.w, HEAD, 9, c.fill)
    local note = st.note and now < st.noteTill and st.note
    local who = a.p ~= me and "Controller " .. a.p.no + 1 or #G.extraSeats() > 0 and "Controller 1" or ""
    KIT.title(L.x + 8, L.y + 4.5, KIT.fit(note or nameOf(a) .. (st.more and ": Mehr" or ""), 9, L.w - 22 - KIT.textWidth(who, 6.5)), 9, KIT.WHITE, c.dark)
    KIT.text(L.x + L.w - 7, L.y + 6, who, 6.5, KIT.WHITE, 1)
    local pad = padOf(st, n)
    if pad then
      pad.drawName(L.x + L.w / 2, L.y + HEAD + 7, 12)
      pad.draw()
      return
    end
    local key = not a.ready and st.key
    local isPart = key and G.MODS.LIST[key] ~= nil
    local tuning = key == "kart" or isPart and key ~= "chute"      -- der Schirm aendert diese Werte nicht
    drawFigure(a, L, tuning and L.small or L.fig, key, now)
    if not L.small or tuning then G.MODS.drawStats(a.kart, G.OUTFIT.mods(a.look), L.stats.x, L.stats.y, L.stats.w, L.stats.h, L.stats.w > 80 and 6 or 5) end
    if L.info and isPart then drawPart(a, key, L.info) end
    if a.ready then drawReady(a, L, count) return end
    local active, list = isActive(a.p), rows(st)
    local first = firstRow(L, list, indexOf(list, key))
    for k = 1, L.show do drawRow(a, list[first + k - 1], rowRect(L, k), active and key == list[first + k - 1]) end
    if L.rail then
      local r, part = L.rail, L.rail.h / #list
      KIT.panel(r.x, r.y, r.w, r.h, 2, KIT.INK, 170)
      KIT.panel(r.x, r.y + (first - 1) * part, r.w, L.show * part, 2, KIT.WHITE)
    end
    KIT.button(L.btn, st.more and "Zurück" or "Fertig", 11, st.more and KIT.CARD or KIT.YELLOW, st.more and KIT.INK or KIT.AMBER_DK, st.more and KIT.WHITE or KIT.INK, frameOf(a, active and key == READY))
  end

  --- Was man ausser Figur und Kart noch wissen will, um sich anzupassen: Team und alle Teile, die nicht Serie sind
  local function details(a)
    local out, mods = {}, G.OUTFIT.mods(a.look)
    local teams = G.PARTY.teamChoices()
    if teams > 0 then out[1] = (a.team or 0) <= teams and G.PARTY.TEAMS[a.team] or "Team offen" end
    for _, key in ipairs(G.MODS.KEYS) do if mods[key] > 1 then out[#out + 1] = G.MODS.LIST[key][mods[key]].name end end
    if #out == 0 then out[1] = "alles Serie" end
    return out
  end

  local function drawCard(a, r, now)
    local c, tw = KIT.SLOT[a.slot], r.w - 36
    KIT.panel(r.x, r.y, r.w, r.h, 7, c.dark)
    KIT.panel(r.x, r.y, r.w, 13, 7, c.fill)
    KIT.head(a.drv, r.x + 3, r.y + 3, 28)
    KIT.title(r.x + 33, r.y + 3, KIT.fit(nameOf(a), 7.5, tw - 11), 7.5, KIT.WHITE, c.dark)
    KIT.text(r.x + 33, r.y + 15, KIT.fit(KIT.name(G.KARTS[a.kart].name), 6.5, tw), 6.5, KIT.WHITE)
    local list = details(a)
    KIT.text(r.x + 33, r.y + 24.5, KIT.fit(list[math.floor(now / 1.8) % #list + 1], 6.5, tw), 6.5, KIT.YELLOW)
    if a.ready then KIT.mark(r.x + r.w - 12, r.y + 2, 9, true) else KIT.title(r.x + r.w - 5, r.y + 1, "...", 7.5, KIT.WHITE, nil, 1) end
  end

  --- Leiste mit allen Plaetzen. Wo kein Mensch sitzt, schaltet der Gastgeber Spieler / KI / Aus.
  local function drawPlaces(now)
    local at = {}
    for _, a in ipairs(SEATS.people()) do at[a.slot] = a end
    for s = 1, 6 do
      local r, a = placeRect(s), at[s]
      if a then drawCard(a, r, now)
      elseif MP.role == "host" then
        local on, kind = s == place and (MP.mpFocus or 1) < G.LOBBY.TAB, MP.place(s)
        if on then KIT.ring(r, { KIT.SLOT[1].fill }) end
        KIT.panel(r.x, r.y, r.w, r.h, 7, KIT.INK, on and 255 or 150)
        local col, mid = kind == 2 and not on and KIT.SOFT or KIT.WHITE, r.y + r.h / 2
        KIT.title(r.x + 8, mid - 4, tostring(s), 8, KIT.SOFT)
        KIT.title(r.x + r.w / 2 + 2, mid - 4, MP.PLACES[kind] .. (kind == 1 and " frei" or ""), 8, col, nil, 0.5)
        KIT.title(r.x + r.w - 7, mid - 5, "›", 10, col, nil, 1)
      end
    end
  end

  function SEATS.draw(now)
    local list, ready, humans = areas(), readyCount()
    drawPlaces(now)
    local count = humans < 2 and "Weitere Spieler können noch dazukommen" or ready < humans and ready .. " von " .. humans .. " sind fertig" or "Alle sind fertig"
    for i, a in ipairs(list) do drawArea(a, layout(i, #list, #rows(state(a.p))), #list, now, count) end
    if canGo() then
      KIT.button(NEXT, (isActive(me) and G.IN.hint("A  ", "Enter  ", "") or "") .. (MP.partyRoom and "Weiter: Teams ›" or "Weiter zum Rennen ›"), 15, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, myFrame())
    end

    local info
    if canGo() and ready < humans then info = ready .. " von " .. humans .. " sind fertig. Die anderen können in Ruhe weiter wählen"
    elseif MP.role == "host" then info = MP.partyRoom and "Mitspielen: am anderen Gerät „Pfotenparty“, dann „Party beitreten“" or "Mitspielen: am anderen Gerät „Gemeinsam“ wählen und beitreten"
    elseif ready >= humans then info = "Alle sind fertig, gleich geht es los"
    elseif MP.partyRoom then info = humans .. " Spieler in der Party"      -- die Strecke entscheidet sich erst spaeter
    else info = humans .. " Spieler  ·  " .. KIT.name(G.gameMode == "gp" and G.getGpCup(G.selGpCup).name or G.TRACKS[G.trackIdx].name) end
    if G.pad2Hint and not (canGo() and ready < humans) and (#G.extraSeats() > 0 or G.pad2Waiting or math.floor(now / 5) % 2 == 1) then info = G.pad2Hint end
    KIT.text(12, 314, KIT.fit(info, 7.5, 516), 7.5, KIT.WHITE)
  end
end
