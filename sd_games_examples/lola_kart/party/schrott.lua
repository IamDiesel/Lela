-- Lola-Kart 3D · Pfotenparty: Regel "Schrottkart"
--
-- Alle fahren Karts vom Schrottplatz: Der Verschleiss (core/wear.lua) gilt in diesem Rennen, auch wenn er in den Optionen aus ist.
return function(G)
  local PARTY = G.PARTY

  --- Flinke Reparaturen zaehlen fuer die Ehrungen
  function G.WEAR.onFixed(slot, quick)
    if quick and PARTY.on then PARTY.count(slot, "fixes", 1) end
  end

  PARTY.RULES[#PARTY.RULES + 1] = { id = "schrott", name = "Schrottkart",
    txt = "Jeder Rempler nutzt das Kart ab. Qualmt es, such eine Werkzeugkiste, sonst musst du aussteigen und hämmern!",
    start = function() G.WEAR.start(true) end }
end
