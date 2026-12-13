extends Toy
## Monster Racer (RC truck): very fast, rams enemies. W/S throttle, A/D steer, Shift = nitro,
## Space = drift (handbrake), Alt = hop. Fire = bottle-rocket volley.
## Animation: long-travel suspension per wheel (each wheel finds the ground, droops in the air),
## articulating solid axles, stretching shocks, steering, wheel spin, a sprung body that squats,
## dives, rolls into turns and wheelies on nitro, and windshield eyes behind a visor eyelid.

const MAX_SPEED := 30.0
const NITRO_SPEED := 44.0
const REVERSE_SPEED := 10.0
const ACCEL := 26.0
const BRAKE := 45.0
const STEER_RATE := 2.4
const GRIP := 7.0
const ROCKET_COOLDOWN := 1.6
const WHEEL_R := 1.05
const WHEEL_Y := 1.05
const AXLE_Z := [-1.6, 1.6]
const WHEEL_X := 1.75

var _wheels: Array[Node3D] = []          ## FL, RL, FR, RR (side-major like the old layout)
var _wheel_spin_nodes: Array[Node3D] = []
var _front_wheels: Array[Node3D] = []
var _axles: Array[Node3D] = []
var _shocks: Array[Node3D] = []
var _body_node: Node3D
var _speed := 0.0
var _nitro := 1.0
var _rocket_cd := 0.0
var _hop_cd := 0.0
var _steer_vis := 0.0
var _wheel_spin := 0.0
var _air_time := 0.0
var _knock := Vector3.ZERO
var _face := Face.new()
var _since_rocket := 10.0

# animation state
var _susp := PackedFloat32Array([0, 0, 0, 0])
var _body := Spring3.new(2.0, 0.35)      ## x pitch, y heave, z roll
var _prev_v := Vector3.ZERO
var _prev_yaw := 0.0
var _have_prev := false
var _t := 0.0
var _net_rocket := false
var _net_flag := false
const SHOCK_LEN := 1.0


