extends WalkerToy
## Teddy Bear: huge health, slow.
## Fire = Pillow Bazooka (slow arcing foam pillows with a soft splash). Alt = big left-paw punches.
## Special (Q / RB) = ground slam shockwave.
## Animation: heavy waddle (wide stance, rocking hips, plush knees), belly jiggle, ears and arms with
## follow-through, the bazooka rides the right shoulder (aims, kicks back, reloads a pillow),
## punches with wind-up / snap / overshoot, the slam stretches up and squashes down, and a stitched
## face with button eyes that sleep, blink, frown and roar.

const PUNCH_INTERVAL := 0.42
const PUNCH_WINDUP := 0.09
const PUNCH_RANGE := 4.6
const PUNCH_DAMAGE := 34.0
const SLAM_COOLDOWN := 6.0
const SLAM_RADIUS := 8.0
const BAZOOKA_INTERVAL := 0.95
const PILLOW_SPEED := 34.0
const PILLOW_GRAVITY := 0.75
const ZOOKA_GRIP := Vector3(0, -0.66, -1.75)     ## bazooka space: where the right paw holds it

var _root: Node3D
var _pelvis: Node3D
var _body: Node3D
var _belly: Node3D
var _head: Node3D
var _arms: Array[Node3D] = []
var _zooka: Node3D
var _zooka_round: Node3D
var _zooka_muzzle: Node3D
var _zooka_cd := 0.0
var _zooka_kick := Spring.new(3.0, 0.4)
var _shots_new := 0
var _last_shot := 10.0
var _client_shot_t := 0.0
var _legs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _ears: Array[Pendulum] = []
var _punch_cd := 0.0
var _punch_side := 0
var _punch_pending := 0.0
var _slam_cd := 0.0
var _slam_state := 0      ## 0 idle, 1 rising, 2 falling
var _fur: StandardMaterial3D
var _biped := Biped.new()
var _face := Face.new()
var _punch_t := [10.0, 10.0]
var _punch_new := -1
var _belly_spring := Spring.new(3.5, 0.2)
var _stretch := Spring.new(3.0, 0.35)
var _client_punch_t := 0.0
var _client_side := 0
var _net_slam := false
var _was_slam := false
var _breath := 0.0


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
	bot_range = 11.0
	ram_damage_scale = 0.0
	anim_size = 6.0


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
	_root = WalkerToy.pivot(model, Vector3.ZERO)
	_pelvis = WalkerToy.pivot(_root, Vector3(0, 1.35, 0))
	for side in [-1.0, 1.0]:
		var leg := WalkerToy.pivot(_pelvis, Vector3(side * 0.8, 0.0, 0))
		MeshGen.capsule(0.64, 1.5, fur, Vector3(0, -0.2, 0), leg)
		var shin := WalkerToy.pivot(leg, Vector3(0, -0.62, 0))
		MeshGen.capsule(0.58, 1.2, fur, Vector3(0, -0.22, 0), shin)
		var foot := WalkerToy.pivot(shin, Vector3(0, -0.58, 0))
		var pad := MeshGen.sphere(0.6, fur, Vector3(0, -0.02, -0.2), foot, 14)
		pad.scale = Vector3(1.0, 0.45, 1.15)
		var sole := MeshGen.sphere(0.5, light, Vector3(0, -0.05, -0.62), foot, 14)
		sole.scale = Vector3(0.9, 0.45, 0.2)
		_legs.append(leg)
		_shins.append(shin)
		_feet.append(foot)
	_body = WalkerToy.pivot(_pelvis, Vector3(0, 0.15, 0))
	MeshGen.sphere(1.6, fur, Vector3(0, 1.1, 0), _body, 24).scale = Vector3(1.0, 1.1, 0.9)
	_belly = WalkerToy.pivot(_body, Vector3(0, 0.95, -0.95))
	MeshGen.sphere(1.05, light, Vector3.ZERO, _belly, 20).scale = Vector3(1.0, 1.1, 0.45) # tummy
	# stitched patch on the tummy
	Livery.add(_belly, "heart_patch", Vector2(0.62, 0.62), Vector3(0.42, -0.25, -0.47), Vector3(0, PI, 0.3)) # stitched heart patch
	# bow tie (team colour)
	for side in [-1.0, 1.0]:
		var b := MeshGen.sphere(0.4, bow, Vector3(side * 0.38, 2.42, -0.95), _body, 12)
		b.scale = Vector3(1.0, 0.7, 0.45)
	MeshGen.sphere(0.2, bow, Vector3(0, 2.42, -1.05), _body, 10)
	for side in [-1.0, 1.0]:
		var arm := WalkerToy.pivot(_body, Vector3(side * 1.45, 2.05, 0))
		MeshGen.capsule(0.52, 2.2, fur, Vector3(0, -0.8, 0), arm)
		var paw := MeshGen.sphere(0.42, light, Vector3(0, -1.75, -0.15), arm, 12)
		paw.scale = Vector3(1, 0.7, 0.9)
		_arms.append(arm)
	_build_bazooka(bow)
	_head = WalkerToy.pivot(_body, Vector3(0, 2.9, 0))
	MeshGen.sphere(1.2, fur, Vector3(0, 0.75, 0), _head, 24)
	MeshGen.sphere(0.52, light, Vector3(0, 0.5, -0.95), _head, 16).scale = Vector3(1.1, 0.8, 0.7) # snout
	MeshGen.sphere(0.2, dark, Vector3(0, 0.68, -1.35), _head, 10).scale = Vector3(1.3, 0.9, 0.8) # nose
	var mouth := WalkerToy.pivot(_head, Vector3(0, 0.3, -1.3))
	MeshGen.rbox(Vector3(0.36, 0.06, 0.06), 0.03, dark, Vector3.ZERO, mouth)
	MeshGen.rbox(Vector3(0.04, 0.2, 0.05), 0.02, dark, Vector3(0, 0.15, 0.04), mouth) # stitch up to the nose
	var lids: Array[Node3D] = []
	var eyes: Array[Node3D] = []
	var brows: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		var ear := WalkerToy.pivot(_head, Vector3(side * 0.95, 1.55, 0.05))
		MeshGen.sphere(0.5, fur, Vector3(0, 0.1, 0), ear, 14).scale = Vector3(1, 1, 0.55)
		MeshGen.sphere(0.3, light, Vector3(0, 0.1, -0.17), ear, 12).scale = Vector3(1, 1, 0.3)
		ear.rotation.z = side * -0.2
		var ep := Pendulum.new().setup([ear] as Array[Node3D], 3.0, 0.2)
		ep.gravity_w = 0.0
		ep.inertia = 1.2
		ep.stiffness = 0.0
		_ears.append(ep)
		# button eyes: shiny black, glowing team colour when awake; furry lids and brows
		var eye := WalkerToy.pivot(_head, Vector3(side * 0.42, 1.05, -1.0))
		MeshGen.sphere(0.2, eye_material(), Vector3.ZERO, eye, 12).scale = Vector3(1, 1, 0.45)
		eyes.append(eye)
		var lid := WalkerToy.pivot(_head, Vector3(side * 0.42, 1.28, -0.97))
		MeshGen.sphere(0.25, fur, Vector3(0, -0.23, 0.0), lid, 12).scale = Vector3(1.0, 1.0, 0.5)
		lids.append(lid)
		var brow := WalkerToy.pivot(_head, Vector3(side * 0.42, 1.38, -1.0))
		MeshGen.capsule(0.07, 0.4, dark, Vector3.ZERO, brow).rotation.z = PI * 0.5
		brows.append(brow)
	_biped.setup(_pelvis, _legs, _shins, _feet)
	_biped.ankle_height = 0.15
	_biped.toe_length = 0.3
	_biped.stance_width = 0.12
	_biped.knee_out = 0.25
	_biped.walk_speed = 3.6
	_biped.run_speed = 7.0
	_biped.sprint_speed = 9.0
	_biped.duty = Vector3(0.66, 0.42, 0.34)
	_biped.contact = Vector3(0.85, 1.0, 1.1)
	_biped.lift = Vector3(0.22, 0.3, 0.38)
	_biped.hip_roll = Vector3(0.16, 0.14, 0.12)   # big rocking waddle
	_biped.hip_twist = Vector3(0.08, 0.1, 0.12)
	_biped.sway = Vector3(0.14, 0.1, 0.08)
	_biped.bob = Vector3(0.05, 0.08, 0.1)
	_biped.lean = Vector3(0.04, 0.1, 0.18)
	_face.setup(lids, eyes, brows, mouth)
	_face.lid_open = 0.06
	_face.pupil_range = Vector2(0.03, 0.02)
	_face.brow_lift = 0.08
	# rest pose (room editor): right paw on the bazooka grip, left arm relaxed
	_arms[1].basis = AnimMath.limb_basis(_zooka.transform * ZOOKA_GRIP - _arms[1].position, Vector3.FORWARD)
	_arms[0].rotation = Vector3(0.0, 0.0, 0.35)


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
	if _punch_pending > 0.0:
		_punch_pending -= delta
		if _punch_pending <= 0.0:
			_do_punch()
	_zooka_cd -= delta
	if input.fire and _zooka_cd <= 0.0 and _slam_state == 0 and _punch_pending <= 0.0:
		_zooka_cd = BAZOOKA_INTERVAL
		_fire_pillow()
	if input.alt_fire and _punch_cd <= 0.0 and _slam_state == 0:
		_punch_cd = PUNCH_INTERVAL
		_punch_side = 0                # the right paw is busy with the bazooka
		_punch_pending = PUNCH_WINDUP # wind up first: the blow lands as the arm extends
		_punch_new = _punch_side
	if input.special and _slam_cd <= 0.0 and is_on_floor():
		_slam_cd = SLAM_COOLDOWN
		_slam_state = 1
		velocity.y = 11.0
		Sfx.play_at("whoosh", global_position)


