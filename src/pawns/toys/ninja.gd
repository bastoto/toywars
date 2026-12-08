extends FighterToy
## Ninja action figure: dark gi, team-coloured sash and headband with long tails, a katana on the
## back, a pouch of throwing stars.
## Fire = a fan of three throwing stars (backhand flick, alternating hands). Limited stars that
## refill on their own after a short pause. Alt = dash (in the move direction; in the air it is a
## flipping vault). Double jump with a front flip. Light and fast, fragile.

const THROW_R := 1
const THROW_L := 2
const MV_DASH := 1
const MV_VAULT := 2
const MV_FLIP := 3
const THROW_LEN := 0.42
const THROW_REL := 0.12
const THROW_NEXT := 0.45
const STARS_MAX := 12
const STAR_DAMAGE := 12.0
const STAR_SPEED := 82.0
const REGEN_DELAY := 0.6
const REGEN_EVERY := 0.28
const DASH_COOLDOWN := 1.6
const DASH_TIME := 0.22
const DASH_SPEED := 32.0

var _stars := STARS_MAX
var _regen_t := 0.0
var _throw_cd := 0.0
var _dash_cd := 0.0
var _released := true
var _next_hand := THROW_R
var _bot_dodge_t := 0.0
var _bot_hp := -1.0

# rig
var _pelvis: Node3D
var _torso: Node3D
var _chest: Node3D
var _head: Node3D
var _thighs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _uarms: Array[Node3D] = []
var _farms: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _held: Array[Node3D] = []              ## star shown in each hand before the throw
var _band_tails: Array[Node3D] = []
var _sash_tails: Array[Node3D] = []
var _band_s: Array[Spring3] = [Spring3.new(2.2, 0.3), Spring3.new(1.8, 0.25)]
var _sash_s: Array[Spring3] = [Spring3.new(2.4, 0.3), Spring3.new(2.0, 0.25)]
var _dash_w := Spring.new(5.0, 0.75)
var _crouch_s := Spring.new(3.0, 0.8)
var _prev_v := Vector3.ZERO


func _init() -> void:
	super._init()
	kind = "ninja"
	display_name = "Ninja"
	body_mass = 0.2
	max_health = 210.0
	fps_anchor = Vector3(0, 5.15, -0.45)
	tps_pivot = Vector3(0, 6.0, 0)
	tps_distance = 7.6
	tps_shoulder = 1.2
	possess_radius = 3.8
	eject_height = 6.6
	walk_speed = 10.0
	run_speed = 13.8
	jump_velocity = 12.5
	max_jumps = 2
	step_height = 1.2
	bot_range = 15.0
	anim_size = 6.0


# --- model ---------------------------------------------------------------------------------

