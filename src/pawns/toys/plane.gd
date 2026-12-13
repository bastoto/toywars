extends Toy
## Prop Plane: arcade flight. The plane steers toward where you aim (mouse / right stick),
## W/S = throttle, Shift/L = boost, Space = climb, Ctrl = dive. Fire = twin guns, Alt = bombs.
## Parked on the ground until possessed; taxis and lifts off once it has speed.

const MIN_SPEED := 13.0
const CRUISE_SPEED := 24.0
const MAX_SPEED := 34.0
const BOOST_SPEED := 46.0
const TURN_RATE := 1.9
const GUN_INTERVAL := 0.075
const BOMB_COOLDOWN := 2.2

var _prop: Node3D
var _body: Node3D
var _blades: Node3D
var _disc: Node3D
var _ailerons: Array[Node3D] = []
var _elevator: Node3D
var _rudder: Node3D
var _gear: Array[Node3D] = []
var _gear_wheels: Array[Node3D] = []
var _face := Face.new()
var _gear_down := 1.0
var _prop_angle := 0.0
var _rpm := 0.0
var _pitch_rate := 0.0
var _prev_pitch := 0.0
var _prev_yaw_v := 0.0
var _have_prev := false
var _roll_spring := Spring.new(1.3, 0.7)
var _t := 0.0
var _wheel_roll := 0.0
var _speed := 0.0
var _gun_cd := 0.0
var _bomb_cd := 0.0
var _gun_side := 1.0
var _yaw_rate := 0.0
var _airborne := false
var _crash_cd := 0.0
var _boost := 1.0


func _init() -> void:
	super._init()
	body_mass = 0.6
	engine_sound = "engine_prop"
	engine_top_speed = 40
	kind = "plane"
	has_radio = true
	display_name = "Prop Plane"
	max_health = 160.0
	anim_size = 7.0
	fps_anchor = Vector3(0, 1.75, -0.6)
	tps_pivot = Vector3(0, 3.2, 0)
	tps_distance = 12.5
	pitch_limits = Vector2(-1.2, 1.2)
	possess_radius = 4.5
	eject_height = 3.0
	gravity = 20.0


