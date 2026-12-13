class_name Pawn
extends CharacterBody3D
## Base for everything a participant can control: the Trooper and every toy.
## Subclasses override _build(), _simulate(delta) and _animate(delta).

signal health_changed(pawn: Pawn)
signal destroyed(pawn: Pawn, killer_id: int)
## A voice bark started on this pawn (src/core/barks.gd, docs/BARKS.md "Face hook"): event id, clip length in
## seconds, mouth envelope (one hex digit 0-f per 1/30 s). Emitted on every machine that plays it.
signal bark_started(event: String, clip_len: float, envelope: String)

@export var kind := "trooper"
@export var display_name := "Trooper"
@export var max_health := 100.0
@export var is_toy := false
## Camera: first-person eye position (local space).
@export var fps_anchor := Vector3(0, 1.55, 0)
## Camera: third-person orbit pivot (offset from origin, world-up) and distance.
@export var tps_pivot := Vector3(0, 2.0, 0)
@export var tps_distance := 4.5
@export var tps_shoulder := 0.0
@export var pitch_limits := Vector2(-1.35, 1.35)
## Toys: how close (from the toy's origin) a trooper must be to possess it.
@export var possess_radius := 3.0
@export var gravity := 26.0
## Realistic weight in kg (soldier 20 g, RC tank 4 kg): decides how hard it shoves physics props.
@export var body_mass := 0.02
## Bots: preferred fighting distance with this pawn (melee toys want to be close).
@export var bot_range := 18.0

var health := 100.0
var alive := true
var team := Teams.NONE
var participant: Participant = null     ## who controls it (null = idle / sleeping toy)
var occupant: Pawn = null               ## toys: the trooper sitting inside
var host_toy: Pawn = null               ## troopers: the toy we are inside
var net_id := 0
var input := InputState.new()
var spawner: Node = null
var last_attacker_id := -1
var invulnerable_time := 0.0
var model: Node3D                       ## visual root (built by _build)
var tint_color := Color(0.3, 0.78, 0.22)

## Animation: the baked skeleton (see RigSkin) and its level of detail.
var rig: RigSkin
var anim_lod := AnimLod.NEAR
var anim_size := 2.0                    ## rough size for LOD distance bands
var _pose_acc := 0.0
static var pose_usec := 0               ## profiling: total microseconds spent posing (all pawns)
static var pose_calls := 0
var hit_dir := Vector3.ZERO             ## last hit direction (local, for hit reactions)
var hit_impulse := Vector3.ZERO         ## world impulse of the last hit (death throws the body along it)
## Cartoon squash & stretch of the whole skinned body (0 = rigid). Volume-preserving vertical scale of
## the Skeleton3D about the feet: stretch on take-off and fast falls, squash on landings and big hits.
var squash_k := 0.6
var hitstop := 0.0                      ## seconds left of a melee hit-stop (pose frozen, body shakes)
var _sq := Spring.new(3.4, 0.32)
var _sq_ground := true
var _sq_vy := 0.0
var _sq_dirty := true
var _wake_t := 9.0                      ## toy waking up (possessed): squash, pop, wobble; < 0 = pending
var _wob := Spring.new(2.6, 0.18)       ## whole-body wobble (roll) after a wake-up or a big hit
## End-of-match emote: +1 cheer (hops), -1 defeated (slumped), 0 none. Set by end_pose().
var emote := 0
var emote_t := 0.0

var _flash_time := -1.0
var _flash_materials: Array[StandardMaterial3D] = []
var _local_hidden_for := -1             ## local index whose camera must not see us (FPS)
var _idle_input := InputState.new()
var bark_env := ""                      ## barks: envelope of the clip being spoken ("" = silent)
var bark_t0 := 0                        ## barks: msec when it started


