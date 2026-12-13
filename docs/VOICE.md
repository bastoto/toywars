# Voice acting (story dialogue)

Every story line (chapters 1-7, side quests, Grandpa's notes) is spoken by a synthetic voice actor
in English and in French. The audio is generated **offline, on this PC**, by open-weight models;
nothing is generated at runtime and no online service, account or API key is involved. The game's
language setting picks the set. Lines without a clip keep the old syllable mumble.

## 1. The model and why

**Qwen3-TTS 1.7B (12 Hz)** by the Qwen team (Alibaba), released January 2026.
Licence: **Apache-2.0** for the code ([github.com/QwenLM/Qwen3-TTS](https://github.com/QwenLM/Qwen3-TTS))
and the weights (Hugging Face model cards `Qwen/Qwen3-TTS-12Hz-1.7B-Base` and
`Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign`): commercial use and shipping the generated audio are allowed.
Downloaded once from Hugging Face without an account (about 9 GB in `%USERPROFILE%\.cache\huggingface`).

Two checkpoints are used:
- **VoiceDesign** creates a voice from a written description ("a big, gentle, low and warm male
  voice, slow, sleepy..."). This is how every character is cast: **no recording of any real person is
  used anywhere**, and no voice is cloned from a person.
- **Base** then speaks every line by cloning the designed reference take (in-context mode), so each
  character keeps one timbre over hundreds of lines. Each language has its own reference takes (see
  "French" below).

| Option considered | Licence | EN + FR | Expressive | Verdict |
|---|---|---|---|---|
| **Qwen3-TTS 1.7B** | Apache-2.0 | yes (10 languages) | very: text-aware prosody, designed voices, delivery from the reference take | **chosen** |
| Chatterbox Multilingual (Resemble AI) | MIT | yes | good (exaggeration knob) | needs a reference clip per voice and has no voice design; its built-in voices are few. Strong second choice. |
| Kokoro-82M | Apache-2.0 | EN many voices, FR a single female voice | flat-ish, no emotion control | cannot cast 17 French characters |
| Piper | MIT (voices vary, many from real speakers) | yes | flat | too robotic for story acting |
| XTTS-v2 (Coqui) | **CPML, non-commercial** | yes | good | excluded (licence) |
| F5-TTS | weights **CC-BY-NC** | yes | good | excluded (licence) |
| Kyutai TTS | CC-BY-4.0 | EN + FR | good | voices come from recordings of real speakers; excluded |

Hardware: runs in about 5-6 GB of VRAM (bf16, PyTorch SDPA attention; no flash-attn needed on
Windows) on the RTX 3060 12 GB, plus faster-whisper large-v3 (int8) for the checks.

## 2. Cast sheet

Descriptions are the VoiceDesign prompts (`tools/voice/cast.json`). Each voice has three designed
takes, **neutral**, **loud** (excited, shouting) and **soft** (sad, tender, scared, quiet); a line uses
the take that matches its delivery hint. A loud or soft take that the speaker check finds closer to
another character than to its own neutral take is dropped, and its lines use neutral.

| Speaker id(s) | Character | Voice |
|---|---|---|
| `pip` | Private Pip, the little toy soldier (hero) | boy of about eleven, bright and slightly high, earnest and eager, crisp military-cartoon delivery |
| `bramble` | Bramble, the teddy bear | big, gentle, low and warm male, husky, slow and sleepy, kind worrier |
| `lumen`, `lumen_named` | Lumen, the brass moon night-light (antagonist) | mature woman, low and silky, calm, ethereal, eerie and melancholic, lullaby-slow |
| `sarge` | The Sergeant | gruff middle-aged drill sergeant, deep, clipped, deadpan |
| `seven` | Seven, the wind-up tin robot | polite, precise man, careful formal enunciation, measured and warm (not monotone) |
| `gobble` | Gobble, the wind-up dino | deep and rumbly but childlike, shy, hesitant, goofy |
| `clash` | Clash, the cymbal monkey | jittery, excitable young man, quick, slightly nasal and squeaky |
| `dash` | Dash, the monster-truck racer | hyperactive teenage boy, fast-talking, raspy, cocky |
| `skylark` | Skylark, the prop plane | light, airy young woman, dreamy, wistful, hopeful |
| `brick` | Brick, the RC tank | gruff, gravelly older man, grumpy, terse veteran |
| `corkbeard` | Captain Corkbeard, the pirate | booming theatrical middle-aged man, gravelly, swaggering |
| `coco` | Coco, the glam doll | confident, sassy young woman, bright, theatrical diva |
| `wobble` | Sir Wobblesworth, the knight | pompous, plummy, posh older Englishman, slightly quavering |
| `hush` | Hush, the ninja (mostly "...") | quiet, calm, low, almost whispering; his "..." lines stay silent |
| `jules` | Grandpa Jules (letter, notebook notes, old answering-machine tape) | gentle, warm, elderly man, slow, wise |
| `grandma` | Grandma / Mamie (answering machine) | warm, kind elderly woman, chatty (phone band-pass) |
| `radio` | Kitchen radio weather announcer | smooth cheerful middle-aged presenter (radio band-pass) |

Not speaking in the script: Noa, Dad (Sam), Mum (Inès), Théo and the Dimmed toys have no lines
(the family is told through objects and notes), so they have no voice.

French: like a dub, each character has its **own French actor**, designed in French from the same
description (`design_fr` where the English one names a nationality, e.g. Sire Bancal) plus `accent.fr`
("native speaker from France, no English accent"), saying a French reference line (`ref_fr`). French
lines clone only these French takes (`refs/<voice>_<delivery>_fr.flac`). The first version cloned the
English takes for French too (cross-lingual cloning): the French came out with a strong English accent,
so never do that. Names are read as written in each language's text (Seven / Sept, Skylark / Alouette,
Corkbeard / Barbe-Bouchon...).

## 3. Files

| Path | What | Git |
|---|---|---|
| `tools/voice/extract_script.py` | collects every spoken line into `script.json` | yes |
| `tools/voice/script.json` | one entry per unique (speaker, English text): key, voice, en/fr, spoken text, delivery, where used | yes (generated) |
| `tools/voice/overrides.json` | hand fixes per key (`voice`, `delivery`, `say_en`, `say_fr`, `radio_fx`) | yes |
| `tools/voice/cast.json` | the cast: who each character is, the voice design, reference lines, seed | yes |
| `tools/voice/generate.py` | the whole pipeline (below) | yes |
| `tools/voice/refs/*.flac` | the designed reference takes (the voices themselves) | yes |
| `tools/voice/state.json` | per clip: settings hash + QA numbers; per reference take: QA | yes |
| `tools/voice/report.json` | totals per language | yes |
| `assets/voice/<lang>/<key>.ogg` | the shipped clips | yes |
| `tools/voice/.venv/`, `tools/voice/out/` | Python env, logs | ignored |

`<key>` is `md5("<who>|<en>")[:12]` of the line exactly as written in the data (`who` is the speaker
id, `en` the English text). The game computes the same key (`src/story/ui/voice_lines.gd`), so:
- a line reused in several dialogues shares one clip;
- if a line's English text changes, its old clip simply stops matching (the mumble plays) until the
  generator is run again, which also deletes clips no line uses any more.

## 4. Regenerate

```powershell
# one-time setup (no admin): a venv + the packages; model weights download on first run
& "C:/Users/basti/AppData/Local/Programs/Python/Python312/python.exe" -m venv tools/voice/.venv
tools/voice/.venv/Scripts/python.exe -m pip install torch torchaudio --index-url https://download.pytorch.org/whl/cu128
tools/voice/.venv/Scripts/python.exe -m pip install qwen-tts faster-whisper soundfile pyloudnorm psutil scipy
tools/voice/.venv/Scripts/python.exe -m pip uninstall -y scikit-learn   # its DLLs are blocked by Windows app control here; not needed

# after any story text change
tools/voice/.venv/Scripts/python.exe tools/voice/extract_script.py
tools/voice/.venv/Scripts/python.exe tools/voice/generate.py           # resumable, only changed lines
tools/voice/.venv/Scripts/python.exe tools/voice/generate.py --report  # totals
```

Options: `--lang fr`, `--voice pip,bramble`, `--limit 20`, `--refs-only` (design the voices only),
`--redesign` (re-roll every reference take), `--batch 6`, `--retry-failed` (also redo clips that failed
QA although nothing changed, e.g. after a fix to the QA itself).

The generator only redoes a clip when its hash changes: spoken text + language + voice + delivery +
reference take + effects + pipeline version (`GEN_VERSION`). Stop it any time (Ctrl+C, or it stops
itself on the watchdog); the next run resumes. Then import the new files headless so Godot sees them:
`Godot_v4.7.2-stable_win64_console.exe --path . --headless --import`.

### What the pipeline does per line
1. **TTS**: Base model, the character's reference take for the line's delivery **in the line's
   language**, language English or French. First takes are generated in batches of 6 lines of the same voice (about 4x faster).
2. **QA**: faster-whisper large-v3 transcribes the take in the line's language; the transcript must
   match the text (word similarity >= 0.82, ignoring growls and static like "kssh", "rawr", "mmm";
   digits and "%" are spelled out on both sides, so "412" matches "four hundred and twelve").
   Also rejected: silence, an absurd duration for the text length (stalls, babble loops), digital
   clipping, and a take that sounds more like another character than its own (speaker-embedding check
   against every designed voice).
3. **Retry** up to 4 takes with new seeds (the last ones with calmer sampling) and keep the best.
   Best take still below the bar: shipped and marked `flagged` when the transcript is close
   (>= 0.62, no hard fault), else marked `failed` and not shipped (the mumble plays).
4. **Trim** leading/trailing silence (80 ms head, 120 ms tail), 10 ms fades.
5. **Loudness**: -18 LUFS integrated per line, soft limiter at -1 dBFS, so all characters sit at the
   same level. Walkie-talkie lines (`"radio": true` in the data), the answering machine and the radio
   get a light band-pass.
6. **Encode**: Ogg Vorbis, mono, 24 kHz, quality 2 (about 44 kbps).

### Being kind to the PC
Below-normal CPU priority (ffmpeg too), 4 torch threads, one TTS model and one ASR model at a time
(VoiceDesign is unloaded before Base loads), a watchdog that stops the run cleanly above 14 GB RAM or
10.5 GB VRAM, and a short pause after every batch while `ToyboxTakeover` or a Godot game is running
so the game keeps the GPU.

## 5. Add or adjust a voice
- **New speaker**: add an entry to `tools/voice/cast.json` (`who`, `design`, a `ref` and a `ref_fr`
  line per delivery, a `seed`), plus its display entry in `assets/story/cast.json`; run `extract_script.py` then
  `generate.py`. If several speaker ids are the same character, map them in `VOICE_OF`
  (`extract_script.py`).
- **Change a voice**: edit `design` (or just `seed` to re-roll the same description) and rerun: the
  reference takes and every line of that voice are regenerated. Listen to `tools/voice/refs/<voice>_*.flac`
  first (`--refs-only --voice <voice>`). `--keys k1,k2` voices only those lines (to make a sample).
- **One line sounds wrong**: give it an override in `tools/voice/overrides.json`
  (`{"<key>": {"delivery": "soft"}}`, or a phonetic `say_fr` for a mispronounced word, or
  `"seed_fr": 1` / `"seed_en": 1` to re-roll just that language's take), rerun `extract_script.py` and
  `generate.py`. The key is in `script.json` (search the text). Years read badly as digits in French:
  spell them out in `say_fr` ("mille neuf cent quatre-vingt-sept"). A re-roll can come out worse: keep
  a copy of the old `.ogg` and its `state.json` entry, and put them back (dropping the override) if so.
- **Speed / effects**: `speed` (time-stretch, 1.0 = as generated) and `radio` per voice in `cast.json`.

## 6. In the game
- `src/story/ui/voice_lines.gd`: key, path and on-demand load of a line's clip for the current
  language (`TranslationServer` locale: `fr*` -> `fr`, else `en`).
- `src/story/ui/dialogue_box.gd`: when a clip exists it plays on the **Voice** bus instead of the
  mumble; the typewriter runs at the clip's pace (text finishes at 85 % of the clip) and radio chatter
  auto-advances 0.7 s after the clip ends. A / click finishes the text, a second press goes to the next
  line (cuts the clip), B / skip ends the conversation (cuts the clip). Lines with no letters ("...")
  are silent. The music already ducks under the Voice bus (`music_director.gd`).
- Settings > Audio: the former "Announcer" slider is now **Voices** (story dialogue + announcer, same
  `voice_volume` setting and Voice bus), French "Voix" in `tools/i18n/make_csv.py`.
- Export: the clips are imported resources (`AudioStreamOggVorbis`), packed by the preset's
  `all_resources` filter; nothing to add to `export_presets.cfg`.

## 7. Sizes and memory
Full run, 2026-12-12 (local GPU, Qwen3-TTS 1.7B Base + faster-whisper large-v3):

| | English | French |
|---|---|---|
| unique spoken lines | 1,148 | 1,148 |
| passed QA | 1,148 | 1,148 |
| shipped but flagged (listen first) | 0 | 0 |
| failed (mumble plays) | 0 | 0 |
| total speech | 99.7 min | 110.9 min |
| on disk (`assets/voice/<lang>/`) | 33.1 MB | 35.5 MB |
| average clip | 29.5 KB, 5.2 s | 31.6 KB, 5.8 s |

- The 1,148 unique lines cover 1,247 dialogue lines (a line reused in several dialogues shares one
  clip) plus Grandpa's notes; 3 lines with no words ("...") are silent by design.
- French is the second version, by the French cast (section 2): Whisper language ID on 2 clips per
  voice gives P(French) 0.98-1.00, mean 0.995 (the first, English-cloned version averaged 0.68). It also
  passed QA better: 0 flagged, against 9 flagged + 3 failed before.
- Generation time: English about 3 h (about 9 s per clip including QA and retries); French cast
  22 min to design the 51 reference takes, then about 2 h 30 min for the lines (7.8 s per clip). Below-normal
  priority, resumable. Peak use: 3 GB RAM, 8.8 GB VRAM.
- **Package**: about +69 MB to the export (the `.pck`) for both languages, Ogg Vorbis q2. On Switch 1
  that is the cartridge / download size only; to halve it, ship one language per build (the folders are
  separate) or drop to q0 (about -25 %, audibly duller).
- **Memory**: nothing is preloaded. The dialogue box loads the current line's clip on demand and frees
  it when the line ends: the `voice_lines` scenario loads 40 clips one at a time, peak +67 KB static
  memory, +14 KB left after. Decoding is streamed by Godot's Ogg
  player, so there is no per-clip PCM buffer.
- Reference takes (`tools/voice/refs/`, 9.4 MB of FLAC) are tools only, excluded from the export.

In-match character barks (kills, hits, idle quips...) use the same voices and pipeline: docs/BARKS.md.
