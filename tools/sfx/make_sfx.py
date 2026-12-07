"""Synthesizes the game's toy-like sound effects (pure Python, no dependencies) and copies the
CC0 Kenney sounds we use. Output: assets/audio/sfx/<name>[_n].ogg  (converted with ffmpeg).

    python tools/sfx/make_sfx.py
Every sound is generated from code, so it can be tweaked and regenerated at any time.
"""
import math
import os
import random
import shutil
import struct
import subprocess
import wave

SR = 44100
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio", "sfx")
TMP = os.path.join(ROOT, "tools", "sfx", "_wav")
KENNEY = os.path.join(ROOT, "assets", "third_party")
FFMPEG = shutil.which("ffmpeg") or "ffmpeg"


# --- tiny DSP toolkit ------------------------------------------------------------------

def n(sec):
    return int(sec * SR)


def env_ad(i, total, attack=0.005, curve=3.0):
    t = i / SR
    a = n(attack)
    if i < a:
        return i / max(a, 1)
    x = (i - a) / max(total - a, 1)
    return max(0.0, (1.0 - x)) ** curve


def lowpass(sig, cutoff):
    rc = 1.0 / (2 * math.pi * cutoff)
    dt = 1.0 / SR
    alpha = dt / (rc + dt)
    out, y = [], 0.0
    for s in sig:
        y += alpha * (s - y)
        out.append(y)
    return out


def highpass(sig, cutoff):
    rc = 1.0 / (2 * math.pi * cutoff)
    dt = 1.0 / SR
    alpha = rc / (rc + dt)
    out, y, prev = [], 0.0, 0.0
    for s in sig:
        y = alpha * (y + s - prev)
        prev = s
        out.append(y)
    return out


def sweep_osc(f0, f1, sec, shape="sine", curve=1.0):
    total = n(sec)
    out, ph = [], 0.0
    for i in range(total):
        x = (i / total) ** curve
        f = f0 + (f1 - f0) * x
        ph += f / SR
        p = ph % 1.0
        if shape == "sine":
            v = math.sin(2 * math.pi * p)
        elif shape == "square":
            v = 1.0 if p < 0.5 else -1.0
        elif shape == "saw":
            v = 2.0 * p - 1.0
        else:  # triangle
            v = 4.0 * abs(p - 0.5) - 1.0
        out.append(v)
    return out


def noise(sec, rng):
    return [rng.uniform(-1, 1) for _ in range(n(sec))]


def mix(*sigs):
    length = max(len(s) for s in sigs)
    out = [0.0] * length
    for s in sigs:
        for i, v in enumerate(s):
            out[i] += v
    return out


def gain(sig, g):
    return [v * g for v in sig]


def apply_env(sig, attack=0.003, curve=3.0):
    t = len(sig)
    return [v * env_ad(i, t, attack, curve) for i, v in enumerate(sig)]


def pad(sig, sec):
    return sig + [0.0] * n(sec)


def normalize(sig, peak=0.89):
    m = max(1e-9, max(abs(v) for v in sig))
    return [v * peak / m for v in sig]


def soft_clip(sig, drive=1.5):
    return [math.tanh(v * drive) / math.tanh(drive) for v in sig]


def write_wav(path, sig):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, v)) * 32767)) for v in sig))


# --- sound recipes -------------------------------------------------------------------------

def pew(rng, f0=1400, f1=260, sec=0.13):
    tone = sweep_osc(f0 * rng.uniform(0.92, 1.08), f1, sec, "square", 0.6)
    click = apply_env(noise(0.02, rng), 0.0005, 2.0)
    s = mix(gain(apply_env(lowpass(tone, 4500), 0.001, 2.2), 0.6), gain(highpass(click, 1500), 0.7))
    return normalize(pad(s, 0.03), 0.8)


def rattle(rng, pitch=1.0, sec=0.07):
    body = lowpass(noise(sec, rng), 3000 * pitch)
    tone = sweep_osc(700 * pitch, 180 * pitch, sec, "square", 0.5)
    return normalize(apply_env(mix(gain(body, 0.8), gain(tone, 0.35)), 0.0005, 2.5), 0.75)


def boom(rng, sec=0.9, low=55, cut=900, crackle=True):
    body = lowpass(noise(sec, rng), cut)
    body = lowpass(body, cut * 0.8)
    thump = sweep_osc(low * 2.2, low * 0.6, sec * 0.5, "sine", 0.5)
    s = mix(gain(apply_env(body, 0.002, 2.0), 1.0), gain(apply_env(thump, 0.001, 2.5), 1.1))
    if crackle:
        cr = [0.0] * len(s)
        for _ in range(40):
            p = rng.randrange(n(0.05), max(n(0.06), len(s) - n(0.05)))
            amp = rng.uniform(0.2, 0.6) * (1 - p / len(s))
            for k in range(n(0.004)):
                if p + k < len(cr):
                    cr[p + k] += amp * rng.uniform(-1, 1)
        s = mix(s, highpass(cr, 2000))
    return normalize(soft_clip(s, 2.0), 0.95)


