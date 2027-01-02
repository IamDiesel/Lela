-- Lola-Kart 3D · Bewohner der Strecke 16 (Miaukyo): Schirmkatzen, Fotokatze, Reporterkatze, Parkwaechter im Karton, Teekatze
--
-- Baukasten und Regeln: render/folk.lua und render/folk_cats.lua. Aufgestellt werden sie in tracks/track16_leben.lua.
-- Es gibt dazu keine gemalten Bilder, auf dem Tab5 bleiben sie weg.
return function(G)
  local A = {}
  local F, K, C, rgb = G.FOLK, G.FOLK.K, G.C, gfx.rgb
  local M, sin, cos, pi, abs, max = F.mesh, math.sin, math.cos, math.pi, math.abs, math.max
  local WHITE, DARK, STEEL = rgb(255, 255, 255), rgb(40, 34, 44), rgb(196, 204, 220)

  -- ===== Requisiten =====
  for name, q in pairs({ A = { rgb(214, 244, 255), rgb(150, 214, 246) }, B = { C.red, WHITE }, C = { rgb(255, 210, 70), DARK } }) do
    M["mia_schirm" .. name] = function(new)                     -- offener Schirm, der Griff liegt in der Pfote (Ursprung)
      local m, R = new():limb(0, -.10, 0, .012, 0, .50, 0, .012, DARK, 5), {}
      for i = 0, 8 do local a = i * 2 * pi / 8 R[i] = { sin(a) * .36, .34, cos(a) * .36 } end
      for i = 0, 7 do K.sheet(m, i % 2 == 0 and q[1] or q[2], q[2], { 0, .52, 0 }, R[i], R[i + 1]) end
      return m:ball(0, .53, 0, .018, 5, 3, WHITE)
    end
  end
  M.mia_kamera = function(new) return new():box(-.10, -.06, -.04, .10, .06, .04, DARK, rgb(80, 76, 92)):limb(0, 0, .04, .045, 0, 0, .12, .05, STEEL, 9):ball(0, 0, .125, .035, 7, 4, rgb(110, 170, 230), 1, .4):box(-.03, .06, -.02, .03, .09, .02, STEEL) end
  M.mia_blitz = function(new) local m = new() for k = 0, 5 do local a = k * pi / 3 m:limb(0, 0, 0, .03, cos(a) * .16, sin(a) * .16, 0, .004, WHITE, 4) end return m end
  M.mia_mikro = function(new) return new():limb(0, -.10, 0, .018, 0, .06, 0, .022, DARK, 6):ball(0, .09, 0, .045, 8, 5, rgb(120, 122, 140)):box(-.045, .00, -.045, .045, .05, .045, C.red) end
  M.mia_muetze = function(new) return new():ball(0, .27, -.01, .165, 12, 5, rgb(40, 76, 150), .62):prism(12, 0, -.01, .262, .170, .285, .170, C.gold):box(-.10, .262, .12, .10, .276, .27, DARK) end
  M.mia_karton = function(new)                                  -- das Waechterhaus: ein Karton mit Fenster, Dach und Schranke aus Pappe
    local c, d = rgb(206, 160, 104), rgb(178, 132, 82)
    local m = new():box(-.36, 0, -.30, .36, .26, .28, c, c):box(-.36, .26, -.30, -.28, .86, .28, d):box(.28, .26, -.30, .36, .86, .28, d):box(-.36, .26, -.30, .36, .86, -.26, d)
    K.sheet(m, c, d, { -.46, .84, .36 }, { .46, .84, .36 }, { .40, 1.02, -.02 }, { -.40, 1.02, -.02 }) K.sheet(m, d, d, { -.40, 1.02, -.02 }, { .40, 1.02, -.02 }, { .46, .84, -.38 }, { -.46, .84, -.38 })
    m:box(-.20, .08, .28, .20, .20, .29, rgb(60, 110, 200)):box(-.05, .10, .29, -.01, .18, .295, WHITE):box(-.01, .145, .29, .05, .18, .295, WHITE)     -- blaues P-Schild
    return m:box(-.38, .24, .26, .38, .29, .36, rgb(236, 226, 190)) end
  M.mia_kelle = function(new) return new():limb(0, -.06, 0, .014, 0, .16, 0, .014, WHITE, 5):limb(0, .24, -.012, .09, 0, .24, .012, .09, C.green, 12) end
  M.mia_schale = function(new) return new():prism(10, 0, 0, 0, .035, .07, .060, rgb(70, 130, 150), rgb(150, 200, 90)) end
  M.mia_dampf = function(new) return new():ball(0, 0, 0, .030, 6, 4, WHITE) end
  M.mia_kissen = function(new) return new():ball(0, .04, 0, .24, 12, 4, C.red, .22) end

  -- ===== Auftritte =====
  function A.schirm(fur, which) return { draw = function(p, now, ph, look, wild)        -- wippt im Takt, der Schirm dreht sich
    local beat = now * (wild and 8 or 3.4) + ph
    p("tb_" .. fur) p((wild and "happy_" or "open_") .. fur, 0, .53, .01, look, 0, .07 * sin(beat)) p("tail_" .. fur, 0, .22, -.10, sin(now * 2.3 + ph) * .5)
    p("arm_" .. fur, .15, .47, 0, 0, 0, 2.5) p("mia_schirm" .. which, .27, .66 + (wild and .05 * abs(sin(beat)) or 0), 0, now * .5 + ph, 0, -.12 + .05 * sin(beat))
    p("arm_" .. fur, -.15, .47, 0, 0, 0, wild and -2.3 + .4 * sin(beat * 1.5) or -.5)
  end } end
  function A.foto(fur) return { draw = function(p, now, ph)      -- knipst alles, auch den eigenen Daumen
    local u = (now + ph) % 3.1
    p("tb_" .. fur) p((u > 2.3 and "happy_" or "open_") .. fur, 0, .53, .01, sin(now * .6 + ph) * .3) p("tail_" .. fur, 0, .22, -.10, sin(now * 3 + ph) * .6)
    local y = u > 2.3 and .44 or .60
    p("arm_" .. fur, .14, .47, .03, 0, -1.75, -.25) p("arm_" .. fur, -.14, .47, .03, 0, -1.75, .25) p("mia_kamera", 0, y, .30)
    if u > 2 and u < 2.14 then p("mia_blitz", 0, y + .08, .36, 0, 0, now * 9, 1.5) end
  end } end
  function A.reporter() return { draw = function(p, now, ph)     -- "Wir stehen hier, und ER steht dort!"
    local u = (now + ph) % 6
    local back = u > 4
    p("tb_grey") p((back and "open_" or "happy_") .. "grey", 0, .53, .01, back and 2.4 or sin(now * 2) * .2, back and -.3 or .05 * sin(now * 7)) p("tail_grey", 0, .22, -.10, back and .2 or sin(now * 3) * .6, back and .9 or 0)
    p("arm_grey", .14, .46, .03, 0, -2.0, -.3) p("mia_mikro", .06, .58, .24, 0, .3) p("arm_grey", -.15, .47, 0, 0, 0, back and -2.6 or -1.0 - .3 * sin(now * 4))
  end } end
  function A.wart() return { draw = function(p, now, ph)         -- Parkwaechter im Karton: gruene Kelle, grosse Wuerde, kleines Nickerchen
    local u = (now + ph) % 8
    local nap = u > 6.4
    p("mia_karton") p((nap and "happy_" or "grim_") .. "white", 0, .30 - (nap and .05 or 0), .06, nap and 0 or sin(now * 1.1) * .6, nap and .35 or 0) p("mia_muetze", 0, .30 - (nap and .05 or 0), .06, nap and 0 or sin(now * 1.1) * .6, nap and .35 or 0)
    local a = nap and -.7 or -1.9 + .45 * sin(now * 6)
    p("arm_white", .20, .36, .22, 0, 0, nap and 1.2 or 2.1 + .4 * sin(now * 6)) if not nap then p("mia_kelle", .36 + .05 * sin(now * 6), .52, .22, 0, 0, -a * .2 - .4) end
  end } end
  function A.tee(fur) return { draw = function(p, now, ph)       -- schluerft, pustet, und verbrennt sich trotzdem die Zunge
    local u = (now * .8 + ph) % 6
    local sip = u > 2.4 and u < 3.6 and 1 or 0
    p("mia_kissen") K.sitter(p, fur, u > 3.6 and u < 4.6 and "open" or "happy", 0, .05, 0, 1, now, ph, u > 3.6 and u < 4.6 and .25 * sin(now * 22) or 0)
    p("arm_" .. fur, .12, .36, .06, 0, -1.2 - .5 * sip, -.25) p("arm_" .. fur, -.12, .36, .06, 0, -1.2 - .5 * sip, .25) p("mia_schale", 0, .33 + .13 * sip, .29 - .04 * sip, 0, -.5 * sip)
    for k = 0, 2 do local v = (now * .5 + k / 3) % 1 p("mia_dampf", .03 * sin(now * 2 + k * 2), .45 + .30 * v, .29, 0, 0, 0, .5 + v * .8 * (1 - v) * 2) end
  end } end

  for name, art in pairs({ schirmA = A.schirm("grey", "A"), schirmB = A.schirm("white", "B"), schirmC = A.schirm("black", "C"), foto = A.foto("black"), reporter = A.reporter(), wart = A.wart(), tee = A.tee("white") }) do
    local draw = art.draw
    art.draw = function(p, now, ph, look, wild, f)
      if f and f.x then return draw(p, now, ph, look, wild, f) end
      local seen = {}                                           -- Probelauf vor dem Rennen (render/folk.lua): alle Teile des ganzen Ablaufs bauen
      for t = 0, 10, .1 do draw(function(n) if not seen[n] then seen[n] = true p(n) end end, t, 0, 0, wild, {}) end
    end
    F.add("mia_" .. name, art)
  end
end
