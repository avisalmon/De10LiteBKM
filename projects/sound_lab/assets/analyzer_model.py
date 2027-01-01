"""Sound Lab mic analyzer (SW[1:0] = 10 SCAN, 11 ALL): the bit-exact Python twin of the RTL.

It computes what the hardware computes, with the same integer arithmetic: the input scaling and window, the
two 1024-point FFTs (fft2_1024.sv), the log unit, the bars, the metrics (GAIN, THD, FLAT, SINAD), the response
curve and the whole 640 x 480 screen. The testbenches read the vectors it writes and compare every number.

  python projects/sound_lab/assets/analyzer_model.py make       hann1024.bin, twiddle1024.hex, log_lut.hex,
                                                                exp_lut.hex (multitone.hex is made once: --multitone)
  python projects/sound_lab/assets/analyzer_model.py selftest   the FFT and log unit against numpy / floating point
  python projects/sound_lab/assets/analyzer_model.py constants  the numbers the RTL uses, as localparams
  python projects/sound_lab/assets/analyzer_model.py expect     sim/fft2_in.hex, fft2_out.hex (the FFT pair),
                                                                core_*.hex (the core, two runs), screen_cases.hex
  python projects/sound_lab/assets/analyzer_model.py render <case> out.png   the screen of a case (name or number)
  python projects/sound_lab/assets/analyzer_model.py compare <case> picture.ppm [diff.png]
                                                                a picture from the testbench against the model

Numbers: 48,828.125 samples/s (50 MHz / 1024), 1024-point FFT, one bin = 47.68 Hz, bins 0..255 shown (0..12.2 kHz).
L(p) is 64 x log2(p), the unit every level is kept in: 64 L = a power x2 = 3.01 dB; 21.26 L = 1 dB.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)
ROOT = os.path.dirname(os.path.dirname(PROJ))
ASSETS = HERE
SIM = os.path.join(PROJ, "sim")
FONT_SV = os.path.join(ROOT, "lib", "rtl", "font8x8.sv")

N = 1024                    # FFT points
NH = 512                    # bins 0..511 (the inputs are real)
NB = 256                    # bins shown: 0..255
FS = 50_000_000 / 1024      # 48,828.125 samples/s
BIN_HZ = FS / N             # 47.68 Hz
TONES = list(range(3, 256, 2))      # odd bins 3..255: 127 tones, 143 Hz .. 12.2 kHz
XMAX = 131056               # FFT input limit, 2^17 - 16: 10 stages cannot overflow
TW_ONE = 131071             # twiddle scale (Q17)
REF = 30                    # bars: a power of 2^30 (L = 1920) is a full bar
BAR_K = 4281                # bar px per L, Q16: 100 px = 1531 L = 72 dB
DB_K = 3083                 # dB per L, Q16 (10 log10(2) / 64)
GOOD_L, FAIR_L = 628, 309   # quality: >= 30 dB GOOD, >= 15 dB FAIR (the same as the shown dB; tuned on a real room)
RESP_K = 7182               # response px per L, Q16: 2.33 px per dB, 20 dB = 47 px
FLAT_LO, FLAT_HI = 5, 209   # flatness over the tones from 238 Hz to 9,965 Hz
K_FIRST, K_LAST = 3, 255    # SCAN: the tones it steps through
QUIET_STEPS = 12            # SCAN: silent steps after a sweep (the last one measures the noise)
HZ_K = 195313               # Hz = (k * HZ_K + 2048) >> 12
THD_NONE = 1023             # THD when no harmonic of the tone fits on the screen (the tone is above 6.1 kHz)


def sign(v, bits):
    v &= (1 << bits) - 1
    return v - (1 << bits) if v >> (bits - 1) else v


def rnd(x):
    return int(math.floor(x + 0.5))


def rev10(n):
    return int(f"{n:010b}"[::-1], 2)


# ---------------------------------------------------------------- tables (assets/)
def hann_table():
    """Hann window, Q16: 0 .. 65536 (periodic, so 1024-sample repeats are exact)."""
    return [rnd(65536 * 0.5 * (1 - math.cos(2 * math.pi * n / N))) for n in range(N)]


def twiddle_table():
    """W(k) = cos - j sin (2 pi k / 1024), k = 0..511, as (c, s) in Q17."""
    out = []
    for k in range(NH):
        a = 2 * math.pi * k / N
        out.append((min(rnd(math.cos(a) * TW_ONE), TW_ONE), min(rnd(math.sin(a) * TW_ONE), TW_ONE)))
    return out


def log_lut():
    """64 L of 1 + m/64 for the 6 bits after the leading one, from the middle of each step."""
    return [rnd(64 * math.log2(1 + (m + 0.5) / 64)) for m in range(64)]


def exp_lut():
    """16000 x 2^(-r/128): THD from a difference of L (tenths of a percent, x16)."""
    return [rnd(16000 * 2 ** (-r / 128)) for r in range(128)]


_TW = _HANN = _MT = None


def tw():
    global _TW
    if _TW is None:
        _TW = twiddle_table()
    return _TW


def hann():
    global _HANN
    if _HANN is None:
        _HANN = hann_table()
    return _HANN


def write_hex(path, values, digits):
    mask = (1 << (4 * digits)) - 1
    with open(path, "w", newline="\n") as f:
        f.write("".join(f"{v & mask:0{digits}X}\n" for v in values))


def write_bin(path, values, bits):
    """One value per line in binary ($readmemb): words that are not whole hex digits (Quartus warning 10230)."""
    with open(path, "w", newline="\n") as f:
        f.write("".join(f"{v & ((1 << bits) - 1):0{bits}b}\n" for v in values))


def read_hex(path, bits):
    return [sign(int(t, 16), bits) for t in open(path).read().split()]


# ---------------------------------------------------------------- the multitone (made once, then read)
def make_multitone():
    """127 equal tones at the odd bins 3..255, phases chosen for a low crest factor (Newman's start, then
    clip-and-restore), peak 0.98 of full scale. Made once with numpy and kept: the board plays the file."""
    import numpy as np
    k = np.array(TONES)
    phi = np.pi * np.arange(len(k)) ** 2 / len(k)
    best, best_x = 9.0, None
    for _ in range(400):
        spec = np.zeros(NH + 1, complex)
        spec[k] = np.exp(1j * phi)
        x = np.fft.irfft(spec, N)
        crest = np.abs(x).max() / np.sqrt(np.mean(x ** 2))
        if crest < best:
            best, best_x = crest, x
        lim = 1.3 * np.sqrt(np.mean(x ** 2))
        phi = np.angle(np.fft.rfft(np.clip(x, -lim, lim))[k])
    x = best_x / np.abs(best_x).max() * 0.98 * 32767
    return [int(v) for v in np.round(x)]


def multitone():
    global _MT
    if _MT is None:
        _MT = read_hex(os.path.join(ASSETS, "multitone.hex"), 16)
    return _MT


def make(new_multitone=False):
    write_bin(os.path.join(ASSETS, "hann1024.bin"), hann_table(), 17)
    write_hex(os.path.join(ASSETS, "twiddle1024.hex"),
              [((c & 0x3FFFF) << 18) | (s & 0x3FFFF) for c, s in twiddle_table()], 9)
    write_hex(os.path.join(ASSETS, "log_lut.hex"), log_lut(), 2)
    write_hex(os.path.join(ASSETS, "exp_lut.hex"), exp_lut(), 4)
    mt = os.path.join(ASSETS, "multitone.hex")
    if new_multitone or not os.path.exists(mt):
        write_hex(mt, make_multitone(), 4)
        print("NEW: assets/multitone.hex")
    print("OK: assets/hann1024.bin (1024 x 17), twiddle1024.hex (512 x 36), log_lut.hex (64), exp_lut.hex (128)")


# ---------------------------------------------------------------- the FFT (src/fft2_1024.sv, one datapath)
def half(v):
    return (v + 1) >> 1


def fft1024(xre, xim=None):
    """Radix-2 decimation in time, in place, 1/2 per stage: output = DFT / 1024, natural order, 18-bit."""
    t = tw()
    if xim is None:
        xim = [0] * N
    mem = [None] * N
    for n in range(N):
        assert -131072 <= xre[n] < 131072 and -131072 <= xim[n] < 131072
        mem[rev10(n)] = (xre[n], xim[n])
    for stage in range(10):
        span = 1 << stage
        for bf in range(NH):
            j = bf & (span - 1)
            top = ((bf >> stage) << (stage + 1)) | j
            bot = top | span
            c, s = t[j << (9 - stage)]
            ar, ai = mem[top]
            br, bi = mem[bot]
            tr = (c * br + s * bi + 65536) >> 17
            ti = (c * bi - s * br + 65536) >> 17
            out = (half(ar + tr), half(ai + ti), half(ar - tr), half(ai - ti))
            assert all(-131072 <= v < 131072 for v in out), "FFT overflow"
            mem[top] = out[0:2]
            mem[bot] = out[2:4]
    return mem


# ---------------------------------------------------------------- the log unit (L = 64 log2)
LOGT = log_lut()
EXPT = exp_lut()


def L(p):
    """64 x log2(p) in integers: the leading one's position x 64 + a table of the next 6 bits. L(0) = 0."""
    if p <= 0:
        return 0
    e = p.bit_length() - 1
    m = ((p << 6) >> e) & 63 if e < 6 else (p >> (e - 6)) & 63
    return 64 * e + LOGT[m]


