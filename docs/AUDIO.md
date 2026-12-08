# Music & adaptive audio

How Toybox Takeover's soundtrack was made, how the game plays it (`MusicDirector`, `Game.music`), and how
to add a track. Sound effects are in `docs/SFX.md`, room ambience in `docs/LIGHTING.md`.

## What the research says

- **Split music by context, keep one identity.** Menus, lobby, match, final minute and results each get their
  own cue; a recurring palette (marching snare, brass, glockenspiel: the toy-soldier sound) ties them together.
  Party games keep energy up with tempo (match cues 100–180 BPM here) and contrast, not volume.
- **Hybrid adaptive music** (Phillips, GDC 2021): *horizontal re-sequencing* for state changes (menu → match →
  hurry → results) and *intensity layers or pairs* inside a state. Going up should be quick (next bar), coming
  down slow (after a quiet spell, on a phrase line), with a minimum stay so the music does not flip-flop.
- **Timed matches** mark time musically: a start signature, a clear "one minute left" change, a final cue.
- **Toy timbres get tiring.** Glockenspiel, toy piano, whistles and kazoo sit in the 2–5 kHz band the ear is most
  sensitive to: use them as accents, keep loops long (most here are 60–90 s of loop plus an intro played once),
  rotate several tracks with a no-repeat shuffle, and leave the humour mostly to the sound effects.
- **Loudness.** Console/handheld guidance ranges from −24 LUFS (whole-game, console) to −16/−18 LUFS
  (portable); true peak ≤ −1 dBTP. Every music file here is mastered to **−17 LUFS integrated, TP ≤ −1 dBTP**,
  stingers to −15 LUFS (a little louder, they are short), then trimmed by bus faders in game.
- **Ducking.** Duck music under the announcer (a sidechain compressor on the music bus keyed by the voice bus),
  dip and low-pass it on pause.
- **Seamless loops** are cut on bar lines; the loop end is crossfaded into the audio just before the loop start,
  so the jump is the original audio, and checked by measurement (no click, no level step, no beat stumble).
- **ACE-Step 1.5 prompting.** Comma-separated tags for genre, instruments, mood and production; tempo and key go
  in the metadata (`bpm`, `key`), not the caption; `instrumental=true`; 30–180 s works best. The tempo is
  guidance: measure it (a "160 BPM" ska take came out at 152–155). Never name existing works or artists.