func _build() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.8
	cap.height = 5.8
	col.shape = cap
	col.position.y = 2.9
	add_child(col)
	var gi := tmat(Color(0.2, 0.22, 0.34), 0.72, "matte")
	var wrap := tmat(Color(0.55, 0.57, 0.64), 0.75, "matte")
	var team := tteam(0.4, "gloss", Color(0.85, 0.15, 0.18))
	var skin := tmat(Color(1.0, 0.82, 0.68), 0.5, "satin")
	var white := tmat(Color(0.98, 0.98, 0.98), 0.2, "gloss", false)
	var dark := tmat(Color(0.05, 0.05, 0.07), 0.35, "gloss", false)
	var steel := tmat(Color(0.8, 0.83, 0.88), 0.22, "metal", false)

	ft_root = FighterToy.pv(model, Vector3.ZERO)
	_pelvis = FighterToy.pv(ft_root, Vector3(0, 2.65, 0))
	MeshGen.inst(MeshGen.blob(Vector3(1.1, 0.75, 0.82), 2.4, 0.0, 16), gi, Vector3(0, -0.02, 0), _pelvis)
	# team sash with a knot and two tails
	MeshGen.inst(MeshGen.lathe(MeshGen.rounded_cyl_profile(0.6, 0.3, 0.1), 20, "ninja_sash"), team, Vector3(0, 0.26, 0), _pelvis).scale = Vector3(1.0, 1.0, 0.78)
	MeshGen.sphere(0.17, team, Vector3(-0.32, 0.26, -0.45), _pelvis, 10).scale = Vector3(1.0, 0.8, 0.7)
	var parent := FighterToy.pv(_pelvis, Vector3(-0.32, 0.2, -0.48))
	for k in 2:
		var tail := FighterToy.pv(parent, Vector3(0, -0.02, 0) if k == 0 else Vector3(0, -0.5, 0))
		MeshGen.rbox(Vector3(0.18, 0.55, 0.05), 0.03, team, Vector3(0, -0.26, 0), tail)
		_sash_tails.append(tail)
		parent = tail
	MeshGen.rbox(Vector3(0.36, 0.3, 0.16), 0.06, wrap, Vector3(0.45, 0.12, 0.3), _pelvis).rotation.y = -0.6 # star pouch
	# legs: baggy trousers, wrapped shins, split-toe tabi
	for side in [-1.0, 1.0]:
		var thigh := FighterToy.pv(_pelvis, Vector3(side * 0.3, -0.1, 0))
		MeshGen.sphere(0.36, gi, Vector3(0, -0.45, 0.02), thigh, 14).scale = Vector3(0.9, 1.7, 0.95)
		var shin := FighterToy.pv(thigh, Vector3(0, -1.25, 0))
		MeshGen.sphere(0.24, gi, Vector3.ZERO, shin, 10)
		MeshGen.capsule(0.21, 1.15, wrap, Vector3(0, -0.56, 0), shin)
		for k in 3:
			MeshGen.torus(0.19, 0.25, wrap, Vector3(0, -0.25 - k * 0.3, 0), shin).rotation.z = 0.15 * side
		var foot := FighterToy.pv(shin, Vector3(0, -1.2, 0))
		MeshGen.rbox(Vector3(0.4, 0.26, 0.82), 0.12, gi, Vector3(0, -0.08, -0.18), foot)
		MeshGen.rbox(Vector3(0.03, 0.18, 0.22), 0.01, dark, Vector3(side * -0.06, -0.1, -0.52), foot) # split toe
		_thighs.append(thigh)
		_shins.append(shin)
		_feet.append(foot)
	# torso: slim gi, crossed collar, katana slung across the back
	_torso = FighterToy.pv(_pelvis, Vector3(0, 0.3, 0))
	MeshGen.capsule(0.5, 1.1, gi, Vector3(0, 0.3, 0), _torso).scale = Vector3(1.0, 1.0, 0.78)
	_chest = FighterToy.pv(_torso, Vector3(0, 0.6, 0))
	MeshGen.inst(MeshGen.blob(Vector3(1.32, 1.2, 0.9), 2.4, 0.0, 18), gi, Vector3(0, 0.4, 0), _chest)
	for side in [-1.0, 1.0]:
		var lapel := MeshGen.rbox(Vector3(0.18, 1.1, 0.06), 0.04, wrap, Vector3(side * 0.16, 0.42, -0.44), _chest)
		lapel.rotation = Vector3(0.12, 0.0, -side * 0.42)
	var saya := FighterToy.pv(_chest, Vector3(0, 0.45, 0.5), Vector3(0, 0, 0.8))
	MeshGen.rbox(Vector3(0.17, 2.4, 0.12), 0.06, dark, Vector3(0, -0.2, 0), saya)
	MeshGen.rbox(Vector3(0.36, 0.06, 0.3), 0.03, steel, Vector3(0, 1.02, 0), saya) # tsuba
	MeshGen.cylinder(0.08, 0.6, team, Vector3(0, 1.35, 0), saya, -1.0, 8) # hilt wrap
	MeshGen.sphere(0.09, steel, Vector3(0, 1.66, 0), saya, 8)
	# head: hood, skin eye band, big eyes with lids and angry brows, headband with long tails
	_head = FighterToy.pv(_chest, Vector3(0, 1.08, 0))
	MeshGen.cylinder(0.2, 0.35, gi, Vector3(0, 0.1, 0), _head, -1.0, 10)
	MeshGen.sphere(0.5, gi, Vector3(0, 0.55, 0.02), _head, 20).scale = Vector3(0.95, 1.05, 1.0)
	MeshGen.inst(MeshGen.blob(Vector3(0.78, 0.3, 0.32), 2.6, 0.0, 14), skin, Vector3(0, 0.62, -0.36), _head)
	MeshGen.sphere(0.12, gi, Vector3(0, 0.44, -0.46), _head, 8).scale = Vector3(0.9, 0.8, 0.9) # nose under the mask
	var lids: Array[Node3D] = []
	var irises: Array[Node3D] = []
	var brows: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		MeshGen.sphere(0.12, white, Vector3(side * 0.17, 0.62, -0.47), _head, 12).scale = Vector3(1.1, 0.9, 0.45)
		var iris := FighterToy.pv(_head, Vector3(side * 0.17, 0.61, -0.52))
		MeshGen.sphere(0.075, eye_material(), Vector3.ZERO, iris, 10).scale = Vector3(1.0, 1.0, 0.45)
		MeshGen.sphere(0.038, dark, Vector3(0, 0, -0.03), iris, 6).scale = Vector3(1.0, 1.0, 0.5)
		irises.append(iris)
		var lid := FighterToy.pv(_head, Vector3(side * 0.17, 0.73, -0.46))
		MeshGen.sphere(0.13, skin, Vector3(0, -0.12, 0.0), lid, 12).scale = Vector3(1.08, 0.95, 0.55)
		lids.append(lid)
		var brow := FighterToy.pv(_head, Vector3(side * 0.18, 0.76, -0.5))
		MeshGen.rbox(Vector3(0.24, 0.06, 0.06), 0.025, dark, Vector3.ZERO, brow).rotation.z = side * 0.3
		brows.append(brow)
	MeshGen.torus(0.47, 0.56, team, Vector3(0, 0.84, 0.02), _head).scale = Vector3(1.0, 1.5, 1.0) # headband
	MeshGen.rbox(Vector3(0.2, 0.12, 0.08), 0.04, steel, Vector3(0, 0.84, -0.53), _head) # forehead plate
	MeshGen.sphere(0.13, team, Vector3(0, 0.84, 0.55), _head, 10) # knot
	for side in [-1.0, 1.0]:
		var bt := FighterToy.pv(_head, Vector3(side * 0.08, 0.82, 0.58), Vector3(-0.7, side * 0.25, 0))
		MeshGen.rbox(Vector3(0.14, 0.9, 0.04), 0.03, team, Vector3(0, -0.45, 0), bt)
		_band_tails.append(bt)
	# arms: sleeves, wrapped forearms, gloved hands; a star waiting in each hand
	for side in [-1.0, 1.0]:
		var ua := FighterToy.pv(_chest, Vector3(side * 0.72, 0.78, 0))
		MeshGen.sphere(0.26, gi, Vector3.ZERO, ua, 10)
		MeshGen.capsule(0.22, 1.0, gi, Vector3(0, -0.4, 0), ua)
		var fa := FighterToy.pv(ua, Vector3(0, -0.85, 0))
		MeshGen.capsule(0.17, 0.9, wrap, Vector3(0, -0.38, 0), fa)
		var hand := FighterToy.pv(fa, Vector3(0, -0.8, 0))
		MeshGen.sphere(0.17, gi, Vector3(0, -0.07, 0), hand, 10).scale = Vector3(0.85, 1.1, 1.0)
		var held := FighterToy.pv(hand, Vector3(0, -0.12, -0.18))
		MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(4, 0.3, 0.09), 0.05, 0.015, "ninja_star"), steel, Vector3.ZERO, held).rotation.x = PI * 0.5
		held.visible = false
		_uarms.append(ua)
		_farms.append(fa)
		_hands.append(hand)
		_held.append(held)

	ft_legs.setup(_pelvis, _thighs, _shins, _feet)
	ft_legs.ankle_height = 0.21
	ft_legs.toe_length = 0.36
	ft_legs.stance_width = 0.08
	ft_legs.knee_out = 0.18
	ft_legs.walk_speed = 4.0
	ft_legs.run_speed = 11.0
	ft_legs.sprint_speed = 14.0
	ft_legs.lift = Vector3(0.16, 0.4, 0.55)
	ft_legs.lean = Vector3(0.06, 0.2, 0.35)
	ft_face.setup(lids, irises, brows, null)
	ft_face.lid_open = 0.15
	ft_face.pupil_range = Vector2(0.05, 0.03)
	ft_face.brow_lift = 0.04
	# rest pose for the editor: arms ready
	_uarms[0].rotation = Vector3(-0.5, 0, -0.25)
	_farms[0].rotation.x = -1.2
	_uarms[1].rotation = Vector3(0.1, 0, 0.2)


