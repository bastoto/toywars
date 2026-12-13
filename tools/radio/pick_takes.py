"""Choose between the two takes of each sung song / jingle: whisper transcribes the vocals, the take whose words
match the written lyrics best wins (ties: louder body, fewer silent gaps). Writes tools/radio/takes.json.
    $PY tools/radio/pick_takes.py
"""
import json, os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build as B, stations as ST

def main():
    B.be_nice()
    import torch  # noqa: F401  (loads the CUDA libraries faster-whisper needs on Windows)
    from faster_whisper import WhisperModel
    asr = WhisperModel(B.ASR_MODEL, device="cuda", compute_type="int8_float16", cpu_threads=2)
    takes = B.load_json(B.TAKES, {})
    report = {}
    for mid, m in ST.MUSIC.items():
        cands = [os.path.join(B.MUSIC_SRC, "radio_%s_v%d.mp3" % (mid, i)) for i in (1, 2)]
        cands = [c for c in cands if os.path.exists(c)]
        if len(cands) < 2:
            continue
        rows = []
        for c in cands:
            x = B.decode(c, 16000, 1)
            score, heard = 0.0, ""
            if m.get("lyrics"):
                lyr = " ".join(l for l in m["lyrics"].splitlines() if l and not l.startswith("["))
                segs, _ = asr.transcribe(x, language="en", beam_size=3, vad_filter=True, condition_on_previous_text=False)
                heard = " ".join(s.text.strip() for s in segs)
                score = B.text_similarity(lyr, heard, "en")
            hop = 1600
            fr = x[: len(x) // hop * hop].reshape(-1, hop)
            db = 20 * np.log10(np.sqrt((fr ** 2).mean(axis=1)) + 1e-9)
            gaps = float(np.mean(db[: int(len(db) * 0.9)] < db.max() - 35))
            rows.append({"file": os.path.basename(c), "lyrics_match": round(score, 3), "silent_frac": round(gaps, 3), "heard": heard[:160]})
        best = max(rows, key=lambda r: r["lyrics_match"] - r["silent_frac"])
        takes[mid] = best["file"]
        report[mid] = rows
        print(mid, "->", best["file"], [(r["lyrics_match"], r["silent_frac"]) for r in rows], flush=True)
    B.save_json(B.TAKES, takes)
    B.save_json(os.path.join(B.OUT, "takes_report.json"), report)

main()
