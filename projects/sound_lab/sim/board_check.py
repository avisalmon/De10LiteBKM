"""Sound Lab's mic analyzer on the board (or in the whole-design simulation) against the model.

  python projects/sound_lab/sim/board_check.py --log projects/sound_lab/logs/top_sim.log
      A recorded log (sim/tb_top.sv writes that one; python scripts/de10.py log saves others). Every loopback
      line is checked: the model makes the window's samples again from the line's K, V and PH (the board's own
      sine table and multitone file), measures them, and must get the line's numbers, all of them.

  python projects/sound_lab/sim/board_check.py
      The board itself: Sound Lab loaded, the USB cable in. Nobody needs to touch it, no microphone is needed.
      1. L, A: ALL in loopback. Its lines are checked as above. Then the whole screen is read (640 x 480, in
         16 parts) and compared with the model's picture of that window, pixel by pixel.
      2. S: SCAN in loopback, a whole sweep and more: every tone's line is checked.
      3. H: hold on a tone; the screen again. The inside of the response box is left out of the comparison: it
         holds the sweep's history, whose lines were checked one by one.
      4. M: the microphone's timing line (the eye scan) is shown. R: the board goes back to its switches.
      The pictures go to projects/sound_lab/logs/board_all.png, board_scan.png (and *_diff.png if they differ).

A report line:  MIC M 2 K 03 Q 0 G F4 T 000 S 46 F 00 GR 0 NM 0 CL 0 HD 0 LP 1 LV 31 V 100 PH 000 N 0000
(all hex: the mode, the tone's bin, quiet, gain, THD, SINAD, FLAT, grade, no mic, clip, hold, loopback, the two
shifts, the volume, where the window's first sample came from, the window's number).
"""
import importlib.util
import os
import subprocess
import sys
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)
ROOT = os.path.dirname(os.path.dirname(PROJ))
LOGS = os.path.join(PROJ, "logs")

spec = importlib.util.spec_from_file_location("sound_lab_analyzer_model", os.path.join(PROJ, "assets", "analyzer_model.py"))
M = importlib.util.module_from_spec(spec)
spec.loader.exec_module(M)

FIELDS = ("G", "T", "S", "F", "GR", "NM", "CL", "LV")


def parse(line):
    """A MIC line as a dict of numbers, or None."""
    t = line.split()
    if len(t) < 33 or t[0] != "MIC":
        return None
    try:
        return {t[i]: int(t[i + 1], 16) for i in range(1, 33, 2)}
    except ValueError:
        return None


def predict(d):
    """The model's snapshot and the line's fields for a loopback window: K (or ALL), V and PH say it all."""
    mode = d["M"] - 2
    s = M.board_window(mode, d["K"], d["PH"], d["V"])
    r = M.measure(mode, d["K"], s, [v << 6 for v in s])            # the loopback: a quarter of the mic's scale
    sc = r["sc"]
    want = {"G": sc["gain"] & 0xFF, "T": sc["thd"], "S": sc["sinad"] & 0xFF, "F": sc["flat"], "GR": sc["grade"],
            "NM": sc["nomic"], "CL": sc["clip"], "LV": (r["shs"] << 4) | r["shm"]}
    return r, want


def check_lines(text, show=True):
    """Check every loopback line of a log. Returns (lines, checked, wrong, the last checked line)."""
    seen = checked = wrong = 0
    skipped = {"quiet": 0, "the microphone": 0, "after a change": 0}
    prev = last = None
    cache = {}
    for line in text.replace("\r", "").split("\n"):
        d = parse(line.strip())
        if d is None:
            continue
        seen += 1
        changed = prev is not None and (prev["LP"] != d["LP"] or prev["V"] != d["V"] or prev["M"] != d["M"])
        prev = d
        if d["LP"] != 1:
            skipped["the microphone"] += 1
            continue
        if d["Q"]:
            skipped["quiet"] += 1
            continue
        if changed and d["N"] != 0:                 # the window may hold both: half loopback, or two volumes
            skipped["after a change"] += 1
            continue
        key = (d["M"], d["K"], d["PH"], d["V"])
        if key not in cache:
            cache[key] = predict(d)[1]
        want = cache[key]
        bad = [f for f in FIELDS if d[f] != want[f]]
        if bad and d["N"] == 0:                     # the first window: the volume may still have been moving
            skipped["after a change"] += 1
            continue
        checked += 1
        last = d
        if bad:
            wrong += 1
            if show and wrong <= 8:
                print("DIFFERS:", line.strip())
                print("   model:", " ".join(f"{f} {want[f]:02X}" for f in FIELDS), "  (wrong:", ", ".join(bad) + ")")
    if show:
        print(f"{seen} lines: {checked} loopback windows checked, {checked - wrong} equal to the model in all"
              f" {len(FIELDS)} numbers, {wrong} not")
        if any(skipped.values()):
            print("   not checked: " + ", ".join(f"{v} {k}" for k, v in skipped.items() if v))
    return seen, checked, wrong, last


