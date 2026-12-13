extends FighterToy
## Wind-up Dino: a chunky clockwork T-rex in glossy green plastic, team-coloured back spikes and a
## gold wind-up key in its side that whirs while it walks.
## Fire = chomping bite (rears back, snaps forward, thrashes). Alt = ROAR (cooldown): a frontal
## shockwave that knocks enemies and props back and staggers fighter toys (cancels their moves,
## breaks raised shields). Tough and slow, with a stompy gait that shakes the camera a little.

const BITE := 1
const ROAR := 2
const BITE_HIT := 0.26
const BITE_LEN := 0.62
const BITE_NEXT := 0.55
const BITE_DAMAGE := 40.0
const ROAR_AT := 0.45
const ROAR_LEN := 1.35
const ROAR_COOLDOWN := 7.5
const ROAR_RADIUS := 11.0

## [t, torso pitch, neck pitch, head pitch, jaw open, arms out, head shake]
const REST_K := [0.0, 0.0, 0.0, 0.0, 0.08, 0.0, 0.0]
const BITE_K := [[0.0, 0.0, 0.0, 0.0, 0.08, 0.0, 0.0], [0.2, 0.16, 0.25, 0.38, 0.95, 0.3, 0.0], [0.27, -0.14, -0.22, -0.4, 0.0, 0.1, 0.0],
	[0.42, -0.1, -0.15, -0.25, 0.05, 0.0, 1.0], [0.62, 0.0, 0.0, 0.0, 0.08, 0.0, 0.0]]
const ROAR_K := [[0.0, 0.0, 0.0, 0.0, 0.08, 0.0, 0.0], [0.38, 0.3, 0.3, 0.45, 0.55, 1.0, 0.0], [0.48, -0.06, -0.12, -0.18, 1.15, 1.0, 1.0],
	[1.05, -0.04, -0.1, -0.12, 1.1, 0.8, 1.0], [1.35, 0.0, 0.0, 0.0, 0.08, 0.0, 0.0]]

var _bite_cd := 0.0
var _roar_cd := 0.0
var _hit_done := true
var _snd_done := true
var _fx_done := true

# rig
var _pelvis: Node3D
var _torso: Node3D
var _neck: Node3D
var _head: Node3D
var _jaw: Node3D
var _key: Node3D
var _tail: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _forearms: Array[Node3D] = []
var _thighs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _mouth_tip: Node3D
var _trail: FighterTrail
var _tail_s: Array[Spring3] = [Spring3.new(2.2, 0.35), Spring3.new(1.8, 0.3), Spring3.new(1.5, 0.28)]
var _head_s := Spring3.new(3.0, 0.4)
var _key_a := 0.0
var _prev_v := Vector3.ZERO


func _init() -> void:
	super._init()
	kind = "dino"
	display_name = "Wind-up Dino"
	body_mass = 0.6
	max_health = 400.0
	fps_anchor = Vector3(0, 5.0, -3.2)
	tps_pivot = Vector3(0, 6.2, 0)
	tps_distance = 9.5
	tps_shoulder = 1.4
	possess_radius = 4.6
	eject_height = 6.4
	walk_speed = 6.2
	run_speed = 8.6
	jump_velocity = 8.8
	step_height = 1.3
	bot_range = 4.4
	anim_size = 7.0
	engine_sound = "clockwork"
	engine_top_speed = 9.0


# --- model ---------------------------------------------------------------------------------

