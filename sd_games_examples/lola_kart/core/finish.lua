-- Lola-Kart 3D · Zieleinlauf: Hinter der Linie faehrt das Kart allein weiter, dann erscheint das Abschluss-Overlay
--
-- Ablauf (nur Einzelrennen und Cup; im WLAN wartet das Rennen ohnehin auf alle, siehe PHYS):
--   PHYS erkennt den Zieleinlauf  ->  FIN.start(kart)
--   Das Rennen laeuft weiter (G.state bleibt "race"). Der Autopilot (AI.updateKart) lenkt, das Kart wird langsamer.
--   Nach SHOW_AT Sekunden kommt das Overlay: Ergebnis ansehen oder beenden. Es wartet, solange man zuschauen mag.
-- Gewertet wird erst beim Druecken: Wer bis dahin ins Ziel kommt, steht mit seiner echten Zeit in der Liste.
return function(G)
  local FIN = { active = false, t = 0, focus = 1 }
  G.FIN = FIN
  local floor, max, min = math.floor, math.max, math.min

  local SHOW_AT  = 1.7      -- so lange gehoert das Bild ganz dem Zieleinlauf
  local GUARD    = 0.35     -- so lange nimmt das Overlay noch nichts an (die Finger liegen noch auf den Fahrtasten)
  local ROLL_END = 0.80     -- Tempo beim Ausrollen, als Anteil des Renntempos (Schanzen gehen damit noch)
  local ROLL_T   = 3.0      -- so lange dauert das Abbremsen dorthin
  local CHEER_AT = { 0.5, 2.6, 5.4 }   -- dann jubelt der Fahrer

  -- Bild unten in der Mitte ist das Kart: Titel darueber, Knoepfe darunter, Liste rechts
  local BTN = { { x = 128, y = 282, w = 204, h = 38, lbl = "Weiter" },
                { x = 344, y = 282, w = 168, h = 38, lbl = "Beenden" } }

  --- Der eigene Fahrer ist im Ziel.
  function FIN.start(r)
    FIN.active, FIN.t, FIN.focus, FIN.cheers = true, 0, 1, 0
    G.finalLapBannerTimer = 0
    G.releaseDrift(false)
    G.driftHopArmed = 0
    G.homingWarnActive = false
    G.spawnConfetti()
    if sfx.bgm_tempo then G.curBgmTempo = 1.0; sfx.bgm_tempo(1.0) end
    sfx.play((r.rank <= 3) and "victory" or "applause")
    game.set_hud(string.format("%s · %d. Platz!", G.TRACKS[G.trackIdx].name, r.rank))
  end

  function FIN.stop() FIN.active = false end

  --- Faktor fuer das Hoechsttempo des ausrollenden Karts.
  function FIN.pace()
    if not FIN.active then return 1.0 end
    return 1.0 - (1.0 - ROLL_END) * min(1.0, FIN.t / ROLL_T)
  end

  --- Rennen abschliessen und Bildschirm wechseln: Siegerbild bzw. Cup-Stand.
  local function conclude()
    FIN.stop()
    local order = G.computeSortedRaceRanks()
    sfx.stop()
    if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
    if G.gpActive then G.PHYS.finishCupRace(order) else G.UI.enterRaceFinish(order) end
  end

  --- "Beenden": zurueck ins Menue. Im Cup zaehlt das Rennen, er kann spaeter fortgesetzt werden.
  local function quit()
    if G.gpActive then conclude() end
    FIN.stop()
    G.MP.returnToMainMenu()
  end

  --- Einmal je Bild aus on_update. true = Bildschirm gewechselt.
  function FIN.update(dt, touches, confEdge, backEdge, startEdge)
    local was = FIN.t
    FIN.t = was + dt
    for _, cf in ipairs(G.confetti or {}) do
      cf.y = cf.y + cf.vy * dt
      if cf.y > G.H then cf.y = -6; cf.x = math.random(20, G.W - 20) end
    end
    local pl = G.MP.localPlayer()
    if pl and CHEER_AT[FIN.cheers + 1] and FIN.t >= CHEER_AT[FIN.cheers + 1] then
      FIN.cheers = FIN.cheers + 1
      G.spawnEmote(pl, (pl.rank <= 3) and "cheer" or "star", 1.2)
      pl.squashY = -0.20
    end
    -- Ab jetzt faehrt der Autopilot: keine Taste wirkt mehr auf das Kart
    G.inLeft, G.inRight, G.inBrake, G.inDrift, G.inItem = false, false, false, false, false
    G.inDriftEdge, G.inDriftRelEdge, G.inItemEdge, G.inCallEdge, G.inGasEdge = false, false, false, false, false
    G.inGas = true
    if FIN.t < SHOW_AT then return false end
    if was < SHOW_AT then
      G.menuTouchDown = true
      G.MP.resetMenuNav(GUARD)
      sfx.play("click")
    end
    local mvL, mvR = G.MP.pollMenuNav(dt)
    if mvL or mvR then
      local f = mvR and 2 or 1
      if f ~= FIN.focus then FIN.focus = f; sfx.play("click") end
    end
    if #touches == 0 then G.menuTouchDown = false end
    if FIN.t < SHOW_AT + GUARD then return false end
    local pick
    if #touches > 0 and not G.menuTouchDown then
      G.menuTouchDown, G.touchCooldown = true, 0.2
      for i, b in ipairs(BTN) do if G.hitRect(b, touches[1].x, touches[1].y) then pick = i end end
    elseif confEdge then pick = FIN.focus
    elseif startEdge or backEdge then pick = 1 end
    if not pick then return false end
    sfx.play("click")
    if pick == 1 then conclude() else quit() end
    G.menuTouchDown, G.touchCooldown = true, 0.2
    return true
  end

  --- Liste rechts oben: Wer ist schon da, wer ist noch unterwegs?
  local function drawArrivals()
    local KIT, list = G.KIT, G.lastSorted or G.racers
    KIT.panel(436, 6, 198, 10 + 19 * #list, 10, KIT.INK, 185)
    for rk, r in ipairs(list) do
      local y = 11 + (rk - 1) * 19
      if r.isPlayer then KIT.panel(439, y, 192, 18, 6, KIT.PINK) end
      KIT.title(450, y + 5, tostring(rk), 8, rk == 1 and KIT.YELLOW or KIT.WHITE, nil, 0.5)
      KIT.head(r.drv, 459, y + 0.5, 17)
      KIT.title(481, y + 6, KIT.de(G.DRIVERS[r.drv].name), 7, KIT.WHITE)
      KIT.text(626, y + 6, r.finished and G.fmtTime(r.finishTime) or "fährt noch", 6.5, r.finished and KIT.WHITE or KIT.SOFT, 1)
    end
  end

  --- Ersetzt waehrend des Ausrollens die Rennanzeige.
  function FIN.draw(pl, now)
    local C, KIT = G.C, G.KIT
    for _, cf in ipairs(G.confetti or {}) do gfx.rect(floor(cf.x), floor(cf.y), cf.sz, cf.sz, cf.col) end
    local y = -60 + 66 * min(1.0, FIN.t * 4.0)      -- Zielband faehrt von oben herein
    KIT.panel(8, y, 418, 56, 11, KIT.INK, 200)
    for i = 0, 24 do      -- Karomuster wie auf der Zielflagge
      gfx.rect(18 + i * 16, floor(y) + (i % 2 == 0 and 46 or 50), min(16, 398 - i * 16), 4, C.white)
      gfx.rect(18 + i * 16, floor(y) + (i % 2 == 0 and 50 or 46), min(16, 398 - i * 16), 4, C.black)
    end
    KIT.title(22, y + 9, "Ziel! Platz " .. pl.rank, 18, pl.rank <= 3 and KIT.YELLOW or KIT.WHITE, KIT.PINK_DK)
    KIT.text(416, y + 9, G.fmtTime(pl.finishTime or 0), 10, KIT.WHITE, 1)
    KIT.text(416, y + 27, "Runde " .. G.fmtTime(G.lapAvg(pl.finishTime)), 7, KIT.SOFT, 1)
    drawArrivals()
    if FIN.t < SHOW_AT then return end
    -- Abschluss-Overlay schiebt sich von unten herein
    local off = floor(80 * max(0, 1.0 - (FIN.t - SHOW_AT) * 5.0))
    KIT.panel(112, 254 + off, 416, 90, 13, KIT.INK, 200)
    KIT.text(320, 264 + off, KIT.de(G.getQuip(pl.drv, (pl.rank <= 3) and "win" or "lose")), 8, KIT.WHITE, 0.5)
    for i, b in ipairs(BTN) do
      local r = { x = b.x, y = b.y + off, w = b.w, h = b.h }
      KIT.button(r, b.lbl, 14, i == 1 and KIT.YELLOW or KIT.CARD, i == 1 and KIT.AMBER_DK or KIT.INK, i == 1 and KIT.INK or KIT.WHITE, FIN.focus == i)
    end
  end
end
