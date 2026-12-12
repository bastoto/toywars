"""Extract every spoken story line into tools/voice/script.json (committed).

Sources: assets/story/dialogue/*.json, the "dialogue" block of every assets/story/side/*.json, and
Grandpa's notes on collectibles (assets/story/collectibles.json, played by the director as a "jules"
radio line). One entry per unique (who, en) pair: the game finds a clip by the same key
(md5("<who>|<en>")[:12], see src/story/ui/voice_lines.gd), so a line reused in several dialogues has
one clip, and a line whose English text changes stops matching its old clip (it falls back to the
mumble until it is regenerated).

Each entry: key, who, voice (cast.json id), en/fr (as in the data), say_en/say_fr (what the TTS reads:
stage directions and markup stripped), delivery (neutral | loud | soft: picks the character's
reference take), uses (dialogue_id#index list). Hand edits: put per-key overrides in
tools/voice/overrides.json ({key: {"delivery": .., "voice": .., "say_en": .., "say_fr": ..}}); they
survive re-extraction.

Run: tools/voice/.venv/Scripts/python.exe tools/voice/extract_script.py
"""
import glob
import hashlib
import json
import os
import re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "tools", "voice", "script.json")
OVR = os.path.join(ROOT, "tools", "voice", "overrides.json")

# speaker id in the data -> voice in cast.json (same character, two display names)
VOICE_OF = {"lumen_named": "lumen"}

SOFT_WORDS = re.compile(r"\b(sorry|sleep|sleepy|tired|alone|miss|gone|scared|afraid|quiet|gently|shh+|whisper|goodbye|"
                        r"cold|dark|forgotten|remember|please|little one|desolé|désolé|pardon)\b", re.I)


def key_of(who: str, en: str) -> str:
    return hashlib.md5((who + "|" + en).encode("utf-8")).hexdigest()[:12]


def _letters(s: str) -> bool:
    return re.search(r"[A-Za-zÀ-ÿ]", s) is not None


def speakable(text: str, lang: str) -> str:
    """What the TTS reads: strip stage directions and markup, keep the words and the pauses."""
    s = text
    s = re.sub(r"\[/?[a-z]+[^\]]*\]", "", s)                     # bbcode
    s = re.sub(r"^\s*\(([^)]*)\)\s*", "", s)                      # "(A small roar.) Rawr." -> "Rawr."
    s = re.sub(r"\*[^*]+\*", "", s)                               # *sniff*
    s = s.replace("(", ", ").replace(")", ",")                     # inline asides read as asides
    s = re.sub(r"[«»\"“”]", "", s)
    s = re.sub(r"(?<![A-Za-zÀ-ÿ])'|'(?![A-Za-zÀ-ÿ])", " ", s)       # quote marks, not apostrophes
    s = s.replace("’", "'")
    # ALL-CAPS words read as words ("BRAVE" -> "Brave"), single letters (B... R...) stay
    s = re.sub(r"\b([A-ZÀ-Ý]{2,}(?:'[A-Z]+)?)\b", lambda m: m.group(1).capitalize(), s)
    s = re.sub(r"^[\s.…]+", "", s)                                # leading "..." (the box shows it; TTS would stall)
    s = re.sub(r"\.{4,}", "...", s)
    s = re.sub(r"\s+([,.!?;:])", r"\1" if lang == "en" else r" \1", s) if lang == "en" else s
    s = re.sub(r",\s*,", ",", s)
    s = re.sub(r"\s{2,}", " ", s).strip(" ,")
    return s


def delivery(en: str) -> str:
    """A rough delivery hint from the line itself (overridable)."""
    words = re.findall(r"[A-Za-z']+", en)
    caps = sum(1 for w in words if len(w) > 2 and w.isupper())
    bangs = en.count("!")
    if bangs >= 2 or caps >= 2 or (bangs and len(words) <= 6):
        return "loud"
    if bangs == 0 and (en.count("...") >= 2 or SOFT_WORDS.search(en)):
        return "soft"
    return "neutral"


def collect():
    items = {}

    def add(did, i, ln):
        who = str(ln.get("who", "pip"))
        en = str(ln.get("en", ""))
        fr = str(ln.get("fr", ""))
        k = key_of(who, en)
        if k not in items:
            items[k] = {"key": k, "who": who, "voice": VOICE_OF.get(who, who), "en": en, "fr": fr, "uses": []}
            if ln.get("radio"):
                items[k]["radio"] = True
        items[k]["uses"].append("%s#%d" % (did, i))

    for f in sorted(glob.glob(os.path.join(ROOT, "assets/story/dialogue/*.json"))):
        for did, d in json.load(open(f, encoding="utf-8")).items():
            for i, ln in enumerate(d.get("lines", [])):
                add(did, i, ln)
    for f in sorted(glob.glob(os.path.join(ROOT, "assets/story/side/*.json"))):
        q = json.load(open(f, encoding="utf-8"))
        for did, d in q.get("dialogue", {}).items():
            for i, ln in enumerate(d.get("lines", [])):
                add(did, i, ln)
    col = json.load(open(os.path.join(ROOT, "assets/story/collectibles.json"), encoding="utf-8"))
    for cat, lst in col.items():
        if not isinstance(lst, list):
            continue
        for c in lst:
            if isinstance(c, dict) and "note" in c and "note_fr" in c:   # notes without French are dev hints
                add("note:%s/%s" % (cat, c.get("id", "?")), 0, {"who": "jules", "en": c["note"], "fr": c["note_fr"]})
    return items


def main():
    items = collect()
    ovr = json.load(open(OVR, encoding="utf-8")) if os.path.exists(OVR) else {}
    out = []
    for k, it in items.items():
        it["say_en"] = speakable(it["en"], "en")
        it["say_fr"] = speakable(it["fr"], "fr")
        # Grandpa's notes are signed "- J." on paper; spoken, the signature goes
        if it["who"] == "jules":
            it["say_en"] = re.sub(r"\s*[-–]\s*J\.?$", "", it["say_en"])
            it["say_fr"] = re.sub(r"\s*[-–]\s*J\.?$", "", it["say_fr"])
        it["delivery"] = delivery(it["en"])
        it.update(ovr.get(k, {}))
        it["silent"] = not (_letters(it["say_en"]) and _letters(it["say_fr"]))
        out.append(it)
    json.dump({"_doc": "Generated by tools/voice/extract_script.py - edit overrides.json, not this file.",
               "lines": out}, open(OUT, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    by = {}
    for it in out:
        by[it["voice"]] = by.get(it["voice"], 0) + (0 if it["silent"] else 1)
    print("%d unique lines (%d silent) -> %s" % (len(out), sum(1 for i in out if i["silent"]), OUT))
    print(" ".join("%s:%d" % kv for kv in sorted(by.items(), key=lambda kv: -kv[1])))


if __name__ == "__main__":
    main()
