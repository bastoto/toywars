"""Generate every spoken story line (EN + FR) locally with Qwen3-TTS, check it, ship it as Ogg.

    tools/voice/.venv/Scripts/python.exe tools/voice/generate.py            # everything, resumable
    ... generate.py --lang fr --voice pip --limit 20                         # a slice
    ... generate.py --refs-only                                              # (re)design the voices only
    ... generate.py --report                                                 # print the QA summary only

Inputs : tools/voice/script.json (extract_script.py), tools/voice/cast.json (voices).
Outputs: tools/voice/refs/<voice>_<delivery>.flac  designed reference takes (committed)
         assets/voice/<lang>/<key>.ogg                 one clip per line (committed)
         tools/voice/state.json                        per clip: settings hash + QA (committed)
         tools/voice/out/gen.log                       progress log (ignored)

Pipeline per line: Qwen3-TTS Base clones the character's designed reference take (ICL mode) ->
QA (faster-whisper transcript vs text, speaker similarity to the voice, duration, silence,
clipping) -> retry with another seed, keep the best take -> trim silence -> loudness -18 LUFS,
peak -1 dBFS -> optional radio band-pass -> Ogg Vorbis mono 24 kHz.

Kind to the PC: below-normal CPU priority, a few torch threads, one TTS model and one ASR model
loaded at a time, a RAM / VRAM watchdog that stops the run cleanly, and a pause after each clip
while the game (ToyboxTakeover / Godot) is running so it keeps its GPU time.
"""
import argparse
import ctypes
import gc
import hashlib
import json
import os
import re
import subprocess
import sys
import time
import unicodedata
from difflib import SequenceMatcher

import numpy as np

try:
    from num2words import num2words      # "412" in a transcript vs "four hundred and twelve" in the text
except ImportError:
    num2words = None

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SCRIPT = os.path.join(HERE, "script.json")
CAST = os.path.join(HERE, "cast.json")
STATE = os.path.join(HERE, "state.json")
REFS = os.path.join(HERE, "refs")
OUTDIR = os.path.join(HERE, "out")
VOICE_DIR = os.path.join(ROOT, "assets", "voice")
GEN_VERSION = 3          # bump to force a full regeneration after a pipeline change

DESIGN_MODEL = "Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign"
BASE_MODEL = "Qwen/Qwen3-TTS-12Hz-1.7B-Base"
ASR_MODEL = "large-v3"
LANG_NAME = {"en": "English", "fr": "French"}
SR_OUT = 24000
TARGET_LUFS = -18.0
PEAK_DB = -1.0
OGG_Q = "2"              # libvorbis quality (~48-56 kbps mono 24 kHz for speech)

ASR_PASS = 0.82          # word similarity transcript vs text
ASR_SHIP = 0.62          # best take still shipped (flagged) at or above this
SPK_PASS = 0.85          # loud / soft reference takes: cosine to the neutral take (else use neutral)
SPK_MARGIN = -0.02       # a line: similarity to its own voice minus the best other voice (noise is ~ +-0.01)
MAX_TRIES = 4
BATCH_CHARS = 420          # characters per batched first take: peak VRAM grows with batch x length
MAX_RSS_MB = 14000
MAX_VRAM_MB = 10500
GAME_PROCS = ("toyboxtakeover", "godot")

# words a TTS / ASR pair cannot agree on (radio static, growls): ignored by the transcript check
NOISE = re.compile(r"\b(k+s+h+\w*|rawr+|grr+|mmm+|hmm+|shh+|pfff*|zzz+|bzz+\w*|ah+|oh+|uh+|um+|euh+|hein|ha|hah|ho|hoho|haha|hahaha|psst|clic|click|kch\w*|tss+)\b")


# ---------------------------------------------------------------- process hygiene
def be_nice():
    if os.name == "nt":
        BELOW_NORMAL = 0x00004000
        ctypes.windll.kernel32.SetPriorityClass(ctypes.windll.kernel32.GetCurrentProcess(), BELOW_NORMAL)
    else:
        os.nice(10)


def log(msg):
    os.makedirs(OUTDIR, exist_ok=True)
    line = time.strftime("%H:%M:%S ") + msg
    print(line, flush=True)
    with open(os.path.join(OUTDIR, "gen.log"), "a", encoding="utf-8") as f:
        f.write(line + "\n")


