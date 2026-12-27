-- Lola-Kart 3D · Wasser und Lava
--
-- Ein Texturplatz wird mit G.LIQUID.set(platz, name) fluessig: Das Muster haengt dann an der Weltposition und bewegt
-- sich von selbst (LuaRenderer3D.cpp, setTexLiquid). Erst nach dem Laden der Texturen aufrufen, denn gen_tex und
-- load_tex machen den Platz wieder fest. Kennt die App das noch nicht, bleibt die geladene Textur stehen.
--   3D-Details sparsam (Tab5): Wellen (Wasser) oder gluehende Risse (Lava) in der 32x32-Textur
--   3D-Details voll:           feine Wellen, Wasser spiegelt Himmel und Sonne
-- In beiden Stufen hebt und senkt sich das Wasser nahe der Kamera wirklich, und in flachem Wasser sieht man den Grund.
-- Dafuer muss unter dem Wasser etwas liegen (Sand, Kacheln). Wo nichts liegt, bleibt es undurchsichtig.
return function(G)
  local LIQUID = {}
  G.LIQUID = LIQUID

  local WATER, LAVA, SHALLOW = 1, 2, 3
  local rgb = gfx.rgb
  -- Art, Grundfarbe, helle Farbe, Kachelgroesse (Welteinheiten, nur fein), Tempo, Wellenhoehe,
  -- Klarheit (Wassertiefe, nach der rund zwei Drittel des Grundes verschwunden sind)
  local KINDS = {
    sea     = { WATER,   rgb(8, 72, 122),   rgb(38, 164, 190),  70, 2.4, 0.60, 3.2 },
    foam    = { SHALLOW, rgb(40, 158, 180), rgb(120, 214, 214), 46, 1.7, 0, 0.5 },
    lagoon  = { SHALLOW, rgb(18, 128, 160), rgb(78, 204, 206),  40, 1.3, 0.22, 2.8 },
    river   = { WATER,   rgb(14, 84, 134),  rgb(58, 164, 204),  44, 3.2, 0.30, 2.0 },
    pond    = { WATER,   rgb(20, 84, 100),  rgb(66, 156, 150),  40, 1.4, 0.05, 1.5 },
    night   = { WATER,   rgb(12, 28, 58),   rgb(48, 88, 138),   44, 2.6, 0.05, 0.3 },
    basin   = { SHALLOW, rgb(22, 108, 190), rgb(96, 190, 240),  26, 1.2, 0.06, 0.3 },
    puddle  = { SHALLOW, rgb(58, 142, 186), rgb(172, 226, 240), 15, 0.6, 0, 0.16 },
    lava    = { LAVA,    rgb(58, 24, 26),   rgb(255, 168, 32),  78, 1.8 },
  }

  function LIQUID.set(slot, name)
    if not (r3d and r3d.set_tex_liquid) then return end
    local k = KINDS[name]
    r3d.set_tex_liquid(slot, k[1], k[2], k[3], k[4], k[5], k[6] or 0, k[7] or 0)
  end

  --- Fein oder einfach, passend zur Einstellung "3D-Details".
  function LIQUID.refresh()
    if r3d and r3d.liquid_fine then r3d.liquid_fine((G.detail3d or 1) >= 2) end
  end
end
