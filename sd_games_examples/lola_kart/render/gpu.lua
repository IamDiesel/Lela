-- Lola-Kart 3D · Schalter "Zeichnen mit": Prozessor oder Grafikeinheit (nur Android, KV "gpu")
--
-- Wer das Bild fuellt, entscheidet allein die Engine (r3d.gpu, LuaRenderer3DGpu.h). Strecken und Regeln wissen davon nichts.
-- Probe: Die Grafikeinheit kann noch keine Effekte, kein Wetter und kein Wasser. Ist sie gewaehlt, sind Effekte und Wetter
-- deshalb aus, und Strecken mit Wasser oder Lava zeichnet weiter der Prozessor. Die eigenen Einstellungen dazu bleiben gespeichert.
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
    G.M3.refreshDetail()                                   -- Effekte aus oder wieder an
  end

  --- Beschriftung fuer die Optionen; sagt auch, wenn hier trotzdem der Prozessor zeichnet
  function GPU.label()
    if not GPU.on then return "Prozessor" end
    local racing = G.state == "race" or G.state == "countdown"
    return (racing and r3d.gpu() ~= "") and "Grafikeinheit (hier Prozessor)" or "Grafikeinheit"
  end
end
