# Builds the game's music from the chosen ACE-Step takes (tools/music/tracks.json):
#   loop tracks: tempo grid + best bar-aligned loop -> tail crossfaded into the head, silence after the loop end
#                (Godot beat-count looping, see docs/AUDIO.md), loudness-normalised, OGG Vorbis
#   stingers:    cut [start, end] with fades, normalised (a little louder), OGG Vorbis
# then checks every OGG (loudness, true peak, loop seam) and writes the metadata table src/core/music_tracks.gd.
#   python tools/music/build.py              (only entries whose spec or source changed)
#   python tools/music/build.py --all | --only id1,id2 | --table   (--table: just rewrite the .gd from qc.json)
import argparse, hashlib, json, os, sys, tempfile
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
import musiclib as ml

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SRC_DIR = os.environ.get('TOYBOX_MUSIC_SRC', 'G:/Mon Drive/Reels/music')
OUT_DIR = os.path.join(ROOT, 'assets', 'audio', 'music')
QC = os.path.join(HERE, 'qc.json')
TABLE = os.path.join(ROOT, 'src', 'core', 'music_tracks.gd')
LOOP_LUFS = -17.0
STING_LUFS = -15.0
QUALITY = 5.0


def spec_hash(e):
    src = os.path.join(SRC_DIR, e['src'])
    st = os.stat(src)
    return hashlib.md5((json.dumps(e, sort_keys=True) + '|%d|%d' % (st.st_size, int(st.st_mtime)) + '|v8').encode()).hexdigest()


def stretch(audio, ratio):
    """Tempo change without pitch change (ffmpeg rubberband): makes the two tracks of a set share one tempo."""
    fd, p = tempfile.mkstemp(suffix='.wav')
    os.close(fd)
    fd2, p2 = tempfile.mkstemp(suffix='.wav')
    os.close(fd2)
    try:
        ml.write_wav(p, audio)
        import subprocess
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', p, '-af', 'rubberband=tempo=%.6f:transients=mixed:detector=compound:pitchq=quality' % ratio,
                        '-c:a', 'pcm_f32le', p2], check=True)
        return ml.decode(p2)
    finally:
        os.remove(p)
        os.remove(p2)


