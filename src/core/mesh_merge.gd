class_name MeshMerge
extends RefCounted
## Merges every static MeshInstance3D under a node into one mesh per material (fewer draw calls:
## a bookshelf goes from ~80 draws to ~10). Collision shapes, lights and other nodes are untouched.


static func merge(root: Node3D) -> int:
	var groups := {}        ## key -> {mat, shadow, list: [[mesh, xform]]}
	var to_free: Array[Node] = []
	_collect(root, root, Transform3D.IDENTITY, groups, to_free, true)
	var made := 0
	for key in groups:
		var g: Dictionary = groups[key]
		if (g.list as Array).size() < 2:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for item in g.list:
			var mesh: Mesh = item[0]
			for s in mesh.get_surface_count():
				st.append_from(mesh, s, item[1])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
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
		if c is Pawn or c is Light3D or c is GPUParticles3D or c is RigidBody3D:
			continue # rigid bodies move on their own: merge them separately
		if not (c is Node3D):
			continue
		var c3 := c as Node3D
		var cxf := xf * c3.transform
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.mesh and mi.visible and mi.material_override and not mi.top_level:
				var key := "%d_%d" % [mi.material_override.get_instance_id(), mi.cast_shadow]
				if not groups.has(key):
					groups[key] = {"mat": mi.material_override, "shadow": mi.cast_shadow, "list": [], "nodes": []}
				groups[key].list.append([mi.mesh, cxf])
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