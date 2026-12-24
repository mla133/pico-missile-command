pico-8 cartridge // http://www.pico-8.com
version 42
__lua__
-- ============================================================
-- missile command - a tiny pico-8 cartridge
-- ============================================================
-- all caps names are constants.  lower case strings print as
-- capitals in the pico-8 house font.
--
-- the first half of this file is pure game logic.  it only uses
-- tables and simple math, so a plain lua interpreter can test it.
-- the second half reads input, draws the screen, and plays sounds.
-- ============================================================

GROUND_Y = 112
CITY_XS = {28, 40, 52, 76, 88, 100}
BASE_XS = {10, 64, 118}
AMMO_PER_BASE = 10
COUNTER_RADIUS = 16
GROUND_RADIUS = 12
BLAST_SPEED = 55
COUNTER_SPEED = 260
KILL_SCORE = 100
WAVE_DELAY = 1.5
MAX_SCORE = 32700

-- ============================================================
-- pure game logic
-- ============================================================

function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

-- remove one item from a list by swapping the last item into its place
local function remove_at(list, i)
  local last = #list
  list[i] = list[last]
  list[last] = nil
end

-- make a new game object in the title screen state
function new_game()
  local g = {
    state = "title",
    score = 0,
    wave = 0,
    spawn_left = 0,
    spawn_timer = 0,
    spawn_interval = 1,
    wave_timer = WAVE_DELAY,
    aim_x = 64,
    aim_y = 64,
    mouse_x = 0,
    mouse_y = 0,
    mouse_down = false,
    snd_boom = false,
    enemies = {},
    counters = {},
    explosions = {},
    cities = {},
    bases = {}
  }
  for i = 1, #CITY_XS do
    g.cities[i] = {x = CITY_XS[i], alive = true}
  end
  for i = 1, #BASE_XS do
    g.bases[i] = {x = BASE_XS[i], alive = true, ammo = AMMO_PER_BASE}
  end
  return g
end

-- how many cities are still standing?
function city_count(g)
  local n = 0
  for i = 1, #g.cities do
    if g.cities[i].alive then n = n + 1 end
  end
  return n
end

-- true if at least one living base has ammo
function can_fire(g)
  for i = 1, #g.bases do
    local b = g.bases[i]
    if b.alive and b.ammo > 0 then return true end
  end
  return false
end

-- set up wave n: more enemies, faster enemies, a shorter spawn delay
function start_wave(g, n)
  g.wave = n
  g.spawn_left = 5 + (n - 1) * 2
  g.spawn_interval = max(0.55, 1.75 - (n - 1) * 0.14)
  g.spawn_timer = 0.7
  g.wave_timer = WAVE_DELAY
  -- living bases get fresh ammo at the start of each wave
  for i = 1, #g.bases do
    local b = g.bases[i]
    if b.alive then b.ammo = AMMO_PER_BASE end
  end
end

-- reset everything and begin wave 1
function start_game(g)
  g.score = 0
  g.enemies = {}
  g.counters = {}
  g.explosions = {}
  g.snd_boom = false
  g.aim_x = 64
  g.aim_y = 64
  for i = 1, #g.cities do
    g.cities[i].alive = true
  end
  for i = 1, #g.bases do
    local b = g.bases[i]
    b.alive = true
    b.ammo = AMMO_PER_BASE
  end
  g.state = "play"
  start_wave(g, 1)
end

