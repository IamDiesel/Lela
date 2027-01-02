-- Lola-Kart 3D · Tuning am Kart: Unterbodenlicht und Aufkleber, reine Optik ohne Fahrwerte
--
-- Jeder Fahrer merkt sich seine eigene Wahl (KV "tune1", "tune2", ...), alles ist von Anfang an frei. Im WLAN reist sie in
-- look mit (core/outfit.lua). Gezeichnet wird in render/kart3d_tuning.lua, die Bilder baut tools/build_kart_stickers.py.
--
--   TUNE.GLOW / STICKER   Namen; Aufkleber 1 bis 6 gibt es fuer alle, 7 und 8 sind die zwei eigenen der Figur (OWN)
--   TUNE.code(d)          Wahl des Fahrers als Zahl, 0 = nichts
--   TUNE.of(code, d)      Zahl -> { glow = Farbe, pick = Auswahl, set = Nummer des Aufklebersatzes }, 0 = ohne
--   TUNE.cycle(key, dir)  beim gewaehlten Fahrer weiterschalten, key = "glow" oder "sticker"
--   TUNE.fitAI(r)         Computergegner: wie zuletzt in der Garage, sonst sein Vorschlag
return function(G)
  local TUNE = { COUNT = 81 }
  G.TUNE = TUNE
  TUNE.GLOW = { "Katzenauge", "Laserpointer", "Thunfisch", "Baldrian", "Rosa Näschen", "Warme Milch", "Katzenminze", "Zoomies" }
  TUNE.STICKER = { "Team Schnurrbo", "Miau-Power", "7 Leben, 1 Tank", "Vorsicht, Katze", "Sponsoren", "War ich nicht" }
  -- Zwei eigene je Figur, Reihenfolge wie in data/drivers.lua und in tools/build_kart_stickers.py
  TUNE.OWN = {
    { "Kurze Beine", "Diva an Bord" }, { "Lange Beine", "Erst Nickerchen" }, { "Schlau abgekürzt", "Fuchsteufelswild" },
    { "Hoheit kommt", "Quak-Turbo" }, { "Kein Napf sicher", "1 Gehirnzelle" }, { "Baby am Steuer", "Windelturbo" },
    { "Freies Kart", "Saugstark" }, { "Gestatten", "Eiskalt serviert" }, { "Schleife sitzt", "Glitzer-Eis" },
    { "Steht im Buch", "Kapitel 1" }, { "Tooor!", "Level Up" }, { "Statistisch", "Messfehler" },
    { "Bis drei", "Horn voraus" }, { "Darf ich?", "Strömungsgünstig" },
  }
  -- Vorschlag fuer Computergegner, deren Fahrer nie umgebaut wurde: { Licht, Aufkleber }
  local AI_FIT = { { 5, 7 }, { 3, 8 }, { 4, 7 }, { 6, 7 }, { 2, 8 }, { 3, 8 }, { 1, 7 }, { 1, 8 }, { 5, 7 }, { 4, 8 }, { 7, 8 }, { 2, 8 }, { 8, 8 }, { 1, 7 } }
  local N = 9                                      -- ohne und acht Moeglichkeiten, bei beidem

  local own = {}                                   -- [Fahrer] = Code, nil = nie etwas gewaehlt

  function TUNE.load()
    for d = 1, #G.DRIVERS do
      local v = math.floor(game.load_kv("tune" .. d, 0))
      own[d] = v > 0 and v <= TUNE.COUNT and v - 1 or nil
    end
  end
  function TUNE.code(d) return own[d] or 0 end
  function TUNE.of(code, d)
    code = math.floor(code or 0) % TUNE.COUNT
    local pick = code // N
    return { glow = code % N, pick = pick, set = pick > 6 and 2 * (d or 1) + pick - 2 or pick }
  end
  function TUNE.cycle(key, dir)
    local d = G.selDriver
    local t = TUNE.of(TUNE.code(d), d)
    if key == "glow" then t.glow = (t.glow + dir) % N else t.pick = (t.pick + dir) % N end
    own[d] = t.glow + t.pick * N
    game.save_kv("tune" .. d, own[d] + 1)
  end
  function TUNE.reset()
    for d = 1, #G.DRIVERS do own[d] = nil game.save_kv("tune" .. d, 0) end
  end
  --- Name der Wahl t eines Fahrers d
  function TUNE.name(key, t, d)
    if key == "glow" then return TUNE.GLOW[t.glow] or "Ohne" end
    return t.pick > 6 and TUNE.OWN[d][t.pick - 6] or TUNE.STICKER[t.pick] or "Ohne"
  end
  function TUNE.fitAI(r)
    local fit = AI_FIT[r.drv] or AI_FIT[1]
    r.tune = TUNE.of(own[r.drv] or fit[1] + fit[2] * N, r.drv)
  end

  -- ===== Farben =====

  local COL = { { 20, 255, 225 }, { 255, 40, 50 }, { 30, 110, 255 }, { 170, 60, 255 }, { 255, 70, 190 }, { 255, 215, 160 }, { 90, 255, 60 } }
  local wheel = {}
  --- Farbe des Lichts als r, g, b. Zoomies laeuft durch den Regenbogen; hue = fester Farbton 0..1 statt der Uhr
  function TUNE.color(id, now, hue)
    if id ~= 8 then return COL[id] end
    local h = (hue or now * 0.25) % 1 * 6
    for i = 1, 3 do wheel[i] = math.floor(255 * G.clamp(math.abs((8 - 2 * i + h) % 6 - 3) - 1, 0, 1) + 0.5) end
    return wheel
  end

  --- Schein auf dem Boden der Vorschau, vor dem Kart zu zeichnen: cx = Mitte, by = Unterkante
  function TUNE.halo(t, cx, by, scale, now)
    if not t or t.glow == 0 then return end
    local c = TUNE.color(t.glow, now)
    local col = gfx.rgb(c[1], c[2], c[3])
    for i = 0, 11 do                                 -- viele duenne Lagen, damit keine Raender zu sehen sind
      local w, h = (142 - i * 9) * scale, (34 - i * 2.4) * scale
      G.KIT.panel(cx - w / 2, by - 6 * scale - h / 2, w, h, h / 2, col, 12 + i * 3)
    end
  end
end