def db(xl):
    """A difference of L as whole dB, rounded, -99..99."""
    return max(-99, min(99, (xl * DB_K + 32768) >> 16))


def grade(xl):
    """0 GOOD (>= 30 dB), 1 FAIR (>= 15 dB), 2 POOR."""
    return 0 if xl >= GOOD_L else 1 if xl >= FAIR_L else 2


def thd10(d):
    """THD in tenths of a percent from d = L(harmonics) - L(tone): 1000 x 2^(d/128), 0..999."""
    if d >= 0:
        return 999
    q, r = (-d) >> 7, (-d) & 127
    return 0 if q >= 14 else min(999, ((EXPT[r] >> q) + 8) >> 4)


def bar(p):
    """Bar height 0..100 px for a bin's power (relative to the FFT's full scale)."""
    return max(0, min(100, 100 + (((L(p) - 64 * REF) * BAR_K) >> 16)))


def hz(k):
    return (k * HZ_K + 2048) >> 12


# ---------------------------------------------------------------- input: shift, saturate, window
SCAN, ALL = 0, 1
C_TONE, C_HARM, C_NOISE = 0, 1, 2       # mic bar classes (colours TONE, HARM, NOISE)
D_NONE, D_TONE, D_NOISE = 0, 1, 2       # response dot kinds
TONE_SET = set(TONES)


def shift_for(peak):
    """The right shift that brings the W0 peak under 2^16, half the FFT's input range: 0..8."""
    return max(0, peak.bit_length() - 16)


def scale(c, sh):
    """(x, saturated): a 24-bit container shifted right and held inside +-XMAX."""
    x = c >> sh
    return max(-XMAX, min(XMAX, x)), not -XMAX <= x <= XMAX


def window(x, w):
    """x times the window (Q16, 65536 = 1: then exactly x)."""
    return (x * w + 32768) >> 16


def near_clip(m):
    """The mic's top byte says it is within 0.8 % of full scale."""
    return ((m >> 16) & 0xFF) in (0x7F, 0x80)


def powers(xw):
    """Bins 0..511 of one channel: re^2 + im^2 of the 1024-point FFT (DFT / 1024)."""
    return [re * re + im * im for re, im in fft1024(xw)[:NH]]


def harm_set(j, k):
    """Bin j is within 1 of a harmonic h*k (h = 2..5) whose three bins are all on the screen (up to bin 255)."""
    return any(h * k + 1 <= NB - 1 and abs(j - h * k) <= 1 for h in range(2, 6))


def mic_class(mode, j, k, quiet):
    if mode == ALL:
        return C_TONE if j in TONE_SET else C_NOISE
    if quiet:
        return C_NOISE
    if abs(j - k) <= 1:
        return C_TONE
    return C_HARM if harm_set(j, k) else C_NOISE


def clamp13(v):
    return max(-4096, min(4095, v))