func _ready() -> void:
	health = max_health
	collision_layer = Layers.PAWNS
	collision_mask = Layers.WORLD | Layers.PAWNS | Layers.PROPS
	add_to_group("pawns")
	if is_toy:
		add_to_group("toys")
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.4
	# a pawn is carried by what it stands on only when that is the house or another pawn (a drawer, the rising
	# bath water, a tank's deck), never by a physics prop: carried by a prop it pushes, a pawn feeds its own
	# motion back into the prop, and a toy landing on the rim of a crock shot it away at the speed limit
	platform_floor_layers = Layers.WORLD | Layers.PAWNS
	model = Node3D.new()
	model.name = "Model"
	add_child(model)
	var tb := Time.get_ticks_usec()
	_build()
	var tw := Time.get_ticks_usec()
	rig = RigSkin.bake(model, _rig_key())
	if "--rig-debug" in OS.get_cmdline_user_args():
		print("[rig] %s _build %.0f ms, bake %.0f ms" % [kind, (tw - tb) / 1000.0, (Time.get_ticks_usec() - tw) / 1000.0])
	if rig == null:
		MeshMerge.merge_per_pivot(model)
	_apply_tint()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and rig != null:
		RigSkin.release(rig.key) # last one of its kind: drop the kind's shared rig geometry


## Cache key for the baked rig geometry (override when one kind has several shapes).
func _rig_key() -> String:
	return kind


## Render frame: pose the rig (at a rate set by the camera distance), then push it to the skeleton.
func _process(delta: float) -> void:
	if rig == null or not is_visible_in_tree():
		return
	_pose_acc += delta
	if not alive:
		_dead_follow()
	if hitstop > 0.0:
		# hit-stop: the pose holds for a few frames (the impact reads), the body buzzes
		hitstop -= delta
		_pose_acc = 0.0
		_sq_dirty = true
		if rig.skeleton and anim_lod == AnimLod.NEAR:
			var j := anim_size * 0.012
			rig.skeleton.set_bone_pose(0, Transform3D(Basis.IDENTITY, Vector3(randf_range(-j, j), randf_range(-j, j) * 0.5, randf_range(-j, j))))
		return
	var lvl := AnimLod.level(global_position, anim_size, self)
	if _pose_acc < AnimLod.interval(lvl):
		return
	var dt := minf(_pose_acc, 0.1)
	_pose_acc = 0.0
	anim_lod = lvl
	var t0 := Time.get_ticks_usec()
	if alive:
		_pose(dt)
	else:
		_pose_dead(dt)
	_squash(dt)
	rig.sync()
	pose_usec += Time.get_ticks_usec() - t0
	pose_calls += 1


## Squash & stretch of the skeleton (see squash_k). Runs on every peer from replicated state.
func _squash(dt: float) -> void:
	if rig.skeleton == null:
		return
	var s := 1.0
	if squash_k > 0.0:
		var g := grounded() if alive else true
		var vy := velocity.y if alive else 0.0
		if g and not _sq_ground:
			_sq.kick(-clampf(-_sq_vy * 0.35, 1.5, 9.0) * squash_k)       # landing squash
		elif not g and _sq_ground and vy > 3.0:
			_sq.kick(clampf(vy * 0.45, 0.0, 6.0) * squash_k)            # take-off stretch
		_sq_ground = g
		_sq_vy = vy
		var air := 0.0 if g else clampf(absf(vy) * 0.005, 0.0, 0.09) * squash_k
		s = clampf(1.0 + _sq.step(air, dt), 0.62, 1.4)
	var w := 1.0 / sqrt(s)
	var b := Basis.from_scale(Vector3(w, s, w))
	var lift := 0.0
	# waking up: anticipation squash -> pop up with a little hop -> wobble (cartoon "boing")
	if _wake_t < 1.2:
		var was := _wake_t
		_wake_t += dt
		if was < 0.0 and _wake_t >= 0.0:
			_sq.kick(-6.0)
		if was < 0.13 and _wake_t >= 0.13:
			_sq.kick(10.0)
			_wob.kick(4.0 if randf() < 0.5 else -4.0)
		if _wake_t > 0.13 and _wake_t < 0.5:
			lift = sin((_wake_t - 0.13) / 0.37 * PI) * anim_size * 0.05
	# end of match: cheering hops / defeated slump
	if emote != 0 and alive:
		emote_t += dt
		if emote > 0:
			var hop := absf(sin(emote_t * 5.2))
			lift += hop * anim_size * 0.05
			if hop < 0.15 and _sq.x > -0.05:
				_sq.kick(-1.5)
			b = Basis(Vector3.BACK, sin(emote_t * 2.6) * 0.08) * b
		else:
			b = Basis(Vector3.RIGHT, -0.12 * AnimMath.smooth01(emote_t)) * Basis.from_scale(Vector3(1.03, 0.94, 1.03)) * b
	var wob := _wob.step(0.0, dt)
	if absf(wob) > 0.001:
		b = Basis(Vector3.BACK, wob * 0.12) * b
	# the deformation rides on the skeleton's root bone (every pivot hangs under it): no node transform
	# changes, it is uploaded with the rest of the pose; at rest the root stays exactly identity
	var rest := absf(s - 1.0) < 0.002 and lift == 0.0 and absf(wob) <= 0.001 and (emote == 0 or not alive)
	if rest:
		if _sq_dirty:
			_sq_dirty = false
			rig.skeleton.set_bone_pose(0, Transform3D.IDENTITY)
		return
	_sq_dirty = true
	rig.skeleton.set_bone_pose(0, Transform3D(b, Vector3(0.0, lift, 0.0)))


