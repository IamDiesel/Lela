-- Lola-Kart 3D · Bilder zum Zustand der Karts (core/wear.lua): Werkzeugkisten, Klappern, Qualm und die Reparatur am Rand
--
-- Steht ein Kart mit Panne, springt der Fahrer heraus, haemmert im Takt der Tastendruecke und tritt zum Schluss dagegen.
-- 3D-Karts zeigen das mit ihrem Modell (render/kart3d_repair.lua), gemalte mit drei Bildern je Fahrer (sprites/fix, gebaut
-- von tools/build_repair_sprites.py). Beides wird erst geladen, wenn ein Kart zu klappern beginnt.
--   REPAIR.act(r)                     Haltung des Fahrers neben dem Kart, nil = er sitzt drin
--   REPAIR.segment2D, REPAIR.over2D   dasselbe auf den Strecken ohne 3D (render/renderer2d.lua)
--   REPAIR.bar, REPAIR.hud            Zustandsbalken und Pedal, auch im geteilten Bild
return function(G)
  local W, KIT, MP = G.WEAR, G.KIT, G.MP
  local R = {}
  G.REPAIR = R
  local sin, cos, pi, abs, min, max, floor, exp = math.sin, math.cos, math.pi, math.abs, math.min, math.max, math.floor, math.exp

  local BACK = 0.2                                        -- so lange dauert der Sprung zurueck ins Kart
  local FAR2 = 110 * 110
  local PICTURE = { units = 124, foot = 6, tall = 2.15 }  -- Ausschnitt der Bilder in Einheiten, Boden darin, Groesse der Figur in Metern
  local PIC_H = PICTURE.tall * PICTURE.units / 100        -- Hoehe des ganzen Bilds in Metern
  local KART_M, KART_PX, PIC_PX = 2.95, 96, 160           -- gemaltes Kart: Meter und Bildpunkte

  -- ===== Laden =====

  local spr = {}
  local function sprite(name)
    if spr[name] == nil then spr[name] = gfx.load_sprite("sprites/" .. name .. ".png") or false end
    return spr[name] or nil
  end
  local function picture(r, pose)                         -- das Tab5 nimmt die kleinen Bilder
    return sprite((G.FOLK.capable and "fix/" or "fix_s/") .. G.DRIVERS[r.drv].id .. "_" .. pose)
  end

  local POSES = { "up", "hit", "kick" }
  --- Ein Kart klappert: Bilder oder Modellteile holen, je Bild der Anzeige nur eines, damit nichts stockt
  local function fetch(r)
    if (r.fixReady or 0) >= 3 then return end
    r.fixReady = (r.fixReady or 0) + 1
    if G.use3d and G.K3D.fits(r) then G.K3D.prepareFigure(r) else picture(r, POSES[r.fixReady]) end
  end

  function R.free()
    for name, s in pairs(spr) do if s then gfx.free_sprite(s) end; spr[name] = nil end
  end

  local menuBase = MP.returnToMainMenu
  function MP.returnToMainMenu(...) R.free() return menuBase(...) end

  -- ===== Haltung =====

  local acts = {}
  --- side = Strassenseite, seat = 1 sitzt noch, 0 steht daneben, swing = Hammer oben 0 bis unten 1, kick = Tritt 0 bis 1,
  --- jolt = Ruck am Kart, mad = schimpft
  function R.act(r)
    if not W.isOut(r) then return nil end
    local phase, t, st = W.scene(r.kartSlot)
    local a = acts[r.kartSlot] or {}
    acts[r.kartSlot] = a
    a.side, a.x = (st.man or 1) < 0 and -1 or 1, st.man or 1
    a.mad = G.DRIVERS[r.drv].id == "duck"
    a.seat, a.kick, a.swing, a.jolt = 0, 0, 0, 0
    local since = st.hitAt and game.time() - st.hitAt or 9
    if phase == W.FIX then
      a.seat = max(0, 1 - t / W.OUT_TIME)
      a.swing = since < 0.06 and since / 0.06 or max(0, 1 - max(0, since - 0.10) / 0.16)
      a.jolt = since < 0.3 and exp(-since * 14) * 0.35 or 0
    else
      a.kick = t < W.KICK_HIT and (t / W.KICK_HIT) ^ 2 or max(0, 1 - (t - W.KICK_HIT) / 0.16)
      a.jolt = t >= W.KICK_HIT and exp(-(t - W.KICK_HIT) * 8) * cos((t - W.KICK_HIT) * 26) or 0
      a.seat = max(0, min(1, (t - (0.65 - BACK)) / BACK))
    end
    return a
  end

  local function poseOf(a) return a.kick > 0.25 and "kick" or a.swing > 0.45 and "hit" or "up" end
  --- Figur fuer das gemalte Kart: Bild, Schraeglage, Hoehe ueber dem Boden (Meter)
  local function painted(r, a, now)
    local tilt = a.mad and a.kick == 0 and sin(now * 24) * 5 or 0
    local hop = sin(a.seat * pi) * 1.2 + a.seat * 0.5 + (a.mad and a.swing == 0 and abs(sin(now * 11)) * 0.16 or 0)
    return picture(r, poseOf(a)), tilt * a.side, hop
  end

  --- Kamera bei einer Panne: Abstand, Hoehe, Blickpunkt voraus, Versatz nach rechts. Das Bild rueckt nach links, rechts liegt das Pedal.
  function R.camera(r)
    local _, _, st = W.scene(r.kartSlot)
    return 5.4, 2.9, 7.0, (st.man or 1) < 0 and 1.0 or 2.3
  end

  -- ===== In der 3D-Welt =====

  local function put(s, z, x, route, lift, size, py, tilt, flip, near2)
    if not s then return end
    local wx, wy, wz = G.evalTrack3D(z % G.TRACK_LEN, x, route)
    local d2 = (wx - G.cam3dX) ^ 2 + (wz - G.cam3dZ) ^ 2
    if d2 < FAR2 and d2 > (near2 or 0) and abs(wy - py) < 14 then r3d.sprite(s, wx, wy + (G.roadTop or 0.42) + lift, wz, size, tilt or 0, flip or false) end
  end

  local function smoke(r, slot, stage, py, now)
    local n, s = stage == 1 and 1 or 4, sprite("prop_party_smoke")
    local rise = stage == 1 and 1.0 or stage == 2 and 2.2 or 1.5            -- bei der Reparatur bleibt die Sprechblase frei
    for k = 0, n - 1 do
      local f = (now * (stage == 1 and 0.6 or 0.95) + k / n + slot * 0.3) % 1
      put(s, r.z - 20 - f * 60, r.x + sin(k * 2.2 + now * 2) * 0.09, r.route, 0.8 + f * rise, (stage == 1 and 0.4 or 0.6) + f * rise * 0.45, py, 0, false, 30)
    end
  end

  local function world(py)
    if not W.on or not G.use3d then return end
    local now = game.time()
    for i, b in ipairs(W.boxes) do
      if b.back <= now then put(sprite("prop_toolbox"), b.z, b.x, nil, 0.25 + abs(sin(now * 3 + i)) * 0.35, 1.5, py, sin(now * 2.2 + i) * 7) end
    end
    for slot, r in ipairs(G.racers) do
      local stage = W.stage(slot)
      if stage > 0 and not r.finished then
        fetch(r)
        smoke(r, slot, stage, py, now)
        local a = R.act(r)
        if a and not (r.mesh3d and G.K3D.shown(r)) then
          local s, tilt, hop = painted(r, a, now)
          local x = a.x + (r.x - a.x) * max(a.seat, a.kick * 0.35)
          put(s, r.z + 8, x, r.route, hop - PIC_H * PICTURE.foot / PICTURE.units, PIC_H, py, tilt, a.side > 0)
        end
      end
    end
  end

  local wavesBase = G.FX.drawHornWaves3D
  function G.FX.drawHornWaves3D(py)
    wavesBase(py)
    world(py)
  end

  -- ===== Auf den Strecken ohne 3D =====

  --- Werkzeugkisten auf Segment sIdx, p = seine Lage auf dem Schirm
  function R.segment2D(sIdx, p)
    if not W.on then return end
    for i, b in ipairs(W.boxes) do
      if b.seg == sIdx and b.back <= game.time() then
        local s, k = sprite("prop_toolbox"), p.scale * 1.1
        if s and k > 0.06 then gfx.sprite_3d(s, p.sx + b.x * p.rw, p.sy - abs(sin(game.time() * 3 + i)) * 10 * k, min(1.6, k), 0, G.H, false, 1) end
      end
    end
  end

  --- Qualm und Fahrer neben dem gemalten Kart bei (sx, sy) im Massstab sc
  function R.over2D(r, sx, sy, sc, clipY, now)
    local stage = W.stage(r.kartSlot)
    if stage == 0 or r.finished or sc < 0.1 then return end
    fetch(r)
    local puff = sprite("prop_party_smoke")
    for k = 0, stage == 1 and 0 or 2 do
      local f = (now * 0.9 + k / 3) % 1
      if puff then gfx.sprite_3d(puff, sx + sin(k * 2.2 + now * 2) * 14 * sc, sy - (26 + f * 60) * sc, sc * (0.3 + f * 0.5), 0, clipY, false, 1) end
    end
    local a = R.act(r)
    if not a then return end
    local s, tilt, hop = painted(r, a, now)
    local px, small = KART_PX / KART_M * sc, G.FOLK.capable and 1 or 2      -- Bildpunkte je Meter
    if s then gfx.sprite_3d(s, sx + a.side * 2.1 * px * (1 - max(a.seat, a.kick * 0.35)), sy + (PIC_H * PICTURE.foot / PICTURE.units - hop) * px, px * PIC_H / PIC_PX * small, tilt, clipY, a.side > 0, 1) end
  end

  -- ===== Anzeigen =====

  local WRENCH = 96                                       -- Bildpunkte des Symbols

  --- Zustandsbalken mit Schraubenschluessel
  function R.bar(slot, x, y, w, h)
    local health = W.health(slot)
    if not health or G.racers[slot].finished then return end
    local stage, now = W.stage(slot), game.time()
    local lit = stage >= 2 and floor(now * 6) % 2 == 0
    local icon = sprite("prop_party_wrench")
    local shake = stage > 0 and sin(now * 40) * 0.6 * stage or 0
    if icon then gfx.sprite_smooth(icon, x - 3 + shake, y - h * 0.65, false, h * 2.3 / WRENCH) end
    x, w = x + h * 1.8, w - h * 1.8
    KIT.panel(x, y, w, h, h / 2, lit and KIT.WHITE or KIT.INK, lit and 255 or 190)
    KIT.panel(x + 1.5, y + 1.5, max(h - 3, (w - 3) * health), h - 3, (h - 3) / 2, stage >= 2 and KIT.RED or stage == 1 and G.C.amber or KIT.GREEN)
  end

  --- Womit repariert dieser Fahrer? Kurze Aufforderung; nil = er sitzt an einem anderen Geraet
  local function howTo(slot)
    local key = G.PADS.keyFor("gas", G.PADS.driverOf(slot) or 1) or "Gas"
    local press = key .. " " .. key .. " " .. key .. " drücken!"
    local p = G.fingerSeat()
    if p and p.game.MP.slot == slot then return "Schnell aufs Pedal tippen!" end
    if slot ~= MP.localSlot() then return G.seatGame and G.seatGame(slot) and press or nil end
    if G.IN.tilting then return "Pedal tippen oder schütteln!" end
    return G.IN.hint(press, "Leertaste hämmern!", "Schnell aufs Pedal tippen!")
  end

  function R.notice(slot)
    local phase = W.scene(slot)
    if not phase or G.state ~= "race" then return nil end
    local how = howTo(slot)
    if phase == W.KICK then return { txt = "Und ein Tritt!", col = KIT.GREEN, lit = true } end
    return { txt = how and "Panne! " .. how or "Panne!", col = KIT.RED, lit = floor(game.time() * 6) % 2 == 0 }
  end

  --- Grosses Pedal im Fenster x, y, w, h: jeder Druck ein Hammerschlag, der Balken zeigt, wie viele noch fehlen.
  function R.hud(slot, x, y, w, h)
    local phase, _, st = W.scene(slot)
    if not phase or phase == W.KICK or not howTo(slot) then return end
    local P = W.PEDAL
    local k = min(w / G.W, h / G.H) * (w < 400 and 1.15 or 1)
    local pw, ph = P.w * k, P.h * k
    local px, py = x + (P.x + P.w / 2) / G.W * w - pw / 2, y + (P.y + P.h) / G.H * h - ph
    local down = st.hitAt and max(0, 1 - (game.time() - st.hitAt) * 8) or 0
    KIT.panel(px - 3 * k, py - 3 * k, pw + 6 * k, ph + 6 * k, 14 * k, KIT.WHITE, 235)
    KIT.panel(px, py, pw, ph, 12 * k, KIT.INK)
    local s = 1 - down * 0.12
    local iw, ih = pw * 0.56 * s, ph * 0.62 * s
    local ix, iy = px + (pw - iw) / 2, py + 6 * k + (ph * 0.62 - ih) / 2
    KIT.panel(ix, iy, iw, ih, 8 * k, down > 0 and KIT.YELLOW or KIT.RED)
    for i = 1, 3 do KIT.panel(ix + iw * 0.16, iy + ih * (i * 0.25) - 2 * k, iw * 0.68, 4 * k, 2 * k, KIT.INK, 170) end
    KIT.panel(px + 7 * k, py + ph - 18 * k, pw - 14 * k, 11 * k, 5 * k, KIT.WHITE, 70)
    if st.taps > 0 then KIT.panel(px + 7 * k, py + ph - 18 * k, max(11 * k, (pw - 14 * k) * min(1, st.taps / W.HITS)), 11 * k, 5 * k, KIT.GREEN) end
  end
end
