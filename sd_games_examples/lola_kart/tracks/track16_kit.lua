-- Lola-Kart 3D · Strecke 16 (Miaukyo): Bauteile auf dem Baukasten der Burg (track13_kit.lua)
--
-- Kugeln, Staebe, Leuchtschrift und frame(...): rechnet in Koordinaten eines Bauteils, x = quer, y = hoch, z = nach vorn (Schauseite).
return function(G, K, full)
  local B = {}
  local sin, cos, pi, abs, max, min, sqrt = math.sin, math.cos, math.pi, math.abs, math.max, math.min, math.sqrt
  local T = K.T

  function B.ell(c, rx, ry, rz, seg, rng, col, half)
    local top = half and pi / 2 or pi
    local function p(k, i) local t, a = top * k / rng, 2 * pi * i / seg return { c[1] + rx * sin(t) * cos(a), c[2] + ry * cos(t), c[3] + rz * sin(t) * sin(a) } end
    local was = K.solid
    K.solid = true
    for k = 0, rng - 1 do for i = 0, seg - 1 do
      local a, b, d, e = p(k, i), p(k, i + 1), p(k + 1, i + 1), p(k + 1, i)
      local n = { (d[1] + e[1]) / 2 - c[1], ((a[2] + d[2]) / 2 - c[2]) * 1.2, (d[3] + e[3]) / 2 - c[3] }
      local cc = type(col) == "function" and col(k, i) or col
      if k == 0 then K.tri(a, d, e, cc, n) elseif k == rng - 1 and not half then K.tri(a, b, d, cc, n) else K.quad(a, b, d, e, cc, nil, 1, 1, n) end
    end end
    K.solid = was
  end

  function B.limb(a, ra, b, rb, n, col, tex)
    local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
    local l = sqrt(dx * dx + dy * dy + dz * dz)
    dx, dy, dz = dx / l, dy / l, dz / l
    local ux, uy, uz = 0, 1, 0
    if abs(dy) > .9 then ux, uy = 1, 0 end
    local vx, vy, vz = dy * uz - dz * uy, dz * ux - dx * uz, dx * uy - dy * ux
    local m = sqrt(vx * vx + vy * vy + vz * vz) vx, vy, vz = vx / m, vy / m, vz / m
    ux, uy, uz = vy * dz - vz * dy, vz * dx - vx * dz, vx * dy - vy * dx
    local function p(c, r, i) local t = 2 * pi * i / n local s, k = sin(t) * r, cos(t) * r return { c[1] + ux * k + vx * s, c[2] + uy * k + vy * s, c[3] + uz * k + vz * s } end
    local was = K.solid
    K.solid = true
    for i = 0, n - 1 do
      local t = 2 * pi * (i + .5) / n
      K.quad(p(b, rb, i), p(b, rb, i + 1), p(a, ra, i + 1), p(a, ra, i), type(col) == "function" and col(i) or col, tex, 1, max(1, l / 6), { ux * cos(t) + vx * sin(t), uy * cos(t) + vy * sin(t), uz * cos(t) + vz * sin(t) })
    end
    K.solid = was
  end

  -- Buchstaben aus 5 x 5 Kaestchen, jede Zeile eine Zahl von 0 bis 31
  local FONT = { A = { 14, 17, 31, 17, 17 }, B = { 30, 17, 30, 17, 30 }, C = { 15, 16, 16, 16, 15 }, D = { 30, 17, 17, 17, 30 }, E = { 31, 16, 30, 16, 31 }, F = { 31, 16, 30, 16, 16 }, G = { 15, 16, 19, 17, 15 }, H = { 17, 17, 31, 17, 17 },
    I = { 14, 4, 4, 4, 14 }, J = { 15, 2, 2, 18, 12 }, K = { 17, 18, 28, 18, 17 }, L = { 16, 16, 16, 16, 31 }, M = { 17, 27, 21, 17, 17 }, N = { 17, 25, 21, 19, 17 }, O = { 14, 17, 17, 17, 14 }, P = { 30, 17, 30, 16, 16 }, Q = { 14, 17, 21, 18, 13 }, R = { 30, 17, 30, 18, 17 },
    S = { 15, 16, 14, 1, 30 }, T = { 31, 4, 4, 4, 4 }, U = { 17, 17, 17, 17, 14 }, V = { 17, 17, 17, 10, 4 }, W = { 17, 17, 21, 27, 17 }, X = { 17, 10, 4, 10, 17 }, Y = { 17, 10, 4, 4, 4 }, Z = { 31, 2, 4, 8, 31 },
    ["0"] = { 14, 19, 21, 25, 14 }, ["1"] = { 4, 12, 4, 4, 14 }, ["2"] = { 30, 1, 14, 16, 31 }, ["4"] = { 18, 18, 31, 2, 2 }, ["5"] = { 31, 16, 30, 1, 30 }, ["6"] = { 14, 16, 30, 17, 14 }, ["8"] = { 14, 17, 14, 17, 14 },
    ["!"] = { 4, 4, 4, 0, 4 }, ["?"] = { 14, 17, 6, 0, 4 }, ["&"] = { 12, 18, 13, 18, 13 }, ["-"] = { 0, 0, 14, 0, 0 } }

  --- Bauplatz: cx, y, cz = Mitte am Boden, yaw = Blickrichtung der Schauseite
  function B.frame(cx, y, cz, yaw)
    local F = { x = cx, y = y, z = cz, yaw = yaw }
    local c, s = cos(yaw), sin(yaw)
    local function p(x, h, z) return { cx + x * c + z * s, y + h, cz - x * s + z * c } end
    F.p = p
    local function dir(n) return n and { n[1] * c + n[3] * s, n[2], -n[1] * s + n[3] * c } end
    function F.quad(a, b, d, e, col, tex, us, vs, n) K.quad(p(a[1], a[2], a[3]), p(b[1], b[2], b[3]), p(d[1], d[2], d[3]), p(e[1], e[2], e[3]), col, tex, us, vs, dir(n)) end
    function F.tri(a, b, d, col, n) K.tri(p(a[1], a[2], a[3]), p(b[1], b[2], b[3]), p(d[1], d[2], d[3]), col, dir(n)) end
    function F.box(x0, y0, z0, x1, y1, z1, col, tex, sc, cap, capTex)
      local function q(x, z) local a = p(x, 0, z) return { a[1], a[3] } end
      K.prism({ q(x0, z0), q(x1, z0), q(x1, z1), q(x0, z1) }, y + y0, y + y1, col, tex, sc, cap, capTex, true)
    end
    --- Flaeche nach vorn: x0..x1 quer, y0..y1 hoch in der Ebene z
    function F.face(x0, y0, x1, y1, z, col, tex, us, vs) F.quad({ x1, y1, z }, { x0, y1, z }, { x0, y0, z }, { x1, y0, z }, col, tex, us, vs, { 0, 0, 1 }) end
    function F.ell(x, h, z, rx, ry, rz, a, b, col, half) B.ell(p(x, h, z), rx, ry, rz, a, b, col, half) end
    function F.limb(x0, y0, z0, r0, x1, y1, z1, r1, n, col, tex) B.limb(p(x0, y0, z0), r0, p(x1, y1, z1), r1, n, col, tex) end
    --- Zwei Dreiecksohren auf einer Kante (Hoehe h, Breite von -w bis w, Ebene z)
    function F.ears(w, h, z, e, col, inner)
      for q = -1, 1, 2 do
        F.tri({ q * w, h, z }, { q * (w - e), h, z }, { q * (w - e * .35), h + e * 1.05, z }, col)
        if inner and full() then F.tri({ q * (w - e * .22), h + e * .1, z + .05 }, { q * (w - e * .72), h + e * .1, z + .05 }, { q * (w - e * .38), h + e * .72, z + .05 }, inner, { 0, 0, 1 }) end
      end
    end
    --- Leuchtschrift, x = Mitte, h = Oberkante, z = Ebene, s = Groesse eines Kaestchens. down = Buchstaben untereinander
    function F.text(txt, x, h, z, s, col, down, far)
      if not full() then return end
      local w = (down and 5 or #txt * 6 - 1) * s
      local was, md = K.solid, K.maxD
      K.maxD = min(md > 0 and md or 200, far or 200)
      for i = 1, #txt do
        local g = FONT[txt:sub(i, i)]
        local ox, oy = down and 0 or (i - 1) * 6, down and (i - 1) * 6 or 0
        for r = 1, g and 5 or 0 do
          local b = 0
          while b < 5 do
            local e = b
            while e < 5 and g[r] >> (4 - e) & 1 == 1 do e = e + 1 end
            if e > b then
              local x0, x1 = x + w / 2 - (ox + b) * s, x + w / 2 - (ox + e) * s
              F.quad({ x0, h - (oy + r - 1) * s, z }, { x1, h - (oy + r - 1) * s, z }, { x1, h - (oy + r) * s - .02, z }, { x0, h - (oy + r) * s - .02, z }, col, T.NEON, 1, 1, { 0, 0, 1 })
            end
            b = max(e, b + 1)
          end
        end
      end
      K.solid, K.maxD = was, md
    end
    --- Rahmen aus Neonroehren
    function F.tube(x0, y0, x1, y1, z, w, col)
      F.face(x0, y1 - w, x1, y1, z, col, T.NEON) F.face(x0, y0, x1, y0 + w, z, col, T.NEON)
      F.face(x0, y0, x0 + w, y1, z, col, T.NEON) F.face(x1 - w, y0, x1, y1, z, col, T.NEON)
    end
    function F.near(d) K.maxD = full() and d or min(d, 150) end
    return F
  end
  return B
end
