-- Lola-Kart 3D · Abkuerzungen und Rundenevents (gemeinsame Technik aller 3D-Strecken)
--
-- Eine Route ist eine echte eigene Fahrbahn neben der Hauptstrecke. Sie zweigt bei Segment `from` ab und
-- muendet bei `to` wieder ein. Ein Kart auf der Route behaelt seine Streckenposition r.z (Runden, Plaetze
-- und Items rechnen also unveraendert weiter), nur Ort, Breite und Kurven kommen aus route.segs. Ist die
-- Route kuerzer als die Hauptstrecke, waechst r.z dort schneller: seg.zMul.
--
--   ROUTES.add(def)       Route anlegen (nach der Tangentenberechnung der Hauptstrecke)
--   ROUTES.paint(rt, st)  Fahrbahn, Raender, Pfeilteppich und Pfotenschild in die Strecke zeichnen
--   ROUTES.segFor(r, i)   Segment, auf dem Kart r gerade faehrt (Route oder Hauptstrecke)
--   ROUTES.raceLap()      Runde des Fuehrenden: danach schalten alle Rundenevents, im WLAN also ueberall gleich
--
-- Aufgaben: gate = Tor, das man oeffnen muss (task "miau": rufen, "pfand": ein Item abgeben,
--           "drift": beim Heranfahren driften, bis es funkelt), pads = Inseln, zwischen denen man huepft,
--           leap = Luecke hinter einer schmalen Rampe (genau treffen, mit Schwung), brittle = Bahn, die nur
--           wenige Ueberfahrten haelt und dann fuer alle weg ist (braucht edge), sonst: schmale Bahn ohne Gelaender (Absturz).
-- Umleitung: detour = true. Sobald sie offen ist, fahren ab `from` alle Karts dort weiter; sie beginnt und endet mitten auf der
--           Hauptstrecke in deren Richtung, der Wechsel ist also nicht zu spueren (Vulkanfahrt, Strecke 12).
-- Weiche auf einer Route: parent = andere Route. from/to zaehlen wie immer in Segmenten der Hauptstrecke.
-- Schwierigkeit: 1 bis 3 Pfoten.
-- Einfahren und Verlassen ist fuer den eigenen Fahrer reine Geometrie (ROUTES.cross): Auf der Route ist, wer mit dem
-- Kart wirklich auf ihrem Belag steht. Dabei werden nur die Koordinaten umgerechnet, das Kart bewegt sich um keinen
-- Millimeter. Es gibt also keinen Sog hinein, und man kommt auch ueber den Rasen noch hinauf.
-- Was zu tun ist, sagt ROUTES.guide(): eine Tafel unter dem Funk-Banner, immer mit der passenden Taste.
-- Nachsicht fuer den eigenen Fahrer: Vor einem geschlossenen Tor wird gewartet statt zurueckgesetzt, der erste
-- Huepfer geht von allein, und ein Platscher pro Rennen ist frei. Erst danach geht es zurueck auf die Hauptstrecke.
return function(G)
  local floor, sqrt, abs, min, max, sin, pi = math.floor, math.sqrt, math.abs, math.min, math.max, math.sin, math.pi
  local ROUTES = { list = {}, lap = 1 }
  G.ROUTES = ROUTES

  -- Wie oft Computergegner eine Route waehlen und wie oft sie sie schaffen: [KI-Stufe][Pfoten]
  local AI_TAKE = { { 0.40, 0.10, 0.00 }, { 0.50, 0.35, 0.15 }, { 0.55, 0.50, 0.40 } }
  local AI_OK   = { { 0.90, 0.50, 0.30 }, { 0.95, 0.75, 0.60 }, { 1.00, 0.90, 0.85 } }

  local NEAR = 8            -- so viele Segmente vor und zurueck wird das passende Gegenstueck auf der anderen Bahn gesucht
  local ON_MAIN = 0.92      -- wer (von der Route her) weiter innen faehrt, ist auf der Hauptstrecke
  local STEP_UP = 1.7       -- hoechstens so viel Hoehenunterschied zwischen den beiden Bahnen beim Wechseln
  local LEAD_IN = 14        -- ueber so viele Segmente setzt das Mitlenken (lead) nach der Einfahrt sanft ein
  local ARROW_SEGS = 24      -- ab hier blinkt der grosse Pfeil am Bildrand
  local ARCH_LOW, ARCH_HIGH = 7.8, 10.6   -- Tafel des Einfahrtsbogens: hoch genug fuer die Kamera
  local GUIDE_SEGS = 40      -- ab hier kuendigt die Tafel eine Abzweigung an (bei Tempo 2 rund zwei Sekunden vorher)
  local GATE_WAIT = 1.7      -- so lange steht man vor einem verschlossenen Tor, dann erbarmt sich jemand
  local HOP_CUE = 0.30       -- so viele Sekunden vor der Kante heisst es "JETZT"
  local DOOR_OPEN = 4.5      -- so lange bleibt ein Miau-Tor offen (Sekunden): wer dicht folgt, huscht mit durch
  local CALL_SEGS = 34       -- so viele Segmente vor dem Tor hoert die Tuer den Ruf
  local CAM_DUCK = 3.5       -- Kamerahoehe unter dem Balken eines Miau-Tors
  local PAD_BOOST = 1.15     -- Schwung je getroffener Insel (Sekunden Turbo)
  local DRIFT_LEVEL = 1      -- Driftstufe, die ein Drift-Tor sehen will
  local DRIFT_MEMORY = 6.0   -- so lange nach dem Drift gilt sie noch (Sekunden)
  local LEAD = 0.55          -- Anteil der Kurve, den ein Weg ohne Gelaender mit Lenkhilfe von selbst mitnimmt
  local EDGE = 1.22          -- weiter aussen bricht man auf Routen mit `edge` ein
  local PAD_FINAL = 2.60     -- ... und fuer die letzte, also fuer alle ohne Platscher

  local GATE_TASKS = {
    miau = {
      need = "Klappe zu! Ruf Miau!",
      done = "Die Klappe geht auf!",
      ok = function(_, rt) return rt.doorUntil > game.time() end,
    },
    drift = {
      need = "Tor zu! Erst driften!",
      done = "Was fuer ein Drift! Tor auf!",
      ok = function() return ROUTES.driftProof() end,
    },
    pfand = {
      need = "Kein Pfand, keine Durchfahrt!",
      done = "Pfand im Napf! Gute Fahrt!",
      ok = function(r)
        if not r.item or r.rouletteTimer > 0 then return false end
        r.item = nil
        return true
      end,
    },
  }

  -- Strecken merken sich ihre Wege in eigenen Feldern (z. B. K9.lily). Hier stehen die Tabellen, in denen das vorkommt.
  local ROUTE_HOLDERS = { "Z5", "K6", "K7", "J8", "K9", "Z10", "Z11", "S12", "S13", "S14", "S15", "S16" }

  --- Vergisst in einer Streckentabelle alle Felder, die auf einen Weg aus `old` zeigen.
  local function dropRouteFields(holder, old)
    if type(holder) ~= "table" then return end
    for key, value in pairs(holder) do
      if type(value) == "table" and old[value] then holder[key] = nil end
    end
  end

  --- Raeumt die Wege der letzten Strecke weg. Ohne das Vergessen in den Streckentabellen blieben ihre
  --- Segmente nach jedem Streckenwechsel im Speicher liegen (auf dem Tab5 wurde er nach mehreren Rennen voll).
  function ROUTES.clear()
    local old = {}
    for _, rt in ipairs(ROUTES.list or {}) do old[rt] = true end
    if next(old) then
      for _, name in ipairs(ROUTE_HOLDERS) do dropRouteFields(G[name], old) end
      dropRouteFields(G.S12 and G.S12.volcano, old)
    end
    ROUTES.list, ROUTES.lap, ROUTES.driftAt, ROUTES.map = {}, 1, nil, nil
    G.trackCuts = nil                     -- Segmente der Hauptstrecke, hinter denen es an einem anderen Ort weitergeht (Strecke 13)
  end

  --- Hat der eigene Fahrer eben so gedriftet, dass es gefunkelt hat?
  function ROUTES.driftProof()
    return ROUTES.driftAt ~= nil and game.time() - ROUTES.driftAt < DRIFT_MEMORY
  end

  --- Traut sich dieser Computergegner einen Weg mit so vielen Pfoten zu? Rueckgabe: will, schafft es
  function ROUTES.aiWants(r, paws)
    local lvl, dodge = G.aiDiff or 2, (G.DRIVERS[r.drv].ai or {}).dodge or 0.8
    return math.random() < AI_TAKE[lvl][paws] * (0.5 + 0.6 * dodge), math.random() < AI_OK[lvl][paws]
  end

  --- Runde des Fuehrenden. Laeuft nie rueckwaerts.
  function ROUTES.raceLap()
    for _, r in ipairs(G.racers or {}) do ROUTES.lap = max(ROUTES.lap, r.lap or 1) end
    return ROUTES.lap
  end

  local function segOf(z) return (floor(z / G.SEG_LEN) % G.NUM_SEGS) + 1 end

  --- Segment unter Kart r; `idx` nur angeben, wenn es schon bekannt ist.
  function ROUTES.segFor(r, idx)
    idx = idx or segOf(r.z)
    if r.field and not r.route then return G.MEADOW.seg(idx) end          -- auf der freien Wiese
    return r.route and r.route.segs[idx] or G.segs[idx]
  end

  --- `rt`, solange z auf dieser Route liegt, sonst nil (= Hauptstrecke).
  function ROUTES.at(rt, z)
    if rt and z >= (rt.from - 1) * G.SEG_LEN and z < (rt.to - 1) * G.SEG_LEN then return rt end
    if rt and rt.parent then return ROUTES.at(rt.parent, z) end
    return nil
  end

  --- Segmente der Bahn, von der eine Route abzweigt: Hauptstrecke oder die Route, zu der sie gehoert.
  local function baseSegs(rt) return rt.parent and rt.parent.segs or G.segs end

  function ROUTES.sameRoad(a, b) return a.route == b.route end

  -- ===== Anlegen =====

  local function catmull(a, b, c, d, t)
    local t2, t3 = t * t, t * t * t
    return 0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (3 * b - a - 3 * c + d) * t3)
  end

  --- Legt eine Route an. def:
  --   name, paws (1..3), from, to (Segmente der Hauptstrecke), side (-1 links, 1 rechts ab), pts = { {x, z [, y]}, .. }
  --   hw (halbe Breite), sideB (Seite der Einmuendung, sonst wie side), open (false = noch gesperrt)
  --   back (Segment, an dem man nach einem Patzer weiterfaehrt; sonst kurz vor der Abzweigung)
  --   door = "flap" (statt der Schranke haengt dort eine Katzenklappe, die Kulisse baut die Strecke), doorH (ihre Hoehe)
  --   rise = Miau-Tor faehrt wie ein Fallgitter um so viel nach oben (sonst schwingt die Klappe nach vorn auf)
  --   endLane = Querlage auf der Hauptstrecke, an der die Route einmuendet (sonst am Rand)
  --   shutter (Segment einer Schranke, die nur zeigt, ob die Route offen ist), boosts = { Segmente mit Turbofeld }
  --   walls (seitliche Begrenzung), gate + task oder pads + missTxt
  --   leap = { kick, from, to } (Segmente: Rampe, erstes und letztes Segment der Luecke), kickHalf (halbe Rampenbreite)
  --   brittle (so viele Ueberfahrten haelt die Bahn), edge = { von, bis } (Segmente, auf denen man neben der Bahn einbricht)
  --   slideOff (neben edge liegt gleich hoch die Hauptstrecke: dort weiter statt zurueckgesetzt), leap.grace (so viele Segmente darf man zu kurz springen)
  --   detour (Umleitung fuer alle), parent (Route, von der diese abzweigt), zone (eigene Zonennummer), missSplash ("lava")
  --   boxes = { Segmente mit Item-Boxen }
  --   pts[k].cut = true: Hinter diesem Punkt geht es an einem anderen Ort weiter (Tor in einen Innenraum, Strecke 13)
  --   lead (0..1: so weit lenkt die Route mit Lenkhilfe von selbst mit; ohne Gelaender LEAD), slippery (glatt), endBoost (Sekunden Turbo fuer alle, die heil ankommen)
  -- Vor der Einfahrt endet die Wand der Hauptstrecke: Man darf schraeg ueber das Dreieck zwischen beiden Bahnen
  -- hineinfahren. Gilt, solange die Luecke schmal (rt.gore, Welteinheiten) und die Route noch fast auf gleicher
  -- Hoehe ist. Eingetragen wird je Segment, bis zu welcher Querlage das geht.
  local GORE, GORE_HIGH = 4.0, 1.5     -- am Boden / auf einer Rampe (dort soll niemand ueber Luft fahren)
  local function openMouth(rt)
    for i = rt.from, ROUTES.entryEnd(rt) do
      local s, m = rt.segs[i], baseSegs(rt)[i]
      if s.apart > (rt.gore or (m.wy < 1 and GORE or GORE_HIGH)) or abs(s.wy - m.wy) >= STEP_UP then break end
      local mid = ((s.wx - m.wx) * m.rx + (s.wz - m.wz) * m.rz) * rt.side
      m.mouth = { rt = rt, side = rt.side, lim = (mid + s.hw * 0.97) / m.hw }
    end
  end

  --- Aeusserste Querlage in einer offenen Einfahrt auf dieser Seite, sonst nil.
  function ROUTES.mouth(m, side, r)
    local o = m.mouth
    if o and o.rt.task == "pfand" and r and not r.item then return nil end      -- ohne Pfand bleibt man auf der Hauptstrecke
    return o and o.side == side and o.rt.open and o.lim or nil
  end

  function ROUTES.add(def)
    local rt = def
    assert(rt.from > 4 and rt.to <= G.NUM_SEGS and rt.to > rt.from, "Route darf nicht ueber die Startlinie gehen")
    rt.id, rt.sideB = #ROUTES.list + 1, rt.sideB or rt.side
    rt.hw = rt.hw or 3.4
    if rt.lead == nil and not rt.walls and not rt.pads then rt.lead = LEAD end
    if rt.open == nil then rt.open = true end
    rt.doorUntil, rt.doorT = 0, 0
    local base = baseSegs(rt)
    local A, B = base[rt.from], base[rt.to]
    rt.laneA, rt.laneB = rt.detour and 0 or rt.side * 0.95, rt.detour and 0 or rt.endLane or rt.sideB * 0.95

    -- Stuetzpunkte: Abzweig, Zwischenpunkte, Einmuendung; davor/dahinter je ein Punkt in Fahrtrichtung,
    -- damit die Route ohne Knick anschliesst
    local function edge(s, lane) return { s.wx + s.rx * s.hw * lane, s.wz + s.rz * s.hw * lane, s.wy } end
    local P = { edge(A, rt.laneA) }
    for _, p in ipairs(rt.pts) do P[#P + 1] = { p[1], p[2], p[3] or A.wy, cut = p.cut } end
    P[#P + 1] = edge(B, rt.laneB)
    local function beyond(p, q, s, dir)
      local d = sqrt((q[1] - p[1]) ^ 2 + (q[2] - p[2]) ^ 2) * dir
      return { p[1] + s.tx * d, p[2] + s.tz * d, p[3] }
    end
    P[0] = beyond(P[1], P[2], A, -1)
    P[#P + 1] = beyond(P[#P], P[#P - 1], B, 1)

    -- fein abtasten, dann gleichmaessig nach Laenge auf die Segmente verteilen. Hinter einem Punkt mit cut geht es an
    -- einem anderen Ort weiter (Tor in einen Innenraum): Stueck Nummer part + 1, der Sprung selbst hat keine Laenge.
    local n = #P
    local function at(i, own)               -- Nachbarpunkt, aber nie ueber einen Schnitt hinweg
      if own > i and P[i] and P[i].cut or own < i and P[i - 1] and P[i - 1].cut and i - 1 >= own then
        local a, b = P[own], P[own > i and own + 1 or own - 1]
        return { 2 * a[1] - b[1], 2 * a[2] - b[2], 2 * a[3] - b[3] }
      end
      return P[i]
    end
    local fine, len, part = { { P[1][1], P[1][2], P[1][3], 0, 1 } }, 0, 1
    for i = 1, n - 2 do
      if P[i].cut then
        part = part + 1
        fine[#fine + 1] = { P[i + 1][1], P[i + 1][2], P[i + 1][3], len, part }
      else
        local p0, p3 = at(i - 1, i), at(i + 2, i + 1)
        for k = 1, 16 do
          local q = {}
          for c = 1, 3 do q[c] = catmull(p0[c], P[i][c], P[i + 1][c], p3[c], k / 16) end
          local l = fine[#fine]
          len = len + sqrt((q[1] - l[1]) ^ 2 + (q[2] - l[2]) ^ 2 + (q[3] - l[3]) ^ 2)
          q[4], q[5] = len, part
          fine[#fine + 1] = q
        end
      end
    end
    n = rt.to - rt.from
    local mainLen = 0
    for i = rt.from, rt.to - 1 do mainLen = mainLen + base[i].ds end
    rt.len, rt.mainLen = len, mainLen
    local zMul = mainLen / len * (A.zMul or 1)

    local segs, j = {}, 1
    for k = 0, n do
      local want = len * k / n
      while j < #fine - 1 and (fine[j + 1][4] < want or fine[j + 1][5] ~= fine[j][5]) do j = j + 1 end
      local a, b = fine[j], fine[j + 1]
      local u = G.clamp((want - a[4]) / max(1e-4, b[4] - a[4]), 0, 1)
      local main = base[rt.from + k]
      segs[rt.from + k] = {
        wx = a[1] + (b[1] - a[1]) * u, wz = a[2] + (b[2] - a[2]) * u, wy = a[3] + (b[3] - a[3]) * u,
        hw = rt.hw, ds = len / n, zMul = zMul, zone = rt.zone or main.zone, tunnel = 0, camMaxY = main.camMaxY,
        dYaw = 0, curve = 0, boostLane = 0, route = rt,
        solidGround = main.solidGround, wallL = rt.walls and 1.0 or nil, wallR = rt.walls and 1.0 or nil, part = b[5],
      }
    end
    for i = rt.from, rt.to do
      local s = segs[i]
      local p, q = segs[max(rt.from, i - 1)], segs[min(rt.to, i + 1)]
      if p.part ~= s.part then p = s end
      if q.part ~= s.part then q, s.cut = s, true end
      local dx, dy, dz = q.wx - p.wx, q.wy - p.wy, q.wz - p.wz
      local l, h = sqrt(dx * dx + dy * dy + dz * dz), sqrt(dx * dx + dz * dz)
      s.tx, s.ty, s.tz = dx / l, dy / l, dz / l
      s.rx, s.rz = dz / h, -dx / h
      s.yaw = math.atan(dx, dz)
      -- Solange Route und Hauptstrecke noch nebeneinanderliegen, kann niemand dazwischen abstuerzen
      local m = base[i]
      s.apart = sqrt((s.wx - m.wx) ^ 2 + (s.wz - m.wz) ^ 2) - m.hw - s.hw
      if s.apart < 0.5 then s.solidGround = true end
      -- Wo noch keine Wand steht (ROUTES.paint malt sie erst ab 0.8), prallt man auch an keiner ab: sanft fuehren
      if s.apart < 1.2 then s.softL, s.softR = true, true end
      if s.apart < 1.6 then                   -- hier rollt man hinueber: Die Hauptstrecke laesst Waelle am Rand flach (openL/openR)
        m[((i < (rt.from + rt.to) * 0.5) and rt.side or rt.sideB) < 0 and "openL" or "openR"] = true
      end
    end
    for i = rt.from, rt.to - 1 do
      local d = segs[i + 1].yaw - segs[i].yaw
      d = segs[i].cut and 0 or (d + pi) % (2 * pi) - pi
      segs[i].dYaw, segs[i].curve = d, G.clamp(d * 24.0, -4.4, 4.4)
    end
    for _, i in ipairs(rt.boosts or {}) do segs[i].boost = true end
    for _, i in ipairs(rt.boxes or {}) do segs[i].hasBoxes = true end
    -- Miau-Tor: Die Kamera (rund 10 Einheiten hinter dem Kart) duckt sich mit unter dem Balken durch
    if rt.task == "miau" then
      for i = rt.from, rt.to do
        local s = segs[i]
        local d = abs((i - rt.gate) * s.ds - 5)
        s.camMaxY = min(s.camMaxY or math.huge, segs[rt.gate].wy + CAM_DUCK + max(0, d - 7) * 0.7)
      end
    end
    if rt.leap then
      local k = segs[rt.leap.kick]
      k.jumpRamp, k.megaRamp, k.rampLane, k.rampHalf, k.rampTxt = true, true, 0, (rt.kickHalf or 0.38) + (rt.solidKick and 0 or 0.1), rt.kickTxt      -- + 0.1: Wer mit einem Rad auf der Rampe ist, hebt auch ab
    end
    if rt.slippery then for i = rt.from + 2, rt.to - 1 do segs[i].slippery = true end end
    rt.uses = 0
    rt.segs = segs
    if not rt.detour then openMouth(rt) end
    for k = -7, 7 do                          -- auch die Hauptstrecke hat an Abzweig und Einmuendung keine sichtbare Wand
      local p, q = base[rt.from + k], base[rt.to + k]
      if p then p[rt.side < 0 and "softL" or "softR"] = true if k <= 0 and not rt.detour then p[rt.side < 0 and "openL" or "openR"] = true end end
      if q then q[rt.sideB < 0 and "softL" or "softR"] = true if k >= 0 and not rt.detour then q[rt.sideB < 0 and "openL" or "openR"] = true end end
    end
    ROUTES.list[rt.id] = rt
    return rt
  end

  -- Felder, die ueber viele Segmente hinweg denselben Wert haben
  local SHARED = { "boost", "boostLane", "puddle", "puddleLane", "jumpRamp", "rampLane", "glide", "gap", "jumpId", "launchBoost", "hasBoxes", "propL", "propR",
    "zone", "tunnel", "inside", "part", "coaster", "solidGround", "wallL", "wallR", "ballistic", "kicker", "route", "zMul", "y", "noRailL", "noRailR", "closed" }

  --- Spart Speicher: Segmente, die in den Feldern aus SHARED uebereinstimmen, teilen sie sich in einer Tabelle, auf die sie
  --- ueber __index zugreifen. Lesen und Schreiben bleibt gleich, nur pairs(segment) zeigt die geteilten Felder nicht mehr.
  --- Aufrufen, wenn alle Segmente fertig sind. Die Segmente sind danach neue Tabellen in derselben Liste.
  function ROUTES.compact(segs, from, to)
    local kinds, sig = {}, {}
    for i = from, to do
      local s = segs[i]
      for k, name in ipairs(SHARED) do sig[k] = tostring(s[name]) end
      local key = table.concat(sig, "|")
      local kind = kinds[key]
      if not kind then
        kind = { __index = {} }
        for _, name in ipairs(SHARED) do kind.__index[name] = s[name] end
        kinds[key] = kind
      end
      local own = { wx = s.wx, wy = s.wy, wz = s.wz, hw = s.hw, tx = s.tx, ty = s.ty, tz = s.tz, rx = s.rx, rz = s.rz, yaw = s.yaw, ds = s.ds, dYaw = s.dYaw, curve = s.curve }
      for name, v in pairs(s) do if kind.__index[name] == nil then own[name] = v end end
      segs[i] = setmetatable(own, kind)
    end
  end

  --- Weltposition auf der Route; nil, wenn z ausserhalb liegt. Rueckgaben wie G.evalTrack3D.
  function ROUTES.eval(rt, z, x)
    local f = (z % G.TRACK_LEN) / G.SEG_LEN
    local i = floor(f) + 1
    local a, b = rt.segs[i], rt.segs[i + 1]
    if not (a and b) then                 -- kurz hinter dem Ende einer Weiche: weiter auf der Route, von der sie abzweigt
      if rt.parent then return ROUTES.eval(rt.parent, z, x) end
      return nil
    end
    local t = f - floor(f)
    if a.cut then                         -- vor dem Tor in einen Innenraum: geradeaus bis zur Schwelle
      local d, off = t * a.ds, x * a.hw
      return a.wx + a.tx * d + a.rx * off, a.wy + a.ty * d, a.wz + a.tz * d + a.rz * off, a.tx, a.ty, a.tz, a.rx, a.rz, i
    end
    local function mix(k) return a[k] + (b[k] - a[k]) * t end
    local rx, rz, off = mix("rx"), mix("rz"), x * mix("hw")            -- eine Route darf unterwegs breiter werden
    local up = 0
    if a.deck or b.deck then              -- hier liegt die Hauptstrecke schon auf der Route: Das Kart steht auf dem oberen Belag
      local u = G.clamp((x + 1) * 2, 0, 4)
      local k = min(3, floor(u))
      local function at(d) return d and d[k + 1] + (d[k + 2] - d[k + 1]) * (u - k) or 0 end
      up = at(a.deck) + (at(b.deck) - at(a.deck)) * t
    end
    return mix("wx") + rx * off, mix("wy") + up, mix("wz") + rz * off, mix("tx"), mix("ty"), mix("tz"), rx, rz, i
  end

  --- true, wenn eine Route durch den Quader fuehrt (fuer Kulissen, die sonst im Weg stuenden).
  function ROUTES.crosses(x0, z0, x1, z1, y0, y1, margin)
    for _, rt in ipairs(ROUTES.list) do
      local pad = rt.hw + (margin or 1.6)
      for _, s in pairs(rt.segs) do
        if s.wy >= y0 - 2.5 and s.wy <= y1 + 2.0 and s.wx >= x0 - pad and s.wx <= x1 + pad
           and s.wz >= z0 - pad and s.wz <= z1 + pad then return true end
      end
    end
    return false
  end

  -- ===== Fahren =====

  -- Computergegner fahren immer genau an der Abzweigung ein
  local function enter(r, rt)
    local m = baseSegs(rt)[rt.from]
    r.route, r.rtGoal, r.rtGateDone, r.rtPad, r.rtWaitAt = rt, nil, false, 0, nil
    r.x = G.clamp((r.x - rt.laneA) * m.hw / rt.segs[rt.from].hw, -0.85, 0.85)
    r.targetLane = 0
  end

  --- Letztes Segment, auf dem man noch auf die Route auffahren darf: vor Tor, Inseln, Rampe und bruechiger Bahn.
  function ROUTES.entryEnd(rt)
    if rt.lastEntry then return rt.lastEntry end
    local e = rt.to - 6
    if rt.gate then e = min(e, rt.gate - 2) end
    if rt.shutter then e = min(e, rt.shutter - 1) end
    if rt.pads then e = min(e, segOf(rt.pads[1][2]) - 2) end
    if rt.leap then e = min(e, rt.leap.kick - 3) end
    if rt.edge then e = min(e, rt.edge[1] - 1) end
    rt.lastEntry = e
    return e
  end

  --- Sucht zu einem Punkt die Stelle auf einer Bahn. seg(i) liefert ihre Segmente, geprueft werden i0..i1.
  -- Rueckgabe: Segment, Anteil 0..1 darin, seitlicher Abstand zur Mitte, Hoehe; nil, wenn der Punkt davor oder dahinter liegt
  local function locate(seg, i0, i1, x, z)
    local bi, bt, bd
    for i = i0, i1 do
      local a, b = seg(i), seg(i + 1)
      if a and b then
        local dx, dz = b.wx - a.wx, b.wz - a.wz
        local t = ((x - a.wx) * dx + (z - a.wz) * dz) / max(1e-6, dx * dx + dz * dz)
        if t > -0.05 and t < 1.05 then
          t = G.clamp(t, 0, 0.999)
          local rx, rz = a.rx + (b.rx - a.rx) * t, a.rz + (b.rz - a.rz) * t
          local d = (x - a.wx - dx * t) * rx + (z - a.wz - dz * t) * rz
          if not bd or abs(d) < abs(bd) then bi, bt, bd = i, t, d end
        end
      end
    end
    if bi then return bi, bt, bd, seg(bi).wy + (seg(bi + 1).wy - seg(bi).wy) * bt end
  end

  local function mainSeg(i) return G.segs[(i - 1) % G.NUM_SEGS + 1] end

  --- Rechnet Lage und Richtung des Karts von Bahn `old` auf Bahn `new` (Route road, nil = Hauptstrecke) um. In der Welt
  --- bleibt es bei wx, wz. locate() trifft in engen Kurven nur ungefaehr, deshalb wird hier nachgestellt, sonst huepft das Kart.
  local function moveTo(r, old, new, road, i, t, d, wx, wz)
    local z, x = ((i - 1) % G.NUM_SEGS + t) * G.SEG_LEN, d / new.hw
    local lo = road and (road.from - 1) * G.SEG_LEN or -math.huge       -- davor gibt es die Route noch nicht
    local hi = road and (road.to - 1) * G.SEG_LEN - 1 or math.huge
    for _ = 1, 4 do
      local px, _, pz, tx, _, tz, rx, rz = G.evalTrack3D(z, x, road)
      local ex, ez, flat = wx - px, wz - pz, max(0.2, tx * tx + tz * tz)
      z = z + G.clamp((ex * tx + ez * tz) / flat / (new.ds or 4.8), -1, 1) * 0.8 * G.SEG_LEN
      z = G.clamp(z, lo, hi)
      x = x + (ex * rx + ez * rz) / new.hw
    end
    r.z, r.x = z % G.TRACK_LEN, x
    local turn = (old.yaw - new.yaw + pi) % (2 * pi) - pi
    local yaw = (r.relYaw or 0) + turn
    r.relYaw = G.FREE.on(r) and G.FREE.wrap(yaw) or G.clamp(yaw, -1.15, 1.15)
  end

  -- ===== Freier Raum =====
  -- Traegt ein Segment der Hauptstrecke `room`, faehrt der eigene Fahrer dort frei im ganzen Raum, aufgehalten wird er nur
  -- von dessen Waenden (sight = dieselben ohne offene Durchgaenge, fuer die Kamera). room = { first, last (Segmente), route (Weg, der im Raum endet), enter(x, z) (steht das Kart von dort
  -- schon im Raum?), walls = { { ax, az, bx, bz } }, goal(x, z) (wohin ein Kart gedreht wird, das vor einer Wand steht) }
  local KART_R, BACK = 1.35, 2.6            -- halbe Breite des Karts; weiter als 150 Grad dreht man sich nicht gegen die Fahrtrichtung

  --- Findet z und x auf der Hauptstrecke zum Ort (wx, wz), ausgehend von einer Stelle in der Naehe.
  local function solve(z, x, wx, wz)
    local h = G.SEG_LEN * 0.05
    for _ = 1, 5 do
      local px, _, pz = G.evalTrack3D(z, x)
      local ax, _, az = G.evalTrack3D(z + h, x)
      local bx, _, bz = G.evalTrack3D(z, x + 0.05)
      local ux, uz, vx, vz = (ax - px) / h, (az - pz) / h, (bx - px) / 0.05, (bz - pz) / 0.05
      local ex, ez, det = wx - px, wz - pz, ux * vz - uz * vx
      if abs(det) < 1e-9 or ex * ex + ez * ez < 1e-6 then break end
      z = z + G.clamp((ex * vz - ez * vx) / det, -G.SEG_LEN, G.SEG_LEN)
      x = x + G.clamp((ux * ez - uz * ex) / det, -1, 1)
    end
    return z, x
  end

  ROUTES.solve = solve

  --- Schiebt den Kreis um (x, z) aus den Waenden. Liefert Ort und Richtung weg von der Wand.
  local function pushOut(walls, x, z, r)
    local nx, nz
    for _ = 1, 3 do
      local deep, dx, dz = 0, 0, 0
      for _, w in ipairs(walls) do
        local ex, ez = w[3] - w[1], w[4] - w[2]
        local t = G.clamp(((x - w[1]) * ex + (z - w[2]) * ez) / (ex * ex + ez * ez), 0, 1)
        local ox, oz = x - w[1] - ex * t, z - w[2] - ez * t
        local d = math.sqrt(ox * ox + oz * oz)
        local need = r + (w[5] or 0) - d
        if need > deep and d > 1e-6 then deep, dx, dz = need, ox / d, oz / d end
      end
      if deep <= 1e-4 then break end
      x, z, nx, nz = x + dx * deep, z + dz * deep, dx, dz
    end
    return x, z, nx, nz
  end

  --- Kamera im freien Raum: wie weit sie vom Kart (px, pz) auf dem Weg nach (cx, cz) kommt, ohne durch eine Wand zu sehen (0..1).
  function ROUTES.roomSight(room, px, pz, cx, cz)
    local best, dx, dz = 1, cx - px, cz - pz
    for _, w in ipairs(room.sight) do
      local ex, ez = w[3] - w[1], w[4] - w[2]
      local det = dx * ez - dz * ex
      if abs(det) > 1e-6 then
        local ax, az = w[1] - px, w[2] - pz
        local t, u = (ax * ez - az * ex) / det, (ax * dz - az * dx) / det
        if t > 0 and t * .95 < best and u >= 0 and u <= 1 then best = t * .95 end      -- knapp davor bleiben
      end
    end
    return best
  end
  function ROUTES.roomPush(room, x, z) return pushOut(room.sight, x, z, 0.9) end

  --- Faehrt way Welteinheiten in Richtung face und gleitet an Waenden entlang. Gemeinsam fuer freie Raeume und die Wiese (core/meadow.lua).
  -- road = Richtung der Strasse, walls = { { ax, az, bx, bz [, halbe Dicke] } }, goal(x, z [, nx, nz]) = wohin es aus einer Ecke geht
  -- (nx, nz = Summe der Richtungen, in die die Waende dort zuletzt geschoben haben;
  -- dritter Wert true = es darf sich rundherum drehen und bleibt dabei bei einer Drehrichtung),
  -- wide = so weit dreht es sich dabei hoechstens von der Strasse weg. Liefert Ort, Richtung und ob es eine Wand beruehrt hat.
  function ROUTES.slide(r, wx, wz, face, road, way, walls, goal, dt, maxSpd, bump, wide)
    local rev = G.FREE.on(r) and r.rev or 0
    local n = max(1, math.ceil(abs(way) / 0.9))
    local hit, touch, px, pz = false, false, 0, 0
    for _ = 1, n do
      local sx, sz = math.sin(face), math.cos(face)
      local x, z, nx, nz = pushOut(walls, wx + sx * way / n, wz + sz * way / n, KART_R)
      wx, wz, touch = x, z, touch or nx ~= nil
      if nx then px, pz = px + nx, pz + nz end
      if nx and rev > 0 then r.rev = r.rev * math.exp(-6 * dt)
      elseif nx and not r.turning and sx * nx + sz * nz < -0.02 then
        -- an der Wand entlang drehen: in die Richtung, in die das Kart schon zeigt, sonst dorthin, wo es weitergeht
        local ax, az = -nz, nx
        local along = ax * sx + az * sz
        if abs(along) < 0.35 then
          local gx, gz = goal(wx, wz)
          along = ax * (gx - wx) + az * (gz - wz)
        end
        if along < 0 then ax, az = -ax, -az end
        local turn = (math.atan(ax, az) - face + pi) % (2 * pi) - pi
        if not hit then
          hit = true
          local hard = -(sx * nx + sz * nz)
          if hard > 0.3 and (r.wallBumpCd or 0) <= 0 then bump(turn > 0 and -1 or 1, hard > 0.6 and r.speed > maxSpd * 0.55) end
        end
        if (r.stuck or 0) < 0.2 then face = face + G.clamp(turn, -4.5 * dt / n, 4.5 * dt / n) end
      end
    end
    -- In einer Ecke geht es weder links noch rechts weiter: Das Kart wird langsam und dreht sich von selbst zum Ausgang
    -- (Es steht auch, wer zwischen zwei Waenden nur hin und her zittert: gemessen wird der Weg seit dem letzten Merkpunkt)
    local at = r.roomAt
    if not at then at = { x = wx, z = wz, t = 0 } r.roomAt = at end
    at.nx, at.nz = (at.nx or 0) + px, (at.nz or 0) + pz
    if (wx - at.x) ^ 2 + (wz - at.z) ^ 2 > 1.4 or way < 3 * dt then at.x, at.z, at.t, at.nx, at.nz = wx, wz, 0, px, pz else at.t = at.t + dt end
    if touch and at.t > 0.3 then r.stuck, at.t = 0.8, 0          -- eine gute halbe Sekunde Zeit zum Herausdrehen
    else r.stuck = max(0, (r.stuck or 0) - dt) end
    if r.stuck > 0.2 then
      local gx, gz, around = goal(wx, wz, at.nx, at.nz)
      local want = G.clamp((math.atan(gx - wx, gz - wz) - road + pi) % (2 * pi) - pi, -wide, wide)
      local off = want - ((face - road + pi) % (2 * pi) - pi)
      if around then
        off = (off + pi) % (2 * pi) - pi
        if abs(off) > 1.5 then
          r.stuckDir = r.stuckDir or (off < 0 and -1 or 1)
          off = abs(off) * r.stuckDir
        end
      end
      face = face + G.clamp(off, -5 * dt, 5 * dt)
      r.speed = max(maxSpd * 0.25, r.speed * math.exp(-3 * dt))
    else r.stuckDir = nil end
    return wx, wz, face, touch
  end

  --- Ein Schritt des eigenen Fahrers im freien Raum. Liefert den Fortschritt auf der Strecke oder nil, wenn er nicht in einem ist.
  -- bump(seite, hart) = Anstossen (PHYS)
  function ROUTES.roomStep(r, dt, maxSpd, bump)
    local si, seg = segOf(r.z), nil
    if r.route then
      local room = r.route.room
      if not room or si < r.route.from + 10 then return nil end
      local wx, _, wz, tx, _, tz = G.evalTrack3D(r.z, r.x, r.route)
      if not room.enter(wx, wz) then return nil end
      local i, t, d = locate(mainSeg, room.first, room.last, wx, wz)
      if not i then return nil end
      local face, rt = math.atan(tx, tz) + (r.relYaw or 0), r.route
      r.z, r.x = solve((i - 1 + t) * G.SEG_LEN, d / mainSeg(i).hw, wx, wz)
      local _, _, _, mx, _, mz = G.evalTrack3D(r.z, r.x)
      r.relYaw = (face - math.atan(mx, mz) + pi) % (2 * pi) - pi
      ROUTES.done(r, rt, true)
      r.free, seg, si = room, mainSeg(i), i
    else
      seg = mainSeg(si)
      if seg.room then r.free = seg.room
      elseif r.free then
        local room = r.free
        local wall = r.x < 0 and seg.wallL or seg.wallR
        -- hinter dem Ausgang gelten wieder die Grenzen der Strecke, aber erst, wenn das Kart dazwischen steht
        if si < room.first - 6 or si > room.last + 3 or si > room.last and abs(r.x) <= (wall or 1) then r.free = nil end
      end
    end
    local room = r.free
    if not room then return nil end
    local wx, _, wz, tx, _, tz = G.evalTrack3D(r.z, r.x)
    local wide = G.FREE.on(r) and pi or BACK                -- freies Fahren: auch ganz umdrehen
    local rev = G.FREE.on(r) and r.rev or 0
    local face = math.atan(tx, tz) + G.clamp(r.relYaw or 0, -wide, wide)
    local way = (r.speed - rev) * (seg.ds or 4.8) / G.SEG_LEN * dt
    local touch
    wx, wz, face, touch = ROUTES.slide(r, wx, wz, face, math.atan(tx, tz), way, room.walls, room.goal, dt, maxSpd, bump, BACK)
    local z, x = solve(r.z, r.x, wx, wz)
    local _, _, _, mx, _, mz = G.evalTrack3D(z, x)
    local step = z - r.z
    r.x = x
    r.relYaw = G.clamp((face - math.atan(mx, mz) + pi) % (2 * pi) - pi, -wide, wide)
    return step, touch
  end

  --- Umleitung: Das Kart steht schon auf ihrem Anfang, es wechselt nur die Zaehlung.
  local function takeDetour(r, rt)
    r.route, r.rtGoal, r.rtGateDone, r.rtPad, r.rtWaitAt, r.rtInAt = rt, nil, false, 0, nil, rt.from
    if rt.onEnter then rt.onEnter(r) end
  end

  -- Steht das Kart neben der Hauptstrecke auf dem Belag einer Route? Dann gehoert es ab jetzt dorthin.
  local function crossIn(r, si)
    if abs(r.x) <= 1.0 or r.finished or (G.fallTimer or 0) > 0 then return false end
    local x, y, z
    for _, rt in ipairs(ROUTES.list) do
      local last = ROUTES.entryEnd(rt)
      if rt.open and not rt.detour and rt.parent == r.route and si >= rt.from - 2 and si <= last + 3 and r.x * rt.side > 1.0 then
        if not x then x, y, z = G.evalTrack3D(r.z, r.x, r.route) end
        local i, t, d, h = locate(function(k) return rt.segs[k] end, max(rt.from, si - NEAR), min(last, si + NEAR), x, z)
        if i and abs(d) < rt.segs[i].hw * 0.97 and abs(h - y) < STEP_UP then
          if rt.task == "pfand" and not r.item then      -- ohne Pfand gar nicht erst hineinfahren
            local key = rt.id * 100 + (r.lap or 1)       -- einmal je Runde Bescheid sagen
            if r.rtSeen ~= key then r.rtSeen = key; G.showBubble(GATE_TASKS.pfand.need, 1.6, G.C.orange) end
            return false
          end
          moveTo(r, ROUTES.segFor(r, si), rt.segs[i], rt, i, t, d, x, z)
          r.route, r.rtGoal, r.rtGateDone, r.rtPad, r.rtWaitAt, r.rtInAt = rt, nil, false, 0, nil, i
          return true
        end
      end
    end
    return false
  end

  -- Ist das Kart ueber den Rand der Route gefahren oder schon ganz auf der Hauptstrecke? Dann gehoert es wieder dorthin.
  local function crossOut(r, si)
    local rt, s = r.route, r.route.segs[si]
    if rt.detour or not s or s.apart > 3.0 or (G.fallTimer or 0) > 0 then return false end
    local x, y, z = G.evalTrack3D(r.z, r.x, rt)
    local seg = rt.parent and function(k) return rt.parent.segs[k] end or mainSeg
    local i, t, d, h = locate(seg, si - NEAR, si + NEAR, x, z)
    if not i or abs(h - y) >= STEP_UP then return false end
    local m = seg(i)
    local lane = abs(d) / m.hw
    if lane < ON_MAIN or (abs(r.x) > 1.02 and lane < ROUTES.reach(m, d)) then
      moveTo(r, s, m, rt.parent, i, t, d, x, z)
      ROUTES.done(r, rt, si >= rt.to - 12)
      return true
    end
    return false
  end

  --- So weit aussen (|x|) darf man auf der Hauptstrecke auf dieser Seite noch stehen, wenn man von einer Route kommt.
  function ROUTES.reach(m, d)
    if m.gap then return 1.0 end
    local wall = (d < 0) and m.wallL or (d > 0) and m.wallR
    if wall then return min(wall, 1.5) end
    return m.solidGround and G.VERGE.edge(m, d) or 1.2
  end

  --- Der eigene Fahrer hat sich seitlich bewegt: Bahn wechseln, wenn sein Kart jetzt auf der anderen steht.
  -- Gibt true zurueck, wenn gewechselt wurde.
  function ROUTES.cross(r)
    if #ROUTES.list == 0 then return false end
    local si = segOf(r.z)
    if r.route and crossOut(r, si) then return true end
    return crossIn(r, si)
  end

  --- Wie stark die Route gerade von selbst mitlenkt: kurz nach der Einfahrt gar nicht, danach sanft zunehmend.
  --- Nur mit eingeschalteter Lenkhilfe (Einstellungen > Steuerung, ab Werk aus), sonst lenkt allein der Fahrer.
  function ROUTES.leadNow(r)
    local rt = r.route
    if not (G.assistOn and rt and rt.lead) then return 0 end
    return rt.lead * G.clamp((segOf(r.z) - (r.rtInAt or rt.from) - 4) / LEAD_IN, 0, 1)
  end

  --- Route verlassen. through = am vorgesehenen Ende, also geschafft
  function ROUTES.done(r, rt, through)
    r.route, r.rtSeen, r.rtInAt = rt.parent, nil, nil
    r.rtMerge = 0.9          -- so lange schiebt eine Wand neben der Einmuendung sanft, statt zu bremsen (PHYS)
    if not through then return end
    if rt.endBoost then r.boostTimer = max(r.boostTimer or 0, rt.endBoost) end
    if r.isPlayer and rt.winTxt and not r.rtFailed then G.showBubble(rt.winTxt, 1.3, G.C.green) end
  end

  local function leave(r)
    local rt = r.route
    local m = baseSegs(rt)[rt.to]
    r.x = rt.laneB + r.x * rt.segs[rt.to].hw / m.hw
    if not r.isPlayer then r.x = G.clamp(r.x, -1.0, 1.0) end
    r.targetLane = rt.detour and r.x or rt.sideB * 0.5
    ROUTES.done(r, rt, true)
  end

  --- Gescheitert: zurueck auf die Hauptstrecke kurz vor der Abzweigung.
  function ROUTES.fail(r, txt, snd)
    local rt = r.route
    if not rt then return end
    r.route, r.rtGoal = rt.parent, nil
    r.z, r.x, r.relYaw = ((rt.back or rt.from - 2) - 1) * G.SEG_LEN, -rt.side * 0.25, 0
    r.targetLane = r.x
    r.speed = G.SPEED_TIERS[G.speedTier].maxSpd * 0.50
    r.boostTimer, r.postBoostTarget, r.stallTimer, r.blinkTimer = 0, nil, 0, 1.2
    G.PHYS.playAt(snd or "bump", r)
    if r.isPlayer then
      G.releaseDrift(false)
      G.hopZ, G.hopVz, G.airAlt, G.airVy = 0, 0, 0, 0
      G.cam3dReady = false
      if txt then G.showBubble(txt, 1.8, G.C.orange) end
    end
  end

  -- Inseln: zwischen den Pads muss das Kart in der Luft sein
  local function stepPads(r, rt)
    local on
    r.rtPad = r.rtPad or 0   -- fehlt, wenn ein Mitspieler hier an den Computer uebergeben wurde
    for k, p in ipairs(rt.pads) do if r.z >= p[1] and r.z <= p[2] then on = k break end end
    local first, last = rt.pads[1], rt.pads[#rt.pads]
    local maxSpd = G.SPEED_TIERS[G.speedTier].maxSpd
    if not r.isPlayer then
      if r.rtDoomed and r.z > (rt.pads[r.rtDoomed][2]) then G.SPLASH.at(r) ROUTES.fail(r) return end
      if on and on > r.rtPad then r.rtPad = on; r.boostTimer = max(r.boostTimer, PAD_BOOST) end
      return
    end
    if (G.hopZ or 0) > 3 or r.z < first[1] or r.z > last[2] then return end
    if not on then
      if r.z < rt.pads[2][1] then        -- Sprungbrett am Ufer: der erste Huepfer geht von allein
        G.hopVz, r.squashY = 310, -0.16
        G.hopZ = 4
        sfx.play("hop")
      elseif not r.rtSaved then          -- einmal pro Rennen: nass, langsam, aber weiter
        r.rtSaved = true
        G.hopZ, G.hopVz = 4, 430
        r.speed, r.boostTimer, r.squashY = min(r.speed, maxSpd * 0.55), 0, 0.22
        G.SPLASH.at(r, 0.8)
        G.showBubble("NASSE PFOTEN! HUEPFEN: " .. ROUTES.key("hop"), 1.8, G.C.amber)
      else
        for k = 1, #rt.pads - 1 do       -- mitten in die Luecke, nicht halb ins naechste Blatt oder Ufer
          local p, q = rt.pads[k][2], rt.pads[k + 1][1]
          if r.z > p and r.z < q then r.z = (p + q) / 2 break end
        end
        G.SPLASH.start(r, function() ROUTES.fail(r, rt.missTxt, "hop") end)
      end
      return
    end
    if on > r.rtPad then
      r.rtPad = on
      r.boostTimer = max(r.boostTimer, (on == #rt.pads) and PAD_FINAL or PAD_BOOST)
      r.squashY = 0.16
      sfx.play((on == #rt.pads) and "milk" or "hop")
    end
  end

  -- Genauer Sprung: ueber der Luecke muss das Kart in der Luft sein. Wer die Rampe verfehlt oder zu langsam
  -- ist, haengt im Hindernis.
  local RAMP_BACK, RAMP_H, RAMP_EDGE = 2, 1.7, 0.10      -- der Keil beginnt so viele Segmente vor rt.leap.kick, seine Hoehe, weiche Seitenkante
  --- Hoehe der schmalen Sprungrampe ueber der Bahn an der Stelle (zPos, x). Hinter der Kante laeuft sie als Flugbahn aus, damit das Kart
  --- nicht durchsackt. Strecken mit solidKick heben ihre Fahrbahn selbst an.
  function ROUTES.rampLift(rt, zPos, x)
    if rt.solidKick then return 0 end
    local a, lip, land = rt.leap.kick - RAMP_BACK, rt.leap.kick + 1, rt.leap.to + 1
    local p = zPos / G.SEG_LEN + 1
    if p <= a or p >= land then return 0 end
    local side = 1 - max(0, abs(x) - (rt.kickHalf or 0.38)) / RAMP_EDGE
    if side <= 0 then return 0 end
    return RAMP_H * side * (p <= lip and (p - a) / (lip - a) or 1 - ((p - lip) / (land - lip)) ^ 2)
  end

  local function stepLeap(r, rt, si)
    if si < rt.leap.from or si > rt.leap.to then return end
    local over
    if r.isPlayer then over = (G.airAlt or 0) > 0 or (G.hopZ or 0) > 3 else over = not r.rtDoomed end
    if over then return end
    if r.isPlayer and si > rt.leap.to - (rt.leap.grace or 0) then      -- nur knapp zu kurz: die Vorderpfoten erwischen die Kante
      G.hopZ, G.hopVz, r.squashY = 6, 240, 0.16
      r.speed = r.speed * 0.85
      sfx.play("hop")
      G.showBubble("KRALLEN RAUS! GERADE NOCH!", 1.3, G.C.green)
      return
    end
    ROUTES.fail(r, rt.missTxt)
  end

  --- Seitlich von einer Bahn gerutscht, neben der gleich hoch die Hauptstrecke liegt (slideOff): weiter auf der Hauptstrecke,
  --- langsamer, aber ohne Zuruecksetzen.
  local function slideOff(r, rt, si)
    local x, _, z = G.evalTrack3D(r.z, r.x, rt)
    local i, t, d = locate(mainSeg, si - NEAR, si + NEAR, x, z)
    if not i then return ROUTES.fail(r, rt.missTxt, "hop") end
    moveTo(r, rt.segs[si], mainSeg(i), nil, i, t, d, x, z)
    ROUTES.done(r, rt, false)
    r.landLim, r.landRate = 0.85, 2.6                    -- PHYS schiebt das Kart damit sanft ganz auf die Fahrbahn
    r.speed, r.boostTimer, r.squashY = min(r.speed, G.SPEED_TIERS[G.speedTier].maxSpd * 0.6), 0, 0.16
    G.hopZ, G.hopVz = 4, 200
    sfx.play("hop")
    G.showBubble(rt.missTxt, 1.5, G.C.orange)
  end

  --- Nach jedem Fortschritt von r.z: abzweigen, Aufgaben pruefen, einmuenden.
  function ROUTES.advance(r)
    if r.isRemote or #ROUTES.list == 0 or (r.isPlayer and G.SPLASH.busy()) then return end
    local si = segOf(r.z)
    if not r.route then
      for _, o in ipairs(ROUTES.list) do
        if o.detour and o.open and si >= o.from and si <= o.from + 2 and not G.FREE.against(r) then takeDetour(r, o)
        elseif o.detour and o.open and si < o.to and si >= o.to - 3 and G.FREE.against(r) then      -- von hinten auf die Umleitung
          r.x = (r.x - o.laneB) * baseSegs(o)[o.to].hw / o.segs[o.to].hw
          r.route, r.rtGoal, r.rtGateDone, r.rtPad, r.rtWaitAt, r.rtInAt = o, nil, true, 0, nil, o.from
        end
      end
    end
    local rt = r.route
    if rt then
      if si < rt.from and G.FREE.against(r) then                  -- zur Einfahrt wieder hinaus
        r.x = rt.laneA + r.x * rt.segs[rt.from].hw / baseSegs(rt)[rt.from].hw
        ROUTES.done(r, rt, false)
        return
      end
      if si >= rt.to or si < rt.from - 4 then leave(r) return end
      if r.isPlayer and crossOut(r, si) then return end
      if rt.gate and not r.rtGateDone and si >= rt.gate then
        local task = GATE_TASKS[rt.task]
        local ok
        if r.isPlayer then ok = task.ok(r, rt) else ok = not r.rtDoomed; if ok and rt.task == "pfand" then r.item = nil end end
        -- Steht das Tor sichtbar offen, weil gerade ein anderer hindurch ist, kommt man auch ohne eigene Aufgabe durch
        local after = r.isPlayer and not ok and rt.doorT > 0.45
        ok = ok or after
        if r.isPlayer and not ok then     -- vor dem Tor warten, bis die Aufgabe erledigt ist
          local now = game.time()
          if not r.rtWaitAt then
            r.rtWaitAt, r.squashY = now, 0.18
            G.camShake = max(G.camShake or 0, 0.14)
            sfx.play("bump")
            G.showBubble(task.need, 1.6, G.C.orange)
          end
          if now - r.rtWaitAt < GATE_WAIT then
            r.z = (rt.gate - 1) * G.SEG_LEN - 20
            r.speed, r.boostTimer, r.stallTimer = 0, 0, 0
            return
          end
          ok = true
        end
        if ok then
          r.rtGateDone, rt.passUntil = true, game.time() + 0.8
          if r.isPlayer then
            sfx.play("milk")
            G.showBubble(after and "Noch schnell mit durchgehuscht!" or rt.doneTxt or task.done, 1.4, G.C.green)
          end
        else
          ROUTES.fail(r)
        end
      elseif rt.pads then
        stepPads(r, rt)
      elseif rt.leap then
        stepLeap(r, rt, si)
      elseif rt.edge and r.isPlayer and abs(r.x) > EDGE and si >= rt.edge[1] and si <= rt.edge[2]
             and (G.airAlt or 0) <= 0 and (G.hopZ or 0) <= 3 then
        if rt.slideOff then return slideOff(r, rt, si) end
        G.SPLASH.start(r, function() ROUTES.fail(r, rt.missTxt, "hop") end)
      elseif not r.isPlayer and r.rtDoomed and not rt.detour and si >= rt.from + floor((rt.to - rt.from) * 0.6) then
        ROUTES.fail(r, nil, "spin")
      end
      if not rt.detour then return end        -- nur auf einer Umleitung kann noch eine Weiche kommen
    end
    if r.isPlayer then if not r.field then crossIn(r, si) end return end      -- auf der Wiese entscheidet MEADOW.step
    for _, o in ipairs(ROUTES.list) do
      if not o.detour and o.parent == r.route and si >= o.from and si <= o.from + 2 then
        if r.rtSeen ~= o then
          r.rtSeen = o
          if o.open and not r.finished and r.rtGoal == o then enter(r, o) end
        end
        return
      end
    end
    r.rtSeen = nil
  end

  --- Computergegner: entscheidet je Runde einmal vor der Abzweigung, ob er sich die Route zutraut.
  --- Liefert die Spur, auf die er zuhalten soll, oder nil.
  function ROUTES.planAI(r, segIdx)
    for _, rt in ipairs(ROUTES.list) do
      local d = (rt.from - segIdx) % G.NUM_SEGS
      if d > 0 and d <= 16 and not rt.detour and rt.parent == r.route then
        r.rtLap = r.rtLap or {}
        local lap = r.lap + ((segIdx > rt.from) and 1 or 0)   -- Abzweigung liegt erst hinter der Startlinie
        if r.rtLap[rt.id] ~= lap then
          r.rtLap[rt.id] = lap
          local wants, fine = ROUTES.aiWants(r, rt.paws)
          wants = wants and rt.open
          if rt.task == "pfand" and not r.item then wants = false end
          r.rtGoal = wants and rt or nil
          r.rtDoomed = (wants and not fine) and (rt.pads and math.random(1, #rt.pads - 1) or 1) or nil
        end
        if r.rtGoal == rt then
          if rt.task == "miau" and not r.rtDoomed and d <= 3 and rt.doorUntil < game.time() + 1.5 then
            G.FUN.callFrom(r.kartSlot)
          end
          return rt.side * 0.85
        end
      end
    end
  end

  --- Hoehe, in der ein Computergegner oder Mitspieler ueber das Wasser zwischen zwei Inseln huepft.
  function ROUTES.hopVis(r)
    local rt = r.route
    if not (rt and rt.pads) then return 0 end
    for k = 1, #rt.pads - 1 do
      local a, b = rt.pads[k][2] - 220, rt.pads[k + 1][1] + 220
      if r.z > a and r.z < b then
        local u = (r.z - a) / (b - a)
        return 4 * u * (1 - u) * 1.5
      end
    end
    return 0
  end

  --- true, wenn Kart r in Hoerweite einer noch geschlossenen Miau-Tuer ist.
  function ROUTES.wantsCall(r)
    for _, rt in ipairs(ROUTES.list) do
      local d = rt.task == "miau" and rt.open and rt.gate - segOf(r.z)
      if d and d >= 0 and d <= CALL_SEGS and rt.doorUntil < game.time() then return true end
    end
    return false
  end

  --- Jemand ruft: Miau-Tueren in Hoerweite gehen auf.
  function ROUTES.onCall(slot)
    local r = G.racers[slot]
    if not r then return end
    for _, rt in ipairs(ROUTES.list) do
      if rt.task == "miau" and rt.open then
        local d = rt.gate - segOf(r.z)
        if d >= 0 and d <= CALL_SEGS then
          if rt.doorUntil < game.time() then G.PHYS.playAt("click", r) end
          rt.doorUntil = game.time() + DOOR_OPEN
        end
      end
    end
  end

  -- Bruechige Bahn: Jedes Geraet zaehlt selbst mit, wer darauffaehrt (die Route jedes Karts steht im Paket).
  local function countCrossings()
    for _, r in ipairs(G.racers or {}) do
      if r.route ~= r.rtOn then
        r.rtOn = r.route
        local rt = r.route
        if rt and rt.brittle then
          rt.uses = rt.uses + 1
          G.PHYS.playAt("hiss", r)
          if rt.uses >= rt.brittle and rt.open then
            rt.open, rt.brokenAt = false, game.time()
            if not r.isPlayer then G.showBubble(rt.brokenTxt, 1.6, G.C.padCyan) end
          end
        end
      end
    end
  end

  --- Je Physikschritt: Torbewegung, Drift-Beweis des eigenen Fahrers, Ueberfahrten.
  function ROUTES.update(dt, now)
    ROUTES.raceLap()
    countCrossings()
    if G.drifting and G.driftTier(G.driftCharge) >= DRIFT_LEVEL then ROUTES.driftAt = now end
    local pl = G.MP.localPlayer()
    local on = pl and pl.route
    if on and on.task == "drift" and GATE_TASKS.drift.ok() then on.doorUntil = now + 0.3 end
    -- Tore und Klappen gehen auch fuer Mitspieler auf: beim Durchfahren und beim Drift-Tor schon vorher
    for _, r in ipairs(G.racers or {}) do
      local rt = r.isRemote and r.route
      if rt and rt.gate then
        local d = segOf(r.z) - rt.gate
        r.rtGateDone = d >= 0
        if d >= 0 and d <= 6 then rt.passUntil = max(rt.passUntil or 0, now + 0.4) end
        if d < 0 and rt.task == "drift" and r.driftProof then rt.doorUntil = max(rt.doorUntil, now + 0.3) end
      end
    end
    for _, rt in ipairs(ROUTES.list) do
      local want = (max(rt.doorUntil, rt.passUntil or 0) > now or (rt.shutter and rt.open)) and 1 or 0
      rt.doorT = rt.doorT + G.clamp(want - rt.doorT, -4 * dt, 7 * dt)
    end
  end

  -- ===== Anleitung =====

  local KEYS = {
    touch = { hop = "Drift antippen", miau = "Kart antippen", drift = "Drift + Lenken" },
    keys  = { hop = "Leertaste",      miau = "Taste Q",       drift = "Leertaste + Lenken" },
  }

  --- Womit loest dieser Fahrer gerade "hop", "miau" oder "drift" aus?
  function ROUTES.key(what)
    local pad = G.inSource == "gamepad" or (G.inSource ~= "touch" and G.MP.hasPad)
    if pad then                                        -- je nach Tastenprofil des Controllers
      local key = G.PADS.keyFor(what == "miau" and "miau" or "drift")
      if not key then return "keine Taste belegt" end
      return what == "drift" and key .. " + Lenken" or "Taste " .. key
    end
    return KEYS[G.IN.usesKeys() and "keys" or "touch"][what]
  end

  --- Was muss ich vor der Abzweigung wissen? Text, Farbe
  local function guideAhead(rt, pl)
    local C = G.C
    if rt.task == "miau" then return "Miau rufen (" .. ROUTES.key("miau") .. ")", C.amber end
    if rt.task == "pfand" then
      if pl.item and pl.rouletteTimer <= 0 then return "Item gegen Durchfahrt", C.green end
      return "Nur mit Item", C.red
    end
    if rt.task == "drift" then return "Driften! (" .. ROUTES.key("drift") .. ")", C.amber end
    if rt.leap then return "Mit Schwung mittig auf die Rampe", C.amber end
    if rt.brittle then
      local n = rt.brittle - rt.uses
      return (n > 1) and "Eis haelt noch " .. n .. " Karts" or "Eis haelt noch ein Kart!", (n > 1) and C.amber or C.red
    end
    if rt.pads then return "Huepfen (" .. ROUTES.key("hop") .. ")", C.amber end
    if rt.aheadTxt then return rt.aheadTxt, C.amber end
    if rt.walls then return "Freie Fahrt", C.green end
    return "Schmal! Mitte halten", C.amber
  end

  --- Und was auf der Route selbst? Text, Farbe, dringend (blinkt gross)
  local function guideOn(rt, pl)
    local C = G.C
    if rt.gate and not pl.rtGateDone then
      if rt.task == "drift" then
        if GATE_TASKS.drift.ok() then return "Tor offen! Durch!", C.green end
        return "Driften, bis es funkelt! " .. ROUTES.key("drift"), C.amber, true
      end
      if rt.task ~= "miau" then return "Pfand bereithalten", C.green end
      if rt.doorUntil > game.time() then return "Klappe offen! Durch!", C.green end
      return "Miau! " .. ROUTES.key("miau"), C.amber, true
    end
    if rt.leap then
      if segOf(pl.z) <= rt.leap.kick then return "Vollgas! Mitte der Rampe treffen", C.amber end
      return nil
    end
    if rt.pads then
      for k = 1, #rt.pads - 1 do
        local toEdge = rt.pads[k][2] - pl.z
        if toEdge > 0 then
          if k == 1 then return "Sprungbrett! Danach: " .. ROUTES.key("hop"), C.amber end
          if toEdge < pl.speed * HOP_CUE then return "Jetzt! " .. ROUTES.key("hop"), C.green, true end
          return "Gleich huepfen ...", C.amber
        end
      end
    elseif not rt.walls then
      return "Mitte halten", C.amber
    end
  end

  --- Zeile fuer die Anleitungstafel des eigenen Fahrers: Text, Farbe, dringend, Seite (-1/1 = Pfeil) oder nil;
  --- kurz vor der Abzweigung dazu die Pfotenzahl fuer den grossen Pfeil am Bildrand.
  function ROUTES.guide(pl)
    if pl.finished or pl.strayZ or G.SPLASH.busy() or G.FREE.back(pl) then return nil end      -- falsch herum stimmen die Seiten nicht
    if pl.route and not pl.route.detour then return guideOn(pl.route, pl) end
    if G.CLASSIC.def then return G.CLASSIC.guide(pl) end
    local si = segOf(pl.z)
    local function bypassed(rt)        -- liegt an einem Stueck, um das gerade alle umgeleitet werden
      for _, o in ipairs(ROUTES.list) do
        if o.detour and o.open and rt ~= o and not rt.parent and rt.from >= o.from and rt.from < o.to - 2 then return true end
      end
      return false
    end
    local function ahead(rt)           -- zweigt von der Bahn ab, auf der man faehrt, oder gleich hinter der Umleitung
      return rt.parent == pl.route or pl.route and not rt.parent and rt.from >= pl.route.to - 2
    end
    for _, rt in ipairs(ROUTES.list) do
      local d = bypassed(rt) and 0 or (rt.from - si) % G.NUM_SEGS
      if ahead(rt) and rt.open and d > 0 and d <= GUIDE_SEGS then
        local txt, col = guideAhead(rt, pl)
        local useful = rt.task ~= "pfand" or pl.item
        return rt.name .. ": " .. txt, col, false, rt.side, useful and d <= ARROW_SEGS and rt.paws or nil
      end
      if ahead(rt) and (rt.shutter or rt.brittle) and not rt.open and d > 0 and d <= GUIDE_SEGS * 0.6 then
        return rt.name .. ": " .. (rt.brittle and "Eingebrochen" or "Gerade zu"), G.C.red
      end
    end
  end

  --- Verlauf aller Routen fuer die Uebersichtskarte: { { col, {x, y}, .. }, .. } in Bildpunkten.
  -- Den Massstab liefert die Karte der Hauptstrecke (G.mapPts), er wird aus drei ihrer Punkte berechnet.
  function ROUTES.mapLines()
    if ROUTES.map then return ROUTES.map end
    local out, n, pts = {}, G.NUM_SEGS, G.mapPts
    ROUTES.map = out
    if #ROUTES.list == 0 or not pts[n] then return out end
    local best, a, b, c = 0, nil, nil, nil      -- drei moeglichst weit gespreizte Punkte
    for k = 0, 5 do
      local i, j, l = 1 + k * floor(n / 18), 1 + k * floor(n / 18) + floor(n / 3), 1 + k * floor(n / 18) + floor(2 * n / 3)
      local p, q, s = G.segs[i], G.segs[j], G.segs[l]
      local det = (p.inside or q.inside or s.inside) and 0 or abs((q.wx - p.wx) * (s.wz - p.wz) - (s.wx - p.wx) * (q.wz - p.wz))
      if det > best then best, a, b, c = det, i, j, l end
    end
    if best < 1 then return out end
    local A, B, D = G.segs[a], G.segs[b], G.segs[c]
    local ux, uz, vx, vz = B.wx - A.wx, B.wz - A.wz, D.wx - A.wx, D.wz - A.wz
    local det = ux * vz - vx * uz
    -- Weltpunkt -> Bildpunkt der Karte
    function ROUTES.mapPoint(wx, wz)
      local dx, dz = wx - A.wx, wz - A.wz
      local u, v = (dx * vz - vx * dz) / det, (ux * dz - dx * uz) / det
      return floor(pts[a].x + u * (pts[b].x - pts[a].x) + v * (pts[c].x - pts[a].x)),
             floor(pts[a].y + u * (pts[b].y - pts[a].y) + v * (pts[c].y - pts[a].y))
    end
    for _, rt in ipairs(ROUTES.list) do
      local line = { rt = rt, col = ROUTES.PAW_COL[rt.paws] }
      for i = rt.from, rt.to, max(3, floor((rt.to - rt.from) / (rt.detour and 24 or 8))) do
        local s = rt.segs[i]
        if not s.inside then
          local x, y = ROUTES.mapPoint(s.wx, s.wz)
          line[#line + 1] = { x = x, y = y }
        end
      end
      out[#out + 1] = line
    end
    return out
  end

  -- ===== Zeichnen =====

  ROUTES.PAW_COL = { "green", "amber", "violet" }   -- leicht, mittel, schwer (Rot heisst nur: gesperrt)

  --- Schild mit 1 bis 3 Pfoten, quer zur Fahrtrichtung (tx,tz) aufgestellt.
  local function pawSign(x, y, z, s, paws)
    local C = G.C
    local bg = C[ROUTES.PAW_COL[paws]]
    local rx, rz = s.rx, s.rz
    -- Punkt auf der Tafel: u nach rechts, v nach oben, d etwas vor die Tafel (zum Fahrer hin)
    local function pt(u, v, d) return x + rx * u - s.tx * d, y + v, z + rz * u - s.tz * d end
    local function rect(u0, v0, u1, v1, d, col)
      local ax, ay, az = pt(u0, v1, d)
      local bx, by, bz = pt(u1, v1, d)
      local cx, cy, cz = pt(u1, v0, d)
      local ex, ey, ez = pt(u0, v0, d)
      r3d.add_quad(ax, ay, az, bx, by, bz, cx, cy, cz, ex, ey, ez, col, 150, 0)
    end
    local half = 0.7 + paws * 0.75
    rect(-half + 0.25, 0, -half + 0.55, 2.6, 0, C.padDark)
    rect(half - 0.55, 0, half - 0.25, 2.6, 0, C.padDark)
    rect(-half - 0.15, 2.05, half + 0.15, 4.45, 0.08, C.white)
    rect(-half, 2.2, half, 4.3, 0.30, bg)
    for k = 1, paws do
      local u = (k - (paws + 1) / 2) * 1.55
      rect(u - 0.42, 2.45, u + 0.42, 3.15, 0.55, C.white)                                   -- Ballen
      for t = -1, 1 do rect(u + t * 0.40 - 0.15, 3.32 + (t == 0 and 0.22 or 0), u + t * 0.40 + 0.15, 3.72 + (t == 0 and 0.22 or 0), 0.55, C.white) end
    end
  end

  ROUTES.sign = pawSign

  --- Einfahrtsbogen ueber der Abkuerzung, von weitem zu sehen: Farbe und Pfoten zeigen, wie schwer sie ist.
  local function entryArch(rt)
    local C = G.C
    -- Erste Stelle, an der der innere Pfosten neben der Hauptstrecke steht (deren Segmente koennen gegen
    -- die der Route laengs versetzt sein, deshalb die Nachbarn mit pruefen)
    local base, n = baseSegs(rt), G.NUM_SEGS
    local function postFree(i)
      local q = rt.segs[i]
      local o = -rt.side * (q.hw + 0.55)
      local x, z = q.wx + q.rx * o, q.wz + q.rz * o
      for k = i - 14, i + 14 do
        local m = base[(k - 1) % n + 1]
        if m and sqrt((m.wx - x) ^ 2 + (m.wz - z) ^ 2) < m.hw + 1.3 then return false end
      end
      return true
    end
    local s
    for i = rt.from + 1, min(rt.to - 2, rt.from + 24) do
      if postFree(i) then s = rt.segs[i] break end
    end
    if not s then return end
    rt.archAt = s
    local col, half = C[ROUTES.PAW_COL[rt.paws]], s.hw + 0.55
    local up = rt.archUp or 0             -- am Steilhang hoeher haengen, sonst faehrt die Kamera durch die Tafel
    local low, high = ARCH_LOW + up, ARCH_HIGH + up
    -- Punkt der Tafel: u nach rechts, y hoch, d etwas zum Fahrer hin
    local function rect(u0, y0, u1, y1, d, c)
      local ax, az, bx, bz = s.wx + s.rx * u0 - s.tx * d, s.wz + s.rz * u0 - s.tz * d, s.wx + s.rx * u1 - s.tx * d, s.wz + s.rz * u1 - s.tz * d
      r3d.add_quad(ax, s.wy + y1, az, bx, s.wy + y1, bz, bx, s.wy + y0, bz, ax, s.wy + y0, az, c, 260, 0)
    end
    for side = -1, 1, 2 do
      local x, z = s.wx + s.rx * half * side, s.wz + s.rz * half * side
      for k = 0, 3 + floor(up / 2.1 + 0.5) do     -- geringelte Pfosten in der Farbe der Schwierigkeit
        local y = s.wy - 0.4 + k * 2.1
        r3d.add_box(x - 0.32, y, z - 0.32, x + 0.32, y + 2.1, z + 0.32, (k % 2 == 0) and col or C.white, (k % 2 == 0) and col or C.white,
                    (k % 2 == 0) and col or C.white, C.padDark, 260, 60, 0)
      end
    end
    rect(-half - 0.4, low - 0.2, half + 0.4, high + 0.2, 0.0, C.white)
    rect(-half - 0.15, low, half + 0.15, high, 0.35, col)
    for k = 1, rt.paws do
      local u, y = (k - (rt.paws + 1) / 2) * 2.1, low + 0.35
      rect(u - 0.55, y, u + 0.55, y + 0.95, 0.7, C.white)
      for t = -1, 1 do
        local toe = (t == 0) and 0.28 or 0
        rect(u + t * 0.55 - 0.2, y + 1.15 + toe, u + t * 0.55 + 0.2, y + 1.7 + toe, 0.7, C.white)
      end
    end
  end

  --- Keil vom Rand der Hauptstrecke bis zur Aussenkante der Route: Sie waechst aus der Strasse heraus und laeuft wieder
  --- hinein, statt daneben mit einer geraden Kante anzufangen. quad(x, y, z je Ecke, Segment der Route)
  local LEAD_IN = 7
  function ROUTES.wedge(rt, first, top, quad)
    local i0, dir, side = first and rt.from or rt.to, first and -1 or 1, first and rt.side or rt.sideB
    local base, s = baseSegs(rt), rt.segs[first and rt.from or rt.to]
    local m = base[i0]
    if not m or m.gap or abs(s.wy - m.wy) > 1.2 then return end
    local wide = ((s.wx + s.rx * s.hw * side - m.wx) * m.rx + (s.wz + s.rz * s.hw * side - m.wz) * m.rz) * side - m.hw
    if wide < 0.4 then return end
    local px, py, pz, ax, az
    for k = 0, LEAD_IN do
      local b = base[i0 + dir * k]
      if not b or b.gap then return end
      local u = k / LEAD_IN
      local o = (b.hw + wide * (1 - u) ^ 1.4) * side
      local y = b.wy + top + (s.wy - m.wy) * (1 - u) - 0.03 * u
      local x, z, ix, iz = b.wx + b.rx * o, b.wz + b.rz * o, b.wx + b.rx * (b.hw - 0.3) * side, b.wz + b.rz * (b.hw - 0.3) * side
      if px then
        if side * dir > 0 then quad(ix, y, iz, x, y, z, px, py, pz, ax, py, az, i0) else quad(x, y, z, ix, y, iz, ax, py, az, px, py, pz, i0) end
      end
      px, py, pz, ax, az = x, y, z, ix, iz
    end
  end

  --- Zeichnet eine Route in die Strecke. st: col und tex (Wert oder Funktion(Segment)), us (Belag), edge/edge2 (Randfarben),
  --- wall = { h, col, tex, thick } (Hecke, Regal ...; mit thick auch Oberseite und Aussenwand, nicht auf dem Tab5), lift (Hoehe ueber wy), skirt (Farbe der Boeschung bis unter den Boden)
  --- signOnly = true: nur Pfeile, Bogen und Tor (die Bahn zeichnet die Strecke selbst)
  --- thick + side (Dicke und Seitenfarbe einer schwebenden Bahn), arch = false (kein Einfahrtsbogen, z. B. unter niedrigen Decken)
  function ROUTES.paint(rt, st)
    local R3H, lift = G.R3H, st.lift or 0.36
    rt.top = not st.signOnly and lift or nil      -- Hoehe des Belags, darauf stehen die 3D-Karts
    local function pick(v, i)
      if type(v) == "function" then return v(i) end
      return v
    end
    local cw = 0.45
    for i = rt.from, st.signOnly and rt.from - 1 or rt.to - 1 do
      local a, b = rt.segs[i], rt.segs[i + 1]
      local za, zb = (i - 1) * G.SEG_LEN, i * G.SEG_LEN
      local solid = true
      if rt.pads and za >= rt.pads[1][2] and za < rt.pads[#rt.pads][1] then solid = false end
      if rt.leap and i >= rt.leap.from and i <= rt.leap.to then solid = false end
      if solid then
        local ha, hb = a.hw, b.hw
        local y0, y1 = a.wy + lift, b.wy + lift
        local function p(s, off) return s.wx + s.rx * off, s.wz + s.rz * off end
        -- Wo die Route noch auf der Hauptstrecke liegt, nur den Teil daneben zeichnen
        local side = (i < (rt.from + rt.to) * 0.5) and rt.side or rt.sideB
        local ia, ib = min(ha, ha + a.apart), min(hb, hb + b.apart)
        local la, lb, ra, rb = -ha, -hb, ha, hb
        if side > 0 then la, lb = -ia, -ib else ra, rb = ia, ib end
        local l0x, l0z = p(a, la); local r0x, r0z = p(a, ra)
        local l1x, l1z = p(b, lb); local r1x, r1z = p(b, rb)
        R3H.addQuadTex(l1x, y1, l1z, r1x, y1, r1z, r0x, y0, r0z, l0x, y0, l0z, pick(st.col, i), 190, 1, pick(st.tex, i), st.us or 0.6, 1.0)
        if a.apart > -1.0 then
          local ec = (floor(i / 2) % 2 == 0) and st.edge or (st.edge2 or st.edge)
          local lo0x, lo0z = p(a, -ha - cw); local lo1x, lo1z = p(b, -hb - cw)
          local ro0x, ro0z = p(a, ha + cw);  local ro1x, ro1z = p(b, hb + cw)
          r3d.add_quad(lo1x, y1 + 0.08, lo1z, l1x, y1, l1z, l0x, y0, l0z, lo0x, y0 + 0.08, lo0z, ec, 120, 1)
          r3d.add_quad(r1x, y1, r1z, ro1x, y1 + 0.08, ro1z, ro0x, y0 + 0.08, ro0z, r0x, y0, r0z, ec, 120, 1)
          if st.skirt and a.apart > 0.5 then
            for s = -1, 1, 2 do
              local u, v = s * (ha + cw), s * (ha + cw + 3.0)
              local ax, az = p(a, u); local bx, bz = p(b, u)
              local cx, cz = p(b, v); local dx, dz = p(a, v)
              r3d.add_quad(bx, y1 + 0.08, bz, ax, y0 + 0.08, az, dx, y0 - 2.4, dz, cx, y1 - 2.4, cz, st.skirt, 170, 1)
            end
          end
        end
        if st.thick and a.apart > 0.3 then   -- schwebende Bahn: Seiten und Unterseite
          local x0, z0 = p(a, -ha - cw); local x1, z1 = p(b, -hb - cw)
          local x2, z2 = p(a, ha + cw);  local x3, z3 = p(b, hb + cw)
          local t = st.thick
          r3d.add_quad(x1, y1 + 0.08, z1, x0, y0 + 0.08, z0, x0, y0 - t, z0, x1, y1 - t, z1, st.side, 190, 1)
          r3d.add_quad(x2, y0 + 0.08, z2, x3, y1 + 0.08, z3, x3, y1 - t, z3, x2, y0 - t, z2, st.side, 190, 1)
          r3d.add_quad(x0, y0 - t, z0, x2, y0 - t, z2, x3, y1 - t, z3, x1, y1 - t, z1, st.side, 150, 1)
        end
        if st.foot and min(a.wy, b.wy) < st.foot and max(a.wy, b.wy) > 0.1 then   -- niedriges Stueck: Seiten bis zum Boden, sonst schaut man darunter durch
          for s = -1, 1, 2 do
            local function at(q, hw, cut)           -- zur Hauptstrecke hin an der Schnittkante des Belags
              if s == -side and q.apart < 0 then return p(q, s * cut) end
              return p(q, s * (hw + cw))
            end
            local x0, z0 = at(a, ha, ia); local x1, z1 = at(b, hb, ib)
            r3d.add_quad(x1, y1 + 0.08, z1, x0, y0 + 0.08, z0, x0, -0.05, z0, x1, -0.05, z1, st.side, 190, 1)
          end
        end
        if a.boost then
          local q0x, q0z = p(a, -ha * 0.5); local q1x, q1z = p(a, ha * 0.5)
          local q2x, q2z = p(b, hb * 0.5);  local q3x, q3z = p(b, -hb * 0.5)
          R3H.addQuadTex(q3x, y1 + 0.12, q3z, q2x, y1 + 0.12, q2z, q1x, y0 + 0.12, q1z, q0x, y0 + 0.12, q0z, st.boostCol or G.C.white, 175, 3, st.turbo, 1.0, 1.0)
        end
        local w = st.wall
        if w and a.apart > 0.8 and b.apart > 0.8 then
          -- Dicke der Wand; zur Hauptstrecke hin nur so viel, wie zwischen beiden Platz ist
          local function depth(q, wallSide)
            if wallSide ~= -((i < (rt.from + rt.to) * 0.5) and rt.side or rt.sideB) then return w.thick end
            return min(w.thick, max(q.apart - 0.8, 0.2))
          end
          for side = -1, 1, 2 do
            local x0, z0 = p(a, side * (ha + 0.7))
            local x1, z1 = p(b, side * (hb + 0.7))
            local h0, h1 = a.wy + w.h, b.wy + w.h
            if side < 0 then x0, z0, x1, z1, h0, h1 = x1, z1, x0, z0, h1, h0 end
            -- Eine ganze Kachel je Stueck: Mit halben Kacheln passte das Muster nicht aneinander, die Hecke zerfiel in Bloecke
            R3H.addQuadTex(x1, h1, z1, x0, h0, z0, x0, a.wy, z0, x1, a.wy, z1, w.col, 170, 0, w.tex, 1.0, 0.6)
            if w.thick and not G.pipeAvail then
              local o0x, o0z = p(a, side * (ha + 0.7 + depth(a, side)))
              local o1x, o1z = p(b, side * (hb + 0.7 + depth(b, side)))
              if side < 0 then o0x, o0z, o1x, o1z = o1x, o1z, o0x, o0z end
              R3H.addQuadTex(o0x, h0, o0z, o1x, h1, o1z, o1x, b.wy, o1z, o0x, a.wy, o0z, w.col, 170, 1, w.tex, 1.0, 0.6)
              R3H.addQuadTex(o1x, h1, o1z, o0x, h0, o0z, x0, h0, z0, x1, h1, z1, w.col, 170, 1, w.tex, 1.0, 0.3)
              for e = -1, 1, 2 do                -- Stirnseite, wo die Wand beginnt oder aufhoert
                local n = rt.segs[(e < 0) and i - 1 or i + 2]
                if not n or n.apart <= 0.8 or (e < 0 and i == rt.from) or (e > 0 and i == rt.to - 1) then
                  local s0 = (e < 0) and a or b
                  local ix, iz = p(s0, side * (s0.hw + 0.7))
                  local ox, oz = p(s0, side * (s0.hw + 0.7 + depth(s0, side)))
                  R3H.addQuadTex(ix, s0.wy + w.h, iz, ox, s0.wy + w.h, oz, ox, s0.wy, oz, ix, s0.wy, iz, w.col, 170, 1, w.tex, 0.3, 0.6)
                end
              end
            end
          end
        end
      end
    end
    if not st.signOnly and not rt.detour then
      for e = 0, 1 do
        ROUTES.wedge(rt, e == 0, min(lift, (G.roadTop or 0.45) - 0.04), function(x0, y0, z0, x1, y1, z1, x2, y2, z2, x3, y3, z3, i)
          R3H.addQuadTex(x0, y0, z0, x1, y1, z1, x2, y2, z2, x3, y3, z3, pick(st.col, i), 190, 1, pick(st.tex, i), st.us or 0.6, 1.0)
        end)
      end
    end
    -- Schmale Rampe fuer den genauen Sprung: Keil mit Streifen, nur so breit, wie sie auch traegt
    if rt.leap and not rt.solidKick then                  -- solidKick: die Strecke hat die Fahrbahn selbst zur Rampe angehoben
      local half, n = rt.kickHalf or 0.38, RAMP_BACK + 1
      local step = (G.detail3d or 1) >= 2 and 1 or n       -- sparsam: ein Stueck ueber die ganze Laenge
      for i = rt.leap.kick - RAMP_BACK, rt.leap.kick, step do
      local a, b = rt.segs[i], rt.segs[i + step]
      local u = (i - rt.leap.kick + RAMP_BACK) / n
      local ha, h = RAMP_H * u, RAMP_H * (u + step / n)
      local y0, y1 = a.wy + lift, b.wy + lift
      for k = 0, 3 do
        local u0, u1 = (-1 + k * 0.5) * half * rt.hw, (-0.5 + k * 0.5) * half * rt.hw
        r3d.add_quad(b.wx + b.rx * u0, y1 + 0.05 + h, b.wz + b.rz * u0, b.wx + b.rx * u1, y1 + 0.05 + h, b.wz + b.rz * u1,
                     a.wx + a.rx * u1, y0 + 0.05 + ha, a.wz + a.rz * u1, a.wx + a.rx * u0, y0 + 0.05 + ha, a.wz + a.rz * u0, (k % 2 == 0) and G.C.red or G.C.white, 170, 1)
      end
      for side = -1, 1, 2 do
        local u = side * half * rt.hw
        if ha == 0 then r3d.add_tri(a.wx + a.rx * u, y0, a.wz + a.rz * u, b.wx + b.rx * u, y1 + h, b.wz + b.rz * u, b.wx + b.rx * u, y1, b.wz + b.rz * u, G.C.orange, 170, 1)
        else r3d.add_quad(a.wx + a.rx * u, y0 + ha, a.wz + a.rz * u, b.wx + b.rx * u, y1 + h, b.wz + b.rz * u, b.wx + b.rx * u, y1, b.wz + b.rz * u, a.wx + a.rx * u, y0, a.wz + a.rz * u, G.C.orange, 170, 1) end
      end
      end
    end
    -- Pfosten und Balken fuer das Tor
    if (rt.gate or rt.shutter) and not rt.door then
      local s, C = rt.segs[rt.gate or rt.shutter], G.C
      local top = s.wy + ((rt.task == "miau") and 4.9 + (rt.rise or 0) or 2.3)
      for side = -1, 1, 2 do
        local o = side * (s.hw + 0.6)
        local x, z = s.wx + s.rx * o, s.wz + s.rz * o
        r3d.add_box(x - 0.45, s.wy, z - 0.45, x + 0.45, top, z + 0.45, C.brown or C.orange, C.brown or C.orange, C.padDark, C.padDark, 170, 61, 0)
      end
      if rt.task == "miau" then
        local w = s.hw + 1.2
        local x0, z0, x1, z1 = s.wx - s.rx * w, s.wz - s.rz * w, s.wx + s.rx * w, s.wz + s.rz * w
        for d = -1, 1, 2 do
          local ox, oz = s.tx * 0.4 * d, s.tz * 0.4 * d
          r3d.add_quad(x0 + ox, top + 0.8, z0 + oz, x1 + ox, top + 0.8, z1 + oz, x1 + ox, top - 0.6, z1 + oz, x0 + ox, top - 0.6, z0 + oz, C.brown or C.orange, 170, 0)
        end
      end
    end
    if rt.detour then return end
    -- Auf der Hauptstrecke fuehren ein farbiger Randstreifen und grosse Pfeile zur Abzweigung
    local col, n, base = G.C[ROUTES.PAW_COL[rt.paws]], G.NUM_SEGS, baseSegs(rt)
    local lift0 = (G.roadTop or 0.45) + 0.09      -- knapp ueber dem Belag, sonst versinken Karts darin
    local function on(s, lane, y) return s.wx + s.rx * s.hw * lane, s.wy + y, s.wz + s.rz * s.hw * lane end
    for k = 1, 16 do
      local a, b = base[(rt.from - k - 1) % n + 1], base[(rt.from - k) % n + 1]
      if not (a and b) or a.gap or b.gap then break end
      a.arrows = rt.side * 0.64                   -- Querlage der Pfeile (render/kart3d_ground.lua)
      local l, r = rt.side * 0.90, rt.side * 0.99
      if rt.side < 0 then l, r = r, l end
      local x0, y0, z0 = on(b, l, lift0); local x1, y1, z1 = on(b, r, lift0)
      local x2, y2, z2 = on(a, r, lift0); local x3, y3, z3 = on(a, l, lift0)
      r3d.add_quad(x0, y0, z0, x1, y1, z1, x2, y2, z2, x3, y3, z3, col, 160, 1)
    end
    for k = 1, 5 do
      local a, b = base[(rt.from - k * 3 - 1) % n + 1], base[(rt.from - k * 3 + 1) % n + 1]
      if not (a and b) or a.gap or b.gap then break end
      for layer = 1, 2 do                    -- weisser Rand, darauf der Pfeil
        local grow, y = (layer == 1) and 0.05 or 0, lift0 + layer * 0.06
        local inner, outer = rt.side * (0.42 - grow), rt.side * (0.86 + grow)
        local ax, ay, az = on(a, inner, y); local bx, by, bz = on(a, outer, y)
        local cx, cy, cz = on(b, outer, y)   -- Spitze zeigt schraeg nach aussen
        local c = (layer == 1) and G.C.white or col
        if rt.side > 0 then r3d.add_tri(ax, ay, az, bx, by, bz, cx, cy, cz, c, 170, 1)
        else r3d.add_tri(bx, by, bz, ax, ay, az, cx, cy, cz, c, 170, 1) end
      end
    end
    if st.arch ~= false then entryArch(rt) end
  end

  -- Bruechige Bahn: Risse je Ueberfahrt, nach der letzten steht das Wasser offen.
  local function pushIce(rt)
    local M3, first, n = G.M3, rt.edge[1], rt.edge[2] - rt.edge[1]
    local broken = not rt.open and game.time() - rt.brokenAt > 2.0
    for k = 1, broken and 5 or rt.uses * 2 do
      local i = first + floor(n * (broken and (k * 0.18) or (0.05 + (k * 0.37) % 0.9)))
      local s = rt.segs[i]
      local off = ((k % 3) - 1) * rt.hw * 0.4
      r3d.mesh(broken and M3.id.hole or M3.id.crack, s.wx + s.rx * off, s.wy + 0.72, s.wz + s.rz * off, k * 1.7, rt.hw * (broken and 1.0 or 0.8))
    end
  end

  --- Tore jedes Bild als 3D-Modell vormerken (aus models3d.lua).
  local SIGN = { miau = "signMiau", pfand = "signItem", drift = "signDrift" }
  function ROUTES.pushGates()
    local M3 = G.M3
    for _, rt in ipairs(ROUTES.list) do
      local at = rt.gate or rt.shutter
      if rt.brittle and M3.id.crack then pushIce(rt) end
      -- Rundes Schild auf dem Einfahrtsbogen: rot = gesperrt, blau = so geht das Tor auf
      local a = rt.archAt
      local sign = a and (rt.task and M3.id[SIGN[rt.task]] or rt.shutter and not rt.open and M3.id.signNo)
      if sign then r3d.mesh(sign, a.wx - a.tx * 0.8, a.wy + ARCH_HIGH + (rt.archUp or 0) + 2.1, a.wz - a.tz * 0.8, math.atan(a.tx, a.tz), 2.3, 0, 0) end
      if at then
        local s = rt.segs[at]
        local h = math.atan(s.tx, s.tz)
        if rt.task == "miau" and M3.id.flap then
          if rt.rise then r3d.mesh(M3.id.flap, s.wx, s.wy + 4.3 + rt.doorT * rt.rise, s.wz, h, rt.hw, 0)
          else r3d.mesh(M3.id.flap, s.wx, s.wy + 4.3, s.wz, h, rt.hw, -rt.doorT * 1.35) end
        elseif rt.door == "flap" then
          -- zu: Klappe unten und rot-weisse Schranke davor. Offen: beides hochgeklappt.
          r3d.mesh(M3.id.flap, s.wx, s.wy + rt.doorH, s.wz, h, rt.hw + 0.6, -rt.doorT * 1.55)
          local o, b = rt.hw + 0.4, rt.segs[at - 2]
          r3d.mesh(M3.id.boom, b.wx + b.rx * o, b.wy + 1.7, b.wz + b.rz * o, h, rt.hw * 1.05, 0, -rt.doorT * 1.5)
        elseif rt.task ~= "miau" and M3.id.boom then
          r3d.mesh(rt.task and M3.id.boomTask or M3.id.boom, s.wx + s.rx * (rt.hw + 0.6), s.wy + 1.7, s.wz + s.rz * (rt.hw + 0.6), h, rt.hw * 1.05, 0, -rt.doorT * 1.3)
          local small = M3.id[SIGN[rt.task] or "signNo"]          -- dasselbe Schild an der Schranke, solange sie zu ist
          if rt.doorT < 0.25 then r3d.mesh(small, s.wx - s.tx * 0.4, s.wy + 2.0, s.wz - s.tz * 0.4, h, 1.15, 0, 0) end
        end
      end
    end
  end
end