## A toy wakes up (possessed): plays after `delay` seconds (the trooper's dive lands first).
func wake_pop(delay := 0.0) -> void:
	_wake_t = -delay


## End of the match: cheer (won) or slump (lost). Cosmetic, every peer.
func end_pose(won: bool) -> void:
	emote = 1 if won else -1
	emote_t = 0.0


## Kick the squash spring (negative = squash). Hits, slams, wake-ups.
func squash_kick(v: float) -> void:
	_sq.kick(v * maxf(squash_k, 0.3))


## Whole-body reaction to a hit (on top of each pawn's own flinch): a squash and a sideways wobble.
func hit_squash(amount: float, dir: Vector3) -> void:
	var k := clampf(amount / maxf(max_health, 1.0) * 6.0, 0.0, 1.0)
	if k < 0.05:
		return
	_sq.kick(-4.0 * k * maxf(squash_k, 0.3))
	_wob.kick(clampf(dir.x * 6.0 * k + randf_range(-1.0, 1.0) * k, -4.0, 4.0))


## Freeze the pose for `t` seconds (melee impact). Cosmetic only.
func hit_stop(t: float) -> void:
	hitstop = maxf(hitstop, t)


func _physics_process(delta: float) -> void:
	if invulnerable_time > 0.0:
		invulnerable_time -= delta
	if _flash_time > -0.06:
		var was := _flash_time > 0.0
		_flash_time -= delta
		if was:
			_update_flash()
	if not alive:
		return
	if Game.is_authority():
		if participant and participant.controller:
			participant.controller.fill_input(self, input, delta)
		else:
			_idle_input.aim_yaw = input.aim_yaw
			_idle_input.aim_pitch = 0.0
			input.copy_from(_idle_input)
		if input.possess and Game.match_node:
			var p := participant
			Game.match_node.request_possess_toggle(self)
			if p and p.pawn != self:
				# control moved to another pawn this tick (we may already be out of the physics space)
				input.clear_edges()
				return
		if not _resting():
			var was := global_position
			_simulate(delta)
			_track_rest(was)
		input.clear_edges()
	elif predicted:
		# blend in the outstanding correction (no snap unless it is large)
		if _pred_fix.length() > 6.0:
			global_position += _pred_fix
			_pred_fix = Vector3.ZERO
		elif _pred_fix.length_squared() > 0.0:
			var d := _pred_fix * (1.0 - exp(-12.0 * delta))
			global_position += d
			_pred_fix -= d
	else:
		_net_smooth(delta)
		# our own pawn on a client: use the local aim for zero-latency animation
		if participant and participant.is_local_human() and participant.controller:
			input.aim_yaw = participant.controller.aim_yaw
			input.aim_pitch = participant.controller.aim_pitch
	_animate(delta)