def watchdog():
    import psutil
    import torch
    rss = psutil.Process().memory_info().rss / 2**20
    vram = torch.cuda.memory_reserved() / 2**20 if torch.cuda.is_available() else 0
    if rss > MAX_RSS_MB or vram > MAX_VRAM_MB:
        log("WATCHDOG: rss %.0f MB, vram %.0f MB over the limit: stopping (state is saved, rerun to resume)" % (rss, vram))
        sys.exit(3)
    return rss, vram


def game_running():
    import psutil
    for p in psutil.process_iter(["name"]):
        n = (p.info.get("name") or "").lower()
        if any(g in n for g in GAME_PROCS):
            return True
    return False


# ---------------------------------------------------------------- text
def spell_numbers(s, lang):
    """Digits and % as words, so a transcript that writes "412" / "100%" matches a text that spells them."""
    s = s.replace("%", " percent " if lang == "en" else " pour cent ")
    s = re.sub(r"(?<=\d)[,\u00a0\u202f](?=\d{3}\b)", "", s)          # 1,000 / 1 000
    if num2words is None:
        return s

    def one(m):
        n = int(m.group(0))
        if lang == "en" and 1100 <= n <= 2099 and not m.group(0).startswith("0"):
            return " %s " % num2words(n, lang="en", to="year")       # years: "nineteen eighty-seven"
        return " %s " % num2words(n, lang=lang)
    return re.sub(r"\d+", one, s)


def norm_words(s, lang):
    s = unicodedata.normalize("NFKD", spell_numbers(s.lower(), lang))
    s = "".join(c for c in s if not unicodedata.combining(c))
    s = s.replace("'", " ").replace("-", " ")
    s = re.sub(r"[^a-z0-9 ]", " ", s)
    s = NOISE.sub(" ", s)
    return s.split()


def text_similarity(ref, hyp, lang):
    a, b = norm_words(ref, lang), norm_words(hyp, lang)
    if not a:
        return 1.0
    w = SequenceMatcher(None, a, b).ratio()
    c = SequenceMatcher(None, " ".join(a), " ".join(b)).ratio()   # lenient on split / joined words
    return max(w, c)


def sha(*parts):
    return hashlib.md5("\x1f".join(str(p) for p in parts).encode("utf-8")).hexdigest()[:16]


