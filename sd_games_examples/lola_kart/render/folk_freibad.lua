-- Lola-Kart 3D · Bewohner der Strecke 15 (Freibad Wasserscheu): Bademeister Kralle, Kaetzchen mit Schwimmfluegeln, Reifenkatzen
--
-- Baukasten und Regeln: render/folk.lua und render/folk_cats.lua. Aufgestellt werden sie in tracks/track15_leben.lua.
-- Es gibt dazu keine gemalten Bilder, auf dem Tab5 bleiben sie weg.
return function(G)
  local A = {}
  local F, K, C, rgb = G.FOLK, G.FOLK.K, G.C, gfx.rgb
  local M, FUR, sin, cos, pi, abs, max = F.mesh, G.FOLK.K.FUR, math.sin, math.cos, math.pi, math.abs, math.max
  local WHITE, DARK, ORANGE, STEEL = rgb(255, 255, 255), rgb(40, 34, 44), rgb(255, 140, 50), rgb(196, 212, 224)

  M.bad_bauch = function(new)                                   -- Kralle: weisses Hemd, rote Hose
    local m = new():ball(0, .345, 0, .20, 12, 8, function(k, i) return k >= 6 and C.red or k == 5 and DARK or WHITE end, 1.15, .92)
    for _, s in ipairs({ -1, 1 }) do m:limb(s * .09, .20, 0, .07, s * .105, .05, .01, .054, FUR.grey.a, 6):ball(s * .11, .045, .05, .065, 6, 3, FUR.grey.belly, .72, 1.35) end
    return m:box(-.03, .30, .18, .03, .36, .20, C.red):box(-.05, .32, .18, .05, .34, .20, C.red)
  end
  local function torus(m, R, r, n, col) for i = 0, n - 1 do local a, b = i * 2 * pi / n, (i + 1) * 2 * pi / n m:limb(cos(a) * R, 0, sin(a) * R, r, cos(b) * R, 0, sin(b) * R, r, col(i), 6) end return m end
  M.bad_kappe = function(new)                                   -- flache rote Schirmmuetze mit weissem Kreuz und Dienstschnurrbart
    local m = new():ball(0, .268, -.01, .168, 12, 5, C.red, .62):prism(12, 0, -.01, .262, .172, .290, .172, WHITE):box(-.105, .262, .12, .105, .276, .285, rgb(150, 24, 30))
    m:box(-.014, .300, .135, .014, .366, .158, WHITE):box(-.036, .322, .135, .036, .345, .158, WHITE)
    for _, s in ipairs({ -1, 1 }) do m:limb(s * .012, .108, .205, .020, s * .088, .100, .188, .017, DARK, 5):limb(s * .088, .100, .188, .017, s * .125, .132, .165, .007, DARK, 5) end
    return m end
  M.bad_pfeife = function(new) return new():ball(0, .05, .225, .032, 7, 4, C.gold):box(-.016, .045, .18, .016, .068, .23, C.gold):limb(0, .05, .2, .008, .08, -.06, .17, .008, DARK, 3) end
  M.bad_arm = function(new) return K.arm(new, FUR.grey, WHITE) end
  M.bad_rettung = function(new) return torus(new(), .165, .048, 12, function(i) return i // 2 % 3 == 0 and C.red or WHITE end) end
  local function kralle(p, now, look, nod)                     -- alles, woran man den Bademeister erkennt
    p("bad_bauch") p("grim_grey", 0, .54, .01, look, nod) p("bad_kappe", 0, .54, .01, look, nod) p("bad_pfeife", 0, .54, .01, look, nod) p("tail_grey", 0, .22, -.12, sin(now * 3) * .6)
  end
  function A.kralle() return { draw = function(p, now)
    local blow = (now % 5) < .9 and 1 or 0
    kralle(p, now, sin(now * .9) * .7, -.08 * blow)
    p("bad_arm", -.17, .48, 0, 0, 0, -.55) p("bad_rettung", -.285, .285, .02, .25, 0, 1.35) p("bad_arm", .17, .48, 0, 0, -1.5 - .2 * sin(now * 6) * blow, .2)
  end } end
  M.bad_propf = function(new)                                   -- Badewannenstoepsel an der Kette, haengt von der Pfote herab
    local m = new():prism(14, 0, 0, -.40, .150, -.28, .185, DARK, rgb(96, 88, 104)):prism(14, 0, 0, -.28, .060, -.25, .050, STEEL, STEEL):hoop(0, -.21, 0, .045, .014, "z", 8, STEEL)
    for k = 0, 3 do m:hoop(0, -.03 - k * .045, 0, .030, .010, k % 2 == 0 and "x" or "z", 6, STEEL) end
    return m end
  M.bad_tropfen = function(new) return new():ball(0, 0, 0, .022, 5, 3, rgb(120, 210, 250), 1.5) end
  function A.stoepsel() return { draw = function(p, now)        -- haelt den triefenden Stoepsel am ausgestreckten Arm hoch, die andere Pfote in der Huefte
    kralle(p, now, sin(now) * .35 - .2, 0)
    local sw = sin(now * 2.2) * .14
    p("bad_arm", -.17, .48, 0, 0, 0, -.62) p("bad_arm", .17, .48, 0, 0, 0, 2.15 + .05 * sin(now * 2.2)) p("bad_propf", .37, .61, .02, now * .3, 0, sw)
    for k = 0, 2 do local u = (now * 1.3 + k / 3) % 1 p("bad_tropfen", .37 + sw * .4 + (k - 1) * .09, .2 * (1 - u * u), .02) end
  end } end

  local function ring(a, b, R) return function(new) return torus(new(), R or .27, .095, 12, function(i) return i // 2 % 2 == 0 and a or b end) end end
  M.bad_ringA, M.bad_ringB, M.bad_ringC = ring(rgb(226, 52, 52), WHITE), ring(rgb(70, 206, 208), rgb(255, 238, 120)), ring(rgb(255, 150, 200), WHITE, .25)
  M.bad_entenhals = function(new) return new():limb(0, .05, .26, .07, 0, .28, .34, .06, rgb(255, 214, 70), 7):ball(0, .36, .36, .10, 8, 6, rgb(255, 214, 70)):ball(0, .34, .47, .05, 6, 3, ORANGE, .5):ball(.05, .39, .43, .018, 4, 3, DARK):ball(-.05, .39, .43, .018, 4, 3, DARK) end
  function A.reif(fur, n, face, duck) return { draw = function(p, now, ph)      -- sitzt im Schwimmreif, die Pfoten haengen heraus
    p("sit_" .. fur, 0, -.08, 0) p((face or "happy") .. "_" .. fur, 0, .31, .03, sin(now * .8 + ph) * .5, 0, sin(now * 1.7 + ph) * .07) p(n, 0, .06, 0) if duck then p("bad_entenhals") end
    p("arm_" .. fur, .14, .27, .05, 0, 0, 1.3 + .12 * sin(now * 3)) p("arm_" .. fur, -.14, .27, .05, 0, 0, -1.3 - .12 * sin(now * 3))
  end } end
  M.bad_fluegel = function(new) return new():limb(0, -.13, .01, .085, 0, -.03, 0, .08, ORANGE, 8) end
  function A.kid(fur) return { draw = function(p, now, ph)        -- Kaetzchen mit Schwimmfluegeln, planscht
    p("sit_" .. fur, 0, 0, 0, 0, 0, 0, .95) p("happy_" .. fur, 0, .36, .03, sin(now + ph) * .5, 0, sin(now * 3 + ph) * .1, 1.15) p("tail_" .. fur, 0, .05, -.15, sin(now * 4) * .6, 0, 0, .8)
    for _, s in ipairs({ -1, 1 }) do local a = s * (1.5 + .8 * sin(now * 9 + ph)) p("arm_" .. fur, s * .15, .31, .03, 0, 0, a) p("bad_fluegel", s * .15, .31, .03, 0, 0, a, 1.25) end
  end } end
  M.bad_brille = function(new) local m = new():box(-.15, .15, .15, .15, .25, .20, rgb(60, 190, 230), rgb(190, 236, 255)):box(-.19, .18, -.02, .19, .22, .17, DARK) return m:limb(.17, .08, .17, .022, .20, .30, .08, .022, ORANGE, 5):limb(.20, .30, .08, .022, .20, .50, .04, .022, ORANGE, 5) end
  function A.schnorchel(fur) return { draw = function(p, now, ph) p("open_" .. fur, 0, .02, 0, sin(now * .7 + ph), .1) p("bad_brille", 0, .02, 0, sin(now * .7 + ph), .1) p("arm_" .. fur, .2, .06, .05, 0, 0, 1.4 + .3 * sin(now * 4)) p("arm_" .. fur, -.2, .06, .05, 0, 0, -1.4 - .3 * sin(now * 4)) end } end
  M.bad_sitzbrett = function(new) return new():box(-.3, -1.42, -.12, .3, -1.37, .12, C.red):limb(-.28, 0, 0, .012, -.28, -1.4, 0, .012, STEEL, 4):limb(.28, 0, 0, .012, .28, -1.4, 0, .012, STEEL, 4) end
  function A.schaukel() return { draw = function(p, now)
    local a = sin(now * 2.1) * .7
    p("bad_sitzbrett", 0, 0, 0, 0, a)
    local y, z = -cos(a) * 1.37, -sin(a) * 1.37
    p("sit_ginger", 0, y, z, 0, a, 0, .8) p("happy_ginger", 0, y + cos(a) * .32, z + sin(a) * .32, 0, a, 0, .9)
  end } end
  function A.angst() return { draw = function(p, now) local w = sin(now * 34) * .012 p("sit_black", w, 0, 0) p("open_black", w, .39, .03, sin(now * 1.4) * .6, .2) p("arm_black", .1, .32, .1, 0, -1.3) p("arm_black", -.1, .32, .1, 0, -1.3) p("tail_black", 0, .05, -.15, 0, .9, 0, 1.2) end } end
  M.tafel2 = function(new) local m, w = new():box(-.2, 0, -.012, .2, .32, .012, WHITE):box(-.02, -.2, -.012, .02, 0, .012, rgb(150, 104, 64)), .018
    for _, q in ipairs({ { -.06, .26, .06, .26 }, { -.06, .26, -.06, .16 }, { -.06, .16, .06, .16 }, { .06, .16, .06, .06 }, { -.06, .06, .06, .06 } }) do m:box(math.min(q[1], q[3]) - w, math.min(q[2], q[4]) - w, .013, math.max(q[1], q[3]) + w, math.max(q[2], q[4]) + w, .02, C.red) end return m end
  function A.jury2() return { draw = function(p, now) K.sitter(p, "ginger", "grim", 0, 0, 0, 1, now, 0, 0) p("arm_ginger", .13, .30, .04, 0, 0, 2.7) p("tafel2", .24, .74, .06) end } end


  -- ===== Katzen, die Katzensachen machen =====

  --- Teile um einen eigenen Punkt drehen und verschieben
  local function shift(p, x0, y0, z0, yaw)
    local s, c = sin(yaw or 0), cos(yaw or 0)
    return function(n, x, y, z, a, b, r, k) x, z = x or 0, z or 0 p(n, x0 + x * c + z * s, y0 + (y or 0), z0 - x * s + z * c, (yaw or 0) + (a or 0), b, r, k) end
  end
  for _, fur in ipairs({ "ginger", "grey", "black", "white" }) do local f = FUR[fur]
    M["bad_lauf_" .. fur] = function(new) return new():ball(0, .27, 0, .145, 10, 6, function(k, i) return k >= 5 and f.belly or i % 3 == 0 and f.b or f.a end, .95, 1.75) end
  end
  --- Katze auf allen vieren; t = Schrittphase, amp = Ausschlag der Beine
  local function four(p, fur, face, t, amp, look, tail)
    local b = abs(sin(t)) * .05 * amp
    p("bad_lauf_" .. fur, 0, b, 0, 0, sin(t) * .10 * amp) p(face .. "_" .. fur, 0, .31 + b, .22, look or 0, 0, 0, .95) p("tail_" .. fur, 0, .32 + b, -.22, 0, tail or 0, 0, .9)
    for k, q in ipairs({ { .08, .15 }, { -.08, .15 }, { .08, -.15 }, { -.08, -.15 } }) do p("arm_" .. fur, q[1], .25 + b, q[2], 0, sin(t + (k > 2 and pi * .8 or 0) + k * .35) * .95 * amp) end
  end
  local WOOD, WOOD2, GLASS, CARTON, CARTON2 = rgb(178, 122, 70), rgb(206, 152, 94), rgb(150, 220, 240), rgb(204, 156, 98), rgb(174, 126, 74)

  M.bad_tisch = function(new) local m = new():prism(12, 0, 0, .30, .36, .335, .36, WHITE, rgb(250, 250, 250)):limb(0, 0, 0, .04, 0, .30, 0, .04, WHITE, 6) return m:prism(10, 0, 0, 0, .18, .03, .16, rgb(200, 210, 220), rgb(220, 226, 234)) end
  M.bad_glas = function(new) return new():prism(8, 0, 0, 0, .040, .125, .055, ORANGE, rgb(255, 196, 90)):limb(.01, .08, 0, .008, .05, .21, 0, .008, C.red, 4):ball(-.045, .13, 0, .03, 6, 3, rgb(255, 226, 90), .9, .4) end
  M.bad_scherben = function(new) local m = K.flat(new(), 0, .012, 0, .17, .12, 9, rgb(255, 176, 70)) for k = 0, 5 do m:prism(3, .13 * cos(k * 1.1), .09 * sin(k * 1.1), .01, .030, .06, .004, GLASS) end return m end
  function A.glas() return { draw = function(p, now, ph)        -- schiebt das Glas vom Tisch, schaut dabei weg, und gleich steht das naechste da
    local u = (now + ph) % 7
    local push = u < 1.2 and 0 or u < 3.2 and (u - 1.2) / 2 + sin(u * 14) * .012 or 1
    p("bad_tisch", 0, 0, .34)
    K.sitter(p, "black", u > 3.3 and u < 5.4 and "happy" or "open", 0, .0, -.18, 1, now, ph, u < 1.2 and .2 or u < 3.2 and -.9 * (sin(u * 3) > 0 and 1 or .2) or u < 5.4 and .9 or 0)
    p("arm_black", .13, .33, -.05, 0, u < 3.4 and -1.45 or -.4, u < 3.4 and -.35 + push * .75 or 0)
    if u < 3.2 then p("bad_glas", -.02 + push * .36, .335, .32, 0)
    elseif u < 3.65 then local v = (u - 3.2) / .45 p("bad_glas", .34 + v * .14, .335 * (1 - v * v), .32, 0, 0, -v * 2.4)
    elseif u < 6.4 then p("bad_scherben", .50, 0, .32) end
  end } end

  M.bad_karton = function(new)
    local m = new():box(-.24, 0, -.19, .24, .02, .19, CARTON2)
    m:box(-.24, 0, .17, .24, .30, .19, CARTON):box(-.24, 0, -.19, .24, .30, -.17, CARTON):box(-.24, 0, -.19, -.22, .30, .19, CARTON2):box(.22, 0, -.19, .24, .30, .19, CARTON2)
    K.sheet(m, CARTON, CARTON2, { .24, .30, -.19 }, { .24, .30, .19 }, { .37, .23, .19 }, { .37, .23, -.19 }) K.sheet(m, CARTON, CARTON2, { -.24, .30, -.19 }, { -.24, .30, .19 }, { -.37, .25, .19 }, { -.37, .25, -.19 })
    return m:box(-.07, .08, .188, .07, .20, .194, rgb(120, 82, 46)) end
  function A.karton(fur) return { draw = function(p, now, ph)   -- wenn ich passe, sitze ich: lugt heraus, taucht ab, schiesst hoch
    local u = (now * .9 + ph) % 6
    local y = u < 2.6 and .0 or u < 3 and -.30 * (u - 2.6) / .4 or u < 4.2 and -.30 or u < 4.4 and -.30 + .46 * (u - 4.2) / .2 or max(0, .16 * (1 - (u - 4.4) * 2))
    p("bad_karton", 0, 0, 0, 0, 0, u > 3 and u < 4.2 and sin(now * 30) * .03 or 0)
    if y > -.28 then p((u > 4.2 and "happy_" or "open_") .. fur, 0, .24 + y, 0, sin(now * 1.3 + ph) * .7) p("arm_" .. fur, .13, .36 + y, .12, 0, -2.3, 0, .8) p("arm_" .. fur, -.13, .36 + y, .12, 0, -2.3, 0, .8) end
    p("tail_" .. fur, -.10, .24, -.17, .4 + sin(now * 4) * .3, 0, 0, .8)
  end } end

  function A.kreisel(fur) return { draw = function(p, now, ph)  -- jagt den eigenen Schwanz, dann ist ihr schwindlig
    local u = (now + ph) % 6.5
    if u < 3.6 then
      local a = u * 9
      four(shift(p, sin(a + pi / 2) * .16, 0, cos(a + pi / 2) * .16, a), fur, "open", now * 16, 1, 1.0, .4)
    else
      local w = (6.5 - u) / 2.9
      K.sitter(p, fur, "open", sin(now * 7) * .03 * w, 0, 0, 1, now * (1 + 3 * w), ph, sin(now * 6) * w)
    end
  end } end

  function A.saus(fur) return { draw = function(p, now, ph) four(p, fur, "open", now * 19, 1.15, sin(now * 2) * .2, .55) end } end      -- die fuenf Minuten: laeuft im Kreis (move in track15_leben.lua)
  M.bad_beute = function(new) local m = new():prism(4, 0, 0, 0, .07, .13, .10, C.red, rgb(255, 226, 120)) for k = 0, 6 do m:limb(-.06 + k * .02, .11, (k % 3 - 1) * .03, .012, -.08 + k * .027, .24 + k % 2 * .03, (k % 3 - 1) * .04, .012, rgb(255, 214, 84), 4) end return m end
  function A.dieb() return { draw = function(p, now, ph)        -- Pommesdieb: schleicht, schaut sich um, balanciert die Beute auf dem Ruecken
    local stop = (now + ph) % 4 > 2.9
    four(p, "ginger", "grim", now * 7, stop and 0 or .5, stop and sin(now * 9) * .9 or 0, -.2) p("bad_beute", 0, .40, -.03, 0, 0, sin(now * 5) * .05, 1.15)
  end } end

  M.bad_pfosten = function(new) local m = new():prism(10, 0, 0, 0, .24, .05, .24, rgb(120, 170, 214), rgb(150, 196, 234)) for k = 0, 6 do m:prism(9, 0, 0, .05 + k * .12, .085, .17 + k * .12, .085, k % 2 == 0 and rgb(224, 190, 132) or rgb(198, 160, 104)) end return m:prism(10, 0, 0, .89, .16, .95, .16, rgb(120, 170, 214), rgb(150, 196, 234)):ball(0, .98, 0, .05, 6, 4, C.red) end
  function A.kratz(fur) return { draw = function(p, now, ph)    -- wetzt die Krallen, mit Pausen fuer den zufriedenen Blick
    local on = (now * .7 + ph) % 5 < 3.6
    p("bad_pfosten", 0, 0, .34) p("tb_" .. fur, 0, 0, 0, 0, .10) p((on and "grim_" or "happy_") .. fur, 0, .52, .05, on and 0 or 1.1 + .1 * sin(now * 2), on and -.25 or 0) p("tail_" .. fur, 0, .22, -.10, sin(now * 5) * .7)
    for _, s in ipairs({ -1, 1 }) do p("arm_" .. fur, s * .13, .47, .05, 0, -2.15 + (on and .42 * sin(now * 13 + s) or 0), s * -.25) end
  end } end

  for k, c in ipairs({ rgb(255, 210, 60), rgb(240, 110, 190) }) do M["bad_falter" .. k] = function(new) local m = new():limb(0, 0, -.04, .010, 0, 0, .05, .010, DARK, 4) return K.sheet(m, c, c, { 0, 0, -.03 }, { 0, 0, .04 }, { .10, .04, .08 }, { .09, .04, -.07 }) end end
  function A.falter(fur) return { draw = function(p, now, ph)   -- springt nach dem Schmetterling und verfehlt ihn zuverlaessig
    local u = (now * 1.1 + ph) % 2.4
    local hop = u < .7 and sin(u / .7 * pi) * .28 or 0
    local a = now * 1.3 + ph
    local bx, by, bz = sin(a) * .30, .95 + .10 * sin(now * 3) + hop * .55, .26 + cos(a * 1.7) * .12
    p("tb_" .. fur, 0, hop, 0) p("open_" .. fur, 0, .53 + hop, .01, sin(a) * .6, -.35) p("tail_" .. fur, 0, .22 + hop, -.10, sin(now * 6) * .6)
    local c = hop > .02 and .35 * sin(now * 22) or .2
    p("arm_" .. fur, .15, .47 + hop, 0, 0, 0, 2.7 - c) p("arm_" .. fur, -.15, .47 + hop, 0, 0, 0, -2.7 + c)
    for s = 0, 1 do p("bad_falter" .. (#fur % 2 + 1), bx, by, bz, a + s * pi, 0, .2 + .9 * abs(sin(now * 15))) end
  end } end

  function A.zeh(fur) return { draw = function(p, now, ph)      -- prueft das Wasser mit einer Pfote: viel zu nass
    local u = (now * .8 + ph) % 5
    local dip = u < 1.6 and u / 1.6 or u < 2 and 1 or 0
    local shake = u >= 2 and u < 3.3
    K.sitter(p, fur, shake and "grim" or "open", 0, 0, -.1, 1, now, ph, shake and .7 or 0)
    p("arm_" .. fur, .10, .32, .08, 0, shake and -1.5 + .5 * sin(now * 34) or -.9 + dip * .35, .1)
    if shake then for k = 0, 2 do local v = ((u - 2) * 2.2 + k / 3) % 1 p("bad_tropfen", .1 + (k - 1) * .22 * v, .36 + .25 * v - .5 * v * v, .34 + .1 * v) end end
  end } end

  M.bad_platsch = function(new) local m, W = new(), rgb(214, 244, 255) for k = 0, 8 do local a = k * 2 * pi / 9 m:limb(cos(a) * .16, 0, sin(a) * .16, .05, cos(a) * .30, .42 + k % 2 * .14, sin(a) * .30, .012, k % 2 == 0 and W or rgb(150, 220, 246), 5) end return m end
  function A.bombe(fur) return { draw = function(p, now, ph)    -- Arschbombe vom Beckenrand, auftauchen, zurueckpaddeln, gleich nochmal
    local u = (now + ph) % 7.5
    local function tuck(y, z, a) local q = shift(p, 0, y, z) q("sit_" .. fur, 0, 0, 0, 0, a) q("happy_" .. fur, 0, .39 * cos(a), .39 * sin(a) + .03, 0, a) for _, s in ipairs({ -1, 1 }) do q("arm_" .. fur, s * .13, .31 * cos(a), .31 * sin(a), 0, a - 1.1, s * .2) end end
    if u < 1.5 then K.sitter(p, fur, "open", 0, .04 * abs(sin(now * 8)), 0, 1, now, ph, sin(now * 4) * .5)
    elseif u < 2.5 then local v = u - 1.5 tuck(.1 + 2.9 * v - 3.3 * v * v, 1.35 * v, -v * .5)
    else
      local v = u - 2.5
      if v < 1.1 then p("bad_platsch", 0, -.35 - .2 * v, 1.35, 0, 0, 0, 1.7 * sin(v / 1.1 * pi) + .05) end
      if v > .9 and v < 4.6 then local z = 1.35 - .30 * max(0, v - 1.6) p("happy_" .. fur, 0, -.34 + .03 * sin(now * 5), z, v > 1.6 and pi + .2 * sin(now * 2) or sin(now * 5) * .4) for _, s in ipairs({ -1, 1 }) do p("arm_" .. fur, s * .18, -.26, z, 0, 0, s * (1.7 + .5 * sin(now * 10 + s))) end end
    end
  end } end

  for k, q in ipairs({ { rgb(60, 150, 230), WHITE }, { rgb(255, 120, 170), rgb(255, 220, 80) }, { rgb(250, 200, 50), rgb(226, 52, 52) } }) do        -- Badekappe mit Blume
    M["bad_haube" .. k] = function(new) local m = new():ball(0, .222, -.012, .184, 12, 5, function(i) return i == 2 and q[2] or q[1] end, .72, .96)
      for i = 0, 4 do local a = i * 2 * pi / 5 m:ball(.10 + .034 * cos(a), .315 + .034 * sin(a), .10, .024, 5, 3, q[2], 1, .6) end return m:ball(.10, .315, .115, .018, 5, 3, ORANGE) end
  end
  local function gast(fur, cap, ring, face) local stand = K.stander(fur, "tb_" .. fur, face .. "_" .. fur, false)
    return { draw = function(p, now, ph, look, wild) stand(p, now, ph, look, wild) local beat = now * (wild and 9 or 5) + ph p("bad_haube" .. cap, 0, .53, .01, look, .05 * sin(beat * 2), .10 * sin(beat)) if ring then p(ring, 0, .27 + .03 * abs(sin(beat)), 0, now * .6, .05 * sin(beat), .06 * cos(beat), .82) end end, k = .95 } end

  for name, art in pairs({ gastA = gast("ginger", 1, "bad_ringB", "happy"), gastB = gast("grey", 2, nil, "open"), gastC = gast("white", 3, "bad_ringA", "happy"),
    glas = A.glas(), kartonA = A.karton("grey"), kartonB = A.karton("white"), kreisel = A.kreisel("ginger"), sausA = A.saus("black"), sausB = A.saus("ginger"), dieb = A.dieb(), kratzA = A.kratz("ginger"), kratzB = A.kratz("black"),
    falterA = A.falter("grey"), falterB = A.falter("ginger"), zehA = A.zeh("white"), zehB = A.zeh("black"), bombeA = A.bombe("ginger"), bombeB = A.bombe("grey") }) do
    local draw = art.draw
    art.draw = function(p, now, ph, look, wild, f)
      if f and f.x then return draw(p, now, ph, look, wild, f) end
      local seen = {}                                           -- Probelauf vor dem Rennen (render/folk.lua): alle Teile des ganzen Ablaufs bauen
      for t = 0, 8, .1 do draw(function(n) if not seen[n] then seen[n] = true p(n) end end, t, 0, 0, wild, {}) end
    end
    F.add("bad_" .. name, art)
  end
  for name, art in pairs({ kralle = A.kralle(), stoepsel = A.stoepsel(), reifA = A.reif("grey", "bad_ringA"), reifB = A.reif("white", "bad_ringB", "shades"), reifC = A.reif("ginger", "bad_ringC", "happy", true),
    kidA = A.kid("ginger"), kidB = A.kid("grey"), schnorchel = A.schnorchel("black"), schaukel = A.schaukel(), angst = A.angst(), jury2 = A.jury2() }) do F.add("bad_" .. name, art) end
end
