extends WalkerToy
## Glam Doll: tall, fast and agile. Double jump.
## Fire = Glam Blaster (pink toy ray gun, glitter bolts). Alt = flying high-kick dash.
## Special (Q / RB) = handbag swing (short melee bonk).
## Animation: catwalk gait (feet stepping in line, hip sway and twist, swinging arms), runs on tip-toe
## heels, blaster arm aims by IK with recoil and pulsing emitter rings, flips on the double jump,
## chambers and snaps the high kick, winds up and whips the handbag, ponytail / skirt / handbag
## secondary motion, face with blinking lashes, brows and a smile.

const BOLT_INTERVAL := 0.22
const BAG_COOLDOWN := 1.4
const BAG_WINDUP := 0.12
const BAG_DAMAGE := 24.0
const KICK_COOLDOWN := 3.5
const KICK_TIME := 0.38
const KICK_SPEED := 26.0
const SHOULDER := Vector3(0.6, 1.1, 0.0)
const UPPER := 0.72
const FORE := 0.68

var _root: Node3D
var _hips: Node3D
var _skirt: Node3D
var _torso: Node3D
var _head: Node3D
var _legs: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _uarms: Array[Node3D] = []
var _farms: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _bag: Node3D
var _wand_tip: Node3D            ## blaster muzzle (name kept from the old wand)
var _rings: Array[Node3D] = []
var _bag_cd := 0.0
var _bag_t := 10.0
var _bag_hit_done := true
var _net_bag := false
var _last_bolt := 10.0
var _bolt_cd := 0.0
var _kick_cd := 0.0
var _kick_t := 0.0
var _kick_dir := Vector3.ZERO
var _kick_hit := {}
var _cast := 0.0
var _biped := Biped.new()
var _face := Face.new()
var _pony: Pendulum
var _bag_swing: Pendulum
var _skirt_spring := Spring3.new(3.0, 0.3)
var _flip_t := 10.0
var _kick_w := Spring.new(4.5, 0.75)
var _kick_age := 10.0
var _cast_spring := Spring.new(6.0, 0.4)
var _client_bolt_t := 0.0
var _breath := 0.0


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
	anim_size = 6.6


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
	if ResourceLoader.exists("res://assets/textures/art/polka_tile.png"): # tone-on-tone polka dots
		dress.albedo_texture = load("res://assets/textures/art/polka_tile.png")
		dress.uv1_scale = Vector3(6, 3, 1)
		dress.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC # = art()'s shader variant (perf)
	var pink := Mats.plastic(Color(1.0, 0.42, 0.72), 0.3)
	var hair := Mats.plastic(Color(1.0, 0.86, 0.38), 0.4)
	var white := Mats.plastic(Color(0.98, 0.98, 1.0), 0.3)
	var lash := Mats.plastic(Color(0.12, 0.08, 0.1), 0.3)
	var lip := Mats.plastic(Color(0.95, 0.3, 0.45), 0.2)
	_root = WalkerToy.pivot(model, Vector3.ZERO)
	_hips = WalkerToy.pivot(_root, Vector3(0, 3.05, 0))
	MeshGen.sphere(0.5, dress, Vector3(0, 0.05, 0), _hips, 16).scale = Vector3(1.05, 0.6, 0.8)
	for side in [-1.0, 1.0]:
		var leg := WalkerToy.limb(_hips, Vector3(side * 0.28, -0.05, 0), 1.45, 0.2, skin)
		var knee := WalkerToy.limb(leg, Vector3(0, -1.45, 0), 1.3, 0.17, skin)
		var foot := WalkerToy.pivot(knee, Vector3(0, -1.3, 0))
		# pointed heel shoe: toe down, heel up on a stiletto
		var shoe := MeshGen.rbox(Vector3(0.34, 0.26, 0.62), 0.12, pink, Vector3(0, -0.12, -0.16), foot)
		shoe.rotation.x = -0.35
		MeshGen.cylinder(0.045, 0.32, pink, Vector3(0, -0.2, 0.16), foot, -1.0, 6) # heel
		MeshGen.sphere(0.09, white, Vector3(0, 0.02, -0.38), foot, 8) # bow
		_legs.append(leg)
		_knees.append(knee)
		_feet.append(foot)
	# skirt (team coloured) on its own sprung pivot
	_skirt = WalkerToy.pivot(_hips, Vector3(0, 0.3, 0))
	MeshGen.cylinder(1.25, 1.5, dress, Vector3(0, -0.45, 0), _skirt, 0.5, 28)
	MeshGen.torus(1.12, 1.32, white, Vector3(0, -1.18, 0), _skirt) # frill
	_torso = WalkerToy.pivot(_hips, Vector3(0, 0.6, 0))
	MeshGen.capsule(0.52, 1.7, dress, Vector3(0, 0.55, 0), _torso).scale = Vector3(1.0, 1.0, 0.75)
	MeshGen.sphere(0.5, dress, Vector3(0, -0.15, 0), _torso, 16).scale = Vector3(1.0, 0.6, 0.8) # waist
	MeshGen.torus(0.32, 0.42, white, Vector3(0, 1.32, 0), _torso) # collar
	_head = WalkerToy.pivot(_torso, Vector3(0, 1.55, 0))
	MeshGen.cylinder(0.14, 0.4, skin, Vector3(0, 0.1, 0), _head, -1.0, 10)
	MeshGen.sphere(0.62, skin, Vector3(0, 0.75, 0), _head, 24).scale = Vector3(0.92, 1.0, 0.95)
	# big cartoon eyes: white, glowing iris (team colour when awake), pupil, lids with lashes, brows
	var lids: Array[Node3D] = []
	var irises: Array[Node3D] = []
	var brows: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		MeshGen.sphere(0.17, white, Vector3(side * 0.22, 0.8, -0.5), _head, 14).scale = Vector3(1, 1.2, 0.5)
		var iris := WalkerToy.pivot(_head, Vector3(side * 0.22, 0.78, -0.57))
		MeshGen.sphere(0.1, eye_material(), Vector3.ZERO, iris, 12).scale = Vector3(1, 1.2, 0.5)
		MeshGen.sphere(0.045, lash, Vector3(0, 0, -0.04), iris, 8).scale = Vector3(1, 1.2, 0.5)
		irises.append(iris)
		var lid := WalkerToy.pivot(_head, Vector3(side * 0.22, 1.02, -0.5))
		MeshGen.sphere(0.19, skin, Vector3(0, -0.21, 0.01), lid, 12).scale = Vector3(1.0, 1.05, 0.56)
		MeshGen.rbox(Vector3(0.36, 0.035, 0.05), 0.015, lash, Vector3(0, -0.4, -0.08), lid) # lash line
		lids.append(lid)
		for k in 3: # lashes flicking out at the outer corner
			var l := MeshGen.rbox(Vector3(0.025, 0.12, 0.02), 0.01, lash, Vector3(side * (0.32 + k * 0.03), 0.95 - k * 0.05, -0.5), _head)
			l.rotation.z = -side * (0.6 + k * 0.3)
		var brow := WalkerToy.pivot(_head, Vector3(side * 0.22, 1.12, -0.53))
		MeshGen.rbox(Vector3(0.24, 0.045, 0.05), 0.02, hair, Vector3.ZERO, brow).rotation.z = side * -0.12
		brows.append(brow)
		MeshGen.sphere(0.05, Mats.plastic(Color(1.0, 0.45, 0.5)), Vector3(side * 0.34, 0.6, -0.5), _head, 8) # blush
	var mouth := WalkerToy.pivot(_head, Vector3(0, 0.48, -0.57))
	MeshGen.sphere(0.07, lip, Vector3.ZERO, mouth, 8).scale = Vector3(1.6, 0.7, 0.6)
	# hair: cap + fringe + ponytail (two springy segments)
	MeshGen.sphere(0.68, hair, Vector3(0, 0.9, 0.08), _head, 24).scale = Vector3(1.0, 0.92, 1.0)
	MeshGen.sphere(0.4, hair, Vector3(-0.25, 1.2, -0.38), _head, 14).scale = Vector3(1.2, 0.5, 0.6)
	var pony_root := WalkerToy.pivot(_head, Vector3(0, 1.2, 0.55))
	MeshGen.sphere(0.18, pink, Vector3.ZERO, pony_root, 10)
	pony_root.rotation.x = 0.25
	MeshGen.capsule(0.28, 0.95, hair, Vector3(0, -0.4, 0.05), pony_root)
	var pony_tip := WalkerToy.pivot(pony_root, Vector3(0, -0.8, 0.05))
	MeshGen.capsule(0.24, 0.85, hair, Vector3(0, -0.35, 0), pony_tip)
	_pony = Pendulum.new().setup([pony_root, pony_tip] as Array[Node3D], 1.8, 0.22)
	_pony.stiffness = 0.15
	_pony.inertia = 0.8
	# arms: shoulder -> elbow -> hand
	for side in [-1.0, 1.0]:
		var ua := WalkerToy.pivot(_torso, Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z))
		MeshGen.sphere(0.17, dress, Vector3.ZERO, ua, 10) # puff sleeve
		MeshGen.capsule(0.14, UPPER + 0.28, skin, Vector3(0, -UPPER * 0.5, 0), ua)
		var fa := WalkerToy.pivot(ua, Vector3(0, -UPPER, 0))
		MeshGen.capsule(0.13, FORE + 0.26, skin, Vector3(0, -FORE * 0.5, 0), fa)
		var hand := WalkerToy.pivot(fa, Vector3(0, -FORE, 0))
		MeshGen.sphere(0.15, skin, Vector3(0, -0.08, 0), hand, 10).scale = Vector3(0.8, 1.1, 1.0)
		_uarms.append(ua)
		_farms.append(fa)
		_hands.append(hand)
	_build_blaster(_hands[1], pink, white)
	# handbag hanging from the left wrist (swings)
	_bag = WalkerToy.pivot(_hands[0], Vector3(0, -0.05, 0))
	MeshGen.torus(0.12, 0.17, pink, Vector3(0, -0.12, 0), _bag).rotation.x = PI * 0.5
	MeshGen.rbox(Vector3(0.5, 0.42, 0.22), 0.1, pink, Vector3(0, -0.45, 0), _bag)
	_bag_swing = Pendulum.new().setup([_bag] as Array[Node3D], 1.6, 0.18)
	_bag_swing.stiffness = 0.0
	# legs and face controllers
	_biped.setup(_hips, _legs, _knees, _feet)
	_biped.ankle_height = 0.26
	_biped.toe_length = 0.3
	_biped.stance_width = -0.14       # catwalk: feet land nearly in line
	_biped.knee_out = 0.0
	_biped.walk_speed = 5.0
	_biped.run_speed = 10.0
	_biped.sprint_speed = 13.5
	_biped.hip_twist = Vector3(0.22, 0.2, 0.2)
	_biped.hip_roll = Vector3(0.1, 0.07, 0.05)
	_biped.sway = Vector3(0.06, 0.025, 0.015)
	_biped.lean = Vector3(0.02, 0.1, 0.22)
	_face.setup(lids, irises, brows, mouth)
	_face.lid_open = 0.1
	_face.pupil_range = Vector2(0.05, 0.04)
	_face.brow_lift = 0.06
	# relaxed rest pose for the room editor
	_uarms[0].rotation = Vector3(0.0, 0.0, -0.15)
	_uarms[1].rotation = Vector3(0.0, 0.0, 0.15)


