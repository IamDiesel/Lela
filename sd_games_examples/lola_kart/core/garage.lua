-- Lola-Kart 3D · Garage: jeder Fahrer hat sein eigenes Fahrzeug in seiner eigenen Farbe
--
-- Was man fuer einen Fahrer einstellt, bleibt fuer diesen Fahrer gespeichert, auch wenn man danach mit einem
-- anderen faehrt. Wer noch nie angefasst wurde, faehrt seinen Vorschlag aus data/drivers.lua (defKart, defCol);
-- ist dieses Fahrzeug noch nicht freigespielt, sein Ersatzfahrzeug (altKart, altCol). Computergegner nehmen
-- dieselbe Garage, man trifft sie auf der Strecke also genau so, wie man sie zuletzt gesehen hat.
--
--   GARAGE.of(d)        Fahrzeug, Farbe von Fahrer d (nur Freigespieltes)
--   GARAGE.select(d)    Fahrer d waehlen und speichern, samt seinem Fahrzeug
--   GARAGE.setKart(k) / GARAGE.setCol(c)   Fahrzeug / Farbe des gewaehlten Fahrers aendern und speichern
--   GARAGE.sync()       G.selKart, G.selKartCol wieder aus der Garage lesen (z. B. nach einem Zuruecksetzen)
--   GARAGE.thumb(d)     Sprites { body, lip, drv } fuer die Fahrerwahl; GARAGE.freeThumbs() gibt sie frei
--   GARAGE.look(key, d, kart, col, skin, code, round, big)   dasselbe fuer eine fremde Zusammenstellung (Raum); round = rundherum,
--                       big = scharfe Bilder in vierfacher Groesse aus sprites/big (Startbild, nur von vorn)
return function(G)
  local GARAGE = {}
  G.GARAGE = GARAGE

  local own = {}            -- [Fahrer] = { kart, col } wie gespeichert, fehlt = noch nie gewaehlt
  local thumbs = {}         -- [Fahrer] = { body, lip, drv, kart, col, skin, mods }

  local function key(d) return "gar" .. d end

  local function kartOk(k) return G.KARTS[k] and ((not G.PROG) or G.PROG.isKartUnlocked(k)) end
  local function colOk(c) return G.KART_COLORS[c] and ((not G.PROG) or G.PROG.isColorUnlocked(c)) end

  function GARAGE.of(d)
    local def, o = G.DRIVERS[d] or G.DRIVERS[1], own[d]
    local kart, col = o and o.kart or def.defKart, o and o.col or def.defCol
    if not kartOk(kart) then kart = def.altKart end
    if not colOk(col) then col = def.altCol or 1 end
    return kart, col
  end

  local function save(d, kart, col)
    own[d] = { kart = kart, col = col }
    game.save_kv(key(d), kart * 100 + col)
  end

  --- Frau Einhorn steht als Nummer 13 zwischen Krachkauz und Frettchen, das Frettchen ist seitdem Nummer 14.
  --- Zieht einmalig um, was unter seiner alten Nummer gespeichert ist. Laeuft vor allem anderen Laden.
  function GARAGE.renumber()
    if game.load_kv("drvorder", 0) >= 1 then return end
    local OLD, NEW = 13, 14
    if game.load_kv("drv", 1) == OLD then game.save_kv("drv", NEW) end
    for _, what in ipairs({ "gar", "mod" }) do
      local v = game.load_kv(what .. OLD, 0)
      if v ~= 0 then game.save_kv(what .. NEW, v); game.save_kv(what .. OLD, 0) end
    end
    local cup, out = math.floor(game.load_kv("cup_d", 0)), 0        -- laufender Cup: sechs Fahrer zu je vier Bit
    for i = 0, 5 do
      local d = cup >> (i * 4) & 15
      out = out | (d == OLD and NEW or d) << (i * 4)
    end
    if out ~= cup then game.save_kv("cup_d", out) end
    game.save_kv("drvorder", 1)
  end

  --- Beim Programmstart, wenn der Fortschritt geladen ist. Uebernimmt die alte gemeinsame Einstellung einmalig.
  function GARAGE.load()
    for d = 1, #G.DRIVERS do
      local v = game.load_kv(key(d), 0)
      local kart, col = math.floor(v / 100), v % 100
      own[d] = (G.KARTS[kart] and G.KART_COLORS[col]) and { kart = kart, col = col } or nil
    end
    local oldKart = game.load_kv("kart", 0)
    if oldKart > 0 and G.KARTS[oldKart] then
      if not own[G.selDriver] then save(G.selDriver, oldKart, G.clamp(game.load_kv("kcol", 2), 1, #G.KART_COLORS)) end
      game.save_kv("kart", 0)
    end
    GARAGE.sync()
  end

  function GARAGE.sync()
    G.selKart, G.selKartCol = GARAGE.of(G.selDriver)
  end

  --- Fahrer uebernehmen, ohne ihn als eigene Wahl zu speichern (WLAN: vom Host zugeteilt).
  function GARAGE.take(d)
    G.selDriver = d
    GARAGE.sync()
    GARAGE.loadDriver()
    GARAGE.loadKart(1, G.selKart, G.selKartCol)
  end

  --- Alle Ansichten des gewaehlten Fahrers laden, verteilt ueber mehrere Bilder (core/loader.lua).
  function GARAGE.loadDriver()
    local d = G.selDriver
    G.LOADER.run("driver", function()
      G.ensureDriverSprites(d, G.getDriverSkinActive(d))
      G.pruneDriverSprites({ [d] = true })
    end)
  end

  --- Kart samt Lack und den Teilen des gewaehlten Fahrers in einen Platz laden; bis es fertig ist, bleibt dort das
  --- bisherige Kart stehen.
  function GARAGE.loadKart(slot, kart, col)
    local cur, code = G.racerKartSpr[slot], G.MODS.code(G.selDriver)
    local name = "kart" .. slot
    if cur and cur.kartIdx == kart and cur.colIdx == col and cur.look == G.KMODS.look(code) and not G.LOADER.busy(name) then return end
    G.LOADER.run(name, function() G.refreshKartSlot(slot, kart, col, code) end)
  end

  function GARAGE.select(d)
    GARAGE.take(d)
    game.save_kv("drv", d)
  end

  --- Platz von Kart k in der Kartauswahl (Bild und Touch): drei je Reihe, die letzte Reihe teilt sich die Breite
  function GARAGE.cell(k)
    local row, col = (k - 1) // 3, (k - 1) % 3
    local inRow = math.min(3, #G.KARTS - row * 3)
    local w = (342 - 4 * inRow) / inRow
    return 282 + col * (w + 4), 53 + row * 22, w, 20
  end

  function GARAGE.setKart(k)
    G.selKart = k
    save(G.selDriver, G.selKart, G.selKartCol)
    GARAGE.loadKart(1, G.selKart, G.selKartCol)
  end

  function GARAGE.setCol(c)
    G.selKartCol = c
    save(G.selDriver, G.selKart, G.selKartCol)
    GARAGE.loadKart(1, G.selKart, G.selKartCol)
  end

  -- ===== Bilder fuer die Fahrerwahl =====

  local ROUND = { "front_turn", "side", "drift", "turn", "soft", "rear" }      -- was ausser vorn zum Drehteller gehoert

  local function freeView(v)
    for _, k in ipairs({ "body", "lip", "drv", "blink" }) do
      if v[k] then gfx.free_sprite(v[k]) end
      v[k] = nil
    end
  end
  local function free(t)
    freeView(t)
    for _, v in pairs(t.views) do freeView(v) end
    if t.old then free(t.old) t.old = nil end
    G.KMODS.close(t.parts)
  end

  -- Eine Ansicht nach `into`: Karosserie und Vorderkante mit Fahrzeugmods, lackiert, und der Fahrer
  local function loadView(t, view, into)
    local suf = view == "rear" and "" or "_" .. view
    local dir = t.big and "sprites/big/" or "sprites/"
    local file, drv = dir .. "body_" .. G.KARTS[t.kart].id .. suf, dir .. "drv_" .. G.DRIVERS[t.d].id
    into.body = gfx.load_sprite(file .. ".png")
    G.LOADER.pause()
    into.lip = gfx.load_sprite(file .. "_lip.png")
    G.LOADER.pause()
    if t.mods > 0 then
      local body, lip = G.KMODS.dressed(t.parts, view, into.body, into.lip, t.big)
      if body then
        gfx.free_sprite(into.body)
        if into.lip then gfx.free_sprite(into.lip) end
        into.body, into.lip = body, lip
      end
    end
    into.body = G.KMODS.paint(into.body, t.col)
    into.lip = G.KMODS.paint(into.lip, t.col)
    G.LOADER.pause()
    into.drv = t.skin and gfx.load_sprite(drv .. G.skinSuffix(t.skin) .. suf .. ".png") or gfx.load_sprite(drv .. suf .. ".png")
    G.LOADER.pause()
  end

  --- Vorderansicht eines Fahrers in einem bestimmten Kart, abgelegt unter `key` (Fahrerwahl: Fahrernummer,
  --- Lobby: Startplatz). Laedt nach und nach (core/loader.lua); bis dahin fehlen Teile.
  --- round: dazu alle Ansichten fuer den Drehteller in t.views, angefangen bei t.at, vollstaendig bei t.done. Bis dahin
  --- haelt t.old das vorige fertige Kart, damit beim Durchschalten keine Luecke entsteht.
  function GARAGE.look(key, d, kart, col, skin, code, round, big)
    local t, mods = thumbs[key], G.KMODS.look(code)
    if t and t.d == d and t.kart == kart and t.col == col and t.skin == skin and t.mods == mods then return t end
    local job, old = "thumb" .. key, nil
    if t then
      G.LOADER.drop(job)
      if round then
        old, t.old = t.done and t or t.old, nil
      end
      if t ~= old then free(t) end
    end
    t = { d = d, kart = kart, col = col, skin = skin, mods = mods, big = big, parts = {}, views = {}, old = old, at = game.time() }
    thumbs[key] = t
    G.LOADER.run(job, function()
      if t.mods > 0 then G.KMODS.open(t.kart, t.mods, t.parts, t.big) end
      loadView(t, "front", t)
      t.blink = G.ANIM.blinkSprite(d, skin, t.big)
      if round then
        for _, view in ipairs(ROUND) do
          t.views[view] = {}
          loadView(t, view, t.views[view])
        end
        t.done = true
        if t.old then free(t.old) t.old = nil end
      end
      G.KMODS.close(t.parts)
    end)
    return t
  end

  --- Fahrer d so, wie er in der Garage steht.
  function GARAGE.thumb(d)
    local kart, col = GARAGE.of(d)
    return GARAGE.look(d, d, kart, col, G.getDriverSkinActive(d), G.MODS.code(d))
  end

  function GARAGE.freeThumbs()
    for d, t in pairs(thumbs) do G.LOADER.drop("thumb" .. d) free(t) thumbs[d] = nil end
  end
end
