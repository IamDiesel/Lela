-- Lola-Kart 3D · Kaiserwanne: Der Motor ist eine Ente
--
-- Die Motorschleifen sind ein gehaltenes "aaaa" (tools/build_duck_tub_sounds.py), das mit der Drehzahl steigt.
-- Hier geht der Schnabel auf und zu, erst dadurch wird es ein "Quaaaaack" (QUACK.sing):
--   jeder Gang ist ein langes Quaken, Hochschalten setzt ein neues an
--   am Drehzahlende bleibt der Ton stehen und flattert; nach einigen Sekunden holt die Ente kurz Luft und macht auf
--   derselben Tonhoehe weiter
--   Runterschalten und Lastwechsel    "Quackquackquack", je hoeher die Drehzahl, desto schneller
--   Turbo zuendet                     "Quaaa-AAACK!" nach oben
--   Treffer oder Dreher               "Quackquackquack quaaaack"
-- Solange der Auspuff quakt, schweigt der Motor: Eine Ente hat nur einen Schnabel.
return function(G)
  local QUACK = {}
  G.QUACK = QUACK

  local BANK = 10                     -- Motorklang der Kaiserwanne (soundBank in data/config.lua)
  local PULL, LIFT = 0.42, 0.30       -- ab dieser Last zieht der Motor, unter dieser schiebt das Kart
  local PULL_T = 0.30                 -- so lange muss er gezogen haben, damit ein Lastwechsel zaehlt
  local REST = 0.90                   -- Pause bis zum naechsten Quackquackquack
  local FAST, MID = 0.82, 0.58        -- Drehzahl fuer schnelles und mittleres Quaken
  local SNAP = 0.045                  -- so lange ist der Schnabel beim Hochschalten zu
  local BREATH, GASP = 4.5, 0.13      -- nach so vielen Sekunden Dauerton holt sie Luft, so lange dauert das
  local IDLE = 1.1                    -- Laenge eines Quakens im Leerlauf
  local RISE, SCOOP = 0.13, 0.34      -- so lange und so tief von unten zieht die Stimme jedes neue Quaken hoch
  local FLUTTER_AT, FLUTTER = 0.9, 0.32   -- Drehzahlende: Flattern beginnt nach so vielen Sekunden, Staerke 0..1
  local AFTER_HIT = 2.6               -- danach kein Quackquackquack, waehrend sich die Gaenge neu sortieren
  local HIT_WAIT = 0.16               -- erst knallt der Treffer, dann schimpft die Ente
  local PLAY_T = { 0.62, 0.50, 0.40, turbo = 0.70, spin = 1.10 }   -- Dauer der Auspuffklaenge

  local wav, pulled, rest = nil, 0, 0
  local shut, sung = 0, 0             -- Restzeit mit geschlossenem Schnabel, Dauer des laufenden Quakens
  local carry = false                 -- nach dem Luftholen ohne neuen Anlauf weitermachen
  local spun, hitIn = false, nil      -- dreht sich gerade, Zeit bis zum Schimpfen

  function QUACK.load(bank)
    if bank ~= BANK or wav then return end
    wav = {}
    for key, file in pairs({ "q1", "q2", "q3", turbo = "turbo", spin = "spin" }) do wav[key] = sfx.load_wav("audio/snd_duck_" .. file .. ".wav") end
  end

  local function play(key)
    if wav and wav[key] then sfx.play_wav(wav[key], false) else sfx.play("quack") end
    rest, shut, sung, carry = math.max(REST, PLAY_T[key]), PLAY_T[key], 0, false
  end

  local function burst(rpm)
    if rest <= 0 then play((rpm > FAST) and 3 or ((rpm > MID) and 2 or 1)) end
  end

  --- Hochgeschaltet: neues Quaken ansetzen
  function QUACK.up(bank)
    if bank == BANK then shut, sung, carry = math.max(shut, SNAP), 0, false end
  end

  --- Runtergeschaltet: Quackquackquack
  function QUACK.down(bank, rpm)
    if bank == BANK then burst(rpm) end
  end

  --- Turbo zuendet. true, wenn dieses Kart dazu quakt
  function QUACK.turbo(bank)
    if bank ~= BANK then return false end
    play("turbo")
    return true
  end

  --- Je Bild fuer das eigene Kart: Treffer und Lastwechsel erkennen. load = Motorlast 0..1, spinning = dreht sich
  function QUACK.step(bank, rpm, load, spinning, dt)
    if bank ~= BANK then return end
    rest = math.max(0, rest - dt)
    if spinning and not spun then hitIn = HIT_WAIT end
    spun = spinning
    if hitIn then
      hitIn, pulled = hitIn - dt, 0
      if hitIn <= 0 then hitIn = nil; play("spin"); rest = AFTER_HIT end
      return
    end
    if load >= PULL then
      pulled = pulled + dt
    elseif load < LIFT then
      if pulled >= PULL_T then burst(rpm) end
      pulled = 0
    end
  end

  --- Je Bild direkt vor sfx.engine: Drehzahl, Schaltpause (= Schnabel zu, 0..1) und Begrenzer (= Flattern, 0..1).
  -- Alle anderen Karts bekommen ihre Werte unveraendert zurueck.
  function QUACK.sing(bank, rpm, shift01, limiter01, dt)
    if bank ~= BANK then return rpm, shift01, limiter01 end
    -- Gespreizt wie bei einem Rennmotor: Beim Schalten faellt der Ton deutlich, oben heult er
    local voice = 0.18 + 0.82 * G.clamp((rpm - 0.12) / 0.88, 0, 1.2) ^ 1.45
    if shut > 0 then
      shut = shut - dt
      return carry and voice or voice * (1 - SCOOP), 1.0, 0.0
    end
    sung = sung + dt
    if sung >= ((rpm < 0.35) and IDLE or BREATH) then
      carry = rpm >= 0.35
      shut, sung = GASP, 0
    end
    local top = (rpm > 0.84) and G.clamp(sung - (carry and 0.25 or FLUTTER_AT), 0, 1) or 0
    if not carry then voice = voice * (1 - SCOOP * math.max(0, 1 - sung / RISE)) end
    return voice, 0.0, math.max(limiter01, top * FLUTTER)
  end

  --- Lautstaerke eines Gegners in der Kaiserwanne: Auch er quakt, statt durchzusingen. seed trennt mehrere Enten
  function QUACK.rivalGain(bank, gain, now, seed)
    if bank ~= BANK then return gain end
    return ((now * 1.15 + seed * 0.37) % 1.0 < 0.78) and gain or gain * 0.05
  end
end
