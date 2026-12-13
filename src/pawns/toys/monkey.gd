extends FighterToy
## Cymbal Monkey: the classic clockwork monkey with a team-coloured fez and vest, chattering teeth,
## big brass cymbals and a wind-up key in its back.
## Fire = cymbal CLASH: arms fly wide, slam together and release a short-range shockwave (light
## damage, big knockback, knocks props over; staggers other fighters a moment).
## Alt = dash (cooldown): a scrambling charge that bowls over whoever it runs into.
## Animation: bow-legged waddle (big hip roll, whole-body rocking, arms swinging out), cymbal
## anticipation -> clash -> ringing vibration, grinning jaw that chatters, springy fez tassel and tail.

const CLAP := 1
const MV_DASH := 1
const CLAP_HIT := 0.2
const CLAP_LEN := 0.55
const CLAP_NEXT := 0.7
const CLAP_DAMAGE := 30.0
const CLAP_REACH := 6.8
const DASH_COOLDOWN := 2.6
const DASH_TIME := 0.32
const DASH_SPEED := 26.0
const DASH_DAMAGE := 18.0
const SHOULDER := Vector3(0.72, 1.0, 0.0)

var _clap_cd := 0.0
var _dash_cd := 0.0
var _hit_done := true
var _fx_done := true

# rig
var _pelvis: Node3D
var _torso: Node3D
var _head: Node3D
var _jaw: Node3D
var _key: Node3D
var _tassel: Node3D
var _tail: Node3D
var _thighs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _uarms: Array[Node3D] = []
var _farms: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _cymbals: Array[Node3D] = []
var _tassel_s := Spring3.new(2.0, 0.2)
var _tail_s := Spring3.new(2.4, 0.25)
var _buzz := Spring.new(9.0, 0.12)            ## cymbal vibration after a clash
var _dash_w := Spring.new(4.0, 0.7)
var _key_a := 0.0
var _prev_v := Vector3.ZERO


func _init() -> void:
	super._init()
	kind = "monkey"
	display_name = "Cymbal Monkey"
	body_mass = 0.45
	max_health = 260.0
	fps_anchor = Vector3(0, 3.95, -0.6)
	tps_pivot = Vector3(0, 5.0, 0)
	tps_distance = 7.2
	tps_shoulder = 1.1
	possess_radius = 3.8
	eject_height = 5.6
	walk_speed = 8.2
	run_speed = 11.2
	jump_velocity = 11.0
	step_height = 1.0
	bot_range = 4.8
	anim_size = 5.0
	engine_sound = "clockwork"
	engine_top_speed = 11.0


# --- model ---------------------------------------------------------------------------------

