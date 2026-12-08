extends FighterToy
## Knight action figure: plate armour, team tabard and kite shield, a long sword.
## Fire = three-hit sword combo (forehand, backhand, overhead chop): wide arcs that also bat light
## props around. Alt (hold) = raise the shield: frontal hits are mostly absorbed (drains the guard
## meter; empty = guard broken, staggered), walks at half speed. Heavy: barely knocked back.
## Animation: marching biped gait with armour clank, swing keyframes (anticipation, strike, follow-
## through) with a blade trail, shield recoil on blocks, visor that slams shut when fighting and
## lifts when calm, blinking eyes and a twitching moustache, springy plume and tabard flaps.

const A1 := 1                 ## forehand (right -> left)
const A2 := 2                 ## backhand (left -> right)
const A3 := 3                 ## overhead chop
const MV_BLOCKHIT := 1        ## a hit landed on the shield (recoil + sparks on every peer)
const ST_BLOCK := 1

const HIT_T := [0.0, 0.19, 0.185, 0.3]           ## strike frame per swing
const CHAIN_T := [0.0, 0.33, 0.33, 0.56]         ## next swing may start from here
const LEN := [0.0, 0.46, 0.46, 0.7]
const DAMAGE := [0.0, 26.0, 26.0, 42.0]
const REACH := 5.4
const GUARD_MAX := 100.0
const GUARD_REGEN := 16.0
const GUARD_REGEN_BLOCK := 4.0
const GUARD_RECOVER := 45.0
const GUARD_COST := 0.65                         ## guard lost per point of absorbed damage
const BLOCK_TAKE := 0.2                          ## fraction of a frontal hit that still hurts
const BLOCK_ARC := 1.35                          ## radians either side of facing
const VISOR_UP := 1.55

## swing keys: [t, wrist angle (+ right), height, radius, blade yaw, blade pitch, blade roll, torso yaw, torso pitch]
const GUARD_K := [0.0, 0.55, -0.85, 1.0, 0.12, 0.6, 0.7, 0.0, 0.0]
const KEYS := {
	1: [[0.13, 1.9, 0.25, 1.35, 2.5, 0.3, 0.0, 0.55, 0.02], [0.205, 0.25, -0.05, 1.5, 0.15, 0.0, 0.0, 0.0, -0.05],
		[0.27, -0.95, -0.3, 1.0, -1.9, -0.2, 0.0, -0.6, -0.12]],
	2: [[0.12, -1.0, 0.35, 0.8, -2.3, 0.4, 3.14, -0.5, 0.02], [0.19, -0.15, 0.0, 1.5, -0.12, 0.0, 3.14, 0.0, -0.05],
		[0.255, 1.35, -0.35, 1.15, 2.0, -0.2, 3.14, 0.6, -0.12]],
	3: [[0.22, 0.3, 1.15, 0.35, 0.0, 2.4, 1.57, 0.2, 0.3], [0.3, 0.1, 0.15, 1.55, 0.0, -0.15, 1.57, 0.0, -0.2],
		[0.37, 0.05, -0.75, 1.35, 0.0, -0.95, 1.57, -0.05, -0.42]],
}

var _guard := GUARD_MAX
var _guard_broken := false
var _hit_done := true
var _whoosh_done := true
var _combo_idle := 9.0
var _last_swing := 0
var _blocked := false
var _bot_block_t := 0.0
var _bot_guard_t := 0.0

# rig
var _pelvis: Node3D
var _torso: Node3D
var _chest: Node3D
var _head: Node3D
var _visor: Node3D
var _crest: Node3D
var _flaps: Array[Node3D] = []
var _thighs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _uarms: Array[Node3D] = []
var _farms: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _blade_base: Node3D
var _blade_tip: Node3D
var _shield_face: Node3D
var _trail: FighterTrail
# animation state
var _block_w := Spring.new(4.0, 0.8)
var _visor_s := Spring.new(3.2, 0.38, VISOR_UP)
var _recoil := Spring.new(6.0, 0.35)
var _crest_s := Spring3.new(2.2, 0.25)
var _swing_from := []                     ## pose the current swing started from
var _last_act_seen := 0
var _fight_t := 9.0
var _prev_v := Vector3.ZERO


func _init() -> void:
	super._init()
	kind = "knight"
	display_name = "Knight"
	body_mass = 0.35
	max_health = 340.0
	fps_anchor = Vector3(0, 5.3, -0.7)
	tps_pivot = Vector3(0, 6.3, 0)
	tps_distance = 8.2
	tps_shoulder = 1.3
	possess_radius = 4.2
	eject_height = 7.0
	walk_speed = 7.2
	run_speed = 9.8
	jump_velocity = 10.0
	step_height = 1.2
	bot_range = 3.9
	anim_size = 6.4
	ram_damage_scale = 0.0


# --- model ---------------------------------------------------------------------------------

