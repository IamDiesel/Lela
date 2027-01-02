-- Lola-Kart 3D · Anzeigen im Rennen fuer einen Spieler: Rang, Runde, Tempo, Karte, Meldungen, Tasten
--
-- RACEHUD.draw(kart, zeit) zeichnet alles ueber dem fertigen Rennbild; im Splitscreen uebernimmt split_hud.lua.
-- RACEHUD.trafficLight(zeit) ist der Ampelstart, RACEHUD.guide(kart, zeit) die Tafel fuer Abkuerzungen.
return function(G)
  local C, MP, KIT = G.C, G.MP, G.KIT
  local HUD = {}
  G.RACEHUD = HUD
  local floor, sin, min, max, abs = math.floor, math.sin, math.min, math.max, math.abs
  local clamp = G.clamp

  -- Tafel mit farbigem Rand
  local function plate(x, y, w, h, rim, alpha)
    KIT.panel(x, y, w, h, 7, rim, alpha)
    KIT.panel(x + 1.5, y + 1.5, w - 3, h - 3, 6, KIT.PANEL, 255)
  end

  -- ===== Karte oben rechts und Abstaende darunter =====

  local function drawMap()
    KIT.panel(546, 6, 86, 78, 9, KIT.INK, 150)
    local tm = G.TRACKS[G.trackIdx]
    if G.use3d and tm and tm.drawMinimapDecor then
      tm.drawMinimapDecor()
    elseif G.use3d and G.trackIdx == 7 then
      gfx.rect(592, 31, 6, 22, C.silverDk)
      gfx.rect(610, 26, 4, 24, C.silverDk)
      gfx.rect(580, 20, 12, 8, C.silverDk)
      gfx.rect(578, 63, 18, 7, C.blue)
    elseif G.use3d and G.trackIdx == 6 then
      gfx.rect(565, 11, 27, 8, C.silverDk)
      gfx.rect(561, 23, 9, 13, C.z5TunSofaBg)
      gfx.rect(589, 36, 11, 14, C.silverDk)
      gfx.rect(604, 12, 12, 14, C.silverDk)
      gfx.rect(569, 47, 12, 9, C.amber)
      gfx.rect(554, 61, 68, 6, C.blue)
      gfx.rect(562, 20, 36, 11, C.shadow)
    end
    local step = 12
    for i = 1, G.NUM_SEGS, step do
      local p, q = G.mapPts[i], G.mapPts[(i + step - 1) % G.NUM_SEGS + 1]
      if p and q then
        gfx.line(p.x, p.y, q.x, q.y, C.white)
        gfx.line(p.x, p.y + 1, q.x, q.y + 1, C.white)
      end
    end
    for _, line in ipairs(G.ROUTES.mapLines()) do      -- Abkuerzungen in der Farbe ihrer Schwierigkeit, Umleitungen erst, wenn sie offen sind
      local hidden = (line.rt.detour or line.rt.parent) and not line.rt.open
      for k = 1, hidden and 0 or #line - 1 do
        gfx.line(line[k].x, line[k].y, line[k + 1].x, line[k + 1].y, C[line.col])
        gfx.line(line[k].x, line[k].y + 1, line[k + 1].x, line[k + 1].y + 1, C[line.col])
      end
    end
    if G.PARTY and G.PARTY.on then G.PARTY.GATE.onMap(function(p) return p.x, p.y end, 14) end
    for i = #G.racers, 1, -1 do
      local r = G.racers[i]
      local p = G.MEADOW.mapPoint(r) or G.mapPts[floor(r.z / G.SEG_LEN) % G.NUM_SEGS + 1]
      if r.route and r.route.zone and G.ROUTES.mapPoint then      -- weit weg von der Hauptstrecke: echter Ort
        local wx, _, wz = G.evalTrack3D(r.z, r.x, r.route)
        local mx, my = G.ROUTES.mapPoint(wx, wz)
        p = { x = mx, y = my }
      end
      if p then
        if r.isPlayer then gfx.circle(p.x, p.y, 5, C.white) end
        gfx.circle(p.x, p.y, r.isPlayer and 4 or 2, r.isPlayer and KIT.PINK or G.DRIVERS[r.drv].c565)
      end
    end
  end

  -- Vordermann (oben) und Verfolger (unten) mit Abstand in Sekunden, viermal je Sekunde neu gerechnet
  local gapAt, ahead, behind = 0, nil, nil

  local function gap(front, back, sign, who)
    if not front or not back or front.finished or back.finished then return nil end
    local ref = G.SPEED_TIERS[G.speedTier].maxSpd * 0.5      -- im Stand nicht ins Unendliche rechnen
    local s = max(0, front.totalZ - back.totalZ) / max(back.speed, ref)
    return { drv = who.drv, txt = (string.format("%s%.1f s", sign, min(s, 99.9)):gsub("%.", ",")) }
  end

  local function drawGaps(pl, now)
    if now >= gapAt or now < gapAt - 1.0 then
      gapAt = now + 0.25
      local a, b
      for _, r in ipairs(G.racers) do
        if r.rank == pl.rank - 1 then a = r elseif r.rank == pl.rank + 1 then b = r end
      end
      ahead, behind = a and gap(a, pl, "+", a), b and gap(pl, b, "-", b)
    end
    if G.state ~= "race" or pl.finished then return end
    if ahead then KIT.head(ahead.drv, 565, 87, 17) KIT.title(586, 92, ahead.txt, 7, KIT.WHITE, KIT.INK) end
    if behind then KIT.head(behind.drv, 565, 106, 17) KIT.title(586, 111, behind.txt, 7, KIT.SOFT, KIT.INK) end
  end

  -- ===== Rang, Runde, Tempo oben links =====

  --- Balken der Drehzahl (0 bis 1); limiter = am Begrenzer, blitzt weiss. Auch fuer das geteilte Bild (split_hud.lua).
  function HUD.rpmBar(x, y, w, h, rpm, limiter)
    rpm = clamp(rpm, 0.0, 1.0)
    local flash = limiter and floor(game.time() * 18) % 2 == 0
    KIT.panel(x, y, w, h, h / 2, KIT.INK, 190)
    KIT.panel(x + 2, y + 2, max(h - 4, (w - 4) * rpm), h - 4, (h - 4) / 2,
      flash and C.white or (rpm > 0.88 and C.red or (rpm > 0.70 and C.amber or C.green)))
  end

  local rankSeen, rankAt = nil, -9

  --- Kurzer Zustand unter dem Tempo: Schirm, Schild, Gruenstreifen, Hilfen
  local function statusLine(pl)
    if G.balGlide then return "Schirm offen!", C.padCyan end
    if G.gliderTimer > 0 then
      local pitch = G.airPitch or 0
      if pitch < -0.25 then return "Sturzflug, mehr Tempo!", C.gold end
      return pitch > 0.25 and "Hochziehen" or "Gleiten", C.padCyan
    end
    if G.IN.tilting then
      if G.imuBraking then return "Neigen: Bremse", C.red end
      if G.drifting then return "Neigen: Drift!", G.driftCol() end
      return G.assistOn and "Neigen, mit Lenkhilfe" or "Neigen", C.padCyan
    end
    if (pl.shieldTimer or 0) > 0 then return "Schild aktiv", C.amber end
    if abs(pl.x) > 1.06 and pl.starTimer <= 0 and not G.SPLASH.busy() then
      local seg = G.ROUTES.segFor(pl)
      local wall = seg and ((pl.x < 0 and seg.wallL) or (pl.x > 0 and seg.wallR))
      if not wall and not (seg and seg.gap) and not G.CLASSIC.isLane(pl) then return abs(pl.x) > 1.2 and "Im Gras: langsamer!" or "Randstreifen", C.amber end
    elseif G.assistOn then return "Lenkhilfe an", C.green end
  end

  local function zoneName(pl)
    if not G.use3d then return nil end
    local tm, seg = G.TRACKS[G.trackIdx], G.ROUTES.segFor(pl)
    local names = tm.zoneNames or (G.trackIdx == 7 and G.Z7_NAMES) or (G.trackIdx == 6 and G.Z6_NAMES) or G.Z5_NAMES
    return names[seg and seg.zone or 1]
  end

  local function drawStanding(pl, now)
    if rankSeen ~= pl.rank then rankAt = rankSeen and now or -9 rankSeen = pl.rank end
    local pop = floor(clamp(1 - (now - rankAt) / 0.35, 0, 1) * 5) * 2      -- beim Platzwechsel kurz groesser
    local col = pl.rank == 1 and KIT.YELLOW or KIT.WHITE
    local n = tostring(pl.rank)
    KIT.title(13, 12, n, 30 + pop, col, KIT.PINK_DK)
    local x = 17 + KIT.titleWidth(n, 30 + pop)
    KIT.title(x, 31, ".", 12, col, KIT.PINK_DK)
    x = max(56, x + 12)
    KIT.title(x, 13, string.format("Runde %d/%d", clamp(pl.lap, 1, G.TOTAL_LAPS), G.TOTAL_LAPS), 10, KIT.WHITE, KIT.INK)
    local kmh = floor(max(pl.speed, pl.rev or 0) * G.SPEED_TIERS[G.speedTier].kmhScale)
    KIT.title(x, 30, tostring(kmh), 10, pl.boostTimer > 0 and KIT.YELLOW or KIT.WHITE, KIT.INK)
    KIT.title(x + KIT.titleWidth(tostring(kmh), 10) + 4, 34, "km/h", 6, KIT.WHITE, KIT.INK)

    -- Drehzahl mit Gang: gruen, gelb, rot, am Begrenzer blitzt sie weiss
    HUD.rpmBar(12, 50, 124, 9, G.engRpm or 0.14, (G.engLimiter or 0) > 0.2)
    KIT.title(142, 51, (pl.rev or 0) > 0 and "R" or "G" .. (G.engGear or 1), 7, KIT.WHITE, KIT.INK)

    local txt, tcol = statusLine(pl)
    if not txt then txt, tcol = KIT.cap(zoneName(pl)), KIT.WHITE end
    if txt then KIT.title(13, 66, KIT.de(txt), 6.5, tcol, KIT.INK) end
    G.REPAIR.bar(MP.localSlot(), 12, 77, 124, 7)
  end

  -- ===== Meldungen =====

  local function drawBubble(pl)
    local txt = KIT.fit(KIT.de(G.bubbleTxt), 7.5, 286)
    local w = max(110, KIT.textWidth(txt, 7.5) + 38)
    local x = 370 - w / 2
    plate(x, 7, w, 22, G.bubbleCol)
    KIT.head(pl.drv, x + 5, 9, 18)
    KIT.text(x + 12 + w / 2, 14, txt, 7.5, KIT.WHITE, 0.5)
  end

  local function drawFinalLap(now)
    local wob = sin(now * 10) * 1.5
    KIT.title(340, 40 + floor(wob), "Letzte Runde!", 24, KIT.YELLOW, KIT.PINK_DK, 0.5)
    KIT.title(340, 72, "Alles geben!", 10, KIT.WHITE, KIT.INK, 0.5)
  end

  -- Ein Zielsucher ist unterwegs: Pfeil unten zeigt die Richtung, der Balken die Naehe
  local function drawHoming(now)
    local urg = G.homingWarnUrgency or 0
    local flash = floor(now * (4.0 + urg * 10.0)) % 2 == 0
    if flash then
      KIT.panel(306, 78, 128, 18, 8, KIT.RED)
      KIT.title(370, 83, "Achtung, Wolle!", 8, KIT.WHITE, nil, 0.5)
    end
    local x, y = clamp(320 + floor((G.homingWarnX or 0) * 140), 180, 460), 264
    KIT.panel(x - 34, y - 12, 68, 25, 8, KIT.INK, 190)
    for k = 0, 8 do gfx.line(x - k, y - 8 + k, x + k, y - 8 + k, flash and C.gold or C.red) end
    KIT.panel(x - 30, y + 6, max(4, 60 * clamp(urg, 0.08, 1.0)), 4, 2, urg > 0.65 and C.red or C.gold)
  end

  --- Tafel unter der Meldung (Text kommt aus core/routes.lua). Dringendes blinkt gross. Alles bleibt ueber dem Horizont,
  --- damit die Fahrbahn frei ist.
  function HUD.guide(pl, now)
    local txt, col, urgent, side, paws = G.ROUTES.guide(pl)
    if not txt then return end
    if paws then HUD.turnArrow(side, C[G.ROUTES.PAW_COL[paws]], now) end
    txt = KIT.de(txt)
    local size, h = urgent and 12 or 7.5, urgent and 26 or 20
    local arrow = side and 24 or 0
    local w = KIT.titleWidth(txt, size) + 24 + arrow
    local x, y = 370 - w / 2, 33
    local lit = urgent and floor(now * 9.0) % 2 == 0
    KIT.panel(x, y, w, h, 8, col)
    if not lit then KIT.panel(x + 2, y + 2, w - 4, h - 4, 6, KIT.PANEL) end
    KIT.title(x + 12 + (side == -1 and arrow or 0), y + (h - size) / 2, txt, size, lit and KIT.INK or KIT.WHITE)
    if side then      -- laufender Pfeil zur Seite der Abzweigung
      local ax = side < 0 and x + 8 or x + w - 22
      KIT.title(ax + side * (floor(now * 6.0) % 3), y + h / 2 - 5, side < 0 and "‹‹" or "››", 10, lit and KIT.INK or col)
    end
  end

  --- Grosser laufender Dreifachpfeil am Bildrand: gleich geht es hier zur Abkuerzung.
  function HUD.turnArrow(side, col, now)
    local cx, cy = side < 0 and 128 or 512, 122
    KIT.panel(cx - 46, cy - 25, 92, 50, 12, KIT.INK, 130)
    local step = floor(now * 7.0) % 3
    for k = 0, 2 do
      local x = cx + side * (k * 24 - 24)
      for w = 0, 6 do      -- Winkel aus Strichen: ueberall gleich schnell, ohne Sprite
        local x0 = x - side * (9 - w)
        gfx.line(x0, cy - 16, x0 + side * 14, cy, k == step and C.white or col)
        gfx.line(x0 + side * 14, cy, x0, cy + 16, k == step and C.white or col)
      end
    end
  end

  -- ===== Ampelstart =====

  --- Laeuft gerade der Start? Gruen leuchtet noch kurz nach dem Losfahren.
  function HUD.starting()
    return G.state == "countdown" or (G.state == "race" and (G.cdGreenFade or 0) > 0)
  end

  --- Die Ampel selbst, fuer jedes Bild dieselbe: Mitte cx, Oberkante y, Groesse k (1 = ganzes Bild, dann 48 x 108).
  --- hang = so weit ragt das Gehaeuse oben aus dem Bild.
  function HUD.lamps(cx, y, k, now, hang)
    local go, t = G.state == "race", G.cdTimer or 0
    hang = hang or 0
    KIT.panel(cx - 24 * k, y - hang, 48 * k, 108 * k + hang, 12 * k, KIT.INK, 235)
    KIT.panel(cx - 22 * k, y - hang + (hang > 0 and 0 or 2 * k), 44 * k, 106 * k + hang - (hang > 0 and 0 or 2 * k), 10 * k, KIT.PANEL)
    local lamps = {
      { on = not go and t >= 0.80 and t < 1.80, col = C.red,   dim = gfx.rgb(72, 22, 24) },
      { on = not go and t >= 1.80 and t < 2.80, col = C.gold,  dim = gfx.rgb(78, 62, 18) },
      { on = go or t >= 2.80,                   col = C.green, dim = gfx.rgb(20, 66, 36) },
    }
    for i, l in ipairs(lamps) do
      local cy, r = y + (22 + (i - 1) * 33) * k, (l.on and 15 + floor(sin(now * 16) * 2) / 2 or 13) * k
      KIT.panel(cx - r, cy - r, r * 2, r * 2, r, l.on and l.col or l.dim)
      if l.on then KIT.panel(cx - 8 * k, cy - 9 * k, 8 * k, 6 * k, 3 * k, C.white, 200) end
    end
  end

  --- Warnung bei Rot, auch fuer die Schilder im geteilten Bild
  function HUD.redHint() return (G.IN.manualGas and "Gas" or "Item") .. " erst bei Gelb!" end

  function HUD.trafficLight(now)
    local go, t = G.state == "race", G.cdTimer or 0
    HUD.lamps(320, 0, 1, now, 10)
    if go then
      KIT.title(320, 122, "Los!", 38, KIT.YELLOW, KIT.PINK_DK, 0.5)
      return
    end

    local txt, col = nil, KIT.WHITE
    if MP.active and not G.cdSyncReady then txt = "Warte auf Mitspieler" .. string.rep(".", 1 + floor(now * 2) % 3)
    elseif G.startRevActive then
      local grade = G.PHYS.startGrade()
      local early, sweet = grade == "early", grade == "rocket"
      KIT.panel(222, 116, 196, 14, 7, KIT.INK, 220)
      KIT.panel(225, 119, max(8, 190 * clamp((G.startRpm or 0) / 1.10, 0.04, 1.0)), 8, 4, early and C.red or (sweet and C.gold or C.padCyan))
      txt = early and "Zu früh, heiß gelaufen!" or (sweet and "Volle Kraft!" or "Gas!")
      KIT.title(320, 138, txt, 12, sweet and KIT.YELLOW or KIT.WHITE, KIT.INK, 0.5)
      return
    elseif G.IN.manualGas then      -- mit eigenem Gas gehoeren hier die Controller-Tasten hin
      local list = {}
      for _, j in ipairs({ { "gas", "Gas" }, { "drift", "Drift" }, { "brake", "Bremse" }, { "item", "Item" }, { "miau", "Miau" } }) do
        local key = G.PADS.keyFor(j[1])
        if key then list[#list + 1] = key .. " " .. j[2] end
      end
      txt = t < 1.4 and table.concat(list, "   ") or "Gas bei Gelb: Raketenstart!"
    elseif t < 1.4 then txt = "Tipp auf dein Kart: Miau!"
    elseif t >= 1.8 then txt = "Item-Taste: Raketenstart!"
    else txt = G.use3d and G.trackIdx % 2 == 1 and "Drift beim Absprung: Turbo!" or "Item-Taste: Motor hochdrehen!" end
    if floor(now * 5) % 2 == 0 then col = KIT.YELLOW end
    KIT.title(320, 120, txt, 10, col, KIT.INK, 0.5)
    if t >= 0.8 and t < 1.8 then KIT.title(320, 136, HUD.redHint(), 8, KIT.WHITE, KIT.INK, 0.5) end
  end

  -- ===== Tasten =====

  local function button(r, label, col, pressed, alpha)
    KIT.panel(r.x, r.y, r.w, r.h, 11, pressed and col or KIT.INK, pressed and 190 or alpha)
    KIT.panel(r.x + 5, r.y + r.h - 5, r.w - 10, 3, 1.5, col, 220)
    if label ~= "" then
      local h = min(12, r.h * 0.4)
      while h > 6 and KIT.titleWidth(label, h) > r.w - 8 do h = h - 1 end
      KIT.title(r.x + r.w / 2, r.y + r.h / 2 - h / 2, label, h, KIT.WHITE, nil, 0.5)
    end
  end

  -- Lenkpfeil als Dreieck
  local function steer(r, dir, pressed)
    KIT.panel(r.x, r.y, r.w, r.h, 16, pressed and KIT.BLUE or KIT.INK, pressed and 170 or 75)
    local cx, cy = r.x + r.w // 2, r.y + r.h // 2
    for k = 0, 25 do gfx.rect(cx + dir * (13 - k), cy - k // 2, 1, k // 2 * 2 + 1, C.white) end
  end

  local function driftLabel()
    local _, tier = G.driftTier(G.driftCharge)
    return tier and KIT.cap(tier.lbl) or "Drift!"
  end

  -- Item-Feld: Symbol gross in der Mitte, sonst nur ein leeres Feld
  local function itemField(pl, r, touch)
    local item = pl.rouletteTimer > 0 and "roulette" or pl.item
    if item then
      local s = r.h + 8
      KIT.panel(r.x + r.w / 2 - s / 2 - 2, r.y - 10, s + 4, s + 4, 11, KIT.WHITE)
      KIT.panel(r.x + r.w / 2 - s / 2, r.y - 8, s, s, 9, KIT.PANEL)
      KIT.icon(item, r.x + r.w / 2 - s / 2 + 3, r.y - 5, s - 6)
    else
      button(r, touch and "Item" or "", KIT.SOFT, G.inItem, 90)
    end
  end

  --- Driftbalken mit einem Abschnitt je Stufe: fuellt sich Abschnitt fuer Abschnitt, eine neue Stufe blitzt.
  function HUD.driftBar(x, y, w, h, charge, now)
    KIT.panel(x, y, w, h, h / 2, KIT.INK, 200)
    local n, from = #G.DRIFT_TIERS, 0
    local level = G.driftTier(charge)
    for i, t in ipairs(G.DRIFT_TIERS) do
      local sx, sw = x + 2 + (w - 4) * from / G.DRIFT_ULTRA, (w - 4) * (t.at - from) / G.DRIFT_ULTRA - (i < n and 2 or 0)
      local fill = clamp((charge - from) / (t.at - from), 0, 1)
      local col = i == 1 and C.padCyan or C[G.DRIFT_TIERS[i - 1].col]
      if level >= i then col = C[t.col] end
      if level > 0 and i <= level and floor(now * 14) % 2 == 0 then col = C.white end
      KIT.panel(sx, y + 2, sw, h - 4, 1.5, KIT.SOFT, 60)
      if fill > 0 then KIT.panel(sx, y + 2, max(2, sw * fill), h - 4, 1.5, col) end
      from = t.at
    end
  end

  local R_ITEM_PAD, R_DRIFT_PAD = { x = 578, y = 284, w = 50, h = 34 }, { x = 266, y = 302, w = 108, h = 12 }

  --- split = ueber dem geteilten Bild: Im Rennen bleibt das Item-Feld weg, es laege auf dem Kart. Das Item steht oben rechts im
  --- Fenster des Spielers, getippt wird weiter unten in der Mitte (G.PAD_ITEM). Am Start dreht das Feld den Motor hoch, da ist es zu sehen.
  local function drawButtons(pl, split)
    if G.PARTY and G.PARTY.on and G.PARTY.GATE.busy[MP.localSlot()] then return end       -- am Tor gilt der Knopf des Minispiels
    if MP.hideTouchButtons() then
      itemField(pl, R_ITEM_PAD, false)
      if G.drifting then
        local r = R_DRIFT_PAD
        KIT.title(320, r.y - 13, driftLabel(), 9, G.driftCol(), KIT.INK, 0.5)
        HUD.driftBar(r.x, r.y, r.w, r.h, G.driftCharge, game.time())
      end
      return
    end
    steer(G.PAD_L, -1, G.inLeft)
    steer(G.PAD_R, 1, G.inRight)
    local air = G.gliderTimer > 0
    local climb = air and not G.balGlide      -- beim Rampensprung-Schirm liegt die Bahn fest
    button(G.PAD_BRAKE, climb and "Hoch" or "Bremse", climb and C.padCyan or C.red,
      G.inBrake or (not air and G.imuBraking) or (air and G.inDown), 125)
    local col = air and C.gold or (G.drifting and G.driftCol() or KIT.BLUE)
    local label = air and (G.trickCooldown <= 0 and "Trick!" or "Sturzflug")
      or (G.drifting and driftLabel() or (G.driftHopArmed > 0 and "Richtung!" or "Drift"))
    if not G.drifting and G.PHYS.takeOffAhead(pl) then label, col = "Absprung!", C.gold end
    button(G.PAD_DRIFT, label, col, G.inDrift or G.drifting or G.driftHopArmed > 0, 125)
    if G.drifting then
      local r = G.PAD_DRIFT
      KIT.panel(r.x + 6, r.y + r.h - 10, max(6, (r.w - 12) * clamp(G.driftCharge / G.DRIFT_ULTRA, 0.05, 1)), 6, 3, C.white)
    end
    if not split or G.state ~= "race" then itemField(pl, G.PAD_ITEM, true) end
    if G.IN.canZero() then      -- Neigung: jetzige Haltung wird geradeaus
      local done = G.IN.justZeroed()
      button(G.IN.ZERO_BTN, done and "Genullt!" or "Nullen", done and C.green or C.padCyan, done, 125)
    end
  end

  HUD.buttons = drawButtons        -- auch fuer das Lenkrad der Pfotenparty

  -- ===== Alles zusammen =====

  -- Fahrtstreifen am Rand bei Turbo, Stern und Windschatten
  local function drawSpeedLines(pl, now)
    local draft = (pl.draftTimer or 0) > 0.30
    if not (pl.boostTimer > 0 or pl.starTimer > 0 or draft) then return end
    local col = pl.starTimer > 0 and C.gold or ((draft and pl.boostTimer <= 0) and C.white)
      or ({ [2] = C.t2Pad, [3] = C.t3Pad, [4] = C.t4Pad })[G.trackIdx] or C.padCyan
    local ph = floor(now * 28) % 24
    for i = 0, 3 do
      local y = 136 + i * 38 + ph
      gfx.line(0, y, 42, y + 16, col)
      gfx.line(G.W, y, G.W - 42, y + 16, col)
    end
  end

  function HUD.draw(pl, now)
    if G.FIN.active then return G.FIN.draw(pl, now) end
    drawSpeedLines(pl, now)
    drawMap()
    drawGaps(pl, now)
    drawStanding(pl, now)
    if HUD.starting() then HUD.trafficLight(now)
    elseif now < G.bubbleUntil and G.bubbleTxt ~= "" then drawBubble(pl) end
    if G.state == "race" then
      if (G.finalLapBannerTimer or 0) > 0 then drawFinalLap(now) elseif not HUD.starting() then HUD.guide(pl, now) end
      if G.homingWarnActive then drawHoming(now) end
      if (pl.draftTimer or 0) > 0.10 then
        KIT.title(320, 256, "Windschatten", 7, KIT.WHITE, KIT.INK, 0.5)
        KIT.panel(272, 267, 96, 8, 4, KIT.INK, 180)
        KIT.panel(274, 269, max(4, 92 * clamp(pl.draftTimer / 0.85, 0.05, 1)), 4, 2, C.padCyan)
      end
    end
    G.FUN.drawFeed(now)
    if G.state == "race" and not HUD.starting() then
      G.FUN.drawWho(MP.localSlot(), 370, (G.finalLapBannerTimer or 0) > 0 and 88 or 36, 300, 9, now)
    end
    drawButtons(pl)
    local n = G.REPAIR.notice(MP.localSlot())
    if n then
      G.SPLITHUD.plate(n.txt, 0, 290, G.W, 300, 12, n.col, n.lit)
      G.REPAIR.hud(MP.localSlot(), 0, 0, G.W, G.H)
    end
  end
end
