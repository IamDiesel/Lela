-- Lola-Kart 3D · Randstreifen: neben der Strecke fahren, statt gegen eine unsichtbare Wand zu stossen
--
-- Querlage eines Karts (|x|, 1.0 = Fahrbahnkante):
--   bis 1.2   Randstein: rumpelt, bremst nicht                                     (PHYS, onCurb)
--   darueber  Rasen: das Kart wird nach und nach langsamer bis zu einem Mindesttempo, darf aber bleiben (PHYS, offRoad)
-- Abkuerzen kann man so nicht: Der Fortschritt r.z zaehlt Tempo entlang der Strecke, nicht Luftlinie.
-- Zurueckgesetzt wird nur, wer ins Wasser faehrt oder in einen Abgrund faellt.
-- Wer von einer Rampe faellt, landet auf dem Gelaende darunter und faehrt dort weiter (r.low = Seite), bis die Bahn
-- wieder auf Bodenhoehe ist. Das geht nur, wo unten ein freier Weg dorthin fuehrt (seg.lowL/lowR).
--
-- Wie weit man hinauskommt, misst VERGE.build() je Segment und Seite. Die Grenze ist eine von dreien (seg.kindL/kindR):
--   "solid"  Haus, Baum, Hecke: anstossen          "water"  Wasser: Platsch
--   "soft"   andere Fahrbahn, enge Kurve, Ende der schoenen Landschaft: das Kart gleitet daran entlang
--
-- Ablauf im Streckenbau:
--   local watch = G.VERGE.watch()             ab jetzt Kulissen mitschreiben (Kaesten, Baeume)
--   ... Kulissen bauen ...
--   watch.stop()
--   G.VERGE.build(segs, { from, to, use = function(seg, i, side), solids = watch.solids, ... })
--   G.VERGE.paint(segs, from, to, farbe)      Boeschungen neben erhoehten Fahrbahnen
-- Felder je Segment: verge = true, limL/limR (aeusserste Querlage), kindL/kindR, bankL/bankR (Breite der Boeschung)
return function(G)
  local floor, sqrt, abs, min, max = math.floor, math.sqrt, math.abs, math.min, math.max
  local VERGE = {}
  G.VERGE = VERGE

  local REACH = 9.0         -- so breit ist der Streifen hoechstens (Welteinheiten ab Fahrbahnkante)
  local FAR = 1.78          -- Grenze auf Strecken ohne vermessenen Randstreifen
  local STEP = 0.35         -- Abtastung nach aussen
  local INNER = 0.55        -- in Kurven hoechstens so weit zum Kurvenmittelpunkt hin (Anteil des Radius)
  local STEEP = 0.9         -- steiler darf der Boden nicht ansteigen oder abfallen
  local CURB = 0.72         -- Breite des Randsteins ...
  local CURB_H = 0.36       -- ... und seine Hoehe ueber der Fahrbahn
  local MIN_ROOM = 1.6      -- ist weniger Platz, bleibt die Wand direkt am Randstein
  local TAPER = 0.9         -- so schnell wird der Streifen vor einem Hindernis schmaler (Einheiten je Segment)
  local KART = 1.2          -- halbe Kartbreite
  local THIN = 1.3          -- schmaler ist ein Pfosten: den kann man umfahren oder streifen, er versperrt nichts
  local LOW = 6             -- niedriger ist ein Schild, Reifenstapel oder Busch: zaehlt ebenso als Pfosten
  local POST_SLOW = 0.86    -- so viel Tempo bleibt nach dem Streifen eines Pfostens
  local LOW_DROP = 18       -- tiefer ist ein Abgrund: dort faehrt niemand weiter
  local LOW_IN = 1.5        -- so nah kommt man unten an die Rampe heran (sonst steckt die Kamera im Holz) ...
  local LOW_AIR = 1.22      -- ... und so nah unter die Flugbahn, wo oben noch andere Karts segeln
  local WALL = 1.05         -- Wand direkt am Randstein
  local SLIDE = 1.5         -- so schnell schiebt eine weiche Grenze das Kart herein (Fahrbahnbreiten je Sekunde)

  VERGE.ground = nil        -- Hoehe des Bodens function(x, z) der aktuellen Strecke; nil = 0
  VERGE.water = nil         -- Wasserflaechen { {x0,z0,x1,z1} } der aktuellen Strecke
  local mounds = {}         -- Huegel unter den Landezonen (VERGE.paint): wer unten ankommt, faehrt hinauf statt hindurch

  VERGE.WALL = WALL

  function VERGE.clear()
    VERGE.ground, VERGE.water, mounds = nil, nil, {}
    G.MEADOW.clear()
  end

  local function groundAt(x, z) return VERGE.ground and VERGE.ground(x, z) or 0 end

  --- Boden samt der Stirnseite der Landezonen, fuer Karts, die unten fahren
  local function lowGround(x, z)
    local y = groundAt(x, z)
    for _, m in ipairs(mounds) do
      local dx, dz = x - m.x, z - m.z
      local back, off = -(dx * m.tx + dz * m.tz), dx * m.rx + dz * m.rz
      if back > -3 and back < m.run then
        local out = max(0, abs(off) - m.half) / ((off < 0) and m.bankL or m.bankR)
        y = max(y, m.top * (1 - out - max(0, back) / m.run))
      end
    end
    return y
  end

  local function wet(x, z)
    for _, w in ipairs(VERGE.water or {}) do
      if x > w[1] and z > w[2] and x < w[3] and z < w[4] then return true end
    end
    return false
  end

  --- Schreibt mit, welche Kaesten und Baeume gebaut werden: { x0, z0, x1, z1, y0, y1, post = schmal oder niedrig }
  function VERGE.watch()
    local R3H, solids = G.R3H, {}
    local box, boxTex, prop = r3d.add_box, r3d.add_box_tex, R3H.addProp
    local function note(x0, y0, z0, x1, y1, z1, post)
      solids[#solids + 1] = { min(x0, x1), min(z0, z1), max(x0, x1), max(z0, z1), min(y0, y1), max(y0, y1),
                              post = post or max(abs(x1 - x0), abs(z1 - z0)) <= THIN }
    end
    r3d.add_box = function(x0, y0, z0, x1, y1, z1, ...) note(x0, y0, z0, x1, y1, z1) return box(x0, y0, z0, x1, y1, z1, ...) end
    if boxTex then
      r3d.add_box_tex = function(x0, y0, z0, x1, y1, z1, ...) note(x0, y0, z0, x1, y1, z1) return boxTex(x0, y0, z0, x1, y1, z1, ...) end
    end
    R3H.addProp = function(spr, x, y, z, h, ...)
      if (h or 0) > 2.3 then
        local half = max(0.7, h * 0.11)      -- grosse Baeume brauchen Platz, sonst taucht die Kamera in die Zweige
        note(x - half, y, z - half, x + half, y + h, z + half, h <= LOW)
        solids[#solids].tree = h                -- gemalter Baum: core/meadow.lua laesst nur den Stamm stehen
      end
      return prop(spr, x, y, z, h, ...)
    end
    return { solids = solids, stop = function() r3d.add_box, r3d.add_box_tex, R3H.addProp = box, boxTex, prop end }
  end

  -- Vorauswahl fuer den Streckenbau: je Block von CHUNK Segmenten nur, was ueberhaupt in Reichweite liegt. Ohne sie
  -- prueft jedes Segment jeden Kasten und jedes andere Segment; das sprengt auf dem Tab5 das Rechenlimit beim Laden.
  local CHUNK = 16
  local function makeChunks(segs, spec)
    local n, list, wide = #segs, {}, 0
    for k = 1, n do wide = max(wide, segs[k].hw) end
    for i0 = spec.from, spec.to, CHUNK do
      local c = { i0 = i0, i1 = min(i0 + CHUNK - 1, spec.to), x0 = 1e9, z0 = 1e9, x1 = -1e9, z1 = -1e9, solids = {}, roads = {} }
      for i = c.i0, c.i1 do
        local s = segs[i]
        c.x0, c.x1, c.z0, c.z1 = min(c.x0, s.wx), max(c.x1, s.wx), min(c.z0, s.wz), max(c.z1, s.wz)
      end
      local r = wide + (spec.reach or REACH) + 4
      local x0, z0, x1, z1 = c.x0 - r, c.z0 - r, c.x1 + r, c.z1 + r
      for _, b in ipairs(spec.solids) do
        if not b.post and x1 > b[1] and x0 < b[3] and z1 > b[2] and z0 < b[4] then c.solids[#c.solids + 1] = b end
      end
      r = r + wide + 1.9
      x0, z0, x1, z1 = c.x0 - r, c.z0 - r, c.x1 + r, c.z1 + r
      for k = 1, n, 2 do
        local q = segs[k]
        local x, z = q.wx, q.wz
        if x > x0 and x < x1 and z > z0 and z < z1 and not q.gap then c.roads[#c.roads + 1] = k end
      end
      list[#list + 1] = c
    end
    return list
  end

  -- Alles, was in der Naehe von Segment i im Weg stehen kann (einmal je Segment gesucht, haelt den Streckenbau kurz)
  -- floorY: nur Kulissen, die unten auf dem Gelaende stehen (Weg neben und unter einer Rampe)
  local function around(s, i, segs, spec, floorY)
    local n, near = #segs, { solids = {}, roads = {} }
    local r = s.hw + (spec.reach or REACH) + 4
    local chunk = spec.chunks[floor((i - spec.from) / CHUNK) + 1]
    for _, b in ipairs(chunk.solids) do
      if b[5] < (floorY or s.wy) + 2.5 and b[6] > min(s.wy, floorY or groundAt(s.wx, s.wz)) + 0.9
         and s.wx > b[1] - r and s.wx < b[3] + r and s.wz > b[2] - r and s.wz < b[4] + r then near.solids[#near.solids + 1] = b end
    end
    local function road(q, pad, kind)
      local d = r + q.hw + pad
      if abs(q.wx - s.wx) < d and abs(q.wz - s.wz) < d then
        near.roads[#near.roads + 1] = { q.wx, q.wz, (q.hw + pad) ^ 2, kind }
      end
    end
    if floorY then return near end
    for _, k in ipairs(chunk.roads) do       -- andere Abschnitte der Hauptstrecke
      local q, d = segs[k], abs(k - i)
      if min(d, n - d) > 16 and abs(q.wy - s.wy) < 6 then road(q, 1.9, "soft") end
    end
    -- Abkuerzungen: Auf ihren Anfang darf man vom Rasen aus auffahren. Waende sind Waende, und hinter der ersten
    -- Aufgabe oder auf Stelzen kommt man seitlich nicht mehr hinein.
    for _, rt in ipairs(G.ROUTES.list) do
      local last = G.ROUTES.entryEnd(rt)
      for k = rt.from + 1, rt.to - 1 do
        local q = rt.segs[k]
        if abs(q.wy - s.wy) < 6 and q.apart > 0.5 then
          if rt.walls then road(q, 1.5, "solid")
          elseif k > last or q.wy > s.wy + 1.5 or not rt.open then road(q, 1.5, "soft") end
        end
      end
    end
    return near
  end

  -- Was ist an diesem Punkt? nil = Platz fuer ein Kart, sonst die Art der Grenze
  local function blocked(x, z, near, spec)
    if wet(x, z) then return "water" end
    if spec.inside and not spec.inside(x, z) then return "soft" end
    for _, b in ipairs(near.solids) do
      if x > b[1] - KART and z > b[2] - KART and x < b[3] + KART and z < b[4] + KART then return "solid" end
    end
    for _, q in ipairs(near.roads) do
      if (q[1] - x) ^ 2 + (q[2] - z) ^ 2 < q[3] then return q[4] end
    end
  end

  --- Oeffnet den Randstreifen auf allen Segmenten und Seiten, fuer die spec.use zustimmt. spec:
  --   from, to, use = function(seg, i, side), solids (aus VERGE.watch)
  --   reach (Breite, sonst REACH), water = { {x0,z0,x1,z1} }, ground = function(x, z) (Bodenhoehe, sonst 0)
  --   most = function(seg, i, side) (Platz bis zu etwas, das nicht aus Kaesten gebaut ist, sonst nil)
  --   curbH (Hoehe des Randes, sonst CURB_H), inside = function(x, z) (false, wo die Landschaft nicht mehr fertig ist)
  function VERGE.build(segs, spec)
    local n, reach = #segs, spec.reach or REACH
    local room, kind = { [-1] = {}, [1] = {} }, { [-1] = {}, [1] = {} }
    VERGE.ground, VERGE.water, mounds = spec.ground, spec.water, {}
    spec.chunks = makeChunks(segs, spec)
    for i = spec.from, spec.to do
      local s, near = segs[i], nil
      for side = -1, 1, 2 do
        if not s.gap and spec.use(s, i, side) then
          near = near or around(s, i, segs, spec)
          local most, turn = reach, 0        -- Innenseite einer Kurve: nicht bis zum Mittelpunkt
          for k = -3, 3 do turn = turn + (segs[(i + k - 1) % n + 1].dYaw or 0) / 7 end
          if turn * side > 1e-3 then most = min(most, max(0, INNER * s.ds / abs(turn) - s.hw)) end
          local ok, d, why, y0 = 0, 0.6, nil, nil
          local built = spec.most and spec.most(s, i, side)
          if built and built < most then most = built end
          while d <= most do
            local x, z = s.wx + s.rx * side * (s.hw + d), s.wz + s.rz * side * (s.hw + d)
            why = blocked(x, z, near, spec)
            if not why and spec.ground then
              local y = spec.ground(x, z)
              if (y0 and abs(y - y0) > STEEP * STEP) or abs(y - s.wy) > 6 then why = "soft" end
              y0 = y
            end
            if why then break end
            ok, d = d, d + STEP
          end
          room[side][i], kind[side][i] = ok, why or (built == most and "solid") or "soft"
        end
      end
    end
    -- Vor Hindernissen, gesperrten Seiten und Absprungkanten allmaehlich schmaler werden (nicht vor Wasser:
    -- dort soll man hineinplatschen koennen)
    for side = -1, 1, 2 do
      local r, k = room[side], kind[side]
      local function taper(i, j, landing)
        if not r[i] then return end
        j = (j - 1) % n + 1
        local q = segs[j]
        if landing and q.gap then return end           -- hinter einem Flug ist gleich die volle Breite da
        local nb = r[j] and ((k[j] == "water") and reach or max(MIN_ROOM, r[j])) or MIN_ROOM - TAPER
        if nb + TAPER < r[i] then r[i], k[i] = nb + TAPER, "soft" end
      end
      for i = spec.from, spec.to do taper(i, i - 1, true) end
      for i = spec.to, spec.from, -1 do taper(i, i + 1) end
    end
    for i = spec.from, spec.to do
      local s = segs[i]
      if room[1][i] or room[-1][i] then
        s.verge, s.solidGround, s.curbH = true, true, spec.curbH
        local bank = 0.6 + max(0, s.wy - (spec.ground and spec.ground(s.wx, s.wz) or 0))
        local function side(sd, lim, knd, wall, bnk)
          local space = room[sd][i]
          if not space then return end
          if space < MIN_ROOM then s[wall] = WALL
          else
            s[wall], s[lim], s[knd] = nil, 1 + space / s.hw, kind[sd][i]
            s[bnk] = min(bank, max(0.6, space - CURB))
          end
        end
        side(-1, "limL", "kindL", "wallL", "bankL")
        side(1, "limR", "kindR", "wallR", "bankR")
      end
    end
    -- Wege unten neben (und nach der Absprungkante unter) erhoehten Abschnitten: von hinten nach vorn, denn ein Weg
    -- zaehlt nur, wenn er bis zu einem offenen Randstreifen oder ins Wasser fuehrt
    for side = -1, 1, 2 do
      local lim, low, open = (side < 0) and "limL" or "limR", (side < 0) and "lowL" or "lowR", false
      for i = spec.to, spec.from, -1 do
        local s = segs[i]
        if s.verge and not s.gap then open = s[lim] ~= nil
        else
          local floorY = groundAt(s.wx, s.wz)
          local near = around(s, i, segs, spec, floorY)
          local ok, d, why = 0, (LOW_IN - 1) * s.hw, nil
          while d <= reach and not why do
            why = blocked(s.wx + s.rx * side * (s.hw + d), s.wz + s.rz * side * (s.hw + d), near, spec)
            if not why then ok, d = d, d + STEP end
          end
          open = s.wy - floorY < LOW_DROP and s.wy > floorY - 1 and (why == "water" or (open and ok > (LOW_IN - 1) * s.hw + 0.5))
          if open then s[low] = 1 + ((why == "water") and reach or ok) / s.hw end
        end
      end
    end
    -- Pfosten dem naechsten Segment zuordnen, mit ihrer Querlage dort
    for _, b in ipairs(spec.solids) do
      if b.post then
        local x, z, best, bi = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2, 400, nil
        for _, c in ipairs(spec.chunks) do
          if x > c.x0 - 20 and x < c.x1 + 20 and z > c.z0 - 20 and z < c.z1 + 20 then
            for i = c.i0, c.i1 do
              local s = segs[i]
              local d = (s.wx - x) ^ 2 + (s.wz - z) ^ 2
              if d < best and b[5] < s.wy + 2.5 and b[6] > s.wy - 1 then best, bi = d, i end
            end
          end
        end
        local s = bi and segs[bi]
        if s and s.verge then
          s.posts = s.posts or {}
          s.posts[#s.posts + 1] = ((x - s.wx) * s.rx + (z - s.wz) * s.rz) / s.hw
        end
      end
    end
  end

  --- Der eigene Fahrer streift neben der Bahn einen Pfosten, ein Schild oder einen Reifenstapel: einmal rumpeln.
  local function touchPosts(r, s)
    if not s.posts or r.postSeg == s then return end
    for _, x in ipairs(s.posts) do
      if abs(x) > 1.0 and abs(r.x - x) * s.hw < KART then
        r.postSeg = s
        r.speed, r.squashY = r.speed * POST_SLOW, 0.16
        G.camShake = max(G.camShake or 0, 0.12)
        sfx.play("bump")
        return
      end
    end
  end

  --- Aeusserste Querlage auf der Seite, auf der x liegt, und die Art der Grenze.
  function VERGE.edge(s, x)
    if x < 0 then return s.limL or FAR, s.kindL end
    return s.limR or FAR, s.kindR
  end

  --- Haelt den eigenen Fahrer im befahrbaren Bereich. r.x ist schon die neue Querlage, prevX die alte.
  function VERGE.limit(r, s, prevX, dt)
    if s.verge then touchPosts(r, s) end
    local side = (r.x < 0) and -1 or 1
    local lim, what = VERGE.edge(s, r.x)
    local x = r.x * side
    if x <= lim then return end
    if what == "water" then G.SPLASH.start(r) return end
    if what == "solid" and G.FREE.lean(r, side, lim, dt, G.SPEED_TIERS[G.speedTier].maxSpd, prevX) then return end
    local outward = G.FREE.fold(r) * side
    if what == "solid" and outward > 0.1 and prevX * side <= lim then
      G.PHYS.wallBump(r, side, outward > 0.5 and r.speed > G.SPEED_TIERS[G.speedTier].maxSpd * 0.5, true, lim)
      return
    end
    r.x = side * max(lim, min(x, prevX * side - SLIDE * dt))
    if outward > 0 then G.FREE.straighten(r, math.exp(-7.0 * dt)) end
  end

  --- Seite (-1/1), auf der ein Sturz von diesem Segment auf befahrbarem Boden (oder im Wasser) endet, sonst nil
  function VERGE.below(s, x)
    local side = (x < 0) and -1 or 1
    return s and ((side < 0) and s.lowL or (side > 0) and s.lowR) and side or nil
  end

  --- Ist unter diesem Kart Wasser?
  function VERGE.overWater(r)
    local x, _, z = G.evalTrack3D(r.z, r.x, r.route)
    return wet(x, z)
  end

  --- Zu langsam im Sprung: Reicht es trotzdem? Ja, wenn das Kart schon ueber der Wiese vor der Landezone schwebt.
  function VERGE.nearLanding(r, si)
    if r.route or VERGE.overWater(r) then return false end
    for k = si, si + 40 do
      local s = G.segs[(k - 1) % G.NUM_SEGS + 1]
      if not s.gap then return s.verge and VERGE.below(G.segs[si], r.x) ~= nil end
    end
    return false
  end

  --- Unterwegs auf dem Gelaende neben oder unter einer Rampe. r.x ist schon die neue Querlage, prevX die alte.
  function VERGE.rideLow(r, s, prevX, dt)
    if VERGE.overWater(r) then G.PHYS.splashAtJump(r) return end
    if s.verge and not s.gap then              -- die Bahn ist wieder unten angekommen
      r.low = nil
      return VERGE.limit(r, s, prevX, dt)
    end
    local side = r.low
    local far = (side < 0) and s.lowL or s.lowR or LOW_IN + 0.1
    local near = not s.gap and LOW_IN or (s.wy - groundAt(s.wx, s.wz) > 1.5) and LOW_AIR or -LOW_AIR
    local x, was = r.x * side, prevX * side
    if x > far then x = max(far, min(x, was - SLIDE * dt))
    elseif x < near then x = min(near, max(x, was + SLIDE * dt))
    else return end
    r.x = side * x
    G.FREE.straighten(r, math.exp(-7.0 * dt))
  end

  --- Hoehe eines Karts neben der Fahrbahn gegenueber der Fahrbahn: rauf auf den Randstein, runter auf den Rasen.
  -- y = Hoehe der Fahrbahn genau an dieser Stelle (zwischen zwei Segmenten)
  -- wx, wz = Ort des Karts
  -- low = faehrt unten neben einer Rampe (r.low)
  function VERGE.lift(s, x, y, wx, wz, low)
    if low then return lowGround(wx, wz) - y - 0.42 end
    if not (s and s.verge) then return 0 end
    if s.below then return groundAt(wx, wz) - y - 0.42 end        -- auf der freien Wiese neben oder vor der Schanze
    local d = (abs(x) - 1) * s.hw
    if d <= 0 then return 0 end
    local top = s.curbH or CURB_H
    if d <= CURB then return top * d / CURB end
    local bank = (x < 0) and s.bankL or s.bankR
    if not bank then return top end
    local u = min(1, (d - CURB) / bank)
    local floorY = groundAt(wx, wz)
    return top + (floorY - y - 0.42 - top) * u
  end

  --- Boeschungen vom Randstein zum Rasen; davor und dahinter schliesst eine schraege Flaeche den Huegel ab.
  function VERGE.paint(segs, from, to, col, tex)
    local R3H = G.R3H
    for i = from, to do
      local a, b = segs[i], segs[i % #segs + 1]
      if a.verge and not a.gap then
        for side = -1, 1, 2 do
          local ba = (side < 0) and a.bankL or a.bankR
          local bb = b.verge and ((side < 0) and b.bankL or b.bankR) or ba
          local ta, tb = side * (a.hw + CURB), side * (b.hw + CURB)
          local ya, yb = a.wy + 0.45 + CURB_H, b.wy + 0.45 + CURB_H
          local fa, fb = side * (a.hw + CURB + (ba or 0.02)), side * (b.hw + CURB + (bb or 0.02))
          R3H.addQuadTex(b.wx + b.rx * tb, yb, b.wz + b.rz * tb, a.wx + a.rx * ta, ya, a.wz + a.rz * ta,
                         a.wx + a.rx * fa, -0.05, a.wz + a.rz * fa, b.wx + b.rx * fb, -0.05, b.wz + b.rz * fb, col, 190, 1, tex, 0.6, 0.6)
        end
        local prev = segs[(i - 2) % #segs + 1]
        if prev.gap and a.wy > 0.3 then      -- Stirnseite einer Landezone
          local run = 1.2 + a.wy * 1.1
          local function p(off, back) return a.wx + a.rx * off - a.tx * back, a.wz + a.rz * off - a.tz * back end
          local wl, wr = -(a.hw + CURB), a.hw + CURB
          local x0, z0 = p(wl, 0); local x1, z1 = p(wr, 0)
          local x2, z2 = p(wr, run); local x3, z3 = p(wl, run)
          local flat = sqrt(a.tx * a.tx + a.tz * a.tz)
          mounds[#mounds + 1] = { x = a.wx, z = a.wz, tx = a.tx / flat, tz = a.tz / flat, rx = a.rx, rz = a.rz, half = wr,
                                  bankL = a.bankL or 0.1, bankR = a.bankR or 0.1, top = a.wy + 0.42, run = run * flat }
          R3H.addQuadTex(x0, a.wy + 0.42, z0, x1, a.wy + 0.42, z1, x2, -0.05, z2, x3, -0.05, z3, col, 200, 1, tex, 1.0, 0.6)
          for side = -1, 1, 2 do             -- Ecken
            local bank = (side < 0) and a.bankL or a.bankR
            if bank then
              local tx, tz = p(side * wr, 0); local fx, fz = p(side * (wr + bank), 0); local gx, gz = p(side * wr, run)
              local y, u = a.wy + 0.45 + CURB_H, bank / (2 * wr)
              if tex then r3d.add_tri(tx, y, tz, fx, -0.05, fz, gx, -0.05, gz, col, 200, 1, tex, 0, 0, u, 0.6, 0, 0.6)
              else r3d.add_tri(tx, y, tz, fx, -0.05, fz, gx, -0.05, gz, col, 200, 1) end
            end
          end
        end
      end
    end
  end

  --- Einer erhoehten Fahrbahn Dicke geben: Seiten, Unterseite und Stirnflaechen an Luecken.
  -- st: thick, col (Seiten), under (Unterseite), curbH (Hoehe des Randsteins), use(seg, i)
  function VERGE.deck(segs, from, to, st)
    local n = #segs
    for i = from, to do
      local a, b = segs[i], segs[i % n + 1]
      if not a.gap and st.use(a, i) then
        local ta, tb = a.wy + 0.45 + (st.curbH or CURB_H), b.wy + 0.45 + (st.curbH or CURB_H)
        local ua, ub = a.wy + 0.45 - st.thick, b.wy + 0.45 - st.thick
        local oa, ob = a.hw + CURB, b.hw + CURB
        local function p(s, off) return s.wx + s.rx * off, s.wz + s.rz * off end
        local alx, alz = p(a, -oa); local arx, arz = p(a, oa)
        local blx, blz = p(b, -ob); local brx, brz = p(b, ob)
        r3d.add_quad(blx, tb, blz, alx, ta, alz, alx, ua, alz, blx, ub, blz, st.col, 200, 1)
        r3d.add_quad(arx, ta, arz, brx, tb, brz, brx, ub, brz, arx, ua, arz, st.col, 200, 1)
        r3d.add_quad(alx, ua, alz, arx, ua, arz, brx, ub, brz, blx, ub, blz, st.under or st.col, 170, 1)
        if segs[(i - 2) % n + 1].gap then
          r3d.add_quad(alx, a.wy + 0.44, alz, arx, a.wy + 0.44, arz, arx, ua, arz, alx, ua, alz, st.under or st.col, 200, 1)
        end
        if b.gap then
          r3d.add_quad(blx, b.wy + 0.44, blz, brx, b.wy + 0.44, brz, brx, ub, brz, blx, ub, blz, st.under or st.col, 200, 1)
        end
      end
    end
  end
end
