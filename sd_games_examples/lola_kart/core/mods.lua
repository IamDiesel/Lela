-- Lola-Kart 3D · Fahrzeugmods: Motor, Raeder, Heck und Fallschirm, dazu die Fahrwerte jedes Karts
--
-- Kart und Teile haben Punkte in vier Kennwerten: Tempo, Antritt, Drift, Gelaende. Die Punkte eines Teils ergeben
-- zusammen immer 0, jedes Plus kostet also ein Minus. Ein Punkt bringt bei jedem Kennwert aehnlich viel Rundenzeit
-- (rund 0,4 %, in Testfahrten geeicht). Wer STEP oder Punkte aendert, muss die Balance neu messen.
-- Lenkung (steer in data/config.lua) und Gewicht gehoeren zum Kart, kein Teil aendert sie.
--
--   MODS.LIST[key]           Teile einer Art, key = "motor", "wheels", "tail", "chute"
--   MODS.of(d) / code(d)     Teile des Fahrers d als Tabelle / als Zahl (gespeichert unter "mod1", "mod2", ...)
--   MODS.encode / decode     Tabelle <-> Zahl; am Kart gezeigt werden die Teile von render/kart_mods.lua
--   MODS.cycle(key, dir)     beim gewaehlten Fahrer zum naechsten freien Teil schalten
--   MODS.perf(r)             Fahrwerte eines Karts im Rennen (r.kartIdx, r.mods), einmal gerechnet und gemerkt
--   MODS.points(kart, m)     Punkte von Kart plus Teilen; m = nil: nur das Kart
--   MODS.bank(r)             Motorklang
return function(G)
  local MODS = { KEYS = { "motor", "wheels", "tail", "chute" } }
  G.MODS = MODS
  local clamp = G.clamp

  -- pts: Tempo, Antritt, Drift, Gelaende; air: Flugtempo, Luftlenkung, Flugdauer
  -- bank: Motorklang des Teils (soundBank wie in data/config.lua); pitch: tiefer gestimmt; gears: eigene Schaltpunkte
  -- need: so viele Aufgaben (beim Schirm Leckerlis) macht man, bis es das Teil gibt
  MODS.LIST = {
    motor = {
      { name = "Serienmotor",      pts = { 0, 0, 0, 0 },   txt = "So klingt und zieht dein Kart ab Werk" },
      { name = "Sportwagen-V6",    pts = { 1, 1, 0, -2 },  txt = "Kräftig, aber nur auf Asphalt", bank = 2 },
      { name = "Lkw-Diesel",       pts = { -2, 2, -1, 1 }, txt = "Drehmoment ohne Ende, oben zäh", bank = 4, pitch = 0.70,
        gears = { 0.26, 0.42, 0.60, 0.80, 1.06, 1.40 }, hiss = true },
      { name = "Offroad-V8",       pts = { -1, 0, -1, 2 }, txt = "Mit Schnorchel, zieht überall durch", bank = 4, need = 2 },
      { name = "Elektromotor",     pts = { -1, 2, 0, -1 }, txt = "Sofort da, früh am Limit", bank = 7, need = 6 },
      { name = "Formel-1-Motor",   pts = { 2, -1, 0, -1 }, txt = "Dreht hoch, kommt spät", bank = 1, need = 10 },
    },
    wheels = {
      { name = "Serienreifen",     pts = { 0, 0, 0, 0 },   txt = "Unauffällig und zuverlässig" },
      { name = "Sportfelgen",      pts = { 1, 0, 1, -2 },  txt = "Schnell und schick, hasst Rasen" },
      { name = "Offroad-Stollen",  pts = { -2, 0, 0, 2 },  txt = "Wühlt sich durch, rollt schwer" },
      { name = "Driftreifen",      pts = { 0, -1, 2, -1 }, txt = "Will quer fahren", need = 3 },
      { name = "Rallyereifen",     pts = { -1, -1, 1, 1 }, txt = "Quer über Schotter", need = 7 },
      { name = "Formel-1-Slicks",  pts = { 0, 2, 0, -2 },  txt = "Grip pur, im Gras verloren", need = 11 },
    },
    tail = {
      { name = "Serienheck",       pts = { 0, 0, 0, 0 },   txt = "Ohne Flügel" },
      { name = "Bürzel",           pts = { -1, 1, 1, -1 }, txt = "Kleine Abrisskante für jeden Tag" },
      { name = "Überrollbügel",    pts = { 0, -1, -1, 2 }, txt = "Mit Ersatzrad, steckt Treffer weg" },
      { name = "GT-Flügel",        pts = { -2, 0, 2, 0 },  txt = "Kurvenkönig, bremst auf Geraden", need = 4 },
      { name = "Stromlinienheck",  pts = { 2, -1, -1, 0 }, txt = "Gebaut für die Gerade", need = 8 },
      { name = "Formel-1-Flügel",  pts = { -2, 1, 2, -1 }, txt = "Maximaler Anpressdruck", need = 12 },
    },
    chute = {
      { name = "Rundkappe",        air = { 0, 0, 0 },      txt = "Gutmütig in jeder Lage" },
      { name = "Flächenschirm",    air = { -1, 2, -1 },    txt = "Punktgenau landen" },
      { name = "Gleitschirm",      air = { -1, -1, 2 },    txt = "Schwebt lange über Fallen hinweg" },
      { name = "Speedflyer",       air = { 2, 0, -2 },     txt = "Schnell runter, schnell weiter", need = 2 },
      { name = "Deltasegler",      air = { 1, -2, 1 },     txt = "Schnell und weit, aber stur", need = 5 },
      { name = "Akro-Schirm",      air = { 1, 1, -2 },     txt = "Flink, sinkt rasch", need = 9 },
    },
  }
  local LIST, KEYS = MODS.LIST, MODS.KEYS
  local KIND = 6                                   -- Teile je Art; steckt im Zahlencode, der gespeichert und gefunkt wird

  -- Was ein Punkt bewirkt
  local STEP = {
    speed = 0.005, accel = 0.035,                  -- Hoechsttempo, Beschleunigung
    charge = 0.05, turbo = 0.08,                   -- Drift laedt schneller, der Drift-Turbo haelt laenger
    floor = 0.02, drag = 0.05, spin = 0.06,        -- neben der Bahn: Mindesttempo, Bremswirkung; Dreher kuerzer
    airSpeed = 0.02, airTurn = 0.10, airTime = 0.10,
  }
  local STEER = 0.09                               -- je Stufe von steer in data/config.lua

  -- Auf diese Endgeschwindigkeit und Beschleunigung sind Schaltpunkte und Lastklang jeder Motorstimme abgestimmt.
  -- Der Klang rechnet darum mit "Anteil am eigenen Hoechsttempo": So schaltet und singt jeder Motor an derselben
  -- Stelle seines Tempobereichs, egal welche Punkte Kart und Teile mitbringen.
  local VOICE_TOP = { 1.0, 1.036, 0.982, 1.0, 1.018, 1.0, 1.0, 1.018, 1.036, 1.0, 1.036 }
  local VOICE_ACC = { 1.0, 1.0, 1.24, 0.88, 1.12, 1.24, 1.12, 1.0, 1.12, 1.12, 1.0 }
  local DUCK = 10                                  -- die Kaiserwanne quakt mit jedem Motor

  -- Computergegner, deren Fahrer nie umgebaut wurde: { Raeder, Heck, Schirm }, Reihenfolge wie in data/drivers.lua.
  -- Der Motor bleibt Serie, damit jedes Kart mit seiner eigenen Stimme faehrt.
  local AI_FIT = { { 2, 5, 4 }, { 1, 2, 1 }, { 3, 3, 3 }, { 1, 4, 2 }, { 2, 3, 5 }, { 1, 1, 3 },
                   { 4, 2, 6 }, { 5, 3, 2 }, { 6, 2, 1 }, { 4, 4, 6 }, { 5, 2, 4 }, { 1, 4, 5 }, { 1, 3, 3 },
                   { 5, 2, 2 } }

  -- ===== Auswahl je Fahrer =====

  local own = {}                                   -- [Fahrer] = Code, nil = nie umgebaut

  function MODS.encode(m)
    return math.floor((m.motor - 1) + (m.wheels - 1) * KIND + (m.tail - 1) * KIND ^ 2 + (m.chute - 1) * KIND ^ 3)
  end
  --- Zahl -> { motor, wheels, tail, chute }
  function MODS.decode(code)
    code = clamp(math.floor(code or 0), 0, KIND ^ 4 // 1 - 1)
    local m = {}
    for _, key in ipairs(KEYS) do
      m[key] = math.floor(code % KIND) + 1
      code = code // KIND
    end
    return m
  end

  function MODS.isUnlocked(key, i)
    local need, P = LIST[key][i].need, G.PROG
    if not need or not P or P.devUnlockAll then return true end
    return (key == "chute" and P.totalTreatsCollected() or P.totalMissionsDone()) >= need
  end
  --- Wofuer es das naechste Teil dieser Art gibt; nil = alles frei
  function MODS.nextHint(key)
    for i, part in ipairs(LIST[key]) do
      if not MODS.isUnlocked(key, i) then return part.name, part.need .. (key == "chute" and " Leckerlis" or " Aufgaben") end
    end
  end

  function MODS.load()
    for d = 1, #G.DRIVERS do
      local v = game.load_kv("mod" .. d, 0)
      own[d] = v > 0 and v - 1 or nil
    end
  end
  function MODS.of(d)
    local m = MODS.decode(own[d] or 0)
    for _, key in ipairs(KEYS) do if not MODS.isUnlocked(key, m[key]) then m[key] = 1 end end
    return m
  end
  function MODS.code(d) return MODS.encode(MODS.of(d)) end
  function MODS.cycle(key, dir)
    local d = G.selDriver
    local m = MODS.of(d)
    repeat m[key] = (m[key] - 1 + dir) % KIND + 1 until MODS.isUnlocked(key, m[key])
    own[d] = MODS.encode(m)
    game.save_kv("mod" .. d, own[d] + 1)
    G.GARAGE.loadKart(1, G.selKart, G.selKartCol)      -- das Kart zeigt sein neues Teil
  end
  function MODS.reset()
    for d = 1, #G.DRIVERS do own[d] = nil game.save_kv("mod" .. d, 0) end
    G.TUNE.reset()
  end

  --- Teile eines Computergegners: wie zuletzt in der Garage, sonst sein Vorschlag
  function MODS.fitAI(r)
    local fit = AI_FIT[r.drv] or AI_FIT[2]
    r.mods = own[r.drv] and MODS.of(r.drv) or { motor = 1, wheels = fit[1], tail = fit[2], chute = fit[3] }
  end

  -- ===== Fahrwerte =====

  function MODS.points(kart, m)
    local p, k = { 0, 0, 0, 0 }, (G.KARTS[kart] or G.KARTS[1]).pts
    for i = 1, 4 do
      p[i] = k[i]
      if m then p[i] = p[i] + LIST.motor[m.motor].pts[i] + LIST.wheels[m.wheels].pts[i] + LIST.tail[m.tail].pts[i] end
    end
    return p
  end

  local STOCK = MODS.decode(0)

  local function build(kartIdx, m)
    local kart, p = G.KARTS[kartIdx] or G.KARTS[1], MODS.points(kartIdx, m)
    local motor, air = LIST.motor[m.motor], LIST.chute[m.chute].air
    local bank = clamp(kart.soundBank or 1, 1, #VOICE_TOP)
    if motor.bank and bank ~= DUCK then bank = motor.bank end
    local voice = bank ~= DUCK and motor or LIST.motor[1]
    local spd, acc = 1 + p[1] * STEP.speed, 1 + p[2] * STEP.accel
    return {
      spdMul = spd, accMul = acc,
      hndMul = 1 + ((kart.steer or 3) - 3) * STEER,
      weight = kart.weight or 1.0,                 -- fuer Rempler: schwere Karts schieben leichte weg
      charge = 1 + p[3] * STEP.charge, turbo = 1 + p[3] * STEP.turbo,
      offCap = math.max(0.15, 0.38 + p[4] * STEP.floor),
      offDrag = 1 - p[4] * STEP.drag, spin = 1 - p[4] * STEP.spin,
      airSpd = 1 + air[1] * STEP.airSpeed, airTurn = 1 + air[2] * STEP.airTurn, airSink = 1 - air[3] * STEP.airTime,
      bank = bank, gears = voice.gears, pitch = voice.pitch or 1.0, hiss = voice.hiss,
      voiceSpd = VOICE_TOP[bank] / spd, voiceAcc = VOICE_ACC[bank] / acc,
    }
  end

  function MODS.perf(r)
    local m = r.mods or STOCK
    if r.perf and r.perfKart == r.kartIdx and r.perfMods == m then return r.perf end
    r.perf, r.perfKart, r.perfMods = build(r.kartIdx or 1, m), r.kartIdx, m
    return r.perf
  end

  function MODS.bank(r) return r and MODS.perf(r).bank or 1 end

  -- ===== Anzeige =====

  local ROWS = { { "Tempo", "padCyan" }, { "Antritt", "green" }, { "Drift", "pink" }, { "Gelände", "amber" } }
  local AIR = { "Flugtempo", "Luftlenkung", "Flugdauer" }
  local function fill(points) return clamp(3 + points * 0.3, 0.4, 5) end
  local function signed(v) return v > 0 and "+" .. v or (v < 0 and "-" .. -v or "0") end

  --- Vier Balken im Kasten x, y, w, h. Was die Teile dazugeben, leuchtet weiss, was sie nehmen, bleibt als Rand stehen.
  function MODS.drawStats(kart, m, x, y, w, h, size)
    local KIT, row = G.KIT, h / 4
    local base, sum = MODS.points(kart), MODS.points(kart, m)
    size = size or 6
    local lw = KIT.textWidth("Gelände", size) + 6
    local nw = m and KIT.textWidth("+9", size) + 5 or 0
    local bw = (w - lw - nw) / 5
    for i, s in ipairs(ROWS) do
      local by, a, b = y + (i - 1) * row, fill(base[i]), fill(sum[i])
      local lo, hi = math.min(a, b), math.max(a, b)
      KIT.text(x, by + (row - size) / 2, s[1], size, KIT.WHITE)
      for k = 1, 5 do
        local bx, full = x + lw + (k - 1) * bw, bw - 2
        KIT.panel(bx, by + row * 0.2, full, row * 0.6, 2, KIT.INK, 170)
        local w1, w2 = clamp(hi - k + 1, 0, 1) * full, clamp(lo - k + 1, 0, 1) * full
        if w1 > w2 + 0.4 then KIT.panel(bx, by + row * 0.2, w1, row * 0.6, 2, b > a and KIT.WHITE or G.C.red, b > a and 255 or 150) end
        if w2 > 0.4 then KIT.panel(bx, by + row * 0.2, w2, row * 0.6, 2, G.C[s[2]]) end
      end
      if m then
        local d = sum[i] - base[i]
        KIT.text(x + w, by + (row - size) / 2, signed(d), size, d > 0 and KIT.WHITE or (d < 0 and G.C.red or KIT.SOFT), 1)
      end
    end
  end

  --- Wirkung eines Teils in Worten: "+2 Tempo  -1 Antritt  -1 Gelände"
  function MODS.effect(key, i)
    local part, out = LIST[key][i], {}
    for _, sign in ipairs({ 1, -1 }) do            -- erst was es gibt, dann was es kostet
      for n, v in ipairs(part.pts or part.air) do
        if v * sign > 0 then out[#out + 1] = signed(v) .. " " .. (part.pts and ROWS[n][1] or AIR[n]) end
      end
    end
    return #out > 0 and table.concat(out, "  ") or "Neutral"
  end
end
