-- Lola-Kart 3D · Pfotenparty: Regel "Katzenpolizei"
--
-- An der Strecke stehen Blitzer, davor je ein Schild mit dem erlaubten Tempo. Wer langsam genug vorbeifaehrt, bekommt
-- einen kleinen Turbo. Wer zu schnell ist, wird fotografiert und kurz von der Polizeikatze ausgebremst.
-- Jedes Geraet entscheidet ueber seine eigenen Karts und meldet das Ergebnis den anderen (Paket B).
return function(G)
  local PARTY = G.PARTY
  local POLICE = { traps = {}, state = {}, photos = {} }
  PARTY.POLICE = POLICE

  local PER_LAP = 2                                      -- Blitzer je Runde
  local FACTORS = { 0.55, 0.7, 0.82 }                    -- erlaubtes Tempo im Verhaeltnis zum Spitzentempo
  local SIGNS = { 60, 70, 80, 90, 110, 130, 150, 180 }   -- diese Schilder gibt es als Bild
  local SIGN_AHEAD, WARN_AHEAD, BOT_AHEAD = 1.8, 3.8, 1.2 -- so viele Sekunden Fahrt vor dem Blitzer: Schild, Ansage, Bremspunkt
  local COP_TIME, COP_SPEED, COP_BRAKE = 2.6, 0.5, 3200  -- so lange, so langsam (Anteil), Bremskraft
  local NICE_TURBO = 1.0
  local PHOTO_TIME, FLASH_TIME = 2.6, 0.35
  local GATE_SPACE = 50                                  -- Segmente Abstand zu einem Minispiel-Tor

  local function tier() return G.SPEED_TIERS[G.speedTier] end
  local function kmh(speed) return math.floor(speed * tier().kmhScale + 0.5) end

  local function nearestSign(v)
    local best = SIGNS[1]
    for _, s in ipairs(SIGNS) do if math.abs(s - v) < math.abs(best - v) then best = s end end
    return best
  end

  -- ===== Aufstellen =====

  local function farFromGates(seg)
    for _, g in ipairs(PARTY.GATE.list) do
      local d = math.abs(g.z / G.SEG_LEN - seg)
      if math.min(d, G.NUM_SEGS - d) < GATE_SPACE then return false end
    end
    return true
  end

  local function setUp()
    local rng = PARTY.rng(PARTY.S.gateSeed + 7)           -- auf allen Geraeten dieselben Stellen
    POLICE.traps, POLICE.state, POLICE.photos = {}, {}, {}
    for n = 1, PER_LAP do
      local want = math.floor((n - 0.5 + (rng() - 0.5) * 0.4) / PER_LAP * G.NUM_SEGS) + 1
      local seg = G.OBST.findSpot(want, farFromGates)
      if seg then
        local limit = nearestSign(tier().maxSpd * tier().kmhScale * FACTORS[rng(1, #FACTORS)])
        POLICE.traps[#POLICE.traps + 1] = { z = seg * G.SEG_LEN, limit = limit, side = rng(0, 1) == 0 and -1.3 or 1.3, flashAt = -9 }
      end
    end
    for s, r in ipairs(G.racers) do POLICE.state[s] = { z = r.z, cop = 0, flash = 0, photo = nil, photoT = 0 } end
    G.sprBlitz = G.sprBlitz or gfx.load_sprite("sprites/prop_party_blitz.png")
    G.sprBlitzOn = G.sprBlitzOn or gfx.load_sprite("sprites/prop_party_blitz_on.png")
    G.sprCop = G.sprCop or gfx.load_sprite("sprites/prop_party_police_1.png")
    G.sprCop2 = G.sprCop2 or gfx.load_sprite("sprites/prop_party_police_2.png")
    G.sprTempo = G.sprTempo or {}
    for _, t in ipairs(POLICE.traps) do
      G.sprTempo[t.limit] = G.sprTempo[t.limit] or gfx.load_sprite("sprites/prop_party_tempo_" .. t.limit .. ".png")
    end
  end

  function POLICE.free()
    for _, key in ipairs({ "sprBlitz", "sprBlitzOn", "sprCop", "sprCop2" }) do
      if G[key] then gfx.free_sprite(G[key]); G[key] = nil end
    end
    for limit, s in pairs(G.sprTempo or {}) do gfx.free_sprite(s); G.sprTempo[limit] = nil end
    POLICE.traps, POLICE.state = {}, {}
  end

  -- ===== Vorbeifahren =====

  --- Ergebnis eintragen, auf jedem Geraet: v = gefahrenes Tempo. Stern: Foto ja, Polizei nein.
  function POLICE.result(slot, n, v, caught, cop)
    local t, st, r = POLICE.traps[n], POLICE.state[slot], G.racers[slot]
    if not (t and st and r) then return end
    if not caught then
      PARTY.count(slot, "nice", 1)
      if r.isPlayer then sfx.play("cheer"); G.showBubble("VORBILDLICH! TURBO!", 1.4, G.C.gold) end
      return
    end
    PARTY.count(slot, "flashed", 1)
    PARTY.best(slot, "fastest", v)
    t.flashAt = game.time()
    local photo = { slot = slot, v = v, limit = t.limit }
    st.flash, st.photo, st.photoT, st.cop = FLASH_TIME, photo, PHOTO_TIME, cop and COP_TIME or 0
    table.insert(POLICE.photos, photo)
    G.PHYS.playAt("shift_pop", r)
    if r.isPlayer and cop then sfx.play("homing_warn") end
  end

  local function pass(slot, r, n)
    local t = POLICE.traps[n]
    local v = kmh(r.speed)
    local caught = v > t.limit + 3                       -- drei Stundenkilometer Toleranz, wie bei echten Blitzern
    local cop = caught and r.starTimer <= 0
    if not caught then r.boostTimer = math.max(r.boostTimer, NICE_TURBO) end
    POLICE.result(slot, n, v, caught, cop)
    if PARTY.send then PARTY.send("B", string.format("%d|%d|%d|%d|%d", slot, n, v, caught and 1 or 0, cop and 1 or 0)) end
  end

  --- Abstand von r bis zum Blitzer t, immer nach vorn, in Sekunden bei Spitzentempo
  local function ahead(r, t) return ((t.z - r.z) % G.TRACK_LEN) / tier().maxSpd end

  --- Computergegner bremsen meistens, aber nicht immer; je Vorbeifahrt neu entschieden.
  local function botBrakes(st, r, dt)
    for n, t in ipairs(POLICE.traps) do
      if ahead(r, t) < BOT_AHEAD then
        if st.think ~= n then st.think, st.obey = n, math.random() < 0.65 end
        if st.obey then r.speed = math.max(math.min(r.speed, t.limit * 0.97 / tier().kmhScale), r.speed - COP_BRAKE * dt) end
        return
      end
    end
    st.think = nil
  end

  local function update(dt)
    for slot, r in ipairs(G.racers) do
      local st = POLICE.state[slot]
      if st then
        st.flash, st.photoT, st.cop = math.max(0, st.flash - dt), math.max(0, st.photoT - dt), math.max(0, st.cop - dt)
        if G.PHYS.ownsRacer(r) and not r.finished and not PARTY.GATE.isBusy(slot) and not G.PHYS.isAloft(r) then
          if not r.isPlayer then botBrakes(st, r, dt) end
          for n, t in ipairs(POLICE.traps) do
            local way = (r.z - st.z) % G.TRACK_LEN
            if way < G.TRACK_LEN * 0.1 and (t.z - st.z) % G.TRACK_LEN < way and G.raceTime > 2 then pass(slot, r, n) end
          end
          if st.cop > 0 then
            r.boostTimer = 0
            r.speed = math.min(r.speed, math.max(tier().maxSpd * COP_SPEED, r.speed - COP_BRAKE * dt))
          end
        end
        st.z = r.z
      end
    end
  end

  -- ===== Zeichnen =====

  local function world(py)
    local now = game.time()
    for _, t in ipairs(POLICE.traps) do
      local on = now - t.flashAt < FLASH_TIME
      PARTY.sprite3D(on and G.sprBlitzOn or G.sprBlitz, t.z, t.side, nil, 0, on and 5.4 or 5, py)
      for _, x in ipairs({ -1.3, 1.3 }) do PARTY.sprite3D(G.sprTempo[t.limit], (t.z - SIGN_AHEAD * tier().maxSpd) % G.TRACK_LEN, x, nil, 0, 4.6, py) end
    end
    for slot, r in ipairs(G.racers) do
      local st = POLICE.state[slot]
      if st and st.cop > 0 then
        local lamp = math.floor(now * 8) % 2 == 0
        local pop = math.min(1, (COP_TIME - st.cop) * 5, st.cop * 4)
        PARTY.sprite3D(lamp and G.sprCop or G.sprCop2, r.z, r.x, r.route, 2.5 + math.abs(math.sin(now * 7)) * 0.2, 3.6 * pop, py, math.sin(now * 5) * 5, 64)
      end
    end
  end

  --- Blitzerfoto: Sofortbild mit Kopf, Tempo und erlaubtem Tempo. h ergibt sich aus der Breite.
  function POLICE.drawPhoto(p, x, y, w)
    local KIT, r, f = G.KIT, G.racers[p.slot], PARTY.S.field[p.slot]
    local drv = f and f.drv or r and r.drv
    if not drv then return end
    local k = w / 100
    KIT.panel(x + 3 * k, y + 4 * k, w, 122 * k, 5 * k, KIT.INK, 110)
    KIT.panel(x, y, w, 122 * k, 5 * k, KIT.WHITE)
    KIT.panel(x + 6 * k, y + 6 * k, w - 12 * k, 78 * k, 3 * k, gfx.rgb(96, 104, 122))
    for i = 0, 5 do KIT.panel(x + 6 * k, y + (12 + i * 12) * k, w - 12 * k, 2 * k, 0, gfx.rgb(116, 124, 142)) end
    KIT.head(drv, x + w / 2 - 34 * k, y + 13 * k, 68 * k)
    KIT.title(x + w / 2, y + 88 * k, p.v .. " km/h", 14 * k, KIT.RED, nil, 0.5)
    KIT.text(x + w / 2, y + 107 * k, "erlaubt: " .. p.limit, 9.5 * k, KIT.INK, 0.5)
  end

  --- Vor dem Blitzer: bremsen oder passt; danach, warum es nicht weitergeht
  local function notice(slot)
    local r, st = G.racers[slot], POLICE.state[slot]
    if not r or not st or r.finished then return end
    if st.cop > 0 then return { txt = "Erwischt! Polizeikontrolle", col = G.KIT.BLUE } end
    if PARTY.GATE.isNear(slot) or PARTY.GATE.isBusy(slot) then return end
    for _, t in ipairs(POLICE.traps) do
      if ahead(r, t) < WARN_AHEAD then
        if kmh(r.speed) <= t.limit + 3 then return { txt = "Tempo " .. t.limit .. ": passt!", col = G.KIT.GREEN, lit = true } end
        return { txt = "Bremsen! Erlaubt: " .. t.limit, col = G.KIT.RED, lit = math.floor(game.time() * 6) % 2 == 0 }
      end
    end
  end

  local function hud(slot, x, y, w, h)
    local KIT, st, r = G.KIT, POLICE.state[slot], G.racers[slot]
    if not (st and r) or r.finished then return end
    local small = w < 400
    if st.photoT > 0 then
      local pw = small and 56 or 92
      local slide = math.max(0, 1 - (PHOTO_TIME - st.photoT) * 5, 1 - st.photoT * 5)
      POLICE.drawPhoto(st.photo, x + w * 0.24 - pw / 2, y + (small and 30 or 84) - slide * (small and 110 or 220), pw)      -- links, damit man die Polizeikatze sieht
    end
    local over = w >= G.W and 160 or 0                    -- breite Handys zeigen links und rechts etwas mehr
    if st.flash > 0 then KIT.panel(x - over, y, w + over * 2, h, 0, KIT.WHITE, math.floor(235 * st.flash / FLASH_TIME)) end
  end

  PARTY.RULES[#PARTY.RULES + 1] = { id = "polizei", name = "Katzenpolizei", txt = "Vor dem Blitzer bremsen! Raser werden geknipst und angehalten.",
    start = setUp, update = update, world = world, hud = hud, notice = notice }
end
