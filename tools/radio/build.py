"""Build the in-vehicle radio: designed DJ voices, every spoken line (EN + FR), mixed segments, music, game data.

    PY=C:/wamp64/www/toybox-voice/tools/voice/.venv/Scripts/python.exe
    $PY tools/radio/build.py voices          # design one reference take per voice and language (GPU)
    $PY tools/radio/build.py lines           # speak every line with the designed voices + QA (GPU, resumable)
    $PY tools/radio/build.py music           # songs / jingles -> assets/radio/music (needs the composed mp3s)
    $PY tools/radio/build.py mix             # segments (speech over beds) -> assets/radio/<lang>, radio_data.gd
    $PY tools/radio/build.py all             # the four above in order
    $PY tools/radio/build.py report          # sizes, durations, QA summary
    $PY tools/radio/build.py showcase        # ~2 min MP3 hopping across the stations (EN, then a French part)

Inputs : tools/radio/stations.py (voices, scripts, music prompts), composed mp3s in MUSIC_SRC (music-composer
         MCP output, file names "radio_<music id>[_v1].mp3"), tools/radio/takes.json (which take of each piece).
Outputs: tools/radio/refs/<voice>_<lang>.flac   designed reference takes (committed: they ARE the voices)
         tools/radio/state.json                 per line: settings hash + QA (committed)
         tools/radio/out/lines/<lang>/<key>.wav  spoken lines (ignored cache; `lines` rebuilds what's missing)
         assets/radio/music/<id>.ogg             songs and jingles, stereo (shared by both languages)
         assets/radio/<lang>/<segment>.ogg       DJ links, IDs, ads, calls, news: mono, speech over a bed
         assets/radio/static.ogg                 tuning noise between stations
         src/core/radio_data.gd                  generated table the game reads (lengths per language)

Same model and checks as the story voices (docs/VOICE.md): Qwen3-TTS 1.7B VoiceDesign designs each voice from a
written description, Base speaks each line by cloning that designed take; faster-whisper large-v3 checks the
words, and for French also that the language heard is French (language id, P(fr)). French voices are designed in
French with a native-speaker instruction; English takes are never used for French lines.
Kind to the PC: below-normal priority, RAM / VRAM watchdog (stops cleanly, rerun resumes), pauses while the game runs.
"""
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

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
import stations as ST  # noqa: E402

REFS = os.path.join(HERE, "refs")
OUT = os.path.join(HERE, "out")
STATE = os.path.join(HERE, "state.json")
TAKES = os.path.join(HERE, "takes.json")
ASSETS = os.path.join(ROOT, "assets", "radio")
DATA_GD = os.path.join(ROOT, "src", "core", "radio_data.gd")
MUSIC_SRC = os.environ.get("RADIO_MUSIC_SRC", "G:/Mon Drive/Reels/music")
GEN_VERSION = 1

DESIGN_MODEL = "Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign"
BASE_MODEL = "Qwen/Qwen3-TTS-12Hz-1.7B-Base"
ASR_MODEL = "large-v3"
LANG_NAME = {"en": "English", "fr": "French"}
LANGS = ("en", "fr")

ASR_PASS = 0.82
ASR_SHIP = 0.62
FR_PASS = 0.90           # P(fr) from whisper language id (language=None) for every French take
MAX_TRIES = 4
BATCH = 6
BATCH_CHARS = 420
MAX_RSS_MB = 14000
MAX_VRAM_MB = 10500
GAME_PROCS = ("toyboxtakeover", "godot")

SR_SEG = 32000           # segments: mono 32 kHz (speech + a music bed)
SR_MUSIC = 44100         # songs / jingles: stereo 44.1 kHz
Q_SEG = "1"              # libvorbis quality (mono 32 kHz q1 ~ 45 kbps)
Q_MUSIC = "0"            # stereo 44.1 kHz q0 ~ 64 kbps: "radio quality" (budget, docs/RADIO.md)
LUFS = -17.0             # everything on the radio sits at one loudness (the Radio bus does the rest)
BED_UNDER_DB = -17.0     # bed level under speech, relative to the bed at full loudness
BED_HEAD_DB = -7.0       # bed level during the short intro before the first word
HEAD_S, TAIL_S = 1.1, 1.6
GAP = {"call": 0.32, "ad": 0.28}   # pause between lines (else 0.38)

NOISE = re.compile(r"\b(k+s+h+\w*|mmm+|hmm+|shh+|chut+|ah+|oh+|uh+|um+|euh+|hein|ha|ho)\b")


# ---------------------------------------------------------------- process hygiene
def be_nice():
    if os.name == "nt":
        ctypes.windll.kernel32.SetPriorityClass(ctypes.windll.kernel32.GetCurrentProcess(), 0x00004000)