func _build() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.5
	cap.height = 4.8
	col.shape = cap
	col.position = Vector3(0, 2.4, -0.3)
	add_child(col)
	var green := tmat(Color(0.18, 0.56, 0.8), 0.3, "gloss") # toy-rex blue (reads against both team colours)
	var belly := tmat(Color(0.98, 0.86, 0.4), 0.38, "gloss")
	var team := tteam(0.35, "gloss", Color(0.95, 0.55, 0.2))
	var white := tmat(Color(0.98, 0.97, 0.92), 0.25, "gloss", false)
	var dark := tmat(Color(0.07, 0.07, 0.08), 0.3, "gloss", false)
	var mouth := tmat(Color(0.62, 0.16, 0.2), 0.45, "satin", false)
	var gold := tmat(Color(1.0, 0.78, 0.3), 0.25, "metal", false)

	ft_root = FighterToy.pv(model, Vector3.ZERO)
	_pelvis = FighterToy.pv(ft_root, Vector3(0, 2.38, 0.25))
	MeshGen.inst(MeshGen.blob(Vector3(1.95, 1.6, 1.9), 2.4, 0.0, 18), green, Vector3(0, 0.12, 0.2), _pelvis)
	# legs: big drumstick thighs, shins, three-toed feet with white claws
	for side in [-1.0, 1.0]:
		var thigh := FighterToy.pv(_pelvis, Vector3(side * 0.74, -0.05, 0.1))
		MeshGen.sphere(0.62, green, Vector3(side * 0.08, -0.32, 0.0), thigh, 16).scale = Vector3(0.82, 1.1, 1.05)
		MeshGen.capsule(0.36, 1.0, green, Vector3(0, -0.6, 0), thigh)
		var shin := FighterToy.pv(thigh, Vector3(0, -1.05, 0))
		MeshGen.sphere(0.34, green, Vector3.ZERO, shin, 12)
		MeshGen.capsule(0.31, 1.05, green, Vector3(0, -0.5, 0), shin)
		var foot := FighterToy.pv(shin, Vector3(0, -1.0, 0))
		MeshGen.rbox(Vector3(0.66, 0.34, 0.86), 0.15, green, Vector3(0, -0.12, -0.2), foot)
		for k in 3:
			var tx := (k - 1) * 0.22
			MeshGen.capsule(0.13, 0.5, green, Vector3(tx, -0.17, -0.62), foot).rotation.x = PI * 0.5
			var claw := MeshGen.cylinder(0.09, 0.26, white, Vector3(tx, -0.17, -0.95), foot, 0.0, 8)
			claw.rotation.x = -PI * 0.5
		_thighs.append(thigh)
		_shins.append(shin)
		_feet.append(foot)
	# tail: three tapering segments with joints and team spikes
	var parent := _pelvis
	var seg_pos := Vector3(0, 0.3, 0.95)
	var radii := [0.72, 0.46, 0.27, 0.05]
	var lens := [1.45, 1.3, 1.2]
	for i in 3:
		var seg := FighterToy.pv(parent, seg_pos)
		seg.rotation.x = -0.1 if i == 0 else -0.06
		MeshGen.sphere(radii[i], green, Vector3.ZERO, seg, 14)
		var cyl := MeshGen.cylinder(radii[i], lens[i], green, Vector3(0, 0, lens[i] * 0.5), seg, radii[i + 1], 16)
		cyl.rotation.x = PI * 0.5
		for k in 2 - (1 if i == 2 else 0):
			_spike(team, seg, Vector3(0, radii[i] * 0.9 - k * 0.12, 0.3 + k * 0.55), 0.48 - i * 0.12)
		_tail.append(seg)
		parent = seg
		seg_pos = Vector3(0, 0, lens[i])
	MeshGen.sphere(0.07, green, Vector3(0, 0, lens[2]), _tail[2], 8)
	# torso: round body, yellow belly, spikes, side wind-up key, tiny arms
	_torso = FighterToy.pv(_pelvis, Vector3(0, 0.32, -0.25))
	MeshGen.inst(MeshGen.blob(Vector3(1.92, 1.95, 2.6), 2.4, 0.0, 20), green, Vector3(0, 0.22, -0.95), _torso)
	MeshGen.inst(MeshGen.blob(Vector3(1.3, 1.45, 2.1), 2.2, 0.0, 16), belly, Vector3(0, -0.16, -1.2), _torso)
	for k in 3:
		_spike(team, _torso, Vector3(0, 1.12 - k * 0.04, -0.35 - k * 0.6), 0.62 - k * 0.04)
	_key = FighterToy.pv(_torso, Vector3(0.98, 0.3, -0.75))
	var shaft := MeshGen.cylinder(0.11, 0.6, gold, Vector3(0.3, 0, 0), _key, -1.0, 10)
	shaft.rotation.z = PI * 0.5
	# flat butterfly key with a printed caution stripe (spins on the side while it walks)
	for side in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(0.08, 0.5, 0.42), 0.17, gold, Vector3(0.64, side * 0.34, 0), _key)
	Livery.add(_key, "hazard", Vector2(1.34, 0.16), Vector3(0.685, 0, 0), Vector3(0, PI * 0.5, PI * 0.5))
	MeshGen.sphere(0.13, gold, Vector3(0.62, 0, 0), _key, 8)
	for side in [-1.0, 1.0]:
		var arm := FighterToy.pv(_torso, Vector3(side * 0.6, -0.2, -2.05))
		arm.rotation = Vector3(0.7, 0, side * 0.15)
		MeshGen.sphere(0.17, green, Vector3.ZERO, arm, 10)
		MeshGen.capsule(0.15, 0.55, green, Vector3(0, -0.22, 0), arm)
		var fore := FighterToy.pv(arm, Vector3(0, -0.45, 0))
		fore.rotation.x = 0.8
		MeshGen.capsule(0.12, 0.45, green, Vector3(0, -0.18, 0), fore)
		for k in 2:
			var c := MeshGen.cylinder(0.06, 0.2, white, Vector3((k - 0.5) * 0.1, -0.42, -0.03), fore, 0.0, 6)
			c.rotation.x = 0.4
		_arms.append(arm)
		_forearms.append(fore)
	# neck + head: skull, snout, brow ridges, side-front eyes with lids, nostrils, teeth, hinged jaw
	_neck = FighterToy.pv(_torso, Vector3(0, 0.72, -1.95))
	var nk := MeshGen.capsule(0.56, 1.3, green, Vector3(0, 0.22, -0.18), _neck)
	nk.rotation.x = -0.75
	_spike(team, _neck, Vector3(0, 0.75, 0.15), 0.45)
	_head = FighterToy.pv(_neck, Vector3(0, 0.55, -0.45))
	var s := 1.25 # big toy head
	MeshGen.inst(MeshGen.blob(Vector3(1.36, 1.05, 1.6) * s, 2.6, 0.0, 18), green, Vector3(0, 0.32, -0.45) * s, _head)
	MeshGen.inst(MeshGen.blob(Vector3(1.05, 0.62, 1.35) * s, 2.4, 0.0, 16), green, Vector3(0, 0.13, -1.25) * s, _head)
	MeshGen.rbox(Vector3(0.88, 0.06, 1.25) * s, 0.03, mouth, Vector3(0, -0.15, -1.15) * s, _head) # roof of the mouth
	_spike(team, _head, Vector3(0, 0.84, -0.05) * s, 0.42 * s)
	_spike(team, _head, Vector3(0, 0.8, 0.3) * s, 0.32 * s)
	var lids: Array[Node3D] = []
	var irises: Array[Node3D] = []
	var brows: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		# big googly eyes on the top-front corners of the skull
		var eye_root := FighterToy.pv(_head, Vector3(side * 0.42, 0.8, -0.82) * s, Vector3(0, -side * 0.3, 0))
		MeshGen.sphere(0.27 * s, white, Vector3.ZERO, eye_root, 16).scale = Vector3(0.9, 1.0, 0.8)
		var iris := FighterToy.pv(eye_root, Vector3(0, -0.01, -0.18) * s)
		MeshGen.sphere(0.15 * s, eye_material(), Vector3.ZERO, iris, 12).scale = Vector3(1.0, 1.1, 0.5)
		MeshGen.sphere(0.075 * s, dark, Vector3(0, 0, -0.05) * s, iris, 8).scale = Vector3(1.0, 1.1, 0.5)
		irises.append(iris)
		var lid := FighterToy.pv(eye_root, Vector3(0, 0.29, 0.0) * s)
		MeshGen.sphere(0.3 * s, green, Vector3(0, -0.29, 0.03) * s, lid, 14).scale = Vector3(0.95, 1.04, 0.88)
		lids.append(lid)
		var brow := FighterToy.pv(eye_root, Vector3(0, 0.27, -0.1) * s)
		MeshGen.rbox(Vector3(0.46, 0.12, 0.3) * s, 0.06, green, Vector3.ZERO, brow).rotation.z = side * -0.25
		brows.append(brow)
		MeshGen.sphere(0.07 * s, dark, Vector3(side * 0.2, 0.42, -1.88) * s, _head, 8) # nostrils
		# upper teeth along the snout edge
		for k in 5:
			var tooth := MeshGen.cylinder(0.075 * s, 0.22 * s, white, Vector3(side * 0.42, -0.24, -0.78 - k * 0.24) * s, _head, 0.0, 6)
			tooth.rotation.x = PI
	for side in [-1.0, 1.0]:
		var ft := MeshGen.cylinder(0.07 * s, 0.2 * s, white, Vector3(side * 0.16, -0.22, -1.86) * s, _head, 0.0, 6)
		ft.rotation.x = PI
	_jaw = FighterToy.pv(_head, Vector3(0, -0.02, -0.3) * s)
	MeshGen.inst(MeshGen.blob(Vector3(1.0, 0.42, 1.55) * s, 2.4, 0.0, 16), green, Vector3(0, -0.27, -0.85) * s, _jaw)
	MeshGen.inst(MeshGen.blob(Vector3(0.8, 0.12, 1.3) * s, 2.2, 0.0, 12), belly, Vector3(0, -0.45, -0.85) * s, _jaw) # chin
	MeshGen.inst(MeshGen.blob(Vector3(0.6, 0.14, 0.95) * s, 2.0, 0.0, 12), mouth, Vector3(0, -0.07, -0.8) * s, _jaw) # tongue
	for side in [-1.0, 1.0]:
		for k in 4:
			MeshGen.cylinder(0.065 * s, 0.2 * s, white, Vector3(side * 0.36, -0.02, -0.62 - k * 0.24) * s, _jaw, 0.0, 6)
	_mouth_tip = FighterToy.marker(_head, Vector3(0, 0.0, -1.9) * s)

	ft_legs.setup(_pelvis, _thighs, _shins, _feet)
	ft_legs.ankle_height = 0.3
	ft_legs.toe_length = 0.5
	ft_legs.stance_width = 0.12
	ft_legs.knee_out = 0.22
	ft_legs.walk_speed = 3.0
	ft_legs.run_speed = 9.5
	ft_legs.sprint_speed = 12.0
	ft_legs.duty = Vector3(0.64, 0.42, 0.34)
	ft_legs.contact = Vector3(0.8, 1.0, 1.1)
	ft_legs.lift = Vector3(0.22, 0.34, 0.42)
	ft_legs.bob = Vector3(0.05, 0.08, 0.09)
	ft_legs.sway = Vector3(0.09, 0.06, 0.04)
	ft_legs.hip_roll = Vector3(0.09, 0.08, 0.06)
	ft_legs.hip_twist = Vector3(0.12, 0.14, 0.16)
	ft_legs.lean = Vector3(0.02, 0.06, 0.1)
	ft_face.setup(lids, irises, brows, null)
	ft_face.lid_open = 0.12
	ft_face.pupil_range = Vector2(0.06, 0.05)
	ft_face.brow_lift = 0.05
	# rest pose for the editor: mouth a little open
	_jaw.rotation.x = -0.15


