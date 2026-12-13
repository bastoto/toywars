# Performance & memory

Target: Nintendo Switch 1 (4 GB unified RAM shared by CPU and GPU, about 3.2 GB usable by a game),
Windows first. This page is the reference for keeping Toybox Takeover inside that budget:
how to measure, what costs memory (measured, not guessed), what was changed, and the rules for new content.

## Switch 1 (switch branch, 2026-12-08)

Goal: lower what the game asks of a Nintendo Switch 1 (Tegra X1: Maxwell GPU ~157-393 GFLOPS, 25.6 GB/s
shared bandwidth, 3 usable A57 cores at ~1 GHz, ~3.2 GB RAM) without changing how it looks. We cannot run
on a Switch, so the proxies are measured on this PC with the Low profile (`-Low` = Mobile renderer +
`--switch-profile`, 0.75 render scale) and, for reference, High.

### Benchmark: `sc_switchbench`

`powershell -File tools/switchbench.ps1 -Tag <name> [-Repeats 2] [-Configs low_1p_720,low_4p_540,...]`
runs the scenario for every profile (Low/High) x local players (1 / 4-way split) x window (1280x720
docked proxy / 960x540 handheld proxy) through `shot.ps1` and appends one `SWITCHBENCH SUMMARY` line per
run to `shots/sb_<tag>_results.txt`. One run: `shot.ps1 -Scenario switchbench -Low [-Resolution 960x540]
[-Extra "--players=4"]`.

* Fixed seed 1234 (bots seed their RNG from the match seed when one is set), team battle, 8 bots,
  everyone else asleep; 8 fixed spectator cameras held 3.5 s each (in split-screen every pane shows a
  different one) + 7 s following a bot in third person. Per-view table + summary in the log.
* `src/dev/switch_bench.gd` measures every frame:
  * **CPU** (main thread, timestamps): `proc` = idle frame (node `_process` + deferred calls until the
    renderer starts), `scene_proc` = node `_process` only (probe nodes first/last in the process order),
    `phys_script` = node `_physics_process` per 60 Hz tick, `phys_engine` = the rest of the tick (Jolt step,
    navigation, contact callbacks, deferred calls), `render_cpu` = RenderingServer frame setup + per-viewport
    CPU render time. `cpu` = proc + phys_script + phys_engine + render_cpu = one 60 Hz frame.
    (Performance TIME_PROCESS / TIME_PHYSICS_PROCESS are the worst frame of the last second: not usable.)
  * **GPU**: per-viewport timestamps (`viewport_get_measured_render_time_gpu`), summed over the panes.
  * draw calls / primitives / objects split into visible pass, shadow passes and canvas (per viewport
    render info), memory at the end (static, VRAM, textures, buffers, working set), shader variants.
* Timings are medians; counters means. Other agents' games run on the same PC: repeat (2+) and prefer the
  counters. Bots fight for real (explosions, wrecks), so two runs differ by ~10 % in draw calls.
* Also: `sc_drawcensus` (what the visible meshes are: pawns / physics props / static props / room, with
  triangles; skinned rig material slots), `sc_cpusweep` (CPU of each node group, switched off one by one).

### Results

Same content on both sides (before = `main` with only the benchmark added, after = this branch), median
/ mean of 2 runs per config, this PC (RTX 3060 class GPU, desktop CPU) with other agents' games running.
Draws = all passes (visible + shadow splits + canvas), avg (peak). CPU = main-thread ms for one 60 Hz
frame. Static+VRAM = Godot static memory + all GPU allocations at the end of the run.

**Bedroom** (content `e019c3c` = anim2 + lighting + texture lanes; the rooms lane left the bedroom identical):

| config | draws avg (peak) | shadow draws | prims avg (peak) | CPU ms/frame | GPU ms | static+VRAM MB | runs |
|---|---|---|---|---|---|---|---|
| low_1p_720 | 369 (802) → **320 (612)** -13% | 118 → 95 -19% | 1450k (2547k) → **828k (1266k)** -43% | 6.68 → **4.75** -29% | 1.25 → **0.78** -38% | 412 → 402 -3% | 2/2 |
| low_1p_540 | 378 (742) → **308 (544)** -18% | 126 → 91 -28% | 1520k (2636k) → **778k (1265k)** -49% | 6.43 → **5.48** -15% | 1.10 → **0.56** -49% | 396 → 386 -3% | 2/2 |
| low_4p_720 | 1724 (2669) → **1226 (2094)** -29% | 598 → 359 -40% | 6678k (10724k) → **2814k (4092k)** -58% | 12.49 → **8.09** -35% | 2.75 → **1.93** -30% | 431 → 420 -3% | 2/2 |
| low_4p_540 | 1499 (2321) → **1136 (2060)** -24% | 546 → 341 -38% | 6488k (10252k) → **2682k (3964k)** -59% | 12.31 → **7.79** -37% | 2.70 → **1.69** -37% | 408 → 401 -2% | 2/2 |
| high_1p_720 | 864 (2034) → **895 (2043)** +4% | 489 → 518 +6% | 1838k (4119k) → **876k (1842k)** -52% | 9.23 → **6.86** -26% | 7.98 → **7.02** -12% | 924 → 910 -1% | 2/2 |
| high_1p_540 | 848 (1922) → **874 (2124)** +3% | 484 → 508 +5% | 1807k (4300k) → **815k (1728k)** -55% | 9.03 → **6.09** -33% | 4.71 → **3.80** -19% | 865 → 848 -2% | 2/2 |
| high_4p_720 | 3465 (5844) → **3682 (6097)** +6% | 2072 → 2224 +7% | 7684k (13027k) → **3316k (5458k)** -57% | 16.22 → **11.73** -28% | 12.27 → **14.94** +22% | 1863 → 1849 -1% | 2/2 |
| high_4p_540 | 3833 (6974) → **3542 (6050)** -8% | 2338 → 2089 -11% | 8294k (15534k) → **3049k (4666k)** -63% | 16.52 → **11.67** -29% | 10.27 → **10.82** +5% | 1822 → 1802 -1% | 2/2 |

