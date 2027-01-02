-- Lola-Kart 3D · Die zwoelf Kostueme vom Dezember 2026
--
-- Kopf, Fell, Farbe und Gesicht bleiben immer die der Grundfigur, nur Kleidung und Zubehoer kommen dazu. Die Stoffe malt
-- tools/figure_art/costume_art.py auf den Rumpf (sprites/k3d_<figur>_skin<n>.png), hier steht alles, was absteht.
-- Aufbau eines Kostuems wie in kart3d_skins.lua, dazu:
--   armlet(m, L)   Zubehoer am Oberarm eines Fluegels      swish = Winkel, der Schwanz liegt seitlich (Ruecken bleibt lesbar)
--   capeArt        Umhang mit eigener Zeichnung             noStub = kein Buerzel      skirt = der Teil "extra" traegt Zeichnung (Schoesse, Cape)
return function(G)
  local sin, cos, pi, min, max, floor = math.sin, math.cos, math.pi, math.min, math.max, math.floor
  local K, DRV = G.K3KIT, G.K3DRV
  local rgb, seg, INK = gfx.rgb, K.seg, K.INK
  local T = DRV.TOOLS
  local onHead, atPixel, HEAD = T.onHead, T.atPixel, T.HEAD
  local WHITE, GOLD, GOLD2 = rgb(255, 255, 255), rgb(250, 196, 52), rgb(196, 132, 28)

  -- ===== Kleine Helfer =====

  --- Eigene Lage, nicht aus dem Vorrat von K.frame (hier kann gerade ein Standbild entstehen)
  local function lay(x, y, z, yaw, pitch, roll)
    local sy, cy, sp, cp, sr, cr = sin(yaw or 0), cos(yaw or 0), sin(pitch or 0), cos(pitch or 0), sin(roll or 0), cos(roll or 0)
    return { cr * cy + sr * sp * sy, cr * sp * sy - sr * cy, cp * sy, sr * cp, cr * cp, -sp, sr * sp * cy - cr * sy, sr * sy + cr * sp * cy, cp * cy, x, y, z }
  end
  --- make(m) um den Nullpunkt bauen und in der Lage f anfuegen
  local function put(m, f, make)
    local s = G.M3.newMesh()
    make(s)
    return K.join(m, s, f)
  end
  local function ring(m, cx, cy, cz, rx, rz, thick, col, n)
    local p = {}
    n = seg(n or 20)
    for i = 0, n do local a = i * 2 * pi / n; p[i + 1] = { cx + sin(a) * rx, cy, cz + cos(a) * rz, thick } end
    return K.tube(m, p, seg(6), col)
  end
  local function plate(m, x, y, z, w, h, d, col) return m:box(x - w, y - h, z - d, x + w, y + h, z + d, col) end
  --- Hibiskusbluete, Blick nach n
  local function flower(m, x, y, z, n, s, col, eye)
    for i = 0, 4 do
      local a = i * 2 * pi / 5
      local rx, rz = n[3], -n[1]
      K.ellipsoid(m, { x + rx * cos(a) * s, y + sin(a) * s, z + rz * cos(a) * s, s * 0.72, s * 0.72, s * 0.72 }, seg(7), 5, col)
    end
    K.ellipsoid(m, { x + n[1] * s * 0.7, y, z + n[3] * s * 0.7, s * 0.45, s * 0.45, s * 0.45 }, seg(6), 4, eye)
  end
  --- Rock, Mantelschoss oder Cape: laeuft um den Rumpf und traegt dessen Zeichnung. prof = { { t, weite }, ... }, t = 0 Hals, 1 Sitz.
  --- open: so weit (Bogenmass) bleibt es vorn offen
  local function skirt(r, m, prof, open)
    local w, h, n = r.half or 0.4, r.neck + 0.16, seg(20)
    local a0 = open or 0
    for side = 1, -1, -2 do
      local id = {}
      for k, q in ipairs(prof) do
        id[k] = {}
        for i = 0, n do
          -- vorn offen: einmal hinten herum von +open bis 2 pi - open, sonst rundum
          local az = open and a0 + (2 * pi - 2 * a0) * i / n or (i / n * 2 - 1) * pi
          local u = az > pi and az - 2 * pi or az
          local x, y, z = -sin(az) * w * q[2], r.neck + 0.03 - q[1] * h, cos(az) * w * 0.84 * q[2]
          id[k][i] = side > 0 and { x, y, z, u } or m:vert(x * 0.985, y, z * 0.985)
        end
      end
      for k = 1, #prof - 1 do for i = 0, n - 1 do
        if side < 0 then
          local az = open and a0 + (2 * pi - 2 * a0) * (i + 0.5) / n or ((i + 0.5) / n * 2 - 1) * pi
          m:face(-sin(az) * 5, 0.4, cos(az) * 5, r.lining or r.sleeve or r.upper, id[k][i], id[k][i + 1], id[k + 1][i + 1], id[k + 1][i])
        else
          -- Die Zeichnung hat hinten eine Naht: ein Feld darf nie ueber sie hinweg greifen
          local q, v = { id[k][i], id[k][i + 1], id[k + 1][i + 1], id[k + 1][i] }, {}
          local mid = open and a0 + (2 * pi - 2 * a0) * (i + 0.5) / n or 0
          for j, p in ipairs(q) do
            local u = p[4]
            if open then if mid > pi and u > 0 then u = -pi elseif mid <= pi and u < 0 then u = pi end end
            local t = prof[j <= 2 and k or k + 1][1]
            v[j] = K.uvert(m, p[1], p[2], p[3], (u / (2 * pi) + 0.5) * 350 / 512 + 1 / 512, (209 + t * 174) / 384)
          end
          m:face(0, 0.4, 0, r.upper, v[1], v[2], v[3], v[4])
        end
      end end
    end
    return m
  end
  --- Weicher Hut mit Krempe und eingedrueckter Krone, Mitte der Krempe im Nullpunkt
  local function fedora(m, k, col, dark, band)
    K.lathe(m, "y", 0, 0, 0, seg(20), { { -0.012, 0.18 * k, dark }, { -0.004, 0.33 * k, col }, { 0.026, 0.34 * k, col }, { 0.020, 0.215 * k, band }, { 0.085, 0.208 * k, col }, { 0.225, 0.185 * k, col }, { 0.262, 0.135 * k, dark }, { 0.215, 0.03 * k, dark } }, dark, dark)
  end
  local function badge(m, x, y, z, s)
    K.disc(m, x, y, z, { 0, 0.1, 1 }, s, s, GOLD2, 10) K.disc(m, x, y, z + 0.008, { 0, 0.1, 1 }, s * 0.82, s * 0.82, GOLD, 10)
    if K.fine then K.paw(m, x, y, z + 0.010, { 0, 0.1, 1 }, s * 0.62, rgb(138, 90, 18)) end
  end

  local C = {}

  -- ===== Lola, Meisterdetektivin: sucht seit Jahren das verschwundene Leckerli =====

  local COAT, COAT2, COAT3 = rgb(220, 182, 127), rgb(185, 139, 82), rgb(239, 214, 168)
  C.lola_skin2 = { base = "lola", swish = -0.95, skirt = true, sleeve = COAT, sleeve2 = COAT, upper = COAT, ring = false, lower = COAT, cuff = COAT2, lining = COAT2, legs = { COAT, rgb(252, 247, 238), rgb(252, 247, 238) },
    gear = function(r, m)
      HEAD.lola(r, m)
      put(m, lay(0.01, r.head.h - 0.035, 0.03, 0, -0.10, 0.10), function(s) fedora(s, 0.98, rgb(197, 154, 96), rgb(148, 106, 56), rgb(91, 58, 36)) badge(s, 0, 0.055, 0.215, 0.052) end)
    end,
    neckwear = function(_, m, r2, _, w)
      -- hochgeschlagener Kragen, mit Kruemeln
      r2(COAT3, 0.045, 0.052, w * 1.02)
      K.outline(m, 0.014)
      if K.fine then for i, a in ipairs({ -0.9, -0.35, 0.5, 1.1, 2.4, -2.6 }) do K.ellipsoid(m, { -sin(a) * w * 1.04, 0.80 - i % 2 * 0.03, cos(a) * w * 0.92 + 0.03, 0.020, 0.015, 0.018 }, 5, 4, rgb(232, 169, 81)) end end
      return m
    end,
    extra = function(r, m)
      skirt(r, m, { { 0.58, 1.04 }, { 0.80, 1.14 }, { 0.99, 1.20 } })
      -- Lupe in der Manteltasche
      local x, z, G1 = -(r.half or 0.4) - 0.10, 0.06, rgb(201, 149, 47)
      K.tube(m, { { x + 0.03, 0.22, z, 0.034 }, { x, 0.46, z, 0.030 } }, seg(7), rgb(122, 63, 34), G1, G1)
      K.tube(m, { { x, 0.45, z, 0.018 }, { x - 0.01, 0.53, z, 0.018 } }, 6, G1)
      local p, n = {}, seg(16)
      for i = 0, n do local a = i * 2 * pi / n; p[i + 1] = { x - 0.02 + sin(a) * 0.135, 0.66 + cos(a) * 0.135, z, 0.024 } end
      K.tube(m, p, seg(6), G1)
      K.outline(m, 0.014)
      for s = -1, 1, 2 do K.disc(m, x - 0.02, 0.66, z + s * 0.004, { 0, 0, s }, 0.125, 0.125, rgb(200, 232, 245), 14) K.paw(m, x - 0.02, 0.655, z + s * 0.006, { 0, 0, s }, 0.082, rgb(138, 106, 82)) end
      return m
    end }

  -- ===== Mr. Snuggles, Meisterdetektiv: weiss laengst Bescheid, ist aber zu hoeflich =====

  local TW, TW2, TW3 = rgb(138, 106, 72), rgb(111, 82, 56), rgb(168, 134, 96)
  local function tweed(i) return i % 3 == 0 and TW2 or i % 3 == 1 and TW or TW3 end
  C.snuggles_skin2 = { base = "snuggles", swish = -0.95, skirt = true, sleeve = rgb(107, 81, 56), sleeve2 = rgb(107, 81, 56), upper = rgb(107, 81, 56), ring = false, lower = rgb(107, 81, 56), cuff = TW, lining = TW2, legs = { rgb(107, 81, 56), rgb(158, 164, 178), WHITE },
    gear = function(r, m)
      HEAD.snuggles(r, m)
      -- Deerstalker mit Schirm vorn und hinten, die Ohrenklappen oben mit blauer Schleife gebunden
      put(m, lay(0, r.head.h - 0.05, 0.0, 0, -0.04, -0.05), function(s)
        K.lathe(s, "y", 0, 0, 0, seg(18), { { 0.0, 0.265, tweed }, { 0.07, 0.262, function(i) return tweed(i + 1) end }, { 0.15, 0.225, tweed }, { 0.215, 0.15, function(i) return tweed(i + 1) end }, { 0.245, 0.03, TW } }, TW2, TW)
        for q = -1, 1, 2 do
          K.ellipsoid(s, { 0, 0.005, q * 0.255, 0.200, 0.022, 0.150 }, seg(12), 5, function(nx) return floor(nx * 4) % 2 == 0 and TW or TW3 end)
          K.tube(s, { { q * 0.235, 0.06, 0, 0.055 }, { q * 0.180, 0.18, 0, 0.062 }, { q * 0.045, 0.262, 0, 0.040 } }, seg(7), function(k) return k % 2 == 0 and TW2 or TW3 end, TW, TW)
          K.ellipsoid(s, { q * 0.075, 0.295, 0, 0.075, 0.045, 0.040 }, seg(8), 5, rgb(47, 127, 208))
        end
        K.ellipsoid(s, { 0, 0.290, 0, 0.032, 0.034, 0.040 }, seg(6), 4, rgb(28, 92, 168))
      end)
      -- Pfeife im Mundwinkel, darin Seifenlauge
      local x, y, z = atPixel(r, 214, 218, 0)
      K.tube(m, { { x, y, z - 0.02, 0.020 }, { x - 0.10, y - 0.025, z + 0.09, 0.020 }, { x - 0.17, y - 0.045, z + 0.11, 0.026 } }, 6, rgb(122, 63, 34))
      K.lathe(m, "y", x - 0.20, y - 0.085, z + 0.12, seg(10), { { 0, 0.045, rgb(143, 74, 40) }, { 0.05, 0.068, rgb(143, 74, 40) }, { 0.145, 0.066, rgb(143, 74, 40) }, { 0.145, 0.045, rgb(216, 243, 255) } }, rgb(110, 54, 28), rgb(216, 243, 255))
      local late = m.late
      m.late = function()
        late()
        for i, q in ipairs({ { -0.20, 0.13, 0.13, 0.044 }, { -0.27, 0.23, 0.10, 0.060 }, { -0.17, 0.33, 0.14, 0.034 }, { -0.30, 0.41, 0.06, 0.048 } }) do
          K.ellipsoid(m, { x + q[1], y + q[2], z + q[3], q[4], q[4], q[4] }, seg(9), 6, function(nx, ny) return nx < -0.2 and ny > 0.45 and WHITE or i % 2 == 0 and rgb(198, 236, 252) or rgb(222, 214, 250) end)
        end
      end
    end,
    extra = function(r, m)
      skirt(r, m, { { 0.03, 0.84 }, { 0.14, 1.06 }, { 0.32, 1.20 }, { 0.555, 1.32 } }, 0.42)
      -- Notizbuch: Taeter: Lola?
      local x, z = -(r.half or 0.4) - 0.10, 0.20
      plate(m, x, 0.34, z, 0.030, 0.135, 0.100, rgb(91, 58, 36)) plate(m, x - 0.012, 0.34, z, 0.024, 0.118, 0.086, rgb(253, 246, 223))
      return K.outline(m, 0.012)
    end }

  -- ===== Entenkueken, Bademeister: Schwimmfluegel, obwohl es schwimmen kann =====

  local RED, RED2 = rgb(226, 59, 59), rgb(176, 32, 44)
  C.duck_skin2 = { base = "duck", crown = false,
    gear = function(r, m)
      HEAD.duck(r, m)
      -- Sonnenbrille auf der Stirn, das Band laeuft um den Hinterkopf
      local p, n = {}, seg(20)
      for i = 0, n do local a = i * 2 * pi / n; local x, y, z = onHead(r, 0.255 + 0.05 * (1 - cos(a)), a, 0.014); p[i + 1] = { x, y, z, 0.015 } end
      K.tube(m, p, 5, INK)
      for s = -1, 1, 2 do
        local x, y, z = onHead(r, 0.245, s * 0.40, 0.045)
        put(m, lay(x, y, z, -s * 0.42, -0.28, 0), function(q)
          local rings = { {}, {} }
          for i, e in ipairs({ { -0.155, 0.085 }, { 0.155, 0.085 }, { 0.160, 0.02 }, { 0.105, -0.085 }, { -0.02, -0.105 }, { -0.120, -0.070 }, { -0.160, 0.01 } }) do rings[1][i], rings[2][i] = { s * e[1], e[2], -0.02 }, { s * e[1], e[2], 0.026 } end
          K.skin(q, rings, rgb(32, 35, 44), rgb(32, 35, 44), rgb(48, 54, 70))
          K.poly(q, 0, 0, 0.030, { 0, 0, 1 }, { { -0.085, -0.05 }, { -0.045, -0.05 }, { 0.02, 0.06 }, { -0.02, 0.06 } }, rgb(143, 208, 242))
          K.poly(q, 0, 0, 0.030, { 0, 0, 1 }, { { -0.02, -0.05 }, { 0.0, -0.05 }, { 0.065, 0.06 }, { 0.045, 0.06 } }, rgb(143, 208, 242))
        end)
      end
      -- Sonnencreme auf dem Schnabel
      local x, y, z = atPixel(r, 134, 256, 0)
      K.balls(m, { { x, y + 0.085, z + 0.145, 0.045 }, { x - 0.055, y + 0.072, z + 0.150, 0.036 }, { x + 0.058, y + 0.074, z + 0.145, 0.038 }, { x + 0.01, y + 0.060, z + 0.195, 0.036 } }, nil, WHITE, 8)
    end,
    neckwear = function(_, m, _, y, w)
      -- Trillerpfeife am blauen Band
      local B, z = rgb(47, 134, 214), w * 1.12
      ring(m, 0, y + 0.03, 0, w * 1.02, w * 0.94, 0.020, B)
      for s = -1, 1, 2 do K.tube(m, { { s * 0.20, y + 0.02, w * 0.93, 0.018 }, { s * 0.10, y - 0.10, z + 0.02, 0.018 }, { 0, y - 0.15, z + 0.04, 0.018 } }, 5, B) end
      K.lathe(m, "x", 0, y - 0.20, z + 0.05, seg(10), { { -0.030, 0.055, GOLD }, { 0.030, 0.055, GOLD } }, GOLD2, GOLD2)
      m:box(-0.026, y - 0.180, z + 0.04, 0.026, y - 0.145, z + 0.16, GOLD)
      return K.outline(m, 0.011)
    end,
    armlet = function(m, L)
      local O, O2 = rgb(255, 154, 46), rgb(255, 208, 138)
      K.lathe(m, "z", 0, 0, L * 0.42, seg(12), { { -0.085, 0.115, O2 }, { -0.060, 0.160, O }, { 0, 0.172, O }, { 0.060, 0.160, O2 }, { 0.085, 0.115, O2 } }, O, O)
      -- Seepferdchen-Abzeichen aussen
      for s = -1, 1, 2 do K.disc(m, s * 0.176, 0, L * 0.42, { s, 0, 0 }, 0.052, 0.052, WHITE, 10) K.poly(m, s * 0.180, 0, L * 0.42, { s, 0, 0 }, { { -0.014, 0.035 }, { 0.022, 0.026 }, { 0.008, 0.0 }, { 0.020, -0.022 }, { -0.004, -0.036 }, { -0.010, 0.0 } }, RED) end
    end,
    extra = function(r, m)
      -- Rettungsring um den Bauch, sicher ist sicher
      local w, n, p = (r.half or 0.4) + 0.045, 24, {}
      for i = 0, n do local a = i * 2 * pi / n; p[i + 1] = { sin(a) * w, 0.17, cos(a) * w * 0.90, 0.095 } end
      K.tube(m, p, seg(8), function(k) return (k - 1) // 3 % 2 == 0 and RED or WHITE end)
      return K.outline(m, 0.016)
    end }

  -- ===== Entenkueken, falscher Fuchs: die Rache fuer das "QUAK"-Schild =====

  local FOX, FOX2, CREAM, DARK = rgb(238, 122, 44), rgb(200, 88, 26), rgb(255, 244, 228), rgb(91, 47, 31)
  --- Rand eines Lochs in der Kapuze, Mitte und Halbachsen in Bildpunkten der Kopfzeichnung (costume_art.py)
  local function hem(r, m, cx, cy, a, b, thick, col)
    local p, n = {}, seg(26)
    for i = 0, n do
      local q = i * 2 * pi / n
      local x, y, z = onHead(r, 0.015 + 0.965 * (cy + sin(q) * b) / 208, ((cx + cos(q) * a) / 512 * 2 - 1) * pi, 0.010)
      p[i + 1] = { x, y, z, thick }
    end
    return K.tube(m, p, seg(6), col)
  end
  C.duck_skin3 = { base = "duck", crown = false, upper = FOX, lower = FOX, tip = rgb(250, 251, 255), scarf = { rgb(63, 154, 72), rgb(44, 118, 54) },
    tail = { FOX, FOX2, CREAM, 0.150 }, bush = true, swish = -0.85,
    gear = function(r, m)
      HEAD.duck(r, m)
      hem(r, m, 256, 121, 98, 64, 0.030, FOX) hem(r, m, 512, 112, 56, 64, 0.030, FOX)
      -- ein Ohr steht, eins knickt ab
      local x, y, z = onHead(r, 0.13, 0.98, -0.03)
      local function cone(pts, inner)
        K.tube(m, pts, seg(8), function(k) return k >= #pts - 1 - (#pts > 3 and 1 or 0) and DARK or FOX end, FOX)
        if inner then K.poly(m, x - 0.05, y + 0.12, z + 0.085, { -0.15, 0.1, 1 }, { { -0.060, -0.09 }, { 0.055, -0.09 }, { 0.0, 0.10 } }, CREAM) end
      end
      cone({ { x, y - 0.04, z, 0.135 }, { x - 0.03, y + 0.10, z, 0.115 }, { x - 0.06, y + 0.23, z, 0.066 }, { x - 0.08, y + 0.36, z, 0.005 } }, true)
      x = -x
      cone({ { x, y - 0.04, z, 0.135 }, { x + 0.04, y + 0.10, z, 0.110 }, { x + 0.13, y + 0.16, z + 0.02, 0.080 }, { x + 0.24, y + 0.10, z + 0.05, 0.050 }, { x + 0.30, y - 0.02, z + 0.06, 0.005 } })
      -- Fuchsnase am Gummiband, sitzt auf dem Schnabelansatz
      local a, b, c = atPixel(r, 134, 240, 0)
      K.ellipsoid(m, { a, b + 0.055, c + 0.115, 0.066, 0.052, 0.055 }, seg(10), 7, rgb(42, 26, 26))
      m.late = function()
        K.ellipsoid(m, { a - 0.022, b + 0.085, c + 0.150, 0.018, 0.012, 0.014 }, 6, 4, WHITE)
        for s = -1, 1, 2 do local u, v, w = onHead(r, 0.30, s * 0.92, 0.020); K.tube(m, { { a, b + 0.060, c + 0.10, 0.007 }, { (a + u) / 2, (b + 0.06 + v) / 2, max(c, w) + 0.055, 0.007 }, { u, v, w, 0.007 } }, 3, rgb(150, 140, 120)) end
      end
    end,
    neckwear = function(r, m, r2, y, w)
      r2(r.scarf[1], 0.01, 0.062, w)
      K.ellipsoid(m, { 0, y, -w * 0.95 - 0.02, 0.075, 0.065, 0.06 }, seg(8), 5, r.scarf[2])
      return K.outline(m, 0.014)
    end,
    extra = function(r, m)
      -- Klebeband, das den Schwanz haelt
      local w = -(r.half or 0.4) * 0.84
      for i, q in ipairs({ -0.55, 0.65 }) do put(m, lay(0.21, 0.13, w - 0.055 - i * 0.008, -0.45, 0.10, q), function(s) s:box(-0.185, -0.045, -0.010, 0.185, 0.045, 0.010, i == 1 and rgb(201, 206, 214) or rgb(222, 226, 233)) end) end
      return K.outline(m, 0.010)
    end }

  -- ===== Oranger Kater, Don Lachs: der Pate der Fischtheke =====

  local PIN, PIN2, SAL, SAL2 = rgb(52, 56, 76), rgb(74, 80, 106), rgb(247, 147, 122), rgb(239, 125, 98)
  C.orange_skin2 = { base = "orange", swish = -0.95, collar = false, sleeve = PIN, sleeve2 = PIN2, upper = PIN, ring = false, lower = PIN, cuff = WHITE, legs = { PIN, PIN2, rgb(250, 164, 62) },
    gear = function(r, m)
      HEAD.orange(r, m)
      put(m, lay(0.03, r.head.h - 0.035, 0.03, 0, -0.10, 0.20), function(s) fedora(s, 1.0, PIN, rgb(32, 34, 47), rgb(244, 138, 116)) end)
      -- Fischstaebchen statt Zigarre, noch warm
      local x, y, z = atPixel(r, 146, 133, 0)
      local dx, dy, dz = -0.13, -0.015, 0.17
      K.tube(m, { { x, y, z - 0.03, 0.036 }, { x + dx * 0.8, y + dy * 0.8, z + dz * 0.8, 0.038 }, { x + dx, y + dy, z + dz, 0.038 } }, seg(7), function(k, i) return k == 2 and rgb(255, 242, 220) or i % 3 == 0 and rgb(200, 128, 40) or rgb(233, 162, 60) end, rgb(233, 162, 60), rgb(255, 242, 220))
      local late = m.late
      m.late = function()
        late()
        if K.fine then K.tube(m, { { x + dx, y + 0.05, z + dz, 0.010 }, { x + dx - 0.03, y + 0.11, z + dz, 0.014 }, { x + dx + 0.01, y + 0.17, z + dz, 0.014 }, { x + dx - 0.02, y + 0.24, z + dz, 0.004 } }, 5, rgb(244, 248, 252)) end
      end
    end,
    neckwear = function(_, m, r2, y, w)
      r2(WHITE, 0.025, 0.045, w * 1.0)
      K.outline(m, 0.012)
      -- ein ganzer Lachs als Krawatte, Kopf nach unten
      local z = w * 1.12
      K.tube(m, { { 0, y + 0.02, z - 0.02, 0.035 }, { 0, y - 0.06, z + 0.02, 0.030 }, { 0, y - 0.18, z + 0.05, 0.072 }, { 0, y - 0.32, z + 0.05, 0.068 }, { 0, y - 0.41, z + 0.04, 0.012 } }, seg(8), function(_, i) return i % 4 == 0 and SAL2 or SAL end)
      K.poly(m, 0, y + 0.01, z + 0.02, { 0, 0, 1 }, { { -0.075, 0.05 }, { 0, 0.02 }, { 0.075, 0.05 }, { 0.02, -0.05 }, { -0.02, -0.05 } }, SAL2)
      K.outline(m, 0.012)
      for s = -1, 1, 2 do K.ellipsoid(m, { s * 0.040, y - 0.33, z + 0.100, 0.014, 0.014, 0.010 }, 6, 4, INK) end
      return m
    end }

  -- ===== Disco-Dobby: saugt nur noch im Takt =====

  local AFRO, AFRO2, PNK = rgb(91, 52, 35), rgb(122, 74, 50), rgb(255, 95, 174)
  local MIR = { rgb(255, 125, 187), WHITE, rgb(127, 227, 255), rgb(207, 216, 230), rgb(255, 228, 101), WHITE, rgb(185, 155, 255), rgb(180, 192, 212) }
  local function starShape(m, x, y, z, s, col, col2)
    for side = -1, 1, 2 do K.star(m, x, y, z + side * 0.016, { 0, 0, side }, s, col) end
    K.outline(m, 0.016)
    K.star(m, x, y, z + 0.022, { 0, 0, 1 }, s * 0.60, col2)
  end
  C.dobby_skin2 = { base = "dobby",
    gear = function(r, m)
      -- Afro hinter den Augen: Kugel aus Locken, damit der Umriss wolkig wird
      local cy, cz = 0.70, -0.20
      K.ellipsoid(m, { 0, cy, cz, 0.42, 0.33, 0.33 }, seg(16), seg(10), AFRO)
      local b, n = {}, K.fine and 34 or 16
      for i = 0, n - 1 do
        local q = 1 - (i + 0.5) / n * 1.62
        local a, w = i * 2.39996, math.sqrt(max(0, 1 - q * q))
        b[i + 1] = { sin(a) * w * 0.40, cy + q * 0.31, cz + cos(a) * w * 0.31, 0.135 }
      end
      K.balls(m, b, nil, function(i) return i % 3 == 0 and AFRO2 or AFRO end, 8)
      -- Kamm steckt hinten drin
      put(m, lay(0.20, cy + 0.27, cz - 0.24, 0, 0.55, -0.35), function(s)
        s:box(-0.09, 0.06, -0.018, 0.09, 0.11, 0.018, PNK)
        for i = -2, 2 do s:box(i * 0.036 - 0.011, -0.07, -0.012, i * 0.036 + 0.011, 0.06, 0.012, PNK) end
      end)
      K.outline(m, 0.018)
      -- Sternenbrille im Afro
      for s = -1, 1, 2 do starShape(m, s * 0.175, cy + 0.20, cz + 0.42, 0.165, PNK, rgb(255, 209, 234)) end
      K.tube(m, { { -0.07, cy + 0.20, cz + 0.42, 0.014 }, { 0, cy + 0.23, cz + 0.42, 0.014 }, { 0.07, cy + 0.20, cz + 0.42, 0.014 } }, 5, PNK)
      -- Spiegelkacheln am Rand, zwei Reihen
      local c = 26
      for row = 0, 1 do for i = 0, c - 1 do
        local a0, a1, y0 = i * 2 * pi / c + 0.012, (i + 1) * 2 * pi / c - 0.012, 0.045 + row * 0.075
        local v = {}
        for j, q in ipairs({ { a0, y0 }, { a1, y0 }, { a1, y0 + 0.068 }, { a0, y0 + 0.068 } }) do v[j] = m:vert(sin(q[1]) * 0.630, q[2], cos(q[1]) * 0.630) end
        m:face(0, 0.1, 0, MIR[(i * 3 + row * 5) % 8 + 1], v[1], v[2], v[3], v[4])
      end end
      -- Lichtpunkte auf dem Deckel
      local L = { rgb(255, 111, 180), rgb(255, 225, 77), rgb(125, 255, 154), rgb(111, 224, 255) }
      for i = 0, 9 do local a = i * 2 * pi / 10 + 0.2; K.disc(m, sin(a) * 0.43, 0.318, cos(a) * 0.43, { 0, 1, 0.001 }, 0.040, 0.040, L[i % 4 + 1], 8) end
      -- Goldkette mit D
      local p = {}
      for i = 0, 10 do local a = (i / 10 * 2 - 1) * 0.75; p[i + 1] = { sin(a) * 0.655, 0.25 - 0.13 * cos(a / 0.75 * pi / 2), cos(a) * 0.655, 0.017 } end
      K.tube(m, p, 5, function(k) return k % 2 == 0 and GOLD or GOLD2 end)
      K.lathe(m, "z", 0, 0.10, 0.665, seg(14), { { 0, 0.085, GOLD2 }, { 0.022, 0.085, GOLD }, { 0.022, 0.070, rgb(255, 227, 138) } }, GOLD2, rgb(255, 227, 138))
      local D = rgb(150, 88, 16)
      K.tube(m, { { -0.022, 0.060, 0.690, 0.009 }, { -0.022, 0.140, 0.690, 0.009 } }, 4, D, D, D)
      K.tube(m, { { -0.022, 0.140, 0.690, 0.009 }, { 0.022, 0.125, 0.690, 0.009 }, { 0.030, 0.100, 0.690, 0.009 }, { 0.022, 0.075, 0.690, 0.009 }, { -0.022, 0.060, 0.690, 0.009 } }, 4, D)
      -- Nummernschild hinten: BOOGIE
      m:box(-0.30, 0.065, -0.672, 0.24, 0.225, -0.640, GOLD, GOLD)
      local V = rgb(163, 39, 106)
      local O = { { { 0, 0.5 }, { 0.12, 0.9 }, { 0.5, 1 }, { 0.88, 0.9 }, { 1, 0.5 }, { 0.88, 0.1 }, { 0.5, 0 }, { 0.12, 0.1 }, { 0, 0.5 } } }
      local TXT = { { { { 0, 0 }, { 0, 1 }, { 0.8, 0.95 }, { 0.8, 0.55 }, { 0, 0.52 }, { 0.95, 0.45 }, { 0.95, 0.05 }, { 0, 0 } } }, O, O,
        { { { 1, 0.85 }, { 0.5, 1 }, { 0.05, 0.75 }, { 0.05, 0.25 }, { 0.5, 0 }, { 1, 0.15 }, { 1, 0.45 }, { 0.55, 0.45 } } }, { { { 0.5, 0 }, { 0.5, 1 } } }, { { { 1, 1 }, { 0, 1 }, { 0, 0 }, { 1, 0 } }, { { 0, 0.5 }, { 0.8, 0.5 } } } }
      for i, letter in ipairs(TXT) do for _, line in ipairs(letter) do
        local q = {}
        for k, pt in ipairs(line) do q[k] = { -0.265 + (i - 1) * 0.083 + pt[1] * 0.055, 0.100 + pt[2] * 0.090, -0.678, 0.0105 } end
        K.tube(m, q, 4, V, V, V)
      end end
      -- Discokugel haengt am Ohr
      local bx, by = -0.66, 0.02
      K.tube(m, { { bx, 0.30, 0.02, 0.008 }, { bx, by + 0.14, 0.02, 0.008 } }, 3, INK)
      K.outline(m, 0.006)
      K.ellipsoid(m, { bx, by, 0.02, 0.145, 0.145, 0.145 }, seg(14), seg(9), function(nx, ny, nz) return MIR[(floor(math.atan(nx, nz) * 2.6 + 9) * 3 + floor(ny * 5 + 9) * 5) % 8 + 1] end)
    end }

  -- ===== Herr Pinguin im Hawaiiurlaub: viel zu warm, aber die Fliege bleibt an =====

  local HAW, HAW2 = rgb(240, 80, 60), rgb(255, 122, 94)
  C.peng_m_skin2 = { base = "peng_m", noStub = true, upper = HAW, tip = rgb(44, 48, 62),
    gear = function(r, m)
      HEAD.peng_m(r, m)
      local x, y, z = onHead(r, 0.27, 1.12, 0.045)
      flower(m, x, y, z, { -0.75, 0, 0.66 }, 0.082, rgb(255, 143, 198), rgb(255, 224, 90))
    end,
    armlet = function(m, L)
      for i, q in ipairs({ { 0.06, 0.25 }, { -0.05, 0.52 }, { 0.05, 0.78 } }) do for s = -1, 1, 2 do flower(m, s * (0.070 - math.abs(q[2] - 0.48) * 0.05), q[1], L * q[2], { s, 0, 0 }, 0.026, i % 2 == 0 and WHITE or rgb(255, 224, 90), i % 2 == 0 and rgb(255, 210, 63) or HAW) end end
      K.lathe(m, "z", 0, 0, L * 0.98, seg(10), { { -0.03, 0.105, HAW2 }, { 0.03, 0.105, HAW2 } }, HAW2, HAW2)
    end,
    extra = function(r, m)
      -- Kokosnuss mit Schirmchen, darin vor allem Eiswuerfel
      local x, y, z, NUT = -(r.half or 0.4) - 0.12, 0.44, 0.02, rgb(122, 74, 42)
      K.lathe(m, "y", x, y, z, seg(12), { { -0.125, 0.05, NUT }, { -0.09, 0.115, NUT }, { 0.0, 0.150, NUT }, { 0.065, 0.135, NUT }, { 0.065, 0.112, rgb(255, 248, 234) }, { 0.040, 0.100, rgb(255, 224, 138) } }, NUT, rgb(255, 224, 138))
      for i, q in ipairs({ { -0.04, 0.03 }, { 0.045, -0.02 }, { 0.0, -0.06 } }) do m:box(x + q[1] - 0.034, y + 0.05, z + q[2] - 0.034, x + q[1] + 0.034, y + 0.115 + i * 0.008, z + q[2] + 0.034, i == 2 and rgb(200, 238, 252) or rgb(232, 248, 255)) end
      K.tube(m, { { x + 0.05, y + 0.05, z + 0.04, 0.013 }, { x + 0.09, y + 0.27, z + 0.08, 0.013 } }, 5, rgb(127, 224, 240), WHITE, WHITE)
      put(m, lay(x - 0.06, y + 0.23, z, 0, 0, 0.30), function(s)
        K.tube(s, { { 0, -0.18, 0, 0.007 }, { 0, 0.05, 0, 0.007 } }, 4, rgb(214, 170, 110))
        K.lathe(s, "y", 0, 0, 0, seg(12), { { 0, 0.150, function(i) return i % 2 == 0 and PNK or rgb(255, 209, 234) end }, { 0.075, 0.012, PNK } }, rgb(214, 62, 140), PNK)
      end)
      return K.outline(m, 0.012)
    end }

  -- ===== Frau Pinguin als Rockstar: Tournee "Kalte Fuesse" =====

  local LEA, LEA2, STUD = rgb(123, 63, 196), rgb(84, 37, 143), rgb(227, 233, 243)
  C.peng_f_skin2 = { base = "peng_f", keepScarf = true, noStub = true, upper = LEA, tip = rgb(44, 48, 62),
    gear = function(r, m)
      HEAD.peng_f(r, m)
      -- Nieten auf der Schleife
      local y = r.head.h + 0.035
      for s = -1, 1, 2 do for side = -1, 1, 2 do for _, q in ipairs({ { 0.15, 0.03 }, { 0.215, 0.085 }, { 0.215, -0.035 } }) do K.ellipsoid(m, { s * q[1], y + q[2], 0.05 + side * 0.066, 0.017, 0.017, 0.014 }, 6, 4, STUD) end end end
    end,
    armlet = function(m, L)
      K.lathe(m, "z", 0, 0, L * 0.98, seg(10), { { -0.03, 0.105, LEA2 }, { 0.03, 0.105, LEA2 } }, LEA2, LEA2)
      for i = 0, 3 do for s = -1, 1, 2 do K.ellipsoid(m, { s * 0.045, 0.115 - math.abs(i - 1.3) * 0.012, L * (0.12 + i * 0.22), 0.018, 0.018, 0.018 }, 6, 4, STUD) end end
    end,
    extra = function(r, m)
      -- Blitzgitarre, quer ueber den Ruecken gehaengt, der Hals schaut ueber die Schulter
      local w = r.half or 0.4
      local P1, Y1, N1 = rgb(233, 59, 142), rgb(255, 210, 63), rgb(91, 58, 36)
      put(m, lay(w * 0.62, 0.33, -w * 0.84 - 0.10, -0.25, 0, -0.30), function(s)
        local body = { { -0.10, 0.26 }, { 0.10, 0.26 }, { 0.09, 0.08 }, { 0.24, 0.12 }, { 0.02, -0.34 }, { 0.03, -0.10 }, { -0.20, -0.18 } }
        local a, b = {}, {}
        for i, q in ipairs(body) do a[i], b[i] = s:vert(q[1], q[2], 0.035), s:vert(q[1], q[2], -0.035) end
        for i = 1, #body do local j = i % #body + 1; s:face(0.02, 0.0, 0, K.tint(P1, -0.2), a[i], a[j], b[j], b[i]) end
        for _, side in ipairs({ { a, -5 }, { b, 5 } }) do local v = side[1] for _, t in ipairs({ { 1, 2, 3, 7 }, { 3, 4, 5, 6 }, { 3, 6, 7 } }) do s:face(0, 0, side[2], P1, v[t[1]], v[t[2]], v[t[3]], t[4] and v[t[4]] or nil) end end
        s:box(-0.030, 0.14, -0.030, 0.030, 0.80, 0.030, N1)
        s:box(-0.055, 0.80, -0.026, 0.055, 0.94, 0.026, P1)
        for i = 0, 2 do for q = -1, 1, 2 do s:box(q * 0.055 - 0.018, 0.82 + i * 0.04, -0.012, q * 0.055 + 0.018, 0.84 + i * 0.04, 0.012, STUD) end end
        for q = -1, 1, 2 do
          K.poly(s, 0, 0, q * 0.037, { 0, 0, q }, { { -0.06 * q, 0.20 }, { 0.06 * q, 0.20 }, { 0.03 * q, 0.02 }, { -0.10 * q, -0.10 } }, Y1)
          for i = 0, 5 do s:box(-0.030, 0.30 + i * 0.08, q * 0.031 - 0.002, 0.030, 0.308 + i * 0.08, q * 0.031 + 0.002, STUD) end
          s:box(-0.04, 0.02, q * 0.044 - 0.006, 0.04, 0.05, q * 0.044 + 0.006, INK):box(-0.04, 0.10, q * 0.044 - 0.006, 0.04, 0.13, q * 0.044 + 0.006, INK)
        end
      end)
      return K.outline(m, 0.012)
    end }

  -- ===== Girl, Zauberschuelerin: das stand so nicht im Zauberbuch =====

  local ROB, ROB2, ROB3 = rgb(86, 48, 143), rgb(65, 34, 111), rgb(106, 60, 174)
  C.girl_skin2 = { base = "girl", skirt = true, sleeve = ROB, sleeve2 = ROB, upper = ROB, lower = ROB, cuff = GOLD, lining = ROB2, legs = { ROB, rgb(70, 62, 98), WHITE },
    gear = function(r, m)
      HEAD.girl(r, m)
      -- Spitzhut, viel zu gross und oben umgeknickt
      put(m, lay(0, r.head.h - 0.13, 0.02, 0, -0.06, 0.07), function(s)
        K.lathe(s, "y", 0, 0, 0, seg(20), { { -0.014, 0.30, ROB2 }, { 0.0, 0.62, ROB3 }, { 0.026, 0.62, ROB2 }, { 0.040, 0.385, GOLD }, { 0.115, 0.365, ROB } }, ROB2, ROB)
        local p = { { 0, 0.11, 0, 0.365 }, { 0, 0.30, -0.02, 0.265 }, { -0.03, 0.48, -0.04, 0.180 }, { -0.10, 0.62, -0.06, 0.120 }, { -0.21, 0.70, -0.07, 0.078 }, { -0.31, 0.665, -0.07, 0.006 } }
        K.tube(s, p, seg(12), function(k, i) return (k * 5 + i * 3) % 11 == 0 and ROB3 or ROB end, ROB, ROB)
        K.star(s, 0, 0.075, 0.385, { 0, 0.1, 1 }, 0.075, rgb(255, 246, 200))
        for i, q in ipairs({ { 0.5, 0.26, 0.30 }, { -0.9, 0.34, 0.26 }, { 2.7, 0.24, 0.31 }, { 3.5, 0.40, 0.235 }, { 1.7, 0.33, 0.265 }, { -2.0, 0.27, 0.30 } }) do K.star(s, sin(q[1]) * q[3], q[2], cos(q[1]) * q[3] - 0.02, { sin(q[1]), 0.45, cos(q[1]) }, 0.040 + i % 2 * 0.012, rgb(255, 217, 90)) end
        for side = -1, 1, 2 do K.star(s, -0.325, 0.655, -0.07 + side * 0.02, { 0, 0, side }, 0.085, rgb(255, 217, 90)) end
        -- Flicken hinten
        K.poly(s, -0.10, 0.31, -0.285, { -0.35, 0.45, -0.9 }, { { -0.055, -0.05 }, { 0.055, -0.05 }, { 0.055, 0.05 }, { -0.055, 0.05 } }, rgb(84, 196, 180))
        -- Zauberstab: angekauter Bleistift im Hutband
        K.tube(s, { { 0.30, -0.02, 0.26, 0.004 }, { 0.31, 0.02, 0.25, 0.024 }, { 0.37, 0.28, 0.17, 0.024 }, { 0.38, 0.31, 0.16, 0.026 }, { 0.39, 0.35, 0.15, 0.026 } }, 6, function(k) return k == 1 and rgb(246, 220, 180) or k == 2 and rgb(255, 201, 58) or k == 3 and rgb(207, 214, 226) or rgb(255, 143, 166) end, INK, rgb(255, 143, 166))
      end)
    end,
    neckwear = function(_, m, r2, y, w)
      r2(rgb(112, 200, 188), 0.02, 0.045, w * 0.92) r2(ROB2, -0.03, 0.060, w * 1.04)
      K.lathe(m, "z", 0, y - 0.05, w * 1.02, seg(8), { { 0, 0.045, GOLD2 }, { 0.03, 0.045, GOLD } }, GOLD2, GOLD)
      return K.outline(m, 0.014)
    end,
    extra = function(r, m)
      skirt(r, m, { { 0.45, 1.03 }, { 0.75, 1.12 }, { 0.99, 1.24 } }, 0.52)
      -- der Frosch in der Tasche war bis eben ihr Radiergummi
      local y, z, F1 = 0.36, (r.half or 0.4) * 0.84 + 0.02, rgb(108, 194, 74)
      K.ellipsoid(m, { 0, y, z, 0.125, 0.085, 0.085 }, seg(10), 6, F1)
      for s = -1, 1, 2 do K.ellipsoid(m, { s * 0.066, y + 0.078, z + 0.02, 0.048, 0.048, 0.048 }, seg(8), 6, function(_, _, nz) return nz > 0.55 and WHITE or F1 end) end
      K.outline(m, 0.012)
      for s = -1, 1, 2 do K.ellipsoid(m, { s * 0.064, y + 0.080, z + 0.064, 0.020, 0.022, 0.012 }, 6, 4, INK) end
      return m
    end }

  -- ===== Boy, Ritter Kochtopf: fuer Ruhm, Ehre und Nudeln =====

  local TIN, TIN2, TIN3 = rgb(196, 206, 220), rgb(150, 162, 182), rgb(232, 238, 245)
  C.boy_skin2 = { base = "boy", cape = { rgb(244, 190, 186), rgb(232, 120, 114) }, capeArt = true,
    gear = function(r, m)
      local h = r.head.h
      HEAD.boy(r, m)
      put(m, lay(0, h - 0.215, 0.0, 0, -0.03, 0.06), function(s)
        K.lathe(s, "y", 0, 0, 0, seg(20), { { 0.0, 0.525, TIN3 }, { 0.055, 0.535, TIN3 }, { 0.060, 0.505, function(i) local q = i % 10; return q < 2 and TIN3 or q < 6 and TIN or TIN2 end }, { 0.44, 0.480, TIN2 }, { 0.475, 0.455, TIN } }, TIN2, TIN)
        for q = -1, 1, 2 do K.tube(s, { { q * 0.47, 0.35, 0.09, 0.028 }, { q * 0.60, 0.35, 0.085, 0.032 }, { q * 0.64, 0.35, 0, 0.032 }, { q * 0.60, 0.35, -0.085, 0.032 }, { q * 0.47, 0.35, -0.09, 0.028 } }, seg(7), rgb(58, 63, 76)) end
      end)
    end,
    neckwear = function(_, m, r2, y, w)
      r2(function(k, i) return (k + i) % 2 == 0 and WHITE or rgb(232, 120, 114) end, 0.01, 0.050, w * 0.92)
      return K.outline(m, 0.012)
    end,
    extra = function(r, m)
      local w = r.half or 0.4
      -- Kochloeffel als Schwert an der Seite
      local x, W1, W2 = w + 0.09, rgb(215, 154, 85), rgb(185, 118, 46)
      K.tube(m, { { x, 0.06, -0.20, 0.028 }, { x, 0.62, -0.02, 0.028 } }, 6, W1, W1, W1)
      K.ellipsoid(m, { x, 0.74, 0.02, 0.048, 0.130, 0.090 }, seg(9), 6, W1)
      K.tube(m, { { x, 0.36, -0.20, 0.024 }, { x, 0.30, 0.02, 0.024 } }, 6, W2, W2, W2)
      -- Topfdeckel als Schild an der anderen
      local z, q = 0.04, -w - 0.09
      K.lathe(m, "x", q, 0.36, z, seg(18), { { 0.02, 0.225, TIN2 }, { 0, 0.230, TIN }, { -0.018, 0.200, TIN3 }, { -0.030, 0.145, rgb(47, 99, 200) }, { -0.036, 0.02, rgb(47, 99, 200) } }, TIN2, rgb(47, 99, 200))
      K.outline(m, 0.013)
      return K.paw(m, q - 0.042, 0.36, z, { -1, 0, 0 }, 0.115, WHITE)
    end }

  -- ===== Krachkauz, Nachtschicht: 3:07 Uhr, der Server ist abgestuerzt =====

  local ROBE, ROBE2, PLUSH, PLUSH2 = rgb(74, 99, 180), rgb(51, 71, 143), rgb(223, 232, 255), rgb(185, 200, 238)
  local BRN, BRN2 = rgb(150, 110, 78), rgb(98, 68, 48)
  local owlWear, owlGear = DRV.rig("owl").neckwear, DRV.rig("owl").gear
  C.owl_skin = { base = "owl", noStub = true, skirt = true, upper = ROBE, lower = ROBE, tip = BRN, lining = ROBE2,
    gear = function(r, m)
      owlGear(r, m)
      -- zerzauste Federn
      for i, q in ipairs({ { -0.10, 0.10, -0.04 }, { 0.02, 0.17, 0.02 }, { 0.11, 0.09, -0.02 }, { -0.02, 0.10, -0.12 } }) do
        K.tube(m, { { q[1] * 0.4, r.head.h - 0.05, q[3], 0.05 }, { q[1] * 0.8, r.head.h + q[2] * 0.55, q[3], 0.042 }, { q[1] * 1.7, r.head.h + q[2], q[3] - 0.02, 0.005 } }, seg(6), i % 2 == 0 and rgb(186, 146, 110) or BRN)
      end
    end,
    neckwear = function(r, m, r2, y, w)
      owlWear(r, m, r2, y, w)
      -- Plueschkragen, vorn offen
      local p, n = {}, seg(18)
      for i = 0, n do local a = 0.50 + (2 * pi - 1.0) * i / n; p[i + 1] = { -sin(a) * w * 1.10, y + 0.02 - 0.05 * max(0, cos(a)), cos(a) * w * 1.00, 0.066 } end
      K.tube(m, p, seg(8), function(k, i) return (k + i) % 3 == 0 and PLUSH2 or PLUSH end, PLUSH, PLUSH)
      return K.outline(m, 0.014)
    end,
    band = function(m, L) K.lathe(m, "z", 0, 0, L * 0.52, seg(10), { { -0.045, 0.110, PLUSH2 }, { -0.02, 0.150, PLUSH }, { 0.035, 0.150, PLUSH }, { 0.055, 0.110, PLUSH2 } }, PLUSH, PLUSH) end,
    extra = function(r, m)
      skirt(r, m, { { 0.60, 1.04 }, { 0.80, 1.12 }, { 0.99, 1.20 } }, 0.62)
      -- Kaffeebecher, noch heiss
      local x, y, z, B = -(r.half or 0.4) - 0.12, 0.40, 0.05, rgb(38, 40, 47)
      K.lathe(m, "y", x, y, z, seg(12), { { -0.11, 0.090, B }, { 0.11, 0.108, B }, { 0.11, 0.088, rgb(90, 52, 32) } }, B, rgb(90, 52, 32))
      K.tube(m, { { x, y + 0.06, z + 0.095, 0.020 }, { x, y + 0.055, z + 0.165, 0.020 }, { x, y - 0.045, z + 0.160, 0.020 }, { x, y - 0.06, z + 0.09, 0.020 } }, 6, B)
      K.outline(m, 0.012)
      -- "3:07" als rote Leuchtziffern
      local R = rgb(255, 90, 90)
      local function bar(u, v, w2, h2) m:box(x - 0.112, y + v - h2, z + u - w2, x - 0.100, y + v + h2, z + u + w2, R) end
      for _, q in ipairs({ { 0.050, 0.045, 0.016, 0.005 }, { 0.050, 0.015, 0.016, 0.005 }, { 0.050, -0.015, 0.016, 0.005 }, { 0.064, 0.015, 0.004, 0.032 }, { 0.026, 0.028, 0.004, 0.004 }, { 0.026, 0.002, 0.004, 0.004 } }) do bar(q[1], q[2], q[3], q[4]) end
      for _, q in ipairs({ { 0.000, 0.045, 0.014, 0.005 }, { 0.000, -0.015, 0.014, 0.005 }, { 0.012, 0.015, 0.004, 0.032 }, { -0.012, 0.015, 0.004, 0.032 }, { -0.044, 0.045, 0.014, 0.005 }, { -0.054, 0.015, 0.004, 0.032 } }) do bar(q[1], q[2], q[3], q[4]) end
      if K.fine then for s = -1, 1, 2 do K.tube(m, { { x + s * 0.03, y + 0.14, z, 0.006 }, { x + s * 0.03 + 0.025, y + 0.20, z, 0.013 }, { x + s * 0.03 - 0.02, y + 0.27, z, 0.013 }, { x + s * 0.03 + 0.01, y + 0.34, z, 0.004 } }, 5, rgb(240, 244, 250)) end end
      return m
    end }

  -- ===== Frau Einhorn, Spielleiterin: seine Idee klappt bei keiner Augenzahl =====

  local CAPE, CAPE2 = rgb(58, 42, 134), rgb(36, 24, 88)
  C.unicorn_skin = { base = "unicorn", swish = -0.95, skirt = true, lining = CAPE2,
    neckwear = function(_, m, r2, y, w)
      r2(CAPE, 0.0, 0.062, w * 1.0) r2(GOLD, -0.045, 0.024, w * 1.10)
      K.outline(m, 0.012)
      -- W20 als Brosche
      local z = w * 1.06
      K.ellipsoid(m, { 0, y - 0.07, z, 0.072, 0.072, 0.050 }, 6, 4, function(nx, ny) return ny > 0.3 and rgb(255, 132, 151) or nx > 0 and rgb(232, 64, 90) or rgb(179, 37, 63) end)
      return K.outline(m, 0.010)
    end,
    extra = function(r, m)
      skirt(r, m, { { 0.02, 0.90 }, { 0.09, 1.20 }, { 0.20, 1.34 }, { 0.45, 1.38 }, { 0.72, 1.44 }, { 0.98, 1.50 } }, 0.98)
      -- grosser W20, zeigt eine 1
      local x, y, z, s = -(r.half or 0.4) - 0.17, 0.40, 0.10, 0.165
      local RD = { rgb(255, 132, 151), rgb(232, 64, 90), rgb(179, 37, 63) }
      local top, bot, a, b = m:vert(x, y + s, z), m:vert(x, y - s, z), {}, {}
      for i = 1, 5 do
        local t = i * 2 * pi / 5
        a[i], b[i] = m:vert(x + sin(t) * s * 0.894, y + s * 0.447, z + cos(t) * s * 0.894), m:vert(x + sin(t + pi / 5) * s * 0.894, y - s * 0.447, z + cos(t + pi / 5) * s * 0.894)
      end
      for i = 1, 5 do
        local j = i % 5 + 1
        m:face(x, y, z, RD[i % 2 + 1], top, a[i], a[j]) m:face(x, y, z, RD[i % 2 + 2], a[i], a[j], b[i]) m:face(x, y, z, RD[i % 2 + 1], b[i], b[j], a[j]) m:face(x, y, z, RD[3], bot, b[i], b[j])
      end
      K.outline(m, 0.012)
      for _, n in ipairs({ { -1, 0.12, 0.10 }, { -0.1, 0.12, 1 } }) do K.poly(m, x + n[1] * s * 0.86, y, z + n[3] * s * 0.86, n, { { -0.016, -0.055 }, { 0.018, -0.055 }, { 0.018, 0.055 }, { -0.016, 0.040 } }, WHITE) end
      return m
    end }

  -- ===== Anmelden =====

  for id, t in pairs(C) do
    local r = {}
    for k, v in pairs(DRV.rig(t.base)) do r[k] = v end
    for k, v in pairs(t) do r[k] = v end
    r.skin, r.half = not t.keepScarf, nil
    r.paint = r.id ~= "dobby" and id or nil
    DRV.add(id, r)
  end
end
