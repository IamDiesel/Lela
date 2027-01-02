-- Lola-Kart 3D · Controller an diesem Geraet: wiedererkennen, Fahrern zuweisen, Tasten nach eigenem Profil
--
-- Die App meldet jeden angeschlossenen Controller einzeln (input.pad_raw, input.pad_info). Hier wird daraus, was Fahrer 1
-- ueber input.left(), input.pad() usw. liest und die weiteren Fahrer ueber input.pad2(n). Das uebrige Spiel merkt davon
-- nichts. Ohne diese Schnittstelle (Tab5, alte App) bleibt alles wie es war, PADS.on ist dann false.
--
--   PADS.list()              alle Eingaben: { id, name, kind = "pad"|"touch", connected, driver = 1..6 oder nil }
--   PADS.assign(id, fahrer)  zuweisen; hat der Fahrer schon eine Eingabe, tauschen die beiden. false = geht nicht
--   PADS.release(id)         Eingabe freigeben
--   PADS.has(fahrer)         hat er eine Eingabe?   PADS.moveUp(von, s)  Fahrer 1 geht, ein anderer rueckt nach
--   PADS.touchDriver()       Fahrer, der mit Touch und Neigung spielt, nil = Tippen bedient nur Menues
--   PADS.touchMay()          darf jemand per Touch mitspielen? Nicht mit eingebauten Tasten, nicht am Gastgeber mit Fernseher
--   PADS.lost(fahrer)        ist sein Controller gerade weg?
--   PADS.bits(fahrer)        Tasten eines Fahrers, Aufbau wie input.pad2(), je nach Lage umgelegt, siehe PADS.mode
--   PADS.mode(spiel)         was seine Tasten gerade bedienen: "menu", "race" oder "mini". spiel = G oder das Spiel eines Sitzes
--   PADS.onFree(eintrag)     (selbst setzen) Taste an einem freien Controller. true = verbraucht, der Druck zaehlt sonst nirgends
--   PADS.onEvent(art, eintrag)  (selbst setzen) art = "lost" oder "back"
--   PADS.nameOf(fahrer)      Anzeigename seiner Eingabe: eigener Name, sonst Modell, sonst "Touch"
--   PADS.ownName(fahrer)     nur der selbst eingetippte Name, sonst nil
--   PADS.known()             alle je verbundenen Controller, auch die gerade nicht da sind (fuer render/pad_page.lua)
--   PADS.edges()             was gerade neu gedrueckt wurde, je Controller, mit oder ohne Fahrer
--   PADS.setName(id, text), PADS.profile(id), PADS.learn(id, fn)          Profil, siehe unten
--   PADS.setLabel(id, label), PADS.put(...), PADS.clear(...), PADS.reset(id)   Profil aendern
--   PADS.keyFor(aufgabe, fahrer)  Beschriftung der ersten Taste fuer "gas", "drift", "jump" usw. (PADS.JOBS), fuer Hinweise.
--                            nil = der Fahrer hat dafuer keine Taste
--   PADS.driverOf(platz)     welcher Fahrer an diesem Geraet sitzt auf dem Platz? nil = keiner
--
-- Touch ist eine Eingabe wie ein Controller. Ohne Controller gehoert sie Fahrer 1, sein erster Tastendruck loest sie ab.
-- Mit PADS.assign("touch", n) bleibt sie im Raum fest bei Fahrer n.
return function(G)
  local PADS = { on = input.pad_raw ~= nil }
  G.PADS = PADS
  PADS.KEYS = { "A", "B", "X", "Y", "L1", "R1", "L2", "R2" }

  -- Aufgaben im Rennen und in den Minispielen. bit: So liest das Spiel sie, gleich mit welcher Taste sie geloest wurden.
  -- keys: Tasten ab Werk (0 bis 7 wie in PADS.KEYS), hoechstens zwei. must: braucht immer mindestens eine Taste.
  PADS.JOBS = {
    race = {
      { id = "gas",   name = "Gas",             bit = 1,  keys = { 0, 7 }, must = true },
      { id = "brake", name = "Bremse",          bit = 2,  keys = { 1 } },
      { id = "drift", name = "Drift und Hüpfen", bit = 32, keys = { 5 }, must = true },
      { id = "item",  name = "Item benutzen",   bit = 4,  keys = { 2, 4 } },
      { id = "miau",  name = "Miau, Tür öffnen", bit = 8, keys = { 6, 3 } },
    },
    mini = {
      { id = "jump",  name = "Springen, Aktion", bit = 1, keys = { 5, 0 }, must = true },
      { id = "hit1",  name = "Angriff 1",       bit = 4,  keys = { 2 } },
      { id = "hit2",  name = "Angriff 2",       bit = 8,  keys = { 3 } },
      { id = "guard", name = "Block",           bit = 2,  keys = { 1, 6 } },
    },
  }
  local JOB = {}                                  -- Aufgabe -> { Block, Nummer }
  for block, list in pairs(PADS.JOBS) do for i, j in ipairs(list) do JOB[j.id] = { block, i } end end

  function PADS.driverOf(slot)
    if slot == G.MP.localSlot() then return 1 end
    for _, s in ipairs(G.extraSeats and G.extraSeats() or {}) do if s.game.MP.slot == slot then return s.no + 1 end end
  end

  if not PADS.on then
    function PADS.list() return {} end
    function PADS.assign() return false end
    function PADS.release() end
    function PADS.touchDriver() return 1 end
    function PADS.touchMay() return true end
    function PADS.lost() return false end
    function PADS.poll() end
    function PADS.bits() return 0 end
    function PADS.known() return {} end
    function PADS.edges() return {} end
    function PADS.nameOf() return "Touch" end
    function PADS.ownName() end
    function PADS.keyFor(job) return PADS.KEYS[PADS.JOBS[JOB[job][1]][JOB[job][2]].keys[1] + 1] end
    return
  end

  local real, MAX = input, 6                      -- so viele Controller und Fahrer
  -- Bits wie bei input.pad2(), siehe MainActivity.java
  local A, B, X, Y, L1, R1, L2, R2 = 1, 2, 4, 8, 16, 32, 64, 128
  local LEFT, RIGHT, UP, DOWN, START, BACK, PRESENT = 1 << 8, 1 << 9, 1 << 10, 1 << 11, 1 << 12, 1 << 13, 1 << 14
  local BUTTONS, KEYS = 0xFF | START | BACK, 0x3FFF
  local AXIS_REST = PRESENT | 127 << 15
  local JUMP, ITEM = A | R1 | R2, L1 | L2 | X | Y

  local pads = {}
  for i = 1, MAX do pads[i] = { raw = 0, menu = 0, out = 0, skip = 0, mode = "menu" } end
  local touchAt = nil                             -- dieser Fahrer hat Touch fest gewaehlt
  local BUILT_IN = "eingebaut"                    -- Kennung der eingebauten Tasten, siehe MainActivity.java
  local handheld = false                          -- mit den eingebauten Tasten wurde schon gespielt (RG)
  local cur, prev = { menu = 0, out = 0 }, { menu = 0, out = 0 }       -- Fahrer 1, dieses und voriges Bild
  local legacy = true                             -- Tastatur, Fernbedienung im Browser: kommt nicht von einem Controller

  -- ===== Tastenprofile =====
  -- label[i] = Taste, die der Controller meldet, wenn man die mit Beschriftung i drueckt (0 bis 7 = A B X Y L1 R1 L2 R2).
  -- race, mini: Aufgaben je Taste. map[taste] = (Aufgabe - 1) * 2 + Feld, Feld 1 oder 2, 0 = die Taste tut nichts. So kann eine
  -- Taste nie zwei Aufgaben haben. In Menues bleibt A immer Auswaehlen, B Zurueck.
  -- Gespeichert werden nur 32-Bit-Zahlen (game.save_kv): label mit drei Bit je Taste, race und mini zur Basis 11.
  local PLAIN = "01234567"
  -- Nintendo: Android benennt die Tasten nach ihrer Lage wie bei Xbox. Die mit A beschriftete meldet B, X meldet Y.
  local MAKER = { ["057e"] = "10324567" }
  local known = {}

  local function valid(map)
    if #map ~= 8 then return false end
    for i = 0, 7 do if not map:find(tostring(i), 1, true) then return false end end
    return true
  end

  local function load(key, default)
    local map = string.format("%08o", game.load_kv(key, tonumber(default, 8)))
    return valid(map) and map or default
  end

  local function factoryMap(block)
    local map = {}
    for k = 0, 7 do map[k] = 0 end
    for i, j in ipairs(PADS.JOBS[block]) do for f, k in ipairs(j.keys) do map[k] = (i - 1) * 2 + f end end
    return map
  end

  local function packMap(map)
    local v = 0
    for k = 7, 0, -1 do v = v * 11 + map[k] end
    return v
  end

  --- Taste in Feld f der Aufgabe Nummer i, nil = leer
  local function keyAt(map, i, f)
    for k = 0, 7 do if map[k] == (i - 1) * 2 + f then return k end end
  end

  --- nil, wenn die Zahl keine brauchbare Belegung ist
  local function unpackMap(v, block)
    if v < 0 then return nil end
    local map, seen = {}, {}
    for k = 0, 7 do
      local c = v % 11
      map[k], v = c, v // 11
      if c > 2 * #PADS.JOBS[block] or (c > 0 and seen[c]) then return nil end
      seen[c] = true
    end
    for i, j in ipairs(PADS.JOBS[block]) do if j.must and not keyAt(map, i, 1) and not keyAt(map, i, 2) then return nil end end
    return map
  end

  --- Belegung aus dem Format bis App 60 uebernehmen: race[i] war die Beschriftung, die im Rennen die Aufgabe von Taste i hatte
  local function oldRace(id)
    local race = load("padr_" .. id, PLAIN)
    local plain, map = factoryMap("race"), {}
    plain[3], plain[6] = 9, 4                     -- damals ab Werk: Miau nur auf Y, L2 bremste
    for i = 0, 7 do map[race:byte(i + 1) - 48] = plain[i] end
    return map
  end

  --- Beschriftung ab Werk
  function PADS.factory(id) return MAKER[id:sub(1, 4)] or PLAIN end

  --- Bis App 95 bremste L2 ab Werk. Liegt es noch auf seinem alten Platz, oeffnet es jetzt Tueren, die bisherige Miau-Taste
  --- bleibt als zweite. Nichts aendert sich, wenn die Bremse sonst keine Taste haette oder Miau schon zwei hat.
  local BRAKE, MIAU = JOB.brake[2], JOB.miau[2]
  local function moveL2(map)
    local second = keyAt(map, MIAU, 1)
    if map[6] ~= BRAKE * 2 or not keyAt(map, BRAKE, 1) or second and keyAt(map, MIAU, 2) then return map end
    if second then map[second] = MIAU * 2 end
    map[6] = MIAU * 2 - 1
    return map
  end

  --- padh_ = Belegung seit App 96, da ist alles so gewollt. padg_ und padr_ sind aelter.
  local function savedRace(id)
    return unpackMap(game.load_kv("padh_" .. id, -1), "race")
      or moveL2(unpackMap(game.load_kv("padg_" .. id, -1), "race") or oldRace(id))
  end

  local function recall(id)
    if known[id] then return known[id] end
    known[id] = { label = load("padl_" .. id, PADS.factory(id)), own = G.NAMES.fetch("padn_" .. id),
      race = savedRace(id),
      mini = unpackMap(game.load_kv("padm_" .. id, -1), "mini") or factoryMap("mini") }
    return known[id]
  end

  -- ===== Welche Controller kennt dieses Geraet? =====
  -- Die Kennung "057e-42479e4d512a" steht als drei Zahlen im Spielstand. Der Platz in dieser Liste bleibt, damit von zwei
  -- gleichen Controllern immer derselbe "2" heisst.
  local BOOK = 8
  local MODEL = { ["057e"] = "Nintendo Controller", ["045e"] = "Xbox Controller", ["054c"] = "PlayStation Controller", ["2dc8"] = "8BitDo Controller" }
  local book, device = {}, {}                     -- Kennungen je Platz; Name, den das Geraet meldet

  for i = 1, BOOK do
    local a = game.load_kv("padk" .. i .. "a", -1)
    if a >= 0 then book[i] = string.format("%04x-%06x%06x", a, game.load_kv("padk" .. i .. "b", 0), game.load_kv("padk" .. i .. "c", 0)) end
  end

  local function here(id) for _, p in ipairs(pads) do if p.id == id then return p end end end

  local function enter(id, name)
    device[id] = name
    for i = 1, BOOK do if book[i] == id then return end end
    local at
    for i = 1, BOOK do if not book[i] then at = at or i end end
    for i = 1, BOOK do                            -- voll: einen ohne eigenen Namen vergessen, der nicht da ist
      if not at and not here(book[i]) and recall(book[i]).own == "" then at = i end
    end
    if not at then return end
    book[at] = id
    local v, hi, lo = id:match("^(%x%x%x%x)%-(%x%x%x%x%x%x)(%x%x%x%x%x%x)$")
    if not v then return end                      -- eingebaute Tasten: stehen nur da, solange das Spiel laeuft
    game.save_kv("padk" .. at .. "a", tonumber(v, 16))
    game.save_kv("padk" .. at .. "b", tonumber(hi, 16))
    game.save_kv("padk" .. at .. "c", tonumber(lo, 16))
  end

  local function modelOf(id) return MODEL[id:sub(1, 4)] or device[id] or "Controller" end

  --- Eigener Name, sonst Modell, bei mehreren gleichen durchnummeriert
  local function nameFor(id)
    local own = recall(id).own
    if own ~= "" then return own end
    local model, n = modelOf(id), 0
    for i = 1, BOOK do
      if book[i] and modelOf(book[i]) == model then
        n = n + 1
        if book[i] == id then break end
      end
    end
    return n > 1 and model .. " " .. n or model
  end

  --- { id, name, own = eigener Name oder "", model, connected, driver, pressed }, verbundene zuerst
  function PADS.known()
    local out = {}
    for pass = 1, 2 do
      for i = 1, BOOK do
        local p = book[i] and here(book[i])
        local on = p ~= nil and p.connected == true
        if book[i] and on == (pass == 1) then
          out[#out + 1] = { id = book[i], name = nameFor(book[i]), own = recall(book[i]).own, model = modelOf(book[i]), connected = on,
            driver = p and p.driver, pressed = on and p.raw & KEYS ~= 0 }
        end
      end
    end
    return out
  end

  function PADS.setName(id, text)
    recall(id).own = G.NAMES.store("padn_" .. id, text)
  end

  --- Tasten 0 bis 7 umordnen, der Rest (Kreuz, Start, Achse) bleibt
  local function remap(bits, map)
    if map == PLAIN then return bits end
    local out = bits & ~0xFF
    for i = 0, 7 do if bits >> (map:byte(i + 1) - 48) & 1 == 1 then out = out | 1 << i end end
    return out
  end

  --- Aus Tasten werden Aufgaben: jede geloeste Aufgabe setzt ihr Bit. Kreuz, Start und Achse bleiben.
  local function solve(bits, block, map)
    local out = bits & ~0xFF
    for k = 0, 7 do
      if bits >> k & 1 == 1 and map[k] > 0 then out = out | PADS.JOBS[block][(map[k] + 1) // 2].bit end
    end
    return out
  end

  --- { label, race, mini } eines Controllers, nil = in dieser Sitzung noch nicht gesehen
  function PADS.profile(id) return known[id] end

  local function save(id)
    local k = known[id]
    game.save_kv("padl_" .. id, tonumber(k.label, 8))
    game.save_kv("padh_" .. id, packMap(k.race))
    game.save_kv("padm_" .. id, packMap(k.mini))
    for _, p in ipairs(pads) do if p.id == id then p.mute = true end end      -- die Taste ist gerade noch unten
  end

  --- Beschriftung merken: jede Taste genau einmal
  function PADS.setLabel(id, label)
    if not known[id] or not valid(label) then return false end
    known[id].label = label
    save(id)
    return true
  end

  --- Beschriftung der Taste in Feld f (1 oder 2) der Aufgabe Nummer i, nil = leer
  function PADS.keyOf(id, block, i, f)
    local k = known[id] and keyAt(known[id][block], i, f)
    return k and PADS.KEYS[k + 1]
  end

  --- Hat Aufgabe i ohne Taste k keine mehr, obwohl sie eine braucht?
  local function lastOne(map, block, i, k)
    if not PADS.JOBS[block][i].must then return false end
    for n = 0, 7 do if n ~= k and map[n] > 0 and (map[n] + 1) // 2 == i then return false end end
    return true
  end

  --- Taste mit der Beschriftung k (0 bis 7) in Feld f der Aufgabe i legen. Liefert, was daraus wurde, dazu die andere Aufgabe:
  -- "ok", "same" = lag dort schon, "taken" = gehoert einer anderen Aufgabe (mit move = true zieht sie um, ihr altes Feld wird
  -- leer), "last" = die andere Aufgabe braucht sie. Von selbst bekommt keine Aufgabe eine Taste.
  function PADS.put(id, block, i, f, k, move)
    local map = known[id][block]
    local had = map[k] > 0 and (map[k] + 1) // 2 or nil
    if had == i then return "same", PADS.JOBS[block][i] end
    if had and lastOne(map, block, had, k) then return "last", PADS.JOBS[block][had] end
    if had and not move then return "taken", PADS.JOBS[block][had] end
    local old = keyAt(map, i, f)
    if old then map[old] = 0 end
    map[k] = (i - 1) * 2 + f
    save(id)
    return "ok"
  end

  --- Feld leeren: "ok", "empty" = war schon leer, "last" = die Aufgabe braucht die Taste
  function PADS.clear(id, block, i, f)
    local map = known[id][block]
    local k = keyAt(map, i, f)
    if not k then return "empty" end
    if lastOne(map, block, i, k) then return "last", PADS.JOBS[block][i] end
    map[k] = 0
    save(id)
    return "ok"
  end

  function PADS.reset(id)
    local k = known[id]
    if not k then return end
    k.label, k.race, k.mini = PADS.factory(id), factoryMap("race"), factoryMap("mini")
    save(id)
  end

  --- Weicht etwas von der Belegung ab Werk ab?
  function PADS.changed(id)
    local k = known[id]
    return k ~= nil and (k.label ~= PADS.factory(id) or packMap(k.race) ~= packMap(factoryMap("race")) or packMap(k.mini) ~= packMap(factoryMap("mini")))
  end

  --- Naechste Taste dieses Controllers an fn(nummer) melden, so wie er sie selbst nennt (0 bis 7). fn = nil bricht ab.
  local learning
  function PADS.learn(id, fn) learning = fn and { id = id, fn = fn } or nil end

  -- ===== Zuweisung =====

  local function entry(p) return { id = p.id, name = nameFor(p.id), kind = "pad", connected = p.connected, driver = p.driver } end
  local function byId(id) for _, p in ipairs(pads) do if p.id and p.id == id then return p end end end
  local function holder(driver, needConnected)
    for _, p in ipairs(pads) do if p.id and p.driver == driver and (p.connected or not needConnected) then return p end end
  end

  --- Haengt dieser Gastgeber am Fernseher? Dann zeigt das Handy dasselbe Bild und Touch bedient nur Menues.
  local function hostOnTv()
    return G.MP.role == "host" and G.TVSOUND.connected()
  end

  function PADS.touchMay() return not handheld and not hostOnTv() end

  function PADS.touchDriver()
    if touchAt then return touchAt end
    return not handheld and not holder(1) and 1 or nil
  end

  function PADS.lost(driver)
    local p = holder(driver)
    return p ~= nil and not p.connected
  end

  function PADS.list()
    local out = { { id = "touch", name = "Touch", kind = "touch", connected = true, driver = PADS.touchDriver() } }
    for _, p in ipairs(pads) do if p.id then out[#out + 1] = entry(p) end end
    return out
  end

  function PADS.nameOf(driver)
    local p = holder(driver)
    return p and nameFor(p.id) or "Touch"
  end

  function PADS.ownName(driver)
    local p = holder(driver)
    local own = p and recall(p.id).own or ""
    return own ~= "" and own or nil
  end

  function PADS.keyFor(job, driver)
    local block, i = JOB[job][1], JOB[job][2]
    local p = holder(driver or 1)
    if not p then return PADS.KEYS[PADS.JOBS[block][i].keys[1] + 1] end
    return PADS.keyOf(p.id, block, i, 1) or PADS.keyOf(p.id, block, i, 2)
  end

  function PADS.assign(id, driver)
    if id == "touch" then
      if not driver or not PADS.touchMay() then return false end
      local p = holder(driver)
      if p then p.driver, p.mute = nil, true end
      touchAt = driver
      return true
    end
    local p = byId(id)
    if not p or not driver or driver < 1 or driver > MAX then return false end
    if p.driver == driver then return true end
    local other, from = holder(driver), p.driver
    if other then other.driver, other.mute = from, true end
    p.driver, p.mute = driver, true
    if touchAt == driver then touchAt = from end
    return true
  end

  --- Hat dieser Fahrer eine Eingabe?
  function PADS.has(driver) return touchAt == driver or holder(driver) ~= nil end

  --- Fahrer 1 steigt aus, der Fahrer from rueckt mit seiner Eingabe nach. Die alte Eingabe ist frei, aber sec Sekunden gesperrt.
  function PADS.moveUp(from, sec)
    local old, new = holder(1), holder(from)
    if old then old.driver, old.mute, old.lockTill = nil, true, game.time() + sec end
    if touchAt == 1 then touchAt = nil end
    if new then new.driver, new.mute = 1, true elseif touchAt == from then touchAt = 1 end
  end

  function PADS.release(id)
    if id == "touch" then touchAt = nil return end
    local p = byId(id)
    if p then p.driver, p.mute = nil, true end
  end

  local function inRoom() return G.MP.role == "host" or G.MP.role == "client" end

  --- Taste an einem Controller ohne Fahrer: Er bekommt den ersten Fahrer ohne Eingabe. Das ist auch Fahrer 1, wenn bisher
  -- nur getippt wurde und niemand Touch fest gewaehlt hat.
  local function claim(p, pressed)
    if p.lockTill and game.time() < p.lockTill then return end
    if inRoom() and G.NAMEPAD and G.NAMEPAD.forAll() then return end         -- bedient gerade nur die Controller-Seite
    if PADS.onFree and pressed & BUTTONS == 0 then return end        -- Kreuz und Stick zaehlen dort nicht als Beitritt
    if PADS.onFree and PADS.onFree(entry(p)) then p.mute = true return end
    if p.driver then return end                   -- onFree hat ihn zugewiesen
    for d = 1, MAX do
      if d ~= touchAt and not holder(d) then p.driver = d return end
    end
  end

  -- ===== Wofuer gelten die Tasten gerade? =====

  --- g = G oder das Spiel eines Sitzes. Minispiele in der Party, am Tor und beim Ueben: "mini". Rennen: "race". Sonst "menu".
  function PADS.mode(g)
    -- Optionen und Einstellseite bedient nur Fahrer 1, in einem WLAN-Rennen fahren die anderen derweil weiter
    if g == G and (G.MP.paused or G.MP.menuQuitConfirm or G.NAMEPAD and G.NAMEPAD.on) then return "menu" end
    local def = g.PARTY and g.PARTY.playing and g.PARTY.playing()
    if def then return def.letters and "menu" or "mini" end      -- letters: Es zaehlt, was auf der Taste steht
    local s = g.state
    return (s == "race" or s == "countdown" or s == "intro") and "race" or "menu"
  end

  --- Spiel, in dem dieser Fahrer faehrt, nil = noch keines
  local function gameOf(driver)
    if driver == 1 then return G end
    for _, s in ipairs(G.extraSeats and G.extraSeats() or {}) do if s.no + 1 == driver then return s.game end end
  end

  local function modeOf(driver)
    local g = gameOf(driver)
    return g and PADS.mode(g) or "menu"
  end

  -- ===== Einmal je Bild =====

  local function axisOf(bits) return bits & PRESENT ~= 0 and ((bits >> 15) & 0xFF) / 127.0 - 1.0 or 0 end
  local TRACE = game.load_module("core/pad_trace.lua")(G)
  local function busy(bits) return bits & KEYS ~= 0 or math.abs(axisOf(bits)) > 0.1 end

  function PADS.poll()
    local active = false
    if not inRoom() then touchAt = nil end
    for i, p in ipairs(pads) do
      local raw, was = real.pad_raw(i), p.raw
      local id, name = real.pad_info(i)
      if id ~= "" and id ~= p.id then             -- neuer Controller auf diesem Platz
        p.id, p.driver, p.connected, was = id, nil, false, 0
        p.keys = recall(id)
        enter(id, name)
      end
      if p.id then
        local here = raw & PRESENT ~= 0
        if here ~= p.connected then
          p.connected = here
          if p.driver and PADS.onEvent then PADS.onEvent(here and "back" or "lost", entry(p)) end
        end
        active = active or busy(raw) or busy(was)
        handheld = handheld or p.id == BUILT_IN and raw & KEYS ~= 0
        local pressed = raw & ~was & KEYS
        if learning and learning.id == p.id and not p.mute and pressed & 0xFF ~= 0 then
          local fn, n = learning.fn, 0
          while pressed >> n & 1 == 0 do n = n + 1 end
          learning, p.mute = nil, true
          fn(n)
        end
        p.raw = raw
        if p.mute and raw & KEYS == 0 then p.mute = false end
        if not p.mute and (pressed ~= 0 or math.abs(axisOf(raw)) > 0.5) then
          -- Ausserhalb eines Raums fuehrt Fahrer 1; faellt sein Controller weg, uebernimmt, wer als Naechster drueckt
          if not inRoom() and p.driver ~= 1 and not holder(1, true) then
            local gone = holder(1)
            if gone then gone.driver = nil end
            p.driver = 1
          elseif not p.driver then claim(p, pressed) end
        end
        local bits = p.mute and (here and AXIS_REST or 0) or raw
        p.menuWas = p.menu
        p.menu = remap(bits, p.keys.label)
        local mode = p.driver and modeOf(p.driver) or "menu"
        -- Wer vom Minispiel oder Menue ins Rennen kommt, gibt mit einer noch gehaltenen Taste Gas oder bremst, mehr nicht
        if mode ~= p.mode then p.mode, p.skip = mode, mode == "race" and 0xFF or 0 end
        p.skip = p.skip & p.menu
        if mode == "menu" then p.out = p.menu
        else
          p.out = solve(p.menu, mode, p.keys[mode])
          if p.skip ~= 0 then p.out = p.out & ~(solve(p.skip, mode, p.keys[mode]) & (4 | 8 | 32)) end
        end
        if p.driver then TRACE.watch(p, gameOf(p.driver), solve(remap(raw, p.keys.label), "race", p.keys.race) & 32 ~= 0, axisOf(raw)) end
      end
    end
    legacy = not active
    prev, cur = cur, prev
    local p = holder(1)
    cur.menu, cur.out, cur.mode = p and p.menu or 0, p and p.out or 0, p and p.mode or "menu"
    local menu = cur.mode == "menu"
    cur.jump = cur.out & (menu and JUMP or cur.mode == "race" and R1 or 0) ~= 0
    cur.item = cur.out & (menu and ITEM or cur.mode == "race" and X or 0) ~= 0
  end

  --- Neue Tastendruecke dieses Bildes: { { id, driver, dir = "l"|"r"|"u"|"d" oder nil, ok, back, more }, ... }, Stick zaehlt als Kreuz.
  -- Fuer Seiten, die jeder Controller bedienen darf, auch einer, der gerade nicht mitspielt (render/pad_page.lua).
  function PADS.edges()
    local out = {}
    for _, p in ipairs(pads) do
      if p.connected then
        local was, ax, axWas = p.menuWas or 0, axisOf(p.menu), axisOf(p.menuWas or 0)
        local new = p.menu & ~was
        local dir = (new & LEFT ~= 0 or ax < -0.55 and axWas >= -0.55) and "l" or (new & RIGHT ~= 0 or ax > 0.55 and axWas <= 0.55) and "r"
          or new & UP ~= 0 and "u" or new & DOWN ~= 0 and "d" or nil
        if new & KEYS ~= 0 or dir then out[#out + 1] = { id = p.id, driver = p.driver, dir = dir, ok = new & A ~= 0, back = new & (B | BACK) ~= 0, more = new & Y ~= 0 } end
      end
    end
    return out
  end

  function PADS.bits(driver)
    local p = holder(driver)
    return p and p.out or 0
  end

  -- ===== Was Fahrer 1 als input.* sieht =====

  local function held(name, mask)
    local f = real[name]
    return function() return cur.out & mask ~= 0 or (legacy and f() or false) end
  end
  local function edge(name, mask, get, was)
    local f = real[name]
    return function() return (get() & mask ~= 0 and was() & mask == 0) or (legacy and f() or false) end
  end
  local function does(name, field)                -- Drift und Item: im Menue sammeln sie mehrere Tasten
    local f = real[name]
    return function() return cur[field] or (legacy and f() or false) end
  end
  local function starts(name, field)
    local f = real[name]
    return function() return (cur[field] and not prev[field]) or (legacy and f() or false) end
  end
  local function menuNow() return cur.menu end
  local function menuWas() return prev.menu end
  local function usable() for _, p in ipairs(pads) do if p.connected and (p.driver == 1 or not p.driver) then return true end end return false end
  local function anyPad() for _, p in ipairs(pads) do if p.connected then return true end end return false end

  input = setmetatable({
    left = held("left", LEFT), right = held("right", RIGHT), up = held("up", UP), down = held("down", DOWN),
    jump = does("jump", "jump"), drift = does("drift", "jump"), action = does("action", "item"), item = does("item", "item"),
    brake = held("brake", B | DOWN),
    jump_pressed = starts("jump_pressed", "jump"), drift_pressed = starts("drift_pressed", "jump"),
    action_pressed = starts("action_pressed", "item"), item_pressed = starts("item_pressed", "item"),
    drift_released = function() return (prev.jump and not cur.jump) or (legacy and real.drift_released()) end,
    confirm_pressed = edge("confirm_pressed", A, menuNow, menuWas),
    back_pressed = edge("back_pressed", B | BACK, menuNow, menuWas),
    start_pressed = function()
      if cur.menu & START ~= 0 and prev.menu & START == 0 then return true end
      for _, p in ipairs(pads) do if p.connected and p.raw & START ~= 0 then return false end end
      return real.start_pressed()                 -- auch der Menueknopf auf dem Handy
    end,
    pad = function() return cur.out & 0xFF | (legacy and real.pad() or 0) end,
    steer_axis = function()
      local v = axisOf(cur.menu)
      if math.abs(v) > 0.12 then return v end
      return legacy and real.steer_axis() or 0
    end,
    has_gamepad = function() if anyPad() then return touchAt ~= 1 and usable() end return real.has_gamepad() end,
    source = function()
      local s = real.source()
      if s == "keyboard" and legacy and not busy(cur.menu) then return s end
      if not anyPad() then return s end
      return touchAt ~= 1 and usable() and "gamepad" or "touch"
    end,
    pad2 = function(no)
      if not anyPad() then return real.pad2(no) end
      return PADS.bits((no or 1) + 1)
    end,
  }, { __index = real })
end
