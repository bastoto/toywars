class_name IntroCast
extends RefCounted
## One toy of the pre-match team lineup (TeamIntro, docs/INTRO.md): a real toy pawn of that kind, built
## from the shared baked rig, woken up in its team's colour, with a team accessory (scarf, fez, headband,
## pennant...) and a short pose script. The pawn never simulates: physics off, out of the "pawns" / "toys"
## groups, no collisions; this class calls its _pose() every frame and layers a head turn on top.
##
## Everything per kind lives in KINDS below (pivot names, accessory shapes and offsets, pose beats), so new
## models only need this table adjusted. Pivots are looked up by property name on the pawn (`_head`,
## `_turret`...): a missing pivot or property is skipped, never an error.
##
## Accessory shapes ("acc", a list; offsets in the pivot's own space, i.e. the units of the toy's _build()):
##   ["ring", pivot, pos, rot, radius, tube, scale]      torus (scarf, headband, sash, armband)
##   ["ball", pivot, pos, radius, scale]                  sphere (knot, bow, plume)
##   ["box", pivot, pos, rot, size]                       rounded box (stripe around a box head)
##   ["fez", pivot, pos, rot, radius, height]            tapered cylinder + tassel
##   ["tail", pivot, pos, rot, radius, length]           capsule hanging from pos (scarf ends)
##   ["pennant", pivot, pos, pole_len, flag_w]            pole + waving flag (vehicles)
## Pose beats ("beats": [[t, op, args...]], t = seconds after this toy's cue):
##   pitch v (aim pitch: raise the weapon) · yaw v (aim yaw offset) · fire dur (input.fire held) ·
##   in field v (any InputState field) · act id / mv id (FighterToy moves: anticipation, strike, follow-through) ·
##   set prop v (a pawn property, e.g. teddy _shots_new = 1 plays the bazooka recoil) · call method ·
##   kick prop v (a spring property .kick(v)) · hop v (squash_kick) · cheer (end_pose: hops, happy face) ·
##   sfx name db (2D, local only, loaded for the intro and freed with it; only the two front toys play theirs)
## "head": the pivot that glances around, then turns to the camera (null for vehicles).
## "width": slot width in the lineup (units). "turn": extra yaw on stage (the plane shows its profile).

