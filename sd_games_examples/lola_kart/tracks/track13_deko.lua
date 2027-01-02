-- Lola-Kart 3D · Strecke 13: Schmuck am Biketrail, am Bachsprung und am Hasenbruennele
--
-- Torbogen mit Pfote am Anfang des Trails, Pfeiltafeln in den Kehren, Fahnen vor dem Bach und die Quelle mit dem Hasen.
-- Nur Ansehen, nichts davon beruehrt die Bahn. Koordinaten wie in tracks/track13_kit.lua.
return function(G, S13, KIT)
  local D = {}
  local sin, cos, pi, abs = math.sin, math.cos, math.pi, math.abs
  local T, B = KIT.T, S13.castle
  local WOOD, LOG = { 132, 92, 58 }, { 104, 70, 46 }
  local CREAM, INK, GOLD, PINK, BLUE = { 252, 240, 214 }, { 54, 40, 44 }, { 250, 196, 60 }, { 244, 120, 160 }, { 70, 150, 214 }
  D.SPRING = { -103, 231.5 }

  local function full() return G.detail3d >= 2 end

  --- Rahmen am Segment: o quer, y ueber der Bahn, f in Fahrtrichtung
  local function frame(s)
    local l = math.sqrt(s.tx * s.tx + s.tz * s.tz)
    local tx, tz = s.tx / l, s.tz / l
    return function(o, y, f) f = f or 0 return { s.wx - KIT.OX + s.rx * o + tx * f, s.wy + y, s.wz - KIT.OZ + s.rz * o + tz * f } end, { -tx, .25, -tz }
  end

  --- Vieleck aus Punkten { quer, hoch }, flach vor einer Tafel
  local function poly(P, n, pts, col, f)
    for i = 2, #pts - 1 do KIT.tri(P(pts[1][1], pts[1][2], f), P(pts[i][1], pts[i][2], f), P(pts[i + 1][1], pts[i + 1][2], f), col, n) end
  end
  local function disc(P, n, x, y, rx, ry, col, f, k)
    local pts = {}
    for i = 0, k - 1 do pts[i + 1] = { x + cos(i * 2 * pi / k) * rx, y + sin(i * 2 * pi / k) * ry } end
    poly(P, n, pts, col, f)
  end
  local function plate(P, n, x0, y0, x1, y1, col, tex, f)
    KIT.quad(P(x0, y1, f), P(x1, y1, f), P(x1, y0, f), P(x0, y0, f), col, tex, (x1 - x0) / 6, 1, n)
  end
  local function post(P, x, top, r, foot)
    if not full() then KIT.quad(P(x - r, top, 0), P(x + r, top, 0), P(x + r, foot or -7, 0), P(x - r, foot or -7, 0), LOG) return end    -- Tab5: ein Brett statt fuenf Seiten
    local p = P(x, 0, 0)
    KIT.box(p[1] - r, p[2] + (foot or -7), p[3] - r, p[1] + r, p[2] + top, p[3] + r, LOG, nil, nil, true)
  end
  local function paw(P, n, x, y, k, col, f)
    disc(P, n, x, y - .35 * k, .95 * k, .75 * k, col, f, 8)
    for i = -1, 1 do disc(P, n, x + i * .95 * k, y + (i == 0 and 1.05 or .72) * k, .38 * k, .48 * k, col, f, 6) end
  end

  --- Torbogen ueber der Bahn, Tafel mit Pfoten oder Wellen
  local function arch(s, col, art)
    local P, n = frame(s)
    local w, h = s.hw + (s.berm and 4.2 or 3.4), 12.5
    KIT.maxD = 330
    post(P, -w, h + 4.4, .75) post(P, w, h + 4.4, .75)
    plate(P, n, -w, h, w, h + 4.2, col, nil, 0)
    if not full() then KIT.maxD = 0 return end
    plate(P, n, -w, h - .4, w, h, INK, nil, -.1) plate(P, n, -w, h + 4.2, w, h + 4.6, INK, nil, -.1)
    KIT.maxD = 220
    if art == "pfote" then
      for i = -2, 2 do paw(P, n, i * w * .38, h + 2, i == 0 and 1.35 or .85, i == 0 and CREAM or GOLD, -.2) end
    else
      for i = -3, 3 do                                                        -- Wellen, in der Mitte ein springender Fisch
        local x = i * w * .29
        poly(P, n, { { x - w * .145, h + .3 }, { x, h + 1.5 }, { x + w * .145, h + .3 } }, CREAM, -.2)
      end
      disc(P, n, 0, h + 2.8, 1.5, .8, GOLD, -.3, 8)
      poly(P, n, { { 1.2, h + 2.8 }, { 2.5, h + 3.7 }, { 2.5, h + 1.9 } }, GOLD, -.3)
      disc(P, n, -.8, h + 3, .2, .2, INK, -.4, 6)
    end
    KIT.maxD = 0
  end

  --- Kurventafel aussen in der Kehre, dieselbe wie auf den anderen Strecken. side = Aussenseite (-1 oder 1)
  local function curve(s, side, k)
    local off = side * (s.hw + (s.berm and 5.6 or 4.2))         -- hinter der Krone einer Steilkurve
    G.SHAPES.curveSign(s.wx + s.rx * off, s.wz + s.rz * off, s, s.wy + 3.2, s.wy + 6.6, 2.3, -side, k % 2 == 0 and G.C.amber or G.C.orange, 200, 7)
  end

  local function pennant(s, o, col)
    local P, n = frame(s)
    KIT.maxD = 230
    post(P, o, 8, .22)
    KIT.tri(P(o, 8, 0), P(o, 5, 0), P(o + (o > 0 and 3.8 or -3.8), 6.6, 1), col, n)
    KIT.maxD = 0
  end

  --- Hasenbruennele: achteckiges Becken, darueber ein steinerner Hase, der Wasser spuckt
  local function spring()
    local x, z = D.SPRING[1], D.SPRING[2]
    local y = B.lie(x, z)
    local fx, fz = 47, 8                                                      -- schaut denen entgegen, die von Osten kommen
    local l = math.sqrt(fx * fx + fz * fz) fx, fz = fx / l, fz / l
    local function P(o, h, f) return { x - fz * o + fx * f, y + h, z + fx * o + fz * f } end
    local STONE, PALE = { 214, 204, 184 }, { 244, 238, 226 }
    local n = full() and 8 or 5
    local function ring(r, f0) local p = {} for i = 1, n do local a = i * 2 * pi / n local q = P(sin(a) * r, 0, f0 + cos(a) * r) p[i] = { q[1], q[3] } end return p end
    KIT.maxD = 300
    KIT.prism(ring(7.4, 2), y - 5, y + 2.6, STONE, T.RUIN, 6, { 236, 226, 206 }, nil, true)
    for i = 1, n do                                                           -- Wasser im Becken
      local a, b = i * 2 * pi / n, (i + 1) * 2 * pi / n
      KIT.tri(P(0, 2.75, 2), P(sin(a) * 6.2, 2.75, 2 + cos(a) * 6.2), P(sin(b) * 6.2, 2.75, 2 + cos(b) * 6.2), i % 2 == 0 and { 96, 176, 214 } or { 84, 162, 204 }, { 0, 1, 0 })
    end
    KIT.prism(ring(2.5, -2.2), y, y + 7, STONE, T.RUIN, 6, nil, nil, true)
    -- der Hase: Kopf, Loeffel, Gesicht
    local r = { { 7, 1.7 }, { 8.4, 2.9 }, { 10.6, 3.1 }, { 12.6, 2.1 }, { 13.3, .6 } }
    local m = full() and 10 or 5
    for k = 1, #r - 1 do for i = 1, m do
      local a, b, p, q = i * 2 * pi / m, (i + 1) * 2 * pi / m, r[k], r[k + 1]
      KIT.quad(P(sin(a) * q[2], q[1], -2 + cos(a) * q[2]), P(sin(b) * q[2], q[1], -2 + cos(b) * q[2]), P(sin(b) * p[2], p[1], -2 + cos(b) * p[2]), P(sin(a) * p[2], p[1], -2 + cos(a) * p[2]),
               PALE, nil, 1, 1, { P(sin(a) * 9, 0, cos(a) * 9)[1] - x, k - 2, P(sin(a) * 9, 0, cos(a) * 9)[3] - z })
    end end
    local out = { fx, .1, fz }
    for side = -1, 1, 2 do
      local flop = side > 0 and full()                                        -- ein Loeffel steht, einer knickt ab
      local a, b, c = { side * 1.3, 12.4 }, { side * 2.1, flop and 16.4 or 17.6 }, { side * 2.4, 20.6 }
      local function ear(p, q, w0, w1, g, col)
        KIT.quad(P(q[1] - w1, q[2], g), P(q[1] + w1, q[2], g), P(p[1] + w0, p[2], g), P(p[1] - w0, p[2], g), col, nil, 1, 1, out)
      end
      ear(a, b, .7, 1.1, -2, PALE) ear(a, b, .3, .6, -1.85, PINK)
      if flop then
        KIT.quad(P(1.0, 16.4, -2), P(3.2, 16.4, -2), P(5.4, 14.0, -1), P(4.3, 13.2, -1), PALE, nil, 1, 1, out)
      else ear(b, c, 1.1, .35, -2, PALE) ear(b, { c[1], c[2] - .9 }, .6, .15, -1.85, PINK) end
      if full() then
        disc(function(o, h, f) return P(o, h, f) end, out, side * 1.25, 11, .45, .62, INK, .75, 8)
        disc(function(o, h, f) return P(o, h, f) end, out, side * 1.12, 11.25, .15, .2, CREAM, .82, 5)
      end
    end
    disc(function(o, h, f) return P(o, h, f) end, out, 0, 10.1, .5, .36, PINK, 1.2, 6)
    plate(function(o, h, f) return P(o, h, f) end, out, -.45, 8.3, .45, 9.3, { 255, 255, 255 }, nil, 1.2)
    local jet = { { 8.4, 1.1 }, { 8.7, 2.6 }, { 7.6, 4.2 }, { 5.4, 5.2 }, { 2.8, 5.8 } }       -- der Strahl
    for i = 1, #jet - 1 do
      local a, b = jet[i], jet[i + 1]
      local w = .35 + i * .07
      KIT.quad(P(-w, b[1], b[2]), P(w, b[1], b[2]), P(w, a[1], a[2]), P(-w, a[1], a[2]), { 176, 226, 246 }, nil, 1, 1, { fx, .5, fz })
      if full() then KIT.quad(P(0, b[1] + w, b[2]), P(0, b[1] - w, b[2]), P(0, a[1] - w, a[2]), P(0, a[1] + w, a[2]), { 150, 208, 236 }, nil, 1, 1, { -fz, .3, fx }) end
    end
    KIT.maxD = 0
  end

  function D.build(segs)
    arch(segs[S13.land + 9], { 206, 70, 58 }, "pfote")
    arch(segs[S13.brookLip - 9], BLUE, "bach")
    local last, count = 0, 0
    for i = S13.land + 6, S13.brookLip - 10 do                                -- nur, wo auch der Anlieger steht
      local s = segs[i]
      local bend = s.dYaw or 0
      local side = bend > 0 and -1 or 1
      if abs(bend) > .07 and i - last >= (full() and 4 or 9) and not (s.mouth and s.mouth.side == side) and not (side < 0 and s.noRailL) then
        last, count = i, count + 1
        curve(s, side, count)
      end
    end
    local cols = { PINK, GOLD, CREAM, BLUE }
    for k = 0, full() and 3 or 1 do for side = -1, 1, 2 do
      local s = segs[S13.brookLip - 1 - k * 2]
      pennant(s, side * (s.hw + 2.8), cols[k % 4 + 1])
    end end
    spring()
  end
  return D
end
