-- Lola-Kart 3D · Tafeln ueber dem Bild: Optionen und Pause, Aufgaben, eigener Cup, Streckenvorstellung, Meldungen
--
-- Bedient werden sie in core/settings.lua (Optionen und Pause) und core/mp.lua (updateProgressModal, updateCustomCupEditor). Die Lage der Knoepfe steht dort und hier und muss zusammenpassen.
return function(G)
  local KIT, MP, PICK = G.KIT, G.MP, G.PICK
  local OV = {}
  G.OVERLAY = OV
  local floor, min, max = math.floor, math.min, math.max
  local de = KIT.de

  local function board(x, y, w, h, title)
    gfx.rect_alpha(0, 0, G.W, G.H, KIT.INK, 150)
    KIT.panel(x, y + 4, w, h, 14, KIT.INK, 200)
    KIT.panel(x, y, w, h, 14, KIT.PANEL)
    KIT.title(x + w / 2, y + 12, title, 16, KIT.YELLOW, nil, 0.5)
  end

  -- ===== Optionen und Pause =====

  function OV.options(paused)
    local items = paused and MP.getPauseItems() or MP.getMenuOptionsItems()
    MP.pauseFocus = G.clamp(MP.pauseFocus, 1, #items)
    local title, sub = MP.getOverlayHeader(paused, items)
    board(140, 18, 360, 296, title)
    if sub then KIT.text(320, 51, KIT.fit(de(sub), 7.5, 340), 7.5, KIT.SOFT, 0.5) end

    local rects, bar = G.SET.layout(#items)
    for i, it in ipairs(items) do
      local r, foc = rects[i], i == MP.pauseFocus
      if r and it.kind == "cycle" and not it.off then
        r.labelW = 150
        KIT.choice(r, it.label, it.value, foc)
      elseif r and (it.kind == "info" or it.off) then        -- nur zum Lesen, oder geht gerade nicht
        if foc then KIT.panel(r.x - 2, r.y - 2, r.w + 4, r.h + 4, 8, KIT.WHITE) end
        KIT.panel(r.x, r.y, r.w, r.h, 7, KIT.CARD)
        KIT.text(r.x + (it.value and 12 or r.w / 2), r.y + r.h / 2 - 4, it.label, 8, it.value and KIT.SOFT or KIT.WHITE, it.value and 0 or 0.5)
        if it.value then KIT.text(r.x + r.w - 12, r.y + r.h / 2 - 4, it.value, 8, it.off and KIT.SOFT or KIT.WHITE, 1) end
      elseif r then
        local col, edge, txt = KIT.CARD, KIT.INK, KIT.WHITE
        if it.kind == "primary" then col, edge, txt = KIT.YELLOW, KIT.AMBER_DK, KIT.INK
        elseif it.kind == "sub" then col = KIT.BLUE
        elseif it.kind == "danger" then col, edge = KIT.RED, KIT.RED_DK end
        KIT.button(r, it.label, min(12, r.h * 0.36), col, edge, txt, foc)
      end
    end
    if bar then                                              -- lange Seite: wo man gerade ist
      KIT.panel(487, bar[3], 5, bar[4], 2, KIT.INK)
      KIT.panel(487, bar[3] + bar[1] * bar[4], 5, bar[2] * bar[4], 2, KIT.YELLOW)
    end
    KIT.text(320, 300, G.IN.hint("A  Auswählen   ·   ‹ ›  Ändern   ·   B  Zurück", "Enter  Auswählen   ·   ‹ ›  Ändern   ·   Rücktaste  Zurück",
      "Neben die Tafel tippen schließt sie"), 7, KIT.SOFT, 0.5)
  end

  -- ===== Aufgaben und Belohnungen =====

  local TABS = { { x = 32, label = "Strecken" }, { x = 229, label = "Erfolge" }, { x = 426, label = "Belohnungen" } }

  -- Haken oder leerer Kreis
  local function mark(x, y, done)
    KIT.panel(x, y, 12, 12, 6, done and KIT.GREEN or KIT.SOFT)
    if not done then KIT.panel(x + 2, y + 2, 8, 8, 4, KIT.INK) end
    if done then
      for k = 0, 1 do
        gfx.line(x + 3, y + 6 + k, x + 5, y + 8 + k, KIT.WHITE)
        gfx.line(x + 5, y + 8 + k, x + 9, y + 3 + k, KIT.WHITE)
      end
    end
  end

  local function taskTracks(P)
    local sel = G.clamp(MP.progTrack or 1, 1, #G.TRACKS)
    for i, tr in ipairs(G.TRACKS) do
      local y, on, n = 80 + floor((i - 1) * MP.PROG_ROW), i == sel, P.trackMissionCount(i)
      KIT.panel(32, y, 210, 11.8, 5, on and KIT.YELLOW or KIT.CARD)
      KIT.text(40, y + 2.6, de(tr.name), 7, on and KIT.INK or KIT.WHITE)
      for k = 1, 3 do KIT.panel(200 + (k - 1) * 12, y + 1.9, 8, 8, 4, k <= n and (on and KIT.GREEN or KIT.YELLOW) or KIT.INK) end
    end
    KIT.panel(252, 80, 356, 187, 10, KIT.CARD)
    KIT.panel(260, 88, 144, 68, 6, KIT.WHITE)
    PICK.thumb(sel, 261, 88.5, 142)
    KIT.title(414, 92, KIT.fit(de(G.TRACKS[sel].name), 10, 186), 10, KIT.YELLOW)
    KIT.text(414, 111, P.trackMissionCount(sel) .. " von 3 Aufgaben", 7.5, KIT.WHITE)
    if sel >= 5 then
      KIT.text(414, 126, string.format("%d von %d Leckerlis gefunden", P.trackTreatsCount(sel)), 7.5, KIT.WHITE)
      for s = 1, 3 do KIT.panel(414 + (s - 1) * 18, 138, 14, 14, 7, P.isTreatCollected(sel, s) and KIT.YELLOW or KIT.INK) end
    end
    local row = 0
    for mi, m in ipairs(P.MISSIONS) do
      if m.tr == sel then
        local y, done = 163 + row * 34, P.isMissionDone(mi)
        KIT.panel(260, y, 340, 31, 7, done and KIT.GREEN_DK or KIT.PANEL)
        mark(269, y + 9, done)
        KIT.title(290, y + 6, de(m.title), 8, KIT.WHITE)
        KIT.text(290, y + 19, de((m.desc:gsub("<= ", "höchstens "))), 6.5, KIT.SOFT)
        row = row + 1
      end
    end
  end

  local function taskCareer(P)
    for i, c in ipairs(P.CAREER) do
      local x, y, done = 32 + (i - 1) % 2 * 292, 80 + (i - 1) // 2 * 31, P.isCareerDone(c.bit)
      local hidden = c.secret and not done
      KIT.panel(x, y, 284, 28, 7, done and KIT.GREEN_DK or KIT.CARD)
      mark(x + 8, y + 8, done)
      KIT.title(x + 28, y + 6, hidden and "Geheim!" or de(c.title), 7.5, hidden and KIT.PINK or KIT.WHITE)
      KIT.text(x + 28, y + 17, KIT.fit(de(hidden and c.desc or "Dafür gibt es: " .. c.reward), 6.5, 200), 6.5, KIT.SOFT)
      if not done and not c.secret then
        KIT.title(x + 276, y + 10, string.format("%d/%d", min(c.goal, P.stats[c.stat] or 0), c.goal), 8, KIT.YELLOW, nil, 1)
      end
    end
  end

  -- Spalte mit { Name, frei, Hinweis } oder { Name, alle frei, nil, { frei, frei, ... } }
  local function rewardColumn(x, w, title, list)
    KIT.panel(x, 80, w, 187, 10, KIT.CARD)
    KIT.title(x + 9, 88, title, 8.5, KIT.YELLOW)
    local step = min(31, 160 / #list)
    for i, e in ipairs(list) do
      local y = 106 + (i - 1) * step
      if e[4] then
        for n, own in ipairs(e[4]) do KIT.panel(x + 1 + n * 8, y, 7, 7, 3.5, own and KIT.GREEN or KIT.INK) end
        local size = 6.8
        while size > 5.6 and KIT.textWidth(de(e[1]), size) > w - 40 do size = size - 0.2 end
        KIT.text(x + 35, y, KIT.fit(de(e[1]), size, w - 40), size, e[2] and KIT.WHITE or KIT.SOFT)
      else
        KIT.panel(x + 9, y, 7, 7, 3.5, e[2] and KIT.GREEN or KIT.INK)
        KIT.text(x + 21, y, KIT.fit(de(e[1]), 6.8, w - 28), 6.8, e[2] and KIT.WHITE or KIT.SOFT)
      end
      if step >= 24 then      -- Bedingung, bei zwei Wegen auf zwei Zeilen
        local a, b = e[3]:match("^(.-) (oder .+)$")
        KIT.text(x + 21, y + 10, KIT.fit(e[2] and "gehört dir" or a or e[3], 5.8, w - 26), 5.8, e[2] and KIT.GREEN or KIT.SOFT)
        if b and not e[2] then
          local size = 5.8
          while size > 4.8 and KIT.textWidth(b, size) > w - 26 do size = size - 0.2 end
          KIT.text(x + 21, y + 18, KIT.fit(b, size, w - 26), size, KIT.SOFT)
        end
      end
    end
  end

  local function taskRewards(P)
    local karts, colors, extras, skins = {}, {}, {}, {}
    for i = 5, 9 do karts[#karts + 1] = { G.KARTS[i].name, P.isKartUnlocked(i), P.getKartUnlockHint(i) } end
    for i = 9, #G.KART_COLORS do colors[#colors + 1] = { G.KART_COLORS[i].name, P.isColorUnlocked(i), P.getColorUnlockHint(i) } end
    for i = 2, #G.EFFECT_SKINS do extras[#extras + 1] = { "Turbo " .. G.EFFECT_SKINS[i].name, P.isEffectUnlocked(i) } end
    for i = 2, #G.GLIDER_SKINS do extras[#extras + 1] = { "Schirm " .. G.GLIDER_SKINS[i].name, P.isGliderUnlocked(i) } end
    for i, d in ipairs(G.DRIVERS) do      -- je Fahrer das naechste, das fehlt, und rechts ein Punkt je Kostuem
      local missing, dots = P.nextDriverSkin(i), {}
      for n = 1, #d.skins do dots[n] = P.isDriverSkinUnlocked(i, n) end
      skins[i] = { d.name .. ": " .. (missing or "alle da"), not missing, nil, dots }
    end
    rewardColumn(32, 150, "Karts", karts)
    rewardColumn(188, 142, "Farben", colors)
    rewardColumn(336, 128, "Turbo und Schirm", extras)
    rewardColumn(470, 138, "Kostüme", skins)
  end

  function OV.tasks()
    local P = G.PROG
    if not P then return end
    board(20, 10, 600, 306, "Aufgaben und Belohnungen")
    KIT.text(608, 26, string.format("%d von %d", P.totalProgressDone(), P.totalProgressMax()), 7.5, KIT.SOFT, 1)
    local tab = MP.progTab or 1
    local counts = { string.format("  %d/%d", P.totalMissionsDone(), #P.MISSIONS), string.format("  %d/12", P.totalCareerDone()), "" }
    for i, t in ipairs(TABS) do
      KIT.panel(t.x, 46, 182, 26, 8, i == tab and KIT.YELLOW or KIT.CARD)
      KIT.title(t.x + 91, 54.5, t.label .. counts[i], 9, i == tab and KIT.INK or KIT.WHITE, nil, 0.5)
    end
    if tab == 1 then taskTracks(P) elseif tab == 2 then taskCareer(P) else taskRewards(P) end
    KIT.button({ x = 240, y = 276, w = 160, h = 32 }, "Schließen", 12, KIT.YELLOW, KIT.AMBER_DK, KIT.INK, MP.hasPad)
  end

  -- ===== Eigener Cup =====

  function OV.cupEditor()
    local n, f = #G.TRACKS, MP.customFocus or 1
    local count = #MP.customDraft
    board(18, 6, 604, 314, "Dein eigener Cup")
    KIT.text(320, 38, "Wähle 2 bis 10 Strecken. Gefahren wird in der Reihenfolge, in der du sie antippst.", 7, KIT.SOFT, 0.5)
    for tr = 1, n do
      local x, y = 28 + (tr - 1) % 2 * 192, 50 + (tr - 1) // 2 * 30.5
      local at, foc = MP.customDraftIndex(tr), f == tr
      if foc then KIT.panel(x - 3, y - 2, 190, 32, 8, KIT.WHITE) end
      KIT.panel(x, y, 184, 28, 7, at and KIT.PINK or KIT.CARD)
      PICK.thumb(tr, x + 2, y + 2, 51)
      local name, size = de(G.TRACKS[tr].name), 7.5
      while size > 5.5 and KIT.titleWidth(name, size) > 93 do size = size - 0.25 end      -- lange Namen kleiner statt gekuerzt
      KIT.title(x + 64, y + 14 - size / 2, name, size, KIT.WHITE)
      if at then
        KIT.panel(x + 160, y + 4, 20, 20, 10, KIT.WHITE)
        KIT.title(x + 170, y + 9.5, tostring(at), 9, KIT.PINK_DK, nil, 0.5)
      end
    end

    local show = f <= n and f or G.clamp(MP.customLastTrack or 1, 1, n)
    KIT.panel(416, 52, 196, 200, 10, KIT.CARD)
    KIT.panel(424, 60, 180, 84.5, 6, KIT.WHITE)
    PICK.thumb(show, 425, 61, 178)
    KIT.title(514, 153, KIT.fit(de(G.TRACKS[show].name), 10, 180), 10, KIT.YELLOW, nil, 0.5)
    local at = MP.customDraftIndex(show)
    KIT.text(514, 171, at and "Rennen " .. at .. " in deinem Cup" or "Noch nicht dabei", 7.5, KIT.WHITE, 0.5)
    for i, tid in ipairs(MP.customDraft) do      -- die Reihenfolge als Bilderreihe
      local x, y = 424 + (i - 1) % 5 * 36, 190 + (i - 1) // 5 * 26
      PICK.thumb(tid, x, y, 34)
      KIT.title(x + 3, y + 3, tostring(i), 6, KIT.WHITE, KIT.INK)
    end

    local warn = game.time() < (MP.customWarnUntil or 0)
    KIT.button({ x = 28, y = 266, w = 120, h = 38 }, "Leeren", 11, KIT.CARD, KIT.INK, KIT.WHITE, f == n + 1)
    KIT.button({ x = 158, y = 266, w = 146, h = 38 }, "Abbrechen", 11, KIT.CARD, KIT.INK, KIT.WHITE, f == n + 2)
    KIT.button({ x = 314, y = 266, w = 298, h = 38 }, warn and "Mindestens 2 Strecken!" or "Speichern  (" .. count .. ")", 13,
      warn and KIT.RED or (count >= 2 and KIT.YELLOW or KIT.CARD), warn and KIT.RED_DK or (count >= 2 and KIT.AMBER_DK or KIT.INK),
      count >= 2 and KIT.INK or KIT.WHITE, f == n + 3)
  end

  -- ===== Streckenvorstellung vor dem Rennen =====

  function OV.intro(now)
    local tr = G.TRACKS[G.trackIdx] or {}
    local t = min(1, (G.introTimer or 0) * 3.0)      -- Name faehrt von links herein
    local x = 24 - 260 * (1 - t) ^ 3
    KIT.title(x, 222, de(tr.name or ""), 24, KIT.YELLOW, KIT.INK)
    local mode = G.gpActive and string.format("%s, Rennen %d von %d", G.gpCupName or "Grand Prix", G.gpRaceIdx, G.getActiveGpCount()) or "Einzelrennen"
    KIT.title(x, 258, string.format("%s  ·  %s  ·  %d Runden", de(mode), PICK.valueOf(PICK.TIER), G.TOTAL_LAPS), 9, KIT.WHITE, KIT.INK)
    local a = floor(now * 3) % 2 == 0 and KIT.WHITE or KIT.YELLOW
    KIT.title(624, 308, G.IN.hint("A  Überspringen ›", "Enter  Überspringen ›", "Tippen zum Überspringen ›"), 9, a, KIT.INK, 1)
  end

  -- ===== Meldung oben (freigeschaltet, Aufgabe geschafft) =====

  local shown, since = nil, 0

  function OV.toast(now)
    local P = G.PROG
    if not P then return end
    P.tickToast(now)
    if now >= (P.toastUntil or 0) or (P.toastTxt or "") == "" then shown = nil return end
    if shown ~= P.toastTxt then shown, since = P.toastTxt, now end
    local t1, t2 = de(P.toastTxt), de(P.toastSub)
    local w = G.clamp(max(KIT.titleWidth(t1, 10), KIT.textWidth(t2, 7.5)) + 58, 190, 460)
    -- Beim Zieleinlauf unter das Zielband ruecken, sonst laege die Tafel auf der Zielliste
    local cx, y = 320, 36
    if G.FIN.active then cx, y = 220, 70 end
    y = floor(y - 80 * max(0, 1 - (now - since) * 5) ^ 2)
    local x, col = cx - w / 2, P.toastCol and P.toastCol ~= 0 and P.toastCol or KIT.YELLOW
    KIT.panel(x, y + 3, w, 36, 11, KIT.INK, 190)
    KIT.panel(x, y, w, 36, 11, col)
    KIT.panel(x + 2, y + 2, w - 4, 32, 9, KIT.PANEL)
    if G.sprTrophy then gfx.sprite_smooth(G.sprTrophy, x + 9, y + 4, false, 0.33) end
    KIT.title(x + 40, y + 8, t1, 10, col)
    KIT.text(x + 40, y + 23, t2, 7.5, KIT.WHITE)
  end
end
