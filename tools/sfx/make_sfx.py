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
    # Guns, explosions, rockets, bombs, laser and overheat are NOT synthesized any more: they are built
    # from real CC0 recordings by tools/sfx/build_weapons.py (rifle_trooper_*, tank_*, plane_gun_*,
    # explo_*, robot_laser_*...). Never add those names back here, this script would overwrite them.
    for k in range(1, 4):
        # (the rng draws the removed gun sounds used are kept so the remaining synths stay identical)
        pew(rng), rattle(rng, 0.8), rattle(rng, 1.3, 0.06), laser(rng)
    boom(rng, 0.8, 45, 700, False)
    for k in range(1, 4):
        boom(rng, 1.2, 50, 1100, True)
    whoosh(rng, 0.5, 600, 3000), pew(rng, 900, 300, 0.2)
    s["sparkle"] = chime([1568, 2093, 2637], 0.03, 0.25)
    s["possess"] = mix(boing(220, 880, 0.5, 6), gain(chime([1047, 1319, 1568, 2093], 0.06, 0.4), 0.8))
    s["eject"] = boing(700, 180, 0.4, 18)
    s["hop"] = boing(260, 620, 0.3, 22)   # no longer played (user: annoying synth boing); jumps use "jump", key pops "key_pop"
    s["throw"] = whoosh(rng, 0.18, 800, 2600)
    s["whoosh"] = whoosh(rng, 0.35, 300, 2000)
    s["slam"] = boom(rng, 0.7, 40, 500, False)
    hiss(rng)  # (was "overheat", now real steam: build_weapons.py)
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



# --- fighter toys (knight, dino, cymbal monkey, ninja, pirate) ------------------------------

def metal_ring(freqs, sec, decays, amps=None, rng=None):
    """Sum of (inharmonic) partials, each with its own exponential decay: bells, blades, cymbals."""
    total = n(sec)
    out = [0.0] * total
    amps = amps or [1.0] * len(freqs)
    for f, d, a in zip(freqs, decays, amps):
        ph = rng.uniform(0, 1) if rng else 0.0
        w = 2 * math.pi * f / SR
        for i in range(total):
            out[i] += a * math.sin(w * i + ph * 6.283) * math.exp(-i / SR * d)
    return out


def bandnoise(rng, sec, lo, hi):
    return highpass(lowpass(noise(sec, rng), hi), lo)


def sword_swing(rng):
    w = whoosh(rng, 0.26, 900, 4200)
    shimmer = gain(apply_env(metal_ring([3200 * rng.uniform(0.95, 1.05), 4700], 0.26, [14, 18], [0.5, 0.3], rng), 0.06, 1.2), 0.25)
    return normalize(mix(w, shimmer), 0.75)


def sword_hit(rng):
    f0 = rng.uniform(820, 980)
    ring = metal_ring([f0, f0 * 2.76, f0 * 5.4, f0 * 8.9], 0.55, [7, 10, 16, 24], [1.0, 0.6, 0.35, 0.2], rng)
    thud = apply_env(lowpass(noise(0.08, rng), 900), 0.001, 2.5)
    click = apply_env(highpass(noise(0.015, rng), 3000), 0.0005, 2.0)
    return normalize(soft_clip(mix(gain(ring, 0.6), gain(thud, 0.9), gain(click, 0.6)), 1.4), 0.9)


def shield_block(rng):
    f0 = rng.uniform(300, 360)
    ring = metal_ring([f0, f0 * 2.3, f0 * 3.9, f0 * 6.1], 0.45, [9, 13, 18, 26], [1.0, 0.55, 0.35, 0.2], rng)
    thud = apply_env(lowpass(noise(0.1, rng), 600), 0.001, 2.2)
    return normalize(soft_clip(mix(gain(ring, 0.7), gain(thud, 1.0)), 1.6), 0.9)


def armor_step(rng):
    thud = apply_env(lowpass(noise(0.07, rng), 500), 0.001, 2.5)
    f0 = rng.uniform(1500, 2100)
    jingle = metal_ring([f0, f0 * 1.47, f0 * 2.31], 0.16, [30, 36, 45], [0.6, 0.4, 0.3], rng)
    return normalize(mix(gain(thud, 1.0), gain(jingle, 0.45)), 0.7)


def chomp(rng):
    s = [0.0] * n(0.3)
    for t0, g in [(0.0, 0.8), (0.055, 1.0)]:
        c = apply_env(bandnoise(rng, 0.03, 900, 5000), 0.0005, 2.2)
        for i, v in enumerate(c):
            s[n(t0) + i] += v * g
    thump = apply_env(sweep_osc(160, 70, 0.14, "sine", 0.6), 0.001, 2.0)
    return normalize(mix(s, gain(thump, 0.8)), 0.85)


def toy_roar(rng, sec=1.15):
    total = n(sec)
    out, ph = [], 0.0
    for i in range(total):
        x = i / total
        f = 115 + 70 * math.sin(math.pi * min(1.0, x * 1.6)) - 40 * x
        f *= 1.0 + 0.05 * math.sin(2 * math.pi * 7.5 * i / SR)
        ph += f / SR
        p = ph % 1.0
        v = (2 * p - 1) * 0.7 + (1.0 if p < 0.3 else -0.4) * 0.3
        env = min(1.0, x * 9.0) * (1 - x) ** 0.7
        out.append(v * env)
    grit = [v * min(1.0, i / n(0.05)) * (1 - i / total) for i, v in enumerate(bandnoise(rng, sec, 300, 2500))]
    s = mix(lowpass(out, 1800), gain(grit, 0.35))
    s = [math.tanh(v * 2.2) for v in s]
    # a cheap toy speaker: band-limited and a little crunchy
    s = highpass(lowpass(s, 3400), 140)
    return normalize(s, 0.92)


