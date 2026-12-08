"""Downloads Freesound HQ previews into tools/sfx/_src/ and measures them (onsets, attack, decay,
spectral bands, noise floor). Used to pick takes:  python -I tools/sfx/sfx_probe.py 427596 163457
"""
import json, os, subprocess, sys, urllib.request
import site, sys as _s
_s.path.append(site.getusersitepackages())
import numpy as np
from scipy import signal

HERE = os.path.dirname(os.path.abspath(__file__))
DL = os.path.join(HERE, "_src")
SR = 48000
UA = {"User-Agent": "Mozilla/5.0 toybox-sfx-builder"}


def fetch(sid):
    db = json.load(open(os.path.join(DL, "index.json")))
    r = db[str(sid)]
    mp3 = os.path.join(DL, "%d.mp3" % sid)
    if not os.path.exists(mp3):
        url = "https://cdn.freesound.org/previews/%d/%d_%s-hq.mp3" % (sid // 1000, sid, r["uid"])
        data = urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60).read()
        open(mp3, "wb").write(data)
    return mp3, r


def load(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def env(x, ms=2.0):
    n = max(1, int(SR * ms / 1000))
    return np.sqrt(np.convolve(x * x, np.ones(n) / n, mode="same") + 1e-12)


def db(v):
    return 20 * np.log10(max(v, 1e-9))


def bands(x):
    f, p = signal.welch(x, SR, nperseg=4096)
    tot = p.sum() + 1e-20
    b = lambda lo, hi: p[(f >= lo) & (f < hi)].sum() / tot
    cen = (f * p).sum() / tot
    return cen, [b(20, 120), b(120, 500), b(500, 2000), b(2000, 6000), b(6000, 20000)]


def onsets(x, thr_db=-24.0, gap=0.06):
    e = env(x, 1.0)
    pk = e.max()
    th = pk * 10 ** (thr_db / 20)
    d = np.diff(np.concatenate([[0], (e > th).astype(int)]))
    starts = np.where(d == 1)[0]
    out = []
    last = -1e9
    for s in starts:
        if (s - last) / SR >= gap:
            out.append(s)
        last = s
    return out, e


def shots(x, rise_db=14.0, floor_db=-36.0):
    """Transient onsets: the 1 ms envelope jumps by rise_db within 6 ms and is above peak+floor_db.
    Returns [(t, level_db_rel_peak, isolation_s)]."""
    e = env(x, 1.0)
    le = 20 * np.log10(e + 1e-9)
    pk = le.max()
    lag = int(0.006 * SR)
    jump = le[lag:] - le[:-lag]
    cand = np.where((jump > rise_db) & (le[lag:] > pk + floor_db))[0] + lag
    out = []
    last = -10 ** 9
    for c in cand:
        if c - last > int(0.04 * SR):
            # refine: back up to where the rise starts
            s0 = c - lag
            seg = le[s0:c + 1]
            s = s0 + int(np.argmax(seg > seg.min() + 3.0))
            w = le[s:s + int(0.03 * SR)]
            out.append([s / SR, float(w.max() - pk)])
        last = c
    for i in range(len(out)):
        out[i].append((out[i + 1][0] - out[i][0]) if i + 1 < len(out) else len(x) / SR - out[i][0])
    return out


def analyse(x):
    pk = np.abs(x).max()
    clip = float((np.abs(x) > 0.985 * pk).mean()) if pk > 0.95 else 0.0
    on, e = onsets(x)
    # quietest 50 ms window = noise floor
    w = int(0.05 * SR)
    rms = np.sqrt(np.convolve(x * x, np.ones(w) / w, mode="valid"))
    floor = db(np.percentile(rms, 3)) - db(pk)
    res = {"dur": len(x) / SR, "peak": db(pk), "clipfrac": clip, "floor_rel": floor, "n_onsets": len(on), "events": []}
    for s in on[:6]:
        seg_end = min(len(x), s + int(1.2 * SR))
        ee = e[s:seg_end]
        ip = int(np.argmax(ee[: int(0.08 * SR)]))
        epk = ee[ip]
        pre = e[max(0, s - int(0.02 * SR)):s + ip + 1]
        # attack 10%-90% of the local peak (from just before the onset)
        a0 = np.argmax(pre >= 0.1 * epk)
        a1 = np.argmax(pre >= 0.9 * epk)
        att = (a1 - a0) / SR * 1000
        after = ee[ip:]
        d30 = np.argmax(after < epk * 10 ** (-30 / 20)) / SR if (after < epk * 10 ** (-30 / 20)).any() else 9.9
        d20 = np.argmax(after < epk * 10 ** (-20 / 20)) / SR if (after < epk * 10 ** (-20 / 20)).any() else 9.9
        seg = x[s:s + int(0.25 * SR)]
        cen, bb = bands(seg) if len(seg) > 4096 else (0, [0] * 5)
        res["events"].append({"t": s / SR, "lvl": db(epk) - db(pk), "att_ms": att, "d20": d20, "d30": d30, "cen": cen, "bands": bb})
    return res


def show(sid, r, a):
    print("== %d %s | %s | %.2fs peak=%.1f floor=%.1fdB clip=%.3f onsets=%d" % (sid, r["user"], r["title"][:50], a["dur"], a["peak"], a["floor_rel"], a["clipfrac"], a["n_onsets"]))
    for ev in a["events"]:
        b = ev["bands"]
        print("   t=%6.3f lvl=%5.1f att=%5.1fms d20=%.2f d30=%.2f cen=%5.0f  sub=%.2f low=%.2f mid=%.2f hi=%.2f air=%.2f" % (ev["t"], ev["lvl"], ev["att_ms"], ev["d20"], ev["d30"], ev["cen"], *b))


def montage(out, specs, w=700, h=96):
    """specs: ["id@start:dur", ...] -> one PNG of stacked spectrograms (log magnitude, linear freq 0..24k)."""
    args, fc, labels = ["ffmpeg", "-v", "error", "-y"], [], []
    for i, sp in enumerate(specs):
        sid, rng = sp.split("@")
        st, du = rng.split(":")
        mp3, _ = fetch(int(sid))
        args += ["-ss", st, "-t", du, "-i", mp3]
        fc.append("[%d:a]apad=whole_dur=%s,showspectrumpic=s=%dx%d:legend=0:scale=log:color=intensity[a%d]" % (i, du, w, h, i))
    fc.append("".join("[a%d]" % i for i in range(len(specs))) + "vstack=inputs=%d" % len(specs))
    subprocess.run(args + ["-filter_complex", ";".join(fc), "-frames:v", "1", out], check=True)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    if sys.argv[1] == "--img":
        montage(sys.argv[2], sys.argv[3:])
        sys.exit(0)
    if sys.argv[1] == "--shots":
        for a in sys.argv[2:]:
            mp3, r = fetch(int(a))
            x = load(mp3)
            sh = shots(x)
            print("== %s %s | %s | %.2fs | %d transients" % (a, r["user"], r["title"][:50], len(x) / SR, len(sh)))
            print("   " + "  ".join("%.3f(%.0f,%.2f)" % tuple(v) for v in sh[:40]))
        sys.exit(0)
    for a in sys.argv[1:]:
        sid = int(a)
        try:
            mp3, r = fetch(sid)
            show(sid, r, analyse(load(mp3)))
        except Exception as e:
            print("!!", sid, e)
