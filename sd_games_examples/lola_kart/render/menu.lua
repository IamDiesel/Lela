-- Lola-Kart 3D · Hauptmenue: Startbild, Fahrer, Kart und Strecke, Anzeige und Bedienung an einer Stelle
--
-- G.menuStep: 1 = Startbild, 2 = Fahrer, 3 = Kart, 4 = Strecke oder Cup (render/track_picker.lua).
-- Vom Startbild aus fuehrt "Garage" nur ueber Fahrer und Kart und dann zurueck (MENU.garage = true).
-- MP.menuFocus haelt die Fokusnummer der Seite; 101..104 = Reiter oben, 202 = Optionen unten rechts.
--
--   MENU.draw()                       Seite zeichnen
--   MENU.touch(x, y)                  Fingertipp
--   MENU.pad(dt, confEdge, backEdge)  Steuerkreuz, A, B
--   MENU.free()                       Bilder des Startbilds freigeben (vor dem Rennen)
return function(G)
  local KIT, MP, PICK = G.KIT, G.MP, G.PICK
  local MENU = { garage = false }
  G.MENU = MENU
  local floor, sin, min, max = math.floor, math.sin, math.min, math.max
  local inside, de = KIT.inside, KIT.de

  local TAB_W, OPTIONS = 148, 202
  local R_OPTIONS = { x = 548, y = 309, w = 80, h = 19 }

  local function setMode(gp)
    G.gameMode = gp and "gp" or "single"
    game.save_kv("mode", gp and 1 or 2)
  end

  local function openOptions() MP.openOptionsOverlay() sfx.play("click") end

  local function goTo(step)
    sfx.play("click")
    MP.setMenuStep(step)
  end

  -- ===== Schritt 1: Startbild =====

  local START = {
    { title = "Gemeinsam",    sub = function() return "2 bis 6 Spieler" end, go = function() sfx.play("click") MP.enterLobby() end },
    { title = "Pfotenparty",  sub = function() return "Mit Minispielen" end, go = function() sfx.play("click") G.PARTY.openSetup() end },
    { title = "Grand Prix",   sub = function() return #G.GP_CUPS .. " Cups" end, go = function() setMode(true) MENU.garage = false goTo(2) end },
    { title = "Einzelrennen", sub = function() return #G.TRACKS .. " Strecken" end, go = function() setMode(false) MENU.garage = false goTo(2) end },
    { title = "Garage",       sub = function() return "Karts, Mods, Kostüme" end, go = function() MENU.garage = true goTo(2) end },
  }
  local N, TASKS, STARTOPT, QUIT = #START, #START + 1, #START + 2, #START + 3      -- Fokusnummern: Knoepfe, Aufgaben, Optionen, Beenden
  local R_TASKS = { x = 484, y = 300, w = 144, h = 26 }
  local R_STARTOPT = { x = 28, y = 295, w = 106, h = 25 }      -- beide zusammen so breit wie die Knoepfe darueber
  local R_QUIT = { x = 140, y = 295, w = 106, h = 25 }
  local quitUntil = 0                 -- bis dahin fragt "Beenden" nach und nimmt den zweiten Druck an

  --- Spiel beenden, erst beim zweiten Druck: Der Knopf liegt gleich neben "Optionen".
  local function askQuit()
    sfx.play("click")
    if game.time() >= quitUntil then quitUntil = game.time() + 2.5 return end
    sfx.stop()
    game.exit()
  end

  local grow = { 0, 0, 0, 0, 0 }      -- 0..1: wie weit ein Knopf schon ausgefahren ist
  local enteredAt, lastDraw = 0, 0

  local function startRect(i) return { x = 28, y = 84 + (i - 1) * 42, w = 218, h = 37 } end

  -- Wer steht auf dem Startbild? Vorn der eigene Fahrer in seinem Kart, daneben und dahinter Freunde.
  local IN_KARTS = { "fox", "snuggles", "lola" }
  local CHEERING = { "boy", "orange", "peng_m", "girl" }
  local cast, castFor = nil, nil
  -- So gross stehen sie nur hier: eigene Bilder in vierfacher Groesse (tools/big_sprites). Am Tab5 bleiben die kleinen,
  -- sein Bildschirm zeigt das Spiel in 640 x 332 und der Speicher ist knapp.
  local function big() return G.FOLK.capable or nil end

  local function freeCast()
    if not cast then return end
    G.LOADER.drop("startcast")
    for _, c in ipairs(cast.cheer) do if c.spr then gfx.free_sprite(c.spr) end end
    cast, castFor = nil, nil
  end

  local function pickCast()
    if castFor == G.selDriver then return end
    freeCast()
    castFor, cast = G.selDriver, { karts = {}, cheer = {} }
    local byId = {}
    for d, drv in ipairs(G.DRIVERS) do byId[drv.id] = d end
    for _, id in ipairs(IN_KARTS) do
      if byId[id] ~= G.selDriver and #cast.karts < 2 then cast.karts[#cast.karts + 1] = byId[id] end
    end
    for _, id in ipairs(CHEERING) do
      if byId[id] ~= G.selDriver and #cast.cheer < 3 then cast.cheer[#cast.cheer + 1] = { id = id } end
    end
    local mine = cast
    G.LOADER.run("startcast", function()
      for _, c in ipairs(mine.cheer) do
        c.spr = gfx.load_sprite((big() and "sprites/big/podium_" or "sprites/podium_") .. c.id .. "_win_a.png")
        G.LOADER.pause()
      end
    end)
  end

  --- Gehoert dem Spieler schon ein Kostuem dieses Fahrers?
  local function anySkin(d)
    for n = 1, #G.DRIVERS[d].skins do
      if G.PROG and G.PROG.isDriverSkinUnlocked(d, n) then return true end
    end
    return false
  end

  --- Figur in ihrem Kart; cx = Mitte, by = Unterkante.
  local function drawKart(key, d, cx, by, scale)
    local kart, col = G.GARAGE.of(d)
    local t = G.GARAGE.look(key, d, kart, col, G.getDriverSkinActive(d), G.MODS.code(d), nil, big())
    G.ANIM.seated(t, cx, by, scale, game.time(), d)
  end

  local function hop(now, phase, height)      -- Huepfen: kurz oben, lange am Boden
    return -floor(max(0, sin(now * 5 + phase)) ^ 2 * height * 2 + 0.5) / 2
  end

  local function drawCast(now)
    pickCast()
    local t = now - enteredAt
    local function slide(delay) return 260 * max(0, 1 - (t - delay) * 3.2) ^ 3 end      -- von rechts herein
    local spots = { { 400, 200, 1.42 }, { 582, 206, 1.30 }, { 486, 202, 1.46 } }
    for i, c in ipairs(cast.cheer) do
      local s = spots[i]
      if c.spr then gfx.sprite_smooth(c.spr, s[1] - 42 * s[3] + slide(0.25), s[2] - 92 * s[3] + hop(now, i * 2.1, 7), false, big() and s[3] / 4 or s[3]) end
    end
    local bob = floor(sin(now * 9) * 1.4 + 0.5) / 2
    if cast.karts[1] then drawKart("start2", cast.karts[1], 352 + slide(0.12), 272 - bob, 1.42) end
    if cast.karts[2] then drawKart("start3", cast.karts[2], 572 + slide(0.18), 270 + bob, 1.36) end
    drawKart("start1", G.selDriver, 462 + slide(0), 312 + bob, 1.95)
  end

  local function drawStart(f, now)
    if now - lastDraw > 0.4 then enteredAt = now end      -- Seite neu geoeffnet
    local dt = min(0.05, now - lastDraw)
    lastDraw = now
    KIT.backdrop("ui_start")
    drawCast(now)
    MENU.logo = MENU.logo or gfx.load_sprite("sprites/ui_logo.png")
    if MENU.logo then gfx.sprite_smooth(MENU.logo, 22, 14 + floor(sin(now * 1.7) * 2 + 0.5) / 2, false, 0.55) end

    for i, b in ipairs(START) do
      local on, r = f == i, startRect(i)
      grow[i] = grow[i] + ((on and 1 or 0) - grow[i]) * min(1, dt * 16)
      local g = grow[i]
      r.w, r.y, r.h = r.w + 22 * g, r.y - 2 * g, r.h + 4 * g
      if on then KIT.panel(r.x - 3, r.y - 3, r.w + 6, r.h + 6, 13, KIT.WHITE) end
      KIT.panel(r.x, r.y, r.w, r.h, 11, on and KIT.PINK_DK or KIT.INK, on and 255 or 225)
      KIT.panel(r.x, r.y, r.w, r.h - 4, 11, on and KIT.PINK or KIT.PANEL, on and 255 or 225)
      local size = on and 16 or 14
      KIT.title(r.x + 13, r.y + (r.h - 4 - size) / 2, b.title, size, KIT.WHITE)
      KIT.text(r.x + r.w - 13, r.y + (r.h - 4 - 7) / 2, b.sub(), 7, KIT.WHITE, 1)
    end

    KIT.button(R_STARTOPT, "Optionen", 10, KIT.BLUE, KIT.INK, KIT.WHITE, f == STARTOPT)
    local sure = now < quitUntil
    KIT.button(R_QUIT, sure and "Wirklich?" or "Beenden", 10, sure and KIT.RED or KIT.PANEL, sure and KIT.RED_DK or KIT.INK, KIT.WHITE, f == QUIT)
    if G.PROG then
      if f == TASKS then KIT.panel(R_TASKS.x - 3, R_TASKS.y - 3, R_TASKS.w + 6, R_TASKS.h + 6, 10, KIT.WHITE) end
      KIT.panel(R_TASKS.x, R_TASKS.y, R_TASKS.w, R_TASKS.h, 8, KIT.PANEL, f == TASKS and 255 or 215)
      if G.sprTrophy then gfx.sprite_smooth(G.sprTrophy, R_TASKS.x + 6, R_TASKS.y + 1, false, 0.28) end
      KIT.text(R_TASKS.x + R_TASKS.w - 10, R_TASKS.y + 9, string.format("%d von %d Aufgaben",
        G.PROG.totalProgressDone(), G.PROG.totalProgressMax()), 8, KIT.WHITE, 1)
    end
    if MP.hasPad then
      KIT.title(566, 12, "A", 8, KIT.YELLOW, KIT.INK)      -- oben rechts am Himmel, unten ist alles belegt
      KIT.title(578, 12, "Auswählen", 8, KIT.WHITE, KIT.INK)
    end
  end

  local function startConfirm(f)
    if f <= N then START[f].go()
    elseif f == TASKS then MP.openProgressModal(1)
    elseif f == QUIT then askQuit()
    else openOptions() end
  end

  local function startHit(x, y)
    for i = 1, N do if inside(startRect(i), x, y) then return i end end
    if inside(R_TASKS, x, y) and G.PROG then return TASKS end
    if inside(R_STARTOPT, x, y) then return STARTOPT end
    if inside(R_QUIT, x, y) then return QUIT end
  end

  local function startMove(f, l, r, u, d)
    if f <= N then
      if u then return max(1, f - 1) end
      if d then return f < N and f + 1 or STARTOPT end
      return r and TASKS or f
    end
    if u then return N end
    local row = { STARTOPT, QUIT, G.PROG and TASKS or nil }      -- untere Reihe von links nach rechts
    for i, id in ipairs(row) do
      if id == f then return row[i + (r and 1 or 0) - (l and 1 or 0)] or f end
    end
    return f
  end

  -- ===== Schritt 2: Fahrer =====

  local nD, COLS = #G.DRIVERS, 5
  local RANDOM, SKIN, NEXT2 = nD + 1, nD + 2, nD + 3
  local ROWS = nD // COLS + 1      -- "Zufall" steht hinter dem letzten Fahrer und fuellt den Rest der Reihe
  local R_SKIN = { x = 418, y = 224, w = 200, h = 26 }
  local R_NEXT2 = { x = 418, y = 257, w = 200, h = 42 }
  local R_SHOW = { x = 408, y = 34, w = 220, h = 186 }

  local function tile(i)
    local col, row = (i - 1) % COLS, (i - 1) // COLS
    return { x = 12 + col * 78.5, y = 34 + row * 91, w = i == RANDOM and (COLS - col) * 78.5 - 5 or 73.5, h = 86 }
  end

  --- Schriftgroesse, mit der txt in die Breite w passt, hoechstens size
  local function sizeFor(width, txt, size, w)
    while size > 5 and width(txt, size) > w do size = size - 0.2 end
    return size
  end

  local function drawDrivers(f, now)
    for i = 1, RANDOM do
      local r, foc, sel = tile(i), f == i, i == G.selDriver
      if foc then KIT.panel(r.x - 3, r.y - 3, r.w + 6, r.h + 6, 12, KIT.WHITE) end
      local rgb = i <= nD and G.DRIVERS[i].col
      local col = foc and KIT.YELLOW or (rgb and gfx.rgb(rgb[1] * 6 // 10 + 14, rgb[2] * 6 // 10 + 14, rgb[3] * 6 // 10 + 22) or KIT.PINK)
      KIT.panel(r.x, r.y, r.w, r.h, 10, col)
      if i <= nD then
        local t = G.GARAGE.thumb(i)
        local up = foc and floor(sin(now * 8) * 2 + 0.5) / 2 or 0
        G.ANIM.seated(t, r.x + r.w / 2, r.y + 72 + up, 0.66, now, i)
        KIT.panel(r.x + 3, r.y + r.h - 16, r.w - 6, 13, 5, KIT.INK, 170)
        local name = de(G.DRIVERS[i].name)
        KIT.title(r.x + r.w / 2, r.y + r.h - 12.5, name, sizeFor(KIT.titleWidth, name, 7, r.w - 9), KIT.WHITE, nil, 0.5)
        if sel then
          KIT.panel(r.x + r.w - 34, r.y + 4, 30, 12, 5, KIT.WHITE)
          KIT.text(r.x + r.w - 19, r.y + 7, "Dabei", 6, KIT.GREEN_DK, 0.5)
        end
      else
        KIT.icon("roulette", r.x + r.w / 2 - 22, r.y + 14, 44)
        KIT.title(r.x + r.w / 2, r.y + r.h - 16, "Zufall", 9, foc and KIT.INK or KIT.WHITE, nil, 0.5)
      end
    end

    -- Rechts gross: der angewaehlte Fahrer in seinem Fahrzeug
    local d = f <= nD and f or G.selDriver
    local drv = G.DRIVERS[d]
    KIT.panel(408, 34, 220, 272, 12, KIT.PANEL, 225)
    KIT.title(518, 43, de(drv.name), 15, KIT.YELLOW, nil, 0.5)
    local t = G.GARAGE.thumb(d)
    G.ANIM.seated(t, 518, 198 + floor(sin(now * 6) * 2 + 0.5) / 2, 1.4, now, d)
    -- Kostueme: durchschalten, sobald eines frei ist. Was noch fehlt, steht im Feld oder, wenn es angewaehlt ist, darueber.
    local missing, need
    if G.PROG then missing, need = G.PROG.nextDriverSkin(d) end
    local some = anySkin(d)
    if some and missing and f == SKIN then
      local txt = de(missing) .. ": " .. need
      KIT.text(518, 206, txt, sizeFor(KIT.textWidth, txt, 6.5, 208), KIT.YELLOW, 0.5)
    else
      KIT.text(518, 206, KIT.fit(de(G.getQuip(d, "start")), 7.5, 206), 7.5, KIT.WHITE, 0.5)
    end
    if some then
      KIT.choice(R_SKIN, "Kostüm", de(drv.skins[G.getDriverSkinActive(d)] or "Original"), f == SKIN)
    else
      if f == SKIN then KIT.panel(R_SKIN.x - 2, R_SKIN.y - 2, R_SKIN.w + 4, R_SKIN.h + 4, 8, KIT.WHITE) end
      KIT.panel(R_SKIN.x, R_SKIN.y, R_SKIN.w, R_SKIN.h, 7, KIT.INK, 200)
      if missing then
        KIT.text(518, 227, "Kostüm „" .. de(missing) .. "“ gibt es für", 6.5, KIT.SOFT, 0.5)
        KIT.text(518, 238, KIT.fit(de(need), 6.5, 190), 6.5, KIT.YELLOW, 0.5)
      else
        KIT.text(518, 233, "Trägt nur das Original", 6.5, KIT.SOFT, 0.5)
      end
    end
    KIT.button(R_NEXT2, "Weiter", 16, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, f == NEXT2)
  end

  local function driversHit(x, y)
    for i = 1, RANDOM do if inside(tile(i), x, y) then return i end end
    if inside(R_SKIN, x, y) then return SKIN, x < R_SKIN.x + R_SKIN.w / 2 and -1 or 1 end
    if inside(R_NEXT2, x, y) or inside(R_SHOW, x, y) then return NEXT2 end
  end

  local function driversConfirm(f, touched, dir)
    if f <= nD then
      local same = G.selDriver == f
      MP.menuFocus = f
      G.GARAGE.select(f)
      if same or not touched then goTo(3) else sfx.play("click") end      -- erster Tipp waehlt, zweiter geht weiter
    elseif f == RANDOM then
      local pick = math.random(1, nD)
      MP.menuFocus = pick
      G.GARAGE.select(pick)
      sfx.play("victory")
    elseif f == SKIN then
      local ok = G.PROG and G.PROG.cycleDriverSkin(G.selDriver, dir)
      if ok then G.GARAGE.loadDriver() end
      sfx.play(ok and "victory" or "click")
    else goTo(3) end
  end

  local function driversMove(f, l, r, u, d)
    if f <= RANDOM then
      local row, col = (f - 1) // COLS, (f - 1) % COLS
      if l then return col > 0 and f - 1 or f end
      if r then return f < RANDOM and col < COLS - 1 and f + 1 or (row < ROWS - 1 and SKIN or NEXT2) end
      if u then return row > 0 and f - COLS or "tabs" end
      return row < ROWS - 1 and min(RANDOM, f + COLS) or "foot"
    end
    if l and f == NEXT2 then return RANDOM end
    if u then return f == SKIN and "tabs" or SKIN end
    if d then return f == SKIN and NEXT2 or "foot" end
    if f == SKIN then driversConfirm(SKIN, false, l and -1 or 1) end
    return f
  end

  -- ===== Schritt 3: Kart, Farbe, Turbo-Effekt, Gleitschirm =====

  local nK, nC = #G.KARTS, #G.KART_COLORS
  local FX, GLIDER, BACK3, NEXT3, TOMODS = nK + nC + 1, nK + nC + 2, nK + nC + 3, nK + nC + 4, nK + nC + 5
  local R_FX     = { x = 282, y = 214, w = 166, h = 28, labelW = 42 }
  local R_GLIDER = { x = 456, y = 214, w = 166, h = 28, labelW = 48 }
  local R_BACK3  = { x = 282, y = 254, w = 78, h = 42 }
  local R_MODS   = { x = 367, y = 254, w = 116, h = 42 }
  local R_NEXT3  = { x = 490, y = 254, w = 132, h = 42 }

  local function kartOk(k) return not G.PROG or G.PROG.isKartUnlocked(k) end
  local function colOk(c) return not G.PROG or G.PROG.isColorUnlocked(c) end
  local function kartRect(k) local x, y, w, h = G.GARAGE.cell(k) return { x = x, y = y, w = w, h = h } end
  local function colRect(c) return { x = 282 + (c - 1) % 7 * 49, y = 162 + (c - 1) // 7 * 23, w = 45, h = 20 } end
  local function fxName() return G.EFFECT_SKINS[G.PROG and G.PROG.fxSkin or 1].name end
  local function gliderName() return G.GLIDER_SKINS[G.PROG and G.PROG.gliderSkin or 1].name end

  -- Kart (und Schirm) auf dem Podest links; behind: nur hinten herum schwenken, damit Motor und Heck zu sehen bleiben
  local function drawPreview(f, now, slot, kart, behind)
    KIT.panel(20, 58, 240, 122, 10, KIT.BLUE, 90)
    KIT.panel(70, 160, 140, 14, 7, KIT.INK, 130)      -- Schatten auf dem Boden
    G.SHOW.draw({
      what = f == GLIDER and "glide" or f == FX and "turbo" or behind and "swing" or "turn",
      cx = 140, by = 172 + sin(now * 6.5) * 1.3, scale = 1.12, now = now, wind = 114, kart = kart,
      model = G.K3D.on and { kart = G.KARTS[kart].id, driver = G.DRIVERS[G.selDriver].id .. G.skinSuffix(G.getDriverSkinActive(G.selDriver)),
        col = G.KART_COLORS[(G.racerKartSpr[slot] or {}).colIdx or G.selKartCol].c565, mods = G.MODS.of(G.selDriver) } or nil,
      tune = G.TUNE.of(G.TUNE.code(G.selDriver), G.selDriver),
      glider = G.PROG and G.PROG.gliderSkin or 1, fx = G.PROG and G.PROG.fxSkin or 1, chute = G.KMODS.chuteOf(G.MODS.of(G.selDriver)),
      paint = function(view, flip, x, y, scale, lean, wide)
        G.drawModularKart2D(slot, G.selDriver, x, y, scale, lean, G.H, view, flip, 0, nil, wide)
      end,
    })
  end

  local function drawGarage(f, now)
    local C = G.C
    local kart = f <= nK and f or G.selKart
    local colr = f > nK and f <= nK + nC and f - nK or G.selKartCol
    local slot = (kart == G.selKart and colr == G.selKartCol) and 1 or 2
    if slot == 2 then G.GARAGE.loadKart(2, kart, colr) end
    local def = G.KARTS[kart]

    KIT.panel(12, 34, 256, 272, 12, KIT.PANEL, 225)
    KIT.title(140, 42, de(def.name), 12, KIT.YELLOW, nil, 0.5)
    drawPreview(f, now, slot, kart)
    local tag, tagCol = def.tag or "", KIT.WHITE
    if f == GLIDER then tag = "Motiv für deinen Schirm, die Form gibt es bei Mods"
    elseif f == FX then tag = "So sieht dein Turbo aus"
    elseif not kartOk(kart) then tag, tagCol = "Noch zu: " .. G.PROG.getKartUnlockHint(kart), KIT.PINK
    elseif not colOk(colr) then tag, tagCol = "Farbe noch zu: " .. G.PROG.getColorUnlockHint(colr), KIT.PINK end
    KIT.text(140, 187, KIT.fit(de(tag), 7.5, 240), 7.5, tagCol, 0.5)
    G.MODS.drawStats(kart, G.MODS.of(G.selDriver), 24, 204, 232, 96, 7.5)

    KIT.panel(274, 34, 354, 272, 12, KIT.PANEL, 225)
    KIT.text(284, 42, "Kart", 7.5, KIT.SOFT)
    for k = 1, nK do
      local r, foc, on, ok = kartRect(k), f == k, G.selKart == k, kartOk(k)
      if foc then KIT.panel(r.x - 2, r.y - 2, r.w + 4, r.h + 4, 7, KIT.WHITE) end
      KIT.panel(r.x, r.y, r.w, r.h, 6, foc and KIT.YELLOW or (on and KIT.PINK or KIT.CARD), ok and 255 or 130)
      KIT.title(r.x + r.w / 2, r.y + r.h / 2 - 4, KIT.fit(de(G.KARTS[k].name), 8, r.w - 10), 8,
        foc and KIT.INK or (ok and KIT.WHITE or KIT.SOFT), nil, 0.5)
    end
    KIT.text(284, 150, "Farbe", 7.5, KIT.SOFT)
    KIT.text(320, 150, de(G.KART_COLORS[colr].name) .. (colOk(colr) and "" or "  (noch zu)"), 7.5, KIT.WHITE)
    for c = 1, nC do
      local r, foc, ok = colRect(c), f == nK + c, colOk(c)
      if foc then KIT.panel(r.x - 3, r.y - 3, r.w + 6, r.h + 6, 8, KIT.YELLOW) end
      KIT.panel(r.x, r.y, r.w, r.h, 6, (foc or G.selKartCol == c) and KIT.WHITE or KIT.CARD)
      if c == 14 then      -- Sternenstaub schimmert in Regenbogenfarben
        local rainbow = { C.pink, C.gold, C.padCyan, C.green, C.orange, C.blue }
        for i = 0, 5 do gfx.rect(r.x + 5 + i * 6, r.y + 3, 6, r.h - 6, rainbow[(i + floor(now * 8)) % 6 + 1]) end
      else
        KIT.panel(r.x + 2, r.y + 2, r.w - 4, r.h - 4, 5, G.KART_COLORS[c].c565 or C.pink)
      end
      if not ok then
        KIT.panel(r.x + 2, r.y + 2, r.w - 4, r.h - 4, 5, KIT.INK, 170)
        KIT.text(r.x + r.w / 2, r.y + 7, "zu", 6.5, KIT.SOFT, 0.5)
      end
    end
    KIT.choice(R_FX, "Turbo", de(fxName()), f == FX)
    KIT.choice(R_GLIDER, "Motiv", de(gliderName()), f == GLIDER)
    KIT.button(R_BACK3, "Zurück", 11, KIT.CARD, KIT.INK, KIT.WHITE, f == BACK3)
    KIT.button(R_MODS, "Mods", 16, KIT.PINK, KIT.PINK_DK, KIT.WHITE, f == TOMODS)
    KIT.button(R_NEXT3, MENU.garage and "Fertig" or "Weiter", 16, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, f == NEXT3)
  end

  local function garageHit(x, y)
    for k = 1, nK do if inside(kartRect(k), x, y) then return k end end
    for c = 1, nC do if inside(colRect(c), x, y) then return nK + c end end
    if inside(R_FX, x, y) then return FX, x < R_FX.x + 100 and -1 or 1 end
    if inside(R_GLIDER, x, y) then return GLIDER, x < R_GLIDER.x + 105 and -1 or 1 end
    if inside(R_BACK3, x, y) then return BACK3 end
    if inside(R_MODS, x, y) then return TOMODS end
    if inside(R_NEXT3, x, y) then return NEXT3 end
  end

  local function garageConfirm(f, touched, dir)
    MP.menuFocus = f
    if f <= nK then
      if kartOk(f) then
        G.GARAGE.setKart(f)
        if not touched then MP.menuFocus = NEXT3 end
      end
    elseif f <= nK + nC then
      if colOk(f - nK) then
        G.GARAGE.setCol(f - nK)
        if not touched then MP.menuFocus = NEXT3 end
      end
    elseif f == FX then if G.PROG then G.PROG.cycleEffectSkin(dir or 1) end
    elseif f == GLIDER then if G.PROG then G.PROG.cycleGliderSkin(dir or 1) end
    elseif f == TOMODS then MENU.mods, MP.menuFocus = true, 1
    elseif f == BACK3 then return goTo(2)
    else return goTo(MENU.garage and 1 or 4) end
    sfx.play("click")
  end

  local function garageMove(f, l, r, u, d)
    if f <= nK then
      local row, col = (f - 1) // 3, (f - 1) % 3
      if l then return col > 0 and f - 1 or f end
      if r then return (col < 2 and f < nK) and f + 1 or f end
      if u then return row > 0 and f - 3 or "tabs" end
      return row < (nK - 1) // 3 and min(nK, f + 3) or nK + G.clamp(G.selKartCol or 1, 1, nC)
    elseif f <= nK + nC then
      local c = f - nK
      local row, col = (c - 1) // 7, (c - 1) % 7
      if l then c = col > 0 and c - 1 or min(nC, row * 7 + 7)
      elseif r then c = (col < 6 and c < nC) and c + 1 or row * 7 + 1
      elseif u then
        if row == 0 then return min(nK, (nK - 1) // 3 * 3 + 1 + min(2, col // 3)) end
        c = c - 7
      else
        if row > 0 or c + 7 > nC then return col <= 3 and FX or GLIDER end
        c = c + 7
      end
      if colOk(c) then G.GARAGE.setCol(c) end
      return nK + c
    elseif f == FX or f == GLIDER then
      if u then return nK + min(nC, f == FX and 9 or 13) end
      if d then return f == FX and BACK3 or NEXT3 end
      return f == FX and (r and GLIDER or FX) or (l and FX or GLIDER)
    end
    if u then return f == BACK3 and FX or GLIDER end
    if d then return "foot" end
    if f == TOMODS then return l and BACK3 or NEXT3 end
    return (f == BACK3) == r and TOMODS or f
  end

  -- ===== Schritt 3, zweite Seite: Fahrzeugmods =====

  local M_GLOW, M_STICKER, M_SKIN, M_GLIDER, M_BACK, M_NEXT = 5, 6, 7, 8, 9, 10
  local R_MSKIN = { x = 282, y = 218, w = 166, h = 28, labelW = 48 }
  local function modRect(i) return { x = 282, y = 40 + (i - 1) * 36, w = 340, h = 33 } end

  local function drawMods(f, now)
    local mods, kart = G.MODS.of(G.selDriver), G.selKart
    KIT.panel(12, 34, 256, 272, 12, KIT.PANEL, 225)
    KIT.title(140, 42, de(G.KARTS[kart].name), 12, KIT.YELLOW, nil, 0.5)
    drawPreview((f == 4 or f == M_GLIDER) and GLIDER or 1, now, 1, kart, f == 1 or f == 3)
    local note = "Weiß kommt dazu, Rot fällt weg"
    if f == M_GLOW then note = "Leuchtet unterm Kart, am schönsten bei Nacht"
    elseif f == M_STICKER then
      note = G.K3D.on and "Die letzten zwei hat nur diese Figur" or "Nur an 3D-Karts zu sehen, siehe Optionen"
    end
    KIT.text(140, 187, KIT.fit(note, 7.5, 240), 7.5, KIT.SOFT, 0.5)
    G.MODS.drawStats(kart, mods, 24, 204, 232, 96, 7.5)

    KIT.panel(274, 34, 354, 272, 12, KIT.PANEL, 225)
    for i, key in ipairs(G.MODS.KEYS) do
      local r, foc, part = modRect(i), f == i, G.MODS.LIST[key][mods[key]]
      local col, soft = foc and KIT.INK or KIT.WHITE, foc and KIT.INK or KIT.SOFT
      if foc then KIT.panel(r.x - 2, r.y - 2, r.w + 4, r.h + 4, 8, KIT.WHITE) end
      KIT.panel(r.x, r.y, r.w, r.h, 7, foc and KIT.YELLOW or KIT.CARD)
      KIT.title(r.x + 8, r.y + 11, "‹", 12, col)
      KIT.title(r.x + r.w - 8, r.y + 11, "›", 12, col, nil, 1)
      KIT.text(r.x + 24, r.y + 3, G.OUTFIT.label(key), 6.5, soft)
      KIT.title(r.x + 24, r.y + 11.5, part.name, 10, col)
      local name, need = G.MODS.nextHint(key)
      KIT.text(r.x + r.w - 24, r.y + 3, name and "Ab " .. need .. ": " .. name or "Alle Teile frei", 6, soft, 1)
      KIT.text(r.x + r.w - 24, r.y + 13, KIT.fit(G.MODS.effect(key, mods[key]), 7, 215), 7, col, 1)
      KIT.text(r.x + 24, r.y + 24, part.txt, 6.5, soft)
    end
    local t = G.TUNE.of(G.TUNE.code(G.selDriver), G.selDriver)
    KIT.choice({ x = 282, y = 186, w = 166, h = 27, labelW = 36 }, "Licht", G.TUNE.name("glow", t, G.selDriver), f == M_GLOW)
    KIT.choice({ x = 456, y = 186, w = 166, h = 27, labelW = 58 }, "Aufkleber", G.TUNE.name("sticker", t, G.selDriver), f == M_STICKER)
    KIT.choice(R_MSKIN, "Kostüm", G.OUTFIT.describe("skin", { drv = G.selDriver, look = G.OUTFIT.code() }), f == M_SKIN)
    KIT.choice({ x = 456, y = 218, w = 166, h = 28, labelW = 48 }, "Motiv", de(gliderName()), f == M_GLIDER)
    local missing, need
    if f == M_SKIN and G.PROG then missing, need = G.PROG.nextDriverSkin(G.selDriver) end
    if missing then
      KIT.panel(20, 183, 240, 14, 4, KIT.INK, 220)
      KIT.text(140, 187, KIT.fit(de(missing) .. ": " .. need, 7, 234), 7, KIT.YELLOW, 0.5)
    end
    KIT.button({ x = 282, y = 256, w = 166, h = 40 }, "Zurück zum Kart", 10, KIT.CARD, KIT.INK, KIT.WHITE, f == M_BACK)
    KIT.button({ x = 456, y = 256, w = 166, h = 40 }, MENU.garage and "Fertig" or "Weiter", 16, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, f == M_NEXT)
  end

  local function modsHit(x, y)
    for i = 1, #G.MODS.KEYS do
      local r = modRect(i)
      if inside(r, x, y) then return i, x < r.x + r.w / 2 and -1 or 1 end
    end
    if x < 282 or x > 622 then return end
    local left = x < 452
    if y >= 185 and y <= 215 then return left and M_GLOW or M_STICKER, x < (left and 382 or 556) and -1 or 1 end
    if y >= 218 and y <= 246 then return left and M_SKIN or M_GLIDER, x < (left and 382 or 556) and -1 or 1 end
    if y >= 256 and y <= 296 then return left and M_BACK or M_NEXT end
  end

  local function modsBack() MENU.mods, MP.menuFocus = false, TOMODS sfx.play("click") end

  local function modsConfirm(f, _, dir)
    MP.menuFocus = f
    if f <= #G.MODS.KEYS then G.MODS.cycle(G.MODS.KEYS[f], dir or 1)
    elseif f == M_GLOW or f == M_STICKER then G.TUNE.cycle(f == M_GLOW and "glow" or "sticker", dir or 1)
    elseif f == M_SKIN then if G.PROG and G.PROG.cycleDriverSkin(G.selDriver, dir) then G.GARAGE.loadDriver() end
    elseif f == M_GLIDER then if G.PROG then G.PROG.cycleGliderSkin(dir or 1) end
    elseif f == M_BACK then return modsBack()
    else return goTo(MENU.garage and 1 or 4) end
    sfx.play("click")
  end

  local function modsMove(f, l, r, u, d)
    if f <= #G.MODS.KEYS then
      if l or r then modsConfirm(f, false, l and -1 or 1) return f end
      if u then return f > 1 and f - 1 or "tabs" end
      return f < #G.MODS.KEYS and f + 1 or M_GLOW
    end
    if u then return f <= M_STICKER and #G.MODS.KEYS or f - 2 end
    if d then return f <= M_GLIDER and f + 2 or "foot" end
    local left = f == M_GLOW or f == M_SKIN or f == M_BACK
    return (left and r and f + 1) or (not left and l and f - 1) or f
  end

  -- ===== Schritt 4: Strecke oder Cup =====

  local host = {
    start = function()
      if G.gameMode == "gp" then G.PHYS.startGrandPrix() else G.gpActive = false G.PHYS.startRace() end
    end,
  }

  -- ===== Gemeinsam =====

  local PAGES = {
    { draw = drawStart,   hit = startHit,   confirm = startConfirm,   move = startMove },
    { draw = drawDrivers, hit = driversHit, confirm = driversConfirm, move = driversMove, first = function() return G.selDriver end, last = NEXT2 },
    { draw = drawGarage,  hit = garageHit,  confirm = garageConfirm,  move = garageMove,  first = function() return G.selKart end, last = NEXT3 },
    { draw = function(f) PICK.draw(f, "Los geht's!") end, first = PICK.current, last = MP.FOCUS_START,
      confirm = function(f) MP.menuFocus = PICK.confirm(f, host) or f end,
      move = function(f, l, r, u, d) return PICK.move(f, l, r, u, d, host) end },
  }

  -- Schritt 3 hat zwei Seiten: Kart mit Farbe, und die Mods
  local MODS_PAGE = { draw = drawMods, hit = modsHit, confirm = modsConfirm, move = modsMove, back = modsBack, first = function() return 1 end, last = M_NEXT }
  local function pageOf(step) return step == 3 and MENU.mods and MODS_PAGE or PAGES[step] end

  local function tabNames()
    if MENU.garage then return { "Start", "1  Fahrer", "2  Kart" } end
    return { "Start", "1  Fahrer", "2  Kart", G.gameMode == "gp" and "3  Cup" or "3  Strecke" }
  end

  function MENU.draw()
    local step, now = G.menuStep or 1, game.time()
    local f = MP.menuFocus or 1
    if step == 1 then return drawStart(f, now) end
    KIT.backdrop("ui_start", 120)
    KIT.tabs(tabNames(), step, f > 100 and f < 105 and f - 100 or nil, TAB_W)
    pageOf(step).draw(f, now)
    KIT.text(14, 314, G.IN.hint("A  Weiter   ·   B  Zurück", "Enter  Weiter   ·   Rücktaste  Zurück", "Antippen wählt aus, noch einmal antippen geht weiter"), 7.5, KIT.WHITE)
    KIT.button(R_OPTIONS, "Optionen", 7.5, KIT.CARD, KIT.INK, KIT.WHITE, f == OPTIONS)
  end

  --- Fokus beim Betreten einer Seite.
  function MENU.enter(step)
    MENU.mods = false
    if step ~= 1 then freeCast() end
    if step == 1 then
      if MENU.garage then return N end
      return G.gameMode == "single" and 4 or 3
    end
    return PAGES[step].first()
  end

  function MENU.touch(x, y)
    local step = G.menuStep or 1
    if step > 1 then
      local tab = KIT.tabAt(x, y, #tabNames(), TAB_W)
      if tab then return goTo(tab) end
      if x >= R_OPTIONS.x - 6 and y >= R_OPTIONS.y - 2 then return openOptions() end
      if step == 4 then
        MP.menuFocus = PICK.touch(x, y, host) or MP.menuFocus
        return
      end
    end
    local page = pageOf(step)
    local f, dir = page.hit(x, y)
    if f then
      MP.menuFocus = f
      page.confirm(f, true, dir)
    end
  end

  function MENU.pad(dt, confEdge, backEdge)
    local l, r, u, d = MP.pollMenuNav(dt)
    local step = G.menuStep or 1
    local page, f = pageOf(step), MP.menuFocus or 1
    if l or r or u or d then
      local to
      if f > 100 and f < 105 then
        if l then to = max(101, f - 1) elseif r then to = min(100 + #tabNames(), f + 1)
        elseif d then to = page.first() else to = f end
      elseif f == OPTIONS then
        to = u and page.last or f
      else
        to = page.move(f, l, r, u, d)
        if to == "tabs" then to = 100 + step elseif to == "foot" then to = OPTIONS end
      end
      if to ~= f then sfx.play("click") end
      f = to
      MP.menuFocus = f
    end
    if confEdge then
      if f > 100 and f < 105 then goTo(f - 100)
      elseif f == OPTIONS then openOptions()
      else page.confirm(f) end
    elseif backEdge then
      if page.back then page.back()
      elseif step > 1 then goTo(step - 1) else openOptions() end
    end
  end

  function MENU.free()
    freeCast()
    PICK.free()
    KIT.freeBackdrop()
    if MENU.logo then gfx.free_sprite(MENU.logo) MENU.logo = nil end
  end
end
