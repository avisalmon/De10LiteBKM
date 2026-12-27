"""Lesson 1 checker: is the student's first circuit (first/src/first_top.sv) right?

    python lessons/01_what_is_fpga/check_first.py my_designs/lessons/01_what_is_fpga/first --wires
    python lessons/01_what_is_fpga/check_first.py my_designs/lessons/01_what_is_fpga/first --gates

--wires  the starter as given: every LEDR[n] follows SW[n]
--gates  the lesson's task: LEDR[0..4] still wires; LEDR[9] AND, LEDR[8] OR, LEDR[7] XOR of SW[9] and SW[8];
         LEDR[6] NOT SW[9]; LEDR[5] a 2:1 mux (SW[7] up: SW[6], down: SW[5])
The student edits and builds in Quartus (lessons 1-4 are done in the Quartus window); the chat runs this on the
saved file to check it and to say which LED is wrong, in plain words. It simulates first_top.sv in all 1024 switch
positions with the checker's own testbench (checker/tb_first.sv), in a scratch folder: nothing in the student's
folder changes. The board is still the real proof.
Prints OK / FAIL lines a student can read, and exits 0 only if everything is OK.
"""
import argparse
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
SIM = ROOT / "scripts" / "sim.py"
TB = HERE / "checker" / "tb_first.sv"
WIRE = {n: f"LEDR[{n}] should follow SW[{n}] (on when the switch is up)" for n in range(10)}
GATE = {**{n: WIRE[n] for n in range(5)},
        9: "LEDR[9] should be SW[9] AND SW[8]: on only when both are up",
        8: "LEDR[8] should be SW[9] OR SW[8]: on when either is up (or both)",
        7: "LEDR[7] should be SW[9] XOR SW[8]: on when exactly one of them is up",
        6: "LEDR[6] should be NOT SW[9]: on when SW[9] is down",
        5: "LEDR[5] should be the mux: SW[6] when SW[7] is up, SW[5] when SW[7] is down"}


def simulate(design, gates, simulator):
    with tempfile.TemporaryDirectory(prefix="lesson1_") as tmp:
        tmp = Path(tmp)
        (tmp / "sim").mkdir()
        (tmp / "src").mkdir()
        shutil.copy2(TB, tmp / "sim" / TB.name)
        shutil.copy2(design, tmp / "src" / "first_top.sv")
        cmd = [sys.executable, str(SIM), str(tmp / "sim" / TB.name)] + (["--modelsim"] if simulator == "modelsim" else [])
        cmd += ["-D", "GATES"] if gates else []
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=300)
        return r.returncode == 0, r.stdout + r.stderr


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("folder", help="the student's first folder (with src/first_top.sv)")
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument("--wires", action="store_true")
    mode.add_argument("--gates", action="store_true")
    ap.add_argument("--icarus", action="store_true", help="use Icarus instead of ModelSim (the repo's own tests)")
    a = ap.parse_args(argv)
    design = Path(a.folder).resolve() / "src" / "first_top.sv"
    if not design.exists():
        print(f"FAIL: {design} not found")
        return 1
    passed, out = simulate(design, a.gates, "icarus" if a.icarus else "modelsim")
    wrong = sorted({int(n) for n in re.findall(r"WRONG LEDR\[(\d+)\]", out)})
    if passed and "PASS" in out and not wrong:
        print("OK: every LED is right in all 1024 switch positions" + (" (the gates and the mux)" if a.gates else " (the wires)"))
        print("ALL OK")
        return 0
    if wrong:
        for n in wrong:
            print(f"FAIL: {(GATE if a.gates else WIRE)[n]}")
        print("Not yet: fix the line(s) for those LEDs and say 'check it' again.")
    else:
        print("FAIL: the simulator could not read your first_top.sv. What it said:")
        for line in [l.strip().lstrip("# ") for l in out.splitlines() if "rror" in l][:5]:
            print("   " + line)
        print("Not yet: a missing ; or a misspelled name is the usual cause.")
    return 1


if __name__ == "__main__":
    sys.exit(main())
