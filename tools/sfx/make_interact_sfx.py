"""Synthesizes the original music of the TV channels (tv_ch1..4, seamless loops) and the item pickup
chime. Every other household sound is a real recording now: tools/sfx/build_household.py.
(The old synthesized recipes below are kept for reference; only SOUNDS is built.)
Output: assets/audio/sfx/<name>.ogg (ffmpeg, Vorbis q5). Loops (fridge_hum, tap_run, toaster_tick,
tv_ch1..4) are built periodic so they repeat without a seam.

    python tools/sfx/make_interact_sfx.py            # all
    python tools/sfx/make_interact_sfx.py tv_ch1     # some
"""
import os
import shutil
import subprocess
import sys
import wave

import numpy as np

SR = 44100
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio", "sfx")
TMP = os.path.join(ROOT, "tools", "sfx", "_wav")
FFMPEG = shutil.which("ffmpeg") or "ffmpeg"
rng = np.random.default_rng(20261209)


# --- toolkit --------------------------------------------------------------------------------------

def t_(sec):
    return np.arange(int(sec * SR)) / SR


def silence(sec):
    return np.zeros(int(sec * SR))


def place(dst, src, at):
    i = int(at * SR)
    j = min(len(dst), i + len(src))
    if j > i:
        dst[i:j] += src[: j - i]
    return dst


def place_wrap(dst, src, at):
    """Adds src at `at`, wrapping around the end (seamless loops)."""
    i = int(at * SR) % len(dst)
    for k in range(0, len(src), len(dst)):
        part = src[k:k + len(dst)]
        idx = (np.arange(len(part)) + i) % len(dst)
        np.add.at(dst, idx, part)
    return dst


def env(sec, attack=0.003, decay=6.0):
    t = t_(sec)
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-t * decay)


def noise(sec):
    return rng.uniform(-1, 1, int(sec * SR))


def band(sig, lo, hi, soft=0.25):
    """Zero-phase band-pass by FFT mask (soft shoulders, octave-ish). Periodic in the signal length."""
    n = len(sig)
    f = np.fft.rfftfreq(n, 1 / SR)
    m = np.ones_like(f)
    if lo > 0:
        m *= 1 / (1 + (lo / np.maximum(f, 1)) ** (2 / soft))
    if hi > 0:
        m *= 1 / (1 + (f / hi) ** (2 / soft))
    return np.fft.irfft(np.fft.rfft(sig) * m, n)


def sweep(f0, f1, sec, shape="sine", curve=1.0, vib=0.0, vib_hz=0.0):
    t = t_(sec)
    x = (t / sec) ** curve
    f = f0 + (f1 - f0) * x
    if vib:
        f = f * (1 + vib * np.sin(2 * np.pi * vib_hz * t))
    ph = np.cumsum(f) / SR
    p = ph % 1.0
    if shape == "sine":
        return np.sin(2 * np.pi * p)
    if shape == "square":
        return np.tanh(np.sin(2 * np.pi * p) * 4)
    if shape == "tri":
        return 4 * np.abs(p - 0.5) - 1
    return 2 * p - 1


def tone(freq, sec, shape="sine"):
    return sweep(freq, freq, sec, shape)


def bell(freq, sec, decay=4.0, partials=((1, 1), (2.76, 0.4), (5.4, 0.18), (8.9, 0.08))):
    t = t_(sec)
    s = np.zeros_like(t)
    for k, a in partials:
        s += a * np.sin(2 * np.pi * freq * k * t) * np.exp(-t * decay * (1 + k * 0.35))
    return s * np.clip(t / 0.002, 0, 1)


def thud(f0=90, f1=45, sec=0.18, decay=18.0):
    return sweep(f0, f1, sec, "sine", 0.5) * env(sec, 0.002, decay)


def click(sec=0.012, lo=2000, hi=9000):
    return band(noise(sec + 0.02), lo, hi)[: int(sec * SR)] * env(sec, 0.0003, 300)


