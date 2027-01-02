-- Lola-Kart 3D · Mehrere Fahrer an einem Geraet: Jeder weitere Controller faehrt als eigener Mitspieler
--
-- Auch das Handy selbst kann so ein weiterer Fahrer sein: Dann bekommt sein Sitz Touch und Neigung. Welcher das ist, weiss
-- core/pads.lua (PADS.touchDriver).
--
-- Je Controller laeuft das Spiel ein weiteres Mal unsichtbar mit. So ein Sitz (seat) meldet sich beim Raum an wie jedes
-- andere Geraet im WLAN. Ist dieses Geraet (A) selbst der Gastgeber, bleiben die Pakete im Speicher. Ist es einem Raum
-- beigetreten, gehen sie ueber seine Leitung mit (core/seatnet.lua). Gezeichnet wird nur A; die Bilder der Sitze zeigt
-- das geteilte Bild.
--
-- Aufruf ganz am Ende von main.lua: DUO.wrap(G). Braucht input.pad2(n) (Android-App).
local DUO = { MAX = 5 }
local PROFILES = game.load_module("core/profiles.lua")

local ROOM = "raum"                -- so sieht ein Sitz den Gastgeber

-- Bits von input.pad2(n), siehe MainActivity.java
local LEFT, RIGHT, UP, DOWN, BACK, PRESENT = 1 << 8, 1 << 9, 1 << 10, 1 << 11, 1 << 13, 1 << 14
local PAD_A, PAD_B, PAD_X, PAD_Y = 1, 2, 4, 8
-- Einsteigen geht mit jeder der vier Knopftasten: Bei Nintendo-Controllern meldet die mit A beschriftete Taste je nach
-- Handy B, und wer nur auf A hoert, laesst sie nie mitspielen.
local PAD_JOIN = PAD_A | PAD_B | PAD_X | PAD_Y
local REJOIN_PAUSE = 1.0           -- s nach dem Aussteigen, sonst holt ein zweiter Druck gleich wieder herein

