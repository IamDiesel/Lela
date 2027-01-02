-- Lola-Kart 3D · Karts mit Fahrer und Fahrzeugmods als echte 3D-Modelle
--
-- Schalter "Karts" in den Grafikoptionen (KV "kart3d"): 0 gemalt, 1 immer einfach, 2 fein. Auf dem Tab5 gibt es ihn nicht
-- (kein FOLK.capable), dort bleibt alles beim gemalten Kart. Jeder Fahrer passt in jedes Kart mit jedem Lack und allen Mods.
-- Ein Modell besteht aus Teilen mit Gelenken. Die Teile werden einmal gebaut und danach je Bild nur noch gestellt:
--   kart3d_kit.lua      Baukasten fuer runde Formen, Umrisslinien und Lagen
--   kart3d_karts.lua    Karosserien, Serienheck, Drehteile und wo was sitzt
--   kart3d_painted.lua  Karosserien, die die Zeichnung des Originals tragen
--   kart3d_mods.lua     Raeder, Lenkrad, Heck und Motor
--   kart3d_drivers.lua  Fahrer und ihre Bewegungen
--   kart3d_skins.lua    Zweitoutfits
--   kart3d_costumes.lua  die zwoelf Kostueme vom Dezember 2026
--   kart3d_repair.lua   Fahrer neben dem Kart bei einer Panne
--   kart3d_tuning.lua   Unterbodenlicht und Aufkleber
--   kart3d_look.lua     Materialien, Schmutz und Ruecklichter
--   kart3d_ground.lua   Hoehe und Neigung des Belags unter dem Kart
--
--   K3D.fits(r)                   steht dieses Kart als Modell im Rennen?
--   K3D.prepareRace()             am Rennstart: alle Teile bauen, Zeichnungen laden
--   K3D.pushAll(...)              im Rennen je Kamera, vor r3d.render(): stellt alle Karts auf
--   K3D.show(o)                   im Menue und Raum: ein Kart freigestellt ins fertige Bild, false solange es noch baut
--   K3D.model(o)                  frei hinstellen: o = { kart, driver, x, y, z, yaw, pitch, roll, steer, spin, now, col, mods, far, ... }
--
-- Masse: Meter der Spielwelt, Boden bei y = 0, Fahrtrichtung +z, rechts +x.
return function(G)
  if not G.FOLK.capable then          -- Tab5: nur leere Aufrufe, die Baukaesten kosten dort sonst Speicher
    local function no() return false end
    G.K3D = { on = false, mode = 0, available = no, init = no, prepareRace = no, pushAll = no, fits = no, shown = no, show = no, prepareFigure = no }
    return
  end
  for _, name in ipairs({ "kit", "karts", "painted", "mods", "drivers", "skins", "figures", "costumes", "repair", "ground", "look", "tuning" }) do game.load_module("render/kart3d_" .. name .. ".lua")(G) end

  local sin, cos, pi, sqrt, floor, min, max, abs, exp = math.sin, math.cos, math.pi, math.sqrt, math.floor, math.min, math.max, math.abs, math.exp
  local atan = math.atan
  local K, KART, MOD, DRV, M3, LOOK = G.K3KIT, G.K3KART, G.K3MOD, G.K3DRV, G.M3, G.K3LOOK
  local TUNING = G.K3TUNE
  local K3D = { on = false, pass = 0, faces = 0, gen = 0 }     -- pass zaehlt die Kamerabilder
  G.K3D = K3D

  local FAR, FAR_FULLHD = 9, 13        -- Gegner ab dieser Entfernung in der einfachen Fassung (ab Full HD sieht man den Unterschied laenger)
  local STILL, STILL_FULLHD = 18, 24   -- ab hier als Standbild: Kart und Fahrer sind nur noch je ein Mesh
  local STILL_COARSE = 16              -- dasselbe in der Stufe einfach
  local NEAR, NEAR_MAX = 6, 2          -- Stufe einfach: nur so viele Gegner bewegen sich ganz, weitere ab dieser Entfernung sind Standbilder
  local FINE_MAX = 2                  -- hoechstens so viele Gegner je Bild in der feinen
  local SIZE = 0.98
  local BESIDE = 2.45                 -- so viele Meter neben der Kartmitte steht der Fahrer bei einer Panne
  local SHADE = 0.36                  -- Kraft der Schatten auf den Modellen
  local ROOM = { 1000, 230000, 230000 }                -- ab hier wird das Mesh-Fach vor dem naechsten Rennen geleert

  -- ===== Teile bauen =====

  local ids, count, used = {}, {}, { 0, 0, 0 }         -- used: Meshes, Punkte, Flaechen im Fach der Karts

  local still                          -- Mesh, in das gerade ein Standbild zusammengesetzt wird, sonst nil
  local slicing = false                -- true: nach jedem gebauten Teil eine Pause (K3D.show baut ueber mehrere Bilder)
  local mute = false                   -- Standbild des Fahrers: das Kart selbst auslassen

  local function store(key, make, lod, born)
    if still then
      K.fine, K.tiny = false, true
      local m = make()
      K.fine, K.tiny = true, false
      return m, 0
    end
    local id = ids[key]
    if id ~= nil then return id, count[key] end
    K.fine = not lod
    local m = make()
    if lod and m then m = K.thin(m, 0.055, 0.09, 0.014) end
    K.fine = true
    id = false
    if m and #m.f > 0 then
      id = r3d.mesh_def(m.v, m.f, K.uvDone(m), true)
      id = id and id > 0 and id or false
      if id and r3d.mesh_coat and key:find("^[katz]") then r3d.mesh_coat(id) end      -- Karosserie und Heck glaenzen wie Lack
      if id then LOOK.dress(id, key, m) end
      if id and born then born(id) end
      if id then used[1], used[2], used[3] = used[1] + 1, used[2] + m.n, used[3] + #m.f // 5 else K3D.full = true end
      count[key] = #m.f // 5
    end
    ids[key] = id
    if slicing then coroutine.yield() end
    return id, count[key] or 0
  end

  local function suffix(lod) return lod and "-" or "+" end
  local driverIds, kartIds = {}, {}                   -- kurze Wege im Rennen: Tabelle Teil -> Mesh

  local function driverPart(id, name, lod) return store("d" .. id .. name .. suffix(lod), function() return DRV.build(id, name) end, lod, r3d.mesh_fur and function(mesh) DRV.fur(mesh, id, name) end) end
  local function kartPart(id, name, col, lod) return store("k" .. id .. name .. suffix(lod) .. col, function() return KART.build(id, name, col) end, lod) end
  local function tailPart(art, col, lod) return store("t" .. art .. suffix(lod) .. col, function() return MOD.tail(col, art) end, lod) end
  local function motorPart(art, col, lod) return store("m" .. art .. suffix(lod) .. col, function() return MOD.motor(col, art) end, lod) end
  local function wheelPart(art, lod) return store("w" .. art .. suffix(lod), function() return MOD.wheel(art) end, lod) end
  local function runnerPart(art, lod) return store("r" .. art .. suffix(lod), function() return KART.runners(art) end, lod) end
  local function steerPart(style, lod) return store("s" .. (style or "") .. suffix(lod), function() return MOD.steering(style) end, lod) end
  --- Einfache Karosserie samt Heck und Motor in einem Stueck
  local function wholePart(id, col, tail, motor)
    return store("a" .. id .. tail .. "," .. motor .. "," .. col, function()
      local spec, m = KART.spec(id), KART.build(id, "shell", col)
      local function lay(p) return p and { 1, 0, 0, 0, 1, 0, 0, 0, 1, p[1], p[2], p[3] } or nil end
      if tail > 1 then K.join(m, MOD.tail(col, tail), lay(spec.tail)) else K.join(m, KART.build(id, "tail", col)) end
      if motor > 1 then K.join(m, MOD.motor(col, motor), lay(spec.motor)) end
      return m
    end, true)
  end
  --- Aufkleber und Leuchtroehren in einem Stueck, hue = Farbton von Zoomies (sonst 0)
  local function tunePart(id, tune, hue)
    return store("z" .. id .. tune.set .. "," .. tune.glow .. "," .. hue, function() return TUNING.build(id, tune, hue) end)
  end
  local function shadowPart() return store("shadow", MOD.shadow) end

  -- ===== Zeichnungen der Fahrer =====

  local art = {}                      -- Fahrer -> Bild
  local function paintOf(id)
    id = DRV.paint(id)                                 -- manche Outfits tragen die Zeichnung der Grundfigur
    if not id then return nil end
    if art[id] == nil then art[id] = gfx.load_sprite("sprites/k3d_" .. id .. ".png") or false end
    return art[id] or nil
  end
  local function dropArt(keep)
    for id, spr in pairs(art) do
      if not keep[id] then
        if spr then gfx.free_sprite(spr) end
        art[id] = nil
      end
    end
  end

  -- ===== Stellen =====

  local size, painted, driver, lod, skin = 1, nil, nil, false, nil

  local meshAt = r3d and r3d.mesh_at
  local function put(id, n, f, spr)
    if not id then return end
    if still then if not mute then K.join(still, id, { table.unpack(f, 1, 12) }, spr ~= nil) end return end
    K3D.faces = K3D.faces + n
    if meshAt then meshAt(id, f, size, SHADE, spr) return end
    local yaw, pitch, roll = K.angles(f)
    r3d.mesh(id, f[10], f[11], f[12], yaw, size, pitch, roll, SHADE, spr)
  end
  local function placeDriver(name, f)
    local id, n = driverPart(driver, name, lod)
    put(id, n, f, skin and DRV.painted(driver, name) and skin or nil)
  end

  local STOCK = { motor = 1, wheels = 1, tail = 1 }
  local NONE = { 0, 0, 0 }

  --- Lage im Kart mit Massstab (die Teile selbst bekommen ihn von r3d.mesh)
  local function at(f, x, y, z, yaw, pitch, roll) return K.on(f, x, y, z, yaw, pitch, roll) end

  function K3D.model(o)
    local kid, col, mods, now = o.kart or "classic", o.col, o.mods or STOCK, o.now or 0
    local spec, steer = KART.spec(kid), o.steer or 0
    lod, driver = o.far and true or false, o.driver or "snuggles"
    skin = paintOf(driver)
    K3D.faces, size = 0, 1
    K.frames()

    local fly = o.fly
    local road = K.frame(o.x, o.y, o.z, o.yaw, o.pitch or 0, fly and o.roll or o.tilt or 0)
    size = o.size or 1
    if size ~= 1 then for i = 1, 9 do road[i] = road[i] * size end end
    -- Karosserie federt und neigt sich, die Raeder bleiben am Boden
    local body = at(road, 0, (o.bounce or 0), 0, 0, o.dive or 0, fly and 0 or (o.roll or 0))

    if spec.runners then put(runnerPart(mods.wheels, lod), select(2, runnerPart(mods.wheels, lod)), body)
    else
      local wa = mods.wheels > 1 and mods.wheels or spec.rim
      local id, n = wheelPart(wa, lod)
      local lift = 0.42 * MOD.radius(wa)
      for ax = 1, 2 do
        local q = spec.wheels[ax]
        local k = q[3]
        for s = -1, 1, 2 do
          local spin = (fly and 0.35 or 1) * (o.spin or 0) / k
          -- links steht dasselbe Rad umgedreht, dreht also andersherum
          local droop = fly and -0.06 or 0
          local f = at(road, s * q[1], lift * k + droop + (o.bumps and o.bumps[(ax - 1) * 2 + (s + 3) // 2] or 0), q[2], (s < 0 and pi or 0) + (ax == 1 and steer * 0.42 or 0), s * spin, fly and s * 0.10 or 0)
          for i = 1, 9 do f[i] = f[i] * k end
          local old = size
          size = size * k
          put(id, n, f)
          size = old
        end
      end
    end

    local function add(id, n, f) put(id, n, f) end
    local coat = KART.shellArt(kid, col)                -- Zeichnung der Karosserie
    local t, q = spec.tail or NONE, spec.motor or NONE
    local id, n
    if lod and not still then id, n = wholePart(kid, col, mods.tail, mods.motor) else id, n = kartPart(kid, "shell", col, lod) end
    put(id, n, body, coat)
    local tune = o.tune
    if tune and not still and tune.set + tune.glow > 0 and (not o.plain) then
      id, n = tunePart(kid, tune, TUNING.hue(tune, now))
      put(id, n, body, TUNING.sheet(tune.set))
    end
    if lod and not still then                          -- einfache Fassung: Heck und Motor stecken schon in der Karosserie
    elseif mods.tail > 1 then id, n = tailPart(mods.tail, col, lod) add(id, n, at(body, t[1], t[2], t[3]))
    else id, n = kartPart(kid, "tail", col, lod) add(id, n, body) end
    if mods.motor > 1 and (still or not lod) then
      id, n = motorPart(mods.motor, col, lod)
      add(id, n, at(body, q[1], q[2] + sin(now * 61) * 0.004, q[3]))                -- Motor bebt im Leerlauf
    end
    -- Drehteile: Kehrbuersten, Propeller, Wimpel
    if kid == "sauger" then
      id, n = kartPart(kid, "spin1", col, lod)
      for s = -1, 1, 2 do add(id, n, at(body, s * 0.72, 0.12, 1.44, s * (now * 5 + (o.spin or 0) * 0.5), 0.10, 0)) end
    elseif kid == "boat" then
      id, n = kartPart(kid, "spin1", col, lod) add(id, n, at(body, 0, 0.46, -1.74, 0, 0, now * 9 + (o.spin or 0)))
      id, n = kartPart(kid, "flag", col, lod)
      add(id, n, at(body, 0.60, 1.72, -1.30, sin(now * 9) * 0.35, sin(now * 11) * 0.08, 0)) 
    end

    if o.part == "kart" then return 0 end
    mute = false
    -- Lenkrad: { y, z, Neigung, Radius, Art }
    local w = spec.wheel
    local wheel = at(body, 0, w[1], w[2], 0, w[3], -steer * 1.0)
    id, n = steerPart(w[5], lod) add(id, n, wheel)

    -- Fahrer
    if not still then LOOK.use() end
    if o.empty then return K3D.faces end
    o.rim = w[4]
    local seat = at(body, 0, spec.seat[1], spec.seat[2])
    -- Der Fahrer rechnet in Weltmetern: Massstab wieder herausnehmen, r3d.mesh setzt ihn je Teil
    DRV.pose(driver, o, seat, wheel, placeDriver)
    return K3D.faces
  end

  --- Fahrer neben seinem Kart bei (x, y, z), nach K3D.model aufrufen. act = Haltung aus REPAIR.act
  local function figure(o, x, y, z, yaw, act)
    lod, driver, skin, size = o.far and true or false, o.driver, paintOf(o.driver), o.size or 1
    K3D.faces = 0
    local f = K.frame(x, y, z, yaw, 0, 0)
    for i = 1, 9 do f[i] = f[i] * size end
    DRV.stand(driver, o, f, act, placeDriver)
    return K3D.faces
  end

  -- ===== Standbilder fuer ferne Karts =====

  --- Kart (part = "kart") oder Fahrer samt Lenkrad ("driver") als ein Mesh. Der Fahrer bekommt seinen Nullpunkt am Sitz.
  local function stillPart(part, kid, did, col, mods)
    local key = part == "kart" and "K" .. kid .. col .. "," .. mods.wheels .. "," .. mods.tail .. "," .. mods.motor or "D" .. kid .. did
    if ids[key] ~= nil then return ids[key], count[key] end
    local seat, m = KART.spec(kid).seat, M3.newMesh()
    still, mute = m, part == "driver"
    K3D.model({ kart = kid, driver = did, col = col, mods = mods, far = true, part = part, now = 0.6, x = 0, y = part == "driver" and -seat[1] or 0, z = part == "driver" and -seat[2] or 0, yaw = 0 })
    still = nil
    return store(key, function() if part == "kart" then return K.thin(m, 0.13, 0.24, 0.06, 0.50) end return K.thin(m, 0.12, 0.20, 0.055, 0.90) end, true)
  end

  --- Fernes Kart: zwei Meshes, der Fahrer wippt, lehnt sich und huepft vor Freude weiter mit
  function K3D.modelStill(o)
    local kid, now = o.kart, (o.now or 0) + (o.seed or 0) * 1.7
    local seat, cheer = KART.spec(kid).seat, o.cheer or 0
    local id, n = stillPart("kart", kid, o.driver, o.col, o.mods or STOCK)               -- vor den Lagen, das Bauen braucht selbst welche
    local did, dn = stillPart("driver", kid, o.driver, o.col, o.mods or STOCK)
    driver, K3D.faces, size = o.driver, 0, o.size or 1
    K.frames()
    local road = K.frame(o.x, o.y + (o.bounce or 0), o.z, o.yaw, (o.pitch or 0) + (o.dive or 0), (o.roll or 0) + (o.tilt or 0))
    if size ~= 1 then for i = 1, 9 do road[i] = road[i] * size end end
    put(id, n, road, KART.shellArt(kid, o.col))
    LOOK.use()
    put(did, dn, K.on(road, 0, seat[1] + cheer * 0.12 * abs(sin(now * 9)), seat[2], (o.steer or 0) * 0.15, 0, (o.lean or 0) + cheer * 0.12 * sin(now * 9)), paintOf(driver))
    return K3D.faces
  end

  -- ===== Vorbereiten =====

  --- Alle Teile vor dem Rennen bauen, damit im Rennen nichts stockt. false, wenn der Speicher der Engine nicht reicht.
  --- only = "fine" / "far": nur diese Fassung und keine Standbilder (Vorschau im Menue)
  function K3D.prepare(kid, did, col, mods, only, tune)
    K3D.full = false
    if tune and tune.set + tune.glow > 0 then
      TUNING.sheet(tune.set)
      for hue = 0, tune.glow == 8 and TUNING.HUES - 1 or 0 do tunePart(kid, tune, hue) end
    end
    paintOf(did)
    KART.shellArt(kid, col)
    for i = (only == "far" or not only and K3D.coarse) and 2 or 1, only == "fine" and 1 or 2 do
      local far = i == 2
      for _, name in ipairs(DRV.PARTS) do driverPart(did, name, far) end
      for _, name in ipairs(KART.PARTS) do
        if not far or name ~= "shell" and name ~= "tail" then kartPart(kid, name, col, far) end
      end
      local spec = KART.spec(kid)
      if spec.runners then runnerPart(mods.wheels, far) else wheelPart(mods.wheels > 1 and mods.wheels or spec.rim, far) end
      if far then wholePart(kid, col, mods.tail, mods.motor)
      else
        if mods.tail > 1 then tailPart(mods.tail, col) end
        if mods.motor > 1 then motorPart(mods.motor, col) end
      end
      steerPart(spec.wheel[5], far)
    end
    if not only then
      stillPart("kart", kid, did, col, mods)
      stillPart("driver", kid, did, col, mods)
    end
    shadowPart()
    return not K3D.full
  end

  -- ===== Im Rennen =====

  K3D.NAMES = { [0] = "Gemalt", "3D einfach", "3D fein" }

  local function setMode(mode)
    K3D.mode = mode
    K3D.on, K3D.coarse = mode > 0, mode == 1
  end

  --- Gibt es den Schalter auf diesem Geraet? (Tab5: nein)
  function K3D.available() return G.FOLK.capable and M3.on end

  --- Gespeicherte Einstellung holen, nach M3.init aufrufen. Ab Werk bleiben die Karts gemalt.
  function K3D.init() LOOK.init() setMode(K3D.available() and G.clamp(game.load_kv("kart3d", 0), 0, 2) or 0) end

  function K3D.cycle(dir)
    setMode((K3D.mode + (dir or 1)) % 3)
    game.save_kv("kart3d", K3D.mode)
    K3D.prepareRace()
    if G.ANIM.ready then G.ANIM.prepare(G.racers) end      -- mitten im Rennen: gemalte Karts brauchen Radbilder, Modelle nicht
  end

  local function colorOf(r)
    local slot = G.racerKartSpr[r.kartSlot or 1]
    return G.KART_COLORS[slot and slot.colIdx or 1].c565
  end

  local function driverOf(r) return G.DRIVERS[r.drv].id .. G.skinSuffix(r.skin) end

  local ready, task = {}, nil           -- Vorschau: fertige Zusammenstellungen und die, die gerade gebaut wird

  --- Fach der Karts leeren, wenn es zu mehr als diesem Anteil voll ist
  local function tidy(part)
    if used[1] > ROOM[1] * part or used[2] > ROOM[2] * part or used[3] > ROOM[3] * part then
      r3d.mesh_clear(true)
      ids, count, used = {}, {}, { 0, 0, 0 }
      ready, task = {}, nil
      K3D.gen = K3D.gen + 1
    end
  end

  -- Fuer andere 3D-Szenen mit den Fahrern (party/strand_view.lua): gemeinsames Mesh-Fach, K3D.gen zaehlt, wie oft es geleert wurde
  K3D.store, K3D.driverPart, K3D.paintOf, K3D.tidy = store, driverPart, paintOf, tidy

  --- Modelle aller Karts des Rennens bauen. Passt eines nicht mehr in den Speicher, bleibt dieses Kart gemalt.
  function K3D.prepareRace()
    LOOK.reset()
    if not K3D.on then dropArt({}) KART.dropArt({}) return end
    tidy(0.6)
    local keep, coats = {}, {}
    for _, r in ipairs(G.racers or {}) do
      r.no3d = nil
      if K3D.fits(r) then
        keep[DRV.paint(driverOf(r)) or 0] = true
        coats[G.KARTS[r.kartIdx or 1].id .. "," .. colorOf(r)] = true
        r.no3d = not K3D.prepare(G.KARTS[r.kartIdx or 1].id, driverOf(r), colorOf(r), r.mods or STOCK, nil, r.tune)
      end
    end
    dropArt(keep)
    KART.dropArt(coats)
  end

  --- Beine und Hammer bauen, sobald ein Kart zu klappern beginnt
  function K3D.prepareFigure(r)
    for _, name in ipairs(DRV.EXTRA) do
      for i = K3D.coarse and 2 or 1, 2 do driverPart(driverOf(r), name, i == 2) end
    end
  end

  function K3D.fits(r) return K3D.on and not r.no3d and r.drv ~= nil and G.DRIVERS[r.drv] ~= nil end

  local BUMPS = {}

  -- Geteiltes Bild: Ein Kart steht in jedem Fenster mit derselben Haltung. Seine Teile werden nur im ersten zusammengesetzt, die
  -- Engine merkt sie sich und stellt sie in den anderen nur noch an die neue Lage (das eigene Kart dreht sich dort etwas anders).
  local AGAIN = r3d.mesh_again and { "now", "steer", "roll", "lean", "spin", "nod", "cheer", "scare", "visor", "speed", "drift", "hold", "dizzy", "fly", "driver", "kart", "col", "size" }
  local function place(r, o, far, slot)
    local build = far and K3D.modelStill or K3D.model
    if not slot or DRV.rig(o.driver).bubble then return build(o) end             -- der Glashelm schaut immer zur Kamera
    local y, pitch, roll = o.y, o.pitch, o.fly and o.roll or o.tilt
    if far then y, pitch, roll = y + o.bounce, pitch + o.dive, o.roll + o.tilt end
    -- Braucht ein Fenster die feine Fassung, nehmen die anderen sie mit: zweimal zusammensetzen kostet mehr als die Flaechen
    if not far then
      if not o.far then r.k3fine = o.now elseif o.now - (r.k3fine or -1) < 0.1 and o.now >= r.k3fine then o.far = false end
    end
    local kind = far and 2 or o.far and 1 or 0
    local at = far and "k3still" or "k3kept"
    local k = r[at] or {}
    r[at] = k
    if far then slot = slot + 8 end
    local same = k.kind == kind and k.gen == K3D.gen
    for i = 1, #AGAIN do if not same then break end same = k[i] == o[AGAIN[i]] end
    if same and r3d.mesh_again(slot, o.x, y, o.z, o.yaw, pitch, roll) then K.frames() return k.faces end
    for i = 1, #AGAIN do k[i] = o[AGAIN[i]] end
    k.kind, k.gen = kind, K3D.gen
    r3d.mesh_keep(slot, o.x, y, o.z, o.yaw, pitch, roll)
    k.faces = build(o)
    r3d.mesh_keep()
    return k.faces
  end

  local eye, queue = { 0, 0, 0 }, {}
  local FLIP_MID = 1.1                                     -- so hoch ueber den Raedern liegt die Mitte von Kart und Fahrer
  local function push(r, x, y, z, view, now, rel, d2, fly, along, across, heading, slot, nr)
    local o = r.mesh3d or { bumps = { 0, 0, 0, 0 } }
    local flip = G.PHYS.flipAngle(r, now)
    fly = fly or flip ~= nil
    local steer, drift = G.clamp(r.anTurn or r.steerVis or 0, -1, 1), r.anDrift or 0
    local top = G.SPEED_TIERS[G.speedTier].maxSpd
    local sp = min(1.2, (r.speed or 0) / top)
    o.kart, o.driver, o.seed = G.KARTS[r.kartIdx or 1].id, driverOf(r), r.drv
    o.x, o.y, o.z = x, y, z
    o.yaw = G.ANIM.heading(r, view, rel and heading, now)
    o.steer = steer * (1 - abs(drift)) - drift * 0.6
    o.spin = (r.anWheel or 0) * 1.35
    o.now, o.mods, o.col, o.tune = now, r.mods, colorOf(r), r.tune
    o.plain = rel ~= nil and not G.GPU.on                                 -- der Prozessor klebt nur am eigenen Kart
    o.fly, o.air, o.eye = fly, fly, eye
    o.pitch, o.tilt = G.K3GROUND.tilt(along, across, o.yaw - heading)
    o.roll = fly and -(r.isPlayer and G.airRoll or steer) * 0.35 or (steer * 0.05 + drift * 0.07)     -- Karosserie neigt sich nach aussen
    if flip then                                                          -- Salto vorwaerts um die Mitte des Karts
      o.pitch, o.roll = o.pitch + flip, 0
      o.x, o.y, o.z = x - FLIP_MID * sin(flip) * sin(o.yaw), y + FLIP_MID * (1 - math.cos(flip)), z - FLIP_MID * sin(flip) * math.cos(o.yaw)
    end
    o.dive = -(r.anNod or 0) * 0.35                                       -- taucht beim Bremsen ein, hebt beim Gasgeben die Nase
    o.bounce = (r.speed > 40 and not fly) and sin(now * 26 + r.drv * 1.7) * 0.012 or 0
    for i = 1, 4 do o.bumps[i] = (r.speed > 40 and not fly) and max(0, sin(now * (19 + i * 3.1) + r.drv * i)) * 0.014 or 0 end
    o.speed, o.drift = sp, abs(drift)
    o.lean = -(r.anSway or 0) * 0.035 - steer * 0.10 - drift * 0.12
    o.nod = -(r.anNod or 0) * 1.6
    local mood = r.anMood or 0
    if r.boostTimer > 0 and mood < 0.75 and mood > -0.2 then mood = 0.0; o.nod = o.nod - 0.10 end      -- im Turbo drueckt es in den Sitz
    -- Visier (nur mit Helm): klappt im Turbo zu, danach wieder auf
    local dt = min(0.1, max(0, now - (o.visorAt or now)))
    o.visor, o.visorAt = G.clamp((o.visor or 0) + (r.boostTimer > 0 and 7 or -3) * dt, 0, 1), now
    o.cheer, o.scare, o.dizzy = max(0, mood), max(0, -mood), r.spinTimer > 0
    -- Etwas geworfen? Dann schnellt kurz ein Arm hoch
    if r.hadItem and not r.item then o.threw = now end
    r.hadItem = r.item
    local th = o.threw and now - o.threw or 9
    o.hold = th >= 0 and th < 0.45 and 1 or nil
    o.look = drift * -0.35
    o.far = K3D.coarse or rel ~= nil and (d2 > K3D.farAt * K3D.farAt or K3D.rich >= FINE_MAX)      -- K3D.coarse: schwache Geraete, immer einfach
    if rel and not o.far then K3D.rich = K3D.rich + 1 end
    r.mesh3d, o.size = o, SIZE
    local still = K3D.coarse and (K3D.near >= NEAR_MAX and NEAR or STILL_COARSE) or K3D.stillAt
    if rel and d2 <= still * still then K3D.near = K3D.near + 1 end
    local act = G.REPAIR.act(r)                             -- Panne: der Fahrer steht daneben und haemmert
    o.empty = act and act.seat < 0.8
    if act then o.roll, o.bounce = o.roll + act.jolt * act.side * 0.13, abs(act.jolt) * 0.05 end
    LOOK.use(r, nr)
    o.pass, o.faces = K3D.pass, place(r, o, rel and d2 > still * still and not act, not act and slot or nil)
    LOOK.use()
    if o.empty then
      local gone = 1 - act.seat
      local wx, _, wz = G.evalTrack3D(r.z, r.x + act.side * BESIDE / ((G.ROUTES.segFor(r) or {}).hw or 6) * gone, r.route)
      local wy = G.K3GROUND.at(r, r.z, r.x + act.side * 0.32 * gone)
      o.faces = o.faces + figure(o, wx, wy, wz, heading - act.side * 2.1, act)
    end
    if not fly and not TUNING.lit(r) then                                  -- das Unterbodenlicht ersetzt den Schatten
      local id, n = shadowPart()
      local f = K.frame(x, y + 0.02, z, o.yaw, o.pitch, o.tilt)
      size = SIZE
      put(id, n, f)
    end
    -- Auspuffmuendungen fuer Flammen und Rauch (render/renderer2d.lua)
    o.pipes = o.pipes or {}
    local f = K.frame(o.x, o.y, o.z, o.yaw, o.pitch, fly and o.roll or o.tilt)
    local list = KART.spec(o.kart).pipes
    for i = 1, max(#list, #o.pipes) do
      local p = list[i]
      if p then
        local q = o.pipes[i] or {}
        q[1], q[2], q[3] = K.point(f, p[1] * SIZE, p[2] * SIZE, p[3] * SIZE)
        o.pipes[i] = q
      else o.pipes[i] = nil end
    end
    -- Ruecklichter fuer ihren Schein bei Nacht (render/atmosphere.lua): links x, y, z, rechts x, y, z
    local l, e = LOOK.tails(o.kart), o.tails or {}
    if l then
      e[1], e[2], e[3] = K.point(f, -l[1] * SIZE, l[2] * SIZE, (l[3] - 0.06) * SIZE)
      e[4], e[5], e[6] = K.point(f, l[1] * SIZE, l[2] * SIZE, (l[3] - 0.06) * SIZE)
      o.tails = e
    end
    -- Bodenpunkte der Hinterreifen fuer Driftfunken, Reifenrauch und Bremsspuren: links x, y, z, rechts x, y, z
    local t, wheel = o.tires or {}, KART.spec(o.kart).wheels
    local wx, wz = wheel and wheel[2][1] or 0.80, wheel and wheel[2][2] or -1.10      -- der Schlitten hat Kufen
    t[1], t[2], t[3] = K.point(f, -wx * SIZE, 0, (wz - 0.12) * SIZE)
    t[4], t[5], t[6] = K.point(f, wx * SIZE, 0, (wz - 0.12) * SIZE)
    o.tires = t
    K3D.total = (K3D.total or 0) + o.faces
  end

  --- Alle passenden Karts dieses Kamerabilds aufstellen. Lage wie bei den gemalten Karts in render/renderer3d.lua.
  function K3D.pushAll(now, cs, pl, _, _, ownFall, isSplit)
    K3D.total, K3D.rich, K3D.near, K3D.pass = 0, 0, 0, K3D.pass + 1
    local fullHd = (G.res3dMode or 0) >= 9 and not isSplit
    K3D.farAt, K3D.stillAt = fullHd and FAR_FULLHD or FAR, fullHd and STILL_FULLHD or STILL
    if not K3D.on then return end
    local fx, fz = sin(cs.cam3dYaw), cos(cs.cam3dYaw)
    eye[1], eye[2], eye[3] = cs.cam3dX, cs.cam3dY, cs.cam3dZ
    local n = 0
    for nr, r in ipairs(G.racers) do
      if K3D.fits(r) then
        -- Die Stelle auf der Strecke ist in jedem Fenster dieselbe
        local w = r.k3where or {}
        if not isSplit or w.now ~= now or w.rz ~= r.z or w.rx ~= r.x or w.route ~= r.route or w.low ~= r.low or w.door ~= G.viewDoor then
          local x, y, z, tx, ty, tz, _, _, si = G.evalTrack3D(r.z, r.x, r.route)
          local base = y + G.VERGE.lift(G.ROUTES.segFor(r, si), r.x, y, x, z, r.low)      -- darauf rechnen die Effekte
          w.now, w.rz, w.rx, w.route, w.low, w.door = now, r.z, r.x, r.route, r.low, G.viewDoor
          w.x, w.z, w.tx, w.ty, w.tz = x, z, tx, ty, tz
          w.y, w.along, w.across = G.K3GROUND.at(r, r.z, r.x)
          w.rise, r.k3where = w.y - base, w
        end
        local x, y, z, tx, ty, tz, along, across, rise = w.x, w.y, w.z, w.tx, w.ty, w.tz, w.along, w.across, w.rise
        local alt, hop, sail = G.PHYS.airOf(r)
        if r.isPlayer then y = y + (ownFall and (G.fallDropY or 0) or (G.airAlt + G.hopZ * 0.012)) + G.SPLASH.dropY() else y = y + alt + hop * 0.012 end
        local dx, dy, dz = x - cs.cam3dX, y - cs.cam3dY, z - cs.cam3dZ
        local fwd, d2 = dx * fx + dz * fz, dx * dx + dy * dy + dz * dz
        if fwd > (r == pl and 0.5 or 2.6) and d2 < 150 * 150 then
          local view, rel = atan(dx, dz), nil
          if r ~= pl or (not isSplit and G.state == "intro") then rel = (atan(tx, tz) - view + pi) % (2 * pi) - pi end
          -- In der Luft dreht sich die Neigung langsam mit, am Boden folgt sie dem Belag in zwei bis drei
          -- Bildern. Nach der Landung etwas weicher, damit das Kart nicht umspringt.
          local up = sail or alt > 0.3 or r.isPlayer and G.airAlt > 0.3
          if up then along, across, r.k3grip = ty / max(0.01, sqrt(tx * tx + tz * tz)), 0, 0.2 else r.k3grip = min(0.5, (r.k3grip or 0.5) + 0.06) end
          if not isSplit or r.k3now ~= now then                                    -- je Bild ein Schritt, nicht je Fenster
            r.k3along = (r.k3along or along) + (along - (r.k3along or along)) * r.k3grip
            r.k3across = (r.k3across or across) + (across - (r.k3across or across)) * r.k3grip
            r.k3now = now
          end
          -- erst sammeln, nach Entfernung geordnet: die naechsten Gegner bekommen die schoenere Fassung
          n = n + 1
          local q = queue[n] or {}
          queue[n] = q
          q.r, q.x, q.y, q.z, q.view, q.rel, q.d2, q.fly = r, x, y, z, view, rel, d2, sail or alt > 0.3
          q.nr, q.slot = nr, isSplit and AGAIN and nr <= 8 and nr - 1 or nil
          q.heading, r.k3rise = atan(tx, tz), rise
          local i = n
          while i > 1 and queue[i - 1].d2 > q.d2 do queue[i], i = queue[i - 1], i - 1 end
          queue[i] = q
        end
      end
    end
    for i = 1, n do
      local q = queue[i]
      push(q.r, q.x, q.y, q.z, q.view, now, q.rel, q.d2, q.fly, q.r.k3along, q.r.k3across, q.heading, q.slot, q.nr)
    end
  end

  -- ===== Vorschau im Menue und im Raum =====

  local PX = 96 / 3.36                  -- Bildpunkte je Meter bei Massstab 1, damit das Modell so gross ist wie das gemalte Kart
  local CAM, MID, TILT = 10, 1.25, 0.20 -- Abstand der Kamera, Hoehe der Bildmitte, Blick leicht von oben

  local shownAt = {}                    -- Zeichnung (Fahrer oder "kart,lack") -> wann zuletzt gezeigt

  --- Baut eine Zusammenstellung in kleinen Haeppchen, damit das Menue beim Durchschalten nicht stockt
  local function built(key, o, only)
    if ready[key] then return ready[key] == 1 end
    if not task or task.key ~= key and (task.wait or 0) > 0.5 then
      tidy(0.75)
      task = { key = key, co = coroutine.create(function() return K3D.prepare(o.kart, o.driver, o.col, o.mods or STOCK, only, o.tune) end) }
    end
    if task.key ~= key then task.wait = (task.wait or 0) + 0.02 return false end      -- erst das andere Kart fertig bauen
    local t0 = game.time()
    for _ = 1, 12 do
      slicing = true
      local ok, fits = coroutine.resume(task.co)
      slicing = false
      if not ok or coroutine.status(task.co) == "dead" then
        if not ok then print("K3D Vorschau: " .. tostring(fits)) end
        ready[key], task = ok and fits and 1 or 0, nil
        return ready[key] == 1
      end
      if game.time() - t0 > 0.006 then break end
    end
    return false
  end

  -- Sparstufe der Vorschau: 0 glatte Kanten, 1 ohne Glaetten, 2 einfache Fassung. Schaltet von selbst weiter, wenn die
  -- Bilder laenger als SLOW dauern, und bleibt dann bis zum Ende so.
  local SLOW = 0.027
  local thrift, seen, slow, frames = 0, 0, 0, 0
  local function watch()
    local t = game.time()
    local dt = t - seen
    if dt < 0.005 then return end                      -- weitere Karts desselben Bilds
    seen = t
    if task or dt > 0.25 then slow, frames = 0, 0 return end      -- gebaut oder gerade erst geoeffnet: zaehlt nicht
    slow, frames = slow + dt, frames + 1
    if frames >= 45 then
      if slow / frames > SLOW and thrift < 2 then thrift = thrift + 1 end
      slow, frames = 0, 0
    end
  end

  --- Ein Kart freigestellt ins fertige Bild zeichnen. o wie bei K3D.model, dazu cx, by = Mitte und Boden, scale = Massstab
  --- der gemalten Karts. Liefert false, solange das Modell noch gebaut wird oder nicht passt: dann malt der Aufrufer selbst.
  --- o.nozzles nimmt danach die Auspuffmuendungen auf dem Bildschirm auf, wenn es eine Tabelle ist.
  function K3D.show(o)
    if not K3D.on or not r3d.scene then return false end
    watch()
    local m, only = o.mods or STOCK, not K3D.coarse and thrift < 2 and o.scale > 0.7 and "fine" or "far"
    local key = table.concat({ o.kart, o.driver, o.col, m.motor, m.wheels, m.tail, only, o.tune and o.tune.set or 0, o.tune and o.tune.glow or 0 }, ",")
    local paint = DRV.paint(o.driver)
    if paint and art[paint] == nil then
      -- Bildplaetze sind knapp: beim Durchschalten nur die Zeichnungen behalten, die gerade zu sehen sind
      local keep, t = {}, game.time()
      for id, at in pairs(shownAt) do if t - at < 0.5 then keep[id] = true end end
      dropArt(keep)
    end
    local coat = KART.painted(o.kart) and o.kart .. "," .. o.col or nil
    if coat and not KART.hasArt(coat) then                                -- Karosserien ebenso
      local keep, t = {}, game.time()
      for id, at in pairs(shownAt) do if t - at < 0.5 then keep[id] = true end end
      KART.dropArt(keep)
    end
    if not built(key, o, only) then return false end
    local ppm, ct, st = PX * o.scale, cos(TILT), sin(TILT)
    local ey, ez = MID + CAM * st, -CAM * ct
    o.x, o.y, o.z, o.far = 0, o.lift or 0, 0, only == "far"
    o.eye = o.eye or {}
    o.eye[1], o.eye[2], o.eye[3] = 0, ey, ez
    K3D.model(o)
    shownAt[paint or 0] = game.time()
    if coat then shownAt[coat] = game.time() end
    local w, h, cy = 5.2 * ppm, 4.6 * ppm, o.by - MID * ct * ppm
    r3d.scene(o.cx - w / 2, cy - h / 2, w, h, 0, ey, ez, 0, -TILT, ppm * CAM, K3D.mode == 2 and thrift == 0)
    if o.nozzles then
      local f = K.frame(0, o.y, 0, o.yaw, 0, 0)
      for i, p in ipairs(KART.spec(o.kart).pipes) do
        local x, y, z = K.point(f, p[1], p[2], p[3])
        local dy, dz = y - ey, z - ez
        local vz, vy = dz * ct - dy * st, dy * ct + dz * st
        o.nozzles[i] = { x = o.cx + x / vz * CAM * ppm, y = cy - vy / vz * CAM * ppm, tx = 0, ty = 1 }
      end
    end
    return true
  end

  --- Steht dieses Kart im laufenden Kamerabild schon als Modell? Zaehler statt Uhrzeit: die Uhr laeuft auf dem Geraet
  -- waehrend des Zeichnens weiter, dann kaeme das gemalte Kart zusaetzlich ins Bild.
  function K3D.shown(r) return K3D.on and r.mesh3d and r.mesh3d.pass == K3D.pass end

  --- Bildpunkt und Massstab wie bei r3d.sprite, damit Funken, Rauch und Ringe am selben Ort sitzen
  function K3D.anchor(r, x, y, z)
    local ok, sx, sy, sc = r3d.project(x, y + (r.k3rise or 0) - 0.52, z, false)
    return ok, sx, sy, ok and sc * 2.95 / 96
  end
end
