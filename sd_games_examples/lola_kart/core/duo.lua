-- Lola-Kart 3D · Mehrere Fahrer an einem Geraet: Jeder weitere Controller faehrt als eigener Mitspieler
--
-- Je Controller laeuft das Spiel ein weiteres Mal unsichtbar mit. So ein Sitz (seat) meldet sich beim Raum an wie jedes
-- andere Geraet im WLAN. Ist dieses Geraet (A) selbst der Gastgeber, bleiben die Pakete im Speicher. Ist es einem Raum
-- beigetreten, gehen sie ueber seine Leitung mit (core/seatnet.lua). Gezeichnet wird nur A; die Bilder der Sitze zeigt
-- das geteilte Bild.
--
-- Aufruf ganz am Ende von main.lua: DUO.wrap(G). Braucht input.pad2(n) (Android-App).
local DUO = { MAX = 5 }

local ROOM = "raum"                -- so sieht ein Sitz den Gastgeber

-- Bits von input.pad2(n), siehe MainActivity.java
local LEFT, RIGHT, UP, DOWN, BACK, PRESENT = 1 << 8, 1 << 9, 1 << 10, 1 << 11, 1 << 13, 1 << 14
local PAD_A, PAD_B, PAD_Y = 1, 2, 8

-- Gibt es fuer einen Sitz wirklich nicht: Das Spiel fragt danach und laesst es dann weg
local MISSING = { set_pipeline = true, split_begin = true, begin_ui = true, engine_rival = true, engine = true, pad2 = true, app_menu = true }

--- Tabelle, deren unbekannte Funktionen nichts tun
local function quiet(known, answer)
  return setmetatable(known, { __index = function(t, k)
    if MISSING[k] then return nil end
    local f = function() return answer end
    rawset(t, k, f)
    return f
  end })
end

local function racing(G) return G.state == "race" or G.state == "countdown" or G.state == "intro" or G.state == "party" end

