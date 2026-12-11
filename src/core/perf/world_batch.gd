class_name WorldBatch
extends Node
## Generic post-build draw-call pass for a built world. MapBuilder.build() calls WorldBatch.apply(world)
## at the end, so every map (bedroom, kitchen, bathroom, living room, editor rooms) benefits.
## See docs/PERFORMANCE.md, "Switch 1".
##
## 1. Static batching: every static mesh (room shell, furniture StaticBody3D props, decoration) is merged
##    with the other meshes of the same material into spatial chunks (CELL-sized cells, by item centre),
##    so frustum culling and mesh LOD still work per chunk. Materials that map textures in object space
##    (triplanar wood, fabric prints) only merge meshes that already share one object space, so no
##    texture moves. Toy plastic counts as space-free (its object-space micro-noise is random noise).
## 2. Sleeping-prop batching: movable props (PhysicsProp) are drawn inside chunks of their own while
##    they sleep. When one wakes up, breaks, or a network client receives a new transform for it, its
##    vertices are collapsed out of the chunk (one small vertex-buffer write, no rebuild) and its own
##    meshes are shown again. Props never re-join a chunk.
## 3. Shadow proxies: per cell, one shadows-only mesh holds every opaque static caster whatever its
##    material, and the visible static chunks stop casting: static shadow draws = occupied cells.
## 4. Mesh LODs (MeshLod) on every chunk and proxy: far chunks draw fewer triangles (1 px error).
##
## Nothing is batched when a mesh: is skinned, top-level, under a Pawn / CharacterBody3D / particles /
## a node with meta "no_merge" / a scripted node (other than PhysicsProp), has a material overlay,
## instance transparency, a visibility range, extra render layers, a transparent or billboard material.

const CELL := 48.0                 ## chunk size (units; a trooper is 1.8 tall, the bedroom 144 x 112)
const SHADOW_MAT_COLOR := Color(1, 1, 1)

static var enabled := true         ## tests can turn the pass off (--no-batch)
## Render layer of the static meshes to batch and of the chunks made (the apartment's rooms each sit on
## their own layer, src/map/house; 1 everywhere else). Movable props stay on layer 1.
static var batch_layer := 1
## Keep the MeshGen cache after a pass (the apartment rebuilds rooms as they stream: reloads reuse it).
static var keep_mesh_cache := false
static var last_stats := {}

var _dyn_chunks: Array[Dictionary] = []    ## {mesh: ArrayMesh, mi: MeshInstance3D, aabb: AABB (chunk space), inv: Transform3D}
## body id -> {body, ranges: [{ci, v0, n, verts, norms, lxf}], sources: [[MeshInstance3D, layers]],
##             xf: transform its chunk ranges were written with, batched: bool}
var _bodies := {}
var _watch := {}                            ## awake bodies (server): checked every tick
var _debug := false
var slice_ms := 0.0                         ## apply_sliced: yield to the next frame after this much work
var _slice_t := 0
var worst_slice_ms := 0.0                   ## apply_sliced: longest stretch of work between two yields
var stats := {"detach": 0, "rebatch": 0, "removed": 0}


