# Physics policy

How props, pawns and moving parts behave, and the rules that keep them believable at toy scale. Everything in
the house can still be moved and destroyed; nothing flies across the room from a gentle interaction.

Code: `src/physics/physics_prop.gd` (the policy), `src/map/book_prop.gd` and `src/interact/objects/book.gd`
(books), `src/pawns/pawn.gd` (pushing, jumps), `src/interact/interactable.gd` (moving parts),
`src/map/house/house.gd` (streaming). Checks: `tools/physics/prop_check.py` (static) and the `propstress`
scenario (measured). Numbers: section 9.

## 1. Scale and engine settings

1 unit is about 2.8 cm (a 1.8-unit trooper is a 5 cm soldier); 1 unit^3 is about 22 cm^3. Masses are real
(a 28 cm book is 1.2 to 4 kg, the soldier 20 g, the RC tank 4 kg).

| Setting (project.godot) | Value | Why |
|---|---|---|
| `physics/3d/default_gravity` | 26 | The pawns, projectiles and the book-leaf simulation already fell at 26; rigid bodies fell at the engine default 9.8, so props floated down in slow motion and a kicked prop flew 2.6 times further. |
| `jolt.../simulation/sleep_velocity_threshold` | 0.25 | The default 0.03 is tuned for metres. At this scale a pile trembles above it forever. |
| `jolt.../simulation/sleep_time_threshold` | 0.4 | |
| `jolt.../simulation/bounce_velocity_threshold` | 2.5 | A prop set down slowly does not bounce. |
| `jolt.../limits/max_linear_velocity` | 60 | Safety net (was 500). A fall from the top shelf reaches 50. Dynamic bodies only: pawns are not limited. |
| `jolt.../limits/max_angular_velocity` | 21 rad/s | Safety net (was 47). |

Solver iterations and the 60 Hz tick are unchanged.

## 2. What went wrong (root causes, all measured)

1. **Kinematic sweeps.** In Godot + Jolt a kinematic body whose transform is set travels there in ONE tick, at
   distance / tick, and every dynamic body it touches as it leaves is hit at that speed with infinite mass.
   That is a frozen `FREEZE_MODE_KINEMATIC` RigidBody3D moved by a tween (the book pull), teleported (the book
   laid open: neighbours left at exactly the engine limit, 500 units/s), a `CharacterBody3D` whose
   `global_position` is set (spawns, respawns, checkpoints, the step up a ledge, story moves), a pawn added to
   the tree at the origin and then placed, and a door or lid snapped to a saved state.
2. **Release with leftover speed.** The pulled book was unfrozen at the end of an ease-in tween: it kept the
   tween's peak speed (270 units/s, spinning at the 47 rad/s limit).
3. **Gravity 9.8 against 26** (above).
4. **No bounds on what a hit gives.** Impulses are momentum; light props were clamped up to only 0.03 kg, so a
   punch (28 kg.units/s) gave a crayon 160 units/s and a roar sent it 2400 units away, through the wall.
5. **Bounce adds up.** Godot combines two bodies as `friction = min`, `bounce = a + b`. "rubber" was 0.8 and was
   also used for fruit, soap and cushions; plastic on plastic was 0.5.
6. **No rolling resistance, almost no damping.** A can rolled until it met a wall.
7. **Props that never sleep.** The toy chest's kinematic lid collided with the chest it rides on; piles of
   overlapping books; the sleep threshold.
8. **Props built inside things.** The bedroom chest in the bed's blanket, the living-room chest in the
   armchair, a kitchen book stack inside a pillar of the race track (two books ended in the floor), stacks
   across the edge of a rug.
9. **Pawns pushing what they stand on**, and waking it every tick.
10. **Rooms forgetting their mess.** The saved transforms were filed by position in a list that shrank when a
    prop broke: from then on a reloaded room came back tidy.