--- Ein weiterer Fahrer. real = echte Schnittstellen, toHost(msg) schickt ein Paket an den Gastgeber.
local function newSeat(A, no, real, restore, toHost)
  local S = { no = no, ip = "pad" .. no, inbox = {}, bits = 0, prev = 0, askAt = 0 }
  local B, updateB
  local env = {}                   -- was der Sitz statt der echten Schnittstellen sieht

  local function held(mask) return S.bits & mask ~= 0 end
  local function edge(mask) return S.bits & mask ~= 0 and S.prev & mask == 0 end
  local function axis() return ((S.bits >> 15) & 0xFF) / 127.0 - 1.0 end
  local function stick(b) return (b & PRESENT ~= 0) and ((b >> 15) & 0xFF) / 127.0 - 1.0 or 0 end
  -- Links/rechts in Menues auch mit dem Joystick
  local function edgeL() return edge(LEFT) or (stick(S.bits) < -0.55 and stick(S.prev) >= -0.55) end
  local function edgeR() return edge(RIGHT) or (stick(S.bits) > 0.55 and stick(S.prev) <= 0.55) end

  local function buildEnv()
    local kv = "p" .. (no + 1) .. "_"
    env.game = setmetatable({
      load_module = function(p) return real.game.load_module(string.rep("./", no) .. p) end,   -- laedt jedes Modul noch einmal
      load_kv = function(k, d) return real.game.load_kv(kv .. k, d) end,
      save_kv = function(k, v) return real.game.save_kv(kv .. k, v) end,
      set_hud = function() end, exit = function() end, app_menu = false, audio_out = false,
    }, { __index = real.game })
    env.net = { open = function() return true end, close = function() end, local_ip = function() return S.ip end,
      device_name = function() return "" end,
      send = function(ip, _, msg) if ip == ROOM then toHost(S, msg) end return true end,
      recv = function() if S.inbox[1] then return table.remove(S.inbox, 1), ROOM, A.MP.PORT end end }
    env.gfx = quiet({ rgb = real.gfx.rgb, text_width = real.gfx.text_width, ftext_width = real.gfx.ftext_width, font = real.gfx.font,
      sprite_size = function() return 64, 64 end }, 1)
    env.r3d = quiet({ eval_track = real.r3d.eval_track, max_res = real.r3d.max_res, mesh_def = function() return 1 end,
      project = function() return false, 0, 0, 1 end, sprite = function() return false, 0, 0, 1 end }, true)
    env.sfx = quiet({
      -- Im Rennen hoert man auch, was diesem Fahrer passiert
      play = function(name) if B and B.state == "race" and name ~= "click" then (real.sfx.play_other or real.sfx.play)(name) end end,
    }, nil)
    env.imu = quiet({ available = function() return false end, read = function() return 0, 0, false end }, nil)
    -- Tasten nur im Rennen: Die Menues eines Sitzes sieht niemand
    local function on(mask) return function() return B ~= nil and racing(B) and held(mask) end end
    env.input = quiet({
      left = on(LEFT), right = on(RIGHT), up = on(UP), down = on(DOWN),
      brake = on(2 | 64), drift = on(1 | 32 | 128), item = on(4 | 16), jump = on(1 | 32 | 128), action = on(4 | 16),
      -- Pfotenparty: Kartenwahl und Minispiele laufen auch ausserhalb des Rennens
      confirm_pressed = function() return B ~= nil and (B.state == "party" or (B.PARTY.on and B.state == "race")) and held(PAD_A) end,
      steer_axis = function() return (B and racing(B) and math.abs(axis()) > 0.12) and axis() or 0 end,
      pad = function() return (B and racing(B)) and (S.bits & 0xFF) or 0 end,
      has_gamepad = function() return true end, source = function() return "gamepad" end,
      touches = function() return {} end,
    }, false)
  end

  --- Fuehrt fn so aus, dass alle Schnittstellen auf diesen Sitz zeigen
  local function asB(fn, ...)
    game, net, gfx, r3d, sfx, imu, input = env.game, env.net, env.gfx, env.r3d, env.sfx, env.imu, env.input
    local ok, err = pcall(fn, ...)
    restore()
    if not ok then error(err, 0) end
  end

  local function load()
    buildEnv()
    local i, u, d, bg = on_init, on_update, on_draw, on_background
    asB(function()
      game.load_module("main.lua")
      local init = on_init
      updateB = on_update
      B = game.load_module("core/state.lua")
      for name, fn in pairs(A.PROG or {}) do           -- freigeschaltet ist, was auf diesem Geraet freigeschaltet ist
        if type(fn) == "function" and name:match("^is%a+Unlocked$") then B.PROG[name] = fn end
      end
      init()
      B.TVSOUND.seat = true
      B.ctrlMode = 3
      B.selDriver = B.clamp(game.load_kv("drv", (A.selDriver + no - 1) % #A.DRIVERS + 1), 1, #A.DRIVERS)
      B.selKart, B.selKartCol = B.GARAGE.of(B.selDriver)
    end)
    on_init, on_update, on_draw, on_background = i, u, d, bg
    S.game, S.run = B, asB
  end

  function S.joined() return B ~= nil and B.MP.role == "client" end
  function S.present() return held(PRESENT) end

  function S.leave()
    if not B or B.MP.role == "none" then return end
    asB(function() B.PARTY.stop(); B.MP.resetToSingle(); B.state = "menu" end)
    S.inbox = {}
  end

  --- Einsteigen: anklopfen, bis der Gastgeber einen Platz zuteilt.
  local function join(now)
    if not B then load() end
    S.askAt, S.inbox = now + 1.0, {}
    asB(function()
      B.MP.resetToSingle(); B.MP.openNet()
      B.MP.role, B.state = "search", "mp_lobby"
      net.send(ROOM, B.MP.PORT, B.MP.joinPacket())
    end)
    A.tvSplitOn, A.tvSplitDevIdx = true, 1
  end

  --- Raum: A steigt ein, danach waehlt der Fahrer in seinem eigenen Bereich (render/lobby_seats.lua). B steigt dort aus.
  function S.lobby(now, open)
    if A.NAMEPAD.on then return end
    if not S.joined() then
      if open and (edge(PAD_A) or (B and B.MP.role == "search" and now >= S.askAt)) then join(now) end
      S.isNew = true
      return
    end
    if S.isNew then
      S.isNew = false
      if not A.PARTY.S then A.SEATS.showRoom() end
      return
    end
    if A.MP.menuQuitConfirm then return end
    if A.PARTY.teamsOn() then A.PARTY.TEAMSPAGE.guest(S, edgeL(), edgeR(), edge(UP), edge(DOWN), edge(PAD_A)) return end
    if not A.SEATS.on() then return end                -- sonst sieht er seinen Bereich gerade nicht
    local act = A.SEATS.input(S, edgeL(), edgeR(), edge(UP), edge(DOWN), edge(PAD_A), edge(BACK) or edge(PAD_B), edge(PAD_Y))
    if act == "leave" then
      S.leave()
      real.sfx.play("click")
    elseif act == "next" then A.MP.setLobbyStep(3) end              -- alle fertig: weiter darf jeder am Geraet des Gastgebers
  end

  --- Beide rechnen auf demselben Geraet: A uebernimmt den Stand des Sitzes direkt, statt ihm nachzugleiten
  local function mirror()
    local slot = B.MP.slot
    local src, dst = B.racers[slot], A.racers[slot]
    if not (src and dst and dst.isRemote and A.state == "race" and B.state == "race" and A.trackIdx == B.trackIdx) then return end
    if math.abs((src.z - dst.z + A.TRACK_LEN * 0.5) % A.TRACK_LEN - A.TRACK_LEN * 0.5) > 600 then dst.camCut = true end
    dst.z, dst.x, dst.speed, dst.relYaw, dst.steerVis = src.z, src.x, src.speed, src.relYaw or 0, src.steerVis or 0
    dst.lap, dst.mirrored = src.lap, true
    dst.route = src.route and A.ROUTES.list[src.route.id] or nil
    dst.netRxAt = real.game.time()
    dst.netHopZ, dst.netDrift = B.hopZ or 0, B.drifting
    dst.item, dst.rouletteTimer = src.item, src.rouletteTimer
    dst.padCharge, dst.padDir = B.drifting and math.max(0.02, B.driftCharge) or nil, B.driftDir
    dst.driftProof = B.ROUTES.driftProof()
    dst.netRpm, dst.netGear = B.engRpm, B.engGear
    local alt, _, air = B.PHYS.airReport(src)
    A.PHYS.takeAir(dst, alt, air)
  end

  function S.update(dt)
    if not B or B.MP.role == "none" then return end
    B.gasManual = A.gasManual
    B.MP.paused = false
    if B.state == "finish" and A.FUN.myVote and not B.FUN.myVote then asB(B.FUN.pick, A.FUN.myVote) end
    asB(updateB, dt)
    if S.joined() then mirror() end
  end

  return S
end

function DUO.wrap(A)
  if not (net and net.open) then return end
  local real = { game = game, net = net, gfx = gfx, r3d = r3d, sfx = sfx, imu = imu, input = input }
  local initA, updateA, drawA = on_init, on_update, on_draw
  local readPad = input.pad2
  local inboxA, seats, byIp = {}, {}, {}

  -- A: Pakete an die eigenen Sitze bleiben im Speicher, alles andere geht ins WLAN
  local netA = setmetatable({
    send = function(ip, port, msg)
      if byIp[ip] then table.insert(byIp[ip].inbox, msg) return true end
      return real.net.send(ip, port, msg)
    end,
    recv = function()
      if inboxA[1] then local m = table.remove(inboxA, 1) return m[1], m[2], A.MP.PORT end
      return real.net.recv()
    end,
  }, { __index = real.net })

  local function restore() game, net, gfx, r3d, sfx, imu, input = real.game, netA, real.gfx, real.r3d, real.sfx, real.imu, real.input end

  local function toHost(seat, msg)
    if A.MP.role == "host" then inboxA[#inboxA + 1] = { msg, seat.ip }
    elseif A.MP.role == "client" and A.MP.hostIp ~= "" then A.SEATNET.sendAs(seat.no, A.MP.hostIp, A.MP.PORT, msg) end
  end
  function A.SEATNET.onSeat(no, msg) if seats[no] then table.insert(seats[no].inbox, msg) end end

  for no = 1, DUO.MAX do
    seats[no] = newSeat(A, no, real, restore, toHost)
    byIp[seats[no].ip] = seats[no]
  end
  net = netA

  --- Laufendes Spiel des Sitzes auf Platz slot, nil = sitzt nicht an diesem Geraet.
  function A.seatGame(slot)
    for _, s in ipairs(seats) do if s.joined() and s.game.MP.slot == slot then return s.game end end
  end

  --- Alle weiteren Fahrer an diesem Geraet, jeder mit no, game und run(fn): fuehrt fn in seinem Spiel aus
  function A.extraSeats()
    local out = {}
    for _, s in ipairs(seats) do if s.joined() then out[#out + 1] = s end end
    return out
  end

  function A.localSlots()
    local out = { A.MP.localSlot() }
    for _, s in ipairs(seats) do if s.joined() and (A.PARTY.S or A.racers[s.game.MP.slot]) then out[#out + 1] = s.game.MP.slot end end
    return out
  end

  --- Darf gerade jemand einsteigen? Im Raum, in den Einstellungen der Party und zwischen ihren Spielen.
  local function isOpen()
    local S = A.PARTY.S
    return A.state == "mp_lobby" or (A.state == "party" and (not S or S.phase ~= "game"))
  end

  function on_init() initA() end

  function on_update(dt)
    local inRoom = A.MP.role == "host" or A.MP.role == "client"
    for no, s in ipairs(seats) do
      s.prev, s.bits = s.bits, readPad(no)
      if inRoom and (A.state == "mp_lobby" or A.state == "party") then s.lobby(real.game.time(), isOpen()) elseif not inRoom then s.leave() end
    end
    updateA(dt)
    for _, s in ipairs(seats) do s.update(dt) end
  end

  function on_draw()
    local more, waiting = 0, 0
    for _, s in ipairs(seats) do
      if s.joined() then more = more + 1 elseif s.present() then waiting = waiting + 1 end
    end
    A.pad2Waiting = waiting > 0
    A.pad2Hint = waiting > 0 and "Weiterer Controller: A drücken und mitspielen"
      or more > 0 and "Jeder in seinem Feld:  hoch/runter Zeile   ·   links/rechts ändern   ·   A auswählen   ·   B zurück"
      or "Mehr Controller? Eine Taste drücken"
    drawA()
  end
end

return DUO
