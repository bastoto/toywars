class_name Trooper
extends Pawn
## The little plastic army soldier. Everyone's base form; can possess toys.
## Animation: articulated rig (pelvis, legs with feet, spine, head with blinking eyes, two-bone arms
## holding the rifle by IK) baked into one skinned mesh. Locomotion by Biped (distance-matched
## walk/run/sprint with planted feet), layered with aim, recoil, throw, reload, hit and idle motion.

const WALK_SPEED := 7.5
const SPRINT_SPEED := 11.0
const CROUCH_SPEED := 4.2
const JUMP_VEL := 9.5
const ACCEL_GROUND := 70.0
const ACCEL_AIR := 16.0
const MAG_SIZE := 30
const FIRE_INTERVAL := 0.11
const RELOAD_TIME := 1.5
const DAMAGE := 9.0
const GRENADE_COOLDOWN := 5.0
const THROW_TIME := 0.55
const THROW_RELEASE := 0.15                      ## seconds from the press to the grenade leaving the hand

var ammo := MAG_SIZE
var reload_left := 0.0
var fire_cd := 0.0
var grenade_cd := 0.0

var _mat: StandardMaterial3D
# rig
var _root: Node3D
var _pelvis: Node3D
var _torso: Node3D
var _head: Node3D
var _gun: Node3D
var _mag: Node3D
var _muzzle: Node3D
var _thighs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _uarms: Array[Node3D] = []
var _farms: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _lids: Array[Node3D] = []
var _eyes: Array[Node3D] = []
var _mouth: Node3D
var _biped := Biped.new()
var _face := Face.new()

const SHOULDER := Vector3(0.255, 0.43, 0.0)      ## torso space (x mirrored for the left arm)
const ARM_A := 0.29
const ARM_B := 0.27
const GRIP := Vector3(0.0, -0.075, -0.255)       ## gun space: right wrist target
const FORE := Vector3(0.0, -0.035, -0.47)        ## gun space: left wrist target (handguard)
const MUZZLE := Vector3(0.0, 0.012, -1.16)
const TORSO_Y := 0.07                            ## torso pivot above the pelvis

# animation state
var _t := 0.0
var _aim_w := Spring.new(5.0, 0.9, 1.0)          ## 0 = low ready, 1 = shouldered aim
var _port_w := Spring.new(3.5, 0.85, 0.0)        ## sprint "port arms"
var _crouch_w := Spring.new(4.0, 0.9, 0.0)
var _chute_w := Spring.new(2.5, 0.8, 0.0)
var _freefall_w := Spring.new(2.0, 0.8, 0.0)
var _recoil := Spring3.new(9.0, 0.38)            ## x = pitch kick, z = push back
var _hit := Spring3.new(5.0, 0.35)               ## upper body flinch (x pitch, y yaw, z roll)
var _land_dip := Spring.new(4.5, 0.45)               ## landing dip for the upper body
var _sway := Spring3.new(2.2, 0.55)              ## gun inertia (lags body motion)
var _last_shot := 10.0
var _shots_pending := 0
var _client_fire_t := 0.0
var _throw_t := 10.0                             ## time since the throw started
var _throw_spawn := 0.0
var _nade: Node3D
var _reload_vis := 0.0                           ## visual reload clock (0 = not reloading)
var _was_reloading := false
var _exertion := 0.0
var _breath := 0.0
var _fidget := -1
var _fidget_t := 0.0
var _next_fidget := 6.0
var _calm_t := 0.0
var _last_aim := Vector2.ZERO
var _was_grounded := true
var _dead_t := -1.0
var _dead_dir := 1.0
var _dead_ang := 0.0
var _dead_vel := 1.2
var _dead_bounces := 0
var _look_yaw := 0.0
var _prev_vel := Vector3.ZERO
var _net_throw := false
var _net_reload := false
var _vm_kick := 0.0                              ## read by the first-person viewmodel
var _emote_w := Spring.new(2.5, 0.7, 0.0)


func _init() -> void:
	kind = "trooper"
	display_name = "Trooper"
	max_health = 100.0
	is_toy = false
	body_mass = 0.02
	fps_anchor = Vector3(0, 1.58, -0.12)
	tps_pivot = Vector3(0, 2.05, 0)
	tps_distance = 4.2
	tps_shoulder = 0.55
	pitch_limits = Vector2(-1.35, 1.4)
	anim_size = 2.0


func _ready() -> void:
	super._ready()
	wake_pop(0.05) # (re)spawn: squash, pop up, wobble


# --- model ---------------------------------------------------------------------------------