def analyse(mode, k, quiet, ps, pm, shs, shm):
    """The numbers of one measured window, from the two channels' bin powers (0..511). What is measured is what
    the screen shows: "everything else" (SINAD) and the harmonics (THD) are counted over bins 2..255, up to
    12.2 kHz. What the microphone hears above that (a third harmonic at 15 kHz, say) changes no number."""
    corr = 128 * (shm - shs)
    r = {"bars": [(bar(ps[j]), bar(pm[j]), mic_class(mode, j, k, quiet)) for j in range(NB)]}
    tone = (lambda j: j in TONE_SET) if mode == ALL else (lambda j: abs(j - k) <= 1)
    rest = sum(pm[j] for j in range(2, NB) if not tone(j))      # everything else on the screen
    if mode == SCAN:
        ts = ps[k - 1] + ps[k] + ps[k + 1]
        tm = pm[k - 1] + pm[k] + pm[k + 1]
        hm = sum(pm[j] for j in range(NB) if harm_set(j, k))
        r["ref"] = L(ts) + 128 * shs
        r["gain_l"] = L(tm) - L(ts) + corr
        r["thd"] = thd10(L(hm) - L(tm)) if 2 * k + 1 <= NB - 1 else THD_NONE
        r["flat"] = 0
    else:
        ts = sum(ps[t] for t in TONES)
        tm = sum(pm[t] for t in TONES)
        r["gain_l"] = L(tm) - L(ts) + corr
        r["thd"] = 0
        g = {t: L(pm[t]) - L(ps[t]) + corr for t in TONES}
        snr = {t: L(pm[t]) - L((pm[t - 1] + pm[t + 1]) >> 1) for t in TONES}
        fl = [g[t] for t in TONES if FLAT_LO <= t <= FLAT_HI]
        r["flat"] = min(99, ((max(fl) - min(fl)) * DB_K + 65536) >> 17)
        r["tones"] = [(t, grade(snr[t]), clamp13(g[t])) for t in TONES]
        r["noise"] = [(e, clamp13(L(pm[e]) - L(ps[e + 1]) + corr)) for e in range(2, NB, 2)]
    r["sinad_l"] = L(tm) - L(rest)
    r["pm"], r["shm"] = pm, shm
    return r


def screen_words(raw, valid, fresh):
    """The response RAM the screen reads: per bin {kind 2, grade 2, dim 1, yoff 7}; 0 = nothing."""
    tops = [raw[j][1] for j in TONES if valid[j]]
    top = max(tops) if tops else 0
    out = []
    for j in range(NB):
        if not valid[j]:
            out.append(0)
            continue
        g, v = raw[j]
        y = max(0, min(127, 8 + (((top - v) * RESP_K) >> 16)))
        if j & 1:
            out.append((D_TONE << 10) | (g << 8) | ((0 if fresh[j] else 1) << 7) | y)
        else:
            out.append((D_NOISE << 10) | y)
    return out


# ---------------------------------------------------------------- the core, sample pair by sample pair
SC_FIELDS = ("have", "quiet", "k", "nomic", "clip", "gain", "thd", "sinad", "flat", "grade")


class Analyzer:
    """src/mic_analyzer.sv: the two windows, the controller, the analysis and the RAMs the screen reads.

    W0 (1024 pairs) lets the room settle and finds each channel's peak (its shift); W1 (1024 pairs) is measured:
    shifted, windowed (Hann in SCAN, none in ALL) and loaded into the two FFTs. At the end of W1 the controller
    moves on first (the next tone, quiet, a new sweep), then the analysis of that W1 runs (in W0, in the RTL)."""

    def __init__(self, mode, k_first=K_FIRST, k_last=K_LAST, quiet_steps=QUIET_STEPS):
        self.kf, self.kl, self.qs = k_first, k_last, quiet_steps
        self.results = []
        self.restart(mode)

    def restart(self, mode):
        """Reset or a mode change: stop everything, forget the curve, start again at the first tone."""
        self.mode = mode
        self.k, self.quiet, self.q, self.hold = self.kf, 0, 0, 0
        self.n = self.w = 0
        self.pk_s = self.pk_m = self.shs = self.shm = 0
        self.xs, self.xm = [0] * N, [0] * N
        self.m0 = self.nomic = self.clip = 0
        self.raw = [(0, 0)] * NB
        self.valid, self.fresh = [0] * NB, [0] * NB
        self.bars, self.screen = [0] * NB, [0] * NB
        self.sc = dict.fromkeys(SC_FIELDS, 0)
        self.ref_s = 0

    def event(self, e):
        """M mode change, H hold on/off, L / R one tone down / up (SCAN): measure again from W0."""
        if e == "M":
            self.restart(1 - self.mode)
        elif e == "H":
            self.hold ^= 1
        elif e in "LR" and self.mode == SCAN:
            self.k = self.kl if self.quiet else max(self.kf, min(self.kl, self.k + (2 if e == "R" else -2)))
            self.quiet = self.q = 0
            self.n = self.w = 0

    def pair(self, s, m):
        cs, cm = s << 8, m
        if self.w == 0:
            if self.n == 0:
                self.pk_s = self.pk_m = 0
            self.pk_s, self.pk_m = max(self.pk_s, abs(cs)), max(self.pk_m, abs(cm))
            if self.n == N - 1:
                self.shs, self.shm = shift_for(self.pk_s), shift_for(self.pk_m)
        else:
            if self.n == 0:
                self.m0, self.nomic, self.clip = m, 1, 0
            w = hann()[self.n] if self.mode == SCAN else 65536
            x, sat_s = scale(cs, self.shs)
            y, sat_m = scale(cm, self.shm)
            self.xs[self.n], self.xm[self.n] = window(x, w), window(y, w)
            self.nomic &= int(m == self.m0)
            self.clip |= int(sat_s or sat_m or near_clip(m))
        self.n = (self.n + 1) % N
        if self.n == 0:
            self.w ^= 1
            if self.w == 0:
                self.w1_end()

    def w1_end(self):
        mode, k, quiet, hold = self.mode, self.k, self.quiet, self.hold
        noise = quiet and (hold or self.q == self.qs - 1)
        if mode == SCAN and not hold:
            if not quiet:
                if k < self.kl:
                    self.k += 2
                else:
                    self.quiet, self.q = 1, 0
            elif self.q < self.qs - 1:
                self.q += 1
            else:
                self.quiet, self.k = 0, self.kf
                self.fresh = [0] * NB
        self.results.append(self.analysis(mode, k, quiet, noise, hold))

    def put(self, j, g, v):
        self.raw[j] = (g, v)
        self.valid[j] = self.fresh[j] = 1

    def analysis(self, mode, k, quiet, noise, hold):
        if mode == ALL and hold:
            return self.snap()
        r = analyse(mode, k, quiet, powers(self.xs), powers(self.xm), self.shs, self.shm)
        self.bars = [(hs << 9) | (hm << 2) | c for hs, hm, c in r["bars"]]
        sc = self.sc
        sc["nomic"], sc["clip"] = self.nomic, self.clip
        if mode == SCAN and quiet:
            sc["quiet"] = 1
            if noise and not self.nomic:
                for e in range(2, NB, 2):
                    self.put(e, 0, clamp13(L(r["pm"][e]) + 128 * self.shm - self.ref_s))
        else:
            sc.update(have=1, quiet=0, k=k if mode == SCAN else 0, gain=db(r["gain_l"]), thd=r["thd"],
                      sinad=db(r["sinad_l"]), flat=r["flat"], grade=grade(r["sinad_l"]))
            if mode == SCAN:
                self.ref_s = r["ref"]
                if not self.nomic:
                    self.put(k, grade(r["sinad_l"]), clamp13(r["gain_l"]))
            elif not self.nomic:
                for t, g, v in r["tones"]:
                    self.put(t, g, v)
                for e, v in r["noise"]:
                    self.put(e, 0, v)
        self.screen = screen_words(self.raw, self.valid, self.fresh)
        return self.snap()

    def snap(self):
        return {"mode": self.mode, "hold": self.hold, "sc": dict(self.sc), "bars": list(self.bars),
                "screen": list(self.screen), "raw": list(self.raw), "valid": list(self.valid),
                "fresh": list(self.fresh), "shs": self.shs, "shm": self.shm}


