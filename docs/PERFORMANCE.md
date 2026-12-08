# Performance & memory

Target: Nintendo Switch 1 (4 GB unified RAM shared by CPU and GPU, about 3.2 GB usable by a game),
Windows first. This page is the reference for keeping Toybox Takeover inside that budget:
how to measure, what costs memory (measured, not guessed), what was changed, and the rules for new content.

<!-- RESULTS -->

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
| SDFGI (4 cascades) | ~390 MB VRAM **per viewport** | 4-player split-screen on High = 4× |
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
