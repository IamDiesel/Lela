-- Lola-Kart 3D · Pfotenparty: Wer spielt mit wem? Die Regeln der Teams und der Raum-Bildschirm "Teams"
--
-- Oben waehlt der Gastgeber die Spielart: jeder gegen jeden, immer Paare oder eine feste Anzahl Teams. Darunter steht je
-- Team eine Spalte mit seinen Leuten. Jeder schiebt seine Figur mit links/rechts und bestaetigt mit A (core/flow.lua). Der
-- Gastgeber kommt mit "hoch" zur Spielart und lost mit Y alle aus; mit dem Finger darf er jede Figur antippen und schieben.
--
-- Jedes Geraet kennt die Wahl seines Spielers (PARTY.teamPick) und meldet sie wie Kart und Farbe. Weist der Gastgeber
-- jemanden zu, schickt er "LKM|TEAM|n", bis dessen Geraet es bestaetigt.
return function(G)
  local PARTY, KIT, MP, FLOW = G.PARTY, G.KIT, G.MP, G.FLOW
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

  -- ===== Bildschirm =====

  local Y_MODE, Y_OPEN, Y_TEAMS, Y_END = 34, 68, 100, 271
  local PAGE, onModes = {}, false                        -- onModes: Der Gastgeber steht oben bei der Spielart

  --- Welche Spielarten gibt es? { label, x, w, on = gerade eingestellt, press }
  local function modes()
    local most, mode, now, out = MP.gridSize() - 1, PARTY.cfg.mode, PARTY.teamChoices(), {}
    local function add(label, x, w, on, m, teams)
      out[#out + 1] = { label = label, r = { x = x, y = Y_MODE, w = w, h = 27 }, on = on, press = function()
        if teams then PARTY.set("teams", teams) end
        PARTY.set("mode", m)
        MP.sendLobbyState()
        sfx.play("click")
      end }
    end
    add("Jeder gegen jeden", 12, 160, now == 0, SOLO)
    if most < 2 then return out end
    add("Immer Paare", 180, 120, now > 0 and mode == PAIRS, PAIRS)
    for t = 2, #PARTY.TEAMS do
      if t <= most then add(t .. " Teams", 308 + (t - 2) * 81, 74, mode == FREE and now == t, FREE, t) end
    end
    return out
  end

  local function turnMode(dir)
    local list, at = modes(), 1
    for i, m in ipairs(list) do if m.on then at = i end end
    list[(at - 1 + dir) % #list + 1].press()
  end

  local function colRect(t, n)
    local w = (616 - (n - 1) * 8) / n
    return { x = 12 + (t - 1) * (w + 8), y = Y_TEAMS, w = w, h = Y_END - Y_TEAMS }
  end

  --- Platz der Figur a in ihrer Spalte oder oben bei "noch offen"; k = die wievielte dort
  local function chipRect(a, k, size, n)
    if a.team == 0 then return { x = 84 + (k - 1) * 91, y = Y_OPEN, w = 87, h = 26 } end
    local c, h = colRect(a.team, n), math.min(34, 144 / size[a.team])
    return { x = c.x + 6, y = c.y + 22 + (k - 1) * h, w = c.w - 12, h = h - 4 }
  end

  --- fn(a, rechteck) fuer jede Figur
  local function eachChip(fn)
    local n, list, size = PARTY.teamChoices(), crew()
    local at = {}
    for _, a in ipairs(list) do
      at[a.team] = (at[a.team] or 0) + 1
      fn(a, chipRect(a, at[a.team], size, n))
    end
  end

  local function find(p) for _, a in ipairs(crew()) do if a.p == p then return a end end end

  function PAGE.enter() onModes = false end

  function PAGE.input(p, l, r, u, d, ok, back, more)
    local isHost = p.no == 0 and MP.role == "host"
    if isHost and onModes then
      if l or r then turnMode(r and 1 or -1) elseif d or ok or back then onModes = false; sfx.play("click") end
      return true
    end
    if p.game.MP.ready then return end
    if isHost and u then onModes = true; sfx.play("click") return true end
    if isHost and more then
      if PARTY.teamChoices() > 0 then shuffle(); sfx.play("click") end
      return true
    end
    if (l or r) and PARTY.teamChoices() > 0 then
      local a = find(p)
      if a then move(a, r and 1 or -1); sfx.play("click") end
      return true
    end
  end

  function PAGE.touch(x, y)
    if MP.role == "host" then for _, m in ipairs(modes()) do if KIT.inside(m.r, x, y) then m.press() return end end end
    local n, me, hit = PARTY.teamChoices(), G.FLOW.finger(), nil
    if n == 0 then return end
    eachChip(function(a, r) if KIT.inside(r, x, y) and (MP.role == "host" or a.p == me) then hit = a end end)
    if hit then
      if not hit.ready or hit.p ~= me then move(hit, 1); sfx.play("click") end
      return
    end
    if me.game.MP.ready then return end
    local _, size = crew()
    for t = 1, n do
      if KIT.inside(colRect(t, n), x, y) and not isFull(size, t) then put(find(me), t); sfx.play("click") end
    end
  end

  --- Figur mit Namen in der Farbe ihres Spielers; wer noch waehlt, hat Pfeile
  local function drawChip(a, r)
    local c = KIT.SLOT[a.slot]
    if not a.ready then KIT.panel(r.x - 1.5, r.y - 1.5, r.w + 3, r.h + 3, 7, KIT.WHITE) end
    KIT.panel(r.x, r.y, r.w, r.h, 6, c.fill)
    local size = math.min(r.h - 2, 28)
    KIT.head(a.drv, r.x + 5, r.y + (r.h - size) / 2, size)
    local name = a.name ~= "" and a.name or KIT.name(G.DRIVERS[a.drv].name)
    KIT.title(r.x + size + 9, r.y + r.h / 2 - 4, KIT.fit(name, 8, r.w - size - 28), 8, KIT.WHITE, c.dark)
    if a.ready then KIT.mark(r.x + r.w - 14, r.y + r.h / 2 - 5, 10, true)
    elseif a.p then KIT.title(r.x + r.w - 5, r.y + r.h / 2 - 5, "‹ ›", 9, KIT.WHITE, c.dark, 1) end
  end

  local function drawSolo(list, now)
    KIT.panel(12, Y_OPEN, 616, Y_END - Y_OPEN, 12, KIT.PANEL, 225)
    KIT.title(320, 82, "Jeder gegen jeden", 18, KIT.YELLOW, nil, 0.5)
    for i, a in ipairs(list) do
      local x, c, spr = 320 + (i - 1 - #list / 2) * 98, KIT.SLOT[a.slot], G.ensurePodiumSprite(a.drv)
      KIT.panel(x + 4, 112, 90, 124, 10, c.dark)
      KIT.panel(x + 4, 112, 90, 100, 10, c.fill)
      if spr then gfx.sprite_smooth(spr, x + 49 - 40, 118 - (a.ready and math.abs(math.sin(now * 5 + i)) * 3 or 0), false, 1.1) end
      KIT.title(x + 49, 219, KIT.fit(a.name ~= "" and a.name or KIT.name(G.DRIVERS[a.drv].name), 8, 80), 8, KIT.WHITE, nil, 0.5)
      if a.ready then KIT.mark(x + 78, 116, 11, true) end
    end
    KIT.text(320, 249, MP.role == "host" and MP.gridSize() < 3 and "Teams gibt es ab drei Karts, auch mit Computergegnern."
      or "Alle sammeln Leckerlis für sich allein.", 8.5, KIT.WHITE, 0.5)
  end

  local function drawColumns(size, n)
    KIT.title(14, Y_OPEN + 9, size[0] and "Noch offen" or "Alle haben ein Team", 8.5, size[0] and KIT.YELLOW or KIT.WHITE)
    for t = 1, n do
      local r, c = colRect(t, n), PARTY.teamColor(t)
      KIT.panel(r.x, r.y, r.w, r.h, 10, c.dark)
      KIT.panel(r.x, r.y, r.w, 18, 9, c.fill)
      KIT.title(r.x + r.w / 2, r.y + 5, PARTY.TEAMS[t], 9, KIT.WHITE, c.dark, 0.5)
      if not size[t] then KIT.text(r.x + r.w / 2, r.y + 70, "noch leer", 8, KIT.WHITE, 0.5) end
    end
  end

  function PAGE.draw(now)
    local n, list, size = PARTY.teamChoices(), crew()
    if MP.role == "host" then
      for _, m in ipairs(modes()) do
        KIT.button(m.r, m.label, 10, m.on and KIT.YELLOW or KIT.CARD, m.on and KIT.AMBER_DK or KIT.INK, m.on and KIT.INK or KIT.WHITE, m.on and onModes and KIT.SLOT[1].fill)
      end
    else KIT.title(320, 42, n == 0 and "Der Gastgeber wählt die Spielart" or "In welches Team möchtest du?", 13, KIT.WHITE, KIT.INK, 0.5) end
    if n == 0 then drawSolo(list, now) return end
    drawColumns(size, n)
    eachChip(drawChip)
  end

  function PAGE.hint()
    if PARTY.teamChoices() == 0 then return MP.role == "host" and G.IN.hint("Hoch  Spielart wählen   ·   A  bestätigen", "Pfeil hoch  Spielart wählen   ·   Enter  bestätigen", "Oben die Spielart antippen") or "" end
    return G.IN.hint("Links/rechts  Team wechseln   ·   A  bestätigen" .. (MP.role == "host" and "   ·   Hoch  Spielart   ·   Y  auslosen" or ""),
      "Pfeile  Team wechseln   ·   Enter  bestätigen", "Team antippen. Wer offen bleibt, wird zugelost")
  end

  FLOW.screen(FLOW.TEAMS, PAGE)
end