func _build() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.9
	cap.height = 5.8
	col.shape = cap
	col.rotation.x = PI * 0.5
	col.position.y = 1.2
	add_child(col)
	var body := body_material(Color(0.95, 0.85, 0.3), 0.32)
	var team := team_material(0.3)
	var white := Mats.plastic(Color(0.97, 0.97, 0.97), 0.3)
	var dark := Mats.plastic(Color(0.15, 0.15, 0.18), 0.5)
	var pupil_mat := Mats.plastic(Color(0.04, 0.04, 0.05), 0.15)
	# everything that banks and pitches hangs off _body (the plane's visual attitude)
	_body = _pivot(model, Vector3(0, 1.2, 0))
	var o := Vector3(0, -1.2, 0)   # build in the old model coordinates
	# fuselage
	var fus := MeshGen.capsule(0.85, 5.6, body, o + Vector3(0, 1.25, 0.1), _body)
	fus.rotation.x = PI * 0.5
	fus.scale = Vector3(1.0, 1.0, 0.9)
	MeshGen.cylinder(0.86, 0.4, team, o + Vector3(0, 1.25, -1.9), _body).rotation.x = PI * 0.5 # nose ring
	# cockpit canopy (glows team colour when awake) with cartoon eyes on its windscreen
	var canopy := MeshGen.sphere(0.62, eye_material(), o + Vector3(0, 1.95, -0.6), _body, 16)
	canopy.scale = Vector3(0.85, 0.65, 1.3)
	var pupils: Array[Node3D] = []
	var lids: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		var eye := _pivot(_body, o + Vector3(side * 0.25, 2.02, -1.28))
		eye.rotation.x = -0.45
		MeshGen.sphere(0.24, white, Vector3.ZERO, eye, 14).scale = Vector3(0.95, 1.1, 0.3)
		var pup := _pivot(eye, Vector3(0, 0, -0.07))
		MeshGen.sphere(0.11, pupil_mat, Vector3.ZERO, pup, 10).scale = Vector3(1, 1.1, 0.3)
		pupils.append(pup)
		var lid := _pivot(eye, Vector3(0, 0.27, 0.02))
		MeshGen.sphere(0.26, body, Vector3(0, -0.26, 0), lid, 12).scale = Vector3(1.0, 1.0, 0.42)
		lids.append(lid)
	# wings with ailerons on the outer trailing edge
	MeshGen.rbox(Vector3(7.6, 0.24, 1.25), 0.12, body, o + Vector3(0, 1.0, -0.55), _body)
	for rs in [-1.0, 1.0]: # roundels on the wing tops, a racing number on the fuselage
		Livery.add(_body, "roundel", Vector2(0.95, 0.95), o + Vector3(rs * 1.9, 1.135, -0.55), Vector3(-PI * 0.5, 0, 0))
	Livery.both_sides(_body, "race_3", Vector2(0.55, 0.55), 0.9, o.y + 1.25, 1.5)
	for side in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(1.6, 0.26, 1.27), 0.12, team, o + Vector3(side * 3.0, 1.01, -0.55), _body) # wingtip stripes
		var gun := MeshGen.cylinder(0.08, 0.8, dark, o + Vector3(side * 1.6, 0.92, -1.3), _body, -1.0, 8)
		gun.rotation.x = PI * 0.5
		var ail := _pivot(_body, o + Vector3(side * 2.6, 1.0, 0.08))
		MeshGen.rbox(Vector3(2.6, 0.16, 0.5), 0.07, body, Vector3(0, 0, 0.24), ail)
		_ailerons.append(ail)
		# inboard flap stub (static) so the trailing edge stays continuous
		MeshGen.rbox(Vector3(1.6, 0.2, 0.42), 0.08, body, o + Vector3(side * 0.85, 1.0, 0.25), _body)
	# tail: stabiliser + elevator, fin + rudder
	MeshGen.rbox(Vector3(2.8, 0.18, 0.6), 0.08, body, o + Vector3(0, 1.45, 2.4), _body)
	_elevator = _pivot(_body, o + Vector3(0, 1.45, 2.7))
	MeshGen.rbox(Vector3(2.7, 0.14, 0.45), 0.06, body, Vector3(0, 0, 0.21), _elevator)
	MeshGen.rbox(Vector3(0.18, 1.2, 0.62), 0.08, team, o + Vector3(0, 2.0, 2.45), _body)
	_rudder = _pivot(_body, o + Vector3(0, 2.0, 2.76))
	MeshGen.rbox(Vector3(0.14, 1.1, 0.45), 0.06, team, Vector3(0, 0, 0.21), _rudder)
	# landing gear: legs fold up into the wings in flight, wheels roll on the ground
	for side in [-1.0, 1.0]:
		var leg := _pivot(_body, o + Vector3(side * 0.9, 1.0, -0.7))
		MeshGen.cylinder(0.06, 0.75, dark, Vector3(0, -0.38, 0), leg, -1.0, 6)
		var wheel := _pivot(leg, Vector3(0, -0.7, 0))
		var w := MeshGen.cylinder(0.3, 0.2, dark, Vector3.ZERO, wheel, -1.0, 12)
		w.rotation.z = PI * 0.5
		MeshGen.rbox(Vector3(0.22, 0.08, 0.36), 0.03, white, Vector3.ZERO, wheel)
		_gear.append(leg)
		_gear_wheels.append(wheel)
	var tail_wheel := _pivot(_body, o + Vector3(0, 0.75, 2.6))
	MeshGen.sphere(0.15, dark, Vector3.ZERO, tail_wheel, 8)
	# propeller: spinner + blades; a translucent disc replaces the blades at high rpm
	_prop = _pivot(_body, o + Vector3(0, 1.25, -2.25))
	MeshGen.sphere(0.32, Mats.plastic(Color(0.95, 0.25, 0.25), 0.3), Vector3.ZERO, _prop, 12).scale = Vector3(1, 1, 1.4)
	_blades = _pivot(_prop, Vector3.ZERO)
	for i in 2:
		var blade := MeshGen.rbox(Vector3(0.28, 2.6, 0.08), 0.06, Mats.plastic(Color(0.3, 0.3, 0.32), 0.4), Vector3.ZERO, _blades)
		blade.rotation.z = i * PI * 0.5 + 0.3
		blade.rotation.y = 0.25 if i == 0 else -0.25
	_disc = _pivot(_prop, Vector3(0, 0, 0.02))
	var disc_mat := Mats.fx(Color(0.32, 0.32, 0.36, 0.28))
	var disc := MeshGen.cylinder(1.35, 0.02, disc_mat, Vector3.ZERO, _disc, -1.0, 28)
	disc.rotation.x = PI * 0.5
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_disc.visible = false
	_face.setup(lids, pupils)
	_face.lid_open = 0.08
	_face.pupil_range = Vector2(0.1, 0.07)