def log(msg):
    os.makedirs(OUT, exist_ok=True)
    line = time.strftime("%H:%M:%S ") + msg
    print(line, flush=True)
    with open(os.path.join(OUT, "build.log"), "a", encoding="utf-8") as f:
        f.write(line + "\n")


def watchdog(torch=None):
    import psutil
    rss = psutil.Process().memory_info().rss / 2**20
    vram = torch.cuda.memory_reserved() / 2**20 if torch is not None and torch.cuda.is_available() else 0
    if rss > MAX_RSS_MB or vram > MAX_VRAM_MB:
        log("WATCHDOG: rss %.0f MB, vram %.0f MB over the limit: stopping (state saved, rerun to resume)" % (rss, vram))
        sys.exit(3)
    return rss, vram


def game_running():
    import psutil
    for p in psutil.process_iter(["name"]):
        if any(g in (p.info.get("name") or "").lower() for g in GAME_PROCS):
            return True
    return False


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


def md5(*parts):
    return hashlib.md5("\x1f".join(str(p) for p in parts).encode("utf-8")).hexdigest()


# ---------------------------------------------------------------- text check
def spell_numbers(s, lang):
    s = s.replace("%", " percent " if lang == "en" else " pour cent ")
    try:
        from num2words import num2words
    except ImportError:
        return s

    def one(m):
        n = int(m.group(0))
        if lang == "en" and 1100 <= n <= 2099:
            return " %s " % num2words(n, lang="en", to="year")
        return " %s " % num2words(n, lang=lang)
    s = re.sub(r"(\d+)[.,](\d+)", lambda m: "%s %s %s" % (m.group(1), "point" if lang == "en" else "virgule", m.group(2)), s)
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
    return max(SequenceMatcher(None, a, b).ratio(), SequenceMatcher(None, " ".join(a), " ".join(b)).ratio())


# ---------------------------------------------------------------- audio helpers
def trim(wav, sr, thresh_db=-42.0, pad=0.06):
    if len(wav) == 0:
        return wav
    hop = int(sr * 0.01)
    frames = np.lib.stride_tricks.sliding_window_view(np.pad(wav, (0, hop)), hop)[::hop]
    db = 20 * np.log10(np.sqrt((frames ** 2).mean(axis=1)) + 1e-9)
    on = np.where(db > max(thresh_db, db.max() - 40))[0]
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


def lufs_of(x, sr):
    import pyloudnorm as pyln
    m = pyln.Meter(sr, block_size=0.4)
    y = x if len(x) >= int(0.5 * sr) else np.pad(x, [(0, int(0.5 * sr) - len(x))] + [(0, 0)] * (x.ndim - 1))
    try:
        v = m.integrated_loudness(y)
    except Exception:
        v = -30.0
    return v if np.isfinite(v) else -30.0


def to_lufs(x, sr, target=LUFS, peak_db=-1.0):
    y = x * (10 ** ((target - lufs_of(x, sr)) / 20))
    lim = 10 ** (peak_db / 20)
    a = np.abs(y)
    knee = lim * 0.8
    return np.where(a > knee, np.sign(y) * (knee + (lim - knee) * np.tanh((a - knee) / (lim - knee))), y).astype(np.float32)


def decode(path, sr, ch):
    """Any audio file -> float32 (n,) or (n, ch) via ffmpeg."""
    cmd = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", str(ch), "-ar", str(sr), "-"]
    raw = subprocess.run(cmd, capture_output=True, check=True, creationflags=0x00004000 if os.name == "nt" else 0).stdout
    x = np.frombuffer(raw, dtype="<f4").copy()
    return x.reshape(-1, ch) if ch > 1 else x


def write_ogg(x, sr, path, q):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    ch = 1 if x.ndim == 1 else x.shape[1]
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    tmp = path + ".tmp.ogg"
    cmd = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(sr), "-ac", str(ch), "-i", "-",
           "-c:a", "libvorbis", "-q:a", q, "-map_metadata", "-1", tmp]
    subprocess.run(cmd, input=pcm, check=True, creationflags=0x00004000 if os.name == "nt" else 0)
    os.replace(tmp, path)


def resample(x, sr_in, sr_out):
    if sr_in == sr_out:
        return x.astype(np.float32)
    import librosa
    return librosa.resample(x.astype(np.float32), orig_sr=sr_in, target_sr=sr_out)