func _init() -> void:
	super._init()
	body_mass = 1.6
	engine_sound = "engine_rc"
	engine_top_speed = 40
	kind = "racer"
	has_radio = true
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
	anim_size = 5.0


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
	var spring_mat := Mats.plastic(Color(1.0, 0.75, 0.15), 0.35)
	var white := Mats.plastic(Color(0.97, 0.97, 0.97), 0.25)
	var pupil_mat := Mats.plastic(Color(0.04, 0.04, 0.05), 0.15)
	# big chunky wheels: a suspension pivot (moves up/down, steers) holding a spinning wheel
	for side in [-1.0, 1.0]:
		for z: float in AXLE_Z:
			var w := _pivot(model, Vector3(side * WHEEL_X, WHEEL_Y, z))
			var spin := _pivot(w, Vector3.ZERO)
			var tire := MeshGen.cylinder(WHEEL_R, 0.95, dark, Vector3.ZERO, spin, -1.0, 18)
			tire.rotation.z = PI * 0.5
			var hub := MeshGen.cylinder(0.5, 1.0, chrome, Vector3.ZERO, spin, -1.0, 12)
			hub.rotation.z = PI * 0.5
			MeshGen.rbox(Vector3(1.02, 0.18, 0.7), 0.05, chrome, Vector3.ZERO, spin) # hub spokes so the spin reads
			for k in 6:
				var tread := MeshGen.rbox(Vector3(0.98, 0.18, 0.3), 0.05, dark, Vector3(0, 0, 0), spin)
				tread.position = Vector3(0, cos(k * TAU / 6.0) * WHEEL_R, sin(k * TAU / 6.0) * WHEEL_R)
				tread.rotation.x = -k * TAU / 6.0
			_wheels.append(w)
			_wheel_spin_nodes.append(spin)
			if z < 0.0:
				_front_wheels.append(w)
	# solid axles that articulate with the wheels + springy shocks to the body
	for z: float in AXLE_Z:
		var ax := _pivot(model, Vector3(0, WHEEL_Y, z))
		MeshGen.cylinder(0.15, WHEEL_X * 2.0 - 0.6, chrome, Vector3.ZERO, ax, -1.0, 8).rotation.z = PI * 0.5
		MeshGen.sphere(0.4, chrome, Vector3.ZERO, ax, 12).scale = Vector3(1, 0.8, 0.8) # differential
		_axles.append(ax)
	for side in [-1.0, 1.0]:
		for z: float in AXLE_Z:
			var sh := _pivot(model, Vector3(side * 1.25, WHEEL_Y, z))
			MeshGen.cylinder(0.16, SHOCK_LEN * 0.7, spring_mat, Vector3(0, SHOCK_LEN * 0.55, 0), sh, -1.0, 10)
			MeshGen.cylinder(0.08, SHOCK_LEN, chrome, Vector3(0, SHOCK_LEN * 0.5, 0), sh, -1.0, 8)
			_shocks.append(sh)
	_body_node = _pivot(model, Vector3(0, 1.9, 0))
	MeshGen.rbox(Vector3(2.7, 0.9, 4.6), 0.4, body, Vector3(0, 0.25, 0), _body_node)
	MeshGen.rbox(Vector3(2.2, 0.85, 2.0), 0.35, body, Vector3(0, 0.95, 0.4), _body_node) # cab
	MeshGen.rbox(Vector3(2.0, 0.6, 0.12), 0.08, eye_material(), Vector3(0, 1.0, -0.62), _body_node) # windshield (glows awake)
	MeshGen.rbox(Vector3(2.75, 0.22, 1.2), 0.08, team, Vector3(0, 0.75, -1.6), _body_node) # hood stripe
	Livery.both_sides(_body_node, "race_7", Vector2(0.6, 0.6), 1.115, 0.95, -0.25)
	Livery.both_sides(_body_node, "flames", Vector2(2.4, 0.6), 1.365, 0.2, -0.7, true)
	MeshGen.rbox(Vector3(3.0, 0.3, 0.5), 0.12, chrome, Vector3(0, -0.05, -2.45), _body_node) # bumper
	MeshGen.rbox(Vector3(2.6, 0.15, 0.7), 0.05, team, Vector3(0, 1.6, 2.1), _body_node) # spoiler
	for side in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(0.15, 0.6, 0.15), 0.05, dark, Vector3(side * 1.0, 1.3, 2.1), _body_node)
		MeshGen.sphere(0.2, Mats.emissive(Color(1.0, 0.95, 0.75), 2.0), Vector3(side * 0.9, 0.35, -2.32), _body_node, 8)
		var rocket := MeshGen.cylinder(0.14, 1.0, Mats.plastic(Color(0.95, 0.25, 0.25)), Vector3(side * 1.25, 0.95, 0.6), _body_node, -1.0, 8)
		rocket.rotation.x = PI * 0.5
	# windshield eyes + a visor that is the eyelid
	var pupils: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		var eye := _pivot(_body_node, Vector3(side * 0.46, 1.0, -0.7))
		MeshGen.sphere(0.27, white, Vector3.ZERO, eye, 14).scale = Vector3(1.0, 1.05, 0.22)
		var pup := _pivot(eye, Vector3(0, 0, -0.06))
		MeshGen.sphere(0.13, pupil_mat, Vector3.ZERO, pup, 10).scale = Vector3(1.0, 1.1, 0.3)
		pupils.append(pup)
	var lid := _pivot(_body_node, Vector3(0, 1.36, -0.66))
	MeshGen.rbox(Vector3(2.16, 0.72, 0.16), 0.08, body, Vector3(0, -0.36, -0.02), lid)
	var lids: Array[Node3D] = [lid]
	_face.setup(lids, pupils)
	_face.lid_open = 0.12
	_face.pupil_range = Vector2(0.12, 0.08)
	_place_shocks(Transform3D(Basis.IDENTITY, _body_node.position))


