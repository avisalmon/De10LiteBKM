# Stage 2: lesson list (draft, agreed topics)

Stage 2 is the teaching track: nand2tetris on the DE10-Lite, from gates up to a CPU and a screen, in real
Verilog with the AI as a mentor. Every lesson gets its own HTML tutorial page and a practice of some kind (the
nature of the practice differs per lesson). The DE10-Lite and its shield are assumed throughout. Lessons marked
`+` are board-specific additions to the nand2tetris projects.

Status (history; the current state is in "The current model" below): lesson 0 built (`lessons/00_setup/`, verified on the board 2026-10-24). Lesson 1 (= 0.1, folder
`01_what_is_fpga/`) built 2026-10-24: slides, the board hunt (13 challenges, checked by the board) and a quiz in the
chat; no design task. Part 0's lessons 0.1-0.5 live in folders `01`-`05`. The Quartus-by-hand lesson 2 (`02_first_project/`) was built 2026-10-25 and deleted the same day (no Quartus window in the course; it is in git history). Lesson 2 (= 0.3, `02_first_simulation/`, the door alarm) built 2026-10-25 as lesson 3 with ModelSim by hand, then reworked the same day under the no-windows rule: a buggy door alarm (`armed & door | window`, an operator-precedence bug); the chat runs every simulation (`sim.py`) and opens only ModelSim's wave view (`sim.py --gui`), where the student finds the wrong moment; they fix the design in VS Code, then add the 2 missing truth-table rows to the testbench (a checker runs it against 2 wrong designs only those rows catch), then the board (SW2/SW1/SW0 -> LEDR0, built and loaded by the chat) and a quiz. It also introduces the loop every later lesson uses: write, simulate, build and load, try it. The rest is the agreed topic list;
each lesson is discussed with Avi before it is built.

## The current model (decided with Avi, 2026-12-18 and 2026-12-27)

This replaces the older models below wherever they disagree.

- **The page leads, the chat coaches (2026-12-18).** Each lesson is an external, interactive, scrolling HTML page
  in the browser (`lesson.py open N [chapter] --lang he|en`): theory, animated illustrations, clickable demos,
  Hebrew and English with a switch (code and commands always English). At a task the page shows a "Now in VS Code"
  card with the words to tell the chat. The chat never writes the student's code: hints only.
- **The first four lessons are done in the Quartus window (2026-12-27).** Lesson 1 was tried with the chat running
  every tool: it worked, but the student never saw what simulate / compile / program mean. So lessons 1-4 are
  "old school": each one has a **ready, working starter project** (a folder with its `.qpf`, copied by
  `lesson.py start N`; no `.qar` to restore, no new-project wizard, no device or pin setup). The student
  double-clicks the `.qpf`, **edits the code in Quartus's own editor**, presses Compile, looks at the RTL Viewer,
  and programs the board with the Programmer, by hand. The chat stands beside them: explains each window, reads
  Quartus's reports and messages from disk when something fails, checks the saved file with the lesson's checker.
  First burn the starter as it is (it works), then make the change that teaches the idea.
  1. **Switches, LEDs and gates.** Starter: 10 wires, SW -> LEDR. Change: AND, OR, XOR, NOT and a 2:1 mux.
  2. **The 7-segment display.** Starter: a 4-switch to 7-segment decoder with one small, visible bug (one wrong
     row in the `case`). Find the broken digit on the board and fix it.
  3. **A one-second tick and a counter on the 7-segment display.** Several blocks (tick, counter, decoder) in a
     hierarchy, some complete, some for the student to finish. A page explains each part. Ideas: counters,
     counting clock cycles, hierarchical design.
  4. **A state machine, and Signal Tap.** How to teach a state machine, plus Signal Tap: how to debug and follow
     signals inside the running chip.
  After lesson 4 the course moves to text: from here the chat runs the tools (`sim.py`, `new_project.py`,
  `de10.py`), explaining the project's structure and files (`src/`, `sim/`, `.qpf`/`.qsf`, the pin table) as it goes.
  The door-alarm simulation lesson fits there as the first text lesson.
