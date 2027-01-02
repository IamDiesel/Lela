-- Lola-Kart 3D · Pfotenparty: Ende der Party
--
-- Erst wird jeder Gast einzeln geehrt (Phase "honors"), dann kommt die grosse Siegerehrung mit Treppchen, Tribuene und
-- Applaus (Phase "podium"), dieselbe wie nach einem Cup. Waehrend der Party zaehlt nur der Gastgeber mit
-- (S.tally[platz] = { schluessel = wert }); die ausgesuchten Ehrungen schickt er als kurze Liste an alle.
return function(G)
  local PARTY = G.PARTY

  -- ===== Mitzaehlen =====

  local function sheet(slot) local S = PARTY.S return S and S.tally and S.tally[slot] end
  function PARTY.count(slot, key, n) local t = sheet(slot); if t then t[key] = (t[key] or 0) + n end end
  function PARTY.best(slot, key, v) local t = sheet(slot); if t then t[key] = math.max(t[key] or 0, v) end end

  local RACE_KEYS = { "dealt", "taken", "calls", "off", "passes", "bumps", "last" }

  --- Nach jedem Rennen beim Gastgeber: list = Karts in Zielreihenfolge
  function PARTY.tallyRace(list)
    local S = PARTY.S
    for s in ipairs(S.field) do
      for _, k in ipairs(RACE_KEYS) do PARTY.count(s, k, G.FUN.stats[s][k]) end
    end
    if list[1] then PARTY.count(list[1].kartSlot, "raceWins", 1) end
    for rk = 1, #list - 1 do                             -- knappster Zieleinlauf der Party
      local a, b = list[rk], list[rk + 1]
      local gap = (b.finishTime or 0) - (a.finishTime or 0)
      if a.finished and b.finished and gap > 0 and (not S.close or gap < S.close.gap) then S.close = { a = a.kartSlot, b = b.kartSlot, gap = gap } end
    end
  end

  -- ===== Ehrungen =====

  -- key = Wert aus S.tally, min = ab hier lohnt es sich, low = der kleinste Wert zaehlt. "%s" im Satz ist der Name.
  local HONORS = {
    { key = "flashed",  min = 1,  title = "Raser des Tages",         unit = "Blitzerfotos",       one = "Blitzerfoto",   txt = "Die Katzenpolizei kennt %s jetzt persönlich." },
    { key = "gameWins", min = 1,  title = "Spielkatze",              unit = "Spiele gewonnen",    one = "Spiel gewonnen", txt = "Wo gespielt wird, ist %s nicht zu schlagen." },
    { key = "dealt",    min = 3,  title = "Wollknäuel-Schreck",      unit = "Treffer verteilt",   txt = "Vor %s war niemand sicher." },
    { key = "taken",    min = 3,  title = "Lieblingsziel",           unit = "Treffer eingesteckt", txt = "Alle haben %s im Visier. Das ist auch Liebe." },
    { key = "passes",   min = 8,  title = "Slalompfote",             unit = "Überholmanöver",     txt = "%s findet immer noch eine Lücke." },
    { key = "bumps",    min = 8,  title = "Autoscooter-Diplom",      unit = "Rempler",            txt = "%s fährt nach Gehör: Es muss rumsen." },
    { key = "calls",    min = 4,  title = "Quasselstrippe",          unit = "Rufe",               txt = "%s hat zu allem etwas zu sagen." },
    { key = "fixes",    min = 1,  title = "Goldener Schraubenschlüssel", unit = "Blitzreparaturen", txt = "%s repariert schneller, als das Kart kaputtgeht." },
    { key = "nice",     min = 2,  title = "Vorbildliche Pfote",      unit = "Blitzer ausgetrickst", txt = "%s bremst rechtzeitig und bekommt einen Turbo dafür." },
    { key = "gateTime", min = 1,  title = "Türöffner",               unit = "Sekunden an den Toren", low = true, txt = "Kein Tor hält %s lange auf." },
    { key = "off",      min = 10, title = "Gartenfreund",            unit = "Sekunden im Grünen", txt = "%s mäht unterwegs gleich den Rasen." },
    { key = "last",     min = 25, title = "Genießt die Aussicht",    unit = "Sekunden ganz hinten", txt = "Von dort sieht %s die ganze Strecke am besten." },
    { key = "raceWins", min = 1,  title = "Bleifuß",                 unit = "Rennsiege",          one = "Rennsieg",      txt = "%s kennt den kürzesten Weg ins Ziel." },
    { key = "gateTime", min = 1,  title = "Gründlichkeit geht vor",  unit = "Sekunden an den Toren", txt = "%s sieht sich jedes Tor ganz genau an." },
    { key = "none",     min = 0,  title = "Gute Laune",              txt = "%s hat die ganze Party lang geschnurrt." },
  }
  local GOOD_MOOD = #HONORS

  -- Zahlen der ganzen Party fuer die Zeile unter dem Siegertitel. Nummer = Stelle + 50 im Paket
  local FACTS = {
    { key = "dealt",   min = 1, txt = "Zusammen habt ihr %d Treffer verteilt" },
    { key = "passes",  min = 1, txt = "Überholt wurde %d mal" },
    { key = "bumps",   min = 1, txt = "Es gab %d Rempler, alle aus Versehen" },
    { key = "flashed", min = 1, txt = "Die Katzenpolizei hat %d Fotos im Album" },
    { key = "calls",   min = 1, txt = "Es wurde %d mal miaut, gequakt und gebrummt" },
  }
  local CLOSE = #FACTS + 1                               -- knappster Zieleinlauf: Platz = a * 10 + b, Wert in Hundertstel

  --- Verteilt die Ehrungen: Wer etwas am haeufigsten getan hat und am deutlichsten herausragt, kommt zuerst dran.
  --- Jeder bekommt genau eine und jede gibt es nur einmal (ausser "Gute Laune").
  local function pickHonors()
    local S, offers = PARTY.S, {}
    for id, h in ipairs(HONORS) do
      local vals, sum = {}, 0
      for s in ipairs(S.field) do vals[s] = math.floor(S.tally[s][h.key] or 0); sum = sum + vals[s] end
      local mean = sum / #S.field
      for s, v in ipairs(vals) do
        if h.key ~= "none" and v >= h.min then
          local stand = h.low and (mean + 1) / (v + 1) or (v + 1) / (mean + 1)
          local top = true
          for _, w in ipairs(vals) do if (h.low and w < v and w >= h.min) or (not h.low and w > v) then top = false end end
          offers[#offers + 1] = { id = id, slot = s, val = v, rank = stand + (top and 10 or 0) }
        end
      end
    end
    table.sort(offers, function(a, b) if a.rank ~= b.rank then return a.rank > b.rank end return a.id * 10 + a.slot < b.id * 10 + b.slot end)
    local got, used, out = {}, {}, {}
    for _, o in ipairs(offers) do
      if not got[o.slot] and not used[o.id] then got[o.slot], used[o.id] = o, true end
    end
    -- hinterster Platz zuerst, der Partysieger zum Schluss
    local list = PARTY.standings()
    for i = #list, 1, -1 do
      for _, slot in ipairs(list[i].slots) do out[#out + 1] = got[slot] or { id = GOOD_MOOD, slot = slot, val = 0 } end
    end
    for id, f in ipairs(FACTS) do
      local sum = 0
      for s in ipairs(S.field) do sum = sum + (S.tally[s][f.key] or 0) end
      if sum >= f.min then out[#out + 1] = { id = id + 50, slot = 0, val = math.floor(sum) } end
    end
    if S.close then out[#out + 1] = { id = CLOSE + 50, slot = S.close.a * 10 + S.close.b, val = math.max(1, math.floor(S.close.gap * 100 + 0.5)) } end
    return out
  end

  function PARTY.packHonors(S)
    local out = {}
    for i, h in ipairs(S.honors or {}) do out[i] = h.id .. ":" .. h.slot .. ":" .. h.val end
    return table.concat(out, ",")
  end
  function PARTY.unpackHonors(str)
    local out = {}
    for id, slot, val in (str or ""):gmatch("(%d+):(%d+):(%d+)") do out[#out + 1] = { id = tonumber(id), slot = tonumber(slot), val = tonumber(val) } end
    return out
  end

  --- Zahl der Einzelehrungen; dahinter stehen in S.honors nur noch die Zahlen der ganzen Party.
  local function solos(S)
    local n = 0
    for _, h in ipairs(S.honors or {}) do if HONORS[h.id] then n = n + 1 end end
    return n
  end

  -- ===== Ablauf =====

  local EACH = 5                                         -- Sekunden je Ehrung
  local shownAt, shownFor = 0, nil                       -- seit wann die aktuelle Ehrung zu sehen ist
  local loaded = false

  --- Gastgeber: nach der letzten Punktetafel
  function PARTY.beginHonors()
    local S = PARTY.S
    S.final, S.honors, S.cursor = PARTY.standings(), pickHonors(), 1
  end

  --- Gastgeber, je Bild; true = alle geehrt. next = jemand hat weitergedrueckt
  function PARTY.advanceHonors(next)
    local S = PARTY.S
    if S.t < (next and 0.8 or EACH) then return false end
    if S.cursor >= solos(S) then return true end
    S.cursor, S.t = S.cursor + 1, 0
    PARTY.sendStateSoon()
    return false
  end

  --- Jedes Geraet beim Wechsel in "honors" oder "podium": Bilder laden, Musik, Applaus
  function PARTY.enterCeremony(phase)
    local S = PARTY.S
    S.final = PARTY.standings()
    local order, skins = {}, {}
    for _, e in ipairs(S.final) do for _, s in ipairs(e.slots) do order[#order + 1] = S.field[s].drv end end
    for _, f in ipairs(S.field) do skins[f.drv] = G.OUTFIT.skin(f.look) end
    if not loaded then
      PARTY.freeScreens()
      G.loadCeremonySpritesForOrder(order, true, skins)
      G.pickCeremonySigns(order)
      loaded = true
    end
    shownFor = nil
    if phase == "podium" then
      G.ceremonyStartAt = game.time()
      G.spawnConfetti(); G.spawnFireworks()
      sfx.play("victory")
      sfx.play(G.sprCeremonyAnim.catOnPodium and "cheer" or "boo")
    elseif G.playBgmTheme then G.playBgmTheme("podium", true) end
  end

  function PARTY.freeCeremony()
    if loaded then G.freeCeremonyAnim() end
    loaded = false
  end

  -- ===== Zeichnen =====

  function PARTY.drawHonors(S)
    local KIT, now = G.KIT, game.time()
    local h = S.honors and S.honors[S.cursor or 1]
    gfx.gradient(26, 14, 52, 74, 26, 84)
    if not h or not HONORS[h.id] or not S.field[h.slot] then return end
    if shownFor ~= S.cursor then shownFor, shownAt = S.cursor, now; sfx.play("applause") end
    local t, d, f = now - shownAt, HONORS[h.id], S.field[h.slot]
    local slot = KIT.SLOT[(h.slot - 1) % #KIT.SLOT + 1]
    for i = 0, 7 do                                      -- Vorhang links und rechts
      for _, x in ipairs({ i * 9 - 20, 640 - i * 9 - 4 }) do KIT.panel(x, -10, 26, 300 - i * 8, 8, i % 2 == 0 and gfx.rgb(150, 24, 60) or gfx.rgb(182, 34, 76)) end
    end
    KIT.panel(0, 262, 640, 80, 0, gfx.rgb(58, 34, 74)); KIT.panel(0, 262, 640, 4, 0, KIT.YELLOW)
    for i = 5, 1, -1 do KIT.panel(186 - i * 24, 60 - i * 6, i * 48, 210 + i * 8, i * 24, KIT.YELLOW, 16) end      -- Scheinwerfer
    KIT.panel(96, 256, 180, 26, 13, slot.dark); KIT.panel(96, 252, 180, 26, 13, slot.fill)
    local b = math.floor(now * 4.4) % 2 == 1
    local img = G.getCeremonyDriverFrame(f.drv, b)
    local pop = math.min(1, t * 4)
    if img then gfx.sprite_3d(img, 186, math.floor(266 - (b and 7 or 0)), 1.75 * (0.6 + 0.4 * pop), math.sin(now * 4) * 2, G.H, false) end

    KIT.title(424, 22, "Ehrung " .. S.cursor .. " von " .. solos(S), 9, KIT.WHITE, KIT.INK, 0.5)
    KIT.title(424, 44, KIT.fit(PARTY.nameOf(h.slot), 16, 300), 16, KIT.WHITE, slot.dark, 0.5)
    if t > 0.5 then                                      -- kleine Kunstpause, dann der Titel
      local punch = 1 + math.max(0, 1 - (t - 0.5) * 6) * 0.5
      local size = 22
      while KIT.titleWidth(d.title, size) > 316 do size = size - 0.5 end
      KIT.title(424, 78, d.title, size * punch, KIT.YELLOW, KIT.PINK_DK, 0.5)
      KIT.panel(272, 116, 304, 122, 14, KIT.INK, 190)
      if d.unit then
        local n = math.floor(h.val * math.min(1, (t - 0.5) * 1.4) + 0.5)        -- zaehlt hoch
        KIT.title(424, 124, tostring(n), 42, KIT.WHITE, slot.dark, 0.5)
        KIT.title(424, 174, h.val == 1 and d.one or d.unit, 11, KIT.YELLOW, nil, 0.5)
        PARTY.wrap(string.format(d.txt, PARTY.nameOf(h.slot)), 424, 200, 284, 9, 14, 0.5)
      else PARTY.wrap(string.format(d.txt, PARTY.nameOf(h.slot)), 424, 160, 284, 11, 17, 0.5) end
      if d.key == "flashed" then                         -- das schnellste Foto als Beweis
        for i = #PARTY.POLICE.photos, 1, -1 do
          local p = PARTY.POLICE.photos[i]
          if p.slot == h.slot then PARTY.POLICE.drawPhoto(p, 14, 60, 74) break end
        end
      end
    end
    for _, cf in ipairs(G.confetti or {}) do gfx.rect(math.floor(cf.x), math.floor(cf.y), cf.sz or 4, cf.sz or 4, cf.col or KIT.PINK) end
    KIT.text(320, 316, "Weiter mit A oder antippen", 7.5, KIT.WHITE, 0.5)
  end

  local function factLine(S, now)
    local n = solos(S)
    local count = #(S.honors or {}) - n
    if count < 1 then return nil end
    local h = S.honors[n + 1 + math.floor(now / 3.4) % count]
    if h.id - 50 == CLOSE then
      return string.format("Knappster Zieleinlauf: %s vor %s, %s Sekunden", PARTY.nameOf(h.slot // 10), PARTY.nameOf(h.slot % 10), (string.format("%.2f", h.val / 100):gsub("%.", ",")))
    end
    return FACTS[h.id - 50] and string.format(FACTS[h.id - 50].txt, h.val)
  end

  --- Besetzung fuer die Buehne: die ersten drei (Teams) aufs Treppchen, alle anderen mit ihrem Platz davor
  local function cast(S, teamName, ptsText)
    local pods, crowd, solo = {}, {}, S.teams == #S.field
    for i, e in ipairs(S.final) do
      if i <= 3 then
        local drv = {}
        for k, s in ipairs(e.slots) do drv[k] = S.field[s].drv end
        pods[i] = { drv = drv, name = solo and PARTY.nameOf(e.slots[1]) or teamName(e.team), pts = ptsText(e.pts) .. " Pkt" }
      else
        for _, s in ipairs(e.slots) do crowd[#crowd + 1] = { drv = S.field[s].drv, lbl = i .. ". " .. PARTY.nameOf(s) } end
      end
    end
    return { pods = pods, crowd = crowd }
  end

  function PARTY.drawPodium(S, teamName, ptsText)
    local now, win = game.time(), S.final[1]
    G.UI.drawCeremony(cast(S, teamName, ptsText), now)
    local who = S.teams < #S.field and teamName(win.team) or PARTY.nameOf(win.slots[1])
    G.UI.headline(who .. " gewinnt die Pfotenparty!", factLine(S, now) or "Danke fürs Mitfeiern!", G.KIT.YELLOW, now, 490)
  end
end