static func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _simulate(delta: float) -> void:
	_rocket_cd -= delta
	_hop_cd -= delta
	_since_rocket += delta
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
			_body.kick(Vector3(0, -3.0, 0)) # compress, then spring up
			Sfx.personal("jump", participant, -2.0)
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
	_body.kick(Vector3(v.z, 0, -v.x) * 0.03)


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
		p.blast_sound = "explo_rocket"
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
	Sfx.weapon("rocket_launch", global_position, self)
	_since_rocket = 0.0
	_body.kick(Vector3(0.6, 0, 0))


func _hit_react(amount: float, dir: Vector3) -> void:
	var k := clampf(amount / 40.0, 0.1, 1.0)
	var d := dir if dir != Vector3.ZERO else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	_body.kick(Vector3(d.z, 0.0, -d.x) * 1.5 * k)
	_face.hurt = minf(_face.hurt + k, 1.0)


func _animate(_delta: float) -> void:
	pass


func _pose(dt: float) -> void:
	if not alive:
		return
	_t += dt
	var near := anim_lod == AnimLod.NEAR
	var xf := get_global_transform_interpolated()
	var on_floor := grounded()
	var v := velocity
	var yaw := atan2(xf.basis.z.x, xf.basis.z.z)
	if not _have_prev:
		_prev_v = v
		_prev_yaw = yaw
		_have_prev = true
	var acc := xf.basis.inverse() * ((v - _prev_v) / maxf(dt, 0.001))
	_prev_v = v
	var yaw_rate := wrapf(yaw - _prev_yaw, -PI, PI) / maxf(dt, 0.001)
	_prev_yaw = yaw
	var fwd_speed := v.dot(-xf.basis.z)
	# wheel spin: rolls with the ground; free-spins with the throttle in the air
	var spin_speed := fwd_speed
	if not on_floor and participant:
		spin_speed = input.move.y * 30.0
	_wheel_spin += spin_speed * dt / WHEEL_R
	# suspension: every wheel looks for the ground; droops when airborne
	var space := get_world_3d().direct_space_state if near else null
	for i in 4:
		var w := _wheels[i]
		var target := 0.0
		if not on_floor:
			target = -0.45
		elif space:
			var lp := Vector3(w.position.x, WHEEL_Y, w.position.z)
			var from := xf * (lp + Vector3.UP * 1.0)
			var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, Layers.SOLID, [get_rid()])
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				target = clampf((xf.affine_inverse() * (hit.position as Vector3)).y, -0.45, 0.6)
			else:
				target = -0.45
		_susp[i] = AnimMath.damp(_susp[i], target, 0.035 if target > _susp[i] else 0.07, dt)
		w.position.y = WHEEL_Y + _susp[i]
		_wheel_spin_nodes[i].rotation.x = -_wheel_spin
	# steering (front wheels)
	var steer_goal := (-input.move.x * 0.45) if participant else 0.0
	_steer_vis = AnimMath.damp(_steer_vis, steer_goal, 0.06, dt)
	for w in _front_wheels:
		w.rotation.y = _steer_vis
	# axles articulate between their two wheels (indices: 0 FL, 1 RL, 2 FR, 3 RR)
	for a in 2:
		var l: float = _susp[a]
		var r: float = _susp[a + 2]
		_axles[a].position.y = WHEEL_Y + (l + r) * 0.5
		_axles[a].rotation.z = atan2(r - l, WHEEL_X * 2.0)
	# sprung body: heave with the wheels, squat/dive with acceleration, roll out of turns
	var front := (_susp[0] + _susp[2]) * 0.5
	var rear := (_susp[1] + _susp[3]) * 0.5
	var left := (_susp[0] + _susp[1]) * 0.5
	var right := (_susp[2] + _susp[3]) * 0.5
	var nitro_lift := 0.0
	if participant and input.sprint and input.move.y > 0.1 and on_floor and _nitro > 0.05:
		nitro_lift = 0.1 # a little wheelie
	var goal := Vector3(
		clampf(-acc.z * 0.006, -0.14, 0.14) + nitro_lift,
		(front + rear) * 0.5 * 0.8,
		clampf(-fwd_speed * yaw_rate * 0.006, -0.16, 0.16))
	if not on_floor:
		goal.x = clampf(v.y * 0.015, -0.35, 0.35) # nose follows the flight path
	var b := _body.step(goal, dt)
	var ground_pitch := atan2(front - rear, AXLE_Z[1] - AXLE_Z[0])
	var ground_roll := atan2(right - left, WHEEL_X * 2.0)
	var idle := sin(_t * 31.0) * 0.008 if awake else sin(_t * 1.5) * 0.03 - 0.06
	_body_node.position = Vector3(0, 1.9 + b.y + idle, 0)
	_body_node.rotation = Vector3(b.x + ground_pitch, 0.0, b.z + ground_roll)
	if near:
		_place_shocks(_body_node.transform)
	# rockets fired: recoil kick on clients too
	if not Game.is_authority() and _net_rocket:
		_net_rocket = false
		_body.kick(Vector3(0.6, 0, 0))
	# face: the eyes look where you steer and aim
	if near:
		_face.awake = awake
		_face.focus = 1.0 if _since_rocket < 0.6 or (participant and input.sprint) else 0.0
		_face.tired = clampf(1.0 - health_ratio() * 2.0, 0.0, 1.0)
		var look: Variant = null
		if awake:
			look = Vector2(clampf(-input.move.x * 0.8 + wrapf(input.aim_yaw - yaw, -PI, PI) * -0.8, -1, 1), clampf(input.aim_pitch * 1.4, -1, 1))
		_face.update(dt, look)