def whoosh(rng, sec=0.35, f0=400, f1=2400):
    base = noise(sec, rng)
    out, y1, y2 = [], 0.0, 0.0
    total = len(base)
    for i, v in enumerate(base):
        x = i / total
        f = f0 + (f1 - f0) * math.sin(math.pi * x)
        a = 1 - math.exp(-2 * math.pi * f / SR)
        y1 += a * (v - y1)
        y2 += a * (y1 - y2)
        out.append((y1 - y2) * math.sin(math.pi * x))
    return normalize(out, 0.7)


def laser(rng):
    s = sweep_osc(1800 * rng.uniform(0.95, 1.05), 500, 0.11, "saw", 0.4)
    vib = [v * (0.7 + 0.3 * math.sin(i / SR * 2 * math.pi * 60)) for i, v in enumerate(s)]
    return normalize(apply_env(lowpass(vib, 6000), 0.001, 1.8), 0.6)


def chime(freqs, step=0.045, ring=0.35, shape="sine"):
    total = n(step * len(freqs) + ring)
    out = [0.0] * total
    for k, f in enumerate(freqs):
        start = n(step * k)
        for i in range(n(ring)):
            t = i / SR
            v = (math.sin(2 * math.pi * f * t) + 0.35 * math.sin(2 * math.pi * f * 2.01 * t) + 0.15 * math.sin(2 * math.pi * f * 3.98 * t))
            out[start + i] += v * math.exp(-t * 9.0)
    return normalize(out, 0.7)


def boing(f0, f1, sec=0.45, wobble=14):
    total = n(sec)
    out, ph = [], 0.0
    for i in range(total):
        x = i / total
        f = (f0 + (f1 - f0) * x) * (1 + 0.12 * math.sin(2 * math.pi * wobble * i / SR) * (1 - x))
        ph += f / SR
        out.append(math.sin(2 * math.pi * ph) * (1 - x) ** 1.5)
    return normalize(out, 0.7)


def engine_loop(base_hz, sec, kind, rng):
    # integer number of base cycles so the loop is seamless
    cycles = max(1, round(base_hz * sec))
    total = int(round(cycles / base_hz * SR))
    out = []
    for i in range(total):
        t = i / SR
        ph = base_hz * t
        if kind == "prop":
            v = (2 * (ph % 1) - 1) * 0.5 + math.sin(2 * math.pi * ph * 2) * 0.3
            v *= 0.65 + 0.35 * (1 if (ph * 0.5) % 1 < 0.5 else -1) * 0.5
        elif kind == "rc":
            v = (2 * (ph % 1) - 1) * 0.6 + math.sin(2 * math.pi * ph * 3) * 0.25 + math.sin(2 * math.pi * ph * 0.5) * 0.15
        else:  # tank rumble
            v = math.sin(2 * math.pi * ph) * 0.6 + (2 * ((ph * 2) % 1) - 1) * 0.25
        out.append(v)
    if kind == "tank":
        # periodic noise texture (repeats with the loop)
        nz = lowpass([rng.uniform(-1, 1) for _ in range(total)], 400)
        out = [a + b * 0.8 for a, b in zip(out, nz)]
    out = lowpass(out, 3500 if kind != "tank" else 900)
    return normalize(out, 0.6)


def hiss(rng, sec=0.6):
    return normalize(apply_env(highpass(noise(sec, rng), 3000), 0.01, 1.5), 0.5)