# ---------------------------------------------------------------- models
class Models:
    def __init__(self):
        import torch
        torch.set_num_threads(4)
        if torch.cuda.is_available():
            torch.cuda.set_per_process_memory_fraction(0.8)
        self.torch = torch
        self.tts = None
        self.tts_name = None
        self.asr = None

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

    def hear(self, wav, sr, lang):
        """(transcript in `lang`, P(lang) from language id with language=None)."""
        x = resample(wav, sr, 16000)
        asr = self.load_asr()
        segs, _ = asr.transcribe(x, language=lang, beam_size=3, vad_filter=False, condition_on_previous_text=False,
                                 without_timestamps=True)
        text = " ".join(s.text.strip() for s in segs).strip()
        _, info = asr.transcribe(x, language=None, beam_size=1, vad_filter=False, without_timestamps=True)  # language id runs up front
        probs = dict(info.all_language_probs or [])
        return text, float(probs.get(lang, info.language_probability if info.language == lang else 0.0))


# ---------------------------------------------------------------- 1. voices
def ref_path(voice, lang):
    return os.path.join(REFS, "%s_%s.flac" % (voice, lang))


def ref_text(voice, lang):
    v = ST.VOICES[voice]
    return v["ref"] if lang == "en" else v["ref_fr"]


def ref_hash(voice, lang):
    v = ST.VOICES[voice]
    return md5(GEN_VERSION, v["design"], ref_text(voice, lang), v["seed"], ST.ACCENT_FR if lang == "fr" else "")[:16]


def design_voices(models, state, only=None, force=False):
    import soundfile as sf
    rs = state.setdefault("refs", {})
    os.makedirs(REFS, exist_ok=True)
    todo = [(v, l) for v in ST.VOICES for l in LANGS if (not only or v in only)
            and (force or rs.get("%s_%s" % (v, l), {}).get("hash") != ref_hash(v, l) or not os.path.exists(ref_path(v, l)))]
    if not todo:
        return
    tts = models.load_tts(DESIGN_MODEL)
    for voice, lang in todo:
        v = ST.VOICES[voice]
        instruct = v["design"] + (" " + ST.ACCENT_FR if lang == "fr" else "")
        text = ref_text(voice, lang)
        best = None
        for t in range(6):
            models.torch.manual_seed(v["seed"] + 7919 * t)
            wavs, sr = tts.generate_voice_design(text=text, language=LANG_NAME[lang], instruct=instruct, max_new_tokens=700)
            w = trim(np.asarray(wavs[0], dtype=np.float32), sr)
            dur = len(w) / sr
            heard, p = models.hear(w, sr, lang)
            sim = text_similarity(text, heard, lang)
            ok = sim >= 0.85 and 2.0 < dur < 18.0 and (lang == "en" or p >= 0.97)
            score = sim + (p if lang == "fr" else 0) - (0 if 2.0 < dur < 18.0 else 1)
            if best is None or score > best[0]:
                best = (score, w, sr, sim, dur, t, p)
            if ok:
                break
        score, w, sr, sim, dur, t, p = best
        sf.write(ref_path(voice, lang), w, sr, format="FLAC")
        rs["%s_%s" % (voice, lang)] = {"hash": ref_hash(voice, lang), "asr": round(sim, 3), "dur": round(dur, 2), "try": t, "p_lang": round(p, 3)}
        log("ref %-12s %s asr %.2f p(%s) %.3f %.1fs try %d" % (voice, lang, sim, lang, p, dur, t))
        save_json(STATE, state)
        watchdog(models.torch)
    models.unload_tts()


# ---------------------------------------------------------------- 2. lines
def all_lines():
    """Unique (voice, en, fr) lines with a stable key."""
    out = {}
    for seg in ST.SEGMENTS:
        for voice, en, fr in seg["lines"]:
            k = md5(voice, en)[:12]
            out[k] = {"key": k, "voice": voice, "en": en, "fr": fr, "kind": seg["kind"]}
    return out


def line_hash(it, lang, state):
    return md5(GEN_VERSION, it[lang], lang, it["voice"], state["refs"]["%s_%s" % (it["voice"], lang)]["hash"])[:16]


def line_wav(lang, key):
    return os.path.join(OUT, "lines", lang, key + ".wav")


def qa(models, text, lang, wav, sr):
    w = trim(wav, sr)
    dur = len(w) / sr
    n = len(re.sub(r"[^\w]", "", text))
    faults = []
    if dur < 0.25:
        faults.append("silent")
    if dur and (dur < n / 30.0 * 0.8 or dur > n / 6.0 + 2.5):
        faults.append("duration")
    if len(w) and np.mean(np.abs(wav) > 0.995) > 0.002:
        faults.append("clipping")
    heard, p = models.hear(w, sr, lang) if len(w) else ("", 0.0)
    sim = text_similarity(text, heard, lang)
    if sim < ASR_PASS:
        faults.append("asr")
    if lang == "fr" and p < FR_PASS:
        faults.append("accent")
    res = {"dur": round(dur, 2), "asr": round(sim, 3), "p_lang": round(p, 3), "faults": faults, "heard": heard}
    score = sim + (0.5 * p if lang == "fr" else 0) - 0.5 * len([f for f in faults if f != "asr"])
    return w, res, score