const KINDS := {
	"teddy": {"head": "_head", "width": 5.4,
		"acc": [["ring", "_head", Vector3(0, -0.22, 0.05), Vector3(0.1, 0, 0), 0.95, 0.15, Vector3(1, 0.8, 1)],
			["ball", "_head", Vector3(0.45, -0.3, -0.8), 0.2, Vector3(1, 0.8, 0.8)],
			["tail", "_head", Vector3(0.5, -0.32, -0.84), Vector3(-0.3, 0, 0.35), 0.11, 0.6]],
		"beats": [[0.3, "pitch", 0.45], [0.8, "set", "_shots_new", 1], [0.8, "sfx", "pillow_launch", -10.0],
			[1.5, "set", "_punch_new", 0], [1.55, "sfx", "swing", -12.0], [1.9, "pitch", 0.1], [2.3, "cheer"]]},
	"doll": {"head": "_head", "width": 4.4,
		"acc": [["ring", "_head", Vector3(0, 1.02, 0.08), Vector3(0.25, 0, 0), 0.69, 0.075, Vector3.ONE],
			["ball", "_head", Vector3(0.5, 1.24, -0.12), 0.15, Vector3(0.7, 1.0, 1.5)],
			["ball", "_head", Vector3(0.58, 1.08, -0.12), 0.15, Vector3(0.7, 1.0, 1.5)]],
		"beats": [[0.3, "fire", 1.4], [0.3, "pitch", 0.25], [0.8, "set", "_cast", 1.0], [0.8, "sfx", "sparkle", -10.0],
			[1.3, "set", "_cast", 1.0], [1.9, "pitch", 0.0], [2.4, "cheer"]]},
	"robot": {"head": "_head", "width": 4.6,
		"acc": [["box", "_head", Vector3(0, 0.5, 0), Vector3.ZERO, Vector3(1.82, 0.3, 1.52)]],
		"beats": [[0.3, "fire", 1.2], [0.3, "pitch", 0.3], [0.5, "sfx", "robot_laser", -12.0], [1.6, "pitch", 0.0],
			[1.8, "hop", 4.0], [1.8, "sfx", "key_wind", -10.0], [2.4, "cheer"]]},
	"dino": {"head": "_head", "width": 5.6,
		"acc": [["ring", "_neck", Vector3(0, 0.15, -0.1), Vector3(-0.55, 0, 0), 0.76, 0.13, Vector3(1.0, 1.0, 1.1)],
			["ball", "_neck", Vector3(0, -0.2, -0.75), 0.26, Vector3(1, 0.8, 0.8)]],
		"beats": [[0.5, "act", 2], [0.75, "sfx", "dino_roar", -9.0], [2.3, "cheer"]]},
	"knight": {"head": "_head", "width": 4.8,
		"acc": [["ring", "_head", Vector3(0, 0.08, 0.02), Vector3(0.15, 0, 0), 0.5, 0.11, Vector3.ONE],
			["tail", "_head", Vector3(0.25, 0.05, 0.45), Vector3(0.5, 0, 0.3), 0.1, 0.8]],
		"beats": [[0.4, "pitch", 0.2], [0.6, "act", 3], [0.75, "sfx", "sword_swing", -9.0], [1.5, "act", 1],
			[1.6, "sfx", "sword_swing", -12.0], [2.4, "cheer"]]},
	"monkey": {"head": "_head", "width": 4.2,
		"acc": [["fez", "_head", Vector3(0.06, 1.3, 0.04), Vector3(0, 0, -0.18), 0.34, 0.46]],
		"beats": [[0.4, "act", 1], [0.6, "sfx", "cymbal", -10.0], [1.2, "act", 1], [1.4, "sfx", "cymbal", -12.0],
			[2.0, "cheer"]]},
	"ninja": {"head": "_head", "width": 4.4,
		"acc": [["ring", "_head", Vector3(0, 0.84, 0.02), Vector3.ZERO, 0.515, 0.065, Vector3(1.0, 1.5, 1.0)],
			["ball", "_head", Vector3(0, 0.84, 0.56), 0.16, Vector3.ONE],
			["tail", "_head", Vector3(0.05, 0.8, 0.6), Vector3(0.5, 0, 0.2), 0.07, 0.6]],
		"beats": [[0.4, "mv", 3], [0.45, "sfx", "ninja_dash", -10.0], [1.4, "act", 1], [1.45, "sfx", "star_throw", -12.0],
			[2.4, "cheer"]]},
	"pirate": {"head": "_head", "width": 4.6,
		"acc": [["ring", "_torso", Vector3(0, 0.05, 0), Vector3(0, 0, -0.15), 0.74, 0.13, Vector3(1.0, 1.0, 0.85)],
			["tail", "_torso", Vector3(-0.6, 0.0, 0.2), Vector3(0.2, 0, -0.3), 0.1, 0.8]],
		"beats": [[0.4, "pitch", 0.3], [0.6, "mv", 1], [0.6, "sfx", "pirate_flintlock", -12.0], [1.3, "act", 1],
			[1.4, "sfx", "sword_swing", -12.0], [1.9, "pitch", 0.0], [2.4, "cheer"]]},
	"tank": {"head": null, "width": 6.6,
		"acc": [["pennant", "_turret", Vector3(0.75, 0.9, 1.0), 2.4, 1.2]],
		"beats": [[0.2, "set", "_turret_yaw", 0.7], [0.9, "set", "_turret_yaw", -0.55], [1.6, "set", "_turret_yaw", 0.0],
			[1.6, "pitch", 0.25], [2.0, "call", "_cannon_kick"], [2.0, "sfx", "tank_cannon", -14.0], [2.6, "cheer"]]},
	"plane": {"head": null, "width": 9.5, "turn": 1.15,
		"acc": [["pennant", "_body", Vector3(0, 1.35, 1.6), 1.6, 1.1]],
		"beats": [[0.2, "in", "sprint", true], [0.3, "sfx", "whoosh", -8.0], [1.8, "in", "sprint", false], [2.2, "cheer"]]},
	"racer": {"head": null, "width": 4.4,
		"acc": [["pennant", "_body_node", Vector3(0.9, 1.25, 1.7), 2.0, 1.0]],
		"beats": [[0.4, "in", "sprint", true], [0.4, "in", "move", Vector2(0, 1)], [0.5, "kick", "_body", Vector3(0.6, 0, 0)],
			[0.5, "sfx", "whoosh", -9.0], [1.6, "in", "sprint", false], [1.6, "in", "move", Vector2.ZERO], [2.3, "cheer"]]},
}

