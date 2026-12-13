# Weapon sound design (SFX)

Guns, explosions and bullet foley are **real recordings** (CC0, Freesound + Kenney), cut, layered,
EQ'd and loudness-matched by `tools/sfx/build_weapons.py`. Every weapon has its **own sound id and its
own source takes** — no sample is shared between two weapons. Toy sounds that are part of the toy
(monkey cymbals, doll glitter, dino roar, knight sword…) stay as they were (`tools/sfx/make_sfx.py`).

**Listen:** open `assets/audio/sfx/` and play the files below (`<id>_1.ogg … <id>_N.ogg` are the variations
the game picks from at random, never the same one twice in a row).

## Weapon → sound

Design recipe per shot: **mechanical transient** (action, click, snap) + **body** (the real shot) +
**low punch** (a tuned 30–160 Hz thump) + **short room slap/tail** (synthetic small-room impulse;
the game adds the room's own reverb on top). Variations = different takes and layer combinations.

| Weapon (code) | Before (synth) | Now: id / files | Design |
|---|---|---|---|
| Trooper rifle (`trooper.gd`, 9 shots/s) | `rifle` pew | `rifle_trooper_1…5` | AR-15/M16 family: michorvath AR15, qubodup M16 (3 different shots), SuperPhat AR15; M16 bolt/dry-fire clicks as the mechanical snap; 55–110 Hz punch; bedroom slap; brass casings tinkle on 2 of 5 |
| Trooper reload / empty | — | `rifle_reload`, `rifle_dry` | Real M16 foley: mag out, mag in, charging handle (fits the 1.5 s reload); dry click when the mag is empty |
| Grenade throw | `throw` (shared) | `grenade_throw_1…3` | Real grenade pin handling + throw swoosh |
| Grenade blast (r 5.5) | `explosion` | `explo_grenade_1…3` | Small, sharp: three different firecracker/M80 cracks + the same crack tape-slowed as the body + stones debris |
| Tank cannon | `cannon` | `tank_cannon_1…4` | Heavy boom: 69th Field Artillery gun, Excalibur howitzer, real tank shot, 120 mm mortar; metal clank on the shot and breech/shell clank ~0.45 s later; 30 Hz sub |
| Tank shell blast (r 6.5) | `explosion` | `explo_shell_1…3` | Medium: 4 kg TNT blasts (3 takes) + wooden debris clatter + medium-distance tail |
| Tank coax MG (11 shots/s) | `mg` | `tank_mg_1…5` | Fast, chattery 7.62: single shots cut from real AKM bursts, mid-heavy, a little belt/receiver rattle |
| Plane wing guns (13 shots/s) | `plane_gun` | `plane_gun_1…5` | .50 cal Browning: heavier thud than the tank MG (more low end, longer punch) |
| Plane bomb release | `bomb_drop` (shared) | `bomb_release_1…2` | Latch clunk + start of a real falling-bomb whistle |
| Plane bomb blast (r 7) | `explosion` | `explo_bomb_1…3` | Big: three Nox_Sound explosions with debris + a far rolling tail + deep sub |
| Racer rockets | `rocket` | `rocket_launch_1…4` | Real anti-tank missile launches + firework-rocket ignition hiss |
| Rocket blast (r 3.5) | `explosion` | `explo_rocket_1…3` | Medium-small, sharp mid crack: military-video explosions + stones debris |
| Robot laser (14 shots/s) | `laser` beep | `robot_laser_1…5` | Still sci-fi but punchy: high-voltage discharge crack + stun-gun/arc zap + camera-flash capacitor whine read at a falling speed ("pew") + 70–150 Hz punch |
| Robot overheat | `overheat` | `robot_overheat_1…2` | Real steam/air-pressure release + descending charge whine + a metal tick |
| Pirate cork flintlock (popgun) | `cork_pop` | `pirate_flintlock_1…4` | Flint snap (real flintlock lock) → pan fizz (fuse) → black-powder report (.44 black-powder revolver, 4 shots) + a real cork pop for the toy, a wisp of smoke fizz |
| Teddy pillow bazooka | `bomb_drop` (shared) | `pillow_launch_1…3` | Soft: real PVC air-cannon "thoomp" + cushion whump (toy character kept) |
| Toy wreck | `explosion` + `toy_wreck` | `explo_wreck_1…3` (+ `toy_wreck`) | Demolition/IED blasts + wood-panel debris clatter + stones |
| Bullets near you | — | `bullet_whizz_1…3` | Real supersonic crack fly-by + whizz-bys (only for shots passing < 4.5 u from your camera, not your own) |
| Bullet impacts | (none on walls) | `imp_wood/plastic/fabric/tile/metal_1…3` | Kenney impacts per surface (+ the real ball-into-wood thwack for wood, a cloth puff for fabric); props by material, floors by room (tiles in kitchen/bathroom) |
| Jumps (ninja air jump, RC car hop, bed/drawer bounce) | `hop` synth boing (positional, everyone) | `jump_1…3` (+ `drawer_boing`) | **Personal** (2026-12-13, user: the synth boing was annoying in every fight, and personal actions are no one else's business): a soft real push-off (Kenney carpet footstep), played 2D for the player who jumped only (`Sfx.personal`). Bots and other players' jumps are silent |
| Take control / eject / ejection seat | `possess`, `eject`, `whoosh` (positional, everyone) | same files | **Personal**: only the player who took control or ejected hears it (`Sfx.personal`; online the server sends `sfx_own` and each machine plays it for its own players) |
| Clockwork toy death (key pops out: dino, monkey, robot) | `hop` synth boing | `key_pop_1…3` | Real light metal clink (Kenney), positional, -4 dB |
| Teddy slam | `explosion` + `slam` | `slam` only | A plush ground pound, no gun blast |
| Doll glitter, ninja stars, knight, dino, monkey, cutlass | unchanged | `sparkle`, `star_throw`, `sword_*`, `dino_*`, `cymbal`… | Toy character, kept (stars now also hit surfaces with `imp_*`) |

There is no pirate cannon in the game (the pirate has the cork flintlock and a cutlass).
Old ids still work (`Sfx.ALIAS`: `rifle`→`rifle_trooper`, `explosion`→`explo_shell`, …).

## 3D: near / far, and range from weapon power

All in `src/core/sfx.gd` (`CATS` + `PROFILES`, one table):

- **Power** ≈ the weapon's energy. Guns: damage per shot × calibre class (rifle 4, MG/.50 13, energy 5,
  black powder 2, air 0.75, rocket motor 3.5, tank gun 5.25). Blasts: `1.1 × radius³` (blast radius grows
  with the cube root of the charge), passed by `Sfx.explosion(pos, radius, kind)` from `Combat.explode`.
- **`Sfx.range_for(power)`** → `unit_size = 2·√P` (full level up to there, max 40) and
  `max_distance = 26·√P` (silent there, max 520). Inverse-distance law: 4× the energy is heard 2× as far.
  Explosions also get **+3 dB per doubling of the radius**.

| sound | power | unit / max (units) | heard at 5 / 30 / 80 / 180 u (dB, before occlusion) |
|---|---|---|---|
| footstep | 9 | 6 / 78 (callers cap 35–50) | +1 / −18 / silent / silent |
| rifle_trooper | 36 | 12 / 156 | +2.7 / −9.8 / −22.7 / silent |
| robot_laser | 27.5 | 10.5 / 136 | |
| pirate_flintlock | 60 | 15.5 / 201 | |
| tank_mg | 78 | 17.7 / 230 | +3.3 / −5.3 / −16.3 / −33 |
| plane_gun | 91 | 19.1 / 248 | |
| tank_cannon | 236 | 30.7 / 399 | +4.9 / +1.5 / −8.3 / −18.6 |
| explo_rocket (r 3.5) | 47 | 13.7 / 179 | |
| explo_grenade (r 5.5) | 183 | 27.1 / 352 | |
| explo_shell (r 6.5) | 302 | 34.8 / 452 | |
| explo_bomb (r 7) | 377 | 38.8 / 505 | +6.9 / +5.7 / −3.8 / −13.2 (−19.5 at 270 u) |

How it sounds, in plain words:
- **Near**: full, punchy and dry (no distance filtering; the shot's own short room slap).
- **Far**: quieter (−6 dB per doubling of distance, fading to silence at `max_distance`), **duller**
  (Godot's distance high-shelf: −22 dB above 3 kHz for guns, above 1.4 kHz for blasts, growing as the
  sound fades) and **wetter**: the room reverb's send (Ambience's ReverbZone, uniformity 0.6) does not fall
  with distance while the dry sound does — a far MG is mostly the room answering. A rifle is heard up to
  ~150 units; a big blast anywhere in the 220×170 living room (a muffled boom with a long room tail).
- **Behind a wall / big furniture**: one ray from the nearest listener at the start of the sound;
  if blocked, −5 dB and a much lower shelf (muffled).
- **Your own weapon** (one local player): plays 2D, +1.5 dB, dry and steady while you turn the camera.
  Online, the server tags each shot with its owner so the shooter's client gets the 2D version.
- **A blast right next to you**: everything goes briefly muffled (SFX-bus low-pass sweeping back over
  0.35–0.8 s) — a subtle first-person "concussion".
- **Rapid fire in reverberant rooms** (bathroom): only ~5 shots a second of a weapon feed the room
  reverb and each new shot ducks the previous shots' tails by 10 dB. Measured on the SFX bus (MG burst,
  bathroom, 62 u): median dip between shots 10.7 dB vs 7.3 dB without (living room: ~11 dB both).
