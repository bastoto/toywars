# Shared audio analysis for the Toybox Takeover soundtrack (tools/music/*.py).
# Needs: numpy, scipy, soundfile, librosa (pip install --user librosa soundfile scipy) and ffmpeg on PATH.
import json, os, re, subprocess, tempfile
import numpy as np

SR = 44100
NOTES = ['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B']
KS_MAJOR = np.array([6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88])
KS_MINOR = np.array([6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17])


def decode(path, sr=SR):
    """Any audio file -> float32 array (frames, 2) at `sr` (ffmpeg; mp3 encoder delay is trimmed)."""
    cmd = ['ffmpeg', '-v', 'error', '-i', path, '-f', 'f32le', '-acodec', 'pcm_f32le', '-ac', '2', '-ar', str(sr), '-']
    raw = subprocess.run(cmd, capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).copy()


def write_wav(path, audio, sr=SR):
    import soundfile as sf
    sf.write(path, audio, sr, subtype='FLOAT')


def ebur128(path):
    """Integrated loudness (LUFS), loudness range (LU) and true peak (dBTP) measured by ffmpeg."""
    r = subprocess.run(['ffmpeg', '-hide_banner', '-nostats', '-i', path, '-af', 'ebur128=peak=true', '-f', 'null', '-'],
                       capture_output=True, text=True).stderr
    s = r[r.rfind('Summary:'):]
    num = r'(-?inf|-?[\d.]+)'
    i = re.search(r'I:\s+' + num + ' LUFS', s)
    lra = re.search(r'LRA:\s+' + num + ' LU', s)
    tp = re.search(r'Peak:\s+' + num + ' dBFS', s)
    f = lambda m: float(m.group(1)) if m else float('nan')
    return {'lufs': f(i), 'lra': f(lra), 'tp': f(tp)}


def ebur128_array(audio, sr=SR):
    fd, p = tempfile.mkstemp(suffix='.wav')
    os.close(fd)
    try:
        write_wav(p, audio, sr)
        return ebur128(p)
    finally:
        os.remove(p)


def rms_db(x):
    return 20 * np.log10(np.sqrt(np.mean(np.square(x))) + 1e-12)


