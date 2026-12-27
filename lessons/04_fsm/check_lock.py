"""Lesson 4 checker: the student's combination lock (lock/src/lock_top.sv, lock/src/lock_fsm.sv).


    python lessons/04_fsm/check_lock.py my_designs/lessons/04_fsm/lock --edge
    python lessons/04_fsm/check_lock.py my_designs/lessons/04_fsm/lock --four

--edge  task 1: each press of KEY1 enters one digit, however long it is held: 3 1 4 opens, 3 1 5 does not
--four  task 2: the code is four digits, 3 1 4 1 (3 1 4 alone no longer opens)
The student edits and builds in Quartus; the chat runs this on the SAVED files, simulating them with the checker's
own testbench (checker/tb_lock.sv, DEBOUNCE = 4, each press held 60 clocks) in a scratch folder. Prints OK / FAIL
lines a student can act on; exits 0 only when everything is OK.
"""
import argparse
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
SIM = HERE.parent.parent / "scripts" / "sim.py"
FILES = ("press_detect.sv", "lock_fsm.sv", "hex7seg.sv", "lock_top.sv")


def simulate(folder, top, simulator):
    with tempfile.TemporaryDirectory(prefix="lesson4_") as tmp:
        tmp = Path(tmp)
        shutil.copytree(folder / "src", tmp / "src")
        (tmp / "sim").mkdir()
        for f in ("tb_lock.sv",):
            shutil.copy2(HERE / "checker" / f, tmp / "sim" / f)
        cmd = [sys.executable, str(SIM), str(tmp / "sim" / "tb_lock.sv")] + (["--modelsim"] if simulator == "modelsim" else [])
        cmd += ["-D", "FOUR"] if top else []
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=300)
        return r.returncode == 0, r.stdout + r.stderr


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("folder", help="the student's lock folder (with src/lock_top.sv and src/lock_fsm.sv)")
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument("--edge", action="store_true")
    mode.add_argument("--four", action="store_true")
    ap.add_argument("--icarus", action="store_true", help="use Icarus instead of ModelSim (the repo's own tests)")
    a = ap.parse_args(argv)
    folder = Path(a.folder).resolve()
    for f in FILES:
        if not (folder / "src" / f).exists():
            print(f"FAIL: {folder / 'src' / f} not found")
            return 1
    passed, out = simulate(folder, a.four, "icarus" if a.icarus else "modelsim")
    wrong = list(dict.fromkeys(" ".join(w.split()) for w in re.findall(r"WRONG (.+)", out)))
    if passed and "PASS" in out and not wrong:
        print("OK: one press, one digit: 3 1 4 opens the lock, 3 1 5 does not" if a.edge else
              "OK: the four-digit code 3 1 4 1 opens the lock, and nothing shorter or wrong does")
        print("ALL OK")
        return 0
    if wrong:
        for w in wrong[:6]:
            print("FAIL: " + w)
        print("Not yet: look at those lines, fix, save (Ctrl+S) and compile again.")
    else:
        print("FAIL: the simulator could not read your files. What it said:")
        for line in [l.strip().lstrip("# ") for l in out.splitlines() if "rror" in l][:5]:
            print("   " + line)
        print("Not yet: a missing ; , a misspelled name, or two lines driving the same output are the usual causes.")
    return 1


if __name__ == "__main__":
    sys.exit(main())