- **Split-screen**: each view's camera is a listener; Godot plays every 3D sound once, per channel at
  the loudest listener, so each player hears what is near them (own-weapon 2D is single-view only).
- **Panning**: relative to the camera (TPS or FPS), so bots' shots come from their side.

Mix: voices capped at 28 (`MAX_ACTIVE`) + per sound id (guns 6, heavy 3, blasts 4, steps 6); when full,
the lowest priority voice is stolen (blasts 90 > heavy 80 > guns 60 > misc 35 > impacts 25 > steps 10,
minus up to 25 with distance); sounds beyond everyone's `max_distance` don't create a voice. Every voice
is also freed by a timer. The SFX bus gets a compressor (−14 dB, 3:1) and a hard limiter (−0.8 dB).

## Loudness hierarchy and QA

`python -I tools/sfx/build_weapons.py` prints the QA table (`tools/sfx/qa_weapons.json`), measured on the
shipped OGG: loudness = max K-weighted 100 ms loudness (LUFS-like), true peak (4× oversampled).

| family | files | loudness | spread | max TP | attack | length |
|---|---|---|---|---|---|---|
| (existing footstep `step_1`) | 1 | −15.2 | | | | (played at −8…−14 dB) |
| rifle_trooper | 5 | −14.6 | 1.1 dB | −1.6 dBTP | 5 ms | 0.44 s |
| tank_mg | 5 | −14.2 (+0.5) | 0.4 | −1.9 | 4 ms | 0.23 s |
| plane_gun | 5 | −13.0 | 0.7 | −1.4 | 2 ms | 0.29 s |
| robot_laser | 5 | −14.2 (−1) | 0.1 | −1.8 | 1 ms | 0.24 s |
| pirate_flintlock | 4 | −11.7 | 0.1 | −2.8 | report at ~45 ms | 0.74 s |
| rocket_launch | 4 | −11.3 | 0.7 | −1.3 | 3 ms | 1.1 s |
| tank_cannon | 4 | −9.3 (+2) | 0.4 | −0.9 | 7 ms | 1.1 s |
| explo_grenade / rocket | 3+3 | −10.7 (+2) / −9.8 (+1) | ≤1.2 | −0.8 | 3 / 13 ms | 1.2 / 1.6 s |
| explo_shell / bomb / wreck | 3×3 | −9.4 (+3) / −9.8 (+4) / −9.5 (+3) | ≤1.5 | −0.7 | | 1.7 / 2.6 / 2.1 s |
| imp_* / bullet_whizz | 15 / 3 | −17…−21.5 / −17.5 | | | <3 ms | 0.1–0.6 s |

