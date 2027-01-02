-- Lola-Kart 3D · Pfotenparty: Bildschirme zwischen den Rennen. Liest nur PARTY.S, veraendert nichts.
return function(G)
  local PARTY, KIT = G.PARTY, G.KIT

  local function slotColor(s) return KIT.SLOT[(s - 1) % #KIT.SLOT + 1] end
  local function teamColor(t) return PARTY.S.teams == #PARTY.S.field and slotColor(t) or PARTY.teamColor(t) end
  local function outlined(y, s, h, col) KIT.title(320, y, s, h, col or KIT.WHITE, KIT.INK, 0.5) end

  --- Ein "%d" ohne Nachkommastelle, halbe Punkte (Teamschnitt) mit Komma
  local function ptsText(p)
    if math.abs(p - math.floor(p + 0.5)) < 0.05 then return tostring(math.floor(p + 0.5)) end
    return (string.format("%.1f", p):gsub("%.", ","))
  end

  local function heads(slots, x, y, size, gap)
    for i, s in ipairs(slots) do KIT.head(PARTY.S.field[s].drv, x + (i - 1) * gap, y, size) end
  end

  -- Streckenbilder fuer die Wahl laden, je Bild eins, die gewaehlte zuerst. Vor dem Rennen gehen sie wieder weg.
  local thumbs = {}
  local function loadThumbs(S)
    local function load(t)
      if thumbs[t] then return false end
      thumbs[t] = gfx.load_sprite("sprites/thumb_track" .. t .. ".png")
      return true
    end
    if S.cards[S.cursor] and load(S.cards[S.cursor].track) then return end
    for _, c in ipairs(S.cards) do if load(c.track) then return end end
  end

  local function hint(txt) KIT.text(320, 316, txt, 7.5, KIT.WHITE, 0.5) end

  local DRAW = {}

  function DRAW.title(S)
    KIT.backdrop("ui_lobby", 110)
    local pop = 1 + 0.25 * math.max(0, 1 - S.t * 3)
    outlined(36, "Pfotenparty!", 40 * pop, KIT.YELLOW)
    outlined(92, S.races .. " Rennen · " .. (S.gates == 0 and "keine Tore" or S.gates == 1 and "1 Tor je Rennen" or S.gates .. " Tore je Rennen"), 11)
    if S.teams == #S.field then
      for s, f in ipairs(S.field) do
        local x, y = 24 + (s - 1) * (592 / #S.field), 150 + math.sin(S.t * 5 + s) * 4
        local w = 592 / #S.field - 8
        KIT.panel(x, y, w, 96, 10, slotColor(s).dark); KIT.panel(x, y, w, 92, 10, slotColor(s).fill)
        KIT.head(f.drv, x + w / 2 - 28, y + 6, 56)
        KIT.title(x + w / 2, y + 72, KIT.fit(PARTY.nameOf(s), 7.5, w - 6), 7.5, KIT.WHITE, nil, 0.5)
      end
    else
      local w = 592 / S.teams - 10
      for t = 1, S.teams do
        local x, c, slots = 24 + (t - 1) * (w + 10), teamColor(t), {}
        for s = 1, #S.field do if S.team[s] == t then slots[#slots + 1] = s end end
        KIT.panel(x, 140, w, 120, 12, c.dark); KIT.panel(x, 140, w, 116, 12, c.fill)
        KIT.title(x + w / 2, 152, PARTY.TEAMS[t], 13, KIT.WHITE, c.dark, 0.5)
        local size = math.min(64, (w - 16) / #slots)
        heads(slots, x + w / 2 - #slots * size / 2, 180 + math.sin(S.t * 5 + t) * 4, size - 4, size)
      end
    end
    hint("Weiter mit A oder antippen")
  end

  --- Mitspieler, der mitten in die Party kommt: warten, bis die anderen wieder da sind
  function DRAW.wait(S)
    KIT.backdrop("ui_lobby", 130)
    outlined(110, "Gleich geht es weiter", 24, KIT.YELLOW)
    outlined(150, S.phase == "race" and "Die anderen fahren gerade noch" or "Die Party wird vorbereitet", 11)
    KIT.head(G.DRIVERS[G.selDriver] and G.selDriver or 1, 290, 190 + math.sin(S.t * 4) * 6, 60)
  end
  DRAW.race = DRAW.wait

  --- Vor dem gemeinsamen Spiel: worum es geht, wer welche Farbe hat, und alle melden sich bereit.
  function DRAW.howto(S)
    local def, joint = PARTY.GAME[S.game], S.solo ~= 1
    if S.game == "kampf" then PARTY.FIGHTART.preload(S.field) end
    KIT.backdrop("ui_lobby", 150)
    outlined(10, PARTY.trying() and "Minispiel üben" or S.race <= 1 and "Eröffnungsspiel" or "Pausenspiel", 9, KIT.WHITE)
    outlined(24, def.name, 22, KIT.YELLOW)
    if S.explain then
      PARTY.demo(S.game, 27, 62, 280, 168, joint)
      KIT.panel(322, 58, 304, 176, 10, KIT.PANEL, 230)
      local y = 68
      for i, cap in ipairs({ "Ziel", "Steuerung", "Tipp" }) do
        KIT.title(334, y, cap, 9, KIT.YELLOW)
        y = PARTY.wrap(PARTY.howto(S.game, joint)[i], 334, y + 15, 282, 8.5, 13) + 8
      end
      KIT.text(334, 216, PARTY.touchHint(S.game), 7.5, KIT.SOFT)
    else
      PARTY.demo(S.game, 170, 62, 300, 168, joint)
    end
    PARTY.drawReady(S, 262)
  end

  --- Torspiel zu mehreren: je Spieler ein Kasten in seiner Farbe. Wer allein an seinem Geraet tippt, sieht nur seinen, aber gross.
  local function soloBoxes(S)
    KIT.backdrop("ui_lobby", 150)
    local run, here = S.run, G.localSlots()
    local slots = {}
    if #here == 1 and PARTY.TOUCH.shown() then slots[1] = here[1] else for s in ipairs(S.field) do slots[s] = s end end
    local place, w = {}, #slots == 1 and 500 or 616
    for rk, s in ipairs(PARTY.ranking(run)) do place[s] = rk end
    for i, b in ipairs(PARTY.boxes(#slots, 320 - w / 2, 8, w, 296, 8)) do
      local s = slots[i]
      local c, p = slotColor(s), run.st.p[s]
      KIT.panel(b.x, b.y, b.w, b.h, 8, c.fill)
      KIT.title(b.x + 8, b.y + 4, KIT.fit(PARTY.nameOf(s), 8.5, b.w - 70), 8.5, KIT.WHITE, c.dark)
      if p.doneAt then KIT.title(b.x + b.w - 8, b.y + 4, p.timedOut and "Zeit um" or "Platz " .. place[s], 8.5, KIT.YELLOW, c.dark, 1) end
      run.def.draw(run.st, PARTY.pen({ x = b.x + 3, y = b.y + 17, w = b.w - 6, h = b.h - 20 }), s)
    end
  end

  function DRAW.game(S)
    if not S.run then DRAW.howto(S) return end
    if S.solo == 1 then soloBoxes(S)
    else S.run.def.draw(S.run.st, PARTY.pen({ x = 0, y = 0, w = G.W, h = G.H }), G.MP.localSlot()) end
    PARTY.TOUCH.draw(S.run.def, S.run.st, G.MP.localSlot())
    if not (S.run.def.outro and S.run.st.done) then PARTY.TOUCH.keys(S.run.def, S.run.st) end
    if S.t < 1.2 and (S.run.st.warm or 0) <= 0 then outlined(140, "Los!", 44, KIT.YELLOW) end
    if S.hold then
      KIT.panel(130, 104, 380, 108, 16, KIT.INK, 225)
      outlined(118, "Kurze Pause", 20, KIT.YELLOW)
      outlined(144, S.hold > 5 and "Der Fernseher ist weg. Kommt er zurück, geht es weiter." or "Gleich geht es weiter", 9)
      outlined(164, tostring(S.hold), 34)
    end
  end

  --- Zeilen mit Kopf, Name, Punktgewinn und Gesamtstand
  local function table_(S, title, sub)
    KIT.backdrop("ui_lobby", 150)
    outlined(16, title, 20, KIT.YELLOW)
    if sub then outlined(44, sub, 9) end
    local rowH = math.min(38, 230 / math.max(1, #(S.order or {})))
    for rk, slot in ipairs(S.order or {}) do
      local slide = math.max(0, 1 - (S.t - rk * 0.09) * 4)
      local x, y, c = 90 - slide * 60, 64 + (rk - 1) * rowH, slotColor(slot)
      if slide < 1 then
        KIT.panel(x, y, 460, rowH - 4, 8, c.dark); KIT.panel(x, y, 460, rowH - 6, 8, c.fill)
        KIT.title(x + 14, y + rowH / 2 - 9, tostring(rk), 13, KIT.WHITE, c.dark)
        KIT.head(S.field[slot].drv, x + 40, y + 1, rowH - 7)
        KIT.title(x + 84, y + rowH / 2 - 8, PARTY.nameOf(slot), 11, KIT.WHITE)
        if S.gain[slot] > 0 and S.t > 0.9 then KIT.title(x + 372, y + rowH / 2 - 8, "+" .. S.gain[slot], 11, KIT.YELLOW, c.dark, 1) end
        local shown = S.pts[slot] - S.gain[slot] * math.max(0, math.min(1, 1.9 - S.t))      -- zaehlt hoch
        if not PARTY.trying() then KIT.title(x + 444, y + rowH / 2 - 9, ptsText(math.floor(shown + 0.5)), 13, KIT.WHITE, c.dark, 1) end
      end
    end
  end

  function DRAW.gameover(S)
    table_(S, PARTY.nameOf(S.order[1]) .. " gewinnt!", PARTY.trying() and "Danach sucht der Gastgeber das nächste Spiel aus" or "und sucht das nächste Rennen aus")
    hint("Weiter mit A oder antippen")
    if S.t < 0.4 and PARTY.GAME[S.game] and PARTY.GAME[S.game].outro then      -- das Spiel hat ausgeblendet: wieder hell werden
      KIT.panel(0, 0, G.W, G.H, 0, KIT.INK, math.floor((1 - S.t / 0.4) * 255))
    end
  end

  function DRAW.scores(S)
    local final = S.race == S.races
    table_(S, (final and "Finale" or "Rennen " .. S.race .. " von " .. S.races) .. (final and " · doppelte Leckerlis" or ""),
      S.titles and S.titles[1] and S.titles[math.floor(S.t / 2.4) % #S.titles + 1] or nil)
    if S.teams < #S.field then
      local list, w = PARTY.standings(), 460 / S.teams
      for i, e in ipairs(list) do
        KIT.panel(90 + (i - 1) * w, 294, w - 6, 18, 6, teamColor(e.team).fill)
        KIT.title(90 + (i - 0.5) * w - 3, 299, PARTY.TEAMS[e.team] .. "  " .. ptsText(e.pts), 7.5, KIT.WHITE, nil, 0.5)
      end
    else hint("Weiter mit A oder antippen") end
    local photos = PARTY.rule() and PARTY.rule().id == "polizei" and PARTY.POLICE.photos or {}
    for i = 1, math.min(4, #photos) do                   -- die letzten Blitzerfotos am Rand
      PARTY.POLICE.drawPhoto(photos[#photos - i + 1], i % 2 == 1 and 8 or 558, i <= 2 and 74 or 180, 74)
    end
  end

  local CARD = { w = 186, h = 196 }                      -- die gewaehlte Strecke vor dem Rennen
  local AREA = { y = 66, h = 238, gap = 10 }             -- Streckenwahl: alle erlaubten Strecken als Kacheln

  --- Spalten der Streckenwahl bei n Strecken
  function PARTY.cardCols(n) return n <= 3 and n or n <= 6 and 3 or 4 end
  local function cardRect(S, i)
    local n, gap = #S.cards, AREA.gap
    local cols = PARTY.cardCols(n)
    local rows = math.ceil(n / cols)
    local h = math.min(98, (AREA.h - (rows - 1) * gap) / rows, (616 - (cols - 1) * gap) / cols / 2)
    local x0, y0 = 320 - (cols * (h * 2 + gap) - gap) / 2, AREA.y + (AREA.h - rows * (h + gap) + gap) / 2
    return { x = x0 + (i - 1) % cols * (h * 2 + gap), y = y0 + (i - 1) // cols * (h + gap), w = h * 2, h = h }
  end
  local VETO = { { x = 236, y = 176, w = 186, h = 62 }, { x = 434, y = 176, w = 186, h = 62 } }      -- Ja, Nein
  local function ruleRect(i) return { x = 14 + (i - 1) % 3 * 206, y = 72 + (i - 1) // 3 * 116, w = 200, h = 106 } end

  --- Welches Feld der Strecken- oder Regelwahl liegt unter dem Finger?
  function PARTY.choiceAt(S, x, y)
    local list, rect = {}, nil
    if S.phase == "cards" then list, rect = S.cards, function(i) return cardRect(S, i) end
    elseif S.phase == "rules" then list, rect = S.rules, ruleRect
    elseif S.phase == "veto" then list, rect = VETO, function(i) return VETO[i] end end
    for i in ipairs(list) do if KIT.inside(rect(i), x, y) then return i end end
  end

  --- Name und Beschreibung einer Regel, mittig im Kasten
  local function ruleBox(rule, x, y, w, h, size)
    local on = rule > 0
    KIT.panel(x, y, w, h, 8, on and KIT.PINK or KIT.CARD)
    KIT.title(x + w / 2, y + size * 0.6, PARTY.ruleName(rule), size, KIT.WHITE, on and KIT.PINK_DK or KIT.INK, 0.5)
    PARTY.wrap(PARTY.ruleText(rule), x + w / 2, y + size * 2.3, w - 16, size * 0.65, size * 1.2, 0.5)
  end

  --- Gewaehlte Strecke mit ihrer Regel
  local function card(track, x, y, rule)
    KIT.panel(x - 5, y - 5, CARD.w + 10, CARD.h + 10, 16, KIT.YELLOW)
    KIT.panel(x, y, CARD.w, CARD.h, 12, KIT.WHITE)
    KIT.panel(x + 5, y + 5, CARD.w - 10, CARD.h - 10, 9, KIT.PANEL)
    if thumbs[track] then gfx.sprite_smooth(thumbs[track], x + 13, y + 13, false, (CARD.w - 26) / 184) end
    KIT.title(x + CARD.w / 2, y + 106, KIT.fit(KIT.de(G.TRACKS[track].name), 9, CARD.w - 20), 9, KIT.WHITE, nil, 0.5)
    ruleBox(rule, x + 12, y + 117, CARD.w - 24, 72, 10)
  end

  --- Alle Strecken zur Wahl; gefahrene und die mit dem Veto sind dunkel und tragen einen Stempel
  local function cardGrid(S)
    loadThumbs(S)
    for i, c in ipairs(S.cards) do
      local r, stamp = cardRect(S, i), S.vetoed == i and "Veto!" or c.used and "Schon gefahren"
      if S.cursor == i then KIT.ring(r, { slotColor(S.chooser).fill }) end      -- Rahmen in der Farbe dessen, der waehlt
      PARTY.TRACKPICKER.tile(c.track, r, thumbs[c.track], 184, not stamp)
      if stamp then KIT.title(r.x + r.w / 2, r.y + r.h / 2 - 14, stamp, S.vetoed == i and 18 or 11, S.vetoed == i and KIT.RED or KIT.WHITE, S.vetoed == i and KIT.WHITE or KIT.INK, 0.5) end
    end
  end

  local function chooserHead(S, what)
    KIT.backdrop("ui_lobby", 140)
    KIT.head(S.field[S.chooser].drv, 24, 14, 44)
    KIT.title(78, 18, PARTY.nameOf(S.chooser) .. " wählt " .. what, 15, KIT.YELLOW, KIT.INK)
    KIT.text(78, 42, S.race == S.races and "Das Finale! Hier gibt es doppelte Leckerlis." or "Rennen " .. S.race .. " von " .. S.races, 8.5, KIT.WHITE)
  end

  function DRAW.cards(S)
    chooserHead(S, S.vetoed and "eine andere Strecke" or "die Strecke")
    cardGrid(S)
    hint("Mit dem Steuerkreuz aussuchen, A zum Nehmen, oder Strecke antippen")
  end

  function DRAW.rules(S)
    chooserHead(S, "die verrückte Regel")
    KIT.text(616, 42, "Strecke: " .. KIT.de(G.TRACKS[S.track].name), 8.5, KIT.WHITE, 1)
    for i, rule in ipairs(S.rules) do
      local r, pop = ruleRect(i), math.max(0, 1 - (S.t - i * 0.06) * 5) * 40
      if S.pick == i then KIT.ring({ x = r.x, y = r.y + pop, w = r.w, h = r.h }, { slotColor(S.chooser).fill }) end
      KIT.panel(r.x, r.y + pop, r.w, r.h, 10, S.pick == i and KIT.WHITE or KIT.INK)
      ruleBox(rule, r.x + 3, r.y + pop + 3, r.w - 6, r.h - 6, 12)
    end
    hint("Mit dem Steuerkreuz aussuchen, A zum Nehmen, oder Regel antippen")
  end

  --- Der Letzte entscheidet mit Ja oder Nein, ob die gewaehlte Strecke bleibt.
  function DRAW.veto(S)
    KIT.backdrop("ui_lobby", 140)
    loadThumbs(S)
    card(S.track, 24, 66, S.rule)
    local c, f = slotColor(S.veto), S.field[S.veto]
    KIT.head(f.drv, 236, 50, 52)
    KIT.title(298, 54, KIT.fit(PARTY.nameOf(S.veto), 11, 320), 11, KIT.WHITE, c.dark)
    KIT.title(298, 74, "Veto einlegen?", 20, KIT.YELLOW, KIT.INK)
    PARTY.wrap("Bei Ja sucht " .. PARTY.nameOf(S.chooser) .. " eine andere Strecke aus. Die Regel bleibt. Ein Veto gibt es nur einmal je Party.", 236, 118, 384, 9, 13.5)
    for i, txt in ipairs({ "Ja", "Nein" }) do
      local r, on = VETO[i], S.vetoPick == i
      if on then KIT.ring(r, { c.fill }) end
      KIT.button(r, "", 12, on and KIT.YELLOW or KIT.CARD, on and KIT.AMBER_DK or KIT.INK, KIT.INK)
      KIT.title(r.x + r.w / 2, r.y + 11, txt, 20, on and KIT.INK or KIT.WHITE, nil, 0.5)
      KIT.text(r.x + r.w / 2, r.y + 40, i == 1 and "andere Strecke" or "wir fahren diese", 8.5, on and KIT.INK or KIT.SOFT, 0.5)
    end
    local left = PARTY.ASK_MAX - S.t
    if left < 10 then KIT.text(428, 254, "Ohne Antwort gilt Nein: " .. math.max(0, math.ceil(left)), 9, KIT.YELLOW, 0.5) end
    hint("Nur " .. PARTY.nameOf(S.veto) .. " entscheidet: links oder rechts, dann A, oder antippen")
  end

  --- Vor dem Rennen: gewaehlte Karte, die Tore dieses Rennens, und alle melden sich bereit.
  function DRAW.reveal(S)
    KIT.backdrop("ui_lobby", 150)
    loadThumbs(S)
    card(S.track, 24, 42, S.rule)
    KIT.title(224, 10, S.race == S.races and "Finale!" or "Rennen " .. S.race .. " von " .. S.races, 18, KIT.YELLOW, KIT.INK)
    local games = PARTY.GATE.gamesFor(S)
    if S.explain and G.INFO.mode ~= 3 and G.INFO.TRACKS[S.track] then G.INFO.party(S, games); PARTY.drawReady(S, 266) return end
    KIT.panel(224, 36, 402, 206, 12, KIT.PANEL, 230)
    if #games == 0 then
      KIT.title(425, 116, "Kein Tor in diesem Rennen", 13, KIT.WHITE, nil, 0.5)
      KIT.text(425, 138, "Einfach fahren, so schnell es geht!", 8.5, KIT.SOFT, 0.5)
    else
      KIT.title(238, 46, #games == 1 and "Dein Minispiel-Tor" or "Deine Minispiel-Tore", 11, KIT.YELLOW)
      KIT.text(238, 62, "Vor dem Tor hältst du an. Spiel gelöst: weiter mit Turbo!", 7.5, KIT.WHITE)
      local n = math.min(3, #games)
      local w = n == 1 and 176 or (374 - (n - 1) * 10) / n
      for i = 1, n do
        local id, x = games[i], 238 + (i - 1) * (w + 10)
        local h = w * 0.625
        PARTY.demo(id, x, 80, w, h)
        if n == 1 then
          KIT.title(x + w + 14, 80, PARTY.GAME[id].name, 11, KIT.WHITE)
          local y = 100
          for k = 1, 3 do if S.explain or k == 2 then y = PARTY.wrap(PARTY.HOWTO[id][k], x + w + 14, y, 180, 8, 12) + 6 end end
        else
          KIT.title(x + w / 2, 80 + h + 9, PARTY.GAME[id].name, n == 2 and 9 or 7, KIT.WHITE, nil, 0.5)
          PARTY.wrap(PARTY.HOWTO[id][2], x + w / 2, 80 + h + 24, w, 7, 11, 0.5)
        end
      end
      KIT.text(238, 228, PARTY.touchHint("flatter"), 7.5, KIT.SOFT)
    end
    PARTY.drawReady(S, 266)
  end

  DRAW.honors = PARTY.drawHonors

  function DRAW.podium(S)
    PARTY.drawPodium(S, function(t) return PARTY.TEAMS[t] end, ptsText)
    if S.t > 3 then hint(PARTY.isHost() and "Weiter mit A oder antippen" or "Der Gastgeber entscheidet, wie es weitergeht") end
  end

  function PARTY.draw()
    local S = PARTY.S
    gfx.clear(KIT.INK)
    if not S then
      if G.NAMEPAD.on then G.NAMEPAD.draw()
      elseif PARTY.guideOpen then PARTY.drawGuide()
      else
        PARTY.drawSetup()
        if G.MP.menuQuitConfirm then G.OVERLAY.options(false) end
      end
      return
    end
    if S.field and DRAW[S.phase] then DRAW[S.phase](S) else DRAW.wait(S) end
    if S.phase ~= "game" then PARTY.drawQuit() end
  end

  PARTY.QUIT = { x = 588, y = 6, w = 46, h = 24 }
  --- Kleiner Knopf zum Verlassen; der erste Druck fragt nach.
  function PARTY.drawQuit()
    local q = PARTY.QUIT
    if PARTY.quitAsk then KIT.button({ x = 440, y = 6, w = 194, h = 28 }, "Nochmal: Party verlassen", 8, KIT.RED, KIT.INK, KIT.WHITE, true)
    else KIT.panel(q.x, q.y, q.w, q.h, 8, KIT.INK, 150); KIT.title(q.x + q.w / 2, q.y + 7, "Ende", 8, KIT.WHITE, nil, 0.5) end
  end

  --- Eigenes Geraet als Lenkrad: Platz, Runde, Item und Tasten, die Strecke zeigt der Fernseher.
  function PARTY.drawWheel()
    local MP = G.MP
    local slot, pl = MP.localSlot(), MP.localPlayer()
    local c = slotColor(slot)
    gfx.clear(c.dark)
    KIT.panel(8, 8, 624, 316, 18, c.fill)
    if not pl then return end
    KIT.head(pl.drv, 24, 18, 60)
    KIT.title(94, 26, MP.nameOf(slot), 15, KIT.WHITE, c.dark)
    KIT.title(94, 50, string.format("Runde %d/%d", G.clamp(pl.lap or 1, 1, G.TOTAL_LAPS), G.TOTAL_LAPS), 10, KIT.WHITE)
    KIT.title(612, 24, (pl.rank or 1) .. ".", 44, KIT.YELLOW, c.dark, 1)
    if G.RACEHUD.starting() and (G.cdTimer or 0) > 0 then
      G.RACEHUD.lamps(320, 78, 1, game.time())
      if G.state == "race" then outlined(192, "Los!", 30, KIT.YELLOW) end
    elseif G.state ~= "race" then outlined(116, "Schau auf den Fernseher!", 24, KIT.YELLOW)
    elseif pl.finished then
      outlined(130, "Im Ziel!", 40, KIT.YELLOW)
      outlined(184, "Die anderen fahren noch", 12)
    else outlined(100, "Schau auf den Fernseher!", 13) end
    if not pl.finished then G.RACEHUD.buttons(pl) end
  end

  function PARTY.freeScreens()
    PARTY.freeDemos()
    KIT.freeBackdrop()
    for t, spr in pairs(thumbs) do gfx.free_sprite(spr); thumbs[t] = nil end
  end
end