func _build() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)

	_mat = Mats.plastic(tint_color, 0.48, true)
	_mat.clearcoat = 0.15
	Mats.soft_plastic(_mat, tint_color) # waxy polyethylene army-man look
	register_flash_material(_mat)
	var m := _mat
	var dark := Mats.plastic(Color(0.05, 0.07, 0.05), 0.3)

	_root = _pivot(model, Vector3.ZERO)
	_pelvis = _pivot(_root, Vector3(0, 0.92, 0))
	MeshGen.rbox(Vector3(0.34, 0.19, 0.23), 0.07, m, Vector3(0, -0.01, 0), _pelvis)
	for side in [-1.0, 1.0]:
		var thigh := _pivot(_pelvis, Vector3(0.105 * side, -0.04, 0))
		MeshGen.capsule(0.092, 0.52, m, Vector3(0, -0.2, 0), thigh)
		var shin := _pivot(thigh, Vector3(0, -0.42, 0))
		MeshGen.sphere(0.088, m, Vector3(0, 0.0, -0.012), shin, 12) # knee
		MeshGen.capsule(0.08, 0.46, m, Vector3(0, -0.19, 0), shin)
		var foot := _pivot(shin, Vector3(0, -0.4, 0))
		MeshGen.cylinder(0.088, 0.13, m, Vector3(0, 0.035, 0.0), foot, 0.082, 12) # boot cuff
		MeshGen.rbox(Vector3(0.145, 0.1, 0.27), 0.045, m, Vector3(0, -0.015, -0.062), foot) # boot
		MeshGen.rbox(Vector3(0.15, 0.035, 0.28), 0.015, m, Vector3(0, -0.058, -0.062), foot) # sole
		_thighs.append(thigh)
		_shins.append(shin)
		_feet.append(foot)

	_torso = _pivot(_pelvis, Vector3(0, TORSO_Y, 0))
	MeshGen.rbox(Vector3(0.42, 0.48, 0.25), 0.1, m, Vector3(0, 0.26, 0), _torso)
	MeshGen.rbox(Vector3(0.45, 0.07, 0.28), 0.03, m, Vector3(0, 0.045, 0), _torso) # belt
	MeshGen.rbox(Vector3(0.06, 0.06, 0.03), 0.01, m, Vector3(0, 0.045, -0.145), _torso) # buckle
	for side in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(0.1, 0.09, 0.06), 0.02, m, Vector3(0.135 * side, 0.065, -0.16), _torso) # pouches
		MeshGen.rbox(Vector3(0.1, 0.08, 0.03), 0.015, m, Vector3(0.1 * side, 0.33, -0.13), _torso) # chest pockets
		MeshGen.rbox(Vector3(0.05, 0.36, 0.03), 0.015, m, Vector3(0.12 * side, 0.27, 0.135), _torso) # straps
	MeshGen.rbox(Vector3(0.32, 0.3, 0.14), 0.06, m, Vector3(0, 0.29, 0.19), _torso) # backpack
	MeshGen.cylinder(0.06, 0.36, m, Vector3(0, 0.47, 0.2), _torso, -1.0, 10).rotation.z = PI * 0.5 # bedroll
	MeshGen.cylinder(0.06, 0.15, m, Vector3(0.21, 0.07, 0.12), _torso, -1.0, 10) # canteen

	_head = _pivot(_torso, Vector3(0, 0.5, 0))
	MeshGen.cylinder(0.062, 0.12, m, Vector3(0, 0.04, 0), _head, -1.0, 10) # neck
	MeshGen.sphere(0.135, m, Vector3(0, 0.15, 0.0), _head, 16).scale = Vector3(0.95, 1.05, 1.0)
	MeshGen.rbox(Vector3(0.13, 0.08, 0.08), 0.035, m, Vector3(0, 0.075, -0.07), _head) # jaw
	MeshGen.sphere(0.024, m, Vector3(0, 0.138, -0.136), _head, 8) # nose
	for side in [-1.0, 1.0]:
		MeshGen.sphere(0.032, m, Vector3(0.13 * side, 0.15, 0.0), _head, 8).scale = Vector3(0.5, 1.0, 0.8) # ears
		var eye := _pivot(_head, Vector3(0.047 * side, 0.163, -0.122))
		MeshGen.sphere(0.02, dark, Vector3.ZERO, eye, 8).scale = Vector3(1.0, 1.25, 0.55)
		_eyes.append(eye)
		var lid := _pivot(_head, Vector3(0.047 * side, 0.19, -0.117))
		MeshGen.sphere(0.029, m, Vector3(0, -0.024, 0), lid, 10).scale = Vector3(1.05, 1.0, 0.62)
		_lids.append(lid)
	_mouth = _pivot(_head, Vector3(0, 0.093, -0.127))
	MeshGen.rbox(Vector3(0.055, 0.014, 0.012), 0.006, dark, Vector3.ZERO, _mouth)
	var helmet := MeshGen.sphere(0.176, m, Vector3(0, 0.235, 0.012), _head, 18)
	helmet.scale = Vector3(1.0, 0.7, 1.06)
	MeshGen.cylinder(0.195, 0.024, m, Vector3(0, 0.197, 0.012), _head, -1.0, 20) # brim
	MeshGen.rbox(Vector3(0.012, 0.11, 0.012), 0.005, m, Vector3(0.118, 0.12, -0.03), _head).rotation.x = 0.25 # chin strap
	MeshGen.rbox(Vector3(0.012, 0.11, 0.012), 0.005, m, Vector3(-0.118, 0.12, -0.03), _head).rotation.x = 0.25

	# arms: shoulder -> elbow -> wrist, solved by IK onto the rifle every frame
	for side in [-1.0, 1.0]:
		var ua := _pivot(_torso, Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z))
		MeshGen.sphere(0.085, m, Vector3.ZERO, ua, 12) # shoulder ball
		MeshGen.capsule(0.068, 0.42, m, Vector3(0, -0.14, 0), ua)
		var fa := _pivot(ua, Vector3(0, -ARM_A, 0))
		MeshGen.capsule(0.062, 0.39, m, Vector3(0, -0.13, 0), fa)
		MeshGen.cylinder(0.07, 0.05, m, Vector3(0, -0.24, 0), fa, -1.0, 10) # cuff
		var hand := _pivot(fa, Vector3(0, -ARM_B, 0))
		MeshGen.sphere(0.068, m, Vector3(0, -0.045, -0.01), hand, 12).scale = Vector3(0.85, 1.05, 1.0) # fist
		MeshGen.capsule(0.024, 0.08, m, Vector3(-0.045 * side, -0.02, -0.04), hand).rotation.x = 0.9 # thumb
		_uarms.append(ua)
		_farms.append(fa)
		_hands.append(hand)
		if side < 0.0:
			# the grenade, visible in the left hand during the wind-up
			_nade = _pivot(hand, Vector3(0, -0.1, -0.03))
			MeshGen.sphere(0.075, Mats.plastic(Color(0.25, 0.35, 0.2)), Vector3.ZERO, _nade, 10).scale = Vector3(1, 1.25, 1)
			MeshGen.cylinder(0.028, 0.04, Mats.metal(Color(0.6, 0.6, 0.6)), Vector3(0, 0.1, 0), _nade, -1.0, 8)

	# rifle: pivot at the butt plate, barrel along -Z
	_gun = _pivot(_torso, Vector3(0.15, 0.4, -0.1))
	MeshGen.rbox(Vector3(0.06, 0.13, 0.24), 0.025, m, Vector3(0, -0.03, -0.1), _gun) # stock
	MeshGen.rbox(Vector3(0.07, 0.11, 0.42), 0.025, m, Vector3(0, 0.0, -0.4), _gun) # receiver
	MeshGen.rbox(Vector3(0.05, 0.12, 0.06), 0.018, m, Vector3(0, -0.1, -0.27), _gun).rotation.x = 0.3 # pistol grip
	MeshGen.rbox(Vector3(0.08, 0.09, 0.28), 0.03, m, Vector3(0, 0.0, -0.72), _gun) # handguard
	MeshGen.rbox(Vector3(0.03, 0.05, 0.12), 0.01, m, Vector3(0, 0.08, -0.36), _gun) # carry handle
	var barrel := MeshGen.cylinder(0.022, 0.32, m, Vector3(0, 0.012, -1.0), _gun, -1.0, 8)
	barrel.rotation.x = PI * 0.5
	MeshGen.rbox(Vector3(0.018, 0.06, 0.02), 0.006, m, Vector3(0, 0.06, -1.04), _gun) # front sight
	_mag = _pivot(_gun, Vector3(0, -0.055, -0.43))
	MeshGen.rbox(Vector3(0.05, 0.16, 0.07), 0.018, m, Vector3(0, -0.08, -0.01), _mag).rotation.x = -0.18
	_muzzle = Node3D.new()
	_muzzle.position = MUZZLE
	_gun.add_child(_muzzle)

	_biped.setup(_pelvis, _thighs, _shins, _feet)
	_biped.ankle_height = 0.06
	_biped.toe_length = 0.19
	_biped.stance_width = 0.02
	_biped.walk_speed = 2.6
	_biped.run_speed = WALK_SPEED
	_biped.sprint_speed = SPRINT_SPEED
	_face.setup(_lids, _eyes, [], _mouth)
	_face.lid_open = 0.08
	_face.pupil_range = Vector2(0.012, 0.007)
	_rest_pose()


