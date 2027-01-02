-- Lola-Kart 3D · Kart in der Vorschau: dreht sich auf dem Drehteller, fliegt am Schirm oder zuendet den Turbo
--
-- Garage (render/menu.lua) und Raum (render/lobby_seats.lua) zeigen ihre Karts hiermit. Woher die Bilder kommen, weiss
-- der Aufrufer: Er gibt paint(ansicht, gespiegelt, x, y, groesse, neigung, breite) mit, das Kart und Fahrer zeichnet.
--
--   SHOW.draw(o)   o = { cx, by = Mitte und Boden, scale, now, paint, what, ... }
--     what = "turn"    einmal rundherum
--            "swing"   nur hinten herum schwenken
--            "glide"   am Schirm: glider = Motiv, chute = Form, wind = halbe Breite des Fahrtwinds
--            "turbo"   von hinten mit Flammen: fx = Farbe, kart = Kart
--     tune = Unterbodenlicht und Aufkleber aus TUNE.of()
--     model = { kart, driver, col, mods } fuer die Fassung als 3D-Modell, wenn der Schalter "Karts" an ist
return function(G)
  local KIT = G.KIT
  local SHOW = {}
  G.SHOW = SHOW
  local sin, floor = math.sin, math.floor
  local canopy

  local STEPS = 1.8              -- Ansichten je Sekunde, eine Runde dauert knapp 7 Sekunden
  -- Drehteller: Ansicht, gespiegelt
  local RING = {
    { "front", false }, { "front_turn", false }, { "side", false }, { "drift", false },
    { "turn",  false }, { "soft",       false }, { "rear", false }, { "soft",  true  },
    { "turn",  true  }, { "drift",      true  }, { "side", true  }, { "front_turn", true },
  }

  local function spin(o)
    local turn = o.now * STEPS
    local step = floor(turn)
    local pose = RING[o.what == "swing" and 11 - math.abs(step % 16 - 8) or step % #RING + 1]
    o.paint(pose[1], pose[2], o.cx, o.by, o.scale, 0, G.ANIM.turntable(turn))
  end

  local function gusts(o)
    local s = o.scale
    for i = 0, 2 do
      local x = o.cx - o.wind + floor(o.now * 72 + i * 80) % math.max(1, floor(2 * o.wind - 26))
      KIT.panel(x, o.by - (78 - i * 25) * s, 26, 2, 1, KIT.WHITE, 170)
    end
  end

  --- Schirm ueber dem Kart, das paint() vor den Leinen zeichnet
  function canopy(o, paint)
    local s = o.scale
    local y = o.by - 46.5 * s + sin(o.now * 6.5) * 0.4 * s
    if o.chute > 1 then y = y - 3 * s                  -- hat seine Leinen schon im Bild
    else
      local strut = o.glider == 5 and G.C.gold or G.C.silver
      for side = -1, 1, 2 do gfx.line(o.cx + side * 13 * s, y - 10 * s, o.cx + side * 9 * s, o.by - 30 * s, strut) end
    end
    if paint then o.paint("rear", false, o.cx, o.by, 0.73 * s, sin(o.now * 2.2) * 1.5, 1) end
    local spr = G.ensureGliderSprite(o.glider, o.chute)
    if spr then gfx.sprite_3d(spr, o.cx, y, 0.71 * s, sin(o.now * 3.0) * 1.8, G.H, false) end
  end

  local function glide(o)
    gusts(o)
    canopy(o, true)
  end

  local function turbo(o)
    local y, s = o.by - 5 * o.scale, 0.9 * o.scale
    o.paint("rear", false, o.cx, y, s, 0, 1)
    if G.FX and G.FX.drawBoostFlames then G.FX.drawBoostFlames(nil, o.cx, y, s, o.now, o.fx, o.kart) end
  end

  --- Dasselbe als Modell (render/kart3d.lua). o.model = { kart, driver, col, mods } mit Namen und Farbe.
  --- false: Karts sind auf "Gemalt" gestellt oder dieses Modell baut noch.
  local function model(o)
    local K3D, m = G.K3D, o.model
    if not m or not K3D.on then return false end
    local now, what = o.now, o.what
    m.tune = o.tune
    m.now, m.cx, m.by, m.scale, m.speed, m.spin = now, o.cx, o.by - 9 * o.scale, 0.95 * o.scale, 0.15, now * 2      -- vordere Raeder stehen im Bild tiefer
    m.steer, m.look, m.cheer, m.fly, m.lift, m.nozzles, m.roll = sin(now * 1.3) * 0.7, sin(now * 0.7) * 0.5, 0, nil, 0, nil, 0
    if what == "turn" then
      m.yaw = math.pi + now * math.pi * 2 / 7
      if now % 7 < 1.4 then m.cheer = sin(now % 7 / 1.4 * math.pi) end        -- einmal je Runde wird vor Freude gewunken
    elseif what == "swing" then m.yaw = sin(now * 0.8) * 1.25
    elseif what == "glide" then m.yaw, m.scale, m.fly, m.speed, m.roll = 0, 0.73 * o.scale, now, 0.9, sin(now * 2.2) * 0.03
    else m.yaw, m.speed, m.spin, m.nozzles, m.nod = sin(now * 0.9) * 0.10, 1, now * 30, {}, -0.10 end
    if what == "glide" then
      gusts(o)
      if not K3D.show(m) then return false end
      canopy(o)
    elseif what == "turbo" then
      m.by, m.scale = o.by - 9 * o.scale, 0.9 * o.scale
      if not K3D.show(m) then return false end
      if G.FX and G.FX.drawBoostFlames then G.FX.drawBoostFlames({ nozzles = m.nozzles, x = 0 }, o.cx, m.by, m.scale, now, o.fx, o.kart) end
    else return K3D.show(m) end
    return true
  end

  function SHOW.draw(o)
    if o.what == "turn" or o.what == "swing" then G.TUNE.halo(o.tune, o.cx, o.by, o.scale, o.now) end
    if model(o) then return end
    if o.what == "glide" then glide(o) elseif o.what == "turbo" then turbo(o) else spin(o) end
  end
end