func _fire_pillow() -> void:
	if Game.match_node == null:
		return
	var m := _zooka_muzzle.global_position
	var dir := (aim_target() - m).normalized()
	dir = (dir + Vector3.UP * 0.07).normalized() # lob it a touch: it's a soft, arcing round
	var p := ToyProjectile.new()
	p.visual_kind = "pillow"
	p.setup(m, dir * PILLOW_SPEED + Vector3(velocity.x, 0, velocity.z) * 0.3, self)
	p.gravity_scale = PILLOW_GRAVITY
	p.damage = 24.0
	p.splash_radius = 3.4
	p.splash_damage = 26.0
	p.knockback = 11.0
	p.lifetime = 4.0
	p.spin = Vector3(4.0, 2.0, 0.0)
	p.burst_color = Color(0.97, 0.95, 1.0)
	p.burst_size = 1.4
	p.impact_sound = "punch"
	p.prop_push = 14.0
	var vis := ProjectileVisuals.make("pillow")
	p.add_child(vis)
	p.visual = vis
	Game.match_node.add_projectile(p)
	Fx.burst(m, Color(0.95, 0.95, 1.0), 0.7)
	Sfx.play_at("bomb_drop", m, -2.0)
	_shots_new += 1


## Pillow Bazooka: a soft fabric tube with stitched bands, a flared muzzle with a pillow loaded,
## a grip, a button sight and a shoulder pad. Rides on the right shoulder (barrel along -Z).
func _build_bazooka(team: Material) -> void:
	var fabric := Mats.plastic(Color(0.55, 0.75, 1.0), 0.8)
	var stitch := Mats.plastic(Color(0.98, 0.97, 0.94), 0.7)
	var yellow := Mats.plastic(Color(1.0, 0.85, 0.3), 0.4)
	_zooka = WalkerToy.pivot(_body, Vector3(1.68, 3.05, 0.15))
	var tube := MeshGen.cylinder(0.42, 3.6, fabric, Vector3(0, 0, -0.5), _zooka, -1.0, 18)
	tube.rotation.x = PI * 0.5
	for z in [0.9, -0.3, -1.5]:
		MeshGen.torus(0.4, 0.48, stitch, Vector3(0, 0, z), _zooka).rotation.x = PI * 0.5 # stitched bands
	var bell := MeshGen.cylinder(0.44, 0.55, fabric, Vector3(0, 0, -2.5), _zooka, 0.6, 18) # flared muzzle
	bell.rotation.x = -PI * 0.5
	MeshGen.torus(0.5, 0.64, team, Vector3(0, 0, -2.77), _zooka).rotation.x = PI * 0.5 # soft rim (team colour)
	var tail := MeshGen.cylinder(0.42, 0.45, fabric, Vector3(0, 0, 1.45), _zooka, 0.56, 18) # rear flare
	tail.rotation.x = PI * 0.5
	MeshGen.torus(0.46, 0.58, stitch, Vector3(0, 0, 1.68), _zooka).rotation.x = PI * 0.5
	MeshGen.rbox(Vector3(0.22, 0.58, 0.3), 0.09, team, Vector3(0, -0.62, -1.78), _zooka).rotation.x = 0.3 # grip
	MeshGen.rbox(Vector3(0.08, 0.16, 0.1), 0.03, yellow, Vector3(0, -0.44, -1.5), _zooka) # trigger
	MeshGen.rbox(Vector3(0.08, 0.22, 0.3), 0.04, stitch, Vector3(0, 0.5, -1.95), _zooka) # front sight
	var sight := MeshGen.cylinder(0.14, 0.14, yellow, Vector3(0, 0.5, 0.2), _zooka, -1.0, 12) # button sight
	sight.rotation.x = PI * 0.5
	MeshGen.sphere(0.5, fabric, Vector3(0, -0.4, 0.3), _zooka, 12).scale = Vector3(0.9, 0.35, 1.1) # shoulder pad
	# the next pillow, peeking out of the muzzle
	_zooka_round = WalkerToy.pivot(_zooka, Vector3(0, 0, -2.75))
	MeshGen.rbox(Vector3(0.72, 0.3, 0.44), 0.13, stitch, Vector3.ZERO, _zooka_round)
	MeshGen.rbox(Vector3(0.75, 0.1, 0.47), 0.04, Mats.plastic(Color(0.45, 0.7, 1.0), 0.6), Vector3.ZERO, _zooka_round)
	_zooka_muzzle = Node3D.new()
	_zooka_muzzle.position = Vector3(0, 0, -3.0)
	_zooka.add_child(_zooka_muzzle)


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




