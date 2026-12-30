"""Put a sound into the wave memory: assets/piano.hex (one 16-bit sample per line, in hex) and assets/piano.wav.

  python projects/sound_lab/assets/wav2rom.py my_sound.wav    any WAV: 8, 16 or 24 bit, mono or stereo, any rate
  python projects/sound_lab/assets/wav2rom.py                 assets/piano.wav -> assets/piano.hex, as it is

The memory holds 32,768 samples played at 24,414.0625 Hz (half the output rate): 1.342 s. A file you give is mixed
to mono, cut at its first sound, brought to that rate (low-pass first, so nothing folds back), cut to length with
a 0.3 s fade to zero (padded with silence when shorter), and scaled so its peak is 30,000. The result is saved as
assets/piano.wav too: exactly what the board plays, to listen to on the PC. For A and B to show the right
frequency the sound must be the note A4 (440 Hz). Then build the design again: the memory is filled when the FPGA
is configured. The piano that ships here comes from assets/get_piano.py (see assets/README.md for its licence).
"""
import sys
import wave
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
RATE = 50e6 / 16 / 64 / 2
N = 32768
PEAK = 30000


def load(path):
    with wave.open(str(path), "rb") as w:
        ch, width, rate, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        raw = w.readframes(n)
    if width == 2:
        x = np.frombuffer(raw, "<i2").astype(float)
    elif width == 1:
        x = (np.frombuffer(raw, "u1").astype(float) - 128) * 256
    elif width == 3:
        b = np.frombuffer(raw, "u1").reshape(-1, 3).astype(np.int32)
        x = ((b[:, 0] | (b[:, 1] << 8) | (b[:, 2] << 16)) << 8 >> 8).astype(float) / 256
    else:
        sys.exit(f"FAIL: {width * 8}-bit WAV: save it as 16 or 24 bit")
    return x.reshape(-1, ch).mean(axis=1), rate


def prepare(path):
    """A sound file as the memory wants it: mono, from its first sound, at RATE, N samples, faded, peak PEAK."""
    x, rate = load(path)
    loud = np.flatnonzero(np.abs(x) > 0.01 * np.abs(x).max())
    x = x[max(0, loud[0] - int(0.002 * rate)):]              # start 2 ms before the first sound
    if abs(rate - RATE) > 1:
        if rate > RATE:                                      # going down: remove what the new rate cannot hold
            taps = np.arange(-64, 65)
            fir = np.sinc(0.9 * RATE / rate * taps) * np.hamming(129)
            x = np.convolve(x, fir / fir.sum(), mode="same")
        x = np.interp(np.arange(0, len(x) - 1, rate / RATE), np.arange(len(x)), x)
    if len(x) > N:
        x = x[:N]
        fade = int(0.3 * RATE)
        x[-fade:] *= np.linspace(1, 0, fade) ** 2
    x = np.concatenate([x, np.zeros(N)])[:N]
    return np.round(x / np.abs(x).max() * PEAK).astype(np.int64)


def main():
    if len(sys.argv) > 1:
        x = prepare(Path(sys.argv[1]))
        with wave.open(str(HERE / "piano.wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(round(RATE))
            w.writeframes(x.astype("<i2").tobytes())
        src = Path(sys.argv[1]).name
    else:
        x, _ = load(HERE / "piano.wav")
        x = x.astype(np.int64)
        src = "piano.wav"
    if len(x) != N:
        sys.exit(f"FAIL: {len(x)} samples, the memory holds {N}")
    (HERE / "piano.hex").write_text("".join(f"{v & 0xFFFF:04x}\n" for v in x), encoding="ascii", newline="\n")
    print(f"OK: piano.hex from {src}: {N} samples, {N / RATE:.3f} s, peak {np.abs(x).max()}")


if __name__ == "__main__":
    main()
