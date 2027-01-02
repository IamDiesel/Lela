-- Lola-Kart 3D · Schoenere Bauteile bei vollen 3D-Details (nur Android und Linux)
--
-- Die Strecken stellen Hindernisse als einfache Kaesten auf (r3d.add_box, R3H.addBoxTex). Hier werden daraus beim Bauen runde
-- Pfosten und Kisten mit gebrochenen Kanten, ohne dass die Strecke etwas davon weiss. Grosse Waende und Haeuser bleiben glatt.
-- Trefferflaechen aendern sich nicht: G.VERGE.watch() merkt sich weiterhin die Masse des Kastens.
--
--   SHAPES.box(art, opt, ...)     wie r3d.add_box, nur mit bestimmter Form: "rock", "log", "carton", "tower"
--   SHAPES.boxTex(art, opt, ...)  dasselbe mit Textur wie R3H.addBoxTex
--   SHAPES.pillar(...)            Runder Holzstamm, z. B. am Tiki-Tor
--   SHAPES.puddle(...)            Pfuetze oder Schneehaufen auf der Fahrbahn
--   SHAPES.curveSign(...)         Kurventafel mit Pfeilen, einfache Fassung: ein farbiges Schild
--
-- Auf dem Tab5 und bei 3D-Details "sparsam" kommt ueberall der einfache Kasten heraus.
return function(G)
  local sin, cos, pi, sqrt, floor, min, max, abs = math.sin, math.cos, math.pi, math.sqrt, math.floor, math.min, math.max, math.abs
  local R3H = G.R3H
  local SHAPES = {}
  G.SHAPES = SHAPES

  local ROUND_MAX = 2.8             -- Pfosten bis zu dieser Dicke werden rund
  local BEVEL_MAX_W, BEVEL_MAX_H = 20, 16   -- groessere Kaesten sind Waende, die aneinanderstossen
  local style, opt                  -- Form des naechsten Kastens, gesetzt von SHAPES.box

  local function active() return G.FOLK ~= nil and G.FOLK.active() end
  SHAPES.active = active

  -- ===== Flaechen =====

  local maxD, texId, uvS            -- gelten fuer den Kasten, der gerade gebaut wird

  --- Viereck (oder Dreieck ohne vierten Punkt), Aussenseite weg vom inneren Punkt (cx, cy, cz)
  local function face(cx, cy, cz, col, tex, a, b, c, d)
    local e1x, e1y, e1z, e2x, e2y, e2z = b[1] - a[1], b[2] - a[2], b[3] - a[3], c[1] - a[1], c[2] - a[2], c[3] - a[3]
    local nx, ny, nz = e1y * e2z - e1z * e2y, e1z * e2x - e1x * e2z, e1x * e2y - e1y * e2x
    if nx * (a[1] - cx) + ny * (a[2] - cy) + nz * (a[3] - cz) < 0 then
      if d then a, b, c, d = b, a, d, c else b, c = c, b end
    end
    if not d then r3d.add_tri(a[1], a[2], a[3], b[1], b[2], b[3], c[1], c[2], c[3], col, maxD, 0) return end
    if tex and tex > 0 then
      local function len(p, q) return sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2) end
      R3H.addQuadTex(a[1], a[2], a[3], b[1], b[2], b[3], c[1], c[2], c[3], d[1], d[2], d[3], col, maxD, 0, tex, len(a, b) * uvS, len(b, c) * uvS)
    else
      r3d.add_quad(a[1], a[2], a[3], b[1], b[2], b[3], c[1], c[2], c[3], d[1], d[2], d[3], col, maxD, 0)
    end
  end

  --- Farbe (RGB565) aufhellen, k > 0, oder abdunkeln, k < 0
  local function tint(c, k)
    local r, g, b = c >> 11, (c >> 5) & 63, c & 31
    local function f(v, top) return floor(k > 0 and v + (top - v) * k or v * (1 + k)) end
    return (f(r, 31) << 11) | (f(g, 63) << 5) | f(b, 31)
  end

  --- Ring aus n Punkten um die Hochachse
  local function ring(x, y, z, rx, rz, n)
    local p = {}
    for i = 1, n do local a = (i - 0.5) * 2 * pi / n; p[i] = { x + sin(a) * rx, y, z + cos(a) * rz } end
    return p
  end

  local function cap(p, cy, x, z, col)
    for i = 2, #p - 1, 2 do face(x, cy, z, col, nil, p[1], p[i], p[i + 1], (i + 2 <= #p) and p[i + 2] or nil) end
  end

  -- ===== Formen =====

  local function post(x0, y0, z0, x1, y1, z1, cT, cX, cZ, mask, n)
    local x, z, rx, rz = (x0 + x1) / 2, (z0 + z1) / 2, (x1 - x0) * 0.52, (z1 - z0) * 0.52
    local my, open = (y0 + y1) / 2, mask & 1 == 0
    local b = open and 0 or min(0.35 * rx, 0.25 * (y1 - y0))
    local lo, hi = ring(x, y0, z, rx, rz, n), ring(x, y1 - b, z, rx, rz, n)
    for i = 1, n do
      local j, a = i % n + 1, i * 2 * pi / n
      face(x, my, z, (sin(a) ^ 2 > 0.5) and cX or cZ, texId, hi[i], hi[j], lo[j], lo[i])
    end
    if open then return end
    local top = ring(x, y1, z, rx - b, rz - b, n)
    for i = 1, n do local j = i % n + 1; face(x, my, z, tint(cT, 0.12), nil, top[i], top[j], hi[j], hi[i]) end
    cap(top, my, x, z, cT)
  end

  --- Kiste mit gebrochenen Kanten: die Kante faengt etwas mehr Licht als die Seiten
  local function crate(x0, y0, z0, x1, y1, z1, cT, cX, cZ, cB, mask, tT, tS, b)
    local mx, my, mz, ye = (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2, y1 - b
    local eT = tT > 0 and tT or tS
    local function edge(c) return tS > 0 and c or tint(c, 0.16) end
    local eX, eZ = edge(tT == 0 and cT or cX), edge(tT == 0 and cT or cZ)
    if tS > 0 and tT == 0 then eX, eZ = cX, cZ end
    face(mx, my, mz, cT, tT, { x0 + b, y1, z1 - b }, { x1 - b, y1, z1 - b }, { x1 - b, y1, z0 + b }, { x0 + b, y1, z0 + b })
    if mask & 2 ~= 0 then face(mx, my, mz, cB, nil, { x0, y0, z0 }, { x1, y0, z0 }, { x1, y0, z1 }, { x0, y0, z1 }) end
    for s = -1, 1, 2 do
      local x, xi, z, zi = s < 0 and x0 or x1, s < 0 and x0 + b or x1 - b, s < 0 and z0 or z1, s < 0 and z0 + b or z1 - b
      face(mx, my, mz, cX, tS, { x, ye, z0 + b }, { x, ye, z1 - b }, { x, y0, z1 - b }, { x, y0, z0 + b })
      face(mx, my, mz, cZ, tS, { x0 + b, ye, z }, { x1 - b, ye, z }, { x1 - b, y0, z }, { x0 + b, y0, z })
      face(mx, my, mz, eX, eT, { xi, y1, z0 + b }, { xi, y1, z1 - b }, { x, ye, z1 - b }, { x, ye, z0 + b })
      face(mx, my, mz, eZ, eT, { x0 + b, y1, zi }, { x1 - b, y1, zi }, { x1 - b, ye, z }, { x0 + b, ye, z })
      for t = -1, 1, 2 do                       -- stehende Kanten und Ecken
        local z2, z2i = t < 0 and z0 or z1, t < 0 and z0 + b or z1 - b
        face(mx, my, mz, edge(cX), tS, { x, ye, z2i }, { xi, ye, z2 }, { xi, y0, z2 }, { x, y0, z2i })
        face(mx, my, mz, eX, nil, { x, ye, z2i }, { xi, ye, z2 }, { xi, y1, z2i })
      end
    end
  end

  --- Findling: verbeulte Kugel, die halb im Boden steckt. Jeder sieht anders aus, aber immer gleich.
  local function rock(x0, y0, z0, x1, y1, z1, cT, cX)
    local x, z, rx, rz, h = (x0 + x1) / 2, (z0 + z1) / 2, (x1 - x0) * 0.60, (z1 - z0) * 0.60, y1 - y0
    local function bump(i, k)
      local v = sin(x * 3.7 + z * 5.3 + i * 12.9898 + k * 78.233) * 43758.5453
      return 0.80 + 0.36 * (v - floor(v))
    end
    local n, rows = 7, {}
    for k, q in ipairs({ { 0.0, 0.92 }, { 0.42, 1.0 }, { 0.80, 0.68 } }) do
      rows[k] = {}
      for i = 1, n do
        local a, r = (i + x % 1) * 2 * pi / n, q[2] * bump(i, k)
        rows[k][i] = { x + sin(a) * rx * r, y0 + h * q[1] * ((k == 1) and 1 or bump(i, k + 7)), z + cos(a) * rz * r }
      end
    end
    local my, top = y0 + h * 0.35, { x + rx * 0.1, y0 + h * 1.02, z }
    for i = 1, n do
      local j, m = i % n + 1, tint(cX, (bump(i, 11) - 0.98) * 0.7)
      for k = 1, 2 do face(x, my, z, (k == 1) and m or tint(m, 0.10), nil, rows[k + 1][i], rows[k + 1][j], rows[k][j], rows[k][i]) end
      face(x, my, z, tint(cT, (bump(i, 12) - 0.98) * 0.6 + 0.08), nil, rows[3][i], rows[3][j], top)
    end
  end

  --- Baumstamm: opt.tx, opt.tz = Richtung, opt.len = Laenge. cT = Farbe obenauf (Schnee), cZ = Rinde, cX = dunkle Rinde
  local function log(x0, y0, z0, x1, y1, z1, cT, cX, cZ)
    local x, y, z, n = (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2, 9
    local r, h = opt.r or (y1 - y0) / 2, (opt.len or 3) / 2
    local tx, tz = opt.tx, opt.tz
    local A, B, ia, ib = {}, {}, {}, {}
    local function at(s, a, k) return { x + tx * s + tz * sin(a) * k, y + cos(a) * k, z + tz * s - tx * sin(a) * k } end
    for i = 1, n do
      local a = (i - 0.5) * 2 * pi / n
      A[i], B[i], ia[i], ib[i] = at(-h, a, r), at(h, a, r), at(-h - 0.02, a, r * 0.78), at(h + 0.02, a, r * 0.78)
    end
    for i = 1, n do
      local j = i % n + 1
      local up = cos(i * 2 * pi / n)
      face(x, y, z, (up > 0.7) and cT or (i % 2 == 0) and cZ or cX, nil, A[i], A[j], B[j], B[i])
      face(x, y, z, tint(cX, -0.15), nil, A[i], A[j], ia[j], ia[i]); face(x, y, z, tint(cX, -0.15), nil, B[i], B[j], ib[j], ib[i])
    end
    local wood = gfx.rgb(226, 186, 128)
    for i = 2, n - 1, 2 do
      face(x, y, z, wood, nil, ia[1], ia[i], ia[i + 1], ia[i + 2]); face(x, y, z, wood, nil, ib[1], ib[i], ib[i + 1], ib[i + 2])
    end
  end

  --- Offener Karton: vier Klappen, innen dunkel, mit Klebeband
  local function carton(x0, y0, z0, x1, y1, z1, cX, cB, tS)
    local mx, my, mz, w = (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2, min(x1 - x0, z1 - z0) * 0.42
    local function flap(ax, az, bx, bz, ox, oz, up)
      R3H.addQuadTex(ax + ox * w, y1 + up * w, az + oz * w, bx + ox * w, y1 + up * w, bz + oz * w, bx, y1, bz, ax, y1, az, cX, maxD, 1, tS, 5 * uvS, w * uvS)
    end
    for s = -1, 1, 2 do
      local x, z = s < 0 and x0 or x1, s < 0 and z0 or z1
      face(mx, my, mz, cX, tS, { x, y1, z0 }, { x, y1, z1 }, { x, y0, z1 }, { x, y0, z0 })
      face(mx, my, mz, cX, tS, { x0, y1, z }, { x1, y1, z }, { x1, y0, z }, { x0, y0, z })
      r3d.add_quad(x + s * 0.05, y1, mz - 0.28, x + s * 0.05, y1, mz + 0.28, x + s * 0.05, y1 - 1.6, mz + 0.28, x + s * 0.05, y1 - 1.6, mz - 0.28, tint(cB, 0.45), maxD, 1)
      flap(x, z0, x, z1, s * 0.85, 0, 0.30 + 0.25 * s)
      flap(x0, z, x1, z, 0, s * 0.80, 0.35 - 0.3 * s)
    end
    r3d.add_quad(x0, y1 - 0.7, z1, x1, y1 - 0.7, z1, x1, y1 - 0.7, z0, x0, y1 - 0.7, z0, tint(cB, -0.45), maxD, 1)
  end

  -- ===== Einhaengen =====

  local rawBox, rawBoxTex = r3d and r3d.add_box, r3d and r3d.add_box_tex

  --- true, wenn der Kasten hier als schoenere Form gebaut wurde
  local function build(x0, y0, z0, x1, y1, z1, cT, cX, cZ, cB, dist, mask, flg, tT, tS, uv)
    if not active() or (flg or 0) & 2 ~= 0 and not style then return false end
    if x1 < x0 then x0, x1 = x1, x0 end
    if y1 < y0 then y0, y1 = y1, y0 end
    if z1 < z0 then z0, z1 = z1, z0 end
    mask, tT, tS = mask or 63, tT or 0, tS or 0
    maxD, texId, uvS = dist or 0, tS, uv or 0.06
    local w, h, d = x1 - x0, y1 - y0, z1 - z0
    if style == "rock" then rock(x0, y0, z0, x1, y1, z1, cT, cX) return true end
    if style == "log" then log(x0, y0, z0, x1, y1, z1, cT, cX, cZ) return true end
    if style == "carton" then carton(x0, y0, z0, x1, y1, z1, cX, cB, tS) return true end
    if style == "tower" then post(x0, y0, z0, x1, y1, z1, cT, cX, cZ, mask, 12) return true end
    if mask & 60 ~= 60 then return false end
    local thin, thick = min(w, d), max(w, d)
    if tS == 0 and thin > 0.2 and thick < thin * 1.3 and thick <= ROUND_MAX and h >= (thick <= 1.2 and 0.5 or 2.2) * thick then
      post(x0, y0, z0, x1, y1, z1, cT, cX, cZ, mask, (thick > 0.8) and 10 or 7)
      return true
    end
    if mask & 1 == 0 or min(thin, h) < 0.5 or thick > BEVEL_MAX_W or h > BEVEL_MAX_H then return false end
    crate(x0, y0, z0, x1, y1, z1, cT, cX, cZ, cB, mask, tT, tS, max(0.08, min(0.42, 0.15 * min(thin, h))))
    return true
  end

  if rawBox and G.FOLK and G.FOLK.capable then
    r3d.add_box = function(...) if not build(...) then return rawBox(...) end end
    if rawBoxTex then r3d.add_box_tex = function(...) if not build(...) then return rawBoxTex(...) end end end
  end

  function SHAPES.box(art, o, ...) style, opt = art, o; r3d.add_box(...); style = nil end
  function SHAPES.boxTex(art, o, ...) style, opt = art, o; R3H.addBoxTex(...); style = nil end

  --- Runder Stamm mit zwei Holztoenen im Wechsel, ohne eigenen Eintrag bei den Hindernissen (die Strecke meldet ihn selbst)
  function SHAPES.pillar(x, z, y0, y1, r, a, b, dist)
    maxD, texId, uvS = dist, 0, 0.06
    local n, my = 12, (y0 + y1) / 2
    local lo, hi = ring(x, y0, z, r, r, n), ring(x, y1, z, r, r, n)
    for i = 1, n do local j = i % n + 1; face(x, my, z, (i % 2 == 0) and a or b, nil, hi[i], hi[j], lo[j], lo[i]) end
    cap(hi, my, x, z, a)
  end

  --- Pfuetze oder Schneehaufen auf der Fahrbahn zwischen den Segmenten s0 und s1.
  -- lane = Mitte (Anteil der halben Fahrbahnbreite), lift = Hoehe ueber der Fahrbahn.
  -- o.slot = freier Texturplatz fuer durchsichtiges Wasser, sonst o.col = Farbe (Milch); o.rim = nasser Rand;
  -- o.heap = Hoehe eines Schneehaufens. false = die Strecke malt ihr einfaches Feld.
  -- o.hole = bei trockenem Wetter ein Schlagloch: fest gebaut wird nur der Krater, das Wasser darin steigt und faellt
  -- (render/atmosphere.lua).
  -- Der Fleck deckt die Trefferflaeche (ein Rechteck) ab: Wer ihn nicht beruehrt, wird auch nicht nass.
  function SHAPES.puddle(s0, s1, lane, lift, dist, o)
    if not active() then return false end
    local HALF, ROWS = 0.36, 10
    local seed = s0.wx * 0.37 + s0.wz * 0.61
    local function wob(a, k) return sin(a * 2 + seed) * 0.05 + sin(a * 3 + seed * 1.7 + k) * 0.045 + sin(a * 5 + seed * 2.3) * 0.025 end
    -- u laengs 0..1, v quer -1..1 (in halben Fleckbreiten)
    local function p(u, v, y)
      local q = lane + v * HALF
      local a, b = q * s0.hw, q * s1.hw
      local ax, az, bx, bz = s0.wx + s0.rx * a, s0.wz + s0.rz * a, s1.wx + s1.rx * b, s1.wz + s1.rz * b
      return ax + (bx - ax) * u, s0.wy + (s1.wy - s0.wy) * u + y, az + (bz - az) * u
    end
    local function quad(u0, l0, r0, u1, l1, r1, y, col, tex)
      local ax, ay, az = p(u1, l1, y); local bx, by, bz = p(u1, r1, y); local cx, cy, cz = p(u0, r0, y); local dx, dy, dz = p(u0, l0, y)
      if tex then R3H.addQuadTex(ax, ay, az, bx, by, bz, cx, cy, cz, dx, dy, dz, col, dist, 1, tex, 1, 1)
      else r3d.add_quad(ax, ay, az, bx, by, bz, cx, cy, cz, dx, dy, dz, col, dist, 1) end
    end
    -- Umriss: gerundetes Rechteck mit unruhigem Rand; grow = Vergroesserung
    local function edge(t, side, grow)
      local a = side * (1 - t) * pi / 2                       -- t = -1..1 laengs
      local w = (1 - abs(t) ^ 3.2) ^ (1 / 3.2)
      return side * w * (1.10 + wob(a, side)) * grow
    end
    local function blob(grow, y, col, tex)
      local stretch = 0.56 * grow
      local pu, pl, pr
      for k = 0, ROWS do
        local t = -cos(k / ROWS * pi)
        local u, l, r = 0.5 + t * stretch, edge(t, -1, grow), edge(t, 1, grow)
        if pu then quad(pu, pl, pr, u, l, r, y, col, tex) end
        pu, pl, pr = u, l, r
      end
    end
    s0.puddleOf = o.heap and "snow" or not o.slot and o.col or nil      -- was herausspritzt (render/ground_cover.lua): Schnee, eine Farbe, nil = Wasser
    if o.heap then                                            -- Schneehaufen: Kuppe aus Ringen
      local N, RINGS = 12, { { 1.12, 0 }, { 0.86, 0.42 }, { 0.52, 0.84 }, { 0.20, 1.0 } }
      local function at(i, ring)
        local a = i * 2 * pi / N
        local c, s = cos(a), sin(a)
        local e = (abs(c) ^ 3 + abs(s) ^ 3) ^ (-1 / 3) * (1 + wob(a, ring)) * RINGS[ring][1]
        return { p(0.5 + s * e * 0.5, c * e, lift + o.heap * RINGS[ring][2] * (1 + wob(a * 2, 3))) }
      end
      local mx, my, mz = p(0.5, 0, -3)
      maxD, texId = dist, 0
      for i = 0, N - 1 do
        for k = 1, 3 do
          face(mx, my, mz, tint(o.col, -0.03 * (3 - k) - 0.05 * (1 + sin(i * 2 * pi / N + 0.8))), nil, at(i, k), at(i + 1, k), at(i + 1, k + 1), at(i, k + 1))
        end
        face(mx, my, mz, o.col, nil, at(i, 4), at(i + 1, 4), { p(0.5, 0, lift + o.heap * 1.04) })
      end
      return true
    end
    local tex = o.slot and G.LIQUID and r3d.set_tex_liquid and o.slot or nil
    if tex then G.LIQUID.set(tex, "puddle") end
    s0.pothole = nil
    if o.hole and tex and G.ATMO.level() > 0 then
      blob(1.13, lift, tint(o.rim, 0.30))                       -- broeckelige Kante, dahinter wird es stufenweise tiefer
      blob(1.0, lift + 0.03, tint(o.rim, -0.14))
      blob(0.80, lift + 0.05, tint(o.rim, -0.32))
      blob(0.52, lift + 0.07, tint(o.rim, -0.48))
      for k = 1, 7 do                                           -- Brocken im Loch und daneben
        local a, far = seed * 5 + k * 2.4, (k % 3 == 0) and 1.32 or 0.45 + 0.07 * k
        local u, v, r = 0.5 + sin(a) * 0.5 * far, cos(a) * far, 0.035 + 0.02 * (k % 2)
        quad(u - r, v - r * 1.6, v + r, u + r, v - r, v + r * 1.7, lift + 0.09, tint(o.rim, (k % 2 == 0) and 0.32 or 0.10))
      end
      local cx, cy, cz = p(0.5, 0, lift + 0.12)
      G.ATMO.addPool(s0, tex, cx, cy, cz, dist, function(m)     -- Wasserflaeche rund um die Mitte des Lochs
        local pa, pb
        for k = 0, ROWS do
          local t = -cos(k / ROWS * pi)
          local function pt(side) local x, y, z = p(0.5 + t * 0.56, edge(t, side, 1), lift + 0.12) return m:vert(x - cx, y - cy, z - cz) end
          local a, b = pt(-1), pt(1)
          if pa then m:face(0, -10, 0, G.C.white, pa, pb, b, a) end
          pa, pb = a, b
        end
      end)
      s0.pothole = true
      return true
    end
    if o.rim then blob(1.10, lift, o.rim) end
    blob(1.0, lift + 0.05, tex and G.C.white or o.col or G.C.puddle, tex)
    for k = 1, 3 do                                           -- ein paar Spritzer daneben
      local a = seed * 3 + k * 2.2
      local u, v, r = 0.5 + sin(a) * 0.68, cos(a) * 1.34, 0.10 + 0.05 * (k % 2)
      quad(u - r, v - r * 0.55, v + r * 0.55, u, v - r * 1.3, v + r * 1.3, lift + 0.03, tex and G.C.white or o.col or G.C.puddle, tex)
      quad(u, v - r * 1.3, v + r * 1.3, u + r, v - r * 0.55, v + r * 0.55, lift + 0.03, tex and G.C.white or o.col or G.C.puddle, tex)
    end
    if not tex then                                           -- Lichtkante auf undurchsichtigen Pfuetzen
      local hi = tint(o.col or G.C.puddle, 0.45)
      quad(0.70, -0.62, -0.40, 0.80, -0.50, -0.16, lift + 0.09, hi); quad(0.58, -0.72, -0.60, 0.70, -0.62, -0.46, lift + 0.09, hi)
    end
    return true
  end

  --- Kurventafel quer zur Fahrbahn. (x, z) = Mitte, s = Segment, dir = 1 Rechtskurve, -1 Linkskurve, w = halbe Breite
  --- foot = Fuss der Pfosten unter s.wy (Hang), false = haengt an der Wand. Mit foot hat die Tafel auch auf dem Tab5 Pfeile.
  function SHAPES.curveSign(x, z, s, y0, y1, w, dir, c, dist, foot)
    local function p(u, y, d) return x + s.rx * u - s.tx * d, y, z + s.rz * u - s.tz * d end
    local function plate(u0, v0, u1, v1, d, col, flg)
      local ax, ay, az = p(u0, v1, d); local bx, by, bz = p(u1, v1, d); local cx, cy, cz = p(u1, v0, d); local dx, dy, dz = p(u0, v0, d)
      r3d.add_quad(ax, ay, az, bx, by, bz, cx, cy, cz, dx, dy, dz, col, dist, flg)
    end
    if not active() and foot == nil then plate(-w, y0, w, y1, 0, c, 2) return end
    local C = G.C
    for k = -1, foot == false and -2 or 1, active() and 2 or 3 do
      local px, _, pz = p(k * w * 0.6, 0, -0.12)
      r3d.add_box(px - 0.11, s.wy - (foot or 0.4), pz - 0.11, px + 0.11, y1 - 0.1, pz + 0.11, C.padDark, C.pole or C.white, C.padDark, C.padDark, dist, 61, 0)
    end
    y0 = max(y0, s.wy + 0.7)
    w = max(w, (y1 - y0) * 0.85)
    plate(-w - 0.12, y0 - 0.12, w + 0.12, y1 + 0.12, 0, C.white, 1)
    plate(-w, y0, w, y1, 0.07, c, 1)
    local h, m, t = (y1 - y0) * 0.38, (y0 + y1) / 2, (y1 - y0) * 0.30
    for k = -1, 1, 2 do                         -- zwei Pfeilwinkel
      local u = k * w * 0.42 - dir * h * 0.5
      for v = -1, 1, 2 do
        local ax, ay, az = p(u - dir * t * 0.5, m + v * h, 0.14); local bx, by, bz = p(u + dir * t * 0.5, m + v * h, 0.14)
        local cx, cy, cz = p(u + dir * (h + t * 0.5), m, 0.14); local dx, dy, dz = p(u + dir * (h - t * 0.5), m, 0.14)
        r3d.add_quad(ax, ay, az, bx, by, bz, cx, cy, cz, dx, dy, dz, C.padDark, dist, 1)
      end
    end
  end

  -- ===== Bewegliche Dinge: feinere Fassungen (render/folk.lua tauscht sie beim Streckenbau ein) =====

  local BETTER = G.FOLK and G.FOLK.better
  if not BETTER then return end
  local C = G.C

  --- Wuerfel mit gebrochenen Kanten um den Ursprung: Seiten c, Deckel und Boden rim, Kanten hell
  local function softCube(m, h, b, c, rim, line)
    local function corner(sx, sy, sz)
      return m:vert(sx * h, sy * (h - b), sz * (h - b)), m:vert(sx * (h - b), sy * h, sz * (h - b)), m:vert(sx * (h - b), sy * (h - b), sz * h)
    end
    local X, Y, Z = {}, {}, {}
    local function id(a, b2, d) return a * 4 + b2 * 2 + d end
    local function s(v) return v * 2 - 1 end
    for a = 0, 1 do for e = 0, 1 do for d = 0, 1 do local i = id(a, e, d); X[i], Y[i], Z[i] = corner(s(a), s(e), s(d)) end end end
    local function quad(col, ...) m:face(0, 0, 0, col, ...) end
    for a = 0, 1 do
      quad(c, X[id(a, 0, 0)], X[id(a, 1, 0)], X[id(a, 1, 1)], X[id(a, 0, 1)])
      quad(rim, Y[id(0, a, 0)], Y[id(1, a, 0)], Y[id(1, a, 1)], Y[id(0, a, 1)])
      quad(c, Z[id(0, 0, a)], Z[id(1, 0, a)], Z[id(1, 1, a)], Z[id(0, 1, a)])
      for e = 0, 1 do
        quad(rim, X[id(a, e, 0)], X[id(a, e, 1)], Y[id(a, e, 1)], Y[id(a, e, 0)])
        quad(rim, Z[id(0, a, e)], Z[id(1, a, e)], Y[id(1, a, e)], Y[id(0, a, e)])
        quad(line, X[id(a, 0, e)], X[id(a, 1, e)], Z[id(a, 1, e)], Z[id(a, 0, e)])
        for d = 0, 1 do quad(rim, X[id(a, e, d)], Y[id(a, e, d)], Z[id(a, e, d)]) end
      end
    end
    return m
  end

  local MARK = { { .30, .20, .70, .32 }, { .58, .32, .72, .48 }, { .43, .46, .60, .62 }, { .43, .69, .60, .82 } }
  local BANG = { { .42, .18, .60, .60 }, { .42, .69, .60, .82 } }
  function BETTER.box(new) return softCube(new(), 0.72, 0.13, C.pink, C.gold, gfx.rgb(255, 150, 200)):sign(0.72, MARK, C.white) end
  function BETTER.fakeBox(new) return softCube(new(), 0.72, 0.13, gfx.rgb(214, 60, 70), C.amber, gfx.rgb(246, 120, 116)):sign(0.72, BANG, C.white) end

  --- Klemmbausteine mit runden Noppen
  function BETTER.bricks(new)
    local m = new()
    local function brick(x, y, z, c, turn)
      local w, d = turn and 0.24 or 0.44, turn and 0.44 or 0.24
      m:box(x - w, y, z - d, x + w, y + 0.32, z + d, c, tint(c, 0.12))
      for i = 0, 3 do
        local a, b = (i % 2) * 2 - 1, (i // 2) * 2 - 1
        m:prism(8, x + a * w * 0.5, z + b * d * 0.5, y + 0.32, 0.095, y + 0.42, 0.095, tint(c, -0.10), tint(c, 0.22))
      end
    end
    brick(-0.55, 0, 0.1, C.red); brick(0.50, 0, -0.15, C.blue, true); brick(0.0, 0.42, 0.0, C.amber); brick(-0.05, 0, 0.62, C.green, true)
    return m
  end

  --- Einkaufswagen mit Gitterkorb, runden Rollen und Einkauf
  function BETTER.cart(new)
    local grey, lt, dark = gfx.rgb(150, 160, 176), gfx.rgb(214, 222, 234), gfx.rgb(38, 44, 58)
    local m = new()
    local function basket(y, w, z0, z1)
      for s = -1, 1, 2 do m:limb(s * w, y, z0, 0.035, s * w, y, z1, 0.035, lt, 4) end
      m:limb(-w, y, z0, 0.035, w, y, z0, 0.035, lt, 4):limb(-w, y, z1, 0.035, w, y, z1, 0.035, lt, 4)
    end
    basket(0.56, 0.52, -0.82, 0.80); basket(0.86, 0.60, -0.92, 0.92); basket(1.20, 0.68, -1.00, 1.04)
    for k = 0, 5 do                                 -- Staebe
      local z = -0.82 + k * 0.324
      for s = -1, 1, 2 do m:limb(s * 0.52, 0.56, z, 0.022, s * 0.68, 1.20, z * 1.24, 0.022, grey, 3) end
    end
    for k = -2, 2 do m:limb(k * 0.22, 0.56, 0.80, 0.022, k * 0.28, 1.20, 1.04, 0.022, grey, 3):limb(k * 0.22, 0.56, -0.82, 0.022, k * 0.28, 1.20, -1.00, 0.022, grey, 3) end
    m:box(-0.50, 0.50, -0.80, 0.50, 0.55, 0.78, grey)
    for s = -1, 1, 2 do
      m:limb(s * 0.62, 1.20, -0.98, 0.04, s * 0.62, 1.50, -1.24, 0.04, lt, 5):limb(s * 0.46, 0.22, -0.72, 0.04, s * 0.50, 0.54, -0.78, 0.04, lt, 5)
      for _, z in ipairs({ -0.72, 0.70 }) do m:limb(s * 0.46 - 0.05, 0.14, z, 0.14, s * 0.46 + 0.05, 0.14, z, 0.14, dark, 9, dark, dark) end
      m:limb(s * 0.46, 0.22, -0.72, 0.04, s * 0.46, 0.22, 0.70, 0.04, grey, 5)
    end
    m:limb(-0.70, 1.50, -1.24, 0.07, 0.70, 1.50, -1.24, 0.07, C.red, 8, C.red, C.red)
    m:box(-0.42, 0.56, -0.60, 0.02, 1.42, -0.10, C.orange, gfx.rgb(255, 200, 120)):box(-0.40, 0.80, -0.62, 0.0, 1.16, -0.59, C.white)
    m:prism(9, 0.26, 0.30, 0.56, 0.20, 1.24, 0.20, C.green, lt):prism(9, 0.26, 0.30, 0.74, 0.21, 1.06, 0.21, C.white)
    m:prism(8, -0.24, 0.42, 0.56, 0.15, 1.20, 0.15, C.padCyan):prism(8, -0.24, 0.42, 1.20, 0.15, 1.42, 0.06, C.padCyan):prism(8, -0.24, 0.42, 1.42, 0.07, 1.54, 0.07, C.blue, C.blue)
    m:ball(0.28, 1.10, -0.36, 0.20, 8, 5, C.red)
    return m
  end

  --- Verkehrshuetchen und Reifenstapel (Hoehe 1)
  function BETTER.cone(new)
    local m = new():box(-0.34, 0, -0.34, 0.34, 0.06, 0.34, gfx.rgb(206, 92, 22), C.orange)
    local r = function(y) return 0.27 - y * 0.24 end
    for _, q in ipairs({ { 0.06, 0.34, C.orange }, { 0.34, 0.52, C.white }, { 0.52, 0.66, C.orange }, { 0.66, 0.78, C.white }, { 0.78, 0.98, C.orange } }) do
      m:prism(12, 0, 0, q[1], r(q[1]), q[2], r(q[2]), q[3], q[2] > 0.9 and gfx.rgb(150, 60, 16) or nil)
    end
    return m
  end
  function BETTER.tires(new)
    local m, dark = new(), gfx.rgb(40, 44, 56)
    for k = 0, 2 do
      local y, x, z = k / 3, (k == 1) and 0.05 or 0, (k == 2) and 0.05 or 0
      local band = (k == 1) and C.white or (k == 0) and C.red or dark
      m:prism(12, x, z, y, 0.54, y + 0.07, 0.63, dark):prism(12, x, z, y + 0.07, 0.63, y + 0.25, 0.63, function(i) return (k < 2) and band or (i % 2 == 0) and dark or gfx.rgb(58, 64, 78) end)
      m:prism(12, x, z, y + 0.25, 0.63, y + 1 / 3, 0.54, dark, (k == 2) and gfx.rgb(18, 20, 28) or dark)
    end
    m:prism(12, 0, 0.05, 1.0, 0.54, 0.93, 0.33, gfx.rgb(58, 64, 78))
    return m
  end
end