const DEFAULT_SPEC := {"head": "_head", "width": 5.0, "acc": [], "beats": [[2.2, "cheer"]]}

var pawn: Pawn
var kind := ""
var spec: Dictionary
var cue := 0.0                  ## seconds into the shot when this toy starts its beats
var front := false              ## plays its sounds
var _beat_i := 0
var _head: Node3D
var _pitch_goal := 0.0
var _fire_left := 0.0
var _look_w := 0.0
var _waves: Array[Node3D] = []
var _t := 0.0
var _part: Participant
var _grounded_tries := 0
var sound := Callable()         ## (name, db): TeamIntro's local player


## Kinds for one lineup (slot 0 = the front-centre hero): characters from the kinds on the map (the teddy,
## the doll, the dino...), shuffled, never all the same. At most one vehicle, and only when the map has fewer
## than `n` character kinds; it takes the last slot (a back corner). Kinds in `avoid` (the other team's lineup)
## come last, so the two teams differ when the map has enough kinds. A map with fewer than 3 character kinds is
## topped up with other characters.
static func pick_kinds(map_kinds: Array, n: int, avoid: Array[String] = []) -> Array[String]:
	var chars: Array[String] = []
	var vehicles: Array[String] = []
	for k in map_kinds:
		var ks := str(k)
		if not ToyRegistry.NAMES.has(ks) or chars.has(ks) or vehicles.has(ks):
			continue
		if is_vehicle(ks):
			vehicles.append(ks)
		else:
			chars.append(ks)
	var map_chars := chars.size()
	if chars.size() < 3:
		var extra := ToyRegistry.available()
		extra.shuffle()
		for k in extra:
			if chars.size() >= 3:
				break
			if not is_vehicle(k) and not chars.has(k):
				chars.append(k)
	chars = _fresh_first(chars, avoid)
	vehicles = _fresh_first(vehicles, avoid)
	var use_vehicle := map_chars < n and not vehicles.is_empty()
	var out: Array[String] = []
	for i in n - (1 if use_vehicle else 0):
		out.append(chars[i % chars.size()])
	if use_vehicle:
		out.append(vehicles[0])
	return out


static func is_vehicle(kind_name: String) -> bool:
	return spec_of(kind_name).get("head") == null


static func _fresh_first(list: Array[String], avoid: Array[String]) -> Array[String]:
	var l := list.duplicate()
	l.shuffle()
	var out: Array[String] = []
	for k in l:
		if not avoid.has(k):
			out.append(k)
	for k in l:
		if avoid.has(k):
			out.append(k)
	return out


static func spec_of(kind: String) -> Dictionary:
	return KINDS.get(kind, DEFAULT_SPEC)


## Builds the toy under `parent` (a node of the intro's own world) at `xf`, awake in `color`.
static func spawn(kind_name: String, team: int, color: Color, parent: Node3D, xf: Transform3D) -> IntroCast:
	var pw := ToyRegistry.create(kind_name)
	if pw == null:
		return null
	var c := IntroCast.new()
	c.pawn = pw
	c.kind = kind_name
	c.spec = spec_of(kind_name)
	pw.name = "Intro_%s" % kind_name
	pw.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # posed and moved at render rate
	pw.transform = xf
	parent.add_child(pw)
	pw.remove_from_group("pawns")   # gameplay never sees it (possession, spawns, bots, Sfx listeners)
	pw.remove_from_group("toys")
	pw.set_physics_process(false)
	pw.set_process(false)           # IntroCast.tick() poses it
	pw.collision_layer = 0
	pw.collision_mask = Layers.WORLD
	var eng: Variant = pw.get("_engine")
	if eng is Node:
		(eng as Node).queue_free()
		pw.set("_engine", null)
	# a stand-in participant (no controller): the toy wakes up in the team colour (tteam parts, eyes, face)
	c._part = Participant.new()
	c._part.id = -100 - parent.get_child_count()
	c._part.team = team
	c._part.color = color
	c._part.is_bot = true
	pw.set_participant(c._part)
	var ring: Variant = pw.get("_ring")
	if ring is Node3D:
		(ring as Node3D).visible = false
	pw.anim_lod = AnimLod.NEAR
	pw.input.aim_yaw = pw.rotation.y
	c._head = c._pivot(c.spec.get("head"))
	c._build_accessory(color)
	return c


