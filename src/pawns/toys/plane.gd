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
var _speed := 0.0
var _gun_cd := 0.0
var _bomb_cd := 0.0
var _gun_side := 1.0
var _roll := 0.0
var _pitch_vis := 0.0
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
	display_name = "Prop Plane"
	max_health = 160.0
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
	# fuselage
	var fus := MeshGen.capsule(0.85, 5.6, body, Vector3(0, 1.25, 0.1), model)
	fus.rotation.x = PI * 0.5
	fus.scale = Vector3(1.0, 1.0, 0.9)
	MeshGen.cylinder(0.86, 0.4, team, Vector3(0, 1.25, -1.9), model).rotation.x = PI * 0.5 # nose ring
	# cockpit canopy = the "eyes"
	var canopy := MeshGen.sphere(0.62, eye_material(), Vector3(0, 1.95, -0.6), model, 16)
	canopy.scale = Vector3(0.85, 0.65, 1.3)
	# wings
	MeshGen.rbox(Vector3(7.6, 0.24, 1.6), 0.12, body, Vector3(0, 1.0, -0.4), model)
	for side in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(1.6, 0.26, 1.62), 0.12, team, Vector3(side * 3.0, 1.01, -0.4), model) # wingtip stripes
		var gun := MeshGen.cylinder(0.08, 0.8, dark, Vector3(side * 1.6, 0.92, -1.3), model, -1.0, 8)
		gun.rotation.x = PI * 0.5
	# tail
	MeshGen.rbox(Vector3(2.8, 0.18, 0.9), 0.08, body, Vector3(0, 1.45, 2.55), model)
	MeshGen.rbox(Vector3(0.18, 1.2, 1.0), 0.08, team, Vector3(0, 2.0, 2.6), model)
	# landing gear
	for side in [-1.0, 1.0]:
		MeshGen.cylinder(0.06, 0.9, dark, Vector3(side * 0.9, 0.55, -0.7), model, -1.0, 6)
		var w := MeshGen.cylinder(0.3, 0.2, dark, Vector3(side * 0.9, 0.3, -0.7), model, -1.0, 12)
		w.rotation.z = PI * 0.5
	MeshGen.sphere(0.15, dark, Vector3(0, 0.75, 2.6), model, 8)
	# propeller
	_prop = Node3D.new()
	_prop.position = Vector3(0, 1.25, -2.25)
	model.add_child(_prop)
	MeshGen.sphere(0.32, Mats.plastic(Color(0.95, 0.25, 0.25), 0.3), Vector3.ZERO, _prop, 12).scale = Vector3(1, 1, 1.4)
	for i in 2:
		var blade := MeshGen.rbox(Vector3(0.28, 2.6, 0.08), 0.06, Mats.plastic(Color(0.3, 0.3, 0.32), 0.4), Vector3.ZERO, _prop)
		blade.rotation.z = i * PI * 0.5 + 0.3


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
		Sfx.play_at("plane_gun", m, -2.0)
	if input.alt_fire and _bomb_cd <= 0.0:
		_bomb_cd = BOMB_COOLDOWN
		var p := Projectile.new()
		p.visual_kind = "bomb"
		p.setup(global_position + Vector3.DOWN * 0.3, velocity * 0.8 + Vector3.DOWN * 2.0, self)
		p.gravity_scale = 1.0
		p.damage = 40.0
		p.splash_radius = 7.0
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
		Sfx.play_at("bomb_drop", global_position)


func _animate(delta: float) -> void:
	if not alive:
		return
	if not Game.is_authority():
		_airborne = not grounded() or velocity.length() > 15.0
		_speed = velocity.length()
		_yaw_rate = 0.0
	_prop.rotation.z += delta * (6.0 + _speed * 1.6)
	var target_roll := -_yaw_rate * 0.45 if _airborne else 0.0
	_roll = lerpf(_roll, target_roll, 1.0 - exp(-5.0 * delta))
	model.rotation.z = _roll
	if _ring:
		_ring.visible = awake and not _airborne


func ammo_text() -> String:
	var b := "BOMB READY" if _bomb_cd <= 0.0 else "BOMB %d%%" % int((1.0 - _bomb_cd / BOMB_COOLDOWN) * 100.0)
	return "%s   BOOST %d%%" % [b, int(_boost * 100.0)]
