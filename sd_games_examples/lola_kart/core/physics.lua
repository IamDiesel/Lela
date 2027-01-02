return function(G)
  local PHYS = {}
  G.PHYS = PHYS

  -- Steigung ty = Anteil der Hoehe am Weg. Sie soll zu spueren sein, aber nicht ueber das Rennen entscheiden: bergab hoechstens
  -- 3 % schneller, bergauf an steilen Stellen rund 5 % langsamer. Gilt fuer Spieler und Computergegner.
  function PHYS.slopeCap(ty) return 1.0 + math.min(0.03, (-ty - 0.04) * 0.20) end
  function PHYS.slopeDrag(ty) return math.min(0.035, (ty - 0.06) * 0.09) end      -- Anteil des Hoechsttempos je Sekunde

  --- Kart stoesst seitlich an. lim = Querlage des Hindernisses, sonst die Wand des Segments
  local function emitWallBump(r, hitSide, isHard, isPlayer, lim)
    local sg = G.ROUTES.segFor(r)
    local wL = lim or (sg and type(sg.wallL) == "number") and sg.wallL or 1.05
    local wR = lim or (sg and type(sg.wallR) == "number") and sg.wallR or 1.05
    if hitSide < 0 then r.x = -wL + 0.06 else r.x = wR - 0.06 end
    local yaw, turned = G.FREE.fold(r)      -- turned: faehrt gegen die Richtung (core/free_drive.lua)
    if (r.wallBumpCd or 0) > 0 then
      r.relYaw = G.FREE.unfold(G.clamp(yaw * 0.5 - hitSide * 0.05, -0.5, 0.5), turned)
      return
    end
    r.wallBumpCd = 0.22
    r.relYaw = G.FREE.unfold(G.clamp(-yaw * 0.28 - hitSide * 0.14, -0.45, 0.45), turned)
    r.wallSparkTimer = 0.26
    r.wallSparkSide  = hitSide
    G.WEAR.hurt(r, "wall", isHard and 1 or 0)
    if r.shieldTimer and r.shieldTimer > 0 then
      r.speed = r.speed * 0.94
      r.squashY = 0.10
    else
      r.speed = r.speed * (isHard and 0.76 or 0.88)
      r.squashY = isHard and 0.18 or 0.10
    end
    if isPlayer then
      if G.PROG then G.PROG.onWallHit() end
      G.camShake = math.max(G.camShake or 0, isHard and 0.26 or 0.12)
      if isHard then
        G.releaseDrift(false)
        sfx.play("bump")
        G.spawnEmote(r, "alert", 0.95)
        if G.raceTime > 1.5 then
          G.showBubble(G.trackQuip(r.drv, "wall"), 1.2, G.C.orange)
        end
      else
        sfx.play("click")
      end
    end
  end

  PHYS.wallBump = emitWallBump

  function G.releaseDrift(grantBoost)
    local pl = G.MP.localPlayer()
    if grantBoost and pl then
      local lvl, t = G.driftTier(G.driftCharge)
      if t then
        pl.boostTimer = math.max(pl.boostTimer, t.boost * G.MODS.perf(pl).turbo)
        pl.squashY = -0.10 - 0.04 * lvl
        G.driftPopTimer = 0.18 + 0.04 * lvl
        G.driftPopCol = G.C[t.col]
        sfx.play((lvl == 3) and "trick" or "boost")
        G.spawnEmote(pl, (lvl == 3) and "cheer" or "star", 0.70 + 0.20 * lvl)
        G.showBubble(t.msg, 1.1 + 0.15 * lvl, G.C[t.col])
        if G.PROG then G.PROG.onDriftBoost(lvl >= 2) end
      end
    end
    G.drifting = false
    G.driftDir = 0
    G.driftCharge = 0
    G.driftSource = "none"
    G.driftHopArmed = 0
    G.driftHopAge = 0
    G.driftNeutralTimer = 0
    G.driftCounterTimer = 0
  end

  -- ===== Abheben: Knick mal Tempo =====
  -- Faellt die Bahn hinter einer Stelle steiler ab als davor, fliegt ein Kart dort geradeaus weiter. Wie stark,
  -- folgt aus Knick (Steigung davor minus dahinter) mal Tempo. Kurze Fluege sind Huepfer, bei weiten Fluegen
  -- geht der Schirm von selbst auf. Wer genau beim Absprung drueckt, bekommt bei der Landung einen Turbo.

  local KINK_MIN = 0.10       -- flachere Knicke merkt sich die Strecke gar nicht erst
  local KINK_SPAN = 6.0       -- so weit (Welteinheiten) wird die Steigung davor und dahinter gemessen
  local LIFT_MIN, LIFT_MAX = 1.8, 6.5   -- Abhebetempo nach oben: darunter bleibt das Kart am Boden
  local LIFT_GLIDE = 3.6      -- ab hier wird der Flug lang genug fuer den Schirm
  local HOP_SINK = 12.0       -- Schwerkraft bei Huepfern ohne Schirm
  local GLIDE_SINK = 7.0      -- Sinkrate mit Schirm
  local GAP_ALT = 2.2         -- so hoch fliegen Computergegner ueber eine Luecke
  local AIR_FREE = 1.25       -- ohne Lenkhilfe darf man im Sprung mindestens so weit neben die Mitte geraten
  local RAMP_SPEED = 0.86     -- Tempo (Anteil der Hoechstgeschwindigkeit), ab dem gebaute Rampen weit tragen
  local PERFECT_BEFORE, PERFECT_AFTER = 0.22, 0.18   -- Zeitfenster fuer den perfekten Absprung (Sekunden)
  local PERFECT_BOOST = 1.5   -- Turbo bei der Landung (Sekunden)

  --- Sucht die Stellen zum Abheben in den Segmenten first..last: seg.crest = Knick der Steigung.
  --- Nicht vor Luecken, Tunneln und langen Kurven: dort wuerde man blind oder neben der Bahn landen.
  -- closed: Rundkurs, sonst zaehlen die Enden (Ein- und Ausfahrt einer Abkuerzung) nicht mit.
  local function markKinks(segs, first, last, closed)
    local n = last - first + 1
    local function at(i)
      if closed then return segs[(i - first) % n + first] end
      return segs[G.clamp(i, first, last)]
    end
    -- Steigung auf den naechsten KINK_SPAN Einheiten vor (dir = 1) oder hinter (dir = -1) Segment i
    local function slope(i, dir)
      local len, j = 0, i
      while len < KINK_SPAN do
        len = len + math.max(0.5, at((dir > 0) and j or j - 1).ds or 4.8)
        j = j + dir
      end
      return (at(j).wy - at(i).wy) / len * dir
    end
    local kink = {}
    for i = first, last do
      segs[i].crest = nil
      kink[i] = slope(i, -1) - slope(i, 1)
    end
    for i = first, last do
      local k = kink[i]
      local ok = k > KINK_MIN and (closed or (i > first + 2 and i < last - 6))
      local bend, reach = 0, G.clamp(math.ceil(k * 40), 5, 16)     -- je staerker der Knick, desto weiter der Flug
      for d = -6, 16 do
        local s = at(i + d)
        if math.abs(d) <= 6 and (kink[(i + d - first) % n + first] or 0) > k then ok = false end   -- nur die steilste Stelle zaehlt
        if d >= -2 and (s.gap or s.glide or s.launchBoost or s.jumpRamp or s.kicker or (s.tunnel or 0) > 0) then ok = false end
        if d >= 0 and d <= reach then bend = bend + math.abs(s.dYaw or 0) end
      end
      if ok and bend < 0.70 and not segs[i].coaster then segs[i].crest = k end
    end
  end

  --- Nach dem Streckenbau: Absprungstellen der Hauptstrecke und der Abkuerzungen ohne eigene Luecke suchen.
  function PHYS.markCrests()
    if not G.use3d then return end
    markKinks(G.segs, 1, G.NUM_SEGS, true)
    for _, rt in ipairs(G.ROUTES.list or {}) do
      if not rt.leap and not rt.pads then
        local lo, hi = rt.from, nil                    -- rt.segs ist wie die Hauptstrecke nummeriert
        while rt.segs[lo] == nil and lo < rt.to do lo = lo + 1 end
        hi = lo
        while rt.segs[hi + 1] do hi = hi + 1 end
        if hi - lo > 12 then markKinks(rt.segs, lo, hi, false) end
      end
    end
  end

  --- Abhebetempo nach oben, wenn ein Kart mit `speed` ueber Segment `sg` faehrt; nil = bleibt am Boden.
  function PHYS.crestLift(sg, speed)
    if not (sg and sg.crest) then return nil end
    local lift = speed * (sg.ds or 3.0) / G.SEG_LEN * sg.crest
    return lift >= LIFT_MIN and math.min(lift, LIFT_MAX) or nil
  end

  --- Perfekter Absprung: Funkeln und Ansage sofort, der Turbo kommt bei der Landung.
  local function perfectTakeOff()
    local pl = G.MP.localPlayer()
    if not pl or G.perfectJump then return end
    G.perfectJump = true
    G.jumpPressAt = nil
    G.driftHopArmed = 0
    G.trickCooldown = math.max(G.trickCooldown, 0.35)     -- derselbe Druck zaehlt nicht noch als Stunt-Trick
    G.airVy = G.airVy * 1.12
    pl.squashY = -0.20
    sfx.play("trick")
    G.spawnEmote(pl, "star", 0.9)
    G.showBubble("PERFEKTER ABSPRUNG!", 1.2, G.C.gold)
  end

  --- Kurz vor diesem Moment gedrueckt?
  local function pressedJustNow(now) return G.jumpPressAt ~= nil and now - G.jumpPressAt <= PERFECT_BEFORE end

  --- Merkt sich den Absprung und prueft, ob kurz vorher schon gedrueckt wurde.
  local function takeOff(now)
    G.takeOffAt, G.perfectJump = now, false
    if pressedJustNow(now) then perfectTakeOff() end
  end

  --- Je Physikschritt: Druck im Zeitfenster erkennen und nach der Landung den Turbo zuenden.
  -- airborne: das Kart ist noch in der Luft.
  local function stepPerfectJump(pl, pressed, airborne, now)
    if pressed then
      G.jumpPressAt = now
      if G.takeOffAt and now - G.takeOffAt <= PERFECT_AFTER then perfectTakeOff() end
    end
    if not G.perfectJump then return end
    if pl.spinTimer > 0 or pl.low then
      G.perfectJump = false
    elseif not airborne and now - G.takeOffAt > 0.25 then
      G.perfectJump = false
      pl.boostTimer = math.max(pl.boostTimer, PERFECT_BOOST)
      sfx.play("boost")
      G.showBubble("TURBO-LANDUNG!", 1.0, G.C.gold)
    end
  end

  --- Salto im Kart (r.flipAt = Beginn): wie weit das Kart gerade gedreht ist, 0 bis 2 pi, nil = gar nicht.
  PHYS.FLIP = 0.62
  function PHYS.flipAngle(r, now)
    local u = r.flipAt and (now - r.flipAt) / PHYS.FLIP or -1
    if u < 0 or u >= 1 then return nil end
    return (0.5 * u + 0.5 * u * u * (3 - 2 * u)) * 2 * math.pi
  end

  --- true kurz vor einer Stelle, an der das Kart gleich abhebt (die Drift-Taste heisst dann ABSPRUNG!).
  function PHYS.takeOffAhead(r)
    local tm = G.TRACKS[G.trackIdx]
    if r and tm and tm.canFlip and tm.canFlip(r) then return true end
    if not (G.use3d and r) or r.route or r.field or G.airAlt > 0.1 or G.gliderTimer > 0 then return false end
    local first = math.floor(r.z / G.SEG_LEN)
    for k = 1, math.ceil(r.speed * 0.45 / G.SEG_LEN) do
      local sg = G.segs[(first + k) % G.NUM_SEGS + 1]
      if sg.launchBoost or PHYS.crestLift(sg, r.speed)
         or (sg.jumpRamp and math.abs(r.x - sg.rampLane) < (sg.rampHalf or 0.38)) then return true end
    end
    return false
  end

  --- Abheben mit Tempo `vy` nach oben; bei weiten Fluegen mit Schirm, bis das Kart von allein aufsetzt.
  local function startShortFlight(vy, now)
    G.hopZ, G.hopVz = 0, 0
    G.airVy = math.max(G.airVy, vy)
    G.airAlt = math.max(G.airAlt, 0.18)
    G.shortGlide = true
    if vy >= LIFT_GLIDE then
      G.gliderTimer = math.max(G.gliderTimer, 2.4)
      G.gliderOpen = math.max(G.gliderOpen, 0.04)
      sfx.play("glider")
    else
      sfx.play("hop")
    end
    takeOff(now)
  end

  --- Wie hoch Kart r gerade fliegt: Flughoehe, Huepfer (G.hopZ), true = mit Schirm. Mitspieler melden es selbst.
  function PHYS.airOf(r)
    if r.isPlayer then return G.airAlt or 0, G.hopZ or 0, G.gliderTimer > 0 end
    if r.netAlt then return r.netAlt, r.netHopZ or 0, r.netSail end
    return (r.airVis or 0) + G.ROUTES.hopVis(r), 0, r.airSail and (r.airVis or 0) > 0.3
  end

  -- Zustand in der Luft und auf der Bahn als eine Zahl fuers WLAN
  local AIR = { sail = 1, low = 2, fall = 4, dive = 8, trick = 16, safe = 32, proof = 64, left = 128,
                field = 256, stray = 512 }      -- auf der freien Wiese; stray mal (Segment + 1) = gewerteter Fortschritt (core/meadow.lua)

  --- Was die anderen Geraete ueber Kart r wissen muessen: Hoehe ueber der Fahrbahn (negativ = darunter), Huepfer, Zustand.
  function PHYS.airReport(r)
    local alt, hop, sail = PHYS.airOf(r)
    if r.netAir then return alt, hop, r.netAir end                    -- Mitspieler: unveraendert weitergeben
    local s = (sail and AIR.sail or 0) + (r.blinkTimer > 0 and AIR.safe or 0)
    if not r.isPlayer then return alt, hop, s + ((r.aiDriftDir or 0) < 0 and AIR.left or 0) end
    if (G.fallTimer or 0) > 0 then alt, s = G.fallDropY or 0, s + AIR.fall
    elseif r.low then
      local x, y, z = G.evalTrack3D(r.z, r.x, r.route)
      local sg = G.ROUTES.segFor(r)
      alt, s = alt + G.VERGE.lift(sg, r.x, y, x, z, r.low) - G.VERGE.lift(sg, r.x, y, x, z), s + AIR.low
    end
    if G.SPLASH.busy() then alt, s = alt + G.SPLASH.dropY(), s + AIR.dive end
    if r.field then s = s + AIR.field + (r.strayZ and AIR.stray * (math.floor(r.strayZ / G.SEG_LEN) + 1) or 0) end
    return alt, hop, s + ((G.trickTimer or 0) > 0 and AIR.trick or 0) + (G.ROUTES.driftProof() and AIR.proof or 0) + (G.driftDir < 0 and AIR.left or 0)
  end

  --- Gegenstueck: uebernimmt Hoehe und Zustand auf das Kart eines anderen Geraets.
  function PHYS.takeAir(r, alt, s)
    local was = r.netAir or 0
    r.netAlt, r.netAir = alt, s
    r.field = s and s & AIR.field ~= 0 and (r.field or {}) or nil
    r.strayZ = s and s >= AIR.stray and (s // AIR.stray - 1) * G.SEG_LEN or nil
    if not s then r.netSail = nil return end
    r.netSail, r.netLow, r.netFall = s & AIR.sail ~= 0, s & AIR.low ~= 0, s & AIR.fall ~= 0
    r.netDir, r.driftProof = s & AIR.left ~= 0 and -1 or 1, s & AIR.proof ~= 0
    if s & AIR.safe ~= 0 then r.blinkTimer = math.max(r.blinkTimer, 0.12) end
    if s & ~was & AIR.dive ~= 0 then G.SPLASH.at(r, 1.25) end
    if s & ~was & AIR.trick ~= 0 then r.trickAt = game.time() end
  end

  --- Computergegner huepfen an denselben Stellen, dort ist es reine Optik (r.airVis = Hoehe, r.airSail = mit Schirm).
  --- Ueber Luecken steigen sie auf GAP_ALT und gleiten danach aus.
  local function stepVisualHop(r, sg, dt)
    if r.netAlt then return end
    if sg and sg.glide then
      local alt = r.airVis or 0
      r.airVis, r.airVisV, r.airSail = alt + (GAP_ALT - alt) * (1 - math.exp(-6 * dt)), 0, true
      return
    end
    if (r.airVis or 0) <= 0 and sg then
      local vy = PHYS.crestLift(sg, r.speed)
      if not vy and sg.jumpRamp and math.abs(r.x - sg.rampLane) < (sg.rampHalf or 0.38)
         and r.speed > G.SPEED_TIERS[G.speedTier].maxSpd * RAMP_SPEED then vy = sg.megaRamp and 6.2 or sg.rampLift or 4.5 end
      if vy then r.airVis, r.airVisV, r.airSail = 0.01, vy, vy >= LIFT_GLIDE end
    end
    if (r.airVis or 0) > 0 then
      r.airVisV = r.airVisV - (r.airSail and GLIDE_SINK or HOP_SINK) * dt
      r.airVis = math.max(0, r.airVis + r.airVisV * dt)
    end
  end

  function G.startDriftHop(src)
    if G.state ~= "race" then return end
    local pl = G.MP.localPlayer()
    if G.hopZ < 2 then
      G.hopVz = 310
      if pl then pl.squashY = -0.16 end
      sfx.play("hop")
    end
    G.driftHopArmed = 0.44
    G.driftHopAge = 0
    G.driftSource = src or "button"
  end

  -- Kuerzester Abstand zweier z-Positionen auf dem Rundkurs (auch ueber die Startlinie hinweg)
  function PHYS.zDist(a, b)
    local d = math.abs(a - b)
    if d > G.TRACK_LEN * 0.5 then d = G.TRACK_LEN - d end
    return d
  end

  -- Ladezeiten in Sekunden, gelten fuer Spieler und KI
  G.DRIFT_MINI, G.DRIFT_SUPER, G.DRIFT_ULTRA = 0.70, 1.60, 2.75
  G.DRAFT_TIME = 1.25

  -- Die drei Driftstufen: ab welcher Ladung, wie lange der Turbo haelt, Farbe und Text dazu.
  -- HUD, Funken und KI lesen alle aus dieser Tabelle. (Farbnamen, weil die Palette erst spaeter entsteht.)
  G.DRIFT_TIERS = {
    { at = G.DRIFT_MINI,  boost = 1.40, col = "orange", lbl = "TURBO!", msg = "MINI-TURBO!" },
    { at = G.DRIFT_SUPER, boost = 2.20, col = "gold",   lbl = "SUPER!", msg = "SUPER-DRIFT TURBO!" },
    { at = G.DRIFT_ULTRA, boost = 3.00, col = "pink",   lbl = "MIAU!!", msg = "MIAU-MAX-TURBO!!" },
  }

  --- Erreichte Driftstufe (0 = noch keine) und ihr Tabelleneintrag.
  function G.driftTier(charge)
    for i = #G.DRIFT_TIERS, 1, -1 do
      if charge >= G.DRIFT_TIERS[i].at then return i, G.DRIFT_TIERS[i] end
    end
    return 0, nil
  end

  --- Farbe der aktuellen Driftstufe des Spielers (Cyan, solange noch nichts geladen ist).
  function G.driftCol()
    local _, t = G.driftTier(G.driftCharge or 0)
    return t and G.C[t.col] or G.C.padCyan
  end

  --- Kart, in dessen Windschatten `r` gerade faehrt, oder nil.
  function PHYS.findDraft(r)
    for ri = 1, #G.racers do
      local other = G.racers[ri]
      if other ~= r and G.ROUTES.sameRoad(r, other) then
        local dz = (other.z - r.z + G.TRACK_LEN) % G.TRACK_LEN
        if dz > 45 and dz < 340 and math.abs(other.x - r.x) < 0.38 then return other end
      end
    end
    return nil
  end

  -- Neben der Bahn: Bremsung je Sekunde (Anteil der Hoechstgeschwindigkeit) gleich am Rand und weiter draussen
  local OFF_DRAG_EDGE, OFF_DRAG_DEEP = 0.22, 0.45
  local LOW_CAP = 0.62                          -- Mindesttempo auf dem Gelaende neben oder unter einer Rampe
  local OFF_QUIP = 2.5       -- nach so vielen Sekunden Schleichfahrt abseits kommt ein Spruch
  -- Lenkung im Drift (1 = voller Einschlag): von allein, beim Lenken in die Kurve dazu, beim Gegenlenken weniger
  local DRIFT_TURN, DRIFT_TIGHTEN, DRIFT_WIDEN = 0.52, 0.42, 0.32
  local DRIFT_REF_SPD = 2780 -- auf diese Klasse sind die drei Werte abgestimmt
  local DRIFT_STUCK = 0.35   -- so lange darf das Kart im Drift geradeaus rutschen, dann ist er vorbei
  local COAST_DECEL = 0.30   -- Ausrollen ohne Gas: Anteil der Hoechstgeschwindigkeit je Sekunde

  -- Hoerweite fuer Ereignisse anderer Karts: was weiter weg passiert, bleibt still
  local HEAR_DIST = 1500

  --- Spielt einen Effekt am Ort von Kart `r`: eigener Fahrer immer, andere nur in Hoerweite.
  function PHYS.playAt(name, r)
    if G.TVSOUND.placed(name, r) then return end
    local me = G.MP.localPlayer()
    if (not r) or r.isPlayer or (not me) or PHYS.zDist(r.z, me.z) < HEAR_DIST then sfx.play(name) end
  end

  --- true, wenn dieses Geraet ueber Kart `r` entscheidet (eigenes Kart, beim Host auch die KI).
  function PHYS.ownsRacer(r)
    if r.isPlayer or not G.MP.active then return true end
    return G.MP.role == "host" and not r.isRemote
  end

  --- Kart `r` wird getroffen und dreht sich, ausser Stern oder Schild schuetzen.
  -- `by`/`kind`/`item`: Startplatz des Taeters, Trefferart und genaues Item (nur fuer Anzeige und Ehrentitel, siehe core/fun.lua).
  -- Danach ist es SAFE_AFTER_HIT Sekunden lang unverwundbar: niemand wird aus dem Dreher heraus gleich wieder getroffen.
  local SAFE_AFTER_HIT = 0.3
  local function absorbOrSpin(r, spinDur, spdMul, quipTxt, col, by, kind, item)
    if r.starTimer > 0 or (r.safeTimer or 0) > 0 or G.WEAR.parked(r) then return false end
    if not PHYS.ownsRacer(r) then                 -- das Geraet dieses Fahrers entscheidet und meldet den Dreher (core/mp.lua)
      r.blinkTimer = math.max(r.blinkTimer, 0.5)
      return false
    end
    if r.shieldTimer and r.shieldTimer > 0 then
      r.shieldTimer = 0
      r.blinkTimer, r.safeTimer = 1.1, SAFE_AFTER_HIT
      r.squashY = 0.22
      PHYS.playAt("bump", r)
      if r.isPlayer then
        G.spawnEmote(r, "alert", 0.9)
        G.showBubble("Karton-Schild abgefangen!", 1.3, G.C.amber)
      end
      return false
    end
    spinDur = spinDur * G.MODS.perf(r).spin       -- robuste Karts fangen sich schneller
    r.spinTimer = G.SPIN.time(spinDur)
    r.speed = r.speed * spdMul
    r.safeTimer = spinDur + SAFE_AFTER_HIT        -- der Schutz bleibt gleich lang, auch wenn der Dreher kuerzer ist
    r.blinkTimer = math.max(1.6, r.safeTimer)
    r.squashY = 0.25
    G.spawnEmote(r, "dizzy", G.SPIN.dizzy(spinDur))
    if r.isPlayer then
      G.releaseDrift(false)
      G.camShake = math.max(G.camShake or 0, 0.28)
      if quipTxt then G.showBubble(quipTxt, 1.5, col or G.C.blue) end
    end
    G.FUN.onHit(r, by, kind, item)
    G.WEAR.hurt(r, "hit")
    return true
  end

  -- Pfuetzen, Schlagloecher und Wassernaepfe: wer langsam ist, holpert nur durch; wer schnell ist, dreht sich genau einmal
  local PUDDLE = {
    slow   = 0.30,    -- darunter (Anteil der Hoechstgeschwindigkeit der Klasse) gibt es keinen Dreher
    drag   = 0.85,    -- so viel Tempo bleibt beim langsamen Durchfahren
    half   = 0.36,    -- halbe Breite einer Pfuetze
    margin = 0.10,    -- erst so weit neben dem Rand gilt man als draussen (kein Flattern an der Kante)
  }

  --- Kart `r` beruehrt gerade eine Pfuetze zum ersten Mal: langsam genug, um nur durchzuholpern?
  -- Dann wird es einmal leicht gebremst (true). Sonst false, und der Aufrufer dreht es.
  function PUDDLE.wade(r, maxSpd, sound)
    if r.speed >= maxSpd * PUDDLE.slow then return false end
    if not PHYS.ownsRacer(r) then return true end    -- Tempo und Stauchen rechnet das Geraet dieses Fahrers
    r.speed = r.speed * PUDDLE.drag
    r.squashY = 0.16
    if r.isPlayer then
      G.camShake = math.max(G.camShake or 0, 0.10)
      sfx.play(sound)
    end
    return true
  end

  PHYS.trip = absorbOrSpin                      -- fuer Fallen, die eine Strecke selbst rechnet (Strecke 14)

  --- Streckenfaktor unter `o` (Kart, Geschoss oder Falle): Auf einer kuerzeren Route zaehlt jeder Meter mehr, bei der Ruine
  -- der Burg das 2,6-Fache. Tempo von Geschossen und Reichweiten in Streckeneinheiten immer damit malnehmen, sonst haengen
  -- die Karts das Geschoss dort ab und Hupe, Fallen und Welle reichen weniger Meter weit.
  local function throwRate(o)
    local s = G.ROUTES.segFor(o)
    return s and s.zMul or 1
  end
  PHYS.roadRate = throwRate

  --- Druckwelle um Kart `r` (Hupe, Chi-Stoss, Schnuller-Welle, Saug-Wirbel): trifft alle Karts im
  --- Umkreis und fegt Wurfgeschosse weg. Schild und Stern gelten fuer alle gleich; bei Karts,
  --- die ein anderes Geraet steuert, entscheidet dieses selbst (HIT-Paket).
  local function blastWave(r, rIdx, w)
    G.hornWaves[#G.hornWaves + 1] = { z = r.z, x = r.x, life = w.life, maxLife = w.life, col = w.col, route = r.route }
    local hits, rate = 0, throwRate(r)
    for j = 1, #G.racers do
      local other = G.racers[j]
      if j ~= rIdx and w.range and G.ROUTES.sameRoad(r, other) and PHYS.zDist(other.z, r.z) < w.range * rate
         and math.abs(other.x - r.x) < w.halfW and other.starTimer <= 0 then
        hits = hits + 1
        if PHYS.ownsRacer(other) then
          absorbOrSpin(other, w.spin, w.spdMul, w.msg, G.C.pink, rIdx, "wave", w.item)
        else
          G.MP.sendHit(j, rIdx, w.item)
        end
      end
    end
    for yi = #G.yarns, 1, -1 do
      if PHYS.zDist(G.yarns[yi].z, r.z) < w.sweep * rate then table.remove(G.yarns, yi) end
    end
    return hits
  end

  --- Treffer aus dem Netzwerk auf ein Kart, ueber das dieses Geraet entscheidet. item = womit, "star" = gerammt.
  function PHYS.applyNetHit(r, srcSlot, item)
    if r.spinTimer > 0 or r.blinkTimer > 0 then return end  -- schon (lokal) getroffen
    if absorbOrSpin(r, 1.4, 0.4, "Getroffen!", G.C.pink, srcSlot, item == "star" and "ram" or "wave", item) then PHYS.playAt("spin", r) end
  end

  --- true, wenn Kart `r` gerade hoch genug huepft oder fliegt, dass es ueber Bodendinge hinwegkommt.
  function PHYS.isAloft(r)
    if r.isPlayer then return (G.hopZ or 0) >= 20 or (G.airAlt or 0) > 1.2 end
    return r.isRemote and ((r.netHopZ or 0) >= 20 or (r.netAlt or 0) > 1.2)
  end

  --- Wurfgeschoss `y` erreicht Kart `r` in der Luft: es rollt drunter durch und verfolgt niemanden mehr.
  local function jumpedOver(y, r)
    if y.missed == r then return true end
    if not PHYS.isAloft(r) then return false end
    y.missed, y.target = r, nil
    y.life = math.min(y.life, 1.6)
    if r.isPlayer then
      G.spawnEmote(r, "cheer", 0.9)
      G.showBubble("DRUEBERGEHUEPFT!", 1.2, G.C.green)
    end
    return true
  end

  local BUMP_SEP   = 2.6   -- wie schnell ueberlappende Karts auseinandergleiten (Bahnbreiten je Sekunde)
  local BUMP_KICK  = 0.95  -- seitlicher Schubs bei gleichem Gewicht
  local BUMP_DECAY = 5.5   -- wie schnell der Schubs ausrollt

  --- Zwei Karts beruehren sich: schwere schieben leichte weg, der Hintere gibt Schwung an den Vorderen ab.
  -- Jedes Geraet aendert nur Karts, ueber die es selbst entscheidet; das andere rechnet seine Haelfte.
  local function bumpKarts(a, b, dt)
    local side = (a.x < b.x) and -1 or 1
    local ma, mb = G.MODS.perf(a).weight, G.MODS.perf(b).weight
    local sa, sb = mb / (ma + mb), ma / (ma + mb)      -- Anteil am Rueckstoss: der Leichtere bekommt mehr
    local ownA, ownB = PHYS.ownsRacer(a), PHYS.ownsRacer(b)
    -- 1) weich trennen, unabhaengig von der Bildrate
    if ownA then a.x = a.x + side * BUMP_SEP * 2 * sa * dt end
    if ownB then b.x = b.x - side * BUMP_SEP * 2 * sb * dt end
    -- 2) einmaliger Stoss je Beruehrung
    if (a.bumpCd or 0) > 0 and (b.bumpCd or 0) > 0 then return end
    a.bumpCd, b.bumpCd = 0.35, 0.35
    G.FUN.onBump(a, b)
    local against = G.FREE.back(a) ~= G.FREE.back(b)      -- frontal: Die Tempi zaehlen gegeneinander
    local rel = G.FREE.along(a) - G.FREE.along(b)
    local hard = G.clamp(math.abs(rel) / (G.SPEED_TIERS[G.speedTier].maxSpd * 0.30), 0, 1)
    local kick = BUMP_KICK * (0.7 + 0.8 * hard)
    G.WEAR.hurt(a, "bump", hard)
    G.WEAR.hurt(b, "bump", hard)
    if ownA then
      a.bumpVx = side * kick * 2 * sa
      a.speed = math.max(0, a.speed - (against and math.abs(rel) or G.FREE.back(a) and -rel or rel) * 0.45 * sa)
      a.squashY = 0.06 + 0.08 * hard
    end
    if ownB then
      b.bumpVx = -side * kick * 2 * sb
      b.speed = math.max(0, b.speed + (against and -math.abs(rel) or G.FREE.back(b) and -rel or rel) * 0.45 * sb)
      b.squashY = 0.06 + 0.08 * hard
    end
    if a.isPlayer or b.isPlayer then
      sfx.play("bump")
      G.camShake = math.max(G.camShake or 0, 0.06 + 0.12 * hard)
      G.spawnEmote(a.isPlayer and b or a, "alert", 0.7)
    end
  end

  --- Laesst den seitlichen Schubs eines Remplers ausrollen; Waende halten das Kart auf.
  local function slideFromBump(r, dt)
    if (r.bumpCd or 0) > 0 then r.bumpCd = r.bumpCd - dt end
    local vx = r.bumpVx or 0
    if vx == 0 then return end
    local sg = G.ROUTES.segFor(r)
    local lo = (sg and type(sg.wallL) == "number") and (0.06 - sg.wallL) or -1.18
    local hi = (sg and type(sg.wallR) == "number") and (sg.wallR - 0.06) or 1.18
    lo, hi = math.min(lo, r.x), math.max(hi, r.x)      -- wer schon weiter draussen faehrt, bleibt dort
    local nx = r.x + vx * dt
    if (vx < 0 and nx < lo) or (vx > 0 and nx > hi) then
      r.bumpVx = 0                                      -- ein Rempler wirft niemanden von der Strecke
    else
      r.x = nx
      r.bumpVx = (math.abs(vx) < 0.03) and 0 or vx * math.exp(-BUMP_DECAY * dt)
    end
  end

  --- Schiebt ein Kart um dx Bahnbreiten zur Seite. Es rutscht dorthin, statt auf einen Schlag dort zu stehen.
  function PHYS.push(r, dx)
    if PHYS.ownsRacer(r) then r.bumpVx = (r.bumpVx or 0) + dx * BUMP_DECAY end
  end

  -- Item-Chancen (in Prozent) nach Rueckstand auf die Spitze. Entscheidend ist der Abstand, nicht der
  -- Platz: Wer als Fuenfter in einem dichten Pulk faehrt, braucht keinen Stern.
  local ITEM_TABLE = {
    { maxGap = 0,         { "napf", 32 }, { "shield", 28 }, { "boost", 22 }, { "horn", 18 } },   -- Fuehrender
    { maxGap = 3,         { "yarn", 18 }, { "lasso", 12 }, { "boost", 18 }, { "horn", 18 }, { "shield", 18 }, { "napf", 12 }, { "star", 4 } },
    { maxGap = 8,         { "boost", 24 }, { "yarn", 17 }, { "lasso", 13 }, { "star", 17 }, { "horn", 16 }, { "shield", 13 } },
    { maxGap = math.huge, { "star", 40 }, { "boost", 34 }, { "yarn", 16 }, { "horn", 10 } },     -- weit abgeschlagen
  }

  local function pickByGap(r)
    local leadZ = r.totalZ or 0
    for _, o in ipairs(G.racers) do leadZ = math.max(leadZ, o.totalZ or 0) end
    local gap = (r.rank == 1) and 0 or math.max(0.01, (leadZ - (r.totalZ or 0)) / G.SPEED_TIERS[G.speedTier].maxSpd)
    local row = 1
    while gap > ITEM_TABLE[row].maxGap do row = row + 1 end
    local roll = math.random(1, 100)
    for _, e in ipairs(ITEM_TABLE[row]) do
      roll = roll - e[2]
      if roll <= 0 then return e[1] end
    end
    return "boost"
  end

  function PHYS.giveRandomItem(r)
    if r.isPlayer and G.PROG and (G.PROG.devForceItem or 0) > 0 and G.PROG.DEV_ITEM_IDS then
      local fid = G.PROG.DEV_ITEM_IDS[G.PROG.devForceItem]
      if fid then r.item = fid; return end
    end
    local drvDef = r.drv and G.DRIVERS[r.drv]
    local dId = drvDef and drvDef.id or ""
    local roll = math.random(1, 100)
    -- Exklusive Spezialitems je Fahrer!
    if dId == "girl" and roll <= 44 then
      r.item = (roll <= 22) and "chi_wave" or "book_turbo"
      return
    elseif dId == "boy" and roll <= 44 then
      r.item = (roll <= 22) and "brick_trap" or "soccer_shot"
      return
    elseif dId == "baby" and roll <= 44 then
      r.item = (roll <= 22) and "paci_wave" or "bottle_boost"
      return
    elseif dId == "lola" and roll <= 36 then
      r.item = "catnip_rush"; return
    elseif dId == "snuggles" and roll <= 36 then
      r.item = "fluff_shield"; return
    elseif dId == "fox" and roll <= 36 then
      r.item = "fake_box"; return
    elseif dId == "duck" and roll <= 36 then
      r.item = "storm_cloud"; return
    elseif dId == "orange" and roll <= 36 then
      r.item = "lasagna_turbo"; return
    elseif dId == "dobby" and roll <= 36 then
      r.item = "suck_vortex"; return
    elseif dId == "peng_m" and roll <= 36 then
      r.item = "ice_trail"; return
    elseif dId == "peng_f" and roll <= 36 then
      r.item = "snow_burst"; return
    elseif dId == "owl" and roll <= 36 then              -- viel Wissen, viel Krach
      r.item = (roll <= 18) and "book_turbo" or "storm_cloud"
      return
    elseif dId == "unicorn" and roll <= 36 then          -- Vorlesestunde, danach Bauecke
      r.item = (roll <= 18) and "book_turbo" or "brick_trap"
      return
    elseif dId == "ferret" and roll <= 36 then           -- Stroemung ist sein Fach, und immer flauschig
      r.item = (roll <= 18) and "suck_vortex" or "fluff_shield"
      return
    end
    r.item = G.BEACH.pick(r) or pickByGap(r)
  end

  --- Fahrbahn eines Zielsuchers: die des Ziels, sobald sie dort beginnt. Ist das Ziel schon hinter der Muendung, bleibt er
  -- bis dahin auf seiner eigenen, statt unsichtbar auf die Hauptstrecke zu springen.
  local function chaseRoad(y, tgt)
    local rt, own = G.ROUTES.at(tgt.route, y.z), y.route
    if rt then return rt end
    return own and G.ROUTES.at(own, tgt.z) ~= own and own or nil
  end

  --- Leichte Zielhilfe fuer den Fussball: Querversatz je Sekunde, mit dem er beim naechsten Kart
  --- in Reichweite ankommt. nil, wenn vorn niemand ist (dann entscheidet der Lenkausschlag).
  function PHYS.aimShot(r, rIdx)
    local best, bestDz = nil, 2600
    for i, o in ipairs(G.racers) do
      local dz = (o.z - r.z + G.TRACK_LEN) % G.TRACK_LEN
      if i ~= rIdx and dz > 60 and dz < bestDz then best, bestDz = o, dz end
    end
    if not best then return nil end
    local closing = math.max(1500, G.SPEED_TIERS[G.speedTier].yarnSpd * 1.10 - best.speed) * throwRate(r)
    return G.clamp((best.x - r.x) * closing / bestDz, -1.15, 1.15)
  end

  function PHYS.useRacerItem(r, rIdx)
    if r and (G.WEAR.parked(r) or G.LASSO.tapFree(r)) then return end      -- repariert gerade oder steckt in der Wollkugel
    if not r or not r.item or r.rouletteTimer > 0 or G.state ~= "race" then return end
    local it = r.item
    r.item = nil
    local isPl = r.isPlayer
    local behind = G.FREE.back(r) and -1 or 1      -- hinter dem Kart: wer falsch herum faehrt, laesst Fallen auf der anderen Seite fallen
    local function play(name) PHYS.playAt(name, r) end
    -- Wurf-Items und Fallen meldet das Geraet, das dieses Kart steuert (der Host also auch fuer die KI)
    local function sync(kind, z, x, tgt, vx)
      if G.MP.active and PHYS.ownsRacer(r) then G.MP.sendItem(kind, z, x, tgt or 0, rIdx, vx) end
    end

    if it == "boost" then
      r.boostTimer = math.max(r.boostTimer, 3.10)
      r.squashY = -0.18
      play("boost")
      if isPl then
        G.spawnEmote(r, "star", 1.1)
        local bTxt = G.trackQuip(r.drv, "boost", (G.trackIdx == 1) and G.getQuip(r.drv, "boost") or G.TRACKS[G.trackIdx].boostTxt)
        G.showBubble(bTxt, 1.5, G.C.blue)
      end
    elseif it == "star" then
      r.starTimer = 6.0
      r.squashY = -0.20
      play("boost")
      if isPl then
        G.spawnEmote(r, "cheer", 1.3)
        G.showBubble(G.getQuip(r.drv, "star"), 1.7, G.C.gold)
      end
    elseif it == "shield" then
      r.shieldTimer = 14.0
      r.squashY = -0.14
      play("shield")
      if isPl then
        G.spawnEmote(r, "cheer", 1.1)
        G.showBubble("SUPER-KARTON-SCHILD! (1x Schutz)", 1.6, G.C.amber)
      end
    elseif it == "horn" then
      play("horn")
      local hits = blastWave(r, rIdx, { item = "horn", life = 0.45, range = 750, halfW = 1.35, spin = 1.25, spdMul = 0.45, sweep = 650, msg = "MIAU!! Weggehupt!" })
      if isPl and G.PROG then
        for _ = 1, hits do G.PROG.onHornHit() end
      end
      if isPl then
        G.camShake = math.max(G.camShake or 0, 0.22)
        G.spawnEmote(r, "star", 1.0)
        G.showBubble((hits > 0) and "MIAU-HUPE!! ALLE WEGGEBLAST!" or "MIAU-HUPE!! KNALLER!", 1.5, G.C.gold)
      end
    elseif it == "napf" then
      local tz = (r.z - 140 * behind * throwRate(r) + G.TRACK_LEN) % G.TRACK_LEN
      local tx = G.clamp(r.x, -0.85, 0.85)
      G.traps[#G.traps + 1] = { z = tz, x = tx, owner = rIdx, life = 18.0, route = G.ROUTES.at(r.route, tz) }
      sync("napf", tz, tx, 0)
      if isPl then
        play("hop")
        G.showBubble("Trockenfutter? Iiih!", 1.5, G.C.orange)
      end
    elseif it == "yarn" then
      local bestIdx, bestDist = nil, 1e9
      for i = 1, #G.racers do
        if i ~= rIdx then
          local dz = (G.racers[i].z - r.z + G.TRACK_LEN) % G.TRACK_LEN
          if dz > 40 and dz < 16000 and dz < bestDist then
            bestDist = dz
            bestIdx = i
          end
        end
      end
      local yz = (r.z + 110) % G.TRACK_LEN
      G.yarns[#G.yarns + 1] = { z = yz, x = r.x, target = bestIdx, owner = rIdx, life = 5.5, route = G.ROUTES.at(r.route, yz) }
      sync("yarn", yz, r.x, bestIdx or 0)
      if isPl then
        play("homing_launch")
        G.showBubble("Wollknaeuel los!", 1.3, G.C.pink)
      elseif bestIdx == G.MP.localSlot() then
        sfx.play("homing_warn")
      end
    elseif it == "chi_wave" then
      r.boostTimer = math.max(r.boostTimer, 1.35)
      r.squashY = -0.18
      play("horn")
      blastWave(r, rIdx, { item = "chi_wave", life = 0.50, col = G.C.gold, range = 900, halfW = 1.55, spin = 1.25, spdMul = 0.45, sweep = 750, msg = "HIIA! Chi-Stoss erwischt!" })
      if isPl then
        G.camShake = math.max(G.camShake or 0, 0.22)
        G.spawnEmote(r, "star", 1.2)
        G.showBubble("KUNG-FU CHI-STOSS!! HIIA!", 1.6, G.C.gold)
      end
    elseif it == "book_turbo" then
      r.boostTimer = math.max(r.boostTimer, 3.60)
      r.offroadImmTimer = math.max(r.offroadImmTimer or 0, 4.20)
      r.squashY = -0.18
      play("boost")
      if isPl then
        G.spawnEmote(r, "cheer", 1.3)
        G.showBubble("ABKUERZUNG NACHGELESEN! +TURBO", 1.7, G.C.padCyan)
      end
    elseif it == "brick_trap" then
      local tz = (r.z - 145 * behind * throwRate(r) + G.TRACK_LEN) % G.TRACK_LEN
      local tx = G.clamp(r.x, -0.82, 0.82)
      G.traps[#G.traps + 1] = { z = tz, x = tx, owner = rIdx, life = 22.0, kind = "bricks", route = G.ROUTES.at(r.route, tz) }
      r.boostTimer = math.max(r.boostTimer, 1.40)   -- schnell weg vom Tatort
      sync("bricks", tz, tx, 0)
      if isPl then
        play("hop")
        G.showBubble("Klemmbausteine gelegt! Autsch!", 1.6, G.C.red)
      end
    elseif it == "soccer_shot" then
      local yz = (r.z + 115) % G.TRACK_LEN
      local vx = PHYS.aimShot(r, rIdx) or (r.steerVis or 0) * 1.15
      if math.abs(vx) < 0.25 then vx = (r.x > 0) and -0.25 or 0.25 end
      G.yarns[#G.yarns + 1] = { z = yz, x = r.x, vx = vx, kind = "soccer", owner = rIdx, life = 5.2, route = G.ROUTES.at(r.route, yz) }
      r.boostTimer = math.max(r.boostTimer, 1.60)   -- Anlauf
      sync("soccer", yz, r.x, 0, vx)
      if isPl then
        play("stomp")
        G.showBubble("BAMBINI-SUPERSCHUSS!!", 1.5, G.C.green)
      end
    elseif it == "paci_wave" then
      r.shieldTimer = math.max(r.shieldTimer or 0, 5.0)
      play("shield")
      blastWave(r, rIdx, { item = "paci_wave", life = 0.48, col = G.C.padCyan, range = 750, halfW = 1.35, spin = 1.15, spdMul = 0.50, sweep = 680, msg = "PLOP! Schnuller-Alarm!" })
      if isPl then
        G.spawnEmote(r, "cheer", 1.2)
        G.showBubble("SCHNULLER-WELLE! PLOP!", 1.6, G.C.purple)
      end
    elseif it == "bottle_boost" then
      r.boostTimer = math.max(r.boostTimer, 3.60)
      r.squashY = -0.20
      play("boost")
      if isPl then
        G.spawnEmote(r, "star", 1.3)
        G.showBubble("BREI-FLAESCHCHEN-TURBO!! DADA!", 1.6, G.C.pink)
      end
    elseif it == "catnip_rush" then
      r.boostTimer = math.max(r.boostTimer, 3.50)
      r.offroadImmTimer = math.max(r.offroadImmTimer or 0, 3.50)
      r.squashY = -0.22
      -- ohne range: fegt nur Wurfgeschosse weg, trifft keine Karts
      blastWave(r, rIdx, { life = 0.50, col = G.C.pink, sweep = 700 })
      play("boost")
      if isPl then
        G.spawnEmote(r, "star", 1.4)
        G.showBubble("KATZENMINZE-RAUSCH!! MIAU-TURBO!", 1.7, G.C.pink)
      end
    elseif it == "fluff_shield" then
      r.shieldTimer = math.max(r.shieldTimer or 0, 10.0)
      r.boostTimer = math.max(r.boostTimer, 1.20)
      r.squashY = -0.18
      play("shield")
      if isPl then
        G.spawnEmote(r, "cheer", 1.4)
        G.showBubble("FLAUSCH-SCHILD!! UNSTOPPBAR!", 1.7, G.C.padCyan)
      end
    elseif it == "fake_box" then
      local tz = (r.z - 140 * throwRate(r) + G.TRACK_LEN) % G.TRACK_LEN
      local tx = G.clamp(r.x, -0.82, 0.82)
      G.traps[#G.traps + 1] = { z = tz, x = tx, owner = rIdx, life = 26.0, kind = "fake_box", route = G.ROUTES.at(r.route, tz) }
      sync("fake_box", tz, tx, 0)
      if isPl then
        play("hop")
        G.showBubble("Fuchs-Koederbox gelegt! Hehe!", 1.6, G.C.orange)
      end
    elseif it == "storm_cloud" then
      local leadIdx, leadZ = nil, -1e9
      for i = 1, #G.racers do
        if i ~= rIdx and (G.racers[i].totalZ or 0) > leadZ then
          leadZ = G.racers[i].totalZ or 0
          leadIdx = i
        end
      end
      if (not leadIdx) or (r.rank == 1) then
        r.boostTimer = math.max(r.boostTimer, 2.80)
        r.squashY = -0.20
        play("boost")
        if isPl then
          G.spawnEmote(r, "star", 1.3)
          G.showBubble("KAISER-ENTEN-TURBO!! QUAK!", 1.6, G.C.gold)
        end
      else
        G.stormCloudFx[#G.stormCloudFx + 1] = { target = leadIdx, timer = 1.45, zapped = false, owner = rIdx }
        sync("storm", 0, 0, leadIdx)
        if isPl then
          play("homing_launch")
          G.spawnEmote(r, "cheer", 1.2)
          G.showBubble("GEWITTERWOLKE AUF PLATZ 1!!", 1.7, G.C.gold)
        elseif leadIdx == G.MP.localSlot() then
          sfx.play("homing_warn")
        end
      end
    elseif it == "lasagna_turbo" then
      r.boostTimer = math.max(r.boostTimer, 2.80)
      r.shieldTimer = math.max(r.shieldTimer or 0, 3.0)
      r.squashY = -0.22
      play("boost")
      if isPl then
        G.spawnEmote(r, "star", 1.4)
        G.showBubble("LASAGNE-POWER!! PLATZ DA!", 1.7, G.C.orange)
      end
    elseif it == "suck_vortex" then
      r.boostTimer = math.max(r.boostTimer, 1.80)
      play("horn")
      blastWave(r, rIdx, { item = "suck_vortex", life = 0.55, col = G.C.padCyan, range = 900, halfW = 1.55, spin = 1.25, spdMul = 0.48, sweep = 750, msg = "WUUUSCH! Eingesaugt!" })
      if isPl then
        G.camShake = math.max(G.camShake or 0, 0.22)
        G.spawnEmote(r, "star", 1.2)
        G.showBubble("SAUG-WIRBEL!! WUUUSCH!", 1.6, G.C.padCyan)
      end
    elseif it == "ice_trail" then
      local offs = { { 120, -0.22 }, { 260, 0.30 } }
      for _, o in ipairs(offs) do
        local tz = (r.z - o[1] * throwRate(r) + G.TRACK_LEN) % G.TRACK_LEN
        local tx = G.clamp(r.x + o[2], -0.84, 0.84)
        G.traps[#G.traps + 1] = { z = tz, x = tx, owner = rIdx, life = 20.0, kind = "ice_patch", route = G.ROUTES.at(r.route, tz) }
        sync("ice_patch", tz, tx, 0)
      end
      r.boostTimer = math.max(r.boostTimer, 1.55)
      if isPl then
        play("splash")
        G.showBubble("MUAY-THAI-EISSPUR!! RUTSCH!", 1.6, G.C.padCyan)
      end
    elseif it == "snow_burst" then
      local bestIdx, bestDist = nil, 1e9
      for i = 1, #G.racers do
        if i ~= rIdx then
          local dz = (G.racers[i].z - r.z + G.TRACK_LEN) % G.TRACK_LEN
          if dz > 40 and dz < 16000 and dz < bestDist then
            bestDist = dz
            bestIdx = i
          end
        end
      end
      local yz = (r.z + 115) % G.TRACK_LEN
      G.yarns[#G.yarns + 1] = { z = yz, x = r.x, target = bestIdx, owner = rIdx, kind = "snowball", life = 5.2, route = G.ROUTES.at(r.route, yz) }
      sync("snowball", yz, r.x, bestIdx or 0)
      if isPl then
        play("homing_launch")
        G.showBubble("SCHNEESTURM-SCHUSS!! BRRR!", 1.5, G.C.padCyan)
      elseif bestIdx == G.MP.localSlot() then
        sfx.play("homing_warn")
      end
    else
      if it == "lasso" then G.LASSO.use(r, rIdx, sync, play) else G.BEACH.use(it, r, rIdx, sync, play) end
    end
  end

  -- Was eine Falle anrichtet: halbe Breite, Reichweite, Spruch, Farbe, Drehzeit, Resttempo, Klang
  local TRAPS = {
    napf      = { 0.34, 95,  "Iiih, Trockenfutter!",             "orange",  1.35, 0.42, "spin" },
    bricks    = { 0.60, 115, "AUA! AUF EINEN BAUSTEIN GETRETEN!", "red",     1.65, 0.34, "spin" },
    fake_box  = { 0.44, 115, "REINGEFALLEN! FUCHS-TRICK!",        "orange",  1.55, 0.36, "spin" },
    ice_patch = { 0.46, 115, "UII! PINGUIN-EISGLATTEIS!",         "padCyan", 1.30, 0.42, "splash" },
    crab      = { 0.36, 100, "ZWICK! KNEIF-KRABBE AM REIFEN!",    "red",     1.40, 0.40, "spin" },
  }

  -- Item, aus dem die Falle stammt (Symbol in der Anzeige "wer hat wen erwischt")
  TRAPS.ITEM = { napf = "napf", bricks = "brick_trap", fake_box = "fake_box", ice_patch = "ice_trail", crab = "crab_trap" }

  local END_RAMP_FRAC = 0.89

  -- 3-Zonen-Beschleunigung:
  -- Zone 1 (0..72%): knackiger Antritt (1.28 -> 0.72) fuer direktes Fahrgefuehl
  -- Zone 2 (72..89%): sportlicher Durchzug (0.72 -> 0.16)
  -- Zone 3 (89..100%): langer asymptotischer Endspurt (0.16 -> 0.022), damit Vmax nicht abrupt brummt
  function G.calcDragMul(sfc)
    if sfc < 0.72 then
      local u = G.clamp(sfc / 0.72, 0.0, 1.0)
      return 1.28 - 0.56 * (u * math.sqrt(u))
    elseif sfc < END_RAMP_FRAC then
      local u = (sfc - 0.72) / (END_RAMP_FRAC - 0.72)
      local rem = 1.0 - u
      return 0.16 + 0.56 * (rem * math.sqrt(rem))
    else
      local v = G.clamp((sfc - END_RAMP_FRAC) / (1.0 - END_RAMP_FRAC), 0.0, 1.0)
      local rem = 1.0 - v
      return 0.022 + 0.138 * (rem * rem)
    end
  end

  --- Laedt den Motorklang `k` (MODS.bank), falls er noch fehlt.
  function G.ensureEngineSamples(k)
    if not (sfx and sfx.load_wav and sfx.set_engine_sample) then return end
    G.engSamplesLoaded = G.engSamplesLoaded or {}
    if G.engSamplesLoaded[k] then return end
    G.QUACK.load(k)
    -- Exact proportional baseRpms = renderedRpm / maxRpm (eliminates crossfade pitch jumps!)
    local BASE_RPM_MAP = {
      [1] = { 0.360, 0.680, 0.848, 1.000 }, -- F1 V10 (Cockpit-Aufnahme): 6480 / 12240 / 15265 / 18000 RPM
      [2] = { 0.496, 0.745, 0.892, 1.000 }, -- 6-Zyl GT (Aufnahme): 4201 / 6319 / 7560 / 8476 RPM
      [3] = { 0.579, 0.709, 0.882, 1.000 }, -- Karton-Racer 50cc Schalt-Moped (Aufnahme): 58.8 / 72.0 / 89.5 / 101.5 Hz
      [4] = { 0.486, 0.845, 0.927, 1.000 }, -- V8 Buggy (Aufnahme): 118.4 / 205.9 / 225.9 / 243.7 Hz
      [5] = { 0.420, 0.680, 0.860, 1.000 }, -- Turbo-Gokart (125cc 2-Takt aus eng_k3)
      [6] = { 0.420, 0.680, 0.860, 1.000 }, -- Lachs-Wagen (Rollen + Korb + E-Motor)
      [7] = { 0.420, 0.680, 0.860, 1.000 }, -- Saug-Jet (Staubsauger-Turbine + Luftstrom)
      [8] = { 0.420, 0.680, 0.860, 1.000 }, -- Kufen-Express (Schnee-Kufen + Gloeckchen)
      [9] = { 0.420, 0.680, 0.860, 1.000 }, -- Traum-Rakete (Duesen-Grollen + Jet-Turbine)
      [10] = { 0.420, 0.680, 0.860, 1.000 }, -- Kaiserwanne (gehaltenes Enten-"aaaa", core/quack.lua, tools/build_duck_tub_sounds.py)
      [11] = { 0.420, 0.680, 0.860, 1.000 }, -- Moewenschreck (Aussenborder, tools/build_speedboat_sounds.py)
    }
    local rpms = BASE_RPM_MAP[k] or BASE_RPM_MAP[1]
    local suffixes = { "low", "mid", "high", "red" }
    local loaded = 0
    for b = 1, 4 do
      local path = string.format("audio/eng_k%d_%s.wav", k, suffixes[b])
      local wid = sfx.load_wav(path)
      if wid then
        sfx.set_engine_sample(k, b, wid, rpms[b])
        loaded = loaded + 1
      end
    end
    G.engSamplesLoaded[k] = (loaded > 0)
  end

  --- Gemischte Liste aller Fahrer, die nicht in `used` (Menge) stehen.
  function G.shuffledDrivers(used)
    local pool = {}
    for d = 1, #G.DRIVERS do
      if not used[d] then pool[#pool + 1] = d end
    end
    for i = #pool, 2, -1 do
      local j = math.random(1, i)
      pool[i], pool[j] = pool[j], pool[i]
    end
    G.COUPLE.join(used, pool)
    return pool
  end

  --- Startfeld im Einzelspieler: eigener Fahrer plus fuenf ausgeloste Gegner.
  function G.drawRoster()
    local roster = { G.selDriver }
    local pool = G.shuffledDrivers({ [G.selDriver] = true })
    for i = 1, math.min(5, #pool) do roster[#roster + 1] = pool[i] end
    return roster
  end

  --- Schreibt Sieg und Missionen genau einmal je Rennen gut (Einzelspieler und WLAN).
  function PHYS.creditRace(pl)
    if G.raceCredited or not (pl and pl.finished) then return end
    G.raceCredited = true
    if G.PROG then G.PROG.onRaceFinish(pl) end
  end

  --- Cup-Rennen werten (Einzelspieler) und den Punktestand zeigen. order = Karts in Zielreihenfolge
  function PHYS.finishCupRace(order)
    local pl = G.MP.localPlayer()
    G.spawnConfetti()
    for rk, sr in ipairs(order) do
      local pts = G.GP_POINTS[rk] or 1
      G.gpTotals[sr.drv] = (G.gpTotals[sr.drv] or 0) + pts
      G.gpLastPts[sr.drv] = pts; G.gpLastRank[sr.drv] = rk
    end
    G.sortGpStandingsOrder()
    G.saveCupProgress()
    G.state = "gp_standings"
    G.MP.endFocus = 1
    sfx.play(pl.rank <= 3 and "victory" or "clear")
    game.set_hud(string.format("%s %d/%d beendet · %d. Platz!", G.gpCupName or "Cup", G.gpRaceIdx, G.getActiveGpCount(), pl.rank))
  end

  -- Zwei versetzte Reihen wie im Rennsport. Abstand zweier Startplaetze entlang der Strecke; Karts rempeln unter 95
  local GRID_STEP = 170

  --- Neues Kart auf Startplatz `place` (1 = ganz vorn).
  local function newRacer(slot, drv, kartIdx, place, skill)
    local lane = ((place % 2) == 0) and -0.42 or 0.42
    local z = (6 - place) * GRID_STEP
    return {
      drv = drv, kartSlot = slot, kartIdx = kartIdx, isPlayer = false, isRemote = false,
      z = z, x = lane, relYaw = 0, speed = 0, steerVis = 0, targetLane = lane * 0.7,
      skill = skill, lap = 1, finished = false, finishTime = 0,
      item = nil, spinTimer = 0, boostTimer = 0, starTimer = 0, shieldTimer = 0,
      stallTimer = 0, blinkTimer = 0, rouletteTimer = 0, draftTimer = 0,
      wallSparkTimer = 0, wallSparkSide = 0, squashY = 0,
      rank = place, totalZ = z,
    }
  end

  --- Sprung misslungen: der eigene Fahrer steht wieder vor der Rampe. jz = Eintrag aus R3H.jumps
  local function backToJump(r, jz)
    r.z, r.x, r.relYaw, r.low = (jz.respawnSeg - 1) * G.SEG_LEN, 0.0, 0.0, nil
    r.speed = G.SPEED_TIERS[G.speedTier].maxSpd * 0.48
    r.blinkTimer, r.stallTimer = 1.1, 0
    G.gliderTimer = 0; G.hopZ, G.hopVz = 0, 0
    G.airAlt, G.airVy, G.airPitch, G.airRoll, G.gliderOpen = 0, 0, 0, 0, 0
    G.balGlide, G.balFlight = false, nil
    G.R3H.airJumpId = nil
    G.cam3dReady = false
    G.releaseDrift(false)
    sfx.play("spin")
    G.showBubble(jz.missTxt, 1.8, G.C.orange)
  end

  --- Neben oder unter einem Sprung ins Wasser geraten: Platsch, danach zurueck vor diese Rampe.
  --- Ist kein Sprung in der Naehe, geht es an Ort und Stelle weiter.
  function PHYS.splashAtJump(r)
    local jz
    for k = 0, 40 do
      local s = G.segs[(math.floor(r.z / G.SEG_LEN) + k) % G.NUM_SEGS + 1]
      if s.jumpId then jz = G.R3H.jumps and G.R3H.jumps[s.jumpId] break end
    end
    G.SPLASH.start(r, jz and function() backToJump(r, jz) end)
  end

  --- Startplaetze (Liste Slot -> Platz) fuer die Fahrer `entries` ({ {drv=..}, ... }).
  --- Im Cup startet man dort, wo man zuletzt ins Ziel kam; das erste Rennen wird ausgelost.
  --- Einzelrennen: Slot 1 (Spieler bzw. Gastgeber) startet hinten.
  function PHYS.drawGrid(entries)
    local grid, n = {}, #entries
    if not G.gpActive then
      for s = 1, n do grid[s] = n + 1 - s end
    elseif (G.gpRaceIdx or 1) <= 1 then
      for s = 1, n do grid[s] = s end
      for i = n, 2, -1 do
        local j = math.random(1, i)
        grid[i], grid[j] = grid[j], grid[i]
      end
    else
      local order = {}
      for s = 1, n do order[s] = s end
      local function key(s) return (G.gpLastRank[entries[s].drv] or 6) * 10 + s end
      table.sort(order, function(a, b) return key(a) < key(b) end)
      for place, s in ipairs(order) do grid[s] = place end
    end
    return grid
  end

  local lastTrack = nil     -- Strecke des letzten Rennens

  function PHYS.startRace()
    -- Tab5: Die Bilder zweier Strecken und Fahrerfelder passen nicht zusammen in den Speicher
    if G.pipeAvail and lastTrack and lastTrack ~= G.trackIdx then G.freeRaceSprites() end
    lastTrack = G.trackIdx
    G.freeMenuSprites()
    G.LOADER.finish()
    G.raceCredited = false
    G.FIN.stop()
    G.FUN.reset()
    G.TRAIL.reset()
    G.PARTS.reset()
    G.applyLaps(G.MP.active and G.MP.role == "client" and G.MP.hostLaps or nil)
    G.MP.paused = false
    G.MP.menuQuitConfirm = false
    G.MP.overlayPage = "root"
    G.OBST.begin(G.MP.active and G.MP.role == "client" and G.MP.hostObst or nil)
    local client = G.MP.active and G.MP.role == "client"
    G.WEATHER.begin(client and (G.MP.hostSky or G.WEATHER.PLAIN) or nil)
    G.buildTrack()
    G.OBST.apply()
    G.WEAR.start(false)
    G.SPIN.start()
    PHYS.markCrests()
    G.racers = {}
    G.yarns = {}
    G.traps = {}
    G.SHOT.reset()
    G.hornWaves = {}
    G.boxRespawn = {}
    G.hopZ, G.hopVz = 0, 0
    G.drifting, G.driftDir, G.driftCharge = false, 0, 0
    G.driftSource = "none"
    G.driftHopArmed, G.driftHopAge = 0, 0
    G.driftNeutralTimer, G.driftCounterTimer = 0, 0
    G.driftAnim, G.driftPopTimer, G.driftPopCol = 0, 0, 0
    G.gliderTimer, G.gliderDustTimer = 0, 0
    G.shortGlide = false
    G.takeOffAt, G.jumpPressAt, G.perfectJump = nil, nil, false
    G.airAlt, G.airVy, G.airPitch, G.airRoll, G.gliderOpen = 0, 0, 0, 0, 0
    G.balGlide, G.balFlight = false, nil
    G.fallTimer, G.fallSide, G.fallDropY, G.fallVy, G.fallZ, G.fallOnto = 0, 0, 0, 0, 0, nil
    G.onCurb, G.curbClickCd, G.vergeOut = false, 0, false
    G.camFov3d, G.camBack3d, G.camH3d = 268, 9.8, 6.2
    G.drsEffMode = G.res3dMode
    G.drsTimer, G.drsHighTime = 0, 0
    if r3d and r3d.set_res then r3d.set_res(G.res3dMode) end
    G.prevBothSteer, G.imuDriftHeld, G.prevImuDriftHeld = false, false, false
    G.imuSteer, G.imuBraking = 0, false
    G.skyScroll = 0
    G.cam3dReady = false
    G.splitCams = {}
    G.R3H.lookTy = 0.0
    G.R3H.airJumpId = nil
    G.R3H.jumpLandSeg = {}
    G.R3H.lastDt = 0.033
    G.bubbleTxt = ""
    G.lastPassQuipAt = -10
    G.prevPlRank = 6
    G.lastZoneId = 1
    G.homingWarnCd = 0
    G.homingTrackCd = 0
    G.homingWarnActive = false
    G.homingWarnUrgency = 0
    G.homingWarnX = 0
    G.finalLapBannerTimer = 0
    G.stormCloudFx = {}
    G.BEACH.clear()
    G.LASSO.clear()
    G.startCharge = 0
    G.startFired = false
    G.startPeak = false
    G.startRevActive = false
    G.startRevAt = nil
    G.startRpm = 0
    G.startBurnoutTimer = 0
    G.startBlowSmoke = 0
    G.cdGreenFade = 0
    G.engGear = 1
    G.engRpm = 0.14
    G.engLoad = 0.18
    G.engShiftCut = 0
    G.engCruiseT = 0
    G.engTopCreep = 0
    G.engPrevSpd = 0
    G.mpFinishWaitTimer = 0
    G.mpFinishSent = false
    G.clientFinWait = 0
    G.raceOrder = {}
    G.trickTimer = 0
    G.trickCooldown = 0
    G.camShake = 0

    G.ANIM.free()      -- Radbilder des letzten Rennens weg, bevor die Karts neu gebaut werden: am Tab5 fehlt sonst der Platz
    local diff = G.AI_DIFFS[G.aiDiff or 2] or G.AI_DIFFS[2]
    local skills = G.SPEED_TIERS[G.speedTier].aiSkills

    if G.MP.active and #G.MP.gridCfg > 1 then
      local grid = G.MP.hostGrid or PHYS.drawGrid(G.MP.gridCfg)
      for s, cfg in ipairs(G.MP.gridCfg) do
        local d = cfg.drv or 1
        local r = newRacer(s, d, cfg.kart or 1, grid[s] or s, skills[((s - 1) % 5) + 1] or 0.90)
        r.isPlayer = (s == G.MP.slot)
        r.isRemote = (cfg.isHuman and not r.isPlayer) or false
        r.name = cfg.name or G.DRIVERS[d].name
        G.OUTFIT.wear(r, cfg.look)
        if not cfg.isHuman then G.MODS.fitAI(r) G.TUNE.fitAI(r) end
        G.refreshKartSlot(s, cfg.kart or 1, cfg.kcol or 1, G.MODS.encode(r.mods), true)
        r.aiItemCd = 2.0 + s * 0.4
        r.netHopZ, r.netDrift, r.netRxAt = 0, false, 0
        G.racers[s] = r
      end
    else
      local inCup = G.gpActive and #G.gpDrivers == 6
      local roster = inCup and G.gpDrivers or G.drawRoster()
      local entries = {}
      for i, d in ipairs(roster) do entries[i] = { drv = d } end
      local grid = PHYS.drawGrid(entries)

      local me = newRacer(1, roster[1], G.selKart, grid[1], 1.0)
      me.isPlayer = true
      G.OUTFIT.wear(me, G.OUTFIT.code())
      G.racers[1] = me
      G.refreshKartSlot(1, G.selKart, G.selKartCol, G.MODS.encode(me.mods), true)

      for aiIdx = 1, #roster - 1 do
        local d = roster[aiIdx + 1]
        local aiKart, aiCol = G.GARAGE.of(d)      -- jeder kommt mit seinem eigenen Fahrzeug
        local r = newRacer(aiIdx + 1, d, aiKart, grid[aiIdx + 1], skills[aiIdx])
        G.MODS.fitAI(r)
        G.TUNE.fitAI(r)
        G.refreshKartSlot(aiIdx + 1, aiKart, aiCol, G.MODS.encode(r.mods), true)
        r.aiItemCd = 1.8 + aiIdx * 0.6
        G.racers[aiIdx + 1] = r
      end
    end

    G.IN.startTilt()
    if G.prepareRaceSprites then G.prepareRaceSprites(G.racers) end
    G.preloadGliders()
    G.K3D.prepareRace()
    G.ANIM.prepare(G.racers)
    G.lastSorted = nil
    if G.PROG and G.PROG.onRaceStart then G.PROG.onRaceStart() end

    G.cdTimer = 0
    G.cdLast = 0
    G.raceTime = 0
    G.lastHudTick = -1
    G.engGear = 1
    G.engRpm = 0.14
    G.engLoad = 0.20
    G.engShiftCut = 0
    G.engGearHold = 0
    G.engBlipTimer = 0
    G.engCruiseT = 0
    G.engTopCreep = 0
    G.engPrevSpd = 0
    G.engPrevBoost = false
    G.engLimiter = 0
    G.state = "intro"
    G.introTimer = 0
    G.introDur = G.use3d and 4.2 or 3.0
    G.introTouchHeld = true
    -- Soundbaenke aller beteiligten Karts laden (Player + KI-Gegner mit echten Samples + Doppler, RAM-schonend)
    for _, r in ipairs(G.racers) do G.ensureEngineSamples(G.MODS.bank(r)) end
    if G.MP.applyAudioLevels then G.MP.applyAudioLevels() end
    if G.playBgmTheme then
      G.playBgmTheme(G.getTrackBgmTheme(G.trackIdx), true)
    else
      sfx.bgm((G.MP.VOL_GAINS and (G.MP.VOL_GAINS[G.bgmVolIdx or 3] or 0.7) or 0.7) > 0.01)
    end
    if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
    G.cdSyncReady = false
    G.cdWaitTimer = 0
    G.mpReadyPeers = {}
    G.mpReadyTxAccum = 0
    if G.gpActive then
      game.set_hud(string.format("%s %d/%d · %s · %s", G.gpCupName or "Cup", G.gpRaceIdx, G.getActiveGpCount(), G.TRACKS[G.trackIdx].name, G.SPEED_TIERS[G.speedTier].short))
    else
      game.set_hud(G.TRACKS[G.trackIdx].name .. " · " .. G.SPEED_TIERS[G.speedTier].short .. " · " .. diff.short)
    end
    PHYS.useFastMemory()
  end

  --- Tab5: was in jedem Bild gebraucht wird, ins schnelle SRAM legen (game.fast, sonst ohne Wirkung).
  --- Reihenfolge = Wichtigkeit, denn der Platz ist knapp. Schon Umgezogenes kostet nichts.
  function PHYS.useFastMemory()
    if not game.fast then return end
    local kb = game.fast(G, PHYS.updateRace, G.AI.updateKart)
    for _, r in ipairs(G.racers) do kb = kb + game.fast(r) end
    kb = kb + game.fast(G.UI.drawRaceHudOverlay, G.R3D.drawWorld3DForRacer, PHYS.findDraft, G.evalTrack3D, G.MP, PHYS)
    print(string.format("SRAM fuer das Rennen: %.1f KB", kb))
  end

  function PHYS.finishIntro()
    G.state = "countdown"
    G.cdTimer = 0
    G.cdLast = 0
    if G.MP.active then
      G.cdSyncReady = false
      G.cdWaitTimer = 0
      G.mpReadyTxAccum = 0
      if G.MP.role == "client" then
        for _ = 1, 3 do G.MP.sendClientReady() end
      end
    else
      G.cdSyncReady = true
      G.cdWaitTimer = 0
    end
  end

  function PHYS.updateIntro(dt, touches, confEdge)
    G.introTimer = (G.introTimer or 0) + dt
    if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
    if (not touches) or #touches == 0 then
      G.introTouchHeld = false
    end
    local touchTap = (touches and #touches > 0 and not G.introTouchHeld)
    if G.introTimer >= 0.25 and (confEdge or G.inItemEdge or G.inDriftEdge or touchTap) then
      G.introTouchHeld = true
      G.inItemEdge = false
      G.inDriftEdge = false
      G.cam3dReady = false
      sfx.play("click")
      PHYS.finishIntro()
      return
    end
    if G.introTimer >= (G.introDur or 4.2) then
      PHYS.finishIntro()
    end
  end

  --- Faehrt einen gesicherten Cup beim naechsten Rennen weiter. false, wenn es keinen gibt.
  function PHYS.resumeGrandPrix(cupIdx)
    local s = G.getCupProgress(cupIdx)
    if not s then return false end
    G.gameMode, G.gpActive = "gp", true
    G.gpCupIdx, G.selGpCup = s.cup, s.cup
    G.gpTrackList = G.getGpTracks(s.cup)
    G.gpCupName = G.getGpCup(s.cup).name
    G.speedTier, G.aiDiff = s.tier, s.ai
    G.gpDrivers, G.gpTotals, G.gpLastPts, G.gpLastRank = s.drivers, {}, {}, {}
    for i, d in ipairs(s.drivers) do
      G.gpTotals[d] = s.pts[i]; G.gpLastPts[d] = 0; G.gpLastRank[d] = s.ranks[i]
    end
    G.GARAGE.take(s.drivers[1])
    G.sortGpStandingsOrder()
    G.gpRaceIdx = s.race + 1
    G.trackIdx = G.gpTrackList[G.gpRaceIdx]
    PHYS.startRace()
    return true
  end

  function PHYS.startGrandPrix()
    G.clearCupProgress()
    G.gpCupIdx = G.clamp(G.selGpCup or 1, 1, #G.GP_CUPS)
    G.gpTrackList = G.getGpTracks(G.gpCupIdx)
    G.gpCupName = G.getGpCup(G.gpCupIdx).name
    G.gpActive = true
    G.gpRaceIdx = 1
    G.gpDrivers = G.drawRoster()  -- jeder Cup bekommt ein frisch ausgelostes Fahrerfeld
    G.gpTotals = {}
    G.gpLastPts = {}
    G.gpLastRank = {}
    for _, d in ipairs(G.gpDrivers) do
      G.gpTotals[d] = 0; G.gpLastPts[d] = 0; G.gpLastRank[d] = 6
    end
    G.sortGpStandingsOrder()
    G.trackIdx = G.gpTrackList[1] or 1
    PHYS.startRace()
  end

  -- Zocken am Start: Wer Gas (oder Item) erst bei Gelb drueckt, bekommt Turbo, je schneller, desto laenger. Bei Rot platzt der
  -- Motor. Solange die Ampel dunkel ist, zaehlt nichts, auch nicht, wenn man die Taste von da an haelt.
  local RED_AT, YELLOW_AT, GREEN_AT = 0.80, 1.80, 2.80
  local ROCKET_T, FADE_T = 0.45, 0.80             -- bis hier Raketenstart; ab hier nur noch der kleinste Turbo
  local BLOWN_T = 0.90                            -- so lange zieht der geplatzte Motor nicht, egal wie "Drehen bei Treffern" steht

  --- Wie war der Druck am Start? "early", "rocket" oder "mini", dazu die Sekunden nach Gelb. nil = nichts gedrueckt
  function PHYS.startGrade()
    if not G.startRevActive or not G.startRevAt then return nil end
    local late = G.startRevAt - YELLOW_AT
    return late < 0 and "early" or late <= ROCKET_T and "rocket" or "mini", late
  end

  --- Turbo je nach Reaktion (Sekunden nach Gelb), fuer Spieler und Gegner gleich
  function PHYS.rocketStart(r, late)
    local good = 1.0 - G.clamp(late / FADE_T, 0, 1)      -- 1 = genau bei Gelb, 0 = viel zu spaet
    r.boostTimer = 0.45 + 1.95 * good
    r.speed = G.SPEED_TIERS[G.speedTier].maxSpd * (0.52 + 0.44 * good)
  end

  --- Zu frueh: Der Motor platzt und zieht eine Weile nicht.
  function PHYS.blowStart(r)
    r.spinTimer = G.SPIN.time(0.90)
    r.speed, r.blownTimer = 55, BLOWN_T
    G.spawnEmote(r, "dizzy", 1.15)
    PHYS.playAt("engine_blow", r)
  end

  function PHYS.updateCountdown(dt)
    local pl = G.MP.localPlayer()
    if G.MP.active and not G.cdSyncReady then
      if sfx.engine then sfx.engine((pl and pl.kartIdx) or 1, 0, 0, 0, 0, 0, false) end
      return
    end
    G.cdTimer = G.cdTimer + dt

    -- Ampel-Phasen: 0 aus, 1 ROT, 2 GELB, 3 GRUEN
    local phase = (G.cdTimer >= GREEN_AT) and 3 or ((G.cdTimer >= YELLOW_AT) and 2 or ((G.cdTimer >= RED_AT) and 1 or 0))
    if phase ~= G.cdLast then
      G.cdLast = phase
      if phase == 1 then sfx.play("cd_red")
      elseif phase == 2 then sfx.play("cd_yellow")
      elseif phase == 3 then sfx.play("go") end
    end

    -- Der erste Druck ab Rot gilt: Item-Taste oder Gastaste des Controllers
    if (G.inItemEdge or G.IN.manualGas and G.inGasEdge) and not G.startRevActive and phase >= 1 and phase < 3 then
      G.startRevActive = true
      G.startRevAt = G.cdTimer
    end
    local startBeak = 0.0
    local function startVoice(rpm)      -- die Kaiserwanne quakt schon am Start
      rpm, startBeak = G.QUACK.sing(G.MODS.bank(pl), rpm, 0.0, 0.0, dt)
      return rpm * (pl and G.MODS.perf(pl).pitch or 1.0)
    end
    local revHeld = G.startRevActive or (G.IN.manualGas and G.inGas)
    if revHeld then
      G.startRpm = math.min(1.06, (G.startRpm or 0) + dt * 2.65)
      local lim = (G.startRpm > 0.90) and 1.0 or 0.0
      if sfx.engine then sfx.engine(G.MODS.bank(pl), startVoice(G.startRpm), 0.95, 0.0, 0.0, startBeak, not G.MP.paused, 0.0, lim) end
    else
      G.startRpm = 0.12
      if sfx.engine then sfx.engine(G.MODS.bank(pl), startVoice(0.12), 0.16, 0.0, 0.0, startBeak, not G.MP.paused, 0.0, 0.0) end
    end

    if G.cdTimer >= GREEN_AT then
      G.state = "race"
      G.raceTime = 0
      G.AI.launch()
      G.cdGreenFade = 0.80
      local plDrv = (pl and pl.drv) or G.selDriver
      local bCol = (G.trackIdx == 2) and G.C.green or ((G.trackIdx == 3 or G.trackIdx == 5) and G.C.pink or ((G.trackIdx == 4 or G.trackIdx == 7) and G.C.gold or G.C.orange))
      local grade, late = PHYS.startGrade()
      if grade and pl then
        if grade == "early" then
          PHYS.blowStart(pl)
          G.startBlowSmoke = 1.25
          G.camShake = 0.36
          G.showBubble("MOTOR GEPLATZT! NOCH ROT!", 1.8, G.C.red)
        elseif grade == "rocket" then
          PHYS.rocketStart(pl, late)
          pl.squashY = -0.24
          G.startBurnoutTimer = 0.90
          sfx.play("boost")
          G.spawnEmote(pl, "star", 1.4)
          G.showBubble((string.format("RAKETENSTART! NACH %.2f S", late):gsub("%.", ",")), 1.8, G.C.gold)
          if G.PROG then G.PROG.onRocketStart() end
        else
          PHYS.rocketStart(pl, late)
          G.showBubble("MINI-START!", 1.3, G.C.padCyan)
        end
      else
        local sTxt = G.trackQuip(plDrv, "start", (G.trackIdx == 1) and G.getQuip(plDrv, "start") or G.TRACKS[G.trackIdx].startTxt)
        G.showBubble(sTxt, 1.8, bCol)
      end
      G.startRevActive = false
    end
  end

  function PHYS.updateRace(dt, isFirstStep)
    if isFirstStep == nil then isFirstStep = true end
    if not G.R3H.lastDt then G.R3H.lastDt = dt end
    local tier = G.SPEED_TIERS[G.speedTier]
    local maxSpd = tier.maxSpd
    local accel = tier.accel
    local pl = G.MP.localPlayer()
    local now = game.time()

    if G.camShake > 0 then G.camShake = math.max(0, G.camShake - dt * 1.4) end
    if (G.curbClickCd or 0) > 0 then G.curbClickCd = math.max(0, G.curbClickCd - dt) end
    if (G.startBurnoutTimer or 0) > 0 then G.startBurnoutTimer = math.max(0, G.startBurnoutTimer - dt) end
    for _, r in ipairs(G.racers) do
      if (r.blownTimer or 0) > 0 then
        r.blownTimer = r.blownTimer - dt
        r.speed = math.min(r.speed, 55)
      end
    end
    if (G.startBlowSmoke or 0) > 0 then G.startBlowSmoke = math.max(0, G.startBlowSmoke - dt) end
    if (G.cdGreenFade or 0) > 0 then G.cdGreenFade = math.max(0, G.cdGreenFade - dt) end
    if G.trickTimer > 0 then G.trickTimer = math.max(0, G.trickTimer - dt) end
    if G.trickCooldown > 0 then G.trickCooldown = math.max(0, G.trickCooldown - dt) end
    if (G.finalLapBannerTimer or 0) > 0 then G.finalLapBannerTimer = math.max(0, G.finalLapBannerTimer - dt) end

    local rawSteer, bothSteer, bothEdge, tapItemEdge = G.IN.gatherSteerAndActions(pl, dt, isFirstStep)
    local brakeHeld    = (G.gliderTimer <= 0) and (G.inBrake or G.imuBraking)
    -- Mit Controller gibt man selbst Gas (G.inGas), sonst faehrt das Kart von allein. In der Luft egal.
    local offGas       = not G.inGas and G.gliderTimer <= 0
    local driftEdge    = G.inDriftEdge
    local driftRelEdge = G.inDriftRelEdge
    local itemEdge     = G.inItemEdge or tapItemEdge
    local imuDriftEdge = G.imuDriftHeld and not G.prevImuDriftHeld
    local imuDriftRel  = (not G.imuDriftHeld) and G.prevImuDriftHeld
    G.prevImuDriftHeld = G.imuDriftHeld

    if isFirstStep then G.IN.remindGas(pl, offGas, dt) end

    if isFirstStep and pl then
      if pl.finished then
        G.FUN.updateWatch()
        if itemEdge or driftEdge or G.inCallEdge or G.inGasEdge then G.FUN.cheer() end
      elseif G.inCallEdge then
        G.FUN.call()
      end
    end
    if pl and pl.finished then   -- im Ziel lenkt der Autopilot: keine Taste wirkt mehr auf das Kart
      rawSteer, brakeHeld, offGas = 0, false, false
      bothEdge, driftEdge, itemEdge, imuDriftEdge = false, false, false, false
    end
    for _, r in ipairs(G.use3d and G.racers or {}) do
      if not r.isPlayer then stepVisualHop(r, (not r.route or r.route.leap) and G.ROUTES.segFor(r) or nil, dt) end
    end
    if itemEdge and pl then PHYS.useRacerItem(pl, G.MP.localSlot()) end

    -- Strecken-Logik je Physikschritt (bewegte Elemente, Rundenwechsel): optionaler Track-Hook
    local tmUpd = G.TRACKS[G.trackIdx]
    G.ROUTES.update(dt, now)
    G.EVENTS.update(now)
    G.WEATHER.update(dt)
    if tmUpd and tmUpd.update then tmUpd.update(dt, now, pl) end

    -- Auf Inseln wird gehuepft statt gedriftet: jeder Druck auf Drift ist ein Sprung
    if pl and pl.route and pl.route.pads then
      if G.drifting then G.releaseDrift(false) end
      if driftEdge or bothEdge or imuDriftEdge then G.startDriftHop("button") end
      G.driftHopArmed = 0
      driftEdge, bothEdge, imuDriftEdge = false, false, false
    end

    if pl and G.use3d then
      local here = G.ROUTES.segFor(pl)
      local airborne = G.airAlt > 0.02 or G.hopZ > 3
                       or (here and not pl.low and (here.gap or here.glide or here.launchBoost))
      local pressed = (driftEdge or bothEdge or imuDriftEdge) and not G.drifting
      stepPerfectJump(pl, pressed, airborne, now)
      -- Salto im Kart: Strecken mit hohem Sprung nehmen den Druck in der Luft selbst (tracks/track15_leben.lua)
      if tmUpd and tmUpd.airTrick and tmUpd.airTrick(pl, pressed, now) then driftEdge, bothEdge, imuDriftEdge = false, false, false end
    end

    -- Stunt-Trick Boost waehrend Rampe/Sprung!
    if pl and (G.hopZ > 18 or G.gliderTimer > 0.15) and G.trickCooldown <= 0 and (driftEdge or bothEdge) and G.trickTimer <= 0 and not G.drifting then
      G.trickTimer = 0.55
      G.trickCooldown = 1.6
      pl.boostTimer = math.max(pl.boostTimer, 1.65)
      pl.squashY = -0.22
      sfx.play("trick")
      G.spawnEmote(pl, "star", 1.1)
      G.showBubble("STUNT-TRICK!! +TURBO!", 1.3, G.C.gold)
      if G.PROG then G.PROG.onStuntTrick() end
    end

    -- Plattform-sauberes Driften: Gamepad/Keyboard = HOLD-TO-DRIFT! Loslassen = Sofort-Turbo!
    local isHoldMode = (G.inSource == "gamepad" or G.inSource == "keyboard")
    if isHoldMode then
      -- Zu frueh gedrueckt (vor dem Start, nach einem Rempler, beim Anfahren) und gehalten: Der Drift beginnt, sobald Tempo
      -- und Lenkung reichen. Sonst taete die Taste nichts, bis man sie loslaesst.
      local ready = pl and pl.speed > 420 and pl.spinTimer <= 0
      if not G.inDrift then G.driftWaits = false
      elseif G.raceTime < 0.25 or driftEdge and not ready then G.driftWaits = true end
      if not G.drifting and ready and (driftEdge or G.driftWaits and math.abs(rawSteer) > 0.16) then
        G.driftWaits = false
        G.startDriftHop("hold")
      elseif driftRelEdge and G.drifting and G.driftSource == "hold" then
        G.releaseDrift(true)
      elseif (not G.inDrift) and G.driftSource == "hold" then
        G.driftHopArmed = 0
        if G.drifting then G.releaseDrift(true) end
      end
    else
      if driftEdge then
        if G.drifting then
          G.releaseDrift(true)
        else
          G.startDriftHop("button")
        end
      elseif bothEdge and not G.drifting and pl and pl.speed > 500 then
        G.startDriftHop("dual")
      end
    end
    if imuDriftEdge and not G.drifting and pl and pl.speed > 500 then
      G.startDriftHop("imu")
    end
    if imuDriftRel and G.drifting and G.driftSource == "imu" then
      G.releaseDrift(true)
    end

    if G.driftHopArmed > 0 and not G.drifting and pl then
      G.driftHopArmed = math.max(0, G.driftHopArmed - dt)
      G.driftHopAge = G.driftHopAge + dt
      if pl.speed > 420 then
        if G.driftSource == "hold" and G.inDrift and math.abs(rawSteer) > 0.16 then
          G.drifting = true
          G.driftDir = (rawSteer < 0) and -1 or 1
          G.driftCharge = 0
          G.driftHopArmed = 0
          G.driftNeutralTimer = 0
          G.driftCounterTimer = 0
          if G.hopZ < 4 then G.hopVz = 135 end
        elseif G.driftSource == "dual" and (not bothSteer) and (G.inLeft ~= G.inRight) then
          G.drifting = true
          G.driftDir = G.inRight and 1 or -1
          G.driftCharge = 0
          G.driftHopArmed = 0
          G.driftNeutralTimer = 0
          G.driftCounterTimer = 0
          if G.hopZ < 4 then G.hopVz = 135 end
        elseif G.driftSource == "button" and G.driftHopAge >= 0.08 and math.abs(rawSteer) > 0.15 then
          G.drifting = true
          G.driftDir = (rawSteer < 0) and -1 or 1
          G.driftCharge = 0
          G.driftHopArmed = 0
          G.driftNeutralTimer = 0
          G.driftCounterTimer = 0
          if G.hopZ < 4 then G.hopVz = 135 end
        elseif G.driftSource == "imu" and G.imuDriftHeld and G.driftHopAge >= 0.06 and math.abs(G.imuSteer) > 0.15 then
          G.drifting = true
          G.driftDir = (G.imuSteer < 0) and -1 or 1
          G.driftCharge = 0
          G.driftHopArmed = 0
          G.driftNeutralTimer = 0
          G.driftCounterTimer = 0
          if G.hopZ < 4 then G.hopVz = 135 end
        end
      end
    end

    if G.gliderDustTimer > 0 then G.gliderDustTimer = math.max(0, G.gliderDustTimer - dt) end
    local plSgNow = pl and G.ROUTES.segFor(pl) or nil
    local overGap = G.use3d and plSgNow and not pl.low and (plSgNow.glide or plSgNow.gap or plSgNow.launchBoost)

    -- Rampensprung (seg.ballistic): kurz nach dem Verlassen der Kante oeffnet der Gleitschirm
    if G.balFlight then
      if not (plSgNow and plSgNow.ballistic and (plSgNow.gap or plSgNow.launchBoost)) then
        G.balFlight = nil
      else
        G.balFlight = G.balFlight + dt
        if G.balFlight >= G.BAL_GLIDE_DELAY and not G.balGlide and not plSgNow.noSail then
          G.balGlide = true
          G.gliderTimer = math.max(G.gliderTimer, 60.0)   -- haelt bis zur Landung (siehe unten)
          G.gliderOpen = math.max(G.gliderOpen, 0.04)
          sfx.play("glider")
        end
      end
    end

    if G.gliderTimer > 0 or (G.use3d and G.gliderOpen > 0 and G.airAlt > 0) then
      local diveIn = G.inUp or ((G.inSource == "touch") and G.inDrift)
      local flareIn = G.inDown or G.inBrake
      local tgtPitch = flareIn and 1.0 or (diveIn and -1.0 or 0.0)
      if G.IN.tilting and math.abs(G.imuPitch or 0) > 0.10 and not flareIn and not diveIn then
        tgtPitch = -G.clamp((G.imuPitch or 0) * 2.5, -1.0, 1.0)
      end
      G.airPitch = G.airPitch + (tgtPitch - G.airPitch) * (1.0 - math.exp(-6.5 * dt))
      G.gliderOpen = math.min(1.0, G.gliderOpen + dt * 4.0)
      G.gliderTimer = math.max(0, G.gliderTimer - dt)

      if G.balGlide then
        -- Rampensprung mit Gleitschirm: die Flugbahn liegt in der Strecke (Wurfparabel mit
        -- flacher Gleitphase), der Schirm ist Optik. Hoehe ueber der Bahn bleibt 0.
        G.airVy, G.airAlt = 0, 0
      elseif overGap and G.gliderTimer > 0 then
        local thermal = math.sin(now * 2.2) * 0.45
        local lift = 5.5 + G.airPitch * 3.1 - (G.airAlt - 2.8) * 1.25 + thermal
        G.airVy = G.clamp(G.airVy + (lift - 4.8) * dt, -5.8, 8.8)
        G.airVy = G.airVy * math.exp(-1.35 * dt)
        G.airAlt = G.clamp(G.airAlt + G.airVy * dt, 0.35, 6.4)
      else
        local sinkRate = (G.airPitch > 0.15) and 2.2 or ((G.airPitch < -0.15) and 8.8 or 4.8)
        if G.shortGlide then sinkRate = (G.airPitch > 0.15) and 5.0 or ((G.airPitch < -0.15) and 14.0 or GLIDE_SINK * G.MODS.perf(pl).airSink) end
        G.airVy = G.clamp(G.airVy - sinkRate * dt, -9.2, 5.2)
        G.airAlt = G.airAlt + G.airVy * dt
      end

      G.hopZ = math.max(0, math.floor(G.airAlt * 10.0))
      G.hopVz = 0
      if (not overGap) and G.airAlt <= 0 then
        G.airAlt = 0; G.airVy = 0; G.hopZ = 0
        G.gliderTimer = 0; G.gliderOpen = 0
        G.shortGlide = false
        G.balGlide, G.balFlight = false, nil
        G.gliderDustTimer = 0.34
        G.camShake = math.max(G.camShake or 0, 0.20)
        if pl then pl.squashY = 0.25 end
        sfx.play("hop")
      end
    else
      if G.hopZ > 0 or G.hopVz > 0 then
        G.hopZ = G.hopZ + G.hopVz * dt
        G.hopVz = G.hopVz - 1350 * dt
        if G.hopZ <= 0 then
          if G.hopVz < -260 and pl then pl.squashY = 0.20 end
          G.hopZ = 0; G.hopVz = 0
        end
      end
      if G.airAlt > 0 or G.airVy > 0 then
        G.airAlt = G.airAlt + G.airVy * dt
        G.airVy = G.airVy - (G.shortGlide and HOP_SINK or 19.0) * dt
        if G.airAlt <= 0 then
          G.airAlt = 0; G.airVy = 0; G.shortGlide = false
          if pl then pl.squashY = math.max(pl.squashY or 0, 0.16) end
        end
      end
    end

    if G.driftPopTimer > 0 then G.driftPopTimer = math.max(0, G.driftPopTimer - dt) end
    if G.drifting and pl then
      G.driftAnim = math.min(1.0, G.driftAnim + dt * 8.5)
      if pl.speed < 400 or brakeHeld or (pl.spinTimer > 0) then
        G.releaseDrift(false)
      elseif (G.driftStuck or 0) > DRIFT_STUCK then
        G.driftStuck = 0
        G.releaseDrift(true)
      else
        local along = rawSteer * G.driftDir
        local chgRate = (along > 0.15) and 1.45 or ((along < -0.15) and 0.45 or 0.95)
        if (G.driftStuck or 0) > 0 then chgRate = 0 end
        G.driftCharge = G.driftCharge + dt * chgRate * G.MODS.perf(pl).charge * (G.segs[math.floor(pl.z / G.SEG_LEN) % G.NUM_SEGS + 1].driftMul or 1.0)
        -- Im Hold- oder IMU-Modus beendet NUR das Loslassen/Aufrichten den Drift!
        if G.driftSource ~= "imu" and G.driftSource ~= "hold" then
          if math.abs(rawSteer) < 0.14 then
            G.driftNeutralTimer = G.driftNeutralTimer + dt
            G.driftCounterTimer = 0
            if G.driftNeutralTimer > 0.75 then G.releaseDrift(true) end
          elseif along < -0.22 then
            G.driftCounterTimer = G.driftCounterTimer + dt
            G.driftNeutralTimer = 0
            if G.driftCounterTimer > 0.65 then G.releaseDrift(true) end
          else
            G.driftNeutralTimer = 0
            G.driftCounterTimer = 0
          end
        end
      end
    else
      G.driftAnim = math.max(0.0, G.driftAnim - dt * 7.0)
    end

    -- Windschatten / Schnurr-Sog fuer den Spieler pruefen
    if pl and not pl.finished and pl.spinTimer <= 0 and pl.speed > maxSpd * 0.55 then
      if not G.FREE.back(pl) and PHYS.findDraft(pl) then
        pl.draftTimer = (pl.draftTimer or 0) + dt
        if pl.draftTimer >= G.DRAFT_TIME then
          pl.draftTimer = 0
          pl.boostTimer = math.max(pl.boostTimer, 1.60)
          pl.squashY = -0.18
          sfx.play("boost")
          G.spawnEmote(pl, "cheer", 1.1)
          G.showBubble("WINDSCHATTEN-TURBO!!", 1.3, G.C.padCyan)
          if G.PROG then G.PROG.onDraftPass() end
        end
      else
        pl.draftTimer = math.max(0, (pl.draftTimer or 0) - dt * 1.6)
      end
    end

    -- 2) Alle Karts aktualisieren
    for idx = 1, #G.racers do
      local r = G.racers[idx]
      local kp = G.MODS.perf(r)
      local segIdx = (math.floor(r.z / G.SEG_LEN) % G.NUM_SEGS) + 1
      local sg = G.ROUTES.segFor(r, segIdx)

      if r.spinTimer > 0      then r.spinTimer      = math.max(0, r.spinTimer - dt) end
      if r.boostTimer > 0     then r.boostTimer     = math.max(0, r.boostTimer - dt) end
      if r.starTimer > 0      then r.starTimer      = math.max(0, r.starTimer - dt) end
      if r.shieldTimer and r.shieldTimer > 0 then r.shieldTimer = math.max(0, r.shieldTimer - dt) end
      if r.offroadImmTimer and r.offroadImmTimer > 0 then r.offroadImmTimer = math.max(0, r.offroadImmTimer - dt) end
      if r.blinkTimer > 0     then r.blinkTimer     = math.max(0, r.blinkTimer - dt) end
      if (r.safeTimer or 0) > 0 then r.safeTimer    = math.max(0, r.safeTimer - dt) end
      if r.rouletteTimer > 0  then r.rouletteTimer  = math.max(0, r.rouletteTimer - dt) end
      if r.wallSparkTimer and r.wallSparkTimer > 0 then r.wallSparkTimer = math.max(0, r.wallSparkTimer - dt) end
      if r.wallBumpCd and r.wallBumpCd > 0 then r.wallBumpCd = math.max(0, r.wallBumpCd - dt) end
      if r.squashY and math.abs(r.squashY) > 0.002 then
        r.squashY = r.squashY * math.exp(-11.0 * dt)
      else
        r.squashY = 0
      end

      local starActive = (r.starTimer > 0)
      local boostActive = (r.boostTimer > 0)
      local spinning = (r.spinTimer > 0)

      local baseCap = maxSpd * kp.spdMul
      local cap = baseCap
      local rAccel = accel * kp.accMul
      if starActive then cap = cap * 1.24 end
      if boostActive then cap = cap * 1.38 end
      if G.gliderTimer > 0 and r.isPlayer then
        cap = cap * kp.airSpd
        if G.airPitch < -0.15 then
          cap = cap * (1.0 + (-G.airPitch) * 0.22)
          rAccel = rAccel * 1.45
        elseif G.airPitch > 0.15 then
          cap = cap * (1.0 - G.airPitch * 0.08)
        end
      end
      local conveyorAdd = 0
      if sg and sg.conveyorSpd and math.abs(r.x - (sg.conveyorLane or 0)) < 0.45 then
        conveyorAdd = sg.conveyorSpd
        cap = cap + conveyorAdd
      end

      -- Merkt sich vor dem Boost die Rueckkehr-Geschwindigkeit:
      -- unter Endrampe -> Beginn der Endrampe (89%); in Endrampe -> exaktes Tempo vor Boost.
      -- Ketten-Boosts waehrend eines Boosts / Ausrollens behalten das urspruengliche Ziel!
      if boostActive and not r.wasBoosting then
        if not r.postBoostTarget then
          local rampFloor = baseCap * END_RAMP_FRAC
          r.postBoostTarget = G.clamp(math.max(r.speed - conveyorAdd, rampFloor), rampFloor, baseCap * 0.995)
        end
      end
      r.wasBoosting = boostActive
      if starActive or spinning then
        r.postBoostTarget = nil
      end

      local playerDzStep = r.speed * dt
      if r.isPlayer and not r.finished then
        if G.SPLASH.step(r, dt) then
          G.onCurb = false
          playerDzStep = 0
        elseif (G.fallTimer or 0) > 0 then
          G.onCurb = false
          G.fallTimer = G.fallTimer - dt
          G.fallVy = (G.fallVy or 0) - 48.0 * dt
          G.fallDropY = (G.fallDropY or 0) + G.fallVy * dt
          r.x = r.x + (G.fallSide or 1) * 0.95 * dt
          r.speed = math.max(0, r.speed - maxSpd * 0.65 * dt)
          r.steerVis = G.fallSide or 0
          playerDzStep = r.speed * math.max(0.15, math.cos(r.relYaw or 0)) * dt
          local wx, wy, wz = G.evalTrack3D(r.z, r.x, r.route)
          if G.fallOnto and G.fallDropY <= G.VERGE.lift(sg, r.x, wy, wx, wz, G.fallOnto) then
            -- Unten ist Wiese: dort geht es weiter
            r.low, r.squashY, r.postBoostTarget = G.fallOnto, 0.26, nil
            G.fallTimer, G.fallDropY, G.fallVy, G.fallOnto = 0, 0, 0, nil
            G.camShake = math.max(G.camShake or 0, 0.2)
            sfx.play("bump")
            if not G.VERGE.overWater(r) then G.showBubble("WEICH GELANDET! UNTEN GEHT ES WEITER!", 1.6, G.C.amber) end
          elseif G.fallTimer <= 0 then
            G.fallTimer = 0; G.fallDropY = 0; G.fallVy = 0
            r.z = G.fallZ or r.z
            if r.route then G.ROUTES.fail(r, "ZURUECK AN DEN ANFANG!") end
            r.x = 0.0; r.relYaw = 0.0; r.speed = maxSpd * 0.35
            r.stallTimer = 0; r.blinkTimer = 1.2
            r.postBoostTarget = nil; r.wasBoosting = false
            G.hopZ = 18; G.hopVz = 0
            G.cam3dReady = false
            G.releaseDrift(false)
            sfx.play("hop")
          end
        else
        local isAirborne = G.use3d and not r.low and ((G.gliderTimer > 0) or sg.glide or sg.gap or (G.hopZ > 6) or (G.airAlt > 0.15))
        local wallHere = (not isAirborne) and ((r.x < 0 and sg.wallL ~= nil) or (r.x > 0 and sg.wallR ~= nil))
        local absX = math.abs(r.x)
        local onCurb  = (not isAirborne) and (not wallHere) and (not sg.below) and (absX > 0.96) and (absX <= 1.20)
        local offImm  = starActive or ((r.offroadImmTimer or 0) > 0) or G.CLASSIC.isLane(r)
        -- Neben der Bahn: man darf dort bleiben, wird aber nach und nach langsamer (bis kp.offCap, Buggys besser)
        local offRoad = (not isAirborne) and (not wallHere) and (absX > 1.20 or r.low or sg.below) and (not offImm)
        G.onCurb = onCurb and (r.speed > 140)
        -- Kante des Randsteins: ein kurzer Hopser, wenn man auf den Rasen rollt oder zurueckkommt
        local outside = sg.verge and absX > 1.12 or false
        if outside ~= (G.vergeOut or false) and not isAirborne then
          G.vergeOut = outside
          if r.speed > 400 and (G.hopZ or 0) <= 0 then
            G.hopZ, G.hopVz = 1, 95
            r.squashY = 0.14
            G.camShake = math.max(G.camShake or 0, 0.14)
            sfx.play("bump")
          end
        end
        if G.onCurb then
          G.camShake = math.max(G.camShake or 0, 0.06)
          r.squashY = (math.floor(now * 24) % 2 == 0) and 0.04 or -0.02
          if (G.curbClickCd or 0) <= 0 and r.speed > 180 then
            G.curbClickCd = 0.16
            sfx.play("click")
          end
        end

        local freeGear = G.FREE.gear(r, dt, maxSpd, rawSteer, brakeHeld, isAirborne, spinning)
        if spinning then
          r.speed = math.max(0, r.speed - maxSpd * 1.05 * dt)
        elseif freeGear and not brakeHeld then      -- der Rueckwaertsgang rollt noch aus
          r.postBoostTarget = nil
        elseif brakeHeld then
          r.postBoostTarget = nil
          r.speed = math.max(0, r.speed - maxSpd * 1.45 * dt)
        elseif offRoad then
          r.postBoostTarget = nil
          -- Unten neben einer Rampe ist der Umweg schon Strafe genug: dort rollt es flotter
          local offFloor = maxSpd * (r.low and math.max(kp.offCap, LOW_CAP) or kp.offCap)
          local drag = (OFF_DRAG_EDGE + (OFF_DRAG_DEEP - OFF_DRAG_EDGE) * G.clamp((absX - 1.20) / 0.6, 0, 1)) * kp.offDrag
          if r.speed > offFloor then r.speed = math.max(offFloor, r.speed - maxSpd * drag * dt)
          elseif not offGas then r.speed = math.min(offFloor, r.speed + rAccel * 0.95 * dt)
          else r.speed = math.max(0, r.speed - maxSpd * COAST_DECEL * dt) end
        elseif offGas and not boostActive and not isAirborne then
          -- Fuss vom Gas: ausrollen, bergab etwas laenger
          r.postBoostTarget = nil
          local hill = G.clamp((sg and sg.ty or 0), -0.10, 0.10)
          r.speed = math.max(0, r.speed - maxSpd * (COAST_DECEL + hill) * dt)
        elseif boostActive then
          local bsfc = G.clamp((r.speed - baseCap) / math.max(cap - baseCap, 1), 0.0, 1.0)
          local boostMul = 1.45 - 0.55 * bsfc -- schneller Antritt, zieht oben sauber in ~1.1s durch G5 bis Limit
          r.speed = math.min(cap, r.speed + rAccel * boostMul * dt)
        else
          -- Realistische, nicht-lineare Gang-/Drehmoment-/Luftwiderstands-Physik (~5.5-6.5s bis 100% Vmax!)
          local slopeNow = (sg and sg.ty) or 0
          local onJumpZone = sg and (sg.launchBoost or sg.jumpRamp or sg.gap or sg.glide)
          local effCap = cap
          if (not isAirborne) and (not starActive) and (not onJumpZone) and slopeNow < -0.04 then
            effCap = cap * PHYS.slopeCap(slopeNow)
          end
          local coastTarget = r.postBoostTarget and math.min(effCap, r.postBoostTarget + conveyorAdd) or nil
          if coastTarget and r.speed > coastTarget + 0.5 then
            r.speed = math.max(coastTarget, r.speed - maxSpd * 0.65 * dt)
            if r.speed <= coastTarget + 0.5 then
              r.postBoostTarget = nil
            end
          else
            r.postBoostTarget = nil
            if (G.engShiftCut or 0) > 0.02 and (not isAirborne) then
              r.speed = math.max(0, r.speed - maxSpd * 0.04 * dt)
            else
              local sfc = G.clamp(r.speed / math.max(effCap, 1), 0.0, 1.30)
              local gNow = G.engGear or 1
              local gearTorque = math.max(0.82, 1.12 - 0.10 * (gNow - 1))
              local bandMul = 0.85 + 0.25 * math.sin(G.clamp(G.engRpm or 0.4, 0.15, 1.0) * math.pi)
              local dragMul = G.calcDragMul(sfc)
              if r.speed < effCap then
                r.speed = math.min(effCap, r.speed + rAccel * gearTorque * bandMul * dragMul * dt)
              else
                r.speed = math.max(effCap, r.speed - maxSpd * 0.65 * dt)
              end
            end
            -- Dezenter Steigungs- und Kurvenwiderstand (Kurven werfen leicht in den oberen Zugbereich zurueck)
            if (not isAirborne) and (not starActive) and (not onJumpZone) then
              if slopeNow > 0.06 then
                r.speed = math.max(maxSpd * 0.35, r.speed - PHYS.slopeDrag(slopeNow) * maxSpd * dt)
              end
              if (not G.drifting) and math.abs(rawSteer) > 0.55 and r.speed > effCap * 0.90 then
                r.speed = math.max(effCap * 0.91, r.speed - maxSpd * 0.14 * (math.abs(rawSteer) - 0.55) * dt)
              end
            end
          end
        end

        local steerInput = rawSteer
        if G.drifting then
          -- Ein Drift ist immer eine Kurve: Lenken macht sie enger, Gegenlenken weiter, gerade wird sie nie
          local along = steerInput * G.driftDir
          steerInput = G.driftDir * (DRIFT_TURN + ((along >= 0) and DRIFT_TIGHTEN or DRIFT_WIDEN) * along)
          -- In der langsamen Klasse waere derselbe Einschlag ein engerer Bogen
          steerInput = steerInput * G.clamp(maxSpd / DRIFT_REF_SPD, 0.80, 1.10)
        end
        if sg and sg.slippery and not isAirborne then
          -- Einmal pro Runde und Eis-Zone ein Hinweis, falls die Strecke einen iceTxt hat
          local iceKey = r.lap * 16 + (sg.zone or 0)
          local tmIce = G.TRACKS[G.trackIdx]
          if tmIce and tmIce.iceTxt and G._iceBubbleKey ~= iceKey then
            G._iceBubbleKey = iceKey
            G.showBubble(G.trackQuip(pl.drv, "ice", tmIce.iceTxt), 1.4, G.C.padCyan)
          end
        end
        if sg and sg.slippery and not isAirborne and not G.drifting then
          steerInput = steerInput * 1.24
        end
        if spinning then steerInput = 0 end
        local yawWas = r.relYaw or 0
        local spdFrac = G.clamp(r.speed / maxSpd, offRoad and 0.32 or 0.15, 1.1)

        if G.use3d then
          if G.assistOn and not isAirborne then
            if math.abs(rawSteer) < 0.08 and math.abs(r.x) > 0.65 and not r.free then
              r.x = r.x - G.clamp(r.x * 0.85, -0.9, 0.9) * dt
            end
            -- Die Hilfe richtet das Kart gerade; im Drift wuerde sie es sonst geradeaus rutschen lassen
            -- (im freien Raum nur, solange niemand lenkt)
            if not G.drifting and not r.field and not ((r.free or G.freeDrive) and math.abs(rawSteer) >= 0.08) then G.FREE.straighten(r, math.exp(-1.6 * dt)) end
          end
          if G.gliderTimer > 0 then
            -- Traeges, geschmeidiges Segel-Banking: Kurven entstehen aus der Schraeglage!
            local bankRate = (math.abs(steerInput) > 0.05) and 3.4 or 2.8
            G.airRoll = G.airRoll + (steerInput - G.airRoll) * (1.0 - math.exp(-bankRate * dt))
            local turnSpd = 0.78 * kp.hndMul * kp.airTurn
            r.relYaw = r.relYaw + G.airRoll * turnSpd * spdFrac * dt
          else
            G.airRoll = G.airRoll * math.exp(-8.0 * dt)
            G.airPitch = G.airPitch * math.exp(-8.0 * dt)
            local turnSpd = (G.drifting and 1.18 or 1.25) * kp.hndMul
            r.relYaw = r.relYaw + steerInput * turnSpd * spdFrac * dt + G.FREE.turn(r, dt, steerInput)
          end
          -- Freier Raum (core/routes.lua): Hier halten nur die sichtbaren Waende auf
          local function roomBump(side, hard)
            local x, yaw = r.x, r.relYaw
            emitWallBump(r, side, hard, true, math.abs(r.x) + 0.06)
            r.x, r.relYaw = x, yaw
          end
          local roomStep, blocked = G.MEADOW.step(r, dt, maxSpd, isAirborne, roomBump)      -- freie Wiese (Strecke 9)
          if not roomStep then roomStep, blocked = G.ROUTES.roomStep(r, dt, maxSpd, roomBump) end
          if roomStep then
            playerDzStep = roomStep
            G.driftStuck, G.driftYaw = G.drifting and blocked and (G.driftStuck or 0) + dt or 0, nil
          else
          local cosR = math.cos(r.relYaw)
          local free = G.FREE.on(r)
          local go = free and r.speed - (r.rev or 0) or r.speed      -- negativ: Rueckwaertsgang
          local zMul = sg.zMul or 1.0   -- auf einer kuerzeren Route zaehlt jeder Meter mehr
          local dzStep = go * (free and cosR or math.max(0.20, cosR)) * dt * zMul
          local dTrackYaw = (sg.dYaw or 0) * (dzStep / G.SEG_LEN)
          local maxYaw = G.drifting and 0.82 or 1.15
          -- Mit Lenkhilfe fuehren schmale Wege das Kart ein Stueck mit in die Kurve (rt.lead)
          if r.route then dTrackYaw = dTrackYaw * (1 - G.ROUTES.leadNow(r)) end
          r.relYaw = G.FREE.limit(r, r.relYaw - dTrackYaw, yawWas, maxYaw, maxSpd, isAirborne)
          -- Dreht sich das Kart im Drift wirklich? Quer an einer Wand oder am Anschlag entlang zu rutschen laedt nichts
          if G.drifting and not isAirborne then
            local turned = (r.relYaw - (G.driftYaw or r.relYaw) + dTrackYaw) * G.driftDir
            G.driftStuck = (turned < 0.12 * dt) and (G.driftStuck or 0) + dt or 0
            G.driftYaw = r.relYaw
          else
            G.driftStuck, G.driftYaw = 0, nil
          end
          local worldStep = go * zMul * ((sg.ds or 4.8) / G.SEG_LEN) * dt
          local nextX = r.x + (worldStep * math.sin(r.relYaw)) / (sg.hw or 6.0)

          local prevX = r.x
          r.x = nextX
          -- Zuerst schauen, ob das Kart damit auf eine Abkuerzung (oder zurueck auf die Hauptstrecke) gerollt ist
          if r.low then
            G.VERGE.rideLow(r, sg, prevX, dt)
          elseif math.abs(nextX) > 1.0 and not isAirborne and G.ROUTES.cross(r) then
            sg = G.ROUTES.segFor(r) or sg
            dzStep = go * (free and math.cos(r.relYaw) or math.max(0.20, math.cos(r.relYaw))) * dt * (sg.zMul or 1.0)
          else
            local side = (nextX < 0) and -1 or 1
            local wall = (side < 0) and sg.wallL or (side > 0) and sg.wallR or nil
            local mouth = G.ROUTES.mouth(sg, side, r)       -- vor einer Abkuerzung endet die Wand
            r.rtMerge = math.max(0, (r.rtMerge or 0) - dt)
            if isAirborne and wall and not mouth and (sg.closed or (sg.tunnel or 0) > 0 and not (sg.gap or sg.glide)) then -- zwischen Mauern: auch im Sprung nicht hindurch
              r.x = side * math.min(math.abs(nextX), math.max(wall - 0.02, math.abs(prevX) - 1.6 * dt))
            elseif isAirborne and sg.fenced and not mouth and not (sg.gap or sg.glide) then      -- Zaun neben dem Randstreifen: auch huepfend nicht hinueber
              local lim = wall or (side < 0 and sg.limL or sg.limR) or 2.45
              r.x = side * math.min(math.abs(nextX), math.max(lim - 0.02, math.abs(prevX) - 1.6 * dt))
            elseif isAirborne then
              local far = math.max(sg.airLim or 2.45, G.assistOn and 0 or AIR_FREE)      -- airLim: So breit ist die Landung
              r.x = G.clamp(nextX, -far, far)
            elseif mouth and nextX * side <= mouth then
              r.x = nextX
            elseif wall and nextX * side > wall then
              -- Von einer Abkuerzung gekommen oder ihre Einfahrt verpasst: sanft hereinschieben
              -- (soft: Dort liegt eine andere Fahrbahn daneben, man sieht also keine Wand, an der man abprallen koennte)
              if r.rtMerge > 0 or prevX * side > wall + 0.02 or side < 0 and sg.softL or side > 0 and sg.softR then
                r.x = side * math.max(wall - 0.02, math.abs(prevX) - 1.6 * dt)
                if math.sin(r.relYaw) * side > 0 then G.FREE.straighten(r, math.exp(-7.0 * dt)) end
              elseif not G.FREE.lean(r, side, wall, dt, maxSpd, prevX) then
                emitWallBump(r, side, math.abs(G.FREE.fold(r)) > 0.38 and r.speed > maxSpd * 0.55, true)
              end
            else
              G.VERGE.limit(r, sg, prevX, dt)
            end
          end
          if r.landLim then
            local over = math.abs(r.x) - r.landLim
            if over > 0 then r.x = r.x - ((r.x < 0) and -1 or 1) * math.min(over, r.landRate * dt) else r.landLim = nil end
          end
          playerDzStep = G.FREE.hold(r, r.z, r.z + dzStep) - r.z

          local canFall = (not isAirborne) and (not r.low) and (not sg.gap) and (not sg.glide) and (not sg.launchBoost)
                          and (G.gliderTimer <= 0) and ((G.airAlt or 0) <= 0.15) and ((sg.wy or 0) >= 4.0)
                          and (not sg.solidGround) -- Gelaende neben der Fahrbahn: kein Absturz
          if canFall and ((r.x < -1.28 and not sg.wallL) or (r.x > 1.28 and not sg.wallR)) then
            G.fallTimer = 1.15
            G.fallOnto = not r.route and G.VERGE.below(sg, r.x) or nil
            if G.PROG and not G.fallOnto then G.PROG.onFall() end
            G.R3H.airJumpId = nil
            G.fallSide = (r.x < 0) and -1 or 1
            G.fallDropY = 0.0
            G.fallVy = 2.0
            G.fallZ = r.z
            G.onCurb = false
            G.releaseDrift(false)
            sfx.play("spin")
            -- Absturz-Text: Fahrer-Spruch "fall" bzw. Strecken-Text fallTxt (optional)
            local tmFall = G.TRACKS[G.trackIdx]
            G.showBubble(G.trackQuip(r.drv, "fall", (tmFall and tmFall.fallTxt) or "WHOA!! ABGESTUERZT!"),
                         1.3, G.C.orange)
          end
          end
        else
          local effCurvePush = G.assistOn and (tier.curvePush * 0.45) or tier.curvePush
          local latSpd = (G.drifting and 2.55 or 3.25) * kp.hndMul
          r.x = r.x + steerInput * latSpd * spdFrac * dt
          r.x = r.x - sg.curve * (r.speed / maxSpd) * effCurvePush * ((sg.push2d and not G.drifting) and sg.push2d or 1.0) * dt
          if (G.trackIdx == 3) and math.abs(r.x) > 1.38 then
            emitWallBump(r, (r.x < 0) and -1 or 1, math.abs(r.steerVis) > 0.65, true)
          else
            r.x = G.clamp(r.x, -1.78, 1.78)
          end
        end

        local steerRate = (math.abs(steerInput) > 0.05) and 11.0 or 5.5
        r.steerVis = r.steerVis + (steerInput - r.steerVis) * (1.0 - math.exp(-steerRate * dt))

        -- Abseits bleibt man, solange man mag. Nur ein Spruch erinnert daran, dass die Bahn schneller ist.
        if offRoad and r.speed <= maxSpd * (kp.offCap + 0.02) then
          local before = r.stallTimer
          r.stallTimer = before + dt
          if before < OFF_QUIP and r.stallTimer >= OFF_QUIP then
            G.showBubble(G.trackQuip(pl.drv, "stall", (G.trackIdx >= 3) and G.TRACKS[G.trackIdx].stallTxt or G.getQuip(pl.drv, "stall")), 1.5, G.C.amber)
          end
        elseif not offRoad then
          r.stallTimer = 0
        end
        end
      elseif r.isRemote or ((G.MP.role == "client") and not r.isPlayer) then
        local rxAgo = now - (r.netRxAt or 0)
        if r.isRemote and rxAgo > 5.0 and G.MP.role == "host" then
          if math.abs(r.relYaw or 0) > 1.2 then r.relYaw = 0 end
          G.MEADOW.drop(r)
          r.isRemote, r.lostGuest = false, true      -- der Computer faehrt weiter, bis er sich wieder meldet
          r.netAlt, r.netAir, r.netSail, r.netDrift = nil, nil, nil, false
        elseif not r.mirrored then      -- mirrored: faehrt an diesem Geraet, core/duo.lua uebernimmt den Stand direkt
          G.GLIDE.place(r)
        end
      else
        if r.isPlayer then      -- eigenes Kart im Ziel: sanft geradeziehen und ausrollen
          cap = cap * G.FIN.pace()
          r.relYaw = (r.relYaw or 0) * math.exp(-3.0 * dt)
          r.safeTimer = 1.0     -- hinter der Linie trifft einen niemand mehr
        end
        G.AI.updateKart(r, idx, dt, now, maxSpd, rAccel, cap, sg, segIdx, baseCap, isFirstStep)
      end

      -- Streckenfortschritt & Rundenwertung
      local oldZ = r.z
      if not r.isRemote and not ((G.MP.role == "client") and not r.isPlayer) then
        r.z = r.z + ((r.isPlayer and G.use3d) and playerDzStep or (r.speed - (r.isPlayer and r.rev or 0)) * dt * (sg.zMul or 1.0))
        if r.z >= G.TRACK_LEN then
          r.z = r.z - G.TRACK_LEN
          if not r.finished then
            r.lap = r.lap + 1
            if r.isPlayer then
              if r.lap > G.TOTAL_LAPS then
                r.finished = true
                r.finishTime = G.raceTime
                r.totalZ = G.TOTAL_LAPS * G.TRACK_LEN + math.max(1, 50000 - r.finishTime * 100)
                G.computeSortedRaceRanks()
                G.finishMenuSave()
                if G.MP.active then
                  -- Im Multiplayer weiter simulieren & senden, bis alle menschlichen Fahrer im Ziel sind!
                  G.clientFinWait = 0
                  G.releaseDrift(false)
                  if sfx.engine then sfx.engine(r.kartIdx or 1, 0, 0, 0, 0, 0, false) end
                  sfx.play(r.rank <= 3 and "victory" or "lap")
                  G.showBubble(string.format("IM ZIEL! %d. PLATZ! Warte...", r.rank), 4.0, G.C.gold)
                else
                  -- Allein geht es fahrend weiter: ausrollen, jubeln, dann das Abschluss-Overlay (core/finish.lua)
                  PHYS.creditRace(r)
                  G.FIN.start(r)
                end
              elseif not G.FREE.lapKnown(r) then
                sfx.play("lap")
                if r.lap == G.TOTAL_LAPS then
                  G.finalLapBannerTimer = 2.2
                  sfx.play("victory")
                  if sfx.bgm_tempo then G.curBgmTempo = 1.10; sfx.bgm_tempo(1.10) end
                  G.showBubble("LETZTE RUNDE! TEMPO UP!", 1.8, G.C.orange)
                else
                  G.showBubble(string.format("RUNDE %d / %d!", r.lap, G.TOTAL_LAPS), 1.6, G.C.amber)
                end
              end
            elseif r.lap > G.TOTAL_LAPS then
              r.finished = true; r.finishTime = G.raceTime
            end
          end
        elseif r.z < 0 and (r.field or G.FREE.on(r)) then      -- rueckwaerts ueber die Ziellinie
          r.z = r.z + G.TRACK_LEN
          G.FREE.lapBack(r)
        elseif oldZ < 0 then
          r.z = r.z + G.TRACK_LEN
        end
      end
      if r.finished then
        r.totalZ = G.TOTAL_LAPS * G.TRACK_LEN + math.max(1, 50000 - (r.finishTime or G.raceTime) * 100)
      else
        r.totalZ = (r.lap - 1) * G.TRACK_LEN + (r.strayZ or r.z)
      end

      local plFalling = r.isPlayer and ((G.fallTimer or 0) > 0 or r.low ~= nil)   -- nichts auf der Bahn erreichbar
      local against = r.isPlayer and G.FREE.against(r)      -- Turbofelder und Rampen wirken nur in Fahrtrichtung
      if not against and not plFalling and sg.boost and math.abs(r.x - sg.boostLane) < (sg.boostHalf or 0.36) and not spinning then
        if r.isPlayer and r.boostTimer <= 0.1 then
          sfx.play("boost")
          G.spawnEmote(r, "star", 0.9)
          local bTxt = G.trackQuip(pl.drv, "boost", (G.trackIdx == 1) and G.getQuip(pl.drv, "boost") or G.TRACKS[G.trackIdx].boostTxt)
          G.showBubble(bTxt, 1.4, G.C.gold)
        end
        r.boostTimer = math.max(r.boostTimer, 1.65)
        r.squashY = -0.14
      end

      -- Ballon-Ring auf einer Flugstrecke: Durchflug in seiner Spur gibt Turbo (einmal je Runde)
      local ring = sg.airRing
      if ring and ring.kind == "turbo" and not against and not plFalling and math.abs(r.x - ring.lane) < (ring.half or 0.42) then
        r._ringLap = r._ringLap or {}
        if r._ringLap[segIdx] ~= r.lap then
          r._ringLap[segIdx] = r.lap
          r.boostTimer = math.max(r.boostTimer, 1.95)
          if r.isPlayer then
            sfx.play("boost")
            G.spawnEmote(r, "star", 0.9)
            G.showBubble(ring.txt or "BALLON-TURBO!", 1.2, G.C.gold)
          end
        end
      end

      G.ROUTES.advance(r)
      if not r.isRemote then G.EVENTS.step(r) end
      G.CLASSIC.step(r, oldZ, dt)
      local curSgAfter = G.ROUTES.segFor(r) or sg
      if r.isPlayer and (G.SPLASH.busy() or r.low or plFalling or against) then
        -- haengt im Wasser, faellt oder faehrt unten neben der Rampe: weder Absprung noch Landung
      elseif curSgAfter.launchBoost then
        if (not r.isPlayer) or math.abs(r.x) <= 0.85 then
          r.boostTimer = math.max(r.boostTimer, 1.95)
          r.speed = math.max(r.speed, maxSpd * 1.14)
        end
        if r.isPlayer and r._lastLaunchSeg ~= segIdx then
          r._lastLaunchSeg = segIdx
          if now - (G.takeOffAt or -9) > 0.6 then takeOff(now) end
          local nxtJId = curSgAfter.jumpId
          if not nxtJId then
            for look = 1, 8 do
              local ls = G.segs[((segIdx + look - 1) % G.NUM_SEGS) + 1]
              if ls and ls.jumpId then nxtJId = ls.jumpId; break end
            end
          end
          G.R3H.airJumpId = nxtJId
          if curSgAfter.ballistic then
            -- Rampensprung: die Strecke gibt die Wurfparabel vor, nur ein kleiner Abstoss
            G.airVy = math.max(G.airVy, 1.6)
            sfx.play("hop")
          else
            G.gliderTimer = math.max(G.gliderTimer, 2.8)
            G.shortGlide = false
            G.airVy = math.max(G.airVy, 7.4)
            G.airAlt = math.max(G.airAlt, 0.55)
            G.gliderOpen = math.max(G.gliderOpen, 0.04)
            if G.hopZ < 14 then G.hopVz = 235 end
            sfx.play("glider")
          end
          local tmLaunch = G.TRACKS[G.trackIdx]
          local launchTxt = curSgAfter.launchTxt or (tmLaunch and tmLaunch.launchTxt)
          if launchTxt then
            G.showBubble(r.route and launchTxt or G.trackQuip(r.drv, "jump", launchTxt), 1.6, G.C.gold)
          elseif G.trackIdx == 6 and curSgAfter.zone == 2 then
            G.showBubble("KATZENLEITER-GLEITER!", 1.5, G.C.padCyan)
          elseif G.trackIdx == 7 then
            G.showBubble("FISCHTHEKEN-MEGA-SPRUNG!!", 1.6, G.C.gold)
          else
            G.showBubble("MEGA-FLUGSPRUNG!!", 1.6, G.C.gold)
          end
        end
      elseif curSgAfter.glide or curSgAfter.gap then
        if r.isPlayer then
          local jId = curSgAfter.jumpId or G.R3H.airJumpId
          G.R3H.airJumpId = jId
          local jz = (G.R3H.jumps and jId) and G.R3H.jumps[jId] or nil
          if curSgAfter.gap and jz and jz.minSpd > 0 and r.speed < maxSpd * jz.minSpd and r.boostTimer <= 0
             and not G.VERGE.nearLanding(r, segIdx) then
            backToJump(r, jz)
          elseif not curSgAfter.ballistic then
            G.gliderTimer = math.max(G.gliderTimer, 0.45)
          elseif curSgAfter.gap and G.balFlight == nil and not G.balGlide then
            G.balFlight = 0.0   -- Kante verlassen: Uhr fuer das Oeffnen des Schirms
          end
        end
      elseif r.isPlayer and G.R3H.airJumpId then
        local jz = G.R3H.jumps and G.R3H.jumps[G.R3H.airJumpId] or nil
        -- Neben der Landezone ist Wiese: dort rollt man einfach weiter (und wird gebremst). Nur Wasser und Abgrund
        -- schicken zurueck, und auch das hoechstens zweimal: beim dritten Mal kommt man mit einem blauen Auge davon.
        local soft = curSgAfter.solidGround
        local missed = jz and math.abs(r.x) > jz.landHalfX and (not soft or G.VERGE.overWater(r))
        G.R3H.jumpMiss = missed and (G.R3H.jumpMiss or 0) + 1 or 0
        if missed and G.R3H.jumpMiss <= 2 then
          if soft or jz.splash then G.SPLASH.start(r, function() backToJump(r, jz) end) else backToJump(r, jz) end
        else
          if missed then
            G.R3H.jumpMiss = 0
            r.speed = r.speed * 0.6
            G.showBubble("PUH! GERADE NOCH ERWISCHT!", 1.5, G.C.amber)
          end
          if soft and math.abs(r.x) > 1.2 then G.showBubble("DANEBEN GELANDET! ZURUECK AUF DIE BAHN!", 1.5, G.C.amber) end
          local wallHere = (r.x < 0) and curSgAfter.wallL or (r.x > 0) and curSgAfter.wallR or nil
          local lim = soft and not wallHere and math.max(1.02, G.VERGE.edge(curSgAfter, r.x) - 0.05) or 1.02
          if math.abs(r.x) > lim then               -- neben der Bahn gelandet: im Ausrollen hereinschieben statt versetzen
            r.landLim, r.landRate = lim, (math.abs(r.x) - lim) / 0.4
            r.rtMerge = math.max(r.rtMerge or 0, 0.9)
          end
          G.gliderTimer = math.min(G.gliderTimer, 0.95)
          G.R3H.airJumpId = nil
          if jz and jz.thud then                    -- ohne Gleitschirm gelandet: es rumst
            r.squashY = 0.25
            G.camShake = math.max(G.camShake or 0, 0.22)
            sfx.play("hop")
          end
        end
      end
      if not curSgAfter.launchBoost and r.isPlayer then r._lastLaunchSeg = nil end

      if r.isPlayer and curSgAfter.crest and not against and not plFalling and not spinning and not r.low
         and G.airAlt <= 0 and G.gliderTimer <= 0 and (G.hopZ < 8 or pressedJustNow(now)) then
        local lift = PHYS.crestLift(curSgAfter, r.speed)
        if lift then startShortFlight(lift, now) end
      end

      if not plFalling and not against and sg.jumpRamp and math.abs(r.x - sg.rampLane) < (sg.rampHalf or 0.38) and not spinning then
        if r.isPlayer and (G.hopZ < 8 or pressedJustNow(now)) and G.airAlt < 0.25 then
          local mega = (sg.megaRamp == true)
          if G.use3d and r.speed > maxSpd * RAMP_SPEED then
            startShortFlight(mega and 6.2 or sg.rampLift or 4.5, now)   -- mit Schwung: abheben und gleiten
          else
            takeOff(now)
            G.hopVz = mega and 375 or ((G.trackIdx == 4) and 340 or 295)
            G.airVy = math.max(G.airVy, mega and 6.2 or sg.rampLift or 4.5)
            G.airAlt = math.max(G.airAlt, 0.18)
          end
          r.boostTimer = math.max(r.boostTimer, 1.35)
          sfx.play("hop")
          local jTxt = sg.rampTxt or ((G.trackIdx == 4) and "FLUG-SPRUNG IM MONDSCHEIN!" or G.trackQuip(pl.drv, "jump"))
          G.showBubble(jTxt, 1.5, G.C.gold)
        elseif not r.isPlayer then
          r.boostTimer = math.max(r.boostTimer, 1.35)
        end
      end

      -- Pfuetze: gewertet wird nur die erste Beruehrung mit dem Boden. `inPuddle` bleibt gesetzt, bis das Kart ganz draussen ist.
      if not (sg.puddle and math.abs(r.x - sg.puddleLane) < PUDDLE.half + (r.inPuddle and PUDDLE.margin or 0)) then
        r.inPuddle = nil
      elseif not r.inPuddle and not plFalling and not PHYS.isAloft(r) then
        r.inPuddle = true
        local dry = sg.pothole and G.ATMO.fill() < 0.3                   -- Schlagloch ohne Wasser (render/shapes3d.lua)
        local sound = dry and "bump" or "splash"
        if not starActive and not spinning and r.blinkTimer <= 0 and not PUDDLE.wade(r, maxSpd, sound) then
          local spun = absorbOrSpin(r, 1.05, 0.55, dry and "RUMMS! SCHLAGLOCH!" or G.trackQuip(r.drv, "puddle", (G.trackIdx >= 3) and G.TRACKS[G.trackIdx].puddleTxt or G.getQuip(r.drv, "puddle")), G.C.blue)
          if not r.isPlayer then r.targetLane = (sg.puddleLane > 0) and -0.55 or 0.55
          elseif spun then
            if G.PROG then G.PROG.onPuddleHit() end
            sfx.play(sound)
          end
        end
      end

      if sg.hasBoxes then
        for _, slot in ipairs(sg.boxSlots or G.ALL_BOX_SLOTS) do
          local key = segIdx * 10 + slot
          if (G.boxRespawn[key] or 0) <= now and math.abs(r.x - G.LANES[slot]) < 0.28 then
            G.boxRespawn[key] = now + 4.5
            if not r.item then
              PHYS.giveRandomItem(r)
              if r.isPlayer then
                r.rouletteTimer = 0.55
                sfx.play("milk")
              end
            end
          end
        end
      end
    end

    -- 3) Kart-Kollisionen
    for i = 1, #G.racers do
      for j = i + 1, #G.racers do
        local a, b = G.racers[i], G.racers[j]
        local dz = PHYS.zDist(a.z, b.z)
        if math.abs(a.x - b.x) < 0.32 and G.ROUTES.sameRoad(a, b) and dz < 95 * throwRate(a) and not (G.WEAR.parked(a) or G.WEAR.parked(b)) then
          if a.starTimer > 0 and b.spinTimer <= 0 and b.blinkTimer <= 0 then
            if absorbOrSpin(b, 1.4, 0.4, nil, nil, i, "ram", "star") and not a.isPlayer then PHYS.playAt("spin", b) end
            if a.isPlayer then
              sfx.play("spin"); G.showBubble("Flausch-Rammstoss!", 1.1, G.C.gold)
              if G.MP.active and b.isRemote then G.MP.sendHit(j, i, "star") end
            end
          elseif b.starTimer > 0 and a.spinTimer <= 0 and a.blinkTimer <= 0 then
            if absorbOrSpin(a, 1.4, 0.4, nil, nil, j, "ram", "star") and not b.isPlayer then PHYS.playAt("spin", a) end
            if b.isPlayer then
              sfx.play("spin"); G.showBubble("Flausch-Rammstoss!", 1.1, G.C.gold)
              if G.MP.active and a.isRemote then G.MP.sendHit(i, j, "star") end
            end
          elseif not (PHYS.isAloft(a) or PHYS.isAloft(b)) then
            bumpKarts(a, b, dt)
          end
        end
      end
    end

    for i = 1, #G.racers do slideFromBump(G.racers[i], dt) end

    -- 4) Zielsuchende Wollknaeuel & Miau-Hupen-Wellen
    for hi = #G.hornWaves, 1, -1 do
      G.hornWaves[hi].life = G.hornWaves[hi].life - dt
      if G.hornWaves[hi].life <= 0 then table.remove(G.hornWaves, hi) end
    end

    local localSl = G.MP.localSlot()
    local minWarnDist = 1e9
    local warnProjX = nil
    local ownerTracking = false
    local baseYarnSpd = (tier and tier.yarnSpd) or math.max(4400, maxSpd * 2.30)
    -- Gewitterwolken (Entenkueken-Spezialitem) ueber dem Fuehrenden aktualisieren
    if G.stormCloudFx and #G.stormCloudFx > 0 then
      for si = #G.stormCloudFx, 1, -1 do
        local sc = G.stormCloudFx[si]
        sc.timer = sc.timer - dt
        if sc.timer <= 0.45 and not sc.zapped then
          sc.zapped = true
          local tgt = sc.target and G.racers[sc.target] or nil
          if tgt and tgt.boostTimer > 0.15 then
            -- Wer gerade mit Turbo faehrt, ist schneller als der Blitz
            PHYS.playAt("bump", tgt)
            if tgt.isPlayer then G.showBubble("DEM BLITZ DAVONGEFAHREN!", 1.4, G.C.gold) end
          elseif tgt then
            if absorbOrSpin(tgt, 1.55, 0.38, "ZAPP!! ENTCHEN-GEWITTER!", G.C.gold, sc.owner, "storm") then
              PHYS.playAt("spin", tgt)
              if tgt.isPlayer then G.camShake = math.max(G.camShake or 0, 0.28) end
            end
          end
        end
        if sc.timer <= 0 then table.remove(G.stormCloudFx, si) end
      end
    end
    for yi = #G.yarns, 1, -1 do
      local y = G.yarns[yi]
      y.life = y.life - dt
      y.route = G.ROUTES.at(y.route, y.z)
      local prevZ = y.z
      if y.kind == "soccer" or y.kind == "beachball" then
        local beach = (y.kind == "beachball")      -- gross, langsam, trifft bis zu drei Karts
        local ballSpd = beach and maxSpd * 1.55 or math.max(baseYarnSpd * 1.10, maxSpd * 2.1)
        local stepZ = ballSpd * throwRate(y) * dt
        y.z = (y.z + stepZ) % G.TRACK_LEN
        if not G.SHOT.guide(y, prevZ, dt, now) then y.x = y.x + (y.vx or 0.6) * dt end
        if y.x > 0.92 then y.x = 0.92; y.vx = -math.abs(y.vx or 0.6)
        elseif y.x < -0.92 then y.x = -0.92; y.vx = math.abs(y.vx or 0.6) end
        for ri = 1, #G.racers do
          if ri ~= y.owner and G.racers[ri].route == y.route and not (beach and y.seen[ri]) then
            local r = G.racers[ri]
            local prevRel = (r.z - prevZ + G.TRACK_LEN) % G.TRACK_LEN
            local dz = math.abs(r.z - y.z)
            if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
            if (dz < 150 or prevRel <= stepZ + 150) and math.abs(r.x - y.x) < (beach and 0.60 or 0.52) and not jumpedOver(y, r) then
              if absorbOrSpin(r, beach and 1.4 or 1.9, beach and 0.42 or 0.30, beach and "BOING!! WASSERBALL!" or "TOOOOR!! VOLLTREFFER!", G.C.green, y.owner, "ball", beach and "beach_ball" or "soccer_shot") then
                PHYS.playAt("spin", r)
                if y.owner == localSl and G.PROG then G.PROG.onYarnHit() end
              end
              if beach then
                y.seen[ri], y.hits, y.vx = true, y.hits + 1, -y.vx
                if y.hits >= 3 then y.life = 0; break end
              else
                y.life = 0; break
              end
            end
          end
        end
      else
        local isSnow = (y.kind == "snowball")
        local hitMsg = isSnow and "BRRR! EINGEFROREN!" or "Wollknaeuel-Volltreffer!"
        local hitCol = isSnow and G.C.padCyan or G.C.pink
        local tgt = (y.target and G.racers[y.target]) or nil
        local yarnSpd = isSnow and (baseYarnSpd * 1.12) or baseYarnSpd
        if tgt then
          y.route = chaseRoad(y, tgt)   -- die Verfolgung geht auch in die Abkuerzung
          yarnSpd = math.max(yarnSpd, (tgt.speed or 0) + maxSpd * (isSnow and 1.05 or 0.95))
          local relD = (tgt.z - y.z + G.TRACK_LEN) % G.TRACK_LEN
          if y.target == localSl and relD < minWarnDist then
            minWarnDist = relD
            warnProjX = y.x
          end
          if y.owner == localSl then ownerTracking = true end
        end
        local stepZ = yarnSpd * throwRate(y) * dt
        y.z = (y.z + stepZ) % G.TRACK_LEN
        if tgt then
          local prevRel = (tgt.z - prevZ + G.TRACK_LEN) % G.TRACK_LEN
          local latRate = (prevRel < 900) and 14.0 or 8.0
          if not G.SHOT.guide(y, prevZ, dt, now, prevRel) then y.x = y.x + (tgt.x - y.x) * (1.0 - math.exp(-latRate * dt)) end
          local dz = math.abs(tgt.z - y.z)
          if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
          if (dz < 140 or prevRel <= stepZ + 140) and math.abs(tgt.x - y.x) < 0.48 and not jumpedOver(y, tgt) then
            if absorbOrSpin(tgt, isSnow and 1.95 or 2.0, isSnow and 0.26 or 0.25, hitMsg, hitCol, y.owner, isSnow and "snow" or "yarn") then
              PHYS.playAt(isSnow and "splash" or "spin", tgt)
              if y.owner == localSl and G.PROG then G.PROG.onYarnHit() end
            end
            y.life = 0
          end
        else
          for ri = 1, #G.racers do
            if ri ~= y.owner and G.racers[ri].route == y.route then
              local r = G.racers[ri]
              local prevRel = (r.z - prevZ + G.TRACK_LEN) % G.TRACK_LEN
              local dz = math.abs(r.z - y.z)
              if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
              if (dz < 140 or prevRel <= stepZ + 140) and math.abs(r.x - y.x) < 0.44 and not jumpedOver(y, r) then
                if absorbOrSpin(r, isSnow and 1.95 or 2.0, isSnow and 0.26 or 0.25, hitMsg, hitCol, y.owner, isSnow and "snow" or "yarn") then
                  PHYS.playAt(isSnow and "splash" or "spin", r)
                  if y.owner == localSl and G.PROG then G.PROG.onYarnHit() end
                end
                y.life = 0
                break
              end
            end
          end
        end
      end
      if y.life > 0 then G.SHOT.sweep(y, prevZ, (y.z - prevZ) % G.TRACK_LEN, now) end      -- raeumt Fallen und Hindernisse weg
      if y.life <= 0 then table.remove(G.yarns, yi) end
    end

    -- Zielsucher-Audio fuer Ziel (dringliche Warnung) & Schuetzen (dezentes Tracking-Ping)
    G.homingWarnCd = math.max(0, (G.homingWarnCd or 0) - dt)
    G.homingTrackCd = math.max(0, (G.homingTrackCd or 0) - dt)
    if minWarnDist < 12000 then
      local urg = G.clamp(1.0 - (minWarnDist / 12000.0), 0.0, 1.0)
      G.homingWarnActive = true
      G.homingWarnUrgency = urg
      G.homingWarnX = (warnProjX or 0) - (pl and pl.x or 0)
      if G.homingWarnCd <= 0 then
        sfx.play("homing_warn")
        G.homingWarnCd = 0.48 - 0.34 * urg
      end
    else
      G.homingWarnActive = false
      G.homingWarnUrgency = 0
      G.homingWarnX = 0
    end
    if ownerTracking and G.homingTrackCd <= 0 and not G.homingWarnActive then
      sfx.play("homing_track")
      G.homingTrackCd = 0.34
    end

    G.SHOT.update(dt)
    G.BEACH.update(dt, absorbOrSpin)
    G.LASSO.update(dt)
    G.WEAR.update(dt)

    -- 5) Fallen auf der Bahn (Napf, Bausteine, Koederbox, Eis, Krabbe)
    for ti = #G.traps, 1, -1 do
      local tr = G.traps[ti]
      tr.life = tr.life - dt
      if tr.kind == "crab" then tr.x = G.BEACH.crabLane(tr) end      -- flitzt quer ueber die Bahn
      local hitW, reach, msg, msgC, spinT, spdM, hitSnd = table.unpack(TRAPS[tr.kind or "napf"] or TRAPS.napf)
      reach = reach * throwRate(tr)
      for ri = 1, tr.life > 0 and #G.racers or 0 do
        local r = G.racers[ri]
        if r.route == tr.route and r.spinTimer <= 0 and r.starTimer <= 0 and r.blinkTimer <= 0 and not PHYS.isAloft(r) then
          local dz = PHYS.zDist(r.z, tr.z)
          if dz < reach and math.abs(r.x - tr.x) < hitW then
            if absorbOrSpin(r, spinT, spdM, msg, G.C[msgC], tr.owner, "trap", TRAPS.ITEM[tr.kind or "napf"]) then
              PHYS.playAt(hitSnd, r)
            end
            tr.life = 0
            break
          end
        end
      end
      if tr.life <= 0 then table.remove(G.traps, ti) end
    end

    -- 5b) Patrouillierende Saugroboter
    if #G.vacuums > 0 then
      for _, v in ipairs(G.vacuums) do
        local vx = math.sin(G.EVENTS.now(now) * 1.45 + v.phase) * 0.72
        for ri = 1, v.away and 0 or #G.racers do
          local r = G.racers[ri]
          local dz = r.route and 1e9 or math.abs(r.z - v.z)
          if dz > G.TRACK_LEN * 0.5 then dz = math.abs(G.TRACK_LEN - dz) end
          if r.isPlayer then
            if dz < 95 and math.abs(r.x - vx) < 0.34 and G.hopZ < 24 and r.starTimer <= 0 and r.blinkTimer <= 0 and r.spinTimer <= 0 then
              if absorbOrSpin(r, 1.05, 0.52, G.getQuip(pl.drv, "vacHit"), G.C.padCyan) then
                sfx.play("hiss")
                if G.PROG then G.PROG.onVacHit() end
              end
              v.alertedLap = r.lap
            elseif dz < 130 and math.abs(r.x - vx) >= 0.36 and v.alertedLap ~= r.lap then
              v.alertedLap = r.lap
              G.showBubble(G.getQuip(pl.drv, "vacOk"), 1.3, G.C.teal)
            end
          elseif dz < 88 and math.abs(r.x - vx) < 0.32 and r.starTimer <= 0 and r.spinTimer <= 0 and r.blinkTimer <= 0 then
            absorbOrSpin(r, 0.9, 0.62, nil, nil)
            r.targetLane = (vx > 0) and -0.55 or 0.55
          end
        end
      end
    end

    -- 5c) Dynamische 3D-Hindernisse (Ausflug & Supermarkt!)
    if #G.dynObs > 0 then
      for _, ob in ipairs(G.dynObs) do
        local ox, state = G.evalDynObsX(ob, now)
        local hitHalf = ob.half or ((ob.kind == "garageCar" or ob.kind == "smCart") and 0.42 or 0.34)
        for ri = 1, (ob.away or ob.pose and state ~= "live") and 0 or #G.racers do
          local r = G.racers[ri]
          local dz = r.route and 1e9 or math.abs(r.z - ob.z)
          if dz > G.TRACK_LEN * 0.5 then dz = math.abs(G.TRACK_LEN - dz) end
          -- Wassernapf (Strecke 11): dieselben Regeln wie eine Pfuetze. wet = schon gewertet oder nur durchgeholpert
          local wet = false
          if ob.kind == "bowl" then
            local out = r.inBowl == ob and PUDDLE.margin or 0
            if dz >= (r.isPlayer and 96 or 90) + out * 100 or math.abs(r.x - ox) >= hitHalf + out then
              if r.inBowl == ob then r.inBowl = nil end
            elseif r.inBowl == ob then
              wet = true
            elseif not (r.isPlayer and (G.hopZ >= 16 or G.gliderTimer > 0)) then
              r.inBowl = ob
              wet = r.starTimer > 0 or r.blinkTimer > 0 or r.spinTimer > 0 or PUDDLE.wade(r, maxSpd, "splash")
            end
          end
          if wet then
            if r.isPlayer then ob.alertedLap = r.lap end
          elseif ob.prize then
            if dz < 110 and math.abs(r.x - ox) < hitHalf and r.spinTimer <= 0 then
              if PHYS.ownsRacer(r) then G.EVENTS.collect(r, ob) else ob.takenTurn = ob.turn end
            end
          elseif r.isPlayer then
            local hopped = ob.low and G.hopZ >= 16
            if dz < 96 and math.abs(r.x - ox) < hitHalf and not hopped and G.gliderTimer <= 0 and r.starTimer <= 0 and r.blinkTimer <= 0 and r.spinTimer <= 0 then
              local obHit = ob.hitKey and G.trackQuip(r.drv, ob.hitKey, ob.hitTxt) or ob.hitTxt
              if absorbOrSpin(r, 0.90, 0.48, obHit, G.C.amber) then sfx.play("hiss") end
              ob.alertedLap = r.lap
            elseif dz < 130 and (math.abs(r.x - ox) >= hitHalf or hopped) and ob.alertedLap ~= r.lap then
              ob.alertedLap = r.lap
              G.showBubble(ob.okKey and G.trackQuip(r.drv, ob.okKey, ob.okTxt) or ob.okTxt, 1.3, G.C.green)
            end
          elseif dz < 90 and math.abs(r.x - ox) < hitHalf and r.starTimer <= 0 and r.spinTimer <= 0 and r.blinkTimer <= 0 then
            absorbOrSpin(r, 0.85, 0.62, nil, nil)
            r.targetLane = (ox > 0) and -0.58 or 0.58
          end
        end
      end
    end

    -- 6) Platzierungen sortieren & Emote bei Ueberholen
    -- (einmal je Bild genuegt; Zwischenschritte gibt es nur bei niedriger Bildrate)
    if isFirstStep or G.MP.active or not G.lastSorted then G.lastSorted = G.computeSortedRaceRanks() end
    local sortedAll = G.lastSorted
    G.FUN.update(dt)

    -- Multiplayer: Der Host wertet erst, wenn alle Menschen im Ziel sind. Auf Computergegner wartet niemand, auch nicht
    -- auf Karts, die der Computer von einem verschwundenen Mitspieler uebernommen hat. Sonst beendet nur der Host von Hand
    -- ("Rennen jetzt beenden" im Pausenmenue, MP.endNow).
    if G.MP.active and G.state == "race" then
      if G.MP.role == "host" and not G.mpFinishSent then
        local allFin = #G.MP.stillDriving() == 0
        if allFin or G.MP.endNow then
          G.MP.endNow = false
          G.mpFinishSent = true
          if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
          sfx.stop()
          G.MP.sendFinishSync(sortedAll)
          PHYS.creditRace(pl)
          if G.gpActive then
            G.spawnConfetti()
            for rk, sr in ipairs(sortedAll) do
              local pts = G.GP_POINTS[rk] or 1
              G.gpTotals[sr.drv] = (G.gpTotals[sr.drv] or 0) + pts
              G.gpLastPts[sr.drv] = pts; G.gpLastRank[sr.drv] = rk
            end
            G.sortGpStandingsOrder()
            G.state = "gp_standings"
            G.MP.endFocus = 1
            G.MP.sendGpSync("gp_standings")
            sfx.play((pl and pl.rank <= 3) and "victory" or "clear")
            game.set_hud(string.format("WLAN %s %d/%d · %d. Platz!", G.gpCupName or "Cup", G.gpRaceIdx, G.getActiveGpCount(), (pl and pl.rank) or 1))
          else
            G.UI.enterRaceFinish(sortedAll)
          end
          return
        end
      elseif G.MP.role == "client" and pl and pl.finished then
        -- Der Host meldet das Ende. Nur wenn er ganz verstummt ist, rechnet dieses Geraet selbst ab.
        if now - (G.MP.lastPacketAt or now) > 6.0 then
          PHYS.creditRace(pl)
          if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
          sfx.stop()
          if G.gpActive then
            G.spawnConfetti(); G.state = "gp_standings"; G.MP.endFocus = 1
          else
            G.UI.enterRaceFinish(sortedAll)
          end
          return
        end
      end
    end

    if pl and (not pl.finished) and pl.rank < G.prevPlRank and G.raceTime > 2.5 and (now - G.lastPassQuipAt) > 4.5 then
      G.lastPassQuipAt = now
      G.spawnEmote(pl, "cheer", 1.1)
      G.showBubble(G.trackQuip(pl.drv, "pass"), 1.4, G.C.green)
    end
    if pl then G.prevPlRank = pl.rank end

    -- 4-Band Sportwagen-Getriebe + NOS / Blow-Off / Fehlzuendungen / Tunnel-Echo
    if sfx.engine and pl and not G.TVSOUND.afterFinish(pl, maxSpd, now) then
      if (pl.finished and not G.FIN.active) or G.MP.paused or G.state ~= "race" then
        sfx.engine(pl.kartIdx or 1, 0, 0, 0, 0, 0, false, 0, 0)
        if sfx.engine_rival then
          sfx.engine_rival(1, 1, 0, 0, 1.0, false)
          sfx.engine_rival(2, 1, 0, 0, 1.0, false)
        end
        G.engPrevBoost = false
      else
        local KART_GEARS = {
          [1] = { 0.44, 0.68, 0.86, 1.06, 1.36 }, -- Klassik-Flitzer F1 V10 (4 lange + Boost-G5)
          [2] = { 0.46, 0.70, 0.90, 1.12, 1.44 }, -- Zoomie-GT 6-Zyl (4 lange + Boost-G5)
          [3] = { 0.43, 0.70, 1.04, 1.34 },       -- Karton-Racer 50cc Schalt-Moped (3 knackige Gaenge + Boost-G4)
          [4] = { 0.48, 0.75, 1.06, 1.38 },       -- Kratzbaum-Buggy V8 (3 lange + Boost-G4)
          [5] = { 0.44, 0.69, 0.88, 1.06, 1.38 }, -- Turbo-Gokart 125cc 2-Takt (4 knackige Gaenge + Boost-G5)
          [6] = { 1.06, 1.42 },                   -- Lachs-Wagen (stufenlos + Boost)
          [7] = { 1.06, 1.42 },                   -- Saug-Jet (stufenlos + Boost)
          [8] = { 1.06, 1.42 },                   -- Kufen-Express (stufenlos + Boost)
          [9] = { 1.06, 1.42 },                   -- Traum-Rakete (stufenlos + Nachbrenner)
          [10] = { 0.26, 0.40, 0.56, 0.73, 0.90, 1.06, 1.42 }, -- Kaiserwanne (6 kurze Gaenge = 6 Quaken + Boost)
          [11] = { 1.06, 1.42 },                  -- Moewenschreck (Aussenborder, stufenlos + Boost)
        }
        local voice = G.MODS.perf(pl)
        local kIdx = voice.bank
        local isF1         = (kIdx == 1)
        local isGT         = (kIdx == 2)
        local isMoped      = (kIdx == 3)
        local isKart5      = (kIdx == 5)
        local isContinuous = (kIdx >= 6)
        local isProp       = true
        local shiftDur = isContinuous and 0.025 or (isF1 and 0.048 or (isGT and 0.062 or (isKart5 and 0.052 or (isMoped and 0.078 or 0.072))))
        local blipDur  = isContinuous and 0.045 or (isF1 and 0.085 or (isGT and 0.095 or (isKart5 and 0.088 or (isMoped and 0.105 or 0.100))))
        local loMul    = (isF1 or isKart5) and 0.66 or 0.74
        local gears    = voice.gears or KART_GEARS[kIdx]
        G.engMaxGear = #gears
        local g = G.clamp(G.engGear or 1, 1, #gears)
        local spd01 = G.clamp(pl.speed / math.max(maxSpd, 1) * voice.voiceSpd, 0, 1.50)   -- Anteil am eigenen Hoechsttempo, siehe core/mods.lua
        local function calcGearRpm(gg)
          local hi = gears[gg]
          if isProp then
            return G.clamp(0.16 + 0.82 * (spd01 / math.max(hi, 0.10)), 0.16, 1.14)
          end
          local lo = (gg == 1) and 0.0 or (gears[gg - 1] * loMul)
          return G.clamp(0.24 + 0.74 * ((spd01 - lo) / math.max(0.08, hi - lo)), 0.14, 1.14)
        end
        local rawRpm = (pl.spinTimer > 0) and 0.16 or calcGearRpm(g)

        local isBoostingNow = (pl.boostTimer > 0)
        if isBoostingNow and not G.engPrevBoost then
          if not G.QUACK.turbo(kIdx) then sfx.play("nos_hit") end
        elseif (not isBoostingNow) and G.engPrevBoost and (not isContinuous) then
          sfx.play("backfire")
        end
        G.engPrevBoost = isBoostingNow

        if (G.engGearHold or 0) > 0 then G.engGearHold = math.max(0, G.engGearHold - dt) end
        if (G.engShiftCut or 0) > 0 then G.engShiftCut = math.max(0, G.engShiftCut - dt) end
        if (G.engBlipTimer or 0) > 0 then G.engBlipTimer = math.max(0, G.engBlipTimer - dt) end
        local upThr = isProp and 0.95 or 0.94
        local dnThr = isProp and (brakeHeld and 0.64 or 0.56) or (brakeHeld and 0.50 or 0.38)
        local hasOverdrive = true
        local isAir = ((G.airAlt or 0) > 0.25 or G.gliderTimer > 0)
        local odBlock = hasOverdrive and (g == #gears - 1) and (not isBoostingNow) and (spd01 <= gears[g] * 0.97)
        local odDown  = hasOverdrive and (g == #gears) and (not isBoostingNow) and (spd01 <= (isMoped and 0.99 or (isGT and 1.10 or 1.03)))
        if (not isAir) and pl.spinTimer <= 0 and (not brakeHeld) and (not offGas) and (G.engGearHold or 0) <= 0 and (not odBlock) and rawRpm > upThr and g < #gears then
          g = g + 1
          G.engShiftCut = shiftDur
          G.QUACK.up(kIdx)
          G.engGearHold = isProp and 0.38 or 0.48
          G.engCruiseT = 0
          if voice.hiss or (isGT and isBoostingNow) then      -- beim Lkw zischt die Druckluft bei jedem Gang
            sfx.play("bov")
          elseif (kIdx == 1 or kIdx == 3 or kIdx == 4 or isKart5) and isBoostingNow then
            sfx.play("shift_pop")
          end
          if isProp then
            rawRpm = calcGearRpm(g)
          else
            local lo = (g == 1) and 0.0 or (gears[g - 1] * loMul)
            local hi = gears[g]
            rawRpm = G.clamp(0.50 + 0.26 * ((spd01 - lo) / math.max(0.08, hi - lo)), 0.48, 0.74)
          end
        elseif (not isAir) and pl.spinTimer <= 0 and (G.engGearHold or 0) <= 0 and (rawRpm < dnThr or odDown) and g > 1 then
          g = g - 1
          G.QUACK.down(kIdx, rawRpm)
          if not odDown then G.engBlipTimer = blipDur end
          G.engGearHold = odDown and 0.35 or (isProp and 0.22 or 0.32)
          G.engCruiseT = 0
          if odDown then G.engTopCreep = 0 end
          if brakeHeld and g >= 2 and (not isContinuous) then sfx.play("shift_pop") end
          if isProp then
            rawRpm = calcGearRpm(g)
          else
            rawRpm = math.min(1.00, rawRpm + 0.22)
          end
        end
        G.engGear = g

        local dv = (pl.speed - (G.engPrevSpd or pl.speed)) / math.max(dt, 0.01)
        G.engPrevSpd = pl.speed
        local segNow = G.ROUTES.segFor(pl)
        local slope = (segNow and segNow.ty) or 0
        local isAir = ((G.airAlt or 0) > 0.25 or G.gliderTimer > 0)
        local boost01 = isBoostingNow and 1.0 or 0.0
        local drift01 = G.drifting and G.clamp(0.45 + (G.driftCharge or 0) * 0.35, 0.0, 1.0) or 0.0
        local tunnel01 = (segNow and (segNow.tunnel or 0) > 0) and 1.0 or 0.0

        local loadTgt
        if brakeHeld or offGas then
          loadTgt = isProp and 0.12 or 0.10
          G.engCruiseT = 0
        elseif isAir then
          -- Ausgekuppeltes ruhiges Segeln (Ausnahme: Boost heult kurz auf!)
          loadTgt = isBoostingNow and 0.65 or 0.14
          if not isBoostingNow then
            local coastRpm = 0.30 + 0.06 * math.max(0, -(G.airPitch or 0))
            rawRpm = (G.engRpm or coastRpm) + (coastRpm - (G.engRpm or coastRpm)) * math.min(1.0, dt * 4.5)
          end
          G.engCruiseT = 0
        else
          loadTgt = G.clamp((isProp and 0.62 or 0.56) + (dv / math.max(accel, 1)) * voice.voiceAcc * 0.36 + slope * 1.4 + boost01 * 0.30, 0.24, 1.0)
          if math.abs(dv) < 48 and not G.drifting and boost01 <= 0 and math.abs(slope) < 0.04 then
            G.engCruiseT = math.min(3.5, (G.engCruiseT or 0) + dt)
            loadTgt = loadTgt * (1.0 - 0.22 * G.clamp((G.engCruiseT - 0.4) / 1.8, 0, 1))
          else
            G.engCruiseT = 0
          end
        end

        -- Langer asymptotischer Drehzahl-Anstieg bei Vollgas auf Geraden (alle 4 Karts, ohne Boost)
        if isProp and (not brakeHeld) and (not offGas) and (not isBoostingNow) and (not pl.postBoostTarget) and (not isAir) and pl.spinTimer <= 0 and spd01 >= (isGT and 0.96 or (isMoped and 0.91 or 0.93)) and math.abs(rawSteer) < 0.55 then
          G.engTopCreep = (G.engTopCreep or 0) + (1.0 - (G.engTopCreep or 0)) * math.min(1.0, dt * 0.18)
        else
          G.engTopCreep = math.max(0.0, (G.engTopCreep or 0) - dt * 1.4)
        end
        if isProp and (not isBoostingNow) and (G.engTopCreep or 0) > 0.001 then
          rawRpm = math.min(0.985, rawRpm + (G.engTopCreep or 0) * 0.038)
        end
        if (G.engCruiseT or 0) > 0.5 and (not isBoostingNow) and (not brakeHeld) then
          rawRpm = rawRpm + math.sin(now * 2.15) * 0.0045 * math.min(1.0, (G.engCruiseT or 0) * 0.5)
        end

        if (G.engBlipTimer or 0) > 0 then
          local bu = G.engBlipTimer / blipDur
          rawRpm = math.min(isProp and 1.12 or 1.10, rawRpm + (isProp and 0.16 or 0.18) * bu)
          loadTgt = math.max(loadTgt, (isProp and 0.92 or 0.85) * bu)
        end
        if boost01 > 0 then rawRpm = math.min(1.14, rawRpm + (isProp and 0.05 or 0.06)) end
        G.engRpm  = G.clamp(rawRpm, 0.14, 1.14)
        G.engLoad = loadTgt
        G.QUACK.step(kIdx, G.engRpm, loadTgt, pl.spinTimer > 0, dt)
        -- Cooler Drehzahlbegrenzer beim Turboboost (nur Verbrenner, nicht bei Saug-Jet/Kufen/Rakete/Einkaufswagen)
        local limiter01 = ((not isContinuous) and (not brakeHeld) and ((isBoostingNow and G.engRpm >= 0.985) or G.engRpm >= 1.04)) and 1.0 or 0.0
        G.engLimiter = limiter01
        local shift01 = G.clamp((G.engShiftCut or 0) / shiftDur, 0, 1)
        local air01 = isAir and G.clamp(0.45 + spd01 * 0.35 + math.max(0, -(G.airPitch or 0)) * 0.30, 0.20, 1.0) or 0.0
        local voiceRpm
        voiceRpm, shift01, limiter01 = G.QUACK.sing(kIdx, G.engRpm, shift01, limiter01, dt)
        sfx.engine(kIdx, voiceRpm * voice.pitch, G.engLoad, drift01, boost01, shift01, true, tunnel01, limiter01, air01)

        -- Gegner-Motoren (bis zu 2 naechste Karts: Distanz-Daempfung + Doppler; im geteilten Bild core/tv_sound.lua)
        if sfx.engine_rival and not G.TVSOUND.others(pl, maxSpd, now) then
          local top1, top2 = nil, nil
          local pwx, pwy, pwz = 0, 0, 0
          if G.use3d then pwx, pwy, pwz = G.evalTrack3D(pl.z, pl.x, pl.route) end
          local dMax = 58.0
          for _, rv in ipairs(G.racers) do
            if rv ~= pl and not rv.finished then
              local dz = rv.z - pl.z
              if dz > G.TRACK_LEN * 0.5 then dz = dz - G.TRACK_LEN
              elseif dz < -G.TRACK_LEN * 0.5 then dz = dz + G.TRACK_LEN end
              local dist
              if G.use3d then
                local rwx, rwy, rwz = G.evalTrack3D(rv.z, rv.x, rv.route)
                local dxw, dyw, dzw = rwx - pwx, rwy - pwy, rwz - pwz
                dist = math.sqrt(dxw * dxw + dyw * dyw + dzw * dzw)
              else
                local d2z = dz * 0.015
                local d2x = (rv.x - pl.x) * 2.2
                dist = math.sqrt(d2z * d2z + d2x * d2x)
              end
              if dist < dMax then
                local u = 1.0 - (dist / dMax)
                local gain = (u * math.sqrt(u)) * 0.80
                local rvSpd = rv.speed or 0
                local approach = 0.0
                if math.abs(dz) > 20.0 then
                  local signZ = (dz > 0) and 1.0 or -1.0
                  approach = (pl.speed - rvSpd) * signZ / math.max(maxSpd, 1)
                end
                local dop = G.clamp(1.0 + approach * 0.28, 0.76, 1.30)
                local rk, rRpm = G.TVSOUND.engineOf(rv, maxSpd)
                local ent = { gain = gain, k = rk, rpm = rRpm, dop = dop }
                if (not top1) or gain > top1.gain then
                  top2 = top1; top1 = ent
                elseif (not top2) or gain > top2.gain then
                  top2 = ent
                end
              end
            end
          end
          if top1 then sfx.engine_rival(1, top1.k, top1.rpm, G.QUACK.rivalGain(top1.k, top1.gain, now, 1), top1.dop, true)
          else sfx.engine_rival(1, 1, 0, 0, 1.0, false) end
          if top2 then sfx.engine_rival(2, top2.k, top2.rpm, G.QUACK.rivalGain(top2.k, top2.gain, now, 2), top2.dop, true)
          else sfx.engine_rival(2, 1, 0, 0, 1.0, false) end
        end
      end
    end

    if pl then
      -- Gold-Leckerli Sammelpruefung auf 3D-Strecken (Tracks 5..13)
      local trTreats = G.use3d and G.GOLD_TREATS and G.GOLD_TREATS[G.trackIdx]
      if trTreats and G.PROG and not pl.finished then
        for slot, trDef in ipairs(trTreats) do
          if not G.PROG.isTreatCollected(G.trackIdx, slot) then
            local tz = (trDef.segFrac or 0.25) * G.TRACK_LEN
            local dz = math.abs(pl.z - tz)
            if dz > G.TRACK_LEN * 0.5 then dz = G.TRACK_LEN - dz end
            if dz < 165 and math.abs(pl.x - (trDef.x or 0)) < 0.52 then
              G.PROG.onCollectTreat(G.trackIdx, slot)
              G.spawnEmote(pl, "star", 1.1)
            end
          end
        end
      end
      local baseIdx = (math.floor(pl.z / G.SEG_LEN) % G.NUM_SEGS) + 1
      G.FREE.hint(pl, dt)
      if G.use3d and not G.FREE.seen(pl) and (pl.lap == 1 or pl.route and pl.route.zone) then
        local zNow = G.ROUTES.segFor(pl, baseIdx).zone or 1
        if zNow ~= G.lastZoneId then
          G.lastZoneId = zNow
          local tmZone = G.TRACKS[G.trackIdx]
          local tbl = (tmZone and tmZone.zoneCallouts) or (G.trackIdx == 7) and G.Z7_CALLOUTS or ((G.trackIdx == 6) and G.Z6_CALLOUTS or G.Z5_CALLOUTS)
          local co = tbl and tbl[zNow]
          if co then G.showBubble(co, 1.5, G.C.amber) end
        end
      end
      G.skyScroll = G.skyScroll + (G.segs[baseIdx].curve or 0) * (pl.speed / maxSpd) * dt * 22.0
    end
  end
end