func _build() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.95
	cap.height = 6.2
	col.shape = cap
	col.position.y = 3.1
	add_child(col)
	var steel := tmat(Color(0.76, 0.79, 0.85), 0.28, "metal")
	var mail := tmat(Color(0.38, 0.4, 0.45), 0.5, "satin")
	var gold := tmat(Color(1.0, 0.78, 0.3), 0.25, "metal", false)
	var team := tteam(0.45, "satin", Color(0.7, 0.72, 0.78))
	var leather := tmat(Color(0.47, 0.28, 0.15), 0.6, "satin", false)
	var skin := tmat(Color(1.0, 0.8, 0.66), 0.5, "satin")
	var white := tmat(Color(0.97, 0.97, 0.98), 0.2, "gloss", false)
	var dark := tmat(Color(0.08, 0.07, 0.08), 0.3, "gloss", false)

	ft_root = FighterToy.pv(model, Vector3.ZERO)
	_pelvis = FighterToy.pv(ft_root, Vector3(0, 2.6, 0))
	MeshGen.sphere(0.6, mail, Vector3(0, 0.05, 0), _pelvis, 16).scale = Vector3(1.05, 0.7, 0.85)
	# plate skirt (faulds) + belt with a gold buckle and a pouch
	var skirt := MeshGen.lathe(PackedVector2Array([Vector2(0.0, 0.3), Vector2(0.62, 0.3), Vector2(0.66, 0.2), Vector2(0.7, 0.02),
		Vector2(0.74, -0.02), Vector2(0.78, -0.2), Vector2(0.82, -0.26), Vector2(0.0, -0.26)]), 24, "kn_skirt")
	MeshGen.inst(skirt, steel, Vector3(0, 0.0, 0), _pelvis).scale = Vector3(1.0, 1.0, 0.82)
	MeshGen.rbox(Vector3(1.4, 0.2, 1.1), 0.08, leather, Vector3(0, 0.3, 0), _pelvis)
	MeshGen.rbox(Vector3(0.3, 0.26, 0.08), 0.05, gold, Vector3(0, 0.3, -0.56), _pelvis)
	MeshGen.rbox(Vector3(0.12, 0.12, 0.1), 0.03, leather, Vector3(0, 0.3, -0.6), _pelvis)
	MeshGen.rbox(Vector3(0.32, 0.4, 0.22), 0.08, leather, Vector3(0.66, 0.08, 0.18), _pelvis).rotation.y = 0.5
	# tabard flaps (team colour), swing with the legs
	for z in [-1.0, 1.0]:
		var flap := FighterToy.pv(_pelvis, Vector3(0, 0.22, z * 0.6))
		MeshGen.rbox(Vector3(0.72, 1.25, 0.07), 0.05, team, Vector3(0, -0.6, z * 0.04), flap)
		MeshGen.rbox(Vector3(0.74, 0.07, 0.09), 0.03, gold, Vector3(0, -1.2, z * 0.04), flap) # gold hem
		_flaps.append(flap)
	# legs: cuisse, knee cop with a fan, greave, sabaton with lames
	for side in [-1.0, 1.0]:
		var thigh := FighterToy.pv(_pelvis, Vector3(side * 0.36, -0.1, 0))
		MeshGen.capsule(0.34, 1.3, steel, Vector3(0, -0.55, 0), thigh)
		var shin := FighterToy.pv(thigh, Vector3(0, -1.2, 0))
		MeshGen.sphere(0.33, steel, Vector3(0, 0.02, -0.05), shin, 14).scale = Vector3(1.0, 0.95, 1.1)
		var fan := MeshGen.cylinder(0.24, 0.06, gold, Vector3(side * 0.17, 0.02, -0.14), shin, 0.24, 12)
		fan.rotation.z = PI * 0.5
		MeshGen.capsule(0.3, 1.2, steel, Vector3(0, -0.56, 0), shin)
		var foot := FighterToy.pv(shin, Vector3(0, -1.15, 0))
		MeshGen.rbox(Vector3(0.58, 0.32, 1.02), 0.14, steel, Vector3(0, -0.1, -0.2), foot)
		for k in 3:
			MeshGen.rbox(Vector3(0.54, 0.05, 0.08), 0.02, gold, Vector3(0, 0.03 - k * 0.03, -0.3 - k * 0.2), foot)
		MeshGen.rbox(Vector3(0.54, 0.08, 1.0), 0.03, leather, Vector3(0, -0.24, -0.2), foot)
		_thighs.append(thigh)
		_shins.append(shin)
		_feet.append(foot)
	# torso: chain-mail waist, then the chest: breastplate, team surcoat panel with a gold star
	_torso = FighterToy.pv(_pelvis, Vector3(0, 0.28, 0))
	MeshGen.capsule(0.62, 1.25, mail, Vector3(0, 0.3, 0), _torso).scale = Vector3(1.0, 1.0, 0.82)
	_chest = FighterToy.pv(_torso, Vector3(0, 0.62, 0))
	MeshGen.inst(MeshGen.blob(Vector3(1.66, 1.42, 1.12), 2.6, 0.0, 20), steel, Vector3(0, 0.45, 0), _chest)
	MeshGen.inst(MeshGen.blob(Vector3(1.08, 1.32, 0.34), 2.4, 0.0, 16), team, Vector3(0, 0.38, -0.42), _chest)
	var star := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, 0.3, 0.13), 0.1, 0.03, "kn_star"), gold, Vector3(0, 0.5, -0.6), _chest)
	star.rotation.z = 0.0
	MeshGen.rbox(Vector3(0.09, 0.9, 0.06), 0.03, gold, Vector3(0, 0.3, 0.55), _chest) # backplate ridge
	MeshGen.inst(MeshGen.lathe(MeshGen.rounded_cyl_profile(0.5, 0.26, 0.08), 20, "kn_gorget"), steel, Vector3(0, 1.12, 0), _chest)
	for side in [-1.0, 1.0]:
		for k in 3: # rivets on the breastplate
			MeshGen.sphere(0.05, gold, Vector3(side * 0.66, 0.15 + k * 0.32, -0.36), _chest, 6)
	# head (heroic action-figure scale): face with big eyes, lids, brows, nose, handlebar moustache
	var s := 1.2
	_head = FighterToy.pv(_chest, Vector3(0, 1.08, 0))
	MeshGen.cylinder(0.22 * s, 0.4 * s, skin, Vector3(0, 0.12, 0) * s, _head, -1.0, 10)
	MeshGen.sphere(0.47 * s, skin, Vector3(0, 0.56, 0) * s, _head, 20).scale = Vector3(0.96, 1.0, 0.94)
	MeshGen.sphere(0.24 * s, skin, Vector3(0, 0.34, -0.2) * s, _head, 14).scale = Vector3(1.3, 0.8, 1.0) # jaw
	var lids: Array[Node3D] = []
	var irises: Array[Node3D] = []
	var brows: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		MeshGen.sphere(0.12 * s, white, Vector3(side * 0.17, 0.61, -0.39) * s, _head, 12).scale = Vector3(1.0, 1.15, 0.5)
		var iris := FighterToy.pv(_head, Vector3(side * 0.17, 0.6, -0.445) * s)
		MeshGen.sphere(0.07 * s, eye_material(), Vector3.ZERO, iris, 10).scale = Vector3(1.0, 1.15, 0.45)
		MeshGen.sphere(0.035 * s, dark, Vector3(0, 0, -0.028) * s, iris, 6).scale = Vector3(1.0, 1.15, 0.5)
		irises.append(iris)
		var lid := FighterToy.pv(_head, Vector3(side * 0.17, 0.75, -0.385) * s)
		MeshGen.sphere(0.135 * s, skin, Vector3(0, -0.14, 0.0) * s, lid, 12).scale = Vector3(1.05, 1.05, 0.62)
		lids.append(lid)
		var brow := FighterToy.pv(_head, Vector3(side * 0.18, 0.785, -0.44) * s)
		MeshGen.rbox(Vector3(0.24, 0.06, 0.06) * s, 0.025 * s, leather, Vector3.ZERO, brow).rotation.z = side * -0.15
		brows.append(brow)
		# handlebar moustache: a bushy bar curling up at both ends
		var m1 := MeshGen.sphere(0.1 * s, leather, Vector3(side * 0.12, 0.42, -0.46) * s, _head, 10)
		m1.scale = Vector3(1.45, 0.62, 0.62)
		m1.rotation.z = side * 0.35
		MeshGen.sphere(0.065 * s, leather, Vector3(side * 0.28, 0.48, -0.4) * s, _head, 8).scale = Vector3(1.0, 0.85, 0.85)
		MeshGen.sphere(0.07 * s, Mats.toy(Color(1.0, 0.6, 0.55), 0.5, "satin"), Vector3(side * 0.3, 0.5, -0.3) * s, _head, 8).scale = Vector3(1.0, 0.7, 0.5) # rosy cheeks
	MeshGen.sphere(0.1 * s, skin, Vector3(0, 0.51, -0.47) * s, _head, 10).scale = Vector3(0.9, 1.0, 1.0) # nose
	var mouth := FighterToy.pv(_head, Vector3(0, 0.33, -0.44) * s)
	MeshGen.rbox(Vector3(0.16, 0.035, 0.04) * s, 0.015 * s, dark, Vector3.ZERO, mouth)
	# helmet: crown dome with a gold rim, cheek plates, neck guard, comb crest (team), hinged visor
	var crown := MeshGen.lathe(PackedVector2Array([Vector2(0.0, -0.02), Vector2(0.55, -0.02), Vector2(0.56, 0.06), Vector2(0.53, 0.2),
		Vector2(0.45, 0.33), Vector2(0.31, 0.43), Vector2(0.15, 0.48), Vector2(0.0, 0.49)]), 24, "kn_crown")
	MeshGen.inst(crown, steel, Vector3(0, 0.8, 0.02) * s, _head).scale = Vector3.ONE * s
	MeshGen.torus(0.5 * s, 0.58 * s, gold, Vector3(0, 0.8, 0.02) * s, _head).scale = Vector3(1.0, 0.6, 1.0)
	for side in [-1.0, 1.0]:
		var cheek := MeshGen.rbox(Vector3(0.12, 0.6, 0.6) * s, 0.06 * s, steel, Vector3(side * 0.5, 0.52, 0.08) * s, _head)
		cheek.rotation.y = side * 0.12
	MeshGen.rbox(Vector3(0.92, 0.62, 0.12) * s, 0.06 * s, steel, Vector3(0, 0.55, 0.46) * s, _head)
	# plume: three team-coloured feathers sprouting from the back of the crown (springy)
	_crest = FighterToy.pv(_head, Vector3(0, 1.18, 0.32) * s)
	MeshGen.cylinder(0.11 * s, 0.22 * s, gold, Vector3(0, 0.02, 0), _crest, 0.08 * s, 10) # plume holder
	for k in 3:
		var fe := MeshGen.sphere(0.2 * s, team, Vector3((k - 1) * 0.12, 0.32, 0.18 + absf(k - 1) * 0.05) * s, _crest, 12)
		fe.scale = Vector3(0.55, 1.9, 0.75)
		fe.rotation = Vector3(-0.55 - absf(k - 1) * 0.15, 0.0, (k - 1) * -0.35)
	# visor: a rounded face shell hinged at the temples (eye slits, breaths, a centre ridge, gold rim and
	# a lifting tab): slams down over the face to fight, folds back over the crown when calm
	_visor = FighterToy.pv(_head, Vector3(0, 0.74, -0.02) * s)
	var shell := PackedVector2Array()
	var vr := 0.6
	var vcap := 1.2
	for k in 9:
		var a := vcap * k / 8.0
		shell.append(Vector2(sin(a) * vr, cos(a) * vr))
	for k in 9:
		var a := vcap * (8 - k) / 8.0
		shell.append(Vector2(sin(a) * (vr - 0.06), cos(a) * (vr - 0.06)))
	var face := MeshGen.inst(MeshGen.lathe(shell, 24, "kn_visor"), steel, Vector3(0, -0.2, 0.0) * s, _visor)
	face.rotation.x = -PI * 0.5
	face.scale = Vector3.ONE * s
	var rim := MeshGen.torus(vr * sin(vcap) - 0.03, vr * sin(vcap) + 0.03, gold, Vector3(0, -0.2, -vr * cos(vcap)) * s, _visor)
	rim.rotation.x = PI * 0.5
	rim.scale = Vector3.ONE * s
	MeshGen.rbox(Vector3(0.07, 0.5, 0.06) * s, 0.03 * s, steel, Vector3(0, -0.2, -0.585) * s, _visor) # centre ridge
	MeshGen.sphere(0.07 * s, gold, Vector3(0, -0.62, -0.42) * s, _visor, 8) # lifting tab
	for side in [-1.0, 1.0]:
		# eye slits follow the curve of the shell; breathing holes low on the cheek
		var slit := MeshGen.rbox(Vector3(0.3, 0.05, 0.1) * s, 0.02 * s, dark, Vector3(side * 0.19, -0.13, -0.565) * s, _visor)
		slit.rotation.y = side * 0.32
		for k in 3:
			var hx := 0.14 + k * 0.08
			var hy := -0.42 + k * 0.03
			MeshGen.sphere(0.028 * s, dark, Vector3(side * hx, hy, -sqrt(maxf(0.36 - hx * hx - (hy + 0.2) * (hy + 0.2), 0.01)) - 0.005) * s, _visor, 6)
		MeshGen.sphere(0.08 * s, gold, Vector3(side * 0.53, 0.0, 0.0) * s, _visor, 8) # hinge rivets
		MeshGen.rbox(Vector3(0.08, 0.12, 0.42) * s, 0.03 * s, steel, Vector3(side * 0.56, -0.04, -0.2) * s, _visor) # hinge arms
	# arms: pauldrons ride on the upper arms; couters, vambraces, gauntlets
	for side in [-1.0, 1.0]:
		var ua := FighterToy.pv(_chest, Vector3(side * 0.95, 0.92, 0))
		var pauldron := MeshGen.sphere(0.45, steel, Vector3(side * 0.04, 0.1, 0), ua, 16)
		pauldron.scale = Vector3(1.05, 0.72, 1.05)
		MeshGen.torus(0.36, 0.46, gold, Vector3(side * 0.04, -0.04, 0), ua).scale = Vector3(1.0, 0.7, 1.0)
		MeshGen.capsule(0.25, 1.05, steel, Vector3(0, -0.46, 0), ua)
		var fa := FighterToy.pv(ua, Vector3(0, -0.95, 0))
		MeshGen.sphere(0.27, steel, Vector3(0, 0.0, 0.03), fa, 12)
		MeshGen.capsule(0.235, 0.95, steel, Vector3(0, -0.42, 0), fa)
		var hand := FighterToy.pv(fa, Vector3(0, -0.85, 0))
		MeshGen.cylinder(0.24, 0.22, gold, Vector3(0, 0.03, 0), hand, 0.2, 12) # cuff
		MeshGen.rbox(Vector3(0.34, 0.38, 0.34), 0.13, steel, Vector3(0, -0.16, 0), hand)
		_uarms.append(ua)
		_farms.append(fa)
		_hands.append(hand)
	# sword in the right hand: blade along the hand's -Z
	var sword := FighterToy.pv(_hands[1], Vector3(0, -0.17, 0))
	var grip := MeshGen.cylinder(0.085, 0.62, leather, Vector3(0, 0, 0.05), sword, -1.0, 8)
	grip.rotation.x = PI * 0.5
	MeshGen.sphere(0.13, gold, Vector3(0, 0, 0.42), sword, 10) # pommel
	MeshGen.rbox(Vector3(1.0, 0.13, 0.15), 0.06, gold, Vector3(0, 0, -0.3), sword) # crossguard
	for side in [-1.0, 1.0]:
		MeshGen.sphere(0.09, gold, Vector3(side * 0.52, 0, -0.3), sword, 8)
	MeshGen.rbox(Vector3(0.28, 0.07, 2.6), 0.03, steel, Vector3(0, 0, -1.65), sword)
	MeshGen.rbox(Vector3(0.06, 0.085, 2.1), 0.02, gold, Vector3(0, 0, -1.4), sword) # fuller inlay
	var tip := MeshGen.cylinder(0.2, 0.5, steel, Vector3(0, 0, -3.18), sword, 0.0, 4)
	tip.rotation.x = -PI * 0.5
	tip.scale = Vector3(0.7, 1.0, 0.25)
	_blade_base = FighterToy.marker(sword, Vector3(0, 0, -0.5))
	_blade_tip = FighterToy.marker(sword, Vector3(0, 0, -3.35))
	# kite shield on the left hand: face toward the hand's -Z, long axis along +Y
	var sh := FighterToy.pv(_hands[0], Vector3(0, -0.15, -0.32))
	var kite := PackedVector2Array([Vector2(0.0, -1.35), Vector2(0.45, -0.7), Vector2(0.72, 0.05), Vector2(0.78, 0.6),
		Vector2(0.62, 0.86), Vector2(0.0, 0.92), Vector2(-0.62, 0.86), Vector2(-0.78, 0.6), Vector2(-0.72, 0.05), Vector2(-0.45, -0.7)])
	MeshGen.inst(MeshGen.extrude(kite, 0.16, 0.06, "kn_kite_rim"), steel, Vector3(0, 0, 0.04), sh)
	var inner := PackedVector2Array()
	for p in kite:
		inner.append(p * 0.86 + Vector2(0, -0.02))
	MeshGen.inst(MeshGen.extrude(inner, 0.1, 0.035, "kn_kite_face"), team, Vector3(0, 0, -0.06), sh)
	# crest: a printed army star under a gold chief bar with a boss
	Livery.add(sh, "army_star", Vector2(0.92, 0.92), Vector3(0, -0.2, -0.117), Vector3(0, PI, 0))
	MeshGen.rbox(Vector3(1.3, 0.12, 0.05), 0.03, gold, Vector3(0, 0.48, -0.12), sh)
	MeshGen.rbox(Vector3(0.1, 0.3, 0.05), 0.03, gold, Vector3(0, -1.0, -0.11), sh) # tip ferrule
	MeshGen.sphere(0.1, gold, Vector3(0, 0.48, -0.16), sh, 8) # boss
	_shield_face = FighterToy.marker(sh, Vector3(0, 0, -0.3))

	# legs + face controllers
	ft_legs.setup(_pelvis, _thighs, _shins, _feet)
	ft_legs.ankle_height = 0.27
	ft_legs.toe_length = 0.42
	ft_legs.stance_width = 0.06
	ft_legs.knee_out = 0.12
	ft_legs.walk_speed = 3.5
	ft_legs.run_speed = 11.0
	ft_legs.sprint_speed = 14.0
	ft_legs.contact = Vector3(0.9, 1.1, 1.25)
	ft_legs.lift = Vector3(0.16, 0.3, 0.4)
	ft_legs.bob = Vector3(0.03, 0.06, 0.08)
	ft_legs.sway = Vector3(0.05, 0.03, 0.02)
	ft_legs.hip_twist = Vector3(0.1, 0.14, 0.18)
	ft_legs.lean = Vector3(0.04, 0.12, 0.22)
	ft_face.setup(lids, irises, brows, mouth)
	ft_face.lid_open = 0.1
	ft_face.pupil_range = Vector2(0.05, 0.035)
	ft_face.brow_lift = 0.05
	# a proud rest pose for the room editor: sword planted, shield at the side, visor up
	_visor.rotation.x = VISOR_UP
	_uarms[1].rotation = Vector3(-0.35, 0, 0.15)
	_farms[1].rotation = Vector3(-0.5, 0, 0)
	_uarms[0].rotation = Vector3(0.1, 0, -0.18)
	_hands[0].rotation = Vector3(0, -1.2, 0)