func _ready() -> void:
	super._ready()
	_bot_hp = health


# --- gameplay ------------------------------------------------------------------------------

func _speed_scale() -> float:
	return 0.35 if stunned() else 1.0


func _knockback_scale() -> float:
	return 0.8


func _act_len(_id: int) -> float:
	return THROW_LEN


func _mv_len(id: int) -> float:
	match id:
		MV_DASH:
			return DASH_TIME + 0.1
		MV_VAULT:
			return 0.6
	return 0.5


func _on_air_jump() -> void:
	start_mv(MV_FLIP)
	Sfx.play_at("hop", global_position + Vector3.UP * 2.0, -4.0)


func _abilities(delta: float) -> void:
	_throw_cd -= delta
	_dash_cd -= delta
	_bot_dodge_t -= delta
	# stars refill one by one after a short pause
	_regen_t += delta
	if _stars < STARS_MAX and _regen_t >= REGEN_DELAY:
		_regen_t -= REGEN_EVERY
		_stars += 1
	hud_val = float(_stars) + clampf(1.0 - maxf(_dash_cd, 0.0) / DASH_COOLDOWN, 0.0, 1.0) * 0.99
	if dash_tick(delta):
		pass
	if (act == THROW_R or act == THROW_L) and not _released and act_t >= THROW_REL:
		_released = true
		_throw_stars()
	if stunned():
		return
	if input.alt_fire and _dash_cd <= 0.0 and not dashing():
		_dash_cd = DASH_COOLDOWN
		var dir := input.world_move()
		if dir.length() < 0.3:
			dir = input.flat_forward()
		dir = dir.normalized()
		if is_on_floor():
			dash_start(dir * DASH_SPEED, DASH_TIME)
			start_mv(MV_DASH)
		else:
			dash_start(dir * DASH_SPEED * 0.7 + Vector3.UP * 9.0, 0.3)
			start_mv(MV_VAULT)
		Sfx.play_at("ninja_dash", global_position + Vector3.UP * 2.0, 0.0, 0.1)
	if input.fire and _throw_cd <= 0.0 and _stars >= 1:
		_throw_cd = THROW_NEXT
		start_act(_next_hand)
		_next_hand = THROW_L if _next_hand == THROW_R else THROW_R
		_released = false


