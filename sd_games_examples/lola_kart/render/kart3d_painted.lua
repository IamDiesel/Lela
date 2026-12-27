-- Lola-Kart 3D · Karosserien mit der Zeichnung des Originals
--
-- Glatte Karosserien aus Querschnitten. Darauf liegen Vorder-, Seiten- und Rueckansicht der gemalten Karts wie von einem
-- Projektor geworfen (sprites/k3k_*.png und data/kart3d_body_art.lua, gebaut von tools/build_kart3d_body_art.py). So stimmen
-- Scheinwerfer, Tuerlinien und Glanzlichter mit dem Original ueberein. Raeder, Sitz, Lenkrad und Heck bleiben eigene Teile.
--
--   KART.painted(id)            traegt dieses Kart eine Zeichnung?
--   KART.shellArt(id, lack)     Bild der Karosserie in dieser Lackfarbe oder nil (bleibt geladen bis KART.dropArt)
--   KART.dropArt(behalten)      Bilder freigeben, ausser behalten[id .. "," .. lack]
return function(G)
  local sin, cos, min, max, abs, sqrt = math.sin, math.cos, math.min, math.max, math.abs, math.sqrt
  local K, KART = G.K3KIT, G.K3KART
  local C, INK, tube, lathe = KART.C, K.INK, K.tube, K.lathe
  local ART = game.load_module("data/kart3d_body_art.lua")

  -- ===== Projektoren =====
  -- front, rear: Bildmitte cx; Bildzeile py an der Stelle y, z; s = Bildpunkte je Meter; tilt = Blick von oben; dist = Fluchtung
  -- side: px bei z = -1, py am Boden, s
  local VIEW = {
    zoomie = { front = { cx = 210.5, py = 353, y = 0.22, z = 2.0, s = 185, tilt = 0.245, dist = 18 }, side = { px = 75, py = 171, s = 95.7 },
      rear = { cx = 155, py = 155, y = 0.85, z = -1.62, s = 133, tilt = 0.42, dist = 14 } },
    buggy = { front = { cx = 215, py = 195, y = 0.90, z = 1.55, s = 175, tilt = 0.14, dist = 18 }, side = { px = 70, py = 189, s = 108 },
      rear = { cx = 152, py = 118, y = 1.05, z = -1.40, s = 122, tilt = 0.36, dist = 14 } },
  }

  local function clamp01(v) return max(0.004, min(0.996, v)) end
  --- Bildstelle (0 bis 1) des Punkts in dieser Ansicht
  local function project(id, view, x, y, z)
    if view == "flat" then return 0.5, 376 / 384 end
    local q, a = VIEW[id][view], ART[id][view]
    local px, py
    if view == "side" then px, py = q.px + (z + 1) * q.s, q.py - y * q.s
    else
      local dir = view == "front" and -1 or 1                 -- von vorn steht rechts links im Bild
      local back = (z - q.z) * dir                            -- so weit liegt der Punkt hinter der vordersten Stelle
      local k = q.s / (1 + back / q.dist)
      px, py = q.cx + dir * x * k, q.py - ((y - q.y) * cos(q.tilt) + back * sin(q.tilt)) * k
    end
    return clamp01((px - a[1]) / (a[3] - a[1])), (a[5] + 1 + max(0, min(1, (py - a[2]) / (a[4] - a[2]))) * (a[6] - a[5] - 2)) / 384
  end

  --- Flaeche mit Zeichnung: Punkte { x, y, z }, innen liegt (cx, cy, cz)
  local function face(m, id, view, P, cx, cy, cz, a, b, c, d)
    local function v(p) return K.uvert(m, p[1], p[2], p[3], project(id, view, p[1], p[2], p[3])) end
    local va, vb, vc = v(a), v(b), v(c)
    m:face(cx, cy, cz, P, va, vb, vc)
    if d then m:face(cx, cy, cz, P, va, vc, v(d)) end
  end

  -- ===== Karosserie =====

  --- st = Stationen von hinten nach vorn: { z, halbe Breite, Hoehe der Schulter, Hoehe der Mitte, Unterkante }
  --- open = { hinten, vorn, halbe Breite, Boden }: offenes Cockpit;  Punkte je Seite von der Mitte bis zur Unterkante
  local function body(m, id, P, st, open)
    local rows = {}
    for i, s in ipairs(st) do
      if not K.tiny or i % 2 == 1 or i == #st or s[6] then     -- s[6]: Station muss bleiben (Rand des Cockpits)
        local z, w, top, mid, low = s[1], s[2], s[3], s[4], s[5]
        local h = top - low
        rows[#rows + 1] = { z = z, { 0, mid, z }, { w * 0.40, mid * 0.92 + top * 0.08, z }, { w * 0.68, (mid + top) / 2, z }, { w * 0.86, top, z },
          { w * 0.97, top - h * 0.14, z }, { w, top - h * 0.42, z }, { w * 0.97, low + h * 0.18, z }, { w * 0.86, low, z } }
      end
    end
    local n = 8
    for s = -1, 1, 2 do
      local function side(p) return { p[1] * s, p[2], p[3] } end
      for k = 1, #rows - 1 do
        local a, b = rows[k], rows[k + 1]
        local zm = (a.z + b.z) / 2
        local gap = open and zm > open[1] and zm < open[2]
        for i = gap and 4 or 1, n - 1 do
          local p, q, r, t = a[i], a[i + 1], b[i + 1], b[i]
          -- Richtung der Flaeche entscheidet, welche Ansicht sie zeigt
          local ux, uy, uz, wx, wy, wz = r[1] - p[1], r[2] - p[2], r[3] - p[3], q[1] - t[1], q[2] - t[2], q[3] - t[3]
          local nx, ny, nz = uy * wz - uz * wy, uz * wx - ux * wz, ux * wy - uy * wx
          local l = sqrt(nx * nx + ny * ny + nz * nz)
          nx, ny, nz = abs(nx) / l, abs(ny) / l, nz / l * ((nx > 0) and 1 or -1)
          if (b[6][1] - a[6][1]) * nz > 0 then nz = -nz end           -- wird es nach vorn schmaler, schaut die Seite nach vorn
          local view = "side"
          if open and zm > open[2] or not open and zm > 0.6 then
            if i <= 4 or nz > 0.55 then view = "front" end
          elseif not open or zm < open[1] then
            if nz < -0.50 then view = "rear" elseif i <= 3 then view = "flat" end
          end
          face(m, id, view, P, 0, (p[2] + q[2]) / 2 - (i < 4 and 0.5 or 0), zm, side(p), side(q), side(r), side(t))
        end
        if gap then                                                   -- Innenwand und Boden des Cockpits
          local e, f = a[4], b[4]
          local x, y = open[3], open[4]
          local function sheet(col, cx, cy, p1, p2, p3, p4)
            local id4 = {}
            for i, p in ipairs({ p1, p2, p3, p4 }) do id4[i] = m:vert(p[1] * s, p[2], p[3]) end
            m:face(cx * s, cy, zm, col, id4[1], id4[2], id4[3]) m:face(cx * s, cy, zm, col, id4[1], id4[3], id4[4])
          end
          face(m, id, "side", P, 0, 0, zm, side(e), side(f), side({ x + 0.03, f[2] - 0.015, f[3] }), side({ x + 0.03, e[2] - 0.015, e[3] }))
          sheet(C.DARK, 5, 0.8, { x + 0.03, e[2] - 0.015, e[3] }, { x + 0.03, f[2] - 0.015, f[3] }, { x - 0.06, y, f[3] }, { x - 0.06, y, e[3] })
          sheet(C.BLACK, 0, -5, { x - 0.06, y, e[3] }, { x - 0.06, y, f[3] }, { 0, y, f[3] }, { 0, y, e[3] })
        end
      end
      -- Enden und die Schotten am Cockpit
      local function cap(r, view, dir)
        for i = 2, n - 1 do face(m, id, view, P, 0, r[n][2] + 0.1, r.z - dir, side(r[1]), side(r[i]), side(r[i + 1])) end
        face(m, id, view, P, 0, r[n][2] + 0.1, r.z - dir, side(r[1]), side(r[n]), { 0, r[n][2], r.z })
      end
      cap(rows[1], "rear", -1) cap(rows[#rows], "front", 1)
      if open then
        for _, r in ipairs(rows) do
          if r.z == open[1] or r.z == open[2] then
            local dir, q = r.z == open[1] and 1 or -1, {}
            for i, p in ipairs({ r[1], r[2], r[3], r[4], { open[3], open[4], r.z }, { 0, open[4], r.z } }) do q[i] = m:vert(p[1] * s, p[2], p[3]) end
            for i = 2, 5 do m:face(0, 0.7, r.z - dir, C.DARK, q[1], q[i], q[i + 1]) end
          end
        end
      end
    end
    return m
  end

  local SHELL, T = KART.SHELL, KART.TOOLS

  function SHELL.zoomie(m, P)
    body(m, "zoomie", P, {
      { -1.67, 0.66, 0.88, 0.88, 0.50 }, { -1.60, 0.80, 1.00, 0.98, 0.42 }, { -1.32, 0.89, 1.08, 1.04, 0.34 }, { -1.00, 0.91, 1.11, 1.08, 0.24 }, { -0.66, 0.89, 1.05, 1.08, 0.19, true },
      { -0.30, 0.86, 0.96, 0.96, 0.18 }, { 0.10, 0.85, 0.92, 0.92, 0.18 }, { 0.50, 0.87, 0.95, 0.95, 0.18 }, { 0.74, 0.89, 0.99, 1.00, 0.18, true }, { 1.10, 0.91, 1.01, 0.95, 0.20 },
      { 1.38, 0.90, 0.95, 0.88, 0.20 }, { 1.64, 0.85, 0.85, 0.78, 0.20 }, { 1.84, 0.73, 0.72, 0.68, 0.21 }, { 1.96, 0.55, 0.61, 0.60, 0.23 }, { 2.02, 0.34, 0.53, 0.54, 0.27 } },
      { -0.66, 0.74, 0.62, 0.40 })
    K.outline(m, 0.024, true)
    -- getoente Scheibe
    local GL, GL2 = gfx.rgb(92, 98, 114), gfx.rgb(134, 142, 160)
    for i = -2, 1 do
      local function at(k, up) return { k * (0.34 - up * 0.05), 0.98 + up * 0.13 - k * k * 0.008, 0.80 - up * 0.20 - k * k * 0.055 } end
      T.quad(m, i == 0 and GL2 or GL, at(i, 0), at(i + 1, 0), at(i + 1, 1), at(i, 1))
    end
    for s = -1, 1, 2 do T.pipe(m, s * 0.40, 0.42, -1.80, 0.115, 0.34) end
    tube(m, { { -0.30, 0.44, -1.62, 0.03 }, { -0.20, 0.36, -1.68, 0.03 }, { 0.20, 0.36, -1.68, 0.03 }, { 0.30, 0.44, -1.62, 0.03 } }, 5, C.CHROME)
    T.seat(m, 0.42, -0.50, 0.36, 0.84) T.dash(m, 0.97, 0.46, 0.50) T.lights(m, 0.89, 0.452)
  end

  function SHELL.buggy(m, P)
    -- aussen die geschwungenen Kotfluegel, darin der schmale Rumpf
    body(m, "buggy", P, {
      { -1.40, 0.86, 1.25, 1.22, 1.05 }, { -1.26, 0.94, 1.28, 1.24, 1.07 }, { -0.98, 0.95, 1.27, 1.24, 1.07 }, { -0.72, 0.92, 1.23, 1.20, 1.00, true }, { -0.56, 0.84, 1.13, 1.13, 0.80 }, { -0.36, 0.76, 1.00, 1.00, 0.49 },
      { 0.05, 0.74, 0.95, 0.95, 0.47 }, { 0.44, 0.75, 0.98, 0.98, 0.49 }, { 0.62, 0.82, 1.06, 1.18, 0.74, true }, { 0.78, 0.89, 1.12, 1.26, 0.92 }, { 1.04, 0.94, 1.15, 1.21, 0.99 }, { 1.30, 0.93, 1.06, 1.12, 0.96 },
      { 1.46, 0.88, 0.98, 1.03, 0.90 }, { 1.54, 0.80, 0.93, 0.96, 0.86 } }, { -0.72, 0.62, 0.62, 0.54 })
    body(m, "buggy", P, { { -1.42, 0.46, 1.10, 1.10, 0.80 }, { -1.36, 0.54, 1.12, 1.12, 0.72 }, { -0.70, 0.60, 1.02, 0.50, 0.44 }, { 0.60, 0.60, 0.98, 0.50, 0.44 }, { 1.30, 0.52, 0.94, 0.94, 0.50 }, { 1.60, 0.46, 0.92, 0.92, 0.56 } })
    K.outline(m, 0.024, true)
    local STEEL, GREY = C.STEEL, C.GREY
    for s = -1, 1, 2 do
      T.spring(m, s * 0.74, 0.52, -1.20, s * 0.66, 1.04, -1.12, 0.065) T.spring(m, s * 0.74, 0.50, 1.18, s * 0.62, 0.98, 1.10, 0.060)
      tube(m, { { s * 0.66, 0.44, 0.56, 0.035 }, { s * 0.82, 0.40, 0.46, 0.035 }, { s * 0.82, 0.40, -0.36, 0.035 }, { s * 0.66, 0.44, -0.46, 0.035 } }, 6, STEEL)
      lathe(m, "z", s * 0.245, 0.745, 1.61, K.seg(12), { { 0, 0.12, STEEL }, { 0.09, 0.13, C.CHROME }, { 0.095, 0.10, gfx.rgb(236, 238, 226) } }, STEEL, gfx.rgb(236, 238, 226))
      T.pipe(m, s * 0.36, 0.58, -1.70, 0.14, 0.46)
      T.axle(m, 1.0, 0.50, s * 1.03, GREY, 0.055)
    end
    m:box(-0.20, 0.40, -1.52, 0.20, 0.72, -1.38, GREY, STEEL)
    -- Rammbuegel vorn um die Lampen, darunter die Platte
    tube(m, { { -0.62, 0.62, 1.52, 0.042 }, { -0.50, 0.64, 1.76, 0.042 }, { -0.42, 0.90, 1.76, 0.042 }, { -0.32, 0.98, 1.76, 0.042 }, { 0.32, 0.98, 1.76, 0.042 }, { 0.42, 0.90, 1.76, 0.042 }, { 0.50, 0.64, 1.76, 0.042 }, { 0.62, 0.62, 1.52, 0.042 } }, 6, STEEL)
    tube(m, { { -0.50, 0.64, 1.76, 0.038 }, { 0, 0.58, 1.82, 0.038 }, { 0.50, 0.64, 1.76, 0.038 } }, 6, STEEL)
    tube(m, { { -0.60, 0.62, 1.56, 0.034 }, { -0.34, 0.36, 1.62, 0.034 }, { 0.34, 0.36, 1.62, 0.034 }, { 0.60, 0.62, 1.56, 0.034 } }, 6, STEEL)
    m:box(-0.25, 0.34, 1.60, 0.25, 0.52, 1.68, GREY, STEEL)
    T.seat(m, 0.56, -0.52, 0.38, 0.92) T.dash(m, 1.16, 0.40, 0.48) T.lights(m, 1.08, 0.392)
  end

  -- ===== Bilder =====

  local art = {}                      -- "kart,lack" -> Bild
  function KART.painted(id) return ART[id] ~= nil end
  function KART.hasArt(key) return art[key] ~= nil end
  function KART.shellArt(id, col)
    if not ART[id] then return nil end
    local key = id .. "," .. col
    if art[key] == nil then
      local red, rgb = gfx.load_sprite("sprites/k3k_" .. id .. ".png"), nil
      for _, c in ipairs(G.KART_COLORS) do if c.c565 == col then rgb = c.rgb end end
      if red and rgb then
        art[key] = gfx.recolor_paint(red, rgb[1], rgb[2], rgb[3]) or false
        gfx.free_sprite(red)
      else art[key] = red or false end
    end
    return art[key] or nil
  end
  function KART.dropArt(keep)
    for key, spr in pairs(art) do
      if not keep[key] then
        if spr then gfx.free_sprite(spr) end
        art[key] = nil
      end
    end
  end
end