func _pose(dt: float) -> void:
	if not alive:
		return
	_anim_t += dt
	var near := anim_lod == AnimLod.NEAR
	var xf := get_global_transform_interpolated()
	var on_floor := grounded()
	var spd := Vector2(velocity.x, velocity.z).length()
	var dip := landing_dip(dt)
	var fl := _flinch.step(Vector3.ZERO, dt)
	# punches: server knows them; clients replay them from the fire flag
	if Game.is_authority():
		if _punch_new >= 0:
			_punch_t[_punch_new] = 0.0
			_punch_new = -1
	else:
		_client_punch_t -= dt
		if input.fire and awake and _client_punch_t <= 0.0:
			_client_punch_t = PUNCH_INTERVAL
			_client_side = 1 - _client_side
			_punch_t[_client_side] = 0.0
	for i in 2:
		_punch_t[i] += dt
	# bazooka shots (server counts them; clients replay the fire flag)
	_last_shot += dt
	var shot := false
	if Game.is_authority():
		shot = _shots_new > 0
		_shots_new = 0
	else:
		_client_shot_t -= dt
		if input.fire and awake and _client_shot_t <= 0.0:
			_client_shot_t = BAZOOKA_INTERVAL
			shot = true
	if shot:
		_last_shot = 0.0
		_zooka_kick.kick(-11.0)
		_flinch.kick(Vector3(2.5, 0.0, 0.0))
	var zk := _zooka_kick.step(0.0, dt)
	# slam (replicated as a flag): stretch up while rising, squash on impact
	var slamming := _slam_state != 0 if Game.is_authority() else _net_slam
	if _was_slam and not slamming:
		_stretch.kick(-9.0)
		_belly_spring.kick(-6.0)
	_was_slam = slamming
	var st := _stretch.step(0.6 if slamming and velocity.y > 0.0 else 0.0, dt)
	# --- legs
	_biped.space = get_world_3d().direct_space_state if near else null
	_biped.exclude = [get_rid()]
	_biped.update(xf * _root.transform, velocity, on_floor, dt)
	if _biped.step_event >= 0 and spd > 1.5:
		_belly_spring.kick(-2.5)
		if near:
			Sfx.play_at("step", _biped.foot_world(_biped.step_event), -6.0, 0.1, 50.0, false)
	# --- body: waddle, breathe, jiggle, squash & stretch, flinch
	_breath += dt * TAU * (0.25 if awake else 0.18)
	var breath := sin(_breath) * (0.025 if awake else 0.045)
	var pitch := input.aim_pitch if awake else 0.0
	var b_roll := -_biped.lean_side + fl.z
	var punch_twist: float = (_punch_curve(_punch_t[1]) - _punch_curve(_punch_t[0])) * 0.22
	_body.rotation = Vector3(-_biped.lean_fwd + pitch * 0.12 + fl.x + dip * 0.05 + (0.0 if awake else 0.12), _biped.torso_yaw * 0.6 + punch_twist + fl.y, b_roll)
	var sq := clampf(st, -0.5, 0.5)
	_body.scale = Vector3(1.0 - sq * 0.25 + breath * 0.5, 1.0 + sq * 0.4 + breath, 1.0 - sq * 0.25 + breath * 0.5)
	var bj := _belly_spring.step(0.0, dt)
	_belly.scale = Vector3(1.0 - bj * 0.05, 1.0 + bj * 0.06, 1.0 - bj * 0.08)
	_belly.position = Vector3(0, 0.95 + bj * 0.03, -0.95)
	# --- arms: swing opposite the legs (slightly out), punch snaps forward toward the aim
	# bazooka: aims with the view, slides back on recoil, a fresh pillow pops into the muzzle
	var zp := clampf(pitch, -0.45, 0.8) if awake else -0.25
	if slamming:
		zp = 0.9 if velocity.y > 0.0 else -0.3
	_zooka.rotation = Vector3(zp - zk * 0.04, -0.05, 0.0)
	_zooka.position = Vector3(1.68, 3.05, 0.15 - zk * 0.06)
	var loaded := AnimMath.band(_last_shot, BAZOOKA_INTERVAL * 0.55, BAZOOKA_INTERVAL * 0.8)
	_zooka_round.visible = loaded > 0.02
	var pop := AnimMath.back_out(loaded) if loaded < 1.0 else 1.0
	_zooka_round.scale = Vector3.ONE * maxf(pop, 0.05)
	_zooka_round.position = Vector3(0, 0, -2.75 + (1.0 - loaded) * 0.6)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var punch := _punch_curve(_punch_t[i]) - _punch_curve(_punch_t[1 - i]) * 0.25  # > 0 forward
		if i == 1:
			# right paw holds the bazooka grip
			var grip := _zooka.transform * ZOOKA_GRIP
			var sh := _arms[1].position
			_arms[1].basis = AnimMath.limb_basis(grip - sh, Vector3.FORWARD)
			continue
		var swing := _biped.arm_swing(i) * 0.45 if awake else 0.0
		var rx := swing + punch + pitch * clampf(punch, 0.0, 1.0) * 0.6
		var rz := -side * (0.25 if awake else 0.5) + side * clampf(punch, 0.0, 1.0) * 0.25
		if slamming:
			rx = 2.7 if velocity.y > 0.0 else 1.0
			rz = -side * 0.15
		elif not on_floor:
			rx = 0.4
			rz = -side * 0.9
		_arms[i].rotation = Vector3(rx, 0.0, rz)
	# --- head
	_head.rotation = Vector3(pitch * 0.3 + (-0.35 if not awake else 0.0) - sq * 0.2, -_biped.torso_yaw * 0.4, -b_roll * 0.6 + (0.12 if not awake else 0.0))
	if near:
		var hxf := xf * model_xf(_head)
		for e in _ears:
			e.update(hxf, dt)
		_face.awake = awake
		_face.focus = 1.0 if (input.fire or input.alt_fire) and awake else 0.0
		_face.tired = clampf(1.0 - health_ratio() * 2.0, 0.0, 1.0)
		_face.talk = clampf(maxf(_punch_curve(_punch_t[0]), _punch_curve(_punch_t[1])) * 0.4 + (1.0 if slamming else 0.0), 0.0, 1.0)
		_face.update(dt, Vector2(0.0, clampf(pitch, -1, 1)) if awake else null)


