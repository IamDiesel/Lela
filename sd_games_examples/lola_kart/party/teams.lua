-- Lola-Kart 3D · Pfotenparty: Wer spielt mit wem? Die Regeln der Teams und ihr eigener Bildschirm
--
-- Oben waehlt der Gastgeber die Spielart: jeder gegen jeden, immer Paare oder eine feste Anzahl Teams. Darunter steht je
-- Team eine Spalte mit seinen Leuten. Eine Figur antippen (Controller: A oder links/rechts) schiebt sie ins naechste
-- Team, "Hier mitmachen" geht direkt. Der Gastgeber darf jede Figur schieben oder alle auslosen, sonst nur die eigene.
-- Jeder weitere Controller hat seinen eigenen Auswahlrahmen und bewegt damit seine eigene Figur.
--
-- Jedes Geraet kennt die Wahl seines Spielers (PARTY.teamPick) und meldet sie wie Kart und Farbe. Weist der Gastgeber
-- jemanden zu, schickt er "LKM|TEAM|n", bis dessen Geraet es bestaetigt.
return function(G)
  local PARTY, KIT, MP, PAGE = G.PARTY, G.KIT, G.MP, G.PARTY.PAGE
  local SOLO, FREE, PAIRS = 1, 2, 3                      -- Einstellung "mode"

  PARTY.TEAMS = { "Team Schnurr", "Team Fauch", "Team Tatze", "Team Miau", "Team Zoomie" }
  local COLOR = { 1, 4, 3, 2, 5 }                        -- Farbe je Team aus KIT.SLOT
  function PARTY.teamColor(t) return KIT.SLOT[COLOR[t]] end

  PARTY.teamPick = 0                                     -- eigene Wahl im Raum, 0 = noch offen

  -- ===== Regeln =====

  --- So viele Teams gibt es bei n Karts, 0 = jeder fuer sich. Jedes Team ist besetzt und mindestens eins zu zweit.
  local function countFor(n)
    local mode = PARTY.cfg.mode
    if mode == SOLO or n < 3 then return 0 end
    return mode == PAIRS and math.max(2, math.ceil(n / 2)) or math.min(PARTY.cfg.teams, n - 1)
  end

  --- So viele Teams stehen im Raum zur Wahl. Mitspieler erfahren es vom Gastgeber.
  function PARTY.teamChoices()
    if MP.role == "client" then return MP.teamChoices or 0 end
    return MP.partyRoom and countFor(MP.gridSize()) or 0
  end
  --- Plaetze je Team, 0 = beliebig viele
  function PARTY.teamCap()
    if MP.role == "client" then return MP.teamCap or 0 end
    return PARTY.cfg.mode == PAIRS and 2 or 0
  end

  --- Gilt die Wahl t gerade? Sonst ist jemand noch offen.
  local function valid(t) return t and t <= PARTY.teamChoices() and t or 0 end

  --- Team je Platz fuer n Karts und die Anzahl der Teams. picks[platz] = Wahl im Raum. Alle anderen werden ausgelost und
  --- fuellen das jeweils kleinste Team auf; dabei bleibt kein Team leer.
  function PARTY.drawTeams(n, rng, picks)
    local team, idx, size, teams = {}, {}, {}, countFor(n)
    for i = 1, n do idx[i] = i end
    if teams == 0 then return idx, n end
    for i = n, 2, -1 do local j = rng(1, i); idx[i], idx[j] = idx[j], idx[i] end
    local cap, left, empty = PARTY.teamCap(), n, teams
    if cap == 0 then cap = n end
    for t = 1, teams do size[t] = 0 end
    local function join(slot, t)
      if size[t] == 0 then empty = empty - 1 end
      team[slot], size[t], left = t, size[t] + 1, left - 1
    end
    for _, slot in ipairs(idx) do
      local t = picks[slot] or 0
      if t > 0 and t <= teams and size[t] < cap and (size[t] == 0 or left > empty) then join(slot, t) end
    end
    for _, slot in ipairs(idx) do
      if not team[slot] then
        local least = 1
        for t = 2, teams do if size[t] < size[least] then least = t end end
        join(slot, least)
      end
    end
    return team, teams
  end

  -- ===== Zuweisen =====

  --- Alle Menschen im Raum mit gueltigem Team, dazu die Groesse je Team
  local function crew()
    local list, size = G.SEATS.people(), {}
    for _, a in ipairs(list) do
      a.team = valid(a.team)
      size[a.team] = (size[a.team] or 0) + 1
    end
    return list, size
  end
  local function isFull(size, t)
    local cap = PARTY.teamCap()
    return t > 0 and cap > 0 and (size[t] or 0) >= cap
  end

  --- Der Gastgeber setzt Mitspieler p an einem anderen Geraet in Team t.
  local function assign(p, t)
    p.team, p.teamWish = t, t
    net.send(p.ip, p.port, "LKM|TEAM|" .. t)
  end

  local function put(a, t)
    if a.p then a.p.run(function() a.p.game.PARTY.teamPick = t; a.p.game.MP.sendClientCfg() end)
    elseif MP.peers[a.slot] then assign(MP.peers[a.slot], t) end
    MP.sendLobbyState()
  end

  --- Gastgeber: Mitspieler p meldet Team t. Gilt noch eine Zuweisung, oder ist das Paar schon voll, zaehlt seine Wahl nicht.
  function PARTY.onTeamPick(p, t)
    if p.teamWish == t then p.teamWish = nil end
    if p.teamWish then assign(p, p.teamWish) return end
    if t ~= (p.team or 0) then
      local list, size = crew()
      for _, a in ipairs(list) do                        -- ohne ihn selbst zaehlen: Am eigenen Geraet steht er schon im neuen Team
        if MP.peers[a.slot] == p then size[a.team] = size[a.team] - 1 end
      end
      if isFull(size, valid(t)) then assign(p, valid(p.team)) return end
    end
    p.team = t
  end
  --- Mitspieler: Der Gastgeber hat uns einem Team zugewiesen.
  function PARTY.onTeamSet(t)
    if PARTY.teamPick ~= t then sfx.play("click") end
    PARTY.teamPick = t
    MP.sendClientCfg()
  end

  --- a ins naechste Team mit Platz schieben; zwischen letztem und erstem liegt "noch offen"
  local function move(a, dir)
    local _, size = crew()
    local n, t = PARTY.teamChoices() + 1, valid(a.team)
    if n == 1 then return end
    repeat t = (t + dir) % n until not isFull(size, t)
    put(a, t)
  end

  local function shuffle()
    local list, n = crew(), PARTY.teamChoices()
    for i = #list, 2, -1 do local j = math.random(1, i); list[i], list[j] = list[j], list[i] end
    local first = math.random(0, n - 1)
    for i, a in ipairs(list) do put(a, (first + i) % n + 1) end
  end

  -- ===== Seite =====

  local Y_MODE, Y_OPEN, Y_TEAMS, Y_END = 38, 84, 116, 246

  local function mine(a) return a.p == G.SEATS.me() end

  local function setMode(mode, teams)
    if mode == FREE then PARTY.set("teams", teams) end
    PARTY.set("mode", mode)
    MP.sendLobbyState()
  end

  local function modeItems(out)
    local most, mode, now = MP.gridSize() - 1, PARTY.cfg.mode, PARTY.teamChoices()
    out[#out + 1] = PAGE.button("solo", { x = 12, y = Y_MODE, w = 160, h = 36 }, "Jeder gegen jeden", function() setMode(SOLO) end, now == 0 and "on" or nil, 11)
    if most < 2 then return end
    out[#out + 1] = PAGE.button("pairs", { x = 180, y = Y_MODE, w = 120, h = 36 }, "Immer Paare", function() setMode(PAIRS) end, mode == PAIRS and "on" or nil, 11)
    for t = 2, #PARTY.TEAMS do
      if t <= most then
        out[#out + 1] = PAGE.button("free" .. t, { x = 308 + (t - 2) * 81, y = Y_MODE, w = 74, h = 36 }, t .. " Teams", function() setMode(FREE, t) end, mode == FREE and now == t and "on" or nil, 11)
      end
    end
  end

  --- Figur mit Namen: wer an diesem Geraet sitzt, in seiner Farbe, die anderen dunkel mit Farbstreifen
  local function drawChip(a, r)
    local c = KIT.SLOT[a.slot]
    KIT.panel(r.x, r.y, r.w, r.h, 6, KIT.INK, 220)
    if a.p then KIT.panel(r.x + 1, r.y + 1, r.w - 2, r.h - 2, 5, c.fill) else KIT.panel(r.x, r.y, 4, r.h, 2, c.fill) end
    local size = math.min(r.h - 2, 24)
    KIT.head(a.drv, r.x + 6, r.y + (r.h - size) / 2, size)
    local name = a.name ~= "" and a.name or KIT.name(G.DRIVERS[a.drv].name)
    KIT.title(r.x + size + 10, r.y + r.h / 2 - 4, KIT.fit(name, 8, r.w - size - 14), 8, KIT.WHITE, a.p and c.dark or nil)
  end

  local function colRect(t, n)
    local w = (616 - (n - 1) * 8) / n
    return { x = 12 + (t - 1) * (w + 8), y = Y_TEAMS, w = w, h = Y_END - Y_TEAMS }
  end

  --- Figuren in ihrer Spalte oder oben bei "noch offen". Der Gastgeber darf alle schieben, sonst jeder nur seine.
  local function chips(list, size, n)
    local out, at = {}, {}
    for _, a in ipairs(list) do
      local t = a.team
      at[t] = (at[t] or 0) + 1
      local r
      if t == 0 then r = { x = 84 + (at[0] - 1) * 91, y = Y_OPEN, w = 87, h = 26 }
      else
        local c, h = colRect(t, n), math.min(25, 82 / size[t])
        r = { x = c.x + 6, y = c.y + 20 + (at[t] - 1) * h, w = c.w - 12, h = h - 3 }
      end
      out[#out + 1] = { id = "chip" .. a.slot, r = r, press = function() move(a, 1) end, turn = function(dir) move(a, dir) end,
        idle = MP.role ~= "host" and not mine(a), draw = function(q) drawChip(a, q) end }
    end
    return out
  end

  --- "Hier mitmachen" je Team fuer Spieler a; der Finger trifft die ganze Spalte
  local function joinItems(out, a, size, n)
    local alone = #G.extraSeats() == 0                   -- zu mehreren gilt der Knopf fuer alle, "Dein Team" waere unklar
    for t = 1, n do
      local c, here, full = colRect(t, n), a.team == t, isFull(size, t)
      local own = here and alone
      out[#out + 1] = { id = "join" .. t, area = c, r = { x = c.x + 6, y = Y_END - 26, w = c.w - 12, h = 20 },
        press = function() if not here and not full then put(a, t) end end,
        draw = function(r)
          KIT.button(r, own and "Dein Team" or full and "Voll" or "Hier mitmachen", 8, own and KIT.YELLOW or KIT.CARD, own and KIT.AMBER_DK or KIT.INK, own and KIT.INK or full and KIT.SOFT or KIT.WHITE)
        end }
    end
    return out
  end

  --- Was die weiteren Controller duerfen: ihre Figur schieben und einem Team beitreten
  local function guests()
    local out, n, list, size = {}, PARTY.teamChoices(), crew()
    if n == 0 then return out end
    local all = chips(list, size, n)
    for i, a in ipairs(list) do
      if a.p and not mine(a) then
        all[i].idle = nil
        out[#out + 1] = { p = a.p, slot = a.slot, home = all[i].id, items = joinItems({ all[i] }, a, size, n) }
      end
    end
    return out
  end

  local function items()
    local out, host = {}, MP.role == "host"
    if host then modeItems(out) end
    local n, list, size = PARTY.teamChoices(), crew()
    if n > 0 then
      for _, it in ipairs(chips(list, size, n)) do out[#out + 1] = it end
      for _, a in ipairs(list) do if mine(a) then joinItems(out, a, size, n) end end
    end
    out[#out + 1] = PAGE.button("back", { x = 12, y = 254, w = 100, h = 44 }, "Zurück", function() MP.setLobbyStep(2, true) end, nil, 11)
    if host then
      if n > 0 then out[#out + 1] = PAGE.button("draw", { x = 130, y = 254, w = 190, h = 44 }, G.IN.hint("Y  ", "", "") .. "Alle auslosen", shuffle, nil, 11) end
      out[#out + 1] = PAGE.button("go", { x = 332, y = 254, w = 293, h = 44 }, "Weiter: Spiel ›", function() MP.setLobbyStep(4, true) end, "go", 17)
    end
    return PARTY.addFrame(out, 3)
  end

  local page = PAGE.new({ items = items, guests = guests, back = function() MP.setLobbyStep(2, true) end, more = function() if MP.role == "host" and PARTY.teamChoices() > 0 then shuffle() end end })

  local function drawSolo(list)
    KIT.panel(12, Y_OPEN, 616, Y_END - Y_OPEN, 12, KIT.PANEL, 225)
    KIT.title(320, 100, "Jeder gegen jeden", 18, KIT.YELLOW, nil, 0.5)
    for i, a in ipairs(list) do KIT.head(a.drv, 320 + (i - 1 - #list / 2) * 70 + 5, 130, 60) end
    KIT.text(320, 210, MP.role == "host" and MP.gridSize() < 3 and "Teams gibt es ab drei Karts. Mehr Plätze öffnest du unter „Spieler“."
      or "Alle sammeln Punkte für sich allein.", 8.5, KIT.WHITE, 0.5)
  end

  local function drawTeams(size, n)
    KIT.title(14, Y_OPEN + 9, size[0] and "Noch offen" or "Alle haben ein Team", 8.5, size[0] and KIT.YELLOW or KIT.WHITE)
    for t = 1, n do
      local r, c = colRect(t, n), PARTY.teamColor(t)
      KIT.panel(r.x, r.y, r.w, r.h, 10, c.dark)
      KIT.panel(r.x, r.y, r.w, 17, 9, c.fill)
      KIT.title(r.x + r.w / 2, r.y + 4, PARTY.TEAMS[t], 9, KIT.WHITE, c.dark, 0.5)
      if not size[t] then KIT.text(r.x + r.w / 2, r.y + 52, "noch leer", 7.5, KIT.WHITE, 0.5) end
    end
  end

  local function legend(n)
    if n == 0 then return MP.role == "host" and "" or "Der Gastgeber stellt gerade das Spiel ein" end
    if #G.extraSeats() > 0 then return "Jeder bewegt seinen eigenen Rahmen: links/rechts wechselt dein Team. Wer offen bleibt, wird zugelost." end
    return (MP.role == "host" and "Figur antippen: nächstes Team." or "Antippen: anderes Team.") .. " Wer offen bleibt, wird zugelost, KI füllt auf."
  end

  local function draw()
    local n, list, size = PARTY.teamChoices(), crew()
    KIT.backdrop("ui_lobby", 130)
    if MP.role ~= "host" then KIT.title(14, 48, n == 0 and "" or "In welches Team möchtest du?", 15, KIT.WHITE) end
    if n == 0 then drawSolo(list) else drawTeams(size, n) end
    page.draw()
    KIT.text(12, 314, KIT.fit(legend(n), 7.5, 520), 7.5, KIT.WHITE)
  end

  PARTY.TEAMSPAGE = page                                 -- eingebaut in party/setup.lua
  PARTY.drawTeamsPage = draw
  --- Hier faengt der Fokus an: beim Gastgeber auf "Weiter", beim Mitspieler auf der eigenen Figur
  function PARTY.teamsFocus() return MP.role == "host" and "go" or "chip" .. MP.slot end
end
