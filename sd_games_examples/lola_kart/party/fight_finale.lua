-- Lola-Kart 3D · Katzbalgerei: Jubel am Ende
--
-- Der letzte Treffer bekommt sein "K.o.!", dann huepfen die Sieger in die Mitte und jubeln, die anderen klatschen unten im
-- Publikum (nur die Ente schimpft), am Ende wird es dunkel. Reine Anzeige: Der Kampf ist schon entschieden, jedes Geraet
-- spielt das Ende fuer sich ab, sobald st.done gesetzt ist. Uebers WLAN muss dafuer nichts laufen.
return function(G)
  local PARTY = G.PARTY
  local KIT = G.KIT
  local FIN = { LEN = 4.2 }                              -- so lange wartet session.lua vor der Tabelle (def.outro)
  PARTY.FINALE = FIN

  local KO, HOP = 0.6, 0.55                              -- Sekunden: letzter Treffer, Sprung in die Mitte
  local FADE_AT, FADE = 3.5, 0.5
  local MID, GAP = 80, 24                                -- Platz der Sieger auf dem Boden, Abstand im Team
  local CHEERS, CLAPS = { "Jaaa!", "Miau!", "Hurra!" }, { "Bravo!", "Na gut!", "Revanche!" }

  --- Einmal am Anfang: Wer hat gewonnen, wer flog zuletzt raus, wer schaut zu?
  local function begin(st, floor)
    local f = { t = 0, now = game.time(), floor = floor, wins = {}, rest = {} }
    local best, last = 1, nil
    for i, p in ipairs(st.p) do if p.doneAt > st.p[best].doneAt then best = i end end
    for i, p in ipairs(st.p) do
      if st.team[i] == st.team[best] then f.wins[#f.wins + 1] = i
      else
        f.rest[#f.rest + 1] = i
        if not last or p.doneAt > st.p[last].doneAt then last = i end
      end
    end
    f.best, f.last = best, last
    f.from = {}
    for _, i in ipairs(f.wins) do                         -- wer gerade nicht im Bild steht, kommt von oben dazu
      local p = st.p[i]
      local seen = i == best and p.out <= 0 and p.y < 110
      f.from[i] = { x = seen and p.x or MID, y = seen and p.y or -30, seen = seen }
    end
    return f
  end

  --- Zeit und Kamera fuer dieses Bild. Liefert den Stand des Endes und den Ausschnitt fuer PARTY.pen.
  function FIN.update(st, floor)
    st.fin = st.fin or begin(st, floor)
    local f, now = st.fin, game.time()
    f.t, f.now = f.t + G.clamp(now - f.now, 0, 0.1), now
    local z = G.clamp((f.t - KO) / 0.7, 0, 1)
    z = z * z * (3 - 2 * z)
    return f, 176 - 56 * z, 110 - 35 * z, -8 + 28 * z, 31 * z
  end

  local function bubble(pen, c, x, y, word)
    local w = 5 + #word * 2.5
    pen.round(x - w / 2 - 0.7, y - 0.7, w + 1.4, 7.4, 3.6, c.ink); pen.round(x - w / 2, y, w, 6, 3, c.white)
    pen.text(x, y + 1.2, word, 3.6, c.ink, 0.5)
  end

  --- Sieger: erst in die Mitte springen, dann huepfen und sich dabei drehen
  local function winner(st, f, pen, c, n, i, figure)
    local p, from = st.p[i], f.from[i]
    local id, slot = G.stageId(p.drv, p.skin), KIT.SLOT[(i - 1) % #KIT.SLOT + 1]
    local x1, y1 = MID + (n - (#f.wins + 1) / 2) * GAP, f.floor[1][2]
    local u = G.clamp((f.t - KO) / HOP, 0, 1)
    if u == 0 and not from.seen then return end
    local x, y, left, pose = from.x + (x1 - from.x) * u, from.y + (y1 - from.y) * u - 4 * 16 * u * (1 - u), p.dir < 0, u > 0 and "jump" or "idle1"
    if u >= 1 then
      local beat = (f.t - KO - HOP) * 1.9 + n * 0.31
      local hop = math.abs(math.sin(beat * math.pi))
      y = y1 - hop * 11
      left, pose = math.floor(beat) % 2 == 1, hop > 0.35 and "jump" or "idle" .. math.floor(beat * 2) % 2 + 1
      pen.round(x - 8, y1 - 1.2, 16, 3.6, 1.8, c.ink, 200); pen.round(x - 7, y1 - 0.9, 14, 2.6, 1.3, slot.fill, 240)
    end
    if not figure(pen, id, pose, x, y, left) then pen.head(p.drv, x, y - 14, 18) end
    if u >= 1 and (f.t + n * 0.4) % 1.3 < 0.8 then bubble(pen, c, x + (n == #f.wins and n > 1 and 19 or -19), y - 25, CHEERS[(n + math.floor((f.t + n * 0.4) / 1.3)) % #CHEERS + 1]) end
  end

  --- Der Letzte, der rausflog, trudelt noch aus dem Bild
  local function loser(st, f, pen, figure)
    local p = f.last and st.p[f.last]
    if not p or p.y > 120 or f.t > 1.2 then return end
    figure(pen, G.stageId(p.drv, p.skin), "hurt", p.x + (p.vx >= 0 and 1 or -1) * 55 * f.t, p.y - 70 * f.t + 190 * f.t * f.t, p.dir < 0)
  end

  --- Die anderen klatschen vorn am Bildrand
  local function crowd(f, st, pen, c)
    local up = G.clamp((f.t - KO - 0.3) / 0.4, 0, 1)
    if up <= 0 then return end
    local n = #f.rest
    for k, i in ipairs(f.rest) do
      local p = st.p[i]
      local side = k % 2 == 1 and -1 or 1                 -- abwechselnd links und rechts, die Mitte bleibt frei
      local x = MID + side * (30 + (k - 1) // 2 * math.min(13, 52 / n))
      local duck = G.DRIVERS[p.drv].id == "duck"
      local hop = math.abs(math.sin(f.t * (duck and 14 or 7) + k)) * (duck and 1.2 or 3)
      local y = pen.bottom + 8 - up * 15 - hop
      pen.head(p.drv, x, y, 12)
      if up >= 1 and k <= 2 then bubble(pen, c, x + side * 4, y - 15, duck and "Gnaaak! #*!" or CLAPS[(k + i) % #CLAPS + 1]) end
    end
  end

  local function confetti(f, pen)
    local t = f.t - KO
    if t < 0 then return end
    local w, h = pen.right - pen.left, pen.bottom - pen.top
    for n = 1, 44 do
      local u = t * (0.34 + n % 5 * 0.03) - (n * 0.137) % 0.9      -- faellt von oben herein
      if u > 0 then pen.dot(pen.left + w * ((n * 0.618) % 1) + math.sin(n * 2.4 + t * 2) * 2, pen.top + h * (u % 1), 0.7 + n % 3 * 0.25, KIT.SLOT[n % #KIT.SLOT + 1].fill) end
    end
  end

  --- Nach der Rauferei segelt herab, was alle verloren haben: Federn, Fellbueschel und Kruemel (nur mit Partikeln der Grafikeinheit)
  local function scraps(st, f, pen)
    if not (G.PARTS and G.PARTS.coat) then return end
    local sin, cos, floor = math.sin, math.cos, f.floor[1][2]
    for i, p in ipairs(st.p) do
      local kind, cols, level = G.PARTS.coat(p.drv)
      if not kind then return end
      for n = 1, math.min(14, 72 // #st.p) * level // 2 do
        -- jedes Stueck hat seinen festen Weg: hochgewirbelt, dann langsam schaukelnd zu Boden
        local a, b = (n * 0.618 + i * 0.37) % 1, (n * 0.414 + i * 0.73) % 1
        local c = 0.35 + 0.65 * ((n * 0.275 + i * 0.19) % 1)
        local heavy = kind == "crumb"
        local fall = (heavy and 34 or 13) * (0.75 + 0.5 * b)
        local t, up = f.t + 0.25, 1 - math.exp(-(f.t + 0.25) * 4)
        local y = MID * 0.62 - 34 * up * c + fall * t
        local rest = y >= floor + 1 + b * 3
        if rest then y, t = floor + 1 + b * 3, (floor + 1 + b * 3 - MID * 0.62 + 34 * up * c) / fall end
        local x = MID + (a - 0.5) * 150 * up * (0.5 + 0.5 * b) + (heavy and 0 or sin(t * 2.6 + n * 2.1) * 4.5)
        local col, turn = cols[(n - 1) % #cols + 1], sin(t * 2.6 + n * 2.1) * 0.9 + b * 6.28
        if kind == "feather" then
          local dx, dy = cos(turn), sin(turn)
          for k = -3, 3 do                                   -- schmal am Kiel, breit in der Mitte, leicht gebogen
            local bow = (k * k - 9) * 0.05
            pen.dot(x + dx * k * 0.62 - dy * bow, y + dy * k * 0.62 + dx * bow, 1.25 - math.abs(k - 0.6) * 0.27, col)
          end
        elseif kind == "fur" then
          for k = 0, 4 do pen.dot(x + cos(turn + k * 1.257) * 0.8, y + sin(turn + k * 1.257) * 0.65, 0.85, col, 205) end
        else pen.dot(x, y, 0.55 + 0.3 * b, col) end
      end
    end
  end

  local function headline(st, f)
    if not st.tags then return st.live and f.best ~= 1 and "Knapp verloren!" or "Gewonnen!" end
    if #f.wins > 1 then return PARTY.TEAMS[st.team[f.best]] .. " gewinnt!" end
    return PARTY.nameOf(f.best) .. " gewinnt!"
  end

  --- figure = Zeichner aus fight_art.lua; pen = Welt, hud = ganzes Bild
  function FIN.draw(st, f, pen, hud, c, figure)
    scraps(st, f, pen)
    confetti(f, pen)                                      -- hinter den Figuren, damit die Gesichter frei bleiben
    loser(st, f, pen, figure)
    for n, i in ipairs(f.wins) do winner(st, f, pen, c, n, i, figure) end
    crowd(f, st, pen, c)
    if f.t < KO then hud.title(80, 30, "K.o.!", 16 + 6 * math.max(0, 1 - f.t * 6), c.yellow, c.red, 0.5)
    else hud.title(80, 7, headline(st, f), 9, c.yellow, c.ink, 0.5) end
    local dark = G.clamp((f.t - FADE_AT) / FADE, 0, 1)
    if dark > 0 then hud.round(hud.left, hud.top, hud.right - hud.left, hud.bottom - hud.top, 0, c.ink, math.floor(dark * 255)) end
  end
end