## A team-coloured back spike: rounded triangle standing in the YZ plane.
func _spike(mat: Material, parent: Node3D, pos: Vector3, size: float) -> void:
	var tri := PackedVector2Array([Vector2(-0.5, 0.0), Vector2(0.5, 0.0), Vector2(0.08, 0.95), Vector2(-0.06, 0.98)])
	var m := MeshGen.inst(MeshGen.extrude(tri, 0.16, 0.05, "dino_spike"), mat, pos, parent)
	m.scale = Vector3(size, size, 1.0)
	m.rotation.y = PI * 0.5


func _ready() -> void:
	super._ready()
	_trail = FighterTrail.new(Color(1.0, 1.0, 0.95, 0.55))
	add_child(_trail)


# --- gameplay ------------------------------------------------------------------------------

func _speed_scale() -> float:
	if stunned():
		return 0.35
	if act == ROAR:
		return 0.12
	if act == BITE and act_t < 0.32:
		return 0.6
	return 1.0


func _knockback_scale() -> float:
	return 0.3


func _act_len(id: int) -> float:
	return BITE_LEN if id == BITE else ROAR_LEN


func _abilities(delta: float) -> void:
	_bite_cd -= delta
	_roar_cd -= delta
	hud_val = clampf(1.0 - maxf(_roar_cd, 0.0) / ROAR_COOLDOWN, 0.0, 1.0)
	if act == BITE:
		if not _snd_done and act_t >= 0.17:
			_snd_done = true
			Sfx.play_at("whoosh", global_position + Vector3.UP * 3.0, -6.0)
		if not _hit_done and act_t >= BITE_HIT:
			_hit_done = true
			var fwd := input.flat_forward()
			var center := global_position + Vector3.UP * 2.7 + fwd * 2.6
			var hits := melee_arc(center, fwd, 3.6, 0.8, BITE_DAMAGE, 8.0, 3.0, 30.0)
			Sfx.play_at("dino_bite", center, 1.0, 0.1)
			if not hits.is_empty():
				Sfx.play_at("punch", hits[0].global_position + Vector3.UP, -2.0)
			velocity += fwd * 5.0
	elif act == ROAR:
		if not _snd_done and act_t >= 0.3:
			_snd_done = true
			Sfx.play_at("dino_roar", global_position + Vector3.UP * 3.5, 4.0, 0.05, 160.0)
		if not _hit_done and act_t >= ROAR_AT:
			_hit_done = true
			var fwd := input.flat_forward()
			var hits := shockwave(global_position + Vector3.UP * 2.5 + fwd * 1.5, fwd, ROAR_RADIUS, 1.45, 12.0, 22.0, 8.0, 60.0, 0.9)
			for v in hits:
				Fx.impact(v.global_position + Vector3.UP * 1.5, -fwd, true)
	if stunned():
		return
	if input.alt_fire and _roar_cd <= 0.0 and act != ROAR:
		_roar_cd = ROAR_COOLDOWN
		_start(ROAR)
	elif input.fire and _bite_cd <= 0.0 and act != ROAR:
		_bite_cd = BITE_NEXT
		_start(BITE)