## Runs the pass on a freshly built world. Returns the batch node (child of root) or null.
static func apply(root: Node3D) -> WorldBatch:
	if not enabled or "--no-batch" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		return null # (a dedicated server draws nothing)
	if Game.match_node == null:
		return null # the menu diorama: a still showcase, not worth the build time (match builds set match_node first)
	var t0 := Time.get_ticks_usec()
	_class_cache.clear()
	var wb := WorldBatch.new()
	wb.name = "WorldBatch"
	root.add_child(wb)
	var lod0 := MeshLod.total_ms
	wb._build(root)
	if not keep_mesh_cache and not ("--keep-mesh-cache" in OS.get_cmdline_user_args()):
		last_stats["trimmed_meshes"] = trim_mesh_cache()
	last_stats["lod_ms"] = snappedf(MeshLod.total_ms - lod0, 0.1)
	last_stats["ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	print("[batch] %s" % str(last_stats))
	return wb


## Same pass spread over frames (the apartment streams rooms in while the game runs, src/map/house):
## yields after `ms` of work. Await it. Same result as apply().
static func apply_sliced(root: Node3D, ms: float) -> WorldBatch:
	if not enabled or "--no-batch" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		return null
	if Game.match_node == null:
		return null
	var t0 := Time.get_ticks_usec()
	_class_cache.clear()
	var wb := WorldBatch.new()
	wb.name = "WorldBatch"
	wb.slice_ms = ms
	wb._slice_t = Time.get_ticks_usec()
	root.add_child(wb)
	var lod0 := MeshLod.total_ms
	wb._slice_t = Time.get_ticks_usec()
	await wb._build(root)
	wb.worst_slice_ms = maxf(wb.worst_slice_ms, (Time.get_ticks_usec() - wb._slice_t) / 1000.0)
	if not keep_mesh_cache and not ("--keep-mesh-cache" in OS.get_cmdline_user_args()):
		last_stats["trimmed_meshes"] = trim_mesh_cache()
	last_stats["lod_ms"] = snappedf(MeshLod.total_ms - lod0, 0.1)
	last_stats["ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	print("[batch] sliced %s" % str(last_stats))
	return wb


func _maybe_yield() -> void:
	if slice_ms <= 0.0 or not is_inside_tree():
		return
	var ms := (Time.get_ticks_usec() - _slice_t) / 1000.0
	if ms >= slice_ms:
		worst_slice_ms = maxf(worst_slice_ms, ms)
		await get_tree().process_frame
		_slice_t = Time.get_ticks_usec()


## Drops procedural meshes that only the MeshGen cache still holds: after merging, the per-part source
## meshes of the room and props are no longer drawn but their vertex buffers stayed resident all match
## (rebuilt on demand: a later build or a book rig regenerates what it needs).
static func trim_mesh_cache() -> int:
	var n := 0
	var hist := {}
	# calibrate: what get_reference_count() reports here for something only a dictionary holds
	var probe := {"p": ArrayMesh.new()}
	var only_dict := _refs(probe, "p")
	MeshGen._mx.lock()   # (the apartment may be building a room on a worker thread)
	for k in MeshGen._cache.keys():
		var c := _refs(MeshGen._cache, k)
		hist[c] = int(hist.get(c, 0)) + 1
		if c > 0 and c <= only_dict:
			MeshGen._cache.erase(k)
			n += 1
	MeshGen._mx.unlock()
	if "--batch-debug" in OS.get_cmdline_user_args():
		print("[batch] mesh cache refcounts: ", hist, " entries ", MeshGen._cache.size())
	return n


static func _refs(d: Dictionary, k: Variant) -> int:
	var r: Variant = d[k]
	if r is RefCounted:
		return (r as RefCounted).get_reference_count()
	return 0


# --- material classification ----------------------------------------------------------------------

const _OK := 0          ## mergeable in any space
const _OBJ := 1         ## reads object-space positions: merge only within one object space
const _NO := 2          ## never batch (transparent, billboard, vertex animation...)

static var _class_cache := {}


static func mat_class(m: Material) -> int:
	if m == null:
		return _NO
	var id := m.get_instance_id()
	if _class_cache.has(id):
		return _class_cache[id]
	var c := _classify(m)
	_class_cache[id] = c
	return c


static func _classify(m: Material) -> int:
	if m.next_pass != null:
		return _NO
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and b.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			return _NO
		if b.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or b.grow or b.use_point_size or b.proximity_fade_enabled:
			return _NO
		if b.uv2_triplanar or b.detail_enabled or b.ao_on_uv2 or b.emission_on_uv2:
			return _NO
		if (b.normal_enabled or b.anisotropy_enabled or b.heightmap_enabled or b.clearcoat_enabled and b.clearcoat_texture != null) and not b.uv1_triplanar:
			return _NO # needs tangents (merged chunks carry position, normal, uv, colour only)
		if b.uv1_triplanar and not b.uv1_world_triplanar:
			return _OBJ
		return _OK
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		if sh == null:
			return _NO
		var code := sh.code
		for bad in ["ALPHA", "UV2", "CUSTOM0", "CUSTOM1", "CUSTOM2", "CUSTOM3", "blend_add", "blend_sub", "blend_mul", "BILLBOARD", "MODELVIEW_MATRIX =", "NODE_POSITION", "MODEL_MATRIX[3]", "INSTANCE_ID", "INSTANCE_CUSTOM", "TIME", "skip_vertex_transform", "world_vertex_coords"]:
			if code.contains(bad):
				return _NO
		if code.contains("NORMAL_MAP") and not code.contains("TANGENT ="):
			return _NO # needs mesh tangents
		if sh == Mats.toy_shader():
			# the Low variant strips every object-space layer (#ifndef LOW): position-free, merges anywhere;
			# the full one orients relief / wear / prints by object-space normals: one object space only
			return _OK if code.contains("#define LOW") else _OBJ
		if sh == Mats.surface_shader() and code.contains("#define LOW"):
			# Low surface shader, mesh-UV print (books, labels, art): every object-space layer (relief,
			# wear, fibres) is stripped and crease darkening is off -> position-free
			var sm := m as ShaderMaterial
			var free: bool = _param(sm, "kind", 0) == 2 and _param(sm, "crease_darken", 0.0) == 0.0 and _param(sm, "pattern", 0) == 0 \
				and not _param(sm, "use_normal", false) and not _param(sm, "use_rough", false)
			if free:
				return _OK
		# shaders that copy the raw (object-space) VERTEX into a varying map in object space, unless the
		# material switches them to world space (surface.gdshader: world_space)
		for dep in ["= VERTEX;", "=VERTEX;"]:
			if code.contains(dep):
				var ws: Variant = (m as ShaderMaterial).get_shader_parameter("world_space")
				return _OK if ws is bool and ws else _OBJ
		return _OK
	return _NO


static func _param(m: ShaderMaterial, name: String, default: Variant) -> Variant:
	var v: Variant = m.get_shader_parameter(name)
	return default if v == null else v


## Cull mode of a material (for shadow proxies): 0 back, 1 front, 2 disabled, -1 unknown.
static func _cull_of(m: Material) -> int:
	if m is BaseMaterial3D:
		return int((m as BaseMaterial3D).cull_mode)
	if m is ShaderMaterial and (m as ShaderMaterial).shader:
		var code := (m as ShaderMaterial).shader.code
		if code.contains("cull_disabled"):
			return 2
		if code.contains("cull_front"):
			return 1
		return 0
	return -1


## Opaque material whose shadow pass is the plain depth pass (no alpha test, no vertex changes).
static func _plain_caster(m: Material) -> bool:
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		return b.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and b.cull_mode == BaseMaterial3D.CULL_BACK
	if m is ShaderMaterial and (m as ShaderMaterial).shader:
		var code := (m as ShaderMaterial).shader.code
		return not code.contains("discard") and not code.contains("shadows_disabled") and _cull_of(m) == 0
	return false


# --- collection --------------------------------------------------------------------------------------

static func _cell_of(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CELL), floori(p.y / CELL), floori(p.z / CELL))


func _collect(n: Node, root_inv: Transform3D, body: PhysicsProp, out: Array) -> void:
	for c in n.get_children():
		if c == self or c is Pawn or c is CharacterBody3D or c is GPUParticles3D or c is CPUParticles3D or c is Light3D \
				or c is Decal or c is ReflectionProbe or c is WorldEnvironment or c.has_meta("no_merge") or c is Camera3D:
			continue
		var b := body
		if c is RigidBody3D:
			if body != null or not (c is PhysicsProp) or (c as RigidBody3D).freeze_mode == RigidBody3D.FREEZE_MODE_STATIC and (c as RigidBody3D).freeze:
				continue # nested bodies / editor-frozen props: leave alone
			b = c as PhysicsProp
		elif c is AnimatableBody3D or c is VehicleBody3D:
			continue
		elif c.get_script() != null and not (c is PhysicsProp):
			continue # scripted nodes may move their children
		if c is MeshInstance3D:
			_add_item(c as MeshInstance3D, root_inv, b, out)
		if c is Node3D and (c as Node3D).top_level:
			continue
		_collect(c, root_inv, b, out)


func _add_item(mi: MeshInstance3D, root_inv: Transform3D, body: PhysicsProp, out: Array) -> void:
	var mesh := mi.mesh
	if mesh == null or not mi.is_visible_in_tree() or mi.top_level or mi.skin != null:
		return
	if mi.material_overlay != null or mi.transparency > 0.0 or mi.visibility_range_end > 0.0 or mi.visibility_range_begin > 0.0:
		return
	if mi.layers != (1 if body != null else batch_layer) or mi.get_script() != null or mesh.get_surface_count() != 1:
		return # (multi-surface meshes stay as they are: a partly merged mesh can't be emptied)
	if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		return
	var xf := root_inv * mi.global_transform
	var surfs: Array = []
	for s in mesh.get_surface_count():
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return
		var mat := mi.get_active_material(s)
		var cls := mat_class(mat)
		if cls == _NO:
			return
		surfs.append([s, mat, cls])
	if surfs.is_empty():
		return
	var center := xf * mesh.get_aabb().get_center()
	for e in surfs:
		var mat: Material = e[1]
		var color := Color.WHITE
		var vc := mat.has_meta("vc_key")
		if vc:
			color = mat.get_meta("vc_color", Color.WHITE)
			mat = Mats.batch_base(mat)
		var space := ""
		if int(e[2]) == _OBJ:
			space = "%s" % [xf]
		out.append({"mi": mi, "surf": int(e[0]), "mesh": mesh, "mat": mat, "color": color, "vc": vc, "xf": xf, "space": space,
			"cast": mi.cast_shadow, "body": body, "cell": _cell_of(center), "obj": int(e[2]) == _OBJ})


# --- build -------------------------------------------------------------------------------------------

## Shadow proxies change what SDFGI voxelizes (it only sees shadow-casting geometry), so on profiles
## with SDFGI (High) the visible chunks keep casting and no proxies are built.
static func use_shadow_proxies() -> bool:
	if "--no-shadow-proxy" in OS.get_cmdline_user_args():
		return false
	return not Settings.sdfgi or Settings.is_mobile_renderer()


func _build(root: Node3D) -> void:
	var proxies_on := use_shadow_proxies()
	var items: Array = []
	_collect(root, root.global_transform.affine_inverse(), null, items)
	var groups := {}
	for it: Dictionary in items:
		var body: PhysicsProp = it.body
		if body != null and it.obj:
			continue # object-space texture on a movable prop: it stays the prop's own mesh
		var key := "%d|%d|%s|%s|%s" % [(it.mat as Material).get_instance_id(), it.cast, it.space, it.cell, "d" if body != null else "s"]
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(it)
	var made_static := 0
	var made_dyn := 0
	var static_items := 0
	var dyn_bodies := {}
	var shadow_src := {}     ## cell -> [[mesh, surf, xf]] for shadow proxies
	var emptied := {}
	for key: String in groups:
		await _maybe_yield()
		# (a prop can break or be freed while the pass yields: drop its items, never cast a freed object)
		var list: Array = (groups[key] as Array).filter(func(it: Dictionary) -> bool:
			return is_instance_valid(it.mi) and (it.body == null or is_instance_valid(it.body)))
		if list.is_empty():
			continue
		var first: Dictionary = list[0]
		var is_dyn := first.body != null
		if list.size() < 2:
			# nothing to merge with; a static caster still moves its shadow into the cell proxy
			if not is_dyn and first.cast == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and _plain_caster(first.mat):
				_add_shadow_src(shadow_src, first)
				if proxies_on:
					(first.mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		var space_xf := Transform3D.IDENTITY
		if first.obj:
			space_xf = first.xf # object-space material: the chunk keeps that space
		var inv := space_xf.affine_inverse()
		# a static chunk of a room build: its merged + LOD mesh may be baked (MeshBake, no read-backs).
		# Dynamic chunks keep their per-prop vertex ranges on the CPU: always merged live.
		var bk := MeshBake.next_call("batch") if not is_dyn else {}
		var bsig := MeshBake.sig_items(list, inv, "c") if not bk.is_empty() else ""
		var baked: ArrayMesh = MeshBake.lookup(bk, 0, bsig) if not bk.is_empty() else null
		var res := {}
		var mesh: ArrayMesh = baked
		if baked == null:
			res = _merge(list, inv, false, is_dyn)
			if res.is_empty():
				continue
			mesh = res.mesh
		var cast: int = first.cast
		var proxied := false
		if not is_dyn and cast == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and _plain_caster(first.mat):
			proxied = proxies_on
			for it: Dictionary in list:
				_add_shadow_src(shadow_src, it)
		if not is_dyn and baked == null:
			mesh = MeshLod.with_lods(mesh)
		if not bk.is_empty():
			MeshBake.record(bk, 0, bsig, mesh, baked != null)
		var mi := MeshInstance3D.new()
		mi.name = ("Dyn%d" if is_dyn else "Chunk%d") % (made_dyn if is_dyn else made_static)
		mi.mesh = mesh
		mi.material_override = first.mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if proxied else cast
		mi.transform = space_xf
		mi.layers = batch_layer
		add_child(mi)
		if is_dyn:
			var ci := _dyn_chunks.size()
			# culling bounds a little larger than the props: props that settle a bit can re-join
			var bounds := mesh.get_aabb().grow(REJOIN_MARGIN)
			mesh.custom_aabb = bounds
			_dyn_chunks.append({"mesh": mesh, "mi": mi, "aabb": bounds, "inv": inv})
			var ranges: Array = res.ranges
			var parts: Array = res.parts
			for i in list.size():
				var it: Dictionary = list[i]
				var body: PhysicsProp = it.body
				var bid := body.get_instance_id()
				if not _bodies.has(bid):
					_bodies[bid] = {"body": body, "ranges": [], "sources": [], "xf": body.global_transform, "batched": true}
				var e: Dictionary = _bodies[bid]
				(e.ranges as Array).append({"ci": ci, "v0": int(ranges[i][0]), "n": int(ranges[i][1]), "verts": parts[i][0], "norms": parts[i][1],
					"lxf": body.global_transform.affine_inverse() * (it.mi as MeshInstance3D).global_transform, "aabb": (it.mesh as Mesh).get_aabb()})
				if not (e.sources as Array).has(it.mi):
					(e.sources as Array).append(it.mi)
				dyn_bodies[bid] = true
			made_dyn += 1
		else:
			for it: Dictionary in list:
				emptied[it.mi] = true
			static_items += list.size()
			made_static += 1
	# static sources: drop their meshes (the node stays: it may parent other things)
	for m in emptied:
		if is_instance_valid(m):
			(m as MeshInstance3D).mesh = null
	# dynamic sources: hidden while batched (render layers 0: no camera, no shadow, no probe)
	for bid: int in _bodies.keys():
		var e: Dictionary = _bodies[bid]
		if not is_instance_valid(e.body):
			_bodies.erase(bid)   # (broke while the pass yielded)
			continue
		var keep: Array = []
		for mi in (e.sources as Array).filter(func(x: Variant) -> bool: return is_instance_valid(x)):
			keep.append([mi, mi.layers])
			mi.layers = 0
		e.sources = keep
		var body: PhysicsProp = e.body
		if Game.is_authority():
			body.sleeping_state_changed.connect(_on_sleep_changed.bind(bid)) # clients: PhysicsProp.net_set
		body.tree_exiting.connect(_on_body_exit.bind(bid))
		body.set_meta(&"tt_batch", self)
	_debug = "--batch-debug" in OS.get_cmdline_user_args()
	set_physics_process(false)
	var cells: Vector2i = await _build_cells(shadow_src, proxies_on, use_occluders())
	last_stats = {"items": items.size(), "static_chunks": made_static, "static_items": static_items, "dyn_chunks": made_dyn,
		"dyn_bodies": dyn_bodies.size(), "shadow_proxies": cells.x, "occluders": cells.y}


func _add_shadow_src(shadow_src: Dictionary, it: Dictionary) -> void:
	var k := "%s" % [it.cell]
	if not shadow_src.has(k):
		shadow_src[k] = []
	(shadow_src[k] as Array).append(it)


## Occlusion culling (Godot's raycast occlusion, Embree): the opaque static casters of each cell become
## an ArrayOccluder3D with their exact triangles (never larger than what is drawn, so nothing visible
## can be culled). Viewports enable it in Settings.apply_viewport (game views). OFF by default: in the
## bedroom it removed ~7 % of the draws in split-screen but cost +0.3 ms render CPU per view (measured,
## docs/PERFORMANCE.md); turn on rendering/occlusion_culling/use_occlusion_culling for big, walled maps.
static func use_occluders() -> bool:
	return not ("--no-occlusion" in OS.get_cmdline_user_args()) and bool(ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling", false))


## Per cell, all opaque static casters merged (positions only): a shadows-only proxy (when on) and an
## occluder (when on). Returns Vector2i(proxies, occluders).
func _build_cells(shadow_src: Dictionary, proxies_on: bool, occluders_on: bool) -> Vector2i:
	var n := Vector2i.ZERO
	if not proxies_on and not occluders_on:
		return n
	var mat := Mats.matte(SHADOW_MAT_COLOR) # an existing lit variant: no new shader for the shadow pass
	for k: String in shadow_src:
		await _maybe_yield()
		var list: Array = shadow_src[k]
		# a baked shadow proxy (MeshBake) when no occluder needs this cell's triangles on the CPU
		var bk := MeshBake.next_call("batch") if proxies_on and not occluders_on else {}
		var bsig := MeshBake.sig_items(list, Transform3D.IDENTITY, "p") if not bk.is_empty() else ""
		var baked: ArrayMesh = MeshBake.lookup(bk, 0, bsig) if not bk.is_empty() else null
		var res := {}
		if baked == null:
			res = _merge(list, Transform3D.IDENTITY, true)
			if res.is_empty():
				continue
		if proxies_on:
			var mi := MeshInstance3D.new()
			mi.name = "Shadow%d" % n.x
			mi.mesh = baked if baked else MeshLod.with_lods(res.mesh)
			if not bk.is_empty():
				MeshBake.record(bk, 0, bsig, mi.mesh, baked != null)
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED # (SDFGI: the visible chunks carry the albedo)
			mi.layers = batch_layer
			add_child(mi)
			n.x += 1
		if occluders_on:
			var occ := ArrayOccluder3D.new()
			occ.set_arrays(res.verts, res.idx)
			var oi := OccluderInstance3D.new()
			oi.name = "Occluder%d" % n.y
			oi.occluder = occ
			add_child(oi)
			n.y += 1
	return n


## Merges items (mesh surfaces with transforms into `inv` space) into one indexed surface.
## Returns {mesh, ranges: [[first vertex, count] per item]} or {} when empty.
## positions_only: shadow proxy (vertex + normal + index only).
static func _merge(list: Array, inv: Transform3D, positions_only := false, keep_parts := false) -> Dictionary:
	var parts: Array = []        ## keep_parts: per item [mesh-space vertices, mesh-space normals]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var ranges: Array = []
	var want_uv := false
	var want_col := false
	if not positions_only:
		for it: Dictionary in list:
			var fmt: int = (it.mesh as ArrayMesh).surface_get_format(int(it.surf)) if it.mesh is ArrayMesh else Mesh.ARRAY_FORMAT_TEX_UV
			if fmt & Mesh.ARRAY_FORMAT_TEX_UV:
				want_uv = true
			if fmt & Mesh.ARRAY_FORMAT_COLOR or it.vc:
				want_col = true
	for it: Dictionary in list:
		var mesh: Mesh = it.mesh
		var a := mesh.surface_get_arrays(int(it.surf))
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n := v.size()
		var base := verts.size()
		if n == 0:
			ranges.append([base, 0])
			parts.append([PackedVector3Array(), PackedVector3Array()])
			continue
		var xf: Transform3D = inv * (it.xf as Transform3D)
		verts.append_array(xf * v)
		var flip := xf.basis.determinant() < 0.0
		# normals for every mesh, shadow proxies included (the shadow pass offsets casters along them)
		var nxf := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
		var nn: Variant = a[Mesh.ARRAY_NORMAL]
		var src_n := PackedVector3Array()
		if nn is PackedVector3Array and (nn as PackedVector3Array).size() == n:
			src_n = nn
		else:
			src_n.resize(n)
			src_n.fill(Vector3.UP)
		norms.append_array(nxf * src_n)
		if keep_parts:
			parts.append([v, src_n])
		if not positions_only:
			if want_uv:
				var uu: Variant = a[Mesh.ARRAY_TEX_UV]
				if uu is PackedVector2Array and (uu as PackedVector2Array).size() == n:
					uvs.append_array(uu)
				else:
					var fill_u := PackedVector2Array()
					fill_u.resize(n)
					uvs.append_array(fill_u)
			if want_col:
				var c: Color = it.color
				var cc: Variant = a[Mesh.ARRAY_COLOR]
				if cc is PackedColorArray and (cc as PackedColorArray).size() == n:
					var src := cc as PackedColorArray
					if c == Color.WHITE:
						cols.append_array(src)
					else:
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
		var start_i := idx.size()
		if ii is PackedInt32Array and (ii as PackedInt32Array).size() > 0:
			var src_i := ii as PackedInt32Array
			var m := src_i.size()
			idx.resize(start_i + m)
			if flip:
				for t in range(0, m - 2, 3):
					idx[start_i + t] = src_i[t] + base
					idx[start_i + t + 1] = src_i[t + 2] + base
					idx[start_i + t + 2] = src_i[t + 1] + base
			else:
				for i in m:
					idx[start_i + i] = src_i[i] + base
		else:
			idx.resize(start_i + n)
			for i in n:
				idx[start_i + i] = base + (i - i % 3 + (3 - i % 3) if flip and i % 3 != 0 else i)
		ranges.append([base, n])
	if verts.is_empty() or idx.is_empty():
		return {}
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	if not positions_only:
		if want_uv:
			arrays[Mesh.ARRAY_TEX_UV] = uvs
		if want_col:
			arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {"mesh": out, "ranges": ranges, "parts": parts, "verts": verts, "idx": idx}


# --- sleeping props ------------------------------------------------------------------------------------
# A batched prop is drawn by its chunk at transform e.xf. States:
#   batched   its own meshes hidden, chunk range valid
#   detached  chunk range collapsed (zero positions = degenerate triangles), its own meshes shown
# Server: a prop that wakes is watched every tick and detaches as soon as it really moves; when it falls
# asleep again inside its chunk's bounds, its range is rewritten at the new transform and it re-joins
# (props settling at match start, books knocked over and shut again...). Clients detach on the first
# replicated move. Broken props leave for good.

const MOVE_EPS := 0.004              ## units (0.1 mm): far below a pixel even right next to the camera
const TURN_EPS := 0.0002             ## radians
const REJOIN_MARGIN := 2.0           ## chunk bounds are grown by this much (units)


## A prop leaves: broken / fell out (queued for deletion) -> take it out of its chunks. When the whole
## world is being freed (scene change) there is nothing to update.
func _on_body_exit(bid: int) -> void:
	var e: Dictionary = _bodies.get(bid, {})
	if e.is_empty():
		return
	if is_instance_valid(e.body) and (e.body as Node).is_queued_for_deletion():
		_detach(bid)
		_forget(bid)
		stats.removed += 1


func _on_sleep_changed(bid: int) -> void:
	var e: Dictionary = _bodies.get(bid, {})
	if e.is_empty() or not is_instance_valid(e.body):
		return
	var body: PhysicsProp = e.body
	if not body.sleeping:
		_watch[bid] = true
		_pending.erase(bid)
		set_physics_process(true)
		return
	_watch.erase(bid)
	if e.batched and _moved(e):
		_detach(bid)
	if not e.batched:
		# re-joining rewrites the prop's vertices (a script loop per vertex): a pile that falls asleep on the
		# same frame cost 60-90 ms in one go. Queued, a couple per tick; until its turn the prop draws itself.
		_pending[bid] = true
		set_physics_process(true)


const REJOIN_PER_TICK := 2
const DETACH_PER_TICK := 32
var _pending := {}                   ## body id -> true: asleep, waiting to re-join its chunk


func _physics_process(_delta: float) -> void:
	var out := 0
	for bid: int in _watch.keys():
		var e: Dictionary = _bodies.get(bid, {})
		if e.is_empty() or not is_instance_valid(e.body):
			_watch.erase(bid)
		elif e.batched and _moved(e):
			_detach(bid)
			out += 1
			if out >= DETACH_PER_TICK:
				break   # (a blast that wakes a whole room: the rest leave their chunk on the next ticks)
	var done := 0
	for bid: int in _pending.keys():
		if done >= REJOIN_PER_TICK:
			break
		_pending.erase(bid)
		var e: Dictionary = _bodies.get(bid, {})
		if e.is_empty() or not is_instance_valid(e.body) or not (e.body as PhysicsProp).sleeping:
			continue   # gone, or awake again: it will ask again when it sleeps
		_rejoin(bid)
		done += 1
	if _watch.is_empty() and _pending.is_empty():
		set_physics_process(false)


func _moved(e: Dictionary) -> bool:
	var a: Transform3D = e.xf
	var b := (e.body as Node3D).global_transform
	if a.origin.distance_to(b.origin) > MOVE_EPS:
		return true
	var q := a.basis.get_rotation_quaternion().inverse() * b.basis.get_rotation_quaternion()
	return absf(q.get_angle()) > TURN_EPS


## Network clients: the server moved a batched prop (PhysicsProp.net_set calls this).
static func prop_moved(body: PhysicsProp) -> void:
	var wb: Variant = body.get_meta(&"tt_batch", null)
	if wb is WorldBatch and is_instance_valid(wb):
		(wb as WorldBatch)._detach(body.get_instance_id())


## Collapses a body's vertices out of its chunks and shows its own meshes.
func _detach(bid: int) -> void:
	var e: Dictionary = _bodies.get(bid, {})
	if e.is_empty() or not e.batched:
		return
	e.batched = false
	stats.detach += 1
	if _debug and is_instance_valid(e.body):
		print("[batch] detach %s moved %.4f t=%d" % [(e.body as Node).name, (e.xf as Transform3D).origin.distance_to((e.body as Node3D).global_position), Engine.get_physics_frames()])
	for r: Dictionary in e.ranges:
		var ch: Dictionary = _dyn_chunks[int(r.ci)]
		var mesh: ArrayMesh = ch.mesh
		if int(r.n) <= 0 or not is_instance_valid(mesh):
			continue
		var zeros := PackedByteArray()
		zeros.resize(int(r.n) * 12)
		zeros.fill(0)
		# positions are their own stream (12 bytes each), normals follow in a block of their own
		RenderingServer.mesh_surface_update_vertex_region(mesh.get_rid(), 0, int(r.v0) * 12, zeros)
	for src: Array in e.sources:
		if is_instance_valid(src[0]):
			(src[0] as MeshInstance3D).layers = int(src[1])


## Server: a detached prop fell asleep. If it rests inside its chunks' bounds and shows its plain
## meshes (not an open book rig...), rewrite its ranges at the new transform and hide its meshes again.
func _rejoin(bid: int) -> void:
	var e: Dictionary = _bodies.get(bid, {})
	if e.is_empty() or e.batched or not is_instance_valid(e.body):
		return
	var body: PhysicsProp = e.body
	if body.broken:
		return
	for src: Array in e.sources:
		var mi: MeshInstance3D = src[0]
		if not is_instance_valid(mi) or not mi.is_visible_in_tree() or mi.mesh == null:
			return
	var bxf := body.global_transform
	var writes: Array = []
	for r: Dictionary in e.ranges:
		var ch: Dictionary = _dyn_chunks[int(r.ci)]
		var xf: Transform3D = (ch.inv as Transform3D) * bxf * (r.lxf as Transform3D)
		if not (ch.aabb as AABB).encloses(xf * (r.aabb as AABB)):
			return # rolled away from its chunk: stays on its own
		var n: int = r.n
		if n <= 0:
			continue
		var cm: ArrayMesh = ch.mesh
		if RenderingServer.mesh_surface_get_format_vertex_stride(cm.surface_get_format(0), cm.surface_get_array_len(0)) != 12:
			return # unexpected vertex layout (compressed?): stays detached
		var pos := (xf * (r.verts as PackedVector3Array)).to_byte_array()
		var nrm := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * (r.norms as PackedVector3Array)
		writes.append([ch, r, pos, nrm])
	for w: Array in writes:
		var ch: Dictionary = w[0]
		var r: Dictionary = w[1]
		var mesh: ArrayMesh = ch.mesh
		var fmt: int = mesh.surface_get_format(0)
		var total := mesh.surface_get_array_len(0)
		var n: int = r.n
		var stride := RenderingServer.mesh_surface_get_format_vertex_stride(fmt, total)
		var nstride := RenderingServer.mesh_surface_get_format_normal_tangent_stride(fmt, total)
		var noff := RenderingServer.mesh_surface_get_format_offset(fmt, total, Mesh.ARRAY_NORMAL)
		if stride != 12 or nstride < 4:
			continue # (checked above)
		RenderingServer.mesh_surface_update_vertex_region(mesh.get_rid(), 0, int(r.v0) * 12, w[2])
		# normals: octahedral, two unorm16 per vertex (RenderingServer's uncompressed layout)
		var nrm: PackedVector3Array = w[3]
		var nb := PackedByteArray()
		nb.resize(n * nstride)
		nb.fill(0)
		for i in n:
			var o := nrm[i].normalized().octahedron_encode()
			nb.encode_u16(i * nstride, clampi(int(o.x * 65535.0), 0, 65535))
			nb.encode_u16(i * nstride + 2, clampi(int(o.y * 65535.0), 0, 65535))
		RenderingServer.mesh_surface_update_vertex_region(mesh.get_rid(), 0, noff + int(r.v0) * nstride, nb)
	for src: Array in e.sources:
		(src[0] as MeshInstance3D).layers = 0
	e.xf = bxf
	e.batched = true
	stats.rebatch += 1
	if _debug:
		print("[batch] rejoin %s t=%d" % [body.name, Engine.get_physics_frames()])


func _forget(bid: int) -> void:
	var e: Dictionary = _bodies.get(bid, {})
	_watch.erase(bid)
	_bodies.erase(bid)
	if e.is_empty() or not is_instance_valid(e.body):
		return
	var b := e.body as PhysicsProp
	for con in b.sleeping_state_changed.get_connections() + b.tree_exiting.get_connections():
		var cb: Callable = con.callable
		if cb.get_object() == self:
			(con.signal as Signal).disconnect(cb)
	b.remove_meta(&"tt_batch")


## How many props are drawn from chunks right now (tests).
func batched_bodies() -> int:
	var n := 0
	for bid: int in _bodies:
		if (_bodies[bid] as Dictionary).batched:
			n += 1
	return n