# ---------------------------------------------------------------- the board
def de10():
    sys.path.insert(0, os.path.join(ROOT, "scripts"))
    import de10 as tool
    return tool


def session(steps, seconds):
    """Open the JTAG terminal, do the (delay, text) steps, listen for `seconds` more. Returns the text."""
    tool = de10()
    try:
        term = [tool.tool("juart-terminal"), "-q"]
    except FileNotFoundError:
        term = [tool.tool("nios2-terminal"), "-q", "--instance", "0"]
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
    time.sleep(seconds)
    p.kill()
    th.join(timeout=2)
    return b"".join(chunks).decode("ascii", "replace")


def picture(name, d, mask_response):
    """Read the whole screen and compare it with the model's picture of the line d. Returns pixels that differ."""
    tool = de10()
    path = os.path.join(LOGS, name + ".png")
    got = tool.screen_full(path)
    got = [[((r // 17) << 8) | ((g // 17) << 4) | (b // 17) for r, g, b in row] for row in got]
    r, _ = predict(d)
    r = dict(r, hold=d["HD"], loop=d["LP"])
    want = M.render(r)
    inside = lambda x, y: mask_response and M.X0 <= x < M.X1 and M.R_T < y < M.R_B
    bad = [(x, y) for y in range(M.H) for x in range(M.W) if got[y][x] != want[y][x] and not inside(x, y)]
    if bad:
        marks = set(bad)
        M.write_png(os.path.join(LOGS, name + "_diff.png"),
                    [[0xF0F if (x, y) in marks else (want[y][x] >> 1) & 0x777 for x in range(M.W)] for y in range(M.H)])
        M.write_png(os.path.join(LOGS, name + "_model.png"), want)
    left_out = " (the response box left out)" if mask_response else ""
    print(f"   {name}.png against the model: {len(bad)} of {M.W * M.H} pixels differ{left_out}"
          + (f"; the first at x {bad[0][0]} y {bad[0][1]}: {got[bad[0][1]][bad[0][0]]:03X}, the model"
             f" {want[bad[0][1]][bad[0][0]]:03X}; see {name}_diff.png" if bad else ""))
    return len(bad)


def board():
    os.makedirs(LOGS, exist_ok=True)
    fails = 0
    log = []

    print("1. ALL in loopback (L, A)")
    text = session([(0, "L"), (0.3, "A")], 1.5)
    log.append(text)
    seen, checked, wrong, last = check_lines(text)
    if not seen:
        sys.exit("FAIL: no line from the analyzer (is Sound Lab loaded, with the mic analyzer in it?)")
    if last is None or last["M"] != 3:
        print("FAIL: no ALL window in loopback to check")
        fails += 1
    else:
        fails += wrong + (1 if picture("board_all", last, False) else 0)

    print("2. SCAN in loopback (S): a sweep")
    text = session([(0, "S")], 7.5)
    log.append(text)
    seen, checked, wrong, last = check_lines(text)
    parsed = [parse(l.strip()) for l in text.replace("\r", "").split("\n")]
    tones = {d["K"] for d in parsed if d and d["M"] == 2 and not d["Q"]}
    print(f"   {len(tones)} different tones measured (a sweep has {len(M.TONES)})")
    fails += wrong + (0 if len(tones) == len(M.TONES) else 1)

    print("3. hold on a tone (H)")
    text = session([(0, "H")], 1.0)
    log.append(text)
    seen, checked, wrong, last = check_lines(text)
    if last is None or not last["HD"]:
        print("FAIL: no held window to check")
        fails += 1
    else:
        print(f"   held on bin {last['K']} = {M.hz(last['K'])} Hz")
        fails += wrong + (1 if picture("board_scan", last, True) else 0)

    print("4. the microphone's timing (M), then back to the switches (R)")
    text = session([(0, "M")], 0.6)
    log.append(text)
    eye = [l.strip() for l in text.replace("\r", "").split("\n") if l.startswith("EYE ")]
    print("   " + (eye[-1] if eye else "no EYE line"))
    session([(0, "R")], 0.8)                        # (a shorter wait can lose the letter: the loopback then stays on)
    with open(os.path.join(LOGS, "board_check.log"), "w", newline="\n") as f:
        f.write("\n".join(t.replace("\r", "") for t in log))
    print("PASS" if not fails else f"FAIL: {fails}")
    return 1 if fails else 0


def main(argv):
    if "--log" in argv:
        path = argv[argv.index("--log") + 1]
        seen, checked, wrong, _ = check_lines(open(path, encoding="ascii", errors="replace").read())
        ok = checked > 0 and wrong == 0
        print("PASS" if ok else "FAIL")
        return 0 if ok else 1
    if len(argv) > 1:
        print(__doc__)
        return 2
    return board()


if __name__ == "__main__":
    sys.exit(main(sys.argv))
