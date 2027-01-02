-- Lola-Kart 3D · Einstellungen: alle Seiten der Tafeln "Optionen" (Menue, Raum, Party) und "Pause" (Rennen)
--
-- Aufbau: PAGES nennt jede Seite mit Titel und Elternseite, ROWS ihre Zeilen in der Reihenfolge, in der sie erscheinen.
-- Beide Tafeln benutzen dieselben Seiten, nur die oberste ist verschieden. Gezeichnet wird in render/overlays.lua.
--
-- Eine neue Einstellung traegt ihr eigenes Modul ein, hier ist dafuer nichts zu aendern:
--   G.SET.add("light", { id = "bloom", label = "Leuchten", hint = "Lava, Turbo und Fackeln strahlen",
--     value = function() return NAMES[mode] end,          -- Text der Stufe; ohne value ist es ein Knopf
--     press = function(dir) ... end,                      -- weiterschalten (-1 oder 1) und selbst speichern
--     show  = function() return true end,                 -- optional: ob es die Zeile hier gibt
--     needs = G.SET.NEEDS_GPU })                          -- optional: Grund, warum sie gerade nicht geht (dann grau), sonst nil
--   Mit at = 3 kommt sie an diese Stelle der Seite, sonst ans Ende. to = "seite" oeffnet eine Unterseite.
--
-- Passen alle Unterseiten einer Seite mit auf die Tafel, stehen ihre Zeilen gleich dort (Seiten mit inline = true). So hat das
-- Tab5 mit seinen wenigen Schaltern keine fast leeren Unterseiten. Ist eine Seite zu lang, laesst sie sich schieben.
return function(G)
  local MP, clamp = G.MP, G.clamp
  local floor, max = math.floor, math.max
  local SET = {}
  G.SET = SET

  local MAX_ROWS = 8                     -- so viele Zeilen passen, ohne dass man schieben muss
  local BOX_X, BOX_W = 160, 320
  local LEFT_TAP = BOX_X + 75            -- links davon schaltet ein Tipp zurueck, sonst weiter
  local DRAG = 8                         -- ab so viel Weg ist es Schieben und kein Tipp

  -- ===== Seiten =====

  local PAGES = {
    gfx   = { title = "Bild" },
    sharp = { title = "Schärfe und Tempo", parent = "gfx", inline = true },
    world = { title = "Strecke und Figuren", parent = "gfx", inline = true },
    light = { title = "Licht und Wetter", parent = "gfx", inline = true },
    move  = { title = "Partikel und Bewegung", parent = "gfx", inline = true },
    split = { title = "Geteiltes Bild", parent = "gfx", inline = true },
    audio = { title = "Ton" },
    ctrl  = { title = "Steuerung" },
    race  = { title = "Rennen und Regeln" },
    sky   = { title = "Tageszeit und Wetter", parent = "race", sub = function() return "Nur für " .. G.WEATHER.WHERE end },
    info  = { title = "Info" },
    kick  = { title = "Spieler entfernen", sub = "Der Computer übernimmt mit Figur und Punkten" },
    dev   = { title = "Werkstatt", parent = "info", sub = "Zum Ausprobieren" },
    dev_prog = { title = "Fortschritt und Items", parent = "dev" },
  }
  local ROWS = {}
  for name in pairs(PAGES) do ROWS[name] = {} end

  --- Zeile in eine Seite eintragen, siehe oben
  function SET.add(page, row)
    local list = ROWS[page]
    assert(list, "Einstellungen: Seite " .. tostring(page) .. " gibt es nicht")
    assert(row.id and row.label, "Einstellungen: Zeile braucht id und label")
    table.insert(list, clamp(row.at or #list + 1, 1, #list + 1), row)
  end

  --- Fuer needs: Diese Zeile wirkt nur, wenn die Grafikeinheit zeichnet
  function SET.NEEDS_GPU() return not G.GPU.on and "Braucht Grafikeinheit" or nil end

  -- ===== Zeilen =====

  local function onOff(v) return v and "An" or "Aus" end
  local NEXT_RACE = "Gilt ab dem nächsten Rennen"
  --- Schalter, der nur G[field] umlegt und speichert
  local function flag(field, key, names)
    return function() return names and names[G[field] and 1 or 2] or onOff(G[field]) end,
      function() G[field] = not G[field]; game.save_kv(key, G[field] and 1 or 0) end
  end
  local function add(page, id, label, value, press, hint, show, more)
    local row = more or {}
    row.id, row.label, row.value, row.press, row.hint, row.show = id, label, value, press, hint, show
    SET.add(page, row)
  end
  local function link(page, to, label, hint, show) SET.add(page, { id = "sub_" .. to, label = label, to = to, hint = hint, show = show }) end

  -- Bild
  add("gfx", "res", "Auflösung", function() return MP.resName() end, function(dir) MP.cycleResMode(dir) end, "Weniger läuft flüssiger, mehr ist schärfer")
  add("gfx", "gpu", "Zeichnen mit", function() return G.GPU.label() end, function() G.GPU.toggle() end,
    "Wer das Bild rechnet", function() return G.GPU.available() end)
  link("gfx", "sharp", "Schärfe und Tempo", "Was bei Ruckeln hilft")
  link("gfx", "world", "Strecke und Figuren", "3D-Modelle, Karts und Kulisse")
  link("gfx", "light", "Licht und Wetter", "Effekte, Himmel und Schatten")
  link("gfx", "move", "Partikel und Bewegung", "Funken, Spuren und was sonst fliegt")
  link("gfx", "split", "Geteiltes Bild", "Mehrere Spieler an einem Bildschirm")

  add("sharp", "drs", "Bei Ruckeln verkleinern", function() return onOff(G.drsOn) end, function()
    G.drsOn = not G.drsOn; game.save_kv("drs", G.drsOn and 1 or 0)
    G.drsEffMode, G.drsTimer, G.drsHighTime = G.res3dMode, 0, 0
    if r3d and r3d.set_res then r3d.set_res(G.res3dMode) end
  end, "Senkt die Auflösung von selbst, wenn es stockt")
  add("sharp", "filter", "Bild glätten", function() return onOff(not G.sharpFilter) end, function() MP.toggleSharpFilter() end,
    "Weiche statt harter Bildpunkte", function() return not G.pipeAvail end)
  add("sharp", "view", "Sichtweite", function() return G.M3.VIEW_NAMES[G.viewMode] end, function(dir) G.M3.cycleView(dir) end,
    "Automatisch nimmt weniger, wenn es stockt")

  local function has3d() return G.M3.on end
  add("world", "det3d", "3D-Details", function() return G.M3.DETAIL_NAMES[G.detailMode or 0] end, function(dir) G.M3.cycleDetail(dir) end,
    "Die Kulisse folgt ab dem nächsten Streckenstart", has3d)
  add("world", "obs2d", "Tiere und Hindernisse", function() return G.flatObstacles and "2D" or "3D" end, function() G.M3.toggleObstacles() end,
    "Gemalt oder als Modell", has3d)
  add("world", "kart3d", "Karts", function() return G.K3D.NAMES[G.K3D.mode] end, function(dir) G.K3D.cycle(dir) end,
    "Gemalt oder als Modell", function() return G.K3D.available() end)

  add("light", "fx", "Effekte", function() return G.SURF.NAMES[G.SURF.mode] end, function(dir) G.SURF.cycle(dir) end,
    "Struktur im Boden, Schatten in Ecken, Spiegelungen", function() return G.SURF.offered() end)
  add("light", "wfx", "Himmel und Wetter", function() return G.ATMO.NAMES[G.ATMO.mode] end, function(dir) G.ATMO.cycle(dir) end,
    "Tageslicht, Regen und Scheinwerfer", function() return G.ATMO.offered() end)

  add("move", "driftfx", "Drift und Spuren", function() return G.TRAIL.NAMES[G.TRAIL.mode] end, function(dir) G.TRAIL.cycle(dir) end,
    "Funken, Rauch und Reifenspuren", function() return G.TRAIL.available() end)

  local function canSplit() return G.tvSplitAvail end
  local val, press = flag("tvSplitOn", "tvsplit")
  add("split", "tvsplit", "Geteilter Bildschirm", val, press, "Zeigt alle Mitspieler am Fernseher", canSplit)
  val, press = flag("tvSplitSide", "tvside", { "Nebeneinander", "Untereinander" })
  add("split", "tvside", "Bei 2 Spielern", val, press, nil, canSplit)
  val, press = flag("calm30", "calm30")
  add("split", "calm30", "Gleichmäßig 30 Bilder", val, press, "Ruhiger, wenn 60 nicht gehalten werden",
    function() return G.tvSplitAvail and game.frame_cap and true or false end)

  -- Ton
  add("audio", "ear", "Ton hier", function() return G.TVSOUND.earOn() and "An" or "Am Fernseher" end,
    function() G.TVSOUND.toggleEar(); G.TVSOUND.update() end, nil, function() return G.TVSOUND.canChoose() end)
  add("audio", "audioout", "Ausgabe", function() return MP.audioOutLabel() end, function(dir) MP.cycleAudioOut(dir) end, nil,
    function() return game.audio_out and true or false end)
  add("audio", "engvol", "Motoren", function() return MP.VOL_NAMES[G.engVolIdx or 3] or "Normal" end, function(dir) MP.cycleEngVol(dir) end)
  add("audio", "bgmvol", "Musik", function() return MP.VOL_NAMES[G.bgmVolIdx or 3] or "Normal" end, function(dir) MP.cycleBgmVol(dir) end)
  add("audio", "sfxvol", "Geräusche", function() return MP.VOL_NAMES[G.sfxVolIdx or 3] or "Normal" end, function(dir) MP.cycleSfxVol(dir) end)

  -- Steuerung
  add("ctrl", "imu", "Lenken durch Neigen", function() return onOff(G.IN.tiltOn()) end, function() G.IN.toggleTilt() end, nil,
    function() return G.hasImu end)
  add("ctrl", "imuzero", function() return G.IN.justZeroed() and "Genullt! So geht es geradeaus" or "Neigung nullen" end, nil,
    function() G.IN.zeroTilt() end, "Gerät so halten, wie es geradeaus gehen soll", function() return G.hasImu and G.IN.tiltOn() end, { silent = true })
  val, press = flag("gasManual", "gasman", { "Selbst geben", "Von allein" })
  add("ctrl", "gasman", "Gas am Controller", val, press, nil, function() return G.IN.padApi end)
  add("ctrl", "pads", "Controller: Namen und Tasten", nil, function() G.PADPAGE.open() end, nil, function() return G.PADPAGE.allowed() end, { silent = true })
  for _, t in ipairs({ { "kbd", "Tastatur" }, { "turn", "Bildschirm drehen" } }) do                    -- nur Tab5
    local o = G.IN.TAB5[t[1]]
    add("ctrl", t[1], t[2], function() return o.names[o.sel] end, function(dir) G.IN.cycleTab5(o, dir) end, nil, function() return o.set ~= nil end)
  end
  val, press = flag("assistOn", "assist3")
  add("ctrl", "assist", "Lenkhilfe", val, press, "Hält dich auf der Bahn, auch auf Abkürzungen")

  -- Rennen und Regeln. Tageszeit und Wetter gibt es nur, wo die App sie malen kann (nicht auf dem Tab5).
  link("race", "sky", "Tageszeit und Wetter", NEXT_RACE, function() return G.ATMO.available() end)
  add("sky", "wtime", "Tageszeit", function() return G.WEATHER.timeLabel() end, function(dir) G.WEATHER.cycleTime(dir) end)
  add("sky", "wsky", "Wetter", function() return G.WEATHER.SKIES[G.WEATHER.sky] end, function(dir) G.WEATHER.cycleSky(dir) end)
  add("race", "obst", "Hindernisse", function() return G.OBST.label() end, function(dir) G.OBST.cycle(dir) end, NEXT_RACE)
  add("race", "signs", "Zeichen gut und schlecht", function() return G.SIGNS.label() end, function() G.SIGNS.cycle() end, "Was hilft und was schadet, auf der Strecke markiert")
  add("race", "wear", "Verschleiß", function() return G.WEAR.label() end, function() G.WEAR.cycle() end, "Karts gehen kaputt. " .. NEXT_RACE)
  add("race", "spin", "Drehen bei Treffern", function() return G.SPIN.label() end, function(dir) G.SPIN.cycle(dir) end, NEXT_RACE)
  add("race", "free", "Freies Fahren", function() return onOff(G.freeDrive) end, function() G.FREE.toggle() end, "Umdrehen und rückwärts fahren erlaubt")
  -- "Strecken-Info" traegt core/track_info.lua hier ein

  -- Info
  local function appMenu() return game.app_menu and true or false end
  local function still() MP.verTapCount = 0 end
  add("info", "info_ver", "Version", function() return G.APP_VERSION or "3.0" end, function()
    local now = game.time()
    MP.verTapCount = (now - (MP.verTapAt or 0) > 2.5 and 0 or MP.verTapCount or 0) + 1
    MP.verTapAt = now
    if MP.verTapCount >= 3 then MP.verTapCount = 0; SET.open("dev", "victory") else sfx.play("click") end
  end, nil, nil, { kind = "info", silent = true })
  add("info", "info_sys", "Gerät", function()
    local ip = net and net.local_ip and net.local_ip() or ""
    return (G.pipeAvail and "M5Stack Tab5" or "Android") .. (ip ~= "" and " · " .. ip or "")
  end, still, nil, nil, { kind = "info" })
  add("info", "info_stats", function() return string.format("%d Strecken  ·  %d Fahrer  ·  %d Cups", #G.TRACKS, #G.DRIVERS, #G.GP_CUPS) end,
    nil, still, nil, nil, { kind = "info" })

  -- Werkstatt: dreimal auf die Version tippen
  add("dev", "dev_cheer", "Siegerehrung mit Jubel", nil, function() MP.launchDevCelebration("cheer") end, nil, nil, { kind = "primary", silent = true })
  add("dev", "dev_boo", "Siegerehrung mit Buhrufen", nil, function() MP.launchDevCelebration("boo") end, nil, nil, { kind = "warn", silent = true })
  link("dev", "dev_prog", "Fortschritt und Items")
  add("dev", "dev_shot", "Kamera-Modus", nil, function()
    SET.close()
    if G.DEVSHOT then G.DEVSHOT.start(G.DEVSHOT.customCfg) end
  end)
  add("dev", "dev_split", "Test geteilter Bildschirm", function() return ({ "Aus", "2 Fenster", "4 Fenster" })[clamp(G.tvSplitDevIdx or 1, 1, 3)] end,
    function(dir) G.tvSplitDevIdx = ((G.tvSplitDevIdx or 1) - 1 + dir) % 3 + 1 end, nil, canSplit)
  add("dev_prog", "dev_unlock", "Alles offen (Test)", function() return onOff(G.PROG.devUnlockAll) end, function()
    local P = G.PROG
    P.devUnlockAll = not P.devUnlockAll
    if not P.devUnlockAll then
      G.GARAGE.sync()
      if not P.isEffectUnlocked(P.fxSkin) then P.fxSkin = 1 end
      if not P.isGliderUnlocked(P.gliderSkin) then P.gliderSkin = 1 end
    end
    if G.prepareMenuSprites then G.prepareMenuSprites() end
  end)
  add("dev_prog", "dev_grant_step", "5 Aufgaben und 3 Leckerlis schenken", nil, function() G.PROG.grantStepProgress() end, nil, nil, { kind = "primary", sound = "victory" })
  add("dev_prog", "dev_unlock_perm", "Alles dauerhaft freischalten", nil, function() G.PROG.unlockAllPermanent() end, nil, nil, { kind = "primary", sound = "victory" })
  add("dev_prog", "dev_item", "Item erzwingen", function() return G.PROG.DEV_ITEM_NAMES[(G.PROG.devForceItem or 0) + 1] or "Zufall" end,
    function(dir) G.PROG.devForceItem = ((G.PROG.devForceItem or 0) + dir) % (#(G.PROG.DEV_ITEM_IDS or {}) + 1) end)
  add("dev_prog", "dev_reset_prog", "Fortschritt löschen", nil, function() G.PROG.resetAll() end, nil, nil, { kind = "danger", sound = "spin" })

  -- ===== Eine Seite zusammenstellen =====

  --- Zeilen einer Seite ohne "Zurueck". flat: Unterseiten mit inline nicht als Knopf, sondern mit ihren Zeilen
  local function collect(page, flat, out)
    for _, row in ipairs(ROWS[page]) do
      local off = row.needs and row.needs()
      local shown = (not row.show or row.show()) and not (off and not G.GPU.available())
      if shown and row.to then
        local sub = collect(row.to, false, {})
        if flat and PAGES[row.to].inline then for _, it in ipairs(sub) do out[#out + 1] = it end
        elseif #sub > 0 then out[#out + 1] = { id = row.id, kind = "sub", label = row.label, hint = row.hint, row = row } end
      elseif shown then
        out[#out + 1] = { id = row.id, kind = row.kind or (row.value and "cycle" or "sub"), off = off and true or nil, hint = row.hint, row = row,
          label = type(row.label) == "function" and row.label() or row.label, value = off or row.value and row.value() or nil }
      end
    end
    return out
  end

  --- Zeilen einer Unterseite, zuletzt "Zurueck"
  function MP.getSubmenuItems(page)
    if page == "kick" then return G.KICK.items() end
    if not PAGES[page] then return {} end
    local items = collect(page, true, {})
    if #items >= MAX_ROWS then items = collect(page, false, {}) end
    if page == "info" and appMenu() then items[#items + 1] = { id = "app", kind = "sub", label = "Anderes Spiel, neu laden" } end
    items[#items + 1] = { id = "back", kind = "back", label = "Zurück" }
    return items
  end

  local function topRows(items)
    for _, t in ipairs({ { "gfx", "Bild", "Auflösung, Details und Effekte" }, { "audio", "Ton" }, { "ctrl", "Steuerung" },
      { "race", "Rennen und Regeln", "Hindernisse, Wetter, Drehen bei Treffern" } }) do
      items[#items + 1] = { id = "sub_" .. t[1], kind = "sub", label = t[2], hint = t[3] }
    end
  end

  -- Handy-App: Spiel wechseln und neu laden liegen in ihrem eigenen Menue
  function MP.getPauseItems()
    local p = MP.overlayPage or "root"
    if p == "settings" then
      local items = {}
      topRows(items)
      if appMenu() then items[#items + 1] = { id = "app", kind = "sub", label = "Anderes Spiel, neu laden" } end
      items[#items + 1] = { id = "back", kind = "back", label = "Zurück" }
      return items
    elseif PAGES[p] then return MP.getSubmenuItems(p) end
    local over = MP.active and MP.canEndRace()
    local items = { { id = "resume", kind = "primary", label = over and "Weiter zuschauen" or "Weiterfahren" } }
    if over then items[2] = { id = "endrace", kind = "warn", label = "Rennen jetzt beenden" }
    elseif not MP.active then items[2] = { id = "restart", kind = "sub", label = "Rennen neu starten" } end
    items[#items + 1] = { id = "sub_settings", kind = "sub", label = "Einstellungen" }
    items[#items + 1] = { id = "menu", kind = "warn", label = "Zum Hauptmenü" }
    if not over then items[#items + 1] = { id = "exit", kind = "danger", label = "Spiel beenden" } end
    return items
  end

  function MP.getMenuOptionsItems()
    local p = MP.overlayPage or "root"
    if PAGES[p] then return MP.getSubmenuItems(p) end
    local items = {}
    if G.KICK.offered() then items[1] = { id = "sub_kick", kind = "sub", label = "Spieler entfernen" } end
    topRows(items)
    if not (G.PARTY and G.PARTY.on) then                  -- der Name steht waehrend einer Party fest
      items[#items + 1] = { id = "name", kind = "cycle", label = "Dein Name", value = G.NAMES.mine ~= "" and G.NAMES.mine or "Keiner" }
    end
    items[#items + 1] = { id = "sub_info", kind = "sub", label = appMenu() and "Info und Spielwahl" or "Info" }
    items[#items + 1] = { id = "exit", kind = "danger", label = "Spiel beenden" }
    items[#items + 1] = { id = "close", kind = "back", label = "Zurück" }
    return items
  end

  --- Titel und kleine Zeile darunter: auf den Seiten die Erklaerung der angewaehlten Zeile
  function MP.getOverlayHeader(isPause, items)
    local p = MP.overlayPage or "root"
    local it = items and items[MP.pauseFocus]
    local hint = it and it.hint
    if PAGES[p] then
      local sub = PAGES[p].sub
      return PAGES[p].title, hint or type(sub) == "function" and sub() or sub
    end
    if not isPause then return "Optionen", hint end
    if p == "settings" then return "Einstellungen", hint end
    return "Pause", (G.TRACKS[G.trackIdx] and G.TRACKS[G.trackIdx].name or "") .. " · " .. G.PICK.valueOf(G.PICK.TIER)
  end

  -- ===== Lage der Zeilen =====

  -- Grosszuegig und mit dem Daumen zu treffen: Hoehe, erste Zeile, Abstand (ab 8 Zeilen gleich eng)
  local FIT = { [5] = { 36, 68, 44 }, [6] = { 32, 64, 38 }, [7] = { 28, 64, 32 } }
  local WIDE, TIGHT = { 42, 74, 52 }, { 25, 64, 28 }
  local first, firstPage = 0, nil                          -- um so viele Zeilen ist die Seite hochgeschoben

  --- Lage aller Zeilen: rects[i] oder nil (weggeschoben). bar = { Anfang, Anteil } je 0..1, wenn die Seite zu lang ist.
  --- Dann bleibt "Zurueck" unten stehen und nur die Zeilen darueber wandern.
  function SET.layout(count)
    local f = count <= 4 and WIDE or FIT[count] or TIGHT
    local h, y0, step = f[1], f[2], f[3]
    local rects, bar = {}, nil
    if firstPage ~= MP.overlayPage then first, firstPage = 0, MP.overlayPage end
    local function at(slot) return { x = BOX_X, y = y0 + (slot - 1) * step, w = BOX_W, h = h } end
    if count <= MAX_ROWS then
      first = 0
      for i = 1, count do rects[i] = at(i) end
    else
      local room, all = MAX_ROWS - 1, count - 1
      first = clamp(first, 0, all - room)
      for i = first + 1, first + room do rects[i] = at(i - first) end
      rects[count] = at(MAX_ROWS)
      bar = { first / all, room / all, y0, room * step - (step - h) }
    end
    return rects, bar, step
  end
  --- Angewaehlte Zeile ins Bild schieben
  local function reveal(count)
    local i, room = MP.pauseFocus, MAX_ROWS - 1
    if count > MAX_ROWS and i < count then first, firstPage = clamp(first, i - room, i - 1), MP.overlayPage end
  end

  -- ===== Blaettern =====

  local drag = nil                                         -- Finger auf einer langen Seite: { Seite, x, y, geschoben?, first }

  function SET.open(page, sound)
    MP.overlayPage, MP.pauseFocus, drag = page, 1, nil
    MP.resetMenuNav(0.10)
    sfx.play(sound or "click")
  end
  --- Tafel schliessen
  function SET.close()
    MP.paused, MP.menuQuitConfirm, MP.overlayPage, drag = false, false, "root", nil
  end

  --- Eine Seite zurueck; angewaehlt ist dann die Zeile, von der man kam
  local function stepBack(paused)
    local p = MP.overlayPage or "root"
    MP.verTapCount = 0
    if p == "root" then
      SET.close(); sfx.play("click")
      return "resume"
    end
    SET.open(PAGES[p] and (PAGES[p].parent or paused and "settings") or "root")
    for i, it in ipairs(paused and MP.getPauseItems() or MP.getMenuOptionsItems()) do
      if it.id == "sub_" .. p then MP.pauseFocus = i end
    end
    reveal(#(paused and MP.getPauseItems() or MP.getMenuOptionsItems()))
    return MP.overlayPage
  end

  --- Zeile einer Seite druecken. true = es gab sie
  local function run(id, dir)
    if id == "app" then game.app_menu(); sfx.play("click") return true end
    if id == "name" then MP.editName(function() if G.state == "mp_lobby" then MP.sendClientCfg() end end) return true end
    local to = id:match("^sub_(.+)$")
    if to and (PAGES[to] or to == "settings") then MP.verTapCount = 0; SET.open(to) return true end
    for _, rows in pairs(ROWS) do
      for _, row in ipairs(rows) do
        if row.id == id then
          if row.needs and row.needs() then sfx.play("spin") return true end
          if row.press then row.press(dir or 1) end
          if not row.silent then sfx.play(row.sound or "click") end
          return true
        end
      end
    end
    return false
  end

  function MP.execPauseAction(act, dir)
    if act == "back" then return stepBack(true)
    elseif act == "resume" then sfx.play("click"); SET.close(); G.menuTouchDown, G.touchCooldown = true, 0.2
    elseif act == "endrace" then sfx.play("click"); SET.close(); MP.endNow = MP.canEndRace()
    elseif act == "restart" then sfx.play("click"); SET.close(); G.PHYS.startRace()
    elseif act == "menu" then sfx.play("click"); MP.returnToMainMenu()
    elseif act == "exit" then sfx.play("click"); SET.close(); sfx.bgm(false); sfx.stop(); game.exit()
    elseif not run(act, dir) then return nil end
    return act
  end

  local function execMenuOption(id, dir)
    if id == "close" or id == "back" then stepBack(false)
    elseif id == "exit" then sfx.play("click"); sfx.stop(); game.exit()
    elseif not G.KICK.press(id) then run(id, dir) end
  end

  -- ===== Bedienen =====

  --- Finger. Kurze Seiten schalten beim Aufsetzen, lange erst beim Loslassen, weil man sie auch schieben kann.
  --- true = ein Finger ist da oder ging gerade weg, das Steuerkreuz wird dann nicht gefragt
  local function touch(items, touches, exec, back)
    local count, t = #items, touches[1]
    local rects, bar, step = SET.layout(count)
    local function tap(x, y)
      for i = 1, count do
        local r = rects[i]
        if r and G.KIT.inside(r, x, y) then
          MP.pauseFocus = i
          return exec(items[i].id, items[i].kind == "cycle" and x < LEFT_TAP and -1 or 1)
        end
      end
      if x < 136 or x > 504 or y < 20 or y > 312 then return back() end
    end
    if t and drag then
      drag.x = t.x
      if math.abs(t.y - drag.y) > DRAG then drag.moved = true end
      if drag.moved then first = clamp(drag.first + floor((drag.y - t.y) / step + 0.5), 0, max(0, count - MAX_ROWS)) end
      return true
    elseif t then
      if G.menuTouchDown or G.touchCooldown > 0 then return true end
      G.menuTouchDown, G.touchCooldown = true, 0.05
      if not bar then return true, tap(t.x, t.y) end
      drag = { page = MP.overlayPage, x = t.x, y = t.y, first = first }
      return true
    end
    G.menuTouchDown = false
    local d = drag
    drag = nil
    if not d or d.page ~= MP.overlayPage then return false end
    if not d.moved then return true, tap(d.x, d.y) end
    MP.pauseFocus = MP.pauseFocus < count and clamp(MP.pauseFocus, first + 1, first + MAX_ROWS - 1) or count
    return true
  end

  --- Beide Tafeln: items = Zeilen, exec(id, dir), back()
  local function update(dt, touches, conf, backEdge, items, exec, back)
    local count = #items
    MP.pauseFocus = clamp(MP.pauseFocus, 1, count)
    MP.pauseNavCd = max(0, MP.pauseNavCd - dt)
    local busy, act = touch(items, touches, exec, back)
    if busy then return act end

    local l, r, u, d = MP.pollMenuNav(dt)
    local cur = items[MP.pauseFocus]
    if u or d then
      MP.pauseFocus = (MP.pauseFocus - 1 + (d and 1 or -1)) % count + 1
      reveal(count)
      sfx.play("click")
      cur = items[MP.pauseFocus]
    elseif cur.kind == "cycle" and (l or r) then return exec(cur.id, l and -1 or 1)
    elseif cur.kind == "sub" and r then return exec(cur.id, 1)
    elseif cur.kind == "back" and l then return back() end
    if conf then return exec(cur.id, 1) elseif backEdge then return back() end
  end

  function MP.updatePauseMenu(dt, touches, conf, backEdge)
    return update(dt, touches, conf, backEdge, MP.getPauseItems(), MP.execPauseAction, function() return stepBack(true) end)
  end
  function MP.updateMenuSystemOverlay(dt, touches, conf, backEdge)
    update(dt, touches, conf, backEdge, MP.getMenuOptionsItems(), execMenuOption, function() stepBack(false) end)
  end
end
