-- Lola-Kart 3D · Das Ehepaar: Krachkauz hat im Rennen eine Idee, Frau Einhorn hat das letzte Wort.
--
-- Fahren beide mit, schwatzen sie hoechstens einmal je Rennen: erst seine Zeile, danach ihre. Beide stehen klein links am
-- Rand unter den Meldungen, nie ueber den Karts, damit die Strecke frei bleibt. Im geteilten Bild ist dafuer kein Platz, dort
-- entfallen sie. Im WLAN sucht der Host das Gespraech aus und schickt nur die Nummer:
--   EMO|kauz|duo|nummer
return function(G)
  local CP = {}
  G.COUPLE = CP
  local MP = G.MP

  local HE, SHE = "owl", "unicorn"
  local HIS, HERS = 2.9, 3.2                 -- so lange wartet sein Satz auf ihre Antwort, so lange steht danach beides
  local FIRST = 20                           -- fruehestens so lange nach dem Start
  local NEAR, LONGEST = 900, 22              -- fahren sie nah beieinander, geht es gleich los, sonst nach dieser Wartezeit
  local WIDE = 170                           -- Breite der Zeilen links am Rand, danach wird umbrochen

  -- [Nummer] = { seine Idee, ihr Konter }. Die Nummer geht ins Netz: nie neu vergeben, Luecken sind gestrichene Gespraeche.
  CP.TALKS = {
    [1] = { "Ich baue den Toaster auf Raketenantrieb um!", "Erst reparierst du die Spuelmaschine vom letzten Mal." },
    [2] = { "Ohne Bremsen waere mein Kart theoretisch 8 Prozent schneller!", "Und praktisch haengst du dann wieder in der Hecke." },
    [3] = { "Unser Kuehlschrank braucht dringend eine eigene Persoenlichkeit!", "Die laesst dich dann auch nicht an den Pudding." },
    [4] = { "Ich programmiere uns einen Roboter zum Aufraeumen!", "Der letzte hat meine Brettspiele nach Gewicht sortiert." },
    [5] = { "Schatz, ich habe die optimale Route berechnet!", "Schoen. Ich fahr schon mal vor." },
    [8] = { "Wir brauchen eine Seilbahn zum Kuehlschrank!", "Wir brauchen jemanden, der den Muell rausbringt." },
    [9] = { "Mein Wecker spielt jetzt Metal. Um vier!", "Und um fuenf nach vier flog er aus dem Fenster." },
    [11] = { "Der Staubsauger kann jetzt fliegen! Fast!", "Die Lampe kann es auch nicht mehr." },
    [12] = { "Theoretisch passt ein Vulkan in den Vorgarten!", "Theoretisch passt du auf die stille Treppe." },
    [15] = { "Genau genommen hatte ich noch nie unrecht!", "Doch. Dienstag. Und Mittwoch den ganzen Tag." },
  }

  local bag, on, wait, done = {}, nil, 0, true

  function CP.reset() on, wait, done = nil, 0, false end

  local function slotOf(id)
    for s, r in ipairs(G.racers) do if G.DRIVERS[r.drv].id == id then return s end end
  end

  --- Naechstes Gespraech: jedes kommt einmal dran, bevor sich eines wiederholt.
  local function draw()
    if #bag == 0 then for no in pairs(CP.TALKS) do bag[#bag + 1] = no end end
    return table.remove(bag, math.random(1, #bag))
  end

  --- Text in Zeilen von hoechstens WIDE Punkten
  local function wrap(txt)
    local out, cur = {}, ""
    for word in txt:gmatch("%S+") do
      local more = cur == "" and word or cur .. " " .. word
      if cur ~= "" and G.KIT.textWidth(more, 7) > WIDE then out[#out + 1], cur = cur, word else cur = more end
    end
    out[#out + 1] = cur
    return out
  end

  local function speak(slot, part, dur)
    on.part, on.t, on.dur = part, 0, dur
    on.said[part] = { drv = G.racers[slot].drv, rows = wrap(G.KIT.de(CP.TALKS[on.no][part])) }
  end

  --- Gespraech `no` beginnt, auf jedem Geraet fuer sich.
  function CP.start(no)
    local he = slotOf(HE)
    if on or not (CP.TALKS[no] and he and slotOf(SHE)) then return end
    on = { no = no, said = {} }
    speak(he, 1, HIS)
  end

  function CP.update(dt)
    if on then
      on.t = on.t + dt
      if on.t >= on.dur then
        local her = on.part == 1 and slotOf(SHE)
        if her then speak(her, 2, HERS) else on = nil end
      end
      return
    end
    if done or G.raceTime < FIRST or (MP.active and MP.role ~= "host") then return end
    wait = wait + dt
    local he, she = slotOf(HE), slotOf(SHE)
    if not (he and she) then done = true return end
    local a, b = G.racers[he], G.racers[she]
    if a.finished or b.finished then done = true return end
    if G.PHYS.zDist(a.z, b.z) > NEAR and wait < LONGEST then return end
    done = true
    local no = draw()
    CP.start(no)
    if MP.active then MP.sendToHostOrAll(string.format("LKM|EMO|%d|duo|%d", he, no)) end
  end

  --- Das laufende Gespraech links am Rand, ab Zeile y
  function CP.drawTalk(y)
    local KIT = G.KIT
    for _, s in ipairs(on and on.said or {}) do
      local w = 0
      for _, row in ipairs(s.rows) do w = math.max(w, KIT.textWidth(row, 7)) end
      local h = math.max(18, #s.rows * 9 + 7)
      KIT.panel(8, y, w + 32, h, 7, KIT.INK, 170)
      KIT.head(s.drv, 11, y + (h - 14) // 2, 14)
      for i, row in ipairs(s.rows) do KIT.text(30, y + (h - #s.rows * 9) / 2 + (i - 1) * 9 + 1, row, 7, KIT.WHITE) end
      y = y + h + 2
    end
  end

  --- Startfeld: Faehrt einer der beiden mit und ist noch Platz, kommt der andere auch. pool = noch freie Fahrer
  function CP.join(used, pool)
    local function has(id) for d in pairs(used) do if used[d] and G.DRIVERS[d].id == id then return true end end end
    local want = has(HE) and SHE or has(SHE) and HE
    for i, d in ipairs(pool) do
      if G.DRIVERS[d].id == want then table.insert(pool, 1, table.remove(pool, i)) return end
    end
  end

  CP.reset()
end
