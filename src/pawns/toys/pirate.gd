extends FighterToy
## Pirate Captain: a stout action figure with a tricorne, eye patch, bushy beard, a team-coloured
## coat, a wooden peg leg and a parrot (team colours) on his shoulder.
## Fire = cork flintlock popgun: hard-hitting corks with a little drop, five per load, then he
## re-corks it (automatic when empty, or Reload). Alt = cutlass slash (close range, batters props).
## Animation: limping peg-leg gait, the pistol arm aims by IK with recoil, a re-corking routine,
## cutlass slash with anticipation and a blade trail, the parrot bobs and flaps at every shot.

const SLASH := 1
const RELOAD := 2
const MV_SHOT := 1
const SHOT_INTERVAL := 0.5
const CORKS := 5
const CORK_DAMAGE := 30.0
const CORK_SPEED := 72.0
const RELOAD_TIME := 1.5
const SLASH_HIT := 0.17
const SLASH_LEN := 0.5
const SLASH_NEXT := 0.58
const SLASH_DAMAGE := 30.0
const SHOULDER := Vector3(0.82, 0.95, 0.0)

var _corks := CORKS
var _shot_cd := 0.0
var _slash_cd := 0.0
var _hit_done := true
var _reloading := false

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
var _tails: Array[Node3D] = []
var _muzzle: Node3D
var _loaded_cork: Node3D
var _hand_cork: Node3D
var _blade_base: Node3D
var _blade_tip: Node3D
var _parrot: Node3D
var _parrot_head: Node3D
var _wings: Array[Node3D] = []
var _feather: Node3D
var _trail: FighterTrail
var _recoil := Spring.new(7.0, 0.35)
var _flap := Spring.new(5.0, 0.15)
var _tail_s := Spring3.new(2.0, 0.3)
var _plume_s := Spring3.new(2.2, 0.25)
var _aim_w := Spring.new(4.0, 0.85)
var _last_shot := 9.0
var _prev_v := Vector3.ZERO


func _init() -> void:
	super._init()
	kind = "pirate"
	display_name = "Pirate Captain"
	body_mass = 0.3
	max_health = 280.0
	fps_anchor = Vector3(0, 5.3, -0.6)
	tps_pivot = Vector3(0, 6.2, 0)
	tps_distance = 8.0
	tps_shoulder = 1.3
	possess_radius = 4.0
	eject_height = 6.8
	walk_speed = 7.6
	run_speed = 10.2
	jump_velocity = 10.0
	step_height = 1.2
	bot_range = 12.0
	anim_size = 6.2


# --- model ---------------------------------------------------------------------------------

