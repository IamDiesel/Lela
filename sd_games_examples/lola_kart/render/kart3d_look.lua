-- Lola-Kart 3D · Woraus ein 3D-Kart ist und was an ihm klebt (reine Anzeige, nur Grafikeinheit und Effekte "Alles")
--
-- Jede Flaeche bekommt ein Material nach ihrer Farbe (MAT), gezeichnet wird es in LuaRenderer3DGpuKartLook.h. Neue Farbe in den
-- Karts, die kein Lack ist: unten in OF eintragen. Der Fahrer bleibt, wie er ist.
-- Was haften bleibt, entscheidet wie bei den Partikeln allein der Untergrund (render/ground_cover.lua, Regel von Daniel).
--
--   LOOK.dress(id, key, m)    Materialien zu einem gerade gebauten Mesh (kart3d.lua, store)
--   LOOK.lamps(m, kid)        Ruecklichter an die Karosserie setzen
--   LOOK.use(r, nr)           ab jetzt werden Teile des Karts r aufgestellt; LOOK.use() = ohne Materialien
--   LOOK.step(dt)             einmal je Rechenbild: Schmutz, Naesse, Bremslicht
--   LOOK.reset()              alle Karts frisch gewaschen
return function(G)
  local LOOK = { real = false, dirt = false }
  G.K3LOOK = LOOK
  local min, max, abs, exp, floor = math.min, math.max, math.abs, math.exp, math.floor
  local able = r3d.mesh_mats ~= nil and r3d.kart_look ~= nil
  local K, C, rgb = G.K3KIT, G.K3KART.C, gfx.rgb

  -- ===== Materialien =====

  local MAT = { PAINT = 1, CHROME = 2, STEEL = 3, RUBBER = 4, PLASTIC = 5, LEATHER = 6, WOOD = 7, MATTE = 8, TAIL = 9, HEAD = 10, INK = 11, GLOW = 12, GLASS = 13, NEON = 14 }
  local WHEEL = 32
  local OF = {}                                         -- Farbe -> Material; was fehlt, ist Lack
  local function mark(mat, ...) for _, c in ipairs({ ... }) do OF[c] = mat end end
  mark(MAT.CHROME, C.CHROME, C.GOLD, C.GOLD2, rgb(238, 184, 48), rgb(204, 146, 30), rgb(255, 222, 110), rgb(255, 226, 130), rgb(255, 220, 110))
  mark(MAT.STEEL, C.STEEL, C.GREY, rgb(176, 182, 196), rgb(196, 202, 212), rgb(128, 132, 146), rgb(172, 176, 190), rgb(196, 204, 218), rgb(210, 214, 222), rgb(226, 230, 238),
    rgb(150, 112, 58), rgb(176, 136, 76), rgb(110, 112, 126), rgb(120, 84, 70), rgb(82, 78, 88))
  mark(MAT.RUBBER, rgb(82, 82, 94), rgb(62, 61, 72), C.TREAD)
  mark(MAT.PLASTIC, C.DARK, C.BLACK, rgb(66, 68, 80), rgb(52, 62, 78), rgb(70, 78, 92), rgb(80, 82, 94), rgb(54, 54, 64))
  mark(MAT.LEATHER, C.SEAT, C.SEAT2, rgb(66, 66, 80), rgb(112, 70, 48), rgb(138, 90, 62))
  mark(MAT.WOOD, C.WOOD, C.WOOD2, C.WOOD3, rgb(120, 72, 42), rgb(156, 98, 58), rgb(120, 92, 58), rgb(196, 164, 112))
  mark(MAT.MATTE, C.CARD, C.CARD2, C.TAPE)
  mark(MAT.TAIL, C.TAIL)
  mark(MAT.HEAD, C.LAMP, rgb(236, 238, 226), rgb(255, 244, 180), rgb(255, 176, 84), rgb(255, 238, 160))
  mark(MAT.GLOW, C.LED, rgb(255, 150, 60), rgb(255, 170, 70), rgb(255, 240, 180), rgb(255, 140, 50), rgb(255, 150, 50), rgb(255, 230, 140))
  mark(MAT.GLASS, rgb(92, 98, 114), rgb(134, 142, 160), rgb(160, 206, 230), rgb(200, 230, 244), rgb(70, 86, 104), rgb(82, 104, 124), rgb(190, 220, 236))
  mark(MAT.INK, K.INK)
  local FOAM = { [rgb(226, 236, 248)] = true, [rgb(236, 243, 252)] = true, [C.WHITE] = true }      -- Badeschaum der Wanne

  function LOOK.dress(id, key, m)
    if not able or not key:find("^[kKaAtmwrsz]") then return end
    local f, out, n = m.f, {}, 0
    local paint = tonumber(key:match("^[katm].-[+,%-](%d+)$"))        -- die Lackfarbe geht vor, auch wenn sie wie Gold aussieht
    if key:find("^K") then paint = tonumber(key:match("^K%a+(%d+),")) end
    local tub, wheel = key:find("^[kKa]tub") ~= nil, key:find("^w") and WHEEL or 0
    for i = 5, #f, 5 do
      local c = f[i]
      local mat = key:byte() == 122 and (c == 0xFFFF and MAT.PAINT or MAT.NEON) or c == paint and MAT.PAINT or tub and FOAM[c] and MAT.MATTE or OF[c] or MAT.PAINT
      n = n + 1
      out[n] = string.char(mat + (mat == MAT.RUBBER and wheel or 0))
    end
    r3d.mesh_mats(id, table.concat(out))
  end

  -- ===== Ruecklichter =====

  -- { halber Abstand, Hoehe, z der Rueckseite, halbe Breite, halbe Hoehe }
  local TAILS = {
    classic = { 0.33, 0.655, -1.41, 0.075, 0.045 }, zoomie = { 0.52, 0.76, -1.665, 0.10, 0.045 }, karton = { 0.64, 0.66, -1.35, 0.065, 0.055 },
    buggy = { 0.72, 1.15, -1.41, 0.09, 0.050 }, gokart = { 0.46, 0.60, -1.57, 0.060, 0.060 }, cart = { 0.50, 1.10, -1.255, 0.070, 0.050 },
    sauger = { 0.63, 0.74, -1.03, 0.095, 0.045 }, sled = { 0.55, 0.70, -1.405, 0.070, 0.055 }, rocket = { 0.74, 0.46, -1.585, 0.050, 0.070 },
    tub = { 0.56, 0.86, -1.00, 0.075, 0.060 }, boat = { 0.54, 0.86, -1.385, 0.080, 0.045 },
  }
  local function oval(m, x, y, z, w, h, col, n)
    local p, hub = {}, m:vert(x, y, z - 0.022)                                -- leicht gewoelbt, damit der Himmel darin steht
    for i = 1, n do
      local t = (i - 0.5) * 2 * math.pi / n
      local s, c = math.sin(t), math.cos(t)
      p[i] = m:vert(x + (s < 0 and -1 or 1) * abs(s) ^ 0.7 * w, y + (c < 0 and -1 or 1) * abs(c) ^ 0.7 * h, z)
    end
    for i = 1, n do m:face(x, y, z + 1, col, hub, p[i], p[i % n + 1]) end
  end
  function LOOK.lamps(m, kid)
    local q = TAILS[kid]
    if not q then return end
    for s = -1, 1, 2 do
      local x, y, z, w, h = s * q[1], q[2], q[3], q[4], q[5]
      K.loft(m, { { z - 0.035, x, w + 0.018, y - h - 0.018, y + h + 0.018, 0.02 }, { z + 0.05, x, w + 0.012, y - h - 0.012, y + h + 0.012, 0.02 } }, C.DARK, C.DARK, C.DARK)
      oval(m, x, y, z - 0.038, w, h, C.TAIL, K.seg(14))
    end
  end
  function LOOK.tails(kid) return TAILS[kid] end

  -- ===== Schmutz =====

  -- stick: so schnell haftet es (Anteil je Sekunde bei vollem Tempo), most: mehr wird es dort nicht, col: Farbe, wenn GROUNDS keine hat
  local STICK = {
    earth = { stick = 0.14, most = 1 }, sand = { stick = 0.14, most = 1 }, gravel = { stick = 0.10, most = 0.9 }, grass = { stick = 0.07, most = 0.8 }, leaves = { stick = 0.08, most = 0.9 },
    snow = { stick = 0.20, most = 0.8 }, ice = { stick = 0.05, most = 0.35, col = { 0.90, 0.95, 1.0 } }, stone = { stick = 0.02, most = 0.45 }, wood = { stick = 0.015, most = 0.3 },
    asphalt = { stick = 0.012, most = 0.3, col = { 0.45, 0.43, 0.41 } }, fabric = { stick = 0.02, most = 0.25, col = { 0.82, 0.79, 0.75 } },
  }
  local MUD, WETSAND = { 0.34, 0.24, 0.155 }, { 0.58, 0.46, 0.31 }
  local EVERY = 6                                       -- jedes Kart kommt nur in jedem sechsten Bild an die Reihe
  local state, turn, seeds = setmetatable({}, { __mode = "k" }), 0, 0

  local function fresh()
    seeds = seeds + 1
    return { dust = 0, mud = 0, wet = 0, brake = 0, held = 0, v = 0, calm = 9, seed = seeds * 0.37 % 1, dr = 0.77, dg = 0.66, db = 0.50, mr = MUD[1], mg = MUD[2], mb = MUD[3] }
  end
  local function of(r)
    local s = state[r]
    if not s then s = fresh() state[r] = s end
    return s
  end
  function LOOK.reset() state = setmetatable({}, { __mode = "k" }) end

  local function split(c) return (c >> 11) / 31, ((c >> 5) & 63) / 63, (c & 31) / 31 end

  local function pack(r, g, b) return floor(r * 31 + 0.5) << 11 | floor(g * 63 + 0.5) << 5 | floor(b * 31 + 0.5) end

  local function soil(r, s, dt)
    local w, cover = r.k3where, G.PARTS and G.PARTS.cover
    if not w or not cover then return end
    local function wash(rate) local k = exp(-rate * dt) s.dust, s.mud = s.dust * k, s.mud * k end
    if r.isPlayer and ((G.fallTimer or 0) > 0 or G.SPLASH.busy()) or r.netFall then wash(4) s.wet = 1 return end
    local sg = G.ROUTES.segFor(r)
    local alt, hop, sail = G.PHYS.airOf(r)
    if r.inPuddle then s.wet = 1 end
    s.wet = max(0, s.wet - 0.05 * dt)
    if sail or alt > 0.12 or hop > 2 then return end
    local under = cover.at(r, w, sg)
    if not under then return end
    local pace = min(1.2, (r.speed or 0) / G.SPEED_TIERS[G.speedTier].maxSpd)
    if under.water then wash(0.9 + 1.2 * pace) s.wet = 1 return end
    local wet, q = under.wet, STICK[under.name]
    if wet > 0.3 and not under.bed.soaked then                           -- im Regen rinnt der Staub ab, Matsch haelt laenger
      s.wet = max(s.wet, min(1, wet * 1.1))
      s.dust, s.mud = s.dust * exp(-0.10 * dt), s.mud * exp(-0.012 * dt)
    end
    local damp = min(1, max(0, (wet - 0.2) / 0.35))
    if q and damp < 1 and s.dust < q.most then
      local add = min(q.most - s.dust, q.stick * under.much * pace * (1 - damp) * dt)
      local cr, cg, cb
      if q.col then cr, cg, cb = q.col[1], q.col[2], q.col[3] elseif under.bed.dust then cr, cg, cb = split(under.bed.dust) end
      if cr and add > 0 then
        local k = add / (s.dust + add)
        s.dr, s.dg, s.db, s.dust = s.dr + (cr - s.dr) * k, s.dg + (cg - s.dg) * k, s.db + (cb - s.db) * k, s.dust + add
      end
    end
    if under.bed.mud and damp > 0 then
      local c, add = under.bed.soaked and WETSAND or under.name == "sand" and WETSAND or MUD, min(1 - s.mud, 0.16 * under.much * pace * damp * dt)
      if add > 0 then
        local k = add / (s.mud + add)
        s.mr, s.mg, s.mb, s.mud = s.mr + (c[1] - s.mr) * k, s.mg + (c[2] - s.mg) * k, s.mb + (c[3] - s.mb) * k, s.mud + add
      end
    end
  end

  --- Bremslicht: am eigenen Kart die Bremse, bei allen anderen verraet es das Tempo. Nach Turbo und Treffern faellt es auch so ab.
  local function brakes(r, s, dt)
    local v, top = r.speed or 0, G.SPEED_TIERS[G.speedTier].maxSpd
    s.calm = ((r.boostTimer or 0) > 0 or (r.spinTimer or 0) > 0) and 0 or s.calm + dt
    local on = G.state ~= "race" and v < 1 or s.calm > 0.8 and v < s.v - 0.7 * top * dt
    if r.isPlayer and (G.inBrake or G.imuBraking) and v > 1 then on = true end
    s.v, s.held = v, on and 0.16 or max(0, s.held - dt)
    s.brake = s.brake + ((s.held > 0 and 1 or 0) - s.brake) * min(1, dt * 18)
  end

  function LOOK.on() return LOOK.real and able and G.GPU.on and G.use3d == true end

  function LOOK.step(dt)
    if not LOOK.on() or dt <= 0 then return end
    dt, turn = min(dt, 0.1), (turn + 1) % EVERY
    local cover = G.PARTS and G.PARTS.cover
    if LOOK.dirt and cover and turn == 0 then cover.step() end
    for nr, r in ipairs(G.racers) do
      local s = of(r)
      brakes(r, s, dt)
      s.due = (s.due or 0) + dt
      if nr % EVERY == turn then
        if LOOK.dirt and G.state == "race" then soil(r, s, s.due) end
        s.due = 0
      end
    end
  end

  function LOOK.use(r, nr)
    if not able then return end
    if not r or not nr or nr > 16 or not LOOK.on() then r3d.kart_look(0) return end
    local s, lamps = of(r), G.ATMO.lampsNow or 0
    if LOOK.dirt then r3d.kart_look(nr, s.dust, s.mud, s.wet, s.brake, pack(s.dr, s.dg, s.db), pack(s.mr, s.mg, s.mb), lamps, s.seed)
    else r3d.kart_look(nr, 0, 0, 0, s.brake, 0, 0, lamps, s.seed) end
  end
  LOOK.stateOf = of

  -- ===== Einstellungen =====

  function LOOK.init()
    LOOK.real = game.load_kv("k3mat", 1) == 1
    LOOK.dirt = game.load_kv("k3dirt", 1) == 1
  end
  function LOOK.rows()
    if not able then return end
    local function row(field, key, label, hint)
      G.SET.add("world", { id = key, label = label, hint = hint, needs = G.SET.NEEDS_GPU,
        show = function() return G.K3D.available() end,
        value = function() return LOOK[field] and "An" or "Aus" end,
        press = function() LOOK[field] = not LOOK[field] game.save_kv(key, LOOK[field] and 1 or 0) LOOK.reset() G.K3D.gen = G.K3D.gen + 1 end })
    end
    row("real", "k3mat", "Echte Materialien", "Lack, Gummi, Chrom, Leder, Rücklichter (Karts in 3D, Effekte Alles)")
    row("dirt", "k3dirt", "Schmutz am Kart", "Staub und Matsch haften, Wasser wäscht ab (braucht Echte Materialien)")
  end
end
