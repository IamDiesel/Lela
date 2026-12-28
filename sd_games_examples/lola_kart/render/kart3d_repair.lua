-- Lola-Kart 3D · Der Fahrer steht als 3D-Modell neben seinem Kart: Beine, Hammer und die Bewegungen der Reparatur
--
-- Am Steuer sieht man keine Beine. Hier bekommt jeder Fahrer welche, dazu einen Hammer. Kopf, Rumpf, Arme und Schwanz stellt
-- weiter DRV.pose (render/kart3d_drivers.lua), nur die Haende bekommen eigene Ziele.
--   DRV.stand(fahrer, o, boden, haltung, place)   haltung wie REPAIR.act (render/repair.lua)
return function(G)
  local sin, cos, pi, abs, max = math.sin, math.cos, math.pi, math.abs, math.max
  local K, DRV = G.K3KIT, G.K3DRV
  local rgb, seg, on, point = gfx.rgb, K.seg, K.on, K.point
  local PART = DRV.TOOLS.PART

  local HIP, HIP_DOBBY = 0.44, 0.24
  local WEB, WEB2, WHITE = rgb(255, 162, 40), rgb(226, 122, 22), rgb(250, 250, 252)
  -- Beinkleid: { Bein, Strumpf, Schuh }; wer fehlt, hat Fell und Pfoten. Kostueme bringen es als r.legs mit
  local CLOTHES = {
    baby = { rgb(136, 132, 214), rgb(108, 104, 192), rgb(252, 205, 172) },
    girl = { rgb(70, 62, 98), rgb(70, 62, 98), WHITE },
    boy = { rgb(252, 205, 172), WHITE, rgb(40, 60, 120) },
  }

  --- Bein, Gelenk oben an der Huefte, der Fuss zeigt nach +z
  function PART.leg(r)
    local m = G.M3.newMesh()
    if r.id == "dobby" then                               -- Strebe mit Laufrad
      K.tube(m, { { 0, 0.06, 0, 0.045 }, { 0, -HIP_DOBBY + 0.13, 0, 0.045 } }, 6, rgb(120, 130, 146), rgb(120, 130, 146), rgb(120, 130, 146))
      K.lathe(m, "x", 0, -HIP_DOBBY + 0.13, 0, seg(14), { { -0.05, 0.10, rgb(196, 204, 216) }, { -0.05, 0.13, rgb(44, 50, 60) }, { 0.05, 0.13, rgb(44, 50, 60) }, { 0.05, 0.10, rgb(196, 204, 216) } }, rgb(196, 204, 216), rgb(196, 204, 216))
      return K.outline(m, 0.014)
    end
    if r.hand == "wing" then                              -- Ente und Pinguine: duenne Beine, Schwimmfuesse
      K.tube(m, { { 0, 0.05, 0, 0.10 }, { 0, -0.10, 0, 0.09 }, { 0, -0.16, 0, 0.045 }, { 0, -HIP + 0.04, 0, 0.042 } }, seg(8), function(k) return k == 1 and r.upper or WEB end, r.upper, WEB)
      for i = -1, 1 do K.tube(m, { { 0, -HIP + 0.05, -0.03, 0.045 }, { i * 0.08, -HIP + 0.035, 0.13, 0.05 }, { i * 0.13, -HIP + 0.025, 0.25, 0.02 } }, 6, i == 0 and WEB or WEB2, WEB, WEB) end
      return K.outline(m, 0.014)
    end
    local c = r.legs or CLOTHES[r.id]
    local leg, sock, foot = r.upper, r.ring or r.lower, r.tip
    if c then leg, sock, foot = c[1], c[2], c[3] end
    K.tube(m, { { 0, 0.06, 0, 0.10 }, { 0, -0.02, 0, 0.135 }, { 0, -0.16, 0, 0.125 }, { 0, -0.25, 0, 0.11 }, { 0, -HIP + 0.07, 0, 0.10 } }, seg(9), function(k) return k >= 3 and sock or leg end, leg, sock)
    K.ellipsoid(m, { 0, -HIP + 0.075, 0.06, 0.125, 0.085, 0.19 }, seg(10), seg(7), foot)
    if not c and K.fine then for i = -1, 1 do K.ellipsoid(m, { i * 0.065, -HIP + 0.065, 0.21, 0.045, 0.050, 0.050 }, 6, 4, foot) end end
    return K.outline(m, 0.018)
  end

  --- Hammer laengs auf +z, Nullpunkt in der Hand
  function PART.hammer()
    local m = G.M3.newMesh()
    local wood, tin, tin2, red = rgb(196, 134, 78), rgb(150, 160, 178), rgb(206, 214, 226), rgb(222, 60, 60)
    K.tube(m, { { 0, 0, -0.14, 0.036 }, { 0, 0, 0.62, 0.030 } }, 6, wood, wood, wood)
    m:box(-0.075, -0.19, 0.52, 0.075, 0.14, 0.68, tin, tin2):box(-0.085, -0.25, 0.51, 0.085, -0.19, 0.69, tin2, tin2):box(-0.070, 0.14, 0.53, 0.070, 0.23, 0.67, red, red)
    return K.outline(m, 0.018)
  end

  DRV.EXTRA = { "leg", "hammer" }                         -- nur bei einer Panne gebaut, siehe K3D.prepareFigure

  local grips = {}                                        -- Ziele der Haende, [1] rechts, [-1] links
  local function grip(s, torso) return point(grips[s][4] or torso, grips[s][1], grips[s][2], grips[s][3]) end

  function DRV.stand(id, o, ground, a, place)
    local r = DRV.rig(id)
    local now, dobby = o.now, r.id == "dobby"
    local hip, arm = dobby and HIP_DOBBY or HIP, -a.side  -- der Hammer ist in der Hand, die zur Kamera zeigt
    local swing, kick = a.swing, a.kick
    local up = sin(a.seat * pi) * 0.9 + a.seat * 0.35 + (a.mad and abs(sin(now * 11)) * 0.09 or 0)
    local step = on(ground, 0, up, kick * 0.95 + swing * 0.42)
    local seat = on(step, 0, hip, 0, 0, swing * 0.24 - kick * 0.42 - (1 - swing) * 0.08, 0)

    local x, y = (r.half or 0.40) * 0.80 + (dobby and 0.45 or 0.20), r.neck - 0.10
    -- Der Hammer kreist seitlich am Kopf vorbei: oben hinter der Schulter, unten am Blech
    local tool = on(seat, arm * x, y, 0.06, arm * -0.16, -2.0 + swing * 2.35 + (a.mad and 0 or sin(now * 3) * 0.05), 0)
    grips[arm] = { 0, 0, 0.30, tool }
    if a.mad then grips[-arm] = { -arm * (x + 0.10), y + 0.32 + sin(now * 22) * 0.10, 0.22 }      -- drohende Faust
    else grips[-arm] = { -arm * (x - 0.08), 0.20, 0.12 } end                                      -- Hand in die Huefte
    o.grip, o.far = grip, o.far
    o.look = a.mad and sin(now * 13) * 0.42 or arm * 0.12
    o.nod = a.mad and -0.10 + sin(now * 19) * 0.10 or swing * 0.10
    o.lean, o.tilt = a.mad and sin(now * 17) * 0.07 or 0, 0
    DRV.pose(id, o, seat, seat, place)
    o.grip = nil
    place("hammer", on(tool, 0, 0, 0.30))
    for s = -1, 1, 2 do
      local lift = s == arm and kick or 0
      place("leg", on(step, s * (dobby and 0.20 or 0.17), hip, 0, s * 0.18, -1.45 * lift + (s == arm and -0.10 or 0.16) * swing + a.seat * -0.5, 0))
    end
  end
end