func _ready() -> void:
	super._ready()
	_trail = FighterTrail.new(Color(0.85, 0.92, 1.0, 0.75))
	add_child(_trail)
	_swing_from = GUARD_K.duplicate()


# --- gameplay ------------------------------------------------------------------------------

func blocking() -> bool:
	return fstate & ST_BLOCK != 0


func _speed_scale() -> float:
	if stunned():
		return 0.35
	if blocking():
		return 0.5
	if act == A3 and act_t < 0.4:
		return 0.55
	return 0.9 if act != 0 else 1.0


func _knockback_scale() -> float:
	return 0.08 if _blocked else 0.3


func _act_len(id: int) -> float:
	return float(LEN[id]) if id > 0 and id < LEN.size() else 0.5


func _mv_len(_id: int) -> float:
	return 0.35


func _abilities(delta: float) -> void:
	_combo_idle += delta
	_bot_block_t -= delta
	_bot_guard_t -= delta
	# shield: held with alt; not while winding up or striking, never when broken / staggered
	var want := input.alt_fire and not stunned() and not _guard_broken
	if want and act != 0 and act_t < HIT_T[act] + 0.04:
		want = false
	if want and act != 0:
		act = 0 # drop the recovery to get the shield up
	if want != blocking():
		fstate = (fstate | ST_BLOCK) if want else (fstate & ~ST_BLOCK)
	if _guard_broken:
		_guard += GUARD_REGEN * delta
		if _guard >= GUARD_RECOVER:
			_guard_broken = false
	else:
		_guard = minf(_guard + (GUARD_REGEN_BLOCK if blocking() else GUARD_REGEN) * delta, GUARD_MAX)
	hud_val = clampf(_guard / GUARD_MAX, 0.0, 0.999) + (2.0 if _guard_broken else 0.0)
	# swings: whoosh as the strike starts, hit at the strike frame
	if act >= A1 and act <= A3:
		_combo_idle = 0.0
		if not _whoosh_done and act_t >= HIT_T[act] - 0.07:
			_whoosh_done = true
			Sfx.play_at("sword_swing", global_position + Vector3.UP * 3.0, -2.0, 0.1)
		if not _hit_done and act_t >= HIT_T[act]:
			_hit_done = true
			_strike(act)
	if input.fire and not blocking() and not stunned():
		if act == 0:
			var nxt := A1
			if _combo_idle < 0.42 and _last_swing != A3:
				nxt = _last_swing + 1
			_swing(nxt)
		elif act >= A1 and act <= A3 and act_t >= CHAIN_T[act]:
			_swing(A1 if act == A3 else act + 1)


