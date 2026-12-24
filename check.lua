-- check.lua - test the pure game logic in missile_command.p8 with plain Lua.
--
-- run:  lua5.4 check.lua        (or: lua check.lua)
--
-- PICO-8 is not needed.  This script reads the Lua code from the .p8
-- file, replaces the PICO-8 functions with small stubs, and then plays
-- the game through its logic functions.

local cart_path = arg[1] or "missile_command.p8"

local file = assert(io.open(cart_path, "rb"), "cannot open " .. cart_path)
local cart = file:read("a")
file:close()

-- ------------------------------------------------------------
-- small test helpers
-- ------------------------------------------------------------
local checks = 0

local function check(cond, msg)
  checks = checks + 1
  if not cond then error("FAIL: " .. msg, 2) end
  print(string.format("ok %2d - %s", checks, msg))
end

local function near(a, b, eps)
  return math.abs(a - b) <= (eps or 0.001)
end

-- ------------------------------------------------------------
-- read the cartridge
-- ------------------------------------------------------------
local header = "pico-8 cartridge // http://www.pico-8.com\nversion 42\n"
check(cart:sub(1, #header) == header, "cart starts with the standard .p8 header")

local lua_mark = "\n__lua__\n"
local lua_at = cart:find(lua_mark, 1, true)
assert(lua_at, "no __lua__ section")

local sfx_mark = "\n__sfx__\n"
local sfx_at = cart:find(sfx_mark, #header + #lua_mark, true)
assert(sfx_at, "no __sfx__ section")

local code = cart:sub(lua_at + #lua_mark, sfx_at - 1)
check(#code < 65535, "lua code is below pico-8's 65535 character limit")

local sfx_lines = {}
for line in cart:sub(sfx_at + #sfx_mark):gmatch("[^\r\n]+") do
  sfx_lines[#sfx_lines + 1] = line
end
check(#sfx_lines == 2, "cart defines two sfx lines (launch and explosion)")
check(#sfx_lines[1] == 168 and #sfx_lines[2] == 168,
  "each sfx line has the standard 168 hex digits")

local hex_ok = true
for _, line in ipairs(sfx_lines) do
  if not line:match("^[0-9a-f]+$") then hex_ok = false end
end
check(hex_ok, "sfx lines contain only lowercase hex digits")

-- ------------------------------------------------------------
-- pico-8 stubs in a private environment
-- ------------------------------------------------------------
local env = setmetatable({}, {__index = _G})

-- deterministic random numbers.  PICO-8 has rnd(n) and srand(x).
local rng_state = 1
env.srand = function(x)
  rng_state = math.floor(x or 1) % 2147483648
  if rng_state <= 0 then rng_state = 1 end
end
env.rnd = function(x)
  rng_state = (rng_state * 1103515245 + 12345) % 2147483648
  local r = rng_state / 2147483648
  if x == nil then return r end
  return r * x
end

env.flr = math.floor
env.sqrt = math.sqrt
env.abs = math.abs
env.max = math.max
env.min = math.min

-- fake input, drawing, mouse and sound hardware
local held = {}
local pressed = {}
local mouse = {x = 0, y = 0, b = 0}
local sounds = {}
local poked = {}
local draws = {cls = 0, print = 0, line = 0, circ = 0, circfill = 0,
  rect = 0, rectfill = 0, pset = 0}

env.btn = function(b) return held[b] == true end
env.btnp = function(b) return pressed[b] == true end

env.stat = function(i)
  if i == 32 then return mouse.x end
  if i == 33 then return mouse.y end
  if i == 34 then return mouse.b end
  return 0
end

env.poke = function(addr, val) poked[#poked + 1] = {addr, val} end
env.sfx = function(n) sounds[#sounds + 1] = n end

env.cls = function() draws.cls = draws.cls + 1 end
env.print = function() draws.print = draws.print + 1; return 0 end
env.line = function() draws.line = draws.line + 1 end
env.circ = function() draws.circ = draws.circ + 1 end
env.circfill = function() draws.circfill = draws.circfill + 1 end
env.rect = function() draws.rect = draws.rect + 1 end
env.rectfill = function() draws.rectfill = draws.rectfill + 1 end
env.pset = function() draws.pset = draws.pset + 1 end

-- load the cart's code into the private environment
local chunk, err = load(code, "@missile_command.p8", "t", env)
assert(chunk, "cartridge lua does not compile: " .. tostring(err))
chunk()

local dt = 1 / 30
local GY = env.GROUND_Y

-- start a fresh game and stop automatic spawns and wave changes,
-- so a test can set up exact positions
local function fresh_quiet_game()
  local g = env.new_game()
  env.start_game(g)
  g.spawn_left = 0
  g.enemies = {}
  g.wave_timer = 99999
  return g
end

local function clear_input()
  for k in pairs(held) do held[k] = nil end
  for k in pairs(pressed) do pressed[k] = nil end
end

-- ------------------------------------------------------------
-- 1. start a game
-- ------------------------------------------------------------
env.srand(1)
local g = env.new_game()
check(g.state == "title", "new game starts on the title screen")
check(#g.cities == 6 and #g.bases == 3, "there are six cities and three bases")
check(g.score == 0 and env.city_count(g) == 6, "score starts at zero with six cities alive")
check(g.bases[1].ammo == 10 and g.bases[2].ammo == 10 and g.bases[3].ammo == 10,
  "all three bases start with 10 counter-missiles")

env.start_game(g)
check(g.state == "play" and g.wave == 1 and g.spawn_left == 5,
  "start_game starts wave 1 with five enemies to spawn")

-- ------------------------------------------------------------
-- 2. enemies spawn and move
-- ------------------------------------------------------------
env.srand(7)
local g2 = env.new_game()
env.start_game(g2)

local frames = 0
while #g2.enemies == 0 and frames < 60 do
  env.update_play(g2, dt)
  frames = frames + 1
end
check(#g2.enemies == 1 and frames < 60, "an enemy missile spawns during play")
check(g2.spawn_left == 4, "spawning one enemy reduces the spawn count")

local e = g2.enemies[1]
local y0 = e.y
env.update_play(g2, dt)
check(e.y > y0, "the enemy missile moves down toward the ground")
check(e.speed >= 15 and e.speed <= 25.001, "wave 1 enemy speed is in the 15 to 25 range")

-- run several seconds and check that more enemies keep arriving
env.srand(11)
local g2b = env.new_game()
env.start_game(g2b)
for i = 1, 90 do env.update_play(g2b, dt) end
check(g2b.spawn_left == 3 and #g2b.enemies >= 2,
  "after 90 frames more enemies have spawned")

-- ------------------------------------------------------------
-- 3. firing picks the nearest ready base and uses ammo
-- ------------------------------------------------------------
local g3 = fresh_quiet_game()
check(env.fire(g3, 30, 60) == true, "fire returns true when a ready base exists")
check(g3.bases[1].ammo == 9 and g3.bases[2].ammo == 10 and g3.bases[3].ammo == 10,
  "aiming at x=30 uses one missile from the left base only")
check(g3.counters[1].sx == 10, "the left base launched that counter-missile")

env.fire(g3, 50, 60)
check(g3.bases[2].ammo == 9 and g3.counters[2].sx == 64,
  "aiming at x=50 uses the middle base")

env.fire(g3, 100, 60)
check(g3.bases[3].ammo == 9 and g3.counters[3].sx == 118,
  "aiming at x=100 uses the right base")

g3.bases[1].ammo = 0
env.fire(g3, 0, 60)
check(g3.bases[2].ammo == 8 and g3.counters[4].sx == 64,
  "an empty base is skipped for the next nearest ready base")

g3.bases[2].ammo = 0
g3.bases[3].ammo = 0
local counter_count = #g3.counters
check(env.fire(g3, 64, 50) == false and #g3.counters == counter_count,
  "no launch happens when every base is empty")

-- ------------------------------------------------------------
-- 4. a counter-missile destroys an enemy and raises the score
-- ------------------------------------------------------------
local g4 = fresh_quiet_game()
local e4 = env.spawn_enemy(g4)
e4.sx, e4.sy = 70, 10
e4.x, e4.y = 70, 50
e4.tx, e4.ty = 70, GY
e4.dx, e4.dy, e4.speed = 0, 0, 0   -- hold this enemy still for a clean hit

local score0 = g4.score
check(env.fire(g4, 70, 50) == true, "a counter-missile is launched at the enemy")

local c4 = g4.counters[1]
local moved = false
for i = 1, 60 do
  env.update_play(g4, dt)
  if #g4.enemies == 0 then break end
  if g4.counters[1] ~= nil and
     (g4.counters[1].x ~= c4.sx or g4.counters[1].y ~= c4.sy) then
    moved = true
  end
end

check(moved, "the counter-missile moves away from its base")
check(#g4.enemies == 0, "the counter-missile explosion destroys the enemy")
check(g4.score == score0 + env.KILL_SCORE and g4.score > 0,
  "the score goes up by 100 for the destroyed enemy")
check(#g4.counters == 0, "the counter-missile is gone after it explodes")

-- ------------------------------------------------------------
-- 5. the counter explosion is at the crosshair and grows then shrinks
-- ------------------------------------------------------------
local g5 = fresh_quiet_game()
env.fire(g5, 40, 40)
frames = 0
while #g5.counters > 0 and frames < 120 do
  env.update_play(g5, dt)
  frames = frames + 1
end
check(frames < 120 and #g5.explosions == 1,
  "the counter-missile bursts into one explosion at its target")
check(g5.snd_boom == true, "an explosion sets the boom sound flag")

local ex = g5.explosions[1]
check(near(ex.x, 40) and near(ex.y, 40),
  "the explosion is centred on the crosshair point (40, 40)")

local saw_grow = false
local saw_shrink = false
local max_r = ex.r
local prev_r = ex.r
for i = 1, 60 do
  env.update_play(g5, dt)
  if #g5.explosions == 0 then break end
  local cur = g5.explosions[1]
  if cur == ex then
    if cur.r > prev_r then saw_grow = true end
    if cur.r < prev_r then saw_shrink = true end
    prev_r = cur.r
    if cur.r > max_r then max_r = cur.r end
  end
end
check(saw_grow and saw_shrink, "the explosion circle grows and then shrinks")
check(max_r > 15 and max_r <= 16.01, "the explosion reaches its maximum radius of 16")
check(#g5.explosions == 0, "the explosion disappears when its radius reaches zero")

-- ------------------------------------------------------------
-- 6. enemy ground hits destroy a city
-- ------------------------------------------------------------
local g6 = fresh_quiet_game()
local e6 = env.spawn_enemy(g6)
e6.sx, e6.sy = 28, 100
e6.x, e6.y = 28, 111
e6.tx, e6.ty = 28, GY
e6.dx, e6.dy, e6.speed = 0, 1, 60   -- reaches the ground in one frame
env.update_play(g6, dt)

check(g6.cities[1].alive == false, "a ground hit destroys its target city (city 1 at x=28)")
check(env.city_count(g6) == 5, "the city count drops from 6 to 5")
check(g6.cities[2].alive and g6.cities[3].alive, "other cities are not destroyed")
check(#g6.enemies == 0, "the enemy missile is removed after the impact")
check(#g6.explosions == 1 and near(g6.explosions[1].x, 28) and
      near(g6.explosions[1].y, GY), "the ground hit leaves an explosion at the city")
check(g6.state == "play", "the game continues while five cities remain")

-- ------------------------------------------------------------
-- 7. ground hits can destroy a base; touching explosions cancel
-- ------------------------------------------------------------
local g7 = fresh_quiet_game()
env.fire(g7, 64, 104)   -- burst at the middle base muzzle on the next frame
local e7 = env.spawn_enemy(g7)
e7.sx, e7.sy = 64, 100
e7.x, e7.y = 64, 111
e7.tx, e7.ty = 64, GY
e7.dx, e7.dy, e7.speed = 0, 1, 60
env.update_play(g7, dt)

check(g7.bases[2].alive == false and env.city_count(g7) == 6,
  "a ground hit can destroy a base while all six cities survive")
check(#g7.explosions == 2, "a counter blast and a ground blast exist after impact")
env.update_play(g7, dt)
check(#g7.explosions == 2, "the two blasts do not touch yet on the next frame")
env.update_play(g7, dt)
check(#g7.explosions == 0, "two explosions that touch cancel each other out")

-- ------------------------------------------------------------
-- 8. the game ends when the last city is gone
-- ------------------------------------------------------------
local g8 = fresh_quiet_game()
for i = 1, 5 do g8.cities[i].alive = false end
for i = 1, 3 do g8.bases[i].alive = false end
local e8 = env.spawn_enemy(g8)
check(e8 ~= nil and e8.tx == 100, "with only city 6 left, enemies target that city")

e8.sx, e8.sy = 100, 100
e8.x, e8.y = 100, 111
e8.tx, e8.ty = 100, GY
e8.dx, e8.dy, e8.speed = 0, 1, 60
env.update_play(g8, dt)

check(g8.cities[6].alive == false and g8.state == "over",
  "destroying the last city ends the game")
check(env.fire(g8, 64, 60) == false, "firing is ignored after game over")

-- ------------------------------------------------------------
-- 9. clearing a wave starts a harder wave
-- ------------------------------------------------------------
local g9 = fresh_quiet_game()
local interval1 = g9.spawn_interval
g9.bases[1].ammo = 3
g9.bases[3].alive = false
g9.bases[3].ammo = 0
g9.score = 500
g9.wave_timer = 0.01
env.update_play(g9, dt)

check(g9.wave == 2, "clearing a wave starts wave 2 after the short delay")
check(g9.spawn_left == 7, "wave 2 has more enemies to spawn than wave 1 (7 instead of 5)")
check(g9.spawn_interval < interval1,
  "wave 2 spawns enemies more often than wave 1")
check(g9.wave_timer == env.WAVE_DELAY, "the wave timer resets for the new wave")
check(g9.bases[1].ammo == env.AMMO_PER_BASE, "a living base gets full ammo for the new wave")
check(g9.bases[3].alive == false and g9.bases[3].ammo == 0,
  "a destroyed base stays destroyed and is not refilled")
check(g9.score == 500, "the score carries over to the next wave")

-- the same random start and seed gives a faster enemy in a later wave
local gs = fresh_quiet_game()
env.srand(42)
gs.spawn_left = 0
gs.enemies = {}
local e_wave1 = env.spawn_enemy(gs)
gs.wave = 6
env.srand(42)
gs.enemies = {}
local e_wave6 = env.spawn_enemy(gs)
check(e_wave6.speed > e_wave1.speed, "enemy speed increases with the wave")

-- ------------------------------------------------------------
-- 10. pico-8 front end smoke test (input, update, draw, sound)
-- ------------------------------------------------------------
clear_input()
mouse.x, mouse.y, mouse.b = 90, 40, 0
env._init()
check(env.g.state == "title", "_init opens on the title screen")
check(#poked == 2 and poked[1][1] == 0x5f2d and poked[1][2] == 1,
  "_init enables devkit mouse input with poke(0x5f2d, 1)")
check(poked[2][1] == 0x5f5c and poked[2][2] == 255,
  "_init turns off key auto-repeat so one press fires one missile")

env._draw()
check(draws.cls > 0 and draws.print > 0, "the title screen draws without errors")

pressed[5] = true          -- X starts the game
env._update()
pressed[5] = nil
check(env.g.state == "play" and env.g.wave == 1 and env.g.score == 0,
  "pressing X starts the game from the title screen")

local cls_before = draws.cls
env._draw()
check(draws.cls == cls_before + 1 and draws.rectfill > 0 and draws.line > 0,
  "a play frame draws without errors")

local aim_before = env.g.aim_x
held[0] = true             -- left arrow
env._update()
held[0] = nil
check(env.g.aim_x < aim_before and env.g.aim_y == 64,
  "the left arrow moves the crosshair left")

mouse.x, mouse.y = 100, 50
env._update()
check(env.g.aim_x == 100 and env.g.aim_y == 50,
  "moving the mouse moves the crosshair")

local ammo_before = env.g.bases[1].ammo + env.g.bases[2].ammo + env.g.bases[3].ammo
local sounds_before = #sounds
mouse.b = 1                -- left click
env._update()
local ammo_after_click = env.g.bases[1].ammo + env.g.bases[2].ammo + env.g.bases[3].ammo
check(ammo_after_click == ammo_before - 1, "a left mouse click fires one counter-missile")
check(#sounds > sounds_before and sounds[#sounds] == 0,
  "a launch plays sfx 0")

env._update()              -- button is still held down
local ammo_after_hold = env.g.bases[1].ammo + env.g.bases[2].ammo + env.g.bases[3].ammo
check(ammo_after_hold == ammo_after_click, "holding the mouse button does not keep firing")
mouse.b = 0
env._update()

env.g.snd_boom = true      -- pretend the logic just made an explosion
sounds_before = #sounds
env._update()
check(env.g.snd_boom == false and #sounds > sounds_before and sounds[#sounds] == 1,
  "an explosion flag plays sfx 1 and clears the flag")

pressed[5] = true          -- X fires in play
env._update()
pressed[5] = nil
local ammo_after_x = env.g.bases[1].ammo + env.g.bases[2].ammo + env.g.bases[3].ammo
check(ammo_after_x == ammo_after_hold - 1, "pressing X in play fires one counter-missile")

pressed[4] = true          -- Z fires in play
env._update()
pressed[4] = nil
local ammo_after_z = env.g.bases[1].ammo + env.g.bases[2].ammo + env.g.bases[3].ammo
check(ammo_after_z == ammo_after_x - 1, "pressing Z in play fires one counter-missile")

env.g.state = "over"
env.g.score = 300
env._draw()
check(draws.cls > cls_before, "the game over screen draws without errors")

pressed[4] = true          -- Z restarts
env._update()
pressed[4] = nil
check(env.g.state == "play" and env.g.score == 0 and env.g.wave == 1 and
      env.city_count(env.g) == 6, "pressing Z restarts from the game over screen")

-- ------------------------------------------------------------
print("")
print("All " .. checks .. " checks passed.")
