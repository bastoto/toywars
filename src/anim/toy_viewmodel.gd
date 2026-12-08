class_name ToyViewmodel
extends Node3D
## First-person view of a possessed toy: its OWN arms, paws, weapons (or, for vehicles, the barrel,
## nose, wheels) drawn only for the driver's camera.
##
## How: a second Skeleton3D renders the toy's shared skinned mesh (same Skin, same per-instance
## materials, so team colour, hit flash and charring all match) on the viewmodel render layer. Its
## bones are flat (no hierarchy): every frame each SHOWN bone copies the toy's posed bone (skeleton
## space) and every other bone stays collapsed. So whatever the toy's own animation does (sword combo,
## bazooka recoil, cymbal clash, star throw, reload) is exactly what the player sees in first person,
## with no per-toy viewmodel animation to keep in sync.
##
## Placement modes (Toy.vm_spec()):
##   "body"  - the arms are placed relative to the camera ("true first person" + classic viewmodel
##             tricks): the toy's eye/aim frame is locked to the camera, the parts are pulled toward
##             the centre of the screen, scaled down about the eye (perspective-invariant, so they never
##             poke into walls), and lag behind fast turns (sway) like a hand-held viewmodel.
##   "world" - vehicles: the parts sit exactly where they are on the toy (turret barrel, propeller).

var toy: Pawn
var _skel: Skeleton3D
var _src: Skeleton3D
var _bones := PackedInt32Array()        ## shown bones
var _side := PackedFloat32Array()       ## per shown bone: -1 left part, +1 right part, 0 centre
var _mode := "body"
var _anchor := -1                       ## bone whose pitch the arms follow (chest)
var _aim_w := 0.7
var _offset := Vector3.ZERO
var _inward := 0.0
var _scale := 0.2
var _eye := Vector3.ZERO
var _sway := Spring3.new(3.0, 0.55)
var _last_yaw := 0.0
var _last_pitch := 0.0
var _have_last := false


func setup(p_toy: Pawn, layer: int) -> bool:
	toy = p_toy
	var rig := toy.rig
	if rig == null or rig.skeleton == null or not toy.has_method("vm_spec"):
		return false
	var spec: Dictionary = toy.call("vm_spec")
	_src = rig.skeleton
	_mode = str(spec.get("mode", "body"))
	_aim_w = float(spec.get("aim_w", 0.7))
	_offset = spec.get("offset", Vector3.ZERO)
	_inward = float(spec.get("inward", 0.0))
	_eye = toy.fps_anchor
	_scale = 1.0 if _mode == "world" else clampf(float(spec.get("scale", 1.3 / maxf(toy.anim_size, 0.5))), 0.08, 0.35)
	var anchor: Node3D = spec.get("anchor", null)
	_anchor = rig.bone_of(anchor) if anchor else -1
	# which bones to show, and on which side of the body they hang
	var n := _src.get_bone_count()
	var root_side := {}
	for part: Array in spec.get("parts", []):
		var b := rig.bone_of(part[0])
		if b >= 0:
			root_side[b] = float(part[1])
	for i in n:
		var b := i
		while b >= 0:
			if root_side.has(b):
				_bones.append(i)
				_side.append(root_side[b])
				break
			b = rig._parents[b] if b < rig._parents.size() else -1
	if _bones.is_empty():
		return false
	_skel = Skeleton3D.new()
	_skel.name = "VmSkin"
	for i in n:
		_skel.add_bone("b%d" % i)
	var hidden := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * RigSkin.HIDDEN_SCALE), Vector3.ZERO)
	for i in n:
		_skel.set_bone_rest(i, Transform3D.IDENTITY)
		_skel.set_bone_pose(i, hidden)
	add_child(_skel)
	for src_mi in rig.instances:
		var mi := MeshInstance3D.new()
		mi.mesh = src_mi.mesh
		mi.skin = src_mi.skin
		mi.layers = layer
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 4.0
		_skel.add_child(mi)
		mi.skeleton = NodePath("..")
		for s in src_mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, src_mi.get_surface_override_material(s))
	return true


func valid_for(p: Pawn) -> bool:
	return p == toy and is_instance_valid(toy) and _src != null and is_instance_valid(_src)


## Every frame from the camera rig (the camera is our parent). yaw/pitch = the camera's.
func update_pose(cam_xf: Transform3D, yaw: float, pitch: float, dt: float) -> void:
	if not valid_for(toy) or dt <= 0.0:
		return
	if _mode == "world":
		# exactly where the parts are on the toy (vehicles)
		global_transform = toy.get_global_transform_interpolated() * toy.model.transform * _src.transform
	else:
		if not _have_last:
			_last_yaw = yaw
			_last_pitch = pitch
			_have_last = true
		var dyaw := wrapf(yaw - _last_yaw, -PI, PI) / dt
		var dpitch := (pitch - _last_pitch) / dt
		_last_yaw = yaw
		_last_pitch = pitch
		# look sway: the arms lag a little behind quick turns
		var sw := _sway.step(Vector3(clampf(-dpitch * 0.02, -0.09, 0.09), clampf(-dyaw * 0.02, -0.12, 0.12), 0.0), dt)
		# the frame the arms are seen from: the toy's eye, pitched between its chest and the full aim
		var chest_pitch := 0.0
		if _anchor >= 0:
			var f := -_src.get_bone_global_pose(_anchor).basis.z
			chest_pitch = atan2(f.y, Vector2(f.x, f.z).length())
		var a_pitch := lerpf(chest_pitch, pitch, _aim_w)
		var aim_frame := Transform3D(Basis.from_euler(Vector3(a_pitch, 0.0, 0.0)), _eye)
		var lag := Basis.from_euler(Vector3(sw.x, sw.y, -sw.y * 0.5))
		transform = Transform3D(lag.scaled(Vector3.ONE * _scale), Vector3.ZERO) \
			* Transform3D(Basis.IDENTITY, _offset) * aim_frame.affine_inverse() * _src.transform
	var shift := Vector3.ZERO
	for k in _bones.size():
		var i := _bones[k]
		var xf := _src.get_bone_global_pose(i)
		if _inward != 0.0 and _side[k] != 0.0:
			shift.x = -_side[k] * _inward
			xf.origin += shift
		_skel.set_bone_pose(i, xf)
