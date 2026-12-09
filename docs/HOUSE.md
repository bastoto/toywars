# The connected apartment (house lane)

Story mode plays in one apartment: the four rooms of the house (`docs/ROOMS.md`) joined around a new
hallway hub, as in the story bible (`docs/STORY.md` §4). Map id **`apartment`** (`MapLibrary.get_map`,
not in the versus room list). The four single-room versus maps are unchanged (`house_diff`: identical
shells; their builders, props, spawns, lights and nav are the same code paths as before).

Code: `src/map/house/` (loaded on demand: the versus maps never compile it; `match.house` is typed `Node3D`
for that reason, it is a `House`) — `apartment.gd` (layout, doors, markers), `hallway.gd` (the hub room),
`house_shell.gd` (door openings), `house.gd` (the `House` node: API and streaming), `house_light.gd`
(one sun + environment blended between rooms).

## Layout

World: y up, -Z = north, 1 unit ≈ 2.8 cm. Every room keeps its own local frame (window on its local
north wall, door on its local south wall) and is placed with an offset and a quarter turn so that its
window is on an outside wall and its door faces the hallway. Interiors touch with 8 units of wall
between them (4 per room), so each doorway is an 8-deep opening.

```
                       z=-172 +--------------+
                              |  BATHROOM    |  rot 0    centre (-20, -126)   window N
                       z=-80  +------D-------+                    +-------------+ z=-168
 +-------------+   x=-110 +----------D-----------------+ x=50   x=58|  KITCHEN   |
 |  BEDROOM    D----------D      HALLWAY (hub)         D----------D rot -90     |
 |  rot 90     | z=-72..-8+----D-----------------------+            | (120, -88) |
 | (-174, 4)   |               D                                    | window E   |
 | window W    |    x=-110 +---D------------------------------------+------------+ z=-8
 +-------------+           |   LIVING ROOM   rot 180   centre (0, 85)    |  (cat flap
       z=76                |   window S                                   |   here in B)
                           +----------------------------------------------+ z=170
```

| Room | Centre (x, z) | Turn | Size (w × d) | Window faces | Door (room-local x on its south wall) → hallway wall |
|---|---|---|---|---|---|
| hallway | (-30, -40) | 0° | 160 × 64 | none | — |
| bedroom | (-174, 4) | 90° | 144 × 112 | west | x 44 → west wall |
| kitchen | (120, -88) | -90° | 160 × 124 | east | x 48 → east wall |
| bathroom | (-20, -126) | 0° | 112 × 92 | north | x 26 → north wall, hall x 36 |
| living_room | (0, 85) | 180° | 220 × 170 | south | x 70 → south wall, hall x -40 |

The kitchen and the living room share 52 units of wall (x 58..110, z -8..0): the cat flap goes there
(milestone B). `Apartment.doors()` checks at load that each room's door and its hallway opening line up.