## A sensible rest pose before any animation runs (bind pose; what the room editor shows):
## rifle at the shoulder, hands on it, eyes half open.
func _rest_pose() -> void:
	_torso.basis = Basis.from_euler(Vector3(0.0, -0.5, 0.0))
	var torso_xf := _pelvis.transform * _torso.transform
	var gun_m := Transform3D(Basis.from_euler(Vector3(-0.2, 0.25, 0.1)), torso_xf.origin + Vector3(0.12, 0.3, -0.02))
	_gun.transform = torso_xf.affine_inverse() * gun_m
	_head.basis = Basis.from_euler(Vector3(0.0, 0.5, 0.0))
	_arm_ik(0, torso_xf, gun_m * FORE, gun_m.basis, torso_xf.basis * Vector3(-0.8, -1.0, 0.35))
	_arm_ik(1, torso_xf, gun_m * GRIP, gun_m.basis * Basis.from_euler(Vector3(0.25, 0, 0)), torso_xf.basis * Vector3(1.0, -0.9, 0.6))
	for lid in _lids:
		lid.scale = Vector3(1.0, 0.3, 1.0)


static func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _apply_tint() -> void:
	if _mat:
		_mat.albedo_color = tint_color


# --- gameplay ------------------------------------------------------------------------------

func _simulate(delta: float) -> void:
	_move(delta, true)
	if global_position.y < -30.0:
		take_damage(9999.0, -1)
		return
	_weapons(delta)


func can_predict() -> bool:
	return alive and is_inside_tree() and visible and host_toy == null


func predict_step(inp: InputState, seq: int, delta: float) -> void:
	input.copy_from(inp)
	_move(delta, false)
	_pred_hist[seq] = global_position
	if _pred_hist.size() > 180:
		_pred_hist.erase(_pred_hist.keys().min())


## Movement only (shared by the server and the client's prediction). authority = false: nothing that
## changes the world or other players (props, fall damage).
func _move(delta: float, authority: bool) -> void:
	var on_floor := is_on_floor()
	var wish := input.world_move()
	var speed := SPRINT_SPEED if input.sprint and input.move.y > 0.3 else WALK_SPEED
	if input.crouch and on_floor and chute_state == CHUTE_NONE:
		speed = CROUCH_SPEED
	var accel := ACCEL_GROUND if on_floor else ACCEL_AIR
	var jump_edge := input.jump and not _jump_was_down
	_jump_was_down = input.jump
	_update_chute(delta, on_floor, jump_edge)
	if chute_state == CHUTE_OPEN:
		# under canopy: steer with the stick, slow controlled descent
		speed = CHUTE_STEER_SPEED
		accel = CHUTE_STEER_ACCEL
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	hv = hv.move_toward(wish * speed, accel * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	if on_floor:
		if input.jump and chute_state == CHUTE_NONE:
			velocity.y = JUMP_VEL
	elif chute_state == CHUTE_NONE:
		velocity.y -= gravity * delta
	else:
		# opening: drag ramps up as the canopy fills; open: terminal descent speed
		var fill := clampf(chute_t / CHUTE_OPEN_TIME, 0.0, 1.0)
		var target_vy := lerpf(-60.0, -CHUTE_FALL_SPEED, fill * fill)
		velocity.y = move_toward(velocity.y - gravity * delta, target_vy, (20.0 + 90.0 * fill) * delta)
	rotation.y = input.aim_yaw
	var fall_speed := -velocity.y
	move_and_slide()
	if authority:
		push_props()
	try_step_up(wish * speed, delta, 0.75)
	if is_on_floor() and not on_floor and authority:
		_land(fall_speed)


# --- parachute -----------------------------------------------------------------------------

const CHUTE_NONE := 0
const CHUTE_OPENING := 1
const CHUTE_OPEN := 2
const CHUTE_OPEN_TIME := 0.9       ## seconds for the canopy to fill
const CHUTE_FALL_SPEED := 5.0      ## units/s descent under a full canopy
const CHUTE_STEER_SPEED := 9.0
const CHUTE_STEER_ACCEL := 9.0
const CHUTE_MIN_HEIGHT := 7.0      ## need this much air below you to open it
const FALL_DAMAGE_SPEED := 34.0    ## landing faster than this hurts (no parachute)

var chute_state := CHUTE_NONE
var chute_t := 0.0
var _jump_was_down := false
var _chute_request := 0.0
var _chute_node: Node3D
var _chute_canopy: Node3D
var _chute_mat: StandardMaterial3D


## Can the parachute be opened right now? (falling with enough air below)
func can_open_chute() -> bool:
	if chute_state != CHUTE_NONE or is_on_floor() or velocity.y > 3.0:
		return false
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * CHUTE_MIN_HEIGHT, Layers.SOLID, [get_rid()])
	return space.intersect_ray(q).is_empty()


func _update_chute(delta: float, on_floor: bool, jump_edge: bool) -> void:
	if chute_state == CHUTE_NONE:
		# a press while still rising is remembered briefly (opens at the top of the arc)
		if jump_edge and not on_floor:
			_chute_request = 1.0
		_chute_request -= delta
		if _chute_request > 0.0 and can_open_chute():
			_chute_request = 0.0
			chute_state = CHUTE_OPENING
			chute_t = 0.0
			Sfx.play_at("chute_open", global_position)
		return
	chute_t += delta
	if chute_state == CHUTE_OPENING and chute_t >= CHUTE_OPEN_TIME:
		chute_state = CHUTE_OPEN
	# cut away (crouch), or touch down
	if on_floor or (input.crouch and chute_t > 0.5):
		chute_state = CHUTE_NONE
		chute_t = 0.0


func _land(fall_speed: float) -> void:
	if fall_speed > FALL_DAMAGE_SPEED and chute_state == CHUTE_NONE:
		take_damage((fall_speed - FALL_DAMAGE_SPEED) * 4.0, -1)
		Fx.burst(global_position, Color(0.85, 0.8, 0.7), 0.6)
		Sfx.play_at("trooper_down", global_position)


## Parachute visuals, built once on demand (team-coloured canopy with white panels + lines).
func _build_chute() -> void:
	_chute_node = Node3D.new()
	_chute_node.position = Vector3(0, 1.9, 0)
	model.add_child(_chute_node)
	_chute_canopy = Node3D.new()
	_chute_canopy.position = Vector3(0, 3.6, 0)
	_chute_node.add_child(_chute_canopy)
	_chute_mat = Mats.plastic(tint_color.lightened(0.15), 0.6, true)
	_chute_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var white := Mats.plastic(Color(0.97, 0.97, 0.95), 0.6)
	var dome := MeshGen.sphere(2.6, _chute_mat, Vector3.ZERO, _chute_canopy, 20)
	dome.scale = Vector3(1.0, 0.45, 1.0)
	for k in 4:
		var stripe := MeshGen.sphere(2.62, white, Vector3.ZERO, _chute_canopy, 20)
		stripe.scale = Vector3(0.18, 0.46, 1.0)
		stripe.rotation.y = k * PI / 4.0
	var line_mat := Mats.matte(Color(0.95, 0.95, 0.9))
	for k in 6:
		var a := TAU * k / 6.0
		var top := Vector3(cos(a) * 2.3, 3.4, sin(a) * 2.3)
		var bottom := Vector3(cos(a) * 0.25 * (1.0 if cos(a) > 0.0 else 1.0), 0.0, sin(a) * 0.12)
		var line := MeshGen.cylinder(0.025, top.distance_to(bottom), line_mat, (top + bottom) * 0.5, _chute_node, -1.0, 4)
		var dir := (top - bottom).normalized()
		line.basis = Basis(Vector3.UP.cross(dir).normalized(), Vector3.UP.angle_to(dir))
	if _local_hidden_for >= 0:
		_set_layers_recursive(_chute_node, Layers.vis_self(_local_hidden_for))
	_chute_node.visible = false