11. **Colliders that do not match what is drawn** (section 7).
12. **Sleep that is never reported.** A body that falls asleep in the engine often keeps `sleeping == false` on
    its node (with zero velocity), and `sleeping` set from a script emits no `sleeping_state_changed`. So
    whole piles looked awake for good: their per-tick callbacks ran, the server sent their transforms in
    every update, the batch never took them back, and a pulled book never recorded where it came to rest.
13. **Pawns carried by props.** `CharacterBody3D` rides whatever it stands on. Riding a prop it also pushes,
    a toy fed its own motion back into the prop.
14. **A toy landing on the rim of a tilted prop** squeezes it out like a tiddlywink: a kinematic body pushes
    with unlimited force (a utensil crock left at the engine limit).
15. **Piles that can never sleep.** A pawn's step sets its body's transform every tick, even unchanged, and
    the engine counts that as activity. A resting toy (stepped every 4th tick) therefore never slept, and
    neither did any prop touching it, nor the pile behind that prop: 170 books stayed awake, motionless,
    for good (inferred from the engine's sleep rules; with resting toys no longer stepping, the same piles
    are asleep 4 to 6 s after the last book lands). The same for a prop squeezed between a wall and
    furniture (the living-room chest), which is pushed for ever.

## 3. Materials

`PhysicsProp.DENSITY / FRICTION / BOUNCE / LIN_DAMP / ANG_DAMP`. `kind` picks the break look and sound; `phys`
(optional) is the physical material when that differs; `mass` (optional) is an explicit weight.

| Material | kg / unit^3 | Friction | Bounce | Air drag | Spin drag | Used for |
|---|---|---|---|---|---|---|
| wood | 0.012 | 0.6 | 0.05 | 0.1 | 1.0 | blocks, rolling pin |
| wood_hollow | 0.0016 | 0.6 | 0.04 | 0.1 | 1.0 | chests, card boxes |
| paper | 0.011 | 0.8 | 0 | 0.15 | 1.0 | books |
| plastic | 0.0035 | 0.5 | 0.08 | 0.1 | 1.0 | chair, cup, bricks, pots |
| rubber | 0.0004 | 0.8 | 0.3 | 0.25 | 0.5 | beach ball, duck |
| metal | 0.02 | 0.45 | 0.04 | 0.1 | 1.0 | trophy |
| dense | 0.02 | 0.6 | 0.04 | 0.1 | 1.0 | crayon wax, soap, fruit, full cans and mugs |
| soft | 0.003 | 0.9 | 0 | 0.3 | 2.0 | cushions, towels, toilet rolls |

Round shapes (sphere, cylinder, capsule) get +0.8 spin drag, except rubber (the ball still rolls). Minimum
mass 0.05 kg. Props thinner than 2.4 units use continuous collision.

Explicit masses: toy chest 14 kg, kitchen chair 3.5, trophy 2.5, desk lamp 1.6 (centre of mass in its base),
toaster 1.2, milk 0.5, pencil 0.3. The `inventory` section of the scenario prints every prop's mass.

## 4. Limits

| Limit | Value | Where |
|---|---|---|
| One hit adds at most | 26 units/s | `PhysicsProp.kick()` (through `hit()`): bullets, shells, melee, blasts |
| Hits bring a prop up to at most | 36 units/s | `kick()` |
| One hit spins at most | 7 rad/s | `twist()` (blasts) |
| A hit under 0.12 units/s | ignored, the prop stays asleep | `kick()` |
| A pawn shoves up to | 14 units/s | `shove()` from `Pawn.push_props()` |
| A scripted move hands over at most | 8 units/s, 3 rad/s | `end_scripted()` |
| Whatever threw it (a landing toy, a door) | 36 units/s sideways or upward; falls are free | `PhysicsProp._physics_process` |
| Any dynamic body | 60 units/s, 21 rad/s | engine limits |