- **Built 2026-12-27 (overnight), status:**
  * `01_what_is_fpga/` (project `first`): rebuilt for Quartus by hand, burned and checked on the board in the GUI.
  * `02_seven_segment/` (project `seg`): `hex7seg.sv` with digit 6 missing segment a (it looks like b); task 1 find it on
    the board and fix it, task 2 a second `hex7seg` copy for SW[7:4] on HEX1 (the multiple-driver trap). Checker
    `check_seg.py --fix|--hex1`. The buggy starter was compiled and programmed through the GUI.
  * `03_counter/` (project `count`): `tick_gen` (complete), `counter` (counts but never wraps; carry stuck at 0),
    `hex7seg`, `count_top`; task 1 wrap at MAX, task 2 the carry (`en && value == MAX`) and a tens counter (MAX 5) on
    HEX1 = 00..59. Checker `check_count.py --wrap|--tens` (TICKS = 4 in simulation; catches a carry without `en`). The
    starter and the answer both compile; on the board, Signal Tap read the starter's counter going 1 -> 6 in ~5 s
    (2026-12-28), but nobody has looked at the displays yet.
  * `04_fsm/` (project `lock`): a combination lock 3 1 4 whose state machine is right but `enter = ~KEY[1]` is a level,
    so it steps every clock while KEY1 is held; Signal Tap is ready in the project (`lock.stp`: KEY[1], SW[3:0], the four
    state bits; trigger KEY[1] falling). Task 1 `press_detect` (sync, debounce, edge; provided), task 2 a fourth digit
    (3 1 4 1). Checker `check_lock.py --edge|--four`. The starter and the answer compile with Signal Tap connected.
    State Machine Viewer tour on the page (real shots, 2026-12-28); an immediate Signal Tap capture read the starter
    on the chip. **Still to do with a person at the board:** a real capture of a KEY1 press (the page shows a drawing
    meanwhile, matched against simulation). Everything that needs hands: [course_manual_checks.md](course_manual_checks.md).
  * The door alarm became lesson 5, `05_first_simulation/` (its coach has a header saying so).
  * Pages are generated: `python scripts/lesson_page/build.py lessons/NN_x` from `page_src/` (meta.json, body.html,
    lesson.js) with the shared `scripts/lesson_page/base.css|base.js`; `node scripts/page_check.mjs <page> --lang he|en`
    steps every tour in headless Edge. Screenshots: `scripts/gui_drive.ps1` (real mouse/keys, PrintWindow captures).
- **No magic phrases (2026-12-27).** A student won't know what to tell the chat: they say "what now?", "done", "it
  doesn't work", or ask anything. Pages say only "back to the chat: *what now?*". Each `coach.md` has a "Where is the
  student?" table: the chat reads the evidence on disk (work folder exists, `.sof` newer than the source, the source
  changed from the starter, the checks passed) and leads from there, saying in one line what it saw.

## How a lesson works (agreed 2026-10-24, reshaped 2026-10-25)

**The model since 2026-10-25: the chat is the teacher, VS Code is the classroom.** It replaces "two windows side by
side" and "slides for self-study" below wherever they disagree.

- The student stays in VS Code and talks to the chat ("what now?"). The chat knows their personal progress (lesson,
  step, and short notes on what they found hard) and leads the lesson as a conversation, following `coach.md`.