**Doors.** `room.openings` (`MapBuilder.openings_of`) turns the decorative door into a real 30 × 72
opening: the wall is split around it, skirting and chair rail stop at the casing, jamb and head linings
line the opening, a threshold saddle crosses it. The door leaf hangs on the **hallway side**, ajar
58–64° (so no room's layout, spawns or props move), painted like the room it belongs to; it is solid
(toys walk round it). Single-room maps have no `openings` key and build exactly as before.

**Hallway** (`hallway.gd`, theme `hallway`): dusty lavender paint over slate-navy panelling, tinted
herringbone parquet (the living room's texture set: no new texture), long red runner, radiator, tall
teal hall cabinet with the cardboard **STORAGE** box on top (two drawers, two doors over two shelves),
the craft-stick spiral staircase beside it (the walkable way up), coat stand with a coat and scarf and a
kid's yellow raincoat dropped at its foot, shoe rack, kids' drawings and a poster, key board, three dome lamps. No window: the mood is lit by the
ceiling lamps (`Lighting.THEMES.hallway`, `room.ceiling_lamps`), its ambience is room tone + radiator
pipes + clock, reverb `[0.35, 0.55, 0.16]`.

## House API (`match.house`, contract §2 — no deviation)

| Member | Notes |
|---|---|
| `room_entered(participant, room_id)` | per participant with a pawn, on the physics tick |
| `room_loaded(room_id)` / `room_unloaded(room_id)` | after a room is fully built / just before it is freed |
| `room_of(pos)` | each room owns its floor up to the middle of its walls; outside every room: the nearest |
| `neighbours(room_id)` | from the doors (hallway ↔ each room; cat flap / vent added in B) |
| `is_loaded(room_id)` | |
| `marker(name) -> Transform3D` | `<room_id>.<name>`; Vector3 markers get an identity basis |
| `teleport(pawn, marker_name)` | loads what the marker needs at once (behind a fade), places the pawn, snaps the lighting |
| `preload_room(id)` / `release_room(id)` | pins (counted); pinned rooms come on top of the memory cap |

Extras: `marker_names(room_id := "")`, `nav_ready_for(ids)`, `start_room()` (match config
`house_start`, default the hallway), `stats` (per-room load timings), `events` (streaming log),
`debug_state()` (one line for the dev heartbeat).

**Time of day per visit.** A room shows `room.time_of_day`, else the match's `config.time_of_day`
(`Lighting.TIMES`: morning, afternoon, golden, night). `config.house_times = {room_id: time}` sets rooms
for the whole visit at match start. `set_time_of_day(t, room_id := "")` changes it live: `""` = the
whole flat (rooms with their own time keep it), else one room. The shared sun, sky, ambient, exposure
and grade ease to the new mood at once (`HouseLight.refresh_moods`); a loaded room's own lamps, fills
and ambience bed follow when it is built again (its next visit). `time_of_day(room_id)` reads it.

**Markers** (75). The story bible's list (`docs/STORY.md` §13), exact names, at its suggested positions
(the same values the story falls back to on the single-room maps):
- every room: `start` (default spawn of a save / chapter), `spawn`, `door`;
- `bedroom`: desk_top, desk_edge, floor_desk, bookshelf, bed, camp, arena, door, cam_window;
- `hallway`: from_bedroom, from_kitchen, from_bathroom, from_living (arrivals, facing into the hallway),
  cabinet_base, cabinet_top, phone (+ stairs_base, stairs_top, radiator_valve, coat_pocket);
- `kitchen`: fridge_front, counter, pet_corner, cat_flap (+ vent);
- `bathroom`: tub_rim, tub_center, washer (+ vent);
- `living_room`: tv_front, piano, bookcase_top, under_sofa, cake_table (+ cat_flap).

Older names kept as aliases (same or nearby spots): bedroom toy_chest (≈ camp), play_mat (= arena),
bed_top (≈ bed), bookshelf_top; hallway hall_cabinet_top (≈ cabinet_top), storage_box, coat_stand,
shoe_rack, radiator_top, runner_rug; kitchen fridge_top, table_top, sink, window_sill; bathroom bath_rim
(= tub_rim), bath_water (= tub_center), toilet_lid, vanity_top, laundry, window_sill; living_room tv
(≈ tv_front), piano_top, bookcase, sofa_seat, coffee_table (= cake_table), hearth, window_sill.
`bathroom.washer` marks the laundry corner, where the interact lane's `bathroom.washing_machine` stands
(built when objects are on). `hallway.light_switch` marks the hall light's pull cord.
Markers live in room data (`room.markers`); the existing rooms get theirs from `Apartment.MARKERS`.

## Doors, cat flap, vent, phone (house objects, `Interact` API)

Built only when objects are on (story mode, or `"interactables": true`); otherwise the still versions.
All lockable with `Interact.set_locked(id, true, reason)` (verbs refused, reason shown in the prompt).

| Id | State | What it does |
|---|---|---|
| `hallway.door_bedroom`, `door_kitchen`, `door_bathroom`, `door_living_room` | `{open, crawl}` | Leaf on the hallway side, verbs open / close (push its bottom corner). **open**: ajar 58–64°, vehicles pass. **closed + crawl**: the leaf hangs 2.6 above the floor: the trooper walks under it (cartoon licence), tanks and big toys do not. **closed, crawl false**: a purple draught-excluder snake lies across the gap: shut. Defaults: bedroom and bathroom closed + crawl, kitchen and living room open. The hallway's nav is baked again 1.2 s after a door moves (a shut door blocks paths, the crawl gap does not). |
| `kitchen.cat_flap` | `{passes}` | Smoked flap in a white surround in the kitchen / living-room wall (world x 103, beside the bookcase): it swings away from whatever goes through and clacks back; `passes` counts the trips. Locked: red latch tab, solid. No prompt. |
| `bathroom.vent` | `{open}` | Floor vent on the bathroom's east wall; a 22-unit galvanised duct to the kitchen's west wall (behind the pet bowls; the far grille hangs off one screw). Verb push: the grille pops out and drops flat (open for good). The nav link through the duct is on only once it is open. |
| `hallway.light_switch` | `{on}` | The interact lane's pull-cord wall switch (`bedroom.gd` `switch_cord`), on the south wall west of the living-room door: verb toggle switches the hallway's three ceiling lamps (the domes stay lit decor). Real CC0 click (interact lane's `switch_click`). |
| `hallway.cabinet_1`, `cabinet_2` | `{open}` | The hall cabinet's two drawers (west, east), y 4–12: open, they slide out 9 units and a toy can stand in them (a step); containers (`set_contents`); shutting one flings out whoever stands in it (the interact lane's `DrawerInteract`). |
| `hallway.cabinet_3`, `cabinet_4` | `{open}` | Its two tall doors (hinged west / east, creak): behind them two shelves (tops y 32 and 50) toys can stand on; containers (item on the lower shelf). |
| `hallway.radiator_valve` | `{on}` | Red thermostatic head on the radiator's east end; verb use turns it half a turn with a real valve squeak. Flavour for the warm nap spot (story side quest). |
| `hallway.coat_pocket` | `{open}` | Patch pocket of the kid's raincoat lying at the coat stand's foot (the grown-ups' coat hangs out of reach). Open: the flap lifts with a cloth rustle; container. |
| `hallway.shoe_rack` | `{open}` | The red trainer at the east end of the rack's bottom shelf: open, it tips onto its side (shoe thud) and shows what was hidden in it; container. |
| `hallway.phone` | `{waiting, plays}` | Answering machine on the new hall table (blinking red light while a message waits). Verb press: beep, the tape turns. Story: set `{waiting: true}`, play its line on `interacted("hallway.phone", "press", actor)`. |

Recommended story use (bible §13): bedroom door `{open: false, crawl: false}` + locked during ch.1, then
`{crawl: true}` at its end; bathroom door `{open: false, crawl: false}` + locked until ch.3, then
`{crawl: true}` and unlocked; kitchen and living-room doors `{open: true}`; lock the cat flap / vent until
ch.5 if needed. Sounds are real CC0 recordings (`tools/sfx/build_house_sfx.py`, `docs/CREDITS.md`).
Test: `shot.ps1 -Scenario house_objects` (verbs, locks, what fits through each passage, nav) and
`house_hall` (the hallway's cabinet / valve / pocket / rack, the staircase walk, time of day).

**The way up the hall cabinet** (ch.7 ascent; the trooper jumps 1.7 and steps up 0.75): a kids' craft
staircase, jumbo lolly sticks glued in a spiral into a wrapping-paper tube between the cabinet and the
radiator (`HallwayRoom._stairs`). 107 steps of 0.65, 16 a turn (10.5 units of head room), the first one
facing the open hallway (`hallway.stairs_base`), the last one at the cabinet's top edge pointing west
(`hallway.stairs_top`). Static, one body, one mesh (a surface per colour); its trimesh collider exists
only while a pawn or prop is within reach of the tube (Area3D; it costs ~1 MB static on Low). A scripted trooper walks it to
the top in about 40 s without jumping (`house_hall`). Flying, hovering and double-jumping toys have the
shelves behind the doors and the open drawers as shortcuts.

## Streaming

- **What is loaded:** the room the player is in and **one** neighbour, the one behind the closest door
  (from a room, always the hallway; from the hallway, once a door is within 72 units). A held neighbour
  stays until another door is clearly better or it is 100 units away (below). The cat flap and the vent
  are connections too. Pinned rooms come on top.
  Two rooms is what fits the budgets (below); the contract's "current room plus its neighbours" would
  mean all five rooms from the hub, which fails every budget.
- **Hidden loads:** until both sides of a door are loaded, an invisible gate and a dark veil fill the
  opening (nobody walks into a room that is not there or sees the void behind the door). The veil lifts
  only while it is off screen or the player is within 22 units; a room is freed only once its veils are
  off screen (or after 2 s). The ajar leaf already hides most of the far room from the hallway.
- **Threaded builds:** a streamed room's static part (shell, decor, merges, every prop and object) is
  built on a worker thread, outside the tree; the `MeshGen`, `Mats` and `RoomMats` caches are
  mutex-guarded (`_cget` / `_cput`), and everything the builders load lazily is loaded first on the main
  thread (`House._warm_for_threads`). The main thread then adds the lights, puts the room on its render
  layer, adds it in one go, batches it with `WorldBatch.apply_sliced` (yields every 6 ms), spawns its
  toys a few per frame and bakes its
  contact maps one surface per physics frame (`ContactShadows.slice_setup`). `--house_nothread` = the
  old main-thread sliced build. The start of a match builds at once (loading card). `teleport` builds
  only the marker's own room at once, and only when it is not loaded (it prints `[house] teleport to
  ...: blocking build`: hide it behind a fade); its neighbour streams in afterwards. `teleport_async`
  (await it) never blocks: the pawn waits, frozen, while the room streams in, then moves. A teleport into
  the room that is being streamed cancels that build first.
- **Baked merges (run 6, `src/core/perf/mesh_bake.gd`):** a room build is deterministic and most of
  its cost was `MeshMerge` (each merge reads its source meshes back from the GPU) plus, on Low,
  WorldBatch's static chunks / shadow proxies and their LODs. Each room's merged meshes are saved once
  (per room, quality and with/without Interact objects) and later builds load them on the worker
  thread. Every merged group carries a signature of its sources (vertex / index counts, transforms,
  colours) checked without any read-back; a group that differs is merged live (the fallback) and the
  file is written again. Files: `res://assets/baked/q<quality>/<room>[_ix][_batch].res` made at export
  time by the `house_bake` scenario (`tools/export.ps1` runs it on High and Low; `-NoBake` skips it;
  the folder is git-ignored), keyed by `manifest.json`'s hash of the builder sources (src/map,
  src/interact, mesh_gen, mats, mesh_merge, mesh_bake) + engine version; otherwise
  `user://bake/<hash>/q<q>/` on the first build of a room. `--no-bake` turns it off. Size: ~20 MB
  (High) + ~40 MB (Low). Room load (house_cycle, blocking builds, later laps): High hallway 255 -> 108,
  bedroom 552 -> 177, bathroom 340 -> 123, kitchen 420 -> 137, living room 921 -> 454 ms; Low 1238 ->
  337, 3541 -> 930, 1740 -> 481, 2582 -> 660, 3780 -> 1010 ms. Peak private bytes and the per-load creep
  did not change (High 2.3 GB with +250 MB peaks during a build, Low +40 MB per lap): they come from
  uploading the source and merged meshes, not from the read-backs. Next step: skip building the
  sources when the whole room is baked.
- **Lock-step passages (cat flap, vent):** they never count as a way out. Each has a House-owned dark
  tunnel (floor, walls, ceiling: the player stands on something whichever side is loaded) and a veil
  at each end, closed while that end's room is not loaded. Once the player is inside, the room it came
  from (and the hallway) is freed first, then the room ahead is built; its veil fades when it is ready.
  So kitchen + living room (or bathroom + kitchen) are never in memory together: a short crawl through
  the dark, ~1–5 s depending on the room and the machine (measured: vent 1.2–1.3 s, cat flap 2.6–5 s).
  The player is "in" once past the end veils (1.5 units inside) and "out" only beyond the faces again. A locked cat flap, or a vent grille that is shut or locked,
  does not start the swap. `house_passages` checks it (most rooms in memory at once: 2).
- **Freeing a room** happens a piece at a time (props one by one, then the shell's parts, ≤ 4 ms a
  frame); a teleport frees what the new spot does not need before building (never three rooms).
- **No ping-pong (run 5):** a streamed-in neighbour stays at least 10 s (`MIN_DWELL`) unless the player
  is right at another door (36); a held neighbour is only swapped for a door within 60 units
  (`SWITCH_NEAR`) that is 30 better. Door distances are 3D to the opening: a **shut** door is only its
  crawl gap, so its room is wanted within 28 units of the gap (`SHUT_NEAR`) and let go past 44 after
  its dwell; behind a **shut, locked** door only within 20 (`LOCKED_NEAR`): a story chapter with locked
  rooms runs with the hallway alone (+ an open room near the player). `house_circle` flies loops and
  dips over the cabinet end of the hallway for 120 s: 5 loads (33 before), then checks locked doors and
  quitting to the menu mid-build.
- **Exits mid-build** (match replaced, quit to menu, quit): `House._stop_worker` sets the build's cancel
  flag and waits (up to 20 s, `STOP_WAIT_MS`) while pumping the RenderingServer (the worker's mesh read-backs need the
  main thread); a build that does not stop is detached, never waited on. `HouseLight` stops it first
  (children leave the tree before the House) and waits for its LUT jobs with the same timeout: an
  outright wait there could hang at 0% CPU. Every `await` in the build checks the House is still in the
  tree (`_gone`). `house_rematch` replaces 8 matches mid-build.
- **Veils fade** (0.4 s, `Mats.fx` alpha: no new shader variant) as soon as both sides are loaded.
- **Prefetch:** from the hallway a room behind an open door starts loading when its door is within 96
  units; a held room is let go when the player walks away from its door towards another door that is
  within 60 units (and after its dwell).
- **Choosing the neighbour:** doors ahead of the player's walking direction count 30 units closer, and a
  held neighbour stays while its door is within 36 units or no other door is 30 units better.
- **Per-room render layers** (`Layers.vis_room`, bits 2–8): a room's geometry is on its own layer and
  its lights (fill, bounce, lamps, practicals — none shadowed) only light that layer plus pawns, so no
  light leaks through the walls. Movable props stay on layer 1 (they may travel). Cameras see all.
- **Reflection probes:** the project has 4 atlas slots (`reflection_count`); the window-less hallway has
  no probe and a room only gets one while fewer than `reflection_count - 1` (3) live probes exist under
  the House, counting rooms still being freed. A room's probe is freed the frame it starts unloading,
  before the piecewise free (a 5th live probe is a FATAL engine error: the ch.7 ending on High once).
- **One root per room:** `_build` refuses a room that is loaded, a blocking build cancels the streamed
  build of the same room, and a second root that ever finishes is dropped. (On main a teleport into a
  room that was streaming built it twice; the first root stayed in the tree for good: +1300 nodes and
  +0.6-1 GB working set in ch.7, and the extra probe behind the ending crash.) `house_cycle` walks
  hallway <-> every room n laps and logs ws / static / VRAM per lap.
- **Unloaded rooms** remember their physics props (room-local transform, or gone if broken) and their
  toys (unoccupied toys are freed and come back where they were left; toys driven elsewhere stay).
  Pawns standing in an unloaded room are frozen and hidden. Interactable state lives in `Interact`.
- **WorldBatch, contact shadows, LODs** run per room as it loads (`WorldBatch.batch_layer` = the room's
  layer; `ContactShadows` works in world space for placed rooms). On High/Medium the MeshGen part cache
  is kept while the apartment runs (reloads build their shell ~10× faster); on Low it is trimmed (VRAM).
- **Navigation:** each room bakes its own region the first time it loads (parse on the main thread,
  ~1 ms; bake on a worker thread, 0.1–1.2 s), in room space with the room's transform; regions stay
  when rooms unload and are stitched across the doorways (edge connection margin 2.0 while the
  apartment runs). `navcheck` preloads every room and checks paths between all of them.

## Interactables in the apartment

Every room root carries meta `room_id` (`bedroom`, `kitchen`, `bathroom`, `living_room`, `hallway`), so the
interact lane's ids (`kitchen.fridge`, `living_room.book_3`...) are the same as on the single-room maps.
`house_interact` checks the fridge, toaster, tap, drawer, TV, remote power button and a book through
`Interact.request`, then frees the room and rebuilds it: every object comes back with its registry state
(17/17 PASS: e.g. fridge open, tap on, drawer open, book pulled out, remote presses).

## Lighting across rooms (`house_light.gd`)

One `DirectionalLight3D` and one `WorldEnvironment` for the apartment, driven by each room's mood
(`Lighting.mood_of`: time of day × theme), with the room's sun direction turned with the room so it
always comes through that room's window. Inside a doorway (±9 units of its mid-plane) the two rooms'
parameters blend (ambient colour/energy, exposure, AgX contrast, glow, background, shadow distance,
sun colour/energy/softness), then ease over time (no pop on teleports). The hallway borrows the sun of
the last windowed room (the room you leave keeps its beam), and the swing to the next room's sun
happens in that room's doorway with a short energy dip. The colour grade (3D LUT) blends in quarter
steps generated on a worker thread. Reverb parameters follow the blend; each loaded room's ambience
bed plays at its weight.

## Room darkness

The interact lane's curtains and light switches (`room_light.gd`) hide a room's own window lights; the
House adds the part that lives in the shared environment (`HouseLight._dark`): with a room's curtains
shut its sun is cut, and shut with its light off (the hallway: light off, it has no window) its ambient
light, SDFGI / SSIL and exposure drop the way `room_light.gd` does on single-room maps, plus a dim cool
fill on the room's own render layer. These are part of the room's parameters, so they blend through the
doorway with the rest of the mood.

## Numbers (1280×720, RTX 3060 desktop shared with other test games: timings vary ×2 run to run)

**Memory** — `house_budget` (same metrics and limits as `budget`, no bots):

| Loaded | High: ws / static / VRAM, nodes, draws | Low: ws / static / VRAM, nodes, draws |
|---|---|---|
| living room + hallway (worst room) | PASS 1276 / 170 / 777 MB, 2497, 901 | PASS 918 / 162 / 260 MB (limit 265), 2559, 436 |
| hallway + bathroom | PASS | PASS |
| living room + hallway, after the threaded builds and the house objects (2026-12-09) | PASS 1337 / 185 / 793 MB, 2548, 910 | PASS 950 / 168 / 253 MB, 2608, 400 |
| **living room + kitchen** (both sides of the cat flap) | — | **FAIL**: static 176 / 170, nodes 3641 / 3200 (43 toys) |
| hallway + 3 rooms (old policy) | FAIL: static 201, VRAM 840, nodes 4981 | FAIL: ws 1042, VRAM 299, nodes 5816 |
| all five rooms | FAIL: static 212, VRAM 868, nodes 7254 | — |

**Run 3 (story config, lock-step passages)** — `house_story_budget` (StoryLaunch: story mode,
`house_toys` false, the chapter's named toys), the player at a marker:

| At | Low: rooms, static / VRAM, nodes | High |
|---|---|---|
| kitchen.cat_flap | kitchen + hallway: PASS 163 / 233 MB, 1670 | PASS 180 / 758 MB |
| living_room.cat_flap | living room + hallway: PASS 165 / 237 MB, 1752 | PASS 183 / 766 MB |
| kitchen.start, bedroom.start, bathroom.vent | PASS (159–165 MB static) | PASS |
| before (kitchen + living room together) | FAIL 174.5 / 170 MB static | FAIL 196 / 195 |

Walkthrough, run 3 (shared machine, 2–3 other test games running): High p99 25 ms, worst frame 129 ms,
the player waited 0.0 s at every door. Low p99 30–66 ms depending on the machine's load; the player
waited 0–2 s at a door after walking straight from another doorway (up to 6 s when the machine was
saturated). The earlier 0.4–0.5 s frames were not pipeline compilation (0 compilations in those
frames): they were the test's own screenshots (GPU read-back + PNG encoding), now left out of the
measurement. Spikes left (70–130 ms, 0 pipeline compilations) fall in room loads and frees.
`--house_throttle` (one piece of worker work per frame) and `--house_nothread` were both worse.

**Load times** (`apartment` scenario: walkthrough of every room and doorway + a 40 u/s sweep).
Before = milestone A (main-thread sliced builds); after = threaded builds (this run, 2026-12-09).

| | High before | High after | Low before | Low after |
|---|---|---|---|---|
| streamed room, worst main-thread frame (reload) | 50–90 ms (busy machine: 0.5–1.2 s) | **43–53 ms** | 58–190 ms | **41–62 ms** |
| streamed room, worst frame, first visit | ~300 ms | **52 ms** (bedroom) | ~500 ms | **47 ms** (bedroom) |
| streamed room, wall time until usable | 0.4–0.9 s | 1.0–2.2 s (on a worker thread) | 0.8–2.1 s | 1.4–3.4 s |
| walkthrough frame time, p99 | 40–50 ms | **21 ms** | 82 ms | **20 ms** |
| fast sweep, p99 | 71–963 ms | 77 ms | 108 ms | 56 ms |
| match start (hallway + one room, loading card) | 1.1–3.2 s | 1.0 s | 1.6–3.0 s | 1.3 s |

The remaining 40–60 ms frames are the main-thread part of a load: one WorldBatch group, adding the room
to the tree (~10–20 ms) and the lights. A single frame of 0.4–0.5 s still shows once per run, outside the
load steps (first sight of new materials: pipeline compilation, to look at in C).

## Scenarios

| Command | What |
|---|---|
| `shot.ps1 -Scenario apartment [-Low] [-Extra "--tod=night"]` | walkthrough: hallway views, each door from both sides, each room (player, overview, toy level), memory per stop, load timings, frame-time stats, streaming log, marker list |
| `shot.ps1 -Scenario house_budget [-Low] [-Extra "--at=living_room,--pins=a+b,--n=10"]` | memory budget with the player in a room (+ pinned rooms) |
| `shot.ps1 -Scenario navcheck [-Extra "--rooms=apartment"]` | every room loaded, paths from the hallway to every floor marker and between every pair of rooms |
| `shot.ps1 -Scenario house_diff -Headless` | the four rooms' shells vs main's builder (`shots/old_map_builder.gd`): must be IDENTICAL |
| `shot.ps1 -Scenario house_prof -Headless` | shell / decor / merge build time per room, cold and warm |
| `shot.ps1 -Scenario house_interact [-Low]` | interact-lane objects used in the apartment, state across unload / reload |
| `shot.ps1 -Scenario house_hall` | hallway objects (cabinet drawers / doors, valve, pocket, rack), the staircase walk to the cabinet top, time of day live |

The scenario code is in `src/dev/house_scenarios.gd`; the `# --- house ---` block of `scenarios.gd`
only forwards to it.

## Next

- Polish: veil fade (today it lifts off screen), a loaded room's own lamps following a live time-of-day
  change (today: on its next build), the one-off 0.4–0.5 s pipeline-compile frame. The laundry nook is
  dropped (the washing machine stands in the bathroom).
- Baked room scenes were not used: the interact lane's objects keep their setup in plain script
  variables, which a PackedScene does not save; the threaded build gives the same main-thread win.