| config | process | script physics / tick | physics engine / tick | render CPU | load (first match) | memory |
|---|---|---|---|---|---|---|
| low_1p_720 | 1.70 → 0.97 | 1.86 → 1.58 | 1.80 → 0.89 | 1.25 → 1.25 | load 1019 → 2541 ms | mem 160→164 vid 253→238 buf 67→70 |
| low_1p_540 | 1.58 → 1.23 | 1.75 → 1.77 | 1.76 → 1.00 | 1.24 → 1.40 | load 810 → 2378 ms | mem 160→162 vid 237→224 buf 68→70 |
| low_4p_720 | 5.21 → 1.86 | 1.79 → 1.84 | 1.91 → 1.06 | 3.49 → 3.25 | load 1002 → 2242 ms | mem 158→162 vid 274→258 buf 78→78 |
| low_4p_540 | 5.20 → 1.84 | 1.87 → 1.86 | 1.88 → 1.02 | 3.28 → 2.99 | load 1140 → 3078 ms | mem 156→162 vid 252→240 buf 75→78 |
| high_1p_720 | 3.03 → 2.27 | 2.06 → 1.58 | 2.02 → 0.93 | 2.05 → 2.03 | load 1676 → 2708 ms | mem 174→178 vid 749→732 buf 112→110 |
| high_1p_540 | 2.74 → 1.88 | 2.12 → 1.47 | 2.08 → 0.91 | 2.00 → 1.77 | load 2334 → 1898 ms | mem 176→180 vid 689→668 buf 111→106 |
| high_4p_720 | 6.47 → 3.86 | 2.06 → 1.63 | 1.93 → 0.91 | 5.72 → 5.29 | load 1072 → 1913 ms | mem 178→183 vid 1684→1666 buf 202→200 |
| high_4p_540 | 6.53 → 3.62 | 2.08 → 1.68 | 1.86 → 0.98 | 6.02 → 5.35 | load 1257 → 2558 ms | mem 183→184 vid 1638→1618 buf 200→196 |

**Living room** (220 x 170, the largest map; content `3235a62` = + rooms lane):

| config | draws avg (peak) | shadow draws | prims avg (peak) | CPU ms/frame | GPU ms | static+VRAM MB | runs |
|---|---|---|---|---|---|---|---|
| low_1p_720 | 330 (588) → **254 (410)** -23% | 118 → 66 -44% | 1600k (2703k) → **644k (1178k)** -60% | 7.82 → **4.20** -46% | 0.97 → **0.85** -12% | 424 → 412 -3% | 2/2 |
| low_4p_720 | 1359 (2014) → **990 (1444)** -27% | 492 → 239 -51% | 6307k (9254k) → **2106k (3026k)** -67% | 15.03 → **7.75** -48% | 2.84 → **2.15** -24% | 442 → 435 -1% | 2/2 |
| high_1p_720 | 766 (1707) → **798 (1756)** +4% | 462 → 494 +7% | 2006k (4568k) → **956k (1958k)** -52% | 8.76 → **5.71** -35% | 6.90 → **7.20** +4% | 938 → 920 -2% | 2/2 |

| config | process | script physics / tick | physics engine / tick | render CPU | load (first match) | memory |
|---|---|---|---|---|---|---|
| low_1p_720 | 1.91 → 0.94 | 2.24 → 1.50 | 2.11 → 0.69 | 1.45 → 1.03 | load 2124 → 4678 ms | mem 160→166 vid 264→246 buf 72→71 |
| low_4p_720 | 6.22 → 2.00 | 2.42 → 1.81 | 2.23 → 0.86 | 4.09 → 3.00 | load 2264 → 3308 ms | mem 159→166 vid 282→268 buf 81→82 |
| high_1p_720 | 2.56 → 1.66 | 2.15 → 1.64 | 1.96 → 0.74 | 2.06 → 1.63 | load 2646 → 4794 ms | mem 176→180 vid 763→740 buf 120→112 |

Reading it:
* **Triangles -43 .. -67 %** (peaks -50 .. -70 %) everywhere, from mesh LODs (pawns were ~75 % of all
  triangles) and LOD'd shadow proxies. Split-screen gains most: small panes draw coarser LODs.
* **Low CPU -15 .. -48 %** (4 players: 12.5-15 -> 7.8-8.1 ms, about 1.9x): process time (HUD churn,
  AnimLod pane scaling) -60 .. -70 % in split-screen, physics engine part of the tick -50 % (Label3D
  rebuilds, resting toys), script physics -15 .. -30 %.
