-- Lola-Kart 3D · Zeichen an den Dingen auf der Strecke: gut, schlecht oder mit Haken
--
-- Form vor Farbe, damit es auch ohne Farbsehen klappt:
--   gut       runder Ring, tuerkis       Item-Boxen, Geschenke, Gold-Leckerlis, Werkzeug
--   schlecht  Zackenkranz, orange        Fallen und Hindernisse, aus der Naehe mit schwebendem Ausrufezeichen
--   Haken     halb Ring, halb Zacken     bringt etwas, kostet etwas (Eis und Pommes im Freibad: Die Wespen kommen)
-- Turbofelder sind auf allen Strecken tuerkis-weiss.
-- Ohne Zeichen bleiben Pfuetzen und Schlagloecher (Daniel, 01.01.2027), Wassernaepfe und alles, was fliegt.
-- Die Koederbox bekommt ihre Zacken erst aus naechster Naehe, sonst waere der Trick keiner.
--
-- Schalter "Zeichen gut und schlecht" in den Einstellungen (KV "signs", ab Werk an). Nur Anzeige: nichts davon aendert Treffer
-- oder geht ins Netz. Die Farbe der Turbofelder wechselt auf 3D-Strecken mit dem naechsten Rennstart.
--
--   SIGNS.draw(pl, now)        3D-Strecken, nach r3d.render, je Spielerbild
--   SIGNS.ground2D / badges2D  2D-Strecken: Fleck unter dem Ding, zum Schluss die schwebenden Zeichen
-- Kennt die App r3d.decal nicht (Tab5), bleiben dort die schwebenden Zeichen.
return function(G)
  local S = { on = true }
  G.SIGNS = S

  local sin, cos, pi, floor, sqrt = math.sin, math.cos, math.pi, math.floor, math.sqrt
  local min, max, abs = math.min, math.max, math.abs

  local SIGHT = 75                    -- so weit liegen Ringe und Zacken am Boden (Meter)
  local DETAIL = 34                   -- und bis hierhin mit Rand und Fuellung
  local BADGE, BADGES = 46, 3         -- schwebende Zeichen: Sichtweite, und hoechstens die naechsten drei
  local LURE = 15                     -- ab hier verraet sich die Koederbox
  local BEHIND = -3                   -- etwas hinter der Kamera darf es noch liegen
  local LIFT = 0.07                   -- ueber dem Belag
  local PIX = 64                      -- Kantenlaenge der Zeichenbilder

  local TURQ, ORANGE, INK, WHITE

  local function colors()
    if TURQ then return end
    TURQ, ORANGE, INK, WHITE = gfx.rgb(0, 212, 200), gfx.rgb(255, 122, 0), gfx.rgb(44, 24, 16), gfx.rgb(255, 255, 255)
  end

  local pics = {}
  local function pic(name)
    if pics[name] == nil then pics[name] = gfx.load_sprite("sprites/info/zeichen_" .. name .. ".png") or false end
    return pics[name]
  end

  -- ===== Schalter =====

  function S.load() S.on = game.load_kv("signs", 1) ~= 0 end
  function S.cycle()
    S.on = not S.on
    game.save_kv("signs", S.on and 1 or 0)
  end
  function S.label() return S.on and "An" or "Aus" end

  -- ===== Turbofelder =====

  --- Farbe der Turbofelder auf den 2D-Strecken; own = eigene Farbe der Strecke
  function S.padColor(own)
    if not S.on then return own end
    colors()
    return TURQ
  end

  -- Jede 3D-Strecke legt ihr Pfeilmuster selbst an. Hier bekommt es ueberall dieselben Farben, auch auf kuenftigen Strecken.
  if r3d and r3d.gen_tex then
    local genTex = r3d.gen_tex
    function r3d.gen_tex(slot, preset, a, b, ...)
      if S.on and preset == "turbo_chevron" then a, b = gfx.rgb(0, 190, 180), gfx.rgb(255, 255, 255) end
      return genTex(slot, preset, a, b, ...)
    end
  end

  -- ===== Ringe und Zacken am Boden =====

  -- Flacher Ring von Radius r0 bis r1 um (x, y, z), ab Winkel `from` ueber `share` des Kreises, aus n Stuecken
  local function ring(x, y, z, r0, r1, col, alpha, from, share, n)
    local step = 2 * pi * share / n
    local s, c = sin(from), cos(from)
    for i = 1, n do
      local t, d = sin(from + i * step), cos(from + i * step)
      r3d.decal(x + s * r0, y, z + c * r0, x + s * r1, y, z + c * r1, x + t * r1, y, z + d * r1, x + t * r0, y, z + d * r0, col, alpha)
      s, c = t, d
    end
  end

  -- n von `all` Zacken, je von Radius r bis zur Spitze r1; wide = Breite am Fuss (1 = Zacke an Zacke)
  local function spikes(x, y, z, r, r1, col, alpha, from, n, all, wide)
    local w = pi / all * wide
    for i = 0, n - 1 do
      local m = from + (i + .5) * 2 * pi / all
      local px, pz = x + sin(m) * r1, z + cos(m) * r1
      r3d.decal(x + sin(m - w) * r, y, z + cos(m - w) * r, px, y, pz, px, y, pz, x + sin(m + w) * r, y, z + cos(m + w) * r, col, alpha)
    end
  end

  local function goodPart(x, y, z, r, from, share, near)
    local n = floor((near and 20 or 12) * share)
    if near then
      ring(x, y, z, 0, r * .80, TURQ, 70, from, share, n)
      ring(x, y, z, r * .80, r * 1.16, WHITE, 230, from, share, n)
    end
    ring(x, y + .01, z, r * .88, r * (near and 1.08 or 1.16), TURQ, 255, from, share, n)
  end

  local function badPart(x, y, z, r, from, share, near)
    local n, all = share == 1 and 9 or 4, share == 1 and 9 or 8
    if near then
      ring(x, y, z, 0, r * .80, INK, 120, from, share, n * 2)
      ring(x, y, z, r * .80, r * 1.02, INK, 235, from, share, n * 2)
      spikes(x, y, z, r * .97, r * 1.46, INK, 235, from, n, all, 1)
    end
    ring(x, y + .01, z, r * .80, r * .96, ORANGE, 255, from, share, near and n * 2 or n)
    spikes(x, y + .01, z, r * .93, r * 1.40, ORANGE, 255, from, n, all, .8)
  end

  -- ===== 3D-Strecken =====

  local camX, camZ, fx, fz, nowT, decals
  local wait, waiting = {}, 0         -- schwebende Zeichen dieses Bilds
  local spot = {}                     -- Anfrage an K3GROUND.at
  local known, knownN = {}, 0         -- Streckenlage -> { Zeit, Querlage, Abkuerzung, Tor, Hoehe }

  --- Ein Ding an Streckenlage z und Querlage lane anmelden. r = Radius am Boden, h = Hoehe des schwebenden Zeichens
  local function put(kind, z, lane, r, h, route, reach)
    local x, _, wz = G.evalTrack3D(z, lane, route)
    if not x then return end
    local dx, dz = x - camX, wz - camZ
    local d = sqrt(dx * dx + dz * dz)
    if d > (reach or SIGHT) or dx * fx + dz * fz < BEHIND then return end
    local key = z * 16 + lane
    local m = known[key]                  -- die meisten Dinge stehen still: Boden nur alle halbe Sekunde neu suchen
    if not m or nowT - m[1] > .5 or nowT < m[1] or m[2] ~= lane or m[3] ~= route or m[4] ~= G.viewDoor then
      if not m then
        knownN = knownN + 1
        if knownN > 600 then known, knownN = {}, 1 end
        m = {}
        known[key] = m
      end
      spot.route = route
      m[1], m[2], m[3], m[4], m[5] = nowT, lane, route, G.viewDoor, G.K3GROUND.at(spot, z, lane)
    end
    local y = m[5]
    local pools = G.trackIdx == 15 and G.S15 and G.S15.natur
    if pools then y = max(y, pools.waterOver(x, wz) or y) end         -- im Becken schwimmt das Zeichen oben
    if decals then
      local near = d < DETAIL
      if kind == "good" then goodPart(x, y + LIFT, wz, r, 0, 1, near)
      elseif kind == "bad" then badPart(x, y + LIFT, wz, r, 0, 1, near)
      else                                                            -- links Ring, rechts Zacken, vom Fahrer aus gesehen
        local yaw = G.cam3dYaw
        goodPart(x, y + LIFT, wz, r, yaw - pi, .5, near)
        badPart(x, y + LIFT, wz, r, yaw, .5, near)
      end
    end
    if kind ~= "good" and d < BADGE then
      waiting = waiting + 1
      local w = wait[waiting] or {}
      wait[waiting] = w
      w.kind, w.x, w.y, w.z, w.d = kind, x, y + h, wz, d
    end
  end

  local function boxRow(list, segs, route)
    for _, i in ipairs(list) do
      local s = segs[i]
      if s and not (segs.hide and segs.hide(i)) then
        for _, slot in ipairs(s.boxSlots or G.ALL_BOX_SLOTS) do
          if (G.boxRespawn[i * 10 + slot] or 0) <= nowT then put("good", (i - .5) * G.SEG_LEN, G.LANES[slot], 1.25, 0, route) end
        end
      end
    end
  end

  local function goodThings()
    boxRow(G.boxSegs, G.segs)
    for _, rt in ipairs(G.ROUTES.list) do if rt.boxes and rt.open then boxRow(rt.boxes, rt.segs, rt) end end
    local treats = G.GOLD_TREATS and G.PROG and G.GOLD_TREATS[G.trackIdx]
    for slot, t in ipairs(treats or {}) do
      if not G.PROG.isTreatCollected(G.trackIdx, slot) then put("good", (t.segFrac or .25) * G.TRACK_LEN, t.x or 0, 1.1, 0) end
    end
    for _, b in ipairs(G.WEAR.on and G.WEAR.boxes or {}) do if b.back <= nowT then put("good", b.z, b.x, 1.25, 0) end end
  end

  local function badThings()
    for _, t in ipairs(G.traps) do put("bad", t.z, t.x, 1.35, 2.2, t.route, t.kind == "fake_box" and LURE) end
    for _, v in ipairs(G.vacuums) do if not v.away then put("bad", v.z, sin(G.EVENTS.now(nowT) * 1.45 + v.phase) * .72, 1.5, 2.2) end end
    for _, ob in ipairs(G.dynObs) do
      if ob.kind ~= "bowl" and not ob.away then                                       -- der Wassernapf gehoert zu den Pfuetzen
        local lane, state = G.evalDynObsX(ob, nowT)
        if not ob.pose or state ~= "gone" then
          if ob.at and ob.spot then lane = ob.turn < .5 and ob.spot or ob.at end      -- Volleyball: wo er aufkommt
          local seg = G.segs[ob.seg]
          local half = ob.half or ((ob.kind == "garageCar" or ob.kind == "smCart") and .42 or .34)
          if abs(lane) < 1.1 then put(ob.prize and "good" or "bad", ob.z, lane, min(2.3, half * (seg and seg.hw or 6) * .72), (ob.h or 2) + .7) end
        end
      end
    end
  end

  -- Was nur eine Strecke kennt
  local OWN = {
    [11] = function()                                                 -- Pfoten, die vom Rand hereinschnappen
      for _, sn in ipairs(G.Z11 and G.Z11.snappers or {}) do
        if sn.phase == "warn" or sn.phase == "snap" then put("bad", sn.z, sn.xSnap, 1.9, 3.4) end
      end
    end,
    [14] = function()                                                 -- Trittplatten der Pfeile, Graeten am Pendelsteg
      local T = G.S14
      if not T then return end
      for _, p in ipairs(T.plates or {}) do for _, lane in ipairs(p.lanes) do put("bad", (p.seg - .5) * G.SEG_LEN, lane, 1.35, 1.8) end end
      for _, w in ipairs(T.steg and T.swings or {}) do put("bad", w.z, T.leben.lateral(w), 1.3, 3, T.steg) end
    end,
    [15] = function()                                                 -- Eis und Pommes: Turbo, aber die Wespen kommen
      for _, q in ipairs(G.S15 and G.S15.leben.snacks() or {}) do
        local since = (G.raceTime or 0) - q.got
        if since > 3 or since < 0 then put("mixed", (q.seg - .5) * G.SEG_LEN, q.lane, 1.5, 4.2) end
      end
    end,
    [16] = function()                                                 -- Sushi-Band: Lachs gibt Turbo, Wasabi bremst
      if not (G.S16 and G.S16.sushi) then return end
      local seg, plate, n = G.S16.leben.sushi()
      for k = 0, seg and n - 1 or -1 do
        local x, kind = plate(k, G.raceTime or 0)
        if math.abs(x) < 1.05 then put(kind == "wasabi" and "bad" or "good", (seg - .5) * G.SEG_LEN, x, 1.2, kind == "wasabi" and 2.6 or 0) end
      end
    end,
  }

  local function byDistance(a, b) return a.d < b.d end
  local PICTURE = { bad = "schlecht", mixed = "beides" }

  local function drawBadge(kind, sx, foot, size)
    local p = pic(PICTURE[kind])
    if not p then return end
    -- sprite_smooth rechnet mit dem ganzen Bild, in den Fenstern des geteilten Bilds laege das Zeichen daneben
    if G.inSplit or G.inSplitFrame then gfx.sprite_3d(p, sx, foot, size / PIX, 0, G.H, false)
    else gfx.sprite_smooth(p, sx - size / 2, foot - size, false, size / PIX) end
  end

  --- Alle Zeichen des laufenden Bilds. Kamera und Zuschauer hat render/renderer3d.lua schon gesetzt.
  function S.draw(pl, now)
    if not S.on or not G.boxSegs or G.state ~= "race" and G.state ~= "countdown" then return end
    colors()
    camX, camZ, fx, fz = G.cam3dX, G.cam3dZ, sin(G.cam3dYaw), cos(G.cam3dYaw)
    nowT, waiting, decals = now, 0, r3d.decal ~= nil
    if decals then goodThings() end
    badThings()
    if OWN[G.trackIdx] then OWN[G.trackIdx]() end
    for i = waiting + 1, #wait do wait[i] = nil end
    table.sort(wait, byDistance)
    for i = min(#wait, BADGES), 1, -1 do                              -- das naechste zuletzt, es liegt vorn
      local w = wait[i]
      local ok, sx, sy, sc = r3d.project(w.x, w.y, w.z, true)
      if ok then drawBadge(w.kind, sx, sy, min(30, max(15, sc * 1.5))) end
    end
  end

  -- ===== 2D-Strecken =====

  local flat, flats = {}, 0           -- schwebende Zeichen des laufenden Bilds, von hinten nach vorn

  S.LURE_SEGS = 9                     -- Koederbox: Zacken ab so vielen Segmenten
  function S.begin2D() flats = 0 end

  --- Fleck unter einem Ding auf Segmentkante p (Felder wie in render/renderer2d.lua), Querlage lane
  function S.ground2D(kind, p, lane, size, h)
    if not S.on then return end
    colors()
    local s = p.scale
    local x, w, half = p.sx + lane * p.rw, (size or 46) * s, max(11, (size or 46) * .26) * s
    if w < 3 or p.sy - half > p.clipY then return end
    local rows = max(3, min(7, floor(half)))
    local step = 2 * half / rows
    for lay = 1, 2 do                                                 -- erst der Rand, dann die Flaeche
      local col = kind == "good" and (lay == 1 and WHITE or TURQ) or (lay == 1 and INK or ORANGE)
      local k = lay == 1 and 1 or .84
      for i = 0, rows - 1 do
        local u = (i + .5) / rows * 2 - 1
        local y = p.sy + u * half * k
        local wide = w * k * sqrt(1 - u * u * .92)
        if kind ~= "good" then wide = wide * (i % 2 == 0 and 1.34 or .92) end      -- jede zweite Zeile steht als Zacke vor
        if y < p.clipY then gfx.rect(floor(x - wide), floor(y - step * k / 2), max(1, floor(wide * 2)), max(1, floor(step * k + .9)), col) end
      end
    end
    if kind ~= "good" and s > .10 then
      flats = flats + 1
      local f = flat[flats] or {}
      flat[flats] = f
      f.kind, f.x, f.y, f.size = kind, x, p.sy - (h or 62) * s, min(30, max(15, 60 * s))
    end
  end

  --- Die schwebenden Zeichen zuletzt, damit kein Ding sie verdeckt; nur die naechsten drei
  function S.badges2D()
    for i = max(1, flats - BADGES + 1), flats do drawBadge(flat[i].kind, flat[i].x, flat[i].y, flat[i].size) end
    flats = 0
  end
end
