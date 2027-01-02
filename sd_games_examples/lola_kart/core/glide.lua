-- Lola-Kart 3D · Karts anderer Geraete fluessig fahren lassen
--
-- Ihre Staende kommen rund 30-mal je Sekunde per WLAN, aber ungleichmaessig: mal zwei auf einmal, mal 0,2 s lang keiner.
-- Jeder Stand traegt deshalb die Uhrzeit des Absenders, und die Uhren beider Geraete werden abgeglichen. Gezeigt wird das
-- Kart immer um einen festen Puffer verspaetet, also meist zwischen zwei bekannten Staenden.
-- Bleiben Pakete aus, faehrt das Kart mit seinem letzten Tempo weiter; die Abweichung danach wird weich abgebaut.
return function(G)
  local GLIDE = { clock = 0 }       -- Spielzeit dieses Geraets, waechst mit jedem Bild um dt
  G.GLIDE = GLIDE
  local min, max, abs, exp, floor = math.min, math.max, math.abs, math.exp, math.floor

  local KEEP       = 12     -- so viele Staende bleiben je Kart gemerkt
  local BUFFER     = 0.080  -- fester Puffer (s). Kuerzer wird bei Aussetzern unruhig, laenger bringt kaum noch etwas
  local SLEW       = 0.02   -- um so viel laeuft die Anzeige hoechstens schneller oder langsamer, um der Uhr zu folgen
  local SLEW_FAR   = 0.15   -- dasselbe, wenn mehr als FAR fehlt
  local FAR        = 0.05
  local WINDOW     = 8.0    -- Uhrenabgleich: schnellste Uebertragung der letzten ein bis zwei Fenster (s)
  local CHECK      = 1.5    -- kurzes Fenster: ist selbst dort alles viel spaeter, hing der Absender und seine Uhr geht nach
  local FREE_RUN   = 0.25   -- so lange faehrt ein Kart ohne Nachricht ungebremst weiter, danach rollt es aus
  local SETTLE     = 0.22   -- Zeitkonstante, mit der eine Abweichung verschwindet
  local JUMP_Z     = 1800   -- weiter weg wird nicht geglitten, sondern gesprungen (Ruecksetzer)
  local CUT_Z      = 600
  local FALL_RUN   = 0.15   -- so lange steigt oder sinkt ein fliegendes Kart ohne Nachricht weiter
  local JUMP_SPEED = 9000   -- schneller faehrt niemand: dazwischen wurde das Kart versetzt (auf Abkuerzungen mal pace)

  local BACK_SPEED = 5500   -- so schnell faehrt hoechstens jemand gegen die Richtung

  function GLIDE.tick(dt) GLIDE.clock = GLIDE.clock + dt end

  --- Kuerzester Weg von z=a nach z=b auf der Runde
  local function along(a, b)
    local L = G.TRACK_LEN
    return (b - a + L * 0.5) % L - L * 0.5
  end

  --- Auf einer Abkuerzung zaehlt jeder Meter mehr (zMul), auf der Mutprobe der Burg gut das Doppelte. Um so viel weiter
  --- springt z dort bei voller Fahrt auch, ohne dass das Kart versetzt wurde.
  local function pace(rt, z)
    local s = rt and rt.segs[floor(z / G.SEG_LEN) + 1]
    return max(1, s and s.zMul or 1)
  end

  --- Kuerzeste Drehung von a nach b
  local function turn(a, b)
    local d = b - a
    if abs(d) <= math.pi then return d end
    return (d + math.pi) % (2 * math.pi) - math.pi
  end

  --- i-letzter Stand: 0 = neuester
  local function back(g, i) return g[(g.top - i - 1) % KEEP + 1] end

  --- Kleinster Wert der letzten ein bis zwei Fenster der Laenge len
  local function lowest(w, len, v)
    if GLIDE.clock - w.at > len then w.at, w.old, w.new = GLIDE.clock, w.new or v, v end
    w.new = min(w.new, v)
    return min(w.old, w.new)
  end

  local out = {}
  --- Stand zur Absenderzeit t, Ergebnis in out. z zaehlt ab dem Bezugsstand und kann ueber die Runde hinausgehen.
  local function sample(g, t)
    local b, a = back(g, 0), nil
    for i = 1, g.n - 1 do
      a = back(g, i)
      if a.t <= t then break end
      if i < g.n - 1 then b = a end
    end
    if not a then a = b end
    local gap, dz = b.t - a.t, along(a.z, b.z)
    -- Falsch herum (core/free_drive.lua) faehrt ein Kart wirklich zurueck, sonst wurde es dabei versetzt
    local against = abs(b.yaw) > 1.5 or b.speed < 1 and a.speed < 1
    local moved = gap > 0 and (dz < -150 and not (against and -dz / gap < BACK_SPEED * max(pace(a.route, a.z), pace(b.route, b.z))) or dz / gap > JUMP_SPEED * max(pace(a.route, a.z), pace(b.route, b.z)))            -- zwischen a und b versetzt
    local from, u, ahead = a, 0, 0
    if gap <= 0 or t <= a.t then from, u = a, 0
    elseif t < b.t then u = (t - a.t) / gap; if moved then u = 0 end
    else from, ahead = b, t - b.t end

    out.speed, out.yaw, out.steer, out.hop = from.speed, from.yaw, from.steer, from.hop
    out.alt, out.air = from.alt, from.air
    out.route, out.lap, out.x = from.route, from.lap, from.x
    local z = from.z
    if ahead > 0 then
      -- Tempo aus den letzten beiden Staenden: das tatsaechliche Vorankommen, auch in Kurven und auf Abkuerzungen
      local run = ahead <= FREE_RUN and ahead or FREE_RUN + 0.3 * (1 - exp((FREE_RUN - ahead) / 0.3))
      if gap > 0 and b.alt and a.alt and b.alt > 0 then
        out.alt = max(0, b.alt + (b.alt - a.alt) / gap * min(ahead, FALL_RUN))
      end
      if gap > 0 and not moved then
        z = z + (against and dz / gap or max(0, dz / gap)) * run
        if a.route == b.route then
          local side = 0.12 * (1 - exp(-ahead / 0.12))                         -- seitlich nur kurz: gelenkt wird staendig
          out.x = G.clamp(b.x + (b.x - a.x) / gap * side, min(b.x, -1.2), max(b.x, 1.2))
        end
      end
    elseif u > 0 then
      z = a.z + dz * u
      out.speed = a.speed + (b.speed - a.speed) * u
      out.yaw   = a.yaw + turn(a.yaw, b.yaw) * u
      out.steer = a.steer + (b.steer - a.steer) * u
      out.hop   = a.hop + (b.hop - a.hop) * u
      if a.alt and b.alt then out.alt = a.alt + (b.alt - a.alt) * u end
      if a.route == b.route then out.x = a.x + (b.x - a.x) * u
      elseif u > 0.5 then out.x, out.route = b.x, b.route end
    end
    out.lap = out.lap + floor(z / G.TRACK_LEN)
    out.z = z % G.TRACK_LEN
    return out
  end

  --- Neuer Stand von Kart r, t = Uhrzeit des Absenders. alt = Flughoehe (nil bei aelteren Fassungen), air = Zustand (PHYS.airReport).
  function GLIDE.push(r, t, z, x, speed, yaw, steer, lap, hop, route, alt, air)
    local g = r.glide
    if not g then
      g = { n = 0, top = 0, ez = 0, ex = 0, ey = 0, long = { at = -1e9 }, short = { at = -1e9 } }
      for i = 1, KEEP do g[i] = {} end
      r.glide = g
    end
    if g.n > 0 then
      local ago = back(g, 0).t - t
      if ago > 3.0 then g.n, g.lag = 0, nil                                    -- Uhr des Absenders neu gestartet
      elseif ago >= 0 then return end                                          -- ueberholtes oder doppeltes Paket
    end

    -- Laufzeit samt Uhrenunterschied. Die schnellste Uebertragung zeigt, wie die Uhren wirklich zueinander stehen
    local took = GLIDE.clock - t
    local recent = lowest(g.short, CHECK, took)
    g.base = lowest(g.long, WINDOW, took)
    if recent > g.base + FAR then
      g.long.at, g.long.old, g.long.new, g.base = GLIDE.clock, recent, recent, recent
    end

    -- Wo stand das Kart auf dem Bildschirm, wo haette es stehen sollen?
    local oz, ox, oroute, oy
    if g.shown and g.n > 0 then local s = sample(g, g.shown); oz, ox, oroute, oy = s.z, s.x, s.route, s.alt end
    g.top = g.top % KEEP + 1
    g.n = min(g.n + 1, KEEP)
    local s = g[g.top]
    s.t, s.z, s.x, s.speed, s.yaw, s.steer, s.lap, s.hop, s.route = t, z, x, speed, yaw, steer, lap, hop, route
    s.alt, s.air = alt, air
    if oz then
      local now = sample(g, g.shown)
      g.ez = g.ez + along(now.z, oz)
      g.ex = (oroute == now.route) and g.ex + ox - now.x or 0
      g.ey = (oy and now.alt) and g.ey + oy - now.alt or 0
      if abs(g.ez) > JUMP_Z * pace(route, z) then g.ez, g.ex, g.ey = 0, 0, 0 end
    end
  end

  --- Strasse rt an der Stelle z: vor ihrem Anfang und hinter ihrem Ende faehrt man auf der, von der sie abzweigt.
  -- Rechnet x gleich auf deren Mittellinie um.
  local function roadAt(rt, z, x)
    local si = floor(z / G.SEG_LEN) + 1
    while rt and (si < rt.from or si >= rt.to) do
      local onto = rt.parent and rt.parent.segs or G.segs
      local m = onto[si < rt.from and rt.from or rt.to] or G.segs[rt.to]
      x = (si < rt.from and rt.laneA or rt.laneB) + x * rt.segs[si < rt.from and rt.from or rt.to].hw / m.hw
      rt = rt.parent
    end
    return rt, x
  end

  --- Querlage auf der Strasse to, die dem jetzigen Ort von Kart r entspricht. Beim Abbiegen zaehlt x ploetzlich ab einer
  -- anderen Mittellinie; damit bleibt das Kart trotzdem an Ort und Stelle. nextZ = wohin es in diesem Bild kommt
  local function acrossRoads(r, to, nextZ)
    if r.route == to or not G.use3d then return r.x end
    local z0 = roadAt(r.route, nextZ, 0) == r.route and nextZ or r.z       -- dort, wo es beide Strassen gibt
    local x, _, z   = G.evalTrack3D(z0, r.x, r.route)
    local cx, _, cz = G.evalTrack3D(z0, 0, to)
    local ex, _, ez = G.evalTrack3D(z0, 1, to)
    ex, ez = ex - cx, ez - cz
    return ((x - cx) * ex + (z - cz) * ez) / max(ex * ex + ez * ez, 0.01)
  end

  --- Setzt Kart r dorthin, wo es in diesem Bild zu sehen sein soll. false = noch nichts empfangen.
  function GLIDE.place(r)
    local g = r.glide
    if not g or g.n == 0 then return false end
    local dt = GLIDE.clock - (g.at or GLIDE.clock)
    g.at = GLIDE.clock
    if dt > 0 or not g.lag then
      local want = g.base + BUFFER
      if not g.lag or abs(want - g.lag) > 0.5 then g.lag = want
      else
        local step = (abs(want - g.lag) > FAR and SLEW_FAR or SLEW) * dt
        g.lag = g.lag + G.clamp(want - g.lag, -step, step)
      end
      g.shown = GLIDE.clock - g.lag
      local fade = exp(-dt / SETTLE)
      g.ez, g.ex, g.ey = g.ez * fade, g.ex * fade, g.ey * fade
    end
    local s = sample(g, g.shown)
    local z = s.z + g.ez
    local lap = s.lap + floor(z / G.TRACK_LEN)
    z = z % G.TRACK_LEN
    local road, x = roadAt(s.route, z, s.x)
    if (road ~= r.route or s.route ~= g.told) and abs(along(r.z, z)) < 600 then
      g.ex = G.clamp(acrossRoads(r, road, z) - x, -1.5, 1.5)                  -- abgebogen: von hier aus hinuebergleiten
    end
    g.told = s.route
    if abs(along(r.z, z)) > CUT_Z * max(pace(r.route, r.z), pace(road, z)) then r.camCut = true end                    -- zurueckgesetzt: auch die Kamera springt
    r.z, r.lap, r.x, r.route = z, lap, x + g.ex, road
    r.speed, r.relYaw, r.steerVis, r.netHopZ = s.speed, s.yaw, s.steer, s.hop
    local alt = s.alt and s.alt + g.ey
    G.PHYS.takeAir(r, alt and s.alt >= 0 and max(0, alt) or alt, s.air)
    return true
  end
end
