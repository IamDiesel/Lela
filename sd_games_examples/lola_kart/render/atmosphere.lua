-- Lola-Kart 3D · Himmel, Licht und Wetter malen (nur Android und Linux)
--
-- core/weather.lua sagt, wie spaet es ist und ob es regnet. Hier werden daraus Farben (data/skies.lua), Lampen und Lichthoefe
-- fuer die Engine (r3d.atmo, r3d.lamp, r3d.flare). Schalter "Wetter" in den Grafikoptionen (KV "wfx"):
--   Aus       alles wie frueher: gemaltes Panorama, helles Licht, Pfuetzen immer voll
--   Einfach   Himmel, Tageslicht, wenige Tropfen, Licht nur am eigenen Kart, keine Wolkenschatten
--   Voll      dazu Wolkenschatten, Licht an allen Karts und Laternen, dichter Regen, Ringe im nassen Boden
-- Automatisch beginnt mit Voll und geht auf Einfach zurueck, wenn das Bild anhaltend stockt (ATMO.watchSpeed).
--
-- Kennt die App das nicht (Tab5), bleiben nur leere Aufrufe.
return function(G)
  local A = { mode = 0, auto = { 2, 2 } }             -- auto: selbst gefundene Stufe fuer ein Bild und fuer das geteilte
  G.ATMO = A
  A.NAMES = { [0] = "Automatisch", "Aus", "Einfach", "Voll" }

  function A.available() return r3d ~= nil and r3d.atmo ~= nil and r3d.sky_dome ~= nil and r3d.set_sky_pano ~= nil end
  if not A.available() then
    local function no() return false end
    A.init, A.cycle, A.watchSpeed, A.offered, A.before, A.after, A.newRace, A.setHall = no, no, no, no, no, no, no, no
    function A.level() return 0 end
    function A.fill() return 1 end
    return
  end

  local KEYS, SKYLINE = game.load_module("data/skies.lua"), game.load_module("data/skylines.lua")
  local sin, cos, atan, sqrt, floor = math.sin, math.cos, math.atan, math.sqrt, math.floor
  local min, max, pi, clamp = math.min, math.max, math.pi, G.clamp
  local HEAD, TAIL, TURBO = 1, 2, 4          -- Lampenarten der Engine
  local PANO = { [6] = "6", [8] = "8", [9] = "6", [12] = "12", [13] = "6", [14] = "14", [15] = "6", [16] = "16" }

  local KEY = { "wfxau", "wfxas" }
  local view = 1                                      -- 1 ein Bild, 2 geteiltes Bild

  -- ===== Schalter =====

  function A.offered() return (G.detail3d or 2) >= 2 end
  local function setting()
    if not (G.use3d and A.offered()) then return 0 end
    if A.mode > 0 then return A.mode - 1 end
    return A.auto[view]
  end
  --- Himmel und Wetter dieser Strecke: 0 aus, 1 einfach, 2 voll
  function A.level() return G.WEATHER.on and setting() or 0 end

  -- Halle, in der das Licht ausgehen kann (Supermarkt): Dann fahren die Karts mit Scheinwerfern
  local hall = nil
  A.hallDark = false                                  -- ist es dort gerade dunkel gerechnet?
  --- Beim Streckenbau, nach A.newRace(). fn(now) liefert Dunkelheit 0..1 und Staerke der Scheinwerfer 0..1.
  function A.setHall(fn) hall = fn end

  local setPano, pano = r3d.set_sky_pano, nil          -- zuletzt gewuenschtes Panorama
  local domeOn = false
  local function applySky()
    if pano then setPano(table.unpack(pano, 1, pano.n)) end
    domeOn = false
    if A.level() > 0 and pano and pano[1] and PANO[G.trackIdx] then
      r3d.sky_dome(pano[1], SKYLINE[PANO[G.trackIdx]])
      domeOn = true
    else r3d.atmo(nil) end
  end
  function r3d.set_sky_pano(...)
    if domeOn and pano and G.S12 and G.S12.evening then return end       -- Der Abend am Strand kommt hier ueber die Uhrzeit
    pano = table.pack(...)
    applySky()
  end

  function A.init()
    A.mode = clamp(game.load_kv("wfx", 0), 0, 3)
    for i, key in ipairs(KEY) do A.auto[i] = clamp(game.load_kv(key, 2), 1, 2) end
  end

  function A.cycle(dir)
    A.mode = (A.mode + (dir or 1)) % 4
    if A.mode == 0 then for i, key in ipairs(KEY) do A.auto[i] = 2; game.save_kv(key, 2) end end
    game.save_kv("wfx", A.mode)
  end

  local SLOW_FPS, SLOW_TIME = 52, 2.0               -- wie bei den Effekten (render/surfaces.lua)
  local slowT, avgDt = 0, 1 / 60

  --- Je Bild im Rennen, nachdem die Effekte nichts mehr zu sparen haben. true, solange hier noch etwas geht.
  function A.watchSpeed(dt)
    local now = G.isSplit(G.splitViews()) and 2 or 1
    if now ~= view then view, slowT, avgDt = now, 0, 1 / 60 end
    if A.mode ~= 0 or (A.hallDark and setting() or A.level()) <= 1 then return false end
    avgDt = avgDt + (min(dt, 0.1) - avgDt) * 0.05
    slowT = (avgDt > G.slowDt(SLOW_FPS)) and slowT + dt or 0
    if slowT > SLOW_TIME then
      slowT, avgDt = 0, 1 / 60
      A.auto[view] = 1
      game.save_kv(KEY[view], 1)
    end
    return slowT > 0
  end

  -- ===== Farben =====

  local C = { zenith = {}, horizon = {}, glow = {}, light = {}, land = {}, haze = {}, cloudLit = {}, cloudDark = {}, discCol = {} }
  local FROM = { zenith = "zenith", horizon = "horizon", glow = "glow", light = "light", land = "land", haze = "haze", cloudLit = "lit", cloudDark = "dark", discCol = "disc" }
  local P = { zenith = C.zenith, horizon = C.horizon, glow = C.glow, light = {}, land = C.land, haze = C.haze, cloudLit = C.cloudLit, cloudDark = C.cloudDark, discCol = C.discCol }
  local lampsOn = 0
  local fill = 0

  local function mix(a, b, f) return a + (b - a) * f end
  local function toward(c, r, g, b, f) c[1], c[2], c[3] = mix(c[1], r, f), mix(c[2], g, f), mix(c[3], b, f) end

  -- Strecke 8 ist schon als blaue Winternacht gemalt: Nachts nur etwas dunkler, damit die Lichter wirken, am Tag hell und warm
  local PAINTED_NIGHT = { [8] = { night = { 0.66, 0.70, 0.84 }, day = { 1.28, 1.18, 1.03 } } }

  --- Stand der Sonne am Start: Sie geht am Ende der Zielgeraden unter
  local function startYaw()
    local s = G.segs and G.segs[4]
    return s and atan(s.tx, s.tz) or 0
  end

  --- Hoehe der Sonne ueber dem Horizont. Mittags steht sie so tief, dass man sie bei der Fahrt noch im Bild hat.
  local SUN_TOP = 0.255
  local function dayHeight(h)
    local s = sin(clamp((h - 6) / 13.4, -0.2, 1.2) * pi)
    return s > 0 and SUN_TOP * s ^ 0.7 or 0.8 * s
  end

  --- Alles, was fuer alle Kameras gleich ist. Rechnet zehnmal je Sekunde neu.
  local lastAt, lastSky, lastLevel = -1, nil, 0
  local function refresh(now, level)
    if now - lastAt < 0.1 and now >= lastAt and lastSky == G.WEATHER.code and level == lastLevel then return end
    lastAt, lastSky, lastLevel = now, G.WEATHER.code, level
    local S = G.WEATHER.state()
    local h, a, b = S.hour, KEYS[1], KEYS[#KEYS]
    for i = 1, #KEYS - 1 do if h >= KEYS[i].h and h < KEYS[i + 1].h then a, b = KEYS[i], KEYS[i + 1] end end
    if h >= KEYS[#KEYS].h then a = b elseif h < KEYS[1].h then b = a end
    local f = (a == b) and 0 or (h - a.h) / (b.h - a.h)
    for name, src in pairs(FROM) do local c, x, y = C[name], a[src], b[src]; for k = 1, 3 do c[k] = mix(x[k], y[k], f) end end
    P.stars, P.discHalo, P.hazeMax = mix(a.stars, b.stars, f), mix(a.halo, b.halo, f), mix(a.dense, b.dense, f)

    -- Bewoelkung nimmt Farbe und Licht
    local day = clamp((C.light[1] + C.light[2] + C.light[3]) / 3, 0, 1)
    local gray = clamp((S.cloud - 0.55) / 0.4, 0, 1)
    local g = 0.58 * day + 0.05
    toward(C.zenith, g * 0.72, g * 0.82, g * 0.98, gray * 0.85)
    toward(C.horizon, g * 1.02, g * 1.10, g * 1.18, gray * 0.80)
    toward(C.glow, g * 1.10, g * 1.12, g * 1.14, gray * 0.85)
    toward(C.haze, g * 0.98, g * 1.06, g * 1.14, gray * 0.80)
    toward(C.cloudLit, g * 1.22, g * 1.28, g * 1.36, gray * 0.80)
    toward(C.cloudDark, g * 0.62, g * 0.68, g * 0.80, gray * 0.80)
    toward(C.light, day * 0.76, day * 0.81, day * 0.90, gray)
    toward(C.land, day * 0.72, day * 0.78, day * 0.84, gray)
    P.stars, P.discHalo = P.stars * (1 - gray), P.discHalo * (1 - 0.8 * gray)
    P.hazeMax = mix(P.hazeMax, 0.62, gray * max(0.35, S.rain))
    P.hazeStart, P.hazeLen = mix(34, 16, S.rain), mix(230, 95, max(S.rain, gray * 0.4))

    -- Sonnenfinsternis: dunkelblau oben, rundum ein schmaler Streifen Abendrot
    local d = S.dark
    P.cover, P.corona = S.eclipse or 9, d ^ 6
    if d > 0 then
      toward(C.zenith, 0.03, 0.05, 0.16, d)
      toward(C.horizon, 0.62, 0.36, 0.30, d * 0.9)
      toward(C.glow, 0.40, 0.34, 0.52, d)
      toward(C.light, 0.34, 0.37, 0.56, d)
      toward(C.land, 0.24, 0.25, 0.40, d)
      toward(C.haze, 0.26, 0.22, 0.34, d)
      toward(C.cloudLit, 0.34, 0.30, 0.44, d)
      toward(C.cloudDark, 0.12, 0.12, 0.24, d)
      P.stars, P.discHalo = max(P.stars, d ^ 3 * 0.8), P.discHalo * (1 - 0.55 * d)
    end

    local boost = PAINTED_NIGHT[G.trackIdx]
    local lum = (C.light[1] + C.light[2] + C.light[3]) / 3
    if boost then
      local f = clamp((lum - 0.42) / 0.55, 0, 1)
      for k = 1, 3 do
        local tone = C.light[k] / max(0.01, lum)                              -- Farbstich der Uhrzeit bleibt
        C.light[k] = mix(boost.night[k], boost.day[k] * mix(1, tone, 0.7), f)
        C.land[k] = C.light[k]
      end
    end

    -- Sonne von 5 bis 20 Uhr, danach der Mond
    local night = h > 20.2
    P.discAz = startYaw() + (night and 0.35 or h < 12 and -0.42 + (h - 7) * 0.10 or max(-0.22, 0.16 + (h - 18) * 0.10))
    P.discEl = night and 0.36 or dayHeight(h)
    if G.WEATHER.kind == 4 then P.discEl, P.discAz = P.discEl, startYaw() + 0.12 end     -- tief genug, dass man sie im Bild hat
    -- Kurz vor und nach der voelligen Finsternis blitzt der letzte Sonnenrand auf (Diamantring)
    local ring = S.eclipse and max(0, 1 - math.abs(math.abs(S.eclipse) - 0.20) / 0.14) or 0
    P.flare = night and 0 or clamp(P.discHalo * 1.5, 0, 1) * (1 - gray) * max((1 - d) ^ 0.7, ring)
    P.discSize = night and 0.036 or 0.048
    P.cloud = clamp(S.cloud, 0, 0.97)
    local t = G.raceTime or 0
    P.driftX, P.driftZ = G.WEATHER.seed * 0.137 + t * 0.0022, G.WEATHER.seed * 0.071 + t * 0.0009
    P.shadow = (level >= 2) and clamp((lum - 0.55) * 2.2, 0, 1) * (1 - gray) * (1 - d) * 0.9 or 0
    P.rainbow = S.bow * clamp((day - 0.6) * 4, 0, 1)
    P.level = level
    lampsOn = clamp((0.86 - lum) / 0.30, 0, 1)
    P.wetness, P.drops = S.wet, S.rain
    fill = S.fill
  end

  --- Fuellstand der Schlagloecher 0..1. Ohne Wetter sind es Pfuetzen wie frueher.
  function A.fill() return A.level() > 0 and fill or 1 end

  -- ===== Wasser in den Schlagloechern =====

  local pools, meshes = {}, {}                        -- Loecher dieser Strecke; fertige Wasserflaechen aller Strecken

  --- Vor dem Streckenbau
  function A.newRace() pools, lastAt = {}, -1; hall, A.hallDark = nil, false; G.NIGHT.newRace() end

  --- Meldet ein Schlagloch an (SHAPES.puddle). (x, y, z) = Mitte, build(mesh) = Wasserflaeche rund um die Mitte
  function A.addPool(seg, tex, x, y, z, dist, build)
    local key = G.trackIdx .. ":" .. floor(x) .. ":" .. floor(z)
    if not meshes[key] then
      local m = G.M3.newMesh()
      build(m)
      meshes[key] = r3d.mesh_def(m.v, m.f)
    end
    if (meshes[key] or 0) > 0 then
      r3d.mesh_tex(meshes[key], tex)
      pools[#pools + 1] = { id = meshes[key], x = x, y = y, z = z, d2 = dist * dist }
    end
  end

  -- Das Wasser steigt von der Mitte aus: Die Flaeche waechst, je voller das Loch ist
  local function pushPools(cs, level)
    local f = (level > 0) and fill or 1
    if f < 0.04 then return end
    local size = 0.25 + 0.75 * sqrt(f)
    for _, p in ipairs(pools) do
      local dx, dz = p.x - cs.cam3dX, p.z - cs.cam3dZ
      if dx * dx + dz * dz < p.d2 then r3d.mesh(p.id, p.x, p.y - 0.05 * (1 - f), p.z, 0, size) end
    end
  end

  -- ===== Lampen =====

  local white, red
  local function lampColors()
    white, red = gfx.rgb(255, 244, 214), gfx.rgb(255, 58, 40)
  end

  local headMul = 1                                     -- in hellen Hoehlen leuchten die Scheinwerfer schwaecher (Strecke 14)
  local CURVE_LIGHT = 0.14                              -- Bogenmass bei vollem Einschlag
  local function kartLights(now, cs, pl, level, split)
    local cx, cy, cz = cs.cam3dX, cs.cam3dY, cs.cam3dZ
    for _, r in ipairs(G.racers) do
      local x, y, z, tx, ty, tz, _, _, si = G.evalTrack3D(r.z, r.x, r.route)
      local dx, dz = x - cx, z - cz
      local d2 = dx * dx + dz * dz
      if d2 < 150 * 150 and (level >= 2 or r == pl) then
        -- Das Licht kommt aus der Nase des Karts, so wie es im Bild steht, und schaut noch ein Stueck weiter in die Kurve
        local n = sqrt(tx * tx + tz * tz)
        local yaw, steer = G.ANIM.heading(r, atan(dx, dz), (r ~= pl or not split and G.state == "intro") and atan(tx, tz) or nil, now)
        local fx, fz = sin(yaw), cos(yaw)
        local lx, lz = sin(yaw + steer * CURVE_LIGHT), cos(yaw + steer * CURVE_LIGHT)
        y = y + G.VERGE.lift(G.ROUTES.segFor(r, si), r.x, y, x, z, r.low) + 0.4
        local alt, hop, sail = G.PHYS.airOf(r)
        if r.isPlayer then alt, hop = G.airAlt, G.hopZ end
        y = y + alt + hop * 0.012
        r3d.lamp(HEAD, x + fx * 1.3, y + 0.8, z + fz * 1.3, lx, ty / n * (lx * tx + lz * tz) / n - 0.09, lz, 40, 0.13, (r == pl and 0.95 or 0.75) * headMul)
        local behind = -(dx * fx + dz * fz) < 0                          -- sieht die Kamera das Heck?
        local boost = (r.boostTimer or 0) > 0
        if behind then
          if level >= 2 then r3d.lamp(boost and TURBO or TAIL, x - fx * 2.7, y + 0.3, z - fz * 2.7, 0, 0, 0, boost and 7 or 4.2, 0, boost and 0.7 or 0.35) end
          -- Gemalte Karts stehen als Bild ueber der Kartmitte, dort sitzen die Lampen hoeher und nur bei Blick von hinten
          local mesh = r.mesh3d and G.K3D.shown(r)
          local tail = mesh and G.K3LOOK.on() and r.mesh3d.tails                -- Karts mit Materialien haben richtige Ruecklichter
          local back, up = mesh and 1.45 or 0, mesh and 0.78 or 0.95
          if tail then
            local s = 0.26 + 0.10 * G.K3LOOK.stateOf(r).brake
            for i = 1, 4, 3 do r3d.flare(tail[i], tail[i + 1], tail[i + 2], s, red, 0.85 * lampsOn, true) end
          elseif not sail and (mesh or dx * fx + dz * fz > 0.93 * sqrt(d2) and (r.spinTimer or 0) <= 0) then      -- am Schirm pendelt das Kart, dort bleiben sie weg
            for side = -1, 1, 2 do r3d.flare(x - fx * back + fz * 0.62 * side, y + up, z - fz * back - fx * 0.62 * side, 0.42, red, 0.85 * lampsOn, true) end
          end
        else
          for side = -1, 1, 2 do r3d.flare(x + fx * 1.5 + fz * 0.55 * side, y + 0.75, z + fz * 1.5 - fx * 0.55 * side, 1.1, white, 0.95 * lampsOn, true) end
        end
      end
    end
  end

  -- ===== Je Kamerabild =====

  local inCave = false
  local viewGroup = r3d.view_group
  if viewGroup then function r3d.view_group(v) inCave = v == 2; viewGroup(v) end end

  -- Im Abendrot (lampsOn um 0,1) leuchtet es schon gut sichtbar, bei Nacht voll
  local function dusk() return clamp(lampsOn / 0.12, 0, 1) * 0.75 + clamp(lampsOn / 0.55, 0, 1) * 0.25 end

  -- Kein Himmel, kein Dunst, kein Regen: nur weniger Licht und Lampen
  local ROOM = { zenith = { 0, 0, 0 }, horizon = { 0, 0, 0 }, glow = { 0, 0, 0 }, light = { 1, 1, 1 }, land = { 1, 1, 1 }, haze = { 0, 0, 0 },
                 cloudLit = { 1, 1, 1 }, cloudDark = { 1, 1, 1 }, discCol = { 1, 1, 1 }, hazeMax = 0, lamps = 0, wet = -1 }
  local ROOM_NIGHT = { 0.46, 0.50, 0.70 }

  local function hallLight(now, cs, pl, split)
    local level = setting()
    local dark, lamps = 0, 0
    if level > 0 then dark, lamps = hall(now) end
    if dark <= 0 then
      if A.hallDark then r3d.atmo(nil); A.hallDark = false end
      return
    end
    A.hallDark = true
    for k = 1, 3 do ROOM.light[k] = mix(1, ROOM_NIGHT[k], dark) end
    ROOM.level, ROOM.lamps, lampsOn, A.lampsNow = level, lamps, lamps, lamps
    r3d.atmo(ROOM)
    if lamps <= 0 then return end
    if not white then lampColors() end
    kartLights(now, cs, pl, level, split)
  end

  --- Vor r3d.render(). cs = Kamera, pl = wem das Bild gehoert, split = geteiltes Bild.
  function A.before(now, cs, pl, split)
    local level = A.level()
    A.lampsNow = 0                                                         -- wie hell die Lampen an den Karts gerade brennen
    if (level > 0) ~= domeOn and pano then applySky() end                 -- im Rennen umgeschaltet
    if #pools > 0 then pushPools(cs, level) end
    if hall then return hallLight(now, cs, pl, split) end
    if level <= 0 or not domeOn then return end
    if not white then lampColors() end
    refresh(now, level)
    -- Unter Dach: kein Regen, neutrales Licht. Das Auge gewoehnt sich in einer halben Sekunde um.
    local seg = pl and G.ROUTES.segFor(pl)
    local roof = ((seg and seg.tunnel or 0) > 0 or seg and seg.dry or inCave and G.trackIdx == 12) and 1 or 0
    cs.roof = cs.roof and cs.roof + clamp(roof - cs.roof, -0.05, 0.05) or roof
    local open = 1 - cs.roof
    local cave = G.TRACKS[G.trackIdx].caveLight                            -- Strecke mit echten Hoehlen: dort ist es daemmrig (Strecke 14)
    for k = 1, 3 do P.light[k] = mix(cave and cave[k] or 1, C.light[k], open) end
    local dense = P.hazeMax
    P.hazeMax = dense * open
    if cave then                                                            -- im Dickicht faellt nur wenig Licht durchs Laub
      local thick = seg and seg.thick and 1 or 0
      cs.thick = cs.thick and cs.thick + clamp(thick - cs.thick, -0.03, 0.03) or thick
      for k = 1, 3 do P.light[k] = P.light[k] * mix(1, cave.thick[k], cs.thick) end
    end
    P.lamps = cave and mix(cave.lamps, lampsOn, open) or lampsOn * mix(0.5, 1, open)
    A.lampsNow = P.lamps
    headMul = cave and mix(cave.head or 1, 1, open) or 1
    P.windows = dusk()
    P.wet = P.wetness * open
    local drops = P.drops * (open > 0.6 and 1 or 0)
    if G.WEATHER.def.snow then P.snow, P.rain = drops, 0 else P.snow, P.rain = 0, drops end
    r3d.atmo(P)
    P.hazeMax = dense
    if cave then G.TRACKS[G.trackIdx].lights(now, cs, cs.roof, P.lamps, split) end
    if P.lamps > 0.03 then
      kartLights(now, cs, pl, level, split)
      -- Lichter an der Strecke (render/night_lights.lua) gehen schon im Abendrot an, bei Nacht leuchten sie voll
      local power = dusk()
      if power > 0 and G.detail3d and G.detail3d >= 2 then G.NIGHT.draw(now, cs, level, power, split) end
    end
  end

  --- Nach allen gemalten Bildern der Szene, vor den Anzeigen
  function A.after() if domeOn or A.hallDark then r3d.atmo_front() end end
end