static func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _on_control_changed() -> void:
	super._on_control_changed()
	if participant:
		_boost = 1.0
		if not _airborne and is_inside_tree():
			# toy-plane launch: hop up nose-high so you are flying right away
			_airborne = true
			_speed = 21.0
			var yaw := global_basis.get_euler().y
			global_basis = Basis.from_euler(Vector3(0.45, yaw, 0.0))
			global_position += Vector3.UP * 1.2
			reset_physics_interpolation()


func _simulate(delta: float) -> void:
	_gun_cd -= delta
	_bomb_cd -= delta
	_crash_cd -= delta
	if participant == null:
		_simulate_idle(delta)
		return
	_boost = clampf(_boost + delta * (0.12 if not input.sprint else -0.35), 0.0, 1.0)
	var boosting := input.sprint and _boost > 0.05
	var want_speed := CRUISE_SPEED + input.move.y * (MAX_SPEED - CRUISE_SPEED if input.move.y > 0.0 else CRUISE_SPEED - MIN_SPEED)
	if boosting:
		want_speed = BOOST_SPEED
	if not _airborne:
		# taxi: accelerate along the ground, lift off when fast enough
		_speed = move_toward(_speed, maxf(want_speed, 20.0), 14.0 * delta)
	else:
		_speed = move_toward(_speed, want_speed, (22.0 if boosting else 10.0) * delta)
	# desired direction from the aim, with optional climb/dive keys
	var aim := input.aim_dir()
	var desired_pitch := input.aim_pitch + (0.5 if input.jump else 0.0) - (0.5 if input.crouch else 0.0)
	desired_pitch = clampf(desired_pitch, -1.1, 1.1)
	var cur_fwd := -global_basis.z
	var cur_yaw := Pawn.yaw_of(cur_fwd)
	var cur_pitch := asin(clampf(cur_fwd.y, -1, 1))
	var yaw_diff := wrapf(input.aim_yaw - cur_yaw, -PI, PI)
	var turn := clampf(yaw_diff * 2.0, -TURN_RATE, TURN_RATE)
	_yaw_rate = turn
	var new_yaw := cur_yaw + turn * delta
	var new_pitch := cur_pitch
	if _airborne or _speed > 17.0:
		new_pitch = move_toward(cur_pitch, desired_pitch, TURN_RATE * 0.8 * delta)
	if not _airborne:
		new_pitch = maxf(new_pitch, 0.0)
	global_basis = Basis.from_euler(Vector3(new_pitch, new_yaw, 0.0))
	var fwd := -global_basis.z
	# stall: too slow means you sink
	var lift_loss := clampf((MIN_SPEED + 2.0 - _speed) / 6.0, 0.0, 1.0)
	velocity = fwd * _speed + Vector3.DOWN * lift_loss * 10.0
	if not _airborne:
		velocity.y = maxf(velocity.y, -2.0) if not is_on_floor() else maxf(velocity.y, 0.0)
	var before := velocity
	move_and_slide()
	push_props()
	_airborne = not is_on_floor() or new_pitch > 0.05 or _speed > 17.0
	_check_crash(before)
	if global_position.y < -30.0 or global_position.y > 200.0:
		take_damage(9999.0, -1)
		return
	_weapons(aim)


func _simulate_idle(delta: float) -> void:
	# unpiloted: glide down and settle on the ground
	_speed = move_toward(_speed, 0.0, 8.0 * delta)
	var fwd := -global_basis.z
	fwd.y = 0.0
	if fwd.length() < 0.1:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	if is_on_floor():
		velocity = fwd * _speed
		velocity.y = -1.0
		var e := global_basis.get_euler()
		global_basis = Basis.from_euler(Vector3(lerpf(e.x, 0.0, 0.1), e.y, 0.0))
		_airborne = false
	else:
		velocity = fwd * _speed
		velocity.y -= gravity * delta * 1.5
		velocity.y = maxf(velocity.y, -25.0)
	var before := velocity
	move_and_slide()
	push_props()
	_check_crash(before)


