-- Lola-Kart 3D · Fahrzeugmods sichtbar machen: Raeder, Motor und Heck auf den Kartbildern, dazu die Schirmform
--
-- Jedes Teil ist ein Bogen mit durchsichtigen Auflagen, eine je Ansicht (gebaut von tools/build_kart_mods.py und
-- tools/build_glider_shapes.py). Beim Laden werden die Auflagen fest in eine Kopie der Kartbilder gestempelt und danach
-- lackiert, rote Stellen der Teile nehmen so die Lackfarbe an. Im Rennen kostet das weder Zeit noch Bildplaetze.
--
-- `code` ist ueberall die Zahl aus core/mods.lua (MODS.code, MODS.encode).
--   KMODS.look(code)          was davon am Kart zu sehen ist, als Zahl; 0 = Serie. Gleiche Zahl = gleiches Bild
--   KMODS.open(kart, look, set) / close(set)   Boegen laden (pausiert dazwischen) und freigeben
--   KMODS.dressed(set, view, body, lip)   neue Kopien von Karosserie und Vorderkante mit Teilen
--   KMODS.paint(spr, col, old)   Kopie lackieren; old = altes Bild, das wiederverwendet wird
--   KMODS.wheelSpin(kart, wheels, views)   zweites Radbild je Ansicht (render/kart_anim.lua)
--   KMODS.chute(id, shape, views)   Bilder des Schirms mit Motiv `id` in dieser Form
return function(G)
  local KMODS = {}
  G.KMODS = KMODS

  -- Namen der Teile in den Dateinamen, Reihenfolge wie MODS.LIST; Nummer 1 ist immer die Serie ohne Bild
  local TAG = { motor = "motor", wheels = "rad", tail = "heck" }
  local NAME = {
    motor  = { false, "sport", "lkw", "offroad", "elektro", "f1" },
    wheels = { false, "sport", "stollen", "drift", "rallye", "slick" },
    tail   = { false, "buerzel", "buegel", "gt", "strom", "f1" },
    chute  = { false, "flaeche", "gleit", "speed", "delta", "akro" },
  }
  local BODY = 6 ^ 3 // 1                 -- Motor, Raeder und Heck sind die unteren drei Stellen des Codes
  -- Platz einer Ansicht im Bogen, vier je Zeile. Kartplaetze und Zeichner schreiben die schraege Front verschieden.
  local CELL = { rear = 0, soft = 1, turn = 2, drift = 3, side = 4, frontTurn = 5, front_turn = 5, front = 6, mid1 = 7, mid2 = 8 }
  local FRONT = { frontTurn = true, front_turn = true, front = true }
  local W, H, CHUTE_H = 112, 96, 56

  -- Eine Firmware ohne diese beiden Funktionen zeigt Serienteile, die Fahrwerte gelten trotzdem
  local able = gfx.cut ~= nil and gfx.stamp ~= nil

  local function cell(view, h) return CELL[view] % 4 * W, CELL[view] // 4 * h end

  function KMODS.look(code) return able and (code or 0) % BODY or 0 end

  local function sheet(kart, key, i, big)
    local name = NAME[key][i]
    return name and gfx.load_sprite((big and "sprites/big/mod_" or "sprites/mod_") .. G.KARTS[kart].id .. "_" .. TAG[key] .. "_" .. name .. ".png") or nil
  end

  --- set: Tabelle zum Fuellen. Wer unterbrochen werden kann, haelt sie selbst und schliesst sie beim Abbruch.
  --- big: statt des Bogens nur die Ansicht von vorn in vierfacher Groesse (GARAGE.look mit big)
  function KMODS.open(kart, look, set, big)
    set = set or {}
    local m = G.MODS.decode(look)
    for key in pairs(TAG) do
      set[key] = sheet(kart, key, m[key], big)
      G.LOADER.pause()
    end
    return set
  end

  function KMODS.close(set)
    for key, spr in pairs(set) do gfx.free_sprite(spr) set[key] = nil end
  end

  --- Raeder liegen auf der Karosserie und, wo die Vorderkante sie verdeckt, auch dort. Motor und Heck sitzen von hinten
  --- gesehen vor dem Fahrer (Vorderkante, wird nach ihm gezeichnet), von vorn gesehen hinter ihm (Karosserie).
  function KMODS.dressed(set, view, body, lip, big)
    local w, h = big and W * 4 or W, big and H * 4 or H
    body, lip = body and gfx.cut(body, 0, 0, w, h), lip and gfx.cut(lip, 0, 0, w, h)
    if not body then
      if lip then gfx.free_sprite(lip) end
      return nil
    end
    local x, y = cell(view, H)
    if big then x, y = 0, 0 end
    local function put(on, key, covered) if set[key] then gfx.stamp(on, set[key], x, y, covered) end end
    put(body, "wheels")
    if lip then put(lip, "wheels", true) end
    if FRONT[view] then put(body, "tail") put(body, "motor")
    else put(lip or body, "motor") put(lip or body, "tail") end
    return body, lip
  end

  function KMODS.paint(spr, col, old)
    local rgb = col ~= 1 and spr and G.KART_COLORS[col].rgb           -- Farbe 1 ist der Originallack
    local new = rgb and gfx.recolor_paint(spr, rgb[1], rgb[2], rgb[3], old) or nil
    if not new and old then gfx.free_sprite(old) end
    if new then gfx.free_sprite(spr) end
    return new or spr
  end

  --- Bogen laden, die gewuenschten Ansichten einzeln herausschneiden
  local function slices(file, views, h)
    local spr, out = gfx.load_sprite(file), {}
    if not spr then return out end
    for _, view in ipairs(views) do
      local x, y = cell(view, h)
      out[view] = gfx.cut(spr, x, y, W, h)
    end
    gfx.free_sprite(spr)
    return out
  end

  function KMODS.wheelSpin(kart, wheels, views)
    return slices("sprites/mod_" .. G.KARTS[kart].id .. "_rad_" .. NAME.wheels[wheels] .. "_spin.png", views, H)
  end

  --- Schirmform aus den Teilen m; 1 = Rundkappe, das Bild ohne Formzusatz. r: Kart im Rennen, fuer das sie gilt.
  --- Auf dem Tab5 fliegen Computergegner mit der Rundkappe, jede weitere Form kostet dort 130 KB.
  function KMODS.chuteOf(m, r)
    if not able or not m or (r and not (r.isPlayer or r.isRemote or G.FOLK.capable)) then return 1 end
    return m.chute
  end

  function KMODS.chute(id, shape, views) return slices("sprites/glider_" .. id .. "_" .. NAME.chute[shape] .. ".png", views, CHUTE_H) end
end