func _build() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.0
	cap.height = 4.4
	col.shape = cap
	col.position.y = 2.2
	add_child(col)
	var fur := tmat(Color(0.55, 0.32, 0.17), 0.75, "plush")
	var face := tmat(Color(1.0, 0.84, 0.66), 0.45, "satin")
	var team := tteam(0.4, "gloss", Color(0.85, 0.2, 0.2))
	var gold := tmat(Color(1.0, 0.8, 0.32), 0.22, "metal", false)
	var white := tmat(Color(0.98, 0.98, 0.96), 0.2, "gloss", false)
	var dark := tmat(Color(0.12, 0.05, 0.05), 0.3, "gloss", false)
	var pink := tmat(Color(1.0, 0.55, 0.58), 0.4, "satin", false)

	ft_root = FighterToy.pv(model, Vector3.ZERO)
	_pelvis = FighterToy.pv(ft_root, Vector3(0, 1.42, 0))
	MeshGen.inst(MeshGen.blob(Vector3(1.4, 0.95, 1.1), 2.6, 0.0, 16), team, Vector3(0, 0.05, 0), _pelvis) # shorts
	MeshGen.rbox(Vector3(1.42, 0.16, 1.12), 0.07, gold, Vector3(0, 0.38, 0), _pelvis) # waistband
	# curly tail
	_tail = FighterToy.pv(_pelvis, Vector3(0, 0.05, 0.5))
	var curl := PackedVector3Array()
	for i in 22:
		var u := float(i) / 21.0
		var a := u * TAU * 1.25
		var r := 0.42 * (1.0 - u * 0.65)
		curl.append(Vector3(0.0, -0.1 + sin(a) * r + u * 0.9, 0.15 + u * 0.45 + (1.0 - cos(a)) * r))
	MeshGen.inst(MeshGen.tube(curl, 0.08, 8, "monkey_tail"), fur, Vector3.ZERO, _tail)
	# bowed legs with big hand-like feet
	for side in [-1.0, 1.0]:
		var thigh := FighterToy.pv(_pelvis, Vector3(side * 0.4, -0.12, 0))
		MeshGen.capsule(0.27, 0.75, team, Vector3(0, -0.22, 0), thigh) # trouser leg
		MeshGen.capsule(0.22, 0.7, fur, Vector3(0, -0.4, 0), thigh)
		var shin := FighterToy.pv(thigh, Vector3(0, -0.62, 0))
		MeshGen.sphere(0.22, fur, Vector3.ZERO, shin, 10)
		MeshGen.capsule(0.2, 0.66, fur, Vector3(0, -0.28, 0), shin)
		var foot := FighterToy.pv(shin, Vector3(0, -0.58, 0))
		MeshGen.rbox(Vector3(0.5, 0.24, 0.82), 0.11, face, Vector3(0, -0.08, -0.18), foot)
		for k in 3:
			MeshGen.sphere(0.1, face, Vector3((k - 1) * 0.15, -0.1, -0.6), foot, 8)
		_thighs.append(thigh)
		_shins.append(shin)
		_feet.append(foot)
	# torso: round furry body, beige tummy, open team vest with gold buttons, a gold bow tie
	_torso = FighterToy.pv(_pelvis, Vector3(0, 0.32, 0))
	MeshGen.inst(MeshGen.blob(Vector3(1.42, 1.45, 1.18), 2.2, 0.0, 18), fur, Vector3(0, 0.6, 0), _torso)
	MeshGen.inst(MeshGen.blob(Vector3(1.5, 1.32, 1.22), 2.6, 0.0, 18), team, Vector3(0, 0.66, 0.04), _torso) # vest
	MeshGen.inst(MeshGen.blob(Vector3(0.78, 1.1, 0.5), 2.2, 0.0, 14), face, Vector3(0, 0.55, -0.42), _torso) # tummy
	for side in [-1.0, 1.0]:
		for k in 2:
			MeshGen.sphere(0.07, gold, Vector3(side * 0.46, 0.85 - k * 0.38, -0.55), _torso, 8)
		var bow := MeshGen.sphere(0.17, gold, Vector3(side * 0.17, 1.22, -0.48), _torso, 10)
		bow.scale = Vector3(1.0, 0.65, 0.5)
	MeshGen.sphere(0.08, gold, Vector3(0, 1.22, -0.53), _torso, 8)
	# wind-up key in the back
	_key = FighterToy.pv(_torso, Vector3(0, 0.75, 0.62))
	var shaft := MeshGen.cylinder(0.09, 0.45, gold, Vector3(0, 0, 0.22), _key, -1.0, 8)
	shaft.rotation.x = PI * 0.5
	# flat butterfly key with a printed caution stripe across both lobes (it spins: easy to read)
	for side in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(0.44, 0.36, 0.07), 0.15, gold, Vector3(side * 0.28, 0, 0.48), _key)
	Livery.add(_key, "hazard", Vector2(0.96, 0.12), Vector3(0, 0, 0.517))
	# head: fur ball, heart-shaped beige face, big ears, huge eyes with lids, brows, grinning jaw
	_head = FighterToy.pv(_torso, Vector3(0, 1.28, 0))
	MeshGen.sphere(0.74, fur, Vector3(0, 0.62, 0.02), _head, 22)
	for side in [-1.0, 1.0]:
		MeshGen.sphere(0.34, face, Vector3(side * 0.24, 0.74, -0.44), _head, 14).scale = Vector3(1.0, 1.05, 0.62)
		var ear := FighterToy.pv(_head, Vector3(side * 0.76, 0.66, 0.0), Vector3(0, side * -0.3, side * -0.2))
		MeshGen.sphere(0.32, fur, Vector3.ZERO, ear, 12).scale = Vector3(0.45, 1.0, 1.0)
		MeshGen.sphere(0.22, pink, Vector3(side * -0.06, 0, -0.02), ear, 10).scale = Vector3(0.35, 1.0, 1.0)
	MeshGen.sphere(0.46, face, Vector3(0, 0.38, -0.42), _head, 18).scale = Vector3(1.15, 0.8, 0.8) # muzzle
	MeshGen.sphere(0.07, dark, Vector3(-0.08, 0.5, -0.8), _head, 6)
	MeshGen.sphere(0.07, dark, Vector3(0.08, 0.5, -0.8), _head, 6) # nostrils
	var lids: Array[Node3D] = []
	var irises: Array[Node3D] = []
	var brows: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		MeshGen.sphere(0.2, white, Vector3(side * 0.24, 0.8, -0.58), _head, 14).scale = Vector3(1.0, 1.15, 0.55)
		var iris := FighterToy.pv(_head, Vector3(side * 0.24, 0.78, -0.68))
		MeshGen.sphere(0.12, eye_material(), Vector3.ZERO, iris, 10).scale = Vector3(1.0, 1.1, 0.45)
		MeshGen.sphere(0.06, dark, Vector3(0, 0, -0.04), iris, 8).scale = Vector3(1.0, 1.1, 0.5)
		irises.append(iris)
		var lid := FighterToy.pv(_head, Vector3(side * 0.24, 1.03, -0.58))
		MeshGen.sphere(0.215, face, Vector3(0, -0.23, 0.0), lid, 12).scale = Vector3(1.03, 1.1, 0.62)
		lids.append(lid)
		var brow := FighterToy.pv(_head, Vector3(side * 0.25, 1.08, -0.66))
		MeshGen.rbox(Vector3(0.26, 0.06, 0.06), 0.025, dark, Vector3.ZERO, brow).rotation.z = side * -0.25
		brows.append(brow)
	# grin: dark mouth, upper teeth fixed, lower teeth on the jaw
	MeshGen.inst(MeshGen.blob(Vector3(0.62, 0.18, 0.2), 2.2, 0.0, 12), dark, Vector3(0, 0.22, -0.72), _head)
	MeshGen.rbox(Vector3(0.5, 0.09, 0.08), 0.03, white, Vector3(0, 0.27, -0.79), _head)
	_jaw = FighterToy.pv(_head, Vector3(0, 0.25, -0.45))
	MeshGen.inst(MeshGen.blob(Vector3(0.66, 0.2, 0.5), 2.2, 0.0, 12), face, Vector3(0, -0.12, -0.2), _jaw)
	MeshGen.rbox(Vector3(0.46, 0.08, 0.08), 0.03, white, Vector3(0, -0.04, -0.33), _jaw)
	MeshGen.inst(MeshGen.blob(Vector3(0.36, 0.08, 0.24), 2.0, 0.0, 10), pink, Vector3(0, -0.04, -0.2), _jaw) # tongue
	# fez with a swinging tassel
	var fez := FighterToy.pv(_head, Vector3(0.12, 1.28, 0.05), Vector3(0.0, 0.0, -0.18))
	MeshGen.inst(MeshGen.lathe(MeshGen.rounded_cyl_profile(0.32, 0.5, 0.06), 20, "monkey_fez"), team, Vector3(0, 0.12, 0), fez).scale = Vector3(1.0, 1.0, 1.0)
	MeshGen.cylinder(0.33, 0.1, gold, Vector3(0, -0.1, 0), fez, 0.34, 20)
	_tassel = FighterToy.pv(fez, Vector3(0, 0.38, 0))
	MeshGen.sphere(0.06, gold, Vector3.ZERO, _tassel, 6)
	MeshGen.cylinder(0.025, 0.4, gold, Vector3(0.18, -0.12, 0), _tassel, -1.0, 6).rotation.z = 1.1
	MeshGen.cylinder(0.08, 0.24, gold, Vector3(0.36, -0.32, 0), _tassel, 0.03, 8)
	# arms: long furry arms, beige hands, big brass cymbals facing each other
	for side in [-1.0, 1.0]:
		var ua := FighterToy.pv(_torso, Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z))
		MeshGen.sphere(0.27, team, Vector3.ZERO, ua, 10) # vest shoulder
		MeshGen.capsule(0.17, 0.95, fur, Vector3(0, -0.36, 0), ua)
		var fa := FighterToy.pv(ua, Vector3(0, -0.72, 0))
		MeshGen.capsule(0.155, 0.9, fur, Vector3(0, -0.33, 0), fa)
		var hand := FighterToy.pv(fa, Vector3(0, -0.68, 0))
		MeshGen.sphere(0.2, face, Vector3(0, -0.08, 0), hand, 10).scale = Vector3(0.9, 1.0, 1.1)
		var cym := FighterToy.pv(hand, Vector3(0, -0.1, -0.16), Vector3(PI * 0.5, 0, 0))
		var prof := PackedVector2Array([Vector2(0.0, 0.22), Vector2(0.1, 0.22), Vector2(0.14, 0.17), Vector2(0.2, 0.1), Vector2(0.27, 0.04),
			Vector2(0.72, -0.03), Vector2(0.74, -0.06), Vector2(0.71, -0.08), Vector2(0.26, -0.02), Vector2(0.0, -0.0)])
		MeshGen.inst(MeshGen.lathe(prof, 28, "cymbal"), gold, Vector3.ZERO, cym)
		MeshGen.torus(0.05, 0.11, Mats.toy(Color(0.45, 0.25, 0.12), 0.6, "satin"), Vector3(0, 0.26, 0), cym) # strap loop
		_uarms.append(ua)
		_farms.append(fa)
		_hands.append(hand)
		_cymbals.append(cym)

	ft_legs.setup(_pelvis, _thighs, _shins, _feet)
	ft_legs.ankle_height = 0.22
	ft_legs.toe_length = 0.42
	ft_legs.stance_width = 0.2
	ft_legs.knee_out = 0.4
	ft_legs.walk_speed = 3.0
	ft_legs.run_speed = 9.0
	ft_legs.sprint_speed = 14.0
	ft_legs.duty = Vector3(0.6, 0.4, 0.3)
	ft_legs.contact = Vector3(0.85, 1.05, 1.2)
	ft_legs.lift = Vector3(0.28, 0.4, 0.5)
	ft_legs.bob = Vector3(0.07, 0.1, 0.1)
	ft_legs.sway = Vector3(0.14, 0.08, 0.04)
	ft_legs.hip_roll = Vector3(0.16, 0.12, 0.08)
	ft_legs.hip_twist = Vector3(0.12, 0.16, 0.2)
	ft_legs.lean = Vector3(0.05, 0.15, 0.3)
	ft_face.setup(lids, irises, brows, null)
	ft_face.lid_open = 0.1
	ft_face.pupil_range = Vector2(0.07, 0.05)
	ft_face.brow_lift = 0.06
	# rest pose for the editor: cymbals held out at the sides
	_uarms[0].rotation = Vector3(-0.3, 0, -0.5)
	_uarms[1].rotation = Vector3(-0.3, 0, 0.5)
	_farms[0].rotation.x = -0.6
	_farms[1].rotation.x = -0.6
	_hands[0].rotation.y = PI * 0.5
	_hands[1].rotation.y = -PI * 0.5


