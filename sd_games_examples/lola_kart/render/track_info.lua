-- Lola-Kart 3D · Streckentafel zeichnen (Ablauf: core/track_info.lua, Inhalt: data/track_info.lua)
--
--   INFO.drawStill()       Tab5: Tafel ueber dem Streckenbild statt ueber der Kamerafahrt. false = nicht noetig
--   INFO.party(S, games)   Pfotenparty: Karten und Minispiel-Tore auf der Seite vor dem Rennen
--   INFO.free()            Bilder freigeben
return function(G)
  local INFO, KIT, MP, OV, PICK = G.INFO, G.KIT, G.MP, G.OVERLAY, G.PICK
  local sprites = {}                               -- Name -> { Bild, Breite }, false = fehlt
  local PIC_W, SMALL_W = 288, 200

  function INFO.free()
    for _, s in pairs(sprites) do if s then gfx.free_sprite(s[1]) end end
    sprites = {}
  end

  local function load(name)
    if sprites[name] == nil then
      local sign = name:find("^zeichen_")
      local small = G.pipeAvail and not sign       -- Tab5: kleine Bilder, der Speicher ist knapp
      local id = gfx.load_sprite("sprites/info/" .. (small and "klein/" or "") .. name .. ".png")
      sprites[name] = id and { id, sign and 64 or small and SMALL_W or PIC_W } or false
    end
    return sprites[name]
  end
  local function pic(name, x, y, w)
    local s = load(name)
    if s then gfx.sprite_smooth(s[1], x, y, false, w / s[2]) end
  end
  local function sign(kind, x, y, size) pic(INFO.SIGNS[kind][1], x, y, size) end

  --- Text in Zeilen der Breite w
  local function wrap(txt, x, y, w, h, step, col, align)
    local line = ""
    for word in txt:gmatch("%S+") do
      local more = line == "" and word or line .. " " .. word
      if KIT.textWidth(more, h) > w then KIT.text(x, y, line, h, col or KIT.WHITE, align); line, y = word, y + step else line = more end
    end
    KIT.text(x, y, line, h, col or KIT.WHITE, align)
    return y + step
  end

  --- Name in einer Zeile, zu lange werden kleiner statt abgeschnitten
  local function heading(txt, x, y, h, w, col)
    local size = h
    while size > 6 and KIT.titleWidth(txt, size) > w do size = size - 0.25 end
    KIT.title(x, y + (h - size) / 2, txt, size, col)
  end

  -- ===== Grosse Tafel =====

  local function card(c, x, y, w, h)
    KIT.panel(x, y + 2, w, h, 10, KIT.INK, 200)
    KIT.panel(x, y, w, h, 10, KIT.PANEL, 245)
    local ph = w * 150 / 288
    pic(c[2], x, y, w)
    sign(c[1], x + 5, y + ph - 20, 32)
    heading(c[3], x + 42, y + ph + 5, 9.5, w - 47, KIT.YELLOW)
    wrap(c[4], x + 10, y + ph + 25, w - 18, 8.5, 13)
  end

  --- Ein Feld je Mensch, wie auf der Seite vor dem Rennen in der Pfotenparty
  local function readyRow(humans, y)
    local mine, here, n, gap = {}, G.localSlots(), #humans, 8
    for _, s in ipairs(here) do mine[s] = #here > 1 and G.SPLITWHO.seatName(s) or "Du" end
    local w = math.min(150, (616 - gap * (n - 1)) / n)
    local x = 320 - (n * (w + gap) - gap) / 2
    local window = {}                              -- welches Fenster bekommt er gleich im geteilten Bild?
    for i, s in ipairs(INFO.views or {}) do window[s] = i end
    for i, s in ipairs(humans) do
      local cx, c, ok, r = x + (i - 1) * (w + gap), KIT.SLOT[(s - 1) % #KIT.SLOT + 1], INFO.isReady(s), G.racers[s]
      if mine[s] then KIT.panel(cx - 3, y - 3, w + 6, 46, 11, KIT.WHITE) end
      KIT.panel(cx, y, w, 40, 9, c.dark); KIT.panel(cx, y, w, 37, 9, c.fill)
      KIT.head(r.drv, cx + 4, y + 3, 32)
      KIT.title(cx + 39, y + 7, KIT.fit(MP.nameOf(s), 8.5, w - (window[s] and 78 or 46)), 8.5, KIT.WHITE)
      if window[s] then G.SPLITWHO.spot(#INFO.views, window[s], cx + w - 36, y + 3, 30, 17, G.tvSplitSide) end
      KIT.panel(cx + 38, y + 20, w - 44, 13, 5, ok and KIT.WHITE or KIT.INK, ok and 255 or 130)
      KIT.text(cx + 38 + (w - 44) / 2, y + 23, ok and "Bereit!" or "Bereit?", 7, ok and c.dark or KIT.WHITE, 0.5)
      if mine[s] then
        local tw = KIT.titleWidth(mine[s], 7) + 12
        KIT.panel(cx + (w - tw) / 2, y - 11, tw, 12, 6, KIT.WHITE)
        KIT.title(cx + w / 2, y - 8, mine[s], 7, c.dark, nil, 0.5)
      end
    end
  end

  local function footer(humans)
    local press = G.IN.hint("A drücken", "Leertaste drücken", "Tippen")
    if not INFO.isReady(MP.localSlot()) then return press .. ", wenn du bereit bist   ·   Start spätestens in " .. INFO.timeLeft() .. " Sekunden" end
    for _, s in ipairs(humans) do
      if not INFO.isReady(s) then
        return "Warte auf die anderen, höchstens " .. INFO.timeLeft() .. " Sekunden" .. (MP.role == "client" and "" or "   ·   Nochmal " .. press .. ": trotzdem starten")
      end
    end
    return "Alle bereit, los geht's!"
  end

  --- paused = aus der Pause aufgerufen, nur zum Nachlesen
  function INFO.draw(paused)
    local T = INFO.TRACKS[G.trackIdx]
    if not T then return end
    gfx.rect_alpha(0, 0, G.W, G.H, KIT.INK, paused and 190 or 120)
    KIT.title(14, 10, KIT.de(G.TRACKS[G.trackIdx].name), 18, KIT.YELLOW, KIT.INK)
    local cup = G.gpActive and string.format("Rennen %d von %d  ·  ", G.gpRaceIdx, G.getActiveGpCount()) or ""
    KIT.title(626, 15, cup .. PICK.valueOf(PICK.TIER) .. "  ·  " .. G.TOTAL_LAPS .. " Runden", 9, KIT.WHITE, KIT.INK, 1)
    local n, w = #T, 148
    local x0 = 320 - (n * (w + 8) - 8) / 2
    for i, c in ipairs(T) do card(c, x0 + (i - 1) * (w + 8), 40, w, 160) end
    for i, e in ipairs({ { G.TOTAL_LAPS > 2 and "Ab der Mitte" or "Später", T.mid }, { "Letzte Runde", T.last } }) do
      local x = 12 + (i - 1) * 312
      KIT.panel(x, 212, 304, 42, 10, KIT.INK, 200); KIT.panel(x, 210, 304, 42, 10, KIT.PANEL, 245)
      pic(e[2][1], x + 3, 213, 69)
      sign("new", x + 62, 219, 24)
      KIT.title(x + 94, 217, e[1], 9, KIT.YELLOW)
      KIT.text(x + 94, 233, KIT.fit(e[2][2], 8.5, 204), 8.5, KIT.WHITE)
    end
    local humans = INFO.humans()
    if not paused and #humans > 1 then
      readyRow(humans, 266)
      KIT.text(320, 316, footer(humans), 8, KIT.WHITE, 0.5)
      return
    end
    KIT.button({ x = 220, y = 264, w = 200, h = 40 }, paused and "Zurück" or "Los geht's!", 14, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, MP.hasPad)
    KIT.text(320, 314, G.IN.hint("A drücken", "Leertaste drücken", "Tippen") .. (paused and "" or ", dann geht es los"), 8, KIT.WHITE, 0.5)
  end

  -- ===== Anbau an die vorhandenen Bilder =====

  --- Taste fuer "Was gibt's hier?": die zweite Miau-Taste (ab Werk Y), sonst die erste
  local function callKey()
    for _, e in ipairs(G.PADS.list()) do
      if e.driver == 1 and e.kind == "pad" then return G.PADS.keyOf(e.id, "race", 5, 2) or G.PADS.keyOf(e.id, "race", 5, 1) end
    end
    return "Y"
  end

  local introBase, optionsBase = OV.intro, OV.options
  function OV.intro(now)
    if INFO.on then if not MP.paused then INFO.draw() end return end
    introBase(now)
    if not INFO.canOpen() then return end
    local key = G.IN.hint(callKey() or false, "Q", "")
    if key then KIT.title(24, 308, (key ~= "" and key .. "  " or "") .. "Was gibt's hier?" .. (key == "" and " ›" or ""), 9, KIT.WHITE, KIT.INK) end
  end
  function OV.options(paused)
    if paused and INFO.paused() then INFO.draw(true) else optionsBase(paused) end
  end

  function INFO.drawStill()
    if not INFO.on or not G.pipeAvail or MP.paused then return false end
    gfx.clear(KIT.INK)
    PICK.thumb(G.trackIdx, 0, 0, G.W)
    INFO.draw()
    return true
  end

  -- ===== Pfotenparty =====

  --- Rechte Haelfte der Seite vor dem Rennen. games = Minispiele der Tore
  function INFO.party(S, games)
    local P, T = G.PARTY, INFO.TRACKS[S.track]
    local n = math.min(3, #games)
    local function gates(y, h)
      KIT.panel(224, y, 402, h, 12, KIT.PANEL, 235)
      if n == 1 then
        local id = games[1]
        P.demo(id, 234, y + 8, 118, 73)
        KIT.title(366, y + 9, "Dein Minispiel-Tor: " .. P.GAME[id].name, 10, KIT.YELLOW)
        local ny = P.wrap(P.HOWTO[id][2], 366, y + 28, 250, 8, 12)
        KIT.text(366, ny + 4, "Spiel gelöst: weiter mit Turbo!", 8, KIT.SOFT)
        return
      end
      KIT.title(236, y + 7, "Deine Minispiel-Tore", 10, KIT.YELLOW)
      KIT.text(616, y + 9, "Gelöst: weiter mit Turbo!", 7.5, KIT.SOFT, 1)
      local w = (382 - (n - 1) * 10) / n
      for i = 1, n do
        local id, x = games[i], 234 + (i - 1) * (w + 10)
        P.demo(id, x + (w - 96) / 2, y + 25, 96, 60)
        KIT.title(x + w / 2, y + 93, P.GAME[id].name, 8, KIT.WHITE, nil, 0.5)
        wrap(P.HOWTO[id][2], x + w / 2, y + 106, w, 6.5, 10, KIT.WHITE, 0.5)
      end
    end

    if n <= 1 then                                 -- Karten mit Bild, zwei je Reihe
      local big = n == 0
      KIT.panel(224, 36, 402, big and 206 or 112, 12, KIT.PANEL, 235)
      KIT.title(236, 44, "Das gibt es hier", 10, KIT.YELLOW)
      if big then KIT.text(616, 46, "Kein Tor in diesem Rennen", 7.5, KIT.SOFT, 1) end
      local w, step = big and 84 or 66, big and 54 or 42
      for i, c in ipairs(T) do
        local x, y = 236 + (i - 1) % 2 * 196, 62 + (i - 1) // 2 * step
        pic(c[2], x, y, w)
        sign(c[1], x + w - 12, y + 12, 24)
        heading(c[3], x + w + 16, y + 4, 7.5, 176 - w, KIT.WHITE)
        wrap(c[5], x + w + 16, y + 18, 174 - w, 7, 10, KIT.SOFT)
      end
      if big then
        for i, e in ipairs({ { "Ab der Mitte", T.mid }, { "Letzte Runde", T.last } }) do
          local y = 176 + (i - 1) * 32
          pic(e[2][1], 236, y, 54)
          sign("new", 282, y + 5, 18)
          KIT.title(308, y + 3, e[1], 7.5, KIT.YELLOW)
          KIT.text(308, y + 15, e[2][2], 7.5, KIT.WHITE)
        end
      else gates(154, 88) end
      return
    end
    KIT.panel(224, 36, 402, 58, 12, KIT.PANEL, 235)      -- mehrere Tore: nur Zeichen und Namen
    KIT.title(236, 43, "Das gibt es hier", 9, KIT.YELLOW)
    local w = 384 / #T
    for i, c in ipairs(T) do
      local x = 234 + (i - 1) * w
      sign(c[1], x, 61, 24)
      wrap(c[3], x + 28, 64, w - 30, 7, 10)
    end
    gates(100, 142)
  end
end