* **Low GPU -12 .. -49 %**, Low draw calls -13 .. -29 % (shadow draws -19 .. -51 %), Low VRAM -12 .. -20 MB.
* **High**: triangles and CPU improve as much, draw calls do not (+4 %: on High the full toy/surface
  shaders map relief in object space, so movable toy-plastic props and books are not chunked, and SDFGI
  forbids shadow proxies). High GPU times are noisy here (-19 .. +22 % between configs, the GPU is
  shared with other agents' High runs); not a target of this work.
* **Load time is worse**: +0.3-1.3 s per match build on this PC (WorldBatch merges + meshoptimizer),
  +~0.5 s once per session for the toy rigs; a Switch CPU is ~5x slower. See known issues.
* Not 10x. The order-of-magnitude levers that are left are content decisions (see rules): pawn material
  slots, toy rigs' triangle counts, the number of shadowed splits per pane.

Budgets (`budget`, 40 s bots match, peak values; before = main, after = this branch):

| Run | before (main) ws / static / VRAM / draws | after (this branch, main d1c3345 merged) | limit (new) |
|---|---|---|---|
| bedroom High | 1426 / 171 / 751 / 2136 | 1353 / 172 / 763 / 2056 | PASS (1600 / 195 / 830 / 2350) |
| bedroom Low | 934 / 149 / 252 / 777 | 937 / 160 / 233 / 567 | PASS (990 / 170 / 265 / 800) |
| bedroom High 2 players | FAIL (checked against 1-player limits: 1042 MB / 4077 draws) | 1375 / 180 / 1070 / 4001 | PASS (high_split2) |
| bedroom Low 2 players | - | 934 / 160 / 241 / 1223 | PASS (low_split2) |
| bedroom High 4 players | FAIL draws 7917 / 7600 | 1377 / - / 1691 / 7142 | PASS (draws limit 8400, raised on purpose) |
| bedroom Low 4 players | 917 / 154 / 277 / 3021 | 900 / 164 / 253 / 2684 | PASS (1030 / 178 / 295 / 3000) |
| living room Low | 929 / 153 / 267 (limit 270) / 622 | 865 / 162 / 245 / 545 | PASS |
| living room Low 2 / 4 players | - / 907 / 155 / 286 / 2290 | 865 / 161 / 255 / 1057 ; 879 / 164 / 267 / 2096 | PASS |
| living room High 2 players | - | 1374 / - / 1097 / 2907 | PASS |

Low VRAM headroom: -19..-23 MB in the bedroom and living room (staging buffer, fewer chunks of
duplicated mesh data than the MeshGen cache kept); static memory +5..+11 MB (dynamic-chunk vertex copies
for re-joining props, LOD index data, contact-shadow work of the light lane in the after column).
`bots --dur=60` (High): no SCRIPT ERROR, nodes flat, orphans 0; `split` passes; `cycle --cycles=3`:
CYCLE GROWTH ws +16..+30 MB (noise), static +1.1..+1.6 MB, VRAM +1 MB, nodes +0, orphans 0;
`nettest -Port 24704`: client joins and plays.

### What was changed (and how each pass works)

| Pass | Files | How it works | Measured effect (Low, 1 player unless noted) |
|---|---|---|---|
| **Mesh LODs** | `src/core/perf/mesh_lod.gd`, 1 line in `rig_skin.gd` | Build-time LODs with the engine's own simplifier (`ImporterMesh.generate_lods` = meshoptimizer, what the glTF importer does) on the shared skinned rig meshes (once per toy kind) and on merged chunks/proxies. The renderer picks a LOD per surface from its on-screen error, `mesh_lod_threshold` = 1 px (default), so switches are sub-pixel; split-screen panes are smaller and automatically draw coarser LODs; directional shadows use the camera's LOD. The census showed pawns = ~75 % of all triangles (23 visible toys = 777k). | triangles per frame about **-50 %** (visible and shadow), GPU time -40-50 %. Toy close-ups identical (`toys` scenario with/without `--no-lod`). |
| **WorldBatch: sleeping props** | `src/core/perf/world_batch.gd`, 1 line at the end of `MapBuilder.build()`, `PhysicsProp.net_set` hook | Movable props (books, blocks, crayons, cups...) are drawn from merged chunks (per material x 48-unit cell) while they rest; their own meshes are hidden with render layers 0 (no camera, shadow or probe sees them). When one wakes and really moves (> 0.004 units) its vertex range is collapsed (zero positions = degenerate triangles, one `mesh_surface_update_vertex_region`), its own meshes show again; when it falls asleep inside its chunk's bounds its range is rewritten at the new pose (positions + octahedral normals) and it re-joins (props settling at match start, books shut again...). Clients detach on the first replicated move. Broken props are collapsed for good. | ~76 bodies in 16 chunks, 55 stay batched after the start-up settle; physics-prop draws 175 -> ~40 |
| **WorldBatch: static merge + shadow proxies** | same | Static meshes of one material merge per cell (object-space textures - triplanar wood, fabric prints - only within one object space, so nothing moves); every opaque static caster of a cell goes into ONE shadows-only, position-only proxy (with LODs) and the visible meshes stop casting. Not on profiles with SDFGI: SDFGI only voxelizes shadow casters (with proxies the High GI got ~2 % brighter). | static shadow draws 51 -> 19 cells |
| **Rig colour batching** | `rig_skin.gd` (`_walk`, `_part_arrays`, debris) | `Mats.toy` colour-batched parts of one finish share one skinned surface, colour baked into the vertex colours (the same trick MeshMerge uses for static geometry). Wreck pieces keep their original material. | fighter toys 8-12 surfaces -> 3-5 (each surface = 1 draw + 1 per shadow split per view) |
| **Resting toys** | `pawn.gd` | A toy nobody rides, standing still on the floor, runs its settle step (gravity + move_and_slide) 1 tick in 4 (staggered); damage wakes it at once, a knock-back within 4 ticks. | part of the physics-engine drop below |
| **Label3D churn** | `toy.gd` | The sleeping "z Z" faded through `modulate`, which makes a Label3D rebuild its text mesh: 22 toys did it every physics tick (in the deferred-call flush). Now `GeometryInstance3D.transparency` with the same alpha curve. | physics engine part of the tick 1.8 -> 0.8 ms |
| **Sleeping props idle** | `physics_prop.gd`, `book_prop.gd` | No `_physics_process` while asleep on the server (BookProp keeps it while its leaves settle). | -0.1-0.2 ms/tick |
| **HUD churn** | `hud.gd` | The top bar rebuilt 4 StyleBoxFlat + theme overrides every frame in every view (each a relayout); now only when the time / scores change. Health bar restyled only on change, possess prompt at 15 Hz. | -0.4 ms per view per frame |
| **AnimLod split-screen** | `anim_lod.gd` | Distance bands scale with the pane size (1 view 1.0, 2 views 1.4, 3-4 views 2.0): a pawn in a quarter pane looks like one twice as far away. | 4-player process time 3.1 -> 1.1 ms |
| **MeshGen cache trim** | `world_batch.gd` | After merging, ~350 per-part procedural meshes only the MeshGen cache still held are dropped (rebuilt on demand). | buffers -2..-5 MB |
| **Staging buffer 32 -> 16 MB** | `project.godot` | One frame of uploads fits (the `low_mem` preset already used 16). | budget -Low: VRAM 255.6 -> 238.2 MB, working set 961 -> 925 MB |
| **Contact shadows tiering** (light lane's grounding pass) | `src/map/contact_shadows.gd` | Pawns standing still (most toys sleep all match) are stamped into the settled layer like resting props instead of live every update (a pawn that starts moving leaves the layer at once, no ghost); Low with 3-4 panes updates at 15 Hz instead of 20. | gfx A/B within noise; Low script physics 2.15 -> 1.90 ms/tick, p90 tick 5.65 -> 5.33 ms |
| **2-player budgets** | `src/dev/mem_budget.gd` | `budget --players=2` was checked against the 1-player limits (a 2-pane split renders the world twice: a second SDFGI volume on High, x2 draws) and always failed; `high_split2` / `low_split2` added, all limits recalibrated. | see the budget table |
| **No batching in the menu diorama** | `world_batch.gd` | The menu's still bedroom skips WorldBatch (menu load time). | -0.3..-1 s menu load |
| **30 fps cap, 3-4 players on Low** | `settings.gd` | `effective_max_fps()`: quality 0 + 3-4 panes = 30 fps (a lower user cap wins), applied on every scene change. | steady pacing on Switch in split-screen |

### Rules for new content (all lanes)

1. **Pawns: every material slot is a draw call, plus one per shadow split per view.** RigSkin merges
   per material *instance*, and colour-batched `Mats.toy(c, rough, finish)` parts per *finish*. Give
   multi-coloured toy parts `Mats.toy` colours (one draw for all of them), keep unique
   StandardMaterial3D only for what really changes per instance (team tint, hit flash, eyes). The
   vehicle/walker toys (tank, plane, racer, doll, teddy, robot) still use 10-14 StandardMaterial3D slots
   each: the biggest draw-call lever left (`sc_drawcensus` lists slots per rig).
2. **Movable props**: a `PhysicsProp` with its meshes as children, materials from Mats. They are drawn
   from merged chunks while asleep. Object-space mapped materials (triplanar wood with `world = false`,
   fabric prints) can't join a chunk (the texture would slide): prefer UV/atlas or toy plastic for small
   movable things.
3. **Static decoration**: plain MeshInstance3D children of the room / StaticBody3D props, no script on
   them or their parents (scripted subtrees are never merged), `layers` = 1, no per-instance
   `transparency` / overlay / visibility range. WorldBatch merges and LODs them; a mesh that should stay
   separate gets meta `no_merge`.
4. **Never animate `Label3D.modulate` / `text` every frame** (it rebuilds the text mesh): fade with
   `GeometryInstance3D.transparency`, move it with its transform.
5. **UI**: don't create StyleBoxes or call `add_theme_*_override` every frame; update on change.
6. **Per-frame scripts in split-screen** run once per view (HUD, camera) and posing runs for every
   pawn near any camera: gate work on AnimLod levels and on change.
7. **Lighting on Low** (lighting lane lesson, kept): no room-wide spot lights (a second pipeline set on
   Mobile, +200 MB), shadowed positional lights only where they matter. Additive light-shaft cards are
   overdraw: fill-rate is what a handheld Switch has least of; keep them few and narrow on Low.
8. Run `tools/switchbench.ps1 -Tag x -Configs low_1p_720,low_4p_720` before and after a content change
   and compare draws / prims / cpu / gpu; `budget -Low` and `budget -Extra "--players=4"` must PASS.

### Tried, measured, not kept

| Idea | Measured / reason | Status |
|---|---|---|
| Split the room shell merge into 48-unit cells (culling + LOD per chunk) | room draws 26 -> 88 for a few k triangles saved: the shell is cheap in triangles (71k) | reverted |
| Cross-prop static merging | generic and on, but in the bedroom no two static props share a material inside one cell (roughness values differ), so it merges nothing here; it will on maps with repeated furniture | kept (0 effect here) |
| Occlusion culling (ArrayOccluder3D per cell from the exact static casters) | 4-player: -7 % draws, +0.3 ms render CPU per view; 1 player: no draw change | code kept, **off** (`rendering/occlusion_culling/use_occlusion_culling`); try it on big walled maps |
| FSR 1 on the Switch profile | the 0.75-scale image did not change at all on the Mobile renderer in 4.7 (pixel diff = noise), no cost change either | not kept, bilinear as before |
| One shadows-only skinned twin per toy (all casting slots in one surface) | shadow draws -0 % (1 player) / -12 % (4 players) for a second skinning pass per toy and +5 MB | dropped |
| Texture cap on Low (drop the top mip of 2048 maps) | ~-15 MB VRAM, but the floor uses mip 0 within ~15 units of the camera even at 960x540 (45 texels/unit vs ~66 px/unit at 10 units): visible blur on the floor under the player | not done |
| 30 Hz physics on Switch | would halve physics CPU but changes jumps, vehicles and projectiles; needs gameplay tuning | not done (measure on hardware first) |
| Vertex compression (`ARRAY_FLAG_COMPRESS_ATTRIBUTES`) | needs tangents whenever normals are present: adding them costs what compression saves | not done |
| Colour-batching more pawn slots | fighter toys now share slots only per (finish, roughness): their parts use 6-8 different roughness values, so the gain was 1-2 slots per toy; vehicles/walkers use StandardMaterial3D per colour (vertex-colour albedo would be a new shader variant) | partial (see rules) |

### Known issues / notes

* **Load time**: WorldBatch adds 0.4-0.6 s per match build on this PC (`[batch] ... ms` in the log; of it
  LODs 120-260 ms, the rest GDScript merging), plus ~0.5 s once per session for the toy rig LODs (cached
  per toy kind). A Switch CPU is ~5x slower: cache the LOD'd meshes on disk (keyed by map + rig) before
  shipping, or move the merge loops to native code.
* The contact shadows (light lane) still cost ~1-1.5 ms every 3rd physics tick on this PC when bots move
  (p90 tick ~5 ms): on Switch that is the biggest single spike left on the main thread; next step would
  be updating only surfaces near a camera or spreading receivers over ticks.
* `ImporterMesh.generate_lods` needs the meshoptimizer module in the export template (it is in Godot's
  standard templates; check the console port). Without it the meshes simply have no LODs.
* A prop that moved stays individually drawn until it falls asleep inside its chunk's bounds; on
  network clients moved props never re-join (no sleep signal there).
* On **High** the full toy shader and the surface shader map relief/wear in object space, so movable
  toy-plastic props and books are not chunked there (they are on Low, whose shader variants strip those
  layers): High gains less from WorldBatch than Low.
* The benchmark plays a real fight (explosions, wrecks): two runs of one config differ by ~10 % in draw
  calls; timings share the PC with other agents' games. Medians/means of 2 runs are reported.
* Godot's TIME_PROCESS / TIME_PHYSICS_PROCESS monitors are the worst frame of the last second, not a
  per-frame cost: use the bench's own probe.
* Exit warnings (ObjectDB / resources in use / PagedAllocator pages) are the pre-existing script-cycle
  exit leaks (see "Leaks and growth status"), unchanged by this work.

## Graphics pass (gfx lane, 2026-12-10)

What changed is in docs/LIGHTING.md ("Graphics pass") and docs/ART.md ("Low profile on the Mobile renderer").
No new shader variant, no new texture, one more light on High in the hallway (`GIFill`). Before = main
3882a9f, after = gfx branch, same machine and session, gated runs (seed 1234, fixed 60 fps).

| Run | before: static / VRAM / nodes / draws / shaders | after | limit |
|---|---|---|---|
| `budget` High | 181.6 / 756.8 / 3041 / 1967 / 17 | 182.0 / 760.8 / 3089 / 1947 / 16 PASS (3 runs: static 180.8-182.5, VRAM 756-761) | 195 / 830 / 3500 / 2350 / 22 |
| `budget -Low` | 167.1 / 234.3 / 2851 / 580 / 17 | 166.0 / 241.6 / 2812 / 546 / 17 PASS (3 runs: static 165.6-167.7, VRAM 242-246) | 170 / 265 / 3200 / 800 / 20 |
| `story_budget -Low` (worst chapter, static) | 171.3 | 171.6 PASS (ch.1-7: 170.0 / 170.7 / 165.3 / 163.8 / 171.6 / 170.0 / 167.2) | 175 |

`switchbench` (Low, medians, 2 runs each; GPU ms on the test PC, the GPU is shared with other games):

| config | GPU ms before | after | VRAM before | after |
|---|---|---|---|---|
| low_1p_720 | 1.46 / 1.48 | 1.68 / 1.67 (+14 %) | 235 / 231 | 240 / 240 |
| low_4p_720 | 2.21 / 2.18 | 2.29 / 2.28 (+4 %) | 251 / 247 | 263 / 262 |
| low_1p_540 | 1.28 / 1.24 | 1.30 / 1.26 (+2 %) | 215 / 216 | 219 / 220 |

CPU per frame is unchanged (4.4-4.6 ms 1 player, 6.0-6.1 ms 4 players). The whole cost on Low is **MSAA 2x**
(`Settings.PRESETS[0].msaa`): about +9 MB VRAM in `budget` (a second colour + depth sample at 960x540) and
+0.2 ms GPU at 720p on this PC. The shader side is free or cheaper: the `MOBILE` block is a smoothstep and
two multiplies, and floors reflect less. If a real Switch turns out fill-rate bound docked, set that preset
value back to 0: everything else in the pass stays (FXAA alone leaves the stair-steps of the 0.75 scale).
High: the room-sized shadow pancake and the hallway fill cost nothing measurable (draws 1967 -> 1952).

## Graphics pass 2 (gfx lane, 2026-12-10)

What changed is in docs/LIGHTING.md ("Graphics pass 2"): a Low ambient-occlusion stand-in (terms inside the
existing LOW shader variants + one more layer in the contact occlusion maps) and, on High, a fill light in
rooms whose curtains are shut. No new shader variant, texture, draw call or node on Low; on High one omni
per shut room. Before = main ea903b6 (pass 1), after = gfx, gated runs (seed 1234, fixed 60 fps).

| Run | before: static / VRAM / nodes / draws / shaders | after | limit |
|---|---|---|---|
| `budget` High | 182.0 / 760.8 / 3089 / 1947 / 16 | 181.2 / 755.0 / 3048 / 1916 / 14 PASS | 195 / 830 / 3500 / 2350 / 22 |
| `budget -Low` | 166.0 / 241.6 / 2812 / 546 / 17 | 164.5 / 241.0 / 2812 / 551 / 16 PASS | 170 / 265 / 3200 / 800 / 20 |

Not measured yet when this was written (the PC was in use): `story_budget -Low`, `switchbench`. Expected
cost on Low: the wide occlusion layer is baked at room build (more polygons filled and one more blur per
surface, CPU, once); the shader terms are two smoothsteps on walls and two on surfaces, no texture fetch.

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
| `tools/switchbench.ps1 -Tag x [-Repeats 2] [-Configs ...]` | Switch proxies: draws / triangles / CPU split / GPU / memory per profile x players x resolution (see "Switch 1") |
| `shot.ps1 -Scenario drawcensus [-Low]` | visible meshes by kind (pawns, physics props, static props, room) with triangles; material slots per toy rig; props drawn from batches |
| `shot.ps1 -Scenario cpusweep [-Low]` | CPU per frame / physics tick as node groups are switched off (props, sleeping toys, bot AI, HUD, posing) |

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
| RD staging buffer | up to 128 MB (default) | 32 MB, then 16 MB (switch branch: -17 MB VRAM on Low) |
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

**Low static limit raised 170 -> 175 MB (2026-12-13, with the radio and barks merges; 2-player 175 -> 180,
4-player 178 -> 183).** The 170 was set on 2026-12-09 as the worst measured value plus about 10 % (Low read
~160 then). The story voices and the team intro took that margin: main read 168.4-169.4 before these merges,
and end-of-match static still moves 1-2 MB between gated runs. The radio (up to +2.4 MB after the first drive)
and the barks (+1-1.5 MB: script, manifests, a few cached clips) could not fit. The limit stays a regression
gate, not a hardware ceiling: on Switch, static + VRAM is about 410 MB of ~3.2 GB usable. The next feature that
needs room should find a saving first. `story_budget` moved the same way (175 -> 180, working target 173 -> 178;
docs/STORY.md §15): story Low read 174.0 worst before these merges and 176.6 after.

### Gating rule (which numbers block a merge)

`budget`, `story_budget` and `house_story_budget` are **gated runs**: `tools/shot.ps1` adds `--seed=1234`
and `-Engine "--fixed-fps 60"` to them on its own (it prints `gate: ...`), so bots, toy spawns,
possession choices and particle CPU work repeat run to run. `-Random` turns both off (`--seed=0`) for
exploratory runs; a `--seed=` in `-Extra` or a `--fixed-fps` in `-Engine` is kept as given.

| Metric | Role | Why |
|---|---|---|
| static (`mem`) | **gate** | exact; seeded + fixed-fps runs spread ~1 MB (Low 160.4 / 161.1 / 161.0) |
| VRAM (`vid`) | **gate** | exact allocations (Low 231.0 / 231.0 / 231.9) |
| nodes, objects | **gate** | counts, repeatable with the seed |
| draw calls | **gate** | repeatable with the seed and a fixed frame step |
| working set (`ws`) | **loose alarm only** | ±15 MB even seeded (driver and shader-compiler heaps); act on it only when it moves 80+ MB or the other metrics move with it |

A **release** export (`tools/export.ps1`) has a working set about **60 MB lower** than the editor binary
(less code mapped; private bytes are equal) and reports static = 0 (`MEMORY_STATIC` is a debug-only
counter), so budgets are measured on the editor binary; see docs/RELEASE.md for the release table.

## Switch / low-memory export

Add the custom feature tag `low_mem` to the console export preset. `project.godot` then switches to the
Mobile renderer, a 128 px reflection atlas, 2048/1024 shadow atlases, a 16 MB staging buffer and 4 worker
threads, and `Settings` starts in the Low profile (quality 0, 0.75 render scale). On PC the same profile is
`shot.ps1 -Low` / `play.ps1 -Low` (`--rendering-method mobile -- --switch-profile`).
Measure an exported release build too (smaller binary, stripped shaders) once export templates exist.
With 3-4 local players the Low profile caps the game at a steady 30 fps (`Settings.effective_max_fps`).
Every map gets WorldBatch + LODs automatically (end of `MapBuilder.build()`); `--no-batch`, `--no-lod`,
`--no-shadow-proxy`, `--keep-mesh-cache` and `--batch-debug` switch parts off / log them for A/B runs.

## Remaining opportunities

1. **Shader variants** (texture lane, 2026-12-08: 16-17 in a High match, 14-16 on Low): the fabric,
   textured-StandardMaterial3D (world/object triplanar) and teddy-fur variants are gone (floors, wood,
   fabrics, paper and books are one `surface.gdshader` variant; fur shares the plastic variant). Left as
   candidates: window glass (a lit transparent variant for one object), sunbeam dust motes (lit
   transparent billboard, High only), the chute's cull-disabled plastic, and the two plastic systems side
   by side (`Mats.toy` ShaderMaterial for props, `lit_base` StandardMaterial3D for pawns). Each lit variant
   ≈ 40 MB on High. See docs/ART.md for the current list.
2. **First-use compile hitches**: the first explosion / impact / wreck of a match still compiles its
   variants (one frame drops to ~2 fps once). Rendering each effect once, hidden, during the match
   load would move that to the loading screen (same memory).
3. **Split-screen on High** keeps one SDFGI volume per viewport (1.7 GB VRAM with 4 players): consider
   SDFGI off (or Medium) when 3–4 local players are in.
4. Measure an **exported release** build; consider the 4.5+ shader baker for consoles.
5. Engine: ReflectionProbe atlas leak when a scenario is freed (worked around by sharing the root
   World3D) — worth an upstream report with the `probeleak` scenario.


## Online traffic and the MTU (run 6)

Unreliable packets must fit one ENet packet (MTU 1392 bytes): a fragmented unreliable packet is lost
whole if any fragment is. `net.gd` splits snapshots (19 floats a pawn) and prop rows (8 floats a prop)
into parts of at most 1100 payload bytes (`MAX_UNRELIABLE_BYTES`). Each snapshot part updates its pawns
at once; a pawn missing from a snapshot is only removed once every part of that snapshot arrived, so a
lost part never deletes anybody. The server prints `[net] snapshot N: pawns, bytes in parts` every 10 s.
nettest, 10 bots: 32 pawns = 2432 B in 3 parts (one 2140-byte packet before); two clients on one server
both joined and moved.

## Apartment memory while rooms stream (run 7, `house_cycle`)

Private bytes from the watchdog's `ram_curve.txt`; a lap = hallway -> each room -> hallway (teleports,
blocking builds), editor binary, gated seed. With baked merges (run 6) a room build adds no lasting
memory and almost no peak:

| Profile | lap 0 (cold) | lap 1 | lap 2 | lap 3 | build peak over the lap end |
|---|---|---|---|---|---|
| High | 2377 | 2674 | 2665 | — | 0-60 MB (run 5: +250-500) |
| Low | 1298 | 1386 | 1400 | 1401 | <= 7 MB |

There is no creep: run 6's "~40 MB per lap" on Low was the first lap filling (every room loaded once:
shaders, caches, nav regions). What the High plateau (~2.65 GB) is made of, one knob at a time (±100 MB
run to run): toys off (`house_cycle --notoys`) 2.28 GB (-400 MB: toy rigs and their skinned buffers),
contact shadows off (`--light_off=contact`) 2.32 GB (-350 MB), WorldBatch off 2.56, nav off
(`--house_nonav`) 2.54, contact maps static only (`--contact_nodyn`) 2.59. The source meshes the room
builders create are not a factor on High (the MeshGen cache keeps them across builds), so skipping them
for baked rooms was not done (risky, small gain: Low's 300-900 ms "props" step only).

## Toy material slots (run 7: looked at, left as they are)

`drawcensus -Low` lists the material slots per toy rig: tank 11, plane 10, racer 11, doll 14, teddy 11,
robot 11 (StandardMaterial3D plastic), knight / dino / monkey / ninja / pirate 7-11 (mostly the toy
ShaderMaterial, already colour-batched by RigSkin). Colour-batching the StandardMaterial plastic too
(vertex colour as albedo in `Mats.lit_base`, a white copy per toy, the hit flash remapped) kept the
close-ups identical but barely removed a slot (tank 11 -> 11, doll 14 -> 11): every part has its own
roughness (tank 0.15 / 0.3 / 0.36 / 0.4 / 0.6 / 0.75), plus the flashing body materials, team and eye
materials. Draws even rose (budget -Low 572 -> 609, 4 players 2253 -> 2500; +1 shader, +4 MB static), so
it was reverted. Both budgets pass with headroom (800 / 3000 draws). If draws ever need it:
- (a) snap roughness to 2-3 values per toy: ~11 -> 4-5 slots, a slight gloss change, no colour change;
- (b) a toy ShaderMaterial copying the StandardMaterial plastic with roughness and colour per vertex:
  identical look, ~3 slots per toy, but one more shader variant (~40 MB on High).

## Toy spawn spikes in the apartment (run 7)

The 200-900 ms frames in the `apartment` walkthrough were game work, not machine load: every one lined
up with a toy spawning ("toy knight spawned in 544 ms (main thread)", logged by the House when a spawn
takes > 40 ms). A kind's first spawn bakes its rig on the main thread (`RigSkin._build_shared`: part
arrays + LODs, 60-850 ms, tank the worst), and `RigSkin.release` drops a kind when its last instance
goes, so every room that streamed in again re-baked its toys.
- **High:** `RigSkin.keep_cache` (set by the House for the match, trimmed when it ends) keeps every kind
  baked, like the MeshGen mesh cache. Walkthrough: max frame 452 -> 202 ms, p99 134 -> 49 ms, spawns
  over 40 ms 146 -> 11 (each kind once, at its first, blocking build); memory unchanged.
