extends Toy
## Monster Racer (RC truck): very fast, rams enemies. W/S throttle, A/D steer, Shift = nitro,
## Space = drift (handbrake), Alt = hop. Fire = bottle-rocket volley.

const MAX_SPEED := 30.0
const NITRO_SPEED := 44.0
const REVERSE_SPEED := 10.0
const ACCEL := 26.0
const BRAKE := 45.0
const STEER_RATE := 2.4
const GRIP := 7.0
const ROCKET_COOLDOWN := 1.6

var _wheels: Array[Node3D] = []
var _front_wheels: Array[Node3D] = []
var _body_node: Node3D
var _speed := 0.0
var _nitro := 1.0
var _rocket_cd := 0.0
var _hop_cd := 0.0
var _steer_vis := 0.0
var _wheel_spin := 0.0
var _tilt := Vector3.ZERO
var _air_time := 0.0
var _knock := Vector3.ZERO


func _init() -> void:
	super._init()
	body_mass = 1.6
	engine_sound = "engine_rc"
	engine_top_speed = 40
	kind = "racer"
	display_name = "Monster Racer"
	max_health = 220.0
	fps_anchor = Vector3(0, 2.6, -0.2)
	tps_pivot = Vector3(0, 3.6, 0)
	tps_distance = 9.5
	pitch_limits = Vector2(-0.6, 0.9)
	possess_radius = 4.2
	eject_height = 3.2
	ram_damage_scale = 2.2
	ram_min_speed = 12.0


func _build() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.6, 1.6, 5.0)
	col.shape = box
	col.position.y = 1.5
	add_child(col)
	var body := body_material(Color(0.2, 0.55, 0.95), 0.25)
	var team := team_material(0.25)
	var dark := Mats.plastic(Color(0.12, 0.12, 0.14), 0.75)
	var chrome := Mats.metal(Color(0.85, 0.85, 0.88), 0.2)
	# big chunky wheels
	for side in [-1.0, 1.0]:
		for z in [-1.6, 1.6]:
			var w := Node3D.new()
			w.position = Vector3(side * 1.75, 1.05, z)
			model.add_child(w)
			var tire := MeshGen.cylinder(1.05, 0.95, dark, Vector3.ZERO, w, -1.0, 18)
			tire.rotation.z = PI * 0.5
			var hub := MeshGen.cylinder(0.5, 1.0, chrome, Vector3.ZERO, w, -1.0, 12)
			hub.rotation.z = PI * 0.5
			for k in 6:
				var tread := MeshGen.rbox(Vector3(0.98, 0.18, 0.3), 0.05, dark, Vector3(0, 0, 0), w)
				tread.position = Vector3(0, cos(k * TAU / 6.0) * 1.05, sin(k * TAU / 6.0) * 1.05)
				tread.rotation.x = -k * TAU / 6.0
			_wheels.append(w)
			if z < 0.0:
				_front_wheels.append(w)
	# axles + suspension springs
	for z in [-1.6, 1.6]:
		var ax := MeshGen.cylinder(0.15, 3.4, chrome, Vector3(0, 1.05, z), model, -1.0, 8)
		ax.rotation.z = PI * 0.5
	_body_node = Node3D.new()
	_body_node.position.y = 1.9
	model.add_child(_body_node)
	MeshGen.rbox(Vector3(2.7, 0.9, 4.6), 0.4, body, Vector3(0, 0.25, 0), _body_node)
	MeshGen.rbox(Vector3(2.2, 0.85, 2.0), 0.35, body, Vector3(0, 0.95, 0.4), _body_node) # cab
	MeshGen.rbox(Vector3(2.0, 0.6, 0.12), 0.08, eye_material(), Vector3(0, 1.0, -0.62), _body_node) # windshield "eyes"
	MeshGen.rbox(Vector3(2.75, 0.22, 1.2), 0.08, team, Vector3(0, 0.75, -1.6), _body_node) # hood stripe
	MeshGen.rbox(Vector3(3.0, 0.3, 0.5), 0.12, chrome, Vector3(0, -0.05, -2.45), _body_node) # bumper
	MeshGen.rbox(Vector3(2.6, 0.15, 0.7), 0.05, team, Vector3(0, 1.6, 2.1), _body_node) # spoiler
	for side in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(0.15, 0.6, 0.15), 0.05, dark, Vector3(side * 1.0, 1.3, 2.1), _body_node)
		MeshGen.sphere(0.2, Mats.emissive(Color(1.0, 0.95, 0.75), 2.0), Vector3(side * 0.9, 0.35, -2.32), _body_node, 8)
		var rocket := MeshGen.cylinder(0.14, 1.0, Mats.plastic(Color(0.95, 0.25, 0.25)), Vector3(side * 1.25, 0.95, 0.6), _body_node, -1.0, 8)
		rocket.rotation.x = PI * 0.5


