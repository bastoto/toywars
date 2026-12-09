"""Builds the weapon, explosion and bullet-foley sounds from real recordings.

    python -I tools/sfx/build_weapons.py            # download (cached) -> design -> assets/audio/sfx/*.ogg + QA
    python -I tools/sfx/build_weapons.py --qa       # only re-measure the shipped files
    python -I tools/sfx/build_weapons.py --verify   # re-read every Freesound page and check the licence

Sources: CC0 recordings from Freesound (HQ previews, downloaded into tools/sfx/_src/, gitignored) and
Kenney's CC0 "Impact Sounds" pack (assets/third_party, see docs/CREDITS.md). The manifest with URL,
author and licence of every source is written to tools/sfx/sources.json; docs/SFX.md lists the designs.

Every weapon has its own takes. A shot is built like a game sound designer would: a mechanical transient
(action / click / snap), the body of the real shot, a low-end punch, and a short indoor slap + tail.
Each variant uses a different take or layer combination (not just a pitch shift). Output is mono OGG
(3D sounds), loudness-matched per weapon (K-weighted 100 ms loudness) and true-peak limited.
"""
import json
import os
import shutil
import subprocess
import sys
import urllib.request
import site

sys.path.append(site.getusersitepackages())
import numpy as np  # noqa: E402
from scipy import signal  # noqa: E402
from scipy.ndimage import minimum_filter1d  # noqa: E402

SR = 48000
OUT_SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio", "sfx")
SRC = os.path.join(HERE, "_src")
TMP = os.path.join(SRC, "_wav")
FFMPEG = shutil.which("ffmpeg") or "ffmpeg"
UA = {"User-Agent": "Mozilla/5.0 toybox-sfx-builder"}

# Kenney's pack lives in the main checkout (gitignored, re-downloadable from kenney.nl).
KENNEY_DIRS = [os.path.join(ROOT, "assets", "third_party", "kenney_impact-sounds", "Audio"),
               os.path.join(ROOT, "..", "video game", "assets", "third_party", "kenney_impact-sounds", "Audio")]

# --- sources: freesound id -> (author, uploader id, title). All CC0 1.0 (checked with --verify). -----------
FREESOUND = {
    427596: ("michorvath", 3094998, "AR15 rifle shot"),
    432366: ("SuperPhat", 7542558, "Ar15-Real Recording.wav"),
    238916: ("qubodup", 71257, "Rifle Shooting"),
    725402: ("serøutōnin--deprivəd", 7157894, "A rifle being dry fired once"),
    725397: ("serøutōnin--deprivəd", 7157894, "An M16 Rifle being reloaded while empty; full sequence"),
    210102: ("GrayJoy", 3278936, "Brass bullet shell casing drop onto concrete, multiple takes"),
    205126: ("Danwardvs", 3310361, ".30 Shell Bouncing"),
    482122: ("qubodup", 71257, "Clean Machine Gun Burst"),
    482121: ("qubodup", 71257, "Machine Gun Burst"),
    249146: ("klangfabrik", 181941, "50 CAL Machine Gun.wav"),
    702245: ("InMotionAudio", 14083205, "GUNArtl_69thFieldArtilleryGun01_InMotionAudio_FREESampleSunday.wav"),
    175430: ("qubodup", 71257, "Excalibur Howitzer Shot"),
    854478: ("qubodup", 71257, "120mm Mortar Shell Shot 2"),
    189344: ("qubodup", 71257, "Tanks Shooting.flac"),
    264889: ("EpicWizard", 2291325, "SFX Metal Shed Door - Hits, Clangs, Rattle"),
    34708: ("Jon285", 282197, "44_black_powder.wav"),
    656397: ("N3pomuk", 14213356, "old flintlock primer gun clicking.flac"),
    106850: ("Jon285", 282197, "Cannon fire.wav"),
    392624: ("KenRT", 5440319, "Champagne Cork"),
    264779: ("AnthonyChan0", 2886479, "Civilian Stun Gun 1/10s zap"),
    512471: ("michael_grinnell", 7372230, "Electric zap.wav"),
    136542: ("JoelAudio", 1206321, "ELECTRIC_ZAP_001.wav"),
    415962: ("follytowers", 6668765, "high-voltage-discharge-2.wav"),
    456988: ("RegoneFF", 2197714, "Camera with Flash Sound and then Charge (fast)"),
    457294: ("brunoboselli", 300738, "Air (or steam) pressure release"),
    125326: ("adeluc4", 2266204, "camera flash charge.wav"),
    184274: ("qubodup", 71257, "Launching Anti-Tank Missiles.flac"),
    587173: ("derplayer", 13123807, "firework_rocket_ignition.ogg"),
    479924: ("craigsmith", 2524442, "R12-27-Falling Bombs Whistle.wav"),
    876008: ("loganzsound", 16682330, "Grenade with Pin Handling"),
    507466: ("Danjocross", 2977885, "Clean fast Swoosh.aiff"),
    263595: ("PorkMuncher", 4946670, "swoosh.wav"),
    151713: ("bowlingballout", 485650, "PVC Rocket Cannon.wav"),
    593948: ("mincedbeats", 723858, "Cushion Impacts.wav"),
    263536: ("grobbd", 3277215, "firecracker"),
    462363: ("keng-wai-chane-chick-te", 7522579, "EXPLODE_FIRECRACKER.wav"),
    506982: ("SamsterBirdies", 5487341, "Firecracker"),
    550342: ("Nox_Sound", 9250976, "Foley_Stones_Falls_Debris_Stereo_DR05.wav"),
    182429: ("qubodup", 71257, "Explosion"),
    189778: ("qubodup", 71257, "Explosive.flac"),
    741175: ("qubodup", 71257, "Massive Explosion"),
    165808: ("sidohzen", 2872744, "Explosion with debris - authentic. 4kg TNT"),
    560510: ("Nox_Sound", 9250976, "Explosion_Debris_Short_Stereo.wav"),
    516914: ("Kinoton", 2247456, "Explosion, Medium Blast"),
    400643: ("LampEight", 706234, "Wood panel board debris clatter falling constant"),
    156500: ("unfa", 1038806, "Big Far Explosion"),
    855248: ("qubodup", 71257, "Real Bullet Flyby Sound"),
    505238: ("Daleonfire", 150886, "Whizzby"),
    789222: ("modusmogulus", 15956618, "Fly-by whiz SFX (subsonic)"),
}
CC0 = "CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/)"
KENNEY_CREDIT = {"author": "Kenney (kenney.nl)", "title": "Impact Sounds pack", "url": "https://kenney.nl/assets/impact-sounds", "license": CC0}

