-- 3D-Modelle fuer Strecke 15 (Freibad Wasserscheu): Wespe, Wassereimer, Pommes, Ringe, Welle, Wasserstrahl, Ampel am Drehkreuz.
-- Erweitert models3d_critters.lua wie models3d_tempel.lua. Auf dem Tab5 ist das Fach fuer Modelle voll, dort nimmt
-- tracks/track15_leben.lua ersatzweise vorhandene Modelle.
return function(G)
  local sin, cos, pi, abs = math.sin, math.cos, math.pi, math.abs
  local M3, C, rgb = G.M3, G.C, gfx.rgb
  if not (r3d and r3d.lamp) then return end                     -- Tab5: kein Platz
  local DARK, WHITE, YEL = rgb(44, 36, 44), rgb(255, 255, 255), rgb(255, 206, 50)
  local WATER, WATER2, FOAM = rgb(96, 196, 236), rgb(140, 218, 246), rgb(240, 250, 255)

  local function wespe(new)
    local m = new():ball(0, 0, -.35, .42, 10, 8, function(k) return k % 2 == 0 and YEL or DARK end, .95, 1.5):limb(0, 0, -.9, .12, 0, -.05, -1.25, .01, DARK, 5)
    m:ball(0, .05, .42, .34, 9, 6, YEL)
    for _, s in ipairs({ -1, 1 }) do
      m:ball(s * .16, .12, .68, .12, 7, 4, WHITE):ball(s * .15, .12, .77, .06, 6, 3, DARK):limb(s * .27, .30, .66, .03, s * .05, .20, .78, .03, DARK, 4)       -- boeser Blick
      m:limb(s * .1, .34, .5, .025, s * .22, .6, .62, .02, DARK, 4):ball(s * .22, .62, .62, .05, 5, 3, DARK)
      m:ball(s * .48, .38, -.1, .34, 8, 4, rgb(226, 242, 255), .18, .7)
    end
    return m
  end
  local function eimer(new)                                      -- 1 = Lebensgroesse, Aufhaengung in der Mitte
    local m = new():prism(14, 0, 0, -2.2, 1.9, 1.8, 2.7, function(i) return i % 2 == 0 and C.red or rgb(246, 110, 96) end, WATER, C.red)
    m:hoop(0, 1.8, 0, 2.7, .16, "y", 16, WHITE):hoop(0, -2.1, 0, 1.95, .14, "y", 14, WHITE):hoop(0, 1.7, 0, 2.6, .10, "z", 16, rgb(200, 206, 216))
    for _, s in ipairs({ -1, 1 }) do m:ball(s * .8, .3, -2.3, .42, 8, 5, WHITE):ball(s * .76, .28, -2.62, .2, 7, 4, DARK) end
    return m
  end
  local function schwall(new)                                    -- Wassersaeule, unten breit
    local m = new()
    for k = 0, 9 do local a = k * 2 * pi / 10 m:limb(cos(a) * 1.3, 7, sin(a) * 1.3, .5, cos(a) * 2.2, .2, sin(a) * 2.2, .9, k % 2 == 0 and WATER or WATER2, 5) m:ball(cos(a) * 2.9, .5, sin(a) * 2.9, .7, 6, 4, FOAM) end
    return m
  end
  local function pommes(new)
    local m = new():prism(4, 0, 0, -.5, .36, .35, .55, C.red, C.red, C.red)
    for k = 0, 10 do local a, r = k * 2.4, .05 * k ^ .7 m:limb(cos(a) * r, .1, sin(a) * r, .075, cos(a) * r * 1.5, .75 + .09 * (k % 4), sin(a) * r * 1.5, .07, k % 2 == 0 and YEL or rgb(250, 184, 60), 4) end
    return m
  end
  local function torus(m, R, r, n, col) for i = 0, n - 1 do local a, b = i * 2 * pi / n, (i + 1) * 2 * pi / n m:limb(cos(a) * R, 0, sin(a) * R, r, cos(b) * R, 0, sin(b) * R, r, col(i), 6) end return m end
  local function reif(R, r, a, b) return function(new) return torus(new(), R, r, 16, function(i) return i // 2 % 2 == 0 and a or b end) end end
  local function welle(new)                                      -- rollende Welle quer ueber die Bahn, Kamm nach +z
    local m, W = new(), 11
    local n = 12
    for k = 0, n - 1 do
      local x0, x1 = -W + 2 * W * k / n, -W + 2 * W * (k + 1) / n
      local function P(x, e) local q = 1 - .35 * (x / W) ^ 2 local p = ({ { 0, -3.4 }, { 1.5 * q, -1.6 }, { 2.7 * q, -.1 }, { 2.9 * q, .9 }, { 2.1 * q, 1.5 }, { 1.0 * q, .9 }, { 0, 1.2 } })[e] return m:vert(x, p[1], p[2]) end
      for e = 1, 6 do
        local a, b, c, d = P(x0, e), P(x1, e), P(x1, e + 1), P(x0, e + 1)
        local col = (e == 3 or e == 4) and FOAM or (k + e) % 2 == 0 and WATER or WATER2
        local f = m.f
        for _, o in ipairs({ { a, b, c, d }, { d, c, b, a } }) do f[#f + 1], f[#f + 2], f[#f + 3], f[#f + 4], f[#f + 5] = o[1], o[2], o[3], o[4], col end
      end
    end
    for k = 0, 8 do m:ball(-W + 1.2 + k * (2 * W - 2.4) / 8, 2.5 - .35 * abs(k - 4) / 4, 1.1, .5 + .12 * (k % 3), 6, 4, FOAM) end
    return m
  end
  local function strahl(new)                                     -- Sprenger: Tropfenbogen nach +z
    local m = new():limb(0, -.5, 0, .2, 0, .2, 0, .16, rgb(90, 160, 90), 6)
    for k = 1, 13 do local u = k / 13 m:ball(0, .2 + 5.2 * u * (1 - u) * 1.3, u * 12, .10 + .16 * u, 5, 3, k % 2 == 0 and WATER2 or FOAM) end
    return m
  end
  local function ampel(col, mark) return function(new)
    local m = new():box(-1, -.9, -.2, 1, .9, .1, WHITE):box(-.86, -.76, .1, .86, .76, .16, col)
    if mark then m:limb(-.5, -.5, .24, .12, .5, .5, .24, .12, WHITE, 4):limb(-.5, .5, .24, .12, .5, -.5, .24, .12, WHITE, 4)
    else m:limb(0, .5, .24, .12, 0, -.45, .24, .12, WHITE, 4):limb(0, -.5, .24, .12, .42, -.05, .24, .12, WHITE, 4):limb(0, -.5, .24, .12, -.42, -.05, .24, .12, WHITE, 4) end
    return m:limb(0, .9, 0, .06, 0, 3, 0, .06, rgb(196, 212, 224), 4)
  end end

  local baseDefine = M3.defineCritters
  function M3.defineCritters(def, new)
    baseDefine(def, new)
    def("wespe", wespe(new)) def("eimer", eimer(new)) def("schwall", schwall(new)) def("pommes", pommes(new)) def("welle", welle(new)) def("strahl", strahl(new))
    def("rettung", reif(1.35, .42, C.red, WHITE)(new)) def("zielring", reif(3, .5, YEL, WHITE)(new))
    def("ampel", ampel(rgb(70, 190, 90))(new)) def("ampelRot", ampel(C.red, true)(new))
  end
  --- Kleiner Wespenschwarm, der ueber der Bahn hin und her zieht
  M3.CRITTERS.wespen = { "wespe", 2.4, function(ob, x, y, z, yaw, h, now)
    for k = 0, 5 do
      local a = now * (2.2 + k * .2) + k * 1.05
      r3d.mesh(M3.id.wespe, x + cos(a) * 1.5, y + 1.7 + sin(now * 4 + k * 2) * .8, z + sin(a) * 1.3, -a, .85, 0, sin(now * 38 + k) * .18)
    end
  end }
end
