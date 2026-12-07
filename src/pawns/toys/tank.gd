extends Toy
## RC Tank: slow, tough. Hull steers like a tank (W/S throttle, A/D turn), the turret follows your aim.
## Fire = cannon shell (splash). Alt = coaxial machine gun.

const MAX_SPEED := 10.0
const REVERSE_SPEED := 6.0
const ACCEL := 14.0
const TURN_RATE := 1.7
const TURRET_RATE := 2.6
const CANNON_RELOAD := 1.4
const MG_INTERVAL := 0.09

var _turret: Node3D
var _barrel_pivot: Node3D
var _barrel: Node3D
var _muzzle: Node3D
var _mg_muzzle: Node3D
var _wheels: Array[Node3D] = []
var _turret_yaw := 0.0       ## local, relative to hull
var _speed := 0.0
var _cannon_cd := 0.0
var _mg_cd := 0.0
var _recoil := 0.0
var _hull_tilt := Vector3.ZERO
var _tread_phase := 0.0


func _init() -> void:
	super._init()
	body_mass = 4.0
	engine_sound = "engine_tank"
	engine_top_speed = 12
	kind = "tank"
	display_name = "RC Tank"
	max_health = 420.0
	fps_anchor = Vector3(0, 3.4, -0.4)
	tps_pivot = Vector3(0, 4.2, 0)
	tps_distance = 10.5
	tps_shoulder = 0.0
	pitch_limits = Vector2(-0.45, 0.75)
	possess_radius = 4.8
	eject_height = 3.6
	ram_damage_scale = 1.2
	ram_min_speed = 7.0


func _build() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.4, 2.0, 6.2)
	col.shape = box
	col.position.y = 1.15
	add_child(col)
	var body := body_material(Color(0.42, 0.52, 0.3), 0.4)
	var dark := Mats.plastic(Color(0.16, 0.16, 0.18), 0.6)
	var steel := Mats.metal(Color(0.7, 0.7, 0.72), 0.35)
	var team := team_material()
	# treads with road wheels
	for side in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(1.2, 1.3, 6.4), 0.55, dark, Vector3(side * 1.75, 0.68, 0), model)
		for i in 5:
			var w := MeshGen.cylinder(0.48, 0.3, steel, Vector3(side * 2.38, 0.62, -2.4 + i * 1.2), model, -1.0, 14)
			w.rotation.z = PI * 0.5
			w.set_meta("no_merge", true)
			_wheels.append(w)
	# hull
	MeshGen.rbox(Vector3(3.4, 1.0, 6.0), 0.35, body, Vector3(0, 1.45, 0), model)
	MeshGen.rbox(Vector3(3.0, 0.6, 2.2), 0.3, body, Vector3(0, 1.7, -2.4), model).rotation.x = -0.35
	MeshGen.rbox(Vector3(4.2, 0.18, 6.3), 0.08, body, Vector3(0, 1.38, 0), model) # fenders
	MeshGen.rbox(Vector3(3.5, 0.2, 0.8), 0.08, team, Vector3(0, 1.98, 2.3), model) # team stripe
	# headlight "eyes"
	for side in [-1.0, 1.0]:
		var e := MeshGen.sphere(0.24, eye_material(), Vector3(side * 1.1, 1.75, -3.05), model, 12)
		e.scale = Vector3(1, 1, 0.6)
	# battery hatch + RC antenna
	MeshGen.rbox(Vector3(1.0, 0.25, 1.2), 0.1, dark, Vector3(-1.0, 2.0, 2.0), model)
	MeshGen.cylinder(0.05, 3.2, steel, Vector3(1.3, 3.5, 2.4), model, 0.03, 6)
	MeshGen.sphere(0.14, Mats.plastic(Color(0.95, 0.2, 0.2)), Vector3(1.3, 5.1, 2.4), model, 8)
	# turret
	_turret = Node3D.new()
	_turret.position = Vector3(0, 1.95, 0.3)
	model.add_child(_turret)
	MeshGen.cylinder(1.45, 0.9, body, Vector3(0, 0.45, 0), _turret, 1.25, 20)
	MeshGen.rbox(Vector3(1.0, 0.5, 1.0), 0.2, body, Vector3(0.5, 1.05, 0.4), _turret) # commander hatch
	var star := MeshGen.sphere(0.45, team, Vector3(-1.38, 0.5, 0.1), _turret, 10)
	star.scale = Vector3(0.15, 1, 1)
	_barrel_pivot = Node3D.new()
	_barrel_pivot.position = Vector3(0, 0.5, -1.0)
	_turret.add_child(_barrel_pivot)
	_barrel = Node3D.new()
	_barrel_pivot.add_child(_barrel)
	var b := MeshGen.cylinder(0.2, 3.0, body, Vector3(0, 0, -1.5), _barrel, -1.0, 12)
	b.rotation.x = PI * 0.5
	var tip := MeshGen.cylinder(0.3, 0.5, dark, Vector3(0, 0, -3.0), _barrel, -1.0, 12)
	tip.rotation.x = PI * 0.5
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, 0, -3.4)
	_barrel.add_child(_muzzle)
	var mg := MeshGen.cylinder(0.07, 1.2, steel, Vector3(0.5, 0.1, -0.8), _barrel_pivot, -1.0, 8)
	mg.rotation.x = PI * 0.5
	_mg_muzzle = Node3D.new()
	_mg_muzzle.position = Vector3(0.5, 0.1, -1.5)
	_barrel_pivot.add_child(_mg_muzzle)


