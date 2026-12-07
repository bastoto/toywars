extends WalkerToy
## Glam Doll: tall, fast and agile. Double jump. Fire = sparkle wand bolts. Alt = flying high-kick dash.

const BOLT_INTERVAL := 0.22
const KICK_COOLDOWN := 3.5
const KICK_TIME := 0.38
const KICK_SPEED := 26.0

var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _pony: Node3D
var _legs: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _arm_l: Node3D
var _arm_r: Node3D
var _wand_tip: Node3D
var _bolt_cd := 0.0
var _kick_cd := 0.0
var _kick_t := 0.0
var _kick_dir := Vector3.ZERO
var _kick_hit := {}
var _cast := 0.0


func _init() -> void:
	super._init()
	body_mass = 0.25
	kind = "doll"
	display_name = "Glam Doll"
	max_health = 200.0
	fps_anchor = Vector3(0, 5.9, -0.35)
	tps_pivot = Vector3(0, 6.4, 0)
	tps_distance = 7.5
	tps_shoulder = 1.1
	possess_radius = 3.8
	eject_height = 7.2
	walk_speed = 9.5
	run_speed = 13.5
	jump_velocity = 12.5
	max_jumps = 2
	step_height = 1.2
	bot_range = 15.0


func _build() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.75
	cap.height = 6.6
	col.shape = cap
	col.position.y = 3.3
	add_child(col)
	var skin := body_material(Color(1.0, 0.82, 0.72), 0.45)
	var dress := team_material(0.35)
	var pink := Mats.plastic(Color(1.0, 0.42, 0.72), 0.3)
	var hair := Mats.plastic(Color(1.0, 0.86, 0.38), 0.4)
	var white := Mats.plastic(Color(0.98, 0.98, 1.0), 0.3)
	_hips = Node3D.new()
	_hips.position.y = 3.05
	model.add_child(_hips)
	for side in [-1.0, 1.0]:
		var leg := WalkerToy.limb(_hips, Vector3(side * 0.28, 0, 0), 1.45, 0.2, skin)
		var knee := WalkerToy.limb(leg, Vector3(0, -1.5, 0), 1.3, 0.17, skin)
		MeshGen.rbox(Vector3(0.36, 0.3, 0.6), 0.12, pink, Vector3(0, -1.42, -0.12), knee) # shoe
		MeshGen.cylinder(0.05, 0.35, pink, Vector3(0, -1.55, 0.18), knee, -1.0, 6) # heel
		_legs.append(leg)
		_knees.append(knee)
	# skirt (team coloured)
	MeshGen.cylinder(1.25, 1.5, dress, Vector3(0, -0.15, 0), _hips, 0.5, 28)
	MeshGen.torus(1.12, 1.32, white, Vector3(0, -0.88, 0), _hips) # frill
	_torso = Node3D.new()
	_torso.position.y = 0.6
	_hips.add_child(_torso)
	MeshGen.capsule(0.52, 1.7, dress, Vector3(0, 0.55, 0), _torso).scale = Vector3(1.0, 1.0, 0.75)
	MeshGen.sphere(0.5, dress, Vector3(0, -0.15, 0), _torso, 16).scale = Vector3(1.0, 0.6, 0.8) # waist
	MeshGen.torus(0.32, 0.42, white, Vector3(0, 1.32, 0), _torso) # collar
	_head = Node3D.new()
	_head.position.y = 1.55
	_torso.add_child(_head)
	MeshGen.cylinder(0.14, 0.4, skin, Vector3(0, 0.1, 0), _head, -1.0, 10)
	MeshGen.sphere(0.62, skin, Vector3(0, 0.75, 0), _head, 24).scale = Vector3(0.92, 1.0, 0.95)
	# big cartoon eyes (glow when awake)
	for side in [-1.0, 1.0]:
		MeshGen.sphere(0.17, white, Vector3(side * 0.22, 0.8, -0.5), _head, 14).scale = Vector3(1, 1.2, 0.5)
		MeshGen.sphere(0.1, eye_material(), Vector3(side * 0.22, 0.78, -0.57), _head, 12).scale = Vector3(1, 1.2, 0.5)
		MeshGen.sphere(0.05, Mats.plastic(Color(1.0, 0.45, 0.5)), Vector3(side * 0.34, 0.6, -0.5), _head, 8) # blush
	MeshGen.sphere(0.07, Mats.plastic(Color(0.95, 0.3, 0.45), 0.2), Vector3(0, 0.48, -0.56), _head, 8).scale = Vector3(1.6, 0.7, 0.6)
	# hair: cap + fringe + ponytail
	MeshGen.sphere(0.68, hair, Vector3(0, 0.9, 0.08), _head, 24).scale = Vector3(1.0, 0.92, 1.0)
	MeshGen.sphere(0.4, hair, Vector3(-0.25, 1.2, -0.38), _head, 14).scale = Vector3(1.2, 0.5, 0.6)
	_pony = Node3D.new()
	_pony.position = Vector3(0, 1.2, 0.55)
	_head.add_child(_pony)
	MeshGen.sphere(0.18, pink, Vector3.ZERO, _pony, 10)
	MeshGen.capsule(0.28, 1.6, hair, Vector3(0, -0.7, 0.18), _pony).rotation.x = 0.25
	# arms
	_arm_l = WalkerToy.limb(_torso, Vector3(-0.6, 1.1, 0), 1.35, 0.14, skin)
	_arm_r = WalkerToy.limb(_torso, Vector3(0.6, 1.1, 0), 1.35, 0.14, skin)
	# sparkle wand in the right hand
	var wand := MeshGen.cylinder(0.06, 1.3, white, Vector3(0, -1.5, -0.45), _arm_r, -1.0, 8)
	wand.rotation.x = -PI * 0.5
	var star := MeshGen.sphere(0.3, Mats.emissive(Color(1.0, 0.85, 0.35), 2.5), Vector3(0, -1.5, -1.15), _arm_r, 10)
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wand_tip = Node3D.new()
	_wand_tip.position = Vector3(0, -1.5, -1.35)
	_arm_r.add_child(_wand_tip)
	# handbag on the left arm
	MeshGen.rbox(Vector3(0.5, 0.42, 0.22), 0.1, pink, Vector3(0, -1.45, 0.05), _arm_l)


