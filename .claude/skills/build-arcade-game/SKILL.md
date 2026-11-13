---
name: build-arcade-game
description: >
  Build a playable arcade game in Verilog on the DE10-Lite with the LCD / game-pad shield (Pac-Man, Snake, Breakout,
  Space Invaders, Tetris, a maze game...): screen layout, a per-frame game-logic state machine, tile movement,
  enemy AI, sprites drawn from math and bitmaps, score text, buzzer sound, joystick input, and testing it without
  hands (a self-playing testbench that renders frames; USB letters to play the real board). Proven with Pac-Man,
  Space Invaders and Snake.
  TRIGGER: "make a game", "build a game", "arcade game", "pacman", "pac-man", "snake", "breakout", "tetris",
  "space invaders", "pong", "maze game", "ghosts", "game on the screen", "play on the board".
---

# Build an arcade game

Proven on the board (2026-10-24): **Pac-Man**, the arcade maze (28 x 31 tiles, 244 dots), four ghosts with the
arcade's targeting, scatter/chase, frightened mode, eyes going home, levels, lives, high score, the intro tune.
9,504 LEs (19 %), 8 multipliers, timing met at 25 MHz; built from scratch in one session, tested in simulation and on
the board without a human. The project, its three pages and its review log: `projects/pacman/` (the `make-project`
standard); a private try-out can live in `my_designs/<game>/` (git-ignored).

Proven again (2026-10-29): **Space Invaders**, remade from the arcade's own program: 55 invaders marching one per
frame, shields bitten pixel by pixel, three kinds of bomb, the saucer, the attract mode with its demo game, the DIP
switches. 7,170 LEs (14 %), no multipliers, no frame buffer; 89 checks over 89,600 game steps in simulation, and ten
board presets pixel-exact against the simulation (0 of 76,800 pixels differ). `projects/invaders/`; how to remake an
arcade original is below.

Proven a third time (2026-11-13): **Snake**, a garden Snake for children designed from scratch: a rainbow snake that
glides over a 24 x 16 lawn of 12-pixel cells, eight kinds of fruit, a star, levels, hearts, a title with a silent
self-playing demo, an autopilot, no walls (SW0) and slow (SW1). No CPU, no frame buffer, 7,101 LEs (14 %); 100 checks,
the rules checked after each of 15,190 game steps, ten board presets pixel-exact, written into the flash.
`projects/snake/`; what a grid game with a body adds is below.

## The plan (same for every game)

```
projects/<game>/assets/make_*.py   Python writes the tables: tile map (as a .sv case table), pictures ($readmemb file)
projects/<game>/src/<game>_top.sv   board: pll25, Screens_dispaly, gamepad, debounce, debug_link, jtag_uart
                 src/<game>_logic.sv  the game: one update per frame
                 src/<game>_draw.sv   the screen: a colour for every pixel, from the game state
                 src/<game>_sound.sv  buzzer effects
                 sim/tb_<game>.sv     plays the game, renders frames to PPM, checks rules
python scripts/new_project.py projects/<game> <game>_top --lib display gamepad debug font sevenseg debounce
```
`src/extra.qsf`: `set_global_assignment -name MISC_FILE assets/<pic>.bin` (so the .qar carries the data files).
Loop: `python scripts/sim.py projects/<game>/sim/tb_<game>.sv` -> look at the PPMs -> `de10.py build` -> `program`
-> play over USB + `de10.py screen` / `cam` -> hand the joystick to the user.

## Screen

* The scan is 640 x 480 at 25 MHz (`pxl_x`, `pxl_y`); the debug capture and a sensible art grid are **320 x 240**:
  `lx = pxl_x[9:1]`, `ly = pxl_y[8:1]` (each art pixel = 2 x 2 scan pixels).
* The LCD panel is 800 x 480: the picture fills the middle 640 columns, the 80-column strips at each side are never
  written and show **white**. Not a bug in your game; the screen capture shows only the picture.