**Sleep** (`PhysicsProp.wake()`, `rest()`, `_physics_process`): props are built asleep and have no per-tick
callback until something wakes them. The engine decides when a prop sleeps (the thresholds of section 1).
Awake, each prop asks the physics server every 10 ticks whether the engine put it to sleep, because the
node is not always told. `wake()` and `rest()` emit `sleeping_state_changed` themselves: the callback
switch, `WorldBatch` and the book's rest pose all hang on that signal. Never write `sleeping` directly, and
never put props to sleep by hand to help a pile settle: a body slept by a script is woken by its neighbours
on the next tick with a fresh sleep timer, and a pile handled that way never sleeps as a whole (tried,
measured, removed). `WorldBatch` takes at most 32 woken props out of their chunk and puts at most 2 sleeping
ones back per tick.

Pawns are carried by the house and by other pawns only (`platform_floor_layers`), never by a prop.

A toy nobody rides, at rest, does no physics step at all: every 4th tick it only checks that the floor is
still there and holds still (`Pawn._resting`). It steps again when the floor leaves or moves, when it is
knocked (`Combat.deal`) or moved (`teleport_to`), and on a moving part (drawer, lid, bath water) it keeps
its one step in four. A player's own pawn steps every tick: props it touches stay awake while it stands
against them, and sleep when it leaves.

Heavy props never reach the limits: a rifle round (1.2 kg.units/s) still only nudges a 2 kg book, a tank shell
still throws a block. They stop light props leaving the room. At gravity 26 a 26 units/s kick at 45 degrees
lands 26 units away (about 70 cm).

**Pushing** (`Pawn.push_props`): momentum share x 1.3, only from the side (what a pawn stands on is not pushed
into the floor), and only what the pawn can overcome: `prop.push_resist` (mass x friction, 15 % of that for
round props) must be under twice the pawn's own mass. A 4 kg tank pushes a block or a chair and not the 14 kg
chest; the 20 g soldier rolls the beach ball slowly and cannot move a book. A push under 0.4 units/s does
nothing and wakes nothing.

**Crush damage** follows the gravity: over 11.5 units/s and 16 kg.units/s, at most 60 damage.

## 5. The only ways a script touches a prop

| Need | Call | Never |
|---|---|---|
| Hit it (weapon, blast, melee) | `prop.hit(damage, impulse, point, attacker)`; blast spin: `prop.twist(torque)` | `apply_impulse`, `apply_torque_impulse` |
| A pawn runs into it | `prop.shove(dir, speed, at)` | |
| Move it by script | `begin_scripted()`, tween `global_transform`, `end_scripted(lin, ang)` | freeze it KINEMATIC and move it |
| Freeze it in a pose | `hold_at(xf)` / `release_hold()` | |
| Put it somewhere at rest (rebuilt room, save) | `place_at_rest(xf)` | set `global_transform` + `sleeping` |
| Jump a pawn | `pawn.teleport_to(xf)`, or set `transform` before `add_child` | `pawn.global_position = ...` |
| Wake it / put it to sleep | `prop.wake()` / `prop.rest()` | `prop.sleeping = ...` |
| A moving collider (door, lid, drawer) | `Interactable.moving_body()`; list it in `bodies` | `AnimatableBody3D.new()` |

- `begin_scripted()`: the prop becomes a STATIC body with no layer and no mask. It pushes nothing and nothing
  pushes it. `end_scripted()` restores it with the given small velocities and nothing left over. Let go where
  it overlaps nothing solid. The server still replicates it while scripted (`scripted` flag).
- `hold_at()`: STATIC freeze, so it jumps to the pose and stays solid. Props it overlaps are woken, and the
  solver moves them out gently (Jolt separates overlapping bodies by position, without adding speed).
- `teleport_to()`: for the jump the body is static, so it is simply somewhere else.
- `moving_body()`: the part never collides with the physics prop it rides on, and `Interactable._apply(...,
  instant)` snaps the bodies in `bodies` to a restored state instead of sweeping them there.

