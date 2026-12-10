# Story mode: lanes and shared contracts

Three agents build story mode in parallel, each on its own branch and worktree. The lead merges their milestone hand-offs into `main`. After each merge, the other lanes run `git -c safe.directory=* merge main` to pick up the new code.

## Who owns what

| Lane | Branch / worktree | Owns |
|---|---|---|
| **story** | `story` / `C:\wamp64\www\toybox-story` | `docs/STORY.md`, `src/story/**`, story bible, quests/objectives, dialogue and cutscenes, saves, journal/map/compass UI, the "Story" menu entry, chapter data, story enemies and bosses |
| **interact** | `interact` / `C:\wamp64\www\toybox-interact` | `docs/INTERACTION.md`, `src/interact/**`, the `Interact` autoload, the interact input action and prompt UI, making household objects usable (it edits the decor/prop code in `src/map/rooms/*.gd`, `MapBuilder._bedroom_decor` and `src/map/book_prop.gd`) |
| **house** | `house` / `C:\wamp64\www\toybox-house` | `docs/HOUSE.md`, `src/map/house/**`, the connected `apartment` map, hallway and extra rooms, room streaming, door openings (`MapBuilder._house_shell`, `door_of`), named markers |

### Rules between lanes

- **Owned files:** don't edit files another lane owns. The exception is small hook lines (a one-line call, a signal connection); say so in the commit message.
- **Contract changes:** if you need a change to a contract below, write it in your `AGENT_STATUS.md` under "Contract requests", code against a stub meanwhile, and say so in your hand-back. The lead relays it.
- **Scenarios:** go in your own block at the end of `src/dev/scenarios.gd` (`# --- story ---`, `# --- interact ---`, `# --- house ---`).
- **French strings:** go in your own `tools/i18n/fr_<lane>.py`, which defines `FR = {...}`. Add a single merge line to `make_csv.py` (`FR.update(fr_<lane>.FR)`). `assets/i18n/strings.csv` is generated: on merge conflicts the lead regenerates it.
- **New autoloads:** only `Interact`, added by the interact lane. Story and house hang their nodes off the match: `match.story`, `match.house`.
- **Nettest ports:** story 24707, interact 24708, house 24709.

## 1. Interaction API (interact lane builds it; the other lanes consume it)

**Autoload `Interact`** (`src/interact/interact.gd`). It is a registry keyed by **stable string ids**, `<room_id>.<object>[_<n>]`, lowercase snake_case. Examples:
- `kitchen.fridge`, `kitchen.microwave`, `kitchen.toaster`, `kitchen.tap`;
- `living_room.tv`, `living_room.remote`, `living_room.book_3`;
- `bathroom.tap_bath`, `bedroom.drawer_2`.

The full list lives in `docs/INTERACTION.md`. Ids are the same in single-room maps and in the apartment.

**Signals.** They fire on the server or offline host. Clients receive state through replication.

| Signal | Fires when |
|---|---|
| `interacted(id: String, verb: String, actor: Node)` | an interaction succeeded. `actor` is the pawn (trooper or toy); `actor.participant` is valid. |
| `state_changed(id: String, state: Dictionary)` | an object's state changed |
| `item_revealed(container_id: String, item_id: String)` | a container opened and showed its content |

**Verbs:** `use`, `open`, `close`, `pull`, `push`, `toggle`, `press`, `pick_up`, `drop`, `insert`, `read`, `collect`.

**Functions:**

| Function | Does |
|---|---|
| `get_state(id) -> Dictionary` | e.g. `{"open": true}`, `{"on": true, "channel": 2}`, `{"water": 0.6}` |
| `set_state(id, patch: Dictionary)` | Server only. Replicated. Persists while the object's room is unloaded: objects read the registry in `_ready`. |
| `set_locked(id, locked: bool, reason_key := "")` | The story locks objects ("It's stuck." / "Needs a heavy toy"). The prompt shows the reason. |
| `set_contents(container_id, item_id: String)` | Books, drawers, cupboards, fridge shelves and boxes reveal `item_id` when opened. `""` means empty. A revealed item is an interactable with id `<container_id>.item` and verb `collect`. |
| `export_state() -> Dictionary` / `import_state(d: Dictionary)` | The whole registry, for story saves |
| `set_mode_enabled(on: bool)` | Off by default in versus modes (`GameMode.interactables := false`); story mode turns it on |
| `find(id) -> Node` | Returns the live object, or null if its room is not loaded |

**Requirements.** An interactable may declare `requires` (toy types, e.g. `["robot", "tank"]`, or `"trooper"`). The prompt then explains the requirement instead of offering the action ("Needs a heavy toy").

## 2. House API (house lane builds it; story consumes it)