# ---------------------------------------------------------------- a room, and the closed loop
class Room:
    """A deterministic room for the testbenches, in the mic's 24-bit units: the speaker x gain, `delay` samples
    late, plus a second harmonic (d^2 >> h2) and uniform noise; or a constant (no mic: -1). With `echo` the
    sound also arrives `echo` samples later, as loud: a comb, silent at the bins 512 / echo x 1, 3, 5..."""

    def __init__(self, gain=8, h2=17, noise=1024, delay=3, seed=1, const=None, echo=0):
        import random
        self.gain, self.h2, self.noise, self.const, self.echo = gain, h2, noise, const, echo
        self.hist = [0] * (delay + echo)
        self.rng = random.Random(seed)

    def __call__(self, s):
        self.hist.append(s)
        d = self.hist.pop(0)
        if self.echo:
            d = (d + self.hist[self.echo - 1]) >> 1
        if self.const is not None:
            return self.const
        m = self.gain * d + ((d * d) >> self.h2) + self.rng.randint(-self.noise, self.noise)
        return max(-(1 << 23), min((1 << 23) - 1, m))


def simulate(mode, analyses, events=(), rooms=(), amp=20000, **kw):
    """Run the loop until `analyses` results: the controller picks the tone, an ideal NCO plays exactly k
    cycles per 1024 samples (phase continuous; silence when quiet) or the multitone plays, the room answers.
    events: (after_results, window, n, letters) fire at that window position; rooms: (after_results, window, n,
    Room) take over there. Returns the analyzer and one row per pair: (letters, k, quiet, s, m)."""
    an = Analyzer(mode, **kw)
    ev, rm = sorted(events), sorted(rooms, key=lambda r: r[:3])
    room, phase, idx, rows = Room(), 0, 0, []
    while len(an.results) < analyses:
        if rm and len(an.results) >= rm[0][0] and (an.w, an.n) == rm[0][1:3]:
            room = rm.pop(0)[3]
        letters = ""
        if ev and len(an.results) >= ev[0][0] and (an.w, an.n) == ev[0][1:3]:
            letters = ev.pop(0)[3]
            for e in letters:
                an.event(e)
        if an.mode == SCAN:
            s = 0 if an.quiet else rnd(amp * math.sin(2 * math.pi * phase / 2 ** 32))
            phase = (phase + ((0 if an.quiet else an.k) << 22)) & 0xFFFFFFFF
        else:
            s = (multitone()[idx] * amp) >> 15
        idx = (idx + 1) % N
        m = room(s)
        rows.append((letters, an.k, an.quiet, s, m))
        an.pair(s, m)
    return an, rows


# ---------------------------------------------------------------- the board's own sound, from a report line
_SINE_Q = None


def sine_table():
    """The quarter wave of lib/rtl/sine_gen.sv, read from its source: 256 values."""
    global _SINE_Q
    if _SINE_Q is None:
        import re
        text = open(os.path.join(ROOT, "lib", "rtl", "sine_gen.sv")).read()
        q = {int(i): int(v) for i, v in re.findall(r"q\[(\d+)\] = 15'd(\d+);", text)}
        _SINE_Q = [q[i] for i in range(256)]
    return _SINE_Q


def board_sine(ph, volume):
    """sine_gen's sample when the top 10 bits of its phase are ph (volume 0..4095)."""
    mag = sine_table()[(~ph if ph & 256 else ph) & 255]
    return ((-mag if ph & 512 else mag) * volume) >> 12


def board_window(mode, k, ph, volume):
    """The 1024 samples the board plays in a window whose first one has the label ph (the report line's PH).
    SCAN: the sine's phase, which grows by k every sample; ALL: the place in the multitone's file."""
    if mode == ALL:
        return [(multitone()[(ph + n) & 1023] * volume) >> 12 for n in range(N)]
    return [board_sine((ph + n * k) & 1023, volume) for n in range(N)]


def measure(mode, k, s, m):
    """What the analyzer makes of a steady sound: W0 and W1 with the same 1024 pairs (s the speaker's samples,
    m the microphone's). Returns the snapshot of that one analysis: sc, bars, screen, shs, shm..."""
    an = Analyzer(mode, k_first=k if mode == SCAN else K_FIRST)
    an.hold = 1 if mode == SCAN else 0          # SCAN: the tone stays (ALL on hold would not measure)
    for _ in range(2):
        for a, b in zip(s, m):
            an.pair(a, b)
    return an.results[-1]