func _swing(id: int) -> void:
	start_act(id)
	_last_swing = id
	_hit_done = false
	_whoosh_done = false
	# step into the swing
	var f := input.flat_forward()
	velocity += f * (3.0 if id != A3 else 5.0)


func _strike(id: int) -> void:
	var fwd := input.flat_forward()
	var right := input.flat_right()
	var center := global_position + Vector3.UP * 2.9 + fwd * 0.8
	var hits: Array[Pawn]
	if id == A3:
		hits = melee_arc(center, fwd, REACH + 0.5, 0.75, DAMAGE[id], 13.0, 7.0, 42.0, 0.35)
		velocity += fwd * 7.0
	else:
		var side := -right * 0.45 if id == A1 else right * 0.45
		hits = melee_arc(center, fwd, REACH, 1.25, DAMAGE[id], 9.0, 3.5, 28.0, 0.0, side)
	if not hits.is_empty():
		Sfx.play_at("sword_hit", hits[0].global_position + Vector3.UP * 1.5, 1.0, 0.1)


## Shield: frontal hits are mostly absorbed while blocking (server).
func take_damage(amount: float, attacker_id: int, hit_point := Vector3.ZERO, impulse := Vector3.ZERO) -> void:
	_blocked = false
	if alive and Game.is_authority() and blocking() and amount > 0.0 and invulnerable_time <= 0.0:
		var from := Vector3.ZERO
		if impulse.length_squared() > 0.0001:
			from = -impulse
		elif hit_point != Vector3.ZERO:
			from = hit_point - global_position
		from.y = 0.0
		var fwd := -global_basis.z
		fwd.y = 0.0
		if from.length() > 0.01 and fwd.normalized().angle_to(from.normalized()) < BLOCK_ARC:
			var absorbed := amount * (1.0 - BLOCK_TAKE)
			amount *= BLOCK_TAKE
			_guard -= absorbed * GUARD_COST
			_blocked = true
			start_mv(MV_BLOCKHIT)
			var at := global_position + Vector3.UP * 3.3 + fwd.normalized() * 1.4
			Sfx.play_at("shield_block", at, 0.0, 0.12)
			Fx.impact(at, from.normalized(), true)
			if _guard <= 0.0:
				_guard = 0.0
				_guard_broken = true
				fstate &= ~ST_BLOCK
				stagger(1.1)
				Sfx.play_at("guard_break", at, 2.0)
				Fx.burst(at, Color(1.0, 0.9, 0.5), 1.2)
	super.take_damage(amount, attacker_id, hit_point, impulse)


