-- Lola-Kart 3D · Leben im Kart: weiche Drehung, drehende Raeder, federnde Fahrer, Jubel, Schreck, Blinzeln
--
-- Ein Kart besteht aus Karosserie, Fahrer und Karosserie-Vorderkante in sieben Blickwinkeln, dazu zwei Zwischenansichten
-- (mid1, mid2) fuer den Bereich, in dem man beim Lenken staendig faehrt. Hier entsteht daraus Bewegung, ohne dass es fuer
-- jede Pose eigene Bilder braucht. Zusatzbilder: tools/build_kart_anim.py, Zwischenansichten: tools/build_kart_mids.py.
--   ANIM.update(dt)              einmal je Rechenschritt: Federn und Raddrehung aller Karts
--   ANIM.angle(r, now, rel)      Blickwinkel: Ansicht, gespiegelt, Neigung des Fahrers, Breite
--   ANIM.isEarly(kartplatz)     Kart, dessen beide Zwischenansichten vor soft liegen
--   ANIM.yaw(r, rel)             so weit steht das Kart quer zum Blick (Bogenmass, rechts positiv), dazu Lenkung und Drift
--   ANIM.heading(r, view, road, now)  Richtung der Nase in der Welt: 3D-Karts und Scheinwerfer
--   ANIM.turntable(t)            Breite fuer eine Figur auf dem Drehteller (Kart-Auswahl)
--   ANIM.driver(r, now)          Fahrer: Hoehe, Breite (Faktoren) und zusaetzliche Neigung
--   ANIM.wheels(r, ansicht)      zweites Radbild, wenn es gerade dran ist
--   ANIM.extra(r, ansicht, now)  Bild ueber dem Fahrer (Pfoten oder geschlossene Augen) und seine Neigung
--   ANIM.prepare(racers) / ANIM.free()   Bilder laden (vor dem Rennen) und freigeben
--   ANIM.closed(now, seed)       blinzelt diese Figur gerade?
--   ANIM.seated(t, cx, by, scale, now, seed)   Figur im Kart von vorn (Menue, Lobby); t aus GARAGE.look
return function(G)
  local ANIM = {}
  G.ANIM = ANIM
  local abs, sin, exp, pi, floor, min, max = math.abs, math.sin, math.exp, math.pi, math.floor, math.min, math.max
  local clamp = G.clamp

  -- ===== Blickwinkel =====

  -- Ansichten nach Winkel zum Betrachter (0 = genau von hinten, pi = von vorn): { bis Winkel, Ansicht }
  local FAR = { { 0.84, "turn" }, { 1.26, "drift" }, { 1.92, "side" }, { 2.68, "front_turn" }, { 9.0, "front" } }
  local function views(near)
    for _, v in ipairs(FAR) do near[#near + 1] = v end
    return near
  end
  -- Bei den EARLY-Karts sieht soft schon fast aus wie turn, dort liegen beide Zwischenansichten vor soft (gleiche Liste in
  -- tools/build_kart_mids.py). PLAIN gilt fuer Karts ohne geladene Zwischenansichten (Computergegner auf dem Tab5).
  local EARLY = { gokart = true, cart = true, sauger = true, rocket = true }
  local PLAIN = views { { 0.16, "rear" }, { 0.48, "soft" } }
  local FINE  = views { { 0.08, "rear" }, { 0.20, "mid1" }, { 0.34, "soft" }, { 0.50, "mid2" } }
  local FINE_EARLY = views { { 0.08, "rear" }, { 0.20, "mid1" }, { 0.34, "mid2" }, { 0.50, "soft" } }
  -- Woraus die Zwischenansichten gebogen sind: { Quelle, Richtung, Anteil }, hier fuer die Auspuffmuendungen
  local MID = { mid1 = { "soft", "rear", 0.42 }, mid2 = { "turn", "soft", 0.45 } }
  local MID_EARLY = { mid1 = { "rear", "soft", 0.33 }, mid2 = { "soft", "rear", 0.33 } }
  local RING = { "rear", "soft", "turn", "drift", "side", "front_turn", "front", "front_turn", "side", "drift", "turn", "soft" }
  local DRIFT_YAW = 1.05       -- so weit steht das Kart im Drift quer
  local NARROW = 0.09          -- um diesen Anteil wird es schmaler, kurz bevor die Ansicht wechselt
  local NARROW_FINE = 0.02     -- zwischen eng benachbarten Ansichten; mehr saehe beim Lenken wie Pumpen aus
  local TURN_RATE = 2.8        -- so schnell dreht sich das Bild beim Lenken hoechstens (je Sekunde), sonst faellt es bei Touch
                               -- in einem einzigen Bild von geradeaus in die Kurve
  local HOLD = 0.025           -- so weit muss der Winkel ueber die Grenze, bevor die Ansicht wechselt (sonst flackert sie)

  -- Wie ein Drehteller: zum Rand einer Ansicht hin schmaler, danach wieder breiter. So springt der Wechsel nicht.
  local function width(edge, narrow) return 1 - (narrow or NARROW) * (1 - clamp(edge, 0, 1)) ^ 2 end

  function ANIM.isEarly(slot) return slot ~= nil and slot.kartIdx ~= nil and EARLY[G.KARTS[slot.kartIdx].id] == true end

  -- Auspuff in den Zwischenansichten: zwischen den Punkten der beiden Nachbarn
  for _, kart in ipairs(G.KARTS) do
    local ex = kart.exhaust
    for view, way in pairs(EARLY[kart.id] and MID_EARLY or MID) do
      local from, to, pts = ex[way[1]], ex[way[2]], {}
      for i, p in ipairs(from) do pts[i] = p + ((to[i] or p) - p) * way[3] end
      ex[view] = pts
    end
  end

  --- Breite auf einem Drehteller, der je ganzer Zahl von t eine Ansicht weiterspringt.
  function ANIM.turntable(t) return width(1 - abs(2 * (t % 1) - 1)) end

  function ANIM.yaw(r, rel)
    local steer = clamp(r.anTurn or r.steerVis or 0, -1, 1)
    -- Beim eigenen Kart (rel = nil) zeigt die Lenkung die Drehung, bei fremden vor allem die Fahrtrichtung
    local ang = steer * ((rel and (not r.isPlayer or G.state == "intro")) and 0.28 or 1)
    local d = r.anDrift or 0
    return ang + ((d < 0 and -DRIFT_YAW or DRIFT_YAW) - ang) * abs(d) + (rel or 0), steer, d
  end

  --- Richtung der Nase in der Welt. view = Blickrichtung von der Kamera zum Kart, road = Richtung der Strecke.
  --- road = nil beim eigenen Kart: Dort folgt die Kamera schon der Fahrtrichtung. Dazu die Lenkung -1..1.
  function ANIM.heading(r, view, road, now)
    local steer, drift = clamp(r.anTurn or r.steerVis or 0, -1, 1), r.anDrift or 0
    local turn = steer * (road and 0.18 or 0.50) * (1 - abs(drift)) + drift * 0.62
    if r.spinTimer > 0 then turn = turn + now * 12.6 end
    return (road or view) + turn, steer * (1 - abs(drift)) + drift
  end

  function ANIM.angle(r, now, rel)
    if r.spinTimer > 0 then
      local t = now * 24
      local i = floor(t) % 12 + 1
      return RING[i], i > 7, 0, ANIM.turntable(t)
    end
    local ang, steer, d = ANIM.yaw(r, rel)
    while ang > pi do ang = ang - 2 * pi end
    while ang < -pi do ang = ang + 2 * pi end
    local slot = G.racerKartSpr[r.kartSlot or 1]
    local list = not (slot and slot.mid1) and PLAIN or ANIM.isEarly(slot) and FINE_EARLY or FINE
    local a, i = abs(ang), 1
    while a >= list[i][1] do i = i + 1 end
    -- Knapp ueber der Grenze zur bisherigen Ansicht: dabei bleiben
    local was = r.anView
    if was == i - 1 and a < list[was][1] + HOLD or was == i + 1 and a > list[i][1] - HOLD then i = was end
    r.anView = i

    local view, lo, hi = list[i][2], i > 1 and list[i - 1][1] or nil, i < #list and list[i][1] or nil
    local half = (hi and lo) and (hi - lo) / 2 or (hi and min(0.16, hi) or 0.16)
    local toLo, toHi = lo and (a - lo) / half or 9, hi and (hi - a) / half or 9
    local border = toLo < toHi and lo or hi
    local fine = list ~= PLAIN and border <= 0.50
    local lean = steer * ((rel and 1.4 or 1.8)) * (1 - abs(d)) + d * 2.2
    return view, ang < 0 and view ~= "rear" and view ~= "front", a < 1.26 and lean or 0,
           width(min(toLo, toHi), fine and NARROW_FINE or NARROW)
  end

  -- ===== Federn =====

  -- Eine Feder je Groesse: zieht zum Ziel, schwingt etwas ueber
  local function spring(r, pos, vel, goal, stiff, damp, dt)
    local x, v = r[pos] or 0, r[vel] or 0
    v = v + ((goal - x) * stiff - v * damp) * dt
    r[pos], r[vel] = x + v * dt, v
  end

  local MOOD = { cheer = 1, star = 1, alert = -1, dizzy = -1 }

  function ANIM.update(dt)
    dt = clamp(dt, 0.001, 0.05)
    local now, top = game.time(), G.SPEED_TIERS[G.speedTier].maxSpd
    local k = 1 - exp(-13 * dt)
    for _, r in ipairs(G.racers) do
      local dir = 0
      if r.isPlayer then dir = G.drifting and G.driftDir or 0 elseif r.aiDrifting then dir = r.aiDriftDir or 0 elseif r.netDrift then dir = r.netDir or 0 end
      r.anDrift = (r.anDrift or 0) + (dir - (r.anDrift or 0)) * k

      -- Drehung des Bildes folgt der Lenkung, nur fuer das Auge
      local want, turn0 = clamp(r.steerVis or 0, -1, 1), r.anTurn or 0
      r.anTurn = turn0 + clamp(want - turn0, -TURN_RATE * dt, TURN_RATE * dt)

      -- Kopf haengt beim Einlenken nach und nickt beim Bremsen und Beschleunigen
      local turn = ((r.steerVis or 0) - (r.anSteer or 0)) / dt
      local push = (r.speed - (r.anSpeed or r.speed)) / dt / top
      r.anSteer, r.anSpeed = r.steerVis or 0, r.speed
      spring(r, "anSway", "anSwayV", clamp(-turn * 0.9, -5, 5), 150, 13, dt)
      spring(r, "anNod", "anNodV", clamp(push * 0.10, -0.10, 0.07), 190, 13, dt)

      -- Laune aus den Reaktionen, die es im Spiel schon gibt (G.spawnEmote)
      local mood = (r.emoteUntil or 0) > now and MOOD[r.emoteKind] or 0
      if r.isPlayer and G.homingWarnActive and mood <= 0 then mood = -1 end
      if r.finished and r.rank <= 3 then mood = 1 end
      r.anMood = (r.anMood or 0) + (mood - (r.anMood or 0)) * (1 - exp(-11 * dt))

      if r.speed > 20 then r.anWheel = (r.anWheel or 0) + (3 + 22 * min(1.2, r.speed / top)) * dt end
    end
  end

  function ANIM.driver(r, now)
    local m, h, lean = r.anMood or 0, 1 + (r.anNod or 0), r.anSway or 0
    if m > 0.05 then
      h = h + m * 0.09 * abs(sin(now * 11 + r.drv))             -- huepft im Sitz
      lean = lean + m * 2.0 * sin(now * 11 + r.drv)
    elseif m < -0.05 then
      h = h + m * 0.13                                           -- duckt sich und zittert
      lean = lean - m * 1.6 * sin(now * 55)
    end
    return h, 1 / h ^ 1.6, lean
  end

  -- ===== Zusatzbilder =====

  local SPIN = { rear = "", soft = "_soft", turn = "_turn", drift = "_drift", side = "_side", mid1 = "_mid1", mid2 = "_mid2" }
  local SPIN_VIEWS = { "rear", "soft", "turn", "drift", "side", "mid1", "mid2" }
  local NO_WHEELS = { sled = true }         -- die Kufen des Schlittens; seine Fahrzeugmods haben ein zweites Bild
  local spin, paws, blink = {}, {}, {}      -- spin[kart * 10 + Raeder][ansicht], paws[fahrer], blink[fahrer]

  local function drop(t)
    for k, s in pairs(t) do
      if type(s) == "table" then drop(s) elseif s then gfx.free_sprite(s) end
      t[k] = nil
    end
  end

  function ANIM.free() drop(spin) drop(paws) drop(blink) ANIM.ready = false end

  local function driverFile(d, skin, kind)
    return "sprites/drv_" .. G.DRIVERS[d].id .. G.skinSuffix(skin) .. "_" .. kind .. ".png"
  end

  -- Ente und Baby lachen ohnehin mit geschlossenen Augen
  local function blinks(d) return G.DRIVERS[d].id ~= "duck" and G.DRIVERS[d].id ~= "baby" end

  function ANIM.blinkSprite(d, skin, big)
    local file = driverFile(d, skin, "blink")
    return blinks(d) and gfx.load_sprite(big and file:gsub("^sprites/", "sprites/big/") or file) or nil
  end

  -- Raeder eines Startplatzes: Kart und Radsatz (Fahrzeugmods, 1 = Serie), so wie sie dort im Bild sind
  local function wheelsOf(slot)
    local set = (slot.look or 0) > 0 and G.MODS.decode(slot.look).wheels or 1
    return slot.kartIdx * 10 + set, set
  end

  --- Nach K3D.prepareRace: Was als Modell faehrt, dreht seine Raeder und jubelt selbst und braucht diese Bilder nicht.
  function ANIM.prepare(racers)
    ANIM.free()
    ANIM.ready = true
    local function painted(r) return not (G.use3d and G.K3D.fits(r)) end
    -- Die Boegen der Fahrzeugmods zuerst: Jeder braucht kurz 385 KB am Stueck, am Tab5 ist dafuer danach kein Platz mehr
    for _, r in ipairs(racers) do
      local slot = G.racerKartSpr[r.kartSlot or 1]
      if slot and slot.kartIdx and painted(r) then
        local k, set = wheelsOf(slot)
        slot.spinKey = k
        if set > 1 and not spin[k] then spin[k] = G.KMODS.wheelSpin(slot.kartIdx, set, SPIN_VIEWS) end
      end
    end
    for _, r in ipairs(racers) do
      local slot = G.racerKartSpr[r.kartSlot or 1]
      local model = not painted(r)
      if slot and slot.kartIdx and not model then
        local k = slot.spinKey
        if spin[k] then                                          -- gleiches Kart mit gleichen Raedern, schon da
        elseif not NO_WHEELS[G.KARTS[slot.kartIdx].id] then
          spin[k] = {}
          for view, suf in pairs(SPIN) do spin[k][view] = gfx.load_sprite("sprites/body_" .. G.KARTS[slot.kartIdx].id .. suf .. "_spin.png") end
        end
      end
      if not paws[r.drv] and not model then
        paws[r.drv] = gfx.load_sprite(driverFile(r.drv, G.drvSkinLoaded[r.drv], "paws"))
        blink[r.drv] = ANIM.blinkSprite(r.drv, G.drvSkinLoaded[r.drv])
      end
    end
  end

  function ANIM.wheels(r, view)
    if (r.anWheel or 0) % 2 < 1 then return nil end
    local slot = G.racerKartSpr[r.kartSlot or 1]
    local set = slot and spin[slot.spinKey]
    return set and set[view]
  end

  --- Blinzelt Figur seed gerade?
  local function closed(now, seed) return (now + seed * 1.37) % 3.3 < 0.13 end
  ANIM.closed = closed

  function ANIM.extra(r, view, now)
    if view == "rear" or view == "soft" or view == "mid1" or (view == "mid2" and ANIM.isEarly(G.racerKartSpr[r.kartSlot or 1])) then
      if (r.anMood or 0) > 0.45 then return paws[r.drv], sin(now * 15 + r.drv) * 5 end
    elseif view == "front" and closed(now, r.drv) then
      return blink[r.drv], 0
    end
  end

  -- ===== Menue und Lobby =====

  function ANIM.seated(t, cx, by, scale, now, seed)
    if not t.drv then return end                    -- laedt noch
    local x, y = cx - 56 * scale, by - 96 * scale
    local k = t.big and scale / 4 or scale         -- die grossen Bilder haben vier Punkte, wo die kleinen einen haben
    if t.body then gfx.sprite_smooth(t.body, x, y, false, k) end
    local breath = floor((sin(now * 2.6 + seed) * 0.5 + 0.5) * scale * 2 + 0.5) / 2
    gfx.sprite_smooth(t.drv, x, y - breath, false, k)
    if t.blink and closed(now, seed) then gfx.sprite_smooth(t.blink, x, y - breath, false, k) end
    if t.lip then gfx.sprite_smooth(t.lip, x, y, false, k) end
  end
end
