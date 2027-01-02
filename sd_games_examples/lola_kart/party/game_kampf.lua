-- Lola-Kart 3D · Pfotenparty: Katzbalgerei
-- Comic-Kampf auf Kratzbaum-Plattformen, jeder gegen jeden oder Team gegen Team. Laufen, zweimal springen, zwei
-- Angriffe je Figur (fight_moves.lua) und ein Block. Keine Energie mehr oder heruntergefallen heisst ein Leben weg;
-- wer als Letzter (oder letztes Team) steht, gewinnt. Mit der Zeit broeckelt der Boden. Bilder: fight_art.lua
return function(G)
  local PARTY = G.PARTY
  local MOVES = PARTY.MOVES
  local LIVES, HP = 3, 100
  local JUMP, HIT1, HIT2, GUARD = 1, 2, 4, 8                       -- Knoepfe, siehe games.lua (inputs[i].k und .hit)
  local GRAV, JUMP_V, JUMP2_V, FALL_MAX = 330, -128, -112, 150
  local ACC, ACC_AIR, STOP = 520, 300, 9
  local HALF, TALL = 5, 21                                         -- Figur: halbe Breite, Hoehe
  local GUARD_MAX, GUARD_LEFT = 1.4, 0.15                          -- so lange haelt der Block, so viel Schaden kommt durch
  local SAFE_T, OUT_T = 1.6, 0.9                                   -- Schonzeit, Zeit bis zum Wiederkommen
  local CRUMBLE_AT, CRUMBLE_T, TIRED_AT = 22, 28, 55               -- Boden broeckelt, danach werden alle muede
  local SHOTS_MAX = 6
  local AIR_PUSH = 75                                               -- so weit traegt der Rueckstoss in der Luft ungefaehr (Computergegner)
  local FLOOR, GLIDE = 90, 31                                       -- Hoehe des Bodens, Weg der fahrenden Plattform

  -- ===== Arena =====

  --- Plattformen zur Zeit t: { x, y, halbe Breite }. Die erste ist der Boden, die oberste faehrt hin und her.
  local function plats(st)
    local gone = math.max(0, math.min(1, (st.t - CRUMBLE_AT) / CRUMBLE_T))
    return { { 80, FLOOR, 66 - gone * 34 }, { 36, FLOOR - 22, 16 }, { 124, FLOOR - 22, 16 }, { 80 + math.sin(st.t * 0.7) * GLIDE, FLOOR - 44, 12 } }
  end

  local function new(ctx)
    local rng, n = PARTY.rng(ctx.seed), #ctx.players
    local st = { t = 0, warm = ctx.warm or 0, p = {}, shots = {}, shotSeq = 0, wire = "", team = {}, lastWins = true, rng = rng }
    local first = rng(0, n - 1)
    for i, pl in ipairs(ctx.players) do
      local x = 80 + ((i + first) % n - (n - 1) / 2) * math.min(27, 116 / n)
      st.team[i] = ctx.team and ctx.team[i] or i
      st.p[i] = { drv = pl.drv, skin = pl.skin, x = x, y = FLOOR, homeX = x, vx = 0, vy = 0, dir = x < 80 and 1 or -1, ground = true, jumps = 0, hp = HP, lives = LIVES,
                  act = 0, at = 0, count = 0, sweep = 0, cd1 = 0, cd2 = 0, meter = GUARD_MAX, guard = false, stun = 0, hurt = 0, word = 0, safe = 0, out = 0, walk = 0 }
    end
    return st
  end

  local function move(p) return p.act > 0 and MOVES.of(p.drv)[p.act] or nil end
  local function here(p) return not p.doneAt and p.out <= 0 end
  local function foes(st, i, j) return i ~= j and st.team[i] ~= st.team[j] end

  -- ===== Treffer =====

  --- Spieler j wird von a (Angriff) getroffen; dir = Schlagrichtung, i = Angreifer.
  local function strike(st, i, j, a, dir)
    local q = st.p[j]
    q.word, q.hurt = a.wordNo, 0.45
    PARTY.emit(st, j, "bump")
    if q.guard and q.dir == -dir then                              -- Block haelt nur von vorn
      if st.warm <= 0 then q.hp = q.hp - a.dmg * GUARD_LEFT end
      q.meter, q.vx, q.word = q.meter - a.dmg * 0.035, dir * 25, 0
      if q.meter <= 0 then q.guard, q.stun = false, 1.1 end        -- Block gesprengt
      return
    end
    local w = MOVES.of(q.drv).weight
    if st.warm <= 0 then q.hp = q.hp - a.dmg end
    local weak = 0.65 + (HP - q.hp) / HP * 0.5                        -- angeschlagen fliegt man weiter
    q.vx, q.vy, q.ground = dir * a.kx * weak / w, a.ky * weak / w, false
    q.stun, q.act, q.guard, q.by = math.max(q.stun, a.stun), 0, false, i
  end

  local function meleeHit(st, i, p, a)
    for j, q in ipairs(st.p) do
      if foes(st, i, j) and here(q) and q.safe <= 0 then
        local dx = (q.x - p.x) * p.dir
        local near = dx > -HALF and dx < a.reach + HALF or a.both and math.abs(dx) < a.reach + HALF
        local dy = (q.y - TALL / 2) - (p.y - a.dy)
        if near and math.abs(dy) < a.tall + TALL * 0.4 then strike(st, i, j, a, a.both and (q.x >= p.x and 1 or -1) or p.dir) end
      end
    end
  end

  local function shoot(st, i, p, a)
    if #st.shots >= SHOTS_MAX then table.remove(st.shots, 1) end
    local s = a.shot
    st.shots[#st.shots + 1] = { own = i, a = a, x = p.x + p.dir * (s.x or 9), y = p.y - (s.y or 12), vx = p.dir * s.v, vy = s.vy, left = s.life, dir = p.dir, hit = {} }
    if a.air and not p.ground then p.vx, p.vy = p.vx - p.dir * a.air[1], math.min(p.vy, 0) - a.air[2]
    elseif a.recoil then p.vx = p.vx - p.dir * a.recoil end
  end

  local function flyShots(st, dt, floor)
    for n = #st.shots, 1, -1 do
      local s = st.shots[n]
      local d, o = s.a.shot, st.p[s.own]
      local gone = false
      s.left = s.left - dt
      if d.back and s.left < d.life * 0.55 then                    -- Bumerang: zurueck zum Werfer
        local dx, dy = o.x - s.x, o.y - 12 - s.y
        local len = math.max(1, math.sqrt(dx * dx + dy * dy))
        if not s.home then s.home, s.hit = true, {} end
        s.vx, s.vy = dx / len * d.v, dy / len * d.v
        gone = len < 8 or not here(o)
        s.left = math.max(s.left, 0.05)
        s.homeT = (s.homeT or 0) + dt
        if s.homeT > 2 then gone = true end
      else s.vy = s.vy + d.g * dt end
      local oldY = s.y
      s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt
      if d.bounce and not d.back and s.vy > 0 then
        for _, f in ipairs(floor) do
          if oldY + d.r <= f[2] + 1 and s.y + d.r > f[2] and math.abs(s.x - f[1]) < f[3] then s.y, s.vy = f[2] - d.r, -s.vy * d.bounce end
        end
      end
      if s.left <= 0 or s.x < -25 or s.x > 185 or s.y > 125 then gone = true end
      for j, q in ipairs(st.p) do
        if not gone and foes(st, s.own, j) and here(q) and q.safe <= 0 and not s.hit[j]
            and math.abs(q.x - s.x) < HALF + d.r and math.abs(q.y - TALL / 2 - s.y) < TALL / 2 + d.r * 0.6 then
          s.hit[j] = true
          local dir = s.vx >= 0 and 1 or -1
          strike(st, s.own, j, s.a, dir)
          if d.back then s.left = math.min(s.left, d.life * 0.54) else gone = true end
        end
      end
      if gone then table.remove(st.shots, n) end
    end
  end

  -- ===== Bewegung =====

  local function lose(st, i, p)
    if st.warm > 0 then p.x, p.y, p.vx, p.vy, p.hp = p.homeX, 20, 0, 0, HP return end
    p.lives, p.out, p.act, p.guard, p.stun = p.lives - 1, OUT_T, 0, false, 0
    PARTY.emit(st, i, "fall")
    if p.lives <= 0 then p.hp = 0; PARTY.finishPlayer(st, i, st.t) end
  end

  local function comeBack(st, p, floor)
    local f = floor[1]
    p.x, p.y, p.vx, p.vy = f[1] + (st.rng() - 0.5) * f[3], 8, 0, 0
    p.hp, p.meter, p.safe, p.out, p.jumps, p.ground = HP, GUARD_MAX, SAFE_T, 0, 0, false
  end

  --- Einen Angriff beginnen, weiterfuehren und beenden
  local function attack(st, i, p, hit, dt)
    p.cd1, p.cd2 = math.max(0, p.cd1 - dt), math.max(0, p.cd2 - dt)
    local want = hit & HIT1 ~= 0 and p.cd1 <= 0 and 1 or hit & HIT2 ~= 0 and p.cd2 <= 0 and 2 or 0
    if p.act == 0 and want > 0 and p.stun <= 0 then
      p.act, p.at, p.count, p.guard = want, 0, 0, false
      PARTY.emit(st, i, "flap")
    end
    local a = move(p)
    if not a then return end
    p.at = p.at + dt
    if p.at < a.wind then return end
    local n = a.hits or 1
    if p.count == 0 then
      if a.dash then p.vx = p.dir * a.dash end
      if a.hop then p.vy, p.ground = a.hop, false end
    end
    if a.shot then
      if p.count == 0 then p.count = 1; shoot(st, i, p, a) end
    elseif p.at < a.wind + a.act and p.count < n and p.at >= a.wind + p.count * a.act / n then
      p.count = p.count + 1
      local before = #st.events
      meleeHit(st, i, p, a)
      p.struck, p.sweep = #st.events > before, 0
    elseif n == 1 and p.at < a.wind + a.act and a.dash then        -- im Flug trifft auch, wer erst spaeter im Weg steht
      p.sweep = p.sweep + dt
      if p.sweep > 0.08 and not p.struck then
        p.sweep = 0
        local before = #st.events
        meleeHit(st, i, p, a)
        p.struck = #st.events > before
      end
    end
    if p.at >= a.wind + a.act + a.rec then
      if p.act == 1 then p.cd1 = a.cd or 0.05 else p.cd2 = a.cd or 0.05 end
      p.act = 0
    end
  end

  local function walk(st, i, p, inp, dt, floor)
    p.stun, p.hurt, p.safe = math.max(0, p.stun - dt), math.max(0, p.hurt - dt), math.max(0, p.safe - dt)
    local k, hit, x = inp.k or 0, inp.hit or 0, inp.x
    if p.stun > 0 then k, hit, x = 0, 0, 0 end
    p.guard = k & GUARD ~= 0 and p.ground and p.act == 0 and p.meter > 0
    p.meter = math.min(GUARD_MAX, p.meter + (p.guard and -dt * 0.35 or dt * 0.4))
    attack(st, i, p, hit, dt)
    local free = p.act == 0 and not p.guard
    if math.abs(x) > 0.25 and (free or not p.ground) then
      if free then p.dir = x > 0 and 1 or -1 end
      local top = MOVES.of(p.drv).speed * math.min(1, math.abs(x) * 1.15)
      local v = p.vx * (x > 0 and 1 or -1)
      if v < top then p.vx = p.vx + (x > 0 and 1 or -1) * math.min(top - v, (p.ground and ACC or ACC_AIR) * dt) end
      p.walk = p.walk + dt
    elseif p.ground and p.stun <= 0 then p.vx = p.vx * math.exp(-STOP * dt)
    end
    if not p.ground then p.vx = p.vx * math.exp(-0.9 * dt) end
    if hit & JUMP ~= 0 and p.jumps < 2 and not p.guard and (free or p.act == 0) then
      p.vy = p.jumps == 0 and JUMP_V or JUMP2_V
      p.jumps, p.ground = p.jumps + 1, false
      PARTY.emit(st, i, "flap")
    end
    p.vy = math.min(FALL_MAX, p.vy + GRAV * dt)
    local oldY = p.y
    p.x, p.y, p.ground = p.x + p.vx * dt, p.y + p.vy * dt, false
    if p.vy >= 0 then
      for n, f in ipairs(floor) do                                 -- von unten springt man durch, nach unten druecken laesst fallen
        local drop = n > 1 and inp.y > 0.7 and p.stun <= 0
        if not drop and oldY <= f[2] + 1.2 and p.y >= f[2] and math.abs(p.x - f[1]) < f[3] + 2 then
          p.y, p.vy, p.ground, p.jumps = f[2], 0, true, 0
          if n == 4 then p.x = p.x + math.cos(st.t * 0.7) * GLIDE * 0.7 * dt end
        end
      end
    end
    if not p.ground and p.jumps == 0 then p.jumps = 1 end          -- heruntergelaufen: nur noch ein Sprung
    if p.y > 128 or p.x < -20 or p.x > 180 or p.hp <= 0 then lose(st, i, p) end
  end

  --- Figuren stehen nicht ineinander: am Boden sanft auseinander schieben
  local function spread(st, dt)
    for i, p in ipairs(st.p) do
      for j = i + 1, #st.p do
        local q = st.p[j]
        if here(p) and here(q) and p.ground and q.ground and math.abs(p.y - q.y) < 4 and math.abs(p.x - q.x) < 2 * HALF then
          local push = (p.x == q.x and 1 or p.x > q.x and 1 or -1) * 28 * dt
          p.x, q.x = p.x + push, q.x - push
        end
      end
    end
  end

  --- Stehen noch zwei Parteien?
  local function judge(st)
    local party, n = nil, 0
    for i, p in ipairs(st.p) do
      if not p.doneAt and st.team[i] ~= party then party, n = st.team[i], n + 1 end
    end
    if n > 1 or #st.p == 1 then return end
    for i, p in ipairs(st.p) do
      if not p.doneAt then PARTY.emit(st, i, "win"); PARTY.finishPlayer(st, i, st.t + 1 + p.lives) end
    end
  end

  local function step(st, inputs, dt)
    if st.warm > 0 then
      st.warm = math.max(0, st.warm - dt)
      if st.warm == 0 then
        st.shots = {}
        for _, p in ipairs(st.p) do
          p.x, p.y, p.vx, p.vy, p.hp, p.act, p.cd1, p.cd2, p.stun, p.meter = p.homeX, FLOOR, 0, 0, HP, 0, 0, 0, 0, GUARD_MAX
          p.dir = p.x < 80 and 1 or -1
        end
      end
    else st.t = st.t + dt end
    local floor = plats(st)
    for i, p in ipairs(st.p) do
      if p.out > 0 then
        p.out = p.out - dt
        if p.out <= 0 and not p.doneAt then comeBack(st, p, floor) end
      elseif not p.doneAt then
        walk(st, i, p, inputs[i], dt, floor)
        if st.t > TIRED_AT then p.hp = p.hp - 5 * dt end
      end
    end
    spread(st, dt)
    flyShots(st, dt, floor)
    judge(st)
  end

  -- ===== Computergegner =====

  --- Ein Gedanke: wen, wohin, womit. Denkt nur alle paar Zehntel nach und haelt dazwischen seinen Plan.
  local function decide(st, i, brain)
    local p, floor = st.p[i], plats(st)
    local best, bd = nil, 1e9
    for j, q in ipairs(st.p) do
      if foes(st, i, j) and here(q) and q.safe <= 0 then
        local d = math.abs(q.x - p.x) + math.abs(q.y - p.y) * 1.6 + (brain.foe == j and -14 or 0) + brain.rng() * 12
        if d < bd then best, bd, brain.pick = q, d, j end
      end
    end
    brain.foe = brain.pick
    local f = floor[1]
    local over = math.abs(p.x - f[1]) - f[3]
    if over > -4 and p.y > floor[2][2] - 2 then                     -- am Rand oder schon drueber: zur Mitte, notfalls springen
      return { x = p.x < f[1] and 1 or -1, k = (not p.ground and p.vy > 10 and p.jumps < 2) and JUMP or 0 }
    end
    if not best then return { x = (80 - p.x) / 30, k = 0 } end
    local dx, dy = best.x - p.x, best.y - p.y
    local side, dist = dx >= 0 and 1 or -1, math.abs(dx)
    local m, k, x = MOVES.of(p.drv), 0, side
    if best.act > 0 and dist < 24 and math.abs(dy) < 14 and brain.rng() < 0.05 + brain.skill * 0.28 then return { x = 0, k = GUARD } end
    for n = 1, 2 do
      local a = m[n]
      local range = a.shot and 80 or a.reach + 5 + (a.dash and 14 or 0)
      local ready = (n == 1 and p.cd1 or p.cd2) <= 0
      local out = a.dash and (p.x + side * 30 - f[1]) * side > f[3]        -- der Satz ginge ueber die Kante
      if a.air and not p.ground then out = (f[1] - p.x + side * AIR_PUSH) * side > f[3] end      -- der Rueckstoss auch
      if ready and not out and k == 0 and dist < range and math.abs(dy) < 13 and p.dir == side and brain.rng() < 0.12 + brain.skill * 0.18 then k = n == 1 and HIT1 or HIT2 end
    end
    if dist < 9 then x = 0 elseif dist > 40 then x = side elseif brain.rng() < 0.25 then x = 0 end
    if dist < 9 and p.dir ~= side then x = side * 0.4 end
    local kicks = k == HIT1 and m[1].air or k == HIT2 and m[2].air      -- erst schiessen, dann springen
    if dy < -12 and not kicks and p.jumps < 2 and p.vy > -20 and dist < 40 and brain.rng() < 0.6 then k = k | JUMP end
    return { x = x, y = dy > 14 and dist < 16 and 1 or 0, k = k }
  end

  local function bot(st, i, brain)
    if st.warm > 0 or not here(st.p[i]) then return nil end
    if st.t >= (brain.nextAt or 0) then
      brain.nextAt = st.t + (0.72 - brain.skill * 0.3) * (0.7 + brain.rng() * 0.6)
      brain.plan = decide(st, i, brain)
      if st.p[i].jumps > 0 and math.abs(st.p[i].x - 80) > plats(st)[1][3] then brain.nextAt = st.t + 0.1 end      -- neben dem Boden: wach bleiben
    elseif brain.plan then
      brain.plan.k = brain.plan.k & GUARD                          -- Druecken nur einmal, Block bleibt gehalten
      local f = plats(st)[1]
      local p = st.p[i]
      if p.ground and math.abs(p.x + p.vx * 0.12 - f[1]) > f[3] and brain.plan.x * (p.x - f[1]) > 0 then brain.plan.x = 0 end
    end
    return brain.plan
  end

  -- ===== WLAN =====

  local ARTS = { "yarn", "hat", "ducky", "salmon", "lidfly", "sock", "ball", "bug", "ring", "gust" }
  local ART_NO = {}
  for n, a in ipairs(ARTS) do ART_NO[a] = n end
  local WORDS = {}
  for _, d in ipairs(G.DRIVERS) do
    for _, a in ipairs(MOVES[d.id] or {}) do WORDS[#WORDS + 1] = a.word; a.wordNo = #WORDS end
  end

  --- Geschosse als ein Textfeld: art:x:y:vx:vy/...
  local function wire(st)
    local out = {}
    for n, s in ipairs(st.shots) do out[n] = string.format("%d:%d:%d:%d:%d", ART_NO[s.a.shot.art], s.x // 1 | 0, s.y // 1 | 0, s.vx // 1 | 0, s.vy // 1 | 0) end
    st.wire = table.concat(out, "/")
  end
  local function unwire(st)
    st.shots = {}
    for part in tostring(st.wire or ""):gmatch("[^/]+") do
      local v = {}
      for n in part:gmatch("%-?%d+") do v[#v + 1] = tonumber(n) end
      if #v == 5 then st.shots[#st.shots + 1] = { art = ARTS[v[1]], x = v[2], y = v[3], vx = v[4], vy = v[5] } end
    end
    for i, p in ipairs(st.p) do                                    -- Klaenge aus den Aenderungen ableiten
      if p.hurt > (p.hurtWas or 0) + 0.1 then PARTY.emit(st, i, "bump") end
      if p.act > 0 and p.act ~= p.actWas then PARTY.emit(st, i, "flap") end
      p.hurtWas, p.actWas = p.hurt, p.act
    end
  end

  --- Mitspieler zwischen zwei Paketen: Geschosse fliegen und Schlaege laufen weiter
  local function follow(st, dt)
    for _, s in ipairs(st.shots) do s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt end
    for _, p in ipairs(st.p) do
      if p.act > 0 then p.at = p.at + dt end
      p.hurt, p.stun = math.max(0, p.hurt - dt), math.max(0, p.stun - dt)
    end
  end

  -- ===== Knoepfe und Zeichnen =====

  --- Beschriftung der Knoepfe fuer Spieler i, in der Reihenfolge unten, links, oben, rechts
  local function labels(st, i)
    local m = MOVES.of(st.p[i] and st.p[i].drv or 1)
    return { "Sprung", m[1].short, m[2].short, "Block" }
  end

  local function draw(st, pen) PARTY.FIGHTART.draw(st, pen, plats(st), MOVES, WORDS, { HP = HP, LIVES = LIVES, GUARD_MAX = GUARD_MAX, CRUMBLE_AT = CRUMBLE_AT }) end

  PARTY.addGame({ id = "kampf", name = "Katzbalgerei", hint = "Zwei Angriffe, ein Block. Bleib oben!", shared = true, move = true, buttons = labels, warm = 8,
                  outro = PARTY.FINALE.LEN, quiet = function(st) return st.done and "end" end,
                  sync = { pack = wire, unpack = unwire, follow = follow, st = { { "warm", 1 }, { "wire" } },
                           p = { { "x", 1 }, { "y", 1 }, { "dir" }, { "act" }, { "at", 2 }, { "hp" }, { "lives" }, { "guard" }, { "ground" }, { "stun", 1 }, { "hurt", 1 }, { "word" }, { "safe", 1 }, { "out", 1 }, { "vx" } } },
                  new = new, step = step, bot = bot, draw = draw })
end
