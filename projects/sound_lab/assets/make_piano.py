"""Write logs/synth.wav: a piano-like note A4 (440 Hz) made from sine partials: no download, no recording.

  python projects/sound_lab/assets/make_piano.py

A struck string is not one sine: it has partials near 2x, 3x ... the note's frequency (a little sharp, more so the
higher they are: a stiff string), each loud at the strike and fading at its own pace, the high ones fastest. Add a
3 ms attack and a short thump of noise from the hammer and the ear says "piano". 1.342 s, mono, 16 bit, 24,414 Hz:
half of Sound Lab's output rate, so 32,768 samples fill the memory. To hear it on the board instead of the real
piano:  python projects/sound_lab/assets/wav2rom.py projects/sound_lab/logs/synth.wav   then build again.
"""
import wave
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
RATE = 50e6 / 16 / 64 / 2          # 24,414.0625 Hz
N = 32768
F0 = 440.0

t = np.arange(N) / RATE
rng = np.random.default_rng(1)
y = np.zeros(N)
for k in range(1, 28):
    f = k * F0 * np.sqrt(1 + 0.0004 * k * k)          # stiff string: partials a little sharp
    if f > 0.45 * RATE:
        break
    amp = (1.0 / k ** 1.1) * abs(np.sin(np.pi * k / 8.3)) ** 0.5   # the hammer's place on the string
    fast, slow = np.exp(-t * (3.0 + 1.1 * k)), np.exp(-t * (0.9 + 0.12 * k))
    y += amp * (0.7 * fast + 0.3 * slow) * np.sin(2 * np.pi * f * t + rng.uniform(0, 0.3))
thump = rng.normal(size=N) * np.exp(-t * 180)
thump = np.convolve(thump, np.ones(12) / 12, mode="same")          # a dull knock, not a hiss
y += 0.25 * thump
y *= 1 - np.exp(-t / 0.003)                                        # the attack
fade = int(0.06 * RATE)
y[-fade:] *= np.linspace(1, 0, fade) ** 2                          # end at zero: no click
y = np.round(y / np.abs(y).max() * 30000).astype("<i2")

OUT = HERE.parent / "logs" / "synth.wav"
OUT.parent.mkdir(exist_ok=True)
with wave.open(str(OUT), "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(round(RATE))
    w.writeframes(y.tobytes())
print(f"OK: logs/synth.wav, {N} samples, {N / RATE:.3f} s, peak {np.abs(y).max()}")
