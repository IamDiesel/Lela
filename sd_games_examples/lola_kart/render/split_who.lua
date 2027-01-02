-- Lola-Kart 3D · Wem gehoert welches Bild?
--
-- Vor dem Start liegt auf jedem Teilbild ein grosses Schild in der Spielerfarbe: Kopf, Name und womit gefahren wird.
-- Wer an diesem Geraet eine Taste drueckt, laesst sein Schild huepfen. Zum Startsignal schrumpft es weg.
--   WHO.draw(views, fenster, breite)   nach HUD.frame, Aufbau der Listen wie dort
--   WHO.seatName(platz)                eigener Name des Controllers, sonst "Controller 2"; nil = spielt an einem anderen Geraet
--   WHO.spot(n, i, x, y, w, h, side)   kleiner Fernseher, auf dem Fenster i von n leuchtet
return function(G)
  local KIT, MP, HUD = G.KIT, G.MP, G.SPLITHUD
  local WHO = {}
  G.SPLITWHO = WHO
  local GONE_T, HOP_T = 0.35, 0.45                       -- Dauer von Wegschrumpfen und Huepfer
  local hops, held = {}, {}                              -- je Platz: letzter Tastendruck, Taste gerade unten

  function WHO.seatName(slot)
    if G.PADS.on and G.PADS.driverOf(slot) and G.PADS.driverOf(slot) == G.PADS.touchDriver() then return "Touch" end
    if slot == MP.localSlot() then return MP.hasPad and (G.PADS.ownName(1) or "Controller 1") or "Touch" end
    for _, s in ipairs(G.extraSeats()) do if s.game.MP.slot == slot then return G.PADS.ownName(s.no + 1) or "Controller " .. s.no + 1 end end
  end

  --- Drueckt der Fahrer auf Platz slot an diesem Geraet gerade eine Taste? nil = sitzt woanders
  local function pressed(slot)
    if G.PADS.driverOf(slot) and G.PADS.driverOf(slot) == G.PADS.touchDriver() and #input.touches() > 0 then return true end
    if slot == MP.localSlot() then return (input.pad and input.pad() or 0) & 255 ~= 0 or (input.confirm_pressed or input.jump_pressed)() end
    for _, s in ipairs(G.extraSeats()) do if s.game.MP.slot == slot then return s.bits & 255 ~= 0 end end
  end

  --- Spiel des Fahrers auf Platz slot, wenn er an diesem Geraet sitzt
  local function gameOf(slot)
    if slot == MP.localSlot() then return G end
    for _, s in ipairs(G.extraSeats()) do if s.game.MP.slot == slot then return s.game end end
  end

  local GRADE = { early = "Zu früh, heiß gelaufen!", rocket = "Volle Kraft!", mini = "Gas!" }

  --- Zeile auf dem Schild: Erst sucht man sein Bild, ab Rot geht es um den Start (PHYS.startGrade)
  local function signText(slot, seat, hop)
    local own = gameOf(slot)
    if own and (G.state == "countdown" or G.state == "race") and (G.cdTimer or 0) >= 0.8 then
      return GRADE[own.PHYS.startGrade()] or G.cdTimer < 1.8 and own.RACEHUD.redHint() or own.IN.manualGas and "Jetzt Gas!" or "Jetzt Item!"
    end
    return hop > 0 and "Das bist du!" or seat == "Touch" and "Tipp aufs Bild!" or "Drück eine Taste!"
  end

  local function sign(slot, x, y, w, h, scale, now)
    local r = G.racers[slot]
    if not r then return end
    local c, seat, down = KIT.SLOT[(slot - 1) % #KIT.SLOT + 1], WHO.seatName(slot), pressed(slot)
    if down and not held[slot] then hops[slot] = now; sfx.play("click") end
    held[slot] = down
    local t = (now - (hops[slot] or -9)) / HOP_T
    local hop = t >= 0 and t < 1 and math.sin(t * math.pi) or 0
    local pw, ph = math.min(w - 24, 230) * scale, 76 * scale
    local px, py = x + (w - pw) / 2, y + h * 0.7 - ph / 2 - hop * 14
    local head, name = 58 * scale, KIT.fit(MP.nameOf(slot), 15, 230)
    local size = 15 * scale
    while size > 6 and KIT.titleWidth(name, size) > pw - head - 24 * scale do size = size - 0.5 end
    KIT.panel(px - 3, py - 3, pw + 6, ph + 6, 14, hop > 0 and KIT.YELLOW or KIT.WHITE)
    KIT.panel(px, py, pw, ph, 12, c.fill)
    KIT.head(r.drv, px + 8 * scale, py + (ph - head) / 2, head)
    local tx = px + head + 15 * scale
    KIT.title(tx, py + 13 * scale, name, size, KIT.WHITE, c.dark)
    KIT.text(tx, py + 36 * scale, seat or "am eigenen Gerät", 8 * scale, KIT.WHITE)
    if seat then
      local txt = signText(slot, seat, hop)
      KIT.panel(tx - 2, py + 49 * scale, KIT.textWidth(txt, 8 * scale) + 12 * scale, 15 * scale, 6 * scale, KIT.INK, 190)
      KIT.text(tx + 4 * scale, py + 53 * scale, txt, 8 * scale, KIT.YELLOW)
    end
  end

  function WHO.draw(views, cells, W)
    local since = G.state == "race" and G.raceTime or 0
    if since > GONE_T or G.state ~= "race" and G.state ~= "countdown" and G.state ~= "intro" then return end
    local now = game.time()
    for i, slot in ipairs(views) do
      local x, y, w, h = HUD.cellRect(cells, i, W)
      sign(slot, x, y, w, h, 1 - since / GONE_T * 0.8, now)
      if G.state == "countdown" then HUD.countdown(x, y, w, h) end      -- ueber dem Schild
    end
  end

  function WHO.spot(n, i, x, y, w, h, side)
    KIT.panel(x, y, w, h, 3, KIT.INK)
    for k, c in ipairs(HUD.layout(n, side)) do
      KIT.panel(x + 2 + c[1] * (w - 3), y + 2 + c[2] * (h - 3), c[3] * (w - 3) - 1, c[4] * (h - 3) - 1, 1, k == i and KIT.YELLOW or KIT.SOFT, k == i and 255 or 110)
    end
  end
end
