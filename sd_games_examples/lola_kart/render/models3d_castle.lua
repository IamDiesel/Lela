-- 3D-Modelle fuer Strecke 13 (Burg Schnurrstein), die im Weg stehen: Huhn mit Helm und Kohlkopf aus dem Katapult.
-- Erweitert models3d_critters.lua wie models3d_beach.lua. Bewusst wenige Flaechen, denn das Tab5 zeichnet sie auch.
return function(G)
  local sin, cos, pi, abs = math.sin, math.cos, math.pi, math.abs
  local M3, C, rgb = G.M3, G.C, gfx.rgb

  local function huhn(new)
    local white, wing, horn = rgb(250, 246, 236), rgb(224, 216, 204), rgb(250, 170, 40)
    local m = new():ball(0, .42, 0, .27, 7, 4, white, .9, 1.2):ball(0, .76, .20, .15, 6, 4, white):ball(0, .84, .19, .16, 7, 3, rgb(58, 160, 220), .7)
    m:limb(0, .74, .32, .05, 0, .71, .46, .01, horn, 4):limb(0, .50, -.24, .11, 0, .78, -.46, .03, wing, 5):ball(0, .60, .32, .045, 4, 3, C.red)
    for _, s in ipairs({ -1, 1 }) do
      m:box(s * .11 - .025, .76, .315, s * .11 + .025, .81, .345, rgb(40, 34, 46))
      m:ball(s * .25, .44, -.04, .15, 5, 3, wing, .8, 1.2):limb(s * .10, .20, 0, .025, s * .10, 0, .03, .025, horn, 4)
    end
    return m
  end

  local function kraut(new)
    local dark, mid, light = rgb(86, 150, 64), rgb(122, 186, 84), rgb(170, 214, 116)
    local m = new():ball(0, .46, 0, .42, 8, 5, function(k, i) return (k == 1 or (i + k) % 3 == 0) and light or mid end)
    for i = 0, 5 do
      local a = i * pi / 3
      local x, z = cos(a), sin(a)
      m:prism(5, x * .34, z * .34, .06, .20, .46, .10, i % 2 == 0 and dark or mid)
    end
    return m
  end

  -- Schleudern auf dem Wehrgang mit ihren Trittplatten, ein einziges Modell in Welteinheiten: Ursprung auf der Fahrbahnmitte
  -- des Segments BAT.seg (tracks/track13_leben.lua), z in Fahrtrichtung. SLINGS: wo die Wolle liegt, links, Mitte, rechts
  M3.SLINGS = { { 5.7, 4.6, 9.2 }, { 6.5, 4.6, 5.6 }, { 7.1, 4.6, 2.0 } }
  local function schleuder(new)
    local wood, dark, band = rgb(196, 138, 82), rgb(120, 80, 48), rgb(70, 50, 60)
    local m, fine = new(), (G.detail3d or 1) >= 2
    local n = fine and 5 or 3
    for i, p in ipairs(M3.SLINGS) do
      local x, z = p[1], p[3] + 1.5
      m:box(x - .8, -.9, z - 1.9, x + 1.5, .3, z + .9, dark, wood)
      m:limb(x, .3, z, .30, x, 3.4, z, .28, wood, n)
      for _, s in ipairs({ -1, 1 }) do
        m:limb(x, 3.2, z, .28, x + s * 1.15, 5.4, z, .22, wood, n)
        if fine then m:limb(x + s * 1.15, 5.2, z, .07, x + s * .35, 4.6, z - 1.9, .07, band, 3) end
      end
      local px = ({ -3, 0, 3 })[i]
      -- Zielscheibe; auf dem Tab5 eckiger und ohne den weissen Ring
      if fine then m:prism(10, px, 0, .30, 1.32, .40, 1.25, C.gold, C.gold):prism(10, px, 0, .40, .88, .43, .86, C.white, C.white):prism(8, px, 0, .43, .46, .46, .44, C.pink, C.pink)
      else m:prism(6, px, 0, .30, 1.34, .40, 1.26, C.gold, C.gold):prism(6, px, 0, .40, .70, .44, .66, C.pink, C.pink) end
    end
    return m
  end

  local baseDefine = M3.defineCritters
  function M3.defineCritters(def, new)
    baseDefine(def, new)
    def("huhn", huhn(new)) def("kraut", kraut(new))
    def("schleuder", schleuder(new))
    def("staub", new():ball(0, 0, 0, .5, 7, 5, function(k) return k <= 2 and rgb(244, 234, 212) or k == 3 and rgb(228, 214, 188) or rgb(204, 188, 160) end))
  end

  --- Huhn rennt aufgeregt hin und her und flattert dabei
  M3.CRITTERS.huhn = { "huhn", 2.0, function(_, x, y, z, yaw, h, now)
    r3d.mesh(M3.id.huhn, x, y + abs(sin(now * 11)) * .28, z, yaw + sin(now * 7) * .15, h, .08 * sin(now * 22), sin(now * 11) * .14)
  end }
end
