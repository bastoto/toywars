extends WalkerToy
## Wind-up Robot: tin toy with a spinning key. Fire = laser eyes (precise beam, overheats).
## Alt (hold) = hover jets. Its wind-up key spins faster the more it moves.
## Animation: a clockwork waddle with rigid legs: the planted leg pivots under the body (no sliding,
## the body bobs like an inverted pendulum) while the whole tin body rocks over the stance foot to
## swing the other leg through. Stiff arm swing, both arms point when firing, legs dangle while
## hovering; visor eyes with sliding shutters and roving lenses, a springy antenna.

const LASER_INTERVAL := 0.07
const LASER_DAMAGE := 5.5
const HEAT_PER_SHOT := 0.045
const COOL_RATE := 0.45
const HOVER_FUEL_USE := 0.5
const HOVER_REFILL := 0.3
const LEG_L := 1.5
const HIP_X := 0.6
const STEP_ANGLE := 0.42

var _root: Node3D
var _hips: Node3D
var _body: Node3D
var _head: Node3D
var _key: Node3D
var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _jets: Array[Node3D] = []
var _eyes: Array[Node3D] = []
var _laser_cd := 0.0
var _heat := 0.0
var _overheated := false
var _fuel := 1.0
var _hovering := false
var _beam: MeshInstance3D
var _beam_mat: StandardMaterial3D
var _beam_t := 0.0
var _key_spin := 0.0
var _face := Face.new()
var _antenna: Pendulum
var _phase := 0.0
var _moving := 0.0
var _hover_w := Spring.new(2.5, 0.6)
var _fire_w := Spring.new(4.0, 0.8)
var _client_laser_t := 0.0
var _prev_yaw := 0.0
var _step_side := -1


func _init() -> void:
	super._init()
	body_mass = 0.9
	kind = "robot"
	display_name = "Wind-up Robot"
	max_health = 280.0
	fps_anchor = Vector3(0, 4.9, -0.8)
	tps_pivot = Vector3(0, 5.6, 0)
	tps_distance = 7.5
	tps_shoulder = 1.0
	possess_radius = 4.0
	eject_height = 6.4
	walk_speed = 7.0
	run_speed = 9.5
	jump_velocity = 9.0
	step_height = 1.1
	bot_range = 22.0
	anim_size = 5.2