# ---------------------------------------------------------------- audio
def trim(wav, sr, thresh_db=-42.0, pad=0.08):
    if len(wav) == 0:
        return wav
    hop = int(sr * 0.01)
    frames = np.lib.stride_tricks.sliding_window_view(np.pad(wav, (0, hop)), hop)[::hop]
    db = 20 * np.log10(np.sqrt((frames ** 2).mean(axis=1)) + 1e-9)
    peak = db.max()
    on = np.where(db > max(thresh_db, peak - 40))[0]
    if len(on) == 0:
        return wav[:0]
    a = max(0, on[0] * hop - int(pad * sr))
    b = min(len(wav), (on[-1] + 1) * hop + int(pad * sr * 1.5))
    out = wav[a:b].copy()
    f = min(int(0.01 * sr), len(out) // 4)
    if f > 0:
        out[:f] *= np.linspace(0, 1, f)
        out[-f:] *= np.linspace(1, 0, f)
    return out


def loudness(wav, sr):
    import pyloudnorm as pyln
    meter = pyln.Meter(sr, block_size=0.2)
    x = wav if len(wav) >= int(0.5 * sr) else np.pad(wav, (0, int(0.5 * sr) - len(wav)))
    try:
        l = meter.integrated_loudness(x)
    except Exception:
        l = -30.0
    if not np.isfinite(l):
        l = -30.0
    out = wav * (10 ** ((TARGET_LUFS - l) / 20))
    pk = np.abs(out).max() if len(out) else 0
    lim = 10 ** (PEAK_DB / 20)
    if pk > lim:   # soft-knee limiter on the few peaks rather than turning the whole line down
        out = np.where(np.abs(out) > lim * 0.8, np.sign(out) * (lim * 0.8 + (lim * 0.2) * np.tanh((np.abs(out) - lim * 0.8) / (lim * 0.2))), out)
    return out.astype(np.float32), l


def radio_band(wav, sr):
    from scipy.signal import butter, sosfilt
    sos = butter(2, [250, 4500], btype="band", fs=sr, output="sos")
    y = sosfilt(sos, wav)
    y = np.tanh(y * 1.5) / np.tanh(1.5)
    return y.astype(np.float32)


def write_ogg(wav, sr, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    pcm = (np.clip(wav, -1, 1) * 32767).astype("<i2").tobytes()
    tmp = path + ".tmp.ogg"
    cmd = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(sr), "-ac", "1", "-i", "-",
           "-ar", str(SR_OUT), "-ac", "1", "-c:a", "libvorbis", "-q:a", OGG_Q, "-map_metadata", "-1", tmp]
    subprocess.run(cmd, input=pcm, check=True, creationflags=0x00004000 if os.name == "nt" else 0)
    os.replace(tmp, path)


# ---------------------------------------------------------------- models
class Models:
    def __init__(self):
        import torch
        torch.set_num_threads(4)
        if torch.cuda.is_available():               # out-of-memory error rather than spilling into shared RAM
            torch.cuda.set_per_process_memory_fraction(0.8)
        self.torch = torch
        self.tts = None
        self.tts_name = None
        self.asr = None
        self.spk_cache = {}

    def load_tts(self, name):
        if self.tts_name == name:
            return self.tts
        self.unload_tts()
        from qwen_tts import Qwen3TTSModel
        log("loading " + name)
        self.tts = Qwen3TTSModel.from_pretrained(name, device_map="cuda:0", dtype=self.torch.bfloat16, attn_implementation="sdpa")
        self.tts_name = name
        return self.tts

    def unload_tts(self):
        if self.tts is not None:
            del self.tts
            self.tts = None
            self.tts_name = None
            gc.collect()
            self.torch.cuda.empty_cache()

    def load_asr(self):
        if self.asr is None:
            from faster_whisper import WhisperModel
            log("loading faster-whisper " + ASR_MODEL)
            self.asr = WhisperModel(ASR_MODEL, device="cuda", compute_type="int8_float16", cpu_threads=2)
        return self.asr

    def transcribe(self, wav, sr, lang):
        import librosa
        x = librosa.resample(wav.astype(np.float32), orig_sr=sr, target_sr=16000) if sr != 16000 else wav.astype(np.float32)
        segs, _ = self.load_asr().transcribe(x, language=lang, beam_size=3, vad_filter=False, condition_on_previous_text=False,
                                             without_timestamps=True)
        return " ".join(s.text.strip() for s in segs).strip()

    def speaker_emb(self, wav, sr):
        """x-vector from the Base model's own speaker encoder (any loaded Qwen3-TTS model works)."""
        import librosa
        m = self.load_tts(BASE_MODEL)
        x = librosa.resample(wav.astype(np.float32), orig_sr=sr, target_sr=24000) if sr != 24000 else wav.astype(np.float32)
        with self.torch.inference_mode():
            e = m.model.extract_speaker_embedding(audio=x, sr=24000)
        e = e.float().cpu().numpy().reshape(-1)
        return e / (np.linalg.norm(e) + 1e-9)


# ---------------------------------------------------------------- state
def load_json(p, default):
    if os.path.exists(p):
        with open(p, encoding="utf-8") as f:
            return json.load(f)
    return default


def save_json(p, obj):
    tmp = p + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, indent=1, sort_keys=True)
    os.replace(tmp, p)


# ---------------------------------------------------------------- references (designed voices)
def ref_key(voice, delivery, lang="en"):
    """Reference takes per language: English "<voice>_<delivery>", French "<voice>_<delivery>_fr"."""
    return "%s_%s" % (voice, delivery) if lang == "en" else "%s_%s_%s" % (voice, delivery, lang)


def ref_path(voice, delivery, lang="en"):
    return os.path.join(REFS, ref_key(voice, delivery, lang) + ".flac")


def ref_text(cast, voice, delivery, lang):
    v = cast["voices"][voice]
    return v["ref"][delivery] if lang == "en" else v["ref_" + lang][delivery]