-- Gibt es fuer einen Sitz wirklich nicht: Das Spiel fragt danach und laesst es dann weg
local MISSING = { set_pipeline = true, split_begin = true, begin_ui = true, engine_rival = true, engine = true, pad2 = true, pad_raw = true, app_menu = true }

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
  local S = { no = no, ip = "pad" .. no, inbox = {}, bits = 0, prev = 0, askAt = 0, freeAt = 0 }      -- freeAt: ab dann darf er (wieder) einsteigen
  local B, updateB
  local env = {}                   -- was der Sitz statt der echten Schnittstellen sieht

  local function held(mask) return S.bits & mask ~= 0 end
  local function edge(mask) return S.bits & mask ~= 0 and S.prev & mask == 0 end
  local function stick(b) return (b & PRESENT ~= 0) and ((b >> 15) & 0xFF) / 127.0 - 1.0 or 0 end
  local function axis() return stick(S.bits) end
  -- Links/rechts in Menues auch mit dem Joystick
  local function edgeL() return edge(LEFT) or (stick(S.bits) < -0.55 and stick(S.prev) >= -0.55) end
  local function edgeR() return edge(RIGHT) or (stick(S.bits) > 0.55 and stick(S.prev) <= 0.55) end

  --- Spielt hier jemand mit Touch und Neigung?
  function S.isTouch() return A.PADS.on and A.PADS.touchDriver() == no + 1 end
  --- Finger zaehlen fuer ihn beim Spielen und zwischen den Spielen einer Party, nicht in den Menues dieses Geraets
  local function touches()
    local open = A.MP.paused or A.MP.menuQuitConfirm or A.NAMEPAD.on
    if not S.isTouch() or open or not B or B.FIN.active or not (B.state == "race" or B.state == "countdown" or B.state == "party" or B.INFO.on) then return {} end
    return real.input.touches()
  end

  local function buildEnv()
    env.game = setmetatable({
      load_module = function(p) return real.game.load_module(string.rep("./", no) .. p) end,   -- laedt jedes Modul noch einmal
      load_kv = function(k, d) return real.rawGame.load_kv(PROFILES.key(no, k), d) end,
      save_kv = function(k, v) return real.rawGame.save_kv(PROFILES.key(no, k), v) end,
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
    env.imu = { available = function() return S.isTouch() and real.imu.available() end,
      read = function(...) if S.isTouch() then return real.imu.read(...) end return 0, 0, false end,
      calibrate = function(...) if S.isTouch() then return real.imu.calibrate(...) end end }
    -- Tasten nur im Rennen: Die Menues eines Sitzes sieht niemand
    local function on(mask) return function() return B ~= nil and racing(B) and held(mask) end end
    -- Mit core/pads.lua steht jede Aufgabe schon auf ihrem Bit, ohne gelten die Tasten selbst
    local drift, item, brake = 1 | 32 | 128, 4 | 16, 2
    if A.PADS.on then drift, item, brake = 32, 4, 2 end
    env.input = quiet({
      left = on(LEFT), right = on(RIGHT), up = on(UP), down = on(DOWN),
      brake = on(brake), drift = on(drift), item = on(item), jump = on(drift), action = on(item),
      -- Pfotenparty: Kartenwahl und Minispiele laufen auch ausserhalb des Rennens
      confirm_pressed = function() return B ~= nil and (B.state == "party" or (B.PARTY.on and B.state == "race")) and held(PAD_A) end,
      steer_axis = function() return (B and racing(B) and math.abs(axis()) > 0.12) and axis() or 0 end,
      pad = function() return (B and racing(B)) and (S.bits & 0xFF) or 0 end,
      has_gamepad = function() return not S.isTouch() end, source = function() return S.isTouch() and "touch" or "gamepad" end,
      touches = touches,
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
      B.TVSOUND.seat, B.isSeat = true, S
      B.sprItems, B.sprHeads, B.sprDrvThumb = A.sprItems, A.sprHeads, A.sprDrvThumb      -- seine Anzeige und seine Knoepfe malt A (drawFinger)
      B.phoneViews = function() return { B.MP.localSlot() } end
      B.PADS.keyFor = function(job) return A.PADS.keyFor(job, no + 1) end      -- Hinweise nennen die Tasten seines Controllers
      -- Warum er nicht hereinkommt ("Hier ist kein Platz mehr frei"), muss auf dem Bild von A stehen: Seins sieht niemand
      local notice = B.MP.notice
      B.MP.notice = function(...) if B.MP.role == "search" then A.MP.notice(...) else notice(...) end end
      B.selDriver = B.clamp(game.load_kv("drv", (A.selDriver + no - 1) % #A.DRIVERS + 1), 1, #A.DRIVERS)
      B.selKart, B.selKartCol = B.GARAGE.of(B.selDriver)
    end)
    on_init, on_update, on_draw, on_background = i, u, d, bg
    S.game, S.run = B, asB
  end

  function S.joined() return B ~= nil and B.MP.role == "client" end
  function S.present() return held(PRESENT) end

  --- Aussteigen. wait = so lange bleibt er gesperrt; silent = der Gastgeber weiss es schon
  function S.leave(wait, silent)
    if not B or B.MP.role == "none" then return end
    asB(function()
      if silent then B.MP.role = "none" end
      B.PARTY.stop(); B.MP.resetToSingle(); B.state = "menu"
    end)
    if S.isTouch() then A.PADS.release("touch") end
    S.inbox, S.kicked, S.freeAt = {}, nil, real.game.time() + (wait or REJOIN_PAUSE)
  end

  --- Das naechste Mal faehrt hier jemand mit anderen Angaben (core/profiles.lua): Sein Spiel liest sie neu ein. Neu laden
  -- laesst es sich nicht, game.load_module merkt sich jedes Modul.
  function S.forget(driver) if B then asB(PROFILES.reload, B, driver) end end

  --- Einsteigen: anklopfen, bis der Gastgeber einen Platz zuteilt.
  function S.join(now)
    if not B then load() end
    S.askAt, S.inbox = now + 1.0, {}
    asB(function()
      B.MP.resetToSingle(); B.MP.openNet()
      B.MP.role, B.state = "search", "mp_lobby"
      net.send(ROOM, B.MP.PORT, B.MP.joinPacket())
    end)
    A.tvSplitOn, A.tvSplitDevIdx = true, 1
  end

  --- Raum: Eine Taste laesst einsteigen, danach waehlt der Fahrer neben den anderen (core/flow.lua).
  function S.lobby(now, open)
    if A.NAMEPAD.on then
      if S.joined() then A.NAMEPAD.key(edgeL(), edgeR(), edge(UP), edge(DOWN), edge(PAD_A), edge(BACK) or edge(PAD_B)) end
      return
    end
    if not S.joined() then
      if open and ((edge(PAD_JOIN) and now >= S.freeAt) or (B and B.MP.role == "search" and now >= S.askAt)) then S.join(now) end
      if not open and S.isTouch() then A.PADS.release("touch") end      -- die Figurenwahl ist vorbei, bevor es klappte
      S.isNew = true
      return
    end
    if S.isNew then S.isNew = false return end         -- der Druck zum Einsteigen gilt nicht auch noch als "bereit"
    if A.MP.menuQuitConfirm then return end
    A.FLOW.input(S, edgeL(), edgeR(), edge(UP), edge(DOWN), edge(PAD_A), edge(BACK) or edge(PAD_B), edge(PAD_Y))
  end

  --- Beide rechnen auf demselben Geraet: A uebernimmt den Stand des Sitzes direkt, statt ihm nachzugleiten
  local function mirror()
    local slot = B.MP.slot
    local src, dst = B.racers[slot], A.racers[slot]
    if not (src and dst and dst.isRemote and A.state == "race" and B.state == "race" and A.trackIdx == B.trackIdx) then return end
    if not (src.field and dst.field) and math.abs((src.z - dst.z + A.TRACK_LEN * 0.5) % A.TRACK_LEN - A.TRACK_LEN * 0.5) > 600 then dst.camCut = true end
    dst.z, dst.x, dst.speed, dst.relYaw, dst.steerVis = src.z, src.x, src.speed, src.relYaw or 0, src.steerVis or 0
    dst.lap, dst.mirrored, dst.rev = src.lap, true, src.rev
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
    B.freeDrive = A.freeDrive
    B.assistOn = A.assistOn
    B.sharedPhone = #A.phoneViews() >= 2                -- mehrere Fenster auf dem Handy
    B.imuOn, B.hasImu = A.IN.tiltOn(), S.isTouch() and A.hasImu
    B.IN.zeroed = B.IN.zeroed or A.IN.zeroed
    B.MP.paused = false
    if B.state == "finish" and A.FUN.myVote and not B.FUN.myVote then asB(B.FUN.pick, A.FUN.myVote) end
    asB(updateB, dt)
    if S.kicked then S.leave(A.KICK.LOCK) return end
    if S.joined() then mirror() end
  end

  return S
end

function DUO.wrap(A)
  if not (net and net.open) then return end
  -- Der erste Spieler benutzt nach einem Tausch die Angaben eines anderen, siehe core/profiles.lua
  local rawGame = game
  game = setmetatable({
    load_kv = function(k, d) return rawGame.load_kv(PROFILES.key(0, k), d) end,
    save_kv = function(k, v) return rawGame.save_kv(PROFILES.key(0, k), v) end,
  }, { __index = rawGame })
  local real = { rawGame = rawGame, game = game, net = net, gfx = gfx, r3d = r3d, sfx = sfx, imu = imu, input = input }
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

  -- ===== Touch-Spieler neben Controllern =====

  function A.fingerSeat()
    for _, s in ipairs(seats) do if s.isTouch() and s.joined() then return s end end
  end

  --- Ein Platz fuer das Handy selbst: der erste, den kein Controller hat. nil = geht gerade nicht
  local function fingerPlace()
    if not A.PADS.on or not A.PADS.touchMay() or A.PADS.touchDriver() or A.MP.humanCount() >= 6 then return nil end
    for no, s in ipairs(seats) do if not s.joined() and not A.PADS.has(no + 1) then return s end end
  end
  function A.canJoinTouch() return fingerPlace() ~= nil end
  function A.joinTouch()
    local s = fingerPlace()
    if not s or real.game.time() < s.freeAt or not A.PADS.assign("touch", s.no + 1) then return end
    s.isNew = false
    s.join(real.game.time())
  end

  --- Spielt jemand mit Touch, bleibt sein Bild auf dem Handy. Die anderen schauen auf den Fernseher, wenn er sie zeigt.
  function A.phoneViews()
    local all, d = A.localSlots(), A.PADS.touchDriver()
    if not A.PADS.on or not d or #all < 2 then return all end
    local out = {}
    for _, slot in ipairs(all) do
      if A.PADS.driverOf(slot) == d or not A.TVSOUND.shows(slot) then out[#out + 1] = slot end
    end
    return out
  end

  --- Seine Knoepfe ueber dem geteilten Bild, an den gewohnten Stellen
  function A.drawFinger()
    local d, p = A.PADS.touchDriver(), A.fingerSeat()
    if not A.PADS.on or not (p or d == 1) then return end
    local g = p and p.game or A
    local pl = g.racers[g.MP.localSlot()]
    if not pl or pl.finished or g.FIN.active or g.state ~= "race" and g.state ~= "countdown" then return end
    local b = g.PARTY.on and g.PARTY.GATE.busy[g.MP.localSlot()]
    if b then g.PARTY.TOUCH.draw(b.run.def, b.run.st, 1, true) else g.RACEHUD.buttons(pl, true) end
  end

  -- ===== Spieler gehen =====

  --- Gastgeber: Spieler mit Adresse ip entfernen, wenn er an diesem Geraet sitzt.
  function A.dropSeat(ip)
    if not byIp[ip] then return false end
    byIp[ip].leave(A.KICK.LOCK)
    return true
  end

  --- Der erste Spieler dieses Geraets geht, der naechste rueckt nach: mit Name, Figur, Kart und Eingabe. nil = hier spielt sonst
  --- niemand, sonst das Paket fuer den Gastgeber. Beim Mitspieler behaelt er auch seinen Platz, der Gastgeber sitzt immer auf 1.
  function A.moveUp(wait)
    local s
    for _, x in ipairs(seats) do if x.joined() then s = x break end end
    if not s then return nil end
    local g, msg = s.game, "LKM|MOVE|" .. s.no
    local slot, ready, cursor, focus, team = g.MP.slot, g.MP.ready, g.FLOW.cursor, g.FLOW.focus, g.PARTY.teamPick
    A.PADS.moveUp(s.no + 1, wait or A.KICK.LOCK)
    s.leave(wait or A.KICK.LOCK, A.MP.role == "client")
    PROFILES.swap(0, s.no)
    local mine = A.selDriver
    PROFILES.reload(A, g.selDriver)                       -- die Figur, die er gerade hat, gespeichert oder nicht
    s.forget(mine)
    A.MP.ready, A.FLOW.cursor, A.FLOW.focus, A.PARTY.teamPick = ready, cursor, focus, team
    if A.MP.role == "client" then
      A.MP.slot = slot
      for _ = 1, 3 do real.net.send(A.MP.hostIp, A.MP.PORT, msg) end
    end
    A.MP.sendClientCfg()
    return msg
  end

  --- Nach dem Raum hat jeder wieder seine eigenen Angaben.
  local function restoreProfiles()
    if not PROFILES.reset() then return end
    for _, s in ipairs(seats) do s.forget() end
    PROFILES.reload(A)
  end

  --- Darf gerade jemand einsteigen? Bei der Figurenwahl im Raum und zwischen den Spielen einer Party.
  local function isOpen()
    local S = A.PARTY.S
    return A.FLOW.at(A.FLOW.FIG) or (A.state == "party" and S ~= nil and S.phase ~= "game")
  end

  function on_init() initA() end

  function on_update(dt)
    local inRoom = A.MP.role == "host" or A.MP.role == "client"
    A.PADS.poll()
    for no, s in ipairs(seats) do
      s.prev, s.bits = s.bits, readPad(no)
      if inRoom and (A.state == "mp_lobby" or A.state == "party") then s.lobby(real.game.time(), isOpen()) elseif not inRoom then s.leave() end
    end
    if not inRoom then restoreProfiles() end
    -- In der Party rechnet der Gastgeber alle Minispiele. Die Sitze kommen dann zuerst dran, sonst wirkt ihr Knopfdruck ein Bild
    -- spaeter als der des ersten Spielers. Im Rennen zuletzt: mirror() braucht den fertigen Stand.
    local first = A.state == "party" and A.MP.role == "host"
    if first then for _, s in ipairs(seats) do s.update(dt) end end
    updateA(dt)
    if not first then for _, s in ipairs(seats) do s.update(dt) end end
  end

  function on_draw()
    A.pad2Waiting = false                              -- ein weiterer Controller liegt bereit, aber niemand spielt damit
    for _, s in ipairs(seats) do if s.present() and not s.joined() then A.pad2Waiting = true end end
    drawA()
  end
end

return DUO
