-- 3D-Modelle fuer Strecke 16 (Miaukyo): Catzilla, Lieferwagen, Oma Drift, Schirmkatzen, Sushi, Haarball, Schnurrkansen, Nachrichtenkatze.
-- Erweitert models3d_critters.lua wie models3d_freibad.lua. Auf dem Tab5 ist das Fach fuer Modelle voll, dort zeigt
-- tracks/track16_leben.lua gemalte Bilder oder vorhandene Modelle.
return function(G)
  local sin, cos, pi, abs, max = math.sin, math.cos, math.pi, math.abs, math.max
  local M3, C, rgb = G.M3, G.C, gfx.rgb
  if not (r3d and r3d.lamp) then return end                     -- Tab5: kein Platz
  local DARK, WHITE = rgb(44, 36, 44), rgb(255, 255, 255)
  local FUR, FUR2, STRIPE, CREAM, PINK, NOSE = rgb(255, 150, 54), rgb(246, 134, 42), rgb(206, 92, 26), rgb(255, 232, 200), rgb(255, 170, 180), rgb(236, 110, 120)
  local BOX, BOX2, TAPE = rgb(206, 160, 104), rgb(178, 132, 82), rgb(236, 226, 190)

  -- Ring k von oben, Streifen i rundherum: getigert auf dem Ruecken, hell am Bauch (i = seg ist vorn)
  local function tabby(seg, belly, top)
    return function(k, i)
      local a = (i - .5) / seg * 2 * pi
      if belly and cos(a) > belly and k > (top or 2) then return CREAM end
      if k % 2 == 0 and cos(a) < .25 then return STRIPE end
      return (i + k) % 2 == 0 and FUR or FUR2
    end
  end
  --- Zacke aus Pappe, mit Klebeband: Dreieck in der Ebene x = 0, Spitze nach hinten oben
  local function zacke(m, y, z, w, h, lean)
    local a, b, c = m:vert(-.14, y - w, z), m:vert(-.14, y + w, z + lean), m:vert(-.14, y + w * .55, z - h)
    local d, e, f = m:vert(.14, y - w, z), m:vert(.14, y + w, z + lean), m:vert(.14, y + w * .55, z - h)
    m:face(0, y, z - h * .3, BOX, a, b, c) m:face(0, y, z - h * .3, BOX, d, e, f) m:face(0, y, z - h * .3, BOX2, b, c, f, e) m:face(0, y, z - h * .3, BOX2, a, c, f, d)
    for s = -1, 1, 2 do m:box(s * .17 - .03, y - w * .2, z - h * .42, s * .17 + .03, y + w * .12, z - h * .1, TAPE) end
  end
  local function ohr(m, s, x, y, z, k)
    local a, b, c, d = m:vert(s * x, y, z - .8 * k), m:vert(s * (x + 2.9 * k), y - 1.6 * k, z), m:vert(s * (x + 2.1 * k), y + 4.2 * k, z - .2), m:vert(s * (x + 1.2 * k), y - .6 * k, z + 1.0 * k)
    m:face(s * (x + 1.4 * k), y, z, FUR2, a, b, c) m:face(s * (x + 1.4 * k), y, z, FUR, b, d, c) m:face(s * (x + 1.4 * k), y, z, FUR, d, a, c)
    local e, f, g = m:vert(s * (x + 2.3 * k), y - .6 * k, z + .62 * k), m:vert(s * (x + 1.3 * k), y - .1 * k, z + 1.06 * k), m:vert(s * (x + 2.0 * k), y + 2.9 * k, z + .30 * k)
    m:face(s * (x + 1.4 * k), y, z - 2, PINK, e, f, g)
  end
  local function pfote(m, x, y, z, r)
    m:ball(x, y, z, r, 9, 6, CREAM, .72, 1.2)
    for q = -1, 1 do m:ball(x + q * r * .55, y - r * .1, z + r * 1.05, r * .36, 6, 4, CREAM) m:limb(x + q * r * .55, y - r * .2, z + r * 1.3, r * .09, x + q * r * .55, y - r * .42, z + r * 1.62, .02, WHITE, 4) end
  end

  --- Stehend, 1 = Lebensgroesse, rund 34 hoch. Der Bauch schaut nach +z, der Ursprung liegt zwischen den Fuessen
  local function rumpf(new)
    local m = new():ball(0, 11.5, 0, 8.6, 16, 11, tabby(16, .62, 3), 1.28, .92)
    for _, s in ipairs({ -1, 1 }) do
      m:ball(s * 5.2, 5.6, 1, 4.3, 10, 7, tabby(10), 1.15, 1.1) pfote(m, s * 5.4, 1.5, 4.2, 2.9)
    end
    for k, q in ipairs({ { 19.4, -4.9, 1.3, 2.9 }, { 15.8, -7.1, 1.7, 3.9 }, { 11.6, -7.8, 1.8, 4.2 }, { 7.6, -7.0, 1.5, 3.4 } }) do zacke(m, q[1], q[2], q[3], q[4], k < 3 and .9 or -.5) end
    return m
  end
  -- Kopf: Ursprung im Hals
  local function kopf(new)
    local m = new():ball(0, 5, .4, 7.1, 16, 10, function(k, i)
      local a = (i - .5) / 16 * 2 * pi
      if cos(a) > .55 and k > 5 then return CREAM end
      if k <= 3 and (i % 4 < 2) and cos(a) > -.3 then return STRIPE end
      return (k % 3 == 0 and abs(sin(a)) > .5) and STRIPE or (i + k) % 2 == 0 and FUR or FUR2
    end, .86, .92)
    for _, s in ipairs({ -1, 1 }) do
      ohr(m, s, 2.4, 9.6, 0, 1)
      m:ball(s * 2.7, 6.3, 5.7, 1.75, 10, 7, rgb(255, 236, 120), 1.05, .55):ball(s * 2.55, 6.2, 6.5, .85, 8, 5, DARK, 1.35, .45):ball(s * 2.2, 6.9, 6.95, .28, 5, 3, WHITE)
      m:limb(s * 1.1, 7.7, 6.9, .30, s * 4.4, 8.8, 5.2, .22, DARK, 5)                                           -- boeser Blick, nicht ganz ernst gemeint
      m:ball(s * 1.45, 3.3, 6.6, 1.55, 9, 6, CREAM, .8, .8)
      for q = 0, 2 do m:limb(s * 2.4, 3.5 - q * .5, 7.0, .07, s * 7.8, 4.3 - q * 1.1, 6.0, .03, WHITE, 3) end
      m:limb(s * 1.1, 2.1, 7.2, .28, s * 1.1, 1.2, 7.3, .03, WHITE, 5)
    end
    m:ball(0, 4.2, 7.7, .62, 7, 5, NOSE, .8, .7):limb(0, 3.8, 7.8, .11, 0, 2.5, 7.5, .11, DARK, 4)
    for k, q in ipairs({ { 9.9, -3.9, 1.2, 2.3 }, { 6.4, -5.9, 1.3, 2.6 } }) do zacke(m, q[1], q[2], q[3], q[4], k == 1 and 1.4 or .7) end
    return m
  end
  -- Arm: Ursprung in der Schulter, haengt nach unten
  local function arm(new)
    local m = new():ball(0, -.6, 0, 2.9, 10, 7, tabby(10), 1.05)
    m:limb(0, -1, 0, 2.5, 0, -6, .8, 2.0, FUR, 9):limb(0, -6, .8, 2.0, 0, -8.6, 1.4, 1.9, STRIPE, 9):limb(0, -8.6, 1.4, 1.95, 0, -10.2, 1.8, 2.1, FUR2, 9)
    pfote(m, 0, -11, 2.2, 2.4)
    return m
  end
  local function schwanz(new)                                    -- Ursprung am Ansatz, Bogen nach hinten oben
    local m, last = new(), nil
    for k = 0, 9 do
      local u = k / 9
      local p = { 0, 1.5 + 9 * u * u, -9 * sin(u * 1.9) - 1 }
      if last then m:limb(last[1], last[2], last[3], 1.7 - u * .6, p[1], p[2], p[3], 1.65 - u * .7, k % 2 == 0 and STRIPE or FUR, 8) end
      last = p
    end
    return m:ball(last[1], last[2], last[3], 1.1, 8, 5, CREAM)
  end
  --- Schlafend, eingerollt: Rumpf laengs der x-Achse, Bauch nach +z, Kopf bei -x
  local function schlaf(new)
    local m = new():ball(1.5, 7.6, 0, 9.8, 18, 11, function(k, i)
      local a = (i - .5) / 18 * 2 * pi
      if cos(a) > .5 and k > 5 then return CREAM end
      if i % 3 == 0 and k < 8 then return STRIPE end
      return (i + k) % 2 == 0 and FUR or FUR2
    end, .86, 1.02):ball(9, 6.2, .5, 7.6, 14, 9, function(k, i) return i % 3 == 0 and k < 7 and STRIPE or (i + k) % 2 == 0 and FUR or FUR2 end, .86, 1.1)
    for k, q in ipairs({ { -4, 15.2, 1.5 }, { .4, 16.2, 1.9 }, { 5.2, 15.4, 1.8 }, { 9.8, 13.2, 1.5 } }) do       -- Zacken stehen nach oben
      local a, b, c = m:vert(q[1] - q[3], q[2] - 1, -1.2), m:vert(q[1] + q[3], q[2] - 1.4, -1.2), m:vert(q[1] + .5, q[2] + q[3] * 1.8, -2.4)
      local d = m:vert(q[1], q[2] - 1.2, -2.2)
      m:face(q[1], q[2], -1.7, BOX, a, b, c) m:face(q[1], q[2], -1.7, BOX2, b, d, c) m:face(q[1], q[2], -1.7, BOX2, d, a, c)
    end
    return m
  end
  local function schlafkopf(new)                                 -- Ursprung unterm Kinn, schaut nach +z
    local m = new():ball(0, 5.2, 0, 6.9, 16, 10, function(k, i)
      local a = (i - .5) / 16 * 2 * pi
      if cos(a) > .55 and k > 5 then return CREAM end
      if k <= 3 and i % 4 < 2 and cos(a) > -.3 then return STRIPE end
      return (i + k) % 2 == 0 and FUR or FUR2
    end, .82, .92)
    for _, s in ipairs({ -1, 1 }) do
      ohr(m, s, 2.4, 9.4, -.4, 1)
      m:limb(s * 1.5, 5.6, 6.25, .17, s * 2.7, 5.15, 6.1, .17, DARK, 4):limb(s * 2.7, 5.15, 6.1, .17, s * 4.0, 5.9, 5.3, .15, DARK, 4)
      m:ball(s * 1.45, 3.2, 5.9, 1.5, 9, 6, CREAM, .8, .8)
      for q = 0, 2 do m:limb(s * 2.4, 3.4 - q * .5, 6.4, .07, s * 7.6, 3.6 - q * .9, 5.6, .03, WHITE, 3) end
      pfote(m, s * 3.4, 1.3, 5.6, 2.2)
    end
    return m:ball(0, 4.1, 7.0, .6, 7, 5, NOSE, .8, .7)
  end
  local function auge(new) return new():ball(0, 0, 0, 1.55, 10, 7, rgb(255, 236, 120), 1, .5):ball(.1, 0, .62, .8, 8, 5, DARK, 1.3, .4):ball(-.2, .6, 1.0, .25, 5, 3, WHITE) end
  --- Der Schwanz quer ueber der Strasse: Ursprung am Ansatz, laeuft nach -z, am Ende eingerollt
  local function querschwanz(new)
    local m, last = new(), nil
    local P = { { -11, 3.0, 6 }, { -6, 2.5, 3.2 }, { -2, 2.0, .6 }, { 0, 1.7, -3 }, { 0, 1.7, -7 }, { 0, 1.7, -11 }, { 0, 1.7, -15 }, { 0, 1.7, -19 }, { 0, 1.7, -23 }, { .8, 1.6, -26.5 }, { 3.6, 1.5, -28.6 }, { 6.4, 1.4, -27.4 }, { 6.8, 1.3, -24.8 } }
    for k, p in ipairs(P) do
      local r = 2.2 - .07 * k
      if last then m:limb(last[1], last[2], last[3], r + .07, p[1], p[2], p[3], r, k % 2 == 0 and STRIPE or FUR, 9) m:ball(p[1], p[2], p[3], r, 8, 5, k % 2 == 0 and STRIPE or FUR2) end
      last = p
    end
    return m:ball(last[1], last[2], last[3], 1.5, 8, 5, CREAM)
  end

  -- ===== Verkehr und Leute =====
  local function rad(m, x, y, z, r)                       -- Reifen mit geschlossenen Flanken und Radkappe
    m:limb(x - .18, y, z, r, x + .18, y, z, r, DARK, 9)
    for _, s in ipairs({ -1, 1 }) do for q = 1, 2 do
      local R, col, o, c = q == 1 and r or r * .56, q == 1 and DARK or rgb(206, 210, 222), .17 + q * .02
      c = m:vert(x + s * o, y, z)
      local ring = {}
      for i = 0, 8 do local a = i * 2 * pi / 9 ring[i] = m:vert(x + s * o, y + cos(a) * R, z + sin(a) * R) end
      for i = 0, 8 do m:face(x, y, z, col, c, ring[i], ring[(i + 1) % 9]) end
    end end
  end
  local function wagen(col, col2) return function(new)            -- Lieferwagen, faehrt nach +z
    local m = new():box(-1.35, .55, -2.9, 1.35, 3.5, 1.3, WHITE, rgb(232, 234, 242)):box(-1.35, .55, 1.3, 1.35, 2.0, 2.7, col, col):box(-1.25, 2.0, 1.3, 1.25, 3.2, 2.0, rgb(70, 96, 130), col)
    m:box(-1.38, 1.5, -2.92, 1.38, 1.95, 1.3, col) m:box(-1.2, .8, -2.96, 1.2, 3.2, -2.9, col2)
    m:limb(0, 1.7, -3.0, .5, 0, 1.7, -3.08, .5, WHITE, 10):ball(0, 1.62, -3.08, .26, 8, 4, DARK, .8, .3)                -- Pfote hinten drauf
    for q = -1, 1 do m:ball(q * .30, 2.0 - abs(q) * .08, -3.08, .12, 6, 3, DARK, 1, .3) end
    for _, s in ipairs({ -1, 1 }) do rad(m, s * 1.3, .55, -1.8, .55) rad(m, s * 1.3, .55, 1.7, .55) m:ball(s * .95, 1.2, 2.72, .22, 6, 4, rgb(255, 246, 200)) m:box(s * 1.05 - .16, .9, -3.0, s * 1.05 + .16, 1.25, -2.94, C.red)
      local a, b, c = m:vert(s * 1.3, 3.5, .9), m:vert(s * .5, 3.5, .9), m:vert(s * 1.05, 4.5, .9) m:face(s * .9, 3.8, 0, col, a, b, c) local d, e, f = m:vert(s * 1.3, 3.5, .8), m:vert(s * .5, 3.5, .8), m:vert(s * 1.05, 4.5, .8) m:face(s * .9, 3.8, 2, col, d, e, f) end
    return m
  end end
  local function oma(new)                                        -- kleiner schwarz-weisser Flitzer, am Steuer Oma Drift mit Dutt
    local m = new():box(-1.05, .42, -2.0, 1.05, 1.15, 2.1, WHITE, WHITE):box(-1.07, .42, -2.02, 1.07, .66, 2.12, DARK):box(-.9, 1.15, -.95, .9, 1.25, .5, DARK)
    m:box(-.98, 1.15, .55, .98, 1.36, 1.95, WHITE):box(-.98, 1.15, -1.95, .98, 1.42, -.95, WHITE):box(-.3, 1.37, .7, .3, 1.40, 1.9, DARK)
    m:box(-.9, 1.25, .55, .9, 1.75, .65, rgb(160, 200, 226)):box(-.9, 1.6, -1.95, .9, 1.72, -1.5, DARK):limb(-.6, 1.1, -1.7, .06, -.6, 1.6, -1.7, .06, DARK, 4):limb(.6, 1.1, -1.7, .06, .6, 1.6, -1.7, .06, DARK, 4)
    local G1, G2 = rgb(190, 188, 200), rgb(160, 158, 174)
    m:ball(0, 1.6, -.5, .5, 9, 6, rgb(150, 96, 170), 1.1):ball(0, 2.45, -.4, .52, 10, 7, function(k, i) return (i + k) % 3 == 0 and G2 or G1 end, .9)
    m:ball(0, 3.0, -.62, .26, 8, 5, WHITE) for _, s in ipairs({ -1, 1 }) do local a, b, c = m:vert(s * .12, 2.82, -.4), m:vert(s * .46, 2.66, -.4), m:vert(s * .36, 3.14, -.42) m:face(0, 2.6, -1, G2, a, b, c) m:face(0, 2.6, 1, G2, a, b, c)
      m:hoop(s * .19, 2.48, .09, .15, .03, "z", 8, C.gold):ball(s * .19, 2.48, .06, .07, 5, 3, DARK) rad(m, s * 1.0, .42, -1.3, .42) rad(m, s * 1.0, .42, 1.35, .42) m:ball(s * .7, .9, 2.1, .16, 6, 4, rgb(255, 240, 180)) m:box(s * .75 - .2, .75, -2.05, s * .75 + .2, .98, -2.0, C.red) end
    return m:ball(0, 2.3, .1, .07, 5, 3, NOSE)
  end
  local function schirmkatze(fur, dark, schirm, rand) return function(new)        -- laeuft nach +z, 1 = Einheit, rund 3 hoch
    local m = new():ball(0, 1.05, 0, .55, 9, 6, function(k, i) return k > 3 and cos((i - .5) / 9 * 2 * pi) > .5 and CREAM or k % 2 == 0 and dark or fur end, 1.25)
    for _, s in ipairs({ -1, 1 }) do m:limb(s * .25, .6, 0, .18, s * .25, .12, s * .28, .16, fur, 6):ball(s * .25, .12, s * .28 + .08, .19, 6, 3, CREAM, .6, 1.2) end
    m:ball(0, 2.05, .05, .58, 10, 7, function(k, i) return k == 2 and i % 2 == 0 and dark or fur end, .88)
    for _, s in ipairs({ -1, 1 }) do
      local a, b, c = m:vert(s * .14, 2.48, .02), m:vert(s * .52, 2.30, .02), m:vert(s * .42, 2.86, 0) m:face(s * .3, 2.5, -1, dark, a, b, c) m:face(s * .3, 2.5, 1, dark, a, b, c)
      m:ball(s * .21, 2.12, .54, .10, 6, 4, DARK) m:ball(s * .2, 2.16, .62, .03, 4, 3, WHITE)
    end
    m:ball(0, 1.96, .62, .06, 5, 3, NOSE):limb(.45, 1.35, .2, .13, .62, 1.75, .35, .12, fur, 5):limb(.62, 1.5, .35, .035, .62, 3.5, .2, .03, DARK, 4)
    local n, top = 10, m:vert(.62, 3.75, .2)                   -- Schirm aus Dreiecken, von oben und unten zu sehen
    local ring = {}
    for i = 1, n do local a = i * 2 * pi / n ring[i] = m:vert(.62 + sin(a) * 1.35, 3.05 + (i % 2) * .06, .2 + cos(a) * 1.35) end
    for i = 1, n do local j, c = i % n + 1, i % 2 == 0 and schirm or rand m:face(.62, 2, .2, c, top, ring[i], ring[j]) m:face(.62, 5, .2, c, top, ring[i], ring[j]) end
    return m:limb(0, .9, -.45, .10, .1, 1.5, -1.0, .07, fur, 5)
  end end
  local function sushi(kind) return function(new)
    local m = new():prism(12, 0, 0, 0, 1.05, .12, 1.15, rgb(210, 60, 70), WHITE)
    if kind == "wasabi" then
      m:ball(0, .5, 0, .72, 8, 5, function(k, i) return (i + k) % 2 == 0 and rgb(150, 210, 70) or rgb(122, 186, 56) end, .95)
      for _, s in ipairs({ -1, 1 }) do m:ball(s * .22, .72, .58, .1, 5, 3, DARK) m:limb(s * .08, .86, .62, .035, s * .36, 1.0, .5, .035, DARK, 4) end
      for q = 0, 4 do local a = q * 1.25 m:limb(cos(a) * .3, 1.1, sin(a) * .3, .08, cos(a) * .5, 1.6, sin(a) * .5, .01, rgb(255, 120, 50), 4) end
      return m
    end
    m:ball(0, .42, 0, .62, 9, 5, rgb(255, 252, 244), .62, 1.4)
    for k = 0, 5 do m:box(-.52, .66, -.84 + k * .28, .52, .92, -.56 + k * .28, k % 2 == 0 and rgb(255, 130, 84) or rgb(255, 196, 160)) end
    return m:box(-.56, .2, -.14, .56, .97, .14, rgb(34, 60, 48))
  end end
  local function haarball(new)
    local m = new():ball(0, .9, 0, .95, 9, 7, function(k, i) return (i * 2 + k) % 3 == 0 and STRIPE or (i + k) % 2 == 0 and FUR or rgb(186, 110, 60) end, .9)
    for k = 0, 15 do local a, b = k * 2.4, (k % 5 - 1.5) * .45 m:limb(cos(a) * .8 * cos(b), .9 + sin(b) * .8, sin(a) * .8 * cos(b), .09, cos(a + .4) * 1.35 * cos(b), .95 + sin(b) * 1.3, sin(a + .4) * 1.35 * cos(b), .02, k % 2 == 0 and FUR2 or STRIPE, 4) end
    return m
  end
  local function zug(front) return function(new)                 -- Schnurrkansen, ein Wagen 18 lang, Nase nach +z
    local W, B2 = rgb(244, 246, 252), rgb(54, 120, 214)
    local m, n = new(), front and 7 or 2
    local function P(z, k) local t = front and max(0, (z - 3) / 7) or 0 local w, h = 1.7 * (1 - t ^ 2 * .72), 3.3 * (1 - t ^ 1.6 * .62) return ({ { -w, .1 }, { -w, h * .62 }, { -w * .68, h }, { w * .68, h }, { w, h * .62 }, { w, .1 } })[k] end
    local zs = front and { -9, 3, 5, 6.5, 8, 9.2, 10 } or { -9, 9 }
    for q = 1, n - 1 do for k = 1, 5 do
      local z0, z1 = zs[q], zs[q + 1]
      local function V(z, e) local p = P(z, e) return m:vert(p[1], p[2], z) end
      m:face(0, 1.4, (z0 + z1) / 2, (k == 1 or k == 5) and W or k == 3 and rgb(226, 230, 242) or W, V(z0, k), V(z0, k + 1), V(z1, k + 1), V(z1, k))
    end end
    for _, s in ipairs({ -1, 1 }) do
      m:box(s * 1.72 - .03, .7, -9, s * 1.72 + .03, 1.05, 3, B2)
      for k = 0, 4 do m:box(s * 1.72 - .05, 1.35, -8.4 + k * 2.2, s * 1.72 + .05, 2.0, -6.9 + k * 2.2, rgb(255, 224, 140)) end
      if front then
        local a, b, c = m:vert(s * 1.1, 3.2, 3.4), m:vert(s * .35, 3.3, 3.4), m:vert(s * .8, 4.3, 3.0) m:face(s * .7, 3.5, 2, B2, a, b, c) m:face(s * .7, 3.5, 5, B2, a, b, c)
        m:ball(s * .62, 1.5, 8.9, .24, 6, 4, DARK) for q = 0, 1 do m:limb(s * .5, 1.0 - q * .2, 9.6, .04, s * 1.7, 1.15 - q * .4, 9.2, .02, DARK, 3) end
      end
    end
    if front then m:ball(0, 1.05, 10.05, .2, 6, 4, NOSE) end
    return m
  end end
  local function news(new)                                       -- Nachrichtenkatze fuer die grossen Schirme, 12 x 7.4, schaut nach +z
    local m = new():box(-6.5, -3.9, -.1, 6.5, 3.9, 0, rgb(40, 66, 140)):box(-6.5, -3.9, .0, 6.5, -2.5, .25, C.red)
    m:ball(-2.6, -2.2, .3, 2.5, 10, 6, rgb(60, 60, 84), .8, .2):ball(-2.6, .7, .45, 2.1, 12, 8, function(k, i) return k == 2 and i % 2 == 0 and rgb(120, 122, 140) or rgb(160, 162, 180) end, .86, .25)
    for _, s in ipairs({ -1, 1 }) do local a, b, c = m:vert(-2.6 + s * .5, 2.3, .4), m:vert(-2.6 + s * 1.9, 1.7, .4), m:vert(-2.6 + s * 1.5, 3.6, .4) m:face(-2.6, 2, -1, rgb(120, 122, 140), a, b, c) m:ball(-2.6 + s * .75, .9, .95, .34, 8, 5, DARK, 1.2, .3) end
    m:ball(-2.6, .2, 1.0, .2, 6, 4, NOSE, .8, .4):limb(-1.2, -2.6, .9, .14, -1.9, -.9, 1.0, .14, DARK, 5):ball(-1.9, -.7, 1.0, .4, 7, 5, rgb(90, 90, 110))
    -- rechts im Bild: er
    m:box(.9, -2.1, .0, 6.0, 3.2, .1, rgb(255, 176, 110)):ball(3.4, -.9, .2, 1.5, 10, 6, FUR, 1.1, .2):ball(3.4, 1.1, .3, 1.25, 10, 7, FUR2, .85, .3)
    for _, s in ipairs({ -1, 1 }) do local a, b, c = m:vert(3.4 + s * .3, 2.0, .3), m:vert(3.4 + s * 1.15, 1.7, .3), m:vert(3.4 + s * .9, 2.9, .3) m:face(3.4, 1.8, -1, STRIPE, a, b, c) m:ball(3.4 + s * .45, 1.3, .62, .22, 6, 4, rgb(255, 236, 120), 1, .3) end
    return m
  end
  local function band(new)                                       -- Foerderband quer ueber die Strasse, 1 = eine halbe Strassenbreite
    return new():box(-1, 0, -1.25, 1, .09, 1.25, rgb(62, 60, 76), rgb(92, 90, 110)):box(-1, 0, -1.45, 1, .14, -1.2, C.gold):box(-1, 0, 1.2, 1, .14, 1.45, C.gold)
  end
  local function licht(col) return function(new) return new():ball(0, 0, 0, .42, 8, 5, col, 1, .6) end end

  local baseDefine = M3.defineCritters
  function M3.defineCritters(def, new)
    baseDefine(def, new)
    def("zRumpf", rumpf(new)) def("zKopf", kopf(new)) def("zArm", arm(new)) def("zSchwanz", schwanz(new))
    def("zSchlaf", schlaf(new)) def("zSchlafkopf", schlafkopf(new)) def("zAuge", auge(new)) def("zQuer", querschwanz(new))
    def("s16vanA", wagen(rgb(250, 170, 50), rgb(255, 214, 120))(new)) def("s16vanB", wagen(rgb(70, 150, 220), rgb(160, 206, 246))(new)) def("s16oma", oma(new))
    def("s16schirmA", schirmkatze(rgb(178, 180, 196), rgb(130, 132, 150), rgb(240, 250, 255), rgb(180, 226, 250))(new))
    def("s16schirmB", schirmkatze(rgb(250, 246, 240), rgb(226, 190, 150), C.red, rgb(255, 200, 200))(new))
    def("s16schirmC", schirmkatze(rgb(74, 70, 84), rgb(52, 48, 62), rgb(255, 214, 80), rgb(255, 236, 160))(new))
    def("s16lachs", sushi("lachs")(new)) def("s16wasabi", sushi("wasabi")(new)) def("s16haar", haarball(new)) def("s16band", band(new))
    def("s16zug", zug(true)(new)) def("s16wagen", zug(false)(new)) def("s16news", news(new))
    def("s16rot", licht(rgb(255, 70, 60))(new)) def("s16gruen", licht(rgb(90, 240, 130))(new))
  end
end
