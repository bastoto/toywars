"""House lane sounds from real CC0 recordings (Freesound HQ previews, cached in tools/sfx/_src/, gitignored).

    python -I tools/sfx/build_house_sfx.py

Each sound: one take, trimmed to its event, faded, peak-normalised, written as Ogg Vorbis into
assets/audio/sfx/. Sources and licences: docs/CREDITS.md (house lane) and SOURCES below.
"""
import os, subprocess, shutil, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.environ.get("TOYBOX_SFX_SRC") or os.path.join(HERE, "_src")   # downloads: set it to a scratch folder
OUT = os.path.join(HERE, "..", "..", "assets", "audio", "sfx")
FFMPEG = shutil.which("ffmpeg") or "ffmpeg"
UA = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) toybox-sfx-builder"}

# id, user id (preview url), author, title  (all CC0 1.0, checked on the sound pages)
SOURCES = {
    "creak": (219499, 4056007, "JarredGibb", "Door - Creak.wav"),
    "close": (237405, 1502374, "squareal", "House Door Closing Interior"),
    "flap": (426421, 4102757, "Dunk86", "Catflap.wav"),
    "metal": (262516, 0, "Stereo Surgeon", "Metal Sheet Hit"),
    "latch": (448393, 0, "LordForklift", "Satisfying Plastic Handle Unlock"),
    "beep": (671234, 0, "Beetlemuse", "Answering Machine BEEP 1"),
    "valve": (347390, 0, "wilhelmsqueek", "radiator_ST.wav"),
    "jacket": (118259, 0, "pwausc1", "Jacket Rustling.wav"),
    "shoes": (429129, 0, "leonelmail", "Tennis Shoes Drop Footwear"),
}

# output name -> source, start s, duration s, gain dB, extra filter
SOUNDS = {
    "door_creak": ("creak", 0.0, 0.96, -2.0, "highpass=f=120"),
    "door_close": ("close", 0.0, 1.4, -1.0, "highpass=f=60"),
    "cat_flap": ("flap", 0.0, 2.18, 0.0, "highpass=f=150"),
    "vent_pop": ("metal", 0.0, 0.9, -3.0, "highpass=f=200,asetrate=44100*1.25,aresample=44100"),
    "latch_click": ("latch", 0.0, 1.0, -2.0, "highpass=f=200"),
    "phone_beep": ("beep", 0.0, 0.84, -4.0, "highpass=f=200"),
    "cabinet_creak": ("creak", 0.0, 0.9, -4.0, "highpass=f=200,asetrate=44100*1.35,aresample=44100"),
    "radiator_valve": ("valve", 2.0, 1.6, -3.0, "highpass=f=90"),
    "coat_rustle": ("jacket", 1.3, 1.1, -3.0, "highpass=f=150"),
    "shoe_shuffle": ("shoes", 0.0, 1.2, -3.0, "highpass=f=80"),
}


def preview_url(sid, uid):
    if uid == 0:   # look it up on the sound page
        import re
        page = urllib.request.urlopen(urllib.request.Request("https://freesound.org/s/%d/" % sid, headers=UA), timeout=30).read().decode("utf-8", "replace")
        return re.search(r'(https://cdn.freesound.org/previews/[^"]*-hq\.mp3)', page).group(1)
    return "https://cdn.freesound.org/previews/%d/%d_%d-hq.mp3" % (sid // 1000, sid, uid)


def fetch(key):
    sid, uid, _, _ = SOURCES[key]
    os.makedirs(SRC, exist_ok=True)
    p = os.path.join(SRC, "%d.mp3" % sid)
    if not os.path.exists(p):
        data = urllib.request.urlopen(urllib.request.Request(preview_url(sid, uid), headers=UA), timeout=60).read()
        open(p, "wb").write(data)
    return p


def build(name):
    key, start, dur, gain, extra = SOUNDS[name]
    src = fetch(key)
    out = os.path.join(OUT, name + ".ogg")
    # trim the leading silence, cut, short fades, peak to -1 dBFS (+ gain), mono 44.1 kHz
    af = "silenceremove=start_periods=1:start_threshold=-45dB,atrim=0:%.3f,%s,afade=t=in:d=0.004,afade=t=out:st=%.3f:d=0.15,loudnorm=I=-18:TP=-1.5:LRA=11,volume=%.1fdB" % (
        dur, extra, max(dur - 0.15, 0.01), gain)
    subprocess.run([FFMPEG, "-y", "-loglevel", "error", "-ss", "%.3f" % start, "-i", src, "-af", af, "-ac", "1", "-ar", "44100",
        "-c:a", "libvorbis", "-q:a", "5", out], check=True)
    print("wrote", os.path.normpath(out))


if __name__ == "__main__":
    for n in SOUNDS:
        build(n)
