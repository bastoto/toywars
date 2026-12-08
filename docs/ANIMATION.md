# Toybox Takeover — Animation

How every moving thing in the game is animated, why, and how to add more.
Everything is procedural GDScript (no authored clips): toys are articulated plastic figures, so
rigid parts on joints driven by code is both the authentic look and the cheapest pipeline.

## 1. Research summary (2023–2026 practice, applied to code-driven toy rigs)

| Topic | What the state of the art does | What we use |
|---|---|---|
| Locomotion | Distance matching / stride wheels (gait phase advanced by distance travelled, not time), foot planting + IK, motion matching for mocap-heavy games (Clavet GDC 2016, Valve "The Right Foot in the Wrong Place" SIGGRAPH 2021), few-key procedural gaits (Rosen, GDC 2014 "An Indie Approach to Procedural Animation") | `Biped`: distance-driven cycle, world-space planted feet, Hermite swing curves whose start/end velocity equals the ground speed (no pops at lift-off/touch-down), analytic two-bone IK |
| Walk vs run vs sprint | Different duty factor (walk > 0.5 with double support, run < 0.5 with a flight phase), stride length grows faster than cadence, more lean and knee lift with speed; Froude number decides the walk→run switch | Per-gait duty / contact length / lift / bob / sway / twist / lean blended by speed bands |
| Secondary motion | Second-order dynamics (t3ssel8r 2022 "Giving Personality to Procedural Animations using Math": frequency, damping, response), critically damped springs (Holden "Spring-It-On") | `Spring`/`Spring3` (stable sub-stepped semi-implicit), exact critically-damped follow for the pelvis and camera, `Pendulum` chains driven by felt gravity (g − a) |
| Animation principles on toys | Anticipation, squash & stretch, follow-through/overlap, arcs, exaggeration | Wind-ups before punches/throws (the hit/release happens at the extension), squash on landings and slams, overshooting springs, Hermite arcs |
| Additive layers | Base locomotion + additive breathing, aim offsets, recoil, hit reactions | Trooper: legs (Biped) + spine counter-twist + aim pitch split over spine/head/rifle + recoil spring + flinch spring + breathing + fidgets |
| Hit reactions / ragdoll | Physics-blended or procedural flinches; full ragdolls cost CPU | Directional spring flinch from the hit direction; trooper death = stiff "toy soldier" topple around the boot edge with bounces (reads better than a ragdoll for rigid plastic) |
| Faces | Blink ~15–20/min, 100–400 ms, faster close than open, double blinks, blinks on big gaze shifts; saccades 20–30 ms + ~2.5 ms/deg, 50–100 ms minimum gap; expressions by state (Disney Research "Modeling and Animating Eye Blinks"; Lee et al. "Eyes Alive") | `Face`: random-interval blinks (~17/min, 190 ms, 15% doubles), saccades + fixational jitter, look-at, lids/brows/mouth/pupils for asleep / awake / wake-up surprise / focus / hurt / tired |
| Tracked vehicles | Belt path as a convex hull of wheels, links moved one pitch per travel, per-wheel vertical suspension, hull pitch/roll from acceleration | Belt path (lines + arcs around sprocket/idler) built once; 30 links per side travel at each track's own speed (`v ± ω·half_width`, so they counter-rotate when pivoting); per-wheel raycast suspension; bottom run follows the wheels; sprung hull |
| Cars / planes | Suspension + body roll/pitch from accelerations, steering, wheel spin; planes: bank ≈ atan(v·ω/g), control surfaces from rates, gear retract, prop blur disc | Racer: per-wheel suspension with droop, articulated solid axles, stretching shocks, sprung body; Plane: banking spring, ailerons/elevator/rudder, gear, rpm with blur disc |
| Ragdolls / deaths | Physics-driven ragdolls (jointed bodies) or blended "active ragdolls"; for stylised games a single physical proxy + procedural limbs is a common cheap alternative | `Corpse` (one Jolt body per dying pawn: capsule for bipeds, box for vehicles) + `Limp` (limbs swing toward gravity within joint cones, laid along the floor, kicked by impacts); per-toy death throes on top |
| Transitions | Inertialization (Bollo, GDC 2018 "Inertialization: High-Performance Animation Transitions in Gears of War"): transition as a post-process that decays the offset from the old pose instead of cross-fading two poses | Deaths start from the exact live pose (Limp integrates from each limb's current direction), emotes and wake-ups are springs layered on the current pose: no pops, nothing evaluated twice |
| Impact feel | Hit-stop / hitlag (fighting games: a few frames of freeze on contact, scaled with the blow), squash on hits, camera shake | Melee hits freeze attacker and victim for 40–90 ms (victim buzzes), whole-body squash + wobble on every hit |
| Cartoon principles | Anticipation, squash & stretch with volume preservation, overshoot, follow-through (Disney's 12 principles; New Frame Plus on Spider-Man's zip: squash before, stretch toward, squash on impact) | Volume-preserving vertical squash/stretch of the whole skin (take-off stretch, landing squash, hits), sprung lean that overshoots on starts and stops, wake-up anticipation squash → pop → wobble, dive arc |
| First person | Classic viewmodels (separate arms) vs "true first person" (the real body seen from the eyes) | Both: the toy's own skinned arms/weapon rendered through a second flat skeleton, locked to the camera frame, pulled into view and scaled about the eye (perspective-invariant, never clips walls) |

Sources (anim2 additions): [Bollo — Inertialization (GDC 2018)](https://gdcvault.com/play/1025165/Inertialization-High-Performance-Animation-Transitions),
[Bollo — High Performance Animation in Gears of War 4 (SIGGRAPH 2017)](https://history.siggraph.org/wp-content/uploads/2022/09/2017-Talks-Bollo_High-Performance-Animation-in-Gears-of-War-4.pdf),
[SSB wiki — Hitlag / hitstop](https://www.ssbwiki.com/Hitlag), [Lin et al. — impact feel features (UW)](https://faculty.washington.edu/zkwen/articles/lin22features.pdf),
[New Frame Plus — Spider-Man's zip to point (squash & stretch)](https://amara.org/videos/969aFDROorFp/en/3103442),
[12 principles for game animation](https://www.gamedeveloper.com/game-platforms/12-principles-for-game-animation).

Sources: [Valve — The Right Foot in the Wrong Place (SIGGRAPH 2021)](https://history.siggraph.org/wp-content/uploads/2022/06/2021-Talks-Heuvel_The-Right-Foot-in-the-Wrong-Place.pdf),
[Rosen — An Indie Approach to Procedural Animation (GDC 2014)](https://gdcvault.com/play/1020049/Animation-Bootcamp-An-Indie-Approach),
[Holden — Spring-It-On](https://theorangeduck.com/page/spring-roll-call),
[t3ssel8r — Giving Personality to Procedural Animations using Math (2022)](https://recapio.com/digest/giving-personality-to-procedural-animations-using-math-by-t3ssel8r),
[Disney Research — Modeling and Animating Eye Blinks](https://la.disneyresearch.com/wp-content/uploads/Modeling-and-Animating-Eye-Blinks-Paper.pdf),
[Lee, Badler et al. — Eyes Alive](https://www.cis.upenn.edu/~badler/papers/EyesAlive.pdf),
[Godot — Inverse kinematics returns to Godot 4.6](https://godotengine.org/article/inverse-kinematics-returns-to-godot-4-6/),
[Godot Skeleton3D docs](https://docs.godotengine.org/en/latest/classes/class_skeleton3d.html),
[Transition from walking to running (Froude number)](https://en.wikipedia.org/wiki/Transition_from_walking_to_running),
tank track rigging threads ([Unreal forums](https://forums.unrealengine.com/t/tank-tracks-movement/389125), [three.js discourse](https://discourse.threejs.org/t/tank-controller-track-system-in-three-js-any-implementations/91233)).

### Godot 4.6/4.7 features considered
* `SkeletonModifier3D` family: `LookAtModifier3D` (4.4), `SpringBoneSimulator3D` + `BoneConstraint3D` (4.5),
  the IK modifiers `TwoBoneIK3D`, `ChainIK3D`, `FABRIK3D`, `CCDIK3D`, `JacobianIK3D` (4.6).
  Excellent for imported skinned characters. We kept our own GDScript solvers because the rigs are
  built in code, the maths is a few lines (analytic two-bone IK), and it lets every peer derive the
  same pose from replicated state without configuring modifier nodes per toy.
* **Skinning** (`Skeleton3D` + `Skin` + an `ArrayMesh` with `ARRAY_BONES/WEIGHTS`) **is** used: see below.
* Verified at runtime in 4.7.2 (`sc_anim2` logs `classdb:`): SkeletonModifier3D, LookAtModifier3D,
  SpringBoneSimulator3D, BoneConstraint3D, TwoBoneIK3D, ChainIK3D, FABRIK3D, CCDIK3D, JacobianIK3D,
  SkeletonIK3D, PhysicalBoneSimulator3D and RetargetModifier3D all exist. Still not used: our poses are
  derived from replicated state on every peer, at a per-pawn LOD rate, and the dead/flat skeletons below
  need direct bone control; PhysicalBoneSimulator3D (a jointed ragdoll) would cost ~10 bodies per death
  where `Corpse` costs one.

### Decision: pivots for authoring, a skeleton for rendering
Pawns are still authored as `Node3D` pivots holding primitive meshes (easy to write and read).
`RigSkin.bake()` then turns the pivot tree into one `Skeleton3D` + one rigidly skinned mesh
(a surface per material; every vertex 100% on its pivot's bone). Animation code keeps setting pivot
transforms; `rig.sync()` copies them into bone poses.
* Draw calls: a trooper went from 8 (one per pivot) to 1 (+1 shadow) while gaining feet, hands,
  elbows, eyelids, a mouth, a magazine and a grenade. Toys: one draw per material.
* Bone poses are set in `_process` at render rate (smooth on high-refresh screens) and never fight
  physics interpolation (the skinned instance itself does not move relative to the pawn).
* Geometry is baked once per rig key (`kind`) and shared by all instances; materials stay per
  instance (team tint, hit flash, glowing eyes). A hidden part = pivot `visible = false` (bone
  scaled to ~0). Wrecked toys break into per-bone pieces (`RigSkin.spawn_pieces`).

## 2. Architecture

```
Pawn._ready      -> _build() (pivots + meshes)  -> RigSkin.bake(model, kind)
Pawn._physics_process -> _simulate() (gameplay, server)  -> _animate() (things that move real nodes)
Pawn._process    -> AnimLod gate -> _pose(dt) (all bone/pivot posing) -> rig.sync()
```
* `_pose(dt)` runs on every peer from replicated state only: velocity, `grounded()`, aim yaw/pitch,
  fire/alt/crouch flags and `net_extra()`/`net_extra_bool()`. Use `get_global_transform_interpolated()`
  for anything world-space (planted feet!).
* Never move a `MeshInstance3D`'s ancestors in `_pose` unless it is skinned — non-skinned nodes under
  moving pivots would fight physics interpolation. Use skinned parts (the default) or move them in
  `_animate` (physics tick), like the trooper's parachute.
* Cosmetic events that clients can't see in the input flags ride on existing snapshot fields:
  trooper `net_extra.x` bits (chute | reload | throw), tank/racer/teddy/doll `net_extra_bool`
  ("just fired"/"slamming"/"bag swing"). No extra network traffic.

### Level of detail (`AnimLod`)
Distance to the nearest local camera (scaled by `anim_size`) and a frustum test against every local
camera: NEAR = every frame, faces, secondary motion, foot ground rays; MID = 30 Hz; FAR = 12 Hz, no
faces/pendulums/belt links; HIDDEN (outside every view) = 6 Hz. The Low ("Switch") profile pulls
the bands closer (near 15 / mid 38 units instead of 26 / 70) and lowers MID to 20 Hz and FAR to
8 Hz. A dedicated server has no camera and poses at 5 Hz (only muzzles/weapon origins matter).

**Measured** (`sc_anim_perf`, 12 bots + 1 player, ~24 pawns, desktop RTX 3060 / Ryzen, noisy):
High profile mean 0.9 ms of posing per rendered frame (worst 2.0 ms with ~10 pawns NEAR in a
melee); Low profile mean 0.46 ms (worst 1.06 ms). Roughly 0.12–0.18 ms per NEAR pose of a biped in
GDScript. Skinning cut a trooper from 8 draw calls (+8 shadow) to 1 (+1).

### Files (`src/anim/`)
| File | What |
|---|---|
| `rig_skin.gd` | pivot rig → Skeleton3D + skinned mesh, per-kind cache, `sync()`, `spawn_pieces()` |
| `biped.gd` | legs: gait blend, phase, planting, swing, idle steps, air poses, leg IK, outputs for the spine |
| `face.gd` | blinks, gaze, lids/pupils/brows/mouth expressions |
| `pendulum.gd` | dangling/springy chains (ponytail, ears, antennas, handbag) |
| `spring.gd`, `spring3.gd` | damped springs (overlap, recoil, flinch) |
| `anim_math.gd` | damping, easing, `two_bone_mid`, `limb_basis`, `look_basis`, noise |
| `anim_lod.gd` | camera-distance LOD |
| `viewmodel.gd` | first-person rifle + hands (trooper) |
| `toy_viewmodel.gd` | first person in toys: the toy's own arms / weapons / barrel through a flat second skeleton |
| `corpse.gd` | one cosmetic Jolt body carrying a dying pawn (ragdoll-lite), freezes when settled |
| `limp.gd` | floppy limbs (gravity, joint cones, one-way knees/elbows, floor, impact kicks) |

### anim2 systems (pawn-level, every pawn gets them)
| System | Where | What |
|---|---|---|
| Squash & stretch | `Pawn._squash` | volume-preserving vertical scale of the whole skin, applied as the pose of the skeleton's **root bone** (bone 0, every pivot hangs under it: no node transform writes). Take-off stretch, airborne stretch with speed, landing squash, hit squash. `squash_k` per pawn (trooper 0.6 default, set higher for plush). |
| Wobble | `Pawn._wob` | sideways roll spring of the whole body: hits from the side, wake-ups |
| Hit-stop | `Pawn.hit_stop(t)`, `FighterToy.melee_arc` | the pose holds 40–90 ms on a melee hit (attacker and victim; the victim buzzes). Cosmetic, gameplay time keeps running. |
| Wake-up | `Pawn.wake_pop(delay)`, `Toy._update_awake` | possessed: anticipation squash → pop with a little hop → wobble, after the trooper's dive lands (0.3 s); ejected: slumps back. |
| Possession dive | `Trooper.dive_into(toy)` (called by `Match.possess`) | the soldier dives head first along an arc into the toy (arms forward, shrinking), then hides. Server side, clients see it through the snapshots. |
| End-of-match emotes | `Pawn.end_pose(won)`, `Match._end_poses()` | winners hop and sway, losers slump; the trooper pumps its rifle overhead or lets it hang, faces smile or frown (`Face.mood`). |
| Deaths | `Corpse`, `Limp`, `Toy._begin_death/_death_pose/_break_up`, `Trooper._begin_ragdoll` | see below |
| First-person toys | `ToyViewmodel`, `CameraRig._update_viewmodel`, `vm_spec()` per toy | see below |
| Faces | `Face.dazed`, `Face.mood` | knocked out: droopy lids, pupils circling in opposite directions; mood −1..+1 for brows/lids/mouth |
| Biped | `biped.gd` | planted feet align to the ground normal (ramps, book edges; NEAR only, from the touchdown rays), the ankle sits along the normal; forward lean and banking go through springs (a start throws the body forward, a stop rocks it back and settles, turns bank like a runner on a curve) |

**Deaths.** Troopers: one `Corpse` capsule is launched from the killing blow (`Pawn.hit_impulse`): a
rifle hit tips the soldier over its boot edge, a grenade sends it flying and tumbling; arms, legs and
head go limp on top (`Limp`), impacts make them flail, the rifle drops as its own physical piece
(`RigSkin.detach`). A body that settles standing up or on its head is tipped over; settled bodies
freeze and stop costing anything. Toys: **knock-out** (blast damage applied at once, eyes go dark and
dizzy, sparks, smoke) → **death throes** for `death_time()` → **break-up** (local fireball, charred
per-bone debris, burning wreck spot). Throes per toy: knight falls like a tree (sword and shield
clatter away, visor slams shut), doll twirls and swoons (hand to forehead; blaster and handbag fly),
teddy plops and flops (plush squash), robot / dino / cymbal monkey **run down** (march, chomp or clash
slower and slower, then tip over; the key springs out), ninja crumples, pirate loses hat, cutlass,
flintlock and parrot, tank's turret pops off like a jack-in-the-box, racer spins out and loses a wheel,
plane spirals in trailing smoke and breaks apart where it hits. Add one: override `death_time()`,
`_death_rig()` (extend `super`: box/center/capsule, lin/ang, `limbs` = [pivot, axis, limit, length,
freq, zeta, bend], `drops` = [pivot, velocity], `late` = start the corpse yourself with
`start_corpse()`), `_death_begin()`, `_death_pose(dt, t)` and `death_face()`.

**First person in toys.** `vm_spec()` returns `parts` ([pivot, side] roots whose whole subtree is shown:
forearms with hands and weapons, the teddy's bazooka, the dino's jaw, the tank's barrel, the plane's
prop disc), `anchor` (chest), `aim_w` (how much the arms follow the aim pitch vs the chest), `offset`
(camera-space shift that brings the hands into view), `inward` (per-side shift toward the centre) and
`mode` (`body`, or `world` = exactly where the parts are on the vehicle). `ToyViewmodel` renders the toy's
own skinned mesh (shared `Skin`, the toy's own materials) through a second **flat** Skeleton3D on the
viewmodel render layer: each shown bone copies the toy's posed bone (skeleton space), every other bone
stays collapsed. So every attack, recoil, reload and block the toy animates is what the driver sees.
Body mode: the toy's eye/aim frame is locked to the camera, scaled about the eye (`1.3 / anim_size`,
perspective-invariant: no wall clipping), with look sway. The racer has none on purpose (its front
wheels filled the bumper camera).

## 3. Per pawn

* **Trooper** — feet, knees, elbows, fists, blinking eyes, mouth. Walk (heel-toe, pendulum bob),
  run (flight phase, heel kick), sprint (rifle at port arms, big lean), strafe/backpedal (lower body
  turns toward the movement, spine counter-twists), crouch walk, turn-in-place steps, jump (tuck /
  split stride / reach for the floor), free-fall spread, landing dip, rifle low-ready ↔ shouldered
  aim, aim pitch split over spine/head/rifle, recoil, reload (magazine out with the left hand),
  grenade throw (wind-up behind the head with the grenade visible, release, follow-through), hit
  flinch by direction, toy-soldier topple death, parachute hang with steering pulls, idle breathing
  (faster after sprinting), weight shift and fidgets. First person: viewmodel with stride bob,
  look sway, recoil, reload, throw; subtle camera bob + landing dip (no roll); sprint FOV.
* **Tank** — travelling belt links, road wheels/sprockets/idlers/rollers, per-wheel suspension,
  sprung hull, barrel recoil + hull rock, whip antenna, headlight eyes.
* **Racer** — suspension with droop, axles, shocks, steering, spin, body squat/dive/roll/wheelie,
  windshield eyes with a visor lid.
* **Plane** — banking, control surfaces, gear retract, prop blur disc, canopy eyes.
* **Doll** — catwalk gait on heels, hip sway, arm swing, **Glam Blaster** (pink toy ray gun held in
  the right hand, aimed by arm IK, recoil, emitter rings pulse on every glitter bolt), double-jump
  flip, chambered high kick (Alt), **handbag swing** melee on Special (wind-up, whip, follow-through;
  the bag swings on its own pendulum), ponytail / skirt secondary motion, lashes and brows.
* **Teddy** — waddle with big hip roll, belly jiggle, ears, **Pillow Bazooka** riding the right
  shoulder (aims with the view, slides back on recoil, a fresh pillow pops into the muzzle as it
  reloads; arcing foam rounds with a soft splash), left-paw punches on Alt with wind-up → snap →
  overshoot (the blow lands at full extension), ground slam on Special with stretch/squash,
  stitched face with lids, brows and a roaring mouth.
* **Robot** — rigid-leg clockwork waddle (planted leg pivots, body rocks over it), stiff arm swing,
  arms point while lasering, dangling hover, visor shutters, springy antenna, ratcheting key.
* **Books** — see section 5.

## 4. How to add a new walking toy

A walking toy is a `WalkerToy` (movement, jumps, step-up, knockback) whose script lives in
`src/pawns/toys/<kind>.gd` and registers itself through `ToyRegistry` like the others. Use
`doll.gd` (two-bone legs, IK arm, pendulums, face) or `teddy.gd` (short legs, FK punches) as the
template.

**1. `_init()`** — gameplay numbers as usual, plus `anim_size` (rough height, for LOD).

**2. `_build()` — rig layout.** Build with `WalkerToy.pivot(parent, pos)` (empty pivot) and
`WalkerToy.limb(parent, pos, length, radius, mat)` (pivot + capsule hanging along −Y):
```
model
 └ _root            (identity; whole-body tricks: flips, death)
    └ _pelvis       (at hip height)               <- Biped moves/rotates it
       ├ thigh[L,R] (at ±hip_x, mesh hangs −Y)    <- Biped IK
       │  └ shin    (at (0, −thigh_len, 0))       <- Biped IK
       │     └ foot (at (0, −shin_len, 0), toe toward −Z)
       └ torso / body ── head ── eyes, lids, brows, mouth, ears...
                     └ arms (shoulder pivots; add elbow/hand pivots for IK)
```
Rules: limbs hang along local −Y, the character faces −Z; every moving part is its own pivot;
meshes need a `material_override` (use `body_material()` / `team_material()` / `eye_material()` /
`Mats.*`). Pivots with no geometry below them (muzzles, projectile origins) stay plain nodes.
The rig is skinned automatically after `_build()` — nothing to do. Pose the rest pose sensibly:
the room editor shows toys unanimated.

**3. Legs:** create `var _biped := Biped.new()` and, at the end of `_build()`:
```gdscript
_biped.setup(_pelvis, thighs, shins, feet)   # Array[Node3D] each, left first
_biped.ankle_height = 0.15                   # ankle above the floor with the foot flat
_biped.walk_speed = 3.6; _biped.run_speed = 7.0; _biped.sprint_speed = 9.0  # gait bands (units/s)
_biped.stance_width = 0.1                    # + wide waddle, − catwalk (feet in line)
# optional per-gait Vector3(walk, run, sprint): duty, contact, lift, bob, sway, hip_twist, hip_roll, lean
```
Legs need two segments (hip→knee→ankle). Stiff one-piece legs: write your own cycle like `robot.gd`.

**4. `_pose(dt)`** (render rate, every peer). Typical body:
```gdscript
func _pose(dt: float) -> void:
	if not alive: return
	_anim_t += dt
	var near := anim_lod == AnimLod.NEAR
	var xf := get_global_transform_interpolated()
	_biped.space = get_world_3d().direct_space_state if near else null   # ground rays at touchdown
	_biped.exclude = [get_rid()]
	_biped.update(xf * _root.transform, velocity, grounded(), dt)
	if _biped.step_event >= 0 and near: Sfx.play_at("step", _biped.foot_world(_biped.step_event), ...)
	var fl := _flinch.step(Vector3.ZERO, dt)              # hit flinch (WalkerToy._hit_react kicks it)
	var dip := landing_dip(dt)                             # landing compression
	_body.rotation = Vector3(-_biped.lean_fwd + fl.x, _biped.torso_yaw + fl.y, -_biped.lean_side + fl.z)
	# arms: FK swing with _biped.arm_swing(i), or IK with AnimMath.two_bone_mid + limb_basis
	# secondary: Pendulum.update(xf * model_xf(attach_pivot), dt)
	# face: _face.awake = awake; _face.update(dt, look_or_null)
```
Useful outputs: `_biped.moving`, `speed`, `run_w`, `sprint_w`, `phase`, `torso_yaw`, `lean_fwd`,
`lean_side`, `airborne`, `land_impact`, `arm_swing(i)`. Inputs: `crouch`, `extra_offset`, `air_spread`.

**5. Face** (`var _face := Face.new()`): `_face.setup(lids, pupils, brows, mouth)`. Lids are pivots
whose mesh hangs down from the pivot (closed at scale.y 1, open at `lid_open`); pupils move within
`pupil_range`; brows tilt/lift; mouth scales open. Each frame set `awake`, `focus` (attacking),
`hurt` (add on hits), `tired`, `talk`, then `update(dt, Vector2 gaze or null)`.

**6. Secondary motion:** `Pendulum.new().setup([seg1, seg2], freq, zeta)`; hanging parts keep
`gravity_w = 1`; upright springy parts (ears, antennas) use `gravity_w = 0`, `stiffness = 0`.

**7. Attacks:** put the wind-up in the animation and, for melee, delay the hit slightly so it lands
at full extension (see `teddy.gd` `PUNCH_WINDUP`). Clients can't see input edges: replay attacks
from the `fire`/`alt_fire` flags with a local cooldown, or publish a flag through `net_extra_bool()`
/ `net_extra()` (see doll bag swing, teddy slam, tank recoil).

**8. Hit reactions:** `WalkerToy._hit_react()` already kicks `_flinch`; override to add face hurt,
pendulum kicks, etc. (call `super`).

**9. Test:** add a `sc_anim_<kind>` scenario (see `sc_anim_walkers` in `src/dev/scenarios.gd`):
possess it in the studio map with `_possess()`, drive it with the RemoteController and capture
contact sheets with `_film()`; Read the PNGs.

Legacy: `WalkerToy.walk_cycle()` / `_walk_phase` / `_land_squash` (sine walk) still exist for old
scripts that pose in `_animate`; new toys should use `Biped` in `_pose`.

## 5. Books
(See `src/map/book_prop.gd`.) Shelf books, floor books and book stacks are `BookProp`s built by
`PropCatalog.make_book()` with a hinge frame (`setup_book(width, height, thickness, frame)`).
At rest they are the usual cheap static meshes (cover box + page block; same masses and hp as
before). When a book moves (speed or spin > 1.2) it swaps to a hinged rig: spine, two covers each
carrying half of the page block, and loose sheets (3, or 1 on Low). Every leaf is a 1-DOF hinge:
* gravity and inertia felt in the book's frame (g − a) plus centrifugal force from the book's spin
  about its centre — a spinning book flings its covers open;
* air drag on the leaf (sheets feel ~6× more than covers, plus noise ∝ airspeed: flutter);
* a loose binding spring, damping, hinge limits (covers up to ~190°, sheets kept between them);
* the floor (a ray under the book every 0.1 s; leaves are pushed back above it).
A book flips open in flight and lands open, closed or tented depending on how it hits the floor.
Once the body and all leaves are at rest it stops simulating; if it ended shut it swaps back to the
static mesh. Clients compute velocity/spin from the replicated (interpolated) transforms, so the
same thing happens everywhere with no extra traffic. Art decals added to the static book later
would not show on the flapping rig (it reuses the cover and page materials).

## 6. Verifying
`powershell -File tools/shot.ps1 -Scenario anim2 [-Extra "--part=deaths"]` is the anim2 showcase
(parts: `wake knight slope emote hits gaits fps deaths`, `--kind=<toy>` for `fps`); contact sheets land
in `shots/anim2/` (`deaths_<kind>`, `deaths_trooper_shot/blast`, `fps_<kind>`, `wake_<kind>`,
`knight_visor`, `knight_combo`, `hits_knight_teddy`, `gaits_start/stop`, `slope_bank`, `emote_*`).

`powershell -File tools/shot.ps1 -Scenario anim_trooper` (also `anim_fps`, `anim_tank`,
`anim_vehicles`, `anim_walkers` [`-Extra "--kind=doll"`], `anim_books`, `anim_perf`) writes contact
sheets to `shots/<scenario>/`. Online: `tools/nettest.ps1 -Scenario netanim -Port 24751` films remote
pawns on a client of a headless dedicated server (their animation must come from replicated state).

## 7. Known limits / next steps
* GDScript cost of NEAR bipeds (~0.15 ms each): for Switch consider a NEAR budget per frame, or
  moving `Biped` to C++ / using native `TwoBoneIK3D`.
* Planted feet ignore slopes (feet stay level); stepping onto props is handled by ground rays at
  touchdown only on NEAR pawns.
* Clients replay rapid-fire recoil from the fire flag with a local cadence (can be off by a shot).
* Books: the open rig doesn't collide with other props (leaves only respect the floor).
* Corpses are local per peer (a body may land in a slightly different spot on each machine), and
  clients have no killing impulse (`hit_impulse` is server-only), so their troopers just topple.
* Limp limbs only know the floor height under the body (no collision with furniture edges or other props).
* Toy viewmodel offsets are hand-tuned per toy for 72° FOV; a very different FOV would want new offsets.
* The possession dive is a server-side tween of the hidden trooper; on clients it plays through the
  20 Hz snapshots (position + rotation, no shrink).
* Wind-up toys' death throes and toy deaths delay the visual explosion by 1.2–3 s (the blast damage
  still happens at the knock-out, so gameplay is unchanged).