# --- idle toys at rest (perf) -------------------------------------------------
# A toy nobody rides, standing still on the floor, only needs its settle step (gravity +
# move_and_slide) a few times per second: 22 sleeping toys were ~40 % of the physics tick. Damage
# wakes it at once; a knock-back or a vanishing floor is picked up within REST_EVERY ticks.

const REST_AFTER := 30                  ## ticks at rest before throttling (0.5 s)
const REST_EVERY := 4                   ## then simulate one tick in 4 (15 Hz), staggered
var _rest_n := 0
var _rest_floor: KinematicCollision3D


func _resting() -> bool:
	if _rest_n < REST_AFTER or participant != null or not is_toy:
		return false
	if (Engine.get_physics_frames() + net_id) % REST_EVERY != 0:
		return true
	# the check tick: still standing on something that holds still? Then there is nothing to simulate.
	# (A full step sets the body's transform again, unchanged, and the physics engine takes that as activity:
	# a prop touching a resting toy, and the whole pile behind that prop, could never fall asleep: piles of
	# 170 books stayed awake for good.)
	if _rest_floor == null:
		_rest_floor = KinematicCollision3D.new()
	if test_move(global_transform, Vector3(0, -0.08, 0), _rest_floor):
		if _rest_floor.get_collider() is AnimatableBody3D:
			return false   # on a moving part (a drawer, a lid, the bath water): one real step, it may carry us
		if _rest_floor.get_collider_velocity().length_squared() < 0.0004:
			return true
	_rest_n = 0   # the floor left, or it moves: simulate again
	return false


func _track_rest(was: Vector3) -> void:
	if participant == null and is_toy and alive and is_on_floor() and global_position.distance_squared_to(was) < 1.0e-6 \
			and velocity.x * velocity.x + velocity.z * velocity.z < 1.0e-4:
		_rest_n += 1
	else:
		_rest_n = 0


# --- virtuals ---------------------------------------------------------------

func _build() -> void:
	pass


func _simulate(_delta: float) -> void:
	pass


func _animate(_delta: float) -> void:
	pass


## Pose the rig pivots (render rate, LOD-gated). Runs on every peer from replicated state.
func _pose(_dt: float) -> void:
	pass


## Render rate while dead (death animation). Default: _pose (the trooper animates its own death).
func _pose_dead(dt: float) -> void:
	_pose(dt)


## Every render frame while dead, before the LOD gate: follow a Corpse body if there is one.
func _dead_follow() -> void:
	pass


## Visual flinch: amount in hit points, dir = local direction the hit came FROM (zero if unknown).
func _hit_react(_amount: float, _dir: Vector3) -> void:
	pass


## Called when a participant takes control / leaves (participant may be null).
func _on_control_changed() -> void:
	pass


func _on_damaged(_amount: float, _hit_point: Vector3, _impulse: Vector3) -> void:
	pass


func _on_destroyed() -> void:
	pass


# --- aiming -----------------------------------------------------------------

## Where the controller's view ray starts (matches what the local camera shows).
func view_origin() -> Vector3:
	if input.fps_view:
		return global_transform * fps_anchor
	var pivot := global_position + tps_pivot
	var b := Basis.from_euler(Vector3(input.aim_pitch, input.aim_yaw, 0.0))
	return pivot + b * Vector3(tps_shoulder, 0.0, 0.0)


## The world point under the crosshair (first hit along the view ray, or far away).
func aim_target(max_range := 400.0) -> Vector3:
	var from := view_origin()
	var dir := input.aim_dir()
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * max_range, Layers.SOLID | Layers.PAWNS, _exclude_rids())
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return from + dir * max_range
	return hit.position


func _exclude_rids() -> Array[RID]:
	var rids: Array[RID] = [get_rid()]
	if occupant:
		rids.append(occupant.get_rid())
	return rids


# --- damage -----------------------------------------------------------------

