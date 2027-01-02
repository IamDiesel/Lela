-- Lola-Kart 3D · Fehlersuche: Drifttaste gedrueckt, aber kein Drift
--
-- Daniel meldete zweimal, dass die Drifttaste bei gehaltenem Gas zeitweise nichts tat. Im Simulator liess sich das nicht
-- nachstellen. Diese Datei merkt sich am Geraet, woran es lag. Zusammen mit tasten.txt (KeyLog.java: was Android wirklich
-- meldet) laesst sich der Fall danach eindeutig zuordnen. Ist er geklaert, kann beides wieder weg.
--
--   TRACE.watch(eintrag, spiel, wants, axis)   einmal je Bild; spiel = Spiel seines Fahrers, wants = seine Drifttaste ist unten
-- Spielstand: driftnix = Zahl der Faelle, driftnixa = Zustand beim letzten Fall. Bits: 0 stumm, 1 Taste von vorher
-- gehalten, 2 Rennen, 3 Minispiel, 4 Drift und 5 Gas nach der Belegung, 6 Drift im Spiel, 7 eigenes Gas, 8 Controller, 9 Drift
-- wartet auf Lenkung, 10 weiterer Spieler, 11 gedrueckt, bevor Tempo und Lenkung reichten, ab 12 die rohen Tasten A bis R2
return function(G)
  local TRACE = {}
  local WAIT, FAST, STEER = 0.3, 500, 0.35       -- so lange darf es dauern, gezaehlt ab genug Tempo und Lenkung

  function TRACE.watch(p, g, wants, axis)
    if wants and not p.wanted then p.traceAt, p.traceLate = game.time(), false end
    p.wanted = wants
    if not wants then p.traceAt = nil end
    if not p.traceAt or not g then return end
    local pl = g.state == "race" and g.racers[g.MP.localSlot()]
    if not pl or g.drifting or pl.finished or pl.route or (g.airAlt or 0) > 0.02 or g.gliderTimer > 0
      or g.PARTY.on and g.PARTY.GATE.isBusy(g.MP.localSlot()) then
      p.traceAt = nil
      return
    end
    if pl.speed < FAST or pl.spinTimer > 0 or math.abs(axis) < STEER and not g.inLeft and not g.inRight then      -- gedrueckt, bevor es driften konnte
      p.traceAt, p.traceLate = game.time(), true
      return
    end
    if game.time() - p.traceAt < WAIT then return end
    p.traceAt = nil
    local function bit(n, on) return on and 1 << n or 0 end
    local state = bit(0, p.mute) | bit(1, p.skip & 0xFF ~= 0) | bit(2, p.mode == "race") | bit(3, p.mode == "mini")
      | bit(4, p.out & 32 ~= 0) | bit(5, p.out & 1 ~= 0) | bit(6, g.inDrift) | bit(7, g.IN.manualGas) | bit(8, g.inSource == "gamepad")
      | bit(9, g.driftHopArmed > 0) | bit(10, g ~= G) | bit(11, p.traceLate) | (p.raw & 0xFF) << 12
    local n = game.load_kv("driftnix", 0) + 1
    game.save_kv("driftnix", n)
    game.save_kv("driftnixa", state)
    print(string.format("Kein Drift Nr. %d, Zustand %x", n, state))
  end

  return TRACE
end