# --- gameplay ------------------------------------------------------------------------------

func _speed_scale() -> float:
	if stunned():
		return 0.35
	return 0.75 if act == CLAP and act_t < 0.3 else 1.0


func _knockback_scale() -> float:
	return 0.6


func _act_len(_id: int) -> float:
	return CLAP_LEN


func _mv_len(_id: int) -> float:
	return DASH_TIME + 0.15


func _abilities(delta: float) -> void:
	_clap_cd -= delta
	_dash_cd -= delta
	hud_val = clampf(1.0 - maxf(_dash_cd, 0.0) / DASH_COOLDOWN, 0.0, 1.0)
	if dash_tick(delta):
		return
	if act == CLAP and not _hit_done and act_t >= CLAP_HIT:
		_hit_done = true
		var fwd := input.flat_forward()
		var center := global_position + Vector3.UP * 3.0 + fwd * 1.3
		var hits := shockwave(center, fwd, CLAP_REACH, 1.0, CLAP_DAMAGE, 17.0, 6.0, 40.0, 0.3, 0.75)
		Sfx.play_at("cymbal", center, 3.0, 0.06)
		for v in hits:
			Fx.impact(v.global_position + Vector3.UP * 1.4, -fwd, true)
	if stunned():
		return
	if input.alt_fire and _dash_cd <= 0.0:
		_dash_cd = DASH_COOLDOWN
		var dir := input.world_move()
		if dir.length() < 0.3:
			dir = input.flat_forward()
		dir = dir.normalized()
		dash_start(dir * DASH_SPEED + Vector3.UP * 3.0, DASH_TIME)
		start_mv(MV_DASH)
		Sfx.play_at("monkey_dash", global_position + Vector3.UP * 3.0, 0.0, 0.1)
		return
	if input.fire and _clap_cd <= 0.0:
		_clap_cd = CLAP_NEXT
		start_act(CLAP)
		_hit_done = false