Sources: [ACE-Step 1.5 tutorial](https://github.com/ACE-Step/ACE-Step-1.5/blob/main/docs/en/Tutorial.md) ·
[ACE-Step 1.5 inference](https://github.com/ACE-Step/ACE-Step-1.5/blob/main/docs/en/INFERENCE.md) ·
[Phillips, hybrid horizontal/vertical structure (GDC 2021)](https://www.gamedeveloper.com/game-platforms/hybrid-horizontal-vertical-structure-for-game-music-composers-from-spyder-to-sackboy-gdc-2021-) ·
[Phillips, the timed challenge pt 2](https://www.gamedeveloper.com/audio/video-game-music-composers-the-timed-challenge-pt-2-) ·
[Adaptive audio in menus](https://www.gamedeveloper.com/game-platforms/adaptive-audio-in-menus-game-development-s-untapped-opportunity) ·
[Balancing playfulness and sincerity (Toem)](https://www.gamedeveloper.com/design/balancing-playfulness-sincerity-chill-beats-toem) ·
[GANG IESD mix recommendations v03.02](https://www.audiogang.org/wp-content/uploads/2015/04/IESD-Mix-Ref-Levels-v03.02.pdf) ·
[Notes from the mix: Prototype 2](https://www.gamedeveloper.com/audio/notes-from-the-mix-i-prototype-2-i-) ·
[Sound On Sound, Duck Tales](https://www.soundonsound.com/techniques/duck-tales) ·
[Godot: sync gameplay with audio](https://docs.godotengine.org/en/stable/tutorials/audio/sync_with_audio.html) ·
[Godot AudioStreamOggVorbis](https://docs.godotengine.org/en/latest/classes/class_audiostreamoggvorbis.html) ·
[Godot Ogg loop source](https://github.com/godotengine/godot/blob/master/modules/vorbis/audio_stream_ogg_vorbis.cpp) ·
[Godot AudioEffectCompressor (sidechain)](https://docs.godotengine.org/en/latest/classes/class_audioeffectcompressor.html).

## The soundtrack (38 files, 52.8 MB, OGG Vorbis q5, 44.1 kHz stereo)

Everything is original, generated locally with ACE-Step 1.5 from tag prompts (no references to existing
music), two takes per prompt, the better take kept by measurement. Prompts, tempo, key and seeds of every
take: `tools/music/prompts.json`; measurements of every take: `tools/music/takes.json`. Listen in game: **Credits → Music Jukebox**
(button, `J` or gamepad `Y`).

| id | where it plays | title | bpm | key (measured) | file / loop (s) | LUFS | TP |
|---|---|---|---|---|---|---|---|
| menu_main | main menu | Toybox March (main theme) | 116 | F major | 101 / 35–101 | −17.1 | −3.1 |
| menu_lobby | match setup, lobby, online, editor | Picking Teams | 96 | F major | 92 / 12–92 | −17.0 | −3.2 |
| bedroom_a_calm / _intense | bedroom, set A | Bedroom Parade | 120 | F♯ minor / A | 86 / 116 | −17.0 | −2.2 / −3.5 |
| bedroom_b_calm / _intense | bedroom, set B | Wind-Up Shuffle / Wind-Up Rumble | 128 | D / A major | 111 / 106 | −17.0 | −4.0 / −4.4 |
| kitchen_a_calm / _intense | kitchen, set A (swing) | Diner Swing / Pots and Pans Big Band | 135.7 | F major / minor | 117 / 123 | −17.0 | −1.6 / −2.6 |
| kitchen_b_calm / _intense | kitchen, set B (funk) | Fridge Funk / Frying Pan Funk | 107 | A minor / C major | 87 / 123 | −17.0 | −2.3 / −1.4 |
| bathroom_a_calm / _intense | bathroom, set A (surf) | Bubble Lounge / Bathtub Surf | 154 | E minor / E | 106 / 117 | −17.0 | −1.8 / −2.5 |
| bathroom_b_calm / _intense | bathroom, set B (ska) | Rubber Duck Ska / Splash Attack Ska | 153 | G major | 80 / 110 | −17.1 | −1.4 / −2.9 |
| living_a_calm / _intense | living room, set A | Sofa Mountain Expedition / Battle of the Big Rug | 136 | D minor / A minor | 101 / 120 | −17.0 | −2.0 / −4.2 |
| living_b_calm / _intense | living room, set B | Fireside Adventure / Charge of the Toy Brigade | 128 | C major / E minor | 96 / 106 | −17.0 | −4.2 / −4.8 |
| night_a_calm / _intense | any room at night, set A | Tiptoe Lullaby / Midnight Music Box Chase | 100 | A minor | 102 / 108 | −17.0 | −1.9 / −1.7 |
| night_b_calm / _intense | any room at night, set B | Moonlit Sneak / Spy Toys After Dark | 110 | D minor / F major | 110 / 68 | −17.0 | −2.1 |
| hurry_a / hurry_b | final minute or match point | Last Minute Galop / Countdown Surf | 168 / 180 | A minor / B minor | 67 / 53 | −17.0 | −3.0 / −5.3 |
| results_win / results_lose | results screen (win or draw / loss) | Medal Parade / Back in the Toybox | 105 / 91 | G / C major | 54 / 59 | −17.0 | −3.3 / −3.6 |
| credits | credits page | Goodnight, Toybox | 88 | D major | 145, whole piece | −16.9 | −4.4 |
| sting_start, _lead, _lead_lost, _flag_taken, _flag_captured, _possess, _victory, _defeat, _draw, _loading, _hurry | stingers | 0.9–6 s each | — | — | — | −15 (possess, loading −16.5) | ≤ −1.0 |

Two tracks of a set share key and tempo (the bathroom B calm take and the night B and bathroom A battle takes were
time-stretched by 0.5–1.3 % with rubberband to match their partner). Exact numbers per file: `tools/music/qc.json`.

## How the director behaves

`src/core/music_director.gd` (`class_name MusicDirector`, created by the `Game` autoload as `Game.music`),
metadata table `src/core/music_tracks.gd` (`MusicTracks.TRACKS`, generated: file, title, role, theme, night,
set, intensity, bpm, first downbeat, loop start/end, length, LUFS, key).

- **Contexts.** `MainMenu._enter` reports each screen: Home / Title / Settings → main theme (it resumes at the bar
  where it was left), setup / local lobby / online → lobby loop, Credits → credits piece (a short dwell avoids
  thrashing on quick back-and-forth). The room editor uses the lobby loop. `Game.start_match` fades the menu out
  under a drum-roll sting while the room loads.
- **Match.** `Match._ready` → `match_started`: the pool is the room's sets (`MapBuilder.theme_of(room)`; unknown
  themes fall back to the bedroom) or the night sets when `time_of_day == "night"`; a shuffle bag picks the set
  without repeating the last one. Start sting ("Ready, Set, Go!") then the calm track. After ~4.5 minutes in a calm
  moment the match rotates to the other set of its pool (3 s crossfade).
- **Intensity** (every 0.25 s, the busiest local player counts in split-screen): heat from damage taken (+0.25),
  firing (+0.05 per tick), kills (+0.3), decaying with a 7 s time constant; + 0.12 per enemy within 28 m (max 4);
  + 0.3 while a CTF flag is carried, + 0.25 while the hill is contested; + 0.2 when the score is close past half
  the limit. ≥ 0.6 → battle track on the **next bar**; back to calm after 9 s below 0.32 and at least 16 s of
  battle, on the next **4-bar** line. The switch is synced: the new track starts silently at the position that
  puts its bar line (same place in an 8-bar phrase, inside its loop) on the current track's bar line, then an
  equal-power crossfade of 1 bar (up) or 2 bars (down).
- **Final minute / match point.** With 1 minute or less left on a clock of 2 minutes or more, or when the leader is within 10 %
  of the score limit: "One Minute Left!" sting on the next beat, then a hurry cue (shuffle of two) for the rest.
- **Stingers** play on the next beat of the bed, which ducks 5 dB (2 dB under the possession sparkle):
  lead gained / lost (your team or you in free-for-all; 20 s cooldown), flag taken (any flag picked up), flag
  captured (yours) or "uh-oh" (theirs), possession of a toy by a local player (quiet, 30 s cooldown). Small
  stingers never stack on a bigger one. Events are polled from replicated state, so online clients get them too.
- **End.** `Match._announce_end` → `match_ended(outcome)`: victory / draw / defeat sting, then the results loop
  (win or draw → Medal Parade, loss → Back in the Toybox).
- **Ducking & mix.** Beds at −3 dB on the Music bus (the Music slider), 1.5 dB lower in matches. Measured in a
  10-bot fight with the listener in the action (`music --balance=30`, default sliders, after the trim): SFX bus
  peaks p50 −18.6 dB, p90 −13.2, max −6.5 (blasts); music bus p50 −20.0, p90 −15.7, max −12. Gunfire sits about
  2 dB over the bed, blasts about 6 dB over its peaks (and duck it when close): audible, not fighting. A compressor on the Music bus is keyed by
  the Voice bus (threshold −26 dB, ratio 3, release 0.5 s): the announcer ducks the music. When a blast next to
  the listener muffles the SFX bus (`Sfx._concussion`), the music follows: up to −5 dB and a low-pass to 2.6 kHz.
- **Pause** (tree paused, or the pause menu open online): the music low-passes to 650 Hz and dips 6 dB in 0.35 s.
- **Memory.** Streams load on demand (`load_track`), at most two beds and two stingers at once, and are released
  when a fade ends; Ogg Vorbis is decoded while playing (about 2 MB of compressed data per loaded bed).
  Headless servers play nothing.

### Seamless loops in Godot 4.7

Godot's end-of-file Ogg loop is not trimmed to the last granule (a few ms of codec padding would play at every
loop), so the director uses **beat-count looping**: `load_track` sets `loop_offset = loop_start` and
`bpm`/`beat_count` so that `beat_count * 60 / bpm` lands exactly on the loop-end frame. Godot then jumps there
sample-accurately and *adds* the next 256 frames past the loop end on top of the loop start with a fade-out:
the build makes that part digital silence. `build.py` crossfades the last beat before the loop end into the beat
before the loop start, so the jump plays the original audio. The `music` scenario checks the wrap in the engine
(position after the jump within 10 ms of the expected one).

## Adding a track

1. Compose with the music-composer MCP (`instrumental=true`, `variations=2`, `name="toybox_<id>"`): tags for
   genre, instruments, mood, production; `bpm` and `key` as parameters; 120–135 s for a match track, 10 s for a
   stinger. For a set, compose the calm and the battle version with the same bpm and key.
2. Measure the takes: `python tools/music/report.py --bpm <bpm> "G:/Mon Drive/Reels/music/toybox_<id>_v1.mp3" ...`
   (LUFS, true peak, clipping, tempo grid residual and drift, key, intro / body / outro bars, silent gaps, ending,
   best loop). Prefer low grid residual, a long loop with a high similarity score, and matching keys in a set.
   For stingers: `python tools/music/sting_env.py <files>` prints the envelope to choose a cut.
3. Add an entry to `tools/music/tracks.json`: `id`, `src`, `kind` (`loop` | `sting`), `bpm`, `role`
   (`menu` `lobby` `credits` `match` `hurry` `results` `sting`), `title`; for match tracks `theme` (room theme)
   or `night: true`, `set`, `intensity` (0 calm, 1 battle). Options: `stretch_to` (bpm, to match a partner),
   `loop_bars`, `min_bars`, `start_bar`, `end_bar`, `xfade_beats`, `lufs`, `cut` + `fade_out` (stingers).
4. `python tools/music/build.py` (only changed entries; `--all` to redo everything): writes
   `assets/audio/music/toybox_<id>.ogg`, `src/core/music_tracks.gd` and `tools/music/qc.json`, and prints per
   track the loudness, true peak, loop and seam checks (sample jump vs. the track's 99th percentile, 5 ms level
   step, beat lag of the folded onset pattern: keep it within ±6 ms).
5. Add the French title to the `# --- music / jukebox` block of `tools/i18n/make_csv.py` and run it.
6. Run `powershell -File tools/shot.ps1 -Scenario music` and read `shots/music/stdout.txt` (`PASS`/`FAIL`,
   `[music]` decisions); `-Extra "--map=kitchen"` checks one room; `"--balance=40"` logs Music vs SFX bus peaks
   in a 10-bot fight.

New room themes get music by adding a set with that `theme`; until then they fall back to the bedroom sets.