func _start(id: int) -> void:
	start_act(id)
	_hit_done = false
	_snd_done = false


func _on_act(_id: int) -> void:
	_fx_done = false


func _hud_unpack(v: float) -> void:
	hud_val = v


func ammo_text() -> String:
	if ft_awake_hint():
		return "%s BITE   %s ROAR" % [ft_key("LMB", "ZR"), ft_key("RMB", "ZL")]
	return "ROAR READY" if hud_val >= 0.999 else "ROAR %d%%" % int(hud_val * 100.0)


## Timed cosmetics on every peer (physics tick, so they fire even at low animation LOD).
func _animate(delta: float) -> void:
	super._animate(delta)
	if not alive:
		return
	if act == ROAR and not _fx_done and act_t >= ROAR_AT:
		_fx_done = true
		var fwd := -global_basis.z
		var mouth := _mouth_tip.global_position if is_inside_tree() else global_position + Vector3.UP * 4.0
		for k in 3:
			var tw := create_tween()
			tw.tween_interval(k * 0.11)
			tw.tween_callback(func() -> void:
				if is_instance_valid(self):
					FighterFx.ring(mouth + fwd * (1.0 + k * 1.5), fwd, 2.5 + k * 1.6, Color(1.0, 0.95, 0.75, 0.55), 0.4, 0.12))
		FighterFx.ring(global_position + Vector3.UP * 0.2, Vector3.UP, ROAR_RADIUS, Color(1.0, 0.92, 0.7, 0.45), 0.5, 0.06)
		FighterFx.dust(global_position + fwd * 3.0, 2.2, 10)
		FighterFx.shake(global_position, 4.5)


