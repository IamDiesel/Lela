-- Lola-Kart 3D · Schalter "Zeichnen mit": Prozessor oder Grafikeinheit (nur Android, KV "gpu")
--
-- Wer das Bild fuellt, entscheidet allein die Engine (r3d.gpu, LuaRenderer3DGpu.h). Strecken und Regeln wissen davon nichts.
-- Effekte, Wetter und Wasser malt sie genauso; dazu kommen Licht (gpu_light.lua) und Partikel, Fell und Gras (gpu_particles.lua).
-- Kennt die App das nicht (Tab5), fehlt der Schalter und G.GPU.on bleibt aus.
return function(G)
  local GPU = { on = false }
  G.GPU = GPU

  function GPU.available() return r3d ~= nil and r3d.gpu ~= nil end
  --- Vor SURF.init und ATMO.init: Beide richten sich nach G.GPU.on
  function GPU.init()
    GPU.on = GPU.available() and game.load_kv("gpu", 0) == 1
    if GPU.available() then r3d.gpu(GPU.on) end
  end

  function GPU.toggle()
    GPU.on = not GPU.on
    game.save_kv("gpu", GPU.on and 1 or 0)
    r3d.gpu(GPU.on)
    -- Was "Automatisch" fuer den einen Weg gefunden hat, gilt nicht fuer den anderen: neu ausprobieren
    for m, top in pairs({ [G.SURF] = 4, [G.ATMO] = 2 }) do
      if m.auto and m.mode == 0 then m.auto[1], m.auto[2] = top, top end
    end
    for key, top in pairs({ fxau = 4, fxas = 4, wfxau = 2, wfxas = 2 }) do game.save_kv(key, top) end
    G.M3.refreshDetail()
  end

  --- Beschriftung fuer die Optionen; sagt auch, wenn hier trotzdem der Prozessor zeichnet
  function GPU.label()
    if not GPU.on then return "Prozessor" end
    local racing = G.state == "race" or G.state == "countdown"
    return (racing and r3d.gpu() ~= "") and "Grafikeinheit (hier Prozessor)" or "Grafikeinheit"
  end
end
