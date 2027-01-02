-- Lola-Kart 3D · Pfotenparty: Anleitungen und Bereit-Meldung
--
--   PARTY.HOWTO[spiel]                       Ziel, Bedienung und Tipp eines Minispiels
--   PARTY.demo(id, x, y, w, h)               kleine Vorfuehrung, ein Computergegner spielt
--   PARTY.drawReady(S, y)                    wer schon bereit ist, und was man druecken muss
--   PARTY.openGuide / updateGuide / drawGuide  "So geht's" aus den Einstellungen: blaettern und ausprobieren
return function(G)
  local PARTY, KIT, MP = G.PARTY, G.KIT, G.MP

  PARTY.HOWTO = {
    flatter = { "Flieg durch sieben Lücken zwischen den Kratzbäumen.", "Jeder Druck flattert ein Stück nach oben.", "Katze und Ballon zählen beide: Nichts mit weißem Rand darf anstoßen." },
    dose    = { "Öffne die Dose mit vier Treffern.", "Drück, wenn der Zeiger im grünen Stück ist.", "Daneben klemmt der Öffner kurz." },
    kater   = { "Schleich am Türsteher vorbei bis zur Tür.", "Halten oder schnell tippen zum Schleichen, loslassen zum Stehen.", "Zuckt sein Schwanz, dreht er sich gleich um!" },
    wettflug = { "Flieg länger als alle anderen. Drei Leben hat jeder.", "Jeder Druck flattert ein Stück nach oben. Katze und Ballon dürfen nicht anstoßen.", "Es wird immer schneller. Wer raus ist, pustet Federn." },
    mathe   = { "Sammle viele Leckerlis: Je mehr du hast, desto schneller ist der Kater satt und lässt dich durch.", "Links oder rechts zum Wechseln der Seite. Knopf halten: rennen.", "Erst rechnen, dann rennen: Bei 4 ist +6 besser als ×2, bei 10 ist es umgekehrt." },
    lava    = { "Bleib als Letzter auf den Möbeln. Drei Leben hat jeder.", "Joystick zum Laufen und Zielen, Knopf zum Springen.", "Was wackelt, geht gleich unter. Die vier Möbel in der Mitte bleiben am längsten." },
    strand  = { "Finde als Erster den Weg über das größte Katzenklo der Welt.", "Stick zum Laufen und Drehen. Auf ein neues Feld nur mit Hüpfen. Fähnchen merken eine Mine.", "Die Zahl sagt, wie viele Minen rundherum liegen. Zittert deine Katze, ist das Feld nicht sicher." },
    huetchen = { "Unter welchem Karton sitzt die Maus? Fünf Runden, wer schneller richtig tippt, bekommt mehr Punkte.", "Nach dem Mischen X, Y, A oder B drücken oder den Karton antippen. Wechseln darfst du, bis die Zeit um ist.", "Die Maus auf Rädern ist nur Spielzeug. Zieht die echte um, siehst du sie flitzen." },
    tisch   = { "Schubs die anderen vom Tisch. Drei Leben hat jeder.", "Joystick zum Laufen, Knopf zum Schubsen. Du triffst, wohin du schaust.", "Der Tisch wird mit der Zeit kleiner." },
    kampf   = { "Bleib als Letzter oben. Keine Energie oder runtergefallen: ein Leben weg.", "Springen (auch zweimal), zwei eigene Angriffe und Block. Nach unten drücken: durch die Plattform.", "Block hilft nur von vorn. Je weniger Energie, desto weiter fliegst du." },
  }
  -- Gemeinsam gespielt hat der Kater andere Regeln
  local TOGETHER = { kater = { "Bleib als Letzter auf der Fußmatte.", "Halten oder schnell tippen zum Schleichen, loslassen zum Stehen.", "Die Matte zieht dich zurück, der Kater schaut dir zu." } }

  function PARTY.howto(id, joint) return joint and TOGETHER[id] or PARTY.HOWTO[id] end

  -- ===== Vorfuehrung =====

  local demos = {}
  --- Zeichnet und rechnet die Vorfuehrung; faengt von vorn an, wenn sie fertig ist.
  function PARTY.demo(id, x, y, w, h, joint)
    local d, now = demos[id], game.time()
    if not d or d.joint ~= joint or d.run.st.done and now > d.endAt or now - d.at > 1 then
      local players = {}
      local field = PARTY.S and PARTY.S.field               -- in der Party spielen die Gaeste selbst vor
      for s = 1, (PARTY.GAME[id].shared or joint) and 4 or 1 do players[s] = { drv = field and field[s] and field[s].drv or (G.selDriver + s * 2 - 3) % #G.DRIVERS + 1, skin = field and field[s] and G.OUTFIT.skin(field[s].look), bot = 0.7 } end
      d = { at = now, joint = joint, run = PARTY.startGame(id, { seed = math.random(1, 100000), players = players, joint = joint, demo = true }) }
      demos[id] = d
    end
    if not d.run.st.done then PARTY.updateGame(d.run, {}, math.min(0.1, now - d.at)); d.endAt = now + (d.run.def.outro or 1) end
    d.at, d.run.st.events = now, {}
    KIT.panel(x - 3, y - 3, w + 6, h + 6, 8, KIT.WHITE)
    d.run.def.draw(d.run.st, PARTY.pen({ x = x, y = y, w = w, h = h }), 1)
  end
  function PARTY.freeDemos() demos = {}; PARTY.FIGHTART.free() end

  --- Tasten passend zu dem, was der Fahrer in der Hand hat
  function PARTY.touchHint(id)
    local function key(job) return G.PADS.keyFor(job) or "-" end
    local go = key("jump")
    if id == "tisch" then
      return G.IN.hint("Stick zum Laufen, " .. go .. " zum Schubsen", "Pfeile zum Laufen, Leertaste zum Schubsen", "Links der Joystick zum Laufen, rechts der Knopf zum Schubsen")
    end
    if id == "lava" then
      return G.IN.hint("Stick zum Zielen, " .. go .. " zum Springen", "Pfeile zum Zielen, Leertaste zum Springen", "Links der Joystick zum Zielen, rechts der Knopf zum Springen")
    end
    if id == "strand" then
      return G.IN.hint("Stick zum Laufen, " .. go .. " Hüpfen, " .. key("hit1") .. " Fähnchen", "Pfeile zum Laufen, Leertaste Hüpfen, X Fähnchen", "Links laufen, rechts Hüpfen und Fähnchen")
    end
    if id == "huetchen" then
      return G.IN.hint("X, Y, A oder B wählt den Karton", "X, Y, A oder B wählt den Karton", "Tipp direkt auf den Karton")
    end
    if id == "mathe" then
      return G.IN.hint("Links oder rechts, " .. go .. " zum Rennen", "Pfeile links und rechts, Leertaste zum Rennen", "Links der Joystick zum Wechseln, rechts der Knopf zum Rennen")
    end
    if id == "kampf" then
      return G.IN.hint(go .. " Sprung · " .. key("hit1") .. " und " .. key("hit2") .. " Angriff · " .. key("guard") .. " Block", "Leertaste Sprung · X und C Angriff · V Block", "Links laufen, rechts vier Knöpfe")
    end
    return G.IN.hint("Du brauchst nur Taste " .. go, "Du brauchst nur die Leertaste", "Du brauchst nur den Bildschirm: überall tippen")
  end

  -- ===== Bereit? =====

  function PARTY.isReady(S, slot) return (S.readyMask or 0) >> (slot - 1) & 1 == 1 end

  --- Ein Feld je Mensch: Kopf, Name, Farbe. Wer an diesem Geraet spielt, bekommt "Du" darueber.
  function PARTY.drawReady(S, y)
    local humans, missing, mine, here = {}, 0, {}, G.localSlots()
    for _, s in ipairs(here) do mine[s] = #here > 1 and G.SPLITWHO.seatName(s) or "Du" end
    for s, f in ipairs(S.field) do
      if f.human then humans[#humans + 1] = s; if not PARTY.isReady(S, s) then missing = missing + 1 end end
    end
    local shared = S.phase == "reveal" and #humans > 1 and (S.tv or G.tvParty and G.tvParty.on)      -- zeigt das Rennen alle nebeneinander?
    local gap = 8
    local w = math.min(150, (616 - gap * (#humans - 1)) / #humans)
    local x = 320 - (#humans * (w + gap) - gap) / 2
    for i, s in ipairs(humans) do
      local cx, c, ok = x + (i - 1) * (w + gap), KIT.SLOT[(s - 1) % #KIT.SLOT + 1], PARTY.isReady(S, s)
      if mine[s] then KIT.panel(cx - 3, y - 3, w + 6, 46, 11, KIT.WHITE) end
      KIT.panel(cx, y, w, 40, 9, c.dark); KIT.panel(cx, y, w, 37, 9, c.fill)
      KIT.head(S.field[s].drv, cx + 4, y + 3, 32)
      KIT.title(cx + 39, y + 7, KIT.fit(PARTY.nameOf(s), 8.5, w - (shared and 78 or 46)), 8.5, KIT.WHITE)
      if shared then G.SPLITWHO.spot(#humans, i, cx + w - 36, y + 3, 30, 17, G.tvSplitSide) end
      KIT.panel(cx + 38, y + 20, w - 44, 13, 5, ok and KIT.WHITE or KIT.INK, ok and 255 or 130)
      KIT.text(cx + 38 + (w - 44) / 2, y + 23, ok and "Bereit!" or "Bereit?", 7, ok and c.dark or KIT.WHITE, 0.5)
      if mine[s] then
        local bob = math.abs(math.sin(game.time() * 4)) * 3
        local tw = KIT.titleWidth(mine[s], 8) + 14
        KIT.panel(cx + (w - tw) / 2, y - 15 - bob, tw, 13, 6, KIT.WHITE)
        KIT.title(cx + w / 2, y - 12 - bob, mine[s], 8, c.dark, nil, 0.5)
      end
    end
    local me = MP.localSlot()
    local press = G.IN.hint("A drücken", "Leertaste drücken", "Tippen")
    local txt
    if not PARTY.isReady(S, me) then txt = press .. ", wenn du bereit bist"
    elseif missing == 0 then txt = "Alle bereit, los geht's!"
    elseif PARTY.isHost() then txt = "Warte auf die anderen. Nochmal " .. press:lower():gsub("^a ", "A ") .. ": trotzdem starten"
    else txt = "Warte auf die anderen" end
    KIT.text(320, 316, txt, 8, KIT.WHITE, 0.5)
  end

  -- ===== So geht's =====

  -- Seiten: Ablauf, jedes Spiel (den Kater gibt es am Tor und als Pausenspiel), Regeln
  local PAGES = { { tab = "Ablauf", name = "Die Party" }, { tab = "Flatter", id = "flatter" }, { tab = "Dose", id = "dose" },
    { tab = "Kater", id = "kater" }, { tab = "Mathe", id = "mathe" }, { tab = "Matte", id = "kater", joint = true, name = "Kater-Matte" }, { tab = "Wettflug", id = "wettflug", joint = true }, { tab = "Tisch", id = "tisch", joint = true },
    { tab = "Lava", id = "lava", joint = true }, { tab = "Strand", id = "strand", joint = true }, { tab = "Maus", id = "huetchen", joint = true }, { tab = "Kampf", id = "kampf", joint = true },
    { tab = "Regeln", name = "Verrückte Regeln" } }
  local page, try, down = 1, nil, true
  local TAB_W = 616 / #PAGES
  local function tabRect(i) return { x = 12 + (i - 1) * TAB_W, y = 34, w = TAB_W - 4, h = 24 } end
  local R_BACK, R_TRY, R_CREW, R_NEXT = { x = 24, y = 268, w = 100, h = 38 }, { x = 134, y = 268, w = 181, h = 38 }, { x = 325, y = 268, w = 181, h = 38 }, { x = 516, y = 268, w = 100, h = 38 }

  function PARTY.openGuide(at)
    PARTY.guideOpen, page, try, down = true, at or 1, nil, true
    MP.resetMenuNav(0.15)
  end

  --- Spiel dieser Seite, nil auf den Textseiten
  local function def() return PAGES[page].id and PARTY.GAME[PAGES[page].id] end

  local function practise()
    if not def() then return end
    local players = { { drv = G.selDriver, skin = G.getDriverSkinActive(G.selDriver) } }
    local joint = PAGES[page].joint
    if joint then for s = 2, 4 do players[s] = { drv = (G.selDriver + s * 2) % #G.DRIVERS + 1, bot = 0.3 } end end
    try = PARTY.startGame(def().id, { seed = math.random(1, 100000), players = players, joint = joint, limit = def().practice or 60, warm = true })
    sfx.play("click")
  end

  --- Mit anderen ueben: in den Raum, dort steigen Controller und weitere Geraete ein. Dieses Spiel ist schon gewaehlt.
  local function canCrew() return def() ~= nil and PARTY.canHost end
  local function crew()
    PARTY.guideOpen = false
    PARTY.freeDemos()
    PARTY.openTryRoom(PAGES[page].joint and def().id == "kater" and "matte" or def().id)
  end

  --- Kennung des Spiels, das gerade geuebt wird, sonst nil.
  function PARTY.practising() return PARTY.guideOpen and try and try.def.id or nil end
  local R_STOP = { x = 8, y = 8, w = 92, h = 30 }        -- Ueben beenden, nur bei Touch zu sehen

  local function turn(dir)
    local to = G.clamp(page + dir, 1, #PAGES)
    if to ~= page then page = to; sfx.play("click") end
  end

  local function closeGuide() PARTY.guideOpen = false; PARTY.freeDemos(); MP.resetMenuNav(0.15); sfx.play("click") end

  --- pad = Eingabe von Fahrer 1 wie im Spiel; conf und back nur im Augenblick des Drueckens
  function PARTY.updateGuide(dt, touches, conf, back, pad)
    if try then
      local t = touches[1]
      if back and try.def.buttons and (pad.k or 0) ~= 0 then back = false end      -- B ist hier meist der Block
      if back or (t and not down and KIT.inside(R_STOP, t.x, t.y)) then try, down = nil, true; sfx.play("click") return end
      if PARTY.updateGame(try, { pad }, dt) then try.endT = (try.endT or 0) + dt; if try.endT > (try.def.outro or 1.2) then try = nil end end
      if try then PARTY.playEvents(try) end
      down = #touches > 0 or not try
      return
    end
    if #touches > 0 and not down then
      down = true
      local x, y = touches[1].x, touches[1].y
      for i in ipairs(PAGES) do if KIT.inside(tabRect(i), x, y) then turn(i - page) return end end
      if KIT.inside(R_NEXT, x, y) then turn(1)
      elseif KIT.inside(R_BACK, x, y) then closeGuide() elseif KIT.inside(R_TRY, x, y) then practise()
      elseif canCrew() and KIT.inside(R_CREW, x, y) then crew() end
      return
    elseif #touches == 0 then down = false end
    local l, r = MP.pollMenuNav(dt)
    if l then turn(-1) elseif r then turn(1) end
    local more = MP.pollMore()
    if more and canCrew() then crew() elseif back then closeGuide() elseif conf then if def() then practise() else turn(1) end end
  end

  local function lines(list, x, y, step)
    for i, s in ipairs(list) do
      KIT.panel(x, y + (i - 1) * step + 1, 8, 8, 4, KIT.PINK)
      KIT.text(x + 16, y + (i - 1) * step, s, 9, KIT.WHITE)
    end
  end

  function PARTY.drawGuide()
    if try then
      try.def.draw(try.st, PARTY.pen({ x = 0, y = 0, w = G.W, h = G.H }), 1)
      KIT.text(320, 318, "Üben   ·   " .. PARTY.touchHint(try.def.id) .. G.IN.hint(try.def.buttons and "   ·   Select  Zurück" or "   ·   B  Zurück", "   ·   Rücktaste  Zurück", ""), 7.5, KIT.WHITE, 0.5)
      PARTY.TOUCH.draw(try.def, try.st, 1)
      if PARTY.TOUCH.shown() then KIT.button(R_STOP, "‹ Zurück", 10, KIT.CARD, KIT.INK, KIT.WHITE) end
      return
    end
    KIT.backdrop("ui_lobby", 150)
    KIT.panel(12, 60, 616, 202, 12, KIT.PANEL, 230)
    local d = def()
    KIT.title(24, 9, PAGES[page].name or d.name, 17, KIT.YELLOW, KIT.INK)
    KIT.text(616, 16, d and (PAGES[page].joint and "Alle gemeinsam, in der Pause" or "Jeder für sich, am Minispiel-Tor") or "", 8.5, KIT.WHITE, 1)
    for i, p in ipairs(PAGES) do
      local r, on = tabRect(i), i == page
      KIT.panel(r.x, r.y, r.w, r.h + (on and 6 or 0), 8, on and KIT.YELLOW or KIT.CARD, on and 255 or 220)
      KIT.title(r.x + r.w / 2, r.y + 8, p.tab, 9, on and KIT.INK or KIT.WHITE, nil, 0.5)
    end
    if d then
      PARTY.demo(d.id, 28, 72, 280, 176, PAGES[page].joint)
      local h = PARTY.howto(d.id, PAGES[page].joint)
      for i, cap in ipairs({ "Ziel", "Steuerung", "Tipp" }) do
        local y = 74 + (i - 1) * 60
        KIT.title(340, y, cap, 10, KIT.YELLOW)
        PARTY.wrap(h[i], 340, y + 18, 276, 8.5, 13)
      end
    elseif page == 1 then
      lines({ "Ein kurzes Spiel entscheidet, wer das erste Rennen aussucht.", "Der Sieger wählt erst die Strecke, dann eine verrückte Regel oder keine.",
        "Im Rennen steht das Minispiel-Tor: anhalten, kurz spielen, weiter mit Turbo.", "Für jeden Platz gibt es Leckerlis, dazu welche für Ehrentitel.",
        "Dazwischen spielt ihr in der Pause alle gegeneinander.", "Der Letzte darf einmal je Party Veto gegen eine Karte sagen.", "Im Finale zählen die Leckerlis doppelt." }, 34, 76, 26)
    else
      local step = 192 / math.ceil(#PARTY.RULES / 2)
      for i, rule in ipairs(PARTY.RULES) do
        local x, y = 26 + (i - 1) % 2 * 298, 66 + (i - 1) // 2 * step
        KIT.panel(x, y, 290, step - 4, 10, KIT.PINK_DK); KIT.panel(x, y, 290, step - 7, 10, KIT.PINK)
        KIT.title(x + 12, y + 8, rule.name, 12, KIT.WHITE, KIT.PINK_DK)
        PARTY.wrap(rule.txt, x + 12, y + 29, 268, 8, 11.5)
      end
    end
    KIT.button(R_BACK, "‹ Zurück", 11, KIT.CARD, KIT.INK, KIT.WHITE)
    if d then KIT.button(R_TRY, "Ausprobieren", 13, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, MP.hasPad) end
    if canCrew() then KIT.button(R_CREW, G.IN.hint("Y  ", "", "") .. "Zusammen üben", 13, KIT.YELLOW, KIT.AMBER_DK, KIT.INK) end
    if page < #PAGES then KIT.button(R_NEXT, "Weiter ›", 11, KIT.CARD, KIT.INK, KIT.WHITE) end
    if not d then KIT.text(320, 315, G.IN.hint("Links und rechts blättern   ·   B  Schließen", "Pfeile blättern   ·   Rücktaste  Schließen", ""), 7.5, KIT.WHITE, 0.5) return end
    KIT.text(320, 315, G.IN.hint("Links und rechts blättern   ·   A  Ausprobieren   ·   Y  Zusammen üben   ·   B  Schließen", "Pfeile blättern   ·   Enter  Ausprobieren   ·   Rücktaste  Schließen", "„Ausprobieren“: sofort allein   ·   „Zusammen üben“: mit Controllern und anderen Geräten"), 7.5, KIT.WHITE, 0.5)
  end

  --- Text in Zeilen der Breite w; liefert die Unterkante.
  function PARTY.wrap(txt, x, y, w, h, step, align)
    local line = ""
    for word in txt:gmatch("%S+") do
      local more = line == "" and word or line .. " " .. word
      if KIT.textWidth(more, h) > w then KIT.text(x, y, line, h, KIT.WHITE, align); line, y = word, y + step else line = more end
    end
    KIT.text(x, y, line, h, KIT.WHITE, align)
    return y + step
  end

  -- ===== Namensschild im gemeinsamen Spiel =====

  --- Name in der Spielerfarbe an der Figur; side = links daneben statt darueber. Eigene Figur: weisser Rand und Pfeil.
  function PARTY.tag(st, pen, slot, x, y, side)
    local S = PARTY.S
    if not st.tags or not S or not S.field or not S.field[slot].human then return end
    local c, mine = KIT.SLOT[(slot - 1) % #KIT.SLOT + 1], false
    local here = G.localSlots()
    mine = #here == 1 and here[1] == slot              -- spielen hier mehrere, reichen Name und Farbe
    local name = KIT.fit(PARTY.nameOf(slot), 3.4, 34)
    local w = KIT.textWidth(name, 3.4) + 5
    if side then x = x - w - 8 else x, y = x - w / 2, y - 5 end
    if mine then pen.round(x - 0.8, y - 0.8, w + 1.6, 6.8, 3, KIT.WHITE) end
    pen.round(x, y, w, 5.2, 2.2, c.fill)
    pen.text(x + w / 2, y + 1, name, 3.4, KIT.WHITE, 0.5)
    if mine and not side then
      local bob = math.abs(math.sin(st.t * 5)) * 2.5
      for i = 0, 3 do pen.round(x + w / 2 - 3.6 + i, y - 6 - bob + i, 7.2 - i * 2, 1.2, 0.3, KIT.YELLOW) end
    elseif mine then
      local bob = math.abs(math.sin(st.t * 5)) * 2.5
      for i = 0, 3 do pen.round(x - 5 - bob + i, y - 1 + i, 1.2, 7.2 - i * 2, 0.3, KIT.YELLOW) end
    end
  end
end
