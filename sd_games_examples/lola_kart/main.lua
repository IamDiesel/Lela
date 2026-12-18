-- Lola-Kart 3D · Modular Entry Point (Tab5 / RG353V / Android)
local G = game.load_module("core/state.lua")
game.load_module("data/config.lua")(G)
game.load_module("data/drivers.lua")(G)
game.load_module("data/track8_jaegerstueble_data.lua")(G)
game.load_module("core/input.lua")(G)
game.load_module("core/ai.lua")(G)
game.load_module("core/physics.lua")(G)
game.load_module("core/mp.lua")(G)
game.load_module("tracks/track_classic.lua")(G)
game.load_module("tracks/track5_zoomies.lua")(G)
game.load_module("tracks/track6_ausflug.lua")(G)
game.load_module("tracks/track7_supermarkt.lua")(G)
game.load_module("tracks/track8_jaegerstueble.lua")(G)
game.load_module("render/renderer2d.lua")(G)
game.load_module("render/renderer3d.lua")(G)
game.load_module("render/ui.lua")(G)

local C, MP, PHYS = G.C, G.MP, G.PHYS

function on_init()
  math.randomseed(12345)
  G.initColors()
  G.hasImu = imu.available()

  G.gameMode   = (game.load_kv("mode", 1) == 2) and "single" or "gp"
  G.trackIdx   = G.clamp(game.load_kv("track", 1), 1, #G.TRACKS)
  G.selDriver  = G.clamp(game.load_kv("drv", 1), 1, #G.DRIVERS)
  G.selKart    = G.clamp(game.load_kv("kart", 1), 1, #G.KARTS)
  G.selKartCol = G.clamp(game.load_kv("kcol", 2), 1, #G.KART_COLORS)
  G.speedTier  = G.clamp(game.load_kv("tier", 1), 1, #G.SPEED_TIERS)
  G.aiDiff     = G.clamp(game.load_kv("aidiff", 2), 1, #G.AI_DIFFS)
  G.assistOn   = (game.load_kv("assist3", 0) ~= 0)
  G.imuOn      = G.hasImu and (game.load_kv("imu", 0) ~= 0) or false
  G.sharpFilter = (game.load_kv("filter_smooth", 0) == 0)
  if gfx.set_filter then gfx.set_filter(not G.sharpFilter) end
  MP.maxResMode = (r3d and r3d.max_res and r3d.max_res()) or 6
  G.res3dMode  = G.clamp(game.load_kv("res3d", (MP.maxResMode >= 5) and 3 or 2), 1, MP.maxResMode)
  G.drsOn      = (game.load_kv("drs", 0) ~= 0)
  G.drsEffMode = G.res3dMode
  G.drsTimer   = 0
  G.drsHighTime = 0
  if r3d and r3d.set_res then r3d.set_res(G.res3dMode) end
  -- Pipelining (Tab5): Kern 0 zeichnet Bild N, waehrend Lua schon Bild N+1 rechnet.
  -- Nur verfuegbar, wenn die Engine r3d.set_pipeline anbietet (nicht in der Android-Version).
  G.pipeAvail  = (r3d and r3d.set_pipeline) ~= nil
  G.pipeOn     = G.pipeAvail and (game.load_kv("pipe", G.PIPE_DEFAULT) ~= 0) or false
  if G.pipeAvail then G.pipeOn = r3d.set_pipeline(G.pipeOn) end

  for tr = 1, #G.TRACKS do
    G.bestTenths[tr] = G.bestTenths[tr] or { 0, 0, 0 }
    for t = 1, 3 do
      G.bestTenths[tr][t] = game.load_kv("best_" .. tr .. "_" .. t, 0)
    end
  end
  for t = 1, 3 do
    G.gpBestPts[t]   = game.load_kv("gp_best_" .. t, 0)
    G.gpBestMedal[t] = game.load_kv("gp_medal_" .. t, 0)
  end

  for i, d in ipairs(G.DRIVERS) do
    G.sprDrv[i]      = gfx.load_sprite("sprites/drv_" .. d.id .. ".png")
    G.sprDrvSoft[i]  = gfx.load_sprite("sprites/drv_" .. d.id .. "_soft.png")
    G.sprDrvTurn[i]  = gfx.load_sprite("sprites/drv_" .. d.id .. "_turn.png")
    G.sprDrvDrift[i] = gfx.load_sprite("sprites/drv_" .. d.id .. "_drift.png")
    G.sprDrvFront[i] = gfx.load_sprite("sprites/drv_" .. d.id .. "_front.png")
  end
  for k, kr in ipairs(G.KARTS) do
    G.sprBody[k]         = gfx.load_sprite("sprites/body_" .. kr.id .. ".png")
    G.sprBodySoft[k]     = gfx.load_sprite("sprites/body_" .. kr.id .. "_soft.png")
    G.sprBodyTurn[k]     = gfx.load_sprite("sprites/body_" .. kr.id .. "_turn.png")
    G.sprBodyDrift[k]    = gfx.load_sprite("sprites/body_" .. kr.id .. "_drift.png")
    G.sprBodyFront[k]    = gfx.load_sprite("sprites/body_" .. kr.id .. "_front.png")
    G.sprBodyLip[k]      = gfx.load_sprite("sprites/body_" .. kr.id .. "_lip.png")
    G.sprBodySoftLip[k]  = gfx.load_sprite("sprites/body_" .. kr.id .. "_soft_lip.png")
    G.sprBodyTurnLip[k]  = gfx.load_sprite("sprites/body_" .. kr.id .. "_turn_lip.png")
    G.sprBodyDriftLip[k] = gfx.load_sprite("sprites/body_" .. kr.id .. "_drift_lip.png")
    G.sprBodyFrontLip[k] = gfx.load_sprite("sprites/body_" .. kr.id .. "_front_lip.png")
  end
  G.refreshKartSlot(1, G.selKart, G.selKartCol)

  G.sprTree   = gfx.load_sprite("sprites/tree.png")
  G.sprTires  = gfx.load_sprite("sprites/tires.png")
  G.sprBox    = gfx.load_sprite("sprites/itembox.png")
  G.sprFlag   = gfx.load_sprite("sprites/flag.png")
  G.sprBush   = gfx.load_sprite("sprites/bush.png")
  G.sprTrophy = gfx.load_sprite("sprites/trophy_gold.png")

  G.sprItems = {
    horn   = gfx.load_sprite("sprites/item_horn.png"),
    shield = gfx.load_sprite("sprites/item_shield.png"),
  }
  G.sprEmotes = {
    star  = gfx.load_sprite("sprites/emote_star.png"),
    alert = gfx.load_sprite("sprites/emote_alert.png"),
    dizzy = gfx.load_sprite("sprites/emote_dizzy.png"),
    cheer = gfx.load_sprite("sprites/emote_cheer.png"),
  }

  G.buildTrack()
  G.state = "menu"
  MP.setMenuStep(1)
  sfx.bgm(false)
end

function on_update(dt)
  if G.touchCooldown > 0 then G.touchCooldown = math.max(0, G.touchCooldown - dt) end
  local touches = input.touches()
  G.IN.pollFrame(touches)

  local rawConf  = (input.confirm_pressed and input.confirm_pressed()) or input.jump_pressed()
  local rawBack  = (input.back_pressed and input.back_pressed()) or false
  local rawStart = (input.start_pressed and input.start_pressed()) or false
  local confEdge  = rawConf and not MP.prevConf
  local backEdge  = rawBack and not MP.prevBack
  local startEdge = rawStart and not MP.prevStart
  MP.prevConf  = rawConf
  MP.prevBack  = rawBack
  MP.prevStart = rawStart

  MP.pollNet(dt)

  if G.state == "mp_lobby" then
    if startEdge then sfx.play("click"); MP.returnToMainMenu(); return end
    MP.updateLobby(dt, touches, confEdge, backEdge)
    return
  end

  if G.state == "menu" then
    if startEdge then
      MP.menuQuitConfirm = not MP.menuQuitConfirm
      MP.pauseFocus = 1; MP.pauseNavCd = 0.18
      G.menuTouchDown = true; G.touchCooldown = 0.2
      sfx.play("click"); return
    end
    if MP.menuQuitConfirm then
      MP.updateMenuSystemOverlay(dt, touches, confEdge, backEdge)
      return
    end

    if #touches > 0 and not G.menuTouchDown and G.touchCooldown <= 0 then
      G.menuTouchDown = true; G.touchCooldown = 0.16
      MP.handleMenuTouch(touches[1].x, touches[1].y)
      return
    elseif #touches == 0 then
      G.menuTouchDown = false
    end

    if MP.hasPad or G.inSource == "keyboard" or confEdge or backEdge or input.left() or input.right() or input.up() or input.down() then
      MP.handleMenuPad(dt, confEdge, backEdge)
    end
    return
  end

  if G.state == "garage" then
    G.state = "menu"; MP.setMenuStep(3)
    return
  end

  if G.state == "finish" or G.state == "gp_standings" or G.state == "podium" then
    if startEdge then sfx.play("click"); MP.returnToMainMenu(); return end
    for _, cf in ipairs(G.confetti) do
      cf.y = cf.y + cf.vy * dt; cf.x = cf.x + cf.vx * dt
      if cf.y > G.H then cf.y = -6; cf.x = math.random(40, G.W - 40) end
    end
    if (#touches > 0 and not G.menuTouchDown and G.touchCooldown <= 0) or confEdge or backEdge then
      local tx, ty = -1, -1
      if #touches > 0 then
        G.menuTouchDown = true; G.touchCooldown = 0.2; tx, ty = touches[1].x, touches[1].y
      elseif confEdge then
        tx, ty = (G.state == "podium") and 220 or 200, (G.state == "finish") and 235 or ((G.state == "gp_standings") and 280 or 310)
      elseif backEdge then
        tx, ty = 420, (G.state == "finish") and 235 or ((G.state == "gp_standings") and 280 or 310)
      end

      if G.state == "finish" then
        if tx >= 156 and tx <= 306 and ty >= 218 and ty <= 262 then
          sfx.play("click")
          if MP.active then if MP.role == "host" then MP.hostStartRace(false) end else PHYS.startRace() end
          return
        elseif tx >= 334 and tx <= 484 and ty >= 218 and ty <= 262 then
          sfx.play("click"); MP.resetToSingle(); G.refreshKartSlot(1, G.selKart, G.selKartCol)
          G.state = "menu"; game.set_hud("Cup oder Strecke & Fahrer waehlen"); return
        end
      elseif G.state == "gp_standings" then
        if tx >= 130 and tx <= 370 and ty >= 260 and ty <= 302 then
          sfx.play("click")
          if MP.active then
            if MP.role == "host" then
              if G.gpRaceIdx < #G.TRACKS then
                G.gpRaceIdx = G.gpRaceIdx + 1; G.trackIdx = G.gpRaceIdx; MP.hostStartRace(false)
              else
                MP.sendGpSync("podium"); G.UI.enterPodium()
              end
            end
          elseif G.gpRaceIdx < #G.TRACKS then
            G.gpRaceIdx = G.gpRaceIdx + 1; G.trackIdx = G.gpRaceIdx; PHYS.startRace()
          else
            G.UI.enterPodium()
          end
          return
        elseif tx >= 386 and tx <= 510 and ty >= 260 and ty <= 302 then
          sfx.play("click"); G.gpActive = false; MP.resetToSingle(); G.state = "menu"; game.set_hud("Cup oder Strecke & Fahrer waehlen"); return
        end
      else
        if tx >= 172 and tx <= 312 and ty >= 296 and ty <= 324 then
          sfx.play("click")
          if MP.active then if MP.role == "host" then MP.hostStartRace(true) end else PHYS.startGrandPrix() end
          return
        elseif tx >= 328 and tx <= 468 and ty >= 296 and ty <= 324 then
          sfx.play("click"); G.gpActive = false; MP.resetToSingle(); G.state = "menu"; game.set_hud("Cup oder Strecke & Fahrer waehlen"); return
        end
      end
    elseif #touches == 0 then G.menuTouchDown = false end
    return
  end

  if (G.state == "race" or G.state == "countdown") and startEdge then
    MP.paused = not MP.paused; MP.pauseFocus = 1; MP.pauseNavCd = 0.18
    G.menuTouchDown = true; G.touchCooldown = 0.2; sfx.play("click")
  end

  if (G.state == "race" or G.state == "countdown") and MP.paused then
    local act = MP.updatePauseMenu(dt, touches, confEdge, backEdge)
    if act == "restart" or act == "menu" or act == "exit" then return end
    if not MP.active then return end
    G.inLeft, G.inRight, G.inBrake, G.inDrift, G.inItem = false, false, false, false, false
    G.inDriftEdge, G.inDriftRelEdge, G.inItemEdge = false, false, false
  end

  if G.state == "countdown" then
    PHYS.updateCountdown(dt)
    return
  end

  if G.state == "race" then
    G.R3H.lastDt = dt
    local nSteps = math.max(1, math.min(6, math.ceil(dt / 0.045)))
    local subDt  = dt / nSteps
    for s = 1, nSteps do
      if G.state ~= "race" then break end
      G.raceTime = G.raceTime + subDt
      PHYS.updateRace(subDt, s == 1)
      if s == 1 then
        G.inDriftEdge = false
        G.inDriftRelEdge = false
        G.inItemEdge = false
      end
    end
    if G.drsOn and G.use3d and r3d and r3d.set_res then
      G.drsTimer = (G.drsTimer or 0) + dt
      if G.drsTimer >= 0.50 then
        G.drsTimer = 0
        local fps = (game.fps and game.fps()) or 30
        if fps > 1.0 then
          local downTbl = { [9]=8, [8]=6, [7]=6, [6]=5, [5]=3, [4]=3, [3]=3 }
          local upTbl   = { [3]=5, [4]=5, [5]=6, [6]=8, [7]=8, [8]=9 }
          if fps < 18.5 and G.drsEffMode > 3 then
            G.drsHighTime = 0
            local nxt = downTbl[G.drsEffMode] or 3
            if nxt < G.drsEffMode then G.drsEffMode = nxt; r3d.set_res(G.drsEffMode) end
          elseif fps > 27.0 and G.drsEffMode < G.res3dMode then
            G.drsHighTime = (G.drsHighTime or 0) + 0.50
            if G.drsHighTime >= 1.8 then
              G.drsHighTime = 0
              local nxt = math.min(G.res3dMode, upTbl[G.drsEffMode] or G.res3dMode)
              if nxt > G.drsEffMode then G.drsEffMode = nxt; r3d.set_res(G.drsEffMode) end
            end
          else
            G.drsHighTime = 0
          end
        end
      end
    end
    local pl = MP.localPlayer()
    local hudS = math.floor(G.raceTime * 2)
    if pl and (hudS ~= G.lastHudTick or pl.rank ~= G.lastHudRank) then
      G.lastHudTick = hudS; G.lastHudRank = pl.rank
      if G.gpActive then
        game.set_hud(string.format("Cup %d/%d · %s · %d. Pl · Rd %d/%d",
          G.gpRaceIdx, #G.TRACKS, G.TRACKS[G.trackIdx].short, pl.rank, math.min(pl.lap, G.TOTAL_LAPS), G.TOTAL_LAPS))
      else
        game.set_hud(string.format("%s · %d. Pl · Rd %d/%d · %s",
          G.TRACKS[G.trackIdx].short, pl.rank, math.min(pl.lap, G.TOTAL_LAPS), G.TOTAL_LAPS, G.fmtTime(G.raceTime)))
      end
    end
  end
end

function on_draw()
  if G.state == "menu" then
    G.UI.drawMenu()
    if MP.menuQuitConfirm then G.UI.drawMenuSystemOverlay() end
  elseif G.state == "mp_lobby" then
    G.UI.drawLobby()
  elseif G.state == "garage" then
    G.UI.drawGarage()
  elseif G.state == "finish" then
    G.UI.drawFinish()
  elseif G.state == "gp_standings" then
    G.UI.drawGpStandings()
  elseif G.state == "podium" then
    G.UI.drawPodium()
  elseif G.use3d then
    G.R3D.drawWorld3D()
    if MP.paused then G.UI.drawPauseOverlay() end
  else
    G.R2D.drawWorld()
    if MP.paused then G.UI.drawPauseOverlay() end
  end
end
