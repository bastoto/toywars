extends WalkerToy
## Teddy Bear: huge health, slow. Fire = big alternating punches (melee). Alt = ground slam shockwave.

const PUNCH_INTERVAL := 0.42
const PUNCH_RANGE := 4.6
const PUNCH_DAMAGE := 34.0
const SLAM_COOLDOWN := 6.0
const SLAM_RADIUS := 8.0

var _body: Node3D
var _head: Node3D
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _punch_cd := 0.0
var _punch_side := 0
var _punch_anim := [0.0, 0.0]
var _slam_cd := 0.0
var _slam_state := 0      ## 0 idle, 1 rising, 2 falling
var _fur: StandardMaterial3D


func _init() -> void:
	super._init()
	body_mass = 0.5
	kind = "teddy"
	display_name = "Teddy Bear"
	max_health = 480.0
	fps_anchor = Vector3(0, 5.2, -1.1)
	tps_pivot = Vector3(0, 6.2, 0)
	tps_distance = 8.5
	tps_shoulder = 1.2
	possess_radius = 4.5
	eject_height = 7.0
	walk_speed = 6.5
	run_speed = 9.0
	jump_velocity = 9.5
	step_height = 1.3
	bot_range = 3.0
	ram_damage_scale = 0.0


func _build() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.6
	cap.height = 6.0
	col.shape = cap
	col.position.y = 3.0
	add_child(col)
	var tint := Color(0.72, 0.5, 0.32)
	_fur = Mats.textured("", "res://assets/textures/knitted_fleece/normal.jpg", "res://assets/textures/knitted_fleece/rough.jpg", 0.25, tint).duplicate()
	_fur.normal_scale = 1.4
	_fur.uv1_world_triplanar = false # object space: fur doesn't swim while walking
	_fur.uv1_scale = Vector3.ONE * 0.9
	_fur.rim_enabled = true
	_fur.rim = 0.5
	_fur.rim_tint = 0.3
	register_flash_material(_fur)
	var fur := _fur
	var light: StandardMaterial3D = _fur.duplicate()
	light.albedo_color = Color(0.95, 0.82, 0.62)
	var dark := Mats.plastic(Color(0.12, 0.08, 0.06), 0.25)
	var bow := team_material(0.4)
	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.8, 1.3, 0)
		model.add_child(leg)
		MeshGen.capsule(0.65, 1.9, fur, Vector3(0, -0.55, 0), leg)
		var foot := MeshGen.sphere(0.5, light, Vector3(0, -1.05, -0.45), leg, 14)
		foot.scale = Vector3(1, 0.5, 0.15)
		_legs.append(leg)
	_body = Node3D.new()
	_body.position.y = 1.5
	model.add_child(_body)
	MeshGen.sphere(1.6, fur, Vector3(0, 1.1, 0), _body, 24).scale = Vector3(1.0, 1.1, 0.9)
	MeshGen.sphere(1.05, light, Vector3(0, 0.95, -1.0), _body, 20).scale = Vector3(1.0, 1.1, 0.45) # tummy
	# bow tie (team colour)
	for side in [-1.0, 1.0]:
		var b := MeshGen.sphere(0.4, bow, Vector3(side * 0.38, 2.42, -0.95), _body, 12)
		b.scale = Vector3(1.0, 0.7, 0.45)
	MeshGen.sphere(0.2, bow, Vector3(0, 2.42, -1.05), _body, 10)
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 1.45, 2.05, 0)
		_body.add_child(arm)
		MeshGen.capsule(0.52, 2.2, fur, Vector3(0, -0.8, 0), arm)
		var paw := MeshGen.sphere(0.42, light, Vector3(0, -1.75, -0.15), arm, 12)
		paw.scale = Vector3(1, 0.7, 0.9)
		_arms.append(arm)
	_head = Node3D.new()
	_head.position.y = 2.9
	_body.add_child(_head)
	MeshGen.sphere(1.2, fur, Vector3(0, 0.75, 0), _head, 24)
	MeshGen.sphere(0.52, light, Vector3(0, 0.5, -0.95), _head, 16).scale = Vector3(1.1, 0.8, 0.7) # snout
	MeshGen.sphere(0.2, dark, Vector3(0, 0.68, -1.35), _head, 10).scale = Vector3(1.3, 0.9, 0.8) # nose
	for side in [-1.0, 1.0]:
		MeshGen.sphere(0.5, fur, Vector3(side * 0.95, 1.65, 0.05), _head, 14).scale = Vector3(1, 1, 0.55)
		MeshGen.sphere(0.3, light, Vector3(side * 0.95, 1.65, -0.12), _head, 12).scale = Vector3(1, 1, 0.3)
		# button eyes: shiny black, glowing team colour when awake
		MeshGen.sphere(0.2, eye_material(), Vector3(side * 0.42, 1.05, -1.0), _head, 12).scale = Vector3(1, 1, 0.45)
	# stitched patch on the tummy
	MeshGen.rbox(Vector3(0.5, 0.5, 0.06), 0.08, Mats.plastic(Color(0.4, 0.65, 0.95), 0.7), Vector3(0.45, 0.7, -1.47), _body).rotation.z = 0.3


