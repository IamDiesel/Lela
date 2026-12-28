-- Lola-Kart 3D · Pfotenparty: Welche Strecken duerfen in der Party drankommen?
--
-- Zwei fertige Sets (Einstellung "tracks": 1 = 3D-Strecken, 2 = alle) oder eine eigene Auswahl (3), die als Bitmaske
-- gespeichert wird. Die Bilder zum Antippen sind Schritt 3 der Einstellungen (setup.lua):
--
--   PARTY.allowedTracks()    Liste der erlaubten Streckennummern, nie leer
--   PICKER.items(y, h)       Knoepfe fuer die Seite; y, h = Zeile mit den Sets. Darueber Tageszeit und Wetter
--   PICKER.summary()         "8 von 13"
--   PICKER.free()            Bilder freigeben, sobald die Seite zu ist
--   PICKER.tile(...)         Bild mit Name und Rand, auch fuer die Streckenwahl des Siegers (screens.lua)
return function(G)
  local PARTY, KIT = G.PARTY, G.KIT
  local PICKER = {}
  PARTY.TRACKPICKER = PICKER

  local SET_3D, SET_ALL, SET_OWN = 1, 2, 3
  local RETRO = 4                                        -- die Strecken 1 bis 4 sind die alten in 2D
  local KEY = "party_trackmask"

  local function presetMask(set)
    local all = (1 << #G.TRACKS) - 1
    return set == SET_3D and all & ~((1 << RETRO) - 1) or all
  end
  local function mask()
    if PARTY.cfg.tracks ~= SET_OWN then return presetMask(PARTY.cfg.tracks) end
    local own = math.floor(game.load_kv(KEY, 0)) & presetMask(SET_ALL)
    return own ~= 0 and own or presetMask(SET_3D)
  end
  local function has(i) return mask() >> (i - 1) & 1 == 1 end

  function PARTY.allowedTracks()
    local out = {}
    for i = 1, #G.TRACKS do if has(i) then out[#out + 1] = i end end
    return out
  end

  local function useSet(set)
    PARTY.set("tracks", set)
  end

  --- Eine Strecke an- oder abwaehlen; daraus wird immer die eigene Auswahl. Eine muss uebrig bleiben.
  local function toggle(i)
    local m = mask() ~ (1 << (i - 1))
    if m == 0 then sfx.play("spin") return end
    game.save_kv(KEY, m)
    useSet(SET_OWN)
  end

  -- ===== Bilder =====

  local pics, wanted = {}, false

  local function loadPics()
    if wanted then return end
    wanted = true
    G.LOADER.run("partytracks", function()
      for i = 1, #G.TRACKS do
        pics[i] = gfx.load_sprite("sprites/preview_track" .. i .. ".png")
        G.LOADER.pause()
      end
    end)
  end

  function PICKER.free()
    G.LOADER.drop("partytracks")
    for _, p in pairs(pics) do gfx.free_sprite(p) end
    pics, wanted = {}, false
  end

  -- ===== Seite =====

  local COLS, PIC_W = 5, 368                             -- Breite der Vorschaubilder in Pixeln
  local SKY = G.ATMO.available()                         -- dann brauchen Tageszeit und Wetter eine Zeile, die Bilder sind kleiner
  local function tileRect(i)
    if SKY then return { x = 12 + (i - 1) % COLS * 124, y = 31 + (i - 1) // COLS * 69, w = 119, h = 65 } end
    return { x = 12 + (i - 1) % COLS * 124, y = 31 + (i - 1) // COLS * 79, w = 119, h = 74 }
  end

  --- Strecke i im Rechteck r; pic = Bild mit Breite picW oder nil, on = hell
  function PICKER.tile(i, r, pic, picW, on)
    local name = KIT.de(G.TRACKS[i].name)
    KIT.panel(r.x - 1, r.y - 1, r.w + 2, r.h + 2, 6, on and KIT.YELLOW or KIT.PANEL)
    KIT.panel(r.x + 4, r.y + 3, r.w - 8, r.h - 10, 4, KIT.PANEL)              -- bis das Bild geladen ist
    if pic then gfx.sprite_smooth(pic, r.x + 4, r.y + 1, false, (r.w - 8) / picW) end
    if not on then KIT.panel(r.x, r.y, r.w, r.h, 5, KIT.INK, 165) end
    KIT.panel(r.x, r.y + r.h - 16, r.w, 16, 5, on and KIT.YELLOW or KIT.CARD)
    local size = 8.5
    while size > 4.75 and KIT.titleWidth(name, size) > r.w - 8 do size = size - 0.25 end
    KIT.title(r.x + r.w / 2, r.y + r.h - 8 - size / 2, KIT.fit(name, size, r.w - 6), size, on and KIT.INK or KIT.SOFT, nil, 0.5)
  end

  local function drawTile(i, r)
    local on = has(i)
    PICKER.tile(i, r, pics[i], PIC_W, on)
    KIT.mark(r.x + r.w - 20, r.y + 4, 16, on)
  end

  --- Knoepfe der Seite: je Strecke ein Bild, dazu die beiden Sets
  function PICKER.items(y, h)
    loadPics()
    local out = {}
    for i in ipairs(G.TRACKS) do
      out[i] = { id = "track" .. i, r = tileRect(i), press = function() toggle(i) end, draw = function(r) drawTile(i, r) end }
    end
    out[#out + 1] = PARTY.PAGE.button("set3d", { x = 96, y = y, w = 90, h = h }, "3D-Strecken", function() useSet(SET_3D) end, PARTY.cfg.tracks == SET_3D and "on" or nil, 9)
    out[#out + 1] = PARTY.PAGE.button("setall", { x = 192, y = y, w = 62, h = h }, "Alle", function() useSet(SET_ALL) end, #PARTY.allowedTracks() == #G.TRACKS and "on" or nil, 9)
    if SKY then
      local W = G.WEATHER
      out[#out + 1] = PARTY.PAGE.button("wtime", { x = 12, y = y - 31, w = 303, h = 26 }, "Tageszeit draußen:  " .. W.timeLabel(), function() G.PICK.cycle(G.PICK.TIME, 1, {}) end, nil, 9)
      out[#out + 1] = PARTY.PAGE.button("wsky", { x = 322, y = y - 31, w = 303, h = 26 }, "Wetter draußen:  " .. W.skyLabel(), function() G.PICK.cycle(G.PICK.SKY, 1, {}) end, nil, 9)
    end
    return out
  end

  --- "8 von 13"
  function PICKER.summary() return #PARTY.allowedTracks() .. " von " .. #G.TRACKS end
end