## Punch arm angle over time: wind back (anticipation), snap out, hold, ease back with a small overshoot.
static func _punch_curve(t: float) -> float:
	if t < PUNCH_WINDUP:
		return -0.55 * AnimMath.smooth01(t / PUNCH_WINDUP)
	if t < PUNCH_WINDUP + 0.07:
		return lerpf(-0.55, 1.75, AnimMath.smooth01((t - PUNCH_WINDUP) / 0.07))
	if t < 0.24:
		return 1.75
	if t < 0.5:
		var k := (t - 0.24) / 0.26
		return lerpf(1.75, 0.0, AnimMath.smooth01(k)) - sin(k * PI) * 0.15
	return 0.0


func _hit_react(amount: float, dir: Vector3) -> void:
	super._hit_react(amount, dir)
	_belly_spring.kick(-4.0)
	_face.hurt = minf(_face.hurt + amount / 50.0 + 0.3, 1.0)


func net_extra_bool() -> bool:
	return _slam_state != 0


func apply_net_extra(_v: Vector2, b: bool) -> void:
	_net_slam = b


func ammo_text() -> String:
	var z := "PILLOW BAZOOKA" if _zooka_cd <= 0.0 else "RELOADING PILLOW"
	var sl := "[Q] SLAM READY" if _slam_cd <= 0.0 else "SLAM %d%%" % int((1.0 - _slam_cd / SLAM_COOLDOWN) * 100.0)
	return "%s   %s" % [z, sl]


