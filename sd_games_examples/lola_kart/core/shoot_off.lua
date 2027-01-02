-- Lola-Kart 3D · Wegschiessen: Wurfgeschosse raeumen schlechte Dinge von der Strecke
--
-- Wollknaeuel, Schneeball, Fussball und Wasserball fegen weg, was ihnen im Weg steht, und fliegen selbst weiter.
--   Fallen der Mitfahrer (Napf, Bausteine, Koederbox, Krabbe)   sind danach weg
--   Hindernisse der Strecke (Moewe, Einkaufswagen, Saugroboter) kommen nach GONE Sekunden wieder, sobald niemand in der Naehe ist
--   Dinge, die im Takt fallen (Kokosnuss, Kissen, Paket)        bleiben nur bis zum naechsten Wurf weg
-- Liegen bleibt, was flach auf der Strecke ist (Pfuetzen, Schlagloecher, Wassernaepfe, Eisplatten), und was fest haengt (STAYS).
--
-- Ein weggeschossenes Hindernis traegt `away = true`: Dann trifft es niemanden, wird nicht gezeichnet und Computergegner
-- weichen ihm nicht aus. Im WLAN entscheidet das Geraet des Werfers und meldet es als LKM|ITEM mit Art "weg_...".
return function(G)
  local S = { FLY = 0.9, LAND = 0.8, flying = {} }
  G.SHOT = S

  local GONE = 20.0                        -- Sekunden, bis ein Hindernis der Strecke zurueckkommt
  local CLEAR_BEHIND, CLEAR_AHEAD = 4000, 400      -- so weit vor und hinter der Stelle darf dann kein Kart sein
  local REACH = 90                         -- Trefferweite laengs, dazu der Weg des Geschosses in diesem Schritt
  local SLACK = { beachball = 0.20 }       -- Zuschlag zur halben Breite je Geschoss, sonst 0.12
  local NEAR = 900                         -- so weit darf ein bewegtes Hindernis auf zwei Geraeten auseinander liegen

  local STAYS = { bowl = true, graete = true, thermo = true, vetnet = true, s15eimer = true, s16schirm = true, s16van = true }      -- flach oder fest aufgehaengt, Dr. Pfote
  local FLAT_TRAP = { ice_patch = true }

  local SAY = {
    napf = "NAPF WEGGEPUTZT!", bricks = "BAUSTEINE WEGGEKICKT!", fake_box = "KOEDERBOX ABGERAEUMT!", crab = "KRABBE MACHT DEN ABFLUG!",
    gull = "MOEWE VERSCHEUCHT!", parrot = "PAPAGEI VERSCHEUCHT!", huhn = "HUHN MACHT DEN ABFLUG!", ducks = "ENTEN VERSCHEUCHT!", s15enten = "ENTEN VERSCHEUCHT!",
    bee = "BIENEN VERSCHEUCHT!", wespen = "WESPEN VERSCHEUCHT!", s16haar = "HAARBALL WEGGEFEGT!",
  }

  local AIM, AIM_HALF = 2200, 0.45         -- steht so dicht vor dem Werfer etwas im Weg, raeumt der Wurf erst das ab

  local away = {}                          -- Hindernisse, die gerade fehlen
  local sayAt = -9

  function S.reset() away, S.flying, sayAt = {}, {}, -9 end

  -- ===== Was sich wegschiessen laesst =====

  local function beesOf() return G.CLASSIC.def and G.CLASSIC.things or {} end

  -- Je Art: Liste, Querlage jetzt (nil = gerade nicht zu treffen), halbe Breite, Name
  local SORTS = {
    trap = {
      list = function() return G.traps end,
      lane = function(t) return not FLAT_TRAP[t.kind] and t.life > 0 and t.x or nil end,
      half = function(t) return t.kind == "bricks" and 0.50 or 0.34 end,
      name = function(t) return t.kind or "napf" end,
    },
    vac = {
      list = function() return G.vacuums end,
      lane = function(v, now) return math.sin(G.EVENTS.now(now) * 1.45 + v.phase) * 0.72 end,
      half = function() return 0.34 end,
      name = function() return "vac" end,
    },
    ob = {
      list = function() return G.dynObs end,
      lane = function(ob, now)
        if ob.prize or STAYS[ob.kind] then return nil end
        local lane, state = G.evalDynObsX(ob, now)
        if ob.pose and state ~= "live" then return nil end
        return lane
      end,
      half = function(ob) return ob.half or ((ob.kind == "garageCar" or ob.kind == "smCart") and 0.42 or 0.34) end,
      name = function(ob) return ob.kind end,
    },
    bee = {                                -- Bienenschwarm der gemalten Strecken (tracks/classic_life.lua)
      list = beesOf,
      lane = function(t) return t.kind == "bee" and G.CLASSIC.beeLane(t) or nil end,
      half = function() return 0.36 end,
      name = function() return "bee" end,
    },
  }

  -- ===== Wegschiessen und Zurueckkommen =====

  local function fly(sort, o, x, back)
    S.flying[#S.flying + 1] = { sort = sort, o = o, kind = SORTS[sort].name(o), z = o.z, x = x, route = o.route, side = x >= 0 and 1 or -1, t = 0, back = back }
  end

  local function shootOff(sort, o, x)
    fly(sort, o, x)
    if sort == "trap" then o.life = 0      -- physics.lua raeumt sie im selben Schritt aus der Liste
    elseif o.lanes and o.warn then o.takenTurn = o.turn
    else
      o.away = true
      away[#away + 1] = { sort = sort, o = o, t = 0 }
    end
    local me = G.MP.localPlayer()
    if me and G.PHYS.zDist(o.z, me.z) < 2600 then sfx.play("bump") end
  end

  local function nobodyNear(z)
    for _, r in ipairs(G.racers) do
      local d = (z - r.z) % G.TRACK_LEN
      if d < CLEAR_BEHIND or d > G.TRACK_LEN - CLEAR_AHEAD then return false end
    end
    return true
  end

  local function listed(a)
    for _, o in ipairs(SORTS[a.sort].list()) do if o == a.o then return true end end
    return false
  end

  --- Je Physikschritt
  function S.update(dt)
    for i = #S.flying, 1, -1 do
      local f = S.flying[i]
      f.t = f.t + dt
      if f.t >= (f.back and S.LAND or S.FLY) then
        table.remove(S.flying, i)
        if f.back then f.o.away = nil end
      end
    end
    for i = #away, 1, -1 do
      local a = away[i]
      a.t = a.t + dt
      if a.t >= GONE and nobodyNear(a.o.z) then
        table.remove(away, i)
        a.o.away = nil
        if listed(a) then                  -- sonst hat ein Rundenevent es inzwischen weggenommen
          a.o.away = true
          fly(a.sort, a.o, 0, true)        -- faellt von oben auf seinen Platz zurueck, erst danach zaehlt es wieder
        end
      end
    end
  end

  --- Querlage eines Hindernisses, auch solange es fehlt (fuer die Landung).
  function S.lane(f, now)
    local was = f.o.away
    f.o.away = nil
    local x = SORTS[f.sort].lane(f.o, now) or f.x
    f.o.away = was
    return x
  end

  --- Geschoss `y` ist in diesem Schritt von prevZ um stepZ weitergeflogen: alles wegfegen, was dort stand.
  function S.sweep(y, prevZ, stepZ, now)
    local me = G.racers[y.owner]
    if not me or not G.PHYS.ownsRacer(me) then return end
    local reach = stepZ + REACH * G.PHYS.roadRate(y)
    for sort, K in pairs(SORTS) do
      for i, o in ipairs(K.list()) do
        if not o.away and (sort == "trap" and o.route or nil) == y.route and (o.z - prevZ) % G.TRACK_LEN <= reach then
          local lane = K.lane(o, now)
          if lane and math.abs(lane - y.x) < K.half(o) + (SLACK[y.kind] or 0.12) then
            shootOff(sort, o, lane)
            if G.MP.active then G.MP.sendItem("weg_" .. sort, o.z, lane, i, y.owner) end
            if me.isPlayer and now - sayAt > 1.2 then
              sayAt = now
              G.showBubble(SAY[K.name(o)] or "TREFFER! BAHN FREI!", 1.1, G.C.green)
            end
          end
        end
      end
    end
  end

  --- Zielhilfe: Wer genau auf ein Hindernis zufaehrt und wirft, trifft es auch. Sonst boege das Geschoss vorher zum naechsten
  -- Kart ab. true, solange es auf das Hindernis zuhaelt. kartDist = Abstand zum verfolgten Kart
  function S.guide(y, z, dt, now, kartDist)
    if y.aim == nil then                   -- nur einmal, gleich nach dem Wurf
      y.aim = false
      local best = math.min(AIM * G.PHYS.roadRate(y), kartDist or math.huge)
      for sort, K in pairs(SORTS) do
        for _, o in ipairs(K.list()) do
          local d = (o.z - z) % G.TRACK_LEN
          if d < best and not o.away and (sort == "trap" and o.route or nil) == y.route then
            local lane = K.lane(o, now)
            if lane and math.abs(lane - y.x) < AIM_HALF then best, y.aim = d, { o = o, K = K } end
          end
        end
      end
    end
    local a = y.aim
    if not a then return false end
    local lane = not a.o.away and a.K.lane(a.o, now)
    if not lane or (a.o.z - z) % G.TRACK_LEN > AIM * 3 then y.aim = false return false end      -- getroffen, weg oder schon vorbei
    y.x = y.x + (lane - y.x) * (1 - math.exp(-14 * dt))
    return true
  end

  --- Meldung eines anderen Geraets. true, wenn `kind` hierher gehoert. hint = Platz in der Liste des Werfers
  function S.receive(kind, z, x, hint)
    local sort = type(kind) == "string" and kind:match("^weg_(%a+)$")
    local K = sort and SORTS[sort]
    if not K then return false end
    local list, best, bestD = K.list(), nil, sort == "trap" and 2 or NEAR
    for i, o in ipairs(list) do
      local d = G.PHYS.zDist(o.z, z) - (i == hint and 0.5 or 0)
      if d < bestD and not o.away and not o.prize and not STAYS[o.kind] and (sort ~= "bee" or o.kind == "bee") then best, bestD = o, d end
    end
    if best then shootOff(sort, best, x) end
    return true
  end

  -- ===== Gemalte Fassung (Strecken 1 bis 4 und ohne 3D-Modelle) =====

  local BITS = { napf = { "kibble", "amber" }, bricks = { "red", "gold", "blue" }, fake_box = { "orange", "gold" }, crab = { "red" }, vac = { "padDark", "padCyan" }, bee = { "gold", "white" } }

  --- Brocken, die vom Fusspunkt (sx, sy) aus auseinanderfliegen; size = Bildpunkte je Karthoehe
  function S.drawBits(f, sx, sy, size)
    if f.back then return end
    local u = f.t / S.FLY
    local cols = BITS[f.kind] or { "amber", "white" }
    for k = 1, 7 do
      local out = (k - 4) * 0.34 + f.side * 0.5
      local up = math.sin(u * math.pi) * (0.9 + k % 3 * 0.45) + 0.2
      gfx.circle(math.floor(sx + out * u * size * 1.6), math.floor(sy - up * size), math.max(1, math.floor(size * (0.14 - 0.08 * u))), G.C[cols[k % #cols + 1]])
    end
  end

  --- Alles auf Segment i der gemalten Strecken, p = projizierte Kante aus render/renderer2d.lua
  function S.draw2D(i, p)
    for _, f in ipairs(S.flying) do
      if math.floor(f.z / G.SEG_LEN) % G.NUM_SEGS + 1 == i then
        S.drawBits(f, p.sx + f.x * p.rw, p.sy, 70 * p.scale)
        if f.sort == "vac" and G.sprRoboVac then                    -- der Sauger selbst fliegt im Bogen mit
          local u = f.t / (f.back and S.LAND or S.FLY)
          local x = f.back and S.lane(f, game.time()) or f.x + f.side * 1.7 * u
          local up = f.back and 260 * (1 - u) ^ 2 or 190 * math.sin(u * math.pi * 0.8)
          gfx.sprite_3d(G.sprRoboVac, math.floor(p.sx + x * p.rw), math.floor(p.sy - up * p.scale), G.clamp(p.scale * 0.95, 0.06, 1.8), 0, p.clipY, false)
        end
      end
    end
  end
end