(+n) = the profile dB added in game. Effective near order: footsteps < rifle < MG burst < cannon < big
blast. No file clips (max true peak −0.7 dBTP); guns and blasts are within 20 dB of their peak after
≤1 ms (the flintlock's quiet flint snap ≤10 ms, foley ≤35 ms) and every file ends faded out (most below
−60 dB of their peak, the shortest crack −34 dB in its last 20 ms). Spectra: rifles bright (centroid ~1.6 kHz, 23% above 2 kHz), cannon/blasts
low-heavy but with a 1.5–2 kHz crack for small speakers, laser 4 kHz centroid with real low punch.
77 files, **0.75 MB** (mono OGG q4, 44.1 kHz); 0.17 MB of old synth files removed.

## Rebuild, check, audition

- `python -I tools/sfx/build_weapons.py` — downloads the sources into `tools/sfx/_src/` (gitignored),
  rebuilds every file, writes `tools/sfx/sources.json` (file → source keys, URL, author, licence) and the QA.
  `--qa` re-measures only; `--verify` re-reads every Freesound page and prints the licence.
- Pick new takes: `python -I tools/sfx/freesound.py s "rifle shot"`, then
  `python -I tools/sfx/sfx_probe.py --shots <id>` (transients) or `--img out.png <id>@start:dur …` (spectrograms).
- `tools/sfx/make_sfx.py` no longer makes any gun/explosion sound (it can't overwrite these files).
- In game: `powershell -File tools/shot.ps1 -Scenario sfxboard -Timeout 240 [-Extra "--map=living_room,--record=1"]`
  fires every weapon through its real code path in the bedroom and logs each `[sfx]` play (level, range,
  shelf, priority, occlusion), the range table, near/far at 5/30/80/180/270 u and a voice-cap stress test;
  `--record=1` saves SFX-bus recordings (`shots/sfxboard/rec_*.wav`) of bursts with/without the
  rapid-fire tidying; `--quick=1` skips the weapon tour.
- Online: `powershell -File tools/nettest.ps1 -Port 24707 -Scenario sfxnet` (replicated weapon sounds +
  own rifle as 2D on the client).
