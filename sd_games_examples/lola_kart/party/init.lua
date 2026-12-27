-- Lola-Kart 3D · Pfotenparty: Partymodus. Laedt die Bausteine in der richtigen Reihenfolge und legt G.PARTY an.
-- Aufruf ganz am Ende von main.lua, weil hooks.lua die fertigen Funktionen des Spiels umhuellt.
return function(G)
  G.PARTY = {}
  for _, name in ipairs({ "canvas", "games", "game_flatter", "game_wettflug", "game_dose", "game_kater", "game_tisch", "game_lava", "game_mathe", "fight_moves", "fight_art", "game_kampf",
                          "touch", "rules", "honors", "guide", "session", "page", "teams", "track_sets", "gates", "police", "schrott", "setup", "screens", "link", "hooks" }) do
    game.load_module("party/" .. name .. ".lua")(G)
  end
end