# ---------------------------------------------------------------- the testbenches' vectors (sim/)
def fft_vectors():
    """Pairs of 1024 inputs for sim/tb_fft2_1024.sv: random, the worst cases for overflow, tones, an impulse."""
    import random
    rng = random.Random(7)
    sgn = lambda v: 1 if v >= 0 else -1
    rand = [rng.randint(-XMAX, XMAX) for _ in range(N)]
    vs = [
        (rand, [rng.randint(-XMAX, XMAX) for _ in range(N)]),
        ([XMAX] * N, [-XMAX] * N),
        ([XMAX * (1 - 2 * (n & 1)) for n in range(N)],
         [XMAX * sgn(math.cos(2 * math.pi * 5 * n / N)) for n in range(N)]),
        ([rnd(XMAX * math.sin(2 * math.pi * 37 * n / N)) for n in range(N)],
         [window(rnd(65535 * math.sin(2 * math.pi * 100.5 * n / N)), hann()[n]) for n in range(N)]),
        ([XMAX if n == 1 else 0 for n in range(N)], [rng.randint(-300, 300) for _ in range(N)]),
    ]
    return vs


def core_case():
    """The core testbench's run (k 3..9, 2 quiet steps): sweeps (the second one in a room with an echo, so the
    tones differ), steps in W1 and late in W0, hold in a tone and in quiet, no mic, clipping, ALL (twice with an
    echo: FLAT, grades) with hold, and two mode changes. The testbench gives a pair every 32 clocks, so the
    analysis of a W1 (27,675 clocks) ends at pair 865 of the next W0: the steps and holds at W0 700..900 come
    while it still runs (it must go on), the mode changes at W0 900 after it (they would stop it)."""
    events = [(13, 1, 300, "R"), (14, 0, 800, "L"), (15, 1, 100, "H"), (17, 0, 900, "L"), (18, 1, 500, "H"),
              (20, 1, 10, "H"), (22, 0, 750, "R"), (23, 1, 200, "H"), (30, 0, 900, "M"), (33, 1, 50, "H"),
              (35, 0, 800, "H"), (37, 0, 900, "M")]
    rooms = [(6, 0, 0, Room(echo=64)), (12, 0, 0, Room()), (26, 0, 0, Room(const=-1)),
             (28, 1, 512, Room(gain=440)), (30, 0, 0, Room()), (31, 0, 0, Room(echo=4)), (35, 0, 0, Room()),
             (36, 0, 0, Room(const=-1)), (37, 0, 0, Room())]
    return simulate(SCAN, 39, events, rooms, k_first=3, k_last=9, quiet_steps=2)


def core_case_hi():
    """A second, short run for the harmonics that leave the screen (a set h k +- 1 counts only while h k is at
    most 254): tones 49..131 and 1 quiet window, walked with R steps right after a window's end, while its
    analysis still runs: 49, 51 (5 k = 245, then 255), 63, 65 (4 k = 252, 260), 83, 85 (3 k = 249, 255), 127,
    129 (2 k = 254, then 258: no harmonic left, THD shows none), 131, the noise window, 49 again. The room is
    noisy, so a set more or less shows in THD."""
    events = [(2, 0, 1, "R")] * 5 + [(4, 0, 1, "R")] * 8 + [(6, 0, 1, "R")] * 20
    return simulate(SCAN, 11, events, [(0, 0, 0, Room(noise=30000))], k_first=49, k_last=131, quiet_steps=1)


def pack_sc(sc):
    return ((sc["have"] << 46) | (sc["quiet"] << 45) | (sc["k"] << 37) | (sc["nomic"] << 36) | (sc["clip"] << 35)
            | ((sc["gain"] & 0xFF) << 27) | (sc["thd"] << 17) | ((sc["sinad"] & 0xFF) << 9) | (sc["flat"] << 2)
            | sc["grade"])


def pack_bin(r, j):
    g, v = r["raw"][j] if r["valid"][j] else (0, 0)
    return ((r["valid"][j] << 44) | (r["fresh"][j] << 43) | (g << 41) | ((v & 0x1FFF) << 28) | (r["bars"][j] << 12)
            | r["screen"][j])


def pack_row(letters, k, quiet, s, m):
    ev = sum(b for c, b in (("L", 8), ("R", 4), ("H", 2), ("M", 1)) if c in letters)
    return (ev << 49) | (quiet << 48) | (k << 40) | ((s & 0xFFFF) << 24) | (m & 0xFFFFFF)


def expect():
    os.makedirs(SIM, exist_ok=True)
    vs = fft_vectors()
    ins, outs = [len(vs)], [len(vs)]
    for a, b in vs:
        ins += [((x & 0x3FFFF) << 18) | (y & 0x3FFFF) for x, y in zip(a, b)]
        fa, fb = fft1024(a), fft1024(b)
        outs += [((fa[j][0] & 0x3FFFF) << 54) | ((fa[j][1] & 0x3FFFF) << 36) | ((fb[j][0] & 0x3FFFF) << 18)
                 | (fb[j][1] & 0x3FFFF) for j in range(NH)]
    write_hex(os.path.join(SIM, "fft2_in.hex"), ins, 9)
    write_hex(os.path.join(SIM, "fft2_out.hex"), outs, 18)
    print(f"OK: sim/fft2_in.hex, fft2_out.hex ({len(vs)} pairs of 1024)")
    runs = {}
    for name, case in (("core", core_case), ("core_hi", core_case_hi)):
        an, rows = case()
        runs[name] = an.results
        write_hex(os.path.join(SIM, name + "_stim.hex"), [len(rows)] + [pack_row(*r) for r in rows], 14)
        words = [len(an.results)]
        for r in an.results:
            words += [pack_sc(r["sc"])] + [pack_bin(r, j) for j in range(NB)]
        write_hex(os.path.join(SIM, name + "_expect.hex"), words, 12)
        print(f"OK: sim/{name}_stim.hex ({len(rows)} pairs), {name}_expect.hex ({len(an.results)} analyses)")
        for i, r in enumerate(an.results):
            sc = r["sc"]
            print(f"  {i:2d} {'ALL ' if r['mode'] else 'SCAN'} k {sc['k']:3d} gain {sc['gain']:+3d} thd {sc['thd']:3d}"
                  f" sinad {sc['sinad']:+3d} flat {sc['flat']:2d} grade {sc['grade']}"
                  f"{' quiet' if sc['quiet'] else ''}{' nomic' if sc['nomic'] else ''}{' clip' if sc['clip'] else ''}"
                  f"{' hold' if r['hold'] else ''} curve {sum(r['valid'])} bins, y"
                  f" {min([w & 127 for w in r['screen'] if w] or [0])}..{max([w & 127 for w in r['screen'] if w] or [0])}")
    cases = screen_cases(runs["core"], runs["core_hi"])
    write_screen_cases(cases)
    print(f"OK: sim/screen_cases.hex ({len(cases)} screens: {', '.join(n for n, _ in cases)})")