func _check_crash(before: Vector3) -> void:
	if _crash_cd > 0.0:
		return
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		var impact := -before.dot(n)
		if c.get_collider() is Pawn:
			continue
		# a soft landing on flat ground is fine; a nose-first hit into a wall is not
		if participant == null and impact > 9.0 and before.length() > 12.0:
			# nobody at the controls: it goes down in flames
			destroy(last_attacker_id)
			return
		if impact > 12.0 and n.y < 0.75:
			var dmg := (impact - 10.0) * 4.0
			_crash_cd = 0.5
			_speed *= 0.4
			Fx.impact(c.get_position(), n, false)
			Sfx.play_at("crash", c.get_position())
			take_damage(dmg, last_attacker_id if participant == null else -1)
			# bounce away from the wall
			global_basis = Basis.looking_at(before.bounce(n).normalized() * Vector3(1, 0.3, 1) + Vector3(0, 0.001, 0), Vector3.UP)
			return


func _weapons(aim: Vector3) -> void:
	if input.fire and _gun_cd <= 0.0:
		_gun_cd = GUN_INTERVAL
		_gun_side = -_gun_side
		var m := global_transform * Vector3(_gun_side * 1.6, 0.92, -1.8)
		var target := aim_target()
		var dir := (target - m).normalized()
		var nose := -global_basis.z
		# guns are fixed forward-ish: allow a generous cone toward the crosshair
		if dir.angle_to(nose) > 0.3:
			target = m + nose.slerp(dir, 0.3 / dir.angle_to(nose)) * 300.0
		Combat.hitscan(self, m, target, 7.0, 0.015, 350.0, 1.5, true, 1.6)
		Fx.muzzle(m, nose, 0.5)
		Sfx.weapon("plane_gun", m, self)
	if input.alt_fire and _bomb_cd <= 0.0:
		_bomb_cd = BOMB_COOLDOWN
		var p := Projectile.new()
		p.visual_kind = "bomb"
		p.setup(global_position + Vector3.DOWN * 0.3, velocity * 0.8 + Vector3.DOWN * 2.0, self)
		p.gravity_scale = 1.0
		p.damage = 40.0
		p.splash_radius = 7.0
		p.blast_sound = "explo_bomb"
		p.splash_damage = 85.0
		p.knockback = 16.0
		p.lifetime = 8.0
		var vis := Node3D.new()
		p.add_child(vis)
		p.visual = vis
		var bomb := MeshGen.capsule(0.3, 1.2, Mats.plastic(Color(0.2, 0.2, 0.22), 0.4), Vector3.ZERO, vis)
		bomb.rotation.x = PI * 0.5
		MeshGen.rbox(Vector3(0.7, 0.05, 0.3), 0.02, Mats.plastic(Color(0.95, 0.3, 0.3)), Vector3(0, 0, 0.55), vis)
		Game.match_node.add_projectile(p)
		Sfx.weapon("bomb_release", global_position, self)


func _animate(_delta: float) -> void:
	if not alive:
		return
	if not Game.is_authority():
		_airborne = not grounded() or velocity.length() > 15.0
		_speed = velocity.length()
	if _ring:
		_ring.visible = awake and not _airborne


func _hit_react(amount: float, dir: Vector3) -> void:
	var k := clampf(amount / 40.0, 0.1, 1.0)
	_roll_spring.kick((1.0 if dir.x <= 0.0 else -1.0) * 3.0 * k)
	_face.hurt = minf(_face.hurt + k, 1.0)