def frame_rms_db(mono, hop, win=None):
    win = win or hop
    n = max(1, (len(mono) - win) // hop + 1)
    idx = np.arange(win)[None, :] + hop * np.arange(n)[:, None]
    return 20 * np.log10(np.sqrt(np.mean(np.square(mono[idx]), axis=1)) + 1e-12)


def key_of(chroma_mean):
    best = (-2, '')
    for i in range(12):
        for prof, mode in ((KS_MAJOR, 'major'), (KS_MINOR, 'minor')):
            c = np.corrcoef(np.roll(prof, i), chroma_mean)[0, 1]
            if c > best[0]:
                best = (c, '%s %s' % (NOTES[i], mode))
    return best[1], float(best[0])


def beat_grid(onset, fps, bpm_hint, dur):
    """Fits a fixed tempo grid to an onset envelope: coarse comb scan over +-14 % of the requested tempo
    (ACE-Step usually honours it, but not always: a "160" ska take came out at 152-155), then a fine scan.
    Returns period, phase, comb score (relative to the mean onset strength)."""
    t_env = np.arange(len(onset)) / fps
    def comb(p, step, span):
        phases = np.arange(0.0, p, step)
        k = np.arange(int(span / p) - 1)
        v = np.interp(phases[:, None] + p * k[None, :], t_env, onset).mean(axis=1)
        j = int(np.argmax(v))
        return v[j], phases[j]
    best = (-1.0, 0.0, 0.0)
    span = min(dur, 45.0)    # coarse pass on 45 s: wide peaks, so 0.1 bpm steps can't miss the tempo
    for bpm in np.arange(bpm_hint * 0.86, bpm_hint * 1.14, 0.1):
        v, ph = comb(60.0 / bpm, 0.008, span)
        if v > best[0]:
            best = (v, 60.0 / bpm, ph)
    p0 = best[1]
    best = (-1.0, 0.0, 0.0)
    for p in np.linspace(p0 * 0.997, p0 * 1.003, 121):
        v, ph = comb(p, 0.004, dur)
        if v > best[0]:
            best = (v, p, ph)
    return best[1], best[2], best[0] / (onset.mean() + 1e-9)


def refine_grid(beat_times, period, phase):
    """Least-squares fit of librosa beat times to the grid (robust): returns period, phase, residual ms, drift ms."""
    bt = np.asarray(beat_times)
    if len(bt) < 8:
        return period, phase, float('nan'), float('nan')
    n = np.round((bt - phase) / period)
    res = bt - (phase + n * period)
    ok = np.abs(res) < period * 0.15
    if ok.sum() < 8:
        return period, phase, float('nan'), float('nan')
    A = np.vstack([n[ok], np.ones(ok.sum())]).T
    (p2, c2), *_ = np.linalg.lstsq(A, bt[ok], rcond=None)
    res2 = bt[ok] - (c2 + n[ok] * p2)
    # drift: fit each half separately, compare where they predict the middle beat
    half = len(bt[ok]) // 2
    mid = n[ok][half]
    def fit(sl):
        A2 = np.vstack([n[ok][sl], np.ones(len(n[ok][sl]))]).T
        (pp, cc), *_ = np.linalg.lstsq(A2, bt[ok][sl], rcond=None)
        return pp, cc
    pa, ca = fit(slice(0, half))
    pb, cb = fit(slice(half, None))
    drift = abs((ca + pa * n[ok][-1]) - (cb + pb * n[ok][-1])) * 1000
    return float(p2), float(c2 % p2), float(np.sqrt(np.mean(res2 ** 2)) * 1000), float(drift)


def analyze(path_or_audio, bpm_hint=120.0, beats_per_bar=4, sr=SR, want_features=False):
    """Full report for one track: loudness, tempo grid, downbeat, key, intro/outro, gaps, clipping, ending."""
    import librosa, time
    t0 = time.time()
    audio = decode(path_or_audio, sr) if isinstance(path_or_audio, str) else path_or_audio
    dur = len(audio) / sr
    mono = audio.mean(axis=1)
    rep = {'dur': round(dur, 3)}
    rep.update(ebur128(path_or_audio) if isinstance(path_or_audio, str) else ebur128_array(audio, sr))
    rep['clip_samples'] = int(np.sum(np.abs(audio) >= 0.999))
    y = librosa.resample(mono, orig_sr=sr, target_sr=22050)
    hop = 128
    fps = 22050 / hop
    onset = librosa.onset.onset_strength(y=y, sr=22050, hop_length=hop, aggregate=np.median)
    period, phase, comb = beat_grid(onset, fps, bpm_hint, dur)
    _, beats = librosa.beat.beat_track(onset_envelope=onset, sr=22050, hop_length=hop, start_bpm=60.0 / period, units='time', tightness=200)
    period, phase, res_ms, drift_ms = refine_grid(beats, period, phase)
    rep['bpm'] = round(60.0 / period, 3)
    rep['grid_res_ms'] = round(res_ms, 1)
    rep['drift_ms'] = round(drift_ms, 1)
    rep['comb'] = round(float(comb), 2)
    # beat-synchronous features on the grid
    nb = int((dur - phase) / period)
    bt = phase + period * np.arange(nb)
    bt = bt[bt < dur - period]
    bfr = librosa.time_to_frames(bt, sr=22050, hop_length=512)
    S = np.abs(librosa.stft(y, n_fft=2048, hop_length=512))
    freqs = librosa.fft_frequencies(sr=22050, n_fft=2048)
    low = S[(freqs > 30) & (freqs < 160)].sum(axis=0)
    low_on = np.maximum(0, np.diff(low, prepend=low[0]))
    chroma = librosa.feature.chroma_cqt(y=y, sr=22050, hop_length=512)
    mfcc = librosa.feature.mfcc(S=librosa.power_to_db(S ** 2), n_mfcc=13)
    rms = librosa.feature.rms(S=S)[0]
    bchroma = librosa.util.sync(chroma, bfr, aggregate=np.mean)
    bmfcc = librosa.util.sync(mfcc, bfr, aggregate=np.mean)
    brms = librosa.util.sync(rms[None, :], bfr, aggregate=np.mean)[0]
    # downbeat: low-frequency onsets (kick) + harmonic change, summed per bar phase
    def at(env, times):
        f = np.clip(librosa.time_to_frames(times, sr=22050, hop_length=512), 0, len(env) - 1)
        return np.array([env[max(0, i - 1):i + 2].max() for i in f])
    kick = at(low_on, bt)
    nov = np.r_[0, np.linalg.norm(np.diff(bchroma, axis=1), axis=0)]
    nov = nov[:len(bt)] if len(nov) >= len(bt) else np.r_[nov, np.zeros(len(bt) - len(nov))]
    z = lambda v: (v - v.mean()) / (v.std() + 1e-9)
    score = z(kick) + z(nov)
    ph = np.array([score[i::beats_per_bar].mean() for i in range(beats_per_bar)])
    d = int(np.argmax(ph))
    srt = np.sort(ph)
    rep['downbeat_conf'] = round(float(srt[-1] - srt[-2]), 2)
    bar = period * beats_per_bar
    first_down = bt[d] if d < len(bt) else phase
    first_down = first_down - bar * np.floor(first_down / bar)   # earliest downbeat >= 0
    rep['beat_offset'] = round(float(first_down), 4)
    rep['bar'] = round(bar, 5)
    # key
    key, kc = key_of(chroma.mean(axis=1))
    rep['key'] = key
    rep['key_conf'] = round(kc, 2)
    # bar loudness profile: intro end / outro start, silent gaps, ending
    nbars = int((dur - first_down) / bar)
    bar_db = np.array([rms_db(mono[int((first_down + i * bar) * sr):int((first_down + (i + 1) * bar) * sr)]) for i in range(nbars)])
    med = float(np.median(bar_db)) if nbars else -90.0
    body = np.where(bar_db > med - 5.0)[0]
    rep['bars'] = nbars
    rep['intro_bars'] = int(body[0]) if len(body) else 0
    rep['body_end_bar'] = int(body[-1] + 1) if len(body) else nbars
    rep['bar_db'] = [round(float(v), 1) for v in bar_db]
    fr = frame_rms_db(mono, int(sr * 0.05))
    quiet = fr < -50.0
    gaps = []
    i = int(1.0 / 0.05)
    while i < len(quiet) - int(1.0 / 0.05):
        if quiet[i]:
            j = i
            while j < len(quiet) and quiet[j]:
                j += 1
            if (j - i) * 0.05 >= 0.3:
                gaps.append([round(i * 0.05, 2), round((j - i) * 0.05, 2)])
            i = j
        i += 1
    rep['gaps'] = gaps
    rep['end_db'] = round(float(rms_db(mono[-int(0.25 * sr):]) - med), 1)   # last 250 ms vs body median
    rep['lead_silence'] = round(float(np.argmax(np.abs(mono) > 10 ** (-60 / 20)) / sr), 3)
    rep['secs'] = round(time.time() - t0, 1)
    if want_features:
        rep['_f'] = {'bt': bt, 'chroma': bchroma, 'mfcc': bmfcc, 'rms': brms, 'period': period, 'down': d, 'audio': audio}
    return rep


def find_loop(rep, min_bars=None, max_bars=128, beats_per_bar=4, win_beats=8, start_min_bar=1, end_max_bar=None, ranked=False):
    """Best bar-aligned loop (start bar a, end bar b) by similarity of the music before/after both points."""
    f = rep['_f']
    period = f['period']
    bar = period * beats_per_bar
    bt = f['bt']
    off = rep['beat_offset']
    # beat index of each bar line
    bidx = lambda barno: int(round((off + barno * bar - bt[0]) / period))
    ch = f['chroma'] / (np.linalg.norm(f['chroma'], axis=0, keepdims=True) + 1e-9)
    mf = f['mfcc']
    mf = (mf - mf.mean(axis=1, keepdims=True)) / (mf.std(axis=1, keepdims=True) + 1e-9)
    db = 20 * np.log10(f['rms'] + 1e-9)
    nbeats = ch.shape[1]
    end_max = end_max_bar if end_max_bar is not None else rep['body_end_bar']
    a_min = max(start_min_bar, rep['intro_bars'], 1)
    body = max(4, end_max - a_min)
    if min_bars is None:   # long loops repeat less: at least ~60 % of the usable body
        min_bars = max(8, int(body * 0.6) // 4 * 4)
    cands = []
    for a in range(a_min, end_max):
        for b in range(a + min_bars, min(end_max, a + max_bars) + 1, 4):
            ia, ib = bidx(a), bidx(b)
            if ia - win_beats < 0 or ib + win_beats > nbeats:
                continue
            def sim(i, j):
                c = np.mean(np.sum(ch[:, i] * ch[:, j], axis=0))
                m = np.mean(np.sum(mf[:, i] * mf[:, j], axis=0)) / mf.shape[0]
                r = np.exp(-np.mean(np.abs(db[i] - db[j])) / 3.0)
                return 0.5 * c + 0.3 * m + 0.2 * r
            pre = sim(slice(ia - win_beats, ia), slice(ib - win_beats, ib))
            post = sim(slice(ia, ia + win_beats), slice(ib, ib + win_beats))
            n = b - a
            sc = 0.5 * pre + 0.5 * post + 0.08 * n / body + (0.02 if n % 8 == 0 else 0) + (0.01 if n % 16 == 0 else 0)
            cands.append((sc, a, b, pre, post))
    if not cands:
        return [] if ranked else None
    cands.sort(key=lambda c: -c[0])
    out = [{'a_bar': a, 'b_bar': b, 'loop_start': off + a * bar, 'loop_end': off + b * bar, 'score': round(float(sc), 3),
            'pre_sim': round(float(pre), 3), 'post_sim': round(float(post), 3)} for sc, a, b, pre, post in cands]
    return out if ranked else out[0]


def fine_onsets(audio, sr=SR):
    """Onset envelope at ~1.5 ms resolution (22.05 kHz, hop 32) for alignment work."""
    import librosa
    y = librosa.resample(audio.mean(axis=1), orig_sr=sr, target_sr=22050)
    return librosa.onset.onset_strength(y=y, sr=22050, hop_length=32, n_fft=1024), 22050 / 32


def refine_loop_end(env, fps, a_t, b_t, period, span_beats=8):
    """Moves the loop end by up to half a beat so the rhythm around it lines up with the rhythm around the
    loop start (cross-correlation of onset envelopes): a small tempo error must not shift the beat at the seam."""
    w = int(span_beats * period * fps)
    ia = int(a_t * fps)
    ib = int(b_t * fps)
    if ia - w < 0 or ib + w + int(period * fps) >= len(env):
        return b_t, 0.0
    ref = env[ia - w:ia + w]
    ref = (ref - ref.mean()) / (ref.std() + 1e-9)
    best = (-1e9, 0)
    lag = int(period * fps * 0.5)
    for L in range(-lag, lag + 1):
        seg = env[ib - w + L:ib + w + L]
        seg = (seg - seg.mean()) / (seg.std() + 1e-9)
        c = float(np.dot(ref, seg)) / len(ref)
        if c > best[0]:
            best = (c, L)
    return b_t + best[1] / fps, best[0]


def rhythm_seam(dec, a, b, period, sr=SR, secs=10.0):
    """Simulated loop (audio before the end, then from the loop start): the onset pattern folded on the beat
    period on each side of the seam, circularly cross-correlated. The lag (ms) must be ~0, else the beat
    stumbles at the loop point."""
    n = int(secs * sr)
    sim = np.vstack([dec[max(0, b - n):b], dec[a:a + n]])
    env, fps = fine_onsets(sim, sr)
    j = int(min(n, b) / sr * fps)
    bins = max(8, int(period / 0.002))
    def fold(e, t0):
        t = (np.arange(len(e)) / fps - t0) % period
        h = np.bincount((t / period * bins).astype(int) % bins, weights=e, minlength=bins)
        return (h - h.mean()) / (h.std() + 1e-9)
    left = fold(env[:j], j / fps)     # times relative to the seam
    right = fold(env[j:], 0.0)
    xc = np.array([np.dot(left, np.roll(right, k)) for k in range(bins)])
    k = int(np.argmax(xc))
    lag = (k if k <= bins // 2 else k - bins) * period / bins
    return round(float(lag * 1000), 1)


def build_loop(audio, loop_start, loop_end, xfade, tail_zeros=0.15, sr=SR):
    """File content for Godot's beat-count loop: [0, end) where the last `xfade` seconds before the end turn
    into the audio before the loop start (so end -> start is continuous), then digital silence (Godot adds the
    audio past the loop end on top of the loop start, fading it out over 256 frames: it must be silent)."""
    a = int(round(loop_start * sr))
    b = int(round(loop_end * sr))
    n = int(round(xfade * sr))
    n = min(n, a)
    out = audio[:b].copy()
    if n > 0:
        t = np.linspace(0.0, 1.0, n, endpoint=False)[:, None]
        fo = np.cos(t * np.pi / 2)
        fi = np.sin(t * np.pi / 2)
        out[b - n:b] = audio[b - n:b] * fo + audio[a - n:a] * fi
    out = np.vstack([out, np.zeros((int(tail_zeros * sr), 2), dtype=out.dtype)])
    return out, a, b


def seam_report(dec, a, b, sr=SR):
    """Simulates Godot's loop (end b -> start a, past-end audio added with a 256-frame fade) and compares the
    seam with the rest of the track: sample jump and 5 ms level step, as ratios of their typical values."""
    FADE = 256
    pre = dec[b - sr // 2:b]
    post = dec[a:a + sr // 2].copy()
    tail = dec[b:b + FADE]
    if len(tail) == FADE:
        post[:FADE] += tail * (1.0 - np.arange(FADE)[:, None] / FADE)
    sim = np.vstack([pre, post])
    j = len(pre)
    m = sim.mean(axis=1)
    d = np.abs(np.diff(m))
    jump = d[j - 1]
    typ = np.percentile(np.abs(np.diff(dec[a:b].mean(axis=1))), 99)
    w = int(0.005 * sr)
    lv = lambda x: rms_db(x) if len(x) else -120
    step = abs(lv(m[j:j + w]) - lv(m[j - w:j]))
    # typical 5 ms level step inside the track
    seg = dec[a:b].mean(axis=1)
    k = np.arange(0, len(seg) - 2 * w, w * 7)
    steps = np.abs(np.array([lv(seg[i + w:i + 2 * w]) - lv(seg[i:i + w]) for i in k]))
    return {'jump_ratio': round(float(jump / (typ + 1e-9)), 2), 'step_db': round(float(step), 2),
            'step_p95_db': round(float(np.percentile(steps, 95)), 2)}


def to_ogg(wav_path, ogg_path, quality=5.0):
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', wav_path, '-c:a', 'libvorbis', '-q:a', str(quality), ogg_path], check=True)


def normalize(audio, target_lufs, tp_max=-1.0, sr=SR):
    """Gain to the target integrated loudness; if the true peak would pass tp_max, a gentle limiter (ffmpeg alimiter)."""
    m = ebur128_array(audio, sr)
    g = target_lufs - m['lufs']
    out = audio * (10 ** (g / 20))
    if m['tp'] + g > tp_max:
        fd, p = tempfile.mkstemp(suffix='.wav')
        os.close(fd)
        fd2, p2 = tempfile.mkstemp(suffix='.wav')
        os.close(fd2)
        try:
            write_wav(p, out, sr)
            lim = 10 ** ((tp_max - 0.6) / 20)
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', p, '-af', 'alimiter=limit=%f:attack=4:release=60:level=false:asc=1' % lim,
                            '-c:a', 'pcm_f32le', p2], check=True)
            out = decode(p2, sr)[:len(audio)]
            if len(out) < len(audio):
                out = np.vstack([out, np.zeros((len(audio) - len(out), 2), dtype=out.dtype)])
            m2 = ebur128_array(out, sr)
            out = out * (10 ** ((target_lufs - m2['lufs']) / 20))
        finally:
            os.remove(p)
            os.remove(p2)
    return out.astype(np.float32)
