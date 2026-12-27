-- ==============================================================================
-- core/loader.lua: Bilder haeppchenweise laden, damit das Menue dabei nicht stockt
-- Zugehoerigkeit: LELA M5Stack Tab5 -> Lua Spiele-Hub -> Lola Kart 3D
-- ==============================================================================
-- Ein Fahrer oder Kart besteht aus bis zu 14 Bildern von der SD-Karte. Am Stueck geladen stand das
-- Menue dafuer 150 bis 260 ms still. Eine Aufgabe laeuft deshalb als Coroutine: sie ruft nach jedem
-- Bild pause() und macht im naechsten Bild des Menues weiter.
--   LOADER.run(name, fn)   Aufgabe einreihen; eine wartende Aufgabe gleichen Namens wird ersetzt
--   LOADER.pause()         in der Aufgabe: hier darf unterbrochen werden (sonst ohne Wirkung)
--   LOADER.pump()          einmal je Bild im Menue
--   LOADER.finish()        alles Offene sofort zu Ende laden (vor dem Rennen)
--   LOADER.busy(name)      wartet oder laeuft diese Aufgabe noch?
--   LOADER.drop(name)      Aufgabe verwerfen; ihre Teilergebnisse muss der Aufrufer freigeben

return function(G)
  local LOADER = {}
  G.LOADER = LOADER

  local BUDGET = 0.006     -- Sekunden je Bild, danach wird unterbrochen
  local queue = {}         -- { name, fn, co }; nur der erste Eintrag laeuft
  local untilT = nil       -- Ende des Zeitfensters; nil = nicht unterbrechen

  function LOADER.run(name, fn)
    for i, job in ipairs(queue) do
      if job.name == name and not job.co then queue[i] = { name = name, fn = fn } return end
    end
    queue[#queue + 1] = { name = name, fn = fn }
  end

  --- Laeuft der Aufrufer gerade in einer unterbrechbaren Aufgabe?
  function LOADER.stepping()
    return untilT ~= nil and coroutine.isyieldable()
  end

  function LOADER.pause()
    if LOADER.stepping() and game.time() >= untilT then coroutine.yield() end
  end

  local function step()
    local job = queue[1]
    job.co = job.co or coroutine.create(job.fn)
    local ok, err = coroutine.resume(job.co)
    if coroutine.status(job.co) == "dead" then table.remove(queue, 1) end
    if not ok then error(err, 0) end
  end

  function LOADER.pump()
    if not queue[1] then return end
    untilT = game.time() + BUDGET
    repeat step() until not queue[1] or game.time() >= untilT
    untilT = nil
  end

  function LOADER.finish()
    untilT = nil
    while queue[1] do step() end
  end

  function LOADER.busy(name)
    for _, job in ipairs(queue) do if job.name == name then return true end end
    return false
  end

  function LOADER.drop(name)
    for i = #queue, 1, -1 do if queue[i].name == name then table.remove(queue, i) end end
  end
end