def build_loop_track(e):
    audio = ml.decode(os.path.join(SRC_DIR, e['src']))
    rep = ml.analyze(audio, e['bpm'], want_features=True)
    if e.get('stretch_to') and abs(rep['bpm'] / e['stretch_to'] - 1.0) > 0.002:
        ratio = e['stretch_to'] / rep['bpm']
        audio = stretch(audio, ratio)
        rep = ml.analyze(audio, e['stretch_to'], want_features=True)
        rep['stretched'] = round(ratio, 5)
    period = rep['bar'] / 4.0
    env, fps = ml.fine_onsets(audio)
    xf = e.get('xfade_beats', 1.0) * period
    if 'loop_bars' in e:
        a0, b0 = e['loop_bars']
        off, bar = rep['beat_offset'], rep['bar']
        cands = [{'a_bar': a0, 'b_bar': b0, 'loop_start': off + a0 * bar, 'loop_end': off + b0 * bar, 'score': None}]
    else:
        cands = ml.find_loop(rep, min_bars=e.get('min_bars'), end_max_bar=e.get('end_bar'), start_min_bar=e.get('start_bar', 1), ranked=True)[:6]
    # the best-scoring loop whose seam keeps the beat (folded onset pattern lag <= 6 ms after the fixes)
    chosen = None
    for lp in cands:
        if not e.get('no_refine'):
            b2, corr = ml.refine_loop_end(env, fps, lp['loop_start'], lp['loop_end'], period)
            lp['align'] = corr
            lp['shift_ms'] = round((b2 - lp['loop_end']) * 1000, 1)
            if corr >= 0.5:   # a weak match says nothing about the beat: keep the grid
                lp['loop_end'] = b2
        out, a, b = ml.build_loop(audio, lp['loop_start'], lp['loop_end'], xf)
        lag = ml.rhythm_seam(out, a, b, period)
        if abs(lag) > 6.0 and not e.get('no_refine'):
            best = (abs(lag), lp['loop_end'], lag)
            for sgn in (1.0, -1.0):
                t = lp['loop_end'] + sgn * lag / 1000.0
                o2, a2, b2 = ml.build_loop(audio, lp['loop_start'], t, xf)
                l2 = ml.rhythm_seam(o2, a2, b2, period)
                if abs(l2) < best[0]:
                    best = (abs(l2), t, l2)
            lp['seam_fix_ms'] = round((best[1] - lp['loop_end']) * 1000, 1)
            lp['loop_end'] = best[1]
            lag = best[2]
        lp['lag'] = lag
        if chosen is None or abs(lag) < abs(chosen['lag']) - 1.0:
            chosen = lp
        if abs(lag) <= 6.0:
            break
    lp = chosen
    out, a, b = ml.build_loop(audio, lp['loop_start'], lp['loop_end'], xf)
    out = ml.normalize(out, e.get('lufs', LOOP_LUFS))
    out[b:] = 0.0   # the limiter must not leave anything after the loop end
    meta = {'loop_start': round(a / ml.SR, 5), 'loop_end': round(b / ml.SR, 5), 'loop_bars': [lp['a_bar'], lp['b_bar']],
            'loop_score': lp['score'], 'align': round(float(lp.get('align', 0.0)), 3), 'shift_ms': lp.get('shift_ms', 0.0), 'seam_fix_ms': lp.get('seam_fix_ms', 0.0), 'bpm': rep['bpm'], 'offset': rep['beat_offset'], 'key': rep['key'], 'key_conf': rep['key_conf'],
            'grid_res_ms': rep['grid_res_ms'], 'drift_ms': rep['drift_ms'], 'downbeat_conf': rep['downbeat_conf'],
            'gaps': [g for g in rep['gaps'] if g[0] < lp['loop_end']], 'stretched': rep.get('stretched', 1.0), 'comb': rep['comb'], 'src_lufs': rep['lufs'], 'src_tp': rep['tp']}
    return out, meta, (a, b)


def build_sting(e):
    audio = ml.decode(os.path.join(SRC_DIR, e['src']))
    s, t = e['cut']
    seg = audio[int(s * ml.SR):int(t * ml.SR)].copy()
    fi = int(e.get('fade_in', 0.004) * ml.SR)
    fo = int(e.get('fade_out', 0.6) * ml.SR)
    if fi > 0:
        seg[:fi] *= np.linspace(0, 1, fi)[:, None]
    if fo > 0:
        seg[-fo:] *= (np.cos(np.linspace(0, np.pi / 2, fo)) ** 2)[:, None]
    seg = ml.normalize(seg, e.get('lufs', STING_LUFS))
    meta = {'bpm': e['bpm'], 'cut': e['cut']}
    return seg, meta, None


def process(e):
    out, meta, loop = (build_sting if e['kind'] == 'sting' else build_loop_track)(e)
    os.makedirs(OUT_DIR, exist_ok=True)
    ogg = os.path.join(OUT_DIR, 'toybox_%s.ogg' % e['id'])
    fd, wav = tempfile.mkstemp(suffix='.wav')
    os.close(fd)
    try:
        ml.write_wav(wav, out)
        ml.to_ogg(wav, ogg, e.get('quality', QUALITY))
    finally:
        os.remove(wav)
    m = ml.ebur128(ogg)
    dec = ml.decode(ogg)
    meta.update({'lufs': m['lufs'], 'tp': m['tp'], 'lra': m['lra'], 'length': round(len(out) / ml.SR, 3),
                 'mb': round(os.path.getsize(ogg) / 1048576, 2), 'clip': int(np.sum(np.abs(dec) >= 0.999))})
    if loop:
        meta['seam'] = ml.seam_report(dec, loop[0], loop[1])
        meta['seam']['beat_ms'] = ml.rhythm_seam(dec, loop[0], loop[1], 60.0 / meta['bpm'])
        meta['after_end_db'] = round(ml.rms_db(dec[loop[1] + 64:loop[1] + 4096]), 1)
    return meta