- A lesson is a sequence of moments: **lecture** (the chat opens the slides inside VS Code and goes through them
  with the student), **reading code** (a ready file with comments, explained together), **tasks** (change the
  behaviour, find a bug, add a feature: the chat hints and guides but never writes the student's code),
  **build and burn** (the chat compiles, tests and programs the board when the student is done), **waves** (the
  chat may open ModelSim's wave window with the signals it chose), and **checking understanding** by talking.
- Understanding over syntax and procedures. More fun.
- Slides are the chat's teaching aid: shorter and more visual; still useful to review alone.
- No completion codes: the chat tracks progress in `my_designs/lessons/`.
- Slides open in a VS Code tab through the course's own small extension (`tools/vscode-course`, installed by
  `scripts/course_extension.py install` in lesson 0); `scripts/lesson.py open N slide` asks it, and falls back to
  the browser when no VS Code tab answers.
- Lessons 0-2 reshaped to this model on 2026-10-25: their coach.md files are scripts of moments (lecture slide by slide, read code together, task, build and burn, waves, check understanding by talking), lesson 0 installs the slide viewer, and the slides say "the chat is your teacher". The slides themselves were not shortened yet.

The original model (2026-10-24), kept for the parts still true:

- **Two windows side by side.** The HTML page teaches: it has illustrations, explanations, what to do in VS Code,
  and how to tell that you succeeded. VS Code, with Claude Code on this same repo, coaches: it runs the tasks with
  the FPGA, checks the work and gives hints.
- **Self-contained.** Each lesson holds everything it needs: the HTML page with all the explanation, plus all code,
  checkers and prompt instructions used in VS Code.
- **Progress is tracked in localStorage.** The site is static, so it has no server or accounts.
- **No shared template.** Lessons differ in shape and in task. Each lesson is agreed in chat first (its nature,
  its task, how success is checked) and only then built. One lesson at a time.
- **Lesson 0 comes first:** set up the system (Quartus etc.) and confirm everything is ready for learning.
  Stage 1 (the install guide) *is* lesson 0: the full install lives in lesson 0, and the start page's stage 1
  links to it.
- **The chat drives the whole experience.** The student says "teach me" or "what's next" in VS Code. The chat
  knows where they are, opens the lesson page in the browser when it is relevant, and coaches the task.
- **Every lesson page is a slide presentation for self-study.** The slides hold all the information (no speaker
  notes, no video for now). If Avi later records a lesson, it goes on YouTube and gets embedded then.
- **Files:** `lessons/NN_name/` holds `index.html` (the slides), `coach.md` (Claude's instructions for the lesson),
  and the lesson's code and checkers. The student's own work goes in `my_designs/lessons/NN_name/` (git-ignored).
- **Coaching:** one `lesson-coach` skill. "start lesson N" makes it read that lesson's `coach.md`.
- **Progress, two sides:** in VS Code, Claude tracks progress in a file under `my_designs/`. On the page,
  localStorage. (Completion codes were dropped on 2026-10-25: the chat tracks progress.)
- **Simulator: ModelSim** (ModelSim-Intel Starter, installed with Quartus 17.1) for all lesson tests.
- **The board from day 1** (decided 2026-10-25, after weighing a simulation-first start): every student has the
  DE10-Lite from lesson 0, and every lesson ends on the board. Simulation still comes first in each lesson, but the
  board is never optional. Seeing it work for real is the better experience.
- **No Quartus or ModelSim windows** (decided 2026-10-25, replacing the "by hand in the GUI" lessons): Quartus and
  ModelSim run hidden behind the course's commands (`new_project.py`, `sim.py`, `de10.py`). All teaching is in the
  slides and the chat, all practice in VS Code. Waveforms are shown in VS Code, not in the ModelSim window. No
  lessons on device selection or pins: ports use the board's names (`SW`, `LEDR`, `HEX0`...) and `new_project.py`
  fills in the pins. Get to logic fast: pure engineering.
  * Done: lesson 2 (Quartus by hand) deleted; the door-alarm lesson reworked without the ModelSim window and renumbered
    lesson 2 (`02_first_simulation/`), keeping the design, the bug, the waveform and the testbench checker. Planned: after lesson 1 go straight to
    Part 1, teaching Verilog basics and the simulate / build / program loop inside the first logic lessons.
  * Decided: waveforms may be seen in ModelSim's wave window (the one window that is OK); the other session
    reworks lesson 3; the door-alarm lesson becomes the new lesson 2 (folder `02_first_simulation/`).

## Two paths, one trunk

```
Parts 0-3 (shared trunk: tools, gates, arithmetic, sequential logic, RAM)
        |
        +-- Path A: the CPU (Parts 4-6, nand2tetris projects 4-6)
        |
        +-- Path B: retro game development with sprites (Parts G1-G5)
```

Everyone takes the trunk. After Part 3 the student picks a path (or does both). The split comes just before
the CPU.

# Shared trunk

## Part 0: Tools and the board
Several small lessons, slow pace for high school.
- 0.1 What an FPGA is, and a tour of the DE10-Lite and the shield
- ~~0.2 First project in Quartus: a switch drives an LED (pins, compile, flash)~~ dropped 2026-10-25: no Quartus window, no pins
- ~~0.3 First ModelSim simulation in its window~~ becomes simulation from the chat, waveform in VS Code (the door-alarm lesson)
- 0.4 Verilog basics: module, ports, wire, assign, instantiation
- 0.5 The AI as a mentor: how to ask for hints, how it checks your work

## Part 1: Boolean logic (nand2tetris project 1)
- 1.1 Boolean algebra and truth tables; Nand as the universal gate
- 1.2 Not, And, Or from Nand (structural Verilog) → switches and LEDs
- 1.3 Xor
- 1.4 Mux and DMux
- 1.5 Buses and multi-bit gates: Not16, And16, Or16, Mux16
- 1.6 Multi-way gates: Or8Way, Mux4Way16, Mux8Way16, DMux4Way, DMux8Way
- 1.7+ The 7-segment display: a decoder module, used from here on to show values

## Part 2: Boolean arithmetic (project 2)
- 2.1 Binary numbers and two's complement
- 2.2 HalfAdder and FullAdder
- 2.3 Add16 and Inc16 → switches in, sum on the 7-segment display
- 2.4+ Counters
- 2.5+ State machines
- 2.6 The Hack ALU: control bits and flags → choose the operation on switches, result on the 7-segment display
- 2.7+ From structural to behavioral Verilog: the same ALU written with + and case

## Part 3: Sequential logic (project 3)
- 3.1 Clocks, time and the DFF; always @(posedge clk)
- 3.2+ The real clock: 50 MHz, clock dividers, and button debouncing → a blinking LED and a step button
- 3.3 Bit and Register → load with a button, show on LEDs
- 3.4 RAM8 and RAM64 from registers
- 3.5 RAM512 to RAM16K, and why real FPGAs use block RAM (M9K)
- 3.6 The program counter (PC) → counting on the 7-segment display

# Path A: the CPU

## Part 4: Machine language (project 4)
- 4.1 The Hack machine: A-, C- and D-registers, memory map
- 4.2 Hack assembly: Mult.asm (runs in the CPU emulator)
- 4.3 Memory-mapped I/O: screen and keyboard; Fill.asm
- 4.4+ How Hack's screen and keyboard map onto the shield's LCD and game pad

## Part 5: Computer architecture (project 5)
- 5.1+ The display controller: a video signal from a memory buffer. Focus on VGA; the screen mirror (to the
  LCD) is given as a ready module.
- 5.2 Memory: RAM, screen and keyboard in one address space → pixels drawn by switches
- 5.3 The CPU: decoding and running instructions
- 5.4+ Debugging the CPU on hardware: single-stepping, registers on the 7-segment display
- 5.5 The computer: CPU + ROM + memory → Fill.asm running on the board, game pad fills the screen
- 5.6+ Loading programs: ROM .mif files, and swapping programs without recompiling

## Part 6: The assembler (project 6)
Software, recommended in Python. Needs a link to a Python course, or assumes prior Python knowledge.
- 6.1 Symbols, parsing, and a two-pass assembler (in Python)
- 6.2 Writing your own program end-to-end: assembly → your assembler → your CPU on the board

## Beyond the course: further investigation (projects 7–12)
The course stops at Part 6 and demos with the assembler. The rest is pointers for the student to explore on
their own; no lessons are planned.
- 7 VM I: stack arithmetic
- 8 VM II: program control
- 9 The Jack language: write a small game
- 10 Compiler I: syntax analysis
- 11 Compiler II: code generation
- 12 The operating system
- Stretch idea: a Jack game running on your own CPU, played with the game pad

# Path B: retro game development (sprites)

Pure hardware games: no CPU, the game is state machines, counters and memories drawing straight to VGA (mirrored
to the LCD by a given module). Builds on the trunk's counters, state machines and block RAM.

## Part G1: Pixels on the screen
- G1.1+ VGA timing: pixel clock, hsync, vsync, x/y counters (the LCD mirror is given as a module)
- G1.2+ Drawing with logic: color bars, a rectangle, a grid from x/y comparisons
- G1.3+ Motion: a frame tick, position registers, a bouncing box

## Part G2: Input and game state
- G2.1+ The game pad: reading buttons, debouncing, edge detection
- G2.2+ Moving a player with the game pad; screen bounds
- G2.3+ The game as a state machine: title, play, game over

## Part G3: Sprites
- G3.1+ Sprites in ROM: picture to .mif, drawing a sprite at (x, y)
- G3.2+ Transparency and color palettes
- G3.3+ Animation: frame sequences, flipping
- G3.4+ Many sprites: priority and layers
- G3.5+ Collision detection: bounding boxes and pixel overlap

## Part G4: The game world
- G4.1+ Tile maps and backgrounds (tile ROM + map RAM)
- G4.2+ Scrolling
- G4.3+ Text and score: font ROM, a BCD score on screen and on the 7-segment display
- G4.4+ Randomness: an LFSR for enemies and surprises

## Part G5: Final project
- G5.1+ Designing a game: rules, state machine, sprite list, memory budget
- G5.2+ Building it (Pong, Breakout or Space Invaders style)
- G5.3+ Polish and showcase: timing and resource reports, playtesting