func _animate_chute(delta: float) -> void:
	if chute_state == CHUTE_NONE:
		if _chute_node and _chute_node.visible:
			# collapse: shrink and drop away
			_chute_canopy.scale = _chute_canopy.scale.move_toward(Vector3.ZERO, delta * 4.0)
			if _chute_canopy.scale.x < 0.05:
				_chute_node.visible = false
		return
	if _chute_node == null:
		_build_chute()
	_chute_node.visible = true
	_chute_mat.albedo_color = tint_color.lightened(0.15)
	var fill := clampf(chute_t / CHUTE_OPEN_TIME, 0.0, 1.0)
	# canopy bursts open from a thin bundle, with a little overshoot, then breathes
	var s := ease(fill, 0.4) * (1.0 + 0.12 * sin(fill * PI)) if fill < 1.0 else 1.0 + 0.03 * sin(chute_t * 3.0)
	_chute_canopy.scale = Vector3(maxf(s, 0.08), maxf(0.3 + 0.7 * s, 0.3), maxf(s, 0.08))
	# swing with steering
	var local_v := global_basis.inverse() * velocity
	_chute_node.rotation.x = lerpf(_chute_node.rotation.x, clampf(-local_v.z * 0.03, -0.35, 0.35), 0.1)
	_chute_node.rotation.z = lerpf(_chute_node.rotation.z, clampf(local_v.x * 0.03, -0.35, 0.35), 0.1)


## Replicated cosmetic state: x = chute state + 4 * reloading + 8 * throwing, y = chute clock.
func net_extra() -> Vector2:
	var bits := chute_state
	if reload_left > 0.0:
		bits += 4
	if _throw_t < 0.3:
		bits += 8
	return Vector2(bits, chute_t)


func apply_net_extra(v: Vector2, _b: bool) -> void:
	var bits := int(v.x)
	if not predicted:   # (our predicted trooper runs its own parachute)
		chute_state = bits & 3
		chute_t = v.y
	var thr := bits & 8 != 0
	if thr and not _net_throw:
		_throw_t = 0.0
	_net_throw = thr
	_net_reload = bits & 4 != 0


func _weapons(delta: float) -> void:
	fire_cd -= delta
	grenade_cd -= delta
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			ammo = MAG_SIZE
		return
	if input.reload and ammo < MAG_SIZE:
		reload_left = RELOAD_TIME
		Sfx.weapon("rifle_reload", global_position + Vector3.UP * 1.3, self)
		return
	if input.fire and fire_cd <= 0.0:
		if ammo <= 0:
			reload_left = RELOAD_TIME
			Sfx.weapon("rifle_dry", global_position + Vector3.UP * 1.3, self)
			Sfx.weapon("rifle_reload", global_position + Vector3.UP * 1.3, self)
			return
		fire_cd = FIRE_INTERVAL
		ammo -= 1
		var moving := Vector2(velocity.x, velocity.z).length() > 2.0 or not is_on_floor()
		var spread := 0.028 if moving else 0.01
		if input.crouch and is_on_floor():
			spread *= 0.6
		if input.fps_view:
			spread *= 0.7
		var muzzle := _fire_origin()
		var target := aim_target()
		Combat.hitscan(self, muzzle, target, DAMAGE, spread)
		Fx.muzzle(muzzle, (target - muzzle).normalized(), 0.6)
		_shots_pending += 1
		Sfx.weapon("rifle_trooper", muzzle, self)
	if _throw_spawn > 0.0:
		_throw_spawn -= delta
		if _throw_spawn <= 0.0:
			_throw_grenade()
	if input.alt_fire and grenade_cd <= 0.0:
		grenade_cd = GRENADE_COOLDOWN
		_throw_t = 0.0
		_throw_spawn = THROW_RELEASE # wind-up first: the grenade leaves the hand at the release


## Where shots leave the rifle: the posed muzzle once the rifle is up, else where it will be.
func _fire_origin() -> Vector3:
	if _aim_w.x > 0.8 and _port_w.x < 0.2 and _reload_vis <= 0.0:
		return _muzzle.global_position
	var crouch := _crouch_w.x
	var pocket := Vector3(0.14, 1.40 - crouch * 0.27, 0.0)
	return global_transform * (pocket + Basis.from_euler(Vector3(input.aim_pitch, 0, 0)) * MUZZLE)


func _throw_grenade() -> void:
	if Game.match_node == null:
		return
	var p := Projectile.new()
	p.visual_kind = "grenade"
	var from := global_position + Vector3.UP * 1.6 + input.flat_forward() * 0.4
	if _hands.size() > 0 and alive:
		from = _hands[0].global_position + Vector3.UP * 0.05
	var dir := input.aim_dir()
	var vel := dir * 17.0 + Vector3.UP * 4.0 + Vector3(velocity.x, 0, velocity.z) * 0.5
	p.setup(from, vel, self)
	p.gravity_scale = 1.0
	p.bounce = 0.45
	p.fuse = 1.8
	p.lifetime = 5.0
	p.damage = 0.0
	p.splash_radius = 5.5
	p.blast_sound = "explo_grenade"
	p.splash_damage = 80.0
	p.knockback = 14.0
	p.spin = Vector3(8, 3, 0)
	var vis := Node3D.new()
	p.add_child(vis)
	p.visual = vis
	MeshGen.sphere(0.16, Mats.plastic(Color(0.25, 0.35, 0.2)), Vector3.ZERO, vis, 10).scale = Vector3(1, 1.25, 1)
	MeshGen.cylinder(0.06, 0.08, Mats.metal(Color(0.6, 0.6, 0.6)), Vector3(0, 0.22, 0), vis, -1.0, 8)
	Game.match_node.add_projectile(p)
	Sfx.weapon("grenade_throw", from, self)


# --- animation -----------------------------------------------------------------------------

## Physics tick: things that move real nodes (parachute) and gameplay-facing values.
func _animate(delta: float) -> void:
	if not alive:
		return
	_animate_chute(delta)
	tps_distance = 7.0 if chute_state != CHUTE_NONE else 4.2


