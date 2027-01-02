-- Lola-Kart 3D · Platsch! Ins Wasser gefallen
--
-- Wer im Wasser landet, wird nicht einfach versetzt: Das Kart taucht mit einer Fontaene ein, wird an einer Angel
-- herausgezogen und erst dann abgesetzt. So lange steht der eigene Fahrer still (PHYS ueberspringt das Fahren).
--
--   SPLASH.at(r, power)      nur die Fontaene am Ort eines Karts (Computergegner, erster freier Platscher)
--   SPLASH.start(r, after)   ganzer Ablauf fuer den eigenen Fahrer; after() setzt ihn danach ab
--   SPLASH.step(r, dt)       true, solange er im Wasser haengt
--   SPLASH.dropY()           Hoehe des eigenen Karts gegenueber der Fahrbahn waehrenddessen
--   SPLASH.draw()            Tropfen, Ringe und Angelschnur (nach allen Karts)
return function(G)
  local sin, cos, floor, max, min, pi = math.sin, math.cos, math.floor, math.max, math.min, math.pi
  local SPLASH = {}
  G.SPLASH = SPLASH

  local SINK, PULL = 0.50, 0.75      -- Sekunden: eintauchen und zappeln, dann an der Angel nach oben
  local DEEP, HIGH = -1.5, 4.6       -- tiefster und hoechster Punkt des Karts
  local LIFE = 0.85                  -- so lange fliegen die Tropfen
  local DROPS = 26
  local GRAVITY = 17.0

  local fx = {}                      -- laufende Fontaenen: { x, y, z, at, power }
  local dive = nil                   -- eigener Fahrer im Wasser: { t, after, ring = mit Flamingo-Reifen }

  function SPLASH.clear() fx, dive = {}, nil end

  function SPLASH.busy() return dive ~= nil end

  function SPLASH.at(r, power)
    if not G.use3d then return end
    local x, y, z = G.evalTrack3D(r.z, r.x, r.route)
    if r.low then y = y + G.VERGE.lift(nil, r.x, y, x, z, r.low) end      -- unten neben einer Rampe
    if #fx >= 4 then table.remove(fx, 1) end
    fx[#fx + 1] = { x = x, y = y, z = z, at = game.time(), power = power or 1,
                    lava = r.route ~= nil and r.route.missSplash == "lava" }
    fx[#fx].parts = G.PARTS.fountain and G.PARTS.fountain(fx[#fx])
    G.PHYS.playAt("splash", r)
  end

  function SPLASH.start(r, after)
    if dive then return end
    SPLASH.at(r, 1.25)
    dive = { t = 0, after = after, ring = G.BEACH.floats(r) }
    r.speed, r.boostTimer, r.postBoostTarget, r.squashY = 0, 0, nil, 0.2
    r.starTimer, r.stallTimer = 0, 0
    G.releaseDrift(false)
    G.hopZ, G.hopVz, G.airAlt, G.airVy = 0, 0, 0, 0
    G.camShake = max(G.camShake or 0, 0.2)
  end

  -- Ohne eigenes Ziel: auf dieselbe Stelle der Strecke, ein Stueck vom Ufer weg
  local function backOnRoad(r)
    r.x, r.relYaw, r.low = (r.x < 0) and -0.5 or 0.5, 0, nil
    r.speed, r.blinkTimer = G.SPEED_TIERS[G.speedTier].maxSpd * 0.35, 1.2
    G.hopZ, G.hopVz = 18, 0
    G.cam3dReady = false
    G.showBubble("PLATSCH! NASSE PFOTEN!", 1.6, G.C.padCyan)
    sfx.play("hop")
  end

  function SPLASH.step(r, dt)
    if not dive then return false end
    local before = dive.t
    dive.t = before + dt * (dive.ring and 2.6 or 1)          -- der Reifen ploppt sofort wieder hoch
    r.speed, r.steerVis = 0, sin(dive.t * 16) * 0.8          -- zappelt
    if before < SINK and dive.t >= SINK then
      SPLASH.at(r, 0.7)
      sfx.play("hop")
    end
    if dive.t < SINK + PULL then return true end
    local after, ring = dive.after, dive.ring
    dive = nil
    if after then after(r) else backOnRoad(r) end
    if ring then
      r.boostTimer = max(r.boostTimer, 1.4)
      G.showBubble("DER FLAMINGO TRAEGT DICH!", 1.4, G.C.pink)
    end
    return false
  end

  function SPLASH.dropY()
    if not dive then return 0 end
    if dive.t < SINK then
      local u = dive.t / SINK
      return DEEP * min(1, u * 3) + sin(u * pi * 3) * 0.22
    end
    local u = (dive.t - SINK) / PULL
    return DEEP + (HIGH - DEEP) * u * u * (3 - 2 * u)
  end

  local function project(x, y, z)
    local vis, sx, sy, sc = r3d.project(x, y, z, false)
    if vis then return floor(sx), floor(sy), sc end
  end

  function SPLASH.draw(px, py)
    local C, now = G.C, game.time()
    for i = #fx, 1, -1 do
      local f = fx[i]
      local light, tint = f.lava and C.gold or C.white, f.lava and C.orange or C.padCyan
      local t = now - f.at
      if t > LIFE or t < 0 then table.remove(fx, i)
      else
        local u = t / LIFE
        for ring = 0, 1 do                      -- Ringe auf dem Wasser
          local rad = (0.8 + ring * 0.9 + u * 3.6) * f.power
          local lx, ly
          for k = 0, 12 do
            local a = k / 12 * 2 * pi
            local x, y = project(f.x + cos(a) * rad, f.y - 0.9, f.z + sin(a) * rad)
            if x and lx then gfx.line(lx, ly, x, y, (ring == 0) and light or tint) end
            lx, ly = x, y
          end
        end
        for k = 1, f.parts and 0 or DROPS do                     -- Tropfen: aussen flach, innen hoch
          local a, inner = k * 2.399, (k % 3 == 0)
          local out, up = (inner and 1.2 or 3.4) * f.power, (inner and 9.5 or 6.4) * f.power * (0.8 + 0.4 * ((k * 7) % 5) / 4)
          local h = up * t - 0.5 * GRAVITY * t * t
          if h > -1.0 then
            local x, y, sc = project(f.x + cos(a) * out * t * 1.6, f.y - 0.6 + h, f.z + sin(a) * out * t * 1.6)
            if x then
              local rad = max(1, min(12, floor((0.36 - 0.22 * u) * sc)))
              gfx.circle(x, y, rad, (k % 2 == 0) and tint or light)
              if rad >= 4 then gfx.circle(x - 1, y - 1, max(1, floor(rad * 0.4)), light) end
            end
          end
        end
      end
    end
    -- Angelschnur mit Schwimmer, solange der eigene Fahrer am Haken haengt
    if dive and dive.t >= SINK * 0.6 and px then
      local x, y = floor(px), floor(py)
      local top = floor(x + 26 + sin(now * 5) * 10)
      gfx.line(x, y, top, 0, C.white)
      gfx.line(x + 1, y, top + 1, 0, C.puff)
      gfx.circle(x, y, 5, C.red)
      gfx.circle(x, y - 3, 3, C.white)
    end
  end
end