# --- animation -----------------------------------------------------------------------------

func _pose(dt: float) -> void:
	if not alive:
		return
	ft_t += dt
	var near := anim_lod == AnimLod.NEAR
	var xf := get_global_transform_interpolated()
	var stun := stunned()
	pose_legs(dt, xf, near)
	var hit := ft_hit.step(Vector3.ZERO, dt)
	var land := ft_land.x
	var br := breath(dt, 0.22 if awake else 0.15, 0.02)
	var k: PackedFloat32Array
	if act == BITE and awake:
		k = FighterToy.sample(BITE_K, act_t)
	elif act == ROAR and awake:
		k = FighterToy.sample(ROAR_K, act_t)
	else:
		k = PackedFloat32Array(REST_K.slice(1))
	var mv_w := ft_legs.moving
	var phase := TAU * ft_legs.phase
	# --- body: heavy rock with the stride, counter-turn to the aim, rear/lunge with the moves
	var pitch := input.aim_pitch if awake else 0.0
	var shake := float(k[5])
	var tremble := sin(ft_t * 60.0) * 0.025 * shake if act == ROAR else 0.0
	var stun_w := sin(ft_t * 8.0) * 0.1 if stun else 0.0
	_torso.rotation = Vector3(k[0] - ft_legs.lean_fwd * 0.5 + br * 0.5 + hit.x * 0.6 - land * 0.04 + (0.0 if awake else -0.06),
		ft_legs.torso_yaw * 0.7 + hit.y * 0.5 + tremble, -ft_legs.lean_side - sin(phase) * 0.05 * mv_w + hit.z * 0.5 + stun_w)
	# --- head: bobs against the steps (lagging spring), follows the aim pitch, shakes when thrashing
	var acc := (velocity - _prev_v) / maxf(dt, 0.001)
	_prev_v = velocity
	var hs := _head_s.step(Vector3(-absf(sin(phase)) * 0.12 * mv_w + clampf(-acc.y * 0.004, -0.2, 0.2), 0.0, 0.0), dt)
	_neck.rotation = Vector3(k[1] + pitch * 0.25 + hs.x * 0.5 + (-0.25 if not awake else 0.0), -ft_legs.torso_yaw * 0.3, 0.0)
	var thrash := 0.0
	if act == BITE and act_t > 0.27:
		thrash = sin(act_t * 46.0) * 0.28 * (1.0 - AnimMath.band(act_t, 0.3, 0.45)) * k[5]
	elif act == ROAR:
		thrash = sin(act_t * 50.0) * 0.06 * k[5]
	_head.rotation = Vector3(k[2] + pitch * 0.35 + hs.x * 0.6 + hit.x * 0.3 + (-0.2 if not awake else 0.0), thrash + hit.y * 0.3, thrash * 0.4 - stun_w)
	_jaw.rotation.x = -maxf(k[3] + (sin(ft_t * 1.3) * 0.04 if awake else 0.0) + (0.1 if stun else 0.0), 0.0) # negative = open
	# --- tail: swings opposite the hips, each segment lagging the one before
	var goal := Vector3(0.05 * mv_w - land * 0.1 + k[0] * -0.4, sin(phase - 0.6) * 0.22 * mv_w - _torso.rotation.y * 0.6, 0.0)
	for i in 3:
		var ts := _tail_s[i].step(goal, dt)
		_tail[i].rotation = Vector3((-0.1 if i == 0 else -0.06) + ts.x * (0.6 + i * 0.2), ts.y * (0.8 + i * 0.3), 0.0)
		goal = ts * 1.1
	# --- arms: tiny flails; spread wide on the roar
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var sw := ft_legs.arm_swing(i) * 0.3 if awake else 0.0
		var out_w := k[4]
		_arms[i].rotation = Vector3(0.7 + sw - out_w * 0.9 + sin(ft_t * 30.0 + i) * 0.15 * out_w, 0.0, side * (0.15 + out_w * 0.7))
		_forearms[i].rotation.x = 0.8 - out_w * 0.5
	# --- wind-up key: whirs with the stride, spins like mad on a roar
	var spin := 0.8 + mv_w * 9.0 + (18.0 if act == ROAR else 0.0) if awake else 0.0
	_key_a += dt * spin
	_key.rotation.x = _key_a
	# --- bite trail (jaw arc) and the face
	if near and act == BITE and act_t > 0.18 and act_t < 0.3:
		_trail.add(_head.global_transform * Vector3(0, 0.0, -1.0), _mouth_tip.global_position)
	_trail.tick(dt)
	if near:
		pose_face(dt, 1.0 if act != 0 else 0.3, Vector2(0.0, pitch * 0.5) if awake else null)