func _simulate(delta: float) -> void:
	var on_floor := is_on_floor()
	var throttle := input.move.y
	var steer := -input.move.x
	var target := throttle * (MAX_SPEED if throttle >= 0.0 else REVERSE_SPEED)
	if participant and input.sprint:
		target *= 1.25
	_speed = move_toward(_speed, target, ACCEL * delta)
	if true:
		rotation.y += steer * TURN_RATE * delta * (1.0 if _speed >= -0.1 else -1.0)
	var fwd := -global_basis.z
	velocity.x = fwd.x * _speed
	velocity.z = fwd.z * _speed
	if on_floor:
		velocity.y = -1.0
	else:
		velocity.y -= gravity * delta
	velocity += _knock
	_knock = _knock.move_toward(Vector3.ZERO, 30.0 * delta)
	move_and_slide()
	push_props()
	try_step_up(Vector3(velocity.x, 0, velocity.z), delta, 0.9)
	process_ram(absf(_speed))
	if global_position.y < -30.0:
		take_damage(9999.0, -1)
		return
	# turret tracks the aim (relative to hull)
	if participant:
		var want := wrapf(input.aim_yaw - rotation.y, -PI, PI)
		var diff := wrapf(want - _turret_yaw, -PI, PI)
		_turret_yaw += clampf(diff, -TURRET_RATE * delta, TURRET_RATE * delta)
	_cannon_cd -= delta
	_mg_cd -= delta
	if participant == null:
		return
	if input.fire and _cannon_cd <= 0.0:
		_cannon_cd = CANNON_RELOAD
		_fire_cannon()
	if input.alt_fire and _mg_cd <= 0.0:
		_mg_cd = MG_INTERVAL
		var m := _mg_muzzle.global_position
		var t := aim_target()
		Combat.hitscan(self, m, t, 6.0, 0.02, 350.0, 1.5, true, 2.0)
		Fx.muzzle(m, (t - m).normalized(), 0.5)
		Sfx.play_at("mg", m)


var _knock := Vector3.ZERO


func apply_knockback(v: Vector3) -> void:
	_knock += v * 0.25


func _fire_cannon() -> void:
	var m := _muzzle.global_position
	var target := aim_target()
	var dir := (target - m).normalized()
	# limit to where the barrel can actually point
	var barrel_dir := -_barrel.global_basis.z
	if dir.angle_to(barrel_dir) > 0.25:
		dir = barrel_dir
	var p := Projectile.new()
	p.visual_kind = "shell"
	p.setup(m, dir * 75.0, self)
	p.gravity_scale = 0.22
	p.damage = 45.0
	p.splash_radius = 6.5
	p.splash_damage = 70.0
	p.knockback = 16.0
	p.lifetime = 4.0
	var vis := Node3D.new()
	p.add_child(vis)
	p.visual = vis
	var shell := MeshGen.capsule(0.22, 0.9, Mats.plastic(Color(0.9, 0.75, 0.3), 0.3), Vector3.ZERO, vis)
	shell.rotation.x = PI * 0.5
	var glow := MeshGen.sphere(0.25, Mats.emissive(Color(1.0, 0.6, 0.2), 3.0), Vector3(0, 0, 0.5), vis, 8)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Game.match_node.add_projectile(p)
	Fx.muzzle(m, dir, 2.2)
	Sfx.play_at("cannon", m, 3.0)
	_recoil = 1.0
	if Game.match_node:
		Game.match_node.shake_at(m, 2.5)


func _animate(delta: float) -> void:
	if not alive:
		return
	_turret.rotation.y = _turret_yaw
	var want_pitch := input.aim_pitch if participant else 0.0
	_barrel_pivot.rotation.x = lerpf(_barrel_pivot.rotation.x, clampf(want_pitch, -0.15, 0.6), 1.0 - exp(-8.0 * delta))
	_recoil = move_toward(_recoil, 0.0, delta * 4.0)
	_barrel.position.z = _recoil * 0.6
	_tread_phase += _speed * delta * 1.8
	for w in _wheels:
		w.rotation.x = _tread_phase
	# tilt the model to the ground under it, plus a little rocking when accelerating
	var n := get_floor_normal() if is_on_floor() else Vector3.UP
	var local_n := global_basis.inverse() * n
	var target_tilt := Vector3(-asin(clampf(local_n.z, -1, 1)), 0, asin(clampf(local_n.x, -1, 1)))
	target_tilt.x += clampf((_speed - velocity.length()) * 0.0, -0.1, 0.1) - _recoil * 0.06
	_hull_tilt = _hull_tilt.lerp(target_tilt, 1.0 - exp(-8.0 * delta))
	model.rotation = _hull_tilt


func net_extra() -> Vector2:
	return Vector2(_turret_yaw, _barrel_pivot.rotation.x if _barrel_pivot else 0.0)


func apply_net_extra(v: Vector2, _b: bool) -> void:
	_turret_yaw = v.x


func ammo_text() -> String:
	if _cannon_cd > 0.0:
		return "CANNON %d%%" % int((1.0 - _cannon_cd / CANNON_RELOAD) * 100.0)
	return "CANNON READY"
