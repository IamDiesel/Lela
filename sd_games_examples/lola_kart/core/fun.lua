-- Spass-Modul: Miauen, Treffer mit Namen, Rache, Zuschauen und Anfeuern, Ehrentitel, Revanche.
-- Haelt nur Zusatzinfos; auf die Fahrphysik hat nichts davon Einfluss.
--
-- WLAN-Pakete (der Host reicht Pakete seiner Mitspieler an alle anderen weiter):
--   EMO|slot|art|ziel     art: call (rufen), cheer (ziel anfeuern) oder duo (Gespraech Nummer ziel, core/couple.lua)
--   HITBY|opfer|taeter|w|item  bestaetigter Treffer, gemeldet vom Geraet, das ueber das Opfer entscheidet
--   WEAR|slot|...         Zustand und Panne eines Karts, siehe core/wear.lua
--   VOTE|slot|wahl        Stimme nach dem Rennen: 1 = Revanche, 2 = Zufallsstrecke
--   VOTES|n1|n2|alle      Zwischenstand der Stimmen vom Host
return function(G)
  local FUN = {}
  G.FUN = FUN
  local MP = G.MP

  local CALL_CD, CHEER_CD = 1.2, 1.4        -- Sekunden bis zum naechsten Ruf / Anfeuern
  local ANSWER_RANGE      = 1500            -- so nah muss ein KI-Fahrer sein, um zu antworten
  local FEED_LINES, FEED_TIME = 3, 3.4
  local VOTE_WAIT         = 8.0             -- so lange wartet der Host nach seiner Stimme auf den Rest
  FUN.AGAIN, FUN.RANDOM, FUN.MENU = 1, 2, 3 -- Knoepfe im Zielbildschirm

  -- Ruf je Fahrer: Text und Klang
  local CALLS = {
    lola = { "MIAU!", "meow" },        snuggles = { "MRRRAU!", "snuggles" }, orange = { "MRAAOW!", "hiss" },
    fox  = { "RING-DING-DING!", "hop" }, duck   = { "QUAK QUAK!", "quack" }, baby   = { "DADA! BRUMM!", "milk" },
    dobby = { "BZZZT! SOCKE!", "purr" }, peng_m = { "NOOT NOOT!", "quack" }, peng_f = { "NOOT, SCHATZ!", "quack" },
    girl = { "HIIIA!", "jump" },       boy = { "TOOOR!", "jump" },
    owl  = { "SCHUHU! LAUTER!", "horn" }, unicorn = { "EINS, ZWEI, DREI!", "trick" },
    ferret = { "WUSCH! HALLO, IHR LIEBEN!", "trick" },
  }
  local SHORT = { snuggles = "Snuggles", orange = "Oranger", duck = "Ente", peng_m = "Hr. Pinguin", peng_f = "Fr. Pinguin", owl = "Krachkauz", unicorn = "Fr. Einhorn" }
  local CHEERS = { "HOPP HOPP!", "GIB GUMMI!", "PFOTEN HOCH!", "LAUF, LAUF!" }

  -- Womit getroffen wurde: { "<Name> ... <Opfer>", "Du ... <Opfer>" }
  local HIT_TXT = {
    yarn  = { "%s wickelt %s ein",   "Du wickelst %s ein" },
    lasso = { "%s fängt %s ein",     "Du fängst %s ein" },
    snow  = { "%s friert %s ein",    "Du frierst %s ein" },
    ball  = { "%s schießt %s ab",   "Du schießt %s ab" },
    trap  = { "%s legt %s rein",     "Du legst %s rein" },
    wave  = { "%s pustet %s weg",    "Du pustest %s weg" },
    storm = { "%s grillt %s",        "Du grillst %s" },
    ram   = { "%s rammt %s",         "Du rammst %s" },
  }
  -- Genauer, wenn das Item bekannt ist
  local ITEM_TXT = {
    horn        = { "%s hupt %s weg",       "Du hupst %s weg" },
    suck_vortex = { "%s saugt %s ein",      "Du saugst %s ein" },
    tidal_wave  = { "%s überspült %s",     "Du überspülst %s" },
  }
  -- Symbol, wenn nur die Trefferart bekannt ist
  local KIND_ITEM = { yarn = "yarn", lasso = "lasso", snow = "snow_burst", storm = "storm_cloud", ram = "star" }
  local WHO_TIME, WHO_KEEP = 2.4, 1.2        -- so lange steht die Anzeige; so lange verdraengt ein eigener Erfolg kein "wer hat mich gedreht"

  local function short(s, n) return (#s > n) and (string.sub(s, 1, n - 1) .. ".") or s end

  --- Kurzer Anzeigename eines Startplatzes: im WLAN der Name des Mitspielers, sonst der Fahrer.
  function FUN.nameOf(slot)
    local r = G.racers[slot]
    if not r then return "?" end
    if MP.active and (r.isPlayer or r.isRemote) and (r.name or "") ~= "" then return short(r.name, 11) end
    local d = G.DRIVERS[r.drv]
    return SHORT[d.id] or d.name
  end

  local function relay(pkt, fromSlot)
    if MP.role ~= "host" or not MP.netOpen then return end
    for s = 2, 6 do
      local p = MP.peers[s]
      if s ~= fromSlot and p then net.send(p.ip, p.port, pkt) end
    end
  end

  local function isMe(slot) return slot == MP.localSlot() end

  function FUN.reset()
    FUN.stats = {}
    for s = 1, 6 do FUN.stats[s] = { dealt = 0, taken = 0, calls = 0, bumps = 0, off = 0, last = 0, passes = 0, rank = nil } end
    FUN.feed, FUN.answers, FUN.who = {}, {}, {}
    FUN.rival = nil                 -- Startplatz, an dem noch Rache faellig ist
    FUN.callCd, FUN.fansUntil = 0, 0
    FUN.awards, FUN.votes, FUN.myVote, FUN.tally = nil, {}, nil, nil
    FUN.voteT, FUN.voteTx, FUN.watch, FUN.watchCam = nil, 0, nil, nil
    if G.COUPLE then G.COUPLE.reset() end
  end

  -- ===== Rufen =====

  local function say(r, txt, dur)
    r.sayTxt, r.sayUntil = txt, game.time() + (dur or 1.3)
  end
  FUN.say = say

  --- Der Fahrer auf Platz `slot` ruft. `silent`: nur Sprechblase, kein Klang.
  function FUN.showCall(slot, silent)
    local r = G.racers[slot]
    if not r then return end
    local c = CALLS[G.DRIVERS[r.drv].id] or CALLS.lola
    say(r, c[1])
    if not silent then
      G.PHYS.playAt(c[2], r)
      G.ROUTES.onCall(slot)   -- Miau-Tueren hoeren mit
    end
  end

  --- Eigener Ruf (Taste Y oder Tipp aufs Kart). KI-Fahrer in der Naehe rufen gern zurueck.
  function FUN.call()
    local slot = MP.localSlot()
    local me = G.racers[slot]
    -- Vor einer Miau-Tuer zaehlt jeder Ruf, sonst gibt es eine kurze Verschnaufpause
    if FUN.callCd > 0 and not (me and G.ROUTES.wantsCall(me)) then return end
    if not me then return end
    FUN.callCd = CALL_CD
    FUN.fansUntil = game.time() + 1.8
    FUN.showCall(slot)
    FUN.stats[slot].calls = FUN.stats[slot].calls + 1
    if MP.active then MP.sendToHostOrAll(string.format("LKM|EMO|%d|call|0", slot)) end
    FUN.askAnswers(me)
  end

  --- Ein Computergegner ruft von sich aus (vor einer Miau-Tuer).
  function FUN.callFrom(slot)
    FUN.showCall(slot)
    if MP.active then MP.sendToHostOrAll(string.format("LKM|EMO|%d|call|0", slot)) end
  end

  --- Merkt Antworten der KI vor; im WLAN macht das nur der Host, damit alle dasselbe hoeren.
  function FUN.askAnswers(caller)
    if MP.active and MP.role ~= "host" then return end
    for s, r in ipairs(G.racers) do
      if r ~= caller and not r.isPlayer and not r.isRemote and #FUN.answers < 2
         and G.PHYS.zDist(r.z, caller.z) < ANSWER_RANGE and math.random() < 0.6 then
        FUN.answers[#FUN.answers + 1] = { slot = s, t = 0.6 + math.random() * 0.7 }
      end
    end
  end

  -- ===== Treffer =====

  local function pushFeed(txt, col)
    table.insert(FUN.feed, 1, { txt = txt, col = col, untilT = game.time() + FEED_TIME })
    FUN.feed[FEED_LINES + 1] = nil
  end

  --- Merkt fuer beide Fahrer, was ihr Bild zeigen soll (FUN.drawWho). Jedes Geraet merkt sich alle, das geteilte Bild braucht sie.
  local function noteWho(victim, by, t, item)
    local now = game.time()
    FUN.who[victim] = { by = by, victim = victim, item = item, at = now, hurt = true,
                        txt = string.format(t[1], FUN.nameOf(by), "dich") }
    local old = FUN.who[by]
    if old and old.hurt and now - old.at < WHO_KEEP then return end
    FUN.who[by] = { by = by, victim = victim, item = item, at = now, txt = string.format(t[2], FUN.nameOf(victim)) }
  end

  --- Bestaetigter Treffer: `by` hat `victim` mit `kind` (genauer: `item`) erwischt (Startplaetze).
  local function countHit(victim, by, kind, item)
    if item == "" then item = nil end
    local v, a = G.racers[victim], G.racers[by]
    if not (v and a) or victim == by then return end
    FUN.stats[by].dealt = FUN.stats[by].dealt + 1
    FUN.stats[victim].taken = FUN.stats[victim].taken + 1
    local human = v.isPlayer or v.isRemote or a.isPlayer or a.isRemote
    if human then
      local t = ITEM_TXT[item] or HIT_TXT[kind] or HIT_TXT.ram
      noteWho(victim, by, t, item or KIND_ITEM[kind])
      -- Was mich betrifft, steht gross in der Mitte; die Zeilen links sind fuer die anderen
      if not isMe(victim) and not isMe(by) then
        pushFeed(string.format(t[1], FUN.nameOf(by), FUN.nameOf(victim)), G.DRIVERS[a.drv].c565)
      end
    end
    if isMe(victim) then
      FUN.rival = by
      FUN.showCall(by, true)                       -- nur Sprechblase, der Treffer selbst klingt schon
    elseif isMe(by) and FUN.rival == victim then
      FUN.rival = nil
      G.spawnEmote(a, "cheer", 1.4)
      sfx.play("cheer")
      G.showBubble("RACHE IST SUESS! " .. (CALLS[G.DRIVERS[a.drv].id] or CALLS.lola)[1], 1.8, G.C.gold)
    end
  end

  --- Wird von der Physik gerufen, wenn ein Treffer wirklich sass (kein Schild, kein Stern).
  -- Nur das Geraet, das ueber das Opfer entscheidet, zaehlt und meldet ihn weiter.
  function FUN.onHit(r, by, kind, item)
    if not by or not G.PHYS.ownsRacer(r) then return end
    local victim = r.kartSlot
    if not victim then return end
    countHit(victim, by, kind, item)
    if MP.active then MP.sendToHostOrAll(string.format("LKM|HITBY|%d|%d|%s|%s", victim, by, kind or "ram", item or "")) end
  end

  function FUN.onBump(a, b)
    -- Am Minispiel-Tor stehen die Karts Seite an Seite: Das Gedraenge dort ist kein Rempler
    local P = G.PARTY
    if P and P.on and (P.GATE.isBusy(a.kartSlot) or P.GATE.isBusy(b.kartSlot)) then return end
    for _, r in ipairs({ a, b }) do
      local st = FUN.stats[r.kartSlot or 0]
      if st then st.bumps = st.bumps + 1 end
    end
  end

  -- ===== Je Bild im Rennen =====

  --- Beobachtet das Feld fuer die Ehrentitel und spielt vorgemerkte Antworten ab.
  function FUN.update(dt)
    FUN.callCd = math.max(0, FUN.callCd - dt)
    for i = #FUN.answers, 1, -1 do
      local a = FUN.answers[i]
      a.t = a.t - dt
      if a.t <= 0 then
        table.remove(FUN.answers, i)
        FUN.showCall(a.slot)
        if MP.active then MP.sendToHostOrAll(string.format("LKM|EMO|%d|call|0", a.slot)) end
      end
    end
    G.COUPLE.update(dt)
    if G.raceTime < 3 then return end
    for s, r in ipairs(G.racers) do
      local st = FUN.stats[s]
      if not r.finished then
        if math.abs(r.x) > 1.15 then st.off = st.off + dt end
        if r.rank == #G.racers then st.last = st.last + dt end
        if st.rank and r.rank < st.rank then st.passes = st.passes + 1 end
      end
      st.rank = r.rank
    end
  end

  -- ===== Zuschauen und Anfeuern (WLAN, eigenes Kart schon im Ziel) =====

  --- Startplatz, dem man zuschaut: der vorderste Mensch, der noch faehrt, sonst nil.
  function FUN.updateWatch()
    FUN.watch = nil
    local me = MP.localPlayer()
    if not (MP.active and me and me.finished) then return end
    for s, r in ipairs(G.racers) do
      if r.isRemote and not r.finished and (not FUN.watch or r.rank < G.racers[FUN.watch].rank) then FUN.watch = s end
    end
  end

  local function showCheer(from, target)
    local r = G.racers[target]
    if not r then return end
    say(r, CHEERS[math.random(#CHEERS)], 1.5)
    G.spawnEmote(r, "cheer", 1.4)
    if isMe(target) then
      sfx.play("cheer")
      G.showBubble(FUN.nameOf(from) .. " feuert dich an!", 1.6, G.C.gold)
    elseif isMe(from) then
      sfx.play("cheer")
    end
  end

  function FUN.cheer()
    if not FUN.watch or FUN.callCd > 0 then return end
    FUN.callCd = CHEER_CD
    showCheer(MP.localSlot(), FUN.watch)
    MP.sendToHostOrAll(string.format("LKM|EMO|%d|cheer|%d", MP.localSlot(), FUN.watch))
  end

  -- ===== Ehrentitel nach dem Rennen =====

  -- Reihenfolge = Wichtigkeit. `key` in FUN.stats, `min` Mindestwert, Text mit Name und Wert.
  local AWARDS = {
    { key = "dealt",  min = 2,  txt = "Wollknäuel-Schreck: %s · %d Treffer" },
    { key = "taken",  min = 3,  txt = "Lieblingsziel: %s · %d mal erwischt, hat trotzdem alle lieb" },
    { key = "calls",  min = 3,  txt = "Quasselstrippe: %s · %d mal gerufen" },
    { key = "off",    min = 5,  txt = "Abkürzung? Nein: %s · %d s im Grünen" },
    { key = "passes", min = 6,  txt = "Slalompfote: %s · %d mal überholt" },
    { key = "bumps",  min = 6,  txt = "Autoscooter-Diplom: %s · %d Rempler" },
    { key = "last",   min = 20, txt = "Genießt die Aussicht: %s · %d s ganz hinten" },
  }
  local AWARD_MAX = 3

  --- Sucht bis zu drei Ehrentitel aus. Jeder Fahrer bekommt hoechstens einen, Menschen gehen vor.
  function FUN.pickAwards()
    local out, used = {}, {}
    local function collect(humansOnly)
      for id, a in ipairs(AWARDS) do
        if #out >= AWARD_MAX then return end
        local best, bv
        for s, r in ipairs(G.racers) do
          local v = math.floor(FUN.stats[s][a.key])
          if v >= a.min and not used[s] and not used["a" .. id] and (not bv or v > bv)
             and (not humansOnly or r.isPlayer or r.isRemote) then best, bv = s, v end
        end
        if best then
          used[best], used["a" .. id] = true, true
          out[#out + 1] = { id = id, slot = best, val = bv }
        end
      end
    end
    collect(true)
    collect(false)
    FUN.awards = out
    return out
  end

  --- Ehrentitel als Paketfeld, damit alle Geraete dieselben zeigen.
  function FUN.packAwards()
    local p = {}
    for i, a in ipairs(FUN.awards or FUN.pickAwards()) do p[i] = string.format("%d:%d:%d", a.id, a.slot, a.val) end
    return table.concat(p, ",")
  end

  function FUN.unpackAwards(s)
    FUN.awards = {}
    for id, slot, val in string.gmatch(s or "", "(%d+):(%d+):(%d+)") do
      id, slot = tonumber(id), tonumber(slot)
      if AWARDS[id] and G.racers[slot] then FUN.awards[#FUN.awards + 1] = { id = id, slot = slot, val = tonumber(val) } end
    end
  end

  --- Text des Ehrentitels, der gerade an der Reihe ist (wechselt alle paar Sekunden), oder nil.
  function FUN.awardText(now)
    local list = FUN.awards or FUN.pickAwards()
    if #list == 0 then return nil end
    return FUN.awardLine(list[math.floor(now / 3.2) % #list + 1])
  end

  --- Text eines einzelnen Ehrentitels ({ id, slot, val })
  function FUN.awardLine(a)
    return string.format(AWARDS[a.id].txt, FUN.nameOf(a.slot) .. (isMe(a.slot) and " (du)" or ""), a.val)
  end

  -- ===== Zielbildschirm: Revanche, Zufallsstrecke, Menue =====

  FUN.BTN = { { x = 90, y = 294, w = 148, h = 32 }, { x = 246, y = 294, w = 148, h = 32 }, { x = 402, y = 294, w = 148, h = 32 } }

  function FUN.buttonAt(tx, ty)
    for i, b in ipairs(FUN.BTN) do if G.hitRect(b, tx, ty) then return i end end
  end

  function FUN.buttonLabel(i)
    if i == FUN.MENU then return "Menü" end
    local lbl = (i == FUN.AGAIN) and (MP.active and "Revanche" or "Nochmal") or "Zufallsstrecke"
    local n = MP.active and FUN.tally and FUN.tally[i] or 0
    if n > 0 then lbl = lbl .. " " .. n .. "/" .. FUN.tally.all end
    return lbl
  end

  local function randomTrack()
    local t = math.random(1, #G.TRACKS - 1)
    return (t >= G.trackIdx) and t + 1 or t
  end

  local function countVotes()
    local t = { 0, 0, all = MP.humanCount() }
    for s = 1, 6 do
      local v = FUN.votes[s]
      if v and (s == 1 or MP.peers[s]) then t[v] = t[v] + 1 end
    end
    FUN.tally = t
    return t
  end

  --- Knopf im Zielbildschirm. Im WLAN ist es eine Stimme, allein geht es sofort los.
  function FUN.pick(i)
    sfx.play("click")
    if i == FUN.MENU then return false end
    if not MP.active then
      if i == FUN.RANDOM then G.trackIdx = randomTrack() end
      G.PHYS.startRace()
    elseif MP.role == "host" then
      FUN.votes[1], FUN.myVote = i, i
      FUN.voteT = FUN.voteT or 0
    else
      FUN.myVote, FUN.voteTx = i, 0
    end
    return true
  end

  --- Stimmen einsammeln; sobald alle gewaehlt haben (oder der Host lange genug wartet), geht es los.
  function FUN.updateVotes(dt)
    if not MP.active then return end
    FUN.voteTx = FUN.voteTx - dt
    if MP.role == "client" then
      if FUN.myVote and FUN.voteTx <= 0 then
        FUN.voteTx = 0.5
        MP.sendToHostOrAll(string.format("LKM|VOTE|%d|%d", MP.slot, FUN.myVote))
      end
      return
    end
    local t = countVotes()
    if FUN.voteTx <= 0 then
      FUN.voteTx = 0.5
      MP.sendToHostOrAll(string.format("LKM|VOTES|%d|%d|%d", t[1], t[2], t.all))
    end
    if FUN.voteT then FUN.voteT = FUN.voteT + dt end
    if t[1] + t[2] >= t.all or (FUN.voteT and FUN.voteT >= VOTE_WAIT) then
      -- Gleichstand: der Zufall gewinnt, das ist lustiger
      if t[2] >= t[1] then G.trackIdx = randomTrack() end
      MP.hostStartRace(false)
    end
  end

  -- ===== Netzwerk =====

  local THROWN = { yarn = true, lasso = true, snow = true, ball = true }

  --- Verarbeitet die Pakete dieses Moduls; true, wenn es eines war.
  function FUN.onPacket(cmd, f, msg)
    if cmd == "EMO" then
      local slot, target = tonumber(f[3]), tonumber(f[5])
      if f[4] == "duo" then
        G.COUPLE.start(target)
      elseif slot and G.racers[slot] and not isMe(slot) and FUN.stats then
        if f[4] == "cheer" then
          showCheer(slot, target or 0)
        else
          FUN.showCall(slot)
          FUN.stats[slot].calls = FUN.stats[slot].calls + (G.racers[slot].isRemote and 1 or 0)
          if G.racers[slot].isRemote then FUN.askAnswers(G.racers[slot]) end
        end
      end
      relay(msg, slot)
    elseif cmd == "HITBY" then
      local victim, by = tonumber(f[3]), tonumber(f[4])
      if victim and by and not isMe(victim) and FUN.stats and FUN.stats[victim] and FUN.stats[by] then
        countHit(victim, by, f[5], f[6])
        if G.SPIN.off() then                         -- kein Dreher, der den Treffer zeigt: Sternchen und Klang kommen von hier
          G.spawnEmote(G.racers[victim], "dizzy", G.SPIN.dizzy(1))
          G.PHYS.playAt("spin", G.racers[victim])
        end
        if isMe(by) and G.PROG and THROWN[f[5]] then G.PROG.onYarnHit() end
      end
      relay(msg, victim)
    elseif cmd == "WEAR" then
      G.WEAR.receive(f)
      relay(msg, tonumber(f[3]))
    elseif cmd == "VOTE" then
      local slot, v = tonumber(f[3]), tonumber(f[4])
      if MP.role == "host" and FUN.votes and MP.peers[slot] and (v == 1 or v == 2) then
        FUN.votes[slot] = v
        MP.peers[slot].lastRx = game.time()
      end
    elseif cmd == "VOTES" then
      if MP.role == "client" then FUN.tally = { tonumber(f[3]) or 0, tonumber(f[4]) or 0, all = tonumber(f[5]) or 1 } end
    else
      return false
    end
    return true
  end

  -- ===== Zeichnen =====

  --- Sprechblase und Rache-Pfeil ueber einem Kart (Bildpunkte, `sc` = Massstab des Karts).
  function FUN.drawOverKart(r, sx, sy, sc, now)
    local KIT = G.KIT
    if r.sayTxt and (r.sayUntil or 0) > now and sc > 0.22 and sx > 0 and sx < G.W and sy < G.H + 20 then
      local txt = r.sayTxt:find("%l") and KIT.de(r.sayTxt) or KIT.cap(r.sayTxt)
      local w = KIT.titleWidth(txt, 8) + 16
      local x = math.floor(G.clamp(sx - w * 0.5, 4, G.W - w - 4))
      local y = math.floor(math.max(92, sy - 74 * sc - 20))
      KIT.panel(x, y, w, 18, 8, KIT.WHITE)
      for i = 0, 4 do gfx.line(math.floor(sx) - 4 + i, y + 17 + i, math.floor(sx) + 4 - i, y + 17 + i, KIT.WHITE) end
      KIT.title(x + 8, y + 5, txt, 8, KIT.INK)
    elseif FUN.rival and r.kartSlot == FUN.rival and not r.isPlayer and sc > 0.12 then
      local y = math.floor(sy - 72 * sc - 8 + math.sin(now * 8) * 3)
      local x = math.floor(sx)
      for i = 0, 6 do gfx.line(x - 6 + i, y + i, x + 6 - i, y + i, G.C.red) end
    end
  end

  --- Wer hat Platz `slot` gerade erwischt (roter Rand), oder wen hat er erwischt (gruener Rand)? Kopf des Taeters, Item, Text.
  -- cx = Mitte, y = Oberkante, maxW = Platz in der Breite, size = Schrift. Ist es zu eng fuer den Text, steht rechts der Kopf des Opfers.
  function FUN.drawWho(slot, cx, y, maxW, size, now)
    local KIT, n = G.KIT, FUN.who and FUN.who[slot]
    local age = n and now - n.at or 9
    if age < 0 or age > WHO_TIME or not (G.racers[n.by] and G.racers[n.victim]) then return end
    local h = math.floor(size * 2.6)
    local pic = h - 4
    local head = pic + 4
    local icon = n.item and G.sprItems and G.sprItems[n.item] and pic + 3 or 0
    local tw = KIT.titleWidth(n.txt, size)
    while size > 6 and head + icon + tw + 14 > maxW do size = size - 0.5; tw = KIT.titleWidth(n.txt, size) end
    local narrow = head + icon + tw + 14 > maxW
    local w = head + icon + (narrow and head or tw + 12)
    local pop = math.max(0, 1 - age / 0.18)                    -- springt kurz von oben herein
    local x = math.floor(cx - w / 2)
    y = math.floor(y - pop * 6)
    KIT.panel(x - 2, y - 2, w + 4, h + 4, 9, n.hurt and KIT.RED or KIT.GREEN)
    KIT.panel(x, y, w, h, 7, KIT.PANEL)
    KIT.head(G.racers[n.by].drv, x + 3, y + 2, pic)
    if icon > 0 then KIT.icon(n.item, x + head + 1, y + 2, pic) end
    if narrow then KIT.head(G.racers[n.victim].drv, x + head + icon + 1, y + 2, pic)
    else KIT.title(x + head + icon + 4, y + (h - size) / 2, n.txt, size, KIT.WHITE) end
  end

  --- Treffer-Zeilen links unter der Anzeige.
  function FUN.drawFeed(now)
    local KIT, y = G.KIT, G.WEAR.on and 90 or 84
    for _, l in ipairs(FUN.feed or {}) do
      if l.untilT > now then
        KIT.panel(8, y, KIT.textWidth(l.txt, 7) + 24, 16, 7, KIT.INK, 170)
        KIT.panel(14, y + 5, 6, 6, 3, l.col)
        KIT.text(25, y + 4.5, l.txt, 7, KIT.WHITE)
        y = y + 18
      end
    end
    G.COUPLE.drawTalk(y)
  end

  --- Zeichnet die Zuschauer-Ansicht; false, wenn es gerade nichts zuzuschauen gibt.
  function FUN.drawWatch(now)
    local r = FUN.watch and G.racers[FUN.watch]
    if not r or G.state ~= "race" then return false end
    if FUN.watchCam == nil or FUN.watchCam.slot ~= FUN.watch then FUN.watchCam = { slot = FUN.watch } end
    if G.use3d then G.R3D.drawWorld3DForRacer(r, FUN.watchCam, true, FUN.watch)
    else G.R2D.drawWorld2DForRacer(r, true, FUN.watch) end
    local KIT, me = G.KIT, MP.localPlayer()
    KIT.panel(130, 284, 380, 42, 11, KIT.INK, 200)
    KIT.title(320, 291, string.format("Du bist im Ziel, Platz %d! Du schaust %s zu", me.rank, FUN.nameOf(FUN.watch)), 8, KIT.WHITE, nil, 0.5)
    KIT.title(320, 308, MP.hideTouchButtons() and "A  Anfeuern" or "Tippen zum Anfeuern", 9, (math.floor(now * 3) % 2 == 0) and KIT.YELLOW or KIT.WHITE, nil, 0.5)
    return true
  end

  FUN.reset()
end
