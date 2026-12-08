"""Synthesizes the room ambience (original sounds, generated from code; needs numpy + ffmpeg).
Output: assets/audio/ambience/<name>.ogg   (loops are seamless; one-shots are numbered _1, _2...)

    python tools/sfx/make_ambience.py            all sounds
    python tools/sfx/make_ambience.py birds tv   only these (name prefixes)

Loops: room tone, traffic, birds (busy / calm), crickets, clock ticks (small / big), fridge hum,
TV murmur (wordless babble), fireplace crackle, bathroom fan. One-shots: water drips, pipe gurgles.
Noise beds are shaped in the frequency domain over the whole loop, so they repeat without a seam;
events (chirps, ticks, crackles) are mixed in circularly (an event crossing the end wraps to the start).
"""
import math
import os
import shutil
import subprocess
import sys

import numpy as np

SR = 44100
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio", "ambience")
TMP = os.path.join(ROOT, "tools", "sfx", "_wav")
FFMPEG = shutil.which("ffmpeg") or "ffmpeg"


# --- toolkit -------------------------------------------------------------------------------------

def t_axis(sec):
    return np.arange(int(sec * SR)) / SR


def shaped_noise(rng, sec, lo, hi, tilt=0.0):
    """Periodic band-limited noise (FFT shaped): loops seamlessly. tilt < 0 darkens (dB/octave)."""
    n = int(sec * SR)
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1.0 / SR)
    g = np.zeros_like(f)
    band = (f >= lo) & (f <= hi)
    g[band] = 1.0
    # soft band edges (1/3 octave)
    for edge, side in ((lo, -1), (hi, 1)):
        if edge <= 0:
            continue
        with np.errstate(divide="ignore"):
            r = (f / edge) ** side
        soft = (r > 1.0) & (r < 1.26)
        g[soft] = np.maximum(g[soft], 1.0 - (r[soft] - 1.0) / 0.26)
    if tilt:
        with np.errstate(divide="ignore"):
            g *= np.where(f > 0, (np.maximum(f, 1.0) / 1000.0) ** (tilt / 6.02), 0.0)
    out = np.fft.irfft(spec * g, n)
    return out / (np.max(np.abs(out)) + 1e-9)


def slow_lfo(rng, sec, rate, depth):
    """Smooth periodic random modulation 1 +- depth (sum of a few sines with whole cycles per loop)."""
    t = t_axis(sec)
    m = np.zeros_like(t)
    for _ in range(3):
        cyc = max(1, int(round(rate * sec * rng.uniform(0.6, 1.4))))
        m += np.sin(2 * np.pi * cyc / sec * t + rng.uniform(0, 6.28))
    return 1.0 + depth * m / 3.0