def make_all():
    rng = random.Random(7)
    s = {}
    for k in range(1, 4):
        s[f"rifle_{k}"] = pew(rng)
        s[f"mg_{k}"] = rattle(rng, 0.8)
        s[f"plane_gun_{k}"] = rattle(rng, 1.3, 0.06)
        s[f"laser_{k}"] = laser(rng)
    s["cannon"] = boom(rng, 0.8, 45, 700, False)
    for k in range(1, 4):
        s[f"explosion_{k}"] = boom(rng, 1.2, 50, 1100, True)
    s["rocket"] = mix(whoosh(rng, 0.5, 600, 3000), gain(pew(rng, 900, 300, 0.2), 0.4))
    s["sparkle"] = chime([1568, 2093, 2637], 0.03, 0.25)
    s["possess"] = mix(boing(220, 880, 0.5, 6), gain(chime([1047, 1319, 1568, 2093], 0.06, 0.4), 0.8))
    s["eject"] = boing(700, 180, 0.4, 18)
    s["hop"] = boing(260, 620, 0.3, 22)
    s["throw"] = whoosh(rng, 0.18, 800, 2600)
    s["whoosh"] = whoosh(rng, 0.35, 300, 2000)
    s["bomb_drop"] = apply_env(sweep_osc(1500, 600, 0.9, "sine", 1.0), 0.02, 0.6)
    s["slam"] = boom(rng, 0.7, 40, 500, False)
    s["overheat"] = mix(hiss(rng), gain(sweep_osc(880, 880, 0.15, "square"), 0.25))
    s["engine_prop"] = engine_loop(55.0, 1.0, "prop", rng)
    s["engine_rc"] = engine_loop(110.0, 1.0, "rc", rng)
    s["engine_tank"] = engine_loop(36.0, 1.0, "tank", rng)
    s["ui_move"] = chime([1760], 0.0, 0.08)
    s["respawn"] = chime([523, 659, 784, 1047], 0.05, 0.3)
    s["break_paper"] = normalize(apply_env(highpass(noise(0.35, rng), 2500), 0.002, 1.6), 0.6)
    s["break_rubber"] = normalize(mix(apply_env(highpass(noise(0.08, rng), 800), 0.0005, 3.0), gain(boing(500, 90, 0.25, 30), 0.4)), 0.9)
    flap = [v * (0.55 + 0.45 * math.sin(2 * math.pi * 11 * i / SR)) for i, v in enumerate(lowpass(noise(0.8, rng), 900))]
    s["chute_open"] = normalize(mix(apply_env(flap, 0.05, 1.2), gain(boom(rng, 0.4, 70, 300, False), 0.6)), 0.8)
    return s


# Kenney CC0 sounds: our name -> (pack, file stem, variants)
KENNEY_MAP = {
    "hit": ("kenney_impact-sounds", "impactPlate_light", 5),
    "punch": ("kenney_impact-sounds", "impactPunch_heavy", 5),
    "kick": ("kenney_impact-sounds", "impactPunch_medium", 5),
    "swing": ("kenney_impact-sounds", "impactSoft_medium", 3),
    "ram": ("kenney_impact-sounds", "impactPlate_heavy", 5),
    "crash": ("kenney_impact-sounds", "impactMetal_heavy", 5),
    "toy_wreck": ("kenney_impact-sounds", "impactTin_medium", 5),
    "trooper_down": ("kenney_impact-sounds", "impactPlank_medium", 3),
    "break_wood": ("kenney_impact-sounds", "impactWood_heavy", 5),
    "break_plastic": ("kenney_impact-sounds", "impactPlate_medium", 3),
    "break_wood_hollow": ("kenney_impact-sounds", "impactWood_medium", 3),
    "step": ("kenney_impact-sounds", "footstep_wood", 5),
    "flag_take": ("kenney_interface-sounds", "confirmation", 1),
    "flag_capture": ("kenney_interface-sounds", "bong", 1),
    "flag_return": ("kenney_interface-sounds", "pluck", 1),
    "flag_drop": ("kenney_interface-sounds", "drop", 1),
    "ui_select": ("kenney_interface-sounds", "select", 1),
    "ui_back": ("kenney_interface-sounds", "back", 1),
    "vo_fight": ("kenney_voiceover-pack-fighter", "fight", 0),
    "vo_winner": ("kenney_voiceover-pack-fighter", "winner", 0),
    "vo_you_win": ("kenney_voiceover-pack-fighter", "you_win", 0),
    "vo_you_lose": ("kenney_voiceover-pack-fighter", "you_lose", 0),
    "vo_tie": ("kenney_voiceover-pack-fighter", "it's_a_tie", 0),
    "vo_ready": ("kenney_voiceover-pack-fighter", "prepare_yourself", 0),
}


def to_ogg(src, dst):
    subprocess.run([FFMPEG, "-y", "-loglevel", "error", "-i", src, "-c:a", "libvorbis", "-q:a", "5", dst], check=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TMP, exist_ok=True)
    for name, sig in make_all().items():
        wav = os.path.join(TMP, name + ".wav")
        write_wav(wav, sig)
        to_ogg(wav, os.path.join(OUT, name + ".ogg"))
        print("synth", name)
    for name, (pack, stem, count) in KENNEY_MAP.items():
        folder = os.path.join(KENNEY, pack, "Audio")
        if count == 0:
            src = os.path.join(folder, stem + ".ogg")
            if os.path.exists(src):
                shutil.copy(src, os.path.join(OUT, name + ".ogg"))
            continue
        found = sorted(f for f in os.listdir(folder) if f.startswith(stem + "_") and f.endswith(".ogg"))
        for k, fname in enumerate(found[:count]):
            src = os.path.join(folder, fname)
            dst = os.path.join(OUT, f"{name}_{k + 1}.ogg" if count > 1 else f"{name}.ogg")
            shutil.copy(src, dst)
        print("kenney", name)


if __name__ == "__main__":
    main()