def speak_lines(models, state, langs=LANGS, only=None, limit=0):
    import soundfile as sf
    lines = all_lines()
    clips = state.setdefault("lines", {})
    work = []
    for it in lines.values():
        if only and it["voice"] not in only:
            continue
        for lang in langs:
            ck = "%s/%s" % (lang, it["key"])
            h = line_hash(it, lang, state)
            cur = clips.get(ck, {})
            if cur.get("hash") == h and os.path.exists(line_wav(lang, it["key"])):
                continue
            if cur.get("hash") == h and cur.get("status") == "failed":
                continue
            work.append((it, lang, ck, h))
    if limit:
        work = work[:limit]
    work.sort(key=lambda w: (w[1], w[0]["voice"]))
    log("%d lines to speak" % len(work))
    if not work:
        return
    tts = models.load_tts(BASE_MODEL)
    prompts = {}
    for it, lang, _, _ in work:
        pk = (it["voice"], lang)
        if pk not in prompts:
            w, sr = sf.read(ref_path(*pk), dtype="float32")
            prompts[pk] = tts.create_voice_clone_prompt(ref_audio=(w, sr), ref_text=ref_text(*pk))
    models.load_asr()

    def take(items, lang, t):
        texts = [x[0][lang] for x in items]
        models.torch.manual_seed(int(items[0][3][:6], 16) + 1009 * t)
        temp = 0.8 if t < 2 else 0.65
        max_tok = int(12.5 * (max(len(x) for x in texts) / 7.0 + 5.0))
        wavs, sr = tts.generate_voice_clone(text=texts, language=[LANG_NAME[lang]] * len(texts),
                                            voice_clone_prompt=prompts[(items[0][0]["voice"], lang)] * len(texts),
                                            max_new_tokens=max_tok, temperature=temp, subtalker_temperature=temp)
        return [np.asarray(w, dtype=np.float32) for w in wavs], sr

    i = 0
    n = 0
    t_start = time.time()
    while i < len(work):
        it0, lang = work[i][0], work[i][1]
        chunk, chars = [], 0
        while i < len(work) and len(chunk) < BATCH and work[i][1] == lang and work[i][0]["voice"] == it0["voice"] \
                and (not chunk or chars + len(work[i][0][lang]) <= BATCH_CHARS):
            chunk.append(work[i])
            chars += len(work[i][0][lang])
            i += 1
        t0 = time.time()
        try:
            wavs, sr = take(chunk, lang, 0)
        except models.torch.cuda.OutOfMemoryError:
            models.torch.cuda.empty_cache()
            wavs = []
            for c in chunk:
                ws, sr = take([c], lang, 0)
                wavs.append(ws[0])
        for (it, lang_, ck, h), wav in zip(chunk, wavs):
            n += 1
            w, res, score = qa(models, it[lang], lang, wav, sr)
            res["try"] = 0
            best = (score, w, sr, res)
            t = 1
            while best[3]["faults"] and t < MAX_TRIES:
                ws, sr2 = take([(it, lang, ck, h)], lang, t)
                w2, res2, s2 = qa(models, it[lang], lang, ws[0], sr2)
                res2["try"] = t
                if s2 > best[0]:
                    best = (s2, w2, sr2, res2)
                t += 1
            _, w, srb, res = best
            hard = [f for f in res["faults"] if f in ("silent", "duration", "clipping")]
            ship = res["asr"] >= ASR_SHIP and not hard
            entry = {"hash": h, "voice": it["voice"], **{k: v for k, v in res.items() if k != "heard"}}
            if res["faults"]:
                entry["heard"] = res["heard"]
            if ship:
                os.makedirs(os.path.dirname(line_wav(lang, it["key"])), exist_ok=True)
                sf.write(line_wav(lang, it["key"]), w, srb, subtype="FLOAT")
                entry["status"] = "ok" if not res["faults"] else "flagged"
            else:
                entry["status"] = "failed"
            clips[ck] = entry
            rss, vram = watchdog(models.torch)
            if entry["status"] != "ok" or n % 10 == 0:
                el = time.time() - t_start
                log("%d/%d %s %-12s %-7s asr %.2f p %.2f try %d %s | %.1fs/line eta %.0f min rss %.0f vram %.0f" % (
                    n, len(work), ck, it["voice"], entry["status"], res["asr"], res["p_lang"], res["try"], ",".join(res["faults"]),
                    el / n, el / n * (len(work) - n) / 60, rss, vram))
        save_json(STATE, state)
        gc.collect()
        models.torch.cuda.empty_cache()
        if game_running():
            time.sleep(min((time.time() - t0) * 0.3, 10.0))
    models.unload_tts()