def band(x, lo, hi):
    """Periodic (FFT) band-limit of a whole loop: no filter start-up transient at the seam."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    spec[(f < lo) | (f > hi)] = 0.0
    return np.fft.irfft(spec, len(x))


def lowpass(x, cutoff):
    a = 1.0 - math.exp(-2 * math.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += a * (v - acc)
        y[i] = acc
    return y


def resonator(x, freq, q):
    """2-pole band-pass (constant peak gain); freq may be an array (time-varying)."""
    freq = np.broadcast_to(np.asarray(freq, dtype=float), x.shape)
    y = np.zeros_like(x)
    y1 = y2 = 0.0
    for i in range(len(x)):
        w = 2 * math.pi * freq[i] / SR
        r = math.exp(-w / (2 * q))
        a1 = -2 * r * math.cos(w)
        a2 = r * r
        v = (1 - r) * x[i] - a1 * y1 - a2 * y2
        y2, y1 = y1, v
        y[i] = v
    return y


def env_exp(n, attack, decay):
    t = np.arange(n) / SR
    e = np.exp(-t / max(decay, 1e-4))
    a = int(attack * SR)
    if a > 0:
        e[:a] *= np.linspace(0, 1, a)
    return e


def add_circ(dst, ev, pos):
    """Mix an event into a loop at sample pos, wrapping past the end."""
    n = len(dst)
    idx = (np.arange(len(ev)) + pos) % n
    np.add.at(dst, idx, ev)


def add_at(dst, ev, pos):
    end = min(len(dst), pos + len(ev))
    if pos < len(dst):
        dst[pos:end] += ev[:end - pos]


def norm(x, peak):
    return x * (peak / (np.max(np.abs(x)) + 1e-9))


def write(name, x):
    import wave
    os.makedirs(TMP, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    wav = os.path.join(TMP, name + ".wav")
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)
    subprocess.run([FFMPEG, "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "3", os.path.join(OUT, name + ".ogg")], check=True)
    print("ambience", name, "%.1f s" % (len(x) / SR))


# --- recipes -------------------------------------------------------------------------------------

def room_tone(rng, sec=30.0):
    """Quiet room: dark air rumble with a slow breath."""
    x = shaped_noise(rng, sec, 30, 900, tilt=-4.0) * slow_lfo(rng, sec, 0.05, 0.25)
    return norm(x, 0.35)


def bath_fan(rng, sec=20.0):
    """Bathroom extractor fan: hum + whoosh, slightly unsteady."""
    t = t_axis(sec)
    hum = sum(a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) for f, a in ((100, 0.5), (200, 0.25), (300, 0.12), (450, 0.05)))
    air = shaped_noise(rng, sec, 150, 2500, tilt=-3.0)
    x = (hum * 0.5 + air) * slow_lfo(rng, sec, 0.3, 0.08)
    return norm(x, 0.45)


def traffic(rng, sec=40.0):
    """Distant traffic: low rumble with cars swelling past."""
    x = shaped_noise(rng, sec, 40, 600, tilt=-3.0) * 0.35
    n = len(x)
    for _ in range(9):
        dur = rng.uniform(3.0, 7.0)
        m = int(dur * SR)
        car = shaped_noise(rng, dur, rng.uniform(60, 120), rng.uniform(700, 1400), tilt=-2.0)
        tt = np.linspace(-1, 1, m)
        car *= np.exp(-tt * tt * 4.0) * rng.uniform(0.3, 0.7)
        add_circ(x, car, rng.integers(0, n))
    return norm(band(x, 30, 1200), 0.5)


def chirp(rng, f0, f1, dur, harm=0.25):
    t = np.arange(int(dur * SR)) / SR
    f = f0 + (f1 - f0) * (t / dur) ** rng.uniform(0.6, 1.6)
    ph = 2 * np.pi * np.cumsum(f) / SR
    e = np.sin(np.pi * t / dur) ** 1.5
    return (np.sin(ph) + harm * np.sin(2 * ph)) * e


def bird_call(rng):
    kind = rng.integers(0, 4)
    parts = []
    if kind == 0:     # chirp series
        base = rng.uniform(2600, 4200)
        for _ in range(rng.integers(2, 7)):
            parts.append(chirp(rng, base * rng.uniform(0.9, 1.1), base * rng.uniform(1.2, 1.6), rng.uniform(0.04, 0.09)))
            parts.append(np.zeros(int(rng.uniform(0.04, 0.12) * SR)))
    elif kind == 1:   # trill
        dur = rng.uniform(0.35, 0.9)
        t = np.arange(int(dur * SR)) / SR
        f = rng.uniform(3200, 4800) + 300 * np.sin(2 * np.pi * rng.uniform(5, 9) * t)
        am = 0.5 + 0.5 * np.sin(2 * np.pi * rng.uniform(18, 30) * t)
        parts.append(np.sin(2 * np.pi * np.cumsum(f) / SR) * am * np.sin(np.pi * t / dur))
    elif kind == 2:   # two-note whistle "tee-oo"
        a = rng.uniform(2000, 3000)
        parts.append(chirp(rng, a, a * 1.05, rng.uniform(0.18, 0.3), 0.1))
        parts.append(np.zeros(int(0.05 * SR)))
        parts.append(chirp(rng, a * 0.8, a * 0.72, rng.uniform(0.2, 0.35), 0.1))
    else:             # warble
        dur = rng.uniform(0.6, 1.2)
        t = np.arange(int(dur * SR)) / SR
        f = rng.uniform(2400, 3600) * (1 + 0.15 * np.sin(2 * np.pi * rng.uniform(3, 6) * t) + 0.06 * np.sin(2 * np.pi * 13 * t))
        parts.append(np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * t / dur) ** 0.8)
    return np.concatenate(parts)


def birds(rng, sec=30.0, calls=26, near=0.5):
    """Garden birdsong behind glass: calls near and far over a soft breeze."""
    x = shaped_noise(rng, sec, 200, 2500, tilt=-3.0) * 0.05 * slow_lfo(rng, sec, 0.1, 0.5)
    n = len(x)
    for i in range(calls):
        c = bird_call(rng)
        far = rng.random() > near
        g = rng.uniform(0.08, 0.2) if far else rng.uniform(0.3, 0.7)
        if far:
            c = lowpass(c, 2500)
        add_circ(x, c * g, rng.integers(0, n))
    return norm(band(x, 150, 7000), 0.55)


def crickets(rng, sec=20.0):
    """Night garden: a few crickets (pulsed chirps) and a cool breeze."""
    x = shaped_noise(rng, sec, 150, 1800, tilt=-4.0) * 0.06
    n = len(x)
    for _ in range(4):
        f = rng.uniform(3800, 5200)
        g = rng.uniform(0.15, 0.5)
        period = rng.uniform(0.45, 0.9)
        pulses = rng.integers(2, 5)
        pos = rng.uniform(0, period)
        while pos < sec:
            for k in range(pulses):
                d = 0.022
                t = np.arange(int(d * SR)) / SR
                p = np.sin(2 * np.pi * f * t) * np.sin(np.pi * t / d) ** 2
                add_circ(x, p * g * rng.uniform(0.8, 1.0), int((pos + k * 0.034) * SR) % n)
            pos += period * rng.uniform(0.9, 1.1)
    return norm(x, 0.45)


def tick(rng, f0, dur=0.05, body=0.0, decay=0.012):
    m = int(dur * SR)
    click = rng.standard_normal(m) * env_exp(m, 0.0005, 0.002)
    t = np.arange(m) / SR
    ring = (np.sin(2 * np.pi * f0 * t) + 0.5 * np.sin(2 * np.pi * f0 * 1.51 * t)) * env_exp(m, 0.0003, decay)
    thump = np.sin(2 * np.pi * 180 * t) * env_exp(m, 0.0005, 0.01) * body
    return click * 0.6 + ring + thump


def clock_small(rng, sec=2.0):
    x = np.zeros(int(sec * SR))
    add_at(x, tick(rng, 3300), 0)
    add_at(x, tick(rng, 2700) * 0.8, int(1.0 * SR))
    return norm(band(x, 200, 6000), 0.5)


def clock_big(rng, sec=4.0):
    """Grandfather clock: slow wooden tock with a long case resonance."""
    x = np.zeros(int(sec * SR))
    for i, f in enumerate((1400, 1150)):
        ev = tick(rng, f, 0.35, body=0.8, decay=0.06)
        ev += lowpass(rng.standard_normal(len(ev)), 900) * env_exp(len(ev), 0.001, 0.05) * 0.3
        add_at(x, ev, int(i * 2.0 * SR))
    return norm(lowpass(x, 5000), 0.55)


def fridge(rng, sec=12.0):
    """Fridge compressor: mains hum with harmonics, a little rattle, slow beating."""
    t = t_axis(sec)
    x = sum(a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) for f, a in ((50, 0.6), (100, 0.9), (150, 0.35), (200, 0.25), (300, 0.12), (101, 0.4)))
    x = x * slow_lfo(rng, sec, 0.2, 0.08)
    x += shaped_noise(rng, sec, 200, 1500, tilt=-2.0) * 0.18
    return norm(x, 0.5)


def tv_murmur(rng, sec=24.0):
    """A TV in the next room: wordless voices (vowel formants on a pitch contour), muffled."""
    n = int(sec * SR)
    src = np.zeros(n)
    f1 = np.full(n, 500.0)
    f2 = np.full(n, 1500.0)
    vowels = [(730, 1090), (270, 2290), (300, 870), (530, 1840), (640, 1190), (490, 1350), (400, 2000)]
    pos = 0.0
    voice = 0
    while pos < sec - 0.5:
        phrase = rng.uniform(1.2, 3.2)
        base = (115.0 if voice == 0 else 205.0) * rng.uniform(0.92, 1.08)
        syl_t = pos
        while syl_t < min(pos + phrase, sec - 0.2):
            d = rng.uniform(0.09, 0.22)
            i0 = int(syl_t * SR)
            m = int(d * SR)
            t = np.arange(m) / SR
            f0 = base * (1 + 0.12 * math.sin((syl_t - pos) * 2.2)) * (1 + 0.05 * np.sin(2 * np.pi * 5 * t))
            ph = np.cumsum(f0) / SR
            pulse = (2 * (ph % 1.0) - 1.0)
            e = np.sin(np.pi * t / d) ** 0.6
            src[i0:i0 + m] += pulse[: max(0, min(m, n - i0))] * e[: max(0, min(m, n - i0))]
            v = vowels[rng.integers(0, len(vowels))]
            f1[i0:i0 + m] = v[0]
            f2[i0:i0 + m] = v[1]
            syl_t += d + rng.uniform(0.0, 0.05)
        pos += phrase + rng.uniform(0.3, 0.9)
        voice = 1 - voice if rng.random() < 0.6 else voice
    # smooth formant tracks, filter
    k = int(0.02 * SR)
    ker = np.ones(k) / k
    f1 = np.convolve(f1, ker, mode="same")
    f2 = np.convolve(f2, ker, mode="same")
    y = resonator(src, f1, 6.0) + 0.6 * resonator(src, f2, 9.0)
    y += shaped_noise(rng, sec, 300, 3000) * 0.04
    # tinny little speaker behind a wall
    y = lowpass(y, 1800)
    y -= lowpass(y, 250)
    y = np.roll(y, int(0.25 * SR))
    # seam: fade the wrap region
    fade = int(0.4 * SR)
    y[:fade] *= np.linspace(0, 1, fade)
    y[-fade:] *= np.linspace(1, 0, fade)
    return norm(y, 0.5)


def fire(rng, sec=20.0):
    """Fireplace: low roar, steady fizz, crackles and the odd pop."""
    x = shaped_noise(rng, sec, 30, 400, tilt=-3.0) * 0.5 * slow_lfo(rng, sec, 0.4, 0.3)
    x += shaped_noise(rng, sec, 1500, 6000) * 0.02 * slow_lfo(rng, sec, 1.0, 0.5)
    n = len(x)
    for _ in range(int(sec * 9)):
        m = int(rng.uniform(0.001, 0.006) * SR)
        c = rng.standard_normal(m) * env_exp(m, 0.0001, m / SR / 3)
        add_circ(x, c * rng.uniform(0.05, 0.4) ** 1.5 * 0.8, rng.integers(0, n))
    for _ in range(int(sec * 0.6)):
        m = int(0.08 * SR)
        t = np.arange(m) / SR
        pop = (rng.standard_normal(m) * env_exp(m, 0.0001, 0.004) + np.sin(2 * np.pi * 140 * t) * env_exp(m, 0.0005, 0.02))
        add_circ(x, pop * rng.uniform(0.4, 0.9), rng.integers(0, n))
    return norm(band(x, 25, 5000), 0.6)


def drip(rng):
    """Water drop into a basin: a rising 'plink' (bubble resonance) and a tiny splash."""
    m = int(0.25 * SR)
    t = np.arange(m) / SR
    f0 = rng.uniform(900, 1700)
    f = f0 * (1 + 7.0 * np.minimum(t, 0.03))
    plink = np.sin(2 * np.pi * np.cumsum(f) / SR) * env_exp(m, 0.0005, rng.uniform(0.03, 0.06))
    splash = rng.standard_normal(m) * env_exp(m, 0.0002, 0.006) * 0.15
    x = plink + splash
    return norm(x, rng.uniform(0.5, 0.8))


def pipe(rng):
    """Plumbing: a gurgle of bubbles in a pipe, sometimes with a knock."""
    sec = rng.uniform(1.0, 2.2)
    n = int(sec * SR)
    x = shaped_noise(rng, sec, 60, 500, tilt=-3.0) * 0.2
    for _ in range(int(sec * rng.uniform(10, 22))):
        m = int(0.06 * SR)
        t = np.arange(m) / SR
        f = rng.uniform(150, 420) * (1 + 2.0 * t)
        add_at(x, np.sin(2 * np.pi * np.cumsum(f) / SR) * env_exp(m, 0.002, 0.015) * rng.uniform(0.2, 0.6), rng.integers(0, max(1, n - m)))
    if rng.random() < 0.5:
        m = int(0.3 * SR)
        t = np.arange(m) / SR
        knock = np.sin(2 * np.pi * 85 * t) * env_exp(m, 0.001, 0.05) + 0.4 * np.sin(2 * np.pi * rng.uniform(320, 520) * t) * env_exp(m, 0.001, 0.12)
        add_at(x, knock * 0.8, int(rng.uniform(0.1, 0.6) * n))
    e = np.ones(n)
    f = int(0.05 * SR)
    e[:f] = np.linspace(0, 1, f)
    e[-f:] = np.linspace(1, 0, f)
    return norm(lowpass(x * e, 2500), 0.6)


def make_all():
    rng = np.random.default_rng(2026)
    s = {
        "room_tone": room_tone(rng),
        "bath_fan": bath_fan(rng),
        "traffic": traffic(rng),
        "birds_busy": birds(rng, 30.0, 40, 0.55),
        "birds_calm": birds(rng, 30.0, 16, 0.35),
        "crickets": crickets(rng),
        "clock_small": clock_small(rng),
        "clock_big": clock_big(rng),
        "fridge": fridge(rng),
        "tv_murmur": tv_murmur(rng),
        "fire": fire(rng),
    }
    for k in range(1, 5):
        s["drip_%d" % k] = drip(rng)
    for k in range(1, 4):
        s["pipe_%d" % k] = pipe(rng)
    return s


def main():
    only = [a for a in sys.argv[1:] if not a.startswith("-")]
    for name, sig in make_all().items():
        if only and not any(name.startswith(o) for o in only):
            continue
        write(name, sig)


if __name__ == "__main__":
    main()
