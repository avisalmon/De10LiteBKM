# Course: what still needs a person at the board

Everything here was checked as far as possible without hands (simulation, Quartus builds, page tours, Signal Tap
reading the chip over JTAG). What is left needs someone at the DE10-Lite: eyes on the displays, a finger on a key.
Do it in one sitting by taking the course as a student, lessons 1 to 4. Tick each line, then delete this file (or
keep the open ones) and update the status in [stage2_lessons.md](stage2_lessons.md).

## Already proven without hands (2026-12-28)

* Lesson 3 starter on the real chip: two Signal Tap captures ~5 s apart read the ones counter as 1, then 6 (the tick
  and the counter run at one count per second).
* Lesson 4 starter on the real chip: an immediate Signal Tap capture read KEY[1] = 1, the switches, state = IDLE.
  Program Device from the Signal Tap window and "Ready to acquire" work.
* Lesson 4: holding KEY1 with SW = 3 makes the state flip GOT1, IDLE, GOT1 ... every clock (simulation of the
  starter), which is what the page's drawn waveform shows.
* Lesson 2: the "two drivers on HEX1" mistake gives `Error (12014) ... cannot be assigned more than one value` in
  17.1; the coach now quotes that text.

## Needs a person

### Lesson 1 (`first`)

- [ ] Walk the page as a student; every tour step matches what Quartus shows on your screen (size, DPI).
- [ ] The gates (AND/OR/XOR/NOT) and the mux on the LEDs behave as the page says, switch by switch.

### Lesson 2 (`seg`)

- [ ] Starter: HEX0 follows SW3..SW0; digit 6 looks like a "b" (segment a missing); the spec card makes it findable.
- [ ] After the fix: all 16 digits match the spec card.
- [ ] Task 2: SW7..SW4 on HEX1; the two-driver error appears if `assign HEX1 = 8'hFF;` is kept.

### Lesson 3 (`count`)

- [ ] Starter: LEDR0 blinks once a second; HEX0 counts 0 .. 9, A .. F and around (silicon already shows the counting).
- [ ] KEY0 resets to 0.
- [ ] Task 1 (wrap at 9) and task 2 (tens on HEX1, 00 .. 59): watch a full minute roll over.

### Lesson 4 (`lock`)

- [ ] **Real Signal Tap capture of a KEY1 press** (SW = 3, hold KEY1): the state bits flip every clock. Take the
      screenshot (cleaned title bar) and put it on the page next to, or instead of, the drawing (chapter `signaltap`).
- [ ] Starter on the board: 3 1 4 does not open (HEX0 jumps around while KEY1 is held).
- [ ] Task 1 (`press_detect`): 3 1 4 opens (all LEDs on, HEX0 = 3); a wrong digit goes back; KEY0 locks. One press =
      one step (no double steps from bounce).
- [ ] Task 2: 3 1 4 1 opens; the State Machine Viewer shows five circles (the four-state shot is on the page).
- [ ] Optional: editor and compile screenshots of `lock` for the page.

### All lessons

- [ ] Quartus on a student's PC: menus and clicks react (here it sometimes ignored every click until restarted).
- [ ] The chat's "what now?" finds the right place from the files on disk at each step (coach.md tables).
- [ ] Hebrew and English pages read well on a real screen.
