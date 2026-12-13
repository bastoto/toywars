"""Generate the character barks (EN + FR) locally with Qwen3-TTS, check them, ship them as Ogg + a
per-voice manifest with a mouth envelope. Reuses the story voice pipeline (tools/voice/generate.py).

    <venv>/python.exe tools/barks/generate_barks.py                 # everything, resumable
    ... generate_barks.py --voice bramble,corporal --lang en         # a slice
    ... generate_barks.py --refs-only                                # design the new soldier voices only
    ... generate_barks.py --report                                   # totals + manifests only, no GPU

<venv> is the one voice venv (docs/VOICE.md): C:/wamp64/www/toybox-voice/tools/voice/.venv/Scripts/python.exe

Inputs : tools/barks/lines.json (the lines), tools/voice/cast.json + tools/barks/cast_extra.json (voices).
Outputs: assets/barks/<lang>/<voice>/<key>.ogg        one clip per line and language (committed)
         assets/barks/<lang>/<voice>.json             manifest: event -> [[key, seconds, envelope], ...]
         tools/voice/refs/<voice>_<delivery>[_fr].flac new designed voices (corporal, rookie)
         tools/barks/state.json                       per clip: settings hash + QA (committed)
         tools/barks/report.json                      totals (committed)

Per line: Base model clones the voice's reference take for the line's delivery IN THE LINE'S LANGUAGE
(French lines clone the native French takes, never the English ones) -> QA -> up to 4 takes, keep the
best -> trim -> loudness -18 LUFS -> Ogg Vorbis mono 24 kHz q2 -> envelope (30 Hz, 16 levels, one hex
digit per frame) for the faces' mouths.
QA, spoken lines: faster-whisper transcript vs text (generate.py's check, numbers spelled), duration,
silence, clipping, speaker check; French lines of 1 s or more also get Whisper language ID (language=None):
P(fr) < 0.5 is a fault. Non-verbal lines ("nv": grunts, laughs, yawns): duration / silence / clipping only.

GPU etiquette: C:/wamp64/www/gpu.lock (other lanes share the GPU): waits while another live PID holds it,
holds it while running, removes it at the end. Waits while the game or a Godot game runs. Below-normal
priority, RAM / VRAM watchdog (generate.py), resumable (state is saved after every batch).
"""
import argparse
import atexit
import hashlib
import json
import os
import re
import sys
import time

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "voice"))
import generate as gen  # noqa: E402  (the story pipeline: models, QA, audio helpers)

LINES = os.path.join(HERE, "lines.json")
CAST_EXTRA = os.path.join(HERE, "cast_extra.json")
STATE = os.path.join(HERE, "state.json")
OUT = os.path.join(ROOT, "assets", "barks")
LOCK = os.path.abspath(os.path.join(ROOT, "..", "gpu.lock"))
BARK_VERSION = 1
ENV_HZ = 30
MAX_SEC = 3.2            # a bark (idle quips: IDLE_MAX_SEC); longer takes are retried
IDLE_MAX_SEC = 5.0
FR_LANGID_MIN = 0.5      # P(fr) below this on a French spoken line of >= 1 s: retried

gen.STATE = STATE                      # design_refs / ref_consistency save the bark state, not the story's
gen.OUTDIR = os.path.join(HERE, "out")


def key_of(voice, event, en):
    return hashlib.md5(("%s|%s|%s" % (voice, event, en)).encode("utf-8")).hexdigest()[:10]


# ---------------------------------------------------------------- data
def load_cast():
    cast = gen.load_json(gen.CAST, {})
    extra = gen.load_json(CAST_EXTRA, {})
    cast["voices"].update(extra.get("voices", {}))
    return cast


def load_items():
    data = gen.load_json(LINES, {})
    items = []
    for voice, vd in data["voices"].items():
        for event, lst in vd["events"].items():
            for i, row in enumerate(lst):
                d, en, fr = row[0], row[1], row[2]
                nv = len(row) > 3 and row[3] == "nv"
                items.append({"voice": voice, "event": event, "idx": i, "delivery": d, "say_en": en, "say_fr": fr,
                              "nv": nv, "key": key_of(voice, event, en), "kind": vd.get("kind", "")})
    return data, items


