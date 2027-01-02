-- Lola-Kart 3D · Bewohner der Strecke 14 (Schnurrtempel): Affen, Faultier, Papageien, Forscherkater, Tempelkatzen
--
-- Baukasten und Regeln: render/folk.lua und render/folk_cats.lua. Aufgestellt werden sie in tracks/track14_leben.lua mit
-- FOLK.stage(name, x, y, z, hoehe, { ... }). Es gibt dazu keine gemalten Bilder, auf dem Tab5 bleiben sie weg.
return function(G)
  local A = {}
  local F, K, C, rgb = G.FOLK, G.FOLK.K, G.C, gfx.rgb
  local M, sin, cos, pi = F.mesh, math.sin, math.cos, math.pi
  local BR, FACE, DARK, WHITE = rgb(136, 88, 56), rgb(240, 200, 156), rgb(40, 32, 36), rgb(255, 255, 255)
  M.affekopf = function(new) local m = new():ball(0,.17,0,.17,12,8,BR,1,.95) m:ball(0,.12,.10,.115,10,6,FACE,.8,.8)
    for _, s in ipairs({-1,1}) do m:ball(s*.17,.18,0,.075,8,5,BR,1,.5):ball(s*.178,.18,.02,.05,7,4,FACE,1,.5) m:ball(s*.055,.20,.125,.058,8,5,FACE) K.disc(m,s*.055,.215,.182,.036,8,WHITE) K.disc(m,s*.052,.213,.186,.02,8,DARK) end
    m:ball(0,.13,.20,.018,5,3,DARK) for k = -2, 1 do m:limb(k*.03,.075+k*k*.006,.187,.008,(k+1)*.03,.075+(k+1)^2*.006,.187,.008,DARK,3) end m:limb(0,.33,0,.03,.03,.40,.02,.005,BR,4) return m end
  M.affebauch = function(new) local m = new():ball(0,.30,0,.16,12,7,function(k,i) return (i >= 11 or i <= 1) and FACE or BR end,1.3,.85) for _, s in ipairs({-1,1}) do m:limb(s*.08,.18,0,.055,s*.12,.03,.05,.04,BR,6):ball(s*.12,.03,.09,.05,7,4,FACE,.6,1.4) end return m end
  M.affearm = function(new) return new():limb(0,0,0,.042,0,-.30,.02,.035,BR,6):ball(0,-.33,.03,.05,7,5,FACE) end
  M.affeschwanz = function(new) local m = new() local P = {} for i = 0, 9 do local t = i/9 P[i] = { -.1-.26*t+.06*sin(t*7), .5*t+.06*cos(t*8) } end for i = 0, 8 do m:limb(0,P[i][2],P[i][1],.024,0,P[i+1][2],P[i+1][1],.022,BR,5) end return m end
  M.napfbeute = function(new) return new():prism(12,0,0,-.05,.13,.06,.16,C.red,rgb(170,110,60)):ball(-.04,.08,0,.05,6,4,C.gold):ball(.05,.09,.03,.05,6,4,rgb(230,150,60)):ball(0,.12,-.03,.05,6,4,C.gold) end
  function A.affe(t) t = t or {} return { draw = function(p, now) p("affebauch") p("affekopf",0,.50,.01,t.look or 0,0,.12) p("affeschwanz",0,.18,-.05)
    if t.beute then p("affearm",.14,.46,0,0,-1.35,-.45) p("affearm",-.14,.46,0,0,-1.35,.45) p("napfbeute",0,.44,.34) else p("affearm",.14,.46,0,0,0,2.6) p("affearm",-.14,.46,0,0,0,t.arm2 or -.7) end end } end
  -- Faultier haengt als Streckenposten an einem Ast (Boden = y 0, Ast bei 1)
  local FT, FT2 = rgb(170, 150, 120), rgb(138, 118, 92)
  M.faultier = function(new) local m = new():limb(-1.0,1.0,0,.07,1.0,1.04,0,.06,rgb(112,84,60),7) m:ball(0,.62,0,.21,12,7,function(k,i) return (i+k)%4 == 0 and FT2 or FT end,.8,.85)
    for _, s in ipairs({-1,1}) do m:limb(s*.14,.66,0,.06,s*.34,.98,.02,.05,FT2,6) for k = -1, 1 do m:limb(s*.34+k*.035,.99,.07,.016,s*.34+k*.035,1.10,.05,.01,WHITE,3) end end
    m:ball(.02,.42,.12,.155,12,7,FT,.95,.9):ball(.02,.40,.20,.105,10,6,rgb(244,226,190),.95,.7)
    for _, s in ipairs({-1,1}) do m:ball(.02+s*.055,.425,.262,.034,7,4,FT2,.8,.4) m:limb(.02+s*.075,.43,.282,.007,.02+s*.035,.425,.288,.007,DARK,3) end m:ball(.02,.395,.285,.022,6,4,DARK,.7) for k = -2, 1 do m:limb(.02+k*.02,.355+k*k*.005,.272,.006,.02+(k+1)*.02,.355+(k+1)^2*.005,.272,.006,DARK,3) end return m end
  M.flagge = function(new) local m = new():limb(0,0,0,.014,0,-.62,0,.014,rgb(200,170,120),5) for i = 0, 3 do for j = 0, 2 do K.sheet(m,(i+j)%2 == 0 and DARK or WHITE,(i+j)%2 == 0 and DARK or WHITE,{i*.11,-.62+j*.1,0},{(i+1)*.11,-.62+j*.1,0},{(i+1)*.11,-.52+j*.1,0},{i*.11,-.52+j*.1,0}) end end return m end
  function A.faultier() return { draw = function(p) p("faultier") p("flagge",.16,.60,.12,0,0,.2) end } end
  local pr, dk = rgb(232,48,52), rgb(196,30,42)
  M.papagei = function(new) local m = new():ball(0,.34,0,.17,10,7,function(k,i) return k%2 == 0 and pr or dk end,1.35,.9):ball(0,.66,.04,.135,10,6,pr) for _, s in ipairs({-1,1}) do m:ball(s*.07,.68,.10,.06,8,5,WHITE):ball(s*.085,.69,.15,.022,6,4,DARK) m:ball(s*.15,.36,-.03,.12,8,5,function(k) return k <= 2 and pr or k == 3 and C.amber or C.blue end,1.7,1) m:limb(s*.06,.10,.02,.02,s*.06,0,.05,.025,rgb(120,110,110),4) end
    m:limb(0,.68,.15,.055,0,.58,.25,.012,rgb(250,226,180),6) m:limb(0,.18,-.08,.07,0,-.22,-.22,.03,C.blue,5) for k = -1, 1 do m:limb(k*.03,.78,.02,.025,k*.05,.92,-.06,.006,C.amber,4) end return m end
  function A.papagei() return { draw = function(p, now) p("papagei") end } end
  function A.forscher(t) return { draw = function(p, now) p("tb_ginger") p("grim_ginger",0,.53,.01) p("tail_ginger",0,.22,-.10,.4) p("forscherhut",0,.53,.01) p("arm_ginger",.15,.47,0,0,0,2.3) p("arm_ginger",-.15,.47,0,0,-1.2,0) p("karte",-.12,.42,.28,0,-.4) end } end
  M.forscherhut = function(new) local a = rgb(214,186,130) return new():prism(14,0,0,.29,.27,.31,.25,a,a,rgb(180,150,100)):prism(12,0,0,.31,.155,.33,.155,rgb(120,70,40)):prism(12,0,0,.33,.153,.43,.12,a,rgb(228,204,150)) end
  M.forscherhut = function(new) local a = rgb(214,186,130) return new():prism(14,0,0,.29,.27,.31,.25,a,a,rgb(180,150,100)):prism(12,0,0,.31,.155,.33,.155,rgb(120,70,40)):prism(12,0,0,.33,.153,.43,.12,a,rgb(228,204,150)) end
  M.karte = function(new) local m = new():box(-.15,-.02,0,.15,.22,.015,rgb(240,220,166)) return m:box(-.1,.06,.015,-.02,.08,.02,C.red):box(-.02,.06,.015,0,.15,.02,C.red):box(0,.13,.015,.09,.15,.02,C.red) end
  -- Tempelkatzen mit goldenem Kragen, die der Statue zuwinken
  M.kragen = function(new) return new():prism(14, 0, 0, .36, .30, .43, .17, K.stripes(C.gold, rgb(38, 156, 156)), C.gold):prism(12, 0, 0, .74, .15, .90, .13, C.gold, C.gold) end
  M.pinsel = function(new) return new():limb(0, 0, 0, .02, 0, .22, .05, .02, rgb(170, 110, 60), 5):limb(0, .22, .05, .05, 0, .32, .07, .06, rgb(250, 240, 210), 6) end
  M.napfgold = function(new) return new():prism(12, 0, 0, 0, .13, .12, .18, C.gold, rgb(150, 90, 50)):ball(0, .12, 0, .10, 7, 4, rgb(240, 150, 90), .6) end
  function A.priester(fur, ph) return { draw = function(p, now) K.sitter(p, fur, "happy", 0, 0, 0, 1, now, ph, 0) p("kragen") p("arm_" .. fur, .16, .46, 0, 0, 0, 2.4 + sin(now * 4 + ph) * .25) end } end
  function A.graeber() return { draw = function(p, now) p("tb_ginger", 0, 0, 0, 0, .25) p("happy_ginger", 0, .50, .13) p("forscherhut", 0, .50, .13) p("tail_ginger", 0, .22, -.10, sin(now * 2) * .5) p("arm_ginger", .14, .42, .1, 0, -.9 + sin(now * 9) * .12, 0) p("pinsel", .14, .20, .36, sin(now * 9) * .5, .8) end } end
  for name, art in pairs({ affe = A.affe(), affeBeute = A.affe({ beute = true }), affeWink = A.affe({ arm2 = -2.6, look = .3 }), faultier = A.faultier(), papagei = A.papagei(), forscher = A.forscher(), graeber = A.graeber(),
    priesterA = A.priester("white", 0), priesterB = A.priester("grey", 2), priesterC = A.priester("ginger", 4) }) do F.add("tempel_" .. name, art) end
end
