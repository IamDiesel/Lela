-- Lola-Kart 3D · Pfotenparty: Ablauf und Punkte
--
--   title -> [howto -> game -> gameover] -> cards -> rules -> veto -> reveal -> Rennen -> scores -> ... -> honors -> podium
-- Minispiele zusammen ueben (PARTY.startTry): nur howto -> game -> gameover, danach zurueck in den Raum zur Spielwahl.
-- In howto und reveal geht es erst weiter, wenn jeder Mensch "bereit" gedrueckt hat (S.readyMask, ein Bit je Platz).
--
-- Den Ablauf fuehrt der Gastgeber; wer allein spielt, ist Gastgeber ohne Mitspieler. Alles, was die Bildschirme
-- brauchen, steht in PARTY.S. Das Rennen selbst laeuft ganz normal, waehrenddessen ist S.phase = "race".
-- S.field[platz] = { drv, kart, kcol, human, name, skill }; die Plaetze sind dieselben wie im Rennen (G.racers).
return function(G)
  local PARTY, MP = G.PARTY, G.MP

  local RACE_PTS = { 10, 8, 6, 5, 4, 3, 2, 1 }
  local GAME_PTS = { 5, 3, 1 }
  local TITLE_PTS = 2                                    -- je Ehrentitel aus dem Rennen
  local TIMES = { title = 4, gameover = 4.5, scores = 7 }
  local TRY_LIMIT = 45                                   -- Sekunden fuer ein Torspiel beim gemeinsamen Ueben
  local ASK_READY = { howto = true, reveal = true }
  local CHOOSE_MAX = 40                                  -- so viele Sekunden darf der Sieger ueberlegen
  local RULE_CHOICES = 5                                 -- so viele Regeln passen neben "Ohne Sonderregel" aufs Bild
  local BOT_SKILL = { 0.25, 0.5, 0.8 }                   -- nach G.aiDiff

  PARTY.on = false
  -- Einstellungen des Gastgebers mit ihren Auswahlwerten; der erste Wert ist die Vorgabe
  PARTY.SETTINGS = {
    { key = "races",   name = "Rennen",          values = { 3, 5, 2 } },
    { key = "gates",   name = "Tore je Rennen",  values = { 1, 2, 3, 0 }, labels = { [0] = "Keine" } },
    { key = "tracks",  name = "Strecken",        values = { 1, 2, 3 } },      -- 3 = eigene Auswahl, siehe track_sets.lua
    { key = "mode",    name = "Spielen als",     values = { 1, 2, 3 } },      -- jeder fuer sich, feste Anzahl Teams, Paare: teams.lua
    { key = "teams",   name = "Teams",           values = { 2, 3, 4, 5 } },
    { key = "opening", name = "Eröffnungsspiel", values = { 1, 0 }, labels = { [0] = "Aus", "An" } },
    { key = "breaks",  name = "Pausenspiele",    values = { 1, 0 }, labels = { [0] = "Aus", "An" } },
    { key = "explain", name = "Erklärungen",     values = { 1, 0 }, labels = { [0] = "Aus", "An" } },
    -- Bild des Gastgebers am Fernseher
    { key = "tv",      name = "Fernseher",       values = { 1, 0 }, labels = { [0] = "Nur mein Bild", "Alle Spieler" } },
  }
  PARTY.cfg = {}

  function PARTY.loadSettings()
    for _, s in ipairs(PARTY.SETTINGS) do
      local v, ok = game.load_kv("party_" .. s.key, s.values[1]), false
      for _, w in ipairs(s.values) do ok = ok or w == v end
      PARTY.cfg[s.key] = ok and v or s.values[1]
    end
  end

  function PARTY.set(key, value)
    PARTY.cfg[key] = value
    game.save_kv("party_" .. key, value)
  end

  function PARTY.isHost() return MP.role ~= "client" end
  --- Wird gerade nur ein Minispiel geuebt, ohne Rennen und Punkte?
  function PARTY.trying() return PARTY.S ~= nil and PARTY.S.races == 0 end
  function PARTY.nameOf(slot)
    local f = PARTY.S.field[slot]
    return f.human and (f.name or "") ~= "" and f.name or G.KIT.name(G.DRIVERS[f.drv].name)
  end

  -- ===== Punkte =====

  --- Rangliste der Teams: { { team, pts, slots }, .. }. Punkte je Kopf, damit ungleiche Teams fair sind.
  function PARTY.standings()
    local S, list = PARTY.S, {}
    for t = 1, S.teams do list[t] = { team = t, sum = 0, slots = {} } end
    for slot = 1, #S.field do
      local e = list[S.team[slot]]
      e.sum, e.slots[#e.slots + 1] = e.sum + S.pts[slot], slot
    end
    for _, e in ipairs(list) do e.pts, e.last = e.sum / math.max(1, #e.slots), 99 end
    for rk, slot in ipairs(S.order or {}) do             -- Gleichstand: der bessere Platz zuletzt entscheidet
      local e = list[S.team[slot]]
      e.last = math.min(e.last, rk)
    end
    table.sort(list, function(a, b)
      if a.pts ~= b.pts then return a.pts > b.pts end
      if a.last ~= b.last then return a.last < b.last end
      return a.team < b.team
    end)
    return list
  end

  local function award(slot, pts)
    local S = PARTY.S
    S.gain[slot] = S.gain[slot] + pts
    S.pts[slot] = S.pts[slot] + pts
  end

  local function clearGain() for s = 1, #PARTY.S.field do PARTY.S.gain[s] = 0 end end

  -- ===== Phasen =====

  local function go(phase)
    local S = PARTY.S
    S.phase, S.t, S.limit, S.hold = phase, 0, TIMES[phase], nil
    S.readyMask, S.readyAt = 0, nil
    if phase == "honors" or phase == "podium" then PARTY.enterCeremony(phase) end
    if PARTY.onPhase then PARTY.onPhase(phase) end
  end

  --- Spiel fuer alle vorbereiten (Eroeffnung, Pause, Ueben). solo = Torspiel: jeder spielt in seinem eigenen Kasten.
  local function prepareGame(id, solo)
    local S = PARTY.S
    S.game, S.gameSeed, S.solo = id, S.rng(1, 1000000), solo and 1 or nil
    go("howto")
  end

  local function startGame()
    local S, players = PARTY.S, {}
    for s, f in ipairs(S.field) do players[s] = { drv = f.drv, skin = G.OUTFIT.skin(f.look), bot = not f.human and f.skill or nil } end
    S.run = PARTY.startGame(S.game, { seed = S.gameSeed, players = players, joint = not S.solo, limit = S.solo and TRY_LIMIT, warm = PARTY.cfg.explain == 1, team = S.team, teams = S.teams })
    S.seen = 0
    go("game")
  end

  local function gameOver()
    local S = PARTY.S
    S.order = PARTY.ranking(S.run)
    clearGain()
    if PARTY.trying() then go("gameover") return end
    for rk, slot in ipairs(S.order) do if GAME_PTS[rk] then award(slot, GAME_PTS[rk]) end end
    PARTY.count(S.order[1], "gameWins", 1)
    S.chooser = S.order[1]
    go("gameover")
  end

  --- Regel, die auf diesem Geraet noch nie gefahren wurde: Neues soll man schnell zu sehen bekommen. 0 = keine
  local function freshRule()
    for i = #PARTY.RULES, 1, -1 do if game.load_kv("party_rule_" .. PARTY.RULES[i].id, 0) == 0 then return i end end
    return 0
  end

  --- n Zahlen aus pool in zufaelliger Reihenfolge, unbenutzte zuerst
  local function pick(pool, used, n)
    local S, out = PARTY.S, {}
    for _, again in ipairs({ false, true }) do
      local list = {}
      for _, v in ipairs(pool) do if (used[v] or false) == again then list[#list + 1] = v end end
      for i = #list, 2, -1 do local j = S.rng(1, i); list[i], list[j] = list[j], list[i] end
      for _, v in ipairs(list) do if #out < n then out[#out + 1] = v end end
    end
    return out
  end

  --- Regeln zur Wahl: alle, bei mehr als fuenf die noch nicht gespielten zuerst. Ganz hinten 0 = ohne Sonderregel.
  local function dealRules()
    local S, all = PARTY.S, {}
    for i in ipairs(PARTY.RULES) do all[i] = i end
    local best = freshRule()
    if best == 0 or S.usedRules[best] then best = pick(all, S.usedRules, 1)[1] end
    local list = #all > RULE_CHOICES and pick(all, S.usedRules, RULE_CHOICES) or all
    table.sort(list)
    S.pick = 1
    for i, v in ipairs(list) do if v == best then S.pick = i end end
    list[#list + 1] = 0
    S.rules = list
  end

  --- Darf der Sieger Karte i nehmen? Gefahrene Strecken und die mit dem Veto nicht.
  local function isFree(i) return not PARTY.S.cards[i].used and i ~= PARTY.S.vetoed end
  local function freeCards()
    local out = {}
    for i in ipairs(PARTY.S.cards) do if isFree(i) then out[#out + 1] = i end end
    return out
  end

  --- Der Sieger waehlt zuerst die Strecke, danach getrennt die Regel. Zur Wahl stehen alle erlaubten Strecken; gefahrene
  --- sind gesperrt, bis keine mehr uebrig ist.
  local function dealCards()
    local S, allowed, left = PARTY.S, PARTY.allowedTracks(), 0
    for _, t in ipairs(allowed) do if not S.usedTracks[t] then left = left + 1 end end
    if left == 0 then S.usedTracks = {} end
    S.cards, S.vetoed = {}, nil
    for i, t in ipairs(allowed) do S.cards[i] = { track = t, used = S.usedTracks[t] } end
    dealRules()
    S.cursor, S.gateSeed, S.spin = freeCards()[1], S.rng(1, 1000000), S.rng(0, 11)
    go("cards")
  end

  local function nextRace()
    local S = PARTY.S
    S.race = S.race + 1
    if S.race > 1 and PARTY.cfg.breaks == 1 then prepareGame(PARTY.breakGame(S)) else dealCards() end
  end

  --- Wer hat ganz hinten das Vetorecht? Der Letzte der Wertung, einmal je Party. Computergegner legen nie ein Veto ein.
  local function vetoSlot()
    local S = PARTY.S
    if S.race < 2 or #freeCards() < 2 then return nil end    -- vor dem ersten Rennen liegt noch niemand hinten
    local last = PARTY.standings()[S.teams]
    for _, slot in ipairs(last.slots) do
      if S.field[slot].human and slot ~= S.chooser and not S.vetoUsed[slot] then return slot end
    end
  end

  --- Strecke genommen. Nach einem Veto steht die Regel schon fest.
  local function takeTrack()
    local S = PARTY.S
    S.track = S.cards[S.cursor].track
    go(S.vetoed and "reveal" or "rules")
  end

  local function takeRule()
    local S = PARTY.S
    S.rule = S.rules[S.pick]
    S.veto, S.vetoPick = vetoSlot(), 2
    go(S.veto and "veto" or "reveal")
  end

  --- Naechstes freies Feld in der Zeile darueber oder darunter (dy), moeglichst in derselben Spalte
  local function rowStep(at, n, cols, dy, free)
    local col, row = (at - 1) % cols, (at - 1) // cols + dy
    while row >= 0 and row * cols < n do
      local best
      for i = row * cols + 1, math.min(n, (row + 1) * cols) do
        if free(i) and (not best or math.abs((i - 1) % cols - col) < math.abs((best - 1) % cols - col)) then best = i end
      end
      if best then return best end
      row = row + dy
    end
    return at
  end

  --- Auswahl aus n Feldern in cols Spalten: liefert das neue Feld und ob es genommen wird. free(i) = waehlbar?
  local function choose(S, pad, at, n, cols, free)
    if not S.field[S.chooser].human then                 -- Computer: laeuft einmal durch und bleibt irgendwo stehen
      if S.t > 0.8 and S.t < 2 then
        at = (math.floor(S.t * 6) + S.spin) % n + 1
        while not free(at) do at = at % n + 1 end
      end
      return at, S.t > 2.2
    end
    local x, y = pad and pad.x or 0, pad and pad.y or 0
    local dx, dy = (x > 0.5 and 1) or (x < -0.5 and -1) or 0, (y > 0.5 and 1) or (y < -0.5 and -1) or 0
    if n > 1 and dx ~= 0 and dx ~= S.navDir then
      repeat at = (at - 1 + dx) % n + 1 until free(at)
      sfx.play("click")
    elseif dy ~= 0 and dy ~= S.navRow then
      at = rowStep(at, n, cols, dy, free)
      sfx.play("click")
    end
    S.navDir, S.navRow = dx, dy
    if S.t < 0.5 then return at, false end
    local tap = pad and pad.card
    if tap and tap <= n and free(tap) then return tap, true end
    return at, S.t > CHOOSE_MAX or (pad ~= nil and pad.press and not pad.touch)
  end

  --- Ja oder Nein? S.vetoPick: 1 = Ja, 2 = Nein. Liefert die Antwort, nil = noch keine. Nur der Gefragte antwortet; ist er
  --- weg oder ruehrt sich lange nicht, heisst das Nein.
  local function askVeto(S, pad)
    if not S.field[S.veto].human or S.t > CHOOSE_MAX then return 2 end
    if not pad or S.t < 0.5 then return nil end
    if pad.card then return pad.card end
    local to = pad.x < -0.5 and 1 or pad.x > 0.5 and 2 or S.vetoPick
    if to ~= S.vetoPick then S.vetoPick = to; sfx.play("click") end
    return pad.press and not pad.touch and S.vetoPick or nil
  end
  PARTY.ASK_MAX = CHOOSE_MAX

  local function startRace()
    local S = PARTY.S
    S.usedTracks[S.track] = true
    if S.rule > 0 then
      S.usedRules[S.rule] = true
      game.save_kv("party_rule_" .. PARTY.RULES[S.rule].id, 1)
    end
    go("race")
    G.trackIdx, G.gameMode, G.gpActive = S.track, "single", false
    if MP.role == "host" then MP.hostStartRace(false) else G.PHYS.startRace() end
  end

  --- Rennen gewertet (list = Karts in Zielreihenfolge). Kommt statt des normalen Zielbilds.
  function PARTY.raceDone(list)
    local S = PARTY.S
    G.state, MP.paused = "party", false
    if G.playBgmTheme then G.playBgmTheme("podium", true) end
    S.titles = {}
    for _, a in ipairs(G.FUN.awards or G.FUN.pickAwards()) do S.titles[#S.titles + 1] = G.FUN.awardLine(a) end
    if not PARTY.isHost() then S.t = 0 return end          -- Punkte vergibt der Gastgeber
    PARTY.tallyRace(list)
    clearGain()
    S.order = {}
    local final = S.race == S.races
    for rk, r in ipairs(list) do
      S.order[rk] = r.kartSlot
      award(r.kartSlot, (RACE_PTS[rk] or 0) * (final and 2 or 1))
    end
    for _, a in ipairs(G.FUN.awards or G.FUN.pickAwards()) do
      award(a.slot, TITLE_PTS)
    end
    S.chooser = S.order[1]
    sfx.play("applause")
    go("scores")
  end

  local function afterScores()
    local S = PARTY.S
    if S.race < S.races then nextRace() return end
    PARTY.beginHonors()
    go("honors")
  end

  -- ===== Start, Ende, je Bild =====

  --- Feld zusammenstellen: Menschen aus dem Raum, der Rest sind Aushilfskatzen.
  local function buildField()
    local field, skill = {}, BOT_SKILL[G.aiDiff or 2] or 0.5
    MP.buildHostGrid(true)
    for s, g in ipairs(MP.gridCfg) do
      field[s] = { drv = g.drv, kart = g.kart, kcol = g.kcol, look = g.look, human = g.isHuman, name = g.name, skill = skill }
    end
    return field
  end

  --- races = 0: nur ein Minispiel ueben, jeder fuer sich
  local function begin(races)
    local seed = math.random(1, 1000000)
    G.gameMode, G.gpActive = "single", false
    MP.active = true
    local S = { rng = PARTY.rng(seed), field = buildField(), race = 0, races = races, gates = PARTY.cfg.gates, explain = PARTY.cfg.explain == 1,
                pts = {}, gain = {}, tally = {}, usedTracks = {}, usedRules = {}, vetoUsed = {}, rule = 0, track = 1 }
    PARTY.S, PARTY.on = S, true
    G.tvParty = { on = PARTY.cfg.tv == 1, max = 6 }
    for s in ipairs(S.field) do S.pts[s], S.gain[s], S.tally[s] = 0, 0, {} end
    local picks = { PARTY.teamPick }
    for s, p in pairs(MP.peers) do picks[s] = p.team or 0 end
    S.team, S.teams = PARTY.drawTeams(#S.field, S.rng, picks)
    if races == 0 then S.teams = #S.field; for s = 1, S.teams do S.team[s] = s end end
    S.chooser = S.rng(1, #S.field)
    G.state = "party"
    if G.playBgmTheme then G.playBgmTheme("menu", true) end
  end

  function PARTY.start() begin(PARTY.cfg.races); go("title") end
  --- Minispiel id mit allen im Raum ueben; solo = Torspiel, jeder fuer sich
  function PARTY.startTry(id, solo) begin(0); prepareGame(id, solo) end
  --- Genug geuebt: alle zurueck in den Raum, der Gastgeber waehlt gleich das naechste Spiel
  function PARTY.endTry()
    PARTY.backToRoom()
    G.FLOW.enter(G.FLOW.GAME)
  end

  function PARTY.stop()
    PARTY.on, PARTY.S, PARTY.quitAsk = false, nil, nil
    G.tvParty = nil
    for _, key in ipairs({ "sprGate", "sprGatePin", "sprPotato" }) do
      if G[key] then gfx.free_sprite(G[key]); G[key] = nil end
    end
    PARTY.POLICE.free()
    PARTY.freeCeremony()
    if PARTY.freeScreens then PARTY.freeScreens() end
  end

  --- Sammelt die Bereit-Meldungen. Fehlt jemand, startet ein zweiter Druck des Gastgebers trotzdem.
  local function everyoneReady(S, pads)
    local all, force = true, false
    for s, f in ipairs(S.field) do
      local bit, press = 1 << (s - 1), pads[s] and pads[s].press and S.t > 0.5
      if f.human and S.readyMask & bit == 0 then
        if press then S.readyMask, S.readyAt = S.readyMask | bit, S.t; sfx.play("click"); PARTY.sendStateSoon() else all = false end
      elseif press and s == 1 and S.t > (S.readyAt or 0) + 1 then force = true end
    end
    return force or (all and S.t > (S.readyAt or 0) + 0.6)
  end

  local holdLeft = 0
  --- Gemeinsames Spiel fuer sec Sekunden anhalten: Der Fernseher ist gerade ausgefallen oder kommt zurueck.
  function PARTY.holdGame(sec)
    if PARTY.S.phase ~= "game" then return end
    holdLeft = sec
    PARTY.S.hold = math.ceil(sec)
    PARTY.sendStateSoon()
  end
  local function holding(S, dt)
    if not S.hold then return false end
    holdLeft = holdLeft - dt
    S.hold = holdLeft > 0 and math.ceil(holdLeft) or nil
    return S.hold ~= nil
  end

  --- pads[platz] = { a, x, y, press }: Eingaben aller Menschen, press = in diesem Bild gedrueckt
  function PARTY.advance(pads, dt)
    local S = PARTY.S
    S.t = S.t + dt
    local anyPress = false
    for s, f in ipairs(S.field) do if f.human and pads[s] and pads[s].press and S.t > 0.5 then anyPress = true end end
    local p = S.phase
    if ASK_READY[S.phase] and not everyoneReady(S, pads) then return end
    local over = S.limit and (S.t >= S.limit or anyPress)

    if p == "title" and over then
      if PARTY.cfg.opening == 1 then S.race = 1; prepareGame("kater") else nextRace() end
    elseif p == "howto" then startGame()
    elseif p == "game" and holding(S, dt) then return
    elseif p == "game" then
      if PARTY.updateGame(S.run, pads, dt) then
        S.endT = (S.endT or 0) + dt
        if S.endT > (S.run.def.outro or 1.2) then S.endT = nil; gameOver() end
      end
    elseif p == "gameover" and over then if PARTY.trying() then PARTY.endTry() else dealCards() end
    elseif p == "cards" then
      local taken
      S.cursor, taken = choose(S, pads[S.chooser], S.cursor, #S.cards, PARTY.cardCols(#S.cards), isFree)
      if taken then takeTrack() end
    elseif p == "rules" then
      local taken
      S.pick, taken = choose(S, pads[S.chooser], S.pick, #S.rules, 3, function() return true end)
      if taken then takeRule() end
    elseif p == "veto" then
      local answer = askVeto(S, pads[S.veto])
      if answer == 1 then
        S.vetoUsed[S.veto], S.vetoed = true, S.cursor
        S.cursor, S.veto = freeCards()[1], nil
        sfx.play("boo")
        go("cards")
      elseif answer then go("reveal") end
    elseif p == "reveal" then startRace()
    elseif p == "scores" and over then afterScores()
    elseif p == "honors" then if PARTY.advanceHonors(anyPress) then go("podium") end
    elseif p == "podium" and anyPress and S.t > 3 then
      if not PARTY.backToRoom() then PARTY.stop(); MP.returnToMainMenu() end
    end
  end

  --- Pausenspiel fuers naechste Rennen, reihum und ueber die Party hinaus: Die naechste macht dort weiter, sonst kaemen bei drei
  --- Rennen immer nur die ersten beiden dran. Neue Spiele kommen einfach in die Liste.
  local BREAKS = { "huetchen", "kampf", "strand", "lava", "wettflug", "tisch" }
  function PARTY.breakGame()
    local n = game.load_kv("party_break", 0) % #BREAKS
    game.save_kv("party_break", n + 1)
    return BREAKS[n + 1]
  end
end