_used = {}          # output name -> set of source keys (manifest)
_cache = {}


# --- io ------------------------------------------------------------------------------------------------------

def _preview_url(sid):
    _a, uid, _t = FREESOUND[sid]
    return "https://cdn.freesound.org/previews/%d/%d_%d-hq.mp3" % (sid // 1000, sid, uid)


def fetch(sid):
    os.makedirs(SRC, exist_ok=True)
    p = os.path.join(SRC, "%d.mp3" % sid)
    if not os.path.exists(p):
        data = urllib.request.urlopen(urllib.request.Request(_preview_url(sid), headers=UA), timeout=60).read()
        with open(p, "wb") as f:
            f.write(data)
    return p


def decode(path):
    raw = subprocess.run([FFMPEG, "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def load(key):
    """key: freesound id (int) or 'kenney:<file stem>'."""
    if key in _cache:
        return _cache[key]
    if isinstance(key, str) and key.startswith("kenney:"):
        for d in KENNEY_DIRS:
            p = os.path.join(d, key[7:] + ".ogg")
            if os.path.exists(p):
                break
        else:
            raise FileNotFoundError("Kenney impact-sounds pack not found (assets/third_party): " + key)
        x = decode(p)
    else:
        x = decode(fetch(key))
    _cache[key] = x
    return x


# --- dsp -----------------------------------------------------------------------------------------------------

def db(v):
    return 10 ** (v / 20.0)


def to_db(v):
    return 20 * np.log10(max(float(v), 1e-12))


def filt(x, kind, f, order=2):
    sos = signal.butter(order, f, kind, fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def hp(x, f, order=2):
    return filt(x, "highpass", f, order)


def lp(x, f, order=2):
    return filt(x, "lowpass", min(f, SR * 0.45), order)


def bp(x, lo, hi, order=2):
    return filt(x, "bandpass", [lo, min(hi, SR * 0.45)], order)


def _biquad(b, a):
    return np.array([[b[0] / a[0], b[1] / a[0], b[2] / a[0], 1.0, a[1] / a[0], a[2] / a[0]]])


def peak(x, f, g, q=1.0):
    A = 10 ** (g / 40)
    w = 2 * np.pi * f / SR
    al = np.sin(w) / (2 * q)
    return signal.sosfilt(_biquad([1 + al * A, -2 * np.cos(w), 1 - al * A], [1 + al / A, -2 * np.cos(w), 1 - al / A]), x)


def shelf(x, f, g, high=True, s=0.9):
    A = 10 ** (g / 40)
    w = 2 * np.pi * f / SR
    al = np.sin(w) / 2 * np.sqrt((A + 1 / A) * (1 / s - 1) + 2)
    c = np.cos(w)
    k = 1 if high else -1
    b = [A * ((A + 1) + k * (A - 1) * c + 2 * np.sqrt(A) * al), -2 * k * A * ((A - 1) + k * (A + 1) * c),
         A * ((A + 1) + k * (A - 1) * c - 2 * np.sqrt(A) * al)]
    a = [(A + 1) - k * (A - 1) * c + 2 * np.sqrt(A) * al, 2 * k * ((A - 1) - k * (A + 1) * c),
         (A + 1) - k * (A - 1) * c - 2 * np.sqrt(A) * al]
    return signal.sosfilt(_biquad(b, a), x)


def envelope(x, ms=1.0):
    n = max(1, int(SR * ms / 1000))
    return np.sqrt(np.convolve(x * x, np.ones(n) / n, mode="same") + 1e-18)


def normpk(x):
    m = np.abs(x).max()
    return x / m if m > 0 else x


def fade(x, fin=0.0005, fout=0.0):
    x = x.copy()
    a = int(fin * SR)
    if a > 1:
        x[:a] *= np.linspace(0, 1, a)
    b = min(int(fout * SR), len(x))
    if b > 1:
        x[-b:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, b))
    return x


def take(key, t, dur, snap=0.012, fout=None, gain=0.0, name=None, peak_win=0.0):
    """A piece of a source recording starting at its transient near t (seconds), peak-normalised.
    peak_win > 0: start at the rise of the loudest blast within t-5 ms..t+peak_win (skips pre-clicks)."""
    x = load(key)
    i = int(t * SR)
    if peak_win > 0:
        w0 = max(0, i - int(0.005 * SR))
        e = envelope(x[w0:w0 + int((peak_win + 0.005) * SR)], 0.5)
        im = int(np.argmax(e))
        back = e[max(0, im - int(0.015 * SR)):im + 1]
        lo = np.where(back < 0.3 * e[im])[0]
        st = (im - len(back) + 1 + int(lo[-1])) if len(lo) else max(0, im - int(0.002 * SR))
        i = max(0, w0 + st - int(0.001 * SR))
        snap = 0
    if snap > 0:
        w0, w1 = max(0, i - int(snap * SR)), min(len(x), i + int(snap * SR))
        e = envelope(x[w0:w1], 0.5)
        i = w0 + int(np.argmax(e > 0.25 * e.max())) - int(0.001 * SR)
        i = max(i, 0)
    seg = x[i:i + int(dur * SR)]
    if fout is None:
        fout = min(0.35 * dur, 0.12)
    seg = fade(seg, 0.0005, fout)
    if name:
        _used.setdefault(name, set()).add(key)
    return normpk(seg) * db(gain)


def varispeed(x, r0, r1, curve=1.0):
    """Reads x at a rate sliding from r0 to r1 (pitch and speed change, like tape)."""
    n_out = int(len(x) / ((r0 + r1) * 0.5))
    u = np.linspace(0, 1, n_out) ** curve
    rate = r0 + (r1 - r0) * u
    pos = np.cumsum(rate)
    pos = pos[pos < len(x) - 1]
    return np.interp(pos, np.arange(len(x)), x)


def thump(f0, f1, dur, decay, attack=0.0015):
    """Low-end punch: a fast-decaying sine dropping from f0 to f1 (classic kick/boom sweetener)."""
    t = np.arange(int(dur * SR)) / SR
    f = f1 + (f0 - f1) * np.exp(-t / max(decay * 0.6, 1e-3))
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = np.sin(ph) * np.exp(-t / decay) * np.minimum(1.0, t / attack)
    return fade(y, 0, min(0.2 * dur, 0.05))


def shaper(x, boost_db, tau=0.006):
    """Transient emphasis: the first milliseconds (the crack) louder than the body."""
    t = np.arange(len(x)) / SR
    return x * (1.0 + (db(boost_db) - 1.0) * np.exp(-t / tau))


def sat(x, drive_db):
    g = db(drive_db)
    return np.tanh(normpk(x) * g) / np.tanh(g)


_irs = {}


def room_ir(rt60, size=1.0, damp=5200.0, seed=1):
    key = (rt60, size, damp, seed)
    if key in _irs:
        return _irs[key]
    n = int((rt60 * 1.1 + 0.03) * SR)
    t = np.arange(n) / SR
    rng = np.random.RandomState(seed)
    tail = rng.randn(n) * 10 ** (-3 * t / rt60)
    tail = lp(tail, damp)
    tail *= np.minimum(1.0, t / (0.012 * size))          # diffuse tail builds up after the first slaps
    ir = tail * 0.22
    for ms, g in [(4.5, -3), (8.0, -5), (11.5, -6), (16.0, -8), (23.0, -10), (31.0, -13)]:
        k = int(ms * size * SR / 1000)
        if k < n:
            ir[k] += db(g) * (1 if rng.rand() > 0.4 else -1)
    ir[0] = 0.0
    ir /= np.sqrt((ir ** 2).sum())
    _irs[key] = ir
    return ir


def room(x, rt60=0.35, wet_db=-14.0, size=1.0, damp=5200.0, seed=1):
    """Short indoor slap + tail (the game adds its own per-room reverb on top, so keep it short)."""
    ir = room_ir(rt60, size, damp, seed)
    wet = signal.fftconvolve(x, ir)
    out = np.zeros(len(wet))
    out[:len(x)] += x
    pk = np.abs(x).max() + 1e-12
    return out + wet * db(wet_db) * pk / (np.abs(wet).max() + 1e-12)


def mix(layers):
    """layers: [(offset_s, signal), ...] -> summed signal."""
    n = max(int(o * SR) + len(s) for o, s in layers)
    out = np.zeros(n)
    for o, s in layers:
        k = int(o * SR)
        out[k:k + len(s)] += s
    return out


# --- loudness / limiting -------------------------------------------------------------------------------------

def kweight(x):
    x = shelf(x, 1681.0, 4.0, True, 1.0)
    return filt(x, "highpass", 38.0, 2)


def loud_max(x, win=0.1):
    """Max K-weighted loudness over `win` windows (LUFS-like, mono) — the 'punch loudness' of a short sound."""
    y = kweight(x) ** 2
    n = int(win * SR)
    if len(y) < n:
        y = np.pad(y, (0, n - len(y)))
    ms = np.convolve(y, np.ones(n) / n, mode="valid")[::int(0.01 * SR) or 1]
    return -0.691 + 10 * np.log10(ms.max() + 1e-20)


def true_peak(x):
    return np.abs(signal.resample_poly(x, 4, 1)).max()


def limit(x, ceil_db=-1.5, release=0.06):
    c = db(ceil_db)
    up = np.abs(signal.resample_poly(x, 4, 1))
    a = up.reshape(-1, 4).max(axis=1) if len(up) >= 4 * len(x) else np.abs(x)
    a = a[:len(x)]
    need = np.minimum(1.0, c / (a + 1e-12))
    la = int(0.0015 * SR)
    g = minimum_filter1d(need, size=2 * la + 1)
    r = np.exp(-1.0 / (release * SR))
    out = np.empty_like(g)
    cur = 1.0
    for i in range(len(g)):
        v = g[i]
        cur = v if v < cur else v + (cur - v) * r
        out[i] = cur
    return x * out          # (the symmetric min filter already pulls the gain down la samples early)


def finish(x, lufs, ceil=-2.0, tail_floor=-60.0, max_len=None, hp_hz=30.0):
    x = hp(x, hp_hz, 2)
    pk = np.abs(x).max()
    on = int(np.argmax(np.abs(x) > pk * db(-36)))
    x = x[max(0, on - int(0.0008 * SR)):]
    if max_len:
        x = x[:int(max_len * SR)]
    e = envelope(x, 10.0)
    above = np.where(e > e.max() * db(tail_floor))[0]
    end = min(len(x), (above[-1] if len(above) else len(x)) + int(0.01 * SR))
    x = fade(x[:end], 0.0003, min(0.12, end / SR * 0.25))
    for _ in range(5):
        x *= db(lufs - loud_max(x))
        x = limit(x, ceil)
    return x


# --- export / QA ---------------------------------------------------------------------------------------------

def export(name, x):
    os.makedirs(TMP, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    wav = os.path.join(TMP, name + ".wav")
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    import wave
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    dst = os.path.join(OUT, name + ".ogg")
    subprocess.run([FFMPEG, "-y", "-v", "error", "-i", wav, "-ac", "1", "-ar", str(OUT_SR), "-c:a", "libvorbis",
                    "-q:a", "4", dst], check=True)
    return dst


def measure(path):
    x = decode(path)
    pk = np.abs(x).max()
    e = envelope(x, 0.5)
    i_pk = int(np.argmax(e[:int(0.15 * SR)] if len(e) > int(0.15 * SR) else e))
    w0 = max(0, i_pk - int(0.03 * SR))
    below = np.where(e[w0:i_pk + 1] < 0.1 * e[i_pk])[0]
    a0 = w0 + (int(below[-1]) if len(below) else 0)
    a1 = a0 + int(np.argmax(e[a0:i_pk + 1] > 0.9 * e[i_pk]))
    first = int(np.argmax(e > 0.1 * e.max()))
    f, p = signal.welch(x[:int(0.3 * SR)] if len(x) > int(0.3 * SR) else x, SR, nperseg=min(4096, len(x)))
    tot = p.sum() + 1e-20
    band = lambda lo, hi: float(p[(f >= lo) & (f < hi)].sum() / tot)
    tail = x[-int(0.02 * SR):]
    return {
        "dur": round(len(x) / SR, 3),
        "peak_db": round(to_db(pk), 2),
        "tp_db": round(to_db(true_peak(x)), 2),
        "loud": round(loud_max(x), 2),
        "attack_ms": round((a1 - a0) / SR * 1000, 2),
        "lead_ms": round(first / SR * 1000, 2),
        "main_ms": round(i_pk / SR * 1000, 1),
        "tail_db": round(to_db(np.sqrt((tail ** 2).mean())) - to_db(pk), 1),
        "centroid": int((f * p).sum() / tot),
        "sub": round(band(20, 120), 3), "low": round(band(120, 500), 3), "mid": round(band(500, 2000), 3),
        "hi": round(band(2000, 6000), 3), "air": round(band(6000, 24000), 3),
        "kb": round(os.path.getsize(path) / 1024, 1),
    }


# --- designs -------------------------------------------------------------------------------------------------
# Every function returns {output name: signal}. Times are transient positions found with sfx_probe.py --shots.

RIFLE_EQ = lambda x: lp(shelf(peak(hp(x, 70), 260, -2.5, 1.0), 4200, 2.5, True), 16000)


def trooper_rifle():
    """Crisp semi-auto AR-15/M16: bolt clack + real report + 60 Hz punch + bedroom slap; brass on 2 of 5."""
    bodies = [(427596, 0.070, 0.46), (238916, 1.471, 0.21), (238916, 0.000, 0.235), (432366, 0.199, 0.18),
              (238916, 0.548, 0.115)]
    clicks = [(725397, 3.108), (725397, 2.553), (725402, 0.0), (725397, 0.546), (725397, 2.147)]
    out = {}
    for k, (sid, t, d) in enumerate(bodies):
        n = "rifle_trooper_%d" % (k + 1)
        body = sat(shaper(RIFLE_EQ(take(sid, t, d, name=n, peak_win=0.03)), 6.0, 0.005), 2.5)
        click = hp(take(clicks[k][0], clicks[k][1], 0.045, fout=0.02, name=n), 1500)
        layers = [(0.0, body), (0.001, click * db(-15)), (0.0, thump(110 - 6 * k, 55 + 2 * k, 0.16, 0.035) * db(-9))]
        if k in (1, 3):
            cas = hp(take(210102 if k == 1 else 205126, 2.329 if k == 1 else 0.461, 0.22, name=n), 2200)
            layers.append((0.30 + 0.03 * k, cas * db(-26)))
        x = room(mix(layers), 0.32 + 0.02 * k, -15.0, 1.0, 5000, seed=k + 1)
        out[n] = finish(x, -14.0, max_len=0.75)
    return out


def trooper_foley():
    out = {}
    # reload: mag out, mag in, charging handle (M16 sequence condensed to the 1.5 s reload)
    n = "rifle_reload"
    seq = [(0.00, take(725397, 0.406, 0.30, name=n)), (0.48, take(725397, 2.553, 0.34, name=n)),
           (1.02, take(725397, 3.108, 0.32, name=n))]
    out[n] = finish(room(hp(mix(seq), 120), 0.25, -18, 0.8), -20.0, max_len=1.45)
    n = "rifle_dry"
    out[n] = finish(room(hp(take(725402, 0.0, 0.25, name=n), 150), 0.2, -18, 0.8), -22.0)
    # grenade: pin pull + throw whoosh
    pins = [(876008, 1.070), (876008, 3.469), (876008, 6.355)]
    swooshes = [(507466, 0.24, 0.32), (263595, 1.06, 0.36), (263595, 0.53, 0.36)]
    for k in range(3):
        n = "grenade_throw_%d" % (k + 1)
        pin = hp(take(pins[k][0], pins[k][1], 0.14, name=n), 400)
        sw = bp(take(swooshes[k][0], swooshes[k][1], swooshes[k][2], snap=0.0, name=n), 250, 7000)
        out[n] = finish(mix([(0.0, pin), (0.10, fade(sw, 0.04, 0.12) * db(-3))]), -19.0)
    return out


def tank():
    out = {}
    # cannon: firing clank + real heavy gun + 30 Hz sub + bigger slap, breech/shell clank after the boom
    bodies = [(702245, 0.045, 1.6), (175430, 0.0, 0.79), (189344, 0.157, 0.72), (854478, 0.0, 0.80)]
    clanks = [(72.426, 136.791), (57.593, 217.516), (70.177, 268.602), (117.383, 142.038)]
    for k, (sid, t, d) in enumerate(bodies):
        n = "tank_cannon_%d" % (k + 1)
        body = sat(shaper(peak(lp(shelf(hp(take(sid, t, d, name=n), 35), 110, 2.5, False), 11000), 2400, 3.0, 0.8), 4.0, 0.008), 2.0)
        c0 = hp(take(264889, clanks[k][0], 0.12, name=n), 700)
        c1 = hp(take(264889, clanks[k][1], 0.25, name=n), 400)
        layers = [(0.0, body), (0.0, c0 * db(-13)), (0.42 + 0.03 * k, c1 * db(-17)),
                  (0.0, thump(70 - 4 * k, 31, 0.9, 0.2 + 0.02 * k) * db(-8))]
        x = room(mix(layers), 0.6, -12.0, 1.4, 4200, seed=11 + k)
        out[n] = finish(x, -8.5, max_len=2.0)
    # coaxial MG: 7.62 AKM shots from a real burst, tight, chattery, with a little belt/receiver rattle
    shots = [(482122, 0.112), (482122, 0.373), (482122, 0.637), (482121, 0.685), (482121, 0.882)]
    rattles = [7.51, 12.947, 15.281, 28.574, 33.166]
    for k, (sid, t) in enumerate(shots):
        n = "tank_mg_%d" % (k + 1)
        body = sat(peak(shelf(hp(take(sid, t, 0.07, fout=0.022, name=n, peak_win=0.045), 80), 140, 4.0, False), 1100, 2.5, 0.8), 3.5)
        body = shaper(lp(shelf(body, 6500, -3.0, True), 14000), 5.0, 0.004)
        rat = hp(take(264889, rattles[k], 0.08, fout=0.04, name=n), 1800)
        layers = [(0.0, body), (0.004, rat * db(-24)), (0.0, thump(95, 52, 0.12, 0.03) * db(-10))]
        out[n] = finish(room(mix(layers), 0.24, -15.0, 1.0, 4500, seed=21 + k), -12.5, max_len=0.42)
    return out


def plane():
    out = {}
    # wing guns: .50 cal Browning shots, heavier thud than the tank MG, short tail (fires every 0.075 s)
    shots = [(249146, 0.753), (249146, 1.884), (249146, 3.303), (249146, 3.415), (249146, 4.399)]
    for k, (sid, t) in enumerate(shots):
        n = "plane_gun_%d" % (k + 1)
        body = sat(shelf(hp(take(sid, t, 0.075, fout=0.025, name=n, peak_win=0.03), 60), 160, 4.5, False), 4.0)
        body = shaper(peak(body, 1800, 2.0, 1.0), 7.0, 0.004)
        layers = [(0.0, body), (0.0, thump(80, 44, 0.14, 0.045) * db(-7))]
        out[n] = finish(room(mix(layers), 0.28, -15.0, 1.1, 4500, seed=31 + k), -12.0, max_len=0.42)
    # bomb release: latch clunk + falling whistle start
    for k, (clank, wt) in enumerate([(48.318, 0.62), (79.502, 2.50)]):
        n = "bomb_release_%d" % (k + 1)
        cl = hp(take(264889, clank, 0.2, name=n), 250)
        wh = bp(take(479924, wt, 1.3, snap=0.0, fout=0.5, name=n), 300, 6000)
        wh = fade(wh, 0.25, 0.5)
        out[n] = finish(mix([(0.0, cl), (0.05, wh * db(-6))]), -16.0)
    return out


def racer():
    out = {}
    # twin rockets: real AT-missile launch + firework ignition hiss + punch
    launches = [(184274, 0.000, 1.2), (184274, 10.419, 1.2), (184274, 20.011, 1.1), (184274, 9.999, 0.42)]
    for k, (sid, t, d) in enumerate(launches):
        n = "rocket_launch_%d" % (k + 1)
        body = lp(shelf(hp(take(sid, t, d, name=n), 45), 120, 2.5, False), 12000)
        ign = bp(take(587173, 0.2 + 0.25 * k, 0.6, snap=0.0, fout=0.3, name=n), 600, 12000)
        layers = [(0.0, body), (0.02, fade(ign, 0.03, 0.3) * db(-9)), (0.0, thump(90, 48, 0.25, 0.06) * db(-8))]
        out[n] = finish(room(mix(layers), 0.4, -14.0, 1.2, 5000, seed=41 + k), -11.0, max_len=1.3)
    return out


def robot():
    out = {}
    # laser: high-voltage crack + stun-gun/arc zap body + capacitor whine read with a falling pitch + punch
    cracks = [(415962, 2.938), (415962, 7.344), (415962, 9.696), (415962, 10.869), (415962, 2.938)]
    zaps = [(264779, 0.114, 0.14), (512471, 0.001, 0.15), (136542, 0.001, 0.12), (136542, 0.134, 0.12), (136542, 0.263, 0.13)]
    for k in range(5):
        n = "robot_laser_%d" % (k + 1)
        cr = hp(take(cracks[k][0], cracks[k][1] + (0.03 if k == 4 else 0.0), 0.03, fout=0.015, name=n), 1500)
        zp = bp(take(zaps[k][0], zaps[k][1], zaps[k][2], name=n), 280, 9000)
        whine = take(456988, 0.30 + 0.07 * k, 0.24, snap=0.0, fout=0.06, name=n)
        whine = bp(varispeed(whine, 2.1 - 0.12 * k, 0.95, 0.7), 500, 9000)
        whine = fade(whine, 0.002, 0.05)
        layers = [(0.0, cr * db(-3)), (0.002, zp * db(-2)), (0.0, whine * db(-6)), (0.0, thump(150, 68, 0.09, 0.025) * db(-4))]
        x = peak(lp(mix(layers), 9500), 850, 4.0, 0.9)
        out[n] = finish(room(x, 0.2, -18.0, 0.9, 6000, seed=51 + k), -14.0, max_len=0.32)
    # overheat: steam vent + descending charge whine + a metal tick
    for k in range(2):
        n = "robot_overheat_%d" % (k + 1)
        hiss = bp(take(457294, 0.011 + 1.3 * k, 1.0, snap=0.0, fout=0.45, name=n), 900, 14000)
        whine = bp(varispeed(take(125326, 4.9 + 2.6 * k, 0.8, snap=0.0, name=n), 1.0, 0.55), 300, 8000)
        tick = hp(take(264889, 53.188 if k == 0 else 88.219, 0.15, name=n), 1200)
        out[n] = finish(mix([(0.0, tick * db(-6)), (0.02, fade(hiss, 0.03, 0.45)), (0.0, fade(whine, 0.01, 0.2) * db(-10))]), -15.0)
    return out


def pirate():
    """Cork flintlock popgun: flint snap -> pan fizz -> black-powder report + cork pop -> smoke fizz."""
    out = {}
    flints = [4.952, 6.572, 8.495, 12.754]
    reports = [4.126, 8.030, 11.432, 14.745]
    for k in range(4):
        n = "pirate_flintlock_%d" % (k + 1)
        fl = hp(take(656397, flints[k], 0.05, fout=0.02, name=n), 900)
        fz = hp(take(106850, 2.6 + 0.3 * k, 0.07, snap=0.0, fout=0.02, name=n), 2000)
        fz = fz * np.linspace(0.3, 1.0, len(fz))
        rep = shelf(hp(take(34708, reports[k], 0.62, name=n), 55), 150, 3.0, False)
        cork = hp(take(392624, 0.137, 0.09, fout=0.04, name=n), 300)
        smoke = hp(take(106850, 1.2 + 0.35 * k, 0.35, snap=0.0, fout=0.2, name=n), 2500)
        layers = [(0.0, fl * db(-6)), (0.012, fz * db(-12)), (0.042, rep), (0.042, cork * db(-12)),
                  (0.12, fade(smoke, 0.05, 0.2) * db(-26)), (0.042, thump(85, 45, 0.2, 0.06) * db(-8))]
        out[n] = finish(room(mix(layers), 0.42, -12.0, 1.2, 5000, seed=61 + k), -11.5, max_len=0.95)
    return out


def teddy():
    """Pillow bazooka: real PVC air-cannon thoomp + cushion whump (soft, toy)."""
    out = {}
    cush = [0.157, 1.399, 5.941]
    for k in range(3):
        n = "pillow_launch_%d" % (k + 1)
        body = lp(shelf(take(151713, 0.0 + 0.01 * k, 0.7, snap=0.0, name=n), 120, 3.0, False), 9000)
        c = lp(take(593948, cush[k], 0.3, name=n), 3000)
        layers = [(0.0, body), (0.0, c * db(-5)), (0.0, thump(75, 42, 0.2, 0.06) * db(-7))]
        out[n] = finish(room(mix(layers), 0.3, -15.0, 1.0, 4000, seed=71 + k), -13.5, max_len=0.9)
    return out


def explosions():
    """Five blast families, each from its own recordings: grenade (small pop) < rocket < shell < bomb; wreck."""
    out = {}

    def blast(n, body, sub, debris, tail, lufs, max_len, rt, seed):
        body = shelf(peak(shelf(hp(body, 38), 95, -3.0, False), 1600, 3.0, 0.7), 5000, 2.0, True)
        layers = [(0.0, body), (0.0, sub)]
        if debris is not None:
            layers.append(debris)
        if tail is not None:
            layers.append(tail)
        return finish(room(mix(layers), rt, -11.0, 1.6, 3800, seed=seed), lufs, max_len=max_len, tail_floor=-56)

    # grenade: firecracker/M80-class cracks + 55 Hz body + small stones debris
    gren = [(263536, 0.003, 1.0), (506982, 0.051, 1.2), (462363, 0.387, 1.3)]
    for k, (sid, t, d) in enumerate(gren):
        n = "explo_grenade_%d" % (k + 1)
        crack = hp(take(sid, t, d, name=n), 60)
        boom = lp(varispeed(crack, 0.42 + 0.04 * k, 0.42 + 0.04 * k), 1800)        # the same blast, tape-slowed
        body = sat(mix([(0.0, crack), (0.0, normpk(boom) * db(-1))]), 3.0)
        deb = hp(take(550342, [0.160, 0.461, 0.846][k], 0.55, name=n), 900)
        out[n] = blast(n, body, thump(70, 36, 0.8, 0.12) * db(-11), (0.10, deb * db(-17)), None, -10.0, 1.6, 0.75, 81 + k)
    # rocket: military-video explosions, sharper, mid-heavy
    rock = [(182429, 0.001, 1.6), (182429, 0.365, 1.6), (189778, 4.197, 1.6)]
    for k, (sid, t, d) in enumerate(rock):
        n = "explo_rocket_%d" % (k + 1)
        body = sat(lp(shelf(hp(take(sid, t, d, name=n), 35), 150, 3.0, False), 12000), 2.0)
        deb = hp(take(550342, [5.134, 5.988, 6.633][k], 0.5, name=n), 1200)
        body = shaper(peak(body, 2200, 3.0, 0.8), 3.0, 0.01)
        out[n] = blast(n, body, thump(62, 33, 1.2, 0.2) * db(-10), (0.12, deb * db(-16)), None, -9.0, 1.8, 0.85, 91 + k)
    # shell: 4 kg TNT blasts + wooden debris + long medium-distance tail
    shell = [(165808, 2.165, 0.40), (165808, 2.555, 0.42), (165808, 2.967, 1.6)]
    for k, (sid, t, d) in enumerate(shell):
        n = "explo_shell_%d" % (k + 1)
        body = sat(lp(shelf(hp(take(sid, t, d, fout=0.15 if d < 1 else None, name=n), 30), 120, 3.5, False), 11000), 2.0)
        deb = hp(take(400643, [0.268, 1.477, 2.537][k], 0.8, name=n), 600)
        tail = lp(take(516914, 1.023, 1.6, snap=0.0, fout=0.8, name=n), 2500)
        body = peak(body, 2000, 2.5, 0.8)
        out[n] = blast(n, body, thump(55, 30, 1.5, 0.28) * db(-9), (0.14, deb * db(-14)), (0.18, fade(tail, 0.15, 0.8) * db(-9)),
                       -8.0, 2.3, 1.0, 101 + k)
    # bomb: three big blasts with debris + a far rolling tail + deep sub
    bomb = [(560510, 0.003), (560510, 3.003), (560510, 8.003)]
    for k, (sid, t) in enumerate(bomb):
        n = "explo_bomb_%d" % (k + 1)
        body = sat(lp(shelf(hp(take(sid, t, 2.6, fout=0.9, name=n), 55, 3), 130, -4.0, False), 12000), 3.0)
        tail = lp(take(156500, 0.3 + 0.6 * k, 2.6, snap=0.0, fout=1.2, name=n), 1800)
        body = peak(body, 1800, 3.0, 0.8)
        out[n] = blast(n, body, thump(48, 26, 2.0, 0.45) * db(-8), None, (0.12, fade(tail, 0.2, 1.2) * db(-7)), -7.0, 3.0, 1.2, 111 + k)
    # toy wreck: IED/demolition blasts + wood/plastic debris clatter
    wreck = [(189778, 0.062, 1.8), (189778, 2.017, 1.8), (741175, 0.031, 1.8)]
    for k, (sid, t, d) in enumerate(wreck):
        n = "explo_wreck_%d" % (k + 1)
        body = sat(lp(shelf(hp(take(sid, t, d, name=n), 30), 120, 3.5, False), 12000), 2.0)
        deb = hp(take(400643, [3.565, 4.8, 6.2][k], 1.0, snap=0.0, fout=0.5, name=n), 500)
        st = hp(take(550342, [7.124, 7.454, 6.953][k], 0.6, name=n), 800)
        body = peak(body, 2000, 2.5, 0.8)
        out[n] = blast(n, body, thump(52, 28, 1.6, 0.32) * db(-9), (0.2, mix([(0, deb), (0.15, st * db(-4))]) * db(-12)),
                       None, -7.5, 2.4, 1.0, 121 + k)
    return out


def bullet_foley():
    """Near-miss whizz/cracks and surface impacts (wood, plastic toy, fabric, ceramic tile, metal)."""
    out = {}
    whizz = [(855248, 0.0, 0.08), (505238, 0.48, 0.6), (789222, 0.06, 0.45)]
    for k, (sid, t, d) in enumerate(whizz):
        n = "bullet_whizz_%d" % (k + 1)
        x = hp(take(sid, t, d, snap=0.0 if k else 0.005, fout=min(0.2, d * 0.4), name=n), 500)
        out[n] = finish(x, -17.0)
    snaps = [4.403, 11.706, 15.022]      # the ball hitting the wooden target holder (Jon285)
    mats = {"wood": "impactWood_light", "plastic": "impactGeneric_light", "fabric": "impactSoft_heavy",
            "tile": "impactGlass_light", "metal": "impactMetal_light"}
    levels = {"wood": -17.0, "plastic": -18.0, "fabric": -21.0, "tile": -17.0, "metal": -17.5}
    for mat, stem in mats.items():
        for k in range(3):
            n = "imp_%s_%d" % (mat, k + 1)
            key = "kenney:%s_%03d" % (stem, k + 1)
            base = load(key)
            _used.setdefault(n, set()).add(key)
            base = normpk(base)
            layers = [(0.0, base)]
            if mat == "wood":
                layers.append((0.0, hp(take(34708, snaps[k], 0.06, fout=0.03, name=n), 900) * db(-3)))
            elif mat == "tile":
                layers.append((0.0, normpk(load("kenney:impactMining_%03d" % (k + 1))) * db(-9)))
                _used[n].add("kenney:impactMining_%03d" % (k + 1))
            elif mat == "fabric":
                layers[0] = (0.0, hp(base, 220, 4))
                puff = bp(np.random.RandomState(300 + k).randn(int(0.06 * SR)), 300, 2600)
                layers.append((0.0, fade(normpk(puff) * np.exp(-np.arange(len(puff)) / (0.015 * SR)), 0.001, 0.02)))
            elif mat in ("metal", "plastic"):
                tick = hp(np.random.RandomState(200 + k).randn(int(0.004 * SR)), 3000)
                layers.append((0.0, fade(normpk(tick), 0.0002, 0.003) * db(-8)))
            out[n] = finish(mix(layers), levels[mat], max_len=0.6)
    return out


DESIGNS = [trooper_rifle, trooper_foley, tank, plane, racer, robot, pirate, teddy, explosions, bullet_foley]

# Existing sounds measured for the loudness hierarchy (not rebuilt here).
REFERENCE = ["step_1", "hit_1", "punch_1", "cymbal_1", "sword_hit_1", "dino_roar"]


def manifest():
    files = {}
    for name, keys in sorted(_used.items()):
        files[name] = sorted(str(k) for k in keys)
    srcs = {}
    for sid, (author, uid, title) in FREESOUND.items():
        srcs[str(sid)] = {"author": author, "title": title, "url": "https://freesound.org/people/%s/sounds/%d/" % (author, sid),
                          "preview": _preview_url(sid), "license": CC0}
    srcs["kenney"] = KENNEY_CREDIT
    out = {"note": "Sources of the weapon sounds built by tools/sfx/build_weapons.py (file -> source keys).",
           "sources": srcs, "files": files}
    p = os.path.join(HERE, "sources.json")
    if os.path.exists(p):  # keep the household section (tools/sfx/build_household.py)
        old = json.load(open(p, encoding="utf-8"))
        if "household" in old:
            out["household"] = old["household"]
    with open(p, "w", encoding="utf-8") as f:
        json.dump(out, f, indent=1, ensure_ascii=False)


def qa(names):
    rows = {}
    for n in names:
        p = os.path.join(OUT, n + ".ogg")
        if os.path.exists(p):
            rows[n] = measure(p)
    with open(os.path.join(HERE, "qa_weapons.json"), "w") as f:
        json.dump(rows, f, indent=1)
    print("%-20s %5s %6s %6s %6s %6s %6s %6s %6s %5s  %4s %4s %4s %4s %4s %5s" % (
        "file", "dur", "peak", "tp", "loud", "att", "lead", "main", "tail", "cent", "sub", "low", "mid", "hi", "air", "kB"))
    for n, r in rows.items():
        print("%-20s %5.2f %6.1f %6.1f %6.1f %6.1f %6.1f %6.1f %6.0f %5d  %.2f %.2f %.2f %.2f %.2f %5.1f" % (
            n, r["dur"], r["peak_db"], r["tp_db"], r["loud"], r["attack_ms"], r["lead_ms"], r["main_ms"], r["tail_db"], r["centroid"],
            r["sub"], r["low"], r["mid"], r["hi"], r["air"], r["kb"]))
    return rows


def verify():
    import re
    for sid, (author, _uid, _t) in FREESOUND.items():
        url = "https://freesound.org/people/%s/sounds/%d/" % (urllib.request.quote(author), sid)
        h = urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=30).read().decode("utf-8", "replace")
        lic = re.findall(r'href="(https?://creativecommons.org/[^"]+)"', h)
        print(sid, author, lic[0] if lic else "??")


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    if "--verify" in sys.argv:
        verify()
        return
    names = []
    if "--qa" not in sys.argv:
        for d in DESIGNS:
            for name, x in d().items():
                export(name, x)
                names.append(name)
                print("built", name)
        manifest()
    else:
        names = sorted(os.path.splitext(f)[0] for f in os.listdir(OUT) if f.endswith(".ogg"))
    qa(names + REFERENCE)


if __name__ == "__main__":
    main()