def seed_refs_state(state):
    """The story voices' reference takes are already designed: copy their QA / 'use' from the story state so
    design_refs sees them as up to date (same hash) and only designs the new soldier voices."""
    story = gen.load_json(os.path.join(ROOT, "tools", "voice", "state.json"), {}).get("refs", {})
    refs = state.setdefault("refs", {})
    for k, v in story.items():
        if k not in refs:
            refs[k] = v


# ---------------------------------------------------------------- GPU lock
def _pid_alive(pid):
    import psutil
    try:
        return psutil.pid_exists(pid) and psutil.Process(pid).is_running()
    except Exception:
        return False


def acquire_lock():
    waited = 0
    while True:
        holder = None
        if os.path.exists(LOCK):
            try:
                txt = open(LOCK, encoding="utf-8").read()
                m = re.search(r"pid[=: ]+(\d+)", txt, re.I) or re.search(r"\b(\d{2,7})\b", txt)
                holder = int(m.group(1)) if m else None
            except Exception:
                holder = None
        busy = holder is not None and holder != os.getpid() and _pid_alive(holder)
        if not busy and not gen.game_running():
            break
        if waited % 300 == 0:
            gen.log("waiting: %s" % ("gpu.lock held by pid %s" % holder if busy else "the game / a Godot game is running"))
        time.sleep(15)
        waited += 15
    with open(LOCK, "w", encoding="utf-8") as f:
        f.write("lane=barks pid=%d start=%s\n" % (os.getpid(), time.strftime("%Y-%m-%d %H:%M:%S")))
    atexit.register(release_lock)


def release_lock():
    try:
        if os.path.exists(LOCK) and ("pid=%d" % os.getpid()) in open(LOCK, encoding="utf-8").read():
            os.remove(LOCK)
    except Exception:
        pass


# ---------------------------------------------------------------- audio
def envelope(w, sr):
    """Mouth openness at ENV_HZ, one hex digit (0-f) per frame: RMS in dB mapped -45..-12 dBFS -> 0..15."""
    hop = int(sr / ENV_HZ)
    n = max(1, int(np.ceil(len(w) / hop)))
    out = []
    peak_db = -12.0
    for i in range(n):
        f = w[i * hop:(i + 1) * hop]
        db = 20 * np.log10(np.sqrt(np.mean(f ** 2)) + 1e-9) if len(f) else -90.0
        out.append(int(round(np.clip((db + 45.0) / (peak_db + 45.0), 0.0, 1.0) * 15)))
    return "".join("%x" % v for v in out)


def finish(w, sr, path, cast, voice):
    sp = float(cast["voices"][voice].get("speed", 1.0))
    if abs(sp - 1.0) > 0.01:
        import librosa
        w = librosa.effects.time_stretch(w, rate=sp)
    w, _ = gen.loudness(w, sr)
    gen.write_ogg(w, sr, path)
    return len(w) / sr, envelope(w, sr)


def qa_nv(it, lang, wav, sr):
    """Non-verbal (grunt, laugh, yawn): no word match; a sound of sane length, not silent, not clipped."""
    w = gen.trim(wav, sr)
    dur = len(w) / sr
    faults = []
    limit = IDLE_MAX_SEC if it["event"] in ("idle", "death", "lose") else 2.5
    if dur < 0.12:
        faults.append("silent")
    if dur > limit:
        faults.append("duration")
    if len(w) and np.mean(np.abs(wav) > 0.995) > 0.002:
        faults.append("clipping")
    res = {"dur": round(dur, 2), "asr": 1.0, "faults": faults}
    # prefer a take close to the expected length of the written sound
    n = len(re.sub(r"[^\w]", "", it["say_" + lang]))
    score = 1.0 - 0.5 * len(faults) - 0.1 * abs(dur - (0.25 + n * 0.09))
    return w, res, score


