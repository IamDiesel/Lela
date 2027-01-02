-- Lola-Kart 3D · Belaege und Grafikeffekte (nur Android und Linux)
--
-- Schalter "Effekte" in den Grafikoptionen (KV "fx"): Automatisch, Aus, Belaege, dazu Schatten, Alles.
--   Belaege     feine Koernung, Halme, Maserung und Relief statt der 32er-Kacheln (Normal Mapping),
--               dazu durchsichtige Edelsteine im Vulkan
--   Schatten    Ecken und Kontaktstellen werden dunkler (Umgebungsverdeckung)
--   Alles       dazu Naesse und Politur mit Spiegelungen, und Klarlack auf den 3D-Karts
-- Automatisch beginnt mit Alles und geht eine Stufe zurueck, wenn das Bild anhaltend stockt.
--
-- Die Strecken wissen davon nichts: gen_tex und load_tex sind umhuellt, der Belag ergibt sich aus dem Muster oder dem
-- Dateinamen. Eine neue Bodentextur braucht hier nur einen Eintrag in FILES. Naesse und Politur aendern das Fahren nicht.
-- Kennt die App die Effekte nicht (Tab5), bleiben nur leere Aufrufe.
return function(G)
  local FX = { mode = 0, auto = { 4, 4 } }                 -- auto: selbst gefundene Stufe fuer ein Bild und fuer das geteilte
  G.SURF = FX
  FX.NAMES = { [0] = "Automatisch", "Aus", "Beläge", "Beläge, Schatten", "Alles" }
  local MASK = { 0, 17, 19, 31 }                     -- 1 Belaege, 2 Verdeckung, 4 Spiegelungen, 8 Klarlack, 16 Edelsteine

  function FX.available() return r3d ~= nil and r3d.set_effects ~= nil and r3d.set_tex_surface ~= nil end
  if not FX.available() then
    local function no() return false end
    FX.init, FX.cycle, FX.watchSpeed, FX.offered = no, no, no, no
    return
  end

  -- Muster von r3d.gen_tex -> { Belag, Staerke des Reliefs, Politur 0..31, Anteil nasser Stellen 0..1 }
  local PRESETS = {
    asphalt = { "asphalt", 1.0 }, lawn = { "grass", 1.0 }, sand = { "sand", 1.0 }, wood = { "wood", 0.9 }, parquet = { "wood", 0.7, 8 },
    concrete = { "stone", 0.7 }, hedge = { "grass", 1.4 }, tiles = { "tiles", 0.8, 9 }, ice_tile = { "tiles", 0.5, 20 },
    rug = { "fabric", 1.0 }, sofa = { "fabric", 1.0 }, facade = { "plain", 1.0 }, roof = { "tiles", 1.2 },
    bookshelf = { "plain", 1.0 }, checker = { "plain", 1.0 }, turbo_chevron = { "plain", 0.6 }, conveyor = { "plain", 1.0 },
  }
  -- Dateiname ohne "sprites/tex_" und ".png"
  local FILES = {
    k9_asphalt = { "asphalt", 1.0, 0, 0.42 }, k9_lawn = { "grass", 1.0 }, k9_gravel = { "stone", 0.8 }, k9_wood = { "wood", 1.0 },
    k9_carton = { "wood", 0.6 }, k9_catnip = { "grass", 1.0 }, k9_hedge = { "grass", 1.4 },
    j8_road = { "asphalt", 0.8, 0, 0.30 }, j8_snow = { "snow", 1.0 }, j8_path = { "snow", 0.8, 0, 0.22 }, j8_timber = { "wood", 1.0 },
    j8_plaster = { "stone", 0.4 }, j8_roof = { "snow", 0.6 }, j8_forest = { "plain", 0.8 }, j8_rock = { "stone", 1.0 }, j8_shed = { "wood", 0.8 },
    j8_gift = { "plain", 0.6, 6 }, j8_drift = { "plain", 0.6 }, j8_ice = { "tiles", 0.4, 20 },
    k10_plush = { "fabric", 1.0 }, k10_cloud = { "plain", 0.5 }, k10_yarn = { "fabric", 1.0 }, k10_space = { "plain", 0.3, 10 },
    k10_moon = { "sand", 0.8 }, k10_cloudsea = { "plain", 0.5 },
    k11_floor = { "tiles", 0.6, 11 }, k11_counter = { "wood", 0.7, 7 }, k11_steel = { "plain", 0.6, 12 }, k11_ramp = { "plain", 1.0 },
    k11_tunnel = { "plain", 0.6, 6 }, k11_mat = { "fabric", 1.2 }, k11_parquet = { "wood", 0.7, 8 }, k11_shelf = { "wood", 0.6 },
    k11_tileblue = { "tiles", 0.7, 12 },
    s12_sand = { "sand", 1.0 }, s12_wet = { "sand", 0.6, 9 }, s12_boards = { "wood", 1.0, 0, 0.16 }, s12_jungle = { "grass", 1.1 },
    s12_path = { "sand", 0.8 }, s12_track = { "sand", 0.9 }, s12_litter = { "sand", 0.9 }, s12_rock = { "stone", 1.1 }, s12_castle = { "tiles", 0.9 },
    sm_floor = { "tiles", 0.5, 10 }, sm_ceil = { "tiles", 0.5 }, sm_shelf = { "plain", 1.0 }, sm_fridge = { "plain", 0.6 },
    sm_awning = { "plain", 0.4 }, sm_pallet = { "plain", 1.0 },
    z5_floor = { "wood", 0.6, 9 }, z5_rug = { "fabric", 1.0 }, z5_sisal = { "fabric", 1.2 }, z5_fur = { "fabric", 0.8 },
    z5_sofa = { "fabric", 1.0 }, z5_books = { "plain", 1.0 },
    t16_road = { "asphalt", 1.0, 0, 0.42 }, t16_pave = { "tiles", 0.5, 4 }, t16_dach = { "tiles", 0.9, 6 }, t16_fac_a = { "plain", 0.5 },
    t16_fac_b = { "plain", 0.5 }, t16_werbung = { "plain", 0.4 },
  }

  local function apply(slot, s) if s then r3d.set_tex_surface(slot, s[1], s[2], s[3] or 0, s[4] or 0) end end

  local genTex, loadTex = r3d.gen_tex, r3d.load_tex
  function r3d.gen_tex(slot, preset, ...)
    genTex(slot, preset, ...)
    local s = PRESETS[preset]
    if preset == "asphalt" and G.trackIdx == 6 then s = { "asphalt", 1.0, 0, 0.32 } end     -- nach dem Regen
    apply(slot, s)
  end
  function r3d.load_tex(slot, file, ...)
    local ok = loadTex(slot, file, ...)
    if ok then apply(slot, FILES[file:match("tex_([%w_]+)%.png$") or ""]) end
    return ok
  end

  -- ===== Einstellung =====

  local KEY = { "fxau", "fxas" }                     -- KV je Eintrag von FX.auto
  local view = 1                                     -- 1 ein Bild, 2 geteiltes Bild

  -- Bei "3D-Details: Sparsam" bleibt alles aus und der Schalter fehlt im Menue
  function FX.offered() return (G.detail3d or 2) >= 2 end
  local function refresh() r3d.set_effects(FX.offered() and MASK[(FX.mode > 0) and FX.mode or FX.auto[view]] or 0) end

  function FX.init()
    FX.mode = G.clamp(game.load_kv("fx", 0), 0, 4)
    for i, key in ipairs(KEY) do FX.auto[i] = G.clamp(game.load_kv(key, 4), 1, 4) end
    local detail = G.M3.refreshDetail
    function G.M3.refreshDetail() detail(); refresh() end
    refresh()
  end

  function FX.cycle(dir)
    FX.mode = (FX.mode + (dir or 1)) % 5
    if FX.mode == 0 then                             -- neu ausprobieren
      for i, key in ipairs(KEY) do FX.auto[i] = 4; game.save_kv(key, 4) end
    end
    game.save_kv("fx", FX.mode)
    refresh()
  end

  local SLOW_FPS, SLOW_TIME = 52, 2.0             -- so lange unter 52 Bildern je Sekunde, dann eine Stufe weniger
  local slowT, avgDt = 0, 1 / 60

  --- Je Bild im Rennen. true, solange das Bild stockt und hier noch etwas zu sparen ist (dann bleibt die Sichtweite).
  function FX.watchSpeed(dt)
    if FX.mode ~= 0 or not G.use3d or not FX.offered() then return false end
    local now = G.isSplit(G.splitViews()) and 2 or 1
    if now ~= view then view, slowT, avgDt = now, 0, 1 / 60; refresh() end
    if FX.auto[view] <= 1 then return false end
    avgDt = avgDt + (math.min(dt, 0.1) - avgDt) * 0.05
    slowT = (avgDt > G.slowDt(SLOW_FPS)) and slowT + dt or 0
    if slowT > SLOW_TIME then
      slowT, avgDt = 0, 1 / 60
      FX.auto[view] = FX.auto[view] - 1
      game.save_kv(KEY[view], FX.auto[view])
      refresh()
    end
    return slowT > 0
  end
end