# ---------------------------------------------------------------- the screen (src/analyzer_screen.sv)
W, H = 640, 480
X0, X1 = 64, 576                            # the plots: 256 bins x 2 pixels
YC = 184                                    # the bars' axis (rows 184, 185): the speaker above it, the mic below
BOX_T, BOX_B = 80, 288                      # the bars' box: rows 80..287
R_T, R_B = 304, 431                         # the response box: its top and bottom lines
GRID_X = (148, 232, 316, 400, 483, 567)     # 2, 4 .. 12 kHz
GRID_Y = (312, 359, 405)                    # 0, -20, -40 dB under the strongest tone
MX0, MX1, MY0, MY1 = 596, 620, 96, 416      # the quality meter: SINAD 0..60 dB on 320 rows
MQ_K, MQ_FAIR, MQ_GOOD = 1365, 80, 160      # rows = (dB * MQ_K + 128) >> 8; the rows of 15 and of 30 dB
BG, GRID, AXIS, TEXT, TITLE, VALUE = 0x012, 0x235, 0x68A, 0xFFF, 0xFC0, 0x8EF
CLASS_RGB = (0x3D5, 0xF93, 0x46A, 0x46A)    # a mic bar: TONE, HARM, NOISE
NOISE_RGB, CURSOR = 0x46A, 0x330
GRADE_RGB = (0x3D5, 0xFC0, 0xF44, 0xF44)    # GOOD, FAIR, POOR
GRADE_DIM = (0x153, 0x551, 0x523, 0x523)    # the same at about a third: a tone of the sweep before
ZONE_RGB = (0x143, 0x442, 0x423)            # the meter's three zones, behind its bar
GRADE_WORD = ("GOOD", "FAIR", "POOR", "POOR")
STATUS = (("LOOPBACK: THE MIC IS NOT USED", 0x8EF), ("NO MIC: THE SIGNAL NEVER CHANGES", 0xF44),
          ("CLIP: TURN THE VOLUME DOWN", 0xFC0), ("HOLD", 0x8EF), ("QUIET: LISTENING TO THE ROOM", 0x68A))
_FONT = None


def load_font():
    """lib/rtl/font8x8.sv: code -> 8 rows, bit 0 the leftmost pixel."""
    global _FONT
    if _FONT is None:
        import re
        _FONT = {}
        for code, body in re.findall(r"7'h([0-9A-Fa-f]{2})\s*:\s*g\s*=\s*\{([^}]*)\}", open(FONT_SV).read()):
            rows = [int(b, 16) for b in re.findall(r"8'h([0-9A-Fa-f]{2})", body)]
            _FONT[int(code, 16)] = rows[::-1]           # the last byte listed is row 0
    return _FONT


def signed3(v, plus):
    """-99..99 in three characters, the sign next to the number; plus: + is shown too."""
    t, u = divmod(abs(v), 10)
    sign = "-" if v < 0 else "+" if plus else " "
    return f" {sign}{u}" if t == 0 else f"{sign}{t}{u}"


def status_of(r):
    """Which line of STATUS shows: the loopback test, then no mic, clip, hold, quiet; None = none."""
    sc = r["sc"]
    return (0 if r.get("loop") else 1 if sc["nomic"] else 2 if sc["clip"] else 3 if r["hold"] else
            4 if sc["quiet"] else None)


def text_cells(r):
    """(row, col) -> (char, colour) for every 16 x 16 character cell that is not a space."""
    sc, mode = r["sc"], r["mode"]
    cells = {}

    def put(row, col, s, colour):
        for i, ch in enumerate(s):
            if ch != " ":
                cells[(row, col + i)] = (ch, colour)

    put(1, 1, "MIC ANALYZER", TITLE)
    put(1, 15, "SW 11 ALL" if mode else "SW 10 SCAN", TEXT)
    put(1, 31, "127 TONES" if mode else f" {hz(sc['k']):5d} HZ", VALUE)
    put(3, 1, "GAIN", TEXT)
    put(3, 6, signed3(sc["gain"], True) + " DB", VALUE)
    if mode:
        put(3, 13, "FLAT", TEXT)
        put(3, 18, f"+-{sc['flat']:2d} DB", VALUE)
    else:
        put(3, 14, "THD", TEXT)
        put(3, 18, "--.- %" if sc["thd"] == THD_NONE else f"{sc['thd'] // 10:2d}.{sc['thd'] % 10} %", VALUE)
    put(3, 26, "SINAD", TEXT)
    put(3, 32, signed3(sc["sinad"], False) + " DB", VALUE)
    st = status_of(r)
    if st is not None:
        put(4, 1, *STATUS[st])
    put(4, 36, "QUAL", TEXT)
    put(7, 1, "SPK", VALUE)
    put(8, 1, "TX", AXIS)
    put(14, 1, "MIC", CLASS_RGB[C_TONE])
    put(15, 1, "RX", AXIS)
    put(18, 4, "RESPONSE: HOW MUCH ARRIVES", TEXT)
    put(19, 1, "  0", AXIS)
    put(22, 1, "-20", AXIS)
    put(25, 1, "-40", AXIS)
    put(27, 36, GRADE_WORD[sc["grade"]], GRADE_RGB[sc["grade"]])
    put(28, 0, "    0   2K   4K    6K   8K   10K  12K HZ", TEXT)
    if mode:
        put(29, 1, "A HOLD", AXIS)
        put(29, 18, "TONES", CLASS_RGB[C_TONE])
        put(29, 24, "NOISE+DIST", CLASS_RGB[C_NOISE])
    else:
        put(29, 1, "A HOLD  <> STEP", AXIS)
        put(29, 21, "TONE", CLASS_RGB[C_TONE])
        put(29, 26, "HARM", CLASS_RGB[C_HARM])
        put(29, 31, "NOISE", CLASS_RGB[C_NOISE])
    return cells