def lang_prob(models, w, sr, lang):
    import librosa
    x = librosa.resample(w.astype(np.float32), orig_sr=sr, target_sr=16000) if sr != 16000 else w.astype(np.float32)
    _, info = models.load_asr().transcribe(x, language=None, beam_size=1, vad_filter=False, without_timestamps=True)
    probs = dict(info.all_language_probs or []) if getattr(info, "all_language_probs", None) else {info.language: info.language_probability}
    return float(probs.get(lang, 0.0)), info.language


def qa(models, it, lang, wav, sr):
    if it["nv"]:
        return qa_nv(it, lang, wav, sr)
    w, res, score = gen.qa(models, it, lang, wav, sr)
    limit = IDLE_MAX_SEC if it["event"] == "idle" else MAX_SEC
    if res["dur"] > limit:
        res["long"] = True      # noted, not a fault: slow characters (Bramble, Hush) are slow on purpose;
        score -= 0.1            # a retry is only preferred when it is otherwise as good
    if lang != "en" and res["dur"] >= 1.0:
        p, top = lang_prob(models, w, sr, lang)
        res["p_lang"] = round(p, 3)
        if p < FR_LANGID_MIN:
            res["faults"].append("accent")
            score -= 0.5
    return w, res, score


# ---------------------------------------------------------------- run
def item_hash(it, lang, cast, state):
    v, d = it["voice"], it["delivery"]
    use = state["refs"][gen.ref_key(v, d, lang)].get("use", d) if d != "neutral" else d
    return gen.sha(BARK_VERSION, gen.GEN_VERSION, it["say_" + lang], lang, v, d, it["nv"],
                   state["refs"][gen.ref_key(v, use, lang)]["hash"], cast["voices"][v].get("speed", 1.0))


def clip_path(lang, it):
    return os.path.join(OUT, lang, it["voice"], it["key"] + ".ogg")