func _on_mv(id: int) -> void:
	if id == MV_BLOCKHIT:
		_recoil.kick(9.0)
		if _shield_face and is_inside_tree():
			FighterFx.flash(_shield_face.global_position, Color(1.0, 0.92, 0.6), 0.7, false)


func _on_act(_id: int) -> void:
	_fight_t = 0.0
	_swing_from = _cur_key()


func _hud_unpack(v: float) -> void:
	hud_val = v
	_guard_broken = v >= 2.0
	_guard = fmod(v, 2.0) * GUARD_MAX


func ammo_text() -> String:
	if ft_awake_hint():
		return "%s SWORD   %s SHIELD" % [ft_key("LMB", "ZR"), ft_key("RMB", "ZL")]
	if _guard_broken:
		return "GUARD BROKEN!"
	return "SHIELD %d%%" % int(clampf(_guard / GUARD_MAX, 0.0, 1.0) * 100.0)


# --- animation -----------------------------------------------------------------------------

var _cur := GUARD_K.duplicate()


func _cur_key() -> Array:
	return _cur.duplicate()


## Swing pose for the current move: [t, ang, h, r, byaw, bpitch, broll, tyaw, tpitch].
## Anticipation eases in and out, the strike is fast and linear, the follow-through eases out,
## then the recovery settles back into the guard.
func _swing_key() -> Array:
	if act < A1 or act > A3:
		return GUARD_K
	var keys: Array = KEYS[act]
	var prev: Array = _swing_from
	var t0 := 0.0
	for i in keys.size():
		var kk: Array = keys[i]
		var t1 := float(kk[0])
		if act_t <= t1:
			var u := clampf((act_t - t0) / maxf(t1 - t0, 0.001), 0.0, 1.0)
			if i == 0:
				u = AnimMath.smooth01(u)
			elif i > 1:
				u = 1.0 - pow(1.0 - u, 2.0)
			return _mix_key(prev, kk, u)
		prev = kk
		t0 = t1
	var u2 := AnimMath.smooth01((act_t - t0) / maxf(float(LEN[act]) - 0.03 - t0, 0.01))
	return _mix_key(prev, GUARD_K, u2)


