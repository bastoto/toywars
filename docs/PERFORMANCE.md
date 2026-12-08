# Performance & memory

Target: Nintendo Switch 1 (4 GB unified RAM shared by CPU and GPU, about 3.2 GB usable by a game),
Windows first. This page is the reference for keeping Toybox Takeover inside that budget:
how to measure, what costs memory (measured, not guessed), what was changed, and the rules for new content.

## Results (perf branch, 2026-12-08)

Same content on both sides: the graphics + animation build of `main` (8213e49: skinned toys, hinged
books, liveries, 21 pawns in `bots`). "Before" = main's code, "after" = perf branch merged with it.
1280×720, RTX 3060, `bots --dur=60` (10 bots), peak values; working set = watchdog peak (launcher + game).
Each "after" bots number is the mean of 2 runs (working set varies ±80–150 MB run to run).

| Profile / scenario | Metric | Before | After | Change |
|---|---|---|---|---|
| **High**, bots 60 s | peak working set | 2112 MB (2152 / 2073) | 1660 MB (1805 / 1514) | **−21 %** |
| | private bytes (commit, incl. GPU backing) | 3745 MB | 2604 MB | −30 % |
| | Godot static memory | 243 MB | 170 MB | −30 % |
| | VRAM (all GPU allocations) | 1302 MB | 749 MB | **−42 %** |
| | nodes / objects | 2701 / 8321 | 2576 / 8109 | ≈ |
| | draw calls (peak) | 1672 | 1630 | ≈ |
| | fps avg / typical min | 74 / 3–4 | 150 / 106 | 2× |
| | pipeline compilations after 60 s | ~3700 (and climbing) | 274 (flat) | |
| **High**, room | peak working set | 1566 MB | 1421 MB (1372 / 1470) | −9 % |
| **High**, 4-player split | peak working set / VRAM | 1858 / 2497 MB | 1293 / 1725 MB | **−30 % / −31 %** |
| **High**, main menu | peak working set | 1482 MB | 1226 MB | −17 % |
| **High**, online client (`nettest`) | peak working set | 1818 MB | 1418 MB | −22 % |
| **Low / Switch** (Mobile renderer), bots 60 s | peak working set | 1246 MB | 1076 MB (1112 / 1040) | −14 % |
| | Godot static memory | 203 MB | 145 MB | −29 % |
| | VRAM | 503 MB | 235 MB | **−53 %** |
| | private bytes | 1870 MB | 1464 MB | −22 % |
| | **static + VRAM** (what a console pays for game data) | 706 MB | 380 MB | **−46 %** |
| **Low**, 4-player split | peak working set / VRAM | 956 / 510 MB | 828 / 241 MB | −13 % / −53 % |
| Long match, High, 5 min (no score limit) | peak ws / static, growth | — | 1541 / 168 MB; ws +12 MB/min, static +1 MB/min, orphans 0, pipelines flat | ≈ flat |
| menu → match cycles | VRAM / static / ws per cycle | +3–5 MB VRAM, +85 pipelines, +23 MB ws (pre-anim content) | +1 MB, +1 MB, +14 MB (book-rig cache filling, bounded) | ≈ flat |

After the final merge of `main` c997a29 (+5 fighter toys: knight, dino, monkey, ninja, pirate):
bots 60 s High 1506 / 1517 MB, Low 937 MB; room 1298 MB; 4-player split High 1353 MB, Low 827 MB;
menu 1247 MB; `nettest` client 1446 MB (server 258 MB); `budget` High, Low and 4-player High PASS.

Original content (a029638, before the graphics pass) for reference: room 1058 MB, bots 60 s 1464 MB
(High), Low 1062 MB, VRAM 1243 / 466 MB. The graphics + animation content added ~650 MB to `bots` on
`main`; on this branch the same content costs ~200 MB over the original build.

Targets: High −30 % peak working set → reached for split-screen (−30 %), **not** for 1-player bots
(−21 %); Low −45 % → reached for what a console pays (static + VRAM −46 %, VRAM −53 %), **not** for the
Windows working set (−14 %). Why: on Windows ~480–540 MB of the working set is the engine binary and the
GPU driver (empty-scene floor, see below) and ~35–45 MB per shader variant on High is driver memory
(see the table below); the remaining levers are content decisions (number of distinct material kinds),
listed under "Remaining opportunities".