`tools/physics/prop_check.py` fails on any raw call outside these helpers. A line that needs one carries the
marker `physics-ok` with its reason.

## 6. Books

- **Pull** (`BookInteract._pull_out`): the book slides straight out between its neighbours as a scripted move
  (0.4 s). `_clear_distance` finds how far: the first distance at which the book, tested a little lower than it
  stands, touches nothing solid, so its back end has left the board. There it is let go with 2 units/s outward
  and 1.3 rad/s top first. It tips and drops in front of the shelf as a real body, onto the floor, the books
  already there, or the puller (no damage for 3 s). Its first landing plays the thud.
- A book already out of its place ("pull" on a book that was knocked off, or reset by the story) is just
  marked pulled where it lies.
- **`lx`** is where the pulled book last came to rest, written each time it falls asleep. Rebuilt rooms and
  loaded saves put it back there (`place_at_rest`). Old saves hold the old scripted landing pose and still load.
  A book saved while it was falling is put on the floor in front of its place.
- **Open**: laid open where it lies if the open book fits there, else on the nearest clear floor within 15
  units (`_free_spot`), then `hold_at`. **Close**: `release_hold`, it falls over as a shut book.
- **Collider** (`BookProp`): one box while shut or tumbling. Lying open, one slab per cover with its half of
  the pages (`_fit_slabs`), so a toy stands on the pages. A book that comes to rest open against anything else
  (a pile, furniture) shuts instead: its covers would lie inside its neighbours.
- Shooting a book that holds an item still drops the item where the book was.

## 7. Collision: every solid thing blocks

| Body | Layer | Mask |
|---|---|---|
| Room, furniture, moving parts | WORLD | none |
| Pawns (`CharacterBody3D`) | PAWNS | WORLD, PAWNS, PROPS |
| Props (`PhysicsProp`) | PROPS | WORLD, PAWNS, PROPS |
| Debris, corpses | DEBRIS | WORLD, PROPS |
| Triggers, pickups | TRIGGERS (areas) | |

Colliders are boxes, cylinders, spheres, capsules and two small convex hulls (pencil, rug). The only trimesh is
the static craft-stick staircase, added while a pawn or prop is near it.

Fixed in this pass: open books (laid open or fallen open), the books that are only drawn on a shelf (Low
profile upper shelves, the bookcase without working objects: a box per run of 5 books), the desk lamp's arms and
shade, the toys heaped in the toy chest, sofa and armchair pillows, the piano's front legs and music stand,
the floor lamp's shade, the cooker hood's taper and chimney, the wall cabinet's cornice, the bottles on the
bathroom shelf, the fireplace logs, the bed's boards as wide as their posts, the kitchen chair's seat pad, the
pot's lid.

**Exceptions** (drawn, deliberately not solid). The full list with a reason per prop is `EXCEPT_TYPES` and
`EXCEPT_SHELL` in `tools/physics/prop_check.py`; the classes are:

| Class | Examples | Reason |
|---|---|---|
| Cloth | curtains and their ties, towels on a rail, coats on the stand, clothes over the laundry basket, the sofa's blanket fold | cloth gives way |
| Liquid, fire | bath water and foam, pet water, embers and flames | you wade in it; the bath's wade floor is the collider |
| Foliage | the big plant's leaves and stems, the trailing plant on the bookcase, flowers, the cactus arms | thin, the pot is solid |
| Thin things standing in a container | pencils in the cup, utensils, toothbrushes | under 1.5 thick |
| Thin handles and trim | kettle, pot and trophy handles, rolling-pin handles, taps, door handles, pedals, aerials, pennants, bed finials | under 2.5 units, a box would block more than is drawn |
| Flat things | rug fringes, key caps (0.9 over the key ledge, they dip when pressed), papers, magnets, seat pads | under 1 unit high |
| Ceiling fixtures | ceiling lamps, curtain rods, the bedroom mobile | only planes get there; the mobile turns |
| Hollows you can enter | washing-machine drum, fridge, basins, the laundry basket | by design |
| Door leaves | panels and handles up to 1.6 outside the leaf collider | |