-- add one enemy missile that dives from the top to a living city or base
function spawn_enemy(g)
  local targets = {}
  for i = 1, #g.cities do
    local c = g.cities[i]
    if c.alive then targets[#targets + 1] = c end
  end
  for i = 1, #g.bases do
    local b = g.bases[i]
    if b.alive then targets[#targets + 1] = b end
  end
  if #targets == 0 then return nil end

  local target = targets[flr(rnd(#targets)) + 1]
  local sx = rnd(128)          -- random start x across the top
  local sy = -2                -- just above the screen
  local dx = target.x - sx
  local dy = GROUND_Y - sy
  local dist = sqrt(dx * dx + dy * dy)

  -- speed range grows with the wave, but is capped
  local lo = 15 + (g.wave - 1) * 3
  local hi = 25 + (g.wave - 1) * 4
  if lo > 65 then lo = 65 end
  if hi > 85 then hi = 85 end

  local e = {
    sx = sx, sy = sy,
    x = sx, y = sy,
    tx = target.x, ty = GROUND_Y,
    dx = dx / dist, dy = dy / dist,
    speed = lo + rnd(hi - lo)
  }
  g.enemies[#g.enemies + 1] = e
  return e
end

-- add an expanding circle.  col picks its colour.
local function spawn_explosion(g, x, y, max_r, col)
  g.explosions[#g.explosions + 1] = {
    x = x, y = y,
    r = 0, max_r = max_r,
    growing = true, col = col
  }
  g.snd_boom = true
end

-- an enemy reached the ground at x: destroy a city or base near x
local function damage_ground(g, x)
  for i = 1, #g.cities do
    local c = g.cities[i]
    if c.alive and abs(c.x - x) <= 5 then c.alive = false end
  end
  for i = 1, #g.bases do
    local b = g.bases[i]
    if b.alive and abs(b.x - x) <= 6 then b.alive = false end
  end
end

-- launch a counter-missile at (tx, ty) from the nearest ready base.
-- returns true when a missile was launched.
function fire(g, tx, ty)
  if g.state ~= "play" then return false end
  tx = clamp(tx, 0, 127)
  ty = clamp(ty, 0, GROUND_Y)

  local best = nil
  local best_dist = 9999
  for i = 1, #g.bases do
    local b = g.bases[i]
    if b.alive and b.ammo > 0 then
      local d = abs(b.x - tx)
      if d < best_dist then
        best = b
        best_dist = d
      end
    end
  end
  if best == nil then return false end

  best.ammo = best.ammo - 1
  local sx = best.x
  local sy = GROUND_Y - 8
  local dx = tx - sx
  local dy = ty - sy
  local dist = sqrt(dx * dx + dy * dy)
  if dist > 0 then
    dx = dx / dist
    dy = dy / dist
  else
    dx = 0
    dy = 0
  end
  g.counters[#g.counters + 1] = {
    sx = sx, sy = sy,
    x = sx, y = sy,
    tx = tx, ty = ty,
    dx = dx, dy = dy,
    left = dist,
    speed = COUNTER_SPEED
  }
  return true
end

-- advance the game by dt seconds.  dt is 1/30 in pico-8.
function update_play(g, dt)
  if g.state ~= "play" then return end

  -- 1. spawn enemy missiles for this wave
  if g.spawn_left > 0 then
    g.spawn_timer = g.spawn_timer - dt
    if g.spawn_timer <= 0 then
      if spawn_enemy(g) ~= nil then
        g.spawn_left = g.spawn_left - 1
      end
      g.spawn_timer = g.spawn_interval
    end
  end

  -- 2. move enemy missiles.  reaching the ground hurts a structure.
  for i = #g.enemies, 1, -1 do
    local e = g.enemies[i]
    e.x = e.x + e.dx * e.speed * dt
    e.y = e.y + e.dy * e.speed * dt
    if e.y >= GROUND_Y then
      e.x = e.tx
      e.y = GROUND_Y
      remove_at(g.enemies, i)
      damage_ground(g, e.tx)
      spawn_explosion(g, e.tx, GROUND_Y, GROUND_RADIUS, 8)
    end
  end

  -- 3. move counter-missiles.  each one bursts at its target point.
  for i = #g.counters, 1, -1 do
    local c = g.counters[i]
    local step = c.speed * dt
    if step >= c.left then
      remove_at(g.counters, i)
      spawn_explosion(g, c.tx, c.ty, COUNTER_RADIUS, 10)
    else
      c.left = c.left - step
      c.x = c.x + c.dx * step
      c.y = c.y + c.dy * step
    end
  end

  -- 4. explosions grow to their maximum radius, then shrink away
  for i = #g.explosions, 1, -1 do
    local ex = g.explosions[i]
    if ex.growing then
      ex.r = ex.r + BLAST_SPEED * dt
      if ex.r >= ex.max_r then
        ex.r = ex.max_r
        ex.growing = false
      end
    else
      ex.r = ex.r - BLAST_SPEED * dt
      if ex.r <= 0 then remove_at(g.explosions, i) end
    end
  end

  -- 5. an explosion destroys an enemy when the bright tip is inside it
  for i = #g.explosions, 1, -1 do
    local ex = g.explosions[i]
    for j = #g.enemies, 1, -1 do
      local e = g.enemies[j]
      local dx = e.x - ex.x
      local dy = e.y - ex.y
      if dx * dx + dy * dy <= ex.r * ex.r then
        remove_at(g.enemies, j)
        g.score = min(MAX_SCORE, g.score + KILL_SCORE)
      end
    end
  end

  -- 6. when two explosion circles touch, both disappear
  local i = 1
  while i <= #g.explosions do
    local j = i + 1
    while j <= #g.explosions do
      local a = g.explosions[i]
      local b = g.explosions[j]
      local dx = a.x - b.x
      local dy = a.y - b.y
      local rr = a.r + b.r
      if dx * dx + dy * dy <= rr * rr then
        remove_at(g.explosions, j)
        remove_at(g.explosions, i)
        i = i - 1
        break
      else
        j = j + 1
      end
    end
    i = i + 1
  end

  -- 7. game over when no city is left; otherwise move to the next wave
  if city_count(g) == 0 then
    g.state = "over"
    return
  end
  if g.spawn_left == 0 and #g.enemies == 0 then
    g.wave_timer = g.wave_timer - dt
    if g.wave_timer <= 0 then
      start_wave(g, g.wave + 1)
    end
  end
end

-- ============================================================
-- pico-8 input, update, drawing and sound
-- ============================================================

-- the current game lives here
g = nil

function _init()
  poke(0x5f2d, 1)      -- turn on mouse input (devkit input mode)
  poke(0x5f5c, 255)    -- no auto-repeat for btnp (one press, one shot)
  g = new_game()
  g.mouse_x = stat(32)
  g.mouse_y = stat(33)
end

function _update()
  local press = btnp(4) or btnp(5)   -- z or x

  -- title screen and game over screen: press z or x to start
  if g.state ~= "play" then
    if press then
      start_game(g)
      -- remember the mouse now so it only takes over when it moves
      g.mouse_x = stat(32)
      g.mouse_y = stat(33)
      g.mouse_down = stat(34) % 2 == 1
    end
    return
  end

  -- arrow keys nudge the crosshair (105 pixels per second)
  local ax = g.aim_x
  local ay = g.aim_y
  local step = 105 / 30
  if btn(0) then ax = ax - step end
  if btn(1) then ax = ax + step end
  if btn(2) then ay = ay - step end
  if btn(3) then ay = ay + step end

  -- whenever the mouse moves, it takes over the crosshair
  local mx = stat(32)
  local my = stat(33)
  if mx ~= g.mouse_x or my ~= g.mouse_y then
    ax = mx
    ay = my
    g.mouse_x = mx
    g.mouse_y = my
  end
  g.aim_x = clamp(ax, 0, 127)
  g.aim_y = clamp(ay, 0, GROUND_Y)

  -- a fresh left click or a fresh key press fires once
  local click = stat(34) % 2 == 1
  local clicked = click and not g.mouse_down
  g.mouse_down = click
  if clicked or press then
    if fire(g, g.aim_x, g.aim_y) then
      sfx(0)                         -- launch sound
    end
  end

  update_play(g, 1 / 30)
  if g.snd_boom then
    sfx(1)                           -- explosion sound
    g.snd_boom = false
  end
end

-- centre a line of 4-pixel-wide text on the 128-pixel screen
local function center(text, y, col)
  print(text, 64 - #text * 2, y, col)
end

-- ground, six cities and three bases.  ruined things show as rubble.
local function draw_world()
  rectfill(0, GROUND_Y, 127, 127, 3)
  line(0, GROUND_Y, 127, GROUND_Y, 11)

  for i = 1, #g.cities do
    local c = g.cities[i]
    local x = c.x
    if c.alive then
      rectfill(x - 4, GROUND_Y - 4, x + 4, GROUND_Y - 1, 11)
      rectfill(x - 2, GROUND_Y - 6, x + 2, GROUND_Y - 5, 11)
      pset(x - 2, GROUND_Y - 3, 10)
      pset(x, GROUND_Y - 3, 10)
      pset(x + 2, GROUND_Y - 3, 10)
    else
      rectfill(x - 3, GROUND_Y - 1, x + 3, GROUND_Y - 1, 5)
      pset(x - 2, GROUND_Y - 2, 5)
      pset(x + 1, GROUND_Y - 2, 4)
    end
  end

  for i = 1, #g.bases do
    local b = g.bases[i]
    local x = b.x
    if b.alive then
      rectfill(x - 6, GROUND_Y - 5, x + 6, GROUND_Y - 1, 12)
      rectfill(x - 3, GROUND_Y - 7, x + 3, GROUND_Y - 6, 6)
      pset(x, GROUND_Y - 8, 7)
      -- one small yellow bar per counter-missile left in this base
      for k = 1, b.ammo do
        local px = x - 9 + (k - 1) * 2
        rectfill(px, GROUND_Y - 10, px, GROUND_Y - 9, 10)
      end
    else
      rectfill(x - 5, GROUND_Y - 1, x + 5, GROUND_Y - 1, 5)
      pset(x - 3, GROUND_Y - 2, 4)
      pset(x + 2, GROUND_Y - 2, 5)
    end
  end
end

-- missiles, trails and explosions
local function draw_objects()
  -- enemy missiles: red trail, bright yellow and white tip
  for i = 1, #g.enemies do
    local e = g.enemies[i]
    line(e.sx, e.sy, e.x, e.y, 8)
    circfill(e.x, e.y, 1, 10)
    pset(e.x, e.y, 7)
  end

  -- counter-missiles: blue trail, white tip
  for i = 1, #g.counters do
    local c = g.counters[i]
    line(c.sx, c.sy, c.x, c.y, 12)
    circfill(c.x, c.y, 1, 7)
  end

  -- explosions: coloured circle with a white edge and centre
  for i = 1, #g.explosions do
    local ex = g.explosions[i]
    local r = flr(ex.r + 0.5)
    if r < 1 then
      pset(ex.x, ex.y, 7)
    else
      circfill(ex.x, ex.y, r, ex.col)
      circ(ex.x, ex.y, r, 7)
      circfill(ex.x, ex.y, flr(r * 0.5), 7)
    end
  end
end

-- score, wave and cities along the top of the screen
local function draw_hud()
  print("score " .. g.score, 2, 2, 7)
  print("wave " .. g.wave, 54, 2, 10)
  print("cities " .. city_count(g), 94, 2, 11)
end

-- plus-shaped crosshair.  grey means no base has ammo left.
local function draw_aim()
  local x = flr(g.aim_x)
  local y = flr(g.aim_y)
  local col = 5
  if can_fire(g) then col = 7 end
  line(x - 4, y, x - 1, y, col)
  line(x + 1, y, x + 4, y, col)
  line(x, y - 4, x, y - 1, col)
  line(x, y + 1, x, y + 4, col)
  pset(x, y, 8)
end

local function draw_title()
  center("missile command", 24, 10)
  center("defend the six cities", 38, 7)
  center("arrows or mouse: aim", 58, 6)
  center("z, x or click: fire", 68, 6)
  center("press x or z to start", 86, 11)
end

local function draw_over()
  rectfill(16, 36, 111, 100, 0)
  rect(16, 36, 111, 100, 8)
  center("game over", 44, 8)
  center("score " .. g.score, 58, 7)
  center("wave " .. g.wave, 68, 10)
  center("press x or z", 82, 11)
  center("to restart", 90, 11)
end

function _draw()
  cls()
  draw_world()
  if g.state == "play" then
    draw_objects()
    draw_hud()
    draw_aim()
  elseif g.state == "title" then
    draw_title()
  else
    draw_over()
  end
end

__sfx__
00040000181401c1402014024140281402c1403014034140000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00060000206701e6701c6601a66018650166501464012640106300e6200c6100a6100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