func _pose(dt: float) -> void:
	if not alive:
		return
	_t += dt
	var near := anim_lod == AnimLod.NEAR
	var xf := get_global_transform_interpolated()
	var fwd := -xf.basis.z
	var yaw := atan2(-fwd.x, -fwd.z)
	var pitch := asin(clampf(fwd.y, -1.0, 1.0))
	if not _have_prev:
		_prev_yaw_v = yaw
		_prev_pitch = pitch
		_have_prev = true
	var yaw_rate := wrapf(yaw - _prev_yaw_v, -PI, PI) / maxf(dt, 0.001)
	_pitch_rate = AnimMath.damp(_pitch_rate, (pitch - _prev_pitch) / maxf(dt, 0.001), 0.06, dt)
	_prev_yaw_v = yaw
	_prev_pitch = pitch
	var spd := velocity.length()
	# bank into turns (coordinated turn: tan(bank) ~ v * yaw_rate / g), a little overshoot on roll-out
	var bank_goal := 0.0
	if _airborne:
		bank_goal = clampf(-atan(spd * yaw_rate / 40.0), -0.85, 0.85)
	var roll := _roll_spring.step(bank_goal, dt)
	var wobble := 0.0
	if _airborne and near:
		wobble = AnimMath.noise1(_t * 1.3, 3.0) * 0.03 # light turbulence
	var taxi_bump := 0.0
	if not _airborne and spd > 1.0:
		taxi_bump = sin(_t * 23.0) * 0.012 * clampf(spd / 15.0, 0.0, 1.0)
	_body.rotation = Vector3(taxi_bump + wobble * 0.5, 0.0, roll + wobble)
	# propeller: rpm follows the throttle; a blur disc above ~10 turns a second
	var rpm_goal := 0.0
	if awake:
		rpm_goal = 6.0 + spd * 0.9 + (8.0 if input.sprint else 0.0)
	elif spd > 2.0:
		rpm_goal = spd * 0.6 # windmilling
	_rpm = AnimMath.damp(_rpm, rpm_goal, 0.35, dt)
	_prop_angle = fposmod(_prop_angle + _rpm * TAU * dt * 0.25, TAU)
	_prop.rotation.z = _prop_angle
	var blur := _rpm > 9.0
	_blades.visible = not blur
	_disc.visible = blur
	# control surfaces from the motion (works for any pilot, and on clients)
	var ail := clampf(-yaw_rate * 0.35 + (roll - bank_goal) * 0.6, -0.5, 0.5) if _airborne else 0.0
	_ailerons[0].rotation.x = ail
	_ailerons[1].rotation.x = -ail
	var elev := clampf(_pitch_rate * 0.5 + (input.aim_pitch - pitch) * 0.6 * (1.0 if participant else 0.0), -0.5, 0.5)
	_elevator.rotation.x = AnimMath.damp(_elevator.rotation.x, elev, 0.05, dt)
	_rudder.rotation.y = AnimMath.damp(_rudder.rotation.y, clampf(yaw_rate * 0.4, -0.5, 0.5), 0.05, dt)
	# landing gear: up in flight, down near the ground / when slow
	var want_down := 1.0 if (not _airborne or spd < 14.0) else 0.0
	_gear_down = move_toward(_gear_down, want_down, dt / 0.7)
	var g := AnimMath.smoother01(_gear_down)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_gear[i].rotation = Vector3(0.0, 0.0, side * (1.0 - g) * 1.45)
		_gear_wheels[i].rotation.x = 0.0
	if not _airborne:
		_wheel_roll += velocity.dot(fwd) * dt / 0.3
	for w in _gear_wheels:
		w.rotation.x = -_wheel_roll
	# face
	if near:
		_face.awake = awake
		_face.focus = 1.0 if input.fire and awake else 0.0
		_face.tired = clampf(1.0 - health_ratio() * 2.0, 0.0, 1.0)
		var look: Variant = null
		if awake:
			look = Vector2(clampf(-yaw_rate * 0.8 + wrapf(input.aim_yaw - yaw, -PI, PI) * -1.0, -1, 1), clampf((input.aim_pitch - pitch) * 1.5, -1, 1))
		_face.update(dt, look)


func ammo_text() -> String:
	var b := "BOMB READY" if _bomb_cd <= 0.0 else "BOMB %d%%" % int((1.0 - _bomb_cd / BOMB_COOLDOWN) * 100.0)
	return "%s   BOOST %d%%" % [b, int(_boost * 100.0)]


# --- death -------------------------------------------------------------------------------------

## Shot down: the plane keeps flying a moment, rolls over and spirals in trailing smoke, the propeller
## breaks away, and it bursts apart where it hits the ground (or after a few seconds).
func death_time() -> float:
	return 3.0 if not grounded() else 1.2


func death_face() -> Face:
	return _face


func _death_rig() -> Dictionary:
	var d := super._death_rig()
	d.box = Vector3(6.0, 1.3, 5.6)
	d.center = Vector3(0, 1.2, 0)
	d.lin = velocity * 0.9 + Vector3.UP * 2.0
	d.ang = -global_basis.z * randf_range(3.0, 5.0) * (1.0 if randf() < 0.5 else -1.0) + global_basis.x * -0.8
	d.mass = 1.0
	d.bounce = 0.2
	return d


var _die_prop := false


func _death_pose(dt: float, t: float) -> void:
	_blades.rotation.z += dt * 30.0 * maxf(1.0 - t * 0.8, 0.0)
	if not _die_prop and t > 0.45:
		_die_prop = true
		drop_part(_prop, -global_basis.z * 6.0 + Vector3.UP * 3.0)
	# crashes into the floor / furniture: break apart right there
	if t > 0.35 and _corpse and _corpse.impact > 4.0:
		_break_up()


## First person: which of our own parts the driver sees (see ToyViewmodel).
func vm_spec() -> Dictionary:
	return {"mode": "world", "parts": [[_disc, 0.0]]}