Screenshots (same views, before → after, no visible change; diffs are TAA/GI temporal noise):
`shots/b_gfx/*.png` → `shots/u2_gfx_after/*.png`, diff images in `shots/diff_final_gfx/`
(local only, `shots/` is not in git; regenerate with `shot.ps1 -Scenario gfx`).

### Changes and their measured effect

| Change | Files | Effect |
|---|---|---|
| Cached particle process materials (+ curve/gradient textures), shared fx materials faded with `GeometryInstance3D.transparency`, shared unit tracer box | particles.gd, fx.gd | effect shaders no longer freed/recompiled: pipelines 3739 → 371 in 60 s, fps avg 56 → 161, min 9 → 146 |
| Hit flash / toy eyes animate emission energy instead of toggling `emission_enabled` | pawn.gd, toy.gd | no shader switch per hit / possession (was +16 pipelines per kill) |
| Debris: one shared unit chunk mesh + physics material | debris.gd | MeshGen cache no longer grows with every chunk (unbounded leak) |
| `reflection_count` 64 → 4 | project.godot | −465 MB VRAM High, −233 MB Low |
| Pipeline cache off, staging buffer 128 → 32 MB | project.godot | −27 MB static, −27 MB VRAM |
| Jolt limits sized for the game (4096 bodies, 16 MB temp buffer) | project.godot | −16 to −25 MB static |
| SDFGI 4 → 3 cascades (the 3rd already covers the whole room) | map_builder.gd | −72 MB VRAM per viewport, identical image |
| Directional shadow atlas 2048 on Low | settings.gd | −24 MB VRAM Low |
| One lit shader variant for plastic / matte / metal / soft plastic / flash / eyes; one for art / books / dress / decals | mats.gd, toy.gd, doll.gd, debris.gd | first 4 variants: measured −116 MB in-game working set High, −43 MB Low (2-run means); 5 more after the anim merge (est. ~40 MB each on High); identical look |
| Effect chips and sparks reuse existing variants; unshaded smoke on Low | particles.gd, fx.gd | −2 variants (High), −1 more on Low (est. −50 MB High) |
| Shader keep-alive across scene changes | shader_keepalive.gd, settings.gd | menu → match recompiles 85 → 12 pipelines, −16 MB ws per cycle |
| Menu diorama in the root World3D | main_menu.gd | no VRAM leak per menu visit (engine leaks 7 RD textures per freed scenario with a probe) |
| Orphan CenterContainer in the menu | main_menu.gd | orphans 1 → 0, exit leaks (CanvasItem + 2 ObjectDB) gone |
| Static caches/fonts released on quit | settings.gd | "Texture RIDs leaked" from our resources gone (7 left: engine, see below) |
| Shared HUD vignette shader | hud.gd | no canvas shader per view / per match |
| `low_mem` export feature overrides | project.godot, settings.gd | simulated: Low VRAM 207 → 181 MB |

### Leaks and growth status

* 5-minute bots match (score limit off): working set +12 MB/min, static +1 MB/min, orphans 0, pipeline
  compilations flat after the first minute. The small static growth is the `MeshGen` cache filling with
  the hinged-book rig meshes (built the first time each book is knocked loose; bounded by the number of
  books in the map, ~40 new entries per match until all are built).
* `Scorch` (scorch decals): its pooled-decal filter errored on decals freed with the previous match
  (`SCRIPT ERROR ... Array[Decal]` after every restart) — fixed.
* menu ↔ match: ≈ flat (per cycle after the first match: VRAM +1 MB, static +1 MB, working set +14 MB,
  pipelines +12, orphans 0; was +3–5 MB VRAM and +85 pipelines per cycle before the fixes).
* Exit: `7 RIDs of type "Texture" were leaked` remains. It is the reflection-probe atlas of the root
  World3D (`probeleak` scenario: one probe, freed or not → 7), an engine shutdown issue in 4.7.2; it does
  not grow any more. An intermittent `2 resources still in use at exit` (+4 ObjectDB) was seen on some
  non-verbose runs and never reproduced with `--verbose`; the menu's own-world SubViewport, the most
  likely holder, is gone.
