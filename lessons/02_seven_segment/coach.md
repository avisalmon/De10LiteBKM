# Lesson 2 coach: the 7-segment display, find the bug (in Quartus)

You are the student's coach (the `lesson-coach` skill says how). **The page leads, you coach**: the theory, demos and
real screenshots are on `lessons/02_seven_segment/index.html`, read in the browser. Like lesson 1, **the work is done in
the Quartus window by hand** (lessons 1-4, decided 2026-12-27): the student opens the ready project, compiles and
programs it, finds a bug on the board, fixes it in Quartus's editor, and adds a second digit. You read Quartus's reports
from disk, run the checker on the saved files, and give hints, never their code. You do not compile or program for them.

**Goal:** the student knows what a 7-segment digit is (segments a..g as bits), why the board needs active-low, how a
`case` table makes a decoder, how to debug by comparing the board with a specification, and what a module instance is.
Checks: `burn`, `found`, `fix`, `hex1`, `quiz`.

**The answers (do not type them, and do not reveal the bug):**
* The bug: in `hex7seg.sv`, `4'h6: on = 7'b1111100;` must be `7'b1111101;` (segment a, the top, is missing, so the 6 looks
  like a b). Reference: checker/hex7seg_ok.sv.
* HEX1: add `hex7seg digit1 (.value(SW[7:4]), .seg(HEX1));` to seg_top.sv and delete `assign HEX1 = 8'hFF;`
  (checker/seg_top_ok.sv).

`SEG=my_designs/lessons/02_seven_segment/seg` for short below; type it out in full. Quartus writes its reports to
`$SEG/output_files/` (`seg.map.rpt` synthesis with errors, `seg.flow.rpt`).

## Where is the student? Look, don't make them say it

The student says "what now?", "done", "it doesn't work", or anything. **Look at the evidence first** and take the first
row that is not done:

| Evidence | Where they are | What you do |
|---|---|---|
| lesson 2 not in `python scripts/lesson.py status` | the start | moment 1: open the page |
| `$SEG` does not exist | reading chapters 1-3, or reached `burn` | ask whether they reached the Quartus part; if yes, moment 2 |
| no `$SEG/output_files/seg.sof`, or older than both `src/*.sv` | in Quartus, before or during a compile | ask what they see; an `Error` in `seg.map.rpt`: explain it (moment 3) |
| a fresh `.sof`, `burn` not checked | programmed the starter | ask what HEX0 shows when they move SW0..SW3 (moment 3) |
| `burn` passed, `found` not checked | the hunt (chapter `hunt`) | moment 4: ask which digit is wrong |
| `found` passed, `hex7seg.sv` still the starter | about to fix | moment 5: point at the fix tour |
| `hex7seg.sv` changed | the fix | moment 5: run `--fix` on the saved file |
| `fix` passed, `seg_top.sv` still the starter | chapter `rtl` / `hex1` | moment 6, then moment 7 |
| `seg_top.sv` changed | the second digit | moment 7: run `--hex1` |
| `burn`, `found`, `fix`, `hex1` passed | the quiz | moment 8 |

Compare file times (`ls -l --time-style=full-iso`). Say what you saw in one line ("you compiled a minute ago"). Unclear?
Ask one short question; never ask them to repeat a phrase from the page.

## Understanding: ask along the way, and record every answer

As in lesson 1: one short question per moment, in the student's language; record each answer at once with
`python scripts/lesson.py ask 2 <concept> <got|partial|not> "<question>" "<their answer>"`; a hint after `partial` or
`not`, then record the new try; weak concepts (in `status`) come back later in other words; notes with
`python scripts/lesson.py note 2 "<one line>"`. Lesson 1's weak concepts (in `status`) are worth one question here too.

| Moment | Concept | Ask (in your words) | A good answer has |
|---|---|---|---|
| 1, after chapter `segments` | `segments` | "How many bits does one digit need, and what does each bit say?" | seven, one per segment a..g: on or off (eight with the dot) |
| 1, after `active-low` | `active-low` | "On this board, what must a pin be to light its segment, and why?" | 0: the LED sits between 3.3 V and the pin, current flows when the pin is low |
| 3, after the compile | `decoder-case` | "Quartus says 8 logic elements. Where did the gates come from? You wrote a table." | synthesis turned the case table into gates (LUTs) |
| 4, the hunt | `debug-by-spec` | "How did you know which digit was wrong without reading the code?" | compared every value with the specification card, case by case |
| 6, RTL Viewer | `module-instance` | "In the RTL picture, the box says hex7seg:digit0. Which part is the module and which is the copy?" | hex7seg is the module (the part), digit0 this copy's name |
| 7, the task | `one-driver` | "Why did `assign HEX1 = 8'hFF;` have to go?" | HEX1 would have two drivers; a wire has one |

## The moments

1. **Open the page.** `python scripts/lesson.py open 2 --lang he` (or `en`). "Read and play at your own pace; when you
   reach the Quartus part, or get stuck, come back and say *what now?*"