# ---------------------------------------------------------------- 3. music
def music_source(mid):
    """The composed file for a music id: takes.json names it, else radio_<id>.mp3 / _v1.mp3 in MUSIC_SRC."""
    takes = load_json(TAKES, {})
    names = [takes[mid]] if mid in takes else ["radio_%s.mp3" % mid, "radio_%s_v1.mp3" % mid]
    for n in names:
        p = n if os.path.isabs(n) else os.path.join(MUSIC_SRC, n)
        if os.path.exists(p):
            return p
    return None


def fade_tail(x, sr, sec):
    n = min(len(x), int(sec * sr))
    if n > 0:
        env = np.cos(np.linspace(0, np.pi / 2, n)) ** 2
        x[-n:] = x[-n:] * (env[:, None] if x.ndim > 1 else env)
    return x


def build_music(state):
    ms = state.setdefault("music", {})
    for mid, m in ST.MUSIC.items():
        if m["kind"] not in ("song", "jingle"):
            continue
        src = music_source(mid)
        dst = os.path.join(ASSETS, "music", mid + ".ogg")
        if src is None:
            log("music %s: no composed file yet" % mid)
            continue
        h = md5(GEN_VERSION, src, os.path.getsize(src), Q_MUSIC, m.get("cut", ""))[:16]
        if ms.get(mid, {}).get("hash") == h and os.path.exists(dst):
            continue
        x = decode(src, SR_MUSIC, 2)
        mono = x.mean(axis=1)
        t = trim(mono, SR_MUSIC, thresh_db=-50.0, pad=0.02)
        # keep the take's own ending; cap very long takes and fade them
        start = int(np.argmax(np.abs(mono) > 10 ** (-50 / 20)))
        x = x[start:start + len(t)]
        cap = m.get("cut") or (m["dur"] + 8)
        if len(x) > cap * SR_MUSIC:
            x = fade_tail(x[: int(cap * SR_MUSIC)].copy(), SR_MUSIC, 4.0)
        x = fade_tail(x.copy(), SR_MUSIC, 0.25 if m["kind"] == "jingle" else 1.2)
        x = to_lufs(x, SR_MUSIC, LUFS + (1.0 if m["kind"] == "jingle" else 0.0))
        write_ogg(x, SR_MUSIC, dst, Q_MUSIC)
        ms[mid] = {"hash": h, "sec": round(len(x) / SR_MUSIC, 2), "kb": round(os.path.getsize(dst) / 1024, 1), "src": os.path.basename(src)}
        log("music %-22s %.1fs %.0f KB" % (mid, ms[mid]["sec"], ms[mid]["kb"]))
        save_json(STATE, state)


def bed_audio(bed_id, sec, seed):
    """`sec` seconds of a bed (mono, SR_SEG, normalised), from a seed-chosen place; loops if short."""
    src = music_source(bed_id)
    if src is None:
        return None
    x = decode(src, SR_SEG, 1)
    x = trim(x, SR_SEG, thresh_db=-50.0, pad=0.0)
    x = to_lufs(x, SR_SEG)
    need = int(sec * SR_SEG)
    rng = np.random.default_rng(seed)
    if len(x) > need + SR_SEG * 4:
        a = int(rng.integers(0, len(x) - need - SR_SEG * 2))
        return x[a:a + need].copy()
    reps = int(np.ceil(need / max(len(x), 1))) + 1
    return np.tile(x, reps)[:need].copy()