func _on_step(_foot: int, at: Vector3) -> void:
	Sfx.play_at("dino_stomp", at, -6.0, 0.12, 70.0, false)
	FighterFx.dust(at + Vector3.UP * 0.2, 0.8, 4)
	if awake and Vector2(velocity.x, velocity.z).length() > 4.0:
		FighterFx.shake(at, 0.5)


func _on_land() -> void:
	Sfx.play_at("dino_stomp", global_position, -2.0, 0.1, 80.0, false)
	FighterFx.dust(global_position + Vector3.UP * 0.2, 1.6, 8)
	FighterFx.shake(global_position, 1.2)


# --- bots ----------------------------------------------------------------------------------

func bot_combat(bot: Node, out: InputState, target: Pawn, dist: float, aim_err: float, _delta: float) -> void:
	var skill: float = bot.get("skill")
	# roar when it will catch the target (and anyone around it), or to shove a blocker off
	if hud_val >= 0.999 and dist < ROAR_RADIUS * 0.7 and aim_err < 0.6:
		var crowd := 0
		for n in get_tree().get_nodes_in_group("pawns"):
			var p := n as Pawn
			if p and p != self and p.alive and p.participant and p.participant != participant and p.global_position.distance_to(global_position) < ROAR_RADIUS * 0.8:
				crowd += 1
		if crowd >= 2 or target is FighterToy or dist < 6.0 or randf() < skill * 0.3:
			out.alt_fire = true
			out.fire = false
			return
	out.sprint = dist > 10.0
	if dist < 6.2:
		out.fire = aim_err < 0.45 and FighterToy.bot_ready(bot)


