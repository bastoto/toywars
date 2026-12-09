class_name MeshGen
extends RefCounted
## Procedural meshes: rounded boxes (toy look), and quick MeshInstance helpers.

static var _cache := {}


## Box with rounded edges/corners. size = full extents, r = corner radius, k = segments per corner.
static func rounded_box(size: Vector3, r: float, k := 3) -> ArrayMesh:
	var key := "rb_%.3f_%.3f_%.3f_%.3f_%d" % [size.x, size.y, size.z, r, k]
	var __hit: Variant = _cget(key)
	if __hit != null:
		return __hit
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
	_cput(key, mesh)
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
		var nv: Vector3 = v[1]
		st.set_normal(nv)
		st.set_uv(v[2])
		st.set_color(Color(1, 1, 1, 1.0 - edge_of(nv)))
		st.add_vertex(v[0])


## Bevel mask from a rounded-box normal: 0 on flat faces, 1 across the rounded edge.
static func edge_of(n: Vector3) -> float:
	var m := maxf(absf(n.x), maxf(absf(n.y), absf(n.z)))
	return clampf((1.0 - m) * 3.4, 0.0, 1.0)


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
	var __hit: Variant = _cget(key)
	if __hit != null:
		m = __hit
	else:
		m = SphereMesh.new()
		m.radius = radius
		m.height = radius * 2.0
		m.radial_segments = segs
		m.rings = segs / 2
		_cput(key, m)
	return inst(m, mat, pos, parent)