def meter_rows(sinad):
    return (max(0, min(60, sinad)) * MQ_K + 128) >> 8


def render(r):
    """The 640 x 480 picture (RGB444 ints, rows of columns): the pixel rules of analyzer_screen.sv, lowest first.
    r: mode, hold, loop (the loopback test is on), sc (the scalars), bars and screen (the two memories, 256
    words each)."""
    font = load_font()
    cells = text_cells(r)
    sc, mode = r["sc"], r["mode"]
    cursor = (not mode) and sc["have"] and not sc["quiet"]
    hq = meter_rows(sc["sinad"])
    img = []
    for y in range(H):
        row = []
        in_bars, in_resp = BOX_T <= y < BOX_B, R_T <= y <= R_B
        for x in range(W):
            c = BG
            in_x = X0 <= x < X1
            if x in GRID_X and (in_bars or in_resp):
                c = GRID
            if in_x and y in GRID_Y:
                c = GRID
            if in_x:
                j = (x - X0) >> 1
                if cursor and sc["k"] - 1 <= j <= sc["k"] + 1 and BOX_T <= y <= R_B:
                    c = CURSOR
                hs, hm, cls = r["bars"][j] >> 9, (r["bars"][j] >> 2) & 127, r["bars"][j] & 3
                if y < YC and YC - y <= hs:
                    c = VALUE
                if y >= YC + 2 and y - (YC + 2) < hm:
                    c = CLASS_RGB[cls]
                w = r["screen"][j]
                kind, g, dim, yd = w >> 10, (w >> 8) & 3, (w >> 7) & 1, R_T + (w & 127)
                if R_T < y < R_B:
                    if kind == D_TONE and yd - 1 <= y <= yd + 1:
                        c = (GRADE_DIM if dim else GRADE_RGB)[g]
                    if kind == D_NOISE and yd <= y <= yd + 1:
                        c = NOISE_RGB
                if y in (YC, YC + 1, R_T, R_B):
                    c = AXIS
            if x == X0 - 1 and (in_bars or in_resp):
                c = AXIS
            if MX0 <= x < MX1 and MY0 <= y < MY1:
                up = MY1 - y
                c = ZONE_RGB[0] if up > MQ_GOOD else ZONE_RGB[1] if up > MQ_FAIR else ZONE_RGB[2]
                if up <= hq:
                    c = GRADE_RGB[sc["grade"]]
            if MX0 - 6 <= x < MX1 + 6 and MY1 - hq - 2 <= y < MY1 - hq + 2:
                c = TEXT
            cell = cells.get((y >> 4, x >> 4))
            if cell and (font.get(ord(cell[0]), [0] * 8)[(y >> 1) & 7] >> ((x >> 1) & 7)) & 1:
                c = cell[1]
            row.append(c)
        img.append(row)
    return img


def frame_hash(img):
    """One number for a picture, as the testbench computes it: h = h * 31 + pixel + 1, in 32 bits."""
    h = 0
    for row in img:
        for c in row:
            h = (h * 31 + c + 1) & 0xFFFFFFFF
    return h


def screen_cases(r, hi):
    """(name, snapshot) for sim/tb_analyzer_screen.sv, `render` and `compare`: moments of the two core runs,
    and three made-up ones: everything at its largest, at its smallest, and nothing measured yet."""
    def made(mode, hold, sc, bars, screen):
        return {"mode": mode, "hold": hold, "sc": dict(zip(SC_FIELDS, sc)), "bars": bars, "screen": screen}
    full = made(SCAN, 0, (1, 0, 255, 0, 0, 99, 999, 99, 0, 0),
                [(100 << 9) | (100 << 2) | (j % 3) for j in range(NB)],
                [(D_TONE << 10) | (((j >> 1) % 3) << 8) | (((j >> 2) & 1) << 7) | (j % 3) if j & 1
                 else (D_NOISE << 10) | (j % 128) for j in range(NB)])
    low = made(ALL, 1, (1, 0, 0, 0, 0, -99, 0, -99, 99, 2),
               [((j % 101) << 9) | (((3 * j) % 101) << 2) | 2 for j in range(NB)],
               [(D_TONE << 10) | (2 << 8) | (120 + j % 8) if j & 1 else (D_NOISE << 10) | (j % 5)
                for j in range(NB)])
    empty = made(SCAN, 0, (0,) * 10, [0] * NB, [0] * NB)
    return [("scan_noise", r[5]), ("scan_echo", r[9]), ("scan_hold", r[16]), ("scan_nomic", r[26]),
            ("scan_clip", r[28]), ("all_echo", r[32]), ("all_hold", r[34]), ("all_nomic", r[36]),
            ("scan_255", dict(r[9], sc=dict(r[9]["sc"], k=255, thd=THD_NONE))), ("scan_no_thd", hi[7]),
            ("all_loop", dict(r[30], loop=1)), ("made_full", full), ("made_low", low),
            ("made_empty", empty)]


def pack_case(r):
    """A screen case as 257 words: {loop, mode, hold, the scalars}, then per bin {bars 16, screen 12}."""
    return [(r.get("loop", 0) << 49) | (r["mode"] << 48) | (r["hold"] << 47) | pack_sc(r["sc"])] + \
           [(r["bars"][j] << 12) | r["screen"][j] for j in range(NB)]


def unpack_case(words):
    h = words[0]
    sc = dict(have=(h >> 46) & 1, quiet=(h >> 45) & 1, k=(h >> 37) & 255, nomic=(h >> 36) & 1, clip=(h >> 35) & 1,
              gain=sign(h >> 27, 8), thd=(h >> 17) & 1023, sinad=sign(h >> 9, 8), flat=(h >> 2) & 127, grade=h & 3)
    return {"loop": (h >> 49) & 1, "mode": (h >> 48) & 1, "hold": (h >> 47) & 1, "sc": sc,
            "bars": [w >> 12 for w in words[1:]],
            "screen": [w & 0xFFF for w in words[1:]]}


