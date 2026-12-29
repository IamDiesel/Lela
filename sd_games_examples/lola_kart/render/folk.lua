-- Figuren und Kulisse am Strassenrand als bewegliche 3D-Modelle (3D-Details VOLL auf Android und Linux).
--
-- Die Strecken wissen davon nichts: Sie stellen wie immer gemalte Bilder auf (R3H.addProp) oder zeichnen sie je Bild
-- (r3d.sprite). Zu manchen Bildern gibt es hier eine Figur. Kommt sie in die Naehe der Kamera, verschwindet das Bild
-- und das Modell steht an seiner Stelle. In der Ferne, auf dem Tab5 und bei SPARSAM bleibt es beim Bild.
--
--   FOLK.add(name, art)      Figur anmelden, siehe unten
--   FOLK.map[schluessel]     Name in R3H.spr -> Figur (FOLK.extra: weitere Bilder, die nicht in R3H.spr stehen)
--   FOLK.stage(name, ...)    Figur ohne gemaltes Bild hinstellen
--   FOLK.begin()             vor dem Aufbau einer Strecke
--   FOLK.push(now, ...)      je Kamera vor r3d.render()
--
-- art = { draw = fn(p, now, ph, look, wild, f), face = "cam" | "track", k = Groesse gegenueber dem Bild, near = Reichweite,
--         shade = Staerke der Schatten 0..1, pivot = Drehpunkt in Figurenhoehen fuer geneigte Bilder }
--   p(teil, ox, oy, oz, dyaw, pitch, roll, k)  zeichnet ein Teil (FOLK.mesh[teil] = fn(new) baut es) am Gelenk ox, oy, oz
--   ph = eigener Takt der Figur, look = Blickwinkel zur Kamera, wild = jubelnde Fans
-- Die Zahl der Flaechen je Bild ist begrenzt (BUDGET), die naechsten Figuren kommen zuerst.
return function(G)
  local sin, cos, pi, atan, max, min, floor = math.sin, math.cos, math.pi, math.atan, math.max, math.min, math.floor
  local M3, R3H = G.M3, G.R3H
  local F = { map = {}, mesh = {}, art = {}, extra = {}, better = {} }
  G.FOLK = F

  local BUDGET = { 1800, 3200, 4800 }     -- Flaechen je Bild, nach der Stufe der Sichtweite; geteilter Bildschirm teilt sie auf
  local views, viewsNow = 1, 0            -- Kameras im letzten und in diesem Bild
  local SHADE = 0.30                      -- weiche Schatten, damit Figuren auch im Gegenlicht freundlich wirken
  local capable = r3d ~= nil and r3d.hide_prop ~= nil and r3d.mesh_def ~= nil

  F.capable = capable

  local ids, faces = {}, {}               -- Teil -> Nummer im Renderer, Zahl der Flaechen
  local still = {}                        -- feste Bilder mit Figur: { art, x, y, z, h, prop }
  local seen, nextSeen, seenAt = {}, {}, -1   -- was die Strecke im letzten bzw. in diesem Bild gemalt hat
  local shown = {}                        -- davon gerade als Modell zu sehen
  local byHandle = nil                    -- Bildnummer -> Figur, fuer die laufende Strecke

  function F.add(name, art) art.name = name; F.art[name] = art end

  function F.active() return capable and M3.on and G.detail3d >= 2 end

  local function meshId(name)
    local id = ids[name]
    if id == nil then
      local m = assert(F.mesh[name], name)(M3.newMesh)
      id = r3d.mesh_def(m.v, m.f)
      id = id and id > 0 and id or false
      if not id then print("FOLK: kein Platz fuer " .. name) end
      ids[name], faces[name] = id, #m.f // 5
    end
    return id
  end

  -- Vor dem Rennen einmal ohne zu zeichnen durchspielen: So sind alle Teile gebaut und die Flaechen gezaehlt.
  local function prepare(art)
    if art.cost then return end
    art.cost = 0
    for _, wild in ipairs({ false, true }) do      -- jubelnde Fans brauchen andere Teile als ruhige
      local n = 0
      art.draw(function(name) meshId(name); n = n + faces[name] end, 0, 0, 0, wild, {})
      art.cost = max(art.cost, n)
    end
  end

  function F.begin()
    still, seen, nextSeen, shown, byHandle = {}, {}, {}, {}, nil
    F.party = false
    -- Hindernisse, fuer die es ein schoeneres Modell gibt: FOLK.better[name] = Bauplan
    if F.active() then
      for name, build in pairs(F.better) do
        local m = build(M3.newMesh)
        local id = r3d.mesh_def(m.v, m.f)
        if id and id > 0 then M3.id[name] = id end
      end
      F.better = {}
    end
  end

  local function figureOf(spr)
    if not byHandle then
      byHandle = {}
      local function set(h, name)
        if type(h) == "number" and h > 0 then byHandle[h] = F.art[name]; prepare(F.art[name]) end
      end
      for key, name in pairs(F.map) do set(R3H.spr[key], name) end
      for _, more in ipairs(F.extra) do more(set) end
    end
    return byHandle[spr]
  end

  --- Festes Bild aufstellen (aus R3H.addProp); merkt sich, ob es dazu eine Figur gibt.
  function F.place(spr, x, y, z, h, maxD, flip)
    if not F.active() then return false end
    local art = figureOf(spr)
    if not art then return false end
    local prop = r3d.add_prop(spr, x, y, z, h, maxD or 130.0, flip and true or false)
    still[#still + 1] = { art = art, x = x, y = y, z = z, h = h, prop = prop, flip = flip, ph = (x * 1.7 + z * 2.3) % 6.28 }
    return true
  end

  --- Figur ohne gemaltes Bild aufstellen. o.yaw = Blickrichtung (sonst nach art.face), o.when() = nur dann zu sehen,
  --- o.move(f, now) setzt je Bild x, y, z, yaw, lean. Weitere Felder aus o stehen der Zeichenfunktion in f zur Verfuegung.
  function F.stage(name, x, y, z, h, o)
    if not F.active() then return end
    local f = { art = F.art[name], x = x, y = y, z = z, h = h, ph = (x * 1.7 + z * 2.3) % 6.28 }
    for k, v in pairs(o or {}) do f[k] = v end
    prepare(f.art)
    still[#still + 1] = f
    return f
  end

  local function toTrack(f)
    local best, yaw = 1e18, 0
    for i = 1, #G.segs, 2 do
      local s = G.segs[i]
      local d = (f.x - s.wx) ^ 2 + (f.z - s.wz) ^ 2 + (f.y - s.wy) ^ 2 * 4
      if d < best then best, yaw = d, atan(s.wx - f.x, s.wz - f.z) end
    end
    return yaw
  end

  -- ===== Zeichnen =====

  local cur, curYaw, curH = nil, 0, 1     -- Figur, die gerade gezeichnet wird
  local s0, c0, ok = 0, 1, true
  local function part(name, ox, oy, oz, dyaw, pitch, roll, k)
    local id = ids[name]
    if not id then ok = false return end
    ox, oy, oz = ox or 0, oy or 0, oz or 0
    local lr = cur.lean
    if lr ~= 0 then
      local pv = cur.art.pivot or 0
      oy = oy - pv
      ox, oy = ox * cos(lr) - oy * sin(lr), pv + oy * cos(lr) + ox * sin(lr)
    end
    if r3d.mesh(id, cur.x + (ox * c0 + oz * s0) * curH, cur.y + oy * curH, cur.z + (-ox * s0 + oz * c0) * curH,
        curYaw + (dyaw or 0), curH * (k or 1), pitch or 0, (roll or 0) + lr, cur.art.shade or SHADE) == false then ok = false end
  end

  local function near2(f, cx, cy, cz, fx, fz)
    local dx, dy, dz = f.x - cx, f.y - cy, f.z - cz
    if dx * fx + dz * fz < -3 - f.h then return nil end
    local d2 = dx * dx + dy * dy + dz * dz
    local reach = f.art.near or max(46, min(360, f.h * 14))
    return d2 < reach * reach and d2 or nil
  end

  function F.push(now, cx, cy, cz, yaw)
    if #still == 0 and #seen == 0 and #nextSeen == 0 then return end
    local on = F.active()
    if now ~= seenAt then
      seen, nextSeen, seenAt = nextSeen, {}, now
      views, viewsNow = max(1, viewsNow), 0
    end
    viewsNow = viewsNow + 1
    shown = {}
    local fx, fz, list = sin(yaw), cos(yaw), {}
    local door, moved = G.viewDoor, nil                      -- Figuren hinter einem offenen Tor stehen dort, wo man sie hindurch sieht
    local function through(f)
      local x, y, z = door.map(f.x, f.y, f.z)
      if not x then return end
      moved = moved or {}
      moved[#moved + 1] = { f, f.x, f.y, f.z, f.yaw }
      f.x, f.y, f.z, f.yaw = x, y, z, f.yaw and f.yaw - door.dyaw
    end
    for _, f in ipairs(still) do
      if f.move then f.move(f, now) end
      if door then through(f) end
      f.d2 = on and (not f.when or f.when()) and near2(f, cx, cy, cz, fx, fz) or nil
      if f.d2 then list[#list + 1] = f elseif f.hid then r3d.hide_prop(f.prop, false); f.hid = false end
    end
    for _, f in ipairs(seen) do
      f.d2 = on and near2(f, cx, cy, cz, fx, fz) or nil
      if f.d2 then list[#list + 1] = f end
    end
    table.sort(list, function(a, b) return a.d2 < b.d2 end)
    local left, wild = BUDGET[G.viewAuto or 3] / (0.4 + 0.6 * views), now < (G.FUN.fansUntil or 0) or F.party
    for _, f in ipairs(list) do
      local art = f.art
      left = left - art.cost
      local good = left >= 0
      if good then
        local toCam = atan(cx - f.x, cz - f.z)
        if art.face == "track" then f.yaw = f.yaw or toTrack(f) + (art.turn or 0) end
        cur, curH, ok = f, f.h * (art.k or 1), true
        curYaw = f.yaw or toCam
        f.lean = f.lean or 0
        s0, c0 = sin(curYaw), cos(curYaw)
        local look = (toCam - curYaw + pi) % (2 * pi) - pi
        art.draw(part, now, f.ph, max(-1.1, min(1.1, look)), wild, f)
        good = ok
      end
      if f.prop then
        if good ~= f.hid then r3d.hide_prop(f.prop, good); f.hid = good end
      elseif good then shown[#shown + 1] = f end
    end
    for _, m in ipairs(moved or {}) do local f = m[1] f.x, f.y, f.z, f.yaw = m[2], m[3], m[4], m[5] end
  end

  --- Eine Figur frei hinstellen (Vorschau, tests): yaw = Blickrichtung
  function F.show(art, x, y, z, h, yaw, now, look)
    prepare(art)
    cur, curYaw, curH, s0, c0 = { art = art, x = x, y = y, z = z, h = h, lean = 0 }, yaw, h * (art.k or 1), sin(yaw), cos(yaw)
    art.draw(part, now, 0, look or 0, false, cur)
  end

  -- Bilder, die eine Strecke selbst malt: gemalt wird erst nach r3d.render(), das Modell steht deshalb dort, wo die
  -- Figur im Bild davor war. Gleiches Bild an fast gleicher Stelle = dieselbe Figur.
  if capable then
    local raw = r3d.sprite
    r3d.sprite = function(spr, x, y, z, h, lean, flip, ...)
      if not F.active() then return raw(spr, x, y, z, h, lean, flip, ...) end
      local art = figureOf(spr)
      if not art then return raw(spr, x, y, z, h, lean, flip, ...) end
      nextSeen[#nextSeen + 1] = { art = art, x = x, y = y, z = z, h = h, flip = flip, ph = art.still and 0 or (floor(x / 3) * 1.7 + floor(z / 3) * 2.3) % 6.28,
        lean = -(lean or 0) * pi / 180 * (art.sway or 0.6) }
      for _, f in ipairs(shown) do
        if f.art == art and (f.x - x) ^ 2 + (f.z - z) ^ 2 < 9 then return true end
      end
      return raw(spr, x, y, z, h, lean, flip, ...)
    end
  end
end