func _pivot(pname: Variant) -> Node3D:
	if pname == null or not (str(pname) in pawn):
		return null
	var v: Variant = pawn.get(str(pname))
	return v as Node3D if v is Node3D else null


## The team accessory, attached to the pivot's bone so it follows squash, hops and every pose.
func _build_accessory(color: Color) -> void:
	# meshes and materials are this toy's own (not the MeshGen / Mats caches): all freed with it
	var mat := Mats._toy_mat(color, 0.55, "satin")
	var dark := Mats._toy_mat(color.darkened(0.45), 0.6, "satin")
	for a: Array in spec.get("acc", []):
		var host := _attach_point(_pivot(a[1]))
		if host == null:
			continue
		var mi: MeshInstance3D = null
		match str(a[0]):
			"ring":
				var tm := TorusMesh.new()
				tm.inner_radius = float(a[4]) - float(a[5])
				tm.outer_radius = float(a[4]) + float(a[5])
				tm.rings = 28
				tm.ring_segments = 10
				mi = MeshGen.inst(tm, mat, a[2], host)
				mi.rotation = a[3]
				mi.scale = a[6]
			"ball":
				mi = MeshGen.inst(_sphere(float(a[3]), 12), mat, a[2], host)
				mi.scale = a[4]
			"box":
				var bm := BoxMesh.new()
				bm.size = a[4]
				mi = MeshGen.inst(bm, mat, a[2], host)
				mi.rotation = a[3]
			"tail":
				var p := Node3D.new()
				p.position = a[2]
				p.rotation = a[3]
				host.add_child(p)
				var cm := CapsuleMesh.new()
				cm.radius = float(a[4])
				cm.height = maxf(float(a[5]), float(a[4]) * 2.0)
				cm.radial_segments = 10
				cm.rings = 4
				mi = MeshGen.inst(cm, mat, Vector3(0, -float(a[5]) * 0.5, 0), p)
				_waves.append(p)
			"fez":
				var p := Node3D.new()
				p.position = a[2]
				p.rotation = a[3]
				host.add_child(p)
				var r := float(a[4])
				var h := float(a[5])
				mi = MeshGen.inst(_cyl(r, h, r * 0.78, 16), mat, Vector3(0, h * 0.5, 0), p)
				var tas := MeshGen.inst(_sphere(r * 0.22, 8), dark, Vector3(r * 0.55, h * 0.75, 0), p)
				tas.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			"pennant":
				var plen := float(a[3])
				var w := float(a[4])
				var pole := MeshGen.inst(_cyl(0.05, plen, 0.05, 6), Mats._toy_mat(Color(0.85, 0.85, 0.82), 0.4, "gloss"), a[2] + Vector3(0, plen * 0.5, 0), host)
				pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var f := Node3D.new()
				f.position = a[2] + Vector3(0, plen - w * 0.28, 0)
				host.add_child(f)
				var fm := BoxMesh.new()
				fm.size = Vector3(0.05, w * 0.5, w)
				mi = MeshGen.inst(fm, mat, Vector3(0, 0, w * 0.5), f)
				_waves.append(f)
		if mi:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _sphere(r: float, segs: int) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = segs
	m.rings = segs / 2
	return m