def write_screen_cases(cases):
    lines = [f"{len(cases):013X}"]
    for i, (name, r) in enumerate(cases):
        lines.append(f"// case {i}: {name}")
        lines += [f"{w:013X}" for w in [frame_hash(render(r))] + pack_case(r)]
    with open(os.path.join(SIM, "screen_cases.hex"), "w", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


def read_screen_cases():
    """sim/screen_cases.hex (written by `expect`): name -> (number, the frame's hash, snapshot)."""
    out, name, words = {}, None, []
    for line in open(os.path.join(SIM, "screen_cases.hex")).read().split("\n")[1:] + ["// case end: end"]:
        if line.startswith("//"):
            if name:
                out[name] = (len(out), words[0], unpack_case(words[1:]))
            name, words = line.split(":")[1].strip(), []
        elif line.strip():
            words.append(int(line, 16))
    return out


def find_case(which):
    cases = read_screen_cases()
    if which.isdigit():
        which = list(cases)[int(which)]
    if which not in cases:
        raise SystemExit(f"no screen case {which}: one of {', '.join(cases)}")
    return which, cases[which]


def write_png(path, img, scale=1):
    sys.path.insert(0, os.path.join(ROOT, "scripts"))
    import frame_to_png
    pix = [[(((c >> 8) & 15) * 17, ((c >> 4) & 15) * 17, (c & 15) * 17) for c in row] for row in img]
    frame_to_png.write_png(path, len(img[0]), len(img), pix, scale)


def read_ppm(path):
    tok = open(path).read().split()
    if tok[0] != "P3":
        raise ValueError(f"{path}: not a P3 PPM")
    w, h = int(tok[1]), int(tok[2])
    v = list(map(int, tok[4:4 + 3 * w * h]))
    return [[(v[3 * (y * w + x)] << 8) | (v[3 * (y * w + x) + 1] << 4) | v[3 * (y * w + x) + 2] for x in range(w)]
            for y in range(h)]


def compare_case(which, path, diff_png=None):
    """A 640 x 480 picture (the testbench's .ppm) against the model's: the number of pixels that differ."""
    name, (num, _h, r) = find_case(which)
    want, got = render(r), read_ppm(path)
    bad = [(x, y) for y in range(H) for x in range(W) if got[y][x] != want[y][x]]
    print(f"case {num} {name}: {len(bad)} of {W * H} pixels differ" + (f", the first at x {bad[0][0]} y {bad[0][1]}:"
          f" {got[bad[0][1]][bad[0][0]]:03X}, the model {want[bad[0][1]][bad[0][0]]:03X}" if bad else ""))
    if diff_png:
        marks = set(bad)
        write_png(diff_png, [[0xF0F if (x, y) in marks else (want[y][x] >> 1) & 0x777 for x in range(W)]
                             for y in range(H)])
    return 1 if bad else 0


def render_case(which, path):
    name, (num, h, r) = find_case(which)
    img = render(r)
    write_png(path, img)
    print(f"{path}: case {num} {name}, hash {frame_hash(img):08X}" + ("" if frame_hash(img) == h else " (the file's: stale)"))


# ---------------------------------------------------------------- checks against floating point
def snr_db(ref, got):
    import numpy as np
    ref, got = np.asarray(ref), np.asarray(got)
    return 10 * np.log10(np.sum(np.abs(ref) ** 2) / max(np.sum(np.abs(ref - got) ** 2), 1e-30))


def selftest():
    import numpy as np
    for i, (a, b) in enumerate(fft_vectors()):
        for name, x in (("a", a), ("b", b)):
            got = np.array([complex(re, im) for re, im in fft1024(x)]) * N
            print(f"fft vector {i}{name}: SNR {snr_db(np.fft.fft(x), got):5.1f} dB")
    worst = 0
    for p in list(range(1, 5000)) + [int(1.37 ** e) for e in range(30, 80)]:
        worst = max(worst, abs(L(p) - 64 * math.log2(p)))
    print(f"L(p) against 64 log2(p): worst error {worst:.2f} (1 L = 0.047 dB)")
    assert worst < 1.5
    for d in range(-1800, 0):
        assert abs(thd10(d) - 1000 * 2 ** (d / 128)) <= 1.0, d
    for xl in range(-2000, 2000):
        assert abs(db(xl) - xl * 10 * math.log10(2) / 64) <= 0.52
    mt = np.array(multitone(), float)
    spec = np.abs(np.fft.rfft(mt)) / N
    tones = spec[TONES]
    rest = np.delete(spec[:NH], TONES)
    print(f"multitone: crest {np.abs(mt).max() / np.sqrt(np.mean(mt ** 2)):.2f}, peak {int(np.abs(mt).max())},"
          f" tones {20 * np.log10(tones.min() / tones.max()):.2f} dB flat,"
          f" worst other bin {20 * np.log10(rest.max() / tones.max()):.0f} dB")
    for mode, name in ((SCAN, "SCAN"), (ALL, "ALL")):
        an, _ = simulate(mode, 4, k_first=3, k_last=255)
        for r in an.results:
            sc = r["sc"]
            print(f"{name}: k {sc['k']:3d} gain {sc['gain']:+d} dB thd {sc['thd'] / 10:.1f} % sinad {sc['sinad']} dB"
                  f" flat +-{sc['flat']} dB grade {'GFP'[sc['grade']]} shift {r['shs']}/{r['shm']}")
    print("SELFTEST PASS")


def constants():
    for name in ("XMAX", "TW_ONE", "REF", "BAR_K", "DB_K", "GOOD_L", "FAIR_L", "RESP_K", "FLAT_LO", "FLAT_HI",
                 "K_FIRST", "K_LAST", "QUIET_STEPS", "HZ_K", "THD_NONE"):
        print(f"localparam int {name} = {globals()[name]};")


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "selftest"
    if cmd == "make":
        make("--multitone" in argv)
    elif cmd == "selftest":
        selftest()
    elif cmd == "constants":
        constants()
    elif cmd == "expect":
        expect()
    elif cmd == "render":
        render_case(argv[2], argv[3])
    elif cmd == "compare":
        return compare_case(argv[2], argv[3], argv[4] if len(argv) > 4 else None)
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
