-- Lola-Kart 3D · Baukasten fuer Karts, Mods und Fahrer als 3D-Modell (render/kart3d*.lua)
--
-- Ergaenzt den Baukasten aus models3d.lua (box, limb, face ...) um runde Formen mit Umrisslinie:
--   K.skin(m, ringe, farbe)      Haut ueber Ringe gleicher Punktzahl        K.lathe  Drehteil       K.tube  Schlauch
--   K.ellipsoid(m, e, ...)       e = { x, y, z, rx, ry, rz }                K.spot   Fleck darauf
--   K.hull(m, stationen, farbe)  Karosserie aus Querschnitten entlang z, mit offenem Cockpit
--   K.disc / K.poly / K.paw / K.star   flache Aufkleber mit Blickrichtung   K.outline  Umrisslinie wie im gemalten Bild
return function(G)
  local sin, cos, pi, sqrt, floor, min, max, abs = math.sin, math.cos, math.pi, math.sqrt, math.floor, math.min, math.max, math.abs
  local K = {}
  G.K3KIT = K
  local INK = gfx.rgb(30, 24, 38)     -- Umrisslinie
  K.INK = INK

  local function tint(c, k)           -- k > 0 heller, k < 0 dunkler (RGB565)
    local r, g, b = c >> 11, (c >> 5) & 63, c & 31
    local function f(v, top) return floor((k > 0 and v + (top - v) * k or v * (1 + k)) + 0.5) end
    return (f(r, 31) << 11) | (f(g, 63) << 5) | f(b, 31)
  end

  -- ===== Baukasten =====

  K.fine = true                       -- feine oder einfache Fassung, gilt fuer das Teil, das gerade gebaut wird
  K.tiny = false                      -- noch groeber, fuer die Standbilder ferner Karts
  local function seg(n) return K.fine and n or K.tiny and max(4, floor(n * 0.40 + 0.5)) or max(5, floor(n * 0.55 + 0.5)) end

  --- split: verwundene Vierecke als zwei Dreiecke, sonst haelt der Zeichner manche fuer abgewandt
  --- Schlauch aus Ringen gleicher Punktzahl; ringe[k] = Liste { x, y, z }; col(k, i) oder Farbe; Enden auf Wunsch zu
  local function skin(m, rings, col, capA, capB, split)
    local id, n, mid = {}, #rings[1], {}
    for k, ring in ipairs(rings) do
      id[k] = {}
      local cx, cy, cz = 0, 0, 0
      for i, p in ipairs(ring) do
        id[k][i] = m:vert(p[1], p[2], p[3])
        cx, cy, cz = cx + p[1] / n, cy + p[2] / n, cz + p[3] / n
      end
      mid[k] = { cx, cy, cz }
    end
    for k = 1, #rings - 1 do
      local a, b = mid[k], mid[k + 1]
      local cx, cy, cz = (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2
      for i = 1, n do
        local j = i % n + 1
        local c = type(col) == "function" and col(k, i) or col
        if split then
          m:face(cx, cy, cz, c, id[k][i], id[k][j], id[k + 1][j]) m:face(cx, cy, cz, c, id[k][i], id[k + 1][j], id[k + 1][i])
        else m:face(cx, cy, cz, c, id[k][i], id[k][j], id[k + 1][j], id[k + 1][i]) end
      end
    end
    local function cap(k, other, c)
      for i = 2, n - 1, 2 do m:face(mid[other][1], mid[other][2], mid[other][3], c, id[k][1], id[k][i], id[k][i + 1], i + 2 <= n and id[k][i + 2] or nil) end
    end
    if capA then cap(1, 2, capA) end
    if capB then cap(#rings, #rings - 1, capB) end
    return m
  end

  --- Drehteil um die Querachse (Raeder) oder Laengsachse (Rohre): profil = { { lage, radius, farbe }, ... }
  local function lathe(m, axis, cx, cy, cz, n, prof, capA, capB)
    local rings = {}
    for k, p in ipairs(prof) do
      rings[k] = {}
      for i = 1, n do
        local a = (i - 0.5) * 2 * pi / n
        local u, v = sin(a) * p[2], cos(a) * p[2]
        rings[k][i] = axis == "x" and { cx + p[1], cy + v, cz + u } or axis == "z" and { cx + u, cy + v, cz + p[1] } or { cx + u, cy + p[1], cz + v }
      end
    end
    -- Welche Seite aussen liegt, ergibt sich aus der Laufrichtung des Profils. So stimmen auch flache Kreisringe.
    local id, dir = {}, prof[#prof][1] >= prof[1][1] and 1 or -1
    for k, ring in ipairs(rings) do id[k] = {} for i, p in ipairs(ring) do id[k][i] = m:vert(p[1], p[2], p[3]) end end
    for k = 1, #prof - 1 do
      local p, q = prof[k], prof[k + 1]
      local nl, nr = -(q[2] - p[2]) * dir, (q[1] - p[1]) * dir                    -- Anteil laengs und nach aussen
      local l, r = (p[1] + q[1]) / 2 - nl, (p[2] + q[2]) / 2 - nr
      for i = 1, n do
        local a = i * 2 * pi / n
        local u, v = sin(a) * r, cos(a) * r
        local x, y, z
        if axis == "x" then x, y, z = cx + l, cy + v, cz + u elseif axis == "z" then x, y, z = cx + u, cy + v, cz + l else x, y, z = cx + u, cy + l, cz + v end
        local c = p[3]
        if type(c) == "function" then c = c(i) end
        m:face(x, y, z, c, id[k][i], id[k][i % n + 1], id[k + 1][i % n + 1], id[k + 1][i])
      end
    end
    local function cap(k, away, c)
      local t = { cx, cy, cz }
      t[axis == "x" and 1 or axis == "y" and 2 or 3] = t[axis == "x" and 1 or axis == "y" and 2 or 3] + prof[k][1] + away * dir
      for i = 2, n - 1, 2 do m:face(t[1], t[2], t[3], c, id[k][1], id[k][i], id[k][i + 1], i + 2 <= n and id[k][i + 2] or nil) end
    end
    if capA then cap(1, 1, capA) end
    if capB then cap(#prof, -1, capB) end
    return m
  end

  --- Rohr durch die Punkte pts = { x, y, z, radius }
  local function tube(m, pts, n, col, capA, capB)
    local rings, ux, uy, uz = {}, nil, nil, nil
    for k, p in ipairs(pts) do
      local a, b = pts[max(1, k - 1)], pts[min(#pts, k + 1)]
      local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
      local l = sqrt(dx * dx + dy * dy + dz * dz); dx, dy, dz = dx / l, dy / l, dz / l
      -- Querrichtung vom vorigen Ring mitnehmen, sonst verdrillt sich der Schlauch
      if ux then local q = ux * dx + uy * dy + uz * dz; ux, uy, uz = ux - q * dx, uy - q * dy, uz - q * dz
      elseif abs(dy) > 0.9 then ux, uy, uz = 0, dz, -dy
      else ux, uy, uz = dz, 0, -dx end
      local ul = sqrt(ux * ux + uy * uy + uz * uz); ux, uy, uz = ux / ul, uy / ul, uz / ul
      local vx, vy, vz = dy * uz - dz * uy, dz * ux - dx * uz, dx * uy - dy * ux
      rings[k] = {}
      for i = 1, n do
        local t = i * 2 * pi / n
        local s, c = sin(t) * p[4], cos(t) * p[4]
        rings[k][i] = { p[1] + ux * c + vx * s, p[2] + uy * c + vy * s, p[3] + uz * c + vz * s }
      end
    end
    return skin(m, rings, col, capA, capB)
  end

  --- Ellipsoid, e = { x, y, z, rx, ry, rz }; col(nx, ny, nz) nach der Richtung vom Mittelpunkt
  local function ellipsoid(m, e, n, rings, col)
    local x, y, z, rx, ry, rz = e[1], e[2], e[3], e[4], e[5], e[6]
    local top, bot, id = m:vert(x, y + ry, z), m:vert(x, y - ry, z), {}
    for k = 1, rings - 1 do
      local t = pi * k / rings
      id[k] = {}
      for i = 1, n do
        local a = (i - 0.5) * 2 * pi / n
        id[k][i] = m:vert(x + sin(a) * sin(t) * rx, y + cos(t) * ry, z + cos(a) * sin(t) * rz)
      end
    end
    for k = 1, rings do
      local t = pi * (k - 0.5) / rings
      for i = 1, n do
        local j, a = i % n + 1, i * 2 * pi / n
        local c = type(col) == "function" and col(sin(a) * sin(t), cos(t), cos(a) * sin(t)) or col
        if k == 1 then m:face(x, y, z, c, top, id[1][i], id[1][j])
        elseif k == rings then m:face(x, y, z, c, bot, id[k - 1][i], id[k - 1][j])
        else m:face(x, y, z, c, id[k - 1][i], id[k - 1][j], id[k][j], id[k][i]) end
      end
    end
    return m
  end

  --- Fleck auf einem Ellipsoid, schmiegt sich an: Mitte (h = seitlich, v = hoch, Bogenmass, 0 = vorn), halbe Achsen a, b
  local function spot(m, e, h, v, a, b, lift, col, n, tilt)
    local function at(du, dv)
      if tilt then du, dv = du * cos(tilt) - dv * sin(tilt), du * sin(tilt) + dv * cos(tilt) end
      local hh, vv = h + du / max(0.3, cos(v)), v + dv
      return m:vert(e[1] + sin(hh) * cos(vv) * e[4] * lift, e[2] + sin(vv) * e[5] * lift, e[3] + cos(hh) * cos(vv) * e[6] * lift)
    end
    local c, p = at(0, 0), {}
    for i = 1, n do local t = i * 2 * pi / n; p[i] = at(cos(t) * a, sin(t) * b) end
    for i = 1, n, 2 do m:face(e[1], e[2], e[3], col, c, p[i], p[i % n + 1], p[(i + 1) % n + 1]) end
    return m
  end

  --- Umrisslinie wie im gemalten Bild: dieselbe Form etwas groesser, dunkel und nach innen gekehrt.
  --- twisted: Vierecke sind verwunden und muessen als zwei Dreiecke gezeichnet werden
  --- Gilt fuer alles, was seit dem letzten Aufruf dazukam.
  local function outline(m, t, twisted)
    if not K.fine then return m end
    local v, f, from, nf = m.v, m.f, (m.lined or 0) + 1, #m.f
    local at, N = {}, {}
    local function key(i) return floor(v[i * 3 - 2] * 200 + 0.5) * 4000000 + floor(v[i * 3 - 1] * 200 + 0.5) * 2000 + floor(v[i * 3] * 200 + 0.5) end
    for i = from, nf, 5 do
      local a, b, c = f[i], f[i + 1], f[i + 2]
      local ax, ay, az = v[a * 3 - 2], v[a * 3 - 1], v[a * 3]
      local ux, uy, uz = v[b * 3 - 2] - ax, v[b * 3 - 1] - ay, v[b * 3] - az
      local wx, wy, wz = v[c * 3 - 2] - ax, v[c * 3 - 1] - ay, v[c * 3] - az
      local nx, ny, nz = uy * wz - uz * wy, uz * wx - ux * wz, ux * wy - uy * wx
      local l = sqrt(nx * nx + ny * ny + nz * nz)
      if l > 0 then
        for q = 0, 3 do
          local p = f[i + q]
          if p > 0 then
            local k = key(p)
            local s = N[k] or { 0, 0, 0 }; N[k] = s
            s[1], s[2], s[3] = s[1] + nx / l, s[2] + ny / l, s[3] + nz / l
          end
        end
      end
    end
    local function out(p)
      if p == 0 then return 0 end
      if not at[p] then
        local s = N[key(p)] or { 0, 1, 0 }
        local l = max(0.001, sqrt(s[1] ^ 2 + s[2] ^ 2 + s[3] ^ 2))
        at[p] = m:vert(v[p * 3 - 2] + s[1] / l * t, v[p * 3 - 1] + s[2] / l * t, v[p * 3] + s[3] / l * t)
      end
      return at[p]
    end
    for i = from, nf, 5 do
      local a, b, c, d = out(f[i]), out(f[i + 1]), out(f[i + 2]), out(f[i + 3])
      local n = #f
      if d == 0 then f[n + 1], f[n + 2], f[n + 3], f[n + 4], f[n + 5] = a, c, b, 0, INK
      elseif twisted then
        f[n + 1], f[n + 2], f[n + 3], f[n + 4], f[n + 5] = a, c, b, 0, INK
        f[n + 6], f[n + 7], f[n + 8], f[n + 9], f[n + 10] = a, d, c, 0, INK
      else f[n + 1], f[n + 2], f[n + 3], f[n + 4], f[n + 5] = a, d, c, b, INK end
    end
    m.lined = #f
    return m
  end

  -- ===== Karosserie aus Querschnitten =====

  --- Querschnitt bei z: halbe Breite w, Unterkante y0, Oberkante y1. floor ~= nil: offenes Cockpit mit Boden in dieser Hoehe.
  --- s = halbe Breite des Mittelstreifens
  local function section(z, w, y0, y1, open, s)
    s = s or 0.15
    local h, q = y1 - y0, nil
    if open then
      local wi = w - 0.17
      q = { { s, open }, { wi, open + 0.02 }, { wi + 0.05, y1 }, { w, y1 - h * 0.12 }, { w * 0.95, y0 + h * 0.16 }, { w * 0.72, y0 } }
    else
      q = { { min(s, w * 0.6), y1 }, { w * 0.70, y1 - h * 0.05 }, { w * 0.94, y1 - h * 0.20 }, { w, y0 + h * 0.52 }, { w * 0.95, y0 + h * 0.16 }, { w * 0.72, y0 } }
    end
    local r = {}
    for i = 1, 6 do r[i] = { q[i][1], q[i][2], z } r[13 - i] = { -q[i][1], q[i][2], z } end
    return r
  end
  K.section = section

  --- st = { { z, w, y0, y1, cockpitboden }, ... } von hinten nach vorn. Zwischenstationen macht die Fassung selbst rund.
  --- col(z, i, offen): i = 12 Mittelstreifen, 1/11 Haube, 2/10 Kante, 3/9 Seite oben, 4/8 Seite unten, 5/7 Schweller, 6 Boden
  function K.hull(m, st, col, capA, capB, stripe)
    local rings, zs, open = {}, {}, {}
    local function add(z, w, y0, y1, o)
      rings[#rings + 1] = section(z, w, y0, y1, o, stripe)
      zs[#zs + 1], open[#open + 1] = z, o or false
    end
    for k, a in ipairs(st) do
      add(a[1], a[2], a[3], a[4], a[5])
      local b = st[k + 1]
      if K.fine and b and (a[5] ~= nil) == (b[5] ~= nil) and abs(b[1] - a[1]) > 0.2 then
        local p, q = st[k - 1], st[k + 2]
        if not p or (p[5] ~= nil) ~= (a[5] ~= nil) then p = a end
        if not q or (q[5] ~= nil) ~= (b[5] ~= nil) then q = b end
        local v = {}
        for i = 1, 4 do v[i] = (9 * (a[i] + b[i]) - p[i] - q[i]) / 16 end
        v[1] = (a[1] + b[1]) / 2
        add(v[1], v[2], v[3], v[4], a[5] and (a[5] + b[5]) / 2)
      end
    end
    return skin(m, rings, function(k, i) return col((zs[k] + zs[k + 1]) / 2, i, open[k] and open[k + 1]) end, capA, capB, true)
  end

  --- Abgekanteter Kasten durch Querschnitte { z, mitte x, halbe Breite, unten, oben, Kantenmass }.
  --- col(k, i) oder Farbe: i = 1 oben, 3 rechts, 5 unten, 7 links, dazwischen die Kanten
  function K.loft(m, st, col, capA, capB)
    local rings = {}
    for k, a in ipairs(st) do
      local z, c, w, y0, y1 = a[1], a[2], a[3], a[4], a[5]
      local b = min(a[6] or 0.06, w * 0.9, (y1 - y0) * 0.45)
      rings[k] = { { c - w + b, y1, z }, { c + w - b, y1, z }, { c + w, y1 - b, z }, { c + w, y0 + b, z }, { c + w - b, y0, z }, { c - w + b, y0, z }, { c - w, y0 + b, z }, { c - w, y1 - b, z } }
    end
    return skin(m, rings, col, capA, capB, true)
  end

  -- ===== Aufkleber =====

  --- Zwei Achsen quer zur Blickrichtung (nx, ny, nz): rechts und oben
  local function axes(nx, ny, nz)
    local l = sqrt(nx * nx + ny * ny + nz * nz)
    nx, ny, nz = nx / l, ny / l, nz / l
    local rx, ry, rz = nz, 0, -nx
    local rl = sqrt(rx * rx + rz * rz)
    if rl < 0.01 then rx, rz, rl = 1, 0, 1 end
    rx, rz = rx / rl, rz / rl
    return nx, ny, nz, rx, ry, rz, ny * rz - nz * ry, nz * rx - nx * rz, nx * ry - ny * rx
  end

  --- Konvexe Flaeche: pts = { {rechts, oben}, ... } um den Punkt (x, y, z), sichtbar aus Richtung n
  function K.poly(m, x, y, z, n, pts, col)
    local nx, ny, nz, rx, ry, rz, ux, uy, uz = axes(n[1], n[2], n[3])
    local id = {}
    for i, p in ipairs(pts) do id[i] = m:vert(x + rx * p[1] + ux * p[2], y + ry * p[1] + uy * p[2], z + rz * p[1] + uz * p[2]) end
    for i = 2, #id - 1, 2 do m:face(x - nx, y - ny, z - nz, col, id[1], id[i], id[i + 1], id[i + 2]) end
    return m
  end

  function K.disc(m, x, y, z, n, rx, ry, col, count)
    local p, c = {}, seg(count or 12)
    for i = 1, c do local t = i * 2 * pi / c; p[i] = { sin(t) * rx, cos(t) * ry } end
    return K.poly(m, x, y, z, n, p, col)
  end

  --- Pfotenabdruck, r = Groesse
  function K.paw(m, x, y, z, n, r, col)
    local nx, ny, nz, rx, ry, rz, ux, uy, uz = axes(n[1], n[2], n[3])
    local function at(a, b, w, h) K.disc(m, x + (rx * a + ux * b) * r + nx * 0.006, y + (ry * a + uy * b) * r + ny * 0.006, z + (rz * a + uz * b) * r + nz * 0.006, n, w * r, h * r, col, 8) end
    at(0, -0.28, 0.46, 0.36)
    at(-0.60, 0.18, 0.18, 0.24) at(-0.22, 0.52, 0.18, 0.26) at(0.22, 0.52, 0.18, 0.26) at(0.60, 0.18, 0.18, 0.24)
    return m
  end

  function K.star(m, x, y, z, n, r, col)
    for i = 0, 4 do
      local t, d = i * 2 * pi / 5, pi / 5
      K.poly(m, x, y, z, n, { { 0, 0 }, { sin(t - d) * r * 0.42, cos(t - d) * r * 0.42 }, { sin(t) * r, cos(t) * r }, { sin(t + d) * r * 0.42, cos(t + d) * r * 0.42 } }, col)
    end
    return m
  end

  K.tint, K.seg, K.skin, K.lathe, K.tube, K.ellipsoid, K.spot, K.outline = tint, seg, skin, lathe, tube, ellipsoid, spot, outline

  --- Aehnlich lathe, aber die Farbe wechselt rundum: ring aus n Kugeln, fuer Lichterketten, Schaum und Troddeln
  function K.balls(m, list, r, col, n)
    for i, p in ipairs(list) do ellipsoid(m, { p[1], p[2], p[3], p[4] or r, p[4] or r, p[4] or r }, seg(n or 7), seg((n or 7) - 2), type(col) == "function" and col(i) or col) end
    return m
  end

  -- ===== Gemalte Haut =====

  --- Punkt mit Bildstelle (u, v von 0 bis 1). Punkte ohne Bildstelle sind einfarbig.
  function K.uvert(m, x, y, z, u, v)
    local i = m:vert(x, y, z)
    m.uv = m.uv or {}
    m.uv[i * 2 - 1], m.uv[i * 2] = u, v
    return i
  end

  --- Luecken fuellen (-1 = ohne Bild), erst danach an r3d.mesh_def geben
  function K.uvDone(m)
    if not m.uv then return nil end
    local out = {}
    for i = 1, m.n * 2 do out[i] = m.uv[i] or -1.0 end
    return out
  end

  --- Gitter aus Punkten: at(i, k) -> x, y, z, u, v fuer i = 0..n, k = 0..r. mid(k) -> Punkt innen, danach richtet sich aussen
  function K.grid(m, n, r, at, mid, col)
    local id = {}
    for k = 0, r do
      id[k] = {}
      for i = 0, n do id[k][i] = K.uvert(m, at(i, k)) end
    end
    for k = 0, r - 1 do
      local cx, cy, cz = mid(k)
      for i = 0, n - 1 do
        local a, b, c, d = id[k][i], id[k][i + 1], id[k + 1][i + 1], id[k + 1][i]
        if k == 0 then m:face(cx, cy, cz, col, a, c, d) elseif k == r - 1 then m:face(cx, cy, cz, col, a, b, d) else m:face(cx, cy, cz, col, a, b, c, d) end
      end
    end
    return m
  end

  --- Mesh b in der Lage f an m anfuegen (ohne f: unveraendert). paint = false: Zeichnung von b weglassen
  function K.join(m, b, f, paint)
    if not b then return m end
    local base, v, w = m.n, m.v, b.f
    for i = 0, b.n - 1 do
      local x, y, z = b.v[i * 3 + 1], b.v[i * 3 + 2], b.v[i * 3 + 3]
      if f then x, y, z = K.point(f, x, y, z) end
      local k = m:vert(x, y, z)
      if paint ~= false and b.uv and b.uv[i * 2 + 1] then
        m.uv = m.uv or {}
        m.uv[k * 2 - 1], m.uv[k * 2] = b.uv[i * 2 + 1], b.uv[i * 2 + 2]
      end
    end
    local o = #m.f
    for i = 1, #w, 5 do
      m.f[o + i], m.f[o + i + 1], m.f[o + i + 2] = w[i] + base, w[i + 1] + base, w[i + 2] + base
      m.f[o + i + 3], m.f[o + i + 4] = w[i + 3] > 0 and w[i + 3] + base or 0, w[i + 4]
    end
    return m
  end

  --- Mesh fuer die Ferne verschlanken: Kleinkram unter der Groesse small faellt weg, ebenso Staebe duenner als thin.
  -- Danach wachsen Punkte desselben Stuecks zusammen, die naeher als cell liegen. Bemalte Punkte bleiben, wie sie sind.
  -- under: Flaechen weglassen, die steiler als dieser Wert (0 bis 1) nach unten schauen, die sieht im Rennen niemand
  function K.thin(m, cell, small, thin, under)
    local v, f, n = m.v, m.f, m.n
    local up = {}                                                 -- Zusammenhang: welcher Punkt gehoert zu welchem Stueck
    for i = 1, n do up[i] = i end
    local function root(i)
      while up[i] ~= i do up[i] = up[up[i]]; i = up[i] end
      return i
    end
    for i = 1, #f, 5 do
      local a = root(f[i])
      for k = 1, 3 do if f[i + k] > 0 then up[root(f[i + k])] = a end end
    end
    local lo, hi = {}, {}
    for i = 1, n do
      local r = root(i)
      local l, h = lo[r], hi[r]
      if not l then l, h = { 1e9, 1e9, 1e9 }, { -1e9, -1e9, -1e9 }; lo[r], hi[r] = l, h end
      for k = 1, 3 do local c = v[i * 3 - 3 + k]; l[k], h[k] = min(l[k], c), max(h[k], c) end
    end
    local drop, grain = {}, {}
    for r, l in pairs(lo) do
      local h = hi[r]
      local e = { h[1] - l[1], h[2] - l[2], h[3] - l[3] }
      table.sort(e)
      drop[r] = e[3] < small or e[2] < thin
      grain[r] = max(0.001, min(cell, (e[1] > 0.004 and e[1] or e[2]) * 0.45))       -- duenne Rohre sollen nicht zu Strichen zusammenfallen
    end
    local out, spot, id = G.M3.newMesh(), {}, {}
    local function vert(i)
      if id[i] then return id[i] end
      local x, y, z, u = v[i * 3 - 2], v[i * 3 - 1], v[i * 3], m.uv and m.uv[i * 2 - 1]
      if u and u >= 0 then id[i] = K.uvert(out, x, y, z, u, m.uv[i * 2]) return id[i] end
      local r = root(i)
      local c = grain[r]
      local key = r .. "," .. floor(x / c + 0.5) .. "," .. floor(y / c + 0.5) .. "," .. floor(z / c + 0.5)
      spot[key] = spot[key] or out:vert(x, y, z)
      id[i] = spot[key]
      return id[i]
    end
    local g = out.f
    for i = 1, #f, 5 do
      if not drop[root(f[i])] then
        local p, k = {}, 0
        for q = 0, 3 do
          local w = f[i + q] > 0 and vert(f[i + q])
          if w and w ~= p[1] and w ~= p[k] then k = k + 1; p[k] = w end
        end
        local show = k >= 3 and p[2] ~= p[4]
        if show and under then
          local V, a, b, c = out.v, p[1] * 3, p[2] * 3, p[3] * 3
          local ax, ay, az = V[b - 2] - V[a - 2], V[b - 1] - V[a - 1], V[b] - V[a]
          local bx, by, bz = V[c - 2] - V[a - 2], V[c - 1] - V[a - 1], V[c] - V[a]
          local nx, ny, nz = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
          show = ny > -under * sqrt(nx * nx + ny * ny + nz * nz)
        end
        if show then
          local o = #g
          g[o + 1], g[o + 2], g[o + 3], g[o + 4], g[o + 5] = p[1], p[2], p[3], p[4] or 0, f[i + 4]
        end
      end
    end
    return out
  end

  -- ===== Lagen =====
  -- Eine Lage ist eine Drehung mit Ort: { 9 Werte zeilenweise, x, y, z }. Drehung wie im Zeichner: erst Rollen um z,
  -- dann Nicken um x (positiv = nach vorn kippen), dann Gieren um y. Die Tabellen werden jedes Bild wiederverwendet.

  local pool, used = {}, 0
  function K.frames() used = 0 end
  local function fresh()
    used = used + 1
    local f = pool[used]
    if not f then f = {}; pool[used] = f end
    return f
  end

  function K.frame(x, y, z, yaw, pitch, roll)
    local f = fresh()
    local sy, cy, sp, cp, sr, cr = sin(yaw or 0), cos(yaw or 0), sin(pitch or 0), cos(pitch or 0), sin(roll or 0), cos(roll or 0)
    f[1], f[2], f[3] = cr * cy + sr * sp * sy, cr * sp * sy - sr * cy, cp * sy
    f[4], f[5], f[6] = sr * cp, cr * cp, -sp
    f[7], f[8], f[9] = sr * sp * cy - cr * sy, sr * sy + cr * sp * cy, cp * cy
    f[10], f[11], f[12] = x, y, z
    return f
  end

  --- Lage b, angegeben innerhalb von a
  function K.mul(a, b)
    local f = fresh()                                          -- ohne Schleife: laeuft je Bild einige hundert Mal
    local b1, b2, b3, b4, b5, b6, b7, b8, b9, bx, by, bz = b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12]
    local p, q, s = a[1], a[2], a[3]
    f[1], f[2], f[3], f[10] = p * b1 + q * b4 + s * b7, p * b2 + q * b5 + s * b8, p * b3 + q * b6 + s * b9, p * bx + q * by + s * bz + a[10]
    p, q, s = a[4], a[5], a[6]
    f[4], f[5], f[6], f[11] = p * b1 + q * b4 + s * b7, p * b2 + q * b5 + s * b8, p * b3 + q * b6 + s * b9, p * bx + q * by + s * bz + a[11]
    p, q, s = a[7], a[8], a[9]
    f[7], f[8], f[9], f[12] = p * b1 + q * b4 + s * b7, p * b2 + q * b5 + s * b8, p * b3 + q * b6 + s * b9, p * bx + q * by + s * bz + a[12]
    return f
  end

  function K.on(a, x, y, z, yaw, pitch, roll)
    if (yaw or 0) == 0 and (pitch or 0) == 0 and (roll or 0) == 0 then         -- nur verschoben: Drehung uebernehmen
      local f = fresh()
      f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9] = a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9]
      f[10], f[11], f[12] = a[1] * x + a[2] * y + a[3] * z + a[10], a[4] * x + a[5] * y + a[6] * z + a[11], a[7] * x + a[8] * y + a[9] * z + a[12]
      return f
    end
    return K.mul(a, K.frame(x, y, z, yaw, pitch, roll))
  end

  -- Dieselben drei Rechnungen in der Engine, wo es sie gibt: Zu zweit sind es je Bild mehrere hundert
  if r3d and r3d.pose_on then
    local pf, po, pm = r3d.pose_frame, r3d.pose_on, r3d.pose_mul
    function K.frame(x, y, z, yaw, pitch, roll) local f = fresh() pf(f, x, y, z, yaw, pitch, roll) return f end
    function K.mul(a, b) local f = fresh() pm(f, a, b) return f end
    function K.on(a, x, y, z, yaw, pitch, roll) local f = fresh() po(f, a, x, y, z, yaw, pitch, roll) return f end
  end

  --- Punkt aus der Lage nach aussen
  function K.point(f, x, y, z)
    return f[1] * x + f[2] * y + f[3] * z + f[10], f[4] * x + f[5] * y + f[6] * z + f[11], f[7] * x + f[8] * y + f[9] * z + f[12]
  end

  --- Lage bei (x, y, z), deren Laengsachse +z zum Punkt b zeigt
  function K.aim(x, y, z, bx, by, bz, roll)
    local dx, dy, dz = bx - x, by - y, bz - z
    return K.frame(x, y, z, math.atan(dx, dz), -math.atan(dy, sqrt(dx * dx + dz * dz)), roll)
  end

  --- Winkel einer Lage fuer r3d.mesh: Gieren, Nicken, Rollen
  function K.angles(f)
    return math.atan(f[3], f[9]), math.atan(-f[6], sqrt(f[4] * f[4] + f[5] * f[5])), math.atan(f[4], f[5])
  end
end
