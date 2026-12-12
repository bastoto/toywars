"""List a few generated clips worth a listen: one per main character, both languages, mixed deliveries.
    tools/voice/.venv/Scripts/python.exe tools/voice/showcase.py
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
PICK = [("pip", "en", "loud"), ("pip", "fr", "neutral"), ("bramble", "en", "soft"), ("bramble", "fr", "neutral"),
        ("lumen", "en", "neutral"), ("lumen", "fr", "soft"), ("corkbeard", "en", "loud"), ("coco", "fr", "neutral"),
        ("seven", "en", "neutral"), ("gobble", "fr", "neutral"), ("brick", "en", "neutral"), ("wobble", "fr", "loud"),
        ("jules", "en", "soft"), ("sarge", "fr", "loud"), ("clash", "en", "loud")]

script = {it["key"]: it for it in json.load(open(os.path.join(HERE, "script.json"), encoding="utf-8"))["lines"]}
clips = json.load(open(os.path.join(HERE, "state.json"), encoding="utf-8")).get("clips", {})
used = set()
for voice, lang, d in PICK:
    best = None
    for ck, c in clips.items():
        l, key = ck.split("/")
        it = script.get(key)
        if l != lang or not it or it["voice"] != voice or c.get("status") != "ok" or key in used:
            continue
        sec = c.get("sec", 0)
        score = c.get("asr", 0) + (0.5 if it.get("delivery") == d else 0) - abs(sec - 6.0) * 0.05
        if best is None or score > best[0]:
            best = (score, key, it, sec)
    if best:
        _, key, it, sec = best
        used.add(key)
        print("assets/voice/%s/%s.ogg  %-9s %-7s %4.1fs  %s" % (lang, key, voice, it.get("delivery"), sec, it["say_" + lang][:90]))