def run(args):
    gen.be_nice()
    cast = load_cast()
    data, items = load_items()
    state = gen.load_json(STATE, {})
    clips = state.setdefault("clips", {})
    langs = args.lang.split(",")
    only = set(args.voice.split(",")) if args.voice else None
    if args.report:
        return report(items, state, langs)
    missing = sorted({it["voice"] for it in items} - set(cast["voices"]))
    if missing:
        gen.log("ERROR: voices missing from the cast: " + ", ".join(missing))
        sys.exit(2)
    seed_refs_state(state)
    used = sorted({it["voice"] for it in items if not only or it["voice"] in only})
    acquire_lock()
    models = gen.Models()
    gen.design_refs(models, cast, state, set(used), force=False, langs=langs)
    gen.ref_consistency(models, cast, state, set(used), langs=langs)
    if args.refs_only:
        report(items, state, langs)
        return
    prompts = gen.clone_prompts(models, cast, state, set(used), langs=langs)
    models.load_asr()

    work = []
    for it in items:
        if only and it["voice"] not in only:
            continue
        for lang in langs:
            ck = "%s/%s/%s" % (lang, it["voice"], it["key"])
            path = clip_path(lang, it)
            h = item_hash(it, lang, cast, state)
            cur = clips.get(ck, {})
            if cur.get("hash") == h and (os.path.exists(path) or (cur.get("status") == "failed" and not args.retry_failed)):
                continue
            work.append((it, lang, ck, path, h))
    if args.limit:
        work = work[: args.limit]
    work.sort(key=lambda w: (w[1], w[0]["voice"], w[0]["delivery"], w[0]["nv"]))
    gen.log("barks: %d clips to generate (%s)" % (len(work), ",".join(langs)))
    t_start = time.time()
    tts = models.tts

    def take(chunk, lang, d, t):
        texts = [c[0]["say_" + lang] for c in chunk]
        models.torch.manual_seed(int(chunk[0][4][:6], 16) + 1009 * t)
        temp = 0.8 if t < 2 else 0.65
        max_tok = int(12.5 * (max(len(x) for x in texts) / 7.0 + 4.0))
        prompt = prompts[(chunk[0][0]["voice"], d, lang)]
        wavs, sr = tts.generate_voice_clone(text=texts, language=[gen.LANG_NAME[lang]] * len(texts),
                                            voice_clone_prompt=prompt * len(texts), max_new_tokens=max_tok,
                                            temperature=temp, subtalker_temperature=temp)
        return [np.asarray(w, dtype=np.float32) for w in wavs], sr

    n = 0
    i = 0
    while i < len(work):
        it0, lang = work[i][0], work[i][1]
        d = it0["delivery"]
        chunk = []
        while i < len(work) and len(chunk) < args.batch and work[i][1] == lang and work[i][0]["voice"] == it0["voice"] \
                and work[i][0]["delivery"] == d:
            chunk.append(work[i])
            i += 1
        try:
            wavs, sr = take(chunk, lang, d, 0)
        except models.torch.cuda.OutOfMemoryError:
            models.torch.cuda.empty_cache()
            wavs = []
            for c in chunk:
                ws, sr = take([c], lang, d, 0)
                wavs.append(ws[0])
        for c, wav in zip(chunk, wavs):
            it, _, ck, path, h = c
            n += 1
            w, res, score = qa(models, it, lang, wav, sr)
            res["try"] = 0
            best = (score, w, sr, res)
            t = 1
            while best[3]["faults"] and t < gen.MAX_TRIES:
                ws, sr2 = take([c], lang, d, t)
                w2, res2, score2 = qa(models, it, lang, ws[0], sr2)
                res2["try"] = t
                if score2 > best[0]:
                    best = (score2, w2, sr2, res2)
                t += 1
            score, w, sr_b, res = best
            hard = [f for f in res["faults"] if f in ("silent", "clipping")]
            ship = (res["asr"] >= gen.ASR_SHIP or it["nv"]) and not hard
            entry = {"hash": h, "event": it["event"], "nv": it["nv"], **{k: res[k] for k in res if k != "heard"}}
            if res["faults"] and "heard" in res:
                entry["heard"] = res["heard"]
            if ship:
                sec, env = finish(w, sr_b, path, cast, it["voice"])
                entry["sec"] = round(sec, 2)
                entry["env"] = env
                entry["kb"] = round(os.path.getsize(path) / 1024, 1)
                entry["status"] = "ok" if not res["faults"] else "flagged"
            else:
                entry["status"] = "failed"
                if os.path.exists(path):
                    os.remove(path)
            clips[ck] = entry
            rss, vram = gen.watchdog()
            if n % 25 == 0 or entry["status"] != "ok":
                el = time.time() - t_start
                gen.log("%d/%d %s %-7s asr %.2f p_fr %s try %d %s [%s] | %.1fs/clip, eta %.0f min, rss %.0f MB, vram %.0f MB" % (
                    n, len(work), ck, entry["status"], res["asr"], res.get("p_lang", "-"), res["try"], ",".join(res["faults"]),
                    it["say_" + lang][:40], el / n, el / n * (len(work) - n) / 60, rss, vram))
        gen.save_json(STATE, state)
        import gc
        gc.collect()
        models.torch.cuda.empty_cache()
        while gen.game_running():          # the game keeps the GPU; resume when it closes
            time.sleep(10)
    gen.save_json(STATE, state)
    models.unload_tts()
    report(items, state, langs)


def manifests(items, state, langs):
    """assets/barks/<lang>/<voice>.json: {"v": 1, "events": {event: [[key, seconds, envelope], ...]}} in
    lines.json order, shipped clips only. The game picks a variant by its index in that list."""
    clips = state.get("clips", {})
    index = {}
    for it in items:     # variants per voice and event, the same for every language (lines.json order)
        ev = index.setdefault(it["voice"], {})
        ev[it["event"]] = ev.get(it["event"], 0) + 1
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, "index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, separators=(",", ":"), sort_keys=True)
    for lang in langs:
        by_voice = {}
        for it in items:
            c = clips.get("%s/%s/%s" % (lang, it["voice"], it["key"]), {})
            ev = by_voice.setdefault(it["voice"], {}).setdefault(it["event"], [])
            if c.get("status") not in ("ok", "flagged") or not os.path.exists(clip_path(lang, it)):
                ev.append(None)      # keeps the slots aligned across languages; the game skips to the next one
                continue
            ev.append([it["key"], c.get("sec", 0.0), c.get("env", "")])
        for voice, evs in by_voice.items():
            p = os.path.join(OUT, lang, voice + ".json")
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "w", encoding="utf-8") as f:
                json.dump({"v": 1, "voice": voice, "lang": lang, "events": evs}, f, ensure_ascii=False, separators=(",", ":"))


