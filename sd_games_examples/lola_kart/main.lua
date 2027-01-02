-- Lola-Kart 3D · Modular Entry Point (Tab5 / RG353V / Android)
local G = game.load_module("core/state.lua")
game.load_module("data/config.lua")(G)
game.load_module("data/drivers.lua")(G)
game.load_module("data/track8_schnurrstueble_data.lua")(G)
game.load_module("data/track9_catgp_data.lua")(G)
game.load_module("data/track10_traum_data.lua")(G)
game.load_module("data/track11_tierarzt_data.lua")(G)
game.load_module("data/track12_strand_data.lua")(G)
game.load_module("data/track13_burg_data.lua")(G)
game.load_module("data/track14_tempel_data.lua")(G)
game.load_module("data/track15_freibad_data.lua")(G)
game.load_module("data/track16_miaukyo_data.lua")(G)
game.load_module("core/progress.lua")(G)
game.load_module("core/loader.lua")(G)
game.load_module("core/mods.lua")(G)
game.load_module("core/tune.lua")(G)
game.load_module("render/kart_mods.lua")(G)
game.load_module("core/garage.lua")(G)
game.load_module("core/outfit.lua")(G)
game.load_module("core/pads.lua")(G)                 -- vor allem, was input.* liest
game.load_module("core/input.lua")(G)
game.load_module("core/names.lua")(G)
game.load_module("core/seatnet.lua")(G)
game.load_module("core/routes.lua")(G)
game.load_module("core/events.lua")(G)
game.load_module("core/free_drive.lua")(G)
game.load_module("core/verge.lua")(G)
game.load_module("core/meadow.lua")(G)              -- freie Wiese (Strecke 9)
game.load_module("core/splash.lua")(G)
game.load_module("core/obstacles.lua")(G)
game.load_module("core/ai.lua")(G)
game.load_module("core/quack.lua")(G)
game.load_module("core/beach_items.lua")(G)
game.load_module("core/lasso.lua")(G)
game.load_module("core/shoot_off.lua")(G)
game.load_module("core/physics.lua")(G)
game.load_module("core/finish.lua")(G)
game.load_module("core/glide.lua")(G)
game.load_module("core/mp.lua")(G)
game.load_module("core/settings.lua")(G)            -- vor allen Modulen, die dort Zeilen eintragen
game.load_module("core/flow.lua")(G)
game.load_module("core/tv_sound.lua")(G)
game.load_module("core/kick.lua")(G)
game.load_module("core/fun.lua")(G)
game.load_module("core/couple.lua")(G)
game.load_module("core/wear.lua")(G)
game.load_module("core/spin.lua")(G)
game.load_module("core/weather.lua")(G)
game.load_module("core/hints.lua")(G)
game.load_module("core/dev_shot.lua")(G)
game.load_module("tracks/track_classic.lua")(G)
game.load_module("tracks/classic_life.lua")(G)
game.load_module("tracks/track5_zoomies.lua")(G)
game.load_module("tracks/track6_ausflug.lua")(G)
game.load_module("tracks/track7_supermarkt.lua")(G)
game.load_module("tracks/track8_schnurrstueble.lua")(G)
game.load_module("tracks/track9_catgp.lua")(G)
game.load_module("tracks/track10_traum.lua")(G)
game.load_module("tracks/track11_tierarzt.lua")(G)
game.load_module("tracks/track12_strand.lua")(G)
game.load_module("tracks/track13_burg.lua")(G)
game.load_module("render/liquids.lua")(G)
game.load_module("render/gpu.lua")(G)
game.load_module("render/surfaces.lua")(G)
game.load_module("render/night_lights.lua")(G)
game.load_module("render/atmosphere.lua")(G)
game.load_module("render/gpu_light.lua")(G)         -- nach Himmel und Lampen, es hoert ihnen zu
game.load_module("render/kit.lua")(G)
game.load_module("render/kart_anim.lua")(G)
game.load_module("render/drift_fx.lua")(G)
game.load_module("render/gpu_particles.lua")(G)
game.load_module("render/signs.lua")(G)
game.load_module("render/landing.lua")(G)
game.load_module("render/kart_show.lua")(G)
game.load_module("render/name_editor.lua")(G)
game.load_module("render/pad_page.lua")(G)
game.load_module("render/lobby_seats.lua")(G)
game.load_module("render/flow_figure.lua")(G)
game.load_module("render/track_picker.lua")(G)
game.load_module("render/flow_game.lua")(G)
game.load_module("render/menu.lua")(G)
game.load_module("render/lobby.lua")(G)
game.load_module("render/overlays.lua")(G)
game.load_module("render/race_hud.lua")(G)
game.load_module("render/split_hud.lua")(G)
game.load_module("render/split_who.lua")(G)
game.load_module("render/renderer2d.lua")(G)
game.load_module("render/models3d.lua")(G)
game.load_module("render/models3d_critters.lua")(G)
game.load_module("render/models3d_beach.lua")(G)
game.load_module("render/models3d_castle.lua")(G)
game.load_module("render/models3d_tempel.lua")(G)
game.load_module("render/models3d_freibad.lua")(G)
game.load_module("render/models3d_miaukyo.lua")(G)
game.load_module("render/folk.lua")(G)
game.load_module("render/shapes3d.lua")(G)
if G.FOLK.capable then        -- auf dem Tab5 bleiben die Bauplaene weg, sie kosten nur Speicher
  for _, name in ipairs({ "folk_cats", "folk_beach", "folk_home", "folk_fest", "folk_castle", "folk_tempel", "folk_freibad", "folk_miaukyo" }) do game.load_module("render/" .. name .. ".lua")(G) end