func _on_dash_hit(o: Object, at: Vector3) -> void:
	var dir := Vector3(velocity.x, 0, velocity.z).normalized()
	if o is Pawn:
		if Combat.deal(o as Pawn, DASH_DAMAGE, attacker_id(), at, dir * 14.0 + Vector3.UP * 6.0):
			Fx.impact(at, -dir, true)
			Sfx.play_at("punch", at, -2.0)
	elif o is PhysicsProp:
		(o as PhysicsProp).hit(8.0, (dir + Vector3.UP * 0.4).normalized() * 22.0, at, attacker_id())


func _on_act(_id: int) -> void:
	_fx_done = false


func _on_mv(_id: int) -> void:
	if is_inside_tree():
		FighterFx.puff(global_position + Vector3.UP * 0.6, 1.0, 0.75, 6)


func ammo_text() -> String:
	if ft_awake_hint():
		return "%s CYMBALS   %s DASH" % [ft_key("LMB", "ZR"), ft_key("RMB", "ZL")]
	return "DASH READY" if hud_val >= 0.999 else "DASH %d%%" % int(hud_val * 100.0)


## Clash cosmetics on every peer at the strike frame.
func _animate(delta: float) -> void:
	super._animate(delta)
	if not alive:
		return
	if act == CLAP and not _fx_done and act_t >= CLAP_HIT:
		_fx_done = true
		_buzz.kick(1.0)
		var fwd := -global_basis.z
		var at := global_position + Vector3.UP * 3.0 + fwd * 1.3
		FighterFx.flash(at, Color(1.0, 0.85, 0.45), 0.6)
		FighterFx.ring(at, fwd, CLAP_REACH * 0.8, Color(1.0, 0.9, 0.55, 0.6), 0.28, 0.1)
		var tw := create_tween()
		tw.tween_interval(0.07)
		tw.tween_callback(func() -> void:
			if is_instance_valid(self):
				FighterFx.ring(at + fwd * 1.2, fwd, CLAP_REACH, Color(1.0, 0.95, 0.7, 0.4), 0.3, 0.06))
		FighterFx.shake(at, 0.8)
	if mv == MV_DASH and mv_t < DASH_TIME and Engine.get_physics_frames() % 3 == 0:
		var back := Vector3(velocity.x, 0, velocity.z)
		if back.length() > 8.0:
			var p := global_position + Vector3.UP * 2.2
			FighterFx.streak(p - back.normalized() * 0.5, p - back.normalized() * 3.5, Color(1.0, 0.95, 0.85), 0.6)


