# Household objects (interaction)

The rooms are full of things that work: fridge doors swing open, taps run, the toaster launches toys,
books come out of the shelf and open on a hidden treasure, the TV plays its own cartoons. Story mode
uses them to gate milestones. Versus modes can switch them on: **Interactive objects** in match setup.

Contract: `docs/STORY_CONTRACTS.md` section 1, implemented exactly by the `Interact` autoload.
Code: `src/interact/**` (autoload `interact.gd`, base `interactable.gd`, revealed items
`interact_item.gd`, sounds and particles `interact_fx.gd`, one script per object in `objects/`).

## Playing

| | Keyboard | Gamepad |
|---|---|---|
| **Interact** (open, pull, press, take...) | **E** | **X** on Xbox (West: Square on PlayStation, Y on Nintendo) |

- **Shared buttons.** E is also *possess* and West is also *reload*. While an object is targeted (prompt
  shown), the press goes to the object. Otherwise the button does what it always did, so versus play
  without objects feels exactly as before. F still possesses.
- **One button, one prompt.** While an object is targeted, the other hints never show its button: the
  possess hint shows F (keyboard) / Y (pad, which is not shared) instead of E; a hint whose only binding
  is taken hides (`Hud._free_code`). Rebind under Settings > Controls
  ("Use object (open, press...)"); it is listed in the controls help.
- **Targeting.** The object in front of the camera (first or third person) and within reach of your
  pawn, with nothing solid in between. Small parts beat the big object they sit on: an item in an open
  fridge, a button on the remote.
- **Prompt.** Right of the crosshair: the button glyph of your device and the phrase ("Open the fridge").
  A locked object shows the reason instead, in red ("It's stuck.", "Needs a heavy toy"). A
  hold-to-use object fills a bar under the prompt.
- **Highlight.** The targeted part glows softly (a pulsing additive overlay that reuses the effects
  shader: no new shader variant).
- **Toy scale.** The trooper is 1.8 tall; a fridge handle is 36 up. So a soldier grabs what he can
  reach: the bottom corner of the fridge door, the bottom of a book's spine. Higher things need a climb
  (the counter run for the tap, toaster and drawer) or a toy.
- **Who.** The trooper and every possessed toy can interact. Physical presses work too: jumping or
  landing on a remote button, or rolling a toy onto it.

## Objects so far (milestone A)