func _knockback_scale() -> float:
	return 0.25


func _abilities(delta: float) -> void:
	_punch_cd -= delta
	_slam_cd -= delta
	if _slam_state == 1 and velocity.y <= 0.0:
		_slam_state = 2
	if _slam_state == 2:
		velocity.y -= gravity * 2.0 * delta
		if is_on_floor():
			_slam_state = 0
			var aid := participant.id if participant else -1
			Combat.explode(Game.match_node, global_position + Vector3.UP * 0.5, SLAM_RADIUS, 55.0, aid, 16.0, 0.6)
			Fx.burst(global_position, Color(0.95, 0.82, 0.62), 2.0)
			Sfx.play_at("slam", global_position, 3.0)
	if input.fire and _punch_cd <= 0.0 and _slam_state == 0:
		_punch_cd = PUNCH_INTERVAL
		_punch_side = 1 - _punch_side
		_punch_anim[_punch_side] = 1.0
		_do_punch()
	if input.alt_fire and _slam_cd <= 0.0 and is_on_floor():
		_slam_cd = SLAM_COOLDOWN
		_slam_state = 1
		velocity.y = 11.0
		Sfx.play_at("whoosh", global_position)


func _do_punch() -> void:
	var origin := global_position + Vector3.UP * 3.0
	var fwd := input.aim_dir()
	var space := get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = 2.2
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, origin + fwd * (PUNCH_RANGE * 0.6))
	params.collision_mask = Layers.PAWNS | Layers.PROPS
	params.exclude = _exclude_rids()
	var hit_any := false
	for r in space.intersect_shape(params, 8):
		var o: Object = r.collider
		if o is PhysicsProp:
			(o as PhysicsProp).hit(PUNCH_DAMAGE, (fwd + Vector3.UP * 0.3).normalized() * 28.0, (o as PhysicsProp).global_position, participant.id if participant else -1)
			hit_any = true
		elif o is Pawn and o != self:
			var v := o as Pawn
			var aid := participant.id if participant else -1
			if Combat.deal(v, PUNCH_DAMAGE, aid, v.global_position + Vector3.UP, (fwd + Vector3.UP * 0.5).normalized() * 15.0):
				hit_any = true
				Fx.impact(v.global_position + Vector3.UP * 1.2, -fwd, true)
	Sfx.play_at("punch" if hit_any else "swing", origin)


func _animate(delta: float) -> void:
	if not alive:
		return
	var w := walk_cycle(delta, 0.7)
	var ratio := w.x
	var swing := sin(_walk_phase) * 0.55 * ratio
	_legs[0].rotation.x = lerpf(_legs[0].rotation.x, -swing, 0.3)
	_legs[1].rotation.x = lerpf(_legs[1].rotation.x, swing, 0.3)
	# waddle: whole body rocks side to side
	_body.rotation.z = sin(_walk_phase) * 0.12 * ratio
	_body.position.y = 1.5 + absf(sin(_walk_phase)) * 0.12 * ratio - _land_squash * 0.25
	_body.scale = Vector3(1.0 + _land_squash * 0.1, 1.0 - _land_squash * 0.12, 1.0 + _land_squash * 0.1)
	_head.rotation.x = input.aim_pitch * 0.3 if awake else 0.35
	_head.rotation.z = -_body.rotation.z * 0.5
	for i in 2:
		_punch_anim[i] = move_toward(_punch_anim[i], 0.0, delta * 3.5)
		var p: float = _punch_anim[i]
		var base := -1.6 * pow(p, 0.5) if p > 0.0 else (swing if i == 1 else -swing) * 0.6
		if _slam_state != 0:
			base = -2.6
		elif not awake:
			base = 0.0
		_arms[i].rotation.x = lerpf(_arms[i].rotation.x, base + input.aim_pitch * p, 0.5)
		_arms[i].rotation.z = (0.25 if i == 0 else -0.25) if awake else (0.5 if i == 0 else -0.5)


func ammo_text() -> String:
	return "GROUND SLAM READY" if _slam_cd <= 0.0 else "GROUND SLAM %d%%" % int((1.0 - _slam_cd / SLAM_COOLDOWN) * 100.0)
