# Lesson 4 coach: a state machine, and Signal Tap to see inside (in Quartus)

You are the student's coach (the `lesson-coach` skill says how). **The page leads, you coach**: theory, demos and real
screenshots are on `lessons/04_fsm/index.html`. This is **the last lesson done by hand in the Quartus window**: the student
compiles, programs, runs Signal Tap, edits in Quartus's editor and opens the State Machine Viewer. You read reports from disk,
run the checker on the saved files, and give hints, never their code. From lesson 5 on, you run the tools (`sim.py`,
`de10.py`) and the student writes code.

**Goal:** the student understands a state machine (states, a state register, a case of transitions, the drawing = the code),
the difference between a level and an event (why a held button breaks a state machine), what a button needs
(`press_detect`: synchronize, debounce, edge), and how to look inside a running chip with Signal Tap. Checks: `burn`,
`signaltap`, `edge`, `four`, `quiz`.

**The answers (do not type them, and do not name the bug before they saw it):**
* The bug: `assign enter = ~KEY[1];` in lock_top.sv is 1 for every clock the key is held, so the machine steps every clock
  (IDLE, GOT1, IDLE, GOT1 ... with digit 3) and lands anywhere when the key is released.
* Task 1: replace it with `press_detect #(.DEBOUNCE(DEBOUNCE)) enter_key (.clk(clk), .key_n(KEY[1]), .press(enter));`
  (checker/lock_top_answer.sv).
* Task 2: `parameter logic [3:0] C4 = 4'd1`, `{IDLE, GOT1, GOT2, GOT3, OPEN}`, `GOT2: ... GOT3`, a new `GOT3:` line
  (checker/lock_fsm_answer4.sv).

`LOCK=my_designs/lessons/04_fsm/lock` for short below; type it out in full. The project is set up with Signal Tap
(`lock.stp`, `ENABLE_SIGNALTAP ON` in lock.qsf): every compile builds the logic analyzer in. It records `KEY[1]`, `SW[3:0]`
and `lock_fsm:fsm|state.IDLE/GOT1/GOT2/OPEN` (128 samples at 50 MHz), triggered on `KEY[1]` falling.

## Where is the student? Look, don't make them say it

| Evidence | Where they are | What you do |
|---|---|---|
| lesson 4 not in `python scripts/lesson.py status` | the start | moment 1: open the page |
| `$LOCK` does not exist | chapters 1-2, or reached `burn` | ask whether they reached the Quartus part; if yes, moment 2 |
| no fresh `$LOCK/output_files/lock.sof` | compiling | ask what they see; read `lock.map.rpt` on an error |
| a fresh `.sof`, `burn` not checked | programmed | moment 3: ask what the lock does |
| `burn` passed, `signaltap` not checked | chapter `signaltap` | moment 4 |
| `lock_top.sv` changed | task 1 | moment 5: run `--edge` |
| `edge` passed, `lock_fsm.sv` changed | task 2 | moment 6: run `--four` |
| all four task checks passed | the quiz | moment 7 |

## Understanding: ask along the way, and record every answer

As in lessons 1-3: one question per moment, recorded at once with
`python scripts/lesson.py ask 4 <concept> <got|partial|not> "<question>" "<their answer>"`; a hint and a second try after
`partial`/`not`; earlier weak concepts (in `status`) come back; notes with `python scripts/lesson.py note 4 "<one line>"`.

| Moment | Concept | Ask (in your words) | A good answer has |
|---|---|---|---|
| 1, after chapter `states` | `state` | "What does the lock have to remember between two presses?" | how many right digits so far: the state |
| 1, after `code` | `fsm-code` | "Which line of the code is the arrow from GOT1 to GOT2?" | `GOT1: if (digit == C2) state <= GOT2` |
| 3, after trying it | `level-vs-event` (guess) | "What could make it not open when the code looks right?" | any honest guess; come back to it after Signal Tap |
| 4, Signal Tap | `trigger` | "Why does Signal Tap need a trigger? Why not record all the time?" | its memory holds 128 clocks (2.56 µs); the trigger picks the moment that matters |
| 4 | `signal-tap` | "What did the recording show, clock by clock?" | the state changed at every clock while KEY1 stayed down |
| 4 | `level-vs-event` | "So why does it fail?" | enter is 1 for millions of clocks; each clock is a step |
| 5, task 1 | `press-detect` | "press_detect has three parts. Which one makes the pulse one clock long?" | the edge detect: was up last clock, down now |
| 6, task 2 | `state-machine-viewer` | "Does Quartus's drawing match yours? What changed from three digits?" | a fifth circle GOT3; GOT2's arrow now goes to GOT3 |

## The moments

