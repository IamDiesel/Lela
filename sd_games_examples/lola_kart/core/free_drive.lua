-- Lola-Kart 3D · Freies Fahren (Option, ab Werk aus): umdrehen, rueckwaerts rollen, gegen die Richtung fahren
--
-- Ohne die Option dreht sich das Kart hoechstens 66 Grad von der Strasse weg und kommt deshalb immer voran. Mit ihr gilt:
--   Bremse + Lenken   unter TURN_BELOW des Hoechsttempos wendet das Kart fast auf der Stelle
--   Bremse allein     bis zum Stand, danach Rueckwaertsgang (r.rev = Tempo nach hinten, r.speed bleibt dabei 0)
--   schnell, ohne Bremse   Die Nase bleibt innerhalb von EDGE zur Strasse, damit sich niemand aus Versehen umdreht
-- Auf den flachen Strecken (kein 3D) gibt es keine Drehung, dort geht nur der Rueckwaertsgang.
--
-- r.relYaw laeuft dann von -pi bis pi. "Gefaltet" (FREE.fold) heisst: Wer gegen die Richtung faehrt, wird gespiegelt, so dass
-- Waende und Grenzen mit denselben Formeln rechnen wie bei Fahrt nach vorn.
-- Die Option gilt je Geraet und braucht keine eigenen Pakete im WLAN: Die Mitspieler bekommen Ort, Winkel und Runde ohnehin.
return function(G)
  local FREE = {}
  G.FREE = FREE
  local abs, cos, sin, max, min, exp, pi = math.abs, math.cos, math.sin, math.max, math.min, math.exp, math.pi

  local EDGE       = 1.45    -- groesster Winkel zur Strasse bei Tempo (rad, 83 Grad)
  local TURN_BELOW = 0.45    -- Anteil des Hoechsttempos, unter dem das Kart wendet und EDGE nicht gilt
  local TURN_STEER = 0.30    -- ab diesem Lenkausschlag heisst Bremsen "wenden", darunter "rueckwaerts"
  local TURN_RATE  = 2.7     -- Drehung beim Wenden (rad/s): gut eine Sekunde fuer einmal herum
  local REV_WAIT   = 0.25    -- so lange steht das Kart, bevor es rueckwaerts rollt
  local REV_MAX    = 0.28    -- Hoechsttempo rueckwaerts (Anteil)
  local REV_ACCEL  = 0.60
  local REV_STOP   = 1.60
  local HINT_AFTER, HINT_EVERY = 1.0, 5.0     -- Hinweis "falsche Richtung" (Sekunden)

  function FREE.load() G.freeDrive = game.load_kv("freedrive", 0) ~= 0 end
  function FREE.toggle()
    G.freeDrive = not G.freeDrive
    game.save_kv("freedrive", G.freeDrive and 1 or 0)
  end

  --- Gilt das freie Fahren fuer dieses Kart? Nur der eigene Fahrer dieses Geraets, bis ins Ziel.
  function FREE.on(r) return G.freeDrive and r.isPlayer and not r.finished or false end

  function FREE.wrap(a) return (a + pi) % (2 * pi) - pi end

  --- Zeigt die Nase gegen die Fahrtrichtung?
  function FREE.back(r) return (r.isRemote or FREE.on(r)) and abs(r.relYaw or 0) > pi / 2 or false end

  --- Bewegt sich das Kart gerade gegen die Richtung, mit der Nase voran oder im Rueckwaertsgang?
  function FREE.against(r)
    if not FREE.on(r) then return false end
    return (r.speed - (r.rev or 0)) * (G.use3d and cos(r.relYaw or 0) or 1) < 0
  end

  --- Tempo entlang der Strecke mit Vorzeichen, fuer Rempler
  function FREE.along(r) return FREE.back(r) and -r.speed or r.speed end

  --- Winkel, als fuehre das Kart nach vorn, und ob dafuer gespiegelt wurde. Rueckweg: FREE.unfold.
  function FREE.fold(r)
    local a = r.relYaw or 0
    if FREE.on(r) and abs(a) > pi / 2 then return FREE.wrap(pi - a), true end
    return a, false
  end
  function FREE.unfold(a, turned) return turned and FREE.wrap(pi - a) or a end

  --- Zieht die Nase weich zur Strasse, in die Richtung, in die sie schon zeigt.
  function FREE.straighten(r, k)
    local a, turned = FREE.fold(r)
    r.relYaw = FREE.unfold(a * k, turned)
  end

  --- Je Physikschritt vor dem Tempo. Liefert true, solange das Kart wendet oder rueckwaerts rollt.
  -- air = in der Luft, spinning = im Dreher
  function FREE.gear(r, dt, maxSpd, steer, brake, air, spinning)
    r.turning = false
    if not FREE.on(r) then r.rev, r.revWait = nil, nil return false end
    if air or spinning or G.WEAR.parked(r) then r.rev, r.revWait = 0, 0 return false end
    local rev = r.rev or 0
    r.turning = G.use3d and brake and abs(steer) > TURN_STEER and r.speed < maxSpd * TURN_BELOW
    if r.turning or not brake then
      r.revWait = 0
      rev = max(0, rev - maxSpd * REV_STOP * dt)
    elseif r.speed <= 0 then
      r.revWait = (r.revWait or 0) + dt
      if r.revWait > REV_WAIT then rev = min(maxSpd * REV_MAX, rev + maxSpd * REV_ACCEL * dt) end
    end
    r.rev = rev
    if rev > 0 then r.speed, r.boostTimer = 0, 0 end      -- erst ausrollen, dann wieder nach vorn
    return r.turning or rev > 0
  end

  --- Zusaetzliche Drehung beim Wenden (rad in diesem Schritt)
  function FREE.turn(r, dt, steer)
    if not r.turning then return 0 end
    return steer * TURN_RATE * dt
  end

  --- Begrenzt den neuen Winkel. was = Winkel vor diesem Schritt, lim = Grenze ohne die Option (gilt noch in Drift und Luft)
  function FREE.limit(r, yaw, was, lim, maxSpd, air)
    if not FREE.on(r) then return G.clamp(yaw, -lim, lim) end
    yaw = FREE.wrap(yaw)
    if not (G.drifting or air) then
      if r.speed < maxSpd * TURN_BELOW then return yaw end
      lim = EDGE
    end
    local turned = abs(was) > pi / 2
    local a, b = turned and FREE.wrap(pi - yaw) or yaw, turned and FREE.wrap(pi - was) or was
    -- Quer zur Strasse (nach dem Wenden) darf man stehen und losfahren: Die Grenze zieht nicht ruckartig, sie laesst nur nicht weiter hinaus
    lim = max(lim, min(abs(b), pi / 2))
    return FREE.unfold(G.clamp(a, -lim, lim), turned)
  end

  --- Anstossen, waehrend das Kart langsam ist oder rueckwaerts rollt: stehen bleiben, ohne dass die Nase herumgeworfen wird.
  -- side = Seite der Wand, lim = ihre Querlage. true = erledigt, der normale Rempler entfaellt.
  function FREE.lean(r, side, lim, dt, maxSpd, prevX)
    if not FREE.on(r) or r.speed > maxSpd * TURN_BELOW then return false end
    local x = lim - 0.02
    if prevX * side > x then x = max(x, prevX * side - 1.6 * dt) end
    r.x = side * x
    if (r.rev or 0) > 0 then
      if r.rev > maxSpd * 0.10 then sfx.play("click") end
      r.rev = r.rev * exp(-6 * dt)
    elseif not r.turning then
      local a, turned = FREE.fold(r)
      if a * side > 0 then r.relYaw = FREE.unfold(a * exp(-4.0 * dt), turned) end      -- an der Wand entlang weiter
      r.speed = r.speed * exp(-1.5 * abs(sin(a)) * dt)
    end
    return true
  end

  --- Gegen die Richtung an einer Luecke angekommen: Springen geht nur vorwaerts, das Kart haelt an der Kante.
  -- z = neue Stelle. Liefert die Stelle, an der es bleibt.
  function FREE.hold(r, oldZ, z)
    if not FREE.on(r) or z >= oldZ or r.low then return z end
    local function seg(at) return G.ROUTES.segFor(r, math.floor(at % G.TRACK_LEN / G.SEG_LEN) % G.NUM_SEGS + 1) end
    local s, was = seg(z - G.SEG_LEN * 0.5), seg(oldZ - G.SEG_LEN * 0.5)
    local rt = r.route
    local gate = rt and rt.gate and r.rtGateDone and z < (rt.gate + 1) * G.SEG_LEN and oldZ >= (rt.gate + 1) * G.SEG_LEN
    if not gate and (not (s.gap or s.glide) or was.gap or was.glide) then return z end
    if r.speed > 0 or (r.rev or 0) > 0 then
      if r.speed > 300 or (r.rev or 0) > 300 then sfx.play("bump") r.squashY = 0.14 end
      local now = game.time()
      if now - (r.holdSaid or -9) > 2.5 then
        r.holdSaid = now
        G.showBubble(gate and "TOR ZU! DREH LIEBER UM!" or "ZU WEIT FUER KURZE PFOTEN! DREH UM!", 1.6, G.C.orange)
      end
    end
    r.speed, r.rev, r.boostTimer = 0, 0, 0
    return oldZ
  end

  --- Nach dem Rueckweg ueber die Ziellinie: eine Runde weniger. lapTop = weiteste Runde, ihre Ansage kommt nicht zweimal.
  function FREE.lapBack(r)
    r.lapTop = max(r.lapTop or 0, r.lap)
    r.lap = r.lap - 1
  end
  function FREE.lapKnown(r) return r.lap <= (r.lapTop or 0) end

  --- War das Kart hier schon? Dann werden Streckenteile nicht noch einmal angesagt.
  function FREE.seen(r)
    if not FREE.on(r) then return false end
    local old = (r.farZ or -1e9) - G.SEG_LEN > r.totalZ
    r.farZ = max(r.farZ or -1e9, r.totalZ)
    return old
  end

  --- Hinweis, wenn der eigene Fahrer laenger falsch herum unterwegs ist. Er wird nie zurueckgesetzt.
  function FREE.hint(r, dt)
    if not (r and FREE.on(r) and FREE.back(r) and r.speed > 120) then G.wrongT = 0 return end
    local was = G.wrongT or 0
    G.wrongT = was + dt
    local function due(t) return t >= HINT_AFTER and math.floor((t - HINT_AFTER) / HINT_EVERY) or -1 end
    if due(G.wrongT) > due(was) then G.showBubble("FALSCH HERUM! BREMSE + LENKEN", 2.4, G.C.orange) end
  end

  -- ===== Kamera =====

  --- Wie weit die Kamera der Nase folgt (0..1). Sonst sind es 55 %, damit die Strasse im Blick bleibt.
  function FREE.follow(r)
    local a = abs(r.relYaw or 0)
    if a > 1.2 then r.wideCam = true end                          -- auch Mitspieler, die frei fahren
    if not (r.free or r.wideCam or FREE.on(r)) then return 0.55 end
    return 0.55 + 0.45 * G.clamp((a - 0.5) / 0.6, 0, 1)
  end

  --- Zwischen Mauern (Tunnel, Gaenge) steht die Kamera beim Wenden naeher am Kart, sonst saehe sie von aussen durch die Wand.
  -- Liefert den Anteil des Wegs vom Kart (px, pz) zur Kamera (cx, cz), der noch innen liegt.
  function FREE.sight(r, seg, px, pz, cx, cz, rx, rz)
    if not (r.wideCam or FREE.on(r)) or r.free or not seg or not (seg.closed or (seg.tunnel or 0) > 0) then return 1 end
    if abs(sin(r.relYaw or 0)) < 0.5 then return 1 end
    local side = (cx - px) * rx + (cz - pz) * rz                  -- wie weit die Kamera seitlich vom Kart steht
    local wall = side < 0 and seg.wallL or seg.wallR
    if type(wall) ~= "number" or abs(side) < 0.1 then return 1 end
    local room = max(0.5, (wall - (side < 0 and -r.x or r.x)) * seg.hw - 0.4)
    return min(1, max(0.35, room / abs(side)))
  end
end
