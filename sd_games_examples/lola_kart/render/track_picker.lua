-- Lola-Kart 3D · Strecken- und Cup-Auswahl mit Bildern, fuer Menue-Schritt 4 und Lobby-Schritt 4
--
-- Einzelrennen: eine Karte je Strecke und "Zufall" (Fokus 1..N+1). Grand Prix: ein Cup je Zeile (Fokus 1..5).
-- Rechts stehen Rekord, Tempo, Gegner, Runden, Tageszeit, Wetter und der Startknopf. Wo getippt wird und wohin das Steuerkreuz
-- springt, steht nur hier; Menue und Lobby reichen ihre Eingaben durch:
--
--   PICK.touch(x, y, host)              Fingertipp; liefert die neue Fokusnummer oder nil
--   PICK.move(f, l, r, u, d, host)      Steuerkreuz; liefert die neue Fokusnummer, "tabs" (oben raus) oder "foot"
--   PICK.confirm(f, host)               A-Taste
--   host = { start = fn, changed = fn }       changed() nach jeder Aenderung (Lobby: an die Mitspieler senden)
return function(G)
  local KIT, MP = G.KIT, G.MP
  local PICK = {}
  G.PICK = PICK

  PICK.TIER, PICK.AI, PICK.LAPS, PICK.TIME, PICK.SKY = 311, 312, 313, 314, 315
  local EDIT, RESUME, START = MP.FOCUS_EDIT, MP.FOCUS_KART, MP.FOCUS_START

  local R_START  = { x = 424, y = 244, w = 204, h = 58 }
  local R_RESUME = { x = 424, y = 212, w = 204, h = 26 }
  local R_LOW    = { x = 424, y = 264, w = 204, h = 38 }                       -- Start, wenn darueber "Weiter" steht
  local R_EDIT   = { x = 338, y = 262, w = 70, h = 26 }
  local ROWS = {
    { id = PICK.TIER, r = { x = 424, y = 116, w = 204, h = 27 } },
    { id = PICK.AI,   r = { x = 424, y = 147, w = 204, h = 27 } },
    { id = PICK.LAPS, r = { x = 424, y = 178, w = 204, h = 27 } },
  }
  -- Tageszeit und Wetter nur, wo die App sie malen kann (nicht auf dem Tab5): Dann ruecken die Zeilen zusammen
  local SKY = G.ATMO.available()
  if SKY then
    ROWS[4], ROWS[5] = { id = PICK.TIME }, { id = PICK.SKY }
    for i, row in ipairs(ROWS) do row.r = { x = 424, y = 88 + i * 24.5, w = 204, h = 22 } end
    R_RESUME.y, R_RESUME.h = 236, 22
  end
  local TIER_NAMES = { "Gemütlich", "Flott", "Turbo" }
  local AI_NAMES = { "Leicht", "Normal", "Profi" }
  local MEDALS = { "Gold", "Silber", "Bronze" }
  local COLS = 4

  local function isGp() return G.gameMode == "gp" end
  local function count() return isGp() and #G.GP_CUPS or #G.TRACKS + 1 end      -- mit "Zufall"

  local function trackRect(i)
    return { x = 12 + ((i - 1) % COLS) * 102, y = 34 + (i - 1) // COLS * 68, w = 98, h = 63 }
  end
  local function cupRect(i) return { x = 12, y = 34 + (i - 1) * 54, w = 404, h = 50 } end
  local function cellRect(i) return isGp() and cupRect(i) or trackRect(i) end

  -- ===== Auswaehlen =====

  local function changed(host) if host.changed then host.changed() end end

  local function choose(i, host)
    if isGp() then
      G.selGpCup = i
      game.save_kv("gpcup", i)
    elseif i <= #G.TRACKS then
      G.trackIdx = i
      game.save_kv("track", i)
    end
    changed(host)
  end

  function PICK.current() return isGp() and G.clamp(G.selGpCup or 1, 1, #G.GP_CUPS) or G.clamp(G.trackIdx or 1, 1, #G.TRACKS) end

  -- Um welche Strecke geht es? nil im Grand Prix, dort zaehlt die Wahl fuer alle Rennen im Freien
  local function skyTrack() return not isGp() and PICK.current() or nil end

  -- Hat die Strecke (oder eine im Cup) Tageszeiten und Wetter? Sonst steht dort nur ein Hinweis und nichts ist waehlbar.
  local function hasSky()
    if not SKY then return false end
    local on = G.WEATHER.TRACKS
    if not isGp() then return on[PICK.current()] ~= nil end
    for _, tid in ipairs(G.getGpTracks(PICK.current())) do if on[tid] then return true end end
    return false
  end
  local function rowCount() return hasSky() and #ROWS or 3 end

  --- Tempo, Gegner, Runden, Tageszeit oder Wetter weiterschalten (auch vom Rennen-Schritt der Lobby benutzt).
  function PICK.cycle(id, dir, host)
    if id == PICK.TIER then
      G.speedTier = (G.speedTier - 1 + dir) % #G.SPEED_TIERS + 1
      game.save_kv("tier", G.speedTier)
    elseif id == PICK.AI then
      G.aiDiff = (G.aiDiff - 1 + dir) % #G.AI_DIFFS + 1
      game.save_kv("aidiff", G.aiDiff)
    elseif id == PICK.LAPS then
      G.cycleLapMode(dir)
    elseif id == PICK.TIME then G.WEATHER.cycleTime(dir)
    else G.WEATHER.cycleSky(dir) end
    sfx.play("click")
    changed(host)
  end

  function PICK.valueOf(id)
    if id == PICK.TIER then return TIER_NAMES[G.speedTier] or "" end
    if id == PICK.AI then return AI_NAMES[G.aiDiff] or "" end
    if id == PICK.TIME then return G.WEATHER.timeLabel() end
    if id == PICK.SKY then return G.WEATHER.skyLabel(skyTrack()) end
    return (G.lapMode or 0) == 0 and "Automatisch" or tostring(G.lapMode)
  end

  local function randomTrack(host)
    local i = math.random(1, #G.TRACKS - 1)
    if i >= G.trackIdx then i = i + 1 end
    choose(i, host)
    sfx.play("victory")
    return i
  end

  -- Ein angefangener Cup laesst sich nur allein fortsetzen
  local function saved() return isGp() and G.state == "menu" and G.getCupProgress(G.selGpCup) or nil end
  local function startRect() return SKY and saved() and R_LOW or R_START end
  local function canEdit() return isGp() and G.getGpCup(G.selGpCup).isCustom end

  function PICK.confirm(f, host)
    if f >= PICK.TIER and f <= PICK.SKY then PICK.cycle(f, 1, host)
    elseif f == EDIT then MP.openCustomCupEditor()
    elseif f == RESUME then G.PHYS.resumeGrandPrix(G.selGpCup)
    elseif not isGp() and f == #G.TRACKS + 1 then return randomTrack(host)
    else
      if f <= count() then choose(f, host) end
      sfx.play("click")
      host.start()
    end
    return f
  end

  function PICK.touch(x, y, host)
    if canEdit() and KIT.inside(R_EDIT, x, y) then MP.openCustomCupEditor() return EDIT end
    for i = 1, count() do
      if KIT.inside(cellRect(i), x, y) then
        if i == PICK.current() or i > #G.TRACKS then return PICK.confirm(i, host) end   -- zweiter Tipp startet
        choose(i, host)
        sfx.play("click")
        return i
      end
    end
    for i = 1, rowCount() do
      local row = ROWS[i]
      if KIT.inside(row.r, x, y) then PICK.cycle(row.id, x < row.r.x + 125 and -1 or 1, host) return row.id end
    end
    if saved() and KIT.inside(R_RESUME, x, y) then return PICK.confirm(RESUME, host) end
    if KIT.inside(startRect(), x, y) then return PICK.confirm(START, host) end
  end

  -- ===== Steuerkreuz =====

  -- Rechte Spalte von oben nach unten
  local function column()
    local c = {}
    for i = 1, rowCount() do c[i] = ROWS[i].id end
    if saved() then c[#c + 1] = RESUME end
    c[#c + 1] = START
    return c
  end

  function PICK.move(f, l, r, u, d, host)
    local n, cols = count(), isGp() and 1 or COLS
    if f <= n then
      local to = f
      if l then to = (f - 1) % cols > 0 and f - 1 or f
      elseif r then
        if f % cols == 0 or f == n then return canEdit() and EDIT or START end
        to = f + 1
      elseif u then
        if f <= cols then return "tabs" end
        to = f - cols
      elseif d then
        if f + cols > n then return "foot" end
        to = f + cols
      end
      choose(to, host)
      return to
    end
    if f == EDIT then
      if r or d then return START end
      return PICK.current()
    end
    local c = column()
    local at = #c
    for i, id in ipairs(c) do if id == f then at = i end end
    if u then return at > 1 and c[at - 1] or "tabs" end
    if d then return at < #c and c[at + 1] or "foot" end
    if at <= rowCount() then PICK.cycle(f, l and -1 or 1, host) return f end
    if l then return canEdit() and EDIT or PICK.current() end
    return f
  end

  -- ===== Bilder =====

  local thumbs, wanted = {}, false

  local function loadThumbs()
    if wanted then return end
    wanted = true
    G.LOADER.run("trackthumbs", function()
      for i = 1, #G.TRACKS do
        thumbs[i] = gfx.load_sprite("sprites/thumb_track" .. i .. ".png")
        G.LOADER.pause()
      end
    end)
  end

  function PICK.thumb(i, x, y, w)
    loadThumbs()
    if thumbs[i] then gfx.sprite_smooth(thumbs[i], x, y, false, w / 184) end
  end

  function PICK.free()
    G.LOADER.drop("trackthumbs")
    for _, t in pairs(thumbs) do gfx.free_sprite(t) end
    thumbs, wanted = {}, false
  end

  -- ===== Zeichnen =====

  local function frame(r, focus, active)
    if focus then KIT.panel(r.x - 4, r.y - 3, r.w + 8, r.h + 6, 10, KIT.WHITE) end
    KIT.panel(r.x - 1, r.y - 1, r.w + 2, r.h + 2, 8, (focus or active) and KIT.YELLOW or KIT.PANEL)
  end

  local function drawTracks(f)
    for i = 1, #G.TRACKS do
      local r = trackRect(i)
      local on = f == i or G.trackIdx == i
      frame(r, f == i, G.trackIdx == i)
      PICK.thumb(i, r.x + 2, r.y + 2, r.w - 4)
      local name, size = KIT.de(G.TRACKS[i].name), 7
      while size > 4.75 and KIT.titleWidth(name, size) > r.w - 6 do size = size - 0.25 end      -- lange Namen kleiner statt gekuerzt
      KIT.title(r.x + r.w / 2, r.y + r.h - 8 - size / 2, KIT.fit(name, size, r.w - 4), size, on and KIT.INK or KIT.WHITE, nil, 0.5)
      local done = G.PROG and G.PROG.trackMissionCount(i) or 0
      for k = 1, 3 do KIT.panel(r.x + r.w - 7 - k * 9, r.y + 5, 7, 7, 3, k <= 3 - done and KIT.INK or KIT.YELLOW, k <= 3 - done and 130 or 255) end
    end
    local r = trackRect(#G.TRACKS + 1)
    frame(r, f == #G.TRACKS + 1, false)
    KIT.panel(r.x + 1, r.y + 1, r.w - 2, r.h - 2, 7, KIT.PINK)
    KIT.icon("roulette", r.x + r.w / 2 - 17, r.y + 8, 34)
    KIT.title(r.x + r.w / 2, r.y + r.h - 13, "Zufall", 9, KIT.WHITE, nil, 0.5)
  end

  local function recordText(ci)
    local pts, medal = G.getGpRecord(ci, G.speedTier)
    if pts <= 0 then return "noch kein Pokal" end
    return string.format("%s  %d von %d", MEDALS[medal] or "Bestwert", pts, #G.getGpTracks(ci) * G.GP_POINTS[1])
  end

  local function drawCups(f)
    for ci, cup in ipairs(G.GP_CUPS) do
      local r, list, active = cupRect(ci), G.getGpTracks(ci), G.selGpCup == ci
      frame(r, f == ci, active)
      local on = active or f == ci
      if not on then KIT.panel(r.x + 1, r.y + 1, r.w - 2, r.h - 2, 7, KIT.CARD) end
      KIT.title(r.x + 10, r.y + 10, KIT.de(cup.name), 11, on and KIT.INK or KIT.WHITE)
      KIT.text(r.x + 10, r.y + 28, #list .. " Rennen", 7, on and KIT.INK or KIT.SOFT)
      KIT.text(r.x + 10, r.y + 38, recordText(ci), 6.5, on and KIT.INK or KIT.SOFT)
      local x0, w = r.x + 138, 66
      local x1 = r.x + r.w - 8 - ((cup.isCustom and active) and 76 or 0)
      local step = math.min(w + 3, (x1 - x0 - w) / math.max(1, #list - 1))
      for k, tid in ipairs(list) do
        local x = x0 + (k - 1) * step
        KIT.panel(x - 1, r.y + 9, w + 2, 32, 2, KIT.WHITE)
        PICK.thumb(tid, x, r.y + 10, w)
      end
    end
    if canEdit() then KIT.button(R_EDIT, "Ändern", 8, KIT.BLUE, KIT.INK, KIT.WHITE, f == EDIT) end
  end

  --- Alles zeichnen; f = Fokusnummer, label = Text des Startknopfs.
  function PICK.draw(f, label)
    if isGp() then drawCups(f) else drawTracks(f) end

    KIT.panel(420, 31, 212, 78, 9, KIT.PANEL, 225)
    local name, l1, l2
    if isGp() then
      local cup = G.getGpCup(G.selGpCup)
      name, l1, l2 = cup.name, #G.getGpTracks(G.selGpCup) .. " Rennen", "Rekord: " .. recordText(G.selGpCup)
    else
      local tr = PICK.current()
      name, l1 = G.TRACKS[tr].name, "Beste Runde  " .. G.fmtTime(G.bestLapAvg(tr))
      l2 = string.format("Aufgaben %d/3", G.PROG and G.PROG.trackMissionCount(tr) or 0)
      if G.PROG and tr >= 5 then l2 = l2 .. string.format("  ·  Leckerlis %d/%d", G.PROG.trackTreatsCount(tr)) end
    end
    name = KIT.de(name)
    local h = 12
    while h > 8 and KIT.titleWidth(name, h) > 194 do h = h - 0.5 end
    KIT.title(430, 40, name, h, KIT.YELLOW)
    KIT.text(430, 58, l1, 7.5, KIT.WHITE)
    KIT.text(430, 70, l2, 7.5, KIT.SOFT)
    KIT.head(G.selDriver, 429, 82, 23)
    KIT.text(457, 90, KIT.fit(KIT.de(G.DRIVERS[G.selDriver].name .. "  ·  " .. G.KARTS[G.selKart].name), 7.5, 168), 7.5, KIT.WHITE)

    local laps = isGp() and "" or string.format("  (%d)", G.lapsFor(PICK.current()))
    KIT.choice(ROWS[1].r, "Tempo", PICK.valueOf(PICK.TIER), f == PICK.TIER)
    KIT.choice(ROWS[2].r, "Gegner", PICK.valueOf(PICK.AI), f == PICK.AI)
    KIT.choice(ROWS[3].r, "Runden", PICK.valueOf(PICK.LAPS) .. ((G.lapMode or 0) == 0 and laps or ""), f == PICK.LAPS)
    if hasSky() then
      KIT.choice(ROWS[4].r, "Tageszeit", PICK.valueOf(PICK.TIME), f == PICK.TIME)
      KIT.choice(ROWS[5].r, "Wetter", PICK.valueOf(PICK.SKY), f == PICK.SKY)
    elseif SKY then
      local r = ROWS[4].r
      KIT.panel(r.x, r.y, r.w, 46.5, 7, KIT.PANEL, 150)
      KIT.text(r.x + 9, r.y + 11, "Tageszeit und Wetter wählbar auf", 7.5, KIT.SOFT)
      local size = 7.5
      while size > 5.5 and KIT.textWidth(G.WEATHER.WHERE, size) > r.w - 14 do size = size - 0.25 end
      KIT.text(r.x + 9, r.y + 27, KIT.fit(G.WEATHER.WHERE, size, r.w - 14), size, KIT.SOFT)
    end

    local s = saved()
    if s then KIT.button(R_RESUME, "Weiter bei Rennen " .. (s.race + 1), 9, KIT.GREEN, KIT.GREEN_DK, KIT.WHITE, f == RESUME) end
    KIT.button(startRect(), label, 18, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, f == START)
  end
end