def ref_settings(cast, voice, delivery, lang="en"):
    v = cast["voices"][voice]
    if lang == "en":
        return {"design": v["design"], "how": cast["deliveries"][delivery], "ref": v["ref"][delivery], "seed": v.get("seed", 0)}
    # a native speaker of the line's language: cloning the English take would carry its English accent
    return {"design": v.get("design_" + lang, v["design"]), "how": cast["deliveries"][delivery],
            "accent": cast["accent"][lang], "ref": v["ref_" + lang][delivery], "seed": v.get("seed", 0), "lang": lang}


def design_refs(models, cast, state, only=None, force=False, langs=("en",)):
    """One designed take per voice and delivery. loud / soft takes must still sound like the same
    character as the neutral one (speaker similarity), else that delivery falls back to neutral."""
    import soundfile as sf
    refs_state = state.setdefault("refs", {})
    os.makedirs(REFS, exist_ok=True)
    todo = []
    for lang in langs:
        for voice in cast["voices"]:
            if only and voice not in only:
                continue
            for d in ("neutral", "loud", "soft"):
                rs = ref_settings(cast, voice, d, lang)
                h = sha(GEN_VERSION, json.dumps(rs, sort_keys=True))
                cur = refs_state.get(ref_key(voice, d, lang), {})
                if force or cur.get("hash") != h or not os.path.exists(ref_path(voice, d, lang)):
                    todo.append((voice, d, rs, h, lang))
    if not todo:
        return
    tts = models.load_tts(DESIGN_MODEL)
    for voice, d, rs, h, lang in todo:
        best = None
        instruct = " ".join(x for x in (rs["design"], rs["how"], rs.get("accent", "")) if x)
        for t in range(6):
            models.torch.manual_seed(rs["seed"] + 7919 * t)
            wavs, sr = tts.generate_voice_design(text=rs["ref"], language=LANG_NAME[lang],
                                                 instruct=instruct, max_new_tokens=600)
            w = trim(np.asarray(wavs[0], dtype=np.float32), sr)
            dur = len(w) / sr
            hyp = models.transcribe(w, sr, lang)
            sim = text_similarity(rs["ref"], hyp, lang)
            ok = sim >= 0.85 and 2.0 < dur < 16.0
            score = sim - (0 if 2.0 < dur < 16.0 else 1)
            if best is None or score > best[0]:
                best = (score, w, sr, sim, dur, t)
            if ok:
                break
        score, w, sr, sim, dur, t = best
        sf.write(ref_path(voice, d, lang), w, sr, format="FLAC")
        refs_state[ref_key(voice, d, lang)] = {"hash": h, "asr": round(sim, 3), "dur": round(dur, 2), "try": t}
        log("ref %-10s %-7s %s asr %.2f  %.1fs  try %d" % (voice, d, lang, sim, dur, t))
        save_json(STATE, state)
        watchdog()
    models.unload_tts()


def ref_consistency(models, cast, state, only=None, langs=("en",)):
    """Speaker similarity of the loud / soft takes to the neutral take; too far -> use neutral.
    Per language: a French line is judged against the French cast."""
    import soundfile as sf
    refs_state = state.setdefault("refs", {})
    for lang in langs:
        cache = models.spk_cache.setdefault(lang, {})
        for voice in cast["voices"]:              # every designed voice: the line check compares against all
            if os.path.exists(ref_path(voice, "neutral", lang)):
                w0, sr0 = sf.read(ref_path(voice, "neutral", lang), dtype="float32")
                cache[voice] = models.speaker_emb(w0, sr0)
        for voice in cast["voices"]:
            if only and voice not in only:
                continue
            _ref_consistency_voice(models, refs_state, cache, voice, lang)
    save_json(STATE, state)


def _ref_consistency_voice(models, refs_state, cache, voice, lang):
    import soundfile as sf
    e0 = cache[voice]
    for d in ("loud", "soft"):
        w, sr = sf.read(ref_path(voice, d, lang), dtype="float32")
        x = models.speaker_emb(w, sr)
        s = float(np.dot(e0, x))
        other = max([float(np.dot(o, x)) for v, o in cache.items() if v != voice] or [0.0])
        st = refs_state[ref_key(voice, d, lang)]
        st["spk"] = round(s, 3)
        st["spk_margin"] = round(s - other, 3)
        # the loud / soft take must still be recognisably this character, else lines use the neutral take
        st["use"] = d if s >= SPK_PASS and s - other >= 0.0 else "neutral"


