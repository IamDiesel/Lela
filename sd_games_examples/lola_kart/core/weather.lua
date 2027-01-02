-- Lola-Kart 3D · Tageszeit und Wetter: Was passiert wann im Rennen?
--
-- Einstellungen vor dem Rennen: "Tageszeit" und "Wetter", beide ab Werk auf Zufall. Der Host wuerfelt und schickt eine Zahl
-- mit (START-Paket). Alles Weitere ist eine Rechnung aus dieser Zahl, G.raceTime und der Runde des Fuehrenden: So ist das
-- Wetter auf allen Geraeten gleich, ohne dass im Rennen etwas gesendet wird.
-- Das Wetter aendert nur das Aussehen. Nasser Boden faehrt sich wie trockener, eine Pfuetze wirkt wie das Schlagloch darunter.
--
-- Gilt nur fuer die Strecken in W.TRACKS. Gemalt wird in render/atmosphere.lua, dort steht auch der Schalter "Wetter" (Bild).
return function(G)
  local W = {}
  G.WEATHER = W
  local floor, min, max = math.floor, math.min, math.max

  W.TIMES = { [0] = "Zufall", "Morgen", "Mittag", "Abendrot", "Nacht" }
  W.SKIES = { [0] = "Zufall", "Klar", "Wolkig", "Regen", "Sonnenfinsternis" }
  local MORNING, NOON, EVENING, NIGHT = 1, 2, 3, 4
  local CLEAR, CLOUDY, RAIN, ECLIPSE = 1, 2, 3, 4

  -- Strecken im Freien. snow: es schneit statt zu regnen, times: Gewicht der Tageszeiten bei Zufall
  W.TRACKS = {
    [6]  = { times = { 3, 4, 3, 2 } },
    [8]  = { times = { 1, 1, 3, 5 }, snow = true },
    [9]  = { times = { 3, 4, 3, 3 } },
    [12] = { times = { 0, 6, 1, 1 }, dusk = true }, -- wer dort mittags startet, faehrt in den Sonnenuntergang
    [13] = { times = { 0, 6, 1, 1 }, dusk = true }, -- die Belagerung am Schluss bei Fackellicht
    [14] = { times = { 2, 5, 2, 2 }, dusk = true }, -- das Hochwasser im Abendrot
    [15] = { times = { 2, 6, 2, 1 }, dusk = true }, -- Badeschluss im Abendrot
    [16] = { times = { 0, 0, 1, 0 }, nightfall = true }, -- startet im Abendrot, im Ziel leuchtet nur noch das Neon
  }
  local SKY_ODDS = { 34, 26, 30, 10 }

  local START = { 6.6, 12.5, 18.0, 21.6 }           -- Uhrzeit am Start
  local DRIFT = { 1.0, 1.0, 1.1, 0.4 }              -- so viele Stunden vergehen im Rennen
  local RACE_LEN = 200                              -- in etwa so vielen Sekunden, in langen Rennen immer langsamer
  local DUSK_FROM, DUSK_TO = 14.2, 18.8             -- Strecken mit dusk: Uhrzeit am Start und im Ziel
  local FALL_FROM, FALL_TO = 17.9, 21.2             -- Strecken mit nightfall: aus dem Abendrot in die Nacht
  local DUSK_MIN = 75                               -- Sekunden, die dieser Nachmittag mindestens dauert
  local ECLIPSE_LEN = 28                            -- Sekunden vom ersten bis zum letzten Biss

  W.time, W.sky = 0, 0                              -- Einstellung auf diesem Geraet
  W.on = false                                      -- laeuft ein Rennen mit Wetter?

  function W.load()
    W.time = G.clamp(game.load_kv("wtime", 0), 0, 4)
    W.sky = G.clamp(game.load_kv("wsky", 0), 0, 4)
  end

  --- Schaltet weiter. Wirkt ab dem naechsten Rennstart.
  function W.cycleTime(dir)
    if W.sky == ECLIPSE then W.time = NOON; W.cycleSky(1) end                  -- die gibt es nur mittags: Wetter zurueck auf Zufall
    W.time = (W.time + (dir or 1)) % 5
    game.save_kv("wtime", W.time)
  end
  function W.cycleSky(dir) W.sky = (W.sky + (dir or 1)) % 5; game.save_kv("wsky", W.sky) end

  --- Beschriftung fuer Menues. track = Strecke, um die es geht, oder nil (mehrere Strecken, Zufall).
  function W.timeLabel() return W.sky == ECLIPSE and "Mittag" or W.TIMES[W.time] end
  function W.skyLabel(track)
    return W.sky == RAIN and track and (W.TRACKS[track] or {}).snow and "Schnee" or W.SKIES[W.sky]
  end
  W.WHERE = "Ausflug, Stüble, Grand Prix, Strand, Burg, Tempel, Freibad, Miaukyo"   -- fuer Menues: die Strecken aus W.TRACKS

  local function pick(odds)
    local sum = 0
    for _, o in ipairs(odds) do sum = sum + o end
    local r = math.random() * sum
    for i, o in ipairs(odds) do r = r - o if r < 0 then return i end end
    return 1
  end

  W.PLAIN = 21                                      -- Mittag, klar: falls der Host noch kein Wetter kennt

  --- Wuerfelt das Wetter fuer das naechste Rennen auf G.trackIdx. Der Host schickt die Zahl mit, 0 = Strecke ohne Wetter.
  function W.roll()
    local def = W.TRACKS[G.trackIdx]
    W.rolled = 0
    if def then
      local time = W.time > 0 and W.time or pick(def.times)
      local sky = W.sky > 0 and W.sky or pick(SKY_ODDS)
      if sky == ECLIPSE then time = NOON end        -- dafuer muss die Sonne hoch genug stehen
      W.rolled = math.random(0, 99) * 100 + time * 10 + sky
    end
    return W.rolled
  end

  --- Vor dem Streckenbau: Wetter fuer dieses Rennen. `fromHost` nur bei Mitspielern im WLAN.
  function W.begin(fromHost)
    local def = W.TRACKS[G.trackIdx]
    local code = fromHost or W.rolled or W.roll()
    W.rolled = nil
    if code <= 0 then code = W.PLAIN end
    W.on, W.lap, W.eclipseAt, W.day = def ~= nil and G.ATMO.available(), nil, nil, 0
    W.forced, W.wetExtra = 0, 0
    G.ATMO.newRace()
    if not W.on then return end
    W.code, W.def = code, def
    W.seed, W.now, W.kind = floor(code / 100), G.clamp(floor(code / 10) % 10, 1, 4), G.clamp(code % 10, 1, 4)
    W.rainFrom = 26 + W.seed % 7 * 2                -- 26 bis 38 s nach dem Start
    W.rainTo = W.rainFrom + 58 + W.seed % 5 * 3
  end

  local function ramp(t, a, b)                      -- weich von 0 bei a auf 1 bei b
    local x = G.clamp((t - a) / (b - a), 0, 1)
    return x * x * (3 - 2 * x)
  end

  --- Anteil des Rennens, den der Fuehrende hinter sich hat, 0..1
  local function progress()
    local best = 0
    for _, r in ipairs(G.racers) do best = max(best, (r.lap or 1) - 1 + ((r.strayZ or r.z) % G.TRACK_LEN) / G.TRACK_LEN) end
    if best > 0.5 and G.raceTime < 8 then return 0 end                      -- Startaufstellung hinter der Linie
    return min(1, best / max(1, G.TOTAL_LAPS))
  end

  local S = {}                                      -- eine Tabelle fuer alle Bilder

  --- Zustand in diesem Augenblick:
  ---   hour    Uhrzeit, cloud Bewoelkung, rain Niederschlag, wet Naesse des Bodens, fill Fuellstand der Schlagloecher,
  ---   bow Regenbogen (alles 0..1), eclipse Versatz des Monds vor der Sonne (-2.2..2.2, sonst nil), dark 0..1 Verfinsterung
  function W.state()
    local t = G.raceTime or 0
    if W.def.dusk and W.now == NOON then S.hour = DUSK_FROM + (DUSK_TO - DUSK_FROM) * W.day
    elseif W.def.nightfall and W.now == EVENING then S.hour = FALL_FROM + (FALL_TO - FALL_FROM) * min(1, W.day * 1.25)
    else S.hour = START[W.now] + DRIFT[W.now] * 1.6 * (1 - math.exp(-t / (1.6 * RACE_LEN))) end
    local gust = 0.05 * math.sin(t * 0.05 + W.seed)
    S.cloud = ({ 0.53, 0.66, 0.53, 0.42 })[W.kind] + gust
    S.rain, S.wet, S.fill, S.bow = 0, 0, 0, 0
    if W.kind == RAIN then
      local a, b = W.rainFrom, W.rainTo
      S.cloud = max(S.cloud, 0.95 * ramp(t, a - 20, a - 1) * (1 - 0.62 * ramp(t, b - 6, b + 16)))
      S.rain = ramp(t, a, a + 9) * (1 - ramp(t, b - 9, b))
      S.wet = ramp(t, a + 2, a + 24) * (1 - 0.92 * ramp(t, b + 6, b + 62))
      S.fill = ramp(t, a + 4, a + 34) * (1 - ramp(t, b + 25, b + 90))
      S.bow = ramp(t, b - 5, b + 6) * (1 - ramp(t, b + 34, b + 52))
    end
    if W.forced > 0 then                            -- Rundenereignis mit Regen (Hochwasser, Sommerregen, Schneefall)
      S.cloud = max(S.cloud, 0.95 * min(1, W.forced * 1.5))
      S.rain, S.bow = max(S.rain, W.forced), S.bow * (1 - W.forced)
    end
    S.wet, S.fill = max(S.wet, min(1, W.wetExtra * 1.6)), max(S.fill, W.wetExtra)
    if W.def.snow then                              -- ein paar Flocken fallen dort immer
      S.rain, S.wet, S.fill, S.bow = max(S.rain, 0.16), S.wet * 0.45, 0, 0
    end
    S.eclipse, S.dark = nil, 0
    if W.eclipseAt then
      local p = (t - W.eclipseAt) / ECLIPSE_LEN
      if p > 0 and p < 1 then
        S.eclipse = 2.2 - 4.4 * ramp(p, 0, 0.42) * 0.5 - 4.4 * ramp(p, 0.58, 1) * 0.5     -- in der Mitte steht der Mond kurz still
        S.dark = (1 - G.clamp(math.abs(S.eclipse) / 1.5, 0, 1)) ^ 1.4
      end
    end
    return S
  end

  --- Je Physikschritt im Rennen
  function W.update(dt)
    if not W.on then return end
    local dark = W.eclipseAt and G.raceTime < W.eclipseAt + ECLIPSE_LEN      -- die Finsternis soll man sehen: Regen wartet
    local wantRain = not dark and (G.EVENTS.rain or G.K9 and G.trackIdx == 9 and G.K9.rain or G.J8 and G.trackIdx == 8 and G.J8.heavySnow)
    W.forced = G.clamp(W.forced + (wantRain and dt / 7 or -dt / 9), 0, 1)
    W.wetExtra = G.clamp(W.wetExtra + (W.forced > 0.5 and dt / 24 or -dt / 80), 0, 1)
    W.day = W.day + G.clamp(progress() - W.day, 0, dt / DUSK_MIN)           -- nie rueckwaerts, nie im Zeitraffer
    local lap = G.ROUTES.raceLap()
    if W.kind == ECLIPSE and not W.eclipseAt and G.TOTAL_LAPS <= 2 and G.raceTime > 10 then
      W.eclipseAt, W.told, W.cheered = G.raceTime, false, false             -- kurzes Rennen: In Runde 2 ist schon Finale
    end
    if lap ~= W.lap then
      if lap == 2 and W.kind == ECLIPSE and not W.eclipseAt then
        W.eclipseAt, W.told, W.cheered = G.raceTime + 4.5, false, false      -- nach der Ansage der Strecke
      end
      W.lap = lap
    end
    -- Regen ist durchgehend zu hoeren, solange er faellt. Unter Dach klingt er dumpf, Schnee faellt leise.
    if sfx.rain and not W.def.snow and G.ATMO.level() > 0 and not (G.TVSOUND and G.TVSOUND.seat) then
      local rain, pl = W.state().rain, G.MP.localPlayer()
      if rain > 0 then
        local seg = pl and G.ROUTES.segFor(pl)
        sfx.rain(rain, seg and ((seg.tunnel or 0) > 0 or seg.dry) and 1 or 0)
      end
    end
    if W.eclipseAt and G.ATMO.level() > 0 then
      local t = G.raceTime - W.eclipseAt
      if t > 0 and not W.told then
        W.told = true
        G.showBubble("HUCH! WER KNABBERT DA AN DER SONNE?", 2.6, G.C.gold)
      elseif t > ECLIPSE_LEN * 0.44 and not W.cheered then
        W.cheered = true
        G.showBubble("SONNENFINSTERNIS! LICHTER AN!", 2.6, G.C.gold)
        for _, r in ipairs(G.racers) do G.spawnEmote(r, "star", 2.4) end
      end
    end
  end
end