## Glam Blaster: a chunky retro ray gun in candy pink, held in the right hand (barrel along -Z).
func _build_blaster(hand: Node3D, pink: Material, white: Material) -> void:
	var gun := WalkerToy.pivot(hand, Vector3(0, -0.1, -0.02))
	var lilac := Mats.plastic(Color(0.72, 0.55, 1.0), 0.3)
	var gold := Mats.metal(Color(1.0, 0.82, 0.4), 0.25)
	var ruby := Mats.plastic(Color(1.0, 0.15, 0.45), 0.15)
	MeshGen.rbox(Vector3(0.13, 0.36, 0.17), 0.06, pink, Vector3(0, -0.12, 0.08), gun).rotation.x = 0.3 # grip
	MeshGen.rbox(Vector3(0.15, 0.05, 0.12), 0.02, white, Vector3(0, -0.29, 0.13), gun).rotation.x = 0.3 # grip cap
	MeshGen.torus(0.05, 0.09, gold, Vector3(0, -0.04, -0.1), gun).rotation.x = PI * 0.5 # trigger guard
	MeshGen.sphere(0.24, pink, Vector3(0, 0.1, -0.2), gun, 16).scale = Vector3(0.85, 0.8, 1.45) # bulbous body
	MeshGen.sphere(0.2, white, Vector3(0, 0.12, 0.08), gun, 12).scale = Vector3(0.75, 0.75, 0.6) # rear dome
	MeshGen.rbox(Vector3(0.045, 0.2, 0.34), 0.02, white, Vector3(0, 0.33, -0.18), gun) # dorsal fin
	MeshGen.sphere(0.06, ruby, Vector3(0, 0.44, -0.2), gun, 8) # gem on the fin
	for side in [-1.0, 1.0]:
		# little heart badges on both sides
		var heart := WalkerToy.pivot(gun, Vector3(side * 0.2, 0.12, -0.22))
		MeshGen.sphere(0.045, ruby, Vector3(0, 0.02, -0.03), heart, 8)
		MeshGen.sphere(0.045, ruby, Vector3(0, 0.02, 0.03), heart, 8)
		MeshGen.rbox(Vector3(0.03, 0.07, 0.07), 0.01, ruby, Vector3(0, -0.03, 0), heart).rotation.x = PI * 0.25
	var barrel := MeshGen.cylinder(0.075, 0.42, lilac, Vector3(0, 0.12, -0.6), gun, 0.06, 12)
	barrel.rotation.x = PI * 0.5
	for k in 3:
		# emitter rings: pulse outward on every shot
		var ring := WalkerToy.pivot(gun, Vector3(0, 0.12, -0.58 - k * 0.13))
		MeshGen.torus(0.08 + k * 0.012, 0.14 + k * 0.022, gold, Vector3.ZERO, ring).rotation.x = PI * 0.5
		_rings.append(ring)
	var tip := MeshGen.sphere(0.1, Mats.emissive(Color(1.0, 0.45, 0.85), 3.0), Vector3(0, 0.12, -0.88), gun, 10)
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wand_tip = Node3D.new()
	_wand_tip.position = Vector3(0, 0.12, -1.0)
	gun.add_child(_wand_tip)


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
		var p := ToyProjectile.new()
		p.visual_kind = "glitter"
		p.setup(m, dir * 72.0, self)
		p.damage = 15.0
		p.splash_radius = 1.6
		p.splash_damage = 6.0
		p.knockback = 4.0
		p.lifetime = 2.0
		p.burst_color = Color(1.0, 0.45, 0.85)
		p.burst_size = 0.6
		p.impact_sound = "sparkle"
		var vis := ProjectileVisuals.make("glitter")
		p.add_child(vis)
		p.visual = vis
		Game.match_node.add_projectile(p)
		Fx.burst(m, Color(1.0, 0.6, 0.9), 0.35)
		Sfx.play_at("sparkle", m)
	_bag_cd -= delta
	_bag_t += delta
	if input.special and _bag_cd <= 0.0:
		_bag_cd = BAG_COOLDOWN
		_bag_t = 0.0
		_bag_hit_done = false
		Sfx.play_at("whoosh", global_position)
	if not _bag_hit_done and _bag_t >= BAG_WINDUP:
		_bag_hit_done = true
		_bag_bonk()
	if input.alt_fire and _kick_cd <= 0.0:
		_kick_cd = KICK_COOLDOWN
		_kick_t = KICK_TIME
		_kick_hit.clear()
		_kick_dir = input.flat_forward()
		velocity.y = maxf(velocity.y, 5.0)
		Sfx.play_at("whoosh", global_position)


