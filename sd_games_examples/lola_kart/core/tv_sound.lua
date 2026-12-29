-- Lola-Kart 3D · Ton am gemeinsamen Bildschirm: Wer ist wo zu hoeren?
--
-- Zeigt ein Geraet mehrere Fahrer im geteilten Bild, ist es die gemeinsame Tonanlage: Alle Karts im Bild sind gleich laut
-- zu hoeren, zusammen etwa so laut wie sonst eines allein. Wer im Ziel ist, verstummt.
-- Laeuft der Ton des Gastgebers dabei am Fernseher, sagt er das den Mitspielern (Paket TVS). Deren Geraete bleiben dann
-- stumm, sonst hoert man alles doppelt und leicht versetzt. Wer mag, schaltet den Ton unter "Ton" wieder ein.
return function(G)
  local TV = { seat = false }          -- seat: weiterer Controller, laeuft unsichtbar mit (core/duo.lua)
  G.TVSOUND = TV
  local MP, PHYS = G.MP, G.PHYS

  local VOICES = 8                     -- je Platz eine feste Motorstimme, siehe kMaxRivals in LelaHostAudio.cpp
  local TELL_EVERY, TV_LOST = 1.0, 4.0 -- Gastgeber meldet sich so oft; so lange gilt die letzte Meldung
  local NEAR = 1500                    -- so weit hoert man Karts, die kein eigenes Bild haben
  local FANFARE = 2.0                  -- so lange nach dem Zieleinlauf darf das eigene Kart noch klingen
  local TV_OUT = 1                     -- game.audio_out(): Fernseher

  local ear, tvUntil, tellAt = false, 0, 0
  local seen, seenTill, told = 0, 0, 0 -- Plaetze, deren Bild der Fernseher zeigt, als Bits
  local muted, sharing = false, false
  local boosting = {}

  -- ===== Geteiltes Bild: Mischung =====

  --- Plaetze im Bild, wenn dieses Geraet mehrere Fahrer zeigt, sonst nil.
  local function shown()
    if not sfx.play_other or not sfx.engine_mix then return nil end
    local views = G.splitViews()
    return G.isSplit(views) and views or nil
  end

  --- Zurueck zum normalen Ton: nur das eigene Kart und die zwei naechsten.
  local function stopSharing()
    if not sharing then return end
    sharing, boosting = false, {}
    sfx.engine_mix(1.0)
    for v = 1, VOICES do sfx.engine_rival(v, 1, 0, 0, 1.0, false) end
  end

  --- Motorstimme und Drehzahl eines fremden Karts, aus seinem Tempo geschaetzt.
  function TV.engineOf(r, maxSpd)
    local perf = G.MODS.perf(r)
    local spd01 = G.clamp((r.speed or 0) / math.max(maxSpd * perf.spdMul, 1), 0, 1.35)
    local top = (spd01 < 0.42) and 0.46 or ((spd01 < 0.72) and 0.78 or ((spd01 < 1.02) and 1.08 or 1.36))
    local rpm = G.clamp(0.24 + 0.74 * (spd01 / top) + ((r.boostTimer or 0) > 0 and 0.06 or 0), 0.16, 1.12)
    return perf.bank, rpm * perf.pitch
  end

  --- Motoren aller anderen Karts am gemeinsamen Bildschirm. false = hier gilt der normale Ton.
  function TV.others(pl, maxSpd, now)
    local views = shown()
    if not views then stopSharing() return false end
    sharing = true
    local inView, driving = {}, 0
    for _, s in ipairs(views) do
      inView[s] = true
      if G.racers[s] and not G.racers[s].finished then driving = driving + 1 end
    end
    local each = 1.0 / math.sqrt(math.max(1, driving))      -- zusammen bleibt es so laut wie ein Kart
    sfx.engine_mix(pl.finished and 0 or each)
    for v = 1, VOICES do
      local r, gain = G.racers[v], 0
      if r and r ~= pl and not r.finished then
        if inView[v] then gain = 0.85 * each
        else
          local dist = NEAR
          for _, s in ipairs(views) do
            local o = G.racers[s]
            if o and not o.finished then dist = math.min(dist, PHYS.zDist(r.z, o.z)) end
          end
          gain = 0.35 * each * (1.0 - dist / NEAR)
        end
      end
      if gain > 0.01 then
        local bank, rpm = TV.engineOf(r, maxSpd)
        sfx.engine_rival(v, bank, rpm, G.QUACK.rivalGain(bank, gain, now, v), 1.0, true)
        -- Turbo der Mitspieler: Seine uebrigen Geraeusche kommen ueber PHYS.playAt oder aus seinem eigenen Spiel
        local on = (r.boostTimer or 0) > 0
        if on and not boosting[v] and inView[v] and not r.mirrored then sfx.play_other("nos_hit") end
        boosting[v] = on
      else sfx.engine_rival(v, 1, 0, 0, 1.0, false) end
    end
    return true
  end

  --- Eigener Fahrer im Ziel, die anderen fahren noch: Nur sein Motor schweigt. false = nichts zu tun.
  function TV.afterFinish(pl, maxSpd, now)
    if not (MP.active and pl.finished and G.state == "race" and not MP.paused) or #MP.stillDriving() == 0 or not shown() then return false end
    sfx.engine(G.MODS.perf(pl).bank, 0.14, 0.12, 0, 0, 0, true, 0, 0, 0)    -- laeuft lautlos weiter und traegt die anderen
    return TV.others(pl, maxSpd, now)
  end

  --- Geraeusch am Kart r (PHYS.playAt). true = hier erledigt.
  function TV.placed(name, r)
    if not r or r.isPlayer then return false end
    if TV.seat or r.mirrored then return true end           -- spielt schon das Spiel, zu dem dieses Kart gehoert
    if not (sharing and r.isRemote) then return false end
    if not r.finished then sfx.play_other(name) end
    return true
  end

  -- Was dem eigenen Kart hinter der Ziellinie noch passiert, soll niemand mehr hoeren (Knoepfe schon)
  local play = sfx.play
  sfx.play = function(name)
    if name ~= "click" and MP.active and G.state == "race" then
      local pl = MP.localPlayer()
      if pl and pl.finished and G.raceTime - (pl.finishTime or 0) > FANFARE and #MP.stillDriving() > 0 then return end
    end
    return play(name)
  end

  -- ===== Handys der Mitspieler =====

  --- Haengt dieses Geraet an einem Fernseher?
  function TV.connected()
    if not game.audio_out then return false end
    local _, _, have = game.audio_out()
    return have & 1 << TV_OUT ~= 0
  end

  local function shownOnTv()
    local bits = 0
    if TV.connected() then for _, s in ipairs(G.hostViews()) do bits = bits | 1 << s end end
    return bits
  end

  --- Mitspieler: Ist Platz slot auf dem Fernseher des Gastgebers zu sehen?
  function TV.shows(slot) return MP.role == "client" and game.time() < seenTill and seen >> slot & 1 == 1 end

  --- Laeuft der Ton des Gastgebers am Fernseher, der alle Fahrer zeigt?
  local function hostOnTv()
    if not (G.tvSplitAvail and game.audio_out) then return false end
    local _, now = game.audio_out()
    local all = G.tvSplitOn
    if G.tvParty then all = G.tvParty.on end
    return now == TV_OUT and all and true or false
  end

  --- Faktor fuer alle Lautstaerken dieses Geraets.
  function TV.level() return muted and 0 or 1 end
  --- Gibt es gerade etwas zu waehlen? Nur bei Mitspielern, solange der Fernseher den Ton hat.
  function TV.canChoose() return MP.role == "client" and game.time() < tvUntil end
  function TV.earOn() return ear end
  function TV.toggleEar() ear = not ear end

  function TV.onPacket(on, slots)
    tvUntil = on and game.time() + TV_LOST or 0
    seen, seenTill = slots, game.time() + TV_LOST
  end

  --- Einmal je Bild, in jedem Zustand des Spiels.
  function TV.update()
    local now = game.time()
    if sharing and not shown() then stopSharing() end
    if MP.role == "host" and MP.netOpen then
      local slots = shownOnTv()
      if now >= tellAt or slots ~= told then
        tellAt, told = now + TELL_EVERY, slots
        MP.sendToHostOrAll("LKM|TVS|" .. (hostOnTv() and 1 or 0) .. "|" .. slots)
      end
    end
    if MP.role ~= "client" then ear, tvUntil = false, 0 end      -- naechster Raum: wieder von vorn
    local want = TV.canChoose() and not ear
    if want == muted then return end
    muted = want
    MP.applyAudioLevels()
    if muted and not TV.seat then G.showBubble("Ton läuft am Fernseher", 2.5, G.C.gold) end
  end
end