func _throw_stars() -> void:
	if Game.match_node == null:
		return
	var right := input.flat_right()
	var side := 1.0 if act == THROW_R else -1.0
	var from := global_position + Vector3.UP * 4.1 + input.flat_forward() * 0.9 + right * side * 0.45
	var target := aim_target()
	var dir := (target - from).normalized()
	var n := mini(3, _stars)
	_stars -= n
	_regen_t = 0.0
	for i in n:
		var a := (float(i) - float(n - 1) * 0.5) * 0.065
		var d := dir.rotated(Vector3.UP, a)
		var p := Projectile.new()
		p.visual_kind = "star"
		p.setup(from + d * 0.2 * i, d * STAR_SPEED, self)
		p.gravity_scale = 0.05
		p.damage = STAR_DAMAGE
		p.knockback = 3.0
		p.lifetime = 1.6
		p.fx_scale = 0.3
		p.spin = Vector3(0, 34.0, 0)
		var vis := ProjectileVisuals.make("star")
		p.add_child(vis)
		p.visual = vis
		Game.match_node.add_projectile(p)
	Sfx.play_at("star_throw", from, 0.0, 0.1)


func _on_mv(id: int) -> void:
	if not is_inside_tree():
		return
	if id == MV_DASH or id == MV_VAULT:
		FighterFx.puff(global_position + Vector3.UP * 1.5, 1.3, 0.3, 8)
	elif id == MV_FLIP:
		FighterFx.puff(global_position + Vector3.UP * 0.2, 0.7, 0.85, 4)