def stomp(rng):
    body = apply_env(sweep_osc(95, 38, 0.22, "sine", 0.5), 0.002, 2.2)
    knock = apply_env(lowpass(noise(0.06, rng), 700), 0.001, 2.5)
    return normalize(soft_clip(mix(gain(body, 1.0), gain(knock, 0.7)), 1.5), 0.85)


def clockwork_loop(rng, sec=1.0, ticks=12):
    total = n(sec)
    out = [0.0] * total
    for k in range(ticks):
        t0 = int(total * k / ticks)
        f0 = 3400 if k % 2 == 0 else 2600
        click = metal_ring([f0, f0 * 1.9], 0.03, [180, 220], [1.0, 0.5], rng)
        for i, v in enumerate(click):
            if t0 + i < total:
                out[t0 + i] += v * (1.0 if k % 2 == 0 else 0.7)
    whirr = [v * 0.12 for v in bandnoise(rng, sec, 600, 1600)]
    return normalize(mix(out, whirr), 0.45)


def cymbal(rng, sec=1.3):
    hiss = bandnoise(rng, sec, 3500, 11000)
    env = [math.exp(-i / SR * 3.2) * (1.0 if i > n(0.002) else i / n(0.002)) for i in range(n(sec))]
    hiss = [a * b for a, b in zip(hiss, env)]
    partials = [rng.uniform(380, 420) * r for r in (1.0, 1.59, 2.13, 2.66, 3.31, 4.21, 5.07, 6.2)]
    ring = metal_ring(partials, sec, [4 + 1.2 * k for k in range(8)], [0.5 / (1 + 0.15 * k) for k in range(8)], rng)
    crash = apply_env(bandnoise(rng, 0.04, 1500, 8000), 0.0005, 1.5)
    return normalize(soft_clip(mix(gain(hiss, 0.9), gain(ring, 0.55), gain(crash, 0.9)), 1.3), 0.92)


def eek(rng):
    a = boing(900, 1900, 0.12, 30)
    b = boing(1100, 2300, 0.14, 34)
    s = a + [0.0] * n(0.03) + b
    return normalize(mix(gain(s, 0.7), gain(whoosh(rng, 0.3, 500, 2500), 0.5)), 0.75)


def star_throw(rng):
    sh = apply_env(sweep_osc(5200, 2600, 0.18, "sine", 0.7), 0.002, 1.6)
    w = whoosh(rng, 0.16, 1500, 5000)
    return normalize(mix(gain(sh, 0.35), w), 0.7)


def poof(rng):
    puff = apply_env(lowpass(noise(0.35, rng), 1400), 0.01, 2.2)
    return normalize(mix(gain(puff, 0.9), gain(whoosh(rng, 0.22, 600, 3000), 0.7)), 0.75)


def cork_pop(rng):
    pop = apply_env(sweep_osc(700, 220, 0.05, "sine", 0.4), 0.0005, 2.5)
    click = apply_env(highpass(noise(0.012, rng), 2500), 0.0003, 1.8)
    return normalize(mix(gain(pop, 1.0), gain(click, 0.8)), 0.85)


def make_roster():
    rng = random.Random(31)
    s = {}
    for k in range(1, 4):
        s[f"sword_swing_{k}"] = sword_swing(rng)
        s[f"sword_hit_{k}"] = sword_hit(rng)
        s[f"shield_block_{k}"] = shield_block(rng)
        s[f"dino_stomp_{k}"] = stomp(rng)
        s[f"cymbal_{k}"] = cymbal(rng)
        s[f"star_throw_{k}"] = star_throw(rng)
    for k in range(1, 5):
        s[f"armor_step_{k}"] = armor_step(rng)
    s["guard_break"] = normalize(mix(shield_block(rng), gain(boing(600, 150, 0.5, 9), 0.6)), 0.9)
    s["dino_bite_1"] = chomp(rng)
    s["dino_bite_2"] = chomp(rng)
    s["dino_roar"] = toy_roar(rng)
    s["clockwork"] = clockwork_loop(rng)
    s["monkey_dash"] = eek(rng)
    s["ninja_dash"] = poof(rng)
    # cork_pop_* (pirate gun) -> pirate_flintlock_* from build_weapons.py
    return s

# Kenney CC0 sounds: our name -> (pack, file stem, variants)
KENNEY_MAP = {
    "jump": ("kenney_impact-sounds", "footstep_carpet", 3),        # personal jumps (2D, only the jumper hears it)
    "key_pop": ("kenney_impact-sounds", "impactMetal_light", 3),   # wind-up key popping out when a clockwork toy dies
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
    import sys
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TMP, exist_ok=True)
    if "--roster" in sys.argv:
        # only the fighter toys' sounds (no Kenney copies needed)
        for name, sig in make_roster().items():
            wav = os.path.join(TMP, name + ".wav")
            write_wav(wav, sig)
            to_ogg(wav, os.path.join(OUT, name + ".ogg"))
            print("synth", name)
        return
    for name, sig in list(make_all().items()) + list(make_roster().items()):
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