static func _mix_key(a: Array, b: Array, u: float) -> Array:
	var out := []
	out.resize(a.size())
	for i in a.size():
		out[i] = lerpf(float(a[i]), float(b[i]), u)
	return out


func _pose(dt: float) -> void:
	if not alive:
		return
	ft_t += dt
	_fight_t += dt
	var near := anim_lod == AnimLod.NEAR
	var xf := get_global_transform_interpolated()
	var blocking_now := blocking() and awake
	var stun := stunned()
	var bw := clampf(_block_w.step(1.0 if blocking_now else 0.0, dt), 0.0, 1.1)
	if blocking_now:
		_fight_t = 0.0
	# --- legs (crouch a little behind the shield)
	ft_legs.crouch = clampf(bw * 0.4 + (0.25 if stun else 0.0), 0.0, 1.0)
	pose_legs(dt, xf, near)
	var hit := ft_hit.step(Vector3.ZERO, dt)
	var land := ft_land.x
	var br := breath(dt, 0.3 if awake else 0.18, 0.014)
	var rec := _recoil.step(0.0, dt)
	var k := _swing_key() if awake else GUARD_K
	_cur = k
	var swinging := act >= A1 and act <= A3 and awake
	# --- tabard flaps follow the thighs (front flap rides on the forward leg, back flap on the rear)
	var a0 := _thighs[0].rotation.x
	var a1 := _thighs[1].rotation.x
	var flap_goal := [maxf(maxf(a0, a1), 0.0) * 0.85 + 0.04, minf(minf(a0, a1), 0.0) * 0.85 - 0.04]
	for i in 2:
		_flaps[i].rotation.x = lerpf(_flaps[i].rotation.x, float(flap_goal[i]) + clampf(velocity.y * 0.012, -0.2, 0.2), 1.0 - exp(-18.0 * dt))
	# --- spine
	var pitch := input.aim_pitch if awake else 0.0
	var stun_wob := sin(ft_t * 9.0) * 0.12 if stun else 0.0
	var lean := ft_legs.lean_fwd + bw * 0.15 - land * 0.05
	var t_yaw := float(k[7])
	var t_pitch := float(k[8])
	_torso.rotation = Vector3(-lean * 0.6 + br + hit.x * 0.5 + t_pitch * 0.4, ft_legs.torso_yaw * 0.6 + t_yaw * 0.4 + hit.y * 0.5, -ft_legs.lean_side + hit.z * 0.5 + stun_wob)
	_chest.rotation = Vector3(pitch * 0.15 - lean * 0.4 + t_pitch * 0.6 + hit.x * 0.5 - rec * 0.02, ft_legs.torso_yaw * 0.4 + t_yaw * 0.6 - bw * 0.2 + hit.y * 0.5, hit.z * 0.5)
	if not awake:
		_chest.rotation.x += 0.12
	var chest_m := ft_mxf(_chest)
	# --- head: keeps looking at the aim while the chest twists
	var head_pitch := pitch * 0.4 - bw * 0.15 if awake else -0.4
	_head.rotation = Vector3(head_pitch + hit.x * 0.4 - t_pitch * 0.5, -(_chest.rotation.y + _torso.rotation.y) * 0.7, hit.z * 0.3 - stun_wob * 1.5)
	# visor: slams shut when fighting, lifts when calm; plume springs with the motion
	var shut := awake and (blocking_now or swinging or _fight_t < 2.5 or stun)
	_visor.rotation.x = clampf(_visor_s.step(0.0 if shut else VISOR_UP, dt), -0.1, VISOR_UP + 0.2)
	var acc := (velocity - _prev_v) / maxf(dt, 0.001)
	_prev_v = velocity
	var loc_acc := global_basis.inverse() * acc
	var cs := _crest_s.step(Vector3(clampf(loc_acc.z * 0.004, -0.3, 0.3) + hit.x * 0.2, 0.0, clampf(-loc_acc.x * 0.004, -0.3, 0.3)), dt)
	_crest.rotation = Vector3(cs.x - _visor.rotation.x * 0.1, 0.0, cs.z)
	# --- sword arm (right): guard / swing keys; asleep: point down
	var c := Vector3(0, 0.6, 0)
	var wrist := chest_m * FighterToy.cyl(c, float(k[1]), float(k[2]), float(k[3]))
	var bdir := chest_m.basis * FighterToy.yp(float(k[4]), float(k[5]))
	var roll := float(k[6])
	var up := (chest_m.basis * Vector3(sin(roll), cos(roll), 0.0)).normalized()
	if not awake:
		wrist = chest_m * Vector3(1.0, -1.15, -0.35)
		bdir = Vector3(0.1, -0.85, -0.5).normalized()
		up = Vector3.RIGHT
	elif not swinging:
		# guard bobs with the stride, raised a little higher while blocking
		wrist += Vector3(0, sin(TAU * ft_legs.phase * 2.0) * 0.06 * ft_legs.moving + bw * 0.35, bw * 0.3)
	var pole_r := Vector3(1.0, lerpf(-0.9, 0.35, AnimMath.band(float(k[2]), 0.2, 1.1)), 0.45)
	reach(_uarms[1], _farms[1], _hands[1], chest_m, wrist, FighterToy.aim_b(bdir, up), chest_m.basis * pole_r)
	# --- shield arm (left)
	var swr := chest_m * Vector3(-1.08, -0.55, -0.55)
	var sdir := chest_m.basis * FighterToy.yp(-0.65, 0.0)
	if not awake:
		swr = chest_m * Vector3(-1.15, -1.05, 0.1)
		sdir = chest_m.basis * FighterToy.yp(-1.45, -0.1)
	else:
		var arm_sw := ft_legs.arm_swing(0) * 0.25
		swr += chest_m.basis * Vector3(0, 0, -arm_sw)
		if swinging:
			swr = swr.lerp(chest_m * Vector3(-0.75, -0.1, -0.85), 0.6) # tucked in, counterbalancing
			sdir = sdir.slerp(chest_m.basis * FighterToy.yp(-0.35, 0.0), 0.6)
		var block_wr := chest_m * Vector3(-0.32, 0.45, -1.05 + rec * 0.05)
		var block_dir := chest_m.basis * FighterToy.yp(0.12, 0.05 - rec * 0.03)
		swr = swr.lerp(block_wr, clampf(bw, 0.0, 1.0))
		sdir = sdir.slerp(block_dir, clampf(bw, 0.0, 1.0)).normalized()
	reach(_uarms[0], _farms[0], _hands[0], chest_m, swr, FighterToy.aim_b(sdir, Vector3.UP), chest_m.basis * Vector3(-1.0, -0.7, 0.35))
	# --- blade trail while striking
	if near and swinging and act_t > HIT_T[act] - 0.09 and act_t < HIT_T[act] + 0.08:
		_trail.add(_blade_base.global_position, _blade_tip.global_position)
	_trail.tick(dt)
	# --- face
	if near:
		ft_face.talk = 0.5 if swinging and act_t > HIT_T[act] - 0.05 and act_t < HIT_T[act] + 0.15 else 0.0
		pose_face(dt, 1.0 if (swinging or blocking_now) else 0.2, Vector2(0.0, pitch * 0.4) if awake and _fight_t < 3.0 else null)


