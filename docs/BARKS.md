# Character barks

When you take a toy (or start as a soldier), it talks: it greets you, cheers its kills, yelps when hit,
grumbles when it is about to break, jokes when you stand still, and says goodbye when you leave. Every
toy is voiced by its story character, so the cast stays the same in matches and in the story. Every line
exists in English and in French (natural French, adapted, not translated word for word), spoken by the
same designed voices as the story dialogue (docs/VOICE.md), French by the native French actors.

## 1. Who speaks

| Kind | Character | Personality in barks |
|---|---|---|
| teddy | **Bramble** | sleepy gentle worrier: naps, honey, apologises after a kill, yawns when idle |
| doll | **Coco** | diva: every fight is a show ("And... scene."), demands flowers, hates hair damage |
| dino | **Gobble** | shy and hungry: "Rawr! ...Did that count?", snacks, tiny arms |
| knight | **Sir Wobblesworth** (FR Sire Bancal) | pompous old knight: "thou", huzzah, leans heroically, never falls (falls) |
| monkey | **Clash** | jittery, can't stop clashing, sorry / not sorry |
| ninja | **Hush** (FR Chut) | whispers one to four words ("Rest." "You did not see me.") |
| pirate | **Captain Corkbeard** (FR Barbe-Bouchon) | booming pirate, terrified of the plughole |
| robot | **Seven** (FR Sept) | polite, literal, formal ("Target neutralised. Politely."); overheat = his "reload" |
| racer | **Dash** | hyper, counts seconds and records, hates parking |
| plane | **Skylark** (FR Alouette) | dreamy, wistful, wonders how far the sky goes |
| tank | **Brick** (FR Brique) | grumpy veteran under the sofa, one-word kills, secretly fond of you |
| trooper (matches) | **the Sergeant**, **the Corporal**, **the Rookie** | by participant id (`id % 3`): gruff drill sergeant; big gung-ho laughing corporal (new voice); plucky nervous young woman who read the manual twice (new voice) |
| trooper (story) | **Pip** | the hero: earnest, eager |

The kind-to-character mapping was checked against the story data (`assets/story/chapters/*.json` and
`side/*.json` `toys[].id/type`, `assets/story/cast.json` `look`): it matches everywhere (teddy = bramble,
doll = coco, dino = gobble, knight = wobble, monkey = clash, ninja = hush, pirate = corkbeard,
robot = seven, racer = dash, plane = skylark, tank = brick). Nothing differs.

The Corporal and the Rookie are new voices, designed from a description by Qwen3-TTS VoiceDesign like the
story cast, in English and separately in French (native French takes): `tools/barks/cast_extra.json`.
Sarge and Pip reuse their story voices.

Story mode: only what **you** control talks (your toy, or Pip). Story enemies (the Dimmed) stay silent:
a Dimmed teddy cracking Bramble's jokes would break the story.

## 2. Events

| Event | When (decided on the authority) | prio | cooldown / chance | heard with "Less" |
|---|---|---|---|---|
| `possess` | a player takes the toy (`Match.possess`) | 70 | 4 s / 100 % | yes |
| `leave` | the player leaves it (`Match.eject`, not when it is wrecked) | 40 | 4 s / 80 % | no |
| `kill` | its controller knocks over a soldier or wrecks a controlled toy (`Pawn.destroy` -> killer) | 80 | 2 s / 85 % | yes |
| `streak` | a second kill within 4 s, or every 3rd kill of a life | 90 | 4 s / 100 % | yes |
| `hit` | health went down (polled) | 35 | 2.5 s / 50 % | no |
| `low_health` | health went under 30 % (once, again after healing above 60 %) | 65 | 15 s / 100 % | yes |
| `death` | the pawn is destroyed | 95 | always | yes |
| `attack` | fire pressed: a non-verbal effort | 15 | 4 s / 30 % | no |
| `special` | the toy's special fired (its cooldown jumped: grenade, slam, bag / kick, roar, dash, slash, bombs, hop) or a held ability pressed (shield, hover, tank MG) | 45 | 5 s / 70 % | no |
| `near_miss` | an enemy hitscan shot passed close without hitting (`Combat.hitscan`) | 30 | 8 s / 60 % | no |
| `jump` / `land` | left the floor going up / landed after > 0.45 s in the air (non-verbal; not plane, tank) | 10 | 3 s / 35-45 % | no |
| `reload` | trooper reload, pirate reload, robot overheat | 40 | 6 s / 70 % | no |
| `idle` | standing still with no input for 14 s, then every 22-34 s (x2 with "Less") | 20 | own timer | yes |
| `flag_take` / `flag_capture` / `flag_return` | CTF (`mode_ctf.gd`), the soldier who did it | 85 / 90 / 75 | 3 s | yes |
| `zone` | KOTH: the zone changes hands, one of the new holders (`mode_koth.gd`) | 70 | 15 s | yes |
| `win` / `lose` | match end, every controlled pawn (`Match._bark_outcome`) | 100 | always | yes |