func _build() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.0
	cap.height = 6.0
	col.shape = cap
	col.position.y = 3.0
	add_child(col)
	var coat := tteam(0.5, "satin", Color(0.75, 0.15, 0.18))
	var white := tmat(Color(0.97, 0.95, 0.9), 0.55, "satin")
	var skin := tmat(Color(1.0, 0.78, 0.62), 0.5, "satin")
	var brown := tmat(Color(0.42, 0.25, 0.13), 0.6, "satin")
	var dark := tmat(Color(0.1, 0.09, 0.1), 0.45, "satin", false)
	var gold := tmat(Color(1.0, 0.8, 0.32), 0.25, "metal", false)
	var steel := tmat(Color(0.8, 0.83, 0.88), 0.22, "metal", false)

	ft_root = FighterToy.pv(model, Vector3.ZERO)
	_pelvis = FighterToy.pv(ft_root, Vector3(0, 2.5, 0))
	MeshGen.inst(MeshGen.blob(Vector3(1.3, 0.85, 1.0), 2.4, 0.0, 16), brown, Vector3(0, 0.0, 0), _pelvis) # breeches
	MeshGen.inst(MeshGen.lathe(MeshGen.rounded_cyl_profile(0.72, 0.28, 0.1), 20, "pirate_belt"), dark, Vector3(0, 0.3, 0), _pelvis).scale = Vector3(1.0, 1.0, 0.85)
	MeshGen.rbox(Vector3(0.36, 0.3, 0.08), 0.05, gold, Vector3(0, 0.3, -0.62), _pelvis) # buckle
	MeshGen.rbox(Vector3(0.14, 0.12, 0.1), 0.03, dark, Vector3(0, 0.3, -0.66), _pelvis)
	# coat tails (team colour) swing behind
	for side in [-1.0, 1.0]:
		var tail := FighterToy.pv(_pelvis, Vector3(side * 0.36, 0.2, 0.5))
		MeshGen.rbox(Vector3(0.62, 1.5, 0.1), 0.05, coat, Vector3(0, -0.72, 0.02), tail)
		MeshGen.rbox(Vector3(0.64, 0.09, 0.12), 0.03, gold, Vector3(0, -1.45, 0.02), tail)
		_tails.append(tail)
	# legs: left in a cuffed boot, right a wooden peg
	for side in [-1.0, 1.0]:
		var peg: bool = side > 0.0
		var thigh := FighterToy.pv(_pelvis, Vector3(side * 0.34, -0.1, 0))
		MeshGen.capsule(0.33, 1.2, brown, Vector3(0, -0.5, 0), thigh)
		var shin := FighterToy.pv(thigh, Vector3(0, -1.15, 0))
		var foot := FighterToy.pv(shin, Vector3(0, -1.1, 0))
		if peg:
			MeshGen.sphere(0.3, brown, Vector3(0, 0.02, 0), shin, 12) # stump strap
			MeshGen.cylinder(0.24, 1.2, brown, Vector3(0, -0.55, 0), shin, 0.12, 12)
			MeshGen.torus(0.18, 0.27, gold, Vector3(0, -0.15, 0), shin) # iron band
			MeshGen.sphere(0.13, dark, Vector3(0, -0.15, 0), foot, 8) # rubber tip
		else:
			MeshGen.capsule(0.27, 1.15, dark, Vector3(0, -0.55, 0), shin)
			MeshGen.cylinder(0.36, 0.42, dark, Vector3(0, 0.02, 0), shin, 0.32, 14) # folded boot top
			MeshGen.rbox(Vector3(0.5, 0.3, 0.92), 0.13, dark, Vector3(0, -0.1, -0.2), foot)
			MeshGen.rbox(Vector3(0.22, 0.14, 0.05), 0.03, gold, Vector3(0, 0.02, -0.55), foot) # buckle
		_thighs.append(thigh)
		_shins.append(shin)
		_feet.append(foot)
	# torso: big shirt belly, open team coat with gold lapels and buttons, ruffled cravat
	_torso = FighterToy.pv(_pelvis, Vector3(0, 0.3, 0))
	MeshGen.inst(MeshGen.blob(Vector3(1.4, 1.3, 1.15), 2.2, 0.0, 18), white, Vector3(0, 0.35, -0.02), _torso)
	_chest = FighterToy.pv(_torso, Vector3(0, 0.65, 0))
	MeshGen.inst(MeshGen.blob(Vector3(1.62, 1.35, 1.12), 2.6, 0.0, 18), coat, Vector3(0, 0.25, 0.1), _chest)
	MeshGen.inst(MeshGen.blob(Vector3(0.62, 1.2, 0.5), 2.2, 0.0, 14), white, Vector3(0, 0.22, -0.4), _chest) # shirt front
	for side in [-1.0, 1.0]:
		var lapel := MeshGen.rbox(Vector3(0.12, 1.25, 0.08), 0.04, gold, Vector3(side * 0.36, 0.25, -0.49), _chest)
		lapel.rotation.z = side * 0.12
		for k in 3:
			MeshGen.sphere(0.07, gold, Vector3(side * 0.52, 0.55 - k * 0.32, -0.47), _chest, 8)
	for k in 3:
		MeshGen.sphere(0.16 - k * 0.025, white, Vector3(0, 0.78 - k * 0.17, -0.52), _chest, 10).scale = Vector3(1.4, 0.7, 0.8) # cravat
	MeshGen.rbox(Vector3(0.22, 1.5, 0.08), 0.04, dark, Vector3(0.1, 0.2, -0.5), _chest).rotation.z = 0.75 # bandolier
	for k in 3:
		MeshGen.cylinder(0.07, 0.14, skin, Vector3(-0.32 + k * 0.28, 0.48 - k * 0.27, -0.56), _chest, 0.06, 8).rotation.x = PI * 0.5 # spare corks
	# head: big nose, bushy beard, one eye + an eye patch, brows, tricorne with a team plume
	_head = FighterToy.pv(_chest, Vector3(0, 1.05, 0))
	MeshGen.cylinder(0.22, 0.35, skin, Vector3(0, 0.1, 0), _head, -1.0, 10)
	MeshGen.sphere(0.5, skin, Vector3(0, 0.6, 0), _head, 20).scale = Vector3(0.96, 1.0, 0.95)
	MeshGen.inst(MeshGen.blob(Vector3(0.92, 0.78, 0.6), 2.2, 0.0, 16), brown, Vector3(0, 0.3, -0.3), _head) # beard
	MeshGen.sphere(0.13, brown, Vector3(0, 0.05, -0.42), _head, 10).scale = Vector3(1.0, 1.5, 0.8) # beard point
	for side in [-1.0, 1.0]:
		var mo := MeshGen.sphere(0.12, brown, Vector3(side * 0.13, 0.5, -0.47), _head, 10)
		mo.scale = Vector3(1.5, 0.55, 0.6)
		mo.rotation.z = side * -0.3
	MeshGen.sphere(0.13, skin, Vector3(0, 0.62, -0.5), _head, 12) # nose
	var lids: Array[Node3D] = []
	var irises: Array[Node3D] = []
	var brows: Array[Node3D] = []
	# left eye (his left = -X)
	MeshGen.sphere(0.12, white, Vector3(-0.18, 0.76, -0.42), _head, 12).scale = Vector3(1.0, 1.1, 0.5)
	var iris := FighterToy.pv(_head, Vector3(-0.18, 0.75, -0.475))
	MeshGen.sphere(0.07, eye_material(), Vector3.ZERO, iris, 10).scale = Vector3(1.0, 1.1, 0.45)
	MeshGen.sphere(0.035, dark, Vector3(0, 0, -0.03), iris, 6).scale = Vector3(1.0, 1.1, 0.5)
	irises.append(iris)
	var lid := FighterToy.pv(_head, Vector3(-0.18, 0.9, -0.41))
	MeshGen.sphere(0.135, skin, Vector3(0, -0.14, 0.0), lid, 12).scale = Vector3(1.05, 1.05, 0.6)
	lids.append(lid)
	for side in [-1.0, 1.0]:
		var brow := FighterToy.pv(_head, Vector3(side * 0.19, 0.93, -0.46))
		MeshGen.rbox(Vector3(0.26, 0.08, 0.07), 0.03, brown, Vector3.ZERO, brow).rotation.z = side * -0.2
		brows.append(brow)
	# eye patch (his right) + strap
	MeshGen.cylinder(0.13, 0.05, dark, Vector3(0.18, 0.76, -0.45), _head, 0.12, 12).rotation.x = PI * 0.5
	MeshGen.torus(0.49, 0.53, dark, Vector3(0, 0.8, 0.0), _head).rotation = Vector3(0.0, 0.0, -0.35)
	# tricorne: brim disc with three upturned sides, crown, gold edge, skull-free gold badge
	var hat := FighterToy.pv(_head, Vector3(0, 1.0, 0.02))
	MeshGen.cylinder(0.5, 0.42, dark, Vector3(0, 0.12, 0), hat, 0.42, 18) # crown
	MeshGen.cylinder(0.85, 0.06, dark, Vector3(0, -0.05, 0), hat, 0.85, 24) # brim
	for k in 3:
		var a := TAU * float(k) / 3.0 # back, front-right, front-left: the point faces forward
		var side_wall := FighterToy.pv(hat, Vector3(sin(a) * 0.62, 0.0, cos(a) * 0.62), Vector3(0, a, 0))
		var wall := MeshGen.rbox(Vector3(1.05, 0.45, 0.07), 0.04, dark, Vector3(0, 0.2, 0), side_wall)
		wall.rotation.x = 0.35
		MeshGen.rbox(Vector3(1.07, 0.06, 0.09), 0.03, gold, Vector3(0, 0.41, 0.07), side_wall).rotation.x = 0.35
	MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, 0.14, 0.06), 0.05, 0.015, "pirate_badge"), gold, Vector3(0, 0.22, -0.62), hat).rotation.x = 0.35
	_feather = FighterToy.pv(hat, Vector3(0.42, 0.2, 0.25))
	var fe := MeshGen.sphere(0.2, coat, Vector3(0.1, 0.45, 0.2), _feather, 12)
	fe.scale = Vector3(0.45, 2.1, 0.7)
	fe.rotation = Vector3(-0.6, 0, -0.35)
	# arms: coat sleeves with gold cuffs and white ruffles
	for side in [-1.0, 1.0]:
		var ua := FighterToy.pv(_chest, Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z))
		MeshGen.sphere(0.3, coat, Vector3.ZERO, ua, 10)
		MeshGen.capsule(0.24, 1.0, coat, Vector3(0, -0.42, 0), ua)
		var fa := FighterToy.pv(ua, Vector3(0, -0.85, 0))
		MeshGen.capsule(0.22, 0.9, coat, Vector3(0, -0.36, 0), fa)
		MeshGen.cylinder(0.27, 0.22, gold, Vector3(0, -0.66, 0), fa, 0.27, 12) # cuff
		var hand := FighterToy.pv(fa, Vector3(0, -0.8, 0))
		MeshGen.sphere(0.2, white, Vector3(0, 0.06, 0), hand, 10).scale = Vector3(1.2, 0.6, 1.2) # ruffle
		MeshGen.sphere(0.18, skin, Vector3(0, -0.1, 0), hand, 10).scale = Vector3(0.9, 1.1, 1.0)
		_uarms.append(ua)
		_farms.append(fa)
		_hands.append(hand)
	# cork flintlock in the right hand (barrel along the hand's -Z)
	var gun := FighterToy.pv(_hands[1], Vector3(0, -0.12, 0))
	MeshGen.rbox(Vector3(0.16, 0.42, 0.2), 0.07, brown, Vector3(0, -0.12, 0.12), gun).rotation.x = 0.45 # grip
	MeshGen.sphere(0.13, gold, Vector3(0, -0.3, 0.22), gun, 8) # pommel
	MeshGen.rbox(Vector3(0.18, 0.2, 0.55), 0.07, brown, Vector3(0, 0.06, -0.15), gun) # stock
	var barrel := MeshGen.cylinder(0.1, 1.0, steel, Vector3(0, 0.12, -0.72), gun, 0.12, 12)
	barrel.rotation.x = -PI * 0.5
	MeshGen.torus(0.09, 0.15, gold, Vector3(0, 0.12, -1.2), gun).rotation.x = PI * 0.5
	MeshGen.rbox(Vector3(0.06, 0.16, 0.1), 0.02, gold, Vector3(0, 0.22, -0.05), gun).rotation.x = -0.5 # hammer
	_loaded_cork = FighterToy.pv(gun, Vector3(0, 0.12, -1.24))
	MeshGen.cylinder(0.09, 0.14, skin, Vector3.ZERO, _loaded_cork, 0.08, 8).rotation.x = -PI * 0.5
	_muzzle = FighterToy.marker(gun, Vector3(0, 0.12, -1.35))
	# cutlass in the left hand
	var sword := FighterToy.pv(_hands[0], Vector3(0, -0.14, 0))
	MeshGen.cylinder(0.08, 0.4, dark, Vector3(0, 0, 0.05), sword, -1.0, 8).rotation.x = PI * 0.5
	MeshGen.torus(0.14, 0.26, gold, Vector3(0, 0.0, -0.17), sword).rotation.x = PI * 0.5 # basket guard
	var curve := PackedVector2Array()
	for k in 9:
		var u := float(k) / 8.0
		curve.append(Vector2(0.05 + u * u * 0.32, -0.2 - u * 2.2))
	for k in 9:
		var u := 1.0 - float(k) / 8.0
		curve.append(Vector2(0.05 + u * u * 0.32 - 0.24 * (1.0 - u * 0.7), -0.2 - u * 2.2))
	var blade := MeshGen.inst(MeshGen.extrude(curve, 0.05, 0.015, "cutlass"), steel, Vector3(0, 0, -0.2), sword)
	blade.rotation = Vector3(PI * 0.5, 0, 0)
	_blade_base = FighterToy.marker(sword, Vector3(0, 0, -0.6))
	_blade_tip = FighterToy.marker(sword, Vector3(0.35, 0, -2.55))
	_hand_cork = FighterToy.pv(_hands[0], Vector3(0, -0.25, -0.12))
	MeshGen.cylinder(0.09, 0.14, skin, Vector3.ZERO, _hand_cork, 0.08, 8)
	_hand_cork.visible = false
	# the parrot (team colours) on the left shoulder
	_parrot = FighterToy.pv(_chest, Vector3(-0.85, 1.25, 0.05))
	MeshGen.sphere(0.24, coat, Vector3(0, 0.22, 0), _parrot, 12).scale = Vector3(0.85, 1.2, 0.9)
	MeshGen.sphere(0.13, coat, Vector3(0, -0.02, 0.3), _parrot, 8).scale = Vector3(0.5, 0.4, 2.2) # tail
	MeshGen.cylinder(0.03, 0.1, gold, Vector3(0.06, -0.04, -0.02), _parrot, -1.0, 6) # feet
	MeshGen.cylinder(0.03, 0.1, gold, Vector3(-0.06, -0.04, -0.02), _parrot, -1.0, 6)
	_parrot_head = FighterToy.pv(_parrot, Vector3(0, 0.52, -0.05))
	MeshGen.sphere(0.16, coat, Vector3.ZERO, _parrot_head, 10)
	var beak := MeshGen.cylinder(0.08, 0.2, gold, Vector3(0, -0.03, -0.2), _parrot_head, 0.0, 8)
	beak.rotation.x = -PI * 0.5 - 0.5
	for side in [-1.0, 1.0]:
		MeshGen.sphere(0.05, white, Vector3(side * 0.12, 0.04, -0.07), _parrot_head, 6)
		MeshGen.sphere(0.025, dark, Vector3(side * 0.15, 0.04, -0.09), _parrot_head, 6)
		var wing := FighterToy.pv(_parrot, Vector3(side * 0.2, 0.32, 0.02))
		MeshGen.sphere(0.16, coat, Vector3(side * 0.03, -0.12, 0.06), wing, 10).scale = Vector3(0.35, 1.1, 0.9)
		_wings.append(wing)

	ft_legs.setup(_pelvis, _thighs, _shins, _feet)
	ft_legs.ankle_height = 0.25
	ft_legs.toe_length = 0.32
	ft_legs.stance_width = 0.1
	ft_legs.knee_out = 0.1
	ft_legs.walk_speed = 3.4
	ft_legs.run_speed = 10.5
	ft_legs.sprint_speed = 13.0
	ft_legs.bob = Vector3(0.05, 0.08, 0.09)
	ft_legs.hip_roll = Vector3(0.1, 0.09, 0.07)
	ft_legs.sway = Vector3(0.08, 0.04, 0.03)
	ft_face.setup(lids, irises, brows, null)
	ft_face.lid_open = 0.1
	ft_face.pupil_range = Vector2(0.05, 0.035)
	ft_face.brow_lift = 0.05
	# rest pose for the editor: pistol raised, cutlass down
	_uarms[1].rotation = Vector3(-0.9, 0, 0.1)
	_farms[1].rotation.x = -0.5
	_uarms[0].rotation = Vector3(0.1, 0, -0.15)