# --- animation -----------------------------------------------------------------------------

func _pose(dt: float) -> void:
	if not alive:
		return
	ft_t += dt
	var near := anim_lod == AnimLod.NEAR
	var xf := get_global_transform_interpolated()
	var stun := stunned()
	var dash := clampf(_dash_w.step(1.0 if (mv == MV_DASH and mv_t < DASH_TIME + 0.05) else 0.0, dt), 0.0, 1.2)
	pose_legs(dt, xf, near)
	var hit := ft_hit.step(Vector3.ZERO, dt)
	var land := ft_land.x
	var br := breath(dt, 0.4 if awake else 0.2, 0.02)
	var ring := _buzz.step(0.0, dt)
	var mv_w := ft_legs.moving
	var phase := TAU * ft_legs.phase
	var pitch := input.aim_pitch if awake else 0.0
	# clap timeline: 0 idle .. 1 spread .. 2 clash (and back)
	var spread := 0.0
	var clash := 0.0
	if act == CLAP and awake:
		spread = AnimMath.band(act_t, 0.0, 0.14) * (1.0 - AnimMath.band(act_t, 0.15, 0.2))
		clash = AnimMath.band(act_t, 0.15, 0.2) * (1.0 - AnimMath.band(act_t, 0.38, 0.55))
	# --- body: comical rocking waddle, lean back before the clash, forward into the dash
	var rock := -sin(phase) * 0.16 * mv_w
	var stun_w := sin(ft_t * 9.0) * 0.14 if stun else 0.0
	_torso.rotation = Vector3(-ft_legs.lean_fwd * 0.6 - dash * 0.55 + spread * 0.18 - clash * 0.12 + br + hit.x * 0.6 - land * 0.06 + (0.15 if not awake else 0.0),
		ft_legs.torso_yaw * 0.8 + hit.y * 0.5, -ft_legs.lean_side + rock + hit.z * 0.6 + stun_w)
	_head.rotation = Vector3(pitch * 0.35 - spread * 0.12 + clash * 0.1 + dash * 0.4 + hit.x * 0.4 + (0.35 if not awake else 0.0) + absf(sin(phase)) * 0.06 * mv_w,
		-ft_legs.torso_yaw * 0.4 + sin(ft_t * 1.7) * 0.05 * (1.0 - mv_w), -rock * 0.6 - stun_w * 1.4)
	# chattering grin: snaps open on the clash, chatters while dashing
	var jaw := 0.04 + clash * 0.4 + absf(sin(ft_t * 28.0)) * 0.25 * dash
	if not awake:
		jaw = 0.0
	_jaw.rotation.x = lerpf(_jaw.rotation.x, -jaw, 1.0 - exp(-25.0 * dt)) # negative = open
	# fez tassel and tail swing with the motion
	var acc := (velocity - _prev_v) / maxf(dt, 0.001)
	_prev_v = velocity
	var la := global_basis.inverse() * acc
	var ts := _tassel_s.step(Vector3(clampf(la.z * 0.006, -0.6, 0.6) - hit.x * 0.3, 0.0, clampf(-la.x * 0.006, -0.6, 0.6) + rock * 1.5), dt)
	_tassel.rotation = Vector3(ts.x, 0.0, ts.z)
	var tl := _tail_s.step(Vector3(clampf(la.z * 0.004, -0.4, 0.4), sin(phase) * 0.3 * mv_w, 0.0), dt)
	_tail.rotation = Vector3(tl.x, tl.y, 0.0)
	# --- arms: cymbals face each other; idle by the sides, swing out while waddling
	var torso_m := ft_mxf(_torso)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var sw := ft_legs.arm_swing(i) * 0.35 * mv_w
		var idle := Vector3(side * 1.08, 0.2 + absf(sw) * 0.3, -0.5 + sw * 0.5)
		var wide := Vector3(side * 1.7, 1.15, -0.28)
		var shut := Vector3(side * 0.22, 1.0, -1.15)
		var back := Vector3(side * 0.95, 0.65, 0.75)
		var w := idle.lerp(wide, spread)
		w = w.lerp(shut, clash)
		w = w.lerp(back, clampf(dash, 0.0, 1.0))
		if not awake:
			w = Vector3(side * 0.95, -0.25, -0.25)
		# ringing cymbals buzz after the clash
		w += Vector3(side * ring * 0.12, sin(ft_t * 70.0 + i) * absf(ring) * 0.05, 0.0)
		var inward := Vector3(-side, 0.0, -0.15).normalized()
		if not awake:
			inward = Vector3(-side * 0.6, -0.3, -0.6).normalized()
		reach(_uarms[i], _farms[i], _hands[i], torso_m, torso_m * w, FighterToy.aim_b(torso_m.basis * inward, torso_m.basis * Vector3.UP),
			torso_m.basis * Vector3(side * 1.0, -0.6, 0.5))
	# --- wind-up key: turns steadily, faster when moving
	_key_a += dt * ((1.2 + mv_w * 7.0 + dash * 12.0) if awake else 0.0)
	_key.rotation.z = _key_a
	if near:
		ft_face.talk = 0.0
		pose_face(dt, 1.0 if (act != 0 or dash > 0.3) else 0.25, Vector2(0.0, pitch * 0.5) if awake and act != 0 else null)


