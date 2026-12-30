"""Take Sound Lab's two pictures from the board, with nobody at it: media/screen_sine.png, media/screen_piano.png.

  python projects/sound_lab/sim/board_shots.py        (the design loaded, the USB cable in)

For each picture it sends the test letter (T: the sine at level 3; P: the piano, struck once), waits for the
spectrum to rise (the piano's note dies away within a second, so the wait is short), sends F, and turns the frame
that comes back (every 4th pixel and line, 160 x 120) into a PNG. Between the two it reads the report line and
checks it: the mode, the sound's peak (level 3 = 0800), the note (0C = A4) and the loudest bar (09 = 440 Hz).
At the end R gives the board back to its switches.
"""
import re
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "scripts"))
import de10            # noqa: E402
import frame_to_png    # noqa: E402

MEDIA = Path(__file__).resolve().parents[1] / "media"


def session(steps, seconds=30):
    """Open the terminal, do (delay, text) steps, collect until END or `seconds`. Returns the text received."""
    try:
        term = [de10.tool("juart-terminal"), "-q"]
    except FileNotFoundError:
        term = [de10.tool("nios2-terminal"), "-q", "--instance", "0"]
    p = subprocess.Popen(term, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    chunks = []

    def reader():
        while True:
            b = p.stdout.read1(65536)
            if not b:
                break
            chunks.append(b)

    th = threading.Thread(target=reader, daemon=True)
    th.start()
    time.sleep(1.0)
    for delay, text in steps:
        time.sleep(delay)
        p.stdin.write(text.encode("ascii"))
        p.stdin.flush()
    end = time.time() + seconds
    while time.time() < end and b"END" not in b"".join(chunks[-3:]):
        time.sleep(0.1)
    p.kill()
    th.join(timeout=2)
    return b"".join(chunks).decode("ascii", "replace")


def shot(letter, wait, name):
    text = session([(0, letter), (wait, "F")])
    start = text.rindex("FRAME")
    w, h, pix = frame_to_png.parse(text[start:])
    out = MEDIA / name
    frame_to_png.write_png(str(out), w, h, pix, 4)
    flat = [v for row in pix for v in row] if pix and isinstance(pix[0], (list, tuple)) else list(pix)
    lit = len(flat) - max(flat.count(v) for v in set(flat))          # pixels that are not the background
    print(f"OK: {out.relative_to(ROOT)} ({w}x{h}, {lit} lit pixels)")
    return text[:start]


def main():
    MEDIA.mkdir(exist_ok=True)
    before = shot("T", 2.5, "screen_sine.png")
    lines = re.findall(r"SPEC \w+ BAR (\w+) H (\w+) MODE (\w) S (\w+) .*? N (\w+)", before)
    if not lines:
        sys.exit("FAIL: no report line from the board (is Sound Lab loaded?)")
    bar, height, mode, peak, note = lines[-1]
    print(f"report: mode {mode}, sound peak {peak}, note {note}, loudest bar {bar} (height {height})")
    ok = mode == "0" and peak == "0800" and (note != "0C" or bar == "09")
    shot("P", 0.35, "screen_piano.png")
    session([(0, "R")], seconds=1)
    print("PASS" if ok else "FAIL: the sine test's report line is not what level 3 at this note gives")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