* Server (headless, `nettest`): 236–258 MB working set at the end of the test.
* Since the fighter-toy merge, quitting also reports `131 ObjectDB instances leaked` and `50 resources
  still in use` — all of them GDScript *scripts* (anim/*, controllers, modes, …: a script reference
  cycle kept alive at shutdown), exit-only. `main` itself reports far more at exit (1435 objects, 940
  meshes, 246 materials, 79 resources) because it does not release its static caches on quit.

### Where the animation content's growth came from (RigSkin / AnimLod)

Measured on the merged branch against the pre-merge branch (same scenario):
GPU buffers 71 → ~100 MB (+29 MB: one deformed vertex copy per skinned `MeshInstance3D`, 21–24 pawns —
expected for GPU skinning), static +12–16 MB and nodes 1933 → ~2600 / objects 6200 → ~7900 (hinged
`BookProp` books, 4 extra pawns, rig data; AnimLod state is a few small arrays). Shared skinned meshes are
cached per rig key (good), per-instance materials reuse existing variants. The big jump on `main`
(+435 MB in `bots`) was mostly **new shader variants** (soft-plastic backlight, books rim, decal
alpha-scissor, polka dress filter, charred copies of each) at ~40 MB each on High, plus the shader churn
above; those are merged now (23 variants in a High match).

## How to measure

Always through the watchdog (`tools/shot.ps1`); it kills the game above `-MaxMemMB` or on timeout.

| Command | What it tells you |
|---|---|
| `shot.ps1 -Scenario budget` / `-Low` / `-Extra "--players=4"` | **PASS/FAIL against the budgets** in `src/dev/mem_budget.gd` (exit code 4 on FAIL) |
| `shot.ps1 -Scenario perf -Extra "--dur=300,--players=1"` | long bots match: census every 5 s, breakdown every 60 s, `PERF SUMMARY` + `GROWTH` (MB/min) |
| `shot.ps1 -Scenario cycle -Extra "--cycles=4"` | menu → match → menu …: `CYCLE GROWTH` must stay ~0 |
| `shot.ps1 -Scenario churn` | pipeline compilations per gameplay event, twice; round 2 must be all `+0` |
| `shot.ps1 -Scenario perfsweep` | VRAM / RAM freed by turning each render feature off |
| `shot.ps1 -Scenario featureon -Extra "--quality=1,--order=taa+sdfgi"` | cost of turning High features on |
| `shot.ps1 -Scenario shadercost -Engine "res://src/dev/empty.tscn"` | working set added by each material/shader kind |
| `shot.ps1 -Scenario idle -Engine "res://src/dev/empty.tscn"` | engine + driver floor (empty scene) |

`-Low` = Mobile renderer + `--switch-profile` (quality 0, 0.75 render scale). `--quality=N` forces a level.
`-OutName x` keeps runs side by side in `shots/x/`. The watchdog writes `ram_curve.txt` (working set and
private bytes every 0.5 s) and prints the peak.

Census line (every 2.5 s in every scenario log): `mem` = Godot static allocator, `ws` = process working set,
`vid/tex/buf` = GPU allocations (all / textures + render targets / buffers), `pipes` = pipeline compilations
since start (must plateau), `orphans` = nodes outside the tree (must stay 0). `breakdown` lines estimate
meshes, materials, **distinct shader variants**, textures, physics, particles, audio and navigation.

### Reading Windows numbers

* The **working set** contains an engine + GPU-driver floor that a console build does not have:
  ~540 MB (Forward+) / ~480 MB (Mobile) for an *empty scene* (Godot editor binary 174 MB mapped, NVIDIA
  driver DLLs ~350 MB mapped, 109 MB static). Only what is above that floor is "the game".
* **VRAM allocations are not in the working set** on a discrete GPU, but they are charged to *private bytes*
  (commit) and on Switch they come out of the same 4 GB. Track `vid` as RAM for the Switch budget.
* Working set is noisy: ±50–80 MB between identical runs (shader-compiler heap timing). Compare averages of
  2+ runs, or use `vid`, `mem`, `shaders` and `pipes`, which are exact.
* We measure the editor binary; an exported release template is smaller (less code mapped, stripped shaders).

## What costs memory here (measured)

| Item | Cost | Notes |
|---|---|---|
| **Each distinct shader variant** | **~35–45 MB working set on High**, ~10–15 MB on Medium/Low; unshaded ~10–20 MB | driver-side compiled variants; High's SDFGI/TAA need the "advanced" shader group (3× more variants). A new *material* with an existing feature set costs ~0. |
| Turning on SDFGI or TAA (first one) | +256 MB working set, once | compiles the advanced variants of every shader already loaded |
| Reflection atlas, 64 slots (default) | 466 MB VRAM (High), 233 MB (Mobile) | one slot per *visible probe*; we have one probe per room → now 4 slots |
| SDFGI (now 3 cascades; 4 before) | ~320 MB VRAM **per viewport** (390 with 4) | 4-player split-screen on High = 4× |
| MSAA 2× / TAA buffers (720p) | ~34 MB / ~30 MB VRAM per viewport | |
| SSIL / volumetric fog | ~23 MB / ~11 MB VRAM | |
| Directional shadow atlas 4096² | 32 MB VRAM | 2048² on Low (8 MB) |
| RD staging buffer | up to 128 MB (default) | now 32 MB max |
| Godot pipeline cache | ~27 MB static (whole cache file loaded) | now off; the GPU driver keeps its own disk cache |
| All texture assets (18 PBR maps + printed art) | ~19 MB VRAM | VRAM-compressed (BC1/BC5/BC7) with mipmaps |
| Meshes | ~15 MB (390k vertices, 1.5M indices) | merged per material |
| Physics (150 bodies), navigation (341 polys), audio (Ogg streamed) | a few MB | not a concern |

## Research notes → decisions

* **Shader variants dominate RAM** (see table). Godot compiles one shader per distinct
  `StandardMaterial3D` feature set (transparency, shading mode, billboard, cull mode, which textures are
  present, rim/clearcoat/emission/normal-map flags, triplanar, vertex colour…) and per `ShaderMaterial`
  shader; parameters (colours, amounts) are free. Each variant also gets pipelines per vertex format,
  MSAA mode and pass. Godot frees a shader when its last material dies, so short-lived materials with a
  unique feature set are recompiled every time they come back (stutter + driver heap growth).
  See the official "Reducing stutter from shader (pipeline) compilations" page:
  https://docs.godotengine.org/en/4.7/tutorials/performance/pipeline_compilations.html
  → share feature sets (`Mats.lit_base`), cache effect materials, never toggle `*_enabled` flags at runtime
  (animate the amount instead), keep one live user of every effect shader.
* **Render features**: SDFGI is the most expensive (VRAM per viewport + the advanced shader group);
  keep it on High only. SSR stays off. Volumetric fog and SSIL are cheap in memory. Glow is ~free.
  Reflection probes: the atlas size is `reflection_size² × 6 × RGBA16F × mips × reflection_count`; keep
  the count at the number of probes that can be visible at once.
* **Textures**: VRAM compression always (S3TC/BPTC on PC; ETC2/ASTC are also imported for
  mobile-class targets — the Switch's Tegra X1 decodes both BCn and ASTC). Mipmaps on for 3D. Normal maps
  as RGTC (`compress/normal_map`). 2048 is the maximum size (`process/size_limit`), 1024 for anything
  smaller than a quarter of the screen. Prefer atlases and tiling + triplanar over unique large maps.
  Godot 4.7 has no texture streaming: what is loaded is fully resident.
* **Audio**: Ogg Vorbis is decoded while playing (small RAM, CPU cost); WAV is fully in RAM. Music and long
  loops: Ogg. Very short, very frequent SFX could be WAV if CPU becomes the issue; at our sizes (<25 KB
  each, 4 MB music) both are fine.
* **Meshes / nodes**: merge static meshes per material (`MeshMerge`), share procedural meshes through the
  `MeshGen` cache — but never with random sizes as keys (scale a shared unit mesh instead).
  MultiMesh only pays off for hundreds of identical instances without physics.
* **Effects**: GPU particles are cheap per instance but their *process materials* are shaders: cache them.
  Free one-shots with a timer, never `finished`. Budget live effects (`Fx.MAX_LIVE_FX`) and debris
  (`Debris.MAX_DEBRIS`).
* **Mobile renderer for Switch**: no SDFGI/SSIL/volumetric fog; per-object light limits; smaller default
  buffers. Its feature tag is *not* the `.mobile` project-setting override (that is for mobile OSes), so
  Low-profile sizes are set from code (`Settings.apply_render_memory`).
* **Pipeline cache / staging buffer**: Godot's pipeline cache file is loaded whole into RAM and grows with
  every variant ever compiled; drivers already cache pipelines on PC (a console port would rely on the
  platform's precompiled shaders instead). The staging buffer only needs to cover one frame of uploads.

## Keeping memory low (rules for new content)

1. **Run `shot.ps1 -Scenario budget` (and `-Low`) after adding content.** It fails on: working set, static
   memory, VRAM, texture memory, nodes, objects, draw calls, **distinct shader variants**, texture size
   (> 2048), uncompressed textures, late pipeline compilations (churn) and orphan nodes.
2. **Count shaders, not materials.** Before adding a new material *kind* (new flag combination or new
   `.gdshader`), check `shader variants (N)` in the breakdown; each lit one is ~40 MB on High.
   Reuse `Mats.lit_base()` / `Mats.toy()` / the existing finishes; vary parameters, not flags.
3. **Never switch a feature flag at runtime** (`emission_enabled`, `transparency`, `shading_mode`…).
   Enable it once and animate its amount (`emission_energy_multiplier`, `GeometryInstance3D.transparency`).
4. **Effects and spawned objects reuse resources**: cached process materials, shared meshes and
   materials, fade with instance properties. `churn` round 2 must print `+0` everywhere.
5. **Textures**: VRAM compressed + mipmaps (project defaults), max 2048, normal maps flagged as normal
   maps, decals/stickers in the atlas. Keep the total texture memory under the `tex_res` budget.
6. **Reflection probes**: at most 4 visible at once (`reflection_count`). Prefer one room probe.
7. **Split-screen** multiplies per-viewport buffers (SDFGI, MSAA, TAA, glow): test `--players=4`.
8. **No orphans**: `orphans=0` in the census; free what you `remove_child()`.

## Budget guard

`src/dev/mem_budget.gd` holds the limits per profile (`high`, `high_split4`, `medium`, `low`, `low_split4`);
`shot.ps1 -Scenario budget [-Low] [-Extra "--players=4"]` plays a 40 s bots match, then prints
`BUDGET <metric> value / limit PASS|FAIL` and `BUDGET RESULT: PASS|FAIL` (exit code 4 on FAIL).
Metrics: peak working set (Windows), static memory, VRAM, texture memory, nodes, objects, draw calls,
distinct shader variants, largest texture, uncompressed texture MB, pipeline compilations in the last
15 s (churn) and orphan nodes. Raise a limit only on purpose, in the same commit as the content that needs
it, and say why.

## Switch / low-memory export

Add the custom feature tag `low_mem` to the console export preset. `project.godot` then switches to the
Mobile renderer, a 128 px reflection atlas, 2048/1024 shadow atlases, a 16 MB staging buffer and 4 worker
threads, and `Settings` starts in the Low profile (quality 0, 0.75 render scale). On PC the same profile is
`shot.ps1 -Low` / `play.ps1 -Low` (`--rendering-method mobile -- --switch-profile`).
Measure an exported release build too (smaller binary, stripped shaders) once export templates exist.

## Remaining opportunities

1. **Shader variants are the biggest remaining lever** (23 in a High match, 16 on Low). Content-side
   candidates: world- vs object-space triplanar `Mats.textured` (2 variants), teddy fur (own variant),
   window glass (a lit transparent variant for one object), sunbeam dust motes (lit transparent billboard,
   High only), the chute's cull-disabled plastic, and two plastic systems side by side (`Mats.toy`
   ShaderMaterial for props, `lit_base` StandardMaterial3D for pawns): moving pawns to one of them saves
   one more. Each lit variant ≈ 40 MB on High.
2. **First-use compile hitches**: the first explosion / impact / wreck of a match still compiles its
   variants (one frame drops to ~2 fps once). Rendering each effect once, hidden, during the match
   load would move that to the loading screen (same memory).
3. **Split-screen on High** keeps one SDFGI volume per viewport (1.7 GB VRAM with 4 players): consider
   SDFGI off (or Medium) when 3–4 local players are in.
4. Measure an **exported release** build; consider the 4.5+ shader baker for consoles.
5. Engine: ReflectionProbe atlas leak when a scenario is freed (worked around by sharing the root
   World3D) — worth an upstream report with the `probeleak` scenario.