# --- death -------------------------------------------------------------------------------------

## The wind-up dino runs down: it chomps and stomps on the spot slower and slower, then keels over
## onto its side, tail flopping; the key springs out.
const DIE_TIP := 1.0


func death_time() -> float:
	return 1.9


func _death_rig() -> Dictionary:
	var d := super._death_rig()
	d.box = Vector3(1.8, 2.8, 3.6)
	d.center = Vector3(0, 1.9, -0.4)
	d.late = true
	d.capsule = false
	d.mass = 1.0
	for i in 3:
		d.limbs.append([_tail[i], Vector3.BACK, 0.7, 1.3, 2.0, 0.3])
	for i in 2:
		d.limbs.append([_arms[i], Vector3.DOWN, 1.4, 0.45, 2.4, 0.25])
	return d


func _death_begin() -> void:
	Sfx.play_at("clockwork", global_position + Vector3.UP * 2.0, -2.0, 0.05, 70.0, false)
	_limp.gravity_w = 0.0


var _die_phase := 0.0
var _die_tipped := false


func _death_pose(dt: float, t: float) -> void:
	var run := 1.0 - AnimMath.smooth01(t / DIE_TIP)
	_die_phase += dt * TAU * 1.4 * run
	var s := sin(_die_phase)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_thighs[i].rotation.x = s * side * 0.35 * run
		_shins[i].rotation.x = maxf(-s * side, 0.0) * 0.5 * run
	_jaw.rotation.x = -absf(sin(_die_phase * 1.5)) * 0.5 * run - (1.0 - run) * 0.35
	_neck.rotation.x = lerpf(_neck.rotation.x, -0.35 * (1.0 - run), 1.0 - exp(-4.0 * dt))
	_key.rotation.x += dt * 8.0 * run
	_limp.gravity_w = 1.0 - run
	if t >= DIE_TIP and not _die_tipped:
		_die_tipped = true
		var right := global_basis.x * (1.0 if randf() < 0.5 else -1.0)
		start_corpse(right * 1.5 + Vector3.UP * 0.6, -global_basis.z * 3.2 * signf(right.dot(global_basis.x)))
		drop_part(_key, Vector3.UP * 7.0 + global_basis.z * 2.0)
		Sfx.play_at("key_pop", global_position + Vector3.UP * 2.5, 0.0, 0.1, 60.0, false)


## First person: which of our own parts the driver sees (see ToyViewmodel).
func vm_spec() -> Dictionary:
	return {"parts": [[_jaw, 0.0], [_arms[0], -1.0], [_arms[1], 1.0]], "anchor": _neck, "aim_w": 0.5,
		"offset": Vector3(0, 0.35, -0.6), "inward": 0.0}