static func capsule(radius: float, height: float, mat: Material, pos := Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
	var key := "cp_%.3f_%.3f" % [radius, height]
	var m: CapsuleMesh
	var __hit: Variant = _cget(key)
	if __hit != null:
		m = __hit
	else:
		m = CapsuleMesh.new()
		m.radius = radius
		m.height = maxf(height, radius * 2.0)
		m.radial_segments = 16
		m.rings = 6
		_cput(key, m)
	return inst(m, mat, pos, parent)


static func cylinder(radius: float, height: float, mat: Material, pos := Vector3.ZERO, parent: Node = null, top_radius := -1.0, segs := 20) -> MeshInstance3D:
	var tr := radius if top_radius < 0.0 else top_radius
	var key := "cy_%.3f_%.3f_%.3f_%d" % [radius, height, tr, segs]
	var m: CylinderMesh
	var __hit: Variant = _cget(key)
	if __hit != null:
		m = __hit
	else:
		m = CylinderMesh.new()
		m.bottom_radius = radius
		m.top_radius = tr
		m.height = height
		m.radial_segments = segs
		m.rings = 1
		_cput(key, m)
	return inst(m, mat, pos, parent)


## --- richer shapes (lathe, bevelled extrusion, puffy blobs, cloth, tubes, decal quads) -------------

## Surface of revolution around +Y. profile = [(radius, y), ...] bottom to top. A point with radius 0
## closes the shape. Sharp profile turns get the bevel/edge mask (vertex alpha) like rounded boxes.
static func lathe(profile: PackedVector2Array, segs := 24, key := "") -> ArrayMesh:
	var ck := "la_%s_%d_%d" % [key, segs, hash(profile)] # hash: a reused key can never return the wrong shape
	var __hit: Variant = _cget(ck)
	if __hit != null:
		return __hit
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var np := profile.size()
	# per-point 2D normal (averaged from adjacent segments) and turn angle
	var n2 := PackedVector2Array()
	var edge := PackedFloat32Array()
	var vlen := PackedFloat32Array()
	var acc := 0.0
	for i in np:
		var prev := profile[maxi(i - 1, 0)]
		var next := profile[mini(i + 1, np - 1)]
		var t0 := (profile[i] - prev).normalized() if i > 0 else (next - profile[i]).normalized()
		var t1 := (next - profile[i]).normalized() if i < np - 1 else t0
		var t := (t0 + t1).normalized()
		if t.length_squared() < 0.5:
			t = t1
		n2.append(Vector2(t.y, -t.x))
		edge.append(clampf(absf(t0.angle_to(t1)) / (PI * 0.5) * 1.6, 0.0, 1.0) if i > 0 and i < np - 1 else 0.0)
		if i > 0:
			acc += profile[i].distance_to(profile[i - 1])
		vlen.append(acc)
	for i in np:
		for j in segs + 1:
			var a := TAU * float(j) / float(segs)
			var ca := cos(a)
			var sa := sin(a)
			var p := profile[i]
			var nn := n2[i]
			st.set_normal(Vector3(nn.x * ca, nn.y, nn.x * sa).normalized())
			st.set_uv(Vector2(float(j) / float(segs), vlen[i] / maxf(acc, 0.001)))
			st.set_color(Color(1, 1, 1, 1.0 - edge[i]))
			st.add_vertex(Vector3(p.x * ca, p.y, p.x * sa))
	var row := segs + 1
	for i in np - 1:
		for j in segs:
			var a0 := i * row + j
			var b0 := a0 + 1
			var a1 := a0 + row
			var b1 := a1 + 1
			st.add_index(a0); st.add_index(b0); st.add_index(a1)
			st.add_index(b0); st.add_index(b1); st.add_index(a1)
	var m := st.commit()
	_cput(ck, m)
	return m


## Profile of a cylinder with rounded rims (radius r, height h, bevel b), for lathe().
static func rounded_cyl_profile(r: float, h: float, b: float, steps := 3) -> PackedVector2Array:
	b = minf(b, minf(r, h * 0.5) * 0.99)
	var p := PackedVector2Array([Vector2(0, -h * 0.5)])
	for i in steps + 1:
		var a := -PI * 0.5 + PI * 0.5 * float(i) / float(steps)
		p.append(Vector2(r - b + cos(a) * b, -h * 0.5 + b + sin(a) * b))
	for i in steps + 1:
		var a := PI * 0.5 * float(i) / float(steps)
		p.append(Vector2(r - b + cos(a) * b, h * 0.5 - b + sin(a) * b))
	p.append(Vector2(0, h * 0.5))
	return p


static func rcyl(r: float, h: float, b: float, mat: Material, pos := Vector3.ZERO, parent: Node = null, segs := 24) -> MeshInstance3D:
	return inst(lathe(rounded_cyl_profile(r, h, b), segs, "rc_%.3f_%.3f_%.3f" % [r, h, b]), mat, pos, parent)


## Polygon (XY plane, counter-clockwise) extruded along Z with a bevelled rim. Hearts, stars, letters.
static func extrude(poly: PackedVector2Array, depth: float, bevel := 0.0, key := "") -> ArrayMesh:
	var ck := "ex_%s_%.3f_%.3f_%d" % [key, depth, bevel, hash(poly)]
	var __hit: Variant = _cget(ck)
	if __hit != null:
		return __hit
	if Geometry2D.is_polygon_clockwise(poly):
		poly.reverse()
	var n := poly.size()
	var inset := PackedVector2Array()
	for i in n:
		var p0 := poly[(i - 1 + n) % n]
		var p1 := poly[i]
		var p2 := poly[(i + 1) % n]
		var e0 := (p1 - p0).normalized()
		var e1 := (p2 - p1).normalized()
		var nrm0 := Vector2(e0.y, -e0.x)
		var nrm1 := Vector2(e1.y, -e1.x)
		var mit := (nrm0 + nrm1).normalized()
		var d := bevel / maxf(mit.dot(nrm1), 0.35)
		inset.append(p1 - mit * d)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hz := depth * 0.5
	var tris := Geometry2D.triangulate_polygon(inset)
	for side in [1.0, -1.0]:
		var nz := Vector3(0, 0, side)
		var order := [0, 1, 2] if side < 0.0 else [0, 2, 1]
		for t in range(0, tris.size(), 3):
			for o in order:
				var q := inset[tris[t + o]]
				st.set_normal(nz)
				st.set_uv(q)
				st.set_color(Color(1, 1, 1, 1))
				st.add_vertex(Vector3(q.x, q.y, hz * side))
	# rim: inset(front) -> outline(front - bevel) -> outline(back + bevel) -> inset(back)
	var rings := [[inset, hz], [poly, hz - bevel], [poly, -hz + bevel], [inset, -hz]]
	for i in n:
		var j := (i + 1) % n
		var en := (poly[j] - poly[i]).normalized()
		var out := Vector3(en.y, -en.x, 0)
		for r in 3:
			var ra: PackedVector2Array = rings[r][0]
			var rb: PackedVector2Array = rings[r + 1][0]
			var za: float = rings[r][1]
			var zb: float = rings[r + 1][1]
			var na := (out + Vector3(0, 0, 0.8)).normalized() if r == 0 else out
			var nb := (out - Vector3(0, 0, 0.8)).normalized() if r == 2 else out
			var ea := 0.6 if r != 1 else 0.0
			var quad := [
				[Vector3(ra[i].x, ra[i].y, za), na, ea], [Vector3(ra[j].x, ra[j].y, za), na, ea],
				[Vector3(rb[j].x, rb[j].y, zb), nb, ea], [Vector3(rb[i].x, rb[i].y, zb), nb, ea],
			]
			for k in [0, 1, 2, 0, 2, 3]:
				var qv: Array = quad[k]
				st.set_normal(qv[1])
				st.set_uv(Vector2(float(i) / n, float(r) / 3.0))
				st.set_color(Color(1, 1, 1, 1.0 - float(qv[2])))
				st.add_vertex(qv[0])
	var m := st.commit()
	_cput(ck, m)
	return m


static func star_poly(points: int, r_out: float, r_in: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in points * 2:
		var a := PI * 0.5 + PI * float(i) / float(points)
		var r := r_out if i % 2 == 0 else r_in
		p.append(Vector2(cos(a), sin(a)) * r)
	return p


static func heart_poly(size: float, steps := 40) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in steps:
		var t := TAU * float(i) / float(steps)
		var x := 16.0 * pow(sin(t), 3)
		var y := 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
		p.append(Vector2(x, y) * size / 32.0)
	p.reverse()
	return p


## Puffy superellipsoid (pillows, cushions, plush parts). power 2 = ellipsoid, higher = boxier.
## puff > 0 thins the rim like a stuffed cushion.
static func blob(size: Vector3, power := 3.0, puff := 0.0, segs := 20) -> ArrayMesh:
	var ck := "bl_%.3f_%.3f_%.3f_%.2f_%.2f_%d" % [size.x, size.y, size.z, power, puff, segs]
	var __hit: Variant = _cget(ck)
	if __hit != null:
		return __hit
	var h := size * 0.5
	var f := func(u: float, v: float) -> Vector3:
		var d := Vector3(cos(v) * cos(u), sin(v), cos(v) * sin(u))
		var s := pow(pow(absf(d.x), power) + pow(absf(d.y), power) + pow(absf(d.z), power), 1.0 / power)
		var q := d / maxf(s, 0.0001)
		var rr := clampf(maxf(absf(q.x), absf(q.z)), 0.0, 1.0)
		q.y *= 1.0 - puff * rr * rr
		return q * h
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := segs / 2
	for i in rings + 1:
		var v := -PI * 0.5 + PI * float(i) / float(rings)
		for j in segs + 1:
			var u := TAU * float(j) / float(segs)
			var p: Vector3 = f.call(u, v)
			var e := 0.002
			var du: Vector3 = f.call(u + e, v) - f.call(u - e, v)
			var dv: Vector3 = f.call(u, clampf(v + e, -PI * 0.5, PI * 0.5)) - f.call(u, clampf(v - e, -PI * 0.5, PI * 0.5))
			var nn := dv.cross(du)
			if nn.length_squared() < 1e-12:
				nn = Vector3(0, signf(v), 0)
			nn = nn.normalized()
			if nn.dot(p) < 0.0:
				nn = -nn
			st.set_normal(nn)
			st.set_uv(Vector2(float(j) / segs, float(i) / rings))
			st.set_color(Color(1, 1, 1, 1))
			st.add_vertex(p)
	var row := segs + 1
	for i in rings:
		for j in segs:
			var a0 := i * row + j
			st.add_index(a0); st.add_index(a0 + 1); st.add_index(a0 + row)
			st.add_index(a0 + 1); st.add_index(a0 + row + 1); st.add_index(a0 + row)
	var m := st.commit()
	_cput(ck, m)
	return m


## Hanging cloth with vertical folds (curtains, drapes). Spans x in [-w/2, w/2], y in [0, h] (top = h).
## Folds are gathered at the top and open towards the hem. tie (0..1, < 0 = none) pinches the cloth
## towards the gather_side edge (-1 left, +1 right) at that height, like a curtain tie-back.
static func cloth(w: float, h: float, folds := 5.0, depth := 1.2, thick := 0.25, tie := -1.0, pinch := 0.45, gather_side := 0.0, xs := 48, ys := 24) -> ArrayMesh:
	var ck := "cl_%.2f_%.2f_%.2f_%.2f_%.2f_%.2f_%.2f_%.1f" % [w, h, folds, depth, thick, tie, pinch, gather_side]
	var __hit: Variant = _cget(ck)
	if __hit != null:
		return __hit
	var anchor := w * 0.5 * gather_side
	var grid: Array = []
	for i in ys + 1:
		var y := h * float(i) / float(ys)
		var g := 0.0
		if tie >= 0.0:
			g = exp(-pow((y / h - tie) / 0.18, 2.0))
		var squeeze := 1.0 - pinch * g
		var open := lerpf(1.0, 0.5, y / h)
		var row: Array = []
		for j in xs + 1:
			var x := -w * 0.5 + w * float(j) / float(xs)
			var ph := x / w * folds * TAU
			var z := (sin(ph) + 0.35 * sin(ph * 2.3 + 1.3)) * depth * open / maxf(squeeze, 0.5)
			row.append(Vector3(anchor + (x - anchor) * squeeze, y, z))
		grid.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [1.0, -1.0]:
		var verts: Array = []
		for i in ys + 1:
			for j in xs + 1:
				var p: Vector3 = grid[i][j]
				var du: Vector3 = grid[i][mini(j + 1, xs)] - grid[i][maxi(j - 1, 0)]
				var dv: Vector3 = grid[mini(i + 1, ys)][j] - grid[maxi(i - 1, 0)][j]
				var nn := du.cross(dv).normalized() * side
				verts.append([p + nn * thick * 0.5, nn, Vector2(float(j) / xs * w * 0.1, p.y * 0.1)])
		var row := xs + 1
		for i in ys:
			for j in xs:
				var a: Array = verts[i * row + j]
				var b: Array = verts[i * row + j + 1]
				var c: Array = verts[(i + 1) * row + j + 1]
				var d: Array = verts[(i + 1) * row + j]
				var order := [a, b, c, a, c, d] if side < 0.0 else [a, c, b, a, d, c]
				for v in order:
					st.set_normal(v[1])
					st.set_uv(v[2])
					st.set_color(Color(1, 1, 1, 1))
					st.add_vertex(v[0])
	st.index()
	var m := st.commit()
	_cput(ck, m)
	return m

## Round tube along a polyline (springs, cords, handles). Not cached unless key given.
static func tube(points: PackedVector3Array, radius: float, sides := 8, key := "") -> ArrayMesh:
	var ck := "tu_%s_%.3f_%d_%d" % [key, radius, sides, hash(points)]
	var __hit: Variant = _cget(ck) if key != "" else null
	if __hit != null:
		return __hit
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := points.size()
	var prev_up := Vector3.UP
	for i in n:
		var t := (points[mini(i + 1, n - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side := t.cross(prev_up)
		if side.length_squared() < 1e-6:
			side = t.cross(Vector3.RIGHT)
		side = side.normalized()
		var up := side.cross(t).normalized()
		prev_up = up
		for j in sides + 1:
			var a := TAU * float(j) / float(sides)
			var nn := (side * cos(a) + up * sin(a))
			st.set_normal(nn)
			st.set_uv(Vector2(float(j) / sides, float(i) / maxf(n - 1, 1)))
			st.set_color(Color(1, 1, 1, 1))
			st.add_vertex(points[i] + nn * radius)
	var row := sides + 1
	for i in n - 1:
		for j in sides:
			var a0 := i * row + j
			st.add_index(a0); st.add_index(a0 + 1); st.add_index(a0 + row)
			st.add_index(a0 + 1); st.add_index(a0 + row + 1); st.add_index(a0 + row)
	var m := st.commit()
	if key != "":
		_cput(ck, m)
	return m


## Flat quad facing +Z mapping a region of an atlas texture (UV rect in 0..1). Printed art, labels.
static func atlas_quad(size: Vector2, region: Rect2) -> ArrayMesh:
	var ck := "aq_%.3f_%.3f_%s" % [size.x, size.y, str(region)]
	var __hit: Variant = _cget(ck)
	if __hit != null:
		return __hit
	var h := size * 0.5
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-h.x, -h.y, 0), Vector3(h.x, -h.y, 0), Vector3(h.x, h.y, 0), Vector3(-h.x, h.y, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	var r := region
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.end.y), Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.position.y)])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cput(ck, m)
	return m


## Rounded box whose six faces each map onto their own atlas rectangle (UV in 0..1 of the atlas).
## faces order: [+X, -X, +Y, -Y, +Z, -Z]. Each face is mapped as seen from outside: u to the
## viewer's right, v downwards, so printed text reads correctly (book covers, spines, labels).
static func uv_box(size: Vector3, r: float, faces: Array) -> ArrayMesh:
	var ck := "uvb_%.3f_%.3f_%.3f_%.3f_%d" % [size.x, size.y, size.z, r, hash(str(faces))]
	var __hit: Variant = _cget(ck)
	if __hit != null:
		return __hit
	var src := rounded_box(size, r)
	var a := src.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uvs := PackedVector2Array()
	uvs.resize(verts.size())
	var h := size * 0.5
	# right / up axes per face, viewed from outside
	var axes := [
		[Vector3(0, 0, -1), Vector3.UP, h.z, h.y], [Vector3(0, 0, 1), Vector3.UP, h.z, h.y],
		[Vector3(1, 0, 0), Vector3(0, 0, -1), h.x, h.z], [Vector3(1, 0, 0), Vector3(0, 0, 1), h.x, h.z],
		[Vector3(1, 0, 0), Vector3.UP, h.x, h.y], [Vector3(-1, 0, 0), Vector3.UP, h.x, h.y],
	]
	for i in verts.size():
		var n := norms[i]
		var an := n.abs()
		var f := 0
		if an.x >= an.y and an.x >= an.z:
			f = 0 if n.x > 0.0 else 1
		elif an.y >= an.z:
			f = 2 if n.y > 0.0 else 3
		else:
			f = 4 if n.z > 0.0 else 5
		var ax: Array = axes[f]
		var u := clampf(0.5 + verts[i].dot(ax[0]) / (2.0 * float(ax[2])), 0.0, 1.0)
		var v := clampf(0.5 - verts[i].dot(ax[1]) / (2.0 * float(ax[3])), 0.0, 1.0)
		var rect: Rect2 = faces[f]
		uvs[i] = rect.position + Vector2(u, v) * rect.size
	a[Mesh.ARRAY_TEX_UV] = uvs
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_cput(ck, m)
	return m


static var _toy_font: Font = null


## Chunky toy lettering as real geometry (embossed block letters, labels). height = cap height.
static func text_mesh(s: String, height: float, depth := 0.3) -> Mesh:
	var ck := "tx_%s_%.3f_%.3f" % [s, height, depth]
	var __hit: Variant = _cget(ck)
	if __hit != null:
		return __hit
	if _toy_font == null:
		var p := "res://assets/fonts/LilitaOne-Regular.ttf"
		_toy_font = load(p) if ResourceLoader.exists(p) else ThemeDB.fallback_font
	var t := TextMesh.new()
	t.text = s
	t.font = _toy_font
	t.font_size = 64
	t.pixel_size = height / 46.0
	t.depth = depth
	t.curve_step = 1.5
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cput(ck, t)
	return t


static func hex_poly(r: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 6:
		var a := TAU * float(i) / 6.0
		p.append(Vector2(cos(a), sin(a)) * r)
	return p


## Flat disc in the XY plane facing +Z, UV-mapped to a square atlas region (clock faces, labels).
static func atlas_disc(radius: float, region: Rect2, segs := 40) -> ArrayMesh:
	var ck := "ad_%.3f_%s" % [radius, str(region)]
	var __hit: Variant = _cget(ck)
	if __hit != null:
		return __hit
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := region.get_center()
	var hs := region.size * 0.5
	for i in segs:
		var a0 := TAU * float(i) / segs
		var a1 := TAU * float(i + 1) / segs
		for p in [Vector2.ZERO, Vector2(cos(a1), sin(a1)), Vector2(cos(a0), sin(a0))]:
			st.set_normal(Vector3.BACK)
			st.set_uv(c + Vector2(p.x * hs.x, -p.y * hs.y))
			st.set_color(Color.WHITE)
			st.add_vertex(Vector3(p.x, p.y, 0) * radius)
	st.index()
	var m := st.commit()
	_cput(ck, m)
	return m


## Beach ball: alternating coloured gores with white polar caps, colours in the vertices (crisp seams).
static func beach_ball(r: float, colors: Array, segs_per_gore := 6, rings := 18) -> ArrayMesh:
	var ck := "bb_%.3f_%s" % [r, str(colors)]
	var __hit: Variant = _cget(ck)
	if __hit != null:
		return __hit
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gores := colors.size()
	var cap := deg_to_rad(74.0)
	# latitude list with the cap boundaries doubled so the colour changes sharply
	var lats: Array = []
	for i in rings + 1:
		lats.append(-PI * 0.5 + PI * float(i) / rings)
	var bands := [[-PI * 0.5, -cap, true], [-cap, cap, false], [cap, PI * 0.5, true]]
	for band in bands:
		var l0: float = band[0]
		var l1: float = band[1]
		var white: bool = band[2]
		var steps := maxi(2, int(round((l1 - l0) / PI * rings)))
		for g in gores:
			var col: Color = Color.WHITE if white else colors[g]
			for i in steps:
				var la := l0 + (l1 - l0) * float(i) / steps
				var lb := l0 + (l1 - l0) * float(i + 1) / steps
				for j in segs_per_gore:
					var u0 := TAU * (float(g) + float(j) / segs_per_gore) / gores
					var u1 := TAU * (float(g) + float(j + 1) / segs_per_gore) / gores
					var p00 := Vector3(cos(la) * cos(u0), sin(la), cos(la) * sin(u0))
					var p01 := Vector3(cos(la) * cos(u1), sin(la), cos(la) * sin(u1))
					var p10 := Vector3(cos(lb) * cos(u0), sin(lb), cos(lb) * sin(u0))
					var p11 := Vector3(cos(lb) * cos(u1), sin(lb), cos(lb) * sin(u1))
					for p in [p00, p01, p10, p01, p11, p10]:
						st.set_normal(p)
						st.set_uv(Vector2(0, 0))
						st.set_color(col)
						st.add_vertex(p * r)
	st.index()
	var m := st.commit()
	_cput(ck, m)
	return m


static func torus(inner: float, outer: float, mat: Material, pos := Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
	var key := "to_%.3f_%.3f" % [inner, outer]
	var m: TorusMesh
	var __hit: Variant = _cget(key)
	if __hit != null:
		m = __hit
	else:
		m = TorusMesh.new()
		m.inner_radius = inner
		m.outer_radius = outer
		m.rings = 32
		m.ring_segments = 12
		_cput(key, m)
	return inst(m, mat, pos, parent)


## Thread-safe cache access (the apartment builds rooms on a worker thread, src/map/house): every read and
## write of _cache goes through these (a recursive Mutex; uncontended it costs ~nothing).
static var _mx := Mutex.new()


static func _cget(k: Variant) -> Variant:
	_mx.lock()
	var v: Variant = _cache.get(k)
	_mx.unlock()
	return v


static func _chas(k: Variant) -> bool:
	_mx.lock()
	var v := _cache.has(k)
	_mx.unlock()
	return v


static func _cput(k: Variant, v: Variant) -> void:
	_mx.lock()
	_cache[k] = v
	_mx.unlock()
