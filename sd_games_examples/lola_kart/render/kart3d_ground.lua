-- Lola-Kart 3D · Wo steht ein 3D-Kart auf dem Boden?
--
-- Die Strecken zeichnen ihren Belag etwas ueber der Streckenlinie seg.wy, damit er nicht mit dem Gelaende flackert, und
-- jede Strecke macht das anders hoch. Ein Kart auf der Linie selbst versinkt deshalb im Belag. Die Hoehe steht in:
--   G.roadTop      Belag der ganzen Strecke ueber wy (setzt build() der Strecke)
--   G.padTop       Turbofelder ueber wy, wenn sie hoeher liegen als sonst
--   seg.top        nur an diesem Segment abweichend
--   route.top      Belag einer Abkuerzung (setzt ROUTES.paint)
-- Die Neigung kommt aus den Hoehen an beiden Achsen und an beiden Radspuren, damit alle vier Raeder aufstehen.
return function(G)
  local GROUND = {}
  G.K3GROUND = GROUND

  local abs, min, max, atan, sqrt, sin, cos = math.abs, math.min, math.max, math.atan, math.sqrt, math.sin, math.cos

  local AXLE, TRACK = 1.05, 1.02      -- Abstand der Achsen und der Radspuren von der Kartmitte
  local MARK = 0.06                   -- Mittellinie und Randstreifen liegen noch einmal so viel hoeher als der Belag
  local PAD, PAD_HALF = 0.16, 0.36    -- Turbofeld: Hoehe ueber dem Belag, halbe Breite in Fahrbahnhaelften
  local ARROWS = 0.21                 -- Pfeile vor einer Abkuerzung (ROUTES.paint) ueber dem Belag der Strecke
  local TIRE = 0.10                   -- so weit reicht ein Reifen seitlich ueber die Kante eines Felds
  local BELT = 0.90                   -- Laufbaender der Tierarztstrecke ueber wy
  local EXPRESS = 0.96                -- ihre Schnellspur
  local PUDDLE = 0.82                 -- und ihre Wasserlachen
  local SAG = 0.08                    -- so weit darf die Kartmitte in eine Kuppe eintauchen
  local LEAN = 0.6                    -- hoechste Querneigung, etwa am Randstein
  local LAWN = 0.42                   -- diesen Belag rechnet VERGE.lift schon ein
  local CURB = 0.72                   -- Breite des Randsteins (core/verge.lua)

  local function onLane(x, lane, half) return lane and abs(x - lane) < half + TIRE end

  --- Hoehe des Belags ueber der Streckenlinie an der Querlage x
  local function top(s, x, route)
    local h
    if route then
      h = route.top or G.roadTop or LAWN
      if (s.apart or 1) < 0 then h = max(h, G.roadTop or LAWN) end      -- Weiche: liegt noch auf der Hauptstrecke
    else h = s.top or G.roadTop or LAWN end
    h = h + MARK
    if s.boost and onLane(x, s.boostLane or 0, route and 0.5 or PAD_HALF) or s.launchBoost then h = max(h - MARK + PAD, G.padTop or 0) end
    if onLane(x, s.waterLane, PAD_HALF) then h = max(h, PUDDLE) end
    if onLane(x, s.arrows, 0.27) then h = max(h, (G.roadTop or LAWN) + ARROWS) end
    if s.dualBelt and onLane(abs(x), 0.52, PAD_HALF) then h = max(h, BELT) end
    if onLane(x, s.expressLane, 0.24) then h = max(h, EXPRESS) end
    return h
  end

  --- Belag, Randstein oder Rasen unter dem Punkt (z, x) der Strecke
  local function height(r, z, x)
    local wx, y, wz, _, _, _, _, _, i = G.evalTrack3D(z, x, r.route)
    local s = G.ROUTES.segFor(r, i)
    local side = G.VERGE.lift(s, x, y, wx, wz, r.low)
    if r.low then return y + side + LAWN + MARK end
    local h, off = top(s, x, r.route), (abs(x) - 1) * (s.hw or 6)
    if s.verge and off > 0 then h = h + (LAWN + MARK - h) * min(1, off / CURB) end
    return y + side + h
  end

  --- Hoehe der Kartmitte sowie Steigung laengs und quer (nach rechts) der Strecke. z, x = Lage des Karts.
  function GROUND.at(r, z, x)
    local _, _, _, tx, _, tz, _, _, i = G.evalTrack3D(z, x, r.route)
    local s = G.ROUTES.segFor(r, i)
    local n = r.route and r.route.segs[i + 1] or G.segs[i % G.NUM_SEGS + 1]
    local len = n and sqrt((n.wx - s.wx) ^ 2 + (n.wz - s.wz) ^ 2) or 0
    local mid = height(r, z, x)
    if len < 0.5 then return mid, 0, 0 end
    local dz, dx = AXLE * G.SEG_LEN / len, TRACK / ((r.route and r.route.hw or s.hw) or 6)
    local back, front = height(r, z - dz, x), height(r, z + dz, x)
    if abs(back - mid) > 8 then back = 2 * mid - front end                    -- Tor in einen Innenraum: dahinter liegt ein anderer Ort
    if abs(front + back - 2 * mid) > 1.2 then front = 2 * mid - back end      -- Kante: gerade weiter, nicht hineinkippen
    local left, right = mid, mid
    if not r.low then left, right = height(r, z, x - dx), height(r, z, x + dx) end
    -- Auf Kuppen und Kanten laegen die Raeder tiefer als die Mitte: nur wenig nachgeben, sonst steckt der Wagenboden im Belag
    local sag = max((front + back) / 2 - mid, -SAG) + max((left + right) / 2 - mid, -SAG)
    return mid + sag, (front - back) / (2 * AXLE), max(-LEAN, min(LEAN, (right - left) / (2 * TRACK)))
  end

  --- Steigungen der Strecke umrechnen auf ein Kart, das um turn nach rechts gegen sie gedreht steht: pitch, roll
  function GROUND.tilt(along, across, turn)
    local s, c = sin(turn), cos(turn)
    return -atan(along * c + across * s), atan(across * c - along * s)
  end
end
