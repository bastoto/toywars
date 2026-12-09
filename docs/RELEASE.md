# Windows release build

## Build

1. **Export templates** (once per machine; no installer, no admin). Get the official
   `Godot_v4.7.2-stable_export_templates.tpz` and `SHA512-SUMS.txt` from the godot-builds 4.7.2-stable
   release page into a scratch folder (never into the repo), check the SHA-512 against the sums file, then
   unzip `templates/version.txt`, `templates/icudt_godot.dat` and `templates/windows_*` into
   `%APPDATA%\Godot\export_templates\4.7.2.stable\` (flat: the files themselves, no `templates/` folder).
2. **Export**: `powershell -File tools/export.ps1` (headless, under the same RAM watchdog as `shot.ps1`)
   builds `build/ToyboxTakeover.exe`, `build/ToyboxTakeover.pck`, the console wrapper
   `build/ToyboxTakeover.console.exe`, and zips them to `build/ToyboxTakeover-win64.zip`. `build/` is
   gitignored. `-Debug` exports with the debug template.
3. **Run it only through the watchdog**: `powershell -File tools/shot.ps1 -Scenario <name> -Exe
   build/ToyboxTakeover.console.exe [-Low] [-Extra ...]` (same RAM limit and game-slot limiter; the dev
   scenarios are part of the build).

`export_presets.cfg`, preset **"Windows Desktop"** (release): x86_64, S3TC/BPTC textures, all resources
plus `assets/story/**/*.json` (read with FileAccess) and the font licences; `_legacy/`, `shots/`, `tools/`,
`assets/third_party/`, `build/` excluded; scripts as binary tokens.

**Why the .pck is separate.** The preset asked for an embedded PCK (one exe), but Windows Application
Control on this machine (Smart App Control) refuses to start that exe: `CreateProcess failed, error 4551`.
The official template exe is accepted as long as it is left unchanged, so the pack ships next to it. A
signed build (code-signing certificate) would allow the single exe again.

## Memory: release vs debug (2026-12-09)

Same scenarios, the editor binary (debug) vs the exported release exe, run back to back three times
(two for High), other lanes' test games sometimes running. `ws` = the scenario's peak working set,
`private` = the watchdog's peak private bytes. Godot's static-memory monitor reads 0 in release builds
(allocation tracking is debug-only), so release has no "static" number.

| Scenario | debug ws (mean, runs) | release ws | Δ ws | debug private | release private | debug static |
|---|---|---|---|---|---|---|
| `budget -Low` (bedroom, 10 bots) | 962 (946 / 959 / 980) | 903 (879 / 926 / 905) | **−59** | 1371 | 1370 | 162.4 |
| `budget` High | 1442 (1437 / 1458 / 1432) | 1391 (1420 / 1358 / 1396) | **−51** | 2390 | 2400 | 177.6 |
| `story_budget -Low` ch.6 | 914 (916 / 912 / 914) | 844 (835 / 855 / 841) | **−70** | 1325 (run peak) | 1313 | 163.7 |
| `story_budget -Low` ch.7 | 937 (936 / 935 / 941) | 877 (858 / 878 / 895) | **−60** | | | 166.1 |
| `house_story_budget -Low` at the cat flap | 916 | 838 | −78 | 1294 | 1297 | 164.6 |

VRAM, nodes and draws are identical in both builds.

**Reading it.** The release build's working set is 50–80 MB lower: that is the editor binary's code
(the editor exe maps ~174 MB of code; the release template is a smaller exe), not game data. Private
bytes, which hold the heap and the GPU driver's allocations, are the same within noise (±10–90 MB run to
run). The debug build's extra heap (script debug info, allocation tracking) is therefore small: at most
the ~10–15 MB the private-bytes means differ by, inside the noise.

## Which number should gate merges

- **Static memory** (debug builds): 160.9–162.4 MB across all of today's `budget -Low` runs, whatever
  else ran on the machine: stable to ±1 MB. It does not include driver / GPU memory.
- **VRAM**: 234–237 MB across six Low runs: stable to ±2 MB. On Switch this is RAM too.
- **Working set**: 946–980 in quiet sequential runs, 903–1042 with other games running (lead's runs).
  It mixes in the binary's code pages and the driver, and Windows trims or grows it with memory pressure.
  The peak of 2.5 s samples picks the worst moment. A median after a settle period would roughly halve
  the spread, but it stays machine-dependent.
- **Private bytes**: as noisy as ws here (driver allocations).

There is no upward trend behind the ws creep: static memory and VRAM did not move (static 160.4 →
162.4 MB over the day is the interact lane's known +2 MB), so the ~900 → ~980 ws creep is the machine
(more test games at once, driver state), not the game.

**Recommendation.** Gate on debug static memory + VRAM + nodes + draws (stable), keep ws as a loose
alarm only (fail at +100 MB over the limit, or on a release build: release ws runs ~60 MB under debug).
Release-equivalent limits for the lanes: keep the static limits as they are (debug overhead is small);
the working-set limits can be read as ~60 MB looser for the release build.

**Story ch.6 cuts.** One toy kind costs ~0.6 MB static on Low; Skylark, Gobble and the big dino back in
person are about +2 MB on ch.6 (163.7 MB measured, limit 168): they fit. Check with
`story_budget -Low --chapters=6`.

## Making `budget` repeatable

`budget` now seeds everything from `--seed` (default 1234; `--seed=0` = random). `budget -Low`, three
runs each:

| | static (debug) | VRAM | ws |
|---|---|---|---|
| random seed | 162.6 / 163.6 / 161.7 (±1.0) | 233.1 / 237.0 / 232.7 | 947 / 963 / 957 |
| `--seed=1234` | 164.1 / 162.3 / 162.3 (±0.9) | 236.3 / 233.5 / 234.0 | 959 / 960 / 971 |
| `--seed=1234` + `-Engine "--fixed-fps 60"` | **160.4 / 161.1 / 161.0 (±0.35)** | **231.0 / 231.0 / 231.9** | 947 / 963 / 933 |

The seed alone changes little: the simulation follows real frame times, so runs diverge anyway. With a
fixed frame step as well, static memory and VRAM repeat to well under a megabyte. Working set stays
±15 MB whatever is done: it is the machine, not the game. **Gate merges on `budget -Low --seed=1234`
with `-Engine "--fixed-fps 60"`: static + VRAM + nodes + draws.**

## Release smoke test (exe through `shot.ps1 -Exe`)

| Scenario | Result |
|---|---|
| `menu` (main menu, setup, settings, online) | OK; settings in French with the French system locale |
| `bots --dur=20` (a quick match) | OK |
| `story_ch1` (story chapter 1 start and play-through) | OK 4 of 5 runs; one run ended with an access violation and no log (release templates print no crash backtrace); the debug-template build ran it cleanly |
| `music` | OK, 22 tracks played |
| `apartment` | OK (streaming, threaded builds) |
| `house_quitbuild` (quit while a room builds on the worker thread) | OK, debug and release |
| `ui_menus` | the test drives the menu with pad presses and lands in a match in the export (one more / one less menu entry than in the editor): a test-script issue; with that script error the release build crashes where the debug template reports "Nonexistent function 'top' in base 'Nil'" |

No "Cannot open", "not found" or failed-load message in any run: everything loaded by path is in the pack
(`assets/story/**/*.json` are included explicitly).

Note: a GDScript error that the editor only reports (a method call on null) can crash a release build.