- **Low:** the release-on-last-instance rule stays (keeping kinds cost +3.5 MB static in story ch.6).
  Prewarming them on a worker while the room streams in (`RigSkin.prewarm`, `--house_rig_prewarm`) was
  measured and is off: the toy's own build for it still runs on the main thread (up to 1.2 s under load)
  and the frames around it got worse (0.9-1.6 s against 0.4-0.6 s). Low walkthrough: max 522 ms, p99
  41 ms (unchanged from main within noise). Reading the part arrays back from the GPU was not the cost
  (removing the read-backs left the bake time the same): the GDScript array work and the LODs are.
  Next lever: move `_build_shared`'s per-vertex loops to native code (MeshDataTool / packed-array math)
  or cache baked rigs on disk like the room merges.
- `story_budget -Low --inplay`: ch.6 is over 175 on main too (176.3 / 178.0 in two runs; this branch
  179.5 / 180.5): in-play enemies of five kinds; the story lane's.

## Toy rigs baked on disk (run 8)

A kind's rig (skin + skinned meshes with their LODs) is saved once and loaded afterwards instead of
running `RigSkin._build_shared` (60-1200 ms of GDScript vertex loops and LODs on the main thread):
`res://assets/baked/rigs/q<quality>/<kind>.res` made at export by the `rig_bake` scenario
(`tools/export.ps1`, High and Low, ~5.6 MB a quality), else `user://bake/rigs/<hash>/q<q>/` on a kind's
first bake. Keyed by a hash of src/pawns, rig_skin, mesh_gen, mats, mesh_lod and the engine version
(`manifest.json` "rig_hash"), and each file carries the rig's shape signature (bones, parts, part mesh
shapes, colours): a mismatch bakes live and rewrites it. The release-on-last-instance rule on Low is
unchanged (a kind's geometry is dropped with its last toy and loaded again next time, 3-30 ms).
`--no-rig-disk` turns it off. `apartment -Low`, same machine load: spawns over 40 ms 131 -> 14 (max
1232 -> 80 ms), walkthrough max frame 607 -> 251 ms, p99 73.8 -> 66.5 ms (the rest is room builds and
other games on the machine).

## Session caches on Low: chapter carry-over and free-play build-up (run 10)

`shot.ps1 -Scenario story_retain -Low -Extra "--chapters=pg,--room=living_room+kitchen+bedroom+bathroom+hallway,--laps=3"`
logs static memory at each stop, then at the menu, then drops each session cache one at a time with what it
held. Findings: no lap-to-lap leak (lap 1 = lap 2), but the material cache (`Mats._cache`) kept every
material of rooms that had streamed out (~100-450 entries, ~3 MB), and a match started from the menu kept the
menu's materials and source meshes (266 / 906). On Low the House now drops cached materials and source meshes
that only the caches hold: at match start (`Mats.trim_unused()` + `WorldBatch.trim_mesh_cache()`) and after
each room unload, once no room is building on the worker (`--no-trim` turns both off).

| Free play, lap 2 (static MB) | living room | kitchen | bedroom | bathroom |
|---|---|---|---|---|
| before | 179.4 | 177.2 | 180.2 | 174.3 |
| after | 175.9 | 173.6 | 176.9 | 170.4 |

`story_budget -Low --inplay` (main ae7b5d6): ch.6 alone 177.0 -> 175.3 / 175.4; ch.6 right after ch.5
178.9 -> 175.0 / 173.4 (the carry-over is gone). Walkthrough frames unchanged (apartment -Low max 162 vs
191 ms). Caution when measuring stalls: any edit under src/map, src/interact, mesh_gen, mats changes the
room-bake hash, so the next runs merge rooms live (LODs on the main thread, 0.4-1.4 s frames) until the
user:// bakes are written again; compare runs only after a warm-up run of the same code.

About 25 MB stays above the first menu after a story session even with every cache dropped (allocator
pools, compiled story scripts); it does not grow (chapters 6+6+6 in one process: 185.0 / 186.0 / 185.1).