1. **Open the page.** `python scripts/lesson.py open 4 --lang he` (or `en`). Chapters 1-2: the state machine idea and its
   code. The page's lock widget works correctly (one step per press): that is the target behavior.
2. **Copy and open the project** (chapter `burn`). `python scripts/lesson.py start 4` (copies `lock/`: the project with
   `lock.stp`, and `src/` with `lock_top.sv`, `lock_fsm.sv`, `press_detect.sv`, `hex7seg.sv`), then
   `explorer.exe "<full Windows path of $LOCK>"`. The compile takes a little longer than lesson 3 (Signal Tap is in).
3. **Try the lock.** Ask what happens with 3, 1, 4, and what HEX0 shows while KEY1 is held (segments of 0 and 1 both
   glowing, or a jump when released). `python scripts/lesson.py check 4 burn`. Ask for a guess; do not confirm or explain it
   yet: Signal Tap is how they find out.
4. **Signal Tap** (chapter `signaltap`). They open Tools > Signal Tap Logic Analyzer, check Hardware = USB-Blaster,
   program from the SOF Manager (or they already programmed), Run Analysis, then press KEY1 with 3 on the switches. Ask what
   the Data tab shows. If they see nothing: the trigger waits for KEY1 to go down (status "Waiting for trigger"); a second
   press after the capture needs Run Analysis again (or Autorun). If Signal Tap says the instance is not found / JTAG
   invalid: program from the SOF Manager. When they described the state toggling every clock:
   `python scripts/lesson.py check 4 signaltap`. Then the level-vs-event question.
5. **Task 1** (chapter `fix`). Hints: "which line turns KEY1 into enter?"; "press_detect's pins: clk, key_n, press; which of
   your signals goes to each?"; "lesson 3 passed TICKS with `#(.TICKS(TICKS))`". Run
   `python lessons/04_fsm/check_lock.py $LOCK --edge` on the saved files. "the code 3 1 4 should open the lock" = enter is
   still a level (or press_detect is connected to the wrong pin). ALL OK and 3 1 4 opens on the board:
   `python scripts/lesson.py check 4 edge`. Ask them to run Signal Tap again: one change of state per press.
6. **Task 2** (chapter `four`). Ask them to draw the five-state machine first (in words is fine). Run
   `python lessons/04_fsm/check_lock.py $LOCK --four`. "3 1 4 (only three digits now) ... opened" = GOT2 still goes to OPEN.
   "3 1 4 1 should open" = the GOT3 line is missing or C4 is wrong. ALL OK and the State Machine Viewer opened and compared:
   `python scripts/lesson.py check 4 four`.
7. **The quiz**, one at a time, a hint first:

   | Question | The idea a good answer has |
   |---|---|
   | What is a "state", and where does the lock keep it? | Where it is in the sequence (how many right digits); in a register that changes only at clock edges. |
   | Why did the lock with `enter = ~KEY[1]` not open, although the state machine was right? | enter was 1 for every clock of the press (millions), so the machine stepped at every clock instead of once. |
   | When would you use Signal Tap instead of just looking at the board? | When the board misbehaves and the cause is inside: signals too fast or too internal to see; record them around a trigger. |

   Record with `ask 4` (`state`, `level-vs-event`, `signal-tap`). All `got`: `python scripts/lesson.py check 4 quiz`.
8. **Done.** `status`: anything weak gets one more question. `python scripts/lesson.py done 4`, a line in
   `my_designs/PROGRESS.md`. What made it work: the machine was right; the input was wrong; you found it by looking inside.
   A change to try: "show 'OPEn' on HEX3..HEX0 when open" or "lock for 5 s after a wrong code" (lesson 3's tick_gen).
   **Then the course changes mode:** from lesson 5 on, the student writes code (in VS Code or Quartus's editor) and you run
   simulation, build and programming with `sim.py` and `de10.py`. Say so in two sentences and walk them through their
   project folder once (chapter `next` lists the files).

## Traps seen

* Signal Tap opens but "Invalid JTAG configuration": the chip runs another design; program from the SOF Manager.
* "No hardware": Hardware Setup in Signal Tap's JTAG Chain Configuration, choose USB-Blaster.
* After the student changes the design, the old `.stp` still works: the tapped nodes (KEY[1], SW, the state bits) keep their
  names. If they rename the `state` register, the state bits show as missing (red) in the node list: re-add them with the
  Node Finder, or keep the name.
* Adding a state changes the state numbers on HEX0 (OPEN becomes 4): expected, not a bug.
* Quartus warns that `DEBOUNCE` is unused before task 1: harmless (press_detect is not used yet).
* Compile time is longer with Signal Tap; turning it off (Assignments > Settings > Signal Tap Logic Analyzer) is possible but
  not needed.
