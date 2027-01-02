-- Lola-Kart 3D · Strand-Items: gibt es nur auf Strecken mit `beachItems = true` (Schnurrstrand)
--
--   crab_trap    Kneif-Krabbe      Falle, die quer ueber die Bahn hin und her flitzt
--   beach_ball   Wasserball        rollt gross und langsam nach vorn, prallt an den Raendern ab, trifft bis zu drei Karts
--   tidal_wave   Monsterwelle      schiebt den Fahrer an und raeumt vor ihm alles ab, was nicht springt
--   swim_ring    Flamingo-Reifen   Schutz fuer einen Treffer, Gelaende bremst nicht, im Wasser sofort wieder oben
--
-- Die Falle liegt wie alle anderen in G.traps, der Ball in G.yarns (core/physics.lua bewegt sie).
-- Hier stehen Auswahl, Wirkung und das Zeichnen von Welle und Reifen.
return function(G)
  local B = {}
  G.BEACH = B

  local sin, pi = math.sin, math.pi

  local CHANCE = 48          -- so viel Prozent der Boxen geben hier ein Strand-Item
  -- Anteile nach Platz: { Kneif-Krabbe, Wasserball, Monsterwelle, Flamingo-Reifen }
  local ORDER = { "crab_trap", "beach_ball", "tidal_wave", "swim_ring" }
  local SHARE = {
    first = { 50, 5, 0, 45 },
    mid   = { 22, 38, 18, 22 },
    last  = { 5, 28, 52, 15 },
  }

  local RING_TIME = 11.0
  local WAVE_TIME = 2.6      -- Sekunden, die die Welle vor dem Fahrer herlaeuft
  local WAVE_AHEAD = 330     -- Abstand vor dem Kart (Streckeneinheiten)
  local WAVE_HALF = 1.25     -- halbe Breite in Fahrbahnbreiten
  local CRAB_REACH, CRAB_SPEED = 0.78, 1.7

  local waves = {}           -- laufende Wellen: { owner, timer, hit = { [Startplatz] = true } }

  function B.clear() waves = {} end

  --- Strand-Item oder nil (dann entscheidet die normale Auswahl).
  function B.pick(r)
    if not G.TRACKS[G.trackIdx].beachItems or math.random(1, 100) > CHANCE then return nil end
    local share = (r.rank == 1) and SHARE.first or (r.rank >= 5) and SHARE.last or SHARE.mid
    local roll = math.random(1, 100)
    for i, id in ipairs(ORDER) do
      roll = roll - share[i]
      if roll <= 0 then return id end
    end
    return "crab_trap"
  end

  --- Falle oder Geschoss auf die Bahn legen (eigener Wurf und Meldung aus dem Netz). true, wenn `kind` hierher gehoert.
  function B.place(kind, z, x, vx, owner, road)
    if kind == "crab" then
      local lane = G.clamp(x / CRAB_REACH, -1, 1)
      G.traps[#G.traps + 1] = { z = z, x = x, owner = owner, life = 20.0, kind = "crab", swing = math.asin(lane), route = G.ROUTES.at(road, z) }
    elseif kind == "beachball" then
      G.yarns[#G.yarns + 1] = { z = z, x = x, vx = vx, kind = "beachball", owner = owner, life = 6.0, hits = 0, seen = {}, route = G.ROUTES.at(road, z) }
    elseif kind == "wave" then
      waves[#waves + 1] = { owner = owner, timer = WAVE_TIME, hit = {} }
    elseif kind == "ring" then
      if G.racers[owner] then G.racers[owner].ringTimer = RING_TIME end
    else
      return false
    end
    return true
  end

  --- Item benutzen. sync(kind, z, x, ziel, vx) meldet es den Mitspielern, play(name) spielt den Klang.
  function B.use(it, r, rIdx, sync, play)
    local isPl = r.isPlayer
    local function say(txt, col, face)
      if not isPl then return end
      G.spawnEmote(r, face or "cheer", 1.2)
      G.showBubble(txt, 1.6, col)
    end
    if it == "crab_trap" then
      local z = (r.z - (G.FREE.back(r) and -150 or 150) * G.PHYS.roadRate(r) + G.TRACK_LEN) % G.TRACK_LEN
      local x = G.clamp(r.x, -CRAB_REACH, CRAB_REACH)
      B.place("crab", z, x, 0, rIdx, r.route)
      sync("crab", z, x)
      play("hop")
      say("KNEIF-KRABBE, FASS!", G.C.red)
    elseif it == "beach_ball" then
      local z = (r.z + 190) % G.TRACK_LEN
      local vx = (r.steerVis or 0) * 0.8
      if math.abs(vx) < 0.35 then vx = (r.x > 0) and -0.45 or 0.45 end
      B.place("beachball", z, r.x, vx, rIdx, r.route)
      sync("beachball", z, r.x, 0, vx)
      play("stomp")
      say("AUFSCHLAG! WASSERBALL!", G.C.blue)
    elseif it == "tidal_wave" then
      B.place("wave", 0, 0, 0, rIdx)
      sync("wave", 0, 0)
      r.boostTimer = math.max(r.boostTimer, WAVE_TIME + 0.2)
      r.offroadImmTimer = math.max(r.offroadImmTimer or 0, WAVE_TIME + 0.4)
      r.squashY = -0.22
      play("splash")
      play("boost")
      say("MONSTERWELLE!! SURF LOS!", G.C.padCyan, "star")
    elseif it == "swim_ring" then
      B.place("ring", 0, 0, 0, rIdx)
      sync("ring", 0, 0)
      r.shieldTimer = math.max(r.shieldTimer or 0, RING_TIME)
      r.offroadImmTimer = math.max(r.offroadImmTimer or 0, 5.0)
      r.boostTimer = math.max(r.boostTimer, 1.2)
      r.squashY = -0.18
      play("shield")
      say("FLAMINGO-REIFEN! QUIETSCH!", G.C.pink)
    end
  end

  --- Seitliche Lage der Kneif-Krabbe; haengt nur an ihrer Lebenszeit, ist also auf allen Geraeten gleich.
  function B.crabLane(tr) return CRAB_REACH * sin(tr.swing + (20.0 - tr.life) * CRAB_SPEED) end

  --- true, solange `r` im Reifen sitzt (core/splash.lua: dann geht es im Wasser schnell).
  function B.floats(r) return (r.ringTimer or 0) > 0 end

  --- Je Physikschritt: Reifen und Wellen. strike = absorbOrSpin aus core/physics.lua.
  function B.update(dt, strike)
    for _, r in ipairs(G.racers) do
      if (r.ringTimer or 0) > 0 then
        r.ringTimer = r.ringTimer - dt
        if (r.shieldTimer or 0) <= 0 then r.ringTimer = 0 end      -- geplatzt
      end
    end
    for i = #waves, 1, -1 do
      local w = waves[i]
      local me = G.racers[w.owner]
      w.timer = w.timer - dt
      if w.timer <= 0 or not me or me.finished then
        table.remove(waves, i)
      else
        for k, o in ipairs(G.racers) do
          local dz = (o.z - me.z + G.TRACK_LEN) % G.TRACK_LEN
          if k ~= w.owner and not w.hit[k] and dz < (WAVE_AHEAD + 90) * G.PHYS.roadRate(me) and G.ROUTES.sameRoad(me, o)
             and math.abs(o.x) < WAVE_HALF and not G.PHYS.isAloft(o) then
            w.hit[k] = true
            if strike(o, 1.1, 0.55, "UEBERSPUELT! GLUCK GLUCK!", G.C.padCyan, w.owner, "wave", "tidal_wave") then
              G.PHYS.playAt("splash", o)
              G.SPLASH.at(o, 0.6)
            end
          end
        end
      end
    end
  end

  --- 3D-Modelle von Welle und Reifen (aus render/models3d.lua).
  function B.pushMeshes(now, near)
    local id = G.M3.id
    for _, w in ipairs(waves) do
      local r = G.racers[w.owner]
      if r then
        local z = (r.z + WAVE_AHEAD * G.PHYS.roadRate(r)) % G.TRACK_LEN
        local x, y, wz, tx, _, tz = G.evalTrack3D(z, 0, G.ROUTES.at(r.route, z))
        if near(x, y, wz, 110) then
          local up = math.min(1, (WAVE_TIME - w.timer) * 4, w.timer * 3)      -- waechst und bricht am Ende
          r3d.mesh(id.tidal, x, y + 0.1 - (1 - up) * 3.2, wz, math.atan(tx, tz), 1.0, sin(now * 9) * 0.05)
        end
      end
    end
    for _, r in ipairs(G.racers) do
      if B.floats(r) and (r.ringTimer > 2 or now * 8 % 2 < 1) then
        local x, y, z, tx, _, tz = G.evalTrack3D(r.z, r.x, r.route)
        if near(x, y, z, 80) then
          local lift = r.isPlayer and ((G.hopZ or 0) * 0.012 + (G.airAlt or 0) + G.SPLASH.dropY()) or 0
          r3d.mesh(id.ring, x, y + 0.45 + lift, z, math.atan(tx, tz) + (r.relYaw or 0), 1.0, 0, sin(now * 5 + r.drv) * 0.05)
        end
      end
    end
  end
end
