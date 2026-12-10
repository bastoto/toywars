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
| `kitchen.drawer_2`, `kitchen.drawer_3` | open, close | `{open}` | The two drawers left of the sink slides out on its runners: a cutlery tray, rubber bands, a battery, a candle. Container. Open, it is a step you can stand in. | Shut it with a toy inside and its spring flings the toy out (boing). |
| `living_room.tv` | toggle | `{on, channel 1..4, volume 0..3}` | Its own power button (bottom right of the frame, reachable from the TV stand). Original cartoons drawn with flat glowing shapes, 20 fps, only while on: 1 "Sunny Hills" (Bloop the blob hops over the hills), 2 "Deep Blue" (a fish, bubbles, seaweed), 3 "Star Hop" (a little rocket and a ringed planet), 4 "Night Lantern" (a lantern glowing under the moon: the story's broadcast channel). CRT line on power on/off, static between channels, "CH 2" on screen; each channel has its own jingle at the TV's volume; the room's TV light follows it. | Volume 3 BLARES: the picture throbs and the room shakes. |
| `living_room.remote` | press (relay) | `{button, presses}` | The remote as one object: every button press also reports `interacted("living_room.remote", "press", actor)`. Locking it locks every button. | |
| `living_room.remote_power`, `remote_ch_up`, `remote_ch_down`, `remote_vol` | press | `{presses}` | Big buttons on the remote (coffee table): power, channel up / down, volume (cycles 0..3). Aim and press, or jump on them. They drive `living_room.tv` through the registry, so they work even if the TV's room part is not built. | Jump on them, drive a toy over them. |
| `living_room.book_1` ... `book_19` | pull, open, close | `{pulled, open, lx, xf}` | The bottom shelf of the bookcase, left to right. Pull: the book slides out and topples onto the floor in front. Open: it is laid open on its spine, the covers fall out flat and the pages flip through, showing the hidden item. Container (`book_3` holds `photo` by default). | An empty book breathes out a cloud of old dust and a paper moth flutters out. |
| `<container>.item` | collect | `{collected, item}` | The item revealed in an open container (key, gear, button, battery, coin, letter / note / map, photo, walkie; any other id shows a gold star). It bobs; take it and it is gone. | |

## Objects added in milestone B

Every row is built only when the match has objects on (`Interact.build_objects()`); otherwise the room keeps
its still props (the washing machine is not there at all, so the versus bathroom keeps its spawns and nav).

| Id | Verbs | State | Normal use | Funny use |
|---|---|---|---|---|
| `bedroom.book_<n>` (63 on High: every bookshelf book; Low: the two lower shelves) | pull, open, close | as `living_room.book_*` | Pull, topple out, open on the hidden item. | Empty books puff dust and a moth. |
| `bedroom.toy_chest` | open, close | `{open}` | A hollow chest full of toys; the heavy lid lifts on its back hinges. Container. Requires `teddy`, `tank`, `robot` or `dino` ("Needs a heavy toy"). | A soldier can't budge it; a teddy can. |
| `bedroom.drawer_1`, `drawer_2` | open, close | `{open}` | The desk drawers (pencils and a notepad in the top one). Containers. | Shut one on a toy: it gets flung out. |
| `bedroom.walkie_talkie` | pick_up | `{taken, item}` | The yellow walkie-talkie by the pencil cup; take it. | |
| `bedroom.desk_lamp` | toggle | `{on}` | Its spot, spill light and bulb switch from the button on its base. | |
| `<room>.light_switch` (bedroom, kitchen, bathroom, living room) | toggle | `{on}` | A wall switch with a long pull cord a soldier can reach. It switches the mood's ceiling lamps, or by day adds a ceiling light of its own. | |
| `bedroom.night_light` | use | `{presses}` | The moon night-light by the bed (the story's "empty socket" beat). | |
| `bedroom.clock` | use | `{presses}` | A twin-bell wind-up alarm clock on the floor: wind it. | Once wound it ticks and hops about. |
| `kitchen.freezer` | open, close | `{open}` | The freezer door swings open on a frosty compartment (ice tray, ice-cream tub). Container. It starts 44 up: you pull it by its top edge from the fridge top. | |
| `kitchen.microwave` + `kitchen.microwave_dial` | open, close / use | `{open, running}` | Door with a window, a turntable, a light. The dial starts a 6 s run (door shut): it hums, the plate turns, the light is on, then it dings with `running: false` (the story reads `state_changed`). Opening the door stops it. Container (on the plate). | |
| `kitchen.oven` + `kitchen.oven_light` | open, close / toggle | `{open, light}` | The door drops open on its bottom hinge; the orange knob lights the inside and throws a warm light into the room (`light` is written on `kitchen.oven`). Container. | |
| `kitchen.kettle` | toggle | `{on}` | Boils with steam puffing from the spout and clicks itself off after 9 s. | |
| `kitchen.radio`, `living_room.radio` | toggle | `{on}` | A retro radio: tuning sweep, then a station (the room's calm track) plays from its little speaker. | |
| `kitchen.cupboard_<n>` | open, close | `{open}` | Every counter cupboard under a drawer opens on the side away from its handle. Containers. | |
| `bathroom.tap_bath` | toggle | `{on, water: 0..1}` | Water gushes from the spout and the level rises (the floor you wade on rises with it, the foam floats on top); full in 20 s. The level stays. | Wade in while it fills. |
| `bathroom.plug` | pull | `{pulled}` | The plug chain over the rim: out, the bath drains with a gurgle (`water` falls to 0); pull again to put it back. | |
| `bathroom.toilet` | press | `{presses}` | The flush lever on the tank: a real flush, a splash in the bowl. | Whoever stands on the lid gets bounced. |
| `bathroom.washing_machine` + `_dial` | open, close / use | `{open, running}` | Porthole door, a drum you can climb into, an 8 s cycle (the drum spins, it rumbles, it drains at the end). Container. | |
| `bathroom.tap_sink` | toggle | `{on}` | The vanity tap (as the kitchen tap). | The jet. |
| `bathroom.mirror_cabinet` | open, close | `{open}` | The mirror is now the door of a shallow cabinet with bottles on shelves. Container. | |
| `living_room.piano_key_1` ... `piano_key_8` | press | `{presses}` | Big keys C4..C5 on the key ledge (real upright piano note); stepping on them plays them; each press is also reported as `interacted("living_room.piano", "press")`. | Run along the keys. |
| `living_room.piano_bench` | open, close | `{open}` | The seat lifts onto a storage box. Container (the letter). | |
| `living_room.lamp` | toggle | `{on}` | The floor lamp's foot switch: bulb and lamp light. | |
| `living_room.fireplace` | toggle | `{on}` | Embers, flames and the firelight go out / come back. | |
| `living_room.clock` | use | `{presses}` | Wind the mantel clock. | |
| `living_room.sofa_cushion_1` | pull, push | `{open}` | Lift the left seat cushion; something may be hiding under it (container). | |
| `living_room.book_<n>` (all shelves on High) | pull, open, close | | Every bookcase book now comes out. | |

Item models: `button_eye`, `seven_key` / `winding_key` (a brass wind-up key), `gear:*`, `soldier:*` (a little green
army man), `sticker:*` (a pink star), `pearl`, `cocktail_lance`, `brick_remote`, plus key, battery, coin, letter, note,
map, photo, walkie; any other id shows a gold star.

Generic building blocks (`src/interact/objects/`): `hinge.gd` (doors, lids, cushions; custom verbs), `toggle.gd`
(lamps, switches, radios, kettle, fire; room lights, practical lights, loop sounds, steam, auto-off, a radio
station), `press.gd` (keys, flush, clocks; physical presses, relays), `pickup.gd`, `appliances.gd` (microwave,
washing machine, radios), `bath.gd`, plus the milestone A objects. None has a `class_name` that boot-time code
names: they load on first use.

States of the registry persist while an object's room is unloaded; the object reads them when it is
built. `lx` (where a pulled book landed) and `xf` (the open pose) are transforms packed as 12 floats.

## Objects added in milestone C

| Id | Verbs | State | Normal use | Funny use |
|---|---|---|---|---|
| `<room>.curtains` (every single room with a window) | pull | `{open}` (default true) | A pull cord with a wooden acorn beside the window draws both curtains across the glass, or back. | Shut, the sunlight is cut (see Darkness). |
| `bathroom.toilet_lid` | open, close | `{open}` | The lid lifts on its back hinge and leans on the tank. | Flushing with the lid up splashes twice as much. |
| `bathroom.toilet_roll` | pull | `{presses}` | The roll spins and a strip of paper unrolls to the floor, tears and is tidied away. | A white flag (side quest). |

The curtains are built by one hook line in `MapBuilder._room` (the house lane's shell): when objects are on,
the shell's two cloths and tie-backs are handed to `curtains.gd`. The piano bench now lifts only at its -X end,
so the songbook ramp lies on the fixed part of the seat. The fireplace plays real `fire_ignite` / `fire_out`
recordings. With objects on, the bathroom washing machine moves the spawn points it would cover
(`Interact.clear_spawns(info)`, one hook line in `Match._ready`).

**Darkness** (`room_light.gd`, every peer, from the replicated states): curtains shut hide the sun, window fill,
sun bounce, shafts, dust motes and the interior reflection probe. If the light switch is off too, the room goes
dark: ambient, SDFGI and SSIL drop, exposure dips, and a dim cool fill (`IxDarkFill`) keeps silhouettes
readable (mean screen brightness about 25 instead of 100-150). Shut with the switch on, the ceiling lamp lights
the room. Environment changes apply only on single-room maps (in the house every room shares one).

## Versus fun (objects on, opt-in)

All server-authoritative; the effects reach clients through the replicated states (or a replicated sound).
Bots ignore objects (they still walk the baked nav mesh; doors and drawers close themselves).

| Object | What it does in versus |
|---|---|
| Toaster | A launch pad: stand on top, push the lever, and the pop flings you along your aim (26 u/s horizontal, 46 up). |
| Light switch + curtains | Shut the curtains and switch the light off: the room goes dark for an ambush. |
| TV | At full volume it drowns every footstep within 55 units of it (`Interact.masks_step`, a hook line in `Sfx.play_at`, step category). |
| Taps (`kitchen.tap`, `bathroom.tap_sink`) | Left running for 7 s, the basin overflows: a puddle spreads on the floor in front (`{puddle}` on the tap). Whoever runs into it skids on along their run with a squelch. It dries 25 s after the tap is shut. |
| Kettle, microwave | Timed distractions: the kettle whistles when it clicks off (9 s), the microwave dings at the end of its run, loud across the room, with an expanding ring at the source. |

## Side quests (story, `assets/story/side/ix_*.json`)

Object-centric side quests in the story lane's per-file format (STORY.md 14). French beside every string.

| Id | Chapter, room | Objects | Character moment | Reward |
|---|---|---|---|---|
| `ix_bedtime` | 1, bedroom (after `c1_camp`) | curtains, desk lamp, light switch | Bramble, on the walkie, walks Pip through Noa's bedtime; the moon socket is empty, so she counts to a hundred now. | `sticker:k_ix_bedtime` |
| `ix_cold_storage` | 2, kitchen (after `c2_seven`) | freezer (holds the sticker) | Seven's tally marks in the frost, the 412 peas, Gobble's apology. | `sticker:k_ix_freezer` (in the freezer) |
| `ix_breakfast` | 3, kitchen | kettle then toaster (sequence), microwave run, the ding | Seven knows Sam's routine to the second; the kitchen waking up kept him counting. | `gear:g_ix_breakfast` |
| `ix_whirlpool` | 3, bathroom (after `c3_tide`) | toilet lid, flush, toilet roll | Corkbeard's "Great Whirlpool": he admits he invented the legend when he lost his hat. | `gear:g_ix_whirlpool` |

Milestone D adds ten more (chapters 4-7):

| Id | Chapter, room | Objects | Character moment | Reward |
|---|---|---|---|---|
| `ix_channel_surf` | 4, living room (after `c4_brick`) | TV on, channel 3 | Brick's "documentary" is a cartoon; he was the Saturday pillow between Noa and Théo. | `gear:g_ix_channel` |
| `ix_baby_box` | 4, living room (after `c4_skylark`) | ride Bramble, lift the toy-box lid | Bramble was lent to baby Théo and taken back the same night: "he can borrow you, but you're mine". | `sticker:k_ix_theo` (in the box) |
| `ix_tooth_post` | 5, bathroom | mirror cabinet | Noa's note to the tooth mouse ("come before it gets dark"); Hush has been guarding it. | `sticker:k_ix_tooth` |
| `ix_low_tide` | 5, bathroom | bath tap off, plug, the water drains, the plughole | Corkbeard's hat, lost to "a sea monster"; Bramble: tell him you fought it. Sets flag `ix_corkbeard_hat`. | `gear:g_ix_tide` |
| `ix_shadow_lesson` | 5, bathroom | curtains shut, ride Hush, the dark corner | Hush was beside Pip all along: the dark is the room with its eyes shut (Lumen's fear, answered). | `gear:g_ix_shadow` |
| `ix_knights_ball` | 6, living room | radio on, curtains shut, lamp off, the coffee table | Wobblesworth dances once before the battle; knighted with a wooden spoon. | `sticker:k_ix_ball` |
| `ix_clock_chime` | 6, living room | wind the mantel clock, piano keys 1-3-5-8 | Grandpa Jules' four-note chime; Noa sang it badly on purpose. | `gear:g_ix_chime` |
| `ix_wash_day` | 6, bathroom | washing machine: open, close, run, final spin | The cape on "cottons, forty degrees"; Sam sings the spin cycle on Sundays. | `sticker:k_ix_wash` |
| `ix_my_moon` | 7, bedroom | wind the alarm clock, Noa's lower drawer | Noa's crayon drawing "MY MOON": the lantern is put away, not forgotten. | `sticker:k_ix_moon` (in the drawer) |
| `ix_night_kitchen` | 7, kitchen | kitchen light, kettle on, the whistle | A vigil by the kettle; everyone is scared, which means they understood the plan. | `gear:g_ix_vigil` |

Every chapter now has at least two optional things to find (story and interact quests together). No quest
uses an object that has a chapter `on_interact` reaction in the same chapter, and none overwrites a
container the main story or the collectibles fill (`ix_tooth_post` gives its sticker directly instead of
filling the mirror cabinet, which holds Corkbeard's pearl in chapter 3).

Contract request: the reward ids need entries in `assets/story/collectibles.json` (`"reward": true`):
`sticker:k_ix_bedtime`, `sticker:k_ix_freezer`, `gear:g_ix_breakfast`, `gear:g_ix_whirlpool`, `gear:g_ix_channel`,
`sticker:k_ix_theo`, `sticker:k_ix_tooth`, `gear:g_ix_tide`, `gear:g_ix_shadow`, `sticker:k_ix_ball`,
`gear:g_ix_chime`, `sticker:k_ix_wash`, `sticker:k_ix_moon`, `gear:g_ix_vigil`.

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

Real CC0 recordings from Freesound (41 sources, licences re-checked with `--verify`), cut, looped and
loudness-matched with the weapons pipeline by `tools/sfx/build_household.py` (sources merged into
`tools/sfx/sources.json`, section `household`; credits in `docs/CREDITS.md`): fridge seal / close / hum /
alarm, microwave hum / beep / ding / door, toaster lever / tick / pop / launch, running tap, bath, drain,
drawer slides and cutlery, kettle click / boil, radio tuning, oven door, remote clicks, CRT on / off,
static, book slide / thump / open / close, page flips, toy-chest lid, curtain, switch clicks, clock winding,
eight piano notes (one real upright key, tape-shifted), toilet flush / lid, plug, washing-machine spin, and a
toon door-stopper twang for the drawer and toaster gags. One-shots sit at about -20 LUFS (a notch under the
guns), loops at -26. The TV channel jingles (`tv_ch1..4`, softer since B) and the item chime stay original
synthesized music: `python tools/sfx/make_interact_sfx.py`. Nothing loads at boot: sounds load when an
object first plays them, and `begin_match` with objects off drops them again.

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
| `shot.ps1 -Scenario interactb [-Low] [-Extra "--rooms=bedroom+kitchen"]` | Every room's objects through `server_try`, with close shots framed from the prop's front (occlusion-aware). |
| `shot.ps1 -Scenario ixversus` | Versus fun: toaster launch along the aim, tap overflow puddle and skid, kettle whistle, TV footstep mask. |
| `shot.ps1 -Scenario ixdark [-Extra "--map=kitchen"]` | Darkness: shots with curtains open, shut, shut with the light on. |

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

## Measured (milestone B)

Worst case = every door, drawer and lid open and every switch, tap, kettle, radio, TV on for the whole run
(`--interactables=1,--ix_open=1`).

| `budget` run | mem (static) | ws | vid | draws | nodes | result |
|---|---|---|---|---|---|---|
| `-Low`, bedroom, objects off | 164.3 / 170 | 912 | 235 | 691 | 2980 | PASS |
| `-Low`, kitchen, objects on, worst case | 163.2 / 170 | 893 | 238 | 754 / 800 | 2418 | PASS |
| `-Low`, living room, objects on, worst case | 164.9 / 170 | 896 | 246 | 608 | 2724 | PASS |
| `-Low`, bedroom, objects on, worst case | 165.5 / 170 | 907 | 235 | 694 | 3069 / 3200 | PASS |
| `-Low`, bathroom, objects on, worst case | 157.1 / 170 | 927 | 221 | 455 | 1707 | PASS |
| High, bedroom, objects off | 179.8 / 195 | 1424 | 759 | 1915 | 3092 | PASS |
| High, living room, objects on, worst case | 190.4 / 195 | 1424 | 791 | 1575 | 3214 | PASS |
| High, kitchen, objects on, worst case | 185.8 / 195 | 1406 | 751 | 1650 | 2599 | PASS |

Two memory fixes found on the way: `Interactable` and `InteractItem` named each other (a class cycle), which made
Godot keep about 5 MB of parse data as soon as any object loaded; the item is now loaded by path. And a radio
used to load a whole music track (about 2 MB); it now plays the soundtrack bed that is already streaming.
(The High rows and the bathroom row were measured before the cycle fix: upper bounds.)

## Measured (milestone C)

| Check | Result |
|---|---|
| `interact` | 38 / 38 PASS |
| `interactb` High / `-Low` | 54 / 54, 53 / 53 PASS (Low has no upper-shelf book) |
| `ixversus` | 9 / 9 PASS (toaster dx 8.7 along the aim, puddle skid 22 u/s, kettle whistle, TV mask near / not far) |
| `ixdark` (mean screen brightness) | bedroom 147 -> 25 dark -> 46 lamp; kitchen 99 -> 25 -> 35 |
| `nettest_interact.ps1` | 11 / 11 PASS (client: fridge request, tap, overflow puddle in 3.8 s, host's curtains cut its sun) |
| `nettest.ps1 -Port 24708` | joined in 0.8 s, moved 9.6 units, bots playing |
| `bots --mode=ctf,--interactables=1,--ix_open=1` x 4 rooms | 4 / 4 exit 0, no script errors |
| story lane's `story_side` solver (throwaway merge of the story branch, deleted after) | ix_bedtime, ix_breakfast, ix_cold_storage, ix_whirlpool: DONE |

| `budget` run | mem (static) | ws | vid | draws | nodes | result |
|---|---|---|---|---|---|---|
| `-Low`, bedroom, objects off | 163.7 / 170 | 957 | 237 | 658 | 2941 | PASS |
| `-Low`, bedroom, objects on, worst case | 164.3 / 170 | 952 | 233 | 719 | 3062 / 3200 | PASS |
| `-Low`, kitchen, objects on, worst case | 163.1 / 170 | 938 | 238 | 750 / 800 | 2428 | PASS |
| `-Low`, living room, objects off | 163.6 / 170 | | | | 2630 | PASS |
| `-Low`, living room, objects on, worst case (two runs) | 167.8, 165.4 / 170 | 945 | 247 | 705 | 2837 | PASS |
| `-Low`, bathroom, objects on, worst case | 153.1 / 170 | 869 | 224 | 478 | 1699 | PASS |
| High, bedroom, objects off | 181.9 / 195 | 1379 | 750 | 2128 | 3281 | PASS |
| High, living room, objects on, worst case | 181.4 / 195 | 1407 | 777 | 1197 | 3049 | PASS |

## Measured (milestone D)

Low static memory, living room with objects on. The `budget` peak moves about +-1.5 MB from run to run
(bots, which toy kinds get possessed, particles), so the objects' own cost is measured with a fresh-process
probe without bots: `shot.ps1 -Scenario ixmem1 -Low -Extra "--on=1"` (and `--on=0`).

| Probe (`ixmem1`, Low, living room) | before D | after D |
|---|---|---|
| objects off | 151.6 | 151.6 |
| objects on, built | 154.22 | 153.94 |
| objects on, everything open | 154.82 | 154.43 |

| `budget -Low`, living room, objects on, everything open | runs |
|---|---|
| before D | 166.0, 164.3, 165.6 (off: 163.2, 162.8) |
| after the splits (radio, switch, chest, lazy room_light, small bevels) | 164.8, 165.2, 165.0 (off: 161.6, 160.6) |
| after the TV merge | 167.6, 165.6, 164.7 (off: 161.8, 162.0) |

What went: `radio.gd` out of `appliances.gd`, `light_switch.gd` and `toy_chest.gd` out of `bedroom.gd`,
`room_light.gd` only after a room's curtains are shut, one- or two-step bevels on small parts
(`InteractFx.box`), the TV's channel-change static built on first use and its channel art merged
(one mesh per colour, moving groups apart). Biggest remaining costs when everything is open: the TV
picture (+0.45 to 0.8 MB when switched on) and the object scripts (about 1.2 MB compiled in the living room).

| Check (after D) | Result |
|---|---|
| `story_side` (story lane's solver, all side quests), before and after merging main 8f6d72b | 27 / 27 DONE |
| `interact` / `interactb -Low` / `ixversus` | 38 / 38, 53 / 53, 9 / 9 |
| `nettest_interact.ps1` | 11 / 11 |
| bots CTF x 4 rooms, objects on and open | 4 / 4 exit 0, no script errors |
| `budget -Low` bedroom / kitchen / bathroom, objects on, open | 162.3 / 162.7 / 151.8 PASS |
| `budget` High, living room, objects on, open | 183.0 / 195 PASS |


## Toy challenges (milestone E, `assets/story/side/ix_ch_*.json`)

Replayable courses (16) in the story's side-quest format, generated by `tools/story/make_challenges.py` (edit
there, then run it). Each opens in a chapter whose cast has its toy in that room (or next door), starts with a line from that toy's
character, and carries `"challenge": true` and `"medals": {gold, silver, bronze, unit}` for the story lane's
medal support (contract request). Until that lands, finishing a course counts as done.

Checkpoints the house has no marker for are listed per room in `src/interact/courses.gd` (room-local)
and added to the apartment's room markers as `<room>.ixc_<course>_<n>` by `Interact._course_markers`
(called from the existing `Interact.clear_spawns` hook after the map is built).

Medal thresholds come from the course length and the toy's top speed (racer 30, plane 34, walkers about
9-12 units/s): gold = length / speed x 1.3 plus a few seconds for jumps, landings and flaps, silver = gold x 1.35,
bronze = gold x 1.9. The race clock (miss it and the course restarts) is bronze x 1.3. These are estimates
from geometry; they want a pass with a real pad once medals show in the journal.

| Id | Title | Chapter, room | Toy | Objective | Gold / silver / bronze |
|---|---|---|---|---|---|
| `ix_ch_bath_catwalk` | Coco's Catwalk | 3, bathroom (after `c3_tide`) | doll | race | 39 / 53 / 75 s |
| `ix_ch_bath_regatta` | The Bathtub Regatta | 3, bathroom (after `c3_tide`) | pirate | race | 26 / 36 / 50 s |
| `ix_ch_bath_shadow` | Lights Out Run | 5, bathroom (after `c5_night`) | ninja | race | 26 / 36 / 50 s |
| `ix_ch_bath_smash` | Gobble's Tidy-Up | 3, bathroom (after `c3_tide`) | dino | race | 23 / 32 / 44 s |
| `ix_ch_bed_bounce` | Bramble's Bounce | 1, bedroom (after `c1_eye`) | teddy | race | 33 / 45 / 63 s |
| `ix_ch_bed_climb` | Summit Clash | 2, bedroom (after `c2_hall`) | monkey | race | 31 / 42 / 59 s |
| `ix_ch_bed_tunnel` | Under-Bed Express | 1, bedroom (after `c1_camp`) | racer | race | 17 / 23 / 33 s |
| `ix_ch_flap_relay` | Cat Flap Relay | 4, kitchen (after `c4_tv`) | on foot | race | 64 / 87 / 122 s |
| `ix_ch_hall_climb` | The Cabinet Ascent | 7, hallway (after `c7_key`) | monkey | race | 25 / 34 / 48 s |
| `ix_ch_hall_joust` | The Hallway Joust | 7, hallway | knight | race | 47 / 64 / 90 s |
| `ix_ch_hall_rings` | Night Flight | 7, hallway | plane | race | 15 / 21 / 29 s |
| `ix_ch_kit_counter` | Counter Run | 2, kitchen (after `c2_hall`) | racer | race | 19 / 26 / 37 s |
| `ix_ch_kit_launch` | Toast Trajectory | 2, kitchen (after `c2_seven`) | robot | race | 14 / 19 / 27 s |
| `ix_ch_liv_lowpass` | Low Pass | 4, living_room (after `c4_skylark`) | plane | race | 30 / 41 / 57 s |
| `ix_ch_liv_scale` | Scale Hop | 4, living_room (after `c4_summit`) | monkey | sequence | 10 / 15 / 25 s |
| `ix_ch_liv_targets` | Target Practice | 6, living_room | tank | defeat x3 | 25 / 34 / 50 s |

Course start screenshots: `shot.ps1 -Scenario ixcourses` (every course drawn as hoops in the apartment;
`-Extra "--only=kit"` for some).

## Measured (milestone E)

| Check | Result |
|---|---|
| `ixchk` (each challenge loads, starts, possesses its toy, sets up its course; headless) | 16 / 16 |
| `ixcourses` (course start shots, looked at) | 16 shots, `shots/ixcourses/` |
| `interact` / `interactb -Low` / `ixversus` | 38 / 38, 53 / 53, 9 / 9; 0 SCRIPT ERROR lines |
| `budget -Low`, living room, `--seed=1234`, `-Engine "--fixed-fps 60"` | objects on and open 166.0, off 162.1 (limit 170) |

No course adds props (the hoops are the story's), so no other budget runs were needed.

## Chapters 6 and 7 (interact lane since milestone F)

Built by `tools/story/build_ch67.py` (it rewrites `assets/story/chapters/ch6.json`, `ch7.json` and adds lines to
`assets/story/dialogue/ch6.json`, `ch7.json`; the story lane's existing lines are kept word for word). Cast ids
kept for the story lane's side quests: ch.6 `wobble`, `brick`, `bramble` (plus `skylark`, `gobble` in person),
ch.7 `skylark`, `wobble`, `bramble`. Enemy kinds reuse the cast's kinds (memory).

### Chapter 6, "The Party Plan" (pacing 2 -> 3 -> 5 -> 2)

| Beat | What the player does (real objects) | Character moment | Minutes (first play) |
|---|---|---|---|
| Arrival (2) | read the room | Bramble on the misspelled banner | 2 |
| Let the sun in | pull the living-room curtain cord (curtains shut by Dad for the banner) | Bramble: Lumen's light is cold, the sun is warm | 2 |
| Wake the knight | goto the toy chest, ride Wobblesworth | his wobble "gives him character" | 3 |
| Shield drill (3) | calm a Dimmed plane on the bookcase with the guard up | "courage is mostly walking" | 3 |
| Rally | Brick, Skylark and Gobble in person | Brick's "front line" | 3 |
| The chime call | play Grandpa's chime (keys 1-3-5-8) on the piano | Coco and Seven answer it; Bramble: "you did that, not the chime" | 3 |
| Warm the room (puzzle) | light the fire, switch the lamp on with its foot switch, pull a book down for Gobble's wall | Bramble: warmest since Grandpa's last Christmas; Gobble behind the wall | 5 |
| Take position | goto the cake table, TV to full volume with the remote | Lumen thanks Pip for "bringing them all"; Pip: to each other | 3 |
| Siege I (5) | survive 40 s at the cake table: teddies, knights, a plane | Coco's lawyer | 4 |
| Lights out | under attack: relight the fire, reopen the curtains | Wobblesworth's made-up saying | 3 |
| Siege II: the big dino | boss fight, a tank joins at 60 %, the glow warms at 25 % | Gobble: the toy-shop dino Noa wanted, "she got me instead" | 5 |
| Mop-up + the plan | calm the last ones; the plan to climb tonight | Pip will use what's left of his spark | 3 |
| Evening (rest, 2) | sit by the fire | the party told after the fact: candles, one crumb, "good party, Private" | 3 |

About **42 min** on a first play with the deaths and retries a siege brings (the design's 2 h counts side
content too: `s_party_rounds`, `ix_knights_ball`, `ix_clock_chime`, `ix_wash_day`, `ix_ch_liv_targets`).

### Chapter 7, "The Winding Key" (pacing 4 -> 5 -> 5 -> 1)

| Beat | What the player does | Character moment | Minutes |
|---|---|---|---|
| Night arrival (4) | the party's leftovers | Noa asleep counting projector stars | 2 |
| The dark hall | switch the hall light off (house's `hallway.light_switch`), sets `lights_off` | Bramble quotes Hush's lesson | 1 |
| Stealth crossing | to the shoe rack past a Dimmed teddy and knight | | 4 |
| The climb on foot | shoe rack, then the radiator | | 3 |
| The flight | ride Skylark up the draught through Clash's hoops | Skylark "knows how to fly" this time | 4 |
| Face Lumen (5) | jump onto the cabinet top | "it's written on you" | 2 |
| Phase 1: cold beams | Skylark flies Wobblesworth up; hold the cabinet top with the shield against cold-beam planes | "POLISHED tin, madam" | 4 |
| Phase 2: the line | on foot, hold on while the friends hold the cabinet below | Bramble takes command | 3 |
| Phase 3: the shadow | calm Lumen's Shadow (boss, adds at 50 %) | | 4 |
| The choice | Lumen offers Pip his spark back | "brave isn't something I keep, it's for using"; Bramble lets him go | 2 |
| The winding key | hold to wind while two Dimmed teddies climb | Wobblesworth holds "the stairs of the cabinet" | 2 |
| Waking (1) | cutscene: the lantern warm, the Dimmed toys wake | Lumen remembers Inès at six; Clash is himself again | 2 |
| Morning epilogue | cutscene in Noa's room: the lantern back in the moon socket; BRAVE written again | Bramble: "It's on, Pip. Over." | 3 |

About **36 min** on a first play.

Checks (milestone F): `story_smoke --from=6` passes chapter 6 to its end and chapter 7 to THE END
("SMOKE DONE: all 7 chapters"), 0 SCRIPT ERROR lines; `story_budget -Low --chapters=6+7`: ch.6 166.3 MB,
ch.7 167.8 MB at chapter start (limit 168, PASS, tight). Chapter 7's flight now uses its own spiral
checkpoints inside the apartment's hallway (`hallway.ixc_c7climb_1..4`, from `courses.gd`): the old
fallback `hallway.climb_1..4` markers sat outside the apartment's hallway, so the hoops were in other rooms.

### Milestone G

**`hallway.lantern`, the real winding key** (`src/interact/objects/lantern.gd`): Interact attaches it to the story's
lantern node ("Lumen") as soon as that exists, so it goes wherever chapter 7 places Lumen, and it hides Lumen's own
small key. A brass key a size up (shaft, collar, two lobes). Hold to wind (4 s, Pip on foot): the key turns
notch by notch (12 notches), each with a ratchet click (real CC0 recording, Kinoton), a run of clicks halfway,
and Lumen's light warms from cold blue to gold as the spring fills; full: the wind-up toy's last turn (CC0,
Breviceps) and a sparkle. State `{wound}`. For the winding, chapter 7 now sets Lumen on the STORAGE box with
the key facing Pip on the cabinet top (`hallway.ixc_lumen_wind`); reach 20. The story's stand-in spot is gone.

**The ending, looked at** (`shot.ps1 -Scenario ixbeats -Low -Engine "--fixed-fps 60" -Extra "--beats=c7_end,--seed=1234"`,
real time, cutscenes not skipped, a shot every 3 s and per dialogue line): the winding and Lumen's lines in a
cutscene framed on Lumen (it used to face a wall), Clash waking on the hall runner, the morning in Noa's room
(Lumen on her bed by the pillow, glowing gold: "she fell asleep holding it"; the socket sits behind the
headboard, so the lantern couldn't be seen there), and the BRAVE epilogue framed on Pip standing on Noa's
rainbow drawing on her desk. Shot lengths fit the lines. Chapter 6's siege, relight and dino beats were looked
at the same way; Pip's siege position/respawn moved out from behind the book stack on the coffee table
(`living_room.ixc_siege`).

**Challenges no longer talk at load:** every offered challenge used to play its intro when the chapter loaded;
the intro now plays when you ride the toy (or reach the start), and each has a `start` marker for the
retry spot.

**New beats:** ch.6 "Sam's playlist" (the radio, Coco, Brick, Bramble on track one), ch.7 "goodbye" with
Bramble before the climb.

**Memory, `--seed=1234`, `--fixed-fps 60`, Low** (static peak per beat; each beat resumed from a save):

| Beat | Peak (one process per chapter) |
|---|---|
| ch.6 siege I | 163.3 (164.2 after the spot move) |
| ch.6 lights out / relight | 164.2 |
| ch.6 Big Dimmed Dino | 161.9-163.1 |
| ch.7 cold beams | 162.8 |
| ch.7 the line | 163.8 |
| ch.7 Lumen's Shadow | 162.9 |
| ch.7 winding, waking, morning, BRAVE (to THE END) | 163.4 (time series, `IXMEMT` lines) |
| after THE END (the post-game free roam loading) | 166.3-167.8 |

The night's cast (Skylark, Wobblesworth, Bramble) leaves before Noa's room loads (`remove_toy`), and the line's
leftovers are cleared before the shadow fight. The highest point is the post-game transition after THE END,
which is not chapter 7's content.

Minutes on a first play (estimates): **ch.6 about 45 min, ch.7 about 38 min**.

### Milestone H

- **The winding, watched in real time** (`shot.ps1 -Scenario ixwind -Low`): the hold is driven through the Interact
  hold state like a held button, shots at 0.8 / 1.6 / 2.4 / 3.2 s and full. The key turns visibly notch by notch
  (notches 2, 4, 7, 9 logged), and Lumen's own moon, stars and light now follow the spring too (cold blue to gold
  as you hold; before, only the key's extra light warmed and it didn't read against Lumen's cold glow): the
  hall walls go from blue to warm across the five shots.
- **Lumen cutscene reframed** from just under the ceiling, west of the box: Lumen fills the frame with the
  moon and stars showing; the hall's ceiling lamp is a small shape in the background instead of a third of the frame.
- **The morning lantern** faces the camera (yaw 143): the crescent moon reads on Noa's bed.
- **New beats:** ch.6 "the cake in the fridge" (the kitchen fridge: chocolate, eight candles, and the family on
  one sticky note: "SAM: this is NOT a snack" / "Just one candle?" / "NO."); ch.7 "the plane on the radiator"
  (calm a Dimmed plane circling the radiator before the climb, Skylark: "like me, once").

Minutes on a first play (estimates): **ch.6 about 50 min, ch.7 about 41 min**.

### Milestone I

New beats (each with a character or family moment):

| Chapter | Beat | Gameplay | Moment |
|---|---|---|---|
| 6 | Théo's treasure hunt | three-step search across the room: the sofa cushion, Théo's toy box (ride Bramble, the lid is heavy), behind the TV | Noa's paper crown taken apart by the baby; Bramble was hidden in that box for a week ("because I'm soft"); the crown goes to Wobblesworth to guard |
| 6 | Skylark's scouting flight | ride Skylark round five high points to the top of the bookcase (race, 60 s) | the army lining up under the hall door "like the guests will tonight"; the plan; "a lighthouse with wings, even better now that it's true" |
| 6 | Brick's charge | mid-siege, ride Brick and break a wedge of three Dimmed knights at the door | "forty years waiting to ram something on purpose" |
| 7 | Noa's room, one last time | walk into the sleeping bedroom, the empty moon socket, practise winding Noa's alarm clock, switch her desk lamp on low | forty years of nights in one spot; Grandpa's "gently, and stop when it pushes back" (the rule Pip uses on the key) |
| 7 | Her light goes out | after the shadow, Lumen's light dies: climb to her in the dark | "I can hear the spring. Barely." |

Minutes on a first play (estimates): **ch.6 about 68 min, ch.7 about 52 min**.

Checks: `story_smoke --from=6` passes chapter 6 to the end (the crown hunt, the scouting race, the wedge
included); chapter 7 passes with `--from=7` (the full run stalls in the flight, the house lane's streaming bug);
0 SCRIPT ERROR lines. `story_budget -Low --chapters=6+7 --seed=1234 --fixed-fps 60`: ch.6 165.8-166.7, ch.7 167.9
(168.3 before the key's script was deferred until the story unlocks it). Identical runs differ by up to 0.9 MB.

### Milestone J

- **`bedroom.clock` conflict fixed:** `ix_my_moon` now starts with drawing Noa's curtains (a state, nothing
  consumed); the ch.7 beat keeps the alarm clock.
- **New beats** (story-mode Low static limit is now 175, working target 173):

| Chapter | Beat | Gameplay | Moment |
|---|---|---|---|
| 6 | Seven's decoy party | four kitchen objects in a row: kettle, toaster, radio, microwave run | Seven's "Sam's Saturday, compressed"; Gobble asks if the decoy party has snacks |
| 6 | The kitchen raid | survive 30 s by the fridge (teddies, then a plane through the cat flap), calm the last scout | Gobble guarding the fridge "for guarding reasons" |
| 6 | The candle thief | after the siege, chase a Dimmed plane through the cat flap (race), corner it by the pet bowls | the number-eight candle; "everything in this house is trying to get her some light" |
| 7 | Why we came | gather everyone at the foot of the cabinet | each friend says why they came; Pip: BRAVE was BRAV for a year |
| 7 | Noa's door | after Noa's room, an ambush: Wobblesworth's shield holds her door for 30 s | "the princess sleeps on" |
| 7 | Clash's climb | Clash joins (one more toy kind) and climbs the radiator pipe (a `climb` spot) | Lumen's first victim taped his cymbals to help quietly |

Minutes on a first play (estimates): **ch.6 about 82 min, ch.7 about 61 min**.

Checks: `story_smoke --from=6` passes through THE END (the flight passed this time too); `--from=7` passes;
0 SCRIPT ERROR lines; the save dir is `.../dev/toybox-interact_e4e164/story`. `story_budget -Low --chapters=6+7
--seed=1234 --fixed-fps 60 --limit=173`: ch.6 166.5, ch.7 167.9 PASS. Beat peaks (ixbeats): kitchen raid 165.4,
candle chase 165.0, Noa's door ambush 167.6, Clash's climb 166.4.

### Milestone K

| Chapter | Beat | Gameplay | Moment |
|---|---|---|---|
| 6 | The birthday video | evening: the TV with the remote, channel two | Noa in her crooked crown, Théo eating wrapping paper, Sam singing badly on purpose; "the cake table, not a crumb out of place: we did that" |
| 6 | Noa's thank-you drawing | under a paper plate on the coffee table | every toy drawn at the bottom; a moon coloured blue, then yellow over it, very hard |
| 6 | Happy birthday on the piano | the six notes of the tune on the keys (5, 5, 6, 5, 8, 7) | Gobble roars a tune, Brick "hums, it's the engine", Wobblesworth sings to the back of the hall |
| 6 | The balloon slalom | ride Skylark through six balloons under the ceiling (race) | "if that's not outside, it's close enough" |
| 6 | Gobble in the wrapping paper | follow the rustling | Gobble wrapped himself to know what being a present feels like |
| 6 | Sir Pip of the Cake Table | fetch a wooden spoon from the kitchen cupboard, kneel at the hearth | Wobblesworth knights Pip; "a knight who still salutes is the best kind" |
| 7 | Brick's ram | ride Brick through a pile of Dimmed at the foot of the cabinet | "bring her back warm: an order from a lower rank" |
| 7 | The STORAGE boxes | look around the cabinet top before Lumen notices | "INES - SKATES", "JULES - TOOLS - DO NOT THROW AWAY": nobody throws anything away in this family |
| 7 | Lumen between the phases | two scenes after the beams and the line | Inès at six in a thunderstorm, counting to three; what STORAGE means ("later") and her fear of going dark |

With the climb (Clash), ram (Brick), flight (Skylark) and shield (Wobblesworth), the ascent now uses every
friend's ability once.

**Fixes:** the light switch's own lamp is placed room-local and added deferred (no more add_child /
`!is_inside_tree` errors when a room is restored mid-build); a room loaded with its switch on comes up lit
(`shot.ps1 -Scenario ixswitch`). The ch.7 morning teleport now happens behind a fade to black: the story data
drives it through `{"do": "set_state", "id": "interact.fade", "patch": {"to": 1.0, "time": 0.8}}` (Interact
draws the overlay; no engine change). Streaming the bedroom in early instead (preload when the key is wound)
was tried and dropped: with the bedroom pinned, the hallway's neighbour also streamed in and the ending peaked
at 180 MB.

Minutes on a first play (estimates): **ch.6 about 100 min, ch.7 about 72 min**.

### Milestone L

| Chapter | Beat | Gameplay | Moment |
|---|---|---|---|
| 6 | Gobble's first roar | ride Gobble, roar down two Dimmed planes and a teddy popping the last balloons; sit the toy-chest lid shut (heavy toys only) | "that's how brave sounds the first time: a bit squeaky" |
| 6 | The good mess | TV off with the remote, Noa's drawing straightened, a last look at the cake table | Inès walks round in her socks after every party and smiles at the mess; "you can count a good party in crumbs" |
| 6 | Brick's night shift | ride Brick at the hall door, hold 35 s against teddies and a Dimmed knight | Grandpa Jules was a station night guard: "somebody stays up, so everybody else can sleep" |
| 7 | The moon book | pull the taped-up book from Noa's shelf, say goodnight at her bed | "The Moon Who Was Afraid of the Dark", INÈS then NOA inside; the last page is torn out |
| 7 | The hall, searched | turn the radiator valve (warm pipe for Clash), search the raincoat pocket, open the cabinet's bottom drawer | Lumen's spare key in Noa's pocket; Jules's repair card: "1987, 1995, 2009. Not for the bin" |
| 7 | Lumen's first warm look | after the winding, fly Skylark down the hall through the hoops, in her light (race) | "they are all looking at me, and none of them are afraid"; then Inès's letter: "please look after the next one" |

Minutes on a first play (estimates): **ch.6 about 118 min, ch.7 about 89 min**: both chapters are at their
designed length (120 / 90) within the estimate's margin.

**Progression fix (after L):** ch.1's Sergeant's Map already pulls `bedroom.book_2`, so the ch.7 moon book is
now `bedroom.book_6` (no other chapter or side quest uses it). Ch.6 and ch.7 also put back what earlier
chapters leave open before they ask for it (`setup`: sofa cushion, toy chest, fridge, toaster, cupboard 2;
book 6, coat pocket, cabinet drawer), and ch.5 starts with the hall light on.

### Milestone M: chapter 5 "Lights Out"

Ch.5 is now built by `tools/story/build_ch5.py` from the story lane's S8 version (kept in `tools/story/base/`).
Hush teaches Pip the night, one lesson per beat; the washing-machine rescue is the peak.

| Beat | Gameplay | Moment |
|---|---|---|
| Lesson one: freeze | `evade` Sam's slippers down the hall (hides: shoes, hall table, radiator, coats, cabinet) | Hush stops mid-step "like a photo of a ninja"; Sam says "night, soldier" in his sleep |
| Lesson two: make your own night | kitchen light off, then `stealth` past a robot and a knight to the pet bowls | "they're looking for light, not for us" |
| The drum | the washer fight is 40 s with two more waves and Pip talking to the glass | Bramble's face going past every turn; his walkie crackles once |
| Why the wash | talk | Théo was sick on him; "you come out smelling of someone else's house"; "small and green and shouting: best thing I ever saw" |
| Walking out like a bear | ride Bramble out of the bathroom door, `evade` Biscotte circling the kitchen door | she sniffs him and walks away: he smells of soap |
| One small light | oven light on to warm Bramble; it draws the second patrol | "a light for a friend is a light for everyone" |
| Lesson three: the low road | ride Hush, `stealth` to the cat flap past a robot and a dino | "nobody looks at the floor" |
| Lesson four: the fire is enough | living-room lamp off after the embers; a longer fireside talk | what the spark cost Pip; Hush keeps watch every night |
| Lesson five: give it something it loves | `evade` to the remote on the coffee table inside the cat's circle, TV on with no sound: the cat goes to the fish | then the original window run, calmer |
| The last lesson | ride Hush, defeat two robots that followed through the cat flap | Hush's first real sentences: "the dark is where you keep watch" |

Lumen is "she" in ch.5 now too (as in ch.6, ch.7 and the bedroom).


### Milestone N

- **The first moon** (ch.5, kitchen, before the oven light): Hush points at the top cupboard (`kitchen.cupboard_4`,
  now a main beat; its old one-line find no longer plays on top). Grandpa's jam jar with a torch taped inside:
  the moon he made for Inès the first night she was scared of the dark, before he built Lumen at his workbench. Hush: "...Kept."
- **Night bathroom:** ch.5's setup switches `bathroom.light_switch` off; the drum is lit by the window and the
  night-light. The TV lure starts on channel 2 ("Deep Blue", the fish).
- **Last fight memory:** its two robots spawn 3 s after the objective starts (a radio line first), so the spawn
  never lands on a room build. Measured alone, with the lamp off and the fire lit: 166.6 MB peak (was 174.7).
- **Bed bounce challenge:** `bedroom.ixc_bounce_1` moved onto clear floor at (6, 0.5, 18) (it was inside an
  obstacle); medals recomputed. `ixcourses` now logs `COURSE START <file> clear|BLOCKED by ...` per course.
- Dev: `ixbeats` beats can apply object states a player has by then and hold a camera on a marker
  (`c5_tv`, `c5_last`, `c5_drum`).

Minutes on a first play (estimates): **ch.5 about 115 min**, at its 2 h design within the estimate's margin.

### Milestone O: side content and the post-game

Built by `tools/story/make_side_o.py` (run it after `make_challenges.py`). Every quest starts with an
approach step (nothing plays or changes when a chapter merely offers it) and shuts what it opens in its
`on_start` (shared-id rule).

| Quest | Chapter | Steps | Payoff |
|---|---|---|---|
| `ix_first_garage` | 1 | desk drawer, ride Dash under the bed | Dash's shoebox garage, now full of socks; "the socks can stay" |
| `ix_jules_notebook` | 2 | hall cabinet: bottom drawer, spiral stairs, both tall doors | Grandpa's repair notebook; "Robot, seventh of the line... he counts everything. Let him." |
| `ix_shoe_post` | 2 | the red trainer, the raincoat pocket, Dash's delivery round (race) | Noa's notes to her family and to herself; "one day she'll stop writing them" |
| `ix_radiator_band` | 2 | the radiator valve, ride Clash up the warm pipe | how Clash lost his cymbals and learned to listen |
| `ix_lighthouse` | 3 | bathroom light off, Corkbeard up the vanity, light it again | Jules stood Noa there: "you're the lighthouse" |
| `ix_coco_ribbon` | 4 | `evade` the cat to under the sofa and back | Coco in Noa's first school photo |
| `ix_window_seat` | 4 | curtains, fly Skylark to the sill | the pigeon on the wire; "I always know where mine is" |
| `ix_midnight_snack` | 5 (after the cat) | kitchen light off, `evade` Sam's slippers to the fridge | Pip writes the "NO." on the cake note ch.6 reads |
| `ix_wobble_visor` | 6 | the spiral stairs, the right-hand door | the visor Jules kept "for when he's brave enough" |
| `ix_jules_last_page` | post-game | the stairs, the STORAGE box, Lumen by Noa's bed | "three turns, not four. Tell her stories." |
| `ix_toy_reunion` | post-game | find 11 friends across the five rooms | a line from each after the story; Bramble: what a toy box is |

Gold-only records (post-game, all three medals at the friend's record, 85 % of the course's gold):
`ix_ch_gold_bed_tunnel`, `ix_ch_gold_kit_counter` (Dash), `ix_ch_gold_kit_launch` (Seven),
`ix_ch_gold_bath_catwalk` (Coco); each brings its own toy.

The notebook chain runs ch.2 -> ch.6 -> post-game. Ch.7's `post_game` block (story engine S11): lantern home,
doors open, the key usable, morning light, start at Pip's desk. Post-game quests carry `"postgame": true`.

Free play: every `ix_ch_*` challenge with a toy brings its own (`ix_free_<name>`, at its start, `"after":
"c7_key"` so it only appears after THE END). Known engine limit (story lane): in free play every challenge is
running, so riding one plane advances every plane challenge's possess step and the first race claims the single
race slot; the gold records avoid it (their possess names their own toy).

### Milestone P: quality pass

- Voices: Hush says one word ("Cat.") and nods until his last lesson in ch.5, where his first sentences
  now also carry "she was made to be a moon for one little girl... Finish it, Pip"; Pip's longest lines
  trimmed; no joke used twice (ch.5's jar no longer repeats ch.7's "nobody throws anything away"; the gold
  records have their own lines).
- Readability: ch.7's cabinet-top fights restart at `hallway.ixc_cab_watch`, facing out over the hall (the
  old checkpoint faced the STORAGE box from a step away); the radiator climb restarts on the floor in front
  of the shoe rack.
- Visual pass (`ixbeats`, with the light states a player has): night hall, dark kitchen, drum, siege, dino,
  climb, beams, line, shadow, winding, warm cutscene, morning.

**Ch.6 in-play memory (milestone P):** ch.6 now spawns three enemy kinds (Dimmed teddies, planes and the dino
boss; the wedge, the second siege wave, the dino's mid-phase and Brick's night shift use teddies), and
Gobble's pawn only arrives at the wrapping-paper beat (silent helper quest `c6_gobble`). `story_budget -Low
--inplay`: ch.6 alone 172.2 MB; right after ch.5 in the same run 177.0 MB (about 5 MB carried over from the
previous chapter, reported to the house lane).

### Milestone Q: more side content in ch.1-4

Built by `tools/story/make_side_q.py` (quests) and `tools/story/make_challenges.py` (courses).

| Quest | Chapter | Steps | Payoff |
|---|---|---|---|
| `ix_bedtime_books` | 1 | three bottom-shelf books (7, 9, 10) | Bramble knows them by heart; "NOA" written at four and again at seven: books measure |
| `ix_paperback_stairs` | 2 | ride Seven up the spiral stairs | 41 detective novels Jules read, then glued into a way up for Noa |
| `ix_gobble_water` | 3 | ride Gobble to the bath rim, one foot in | the first bath dinosaur; Corkbeard: "a dinosaur who likes a bath is still a dinosaur" |
| `ix_coco_mirror` | 3 | bathroom light on, Coco up to the mirror | chipped paint, a crayon line: "the look of a toy someone plays with every day" |
| `ix_vacuum_day` | 4 | `evade` Sam's vacuum to under the sofa and back | Brick's bent antenna, still listening for her |
| `ix_shadow_puppets` | 4 | curtains shut, lamp on, fly Skylark past the lampshade | a shadow as big as a real plane; Clash adds a monkey pilot |

New challenges (each with "go to the start" first and its own toy for free play): `ix_ch_hall_hover` (Seven,
ch.2), `ix_ch_kit_stomp` (Gobble, three dummies, ch.2), `ix_ch_liv_rally` (Brick, ch.4), `ix_ch_liv_sofa_walk`
(Coco, ch.4).

### Milestone R

- **Mirror steam:** `bathroom.mirror_cabinet` state `{"steam": true}` (optional `"steam_text"`, English, tr()
  for the French; default "WE'RE STILL HERE" / "ON EST TOUJOURS LÀ") shows a frosted layer over the glass
  with the words; hidden while the cabinet is open. Toy material and the toys' "z Z" Label3D flags: no new
  shader variant. Test: `shot.ps1 -Scenario ixsteam`.
- **Free-play memory, side-quest toys:** in free play every side quest runs, so a quest's own toys stood in
  their rooms all the time (the hall had Dash, Seven and Clash from three quests). Quests that bring a toy are
  now chained (`chain()` in `make_side_o.py` / `make_side_q.py`): the part before the toy has none, the
  next part (`<id>_2`, `"auto": "manual"`, started by the previous one) brings it. `ix_toy_reunion` is eleven
  parts, one friend out at a time. `ix_shoe_post`, `ix_paperback_stairs` likewise.
