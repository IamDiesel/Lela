-- Lola-Kart 3D · Freie Kamera & Screenshot-Modus (Interaktiv + Agent-Batch)
--
-- Aufruf:
--   1) Interaktiv: Optionen -> Info -> 3x Version -> ENTWICKLER -> KAMERA / SCREENSHOT-MODUS
--   2) Automatisch (Agent/Skript): optionale, gitignorierte Datei `dev_shots.lua`:
--        return {
--          autoStart = true,
--          res = 3,
--          distScale = 0,          -- 0 = unbegrenzt (kein maxDist-Culling), 3 = 3x, 1 = normal
--          idleAfterFrames = 6,
--          shots = {
--            { tag = "T5", tr = 5, cx = 236, cy = 86, cz = 248, lx = 110, ly = 38, lz = 52, fov = 258 },
--            { tag = "T7", tr = 7, seg = 18, back = 20, height = 11, side = 4, lookAhead = 28 },
--            { tag = "T1", tr = 1, is2d = true, camBack = 620, camH = 440 },
--          }
--        }
--      Deaktivieren durch `return {}` (oder Loeschen von `dev_shots.lua`).
return function(G)
  local C = G.C
  local atan, sqrt, sin, cos, max, floor = math.atan, math.sqrt, math.sin, math.cos, math.max, math.floor
  local clamp = G.clamp

  local DEV = {
    active = false,
    mode = "free", -- "free" | "batch"
    shots = {},
    idx = 0,
    tr = 1,
    curTrack = 0,
    bootFrames = 0,
    drawn = 0,
    idleAfterFrames = 6,
    pendingIdx = nil,
    pendingTrack = nil,
    pendingRebuild = false,
    touchDown = false,
    cd = 0,
    cfg = nil,
    customCfg = nil,
    saved = nil,
    -- Free-Cam state
    cx = 0, cy = 40, cz = 0, yaw = 0, pitch = -0.25, fov = 258,
    camX = 0, camZ = 0, camH = 440, camBack = 620,
    distMode = 3,    -- 1="1x", 2="3x", 3="MAX"
    speedMode = 2,   -- 1="FEIN", 2="NORM", 3="FLOTT"
    hudVisible = true,
    shotSeq = 0,
    toastTxt = "",
    toastUntil = 0,
    flashUntil = 0,
    cleanCapturePhase = 0,
    hideUntil = 0,
    dragActive = false,
    dragPrevX = 0,
    dragPrevY = 0,
    dragId = -1,
    origR3d = nil,
  }
  G.DEVSHOT = DEV

  local DIST_LABELS = { "1x", "3x", "MAX" }
  local DIST_MULT   = { 1.0, 3.0, 0.0 } -- 0 = unbegrenzt
  local SPD_LABELS  = { "FEIN", "NORM", "FLOTT" }
  local SPD_VALUES  = { 28.0, 75.0, 170.0 }
  local ROT_VALUES  = { 0.55, 1.25, 2.20 }
  local PITCH_MIN, PITCH_MAX = -1.48, 1.48 -- ca. +/-85 Grad

  -- Touch-Rectangles (logisch 640x332)
  local R_PREV   = { x = 6,   y = 6,   w = 24,  h = 24 }
  local R_TRLBL  = { x = 32,  y = 6,   w = 130, h = 24 }
  local R_NEXT   = { x = 164, y = 6,   w = 24,  h = 24 }
  local R_DIST   = { x = 194, y = 6,   w = 100, h = 24 }
  local R_HUD    = { x = 300, y = 6,   w = 52,  h = 24 }
  local R_PRESET = { x = 358, y = 6,   w = 70,  h = 24 }
  local R_FOTO   = { x = 434, y = 6,   w = 110, h = 24 }
  local R_EXIT   = { x = 550, y = 6,   w = 84,  h = 24 }

  -- Links: FLIEGEN + Hoehe/Tempo (x=10..194)
  local R_FWD    = { x = 52,  y = 192, w = 42,  h = 36 }
  local R_BACK   = { x = 52,  y = 276, w = 42,  h = 36 }
  local R_LEFT   = { x = 10,  y = 234, w = 42,  h = 36 }
  local R_RIGHT  = { x = 94,  y = 234, w = 42,  h = 36 }
  local R_UP     = { x = 144, y = 192, w = 50,  h = 36 }
  local R_SPEED  = { x = 144, y = 234, w = 50,  h = 36 }
  local R_DOWN   = { x = 144, y = 276, w = 50,  h = 36 }

  -- Rechts: BLICK / 4-Wege-Schwenk + Horizont-Reset (x=504..630)
  local R_LOOK_U = { x = 546, y = 192, w = 42,  h = 36 }
  local R_LOOK_D = { x = 546, y = 276, w = 42,  h = 36 }
  local R_LOOK_L = { x = 504, y = 234, w = 42,  h = 36 }
  local R_LOOK_R = { x = 588, y = 234, w = 42,  h = 36 }
  local R_LOOK_0 = { x = 546, y = 234, w = 42,  h = 36 }

  local dummyPlayer = {
    z = 0, x = 0, speed = 0, boostTimer = 0, starTimer = 0,
    draftTimer = 0, rank = 1, lap = 1, steerVis = 0, isPlayer = true,
  }

  local function inRect(r, tx, ty)
    return tx >= r.x and tx <= r.x + r.w and ty >= r.y and ty <= r.y + r.h
  end

  local function isTopBtn(tx, ty)
    return ty <= 34
  end

  local function isControlBtn(tx, ty)
    return inRect(R_FWD, tx, ty) or inRect(R_BACK, tx, ty)
        or inRect(R_LEFT, tx, ty) or inRect(R_RIGHT, tx, ty)
        or inRect(R_SPEED, tx, ty) or inRect(R_UP, tx, ty) or inRect(R_DOWN, tx, ty)
        or inRect(R_LOOK_U, tx, ty) or inRect(R_LOOK_D, tx, ty)
        or inRect(R_LOOK_L, tx, ty) or inRect(R_LOOK_R, tx, ty)
        or inRect(R_LOOK_0, tx, ty)
  end

  -- Fallback maxDist-Wrapper fuer aeltere Firmware ohne r3d.set_dist_scale
  local function scaleDist(d, mult)
    if mult <= 0 then return 0 end
    if not d or d <= 0 then return 0 end
    return d * mult
  end

  local function applyLuaFallbackWrappers(mult)
    if not r3d or r3d.set_dist_scale then return end
    if not DEV.origR3d then
      DEV.origR3d = {
        add_tri         = r3d.add_tri,
        add_quad        = r3d.add_quad,
        add_quad_tex    = r3d.add_quad_tex,
        add_quad_sprite = r3d.add_quad_sprite,
        add_box         = r3d.add_box,
        add_box_tex     = r3d.add_box_tex,
        add_prop        = r3d.add_prop,
      }
    end
    local o = DEV.origR3d
    if o.add_tri then
      r3d.add_tri = function(x1,y1,z1, x2,y2,z2, x3,y3,z3, col, maxD, flg, texId, u1,v1, u2,v2, u3,v3)
        local md = scaleDist(maxD, mult)
        if u1 ~= nil then return o.add_tri(x1,y1,z1, x2,y2,z2, x3,y3,z3, col, md, flg, texId, u1,v1, u2,v2, u3,v3)
        elseif texId ~= nil then return o.add_tri(x1,y1,z1, x2,y2,z2, x3,y3,z3, col, md, flg, texId)
        else return o.add_tri(x1,y1,z1, x2,y2,z2, x3,y3,z3, col, md, flg or 1) end
      end
    end
    if o.add_quad then
      r3d.add_quad = function(x1,y1,z1, x2,y2,z2, x3,y3,z3, x4,y4,z4, col, maxD, flg)
        return o.add_quad(x1,y1,z1, x2,y2,z2, x3,y3,z3, x4,y4,z4, col, scaleDist(maxD, mult), flg or 1)
      end
    end
    if o.add_quad_tex then
      r3d.add_quad_tex = function(x1,y1,z1, x2,y2,z2, x3,y3,z3, x4,y4,z4, col, maxD, flg, texId, us, vs)
        return o.add_quad_tex(x1,y1,z1, x2,y2,z2, x3,y3,z3, x4,y4,z4, col, scaleDist(maxD, mult), flg or 1, texId or 0, us or 1.0, vs or 1.0)
      end
    end
    if o.add_quad_sprite then
      r3d.add_quad_sprite = function(spr, x1,y1,z1, x2,y2,z2, x3,y3,z3, x4,y4,z4, maxD, flg)
        return o.add_quad_sprite(spr, x1,y1,z1, x2,y2,z2, x3,y3,z3, x4,y4,z4, scaleDist(maxD, mult), flg or 2)
      end
    end
    if o.add_box then
      r3d.add_box = function(x0,y0,z0, x1,y1,z1, cT,cX,cZ,cB, maxD, mask, flg)
        return o.add_box(x0,y0,z0, x1,y1,z1, cT,cX,cZ,cB, scaleDist(maxD, mult), mask or 63, flg or 0)
      end
    end
    if o.add_box_tex then
      r3d.add_box_tex = function(x0,y0,z0, x1,y1,z1, cT,cX,cZ,cB, maxD, mask, flg, tT,tS, uvS)
        return o.add_box_tex(x0,y0,z0, x1,y1,z1, cT,cX,cZ,cB, scaleDist(maxD, mult), mask or 63, flg or 0, tT or 0, tS or 0, uvS or 0.08)
      end
    end
    if o.add_prop then
      r3d.add_prop = function(spr, wx, wy, wz, h, maxD, flipX)
        return o.add_prop(spr, wx, wy, wz, h, scaleDist(maxD or 140, mult), flipX)
      end
    end
  end

  local function restoreLuaFallbackWrappers()
    if DEV.origR3d and r3d then
      for k, fn in pairs(DEV.origR3d) do r3d[k] = fn end
    end
    DEV.origR3d = nil
  end

  local function applyDistScale(mult)
    if r3d and r3d.set_dist_scale then
      r3d.set_dist_scale(mult)
    else
      applyLuaFallbackWrappers(mult)
    end
  end

  function DEV.defaultShots()
    local list = {}
    local nTr = (G.TRACKS and #G.TRACKS) or 10
    local presets = {
      [5]  = { tag = "T5",  tr = 5,  cx = 236, cy = 86, cz = 248, lx = 110, ly = 38, lz = 52,  fov = 258 },
      [6]  = { tag = "T6",  tr = 6,  cx = 230, cy = 48, cz = 255, lx = 125, ly = 8,  lz = 120, fov = 258 },
      [7]  = { tag = "T7",  tr = 7,  seg = 18, back = 20, height = 11, side = 4, lookAhead = 28, fov = 258 },
      [8]  = { tag = "T8",  tr = 8,  cx = 195, cy = 44, cz = 265, lx = 272, ly = 22, lz = 375, fov = 258 },
      [9]  = { tag = "T9",  tr = 9,  seg = 16, back = 22, height = 12, side = 5, lookAhead = 30, fov = 258 },
      [10] = { tag = "T10", tr = 10, seg = 10, back = 20, height = 12, side = 5, lookAhead = 26, fov = 258 },
    }
    for tr = 1, nTr do
      local tm = G.TRACKS[tr]
      if tm and type(tm.previewCam) == "table" then
        local s = {}
        for k, v in pairs(tm.previewCam) do s[k] = v end
        s.tr = s.tr or tr
        s.tag = s.tag or ("T" .. tr)
        list[#list + 1] = s
      elseif tr <= 4 then
        list[#list + 1] = { tag = "T" .. tr, tr = tr, is2d = true, camBack = 620, camH = 440, camX = 0 }
      elseif presets[tr] then
        list[#list + 1] = presets[tr]
      else
        list[#list + 1] = { tag = "T" .. tr, tr = tr, seg = 12, back = 20, height = 12, side = 4, lookAhead = 28, fov = 258 }
      end
    end
    return list
  end

  local function computeCameraFromShot(sh)
    if sh.is2d or not G.use3d then
      return {
        is2d = true,
        camBack = sh.camBack or 620,
        camH = sh.camH or 440,
        camX = sh.camX or 0,
        camZ = sh.camZ or 0,
      }
    end
    local cx, cy, cz, yaw, pitch
    if sh.seg ~= nil and G.evalTrack3D and G.SEG_LEN then
      local sIdx = clamp(sh.seg, 1, G.NUM_SEGS or 400)
      local px, py, pz, tx, _, tz, rx, rz = G.evalTrack3D((sIdx - 0.5) * G.SEG_LEN, 0)
      local back = sh.back or 20
      local side = sh.side or 0
      local h    = sh.height or 12
      local la   = sh.lookAhead or 28
      cx = px - tx * back + rx * side
      cy = py + h
      cz = pz - tz * back + rz * side
      local lx = px + tx * la
      local ly = py + (sh.lookY or 2)
      local lz = pz + tz * la
      local dx, dy, dz = lx - cx, ly - cy, lz - cz
      yaw = atan(dx, dz)
      pitch = atan(dy, max(1.0, sqrt(dx * dx + dz * dz)))
    else
      cx, cy, cz = sh.cx or 0, sh.cy or 40, sh.cz or 0
      if sh.lx ~= nil and sh.ly ~= nil and sh.lz ~= nil then
        local dx, dy, dz = sh.lx - cx, sh.ly - cy, sh.lz - cz
        yaw = atan(dx, dz)
        pitch = atan(dy, max(1.0, sqrt(dx * dx + dz * dz)))
      else
        yaw = sh.yaw or 0
        pitch = sh.pitch or -0.25
      end
    end
    return {
      is2d = false,
      cx = cx, cy = cy, cz = cz, yaw = yaw, pitch = pitch, fov = sh.fov or 258,
    }
  end

  local function findPresetForTrack(tr)
    local defaults = DEV.defaultShots()
    return defaults[tr] or { tag = "T" .. tr, tr = tr, is2d = (tr <= 4) }
  end

  local function applyPresetForTrack(tr)
    local sh = findPresetForTrack(tr)
    local cam = computeCameraFromShot(sh)
    if cam.is2d then
      DEV.camBack = cam.camBack
      DEV.camH = cam.camH
      DEV.camX = cam.camX
      DEV.camZ = cam.camZ
    else
      DEV.cx, DEV.cy, DEV.cz = cam.cx, cam.cy, cam.cz
      DEV.yaw, DEV.pitch, DEV.fov = cam.yaw, cam.pitch, cam.fov
    end
  end

  local function setHudStatus()
    local tm = G.TRACKS and G.TRACKS[DEV.tr]
    local short = (tm and tm.short) or ("T" .. tostring(DEV.tr))
    if DEV.mode == "batch" then
      local sh = DEV.shots[DEV.idx]
      local tag = (sh and sh.tag) or ("T" .. tostring(DEV.tr))
      local msg = string.format("SHOT %d/%d %s · %s", DEV.idx, #DEV.shots, tag, short)
      game.set_hud(msg)
      if print then print("[DEVSHOT] " .. msg) end
    else
      local dLbl = DIST_LABELS[DEV.distMode] or "MAX"
      game.set_hud(string.format("FREECAM · %s · SICHT %s", short, dLbl))
    end
  end

  local function loadTrackAndReset(tr, keepCam)
    local maxTr = (G.TRACKS and #G.TRACKS) or 1
    tr = clamp(tr, 1, maxTr)
    DEV.tr = tr
    if tr ~= DEV.curTrack or DEV.pendingRebuild then
      DEV.pendingRebuild = false
      DEV.curTrack = tr
      G.trackIdx = tr
      G.racers = {}
      G.yarns = {}
      G.traps = {}
      G.hornWaves = {}
      G.boxRespawn = {}
      applyDistScale(DIST_MULT[DEV.distMode] or 0.0)
      G.buildTrack()
    end
    if not keepCam then
      applyPresetForTrack(tr)
    end
    setHudStatus()
  end

  local function loadBatchShot(i)
    local count = #DEV.shots
    if count <= 0 then return end
    DEV.idx = ((i - 1) % count) + 1
    DEV.drawn = 0
    local sh = DEV.shots[DEV.idx]
    local maxTr = (G.TRACKS and #G.TRACKS) or 1
    local tr = clamp(sh.tr or 1, 1, maxTr)
    sh.tr = tr
    DEV.tr = tr
    local res = sh.res or (DEV.cfg and DEV.cfg.res) or 3
    if r3d and r3d.set_res and res then r3d.set_res(res) end
    applyDistScale((sh.distScale ~= nil) and sh.distScale or ((DEV.cfg and DEV.cfg.distScale ~= nil) and DEV.cfg.distScale or 0.0))
    if tr ~= DEV.curTrack then
      DEV.curTrack = tr
      G.trackIdx = tr
      G.racers = {}
      G.yarns = {}
      G.traps = {}
      G.hornWaves = {}
      G.boxRespawn = {}
      G.buildTrack()
    end
    local cam = computeCameraFromShot(sh)
    if cam.is2d then
      DEV.camBack, DEV.camH, DEV.camX, DEV.camZ = cam.camBack, cam.camH, cam.camX, cam.camZ
    else
      DEV.cx, DEV.cy, DEV.cz, DEV.yaw, DEV.pitch, DEV.fov = cam.cx, cam.cy, cam.cz, cam.yaw, cam.pitch, cam.fov
    end
    setHudStatus()
  end

  local function triggerFoto()
    local now = game.time()
    DEV.shotSeq = DEV.shotSeq + 1
    local fname = string.format("track%d_%02d.bmp", DEV.tr, DEV.shotSeq)
    if print then
      if G.use3d then
        print(string.format("[DEVSHOT_CAM] { tag = \"T%d\", tr = %d, cx = %.1f, cy = %.1f, cz = %.1f, yaw = %.3f, pitch = %.3f, fov = %.0f }",
          DEV.tr, DEV.tr, DEV.cx, DEV.cy, DEV.cz, DEV.yaw, DEV.pitch, DEV.fov))
      else
        print(string.format("[DEVSHOT_CAM] { tag = \"T%d\", tr = %d, is2d = true, camBack = %.0f, camH = %.0f, camX = %.2f, camZ = %.0f }",
          DEV.tr, DEV.tr, DEV.camBack, DEV.camH, DEV.camX, DEV.camZ))
      end
    end
    if gfx and gfx.save_screenshot then
      DEV.cleanCapturePhase = 1
      DEV.pendingFotoName = fname
    else
      DEV.hideUntil = now + 3.0
      DEV.toastTxt = "HUD 3s AUS (KOORD. IM LOG)"
      DEV.toastUntil = now + 4.4
      if sfx and sfx.play then sfx.play("click") end
    end
  end

  function DEV.start(cfg)
    if DEV.active then return end
    DEV.cfg = (type(cfg) == "table") and cfg or nil
    local isBatch = (DEV.cfg and DEV.cfg.autoStart == true and type(DEV.cfg.shots) == "table" and #DEV.cfg.shots > 0)
    DEV.mode = isBatch and "batch" or "free"
    DEV.shots = (DEV.cfg and type(DEV.cfg.shots) == "table" and #DEV.cfg.shots > 0)
      and DEV.cfg.shots
      or DEV.defaultShots()
    DEV.idleAfterFrames = (DEV.cfg and tonumber(DEV.cfg.idleAfterFrames)) or 6
    if DEV.idleAfterFrames < 2 then DEV.idleAfterFrames = 2 end

    DEV.saved = {
      res         = G.res3dMode or 3,
      camBack     = G.CAM_BACK,
      camH        = G.CAM_H,
      trackIdx    = G.trackIdx,
      localPlayer = G.MP and G.MP.localPlayer or nil,
      drawHud     = G.UI and G.UI.drawRaceHudOverlay or nil,
    }

    if G.UI then G.UI.drawRaceHudOverlay = function() end end
    if G.MP then G.MP.localPlayer = function() return dummyPlayer end end
    if sfx and sfx.bgm then sfx.bgm(false) end
    if sfx and sfx.engine then sfx.engine(1, 0, 0, 0, 0, 0, false) end

    DEV.active = true
    DEV.curTrack = G.trackIdx or 1
    DEV.tr = G.trackIdx or 1
    DEV.distMode = 3 -- Starte mit maximaler Sichtweite!
    DEV.speedMode = 2
    DEV.hudVisible = true
    DEV.idx = 0
    DEV.bootFrames = 0
    DEV.drawn = 0
    DEV.pendingIdx = nil
    DEV.pendingTrack = nil
    DEV.pendingRebuild = false
    DEV.cleanCapturePhase = 0
    DEV.hideUntil = 0
    DEV.toastUntil = 0
    DEV.flashUntil = 0
    DEV.dragActive = false
    DEV.touchDown = true
    DEV.cd = 0.25
    G.racers = {}
    G.state = "dev_shot"
    if G.MP and G.MP.resetMenuNav then G.MP.resetMenuNav(0.18) end
    game.set_hud(isBatch and "SHOT READY..." or "FREECAM READY...")
  end

  function DEV.stop()
    if not DEV.active then return end
    local sv = DEV.saved
    DEV.saved = nil
    DEV.active = false
    DEV.pendingIdx = nil
    DEV.pendingTrack = nil
    DEV.dragActive = false

    -- Sichtweite immer sauber zuruecksetzen fuer normale Rennen!
    if r3d and r3d.set_dist_scale then
      r3d.set_dist_scale(1.0)
    end
    restoreLuaFallbackWrappers()

    if sv then
      if sv.camBack ~= nil then G.CAM_BACK = sv.camBack end
      if sv.camH ~= nil then G.CAM_H = sv.camH end
      if sv.trackIdx ~= nil then G.trackIdx = sv.trackIdx end
      if G.MP and sv.localPlayer then G.MP.localPlayer = sv.localPlayer end
      if G.UI and sv.drawHud then G.UI.drawRaceHudOverlay = sv.drawHud end
      if r3d and r3d.set_res then r3d.set_res(sv.res or G.res3dMode or 3) end
    end

    G.state = "menu"
    if G.MP and G.MP.setMenuStep then
      G.MP.setMenuStep(G.menuStep or 1)
    end
    G.menuTouchDown = true
    G.touchCooldown = 0.22
    if sfx and sfx.play then sfx.play("click") end
  end

  function DEV.tryAutoStart()
    local ok, cfg = pcall(game.load_module, "dev_shots.lua")
    if ok and type(cfg) == "table" and type(cfg.shots) == "table" and #cfg.shots > 0 then
      DEV.customCfg = cfg
      if cfg.autoStart == true then
        DEV.start(cfg)
        return true
      end
    end
    return false
  end

  local function updateBatch(dt, touches, confEdge, backEdge, startEdge)
    if DEV.bootFrames < 2 then
      DEV.bootFrames = DEV.bootFrames + 1
      if DEV.bootFrames == 2 then loadBatchShot(1) end
      return
    end
    if DEV.pendingIdx ~= nil then
      local target = DEV.pendingIdx
      DEV.pendingIdx = nil
      loadBatchShot(target)
      return
    end
    if DEV.cd > 0 then DEV.cd = max(0, DEV.cd - dt) end
    if backEdge or startEdge then DEV.stop(); return end

    if touches and #touches > 0 and not DEV.touchDown and DEV.cd <= 0 then
      DEV.touchDown = true
      DEV.cd = 0.30
      local tx, ty = touches[1].x, touches[1].y
      if tx < 96 and ty < 64 then DEV.stop()
      elseif tx < G.W * 0.5 then DEV.pendingIdx = DEV.idx - 1
      else DEV.pendingIdx = DEV.idx + 1 end
      return
    elseif (not touches) or #touches == 0 then
      DEV.touchDown = false
    end

    local mvL, mvR = false, false
    if G.MP and G.MP.pollMenuNav then mvL, mvR = G.MP.pollMenuNav(dt) end
    if confEdge or mvR then DEV.pendingIdx = DEV.idx + 1
    elseif mvL then DEV.pendingIdx = DEV.idx - 1 end
  end

  local function updateFree(dt, touches, confEdge, backEdge, startEdge)
    local now = game.time()
    if DEV.bootFrames < 2 then
      DEV.bootFrames = DEV.bootFrames + 1
      if DEV.bootFrames == 2 then
        applyDistScale(DIST_MULT[DEV.distMode] or 0.0)
        loadTrackAndReset(DEV.tr, false)
        DEV.idx = 1
      end
      return
    end
    if DEV.pendingTrack ~= nil then
      local t = DEV.pendingTrack
      DEV.pendingTrack = nil
      loadTrackAndReset(t, false)
      return
    end
    if DEV.pendingRebuild then
      loadTrackAndReset(DEV.tr, true)
      return
    end

    if DEV.cd > 0 then DEV.cd = max(0, DEV.cd - dt) end
    if backEdge or startEdge then DEV.stop(); return end
    if confEdge and DEV.cleanCapturePhase == 0 then
      triggerFoto()
      return
    end

    local heldFwd, heldBack, heldLeft, heldRight, heldUp, heldDown = false, false, false, false, false, false
    local heldLookU, heldLookD, heldLookL, heldLookR = false, false, false, false
    local anyTouch = (touches and #touches > 0)
    local dragPt = nil

    -- Wenn HUD versteckt ist: einmal tippen bringt HUD sofort zurueck
    if not DEV.hudVisible then
      if anyTouch and not DEV.touchDown and DEV.cd <= 0 then
        DEV.touchDown = true
        DEV.cd = 0.25
        DEV.hudVisible = true
        return
      elseif not anyTouch then
        DEV.touchDown = false
      end
    end

    if anyTouch and DEV.hudVisible and now >= DEV.hideUntil then
      for ti = 1, #touches do
        local p = touches[ti]
        local tx, ty = p.x, p.y
        if inRect(R_FWD, tx, ty) then heldFwd = true
        elseif inRect(R_BACK, tx, ty) then heldBack = true
        elseif inRect(R_LEFT, tx, ty) then heldLeft = true
        elseif inRect(R_RIGHT, tx, ty) then heldRight = true
        elseif inRect(R_UP, tx, ty) then heldUp = true
        elseif inRect(R_DOWN, tx, ty) then heldDown = true
        elseif inRect(R_LOOK_U, tx, ty) then heldLookU = true
        elseif inRect(R_LOOK_D, tx, ty) then heldLookD = true
        elseif inRect(R_LOOK_L, tx, ty) then heldLookL = true
        elseif inRect(R_LOOK_R, tx, ty) then heldLookR = true
        elseif isTopBtn(tx, ty) or inRect(R_SPEED, tx, ty) or inRect(R_LOOK_0, tx, ty) then
          if not DEV.touchDown and DEV.cd <= 0 then
            DEV.touchDown = true
            DEV.cd = 0.22
            if inRect(R_PREV, tx, ty) then
              local nTr = (G.TRACKS and #G.TRACKS) or 10
              DEV.pendingTrack = ((DEV.tr - 2) % nTr) + 1
              if sfx and sfx.play then sfx.play("click") end
            elseif inRect(R_NEXT, tx, ty) or inRect(R_TRLBL, tx, ty) then
              local nTr = (G.TRACKS and #G.TRACKS) or 10
              DEV.pendingTrack = (DEV.tr % nTr) + 1
              if sfx and sfx.play then sfx.play("click") end
            elseif inRect(R_DIST, tx, ty) then
              DEV.distMode = (DEV.distMode % 3) + 1
              applyDistScale(DIST_MULT[DEV.distMode] or 0.0)
              if not (r3d and r3d.set_dist_scale) and G.use3d then
                DEV.pendingRebuild = true
              end
              DEV.toastTxt = "SICHTWEITE: " .. (DIST_LABELS[DEV.distMode] or "MAX")
              DEV.toastUntil = now + 1.4
              setHudStatus()
              if sfx and sfx.play then sfx.play("click") end
            elseif inRect(R_HUD, tx, ty) then
              DEV.hudVisible = false
              DEV.cd = 0.28
              if sfx and sfx.play then sfx.play("click") end
            elseif inRect(R_PRESET, tx, ty) then
              applyPresetForTrack(DEV.tr)
              DEV.toastTxt = "KAMERA ZURUECKGESETZT"
              DEV.toastUntil = now + 1.2
              if sfx and sfx.play then sfx.play("click") end
            elseif inRect(R_FOTO, tx, ty) then
              triggerFoto()
            elseif inRect(R_EXIT, tx, ty) then
              DEV.stop()
              return
            elseif inRect(R_SPEED, tx, ty) then
              DEV.speedMode = (DEV.speedMode % 3) + 1
              DEV.toastTxt = "TEMPO: " .. (SPD_LABELS[DEV.speedMode] or "NORM")
              DEV.toastUntil = now + 1.1
              if sfx and sfx.play then sfx.play("click") end
            elseif inRect(R_LOOK_0, tx, ty) then
              DEV.pitch = 0.0
              DEV.toastTxt = "HORIZONT: 0"
              DEV.toastUntil = now + 0.9
              if sfx and sfx.play then sfx.play("click") end
            end
          end
        else
          -- Offene Bildflaeche -> Kamera drehen per Drag!
          dragPt = p
        end
      end
    end

    if not anyTouch then
      DEV.touchDown = false
      DEV.dragActive = false
    elseif dragPt then
      if not DEV.dragActive then
        DEV.dragActive = true
        DEV.dragPrevX = dragPt.x
        DEV.dragPrevY = dragPt.y
      else
        local dx = dragPt.x - DEV.dragPrevX
        local dy = dragPt.y - DEV.dragPrevY
        DEV.dragPrevX = dragPt.x
        DEV.dragPrevY = dragPt.y
        if G.use3d then
          DEV.yaw = DEV.yaw + dx * 0.0085
          DEV.pitch = clamp(DEV.pitch - dy * 0.0075, PITCH_MIN, PITCH_MAX)
        else
          DEV.camX = clamp(DEV.camX - dx * 0.004, -1.5, 1.5)
          DEV.camH = clamp(DEV.camH + dy * 1.6, 160, 760)
        end
      end
    else
      DEV.dragActive = false
    end

    -- Gamepad / Tastatur-Steuerung (RG353P / Controller)
    local rotMode = input.drift and input.drift()
    if rotMode then
      if input.left() then heldLookL = true end
      if input.right() then heldLookR = true end
      if input.up() then heldLookU = true end
      if input.down() then heldLookD = true end
    else
      if input.up() then heldFwd = true end
      if input.down() then heldBack = true end
      if input.left() then heldLeft = true end
      if input.right() then heldRight = true end
    end
    if input.brake and input.brake() then heldDown = true end
    if input.jump and input.jump() then heldUp = true end

    local spd = SPD_VALUES[DEV.speedMode] or 75.0
    local rot = (ROT_VALUES[DEV.speedMode] or 1.25) * dt
    if G.use3d then
      if heldLookL then DEV.yaw = DEV.yaw - rot end
      if heldLookR then DEV.yaw = DEV.yaw + rot end
      if heldLookU then DEV.pitch = clamp(DEV.pitch + rot * 0.85, PITCH_MIN, PITCH_MAX) end
      if heldLookD then DEV.pitch = clamp(DEV.pitch - rot * 0.85, PITCH_MIN, PITCH_MAX) end
      local fx, fz = sin(DEV.yaw), cos(DEV.yaw)
      local rx, rz = cos(DEV.yaw), -sin(DEV.yaw)
      local move = spd * dt
      if heldFwd   then DEV.cx = DEV.cx + fx * move; DEV.cz = DEV.cz + fz * move end
      if heldBack  then DEV.cx = DEV.cx - fx * move; DEV.cz = DEV.cz - fz * move end
      if heldRight then DEV.cx = DEV.cx + rx * move; DEV.cz = DEV.cz + rz * move end
      if heldLeft  then DEV.cx = DEV.cx - rx * move; DEV.cz = DEV.cz - rz * move end
      if heldUp    then DEV.cy = DEV.cy + move * 0.72 end
      if heldDown  then DEV.cy = DEV.cy - move * 0.72 end
    else
      local tLen = G.TRACK_LEN or (400 * 135)
      if heldFwd   then DEV.camZ = (DEV.camZ + 1200 * dt) % tLen end
      if heldBack  then DEV.camZ = (DEV.camZ - 1200 * dt + tLen) % tLen end
      if heldRight or heldLookR then DEV.camX = clamp(DEV.camX + 1.4 * dt, -1.5, 1.5) end
      if heldLeft or heldLookL then DEV.camX = clamp(DEV.camX - 1.4 * dt, -1.5, 1.5) end
      if heldUp or heldLookU then DEV.camH = clamp(DEV.camH + 260 * dt, 160, 760) end
      if heldDown or heldLookD then DEV.camH = clamp(DEV.camH - 260 * dt, 160, 760) end
    end
  end

  function DEV.update(dt, touches, confEdge, backEdge, startEdge)
    if DEV.mode == "batch" then
      updateBatch(dt, touches, confEdge, backEdge, startEdge)
    else
      updateFree(dt, touches, confEdge, backEdge, startEdge)
    end
  end

  local function drawBtn(r, lbl, fill, rim, txtCol, alp)
    gfx.rect_alpha(r.x, r.y, r.w, r.h, fill, alp or 175)
    gfx.rect(r.x, r.y, r.w, 1, rim)
    gfx.rect(r.x, r.y + r.h - 1, r.w, 1, rim)
    gfx.rect(r.x, r.y, 1, r.h, rim)
    gfx.rect(r.x + r.w - 1, r.y, 1, r.h, rim)
    local tw = gfx.text_width(lbl, 1)
    gfx.text(r.x + floor((r.w - tw) * 0.5), r.y + floor((r.h - 7) * 0.5), lbl, txtCol or C.white, 1)
  end

  local function drawFreeHud(now)
    local tm = G.TRACKS and G.TRACKS[DEV.tr]
    local nm = (tm and tm.short) or ("T" .. tostring(DEV.tr))
    local trTxt = string.format("%d/%d %s", DEV.tr, (G.TRACKS and #G.TRACKS) or 10, nm)
    if #trTxt > 16 then trTxt = string.sub(trTxt, 1, 15) .. "." end

    drawBtn(R_PREV,   "<", C.padDark, C.border, C.white, 190)
    drawBtn(R_TRLBL,  trTxt, C.padDark, C.padCyan, C.white, 190)
    drawBtn(R_NEXT,   ">", C.padDark, C.border, C.white, 190)
    local dLbl = "SICHT: " .. (DIST_LABELS[DEV.distMode] or "MAX")
    drawBtn(R_DIST,   dLbl, (DEV.distMode == 3) and C.greenDk or C.padDark, (DEV.distMode == 3) and C.green or C.amber, C.white, 195)
    drawBtn(R_HUD,    "HUD", C.padDark, C.border, C.muted, 185)
    drawBtn(R_PRESET, "PRESET", C.padDark, C.border, C.white, 185)
    drawBtn(R_FOTO,   "FOTO [A]", C.orange, C.amber, C.white, 225)
    drawBtn(R_EXIT,   "ZURUECK", C.padDark, C.red, C.red, 195)

    -- Links: FLIEGEN + Hoehe/Tempo
    gfx.rect_alpha(48, 178, 52, 12, C.padDark, 140)
    gfx.text(52, 181, "FLIEGEN", C.muted, 1)
    drawBtn(R_FWD,   "VOR",   C.padDark, C.border,  C.white,   135)
    drawBtn(R_BACK,  "ZUR",   C.padDark, C.border,  C.white,   135)
    drawBtn(R_LEFT,  "<",     C.padDark, C.border,  C.white,   135)
    drawBtn(R_RIGHT, ">",     C.padDark, C.border,  C.white,   135)
    drawBtn(R_UP,    "HOCH",  C.padDark, C.border,  C.white,   135)
    drawBtn(R_SPEED, SPD_LABELS[DEV.speedMode] or "NORM", C.padDark, C.amber, C.amber, 165)
    drawBtn(R_DOWN,  "RUNTR", C.padDark, C.border,  C.white,   135)

    -- Rechts: BLICK / 4-Wege-Schwenk + Horizont-Reset
    gfx.rect_alpha(549, 178, 36, 12, C.padDark, 140)
    gfx.text(552, 181, "BLICK", C.padCyan, 1)
    drawBtn(R_LOOK_U, "^", C.padDark, C.padCyan, C.white,   140)
    drawBtn(R_LOOK_D, "v", C.padDark, C.padCyan, C.white,   140)
    drawBtn(R_LOOK_L, "<", C.padDark, C.padCyan, C.white,   140)
    drawBtn(R_LOOK_R, ">", C.padDark, C.padCyan, C.white,   140)
    drawBtn(R_LOOK_0, "0", C.padDark, C.amber,   C.amber,   150)

    -- Koordinaten-Leiste unten mittig (sicher zwischen x=194 und x=504)
    local info
    if G.use3d then
      local yDeg = floor(((DEV.yaw * 180 / math.pi) % 360) + 0.5)
      local pDeg = floor((DEV.pitch * 180 / math.pi) + 0.5)
      info = string.format("X:%d Y:%d Z:%d · Y:%d P:%d", floor(DEV.cx), floor(DEV.cy), floor(DEV.cz), yDeg, pDeg)
    else
      info = string.format("2D · Z:%d H:%d X:%.2f", floor(DEV.camZ), floor(DEV.camH), DEV.camX)
    end
    local iw = gfx.text_width(info, 1) + 12
    local ix = floor(349 - iw * 0.5)
    gfx.rect_alpha(ix, 310, iw, 16, C.padDark, 170)
    gfx.text(ix + 6, 315, info, C.muted, 1)

    if now < DEV.toastUntil and DEV.toastTxt ~= "" then
      local tw = gfx.text_width(DEV.toastTxt, 1) + 20
      local tx = floor(320 - tw * 0.5)
      gfx.rect_outline(tx, 40, tw, 22, C.padDark, C.gold)
      gfx.text(tx + 10, 48, DEV.toastTxt, C.amber, 1)
    end
  end

  local function drawWorldOnly()
    if not G.use3d then
      G.CAM_BACK = DEV.camBack or 620
      G.CAM_H = DEV.camH or 440
      G.skyScroll = 0
      dummyPlayer.x = DEV.camX or 0
      dummyPlayer.z = DEV.camZ or 0
      G.racers = {}
      G.R2D.drawWorld()
      return
    end
    local tMeta = G.TRACKS[DEV.tr] or {}
    local skyClear = (DEV.tr == 6) and gfx.rgb(122, 198, 250)
                  or ((DEV.tr == 7) and (C.smCeilTop or gfx.rgb(218, 228, 240)) or C.padDark)
    if tMeta.skyClear then
      tMeta._skyCol = tMeta._skyCol or gfx.rgb(tMeta.skyClear[1], tMeta.skyClear[2], tMeta.skyClear[3])
      skyClear = tMeta._skyCol
    end
    G.cam3dX, G.cam3dY, G.cam3dZ = DEV.cx, DEV.cy, DEV.cz
    G.cam3dYaw, G.cam3dPitch = DEV.yaw, DEV.pitch
    G.camFov3d = DEV.fov or 258
    r3d.render(DEV.cx, DEV.cy, DEV.cz, DEV.yaw, DEV.pitch, DEV.fov or 258, skyClear)
    if tMeta.drawDecorWorld then
      tMeta.drawDecorWorld(1.5)
    end
  end

  function DEV.draw()
    if DEV.mode == "batch" then
      if DEV.idx == 0 or DEV.drawn >= DEV.idleAfterFrames then return end
      drawWorldOnly()
      DEV.drawn = DEV.drawn + 1
      return
    end

    if DEV.idx == 0 then
      gfx.clear(C.black)
      return
    end

    local now = game.time()
    drawWorldOnly()

    if DEV.cleanCapturePhase == 1 then
      DEV.cleanCapturePhase = 0
      local fname = DEV.pendingFotoName or "shot.bmp"
      DEV.pendingFotoName = nil
      local ok, savedRel = gfx.save_screenshot(fname)
      if ok then
        DEV.toastTxt = "GESPEICHERT: " .. (savedRel or fname)
      else
        DEV.toastTxt = "SPEICHERN FEHLGESCHLAGEN"
      end
      DEV.toastUntil = now + 2.4
      DEV.flashUntil = now + 0.14
      if sfx and sfx.play then sfx.play("click") end
      return
    end

    if now < DEV.flashUntil then
      gfx.rect_alpha(0, 0, G.W, G.H, C.white, 170)
    end

    if DEV.hudVisible and now >= DEV.hideUntil then
      drawFreeHud(now)
    end
  end
end