Non-verbal sounds (marked `nv` in `tools/barks/lines.json`) are mixed into the pools: efforts
("Hnnf!", "Hup!"), pain ("Oof!", "Ow!"), laughs ("Har har har!", "Hee hee hee!"), gasps ("Whoa!"),
yawns and sighs ("Yaaawn...", "Haaaah..."), hums ("Hum hum hum, tra la la..."), Seven's "Bzzt!" and
"Beep. Boop.", Gobble's "Rawr!".

## 3. Lines per character

| voice | take | kill | streak | hit | low | death | attack | special | miss | jump | land | reload | idle | flag | cap | ret | zone | win | lose | leave | total (non-verbal) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| bramble | 4 | 5 | 3 | 4 | 3 | 3 | 3 | 3 | 3 | 2 | 2 | - | 5 | - | - | - | 2 | 3 | 3 | 3 | 51 (13) |
| coco | 4 | 5 | 3 | 4 | 3 | 3 | 3 | 3 | 3 | 2 | 2 | - | 5 | - | - | - | 2 | 3 | 3 | 3 | 51 (10) |
| gobble | 4 | 5 | 3 | 4 | 3 | 3 | 3 | 3 | 3 | 2 | 2 | - | 5 | - | - | - | 2 | 3 | 3 | 3 | 51 (15) |
| wobble | 4 | 5 | 3 | 4 | 3 | 3 | 3 | 3 | 3 | 2 | 2 | - | 5 | - | - | - | 2 | 3 | 3 | 3 | 51 (11) |
| clash | 4 | 5 | 3 | 4 | 3 | 3 | 3 | 3 | 3 | 2 | 2 | - | 5 | - | - | - | 2 | 3 | 3 | 3 | 51 (16) |
| hush | 4 | 5 | 3 | 4 | 3 | 3 | 3 | 3 | 3 | 2 | 2 | - | 5 | - | - | - | 2 | 3 | 3 | 3 | 51 (16) |
| corkbeard | 4 | 5 | 3 | 4 | 3 | 3 | 3 | 3 | 3 | 2 | 2 | 2 | 5 | - | - | - | 2 | 3 | 3 | 3 | 53 (11) |
| seven | 4 | 5 | 3 | 4 | 3 | 3 | 3 | 3 | 3 | 2 | 2 | 2 | 5 | - | - | - | 2 | 3 | 3 | 3 | 53 (11) |
| dash | 4 | 5 | 3 | 4 | 3 | 3 | 3 | 3 | 3 | 2 | 2 | - | 5 | - | - | - | 2 | 3 | 3 | 3 | 51 (12) |
| skylark | 4 | 5 | 3 | 4 | 3 | 3 | 3 | 3 | 3 | - | - | - | 5 | - | - | - | 2 | 3 | 3 | 3 | 47 (10) |
| brick | 4 | 5 | 3 | 4 | 3 | 3 | 3 | 3 | 3 | - | - | - | 5 | - | - | - | 2 | 3 | 3 | 3 | 47 (9) |
| sarge | - | 4 | 3 | 4 | 2 | 3 | 2 | 3 | 3 | 2 | 2 | 3 | 4 | 2 | 2 | 2 | 2 | 3 | 3 | - | 49 (8) |
| corporal | - | 4 | 3 | 4 | 2 | 3 | 2 | 3 | 3 | 2 | 2 | 3 | 4 | 2 | 2 | 2 | 2 | 3 | 3 | - | 49 (12) |
| rookie | - | 4 | 3 | 4 | 2 | 3 | 2 | 3 | 3 | 2 | 2 | 3 | 4 | 2 | 2 | 2 | 2 | 3 | 3 | - | 49 (12) |
| pip | - | 4 | 2 | 4 | 2 | 2 | 2 | 3 | 3 | 2 | 2 | 3 | 4 | - | - | - | - | - | - | - | 33 (10) |

**737 lines per language, 1,474 clips** (176 of the 737 non-verbal). Soldiers have no take / leave lines (they are what you start as); flags only for soldiers (only soldiers carry flags); no jump / land for the plane and the tank; reload only where the game has one (soldier, pirate, robot overheat); Pip (story only) has no objective / outcome lines.

All lines: `tools/barks/lines.json` (`voices.<voice>.events.<event>` = `[delivery, English, French]`,
plus `"nv"` for a non-verbal sound). Delivery picks the voice's reference take (neutral / loud / soft).