func _hud_unpack(v: float) -> void:
	hud_val = v
	_stars = int(floor(v))


func ammo_text() -> String:
	if ft_awake_hint():
		return "%s STARS   %s DASH   %s x2 JUMP" % [ft_key("LMB", "ZR"), ft_key("RMB", "ZL"), ft_key("SPACE", "A")]
	var dash := clampf(fmod(hud_val, 1.0) / 0.99, 0.0, 1.0)
	var d := "DASH READY" if dash >= 0.999 else "DASH %d%%" % int(dash * 100.0)
	return "STARS %d/%d   %s" % [_stars, STARS_MAX, d]


func _animate(delta: float) -> void:
	super._animate(delta)
	if alive and (mv == MV_DASH) and mv_t < DASH_TIME and Engine.get_physics_frames() % 2 == 0:
		var v := Vector3(velocity.x, 0, velocity.z)
		if v.length() > 10.0:
			var p := global_position + Vector3.UP * 3.0
			FighterFx.streak(p - v.normalized() * 0.6, p - v.normalized() * 4.0, Color(0.7, 0.75, 1.0), 0.5)


# --- animation -----------------------------------------------------------------------------

func _pose(dt: float) -> void:
	if not alive:
		return
	ft_t += dt
	var near := anim_lod == AnimLod.NEAR
	var xf := get_global_transform_interpolated()
	var stun := stunned()
	var throwing := (act == THROW_R or act == THROW_L) and awake
	var dashing_now := mv == MV_DASH and mv_t < DASH_TIME + 0.04
	var dw := clampf(_dash_w.step(1.0 if dashing_now else 0.0, dt), 0.0, 1.2)
	# whole-body flip (double jump: front flip; vault: forward roll in the air) around the hips
	var flip := 0.0
	if mv == MV_FLIP:
		flip = -TAU * AnimMath.smoother01(mv_t / 0.45)
	elif mv == MV_VAULT:
		flip = -TAU * AnimMath.smoother01(mv_t / 0.55)
	var c := Vector3(0, 2.9, 0)
	var rb := Basis(Vector3.RIGHT, flip)
	ft_root.transform = Transform3D(rb, c - rb * c)
	# ninja stance: a low ready crouch when fighting
	ft_legs.crouch = clampf(_crouch_s.step(0.3 if (awake and (throwing or input.fire)) else (0.12 if awake else 0.0), dt) + dw * 0.4, 0.0, 1.0)
	pose_legs(dt, xf * ft_root.transform, near, flip == 0.0)
	var hit := ft_hit.step(Vector3.ZERO, dt)
	var land := ft_land.x
	var br := breath(dt, 0.35 if awake else 0.2, 0.012)
	var pitch := input.aim_pitch if awake else 0.0
	# throw timeline: wind across the body -> flick -> follow-through
	var side := 1.0 if act == THROW_R else -1.0
	var wind := 0.0
	var flick := 0.0
	if throwing:
		wind = AnimMath.band(act_t, 0.0, 0.09) * (1.0 - AnimMath.band(act_t, 0.09, 0.14))
		flick = AnimMath.band(act_t, 0.09, 0.15) * (1.0 - AnimMath.band(act_t, 0.28, 0.42))
	var stun_w := sin(ft_t * 9.0) * 0.12 if stun else 0.0
	_torso.rotation = Vector3(-ft_legs.lean_fwd * 0.5 - dw * 0.35 + br + hit.x * 0.5 - land * 0.05,
		ft_legs.torso_yaw * 0.6 + side * (wind * 0.45 - flick * 0.35) + hit.y * 0.5, -ft_legs.lean_side + hit.z * 0.5 + stun_w)
	_chest.rotation = Vector3(pitch * 0.2 - ft_legs.lean_fwd * 0.3 - dw * 0.2 + hit.x * 0.3,
		ft_legs.torso_yaw * 0.4 + side * (wind * 0.35 - flick * 0.3), hit.z * 0.4)
	if not awake:
		_chest.rotation.x += 0.1
	var chest_m := ft_mxf(_chest)
	_head.rotation = Vector3(pitch * 0.45 + hit.x * 0.3 + (-0.3 if not awake else 0.0) + dw * 0.3,
		-(_chest.rotation.y + _torso.rotation.y) * 0.8, -stun_w * 1.3 + hit.z * 0.3)
	# --- arms
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var thrower := throwing and ((i == 1) == (act == THROW_R))
		# ready guard: lead hand forward open, rear hand low with a star
		var w := Vector3(s * 0.55, 0.0, -0.75) if i == 0 else Vector3(s * 0.7, -0.35, -0.45)
		var dirv := Vector3(0.0, -0.2, -1.0)
		if not awake:
			w = Vector3(s * 0.85, -1.4, -0.15)
			dirv = Vector3(s * 0.2, -1.0, -0.2)
		elif ft_legs.run_w > 0.5 and not throwing and not dashing_now:
			# running ninja: arms swept back
			var k := clampf((ft_legs.run_w - 0.5) * 2.0, 0.0, 1.0)
			w = w.lerp(Vector3(s * 0.75, -0.25, 0.85), k)
			dirv = dirv.lerp(Vector3(0, -0.6, 1.0), k)
		if thrower:
			var p_wind := Vector3(-s * 0.55, 0.6, -0.2)
			var p_out := Vector3(s * 0.55, 0.55, -1.55)
			w = w.lerp(p_wind, wind)
			w = w.lerp(p_out, flick)
			dirv = dirv.lerp(Vector3(-s * 0.4, 0.0, -1.0), wind).lerp(Vector3(s * 0.25, 0.0, -1.0), flick)
		elif throwing:
			w = w.lerp(Vector3(s * 0.35, 0.3, -0.9), 0.5) # off hand guards the chest
		if dw > 0.05:
			w = w.lerp(Vector3(s * 0.8, -0.1, 0.9), clampf(dw, 0.0, 1.0))
			dirv = dirv.lerp(Vector3(0, -0.4, 1.0), clampf(dw, 0.0, 1.0))
		if flip != 0.0:
			w = w.lerp(Vector3(s * 0.45, 0.1, -0.55), 0.8) # tucked
		_held[i].visible = thrower and act_t < THROW_REL + 0.02
		reach(_uarms[i], _farms[i], _hands[i], chest_m, chest_m * w, FighterToy.aim_b(chest_m.basis * dirv.normalized(), chest_m.basis * Vector3(0, 1, 0.2)),
			chest_m.basis * Vector3(s * 1.0, -0.6, 0.4))
	# --- headband + sash tails stream behind
	var acc := (velocity - _prev_v) / maxf(dt, 0.001)
	_prev_v = velocity
	var lv := global_basis.inverse() * velocity
	var la := global_basis.inverse() * acc
	var stream := clampf(-lv.z * 0.06, -0.3, 1.1) + clampf(-lv.y * 0.04, -0.4, 0.6)
	for i in 2:
		var bs := _band_s[i].step(Vector3(stream * (0.6 + i * 0.3) - la.z * 0.003, 0.0, clampf(-la.x * 0.004, -0.5, 0.5) + sin(ft_t * 7.0 + i) * 0.08 * clampf(-lv.z * 0.1, 0.0, 1.0)), dt)
		_band_tails[i].rotation = Vector3(-0.6 - bs.x * 0.9, (-0.25 if i == 0 else 0.25), bs.z)
		var ss := _sash_s[i].step(Vector3(stream * (0.5 + i * 0.4) - la.z * 0.002, 0.0, clampf(-la.x * 0.003, -0.4, 0.4)), dt)
		_sash_tails[i].rotation = Vector3(-ss.x * 0.8, 0.0, ss.z)
	if near:
		pose_face(dt, 1.0 if (throwing or dw > 0.2) else 0.45, Vector2(0.0, pitch * 0.5) if awake else null)