func _ready() -> void:
	super._ready()
	_trail = FighterTrail.new(Color(0.95, 0.97, 1.0, 0.6))
	add_child(_trail)


# --- gameplay ------------------------------------------------------------------------------

func _speed_scale() -> float:
	if stunned():
		return 0.35
	return 0.8 if act == RELOAD else 1.0


func _knockback_scale() -> float:
	return 0.5


func _act_len(id: int) -> float:
	return SLASH_LEN if id == SLASH else RELOAD_TIME


func _mv_len(_id: int) -> float:
	return 0.25


func _abilities(delta: float) -> void:
	_shot_cd -= delta
	_slash_cd -= delta
	if act == RELOAD and act_t >= RELOAD_TIME - 0.05 and _reloading:
		_reloading = false
		_corks = CORKS
	elif act != RELOAD and _reloading:
		_reloading = false # interrupted (stagger, slash): no corks gained
	hud_val = float(_corks) + (10.0 if _reloading else 0.0)
	if act == SLASH and not _hit_done and act_t >= SLASH_HIT:
		_hit_done = true
		var fwd := input.flat_forward()
		var hits := melee_arc(global_position + Vector3.UP * 2.8 + fwd * 0.8, fwd, 4.8, 1.1, SLASH_DAMAGE, 10.0, 3.0, 26.0, 0.0, input.flat_right() * 0.4)
		if not hits.is_empty():
			Sfx.play_at("sword_hit", hits[0].global_position + Vector3.UP * 1.5, 0.0, 0.1)
	if stunned():
		return
	if (input.reload or (input.fire and _corks <= 0)) and _corks < CORKS and act != RELOAD and act != SLASH:
		start_act(RELOAD)
		_reloading = true
		Sfx.play_at("throw", global_position + Vector3.UP * 3.5, -6.0)
		return
	if input.alt_fire and _slash_cd <= 0.0:
		# a cutlass slash interrupts a re-cork (that load is lost)
		_slash_cd = SLASH_NEXT
		start_act(SLASH)
		_hit_done = false
		Sfx.play_at("sword_swing", global_position + Vector3.UP * 3.0, -2.0, 0.1)
	elif input.fire and _shot_cd <= 0.0 and _corks > 0 and act != RELOAD:
		_shot_cd = SHOT_INTERVAL
		_corks -= 1
		_fire_cork()