func _build() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.6, 5.2, 2.0)
	col.shape = box
	col.position.y = 2.6
	add_child(col)
	var tin := body_material(Color(0.62, 0.68, 0.78), 0.28)
	tin.metallic = 0.55
	var red := Mats.plastic(Color(0.9, 0.22, 0.2), 0.3)
	var team := team_material(0.3)
	var dark := Mats.metal(Color(0.25, 0.25, 0.28), 0.4)
	var gold := Mats.metal(Color(0.95, 0.78, 0.35), 0.25)
	_root = WalkerToy.pivot(model, Vector3.ZERO)
	_hips = WalkerToy.pivot(_root, Vector3(0, LEG_L, 0))
	for side in [-1.0, 1.0]:
		var leg := WalkerToy.pivot(_hips, Vector3(side * HIP_X, 0.0, 0))
		MeshGen.sphere(0.36, dark, Vector3.ZERO, leg, 10) # hip joint
		MeshGen.rbox(Vector3(0.7, 1.2, 0.8), 0.15, tin, Vector3(0, -0.6, 0), leg)
		MeshGen.rbox(Vector3(0.9, 0.35, 1.3), 0.12, red, Vector3(0, -1.3, -0.15), leg) # feet
		_legs.append(leg)
	_body = WalkerToy.pivot(_hips, Vector3(0, 0.05, 0))
	MeshGen.rbox(Vector3(2.4, 2.2, 1.7), 0.3, tin, Vector3(0, 1.1, 0), _body)
	MeshGen.rbox(Vector3(1.5, 1.2, 0.1), 0.15, team, Vector3(0, 1.2, -0.86), _body) # chest panel
	Livery.add(_body, "hazard", Vector2(1.7, 0.21), Vector3(0, 0.42, -0.865), Vector3(0, PI, 0))
	for i in 3:
		var dial := MeshGen.cylinder(0.14, 0.12, [red, gold, Mats.plastic(Color(0.3, 0.7, 0.95))][i], Vector3(-0.45 + i * 0.45, 1.25, -0.93), _body, -1.0, 12)
		dial.rotation.x = PI * 0.5
	for i in 4:
		MeshGen.sphere(0.07, gold, Vector3(-1.05 + (i % 2) * 2.1, 0.2 + (i / 2) * 1.8, -0.86), _body, 6) # rivets
	MeshGen.rbox(Vector3(2.5, 0.25, 1.8), 0.1, red, Vector3(0, 0.05, 0), _body) # belt
	# wind-up key on the back
	_key = WalkerToy.pivot(_body, Vector3(0, 1.3, 0.9))
	var shaft := MeshGen.cylinder(0.12, 0.7, gold, Vector3(0, 0, 0.35), _key, -1.0, 10)
	shaft.rotation.x = PI * 0.5
	for side in [-1.0, 1.0]:
		var wing := MeshGen.torus(0.25, 0.5, gold, Vector3(side * 0.45, 0, 0.75), _key)
		wing.rotation.z = PI * 0.5
		wing.rotation.y = PI * 0.5
	# hover jets under the body (flames shown only while hovering)
	for side in [-1.0, 1.0]:
		MeshGen.cylinder(0.25, 0.4, dark, Vector3(side * 0.7, -0.1, 0.4), _body, 0.18, 12)
		var jet := WalkerToy.pivot(_body, Vector3(side * 0.7, -0.3, 0.4))
		var flame := MeshGen.cylinder(0.05, 1.2, Mats.emissive(Color(0.4, 0.75, 1.0), 4.0), Vector3(0, -0.55, 0), jet, 0.22, 10)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		jet.visible = false
		_jets.append(jet)
	for side in [-1.0, 1.0]:
		var arm := WalkerToy.pivot(_body, Vector3(side * 1.4, 1.9, 0))
		MeshGen.sphere(0.32, red, Vector3.ZERO, arm, 10)
		MeshGen.cylinder(0.2, 1.4, tin, Vector3(0, -0.75, 0), arm, -1.0, 10)
		var claw := MeshGen.torus(0.18, 0.36, dark, Vector3(0, -1.6, 0), arm)
		claw.rotation.x = PI * 0.5
		_arms.append(arm)
	_head = WalkerToy.pivot(_body, Vector3(0, 2.25, 0))
	MeshGen.cylinder(0.3, 0.3, dark, Vector3(0, 0.12, 0), _head, -1.0, 12)
	MeshGen.rbox(Vector3(1.7, 1.3, 1.4), 0.32, tin, Vector3(0, 0.9, 0), _head)
	MeshGen.rbox(Vector3(1.35, 0.5, 0.1), 0.15, dark, Vector3(0, 1.0, -0.7), _head) # visor
	var lids: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		var eye := WalkerToy.pivot(_head, Vector3(side * 0.36, 1.0, -0.76))
		MeshGen.sphere(0.17, eye_material(), Vector3.ZERO, eye, 12).scale = Vector3(1, 1, 0.5)
		_eyes.append(eye)
		var lid := WalkerToy.pivot(_head, Vector3(side * 0.36, 1.22, -0.8))
		MeshGen.rbox(Vector3(0.5, 0.44, 0.06), 0.04, tin, Vector3(0, -0.22, 0), lid) # sliding shutter
		lids.append(lid)
		MeshGen.cylinder(0.15, 0.3, red, Vector3(side * 0.95, 0.9, 0), _head, -1.0, 10).rotation.z = PI * 0.5 # ear bolts
	var mouth := WalkerToy.pivot(_head, Vector3(0, 0.55, -0.71))
	MeshGen.rbox(Vector3(0.9, 0.12, 0.08), 0.04, gold, Vector3.ZERO, mouth) # mouth grille
	# springy antenna with a blinking bulb
	var ant := WalkerToy.pivot(_head, Vector3(0, 1.55, 0))
	MeshGen.cylinder(0.04, 0.45, dark, Vector3(0, 0.22, 0), ant, -1.0, 6)
	var ant2 := WalkerToy.pivot(ant, Vector3(0, 0.45, 0))
	MeshGen.cylinder(0.035, 0.4, dark, Vector3(0, 0.2, 0), ant2, -1.0, 6)
	MeshGen.sphere(0.15, Mats.emissive(Color(1.0, 0.3, 0.25), 2.5), Vector3(0, 0.42, 0), ant2, 8)
	_antenna = Pendulum.new().setup([ant, ant2] as Array[Node3D], 2.6, 0.12)
	_antenna.gravity_w = 0.0
	_antenna.inertia = 1.5
	_antenna.stiffness = 0.0
	_face.setup(lids, _eyes, [], mouth)
	_face.lid_open = 0.06
	_face.pupil_range = Vector2(0.12, 0.05)
	# laser beam (shared visual, stretched each shot)
	_beam_mat = Mats.fx(Color(1.0, 0.25, 0.25, 0.9), true)
	_beam = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, 0.12, 1.0)
	_beam.mesh = bm
	_beam.material_override = _beam_mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.visible = false
	_beam.top_level = true
	add_child(_beam)


