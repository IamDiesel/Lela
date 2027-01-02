-- Lola-Kart 3D · Leben auf den vier klassischen 2D-Strecken: Abkuerzungen und Rundenevents
--
-- Diese Strecken kennen keine eigenen Nebenfahrbahnen, alles spielt sich auf der Bahn ab:
--   1 Pfote   Turbo-Gasse   schmale Spur ganz innen in einer Kurve, mit Turbofeldern
--   2 Pfoten  Drift-Tor     Schranke auf der Innenseite, geht auf, wenn gerade ein Drift gefunkelt hat
-- Rundenevents (Mitte und Finale, Ablauf aus core/events.lua):
--   1 Pfoten-Ring        Rasensprenger: nasse Kurve, Drifts laden schneller | Maulwurfshuegel: huepfen = Turbo
--   2 Garten-Rallye      Gartenschlauch schlaengelt sich herein             | Bienen auf der Ideallinie
--   3 Wohnzimmer-Drift   Licht aus, nur Scheinwerfer                        | Teppich rollt auf: kuerzere Innenspur
--   4 Mondschein-Daecher Schornsteine qualmen                               | Windboeen druecken zum Dachrand
--
-- Aufbau: 1. Daten je Strecke, 2. Aufbau und Schalten, 3. Fahren, 4. Computergegner, 5. Anleitung, 6. Zeichnen.
-- Der Takt haengt an G.raceTime: So sehen im WLAN alle fast dasselbe.
return function(G)
  local floor, sin, cos, abs, min, max, pi = math.floor, math.sin, math.cos, math.abs, math.min, math.max, math.pi
  local C = G.C
  local CL = {}
  G.CLASSIC = CL

  local LANE_POS, LANE_HALF = 0.84, 0.20    -- Turbo-Gasse: Querlage und halbe Breite
  local GATE_POS, GATE_HALF = 0.66, 0.36    -- Drift-Tor
  local GATE_BOOST, GATE_BUMP = 3.0, 0.58   -- Sekunden Turbo hinter dem Tor, Resttempo beim Anstossen
  local MOUND_BOOST = 1.35
  local WET_PUSH, WET_CHARGE = 1.30, 1.7    -- nasse Kurve: Fliehkraft und Ladetempo beim Driften
  local GUST_EVERY, GUST_WARN, GUST_ON = 5.2, 1.3, 1.5   -- Windboeen (Sekunden)
  local GUST_PUSH, GUST_PUSH_AI = 0.95, 0.40             -- Querdrift (Fahrbahnbreiten je Sekunde)
  local GUIDE_LANE, GUIDE_GATE = 26, 62     -- so viele Segmente vorher sagt die Tafel Bescheid

  -- ===== 1. Daten =====

  -- lane = { von, bis, Innenseite, Segmente mit Turbofeld }, gate = { Segment, Innenseite }
  local TRACKS = {
    [1] = {
      lane = { 176, 222, 1, { 184, 206 } }, gate = { 338, 1 },
      wet = { 168, 226 }, mounds = { { 98, -0.05 }, { 246, 0.42 }, { 262, -0.42 }, { 278, 0.05 } },
      mid = "RASENSPRENGER AN! NASSE KURVE, FETTE DRIFTS!",
      final = "MAULWURF-ALARM! UEBER DIE HUEGEL HUEPFEN!",
    },
    [2] = {
      lane = { 118, 166, 1, { 126, 148 } }, gate = { 361, 1 },
      hoses = { { 198, -1, 0.0 }, { 300, 1, 1.7 } }, bees = { { 46, 0.58 }, { 58, 0.58 }, { 240, 0.58 }, { 256, 0.58 } },
      mid = "DER GARTENSCHLAUCH IST LOS! VORBEI ODER HOCH!",
      final = "BIENEN AUF DER INNENBAHN! AUSSEN IST FREI!",
    },
    [3] = {
      lane = { 122, 172, -1, { 130, 152 } }, gate = { 332, 1 },
      carpet = { 180, 222, 1 },
      mid = "LICHT AUS! SCHEINWERFER AN!",
      final = "DER TEPPICH ROLLT WEG! INNEN IST ES KUERZER!",
    },
    [4] = {
      lane = { 238, 288, 1, { 246, 268 } }, gate = { 178, 1 },
      smoke = { { 88, -1 }, { 104, 1 }, { 120, -1 }, { 198, 1 }, { 214, -1 }, { 228, 1 } },
      windy = { { 186, 232 }, { 296, 343 } },
      mid = "DIE SCHORNSTEINE QUALMEN! AUGEN AUF!",
      final = "STURM UEBER DEN DAECHERN! GEGENLENKEN!",
    },
  }

  -- Was auf der Bahn steht: halbe Breite, Resttempo beim Beruehren, darueberhuepfen erlaubt, Texte
  local THINGS = {
    mound = { half = 0.34, slow = 0.50, hop = true,  hit = "PLUMPS! IM MAULWURFSHUEGEL!", ok = "DRUEBER! MAULWURF-TURBO!", boost = MOUND_BOOST },
    hose  = { half = 0.00, slow = 0.62, hop = true,  hit = "PITSCHNASS! DER SCHLAUCH!",  ok = "UEBER DEN SCHLAUCH GEHUEPFT!" },
    bee   = { half = 0.36, slow = 0.60, hop = false, hit = "AUTSCH! BIENEN! NACH AUSSEN!" },
  }

  local function clock() return G.raceTime or 0 end
  local function smooth(u) u = G.clamp(u, 0, 1) return u * u * (3 - 2 * u) end

  -- ===== 2. Aufbau und Schalten =====

  --- Alles vergessen; danach ist CL.def nil (3D-Strecken nutzen dieses Modul nicht).
  function CL.clear()
    CL.def, CL.things, CL.at = nil, {}, {}
    CL.wetAt, CL.darkAt, CL.smokeAt, CL.windAt, CL.carpetAt = nil, nil, nil, nil, nil
  end
  CL.clear()

  local function segRange(a, b, fn) for i = a, b do fn(G.segs[i], i) end end

  local function addThing(kind, seg, lane, extra)
    if not G.OBST.wanted() then return end
    local t = extra or {}
    t.kind, t.seg, t.lane, t.z, t.bornAt = kind, seg, lane, (seg - 0.5) * G.SEG_LEN, clock()
    CL.things[#CL.things + 1] = t
    local list = CL.at[seg] or {}
    CL.at[seg] = list
    list[#list + 1] = t
  end

  -- Schalter der Ereignisse: { Mitte einschalten, Mitte ausschalten, Finale einschalten }
  local EVENTS = {
    [1] = {
      function(d) CL.wetAt = clock(); segRange(d.wet[1], d.wet[2], function(s) s.slippery, s.push2d, s.driftMul = true, WET_PUSH, WET_CHARGE end) end,
      function(d) CL.wetAt = nil; segRange(d.wet[1], d.wet[2], function(s) s.slippery, s.push2d, s.driftMul = nil, nil, nil end) end,
      function(d) for _, m in ipairs(d.mounds) do addThing("mound", m[1], m[2]) end end,
    },
    [2] = {
      function(d) for _, h in ipairs(d.hoses) do addThing("hose", h[1], 0, { side = h[2], phase = h[3] }) end end,
      function() CL.things, CL.at = {}, {} end,
      function(d) for k, b in ipairs(d.bees) do addThing("bee", b[1], b[2], { phase = k * 1.9 }) end end,
    },
    [3] = {
      function() CL.darkAt = clock() end,
      function() CL.darkAt = nil end,
      function() CL.carpetAt = clock() end,
    },
    [4] = {
      function() CL.smokeAt = clock() end,
      function() CL.smokeAt = nil end,
      function() CL.windAt = clock() end,
    },
  }

  --- Nach dem Streckenaufbau: Turbofelder der Gasse setzen, Ablauf der Runden anmelden.
  function CL.build()
    local d = TRACKS[G.trackIdx]
    if not d then return end
    CL.def = d
    for _, i in ipairs(d.lane[4]) do
      local s = G.segs[i]
      s.boost, s.boostLane, s.boostHalf = true, d.lane[3] * LANE_POS, LANE_HALF
    end
    local ev = EVENTS[G.trackIdx]
    G.EVENTS.plan({
      mid = { say = d.mid, run = function() ev[1](d) end, stop = function() ev[2](d) end },
      final = { say = d.final, run = function() ev[3](d) end },
    })
  end

  -- ===== 3. Fahren =====

  --- Spitze des Gartenschlauchs: Er kommt vom Rand herein und schlaengelt hin und her.
  local function hoseTip(t)
    local grow = smooth((clock() - t.bornAt) / 1.5)
    return t.side * (1.25 - grow * (1.05 + 0.62 * sin(clock() * 1.5 + t.phase)))
  end

  local function beeLane(t) return t.lane + sin(clock() * 1.3 + t.phase) * 0.10 end
  CL.beeLane = beeLane

  --- Beruehrt ein Kart bei Querlage x dieses Ding?
  local function touches(t, x)
    if t.away then return false end                   -- weggeschossen (core/shoot_off.lua)
    if t.kind == "hose" then return (x - hoseTip(t)) * t.side > -0.10 end
    local lane = (t.kind == "bee") and beeLane(t) or t.lane
    return abs(x - lane) < THINGS[t.kind].half
  end

  local function passed(oldZ, r, z) return oldZ < z and r.z >= z end

  local function slowDown(r, factor, txt, snd)
    r.speed, r.boostTimer, r.postBoostTarget = r.speed * factor, 0, nil
    r.squashY = 0.20
    G.PHYS.playAt(snd or "bump", r)
    if r.isPlayer then
      G.camShake = max(G.camShake or 0, 0.16)
      G.showBubble(txt, 1.4, C.orange)
    end
  end

  local function stepGate(r)
    local g = CL.def.gate
    if abs(r.x - g[2] * GATE_POS) > GATE_HALF then return end
    local open
    if r.isPlayer then open = G.ROUTES.driftProof() else open = r.clGateOk end
    if open or r.starTimer > 0 then
      r.boostTimer = max(r.boostTimer, GATE_BOOST)
      if r.isPlayer then
        CL.gateOkAt = game.time()
        sfx.play("milk")
        G.spawnEmote(r, "star", 0.9)
        G.showBubble("WAS FUER EIN DRIFT! TOR-TURBO!", 1.4, C.green)
      end
    else
      slowDown(r, GATE_BUMP, "TOR ZU! ERST DRIFTEN, BIS ES FUNKELT!")
      r.x = g[2] * (GATE_POS - GATE_HALF - 0.12)      -- an der Schranke vorbei zurueck auf die Bahn
      r.targetLane = r.x
    end
  end

  local function stepThing(r, t)
    if r.starTimer > 0 or r.blinkTimer > 0 or not touches(t, r.x) then return end
    local T = THINGS[t.kind]
    local hopped
    if r.isPlayer then hopped = T.hop and G.hopZ > 3 else hopped = T.hop and math.random() < 0.6 end
    if not hopped then
      slowDown(r, T.slow, T.hit, (t.kind == "hose") and "splash" or "bump")
    elseif T.boost then
      r.boostTimer = max(r.boostTimer, T.boost)
      if r.isPlayer then sfx.play("boost") G.showBubble(T.ok, 1.2, C.gold) end
    elseif r.isPlayer then
      G.showBubble(T.ok, 1.2, C.green)
    end
  end

  --- Windstaerke 0..1, Richtung (-1/1) und ob sie sich gerade erst ankuendigt.
  local function gust()
    local t = clock() - CL.windAt
    local n = floor(t / GUST_EVERY)
    t = t - n * GUST_EVERY
    local dir = (n % 2 == 0) and 1 or -1
    if t < GUST_WARN then return 0, dir, true end
    if t < GUST_WARN + GUST_ON then return sin((t - GUST_WARN) / GUST_ON * pi), dir, false end
    return 0, dir, false
  end

  local function inWind(si)
    for _, w in ipairs(CL.def.windy) do if si >= w[1] and si <= w[2] then return true end end
    return false
  end

  --- Ist die freigelegte Innenspur neben der Bahn bei Segment si befahrbar?
  local function onCarpetLane(si, x)
    local c = CL.carpetAt and CL.def.carpet
    return c and si >= c[1] and si <= c[2] and x * c[3] > 0.90
  end

  --- Neben der Bahn und trotzdem schnell? (fuer physics.lua: kein Abbremsen auf der Innenspur)
  function CL.isLane(r) return CL.carpetAt ~= nil and onCarpetLane(floor(r.z / G.SEG_LEN) + 1, r.x) end

  --- Je Physikschritt und Kart, nach dem Fortschritt von r.z.
  function CL.step(r, oldZ, dt)
    if not CL.def or r.finished or not G.PHYS.ownsRacer(r) then return end
    local si = floor(r.z / G.SEG_LEN) % G.NUM_SEGS + 1
    if passed(oldZ, r, (CL.def.gate[1] - 1) * G.SEG_LEN) then stepGate(r) end
    for _, t in ipairs(CL.things) do if passed(oldZ, r, t.z) then stepThing(r, t) end end
    if onCarpetLane(si, r.x) then
      r.z = r.z + r.speed * dt * 0.30                 -- innen ist der Weg kuerzer
      if r.isPlayer and r.carpetLap ~= r.lap then
        r.carpetLap = r.lap
        G.showBubble("PARKETT FREI! INNEN GEHTS SCHNELLER!", 1.3, C.green)
      end
    end
    if CL.windAt and inWind(si) then
      local f, dir = gust()
      if not (r.starTimer > 0) then r.x = r.x + dir * f * (r.isPlayer and GUST_PUSH or GUST_PUSH_AI) * dt end
    end
  end

  -- ===== 4. Computergegner =====

  --- Spur, auf die der Computergegner wegen Gasse, Tor oder Hindernis zuhalten will, sonst nil.
  function CL.aiLane(r, si)
    local d = CL.def
    if not d then return nil end
    for _, t in ipairs(CL.things) do
      local n = t.seg - si
      if n >= 0 and n <= 9 and touches(t, r.targetLane) then
        if t.kind == "hose" then return -t.side * 0.62 end
        if t.kind == "bee" then return -0.45 end
        return (t.lane > 0) and t.lane - 0.72 or t.lane + 0.72
      end
    end
    if r.clLap ~= r.lap then      -- einmal je Runde entscheiden
      r.clLap = r.lap
      r.clLane = G.ROUTES.aiWants(r, 1)
      r.clGate, r.clGateOk = G.ROUTES.aiWants(r, 2)
    end
    if r.clLane and si >= d.lane[1] - 10 and si <= d.lane[2] then return d.lane[3] * 0.80 end
    if r.clGate and si >= d.gate[1] - 14 and si <= d.gate[1] then return d.gate[2] * GATE_POS end
    -- Wer das Tor nicht will, faehrt auch nicht dagegen
    if si >= d.gate[1] - 10 and si <= d.gate[1] and abs(r.targetLane - d.gate[2] * GATE_POS) < 0.42 then return d.gate[2] * 0.12 end
  end

  -- ===== 5. Anleitung =====

  --- Zeile fuer die Anleitungstafel (Rueckgaben wie ROUTES.guide) oder nil.
  function CL.guide(pl)
    local d = CL.def
    if not d then return nil end
    local si = floor(pl.z / G.SEG_LEN) + 1
    if CL.windAt and inWind(si) then
      local f, dir, warn = gust()
      if warn or f > 0 then return warn and "Gleich kommt eine Boee!" or "Gegenlenken!", warn and C.amber or C.red, false, -dir end
    end
    local n = d.gate[1] - si
    if n >= 0 and n <= GUIDE_GATE then
      if G.ROUTES.driftProof() then return "Drift-Tor offen! Ganz durch!", C.green, false, d.gate[2] end
      return "Drift-Tor: Erst driften (" .. G.ROUTES.key("drift") .. ")", C.amber, false, d.gate[2]
    end
    n = d.lane[1] - si
    if n >= 0 and n <= GUIDE_LANE then return "Turbo-Gasse: Ganz an den Rand", C.green, false, d.lane[3] end
    local c = CL.carpetAt and d.carpet
    n = c and c[1] - si
    if n and n >= -8 and n <= GUIDE_LANE then return "Parkett frei: Neben die Bahn!", C.green, false, c[3] end
    for _, t in ipairs(CL.things) do
      n = t.seg - si
      if t.kind ~= "bee" and n >= 0 and n <= 16 then return "HUEPFEN: " .. G.ROUTES.key("hop"), C.amber end
    end
  end

  -- ===== 6. Zeichnen =====

  -- Farben einmal anlegen
  local COL = {
    wetA = gfx.rgb(74, 104, 132), wetB = gfx.rgb(66, 94, 122), water = gfx.rgb(190, 226, 250),
    earth = gfx.rgb(112, 74, 44), earthLt = gfx.rgb(150, 104, 64), nose = gfx.rgb(250, 170, 190),
    hose = gfx.rgb(52, 168, 82), hoseLt = gfx.rgb(150, 226, 120),
    parkA = gfx.rgb(214, 160, 96), parkB = gfx.rgb(196, 142, 80), roll = gfx.rgb(176, 48, 72), rollLt = gfx.rgb(236, 196, 120),
    smokeA = gfx.rgb(196, 200, 214), smokeB = gfx.rgb(150, 156, 176), brick = gfx.rgb(150, 76, 60), brickDk = gfx.rgb(104, 50, 42),
    night = gfx.rgb(8, 8, 26), wind = gfx.rgb(214, 226, 250),
  }

  --- Farbe der Fahrbahn auf Segment i (nass oder normal).
  function CL.roadCol(i, col, alt)
    local w = CL.wetAt and CL.def.wet
    if w and i >= w[1] and i <= w[2] then return alt and COL.wetA or COL.wetB end
    return col
  end

  --- Streifen laengs der Fahrbahn von Querlage a bis b, zwischen naher und ferner Kante eines Segments.
  local function strip(y0, y1, xF, wF, xN, wN, a, b, col)
    local h = y1 - y0
    if h < 1 then return end
    local n = min(h, max(1, floor(h / 3)))           -- je drei Zeilen ein Rechteck reicht
    for k = 0, n - 1 do
      local ya, yb = floor(y0 + h * k / n), floor(y0 + h * (k + 1) / n)
      local u = (k + 0.5) / n
      local x, w = xF + (xN - xF) * u, wF + (wN - wF) * u
      gfx.rect(floor(x + a * w), ya, max(1, floor((b - a) * w)), yb - ya, col)
    end
  end

  --- Bodenbemalung eines Segments: Gasse, Pfeile zum Tor, freigelegtes Parkett.
  function CL.paintSeg(i, y0, y1, xF, wF, xN, wN)
    local d = CL.def
    local L, g = d.lane, d.gate
    if i >= L[1] and i <= L[2] and not G.segs[i].boost then
      local s, c = L[3], (floor(i / 2) % 2 == 0) and C.green or C.white
      local a, b = s * (LANE_POS - LANE_HALF + 0.02), s * (LANE_POS - LANE_HALF + 0.09)
      strip(y0, y1, xF, wF, xN, wN, min(a, b), max(a, b), c)
    end
    if (i >= L[1] - 12 and i < L[1] and i % 3 == 0) or (i >= g[1] - 24 and i < g[1] and i % 4 == 0) then
      local toLane = i < L[1] and i >= L[1] - 12
      local s = toLane and L[3] * LANE_POS or g[2] * GATE_POS
      strip(y0, y1, xF, wF, xN, wN, s - 0.10, s + 0.10, toLane and C.green or C.amber)
    end
    local c = CL.carpetAt and d.carpet
    if c and i >= c[1] and i <= c[2] then
      local a, b = c[3] * 0.98, c[3] * 1.62
      strip(y0, y1, xF, wF, xN, wN, min(a, b), max(a, b), (i % 2 == 0) and COL.parkA or COL.parkB)
    end
  end

  --- Schild mit Pfoten neben der Bahn.
  local function sign(p, lane, paws)
    local s = p.scale
    if s < 0.10 or p.sy > p.clipY + 40 * s then return end
    local x, y = p.sx + lane * p.rw, p.sy
    local w, h = floor((34 + paws * 34) * s), floor(46 * s)
    local top = floor(y - 104 * s)
    gfx.rect(floor(x - 3 * s), top + h, max(2, floor(6 * s)), max(1, floor(y) - top - h), C.padDark)
    gfx.rect_outline(floor(x - w / 2), top, w, h, (paws == 1) and C.green or C.amber, C.white)
    for k = 1, paws do
      local cx, cy = floor(x + (k - (paws + 1) / 2) * 34 * s), floor(top + h * 0.62)
      gfx.circle(cx, cy, max(1, floor(7 * s)), C.white)
      for t = -1, 1 do gfx.circle(cx + floor(t * 8 * s), cy - floor((t == 0 and 14 or 11) * s), max(1, floor(3.5 * s)), C.white) end
    end
  end

  local TASK = gfx.rgb(36, 112, 226)      -- Blau: laesst sich oeffnen
  local function drawGate(p, side)
    local s, w = p.scale, p.rw
    local x0, x1 = p.sx + (side * GATE_POS - GATE_HALF) * w, p.sx + (side * GATE_POS + GATE_HALF) * w
    local open = G.ROUTES.driftProof() or (CL.gateOkAt and game.time() - CL.gateOkAt < 0.6)
    local ph, pw = floor(92 * s), max(2, floor(17 * s))
    gfx.rect(floor(x0 - pw), floor(p.sy - ph), pw, ph, open and C.green or TASK)
    gfx.rect(floor(x1), floor(p.sy - ph), pw, ph, open and C.green or TASK)
    -- Schranke: zu = quer und blau-weiss (rot-weiss heisst auf allen Strecken: gesperrt), offen = hochgeklappt am aeusseren Pfosten
    local n = 6
    for k = 0, n - 1 do
      local c = (k % 2 == 0) and TASK or C.white
      if open then
        local h = (x1 - x0) / n * 0.8
        gfx.rect(floor((side > 0) and x1 or (x0 - pw)), floor(p.sy - ph - (k + 1) * h), pw, max(1, floor(h)), c)
      else
        local ww = (x1 - x0) / n
        gfx.rect(floor(x0 + k * ww), floor(p.sy - 44 * s), max(1, floor(ww + 1)), max(2, floor(20 * s)), c)
      end
    end
    if open or s < 0.10 then return end
    -- Rundes Schild mit Bogenpfeil wie an den Drift-Toren der 3D-Strecken (render/models3d.lua, signDrift)
    local cx, cy, r = floor((x0 + x1) / 2), floor(p.sy - 104 * s), 40 * s
    gfx.circle(cx, cy, max(3, floor(r)), C.white)
    gfx.circle(cx, cy, max(2, floor(r * 0.88)), TASK)
    for k = 0, 12 do
      local a = -2.2 + k * 0.25
      gfx.circle(floor(cx + sin(a) * r * 0.48), floor(cy - cos(a) * r * 0.48), max(1, floor(r * 0.12)), C.white)
    end
    for k = 0, max(1, floor(r * 0.5)) do                -- Pfeilspitze nach unten
      local u = k / max(1, floor(r * 0.5))
      local half = r * 0.32 * (1 - u)
      gfx.line(floor(cx + r * 0.48 - half), floor(cy + u * r * 0.5), floor(cx + r * 0.48 + half), floor(cy + u * r * 0.5), C.white)
    end
  end

  local draw = {}

  function draw.mound(p, t, now)
    local s = p.scale * smooth((clock() - t.bornAt) / 0.8)
    local x, y = floor(p.sx + t.lane * p.rw), p.sy
    for k = 0, 3 do
      local w = floor((112 - k * 23) * s)
      gfx.rect(x - w, floor(y - (k + 1) * 19 * s), w * 2, max(1, floor(20 * s)), (k % 2 == 0) and COL.earth or COL.earthLt)
    end
    -- Der Maulwurf schaut heraus und duckt sich wieder
    local up = max(0, sin(now * 2.2 + t.seg)) * 34 * s
    if up > 2 then
      local cy = floor(y - 66 * s - up)
      gfx.circle(x, cy, max(2, floor(28 * s)), C.padDark)
      gfx.circle(x, cy + floor(5 * s), max(1, floor(9 * s)), COL.nose)
      gfx.circle(x - floor(11 * s), cy - floor(8 * s), max(1, floor(4 * s)), C.white)
      gfx.circle(x + floor(11 * s), cy - floor(8 * s), max(1, floor(4 * s)), C.white)
      gfx.rect(x - floor(43 * s), floor(y - 76 * s), floor(86 * s), max(1, floor(24 * s)), COL.earthLt)
    end
  end

  function draw.hose(p, t, now)
    local s, tip, edge = p.scale, hoseTip(t), t.side * 1.5
    local n = 26
    for k = 0, n do
      local u = k / n
      local x = p.sx + (edge + (tip - edge) * u) * p.rw
      local y = p.sy - (18 + 14 * sin(u * 13 - now * 5)) * s
      gfx.circle(floor(x), floor(y), max(2, floor(15 * s)), (k % 4 < 2) and COL.hose or COL.hoseLt)
    end
    local x, y = p.sx + tip * p.rw, p.sy - 30 * s
    for k = 1, 5 do                                    -- Wasserstrahl aus der Spitze
      local u = (now * 2.4 + k * 0.2) % 1
      gfx.circle(floor(x - t.side * u * 60 * s), floor(y - sin(u * pi) * 46 * s), max(1, floor((12 - u * 6) * s)), COL.water)
    end
  end

  function draw.bee(p, t, now)
    local s, x, y = p.scale, p.sx + beeLane(t) * p.rw, p.sy - 52 * p.scale
    for k = 1, 9 do
      local a = now * (2.6 + (k % 3) * 0.7) + k * 0.7
      local bx, by = floor(x + cos(a) * (34 + k * 8) * s), floor(y + sin(a * 1.7) * 40 * s)
      local r = max(1, floor(13 * s))
      gfx.circle(bx, by - r, max(1, floor(8 * s)), C.white)
      gfx.circle(bx, by, r, C.gold)
      gfx.rect(bx - floor(r * 0.3), by - r, max(1, floor(r * 0.6)), r * 2, C.padDark)
    end
  end

  -- Halbdurchsichtige Rauchwolke aus ein paar Streifen
  local function puff(cx, cy, r, col, alpha)
    if r < 3 then return end
    for k = -3, 3 do
      local w = floor(r * math.sqrt(1 - (k / 3.6) ^ 2))
      gfx.rect_alpha(floor(cx - w), floor(cy + k * r * 0.27), w * 2, floor(cy + (k + 1) * r * 0.27) - floor(cy + k * r * 0.27), col, alpha)
    end
  end

  local function drawChimney(p, side, now)
    local s = p.scale
    local x, y = p.sx + side * 1.28 * p.rw, p.sy
    local w, h = floor(46 * s), floor(110 * s)
    gfx.rect_outline(floor(x - w / 2), floor(y - h), w, h, COL.brick, COL.brickDk)
    gfx.rect(floor(x - w * 0.65), floor(y - h - 10 * s), floor(w * 1.3), max(2, floor(12 * s)), COL.brickDk)
    local on = smooth((clock() - CL.smokeAt) / 2)
    for k = 1, 4 do                                    -- der Rauch zieht quer ueber die Bahn
      local u = (now * 0.32 + k * 0.25) % 1
      puff(x - side * u * 1.9 * p.rw, y - h * (1.0 - u * 0.45), (26 + u * 92) * s * on, (k % 2 == 0) and COL.smokeA or COL.smokeB, floor(170 * (1 - u * 0.55)))
    end
  end

  local function drawSprinkler(p, now)
    local s = p.scale
    local x, y = p.sx - 1.22 * p.rw, p.sy
    gfx.rect(floor(x - 3 * s), floor(y - 30 * s), max(2, floor(6 * s)), max(2, floor(30 * s)), C.silver)
    local sweep = sin(now * 1.6) * 0.5 + 0.9
    for k = 0, 9 do
      local u = ((now * 1.5 + k / 10) % 1)
      gfx.circle(floor(x + u * sweep * 1.3 * p.rw), floor(y - (30 + sin(u * pi) * 90) * s), max(1, floor((3 + u * 3) * s)), COL.water)
    end
  end

  --- Aufgerollter Teppich am Ende der freien Innenspur
  local function drawRoll(p, side)
    local x, r = p.sx + side * 1.32 * p.rw, max(2, floor(26 * p.scale))
    local w = floor(0.34 * p.rw)
    gfx.rect(floor(x - w), floor(p.sy - r * 2), w * 2, r * 2, COL.roll)
    gfx.rect(floor(x - w), floor(p.sy - r * 1.5), w * 2, max(1, floor(r * 0.25)), COL.rollLt)
    gfx.circle(floor(x - side * w), floor(p.sy - r), r, COL.rollLt)
    gfx.circle(floor(x - side * w), floor(p.sy - r), max(1, floor(r * 0.55)), COL.roll)
  end

  --- Auf der freigelegten Innenspur stehen keine Moebel mehr.
  function CL.hidesProp(i, side)
    local c = CL.carpetAt and CL.def.carpet
    return c and side == c[3] and i >= c[1] and i <= c[2] + 2
  end

  -- Hoehe des Warnzeichens und halbe Breite des Flecks je Ding (render/signs.lua), in Bildpunkten bei Massstab 1
  local SIGN = { mound = { 128, 118 }, hose = { 60, 64 }, bee = { 74, 126 } }

  --- Zeichen unter den Hindernissen auf Segment i, vor CL.drawAt aufzurufen
  function CL.signsAt(i, p, now)
    for _, t in ipairs(CL.at[i] or {}) do
      local q = SIGN[t.kind]
      if not t.away then G.SIGNS.ground2D("bad", p, t.kind == "hose" and hoseTip(t) or t.kind == "bee" and beeLane(t) or t.lane, q[1], q[2]) end
    end
    for _, v in ipairs(G.vacuums) do
      if v.seg == i and not v.away then G.SIGNS.ground2D("bad", p, sin(G.EVENTS.now(now) * 1.45 + v.phase) * 0.72, 54, 78) end
    end
  end

  --- Alles, was auf Segment i steht (von hinten nach vorn aufgerufen). p = projizierte Kante aus renderer2d.lua
  function CL.drawAt(i, p, n, now)
    local d = CL.def
    if p.sy > p.clipY + 60 * p.scale then return end    -- hinter einer Kuppe
    if i == d.lane[1] then sign(p, d.lane[3] * 1.22, 1) end
    if i == d.gate[1] then drawGate(p, d.gate[2]) sign(p, d.gate[2] * 1.26, 2) end
    if CL.at[i] then for _, t in ipairs(CL.at[i]) do if not t.away then draw[t.kind](p, t, now) end end end
    if CL.wetAt and i >= d.wet[1] and i <= d.wet[2] and i % 13 == 0 then drawSprinkler(p, now) end
    if CL.smokeAt and n <= 34 then
      for _, c in ipairs(d.smoke) do if c[1] == i then drawChimney(p, c[2], now) end end
    end
    if CL.carpetAt and i == d.carpet[2] + 1 then drawRoll(p, d.carpet[3]) end
    -- Saugroboter der Wohnzimmer-Strecke
    for _, v in ipairs(G.vacuums) do
      if v.seg == i and G.sprRoboVac and not v.away then
        gfx.sprite_3d(G.sprRoboVac, floor(p.sx + sin(G.EVENTS.now(now) * 1.45 + v.phase) * 0.72 * p.rw), floor(p.sy), G.clamp(p.scale * 0.95, 0.06, 1.8), 0, p.clipY, false)
      end
    end
  end

  -- Dunkelheit mit Lichtkegel: je Bildstreifen links und rechts vom Kegel abdunkeln, dazwischen weicher Rand
  local function drawNight(kx, horizonY)
    local on = smooth((clock() - CL.darkAt) / 0.8)
    if clock() - CL.darkAt < 0.5 and floor(clock() * 16) % 2 == 0 then on = on * 0.3 end    -- Lampe flackert aus
    local A = floor(205 * on)
    local W, H = G.W, G.H
    gfx.rect_alpha(0, 0, W, horizonY - 12, COL.night, floor(A * 0.85))
    local step = 4
    for y = horizonY - 12, H - 1, step do
      local u = (y - horizonY + 12) / (H - horizonY + 12)
      local half = 62 + 92 * u
      local cx = W * 0.5 + (kx - W * 0.5) * (0.35 + 0.65 * u)
      local h = min(step, H - y)
      for k, m in ipairs({ 1.34, 1.16, 1.0 }) do       -- drei Lagen, nach aussen dunkler
        local a = (k == 1) and floor(A * 0.62) or floor(A * 0.38)
        local l, r = G.clamp(floor(cx - half * m), 0, W), G.clamp(floor(cx + half * m), 0, W)
        if l > 0 then gfx.rect_alpha(0, y, l, h, COL.night, a) end
        if r < W then gfx.rect_alpha(r, y, W - r, h, COL.night, a) end
      end
    end
  end

  local function drawWind(now)
    local f, dir, warn = gust()
    if f <= 0 and not warn then return end
    local n = warn and 7 or 22
    for k = 1, n do
      local len = warn and 18 or floor(30 + 46 * f)
      local x = (k * 131 + now * dir * (warn and 260 or 900)) % (G.W + 120) - 60
      local y = 60 + (k * 47) % 230
      gfx.line(floor(x), y, floor(x - dir * len), y - 5, COL.wind)
    end
  end

  --- Zuletzt ueber das ganze Bild, vor den Anzeigen. kx = Bildschirmlage des eigenen Karts
  function CL.drawOver(pl, kx, horizonY, now)
    if CL.darkAt then drawNight(kx, horizonY) end
    if CL.windAt and inWind(floor(pl.z / G.SEG_LEN) + 1) then drawWind(now) end
  end
end
