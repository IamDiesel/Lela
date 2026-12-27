-- Lola-Kart 3D · Wie viel im Weg steht: WENIG, NORMAL oder VIEL (Optionen und Pause)
--
-- NORMAL ist die Fassung, fuer die jede Strecke gebaut ist. WENIG nimmt jedes zweite Hindernis weg, VIEL stellt
-- zu jedem festen Hindernis ein zweites ein Stueck dahinter. Items der Mitfahrer sind davon nicht betroffen.
-- Im WLAN gilt die Einstellung des Hosts (START-Paket), sonst stuenden die Hindernisse ueberall anders.
return function(G)
  local OB = { NAMES = { "Wenig", "Normal", "Viel" } }
  G.OBST = OB
  local FEW, NORMAL, MANY = 1, 2, 3
  local BEHIND = 15          -- so viele Segmente hinter dem Original steht das zweite

  OB.mode = NORMAL           -- Einstellung auf diesem Geraet
  OB.race = NORMAL           -- was im laufenden Rennen gilt

  function OB.load() OB.mode = G.clamp(game.load_kv("obst", NORMAL), FEW, MANY) end

  --- Schaltet weiter. Wirkt ab dem naechsten Rennstart.
  function OB.cycle(dir)
    OB.mode = (OB.mode - 1 + (dir or 1)) % 3 + 1
    game.save_kv("obst", OB.mode)
  end

  function OB.label() return OB.NAMES[OB.mode] end

  --- Vor dem Streckenbau: Was gilt in diesem Rennen? `fromHost` nur bei Mitspielern im WLAN.
  function OB.begin(fromHost)
    OB.race = G.clamp(fromHost or OB.mode, FEW, MANY)
    OB.count = 0
  end

  --- Soll dieses Hindernis eines Rundenevents erscheinen? (jedes zweite entfaellt bei WENIG)
  function OB.wanted()
    OB.count = (OB.count or 0) + 1
    return OB.race ~= FEW or OB.count % 2 == 1
  end

  local CLEAR = 14           -- so viele Segmente rund um eine freie Stelle muessen eben sein

  local function plain(i)
    for k = -CLEAR, CLEAR do
      local s = G.segs[(i - 1 + k) % G.NUM_SEGS + 1]
      if s.jumpId or s.glide or s.gap or s.launchBoost or s.jumpRamp or s.boost then return false end
    end
    return true
  end

  -- Neben Abkuerzungen steht nichts Wichtiges: Wer dort faehrt, wuerde es nicht sehen.
  local function noShortcut(i)
    for _, rt in ipairs(G.ROUTES.list) do if not rt.detour and i > rt.from - 6 and i < rt.to + 6 then return false end end
    return true
  end

  --- Naechstes freies Segment um i herum, fern von Start und Ziel (Tore, Blitzer, Werkzeugkisten). wish = zusaetzliche Bedingung
  function OB.findSpot(i, wish)
    local lo, hi = math.floor(G.NUM_SEGS * 0.08), math.floor(G.NUM_SEGS * 0.92)
    for _, free in ipairs({ noShortcut, function() return true end }) do
      for d = 0, G.NUM_SEGS // 2 do
        for _, j in ipairs({ i + d, i - d }) do if j > lo and j < hi and plain(j) and free(j) and (not wish or wish(j)) then return j end end
      end
    end
  end

  -- Freie Stelle fuer ein zweites Hindernis: normale Fahrbahn ohne Sprung, Boxen, Turbo oder Abzweigung
  local function placeBehind(ob)
    for off = BEHIND, BEHIND + 8 do
      local at = ob.seg + off
      if at >= G.NUM_SEGS - 4 then return nil end
      local ok = true
      for i = at - 3, at + 1 do
        local s = G.segs[i]
        if s.gap or s.glide or s.launchBoost or s.jumpRamp or s.hasBoxes or s.boost or s.puddle or s.kicker then ok = false break end
      end
      for _, rt in ipairs(G.ROUTES.list) do if at > rt.from - 6 and at < rt.from + 8 then ok = false end end
      for _, list in ipairs({ G.dynObs, G.vacuums }) do
        for _, o in ipairs(list) do if math.abs(o.seg - at) < 8 then ok = false end end
      end
      if ok then return at end
    end
  end

  local function thin(list)
    for i = #list, 1, -1 do if i % 2 == 0 then table.remove(list, i) end end
  end

  local function double(list)
    for i = 1, #list do
      local at = placeBehind(list[i])
      if at then
        local c = {}
        for k, v in pairs(list[i]) do c[k] = v end
        c.seg, c.z, c.phase = at, (at - 0.5) * G.SEG_LEN, (c.phase or 0) + 2.2
        list[#list + 1] = c
      end
    end
  end

  --- Direkt nach dem Streckenbau, wenn erst die festen Hindernisse stehen.
  function OB.apply()
    local change = (OB.race == FEW and thin) or (OB.race == MANY and double) or nil
    if change then change(G.dynObs) change(G.vacuums) end
  end
end
