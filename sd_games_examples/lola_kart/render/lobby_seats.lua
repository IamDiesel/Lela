-- Lola-Kart 3D · Raum, Bildschirme "Aussehen" und "Mods": jeder Spieler hat seinen eigenen Bereich
--
-- In seinem Bereich dreht sich sein Kart. Daneben stehen die Zeilen zum Aendern und unten "Fertig". Bedienen kann ihn nur
-- der Spieler selbst; der Finger gilt fuer FLOW.finger(). Der Gastgeber zeigt alle Spieler (sein Bild
-- haengt meist am Fernseher), jedes andere Geraet nur seine eigenen.
--
--   SEATS.people()   alle Menschen im Raum nach Platz, siehe unten
--   SEATS.me()       der erste Spieler dieses Geraets, aufgebaut wie die Eintraege aus G.extraSeats()
return function(G)
  local KIT, MP, FLOW = G.KIT, G.MP, G.FLOW
  local SEATS = {}
  G.SEATS = SEATS

  local READY = "ready"                                -- Knopf "Fertig" unter der Liste
  local TOP, BOTTOM, GAP, HEAD, ROW_MIN, ROW_MAX = 34, 272, 8, 18, 15.5, 25
  local ROWS = { [FLOW.LOOK] = { "skin", "name", "kart", "col" }, [FLOW.MODS] = { "motor", "wheels", "tail", "chute", "glider", "fx", "glow", "sticker" } }

  local me = { no = 0, game = G, run = function(fn, ...) return fn(...) end }
  local states = {}                                    -- [Nummer am Geraet] = { key = Zeile, pad = Tastatur, note, noteTill }

  local function rows() return ROWS[MP.lobbyStep] end
  local function indexOf(list, key)
    for i, k in ipairs(list) do if k == key then return i end end
    return #list + 1                                   -- der Knopf unter der Liste
  end

  local function state(p)
    local st = states[p.no]
    if not st or st.game ~= p.game or st.step ~= MP.lobbyStep then
      st = { game = p.game, step = MP.lobbyStep, key = rows()[1] }
      states[p.no] = st
    end
    return st
  end

  --- Zeile key anwaehlen und dem Fernseher melden, falls er an einem anderen Geraet haengt
  local function focus(p, st, key)
    st.key = key
    p.run(function() p.game.FLOW.focus = indexOf(rows(), key); p.game.MP.sendClientCfg() end)
    sfx.play("click")
  end

  function SEATS.me() return me end

  -- ===== Wer sitzt wo =====

  --- Spieler auf Platz s, wie ihn der Raum kennt; nil = frei
  local function known(s)
    if MP.role == "host" then
      local p = MP.peers[s]
      return p and { name = p.name, drv = p.drv, kart = p.kart, col = p.kcol, look = p.look, ready = p.ready or false, team = p.team or 0, focus = p.focus }
    end
    local row = MP.lobbyRows[s]
    return row and row.isHuman and { name = row.name, drv = row.drv, kart = row.kart, col = row.kcol, look = row.look, ready = row.ready, team = row.team } or nil
  end

  --- Alle Menschen im Raum nach Platz: { slot, name, drv, kart, col, look, ready, team, p = Spieler, falls er hier sitzt }.
  --- Bei der Figurenwahl ist drv die Figur unter dem Cursor, solange ready noch fehlt.
  function SEATS.people()
    local here, out = { [MP.localLobbySlot()] = me }, {}
    for _, p in ipairs(G.extraSeats()) do here[p.game.MP.slot] = p end
    for s = 1, 6 do
      local p, a = here[s], nil
      if p then
        local g = p.game                               -- direkt aus seinem Spiel, ohne Umweg uebers Netz
        a = { p = p, name = g.NAMES.mine, drv = g.FLOW.driver(), kart = g.selKart, col = g.selKartCol, look = g.OUTFIT.code(),
          ready = g.MP.ready and g.MP.lobbyStep == MP.lobbyStep, team = g.PARTY.teamPick }
      else a = known(s) end
      if a then a.slot = s; out[#out + 1] = a end
    end
    return out
  end

  --- Die Bereiche auf diesem Bildschirm
  local function areas()
    local out = {}
    for _, a in ipairs(SEATS.people()) do if a.p or MP.role == "host" then out[#out + 1] = a end end
    return out
  end

  local function nameOf(a) return a.name ~= "" and a.name or KIT.name(G.DRIVERS[a.drv].name) end

  -- ===== Aufteilung =====

  --- Bereich i von n und seine Teile: fig (Figur), stats, list, btn, pad; count = Zeilen in der Liste
  local function layout(i, n, count)
    local cols = n == 4 and 2 or math.min(n, 3)
    local lines = math.ceil(n / cols)
    local w, h = (616 - GAP * (cols - 1)) / cols, (BOTTOM - TOP - GAP * (lines - 1)) / lines
    local x, y = 12 + (i - 1) % cols * (w + GAP), TOP + (i - 1) // cols * (h + GAP)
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
  --- Bereich von Spieler p und die Anzahl aller Bereiche
  local function placeOf(p)
    local all = areas()
    for i, a in ipairs(all) do if a.p == p then return layout(i, #all, #rows()), #all end end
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
    p.run(function()
      local hint = g.OUTFIT.cycle(key, dir)
      if hint then st.note, st.noteTill = "Kostüm gibt es für " .. hint, game.time() + 3 end
    end)
    sfx.play("click")
  end

  local PAGE = {}

  function PAGE.enter() states = {} end

  function PAGE.input(p, l, r, u, d, ok, back, more)
    local st, list = state(p), rows()
    local pad = padOf(st, #areas())
    if pad then pad.input(l, r, u, d, ok, back) return true end
    if p.game.MP.ready then return end
    if u or d then
      focus(p, st, list[(indexOf(list, st.key) - 1 + (d and 1 or -1)) % (#list + 1) + 1] or READY)
      return true
    end
    if st.key ~= READY and (l or r or ok) then change(p, st, l and -1 or 1) return true end
    return l or r or more
  end

  function PAGE.touch(x, y)
    local p = FLOW.finger()
    local L, n = placeOf(p)
    if not L or not KIT.inside(L, x, y) then return end
    local st, list, ready = state(p), rows(), p.game.MP.ready
    local pad = padOf(st, n)
    if pad then pad.touch(x, y) return end
    if KIT.inside(L.btn, x, y) then
      if not ready then st.key = READY end
      FLOW.ready(p, not ready)
      return
    end
    if ready then return end
    local first = firstRow(L, list, indexOf(list, st.key))
    for k = 1, L.show do
      local r = rowRect(L, k)
      if KIT.inside(r, x, y) then
        focus(p, st, list[first + k - 1])
        change(p, st, x < r.x + r.w / 2 and -1 or 1)
        return
      end
    end
  end

  -- ===== Zeichnen =====

  local LAYERS = { "body", "drv", "lip" }

  --- Figur im Kart auf dem Drehteller; am Schirm haengt oder zuendet sie, solange Zeile key davon handelt.
  local function drawFigure(a, L, fig, key, now)
    local wear = {}
    G.OUTFIT.wear(wear, a.look, a.drv)
    local t = G.GARAGE.look("lobby" .. a.slot, a.drv, a.kart, a.col, wear.skin, G.OUTFIT.modCode(a.look), true)
    local bob = a.ready and 0 or math.floor(math.sin(now * 5 + a.slot) * 2 + 0.5) / 2      -- wer noch waehlt, wippt
    -- Bis alle Ansichten da sind, dreht sich das vorige Kart weiter. Dauert es laenger, zeigt sich das neue schon von vorn.
    if not t.done and t.old and (now - t.at < 0.25 or not t.drv) then t = t.old end
    if not t.done then G.ANIM.seated(t, fig.cx, fig.by + bob, fig.scale, now, a.slot) return end      -- das erste Kart laedt noch
    G.SHOW.draw({
      what = (key == "chute" or key == "glider") and "glide" or key == "fx" and "turbo" or "turn",
      cx = fig.cx, by = fig.by + bob, scale = fig.scale, now = now, wind = fig.cx - L.x - 4,
      model = G.K3D.on and { kart = G.KARTS[a.kart].id, driver = G.DRIVERS[a.drv].id .. G.skinSuffix(wear.skin),
        col = G.KART_COLORS[a.col].c565, mods = wear.mods } or nil,
      tune = wear.tune, glider = wear.glider, chute = G.KMODS.chuteOf(wear.mods), fx = wear.fx, kart = t.kart,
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
    if key == "name" then return a.name ~= "" and a.name or "eintippen" end
    return G.OUTFIT.describe(key, a)
  end

  local function drawRow(a, key, r, on)
    local c = KIT.SLOT[a.slot]
    if on then KIT.panel(r.x - 1.5, r.y - 1.5, r.w + 3, r.h + 3, 5, KIT.WHITE) end
    KIT.panel(r.x, r.y, r.w, r.h, 4, on and c.fill or KIT.INK, on and 255 or 120)
    local mid = r.y + r.h / 2
    local label = key == "name" and "Name" or G.OUTFIT.label(key)
    local value = valueOf(a, key)
    KIT.text(r.x + 5, mid - 3, label, 6, on and KIT.WHITE or KIT.SOFT)
    local x0 = r.x + 9 + KIT.textWidth(label, 6)
    local x1 = r.x + r.w - 5
    if on and key ~= "name" then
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

  local function drawReady(a, L)
    local cx, mid = L.list.x + L.list.w / 2, (L.list.y + L.btn.y) / 2
    KIT.panel(L.list.x, L.list.y, L.list.w, L.btn.y - L.list.y - 5, 8, KIT.INK, 120)
    KIT.title(cx, mid - 9, "Fertig!", 17, KIT.YELLOW, KIT.INK, 0.5)
    if a.p then KIT.button(L.btn, G.IN.hint("B  Ändern", "Ändern", "Ändern"), 8, KIT.CARD, KIT.INK, KIT.WHITE) end
  end

  local function drawArea(a, L, n, now)
    local c, st, list = KIT.SLOT[a.slot], a.p and state(a.p) or {}, rows()
    KIT.panel(L.x, L.y + 3, L.w, L.h, 10, KIT.INK, 170)
    KIT.panel(L.x, L.y, L.w, L.h, 10, c.dark)
    KIT.panel(L.x, L.y, L.w, HEAD, 9, c.fill)
    local note = st.note and now < st.noteTill and st.note
    local who = KIT.fit(a.p and FLOW.inputName(a.p) or "eigenes Gerät", 6.5, L.w * 0.45)
    KIT.title(L.x + 8, L.y + 4.5, KIT.fit(note or nameOf(a), 9, L.w - 22 - KIT.textWidth(who, 6.5)), 9, KIT.WHITE, c.dark)
    KIT.text(L.x + L.w - 7, L.y + 6, who, 6.5, KIT.WHITE, 1)
    local pad = padOf(st, n)
    if pad then
      pad.drawName(L.x + L.w / 2, L.y + HEAD + 7, 12)
      pad.draw()
      return
    end
    local key = not a.ready and (a.p and st.key or list[a.focus or 1] or READY)      -- fremde Zeile: siehe FLOW.focus
    local isPart = key and G.MODS.LIST[key] ~= nil
    local tuning = key == "kart" or isPart and key ~= "chute"      -- der Schirm aendert diese Werte nicht
    drawFigure(a, L, tuning and L.small or L.fig, key, now)
    if not L.small or tuning then G.MODS.drawStats(a.kart, G.OUTFIT.mods(a.look), L.stats.x, L.stats.y, L.stats.w, L.stats.h, L.stats.w > 80 and 6 or 5) end
    if L.info and isPart then drawPart(a, key, L.info) end
    if a.ready then drawReady(a, L) return end
    local first = firstRow(L, list, indexOf(list, key))
    for k = 1, L.show do drawRow(a, list[first + k - 1], rowRect(L, k), key == list[first + k - 1]) end
    if L.rail then
      local r, part = L.rail, L.rail.h / #list
      KIT.panel(r.x, r.y, r.w, r.h, 2, KIT.INK, 170)
      KIT.panel(r.x, r.y + (first - 1) * part, r.w, L.show * part, 2, KIT.WHITE)
    end
    KIT.button(L.btn, "Fertig", 11, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, key == READY and c.fill)
  end

  function PAGE.draw(now)
    local list = areas()
    for i, a in ipairs(list) do drawArea(a, layout(i, #list, #rows()), #list, now) end
  end

  function PAGE.hint()
    local hint = "Hoch/runter  Zeile   ·   links/rechts  ändern   ·   A  bestätigen   ·   B  zurück"
    if #G.extraSeats() > 0 then return hint end
    return G.IN.hint(hint, "Pfeile  auswählen und ändern   ·   Enter  bestätigen", "Zeile antippen: ändern. Dann „Fertig“")
  end

  FLOW.screen(FLOW.LOOK, PAGE)
  FLOW.screen(FLOW.MODS, PAGE)
end