The stand test counts a toy as "inside" when it rests more than 0.8 below what is drawn above it, so a toy
standing on the vanity under the mirror cabinet, or under a handle, still counts. Read the per-target list.

## 8. Spawning, streaming, saving

- A prop is built at rest and asleep. `PhysicsProp.seat_all` (first build of a room, once it is in the physics
  world) raises props built more than a hair inside what they stand on by the smallest lift that clears it,
  bottom of a pile first. Not a hover: a prop left 0.3 above a rug let a soldier's rounded base wedge under
  it, and it shot away when it dropped.
- Pawns get their transform before `add_child`.
- `House._save_props` files each prop's transform under its build slot (`tt_slot`), so a room that lost props
  still gets its mess back every time. Props that were moving when the room left are marked (`tt_wake`) and
  come back awake, to finish their fall.
- `Interact` state applied `instant` (rebuilt room, loaded save) snaps moving parts and puts books at `lx`.
- Saves hold the Interact state only (format unchanged): a loaded game has the furniture's props back in
  place, pulled books where they lay, open books open.

## 9. Measured

One headless run, all five rooms loaded, High profile:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 -Scenario propstress -Headless -Timeout 1800 `
    -Engine "--fixed-fps 60" -Extra "--quality=2" -OutName propstress_after
```

Sections (`--sections=a+b`): `audit` (colliders against meshes, no simulation), `inventory` (every prop's
mass, material, layers), `settle` (the idle flat, then every prop of a room woken where it was built), `stand`
(each of the 12 pawn kinds dropped on a sample of every prop type), `walk` (the soldier walks into each),
`books` (pull, open, close every book of both shelves), `weapons`, `push`, `stream` (a messy room leaves
memory and comes back), `restore` (the saved object state applied again), `cost`. Results: `PS ...` log lines
and `propstress.json`. The baselines are in `tools/physics/data/`.

Before = the game at d522839 (`tools/physics/data/before_full.json`, and `before_collision.json` for the
settle / stand / walk sections, which were a run of their own). After = `tools/physics/data/after_full.json`.
The full table: `python tools/physics/compare.py tools/physics/data/before_full.json
tools/physics/data/after_full.json --collision tools/physics/data/before_collision.json`.