static func _cyl(r: float, h: float, top: float, segs: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = r
	m.top_radius = top
	m.height = h
	m.radial_segments = segs
	m.rings = 1
	return m


## A BoneAttachment3D on the pivot's bone (bone space == the pivot's own space), or the pivot itself.
func _attach_point(pv: Node3D) -> Node3D:
	if pv == null:
		return null
	var rig := pawn.rig
	if rig == null or rig.skeleton == null:
		return pv
	var b := rig.bone_of(pv)
	if b < 0:
		return pv
	var ba := BoneAttachment3D.new()
	rig.skeleton.add_child(ba)
	ba.bone_idx = b
	return ba


## One render frame. lt = seconds into the shot; cam = camera position (world of the intro).
func tick(dt: float, lt: float, cam: Vector3) -> void:
	if pawn == null or not is_instance_valid(pawn) or not pawn.alive:
		return
	_t += dt
	_settle()
	var bt := lt - cue
	_run_beats(bt)
	var inp := pawn.input
	inp.aim_pitch = lerpf(inp.aim_pitch, _pitch_goal, 1.0 - exp(-6.0 * dt))
	if _fire_left > 0.0:
		_fire_left -= dt
		inp.fire = _fire_left > 0.0
	if "act_t" in pawn:   # FighterToy move clocks (their _animate runs in physics, which is off here)
		pawn.set("act_t", float(pawn.get("act_t")) + dt)
		pawn.set("mv_t", float(pawn.get("mv_t")) + dt)
		pawn.set("ft_awake_t", float(pawn.get("ft_awake_t")) + dt)
		var a := int(pawn.get("act"))
		if a != 0 and float(pawn.get("act_t")) > float(pawn.call("_act_len", a)):
			pawn.set("act", 0)
		var m := int(pawn.get("mv"))
		if m != 0 and float(pawn.get("mv_t")) > float(pawn.call("_mv_len", m)):
			pawn.set("mv", 0)
	for i in _waves.size():
		_waves[i].rotation.y = sin(_t * 7.0 + i * 1.3) * 0.35
	if pawn.rig == null:
		return
	pawn.anim_lod = AnimLod.NEAR
	pawn._pose(dt)
	# head: a quick look around, then it turns to the camera (layered on the toy's own pose, then restored
	# so the pose code never integrates it)
	var saved := Transform3D.IDENTITY
	if _head:
		saved = _head.transform
		var yaw := 0.0
		var nod := 0.0
		if bt > 0.0:
			var glance := sin(bt * 6.5) * 0.4 * clampf(1.0 - bt / 0.7, 0.0, 1.0)
			_look_w = move_toward(_look_w, 1.0 if bt > 0.45 else 0.0, dt * 2.5)
			var to_cam := pawn.global_basis.inverse() * (cam - _head.global_position)
			var want := clampf(atan2(-to_cam.x, -to_cam.z), -0.75, 0.75)
			yaw = lerpf(glance, want, AnimMath.smooth01(_look_w))
			nod = -0.12 * sin(clampf((bt - 1.0) / 0.35, 0.0, 1.0) * PI)
		_head.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, nod) * _head.basis
	pawn._squash(dt)
	pawn.rig.sync()
	if _head:
		_head.transform = saved


## Put the toy on the stage floor once (one kinematic step), so its legs pose as standing.
func _settle() -> void:
	if _grounded_tries > 6 or pawn.is_on_floor():
		return
	_grounded_tries += 1
	pawn.collision_layer = Layers.PAWNS
	pawn.velocity = Vector3(0, -2.0, 0)
	pawn.move_and_slide()
	pawn.velocity = Vector3.ZERO
	pawn.collision_layer = 0


func _run_beats(bt: float) -> void:
	var beats: Array = spec.get("beats", [])
	while _beat_i < beats.size() and bt >= float((beats[_beat_i] as Array)[0]):
		_beat(beats[_beat_i])
		_beat_i += 1


func _beat(b: Array) -> void:
	match str(b[1]):
		"pitch":
			_pitch_goal = float(b[2])
		"yaw":
			pawn.input.aim_yaw = pawn.rotation.y + float(b[2])
		"fire":
			_fire_left = float(b[2])
			pawn.input.fire = true
		"in":
			if str(b[2]) in pawn.input:
				pawn.input.set(str(b[2]), b[3])
		"act", "mv":
			if "act" in pawn:
				var ch := str(b[1])
				pawn.set(ch, int(b[2]))
				pawn.set(ch + "_t", 0.0)
				pawn.set(ch + "_seq", (int(pawn.get(ch + "_seq")) + 1) % 32)
		"set":
			if str(b[2]) in pawn:
				pawn.set(str(b[2]), b[3])
		"call":
			if pawn.has_method(str(b[2])):
				pawn.call(str(b[2]))
		"kick":
			if str(b[2]) in pawn:
				var s: Variant = pawn.get(str(b[2]))
				if s is Object and (s as Object).has_method("kick"):
					(s as Object).call("kick", b[3])
		"hop":
			pawn.squash_kick(float(b[2]))
		"cheer":
			pawn.end_pose(true)
		"sfx":
			if front and sound.is_valid():
				sound.call(str(b[2]), float(b[3]) if b.size() > 3 else -10.0)


func free_actor() -> void:
	if pawn and is_instance_valid(pawn):
		pawn.queue_free()
	pawn = null
	_head = null
	_waves.clear()