## Shocks run from the wheel hub up to their mount on the body and stretch to fit.
func _place_shocks(body_xf: Transform3D) -> void:
	for i in 4:
		var w := _wheels[i]
		var side := signf(w.position.x)
		var hub := Vector3(side * 1.25, w.position.y, w.position.z)
		var mount := body_xf * Vector3(side * 1.0, -0.05, w.position.z * 0.85)
		var d := mount - hub
		var sh := _shocks[i]
		sh.position = hub
		sh.basis = AnimMath.limb_basis(-d, Vector3.FORWARD) * Basis.from_scale(Vector3(1.0, d.length() / SHOCK_LEN, 1.0))


func net_extra_bool() -> bool:
	return _since_rocket < 0.15


func apply_net_extra(_v: Vector2, b: bool) -> void:
	if b and not _net_flag:
		_net_rocket = true
	_net_flag = b


func ammo_text() -> String:
	var r := "ROCKETS READY" if _rocket_cd <= 0.0 else "ROCKETS %d%%" % int((1.0 - _rocket_cd / ROCKET_COOLDOWN) * 100.0)
	return "%s   NITRO %d%%" % [r, int(_nitro * 100.0)]


# --- death -------------------------------------------------------------------------------------

## Spin-out: the racer keeps its speed, barrel-rolls and bounces on its springs, a wheel flies off.
func death_time() -> float:
	return 1.4


func death_face() -> Face:
	return _face


func _death_rig() -> Dictionary:
	var d := super._death_rig()
	d.box = Vector3(3.8, 2.4, 5.2)
	d.center = Vector3(0, 1.2, 0)
	var fwd := -global_basis.z
	d.lin = Vector3(velocity.x, 0.0, velocity.z) * 0.85 + Vector3.UP * 7.0
	d.ang = fwd * randf_range(3.0, 5.0) * (1.0 if randf() < 0.5 else -1.0) + Vector3.UP * randf_range(-3.0, 3.0)
	d.mass = 1.5
	d.bounce = 0.45
	var k := randi() % _wheels.size()
	var out := global_basis.x * (-1.0 if k < 2 else 1.0)
	d.drops = [[_wheels[k], out * 8.0 + Vector3.UP * 6.0 + velocity * 0.4]]
	return d

