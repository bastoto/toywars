# Envelope of short takes, to choose stinger cuts: dB per 0.1 s, onsets, and the quiet points after hits.
#   python tools/music/sting_env.py "G:/Mon Drive/Reels/music/toybox_sting_start_v1.mp3" ...
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
import musiclib as ml
import librosa
for f in sys.argv[1:]:
    a = ml.decode(f)
    m = a.mean(axis=1)
    db = ml.frame_rms_db(m, int(0.1 * ml.SR))
    y = librosa.resample(m, orig_sr=ml.SR, target_sr=22050)
    on = librosa.onset.onset_detect(y=y, sr=22050, units='time', backtrack=False)
    print('== %s  %.1fs  peak %.1f dB' % (os.path.basename(f), len(a) / ml.SR, db.max()))
    print('   dB/0.1s: ' + ' '.join('%d' % v for v in np.maximum(db, -60)))
    print('   onsets: ' + ' '.join('%.2f' % t for t in on[:40]))