func take_damage(amount: float, attacker_id: int, hit_point := Vector3.ZERO, impulse := Vector3.ZERO) -> void:
	if not alive or amount <= 0.0:
		return
	if not Game.is_authority():
		return
	if invulnerable_time > 0.0:
		return
	health = maxf(health - amount, 0.0)
	_rest_n = 0
	if attacker_id >= 0:
		last_attacker_id = attacker_id
	if _flash_time <= -0.06:
		_flash_time = 0.07 # brief pulse; rate-limited so constant fire doesn't keep it white
	_on_damaged(amount, hit_point, impulse)
	var from := Vector3.ZERO
	if impulse.length_squared() > 0.0001:
		from = -impulse.normalized()
	elif hit_point != Vector3.ZERO:
		from = (hit_point - global_position).normalized()
	hit_dir = global_basis.inverse() * from if from != Vector3.ZERO else Vector3.ZERO
	hit_impulse = impulse
	_hit_react(amount, hit_dir)
	hit_squash(amount, hit_dir)
	health_changed.emit(self)
	if Game.match_node:
		Game.match_node.on_pawn_damaged(self, amount, attacker_id)
	if health <= 0.0:
		destroy(attacker_id)


func heal(amount: float) -> void:
	if not alive:
		return
	health = minf(health + amount, max_health)
	health_changed.emit(self)


func apply_knockback(v: Vector3) -> void:
	velocity += v


static var deaths_seen := 0   ## dev: pawns that died here (online checks: clients see deaths via snapshots)


func destroy(killer_id: int = -1) -> void:
	if not alive:
		return
	if Game.match_node:
		Game.match_node.on_pawn_dying(self, killer_id)   # (barks: death, the killer's kill / streak)
	alive = false
	deaths_seen += 1
	_on_destroyed()
	destroyed.emit(self, killer_id)


# --- control ----------------------------------------------------------------

func set_participant(p: Participant) -> void:
	participant = p
	team = p.team if p else Teams.NONE
	if p:
		tint_color = p.color
		if p.controller:
			input.aim_yaw = p.controller.aim_yaw
			input.aim_pitch = p.controller.aim_pitch
	_apply_tint()
	_on_control_changed()


## Override to recolour team parts.
func _apply_tint() -> void:
	pass


## Hide this pawn from one local camera (first-person view), -1 = visible to all.
func set_hidden_for_local(local_index: int) -> void:
	if _local_hidden_for == local_index:
		return
	_local_hidden_for = local_index
	var layer := Layers.VIS_DEFAULT if local_index < 0 else Layers.vis_self(local_index)
	_set_layers_recursive(model, layer)


func _set_layers_recursive(n: Node, layer: int) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = layer
	for c in n.get_children():
		_set_layers_recursive(c, layer)


# --- hit flash ----------------------------------------------------------------

## Register materials that should flash white when hit.
## Emission stays enabled (energy 0 when idle): toggling emission_enabled switches the material to
## another shader variant, which the engine compiled and freed again on every hit (perf).
func register_flash_material(m: StandardMaterial3D) -> void:
	m.emission_enabled = true
	m.emission = Color(1.0, 0.95, 0.85)
	m.emission_energy_multiplier = 0.0
	_flash_materials.append(m)


func _update_flash() -> void:
	var e := 0.0
	if _flash_time > 0.0:
		e = 0.55
	for m in _flash_materials:
		m.emission = Color(1.0, 0.95, 0.85)
		m.emission_energy_multiplier = e


# --- networking -------------------------------------------------------------------

const KINDS := ["trooper", "tank", "plane", "racer", "doll", "teddy", "robot", "dino", "knight", "monkey", "ninja", "pirate"]
const NF_ALIVE := 1
const NF_VISIBLE := 2
const NF_FLOOR := 4
const NF_FIRE := 8
const NF_ALT := 16
const NF_EXTRA_BOOL := 32
const NF_CROUCH := 64

var _net_has := false
var _net_pos := Vector3.ZERO
## Client-side prediction (Net): this pawn is our own and moves locally from our input; snapshots correct it.
var predicted := false
var _pred_hist := {}               ## input sequence -> predicted position right after that input
var _pred_fix := Vector3.ZERO      ## correction still to blend in
static var pred_stats := {"n": 0, "sum": 0.0, "max": 0.0, "snaps": 0}
var _net_quat := Quaternion.IDENTITY
var _net_vel := Vector3.ZERO
var _net_floor := true
var owner_pid := -1           ## client side: participant id controlling this pawn (-1 none)


