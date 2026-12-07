class_name Trooper
extends Pawn
## The little plastic army soldier. Everyone's base form; can possess toys.

const WALK_SPEED := 7.5
const SPRINT_SPEED := 11.0
const JUMP_VEL := 9.5
const ACCEL_GROUND := 70.0
const ACCEL_AIR := 16.0
const MAG_SIZE := 30
const FIRE_INTERVAL := 0.11
const RELOAD_TIME := 1.5
const DAMAGE := 9.0
const GRENADE_COOLDOWN := 5.0

var ammo := MAG_SIZE
var reload_left := 0.0
var fire_cd := 0.0
var grenade_cd := 0.0

var _mat: StandardMaterial3D
var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _gun: Node3D
var _muzzle: Node3D
var _legs: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _walk_phase := 0.0
var _recoil := 0.0
var _land_squash := 0.0
var _was_on_floor := true


func _init() -> void:
	kind = "trooper"
	display_name = "Trooper"
	max_health = 100.0
	is_toy = false
	fps_anchor = Vector3(0, 1.58, -0.12)
	tps_pivot = Vector3(0, 2.05, 0)
	tps_distance = 4.2
	tps_shoulder = 0.55
	pitch_limits = Vector2(-1.35, 1.4)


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
	register_flash_material(_mat)
	var m := _mat

	_hips = Node3D.new()
	_hips.position.y = 0.92
	model.add_child(_hips)
	MeshGen.rbox(Vector3(0.36, 0.16, 0.22), 0.06, m, Vector3(0, 0.02, 0), _hips)

	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(0.11 * side, -0.02, 0)
		_hips.add_child(leg)
		MeshGen.capsule(0.095, 0.48, m, Vector3(0, -0.22, 0), leg)
		var knee := Node3D.new()
		knee.position.y = -0.44
		leg.add_child(knee)
		MeshGen.capsule(0.085, 0.44, m, Vector3(0, -0.2, 0), knee)
		MeshGen.rbox(Vector3(0.15, 0.1, 0.27), 0.04, m, Vector3(0, -0.42, -0.05), knee)
		_legs.append(leg)
		_knees.append(knee)

	_torso = Node3D.new()
	_torso.position.y = 0.06
	_hips.add_child(_torso)
	MeshGen.rbox(Vector3(0.44, 0.5, 0.26), 0.1, m, Vector3(0, 0.27, 0), _torso)
	# belt + pouches + backpack + canteen
	MeshGen.rbox(Vector3(0.47, 0.07, 0.29), 0.03, m, Vector3(0, 0.05, 0), _torso)
	MeshGen.rbox(Vector3(0.1, 0.09, 0.06), 0.02, m, Vector3(-0.13, 0.07, -0.16), _torso)
	MeshGen.rbox(Vector3(0.1, 0.09, 0.06), 0.02, m, Vector3(0.13, 0.07, -0.16), _torso)
	MeshGen.rbox(Vector3(0.34, 0.32, 0.15), 0.06, m, Vector3(0, 0.3, 0.19), _torso)
	MeshGen.cylinder(0.06, 0.16, m, Vector3(0.2, 0.08, 0.12), _torso, -1.0, 10)

	_head = Node3D.new()
	_head.position.y = 0.55
	_torso.add_child(_head)
	MeshGen.cylinder(0.07, 0.1, m, Vector3(0, 0.03, 0), _head, -1.0, 10)
	MeshGen.sphere(0.145, m, Vector3(0, 0.15, -0.01), _head, 16)
	MeshGen.rbox(Vector3(0.12, 0.08, 0.06), 0.03, m, Vector3(0, 0.1, -0.12), _head) # chin/jaw
	var helmet := MeshGen.sphere(0.19, m, Vector3(0, 0.21, 0), _head, 18)
	helmet.scale = Vector3(1.0, 0.72, 1.06)
	MeshGen.cylinder(0.215, 0.025, m, Vector3(0, 0.17, 0.0), _head, -1.0, 20)

	_gun = Node3D.new()
	_gun.position = Vector3(0, 0.42, 0)
	_torso.add_child(_gun)
	# rifle (points along -Z)
	MeshGen.rbox(Vector3(0.07, 0.12, 0.5), 0.025, m, Vector3(0.14, -0.08, -0.36), _gun)
	MeshGen.rbox(Vector3(0.06, 0.13, 0.2), 0.025, m, Vector3(0.14, -0.1, -0.02), _gun) # stock
	MeshGen.rbox(Vector3(0.05, 0.14, 0.06), 0.02, m, Vector3(0.14, -0.2, -0.38), _gun) # magazine
	var barrel := MeshGen.cylinder(0.022, 0.42, m, Vector3(0.14, -0.05, -0.8), _gun, -1.0, 8)
	barrel.rotation.x = PI * 0.5
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0.14, -0.05, -1.02)
	_gun.add_child(_muzzle)
	# arms
	_limb(_gun, Vector3(0.27, 0.0, 0.02), Vector3(0.32, -0.24, -0.08), Vector3(0.16, -0.14, -0.14), m)
	_limb(_gun, Vector3(-0.27, 0.0, 0.02), Vector3(-0.2, -0.24, -0.3), Vector3(0.1, -0.1, -0.5), m)