func _hit_react(amount: float, dir: Vector3) -> void:
	var k := clampf(amount / 30.0, 0.15, 1.0)
	var d := dir if dir != Vector3.ZERO else Vector3(randf_range(-1, 1), 0, -1).normalized()
	# pushed away from the hit: pitch back from frontal hits, twist and roll from side hits
	_hit.kick(Vector3(-d.z * 13.0, -d.x * 11.0, d.x * 9.0) * k + Vector3(-2.5, 0, 0) * k)
	_face.hurt = minf(_face.hurt + 0.6 + k, 1.0)


## Render rate: the whole body pose.
func _pose(dt: float) -> void:
	_t += dt
	var xf := get_global_transform_interpolated()
	if not alive:
		_pose_death(dt, xf)
		return
	var near := anim_lod == AnimLod.NEAR
	var on_floor := grounded()
	var hang := chute_state != CHUTE_NONE
	_gun.visible = true
	# --- inputs derived from replicated state (identical on server and clients)
	var hv := Vector3(velocity.x, 0, velocity.z)
	var spd := hv.length()
	var reloading := reload_left > 0.0 if Game.is_authority() else _net_reload
	if reloading and not _was_reloading:
		_reload_vis = 0.001
	_was_reloading = reloading
	if _reload_vis > 0.0:
		_reload_vis += dt
		if _reload_vis > RELOAD_TIME:
			_reload_vis = 0.0
	_throw_t += dt
	# shots -> recoil impulses
	if Game.is_authority():
		while _shots_pending > 0:
			_shots_pending -= 1
			_kick_recoil()
	else:
		_client_fire_t -= dt
		if input.fire and _reload_vis <= 0.0 and _client_fire_t <= 0.0:
			_client_fire_t = FIRE_INTERVAL
			_kick_recoil()
	_last_shot += dt
	_exertion = clampf(_exertion + dt * (0.25 * _biped.sprint_w + 0.08 * _biped.run_w - 0.12), 0.0, 1.0)

	# --- legs
	var crouch := _crouch_w.step(1.0 if (input.crouch and on_floor and not hang) else 0.0, dt)
	_biped.crouch = clampf(crouch, 0.0, 1.0)
	_biped.space = get_world_3d().direct_space_state if near else null
	_biped.exclude = [get_rid()]
	var freefall := _freefall_w.step(1.0 if (not on_floor and not hang and velocity.y < -14.0) else 0.0, dt)
	_biped.air_spread = clampf(freefall, 0.0, 1.0)
	_biped.update(xf, velocity, on_floor and not hang, dt)
	if _biped.step_event >= 0 and spd > 1.2 and near:
		Sfx.play_at("step", _biped.foot_world(_biped.step_event), -14.0 - crouch * 6.0, 0.15, 40.0, false)
	if on_floor and not _was_grounded:
		_land_dip.kick(-2.5 - clampf(-_prev_vel.y * 0.12, 0.0, 3.0))
	_was_grounded = on_floor
	_prev_vel = velocity
	if hang:
		_pose_hanging(dt, xf)

	# --- weights
	var firing := _last_shot < 0.9 or (input.fire and _reload_vis <= 0.0)
	var throwing := _throw_t < THROW_TIME
	var sprinting := _biped.sprint_w > 0.5 and not firing and on_floor and not hang
	_aim_w.step(1.0 if (firing or (spd < 0.5 and not hang)) else 0.25, dt)
	_port_w.step(1.0 if sprinting else (0.85 if hang else 0.0), dt)
	_chute_w.step(1.0 if hang else 0.0, dt)
	var aim := clampf(_aim_w.x, 0.0, 1.0)
	var port := clampf(_port_w.x, 0.0, 1.0)
	_recoil.step(Vector3.ZERO, dt)
	var hit := _hit.step(Vector3.ZERO, dt)
	var land := _land_dip.step(0.0, dt)
	_vm_kick = _recoil.x.z

	# --- idle life: breathing, weight shift, fidgets
	_breath += dt * TAU * lerpf(0.28, 0.75, _exertion)
	var breath := sin(_breath) * lerpf(0.012, 0.03, _exertion)
	var idle := (1.0 - _biped.moving) * (1.0 if on_floor and not hang else 0.0)
	var aim_now := Vector2(input.aim_yaw, input.aim_pitch)
	if aim_now.distance_to(_last_aim) > 0.01 or firing or spd > 0.5:
		_calm_t = 0.0
	else:
		_calm_t += dt
	_last_aim = aim_now
	_update_fidget(dt, idle)
	var shift := sin(_t * 0.85) * 0.022 * idle
	_biped.extra_offset = Vector3(shift, 0, 0)

	# --- spine: counter the lower body, lean with speed, follow the aim pitch
	var pitch := input.aim_pitch
	var lean := _biped.lean_fwd + crouch * 0.22 + land * 0.1
	var blade := lerpf(-0.5, -0.2, port) * (1.0 - _chute_w.x)
	var t_pitch := pitch * 0.28 * aim - lean + breath * 0.5 + hit.x - (0.22 * _emote_w.x if emote < 0 else 0.0)
	var throw_twist := 0.0
	if throwing:
		var tt := _throw_t / THROW_TIME
		throw_twist = (0.55 * AnimMath.band(tt, 0.0, 0.25) - 1.0 * AnimMath.band(tt, 0.25, 0.45)) * (1.0 - AnimMath.band(tt, 0.6, 1.0))
	var t_yaw := _biped.torso_yaw + blade + throw_twist + hit.y
	var t_roll := -_biped.lean_side + hit.z
	_torso.position = Vector3(0, TORSO_Y + breath * 0.15, 0)
	_torso.basis = Basis.from_euler(Vector3(t_pitch, t_yaw, t_roll))
	var pel_xf := _pelvis.transform
	var torso_xf := pel_xf * _torso.transform
	# model-space chest heading (without the blade) for the rifle and head
	var chest_yaw := (_pelvis.basis * _torso.basis).get_euler().y - blade
	var heading := Basis(Vector3.UP, chest_yaw)

	# --- rifle: blend low-ready / aim / port-arms / hanging, add recoil, sway and actions
	var gun_m := _gun_pose(pitch, aim, port, torso_xf, dt)
	if throwing:
		var tt := _throw_t / THROW_TIME
		var lower := AnimMath.band(tt, 0.0, 0.15) * (1.0 - AnimMath.band(tt, 0.6, 1.0))
		gun_m.basis = gun_m.basis * Basis(Vector3.RIGHT, -0.55 * lower)
		gun_m.origin += Vector3(0.05, -0.12, 0.05) * lower
	if _reload_vis > 0.0:
		var rk := AnimMath.band(_reload_vis, 0.0, 0.2) * (1.0 - AnimMath.band(_reload_vis, RELOAD_TIME - 0.2, RELOAD_TIME))
		gun_m.basis = gun_m.basis * Basis.from_euler(Vector3(-0.35 * rk, 0.25 * rk, -0.7 * rk))
		gun_m.origin += Vector3(-0.08, -0.08, 0.06) * rk
	if _fidget == 1:
		var fk := sin(clampf(_fidget_t / 1.8, 0.0, 1.0) * PI)
		gun_m.basis = gun_m.basis * Basis.from_euler(Vector3(0.25 * fk, 0.5 * fk, -0.9 * fk))
		gun_m.origin += Vector3(-0.1, 0.05, -0.05) * fk
	# end of the match: rifle pumped overhead (won) or hanging from one hand (lost)
	var ew := clampf(_emote_w.step(1.0 if emote != 0 else 0.0, dt), 0.0, 1.0)
	if ew > 0.01:
		var em: Transform3D
		if emote > 0:
			var pump := absf(sin(emote_t * 5.2)) * 0.16
			em = Transform3D(Basis.from_euler(Vector3(0.15, PI * 0.5, 0.0)), torso_xf * Vector3(0.22, 1.0 + pump, -0.12))
		else:
			em = Transform3D(Basis.from_euler(Vector3(-1.25, 0.25, 0.1)), torso_xf * Vector3(0.3, 0.05, -0.12))
		gun_m = Transform3D(gun_m.basis.slerp(em.basis.orthonormalized(), ew), gun_m.origin.lerp(em.origin, ew))
	var rc := _recoil.x
	gun_m.basis = gun_m.basis * Basis(Vector3.RIGHT, rc.x)
	gun_m.origin += gun_m.basis * Vector3(0, 0, rc.z)
	_gun.transform = torso_xf.affine_inverse() * gun_m
	# magazine during the reload: pulled out with the left hand, back in
	var mag_out := 0.0
	if _reload_vis > 0.0:
		mag_out = AnimMath.band(_reload_vis, 0.35, 0.55) * (1.0 - AnimMath.band(_reload_vis, 1.05, 1.25))
	_mag.position = Vector3(0, -0.055 - mag_out * 0.3, -0.43 + mag_out * 0.05)
	_mag.visible = not (_reload_vis > 0.62 and _reload_vis < 0.85)
	_nade.visible = _throw_t < THROW_RELEASE * 1.25 + 0.02

	# --- arms by IK onto the rifle (left hand also throws, reloads, holds risers)
	var grip_w := gun_m * GRIP
	var right_hand_b := gun_m.basis * Basis.from_euler(Vector3(0.25, 0, 0))
	var left_target := gun_m * FORE
	var left_b := gun_m.basis * Basis.from_euler(Vector3(0.0, 0.0, 0.3))
	if throwing:
		var tt := _throw_t / THROW_TIME
		# anticipation (hand cocked behind the head) -> whip over the shoulder -> follow-through across
		var p_wind := torso_xf * Vector3(-0.3, 0.72, 0.32)
		var p_rel := torso_xf * Vector3(-0.12, 0.74, -0.42)
		var p_follow := torso_xf * Vector3(0.18, 0.22, -0.36)
		var tgt: Vector3
		if tt < 0.25:
			tgt = left_target.lerp(p_wind, AnimMath.smooth01(tt / 0.25))
		elif tt < 0.38:
			tgt = p_wind.lerp(p_rel, AnimMath.smooth01((tt - 0.25) / 0.13))
		elif tt < 0.6:
			tgt = p_rel.lerp(p_follow, AnimMath.smooth01((tt - 0.38) / 0.22))
		else:
			tgt = p_follow.lerp(left_target, AnimMath.smooth01((tt - 0.6) / 0.4))
		left_target = tgt
		left_b = torso_xf.basis * Basis.from_euler(Vector3(PI * 0.75 * (1.0 - AnimMath.band(tt, 0.25, 0.45)), 0, 0))
	elif _reload_vis > 0.0:
		var r := _reload_vis
		var mag_w := _gun.transform * _mag.transform * Vector3(0, -0.12, 0)
		var at_mag := torso_xf * mag_w
		var pouch := torso_xf * Vector3(-0.16, 0.08, -0.2)
		var tgt: Vector3
		if r < 0.3:
			tgt = left_target.lerp(at_mag, AnimMath.smooth01(r / 0.3))
		elif r < 0.6:
			tgt = at_mag
		elif r < 0.85:
			tgt = at_mag.lerp(pouch, AnimMath.smooth01((r - 0.6) / 0.25))
		elif r < 1.05:
			tgt = pouch.lerp(at_mag, AnimMath.smooth01((r - 0.85) / 0.2))
		elif r < 1.3:
			tgt = at_mag
		else:
			tgt = at_mag.lerp(left_target, AnimMath.smooth01((r - 1.3) / 0.2))
		left_target = tgt
		left_b = gun_m.basis
	elif _fidget == 2:
		# adjust the helmet
		var fk := sin(clampf(_fidget_t / 1.4, 0.0, 1.0) * PI)
		left_target = left_target.lerp(torso_xf * (_head.transform * Vector3(-0.12, 0.2, -0.05)), AnimMath.smooth01(fk * 1.4))
	if ew > 0.01 and emote < 0:
		left_target = left_target.lerp(torso_xf * Vector3(-0.3, -0.12, 0.02), ew)
		left_b = left_b.slerp(torso_xf.basis, ew)
	var ff := clampf(_freefall_w.x, 0.0, 1.0)
	if ff > 0.01:
		left_target = left_target.lerp(torso_xf * Vector3(-0.62, 0.62, -0.05), ff)
		left_b = left_b.slerp(torso_xf.basis * Basis.from_euler(Vector3(0, 0, -1.4)), ff)
	var hang_w := _chute_w.x
	if hang_w > 0.01:
		var steer := clampf((global_basis.inverse() * velocity).x / CHUTE_STEER_SPEED, -1.0, 1.0)
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			var pull := maxf(0.0, side * steer) * 0.18
			var riser := torso_xf * Vector3(0.24 * side, 0.98 - pull, 0.02)
			if i == 0:
				left_target = left_target.lerp(riser, hang_w)
				left_b = left_b.slerp(torso_xf.basis * Basis.from_euler(Vector3(PI, 0, 0)), hang_w)
			else:
				grip_w = grip_w.lerp(riser, hang_w)
				right_hand_b = right_hand_b.slerp(torso_xf.basis * Basis.from_euler(Vector3(PI, 0, 0)), hang_w)
	_arm_ik(0, torso_xf, left_target, left_b, torso_xf.basis * Vector3(-0.8, -1.0, 0.35))
	_arm_ik(1, torso_xf, grip_w, right_hand_b, torso_xf.basis * Vector3(1.0, -0.9, 0.6))

	# --- head: follows the aim, glances during fidgets, flinches
	var head_pitch := pitch * (0.5 if aim > 0.5 else 0.4) * (1.0 - hang_w * 0.6) - hang_w * 0.25
	head_pitch = lerpf(head_pitch, 0.35 if emote > 0 else -0.55, ew)
	var look := _fidget_look()
	var head_m := heading * Basis.from_euler(Vector3(head_pitch + hit.x * 0.6, look + hit.y * 0.5, hit.z * 0.5 + (0.12 if aim > 0.8 and pitch < 0.6 else 0.0) * aim))
	var head_parent := torso_xf.basis
	_head.basis = head_parent.inverse() * head_m

	# --- face
	if near:
		_face.awake = true
		_face.focus = clampf(aim * (1.0 if firing else 0.3), 0.0, 1.0)
		_face.tired = clampf(1.0 - health_ratio() * 2.0, 0.0, 1.0)
		_face.talk = 0.6 * AnimMath.band(_throw_t, 0.12, 0.2) * (1.0 - AnimMath.band(_throw_t, 0.35, 0.5))
		_face.mood = float(emote) * ew
		_face.update(dt, Vector2(look * 0.8, 0.0) if _fidget == 0 else Vector2.ZERO)


