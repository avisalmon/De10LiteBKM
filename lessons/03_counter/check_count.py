"""Lesson 3 checker: the student's counter and seconds display (count/src/counter.sv, count/src/count_top.sv).

    python lessons/03_counter/check_count.py my_designs/lessons/03_counter/count --wrap
    python lessons/03_counter/check_count.py my_designs/lessons/03_counter/count --tens

--wrap  task 1: counter goes 0 .. MAX and back to 0, only when en is 1 (tested with MAX = 9 and MAX = 5)
--tens  task 2: counter's carry is 1 only while en is 1 at MAX, and count_top shows 00 .. 59 on HEX1 HEX0
The student edits and builds in Quartus; the chat runs this on the SAVED files, simulating them with the checker's
own testbench (checker/tb_count.sv, TICKS = 4 so a "second" is 4 clocks) in a scratch folder. Prints OK / FAIL lines
a student can act on; exits 0 only when everything is OK.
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
FILES = ("tick_gen.sv", "counter.sv", "hex7seg.sv", "count_top.sv")


def simulate(folder, top, simulator):
    with tempfile.TemporaryDirectory(prefix="lesson3_") as tmp:
        tmp = Path(tmp)
        shutil.copytree(folder / "src", tmp / "src")
        (tmp / "sim").mkdir()
        for f in ("tb_count.sv", "hex7seg_ok.sv"):
            shutil.copy2(HERE / "checker" / f, tmp / "sim" / f)
        cmd = [sys.executable, str(SIM), str(tmp / "sim" / "tb_count.sv")] + (["--modelsim"] if simulator == "modelsim" else [])
        cmd += ["-D", "TOP"] if top else []
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=300)
        return r.returncode == 0, r.stdout + r.stderr


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("folder", help="the student's count folder (with src/counter.sv and src/count_top.sv)")
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument("--wrap", action="store_true")
    mode.add_argument("--tens", action="store_true")
    ap.add_argument("--icarus", action="store_true", help="use Icarus instead of ModelSim (the repo's own tests)")
    a = ap.parse_args(argv)
    folder = Path(a.folder).resolve()
    for f in FILES:
        if not (folder / "src" / f).exists():
            print(f"FAIL: {folder / 'src' / f} not found")
            return 1
    passed, out = simulate(folder, a.tens, "icarus" if a.icarus else "modelsim")
    wrong = list(dict.fromkeys(" ".join(w.split()) for w in re.findall(r"WRONG (.+)", out)))
    if passed and "PASS" in out and not wrong:
        print("OK: the counter goes 0 .. MAX and back to 0, only on en" if a.wrap else
              "OK: the carry is right and the display counts 00 .. 59 and around again")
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
