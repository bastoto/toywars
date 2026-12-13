"""A ~90 s listening reel of the barks: several characters (take control, kill, hit, idle...) in English,
then a French part. Writes tools/barks/out/barks_showcase.mp3 (and prints what is in it).

    <venv>/python.exe tools/barks/showcase.py
"""
import json
import os
import subprocess

import numpy as np
import soundfile as sf

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SR = 24000

# (voice, event, variant index in lines.json, or -1 = the first that shipped)
EN = [
    ("bramble", "possess", 0), ("bramble", "kill", 1),
    ("coco", "possess", 0), ("coco", "hit", 1), ("coco", "kill", 2),
    ("gobble", "special", 0), ("gobble", "kill", 2),
    ("wobble", "possess", 3), ("wobble", "death", 0),
    ("clash", "kill", 1),
    ("corkbeard", "possess", 0), ("corkbeard", "low_health", 1),
    ("seven", "kill", 0), ("seven", "reload", 0),
    ("dash", "kill", 1), ("skylark", "special", 0),
    ("brick", "kill", 0), ("brick", "idle", 3),
    ("hush", "kill", 2), ("corporal", "kill", 2), ("rookie", "flag_take", 0), ("pip", "kill", 0),
]
FR = [
    ("bramble", "idle", 0), ("coco", "kill", 0), ("corkbeard", "death", 0), ("seven", "win", 0),
    ("dash", "kill", 1), ("wobble", "possess", 0), ("gobble", "kill", 2), ("brick", "lose", 2),
]


def load(lang, voice, event, idx, lines, state):
    rows = lines["voices"][voice]["events"][event]
    order = [idx] + [i for i in range(len(rows)) if i != idx] if idx >= 0 else list(range(len(rows)))
    import hashlib
    for i in order:
        key = hashlib.md5(("%s|%s|%s" % (voice, event, rows[i][1])).encode("utf-8")).hexdigest()[:10]
        c = state["clips"].get("%s/%s/%s" % (lang, voice, key), {})
        p = os.path.join(ROOT, "assets", "barks", lang, voice, key + ".ogg")
        if c.get("status") in ("ok", "flagged") and os.path.exists(p):
            w, sr = sf.read(p, dtype="float32")
            return w, rows[i][1 if lang == "en" else 2]
    return None, None


def main():
    lines = json.load(open(os.path.join(HERE, "lines.json"), encoding="utf-8"))
    state = json.load(open(os.path.join(HERE, "state.json"), encoding="utf-8"))
    out = []
    t = 0.0
    listing = []
    for lang, picks in (("en", EN), ("fr", FR)):
        if lang == "fr":
            out.append(np.zeros(int(SR * 1.2), np.float32))
            t += 1.2
        last = None
        for voice, event, idx in picks:
            w, text = load(lang, voice, event, idx, lines, state)
            if w is None:
                continue
            gap = 0.35 if voice == last else 0.7
            out.append(np.zeros(int(SR * gap), np.float32))
            t += gap
            listing.append("%5.1f  %s  %-9s %-12s %s" % (t, lang, voice, event, text))
            out.append(w)
            t += len(w) / SR
            last = voice
    pcm = np.concatenate(out)
    os.makedirs(os.path.join(HERE, "out"), exist_ok=True)
    wav = os.path.join(HERE, "out", "barks_showcase.wav")
    mp3 = os.path.join(HERE, "out", "barks_showcase.mp3")
    sf.write(wav, pcm, SR)
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", wav, "-ar", "44100", "-ac", "1",
                    "-c:a", "libmp3lame", "-b:a", "96k", mp3], check=True)
    os.remove(wav)
    print("\n".join(listing))
    print("%.1f s -> %s" % (len(pcm) / SR, mp3))


if __name__ == "__main__":
    main()