## The handbag lands: everything just in front gets bonked.
func _bag_bonk() -> void:
	var fwd := input.flat_forward()
	var shape := SphereShape3D.new()
	shape.radius = 2.0
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * 3.0 + fwd * 2.4)
	params.collision_mask = Layers.PAWNS | Layers.PROPS
	params.exclude = _exclude_rids()
	var aid := participant.id if participant else -1
	var hit_any := false
	for r in get_world_3d().direct_space_state.intersect_shape(params, 8):
		var o: Object = r.collider
		if o is PhysicsProp:
			(o as PhysicsProp).hit(BAG_DAMAGE, (fwd + Vector3.UP * 0.4).normalized() * 20.0, (o as PhysicsProp).global_position, aid)
			hit_any = true
		elif o is Pawn and o != self:
			var v := o as Pawn
			if Combat.deal(v, BAG_DAMAGE, aid, v.global_position + Vector3.UP, (fwd + Vector3.UP * 0.6).normalized() * 16.0):
				hit_any = true
				Fx.burst(v.global_position + Vector3.UP * 1.5, Color(1.0, 0.45, 0.75), 0.9)
	Sfx.play_at("punch" if hit_any else "swing", global_position + fwd * 2.0)


func _knockback_scale() -> float:
	return 0.7


func _pose(dt: float) -> void:
	if not alive:
		return
	_anim_t += dt
	var near := anim_lod == AnimLod.NEAR
	var xf := get_global_transform_interpolated()
	var on_floor := grounded()
	var hv := Vector3(velocity.x, 0, velocity.z)
	var spd := hv.length()
	# high kick: recognised from the dash speed on every peer
	var kicking := spd > run_speed * 1.45 and awake
	_kick_age = 0.0 if kicking and _kick_age > 0.6 else _kick_age + dt
	var kw := clampf(_kick_w.step(1.0 if kicking else 0.0, dt), 0.0, 1.2)
	# double jump -> front flip
	if air_jump_detected():
		_flip_t = 0.0
	_flip_t += dt
	# blaster bolts (recoil pulse), emulated on clients from the fire flag
	_last_bolt += dt
	if Game.is_authority():
		if _cast > 0.99:
			_cast_spring.kick(-9.0)
			_cast = 0.98
			_last_bolt = 0.0
	else:
		_client_bolt_t -= dt
		if input.fire and _client_bolt_t <= 0.0 and awake:
			_client_bolt_t = BOLT_INTERVAL
			_cast_spring.kick(-9.0)
			_last_bolt = 0.0
	var cast := _cast_spring.step(0.0, dt)
	for k in _rings.size():
		var pulse := 1.0 + clampf(-cast * 0.12, 0.0, 0.6) * (1.0 + k * 0.4)
		_rings[k].scale = Vector3(pulse, pulse, 1.0)
	# handbag swing (replicated as a flag)
	if not Game.is_authority():
		if _net_bag and _bag_t > 0.5:
			_bag_t = 0.0
		_bag_t += dt
	var bag_k := _bag_t / 0.55
	_cast = move_toward(_cast, 0.0, dt * 5.0)
	var dip := landing_dip(dt)
	var fl := _flinch.step(Vector3.ZERO, dt)
	# --- legs
	_biped.space = get_world_3d().direct_space_state if near else null
	_biped.exclude = [get_rid()]
	_biped.extra_offset = Vector3(sin(_anim_t * 0.7) * 0.05 * (1.0 - _biped.moving), 0, 0) if awake else Vector3.ZERO
	_biped.update(xf * _root.transform, velocity, on_floor and kw < 0.5, dt)
	if _biped.step_event >= 0 and spd > 2.0 and near:
		Sfx.play_at("step", _biped.foot_world(_biped.step_event), -8.0, 0.1, 50.0, false)
	if kw > 0.01:
		# chamber the knee for a beat, then snap the right leg out; the left leg tucks
		var chamber := 1.0 - AnimMath.band(_kick_age, 0.04, 0.12)
		var ext := Basis.from_euler(Vector3(lerpf(1.5, 1.05, chamber), 0.0, 0.1))
		_legs[1].basis = _legs[1].basis.slerp(ext, clampf(kw, 0.0, 1.0))
		_knees[1].basis = _knees[1].basis.slerp(Basis.from_euler(Vector3(-1.9 * chamber, 0, 0)), clampf(kw, 0.0, 1.0))
		_feet[1].basis = _feet[1].basis.slerp(Basis.from_euler(Vector3(-0.6, 0, 0)), clampf(kw, 0.0, 1.0))
		_legs[0].basis = _legs[0].basis.slerp(Basis.from_euler(Vector3(-0.35, 0, -0.08)), clampf(kw, 0.0, 1.0))
		_knees[0].basis = _knees[0].basis.slerp(Basis.from_euler(Vector3(-0.9, 0, 0)), clampf(kw, 0.0, 1.0))
	# --- spine: sway against the hips, lean, breathe, flinch; leans back into the kick
	_breath += dt * TAU * 0.3
	var breath := sin(_breath) * 0.015
	var pitch := input.aim_pitch if awake else 0.0
	var lean := _biped.lean_fwd - kw * 0.45 + dip * 0.06
	_torso.rotation = Vector3(pitch * 0.15 - lean + breath + fl.x, _biped.torso_yaw * 0.85 + fl.y, -_biped.lean_side + fl.z)
	# skirt flares with speed and swings with the hips (lags behind)
	var sk := _skirt_spring.step(Vector3(clampf(spd * 0.012, 0.0, 0.25) - velocity.y * 0.01, 0.0, 0.0), dt)
	_skirt.rotation = Vector3(-sk.x * 0.6, -_biped.lower_yaw * 0.0, 0.0)
	_skirt.scale = Vector3(1.0 + sk.x * 0.5 + kw * 0.12, 1.0 - sk.x * 0.3, 1.0 + sk.x * 0.5 + kw * 0.12)
	# --- head
	var look_pitch := pitch * 0.35 if awake else -0.35
	_head.rotation = Vector3(look_pitch + fl.x * 0.5, -_biped.torso_yaw * 0.3, (sin(_anim_t * 0.6) * 0.06 if awake else 0.15))
	# --- arms: right aims the wand by IK when shooting, else swings; left swings with the bag
	var torso_m := model_xf(_torso)
	var aiming := awake and (input.fire or _last_bolt < 0.7)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var swing := _biped.arm_swing(i) * lerpf(0.35, 0.9, _biped.run_w)
		if not awake:
			swing = 0.0
		var ua_b := Basis.from_euler(Vector3(swing, 0.0, side * (0.12 + _biped.run_w * 0.1 + kw * 1.1)))
		var fa_b := Basis.from_euler(Vector3(0.25 + _biped.run_w * 0.9 + maxf(swing, 0.0) * 0.4, 0.0, 0.0))
		if not on_floor and kw < 0.1:
			ua_b = Basis.from_euler(Vector3(0.6, 0.0, side * 0.7)) # arms up for balance in the air
			fa_b = Basis.from_euler(Vector3(0.6, 0, 0))
		_uarms[i].basis = ua_b
		_farms[i].basis = fa_b
		_hands[i].basis = Basis.IDENTITY
	if aiming:
		var aim_dir := Basis.from_euler(Vector3(pitch, 0.0, 0.0)) * Vector3.FORWARD
		var sh := torso_m * Vector3(SHOULDER.x, SHOULDER.y, SHOULDER.z)
		var tgt := sh + (aim_dir * (UPPER + FORE) * 0.92) + Vector3(-0.15, 0.0, 0.0) + aim_dir * cast * 0.08
		_arm_ik(1, torso_m, tgt, AnimMath.look_basis(aim_dir, Vector3.UP), Vector3(1.0, -0.6, 0.3))
	if bag_k < 1.0:
		# wind up high and back, whip it forward across the body, follow through low
		var sh := torso_m * Vector3(-SHOULDER.x, SHOULDER.y, SHOULDER.z)
		var p_up := torso_m * Vector3(-0.9, 2.3, 0.7)
		var p_hit := torso_m * Vector3(0.1, 1.4, -1.4)
		var p_low := torso_m * Vector3(0.4, 0.2, -0.6)
		var rest := sh + Vector3(-0.15, -1.3, 0.0)
		var t := bag_k
		var tgt := rest.lerp(p_up, AnimMath.smooth01(t / 0.22))
		if t >= 0.22:
			tgt = p_up.lerp(p_hit, AnimMath.smooth01((t - 0.22) / 0.2))
		if t >= 0.42:
			tgt = p_hit.lerp(p_low, AnimMath.smooth01((t - 0.42) / 0.25))
		if t >= 0.67:
			tgt = p_low.lerp(rest, AnimMath.smooth01((t - 0.67) / 0.33))
		_arm_ik(0, torso_m, tgt, torso_m.basis, Vector3(-1.0, -0.4, 0.6))
		_torso.rotation.y += (0.35 * AnimMath.band(t, 0.0, 0.22) - 0.75 * AnimMath.band(t, 0.22, 0.42)) * (1.0 - AnimMath.band(t, 0.6, 1.0))
		if t > 0.2 and t < 0.25:
			_bag_swing.kick(Vector3(-14.0, 0.0, 6.0))
	# --- secondary motion: ponytail, handbag
	if near:
		_pony.update(xf * model_xf(_head), dt)
		_bag_swing.update(xf * model_xf(_hands[0]), dt)
	# --- front flip on the double jump (whole figure turns around its middle)
	if _flip_t < 0.55 and not on_floor:
		var k := AnimMath.smooth01(_flip_t / 0.55)
		var c := Vector3(0, 3.3, 0)
		_root.transform = Transform3D(Basis.IDENTITY, c) * Transform3D(Basis(Vector3.RIGHT, -TAU * k), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -c)
	else:
		_root.transform = Transform3D.IDENTITY
	# --- face
	if near:
		_face.awake = awake
		_face.focus = 1.0 if aiming or kw > 0.3 or bag_k < 1.0 else 0.0
		_face.tired = clampf(1.0 - health_ratio() * 2.0, 0.0, 1.0)
		_face.talk = 0.5 * clampf(kw, 0.0, 1.0)
		_face.update(dt, Vector2(0.0, clampf(pitch, -1, 1)) if awake else null)


