-- 3D-Modelle fuer Strecke 14 (Schnurrtempel): Fallen, Liane, der Urwaldriese, der umstuerzt, Fledermaus.
-- Erweitert models3d_critters.lua wie models3d_castle.lua. Auf dem Tab5 ist das Fach fuer Modelle voll, dort nimmt
-- tracks/track14_leben.lua ersatzweise vorhandene Modelle (Wollknaeuel).
return function(G)
  local sin, cos, pi, abs, floor = math.sin, math.cos, math.pi, math.abs, math.floor
  local M3, C, rgb = G.M3, G.C, gfx.rgb
  if not (r3d and r3d.lamp) then return end                     -- Tab5: kein Platz

  --- Fischgraete am Seil, Ursprung = Aufhaengung, haengt 15 nach unten, schwingt um z
  local function graete(new)
    local bone, bone2, rope = rgb(250, 244, 222), rgb(222, 210, 178), rgb(196, 160, 100)
    local m = new():limb(0, 0, 0, .16, 0, -5, 0, .16, rope, 6):hoop(0, -5.3, 0, .55, .14, "z", 10, C.gold)
    m:limb(0, -5.6, 0, .34, 0, -12.6, 0, .30, bone, 7)
    for k = 0, 5 do
      local y, w = -6.8 - k * .92, 1.25 + .85 * sin((k + .8) / 6.4 * pi)
      for _, s in ipairs({ -1, 1 }) do m:limb(0, y, 0, .24, s * w, y + .55, 0, .10, k % 2 == 0 and bone or bone2, 5) end
    end
    m:limb(0, -5.9, 0, .3, -1.3, -5.2, 0, .1, bone, 5):limb(0, -5.9, 0, .3, 1.3, -5.2, 0, .1, bone, 5)
    m:ball(0, -13.7, 0, 1.35, 12, 8, bone, 1.05, .72)
    for _, s in ipairs({ -1, 1 }) do
      m:ball(s * .55, -13.4, .72, .34, 8, 5, rgb(44, 36, 50)):ball(s * .55, -13.4, -.72, .34, 8, 5, rgb(44, 36, 50))
      for k = -1, 1 do m:limb(k * .5, -14.6, s * .55, .16, k * .5, -15.05, s * .5, .02, rgb(255, 255, 250), 4) end
    end
    return m
  end

  local function pfeil(new)
    local m = new():limb(0, 0, -.8, .07, 0, 0, .8, .07, rgb(196, 146, 90), 6):limb(0, 0, .8, .17, 0, 0, 1.25, .01, rgb(236, 240, 246), 6)
    for i = 0, 2 do local a = i * 2 * pi / 3 m:limb(cos(a) * .10, sin(a) * .10, -.95, .13, cos(a) * .12, sin(a) * .12, -.45, .02, i == 0 and C.red or i == 1 and C.gold or C.teal, 4) end
    return m
  end

  --- Trittplatte, Kantenlaenge rund 2.6, mit eingemeisselter Pfote
  local function platte(new)
    local top, side, paw = rgb(238, 200, 110), rgb(150, 120, 70), rgb(178, 62, 52)
    local m = new():box(-1.3, -.2, -1.3, 1.3, .16, 1.3, side, top)
    m:prism(9, 0, -.25, .16, .52, .20, .50, paw, paw)
    for k = -1, 1 do m:prism(7, k * .52, .52 - abs(k) * .16, .16, .22, .20, .21, paw, paw) end
    return m
  end

  local function liane(new)
    local m, a, b = new(), rgb(74, 138, 58), rgb(110, 172, 74)
    for k = 0, 15 do
      local y0, y1 = k * 62 / 16, (k + 1) * 62 / 16
      m:limb(sin(k * 1.3) * .22, y0, cos(k * 1.7) * .22, .20, sin((k + 1) * 1.3) * .22, y1, cos((k + 1) * 1.7) * .22, .20, k % 2 == 0 and a or b, 6)
      if k % 2 == 1 then for _, s in ipairs({ -1, 1 }) do m:limb(0, y0, 0, .06, s * .9, y0 + .5, sin(k) * .5, .30, b, 4) end end
    end
    return m:limb(0, -.6, 0, .34, 0, .4, 0, .34, rgb(196, 160, 100), 8)
  end

  --- Der Urwaldriese, stehend, Ursprung an der Wurzel. Umgestuerzt ersetzt ihn die feste Kulisse
  local function riese(new)
    local b1, b2, g = rgb(122, 92, 66), rgb(104, 78, 56), { rgb(60, 138, 62), rgb(92, 172, 76), rgb(42, 108, 54), rgb(128, 196, 88) }
    local m = new()
    local function bark(i) return i % 3 == 0 and b2 or b1 end
    local n = 14
    for k = 0, 5 do
      local y0, y1 = k * 11, (k + 1) * 11
      local r0, r1 = 7.6 - k * .5, 7.1 - k * .5
      for i = 0, n - 1 do
        local a, c = i * 2 * pi / n, (i + 1) * 2 * pi / n
        m:face(0, (y0 + y1) / 2, 0, bark(i + k), m:vert(cos(a) * r0, y0, sin(a) * r0), m:vert(cos(c) * r0, y0, sin(c) * r0), m:vert(cos(c) * r1, y1, sin(c) * r1), m:vert(cos(a) * r1, y1, sin(a) * r1))
      end
    end
    for k = 0, 6 do local a = k * 2 * pi / 7 m:limb(cos(a) * 10, -1, sin(a) * 10, 1, cos(a) * 5, 11, sin(a) * 5, 3.4, bark(k), 6) end
    for k = 0, 4 do local a = k * 2 * pi / 5 m:limb(0, 60, 0, 3.4, cos(a) * 14, 76, sin(a) * 14, 1.6, b1, 6) end
    for k = 0, 6 do
      local a, r = k * 2 * pi / 6, k == 6 and 0 or 15
      m:ball(cos(a) * r, k == 6 and 90 or 78 + 4 * (k % 2), sin(a) * r, 12.5, 11, 7, function(q, i) return q == 1 and g[4] or q == 2 and ((i + k) % 3 == 0 and g[2] or g[1]) or q == 3 and ((i + k) % 2 == 0 and g[1] or g[3]) or g[3] end, .72)
    end
    return m
  end

  local function fledermaus(new)
    local d, w = rgb(72, 56, 92), rgb(104, 82, 130)
    local m = new():ball(0, 0, 0, .3, 7, 5, d, .9, 1.2):ball(0, .16, .28, .2, 7, 5, d)
    for _, s in ipairs({ -1, 1 }) do
      m:limb(s * .10, .3, .28, .07, s * .15, .5, .26, .01, w, 4)
      local a, b, c, e = m:vert(s * .2, .08, .2), m:vert(s * 1.3, .42, .12), m:vert(s * 1.05, .06, -.42), m:vert(s * .2, -.05, -.3)
      m:face(0, -1, 0, w, a, b, c, e) m:face(0, 1.4, 0, d, a, b, c, e)
      m:ball(s * .08, .2, .46, .045, 5, 3, rgb(255, 220, 90))
    end
    return m
  end

  --- Ein Stueck Hochwasser: 1 = halbe Fahrbahnbreite, reicht weit ueber die Ufer
  local function flut(new, v)
    local m = new()
    local cols = { rgb(92, 158, 146), rgb(104, 170, 156), rgb(84, 148, 140) }
    for k = 0, 9 do
      local x0, x1 = -2.1 + k * .42, -2.1 + (k + 1) * .42
      m:face(0, -1, 0, cols[(k * 2 + v) % 3 + 1], m:vert(x0, 0, -.27), m:vert(x1, 0, -.27), m:vert(x1, 0, .27), m:vert(x0, 0, .27))
      if (k + v) % 3 == 0 then m:face(0, -1, 0, rgb(206, 232, 222), m:vert(x0 + .05, .006, -.06), m:vert(x0 + .30, .006, -.10), m:vert(x0 + .34, .006, -.05), m:vert(x0 + .08, .006, -.02)) end
    end
    return m
  end

  local baseDefine = M3.defineCritters
  function M3.defineCritters(def, new)
    baseDefine(def, new)
    def("graete", graete(new)) def("pfeil", pfeil(new)) def("platte", platte(new)) def("liane", liane(new))
    def("flutA", flut(new, 0)) def("flutB", flut(new, 1)) def("riese", riese(new)) def("fledermaus", fledermaus(new))
  end

  --- Pendelnde Graete ueber der Hauptstrecke (dynObs). lat = Querlage in Welteinheiten, ob.yaw = Fahrtrichtung
  M3.CRITTERS.graete = { "graete", 2.2, function(ob, x, y, z, _, _, _, lat)
    -- Aufhaengung genau ueber der Stelle, an der core/physics.lua den Treffer rechnet (ob.z, nicht der Anfang des Segments).
    -- Rollen um +a schwingt den Kopf nach rechts, also dahin, wo lat positiv ist
    local px, py, pz, tx, _, tz = G.evalTrack3D(ob.z, 0)
    r3d.mesh(M3.id.graete, px, py + 15.6, pz, math.atan(tx, tz), 1, 0, math.asin(math.max(-.6, math.min(.6, lat / 13.7))))
  end }
end
