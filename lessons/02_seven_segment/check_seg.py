"""Lesson 2 checker: the student's 7-segment decoder and display (seg/src/hex7seg.sv, seg/src/seg_top.sv).

    python lessons/02_seven_segment/check_seg.py my_designs/lessons/02_seven_segment/seg --fix
    python lessons/02_seven_segment/check_seg.py my_designs/lessons/02_seven_segment/seg --hex1

--fix   task 1: hex7seg draws all 16 digits right (the starter has one wrong row: 6 has no top segment, so it looks
        like b)
--hex1  task 2: seg_top also shows SW[7:4] on HEX1 with a second hex7seg; HEX2 .. HEX5 stay dark
The student edits and builds in Quartus; the chat runs this on the SAVED files. It simulates them with the checker's
own testbench (checker/tb_seg.sv) in a scratch folder, so nothing in the student's folder changes. Prints OK / FAIL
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


def simulate(folder, top, simulator):
    with tempfile.TemporaryDirectory(prefix="lesson2_") as tmp:
        tmp = Path(tmp)
        shutil.copytree(folder / "src", tmp / "src")
        (tmp / "sim").mkdir()
        for f in ("tb_seg.sv", "hex7seg_ok.sv"):
            shutil.copy2(HERE / "checker" / f, tmp / "sim" / f)
        cmd = [sys.executable, str(SIM), str(tmp / "sim" / "tb_seg.sv")] + (["--modelsim"] if simulator == "modelsim" else [])
        cmd += ["-D", "TOP"] if top else []
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=300)
        return r.returncode == 0, r.stdout + r.stderr


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("folder", help="the student's seg folder (with src/hex7seg.sv and src/seg_top.sv)")
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument("--fix", action="store_true")
    mode.add_argument("--hex1", action="store_true")
    ap.add_argument("--icarus", action="store_true", help="use Icarus instead of ModelSim (the repo's own tests)")
    a = ap.parse_args(argv)
    folder = Path(a.folder).resolve()
    for f in ("hex7seg.sv", "seg_top.sv"):
        if not (folder / "src" / f).exists():
            print(f"FAIL: {folder / 'src' / f} not found")
            return 1
    passed, out = simulate(folder, a.hex1, "icarus" if a.icarus else "modelsim")
    wrong = list(dict.fromkeys(" ".join(w.split()) for w in re.findall(r"WRONG (.+)", out)))
    if passed and "PASS" in out and not wrong:
        print("OK: all 16 digits are drawn right" if a.fix else "OK: HEX0 shows SW[3:0] and HEX1 shows SW[7:4], all 256 cases")
        print("ALL OK")
        return 0
    if wrong:
        if a.fix:
            digits = {}
            for w in wrong:
                m = re.match(r"digit (\w+): (.+)", w.strip())
                if m:
                    digits.setdefault(m.group(1).upper(), []).append(m.group(2))
            for d, what in digits.items():
                print(f"FAIL: digit {d} is drawn wrong ({'; '.join(what)})")
        else:
            kinds = []
            for w in wrong:
                k = w.split(" with")[0].strip()
                if k not in kinds:
                    kinds.append(k)
            for k in kinds:
                print({"HEX0": "FAIL: HEX0 does not show every value of SW[3:0] right (task 1 first: check_seg.py --fix)",
                       "HEX1": "FAIL: HEX1 does not show SW[7:4] yet",
                       "HEX2-HEX5 should stay dark": "FAIL: HEX2 .. HEX5 should stay dark"}.get(k, "FAIL: " + k))
        print("Not yet: look at those lines, fix, save (Ctrl+S) and compile again.")
    else:
        print("FAIL: the simulator could not read your files. What it said:")
        for line in [l.strip().lstrip("# ") for l in out.splitlines() if "rror" in l][:5]:
            print("   " + line)
        print("Not yet: a missing ; , a misspelled name, or two lines driving the same output are the usual causes.")
    return 1


if __name__ == "__main__":
    sys.exit(main())
