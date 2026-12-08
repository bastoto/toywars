class_name Limp
extends RefCounted
## Procedural floppy limbs for knocked-out pawns (the "ragdoll" half of Corpse).
## Each limb is a pivot whose axis (local -Y for hanging limbs, +Y for a head) swings like a damped
## pendulum toward world gravity, starting from the pose it had when the pawn died (no pop: the
## transition is continuous, like an inertialized blend). It stays inside a cone around its rest
## direction (joint limit), optionally only bends one way (knees back, elbows forward), and never
## dips under the floor: a limb that would go through it is laid along the floor instead.
## Impacts of the body (Corpse.impact) kick every limb, so arms and legs flail when it bounces.
## Pivots must be listed parents first. No allocations per frame.

var model: Node3D
var _piv: Array[Node3D] = []
var _axis := PackedVector3Array()     ## limb axis in the pivot's own space
var _rest := PackedVector3Array()     ## cone centre (rest direction) in the parent's space
var _limit := PackedFloat32Array()
var _bend := PackedFloat32Array()     ## +1: keep d.z >= 0 (knee), -1: d.z <= 0 (elbow), 0: free
var _len := PackedFloat32Array()      ## limb length (floor test)
var _w := PackedFloat32Array()        ## spring angular frequency
var _z := PackedFloat32Array()        ## damping ratio
var _b0: Array[Basis] = []
var _d0 := PackedVector3Array()
var _d := PackedVector3Array()
var _v := PackedVector3Array()
var gravity_w := 1.0                  ## 0 = limbs keep their last pose (stiff toy), 1 = fully limp
var _max_v := 1.0


func setup(p_model: Node3D) -> Limp:
	model = p_model
	return self


## Adds a limb. rest_dir: direction (parent space) the limb points at rest (defaults to its axis
## through the pivot's current rest basis). limit: max angle from it. length: for the floor test.
func add(p: Node3D, axis := Vector3.DOWN, limit := 1.2, length := 1.0, freq := 2.6, zeta := 0.32, bend := 0.0, rest_dir := Vector3.ZERO) -> void:
	if p == null:
		return
	_piv.append(p)
	_axis.append(axis)
	_rest.append(rest_dir.normalized() if rest_dir != Vector3.ZERO else axis)
	_limit.append(limit)
	_bend.append(bend)
	_len.append(length)
	_w.append(TAU * freq)
	_z.append(zeta)
	var b := p.basis
	_b0.append(b)
	var d := (b * axis).normalized()
	_d0.append(d)
	_d.append(d)
	_v.append(Vector3.ZERO)


func kick(strength: float) -> void:
	_max_v = 1.0
	for i in _v.size():
		_v[i] += Vector3(randf_range(-1, 1), randf_range(-0.5, 1.0), randf_range(-1, 1)) * strength


## pawn_xf: world transform of the pawn (model parent). floor_y: ground height.
## body_still: the body has come to rest; once the limbs have settled too, nothing is computed.
func update(pawn_xf: Transform3D, dt: float, floor_y: float, body_still := false) -> void:
	if dt <= 0.0 or _piv.is_empty() or (body_still and _max_v < 0.03):
		return
	_max_v = 0.0
	var steps := clampi(ceili(dt / 0.012), 1, 6)
	var h := dt / float(steps)
	for i in _piv.size():
		var p := _piv[i]
		var parent := p.get_parent() as Node3D
		var pm := _model_xf(parent)
		var pw := pawn_xf * pm
		var pwb := pw.basis.orthonormalized()
		var joint := pw * p.position
		# target: hang toward gravity, inside the joint cone
		var g := (pwb.inverse() * Vector3.DOWN).normalized()
		var tgt := _cone(g, _rest[i], _limit[i])
		tgt = _bent(tgt, _bend[i])
		tgt = _d[i].slerp(tgt, gravity_w) if gravity_w < 1.0 else tgt
		# floor: a limb that would poke through is laid along the floor
		var dw := pwb * tgt
		var margin := _len[i] * 0.15 + 0.05
		var room := (joint.y - floor_y - margin) / maxf(_len[i], 0.01)
		if dw.y < -room:
			var hz := Vector3(dw.x, 0.0, dw.z)
			if hz.length_squared() < 0.0001:
				hz = pwb * _d[i]
				hz.y = 0.0
			if hz.length_squared() < 0.0001:
				hz = Vector3.FORWARD
			var r := clampf(room, -1.0, 1.0)
			dw = hz.normalized() * sqrt(1.0 - r * r) + Vector3(0.0, -r, 0.0)
			tgt = (pwb.inverse() * dw).normalized()
		# damped spring on the direction (kept tangent to the unit sphere)
		var d := _d[i]
		var v := _v[i]
		var w := _w[i]
		for k in steps:
			v += ((tgt - d) * w * w - v * (2.0 * _z[i] * w)) * h
			d = (d + v * h).normalized()
			v -= d * v.dot(d)
		d = _bent(_cone(d, _rest[i], _limit[i] + 0.15), _bend[i])
		_d[i] = d
		_v[i] = v
		_max_v = maxf(_max_v, v.length())
		p.basis = Basis(Quaternion(_d0[i], d)) * _b0[i] if _d0[i].dot(d) > -0.999 else _b0[i]


func _model_xf(n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var p := n
	while p and p != model:
		xf = p.transform * xf
		p = p.get_parent() as Node3D
	return xf


static func _cone(d: Vector3, centre: Vector3, limit: float) -> Vector3:
	var a := d.angle_to(centre)
	if a <= limit or a < 0.0001:
		return d
	var axis := centre.cross(d)
	if axis.length_squared() < 0.000001:
		return centre
	return centre.rotated(axis.normalized(), limit)


static func _bent(d: Vector3, bend: float) -> Vector3:
	if bend > 0.0 and d.z < 0.0:
		d.z = 0.0
	elif bend < 0.0 and d.z > 0.0:
		d.z = 0.0
	else:
		return d
	return d.normalized() if d.length_squared() > 0.0001 else Vector3.DOWN
