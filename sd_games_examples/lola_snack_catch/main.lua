-- Lolas Snack-Regen (Beispielspiel 2 fuer Lela OS Lua-Engine)
local W, H = 640, 336
local px, vx, facingRight = 320, 0, true
local walkDist, walkIdx = 0, 0
local score, best, lives = 0, 0, 3
local turboUntil = 0
local spawnTimer = 0
local items = {}
local gameOver = false

local walkSpr = {}
local sprSalmon, sprMilk, sprKibble, sprSnooty

local function spawnItem()
  local r = math.random(1, 100)
  local kind = "salmon"
  if r <= 42 then kind = "salmon"
  elseif r <= 62 then kind = "milk"
  elseif r <= 86 then kind = "kibble"
  else kind = "drop" end
  items[#items + 1] = {
    x = math.random(44, W - 44),
    y = -18,
    vy = 88 + math.min(95, score * 0.45) + math.random(0, 35),
    kind = kind
  }
end

local function resetGame()
  px = 320
  vx = 0
  score = 0
  lives = 3
  turboUntil = 0
  items = {}
  gameOver = false
  game.set_hud("Punkte: 0  |  Laune: 3/3")
end

function on_init()
  for i = 0, 5 do
    walkSpr[i + 1] = gfx.builtin_sprite("lola_walk_" .. i)
  end
  sprSalmon = gfx.builtin_sprite("salmon")
  sprMilk   = gfx.builtin_sprite("milk")
  sprKibble = gfx.builtin_sprite("kibble")
  sprSnooty = gfx.builtin_sprite("lola_snooty")
  best = game.high_score()
  resetGame()
  sfx.bgm(true)
end

function on_update(dt)
  if gameOver then
    if input.jump_pressed() or input.action_pressed() then
      resetGame()
      sfx.play("click")
    end
    return
  end

  local now = game.time()
  local spd = (now < turboUntil) and 290 or 205
  local tvx = 0
  if input.left() then tvx = -spd; facingRight = false end
  if input.right() then tvx = spd; facingRight = true end

  -- Auch direktes Ziehen im Spielfeld moeglich
  local ts = input.touches()
  for i = 1, #ts do
    if ts[i].y < 260 then
      local dx = ts[i].x - px
      if math.abs(dx) > 10 then
        tvx = (dx > 0) and spd or -spd
        facingRight = (dx > 0)
      end
    end
  end

  vx = vx + (tvx - vx) * math.min(1.0, dt * 14)
  px = math.max(36, math.min(W - 36, px + vx * dt))
  walkDist = walkDist + math.abs(vx) * dt
  if walkDist > 12 then
    walkDist = 0
    walkIdx = (walkIdx + 1) % 6
  end

  -- MIAU (A): Trockenfutter in der Luft zu Lachs verwandeln!
  if input.action_pressed() then
    sfx.play("meow")
    for i = 1, #items do
      if items[i].kind == "kibble" and math.abs(items[i].x - px) < 120 then
        items[i].kind = "salmon"
        sfx.play("salmon")
      end
    end
  end

  spawnTimer = spawnTimer + dt
  local interval = math.max(0.45, 1.05 - score * 0.002)
  if spawnTimer >= interval then
    spawnTimer = 0
    spawnItem()
  end

  for i = #items, 1, -1 do
    local it = items[i]
    it.y = it.y + it.vy * dt
    if math.abs(it.x - px) < 28 and it.y >= 246 and it.y <= 290 then
      if it.kind == "salmon" then
        score = score + 20
        best = game.save_score(score)
        sfx.play("salmon")
      elseif it.kind == "milk" then
        score = score + 30
        turboUntil = now + 5.0
        best = game.save_score(score)
        sfx.play("milk")
      elseif it.kind == "kibble" then
        lives = lives - 1
        sfx.play("kibble")
      else
        lives = lives - 1
        sfx.play("splash")
      end
      table.remove(items, i)
      if lives <= 0 then
        gameOver = true
        sfx.play("hurt")
        game.set_hud("Ende! Punkte: " .. score .. "  |  Rekord: " .. best)
        return
      else
        game.set_hud("Punkte: " .. score .. "  |  Laune: " .. lives .. "/3")
      end
    elseif it.y > H + 20 then
      table.remove(items, i)
    end
  end
end

function on_draw()
  gfx.gradient(255, 238, 196, 255, 250, 232)
  gfx.rect(0, 286, W, 50, gfx.rgb(180, 118, 62))
  gfx.rect(0, 282, W, 6, gfx.rgb(74, 222, 128))

  for i = 1, #items do
    local it = items[i]
    if it.kind == "salmon" and sprSalmon then
      gfx.sprite(sprSalmon, it.x - 16, it.y - 14, false, 0.48)
    elseif it.kind == "milk" and sprMilk then
      gfx.sprite(sprMilk, it.x - 16, it.y - 14, false, 0.48)
    elseif it.kind == "kibble" and sprKibble then
      gfx.sprite(sprKibble, it.x - 16, it.y - 14, false, 0.48)
    else
      gfx.circle(it.x, it.y, 7, gfx.rgb(56, 189, 248))
    end
  end

  local spr = walkSpr[walkIdx + 1]
  if gameOver and sprSnooty then spr = sprSnooty end
  if spr then
    gfx.sprite(spr, px - 30, 234, not facingRight, 0.36)
  end

  if gameOver then
    gfx.rect_alpha(145, 92, 350, 92, gfx.rgb(15, 23, 42), 225)
    gfx.text(230, 110, "Genug genascht!", gfx.rgb(250, 204, 21), 2)
    gfx.text(182, 146, "Punkte: " .. score .. " (Rekord: " .. best .. ") - Tippe B!", gfx.rgb(255, 255, 255), 1)
  end
end