func _on_step(_foot: int, at: Vector3) -> void:
	Sfx.play_at("step", at, -14.0, 0.15, 35.0, false)


# --- bots ----------------------------------------------------------------------------------

func bot_combat(bot: Node, out: InputState, _target: Pawn, dist: float, aim_err: float, delta: float) -> void:
	var skill: float = bot.get("skill")
	var stars := int(floor(hud_val))
	var dash_ready := fmod(hud_val, 1.0) >= 0.98
	# took a hit recently: sidestep dash (and sometimes a double-jump flip)
	if _bot_hp >= 0.0 and health < _bot_hp - 8.0:
		_bot_dodge_t = 0.25
	_bot_hp = health
	if _bot_dodge_t > 0.0 and dash_ready and randf() < 0.3 + skill * 0.5:
		out.move = Vector2(signf(randf() - 0.5), 0.2)
		out.alt_fire = true
	# out of stars and the enemy is close: back off with a dash, then keep the distance
	if stars < 3:
		out.fire = false
		if dist < 9.0:
			out.move = Vector2(out.move.x, -1.0)
			if dash_ready and randf() < delta * 2.0:
				out.alt_fire = true
		return
	out.fire = aim_err < lerpf(0.12, 0.06, skill) * 1.4 and dist < 45.0 and FighterToy.bot_ready(bot)
	if randf() < delta * 0.3 * skill:
		out.jump = true # a double jump comes from the controller's own jump presses