func _on_step(_foot: int, at: Vector3) -> void:
	Sfx.play_at("armor_step", at, -7.0, 0.12, 60.0, false)


# --- bots ----------------------------------------------------------------------------------

func bot_combat(bot: Node, out: InputState, target: Pawn, dist: float, _aim_err: float, delta: float) -> void:
	var skill: float = bot.get("skill")
	var guard := _guard / GUARD_MAX
	var ranged := FighterToy.is_ranged(target)
	var can_block := guard > 0.25 and not _guard_broken
	if dist > 6.5:
		# closing the gap: raise the shield for a moment whenever a shooter is hitting us
		out.fire = false
		if ranged and can_block and _bot_guard_t <= 0.0 and (ft_hurt_t < 0.6 or (target.input.fire and dist < 30.0)) 				and randf() < delta * 8.0 * (0.3 + skill):
			_bot_guard_t = randf_range(0.7, 1.5)
		out.alt_fire = _bot_guard_t > 0.0 and can_block
		out.sprint = not out.alt_fire
		if out.alt_fire:
			out.move = Vector2(out.move.x * 0.3, maxf(out.move.y, 0.8))
		return
	_bot_guard_t = 0.0
	# in reach: swing; parry a melee attacker's swing with the shield now and then
	if _bot_block_t > 0.0 and can_block:
		out.alt_fire = true
		out.fire = false
		return
	if not ranged and target.input.fire and guard > 0.45 and can_block and randf() < delta * 3.0 * skill:
		_bot_block_t = randf_range(0.3, 0.6)
	if dist < 6.0:
		out.fire = out.fire or (_aim_err < 0.5 and FighterToy.bot_ready(bot))