func _kick_recoil() -> void:
	_last_shot = 0.0
	_recoil.kick(Vector3(randf_range(3.5, 5.0), 0, randf_range(1.0, 1.4)))
	_hit.kick(Vector3(0.7, randf_range(-0.4, 0.4), 0))


## Model-space rifle transform for the current stance mix.
func _gun_pose(pitch: float, aim: float, port: float, torso_xf: Transform3D, dt: float) -> Transform3D:
	var chest := Transform3D(Basis.IDENTITY, torso_xf.origin)
	# shouldered aim: butt in the right shoulder pocket, barrel on the aim line
	var aim_o := chest.origin + Vector3(0.14, 0.41, 0.0)
	var aim_b := Basis.from_euler(Vector3(pitch, 0.02, 0.0))
	# low ready: rifle lowered and canted inward
	var low_o := chest.origin + Vector3(0.12, 0.26, -0.02)
	var low_b := Basis.from_euler(Vector3(pitch * 0.5 - 0.45, 0.3, 0.12))
	# port arms (sprint / parachute): diagonal across the chest, muzzle up-left, pumping with the stride
	var pump := _biped.arm_swing(0) * 0.12 * (1.0 - _chute_w.x)
	var port_o := chest.origin + Vector3(0.2, 0.06 + pump * 0.15, -0.2)
	var port_b := Basis.from_euler(Vector3(0.78, 0.95 + pump, -0.35))
	var o := low_o.lerp(aim_o, aim)
	var b := low_b.slerp(aim_b, aim)
	o = o.lerp(port_o, port)
	b = b.slerp(port_b, port)
	# a running rifle bobs and sways with the stride (low ready only)
	var bob := sin(TAU * _biped.phase * 2.0) * 0.02 * _biped.moving * (1.0 - port)
	o.y += bob * (1.0 - aim * 0.6)
	# inertia: the rifle lags behind sudden motion a little
	var acc := (velocity - _prev_vel)
	var sw := _sway.step(Vector3(-acc.x, -acc.y, -acc.z).limit_length(4.0) * 0.004, dt)
	o += global_basis.inverse() * sw
	return Transform3D(b.orthonormalized(), o)