def gd_value(v):
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        return repr(float(v)) if isinstance(v, float) else str(v)
    if isinstance(v, list):
        return '[' + ', '.join(gd_value(x) for x in v) + ']'
    return json.dumps(v, ensure_ascii=False)


def write_table(spec, qc):
    keys = ['file', 'title', 'role', 'theme', 'night', 'set', 'intensity', 'bpm', 'offset', 'loop_start', 'loop_end', 'length', 'lufs', 'key']
    lines = ['class_name MusicTracks', 'extends RefCounted',
             '## GENERATED by tools/music/build.py from tools/music/tracks.json (measured values) — do not edit by hand.',
             '## role: menu | lobby | credits | match | hurry | results | sting. intensity: 0 calm, 1 intense (match sets).',
             '## bpm / offset (first downbeat, s) give the bar grid; loop_start / loop_end (s) the bar-aligned loop',
             '## (the file is silent after loop_end: Godot loops with beat_count, see MusicDirector.load_track).',
             '', 'const DIR := "res://assets/audio/music/"', '', 'const TRACKS := {']
    for e in spec:
        q = qc.get(e['id'])
        if not q:
            continue
        d = {'file': 'toybox_%s.ogg' % e['id'], 'title': e['title'], 'role': e['role'], 'theme': e.get('theme', ''),
             'night': bool(e.get('night', False)), 'set': e.get('set', ''), 'intensity': int(e.get('intensity', 0)),
             'bpm': float(q['bpm']), 'offset': float(q.get('offset', 0.0)), 'loop_start': float(q.get('loop_start', 0.0)),
             'loop_end': float(q.get('loop_end', 0.0)), 'length': float(q['length']), 'lufs': round(float(q['lufs']), 1),
             'key': e.get('key_name', q.get('key', ''))}
        lines.append('\t"%s": {%s},' % (e['id'], ', '.join('"%s": %s' % (k, gd_value(d[k])) for k in keys)))
    lines.append('}')
    open(TABLE, 'w', encoding='utf-8', newline='\n').write('\n'.join(lines) + '\n')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--all', action='store_true')
    ap.add_argument('--only', default='')
    ap.add_argument('--table', action='store_true')
    args = ap.parse_args()
    spec = json.load(open(os.path.join(HERE, 'tracks.json'), encoding='utf-8'))['tracks']
    qc = json.load(open(QC)) if os.path.exists(QC) else {}
    only = [x for x in args.only.split(',') if x]
    if not args.table:
        for e in spec:
            h = spec_hash(e)
            if only and e['id'] not in only:
                continue
            if not args.all and not only and qc.get(e['id'], {}).get('hash') == h:
                continue
            meta = process(e)
            meta['hash'] = h
            qc[e['id']] = meta
            json.dump(qc, open(QC, 'w'), indent=1, default=lambda o: o.item() if hasattr(o, 'item') else str(o))
            sm = meta.get('seam', {})
            print('%-22s %6.1fs %5.2f MB  I=%6.1f  TP=%5.1f  clip=%d  bpm=%.2f  key=%-9s loop=%s %s  seam jump=%s step=%s/%s beat=%sms  after=%s' % (
                e['id'], meta['length'], meta['mb'], meta['lufs'], meta['tp'], meta['clip'], meta['bpm'], meta.get('key', ''),
                meta.get('loop_bars', ''), meta.get('loop_score', ''), sm.get('jump_ratio', '-'), sm.get('step_db', '-'), sm.get('step_p95_db', '-'), sm.get('beat_ms', '-'),
                meta.get('after_end_db', '-')), flush=True)
    ids = {e['id'] for e in spec}
    for k in list(qc):
        if k not in ids:
            del qc[k]
    json.dump(qc, open(QC, 'w'), indent=1, default=lambda o: o.item() if hasattr(o, 'item') else str(o))
    write_table(spec, qc)
    tot = sum(q.get('mb', 0) for q in qc.values())
    print('tracks: %d   total %.1f MB' % (len(qc), tot))


if __name__ == '__main__':
    main()
