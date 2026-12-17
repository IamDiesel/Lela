-- Flappy Lola (Beispielspiel fuer den Lela OS SD-/Lua-Launcher)
local W, H = 640, 336
local lolaX, lolaY, vy = 148, 150, 0
local state = "ready" -- "ready" | "play" | "dead"
local score, best = 0, 0
local gates = {}
local scrollX = 0

local sprJump, sprSit, sprSalmon

local function resetGame()
  lolaY = 150
  vy = 0
  score = 0
  gates = {}
  for i = 1, 3 do
    local gy = 95 + ((i * 53) % 120)
    gates[i] = { x = 420 + (i - 1) * 210, gapY = gy, gapH = 92, passed = false, fish = true, fishGot = false }
  end
  game.set_hud("Punkte: 0  |  Rekord: " .. best)
end

function on_init()
  sprJump   = gfx.builtin_sprite("lola_jump")
  sprSit    = gfx.builtin_sprite("lola_sit_wink")
  sprSalmon = gfx.builtin_sprite("salmon")
  best = game.high_score()
  resetGame()
  sfx.bgm(true)
end

function on_update(dt)
  scrollX = (scrollX + 90 * dt) % 48

  if state == "ready" then
    if input.jump_pressed() then
      state = "play"
      vy = -215
      sfx.play("jump")
    end
    return
  end

  if state == "dead" then
    if input.jump_pressed() then
      resetGame()
      state = "play"
      vy = -215
      sfx.play("jump")
    end
    return
  end

  if input.jump_pressed() then
    vy = -215
    sfx.play("jump")
  end

  vy = math.min(340, vy + 620 * dt)
  lolaY = lolaY + vy * dt

  if lolaY < 16 then lolaY = 16; vy = 0 end
  if lolaY > H - 46 then
    state = "dead"
    best = game.save_score(score)
    sfx.play("hurt")
    game.set_hud("Plumps! Punkte: " .. score .. "  |  Rekord: " .. best)
    return
  end

  local speed = 135 + math.min(85, score * 2)
  for i = 1, #gates do
    local g = gates[i]
    g.x = g.x - speed * dt
    if g.x < -44 then
      local maxX = 0
      for j = 1, #gates do
        if gates[j].x > maxX then maxX = gates[j].x end
      end
      g.x = math.max(W + 40, maxX + 205)
      g.gapY = 78 + math.random(0, 128)
      g.passed = false
      g.fish = (math.random(1, 2) == 1)
      g.fishGot = false
    end

    if not g.passed and g.x + 28 < lolaX then
      g.passed = true
      score = score + 1
      best = game.save_score(score)
      sfx.play("click")
      game.set_hud("Punkte: " .. score .. "  |  Rekord: " .. best)
    end

    -- Lachs in der Luecke aufsammeln (+3)
    if g.fish and not g.fishGot then
      local fx, fy = g.x + 14, g.gapY + g.gapH * 0.5
      if math.abs(lolaX - fx) < 26 and math.abs(lolaY - fy) < 26 then
        g.fishGot = true
        score = score + 3
        best = game.save_score(score)
        sfx.play("salmon")
        game.set_hud("Lachs +3! Punkte: " .. score .. "  |  Rekord: " .. best)
      end
    end

    -- Kollision mit oberer/unterer Hecke
    if lolaX + 14 > g.x and lolaX - 14 < g.x + 34 then
      if lolaY - 14 < g.gapY or lolaY + 14 > g.gapY + g.gapH then
        state = "dead"
        best = game.save_score(score)
        sfx.play("hurt")
        game.set_hud("Autsch! Punkte: " .. score .. "  |  Rekord: " .. best)
        return
      end
    end
  end
end

function on_draw()
  gfx.gradient(95, 185, 248, 210, 240, 255)
  -- Sonne & Wolken
  gfx.rect(530, 24, 34, 34, gfx.rgb(250, 204, 21))
  gfx.rect(90, 44, 68, 18, gfx.rgb(255, 255, 255))
  gfx.rect(310, 68, 56, 16, gfx.rgb(255, 255, 255))

  -- Hecken-Hindernisse + Lachs
  local hedge = gfx.rgb(22, 163, 74)
  local hedgeRim = gfx.rgb(20, 83, 45)
  for i = 1, #gates do
    local g = gates[i]
    if g.gapY > 0 then
      gfx.rect_outline(g.x, 0, 34, g.gapY, hedge, hedgeRim)
    end
    local botY = g.gapY + g.gapH
    if botY < H - 30 then
      gfx.rect_outline(g.x, botY, 34, (H - 30) - botY, hedge, hedgeRim)
    end
    if g.fish and not g.fishGot and sprSalmon then
      gfx.sprite(sprSalmon, g.x - 2, g.gapY + g.gapH * 0.5 - 14, false, 0.45)
    end
  end

  -- Rasen & Erde unten
  gfx.rect(0, H - 30, W, 10, gfx.rgb(74, 222, 128))
  gfx.rect(0, H - 20, W, 20, gfx.rgb(120, 78, 44))
  for x = -math.floor(scrollX), W, 48 do
    gfx.rect(x, H - 30, 12, 4, gfx.rgb(34, 197, 94))
  end

  -- Lola
  if state == "ready" and sprSit then
    gfx.sprite(sprSit, lolaX - 24, lolaY - 24, false, 0.36)
  elseif sprJump then
    gfx.sprite(sprJump, lolaX - 24, lolaY - 22, false, 0.42)
  else
    gfx.circle(lolaX, lolaY, 14, gfx.rgb(251, 146, 60))
  end

  if state == "ready" then
    gfx.rect_alpha(150, 42, 340, 46, gfx.rgb(15, 23, 42), 210)
    gfx.text(174, 58, "Tippe irgendwo zum Fliegen!", gfx.rgb(255, 255, 255), 2)
  elseif state == "dead" then
    gfx.rect_alpha(135, 118, 370, 88, gfx.rgb(15, 23, 42), 225)
    gfx.text(225, 134, "Game Over!", gfx.rgb(248, 113, 113), 2)
    gfx.text(176, 166, "Punkte: " .. score .. "  -  Tippe für Neustart", gfx.rgb(255, 255, 255), 1)
  end
end