def clink(freq):
    return bell(freq, 0.25, 14.0, ((1, 1), (2.3, 0.5), (3.9, 0.25)))


def boing(f0, f1, sec, wob=0.06, wob_hz=18):
    return sweep(f0, f1, sec, "sine", 0.6, wob, wob_hz) * env(sec, 0.002, 5.0)


def norm(sig, peak=0.89):
    m = np.max(np.abs(sig)) + 1e-9
    return sig * (peak / m)


def fade(sig, a=0.004, r=0.02):
    n = len(sig)
    w = np.ones(n)
    na, nr = int(a * SR), int(r * SR)
    if na:
        w[:na] = np.linspace(0, 1, na)
    if nr:
        w[-nr:] = np.linspace(1, 0, nr)
    return sig * w


# --- fridge --------------------------------------------------------------------------------------

def fridge_open():
    s = silence(1.0)
    place(s, thud(110, 55, 0.12, 30) * 0.9, 0.0)                     # seal pops
    hiss = band(noise(0.5), 1500, 7000) * env(0.5, 0.01, 9)
    place(s, hiss * 0.35, 0.01)
    creak = band(sweep(160, 120, 0.45, "saw", 1.0, 0.08, 23), 200, 1800) * env(0.45, 0.05, 3.5)
    place(s, creak * 0.25, 0.08)
    for at, f in ((0.16, 2900), (0.24, 3500), (0.33, 3100)):
        place(s, clink(f * rng.uniform(0.95, 1.05)) * 0.22, at)
    return fade(norm(s, 0.8))


def fridge_close():
    s = silence(0.9)
    place(s, band(noise(0.08), 200, 1500) * env(0.08, 0.005, 25) * 0.4, 0.0)  # air
    place(s, thud(85, 40, 0.25, 14) * 1.0, 0.05)
    place(s, band(noise(0.12), 80, 600) * env(0.12, 0.002, 30) * 0.5, 0.05)
    for at, f in ((0.09, 3300), (0.14, 2700), (0.2, 3800), (0.27, 3000)):
        place(s, clink(f) * 0.2, at)
    return fade(norm(s, 0.85))


def fridge_alarm():
    s = silence(0.9)
    for k in range(3):
        b = tone(2650, 0.13, "square") * 0.5 + tone(2650 * 2, 0.13) * 0.15
        place(s, band(b, 800, 6000) * env(0.13, 0.004, 4) , k * 0.25)
    return fade(norm(s, 0.6))


def fridge_hum():
    sec = 3.0
    t = t_(sec)
    s = 0.5 * np.sin(2 * np.pi * 60 * t) + 0.35 * np.sin(2 * np.pi * 120 * t) + 0.12 * np.sin(2 * np.pi * 180 * t)
    s *= 1 + 0.08 * np.sin(2 * np.pi * (1 / 1.5) * t)
    s += band(noise(sec), 300, 2500) * 0.08
    return norm(s, 0.5)


# --- tap -----------------------------------------------------------------------------------------

def bubble(f, sec=0.06):
    return sweep(f, f * 1.6, sec, "sine", 0.7) * env(sec, 0.002, 40)


def tap_run():
    sec = 3.0
    s = band(noise(sec), 400, 5000) * 0.35 + band(noise(sec), 120, 600) * 0.25
    s *= 1 + 0.25 * band(noise(sec), 2, 12)
    for _ in range(140):
        place_wrap(s, bubble(rng.uniform(500, 1600), rng.uniform(0.03, 0.07)) * rng.uniform(0.08, 0.25), rng.uniform(0, sec))
    return norm(s, 0.55)


def tap_squeak():
    s = silence(0.4)
    place(s, click(0.01, 2500, 9000) * 0.5, 0.0)
    sq = band(sweep(900, 1500, 0.22, "saw", 0.8, 0.03, 31), 600, 4000) * env(0.22, 0.02, 6)
    place(s, sq * 0.45, 0.03)
    return fade(norm(s, 0.7))


