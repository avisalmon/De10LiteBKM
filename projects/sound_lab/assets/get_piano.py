"""Fetch the piano note Sound Lab plays, and put it in the wave memory (assets/piano.wav, assets/piano.hex).

  python projects/sound_lab/assets/get_piano.py            the note A4, velocity layer 10
  python projects/sound_lab/assets/get_piano.py A4 14      another layer: 1 (softest) .. 16 (hardest)

The sample is from the Salamander Grand Piano (a Yamaha C5 recorded by Alexander Holm, CC BY 3.0; assets/README.md).
It is downloaded as FLAC into logs/ (not kept in the repo), turned into mono 16-bit at 24,414 Hz by ffmpeg (which
low-passes before it lowers the rate), then cut to the memory's 1.342 s by wav2rom.py. Keep the note A4: buttons A
and B play it faster and slower, and the digits show the frequency for an A4 recording.
Needs ffmpeg: on PATH, or in C:\\ffmpeg\\bin.
"""
import shutil
import subprocess
import sys
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
LOGS = HERE.parent / "logs"
URL = "https://raw.githubusercontent.com/sfzinstruments/SalamanderGrandPiano/master/Samples/{}.flac"


def main():
    note = sys.argv[1] if len(sys.argv) > 1 else "A4"
    layer = sys.argv[2] if len(sys.argv) > 2 else "10"
    name = f"{note}v{layer}"
    ffmpeg = shutil.which("ffmpeg") or str(Path(Path(HERE.anchor), "ffmpeg", "bin", "ffmpeg.exe"))
    if not Path(ffmpeg).exists():
        sys.exit("FAIL: ffmpeg not found (put it on PATH)")
    LOGS.mkdir(exist_ok=True)
    flac, wav = LOGS / f"{name}.flac", LOGS / f"{name}_mono.wav"
    if not flac.exists():
        print("downloading", URL.format(name))
        urllib.request.urlretrieve(URL.format(name), flac)
    subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-i", str(flac), "-ac", "1", "-ar", "24414",
                    "-c:a", "pcm_s16le", str(wav)], check=True)
    subprocess.run([sys.executable, str(HERE / "wav2rom.py"), str(wav)], check=True)


if __name__ == "__main__":
    main()