# --- death -------------------------------------------------------------------------------------

## The plush flop: the bear plops onto its bottom, then flops backward, arms and legs out, ears
## flapping; the pillow bazooka rolls away.
func death_time() -> float:
	return 1.4


func death_face() -> Face:
	return _face


func _death_rig() -> Dictionary:
	var d := super._death_rig()
	var back := global_basis.z
	d.lin = (d.lin as Vector3) * 0.4 + back * 1.5 + Vector3.UP * 1.0
	d.ang = (d.ang as Vector3) * 0.3 + global_basis.x * 2.4
	d.bounce = 0.4
	for i in 2:
		d.limbs.append([_arms[i], Vector3.DOWN, 1.7, 1.7, 2.0, 0.22])
		d.limbs.append([_legs[i], Vector3.DOWN, 1.0, 0.62, 2.4, 0.25])
		d.limbs.append([_shins[i], Vector3.DOWN, 1.0, 0.58, 2.8, 0.3, 1.0])
	d.limbs.append([_head, Vector3.UP, 0.55, 2.0, 1.6, 0.25])
	d.drops = [[_zooka, global_basis.x * 3.0 + Vector3.UP * 4.0]]
	return d


func _death_begin() -> void:
	squash_kick(-10.0)


## First person: which of our own parts the driver sees (see ToyViewmodel).
func vm_spec() -> Dictionary:
	return {"parts": [[_arms[0], -1.0], [_arms[1], 1.0], [_zooka, 1.0]], "anchor": _body, "aim_w": 0.8,
		"offset": Vector3(0, 0.5, -1.4), "inward": 0.3}
