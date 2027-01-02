-- Lola-Kart 3D · Rundenevents (gemeinsame Technik)
--
-- Eine Strecke meldet beim Aufbau an, was in der Mitte des Rennens und im Finale passiert. Alles andere
-- (wann, Ansage, Zeichnen, Treffer, Ausweichen der Computergegner) erledigt dieses Modul:
--
--   EVENTS.plan(def)      Ablauf anmelden: mid / final = { say = Ansage, run = Funktion, stop = Funktion }
--   EVENTS.drop(def)      etwas faellt im Takt auf die Strecke (Kissen, Pakete), der Schatten warnt vorher
--   EVENTS.stomp(def)     etwas stapft im Takt quer ueber die Strecke (Pantoffeln)
--   EVENTS.stand(def)     etwas steht im Weg (Schneemann)
--   EVENTS.setDoor(def)   Tor auf der Hauptstrecke, das im Takt auf- und zugeht
--   EVENTS.setFlood(def)  eine Haelfte der Fahrbahn steht unter Wasser
--
-- Reihenfolge jeder Aenderung: Ansage, dann sichtbares Zeichen, erst dann die Wirkung.
-- Der Takt haengt an G.raceTime und nicht an der Geraeteuhr: So sehen im WLAN alle fast dasselbe.
-- Bei nur 2 Runden gibt es keine Mitte, dann bringt das Finale beides zusammen.
return function(G)
  local floor, sin, abs, min, max, pi = math.floor, math.sin, math.abs, math.min, math.max, math.pi
  local EV = {}
  G.EVENTS = EV

  local SAY_DELAY = 1.9      -- Sekunden nach dem Rundenwechsel, damit "RUNDE 2" zuerst zu lesen ist
  local FALL_TIME = 0.45     -- so lange ist etwas im Fallen sichtbar
  local FALL_HEIGHT = 15.0
  local GONE_TIME = 0.35     -- Schrumpfen beim Verschwinden
  local DOOR_MOVE = 0.7      -- Sekunden, die das Tor zum Schwenken braucht
  local DOOR_FREE = 0.45     -- ab dieser Oeffnung (0..1) passt ein Kart hindurch
  local FLOOD_SPEED = 0.62   -- Tempo im Wasser (Anteil der Hoechstgeschwindigkeit)

  --- Alles vergessen (neue Strecke wird gebaut).
  function EV.clear()
    EV.def, EV.lap, EV.stage = nil, nil, 1
    EV.sayTxt, EV.sayAt = nil, nil
    EV.door, EV.flood, EV.rain = nil, nil, false
    EV.meshes = {}           -- ruhende 3D-Zeichen auf der Strecke: { mesh, x, y, z, heading, scale }
  end
  EV.clear()

  function EV.plan(def) EV.def = def end

  local function clock() return G.raceTime or 0 end
  --- Uhr fuer alles, was auf der Strecke pendelt: im WLAN die Rennuhr, denn jede Geraeteuhr zaehlt woanders. t = game.time()
  function EV.now(t) return G.MP.active and clock() + (t - game.time()) or t end

  local function segZ(seg) return (seg - 0.5) * G.SEG_LEN end

  -- ===== Dinge auf der Strecke =====
  -- Sie stehen in G.dynObs neben den dauernd pendelnden Hindernissen, haben aber eine Funktion pose():
  --   Querlage, Zustand ("warn" | "live" | "gone"), Hoehe, Groesse 0..1, Schatten 0..1

  local function add(def, pose)
    def.pose, def.z, def.alertedLap = pose, segZ(def.seg), 0
    def.half = def.half or 0.34
    if def.prize or G.OBST.wanted() then G.dynObs[#G.dynObs + 1] = def end
    return def
  end

  --- def: kind, seg, lanes = { Querlagen der Reihe nach }, period, phase, warn, lie (Liegezeit), h,
  --- hitTxt + okTxt, oder prize = Text (dann ist es ein Geschenk mit Item statt eines Hindernisses),
  --- quiet(n) = true: der n-te Wurf faellt aus
  function EV.drop(def)
    local t0 = clock()
    return add(def, function(ob)
      local t = max(0, clock() - t0) + ob.phase
      local n = floor(t / ob.period)
      t = t - n * ob.period
      ob.turn = n
      local lane = ob.lanes[n % #ob.lanes + 1]
      if ob.takenTurn == n or ob.quiet and ob.quiet(n) then return lane, "gone", 0, 0, 0 end
      if t < ob.warn then
        local fall = ob.warn - t
        if fall > FALL_TIME then return lane, "warn", 0, 0, t / ob.warn end
        return lane, "warn", FALL_HEIGHT * (fall / FALL_TIME), 1, 1
      end
      t = t - ob.warn
      if t < ob.lie then return lane, "live", 0, 1, 1 end
      t = t - ob.lie
      if t < GONE_TIME then return lane, "gone", 0, 1 - t / GONE_TIME, 0 end
      return lane, "gone", 0, 0, 0
    end)
  end

  --- def: kind, seg, lanes (Trittstellen), period (Sekunden je Schritt), phase, h, half, hitTxt, okTxt
  function EV.stomp(def)
    local LIFT, STAND = 5.5, 0.55
    return add(def, function(ob)
      local t = clock() + ob.phase
      local n = floor(t / ob.period)
      local u = t / ob.period - n
      if ob.turn ~= n then ob.turn, ob.landed = n, false end
      local a, b = ob.lanes[n % #ob.lanes + 1], ob.lanes[(n + 1) % #ob.lanes + 1]
      if u < STAND then return a, "live", 0, 1, 1 end
      local v = (u - STAND) / (1 - STAND)
      return a + (b - a) * v, "warn", sin(v * pi) * LIFT, 1, 1
    end)
  end

  --- def: kind, seg, lane, h, hitTxt, okTxt
  function EV.stand(def)
    return add(def, function(ob) return ob.lane, "live", 0, 1, 0.4 end)
  end

  --- Dinge einer Art wieder wegnehmen.
  function EV.remove(kind)
    for i = #G.dynObs, 1, -1 do
      if G.dynObs[i].kind == kind then table.remove(G.dynObs, i) end
    end
  end

  --- Kart r faehrt durch ein Geschenk.
  function EV.collect(r, ob)
    if ob.takenTurn == ob.turn then return end
    ob.takenTurn = ob.turn
    if not r.item and (r.rouletteTimer or 0) <= 0 then
      G.PHYS.giveRandomItem(r)
      if r.isPlayer then r.rouletteTimer = 0.55 end
    else
      r.boostTimer = max(r.boostTimer or 0, 1.3)
    end
    if r.isPlayer then
      sfx.play("milk")
      G.spawnEmote(r, "cheer", 0.9)
      G.showBubble(ob.prize, 1.3, G.C.gold)
    end
  end

  -- ===== Tor auf der Hauptstrecke =====

  --- def: seg, h (Hoehe), open + shut (Sekunden offen bzw. zu), waitTxt
  function EV.setDoor(def)
    EV.door, def.t0 = def, clock()
  end

  --- Oeffnung des Tores 0 (zu) .. 1 (offen). Es beginnt offen und schwingt dann im Takt.
  function EV.doorT()
    local d = EV.door
    local t = (clock() - d.t0) % (d.open + d.shut + 2 * DOOR_MOVE)
    if t < d.open then return 1 end
    if t < d.open + DOOR_MOVE then return 1 - (t - d.open) / DOOR_MOVE end
    if t < d.open + DOOR_MOVE + d.shut then return 0 end
    return min(1, (t - d.open - DOOR_MOVE - d.shut) / DOOR_MOVE)
  end

  --- Vor dem geschlossenen Tor stehen bleiben. true, wenn das Kart gerade aufgehalten wird.
  local function stepDoor(r, si)
    local d = EV.door
    if si ~= d.seg or r.route then r.doorOk = nil return false end
    if r.doorOk then return false end
    if EV.doorT() >= DOOR_FREE or (r.starTimer or 0) > 0 then r.doorOk, r.doorHeld = true, nil return false end
    r.z = (d.seg - 1) * G.SEG_LEN - 20
    r.speed, r.boostTimer, r.stallTimer = 0, 0, 0
    if r.isPlayer and not r.doorHeld then
      r.doorHeld, r.squashY = true, 0.18
      G.camShake = max(G.camShake or 0, 0.12)
      sfx.play("bump")
      G.showBubble(d.waitTxt, 1.4, G.C.orange)
    end
    return true
  end

  -- ===== Ueberflutete Fahrbahnhaelfte =====

  --- def: from, to (Segmente), side (-1 links, 1 rechts), hitTxt
  function EV.setFlood(def) EV.flood = def end

  local function stepFlood(r, si)
    local f = EV.flood
    if r.route or si < f.from or si > f.to or r.x * f.side < 0.06 then return end
    if r.isPlayer and ((G.hopZ or 0) > 3 or (G.airAlt or 0) > 0.2) then return end
    r.speed = min(r.speed, G.SPEED_TIERS[G.speedTier].maxSpd * FLOOD_SPEED)
    if r.isPlayer and r.floodLap ~= r.lap then
      r.floodLap = r.lap
      sfx.play("splash")
      G.showBubble(f.hitTxt, 1.5, G.C.padCyan)
    end
  end

  --- Nach jedem Fortschritt von r.z, nur fuer Karts, ueber die dieses Geraet entscheidet.
  function EV.step(r)
    if not (EV.door or EV.flood) or r.finished then return end
    local si = floor(r.z / G.SEG_LEN) % G.NUM_SEGS + 1
    if EV.door and stepDoor(r, si) then return end
    if EV.flood then stepFlood(r, si) end
  end

  --- Computergegner: Spur, auf die er wegen eines Events ausweichen will, sonst nil.
  function EV.avoidLane(segIdx)
    local f = EV.flood
    if f and segIdx >= f.from - 8 and segIdx <= f.to then return -f.side * 0.45 end
  end

  -- ===== Ablauf =====

  local function start(part, txt)
    if part and part.run then part.run() end
    return txt or (part and part.say)
  end

  --- Je Physikschritt: Rundenwechsel erkennen, Event starten, Ansage machen.
  function EV.update(now)
    local def = EV.def
    if not def then return end
    local lap = G.ROUTES.raceLap()
    if lap ~= EV.lap then
      EV.lap = lap
      local stage, short = G.lapStage(lap)
      if stage ~= EV.stage then
        EV.stage = stage
        if stage == 2 then
          EV.sayTxt = start(def.mid)
        elseif stage == 3 then
          if short then start(def.mid) elseif def.mid and def.mid.stop then def.mid.stop() end
          EV.sayTxt = start(def.final, short and def.final.sayShort or nil)
        end
        EV.sayAt = EV.sayTxt and now + SAY_DELAY
      end
    end
    if EV.sayAt and now >= EV.sayAt then
      sfx.play("lap")
      G.showBubble(EV.sayTxt, 2.6, G.C.gold)
      EV.sayTxt, EV.sayAt = nil, nil
    end
  end

  -- ===== Zeichnen =====

  --- Zeichen auf der Strecke, das liegen bleibt (Eisplatte, Schneehaufen ...).
  function EV.mark(mesh, seg, lane, scale, turn, lift)
    local x, y, z, tx, _, tz = G.evalTrack3D(segZ(seg), lane)
    EV.meshes[#EV.meshes + 1] = { mesh = mesh, x = x, y = y + (lift or 0.5), z = z, h = math.atan(tx, tz) + (turn or 0), s = scale }
  end

  --- Alles vormerken, was models3d.lua nicht schon als Hindernis zeichnet. near(x,y,z,d) prueft die Sichtweite.
  function EV.pushMeshes(near)
    local id = G.M3.id
    for _, m in ipairs(EV.meshes) do
      if near(m.x, m.y, m.z, 120) then r3d.mesh(id[m.mesh], m.x, m.y, m.z, m.h, m.s) end
    end
    local d = EV.door
    if d then
      local s = G.segs[d.seg]
      if near(s.wx, s.wy, s.wz, 200) then
        r3d.mesh(id.garage, s.wx, s.wy + d.h, s.wz, math.atan(s.tx, s.tz), d.h, -EV.doorT() * 1.5)
      end
    end
    local f = EV.flood
    if f then
      local t = clock()
      for i = f.from, f.to do
        local s = G.segs[i]
        if near(s.wx, s.wy, s.wz, 130) then
          r3d.mesh((i % 2 == 0) and id.floodA or id.floodB, s.wx + s.rx * f.side * s.hw * 0.52, s.wy + 0.74 + sin(t * 3 + i * 0.9) * 0.07,
                   s.wz + s.rz * f.side * s.hw * 0.52, math.atan(s.tx, s.tz), s.hw, -math.asin(s.ty))
        end
      end
    end
  end

  --- Regen vor dem Bild (Strecke 6 und 9).
  function EV.drawRain(now)
    if G.ATMO.level() > 0 then return end             -- dort regnet es schon richtig (render/atmosphere.lua)
    local pl = G.MP.localPlayer()
    local s = pl and G.ROUTES.segFor(pl)
    if s and (s.tunnel or 0) > 0 then return end      -- in der Garage bleibt es trocken
    local W, H = G.W or 640, G.H or 332
    if gfx.rect_alpha then gfx.rect_alpha(0, 0, W, H, gfx.rgb(70, 90, 120), 40) end
    local col = gfx.rgb(200, 220, 250)
    local yawShift = (G.cam3dYaw or 0) * 220
    for k = 1, 46 do
      local sx = (k * 97) % W
      local spd = 260 + (k % 5) * 40
      local y = (k * 53 + now * spd) % (H + 20) - 10
      local x = floor((sx - yawShift + y * 0.18) % W)
      gfx.line(x, floor(y), x - 3, floor(y + 9), col)
    end
  end
end
