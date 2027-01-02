-- Echte 3D-Objekte: Item-Boxen, Items auf der Strecke, Hindernisse und Baeume als kleine Meshes.
--
-- Aufbau: Ein Baukasten (Quader, Prisma, Kugel) erzeugt Punkte und Flaechen, r3d.mesh_def() speichert sie im
-- Renderer. Danach kostet ein Objekt pro Bild nur noch einen Aufruf r3d.mesh(). Koordinaten im Modell:
-- y nach oben, z nach vorn (Fahrtrichtung), Boden bei y = 0 bzw. Mittelpunkt bei rollenden Dingen.
--
-- Detailstufen (G.detail3d): 1 = sparsam (Tab5), 2 = voll (Android). In Stufe 1 bleiben Baeume und andere
-- Kulissen gemalte Sprites, und weit entfernte Objekte nehmen ueberall die einfache Fassung.
-- Tiere und Maschinen, die ueber die Strecke laufen, stehen in models3d_critters.lua.
-- Kennt die Firmware r3d.mesh noch nicht, bleibt M3.on false und alles wird wie frueher als Sprite gezeichnet.
return function(G)
  local sin, cos, floor, max, min, pi, atan = math.sin, math.cos, math.floor, math.max, math.min, math.pi, math.atan
  local C, R3H = G.C, G.R3H
  local M3 = { on = false, id = {} }
  G.M3 = M3

  M3.apiOk = (r3d ~= nil and r3d.mesh ~= nil and r3d.mesh_def ~= nil)

  -- ===== Baukasten =====

  local Builder = {}
  Builder.__index = Builder
  M3.Builder = Builder                              -- render/models3d_critters.lua ergaenzt weitere Bausteine
  local function newMesh() return setmetatable({ v = {}, f = {}, n = 0 }, Builder) end
  M3.newMesh = newMesh

  function Builder:vert(x, y, z)
    local v = self.v
    v[#v + 1], v[#v + 2], v[#v + 3] = x, y, z
    self.n = self.n + 1
    return self.n
  end

  --- Flaeche aus 3 oder 4 Punkten. (cx,cy,cz) liegt innen: danach richtet sich, welche Seite aussen ist.
  function Builder:face(cx, cy, cz, col, a, b, c, d)
    local v = self.v
    local function p(i) return v[i * 3 - 2], v[i * 3 - 1], v[i * 3] end
    local ax, ay, az = p(a)
    local bx, by, bz = p(b)
    local dx, dy, dz = p(c)
    local e1x, e1y, e1z, e2x, e2y, e2z = bx - ax, by - ay, bz - az, dx - ax, dy - ay, dz - az
    local nx, ny, nz = e1y * e2z - e1z * e2y, e1z * e2x - e1x * e2z, e1x * e2y - e1y * e2x
    if nx * (ax - cx) + ny * (ay - cy) + nz * (az - cz) < 0 then
      if d then b, d = d, b else b, c = c, b end
    end
    local f = self.f
    f[#f + 1], f[#f + 2], f[#f + 3], f[#f + 4], f[#f + 5] = a, b, c, d or 0, col
  end

  --- Quader von (x0,y0,z0) bis (x1,y1,z1).
  function Builder:box(x0, y0, z0, x1, y1, z1, col, colTop)
    local a = self:vert(x0, y0, z0); self:vert(x1, y0, z0); self:vert(x1, y0, z1); self:vert(x0, y0, z1)
    self:vert(x0, y1, z0); self:vert(x1, y1, z0); self:vert(x1, y1, z1); self:vert(x0, y1, z1)
    local cx, cy, cz = (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2
    self:face(cx, cy, cz, colTop or col, a + 4, a + 5, a + 6, a + 7)
    self:face(cx, cy, cz, col, a, a + 1, a + 2, a + 3)
    self:face(cx, cy, cz, col, a, a + 1, a + 5, a + 4)
    self:face(cx, cy, cz, col, a + 1, a + 2, a + 6, a + 5)
    self:face(cx, cy, cz, col, a + 2, a + 3, a + 7, a + 6)
    self:face(cx, cy, cz, col, a + 3, a, a + 4, a + 7)
    return self
  end

  --- Stehendes Prisma (Zylinder/Kegel) mit n Ecken; r1 = 0 ergibt eine Spitze. col darf eine Funktion(i) sein.
  function Builder:prism(n, x, z, y0, r0, y1, r1, col, colTop, colBot)
    local lo, hi = {}, {}
    for i = 1, n do
      local a = (i - 0.5) * 2 * pi / n
      lo[i] = self:vert(x + sin(a) * r0, y0, z + cos(a) * r0)
      if r1 > 0 then hi[i] = self:vert(x + sin(a) * r1, y1, z + cos(a) * r1) end
    end
    local tip = (r1 <= 0) and self:vert(x, y1, z) or nil
    local cy = (y0 + y1) / 2
    for i = 1, n do
      local j = i % n + 1
      local c = (type(col) == "function") and col(i) or col
      if tip then self:face(x, cy - 0.01, z, c, lo[i], lo[j], tip)
      else self:face(x, cy, z, c, lo[i], lo[j], hi[j], hi[i]) end
    end
    local function cap(ring, y, c)
      for i = 2, n - 1, 2 do
        self:face(x, cy, z, c, ring[1], ring[i], ring[i + 1], (i + 2 <= n) and ring[i + 2] or nil)
      end
    end
    if colTop and not tip then cap(hi, y1, colTop) end
    if colBot then cap(lo, y0, colBot) end
    return self
  end

  --- Kugel um (x,y,z) mit `seg` Laengen- und `rings` Breitenstreifen. col = Farbe oder Funktion(ring, i).
  -- sy staucht die Kugel in der Hoehe, sz streckt sie nach vorn und hinten.
  function Builder:ball(x, y, z, r, seg, rings, col, sy, sz)
    sy, sz = sy or 1, sz or 1
    local top, bot = self:vert(x, y + r * sy, z), self:vert(x, y - r * sy, z)
    local ring = {}
    for k = 1, rings - 1 do
      local t = pi * k / rings
      ring[k] = {}
      for i = 1, seg do
        local a = i * 2 * pi / seg
        ring[k][i] = self:vert(x + sin(a) * sin(t) * r, y + cos(t) * r * sy, z + cos(a) * sin(t) * r * sz)
      end
    end
    for k = 1, rings do
      for i = 1, seg do
        local j = i % seg + 1
        local c = (type(col) == "function") and col(k, i) or col
        if k == 1 then self:face(x, y, z, c, top, ring[1][i], ring[1][j])
        elseif k == rings then self:face(x, y, z, c, bot, ring[k - 1][i], ring[k - 1][j])
        else self:face(x, y, z, c, ring[k - 1][i], ring[k - 1][j], ring[k][j], ring[k][i]) end
      end
    end
    return self
  end

  --- Zeichen aus Rechtecken {u0,v0,u1,v1} (0..1, v nach unten) auf die vier Seiten eines Wuerfels um y = 0 setzen.
  function Builder:sign(half, rects, col)
    local e = half * 1.02
    for side = 0, 3 do
      local a = side * pi / 2
      local nx, nz = sin(a), cos(a)
      local rx, rz = cos(a), -sin(a)
      for _, q in ipairs(rects) do
        local function pt(u, v)
          local s = -(u - 0.5) * 2 * half
          return self:vert(nx * e + rx * s, (0.5 - v) * 2 * half, nz * e + rz * s)
        end
        self:face(0, 0, 0, col, pt(q[1], q[2]), pt(q[3], q[2]), pt(q[3], q[4]), pt(q[1], q[4]))
      end
    end
    return self
  end

  -- ===== Modelle =====

  local QUESTION = { { .28, .16, .72, .30 }, { .58, .30, .72, .50 }, { .43, .46, .60, .64 }, { .43, .72, .60, .86 } }
  local EXCLAIM  = { { .42, .14, .60, .62 }, { .42, .72, .60, .86 } }

  local function def(name, mesh)
    local id = r3d.mesh_def(mesh.v, mesh.f)
    M3.id[name] = (id and id > 0) and id or nil
    if G.PARTS and G.PARTS.plant then G.PARTS.plant(name, id) end
  end

  --- Wuerfel mit farbigen Raendern oben und unten (Mitte = Ursprung)
  local function crate(col, rim, sign)
    local h = 0.68
    local m = newMesh():box(-h, -h, -h, h, h, h, col, rim)
    if sign then m:sign(h, sign, C.white) end
    return m
  end

  local function defineAll()
    local rgb = gfx.rgb
    local dark, wood = rgb(38, 44, 58), rgb(140, 88, 46)

    def("box", crate(C.pink, C.gold, QUESTION))
    def("boxFar", crate(C.pink, C.gold, { { .34, .2, .66, .8 } }))
    def("fakeBox", crate(rgb(214, 60, 70), C.amber, EXCLAIM))

    -- Wollknaeuel mit gewickelten Streifen, Fussball, Schneeball (rollen um ihren Mittelpunkt)
    local wool, woolDk = rgb(240, 80, 150), rgb(196, 44, 112)
    def("yarn", newMesh():ball(0, 0, 0, 0.72, 7, 5, function(k, i) return ((i + k) % 3 == 0) and woolDk or wool end))
    def("soccer", newMesh():ball(0, 0, 0, 0.62, 8, 5, function(k, i) return ((i + k * 2) % 4 == 0 or k == 1) and dark or C.white end))
    local snow, snowDk = rgb(255, 255, 255), rgb(206, 230, 250)
    def("snowball", newMesh():ball(0, 0, 0, 0.62, 6, 4, function(k, i) return ((i + k) % 2 == 0) and snow or snowDk end))
    local beach = { C.red, C.white, C.blue, C.white, C.amber, C.white }
    def("beachball", newMesh():ball(0, 0, 0, 0.98, 6, 5, function(_, i) return beach[i] end))

    -- Trockenfutter-Napf
    local nap = newMesh():prism(8, 0, 0, 0, 0.85, 0.42, 0.62, C.blue, C.kibble)
    for i = 0, 3 do
      local a = i * 1.7
      nap:prism(4, sin(a) * 0.28, cos(a) * 0.28, 0.40, 0.17, 0.62 + 0.05 * i, 0.08, (i % 2 == 0) and C.amber or C.kibble, C.amber)
    end
    def("napf", nap)

    -- Klemmbausteine mit Noppen, wild gestapelt
    local br = newMesh()
    local function brick(x, y, z, c)
      br:box(x - 0.42, y, z - 0.24, x + 0.42, y + 0.32, z + 0.24, c)
      br:box(x - 0.28, y + 0.32, z - 0.10, x - 0.08, y + 0.42, z + 0.10, c)
      br:box(x + 0.08, y + 0.32, z - 0.10, x + 0.28, y + 0.42, z + 0.10, c)
    end
    brick(-0.55, 0, 0.1, C.red); brick(0.50, 0, -0.15, C.blue); brick(0.0, 0.42, 0.0, C.amber)
    def("bricks", br)

    -- Eisflaeche mit ein paar Eiszapfen am Rand
    local ice = newMesh():prism(8, 0, 0, 0, 1.15, 0.07, 1.05, rgb(64, 150, 214), rgb(150, 222, 255))
    for i, k in ipairs({ { -.75, .35, .17, .62 }, { .70, -.30, .14, .50 }, { .30, .72, .12, .40 }, { -.35, -.70, .12, .42 } }) do
      ice:prism(4, k[1], k[2], 0.05, k[3], k[4], 0, i % 2 == 0 and rgb(120, 200, 246) or C.white)
    end
    def("ice", ice)

    -- Gewitterwolke des Entenkuekens
    local cl, clDk = rgb(120, 130, 156), rgb(92, 100, 126)
    def("cloud", newMesh():ball(-0.75, 0, 0, 0.62, 6, 4, clDk, 0.8):ball(0.75, 0, 0.1, 0.66, 6, 4, clDk, 0.8)
      :ball(0, 0.22, 0, 0.88, 6, 4, cl, 0.8))

    -- Saugroboter mit Katzenohren und wachen Augen (schaut in +z)
    local rb = newMesh():prism(10, 0, 0, 0.10, 0.86, 0.46, 0.80, rgb(58, 66, 84), rgb(92, 102, 124))
    rb:prism(6, 0, -0.10, 0.46, 0.34, 0.56, 0.28, rgb(140, 150, 172), C.padCyan)
    rb:prism(3, -0.45, 0.30, 0.44, 0.20, 0.82, 0, C.pink):prism(3, 0.45, 0.30, 0.44, 0.20, 0.82, 0, C.pink)
    rb:box(-0.40, 0.20, 0.76, -0.16, 0.38, 0.86, C.white):box(0.16, 0.20, 0.76, 0.40, 0.38, 0.86, C.white)
    def("robo", rb)

    -- Gold-Leckerli: dicker Keksfisch
    local fi, gd, gdk = newMesh(), C.gold, rgb(214, 148, 22)
    local pts = { { -0.85, 0 }, { -0.40, 0.42 }, { 0.20, 0.46 }, { 0.62, 0.0 }, { 0.20, -0.46 }, { -0.40, -0.42 } }
    local function plate(P, cx)
      local a, b = {}, {}
      for i, p in ipairs(P) do a[i] = fi:vert(p[1], p[2], -0.16); b[i] = fi:vert(p[1], p[2], 0.16) end
      local n = #P
      for i = 1, n do local j = i % n + 1; fi:face(cx, 0, 0, gdk, a[i], a[j], b[j], b[i]) end
      for i = 2, n - 1, 2 do
        fi:face(cx, 0, 0, gd, a[1], a[i], a[i + 1], P[i + 2] and a[i + 2] or nil)
        fi:face(cx, 0, 0, gd, b[1], b[i], b[i + 1], P[i + 2] and b[i + 2] or nil)
      end
    end
    plate(pts, 0); plate({ { 0.50, 0.0 }, { 1.05, 0.45 }, { 1.05, -0.45 } }, 0.85)
    fi:box(-0.52, 0.10, -0.20, -0.38, 0.24, 0.20, dark)
    def("treat", fi)

    -- Marienkaefer
    local bt = newMesh():ball(0, 0.10, 0, 0.72, 8, 4, function(k, i) return ((i * 3 + k) % 5 == 0) and dark or C.red end, 0.85)
    bt:ball(0, 0.18, 0.72, 0.32, 6, 4, dark):box(-0.20, 0.26, 0.92, -0.06, 0.40, 1.04, C.white):box(0.06, 0.26, 0.92, 0.20, 0.40, 1.04, C.white)
    def("beetle", bt)

    -- Entenfamilie: Mama vorneweg, zwei Kueken hinterher
    local dk = newMesh()
    local function duck(z, s)
      dk:ball(0, 0.36 * s, z, 0.48 * s, 6, 4, C.amber, 0.8)
      dk:ball(0, 0.86 * s, z + 0.24 * s, 0.30 * s, 6, 4, C.amber)
      dk:box(-0.13 * s, 0.78 * s, z + 0.50 * s, 0.13 * s, 0.88 * s, z + 0.72 * s, C.orange)
    end
    duck(0.75, 1.0); duck(-0.25, 0.62); duck(-1.0, 0.55)
    def("ducks", dk)

    -- Einkaufswagen voller bunter Packungen
    local grey, lt = rgb(150, 160, 176), rgb(206, 214, 226)
    local sc = newMesh():box(-0.62, 0.45, -0.95, 0.62, 0.55, 0.95, grey)
    sc:box(-0.66, 0.55, -0.95, -0.58, 1.20, 0.95, lt):box(0.58, 0.55, -0.95, 0.66, 1.20, 0.95, lt)
    sc:box(-0.62, 0.55, 0.88, 0.62, 1.20, 0.96, lt):box(-0.62, 0.55, -0.98, 0.62, 1.05, -0.90, lt)
    sc:box(-0.68, 1.42, -1.25, 0.68, 1.54, -1.12, C.red)
    sc:box(-0.45, 0.55, -0.60, 0.05, 1.45, 0.05, C.orange):box(0.05, 0.55, 0.10, 0.50, 1.30, 0.70, C.green)
    sc:box(-0.45, 0.55, 0.20, 0.00, 1.55, 0.60, C.padCyan)
    for _, p in ipairs({ { -0.5, -0.75 }, { 0.5, -0.75 }, { -0.5, 0.75 }, { 0.5, 0.75 } }) do
      sc:box(p[1] - 0.09, 0, p[2] - 0.16, p[1] + 0.09, 0.45, p[2] + 0.16, dark)
    end
    def("cart", sc)

    -- Tore der Abkuerzungen, Breite 1 = halbe Routenbreite (wird beim Zeichnen skaliert).
    -- Katzenklappe: haengt an ihrer Oberkante und schwingt nach vorn auf
    local fl = newMesh():box(-1, -1.22, -0.03, 1, 0, 0.03, rgb(168, 112, 60), rgb(110, 70, 38))
    fl:box(-0.86, -1.10, -0.05, 0.86, -0.12, -0.03, rgb(250, 170, 200))
    fl:box(-0.26, -0.92, -0.07, 0.26, -0.58, -0.05, C.white)
    for t = -1, 1 do fl:box(t * 0.25 - 0.09, -0.50 + (t == 0 and 0.10 or 0), -0.07, t * 0.25 + 0.09, -0.30 + (t == 0 and 0.10 or 0), -0.05, C.white) end
    def("flap", fl)
    -- Schranke: Drehpunkt rechts, Arm zeigt nach links ueber die Fahrbahn
    local bm = newMesh():box(-0.08, -0.52, -0.08, 0.12, 0.10, 0.08, dark)
    for k = 0, 5 do bm:box(-0.08 - (k + 1) * 0.34, -0.06, -0.04, -0.08 - k * 0.34, 0.06, 0.04, (k % 2 == 0) and C.red or C.white) end
    def("boom", bm)
    -- Dieselbe Schranke in Blau: laesst sich oeffnen
    local BLUE = rgb(36, 112, 226)
    local bo = newMesh():box(-0.08, -0.52, -0.08, 0.12, 0.10, 0.08, dark)
    for k = 0, 5 do bo:box(-0.08 - (k + 1) * 0.34, -0.06, -0.04, -0.08 - k * 0.34, 0.06, 0.04, (k % 2 == 0) and BLUE or C.white) end
    def("boomTask", bo)
    -- Runde Schilder, Mitte im Ursprung, Halbmesser 1, zu sehen von hinten (-z)
    local function flat(m, pts, z, col)
      local id = {}
      for i, p in ipairs(pts) do id[i] = m:vert(p[1], p[2], z) end
      for i = 2, #pts - 1, 2 do m:face(0, 0, z + 1, col, id[1], id[i], id[i + 1], id[i + 2]) end
    end
    local function disc(m, x, y, rx, ry, z, col, n)
      local p = {}
      for i = 1, n do local a = (i - 0.5) * 2 * pi / n p[i] = { x + sin(a) * rx, y + cos(a) * ry } end
      flat(m, p, z, col)
    end
    local function rect(m, x0, y0, x1, y1, z, col) flat(m, { { x0, y0 }, { x1, y0 }, { x1, y1 }, { x0, y1 } }, z, col) end
    local function plate(col)
      local m = newMesh()
      disc(m, 0, 0, 1, 1, 0, C.white, 12) disc(m, 0, 0, 0.88, 0.88, -0.04, col, 12)
      return m
    end
    local no = plate(rgb(214, 34, 44))
    rect(no, -0.62, -0.17, 0.62, 0.17, -0.08, C.white)
    def("signNo", no)
    local ink, pink = rgb(40, 34, 60), rgb(236, 72, 153)
    local mi = plate(BLUE)                                              -- Miau: Katzenkopf mit offenem Mund
    for s = -1, 1, 2 do flat(mi, { { s * 0.52, 0.62 }, { s * 0.54, 0.02 }, { s * 0.10, 0.34 } }, -0.08, C.white) end
    disc(mi, 0, -0.08, 0.56, 0.46, -0.10, C.white, 10)
    for s = -1, 1, 2 do disc(mi, s * 0.24, 0.06, 0.08, 0.11, -0.13, ink, 6) end
    disc(mi, 0, -0.26, 0.15, 0.17, -0.13, pink, 8)
    def("signMiau", mi)
    local it = plate(BLUE)                                              -- Item: die rosa Kiste mit Fragezeichen
    rect(it, -0.50, -0.50, 0.50, 0.36, -0.08, pink) rect(it, -0.50, 0.36, 0.50, 0.54, -0.08, C.gold)
    rect(it, -0.22, 0.12, 0.22, 0.24, -0.12, C.white) rect(it, 0.10, -0.08, 0.22, 0.12, -0.12, C.white)
    rect(it, -0.06, -0.20, 0.22, -0.08, -0.12, C.white) rect(it, -0.06, -0.42, 0.08, -0.28, -0.12, C.white)
    def("signItem", it)
    local dr = plate(BLUE)                                              -- Drift: Bogenpfeil
    for k = 0, 5 do
      local a, b = -2.2 + k * 0.5, -2.2 + (k + 1) * 0.5
      flat(dr, { { sin(a) * 0.62, cos(a) * 0.62 - 0.05 }, { sin(b) * 0.62, cos(b) * 0.62 - 0.05 }, { sin(b) * 0.36, cos(b) * 0.36 - 0.05 }, { sin(a) * 0.36, cos(a) * 0.36 - 0.05 } }, -0.08, C.white)
    end
    flat(dr, { { 0.18, 0.02 }, { 0.80, 0.14 }, { 0.36, -0.48 } }, -0.08, C.white)
    def("signDrift", dr)

    -- Rundenevents (core/events.lua). Masse 1 = Hoehe des Dings, Ursprung am Boden.
    -- Schatten: flache dunkle Scheibe, die vor allem warnt, was von oben kommt
    def("shade", newMesh():prism(10, 0, 0, 0, 1.0, 0.02, 0.98, rgb(28, 30, 44), rgb(34, 36, 52)))
    -- Sofakissen mit Pfotenabdruck, liegt schraeg da
    local pw = newMesh():ball(0, 0.38, 0, 0.95, 8, 4, function(k) return (k % 2 == 0) and rgb(244, 120, 150) or rgb(232, 92, 128) end, 0.42)
    pw:box(-0.24, 0.72, -0.30, 0.24, 0.80, 0.06, C.white)
    for t = -1, 1 do pw:box(t * 0.30 - 0.10, 0.70, 0.14, t * 0.30 + 0.10, 0.78, 0.36, C.white) end
    def("pillow", pw)
    -- Frauchens Plueschpantoffel: Sohle, Fussteil, Schlupfloch, Hasenohren und Kulleraugen (Spitze = +z)
    local sl, plush, plushDk = newMesh(), rgb(255, 170, 205), rgb(236, 130, 176)
    sl:box(-0.46, 0, -1.05, 0.46, 0.16, 1.05, rgb(130, 84, 110), rgb(250, 232, 240))
    sl:ball(0, 0.36, 0.45, 0.62, 8, 4, function(k, i) return ((i + k) % 2 == 0) and plush or plushDk end, 0.80)
    sl:box(-0.46, 0.16, -1.05, 0.46, 0.44, -0.86, plushDk)
    sl:prism(4, -0.24, 0.30, 0.78, 0.15, 1.50, 0.05, plush, C.white):prism(4, 0.24, 0.30, 0.78, 0.15, 1.50, 0.05, plush, C.white)
    sl:box(-0.30, 0.52, 0.94, -0.12, 0.70, 1.05, dark):box(0.12, 0.52, 0.94, 0.30, 0.70, 1.05, dark)
    sl:ball(0, 0.42, 1.08, 0.11, 5, 3, C.red)
    def("slipper", sl)
    -- Schneemann mit Zylinder, Moehre und Schal
    local sn = newMesh():ball(0, 0.26, 0, 0.32, 7, 4, function(k, i) return ((i + k) % 2 == 0) and snow or snowDk end)
    sn:ball(0, 0.62, 0, 0.22, 7, 4, function(k, i) return ((i + k) % 2 == 0) and snow or snowDk end)
    sn:prism(7, 0, 0, 0.44, 0.22, 0.51, 0.20, C.red, C.red)
    sn:prism(7, 0, 0, 0.78, 0.23, 0.82, 0.23, dark, dark):prism(7, 0, 0, 0.82, 0.14, 1.02, 0.14, dark, rgb(70, 78, 96))
    sn:box(-0.03, 0.60, 0.20, 0.03, 0.66, 0.42, C.orange)
    sn:box(-0.12, 0.68, 0.18, -0.06, 0.74, 0.23, dark):box(0.06, 0.68, 0.18, 0.12, 0.74, 0.23, dark)
    def("snowman", sn)
    -- Geschenkpaket mit Schleife
    local pk = newMesh():box(-0.42, 0, -0.42, 0.42, 0.74, 0.42, C.green, rgb(96, 214, 130))
    pk:box(-0.10, 0, -0.44, 0.10, 0.77, 0.44, C.red):box(-0.44, 0, -0.10, 0.44, 0.77, 0.10, C.red)
    pk:ball(-0.17, 0.88, 0, 0.16, 5, 3, C.gold):ball(0.17, 0.88, 0, 0.16, 5, 3, C.gold)
    def("parcel", pk)
    -- Garagentor, haengt an der Oberkante (y = 0) und schwenkt nach innen hoch. Hoehe 1, halbe Breite 1.05
    local gd2 = newMesh()
    for k = 0, 4 do
      gd2:box(-1.05, -0.2 * (k + 1), -0.025, 1.05, -0.2 * k, 0.025, (k % 2 == 0) and rgb(226, 232, 240) or rgb(180, 190, 206))
    end
    for k = 0, 5 do gd2:box(-1.05 + k * 0.35, -0.99, -0.045, -1.05 + (k + 1) * 0.35, -0.84, -0.025, (k % 2 == 0) and C.amber or dark) end
    gd2:box(-0.10, -0.62, -0.05, 0.10, -0.55, -0.025, dark)
    def("garage", gd2)
    -- Wasser auf der Fahrbahn: ein Streifen je Segment, Masse 1 = halbe Fahrbahnbreite
    def("floodA", newMesh():box(-0.48, -0.02, -0.42, 0.48, 0, 0.42, rgb(74, 168, 232), rgb(96, 190, 246)))
    def("floodB", newMesh():box(-0.48, -0.02, -0.42, 0.48, 0, 0.42, rgb(60, 150, 218), rgb(78, 172, 236)))
    -- Eis: Risse (je Ueberfahrt kommen welche dazu) und am Ende das offene Wasser
    local cr = newMesh()
    for _, p in ipairs({ { 0, 0, 0.55, 0.32 }, { 0, 0, -0.60, 0.20 }, { 0, 0, 0.10, -0.66 }, { 0.55, 0.32, 0.92, 0.10 }, { -0.60, 0.20, -0.72, 0.66 }, { 0.10, -0.66, 0.52, -0.86 } }) do
      local dx, dz = p[3] - p[1], p[4] - p[2]
      local l = math.sqrt(dx * dx + dz * dz)
      local ox, oz = dz / l * 0.045, -dx / l * 0.045
      local a, b = cr:vert(p[1] - ox, 0, p[2] - oz), cr:vert(p[1] + ox, 0, p[2] + oz)
      local c, d = cr:vert(p[3] + ox * 0.4, 0, p[4] + oz * 0.4), cr:vert(p[3] - ox * 0.4, 0, p[4] - oz * 0.4)
      cr:face((p[1] + p[3]) / 2, -1, (p[2] + p[4]) / 2, rgb(70, 110, 170), a, b, c, d)
    end
    def("crack", cr)
    local wh = newMesh():prism(9, 0, 0, 0, 1.0, 0.02, 0.98, rgb(24, 70, 130), rgb(30, 92, 160))
    wh:prism(5, -0.30, 0.20, 0.02, 0.34, 0.10, 0.30, C.white, rgb(214, 240, 255)):prism(4, 0.42, -0.32, 0.02, 0.26, 0.09, 0.22, C.white, rgb(214, 240, 255))
    def("hole", wh)

    -- Kleines Auto aus der Garage (Front = +z)
    local car = newMesh():box(-0.95, 0.35, -1.90, 0.95, 0.98, 1.90, C.red, rgb(255, 96, 92))
    car:box(-0.80, 0.98, -1.20, 0.80, 1.62, 0.75, rgb(160, 206, 234), rgb(255, 96, 92))
    car:box(-0.80, 0.62, 1.88, -0.48, 0.84, 1.96, C.amber):box(0.48, 0.62, 1.88, 0.80, 0.84, 1.96, C.amber)
    for _, p in ipairs({ { -0.92, -1.15 }, { 0.92, -1.15 }, { -0.92, 1.15 }, { 0.92, 1.15 } }) do
      car:box(p[1] - 0.12, 0, p[2] - 0.36, p[1] + 0.12, 0.72, p[2] + 0.36, dark)
    end
    def("car", car)

  end

  --- Kulisse (Hoehe 1, wird beim Einbauen auf die Sprite-Hoehe skaliert). Nur in Detailstufe 2 benutzt, deshalb zuletzt:
  -- Auf dem Tab5 ist Platz fuer 96 Modelle (MAX_MESHES), was nicht mehr passt, bleibt ein Bild.
  local function defineScenery()
    local rgb = gfx.rgb
    local dark, wood = rgb(38, 44, 58), rgb(140, 88, 46)
    local g1, g2, g3 = rgb(44, 160, 78), rgb(62, 184, 92), rgb(34, 132, 66)
    def("treeRound", newMesh():prism(5, 0, 0, 0, 0.055, 0.42, 0.04, wood)
      :ball(0, 0.66, 0, 0.32, 6, 4, function(k, i) return ((i + k) % 3 == 0) and g2 or g1 end))
    def("treePine", newMesh():prism(5, 0, 0, 0, 0.05, 0.20, 0.05, wood)
      :prism(6, 0, 0, 0.16, 0.30, 0.56, 0.09, g3, nil, g3):prism(6, 0, 0, 0.44, 0.23, 1.0, 0, g1, nil, g3))
    def("treeSnow", newMesh():prism(5, 0, 0, 0, 0.05, 0.20, 0.05, wood)
      :prism(6, 0, 0, 0.16, 0.30, 0.56, 0.09, function(i) return (i % 2 == 0) and rgb(222, 234, 250) or rgb(40, 96, 84) end, nil, rgb(30, 70, 66))
      :prism(6, 0, 0, 0.44, 0.23, 1.0, 0, function(i) return (i % 2 == 1) and rgb(222, 234, 250) or rgb(46, 108, 92) end, nil, rgb(30, 70, 66)))
    def("bush", newMesh():ball(-0.32, 0.36, 0, 0.46, 6, 3, g1):ball(0.34, 0.40, 0.06, 0.52, 6, 3, g2))
    def("cone", newMesh():box(-0.34, 0, -0.34, 0.34, 0.08, 0.34, C.orange)
      :prism(6, 0, 0, 0.08, 0.24, 0.40, 0.155, C.orange):prism(6, 0, 0, 0.40, 0.155, 0.62, 0.09, C.white)
      :prism(6, 0, 0, 0.62, 0.09, 0.96, 0.02, C.orange))
    def("tires", newMesh():prism(8, 0, 0, 0, 0.62, 0.34, 0.62, dark, C.red):prism(8, 0.06, 0, 0.34, 0.60, 0.68, 0.60, C.white, dark)
      :prism(8, 0, 0.05, 0.68, 0.62, 1.0, 0.62, dark, rgb(70, 78, 96)))
  end

  -- ===== Einstellung =====

  M3.DETAIL_NAMES = { [0] = "Automatisch", "Sparsam", "Voll" }

  --- Detailstufe aus Einstellung (KV "det3d", 0 = je nach Geraet) bestimmen.
  function M3.refreshDetail()
    G.detail3d = (G.detailMode and G.detailMode > 0) and G.detailMode or (G.pipeAvail and 1 or 2)
    G.LIQUID.refresh()
  end

  function M3.cycleDetail(dir)
    G.detailMode = ((G.detailMode or 0) + (dir or 1)) % 3
    game.save_kv("det3d", G.detailMode)
    M3.refreshDetail()
  end

  --- Hindernisse und Tiere als 3D-Modell oder als gemaltes Bild (spart Rechenzeit, gedacht fuer das Tab5).
  function M3.toggleObstacles()
    G.flatObstacles = not G.flatObstacles
    game.save_kv("obs2d", G.flatObstacles and 1 or 0)
  end

  -- ----- Sichtweite -----
  -- Faktor auf alle Sichtgrenzen (Gelaende, Kulisse, Boxen, Figuren). Automatisch: Das Tab5 bleibt bei NORMAL.
  -- Android und Linux beginnen mit SEHR WEIT und schalten dauerhaft eine Stufe zurueck, wenn das Bild stockt.

  M3.VIEW_NAMES = { [0] = "Automatisch", "Normal", "Weit", "Sehr weit" }
  local VIEW_MUL = { 1.0, 1.5, 2.2 }
  local SLOW_FPS, SLOW_TIME = 54, 2.5   -- so lange unter 54 Bildern je Sekunde, dann eine Stufe weniger
  local slowT, avgDt = 0, 1 / 60

  local function applyView()
    local step = (G.viewMode > 0) and G.viewMode or (G.pipeAvail and 1 or G.viewAuto)
    G.view = VIEW_MUL[step]
    G.view2 = G.view * G.view
    if r3d and r3d.set_dist_scale then r3d.set_dist_scale(G.view) end
  end
  M3.applyView = applyView

  function M3.cycleView(dir)
    G.viewMode = (G.viewMode + (dir or 1)) % 4
    if G.viewMode == 0 then G.viewAuto = 3; game.save_kv("viewau", 3) end   -- neu ausprobieren
    game.save_kv("view", G.viewMode)
    applyView()
  end

  --- Je Bild im Rennen: bei AUTOMATISCH auf anhaltendes Stocken reagieren.
  function M3.watchSpeed(dt)
    if G.viewMode ~= 0 or G.pipeAvail or G.viewAuto <= 1 or not G.use3d then return end
    avgDt = avgDt + (min(dt, 0.1) - avgDt) * 0.05
    slowT = (avgDt > G.slowDt(SLOW_FPS)) and slowT + dt or 0
    if slowT > SLOW_TIME then
      slowT, avgDt = 0, 1 / 60
      G.viewAuto = G.viewAuto - 1
      game.save_kv("viewau", G.viewAuto)
      applyView()
    end
  end

  --- Einmal nach dem Anlegen der Farbpalette aufrufen.
  function M3.init()
    G.viewMode = G.clamp(game.load_kv("view", 0), 0, 3)
    G.viewAuto = G.clamp(game.load_kv("viewau", 3), 1, 3)
    applyView()
    G.detailMode = G.clamp(game.load_kv("det3d", 0), 0, 2)
    G.flatObstacles = game.load_kv("obs2d", 0) == 1
    M3.refreshDetail()
    if not M3.apiOk then return end
    r3d.mesh_clear()
    defineAll()
    M3.defineCritters(def, newMesh)
    defineScenery()
    M3.on = (M3.id.box ~= nil)
  end

  --- Licht der aktuellen Strecke setzen; vor dem Aufbau der Geometrie aufrufen.
  -- Draussen strahlt die Sonne kraeftig, drinnen ist es nur ein sanftes Deckenlicht.
  function M3.applySun(tMeta)
    if not (r3d and r3d.set_sun) then return end
    local s = (tMeta and tMeta.sun) or { 0.45, 0.80, -0.40, 0.22 }
    r3d.set_sun(s[1], s[2], s[3], s[4])
  end

  -- ===== Feste Kulisse =====

  -- Sprite-Name (in R3H.spr) -> Mesh und Hoehenfaktor
  local SCENERY = {
    { "treeRound", "treeRound", 1.0 }, { "treePine", "treePine", 1.0 }, { "bushFlower", "bush", 1.1 },
    { "k9Tree", "treeRound", 1.0 }, { "k9Pine", "treePine", 1.0 }, { "k9Bush", "bush", 1.1 }, { "k9Tires", "tires", 0.8 },
    { "j8Fir", "treeSnow", 1.0 }, { "j8FirSmall", "treeSnow", 1.0 }, { "smCone", "cone", 1.0 },
    { "s12PalmNear", "palm", 1.15 },
  }

  --- Baut statt eines gemalten Props ein 3D-Modell in die Strecke ein. false = bitte Sprite nehmen.
  function M3.addScenery(spr, x, y, z, h, maxD)
    if not (M3.on and G.detail3d >= 2 and r3d.add_mesh) then return false end
    for _, e in ipairs(SCENERY) do
      if R3H.spr[e[1]] == spr and M3.id[e[2]] then
        return r3d.add_mesh(M3.id[e[2]], x, y, z, (x * 1.7 + z * 2.3) % 6.28, h * e[3], maxD or 130.0)
      end
    end
    return false
  end

  -- ===== Bewegliches, jedes Bild =====

  local FAR2 = 42 * 42            -- ab hier reicht die einfache Item-Box
  local camX, camY, camZ, fx, fz  -- Kamera des laufenden Bildes

  local function dist2(x, y, z, maxD)
    local dx, dy, dz = x - camX, y - camY, z - camZ
    if dx * fx + dz * fz < -1.5 then return nil end
    local d2 = dx * dx + dy * dy + dz * dz
    return (d2 < maxD * maxD * G.view2) and d2 or nil
  end

  local function heading(tx, tz) return atan(tx, tz) end

  -- Hindernis-Art -> Mesh
  local OBSTACLES = {
    sandball = "beachball", ball = "beachball", yarn = "yarn", beetle = "beetle", ducks = "ducks",
    smCart = "cart", garageCar = "car",
    pillow = "pillow", slipper = "slipper", snowman = "snowman", parcel = "parcel",
    coconut = "coconut", icecream = "icecream", kraut = "kraut", s16haar = r3d and r3d.lamp and "s16haar" or "yarn",         -- Tab5: das Modell fehlt dort
  }
  --- true, wenn dieses Hindernis hier als Mesh gezeichnet wird (der Sprite-Renderer laesst es dann aus).
  -- Was aus core/events.lua kommt (ob.pose), gibt es nur als Modell.
  function M3.drawsObstacle(ob)
    if ob.pose then return true end
    if not M3.on or G.flatObstacles then return false end
    local critter = M3.CRITTERS[ob.kind]
    return M3.id[OBSTACLES[ob.kind] or critter and critter[1] or ""] ~= nil
  end

  --- true, wenn das Modell `name` hier statt eines Bildes gezeichnet werden soll (Tiere der Strecken).
  function M3.has(name) return M3.on and not G.flatObstacles and M3.id[name] ~= nil end

  --- Item-Boxen einer Bahn: Hauptstrecke (route = nil) oder Route
  local function pushBoxRow(now, list, segs, route)
    for _, bSeg in ipairs(list) do
      local s = segs[bSeg]
      if s and not (segs.hide and segs.hide(bSeg)) and dist2(s.wx, s.wy, s.wz, 110) then      -- hide: hier fehlt die Bahn gerade (Strecke 13)
        for _, slot in ipairs(s.boxSlots or G.ALL_BOX_SLOTS) do
          local back = (G.boxRespawn[bSeg * 10 + slot] or 0)
          if back <= now then
            local x, y, z, tx, _, tz = G.evalTrack3D((bSeg - 0.5) * G.SEG_LEN, G.LANES[slot], route)
            local d2 = dist2(x, y, z, 110)
            if d2 then
              -- Frisch nachgewachsene Boxen ploppen auf
              local u = min(1, (now - back) / 0.30)
              local pop = u + sin(u * pi) * 0.35
              r3d.mesh((d2 > FAR2) and M3.id.boxFar or M3.id.box, x, y + 1.25 + sin(now * 4 + bSeg + slot) * 0.16, z,
                       heading(tx, tz) + now * 1.6 + slot * 0.7, max(0.05, pop), 0.18)
            end
          end
        end
      end
    end
  end

  local function pushBoxes(now)
    pushBoxRow(now, G.boxSegs, G.segs)
    for _, rt in ipairs(G.ROUTES.list) do
      if rt.boxes and rt.open then pushBoxRow(now, rt.boxes, rt.segs, rt) end
    end
  end

  local TRAP_MESH = { bricks = "bricks", fake_box = "fakeBox", ice_patch = "ice", crab = "crab" }

  --- Hoehe und Neigung des Belags, auf dem ein Gegenstand liegt. Die Streckenlinie selbst liegt darunter, je Strecke anders tief.
  local lie = {}
  local function ground(it)
    lie.route = it.route
    return G.K3GROUND.at(lie, it.z, it.x)
  end

  local function pushTrapsAndShots(now, py)
    for _, tr in ipairs(G.traps) do
      local x, y, z, tx, _, tz = G.evalTrack3D(tr.z, tr.x, tr.route)
      if dist2(x, y, z, 75) and math.abs(y - py) < 10 then
        local h = heading(tx, tz)
        if tr.kind == "crab" or not tr.gy then tr.gy, tr.along, tr.across = ground(tr) end
        y = tr.gy
        if tr.kind == "fake_box" then
          -- dreht sich wie eine echte Box, nur ein bisschen zu aufgeregt
          r3d.mesh(M3.id.fakeBox, x, y + 0.85 + sin(now * 4) * 0.16, z, h + now * 2.2, 1.0, 0.18, sin(now * 13) * 0.05)
        elseif tr.kind == "crab" then
          r3d.mesh(M3.id.crab, x, y + math.abs(sin(now * 14)) * 0.12, z, h, 1.9, 0, sin(now * 14) * 0.12)
        else
          local turn = tr.z % 7
          local pitch, tilt = G.K3GROUND.tilt(tr.along, tr.across, turn)
          r3d.mesh(M3.id[TRAP_MESH[tr.kind] or "napf"], x, y, z, h + turn, tr.kind == "ice_patch" and 1.6 or 1.15, pitch, tilt)
        end
      end
    end
    for _, s in ipairs(G.yarns) do
      local x, y, z, tx, _, tz = G.evalTrack3D(s.z, s.x, s.route)
      if dist2(x, y, z, 75) and math.abs(y - py) < 10 then
        local big = (s.kind == "beachball")
        local hop = (s.kind == "soccer") and math.abs(sin(now * 10)) * 0.55 or big and math.abs(sin(now * 5)) * 1.4 or 0
        r3d.mesh(M3.id[s.kind or "yarn"] or M3.id.yarn, x, ground(s) + (big and 1.5 or 0.7) + hop, z, heading(tx, tz), big and 1.5 or 1.0, now * (big and 7 or 13))
      end
    end
    G.BEACH.pushMeshes(now, dist2)
    for _, sc in ipairs(G.stormCloudFx or {}) do
      local t = sc.target and G.racers[sc.target]
      if t then
        local x, y, z, tx, _, tz = G.evalTrack3D(t.z, t.x, t.route)
        if dist2(x, y, z, 90) then
          r3d.mesh(M3.id.cloud, x, y + 4.6 + sin(now * 7) * 0.12, z, heading(tx, tz), sc.zapped and 1.15 or 0.95)
        end
      end
    end
  end

  --- Dinge aus core/events.lua: Schatten als Vorwarnung, dann das Modell selbst.
  local function pushPosed(ob, name)
    local lane, state, up, size, shade = ob:pose()
    local x, y, z, tx, _, tz, rx, rz = G.evalTrack3D(ob.z, lane)
    if not dist2(x, y, z, 130) then return end
    if shade > 0.02 then r3d.mesh(M3.id.shade, x, y + 0.56, z, heading(tx, tz), shade * (ob.h or 1.6) * 0.75) end
    if size <= 0.02 then return end
    local h = heading(tx, tz) + pi + (ob.turnY or 0)
    if name == "slipper" then h = heading(rx, rz) end                     -- stapft quer ueber die Bahn
    local wobble = (state == "live") and 0 or sin((G.raceTime or 0) * 9 + ob.seg) * 0.18
    r3d.mesh(M3.id[name], x, y + 0.5 + up, z, h, size * (ob.h or 1.6), wobble, wobble * 0.6)
  end

  local function pushObstacles(now)
    for _, v in ipairs(G.vacuums) do if not v.away then
      local a = G.EVENTS.now(now) * 1.45 + v.phase
      local x, y, z, _, _, _, rx, rz = G.evalTrack3D(v.z, sin(a) * 0.72)
      if dist2(x, y, z, 120) then
        local dir = (cos(a) >= 0) and 1 or -1          -- schaut dahin, wohin er saugt
        r3d.mesh(M3.id.robo, x, y + 0.06, z, heading(rx * dir, rz * dir) + sin(now * 9) * 0.10, 1.15)
      end
    end end
    for _, ob in ipairs(G.dynObs) do
      local name = OBSTACLES[ob.kind]
      if ob.away then
        -- weggeschossen (core/shoot_off.lua)
      elseif ob.pose then
        if M3.id[name] then pushPosed(ob, name) end
      elseif M3.drawsObstacle(ob) then
        local sg = G.segs[ob.seg]
        if sg and not dist2(sg.wx, sg.wy, sg.wz, 130) then
          -- ausser Sicht
        elseif not name then
          M3.drawCritter(ob, now)
        else
          local lane = G.evalDynObsX(ob, now)
          local x, y, z, tx, _, tz, rx, rz = G.evalTrack3D(ob.z, lane)
          -- Bewegungsrichtung quer zur Bahn aus zwei Zeitpunkten, damit jedes Ding nach vorn schaut bzw. rollt
          local dir = (G.evalDynObsX(ob, now + 0.05) >= lane) and 1 or -1
          local side = heading((rx or 1) * dir, (rz or 0) * dir)
          if name == "beachball" or name == "yarn" then
            local r = (ob.h or 1.95) * 0.5
            local unit = (name == "yarn") and 0.72 or 0.98
            r3d.mesh(M3.id[name], x, y + r, z, heading(rx or 1, rz or 0), r / unit, lane * (sg and sg.hw or 6) / r)
          elseif name == "car" then
            r3d.mesh(M3.id.car, x, y + 0.05, z, side, 1.35)
          else
            r3d.mesh(M3.id[name], x, y + 0.08, z, side + sin(now * 6) * 0.06, ((ob.h or 1.6) / 1.6), 0, sin(now * 9) * 0.04)
          end
        end
      end
    end
  end

  -- Modell und Groesse eines weggeschossenen Dings; nil = Tier mit eigener Zeichenfunktion oder kein Modell
  local function flyingMesh(f)
    if f.sort == "trap" then return M3.id[TRAP_MESH[f.kind] or "napf"], f.kind == "crab" and 1.9 or 1.15 end
    if f.sort == "vac" then return M3.id.robo, 1.15 end
    if f.kind == "s15volley" then return M3.id.beachball, 1.25 end
    if f.kind == "s15enten" then return M3.id.entemama or M3.id.ducks, 1.55 end
    local name, h = OBSTACLES[f.kind], f.o.h
    if name == "beachball" or name == "yarn" then return M3.id[name], (h or 1.95) * 0.5 / (name == "yarn" and 0.72 or 0.98) end
    if name == "car" then return M3.id.car, 1.35 end
    return M3.id[name or ""], f.o.pose and (h or 1.6) or (h or 1.6) / 1.6
  end

  --- Fliegt `f` (core/shoot_off.lua) hier als Modell davon?
  function M3.flies(f)
    if not M3.on or f.sort == "ob" and not M3.drawsObstacle(f.o) then return false end
    local c = M3.CRITTERS[f.kind]
    return flyingMesh(f) ~= nil or f.sort == "ob" and c ~= nil and M3.id[c[1]] ~= nil
  end

  --- Weggeschossenes wirbelt im Bogen nach aussen davon, Zurueckkehrendes faellt von oben auf seinen Platz.
  local function pushFlying(now)
    for _, f in ipairs(G.SHOT.flying) do
      if M3.flies(f) then
        local u = f.t / (f.back and G.SHOT.LAND or G.SHOT.FLY)
        local z, x, up, spin, size = f.o.z, 0, 15 * (1 - u) ^ 2, 0, 1
        if f.back then x = G.SHOT.lane(f, now)
        else z, x, up, spin, size = (f.z + 1500 * u) % G.TRACK_LEN, f.x + f.side * 1.7 * u, 9 * sin(u * pi * 0.8), f.t * 11, 1 - 0.5 * u * u end
        local wx, wy, wz, tx, _, tz = G.evalTrack3D(z, x, f.route)
        if dist2(wx, wy, wz, 130) then
          local id, scale = flyingMesh(f)
          if id then r3d.mesh(id, wx, wy + 0.5 + up, wz, heading(tx, tz) + spin * 0.6, scale * size, spin, 0)
          else
            local c = M3.CRITTERS[f.kind]
            c[3](f.o, wx, wy + 0.45 + up, wz, heading(tx, tz) + pi + spin, (f.o.h or c[2]) * size, now, x * 6)
          end
        end
      end
    end
  end

  local function pushTreats(now)
    local list = G.GOLD_TREATS and G.GOLD_TREATS[G.trackIdx]
    if not (list and G.PROG) then return end
    for slot, d in ipairs(list) do
      if not G.PROG.isTreatCollected(G.trackIdx, slot) then
        local x, y, z = G.evalTrack3D((d.segFrac or 0.25) * G.TRACK_LEN, d.x or 0)
        if dist2(x, y, z, 150) then
          r3d.mesh(M3.id.treat, x, y + (d.yOff or 1.2) + 1.0 + sin(now * 5.2 + slot * 1.9) * 0.35, z, now * 2.4 + slot, 1.15)
        end
      end
    end
  end

  --- Alle beweglichen 3D-Objekte fuer das naechste r3d.render() vormerken.
  function M3.pushWorld(now, cx, cy, cz, yaw, py)
    if not M3.on then return end
    G.FOLK.push(now, cx, cy, cz, yaw)
    camX, camY, camZ, fx, fz = cx, cy, cz, sin(yaw), cos(yaw)
    pushTrapsAndShots(now, py)
    pushObstacles(now)
    pushFlying(now)
    pushTreats(now)
    local tMeta = G.TRACKS[G.trackIdx]
    if tMeta and tMeta.pushMeshes then tMeta.pushMeshes(now, dist2, cx, cy, cz) end
    G.ROUTES.pushGates()
    G.EVENTS.pushMeshes(dist2)
    pushBoxes(now)
  end
end
