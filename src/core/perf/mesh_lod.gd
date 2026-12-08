class_name MeshLod
extends RefCounted
## Automatic mesh LODs for procedural geometry, generated once at build time with the engine's own
## simplifier (ImporterMesh.generate_lods = meshoptimizer, what the glTF importer uses). The renderer
## then picks a LOD per surface from its on-screen geometric error: Viewport.mesh_lod_threshold
## (default 1 px) keeps every switch below one pixel of error, so LODs don't pop. Split-screen panes
## are smaller, so they automatically draw coarser LODs. Directional shadows use the camera's LOD.
## See docs/PERFORMANCE.md, "Switch 1".

const MIN_TRIS := 200               ## below this a mesh is not worth simplifying
const NORMAL_MERGE_ANGLE := 60.0    ## same as the scene importer default
const NORMAL_SPLIT_ANGLE := 25.0

static var enabled := true
static var total_ms := 0.0
static var meshes_done := 0
static var tris_in := 0


static func tri_count(mesh: Mesh) -> int:
	var n := 0
	if mesh is ArrayMesh:
		var am := mesh as ArrayMesh
		for s in am.get_surface_count():
			var ic := am.surface_get_array_index_len(s)
			n += (ic if ic > 0 else am.surface_get_array_len(s)) / 3
	return n


## Returns a copy of `mesh` with LODs (or `mesh` itself when it is too small / already has LODs).
## Vertex order is not preserved: never use on meshes whose vertex ranges are tracked (WorldBatch dyn).
static func with_lods(mesh: ArrayMesh) -> ArrayMesh:
	if not enabled or mesh == null or "--no-lod" in OS.get_cmdline_user_args():
		return mesh
	var tris := tri_count(mesh)
	if tris < MIN_TRIS:
		return mesh
	var t0 := Time.get_ticks_usec()
	var im := ImporterMesh.new()
	for s in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return mesh
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s), [], {}, mesh.surface_get_material(s), mesh.surface_get_name(s))
	im.generate_lods(NORMAL_MERGE_ANGLE, NORMAL_SPLIT_ANGLE, [])
	var out := im.get_mesh()
	if out == null:
		return mesh
	if mesh.custom_aabb.has_volume():
		out.custom_aabb = mesh.custom_aabb
	total_ms += (Time.get_ticks_usec() - t0) / 1000.0
	meshes_done += 1
	tris_in += tris
	return out