def drain_gurgle():
    s = silence(1.8)
    swell = band(noise(1.8), 60, 500) * np.sin(np.pi * t_(1.8) / 1.8) * 0.4
    s += swell
    at = 0.05
    while at < 1.6:
        f = rng.uniform(140, 420)
        place(s, sweep(f, f * 2.2, 0.09, "sine", 0.5) * env(0.09, 0.003, 22) * rng.uniform(0.35, 0.7), at)
        at += rng.uniform(0.05, 0.14)
    return fade(norm(s, 0.75))


# --- toaster -------------------------------------------------------------------------------------

def toaster_lever():
    s = silence(0.6)
    place(s, click(0.012, 3000, 10000) * 0.7, 0.0)
    place(s, boing(520, 480, 0.35, 0.04, 26) * 0.35, 0.0)
    place(s, thud(160, 90, 0.1, 30) * 0.7, 0.12)
    place(s, click(0.01, 1500, 6000) * 0.5, 0.13)
    return fade(norm(s, 0.75))


def toaster_tick():
    sec = 1.0
    s = silence(sec)
    for k in range(6):
        c = click(0.008, 2500, 8000) * 0.6 + tone(3200, 0.008) * env(0.008, 0.0005, 400) * 0.3
        place(s, c * (1.0 if k % 2 == 0 else 0.75), k * sec / 6)
    return norm(s, 0.45)


def toaster_pop():
    s = silence(1.6)
    place(s, click(0.01, 2000, 9000) * 0.8, 0.0)
    place(s, boing(260, 720, 0.4, 0.07, 16) * 0.6, 0.0)
    place(s, bell(1760, 1.4, 2.6) * 0.5, 0.06)
    return fade(norm(s, 0.85))


def toaster_launch():
    s = silence(1.0)
    place(s, boing(140, 620, 0.7, 0.08, 12) * 0.8, 0.0)
    wh = band(noise(0.6), 300, 3000) * np.sin(np.pi * t_(0.6) / 0.6) ** 2
    place(s, wh * 0.45, 0.05)
    return fade(norm(s, 0.85))


# --- drawer --------------------------------------------------------------------------------------

def slide(sec, lo=200, hi=1600):
    s = band(noise(sec), lo, hi)
    s *= 1 + 0.5 * np.sin(2 * np.pi * 28 * t_(sec))
    return s * np.sin(np.pi * np.clip(t_(sec) / sec, 0, 1)) ** 0.6


def jingle(n=5, span=0.12):
    s = silence(span + 0.3)
    for _ in range(n):
        place(s, clink(rng.uniform(3200, 6200)) * rng.uniform(0.3, 0.6), rng.uniform(0, span))
    return s


def drawer_open():
    s = silence(0.8)
    place(s, slide(0.42) * 0.55, 0.0)
    place(s, thud(140, 90, 0.1, 30) * 0.5, 0.4)
    place(s, jingle(6, 0.15) * 0.45, 0.4)
    return fade(norm(s, 0.8))


def drawer_close():
    s = silence(0.7)
    place(s, slide(0.28) * 0.5, 0.0)
    place(s, thud(110, 60, 0.16, 22) * 0.9, 0.28)
    place(s, jingle(4, 0.1) * 0.35, 0.29)
    return fade(norm(s, 0.85))


def drawer_boing():
    s = silence(0.8)
    place(s, boing(180, 520, 0.6, 0.1, 14) * 0.9, 0.0)
    return fade(norm(s, 0.8))


# --- TV and remote -------------------------------------------------------------------------------

def tv_on():
    s = silence(0.7)
    place(s, thud(70, 50, 0.3, 9) * 0.6, 0.0)
    place(s, band(noise(0.2), 1500, 9000) * env(0.2, 0.002, 18) * 0.35, 0.0)
    whine = tone(7800, 0.5) * env(0.5, 0.02, 7) * 0.05
    place(s, whine, 0.02)
    return fade(norm(s, 0.7))