func _fire_cork() -> void:
	if Game.match_node == null:
		return
	var from := _gun_origin()
	var dir := (aim_target() - from).normalized()
	var p := Projectile.new()
	p.visual_kind = "cork"
	p.setup(from, dir * CORK_SPEED, self)
	p.gravity_scale = 0.2
	p.damage = CORK_DAMAGE
	p.knockback = 18.0
	p.lifetime = 2.2
	p.fx_scale = 0.4
	var vis := ProjectileVisuals.make("cork")
	p.add_child(vis)
	p.visual = vis
	Game.match_node.add_projectile(p)
	start_mv(MV_SHOT)
	Sfx.weapon("pirate_flintlock", from, self)


## Where corks leave the popgun: the posed muzzle when aiming, else the body-relative spot.
func _gun_origin() -> Vector3:
	if _aim_w.x > 0.8 and act != SLASH and anim_lod == AnimLod.NEAR:
		return _muzzle.global_position
	var b := Basis.from_euler(Vector3(input.aim_pitch, input.aim_yaw, 0.0))
	return global_position + Vector3.UP * 4.1 + b * Vector3(0.55, 0.0, -2.2)


func _on_mv(_id: int) -> void:
	_last_shot = 0.0
	_recoil.kick(-12.0)
	_flap.kick(14.0)
	if is_inside_tree() and _muzzle:
		FighterFx.puff(_muzzle.global_position, 0.35, 0.9, 4)
		FighterFx.flash(_muzzle.global_position, Color(1.0, 0.92, 0.7), 0.35, false)


