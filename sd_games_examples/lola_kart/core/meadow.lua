-- Lola-Kart 3D · Wiese: neben der Strecke ueberall fahren, bis etwas Sichtbares im Weg steht
--
-- Gilt nur auf Strecken, die MEADOW.build() aufrufen (Strecke 9). Auf der Fahrbahn aendert sich nichts. Wer weiter als
-- OUT hinausrollt, faehrt frei in der Welt (r.field), aufgehalten nur von Waenden, Stammen und der Hecke.
--
-- Ort: Jedes Kart hat weiterhin r.z und r.x. Auf der Wiese gehoeren sie zum naechstgelegenen Streckensegment; der Ort in der
-- Welt ist damit immer genau bestimmt. Quert ein Kart den Garten, springt r.z deshalb (das Kart nicht).
-- Fortschritt: f.z ist die letzte ehrlich erreichte Streckenposition. Ehrlich heisst: Seit dem Verlassen der Strasse ist die
-- Strecke hoechstens um den gefahrenen Weg plus BONUS gewachsen, und nie um mehr als BONUS auf einmal. Sonst gilt r.strayZ = f.z fuer Platz und Runde, und wer so
-- auf die Strasse kommt, wird dorthin zurueckgesetzt, wo er sie verlassen hat.
-- WLAN: Flughoehe und Zustand (PHYS.airReport) tragen auch Wiese und strayZ, core/glide.lua glaettet dort in der Welt.
return function(G)
  local floor, sqrt, abs, min, max, atan, sin, cos, pi = math.floor, math.sqrt, math.abs, math.min, math.max, math.atan, math.sin, math.cos, math.pi
  local M = { on = false }
  G.MEADOW = M

  local OUT, IN   = 1.20, 1.12      -- Querlage, ab der die Wiese beginnt / wieder die Strasse gilt
  local BONUS     = 33              -- so viele Segmente (rund 100 m) darf man abkuerzen
  local CELL      = 16              -- Kachel der Vorauswahl (Welteinheiten)
  local REACH     = 3.5             -- so weit um eine Kachel zaehlen Hindernisse mit
  local SIGHT     = 13              -- dasselbe fuer hohe Waende, die der Kamera im Weg stehen
  local TALL      = 6.0             -- ab dieser Hoehe
  local STRAIGHT  = 1.10            -- weiter quer zur Strasse bleibt das Kart noch im freien Fahren
  local JOIN      = 0.90            -- hoechstens so schraeg faehrt man von der Wiese auf eine Abkuerzung auf, sonst quert man sie
  local BACKWARDS = 1.75            -- noch weiter herum: Auf der Strasse dreht es sich von selbst in Fahrtrichtung
  local TURN      = 2.4             -- so schnell (rad/s)
  local BUSH_SLOW = 0.86            -- so viel Tempo bleibt nach einem Busch oder Schild
  local BUSH_R    = 1.5
  local RAISED    = 0.6             -- hoeher liegt die Fahrbahn nicht mehr auf der Wiese, sondern darueber (Schanze und ihre Flugbahn)
  local NONE      = {}

  local cells, safe, wet, per = {}, {}, {}, 3

  function M.clear() M.on, cells, safe, wet, M.map = false, {}, {}, {}, nil end

  local function wrap(a) return (a + pi) % (2 * pi) - pi end
  local function key(x, z) return floor(x / CELL) * 4096 + floor(z / CELL) end

  local function put(list, x0, z0, x1, z1, pad, item)
    for cx = floor((min(x0, x1) - pad) / CELL), floor((max(x0, x1) + pad) / CELL) do
      for cz = floor((min(z0, z1) - pad) / CELL), floor((max(z0, z1) + pad) / CELL) do
        local k = cx * 4096 + cz
        local c = cells[k]
        if not c then c = { walls = {}, sight = {}, soft = {} } cells[k] = c end
        local l = c[list]
        l[#l + 1] = item
      end
    end
  end

  --- Eine Wand von (ax, az) nach (bx, bz), thick = halbe Dicke, h = Hoehe
  local function wall(ax, az, bx, bz, thick, h)
    local w = { ax, az, bx, bz, thick or 0 }
    put("walls", ax, az, bx, bz, REACH, w)
    if (h or 0) > TALL then put("sight", ax, az, bx, bz, SIGHT, w) end
  end

  --- Macht die ganze Wiese befahrbar. Nach VERGE.build() aufrufen. spec:
  --   x0, z0, x1, z1 (Hecke aussen), solids (aus VERGE.watch), water = { {x0,z0,x1,z1} }
  --   lines = { {ax, az, bx, bz, halbe Dicke, Hoehe} } (Waende, die nicht aus Kaesten gebaut sind)
  --   map = function(x, z) (Ort auf der kleinen Karte)
  function M.build(segs, spec)
    M.clear()
    wet, M.map, per = spec.water or {}, spec.map, 0
    for _, s in ipairs(segs) do per = per + s.ds / #segs end
    for _, b in ipairs(spec.solids) do
      local x0, z0, x1, z1, y0, y1 = b[1], b[2], b[3], b[4], b[5], b[6]
      local mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
      if y0 < 2 and y1 > 0.9 then
        if b.post then put("soft", mx, mz, mx, mz, REACH, { mx, mz })
        elseif b.tree then wall(mx - 0.01, mz, mx + 0.01, mz, G.clamp(b.tree * 0.045, 0.6, 1.0))      -- nur der Stamm
        else
          local h = y1 - y0
          wall(x0, z0, x1, z0, 0, h) wall(x1, z0, x1, z1, 0, h) wall(x1, z1, x0, z1, 0, h) wall(x0, z1, x0, z0, 0, h)
        end
      end
    end
    for _, l in ipairs(spec.lines or NONE) do wall(l[1], l[2], l[3], l[4], l[5], l[6]) end
    for k = 0, 7 do                -- die Hecke in Stuecken, damit keine Kachel doppelt zaehlt
      local xa, xb = spec.x0 + (spec.x1 - spec.x0) * k / 8, spec.x0 + (spec.x1 - spec.x0) * (k + 1) / 8
      local za, zb = spec.z0 + (spec.z1 - spec.z0) * k / 8, spec.z0 + (spec.z1 - spec.z0) * (k + 1) / 8
      wall(xa, spec.z0, xb, spec.z0, 0.3, 9) wall(xa, spec.z1, xb, spec.z1, 0.3, 9)
      wall(spec.x0, za, spec.x0, zb, 0.3, 9) wall(spec.x1, za, spec.x1, zb, 0.3, 9)
    end
    -- Wo VERGE wegen Platzmangels eine Wand direkt an den Randstein gesetzt hat, halten jetzt die Dinge selbst auf
    for _, s in ipairs(segs) do
      if s.verge then
        if s.wallL == G.VERGE.WALL then s.wallL = nil end
        if s.wallR == G.VERGE.WALL then s.wallR = nil end
      end
    end
    M.on = true
  end

  --- Segment i, wie es ein Kart auf der Wiese erlebt: flaches Gras ohne Turbo, Rampe, Pfuetze oder Luecke
  function M.seg(i)
    local c = safe[i]
    if not c then
      local s = G.segs[i]
      c = { wx = s.wx, wy = s.wy, wz = s.wz, hw = s.hw, tx = s.tx, ty = 0, tz = s.tz, rx = s.rx, rz = s.rz, yaw = s.yaw, ds = s.ds,
            dYaw = 0, curve = 0, y = s.y, propL = 0, propR = 0, boostLane = 0, puddleLane = 0, rampLane = 0, zone = s.zone, tunnel = 0,
            cpf = s.cpf, verge = true, below = s.wy > RAISED, solidGround = true, curbH = s.curbH, bankL = 0.6, bankR = 0.6, limL = 99, limR = 99, top = s.top }
      safe[i] = c
    end
    return c
  end

  local function inWater(x, z)
    for _, w in ipairs(wet) do if x > w[1] and z > w[2] and x < w[3] and z < w[4] then return true end end
    return false
  end

  --- Naechstes Segment zu einem Ort. hint = bisheriges; gewechselt wird erst, wenn ein anderes klar naeher liegt.
  local function nearest(x, z, hint)
    local segs, n = G.segs, G.NUM_SEGS
    local function d2(i) local s = segs[i] return (s.wx - x) ^ 2 + (s.wz - z) ^ 2 end
    local function around(i, w)
      local bi, bd = i, 1e18
      for k = i - w, i + w do
        local j = (k - 1) % n + 1
        local d = d2(j)
        if d < bd then bi, bd = j, d end
      end
      return bi, bd
    end
    local gi, gd = 1, 1e18
    for i = 1, n, 4 do local d = d2(i) if d < gd then gi, gd = i, d end end
    gi, gd = around(gi, 4)
    if hint then
      local li, ld = around(hint, 6)
      if sqrt(ld) < sqrt(gd) + 0.6 then return li end
    end
    return gi
  end

  --- Streckenposition, Querlage und Richtung der Strasse zu einem Ort auf der Wiese
  function M.place(x, z, hint)
    local i, n = nearest(x, z, hint), G.NUM_SEGS
    local bz, bx, bi, bad = 0, 0, i, 1e18
    for k = 0, 16 do               -- innen in engen Kurven passt manchmal erst ein Nachbar: i, i + 1, i - 1, i + 2, ...
      local j = (i - 1 + (k % 2 == 0 and -k // 2 or (k + 1) // 2)) % n + 1
      local s = G.segs[j]
      local pz, px = G.ROUTES.solve((j - 1) * G.SEG_LEN + 1, ((x - s.wx) * s.rx + (z - s.wz) * s.rz) / s.hw, x, z)
      local wx, _, wz = G.evalTrack3D(pz, px)
      local off = (wx - x) ^ 2 + (wz - z) ^ 2
      if off < bad then bz, bx, bi, bad = pz, px, j, off end
      if bad < 0.0025 then break end
    end
    bz = bz % G.TRACK_LEN
    local ex, _, ez, tx, _, tz = G.evalTrack3D(bz, bx)
    return bz, bx, atan(tx, tz), bi, ex, ez
  end

  local function drop(r) r.field, r.free, r.strayZ = nil, nil, nil end
  M.drop = drop

  --- Zurueck auf die Strasse, dorthin, wo das Kart sie verlassen hat
  local function home(r, txt)
    local f = r.field
    if f then
      r.z = f.gone > 0 and f.zs <= f.z and f.zs or f.z
      for _ = 1, 60 do                 -- nicht mitten ueber dem Teich und nicht ohne Anlauf auf der Schanze
        local s = G.segs[floor(r.z / G.SEG_LEN) % G.NUM_SEGS + 1]
        if not (s.gap or s.glide or s.kicker) or r.z < G.SEG_LEN then break end
        r.z = r.z - G.SEG_LEN
      end
      r.x = f.side * 0.5
    else r.x = r.x < 0 and -0.5 or 0.5 end
    drop(r)
    r.relYaw, r.rev = 0, r.rev and 0
    r.speed, r.boostTimer, r.postBoostTarget = G.SPEED_TIERS[G.speedTier].maxSpd * 0.35, 0, nil
    r.blinkTimer, r.stallTimer = 1.2, 0
    G.releaseDrift(false)
    G.hopZ, G.hopVz, G.airAlt, G.airVy = 18, 0, 0, 0
    G.cam3dReady = false
    G.showBubble(txt, 1.8, G.C.orange)
    sfx.play("hop")
  end

  --- Beginnt hier die Wiese? Legt dann r.field an.
  local function enter(r, si, air)
    if air or abs(r.x) <= OUT or (G.fallTimer or 0) > 0 then return nil end
    local s
    if r.route then
      s = r.route.segs[si]
      if not (s and s.meadow) then return nil end
      local rt = r.route
      G.ROUTES.done(r, rt, false)
      r.route = nil
    else
      s = G.segs[si]
      if not s.verge or s.gap or s.glide or (r.x < 0 and s.wallL or r.x > 0 and s.wallR) then return nil end
    end
    if s.wy > RAISED then G.airAlt, G.airVy = max(G.airAlt or 0, s.wy), 0 end      -- seitlich von der Schanze gerollt
    r.landLim, r.rtMerge, r.roomAt, r.stuck = nil, 0, nil, 0
    r.field = { zs = r.z, z = r.z, gone = 0, way = 0, i = si, side = r.x < 0 and -1 or 1 }
    return r.field
  end

  --- Ein Schritt des eigenen Fahrers auf der Wiese. Liefert den Fortschritt auf der Strecke, nil = er ist nicht dort.
  -- air = in der Luft, bump(seite, hart) = Anstossen (PHYS)
  function M.step(r, dt, maxSpd, air, bump)
    if not M.on then return nil end
    if r.low or r.finished then if r.field then drop(r) end return nil end
    local wx, _, wz, tx, _, tz, _, _, si = G.evalTrack3D(r.z, r.x, r.route)
    local f = r.field
    if f then
      local mx, mz = wx - f.ex, wz - f.ez          -- seit dem letzten Schritt von anderen verschoben (Rempler)
      if mx * mx + mz * mz > 16 then drop(r) f = nil       -- versetzt
      else wx, wz = f.x + mx, f.wz + mz end
    end
    if f and not r.strayZ and not air and abs(r.relYaw) < JOIN and G.ROUTES.cross(r) then drop(r) return 0 end
    f = f or enter(r, si, air)
    if not f then return nil end

    local road = atan(tx, tz)
    local face = road + (r.relYaw or 0)
    local cell = cells[key(wx, wz)]
    local rev = G.FREE.on(r) and r.rev or 0
    local way = (r.speed - rev) * per / G.SEG_LEN * dt
    local x, z, touch
    x, z, face, touch = G.ROUTES.slide(r, wx, wz, face, road, way, cell and cell.walls or NONE, M.goal, dt, maxSpd, bump, pi)
    local brush = nil                -- beruehrte Buesche: Auch zwischen zweien, die dicht stehen, bremst es nur beim Hineinfahren
    for _, b in ipairs(cell and cell.soft or NONE) do
      if not air and (b[1] - x) ^ 2 + (b[2] - z) ^ 2 < BUSH_R * BUSH_R then
        brush = brush or {}
        brush[b] = true
        if not (f.brush and f.brush[b]) then
          r.speed, r.squashY = r.speed * BUSH_SLOW, 0.16
          G.camShake = max(G.camShake or 0, 0.12)
          sfx.play("bump")
        end
      end
    end
    f.brush = brush
    f.way = f.way + sqrt((x - wx) ^ 2 + (z - wz) ^ 2)
    if not air and inWater(x, z) then
      G.SPLASH.start(r, function() home(r, "PLATSCH! NASSE PFOTEN!") end)
      return 0
    end

    local L, B = G.TRACK_LEN, BONUS * G.SEG_LEN
    local pz, px, ry, i, ex, ez = M.place(x, z, f.i)
    f.i, f.x, f.wz, f.ex, f.ez = i, x, z, ex, ez
    local here = G.segs[i]
    local raised = here.wy > RAISED
    if not raised then f.foot = abs(px) < 1 and not here.gap end        -- am Fuss der Schanze: Von hier geht es hinauf, sonst daran vorbei
    local onRoad = abs(px) < IN and not (here.gap or here.glide) and (f.foot or not raised)
    local adv = (pz - f.z + B) % L - B
    local fair = adv <= B and f.gone + adv <= f.way / per * G.SEG_LEN + B
    local yaw = wrap(face - ry)
    if onRoad and not G.FREE.on(r) and abs(yaw) > BACKWARDS then yaw = yaw - (yaw < 0 and -1 or 1) * TURN * dt end
    r.relYaw = yaw
    r.x = px
    r.free = r.free or { goal = M.goal }
    local near = cells[key(x, z)]
    r.free.sight = near and near.sight or NONE
    if not fair then
      r.z = pz
      if not r.strayZ then
        r.strayZ = f.z
        if f.z ~= f.said then f.said = f.z G.showBubble("ABKUERZEN ZAEHLT NICHT! ZURUECK ZUR STRASSE!", 1.8, G.C.orange) end
      end
      if onRoad and not air then home(r, "SO NICHT! HIER GEHT ES WEITER!") end
      return 0
    end
    r.z, r.strayZ = f.z, nil                 -- PHYS zaehlt adv dazu und wertet dabei die Runde
    f.gone, f.z = f.gone + adv, pz
    if onRoad and not air and (raised or G.FREE.on(r) or abs(yaw) < STRAIGHT) then drop(r) end
    return adv
  end

  --- Punkt auf der kleinen Karte fuer ein Kart auf der Wiese, sonst nil
  function M.mapPoint(r)
    if not (r.field and M.map) then return nil end
    local x, _, z = G.evalTrack3D(r.z, r.x)
    local mx, my = M.map(x, z)
    return { x = mx, y = my }
  end

  --- Wohin sich ein Kart dreht, das in einer Ecke feststeckt: weg von den Waenden (die Strasse kann dahinter liegen),
  --- ohne nx, nz zur naechsten Strasse
  function M.goal(x, z, nx, nz)
    if nx and nx * nx + nz * nz > 0.01 then return x + nx, z + nz, true end
    local s = G.segs[nearest(x, z)]
    return s.wx, s.wz
  end
end
