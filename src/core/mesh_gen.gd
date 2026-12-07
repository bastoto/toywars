class_name MeshGen
extends RefCounted
## Procedural meshes: rounded boxes (toy look), and quick MeshInstance helpers.

static var _cache := {}


## Box with rounded edges/corners. size = full extents, r = corner radius, k = segments per corner.
static func rounded_box(size: Vector3, r: float, k := 3) -> ArrayMesh:
	var key := "rb_%.3f_%.3f_%.3f_%.3f_%d" % [size.x, size.y, size.z, r, k]
	if _cache.has(key):
		return _cache[key]
	var h := size * 0.5
	r = minf(r, minf(h.x, minf(h.y, h.z)) * 0.999)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# For each axis, the grid coordinates: corner band [-h, -h+r] in k steps, then [h-r, h].
	var coords := func(hh: float) -> PackedFloat32Array:
		var a := PackedFloat32Array()
		for i in k + 1:
			a.append(-hh + r * float(i) / float(k))
		for i in k + 1:
			a.append(hh - r + r * float(i) / float(k))
		return a
	var cx: PackedFloat32Array = coords.call(h.x)
	var cy: PackedFloat32Array = coords.call(h.y)
	var cz: PackedFloat32Array = coords.call(h.z)
	var inner_max := Vector3(h.x - r, h.y - r, h.z - r)
	# faces: normal axis, sign, the two in-plane axes
	var faces := [
		[0, 1.0, 1, 2], [0, -1.0, 1, 2],
		[1, 1.0, 0, 2], [1, -1.0, 0, 2],
		[2, 1.0, 0, 1], [2, -1.0, 0, 1],
	]
	var all_coords := [cx, cy, cz]
	for f in faces:
		var ax: int = f[0]
		var sgn: float = f[1]
		var ua: int = f[2]
		var va: int = f[3]
		var cu: PackedFloat32Array = all_coords[ua]
		var cv: PackedFloat32Array = all_coords[va]
		var face_n := Vector3.ZERO
		face_n[ax] = sgn
		var grid: Array = []
		for i in cu.size():
			var row: Array = []
			for j in cv.size():
				var p := Vector3.ZERO
				p[ax] = h[ax] * sgn
				p[ua] = cu[i]
				p[va] = cv[j]
				var inner := p.clamp(-inner_max, inner_max)
				var d := p - inner
				var n := d.normalized() if d.length() > 0.00001 else face_n
				var q := inner + n * r
				var uv := Vector2(q[ua], q[va])
				row.append([q, n, uv])
			grid.append(row)
		for i in cu.size() - 1:
			for j in cv.size() - 1:
				var a: Array = grid[i][j]
				var b: Array = grid[i + 1][j]
				var c: Array = grid[i + 1][j + 1]
				var d2: Array = grid[i][j + 1]
				_tri(st, a, b, c, face_n)
				_tri(st, a, c, d2, face_n)
	st.index()
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh


static func _tri(st: SurfaceTool, a: Array, b: Array, c: Array, face_n: Vector3) -> void:
	var pa: Vector3 = a[0]
	var pb: Vector3 = b[0]
	var pc: Vector3 = c[0]
	var cr := (pb - pa).cross(pc - pa)
	if cr.length_squared() < 1e-12:
		return
	# Godot front faces are clockwise when seen from outside => cross points inward.
	var outward: Vector3 = (a[1] as Vector3) + (b[1] as Vector3) + (c[1] as Vector3)
	if outward.length_squared() < 1e-9:
		outward = face_n
	var order := [a, b, c] if cr.dot(outward) < 0.0 else [a, c, b]
	for v in order:
		st.set_normal(v[1])
		st.set_uv(v[2])
		st.add_vertex(v[0])


# --- MeshInstance helpers ------------------------------------------------------

static func inst(mesh: Mesh, mat: Material, pos := Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if parent:
		parent.add_child(mi)
	return mi


static func rbox(size: Vector3, r: float, mat: Material, pos := Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
	return inst(rounded_box(size, r), mat, pos, parent)


static func sphere(radius: float, mat: Material, pos := Vector3.ZERO, parent: Node = null, segs := 24) -> MeshInstance3D:
	var key := "sp_%.3f_%d" % [radius, segs]
	var m: SphereMesh
	if _cache.has(key):
		m = _cache[key]
	else:
		m = SphereMesh.new()
		m.radius = radius
		m.height = radius * 2.0
		m.radial_segments = segs
		m.rings = segs / 2
		_cache[key] = m
	return inst(m, mat, pos, parent)


static func capsule(radius: float, height: float, mat: Material, pos := Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
	var key := "cp_%.3f_%.3f" % [radius, height]
	var m: CapsuleMesh
	if _cache.has(key):
		m = _cache[key]
	else:
		m = CapsuleMesh.new()
		m.radius = radius
		m.height = maxf(height, radius * 2.0)
		m.radial_segments = 16
		m.rings = 6
		_cache[key] = m
	return inst(m, mat, pos, parent)


static func cylinder(radius: float, height: float, mat: Material, pos := Vector3.ZERO, parent: Node = null, top_radius := -1.0, segs := 20) -> MeshInstance3D:
	var tr := radius if top_radius < 0.0 else top_radius
	var key := "cy_%.3f_%.3f_%.3f_%d" % [radius, height, tr, segs]
	var m: CylinderMesh
	if _cache.has(key):
		m = _cache[key]
	else:
		m = CylinderMesh.new()
		m.bottom_radius = radius
		m.top_radius = tr
		m.height = height
		m.radial_segments = segs
		m.rings = 1
		_cache[key] = m
	return inst(m, mat, pos, parent)


static func torus(inner: float, outer: float, mat: Material, pos := Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
	var key := "to_%.3f_%.3f" % [inner, outer]
	var m: TorusMesh
	if _cache.has(key):
		m = _cache[key]
	else:
		m = TorusMesh.new()
		m.inner_radius = inner
		m.outer_radius = outer
		m.rings = 32
		m.ring_segments = 12
		_cache[key] = m
	return inst(m, mat, pos, parent)
