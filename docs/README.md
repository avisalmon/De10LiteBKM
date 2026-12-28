# The documentation, and where each thing lives

## For the user

| File | What it is |
|---|---|
| [../index.html](../index.html) | The start page (Hebrew and English) |
| [get_started.md](get_started.md) | From zero to a chat that guides you, step by step |
| [journey.md](journey.md) | The whole road, phase by phase, who does what |
| [gotchas.md](gotchas.md) | Traps we actually hit, numbered, and their fixes |
| [lessons_log.md](lessons_log.md) | What's new in this guide, by date |
* [../examples/index.html](../examples/index.html): every board capability as a verified example (page, project).
* [../projects/index.html](../projects/index.html): whole designs, each with an overview, an architecture spec, a user guide
  (a tutorial when there is something to try) and the Quartus archive; the standard is the `make-project` skill and
  `projects/_template/`. The projects: [Pac-Man](../projects/pacman/index.html),
  [RISC-V Tetris](../projects/riscv_tetris/index.html), [FFT Lab](../projects/fft_lab/index.html),
  [Accelerometer Cube](../projects/accel_cube/index.html), [Space Invaders](../projects/invaders/index.html).
* [stage2_lessons.md](stage2_lessons.md): the course outline (nand2tetris on the DE10-Lite).
* [course_manual_checks.md](course_manual_checks.md): what in the course still needs a person at the board to confirm.
* `../lib/board/de10_lite_pins.csv`: every pin of the board; `../lib/rtl/`: the shared Verilog.
* [../knowledge/README.md](../knowledge/README.md): your private, searchable copy of the official Altera manuals and
  Quartus's Tcl reference (built by the chat with `scripts/altera_docs.py`; skill `search-altera-docs`).

## For the AI (and anyone curious)

| Where | What |
|---|---|
| [../CLAUDE.md](../CLAUDE.md) | Standing rules and which skill to use when |
| `../.claude/skills/` | The playbooks (Claude Code); `../.github/skills/` is the identical copy for GitHub Copilot |
| `../scripts/` | doctor, check_updates, sync_skills |

## For the maintainer

| File | What it is |
|---|---|
| [spec.md](spec.md) | What this BKM is and is not |
| [backlog.md](backlog.md) | What's next, including what is not verified yet |