## 4. Rules (src/core/barks.gd)

- **Decide on the authority, play everywhere.** The server (or the offline game) polls the controlled
  pawns at 20 Hz for edges (damage, low health, floor, fire / special / reload, stillness) and is told
  of possess / leave, deaths, kills, near misses, flags, zones and the outcome. It applies the per-pawn,
  per-event cooldown and chance, "one voice per pawn" (a lower-priority bark never cuts the current one),
  a global rate limit (6 barks per 2 s across the match below priority 80), and picks a variant that is
  not one of the last 3 of that voice and event. Online, the choice is sent to every client
  (`Fx "bark"`: net id, voice, event, variant, position), so **every peer hears the same variant**; a
  client whose language lacks that variant (a clip that failed QA) plays the next one.
- **Playback, per machine.** The pawn a local player controls plays 2D (`AudioStreamPlayer`, -2 dB);
  every other pawn plays positionally (`AudioStreamPlayer3D` following the pawn, unit size 14, silent at
  95 units, distance low-pass), so an enemy's line tells you where it is. Bots bark too. Split-screen:
  each local player's own pawn is 2D. At most 1 other-pawn bark at a time (+0.35 s between them below
  priority 80), priority stealing (a higher-priority one cuts it); own barks get +30 priority. Everything goes to the **Voice** bus
  (Settings > Audio > Voices).
