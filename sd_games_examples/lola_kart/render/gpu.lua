-- Lola-Kart 3D · Schalter "Zeichnen mit": Prozessor oder Grafikeinheit (nur Android, KV "gpu")
--
-- Wer das Bild fuellt, entscheidet allein die Engine (r3d.gpu, LuaRenderer3DGpu.h). Strecken und Regeln wissen davon nichts.
-- Effekte, Wetter und Wasser malt sie genauso; dazu kommen Licht (gpu_light.lua) und Partikel, Fell und Gras (gpu_particles.lua).
-- Ab Werk die Grafikeinheit, nur auf den RG-Handhelds der Prozessor (dort nie gemessen). Wer selbst gewaehlt hat, behaelt seine Wahl.
-- Kennt die App das nicht (Tab5), fehlt der Schalter und G.GPU.on bleibt aus.
return function(G)
  local GPU = { on = false }
  G.GPU = GPU

  function GPU.available() return r3d ~= nil and r3d.gpu ~= nil end
  --- Was "Automatisch" fuer den einen Weg gefunden hat, gilt nicht fuer den anderen: neu ausprobieren
  local function forgetAuto()
    for key, top in pairs({ fxau = 4, fxas = 4, wfxau = 2, wfxas = 2 }) do game.save_kv(key, top) end
  end

  --- Vorgabe, solange niemand gewaehlt hat (KV "gpu" fehlt)
  local function factory()
    local name = net and net.device_name and net.device_name() or ""
    return name:sub(1, 2) ~= "RG"
  end

  --- Vor SURF.init und ATMO.init: Beide richten sich nach G.GPU.on
  function GPU.init()
    if not GPU.available() then GPU.on = false; return end
    local own = game.load_kv("gpu", -1)
    if own >= 0 then GPU.on = own == 1 else GPU.on = factory() end
    if own < 0 and GPU.on and game.load_kv("gpudef", 0) ~= 1 then   -- erster Start mit dieser Vorgabe
      game.save_kv("gpudef", 1); forgetAuto()
    end
    r3d.gpu(GPU.on)
  end

  function GPU.toggle()
    GPU.on = not GPU.on
    game.save_kv("gpu", GPU.on and 1 or 0)
    r3d.gpu(GPU.on)
    for m, top in pairs({ [G.SURF] = 4, [G.ATMO] = 2 }) do
      if m.auto and m.mode == 0 then m.auto[1], m.auto[2] = top, top end
    end
    forgetAuto()
    if GPU.on and G.LIGHT and G.LIGHT.fresh then G.LIGHT.fresh() end
    G.M3.refreshDetail()
  end

  --- Beschriftung fuer die Optionen; sagt auch, wenn hier trotzdem der Prozessor zeichnet
  function GPU.label()
    if not GPU.on then return "Prozessor" end
    local racing = G.state == "race" or G.state == "countdown"
    return (racing and r3d.gpu() ~= "") and "Grafikeinheit (hier Prozessor)" or "Grafikeinheit"
  end
end
