-- Lola-Kart 3D · Driftpartikel und Reifenspuren (nur Android und Linux, nur 3D-Strecken)
--
-- Schalter "Drift und Spuren" in den Grafikoptionen (KV "driftfx"):
--   Einfach   die gezeichneten Funken aus render/renderer2d.lua, keine Spuren
--   Normal    Funken, Reifenrauch und Glut als Partikel, dazu Reifenspuren
--   Üppig     mehr Partikel, laengere Spuren
--
-- Spuren entstehen beim Driften, beim Boosten und beim Durchdrehen am Start, an beiden Hinterraedern und bei allen Fahrern.
-- Wer bei Regen von der Wiese kommt, zieht kurz braune Spuren (G.PARTS.tires). Im Wasser gibt es keine.
-- In der Luft, beim Huepfen, im Sturz und bei einer Panne reisst die Spur ab. Alles ist nur Anzeige und geht nicht ins Netz.
--
--   TRAIL.update(dt)        einmal je Rechenbild: Uhr, Partikel bewegen
--   TRAIL.draw(pl, now)     nach r3d.render: neue Spurstuecke aufzeichnen und alle zeichnen
--   TRAIL.drawPuffs(r)      nach dem Kart r: seine Partikel (so liegen sie richtig vor und hinter gemalten Karts)
-- Kennt die App die Zeichenbefehle nicht (Tab5), bleiben nur leere Aufrufe.
return function(G)
  local TRAIL = { mode = 0 }
  G.TRAIL = TRAIL
  TRAIL.NAMES = { [0] = "Einfach", "Normal", "Üppig" }

  function TRAIL.available() return r3d ~= nil and r3d.decal ~= nil and r3d.glow ~= nil end
  if not TRAIL.available() then
    local function no() return false end
    TRAIL.init, TRAIL.cycle, TRAIL.reset, TRAIL.update, TRAIL.draw, TRAIL.drawPuffs, TRAIL.active = no, no, no, no, no, no, no
    return
  end

  local sin, cos, atan, sqrt, floor = math.sin, math.cos, math.atan, math.sqrt, math.floor
  local min, max, random = math.min, math.max, math.random

  -- Je Stufe: Spurstuecke insgesamt, wie lange eine Spur sichtbar bleibt (s), Partikel je Kart, Menge
  local LEVEL = { { segs = 260, keep = 4.0, puffs = 48, rate = 1.0 }, { segs = 420, keep = 7.0, puffs = 96, rate = 2.0 } }
  local STEP = 0.9                    -- Laenge eines Spurstuecks in Metern
  local TEAR = 5.0                    -- groessere Spruenge sind ein Versetzen, keine Fahrt
  local HALF = 0.17                   -- halbe Breite einer Spur
  local SIGHT = 55                    -- so weit sind Spuren zu sehen
  local NEAR = 34                     -- und so weit bekommen andere Karts Partikel
  local LIFT = 0.03                   -- Spur ueber dem Belag
  local GLOW_TIME = 0.17              -- so lange glueht eine Boostspur nach
  local GRAVITY = 13
  local PX = 3.36 / 96                -- Meter je Bildpunkt der gemalten Karts

  -- Farbe von Spur und Rauch, wo Gummi auf Asphalt nicht passt
  local LOOK = {
    [8]  = { mark = { 96, 118, 156 }, smoke = { 250, 252, 255 } },      -- Schnee
    [10] = { mark = { 62, 44, 92 },   smoke = { 232, 222, 250 } },      -- Traumwelt
    [12] = { mark = { 78, 52, 30 },  smoke = { 236, 212, 164 } },      -- Sand
    [14] = { mark = { 64, 48, 32 },  smoke = { 220, 206, 172 } },      -- Pflaster und Dschungelboden
    [15] = { mark = { 84, 76, 66 },  smoke = { 226, 238, 246 } },      -- nasse Fliesen und Pflaster
    [13] = { mark = { 58, 42, 28 },  smoke = { 214, 186, 146 } },      -- Waldboden und Pflaster
  }
  local RUBBER = { mark = { 24, 22, 26 }, smoke = { 226, 226, 232 } }
  local HOT = { 255, 128, 24 }

  local clock, tick, dt = 0, 0, 0     -- Uhr der Spuren, laufendes Rechenbild, dessen Dauer
  local segs, nextSeg = {}, 1         -- Ringspeicher der Spurstuecke
  local look, markCol, smokeCol, hotCols = RUBBER, 0, 0, {}
  local mudCol = gfx.rgb(96, 66, 38)
  local level = LEVEL[1]

  local function mix(a, b, k) return gfx.rgb(floor(a[1] + (b[1] - a[1]) * k), floor(a[2] + (b[2] - a[2]) * k), floor(a[3] + (b[3] - a[3]) * k)) end

  --- Spuren und Partikel weg, Farben der Strecke holen (Rennstart)
  function TRAIL.reset()
    segs, nextSeg, clock = {}, 1, 0
    look = LOOK[G.trackIdx] or RUBBER
    markCol, smokeCol = mix(look.mark, look.mark, 0), mix(look.smoke, look.smoke, 0)
    for i = 0, 8 do hotCols[i] = mix(HOT, look.mark, i / 8) end
    for _, r in ipairs(G.racers or {}) do r.trail, r.puffs = nil, nil end
  end

  local function setMode(mode)
    TRAIL.mode = mode
    level = LEVEL[max(1, mode)]
    TRAIL.reset()
  end
  function TRAIL.init() setMode(G.clamp(game.load_kv("driftfx", 1), 0, 2)) end
  function TRAIL.cycle(dir)
    setMode((TRAIL.mode + (dir or 1)) % 3)
    game.save_kv("driftfx", TRAIL.mode)
  end

  --- Zeichnet dieses Modul gerade Drift und Spuren? Sonst uebernimmt render/renderer2d.lua.
  function TRAIL.active() return TRAIL.mode > 0 and G.use3d == true end

  -- ===== Partikel =====

  -- Je Kart eine Liste r.puffs. kind: "spark" Funke, "smoke" Rauch, "ember" Glut
  local function puff(r, kind, x, y, z, vx, vy, vz, life, size, col)
    local list = r.puffs
    if not list then list = { n = 0 } r.puffs = list end
    if list.n >= level.puffs then return end
    list.n = list.n + 1
    local p = list[list.n]
    if not p then p = {} list[list.n] = p end
    p.kind, p.x, p.y, p.z, p.vx, p.vy, p.vz, p.life, p.age, p.size, p.col, p.floor = kind, x, y, z, vx, vy, vz, life, 0, size, col, y
  end

  local function movePuffs(list)
    local i = 1
    while i <= list.n do
      local p = list[i]
      p.age = p.age + dt
      if p.age >= p.life then
        list[i], list[list.n] = list[list.n], p          -- Tabelle fuer den naechsten Partikel aufheben
        list.n = list.n - 1
      else
        if p.kind == "smoke" then
          local drag = math.exp(-3.2 * dt)
          p.vx, p.vy, p.vz = p.vx * drag, p.vy * drag, p.vz * drag
        else
          p.vy = p.vy - GRAVITY * dt
          if p.y < p.floor and p.vy < 0 then p.y, p.vy, p.vx, p.vz = p.floor, -p.vy * 0.45, p.vx * 0.7, p.vz * 0.7 end
        end
        p.x, p.y, p.z = p.x + p.vx * dt, p.y + p.vy * dt, p.z + p.vz * dt
        i = i + 1
      end
    end
  end

  function TRAIL.update(step)
    clock, tick, dt = clock + step, tick + 1, min(step, 0.1)
    if not TRAIL.active() then return end
    for _, r in ipairs(G.racers) do if r.puffs then movePuffs(r.puffs) end end
  end

  function TRAIL.drawPuffs(r)
    local list = r.puffs
    if not list or not TRAIL.active() then return end
    for i = 1, list.n do
      local p = list[i]
      local u = p.age / p.life
      if p.kind == "smoke" then
        r3d.glow(p.x, p.y, p.z, p.size * (0.45 + 1.15 * sqrt(u)), p.col, 125 * (1 - u) * min(1, u * 8 + 0.3))
      else
        local fade = min(1, (1 - u) * 2.2)
        if p.kind == "spark" then
          r3d.spark(p.x, p.y, p.z, p.x - (p.vx - p.cx) * 0.045, p.y - p.vy * 0.045, p.z - (p.vz - p.cz) * 0.045, p.size, p.col, 245 * fade)
        end
        r3d.glow(p.x, p.y, p.z, p.size * (p.kind == "spark" and 2.6 or 2.0), p.col, 190 * fade, true)
      end
    end
  end

  -- ===== Was tut ein Kart gerade? =====

  --- Driftrichtung (0 = keine), Ladung oder nil wenn unbekannt
  local function driftOf(r)
    if r.isPlayer then return G.drifting and G.driftDir or 0, G.driftCharge end
    if r.netDrift then return r.padCharge and r.padDir or r.netDir or 0, r.padCharge end
    if r.aiDrifting then return r.aiDriftDir or 0 end
    return 0
  end

  local function onGround(r)
    if r.isPlayer and ((G.fallTimer or 0) > 0 or G.SPLASH.busy()) or r.netFall then return false end
    local alt, hop, sail = G.PHYS.airOf(r)
    if sail or alt > 0.12 or hop > 2 or alt < -0.5 and not r.low then return false end
    local sg = G.ROUTES.segFor(r)
    -- Hinter dem letzten Stueck vor einem Sprung der Vulkanbahn liegt schon kein Belag mehr
    return not (sg and (sg.gap or sg.coaster and sg.launchBoost) and not r.low) and not G.WEAR.parked(r)
  end

  --- Bodenpunkte beider Hinterraeder in der Welt: links x, y, z, rechts x, y, z
  local function tires(r, own)
    local t = G.K3D.shown(r) and r.mesh3d and r.mesh3d.tires
    if t then return t[1], t[2], t[3], t[4], t[5], t[6] end
    local x, _, z, tx, _, tz = G.evalTrack3D(r.z, r.x, r.route)
    local y, along, across = G.K3GROUND.at(r, r.z, r.x)
    local flat = max(0.01, sqrt(tx * tx + tz * tz))
    tx, tz = tx / flat, tz / flat
    local fx, fz, lx, ly, rx, ry = tx, tz, -1.05, 0, 1.05, 0
    if own then                                                    -- das gemalte Kart steht immer zum Betrachter
      local dx, dz = x - G.cam3dX, z - G.cam3dZ
      local d = max(0.01, sqrt(dx * dx + dz * dz))
      fx, fz = dx / d, dz / d
      lx, ly, rx, ry = G.FX.tireSpots(r)
      lx, ly, rx, ry = lx * PX, ly * PX * 1.9, rx * PX, ry * PX * 1.9      -- flacher Blick: hoeher im Bild heisst weiter vorn
      -- Beim Wechsel der gemalten Ansicht springen die Raeder, die Spur soll dort nur einen Bogen machen
      local s, k = r.trail.spots, min(1, dt * 14)
      if not s then s = { lx, ly, rx, ry } r.trail.spots = s end
      s[1], s[2], s[3], s[4] = s[1] + (lx - s[1]) * k, s[2] + (ly - s[2]) * k, s[3] + (rx - s[3]) * k, s[4] + (ry - s[4]) * k
      lx, ly, rx, ry = s[1], s[2], s[3], s[4]
    end
    local ax, az, bx, bz = fz * lx + fx * ly, -fx * lx + fz * ly, fz * rx + fx * ry, -fx * rx + fz * ry
    local function high(px, pz) return y + (px * tx + pz * tz) * along + (px * tz - pz * tx) * across end
    return x + ax, high(ax, az), z + az, x + bx, high(bx, bz), z + bz
  end

  -- ===== Spuren aufzeichnen =====

  local function addSeg(w, hot, alpha)
    local s = segs[nextSeg]
    if not s then s = {} segs[nextSeg] = s end
    nextSeg = nextSeg % level.segs + 1
    s.ax, s.ay, s.az, s.bx, s.by, s.bz = w.ax, w.ay, w.az, w.bx, w.by, w.bz
    s.cx, s.cy, s.cz, s.dx, s.dy, s.dz = w.cx, w.cy, w.cz, w.dx, w.dy, w.dz
    s.born, s.hot, s.alpha, s.mud = clock, hot, alpha, w.mud
  end

  --- Ein Rad ist jetzt bei (x, y, z). w: Kante a-b des letzten Spurstuecks und c-d am Rad.
  local function roll(w, x, y, z, hot, alpha)
    y = y + LIFT
    if not w.on then w.on, w.x, w.y, w.z, w.fresh = true, x, y, z, true return end
    local dx, dz = x - w.x, z - w.z
    local d = sqrt(dx * dx + dz * dz)
    if d > TEAR then w.on = false return end
    w.show = d > 0.05
    if not w.show then return end
    local nx, nz = dz / d * HALF, -dx / d * HALF
    if w.fresh then w.ax, w.ay, w.az, w.bx, w.by, w.bz, w.fresh = w.x - nx, w.y, w.z - nz, w.x + nx, w.y, w.z + nz, false end
    w.cx, w.cy, w.cz, w.dx, w.dy, w.dz = x + nx, y, z + nz, x - nx, y, z - nz
    if d < STEP then return end
    addSeg(w, hot, alpha)
    w.ax, w.ay, w.az, w.bx, w.by, w.bz = w.dx, w.dy, w.dz, w.cx, w.cy, w.cz
    w.x, w.y, w.z, w.show = x, y, z, false
  end

  -- ===== Partikel ausstossen =====

  --- Ganzzahlige Menge aus einer Rate je Sekunde, der Rest wird mitgenommen
  local function count(t, key, rate)
    local n = (t[key] or 0) + rate * level.rate * dt
    t[key] = n % 1
    return floor(n)
  end

  local function emit(r, t, x, y, z, vx, vz, dir, tier, boost, burnout, now)
    local v = max(0.1, sqrt(vx * vx + vz * vz))
    local hx, hz = vx / v, vz / v                                  -- Fahrtrichtung, rechts davon (hz, -hx)
    local outX, outZ = -dir * hz, dir * hx                         -- nach aussen, weg von der Kurve
    if dir ~= 0 and tier then
      for _ = 1, count(t, "spark", 26 + tier * 16) do
        local col, core = G.FX.sparkColors(tier, now + random())
        local out, side = 1.2 + random() * (3.0 + tier), (random() - 0.5) * 2.4
        local keep = 0.62 + random() * 0.2
        puff(r, "spark", x, y + 0.08, z, vx * keep + outX * out + hz * side, 2.0 + random() * (2.6 + tier * 0.7), vz * keep + outZ * out - hx * side,
          0.28 + random() * 0.30, 0.045 + tier * 0.008, random() < 0.3 and core or col)
        local p = r.puffs[r.puffs.n]
        p.cx, p.cz = vx, vz                                        -- Schweif so, wie ihn die mitfahrende Kamera sieht
      end
    end
    if (dir ~= 0 or burnout) and not G.FX.blowsBubbles(r) then
      for _ = 1, count(t, "smoke", burnout and 26 or 15) do
        local keep = 0.55 + random() * 0.25
        puff(r, "smoke", x + (random() - 0.5) * 0.3, y + 0.16, z + (random() - 0.5) * 0.3,
          vx * keep + outX * (0.8 + random()), 0.7 + random() * 0.9, vz * keep + outZ * (0.8 + random()), 0.45 + random() * 0.35, 0.42 + random() * 0.2, smokeCol)
      end
    end
    if boost then
      for _ = 1, count(t, "ember", 13) do
        puff(r, "ember", x, y + 0.1, z, vx * 0.7 + (random() - 0.5) * 2.2, 1.0 + random() * 2.2, vz * 0.7 + (random() - 0.5) * 2.2,
          0.3 + random() * 0.35, 0.05 + random() * 0.03, random() < 0.5 and G.C.orange or G.C.amber)
      end
    end
  end

  --- Spur und Partikel eines Karts fuer dieses Rechenbild
  local function record(r, own, d2, now)
    local t = r.trail
    if not t then t = { l = {}, r = {} } r.trail = t end
    if t.tick == tick then return end
    t.tick = tick
    local dir, charge = driftOf(r)
    local mud, wading = G.PARTS.tires(r)
    local burnout = r.isPlayer and G.state == "race" and (G.startBurnoutTimer or 0) > 0
    local boost = (r.boostTimer or 0) > 0 and r.speed > 120
    if dir == 0 and not boost and not burnout and (mud or 0) <= 0 or wading or r.speed < 40 or not onGround(r) then
      t.l.on, t.r.on, t.l.show, t.r.show, t.x, t.spots = false, false, false, false, nil, nil
      return
    end
    local lx, ly, lz, rx, ry, rz = tires(r, own)
    local hot, alpha = boost and dir == 0, dir ~= 0 and 165 or (boost or burnout) and 130 or 0
    local muddy = (mud or 0) > 0                                   -- nasse Erde an den Reifen, verblasst auf der Strasse
    if muddy then hot, alpha = false, max(alpha, 210 * min(1, mud * 1.5)) end
    t.hot, t.alpha, t.l.mud, t.r.mud = hot, alpha, muddy, muddy
    local sg = G.ROUTES.segFor(r)
    local up = sg and sg.coaster and 0.05 or 0                     -- verdrehte Holzbahn: der Belag aus Dreiecken liegt stellenweise etwas hoeher
    roll(t.l, lx, ly + up, lz, hot, alpha)
    roll(t.r, rx, ry + up, rz, hot, alpha)
    -- Geschwindigkeit in der Welt aus dem Weg seit dem letzten Bild, geglaettet
    local x, z = (lx + rx) / 2, (lz + rz) / 2
    if t.x and dt > 0.001 then
      local vx, vz = (x - t.x) / dt, (z - t.z) / dt
      if vx * vx + vz * vz < 120 * 120 then t.vx, t.vz = t.vx and t.vx * 0.6 + vx * 0.4 or vx, t.vz and t.vz * 0.6 + vz * 0.4 or vz end
      if t.vx and d2 < NEAR * NEAR then
        local tier = charge and G.driftTier(charge) or dir ~= 0 and 0 or nil
        emit(r, t.l, lx, ly, lz, t.vx, t.vz, dir, tier, boost, burnout, now)
        emit(r, t.r, rx, ry, rz, t.vx, t.vz, dir, tier, boost, burnout, now)
      end
    else t.vx = nil end
    t.x, t.z = x, z
  end

  -- ===== Zeichnen =====

  local function drawSeg(s, age, alpha, hot)
    local col = s.mud and mudCol or markCol
    if hot and age < GLOW_TIME then
      local k = age / GLOW_TIME
      col, alpha = hotCols[floor(k * 8)], alpha + (210 - alpha) * (1 - k)
    end
    r3d.decal(s.ax, s.ay, s.az, s.bx, s.by, s.bz, s.cx, s.cy, s.cz, s.dx, s.dy, s.dz, col, alpha)
  end

  function TRAIL.draw(pl, now)
    if not TRAIL.active() then return end
    local cx, cz = G.cam3dX, G.cam3dZ
    if G.state == "race" then
      -- Wer ein eigenes Bild hat, wird dort aufgezeichnet: Nur da steht sein Kart so, wie er es sieht
      local views = G.splitViews()
      for _, r in ipairs(G.racers) do
        local has = r == pl
        for i = 1, has and 0 or #views do has = has or G.racers[views[i]] == r end
        if not has or r == pl then
          local x, _, z = G.evalTrack3D(r.z, r.x, r.route)
          record(r, r == pl, (x - cx) ^ 2 + (z - cz) ^ 2, now)
        end
      end
    end
    local fx, fz = sin(G.cam3dYaw), cos(G.cam3dYaw)
    for i = 1, #segs do
      local s = segs[i]
      local age = clock - s.born
      if age < level.keep then
        local dx, dz = s.cx - cx, s.cz - cz
        local fwd = dx * fx + dz * fz
        if fwd > 0 and fwd < SIGHT then
          drawSeg(s, age, s.alpha * min(1, (1 - age / level.keep) * 2) * min(1, (SIGHT - fwd) / 15), s.hot)
        end
      end
    end
    for _, r in ipairs(G.racers) do                                -- das angefangene Stueck bis zum Rad
      local t = r.trail
      if t and t.tick == tick then
        if t.l.show then drawSeg(t.l, 0, t.alpha, t.hot) end
        if t.r.show then drawSeg(t.r, 0, t.alpha, t.hot) end
      end
    end
  end
end
