-- Lola-Kart 3D · Strecke 13: Rittersaal, Kueche, Geheimgang und Turm von innen
--
-- Innen groesser als aussen: Die Raeume liegen bei S13.IN_Y tief unter der Burg. Saalkoordinaten: x quer, z laengs in
-- Fahrtrichtung, y ueber dem Boden; hier() rechnet sie in Burg-Koordinaten um (tracks/track13_kit.lua).
return function(G, S13, KIT)
  local B = {}
  local sin, cos, pi, max, min, floor, abs = math.sin, math.cos, math.pi, math.max, math.min, math.floor, math.abs
  local T, rnd = KIT.T, KIT.rnd
  local IY, IZ = S13.IN_Y, S13.IN_Z
  local W, L, HH = 30, 128, 30                                  -- Saal: halbe Breite, Laenge, Hoehe der Waende
  local STONE, WOOD, DARK, WHITE = { 255, 250, 238 }, { 176, 122, 76 }, { 104, 70, 46 }, { 252, 246, 228 }
  local RED, GOLD, BLUE, BLACK = { 200, 50, 54 }, { 244, 196, 72 }, { 66, 96, 176 }, { 8, 6, 8 }
  local UP = { 0, 1, 0 }

  local function full() return G.detail3d >= 2 end
  local function hier(p) return { p[1], p[2] + IY, p[3] + IZ } end
  local function q(a, b, c, d, col, tex, u, v, n) KIT.quad(hier(a), hier(b), hier(c), hier(d), col, tex, u, v, n) end
  local function t3(a, b, c, col, n) KIT.tri(hier(a), hier(b), hier(c), col, n) end
  local function b(x0, y0, z0, x1, y1, z1, c, t, sc) KIT.box(x0, IY + y0, z0 + IZ, x1, IY + y1, z1 + IZ, c, t, sc) end
  local function disc(x, y, z, r, h, c, n)
    local p = {}
    n = n or full() and 8 or 5
    for i = 0, n - 1 do p[i + 1] = { x + cos(i * 2 * pi / n) * r, z + IZ + sin(i * 2 * pi / n) * r } end
    KIT.prism(p, IY + y, IY + y + h, c)
  end
  --- Wand von (ax, az) nach (bx, bz), Licht kommt schraeg von oben
  local function wall(ax, az, bx, bz, y0, y1, n, c, tex, us, vs) q({ ax, y1, az }, { bx, y1, bz }, { bx, y0, bz }, { ax, y0, az }, c or STONE, tex or T.WALL, us or 1.6, vs or 3, { n[1], .7, n[2] }) end
  local function floor2(x0, z0, x1, z1, c, y) q({ x0, y or 0, z1 }, { x1, y or 0, z1 }, { x1, y or 0, z0 }, { x0, y or 0, z0 }, c, T.COB, (x1 - x0) / 8, (z1 - z0) / 8, UP) end

  --- Feuer aus drei Zungen
  local function fire(x, y, z, s)
    for i = 0, 2 do
      local a = i * pi / 3
      t3({ x + cos(a) * s, y, z + sin(a) * s }, { x - cos(a) * s, y, z - sin(a) * s }, { x, y + s * (2.4 + i * .5), z }, i == 1 and { 255, 206, 70 } or { 255, 140, 40 }, UP)
    end
  end

  local function corridor()                                      -- dunkler Gang hinter der Tuer
    for i = 0, 2 do
      local z0, z1 = -36 + i * 12, -24 + i * 12
      local c = { 90 + i * 60, 86 + i * 58, 80 + i * 54 }
      floor2(-7, z0, 7, z1, c)
      for s = -1, 1, 2 do wall(s * 7, z0, s * 7, z1, 0, 10, { -s, 0 }, c, nil, 1.4, 1.1) end
      q({ -7, 10, z1 }, { 7, 10, z1 }, { 7, 10, z0 }, { -7, 10, z0 }, { c[1] * .7, c[2] * .7, c[3] * .7 }, T.WOOD, 1, 1, { 0, 1, 0 })
    end
    wall(-7, -35.9, 7, -35.9, 0, 10, { 0, 1 }, BLACK)
    wall(-W, 0, -7, 0, 0, HH + 14, { 0, 1 }) wall(7, 0, W, 0, 0, HH + 14, { 0, 1 }) wall(-7, 0, 7, 0, 10, HH + 14, { 0, 1 }, nil, nil, .8, 3)
  end

  local function hall()
    local part = full() and 8 or 4
    local step = L / part
    for i = 0, part - 1 do
      local z0, z1 = i * step, i * step + step
      for k = -2, 1 do floor2(k * 15, z0, k * 15 + 15, z1, (i + k) % 2 == 0 and { 236, 226, 206 } or { 206, 192, 168 }) end
      for s = -1, 1, 2 do
        wall(s * W, z0, s * W, z1, 0, HH, { -s, 0 }, nil, nil, step / 10)
        q({ 0, HH + 14, z0 }, { 0, HH + 14, z1 }, { s * W, HH, z1 }, { s * W, HH, z0 }, { 160, 112, 72 }, T.WOOD, 2, 3, { 0, .7, 0 })
      end
      if i > 0 then b(-W, HH - 1.6, z0 - .8, W, HH, z0 + .8, DARK) if full() then b(-.8, HH, z0 - .8, .8, HH + 13, z0 + .8, DARK) end end
    end
    -- Stirnwand mit Durchfahrt zur Kueche, darueber die Empore des Katzenkoenigs
    for s = -1, 1, 2 do wall(s * W, L, s * 7.4, L, 0, HH + 14, { 0, -1 }, nil, nil, 2, 4) end
    wall(-7.4, L, 7.4, L, 10.6, HH + 14, { 0, -1 }, nil, nil, 1.5, 3)
    b(-12, 11, 117, 12, 12.6, L, { 150, 100, 62 }, T.WOOD)
    for s = -1, 1, 2 do b(s * 10.6 - .9, 0, 118, s * 10.6 + .9, 11, 119.8, DARK) b(s * 12 - .3, 12.6, 117, s * 12 + .3, 14.6, L, WOOD) end
    for i = 0, full() and 11 or 5 do local x = -11.7 + i * (full() and 2.1 or 4.6) b(x - .2, 12.6, 117, x + .2, 14.4, 117.4, WOOD) end
    b(-12.3, 14.4, 116.9, 12.3, 14.9, 117.5, GOLD)
    b(-3, 12.6, 123, 3, 14.2, 127, GOLD) b(-3, 14.2, 126, 3, 21, 127, RED)
    for s = -1, 1, 2 do t3({ s * 3, 21, 126 }, { s * 1, 21, 126 }, { s * 2.6, 23.6, 126 }, GOLD, { 0, .8, -.4 }) end
    -- Wappen: roter und goldener Schild mit Katzenkopf
    local z = L - .5
    q({ -7, 42, z }, { 7, 42, z }, { 7, 25, z }, { -7, 25, z }, RED, nil, 1, 1, { 0, .8, -.4 })
    t3({ -7, 42, z - .4 }, { 7, 25, z - .4 }, { -7, 25, z - .4 }, GOLD, { 0, .8, -.4 })
    q({ -4, 36.5, z - .8 }, { 4, 36.5, z - .8 }, { 4, 29, z - .8 }, { -4, 29, z - .8 }, WHITE, nil, 1, 1, { 0, .8, -.4 })
    for s = -1, 1, 2 do
      t3({ s * 4, 36.4, z - .8 }, { s * 1.4, 36.4, z - .8 }, { s * 3.8, 40, z - .8 }, WHITE, { 0, .8, -.4 })
      b(s * 2 - .6, 32.8, z - 1.4, s * 2 + .6, 34.4, z - 1, { 40, 34, 46 })
    end
    b(-.6, 31, z - 1.4, .6, 31.9, z - 1, { 232, 96, 120 })
    -- bunte Fenster und Banner, unten zerkratzt
    local cols = { { 120, 190, 250 }, { 250, 214, 110 }, { 236, 110, 110 }, { 130, 210, 150 } }
    for s = -1, 1, 2 do
      for _, zz in ipairs({ 24, 56, 88 }) do
        local x, n = s * (W - .5), { -s, .9, .2 }
        q({ x, 26, zz - 5 }, { x, 26, zz + 5 }, { x, 11, zz + 5 }, { x, 11, zz - 5 }, DARK, nil, 1, 1, n)
        x = x - s * .4
        for i = 0, 1 do for k = 0, full() and 2 or 0 do
          local top, h = 25.4 - k * 4.9, full() and 4.4 or 14
          q({ x, top, zz - 4.5 + i * 4.7 }, { x, top, zz - .2 + i * 4.7 }, { x, top - h, zz - .2 + i * 4.7 }, { x, top - h, zz - 4.5 + i * 4.7 }, cols[(i + k + zz // 32) % 4 + 1], nil, 1, 1, n)
        end end
      end
      for n, zz in ipairs({ 40, 72 }) do
        local x, c = s * (W - .6), (n + (s + 1) / 2) % 2 == 0 and RED or BLUE
        for k = 0, 4 do
          local lo = 9 + (k * 7 % 4) * 1.3
          q({ x, 27, zz - 5 + k * 2 }, { x, 27, zz - 3.1 + k * 2 }, { x, lo, zz - 3.1 + k * 2 }, { x, lo + .8, zz - 5 + k * 2 }, k == 2 and GOLD or c, nil, 1, 1, { -s, .8, 0 })
        end
      end
    end
  end

  -- Festtafel: 5 hoch, mit Rampen. Baguettes liegen als Randstein laengs, damit niemand in die Suppe faellt.
  local TX, TH, Z0, Z1 = 8.6, 5, 34, 80
  local function feast()
    b(-TX, TH - .9, Z0, TX, TH - .05, Z1, { 150, 100, 62 }, T.WOOD)
    for s = -1, 1, 2 do
      for zz = Z0 + 2, Z1 - 2, 14 do b(s * 7.2 - .6, 0, zz - .6, s * 7.2 + .6, TH - .9, zz + .6, DARK) end
      b(s * 13 - 1.7, 2.2, Z0 + 2, s * 13 + 1.7, 2.9, Z1 - 2, WOOD, T.WOOD)
      for zz = Z0 + 4, Z1 - 4, 19 do b(s * 13 - .5, 0, zz, s * 13 + .5, 2.2, zz + 1, DARK) end
      for i = 0, full() and 6 or 3 do                              -- Baguettes
        local len = full() and 5.6 or 10
        local z = Z0 + 1 + i * (len + .9)
        b(s * 7.5 - .55, TH, z, s * 7.5 + .55, TH + 1.1, z + len, { 226, 164, 88 })
        if full() then for k = 0, 3 do b(s * 7.5 - .58, TH + 1.1, z + .6 + k * 1.3, s * 7.5 + .3, TH + 1.16, z + 1 + k * 1.3, { 250, 220, 160 }) end end
      end
      for i = 0, full() and 4 or 1 do                              -- Teller, Fische, Kelche vor den Gaesten
        local zz = Z0 + 5 + i * 9
        disc(s * 8.2, TH + 1.15, zz + 2, .9, .15, { 220, 224, 234 })
        b(s * 8.2 - .3, TH + 1.3, zz + 1.3, s * 8.2 + .3, TH + 1.7, zz + 2.6, { 120, 170, 210 })
      end
    end
    -- Radleuchter
    for _, zz in ipairs(full() and { 30, 63, 96 } or { 60 }) do
      local n = full() and 10 or 6
      for i = 0, n - 1 do
        local a, e = i * 2 * pi / n, (i + 1) * 2 * pi / n
        local x0, y0, x1, y1 = cos(a) * 7, sin(a) * 7, cos(e) * 7, sin(e) * 7
        q({ x0, 27.6, zz + y0 }, { x1, 27.6, zz + y1 }, { x1, 26.4, zz + y1 }, { x0, 26.4, zz + y0 }, DARK, nil, 1, 1, { -x0, 1, -y0 })
        b(x0 - .35, 27.6, zz + y0 - .35, x0 + .35, 29, zz + y0 + .35, WHITE)
        t3({ x0 - .5, 29, zz + y0 }, { x0 + .5, 29, zz + y0 }, { x0, 30.8, zz + y0 }, { 255, 196, 60 }, UP)
      end
      b(-7, 26.7, zz - .3, 7, 27.3, zz + .3, DARK) b(-.2, 27, zz - .2, .2, 43, zz + .2, { 70, 66, 74 })
    end
    -- Kamin
    local kx = W - 5
    b(kx, 0, 101, W, 14, 103, STONE, T.RUIN) b(kx, 0, 111, W, 14, 113, STONE, T.RUIN) b(kx - 1, 14, 100, W, 17, 114, STONE, T.RUIN) b(kx + 1, 17, 103, W, 30, 111, STONE, T.RUIN)
    q({ W - .8, 14, 103 }, { W - .8, 14, 111 }, { W - .8, 0, 111 }, { W - .8, 0, 103 }, { 44, 34, 36 }, nil, 1, 1, { -1, 1, 0 })
    fire(kx + 2.6, .4, 105.4, 1.5) fire(kx + 2.6, .4, 108.6, 1.7)
  end

  -- Kueche: niedriger Raum, links der Herd mit den Kesseln, rechts Regale. Ausgang rechts hinten in den Turm.
  local KX0, KX1, KZ1, KH = -24, 24, 192, 17
  local OPEN = 158                                              -- ab hier ist die rechte Wand zum Turm hin offen
  local NOOK = 38                                               -- so weit reicht der Vorraum neben der Rampe
  -- Dieselben Waende zum Fahren: Bis hierher kommt man in der ganzen Kueche (ROUTES.roomStep). true = offener Durchgang, nur in Fahrtrichtung. Wer etwas umstellt, muss beides aendern.
  local SOLID = {
    { KX0, L, KX0, KZ1 }, { KX0, KZ1, KX1, KZ1 }, { KX0, L, -7.4, L }, { 7.4, L, KX1, L }, { -7.4, L, 7.4, L, true }, { KX1, L, KX1, 134.5 }, { KX1, 150, KX1, OPEN }, { KX1, 182, KX1, KZ1 },
    { KX0, 150, KX0 + 8, 150 }, { KX0 + 8, 150, KX0 + 8, 180 }, { KX0, 180, KX0 + 8, 180 },                               -- Herd
    { -14, KZ1 - 3, 20, KZ1 - 3 }, { -14, KZ1 - 3, -14, KZ1 }, { 20, KZ1 - 3, 20, KZ1 },                                 -- Regale
    { KX1, 134.5, KX1 + 5, 134.5 }, { KX1, 150, KX1 + 5, 150 }, { KX1 + 1.5, 134.5, KX1 + 1.5, 150, true },              -- Geheimgang: hinaus, aber nicht zurueck
    { 28.5, 132.6, 24.6, 136.2 }, { 24.6, 136.2, 22.3, 137.8 }, { 29.9, 143.5, 26.8, 145.5 },                             -- seine Mauern, so weit sie in die Oeffnung ragen
    { KX0, 132.4, KX0 + 4.4, 132.4 }, { KX0 + 4.4, 132.4, KX0 + 4.4, L }, { KX0 + 8, 158.4, KX0 + 11.6, 158.4 }, { KX0 + 11.6, 158.4, KX0 + 11.6, 161.8 }, { KX0 + 11.6, 161.8, KX0 + 8, 161.8 },   -- Huhn, Koch
    { KX1 - 3, 182, NOOK + 16, 182 }, { KX1, OPEN, NOOK, OPEN }, { NOOK, OPEN, NOOK, 170.4 }, { NOOK, 170.4, NOOK + 16, 170.4 },   -- Vorraum zum Turm
    { KX1 - 3, 182, 21.9, 183.5 }, { 21.9, 183.5, 17.6, 190.4 },                          -- die runde Turmmauer schneidet die Ecke ab
  }
  --- Freier Raum fuer die Hauptstrecke segs[first..last] und das Ende des Geheimgangs
  function B.room(segs, first, last, route)
    local ox, oz, walls, sight = KIT.OX, KIT.OZ + IZ, {}, {}
    for i, w in ipairs(SOLID) do walls[i] = { w[1] + ox, w[2] + oz, w[3] + ox, w[4] + oz } if not w[5] then sight[#sight + 1] = walls[i] end end
    local room = { first = first, last = last, walls = walls, sight = sight,
      enter = function(x, z) return x - ox < KX1 - 1.4 and z - oz > L end,
      goal = function(x, z)                                       -- der Reihe nach: aus den Ecken heraus, dann zur Rampe
        x, z = x - ox, z - oz
        local gx, gz = 30, 173
        if z > KZ1 - 4.4 and abs(x - 3) > 14 then gx, gz = x, 180                -- neben den Regalen
        elseif z > 180.6 and x > 15 and x < KX1 then gx, gz = 14, 178            -- hinter dem Mauerstueck am Vorraum
        elseif x > KX1 - 2 and z < 150 then gx, gz = 16, 146                     -- im Geheimgang
        elseif x < KX0 + 9.5 and z < 150 then gx, gz = 0, 148                    -- vor dem Herd
        elseif x > KX1 + 6 then gx, gz = 60, 176 if z < 168 then gx = 35 end end -- Vorraum
        return gx + ox, gz + oz
      end }
    for i = first, last do segs[i].room = room end
    route.room = room
  end
  local function kitchen()
    for i = 0, 3 do for k = 0, 3 do
      local x, z = KX0 + k * 12, L + i * 16
      floor2(x, z, x + 12, z + 16, (i + k) % 2 == 0 and { 232, 214, 190 } or { 196, 150, 118 })
      q({ x, KH, z + 16 }, { x + 12, KH, z + 16 }, { x + 12, KH, z }, { x, KH, z }, { 150, 116, 84 }, T.WOOD, 1, 1.4, UP)
    end end
    local c = { 250, 232, 206 }
    wall(KX0, L, KX0, KZ1, 0, KH, { 1, 0 }, c, nil, 6, 1.8)
    wall(KX0, KZ1, KX1, KZ1, 0, KH, { 0, -1 }, c, nil, 5, 1.8)
    wall(KX0, L + .1, -7.4, L + .1, 0, KH, { 0, 1 }, c, nil, 2, 1.8) wall(7.4, L + .1, KX1, L + .1, 0, KH, { 0, 1 }, c, nil, 2, 1.8) wall(-7.4, L + .1, 7.4, L + .1, 10.6, KH, { 0, 1 }, c, nil, 1.6, .7)
    wall(KX1, L, KX1, 134.5, 0, KH, { -1, 0 }, c, nil, 1, 1.8) wall(KX1, 150, KX1, OPEN, 0, KH, { -1, 0 }, c, nil, 1.4, 1.8) wall(KX1, 134.5, KX1, 150, 8, KH, { -1, 0 }, c, nil, 1.4, .9) wall(KX1, 182, KX1, KZ1, 0, KH, { -1, 0 }, c, nil, 1, 1.8) wall(KX1, OPEN, KX1, 182, 11, KH, { -1, 0 }, c, nil, 1.6, .7)
    -- Muendung des Geheimgangs: links und rechts bis an seine Waende verkleidet
    for _, zz in ipairs({ 134.5, 150 }) do wall(KX1, zz, KX1 + 5, zz, 0, 8, { 0, zz < 140 and 1 or -1 }, { 120, 110, 100 }, T.RUIN, .5, 1) end
    floor2(KX1, 134.5, KX1 + 7, 150, { 150, 140, 128 }, -.03)
    wall(KX1 + 5, 150, KX1 + 5.5, 143.6, 0, 8.4, { -1, 0 }, { 120, 110, 100 }, T.RUIN, .7, 1)     -- zwischen Verkleidung und Gang
    -- Herd mit drei Kesseln
    b(KX0, 0, 150, KX0 + 8, 4.4, 180, { 226, 206, 180 }, T.RUIN)
    b(KX0, 11.4, 148, KX0 + 9, KH, 182, { 236, 220, 194 }, T.PLASTER)
    for i, z in ipairs({ 155, 165, 175 }) do
      disc(KX0 + 4.4, 5, z, 3, 3, { 118, 112, 128 }) disc(KX0 + 4.4, 8.02, z, 2.6, .1, ({ { 236, 150, 70 }, { 130, 190, 110 }, { 120, 180, 210 } })[i])
      fire(KX0 + 8.3, 1, z, .8)
      b(KX0 + 7.9, .4, z - 2, KX0 + 8.05, 3.4, z + 2, { 50, 36, 34 })
    end
    -- Regale: Krautkoepfe, Milchkannen, Kaese
    for k = 0, 2 do
      local y = 3 + k * 4
      b(-14, y, KZ1 - 3, 20, y + .4, KZ1, WOOD, T.WOOD)
      for i = 0, full() and 8 or 3 do
        local x = -12.5 + i * (full() and 3.8 or 9)
        local e = (i * 5 + k * 3) % 4
        if e == 0 then disc(x, y + .4, KZ1 - 1.6, 1.1, 1.7, { 116, 176, 86 }) elseif e == 1 then disc(x, y + .4, KZ1 - 1.6, .8, 2.4, { 214, 218, 228 })
        elseif e == 2 then disc(x, y + .4, KZ1 - 1.6, 1.4, 1, { 252, 214, 90 }) else b(x - 1, y + .4, KZ1 - 2.4, x + 1, y + 1.6, KZ1 - .8, { 196, 120, 80 }) end
      end
    end
    -- Fische und Wuerste an der Stange
    b(-18, 13.6, 151.7, 18, 14, 152.1, DARK)
    for i = 0, full() and 9 or 4 do
      local x = -16 + i * (full() and 3.5 or 8)
      if abs(x - 3) > 1 or true then
        if i % 3 == 2 then b(x - .3, 10.4, 151.6, x + .3, 13.6, 152.2, { 196, 84, 66 })
        else b(x - .5, 10.9, 151.7, x + .5, 13.4, 152.1, { 130, 178, 214 }) t3({ x - .8, 10.1, 151.9 }, { x + .8, 10.1, 151.9 }, { x, 11.2, 151.9 }, { 92, 142, 190 }, UP) end
      end
    end
  end

  -- Turm: runde Mauer, Rampe innen herum, in der Mitte waechst der Schatz bis obenhin
  local function tower(H)
    local n = full() and 28 or 14
    local out, inn, top = H.r + 7, H.r - 6.6, H.y + 16
    local a0 = -pi / 2
    local function P(a, r) return H.x + cos(a) * r, H.z + sin(a) * r end
    for i = 0, n - 1 do
      local a, e = a0 + i * 2 * pi / n, a0 + (i + 1) * 2 * pi / n
      local x0, z0 = P(a, out) local x1, z1 = P(e, out)
      local m = (a + e) / 2
      local n1 = { -cos(m), -sin(m) }
      -- Oeffnungen: unten zur Kueche (a = -90 bis -140 Grad), oben zum Wehrgang
      local d = (m + pi / 2 + pi) % (2 * pi) - pi
      local low = d < 0 and d > -.8 and 12 or 0
      local d2 = (m - (a0 + H.turns * 2 * pi) + pi) % (2 * pi) - pi
      local hole = d2 > .2 and d2 < .9
      if hole then wall(x0, z0, x1, z1, low, H.y - .5, n1, nil, nil, 1, 4) wall(x0, z0, x1, z1, H.y + 10, top, n1, nil, nil, 1, .8)
      else wall(x0, z0, x1, z1, low, top, n1, nil, nil, 1, 5) end
      -- Boden, Decke
      q({ H.x, 0, H.z }, { x0, 0, z0 }, { x1, 0, z1 }, { H.x, 0, H.z }, { 190, 176, 156 }, T.COB, 2, 2, UP)
      q({ H.x, top + 10, H.z }, { x0, top, z0 }, { x1, top, z1 }, { H.x, top + 10, H.z }, { 140, 98, 64 }, T.WOOD, 1, 3, UP)
      if i % 4 == 1 and not hole then                               -- Schiessscharte mit Himmel
        local mx, mz = P(m, out - .3)
        local tx, tz = -sin(m) * .9, cos(m) * .9
        for _, y in ipairs({ 18, 40 }) do q({ mx - tx, y + 6, mz - tz }, { mx + tx, y + 6, mz + tz }, { mx + tx, y, mz + tz }, { mx - tx, y, mz - tz }, { 150, 206, 250 }, nil, 1, 1, { n1[1], 1, n1[2] }) end
      end
    end
    -- Vorraum zwischen Kueche und Turm
    wall(KX1, OPEN, NOOK, OPEN, 0, 12, { 0, 1 }, nil, nil, 1.4, 1.4) wall(NOOK, OPEN, NOOK, 170.4, 0, 12, { -1, 0 }, nil, nil, 1, 1.4)
    wall(NOOK, 170.4, KX1 + 30, 170.4, 0, 12, { 0, 1 }, nil, nil, 1.6, 1.4)
    wall(KX1 - 3, 182, KX1 + 2, 182, 0, 12, { 0, -1 }, nil, nil, .6, 1.4)
    floor2(KX1, OPEN, KX1 + 30, 182, { 214, 200, 178 }, .02) q({ KX1, 12, 182 }, { KX1 + 30, 12, 182 }, { KX1 + 30, 12, OPEN }, { KX1, 12, OPEN }, { 120, 84, 56 }, T.WOOD, 2, 1, UP)
    -- Schatz: Haufen aus Gold, darin Pokale, Kronen, Fischbuechsen
    local rings = { { inn - 1, 0 }, { inn - 5, 9 }, { inn - 11, 20 }, { inn - 17, 27 }, { .5, 31 } }
    local m = full() and 14 or 8
    for k = 1, #rings - 1 do
      local p, u = rings[k], rings[k + 1]
      for i = 0, m - 1 do
        local a, e = i * 2 * pi / m, (i + 1) * 2 * pi / m
        -- Unebenheit je Eckpunkt, nicht je Feld: Sonst passen Nachbarn nicht aneinander und man schaut durch den Haufen
        local function R(ring, corner, w)
          local r, x, z = rings[ring], P(w, rings[ring][1])
          return { x, r[2] + (ring > 1 and (corner % m * 7 + ring * 5) % 3 * .5 or -.3), z }
        end
        q(R(k + 1, i, a), R(k + 1, i + 1, e), R(k, i + 1, e), R(k, i, a), (i + k) % 3 == 0 and { 255, 255, 255 } or (i + k) % 3 == 1 and { 226, 226, 226 } or { 242, 242, 242 }, T.GOLD, 1.6, 1.6, { cos(a), 1.2, sin(a) })
      end
    end
    for i = 1, full() and 46 or 7 do
      local a, r = i * 2.4, 6 + (i * 37 % 100) / 100 * (inn - 9)
      local y = max(0, 31 - r * 1.42)
      local x, z = P(a, r)
      local e = i % 5
      if e == 0 then disc(x, y, z, 1.1, 1.6, { 236, 90, 90 }, 6) elseif e == 1 then disc(x, y, z, .4, 1.8, { 255, 232, 140 }, 6) disc(x, y + 1.8, z, 1.1, 1.2, { 255, 214, 90 }, 6)
      elseif e == 2 then b(x - .9, y, z - .9, x + .9, y + 1.8, z + .9, { 90, 200, 190 }) elseif e == 3 then b(x - 1.6, y, z - 1, x + 1.6, y + 1.6, z + 1, { 150, 92, 50 }) b(x - 1.7, y + 1.6, z - 1.1, x + 1.7, y + 2, z + 1.1, GOLD)
      else disc(x, y, z, 1.3, .7, { 200, 208, 220 }, 6) end
    end
  end

  -- Geheimgang neben dem Saal: niedrig, Spinnweben, Kisten mit Baldrian
  local function secret()
    local segs = S13.secret.segs
    local step = full() and 1 or 2
    for i = S13.secretCut + 1, S13.secret.to - 1, step do
      local s, e = segs[i], segs[min(i + step, S13.secret.to)]
      local w = s.hw + .9
      local function p(g, o, y) return { g.wx - KIT.OX + g.rx * o, g.wy + y, g.wz - KIT.OZ + g.rz * o } end
      local x, z = s.wx - KIT.OX, s.wz - KIT.OZ - IZ
      if x > KX1 + 1 then
        local dim = i < S13.secretCut + 6 and { 130, 120, 110 } or { 206, 190, 168 }
        for side = -1, 1, 2 do KIT.quad(p(s, side * w, 8.4), p(e, side * w, 8.4), p(e, side * w, 0), p(s, side * w, 0), dim, T.RUIN, .5, 1, { -side * s.rx, .7, -side * s.rz }) end
        KIT.quad(p(e, -w, .1), p(e, w, .1), p(s, w, .1), p(s, -w, .1), { 120, 110, 100 }, T.RUIN, 1, .3, UP)
        KIT.quad(p(e, -w, 8.4), p(e, w, 8.4), p(s, w, 8.4), p(s, -w, 8.4), { dim[1] * .6, dim[2] * .6, dim[3] * .6 }, T.RUIN, 1, .5, UP)
        if i == S13.secretCut + 1 then
          local function back(o, y) local g = p(s, o, y) return { g[1] - s.tx * 14, g[2], g[3] - s.tz * 14 } end
          for side = -1, 1, 2 do KIT.quad(back(side * w, 8.4), p(s, side * w, 8.4), p(s, side * w, 0), back(side * w, 0), { 70, 64, 60 }, T.RUIN, 2, 1) end
          KIT.quad(back(-w, 8.4), back(w, 8.4), back(w, 0), back(-w, 0), BLACK)
          KIT.quad(back(-w, 8.4), back(w, 8.4), p(s, w, 8.4), p(s, -w, 8.4), { 50, 46, 44 })
          KIT.quad(back(-w, 0), back(w, 0), p(s, w, 0), p(s, -w, 0), { 110, 100, 90 }, T.COB, 1, 2, UP)
        end
        if i % 7 == 3 then fire(x + s.rx * (w - .5), 4.6, z + s.rz * (w - .5), .45) end
      end
    end
  end

  --- Fahrbahn in den Innenraeumen: roter Laeufer im Saal, Bretter auf der Tafel, Pflaster in Kueche und Turm
  function B.paintRoads(paint, segs, nextOf)
    local Z = S13.Z
    local function surf(s)
      local z = s.wz - KIT.OZ - IZ
      if s.zone == Z.HALL and s.wy > IY + .2 then return T.WOOD, { 255, 236, 214 }, 2 end
      if s.zone == Z.HALL then return T.CARPET, z < -8 and { 130, 130, 130 } or nil, 2 end
      if s.zone == Z.TOWER then return T.WOOD, nil, 2 end
      return T.COB, { 226, 206, 186 }, 2
    end
    local a, e = S13.cutIn + 1, S13.cutOut + 1
    paint(segs, a, e, nextOf, { surf = surf, kerb = false, maxD = 420 })
    local n = 0
    for i = a, e - 1 do                                            -- goldene Borten, im Turm Gelaender und Unterseite
      local s, g = segs[i], nextOf(i)
      local function p(o, off, y) return { o.wx - KIT.OX + o.rx * off, o.wy + y, o.wz - KIT.OZ + o.rz * off } end
      for side = -1, full() and 1 or -2, 2 do
        KIT.quad(p(g, side * (g.hw - .7), .36), p(g, side * g.hw, .36), p(s, side * s.hw, .36), p(s, side * (s.hw - .7), .36), s.zone == Z.KITCHEN and { 250, 240, 220 } or GOLD, nil, 1, 1, UP)
      end
      if s.zone == Z.TOWER and s.wy > IY + .6 then
        local w = s.hw + .6
        for side = -1, 1, 2 do
          local inner = side * s.rx * (S13.towerX - (s.wx - KIT.OX)) + side * s.rz * (S13.towerZ - (s.wz - KIT.OZ)) > 0
          if inner or full() then KIT.quad(p(s, side * w, inner and 1.5 or .4), p(g, side * w, inner and 1.5 or .4), p(g, side * w, -.9), p(s, side * w, -.9), inner and { 190, 130, 80 } or DARK, T.WOOD, .5, .4, { side * s.rx, .4, side * s.rz }) end
          if inner and i % 3 == 0 then local x = p(s, side * w, 0) KIT.box(x[1] - .3, x[2] - 1, x[3] - .3, x[1] + .3, x[2] + 2.4, x[3] + .3, GOLD) end
        end
        KIT.quad(p(g, -w, -.9), p(g, w, -.9), p(s, w, -.9), p(s, -w, -.9), { 120, 82, 54 }, T.WOOD, 1, .5, UP)
      end
      n = n + 1
    end
    -- Ausgang oben: Gang durch die Turmmauer, hinten dunkel. l = Weg hinter der Schwelle
    local s = segs[S13.cutOut]
    local x, y, z = s.stop.wx - KIT.OX, s.wy, s.stop.wz - KIT.OZ
    local function v(o, l, h) return { x + s.rx * o + s.tx * l, y + h, z + s.rz * o + s.tz * l } end
    local toward = s.rx * (S13.towerX - x) + s.rz * (S13.towerZ - z) > 0 and 1 or -1     -- Seite der Turmmitte
    for side = -1, 1, 2 do
      local l0 = side == toward and 1 or -13
      KIT.quad(v(side * 6.4, l0, 10), v(side * 6.4, 3.2, 10), v(side * 6.4, 3.2, -1), v(side * 6.4, l0, -1), { 96, 84, 74 }, T.WALL, 2, 1)
    end
    -- Mauer neben und ueber dem Durchgang, davor ein Rahmen aus hellem Stein
    KIT.quad(v(toward * 6.4, 1, 14), v(toward * 14, 1, 14), v(toward * 14, 1, -1.2), v(toward * 6.4, 1, -1.2), STONE, T.WALL, 1, 1.4)
    KIT.quad(v(-6.4, 3.2, 10), v(6.4, 3.2, 10), v(6.4, -13, 10), v(-6.4, 1, 10), { 128, 90, 60 }, T.WOOD, 2, 2)
    local FRAME, back = { 232, 218, 188 }, { -s.tx, .7, -s.tz }
    for side = -1, 1, 2 do KIT.quad(v(side * 6.2, -.1, 9.6), v(side * 7.4, -.1, 9.6), v(side * 7.4, -.1, -1), v(side * 6.2, -.1, -1), FRAME, T.RUIN, .3, 2, back) end
    KIT.quad(v(-7.4, -.1, 10.8), v(7.4, -.1, 10.8), v(7.4, -.1, 9.6), v(-7.4, -.1, 9.6), FRAME, T.RUIN, 2, .3, back)
    KIT.quad(v(-6.4, 3.2, .2), v(6.4, 3.2, .2), v(6.4, 0, .2), v(-6.4, 0, .2), { 110, 100, 90 }, T.WOOD, 2, 2, UP)
    KIT.quad(v(-6.4, 3.3, 10), v(6.4, 3.3, 10), v(6.4, 3.3, -1), v(-6.4, 3.3, -1), BLACK)      -- von weitem dunkel, siehe S13.viewDoor
    local rs = S13.secret.segs
    paint(rs, S13.secret.from + 3, S13.secret.to - 1, function(i) return rs[i].stop or rs[i + 1] end, { use = function(_, s) return not s.open end, surf = function() return T.COB, { 206, 194, 176 } end, kerb = false, maxD = 300 })
  end

  --- Wegweiser in der Kueche: Wer aus dem Geheimgang oder dem Saal kommt, muss nach rechts zum Schatz.
  local function signs()
    local west, north = { rx = 0, rz = 1, tx = -1, tz = 0, wy = IY }, { rx = 1, rz = 0, tx = 0, tz = 1, wy = IY }
    local function sign(s, x, z, y, k)
      G.SHAPES.curveSign(x + KIT.OX, z + IZ + KIT.OZ, s, IY + y, IY + y + 3.8, 3.2, 1, k % 2 == 0 and G.C.amber or G.C.orange, 300, false)
    end
    for k = 0, 2 do sign(west, KX0 + 8.4, 145 + k * 10, 4.9, k) end      -- ueber dem Herd, geradeaus vor dem Gang
    for k = 0, 1 do sign(north, 2 + k * 10, KZ1 - 3.3, 5.4, k) end       -- vor den Regalen, danach geht es noch einmal rechts herum
  end

  function B.build(H)
    KIT.maxD = 420
    corridor() hall() feast() kitchen() tower(H) secret() signs()
    KIT.maxD = 0
  end
  return B
end