func _on_step(_foot: int, at: Vector3) -> void:
	Sfx.play_at("step", at, -10.0, 0.18, 45.0, false)


# --- bots ----------------------------------------------------------------------------------

func bot_combat(bot: Node, out: InputState, target: Pawn, dist: float, aim_err: float, _delta: float) -> void:
	var skill: float = bot.get("skill")
	var dash_ready := hud_val >= 0.999
	# low on health and cornered: dash away
	if dash_ready and health_ratio() < 0.3 and dist < 7.0 and randf() < 0.05 + skill * 0.1:
		out.move = Vector2(randf_range(-1.0, 1.0), -1.0)
		out.alt_fire = true
		return
	# gap closer: dash straight at the target
	if dash_ready and dist > 9.0 and dist < 22.0 and aim_err < 0.25 and randf() < 0.04 + skill * 0.08:
		out.move = Vector2(0.0, 1.0)
		out.alt_fire = true
		return
	out.sprint = dist > 9.0
	if dist < CLAP_REACH * 0.95:
		out.fire = aim_err < 0.6 and FighterToy.bot_ready(bot)


# --- death -------------------------------------------------------------------------------------

## The cymbal monkey runs down like the real thing: clash... clash...... clash, slower each time,
## then it topples over, the cymbals roll away and the key springs out.
const DIE_TIP := 1.05