# ---------------------------------------------------------------- 4. mix
def mix_segment(seg, lang, state):
    import soundfile as sf
    parts = []
    for voice, en, fr in seg["lines"]:
        k = md5(voice, en)[:12]
        p = line_wav(lang, k)
        st = state.get("lines", {}).get("%s/%s" % (lang, k), {})
        if not os.path.exists(p) or st.get("status") == "failed":
            return None
        w, sr = sf.read(p, dtype="float32")
        parts.append(to_lufs(resample(w, sr, SR_SEG), SR_SEG))
    gap = np.zeros(int(GAP.get(seg["kind"], 0.38) * SR_SEG), dtype=np.float32)
    speech = parts[0]
    for p in parts[1:]:
        speech = np.concatenate([speech, gap, p])
    head = HEAD_S if seg["bed"] else 0.15
    tail = TAIL_S if seg["bed"] else 0.25
    n = int((head + tail) * SR_SEG) + len(speech)
    out = np.zeros(n, dtype=np.float32)
    h0 = int(head * SR_SEG)
    out[h0:h0 + len(speech)] += speech
    if seg["bed"]:
        bed = bed_audio(seg["bed"], n / SR_SEG, int(md5(seg["id"], lang)[:6], 16))
        if bed is not None:
            bed = np.pad(bed, (0, max(0, n - len(bed))))[:n]
            # gain envelope: head level, duck under the speech (0.25 s ramps), back up a little for the tail, fade out
            t = np.arange(n) / SR_SEG
            under, up = 10 ** (BED_UNDER_DB / 20), 10 ** (BED_HEAD_DB / 20)
            s0, s1 = head, head + len(speech) / SR_SEG
            g = np.where(t < s0 - 0.25, up, np.where(t < s0, up + (under - up) * (t - (s0 - 0.25)) / 0.25,
                         np.where(t < s1, under, np.minimum(up, under + (up - under) * (t - s1) / 0.4))))
            g = g * np.clip(t / 0.25, 0, 1) * np.clip((n / SR_SEG - t) / (tail * 0.9), 0, 1)
            out += bed[:n] * g.astype(np.float32)
    return to_lufs(out, SR_SEG)


def build_mix(state):
    seg_state = state.setdefault("segments", {})
    lines = state.get("lines", {})
    for seg in ST.SEGMENTS:
        for lang in LANGS:
            hs = [lines.get("%s/%s" % (lang, md5(v, en)[:12]), {}).get("hash", "?") for v, en, fr in seg["lines"]]
            bed_src = music_source(seg["bed"]) if seg["bed"] else ""
            h = md5(GEN_VERSION, *hs, seg["bed"], bed_src, os.path.getsize(bed_src) if bed_src else 0, Q_SEG,
                    BED_UNDER_DB, BED_HEAD_DB, HEAD_S, TAIL_S)[:16]
            dst = os.path.join(ASSETS, lang, seg["id"] + ".ogg")
            ck = "%s/%s" % (lang, seg["id"])
            if seg_state.get(ck, {}).get("hash") == h and os.path.exists(dst):
                continue
            x = mix_segment(seg, lang, state)
            if x is None:
                log("segment %s: lines missing" % ck)
                continue
            write_ogg(x, SR_SEG, dst, Q_SEG)
            seg_state[ck] = {"hash": h, "sec": round(len(x) / SR_SEG, 2), "kb": round(os.path.getsize(dst) / 1024, 1)}
            log("segment %-22s %.1fs %.0f KB%s" % (ck, seg_state[ck]["sec"], seg_state[ck]["kb"], "" if bed_src or not seg["bed"] else " (no bed yet)"))
        save_json(STATE, state)
    make_static()
    write_data(state)


def make_static():
    """Tuning noise between stations: filtered noise with a little whistle sweep, 0.5 s, mono."""
    dst = os.path.join(ASSETS, "static.ogg")
    if os.path.exists(dst):
        return
    from scipy.signal import butter, sosfilt
    sr = 32000
    n = int(0.5 * sr)
    rng = np.random.default_rng(7)
    x = sosfilt(butter(2, [300, 6000], btype="band", fs=sr, output="sos"), rng.standard_normal(n)).astype(np.float32)
    t = np.arange(n) / sr
    x = x * (0.6 + 0.4 * np.sin(2 * np.pi * 23 * t) ** 2)          # crackle flutter
    x += 0.12 * np.sin(2 * np.pi * (1800 - 1400 * t / 0.5) * t)     # whistle sweeping down
    env = np.minimum(1, t / 0.03) * np.minimum(1, (0.5 - t) / 0.08)
    write_ogg(to_lufs(x * env, sr, LUFS - 4.0), sr, dst, "2")