func _hit_react(amount: float, dir: Vector3) -> void:
	super._hit_react(amount, dir)
	_face.hurt = minf(_face.hurt + 0.5 + amount / 40.0, 1.0)
	_pony.kick(Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)))


func _arm_ik(i: int, torso_m: Transform3D, wrist: Vector3, hand_b: Basis, pole_local: Vector3) -> void:
	var side := -1.0 if i == 0 else 1.0
	var sh := torso_m * Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
	var pole := torso_m.basis * pole_local
	var elbow := AnimMath.two_bone_mid(sh, wrist, pole, UPPER, FORE)
	var end := elbow + (wrist - elbow).normalized() * FORE
	var ua_b := AnimMath.limb_basis(elbow - sh, -pole)
	var fa_b := AnimMath.limb_basis(end - elbow, -pole)
	_uarms[i].basis = torso_m.basis.inverse() * ua_b
	_farms[i].basis = ua_b.inverse() * fa_b
	_hands[i].basis = fa_b.inverse() * hand_b


func net_extra_bool() -> bool:
	return _bag_t < 0.2


func apply_net_extra(_v: Vector2, b: bool) -> void:
	_net_bag = b


func ammo_text() -> String:
	var k := "HIGH-KICK READY" if _kick_cd <= 0.0 else "HIGH-KICK %d%%" % int((1.0 - _kick_cd / KICK_COOLDOWN) * 100.0)
	return "GLAM BLASTER   %s   [Q] HANDBAG" % k


