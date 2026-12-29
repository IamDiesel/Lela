-- Lola-Kart 3D · Figuren der Strecke 13 (Burg Schnurrstein): Biker, Foerster, Huehner, Ritter, Jury, Hofleute, Belagerer
--
-- Baukasten und Regeln: render/folk.lua und render/folk_cats.lua. Aufgestellt werden sie in tracks/track13_leben.lua mit
-- FOLK.stage(name, x, y, z, hoehe, { ... }). Es gibt dazu keine gemalten Bilder, auf dem Tab5 bleiben sie weg.
-- Masse: Katze rund 1 hoch, Boden bei y = 0, Blickrichtung +z.
return function(G)
  local sin, cos, pi, max = math.sin, math.cos, math.pi, math.max
  local F, K, C, rgb = G.FOLK, G.FOLK.K, G.C, gfx.rgb
  local M, FUR = F.mesh, K.FUR
  local DARK, WHITE = K.DARK, K.WHITE
  FUR.tabby = { a = rgb(150, 124, 98), b = rgb(98, 76, 60), belly = rgb(236, 220, 198), eye = rgb(120, 190, 90) }
  for _, l in ipairs({ "open", "happy", "grim" }) do M[l .. "_tabby"] = function(n) return K.head(n, FUR.tabby, l) end end
  M.arm_tabby = function(n) return K.arm(n, FUR.tabby) end M.tail_tabby = function(n) return K.tail(n, FUR.tabby) end M.sit_tabby = function(n) return K.sit(n, FUR.tabby) end
  for name, f in pairs(FUR) do M["tb_" .. name] = function(n) return K.body(n, f) end end
  M.tb_foerster = function(n) return K.body(n, FUR.grey, "scarf", rgb(60, 120, 70)) end
  local function bike(col) return function(new)
    local m = new()
    for _, z in ipairs({ -0.40, 0.42 }) do m:hoop(0, 0.22, z, 0.20, 0.034, "x", 12, DARK) m:hoop(0, 0.22, z, 0.035, 0.03, "x", 5, C.gold)
      for i = 0, 3 do local a = i * pi / 4 m:limb(0, 0.22 + sin(a) * .19, z + cos(a) * .19, 0.006, 0, 0.22 - sin(a) * .19, z - cos(a) * .19, 0.006, rgb(200, 206, 216), 3) end end
    m:limb(0, 0.22, -0.40, 0.022, 0, 0.24, 0, 0.026, col, 5):limb(0, 0.24, 0, 0.03, 0, 0.50, 0.28, 0.03, col, 5):limb(0, 0.48, -0.12, 0.026, 0, 0.50, 0.28, 0.026, col, 5)
    m:limb(0, 0.24, 0, 0.026, 0, 0.54, -0.15, 0.024, col, 5):limb(0, 0.22, -0.40, 0.02, 0, 0.48, -0.12, 0.02, col, 5)
    m:limb(0, 0.22, 0.42, 0.026, 0, 0.62, 0.26, 0.026, rgb(210, 214, 224), 5):limb(-0.24, 0.63, 0.24, 0.02, 0.24, 0.63, 0.24, 0.02, DARK, 5)
    m:ball(0, 0.56, -0.17, 0.07, 6, 3, DARK, 0.5, 1.5)
    m:ball(0.05, 0.68, 0.27, 0.035, 5, 3, C.gold)                                   -- Klingel
    return m end end
  M.bike_red, M.bike_blue, M.bike_pink = bike(rgb(232, 66, 58)), bike(rgb(58, 128, 220)), bike(rgb(244, 120, 170))
  local function helm(a, b) return function(new) local m = new():ball(0, 0.255, -0.015, 0.180, 12, 5, function(k, i) return (i % 4 == 0) and b or a end, 0.66, 1.05) return m:box(-0.11, 0.262, 0.13, 0.11, 0.282, 0.24, b) end end
  M.helm_red, M.helm_blue, M.helm_pink = helm(rgb(240, 200, 60), rgb(232, 66, 58)), helm(rgb(90, 180, 240), WHITE), helm(rgb(244, 120, 170), WHITE)
  M.foersterhut = function(new) return new():prism(12, 0, 0, 0.285, 0.250, 0.305, 0.250, rgb(58, 96, 62), rgb(70, 116, 74), rgb(44, 76, 50)):prism(9, 0, 0, 0.305, 0.150, 0.420, 0.110, rgb(70, 116, 74), rgb(80, 128, 84)):prism(9, 0, 0, 0.305, 0.154, 0.335, 0.148, rgb(150, 60, 50)):limb(0.13, 0.33, 0, 0.02, 0.20, 0.56, -0.06, 0.006, WHITE, 4) end
  M.klemmbrett = function(new) return new():box(-0.10, -0.02, 0, 0.10, 0.24, 0.02, rgb(150, 104, 64)):box(-0.085, 0, 0.02, 0.085, 0.20, 0.028, WHITE):box(-0.04, 0.20, 0.0, 0.04, 0.26, 0.04, rgb(170, 176, 190)) end
  M.huhn = function(new)
    local m = new():ball(0, 0.42, 0, 0.30, 9, 6, WHITE, 0.9, 1.2):ball(0, 0.80, 0.24, 0.17, 8, 5, WHITE)
    m:prism(4, 0, 0.44, 0.76, 0.06, 0.80, 0.0, rgb(250, 170, 40)):limb(0, 0.78, 0.38, 0.05, 0, 0.76, 0.52, 0.01, rgb(250, 170, 40), 4)
    for _, s in ipairs({ -1, 1 }) do m:ball(s * 0.12, 0.85, 0.36, 0.035, 5, 3, DARK) m:limb(s * 0.11, 0.18, 0, 0.022, s * 0.11, 0, 0.03, 0.022, rgb(250, 170, 40), 4) m:ball(s * 0.27, 0.44, -0.04, 0.17, 6, 4, rgb(236, 232, 224), 0.8, 1.2) end
    m:limb(0, 0.50, -0.26, 0.12, 0, 0.78, -0.50, 0.03, rgb(236, 232, 224), 5):ball(0, 0.64, 0.36, 0.045, 5, 3, C.red)
    return m end
  M.huhnhelm = function(new) return new():ball(0, 0.90, 0.22, 0.175, 9, 4, rgb(58, 160, 220), 0.7):box(-0.02, 1.0, 0.10, 0.02, 1.05, 0.34, C.red) end
  M.ritterkopf = function(new)
    local s1, s2 = rgb(176, 184, 198), rgb(140, 148, 164)
    local m = new():prism(10, 0, 0.0, 0.02, 0.175, 0.36, 0.165, K.stripes(s1, s2), s1):box(-0.13, 0.19, 0.12, 0.13, 0.235, 0.185, DARK)
    for _, s in ipairs({ -1, 1 }) do m:prism(4, s * 0.10, 0, 0.35, 0.065, 0.49, 0, s2) m:ball(s * 0.06, 0.212, 0.180, 0.018, 5, 3, rgb(250, 220, 80)) end
    return m:limb(0, 0.36, -0.03, 0.03, 0, 0.56, -0.14, 0.05, C.red, 5) end
  M.heu = function(new) local m = new() for i = 0, 8 do local a = i * 2 * pi / 9 m:limb(cos(a) * .03, -0.06, sin(a) * .03, 0.016, cos(a) * .13, 0.22, sin(a) * .13, 0.012, i % 2 == 0 and rgb(236, 204, 96) or rgb(214, 176, 70), 3) end return m:hoop(0, 0.02, 0, 0.055, 0.02, "y", 6, rgb(170, 110, 60)) end
  M.handtuch = function(new) return new():prism(10, 0, 0, 0.30, 0.20, 0.44, 0.14, K.stripes(rgb(120, 200, 230), WHITE)) end
  M.tropfen = function(new) return new():ball(0, 0, 0, 0.03, 5, 3, rgb(130, 200, 240), 1.5) end

  local A = {}
  -- Biker: t = { fur, face, bike, helm, pitch, arms = "lenker" | "hoch" | "superkatze" }
  function A.biker(t) return { draw = function(p, now)
    local th = t.pitch or 0 local ct, st = cos(th), sin(th)
    local function q(n, x, y, z, dy, pi_, ro, k) y, z = y or 0, z or 0 p(n, x or 0, y * ct + z * st, z * ct - y * st, dy or 0, (pi_ or 0) - th, ro or 0, k) end
    q(t.bike)
    if t.arms == "superkatze" then
      q("tb_" .. t.fur, 0, 0.98, 0.06, 0, 1.25) q((t.face or "happy") .. "_" .. t.fur, 0, 1.14, 0.62) q(t.helm, 0, 1.14, 0.62)
      for _, s in ipairs({ -1, 1 }) do q("arm_" .. t.fur, s * .15, 1.08, 0.50, 0, .30) end
      q("tail_" .. t.fur, 0, 1.05, -.05, .2, -.3)
    else
      q("tb_" .. t.fur, 0, 0.36, -0.12, 0, 0.22) q((t.face or "happy") .. "_" .. t.fur, 0, 0.88, 0.04) q(t.helm, 0, 0.88, 0.04) q("tail_" .. t.fur, 0, 0.58, -0.24, sin(now * 3) * .4)
      for _, s in ipairs({ -1, 1 }) do if t.arms == "hoch" then q("arm_" .. t.fur, s * .15, .83, 0, 0, 0, s * 2.5) else q("arm_" .. t.fur, s * .16, .84, .02, 0, -0.75, s * .12) end end
    end end } end
  function A.foerster() return { draw = function(p, now, ph, look)
    p("tb_foerster") p("grim_grey", 0, .53, .01, .1) p("foersterhut", 0, .53, .01, .1) p("tail_grey", 0, .22, -.10, sin(now * 2) * .4)
    p("arm_grey", -.15, .47, 0, 0, -1.2, 0) p("klemmbrett", -.13, .42, .24, .1, -.35) p("arm_grey", .15, .47, 0, 0, -1.9, .5) end } end
  function A.huhn(h) return { draw = function(p, now, ph) p("huhn", 0, 0, 0) if h then p("huhnhelm", 0, 0, 0) end end } end
  function A.ritter() return { draw = function(p, now) p("tb_white") p("ritterkopf", 0, .49, .01, 0, 0, 0, .86) p("tail_white", 0, .22, -.10, .3) p("arm_white", .15, .47, 0, 0, -1.35, 0) p("heu", .15, .44, .26, 0, .5) p("arm_white", -.15, .47, 0, 0, 0, -.5) end } end
  M.krone = function(new) local m = new():prism(10, 0, 0, 0.29, 0.13, 0.35, 0.14, C.gold) for i = 0, 4 do local a = i * 2 * pi / 5 m:prism(3, cos(a) * .12, sin(a) * .12, .34, .04, .46, 0, C.gold) end return m end
  M.kochmuetze = function(new) return new():prism(10, 0, 0, 0.29, 0.13, 0.40, 0.13, WHITE):ball(0, 0.45, 0, 0.18, 10, 5, WHITE, 0.6) end
  M.fischkessel = function(new) return new():prism(10, 0, 0, -0.10, 0.10, 0.12, 0.17, rgb(96, 92, 104), rgb(120, 190, 200)):limb(0, 0.08, 0, 0.05, 0.03, 0.32, 0, 0.02, rgb(120, 170, 210), 5):prism(3, 0.03, 0, 0.30, 0.02, 0.40, 0.10, rgb(90, 140, 190)) end
  function A.sitzer(t) return { draw = function(p, now) K.sitter(p, t.fur, t.face or "open", 0, 0, 0, 1, now, t.ph or 0, t.look or 0) if t.hut then p(t.hut, 0, .39, .03, (t.look or 0) * .8) end end } end
  function A.koch() return { draw = function(p, now) p("tb_white") p("open_white", 0, .53, .01) p("kochmuetze", 0, .53, .01) p("tail_white", 0, .22, -.1) p("arm_white", .15, .47, 0, 0, -.8, -.3) p("arm_white", -.15, .47, 0, 0, -.8, .3) p("fischkessel", 0, .30, .30) end } end
  function A.ruestung() return { draw = function(p) p("tb_ruestung") p("ritterkopf", 0, .49, .01, 0, 0, 0, .86) p("arm_ruestung", .15, .47, 0, 0, 0, .3) p("arm_ruestung", -.15, .47, 0, 0, 0, -.3) end } end
  local st = { a = rgb(176, 184, 198), b = rgb(140, 148, 164), belly = rgb(196, 204, 216), eye = DARK }
  M.tb_ruestung = function(n) return K.body(n, st) end M.arm_ruestung = function(n) return K.arm(n, st) end
    function A.staunt(fur) return { draw = function(p, now) K.stander(fur, "tb_" .. fur, "open_" .. fur, true)(p, now, 0, 0, false) end } end
  function A.nass(fur) return { draw = function(p, now) K.sitter(p, fur, "grim", 0, 0, 0, 1, now, 0, 0) p("handtuch", 0, .39, .03, 0, 0, 0, 1)
    for i = 0, 5 do local a = i * pi / 3 p("tropfen", cos(a) * .32, .25 + (i % 3) * .2, sin(a) * .3) end end } end
  -- ===== Leben an der Strecke =====
  local SEG = { ["0"] = "abcdef", ["1"] = "bc", ["3"] = "abgcd", ["9"] = "abcdfg" }
  local POS = { a = { 0, 1, 1, 1 }, b = { 1, .5, 1, 1 }, c = { 1, 0, 1, .5 }, d = { 0, 0, 1, 0 }, e = { 0, 0, 0, .5 }, f = { 0, .5, 0, 1 }, g = { 0, .5, 1, .5 } }
  for _, t in ipairs({ "10", "9", "3" }) do M["tafel" .. t] = function(new)                  -- Wertungstafel, von vorn lesbar
    local m = new():box(-.2, 0, -.012, .2, .32, .012, WHITE):box(-.02, -.2, -.012, .02, 0, .012, rgb(150, 104, 64))
    local w, h = .10, .20 local x = -(#t * .16 - .06) / 2
    for i = 1, #t do local o = x + (#t - i) * .16                                            -- Blick von vorn: x laeuft nach links
      for c in SEG[t:sub(i, i)]:gmatch(".") do local q = POS[c] m:box(o + (1 - q[3]) * w - .016, .06 + q[2] * h - .016, .013, o + (1 - q[1]) * w + .016, .06 + q[4] * h + .016, .02, C.red) end end
    return m end end
  function A.jury(t) return { draw = function(p, now) K.sitter(p, t.fur, t.face or "open", 0, 0, 0, 1, now, 0, 0) p("arm_" .. t.fur, .13, .30, .04, 0, 0, 2.7) p("tafel" .. t.n, .24, .74, .06) end } end
  M.angel = function(new) return new():limb(0, 0, 0, .016, 0, .62, .62, .008, rgb(170, 116, 62), 4):limb(0, .62, .62, .005, 0, -.22, .66, .005, WHITE, 3):ball(0, -.28, .66, .05, 6, 4, rgb(120, 180, 226), 1.5):prism(3, 0, .66, -.42, .055, -.34, 0, rgb(90, 140, 200)) end
  function A.angler(fur) return { draw = function(p, now) K.sitter(p, fur, "happy", 0, 0, 0, 1, now, 0, 0) p("arm_" .. fur, .13, .30, .04, 0, -1.2, 0) p("angel", .14, .24, .22) end } end
  M.laub = function(new) local m = new() local c = { rgb(214, 128, 52), rgb(186, 88, 40), rgb(232, 172, 64) }
    m:ball(0, 0, 0, .52, 11, 5, function(k, i) return c[(k * 2 + i) % 3 + 1] end, .62)
    for i = 0, 9 do local a = i * 2.4 m:prism(4, cos(a) * (.5 + i % 3 * .1), sin(a) * (.5 + i % 3 * .1), .0, .07, .03, .05, c[i % 3 + 1]) end return m end
  function A.laub(fur) return { draw = function(p, now) p("laub") p("open_" .. fur, 0, .26, .22, 0, -.1) p("tail_" .. fur, 0, .2, -.42, .5) end } end
  M.stand = function(new)
    local m, w = new(), rgb(166, 114, 68) m:box(-.6, 0, -.2, .6, .4, .2, w):box(-.66, .4, -.24, .66, .45, .26, rgb(206, 158, 100))
    for _, s in ipairs({ -1, 1 }) do m:box(s * .6 - .025, .4, -.2, s * .6 + .025, 1.08, -.15, w):box(s * .6 - .025, .4, .18, s * .6 + .025, .96, .23, w) end
    for i = 0, 5 do local x = -.69 + i * .23 K.sheet(m, i % 2 == 0 and C.red or WHITE, nil, { x, 1.10, -.26 }, { x + .23, 1.10, -.26 }, { x + .23, .93, .34 }, { x, .93, .34 }) end
    for i = 0, 3 do local x = -.42 + i * .28 m:ball(x, .50, .06, .075, 6, 4, i % 2 == 0 and rgb(120, 180, 226) or rgb(250, 160, 120), .6, 1.7):prism(3, x, -.10, .47, .06, .55, .02, rgb(90, 140, 200)) end
    return m end
  function A.stand(fur) return { draw = function(p, now) K.stander(fur, "tb_" .. fur, "happy_" .. fur, true)(function(n, x, y, z, ...) p(n, x or 0, (y or 0) + .12, (z or 0) - .34, ...) end, now, 0, 0, false) p("stand") end } end
  M.waesche = function(new)
    local m, w = new(), rgb(142, 94, 54) for _, s in ipairs({ -1, 1 }) do m:limb(s, 0, 0, .035, s, 1, 0, .03, w, 5) end
    m:limb(-1, .95, 0, .01, 1, .95, 0, .01, WHITE, 3)
    local function lap(x0, x1, y, c) m:box(x0, y, -.012, x1, .95, .012, c) end
    for i = 0, 4 do lap(-.86 + i * .1, -.76 + i * .1, .74, i % 2 == 0 and C.red or WHITE) end lap(-.86, -.64, .5, C.red) lap(-.58, -.36, .5, WHITE)   -- Ritterunterhose
    for i = 0, 2 do local x = -.2 + i * .2 local c = i % 2 == 0 and rgb(90, 160, 226) or rgb(250, 200, 70) lap(x, x + .1, .66, c) m:box(x, .60, -.012, x + .17, .69, .012, c) end        -- drei Socken
    lap(.48, .84, .52, rgb(120, 190, 120)) return m end
  function A.waesche() return { draw = function(p) p("waesche") end } end
  M.spiess = function(new) return new():limb(0, 0, 0, .02, 0, 1.15, 0, .02, rgb(150, 104, 64), 5):prism(4, 0, 0, 1.12, .05, 1.34, 0, rgb(196, 204, 216)) end
  function A.wache(z) return { draw = function(p, now) p("tb_ruestung") p("ritterkopf", 0, .49, .01, 0, z and .35 or 0, 0, .86) p("arm_ruestung", .15, .47, 0, 0, 0, .6) p("arm_ruestung", -.15, .47, 0, 0, 0, -.3) p("spiess", .3, 0, .05) end } end
  M.rucksack = function(new) return new():box(-.13, .0, -.12, .13, .28, .02, rgb(210, 110, 60)):limb(-.16, .32, -.05, .05, .16, .32, -.05, .05, rgb(90, 150, 200), 6) end
  function A.wanderer(fur) return { draw = function(p, now) K.stander(fur, "tb_" .. fur, "open_" .. fur, false)(p, now, 0, 0, false) p("rucksack", 0, .20, -.14) p("foersterhut", 0, .53, .01) end } end

  -- ===== Belagerung =====
  local HOLZ, HOLZ2 = rgb(158, 108, 64), rgb(120, 80, 48)
  M.katapult = function(new)
    local m = new()
    for _, s in ipairs({ -1, 1 }) do
      m:box(s * .42 - .06, .16, -.75, s * .42 + .06, .30, .75, HOLZ)
      m:limb(s * .42, .28, -.30, .055, s * .42, 1.0, .12, .05, HOLZ, 5):limb(s * .42, .28, .55, .055, s * .42, 1.0, .12, .05, HOLZ2, 5)
      for _, z in ipairs({ -.5, .5 }) do m:hoop(s * .54, .20, z, .20, .05, "x", 9, HOLZ2) m:limb(s * .50, .20, z, .19, s * .58, .20, z, .19, HOLZ, 9, HOLZ, HOLZ) end
    end
    m:box(-.42, .16, -.72, .42, .28, -.60, HOLZ2):box(-.42, .16, .60, .42, .28, .72, HOLZ2)
    return m:limb(-.5, .98, .12, .06, .5, .98, .12, .06, HOLZ2, 6)
  end
  M.wurfarm = function(new)                       -- Drehpunkt im Ursprung, Loeffel nach hinten
    return new():limb(0, 0, .35, .06, 0, 0, -1.05, .05, HOLZ, 5):prism(8, 0, -1.15, -.02, .16, .12, .22, HOLZ2, HOLZ):box(-.14, -.22, .30, .14, .06, .56, rgb(120, 116, 124))
  end
  M.kohl = function(new)
    local g1, g2 = rgb(120, 184, 84), rgb(158, 208, 110)
    local m = new():ball(0, .16, 0, .17, 8, 5, function(k, i) return (i + k) % 2 == 0 and g1 or g2 end)
    for i = 0, 4 do local a = i * 2 * pi / 5 m:prism(4, cos(a) * .15, sin(a) * .15, .02, .10, .16, .03, g1) end
    return m
  end
  --- Katapult im Takt der Belagerung: f.wurf() = Sekunden seit dem letzten Wurf
  function A.katapult(fur) return { near = 190, draw = function(p, now, ph, look, wild, f)
    local t = f and f.wurf and f.wurf() or 9
    local th = t < .16 and -1.9 * t / .16 or t < 1.8 and -1.9 * (1 - (t - .16) / 1.64) or 0        -- schnellt hoch, wird zurueckgekurbelt
    p("katapult") p("wurfarm", 0, .98, .12, 0, th + .55)
    if t > 1.9 then p("kohl", 0, .98 - .75, -.86) end
    local function crew(x, face) return function(n, ox, oy, oz, ...) p(n, (ox or 0) + x, oy or 0, (oz or 0) - .5, ...) end, face end
    K.stander(fur, "tb_" .. fur, (t < 1.5 and "happy_" or "grim_") .. fur, t < 1.5)((crew(-.95)), now, ph, 0, false)
  end } end
  M.leiter = function(new)
    local m = new()
    for _, s in ipairs({ -1, 1 }) do m:limb(s * .28, 0, 0, .04, s * .28, 6, 0, .04, HOLZ, 4) end
    for i = 0, 14 do m:box(-.28, .2 + i * .4, -.03, .28, .26 + i * .4, .03, HOLZ2) end
    return m
  end
  --- Sturmleiter: Zwei Katzen klettern, oben gibt es einen Eimer Wasser, dann geht es rueckwaerts hinunter
  function A.leiter() return { near = 150, draw = function(p, now)
    p("leiter")
    for i, fur in ipairs({ "ginger", "grey" }) do
      local t = (now * .16 + i * .5) % 1
      local h = t < .8 and t / .8 * 5 or 5 * (1 - ((t - .8) / .2) ^ 2)
      local w = t < .8 and sin(now * 9 + i) * .12 or 0
      p("tb_" .. fur, w * .3, h, .22, pi, .1) p((t < .8 and "grim_" or "open_") .. fur, w * .3, h + .53, .23, t < .8 and pi or .3)
      p("tail_" .. fur, w * .3, h + .2, .34, pi + sin(now * 5) * .4)
      p("arm_" .. fur, .15, h + .47, .2, 0, 0, 2.6 + w) p("arm_" .. fur, -.15, h + .47, .2, 0, 0, -2.6 + w)
      if t > .76 and t < .95 then for k = 0, 5 do p("tropfen", cos(k) * .3, h + .8 + k * .12, .2 + sin(k) * .3, 0, 0, 0, 1.6) end end
    end
  end } end

  -- ===== Publikum und Hofleute =====
  M.ritterhut = function(new) return new():prism(8, 0, 0, .28, .17, .34, .15, rgb(176, 184, 198)):prism(4, 0, 0, .34, .06, .52, 0, C.red) end
  M.wimpel = function(new)
    local m = new():limb(0, 0, 0, .012, 0, .75, 0, .012, HOLZ, 4)
    K.sheet(m, C.red, C.gold, { 0, .75, 0 }, { 0, .50, 0 }, { .34, .62, 0 })
    return m
  end
  function A.fan(fur, hut) return { near = 110, draw = function(p, now, ph, look, wild)
    local hop = wild and max(0, sin(now * 8 + ph)) * .22 or max(0, sin(now * 5 + ph * 3)) * .06
    local function q(n, x, y, z, ...) p(n, x or 0, (y or 0) + hop, z or 0, ...) end
    K.stander(fur, "tb_" .. fur, "happy_" .. fur, true)(q, now, ph, look, wild)
    if hut then q(hut, 0, .53, .01, look) end
    q("wimpel", .32, .72, 0, sin(now * 3 + ph) * .3, 0, -.25 + sin(now * 5 + ph) * .3)
  end } end
  function A.schlaf(fur) return { draw = function(p, now)              -- zusammengerollt, atmet
    local k = 1 + sin(now * 1.6) * .03
    p("sit_" .. fur, 0, .02, 0, 0, 1.2, 0, k) p("happy_" .. fur, 0, .10, .34, .5, .25) p("tail_" .. fur, .1, .06, -.1, 1.6)
  end } end
  function A.raubritter() return { draw = function(p, now)             -- orange Katze an der Schranke, haelt die Pfote auf
    p("tb_ruestung") p("grim_ginger", 0, .53, .01, sin(now * 1.3) * .3) p("ritterhut", 0, .53, .01, sin(now * 1.3) * .3) p("tail_ginger", 0, .22, -.10, sin(now * 4) * .7)
    p("arm_ruestung", .15, .47, 0, 0, -1.4 + sin(now * 3) * .15, .2) p("arm_ruestung", -.15, .47, 0, 0, 0, -.8)
  end } end

  -- Am Hasenbruennele: Katzen mit Hasenohren und echte Hasen, auf dem Bach eine Katze im Schwimmring
  M.hasenohren = function(new)
    local m, pink = new():hoop(0, .30, 0, .15, .018, "z", 10, rgb(244, 150, 180)), rgb(250, 170, 196)
    for _, s in ipairs({ -1, 1 }) do m:limb(s * .07, .42, 0, .035, s * .11, .60, 0, .058, WHITE, 6):limb(s * .11, .60, 0, .058, s * (s > 0 and .24 or .13), s > 0 and .66 or .82, .02, .02, WHITE, 6):limb(s * .075, .45, .03, .015, s * .11, .60, .045, .028, pink, 4) end
    return m
  end
  M.hase = function(new)
    local f, pink = rgb(238, 232, 222), rgb(250, 160, 184)
    local m = new():ball(0, .30, -.08, .30, 9, 6, f, .95, 1.2):ball(0, .66, .20, .21, 9, 6, f):ball(0, .34, -.46, .12, 6, 4, WHITE):ball(0, .63, .41, .035, 5, 3, pink)
    for _, s in ipairs({ -1, 1 }) do
      m:limb(s * .08, .80, .16, .05, s * .13, 1.24, .06, .035, f, 5):ball(s * .10, .71, .36, .034, 5, 3, DARK):limb(s * .14, .06, .20, .06, s * .14, .05, -.06, .07, f, 5)
    end
    return m
  end
  M.schwimmring = function(new) return new():hoop(0, .16, 0, .34, .12, "y", 14, K.stripes(rgb(250, 206, 60), WHITE)):ball(0, .52, .42, .15, 8, 5, rgb(250, 206, 60)):limb(0, .20, .40, .08, 0, .46, .42, .08, rgb(250, 206, 60), 6):limb(0, .50, .54, .06, 0, .49, .66, .02, rgb(250, 140, 40), 4) end
  function A.hasenkatze(fur, ph) return { draw = function(p, now) K.sitter(p, fur, "happy", 0, 0, 0, 1, now, ph, 0) p("hasenohren", 0, .39, .03) end } end
  function A.hase() return { draw = function(p, now, ph) local t = (now * 1.1 + ph) % 3 p("hase", 0, t < .5 and sin(t * 2 * pi) * .35 or 0, 0, 0, t < .5 and (.25 - t) * .8 or 0) end } end
  function A.badekatze(fur) return { draw = function(p, now) K.sitter(p, fur, "happy", 0, .02, -.02, 1, now, 0, 0) p("schwimmring") end } end

  for name, art in pairs({
    hasenkatzeA = A.hasenkatze("white", 0), hasenkatzeB = A.hasenkatze("ginger", 2), hasenkatzeC = A.hasenkatze("grey", 4), hase = A.hase(), badekatze = A.badekatze("ginger"),
    bikerA = A.biker({ fur = "ginger", bike = "bike_red", helm = "helm_blue", arms = "hoch" }), bikerB = A.biker({ fur = "tabby", bike = "bike_blue", helm = "helm_red", arms = "superkatze" }),
    bikerC = A.biker({ fur = "white", bike = "bike_pink", helm = "helm_pink" }), foerster = A.foerster(), huhnA = A.huhn(true), huhnB = A.huhn(false), heuritter = A.ritter(),
    koenig = A.sitzer({ fur = "white", hut = "krone" }), gastA = A.sitzer({ fur = "ginger", face = "happy" }), gastB = A.sitzer({ fur = "grey", hut = "ritterhut" }), gastC = A.sitzer({ fur = "tabby", face = "happy" }), gastD = A.sitzer({ fur = "white", hut = "ritterhut", ph = 2 }),
    koch = A.koch(), ruestung = A.ruestung(), staunt = A.staunt("tabby"), nass = A.nass("grey"), laubkatze = A.laub("ginger"), angler = A.angler("tabby"),
    jury10 = A.jury({ fur = "white", n = "10", face = "happy" }), jury9 = A.jury({ fur = "tabby", n = "9" }), jury3 = A.jury({ fur = "ginger", n = "3", face = "grim" }),
    fischstand = A.stand("tabby"), waesche = A.waesche(), wache = A.wache(), wacheMuede = A.wache(true), wandererA = A.wanderer("grey"), wandererB = A.wanderer("tabby"),
    fanA = A.fan("ginger", "ritterhut"), fanB = A.fan("grey"), fanC = A.fan("white", "krone"), fanD = A.fan("tabby", "ritterhut"), schlaf = A.schlaf("grey"), schatzkatze = A.schlaf("ginger"),
    raubritter = A.raubritter(), katapult = A.katapult("ginger"), sturmleiter = A.leiter(),
  }) do F.add("burg_" .. name, art) end
end
