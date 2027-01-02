-- Lola-Kart 3D · Strecke 15 (Freibad Wasserscheu): Seitenraender
--
-- Eine einzige Rechnung fuer Rasenstreifen, Zaeune und Kollision:
--   measure()  misst je Segment und Seite, wie viel Platz neben der Bahn ist (Becken, andere Bahnen, enge Kurven),
--              und legt dort den Zaun fest: s.eL / s.eR = Abstand des Zauns von der Fahrbahnmitte (nil: hier ist offen)
--   limits()   setzt daraus die Grenze fuer die Karts: genau ein halbes Kart vor dem Zaun
--   draw()     zeichnet genau diesen Zaun. Jedes Zaunstueck faengt mit einem Pfosten an und hoert mit einem auf.
-- Zwischen Bahn und Zaun liegt Rasen, Sand oder flaches Wasser: Dort darf man fahren und wird langsamer (core/verge.lua).
-- Auf Rutschen, Turm und Abkuerzungen steht der Zaun direkt am Rand (wie W.borders und W.limits aus track14_wege.lua).
return function(G, S15, K, W)
  local R = {}
  local floor, sqrt, abs, min, max = math.floor, math.sqrt, math.abs, math.min, math.max
  local T, Z, full = K.T, S15.Z, S15.full
  local BASE, KART, AIR = 1.2, 1.35, .55                     -- Zaun am Bahnrand, halbes Kart, Luft dazwischen
  R.BASE = BASE

  -- So breit ist der befahrbare Streifen hoechstens (Einheiten neben dem Randstein)
  local WIDE = { [Z.EINGANG] = 5, [Z.FUSS] = 3, [Z.BABY] = 6.5, [Z.BERG] = 4.5, [Z.KANAL] = 4, [Z.KIOSK] = 6, [Z.WIESE] = 8.5, [Z.VOLLEY] = 7, [Z.SPIEL] = 7, [Z.WELLE] = 7.5, [Z.TURM] = 3, [Z.SPRUNG] = 6 }

  local function free(segs, i, side)
    local s = segs[i]
    if s.gap or s.ownWall or s.air or s.slide then return 0 end
    local b = S15.bandAt(s.wx - K.OX, s.wz - K.OZ)
    if b then return b.w - s.hw - BASE end
    local most, turn = WIDE[s.zone] or 0, 0
    for k = -4, 4 do turn = turn + (segs[(i + k - 1) % G.NUM_SEGS + 1].dYaw or 0) / 9 end
    if turn * side > 1e-3 then most = min(most, max(0, .55 * s.ds / abs(turn) - s.hw - BASE)) end
    local N = S15.natur
    local here = N.poolAt(s.wx - K.OX, s.wz - K.OZ)
    local near = {}
    local function road(list, a, b, rt)
      for k = a, b do
        local q = list[k]
        local d = rt and 99 or min(abs(k - i), G.NUM_SEGS - abs(k - i))
        if d > 16 and not q.gap and abs(q.wy - s.wy) < 7 and abs(q.wx - s.wx) < 50 and abs(q.wz - s.wz) < 50 then near[#near + 1] = { q.wx, q.wz, q.hw + BASE + (rt and 1.6 or 0), rt } end
      end
    end
    road(segs, 1, G.NUM_SEGS)
    for _, rt in ipairs(G.ROUTES.list) do road(rt.segs, rt.from, rt.to, rt) end
    local ok, d = 0, 0
    while d <= most do
      local o = side * (s.hw + BASE + d)
      local x, z = s.wx + s.rx * o, s.wz + s.rz * o
      local p = N.poolAt(x - K.OX, z - K.OZ, here and 1.2 or -1.6)
      if p ~= here then break end
      if S15.bandAt(x - K.OX, z - K.OZ, 1.5) then break end
      local hit = false
      for _, q in ipairs(near) do
        local e = sqrt((q[1] - x) ^ 2 + (q[2] - z) ^ 2) - q[3]
        if e < (q[4] and 1.2 or d + 2.5) then hit = true break end
      end
      if hit then break end
      ok, d = d, d + .5
    end
    return ok
  end

  function R.measure(segs)
    local n = G.NUM_SEGS
    for _, side in ipairs({ -1, 1 }) do
      local D = {}
      for i = 1, n do D[i] = free(segs, i, side) end
      for pass = 1, 2 do                                       -- allmaehlich schmaler werden, vorwaerts und zurueck, rund herum
        for i = 1, n do local p = D[(i - 2) % n + 1] D[i] = min(D[i], p + .6) end
        for i = n, 1, -1 do local q = D[i % n + 1] D[i] = min(D[i], q + .6) end
      end
      for i = 1, n do
        local s = segs[i]
        if not s.ownWall then s[side < 0 and "eL" or "eR"] = s.hw + BASE + D[i] end
      end
    end
  end

  --- Nach W.borders (openL, noRailL ...): Grenzen der Hauptstrecke
  function R.limits(segs)
    for i = 1, G.NUM_SEGS do
      local s = segs[i]
      if not s.gap and not s.ownWall then
        local shut = true
        for side = -1, 1, 2 do
          local L = side < 0
          local wall, lim, kind, bank = L and "wallL" or "wallR", L and "limL" or "limR", L and "kindL" or "kindR", L and "bankL" or "bankR"
          local e = L and s.eL or s.eR
          local x = (e - AIR - KART) / s.hw
          if L and s.openL or not L and s.openR then
            s[wall], s[L and "softL" or "softR"], shut = 1.05, true, false
            s[L and "eL" or "eR"] = nil
          elseif x <= 1.1 then s[wall] = max(.05, x)
          else s[wall], s[lim], s[kind], s[bank], s.verge = nil, x, "solid", 1.2, true end
        end
        s.solidGround, s.curbH, s.closed, s.fenced = true, .1, shut or nil, true
      end
    end
  end

  ---------------------------------------------------------------------------
  -- Zeichnen
  ---------------------------------------------------------------------------
  local KIND = { [Z.EINGANG] = "latten", [Z.FUSS] = "rohr", [Z.BABY] = "seil", [Z.BERG] = "hecke", [Z.KANAL] = "rohr", [Z.KIOSK] = "latten", [Z.WIESE] = "hecke", [Z.VOLLEY] = "netz", [Z.SPIEL] = "bunt",
    [Z.WELLE] = "seil", [Z.TURM] = "rohr", [Z.SPRUNG] = "seil", [Z.RAUPE] = "bunt" }
  local DRY = { [Z.BABY] = "latten", [Z.WELLE] = "hecke", [Z.SPRUNG] = "rohr" }
  local STEEL, WHITE, WOOD = { 196, 212, 224 }, { 252, 250, 244 }, { 196, 150, 98 }
  local GAY = { { 236, 84, 84 }, { 255, 200, 60 }, { 74, 176, 232 }, { 110, 196, 92 } }
  local HIGH = { latten = 1.7, rohr = 1.9, hecke = 2.3, netz = 2.7, bunt = 1.7, seil = .5 }

  local function kindOf(s, e)
    local k = KIND[s.zone] or "rohr"
    if k == "seil" and not S15.natur.poolAt(s.wx - K.OX, s.wz - K.OZ, -2) then k = DRY[s.zone] end
    if k ~= "seil" and e < s.hw + BASE + .2 and k ~= "bunt" then k = "rohr" end       -- direkt an der Bahn: schmales Gelaender
    return k
  end
  R.kindOf = kindOf

  local function post(x, y, z, kind, cap)
    if kind == "seil" then return end
    local w = cap and .34 or .2
    local h = HIGH[kind] + (cap and .55 or .15)
    local c = kind == "hecke" and WOOD or kind == "rohr" and STEEL or WHITE
    if not full() then K.quad({ x - w, y + h, z }, { x + w, y + h, z }, { x + w, y, z }, { x - w, y, z }, c) return end
    K.box(x - w, y - .8, z - w, x + w, y + h, z + w, c, nil, nil, true)
    if cap then                                              -- Zaunende: dicker Pfosten mit Katzenkopf
      local t = h + y
      K.box(x - .5, t, z - .5, x + .5, t + .8, z + .5, { 255, 176, 84 }, nil, nil, true)
      for s = -1, 1, 2 do K.tri({ x + s * .5, t + .8, z }, { x + s * .1, t + .8, z }, { x + s * .36, t + 1.35, z }, { 236, 140, 60 }, { 0, 0, 1 }) K.tri({ x, t + .8, z + s * .5 }, { x, t + .8, z + s * .1 }, { x, t + 1.35, z + s * .36 }, { 236, 140, 60 }, { 1, 0, 0 }) end
    end
  end

  --- list[from..to]: Hauptstrecke (ring = true) oder Abkuerzung. skip(s, side) = hier baut jemand anders den Rand
  function R.draw(list, from, to, ring, skip)
    local step = full() and 1 or 4
    local floors = 0
    local function at(i) return ring and list[(i - 1) % G.NUM_SEGS + 1] or list[i] end
    local function open(i, side)
      local s = at(i)
      if not s or s.gap or s.ownWall or skip and skip(s, side) then return true end
      if side < 0 then return s.noRailL or not s.eL else return s.noRailR or not s.eR end
    end
    local N = S15.natur
    for side = -1, 1, 2 do
      local prevKind
      local i = from
      while i <= to - (ring and 0 or 1) do
        local n = min(step, to - i + (ring and 1 or 0))
        local s, q = at(i), at(i + n)
        if not q or open(i, side) then prevKind = nil i = i + 1
        else
          local last = open(i + n, side)
          local function P(e)
            local o = side < 0 and e.eL or e.eR or s.eL and side < 0 and s.eL or side > 0 and s.eR or e.hw + BASE
            local x, z = e.wx - K.OX + e.rx * o * side, e.wz - K.OZ + e.rz * o * side
            local far = o - e.hw
            local y = e.wy
            if far > 2 and not e.air then y = y + (max(N.ground(x, z), e.wy - 2) - y) * min(1, (far - 2) / 2) end
            return x, y, z, o
          end
          local x0, y0, z0, e0 = P(s)
          local x1, y1, z1 = P(q)
          local kind = kindOf(s, e0)
          local len = sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2)
          local inn = { -side * s.rx, .2, -side * s.rz }
          K.maxD = full() and 210 or 120
          local function rail(h0, h1, col, tex, us, vs) K.quad({ x1, y1 + h1, z1 }, { x0, y0 + h1, z0 }, { x0, y0 + h0, z0 }, { x1, y1 + h0, z1 }, col, tex, us, vs, inn) end
          if kind == "seil" then                              -- Schwimmleine: rot-weisse Walzen auf dem Wasser
            y0, y1 = N.WATER, N.WATER
            local c = (i // step) % 2 == 0 and GAY[1] or WHITE
            if full() then
              local m = max(1, floor(len / 1.3 + .5))
              for k = 0, m - 1 do
                local function L(t) return x0 + (x1 - x0) * t, z0 + (z1 - z0) * t end
                local ax, az = L((k + .08) / m) local bx, bz = L((k + .92) / m)
                local col = (i * 3 + k) % 4 < 2 and GAY[1] or WHITE
                K.prism(K.strip({ ax, az }, { bx, bz }, .62), y0 - .12, y0 + .34, col, nil, nil, nil, nil, true)
              end
            else rail(-.1, .4, c) end
          elseif kind == "hecke" then
            if full() then
              local nx, nz = side * s.rx, side * s.rz
              local function H(x, y, z, d, h) return { x + nx * d, y + h, z + nz * d } end
              K.solid = true
              K.quad(H(x1, y1, z1, 0, 2.2), H(x0, y0, z0, 0, 2.2), H(x0, y0, z0, -.1, -.3), H(x1, y1, z1, -.1, -.3), K.WHITE, T.HEDGE, len / 4, .7, inn)
              K.quad(H(x1, y1, z1, 1.2, 2.3), H(x0, y0, z0, 1.2, 2.3), H(x0, y0, z0, 0, 2.2), H(x1, y1, z1, 0, 2.2), { 255, 255, 236 }, T.HEDGE, len / 4, .4, { 0, 1, 0 })
              K.quad(H(x1, y1, z1, 1.2, 2.3), H(x0, y0, z0, 1.2, 2.3), H(x0, y0, z0, 1.3, -.5), H(x1, y1, z1, 1.3, -.5), { 226, 226, 216 }, T.HEDGE, len / 4, .7, { nx, 0, nz })
              if prevKind ~= "hecke" or last then
                local x, y, z = last and x1 or x0, last and y1 or y0, last and z1 or z0
                K.quad(H(x, y, z, 1.2, 2.3), H(x, y, z, 0, 2.2), H(x, y, z, -.1, -.3), H(x, y, z, 1.3, -.4), K.WHITE, T.HEDGE, .4, .7)
              end
              K.solid = false
            else rail(-.3, 2.2, K.WHITE, T.HEDGE, len / 5, .7) end
          elseif kind == "netz" then
            rail(2.2, 2.6, (i // 2) % 2 == 0 and { 66, 140, 226 } or WHITE)
            if full() then for h = .4, 1.8, .7 do rail(h, h + .1, { 226, 236, 244 }) end else rail(1, 1.2, WHITE) end
            if i % 3 == 0 then post(x0, y0, z0, kind) end
          elseif kind == "latten" or kind == "bunt" then
            rail(1.18, 1.36, kind == "bunt" and { 250, 246, 234 } or WHITE)
            if full() then
              rail(.45, .62, { 236, 234, 226 })
              local m = max(2, floor(len / .95 + .5))
              for k = 0, m - 1 do
                local t, u = (k + .2) / m, (k + .72) / m
                local ax, ay, az = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, z0 + (z1 - z0) * t
                local bx, by, bz = x0 + (x1 - x0) * u, y0 + (y1 - y0) * u, z0 + (z1 - z0) * u
                local d = .09
                K.quad({ bx + inn[1] * d, by + 1.7, bz + inn[3] * d }, { ax + inn[1] * d, ay + 1.7, az + inn[3] * d }, { ax + inn[1] * d, ay - .3, az + inn[3] * d }, { bx + inn[1] * d, by - .3, bz + inn[3] * d }, kind == "bunt" and GAY[(i + k) % 4 + 1] or WHITE, nil, 1, 1, inn)
              end
            else rail(.2, 1.1, kind == "bunt" and GAY[(i // step) % 4 + 1] or { 240, 238, 230 }) end
          else
            rail(1.68, 1.9, STEEL)
            if full() then rail(1.05, 1.2, { 160, 180, 196 }) rail(.45, .58, { 160, 180, 196 }) else rail(.7, 1, { 160, 180, 196 }) end
            if i % (full() and 2 or 8) == 0 then post(x0, y0, z0, kind) end
          end
          if prevKind ~= kind then post(x0, y0, z0, kind, prevKind == nil) end
          if last then post(x1, y1, z1, kind, true) end
          prevKind = kind
          i = i + n
        end
      end
    end
    K.maxD = 0
    return floors
  end

  return R
end