# --- death -------------------------------------------------------------------------------------

## A dramatic swoon: a twirl, the back of the hand to the forehead, then she faints; the blaster
## and the handbag go flying.
func death_time() -> float:
	return 1.5


func death_face() -> Face:
	return _face


func _death_rig() -> Dictionary:
	var d := super._death_rig()
	d.lin = (d.lin as Vector3) * 0.5
	d.ang = (d.ang as Vector3) * 0.8 + Vector3(0, 3.0, 0)
	d.bounce = 0.2
	for i in 2:
		d.limbs.append([_legs[i], Vector3.DOWN, 1.1, 1.45, 2.4, 0.3])
		d.limbs.append([_knees[i], Vector3.DOWN, 1.4, 1.3, 2.8, 0.35, 1.0])
	d.limbs.append([_uarms[1], Vector3.DOWN, 1.8, UPPER, 2.2, 0.28])
	d.limbs.append([_farms[1], Vector3.DOWN, 1.5, FORE, 2.6, 0.3, -1.0])
	d.limbs.append([_head, Vector3.UP, 0.7, 1.0, 2.0, 0.3])
	d.drops = [[_wand_tip.get_parent(), global_basis.x * 3.0 + Vector3.UP * 5.0], [_bag, -global_basis.x * 2.0 + Vector3.UP * 4.0]]
	return d


func _death_pose(_dt: float, t: float) -> void:
	# the left hand goes to the forehead and stays there while she falls
	var k := AnimMath.smooth01(t / 0.3)
	_uarms[0].basis = _uarms[0].basis.slerp(Basis.from_euler(Vector3(2.5, 0.3, -0.7)), k * 0.5)
	_farms[0].basis = _farms[0].basis.slerp(Basis.from_euler(Vector3(1.9, 0.0, 0.3)), k * 0.5)
	_face.mood = -1.0


## First person: which of our own parts the driver sees (see ToyViewmodel).
func vm_spec() -> Dictionary:
	return {"parts": [[_farms[0], -1.0], [_farms[1], 1.0]], "anchor": _torso, "aim_w": 0.9,
		"offset": Vector3(0, 0.6, -1.1), "inward": -0.3}
