"""Sound Lab's mic analyzer: the tables in assets/ are what its model makes, the model agrees with floating point,
the report lines the real board printed in loopback are still what the model computes, and (when Icarus Verilog is
installed) the hardware equals the model: the microphone's receiver, the FFT pair, the analyzer's core in two runs
and its screen pixel by pixel; and the screen read-back in parts, which the board check reads its pictures with."""

import importlib.util
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
PROJECT = ROOT / "projects" / "sound_lab"
SIM = PROJECT / "sim"
PY = sys.executable
ICARUS = shutil.which("iverilog") is not None or Path(r"C:\oss-cad-suite-20261009").exists()


def load(name, path):
    # by path, under a name of its own: a bare import could return another project's module of the same file name
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


m = load("sound_lab_analyzer_model", PROJECT / "assets" / "analyzer_model.py")


def test_tables_are_what_the_model_makes(tmp_path, monkeypatch):
    # the multitone is not made again: its phases were searched once and the board plays the file
    shutil.copy(PROJECT / "assets" / "multitone.hex", tmp_path)
    monkeypatch.setattr(m, "ASSETS", str(tmp_path))
    m.make()
    for name in ("hann1024.bin", "twiddle1024.hex", "log_lut.hex", "exp_lut.hex"):
        assert (tmp_path / name).read_text() == (PROJECT / "assets" / name).read_text(), name


def test_the_model_agrees_with_floating_point(capsys):
    m.selftest()                    # its logarithm, its THD and dB tables and the multitone: asserts of its own
    out = capsys.readouterr().out
    assert "SELFTEST PASS" in out
    snr = {l.split()[2].rstrip(":"): float(l.split()[4]) for l in out.splitlines() if l.startswith("fft vector")}
    assert snr["0a"] > 65 and snr["0b"] > 65, snr       # the FFT against numpy's, full-scale noise in


def test_the_boards_loopback_lines_are_what_the_model_computes():
    # sim/board_loopback.txt: what the real board printed. The model makes every window's samples again from the
    # line's tone, volume and phase, measures them, and must get the line's eight numbers.
    bc = load("sound_lab_board_check", SIM / "board_check.py")
    text = (SIM / "board_loopback.txt").read_text(encoding="ascii")
    seen, checked, wrong, _ = bc.check_lines(text, show=False)
    assert checked >= 200 and wrong == 0, (seen, checked, wrong)
    lines = [d for d in map(bc.parse, text.splitlines()) if d]
    assert {d["K"] for d in lines if d["M"] == 2 and not d["Q"]} == set(m.TONES)        # SCAN: a whole sweep
    assert any(d["M"] == 3 for d in lines)                                              # and ALL


@pytest.fixture(scope="module")
def vectors():
    # the testbenches' vectors are not kept in git (1.5 MB): the model writes them in a few seconds
    r = subprocess.run([PY, str(PROJECT / "assets" / "analyzer_model.py"), "expect"], cwd=ROOT,
                       capture_output=True, text=True, timeout=600)
    assert r.returncode == 0, r.stdout[-2000:] + r.stderr[-2000:]


# about 4 minutes in all
BENCHES = [
    ("lib/sim/tb_i2s_rx.sv", []),                                   # a microphone model behind wire delays
    ("projects/sound_lab/sim/tb_fft2_1024.sv", []),                 # every output bit of five pairs
    ("projects/sound_lab/sim/tb_analyzer_screen.sv", []),           # 14 pictures, every pixel
    ("projects/sound_lab/sim/tb_mic_analyzer.sv", ["-D", "HI"]),    # high tones: harmonics leave the screen
    ("projects/sound_lab/sim/tb_mic_analyzer.sv", []),              # 1.5 min: 39 analyses in a room with an echo
    ("lib/sim/tb_debug_link.sv", ["-D", "JTAG_UART_SIM"]),          # 1.5 min: the screen read back, also in parts
]


@pytest.mark.skipif(not ICARUS, reason="Icarus Verilog not installed")
@pytest.mark.parametrize("tb, defines", BENCHES, ids=[Path(tb).stem + ("-" + d[1] if d else "") for tb, d in BENCHES])
def test_testbench_passes(vectors, tb, defines):
    r = subprocess.run([PY, str(ROOT / "scripts" / "sim.py"), str(ROOT / tb), *defines], cwd=ROOT,
                       capture_output=True, text=True, timeout=1800)
    assert r.returncode == 0 and "PASS" in r.stdout, r.stdout[-3000:]