def cleanup(items, state, langs):
    keep = {"%s/%s/%s" % (lang, it["voice"], it["key"]) for it in items for lang in langs}
    for lang in langs:
        base = os.path.join(OUT, lang)
        if not os.path.isdir(base):
            continue
        for voice in os.listdir(base):
            d = os.path.join(base, voice)
            if not os.path.isdir(d):
                continue
            for f in os.listdir(d):
                if f.endswith(".ogg") and "%s/%s/%s" % (lang, voice, f[:-4]) not in keep:
                    os.remove(os.path.join(d, f))
                    if os.path.exists(os.path.join(d, f + ".import")):
                        os.remove(os.path.join(d, f + ".import"))
    for ck in list(state.get("clips", {})):
        if ck.split("/")[0] in langs and ck not in keep:
            state["clips"].pop(ck)


def report(items, state, langs):
    cleanup(items, state, langs)
    manifests(items, state, langs)
    clips = state.get("clips", {})
    text = {"%s/%s/%s" % (lang, it["voice"], it["key"]): it["say_" + lang] for it in items for lang in ("en", "fr")}
    for ck, c in clips.items():   # re-judge: an early run counted "longer than MAX_SEC" as a duration fault
        if c.get("status") == "flagged" and c.get("faults") == ["duration"] and not c.get("nv") and ck in text:
            n = len(re.sub(r"[^\w]", "", text[ck]))
            if c.get("dur", 99) <= n / 6.0 + 2.5:
                c["status"], c["faults"], c["long"] = "ok", [], True
                c.pop("heard", None)
    out = {}
    for lang in langs:
        st = [clips.get("%s/%s/%s" % (lang, it["voice"], it["key"]), {}) for it in items]
        size = 0
        base = os.path.join(OUT, lang)
        for dp, _, fs in os.walk(base):
            size += sum(os.path.getsize(os.path.join(dp, f)) for f in fs if f.endswith(".ogg") or f.endswith(".json"))
        pl = [s["p_lang"] for s in st if "p_lang" in s and s.get("status") in ("ok", "flagged")]
        per_voice = {}
        for it, s in zip(items, st):
            pv = per_voice.setdefault(it["voice"], {"lines": 0, "ok": 0, "flagged": 0, "failed": 0, "kb": 0.0})
            pv["lines"] += 1
            if s.get("status") in pv:
                pv[s["status"]] += 1
            pv["kb"] = round(pv["kb"] + s.get("kb", 0.0), 1)
        out[lang] = {
            "lines": len(items),
            "ok": sum(1 for s in st if s.get("status") == "ok"),
            "flagged": sum(1 for s in st if s.get("status") == "flagged"),
            "failed": sum(1 for s in st if s.get("status") == "failed"),
            "missing": sum(1 for s in st if not s),
            "seconds": round(sum(s.get("sec", 0) for s in st), 1),
            "mb": round(size / 2**20, 2),
            "p_lang_mean": round(float(np.mean(pl)), 3) if pl else None,
            "p_lang_min": round(float(np.min(pl)), 3) if pl else None,
            "p_lang_n": len(pl),
            "voices": per_voice,
        }
    print(json.dumps({k: {kk: vv for kk, vv in v.items() if kk != "voices"} for k, v in out.items()}, indent=1))
    gen.save_json(os.path.join(HERE, "report.json"), out)
    gen.save_json(STATE, state)
    return out


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--lang", default="en,fr")
    ap.add_argument("--voice", default="")
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--refs-only", action="store_true")
    ap.add_argument("--report", action="store_true")
    ap.add_argument("--retry-failed", action="store_true")
    ap.add_argument("--batch", type=int, default=8)
    try:
        run(ap.parse_args())
    finally:
        release_lock()