**The map.** `MapLibrary` map id `apartment` assembles the rooms with offsets. Each room keeps its local layout and its existing builder, so interactables come along automatically. Room ids:
- `bedroom`, `kitchen`, `bathroom`, `living_room`, `hallway`;
- new rooms are named through the lead once the story bible asks for them.

The single-room versus maps stay unchanged.

**`House` node**, at `match.house` (null on single-room maps).

| Member | Does |
|---|---|
| `signal room_entered(participant, room_id: String)` | a participant entered a room |
| `signal room_loaded(room_id: String)` / `signal room_unloaded(room_id: String)` | streaming events |
| `room_of(pos: Vector3) -> String` | which room a position is in |
| `neighbours(room_id) -> Array` | the rooms connected to it |
| `is_loaded(room_id) -> bool` | whether it is in memory |
| `marker(name: String) -> Transform3D` | Named markers come from room data (`room.markers = {"<name>": Transform3D or Vector3}`), addressed as `<room_id>.<name>`. They serve as quest targets, spawn points, cutscene cameras and save positions. |
| `teleport(pawn, marker_name: String)` | Loads the room first; used by save/load and chapter starts |
| `preload_room(room_id)` / `release_room(room_id)` | Cutscenes and set pieces keep a room loaded |

**Streaming.** The current room and its neighbours are loaded; far rooms are freed. Loads are hidden by transitions: crawling under a door, a vent. Story mode is single-player, so streaming follows the local player.

## 3. Story (story lane)

- **Consuming the APIs:** story uses both APIs above. Until they are merged into `main`, it codes against these exact signatures through a thin stub in `src/story/stubs/`, deleted once the real code lands.
- **Saves:** `user://story/slot_<n>.json`:
  ```
  {version, chapter, quests, inventory, collectibles, interact: Interact.export_state(),
   position: {room, marker | transform}, toys_unlocked, play_time}
  ```
- **Room requests:** story tells the lead which extra rooms the bible needs (name, size feeling, key objects). The lead passes them to house.

## 4. Reach check (run before every story push)

`story_smoke` teleports the hero next to each target, so it never notices a target a player can't get to. The
static reach check does: it reads the story data and a dump of the built world and says, for every objective
of every chapter, side quest and challenge, on Low and on High, whether a human can do it.

```
python tools/story/reach_check.py              # blockers fail (exit 1): UNREACHABLE, MISSING, LOW-ONLY-MISSING
python tools/story/reach_check.py --only ch3    # one file (name prefixes)
python tools/story/reach_check.py --all         # also the OK lines (target, position, toy, stand surface)
python tools/story/reach_check.py --strict      # SUSPECT lines fail too
```

**The world dump** (`tools/story/reach_world.json`, committed) holds the room transforms, every house and
story marker in world space, the walkable nav mesh of each room and every live Interactable (focus, reach,
requirement, target radius) with stand points around it and their line of sight, for quality 0 (Low, where
the upper bookshelf books are not built) and 2. Remake it when `src/map` or `src/interact` change (the check
warns when they no longer match): a headless run, no window, ~30 s, ~400 MB, under the RAM watchdog:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 -Scenario story_reach -Headless -Timeout 600
```

**The model** is the game's: an object is usable when `|pawn origin + UP*0.9 - focus_global()| <= reach` with a
clear line of sight (the prompt; the server's +2.5 slack doesn't count). A pawn stands on the nav mesh: the
floors, plus islands each toy can jump to (jump heights read from `src/pawns`; robot hover, doll/ninja double
jump; planes fly but don't press things), plus the story's own ways up: `climb` hooks of the file's spots,
teleports and the chapter start. What the nav mesh can't see is listed at the top of the script (`PLATES`:
the bath's wade floor; `LINKS`: the craft-stick stairs; `LAUNCHES`: the toaster): keep them in step. Named
toys rest where they fall, at their cast marker or where the last `move_toy` put them (`move_toy` is saved,
per chapter). Challenges and post-game quests are checked in the free-play context (no chapter spots).

**Verdicts.** `UNREACHABLE`: nowhere a toy allowed to do it can stand in reach. `MISSING`: unknown object,
marker, item source or named toy. `LOW-ONLY-MISSING`: only built on High. `SUSPECT`: works, but only in a
way the text may not lead to (a toy it doesn't name, no line of sight, an air route for a race ring). A
reviewed SUSPECT goes in `tools/story/reach_reviewed.json` (`"<file>:<quest>:<objective>:<target>": "why"`).

**Fixing a finding, for humans:** lower or move the object, raise `reach` for look / pull-from-below actions,
add a story `climb` spot (spots + `on_interact` climb + a house marker to land on), move the toy with
`move_toy`. Never make the check pass by teleporting or by easing content the player sees.