def write_data(state):
    seg_state = state.get("segments", {})
    ms = state.get("music", {})

    def gd(v):
        return json.dumps(v, ensure_ascii=False)
    L = ["## GENERATED by tools/radio/build.py from tools/radio/stations.py. Do not edit by hand. See docs/RADIO.md.",
         "class_name RadioData", "extends RefCounted", "", "const DIR := \"res://assets/radio/\"", ""]
    L.append("## Stations in dial order (1..5).")
    L.append("const STATIONS := [")
    for s in ST.STATIONS:
        L.append("\t{" + ", ".join("%s: %s" % (gd(k), gd(s[k])) for k in ("id", "num", "freq", "name_en", "name_fr", "tag_en", "tag_fr", "dj", "dj_fr", "color", "pattern")) + "},")
    L.append("]")
    L.append("")
    L.append("## Slot patterns the scheduler cycles through (see Radio._pick_next).")
    L.append("const PATTERNS := " + gd(ST.PATTERNS))
    L.append("")
    L.append("## Music (language-neutral): id -> kind, station, title / artist (EN, FR), length in seconds, file under DIR.")
    L.append("const MUSIC := {")
    for mid, m in ST.MUSIC.items():
        if m["kind"] not in ("song", "jingle") or mid not in ms:
            continue
        e = {"kind": m["kind"], "station": m["station"], "len": ms[mid]["sec"], "file": "music/%s.ogg" % mid}
        if m["kind"] == "song":
            e.update({"title": m["title"], "artist": m["artist"], "title_fr": m["title_fr"], "artist_fr": m["artist_fr"]})
        L.append("\t%s: {%s}," % (gd(mid), ", ".join("%s: %s" % (gd(k), gd(v)) for k, v in e.items())))
    L.append("}")
    L.append("")
    L.append("## Spoken segments: id -> kind, stations (empty = every station), song (intros), length per language.")
    L.append("## Files: DIR + <lang>/<id>.ogg. A segment missing in a language has no len_<lang> (the scheduler skips it).")
    L.append("const SEGMENTS := {")
    for seg in ST.SEGMENTS:
        e = {"kind": seg["kind"]}
        st = seg["stations"] if seg["stations"] is not None else ([seg["id"].split("_")[0]] if seg["kind"] != "ad" else [])
        e["stations"] = st
        if seg["song"]:
            e["song"] = seg["song"]
        for lang in LANGS:
            c = seg_state.get("%s/%s" % (lang, seg["id"]))
            if c and os.path.exists(os.path.join(ASSETS, lang, seg["id"] + ".ogg")):
                e["len_" + lang] = c["sec"]
        if not any(k.startswith("len_") for k in e):
            continue
        L.append("\t%s: {%s}," % (gd(seg["id"]), ", ".join("%s: %s" % (gd(k), gd(v)) for k, v in e.items())))
    L.append("}")
    with open(DATA_GD, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(L) + "\n")
    log("wrote " + os.path.relpath(DATA_GD, ROOT))


# ---------------------------------------------------------------- report / showcase
def report(state):
    out = {"segments": {}, "music": {}, "lines": {}}
    for lang in LANGS:
        d = os.path.join(ASSETS, lang)
        files = [f for f in os.listdir(d) if f.endswith(".ogg")] if os.path.isdir(d) else []
        out["segments"][lang] = {"files": len(files), "mb": round(sum(os.path.getsize(os.path.join(d, f)) for f in files) / 2**20, 2),
                                 "min": round(sum(c["sec"] for k, c in state.get("segments", {}).items() if k.startswith(lang + "/")) / 60, 2)}
        ls = [c for k, c in state.get("lines", {}).items() if k.startswith(lang + "/")]
        out["lines"][lang] = {"total": len(ls), "ok": sum(c["status"] == "ok" for c in ls), "flagged": sum(c["status"] == "flagged" for c in ls),
                              "failed": sum(c["status"] == "failed" for c in ls),
                              "min_p_lang": min([c.get("p_lang", 0) for c in ls] or [0]),
                              "mean_p_lang": round(float(np.mean([c.get("p_lang", 0) for c in ls] or [0])), 3)}
    d = os.path.join(ASSETS, "music")
    files = [f for f in os.listdir(d) if f.endswith(".ogg")] if os.path.isdir(d) else []
    out["music"] = {"files": len(files), "mb": round(sum(os.path.getsize(os.path.join(d, f)) for f in files) / 2**20, 2),
                    "min": round(sum(c["sec"] for c in state.get("music", {}).values()) / 60, 2)}
    per = {}
    for s in ST.STATIONS:
        sid = s["id"]
        mus = [m for m, v in ST.MUSIC.items() if v["station"] == sid and v["kind"] in ("song", "jingle")]
        msec = sum(state.get("music", {}).get(m, {}).get("sec", 0) for m in mus)
        mkb = sum(state.get("music", {}).get(m, {}).get("kb", 0) for m in mus)
        row = {"music_min": round(msec / 60, 2), "music_mb": round(mkb / 1024, 2)}
        for lang in LANGS:
            segs = [g for g in ST.SEGMENTS if (g["stations"] is None and g["id"].startswith(sid + "_")) or (g["stations"] and sid in g["stations"])
                    or (g["stations"] is None and g["kind"] == "ad")]
            sec = sum(state.get("segments", {}).get("%s/%s" % (lang, g["id"]), {}).get("sec", 0) for g in segs)
            own = [g for g in segs if g["id"].startswith(sid + "_")]
            kb = sum(state.get("segments", {}).get("%s/%s" % (lang, g["id"]), {}).get("kb", 0) for g in own)
            row["speech_min_" + lang] = round(sec / 60, 2)
            row["own_speech_mb_" + lang] = round(kb / 1024, 2)
        row["total_min_en"] = round(row["music_min"] + row["speech_min_en"], 2)
        per[sid] = row
    out["stations"] = per
    total = 0
    for root, _, fs in os.walk(ASSETS):
        total += sum(os.path.getsize(os.path.join(root, f)) for f in fs if f.endswith(".ogg"))
    out["total_mb"] = round(total / 2**20, 2)
    print(json.dumps(out, indent=1, ensure_ascii=False))
    save_json(os.path.join(HERE, "report.json"), out)