| Id | Verbs | State | Normal use | Funny use |
|---|---|---|---|---|
| `kitchen.fridge` | open, close | `{open}` | Hinged door swings 110 degrees with an overshoot; lit, cool interior; wire shelves (stand on them: tops 11.0 crisper cover, 21.4, 31.8), door bins with bottles (they ride the door), food; cold mist rolls out; seal pop, hum, bottle clinks. Container: the item sits at the front of the middle shelf. | Leave it open 20 s and the door alarm beeps at you (4 rounds). |
| `kitchen.tap` | toggle | `{on}` | The knobs turn, the water runs from the gooseneck with a splash, the basin fills (it is a proud steel basin, rim 1.6), foam when full; off: it drains with a gurgle. | The jet is strong at toy scale: stand under it and you are washed down and shoved out. |
| `kitchen.toaster` | push | `{down, pops}` | Lever down, the slots glow orange and tick; after 3.2 s the toast pops with a spring, a ding and a wisp of smoke. | Whatever stands on top is launched about 40 units straight up: steer onto the wall cabinets (story route) or open the parachute. |
| `kitchen.drawer_3` | open, close | `{open}` | The drawer left of the sink slides out on its runners: a cutlery tray, rubber bands, a battery, a candle. Container. Open, it is a step you can stand in. | Shut it with a toy inside and its spring flings the toy out (boing). |
| `living_room.tv` | toggle | `{on, channel 1..4, volume 0..3}` | Its own power button (bottom right of the frame, reachable from the TV stand). Original cartoons drawn with flat glowing shapes, 20 fps, only while on: 1 "Sunny Hills" (Bloop the blob hops over the hills), 2 "Deep Blue" (a fish, bubbles, seaweed), 3 "Star Hop" (a little rocket and a ringed planet), 4 "Night Lantern" (a lantern glowing under the moon: the story's broadcast channel). CRT line on power on/off, static between channels, "CH 2" on screen; each channel has its own jingle at the TV's volume; the room's TV light follows it. | Volume 3 BLARES: the picture throbs and the room shakes. |
| `living_room.remote` | press (relay) | `{button, presses}` | The remote as one object: every button press also reports `interacted("living_room.remote", "press", actor)`. Locking it locks every button. | |
| `living_room.remote_power`, `remote_ch_up`, `remote_ch_down`, `remote_vol` | press | `{presses}` | Big buttons on the remote (coffee table): power, channel up / down, volume (cycles 0..3). Aim and press, or jump on them. They drive `living_room.tv` through the registry, so they work even if the TV's room part is not built. | Jump on them, drive a toy over them. |
| `living_room.book_1` ... `book_19` | pull, open, close | `{pulled, open, lx, xf}` | The bottom shelf of the bookcase, left to right. Pull: the book slides out and topples onto the floor in front. Open: it is laid open on its spine, the covers fall out flat and the pages flip through, showing the hidden item. Container (`book_3` holds `photo` by default). | An empty book breathes out a cloud of old dust and a paper moth flutters out. |
| `<container>.item` | collect | `{collected, item}` | The item revealed in an open container (key, gear, button, battery, coin, letter / note / map, photo, walkie; any other id shows a gold star). It bobs; take it and it is gone. | |

States of the registry persist while an object's room is unloaded; the object reads them when it is
built. `lx` (where a pulled book landed) and `xf` (the open pose) are transforms packed as 12 floats.

## API (contract, plus a few extras)

Everything in `STORY_CONTRACTS.md` section 1 exists with the exact names and signatures:
signals `interacted`, `state_changed`, `item_revealed`; `get_state`, `set_state` (server), `set_locked`,
`set_contents`, `export_state` / `import_state`, `set_mode_enabled`, `find`; verbs `use open close pull push
toggle press pick_up drop insert read collect`.

Notes on behaviour:
- `set_state` merges a patch; objects animate from the change. The server can drive objects the player
  never touched (story: `Interact.set_state("living_room.tv", {"on": true, "channel": 4})`).
- `item_revealed(container, item)` fires each time a container opens with something inside (and when
  contents are set while it is open). Collecting empties the container and sets
  `<container>.item` to `{collected: true, item: <id>}` (and `interacted(<container>.item, "collect", actor)`).
- `export_state()` = `{v, states, locks, contents, requires}`; `import_state` pushes everything to the live
  objects and to clients.
- **Objects are built only when the mode is on at room build time**: the match config `"interactables": true`
  or `mode == "story"`, read by `Interact.begin_match` before the room is built (`Interact.build_objects()`).
  With objects off, rooms build their still props (the old one-piece fridge, still knobs, buttons...) and
  the object scripts, sounds and materials are never loaded. `set_mode_enabled(true)` later in the match
  only affects objects that were built.
- Mode: off by default in versus (`GameMode.interactables := false`; `config.interactables` or the match
  setup toggle turns it on). Match config `mode == "story"` turns it on at `Interact.begin_match`, and a
  story GameMode can set `interactables = true` before `super.setup()`.

Extras (not in the contract; safe to ignore):

| Member | Does |
|---|---|
| `set_requires(id, kinds)` / `requires_of(id)` | Override an object's toy requirement at runtime, e.g. `set_requires("living_room.remote_power", ["teddy"])`. The prompt then says "Needs a heavy toy". |
| `get_contents(id)`, `is_locked(id)`, `lock_reason(id)`, `is_mode_enabled()`, `live_ids()` | Read helpers. |
| `auto_close` | Versus only (true unless mode "story"): opened doors and drawers shut themselves after 12 s, so bots never stay blocked. |
| `server_try(actor, id, verb, physical)` | What a validated request runs (physical triggers skip the range check). |

**Room ids.** An object's id is `<room_id>.<local_id>`. The room id comes from the nearest ancestor node
with meta `room_id` (the house lane's connected apartment sets it on each room root), else from the map's
`room.theme`. So ids are the same in the single-room maps and in the apartment.

## Online

Server-authoritative. A client's press sends `Interact._rpc_request(id, verb)`; the server re-checks the
mode, range (reach + 2.5), lock, requirement and that the verb is still valid (no double toggles from a
stale client), applies it and sends the object's registry entry to every client (reliable RPC). Each
peer animates and plays the sounds from the state change itself (no effect traffic). A client that joins
late gets the whole registry (`Interact.send_full_to`, hooked in `Net._rpc_client_ready`). Physics props
that are objects (books, the toaster, the remote) still move by the usual prop replication; a book's
landing and open poses travel in its state too.

Test: `powershell -File tools/nettest_interact.ps1` (port 24708): a host window and a client window in the
kitchen; the client opens the fridge (validated on the server), the host turns on the tap, both check and
screenshot what they see (`shots/ixhost`, `shots/ixclient`); a far-away toaster request is refused.

## Bots

Bots ignore objects. Nav meshes are baked with doors and drawers closed (door colliders are on the
world layer in their closed pose). In versus with objects on, an opened fridge door or drawer closes
itself after 12 s (`Interact.auto_close`). The bots test with every door and drawer forced open for the
whole match: `shot.ps1 -Scenario bots -Extra "--map=kitchen,--mode=ctf,--interactables=1,--ix_open=1"`.

## Performance (Switch 1)

- Idle objects cost nothing: no `_process`; tweens run only while a part moves; the TV animates on a
  20 Hz timer only while it is on; the tap's wash check runs on a server timer only while it runs.
- The closed fridge draws no interior (liner, shelves and food are hidden, the light is off); open, its
  interior is a handful of merged draws and one shadowless omni light.
- No new shader variant: parts use `Mats.toy` / library surfaces, the TV picture uses `Mats.emissive`
  colours (one unshaded variant that already existed), the highlight uses `Mats.fx` additive.
- Moving parts are merged per material (`Interactable.merge_part`) and kept out of the room's static
  batching (`no_merge`); a sleeping book is detached from its batch chunk only when it is highlighted.
- Particles (mist, splash, dust) reuse the shared soft billboard and the cached process materials; Low
  halves their counts.

## Sounds

All synthesized for this project by `tools/sfx/make_interact_sfx.py` (numpy, no samples): fridge open /
close / alarm / hum, tap run / squeak, drain gurgle, toaster lever / tick / pop / launch, drawer open /
close / boing, TV on / off / static, four channel jingles (`tv_ch1..4`, seamless loops), remote click,
book slide / thud / open / close, page flip, item collect. Regenerate with
`python tools/sfx/make_interact_sfx.py [names]`.

## Adding an object

1. Write `src/interact/objects/<thing>.gd`: `class_name XInteract extends Interactable`, a static
   `build(body, ...)` that sets `local_id`, `label`, `phrases`, `reach`, `focus`, `target_radius`
   (and `container` / `item_anchor`, `requires`, `hold_time`), adds itself to the prop body and builds its
   moving parts (merge them with `Interactable.merge_part`, fill `highlight_meshes`, add colliders with
   `moving_body`).
2. Override `default_state()`, `primary_verb()` (and `verbs_now()` if several verbs are valid at once),
   `perform(verb, actor)` (server: only `Interact.set_state`, physics, server timers) and
   `apply_state(s, old, instant)` (every peer: tweens, sounds via `InteractFx`, particles).
   `instant` = just built / loaded: snap, no sound.
3. Call `build` from the prop's builder in `src/map/rooms/<room>.gd`.
4. Add the phrases to `tools/i18n/fr_interact.py`, then `python tools/i18n/make_csv.py`.
5. Add its id to the table above, a section to `sc_interact`, and check `budget`, `navcheck` and `bots`.

## Tests

| Command | What |
|---|---|
| `shot.ps1 -Scenario interact [-Extra "--only=fridge+tap+toaster+drawer+tv+book"]` | Every object through the real request path: targeting from toy level, prompt + highlight shots, open / use / funny use, item reveal and collect, lock reasons, physical remote presses, export / import round trip. Prints PASS / FAIL lines, exit code 3 on a FAIL. |
| `tools/nettest_interact.ps1` | Online host + client (above). |
| `shot.ps1 -Scenario bots -Extra "--map=<room>,--mode=ctf,--interactables=1,--ix_open=1"` | Bots with every door and drawer open. |

## Measured (milestone A, 1280x720, RTX 3060, machine shared with other test games)

| Check | Result |
|---|---|
| `interact` | 38/38 PASS (High); `-Low` fridge + TV: 17/17 PASS |
| `nettest_interact.ps1` | host + client PASS (client's fridge request validated and replicated in 0.1 s; host's tap seen by the client; far request refused) |
| `nettest.ps1 -Port 24708` | joined, moved 9.6 units, bots playing |
| `navcheck` | bedroom 300/300, kitchen 264/264, living room 416/416; bathroom 120/140 is the same on base 72a222a (toys in the tub, not this lane) |
| `bots --mode=ctf` x 4 rooms, objects off and on (`--interactables=1,--ix_open=1`) | 8/8 exit 0, no script errors |
| `budget` High (bedroom) | PASS: ws 1384 / mem 182.5 / vid 759 MB, draws 1743, shaders 16 |
| `budget -Low` (bedroom) | PASS: ws 957 / mem 168.1 (limit 170) / vid 232 MB, draws 566 |
| `budget` High, living room, objects on and running | PASS: ws 1447 / mem 188 / vid 786 MB, draws 1570, shaders 17 |
| `budget -Low`, living room, objects on and running | PASS: ws 952 / mem 169.7 (limit 170) / vid 244 MB, draws 432 |

**Milestone A.1 (static memory fix).** The +7.5 MB came from the object scripts compiling at boot: the room
builders (`kitchen.gd`, `living_room.gd`, compiled at boot through the Dev/Match graph) named their classes
(`FridgeInteract.build`), and the `interact` scenarios in `scenarios.gd` typed variables with them. Now the
builders `load()` them on first use and only when `Interact.build_objects()`; `interact.gd` and the
scenarios use no object class types; `begin_match` with objects off drops cached object sounds and the
highlight material. Measured (headless boot probe, then `budget -Low`, bedroom, objects off):

| | base 72a222a | 62293ca (A) | A.1 |
|---|---|---|---|
| static at boot | 67.3 MB | 74.8 MB | 69.0 MB |
| bedroom match (headless, +120 frames) | 179.5 MB | 187.2 MB | 181.3 MB |
| `budget -Low` mem (limit 170) | 160.4 | 168.1 (lead's run: 170.6 FAIL) | **162.4 PASS** |
| `budget` High mem (limit 195) | | 182.5 | 178.6 PASS |

Old note (A): static memory +7.5 MB against base 72a222a, measured at boot before any match (headless probe: 67.3 ->
74.8 MB) and unchanged through a match; it is the new GDScript code (the debug binary keeps compiled
scripts with debug info), not assets: closed fridges, an off TV and unopened books build nothing extra.
`budget -Low` still passes, but with 0.3-2 MB of headroom: milestone B will need the Low static limit
raised a little, or leaner object scripts.
