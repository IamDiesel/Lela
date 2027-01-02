-- Lola-Kart 3D · Strecke 12: "Schnurrstrand"
--
-- Eine kleine Insel, auf der alle Katzen Urlaub machen. Eine Runde:
--   Strandpromenade (Badehaeuschen, Eisbude, Pommesbude) -> Steg uebers Wasser -> Wellenschanze mit Gleitschirm
--   -> Dschungel (Tiki-Tor, Lavabruecke am schnarchenden Vulkan) -> Lagune -> das groesste Katzenklo der Welt
--   -> Zielkurve am Leuchtturm.
--
-- Abkuerzungen (core/routes.lua):
--   2 Pfoten  SANDBANK     quer durch die Lagune, erst bei Ebbe (ab der Mitte des Rennens)
--   2 Pfoten  POMMESBUDE   hinter der Bude durch, die Moewe verlangt ein Item als Pfand, dafuer gibt es zwei Turbos
--   2 Pfoten  SANDBURG     durch das Burgtor im Katzenklo, Miau oeffnet es
--   3 Pfoten  WALE         neben der Schanze von Ruecken zu Ruecken huepfen
-- Was sich veraendert (core/events.lua):
--   Mitte     Ebbe: Die Lagune laeuft leer, die Sandbank taucht auf. Vom Vulkan geweckt fallen Kokosnuesse.
--   Vorletzte Runde  Der Vulkan grummelt.
--   Finale    Der Vulkan bricht aus: Lava liegt auf der Bruecke, alle fahren durch den Berg (tracks/track12_volcano.lua).
--             Dazu Sonnenuntergang und Strandparty: Lichterketten, Feuerwerk, eine Polonaese tanzt ueber die Promenade,
--             die Eisbude wirft Eis auf die Strecke (wer es faengt, bekommt ein Item).
-- Immer unterwegs: Krabben, Moewe, Strandball, Schildkroete, Volleyball, Surfer, Segelboote, Wale, buddelnde Katzen.
--
-- Zwei Fassungen: G.detail3d = 2 (Android, Linux) nimmt die Bilder in doppelter Aufloesung (hd_s12_*), 3D-Palmen und
-- Sonnenschirme, mehr Leben am Rand. Stufe 1 (Tab5) nimmt die kleinen Bilder und weniger davon.
--
-- Aufbau: 1. Konstanten  2. Bilder, Texturen, Farben  3. Bauteile  4. Streckenbau  5. Laufzeit  6. Zeichnen
-- Registrierung in G.TRACKS (Name, Texte, Zonen, Hooks, Sprueche): data/track12_strand_data.lua.
return function(G)
  local C, R3H = G.C, G.R3H
  local floor, sqrt, sin, cos, abs, min, max, pi = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.min, math.max, math.pi

  local S12 = {}
  G.S12 = S12

  ---------------------------------------------------------------------------
  -- 1. Konstanten
  ---------------------------------------------------------------------------
  local NUM_SEGS = 440
  -- Kontrollpunkte { x, z }, gleichmaessig rund 30 Einheiten auseinander
  local CPS = {
    { 130.0, 172.0 }, { 129.5, 202.0 }, { 130.0, 232.0 }, { 129.9, 262.1 },
    { 129.8, 292.1 }, { 136.2, 320.9 }, { 152.1, 346.3 }, { 157.8, 375.6 },
    { 144.4, 401.7 }, { 133.5, 429.2 }, { 138.4, 458.5 }, { 155.4, 482.8 },
    { 182.6, 495.0 }, { 211.1, 488.8 }, { 239.6, 487.6 }, { 267.8, 497.2 },
    { 297.8, 498.1 }, { 327.7, 495.6 }, { 357.3, 490.4 }, { 386.1, 482.0 },
    { 412.1, 467.2 }, { 429.9, 443.5 }, { 434.1, 414.0 }, { 422.9, 386.5 },
    { 422.9, 357.2 }, { 432.6, 328.8 }, { 443.4, 300.8 }, { 448.2, 271.2 },
    { 446.7, 241.3 }, { 437.5, 212.8 }, { 418.5, 189.8 }, { 393.5, 173.4 },
    { 364.1, 168.3 }, { 335.5, 176.1 }, { 313.3, 196.2 }, { 297.5, 221.6 },
    { 277.8, 243.3 }, { 248.8, 250.1 }, { 221.6, 238.5 }, { 214.0, 211.0 },
    { 211.5, 181.3 }, { 197.3, 155.6 }, { 171.1, 141.3 }, { 142.6, 145.9 },
  }
  local NCP = #CPS

  -- Zonen: Anfang (Kontrollpunkt-Position), halbe Fahrbahnbreite
  local PROM, PIER, WAVE, JUNGLE, LAGOON, LITTER, HOME = 1, 2, 3, 4, 5, 6, 7
  local ZONE_START = { 1.0, 10.3, 17.0, 20.7, 28.6, 36.0, 42.7 }
  local ZONE_HW    = { 7.5, 7.0, 7.0, 6.8, 7.0, 7.0, 7.4 }

  local KICK_START, KICK_LIP, GAP_END = 17.0, 17.75, 20.45
  local PIER_A, PIER_TOP, PIER_H = 9.7, 10.6, 2.0       -- der Steg steigt vom Strand auf seine Hoehe
  local HILL = { 24.3, 25.5, 26.4, 27.5, 5.0 }          -- Huegel mit Lavabruecke: Anstieg von, bis, Abfahrt von, bis, Hoehe
  local BRIDGE_A, BRIDGE_B = 25.62, 26.38
  local TIKI_CP = 22.9

  -- Insel: Hauptteil und die Nordost-Ecke, auf der man nach dem Sprung landet
  local WX0, WX1, WZ0, WZ1 = 92, 492, 98, 456
  local NX0, NZ1 = 384, 522
  local SHORE_DRY = 2.0     -- so weit vor der Inselkante schaut der flache Strand noch aus dem Wasser
  local SEA_Y, SEABED_Y = -0.85, -2.6
  local LAG = { x0 = 322, z0 = 192, x1 = 416, z1 = 282, cut = 26 }     -- Lagune (Rechteck mit schraegen Ecken)
  local LAG_HIGH, LAG_LOW = -0.35, -2.45                                -- Wasserstand normal und bei Ebbe
  local SEALIFE                         -- Seesterne, Seegras und Fische unter Wasser (tracks/track12_sealife.lua)
  local VOLC                            -- Vulkan samt Fahrt hindurch (tracks/track12_volcano.lua), geladen hinter den Bauteilen
  local LITTER_BOX = { x0 = 172, z0 = 137.8, x1 = 292, z1 = 297 }

  local PARTY_LIGHTS = 64           -- so viele Lampions werden hoechstens je Bild gemalt

  ---------------------------------------------------------------------------
  -- 2. Bilder, Texturen, Farben
  ---------------------------------------------------------------------------
  local PICS = {                    -- Schluessel in R3H.spr -> Dateiname ohne Vorsatz
    s12PalmA = "palm_a", s12PalmB = "palm_b", s12Fern = "fern", s12Hibiscus = "hibiscus", s12SunA = "sun_a", s12SunB = "sun_b",
    s12SunC = "sun_c", s12Deck = "deckchair", s12VolleyA = "volley_a", s12VolleyB = "volley_b", s12Digger = "digger",
    s12Surfer = "surfer", s12Flamingo = "flamingo", s12Ice = "icestand", s12Fries = "fries", s12Lighthouse = "lighthouse",
    s12Tiki = "tiki", s12Scoop = "scoop", s12Heap = "heap", s12Castle = "castle", s12Boards = "boards", s12Boat = "boat",
    s12Whale = "whale", gull = "gull", crab = "crab", conga = "dance_a", coconut = "coconut", s12DanceB = "dance_b", s12DanceC = "dance_c",
    s12SignPier = "sign_pier", s12SignJungle = "sign_jungle", s12SignLagoon = "sign_lagoon", s12SignLitter = "sign_litter",
    s12Banner = "banner",
  }
  local FILES = { panoDay = "sprites/pano_track12.png", panoEve = "sprites/pano_track12b.png", turtle = "sprites/prop_k11_turtle.png",
                  s12Zzz = "sprites/prop_k10_zzz.png" }

  --- Laedt alle Bilder der Strecke, auf starken Geraeten die feine Fassung (idempotent).
  function S12.loadAssets()
    VOLC.loadSounds()
    local spr = R3H.spr
    if spr.s12Ready then return end
    spr.s12Ready = true
    spr.glider = spr.glider or gfx.load_sprite("sprites/prop_glider.png")
    for key, name in pairs(PICS) do
      if not spr[key] then
        spr[key] = G.detail3d >= 2 and gfx.load_sprite("sprites/hd_s12_" .. name .. ".png") or nil
        if not spr[key] or spr[key] <= 0 then spr[key] = gfx.load_sprite("sprites/prop_s12_" .. name .. ".png") end
      end
    end
    for key, path in pairs(FILES) do spr[key] = spr[key] or gfx.load_sprite(path) end
    spr.sandball = spr.sandball or gfx.load_sprite("sprites/prop_sandball.png")
    spr.s12Bush = G.sprBush         -- dauerhaft geladen, nur ausgeliehen
  end

  function S12.unloadAssets()
    local spr = R3H.spr
    if not spr.s12Ready then return end
    spr.s12Ready, spr.s12Bush = false, nil
    local function drop(key)
      if spr[key] and gfx.free_sprite then gfx.free_sprite(spr[key]) end
      spr[key] = nil
    end
    for key in pairs(PICS) do drop(key) end
    for key in pairs(FILES) do drop(key) end
    drop("sandball")
  end

  local TX = { SAND = 1, WET = 2, BOARDS = 3, SEA = 4, FOAM = 5, JUNGLE = 6, PATH = 7, TRACK = 8, LITTER = 9, ROCK = 10, LAVA = 11, LAGOON = 12,
               CASTLE = 13, PUDDLE = 14, TURBO = 16 }

  local function initTextures()
    if not (r3d and r3d.gen_tex) then return end
    local function tex(slot, name, preset, a, b)
      if not (r3d.load_tex and r3d.load_tex(slot, "sprites/tex_s12_" .. name .. ".png")) then r3d.gen_tex(slot, preset, a, b) end
    end
    local rgb = gfx.rgb
    tex(TX.SAND,   "sand",   "sand",    rgb(243, 217, 158), rgb(226, 196, 134))
    tex(TX.WET,    "wet",    "sand",    rgb(206, 172, 116), rgb(188, 154, 100))
    tex(TX.BOARDS, "boards", "wood",    rgb(204, 160, 108), rgb(150, 108, 68))
    tex(TX.SEA,    "sea",    "water",   rgb(38, 152, 196),  rgb(120, 206, 226))
    tex(TX.FOAM,   "foam",   "water",   rgb(92, 206, 216),  rgb(250, 254, 254))
    tex(TX.JUNGLE, "jungle", "lawn",    rgb(84, 148, 62),   rgb(110, 172, 74))
    tex(TX.PATH,   "path",   "sand",    rgb(178, 132, 84),  rgb(156, 112, 70))
    G.PARTS.ground(0, "sand")                                 -- einfarbige Flaechen neben der Bahn
    tex(TX.TRACK,  "track",  "sand",    rgb(226, 192, 130), rgb(204, 168, 108))
    tex(TX.LITTER, "litter", "sand",    rgb(232, 226, 212), rgb(108, 178, 226))
    tex(TX.ROCK,   "rock",   "concrete", rgb(124, 104, 98), rgb(96, 80, 78))
    tex(TX.LAVA,   "lava",   "water",   rgb(240, 96, 24),   rgb(255, 226, 96))
    tex(TX.CASTLE, "castle", "sand",    rgb(238, 206, 142), rgb(204, 166, 106))
    r3d.gen_tex(TX.TURBO, "turbo_chevron", rgb(255, 96, 140), rgb(255, 238, 200))
    if r3d.set_tex_scroll then
      r3d.set_tex_scroll(TX.SEA, 0.05, 0.22)
      r3d.set_tex_scroll(TX.FOAM, 0.16, 0.0)
      r3d.set_tex_scroll(TX.LAVA, 0.0, -0.35)
      r3d.set_tex_scroll(TX.TURBO, 0.0, 2.50)
    end
    G.LIQUID.set(TX.SEA, "sea"); G.LIQUID.set(TX.FOAM, "foam"); G.LIQUID.set(TX.LAVA, "lava"); G.LIQUID.set(TX.LAGOON, "lagoon")
    if r3d.mesh_tex and G.M3.id.lagoon then
      r3d.mesh_tex(G.M3.id.lagoon, TX.LAGOON); r3d.mesh_tex(G.M3.id.lavapool, TX.LAVA)
    end
  end

  local col = {}
  local function initColors()
    local rgb = gfx.rgb
    col.white, col.dark = rgb(250, 250, 248), rgb(44, 40, 54)
    col.turq, col.turqDk = rgb(70, 206, 208), rgb(36, 150, 168)
    col.shell, col.cream = rgb(250, 160, 176), rgb(255, 240, 206)
    col.wood, col.woodDk, col.rope = rgb(176, 126, 78), rgb(122, 82, 50), rgb(236, 214, 164)
    col.moss, col.stone, col.stoneDk = rgb(120, 176, 88), rgb(196, 190, 176), rgb(112, 96, 92)
    col.sand, col.sandDk = rgb(244, 218, 160), rgb(212, 176, 114)
    col.litter = rgb(250, 248, 244)
    col.seat = { rgb(255, 150, 160), rgb(120, 214, 226), rgb(255, 214, 110), rgb(168, 226, 160), rgb(206, 170, 240) }   -- Badehaeuschen
    col.roof = { rgb(224, 74, 84), rgb(40, 146, 170), rgb(232, 142, 48), rgb(76, 168, 96), rgb(142, 96, 200) }
    col.pee = rgb(250, 222, 96)
    col.lavaHi = rgb(255, 236, 200)
  end
  -- Randsteine je Zone: Farbe a, b im Wechsel
  local function kerb(zone, odd)
    if zone == JUNGLE then return odd and col.moss or col.stone end
    if zone == LAGOON then return odd and col.shell or col.cream end
    if zone == PIER or zone == WAVE then return odd and col.wood or col.rope end
    return odd and col.turq or col.white
  end

  ---------------------------------------------------------------------------
  -- 3. Bauteile
  ---------------------------------------------------------------------------
  local function segAt(cpf) return (floor((cpf - 1) / NCP * NUM_SEGS) % NUM_SEGS) + 1 end
  S12.segAt = segAt

  local function zoneOf(cpf)
    local z = 1
    for k = 1, #ZONE_START do if cpf >= ZONE_START[k] then z = k end end
    return z
  end

  local function smooth(a, b, v)
    local t = G.clamp((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)
  end

  --- Hoehe der Fahrbahn: Strand 0, Steg, Flug hinunter zur Insel, Huegel im Dschungel
  local function roadY(cpf)
    if cpf >= PIER_A and cpf <= KICK_LIP then return PIER_H * smooth(PIER_A, PIER_TOP, cpf) end
    if cpf > KICK_LIP and cpf < GAP_END then return PIER_H * (1 - (cpf - KICK_LIP) / (GAP_END - KICK_LIP)) end
    return HILL[5] * smooth(HILL[1], HILL[2], cpf) * (1 - smooth(HILL[3], HILL[4], cpf))
  end

  local function catmull(p0, p1, p2, p3, t, k)
    local t2, t3 = t * t, t * t * t
    return 0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2 + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3)
  end

  --- Ruft fn(seg, index) fuer alle Segmente von cpA bis cpB auf.
  local function range(cpA, cpB, fn, step)
    for i = segAt(cpA), segAt(cpB), step or 1 do fn(G.segs[i], i) end
  end

  --- Punkt neben der Bahn: `side` -1/1, `extra` Welteinheiten ab der Fahrbahnkante
  local function beside(s, side, extra)
    local off = side * (s.hw + extra)
    return s.wx + s.rx * off, s.wz + s.rz * off
  end
  local function besideAt(cp, side, extra) return beside(G.segs[segAt(cp)], side, extra) end

  --- Kasten, der sich nach der Fahrtrichtung von Segment s dreht: quer von a bis b, laengs +-half
  local function obox(s, a, b, y0, y1, half, front, sides, top)
    local function p(o, l) return s.wx + s.rx * o + s.tx * l, s.wz + s.rz * o + s.tz * l end
    local x0, z0 = p(a, -half); local x1, z1 = p(b, -half); local x2, z2 = p(b, half); local x3, z3 = p(a, half)
    r3d.add_quad(x0, y1, z0, x1, y1, z1, x1, y0, z1, x0, y0, z0, front, 260, 1)
    r3d.add_quad(x2, y1, z2, x3, y1, z3, x3, y0, z3, x2, y0, z2, front, 260, 1)
    r3d.add_quad(x3, y1, z3, x0, y1, z0, x0, y0, z0, x3, y0, z3, sides, 260, 1)
    r3d.add_quad(x1, y1, z1, x2, y1, z2, x2, y0, z2, x1, y0, z1, sides, 260, 1)
    r3d.add_quad(x3, y1, z3, x2, y1, z2, x1, y1, z1, x0, y1, z0, top or sides, 260, 1)
    r3d.add_quad(x0, y0, z0, x1, y0, z1, x2, y0, z2, x3, y0, z3, sides, 200, 1)
  end

  --- Flache Scheibe
  local function disc(cx, y, cz, rx, rz, c, maxD, flags, n)
    n = n or 8
    for k = 0, n - 1 do
      local a0, a1 = k / n * 2 * pi, (k + 1) / n * 2 * pi
      r3d.add_tri(cx, y, cz, cx + cos(a1) * rx, y, cz + sin(a1) * rz, cx + cos(a0) * rx, y, cz + sin(a0) * rz, c, maxD, flags or 1)
    end
  end

  -- ----- Boden, Meer und Ufer -----

  local function groundTex(x, z)      -- Mitte einer Kachel -> Textur
    if x > 332 and z > 296 then return TX.JUNGLE end
    if x > LITTER_BOX.x0 and x < LITTER_BOX.x1 and z > LITTER_BOX.z0 and z < LITTER_BOX.z1 then return TX.LITTER end
    return TX.SAND
  end

  local function flat(x0, z0, x1, z1, y, tex, c, maxD, size)
    if x1 - x0 < 0.05 or z1 - z0 < 0.05 then return end
    size = size or 11
    R3H.addQuadTex(x0, y, z1, x1, y, z1, x1, y, z0, x0, y, z0, c, maxD or 300, 1, tex, (x1 - x0) / size, (z1 - z0) / size)
  end

  local function buildGround()
    local L = LAG
    -- Kacheln so schneiden, dass Lagune und Katzenklo genau auf Kachelgrenzen liegen
    local xs = { WX0, 132, 172, 212, 252, 292, L.x0, 353, 384, L.x1, 454, WX1 }
    local zs = { WZ0, 137.8, 164.9, L.z0, 222, 252, L.z1, 297, 337, 377, 417, WZ1 }
    for i = 1, #xs - 1 do
      for k = 1, #zs - 1 do
        local mx, mz = (xs[i] + xs[i + 1]) / 2, (zs[k] + zs[k + 1]) / 2
        local H = VOLC.HOLE
        if not (mx > L.x0 and mx < L.x1 and mz > L.z0 and mz < L.z1) and not (mx > H.x0 and mx < H.x1 and mz > H.z0 and mz < H.z1) then
          flat(xs[i], zs[k], xs[i + 1], zs[k + 1], 0, groundTex(mx, mz), C.white)
        end
      end
    end
    for x = NX0, WX1 - 1, 36 do for z = WZ1, NZ1 - 1, 33 do flat(x, z, x + 36, z + 33, 0, TX.JUNGLE, C.white) end end
    -- Lagune: vier schraege Ecken, flaches Ufer, Grund
    local c = L.cut
    for _, e in ipairs({ { L.x0, L.z0, 1, 1 }, { L.x1, L.z0, -1, 1 }, { L.x1, L.z1, -1, -1 }, { L.x0, L.z1, 1, -1 } }) do
      r3d.add_tri(e[1], 0, e[2], e[1] + e[3] * c, 0, e[2], e[1], 0, e[2] + e[4] * c, col.sand, 260, 1)
    end
    local function octagon(inset)
      local x0, z0, x1, z1, k = L.x0 + inset, L.z0 + inset, L.x1 - inset, L.z1 - inset, c - inset * 0.586
      return { { x0 + k, z0 }, { x1 - k, z0 }, { x1, z0 + k }, { x1, z1 - k }, { x1 - k, z1 }, { x0 + k, z1 }, { x0, z1 - k }, { x0, z0 + k } }
    end
    local out, inn = octagon(0), octagon(10)
    for i = 1, 8 do
      local j = i % 8 + 1
      local a, b, d, e = out[i], out[j], inn[j], inn[i]
      R3H.addQuadTex(a[1], 0, a[2], b[1], 0, b[2], d[1], SEABED_Y, d[2], e[1], SEABED_Y, e[2], C.white, 260, 1, TX.WET, 3, 1)
    end
    flat(L.x0 + 10, L.z0 + 10, (L.x0 + L.x1) / 2, L.z1 - 10, SEABED_Y, TX.SAND, C.white, 220)
    flat((L.x0 + L.x1) / 2, L.z0 + 10, L.x1 - 10, L.z1 - 10, SEABED_Y, TX.SAND, C.white, 220)
    for i = 0, 34 do                      -- Fundstuecke, reihum auf dem Grund verteilt
      local a, r = i * 2.4, sqrt((i + 0.5) / 35)
      SEALIFE.put(3000 + i, (L.x0 + L.x1) / 2 + cos(a) * r * 33, SEABED_Y, (L.z0 + L.z1) / 2 + sin(a) * r * 31, LAG_HIGH - SEABED_Y)
    end
  end

  --- Meer rundum, dazu der nasse Uferstreifen und der Meeresboden davor. Den Schaum am Ufer malt das Wasser selbst.
  local function buildSea()
    local far = 72
    local function sea(x0, z0, x1, z1)
      local nx, nz = max(1, floor((x1 - x0) / 60 + 0.5)), max(1, floor((z1 - z0) / 60 + 0.5))
      for i = 0, nx - 1 do
        for k = 0, nz - 1 do
          flat(x0 + (x1 - x0) * i / nx, z0 + (z1 - z0) * k / nz, x0 + (x1 - x0) * (i + 1) / nx, z0 + (z1 - z0) * (k + 1) / nz, SEA_Y, TX.SEA, C.white, 300, 20)
        end
      end
    end
    sea(WX0 - far, WZ0 - far, WX0 + 1, NZ1 + far)          -- Westen
    sea(WX0 + 1, WZ0 - far, WX1 + far, WZ0 + 1)            -- Sueden
    sea(WX1 - 1, WZ0 + 1, WX1 + far, NZ1 + far)            -- Osten
    sea(WX0 + 1, WZ1 - 1, NX0 + 1, NZ1 + far)              -- Bucht mit dem Steg
    sea(NX0 + 1, NZ1 - 1, WX1 - 1, NZ1 + far)              -- Norden
    -- Uferlinie im Uhrzeigersinn (von oben), aussen liegt links davon
    local shore = { { WX0, WZ0 }, { WX0, WZ1 }, { NX0, WZ1 }, { NX0, NZ1 }, { WX1, NZ1 }, { WX1, WZ0 } }
    local n = #shore
    local function normal(i)
      local a, b = shore[(i - 1) % n + 1], shore[i % n + 1]
      local dx, dz = b[1] - a[1], b[2] - a[2]
      local l = sqrt(dx * dx + dz * dz)
      return -dz / l, dx / l
    end
    local function corner(i, d)      -- Eckpunkt i um d nach aussen geschoben
      local p, ax, az = shore[(i - 1) % n + 1], normal(i - 1)
      local bx, bz = normal(i)
      return p[1] + (ax + bx) * d, p[2] + (az + bz) * d
    end
    for i = 1, n do
      local ax, az = corner(i, 0); local bx, bz = corner(i + 1, 0)
      local steps = max(1, floor((abs(bx - ax) + abs(bz - az)) / 32 + 0.5))
      local function strip(d0, y0, d1, y1, tex, us, vs)
        local p0x, p0z = corner(i, d0); local p1x, p1z = corner(i + 1, d0)
        local q0x, q0z = corner(i, d1); local q1x, q1z = corner(i + 1, d1)
        for k = 0, steps - 1 do
          local u, v = k / steps, (k + 1) / steps
          R3H.addQuadTex(p0x + (p1x - p0x) * u, y0, p0z + (p1z - p0z) * u, p0x + (p1x - p0x) * v, y0, p0z + (p1z - p0z) * v,
                         q0x + (q1x - q0x) * v, y1, q0z + (q1z - q0z) * v, q0x + (q1x - q0x) * u, y1, q0z + (q1z - q0z) * u, C.white, 260, 1, tex, us, vs)
        end
      end
      strip(0, 0, 8, -1.9, TX.WET, 3, 0.8)
      strip(8, -1.9, 38, -8, TX.SAND, 3, 3)       -- Meeresboden: sichtbar, bis das Wasser zu tief wird
      local len = sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
      for k = 1, floor(len / 5) do
        local d, u = 5 + (k * 37 % 17), (k + 0.4 * sin(k * 5)) / (len / 5 + 1)
        local x0, z0 = corner(i, d); local x1, z1 = corner(i + 1, d)
        local y = (d < 8) and -1.9 * d / 8 or -1.9 - 6.1 * (d - 8) / 30
        SEALIFE.put(i * 200 + k, x0 + (x1 - x0) * u, y, z0 + (z1 - z0) * u, SEA_Y - y)
      end
    end
  end

  -- ----- Fahrbahn -----

  local function buildRoad(segs)
    local surface = {
      [PROM] = { TX.BOARDS, 2 }, [PIER] = { TX.BOARDS, 2 }, [WAVE] = { TX.BOARDS, 2 }, [JUNGLE] = { TX.PATH, 1 },
      [LAGOON] = { TX.TRACK, 1 }, [LITTER] = { TX.TRACK, 1 }, [HOME] = { TX.BOARDS, 2 },
    }
    for i = 1, NUM_SEGS do
      local s0, s1 = segs[i], segs[i % NUM_SEGS + 1]
      if not s0.gap then
        local hw0, hw1, y0, y1 = s0.hw, s1.hw, s0.wy + 0.30, s1.wy + 0.30
        local function a(o) return s0.wx + s0.rx * o, s0.wz + s0.rz * o end
        local function b(o) return s1.wx + s1.rx * o, s1.wz + s1.rz * o end
        local function band(o0, o1, p0, p1, lift, c, maxD, flg, tex, us, vs)      -- quer o0..o1 hinten, p0..p1 vorn
          local x0, z0 = b(p0); local x1, z1 = b(p1); local x2, z2 = a(o1); local x3, z3 = a(o0)
          R3H.addQuadTex(x0, y1 + lift, z0, x1, y1 + lift, z1, x2, y0 + lift, z2, x3, y0 + lift, z3, c, maxD, flg, tex, us, vs)
        end
        if i <= 3 then
          for k = 0, 5 do
            local u, v = -1 + k / 3, -1 + (k + 1) / 3
            band(u * hw0, v * hw0, u * hw1, v * hw1, 0, ((k + i) % 2 == 0) and col.white or col.dark, 220, 1)
          end
        else
          local f = surface[s0.zone]
          band(-hw0, hw0, -hw1, hw1, 0, C.white, 220, 1, f[1], f[2], 0.5)
        end
        -- Randsteine: in Kurven breit und bunt, sonst eine schmale Kante
        local curvy = abs(s0.dYaw) > 0.022 or s0.kickBase ~= nil or s0.pier
        local cw, ch = curvy and 1.0 or 0.5, curvy and 0.16 or 0.06
        local kc = kerb(s0.zone, floor(i / 2) % 2 == 0)
        for side = -1, 1, 2 do
          local x0, z0 = b(side * hw1); local x1, z1 = b(side * (hw1 + cw))
          local x2, z2 = a(side * (hw0 + cw)); local x3, z3 = a(side * hw0)
          r3d.add_quad(x0, y1, z0, x1, y1 + ch, z1, x2, y0 + ch, z2, x3, y0, z3, kc, 140, 1)
        end
        -- Turbo und Pfuetze
        if s0.boost or s0.launchBoost or s0.puddle then
          local ln = s0.boost and s0.boostLane or s0.puddle and s0.puddleLane or 0
          local half = s0.launchBoost and 0.72 or 0.36
          if not (s0.puddle and G.SHAPES.puddle(s0, s1, ln, y0 - s0.wy + 0.11, 175, { slot = not s0.pee and TX.PUDDLE or nil, col = col.pee, rim = gfx.rgb(134, 92, 52), hole = not s0.pee })) then
          band((ln - half) * hw0, (ln + half) * hw0, (ln - half) * hw1, (ln + half) * hw1, 0.11, s0.puddle and (s0.pee and col.pee or C.white) or C.white,
               175, s0.puddle and 1 or 3, s0.puddle and (not s0.pee and TX.FOAM or 0) or TX.TURBO, 1, 1)
          end
        end
      end
    end
  end

  -- ----- Steg -----

  --- Pfaehle, Dicke und Seilgelaender. Gelaender steht dort, wo seg.wallL/wallR gesetzt ist.
  local function buildPier(segs, a, b)
    G.VERGE.deck(segs, a, b, { thick = 0.9, col = col.wood, under = col.woodDk, curbH = 0.16, use = function(s) return s.pier end })
    local function rail(s, side) return s.pier and ((side < 0) and s.wallL or (side > 0) and s.wallR) and true or false end
    for i = a, b do
      local s, q = segs[i], segs[i + 1]
      for side = -1, 1, 2 do
        -- alle 5 Stuecke ein Pfahl, dazu einer, wo das Gelaender beginnt oder endet
        if s.pier and (i % 5 == 0 or rail(s, side) ~= rail(segs[i - 1], side)) then
          local x, z = beside(s, side, 1.0)
          r3d.add_box(x - 0.42, SEABED_Y, z - 0.42, x + 0.42, s.wy + 1.9, z + 0.42, col.cream, col.woodDk, col.wood, col.woodDk, 170, 61, 0)
        end
      end
      for side = -1, 1, 2 do
        if rail(s, side) then
          local x0, z0 = beside(s, side, 1.0); local x1, z1 = beside(q, side, 1.0)
          r3d.add_quad(x1, q.wy + 1.66, z1, x0, s.wy + 1.66, z0, x0, s.wy + 1.44, z0, x1, q.wy + 1.44, z1, col.rope, 130, 1)
        end
      end
    end
  end

  -- ----- Vulkan -----

  SEALIFE = game.load_module("tracks/track12_sealife.lua")(G, S12, { SEA_Y = SEA_Y })
  VOLC = game.load_module("tracks/track12_volcano.lua")(G, S12, { col = col, TX = TX, segAt = segAt, disc = disc, BRIDGE_A = BRIDGE_A, BRIDGE_B = BRIDGE_B })
  S12.volcano = VOLC

  --- Lavafluss vom Fuss des Vulkans bis ins Meer, die Strecke fuehrt auf einer Bruecke darueber.
  local function buildLavaRiver(segs)
    local z = segs[segAt((BRIDGE_A + BRIDGE_B) / 2)].wz
    S12.lavaZ = z
    local pts = { { 355, VOLC.z - 28 }, { 374, z + 8 }, { 396, z + 2 }, { 420, z }, { 446, z }, { 470, z - 4 }, { WX1 + 4, z - 8 } }
    for i = 1, #pts - 1 do
      local p, q = pts[i], pts[i + 1]
      R3H.addQuadTex(q[1], 0.16, q[2] - 3.2, q[1], 0.16, q[2] + 3.2, p[1], 0.16, p[2] + 3.2, p[1], 0.16, p[2] - 3.2, C.white, 260, 3, TX.LAVA, 1, 2)
      for s = -1, 1, 2 do
        r3d.add_quad(q[1], 0.30, q[2] + s * 3.0, q[1], 0.10, q[2] + s * 4.6, p[1], 0.10, p[2] + s * 4.6, p[1], 0.30, p[2] + s * 3.0, col.stoneDk, 200, 1)
      end
    end
  end

  -- ----- Gebaeude und Tore -----

  --- Buntes Badehaeuschen mit Satteldach, Tuer zur Promenade (Westseite)
  local function bathingHut(x, z, k)
    local w, d, h = 3.4, 3.2, 6.2
    local c, r = col.seat[k % #col.seat + 1], col.roof[k % #col.roof + 1]
    r3d.add_box(x - w, 0, z - d, x + w, h, z + d, c, c, c, c, 260, 61, 0)
    for k2 = 0, 2 do                -- weisse Streifen vorn und an der Seite, die man beim Anfahren sieht
      local o = -d + 0.55 + k2 * 2.2
      if k2 ~= 1 then r3d.add_quad(x - w - 0.06, h, z + o, x - w - 0.06, h, z + o + 0.9, x - w - 0.06, 0, z + o + 0.9, x - w - 0.06, 0, z + o, col.white, 170, 1) end
      r3d.add_quad(x - w + 0.7 + k2 * 2.2, h, z - d - 0.06, x - w + 1.7 + k2 * 2.2, h, z - d - 0.06, x - w + 1.7 + k2 * 2.2, 0, z - d - 0.06, x - w + 0.7 + k2 * 2.2, 0, z - d - 0.06, col.white, 170, 1)
    end
    r3d.add_box(x - w - 0.12, 0, z - 1.2, x - w, 4.6, z + 1.2, col.white, col.white, col.white, col.white, 150, 61, 0)
    r3d.add_box(x - w - 0.22, 1.9, z + 0.6, x - w - 0.1, 2.4, z + 0.9, col.dark, col.dark, col.dark, col.dark, 90, 61, 0)
    local top, e = h + 3.0, 0.7
    for s = -1, 1, 2 do
      r3d.add_quad(x - w - e, top, z, x + w + e, top, z, x + w + e, h - 0.5, z + s * (d + e), x - w - e, h - 0.5, z + s * (d + e), r, 220, 1)
      r3d.add_tri(x + s * w, h, z - d, x + s * w, top - 0.2, z, x + s * w, h, z + d, c, 220, 1)
    end
    G.NIGHT.lamp(x - w - 0.5, 5.4, z, "warm", 0.9, 10)
  end

  local function startGate(segs, solid)
    local s = segs[segAt(1.4)]
    for side = -1, 1, 2 do         -- zwei riesige Surfbretter
      local c, stripe = (side < 0) and col.turq or C.red, col.white
      local P = { { 0.0, 1.0 }, { 4, 1.7 }, { 9, 1.7 }, { 12.4, 1.1 }, { 14.2, 0.1 } }
      local mid = side * (s.hw + 2.6)
      for k = 1, #P - 1 do
        local p, q = P[k], P[k + 1]
        for face = -1, 1, 2 do
          local f = face * 0.35
          local function v(o) return s.wx + s.rx * (mid + o) + s.tx * f, s.wz + s.rz * (mid + o) + s.tz * f end
          local x0, z0 = v(-q[2]); local x1, z1 = v(q[2]); local x2, z2 = v(p[2]); local x3, z3 = v(-p[2])
          r3d.add_quad(x0, q[1], z0, x1, q[1], z1, x2, p[1], z2, x3, p[1], z3, (k == 2) and stripe or c, 280, 1)
        end
        for e = -1, 1, 2 do         -- Kante
          local ox, oz = s.rx, s.rz
          local x0, z0 = s.wx + ox * (mid + e * q[2]), s.wz + oz * (mid + e * q[2])
          local x1, z1 = s.wx + ox * (mid + e * p[2]), s.wz + oz * (mid + e * p[2])
          r3d.add_quad(x0 - s.tx * 0.35, q[1], z0 - s.tz * 0.35, x0 + s.tx * 0.35, q[1], z0 + s.tz * 0.35,
                       x1 + s.tx * 0.35, p[1], z1 + s.tz * 0.35, x1 - s.tx * 0.35, p[1], z1 - s.tz * 0.35, stripe, 200, 1)
        end
      end
      solid(s.wx + s.rx * mid, s.wz + s.rz * mid, 1.6, 14)
    end
    R3H.addProp(R3H.spr.s12Banner, s.wx, 8.6, s.wz, 3.6, 280, false)
  end

  --- Riesiger Katzen-Tiki: Man faehrt durch sein Maul in den Dschungel.
  local function tikiGate(segs, solid)
    local s = segs[segAt(TIKI_CP)]
    local w, top = s.hw + 1.6, 9.6
    for side = -1, 1, 2 do
      local lx, lz = s.wx + s.rx * side * (w + 1.7), s.wz + s.rz * side * (w + 1.7)
      if G.SHAPES.active() then     -- runde Staemme mit geschnitzten, bemalten Ringen
        G.SHAPES.pillar(lx, lz, -0.2, top, 1.75, col.wood, col.woodDk, 260)
        for k, c in ipairs({ C.red, C.gold, col.turq }) do G.SHAPES.pillar(lx, lz, 0.5 + k * 1.1, 1.3 + k * 1.1, 1.92, c, c, 200) end
      else
        obox(s, side * w, side * (w + 3.4), -0.2, top, 1.7, col.wood, col.woodDk)
      end
      solid(s.wx + s.rx * side * (w + 1.7), s.wz + s.rz * side * (w + 1.7), 1.9, top)
      -- Ohr
      local function e(o, l) return s.wx + s.rx * o + s.tx * l, s.wz + s.rz * o + s.tz * l end
      local x0, z0 = e(side * (w + 3.2), 0); local x1, z1 = e(side * (w - 1.4), 0); local x2, z2 = e(side * (w + 1.8), 0)
      r3d.add_tri(x0, top + 6.6, z0, x1, top + 6.6, z1, x2, top + 12.0, z2, col.woodDk, 280, 1)
    end
    obox(s, -(w + 3.4), w + 3.4, top, top + 7.0, 1.7, col.wood, col.woodDk)
    for face = -1, 1, 2 do
      local l = face * 1.78
      local function p(o, y, extra) return s.wx + s.rx * o + s.tx * (l + face * (extra or 0)), y, s.wz + s.rz * o + s.tz * (l + face * (extra or 0)) end
      local function rect(o0, y0, o1, y1, c, extra)
        local ax, ay, az = p(o0, y1, extra); local bx, by, bz = p(o1, y1, extra); local cx, cy, cz = p(o1, y0, extra); local dx, dy, dz = p(o0, y0, extra)
        r3d.add_quad(ax, ay, az, bx, by, bz, cx, cy, cz, dx, dy, dz, c, 260, 1)
      end
      for side = -1, 1, 2 do
        rect(side * 4.6 - 1.7, top + 2.4, side * 4.6 + 1.7, top + 5.6, col.white)
        rect(side * 4.4 - 0.6, top + 2.6, side * 4.4 + 0.6, top + 5.0, col.dark, 0.08)
        local ax, ay, az = p(side * 2.2, top + 5.7, 0.1); local bx, by, bz = p(side * 6.8, top + 6.7, 0.1)
        local cx, cy, cz = p(side * 6.8, top + 5.8, 0.1); local dx, dy, dz = p(side * 2.2, top + 4.9, 0.1)
        r3d.add_quad(ax, ay, az, bx, by, bz, cx, cy, cz, dx, dy, dz, col.woodDk, 260, 1)
      end
      for side = -1, 1, 2 do
        local x, y, z = p(side * 4.4, top + 3.8, 0.5)
        G.NIGHT.lamp(x, y, z, "firefly", 2.6, face < 0 and 12 or nil, "fire", 0)
      end
      rect(-1.0, top + 1.2, 1.0, top + 2.6, C.red)
      for k = -4, 4 do                -- Zaehne
        local ax, ay, az = p(k * 1.7 - 0.7, top); local bx, by, bz = p(k * 1.7 + 0.7, top); local cx, cy, cz = p(k * 1.7, top - 1.4)
        r3d.add_tri(ax, ay, az, bx, by, bz, cx, cy, cz, col.white, 200, 1)
      end
    end
  end

  --- Rand der Riesen-Katzentoilette, aussen herum
  local function litterRim()
    local B = LITTER_BOX
    local function rim(x0, z0, x1, z1)
      r3d.add_box(x0, -0.1, z0, x1, 4.4, z1, col.white, col.turq, col.turqDk, col.turqDk, 240, 61, 0)
      r3d.add_box(x0 - 0.7, 4.4, z0 - 0.7, x1 + 0.7, 5.4, z1 + 0.7, col.white, col.turq, col.turq, col.turqDk, 240, 61, 0)
    end
    for _, p in ipairs({ { B.x0, B.x0 + 30 }, { B.x0 + 30, B.x0 + 60 }, { B.x0 + 60, B.x0 + 90 }, { B.x0 + 90, B.x1 } }) do rim(p[1], B.z1 - 2.4, p[2], B.z1) end
    for z = 172, B.z1 - 6, 30.6 do rim(B.x0, z, B.x0 + 2.4, min(z + 30.6, B.z1 - 2.4)) end
    rim(B.x1 - 2.4, 262, B.x1, B.z1 - 2.4)
  end

  -- ----- Sandburg -----

  local function buildCastle(rt)
    local spr = R3H.spr
    local function tower(x, z, r, h)
      G.SHAPES.boxTex("tower", nil, x - r, 0, z - r, x + r, h, z + r, col.sand, C.white, C.white, col.sandDk, 230, 61, 0, 0, TX.CASTLE, 0.10)
      for _, e in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do      -- Zinnen
        local cx, cz, m = x + e[1] * r * 0.72, z + e[2] * r * 0.72, r * 0.34
        r3d.add_box(cx - m, h, cz - m, cx + m, h + r * 0.75, cz + m, col.sand, col.sandDk, col.sand, col.sandDk, 190, 61, 0)
      end
    end
    local function flag(x, y, z, c)
      r3d.add_box(x - 0.12, y, z - 0.12, x + 0.12, y + 4.2, z + 0.12, col.white, col.white, col.white, col.white, 200, 61, 0)
      r3d.add_tri(x, y + 4.2, z, x + 2.8, y + 3.4, z + 0.8, x, y + 2.5, z, c, 200, 1)
    end
    for n, i in ipairs({ rt.gate, rt.gate + 9, rt.gate + 18 }) do
      local s = rt.segs[i]
      for side = -1, 1, 2 do
        local o = side * (rt.hw + 3.6)
        local x, z, h = s.wx + s.rx * o, s.wz + s.rz * o, (n == 1) and 9.5 or 7.0
        if s.apart > 7.5 then
          tower(x, z, 2.4, h)
          if n ~= 2 then flag(x, h + 0.2, z, (side < 0) and C.red or col.turqDk) end
        end
      end
    end
    local x, z = besideAt(38.6, -1, 9.5)
    R3H.addProp(spr.s12Castle, x, 0, z, 5.0, 160, false)
  end

  -- ----- Walruecken -----

  local function buildWhales(rt)
    S12.whales = {}
    for n = 2, #rt.pads - 1 do
      local p = rt.pads[n]
      local m, lx0, lz0, rx0, rz0, ly = 6, nil, nil, nil, nil, nil
      for j = 0, m do          -- flacher, blauer Ruecken: darauf wird gelandet
        local u = j / m
        local x, y, z, _, _, _, rx, rz = G.ROUTES.eval(rt, p[1] + (p[2] - p[1]) * u, 0)
        local w = 3.6 * sqrt(max(0.05, 1 - abs(2 * u - 1) ^ 3))
        local lx, lz, qx, qz = x - rx * w, z - rz * w, x + rx * w, z + rz * w
        if j > 0 then
          r3d.add_quad(lx, y + 0.34, lz, qx, y + 0.34, qz, rx0, ly + 0.34, rz0, lx0, ly + 0.34, lz0, (j % 2 == 0) and gfx.rgb(92, 152, 226) or gfx.rgb(80, 138, 214), 200, 1)
        end
        lx0, lz0, rx0, rz0, ly = lx, lz, qx, qz, y
      end
      local x, y, z, tx, _, tz = G.ROUTES.eval(rt, (p[1] + p[2]) / 2, 0)
      if r3d.add_mesh and G.M3.id.whale then r3d.add_mesh(G.M3.id.whale, x, y + 0.22, z, math.atan(tx, tz), 6.4, 230) end
      S12.whales[#S12.whales + 1] = { x = x - tx * 5.4, y = y + 0.4, z = z - tz * 5.4, ph = n * 1.3 }
    end
  end

  ---------------------------------------------------------------------------
  -- 4. Streckenbau
  ---------------------------------------------------------------------------
  local function buildSegments()
    local segs = {}
    G.segs, G.boxRespawn, G.vacuums, G.dynObs = segs, {}, {}, {}
    for i = 1, NUM_SEGS do
      local f = (i - 1) / NUM_SEGS * NCP
      local idx = floor(f)
      local t, cpf = f - idx, f + 1
      local p0, p1, p2, p3 = CPS[(idx - 1) % NCP + 1], CPS[idx % NCP + 1], CPS[(idx + 1) % NCP + 1], CPS[(idx + 2) % NCP + 1]
      local zone = zoneOf(cpf)
      segs[i] = {
        wx = catmull(p0, p1, p2, p3, t, 1), wy = roadY(cpf), wz = catmull(p0, p1, p2, p3, t, 2), hw = ZONE_HW[zone],
        tx = 0, ty = 0, tz = 1, rx = 1, rz = 0, yaw = 0, ds = 3.0, dYaw = 0, curve = 0, y = 0, propL = 0, propR = 0,
        boost = false, boostLane = 0, puddle = false, puddleLane = 0, jumpRamp = false, rampLane = 0, glide = false, gap = false,
        jumpId = nil, launchBoost = false, hasBoxes = false, zone = zone, tunnel = 0, cpf = cpf, solidGround = true,
        pier = cpf >= 10.95 and cpf <= KICK_LIP + 0.1,
      }
    end
    range(KICK_LIP + 0.05, GAP_END, function(s) s.glide, s.gap, s.jumpId, s.solidGround = true, true, 1, false end)
    local Kicker = game.load_module("tracks/jump_kicker.lua")
    local kick = Kicker.shape(segs, NUM_SEGS, { start = segAt(KICK_START), lip = segAt(KICK_LIP), height = 3.4, fade = 8, jumpId = 1 })
    for i = 1, NUM_SEGS do
      local a, b = segs[i], segs[i % NUM_SEGS + 1]
      local dx, dy, dz = b.wx - a.wx, b.wy - a.wy, b.wz - a.wz
      local len, h = max(0.001, sqrt(dx * dx + dy * dy + dz * dz)), max(0.001, sqrt(dx * dx + dz * dz))
      a.ds, a.tx, a.ty, a.tz, a.rx, a.rz = len, dx / len, dy / len, dz / len, dz / h, -dx / h
      a.yaw, a.y = math.atan(dx, dz), a.wy * 25.0
    end
    for i = 1, NUM_SEGS do
      local d = (segs[i % NUM_SEGS + 1].yaw - segs[i].yaw + pi) % (2 * pi) - pi
      segs[i].dYaw, segs[i].curve = d, G.clamp(d * 24.0, -4.4, 4.4)
    end
    return segs, Kicker, kick
  end

  local function addFeatures(segs)
    R3H.jumps = { [1] = { respawnSeg = segAt(16.3), minSpd = 0.0, landHalfX = 1.30, missTxt = "PLATSCH! ZURUECK VOR DIE WELLE!" } }
    G.boxSegs = {}
    for _, cp in ipairs({ 3.2, 8.7, 12.4, 15.4, 22.2, 28.2, 32.4, 37.6, 41.0, 44.0 }) do
      local i = segAt(cp)
      G.boxSegs[#G.boxSegs + 1] = i
      segs[i].hasBoxes = true
    end
    for _, b in ipairs({ { 4.6, -0.35 }, { 4.75, -0.35 }, { 13.6, 0.3 }, { 24.4, 0 }, { 27.2, -0.3 }, { 30.6, 0.35 }, { 34.2, -0.3 }, { 40.2, 0.35 }, { 43.4, -0.3 } }) do
      local s = segs[segAt(b[1])]
      s.boost, s.boostLane = true, b[2]
    end
    for _, d in ipairs({ { 7.4, -0.35 }, { 33.2, 0.35 }, { 38.8, 0.30, true } }) do      -- die letzte ist keine Meerwasserpfuetze
      local s = segs[segAt(d[1])]
      s.puddle, s.puddleLane, s.pee = true, d[2], d[3]
    end
    -- Gelaender: am Steg in den Aussenkurven, an der Lavabruecke beidseits
    range(10.95, 12.0, function(s) s.wallL = 1.05 end)
    range(12.0, 13.6, function(s) s.wallL = 1.05 end)
    range(14.2, 15.6, function(s) s.wallR = 1.05 end)
    range(BRIDGE_A, BRIDGE_B, function(s) s.wallL, s.wallR, s.bridge = 1.05, 1.05, true end)
    -- Schatten des Karts liegt beim Flug auf dem Wasser
    for i = 1, NUM_SEGS do if segs[i].gap then segs[i].shadowY = SEA_Y + 0.2 end end
  end

  local function addRoutes(segs)
    local function off(cp, side, d)     -- Punkt neben der Hauptstrecke, Hoehe wie dort
      local s = segs[segAt(cp)]
      return { s.wx + s.rx * side * d, s.wz + s.rz * side * d, roadY(cp) }
    end
    S12.fries = G.ROUTES.add({
      name = "Pommesbude", paws = 2, from = segAt(5.0), to = segAt(9.7), side = -1, hw = 3.7, task = "pfand", gate = segAt(5.0) + 12,
      pts = { { 124.0, 318 }, { 122.5, 346 }, { 122.5, 374 }, { 124.5, 400 } },
      boosts = { segAt(5.0) + 17, segAt(5.0) + 30 }, endBoost = 1.2,
      doneTxt = "MOEWE ZUFRIEDEN! GUTEN FLUG!", winTxt = "ALLES GEKLAUT UND ENTKOMMEN!",
    })
    do    -- Wale neben der Schanze: Steg - Wasser - Ruecken - Wasser ... - Insel
      local a, b, L = segAt(16.6), segAt(21.4), G.SEG_LEN
      local z0, z1, wa = a * L, (b - 1) * L, segAt(KICK_LIP) * L
      local pads = { { z0, wa } }
      S12.whaleRoute = G.ROUTES.add({
        name = "Walruecken", paws = 3, from = a, to = b, back = segAt(KICK_START) - 4, side = -1, hw = 3.4, pads = pads,
        pts = { off(17.4, -1, 12.5), off(18.5, -1, 14), off(19.7, -1, 14), off(20.7, -1, 12.5) },
        boosts = { segAt(17.1), segAt(19.1), segAt(20.9) }, endBoost = 2.0,
        winTxt = "WAL-ZER GETANZT!", missTxt = "BLUBB! DER WAL HAT GENIEST!",
      })
      -- Das Wasser endet am Ufer der Insel (NX0), lange vor dem Ende der Flugphase (GAP_END). Bis dorthin gerechnet
      -- laege der letzte Wal auf dem Strand, und der Sand dahinter gaelte noch als Wasser.
      local wb = wa
      while wb < z1 do
        local xl, xr = G.ROUTES.eval(S12.whaleRoute, wb, -1), G.ROUTES.eval(S12.whaleRoute, wb, 1)
        if max(xl, xr) >= NX0 - SHORE_DRY then break end
        wb = wb + 0.05 * L
      end
      local n, gap = 3, 1.2 * L
      local back = (wb - wa - gap * (n + 1)) / n
      for k = 0, n - 1 do
        local s0 = wa + gap + k * (back + gap)
        pads[#pads + 1] = { s0, s0 + back }
      end
      pads[#pads + 1] = { wb, z1 }
    end
    S12.bank = G.ROUTES.add({
      name = "Sandbank", paws = 2, from = segAt(27.55), to = segAt(36.0), side = 1, hw = 3.7, walls = true, open = false,
      shutter = segAt(27.55) + 14, gore = 3,
      pts = { { 434, 268, 0 }, { 419, 254, 0 }, { 402, 245, -0.95 }, { 370, 232, -0.95 }, { 337, 222, -0.95 }, { 322, 219, 0 } },
      winTxt = "TROCKENEN FUSSES DURCHS MEER!",
    })
    S12.castle = G.ROUTES.add({
      name = "Sandburg", paws = 2, from = segAt(35.6), to = segAt(41.7), side = -1, hw = 4.0, walls = true, task = "miau", gate = segAt(35.6) + 18,
      pts = { { 288, 224 }, { 269, 215 }, { 252, 199 }, { 236, 182 }, { 221, 167 } },
      boosts = { segAt(35.6) + 26, segAt(35.6) + 42 }, winTxt = "DIE BURG GEHOERT DIR!",
    })
  end

  local function paintRoutes()
    local P = G.ROUTES.paint
    P(S12.fries, { col = C.white, tex = TX.BOARDS, edge = C.red, edge2 = col.white, turbo = TX.TURBO })
    P(S12.whaleRoute, { col = C.white, tex = TX.BOARDS, edge = col.wood, edge2 = col.rope, thick = 0.9, side = col.wood, turbo = TX.TURBO })
    P(S12.bank, { col = C.white, tex = TX.TRACK, edge = col.sandDk, edge2 = col.shell, skirt = col.sandDk, wall = { h = 0.9, col = C.white, tex = TX.WET }, turbo = TX.TURBO })
    P(S12.castle, { col = C.white, tex = TX.TRACK, edge = col.sandDk, edge2 = col.turq, wall = { h = 3.6, col = C.white, tex = TX.CASTLE, thick = 1.0 }, turbo = TX.TURBO })
  end

  --- Alles, was herumsteht, liegt, sonnt und zuschaut. S12.crowd huepft (drawDecorWorld).
  local function dress(segs, solid)
    local spr, full = R3H.spr, G.detail3d >= 2
    S12.crowd = {}
    local function crowd(key, x, z, h, style, ph, y) 
      S12.crowd[#S12.crowd + 1] = { spr = spr[key], x = x, y = y or 0, z = z, h = h, style = style, ph = ph or x }
      if style == "dance" then G.NIGHT.stick(x, (y or 0) + h + 0.5, z, ph or x) end
    end
    local seed = 11
    local function rnd() seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648 end
    local function clear(x, z, r)       -- genug Abstand zu Strecke, Abkuerzungen, Lagune, Vulkan und Lava?
      for i = 1, NUM_SEGS, 3 do
        local s = segs[i]
        if (x - s.wx) ^ 2 + (z - s.wz) ^ 2 < (s.hw + r) ^ 2 then return false end
      end
      if G.ROUTES.crosses(x, z, x, z, 0, 0, r * 0.6) then return false end
      if x > LAG.x0 - 3 and x < LAG.x1 + 3 and z > LAG.z0 - 3 and z < LAG.z1 + 3 then return false end
      if (x - VOLC.x) ^ 2 + (z - VOLC.z) ^ 2 < (VOLC.r + 4) ^ 2 then return false end
      if x > 345 and abs(z - S12.lavaZ) < 13 then return false end
      return true
    end
    -- Nah an der Strecke stehen auf starken Geraeten echte 3D-Palmen, sonst gemalte. near = true: immer 3D;
    -- Zahl: 3D, wenn die Strecke naeher ist als so viele Welteinheiten (nur bei grosser Sichtweite).
    -- Ist im Renderer kein Platz mehr, bleibt die gemalte.
    local function palm(x, z, h, near)
      local mesh = full and G.M3.id.palm and r3d.add_mesh
      local function tree(yaw) return r3d.add_mesh(G.M3.id.palm, x, 0, z, yaw, h * 1.12, 300) ~= false end
      if near == true and mesh then
        if not tree(rnd() * 6.28) then R3H.addProp(spr.s12PalmA, x, 0, z, h, 300, false) end
        solid(x, z, 0.8, h, true)
        return
      end
      local pic, flip = rnd() < 0.5 and spr.s12PalmA or spr.s12PalmB, rnd()
      if near and near ~= true and mesh and (G.view or 1) > 1 and not clear(x, z, near) and tree(flip * 6.28) then
        solid(x, z, max(0.7, h * 0.11), h)
      else
        R3H.addProp(pic, x, 0, z, h, 300, flip < 0.5)
      end
    end

    -- Promenade rechts: Badehaeuschen, dazwischen Palmen; Eisbude am Ende der Reihe
    local k = 0
    for z = 188, 284, 12 do
      if k == 4 then R3H.addProp(spr.s12Ice, 146, 0, z, 9.5, 260, false); solid(146, z, 3.4, 8); G.NIGHT.stall(146, 0, z, 9.5)
      else bathingHut(147.5 + (k % 2) * 1.2, z, k) end
      k = k + 1
    end
    for z = 194, 290, 24 do palm(154, z, 14 + rnd() * 3, false) end
    for z = 178, 300, 30 do palm(116.5, z, 13 + rnd() * 2, true) end
    -- Pommesbude auf der Insel zwischen Strecke und Schleichweg
    R3H.addProp(spr.s12Fries, 137, 0, 352, 10, 260, false); solid(137, 352, 3.2, 8)
    G.NIGHT.stall(137, 0, 352, 10)
    palm(135, 372, 13, true)
    R3H.addProp(spr.s12Boards, 135.5, 0, 336, 6.4, 170, false)

    -- Strand links: Sonnenschirme, Liegestuehle, Volleyball, Buddler
    local rows, step = { "s12SunA", "s12Deck", "s12SunB", "s12Castle", "s12SunC" }, full and 13 or 21
    k = 0
    for z = 108, 440, step do
      k = k + 1
      local x = 101 + (k % 3) * 4.5
      if not (z > 224 and z < 262) and clear(x, z, 4) then
        R3H.addProp(spr[rows[k % #rows + 1]], x, 0, z, 5.2, 190, k % 2 == 0)
        if full and k % 3 == 0 and r3d.add_mesh then r3d.add_mesh((k % 2 == 0) and G.M3.id.parasolA or G.M3.id.parasolB, 98, 0, z + 5, k, 6.2, 220) end
      end
    end
    S12.volley = { x = 107, z0 = 234, z1 = 252 }
    crowd("s12VolleyA", 107, 234, 4.4, "volley", 0); crowd("s12VolleyB", 107, 252, 4.4, "volley", pi)
    r3d.add_box(101, 0, 242.85, 101.4, 4.6, 243.15, col.white, col.white, col.white, col.white, 150, 61, 0)
    r3d.add_box(112.6, 0, 242.85, 113, 4.6, 243.15, col.white, col.white, col.white, col.white, 150, 61, 0)
    for y = 0, 2 do r3d.add_quad(101.2, 4.4 - y * 0.8, 243, 112.8, 4.4 - y * 0.8, 243, 112.8, 4.15 - y * 0.8, 243, 101.2, 4.15 - y * 0.8, 243, (y == 0) and C.red or col.white, 130, 1) end
    -- Fans an der Start-Ziel-Geraden
    for n = 0, full and 7 or 4 do
      crowd(({ "conga", "s12DanceB", "s12DanceC" })[n % 3 + 1], 118.6 - (n % 2) * 1.8, 168 + n * (full and 7 or 11), 3.8, "dance", n * 1.3)
    end

    -- Zuschauer auf dem Wasser und an der Schanze
    S12.surf = { { x = 74, z = 300, spr = spr.s12Surfer, h = 5.4 }, { x = 68, z = 210, spr = spr.s12Surfer, h = 5.4 }, { x = 330, z = 468, spr = spr.s12Surfer, h = 5.4 } }
    S12.float = { { x = 200, z = 470, spr = spr.s12Flamingo, h = 4.4 }, { x = 252, z = 512, spr = spr.s12Flamingo, h = 4.4 }, { x = 160, z = 524, spr = spr.s12Boat, h = 13 },
                  { x = 290, z = 552, spr = spr.s12Boat, h = 13 }, { x = 38, z = 260, spr = spr.s12Boat, h = 13 }, { x = 228, z = 540, spr = spr.s12Whale, h = 11, spout = true },
                  { x = 46, z = 380, spr = spr.s12Whale, h = 11, spout = true }, { x = 420, z = 66, spr = spr.s12Boat, h = 13 } }

    -- Schilder, jeweils vor dem Abschnitt
    local function sign(key, cp, side) local x, z = besideAt(cp, side, 4.4); R3H.addProp(spr[key], x, 0, z, 4.6, 200, false) end
    sign("s12SignPier", 9.6, 1); sign("s12SignJungle", 21.3, -1); sign("s12SignLagoon", 27.2, 1); sign("s12SignLitter", 34.9, -1)

    -- Dschungel: dicht bewachsen. Ueber den Tikis brennt nachts eine Fackel.
    local function tiki(x, z)
      R3H.addProp(spr.s12Tiki, x, 0, z, 8.5, 220, false)
      G.NIGHT.lamp(x, 9.0, z, "fire", 2.0, 13, "fire", x)
    end
    local gap = full and 13 or 20
    for x = 336, WX1 - 8, gap do
      for z = 292, NZ1 - 8, gap do
        local px, pz = x + (rnd() - 0.5) * 9, z + (rnd() - 0.5) * 9
        if (pz < WZ1 - 6 or px > NX0 + 8) and clear(px, pz, 6.5) then
          local r = rnd()
          if r < 0.34 then palm(px, pz, 13 + rnd() * 6, (full and clear(px, pz, 9) == false) or 24)
          elseif r < 0.62 then R3H.addProp(spr.s12Fern, px, 0, pz, 3.4 + rnd(), 170, rnd() < 0.5)
          elseif r < 0.84 then R3H.addProp(spr.s12Hibiscus, px, 0, pz, 3.6 + rnd(), 170, rnd() < 0.5)
          elseif r < 0.92 then tiki(px, pz)
          end
        end
      end
    end
    for _, t in ipairs({ { 23.9, 1 }, { 24.8, -1 }, { 27.6, 1 }, { 28.2, -1 } }) do
      local x, z = besideAt(t[1], t[2], 7.5)
      tiki(x, z)
    end

    -- Rund um Lagune und im Inselinneren: Palmen, Badende
    for n = 0, full and 15 or 8 do
      local a = n * 2 * pi / (full and 16 or 9) + 0.2
      local x, z = 369 + cos(a) * 57, 237 + sin(a) * 54
      if clear(x, z, 4) then
        if n % 3 == 1 then R3H.addProp(spr[(n % 2 == 0) and "s12SunB" or "s12SunC"], x, 0, z, 5.0, 180, n % 2 == 0)
        else palm(x, z, 12 + rnd() * 4, true) end
      end
    end
    for x = 170, 330, full and 26 or 44 do
      for z = 308, 440, full and 26 or 44 do
        local px, pz = x + rnd() * 14, z + rnd() * 12
        if clear(px, pz, 8) then
          if rnd() < 0.6 then palm(px, pz, 13 + rnd() * 5, 42) else R3H.addProp(spr.s12Hibiscus, px, 0, pz, 3.8, 180, rnd() < 0.5) end
        end
      end
    end
    -- Aussenseite der Lagune: ein zweiter Badestrand, damit auch hier etwas los ist
    local lie = { "s12SunB", "s12Boards", "s12SunC", "s12Deck", "s12SunA", "s12Castle" }
    k = 0
    for cp = 29.2, 35.4, full and 0.45 or 0.75 do
      k = k + 1
      local x, z = besideAt(cp, -1, 5.5 + (k % 3) * 5)
      if x < WX1 - 4 and z > WZ0 + 4 and clear(x, z, 3.5) then
        if k % 3 == 1 then palm(x, z, 13 + rnd() * 3, true)
        else R3H.addProp(spr[lie[k % #lie + 1]], x, 0, z, 5.2, 190, k % 2 == 0) end
      end
      if k % 4 == 0 then
        x, z = besideAt(cp, -1, 3.4)
        crowd(({ "conga", "s12DanceB", "s12DanceC" })[k % 3 + 1], x, z, 3.8, "dance", k)
      end
    end

    -- Katzenklo: Schaufeln, Haeufchen, begeisterte Buddler
    for _, h in ipairs({ { 37.4, 1, 6 }, { 39.0, 1, 7 }, { 39.7, -1, 5.5 }, { 40.8, 1, 8 }, { 42.0, 1, 6 }, { 38.0, 1, 15 } }) do
      local x, z = besideAt(h[1], h[2], h[3])
      if clear(x, z, 2.5) then R3H.addProp(spr.s12Heap, x, 0, z, 3.4, 170, false) end
    end
    for _, h in ipairs({ { 38.4, 1, 12, 15 }, { 40.4, 1, 14, 17 } }) do
      local x, z = besideAt(h[1], h[2], h[3])
      if clear(x, z, 3) then R3H.addProp(spr.s12Scoop, x, -0.4, z, h[4], 260, false) end
    end
    S12.diggers = {}
    for n, h in ipairs({ { 37.8, 1, 9 }, { 39.4, 1, 13 }, { 41.3, 1, 8 }, { 36.4, 1, 10 }, { 40.0, -1, 8 } }) do
      local x, z = besideAt(h[1], h[2], h[3])
      if clear(x, z, 3) then
        crowd("s12Digger", x, z, 4.0, "dig", n * 1.7)
        S12.diggers[#S12.diggers + 1] = { x = x, z = z, ph = n * 1.7 }
      end
    end

    -- Zielkurve: Leuchtturm, Palmen, Zuschauer
    local x, z = besideAt(43.3, -1, 16)
    R3H.addProp(spr.s12Lighthouse, x, 0, z, 34, 420, false); solid(x, z, 3.4, 30)
    G.NIGHT.lamp(x, 30, z, "white", 7.5, nil, "turn")
    for n = 0, 3 do
      local px, pz = besideAt(42.9 + n * 0.45, -1, 5.0)
      crowd(({ "conga", "s12DanceC", "s12DanceB" })[n % 3 + 1], px, pz, 3.8, "dance", n * 2.1)
    end
    for cp = 43.0, 44.6, 0.8 do local qx, qz = besideAt(cp, 1, 8); if clear(qx, qz, 4) then palm(qx, qz, 13, true) end end
  end

  --- Lichterketten fuer die Strandparty: { x, y, z, Farbe }
  local function hangLights()
    local L = {}
    S12.lights = L
    local function chain(x0, y0, z0, x1, y1, z1, n)
      for i = 0, n do
        local t = i / n
        L[#L + 1] = { x0 + (x1 - x0) * t, y0 + (y1 - y0) * t - 1.3 * sin(pi * t), z0 + (z1 - z0) * t, #L % 4 + 1 }
      end
    end
    for cp = 1.6, 8.4, 0.8 do                        -- quer ueber die Promenade
      local ax, az = besideAt(cp, -1, 2.4); local bx, bz = besideAt(cp, 1, 2.4)
      chain(ax, 9.6, az, bx, 9.6, bz, 7)
    end
    for cp = 11.2, 16.4, 0.7 do
      for side = -1, 1, 2 do
        local ax, az = besideAt(cp, side, 1.0)
        L[#L + 1] = { ax, PIER_H + 2.5, az, #L % 4 + 1 }
      end
    end
  end

  --- Boote auf dem Wasser und Lichterketten leuchten am Abend
  local function nightLights()
    for i, L in ipairs(S12.lights) do G.NIGHT.bulb(L[1], L[2], L[3], L[4] - 1, 0.75, i % 4 == 0 and 9 or nil) end
    for _, f in ipairs(S12.float) do if f.spr == R3H.spr.s12Boat then G.NIGHT.lamp(f.x, 12.5, f.z, "white", 1.0) end end
  end

  function G.buildStrand3D()
    G.use3d = true
    G.roadTop = 0.30
    G.SEG_LEN, G.NUM_SEGS = 480, NUM_SEGS
    G.TRACK_LEN = NUM_SEGS * G.SEG_LEN
    if r3d.set_res then r3d.set_res(G.res3dMode) end
    r3d.clear()
    G.M3.applySun(G.TRACKS[G.trackIdx])
    S12.loadAssets()
    initColors()
    initTextures()
    R3H.props = {}
    S12.setSky(false)

    local segs, Kicker, kick = buildSegments()
    addFeatures(segs)
    if r3d.set_track_spline then r3d.set_track_spline(segs, G.SEG_LEN) end
    addRoutes(segs)
    VOLC.addRoutes()

    SEALIFE.clear()
    buildGround()
    buildSea()
    SEALIFE.populate(segs, segAt(10.95), segAt(KICK_LIP), 369, 237)
    VOLC.ground()
    VOLC.cone()
    VOLC.build()
    buildLavaRiver(segs)

    local watch = G.VERGE.watch()         -- ab hier merken, was neben der Strecke steht
    local function solid(x, z, r, h, post)
      watch.solids[#watch.solids + 1] = { x - r, z - r, x + r, z + r, 0, h, post = post }
    end
    buildRoad(segs)
    Kicker.drawSides(segs, NUM_SEGS, kick, col.turq, col.white)
    paintRoutes()
    buildPier(segs, segAt(10.95), segAt(KICK_LIP) + 1)
    startGate(segs, solid)
    tikiGate(segs, solid)
    litterRim()
    buildCastle(S12.castle)
    buildWhales(S12.whaleRoute)
    dress(segs, solid)
    watch.stop()

    -- Neben der Strecke fahren: Sand, Dschungel und Katzenstreu sind frei, im Wasser macht es Platsch
    local b0, b1 = segAt(BRIDGE_A), segAt(BRIDGE_B)
    G.VERGE.build(segs, {
      from = 1, to = NUM_SEGS, reach = 11.0, solids = watch.solids,
      water = { { -200, -200, WX0 - 5, 900 }, { -200, -200, 900, WZ0 - 5 }, { WX1 + 5, -200, 900, 900 }, { -200, WZ1 + 5, NX0 - 5, 900 }, { -200, NZ1 + 5, 900, 900 },
                { LAG.x0 + 5, LAG.z0 + 12, LAG.x1 - 5, LAG.z1 - 12 }, { LAG.x0 + 14, LAG.z0 + 5, LAG.x1 - 14, LAG.z1 - 5 } },
      use = function(s) return not s.pier and not s.bridge and not s.kicker end,
    })
    for i = segAt(HILL[1]), segAt(HILL[4]) do      -- Boeschungen am Huegel
      if i < b0 or i > b1 then G.VERGE.paint(segs, i, i, C.white, TX.JUNGLE) end
    end
    G.VERGE.deck(segs, b0, b1, { thick = 1.2, col = col.stone, under = col.stoneDk, use = function() return true end })
    for i = b0, b1 do                               -- Bruecke: Bambusgelaender, an beiden Enden ein Widerlager
      local s, q = segs[i], segs[i + 1]
      for side = -1, 1, 2 do
        local x0, z0 = beside(s, side, 0.9); local x1, z1 = beside(q, side, 0.9)
        for y = 1.0, 1.9, 0.9 do r3d.add_quad(x1, q.wy + y + 0.3, z1, x0, s.wy + y + 0.3, z0, x0, s.wy + y, z0, x1, q.wy + y, z1, col.rope, 140, 1) end
        if i % 2 == 0 then r3d.add_box(x0 - 0.22, s.wy, z0 - 0.22, x0 + 0.22, s.wy + 2.5, z0 + 0.22, col.wood, col.wood, col.woodDk, col.woodDk, 140, 61, 0) end
      end
      if i == b0 or i == b1 then obox(s, -(s.hw + 3.5), s.hw + 3.5, -0.2, s.wy - 0.1, 0.8, col.stoneDk, col.stoneDk) end
    end
    -- Steg: ohne Gelaender faellt man ins Wasser, aber erst, wenn das Kart wirklich ueber der Kante ist
    range(10.95, KICK_LIP, function(s)
      s.verge, s.curbH = true, 0.16
      if not s.wallL then s.limL, s.kindL = 1 + 1.7 / s.hw, "water" end
      if not s.wallR then s.limR, s.kindR = 1 + 1.7 / s.hw, "water" end
    end)
    hangLights()
    nightLights()

    -- Minimap
    local mnx, mxx, mnz, mxz = 1e9, -1e9, 1e9, -1e9
    for i = 1, NUM_SEGS do
      local s = segs[i]
      mnx, mxx, mnz, mxz = min(mnx, s.wx), max(mxx, s.wx), min(mnz, s.wz), max(mxz, s.wz)
    end
    local sc = min(64 / (mxx - mnx), 58 / (mxz - mnz))
    local ox, oy = 554 + (68 - (mxx - mnx) * sc) * 0.5, 75 - (62 - (mxz - mnz) * sc) * 0.5
    S12.mapXf = function(wx, wz) return ox + (wx - mnx) * sc, oy - (wz - mnz) * sc end
    G.mapPts = {}
    for i = 1, NUM_SEGS do
      local x, y = S12.mapXf(segs[i].wx, segs[i].wz)
      G.mapPts[i] = { x = x, y = y }
    end
    if r3d.set_fog then r3d.set_fog(110.0, 0.20, 176) end
    if r3d.finalize then r3d.finalize() end
    S12.resetRuntime()
  end

  ---------------------------------------------------------------------------
  -- 5. Laufzeit
  ---------------------------------------------------------------------------

  --- Himmel: Mittag oder Sonnenuntergang. Beide Bilder sind schon geladen.
  function S12.setSky(evening)
    S12.evening = evening
    if not r3d.set_sky_pano then return end
    if evening then r3d.set_sky_pano(R3H.spr.panoEve, gfx.rgb(74, 44, 122), gfx.rgb(110, 66, 128), 0.02)
    else r3d.set_sky_pano(R3H.spr.panoDay, gfx.rgb(58, 150, 232), gfx.rgb(38, 152, 196), 0.02) end
  end

  local function pendler(kind, cp, amp, spd, phase, low, h, hitTxt, okTxt)
    local seg = segAt(cp)
    return { kind = kind, seg = seg, z = (seg - 0.5) * G.SEG_LEN, amp = amp, spd = spd, phase = phase, low = low, h = h,
             hitKey = kind .. "Hit", okKey = kind .. "Ok", hitTxt = hitTxt, okTxt = okTxt, alertedLap = 0 }
  end

  function S12.resetRuntime()
    VOLC.reset()
    S12.level, S12.ebb, S12.party = LAG_HIGH, false, false
    S12.bank.open = false
    S12.booms = {}
    local D = G.dynObs
    local crabHit, crabOk = "ZWICK! KRABBE AM REIFEN!", "UEBER DIE KRABBE GEHUEPFT!"
    D[#D + 1] = pendler("crab", 6.2, 0.80, 1.15, 0.3, true, 2.1, crabHit, crabOk)
    D[#D + 1] = pendler("gull", 14.4, 0.72, 1.30, 1.7, false, 3.4, "MOEWE IM GESICHT!", "DER MOEWE AUSGEWICHEN!")
    D[#D + 1] = pendler("turtle", 31.4, 0.55, 0.40, 1.1, false, 2.8, "Die Schildkroete hatte Vorfahrt!", "An der Schildkroete vorbei!")
    D[#D + 1] = pendler("sandball", 41.8, 0.80, 1.60, 2.4, true, 3.0, "BOING! STRANDBALL!", "UEBER DEN STRANDBALL!")

    local EV = G.EVENTS
    EV.plan({
      mid = {
        say = "EBBE! DIE SANDBANK TAUCHT AUF!",
        run = function()
          S12.ebb = true
          for k, d in ipairs({ { 23.4, { -0.5, 0.3, 0.6 } }, { 28.0, { 0.4, -0.4, 0 } } }) do
            EV.drop({ kind = "coconut", seg = segAt(d[1]), lanes = d[2], period = 5.0, phase = k * 2.1, warn = 1.5, lie = 2.2, h = 2.0, low = true,
                      hitTxt = "BONK! KOKOSNUSS!", okTxt = "KOKOSNUSS VERFEHLT!" })
          end
          G.dynObs[#G.dynObs + 1] = pendler("crab", 3.9, 0.75, 1.3, 2.0, true, 2.1, crabHit, crabOk)
        end,
      },
      final = {
        say = "DER VULKAN BRICHT AUS! ALLE HINDURCH!", sayShort = "VULKANAUSBRUCH UND STRANDPARTY!",
        run = function()
          S12.party, G.FOLK.party = true, true
          VOLC.erupt()
          S12.setSky(true)
          G.dynObs[#G.dynObs + 1] = pendler("conga", 2.5, 0.62, 0.62, 0.8, false, 3.4, "MITTANZEN! POLONAESE!", "AN DER POLONAESE VORBEI!")
          EV.drop({ kind = "icecream", seg = segAt(8.0), lanes = { -0.4, 0.4, 0 }, period = 6.0, phase = 0.5, warn = 1.3, lie = 3.8, h = 2.6, half = 0.40, prize = "EIS GEFANGEN! LECKER!" })
          EV.drop({ kind = "icecream", seg = segAt(33.8), lanes = { 0.35, -0.35 }, period = 6.4, phase = 3.2, warn = 1.3, lie = 3.8, h = 2.6, half = 0.40, prize = "EIS GEFANGEN! LECKER!" })
        end,
      },
    })
  end

  --- Je Physikschritt: Wasserstand der Lagune. Ist sie leer genug, geht die Schranke zur Sandbank auf.
  function S12.update(dt, now, pl)
    VOLC.update(dt, now, pl)
    if S12.ebb and S12.level > LAG_LOW then
      S12.level = max(LAG_LOW, S12.level - dt * 0.55)
      if S12.level < -1.2 then S12.bank.open = true end
    end
  end

  ---------------------------------------------------------------------------
  -- 6. Zeichnen
  ---------------------------------------------------------------------------

  --- 3D-Modelle vor r3d.render(): Lagune, Moewenschwarm, Volleyball
  function S12.pushMeshes(now, near, cx, cy, cz)
    local id = G.M3.id
    VOLC.pushMeshes(now, near)
    SEALIFE.pushMeshes(now, near)
    VOLC.chooseView(cx, cy, cz)
    if id.lagoon and near(369, 0, 237, 210) then
      r3d.mesh(id.lagoon, 369, S12.level + sin(now * 1.3) * 0.05, 237, 0, 94)
    end
    if G.M3.has("gull") then
      for k = 0, (G.detail3d >= 2) and 4 or 1 do
        local a = now * 0.32 + k * 1.35
        local cx, cz, r = (k % 2 == 0) and 112 or 250, (k % 2 == 0) and 330 or 500, 26 + k * 5
        local x, y, z = cx + cos(a) * r, 13 + k * 1.6 + sin(now + k) * 1.2, cz + sin(a) * r
        if near(x, y, z, 130) then G.M3.drawGull(x, y, z, math.atan(-sin(a), cos(a)), 3.4, now + k * 0.4, -0.25) end
      end
    end
    local v = S12.volley
    if v and id.beachball and near(v.x, 3, 243, 130) then
      local u = (now * 0.62) % 2
      local t = (u < 1) and u or 2 - u
      r3d.mesh(id.beachball, v.x, 4.6 + 4 * (u % 1) * (1 - u % 1) * 5.0, v.z0 + (v.z1 - v.z0) * t, 0, 0.85, now * 5)
    end
    -- Die Moewe an der Pommesbude kreist ueber dem Tor, bis sie ihr Pfand hat
    local g = S12.fries and S12.fries.segs[S12.fries.gate]
    if g and G.M3.has("gull") and near(g.wx, 6, g.wz, 120) then
      G.M3.drawGull(g.wx + sin(now * 1.4) * 2.2, 6.4 + sin(now * 2.6) * 0.5, g.wz, pi + sin(now * 1.4) * 0.5, 4.4, now)
    end
  end

  --- Weltbezogene Deko nach r3d.render()
  function S12.drawDecorWorld(now)
    local camX, camZ = G.cam3dX or 0, G.cam3dZ or 0
    local fx, fz = sin(G.cam3dYaw or 0), cos(G.cam3dYaw or 0)
    local function vis(x, z, d)
      local dx, dz = x - camX, z - camZ
      local d2 = dx * dx + dz * dz
      return dx * fx + dz * fz > 1.0 and d2 < d * d * G.view2, d2
    end
    local spr, wild = R3H.spr, S12.party or now < (G.FUN.fansUntil or 0)

    for _, w in ipairs(S12.surf or {}) do          -- Surfer reiten hin und her
      local s = sin(now * 0.35 + w.z)
      local z = w.z + ((w.x < 100) and s * 34 or 0)
      local x = w.x + ((w.x < 100) and 0 or s * 30)
      if vis(x, z, 170) then r3d.sprite(w.spr, x, SEA_Y - 0.4 + sin(now * 1.9 + w.x) * 0.4, z, w.h, sin(now * 1.4 + w.z) * 9, cos(now * 0.35 + w.z) < 0) end
    end
    for _, f in ipairs(S12.float or {}) do
      if vis(f.x, f.z, 230) then
        r3d.sprite(f.spr, f.x, SEA_Y - 0.3 + sin(now * 1.1 + f.x) * 0.25, f.z, f.h, sin(now * 0.9 + f.z) * 4, false)
      end
    end
    for _, f in ipairs(S12.crowd or {}) do
      local ok, d2 = vis(f.x, f.z, 130)
      if ok and f.spr then
        local up, lean = 0, 0
        if f.style == "volley" then
          up = max(0, cos(now * 0.62 * pi + f.ph)) ^ 6 * 1.3
        elseif f.style == "dig" then
          lean = sin(now * 13 + f.ph) * 5
        else
          local near = wild or d2 < 40 * 40
          up, lean = near and abs(sin(now * 8 + f.ph)) * 0.8 or 0, sin(now * 4 + f.ph) * 7
        end
        r3d.sprite(f.spr, f.x, f.y + up, f.z, f.h, lean, false)
      end
    end

    local function dot(x, y, z, size, c, most)
      local on, sx, sy, sc = r3d.project(x, y, z, false)
      if on and sc > 1 and r3d.glow then           -- mit Tiefe: Im Vulkan schienen Lampions und Walfontaenen sonst durch Fels und Bahn
        local r = G.clamp(sc * size, 1, most or 6) / sc * 1.4
        r3d.glow(x, y, z, r, c, 255)
        r3d.glow(x, y, z, r, c, 90, true)
      elseif on and sc > 1 then gfx.circle(floor(sx), floor(sy), G.clamp(floor(sc * size), 1, most or 6), c) end
    end
    for _, d in ipairs(S12.diggers or {}) do       -- fliegender Sand
      if vis(d.x, d.z, 75) then
        for k = 0, 3 do
          local t = (now * 1.5 + d.ph + k * 0.25) % 1
          dot(d.x + (k - 1.5) * 0.7 + t * (k - 1.5), 1.2 + 4 * t * (1 - t) * 3.2, d.z - 1 - t * 2.5, 0.16, col.sand, 3)
        end
      end
    end
    local water = gfx.rgb(214, 246, 255)
    local function spout(x, y, z, ph, s)           -- Wal pustet
      local t = (now * 0.45 + ph) % 1
      if t > 0.55 then return end
      t = t / 0.55
      for k = -2, 2 do dot(x + k * t * 1.5 * s, y + (4 * t * (1 - t * 0.7) * 1.5 + (2 - abs(k)) * 0.5) * s, z, 0.24 * s, water, 6) end
    end
    for _, w in ipairs(S12.whales or {}) do if vis(w.x, w.z, 110) then spout(w.x, w.y, w.z, w.ph, 1) end end
    for _, f in ipairs(S12.float or {}) do if f.spout and vis(f.x, f.z, 190) then spout(f.x - 1, 6, f.z, f.x, 1.6) end end

    -- Vulkan: Rauchkringel, dazu "Zzz", solange er schlaeft. Zur Party gibt es Feuerwerk.
    local V, puff = VOLC, now - (VOLC.puffAt or -9)
    if (G.cam3dY or 0) > -3 and vis(V.x, V.z, 330) then
      local smoke = S12.evening and gfx.rgb(214, 150, 160) or gfx.rgb(226, 224, 226)
      for k = 0, 4 do
        local t = (now * 0.16 + k * 0.2) % 1
        dot(V.x + t * 10 + sin(now * 0.7 + k * 2) * 2, V.h + 2 + t * 26, V.z, (2.0 + t * 4.2) * ((puff < 3) and 1.8 or 1), (puff < 3) and gfx.rgb(120, 104, 112) or smoke, 14)
      end
      if not S12.party and spr.s12Zzz then
        local t = (now * 0.22) % 1
        r3d.sprite(spr.s12Zzz, V.x - 16 - t * 8, V.h * 0.72 + t * 20, V.z - 6, 5 + t * 5, sin(now * 2) * 10, false)
      end
    end
    VOLC.draw(now, vis, dot)
    if S12.party and (G.cam3dY or 0) > -3 then S12.drawParty(now, vis, dot) end
  end

  local PARTY = nil
  --- Feuerwerk ueber dem Vulkan und Lampions
  function S12.drawParty(now, vis, dot)
    PARTY = PARTY or { gfx.rgb(255, 214, 90), gfx.rgb(255, 110, 130), gfx.rgb(120, 230, 240), gfx.rgb(180, 250, 150) }
    for k = 0, 2 do
      local beat = now * 0.7 + k * 0.33
      local n, t = floor(beat), beat % 1
      local x = VOLC.x + ((n * 37 + k * 61) % 90) - 45
      local y, z = VOLC.h + 18 + (n * 23 + k * 17) % 22, VOLC.z + ((n * 53 + k * 29) % 90) - 45
      if vis(x, z, 330) then
        local c, r = PARTY[(n + k) % 4 + 1], 13 * (1 - (1 - t) ^ 3)
        for j = 0, 11 do
          local a = j * pi / 6
          dot(x + cos(a) * r, y + sin(a) * r - 7 * t * t, z, 0.9 * (1 - t) + 0.1, c, 3)
        end
      end
    end
    local tick, drawn = floor(now * 2.5), 0
    for i, L in ipairs(S12.lights) do
      if vis(L[1], L[3], 85) then
        if (i + tick) % 6 ~= 0 then dot(L[1], L[2], L[3], 0.26, PARTY[L[4]], 5) end
        drawn = drawn + 1
        if drawn >= PARTY_LIGHTS then break end
      end
    end
  end

  --- Warmes Abendlicht ueber dem ganzen Bild (nur, wo das nichts kostet)
  function S12.drawDecorScreen()
    if S12.evening and G.ATMO.level() == 0 and G.detail3d >= 2 and gfx.rect_alpha then gfx.rect_alpha(0, 0, G.W or 640, G.H or 332, gfx.rgb(255, 104, 70), 30) end
  end

  --- Minimap: Lagune, Vulkan, Steg-Bucht
  function S12.drawMinimapDecor()
    if not S12.mapXf then return end
    local x0, y0 = S12.mapXf(LAG.x0, LAG.z1)
    local x1, y1 = S12.mapXf(LAG.x1, LAG.z0)
    gfx.rect(floor(x0), floor(y0), floor(x1 - x0), floor(y1 - y0), S12.bank and S12.bank.open and gfx.rgb(214, 184, 120) or gfx.rgb(60, 196, 204))
    local vx, vy = S12.mapXf(VOLC.x, VOLC.z)
    gfx.circle(floor(vx), floor(vy), 5, gfx.rgb(120, 96, 90))
    gfx.circle(floor(vx), floor(vy), 2, gfx.rgb(255, 130, 40))
  end
end