def clone_prompts(models, cast, state, only=None, langs=("en",)):
    import soundfile as sf
    tts = models.load_tts(BASE_MODEL)
    out = {}
    for lang in langs:
        for voice in cast["voices"]:
            if only and voice not in only:
                continue
            for d in ("neutral", "loud", "soft"):
                use = state["refs"][ref_key(voice, d, lang)].get("use", d) if d != "neutral" else d
                w, sr = sf.read(ref_path(voice, use, lang), dtype="float32")
                out[(voice, d, lang)] = tts.create_voice_clone_prompt(ref_audio=(w, sr), ref_text=ref_text(cast, voice, use, lang))
    return out


# ---------------------------------------------------------------- lines
def line_hash(it, lang, cast, state):
    v = it["voice"]
    d = it.get("delivery", "neutral")
    use = state["refs"][ref_key(v, d, lang)].get("use", d) if d != "neutral" else d
    # an override "seed_fr": n (or "seed_en") re-rolls one language's take of a line; absent, the hash is unchanged
    reroll = [it["seed_" + lang]] if it.get("seed_" + lang) else []
    return sha(GEN_VERSION, it["say_" + lang], lang, v, d, state["refs"][ref_key(v, use, lang)]["hash"],
               bool(it.get("radio") or it.get("radio_fx") or cast["voices"][v].get("radio", False)), cast["voices"][v].get("speed", 1.0),
               *reroll)


def qa(models, it, lang, wav, sr):
    text = it["say_" + lang]
    w = trim(wav, sr)
    dur = len(w) / sr
    n = len(re.sub(r"[^\w]", "", text))
    res = {"dur": round(dur, 2)}
    faults = []
    if dur < 0.25:
        faults.append("silent")
    lo, hi = n / 30.0, n / 6.0 + 2.5          # absurdly fast / slow (stalls, babble loops)
    if dur and (dur < lo * 0.8 or dur > hi):
        faults.append("duration")
    if len(w) and np.mean(np.abs(wav) > 0.995) > 0.002:
        faults.append("clipping")
    hyp = models.transcribe(w, sr, lang) if len(w) else ""
    sim = text_similarity(text, hyp, lang)
    res["asr"] = round(sim, 3)
    res["heard"] = hyp
    if sim < ASR_PASS:
        faults.append("asr")
    cache = models.spk_cache.get(lang, {})
    e = cache.get(it["voice"])
    if e is not None and len(w) > sr * 0.5:
        # the encoder's raw cosine is high for any two voices (~0.93), so judge it relatively: the take
        # must sound more like its own character than like any other character in the cast
        x = models.speaker_emb(w, sr)
        s = float(np.dot(e, x))
        other = max([float(np.dot(o, x)) for v, o in cache.items() if v != it["voice"]] or [0.0])
        res["spk"] = round(s, 3)
        res["spk_margin"] = round(s - other, 3)
        if s - other < SPK_MARGIN:
            faults.append("voice")
    res["faults"] = faults
    score = sim + 3.0 * res.get("spk_margin", 0.0) - 0.5 * len([f for f in faults if f not in ("asr",)])
    return w, res, score


def finish(w, sr, it, cast, path):
    v = cast["voices"][it["voice"]]
    sp = float(v.get("speed", 1.0))
    if abs(sp - 1.0) > 0.01:
        import librosa
        w = librosa.effects.time_stretch(w, rate=sp)
    if it.get("radio") or it.get("radio_fx") or v.get("radio", False):
        w = radio_band(w, sr)
    w, lufs = loudness(w, sr)
    write_ogg(w, sr, path)
    return len(w) / sr


