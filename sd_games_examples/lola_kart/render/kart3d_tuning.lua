-- Lola-Kart 3D · Unterbodenlicht und Aufkleber am 3D-Kart (reine Anzeige, Auswahl in core/tune.lua)
--
-- Aufkleber: zwei Flanken, Haube und Kennzeichen. Ein Netz wird mit Strahlen auf die Karosserie gelegt, das Bild kommt aus
-- sprites/k3s_aufkleber<Bogen>.png (je Bogen sechs Saetze, Lage und Umriss in data/kart3d_stickers.lua, beides erzeugt
-- tools/build_kart_stickers.py). Aufkleber und Leuchtroehren sind zusammen ein einziges Teil: Ueber 120 Teile je Fenster stellt
-- der Prozessor die Karts auf (pickKarts in LuaRenderer3DStatic.h), und das ist teuer.
-- Der Schein auf der Strasse ist eine Lampe mit Oeffnung -1 (gfxLit in LuaRenderer3DGpuLight.h), nur mit Grafikeinheit und "Lichter".
return function(G)
  local K, KART = G.K3KIT, G.K3KART
  local T = { HUES = 12 }
  G.K3TUNE = T
  local sin, cos, floor, abs = math.sin, math.cos, math.floor, math.abs
  local ART = game.load_module("data/kart3d_stickers.lua")
  local spr = {}

  --- Bildbogen eines Satzes, erst geladen, wenn ihn jemand faehrt
  function T.sheet(set)
    local a = ART[set]
    if not a then return end
    if spr[a.page] == nil then spr[a.page] = gfx.load_sprite("sprites/k3s_aufkleber" .. a.page .. ".png") or false end
    return spr[a.page] or nil
  end
  --- Farbton der Roehren: nur Zoomies wechselt, in HUES Schritten
  function T.hue(tune, now) return tune.glow == 8 and floor(now * 0.25 * T.HUES) % T.HUES or 0 end

  -- side = { Mitte z, Hoehe, Breite }, hood = { Mitte z, Breite }, von vorn zu lesen,
  -- plate = { Hoehe, Breite, Versatz zur Seite, feste Lage z (sonst auf die Karosserie gelegt) }
  local SPOT = {
    classic = { side = { -0.10, 0.47, 1.02 }, hood = { 0.86, 0.44 }, plate = { 0.535, 0.40 } },
    zoomie = { side = { -0.02, 0.60, 1.10 }, hood = { 1.28, 0.62 }, plate = { 0.66, 0.52 } },
    karton = { side = { 0.0, 0.53, 1.00 }, hood = { 1.00, 0.66 }, plate = { 0.38, 0.50, 0.14 } },
    buggy = { side = { -0.16, 0.78, 0.80 }, hood = { 1.14, 0.52 }, plate = { 0.95, 0.46 } },
    gokart = { side = { 0.0, 0.44, 0.74 }, hood = { 0.98, 0.34 }, plate = { 0.42, 0.38 } },
    cart = { side = { -0.02, 0.44, 0.64 }, hood = { 1.34, 0.26 }, plate = { 0.84, 0.46, 0, -1.22 } },
    sauger = { side = { 0.0, 0.72, 0.90 }, hood = { 0.98, 0.38 }, plate = { 0.52, 0.50 } },
    sled = { side = { -0.42, 0.76, 0.68 }, hood = { 1.10, 0.42 }, plate = { 0.90, 0.50 } },
    rocket = { side = { -0.27, 0.72, 0.74 }, hood = { 1.10, 0.42 }, plate = { 0.50, 0.50 } },
    tub = { side = { -0.24, 0.69, 0.80 }, plate = { 0.60, 0.50 } },
    boat = { side = { 0.34, 0.76, 0.85 }, plate = { 0.48, 0.32, 0.24 } },
  }
  -- Strahl durch die Karosserie: aeusserster Treffer entlang der Achse a (1 x, 2 y, 3 z) in Richtung sg
  local function ray(m, a, sg, p, q)
    local b, c = a == 1 and 3 or 1, a == 2 and 3 or 2
    local v, f, best = m.v, m.f, nil
    local function tri(i, j, k)
      i, j, k = i * 3 - 3, j * 3 - 3, k * 3 - 3
      local x1, y1, x2, y2, x3, y3 = v[i + b], v[i + c], v[j + b], v[j + c], v[k + b], v[k + c]
      local d = (y2 - y3) * (x1 - x3) + (x3 - x2) * (y1 - y3)
      if abs(d) < 1e-9 then return end
      local l1, l2 = ((y2 - y3) * (p - x3) + (x3 - x2) * (q - y3)) / d, ((y3 - y1) * (p - x3) + (x1 - x3) * (q - y3)) / d
      local l3 = 1 - l1 - l2
      if l1 < -1e-4 or l2 < -1e-4 or l3 < -1e-4 then return end
      local h = (l1 * v[i + a] + l2 * v[j + a] + l3 * v[k + a]) * sg
      if not best or h > best then best = h end
    end
    for i = 1, #f, 5 do
      tri(f[i], f[i + 1], f[i + 2])
      if f[i + 3] > 0 then tri(f[i], f[i + 2], f[i + 3]) end
    end
    return best
  end
  local function lay(m, body, art, a, sg, cp, cq, w, flipU, flat)
    local h = w * art.h / art.w
    local b, c = a == 1 and 3 or 1, a == 2 and 3 or 2
    local R = { 0.34, 0.68, 1 }
    local function at(u, v)
      local p, q = cp + (u - 0.5) * w * flipU, cq + (0.5 - v) * h * (a == 2 and -1 or 1)
      return p, q, flat or ray(body, a, sg, p, q)
    end
    local _, _, mid = at(0.5, 0.5)
    local pts, lift = {}, 0.010
    local function vert(u, v)
      local p, q, hh = at(u, v)
      if not hh or mid and mid - hh > 0.14 then hh = (mid or 0) - 0.05 end
      local o = {}
      o[a], o[b], o[c] = (hh + lift) * sg, p, q
      return K.uvert(m, o[1], o[2], o[3], (art.u0 + 1 + u * (art.w - 2)) / 1024, (art.v0 + 1 + v * (art.h - 2)) / 768)
    end
    local hub, n, ring = vert(0.5, 0.5), #art, {}
    for k, r in ipairs(R) do ring[k] = {} for i, p in ipairs(art) do ring[k][i] = vert(0.5 + (p[1] - 0.5) * r, 0.5 + (p[2] - 0.5) * r) end end
    local o = { 0, 0, 0 }
    o[a], o[b], o[c] = ((mid or 0) - 3) * sg, cp, cq
    for i = 1, n do
      local j = i % n + 1
      m:face(o[1], o[2], o[3], 0xFFFF, hub, ring[1][i], ring[1][j])
      for k = 1, #R - 1 do m:face(o[1], o[2], o[3], 0xFFFF, ring[k][i], ring[k + 1][i], ring[k + 1][j]) m:face(o[1], o[2], o[3], 0xFFFF, ring[k][i], ring[k + 1][j], ring[k][j]) end
    end
  end
  local function stickers(m, kid, set)
    local q, art = SPOT[kid], ART[set]
    if not q or not art then return end
    local body = KART.build(kid, "shell", 0xFFFF)
    lay(m, body, art.side, 1, 1, q.side[1], q.side[2], q.side[3], 1)       -- rechts: von aussen liegt vorn rechts
    lay(m, body, art.side, 1, -1, q.side[1], q.side[2], q.side[3], -1)
    if q.hood then lay(m, body, art.hood, 2, 1, 0, q.hood[1], q.hood[2], -1) end
    lay(m, body, art.plate, 3, -1, q.plate[3] or 0, q.plate[1], q.plate[2], 1, q.plate[4] and -q.plate[4])
  end
  --- Leuchtroehren unter den Schwellern und hinten
  local function tubes(m, kid, c)
    local w = KART.spec(kid).wheels or { { 1, 1.0, 1 }, { 1, -1.0, 1 } }
    local z0, z1, x, y = w[2][2] + 0.44, w[1][2] - 0.44, 0.86, 0.17
    for s = -1, 1, 2 do K.tube(m, { { s * x, y, z0, 0.034 }, { s * x, y, z1, 0.034 } }, 6, c, c, c) end
    K.tube(m, { { -0.48, y, -1.34, 0.032 }, { 0.48, y, -1.34, 0.032 } }, 6, c, c, c)
  end
  function T.build(kid, tune, hue)
    local m = G.M3.newMesh()
    K.fine = true
    if tune.set > 0 then stickers(m, kid, tune.set) end
    if tune.glow > 0 then
      local c = G.TUNE.color(tune.glow, 0, hue / T.HUES)
      tubes(m, kid, gfx.rgb(c[1], c[2], c[3]))
    end
    return m
  end

  --- Wirft das Kart r gerade Licht auf die Strasse?
  function T.lit(r) return r.tune and r.tune.glow > 0 and r3d.gl_lamp and G.LIGHT.pools() and true or false end

  --- Je Kamerabild: eine Lampe je Kart auf Hoehe des Belags, auch unter gemalten Karts
  function T.lamps(now)
    for _, r in ipairs(G.racers) do
      if T.lit(r) and r.z then
        local x, y, z, dx, dz, _
        if G.K3D.shown(r) then
          local o = r.mesh3d
          x, y, z, dx, dz = o.x, o.y + 0.02, o.z, sin(o.yaw), cos(o.yaw)
        else
          x, _, z, dx, _, dz = G.evalTrack3D(r.z, r.x, r.route)
          local alt, hop = G.PHYS.airOf(r)
          y = G.K3GROUND.at(r, r.z, r.x) + (r.isPlayer and G.airAlt + G.hopZ * 0.012 or alt + hop * 0.012) + 0.02
        end
        local ex, ez = x - G.cam3dX, z - G.cam3dZ
        if ex * ex + ez * ez < 80 * 80 then
          local c, p = G.TUNE.color(r.tune.glow, now), 1.5 * (1 + 0.10 * sin(now * 4 + (r.drv or 0))) / 255
          r3d.gl_lamp(x, y, z, 2.8, c[1] * p, c[2] * p, c[3] * p, dx, 0, dz, -1)
        end
      end
    end
  end
end
