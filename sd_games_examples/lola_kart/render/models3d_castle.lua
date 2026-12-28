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

  local baseDefine = M3.defineCritters
  function M3.defineCritters(def, new)
    baseDefine(def, new)
    def("huhn", huhn(new)) def("kraut", kraut(new))
    def("staub", new():ball(0, 0, 0, .5, 7, 5, function(k) return k <= 2 and rgb(244, 234, 212) or k == 3 and rgb(228, 214, 188) or rgb(204, 188, 160) end))
  end

  --- Huhn rennt aufgeregt hin und her und flattert dabei
  M3.CRITTERS.huhn = { "huhn", 2.0, function(_, x, y, z, yaw, h, now)
    r3d.mesh(M3.id.huhn, x, y + abs(sin(now * 11)) * .28, z, yaw + sin(now * 7) * .15, h, .08 * sin(now * 22), sin(now * 11) * .14)
  end }
end