func death_time() -> float:
	return 1.9


func _death_rig() -> Dictionary:
	var d := super._death_rig()
	d.late = true
	d.mass = 0.5
	d.bounce = 0.3
	d.limbs.append([_head, Vector3.UP, 0.6, 1.2, 2.0, 0.25])
	return d


var _die_phase := 0.0
var _die_tipped := false
var _die_clashes := 0


func _death_begin() -> void:
	Sfx.play_at("clockwork", global_position + Vector3.UP * 2.0, -3.0, 0.05, 70.0, false)
	_limp.gravity_w = 0.0


func _death_pose(dt: float, t: float) -> void:
	var run := 1.0 - AnimMath.smooth01(t / DIE_TIP)
	_die_phase += dt * TAU * 1.5 * run
	# arms open wide and clash together, each beat slower
	var c := 0.5 - 0.5 * cos(_die_phase)
	var torso_m := ft_mxf(_torso)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var wide := Vector3(side * 1.6, 1.0, -0.35)
		var shut := Vector3(side * 0.24, 1.0, -1.1)
		var w := wide.lerp(shut, c * run + (1.0 - run) * 0.3)
		w.y -= (1.0 - run) * 0.6
		reach(_uarms[i], _farms[i], _hands[i], torso_m, torso_m * w, FighterToy.aim_b(torso_m.basis * Vector3(-side, 0.0, -0.15).normalized(), torso_m.basis * Vector3.UP),
			torso_m.basis * Vector3(side * 1.0, -0.6, 0.5))
	var beats := int((_die_phase - PI) / TAU) + 1
	if beats > _die_clashes and _die_phase > PI:
		_die_clashes = beats
		if run > 0.15 and anim_lod == AnimLod.NEAR:
			Sfx.play_at("cymbal", global_position + Vector3.UP * 2.0, -4.0 - (1.0 - run) * 8.0, 0.05, 80.0, false)
	_jaw.rotation.x = -c * 0.35 * run
	_key.rotation.z += dt * 7.0 * run
	_torso.rotation.x = (1.0 - run) * 0.3
	_limp.gravity_w = 1.0 - run
	if t >= DIE_TIP and not _die_tipped:
		_die_tipped = true
		var fwd := -global_basis.z
		start_corpse(-fwd * 1.0 + Vector3.UP * 0.5, Vector3.UP.cross(-fwd) * 2.6)
		for cy in _cymbals:
			drop_part(cy, Vector3(randf_range(-3, 3), 4.0, randf_range(-3, 3)))
		drop_part(_key, Vector3.UP * 7.0 + global_basis.z * 2.0)
		Sfx.play_at("key_pop", global_position + Vector3.UP * 2.0, 0.0, 0.1, 60.0, false)


## First person: which of our own parts the driver sees (see ToyViewmodel).
func vm_spec() -> Dictionary:
	return {"parts": [[_farms[0], -1.0], [_farms[1], 1.0]], "anchor": _torso, "aim_w": 0.4,
		"offset": Vector3(0, 0.85, -1.0), "inward": 0.2}
