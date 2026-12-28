-- Lola-Kart 3D · Strecke 13: Bauteile fuer Burg, Ruine und Rittersaal
--
-- Alle Teile der Strecke rechnen in Burg-Koordinaten: 1 m = 3,5 Einheiten, der Ursprung liegt im Burghof,
-- -z = Osten (Graben, Waelle, Ebene), +z = Westen (Lindental), +x = Norden, y = 0 Burghof.
-- Erst hier kommt der Versatz (OX, OZ) dazu, mit dem die ganze Karte im positiven Bereich liegt (die Kamera braucht das).
return function(G, OX, OZ)
  local floor, sqrt, abs, min, max = math.floor, math.sqrt, math.abs, math.min, math.max
  local K = { OX = OX, OZ = OZ, count = 0, maxD = 0, flags = 1 }
  K.T = { WALL = 1, RUIN = 2, LEAF = 3, GRASS = 4, COB = 5, WOOD = 6, ROOF = 7, PLASTER = 8, DIRT = 9, CARPET = 10, GOLD = 11, PUDDLE = 14, TURBO = 16 }
  K.WHITE = { 255, 255, 255 }
  local SUN = { 0.50, 0.74, -0.45 }

  local seed = 12345
  function K.rnd() seed = (seed * 1103 + 4721) % 65521 return seed / 65521 end
  function K.reset() seed, K.count, K.maxD, K.flags, K.solid = 12345, 0, 0, 1, false end

  local function rgb(c, f)
    local function q(v) return max(0, min(255, floor(v * f))) end
    return gfx.rgb(q(c[1]), q(c[2]), q(c[3]))
  end
  function K.rgb(c, f) return rgb(c, f or 1) end

  -- Licht wird eingerechnet: helle Flaechen zur Sonne, der Rest im weichen Schatten
  local function light(nx, ny, nz)
    local d = (nx * SUN[1] + ny * SUN[2] + nz * SUN[3]) / (sqrt(nx * nx + ny * ny + nz * nz) + 1e-6)
    return 0.70 + 0.30 * max(-0.35, d)
  end

  local function normal(a, b, d, n)
    local ux, uy, uz, vx, vy, vz = b[1] - a[1], b[2] - a[2], b[3] - a[3], d[1] - a[1], d[2] - a[2], d[3] - a[3]
    local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
    if n and nx * n[1] + ny * n[2] + nz * n[3] < 0 then return -nx, -ny, -nz end
    return nx, ny, nz
  end

  -- K.solid = true: Die Flaeche gehoert zu einem geschlossenen Koerper, ihre Rueckseite ist nie zu sehen und wird nicht
  -- gezeichnet (im Wald war das die Haelfte aller Dreiecke). Braucht n, danach richtet sich die Reihenfolge der Ecken.
  local function outward(a, b, c, n)
    local x, y, z = normal(a, b, c)
    return x * n[1] + y * n[2] + z * n[3] >= 0
  end
  -- Der Renderer kennt je Viereck nur die Richtung der ersten drei Ecken. Ein verwundenes Viereck braucht deshalb zwei Dreiecke.
  local function flat(a, b, c, d)
    local x, y, z = normal(a, b, c)
    local u, v, w = normal(a, c, d)
    return x * u + y * v + z * w > .995 * sqrt((x * x + y * y + z * z) * (u * u + v * v + w * w))
  end
  local function addTri(a, b, c, shade, flags)
    K.count = K.count + 1
    r3d.add_tri(a[1] + OX, a[2], a[3] + OZ, b[1] + OX, b[2], b[3] + OZ, c[1] + OX, c[2], c[3] + OZ, shade, K.maxD, flags)
  end
  local function solidTri(a, b, c, shade, n)
    if not outward(a, b, c, n) then a, b = b, a end
    addTri(a, b, c, shade, K.flags & ~1)
  end

  --- Viereck a (oben links), b, c, d im Uhrzeigersinn. n = Richtung nach aussen, fuers Licht.
  function K.quad(a, b, c, d, col, tex, us, vs, n)
    local shade = rgb(col, light(normal(a, b, d, n)))
    local flags = K.flags
    if K.solid and n then
      if flat(a, b, c, d) then
        flags = flags & ~1
        if not outward(a, b, c, n) then a, b, c, d = b, a, d, c end
      elseif not tex then
        solidTri(a, b, c, shade, n) solidTri(a, c, d, shade, n)
        return
      end
    end
    K.count = K.count + 1
    if tex and r3d.add_quad_tex then
      r3d.add_quad_tex(a[1] + OX, a[2], a[3] + OZ, b[1] + OX, b[2], b[3] + OZ, c[1] + OX, c[2], c[3] + OZ, d[1] + OX, d[2], d[3] + OZ,
                       shade, K.maxD, flags, tex, us or 1, vs or 1)
    else
      r3d.add_quad(a[1] + OX, a[2], a[3] + OZ, b[1] + OX, b[2], b[3] + OZ, c[1] + OX, c[2], c[3] + OZ, d[1] + OX, d[2], d[3] + OZ, shade, K.maxD, flags)
    end
  end

  function K.tri(a, b, c, col, n)
    local shade = rgb(col, light(normal(a, b, c, n)))
    if K.solid and n then solidTri(a, b, c, shade, n) else addTri(a, b, c, shade, K.flags) end
  end

  --- Koerper ueber einem konvexen Vieleck p (Punkte {x, z}); y1 = Hoehe oder Liste je Ecke
  function K.prism(p, y0, y1, col, tex, sc, cap, capTex, solid)
    -- Was auf dem Boden steht, ist von unten nie zu sehen. Schwebende Teile (Balken, Torbogen) und die Saele bleiben beidseitig.
    local before = K.solid
    K.solid = before or solid or y0 < 1 and y0 > -500
    local n, cx, cz = #p, 0, 0
    for i = 1, n do cx, cz = cx + p[i][1] / n, cz + p[i][2] / n end
    local function top(i) return type(y1) == "table" and y1[i] or y1 end
    sc = sc or 9
    for i = 1, n do
      local j = i % n + 1
      local a, b = p[i], p[j]
      local len = sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
      K.quad({ a[1], top(i), a[2] }, { b[1], top(j), b[2] }, { b[1], y0, b[2] }, { a[1], y0, a[2] }, col, tex, len / sc, (top(i) - y0) / sc,
             { (a[1] + b[1]) / 2 - cx, 0, (a[2] + b[2]) / 2 - cz })
    end
    if n == 4 then
      K.quad({ p[1][1], top(1), p[1][2] }, { p[2][1], top(2), p[2][2] }, { p[3][1], top(3), p[3][2] }, { p[4][1], top(4), p[4][2] }, cap or col, capTex or tex, 2, 2, { 0, 1, 0 })
    else
      for i = 2, n - 1 do
        K.tri({ p[1][1], top(1), p[1][2] }, { p[i][1], top(i), p[i][2] }, { p[i + 1][1], top(i + 1), p[i + 1][2] }, cap or col, { 0, 1, 0 })
      end
    end
    K.solid = before
  end

  function K.rect(x0, z0, x1, z1) return { { x0, z0 }, { x1, z0 }, { x1, z1 }, { x0, z1 } } end
  function K.box(x0, y0, z0, x1, y1, z1, col, tex, sc, solid) K.prism(K.rect(x0, z0, x1, z1), y0, y1, col, tex, sc, nil, nil, solid) end

  --- Grundriss einer Mauer von a nach b mit der Dicke d
  function K.strip(a, b, d)
    local dx, dz = b[1] - a[1], b[2] - a[2]
    local l = sqrt(dx * dx + dz * dz)
    local nx, nz = -dz / l * d / 2, dx / l * d / 2
    return { { a[1] + nx, a[2] + nz }, { b[1] + nx, b[2] + nz }, { b[1] - nx, b[2] - nz }, { a[1] - nx, a[2] - nz } }
  end
  function K.lerp(a, b, t) return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t } end

  --- Zinnen auf einer Mauerkrone, w = Abstand
  function K.crenels(a, b, d, y, h, col, tex, w)
    local l = sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
    if G.detail3d < 2 then w = (w or 7) * 1.8 end
    local n = max(2, floor(l / (w or 7) + 0.5))
    for i = 0, n - 1 do K.prism(K.strip(K.lerp(a, b, i / (n - 0.42)), K.lerp(a, b, (i + 0.58) / (n - 0.42)), d), y, y + h, col, tex, 9, nil, nil, true) end
  end

  --- Senkrechte Flaeche von (ax, az) nach (bx, bz) zwischen y0 und y1; n = { x, z } zeigt nach aussen
  function K.panel(ax, az, bx, bz, y0, y1, col, tex, us, vs, n)
    K.quad({ ax, y1, az }, { bx, y1, bz }, { bx, y0, bz }, { ax, y0, az }, col, tex, us, vs, n and { n[1], 0, n[2] })
  end
  return K
end
