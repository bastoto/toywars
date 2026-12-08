# Quality report for generated takes: loudness, true peak, clipping, tempo grid stability, downbeat, key,
# intro/outro, silent gaps, ending and the best bar-aligned loop.
#   python tools/music/report.py --bpm 116 "G:/Mon Drive/Reels/music/toybox_menu_main_v1.mp3" ...
import argparse, json, sys, os
sys.path.insert(0, os.path.dirname(__file__))
import musiclib as ml

ap = argparse.ArgumentParser()
ap.add_argument('files', nargs='+')
ap.add_argument('--bpm', type=float, required=True)
ap.add_argument('--min_bars', type=int, default=None)
ap.add_argument('--json', default='')
ap.add_argument('--bars', action='store_true', help='print the per-bar loudness profile')
args = ap.parse_args()
out = {}
for f in args.files:
    r = ml.analyze(f, args.bpm, want_features=True)
    lp = ml.find_loop(r, min_bars=args.min_bars)
    r.pop('_f')
    r['loop'] = lp
    bd = r.pop('bar_db')
    name = os.path.basename(f)
    print('%-34s %5.1fs  I=%6.1f LUFS  TP=%5.1f  LRA=%4.1f  clip=%d  bpm=%.2f (res %.0f ms, drift %.0f ms, comb %.1f)  key=%s (%.2f)  off=%.3f dconf=%.2f  intro=%d body_end=%d/%d  gaps=%s  end=%+.0f dB lead=%.2fs' % (
        name, r['dur'], r['lufs'], r['tp'], r['lra'], r['clip_samples'], r['bpm'], r['grid_res_ms'], r['drift_ms'], r['comb'], r['key'], r['key_conf'],
        r['beat_offset'], r['downbeat_conf'], r['intro_bars'], r['body_end_bar'], r['bars'], r['gaps'][:4], r['end_db'], r['lead_silence']))
    if lp:
        print('    loop bars %d-%d (%d bars) %.2f-%.2f s  score %.3f pre %.3f post %.3f' % (lp['a_bar'], lp['b_bar'], lp['b_bar'] - lp['a_bar'], lp['loop_start'], lp['loop_end'], lp['score'], lp['pre_sim'], lp['post_sim']))
    if args.bars:
        print('    bars dB: ' + ' '.join('%.0f' % v for v in bd))
    r['bar_db'] = bd
    out[name] = r
if args.json:
    old = {}
    if os.path.exists(args.json):
        old = json.load(open(args.json))
    old.update(out)
    json.dump(old, open(args.json, 'w'), indent=1)
