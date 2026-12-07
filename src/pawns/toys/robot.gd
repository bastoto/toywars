extends WalkerToy
## Wind-up Robot: tin toy with a spinning key. Fire = laser eyes (precise beam, overheats).
## Alt (hold) = hover jets. Its wind-up key spins faster the more it moves.

const LASER_INTERVAL := 0.07
const LASER_DAMAGE := 5.5
const HEAT_PER_SHOT := 0.045
const COOL_RATE := 0.45
const HOVER_FUEL_USE := 0.5
const HOVER_REFILL := 0.3

var _body: Node3D
var _head: Node3D
var _key: Node3D
var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _jets: Array[MeshInstance3D] = []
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
	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.6, 1.5, 0)
		model.add_child(leg)
		MeshGen.rbox(Vector3(0.7, 1.2, 0.8), 0.15, tin, Vector3(0, -0.6, 0), leg)
		MeshGen.rbox(Vector3(0.9, 0.35, 1.3), 0.12, red, Vector3(0, -1.3, -0.15), leg) # feet
		_legs.append(leg)
	_body = Node3D.new()
	_body.position.y = 1.55
	model.add_child(_body)
	MeshGen.rbox(Vector3(2.4, 2.2, 1.7), 0.3, tin, Vector3(0, 1.1, 0), _body)
	MeshGen.rbox(Vector3(1.5, 1.2, 0.1), 0.15, team, Vector3(0, 1.2, -0.86), _body) # chest panel
	for i in 3:
		var dial := MeshGen.cylinder(0.14, 0.12, [red, gold, Mats.plastic(Color(0.3, 0.7, 0.95))][i], Vector3(-0.45 + i * 0.45, 1.25, -0.93), _body, -1.0, 12)
		dial.rotation.x = PI * 0.5
	for i in 4:
		MeshGen.sphere(0.07, gold, Vector3(-1.05 + (i % 2) * 2.1, 0.2 + (i / 2) * 1.8, -0.86), _body, 6) # rivets
	MeshGen.rbox(Vector3(2.5, 0.25, 1.8), 0.1, red, Vector3(0, 0.05, 0), _body) # belt
	# wind-up key on the back
	_key = Node3D.new()
	_key.position = Vector3(0, 1.3, 0.9)
	_body.add_child(_key)
	var shaft := MeshGen.cylinder(0.12, 0.7, gold, Vector3(0, 0, 0.35), _key, -1.0, 10)
	shaft.rotation.x = PI * 0.5
	for side in [-1.0, 1.0]:
		var wing := MeshGen.torus(0.25, 0.5, gold, Vector3(side * 0.45, 0, 0.75), _key)
		wing.rotation.z = PI * 0.5
		wing.rotation.y = PI * 0.5
	# hover jets under the body (visible flames only while hovering)
	for side in [-1.0, 1.0]:
		MeshGen.cylinder(0.25, 0.4, dark, Vector3(side * 0.7, -0.1, 0.4), _body, 0.18, 12)
		var flame := MeshGen.cylinder(0.05, 1.2, Mats.emissive(Color(0.4, 0.75, 1.0), 4.0), Vector3(side * 0.7, -0.85, 0.4), _body, 0.22, 10)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.visible = false
		flame.set_meta("no_merge", true)
		_jets.append(flame)
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 1.4, 1.9, 0)
		_body.add_child(arm)
		MeshGen.sphere(0.32, red, Vector3.ZERO, arm, 10)
		MeshGen.cylinder(0.2, 1.4, tin, Vector3(0, -0.75, 0), arm, -1.0, 10)
		var claw := MeshGen.torus(0.18, 0.36, dark, Vector3(0, -1.6, 0), arm)
		claw.rotation.x = PI * 0.5
		_arms.append(arm)
	_head = Node3D.new()
	_head.position.y = 2.25
	_body.add_child(_head)
	MeshGen.cylinder(0.3, 0.3, dark, Vector3(0, 0.12, 0), _head, -1.0, 12)
	MeshGen.rbox(Vector3(1.7, 1.3, 1.4), 0.32, tin, Vector3(0, 0.9, 0), _head)
	MeshGen.rbox(Vector3(1.35, 0.5, 0.1), 0.15, dark, Vector3(0, 1.0, -0.7), _head) # visor
	for side in [-1.0, 1.0]:
		var eye := Node3D.new()
		eye.position = Vector3(side * 0.36, 1.0, -0.76)
		_head.add_child(eye)
		MeshGen.sphere(0.17, eye_material(), Vector3.ZERO, eye, 12).scale = Vector3(1, 1, 0.5)
		_eyes.append(eye)
		MeshGen.cylinder(0.15, 0.3, red, Vector3(side * 0.95, 0.9, 0), _head, -1.0, 10).rotation.z = PI * 0.5 # ear bolts
	MeshGen.rbox(Vector3(0.9, 0.12, 0.08), 0.04, gold, Vector3(0, 0.55, -0.71), _head) # mouth grille
	MeshGen.cylinder(0.04, 0.8, dark, Vector3(0, 1.9, 0), _head, -1.0, 6)
	MeshGen.sphere(0.15, Mats.emissive(Color(1.0, 0.3, 0.25), 2.5), Vector3(0, 2.35, 0), _head, 8)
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
			Sfx.play_at("overheat", global_position)
		var eye := _eyes[0] if int(Time.get_ticks_msec() / 70) % 2 == 0 else _eyes[1]
		var from := eye.global_position
		var target := aim_target()
		var hit := Combat.hitscan(self, from, target, LASER_DAMAGE, 0.004, 300.0, 0.6, false, 0.5)
		var end: Vector3 = hit.position if not hit.is_empty() else from + (target - from).normalized() * 300.0
		Fx.tracer(from, end, true, Color(1.0, 0.25, 0.25, 0.9), 0.16)
		Sfx.play_at("laser", from, -4.0)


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
	var w := walk_cycle(delta, 1.2)
	var ratio := w.x
	# stiff tin-toy walk: legs swing without knees, body tilts side to side
	var swing := sin(_walk_phase) * 0.5 * ratio
	_legs[0].rotation.x = -swing
	_legs[1].rotation.x = swing
	_body.rotation.z = sin(_walk_phase) * 0.07 * ratio
	_body.position.y = 1.55 + absf(sin(_walk_phase)) * 0.1 * ratio - _land_squash * 0.2
	_key_spin += delta * (1.5 + ratio * 9.0)
	_key.rotation.z = _key_spin
	_head.rotation.x = clampf(input.aim_pitch * 0.6, -0.5, 0.5) if awake else 0.3
	var arm_aim := -PI * 0.5 + input.aim_pitch if (awake and input.fire) else swing * 0.8
	_arms[0].rotation.x = lerpf(_arms[0].rotation.x, arm_aim if awake and input.fire else -swing * 0.8, 0.3)
	_arms[1].rotation.x = lerpf(_arms[1].rotation.x, arm_aim, 0.3)
	for j in _jets:
		j.visible = _hovering
		j.scale = Vector3(1, 0.8 + randf() * 0.5, 1)
	if _beam_t > 0.0:
		_beam_t -= delta
		_beam_mat.albedo_color.a = clampf(_beam_t / 0.09, 0.0, 1.0) * 0.9
		if _beam_t <= 0.0:
			_beam.visible = false


func net_extra_bool() -> bool:
	return _hovering


func apply_net_extra(_v: Vector2, b: bool) -> void:
	_hovering = b


func ammo_text() -> String:
	var h := "OVERHEATED!" if _overheated else "LASER %d%%" % int(_heat * 100.0)
	return "%s   HOVER %d%%" % [h, int(_fuel * 100.0)]