func _gravity_scale() -> float:
	return 0.25 if _hovering else 1.0


func _abilities(delta: float) -> void:
	_laser_cd -= delta
	# heat
	_heat = maxf(_heat - COOL_RATE * delta * (0.4 if input.fire and not _overheated else 1.0), 0.0)
	if _overheated and _heat <= 0.25:
		_overheated = false
	# hover
	_hovering = input.alt_fire and _fuel > 0.02 and not is_on_floor()
	if input.alt_fire and is_on_floor() and _fuel > 0.2:
		velocity.y = 6.0 # lift off
		_hovering = true
	if _hovering:
		_fuel = maxf(_fuel - HOVER_FUEL_USE * delta, 0.0)
		velocity.y = move_toward(velocity.y, 2.5, 30.0 * delta)
	elif is_on_floor():
		_fuel = minf(_fuel + HOVER_REFILL * delta, 1.0)
	if input.fire and not _overheated and _laser_cd <= 0.0:
		_laser_cd = LASER_INTERVAL
		_heat += HEAT_PER_SHOT
		if _heat >= 1.0:
			_overheated = true
			Sfx.weapon("robot_overheat", global_position, self)
		var eye := _eyes[0] if int(Time.get_ticks_msec() / 70) % 2 == 0 else _eyes[1]
		var from := eye.global_position
		var target := aim_target()
		var hit := Combat.hitscan(self, from, target, LASER_DAMAGE, 0.004, 300.0, 0.6, false, 0.5)
		var end: Vector3 = hit.position if not hit.is_empty() else from + (target - from).normalized() * 300.0
		Fx.tracer(from, end, true, Color(1.0, 0.25, 0.25, 0.9), 0.16)
		Sfx.weapon("robot_laser", from, self)


func _show_beam(from: Vector3, to: Vector3) -> void:
	var len := from.distance_to(to)
	if len < 0.3:
		return
	_beam.visible = true
	_beam_t = 0.09
	var up := Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT
	_beam.global_transform = Transform3D(Basis.looking_at(to - from, up).scaled(Vector3(1, 1, len)), (from + to) * 0.5)


func _animate(delta: float) -> void:
	if not alive:
		return
	if _beam_t > 0.0:
		_beam_t -= delta
		_beam_mat.albedo_color.a = clampf(_beam_t / 0.09, 0.0, 1.0) * 0.9
		if _beam_t <= 0.0:
			_beam.visible = false


