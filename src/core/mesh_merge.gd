class_name MeshMerge
extends RefCounted
## Merges every static MeshInstance3D under a node into one mesh per material (fewer draw calls:
## a bookshelf goes from ~80 draws to ~10). Collision shapes, lights and other nodes are untouched.


static func merge(root: Node3D) -> int:
	var groups := {}        ## key -> {mat, shadow, list: [[mesh, xform]]}
	var to_free: Array[Node] = []
	_collect(root, root, Transform3D.IDENTITY, groups, to_free, true)
	var made := 0
	var bake := MeshBake.next_call()   # a room build: baked merges replace the live ones (no read-backs)
	var gi := 0
	for key in groups:
		var g: Dictionary = groups[key]
		if (g.list as Array).size() < 2:
			continue
		var mi := MeshInstance3D.new()
		var sig := MeshBake.sig_of(g.list) if not bake.is_empty() else ""
		var baked: ArrayMesh = MeshBake.lookup(bake, gi, sig) if not bake.is_empty() else null
		if baked:
			mi.mesh = baked
		elif g.has("vc"):
			mi.mesh = merge_vertex_colored(g.list)
		else:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for item in g.list:
				var mesh: Mesh = item[0]
				for s in mesh.get_surface_count():
					st.append_from(mesh, s, item[1])
			mi.mesh = st.commit()
		if not bake.is_empty():
			MeshBake.record(bake, gi, sig, mi.mesh, baked != null)
		gi += 1
		mi.material_override = g.mat
		mi.cast_shadow = g.shadow
		mi.name = "Merged%d" % made
		root.add_child(mi)
		made += 1
		# empty the originals instead of freeing them: they may parent unmerged meshes
		for n in g.nodes:
			(n as MeshInstance3D).mesh = null
	return made


static func _collect(root: Node3D, n: Node, xf: Transform3D, groups: Dictionary, to_free: Array[Node], is_root: bool) -> void:
	for c in n.get_children():
		if c is Pawn or c is Light3D or c is GPUParticles3D or c is RigidBody3D or c.has_meta("no_merge"):
			continue # rigid bodies / animated sub-trees move on their own: merge them separately
		if not (c is Node3D):
			continue
		var c3 := c as Node3D
		var cxf := xf * c3.transform
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.mesh and mi.visible and mi.material_override and not mi.top_level:
				var mat := mi.material_override
				var key := "%d_%d" % [mat.get_instance_id(), mi.cast_shadow]
				var vc := mat.has_meta("vc_key")
				if vc: # colour-batched material: every colour shares one merged draw
					key = "vc_%s_%d" % [mat.get_meta("vc_key"), mi.cast_shadow]
				if not groups.has(key):
					groups[key] = {"mat": Mats.batch_base(mat) if vc else mat, "shadow": mi.cast_shadow, "list": [], "nodes": []}
					if vc:
						groups[key].vc = true
				groups[key].list.append([mi.mesh, cxf, mat.get_meta("vc_color", Color.WHITE)])
				groups[key].nodes.append(mi)
		_collect(root, c, cxf, groups, to_free, false)


## For animated rigs: merges the direct mesh children of every pivot (parts that move together),
## per material. Meshes tagged with meta "no_merge" (animated individually) are left alone.
static func merge_per_pivot(model: Node3D) -> int:
	var made := 0
	var pivots: Array[Node3D] = [model]
	var i := 0
	while i < pivots.size():
		var pv := pivots[i]
		i += 1
		var groups := {}
		for c in pv.get_children():
			if c is MeshInstance3D:
				var mi := c as MeshInstance3D
				if mi.get_child_count() == 0 and mi.mesh and mi.material_override and not mi.has_meta("no_merge") and mi.visible:
					var key := "%d_%d" % [mi.material_override.get_instance_id(), mi.cast_shadow]
					if not groups.has(key):
						groups[key] = []
					groups[key].append(mi)
			elif c is Node3D:
				pivots.append(c)
		for key in groups:
			var list: Array = groups[key]
			if list.size() < 2:
				continue
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for mi: MeshInstance3D in list:
				for s in mi.mesh.get_surface_count():
					st.append_from(mi.mesh, s, mi.transform)
			var merged := MeshInstance3D.new()
			merged.mesh = st.commit()
			merged.material_override = list[0].material_override
			merged.cast_shadow = list[0].cast_shadow
			pv.add_child(merged)
			for mi: MeshInstance3D in list:
				pv.remove_child(mi)
				mi.queue_free()
			made += 1
	return made


## Merges [mesh, xform, colour] items into one surface, baking each item's colour into the vertex
## colours (existing vertex colour rgb is multiplied, alpha = edge mask from MeshGen is kept).
static func merge_vertex_colored(list: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for item in list:
		var mesh: Mesh = item[0]
		var xf: Transform3D = item[1]
		var c: Color = item[2]
		var nxf := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
		for s in mesh.get_surface_count():
			var a := mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n := v.size()
			var base := verts.size()
			verts.append_array(xf * v)
			var nn: Variant = a[Mesh.ARRAY_NORMAL]
			if nn is PackedVector3Array and (nn as PackedVector3Array).size() == n:
				norms.append_array(nxf * (nn as PackedVector3Array))
			else:
				var fill_n := PackedVector3Array()
				fill_n.resize(n)
				fill_n.fill(Vector3.UP)
				norms.append_array(fill_n)
			var uu: Variant = a[Mesh.ARRAY_TEX_UV]
			if uu is PackedVector2Array and (uu as PackedVector2Array).size() == n:
				uvs.append_array(uu)
			else:
				var fill_u := PackedVector2Array()
				fill_u.resize(n)
				uvs.append_array(fill_u)
			var cc: Variant = a[Mesh.ARRAY_COLOR]
			if cc is PackedColorArray and (cc as PackedColorArray).size() == n:
				var src := cc as PackedColorArray
				var start := cols.size()
				cols.append_array(src)
				for i in n:
					var o := src[i]
					cols[start + i] = Color(o.r * c.r, o.g * c.g, o.b * c.b, o.a)
			else:
				var fill_c := PackedColorArray()
				fill_c.resize(n)
				fill_c.fill(Color(c.r, c.g, c.b, 1.0))
				cols.append_array(fill_c)
			var ii: Variant = a[Mesh.ARRAY_INDEX]
			if ii is PackedInt32Array and (ii as PackedInt32Array).size() > 0:
				var src_i := ii as PackedInt32Array
				var start_i := idx.size()
				idx.append_array(src_i)
				for i in src_i.size():
					idx[start_i + i] = src_i[i] + base
			else:
				for i in n:
					idx.append(base + i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out