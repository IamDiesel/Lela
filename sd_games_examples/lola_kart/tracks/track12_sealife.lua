-- Lola-Kart 3D · Schnurrstrand: Leben unter Wasser
--
-- Das Wasser ist am Ufer durchsichtig (render/liquids.lua). Damit es dort etwas zu entdecken gibt, liegen Seesterne, Muscheln,
-- Seegras und Steine auf dem Grund, und kleine Fischschwaerme ziehen unter dem Steg und durch die Lagune.
-- Nur bei 3D-Details "voll": Auf dem Tab5 sind die festen Flaechen und Mesh-Bauplaene dieser Strecke aufgebraucht.
return function(G, S12, env)
  local sin, cos, floor, pi, atan = math.sin, math.cos, math.floor, math.pi, math.atan
  local rgb = gfx.rgb

  local SEALIFE = {}
  local STARS = { rgb(255, 112, 84), rgb(255, 176, 60), rgb(238, 92, 150), rgb(178, 104, 214) }
  local SHELLS = { rgb(255, 238, 220), rgb(255, 204, 196), rgb(240, 222, 255) }
  local GRASS, GRASS2, ROCK, ROCK2 = rgb(30, 128, 78), rgb(44, 158, 92), rgb(120, 112, 116), rgb(148, 138, 138)
  local SEEN = 110                         -- so weit weg sind die Dinge auf dem Grund noch zu sehen
  local COLOURS = { "fishA", "fishB", "fishC" }

  local shoals = {}                        -- { x, z, y, r, n, model }

  local function on() return (G.detail3d or 1) >= 2 end
  --- Fester Zufall 0..1: Der Grund sieht in jedem Rennen gleich aus
  local function rnd(i, k)
    local v = sin(i * 12.9898 + k * 78.233) * 43758.5453
    return v - floor(v)
  end

  local function star(x, y, z, r, a, c)
    for k = 0, 4 do
      local t, l, m = a + k * 2 * pi / 5, a + (k + 0.5) * 2 * pi / 5 + pi / 2, a + (k + 0.5) * 2 * pi / 5 - pi / 2 - 2 * pi / 5
      r3d.add_tri(x + cos(t) * r, y, z + sin(t) * r, x + cos(l) * r * 0.42, y, z + sin(l) * r * 0.42,
                  x + cos(m) * r * 0.42, y, z + sin(m) * r * 0.42, c, SEEN, 1)
    end
  end

  local function shell(x, y, z, r, a, c)
    for k = -1, 1 do
      local t0, t1 = a + (k - 0.45) * 0.62, a + (k + 0.45) * 0.62
      r3d.add_tri(x, y, z, x + cos(t0) * r, y + 0.1, z + sin(t0) * r, x + cos(t1) * r, y + 0.1, z + sin(t1) * r, c, SEEN, 1)
    end
  end

  local function seagrass(x, y, z, h, i)
    for k = 1, 5 do
      local a = k * 1.26 + i
      local bx, bz = x + cos(a) * 0.5, z + sin(a) * 0.5
      local tall = h * (0.7 + 0.3 * rnd(i, k))
      r3d.add_tri(bx - sin(a) * 0.22, y, bz + cos(a) * 0.22, bx + sin(a) * 0.22, y, bz - cos(a) * 0.22,
                  bx + cos(a) * 0.5, y + tall, bz + sin(a) * 0.5, (k % 2 == 0) and GRASS or GRASS2, SEEN, 1)
    end
  end

  local function rock(x, y, z, r)
    G.SHAPES.box("rock", nil, x - r, y - 0.4, z - r * 0.8, x + r, y + r * 0.8, z + r * 0.8, ROCK, ROCK2, ROCK, ROCK2, SEEN, 61, 0)
  end

  --- Ein Fundstueck auf den Grund legen; i waehlt Art, Groesse und Farbe. depth = Wasser darueber
  function SEALIFE.put(i, x, y, z, depth)
    if not on() then return end
    local kind, a = rnd(i, 1), rnd(i, 2) * 2 * pi
    y = y + 0.12
    if kind < 0.42 then star(x, y, z, 0.9 + rnd(i, 3) * 0.7, a, STARS[floor(rnd(i, 4) * #STARS) + 1])
    elseif kind < 0.66 then shell(x, y, z, 0.8 + rnd(i, 3) * 0.5, a, SHELLS[floor(rnd(i, 4) * #SHELLS) + 1])
    elseif kind < 0.90 then seagrass(x, y, z, depth * 0.75, i)
    else rock(x, y, z, 0.7 + rnd(i, 3) * 0.6) end
  end

  --- Fischschwarm, der um (x, z) kreist; r = Halbmesser, n = Anzahl
  function SEALIFE.shoal(x, y, z, r, n)
    if on() then shoals[#shoals + 1] = { x = x, y = y, z = z, r = r, n = n, model = COLOURS[#shoals % #COLOURS + 1] } end
  end

  function SEALIFE.clear() shoals = {} end

  --- Vor r3d.render(). Bei Ebbe versteckt sich der Schwarm der Lagune
  function SEALIFE.pushMeshes(now, near)
    if not on() or not G.M3.has("fishA") then return end
    for s, q in ipairs(shoals) do
      if near(q.x, 0, q.z, 85) and not (q.lagoon and S12.level < -1.2) then
        for k = 1, q.n do
          local a = now * (0.30 + 0.05 * (s % 3)) + k * 0.66 + sin(now * 0.7 + k * 2.1) * 0.14
          local r = q.r * (0.85 + 0.22 * sin(k * 2.4 + now * 0.4))
          r3d.mesh(G.M3.id[q.model], q.x + cos(a) * r, q.y + sin(now * 1.1 + k * 1.7) * 0.15, q.z + sin(a) * r,
                   atan(-sin(a), cos(a)) + sin(now * 9 + k) * 0.16, 1.25 + 0.25 * (k % 3))
        end
      end
    end
  end

  --- Schwaerme entlang des Stegs (segs, von, bis) und in der Lagune (Mitte x, z)
  function SEALIFE.populate(segs, from, to, lx, lz)
    local y = env.SEA_Y - 0.65
    for i = from + 6, to - 4, 11 do
      local s, t = segs[i], segs[i + 1]
      local dx, dz = t.wx - s.wx, t.wz - s.wz
      local l, side = math.sqrt(dx * dx + dz * dz), (i % 2 == 0) and 1 or -1
      SEALIFE.shoal(s.wx + dz / l * side * (s.hw + 7), y, s.wz - dx / l * side * (s.hw + 7), 4.5, 5)
    end
    SEALIFE.shoal(lx, -1.45, lz, 9, 7)
    if shoals[1] then shoals[#shoals].lagoon = true end
  end

  return SEALIFE
end