def tv_off():
    s = silence(0.5)
    place(s, sweep(1300, 160, 0.18, "sine", 0.6) * env(0.18, 0.002, 10) * 0.5, 0.0)
    place(s, band(noise(0.12), 1500, 8000) * env(0.12, 0.002, 30) * 0.3, 0.0)
    return fade(norm(s, 0.6))


def tv_static():
    s = band(noise(0.4), 900, 9000) * (0.6 + 0.4 * (rng.uniform(0, 1, int(0.4 * SR)) > 0.5))
    s = band(s, 600, 10000)
    return fade(norm(s, 0.5), 0.005, 0.06)


NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def hz(name):
    """'C5', 'F#4' -> Hz."""
    acc = 1 if "#" in name else (-1 if "b" in name[1:] else 0)
    octave = int(name[-1])
    semis = NOTE[name[0]] + acc + (octave - 4) * 12 - 9
    return 440.0 * 2 ** (semis / 12)


def jingle_loop(bpm, beats, melody, bass, lead="square", bass_shape="tri", drums=True, bells=False):
    """melody / bass: [(note or '-', beats)]. Tails wrap to the start (seamless)."""
    beat = 60.0 / bpm
    sec = beats * beat
    s = silence(sec)
    at = 0.0
    for nm, b in melody:
        d = b * beat
        if nm != "-":
            if bells:
                v = bell(hz(nm), d + 0.6, 3.0) * 0.5
            else:
                # soft lead: the waveform plus a sine an octave up, gentle attack, low-passed
                v = tone(hz(nm), d * 0.95, lead) * 0.7 + tone(hz(nm) * 2.0, d * 0.95) * 0.18
                v = band(v, 0, 3200) * env(d * 0.95, 0.02, 1.6) * 0.3
            place_wrap(s, v, at)
        at += d
    at = 0.0
    for nm, b in bass:
        d = b * beat
        if nm != "-":
            place_wrap(s, tone(hz(nm), d * 0.9, bass_shape) * env(d * 0.9, 0.004, 3.0) * 0.4, at)
        at += d
    if drums:
        for k in range(int(beats)):
            place_wrap(s, thud(110, 55, 0.12, 28) * (0.35 if k % 2 == 0 else 0.0), k * beat)
            place_wrap(s, band(noise(0.04), 5000, 11000) * env(0.04, 0.001, 80) * 0.07, k * beat + beat * 0.5)
    # a small room: three soft echoes, wrapped so the loop stays seamless
    wet = np.zeros_like(s)
    for dl, g in ((0.11, 0.28), (0.23, 0.18), (0.37, 0.1)):
        wet += np.roll(band(s, 200, 3000), int(dl * SR)) * g
    return norm(s + wet, 0.55)


def tv_ch1():  # Sunny Hills: bouncy major (triangle lead, marimba-ish bass)
    mel = [("C5", .5), ("E5", .5), ("G5", .5), ("E5", .5), ("F5", .5), ("A5", .5), ("G5", 1),
           ("E5", .5), ("C5", .5), ("D5", .5), ("E5", .5), ("C5", 1), ("-", 1)]
    bas = [("C3", 1), ("G3", 1), ("F3", 1), ("G3", 1), ("C3", 1), ("G3", 1), ("C3", 1), ("G3", 1)]
    return jingle_loop(120, 8, mel, bas, lead="tri", bass_shape="sine")


def tv_ch2():  # Deep Blue: floaty, triangle lead, no drums
    mel = [("F4", 1), ("A4", 1), ("C5", 1), ("E5", 1), ("D5", 1.5), ("C5", .5), ("A4", 2)]
    bas = [("F2", 2), ("C3", 2), ("D3", 2), ("C3", 2)]
    s = jingle_loop(96, 8, mel, bas, lead="tri", drums=False)
    for _ in range(14):
        place_wrap(s, bubble(rng.uniform(600, 1400), 0.06) * 0.12, rng.uniform(0, len(s) / SR))
    return norm(s, 0.6)