func _hud_unpack(v: float) -> void:
	hud_val = v
	_reloading = v >= 10.0
	_corks = int(fmod(v, 10.0) + 0.01)


func ammo_text() -> String:
	if ft_awake_hint():
		return "%s CORK PISTOL   %s CUTLASS   %s RE-CORK" % [ft_key("LMB", "ZR"), ft_key("RMB", "ZL"), ft_key("R", "X")]
	if _reloading:
		return "RE-CORKING..."
	return "CORKS %d / %d" % [_corks, CORKS]


func _hit_react(amount: float, dir: Vector3) -> void:
	super._hit_react(amount, dir)
	_flap.kick(10.0)


# --- animation -----------------------------------------------------------------------------

func _pose(dt: float) -> void:
	if not alive:
		return
	ft_t += dt
	_last_shot += dt
	var near := anim_lod == AnimLod.NEAR
	var xf := get_global_transform_interpolated()
	var stun := stunned()
	pose_legs(dt, xf, near)
	var hit := ft_hit.step(Vector3.ZERO, dt)
	var land := ft_land.x
	var br := breath(dt, 0.3 if awake else 0.18, 0.016)
	var rec := _recoil.step(0.0, dt)
	var flap := _flap.step(0.0, dt)
	var mv_w := ft_legs.moving
	var phase := TAU * ft_legs.phase
	var pitch := input.aim_pitch if awake else 0.0
	var slashing := act == SLASH and awake
	var reloading := act == RELOAD and awake
	var aiming := awake and not slashing and not reloading and (input.fire or _last_shot < 1.2)
	var aim := clampf(_aim_w.step(1.0 if aiming else 0.0, dt), 0.0, 1.1)
	# peg-leg limp: the body dips and rolls toward the peg (right leg) while it is planted
	var limp := maxf(0.0, -cos(phase)) * mv_w
	ft_legs.extra_offset = Vector3(0.0, -limp * 0.12, 0.0)
	var stun_w := sin(ft_t * 9.0) * 0.12 if stun else 0.0
	# slash keys: [t, twist, wrist angle (- left), height, radius, blade yaw, blade pitch]
	var sk := PackedFloat32Array([0.0, -0.4, -0.6, 2.2, 0.0, 0.0])
	if slashing:
		sk = FighterToy.sample([[0.0, 0.0, -0.6, -0.8, 1.0, -0.3, -0.3], [0.13, -0.55, -1.8, 0.75, 1.0, -2.4, 0.5],
			[0.19, 0.0, -0.3, 0.3, 1.55, -0.3, 0.0], [0.26, 0.55, 0.95, 0.0, 1.25, 1.7, -0.2],
			[0.5, 0.0, -0.6, -0.8, 1.0, -0.3, -0.3]], act_t)
	_torso.rotation = Vector3(-ft_legs.lean_fwd * 0.5 + br + hit.x * 0.5 - land * 0.05 + (0.1 if not awake else 0.0),
		ft_legs.torso_yaw * 0.6 + (sk[0] * 0.4 if slashing else 0.0) + hit.y * 0.5, -ft_legs.lean_side + limp * 0.07 + hit.z * 0.5 + stun_w)
	_chest.rotation = Vector3(pitch * 0.15 - ft_legs.lean_fwd * 0.3 + hit.x * 0.4 + rec * 0.01,
		ft_legs.torso_yaw * 0.4 + (sk[0] * 0.6 if slashing else 0.0) - aim * 0.15, hit.z * 0.4)
	var chest_m := ft_mxf(_chest)
	_head.rotation = Vector3(pitch * 0.4 + hit.x * 0.3 + (-0.35 if not awake else 0.0),
		-(_chest.rotation.y + _torso.rotation.y) * 0.75, -stun_w * 1.3 + sin(ft_t * 0.9) * 0.05 * (1.0 - mv_w))
	# --- right arm: aims the popgun by IK (recoil kicks it up and back), else holds it low
	var aim_dir := Basis.from_euler(Vector3(pitch, 0.0, 0.0)) * Vector3.FORWARD
	var sh := chest_m * Vector3(SHOULDER.x, SHOULDER.y, SHOULDER.z)
	var aim_wr := sh + aim_dir * 1.45 + Vector3(-0.25, -0.1, 0.0) + Vector3(0.0, -rec * 0.012, rec * 0.02)
	var low_wr := chest_m * Vector3(1.0, -0.35, -0.6)
	if not awake:
		low_wr = chest_m * Vector3(1.0, -1.1, -0.2)
	var wr := low_wr.lerp(aim_wr, clampf(aim, 0.0, 1.0))
	var gdir := (Vector3(0.1, 0.1, -1.0).normalized() if awake else Vector3(0.1, -1.0, -0.3).normalized()).slerp(aim_dir, clampf(aim, 0.0, 1.0))
	gdir = (Basis(Vector3.RIGHT, -rec * 0.035) * gdir).normalized()
	if reloading:
		# barrel tipped up for the re-cork
		var rk := AnimMath.band(act_t, 0.0, 0.2) * (1.0 - AnimMath.band(act_t, RELOAD_TIME - 0.25, RELOAD_TIME))
		wr = wr.lerp(chest_m * Vector3(0.45, 0.1, -0.85), rk)
		gdir = gdir.slerp(chest_m.basis * Vector3(-0.3, 0.75, -0.6).normalized(), rk)
	reach(_uarms[1], _farms[1], _hands[1], chest_m, wr, FighterToy.aim_b(gdir, Vector3.UP), chest_m.basis * Vector3(1.0, -0.6, 0.4))
	# --- left arm: cutlass (idle low, slash keys), or pushing a new cork into the muzzle
	var lw: Vector3
	var bdir: Vector3
	if slashing:
		lw = chest_m * FighterToy.cyl(Vector3(-0.3, 0.6, 0.0), sk[1], sk[2], sk[3])
		bdir = chest_m.basis * FighterToy.yp(sk[4], sk[5])
	else:
		var sw := ft_legs.arm_swing(0) * 0.3 * mv_w
		lw = chest_m * Vector3(-1.05, -0.5 + absf(sw) * 0.2, -0.35 - sw)
		bdir = chest_m.basis * Vector3(-0.15, -0.55, -1.0).normalized()
		if not awake:
			lw = chest_m * Vector3(-1.05, -1.05, 0.0)
			bdir = Vector3(0.0, -1.0, -0.2).normalized()
	_hand_cork.visible = false
	_loaded_cork.visible = _corks > 0 or (reloading and act_t > 0.95)
	if reloading:
		# fetch a cork from the bandolier, push it into the muzzle, ram it home twice
		var muzzle_m := global_transform.affine_inverse() * _muzzle.global_position if is_inside_tree() else chest_m * Vector3(0.3, 0.9, -1.2)
		var pouch := chest_m * Vector3(-0.2, 0.3, -0.75)
		var k := act_t
		var tgt := lw
		if k < 0.35:
			tgt = lw.lerp(pouch, AnimMath.smooth01(k / 0.35))
		elif k < 0.7:
			tgt = pouch.lerp(muzzle_m + Vector3(0, 0.35, 0), AnimMath.smooth01((k - 0.35) / 0.35))
		elif k < 1.2:
			tgt = muzzle_m + Vector3(0, 0.25 + absf(sin((k - 0.7) * TAU * 2.0)) * 0.2, 0)
		else:
			tgt = muzzle_m.lerp(lw, AnimMath.smooth01((k - 1.2) / 0.3))
		lw = tgt
		bdir = chest_m.basis * Vector3(-0.6, 0.2, 0.7).normalized() # cutlass held out of the way
		_hand_cork.visible = k > 0.3 and k < 0.95
	reach(_uarms[0], _farms[0], _hands[0], chest_m, lw, FighterToy.aim_b(bdir, chest_m.basis * Vector3(-1, 0, 0)), chest_m.basis * Vector3(-1.0, -0.6, 0.4))
	# --- coat tails, hat feather, parrot
	var acc := (velocity - _prev_v) / maxf(dt, 0.001)
	_prev_v = velocity
	var lv := global_basis.inverse() * velocity
	var la := global_basis.inverse() * acc
	var ts := _tail_s.step(Vector3(clampf(-lv.z * 0.04, -0.2, 0.6) + clampf(la.z * 0.004, -0.3, 0.3), 0.0, clampf(-la.x * 0.003, -0.3, 0.3)), dt)
	for i in 2:
		var leg_a := _thighs[i].rotation.x
		_tails[i].rotation = Vector3(-ts.x - maxf(-leg_a, 0.0) * 0.6 - 0.05, 0.0, ts.z)
	var ps := _plume_s.step(Vector3(clampf(la.z * 0.004, -0.4, 0.4) + hit.x * 0.3, 0.0, clampf(-la.x * 0.004, -0.4, 0.4)), dt)
	_feather.rotation = Vector3(ps.x, 0.0, ps.z)
	_parrot.rotation = Vector3(clampf(la.z * 0.002, -0.3, 0.3) - hit.x * 0.3, 0.0, -limp * 0.08 + hit.z * 0.4)
	_parrot_head.rotation = Vector3(sin(ft_t * 3.1) * 0.15 + absf(sin(phase)) * 0.2 * mv_w, sin(ft_t * 1.3) * 0.6 if awake else 0.0, 0.0)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_wings[i].rotation = Vector3(0.0, 0.0, side * clampf(absf(flap) * 0.12 + sin(ft_t * 40.0) * clampf(absf(flap) * 0.04, 0.0, 0.5), 0.0, 1.4))
	# --- cutlass trail and the face
	if near and slashing and act_t > 0.13 and act_t < 0.27:
		_trail.add(_blade_base.global_position, _blade_tip.global_position)
	_trail.tick(dt)
	if near:
		pose_face(dt, 1.0 if (aiming or slashing) else 0.3, Vector2(0.0, pitch * 0.5) if awake and aiming else null)