## Is the pawn standing on something? (works on clients, where physics does not run)
func grounded() -> bool:
	if Game.is_authority():
		return is_on_floor()
	return _net_floor


## Per-pawn extra state (e.g. turret yaw). Override both.
func net_extra() -> Vector2:
	return Vector2.ZERO


func apply_net_extra(_v: Vector2, _b: bool) -> void:
	pass


func net_extra_bool() -> bool:
	return false


## Server: one row of the snapshot.
func net_pack(out: PackedFloat32Array) -> void:
	var q := global_basis.get_rotation_quaternion()
	var flags := 0
	if alive: flags |= NF_ALIVE
	if visible: flags |= NF_VISIBLE
	if is_on_floor(): flags |= NF_FLOOR
	if input.fire: flags |= NF_FIRE
	if input.alt_fire: flags |= NF_ALT
	if net_extra_bool(): flags |= NF_EXTRA_BOOL
	if input.crouch: flags |= NF_CROUCH
	var ex := net_extra()
	out.append_array([float(net_id), float(KINDS.find(kind)), float(participant.id if participant else -1),
		global_position.x, global_position.y, global_position.z, q.x, q.y, q.z, q.w,
		velocity.x, velocity.y, velocity.z, health, float(flags), input.aim_yaw, input.aim_pitch, ex.x, ex.y])

const NET_STRIDE := 19


## Client: apply one snapshot row (already matched to this pawn by net id).
func net_apply(a: PackedFloat32Array, i: int) -> void:
	_net_pos = Vector3(a[i + 3], a[i + 4], a[i + 5])
	_net_quat = Quaternion(a[i + 6], a[i + 7], a[i + 8], a[i + 9]).normalized()
	_net_vel = Vector3(a[i + 10], a[i + 11], a[i + 12])
	var old_health := health
	health = a[i + 13]
	if health < old_health - 0.5:
		_flash_time = 0.07
		_update_flash()
	var flags := int(a[i + 14])
	_net_floor = flags & NF_FLOOR != 0
	visible = flags & NF_VISIBLE != 0
	input.fire = flags & NF_FIRE != 0
	input.alt_fire = flags & NF_ALT != 0
	input.crouch = flags & NF_CROUCH != 0
	input.aim_yaw = a[i + 15]
	input.aim_pitch = a[i + 16]
	if predicted and _net_has:
		_reconcile()
	else:
		velocity = _net_vel
	apply_net_extra(Vector2(a[i + 17], a[i + 18]), flags & NF_EXTRA_BOOL != 0)
	if not _net_has:
		_net_has = true
		global_position = _net_pos
		global_basis = Basis(_net_quat)
		reset_physics_interpolation()
	if flags & NF_ALIVE == 0 and alive:
		destroy(-1)


## Only kinds with a side-effect-free movement step predict (Trooper._move). Toys follow the snapshots.
func can_predict() -> bool:
	return false


## Client: one predicted movement step with our own input (sequence seq), same code as the server's.
func predict_step(_inp: InputState, _seq: int, _delta: float) -> void:
	pass


## Client: the server's position for the last input it applied (Net.last_ack) against where we predicted
## we'd be after that input; the difference is blended in, and later predictions shift with it.
func _reconcile() -> void:
	var ack: int = Net.last_ack
	if not _pred_hist.has(ack):
		return
	var err: Vector3 = _net_pos - (_pred_hist[ack] as Vector3)
	pred_stats.snaps = int(pred_stats.snaps) + 1
	for s in _pred_hist.keys():
		if int(s) < ack:
			_pred_hist.erase(s)
		else:
			_pred_hist[s] = (_pred_hist[s] as Vector3) + err
	var e := err.length()
	if e > 0.05:
		_pred_fix += err
		pred_stats.n = int(pred_stats.n) + 1
		pred_stats.sum = float(pred_stats.sum) + e
		pred_stats.max = maxf(float(pred_stats.max), e)


