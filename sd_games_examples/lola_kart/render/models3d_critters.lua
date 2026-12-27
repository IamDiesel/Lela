-- 3D-Modelle fuer alles, was ueber die Strecken laeuft, rollt oder fliegt (Erweiterung von models3d.lua).
--
-- Masse: Hoehe 1, Boden bei y = 0, Blickrichtung +z. Gezeichnet wird mit der Hindernis-Hoehe als Massstab.
-- Jede Art hat in M3.CRITTERS eine kleine Zeichenfunktion, die ihre Bewegung beisteuert (huepfen, flattern,
-- rollen, laufen). Neue Art: Modell in defineCritters() bauen und unten eine Zeichenfunktion eintragen.
-- Wer es sparsamer mag, stellt in den Optionen HINDERNISSE auf 2D, dann malt der Sprite-Renderer sie.
return function(G)
  local sin, cos, floor, abs, pi, sqrt = math.sin, math.cos, math.floor, math.abs, math.pi, math.sqrt
  local C, M3 = G.C, G.M3
  local B = M3.Builder

  -- ===== Zusaetzliche Bausteine =====

  --- Rohr mit n Seiten von A (Radius ra) nach B (Radius rb): Beine, Arme, Stiele. capA/capB = Deckelfarben.
  function B:limb(ax, ay, az, ra, bx, by, bz, rb, col, n, capA, capB)
    n = n or 4
    local dx, dy, dz = bx - ax, by - ay, bz - az
    local l = sqrt(dx * dx + dy * dy + dz * dz)
    dx, dy, dz = dx / l, dy / l, dz / l
    -- zwei Richtungen quer zur Achse
    local hx, hy, hz = 0, 1, 0
    if abs(dy) > 0.9 then hx, hy = 1, 0 end
    local ux, uy, uz = hy * dz - hz * dy, hz * dx - hx * dz, hx * dy - hy * dx
    l = sqrt(ux * ux + uy * uy + uz * uz); ux, uy, uz = ux / l, uy / l, uz / l
    local vx, vy, vz = dy * uz - dz * uy, dz * ux - dx * uz, dx * uy - dy * ux
    local a, b = {}, {}
    for i = 1, n do
      local t = (i - 0.5) * 2 * pi / n
      local c, s = cos(t), sin(t)
      a[i] = self:vert(ax + (ux * c + vx * s) * ra, ay + (uy * c + vy * s) * ra, az + (uz * c + vz * s) * ra)
      b[i] = self:vert(bx + (ux * c + vx * s) * rb, by + (uy * c + vy * s) * rb, bz + (uz * c + vz * s) * rb)
    end
    local mx, my, mz = (ax + bx) / 2, (ay + by) / 2, (az + bz) / 2
    for i = 1, n do
      local j = i % n + 1
      self:face(mx, my, mz, col, a[i], a[j], b[j], b[i])
    end
    local function cap(r, c)
      for i = 2, n - 1, 2 do self:face(mx, my, mz, c, r[1], r[i], r[i + 1], (i + 2 <= n) and r[i + 2] or nil) end
    end
    if capA then cap(a, capA) end
    if capB then cap(b, capB) end
    return self
  end

  --- Duenner Reifen um (x,y,z), von beiden Seiten sichtbar. axis = Achse, um die er laeuft ("x", "y" oder "z").
  function B:hoop(x, y, z, r, w, axis, n, col)
    local p, q = {}, {}
    for i = 1, n do
      local t = i * 2 * pi / n
      local c, s = cos(t) * r, sin(t) * r
      if axis == "x" then p[i], q[i] = self:vert(x - w, y + s, z + c), self:vert(x + w, y + s, z + c)
      elseif axis == "y" then p[i], q[i] = self:vert(x + c, y - w, z + s), self:vert(x + c, y + w, z + s)
      else p[i], q[i] = self:vert(x + c, y + s, z - w), self:vert(x + c, y + s, z + w) end
    end
    local v = self.v
    for i = 1, n do
      local j = i % n + 1
      self:face(x, y, z, col, p[i], p[j], q[j], q[i])
      -- Rueckseite: der "innere" Punkt liegt diesmal aussen
      local k = p[i] * 3
      self:face(2 * v[k - 2] - x, 2 * v[k - 1] - y, 2 * v[k] - z, col, p[i], p[j], q[j], q[i])
    end
    return self
  end

  --- Augenpaar: weisse Kloetzchen mit Pupille, schaut nach +z.
  function B:eyes(dx, y, z, s, white, black)
    for _, k in ipairs({ -1, 1 }) do
      self:box(k * dx - s, y - s, z - s, k * dx + s, y + s, z + s * 0.6, white)
      self:box(k * dx - s * 0.5, y - s * 0.6, z + s * 0.5, k * dx + s * 0.5, y + s * 0.6, z + s * 0.9, black)
    end
    return self
  end

  -- ===== Modelle =====

  local rgb = gfx.rgb

  local function hoofed(m, col, hoof, w, zf, zb, top, r)   -- vier Beine mit Hufen
    for _, sx in ipairs({ -w, w }) do
      for _, z in ipairs({ zf, zb }) do
        m:limb(sx, top, z, r, sx, 0.06, z, r * 0.8, col):limb(sx, 0.07, z, r * 0.95, sx, 0, z, r, hoof)
      end
    end
    return m
  end

  local function reindeer(new)
    local br, brDk, bone, dark = rgb(136, 86, 52), rgb(108, 66, 40), rgb(232, 206, 160), rgb(44, 32, 30)
    local m = new():ball(0, 0.46, -0.06, 0.15, 7, 4, function(k) return (k >= 4) and rgb(206, 166, 124) or br end, 1.0, 1.9)
    hoofed(m, brDk, dark, 0.075, 0.13, -0.25, 0.42, 0.028)
    m:limb(0, 0.50, 0.14, 0.085, 0, 0.74, 0.27, 0.055, br, 5)
    m:limb(0, 0.60, 0.20, 0.086, 0, 0.66, 0.23, 0.080, C.red, 6, C.red, C.red)
    m:ball(0, 0.77, 0.32, 0.075, 6, 4, br, 0.95, 1.5):ball(0, 0.75, 0.43, 0.030, 5, 3, C.red)
    m:eyes(0.045, 0.80, 0.375, 0.014, C.white, dark):ball(0, 0.52, -0.35, 0.045, 5, 3, C.white)
    for _, k in ipairs({ -1, 1 }) do
      m:limb(k * 0.05, 0.80, 0.27, 0.022, k * 0.13, 0.84, 0.25, 0.006, brDk)
      m:limb(k * 0.025, 0.82, 0.27, 0.012, k * 0.11, 0.96, 0.22, 0.009, bone, 3)
      m:limb(k * 0.075, 0.90, 0.24, 0.009, k * 0.07, 0.99, 0.30, 0.004, bone, 3)
      m:limb(k * 0.11, 0.96, 0.22, 0.009, k * 0.17, 1.00, 0.25, 0.004, bone, 3)
    end
    return m
  end

  local function defineTrackAnimals(def, new)
    local dark = rgb(40, 40, 50)
    -- Schaefchen
    local wool, woolDk, face = rgb(252, 246, 232), rgb(230, 220, 200), rgb(92, 82, 92)
    local sh = new():ball(0, 0.56, -0.06, 0.35, 8, 5, function(k, i) return ((i + k) % 2 == 0) and wool or woolDk end, 0.88, 1.25)
    hoofed(sh, face, dark, 0.17, 0.18, -0.28, 0.34, 0.055)
    sh:ball(0, 0.70, 0.44, 0.16, 6, 4, face, 1.05, 1.15):ball(0, 0.86, 0.36, 0.15, 6, 3, wool, 0.8)
    sh:limb(-0.12, 0.76, 0.40, 0.05, -0.30, 0.70, 0.38, 0.02, face):limb(0.12, 0.76, 0.40, 0.05, 0.30, 0.70, 0.38, 0.02, face)
    sh:eyes(0.075, 0.75, 0.58, 0.032, C.white, dark):ball(0, 0.62, -0.52, 0.09, 5, 3, wool)
    def("sheep", sh)
    def("reindeer", reindeer(new))
    -- Aufziehmaus: Schluessel obendrauf, rosa Ohren und Schwanz
    local gr, grDk, pink = rgb(160, 158, 170), rgb(136, 134, 148), rgb(246, 158, 176)
    local ms = new():ball(0, 0.36, -0.05, 0.34, 8, 4, function(_, i) return (i % 2 == 0) and gr or grDk end, 0.95, 1.5)
    ms:ball(-0.24, 0.72, 0.24, 0.17, 6, 3, pink, 1, 0.35):ball(0.24, 0.72, 0.24, 0.17, 6, 3, pink, 1, 0.35)
    ms:eyes(0.12, 0.48, 0.40, 0.042, C.white, dark):ball(0, 0.36, 0.48, 0.055, 5, 3, pink)
    ms:limb(0, 0.30, -0.50, 0.035, 0, 0.44, -0.78, 0.025, pink):limb(0, 0.44, -0.78, 0.025, 0, 0.74, -0.86, 0.015, pink)
    ms:limb(0, 0.66, -0.12, 0.03, 0, 0.82, -0.12, 0.03, C.gold):hoop(-0.10, 0.90, -0.12, 0.09, 0.03, "z", 6, C.gold):hoop(0.10, 0.90, -0.12, 0.09, 0.03, "z", 6, C.gold)
    def("mouse", ms)
    -- Regenwurm in Wellen, Goldfisch
    local wm, wa, wb = new(), rgb(250, 142, 150), rgb(232, 112, 126)
    for k = 0, 4 do wm:ball(0, 0.26 + 0.24 * abs(sin(k * 1.4)), (k - 2) * 0.40, 0.25, 6, 3, (k % 2 == 0) and wa or wb, 1, 1.1) end
    wm:eyes(0.10, 0.56, 1.02, 0.05, C.white, dark)
    def("worm", wm)
    local go, goDk = rgb(255, 150, 40), rgb(236, 112, 22)
    local fi = new():ball(0, 0.5, 0.05, 0.32, 7, 5, function(k) return (k % 2 == 0) and go or goDk end, 1.05, 1.7)
    fi:limb(0, 0.5, -0.42, 0.06, 0, 0.88, -0.86, 0.02, goDk):limb(0, 0.5, -0.42, 0.06, 0, 0.12, -0.86, 0.02, goDk)
    fi:limb(0, 0.78, 0.05, 0.07, 0, 1.0, -0.18, 0.02, goDk):eyes(0.20, 0.58, 0.40, 0.05, C.white, dark)
    def("goldfish", fi)
  end

  local function defineMachines(def, new)
    local dark = rgb(40, 44, 54)
    local function wheel(m, x, y, z, r, w) m:limb(x - w, y, z, r, x + w, y, z, r, dark, 8, rgb(150, 156, 168), rgb(150, 156, 168)) end
    -- Maeh-Roboter: gruene Haube, wache Augen
    local g1, g2 = rgb(76, 186, 88), rgb(48, 146, 66)
    local mo = new():box(-0.62, 0.14, -0.86, 0.62, 0.40, 0.80, dark, rgb(60, 66, 78))
    mo:ball(0, 0.40, 0.0, 0.62, 8, 4, function(k, i) return ((i + k) % 4 == 0) and g2 or g1 end, 0.90, 1.45)
    mo:box(-0.46, 0.30, 0.76, 0.46, 0.46, 0.90, g2):eyes(0.20, 0.62, 0.66, 0.10, C.white, dark)
    wheel(mo, -0.64, 0.30, -0.46, 0.30, 0.10); wheel(mo, 0.64, 0.30, -0.46, 0.30, 0.10)
    wheel(mo, -0.60, 0.18, 0.56, 0.18, 0.08); wheel(mo, 0.60, 0.18, 0.56, 0.18, 0.08)
    def("mower", mo)
    -- Putz-Roboter: gelber Kasten, Schiebegriff, zwei Drehbuersten vorn
    local y1, y2, br = rgb(255, 196, 40), rgb(226, 156, 20), rgb(150, 96, 56)
    local cl = new():box(-0.32, 0.12, -0.42, 0.32, 0.62, 0.36, y1, y2):box(-0.27, 0.62, -0.36, 0.27, 0.72, 0.20, dark, rgb(82, 88, 102))
    cl:box(-0.33, 0.22, -0.43, 0.33, 0.28, 0.37, dark):box(-0.12, 0.34, 0.35, 0.12, 0.44, 0.39, dark)
    cl:eyes(0.12, 0.56, 0.37, 0.085, C.white, dark)
    cl:limb(-0.26, 0.60, -0.40, 0.025, -0.26, 0.98, -0.58, 0.025, dark):limb(0.26, 0.60, -0.40, 0.025, 0.26, 0.98, -0.58, 0.025, dark)
    cl:limb(-0.28, 0.98, -0.58, 0.035, 0.28, 0.98, -0.58, 0.035, dark)
    for _, k in ipairs({ -1, 1 }) do
      cl:prism(7, k * 0.22, 0.44, 0, 0.22, 0.13, 0.13, function(i) return (i % 2 == 0) and br or rgb(180, 124, 78) end, dark)
      wheel(cl, k * 0.33, 0.14, -0.26, 0.14, 0.05)
    end
    def("cleaner", cl)
    -- Dobby: heller Saugroboter mit grossen Augen und Fledermausohren
    local db = new():prism(12, 0, 0, 0.08, 0.80, 0.34, 0.80, dark):prism(12, 0, 0, 0.34, 0.80, 0.52, 0.68, rgb(226, 236, 246), C.white)
    db:prism(8, 0, -0.12, 0.52, 0.30, 0.60, 0.24, C.padCyan, rgb(170, 230, 250))
    for _, k in ipairs({ -1, 1 }) do
      db:ball(k * 0.24, 0.66, 0.40, 0.17, 7, 4, C.white):ball(k * 0.23, 0.67, 0.53, 0.075, 5, 3, dark)
      db:limb(k * 0.62, 0.50, 0.05, 0.20, k * 1.12, 0.98, -0.10, 0.02, rgb(214, 150, 118), 4)
      db:limb(k * 0.64, 0.52, 0.12, 0.13, k * 1.02, 0.90, -0.02, 0.02, rgb(250, 196, 176), 3)
    end
    db:box(-0.16, 0.36, 0.78, 0.16, 0.42, 0.84, C.red)
    def("dobbybot", db)
    -- Rodler: Katze mit Pudelmuetze auf dem Holzschlitten; Schlitten des Weihnachtsboten
    local wood, woodDk = rgb(196, 134, 74), rgb(150, 96, 50)
    local ro = new():box(-0.34, 0.20, -0.62, 0.34, 0.27, 0.56, wood, rgb(222, 164, 100))
    for _, k in ipairs({ -1, 1 }) do
      ro:box(k * 0.30 - 0.03, 0.0, -0.66, k * 0.30 + 0.03, 0.06, 0.62, woodDk):limb(k * 0.30, 0.03, 0.60, 0.035, k * 0.30, 0.26, 0.80, 0.03, woodDk)
      ro:box(k * 0.30 - 0.03, 0.06, -0.40, k * 0.30 + 0.03, 0.20, -0.32, woodDk):box(k * 0.30 - 0.03, 0.06, 0.28, k * 0.30 + 0.03, 0.20, 0.36, woodDk)
      ro:limb(k * 0.17, 0.32, -0.10, 0.08, k * 0.17, 0.32, 0.46, 0.06, C.blue, 5, C.blue, dark)
      ro:limb(k * 0.20, 0.55, -0.15, 0.06, k * 0.22, 0.42, 0.28, 0.045, C.red, 4, C.red, C.white)
      ro:prism(3, k * 0.11, -0.12, 0.88, 0.06, 0.96, 0.02, rgb(246, 170, 90))
    end
    ro:ball(0, 0.46, -0.18, 0.21, 7, 4, C.red, 1.1):ball(0, 0.76, -0.10, 0.17, 7, 4, rgb(246, 170, 90))
    ro:prism(7, 0, -0.12, 0.82, 0.175, 0.89, 0.16, C.white):prism(7, 0, -0.12, 0.89, 0.15, 1.02, 0.03, C.green, C.green):ball(0, 1.03, -0.12, 0.05, 5, 3, C.white)
    ro:eyes(0.07, 0.78, 0.06, 0.028, C.white, dark):box(-0.02, 0.70, 0.05, 0.02, 0.74, 0.09, C.pink)
    def("rodler", ro)
    local sl, red, gold = new(), rgb(224, 48, 56), C.gold
    sl:box(-0.36, 0.22, -0.62, 0.36, 0.30, 0.50, red, rgb(170, 30, 40)):box(-0.36, 0.30, -0.66, 0.36, 0.78, -0.56, red, gold)
    sl:box(-0.40, 0.30, -0.62, -0.34, 0.56, 0.44, red, gold):box(0.34, 0.30, -0.62, 0.40, 0.56, 0.44, red, gold):box(-0.36, 0.30, 0.44, 0.36, 0.66, 0.52, red, gold)
    for _, k in ipairs({ -1, 1 }) do
      sl:limb(k * 0.32, 0.03, -0.70, 0.03, k * 0.32, 0.03, 0.60, 0.03, gold):limb(k * 0.32, 0.03, 0.60, 0.03, k * 0.32, 0.30, 0.84, 0.03, gold)
      sl:limb(k * 0.32, 0.03, -0.35, 0.02, k * 0.32, 0.24, -0.35, 0.02, gold):limb(k * 0.32, 0.03, 0.30, 0.02, k * 0.32, 0.24, 0.30, 0.02, gold)
    end
    sl:ball(-0.06, 0.62, -0.36, 0.25, 7, 4, rgb(150, 100, 60)):box(0.10, 0.60, -0.50, 0.30, 0.86, -0.28, C.green, C.red)
    sl:ball(0, 0.52, 0.08, 0.19, 7, 4, red, 1.15):ball(0, 0.80, 0.10, 0.14, 7, 4, rgb(150, 150, 164)):eyes(0.06, 0.82, 0.22, 0.024, C.white, dark)
    sl:prism(7, 0, 0.08, 0.86, 0.14, 0.91, 0.13, C.white):prism(7, 0, 0.08, 0.91, 0.12, 1.08, 0.02, red, red):ball(0, 1.08, 0.08, 0.045, 5, 3, C.white)
    def("sleigh", sl)
  end

  local function definePractice(def, new)
    local dark = rgb(40, 40, 50)
    -- Hamster, dazu die Laufkugel als eigenes Modell (sie rollt, er laeuft)
    local h1, h2, cream = rgb(232, 168, 96), rgb(214, 144, 74), rgb(255, 236, 206)
    local hm = new():ball(0, 0.42, -0.02, 0.22, 7, 5, function(k, i) return (i == 7 or i == 1) and cream or ((k % 2 == 0) and h1 or h2) end, 1.0, 1.2)
    hm:ball(0, 0.60, 0.13, 0.17, 7, 4, function(k) return (k >= 3) and cream or h1 end)
    hm:ball(-0.12, 0.75, 0.08, 0.06, 5, 3, h2):ball(0.12, 0.75, 0.08, 0.06, 5, 3, h2)
    hm:eyes(0.07, 0.64, 0.27, 0.026, dark, C.white):ball(0, 0.59, 0.31, 0.025, 4, 3, C.pink)
    hm:limb(-0.10, 0.28, 0.08, 0.045, -0.10, 0.17, 0.16, 0.035, cream):limb(0.10, 0.28, 0.08, 0.045, 0.10, 0.17, 0.16, 0.035, cream)
    def("hamster", hm)
    local ba = rgb(120, 206, 246)
    def("hamsterball", new():hoop(0, 0, 0, 0.5, 0.030, "x", 12, ba):hoop(-0.28, 0, 0, 0.41, 0.022, "x", 10, C.white)
      :hoop(0.28, 0, 0, 0.41, 0.022, "x", 10, C.white):hoop(0, 0, 0, 0.5, 0.022, "y", 12, ba):hoop(0, 0, 0, 0.5, 0.022, "z", 12, ba))
    -- Papagei: Ursprung an den Schultern, die Fluegel sind eigene Modelle und schlagen
    local pr, prDk = rgb(232, 48, 52), rgb(196, 30, 42)
    local pa = new():ball(0, 0, 0, 0.17, 7, 5, function(k) return (k % 2 == 0) and pr or prDk end, 1.0, 1.7)
    pa:ball(0, 0.14, 0.27, 0.13, 7, 4, pr):ball(-0.09, 0.15, 0.31, 0.055, 5, 3, C.white):ball(0.09, 0.15, 0.31, 0.055, 5, 3, C.white)
    pa:box(-0.13, 0.13, 0.33, -0.10, 0.17, 0.36, dark):box(0.10, 0.13, 0.33, 0.13, 0.17, 0.36, dark)
    pa:limb(0, 0.14, 0.38, 0.06, 0, 0.05, 0.49, 0.015, rgb(250, 226, 180), 5):limb(0, 0.24, 0.24, 0.04, 0, 0.36, 0.14, 0.01, C.amber)
    pa:limb(-0.04, -0.04, -0.24, 0.07, -0.08, -0.16, -0.66, 0.03, C.blue):limb(0.04, -0.04, -0.24, 0.07, 0.08, -0.16, -0.66, 0.03, pr)
    def("parrot", pa)
    for _, k in ipairs({ -1, 1 }) do
      local w = new():box(k > 0 and 0.10 or -0.40, -0.02, -0.16, k > 0 and 0.40 or -0.10, 0.03, 0.18, pr, pr)
      w:box(k > 0 and 0.40 or -0.58, -0.02, -0.20, k > 0 and 0.58 or -0.40, 0.03, 0.12, C.amber)
      w:box(k > 0 and 0.58 or -0.80, -0.02, -0.26, k > 0 and 0.80 or -0.58, 0.03, 0.04, C.blue)
      def((k > 0) and "wingR" or "wingL", w)
    end
    -- Schildkroete mit Vorfahrtschild auf dem Panzer
    local s1, s2, skin = rgb(96, 142, 56), rgb(66, 110, 44), rgb(150, 194, 92)
    local tu = new():prism(9, 0, -0.05, 0.14, 0.50, 0.22, 0.52, rgb(206, 190, 120)):ball(0, 0.20, -0.05, 0.47, 9, 5, function(k, i) return ((i + k) % 2 == 0) and s1 or s2 end, 0.80)
    tu:limb(0, 0.24, 0.36, 0.09, 0, 0.42, 0.60, 0.08, skin, 5):ball(0, 0.46, 0.66, 0.14, 7, 4, skin, 0.95, 1.1):eyes(0.075, 0.52, 0.77, 0.032, C.white, dark)
    for _, p in ipairs({ { -0.38, 0.28 }, { 0.38, 0.28 }, { -0.38, -0.36 }, { 0.38, -0.36 } }) do
      tu:limb(p[1] * 0.8, 0.20, p[2], 0.10, p[1] * 1.1, 0.0, p[2] * 1.15, 0.09, skin, 5)
    end
    tu:limb(0, 0.18, -0.50, 0.05, 0, 0.12, -0.70, 0.01, skin):limb(0, 0.50, -0.10, 0.018, 0, 0.78, -0.10, 0.018, C.white, 3)
    local function diamond(y, z, r, c)
      local a, b, cc, d = tu:vert(0, y + r, z), tu:vert(r, y, z), tu:vert(0, y - r, z), tu:vert(-r, y, z)
      tu:face(0, y, z - 1, c, a, b, cc, d); tu:face(0, y, z + 1, c, a, b, cc, d)
    end
    diamond(0.90, -0.10, 0.17, C.white); diamond(0.90, -0.075, 0.12, C.amber); diamond(0.90, -0.125, 0.12, C.amber)
    def("turtle", tu)
    -- Riesen-Thermometer: Glasrohr, roter Fuehler unten, Quecksilber und Striche auf beiden Seiten
    local glass, frost = rgb(240, 246, 252), rgb(206, 220, 236)
    local th = new():prism(8, 0, 0, 0.10, 0.095, 0.93, 0.085, function(i) return (i % 2 == 0) and glass or frost end, C.white):ball(0, 0.94, 0, 0.085, 8, 4, glass)
    th:ball(0, 0.10, 0, 0.14, 8, 5, function(k, i) return ((i + k) % 3 == 0) and rgb(255, 120, 120) or C.red end)
    for _, k in ipairs({ -1, 1 }) do
      local z0, z1 = k * 0.075, k * 0.105
      th:box(-0.028, 0.16, math.min(z0, z1), 0.028, 0.70, math.max(z0, z1), C.red)
      for t = 0, 5 do th:box(0.036, 0.34 + t * 0.09, math.min(z0, z1), 0.070, 0.355 + t * 0.09, math.max(z0, z1) * 0.96, dark) end
    end
    def("thermo", th)
    -- Dr. Pfote mit Kescher: Oberkoerper; das Bein ist ein eigenes Modell (Ursprung an der Huefte)
    local sk, hair, teal, coat, coatDk = rgb(252, 214, 180), rgb(122, 74, 48), rgb(96, 190, 170), rgb(250, 252, 255), rgb(220, 228, 238)
    local dr = new():prism(8, 0, 0, 0.26, 0.125, 0.60, 0.085, function(i) return (i == 8 or i == 1) and teal or ((i % 2 == 0) and coat or coatDk) end, coat, coatDk)
    dr:limb(0, 0.60, 0, 0.03, 0, 0.66, 0.01, 0.03, sk, 5)
    dr:ball(0, 0.77, 0.02, 0.135, 8, 5, function(k, i) return (k <= 2 or (i >= 2 and i <= 6)) and hair or sk end, 1.0)
    dr:ball(0, 0.94, -0.03, 0.065, 6, 4, hair):ball(-0.115, 0.74, 0.02, 0.028, 4, 3, sk):ball(0.115, 0.74, 0.02, 0.028, 4, 3, sk)
    dr:eyes(0.05, 0.77, 0.145, 0.020, C.white, dark):hoop(-0.05, 0.77, 0.17, 0.036, 0.006, "z", 8, rgb(90, 56, 40)):hoop(0.05, 0.77, 0.17, 0.036, 0.006, "z", 8, rgb(90, 56, 40))
    dr:box(-0.03, 0.695, 0.135, 0.03, 0.710, 0.152, C.red)
    dr:hoop(0, 0.58, 0.03, 0.075, 0.008, "y", 8, dark):limb(0, 0.57, 0.10, 0.008, 0.02, 0.46, 0.115, 0.012, rgb(150, 160, 176))
    dr:limb(-0.09, 0.57, 0, 0.042, -0.17, 0.44, 0.10, 0.034, coat, 5):limb(-0.17, 0.44, 0.10, 0.026, -0.18, 0.40, 0.15, 0.024, sk, 5, sk, sk)
    dr:limb(0.09, 0.57, 0, 0.042, 0.19, 0.52, 0.12, 0.034, coat, 5):limb(0.19, 0.52, 0.12, 0.026, 0.20, 0.52, 0.17, 0.024, sk, 5, sk, sk)
    dr:limb(0.20, 0.36, 0.13, 0.013, 0.20, 0.92, 0.27, 0.013, C.amber, 5)
    -- Kescherring und Netz
    local net = rgb(246, 150, 196)
    dr:hoop(0.20, 1.02, 0.29, 0.12, 0.012, "z", 10, C.amber):hoop(0.20, 1.01, 0.23, 0.095, 0.006, "z", 8, net):hoop(0.20, 1.00, 0.17, 0.06, 0.006, "z", 6, net)
    for t = 0, 5 do
      local a = t * pi / 3
      dr:limb(0.20 + cos(a) * 0.12, 1.02 + sin(a) * 0.12, 0.29, 0.006, 0.20, 0.99, 0.12, 0.006, net, 3)
    end
    def("vet", dr)
    def("vetLeg", new():limb(0, 0, 0, 0.055, 0, -0.24, 0, 0.042, teal, 5):box(-0.042, -0.29, -0.05, 0.042, -0.23, 0.10, C.white, rgb(200, 210, 224)))
    -- Umgekippter Wassernapf mit Pfuetze, Putzeimer mit Schaum
    local b1, b2, wa = rgb(72, 160, 232), rgb(40, 118, 196), rgb(150, 212, 246)
    local bo = new():prism(9, 0.10, 0.45, 0, 0.72, 0.03, 0.66, wa, rgb(186, 230, 252)):prism(7, 0.70, 0.95, 0, 0.26, 0.03, 0.22, wa, rgb(186, 230, 252))
    bo:limb(0, 0.46, -0.42, 0.34, 0, 0.44, 0.02, 0.48, b1, 9, b2):limb(0, 0.44, 0.00, 0.485, 0, 0.44, 0.06, 0.485, rgb(120, 196, 250), 9)
    bo:limb(0, 0.44, 0.03, 0.42, 0, 0.44, 0.04, 0.42, wa, 9, nil, rgb(120, 190, 238)):limb(0, 0.30, 0.04, 0.16, 0.05, 0.02, 0.40, 0.22, wa, 5)
    def("bowl", bo)
    local bu = new():prism(10, 0, 0, 0, 0.26, 0.60, 0.36, function(i) return (i % 2 == 0) and b1 or b2 end, nil, b2):prism(10, 0, 0, 0.58, 0.385, 0.64, 0.385, rgb(120, 196, 250), wa)
    bu:ball(-0.12, 0.64, 0.06, 0.19, 6, 3, C.white):ball(0.14, 0.64, -0.08, 0.17, 6, 3, rgb(226, 244, 255)):ball(0.02, 0.70, 0.12, 0.13, 6, 3, C.white)
    bu:limb(0.10, 0.50, 0.0, 0.035, 0.34, 1.20, -0.10, 0.035, rgb(196, 134, 74), 5, nil, rgb(222, 164, 100))
    for k = 0, 4 do   -- Buegel haengt vorn herunter
      local a, b = pi * k / 5, pi * (k + 1) / 5
      bu:limb(cos(a) * 0.40, 0.58 - sin(a) * 0.22, sin(a) * 0.36, 0.014, cos(b) * 0.40, 0.58 - sin(b) * 0.22, sin(b) * 0.36, 0.014, rgb(206, 214, 226), 3)
    end
    def("bucket", bu)
    -- Neugierige Katzenpfote: Ursprung an den Krallen, der Arm reicht nach -z zurueck in die Transportbox
    for name, c in pairs({ pawGrey = { rgb(160, 156, 164), rgb(118, 114, 126) }, pawRed = { rgb(246, 168, 90), rgb(218, 126, 54) } }) do
      local p = new()
      for k = 0, 4 do p:limb(0, 0, -0.50 - k * 0.9, 0.30, 0, 0, -1.4 - k * 0.9, 0.30, (k % 2 == 0) and c[1] or c[2], 6) end
      p:ball(0, 0, -0.42, 0.42, 8, 5, c[1], 0.85, 1.0):ball(0, -0.10, -0.12, 0.15, 6, 3, C.pink)
      for t = -1, 1 do p:ball(t * 0.24, 0.12 - abs(t) * 0.06, -0.12, 0.13, 6, 3, C.white):limb(t * 0.24, 0.10 - abs(t) * 0.06, -0.02, 0.035, t * 0.27, 0.02, 0.12, 0.004, dark, 3) end
      def(name, p)
    end
  end

  --- Leuchtziffern der Waage: Hoehe 1, Breite 0.56, schauen nach +z.
  local SEGMENTS = {                               -- oben, oben rechts, unten rechts, unten, unten links, oben links, Mitte
    [0] = "1111110", "0110000", "1101101", "1111001", "0110011", "1011011", "1011111", "1110000", "1111111", "1111011" }
  local function defineDigits(def, new)
    local on, w = rgb(120, 255, 160), 0.13
    local bars = { { 0, 1 - w, 0.56, 1 }, { 0.56 - w, 0.5, 0.56, 1 }, { 0.56 - w, 0, 0.56, 0.5 }, { 0, 0, 0.56, w },
                   { 0, 0, w, 0.5 }, { 0, 0.5, w, 1 }, { 0, 0.5 - w / 2, 0.56, 0.5 + w / 2 } }
    local function flat(m, r)   -- u laeuft aus Sicht des Lesers nach rechts, das ist im Modell -x
      local a, b, c, d = m:vert(-r[1], r[2], 0), m:vert(-r[3], r[2], 0), m:vert(-r[3], r[4], 0), m:vert(-r[1], r[4], 0)
      m:face(-0.3, 0.5, -1, on, a, b, c, d)
    end
    for n = 0, 9 do
      local m = new()
      for k = 1, 7 do if SEGMENTS[n]:sub(k, k) == "1" then flat(m, bars[k]) end end
      def("digit" .. n, m)
    end
    local m = new(); flat(m, { 0, 0, w, w }); def("digitDot", m)
  end

  --- Alle Modelle anlegen (aus M3.init). def(name, mesh) speichert, new() beginnt ein Modell.
  function M3.defineCritters(def, new)
    defineTrackAnimals(def, new)
    defineMachines(def, new)
    definePractice(def, new)
    defineDigits(def, new)
  end

  -- ===== Zeichnen =====
  -- fn(ob, x, y, z, yaw, h, now, sway): Boden (x,y,z), Blickrichtung, Hoehe, Zeit, Querlage in Welteinheiten

  local function plain(name, bob, tilt)
    return function(_, x, y, z, yaw, h, now)
      r3d.mesh(M3.id[name], x, y + abs(sin(now * 7)) * (bob or 0) * h, z, yaw, h, 0, sin(now * 9) * (tilt or 0))
    end
  end

  M3.CRITTERS = {
    sheep     = { "sheep",    1.75, plain("sheep", 0.22, 0.05) },
    sheepJump = { "sheep",    1.75, plain("sheep", 0.22, 0.05) },
    reindeer  = { "reindeer", 3.0,  plain("reindeer", 0.05, 0.02) },
    rodler    = { "rodler",   1.7,  plain("rodler", 0.02, 0.07) },
    mower     = { "mower",    1.75, plain("mower", 0.02, 0.02) },
    smCleaner = { "cleaner",  1.85, plain("cleaner", 0.01, 0.03) },
    dobby     = { "dobbybot", 3.2,  plain("dobbybot", 0.01, 0.03) },
    turtle    = { "turtle",   3.0,  plain("turtle", 0.02, 0.04) },
    bowl      = { "bowl",     2.4,  function(_, x, y, z, _, h) r3d.mesh(M3.id.bowl, x, y, z, 0.6, h) end },
    bucket    = { "bucket",   3.0,  function(_, x, y, z, yaw, h, now)
      r3d.mesh(M3.id.bucket, x, y, z, yaw + sin(now * 2) * 0.6, h * 0.84, sin(now * 5) * 0.10, sin(now * 6.3) * 0.10)
    end },
    snowball  = { "snowball", 1.15, function(_, x, y, z, yaw, h, _, sway)
      r3d.mesh(M3.id.snowball, x, y + h * 0.5, z, yaw, h * 0.5 / 0.62, abs(sway) / (h * 0.5))
    end },
    thermo    = { "thermo",   12.0, function(_, x, y, z, yaw, h, now)
      r3d.mesh(M3.id.thermo, x, y, z, yaw + pi / 2, h, 0, sin(now * 3) * 0.10)
    end },
    hamster   = { "hamster",  2.8,  function(ob, x, y, z, yaw, h, now)
      r3d.mesh(M3.id.hamster, x, y + abs(sin(now * 12)) * 0.04 * h, z, yaw, h)
      r3d.mesh(M3.id.hamsterball, x, y + h * 0.5, z, yaw, h, now * (ob.vz and 7 or 4))
    end },
    parrot    = { "parrot",   3.2,  function(_, x, y, z, yaw, h, now)
      local flap, up = sin(now * 13), y + h * 0.55 + sin(now * 13 + 2) * 0.05 * h
      local s = h * 1.15
      r3d.mesh(M3.id.parrot, x, up, z, yaw, s)
      r3d.mesh(M3.id.wingR, x, up, z, yaw, s, 0, 0.15 + flap * 0.6)
      r3d.mesh(M3.id.wingL, x, up, z, yaw, s, 0, -0.15 - flap * 0.6)
    end },
    vetnet    = { "vet",      26.0, function(_, x, y, z, yaw, h, now)
      local s, step = h * 0.92, sin(now * 9)
      local up = y + abs(cos(now * 9)) * 0.02 * h
      local rx, rz = cos(yaw) * 0.06 * s, -sin(yaw) * 0.06 * s
      r3d.mesh(M3.id.vet, x, up, z, yaw, s, 0.08, step * 0.05)
      r3d.mesh(M3.id.vetLeg, x + rx, up + 0.29 * s, z + rz, yaw, s, step * 0.75)
      r3d.mesh(M3.id.vetLeg, x - rx, up + 0.29 * s, z - rz, yaw, s, -step * 0.75)
    end },
  }

  local LONG = 3.0 / 480.0    -- Welt-Einheiten je Strecken-z

  --- Zeichnet das Hindernis `ob`; true, wenn es dafuer ein Modell gibt.
  function M3.drawCritter(ob, now)
    local c = M3.CRITTERS[ob.kind]
    if not (c and M3.id[c[1]]) then return false end
    local lane = G.evalDynObsX(ob, now)
    local x, y, z, tx, _, tz, rx, rz = G.evalTrack3D(ob.z, lane)
    -- Laufrichtung aus Quer- und Laengsbewegung zusammengesetzt
    local sg = G.segs[ob.seg]
    local hw = sg and sg.hw or 6
    local vx = (G.evalDynObsX(ob, now + 0.05) - lane) * hw / 0.05
    local vz = (ob.vz or (ob.dir or 0) * 340) * LONG
    if vx * vx + vz * vz < 0.0025 then vz = -1 end          -- steht: schaut den Fahrern entgegen
    local dx, dz = rx * vx + tx * vz, rz * vx + tz * vz
    c[3](ob, x, y + 0.45, z, math.atan(dx, dz), ob.h or c[2], now, lane * hw)
    return true
  end

  --- Zahl mit einer Nachkommastelle als Leuchtziffern. (x,y,z) = rechte untere Ecke aus Sicht des Lesers.
  function M3.drawNumber(value, x, y, z, yaw, h)
    local txt = string.format("%.1f", value)
    local ux, uz = cos(yaw), -sin(yaw)                       -- Modell-x in der Welt (aus Lesersicht nach links)
    local at = 0
    for i = #txt, 1, -1 do
      local ch = txt:sub(i, i)
      at = at + ((ch == ".") and 0.24 or 0.72) * h
      r3d.mesh(M3.id[(ch == ".") and "digitDot" or ("digit" .. ch)], x + ux * at, y, z + uz * at, yaw, h)
    end
  end
end