func _on_step(foot: int, at: Vector3) -> void:
	# the peg knocks on the floor
	Sfx.play_at("hit" if foot == 1 else "step", at, -12.0 if foot == 1 else -10.0, 0.15, 45.0, false)


# --- bots ----------------------------------------------------------------------------------

func bot_combat(bot: Node, out: InputState, target: Pawn, dist: float, aim_err: float, _delta: float) -> void:
	var skill: float = bot.get("skill")
	# close: cutlass; mid: corks; empty and safe: re-cork
	if dist < 5.2:
		out.fire = false
		out.alt_fire = aim_err < 0.5 and FighterToy.bot_ready(bot)
		return
	if _corks <= 0 and not _reloading:
		out.reload = true
		return
	out.fire = out.fire and aim_err < lerpf(0.1, 0.05, skill) * 1.5
	if dist < 7.0 and not (target is FighterToy and FighterToy.is_ranged(target)):
		out.move = Vector2(out.move.x, -0.6) # keep the melee brutes at pistol range


# --- death -------------------------------------------------------------------------------------

## The captain staggers back and goes down; the hat flies off, cutlass and flintlock clatter away
## and the parrot bails out.
func death_time() -> float:
	return 1.4


func _death_rig() -> Dictionary:
	var d := super._death_rig()
	d.ang = (d.ang as Vector3) * 0.8
	for i in 2:
		d.limbs.append([_thighs[i], Vector3.DOWN, 1.1, 1.15, 2.4, 0.3])
		d.limbs.append([_shins[i], Vector3.DOWN, 1.5, 1.1, 2.8, 0.32, 1.0])
		d.limbs.append([_uarms[i], Vector3.DOWN, 1.8, 0.85, 2.2, 0.28])
		d.limbs.append([_farms[i], Vector3.DOWN, 1.5, 0.8, 2.6, 0.3, -1.0])
	d.limbs.append([_head, Vector3.UP, 0.7, 1.0, 2.0, 0.3])
	var side := global_basis.x
	d.drops = [[_feather.get_parent(), Vector3.UP * 9.0 - global_basis.z * 2.0],
		[_muzzle.get_parent(), side * 3.5 + Vector3.UP * 4.0],
		[_blade_base.get_parent(), -side * 3.5 + Vector3.UP * 4.0],
		[_parrot, Vector3.UP * 11.0 - side * 2.0]]
	return d


## First person: which of our own parts the driver sees (see ToyViewmodel).
func vm_spec() -> Dictionary:
	return {"parts": [[_farms[0], -1.0], [_farms[1], 1.0]], "anchor": _chest, "aim_w": 0.8,
		"offset": Vector3(0, 0.6, -1.4), "inward": 0.0}
