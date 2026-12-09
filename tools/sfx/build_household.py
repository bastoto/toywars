"""Builds the household-object sounds (fridge, microwave, toaster, taps, drawers, books, remote, TV,
toilet, kettle, radio, washing machine, switches, chest, oven, piano, clock, plug, curtains) from real
CC0 recordings, with the weapons pipeline (tools/sfx/build_weapons.py: fetch, take, finish, export).

    python tools/sfx/build_household.py          # download (cached in tools/sfx/_src) -> assets/audio/sfx/*.ogg
    python tools/sfx/build_household.py --verify # re-read every Freesound page and print its licence

Sources (all CC0 1.0, Freesound HQ previews) are listed below and merged into tools/sfx/sources.json
(section "household"); credits in docs/CREDITS.md. The TV channel jingles stay original music
(tools/sfx/make_interact_sfx.py tv_ch1..4).

Loops (fridge_hum, microwave_hum, tap_run, bath_run, toaster_tick, kettle_boil, washer_spin) are cut on
steady stretches and cross-faded end-into-start, so they repeat without a seam.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_weapons as bw  # noqa: E402
import numpy as np  # noqa: E402

SR = bw.SR

# freesound id -> (author, uploader id, title). All CC0 1.0 (checked with --verify).
SOURCES = {
    386772: ('ken788', 5768130, 'Open_Fridge.wav'),
    386740: ('ken788', 5768130, 'Close_Fridge.wav'),
    403527: ('LamaMakesMusic', 3012788, 'Fridge_Filled_Open_Close_Bottles.wav'),
    200979: ('NHumphrey', 3430035, 'Refridgerator hum.wav'),
    400682: ('supersnd', 3877322, 'Microwave running stopping'),
    400687: ('supersnd', 3877322, 'Microwave door open'),
    219506: ('JarredGibb', 4056007, 'Microwave Bleeps 01.wav'),
    264152: ('Reitanna', 950925, 'microwave ding.wav'),
    489739: ('ShadowSilhouette', 9306973, 'toaster_up 01.wav'),
    426370: ('pbharri', 7124140, 'Toaster'),
    204103: ('maphill', 573247, 'Kitchen Timer'),
    272232: ('spanrucker', 220835, 'toaster lever'),
    212177: ('OwlStorm', 140737, 'Tap Water 1'),
    16740: ('kijjaz', 26950, 'running water bubbles-02.aif'),
    184304: ('swiftoid', 854782, 'Emptying the Bath Gurgle'),
    168651: ('0XMUSEX0', 3079181, 'BathFill.wav'),
    802695: ('Vrymaa', 13973196, 'Furniture - Drawers open & close'),
    237379: ('squareal', 1502374, 'Cutlery Drawer Closing 01'),
    389757: ('buzbe20', 5111994, 'book hits floor.wav'),
    397548: ('LilMati', 6142149, 'Page Turn 01'),
    136778: ('davidbain', 2207512, 'Page Turn'),
    146805: ('kforetek', 583328, 'Wood Chest Slid.3.wav'),
    615059: ('afectos.de.sonido', 8175772, 'MECHClik_Plastic Button on off remote_SonicAgency.wav'),
    693860: ('Fission9', 9395330, 'CRT TV Switches On'),
    648174: ('Cloud-10', 10403690, 'Turning the TV off'),
    478760: ('f-r-a-g-i-l-e', 8466114, 'Sixties TV Static'),
    454259: ('kyles', 612689, 'tv channel change static blips'),
    274448: ('lorenzgillner', 5169846, 'Toilet Flushing'),
    160691: ('qubodup', 71257, 'Electric Water Kettle Finale'),
    469124: ('Manim8', 4996003, 'Kettle_Switch_On'),
    259706: ('davidbain', 2207512, 'FM Radio Tuning Sweep'),
    379347: ('Leafs67', 2802105, 'Spin Cycle.wav'),
    257958: ('FillSoko', 3025911, 'Light Switch ON / OFF'),
    573654: ('The_Frisbee_of_Peace', 6614920, 'Wooden Chest Open.wav'),
    83134: ('Meg', 95830, 'Manthey-F4.WAV'),
    414260: ('tenkism', 2422703, 'windingOldAlarmClock.wav'),
    214355: ('edhutschek', 2444153, 'Oven door '),
    143619: ('Zabuhailo', 2580450, 'pulling out plugs from bath.wav'),
    180687: ('DapperDaniel', 3363535, 'Curtains'),
    630491: ('jimbo555', 10616645, 'Toilet Lid Close.wav'),
    702997: ('Funky_Audio', 14953219, 'TOONTwang_door stopper twangs_Funky Audio_FASS.wav'),
    248237: ('JarredGibb', 4056007, 'Match - Strike and Light 01.wav'),
    256510: ('HunteR4708', 4772965, 'Gas Start'),
    531566: ('patchytherat', 5911297, 'puddle footsteps.wav'),
    185779: ('txirimiri', 3061860, 'Unrolling a toilet paper roll'),
    181718: ('keweldog', 3153523, 'whistling teapot.wav'),
    445966: ('Breviceps', 9159316, 'Wind-up sound'),
    353108: ('Kinoton', 2247456, 'Clock winding clicks'),
}
bw.FREESOUND.update(SOURCES)

FOLEY = -20.0     # one-shot target loudness (bw.finish K-weighted 100 ms max), a notch under the guns
QUIET = -24.0
LOOP = -26.0


def take(key, t, dur, name, gain=0.0, snap=0.012, fout=None):
    return bw.take(key, t, dur, snap=snap, fout=fout, gain=gain, name=name)


def raw(key, t0, t1, name):
    """A plain stretch of a recording (no transient snap), for loops and beds."""
    x = bw.load(key)
    bw._used.setdefault(name, set()).add(key)
    return x[int(t0 * SR):int(t1 * SR)].copy()


def loop(x, xf=0.25):
    """Seamless loop: the last xf seconds are cross-faded (equal power) into the start."""
    n = int(xf * SR)
    body = x[:-n].copy()
    tail = x[-n:]
    a = np.linspace(0, np.pi / 2, n)
    body[:n] = body[:n] * np.sin(a) + tail * np.cos(a)
    return body


def level(x, target):
    """Loudness-match without the transient trim of bw.finish (loops must keep their exact length)."""
    x = bw.hp(x, 40, 2)
    for _ in range(4):
        x = x * bw.db(target - bw.loud_max(x, 0.4))
    pk = np.abs(x).max()
    return x * (bw.db(-3) / pk) if pk > bw.db(-3) else x


def one(x, lufs=FOLEY, max_len=None):
    return bw.finish(x, lufs, ceil=-2.0, max_len=max_len)


def at(n_sec, *layers):
    """Mix (signal, start seconds, gain dB) layers into one buffer."""
    out = np.zeros(int(n_sec * SR))
    for x, t, g in layers:
        i = int(t * SR)
        seg = x[:max(0, len(out) - i)] * bw.db(g)
        out[i:i + len(seg)] += seg
    return out


# --- designs ---------------------------------------------------------------------------------------------

def kitchen():
    o = {}
    bottles = take(403527, 0.80, 0.6, "fridge_open")
    o["fridge_open"] = one(at(1.6, (take(386772, 0.70, 1.4, "fridge_open"), 0.0, 0.0), (bottles, 0.28, -10.0)))
    o["fridge_close"] = one(at(1.5, (take(386740, 1.26, 1.2, "fridge_close"), 0.0, 0.0), (take(403527, 1.29, 0.5, "fridge_close"), 0.06, -12.0)))
    o["fridge_alarm"] = one(take(219506, 0.0, 1.45, "fridge_alarm", snap=0.0), QUIET)
    o["fridge_hum"] = level(loop(raw(200979, 10.0, 13.3, "fridge_hum")), LOOP)
    o["microwave_hum"] = level(loop(raw(400682, 20.0, 24.3, "microwave_hum")), LOOP + 2.0)
    o["microwave_beep"] = one(take(219506, 0.0, 0.42, "microwave_beep", snap=0.0), QUIET)
    o["microwave_ding"] = one(take(264152, 0.05, 1.05, "microwave_ding"))
    o["microwave_door"] = one(take(400687, 0.15, 1.3, "microwave_door"))
    o["toaster_lever"] = one(at(0.8, (take(272232, 0.03, 0.5, "toaster_lever"), 0.0, 0.0), (take(489739, 1.08, 0.4, "toaster_lever"), 0.12, -6.0)))
    tick = raw(204103, 0.99, 3.01, "toaster_tick")
    o["toaster_tick"] = level(tick[:int(2.0 * SR)], LOOP - 2.0)
    o["toaster_pop"] = one(take(426370, 0.09, 1.2, "toaster_pop"))
    o["toaster_launch"] = one(at(1.6, (take(426370, 0.09, 1.2, "toaster_launch"), 0.0, 0.0), (take(702997, 4.72, 1.4, "toaster_launch"), 0.03, -2.0)))
    o["tap_squeak"] = one(take(212177, 0.74, 0.7, "tap_squeak"), QUIET)
    o["tap_run"] = level(loop(raw(212177, 5.0, 9.3, "tap_run") + 0.35 * raw(16740, 2.0, 6.3, "tap_run")), LOOP)
    o["drain_gurgle"] = one(take(184304, 5.15, 2.4, "drain_gurgle", fout=0.6), QUIET)
    o["drawer_open"] = one(at(1.1, (take(802695, 0.62, 0.8, "drawer_open"), 0.0, 0.0), (take(237379, 0.29, 0.6, "drawer_open"), 0.3, -8.0)))
    o["drawer_close"] = one(at(1.0, (take(802695, 3.07, 0.6, "drawer_close"), 0.0, 0.0), (take(237379, 0.47, 0.4, "drawer_close"), 0.05, -10.0)))
    o["drawer_boing"] = one(take(702997, 0.34, 1.3, "drawer_boing"))
    o["kettle_click"] = one(take(469124, 0.80, 0.4, "kettle_click"), QUIET)
    o["kettle_boil"] = level(loop(raw(160691, 20.0, 24.3, "kettle_boil")), LOOP)
    o["radio_tune"] = one(take(259706, 0.80, 1.4, "radio_tune", fout=0.4), QUIET)
    o["oven_open"] = one(take(214355, 0.47, 1.2, "oven_open"))
    o["oven_close"] = one(take(214355, 2.86, 0.7, "oven_close"))
    return o


def living():
    o = {}
    o["remote_click_1"] = one(take(615059, 0.0, 0.16, "remote_click", snap=0.004), QUIET)
    o["remote_click_2"] = one(take(615059, 0.18, 0.16, "remote_click", snap=0.004), QUIET)
    o["tv_on"] = one(take(693860, 0.20, 1.9, "tv_on", fout=0.5), QUIET)
    o["tv_off"] = one(take(648174, 0.02, 0.42, "tv_off"), QUIET)
    o["tv_static"] = one(at(0.5, (take(454259, 1.70, 0.4, "tv_static", snap=0.0), 0.0, 0.0), (take(478760, 2.0, 0.5, "tv_static", snap=0.0), 0.0, -8.0)), QUIET)
    o["book_slide"] = one(take(146805, 0.05, 0.6, "book_slide"), QUIET)
    o["book_thud"] = one(take(389757, 0.44, 0.5, "book_thud"))
    o["book_open"] = one(at(0.8, (take(397548, 0.03, 0.45, "book_open"), 0.0, 0.0), (take(389757, 2.59, 0.4, "book_open"), 0.22, -10.0)), QUIET)
    o["book_close"] = one(take(389757, 2.59, 0.4, "book_close"), QUIET)
    o["page_flip"] = one(at(0.9, (take(397548, 0.03, 0.45, "page_flip"), 0.0, 0.0), (take(136778, 0.09, 0.45, "page_flip"), 0.3, -2.0)), QUIET)
    o["chest_open"] = one(take(573654, 0.18, 1.4, "chest_open"))
    o["chest_close"] = one(take(389757, 0.44, 0.5, "chest_close"))
    o["curtain_pull"] = one(take(180687, 2.15, 0.7, "curtain_pull"), QUIET)
    o["switch_click_1"] = one(take(257958, 4.10, 0.15, "switch_click", snap=0.004), QUIET)
    o["switch_click_2"] = one(take(257958, 9.62, 0.15, "switch_click", snap=0.004), QUIET)
    o["clock_wind"] = one(take(414260, 0.30, 1.7, "clock_wind"), QUIET)
    # piano: one real upright key (F4), tape-shifted to each of the 8 white keys C4..C5
    f4 = take(83134, 0.0, 2.2, "piano_note")
    for i, semis in enumerate([-5, -3, -1, 0, 2, 4, 6, 7]):
        r = 2 ** (semis / 12.0)
        o["piano_%d" % (i + 1)] = one(bw.varispeed(f4, r, r), QUIET)
    return o


def bathroom():
    o = {}
    o["bath_run"] = level(loop(raw(168651, 20.0, 24.3, "bath_run")), LOOP)
    o["toilet_flush"] = one(take(274448, 0.10, 3.8, "toilet_flush", fout=0.8))
    o["toilet_lid"] = one(take(630491, 0.0, 0.6, "toilet_lid"), QUIET)
    o["plug_pull"] = one(take(143619, 0.25, 0.6, "plug_pull"), QUIET)
    o["washer_spin"] = level(loop(raw(379347, 10.0, 14.3, "washer_spin")), LOOP)
    return o


def milestone_c():
    o = {}
    # the fire: a match strike, then the gas whoomp of the logs catching; out: a soft gas hiss
    o["fire_ignite"] = one(at(2.4, (take(248237, 1.09, 1.0, "fire_ignite"), 0.0, -2.0), (take(256510, 2.92, 1.3, "fire_ignite", fout=0.6), 0.55, 0.0)))
    o["fire_out"] = one(take(256510, 0.18, 1.2, "fire_out", snap=0.0, fout=0.7), QUIET)
    o["puddle_slip"] = one(take(531566, 2.68, 0.5, "puddle_slip"))
    o["paper_unroll"] = one(take(185779, 2.2, 1.6, "paper_unroll", fout=0.5), QUIET)
    o["kettle_whistle"] = one(take(181718, 6.0, 2.6, "kettle_whistle", snap=0.0, fout=0.6))
    return o


def lantern():
    o = {}
    # Lumen's winding key (hallway.lantern): one ratchet click per notch, a fast run of clicks, and the
    # wind-up toy's last turn when the spring is full
    o["key_click"] = one(take(353108, 6.55, 0.09, "key_click", snap=0.004), QUIET)
    o["key_wind"] = one(take(353108, 0.26, 0.62, "key_wind", fout=0.08), QUIET)
    o["key_full"] = one(take(445966, 0.0, 0.75, "key_full", fout=0.12))
    return o


DESIGNS = [kitchen, living, bathroom, milestone_c, lantern]


def manifest():
    p = os.path.join(HERE, "sources.json")
    data = json.load(open(p, encoding="utf-8")) if os.path.exists(p) else {"sources": {}, "files": {}}
    hh = {"note": "Household object sounds built by tools/sfx/build_household.py (file -> source keys).", "sources": {},
          "files": dict(data.get("household", {}).get("files", {}))}   # a partial build keeps the other files' entries
    for sid, (author, _uid, title) in SOURCES.items():
        hh["sources"][str(sid)] = {"author": author, "title": title, "url": "https://freesound.org/people/%s/sounds/%d/" % (author, sid),
                                   "preview": bw._preview_url(sid), "license": bw.CC0}
    for name, keys in sorted(bw._used.items()):
        hh["files"][name] = sorted(str(k) for k in keys)
    data["household"] = hh
    with open(p, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, ensure_ascii=False)


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    if "--verify" in sys.argv:
        bw.FREESOUND.clear()
        bw.FREESOUND.update(SOURCES)
        bw.verify()
        return
    only = [a for a in sys.argv[1:] if not a.startswith("--")]
    pick = [a[4:] for a in sys.argv[1:] if a.startswith("--d=")]   # --d=lantern: only that design (faster)
    for d in DESIGNS:
        if pick and d.__name__ not in pick:
            continue
        for name, x in d().items():
            if only and not any(name.startswith(o) for o in only):
                continue
            x = bw.hp(x, 30, 2)
            dst = bw.export(name, x)
            print("built %-16s %.2fs" % (name, len(x) / SR))
    manifest()


if __name__ == "__main__":
    main()