## Client: glide toward the latest snapshot (extrapolating with velocity between packets).
func _net_smooth(delta: float) -> void:
	if not _net_has or not alive:
		return
	_net_pos += _net_vel * delta
	var err := _net_pos - global_position
	if err.length() > 12.0:
		global_position = _net_pos
	else:
		global_position += err * (1.0 - exp(-14.0 * delta))
	global_basis = Basis(global_basis.get_rotation_quaternion().slerp(_net_quat, 1.0 - exp(-16.0 * delta)))


# --- movement helpers ---------------------------------------------------------

const PUSH_GAIN := 1.3             ## a shoved prop leaves a little faster than its momentum share: it gets ahead of us
const PUSH_TRACTION := 2.0         ## we can move what resists less than this x our own weight (PhysicsProp.push_resist)
const PUSH_MIN := 0.4              ## units/s: a push weaker than this does nothing (and does not wake the prop)


## Call after move_and_slide(): shove physics props we ran into, by momentum transfer (docs/PHYSICS.md).
## A 4 kg tank pushes a 2.6 kg block along and cannot move the 14 kg toy chest; a 20 g soldier rolls a beach
## ball slowly and cannot budge a book. Only from the side: what we stand on is not pushed into the floor.
func push_props() -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var prop := c.get_collider() as PhysicsProp
		if prop == null or prop.freeze:
			continue
		var n := -c.get_normal()
		if absf(n.y) > 0.6:
			continue   # standing on it, or it lies on our head
		var v_in := velocity.dot(n)
		if v_in < 0.3 or prop.push_resist > body_mass * PUSH_TRACTION:
			continue
		var target := v_in * body_mass / (body_mass + prop.mass) * PUSH_GAIN
		if target >= PUSH_MIN:
			prop.shove(n, target, c.get_position())


## Jumps the pawn to a new place (spawns, respawns, checkpoints, steps up a ledge). A pawn is a kinematic
## body: the physics engine turns a plain transform change into ONE tick of travel at distance / tick, and
## every prop it touches as it leaves is hit at that speed (props fired across the room at the engine's
## speed limit by a respawn). For the jump the body is static: it is simply somewhere else.
func teleport_to(xf: Transform3D) -> void:
	if is_inside_tree():
		var rid := get_rid()
		PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
		PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_KINEMATIC)
	global_transform = xf
	_rest_n = 0   # (a resting toy simulates again: it has to land where it was put)


## Call right after move_and_slide(): climbs small ledges (rug edges, thin books, door sills)
## in the direction we wanted to move. Godot's CharacterBody3D cannot do this on its own.
func try_step_up(wish_h: Vector3, delta: float, step_height := 0.75) -> bool:
	if wish_h.length() < 0.5 or not is_on_wall() or not is_on_floor():
		return false
	var xf := global_transform
	var up := Vector3.UP * step_height
	if test_move(xf, up):
		return false
	var xf_up := xf.translated(up)
	var fwd := wish_h.normalized() * maxf(wish_h.length() * delta, 0.3)
	if test_move(xf_up, fwd):
		return false
	var xf_fwd := xf_up.translated(fwd)
	var col := KinematicCollision3D.new()
	if not test_move(xf_fwd, -up - Vector3(0, 0.1, 0), col):
		return false
	if col.get_normal().y < cos(floor_max_angle):
		return false
	teleport_to(Transform3D(global_basis, xf_fwd.origin + col.get_travel()))   # (a jump, not a sweep: see teleport_to)
	velocity.y = 0.0
	return true


# --- helpers ----------------------------------------------------------------

## Yaw that makes -Z face along `dir` (XZ plane).
static func yaw_of(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


func health_ratio() -> float:
	return clampf(health / max_health, 0.0, 1.0)


## Barks: how open the mouth is right now, 0..1, from the spoken clip's envelope (0 when silent).
func speaking_level() -> float:
	if bark_env == "":
		return 0.0
	var i := int((Time.get_ticks_msec() - bark_t0) * 0.03)
	if i < 0 or i >= bark_env.length():
		return 0.0
	return float(bark_env.unicode_at(i) - (48 if bark_env.unicode_at(i) < 97 else 87)) / 15.0