## Two-segment arm from shoulder -> elbow -> hand, with a fist at the end.
func _limb(parent: Node3D, shoulder: Vector3, elbow: Vector3, hand: Vector3, m: Material) -> void:
	_segment(parent, shoulder, elbow, 0.075, m)
	_segment(parent, elbow, hand, 0.068, m)
	MeshGen.sphere(0.075, m, hand, parent, 10)


func _segment(parent: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> void:
	var len := a.distance_to(b)
	var mi := MeshGen.capsule(r, len + r * 2.0, m, (a + b) * 0.5, parent)
	var dir := (b - a).normalized()
	var axis := Vector3.UP.cross(dir)
	if axis.length() > 0.0001:
		mi.basis = Basis(axis.normalized(), Vector3.UP.angle_to(dir))


func _apply_tint() -> void:
	if _mat:
		_mat.albedo_color = tint_color


func _simulate(delta: float) -> void:
	var on_floor := is_on_floor()
	var wish := input.world_move()
	var speed := SPRINT_SPEED if input.sprint and input.move.y > 0.3 else WALK_SPEED
	var accel := ACCEL_GROUND if on_floor else ACCEL_AIR
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	hv = hv.move_toward(wish * speed, accel * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	if on_floor:
		if input.jump:
			velocity.y = JUMP_VEL
	else:
		velocity.y -= gravity * delta
	rotation.y = input.aim_yaw
	move_and_slide()
	try_step_up(wish * speed, delta, 0.75)
	if global_position.y < -30.0:
		take_damage(9999.0, -1)
		return
	_weapons(delta)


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
		return
	if input.fire and fire_cd <= 0.0:
		if ammo <= 0:
			reload_left = RELOAD_TIME
			return
		fire_cd = FIRE_INTERVAL
		ammo -= 1
		var moving := Vector2(velocity.x, velocity.z).length() > 2.0 or not is_on_floor()
		var spread := 0.028 if moving else 0.01
		if input.fps_view:
			spread *= 0.7
		var muzzle := _muzzle.global_position
		var target := aim_target()
		Combat.hitscan(self, muzzle, target, DAMAGE, spread)
		Fx.muzzle(muzzle, (target - muzzle).normalized(), 0.6)
		_recoil = 1.0
		Sfx.play_at("rifle", muzzle)
	if input.alt_fire and grenade_cd <= 0.0:
		grenade_cd = GRENADE_COOLDOWN
		_throw_grenade()


func _throw_grenade() -> void:
	if Game.match_node == null:
		return
	var p := Projectile.new()
	p.visual_kind = "grenade"
	var from := global_position + Vector3.UP * 1.6 + input.flat_forward() * 0.4
	var dir := input.aim_dir()
	var vel := dir * 17.0 + Vector3.UP * 4.0 + Vector3(velocity.x, 0, velocity.z) * 0.5
	p.setup(from, vel, self)
	p.gravity_scale = 1.0
	p.bounce = 0.45
	p.fuse = 1.8
	p.lifetime = 5.0
	p.damage = 0.0
	p.splash_radius = 5.5
	p.splash_damage = 80.0
	p.knockback = 14.0
	p.spin = Vector3(8, 3, 0)
	var vis := Node3D.new()
	p.add_child(vis)
	p.visual = vis
	MeshGen.sphere(0.16, Mats.plastic(Color(0.25, 0.35, 0.2)), Vector3.ZERO, vis, 10).scale = Vector3(1, 1.25, 1)
	MeshGen.cylinder(0.06, 0.08, Mats.metal(Color(0.6, 0.6, 0.6)), Vector3(0, 0.22, 0), vis, -1.0, 8)
	Game.match_node.add_projectile(p)
	Sfx.play_at("throw", from)


func _animate(delta: float) -> void:
	if not alive:
		return
	var on_floor := grounded()
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var spd := hv.length()
	var ratio := clampf(spd / WALK_SPEED, 0.0, 1.4)
	var local_v := global_basis.inverse() * hv
	var fwd := -local_v.z / maxf(spd, 0.01)
	var side := local_v.x / maxf(spd, 0.01)
	if on_floor:
		var before := _walk_phase
		_walk_phase += delta * (4.0 + spd * 1.1)
		if spd > 2.0 and int(before / PI) != int(_walk_phase / PI):
			Sfx.play_at("step", global_position, -14.0, 0.15, 40.0, false)
	var swing := sin(_walk_phase) * 0.75 * minf(ratio, 1.0)
	for i in 2:
		var s := swing if i == 0 else -swing
		var leg := _legs[i]
		var knee := _knees[i]
		if on_floor:
			leg.rotation.x = lerpf(leg.rotation.x, -s * fwd, 0.4)
			leg.rotation.z = lerpf(leg.rotation.z, s * side * 0.5, 0.4)
			knee.rotation.x = lerpf(knee.rotation.x, maxf(0.0, sin(_walk_phase + (0.0 if i == 0 else PI))) * 0.8 * minf(ratio, 1.0), 0.4)
		else:
			# jump pose: one knee up, one leg back
			leg.rotation.x = lerpf(leg.rotation.x, -0.7 if i == 0 else 0.35, 0.15)
			knee.rotation.x = lerpf(knee.rotation.x, 1.1 if i == 0 else 0.3, 0.15)
	if on_floor and not _was_on_floor:
		_land_squash = 1.0
	_was_on_floor = on_floor
	_land_squash = move_toward(_land_squash, 0.0, delta * 5.0)
	_hips.position.y = 0.92 + absf(sin(_walk_phase)) * 0.05 * minf(ratio, 1.0) - _land_squash * 0.08
	_recoil = move_toward(_recoil, 0.0, delta * 9.0)
	var pitch := input.aim_pitch
	_torso.rotation.x = lerpf(_torso.rotation.x, pitch * 0.3, 0.5)
	_torso.rotation.y = sin(_walk_phase) * 0.06 * minf(ratio, 1.0)
	_head.rotation.x = pitch * 0.35
	_gun.rotation.x = pitch * 0.7 + _recoil * 0.12
	_gun.position.z = _recoil * 0.06
	if reload_left > 0.0:
		_gun.rotation.x = -0.6
		_gun.rotation.z = sin(reload_left * 12.0) * 0.1
	else:
		_gun.rotation.z = 0.0


func _on_destroyed() -> void:
	collision_layer = 0
	collision_mask = Layers.WORLD
	velocity = Vector3.ZERO
	set_hidden_for_local(-1)
	# plastic soldiers fall over stiffly
	var dir := -1.0 if randf() < 0.5 else 1.0
	var tw := create_tween()
	tw.tween_property(model, "rotation:x", dir * PI * 0.5, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(model, "position:y", 0.25, 0.45)
	tw.tween_interval(3.0)
	tw.tween_property(model, "scale", Vector3.ONE * 0.01, 0.35)
	tw.tween_callback(queue_free)
	Fx.burst(global_position + Vector3.UP, tint_color, 0.8)
	Sfx.play_at("trooper_down", global_position)


func ammo_text() -> String:
	if reload_left > 0.0:
		return "RELOADING"
	return "%d / %d" % [ammo, MAG_SIZE]


func muzzle_node() -> Node3D:
	return _muzzle