- **Settings > Audio > Character chatter**: Full / Less / Off (`Settings.chatter`, saved, FR "Répliques
  des personnages : Toutes / Moins / Non"). Less keeps the big moments (column above) and halves idle quips.
- **Story dialogue wins.** While the dialogue box talks (scene or radio), new barks are skipped and the
  playing ones are cut.

## 5. Face hook (for the faces lane)

- `Pawn.bark_started(event: String, clip_len: float, envelope: String)`: emitted on every machine that
  plays a bark on that pawn. `envelope` = mouth openness at **30 Hz**, one hex digit per frame
  (`0` closed .. `f` wide open; RMS -45..-12 dBFS), computed at build time: no runtime audio analysis.
- `Pawn.speaking_level() -> float`: 0..1, the envelope at the current time (0 when silent). Read it
  every frame to open the mouth.
- `Face.voice` (0..1): added to the mouth opening in `Face.update()`; `Barks` sets it from
  `speaking_level()` every frame while the pawn talks (via `death_face()`, or the trooper's `_face`).
- Expressions: on `kill`, `streak`, `win`, `zone`, `flag_take`, `flag_capture`, `possess` Barks sets
  `Face.mood = 0.8` for the clip (only if mood was 0, and puts it back); `near_miss` startles
  (`Face.hurt >= 0.5`). Hits, low health and death already show on the faces (hurt, tired, dazed).
- Face v2 only needs `speaking_level()` (or the signal's envelope) and can drop `Face.voice`.

## 6. Regenerate

```powershell
$py = "C:/wamp64/www/toybox-voice/tools/voice/.venv/Scripts/python.exe"   # the one voice venv (docs/VOICE.md)
& $py tools/barks/generate_barks.py              # resumable: only changed lines are redone
& $py tools/barks/generate_barks.py --voice bramble --lang fr
& $py tools/barks/generate_barks.py --report     # totals, manifests, index; no GPU
& $py tools/barks/showcase.py                    # tools/barks/out/barks_showcase.mp3 (~90 s reel)
# then let Godot import the new clips (tools/shot.ps1 does it before every run)
```

Pipeline per line (reusing `tools/voice/generate.py`): Qwen3-TTS Base clones the voice's reference take
for the line's delivery **in the line's language** (French lines clone `refs/<voice>_<delivery>_fr.flac`,
designed in French; never the English takes) -> QA -> up to 4 takes, best kept -> trim -> -18 LUFS, peak
-1 dBFS -> Ogg Vorbis mono 24 kHz q2 -> envelope.
QA: spoken lines get the story check (faster-whisper large-v3 transcript vs text with numbers spelled,
silence, duration, clipping, speaker similarity) plus a bark length limit (3.2 s, idle 5 s) and, for French
lines of 1 s or more, Whisper language ID with `language=None`: P(fr) < 0.5 is a fault (retried).
Non-verbal lines get a relaxed check: length 0.12-2.5 s (idle / death / lose 5 s), not silent, not clipped.

GPU sharing: the generator takes `C:/wamp64/www/gpu.lock` (lane, PID, start time), waits while another
live PID holds it or while the game / a Godot game runs, runs below normal priority with the RAM / VRAM
watchdog (14 GB / 10.5 GB) of generate.py, saves after every batch and resumes.

Files:

| Path | What | Git |
|---|---|---|
| `tools/barks/lines.json` | every line, EN + FR, delivery, nv | yes |
| `tools/barks/cast_extra.json` | the two new soldier voices | yes |
| `tools/barks/generate_barks.py`, `showcase.py` | generator, listening reel | yes |
| `tools/barks/state.json`, `report.json` | per clip hash + QA (transcript, P(fr), length, envelope), totals | yes |
| `tools/voice/refs/corporal_*.flac`, `rookie_*.flac` | the new designed reference takes | yes |
| `assets/barks/<lang>/<voice>/<key>.ogg` | the clips (`key` = md5("voice\|event\|English")[:10]) | yes |
| `assets/barks/<lang>/<voice>.json` | manifest: event -> slots in lines.json order, `[key, seconds, envelope]` or `null` | yes |
| `assets/barks/index.json` | variants per voice and event (the authority's choice range) | yes |
| `tools/barks/out/` | logs, showcase | ignored |

## 7. Sizes and memory

Full run 2026-12-13 (Qwen3-TTS 1.7B Base + faster-whisper large-v3, RTX 3060, shared with the radio lane
through gpu.lock): 1,474 clips in about 2 h of GPU time (4.4 s per clip average, retries included).

| | English | French |
|---|---|---|
| lines | 737 | 737 |
| passed QA | 734 | 724 |
| shipped but flagged | 3 (two long monkey laughs, Gobble's "Rawr. Rawr? Hmm..." heard as "Rar") | 13 (interjections Whisper cannot place: "Mayday !", "Hourra !", "Palsambleu !", "Boum ! Ha ha !", "Hé ! Aïe !", "Allez, allez, allez..."; all heard correctly or nearly) |
| failed (not shipped) | 0 | 0 (two French lines were reworded and redone: "Bis ! Bis !" -> "Une autre ! Une autre !", "Mon hélice tousse..." -> "Mon hélice crachote...") |
| speech | 24.0 min, 1.96 s per clip | 25.5 min, 2.07 s per clip |
| on disk (`assets/barks/<lang>/`, Ogg q2 + manifests) | 9.39 MB | 9.68 MB |

- **French accent check**: Whisper language ID (`language=None`) on every French spoken line of 1 s or
  more (513 clips): mean P(fr) 0.974; on lines of 5+ words, per voice, means 0.95 (corporal, rookie) to
  0.996 (seven); low values only on interjections and loan words ("Mayday !", "Hé ! Aïe !").
- **Package**: +19.1 MB to the export (both languages; one language per build halves it).
- **Memory** (measured in game): a loaded clip costs ~13-26 KB of static memory, a voice manifest ~50 KB.
  At most 6 clips are cached (LRU) and a manifest is dropped 4 s after no pawn of that voice is near a
  local listener; the Barks script ~100 KB. Instrumented in a 40 s bots match (budget scenario): Barks'
  own allocations stay under ~0.5 MB at any time. Clips load synchronously (~8 KB each): Godot's
  threaded loader cost 37 MB of static memory on first use in a headless test, so it is not used.
- Every other script reaches Barks through `Match` (`on_pawn_dying`, `bark`, `bark_near_miss`,
  `bark_remote`): a direct `Pawn -> Barks` reference cost ~2 MB of static memory in budget -Low.
- Barks use their own `RandomNumberGenerator`, so a seeded match plays out the same with them.
- **budget -Low**: see the report of this lane: main measured 168.4-169.4 MB static (5 runs, limit 170),
  with barks 170.4-171.5 MB (FAIL by 0.4-1.5 MB). With the Barks node present but not processing:
  169.5 / 170.5. Barks' own instrumented allocations do not account for the whole gap; the rest was
  not found.

## 8. Checks

`tools/shot.ps1 -Scenario barks -Headless -Timeout 600` (`src/dev/barks_scenarios.gd`): for every kind and
the soldier voice, in English then French, takes control and forces every event the voice has, and checks
that a clip of that voice in that language plays; cooldowns (20 hits / 20 attacks in a row -> at most one
bark each), the global rate limit, no repeat within the last 3 variants, a whole voice loaded then freed
after 4 s unused (static memory), story dialogue blocking barks (and barks again after it), story mode
voices (Pip; the Dimmed silent), chatter Off / Less.

Last run: **BARKS CHECK OK**: EN 192 / 192 and FR 192 / 192 events played a clip of the right voice and
language (11 toys + the soldier); 20 hits -> at most 1 bark; 11 toys idling at once -> 6 barks (rate
limit); 40 picks, no repeat within 3; corkbeard's whole bank loaded then gone after 4 s (no clip left,
static back down); dialogue talking -> skipped, after -> played; story soldier = Pip, a Dimmed teddy
silent; chatter Off / Less respected.
