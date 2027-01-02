-- Lola-Kart 3D · Lichter, die am Abend und bei Nacht an der Strecke angehen.
--
-- Die Strecken melden ihre Lichter beim Aufbau an, egal wie spaet es ist. render/atmosphere.lua ruft je Bild N.draw() auf,
-- sobald es dunkel genug ist. Ohne den gerechneten Himmel (Tab5, Wetter "Aus") kostet das alles nichts.
--
--   N.lamp(x, y, z, farbe, hof [, boden [, art [, takt]]])  Leuchtpunkt. boden = so weit scheint er auf den Boden.
--                                      art: "sway" Knicklicht in der Pfote, "blink", "fire" flackert, "turn" Leuchtturm, "fly" Gluehwuermchen
--   N.bulb(x, y, z, k, hof [, boden])  bunte Birne, k zaehlt die Farben durch
--   N.chain(x0,y0,z0, x1,y1,z1, n, sag)  bunte Lichterkette mit n + 1 Birnen, die um sag durchhaengt
--   N.stall(x, y, z, h)                Verkaufsstand der Hoehe h: bunte Birnen an der Markise, warmes Licht ueber der Theke
--   N.stick(x, y, z, takt)             feiernde Katze mit Knicklicht, y = ueber den Ohren
--   N.window(x, y, z, seite, w, h, art)  leuchtendes Fenster. seite = "n", "s", "e", "w", art siehe LOOK
--   N.wall(ax,az, bx,bz, nx,nz, unten, oben, stockwerk)  Hauswand aus R3H.addPitchedHouse: in manchen Fenstern brennt Licht
--
-- Abstufung: "Voll" zeigt alles. "Einfach" laesst jede zweite kleine Birne, jedes zweite Fenster und das Licht auf dem Boden weg.
return function(G)
  local sin, cos, pi, abs, floor = math.sin, math.cos, math.pi, math.abs, math.floor
  local N = {}
  G.NIGHT = N

  if not (r3d and r3d.flare and r3d.pane) then
    for _, name in ipairs({ "newRace", "lamp", "bulb", "chain", "stall", "stick", "window", "wall", "draw" }) do N[name] = function() end end
    return
  end

  local WARM = 3                                      -- Lampenart der Engine
  local FAR, NEAR = 180, 75                           -- Sichtweite der Punkte, Reichweite des Lichts auf dem Boden
  local MAX_POOLS = 8                                 -- so viele Lichter beleuchten hoechstens den Boden, im geteilten Bild halb so viele
  local LOOK = { plain = 0, cross = 1, cat = 2, tv = 3 }
  local SIDE = { s = { 0, -1 }, n = { 0, 1 }, w = { -1, 0 }, e = { 1, 0 } }
  N.LOOK = LOOK

  local COLOR = {
    warm = gfx.rgb(255, 196, 104), white = gfx.rgb(255, 244, 214), red = gfx.rgb(255, 92, 92), gold = gfx.rgb(255, 208, 84),
    green = gfx.rgb(110, 224, 130), blue = gfx.rgb(110, 178, 255), pink = gfx.rgb(255, 120, 200), fire = gfx.rgb(255, 146, 50),
    firefly = gfx.rgb(214, 255, 110),
  }
  local PARTY = { "red", "gold", "green", "blue" }
  local STICK = { "pink", "green", "blue", "gold" }

  local lights, small = {}, 0

  --- Vor dem Streckenbau. Die Fenster raeumt r3d.clear() weg.
  function N.newRace() lights, small = {}, 0 end

  function N.lamp(x, y, z, color, halo, ground, kind, phase)
    lights[#lights + 1] = { x = x, y = y, z = z, col = COLOR[color], r = halo, ground = ground, kind = kind, ph = phase or 0 }
    return lights[#lights]
  end

  -- Kleine Birne: Bei "Einfach" leuchtet nur jede zweite
  function N.bulb(x, y, z, k, halo, ground)
    small = small + 1
    N.lamp(x, y, z, PARTY[k % 4 + 1], halo, ground).extra = small % 2 == 0
  end

  function N.chain(x0, y0, z0, x1, y1, z1, n, sag, halo)
    for i = 0, n do
      local t = i / n
      N.bulb(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t - (sag or 0) * sin(pi * t), z0 + (z1 - z0) * t, i, halo or 0.75)
    end
  end

  function N.stall(x, y, z, h)
    local best, seg = 1e18, nil
    for _, s in ipairs(G.segs) do
      local d = (s.wx - x) ^ 2 + (s.wz - z) ^ 2
      if d < best then best, seg = d, s end
    end
    local nx, nz = seg.wx - x, seg.wz - z                                -- zur Strecke hin
    local l = math.max(math.sqrt(nx * nx + nz * nz), 0.1)
    nx, nz = nx / l, nz / l
    local fx, fz, half = x + nx * h * 0.32, z + nz * h * 0.32, h * 0.38
    for k = 0, 4 do
      local o = (k / 2 - 1) * half
      N.bulb(fx - nz * o, y + h * 0.49, fz + nx * o, k, 0.5)
    end
    N.lamp(fx + nx * 0.6, y + h * 0.40, fz + nz * 0.6, "warm", 1.0, h * 1.6).dim = 0.6             -- dicht an der hellen Theke, sonst ueberstrahlt
  end

  function N.stick(x, y, z, phase) N.lamp(x, y, z, STICK[floor(phase * 3) % 4 + 1], 0.55, nil, "sway", phase) end

  function N.window(x, y, z, side, w, h, look)
    local s, out = SIDE[side], look == "cross" and 0.8 or 0.12          -- mit Kreuz: vor dem gemalten Glas (litWindow, Strecke 8)
    r3d.pane(x + s[1] * out, y, z + s[2] * out, s[1], s[2], w * 0.5, h * 0.5, look == "tv" and COLOR.blue or COLOR.warm, LOOK[look or "plain"])
  end

  --- Hauswand mit der Textur "facade", von aussen gesehen von a nach b, (nx, nz) zeigt nach aussen: In manchen Fenstern brennt Licht.
  -- Alle 1/2 Kacheln ein Fenster, das Glas liegt darin bei 5..12 (quer) und 4..12 (hoch) von 16.
  local CELL = 0.5 / 0.055
  function N.wall(ax, az, bx, bz, nx, nz, base, top, storey)
    local l = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
    local dx, dz = (bx - ax) / l, (bz - az) / l
    local seed = floor(abs(ax * 7 + az * 13 + nx * 31 + nz * 57))
    for row = 0, floor((top - base) / storey + 0.5) - 1 do
      for i = 0, floor(l / CELL) - 1 do
        local r = (seed + i * 37 + row * 61 + i * row * 11 + i * i * 5) % 101
        if r < 40 then
          local o, look = (i + 8.5 / 16) * CELL, r < 7 and "cat" or r < 12 and "tv" or "plain"
          r3d.pane(ax + dx * o + nx * 0.12, top - (row + 0.5) * storey, az + dz * o + nz * 0.12, nx, nz, CELL * 3.5 / 16, storey * 0.25,
                   look == "tv" and COLOR.blue or COLOR.warm, LOOK[look])
        end
      end
    end
  end

  -- Die naechsten Lichter, die auf den Boden scheinen, nach Abstand geordnet
  local near, dist = {}, {}
  local function remember(L, d2, most, count)
    if count == most and d2 >= dist[count] then return count end
    local i = count < most and count + 1 or count
    local n = i
    while i > 1 and dist[i - 1] > d2 do near[i], dist[i] = near[i - 1], dist[i - 1]; i = i - 1 end
    near[i], dist[i] = L, d2
    return n
  end

  --- Je Kamerabild vor r3d.render(). power = 0..1, wie hell die Lichter sind
  function N.draw(now, cs, level, power, split)
    local cx, cz, yaw = cs.cam3dX, cs.cam3dZ, cs.cam3dYaw
    local fx, fz = sin(yaw), cos(yaw)
    local pools = G.LIGHT and G.LIGHT.pools() or MAX_POOLS               -- die Grafikeinheit schafft mehr
    local count, most = 0, level >= 2 and (split and pools // 2 or pools) or 0
    local flare = r3d.flare
    for i = 1, #lights do
      local L = lights[i]
      if level >= 2 or not L.extra then
        local dx, dz = L.x - cx, L.z - cz
        local d2 = dx * dx + dz * dz
        if d2 < FAR * FAR and dx * fx + dz * fz > -12 then
          local x, y, z, r, p, kind = L.x, L.y, L.z, L.r, 0.9, L.kind
          if kind == "sway" then
            local a = sin(now * 4.2 + L.ph)
            x, y, z = x + fz * a * 0.9, y + abs(a) * -0.35, z - fx * a * 0.9
          elseif kind == "blink" then
            p = floor(now * 1.6 + L.ph) % 3 == 0 and 0.25 or 0.95
          elseif kind == "fire" then
            p = 0.72 + 0.14 * sin(now * 11 + L.ph) + 0.12 * sin(now * 17.3 + L.ph * 2)
          elseif kind == "turn" then                                      -- das Licht streicht vorbei: hell, wenn es in die Kamera zeigt
            local a = now * 1.1 + L.ph
            local c = -(dx * sin(a) + dz * cos(a)) / math.sqrt(d2 + 1)
            c = c > 0 and c ^ 6 or 0
            local l = 4 / math.sqrt(d2 + 1)                               -- vor das Glas ruecken, sonst verdeckt der Turm sein Licht
            x, z = x - dx * l, z - dz * l
            r, p = r * (0.5 + 0.7 * c), 0.55 + 0.45 * c
          elseif kind == "fly" then
            local a = now * 0.5 + L.ph
            x, y, z = x + sin(a) * 3 + sin(a * 2.3) * 1.2, y + sin(a * 1.7) * 0.9, z + cos(a * 1.3) * 3
            p = 0.9 * math.max(0, sin(now * 1.9 + L.ph * 3))
          end
          if p > 0.02 then flare(x, y, z, r, L.col, p * power, false) end
          if most > 0 and L.ground and d2 < NEAR * NEAR then count = remember(L, d2, most, count) end
        end
      end
    end
    for i = 1, count do
      local L = near[i]
      local p = L.kind == "fire" and 0.80 + 0.15 * sin(now * 11 + L.ph) or 0.9
      -- zum Rand der Reichweite hin schwaecher, damit nichts aufspringt
      p = p * math.min(1, (NEAR - math.sqrt(dist[i])) / 20)
      r3d.lamp(WARM, L.x, L.y, L.z, 0, 0, 0, L.ground, 0, p * power * (L.dim or 1))
    end
  end
end