# --- death -------------------------------------------------------------------------------------

## Timber! The armoured knight goes over stiff as a tree (legs locked), arms and head limp, the
## visor slams shut, sword and shield clatter away.
func death_time() -> float:
	return 1.6


func _death_rig() -> Dictionary:
	var d := super._death_rig()
	d.lin = d.lin * 0.4 + Vector3.UP * 0.5
	d.ang = (d.ang as Vector3) * 0.55
	d.mass = 2.0
	d.bounce = 0.12
	for i in 2:
		d.limbs.append([_uarms[i], Vector3.DOWN, 1.4, 0.95, 2.0, 0.3])
		d.limbs.append([_farms[i], Vector3.DOWN, 1.2, 0.85, 2.4, 0.32, -1.0])
	d.limbs.append([_head, Vector3.UP, 0.45, 1.2, 1.8, 0.3])
	d.limbs.append([_crest, Vector3.UP, 0.9, 0.6, 2.4, 0.2])
	var side := global_basis.x
	d.drops = [[_blade_base.get_parent(), side * 4.0 + Vector3.UP * 5.0], [_shield_face.get_parent(), -side * 3.5 + Vector3.UP * 4.0]]
	return d


func _death_begin() -> void:
	Sfx.play_at("shield_block", global_position + Vector3.UP * 3.0, 0.0, 0.15, 80.0, false)


func _death_pose(dt: float, t: float) -> void:
	_visor.rotation.x = clampf(_visor_s.step(0.0, dt), -0.1, VISOR_UP + 0.2)
	ft_legs.crouch = 0.0
	if t < 0.05:
		_visor_s.kick(-8.0)


## First person: which of our own parts the driver sees (see ToyViewmodel).
func vm_spec() -> Dictionary:
	return {"parts": [[_farms[0], -1.0], [_farms[1], 1.0]], "anchor": _chest, "aim_w": 0.35,
		"offset": Vector3(0, 1.45, -2.0), "inward": 0.35}