func _arm_ik(i: int, torso_xf: Transform3D, wrist: Vector3, hand_b: Basis, pole: Vector3) -> void:
	var side := -1.0 if i == 0 else 1.0
	var sh := torso_xf * Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
	var elbow := AnimMath.two_bone_mid(sh, wrist, pole, ARM_A, ARM_B)
	var end := elbow + (wrist - elbow).normalized() * ARM_B
	var ua_b := AnimMath.limb_basis(elbow - sh, -pole)
	var fa_b := AnimMath.limb_basis(end - elbow, -pole)
	_uarms[i].basis = torso_xf.basis.inverse() * ua_b
	_farms[i].basis = ua_b.inverse() * fa_b
	_hands[i].basis = fa_b.inverse() * hand_b.orthonormalized()


## Under a canopy: legs dangle and swing, hands on the risers (see _pose for the arms).
func _pose_hanging(dt: float, xf: Transform3D) -> void:
	var lv := global_basis.inverse() * velocity
	var swing := clampf(-lv.z * 0.04, -0.3, 0.3)
	var kick := sin(_t * 2.3) * 0.12
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_thighs[i].basis = Basis.from_euler(Vector3(swing + kick * side - 0.15, 0, side * 0.06))
		_shins[i].basis = Basis.from_euler(Vector3(0.35 + kick * side * 0.5, 0, 0))
		_feet[i].basis = Basis.from_euler(Vector3(-0.4, 0, 0))


## Fidgets while standing still and calm: 0 look around, 1 check rifle, 2 adjust helmet, 3 stretch.
func _update_fidget(dt: float, idle: float) -> void:
	if _fidget >= 0:
		_fidget_t += dt
		var dur: float = [2.6, 1.8, 1.4, 1.6][_fidget]
		if _fidget_t >= dur or idle < 0.5 or _calm_t < 0.1:
			_fidget = -1
			_next_fidget = randf_range(5.0, 11.0)
		return
	if idle > 0.9 and _calm_t > 2.5:
		_next_fidget -= dt
		if _next_fidget <= 0.0:
			_fidget = randi() % 4
			_fidget_t = 0.0


## Fidget head yaw (look around).
func _fidget_look() -> float:
	if _fidget != 0:
		return 0.0
	var k := clampf(_fidget_t / 2.6, 0.0, 1.0)
	return sin(k * TAU) * 0.65 * sin(k * PI)


# --- possession dive ---------------------------------------------------------------------------

## Possession: the soldier dives head first into the toy (arms forward, legs together) and vanishes
## into it; replaces the instant hide. Server side; clients see it through the snapshots.
func dive_into(toy: Pawn) -> void:
	var p0 := global_position
	var up_h: float = float(toy.get("eject_height")) * 0.6 if toy is Toy else 2.0
	var p1: Vector3 = toy.global_position + Vector3.UP * up_h
	var flat := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
	var yaw := atan2(-flat.x, -flat.z) if flat.length() > 0.1 else rotation.y
	# dive pose (the rig won't animate while we are disabled: pose it once)
	_gun.visible = false
	_torso.basis = Basis.IDENTITY
	_head.basis = Basis(Vector3.RIGHT, 0.5)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_uarms[i].basis = Basis.from_euler(Vector3(2.95, 0.0, side * 0.12))
		_farms[i].basis = Basis.IDENTITY
		_hands[i].basis = Basis.IDENTITY
		_thighs[i].basis = Basis.from_euler(Vector3(-0.1, 0.0, -side * 0.04))
		_shins[i].basis = Basis(Vector3.RIGHT, 0.25)
		_feet[i].basis = Basis(Vector3.RIGHT, -0.5)
	_pelvis.position = Vector3(0, 0.92, 0)
	_pelvis.basis = Basis.IDENTITY
	if rig:
		rig.sync()
	reset_physics_interpolation()
	var tw := toy.create_tween()
	tw.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var me := self
	var h: float = p1.y - toy.global_position.y
	tw.tween_method(func(k: float) -> void:
		if not is_instance_valid(me) or me.host_toy != toy or not is_instance_valid(toy):
			return
		var pos := p0.lerp(toy.global_position + Vector3.UP * h, k) + Vector3.UP * sin(k * PI) * 1.6
		var pitch := -lerpf(0.4, 1.9, AnimMath.smooth01(k))
		me.global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)).scaled(Vector3.ONE * lerpf(1.0, 0.45, k * k)), pos)
		, 0.0, 1.0, 0.3)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(me) or me.host_toy != toy:
			return
		me.visible = false
		me.global_transform = Transform3D(Basis.IDENTITY, me.global_position)
		me.reset_physics_interpolation())


