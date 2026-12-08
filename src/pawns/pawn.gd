class_name Pawn
extends CharacterBody3D
## Base for everything a participant can control: the Trooper and every toy.
## Subclasses override _build(), _simulate(delta) and _animate(delta).

signal health_changed(pawn: Pawn)
signal destroyed(pawn: Pawn, killer_id: int)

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

var _flash_time := -1.0
var _flash_materials: Array[StandardMaterial3D] = []
var _local_hidden_for := -1             ## local index whose camera must not see us (FPS)
var _idle_input := InputState.new()


func _ready() -> void:
	health = max_health
	collision_layer = Layers.PAWNS
	collision_mask = Layers.WORLD | Layers.PAWNS | Layers.PROPS
	add_to_group("pawns")
	if is_toy:
		add_to_group("toys")
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.4
	model = Node3D.new()
	model.name = "Model"
	add_child(model)
	_build()
	rig = RigSkin.bake(model, _rig_key())
	if rig == null:
		MeshMerge.merge_per_pivot(model)
	_apply_tint()


## Cache key for the baked rig geometry (override when one kind has several shapes).
func _rig_key() -> String:
	return kind


## Render frame: pose the rig (at a rate set by the camera distance), then push it to the skeleton.
func _process(delta: float) -> void:
	if rig == null or not is_visible_in_tree():
		return
	_pose_acc += delta
	var lvl := AnimLod.level(global_position, anim_size, self)
	if _pose_acc < AnimLod.interval(lvl):
		return
	var dt := minf(_pose_acc, 0.1)
	_pose_acc = 0.0
	anim_lod = lvl
	var t0 := Time.get_ticks_usec()
	_pose(dt)
	rig.sync()
	pose_usec += Time.get_ticks_usec() - t0
	pose_calls += 1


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


func _resting() -> bool:
	if _rest_n < REST_AFTER or participant != null or not is_toy:
		return false
	return (Engine.get_physics_frames() + net_id) % REST_EVERY != 0


func _track_rest(was: Vector3) -> void:
	if participant == null and is_toy and alive and is_on_floor() and global_position.distance_squared_to(was) < 1.0e-6 			and velocity.x * velocity.x + velocity.z * velocity.z < 1.0e-4:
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
	_hit_react(amount, hit_dir)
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


func destroy(killer_id: int = -1) -> void:
	if not alive:
		return
	alive = false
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
	velocity = _net_vel
	apply_net_extra(Vector2(a[i + 17], a[i + 18]), flags & NF_EXTRA_BOOL != 0)
	if not _net_has:
		_net_has = true
		global_position = _net_pos
		global_basis = Basis(_net_quat)
		reset_physics_interpolation()
	if flags & NF_ALIVE == 0 and alive:
		destroy(-1)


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

## Call after move_and_slide(): shove physics props we drove into, by momentum transfer.
## A 4 kg tank pushes a 2.6 kg block along; a 20 g soldier can't budge a 2 kg book.
func push_props() -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var prop := c.get_collider() as PhysicsProp
		if prop == null or prop.freeze:
			continue
		var n := -c.get_normal()
		var v_in := velocity.dot(n)
		if v_in < 0.3:
			continue
		var target := v_in * body_mass / (body_mass + prop.mass) * 1.6
		var dv := target - prop.linear_velocity.dot(n)
		if dv > 0.0:
			prop.sleeping = false
			prop.apply_impulse(n * dv * prop.mass, c.get_position() - prop.global_position)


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
	global_position = xf_fwd.origin + col.get_travel()
	velocity.y = 0.0
	return true


# --- helpers ----------------------------------------------------------------

## Yaw that makes -Z face along `dir` (XZ plane).
static func yaw_of(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


func health_ratio() -> float:
	return clampf(health / max_health, 0.0, 1.0)