def tv_ch3():  # Star Hop: minor arpeggio with an echo
    seq = ["A4", "C5", "E5", "A5", "G4", "B4", "D5", "G5", "F4", "A4", "C5", "F5", "E4", "G#4", "B4", "E5"]
    mel = [(n_, .5) for n_ in seq]
    bas = [("A2", 2), ("G2", 2), ("F2", 2), ("E2", 2)]
    s = jingle_loop(112, 8, mel, bas, lead="tri", drums=False)
    echo = np.roll(s, int(0.4 * SR)) * 0.3
    return norm(s + echo, 0.55)


def tv_ch4():  # Night Lantern: a music-box lullaby in 3/4
    mel = [("E5", 1), ("G5", 1), ("C6", 1), ("B5", 2), ("G5", 1), ("A5", 1), ("G5", 1), ("E5", 1), ("D5", 3)]
    bas = [("C3", 3), ("G2", 3), ("A2", 3), ("G2", 3)]
    return jingle_loop(84, 12, mel, bas, bells=True, bass_shape="sine", drums=False)


def remote_click():
    s = silence(0.12)
    place(s, click(0.01, 1800, 7000) * 0.8, 0.0)
    place(s, tone(950, 0.03) * env(0.03, 0.001, 120) * 0.4, 0.0)
    place(s, click(0.008, 2500, 8000) * 0.4, 0.05)
    return fade(norm(s, 0.7))


# --- books and items -----------------------------------------------------------------------------

def book_slide():
    s = silence(0.5)
    place(s, slide(0.38, 600, 4000) * 0.6, 0.0)
    return fade(norm(s, 0.6))


def book_thud():
    s = silence(0.4)
    place(s, thud(130, 60, 0.18, 24), 0.0)
    place(s, band(noise(0.1), 300, 3000) * env(0.1, 0.002, 40) * 0.5, 0.0)
    return fade(norm(s, 0.85))


def flutter(sec=0.07):
    return band(noise(sec), 2000, 8000) * env(sec, 0.004, 45)


def book_open():
    s = silence(0.7)
    wh = band(noise(0.3), 400, 3000) * np.sin(np.pi * t_(0.3) / 0.3) * 0.35
    place(s, wh, 0.0)
    place(s, thud(150, 80, 0.12, 30) * 0.6, 0.25)
    place(s, band(noise(0.06), 800, 5000) * env(0.06, 0.002, 50) * 0.5, 0.25)
    return fade(norm(s, 0.7))


def book_close():
    s = silence(0.4)
    place(s, band(noise(0.06), 700, 5000) * env(0.06, 0.001, 60), 0.0)
    place(s, thud(160, 90, 0.1, 30) * 0.6, 0.0)
    return fade(norm(s, 0.8))


def page_flip():
    s = silence(0.7)
    for k in range(4):
        place(s, flutter(0.08) * (0.8 - k * 0.12), k * 0.13)
    return fade(norm(s, 0.55))


def item_collect():
    s = silence(1.0)
    for k, nm in enumerate(["E6", "G6", "C7"]):
        place(s, bell(hz(nm), 0.8, 5.0) * 0.5, k * 0.07)
    return fade(norm(s, 0.7))


SOUNDS = {f.__name__: f for f in [tv_ch1, tv_ch2, tv_ch3, tv_ch4, item_collect]}


def write_wav(path, sig):
    data = (np.clip(sig, -1, 1) * 32767).astype("<i2").tobytes()
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TMP, exist_ok=True)
    names = sys.argv[1:] or list(SOUNDS)
    for name in names:
        sig = SOUNDS[name]()
        wav = os.path.join(TMP, name + ".wav")
        write_wav(wav, sig)
        subprocess.run([FFMPEG, "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "5", os.path.join(OUT, name + ".ogg")], check=True)
        print("synth %-14s %.2fs" % (name, len(sig) / SR))


if __name__ == "__main__":
    main()