# --- death -------------------------------------------------------------------------------------

## The ninja crumples: knees give, a half spin, face down; headband tails and sash keep fluttering.
func death_time() -> float:
	return 1.3


func _death_rig() -> Dictionary:
	var d := super._death_rig()
	d.ang = (d.ang as Vector3) + Vector3(0, 3.5, 0)
	for i in 2:
		d.limbs.append([_thighs[i], Vector3.DOWN, 1.1, 1.25, 2.4, 0.3])
		d.limbs.append([_shins[i], Vector3.DOWN, 1.5, 1.2, 2.8, 0.32, 1.0])
		d.limbs.append([_uarms[i], Vector3.DOWN, 1.8, 0.85, 2.2, 0.28])
		d.limbs.append([_farms[i], Vector3.DOWN, 1.5, 0.8, 2.6, 0.3, -1.0])
	d.limbs.append([_head, Vector3.UP, 0.7, 1.0, 2.0, 0.3])
	for h in _held:
		h.visible = false
	return d


## First person: which of our own parts the driver sees (see ToyViewmodel).
func vm_spec() -> Dictionary:
	return {"parts": [[_farms[0], -1.0], [_farms[1], 1.0]], "anchor": _chest, "aim_w": 0.6,
		"offset": Vector3(0, 1.0, -1.0), "inward": 0.2}
