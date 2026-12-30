# Sound Lab's assets

| File | What it is |
|---|---|
| `piano.wav` | The sound the board plays in mode 1: 1.342 s of a piano note A4, mono, 16 bit, 24,414 Hz. |
| `piano.hex` | The same samples as the block memory's contents (`$readmemh`), written by `wav2rom.py`. |
| `get_piano.py` | Downloads the piano sample and makes the two files above. |
| `wav2rom.py` | Puts any WAV file into the memory (and saves what the board will play as `piano.wav`). |
| `make_piano.py` | A piano-like note made from sine partials, no download: `logs/synth.wav`, to try with `wav2rom.py`. |

## The piano sample: credit and licence

`piano.wav` and `piano.hex` are an excerpt of **A4v10** from the **Salamander Grand Piano V3** by **Alexander Holm**
(a Yamaha C5 grand, 48 kHz / 24 bit), licensed under
[Creative Commons Attribution 3.0](https://creativecommons.org/licenses/by/3.0/). Source:
<https://github.com/sfzinstruments/SalamanderGrandPiano>.

Changes made here: mixed to mono, resampled to 24,414 Hz, 16 bit, cut to the first 1.342 s with a 0.3 s fade-out,
and scaled to a peak of 30,000.