# --- death -----------------------------------------------------------------------------------

func _on_destroyed() -> void:
	collision_layer = 0
	collision_mask = Layers.WORLD
	set_hidden_for_local(-1)
	_dead_t = 0.0
	_dead_dir = 1.0 if hit_dir.z < -0.2 else (-1.0 if hit_dir.z > 0.2 else (1.0 if randf() < 0.6 else -1.0))
	if _chute_node:
		_chute_node.visible = false
	var tw := create_tween()
	tw.tween_interval(3.8)
	tw.tween_callback(queue_free)
	Fx.burst(global_position + Vector3.UP, tint_color, 0.8)
	Sfx.play_at("trooper_down", global_position)
	if DisplayServer.get_name() != "headless" and Game.match_node and is_inside_tree():
		_begin_ragdoll()
	velocity = Vector3.ZERO


## Ragdoll-lite: the body becomes one tumbling Corpse box (knocked away from the blow; a grenade sends
## it flying), the limbs go limp on top of it and the rifle clatters to the floor on its own.
func _begin_ragdoll() -> void:
	var away := Vector3.ZERO
	if hit_impulse.length_squared() > 0.01:
		away = hit_impulse
	elif hit_dir != Vector3.ZERO:
		away = -(global_basis * hit_dir)
	var blast := clampf(hit_impulse.length(), 0.0, 30.0)
	var flat := Vector3(away.x, 0.0, away.z)
	if flat.length_squared() < 0.0001:
		flat = global_basis * Vector3(0, 0, _dead_dir)
	flat = flat.normalized()
	# small hits: the stiff little soldier tips over its boot edge; blasts: it flies, spinning
	var lin := Vector3(velocity.x, maxf(velocity.y, -4.0), velocity.z) * 0.8 + flat * (1.2 + blast * 0.45) + Vector3.UP * (0.8 + blast * 0.35)
	var ang := Vector3.UP.cross(flat) * (2.6 + blast * 0.25) + Vector3(randf_range(-1, 1), randf_range(-2, 2), randf_range(-1, 1)) * (0.4 + blast * 0.08)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_corpse = Corpse.spawn(self, Vector3(0.46, 1.72, 0.46), Vector3(0, 0.9, 0), lin, ang, 0.2, 0.28, 4.2, true)
	_limp = Limp.new().setup(model)
	for i in 2:
		_limp.add(_thighs[i], Vector3.DOWN, 1.0, 0.45, 2.4, 0.3)
		_limp.add(_shins[i], Vector3.DOWN, 1.3, 0.42, 2.8, 0.35, 1.0)
		_limp.add(_uarms[i], Vector3.DOWN, 1.9, ARM_A, 2.2, 0.28)
		_limp.add(_farms[i], Vector3.DOWN, 1.5, ARM_B, 2.6, 0.3, -1.0)
	_limp.add(_head, Vector3.UP, 0.75, 0.3, 2.0, 0.3)
	# the rifle drops out of the hands
	if rig:
		var v0 := lin * 0.6 + Vector3.UP * 2.0 + flat * 1.5
		rig.detach(_gun, func(mi: MeshInstance3D) -> void:
			Debris.mesh_piece(mi, v0, false, 3.6))
	squash_kick(-5.0)


var _corpse: Corpse
var _limp: Limp


func _dead_follow() -> void:
	if _corpse and not _corpse.asleep and _corpse.valid():
		global_transform = _corpse.pawn_xf()


func _pose_death(dt: float, _xf: Transform3D) -> void:
	if _dead_t < 0.0:
		return
	_dead_t += dt
	if _corpse:
		_corpse.tick(dt)
		if _corpse.impact > 2.0:
			_limp.kick(clampf(_corpse.impact * 0.8, 0.0, 10.0))
			squash_kick(-clampf(_corpse.impact * 0.4, 0.0, 5.0))
		_limp.update(global_transform, dt, _corpse.floor_y, _corpse.asleep)
	else:
		_pose_topple(dt)
	# melts away after a while (plastic soldiers don't bleed)
	var shrink := 1.0 - AnimMath.smooth01((_dead_t - 3.3) / 0.4)
	_root.scale = Vector3.ONE * maxf(shrink, 0.01)
	if anim_lod == AnimLod.NEAR:
		_face.awake = true
		_face.dazed = 1.0
		_face.focus = 0.0
		_face.update(dt)


## Fallback without a corpse body (no match / effects off): a stiff topple over the boot edge.
func _pose_topple(dt: float) -> void:
	var target := PI * 0.5 - 0.1
	var steps := 4
	var h := dt / float(steps)
	for k in steps:
		if _dead_ang < target:
			_dead_vel += (18.0 * sin(maxf(_dead_ang, 0.05))) * h
			_dead_ang += _dead_vel * h
		if _dead_ang >= target:
			_dead_ang = target
			if _dead_bounces < 2 and _dead_vel > 1.0:
				_dead_vel = -_dead_vel * 0.28
				_dead_bounces += 1
				_dead_ang = target - 0.001
			else:
				_dead_vel = 0.0
	var edge := Vector3(0, 0, -0.2 if _dead_dir > 0.0 else 0.12)
	var rot := Basis(Vector3.RIGHT, -_dead_dir * _dead_ang)
	var lift := sin(_dead_ang) * (0.14 if _dead_dir > 0.0 else 0.2)
	_root.transform = Transform3D(Basis.IDENTITY, edge + Vector3.UP * lift) * Transform3D(rot, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -edge)


func ammo_text() -> String:
	if reload_left > 0.0:
		return "RELOADING"
	return "%d / %d" % [ammo, MAG_SIZE]


func muzzle_node() -> Node3D:
	return _muzzle


## First-person camera feel: small bob from the stride (read by CameraRig).
func camera_bob() -> Vector3:
	if not alive or _biped.airborne:
		return Vector3(0, _land_dip.x * 0.04, 0)
	var m := _biped.moving
	var amp := lerpf(0.018, 0.035, _biped.run_w) * m
	var ph := TAU * _biped.phase
	return Vector3(sin(ph) * amp * 0.5, -absf(cos(ph)) * amp + _land_dip.x * 0.04, 0)


## For the first-person viewmodel.
func anim_state() -> Dictionary:
	return {"phase": _biped.phase, "moving": _biped.moving, "run": _biped.run_w, "sprint": clampf(_port_w.x, 0.0, 1.0) * (1.0 - _chute_w.x),
		"aim": clampf(_aim_w.x, 0.0, 1.0), "kick": _recoil.x, "reload": _reload_vis, "throw": _throw_t, "land": _land_dip.x,
		"crouch": _crouch_w.x, "airborne": _biped.airborne}