func _pose(dt: float) -> void:
	if not alive:
		return
	_anim_t += dt
	var near := anim_lod == AnimLod.NEAR
	var xf := get_global_transform_interpolated()
	var on_floor := grounded()
	var lv := xf.basis.inverse() * Vector3(velocity.x, 0, velocity.z)
	var spd := lv.length()
	var yaw := atan2(xf.basis.z.x, xf.basis.z.z)
	var yaw_rate := wrapf(yaw - _prev_yaw, -PI, PI) / maxf(dt, 0.001)
	_prev_yaw = yaw
	var dip := landing_dip(dt)
	var fl := _flinch.step(Vector3.ZERO, dt)
	var hover := clampf(_hover_w.step(1.0 if _hovering else 0.0, dt), 0.0, 1.0)
	var firing := awake and (input.fire and not _overheated)
	var fire_w := clampf(_fire_w.step(1.0 if firing else 0.0, dt), 0.0, 1.0)
	# --- clockwork waddle: distance-driven, the planted leg pivots under the hips without sliding
	var step := 2.0 * LEG_L * sin(STEP_ANGLE)
	var shuffle := clampf(absf(yaw_rate) * 0.4, 0.0, 1.2) # turning on the spot: little shuffle steps
	var drive := spd + shuffle
	var want_move := AnimMath.band(drive, 0.3, 1.5) if on_floor else 0.0
	_moving = AnimMath.damp(_moving, want_move, 0.08, dt)
	if drive > 0.3 and on_floor:
		var before := _phase
		_phase = fposmod(_phase + drive * dt / (step * 2.0), 1.0)
		if (before < 0.5) != (_phase < 0.5) and near:
			Sfx.play_at("step", global_position, -9.0, 0.25, 40.0, false)
	var stance := 0 if _phase < 0.5 else 1
	var q := fposmod(_phase, 0.5) / 0.5                       # progress through this step
	var dir := 1.0 if lv.z <= 0.05 else -1.0                 # backing up reverses the swing
	var x := step * 0.5 * (1.0 - 2.0 * q) * dir               # planted foot: from in front to behind
	var th_stance := asin(clampf(x / LEG_L, -1.0, 1.0))
	var a := asin(step * 0.5 / LEG_L)
	var th_swing := lerpf(-a, a, AnimMath.smooth01(q)) * dir
	var amp := _moving
	var th := PackedFloat32Array([0.0, 0.0])
	th[stance] = th_stance * amp
	th[1 - stance] = th_swing * amp
	# body heave (inverted pendulum) + rock over the stance foot to lift the swing leg
	var heave := (LEG_L * (cos(th_stance) - 1.0)) * amp
	var rock := sin(q * PI) * 0.13 * amp * (1.0 if stance == 0 else -1.0)
	var idle_tick := sin(_anim_t * 6.0) * 0.012 * (1.0 - amp) if awake else 0.0
	# hover: legs together and dangling, slight swing
	if hover > 0.01 or not on_floor:
		var dangle := sin(_anim_t * 3.0) * 0.12
		th[0] = lerpf(th[0], -0.3 + dangle, maxf(hover, 0.6)) # legs trail back like a flying toy
		th[1] = lerpf(th[1], -0.3 - dangle, maxf(hover, 0.6))
		rock *= 1.0 - hover
		heave *= 1.0 - hover
	var pivot := Vector3((-HIP_X if stance == 0 else HIP_X), 0.0, 0.0)
	var hips_xf := Transform3D(Basis.IDENTITY, pivot) * Transform3D(Basis(Vector3.BACK, -rock), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot)
	hips_xf = hips_xf * Transform3D(Basis.IDENTITY, Vector3(0, LEG_L + heave + dip * 0.15 + (0.0 if awake else -0.08), 0))
	_hips.transform = hips_xf
	for i in 2:
		_legs[i].rotation = Vector3(th[i], 0.0, (1 - 2 * i) * hover * -0.05)
	# --- body: counter-rock a bit (keeps the head steadier), lean, flinch
	var lean := clampf(-lv.z * (0.012 + hover * 0.025), -0.08, 0.12 + hover * 0.15) + idle_tick
	_body.rotation = Vector3(-lean + fl.x - fire_w * 0.06 + (0.1 if not awake else 0.0), fl.y, rock * -0.35 + fl.z)
	# --- arms: stiff swing; both point forward (aimed) while firing; out to the sides when hovering
	var pitch := input.aim_pitch if awake else 0.0
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var swing := (th[i] * -1.3) if awake else 0.0
		var rx := lerpf(swing, PI * 0.5 + pitch, fire_w)
		var rz := side * lerpf(0.06, 0.0, fire_w)
		if hover > 0.01:
			rx = lerpf(rx, 0.5, hover * (1.0 - fire_w))
			rz = lerpf(rz, side * 1.25, hover * (1.0 - fire_w))
		if not awake:
			rx = 0.05
			rz = side * 0.12
		var jitter := (randf_range(-0.03, 0.03) if firing else 0.0)
		_arms[i].rotation = Vector3(rx + jitter, 0.0, rz)
	# --- head follows the aim; recoil jitter while lasering; droops asleep
	_head.rotation = Vector3(clampf(pitch * 0.6, -0.5, 0.5) + (randf_range(-0.015, 0.015) if firing else 0.0) + (-0.3 if not awake else 0.0),
		0.0, (0.12 if not awake else 0.0) - rock * 0.4)
	# --- wind-up key: ticks over when idle, whirs when walking, stops asleep
	if awake:
		_key_spin += dt * (1.5 + _moving * 9.0 + hover * 6.0)
	_key.rotation.z = floorf(_key_spin * 4.0) / 4.0 if _moving < 0.2 else _key_spin
	# --- jets
	for j in _jets:
		j.visible = hover > 0.3
		j.scale = Vector3(1, 0.8 + randf() * 0.5, 1)
	if near:
		_antenna.update(xf * model_xf(_head), dt)
		_face.awake = awake
		_face.focus = fire_w
		_face.tired = clampf(1.0 - health_ratio() * 2.0, 0.0, 1.0) + (0.6 if _overheated else 0.0)
		_face.update(dt, Vector2(0.0, clampf(pitch, -1, 1)) if awake else null)