def run(args):
    be_nice()
    script = load_json(SCRIPT, {})["lines"]
    cast = load_json(CAST, {})
    state = load_json(STATE, {})
    clips = state.setdefault("clips", {})
    only = set(args.voice.split(",")) if args.voice else None
    keys = set(args.keys.split(",")) if args.keys else None
    langs = args.lang.split(",")
    if args.report:
        return report(script, state, langs)
    missing = sorted({it["voice"] for it in script} - set(cast["voices"]))
    if missing:
        log("ERROR: voices missing from cast.json: " + ", ".join(missing))
        sys.exit(2)
    models = Models()
    design_refs(models, cast, state, only, force=args.redesign, langs=langs)
    ref_consistency(models, cast, state, only, langs=langs)
    if args.refs_only:
        report(script, state, langs)
        return
    prompts = clone_prompts(models, cast, state, only, langs=langs)
    models.load_asr()

    work = []
    for it in script:
        if it.get("silent") or (only and it["voice"] not in only) or (keys and it["key"] not in keys):
            continue
        for lang in langs:
            ck = "%s/%s" % (lang, it["key"])
            path = os.path.join(VOICE_DIR, lang, it["key"] + ".ogg")
            h = line_hash(it, lang, cast, state)
            cur = clips.get(ck, {})
            if cur.get("hash") == h and (os.path.exists(path) or (cur.get("status") == "failed" and not args.retry_failed)):
                continue
            work.append((it, lang, ck, path, h))
    if args.limit:
        work = work[: args.limit]
    # same voice + delivery + language next to each other: the first take is generated in batches
    work.sort(key=lambda w: (w[1], w[0]["voice"], w[0].get("delivery", "neutral")))
    log("%d clips to generate (%s), batch %d" % (len(work), ",".join(langs), args.batch))
    t_start = time.time()
    tts = models.tts

    def take(items, lang, d, t):
        """One take for each item (a batch shares voice, delivery and language)."""
        texts = [it["say_" + lang] for it, *_ in items]
        models.torch.manual_seed(int(items[0][3][:6], 16) + 1009 * t)
        temp = 0.8 if t < 2 else 0.65             # calmer sampling on later retries
        max_tok = int(12.5 * (max(len(x) for x in texts) / 7.0 + 5.0))
        prompt = prompts[(items[0][0]["voice"], d, lang)]
        wavs, sr = tts.generate_voice_clone(text=texts, language=[LANG_NAME[lang]] * len(texts),
                                            voice_clone_prompt=prompt * len(texts),
                                            max_new_tokens=max_tok, temperature=temp, subtalker_temperature=temp)
        return [np.asarray(w, dtype=np.float32) for w in wavs], sr

    n = 0
    i = 0
    while i < len(work):
        it0, lang = work[i][0], work[i][1]
        d = it0.get("delivery", "neutral")
        chunk = []
        chars = 0
        while i < len(work) and len(chunk) < args.batch and work[i][1] == lang and work[i][0]["voice"] == it0["voice"] \
                and work[i][0].get("delivery", "neutral") == d \
                and (not chunk or chars + len(work[i][0]["say_" + lang]) <= BATCH_CHARS):
            chunk.append((work[i][0], work[i][2], work[i][3], work[i][4]))
            chars += len(work[i][0]["say_" + lang])
            i += 1
        t0 = time.time()
        try:
            wavs, sr = take(chunk, lang, d, 0)
        except models.torch.cuda.OutOfMemoryError:
            log("out of GPU memory on a batch of %d: one at a time" % len(chunk))
            models.torch.cuda.empty_cache()
            wavs = []
            for c in chunk:
                ws, sr = take([c], lang, d, 0)
                wavs.append(ws[0])
        for (it, ck, path, h), wav in zip(chunk, wavs):
            n += 1
            w, res, score = qa(models, it, lang, wav, sr)
            res["try"] = 0
            best = (score, w, sr, res)
            t = 1
            while best[3]["faults"] and t < MAX_TRIES:
                ws, sr2 = take([(it, ck, path, h)], lang, d, t)
                w2, res2, score2 = qa(models, it, lang, ws[0], sr2)
                res2["try"] = t
                if score2 > best[0]:
                    best = (score2, w2, sr2, res2)
                t += 1
            score, w, sr_b, res = best
            hard = [f for f in res["faults"] if f in ("silent", "duration", "clipping")]
            ship = res["asr"] >= ASR_SHIP and not hard
            entry = {"hash": h, "voice": it["voice"], "delivery": d, **{k: res[k] for k in res if k != "heard"}}
            if res["faults"]:
                entry["heard"] = res["heard"]
            if ship:
                entry["sec"] = round(finish(w, sr_b, it, cast, path), 2)
                entry["kb"] = round(os.path.getsize(path) / 1024, 1)
                entry["status"] = "ok" if not res["faults"] else "flagged"
            else:
                entry["status"] = "failed"
                if os.path.exists(path):
                    os.remove(path)
            clips[ck] = entry
            rss, vram = watchdog()
            if n % 25 == 0 or entry["status"] != "ok":
                el = time.time() - t_start
                log("%d/%d %s %-9s %-7s asr %.2f spk %s try %d %s | %.1fs/clip, eta %.0f min, rss %.0f MB, vram %.0f MB" % (
                    n, len(work), ck, it["voice"], entry["status"], res["asr"], res.get("spk", "-"), res["try"],
                    ",".join(res["faults"]), el / n, el / n * (len(work) - n) / 60, rss, vram))
        save_json(STATE, state)
        gc.collect()
        models.torch.cuda.empty_cache()             # give the cached blocks back (the game shares this GPU)
        if game_running():
            time.sleep(min((time.time() - t0) * 0.3, 10.0))   # leave the GPU to the game for a moment
    save_json(STATE, state)
    cleanup(script, state, langs)
    models.unload_tts()
    report(script, state, langs)


