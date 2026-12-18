-- Lola-Kart 3D · Absprung-Kicker fuer Gleiter-Spruenge (Strecken 6, 7, 8)
--
-- Vorher hoben die Gleiter-Spruenge auf einem flachen Turbo-Streifen ab: Das Kart schnellte senkrecht
-- hoch wie von einem Trampolin. Dieses Modul formt vor der Absprungkante einen echten Keil:
--   * Die Fahrbahn steigt ueber die Kicker-Segmente linear um `height` an.
--   * Hinter der Kante laeuft die Flugbahn als Parabel weiter (gleiche Steigung wie der Keil)
--     und kehrt nach `fade` Segmenten auf die urspruengliche Bahn zurueck. Der Gleiter haengt
--     relativ zur Bahn, die Fluglinie bleibt dadurch glatt.
--   * Der Abflug (Gleiter + Schub, `launchBoost`) passiert erst an der Kante, nicht am Keilanfang.
--   * Luecken zwischen Kante und Flugphase werden geschlossen. Sonst greift dort mitten in der
--     Luft die Landepruefung (Respawn, obwohl man noch fliegt).
--
-- Nutzung im Streckenmodul (nach dem Setzen von wx/wy/wz, vor der Tangentenberechnung):
--   local Kicker = game.load_module("tracks/jump_kicker.lua")
--   local kick = Kicker.shape(segs, NUM_SEGS, { start = 27, lip = 33, height = 4.0, fade = 8, jumpId = 1 })
--   ... spaeter im Fahrbahnbau: Kicker.drawSides(segs, NUM_SEGS, kick, cSide, cFront)
local Kicker = {}

local function wrap(i, n) return ((i - 1) % n) + 1 end

--- Formt einen Kicker und gibt eine Beschreibung fuer drawSides zurueck.
--- spec: start (erstes Keilsegment), lip (Kantensegment), height, fade (Segmente Auslauf), jumpId,
---       launchSegs (Segmente mit Abflug-Schub an der Kante, Standard 2).
function Kicker.shape(segs, n, spec)
  local i0, iLip = spec.start, spec.lip
  local H, fade = spec.height, spec.fade or 8
  local count = ((iLip - i0) % n) + 1

  -- Horizontale Laenge des Keils
  local len, i = 0.0, i0
  for _ = 1, count - 1 do
    local a, b = segs[i], segs[wrap(i + 1, n)]
    len = len + math.sqrt((b.wx - a.wx) ^ 2 + (b.wz - a.wz) ^ 2)
    i = wrap(i + 1, n)
  end
  len = math.max(len, 0.001)
  local slope = H / len

  -- Keil: linearer Anstieg, Grundhoehe merken (fuer Seitenwaende)
  local d = 0.0
  i = i0
  for k = 1, count do
    local s = segs[i]
    s.kickBase = s.wy
    s.wy = s.wy + H * (d / len)
    s.kicker = true
    s.launchBoost = false
    if k < count then
      local b = segs[wrap(i + 1, n)]
      d = d + math.sqrt((b.wx - s.wx) ^ 2 + (b.wz - s.wz) ^ 2)
    end
    i = wrap(i + 1, n)
  end

  -- Abflug-Schub erst an der Kante
  local nLaunch = spec.launchSegs or 2
  for k = 0, nLaunch - 1 do segs[wrap(iLip - k, n)].launchBoost = true end

  -- Auslauf hinter der Kante: Parabel mit Keilsteigung, endet nach `fade` Segmenten bei Versatz 0
  local dist, D = {}, 0.0
  i = iLip
  for k = 1, fade do
    local a, b = segs[i], segs[wrap(i + 1, n)]
    D = D + math.sqrt((b.wx - a.wx) ^ 2 + (b.wz - a.wz) ^ 2)
    dist[k] = D
    i = wrap(i + 1, n)
  end
  local kq = (H + slope * D) / (D * D)
  i = wrap(iLip + 1, n)
  for k = 1, fade - 1 do
    local s = segs[i]
    s.wy = s.wy + H + slope * dist[k] - kq * dist[k] * dist[k]
    -- Luecke zwischen Kante und Flugphase schliessen
    if not s.gap then
      s.gap = true; s.glide = true; s.jumpId = spec.jumpId
      s.launchBoost = false
    end
    i = wrap(i + 1, n)
  end

  return { start = i0, lip = iLip, count = count }
end

--- Seitenwaende und Stirnseite des Keils (Holz/Beton je nach Strecke).
function Kicker.drawSides(segs, n, kick, cSide, cFront, maxD)
  maxD = maxD or 170
  local i = kick.start
  for _ = 1, kick.count - 1 do
    local s0, s1 = segs[i], segs[wrap(i + 1, n)]
    local y0, y1 = s0.wy + 0.45, s1.wy + 0.45
    for side = -1, 1, 2 do
      local ax, az = s0.wx + s0.rx * side * s0.hw, s0.wz + s0.rz * side * s0.hw
      local bx, bz = s1.wx + s1.rx * side * s1.hw, s1.wz + s1.rz * side * s1.hw
      r3d.add_quad(ax, y0, az, bx, y1, bz, bx, s1.kickBase, bz, ax, s0.kickBase, az, cSide, maxD, 1)
    end
    i = wrap(i + 1, n)
  end
  -- Stirnseite an der Kante
  local s = segs[kick.lip]
  local lx, lz = s.wx - s.rx * s.hw, s.wz - s.rz * s.hw
  local rx, rz = s.wx + s.rx * s.hw, s.wz + s.rz * s.hw
  r3d.add_quad(lx, s.wy + 0.45, lz, rx, s.wy + 0.45, rz, rx, s.kickBase, rz, lx, s.kickBase, lz, cFront, maxD, 1)
end

return Kicker
