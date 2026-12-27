-- Lola-Kart 3D · Pfotenparty: Regeln fuers naechste Rennen
--
-- Lenken, Driften und Springen bleiben immer gleich, nur das Drumherum aendert sich. Eine Regel kann haben:
--   start()            einmal beim Rennstart
--   update(dt)         je Bild im Rennen, nach der Physik; Entscheidungen trifft nur der Gastgeber
--   item(r)            Item, das eine Kiste statt des ausgelosten gibt
--   world(py)          Zeichnen auf der Strecke, je Spielerbild; py = Hoehe der Kamerafigur
--   hud(slot, x, y, w, h) Anzeige im Fenster des Fahrers
--   notice(slot)          Ansage unter seinem Kart: { txt, col, lit = Tafel leuchtet }
return function(G)
  local PARTY, MP = G.PARTY, G.MP
  local FAR = 90 * 90                -- weiter weg wird nichts gezeichnet (Weltpunkte im Quadrat)

  --- Bild auf der Strecke, wenn es nah genug ist und auf derselben Ebene liegt.
  --- near2 (optional): naeher als diese Entfernung zum Quadrat bleibt das Bild weg, damit es die Sicht nicht verdeckt.
  function PARTY.sprite3D(spr, z, x, route, lift, size, py, tilt, near2)
    if not spr then return end
    local wx, wy, wz = G.evalTrack3D(z, x, route)
    local dx, dz = wx - G.cam3dX, wz - G.cam3dZ
    local d2 = dx * dx + dz * dz
    if d2 < FAR and d2 > (near2 or 0) and math.abs(wy - py) < 14 then r3d.sprite(spr, wx, wy + lift, wz, size, tilt or 0, false) end
  end

  -- ===== Heisse Kartoffel =====

  local potato = { holder = nil, left = 0, cd = 0, pause = 0 }
  PARTY.potato = potato
  local FUSE_MIN, FUSE_MAX, PASS_CD = 11, 19, 1.1

  local function givePotato(slot, fuse)
    potato.holder, potato.cd = slot, PASS_CD
    if fuse then potato.left = fuse end
    local r = G.racers[slot]
    if r and r.isPlayer then sfx.play("homing_warn"); G.showBubble("HEISS! REMPEL SIE WEITER!", 1.5, G.C.orange) end
  end

  --- Mitspieler: Stand des Gastgebers uebernehmen (0 = gerade keine Kartoffel unterwegs).
  function PARTY.setPotato(slot, left)
    potato.left = left
    if slot == 0 then potato.holder = nil elseif slot ~= potato.holder then givePotato(slot) end
  end

  --- Neue Kartoffel fuer den, der gerade fuehrt (nicht fuer jemanden im Ziel oder am Tor).
  local function newPotato()
    for _, r in ipairs(G.lastSorted or G.racers) do
      local slot = r.kartSlot
      if not r.finished and not PARTY.GATE.isBusy(slot) then givePotato(slot, FUSE_MIN + math.random() * (FUSE_MAX - FUSE_MIN)) return end
    end
  end

  local function updatePotato(dt)
    if G.raceTime < 5 then return end
    if not potato.holder then
      potato.pause = potato.pause - dt
      if potato.pause <= 0 then newPotato() end
      return
    end
    local h = G.racers[potato.holder]
    if h.finished then potato.holder, potato.pause = nil, 2 return end
    if PARTY.GATE.isBusy(potato.holder) then return end       -- am Tor darf auch die Kartoffel warten
    potato.cd, potato.left = math.max(0, potato.cd - dt), potato.left - dt
    if potato.left <= 0 then
      PARTY.hit(potato.holder)
      potato.holder, potato.pause = nil, 4
      return
    end
    if potato.cd > 0 then return end
    for slot, r in ipairs(G.racers) do
      if slot ~= potato.holder and not r.finished and not PARTY.GATE.isBusy(slot) and G.PHYS.zDist(r.z, h.z) < 125
         and math.abs(r.x - h.x) < 0.42 and G.ROUTES.sameRoad(r, h) then givePotato(slot) return end
    end
  end

  -- ===== Leckerli-Spur =====

  local treats = {}                  -- { z, x, route, life }
  local dropCd = 0
  local DROP_EVERY, TREAT_LIFE, TREAT_BOOST = 0.55, 9, 0.75

  function PARTY.dropTreat(z, x, route)
    treats[#treats + 1] = { z = z, x = x, route = route, life = TREAT_LIFE }
    if #treats > 24 then table.remove(treats, 1) end
  end

  local function updateTreats(dt)
    dropCd = dropCd - dt
    if PARTY.isHost() and dropCd <= 0 and G.raceTime > 4 then
      dropCd = DROP_EVERY
      local lead = G.lastSorted and G.lastSorted[1]
      if lead and not lead.finished and lead.speed > 300 and not G.PHYS.isAloft(lead) then
        local z = (lead.z - 160) % G.TRACK_LEN
        PARTY.dropTreat(z, lead.x, lead.route)
        if PARTY.send then PARTY.send("T", string.format("%.1f|%.2f|%d", z, lead.x, lead.route and lead.route.id or 0)) end
      end
    end
    for i = #treats, 1, -1 do
      local t = treats[i]
      t.life = t.life - dt
      for _, r in ipairs(G.racers) do
        if r.rank ~= 1 and not r.finished and t.life < TREAT_LIFE - 0.4 and G.PHYS.zDist(r.z, t.z) < 80 and math.abs(r.x - t.x) < 0.34 then
          t.life = 0
          if G.PHYS.ownsRacer(r) then
            r.boostTimer = math.max(r.boostTimer, TREAT_BOOST)
            if r.isPlayer then sfx.play("milk") end
          end
          break
        end
      end
      if t.life <= 0 then table.remove(treats, i) end
    end
  end

  -- ===== Liste =====

  local EVERYTHING = {}
  for id in pairs(G.KIT.ITEMS) do EVERYTHING[#EVERYTHING + 1] = id end
  table.sort(EVERYTHING)

  PARTY.RULES = {
    { id = "kartoffel", name = "Heiße Kartoffel", txt = "Eine Kartoffel geht um. Rempel sie weiter, bevor sie platzt!",
      start = function() potato.holder, potato.pause, potato.cd = nil, 0, 0 end,
      update = function(dt) if PARTY.isHost() then updatePotato(dt) else potato.left = math.max(0, potato.left - dt) end end,
      world = function(py)
        local h = potato.holder and G.racers[potato.holder]
        if not h then return end
        local now = game.time()
        local rush = potato.left < 4 and 14 or 6                    -- kurz vor dem Platzen zappelt sie
        PARTY.sprite3D(G.sprPotato, h.z, h.x, h.route, 3.4 + math.abs(math.sin(now * rush)) * 0.5, 2.3 + (potato.left < 4 and math.sin(now * 20) * 0.25 or 0), py, math.sin(now * rush) * 10)
      end,
      notice = function(slot)
        if potato.holder ~= slot then return end
        local n = math.max(0, math.ceil(potato.left))
        return { txt = "Heiße Kartoffel! " .. n, col = n <= 4 and G.KIT.RED or G.KIT.YELLOW, lit = n > 4 or math.floor(game.time() * 6) % 2 == 0 }
      end },
    { id = "baelle", name = "Nur Wasserbälle", txt = "In jeder Kiste steckt ein Wasserball. Sonst nichts.",
      item = function() return "beach_ball" end },
    { id = "wundertuete", name = "Wundertüte", txt = "Jede Kiste kann alles geben, egal auf welchem Platz.",
      item = function() return EVERYTHING[math.random(#EVERYTHING)] end },
    { id = "leckerli", name = "Leckerli-Spur", txt = "Wer führt, verliert Leckerlis. Die anderen futtern sich schnell.",
      start = function() treats, dropCd = {}, 0 end,
      update = updateTreats,
      world = function(py)
        local bob = math.sin(game.time() * 5) * 0.25
        for _, t in ipairs(treats) do PARTY.sprite3D(G.sprGoldTreat, t.z, t.x, t.route, 0.5 + bob, 1.9, py) end
      end },
  }

  function PARTY.ruleName(i) return PARTY.RULES[i] and PARTY.RULES[i].name or "Ohne Sonderregel" end
  function PARTY.ruleText(i) return PARTY.RULES[i] and PARTY.RULES[i].txt or "Ganz normal fahren, zur Abwechslung." end
  function PARTY.rule() return PARTY.S and PARTY.RULES[PARTY.S.rule] end

  --- Laesst ein Kart kreiseln. Wer das Kart steuert, entscheidet selbst (Schild, Stern).
  function PARTY.hit(slot)
    local r = G.racers[slot]
    if G.PHYS.ownsRacer(r) then G.PHYS.applyNetHit(r, nil) else MP.sendHit(slot, 0) end
    G.PHYS.playAt("boo", r)
  end

  local giveBase = G.PHYS.giveRandomItem
  function G.PHYS.giveRandomItem(r)
    giveBase(r)
    local rule = PARTY.on and PARTY.rule()
    if rule and rule.item then r.item = rule.item(r) end
  end
end
