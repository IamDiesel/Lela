-- Lola-Kart 3D · Landeziel: zeigt bei jedem Sprung ueber eine Luecke, wo man aufsetzen soll
--
--   Zielscheibe   liegt auf der Landestelle, rund und tuerkis wie alles Gute (render/signs.lua)
--   Landepfeil    schwebt darueber, auch durch Rampe und Kulisse zu sehen. Liegt das Ziel im Flug ausserhalb des Bilds, steht er am Rand.
-- Zu sehen ab AHEAD Segmenten vor der Kante bis kurz vor dem Aufsetzen, auf allen 3D-Strecken gleich. Neue Spruenge bekommen es
-- von selbst: seg.gap auf der Hauptstrecke oder einer Route, dazu route.leap (Abkuerzung mit Luecke).
-- Nur Anzeige, kein Einfluss auf den Flug. Kennt die App r3d.decal nicht (Tab5), bleibt dort der Pfeil.
return function(G)
  local LAND = {}
  G.LAND = LAND

  local sin, cos, pi, floor, sqrt = math.sin, math.cos, math.pi, math.floor, math.sqrt
  local min, max = math.min, math.max

  local AHEAD = 24                    -- so viele Segmente vor der Kante erscheint das Ziel
  local LONGEST = 90                  -- laengster Flug (Segmente)
  local BEYOND = 2                    -- die Scheibe liegt so viele Segmente hinter der Landekante
  local LIFT = 0.09                   -- ueber dem Belag
  local R_MAX = 5.2                   -- groesster Radius der Scheibe (Meter)
  local HIGH = 3.4                    -- Hoehe des Pfeils ueber der Scheibe
  local SMALL, BIG = 32, 60           -- Groesse des Pfeils im Bild
  local NEAR = 12                     -- naeher ist er weg, dann sieht man die Scheibe
  local EDGE, TOP = 34, 74            -- Abstand vom Bildrand, seitlich und oben (dort stehen Anzeigen)
  local LOW, LOW_SPLIT = 128, 90      -- tiefer sinkt seine Spitze nicht, sonst verdecken ihn Kart, Schirm und Touch-Knoepfe
  local PIX = 64                      -- Kantenlaenge des Bilds

  local TURQ, WHITE, icon
  local spot = {}                     -- Anfrage an K3GROUND.at
  local memo = {}                     -- zuletzt gezeigtes Ziel, damit der Boden nicht jedes Bild neu gesucht wird

  --- Segment i (darf ueber das Streckenende zaehlen) auf dem Weg dieses Fahrers, dazu seine Nummer und Route
  local function segOn(pl, i)
    local k = (i - 1) % G.NUM_SEGS + 1
    local rt = G.ROUTES.at(pl.route, (k - .5) * G.SEG_LEN)
    return rt and rt.segs[k] or G.segs[k], k, rt
  end

  local function open(s, k, rt)
    return s.gap or rt and rt.leap and k >= rt.leap.from and k <= rt.leap.to
  end

  --- Landestelle des Sprungs, der vor diesem Fahrer liegt oder in dem er gerade steckt: Segment, Route und ob er schon fliegt
  function LAND.target(pl)
    local first = floor(pl.z / G.SEG_LEN) + 1
    local gap, inside = false, false
    for i = first, first + AHEAD + LONGEST do
      local s, k, rt = segOn(pl, i)
      if not s then return nil end
      if open(s, k, rt) then gap, inside = true, inside or i == first
      elseif gap then
        local _, at, road = segOn(pl, i + BEYOND)
        return at, road, inside
      elseif i - first >= AHEAD then return nil end
    end
  end

  -- Ring von Radius r0 bis r1 um (x, y, z)
  local function ring(x, y, z, r0, r1, col, alpha, n)
    local s, c = 0, 1
    for i = 1, n do
      local a = i * 2 * pi / n
      local t, d = sin(a), cos(a)
      r3d.decal(x + s * r0, y, z + c * r0, x + s * r1, y, z + c * r1, x + t * r1, y, z + d * r1, x + t * r0, y, z + d * r0, col, alpha)
      s, c = t, d
    end
  end

  --- Ziel im laufenden Bild. Kamera und Zuschauer hat render/renderer3d.lua schon gesetzt.
  function LAND.draw(pl, now)
    if G.state ~= "race" and G.state ~= "countdown" or pl.finished or pl.field or G.SPLASH.busy() or G.FREE.back(pl) then return end
    local seg, route, inside = LAND.target(pl)
    if not seg then return end
    if icon == nil then
      icon = gfx.load_sprite("sprites/info/zeichen_landen.png") or false
      TURQ, WHITE = gfx.rgb(0, 212, 200), gfx.rgb(255, 255, 255)
    end
    local z = (seg - .5) * G.SEG_LEN
    local x, _, wz = G.evalTrack3D(z, 0, route)
    if not x then return end
    if memo.seg ~= seg or memo.route ~= route or memo.x ~= x then
      spot.route = route
      memo.seg, memo.route, memo.x, memo.y = seg, route, x, G.K3GROUND.at(spot, z, 0)
    end
    local y = memo.y
    local dx, dz = x - G.cam3dX, wz - G.cam3dZ
    local fx, fz = sin(G.cam3dYaw), cos(G.cam3dYaw)
    local front, side = dx * fx + dz * fz, dx * fz - dz * fx
    local dist = sqrt(dx * dx + dz * dz)

    if r3d.decal and front > 0 then
      local s = route and route.segs[seg] or G.segs[seg]
      local r, n = min(R_MAX, (s.hw or 6) * .8), dist < 60 and 20 or 12
      ring(x, y + LIFT, wz, 0, r, TURQ, 90, n)
      ring(x, y + LIFT + .01, wz, r * .82, r, WHITE, 240, n)
      ring(x, y + LIFT + .01, wz, r * .42, r * .60, WHITE, 240, n)
      ring(x, y + LIFT + .02, wz, 0, r * .22, TURQ, 255, max(8, floor(n / 2)))
    end

    if not icon or dist < NEAR then return end
    local ok, sx, sy, sc = r3d.project(x, y + HIGH, wz, false)
    local size = SMALL
    if ok and front > 1 then
      size = min(BIG, max(SMALL, sc * 2.6))
    else sx, sy = side < 0 and 0 or G.W, G.H * .4 end
    if not inside and (sx < EDGE or sx > G.W - EDGE) then return end      -- vor dem Absprung zeigt erst die Bahn, wo es langgeht
    sx = min(G.W - EDGE, max(EDGE, sx))
    local low = (G.inSplit or G.inSplitFrame) and LOW_SPLIT or LOW
    sy = max(TOP, min(low, sy)) - 3 * (1 + sin(now * 6))
    gfx.sprite_3d(icon, sx, sy, size / PIX, 0, G.H, false)
  end
end