def showcase(dst):
    """A ~2 min tour: each station in English (a bit of a song, a link or ad, a station ID), static between
    stations, then a French part. Encoded MP3 for sharing."""
    def seg(lang, sid, a=0.0, b=None):
        p = os.path.join(ASSETS, lang, sid + ".ogg")
        x = decode(p, 44100, 1)
        y = x[int(a * 44100): int(b * 44100) if b else None].copy()
        if b:   # cut short: fade out
            f = int(0.5 * 44100)
            y[-f:] *= np.linspace(1, 0, f)
        return y

    def mus(mid, a, b):
        x = decode(os.path.join(ASSETS, "music", mid + ".ogg"), 44100, 1)
        y = x[int(a * 44100): int(b * 44100)].copy()
        f = int(0.6 * 44100)
        y[:f] *= np.linspace(0, 1, f)
        y[-f:] *= np.linspace(1, 0, f)
        return y

    static = decode(os.path.join(ASSETS, "static.ogg"), 44100, 1)
    plan = [
        ("en", [("seg", "hits_link4"), ("mus", "hits_wind_me_up", 24, 36)]),
        ("en", [("seg", "rock_intro1"), ("mus", "rock_batteries", 6, 16)]),
        ("en", [("seg", "bed_link2"), ("mus", "bed_button_eyes", 12, 20)]),
        ("en", [("seg", "talk_call_vacuum", 0.0, 21.5)]),
        ("en", [("seg", "arcade_intro2"), ("mus", "arcade_boss", 8, 15)]),
        ("fr", [("seg", "hits_link4"), ("seg", "ad_batteries")]),
    ]
    out = []
    for i, (lang, items) in enumerate(plan):
        if i:
            out.append(static)
        for it in items:
            try:
                if it[0] == "seg":
                    out.append(seg(lang, it[1], *(it[2:] if len(it) > 2 else ())))
                else:
                    out.append(mus(it[1], it[2], it[3]))
            except Exception as e:  # a piece not built yet: skip it
                log("showcase: skip %s (%s)" % (it, e))
            out.append(np.zeros(int(0.25 * 44100), dtype=np.float32))
    x = to_lufs(np.concatenate(out), 44100, -16.0)
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "s16le", "-ar", "44100", "-ac", "1", "-i", "-",
                    "-c:a", "libmp3lame", "-b:a", "128k", dst], input=pcm, check=True)
    log("showcase %s (%.0f s)" % (dst, len(x) / 44100))


# ---------------------------------------------------------------- main
def main():
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("stage", choices=["voices", "lines", "music", "mix", "all", "report", "showcase"])
    ap.add_argument("--voice", default="")
    ap.add_argument("--lang", default="en,fr")
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--redesign", action="store_true")
    ap.add_argument("--out", default=os.path.join(OUT, "radio_showcase.mp3"))
    a = ap.parse_args()
    be_nice()
    state = load_json(STATE, {})
    only = set(a.voice.split(",")) if a.voice else None
    if a.stage in ("voices", "lines", "all"):
        models = Models()
        design_voices(models, state, only, a.redesign)
        if a.stage in ("lines", "all"):
            speak_lines(models, state, tuple(a.lang.split(",")), only, a.limit)
        del models
        gc.collect()
    if a.stage in ("music", "all"):
        build_music(state)
    if a.stage in ("mix", "all"):
        build_mix(state)
    save_json(STATE, state)
    if a.stage in ("report", "all", "mix"):
        report(state)
    if a.stage == "showcase":
        os.makedirs(os.path.dirname(a.out), exist_ok=True)
        showcase(a.out)


if __name__ == "__main__":
    main()
