-- Lola-Kart 3D · Wie lange sich ein Kart nach einem Treffer dreht (Optionen und Pause)
--
-- VOLL ist die Fassung, fuer die Items und Hindernisse abgestimmt sind. 1/2 (ab Werk) und 1/3 kuerzen jeden Dreher auf diesen
-- Anteil, bei AUS faehrt das Kart sofort weiter. Den Tempoverlust des Treffers selbst gibt es in jeder Stufe, ebenso den Schutz
-- danach: Er dauert immer so lange wie bei VOLL, sonst wuerde man mit kurzen Drehern oefter getroffen.
-- Gilt fuer alle Karts, auch fuer Computergegner. Im WLAN zaehlt die Einstellung des Hosts (START-Paket).
return function(G)
  local MP = G.MP
  local SP = { NAMES = { "Aus", "1/3", "1/2", "Voll" } }
  G.SPIN = SP
  local SHARE = { 0, 1 / 3, 1 / 2, 1 }
  local OFF, HALF, FULL = 1, 3, 4
  local DIZZY_MIN = 0.6              -- so lange sind die Sternchen mindestens zu sehen (Sekunden)

  SP.mode = HALF                     -- Einstellung auf diesem Geraet
  SP.race = HALF                     -- was im laufenden Rennen gilt

  function SP.load() SP.mode = G.clamp(game.load_kv("spin", HALF), OFF, FULL) end

  --- Schaltet weiter. Wirkt ab dem naechsten Rennstart.
  function SP.cycle(dir)
    SP.mode = (SP.mode - 1 + (dir or 1)) % #SHARE + 1
    game.save_kv("spin", SP.mode)
  end

  function SP.label() return SP.NAMES[SP.mode] end

  --- Vor jedem Rennen: Was gilt? Mitspieler im WLAN nehmen die Wahl des Hosts.
  function SP.start()
    local host = MP.active and MP.role == "client" and MP.hostSpin
    SP.race = G.clamp(host or SP.mode, OFF, FULL)
  end

  --- Aus der vollen Drehzeit wird die, die in diesem Rennen gilt.
  function SP.time(sec) return sec * SHARE[SP.race] end
  --- So lange zeigt das Kart Sternchen
  function SP.dizzy(sec) return math.max(SP.time(sec), math.min(sec, DIZZY_MIN)) end
  --- Faehrt man nach Treffern sofort weiter?
  function SP.off() return SP.race == OFF end
end
