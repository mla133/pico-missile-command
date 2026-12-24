# Missile Command for PICO-8

A tiny Missile Command style game for the PICO-8 fantasy console. It uses
PICO-8's 128x128 screen, its 16-color palette, its built-in font, and two
built-in sound effects. It has no external assets.

## Files

- `missile_command.p8` - the cartridge. This is a normal PICO-8 `.p8` text
  cart with a Lua section and two sound effects. All game code is in one
  Lua section, in two parts: pure game logic first, then input, drawing,
  and sound.
- `check.lua` - a plain Lua test script that stubs the PICO-8 functions
  and tests the game logic.
- `README.md` - this file.

## How to open it in PICO-8

1. Put `missile_command.p8` in a folder that PICO-8 can read. The easiest
   way is to copy it into the PICO-8 application folder (the same folder
   that has the `pico-8` program).
2. Start PICO-8 from that folder:
   - Windows: run `pico-8.exe` (or type `pico-8` if it is on your PATH).
   - Linux: run `./pico-8` (or `pico-8` if it is on your PATH).
3. At the PICO-8 prompt, type:

   ```
   load missile_command.p8
   run
   ```

   `load` reads the cart. `run` starts it. CTRL-R also runs or restarts it.

If PICO-8 cannot find the file, type `folder` at the prompt to open the
PICO-8 drive folder, copy the `.p8` file there, and try `load` again.

## Controls

- Arrow keys: move the crosshair.
- Mouse: move the mouse to move the crosshair. The crosshair follows the
  mouse when the mouse moves, then the arrow keys can move it again.
- Z or X: fire one counter-missile from the nearest base that is alive and
  has ammo. Each fresh key press fires once; holding the key does not repeat.
- Left mouse click: fire one counter-missile.
- On the title screen or game over screen: press Z or X to start or restart.

The crosshair is white when at least one base has ammo. It turns grey when
all bases are empty.

## Rules

- Six cities sit along the bottom. Three bases sit left, middle, and right.
  Each base starts with 10 counter-missiles.
- Enemy missiles fall from the top toward living cities and bases. Each
  wave has more enemies, faster enemies, and a shorter gap between spawns.
- A counter-missile flies to the crosshair point at the moment you fire.
  It then becomes an explosion that grows and then shrinks.
- An explosion destroys an enemy missile when the missile's bright tip is
  inside the explosion circle. You score 100 points for each enemy
  destroyed. The score is capped at 32700 so it fits PICO-8's number range.
- When two explosion circles touch, both explosions disappear.
- An enemy that reaches the ground destroys the city or base it hits. A
  ground hit also makes an explosion of its own. Cities that are already
  destroyed cannot be destroyed again.
- A wave ends when all of its enemies have been spawned and are gone. After
  a short pause, the next wave starts.
- At the start of each new wave, living bases get their ammo back. Destroyed
  bases stay destroyed.
- The game ends when all six cities are destroyed. Press Z or X on the game
  over screen to play again.

## On-screen display

- Top row: `SCORE`, `WAVE`, and `CITIES` (the number of cities still alive).
- Small yellow bars above each base: one bar per counter-missile left in
  that base.
- A destroyed city or base turns into grey rubble.

## Sound effects

Two PICO-8 SFX are defined in the cart:

- SFX 0: a short rising launch sound.
- SFX 1: a noise burst with falling volume for explosions.

## Check script

The game logic is in functions that do not draw anything. You can run the
logic with a normal Lua 5.4 or 5.3 interpreter from this folder:

```
lua5.4 check.lua
```

or, if your Lua is named `lua`:

```
lua check.lua
```

The script reads the Lua code out of `missile_command.p8`, replaces the
PICO-8 functions with stubs, and checks the cart header, the sound effect
data, and the game logic. It tests:

- a new game starts on the title screen;
- enemy missiles spawn and move down;
- more enemies arrive over several seconds;
- firing uses the nearest base with ammo;
- ammo goes down by one per shot, and firing fails when all bases are empty;
- a counter-missile flies from its base, bursts at the crosshair, and
  destroys an enemy;
- the score goes up by 100 for each destroyed enemy;
- the explosion grows and then shrinks, and reaches its maximum radius;
- a ground hit destroys a city (and another test destroys a base);
- touching explosions cancel each other;
- the game ends when the last city is gone;
- clearing a wave starts a harder next wave and refills living bases;
- the PICO-8 front end runs through its stubs: X starts the game, the
  arrow keys and mouse move the crosshair, a click and the X and Z keys
  fire once, Z restarts,
  the title, play, and game over screens draw, and SFX 0 and SFX 1 are
  requested at the right moments.

### What was checked, and what was not

I ran the check script with Lua 5.4.7. All checks passed.

I could not run PICO-8 here, so these things are not verified in PICO-8:

- how the game looks on the real 128x128 screen;
- the actual mouse position offset and mouse feel;
- the sound effect timings and volume;
- PICO-8's token count, compressed code size, and speed limits;
- whether the `.p8` loader accepts this file on your PICO-8 version.

The code sticks to standard PICO-8 calls: `_init`, `_update`, `_draw`,
tables, `cls`, `print`, `line`, `circ`, `circfill`, `rect`, `rectfill`,
`pset`, `btn`, `btnp`, `stat`, `poke`, `sfx`, `rnd`, `flr`, `sqrt`, `abs`,
`min`, and `max`. It uses standard Lua syntax, not PICO-8 shorthand.

## Notes for beginners

- PICO-8 uses fixed-point numbers from about -32768 to 32767.999. This is
  why the score has a cap of 32700.
- Strings written in lowercase in the cart, such as `"score"`, print as
  uppercase letters in PICO-8's built-in font. That is why the on-screen
  text looks uppercase.
- To tune the game, edit the constants at the top of the Lua section:
  `AMMO_PER_BASE`, `COUNTER_RADIUS`, `BLAST_SPEED`, `KILL_SCORE`, and
  `WAVE_DELAY`.
- In `start_wave`, the spawn interval and enemy speed ranges control the
  difficulty curve.