end
game.load_module("render/kart3d.lua")(G)
game.load_module("render/renderer3d.lua")(G)
game.load_module("render/repair.lua")(G)
game.load_module("render/ui.lua")(G)
game.load_module("core/track_info.lua")(G)
game.load_module("render/track_info.lua")(G)

local C, MP, PHYS = G.C, G.MP, G.PHYS

function on_init()
  -- Zufall je Programmstart anders: Startzaehler plus Uhr (os.time gibt es auf dem Tab5 nicht)
  local boots = (game.load_kv("bootcnt", 0) + 1) % 30000
  game.save_kv("bootcnt", boots)
  math.randomseed(boots * 7919 + math.floor((game.time() * 1000) % 7919))
  G.initColors()
  G.hasImu = imu.available()

  G.gameMode   = (game.load_kv("mode", 1) == 2) and "single" or "gp"
  G.trackIdx   = G.clamp(game.load_kv("track", 1), 1, #G.TRACKS)
  G.GARAGE.renumber()
  G.selDriver  = G.clamp(game.load_kv("drv", 1), 1, #G.DRIVERS)
  G.speedTier  = G.clamp(game.load_kv("tier", 1), 1, #G.SPEED_TIERS)
  G.aiDiff     = G.clamp(game.load_kv("aidiff", 2), 1, #G.AI_DIFFS)
  G.lapMode    = game.load_kv("laps", 0)
  if G.lapMode ~= 0 then G.lapMode = G.clamp(G.lapMode, G.MIN_LAPS, G.MAX_LAPS) end
  G.OBST.load()
  G.WEAR.load()
  G.SPIN.load()
  G.SIGNS.load()
  G.WEATHER.load()
  G.gasManual  = (game.load_kv("gasman", 1) ~= 0)
  G.IN.loadTab5()
  G.FREE.load()
  G.assistOn   = (game.load_kv("assist3", 0) ~= 0)
  G.imuOn      = G.hasImu and (game.load_kv("imu", 0) ~= 0) or false
  G.sharpFilter = (game.load_kv("filter_smooth", 0) == 0)
  G.engVolIdx   = G.clamp(game.load_kv("eng_vol", 3), 1, 4)
  G.bgmVolIdx   = G.clamp(game.load_kv("bgm_vol", 3), 1, 4)
  G.sfxVolIdx   = G.clamp(game.load_kv("sfx_vol", 3), 1, 4)
  MP.applyAudioLevels()
  if gfx.set_filter then gfx.set_filter(not G.sharpFilter) end
  MP.maxResMode = (r3d and r3d.max_res and r3d.max_res()) or 6
  G.res3dMode  = G.clamp(game.load_kv("res3d", (MP.maxResMode >= 5) and 3 or 2), 1, MP.maxResMode)
  G.drsOn      = (game.load_kv("drs", 0) ~= 0)
  G.drsEffMode = G.res3dMode
  G.drsTimer   = 0
  G.drsHighTime = 0
  if r3d and r3d.set_res then r3d.set_res(G.res3dMode) end
  -- Pipelining (Tab5): Kern 0 zeichnet Bild N, waehrend Lua schon Bild N+1 rechnet.
  -- Fest aktiviert, wenn verfuegbar (auf Android nicht vorhanden).
  G.pipeAvail  = (r3d and r3d.set_pipeline) ~= nil
  G.M3.init()
  G.K3D.init()
  G.GPU.init()
  G.SURF.init()
  G.TRAIL.init()
  G.PARTS.init()
  if G.K3LOOK then G.K3LOOK.rows() end
  G.ATMO.init()
  if G.LIGHT.init then G.LIGHT.init() end
  G.pipeOn     = G.pipeAvail and (r3d.set_pipeline(true) ~= false) or false

  G.selGpCup   = G.clamp(game.load_kv("gpcup", 1), 1, #G.GP_CUPS)
  G.loadCustomGp()
  if G.PROG and G.PROG.load then G.PROG.load() end
  for tr = 1, #G.TRACKS do
    G.bestTenths[tr] = G.bestTenths[tr] or { 0, 0, 0 }
    for t = 1, 3 do
      G.bestTenths[tr][t] = game.load_kv("best_" .. tr .. "_" .. t, 0)
    end
  end
  for c = 1, #G.GP_CUPS do
    G.gpBestPts[c]   = { 0, 0, 0 }
    G.gpBestMedal[c] = { 0, 0, 0 }
    for t = 1, 3 do
      G.gpBestPts[c][t]   = game.load_kv("gb" .. c .. "_" .. t, 0)
      G.gpBestMedal[c][t] = game.load_kv("gm" .. c .. "_" .. t, 0)
    end
  end

  -- On-Demand Sprite Loader: nur leichte Front-Thumbnails (9 Slots) + aktiver Spieler vorladen!
  for i, d in ipairs(G.DRIVERS) do
    G.sprDrvThumb[i] = gfx.load_sprite("sprites/drv_" .. d.id .. "_front.png")
  end
  G.prepareMenuSprites()

  G.sprTree      = gfx.load_sprite("sprites/tree.png")
  G.sprTires     = gfx.load_sprite("sprites/tires.png")
  G.sprBox       = gfx.load_sprite("sprites/itembox.png")
  G.sprFlag      = gfx.load_sprite("sprites/flag.png")
  G.sprBush      = gfx.load_sprite("sprites/bush.png")
  G.sprTrophy    = gfx.load_sprite("sprites/trophy_gold.png")
  G.sprGoldTreat = gfx.load_sprite("sprites/prop_gold_treat.png")

  G.KIT.load()
  G.NAMES.load()
  G.sprEmotes = {
    star  = gfx.load_sprite("sprites/emote_star.png"),
    alert = gfx.load_sprite("sprites/emote_alert.png"),
    dizzy = gfx.load_sprite("sprites/emote_dizzy.png"),
    cheer = gfx.load_sprite("sprites/emote_cheer.png"),
  }

  G.buildTrack()
  G.state = "menu"
  MP.setMenuStep(1)
  if G.playBgmTheme then G.playBgmTheme("menu", true) else sfx.bgm(false) end
  if G.DEVSHOT and G.DEVSHOT.tryAutoStart then G.DEVSHOT.tryAutoStart() end
end

local function canPause() return G.state == "race" or G.state == "countdown" or G.state == "intro" end

local function setPaused(on)
  MP.paused = on; MP.overlayPage = "root"; MP.pauseFocus = 1; MP.resetMenuNav(0.12)
  if on and sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
  G.menuTouchDown = true; G.touchCooldown = 0.2
end

--- Fragt die App, wenn sie im Hintergrund liegt: Darf das Spiel anhalten? Nicht, solange andere Geraete mitspielen.
--- Wer allein faehrt, findet beim Zurueckkommen das Pausenmenue vor.
function on_background()
  if MP.hasCompany() then return false end
  if canPause() and not MP.paused and not G.FIN.active and MP.stopsTime() then setPaused(true) end
  return true
end

-- Zustandswechsel ins Protokoll: damit lassen sich Ladezeit und Rennstart beim Messen genau ablesen
local loggedState
local function logState()
  if G.state == loggedState then return end
  loggedState = G.state
  print("Zustand " .. tostring(loggedState))
end

function on_update(dt)
  logState()
  if G.touchCooldown > 0 then G.touchCooldown = math.max(0, G.touchCooldown - dt) end
  local touches = input.touches()
  G.IN.pollFrame(touches)

  local confirm  = input.confirm_pressed or input.jump_pressed
  local rawConf  = confirm()
  local rawBack  = (input.back_pressed and input.back_pressed()) or false
  local rawStart = (input.start_pressed and input.start_pressed()) or false
  local confEdge  = rawConf and not MP.prevConf
  local backEdge  = rawBack and not MP.prevBack
  local startEdge = rawStart and not MP.prevStart
  MP.prevConf  = rawConf
  MP.prevBack  = rawBack
  MP.prevStart = rawStart

  MP.pollNet(dt)
  G.LOADER.pump()
  if G.state == "race" and not G.LIGHT.watchSpeed(dt) and not G.SURF.watchSpeed(dt) and not G.ATMO.watchSpeed(dt) then G.M3.watchSpeed(dt) end   -- erst Licht, dann Effekte sparen, dann Wetter, dann Sichtweite

  if G.state == "dev_shot" and G.DEVSHOT then
    G.DEVSHOT.update(dt, touches, confEdge, backEdge, startEdge)
    return
  end

  if G.NAMEPAD.on then
    G.NAMEPAD.update(dt, touches, confEdge, backEdge)
    return
  end

  if G.state == "mp_lobby" then
    if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
    if startEdge then
      if MP.customCupOpen then
        MP.customCupOpen = false; MP.resetMenuNav(0.12)
      elseif MP.menuQuitConfirm then
        MP.menuQuitConfirm = false; MP.overlayPage = "root"; MP.resetMenuNav(0.12)
      else
        MP.openOptionsOverlay()
      end
      G.menuTouchDown = true; G.touchCooldown = 0.2
      sfx.play("click"); return
    end
    if MP.customCupOpen then
      MP.updateCustomCupEditor(dt, touches, confEdge, backEdge)
      return
    end
    if MP.menuQuitConfirm then
      MP.updateMenuSystemOverlay(dt, touches, confEdge, backEdge)
      return
    end
    MP.updateLobby(dt, touches, confEdge, backEdge)
    return
  end

  if G.state == "menu" then
    if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
    if startEdge then
      if MP.customCupOpen then
        MP.customCupOpen = false; MP.resetMenuNav(0.12)
      elseif MP.menuQuitConfirm then
        MP.menuQuitConfirm = false; MP.overlayPage = "root"; MP.resetMenuNav(0.12)
      else
        MP.openOptionsOverlay()
      end
      G.menuTouchDown = true; G.touchCooldown = 0.2
      sfx.play("click"); return
    end
    if MP.progOpen then
      MP.updateProgressModal(dt, touches, confEdge, backEdge)
      return
    end
    if MP.customCupOpen then
      MP.updateCustomCupEditor(dt, touches, confEdge, backEdge)
      return
    end
    if MP.menuQuitConfirm then
      MP.updateMenuSystemOverlay(dt, touches, confEdge, backEdge)
      return
    end

    if #touches > 0 and not G.menuTouchDown and G.touchCooldown <= 0 then
      G.menuTouchDown = true; G.touchCooldown = 0.05
      G.MENU.touch(touches[1].x, touches[1].y)
      return
    elseif #touches == 0 then
      G.menuTouchDown = false
    end

    if MP.hasPad or G.inSource == "keyboard" or confEdge or backEdge or input.left() or input.right() or input.up() or input.down() then
      G.MENU.pad(dt, confEdge, backEdge)
    end
    return
  end

  if G.state == "garage" then
    G.state = "menu"; MP.setMenuStep(3)
    return
  end

  if G.state == "finish" or G.state == "gp_standings" or G.state == "podium" then
    if sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end
    if startEdge then sfx.play("click"); MP.returnToMainMenu(); return end
    for _, cf in ipairs(G.confetti) do
      cf.y = cf.y + cf.vy * dt
      cf.x = cf.x + (cf.vx + math.sin(game.time() * 3.5 + (cf.ph or 0)) * 18) * dt
      if cf.y > G.H then cf.y = -6; cf.x = math.random(40, G.W - 40) end
    end
    if G.state == "finish" then
      G.FUN.updateVotes(dt)
      if G.state ~= "finish" then return end   -- alle haben gewaehlt, das naechste Rennen laeuft schon
    end
    local mvL, mvR = MP.pollMenuNav(dt)
    local nBtn = (G.state == "finish") and #G.FUN.BTN or 2
    local nf = G.clamp(MP.endFocus + (mvR and 1 or 0) - (mvL and 1 or 0), 1, nBtn)
    if nf ~= MP.endFocus then MP.endFocus = nf; sfx.play("click") end
    if (#touches > 0 and not G.menuTouchDown and G.touchCooldown <= 0) or confEdge or backEdge then
      local tx, ty = -1, -1
      if #touches > 0 then
        G.menuTouchDown = true; G.touchCooldown = 0.2; tx, ty = touches[1].x, touches[1].y
      elseif confEdge then
        local pick = (MP.endFocus == 2) and 2 or 1
        if G.state == "gp_standings" then tx, ty = (pick == 1) and 240 or 440, 280
        else tx, ty = (pick == 1) and 240 or 400, 308 end
      elseif backEdge then
        if G.state == "gp_standings" then tx, ty = 440, 280
        else tx, ty = 400, 308 end
      end

      if G.state == "finish" then
        local btn = (confEdge and MP.endFocus) or (backEdge and G.FUN.MENU) or G.FUN.buttonAt(tx, ty)
        if btn and not G.FUN.pick(btn) then
          MP.resetToSingle(); G.LOADER.finish(); G.refreshKartSlot(1, G.selKart, G.selKartCol, G.MODS.code(G.selDriver))
          G.state = "menu"; MP.setMenuStep(G.menuStep or 1); game.set_hud("Cup oder Strecke & Fahrer waehlen"); return
        end
      elseif G.state == "gp_standings" then
        if tx >= 130 and tx <= 370 and ty >= 260 and ty <= 302 then
          sfx.play("click")
          local nRaces = G.getActiveGpCount()
          if MP.active then
            if MP.role == "host" then
              if G.gpRaceIdx < nRaces then
                G.gpRaceIdx = G.gpRaceIdx + 1
                G.trackIdx = (G.gpTrackList and G.gpTrackList[G.gpRaceIdx]) or G.gpRaceIdx
                MP.hostStartRace(false)
              else
                MP.sendGpSync("podium"); G.UI.enterPodium()
              end
            end
          elseif G.gpRaceIdx < nRaces then
            G.gpRaceIdx = G.gpRaceIdx + 1
            G.trackIdx = (G.gpTrackList and G.gpTrackList[G.gpRaceIdx]) or G.gpRaceIdx
            PHYS.startRace()
          else
            G.UI.enterPodium()
          end
          return
        elseif tx >= 386 and tx <= 510 and ty >= 260 and ty <= 302 then
          sfx.play("click"); G.gpActive = false; MP.resetToSingle(); G.state = "menu"; MP.setMenuStep(1); game.set_hud("Cup oder Strecke & Fahrer waehlen"); return
        end
      else
        if tx >= 164 and tx <= 312 and ty >= 294 and ty <= 326 then
          sfx.play("click")
          if G.devPreview then
            if G.devPreviewMode == "cheer" then
              MP.launchDevCelebration("cheer")
            else
              G.pickCeremonySigns(G.gpOrder)
              G.ceremonyStartAt = game.time()
              G.spawnConfetti()
              G.spawnFireworks()
              sfx.play("boo")
            end
          elseif MP.active then
            if MP.role == "host" then MP.hostStartRace(true) end
          else
            PHYS.startGrandPrix()
          end
          return
        elseif tx >= 328 and tx <= 476 and ty >= 294 and ty <= 326 then
          sfx.play("click"); G.devPreview = false; G.gpActive = false; MP.resetToSingle(); G.state = "menu"; MP.setMenuStep(1); game.set_hud("Cup oder Strecke & Fahrer waehlen"); return
        end
      end
    elseif #touches == 0 then G.menuTouchDown = false end
    return
  end

  -- Im Ziel: Das Kart rollt allein weiter, die Tasten bedienen nur noch das Abschluss-Overlay
  if G.state == "race" and G.FIN.active then
    if G.FIN.update(dt, touches, confEdge, backEdge, startEdge) then return end
    startEdge = false
  end

  if backEdge and not MP.hasPad and not MP.paused then startEdge = true end      -- Zurueck-Geste am Handy; in der Pause geht sie eine Seite zurueck
  if canPause() and startEdge then
    setPaused(not MP.paused)
    sfx.play("click")
  end

  if canPause() and MP.paused then
    local act = MP.updatePauseMenu(dt, touches, confEdge, backEdge)
    if act == "restart" or act == "menu" or act == "exit" then return end
    if MP.stopsTime() then return end
    G.inLeft, G.inRight, G.inBrake, G.inDrift, G.inItem = false, false, false, false, false
    G.inDriftEdge, G.inDriftRelEdge, G.inItemEdge = false, false, false
  end

  if G.state == "intro" then
    if G.isSplit(G.splitViews()) then                     -- hier sucht jeder sein Bild, Tasten kuerzen das nicht ab
      touches, confEdge, G.inItemEdge, G.inDriftEdge = nil, false, false, false
    end
    PHYS.updateIntro(dt, touches, confEdge)
    G.ANIM.update(dt)
    if G.K3LOOK then G.K3LOOK.step(dt) end
    return
  end

  if G.state == "countdown" then
    PHYS.updateCountdown(dt)
    G.ANIM.update(dt)
    if G.K3LOOK then G.K3LOOK.step(dt) end
    return
  end

  if G.state == "race" then
    G.R3H.lastDt = dt
    local nSteps = math.max(1, math.min(6, math.ceil(dt / 0.050)))   -- Zwischenschritte ab 20 FPS abwaerts
    local subDt  = dt / nSteps
    for s = 1, nSteps do
      if G.state ~= "race" then break end
      G.raceTime = G.raceTime + subDt + MP.raceClockStep(subDt)
      PHYS.updateRace(subDt, s == 1)
      if s == 1 then
        G.inDriftEdge = false
        G.inDriftRelEdge = false
        G.inItemEdge = false
      end
    end
    G.ANIM.update(dt)
    G.TRAIL.update(dt)
    G.PARTS.update(dt)
    if G.K3LOOK then G.K3LOOK.step(dt) end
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
    -- Kopfzeile nur bei Platz- oder Rundenwechsel neu schreiben (die Zeit laeuft im Spielbild mit):
    -- jedes Neuzeichnen kostet auf dem Tab5 spuerbar Zeit
    local hudKey = pl and (pl.rank * 100 + G.clamp(pl.lap, 1, G.TOTAL_LAPS))
    if pl and hudKey ~= G.lastHudTick then
      G.lastHudTick = hudKey
      if G.gpActive then
        game.set_hud(string.format("%s %d/%d · %s · %d. Pl · Rd %d/%d",
          G.gpCupName or "Cup", G.gpRaceIdx, G.getActiveGpCount(), G.TRACKS[G.trackIdx].short, pl.rank, G.clamp(pl.lap, 1, G.TOTAL_LAPS), G.TOTAL_LAPS))
      else
        game.set_hud(string.format("%s · %d. Pl · Rd %d/%d",
          G.TRACKS[G.trackIdx].short, pl.rank, G.clamp(pl.lap, 1, G.TOTAL_LAPS), G.TOTAL_LAPS))
      end
    end
  end
end

-- Reine Menuebilder: das Tab5 zeichnet sie gesammelt mit beiden Kernen (siehe gfx.begin_ui)
local UI_STATES = { menu = true, mp_lobby = true, garage = true, finish = true, gp_standings = true, podium = true }

--- Plaetze aller Menschen, wenn der Gastgeber sie in einem geteilten Bild zeigt, sonst leer.
function G.hostViews()
  local views, tv = {}, G.tvParty or { on = G.tvSplitOn, max = 4 }        -- tvParty: Vorgaben der Pfotenparty
  if not (G.tvSplitAvail and MP.active and MP.role == "host" and tv.on) then return views end
  for i, r in ipairs(G.racers) do
    if (r.isPlayer or r.isRemote) and #views < tv.max then views[#views + 1] = i end
  end
  return views
end

--- Plaetze, deren Bild gerade nebeneinander zu sehen sein soll; siehe G.isSplit.
-- Der Gastgeber zeigt am Fernseher alle Menschen. Jedes andere Geraet zeigt nur, wer an ihm selbst spielt.
local function splitViews()
  if not G.tvSplitAvail or MP.paused or G.INFO.on or not (G.state == "race" or G.state == "countdown" or G.state == "intro") then return {} end
  local views = {}
  local test = G.tvSplitDevIdx or 1                     -- Werkstatt: 2 oder 4 Fenster zum Ausprobieren
  if test >= 2 then
    for i = 1, math.min(test == 2 and 2 or 4, #G.racers) do views[i] = i end
    return views
  end
  if not MP.active then return views end
  views = G.hostViews()
  return #views > 0 and views or G.phoneViews()
end

G.splitViews = splitViews

--- Braucht es dafuer das geteilte Bild? Nicht, wenn nur der erste Spieler dieses Geraets zu sehen ist.
function G.isSplit(views) return #views >= 2 or #views == 1 and views[1] ~= MP.localSlot() end

--- Laeuft das Bild gerade absichtlich mit 30 Bildern? Schalter "Gleichmäßig 30 Bilder", nur im geteilten Bild.
function G.isCalm() return G.calm30 and game.frame_cap ~= nil and G.isSplit(splitViews()) end
--- Ab welcher Bilddauer gilt das Rennen als zu langsam? fps = Grenze ohne diesen Schalter
function G.slowDt(fps) return 1 / (G.isCalm() and 27 or fps) end

--- Plaetze der Spieler an diesem Geraet; core/duo.lua ergaenzt die weiteren Controller.
function G.localSlots() return { MP.localSlot() } end
--- Weitere Spieler an diesem Geraet: { no, game, run }, ebenfalls aus core/duo.lua
function G.extraSeats() return {} end
--- Davon der, der mit Touch und Neigung spielt; nil = keiner oder der erste Spieler
function G.fingerSeat() return nil end
--- Wen zeigt das eigene Bild? Alle hier, ausser der Fernseher zeigt sie schon
function G.phoneViews() return G.localSlots() end
--- Nur mit weiteren Spielern: einen entfernen (Adresse), den ersten durch den naechsten ersetzen
function G.dropSeat() return false end
function G.moveUp() return nil end
--- Kann das Handy selbst als weiterer Spieler dazukommen?
function G.canJoinTouch() return false end
--- Knoepfe des Touch-Spielers ueber dem geteilten Bild
function G.drawFinger() end

--- Das Bild gehoert allein dem Touch-Spieler, der nicht der erste an diesem Geraet ist: Er bekommt die gewohnte Anzeige.
local function drawAlone(slot)
  local p = G.fingerSeat()
  if not p or p.game.MP.slot ~= slot then return false end
  G.soloView = slot
  p.game.RACEHUD.draw(p.game.racers[slot], game.time())
  return true
end

local function drawSplit(views)
  local cells = G.SPLITHUD.layout(#views, G.tvSplitSide)
  local w, h = G.SPLITHUD.outputSize(G.res3dMode)
  if #views == 1 then w = math.max(w, h * G.W // G.H // 8 * 8) end      -- die gewohnte Anzeige braucht die ganze Breite, auch auf 16:9
  if not gfx.split_begin(cells, w, h) then return false end
  G.inSplit = true
  G.splitCams = G.splitCams or {}
  for cell, slot in ipairs(views) do
    G.splitCams[cell] = G.splitCams[cell] or {}
    G.splitW, G.splitH = cells[cell][3] * G.H * w / h, cells[cell][4] * G.H      -- Groesse dieses Fensters
    if G.use3d then G.R3D.drawWorld3DForRacer(G.racers[slot], G.splitCams[cell], true, slot)
    else G.R2D.drawWorld2DForRacer(G.racers[slot], true, slot) end
    gfx.split_capture(cell)
  end
  local width = gfx.split_end()
  G.inSplit = false
  if #views == 1 and drawAlone(views[1]) then return true end
  G.SPLITHUD.frame(views, cells, width)
  G.SPLITWHO.draw(views, cells, width)
  G.drawFinger()
  return true
end

function on_draw()
  G.soloView = nil
  local views = splitViews()
  if game.frame_cap then game.frame_cap(G.isCalm() and 30 or 0) end
  if gfx.begin_ui and UI_STATES[G.state] then gfx.begin_ui(0) end
  if G.NAMEPAD.on and G.state ~= "party" then
    G.NAMEPAD.draw()
  elseif G.state == "menu" then
    G.MENU.draw()
    if MP.progOpen then G.OVERLAY.tasks()
    elseif MP.customCupOpen then G.OVERLAY.cupEditor()
    elseif MP.menuQuitConfirm then G.OVERLAY.options(false) end
  elseif G.state == "mp_lobby" then
    G.LOBBY.draw()
    if MP.customCupOpen then G.OVERLAY.cupEditor()
    elseif MP.menuQuitConfirm then G.OVERLAY.options(false) end
  elseif G.state == "garage" then
    G.MENU.draw()
  elseif G.state == "finish" then
    G.UI.drawFinish()
  elseif G.state == "gp_standings" then
    G.UI.drawGpStandings()
  elseif G.state == "podium" then
    G.UI.drawPodium()
  elseif G.state == "dev_shot" and G.DEVSHOT then
    G.DEVSHOT.draw()
  elseif G.INFO.drawStill() then
    -- Tab5: Streckentafel ueber einem Standbild
  elseif G.isSplit(views) and drawSplit(views) then
    -- steht schon alles
  elseif G.FUN.drawWatch(game.time()) then
    if MP.paused then G.OVERLAY.options(true) end
  elseif G.use3d then
    G.R3D.drawWorld3D()
    if MP.paused then G.OVERLAY.options(true) end
  else
    G.R2D.drawWorld()
    if MP.paused then G.OVERLAY.options(true) end
  end
  G.OVERLAY.toast(game.time())
  G.IN.drawOffer()
end

-- Pfotenparty: haengt sich um on_init/on_update/on_draw, ruht ausserhalb der Party
game.load_module("party/init.lua")(G)

-- Zweiter Controller am selben Geraet faehrt als eigener Mitspieler mit (nur wo es input.pad2 gibt)
if input.pad2 then game.load_module("core/duo.lua").wrap(G) end
