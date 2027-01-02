-- Lola-Kart 3D · Partikel, Flauschfell, Gras und Palmen (nur mit "Zeichnen mit: Grafikeinheit", reine Anzeige)
--
-- Gezeichnet und bewegt wird alles in der Grafikeinheit (src/gui/game/LuaRenderer3DGpuParticles.h). Hier steht nur, wann was
-- entsteht. Das Modul schaut dafuer den Karts zu (Rempler, Dreher, Landung, Pfuetze, Zieleinlauf) und aendert am Rennen nichts,
-- auch der Zufall der Partikel ist ein eigener. Uebers WLAN geht nichts davon, jedes Geraet sieht seine eigenen.
--
--   PARTS.init()            Einstellungen laden, nach GPU.init
--   PARTS.reset()           Rennstart
--   PARTS.update(dt)        einmal je Rechenbild: zuschauen und ausstossen
--   PARTS.behind(x, y, z)   im Bild, vor dem eigenen Kart: zeichnet, was hinter dieser Stelle liegt
--   PARTS.draw()            im Bild, nach allem in der Welt: zeichnet den Rest
--   PARTS.coat(fahrer)      was er beim Raufen verliert, fuer die Katzbalgerei
--   PARTS.fountain(f)       Sturz ins Wasser; false = core/splash.lua malt die Tropfen selbst
--
--   PARTS.tires(r)          1. Kraft der Matschspur an den Reifen 0..1, 2. true, wenn er gerade durch Wasser faehrt
--   PARTS.ground(platz, n)  Textur ist Untergrund n, wenn ihr Muster es nicht verraet
--
-- Was die Raeder aufwirbeln, haengt am Untergrund, nicht an der Strecke: render/ground_cover.lua. Neue Figur: Eintrag in COAT.
return function(G)
  local PARTS = { mode = 0, fur = 0, sway = 0 }
  G.PARTS = PARTS

  function PARTS.available() return r3d and r3d.ground_at and G.GPU.available() or false end
  if not PARTS.available() then
    local function no() return false end
    PARTS.init, PARTS.reset, PARTS.update, PARTS.behind, PARTS.draw, PARTS.fountain, PARTS.on, PARTS.plant, PARTS.coat, PARTS.tires, PARTS.ground = no, no, no, no, no, no, no, no, no, no, no
    return
  end

  local sin, cos, sqrt, min, max, abs, floor = math.sin, math.cos, math.sqrt, math.min, math.max, math.abs, math.floor
  local rgb = gfx.rgb
  local CONFETTI, FEATHER, FUR, LEAF, SNOW, SAND, DUST, DROP, BLADE = 0, 1, 2, 3, 4, 5, 6, 7, 8

  local ROOM = { 2200, 6000 }          -- so viele Partikel leben hoechstens, je Stufe
  local MUCH = { [0] = 0, 0.5, 1.0 }            -- Menge je Stufe
  local SIGHT = 42                     -- so weit vom Zuschauer entfernt wirbelt noch etwas auf
  local WIND = { 0.9, 0.5 }            -- leichter Wind ueber der Strecke, m/s

  local COVER = game.load_module("render/ground_cover.lua")(G, { CONFETTI = CONFETTI, FEATHER = FEATHER, FUR = FUR, LEAF = LEAF, SNOW = SNOW, SAND = SAND, BLADE = BLADE })
  local WHITE = rgb(255, 255, 255)
  local PARTY = { rgb(255, 84, 120), rgb(255, 204, 62), rgb(72, 190, 255), rgb(126, 220, 92) }
  PARTS.ground, PARTS.cover = COVER.mark, COVER
  local WATER = { rgb(150, 216, 252), rgb(206, 240, 255), rgb(104, 190, 244) }
  local LAVA = { rgb(255, 150, 36), rgb(255, 206, 70), rgb(240, 84, 24) }

  -- Was fliegt, wenn zwei zusammenstossen: { Art, Farben }. Kostueme tragen dasselbe Fell.
  local CRUMBS = { CONFETTI, { rgb(214, 160, 92), rgb(176, 118, 60), rgb(240, 204, 146) }, 0.03 }      -- Kinder verlieren Kekskruemel
  local COAT = {
    lola     = { FUR, { rgb(140, 121, 98), rgb(74, 60, 52), rgb(252, 247, 238) } },
    snuggles = { FUR, { rgb(158, 164, 178), rgb(108, 116, 134), WHITE } },
    fox      = { FUR, { rgb(238, 108, 38), rgb(222, 88, 24), rgb(255, 242, 224) } },
    orange   = { FUR, { rgb(250, 164, 62), rgb(224, 116, 34), rgb(255, 214, 142) } },
    ferret   = { FUR, { rgb(196, 160, 120), rgb(110, 82, 62), rgb(248, 238, 220) } },
    duck     = { FEATHER, { WHITE, rgb(240, 244, 252), rgb(255, 226, 120) } },
    peng_m   = { FEATHER, { rgb(60, 66, 80), rgb(250, 251, 255), rgb(92, 100, 118) } },
    peng_f   = { FEATHER, { rgb(60, 66, 80), rgb(250, 251, 255), rgb(92, 100, 118) } },
    owl      = { FEATHER, { rgb(168, 120, 76), rgb(232, 210, 176), rgb(112, 76, 50) } },
    unicorn  = { CONFETTI, PARTY, 0.045 },                                                                -- Glitzer, was sonst
    baby = CRUMBS, girl = CRUMBS, boy = CRUMBS,
    dobby    = { DUST, { rgb(200, 198, 206) }, 0.22 },                                                      -- der Staubbeutel platzt
  }

  -- Wie biegsam die Baeume und Straeucher sind, nach dem Namen des Modells ohne Nummer. 1 = Palme, fehlt = steht still
  local LIMBER = { palm = 1, treePine = 0.35, treeRound = 0.45, treeSnow = 0.3, bush = 0.6, baum = 0.4, staude = 0.9, farn = 1, bluete = 0.8, bambus = 0.8,
    busch = 0.6, linde = 0.45, birke = 0.6, pappel = 0.5, blume = 0.8 }
  -- Hoehe der Halme in Metern je Strecke, sonst 0.60. Gras waechst auf allem, was in render/surfaces.lua "grass" heisst.
  local BLADES = { [6] = 0.75, [9] = 0.55, [12] = 0.95, [13] = 0.70, [14] = 0.90, [15] = 0.50, [16] = 0.60 }

  --- Ein Modell wird angemeldet (render/models3d.lua, tracks/*_natur.lua): biegt es sich im Wind?
  function PARTS.plant(name, id)
    if r3d.mesh_sway and id and id > 0 then r3d.mesh_sway(id, LIMBER[name:match("^%a+")] or 0) end
  end

  -- ===== Einstellungen =====

  local KEYS = { mode = "gpuparts", fur = "gpufur", sway = "gpusway" }
  local STEPS = { [0] = "Aus", "Einfach", "Voll" }
  local YES = { [0] = "Aus", "An" }

  function PARTS.on() return PARTS.mode > 0 and G.GPU.on and G.use3d == true end
  --- Irgendetwas aus diesem Modul zu sehen? Dann muss die Uhr fuer den Wind laufen
  local function alive() return PARTS.mode + PARTS.fur + PARTS.sway > 0 and G.GPU.on and G.use3d == true end
  function PARTS.fluffy() return PARTS.fur > 0 and G.GPU.on and G.use3d == true end

  local shown = nil
  local function apply()
    r3d.motes_reset(G.GPU.on and ROOM[PARTS.mode] or 0)
    if r3d.fur then r3d.fur(G.GPU.on and PARTS.fur > 0) end
    if r3d.sway then r3d.sway(G.GPU.on and PARTS.sway or 0, BLADES[G.trackIdx] or 0.60) end
    shown = G.GPU.on
  end

  local function row(page, id, field, label, hint, names)
    if not G.SET then return end
    G.SET.add(page, { id = id, label = label, hint = hint, needs = G.SET.NEEDS_GPU,
      value = function() return names[PARTS[field]] end,
      press = function(dir)
        PARTS[field] = (PARTS[field] + (dir or 1)) % (#names + 1)
        game.save_kv(KEYS[field], PARTS[field])
        apply()
      end })
  end
  row("move", "parts", "mode", "Partikel", "Konfetti, Federn, Laub, Schnee, Sand und Tropfen", STEPS)
  if r3d.fur then row("world", "fur", "fur", "Flauschfell", "Weiches Fell, das im Fahrtwind weht (nur mit Karts in 3D)", YES) end
  if r3d.sway then row("world", "sway", "sway", "Gras und Palmen", "Halme und Palmwedel wiegen sich und weichen den Karts aus", STEPS) end

  function PARTS.init()
    PARTS.mode = G.clamp(game.load_kv(KEYS.mode, 2), 0, 2)
    PARTS.fur = G.clamp(game.load_kv(KEYS.fur, 1), 0, 1)
    PARTS.sway = G.clamp(game.load_kv(KEYS.sway, 2), 0, 2)
    apply()
  end

  -- ===== Ausstossen =====

  local seen, rest, airRest = {}, {}, 0                   -- je Fahrer: Zustand des letzten Bildes; angebrochene Mengen

  function PARTS.reset()
    seen, rest, airRest = {}, {}, 0
    apply()
  end

  --- kind, n, Ort, Streuung des Orts, Geschwindigkeit, Streuung, Boden, Groesse, Dauer, Farben, Deckkraft
  local function throw(kind, n, x, y, z, box, vx, vy, vz, spread, ground, size, life, cols, alpha)
    n = n * MUCH[PARTS.mode]
    local whole = floor(n)
    airRest = airRest + n - whole                         -- Bruchteile sammeln, damit kleine Mengen nicht ganz ausfallen
    if airRest >= 1 then whole, airRest = whole + 1, airRest - 1 end
    if whole > 0 then
      r3d.motes(kind, whole, x, y, z, box, box * 0.5, box, vx, vy, vz, spread, ground, size, life, alpha or 255, cols[1], cols[2], cols[3], cols[4])
    end
  end

  --- Ganze Stueckzahl aus einer Menge je Sekunde; der Rest bleibt fuer das naechste Bild
  local function portion(t, key, rate, dt)
    local n = (t[key] or 0) + rate * MUCH[PARTS.mode] * dt
    t[key] = n % 1
    return floor(n)
  end

  local function coatOf(r)
    local d = r.drv and G.DRIVERS[r.drv]
    return d and COAT[d.id] or CRUMBS
  end

  --- Was verliert dieser Fahrer? Fuer gemalte Spiele ohne 3D-Bild (party/fight_finale.lua): "feather", "fur" oder "crumb" und die
  --- Farben, nichts solange Partikel aus sind
  function PARTS.coat(drv)
    if PARTS.mode == 0 or not G.GPU.on then return nil end
    local c = coatOf({ drv = drv })
    return c[1] == FEATHER and "feather" or c[1] == FUR and "fur" or "crumb", c[2], PARTS.mode
  end

  --- Fell, Federn oder was der Fahrer sonst so verliert
  local function shed(r, s, n)
    local c = coatOf(r)
    local size = c[3] or c[1] == FEATHER and 0.15 or 0.17
    throw(c[1], n, s.x, s.y + 1.45, s.z, 0.4, s.vx * 0.8, 4.2, s.vz * 0.8, 3.4, s.y, size, c[1] == DUST and 0.9 or 2.2, c[2], c[1] == DUST and 150 or 255)
  end

  local function spray(s, n, power, cols)
    throw(DROP, n, s.x, s.y + 0.15, s.z, 0.5, s.vx * 0.35, 4.6 * power, s.vz * 0.35, 3.0 * power, s.y, 0.042, 1.6, cols or WATER, 225)
  end

  --- n Stueck hinter einem Hinterrad, side = -1 links, 1 rechts; out = so schnell nach aussen, keep = Anteil am Fahrtempo
  local function kick(s, kind, n, side, y, out, up, keep, spread, ground, size, life, alpha, cols)
    if n < 1 then return end
    local hx, hz = s.vx / s.v, s.vz / s.v
    local ox, oz = hz * side, -hx * side
    r3d.motes(kind, n, s.x - hx * 1.15 + ox * 0.85, y, s.z - hz * 1.15 + oz * 0.85, 0.22, 0.05, 0.22, s.vx * keep + ox * out, up, s.vz * keep + oz * out, spread,
      ground, size, life, alpha, cols[1], cols[2], cols[3], cols[4])
  end
  --- Dasselbe auf beide Raeder verteilt
  local function kickBoth(s, kind, n, ...)
    local a = (n + floor(s.t * 60) % 2) // 2
    kick(s, kind, a, -1, ...)
    kick(s, kind, n - a, 1, ...)
  end

  local MIST, HAZE, FOAMY = { WHITE }, {}, { WHITE, rgb(214, 242, 255), rgb(150, 216, 252) }
  --- Durch seichtes Wasser: an beiden Raedern schiesst ein Faecher zur Seite, dahinter steht Gischt
  local function wade(s, y, pace, wild, dt)
    kickBoth(s, DROP, portion(s, "wade", 260 * pace * wild, dt), y + 0.08, 1.6 + 3.2 * pace, 1.8 + 3.0 * pace, 0.50, 1.6, y, 0.075, 1.5, 240, FOAMY)
    kickBoth(s, DUST, portion(s, "mist", 34 * pace * wild, dt), y + 0.25, 1.4, 1.6, 0.50, 0.8, y, 0.62, 0.7, 135, MIST)
  end

  --- Etwas aus render/ground_cover.lua { Art, Menge, Groesse, Farben } von beiden Raedern
  local function toss(s, key, what, rate, dt, out, up, keep, spread)
    kickBoth(s, what[1], portion(s, key, what[2] * rate, dt), s.y + 0.09, out, up, keep, spread, s.y, what[3], 1.6, 255, what[4])
  end

  local SMEAR = 2.4                                       -- Sekunden, die nasse Reifen nach der Wiese noch Spuren ziehen
  --- Aufgewirbeltes hinter den Hinterraedern
  local function wheels(r, s, sg, dt, top)
    if s.v < 4 then return end
    local under = COVER.at(r, s, sg)
    s.wading = under and under.water or false
    s.soft = false
    if s.smear then s.smear = s.smear > dt and s.smear - dt or nil end
    if not under then return end
    local pace = min(1.3, s.v / top)
    local drift = r.isPlayer and G.drifting or not r.isPlayer and (r.aiDrifting or r.netDrift)
    local wild = ((r.boostTimer or 0) > 0 and 1.8 or 1) * (drift and (r.isPlayer and 2.0 or 1.6) or 1)
    if under.water then
      if not s.waded and not r.inPuddle then spray(s, 30, 0.5 + 0.4 * pace) end
      s.waded, s.smear = true, nil                        -- Wasser waescht die Reifen ab
      wade(s, under.water, pace, min(1.5, wild), dt)
      return
    end
    s.waded = false
    local bed, wet, much = under.bed, under.wet, under.much * pace * wild
    local damp = min(1, max(0, (wet - 0.2) / 0.35))       -- ab hier klebt es
    if bed.loose then
      -- Schweres spritzt nach hinten weg, Leichtes wird vom Sog mitgezogen und faellt dann zurueck
      local heavy = bed.loose[1] == SAND or bed.loose[1] == SNOW
      toss(s, "roll", bed.loose, much * (1 - (bed.mud and 0.7 or 0) * damp), dt, 0, heavy and 2.6 or 2.9, heavy and 0.30 or 0.50, heavy and 1.5 or 1.9)
    end
    if bed.dust and wet < 0.4 then
      HAZE[1] = bed.dust
      kickBoth(s, DUST, portion(s, "dust", bed.cloud * much * (1 - wet * 2.5), dt), s.y + 0.25, 0.9, 1.3, 0.68, 0.9, s.y, 0.36 + bed.cloud * 0.016, 1.2, 150, HAZE)
    end
    if bed.mud and damp > 0 then
      toss(s, "mud", bed.mud, pace * wild * damp, dt, 1.5, 4.2, 0.66, 1.9)
      if bed.smear then s.soft, s.smear = true, SMEAR end
    end
    if bed.spray and damp > 0 then                        -- nasse Strasse: feine Gischt
      kickBoth(s, DUST, portion(s, "mist", 30 * pace * wild * damp, dt), s.y + 0.25, 0.6, 1.5, 0.66, 0.8, s.y, 0.55, 0.7, 90, MIST)
      kickBoth(s, DROP, portion(s, "wade", 55 * pace * wild * damp, dt), s.y + 0.08, 0.7, 2.6, 0.60, 1.3, s.y, 0.040, 1.2, 200, FOAMY)
    end
    if bed.drift and drift and damp < 0.5 then toss(s, "chip", bed.drift, pace, dt, 1.8, 2.6, 0.84, 1.8) end
  end

  --- Fuer render/drift_fx.lua: wie matschig sind die Reifen noch (0..1, auf der Wiese selbst 0), und faehrt er gerade durchs Wasser?
  function PARTS.tires(r)
    local s = seen[r]
    if not s or s.gone or not PARTS.on() then return 0, false end
    return s.smear and not s.soft and s.smear / SMEAR or 0, s.wading and true or false
  end

  --- Pfuetze: ein Schwall beim Hineinfahren, im Winter ein Schneehaufen, im Supermarkt Milch
  local function puddle(s, sg)
    local of = COVER.puddle(sg)
    if not of then return end
    if of == "snow" then throw(SNOW, 90, s.x, s.y + 0.3, s.z, 0.7, s.vx * 0.5, 4.0, s.vz * 0.5, 3.0, s.y, 0.075, 1.8, MIST) return end
    spray(s, 130, 1.1, of ~= "water" and { of, of, WHITE } or nil)
    throw(DUST, 12, s.x, s.y + 0.4, s.z, 0.8, s.vx * 0.5, 1.8, s.vz * 0.5, 1.8, s.y, 0.7, 0.7, MIST, 120)
  end

  local function watch(r, s, dt, top)
    local sg = G.ROUTES.segFor(r)
    local alt, hop, sail = G.PHYS.airOf(r)
    local fall = r.isPlayer and ((G.fallTimer or 0) > 0 or G.SPLASH.busy()) or r.netFall
    local up = sail or alt > 0.12 or hop > 2
    local bump, spin, wall, wet = r.bumpCd or 0, r.spinTimer or 0, r.wallBumpCd or 0, r.inPuddle and true or false

    -- Am Minispiel-Tor stehen die Karts Seite an Seite und stossen staendig aneinander: dort bleibt das Fell dran
    local held = G.PARTY and G.PARTY.on and r.kartSlot and G.PARTY.GATE.isBusy(r.kartSlot)
    if bump > (s.bump or 0) + 0.1 and not held then shed(r, s, 18) end
    if spin > (s.spin or 0) + 0.2 then shed(r, s, 34) end
    if wall > (s.wall or 0) + 0.1 then shed(r, s, 7) end
    if s.up and not up and not fall and (s.high or 0) > 0.35 then                    -- gelandet
      local hard = min(1.6, 0.5 + s.high * 0.35)
      local under = COVER.at(r, s, sg)
      local what = under and under.bed and under.bed.loose
      local dust = under and under.bed and under.bed.dust
      if under and under.water then spray(s, 60 * hard, 0.8)
      elseif what then
        throw(what[1], 26 * hard, s.x, s.y + 0.1, s.z, 0.9, s.vx * 0.5, 2.4, s.vz * 0.5, 3.2, s.y, what[3], 1.6, what[4])
      end
      if not (under and (under.water or under.wet > 0.4)) then throw(DUST, 9 * hard, s.x, s.y + 0.15, s.z, 0.9, s.vx * 0.55, 0.5, s.vz * 0.55, 2.2, s.y, 0.55, 0.8, { dust or rgb(224, 222, 226) }, 95) end
    end
    s.high = up and max(s.up and s.high or 0, alt + hop * 0.012) or 0
    if wet and not s.wet then puddle(s, sg) end
    if r.finished and s.finished == false then PARTS.cheer(r) end
    if not up and not fall then wheels(r, s, sg, dt, top) end

    s.up, s.bump, s.spin, s.wall, s.wet, s.finished = up, bump, spin, wall, wet, r.finished or false
  end

  --- Konfettikanonen links und rechts der Ziellinie
  function PARTS.cheer(r)
    for side = -1, 1, 2 do
      local x, y, z, tx, _, tz = G.evalTrack3D(r.z + G.SEG_LEN * 2, side * 1.05, nil)
      local l = max(0.01, sqrt(tx * tx + tz * tz))
      tx, tz = tx / l, tz / l
      throw(CONFETTI, r.isPlayer and 190 or 70, x, y + 0.6, z, 0.3, -side * tz * 7.5 - tx * 2, 15, side * tx * 7.5 - tz * 2, 7.0, y + 0.05, 0.085, 3.6, PARTY)
    end
  end

  --- Fontaene bei einem Sturz ins Wasser (core/splash.lua). false: dort wie bisher malen
  function PARTS.fountain(f)
    if not PARTS.on() then return false end
    local cols = f.lava and LAVA or WATER
    local p = f.power
    throw(DROP, 170 * p, f.x, f.y - 0.7, f.z, 0.5, 0, 9.0 * p, 0, 4.4 * p, f.y - 0.9, 0.052, 2.2, cols, 235)
    throw(DROP, 60 * p, f.x, f.y - 0.7, f.z, 0.9, 0, 4.0 * p, 0, 5.0 * p, f.y - 0.9, 0.034, 1.8, cols, 220)
    if not f.lava then throw(DUST, 14 * p, f.x, f.y - 0.4, f.z, 0.8, 0, 2.2, 0, 2.0, f.y - 1, 0.7, 0.8, { WHITE }, 90) end
    return true
  end

  --- Laub oder Federn, die von selbst herabsegeln, rund um den Zuschauer und vor allem voraus
  local function ambient(r, s, dt)
    local a = COVER.air()
    local sg = G.ROUTES.segFor(r)
    if not a or sg and (sg.inside or (sg.tunnel or 0) > 0) then return end
    local n = portion(s, "air", a[2], dt)
    if n < 1 then return end
    local hx, hz = s.v > 1 and s.vx / s.v or sin(G.cam3dYaw), s.v > 1 and s.vz / s.v or cos(G.cam3dYaw)
    local ahead = 9 + min(s.v, 40) * 0.55
    r3d.motes(a[1], n, s.x + hx * ahead, s.y + a[5] * 0.62, s.z + hz * ahead, 13, a[5] * 0.38, 13, WIND[1], -0.5, WIND[2], 0.7, s.y, a[3], 6.5, 255, a[4][1], a[4][2], a[4][3], a[4][4])
  end

  --- Das Gras weicht unter dem Kart aus und richtet sich dahinter langsam wieder auf
  local function press(s, dt)
    r3d.brush(s.x, s.y, s.z, 1)
    s.trail = min(1, (s.trail or 0) + dt * 2)
    if s.v > 3 then
      local back = min(4.5, s.v * 0.22) * s.trail
      r3d.brush(s.x - s.vx / s.v * back, s.y, s.z - s.vz / s.v * back, 0.55)
    end
  end

  function PARTS.update(dt)
    if shown ~= G.GPU.on then apply() end
    if not alive() then return end
    dt = min(dt, 0.1)
    r3d.motes_step(dt, WIND[1], WIND[2])
    if r3d.brush then r3d.brush() end
    if G.state ~= "race" or dt <= 0 then return end
    local top = 30
    COVER.step()
    local me, views = G.MP.localPlayer(), G.splitViews()
    local eyes = { me }
    for i = 1, #views do if G.racers[views[i]] ~= me then eyes[#eyes + 1] = G.racers[views[i]] end end
    for i, r in ipairs(eyes) do local x, _, z = G.evalTrack3D(r.z, r.x, r.route) eyes[i] = { x, z, r } end
    for _, r in ipairs(G.racers) do
      local x, y0, z = G.evalTrack3D(r.z, r.x, r.route)
      local close = false
      for _, e in ipairs(eyes) do close = close or (x - e[1]) ^ 2 + (z - e[2]) ^ 2 < SIGHT * SIGHT end
      if close then
        local s = seen[r]
        if not s then s = { x = x, z = z, vx = 0, vz = 0, v = 0, t = 0, finished = r.finished or false } seen[r] = s end
        local vx, vz = (x - s.x) / dt, (z - s.z) / dt
        if s.gone or vx * vx + vz * vz > 110 * 110 then vx, vz = s.vx * 0.5, s.vz * 0.5 end          -- versetzt oder gerade erst wieder in Sicht
        s.vx, s.vz, s.x, s.z, s.y, s.t, s.gone = s.vx * 0.6 + vx * 0.4, s.vz * 0.6 + vz * 0.4, x, z, (G.K3GROUND and G.K3GROUND.at(r, r.z, r.x) or y0), s.t + dt, false
        s.v = sqrt(s.vx * s.vx + s.vz * s.vz)
        if PARTS.mode > 0 then watch(r, s, dt, top) end
        if r3d.brush and PARTS.sway > 0 then press(s, dt) end
      elseif seen[r] then seen[r].gone, seen[r].x, seen[r].z = true, x, z end
    end
    for _, e in ipairs(eyes) do if PARTS.mode > 0 and seen[e[3]] then ambient(e[3], seen[e[3]], dt) end end
  end

  -- ===== Zeichnen =====

  local split = nil                                       -- Entfernung, bis zu der PARTS.behind schon gezeichnet hat
  function PARTS.behind(x, y, z)
    if not PARTS.on() then return end
    local vis, _, _, sc = r3d.project(x, y, z, false)
    if not vis or not sc or sc <= 0 then return end
    split = max(0.5, (x - G.cam3dX) * sin(G.cam3dYaw) + (z - G.cam3dZ) * cos(G.cam3dYaw))
    r3d.motes_draw(split, 1e6)
  end
  function PARTS.draw()
    if PARTS.on() then r3d.motes_draw(0, split or 1e6) end
    split = nil
  end
end