func _speed_scale() -> float:
	return 1.0


func _abilities(delta: float) -> void:
	_bolt_cd -= delta
	_kick_cd -= delta
	if _kick_t > 0.0:
		_kick_t -= delta
		velocity.x = _kick_dir.x * KICK_SPEED
		velocity.z = _kick_dir.z * KICK_SPEED
		for i in get_slide_collision_count():
			var c := get_slide_collision(i)
			var o := c.get_collider()
			if o is PhysicsProp and not _kick_hit.has(o):
				_kick_hit[o] = true
				(o as PhysicsProp).hit(40.0, (_kick_dir + Vector3.UP * 0.4).normalized() * 32.0, c.get_position(), participant.id)
			if o is Pawn and not _kick_hit.has(o):
				_kick_hit[o] = true
				if Combat.deal(o as Pawn, 45.0, participant.id, c.get_position(), _kick_dir * 18.0 + Vector3.UP * 9.0):
					Fx.burst(c.get_position(), Color(1.0, 0.5, 0.8), 1.0)
					Sfx.play_at("kick", c.get_position())
		return
	if input.fire and _bolt_cd <= 0.0:
		_bolt_cd = BOLT_INTERVAL
		_cast = 1.0
		var m := _wand_tip.global_position
		var dir := (aim_target() - m).normalized()
		var p := Projectile.new()
		p.visual_kind = "sparkle"
		p.setup(m, dir * 70.0, self)
		p.damage = 15.0
		p.splash_radius = 1.6
		p.splash_damage = 6.0
		p.knockback = 4.0
		p.lifetime = 2.0
		p.fx_scale = 0.3
		var vis := Node3D.new()
		p.add_child(vis)
		p.visual = vis
		var s := MeshGen.sphere(0.28, Mats.emissive(Color(1.0, 0.45, 0.85), 3.0), Vector3.ZERO, vis, 10)
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var s2 := MeshGen.sphere(0.16, Mats.emissive(Color(1.0, 0.95, 0.6), 4.0), Vector3(0, 0, 0.45), vis, 8)
		s2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Game.match_node.add_projectile(p)
		Sfx.play_at("sparkle", m)
	if input.alt_fire and _kick_cd <= 0.0:
		_kick_cd = KICK_COOLDOWN
		_kick_t = KICK_TIME
		_kick_hit.clear()
		_kick_dir = input.flat_forward()
		velocity.y = maxf(velocity.y, 5.0)
		Sfx.play_at("whoosh", global_position)


func _knockback_scale() -> float:
	return 0.7


func _animate(delta: float) -> void:
	if not alive:
		return
	var w := walk_cycle(delta, 0.8)
	var ratio := w.x
	var on_floor := w.y > 0.5
	var swing := sin(_walk_phase) * 0.6 * ratio
	for i in 2:
		var s := swing if i == 0 else -swing
		if _kick_t > 0.0:
			_legs[i].rotation.x = lerpf(_legs[i].rotation.x, -1.5 if i == 0 else 0.3, 0.4)
			_knees[i].rotation.x = 0.0
		elif on_floor:
			_legs[i].rotation.x = lerpf(_legs[i].rotation.x, -s, 0.35)
			_knees[i].rotation.x = lerpf(_knees[i].rotation.x, maxf(0.0, sin(_walk_phase + (0.0 if i == 0 else PI))) * 0.7 * ratio, 0.35)
		else:
			_legs[i].rotation.x = lerpf(_legs[i].rotation.x, -0.5 if i == 0 else 0.2, 0.15)
			_knees[i].rotation.x = lerpf(_knees[i].rotation.x, 0.9 if i == 0 else 0.2, 0.15)
	_hips.position.y = 3.05 + absf(sin(_walk_phase)) * 0.12 * ratio - _land_squash * 0.2
	_hips.rotation.y = sin(_walk_phase) * 0.15 * ratio # sassy hip sway
	_torso.rotation.y = -_hips.rotation.y * 1.4
	_torso.rotation.x = lerpf(_torso.rotation.x, input.aim_pitch * 0.2, 0.3)
	_head.rotation.x = input.aim_pitch * 0.4 if awake else 0.25
	_pony.rotation.x = lerpf(_pony.rotation.x, 0.3 + clampf(-velocity.y * 0.03, -0.5, 0.6) + ratio * 0.25 * sin(_walk_phase * 2.0), 0.2)
	_cast = move_toward(_cast, 0.0, delta * 5.0)
	# right arm points the wand at the aim; left arm swings
	var aim_arm := -PI * 0.5 + input.aim_pitch if awake else -0.1
	_arm_r.rotation.x = lerpf(_arm_r.rotation.x, aim_arm - _cast * 0.25, 0.4)
	_arm_r.rotation.z = 0.05
	_arm_l.rotation.x = lerpf(_arm_l.rotation.x, s_or(swing) * 0.8, 0.3)
	_arm_l.rotation.z = -0.18


func s_or(v: float) -> float:
	return v


func ammo_text() -> String:
	return "HIGH-KICK READY" if _kick_cd <= 0.0 else "HIGH-KICK %d%%" % int((1.0 - _kick_cd / KICK_COOLDOWN) * 100.0)
