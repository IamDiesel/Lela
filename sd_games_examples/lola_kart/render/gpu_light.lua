-- Lola-Kart 3D · Licht, Schatten, Nebel und Leuchten, nur wenn die Grafikeinheit zeichnet (render/gpu.lua)
--
-- Hier steht, wie das Licht auf jeder Strecke und zu jeder Tageszeit aussieht. Gerechnet wird in LuaRenderer3DGpuLight.h.
-- Alles ist reine Anzeige: Fahren, Regeln und WLAN wissen nichts davon. Jeder Effekt hat seinen eigenen Schalter (ROWS).
-- Kennt die App das nicht (Tab5) oder zeichnet der Prozessor, sieht das Spiel aus wie ohne diese Datei.
return function(G)
  local L = { mode = {} }
  G.LIGHT = L
  local sin, cos, sqrt, min, max, abs = math.sin, math.cos, math.sqrt, math.min, math.max, math.abs

  -- Schluessel im Spielstand (KV), Name, Stufen, Hinweis, Vorgabe. auto = Stufe, mit der "Automatisch" beginnt:
  -- Nur dort wird gespart, wenn es stockt. Was fest gewaehlt ist, bleibt auch so.
  local AUTO = "Automatisch"
  local ROWS = {
    { "gfxbloom", "Leuchten", { [0] = "Aus", "Dezent", "Kräftig", AUTO }, "Lava und Turbo strahlen. Automatisch spart, wenn es stockt", 3, auto = 1 },
    { "gfxshad", "Schatten", { [0] = "Aus", "Einfach", "Weich", AUTO }, "Wandern mit der Sonne. Automatisch spart, wenn es stockt", 3, auto = 2 },
    { "gfxlight", "Lichter", { [0] = "Aus", "Wenige", "Viele" }, "Fackeln und Laternen huschen über die Karts", 2 },
    { "gfxfog", "Nebel und Strahlen", { [0] = "Aus", "Nebel", "Mit Strahlen", AUTO }, "Mit Sonnenstrahlen. Automatisch spart, wenn es stockt", 3, auto = 2 },
    { "gfxheat", "Hitzeflimmern", { [0] = "Aus", "An" }, "Über der Lava flimmert die Luft", 1 },
    { "gfxblur", "Bewegungsunschärfe", { [0] = "Aus", "An" }, "Beim Turbo verwischt der Rand des Bildes", 1 },
  }
  L.rows = ROWS
  local BY = {}
  for _, r in ipairs(ROWS) do BY[r[1]] = r; L.mode[r[1]] = r[5] end

  function L.available() return r3d and r3d.gl_light and true or false end
  function L.get(key) return L.mode[key] end

  -- Stockt das Bild laenger, faellt bei den Schaltern auf "Automatisch" weg, was am wenigsten fehlt. Laeuft es wieder
  -- fluessig, kommt es Schritt fuer Schritt zurueck. Jede Aenderung an den Schaltern versucht es wieder voll.
  local SAVE = { { "gfxfog", 1 }, { "gfxbloom", 0 }, { "gfxfog", 0 }, { "gfxshad", 1 } }      -- der Reihe nach: Schluessel, hoechste Stufe
  local KEY = { "gfxau", "gfxas" }                       -- KV: so viele Schritte sind gespart, ein Bild und geteiltes Bild
  local saved, view = { 0, 0 }, 1

  local function isAuto(key) return BY[key].auto and L.mode[key] == #BY[key][3] end
  --- Was gerade wirklich gezeichnet wird
  local function level(key)
    if not isAuto(key) then return L.mode[key] end
    local n = BY[key].auto
    for i = 1, saved[view] do if SAVE[i][1] == key then n = min(n, SAVE[i][2]) end end
    return n
  end

  --- Spart "Automatisch" gerade, steht dabei, was noch uebrig ist
  function L.label(key)
    local row, now = BY[key], level(key)
    if isAuto(key) and now < row.auto then return AUTO .. ": " .. row[3][now] end
    return row[3][L.mode[key]]
  end
  function L.cycle(key, dir)
    L.mode[key] = (L.mode[key] + (dir or 1)) % (#BY[key][3] + 1)
    game.save_kv(key, L.mode[key])
    for i, k in ipairs(KEY) do saved[i] = 0; game.save_kv(k, 0) end
  end

  local SLOW_FPS, SLOW_TIME = 54, 2.0                    -- so lange unter 54 Bildern je Sekunde, dann ein Schritt weniger
  local FAST_FPS, CALM_FAST_FPS, FAST_TIME = 57, 29, 6.0 -- so lange darueber, dann ein Schritt mehr
  local PROBE_TIME = 20                                  -- stockt es so bald nach einem Schritt mehr, war er zu viel
  local slowT, fastT, avgDt = 0, 0, 1 / 60
  local wait, sinceUp = FAST_TIME, PROBE_TIME            -- Wartezeit bis zum naechsten Schritt mehr, Zeit seit dem letzten
  local lastRace = 0

  local function setSaved(n)
    slowT, fastT, avgDt, saved[view] = 0, 0, 1 / 60, n
    game.save_kv(KEY[view], n)
  end

  -- Nach einer ruhigen Strecke (Prozessor, Raum, Minispiel) laesst das Handy die Grafikeinheit oft zu langsam laufen: zu 80 %
  -- beschaeftigt, das reicht ihm nicht zum Hochschalten. Weniger Effekte machen das sogar schlimmer. Darum zuerst kurz anschieben
  -- (r3d.gpu_kick: Arbeit, die man nicht sieht), dabei alles wieder voll zeigen und danach ein klein wenig davon behalten: Ohne
  -- diesen Rest faellt der Takt nach einer Sekunde zurueck (S21, Strand: 45 statt 60 Bilder). Hilft das nicht, wird gespart wie sonst.
  local PUSH_AFTER, PUSH_TIME, PUSH_PASSES = 0.5, 0.5, 24
  local PUSH_AGAIN = 2.0                                 -- Geduld danach: Jeder Schub kostet selbst Bilder
  local PUSH_HOLD, PUSH_TRIES = 3, 3                     -- so viele Durchgaenge je Bild bleiben (mehr passt warm nicht hinein), so viele Versuche
  local PUSH_WAIT, PUSH_CHECK = 10, 8                   -- so lange bis zum naechsten Anlauf (verdoppelt sich); so lange fluessig = gelungen
  local push, hold, tries, pushWait, sincePush, before = 0, 0, 0, PUSH_WAIT, 99, 0
  --- Von vorn: nach dem Umschalten auf die Grafikeinheit
  function L.fresh()
    slowT, fastT, avgDt, push, hold, tries, pushWait, sincePush = 0, 0, 1 / 60, 0, 0, 0, PUSH_WAIT, 99
    for i, k in ipairs(KEY) do if saved[i] > 0 then saved[i] = 0; game.save_kv(k, 0) end end
  end

  --- Je Bild im Rennen, vor den anderen Sparstufen. true, solange das Bild stockt und hier noch etwas zu sparen ist.
  function L.watchSpeed(dt)
    if not (G.GPU.on and G.use3d and (G.detail3d or 2) >= 2) then return false end
    local now, race = G.isSplit(G.splitViews()) and 2 or 1, G.raceTime or 0
    if now ~= view or race < lastRace then               -- anderes Bild oder neues Rennen: unbefangen neu probieren
      view, slowT, fastT, avgDt, wait, sinceUp = now, 0, 0, 1 / 60, FAST_TIME, PROBE_TIME
      push, hold, tries, pushWait, sincePush = 0, 0, 0, PUSH_WAIT, 99
    end
    lastRace, sinceUp, sincePush = race, sinceUp + dt, sincePush + dt
    if push > 0 then
      push, slowT, fastT, avgDt = push - dt, 0, 0, 1 / 60
      r3d.gpu_kick(PUSH_PASSES)
      return true
    end
    if hold > 0 then r3d.gpu_kick(hold) end
    avgDt = avgDt + (min(dt, 0.1) - avgDt) * 0.05
    slowT = avgDt > G.slowDt(SLOW_FPS) and slowT + dt or 0
    fastT = avgDt < 1 / (G.isCalm() and CALM_FAST_FPS or FAST_FPS) and fastT + dt or 0

    if tries > 0 and sincePush > PUSH_CHECK then tries = 0 end             -- gelungen, hold bleibt bis zum naechsten Rennen
    if r3d.gpu_kick and slowT > (hold > 0 and PUSH_AGAIN or PUSH_AFTER) and (tries > 0 or sincePush > pushWait) then
      if tries == 0 then before, pushWait = saved[view], pushWait * 2 end
      if tries < PUSH_TRIES then
        tries, hold, push, sincePush = tries + 1, PUSH_HOLD, PUSH_TIME, 0
        if saved[view] > 0 then setSaved(0) end
      else                                                                 -- umsonst: zurueck auf die alte Sparstufe
        tries, hold = 0, 0
        setSaved(before)
      end
      return true
    end

    if fastT > wait and saved[view] > 0 then
      local n = saved[view]
      while n > 1 and not isAuto(SAVE[n][1]) do n = n - 1 end      -- fest Gewaehltes zaehlt nicht als Schritt
      setSaved(n - 1)
      sinceUp = 0
      return false
    end

    local nxt = saved[view] + 1
    while SAVE[nxt] and (not isAuto(SAVE[nxt][1]) or level(SAVE[nxt][1]) <= SAVE[nxt][2]) do nxt = nxt + 1 end      -- fest gewaehlt oder schon weg
    if not SAVE[nxt] then return false end
    if slowT > SLOW_TIME then
      if sinceUp < PROBE_TIME then wait = wait * 2 end             -- damit es nicht staendig hin und her springt
      setSaved(nxt)
    end
    return slowT > 0
  end

  --- So viele Lampen an der Strecke beleuchten hoechstens den Boden (render/night_lights.lua), nil = wie ohne Grafikeinheit
  function L.pools() end

  if not L.available() then return end

  if G.SET then
    for _, r in ipairs(ROWS) do
      local key = r[1]
      G.SET.add(key == "gfxblur" and "move" or "light", { id = key, label = r[2], hint = r[4], needs = G.SET.NEEDS_GPU,
        value = function() return L.label(key) end, press = function(dir) L.cycle(key, dir) end })
    end
  end

  local clamp = G.clamp
  local function mix(a, b, f) return a + (b - a) * f end
  local function active() return G.GPU.on and G.use3d and (G.detail3d or 2) >= 2 end

  -- ===== Strecken =====
  -- shade  Staerke der Schatten bei klarem Licht
  -- roof   Innenraum: Was hoeher ueber der Kamera liegt (Decke), wirft keinen Schatten; das Licht kommt von sun der Strecke
  -- mist   Bodennebel: Farbe, Dichte, so schnell nimmt er nach oben ab, hoechste Deckung
  -- shaft  Staerke der Sonnenstrahlen
  local TRACKS = {
    [5]  = { shade = 0.55, roof = 14 },
    [6]  = { shade = 0.85, mist = { { 0.80, 0.86, 0.90 }, 0.0045, 0.16, 0.45 }, shaft = 0.45 },
    [7]  = { shade = 0.50, roof = 14 },
    [8]  = { shade = 0.70, mist = { { 0.70, 0.78, 0.92 }, 0.0060, 0.14, 0.50 }, shaft = 0.35 },
    [9]  = { shade = 0.85, mist = { { 0.84, 0.88, 0.90 }, 0.0030, 0.18, 0.40 }, shaft = 0.40 },
    [10] = { shade = 0.50, mist = { { 0.62, 0.52, 0.86 }, 0.0090, 0.20, 0.50 } },
    [11] = { shade = 0.50, roof = 14 },
    [12] = { shade = 0.85, mist = { { 0.88, 0.90, 0.86 }, 0.0025, 0.16, 0.35 }, shaft = 0.32, clear = true },
    [13] = { shade = 0.85, mist = { { 0.74, 0.78, 0.86 }, 0.0060, 0.15, 0.50 }, shaft = 0.55 },
    [14] = { shade = 0.60, mist = { { 0.68, 0.79, 0.70 }, 0.0060, 0.13, 0.55 }, shaft = 0.90 },
    [15] = { shade = 0.80, mist = { { 0.84, 0.92, 0.96 }, 0.0020, 0.18, 0.35 }, shaft = 0.35 },
    [16] = { shade = 0.70, mist = { { 0.60, 0.50, 0.80 }, 0.0026, 0.18, 0.40 }, shaft = 0.30 },
  }
  local PLAIN = { shade = 0.6 }

  -- ===== Was die Strecke ohnehin meldet, mithoeren =====

  local sky                                              -- letzter Himmel aus render/atmosphere.lua, nil = keiner
  local atmo, lamp, clear, liquid, genTex, loadTex = r3d.atmo, r3d.lamp, r3d.clear, r3d.set_tex_liquid, r3d.gen_tex, r3d.load_tex
  local LAVA, EMBER, CHEVRON = 2, 1.0, 0.35
  if atmo then function r3d.atmo(p) sky = p; return atmo(p) end end
  function r3d.clear(...) r3d.gl_glow_tex(); return clear(...) end
  if liquid then function r3d.set_tex_liquid(slot, kind, ...) r3d.gl_glow_tex(slot, kind == LAVA and EMBER or 0); return liquid(slot, kind, ...) end end
  function r3d.gen_tex(slot, preset, ...) r3d.gl_glow_tex(slot, preset == "turbo_chevron" and CHEVRON or 0); return genTex(slot, preset, ...) end
  function r3d.load_tex(slot, ...) r3d.gl_glow_tex(slot, 0); return loadTex(slot, ...) end

  -- Lampen der Karts und der Strecke. Farben wie LAMP_COL in LuaRenderer3DAtmo.h
  local COL = { { 1.00, 0.93, 0.74 }, { 1.05, 0.16, 0.10 }, { 1.05, 0.72, 0.36 }, { 0.35, 0.85, 1.10 }, { 0.16, 1.05, 0.92 },
                { 0.24, 0.50, 1.25 }, { 0.78, 0.30, 1.25 }, { 1.20, 0.34, 0.80 }, { 0.52, 1.10, 0.32 }, { 1.25, 0.60, 0.20 } }
  if lamp then
    function r3d.lamp(kind, x, y, z, dx, dy, dz, range, spread, power)
      if not active() then return lamp(kind, x, y, z, dx, dy, dz, range, spread, power) end
      local c, p = COL[kind], (power or 1) * (sky and sky.lamps or 1)
      if c and p > 0.02 then r3d.gl_lamp(x, y, z, range, c[1] * p, c[2] * p, c[3] * p, dx, dy, dz, spread) end
    end
  end

  function L.pools()
    if not active() or L.mode.gfxlight == 0 then return nil end
    return L.mode.gfxlight == 2 and 24 or 12
  end

  function L.init()
    for _, r in ipairs(ROWS) do L.mode[r[1]] = clamp(game.load_kv(r[1], r[5]), 0, #r[3]) end
    for i, k in ipairs(KEY) do saved[i] = clamp(game.load_kv(k, 0), 0, #SAVE) end
  end

  -- ===== Je Kamerabild =====

  local OFF = { bloom = 0, shadow = 0, lights = 0, fog = 0, heat = 0, blur = 0, shade = 0, fogDense = 0, shaft = 0, glow = 0, turbo = 0 }
  local P = { sun = {}, shadeCol = {}, fogCol = {}, fogSun = {}, shaftCol = {} }

  local function set(t, r, g, b) t[1], t[2], t[3] = r, g, b end

  -- Richtung zum Licht, Helligkeit des Tages 0..1, wie klar der Himmel ist 0..1
  local function sunNow(meta, T)
    local s = meta.sun or { 0.45, 0.80, -0.40 }
    if T.roof or not sky or not sky.discAz or (sky.lamps or 0) < 0 then
      local n = sqrt(s[1] * s[1] + s[2] * s[2] + s[3] * s[3])
      set(P.sun, s[1] / n, s[2] / n, s[3] / n)
      return 1, 1
    end
    -- Die Scheibe steht am Himmel viel tiefer, als es der Uhrzeit entspricht. Die Schatten fallen in ihre Gegenrichtung,
    -- aber so lang, wie man es um diese Zeit erwartet.
    local el = clamp(sky.discEl * 3.3, 0.30, 0.95)
    set(P.sun, sin(sky.discAz) * cos(el), sin(el), cos(sky.discAz) * cos(el))
    local l = sky.light
    return clamp((l[1] + l[2] + l[3]) / 3, 0, 1), 1 - clamp(((sky.cloud or 0) - 0.55) / 0.4, 0, 1)
  end

  local function turboLamps(now)
    for _, r in ipairs(G.racers) do
      if (r.boostTimer or 0) > 0 and r.z then
        local x, y, z, tx, _, tz = G.evalTrack3D(r.z, r.x, r.route)
        local dx, dz = x - G.cam3dX, z - G.cam3dZ
        if dx * dx + dz * dz < 80 * 80 then
          local p = min(1, r.boostTimer * 3) * (0.85 + 0.15 * sin(now * 31 + r.z))
          r3d.gl_lamp(x - tx * 2.4, y + 0.9, z - tz * 2.4, 9, 1.25 * p, 0.62 * p, 0.22 * p)
        end
      end
      if (r.starTimer or 0) > 0 and r.z then                     -- Stern: goldenes Licht auf der Strasse rund ums Kart
        local x, y, z = G.evalTrack3D(r.z, r.x, r.route)
        local dx, dz = x - G.cam3dX, z - G.cam3dZ
        if dx * dx + dz * dz < 80 * 80 then
          local p = min(1, r.starTimer * 3) * (0.9 + 0.1 * sin(now * 12))
          r3d.gl_lamp(x, y + 1.6, z, 10, 1.20 * p, 0.92 * p, 0.25 * p)
        end
      end
    end
  end

  local function before(now, cs, pl, split)
    local M, T, meta = L.mode, TRACKS[G.trackIdx] or PLAIN, G.TRACKS[G.trackIdx] or {}
    local day, free = sunNow(meta, T)
    local night = 1 - clamp((day - 0.45) / 0.4, 0, 1)
    P.bloom, P.shadow, P.lights, P.fog, P.heat, P.blur = level("gfxbloom"), level("gfxshad"), M.gfxlight, level("gfxfog"), M.gfxheat, M.gfxblur
    P.top = T.roof or 1000
    -- Unter Dach (Burg, Tunnel, Hoehle): kein Nebel, und die Decke nimmt nicht das ganze Licht
    local seg = pl and G.ROUTES.segFor(pl)
    local inside = not T.roof and seg and (seg.inside or (seg.tunnel or 0) > 0) and 1 or 0
    cs.lightIn = cs.lightIn and cs.lightIn + clamp(inside - cs.lightIn, -0.05, 0.05) or inside
    local open = 1 - cs.lightIn

    -- Schatten: tags blau, abends violett, nachts nur ein Hauch vom Mond
    P.shade = T.shade * mix(0.25, 1, free) * mix(1, 0.55, night) * mix(0.30, 1, open)
    local low = T.roof and 0 or 1 - clamp((P.sun[2] - 0.30) / 0.35, 0, 1)
    set(P.shadeCol, mix(0.48, 0.46, low), mix(0.53, 0.46, low), mix(0.70, 0.66, low))

    -- clear: Am hellen Tag bleibt die Luft klar. Ueber dem offenen Meer blickt man sonst nur in hellen Dunst.
    local haze = T.clear and mix(mix(0.1, 1, low), 1, night) or 1

    -- Bodennebel auf der Hoehe des Fahrers, sanft nachgefuehrt
    local m = T.mist
    P.fogDense = 0
    if m then
      local _, y = G.evalTrack3D(pl.z, pl.x, pl.route)
      cs.mistY = cs.mistY and abs(cs.mistY - y) < 30 and cs.mistY + (y - cs.mistY) * 0.03 or y
      local hour = sky and G.WEATHER.on and G.WEATHER.state().hour or 12
      local early, rain = clamp((9.5 - hour) / 2.5, 0, 1), sky and sky.drops or 0
      local lr, lg, lb = 1, 1, 1
      if sky and sky.light then lr, lg, lb = sky.light[1], sky.light[2], sky.light[3] end
      P.fogDense = m[2] * (0.6 * haze + 0.9 * early + 0.9 * night + 0.9 * rain) * open
      P.fogBase, P.fogFall, P.fogMax = cs.mistY, m[3], m[4] * 0.8
      set(P.fogCol, m[1][1] * lr, m[1][2] * lg, m[1][3] * lb)
      local g = sky and sky.glow or { 1, 0.95, 0.82 }
      set(P.fogSun, mix(P.fogCol[1], g[1], 0.6 * free), mix(P.fogCol[2], g[2], 0.6 * free), mix(P.fogCol[3], g[3], 0.6 * free))
    end
    P.shaft = (T.shaft or 0) * free * mix(1, 0.35, night) * mix(0.75, 1.25, low) * haze
    local d = sky and sky.discCol or { 1, 0.94, 0.78 }
    set(P.shaftCol, d[1], d[2] * mix(1, 0.92, low), d[3] * 0.85)

    P.glow = (P.bloom == 2 and 0.80 or 0.45) * mix(0.8, 1.15, night) * mix(0.5, 1, haze)
    P.glowFrom = mix(0.86, 0.66, night)

    local want = pl and (pl.boostTimer or 0) > 0 and G.state == "race" and 1 or 0
    cs.turboBlur = (cs.turboBlur or 0) + (want - (cs.turboBlur or 0)) * (want > 0 and 0.18 or 0.10)
    P.turbo, P.kartZ = cs.turboBlur * (split and 0.8 or 1), cs.camBack3d or 9.8
    r3d.gl_light(P)
    if M.gfxlight > 0 then
      turboLamps(now)
      G.K3TUNE.lamps(now)
    end
  end

  local first, last = G.ATMO.before, G.ATMO.after
  function G.ATMO.before(now, cs, pl, split)
    first(now, cs, pl, split)
    if active() then before(now, cs, pl, split) end
  end
  --- Die Welt ist gezeichnet: fuer Menues und andere Szenen wieder alles aus. Nachbearbeitet wird von selbst vor der ersten Anzeige.
  function G.ATMO.after()
    last()
    if active() then r3d.gl_light(OFF) end
  end
end