* 8 x 8 tiles on the 320 x 240 grid = 40 x 30 cells. Pac-Man: maze 224 wide in columns 48..271, panels of 6 text
  cells each side; the maze is 248 tall, so 4 rows are cut top and bottom (`my = ly + 4`).
* Memories answer one clock late: address them with the **next** scan pixel, `nx = pxl_x + 1`, decide the rest
  from the current pixel (see `build-rom`). Pictures: `$readmemb` with 2-digit entries for a 2-bit ROM (hex into a
  2-bit ROM = one warning per line, 61,000 warnings).
* Layers in one `always_comb` priority chain: sprites (front) -> player -> text -> items -> walls -> black.

## Game logic: one update per frame

* `tick` = the falling edge of `VGA_VS` in the 25 MHz domain (inside the vertical blank: 28,000 clocks before
  the first visible pixel, 35 of the 45 blank lines; the other 10 are before the sync, gotcha 38. A whole Pac-Man
  frame update takes a few hundred; the accelerometer cube's 3D math takes under 950).
* A design with no frame buffer that draws from numbers (lines, a shaded cube, an arrow) is the same idea taken
  further: one sequential math engine in the blank (one shared multiplier, divider, square root, CORDIC) writes the
  draw unit's parameters, and the pixel pipeline reads them live. `projects/accel_cube` is the worked example, with
  the bit-exact model that proved it (`make-project`).
* **Game states** (a frame counter `gtimer` per state): ATTRACT ("PUSH START") -> FILL (rewrite the level RAM, 1024
  clocks) -> READY (2 s; 4.3 s with the intro tune) -> PLAY -> FREEZE (ghost eaten, 0.5 s) / DYING (1 s) -> DEATH
  (animation) -> READY or GAME OVER; LEVEL (maze flashes) -> FILL.
* **Micro-sequencer** inside PLAY: one actor at a time, one pixel step at a time, a few clocks per step: load the
  actor's registers, ask the tile table about the next tile (one query port, answer next clock), move, write back,
  then a collision pass, then timers. Sequential is small and easy to debug; the frame has time to spare.
* Start the level RAM fill after `locked` (writes before the PLL locks are lost, gotcha 6).

## Tile movement (any maze or grid game)

* Position in pixels; tile = `x >> 3`; **decisions only at the tile centre** (`x[2:0] == 4 && y[2:0] == 4`),
  between centres keep going. Reversing is allowed anywhere.
* Player: remember the last direction asked for (`want`); at a centre take it if that tile is open, else keep going,
  stop if the way ahead is a wall. This makes turning before the corner work, as in the arcade.
* Speed without fractions: `acc += speed` (1/16 pixel per frame), move `acc >> 4` pixels this frame (0..2).
  Pac-Man numbers (60 fps, 8-pixel tiles): Pac-Man 16 (18 with frightened ghosts), ghosts 15 (16-17 later levels),
  ghosts in the tunnel 7, frightened 8, eyes 32, in/out of the house 8.
* Tunnel: the row is open past the edges; `x = (x == 0) ? 223 : x - 1`. Out-of-maze tiles count as walls elsewhere.
* Collisions by pixel distance (`|dx| <= 4 && |dy| <= 4`), not "same tile": two actors crossing can swap tiles in
  one frame and never share one.

## Enemy AI (the arcade's ghost rules, reusable for any chaser)

At each tile centre a ghost tries up, left, down, right (that order breaks ties), never backwards, never into a
wall, and takes the open way whose next tile is **closest (squared distance) to its target**:

| Ghost | Chase target | Scatter corner |
|---|---|---|
| Blinky (red) | Pac-Man's tile | top right (25, -3) |
| Pinky (pink) | 4 tiles ahead of Pac-Man (facing up: also 4 left, the arcade bug) | top left (2, -3) |
| Inky (cyan) | the point 2 ahead of Pac-Man, doubled away from Blinky: `2*P2 - B` | bottom right (27, 31) |
| Clyde (orange) | Pac-Man if 8+ tiles away, else his corner | bottom left (0, 31) |

* Mode timer: scatter 7 s, chase 20, scatter 7, chase 20, scatter 5, chase 20, scatter 5, chase forever; every
  mode change reverses all ghosts. Paused while frightened.
* Power pellet: ghosts reverse and turn blue for 6 s (less each level; flashing the last 2 s); they pick a random
  open way at each centre (LFSR). Eaten: 200, 400, 800, 1600; the eyes target the door, then enter, then leave.
* House: states HOUSE -> LEAVE (to the door's x, then up) -> ACTIVE -> EYES -> ENTER -> LEAVE. Moves inside the
  house ignore walls. Release: Pinky at once, Inky after 30 dots or 4 s, Clyde after 60 dots or 8 s.

## Sprites from math (no picture memory)

* Centre on a half pixel: `dx2 = 2*(mx - x) + 1` (odd numbers), a 13-pixel disc is `dx2*dx2 + dy2*dy2 <= 169`.
* A wedge (Pac-Man's mouth, a pie, a radar) with half-opening `t` in any direction: rotate into (a = along, b =
  across) and test `a*sin(t) > |b|*cos(t)` (x16 integers). Works up to 180 degrees, so the death animation is the
  same test with `t` growing to 180.
* Small bitmaps as a function returning a row: `function [13:0] body_row(input [3:0] r, input frame)`; animate
  with `frame[3]`. Eyes: two whites shifted one pixel toward the direction, pupils at the leading edge.
* Every sprite gets its own module instance (`ghost_sprite` x 4 with a colour parameter); the draw module ORs and
  prioritises the `hit` outputs.

## Text, score, numbers

* `font8x8` (`--lib font`): one instance, fed by whichever text layer covers the pixel (panel on the screen's grid,
  messages on the maze's grid). Strings: `function [7:0] str6(input [47:0] s, input [2:0] i) = s[8*(5-i) +: 8]`.
* Keep score, high score and level in **BCD**: a 6-digit BCD adder (digit + digit + carry, +6 when > 9) means no
  dividers anywhere; the 7-segment shows the same digits (`seven_segment` per nibble, blank leading zeros).
  BCD numbers compare correctly as plain binary (high score).

## Sound on the buzzer

The shield's buzzer (ARDUINO_IO[12] in the lib layout) takes a square wave: count to `half = 25e6 / (2 * f)` and
toggle. Set `half` once per frame from the highest-priority running effect: death (falling warble), a tune (table
of {half, frames}, a 1-frame gap between notes), ghost eaten (rising sweep), power, dot ("waka": two pitches,
alternating order per dot). The Pac-Man intro: B4 B5 F#5 D#5 B5 F#5 D#5 / C5 C6 G5 E5 C6 G5 E5 / again on B /
D#5 E5 F5 F5 F#5 G5 G5 G#5 A5 B5, 8 frames per 16th, 256 frames in all.

## Input

* Game pad at 50 MHz (`gamepad`, `debounce`), two flip-flops into the 25 MHz game domain (slow levels: enough).
* Every switch through two flip-flops as well, even those that only feed `debug_link`'s status line: Snake's review
  found its switches going there straight from the pins. The testbench cannot see that (the top is outside it).
* Start = the pad's Start or KEY0; directions: one at a time, a fixed priority.
* **USB letters** for testing (read `rx_valid` / `rx_data` in the top; debug_link already uses ? F f B b):
  u l d r steer, s start (hold the request until the next tick), p pause, i invincible, m mute.

## Remaking an arcade original (Space Invaders)

* **Sources, in this order**: the program itself (a commented disassembly: Computer Archeology's for Space
  Invaders), then the emulator's driver and layout files (MAME's `mw8080bw.cpp` and `invaders.lay`). Read the code,
  not the comments: they suggest a 12-entry demo table, and the code uses 10 (gotcha 55). Map the emulator's frame
  to yours before taking a number from it: MAME's is 224 x 260 (gotcha 52). The spec lists every number as taken,
  assumed, chosen or left out, with its source.
* **Keep the arcade's coordinates and its arithmetic.** Space Invaders' are bytes and wrap: a rack with its left
  columns gone has its reference below 0, and one with its bottom rows gone passes line 255. Take every comparison
  with a reference modulo 256, in the RTL and in the testbench's models (gotcha 53).
* **A portrait picture on a landscape screen**: the arcade's 224 x 256 stands at lx 48..271 of the 320 x 240 grid,
  showing its lines 8..247 (0..7 and 248..255 never hold anything). One bit per pixel; the colour comes from the
  overlay's bands, as from the arcade's cellophane.
* **One answer for the screen and the game.** `inv_layers` says which objects are lit at a pixel. `inv_draw` asks it
  at the beam; `inv_logic` asks a second copy (461 LEs) at a probe point, a few pixels per step. The shot hits
  exactly what the screen shows, and no pair of objects is ever compared: probe the pixels in front of the shot.
* **A step budget.** One game step per frame, by a micro-sequencer, inside the blank. Add up every state's longest
  path (1,351 clocks) against the blank's 28,000; the testbench measures the longest real step (1,064) and checks
  that `busy` falls before the picture starts.
* **Many objects, few registers.** The arcade moves one invader per frame. Two rack references and a cursor do the
  same: invaders before the cursor are drawn at the new reference, the rest at the old one.
* **Pictures that get bitten**: the shields live in a true dual-port M9K, one 16-bit word per column. Port A is the
  sequencer's (read, clear the bits under a burst, write back), port B the screen's (it asks with the next pixel's
  column, because the RAM answers a clock later).
* **Presets over USB** (`de10.py send 0` .. `9`): reset as at power-up, run N game steps at full speed with the
  invincible demo player, then pause (LEDs: fast-forward, paused, invincible). The testbench renders the same
  presets, so `de10.py screen` must equal the simulation's picture pixel for pixel: the whole game checked on the
  board with no hands.

## A grid game with a body (Snake)

* **The body lives in the grid, as a doubly linked list.** One word per cell in a true dual-port M9K (`ram_tdp`,
  512 x 8, address {y, x}, 0 is grass): a body cell holds `out` (the way to the next bead toward the head), `in`
  (toward the tail) and its colour (`seq`, written once when the bead is born). Only the head and the tail are
  registers. A move clears the tail's cell, reads the new tail's word to learn where it goes next and writes the
  new head: three writes and one read however long the snake. "Is this cell the snake?" is one read, for the crash
  test and for every pixel; a ring of positions would need a search of up to 384. The screen draws each bead with
  a bar toward `out` and one toward `in`, so neighbours join.
* **Smooth motion from one number**: `phase += spd` every frame, 256 to a cell; the head is drawn `off` pixels past
  its cell, and the levels are just speeds (18 to 44 a frame).
* **Decide on arrival**: the next way and the crash are worked out as the head enters a cell, so it only ever slides
  toward a cell it knows is free, and a crash stops it in front of what it hit, where a child can see it.
* **Two turns kept**, each at right angles to the one before; a third press and a U-turn are dropped. Empty the
  queue whenever someone else steers (gotcha 59).
* **An autopilot in the hardware** for the title's demo, the presets and the testbench's long games: of the free
  cells in front, the one that is not a dead end and is nearest the star or the fruit, in at most 46 clocks.
* **No walls**: every distance counts the wrap (gotcha 60), and a sprite bigger than its cell wraps only along its
  way (gotcha 63).
* **Random places, then a scan**: up to 64 random cells, each read from the grid and kept 2 steps from the head; if
  none will do, a scan from cell 0 finds the first free one, so there is always a fruit while there is room.

## Testing without hands

* **Testbench** (`sim/tb_<game>.sv`): instantiate logic + draw, drive `tick` every ~600 clocks, render the screen
  like the board's capture (every 2nd scan pixel to a 320 x 240 PPM; start each line with `pxl_x = -1` so the
  memories are primed). Script: attract -> start -> READY -> moving and scoring -> 3,000 frames of random steering
  with the player invincible -> checks: no X in the state, every enemy left home, no enemy stalls for 8 frames
  while playing, the score grew, a life is lost when not invincible. Look at the PPMs (Pillow -> PNG).
* **Board**: `de10.py send s`, `send u`, ... then `de10.py screen x.png`; count pixels of a colour to check a
  message (yellow READY!, life icons). `de10.py cam` for the real LCD and the 7-segment.
* **A monitor** (an `always @(negedge clk)` block in the testbench) checks the rules after every game step: no X in
  the state, the counts agree, every live invader is on the screen (rule A), and a lit pixel picked from the
  testbench's own model of the rack is lit, by that invader, in the RTL's pixel logic (rule B). The test reads the
  monitor's counts after a `#1` (gotcha 50).
* **Count what the monitor checks.** A rule that never fires proves nothing: Snake's monitor had a rule for a star
  running out, and none ran out until a section made one (gotcha 61). Count each rule's cases and print the totals.
* **A bot that plays well.** Shooting the nearest invader lets Space Invaders' rack land. The bot that clears the
  wave plays the rack forward step by step, aims each shot where its invader will be, takes the edge columns first,
  and the test checks that every hit was the one it predicted, in the step it predicted (gotcha 51).
* **A mutation test** after every bug fix: put the old logic back once and run the new test; it must fail (the
  low-rack section: 1,631 of its checks fail; each of Snake's fixes in the testbench's reach: 1 or 2). A test that
  passes on the bug proves nothing.
* **Two lengths**: `-D QUICK` (82 checks, about 3 minutes) for `pytest` and CI; the full run (89 checks, 89,600
  steps, all ten presets) takes about 26 minutes. Snake's: 73 checks in about 25 seconds, all 100 in about 75.
* **The board matching the simulation is not the end.** Both run the same RTL, so their comparison cannot see the
  design's own mistakes: Snake's last review, after all ten presets matched, found six (four are gotchas 59-62).
  Read every source once more at the end (`make-project`).
* Then ask the user to play: joystick feel, sound, fun. Those only a human can judge.

## Traps met building Pac-Man, Space Invaders and Snake

* `inside` is a SystemVerilog keyword (set membership): a signal named `inside` is a syntax error.
* A comparison is as wide as its widest operand: `(a * b) > (c * d)` with 6-bit operands overflows. Assign the
  products to wide wires first (`wire signed [11:0] p = a * b;`).
* `f(x)[7:0]` (part-select of a function call) is illegal Verilog: assign the call to a wire, then select.
* In a clocked block, two non-blocking writes to the state register in one clock: the last wins. A "chose a way,
  go to MOVE" followed by "else try the next way" overwrote the choice; give every path exactly one assignment.
* Frightened ghosts move every other frame: a "did it move this frame" test reports them stuck; test over 8 frames.
* Quartus warns 16248 "VGA_HS/VGA_VS too close to ADC pins": the board's fixed layout; harmless here. The two
  Critical Warnings cite your top file's port lines, so a search for your own files finds them: name them as
  expected rather than writing that none comes from your files.
* `dist` (weighted random) is a SystemVerilog keyword too: three kinds of syntax error, none naming it (gotcha 49).
* An overlay band guessed instead of read from the emulator's layout file was 2 lines too tall (gotcha 52).
* 8-bit coordinates must wrap in y as well as x, or a low rack vanishes (gotcha 53).
* A turn the player queued outlived the autopilot: empty the queue whenever someone else steers (gotcha 59).
* In a field that wraps, every distance counts the wrap (gotcha 60), and a sprite bigger than its cell wraps only
  along its way (gotcha 63).
* A star stayed 361 frames, and the monitor rule that should have caught it never fired (gotcha 61).
* A shadow chosen by the line, not by what is drawn (gotcha 62).