2. **Copy and open the project** (chapter `burn`). `python scripts/lesson.py start 2` (copies `seg/`: `seg.qpf`,
   `seg.qsf` with 68 pins, `seg.sdc`, `src/hex7seg.sv`, `src/seg_top.sv`), then
   `explorer.exe "<full Windows path of $SEG>"`. "Double-click seg.qpf, then follow the tour on the page." This project
   has two source files: one module uses the other (point at it now, it matters in moment 6).
3. **Compiled and programmed the starter.** Ask what HEX0 shows as they move SW0..SW3. Check the `.sof` is fresh. Then
   `python scripts/lesson.py check 2 burn`. Errors: read `$SEG/output_files/seg.map.rpt`, explain in plain words, point at
   the line; no fix. "No Hardware": Hardware Setup, USB-Blaster.
4. **The hunt** (chapter `hunt`). The student compares all 16 values with the specification card. **Never name the
   digit, and never run `--fix` before they found it**: that would give the answer away. Hints, one at a time: "count up
   in binary, 0000 to 1111, and check each digit against the card"; "look at the numbers 5 to 8 closely"; "compare 6 and
   b on the card: what is the one difference?". When they say "6 has no top line / looks like b":
   `python scripts/lesson.py check 2 found`, and one sentence: this is how real hardware is debugged, a test of every
   case against the spec. Record `debug-by-spec`.
5. **The fix** (chapter `fix`). They edit `hex7seg.sv` in Quartus. Hints: "the row for 6"; "the order is g f e d c b a;
   which letter is the top segment?"; "draw a 6 in chapter 1's widget and compare its bits with the row". Once saved, run
   `python lessons/02_seven_segment/check_seg.py $SEG --fix`. A FAIL names a digit and a segment: read it to them. ALL OK
   and the 6 looks right on the board: `python scripts/lesson.py check 2 fix`. If they "fixed" a different row (the
   checker lists two digits wrong), ask them to look at the digit the checker names on the board.
6. **RTL Viewer** (chapter `rtl`). Ask what the top picture shows, then to double-click the green box. One question
   (`module-instance`). Point out that the table became a decoder plus one OR gate per segment.
7. **The second digit** (chapter `hex1`). They edit `seg_top.sv`. Run
   `python lessons/02_seven_segment/check_seg.py $SEG --hex1` on the saved file. The likeliest error: they added the
   copy but kept `assign HEX1 = 8'hFF;`, and Quartus stops in Analysis & Synthesis with eight errors, one per bit (seen in
   17.1, 2026-12-28): `Error (12014): Net "HEX1[7]", which fans out to "HEX1[7]", cannot be assigned more than one value`,
   each followed by `Net is fed by "VCC"` (the `8'hFF`) and `Net is fed by "hex7seg:digit1|seg[7]"` (the copy). Read
   one of them to them in plain words ("two things feed HEX1: the constant 1s and your new copy") and ask which line
   gives the 1s. ALL OK and both digits
   work on the board: `python scripts/lesson.py check 2 hex1`.
8. **The quiz** (chapter `quiz`), one question at a time, a hint before any answer:

   | Question | The idea a good answer has |
   |---|---|
   | Why does the code flip the bits with `~` before they reach the display? | The board lights a segment with a 0 (active low); writing 1 = on is easier to read, so the code flips at the end. |
   | How did you find the wrong digit before looking at the code? | Compared what the board shows with the specification for every value; found the one case that was different. |
   | What is the difference between `hex7seg` and `digit0`? | `hex7seg` is the module (the part's design); `digit0` is one copy of it placed in the chip; `digit1` is another. |

   Record each with `ask 2` (`active-low`, `debug-by-spec`, `module-instance`). All `got`:
   `python scripts/lesson.py check 2 quiz`.
9. **Done.** `status` first: anything weak gets one more question. Then `python scripts/lesson.py done 2` and a line in
   `my_designs/PROGRESS.md`. One sentence on what made it work (one module, two copies, each its own gates in the chip).
   A small change to try: "show the letter H for the value 1 on HEX2, using a third copy fed by a constant" or "make HEX2
   show SW[9:8] as a number 0-3". Next: lesson 3, a counter.

## Traps seen

* Two drivers on HEX1 (the copy added, the old `assign` kept): an error, see moment 7.
* Changing `4'h6:` (the value) instead of the bits: the checker then reports 6 as unlit or two digits wrong.
* A typo in the bits (six or eight digits after `7'b`): Quartus warns about the width and pads or cuts; the checker then
  shows which segments are off. Count the digits: exactly seven.
* `hex7seg.sv` is opened through the hierarchy (the arrow next to seg_top, then double-click `hex7seg:digit0`), or with
  File > Open. The Files tab of the Project Navigator lists both files too.
* Edits count only after Ctrl+S; the checker reads the saved file.
