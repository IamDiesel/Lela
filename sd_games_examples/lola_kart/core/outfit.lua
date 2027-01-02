-- Lola-Kart 3D · Ausstattung eines Fahrers: Kostuem, Schirm-Motiv, Turbo-Farbe, Fahrzeugmods und Tuning
--
-- Fahrer, Kart und Lack stehen in core/garage.lua. Hier kommt der Rest dazu, damit ihn auch die anderen Geraete und das
-- geteilte Bild zeigen: Im WLAN reist er als eine Zahl ("look") im selben Feld wie der Lack mit.
--
--   OUTFIT.code()            look des eigenen Fahrers
--   OUTFIT.pack / unpack     Lack und look <-> eine Zahl
--   OUTFIT.wear(r, look)     auf ein Kart im Rennen uebertragen: r.skin, r.glider, r.fx, r.mods, r.tune
--   OUTFIT.cycle(key, dir)   im Raum durchschalten: die Felder aus FIELDS
--   OUTFIT.label / describe  Beschriftung und Wert eines Felds
--   OUTFIT.mods(look)        Fahrzeugmods, die in look stecken
return function(G)
  local OUTFIT = { FIELDS = { "drv", "skin", "kart", "col", "glider", "fx", "motor", "wheels", "tail", "chute", "glow", "sticker" } }
  G.OUTFIT = OUTFIT
  local LABEL = { drv = "Fahrer", skin = "Kostüm", kart = "Kart", col = "Farbe", glider = "Schirm-Motiv", fx = "Turbo",
    motor = "Motor", wheels = "Räder", tail = "Heck", chute = "Fallschirm", glow = "Licht unten", sticker = "Aufkleber" }

  local MOD_AT = 256      -- ab hier stehen in look die Fahrzeugmods (core/mods.lua)
  local TUNE_AT = MOD_AT * 6 ^ 4 // 1 | 0      -- und ab hier Licht und Aufkleber (core/tune.lua)
  local COLS = 20         -- Platz fuer den Lack. Das Ganze muss unter 2^31 bleiben: das Tab5 rechnet mit 32 Bit

  function OUTFIT.code()
    local P = G.PROG
    return math.floor((G.getDriverSkinActive(G.selDriver) or 0) + ((P and P.gliderSkin or 1) - 1) * 4 + ((P and P.fxSkin or 1) - 1) * 32)
      + G.MODS.code(G.selDriver) * MOD_AT + G.TUNE.code(G.selDriver) * TUNE_AT
  end
  function OUTFIT.pack(kcol, look) return math.floor(kcol) + (look or 0) * COLS end
  function OUTFIT.unpack(v)
    v = math.floor(tonumber(v) or 1)
    return G.clamp(v % COLS, 1, #G.KART_COLORS), v // COLS
  end

  --- Fahrzeugmods aus look: als Zahl / als Tabelle { motor, wheels, tail, chute }
  function OUTFIT.modCode(look) return (look or 0) % TUNE_AT // MOD_AT end
  function OUTFIT.mods(look) return G.MODS.decode(OUTFIT.modCode(look)) end

  --- Kostuem aus look: false = Original
  function OUTFIT.skin(look) return (look or 0) % 4 > 0 and look % 4 or false end

  function OUTFIT.wear(r, look, drv)
    look = look or 0
    r.skin = OUTFIT.skin(look)
    r.glider = G.clamp(look // 4 % 8 + 1, 1, #G.GLIDER_SKINS)
    r.fx = G.clamp(look // 32 % 8 + 1, 1, #G.EFFECT_SKINS)
    r.mods = OUTFIT.mods(look)
    r.tune = G.TUNE.of(look // TUNE_AT, drv or r.drv)
  end

  function OUTFIT.label(key) return LABEL[key] end
  --- Was ein Spieler in einem Feld gewaehlt hat; o = { drv, kart, col, look }
  function OUTFIT.describe(key, o)
    local KIT, d, w = G.KIT, G.DRIVERS[o.drv], {}
    OUTFIT.wear(w, o.look, o.drv)
    if w.tune and (key == "glow" or key == "sticker") then return G.TUNE.name(key, w.tune, o.drv) end
    if G.MODS.LIST[key] then return G.MODS.LIST[key][w.mods[key]].name
    elseif key == "drv" then return KIT.name(d.name)
    elseif key == "skin" then return KIT.de(d.skins[w.skin] or "Original")
    elseif key == "kart" then return KIT.name(G.KARTS[o.kart].name)
    elseif key == "col" then return KIT.name(G.KART_COLORS[o.col].name)
    elseif key == "glider" then return KIT.de(G.GLIDER_SKINS[w.glider].name)
    else return KIT.de(G.EFFECT_SKINS[w.fx].name) end
  end

  --- Naechstes freigeschaltetes Stueck einer Liste.
  local function nextFree(cur, n, dir, ok)
    for _ = 1, n do
      cur = (cur - 1 + dir) % n + 1
      if ok(cur) then break end
    end
    return cur
  end

  --- Schaltet ein Feld weiter und meldet es dem Raum. Aendern nimmt "bereit" zurueck. Liefert bei einem
  --- verschlossenen Kostuem den Hinweis, wofuer es das gibt.
  function OUTFIT.cycle(key, dir)
    local MP, P, hint = G.MP, G.PROG, nil
    MP.cfgSentAt, MP.ready = game.time(), false
    if key == "drv" then G.GARAGE.select(MP.freeDriver((G.selDriver - 1 + dir) % #G.DRIVERS + 1, MP.localLobbySlot(), dir))
    elseif key == "kart" then G.GARAGE.setKart(nextFree(G.selKart, #G.KARTS, dir, function(k) return not P or P.isKartUnlocked(k) end))
    elseif key == "col" then G.GARAGE.setCol(nextFree(G.selKartCol, #G.KART_COLORS, dir, function(c) return not P or P.isColorUnlocked(c) end))
    elseif key == "skin" and P then
      if not P.cycleDriverSkin(G.selDriver, dir) then
        local name, need = P.nextDriverSkin(G.selDriver)
        hint = name and need or "Trägt nur das Original"
      end
    elseif G.MODS.LIST[key] then G.MODS.cycle(key, dir)
    elseif key == "glow" or key == "sticker" then G.TUNE.cycle(key, dir)
    elseif key == "glider" and P then P.cycleGliderSkin(dir)
    elseif key == "fx" and P then P.cycleEffectSkin(dir) end
    MP.sendClientCfg()
    sfx.play("click")
    return hint
  end
end