def cleanup(script, state, langs):
    keys = {it["key"] for it in script}
    for lang in langs:
        d = os.path.join(VOICE_DIR, lang)
        if not os.path.isdir(d):
            continue
        for f in os.listdir(d):
            if f.endswith(".ogg") and f[:-4] not in keys:
                os.remove(os.path.join(d, f))
                imp = os.path.join(d, f + ".import")
                if os.path.exists(imp):
                    os.remove(imp)
                state["clips"].pop("%s/%s" % (lang, f[:-4]), None)
    save_json(STATE, state)


def report(script, state, langs):
    clips = state.get("clips", {})
    say = {"%s/%s" % (lang, it["key"]): it["say_" + lang] for it in script for lang in ("en", "fr")}
    for ck, c in clips.items():                   # re-judge stored takes with the current thresholds and text check
        if c.get("status") == "flagged" and c.get("heard") is not None and ck in say:
            c["asr"] = round(text_similarity(say[ck], c["heard"], ck.split("/")[0]), 3)
        if c.get("status") == "flagged" and "faults" in c:
            f = [x for x in c["faults"] if not (x == "voice" and c.get("spk_margin", 0) >= SPK_MARGIN)
                 and not (x == "asr" and c.get("asr", 0) >= ASR_PASS)]
            if not f:
                c["status"] = "ok"
                c.pop("heard", None)
            c["faults"] = f
    out = {}
    for lang in langs:
        want = [it for it in script if not it.get("silent")]
        st = [clips.get("%s/%s" % (lang, it["key"]), {}) for it in want]
        size = 0
        d = os.path.join(VOICE_DIR, lang)
        if os.path.isdir(d):
            size = sum(os.path.getsize(os.path.join(d, f)) for f in os.listdir(d) if f.endswith(".ogg"))
        out[lang] = {
            "lines": len(want),
            "ok": sum(1 for s in st if s.get("status") == "ok"),
            "flagged": sum(1 for s in st if s.get("status") == "flagged"),
            "failed": sum(1 for s in st if s.get("status") == "failed"),
            "missing": sum(1 for s in st if not s),
            "seconds": round(sum(s.get("sec", 0) for s in st), 1),
            "mb": round(size / 2**20, 2),
        }
    print(json.dumps(out, indent=1))
    save_json(os.path.join(HERE, "report.json"), out)
    save_json(STATE, state)
    return out


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--lang", default="en,fr")
    ap.add_argument("--voice", default="")
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--refs-only", action="store_true")
    ap.add_argument("--redesign", action="store_true", help="re-roll every reference take")
    ap.add_argument("--report", action="store_true")
    ap.add_argument("--keys", default="", help="only these line keys (comma separated), e.g. to make a sample")
    ap.add_argument("--retry-failed", action="store_true", help="also redo clips that failed QA with unchanged settings")
    ap.add_argument("--batch", type=int, default=6, help="first takes generated together (same voice / delivery / language)")
    run(ap.parse_args())