func _simulate(delta: float) -> void:
	_rocket_cd -= delta
	_hop_cd -= delta
	var on_floor := is_on_floor()
	var throttle := input.move.y
	var steer := -input.move.x
	var nitro := participant != null and input.sprint and _nitro > 0.02 and throttle > 0.1
	_nitro = clampf(_nitro + delta * (-0.45 if nitro else 0.15), 0.0, 1.0)
	var top := NITRO_SPEED if nitro else MAX_SPEED
	if on_floor:
		_air_time = 0.0
		if throttle > 0.05:
			_speed = move_toward(_speed, throttle * top, (ACCEL * (1.6 if nitro else 1.0)) * delta)
		elif throttle < -0.05:
			_speed = move_toward(_speed, throttle * REVERSE_SPEED, (BRAKE if _speed > 0.0 else ACCEL) * delta)
		else:
			_speed = move_toward(_speed, 0.0, 9.0 * delta)
		# steering scales with speed (can't spin in place), reversed when reversing
		var steer_amt := steer * STEER_RATE * clampf(absf(_speed) / 8.0, 0.0, 1.0) * signf(_speed if absf(_speed) > 0.1 else 1.0)
		rotation.y += steer_amt * delta
		var fwd := -global_basis.z
		var hv := Vector3(velocity.x, 0, velocity.z)
		# blend actual velocity toward facing direction (grip / drift)
		var grip := GRIP * (0.45 if input.jump and absf(_speed) > 15.0 else 1.0)
		hv = hv.lerp(fwd * _speed, 1.0 - exp(-grip * delta))
		velocity.x = hv.x
		velocity.z = hv.z
		velocity.y = -2.0
		if participant and input.alt_fire and _hop_cd <= 0.0:
			_hop_cd = 1.2
			velocity.y = 11.0
			Sfx.play_at("hop", global_position)
	else:
		_air_time += delta
		velocity.y -= gravity * delta
		rotation.y += steer * 0.8 * delta
	velocity += _knock
	_knock = _knock.move_toward(Vector3.ZERO, 40.0 * delta)
	move_and_slide()
	push_props()
	try_step_up(Vector3(velocity.x, 0, velocity.z), delta, 0.9)
	# lose speed when we hit a wall
	if is_on_wall():
		_speed *= 0.92
	process_ram(Vector3(velocity.x, 0, velocity.z).length())
	if global_position.y < -30.0:
		take_damage(9999.0, -1)
		return
	if participant and input.fire and _rocket_cd <= 0.0:
		_rocket_cd = ROCKET_COOLDOWN
		_fire_rockets()


func apply_knockback(v: Vector3) -> void:
	_knock += v * 0.5


func _fire_rockets() -> void:
	var target := aim_target()
	for side in [-1.0, 1.0]:
		var m := global_transform * Vector3(side * 1.25, 2.85, -0.2)
		var dir := (target - m).normalized()
		var fwd := -global_basis.z
		if dir.angle_to(fwd) > 0.6:
			dir = fwd.slerp(dir, 0.6 / dir.angle_to(fwd))
		var p := Projectile.new()
		p.visual_kind = "rocket"
		p.setup(m, dir * 55.0 + velocity * 0.5, self)
		p.gravity_scale = 0.05
		p.damage = 22.0
		p.splash_radius = 3.5
		p.splash_damage = 25.0
		p.knockback = 9.0
		p.lifetime = 3.0
		var vis := Node3D.new()
		p.add_child(vis)
		p.visual = vis
		var r := MeshGen.cylinder(0.14, 0.9, Mats.plastic(Color(0.95, 0.25, 0.25)), Vector3.ZERO, vis, -1.0, 8)
		r.rotation.x = PI * 0.5
		var flame := MeshGen.sphere(0.2, Mats.emissive(Color(1.0, 0.7, 0.2), 4.0), Vector3(0, 0, 0.55), vis, 8)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Game.match_node.add_projectile(p)
	Sfx.play_at("rocket", global_position)


func _animate(delta: float) -> void:
	if not alive:
		return
	_wheel_spin += _speed * delta / 1.05
	for w in _wheels:
		w.rotation.x = -_wheel_spin
	_steer_vis = lerpf(_steer_vis, -input.move.x * 0.45 if participant else 0.0, 1.0 - exp(-10.0 * delta))
	for w in _front_wheels:
		w.rotation.y = _steer_vis
	# body roll/pitch from acceleration and cornering, plus ground alignment
	var n := get_floor_normal() if is_on_floor() else Vector3.UP
	var local_n := global_basis.inverse() * n
	var target := Vector3(-asin(clampf(local_n.z, -1, 1)), 0, asin(clampf(local_n.x, -1, 1)))
	if not grounded():
		target.x = clampf(-velocity.y * 0.02, -0.4, 0.4)
	_tilt = _tilt.lerp(target, 1.0 - exp(-8.0 * delta))
	model.rotation = _tilt
	_body_node.rotation.z = lerpf(_body_node.rotation.z, -input.move.x * 0.08 * clampf(_speed / 20.0, 0, 1), 0.2)
	_body_node.position.y = 1.9 + sin(Time.get_ticks_msec() * 0.03) * 0.02 * clampf(absf(_speed) / 20.0, 0, 1)


func ammo_text() -> String:
	var r := "ROCKETS READY" if _rocket_cd <= 0.0 else "ROCKETS %d%%" % int((1.0 - _rocket_cd / ROCKET_COOLDOWN) * 100.0)
	return "%s   NITRO %d%%" % [r, int(_nitro * 100.0)]