func _hit_react(amount: float, dir: Vector3) -> void:
	super._hit_react(amount, dir)
	_face.hurt = minf(_face.hurt + amount / 40.0 + 0.3, 1.0)
	_antenna.kick(Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)))


func net_extra_bool() -> bool:
	return _hovering


func apply_net_extra(_v: Vector2, b: bool) -> void:
	_hovering = b


func ammo_text() -> String:
	var h := "OVERHEATED!" if _overheated else "LASER %d%%" % int(_heat * 100.0)
	return "%s   HOVER %d%%" % [h, int(_fuel * 100.0)]


# --- death -------------------------------------------------------------------------------------

## Wind-up robot runs down: it keeps marching on the spot, slower and slower as the key stops
## turning, its head sags, then it tips over stiffly and the key pops out with a boing.
const DIE_TIP := 1.1


func death_time() -> float:
	return 2.0


func death_face() -> Face:
	return _face


func _death_rig() -> Dictionary:
	var d := super._death_rig()
	d.late = true
	d.mass = 0.6
	return d


func _death_begin() -> void:
	Sfx.play_at("clockwork", global_position + Vector3.UP * 2.0, -2.0, 0.05, 70.0, false)
	_die_phase = 0.0


var _die_phase := 0.0
var _die_tipped := false


func _death_pose(dt: float, t: float) -> void:
	var run := 1.0 - AnimMath.smooth01(t / DIE_TIP)          # the spring runs down
	_die_phase += dt * TAU * 1.6 * run
	var sw := sin(_die_phase) * 0.42 * run
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_legs[i].rotation = Vector3(sw * side, 0, 0)
		_arms[i].rotation = Vector3(-sw * side * 0.8, 0, side * 0.12)
	_key.rotation.z += dt * 9.0 * run
	_body.rotation = Vector3(0.05 + (1.0 - run) * 0.2, 0, sin(_die_phase) * 0.06 * run)
	_head.rotation = Vector3((1.0 - run) * 0.45, 0, 0)
	if t >= DIE_TIP and not _die_tipped:
		_die_tipped = true
		var fwd := -global_basis.z
		start_corpse(fwd * 1.5 + Vector3.UP * 0.5, Vector3.UP.cross(fwd) * 2.2)
		drop_part(_key, Vector3.UP * 7.0 - fwd * 2.0)
		Sfx.play_at("key_pop", global_position + Vector3.UP * 2.5, 0.0, 0.1, 60.0, false)


## First person: which of our own parts the driver sees (see ToyViewmodel).
func vm_spec() -> Dictionary:
	return {"parts": [[_arms[0], -1.0], [_arms[1], 1.0]], "anchor": _body, "aim_w": 0.8,
		"offset": Vector3(0, 0.8, -1.2), "inward": 0.5}