| Measure | Before | After |
|---|---|---|
| **Pull all 61 books of the bedroom shelf, one every 0.9 s** | | |
| Other props: fastest / furthest moved | 107 units/s / 56 | 15 units/s / 15 |
| Other props moved more than 1 / 20 units | 32 / 16 | 5 / 0 |
| The books: fastest, fastest spin | 270 units/s, 47 rad/s (the engine limit) | 37 units/s (the fall from the top shelf), 5 rad/s |
| Landed from its place in the shelf: mean / furthest | 37.5 / 126 | 17.6 / 37 (a heap of 61 books) |
| Landed more than 30 out | 37 | 3 |
| Whole pile asleep after the last pull | never, as the game saw it (85 flagged awake) | 3.9 s |
| **Open them all where they lie** | | |
| Other props: fastest / furthest moved | 500 units/s (the engine limit) / 131 | 20 units/s / 14 |
| Other props moved more than 20 / 60 units | 14 / 7 | 0 / 0 |
| **One book pulled, floor clear** (after only) | | |
| From the lowest / a middle / the top shelf: lands beyond where it is let go | | 0.2 / 6.3 / 5.9 units |
| Asleep after | | 1.9 / 4.6 / 5.7 s |
| Other props moved | | 0 |
| **Weapons (impulse only, no damage)** | | |
| Teddy punch on a crayon: speed, where it ended | 161 units/s, 70 away | 26 units/s, 9 away |
| Dino roar on a crayon | 499 units/s, 2445 away (out of the house) | 26 units/s, 10 away |
| Rifle burst (10 rounds) on a crayon | 41 units/s | 35 units/s (the cap for repeated hits) |
| **Pawns into props** | | |
| Fastest any prop went | 239 units/s | 28 units/s (a sprinting soldier kicking the beach ball) |
| **A messy room leaves memory and comes back** | | |
| Props not where they were left | 98 of 102 (up to 134 units off) | 0 of 114 |
| **The saved object state applied again** | | |
| Books not where they lay | 114 | 0 |
| Props moved more than 20 units afterwards | 55 | 0 |
| **Collision: 12 pawn kinds dropped on 167 targets (2004 drops)** | | |
| Ended on top | 1140 | 1394 |
| Ended inside what is drawn (see the exceptions) | 160 | 89 |
| The target left from under the toy | 293 | 30 |
| Props shot away (over 20 units/s) by the landing toy, fastest | 132, 500 units/s | 9, 60 for one tick then 36 |
| On a book laid open: inside | 19 of 24 | 0 |
| Prop types with a visible part outside every collider (parts) | 44 (144) | 40 (120), all listed as exceptions |
| **Rooms as built** | | |
| A room's props woken where they stand: furthest any moved (bedroom / kitchen / bathroom) | 0.75 / 1.8 / 1.7 (the toy chests crept for good) | 0.14 / 0.04 / 0 |
| ...and all asleep again after | never, as the game saw it | 0.4 s |
| Props built inside furniture or the floor | 4 (two chests, two books) | 0 |
| **Physics tick (5 rooms loaded, 79 pawns, headless PC)** | | |
| Idle flat: script callbacks / physics server step | 2.85 / 1.94 ms | 1.23 / 0.56 ms |
| A room's 118 props awake: scripts / server step | 2.38 / 1.26 ms | 1.44 / 0.58 ms |
| All 322 props kicked awake at once: asleep after | never, as the game saw it | 1.3 s |
| ...per tick meanwhile: scripts / server step | not measured | 5.8 / 2.0 ms (max 3.3) |

Read with care:

- "As the game saw it": before, a prop that fell asleep kept `sleeping == false`, so the before runs could only
  count the flag. The after runs ask the physics server.
- Closing 60 books in one heap with the player standing in it leaves the heap awake (80 props): a player's
  pawn steps every tick and the engine never sleeps what touches it. It sleeps when the player walks off.
- Two hallway stacks stand in the swing of a door: the door nudges them 2 to 4 units aside when it opens at
  load (5 props move at load, slowly; 24 props are woken at load by toys and doors, and sleep again).
- The dino roar still knocks the 2.5 kg trophy off the top of the bookshelf (24 units/s, capped at 26); it
  then falls 66 units, which is where its 53 units/s comes from.
- All 322 props woken on one tick is not a game situation; one tick of it still takes 40 to 80 ms (130 book
  rigs starting to flap on the same tick).

## 10. How to add a prop

1. Movable: `PropCatalog.make_prop(kind, hp, colour, {mass, phys})`, or a row in `HouseProps.PHYS`. Pick the
   `kind` for the break look, `phys` when the stuff is not that (a full can is `dense`), `mass` when volume x
   density is not the truth (anything hollow or weighted). Fixed furniture: a `StaticBody3D` on `Layers.WORLD`.
2. Colliders: boxes, cylinders, spheres, capsules. Cover everything a toy can see as solid; a part left out
   goes in `EXCEPT_TYPES` with its reason. No trimesh. Nothing thinner than 0.6.
3. Build it resting on what it stands on (0.01 to 0.02 above), clear of the furniture around it and not across
   the edge of a rug.
4. Moving parts: `Interactable.moving_body()`, listed in `bodies`.
5. Scripts use the calls of section 5.
6. Run `python tools/physics/prop_check.py`, then the scenario's `audit+inventory+settle+stand+walk` sections,
   copy `propstress.json` to `tools/physics/prop_audit.json` and run the check with `--accept`.
