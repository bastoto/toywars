class_name RigSkin
extends RefCounted
## Turns a procedural pivot rig (Node3D pivots holding MeshInstance3D parts, built by a pawn's
## _build()) into ONE Skeleton3D + one rigid-skinned mesh (a surface per material).
## Every pivot that carries geometry becomes a bone; every part is 100% weighted to its pivot's bone,
## so the toy still moves like a real articulated plastic figure. Animation code keeps posing the
## Node3D pivots exactly as before and calls sync() to copy their local transforms into the bones.
##
## Why: a pivot rig costs one draw call per (pivot x material) and every moved pivot pushes its
## meshes to the RenderingServer. Skinned, a whole trooper is 1 draw (+1 shadow) however many joints
## it has, and bone poses can be set at render rate (smooth on 144 Hz screens) without fighting
## physics interpolation. Geometry is built once per rig key and shared by every instance (all
## troopers share one mesh); materials stay per instance (team tint, hit flash, glowing eyes).
##
## Hide a part at runtime by setting its pivot's `visible = false` (bone collapses to ~0 scale).
## Meshes tagged with meta "no_skin" are left untouched as separate nodes.

static var _cache := {}
static var readback_us := 0   ## dev: time spent fetching part arrays (--rig-debug)
static var keep_cache := false
static var disk_cache := true      ## baked rigs on disk (MeshBake.rig_*_path): a spawn loads instead of baking
static var write_res := false      ## rig_bake (export): write res://assets/baked/rigs/
static var last_bake := {}         ## dev: the last cache miss (key, ms, disk)   ## High in the apartment (House): kinds stay baked for the match (no re-bake spikes)
static var _jobs := {}           ## rig key -> {sig, task, result}: shared geometry baking on a worker (prewarm)
static var _refs := {}           ## rig key -> live rigs using the cached geometry (freed at 0: story lane, Low memory)
static var _debris_mats: Array[Material] = []   ## colour-batched part materials (wreck pieces keep their colour)

var skeleton: Skeleton3D
var instances: Array[MeshInstance3D] = []
var pivots: Array[Node3D] = []          ## bone i follows pivots[i] (index 0 = root, null)
var pre: Array[Transform3D] = []        ## bone pose = pre[i] * pivots[i].transform
var _has_pre := PackedByteArray()
var slot_mats: Array[Material] = []
var data: Dictionary = {}               ## shared baked data for this rig key
var key := ""

const HIDDEN_SCALE := 0.0005


## A rig using the shared geometry of its key is gone (its pawn freed). When the last one of a key goes,
## the key's baked meshes, skin and LODs are dropped (they are rebuilt, ~once, if the kind comes back):
## a long session no longer keeps every toy kind it ever met (story lane, Low memory budget).
static func release(key: String) -> void:
	if not _refs.has(key):
		return
	var n := int(_refs[key]) - 1
	if n > 0:
		_refs[key] = n
		return
	_refs.erase(key)
	if not keep_cache:
		_cache.erase(key)


## Drops cached kinds nobody uses (keep_cache was on; the match is over).
static func trim_unused() -> void:
	for k in _cache.keys():
		if not _refs.has(k):
			_cache.erase(k)


## Bakes everything under `model`. Returns null when there is nothing to skin.
static func bake(model: Node3D, key: String) -> RigSkin:
	var r := RigSkin.new()
	r.pivots.append(null)
	r.pre.append(Transform3D.IDENTITY)
	r._has_pre.append(0)
	r._parents.append(-1)
	r._rests.append(Transform3D.IDENTITY)
	r._walk(model, 0, Transform3D.IDENTITY)
	if r._parts.is_empty():
		return null
	# signature: same bones, same parts, same meshes -> the cached geometry is valid
	var sig_src := PackedInt32Array(r._parents)
	for p in r._parts:
		sig_src.append(p[0])
		sig_src.append(p[3])
		sig_src.append(int((p[2] as Mesh).get_instance_id() % 1000003))
	var sig := hash(sig_src)
	var cached: Dictionary = _cache.get(key, {})
	if cached.is_empty() or int(cached.sig) != sig:
		var tb := Time.get_ticks_usec()
		var shape := _shape_sig(r)
		cached = _disk_load(key, shape, r)
		var from_disk := not cached.is_empty()
		if not from_disk:
			cached = _build_shared(r._parents, r._rests, r._parts, r._slot_shadow)
			_disk_save(key, shape, cached)
		last_bake = {"key": key, "ms": (Time.get_ticks_usec() - tb) / 1000.0, "disk": from_disk}
		if "--rig-debug" in OS.get_cmdline_user_args():
			print("[rig] %s %s %.0f ms" % [key, "loaded from disk" if from_disk else "baked", (Time.get_ticks_usec() - tb) / 1000.0])
		if "--rig-debug" in OS.get_cmdline_user_args():
			print("[rig] %s shared build %.0f ms (lod total %.0f ms, read-backs total %.0f ms)" % [key, (Time.get_ticks_usec() - tb) / 1000.0, MeshLod.total_ms, readback_us / 1000.0])
		cached["sig"] = sig
		_cache[key] = cached
	r.data = cached
	r.key = key
	_refs[key] = int(_refs.get(key, 0)) + 1
	# nodes
	r.skeleton = Skeleton3D.new()
	r.skeleton.name = "Skin"
	for i in r._parents.size():
		r.skeleton.add_bone("b%d" % i)
	for i in r._parents.size():
		r.skeleton.set_bone_parent(i, r._parents[i])
		r.skeleton.set_bone_rest(i, r._rests[i])
		r.skeleton.set_bone_pose(i, r._rests[i])
	model.add_child(r.skeleton)
	for mi_data: Dictionary in cached.meshes:
		var mi := MeshInstance3D.new()
		mi.mesh = mi_data.mesh
		mi.skin = cached.skin
		mi.cast_shadow = mi_data.shadow
		r.skeleton.add_child(mi)
		mi.skeleton = NodePath("..")
		var surf_slots: PackedInt32Array = mi_data.slots
		for s in surf_slots.size():
			mi.set_surface_override_material(s, r.slot_mats[surf_slots[s]])
		r.instances.append(mi)
	for mi in r._to_free:
		mi.get_parent().remove_child(mi)
		mi.free()
	for mi in r._to_empty:
		mi.mesh = null
	r._to_free.clear()
	r._to_empty.clear()
	r.sync()
	return r


# bake-time scratch
var _parents: Array[int] = []
var _rests: Array[Transform3D] = []
var _parts: Array = []                 ## [bone, xf (bone space), mesh, slot]
var _slot_of := {}
var _slot_shadow: Array[int] = []
var _to_free: Array[MeshInstance3D] = []
var _to_empty: Array[MeshInstance3D] = []


func _walk(node: Node, bone: int, xf: Transform3D) -> void:
	for c in node.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var cxf := xf * mi.transform
			if _skinnable(mi):
				var mat := mi.material_override
				var key := "%d_%d" % [mat.get_instance_id(), mi.cast_shadow]
				var tint := Color.WHITE
				# perf (Switch): colour-batched toy plastic (Mats.toy) of one finish shares ONE slot, the
				# colour baked into the vertex colours like MeshMerge does (fighter toys: 7-9 draws -> 1-2)
				if mat.has_meta("vc_key"):
					key = "vc_%s_%d" % [mat.get_meta("vc_key"), mi.cast_shadow]
					tint = mat.get_meta("vc_color", Color.WHITE)
				if not _slot_of.has(key):
					_slot_of[key] = slot_mats.size()
					slot_mats.append(Mats.batch_base(mat) if mat.has_meta("vc_key") else mat)
					_slot_shadow.append(mi.cast_shadow)
				_parts.append([bone, cxf, mi.mesh, int(_slot_of[key]), tint, mat])
				if mi.get_child_count() == 0:
					_to_free.append(mi)
				else:
					_to_empty.append(mi)
			if mi.get_child_count() > 0:
				_walk(mi, bone, cxf)
		elif c.get_class() == "Node3D":
			var n3 := c as Node3D
			if not _has_geometry(n3):
				continue # a marker (muzzle, wand tip): stays a plain node
			var b := _parents.size()
			_parents.append(bone)
			_rests.append(xf * n3.transform)
			pivots.append(n3)
			pre.append(xf)
			_has_pre.append(0 if xf.is_equal_approx(Transform3D.IDENTITY) else 1)
			_walk(n3, b, Transform3D.IDENTITY)


static func _skinnable(mi: MeshInstance3D) -> bool:
	return mi.mesh != null and mi.material_override != null and not mi.top_level and mi.visible \
		and not mi.has_meta("no_skin") and not mi.has_meta("no_merge") and mi.mesh.get_surface_count() > 0


static func _has_geometry(n: Node) -> bool:
	for c in n.get_children():
		if c is MeshInstance3D and _skinnable(c as MeshInstance3D):
			return true
		if (c is MeshInstance3D or c.get_class() == "Node3D") and _has_geometry(c):
			return true
	return false


## What a rig's shared geometry is made of, stable across runs (no instance ids): bones, parts (bone,
## slot, mesh shape, colour) and slot shadows. Validates a baked rig on disk.
static func _shape_sig(r: RigSkin) -> int:
	var src := PackedInt32Array(r._parents)
	for p in r._parts:
		src.append(p[0])
		src.append(p[3])
		src.append(_mesh_shape(p[2]))
		src.append(int((p[4] as Color).to_rgba32()) if p.size() > 4 else 0)
	for s in r._slot_shadow:
		src.append(s)
	return hash(src)


## A rig baked to disk (skin + skinned meshes with their LODs): loaded instead of _build_shared (60-850 ms
## of GDScript vertex loops and LODs on the main thread). Parts and globals come from this instance.
static func _disk_load(key: String, shape: int, r: RigSkin) -> Dictionary:
	if not disk_cache or write_res or "--no-rig-disk" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		return {}
	var path := MeshBake.rig_load_path(key)
	if path == "":
		return {}
	var res: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if res == null or int(res.get_meta("shape", 0)) != shape:
		return {}
	var meshes: Array = []
	var ms: Array = res.get_meta("meshes", [])
	var slots: Array = res.get_meta("slots", [])
	var shadows: PackedInt32Array = res.get_meta("shadows", PackedInt32Array())
	for i in ms.size():
		meshes.append({"mesh": ms[i], "slots": slots[i], "shadow": shadows[i]})
	var globals: Array[Transform3D] = []
	for i in r._parents.size():
		globals.append(r._rests[i] if r._parents[i] < 0 else globals[r._parents[i]] * r._rests[i])
	return {"skin": res.get_meta("skin"), "meshes": meshes, "parts": r._parts, "globals": globals, "debris": {}}


static func _disk_save(key: String, shape: int, cached: Dictionary) -> void:
	if not disk_cache or "--no-rig-disk" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		return
	var res := Resource.new()
	var ms: Array = []
	var slots: Array = []
	var shadows := PackedInt32Array()
	for d: Dictionary in cached.meshes:
		ms.append(d.mesh)
		slots.append(d.slots)
		shadows.append(int(d.shadow))
	res.set_meta("shape", shape)
	res.set_meta("skin", cached.skin)
	res.set_meta("meshes", ms)
	res.set_meta("slots", slots)
	res.set_meta("shadows", shadows)
	var path := MeshBake.rig_res_path(key) if write_res else MeshBake.rig_user_path(key)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	ResourceSaver.save(res, path, ResourceSaver.FLAG_COMPRESS)


static func _mesh_shape(m: Mesh) -> int:
	var h := m.get_surface_count()
	if m is ArrayMesh:
		for s in (m as ArrayMesh).get_surface_count():
			h = h * 31 + (m as ArrayMesh).surface_get_array_len(s) * 7 + (m as ArrayMesh).surface_get_array_index_len(s)
	else:
		h = h * 31 + hash(m.get_class())
	return h % 1000003


## Bakes the shared geometry of `model`'s rig (a toy built off-tree just for this) on a worker thread, so
## the kind's first real spawn finds it cached: the bake (part arrays + LODs, 60-850 ms) was a main-thread
## frame spike whenever a room with toys streamed in. poll() (main thread, every frame) stores it.
static func prewarm(model: Node3D, key: String) -> bool:
	if _jobs.has(key):
		return true
	var r := RigSkin.new()
	r.pivots.append(null)
	r.pre.append(Transform3D.IDENTITY)
	r._has_pre.append(0)
	r._parents.append(-1)
	r._rests.append(Transform3D.IDENTITY)
	r._walk(model, 0, Transform3D.IDENTITY)
	if r._parts.is_empty():
		return false
	var sig_src := PackedInt32Array(r._parents)
	for p in r._parts:
		sig_src.append(p[0])
		sig_src.append(p[3])
		sig_src.append(int((p[2] as Mesh).get_instance_id() % 1000003))
	var sig := hash(sig_src)
	var cached: Dictionary = _cache.get(key, {})
	if not cached.is_empty() and int(cached.sig) == sig:
		return false
	var job := {"sig": sig, "result": {}}
	var parents := r._parents.duplicate()
	var rests := r._rests.duplicate()
	var parts := r._parts.duplicate()
	var shadow := r._slot_shadow.duplicate()
	job["task"] = WorkerThreadPool.add_task(func() -> void:
		job.result = _build_shared(parents, rests, parts, shadow), false, "rig_prewarm_" + key)
	_jobs[key] = job
	return true


static func is_pending(key: String) -> bool:
	return _jobs.has(key)


## Main thread, every frame (House): stores finished prewarms.
static func poll() -> void:
	for key: String in _jobs.keys():
		var job: Dictionary = _jobs[key]
		if WorkerThreadPool.is_task_completed(int(job.task)):
			WorkerThreadPool.wait_for_task_completion(int(job.task))
			var res: Dictionary = job.result
			if not res.is_empty():
				res["sig"] = job.sig
				_cache[key] = res
			_jobs.erase(key)


## Waits (pumping the RenderingServer: the worker's mesh read-backs need the main thread) for the
## prewarms in flight; at most timeout_ms (House exit).
static func wait_jobs(timeout_ms: int) -> void:
	var t0 := Time.get_ticks_msec()
	for key: String in _jobs.keys():
		var task := int(_jobs[key].task)
		while not WorkerThreadPool.is_task_completed(task) and Time.get_ticks_msec() - t0 < timeout_ms:
			RenderingServer.force_sync()
			OS.delay_msec(1)
		if WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task)
	_jobs.clear()


## Builds the shared skinned mesh(es) + skin for one rig layout.
static func _build_shared(parents: Array[int], rests: Array[Transform3D], parts: Array, slot_shadow: Array[int]) -> Dictionary:
	var globals: Array[Transform3D] = []
	for i in parents.size():
		globals.append(rests[i] if parents[i] < 0 else globals[parents[i]] * rests[i])
	var skin := Skin.new()
	for i in parents.size():
		skin.add_bind(i, globals[i].affine_inverse())
	var slot_list: Array[int] = []
	for p in parts:
		if not slot_list.has(p[3]):
			slot_list.append(p[3])
	# group slots into a shadow-casting mesh and a non-casting one
	var meshes: Array = []
	for cast_pass in [true, false]:
		var am := ArrayMesh.new()
		var slots := PackedInt32Array()
		for slot in slot_list:
			var cast := slot_shadow[slot] != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if cast != cast_pass:
				continue
			var v := PackedVector3Array()
			var n := PackedVector3Array()
			var t := PackedFloat32Array()
			var uv := PackedVector2Array()
			var col := PackedColorArray()
			var b := PackedInt32Array()
			var w := PackedFloat32Array()
			var idx := PackedInt32Array()
			for p in parts:
				if p[3] != slot:
					continue
				var d := _part_arrays(p[2], globals[p[0]] * (p[1] as Transform3D), p[0], v.size(), p[4] if p.size() > 4 else Color.WHITE)
				v.append_array(d.v)
				n.append_array(d.n)
				t.append_array(d.t)
				uv.append_array(d.uv)
				col.append_array(d.c)
				b.append_array(d.b)
				w.append_array(d.w)
				idx.append_array(d.i)
			if v.is_empty():
				continue
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = v
			arr[Mesh.ARRAY_NORMAL] = n
			arr[Mesh.ARRAY_TANGENT] = t
			arr[Mesh.ARRAY_TEX_UV] = uv
			arr[Mesh.ARRAY_COLOR] = col   # MeshGen's edge mask lives in the vertex alpha
			arr[Mesh.ARRAY_BONES] = b
			arr[Mesh.ARRAY_WEIGHTS] = w
			arr[Mesh.ARRAY_INDEX] = idx
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			slots.append(slot)
		if slots.size() > 0:
			am = MeshLod.with_lods(am) # perf (Switch): distance LODs, shared by every instance of the rig
			meshes.append({"mesh": am, "slots": slots,
				"shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_pass else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF})
	return {"skin": skin, "meshes": meshes, "parts": parts, "globals": globals, "debris": {}}


## Vertex data of one part (all surfaces) moved into skeleton space and weighted to `bone`.
static func _part_arrays(mesh: Mesh, mxf: Transform3D, bone: int, base: int, tint := Color.WHITE) -> Dictionary:
	var nb := mxf.basis.inverse().transposed()
	var flip := mxf.basis.determinant() < 0.0
	var v := PackedVector3Array()
	var nout := PackedVector3Array()
	var tout := PackedFloat32Array()
	var uvout := PackedVector2Array()
	var cout := PackedColorArray()
	var iout := PackedInt32Array()
	for s in mesh.get_surface_count():
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var trb := Time.get_ticks_usec()
		var arr: Array
		if mesh is PrimitiveMesh:
			arr = (mesh as PrimitiveMesh).get_mesh_arrays()   # (regenerated on the CPU: no GPU read-back)
		else:
			arr = mesh.surface_get_arrays(s)
		readback_us += Time.get_ticks_usec() - trb
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var count := vs.size()
		if count == 0:
			continue
		var sbase := base + v.size()
		v.append_array(mxf * vs)
		var ns := PackedVector3Array()
		if arr[Mesh.ARRAY_NORMAL] != null:
			ns = arr[Mesh.ARRAY_NORMAL]
		var ts := PackedFloat32Array()
		if arr[Mesh.ARRAY_TANGENT] != null:
			ts = arr[Mesh.ARRAY_TANGENT]
		var has_t := ts.size() == count * 4
		var k0 := nout.size()
		nout.resize(k0 + count)
		tout.resize((k0 + count) * 4)
		for k in count:
			var nn := (nb * ns[k]).normalized() if k < ns.size() else Vector3.UP
			nout[k0 + k] = nn
			var tv: Vector3
			var tw := 1.0
			if has_t:
				tv = (mxf.basis * Vector3(ts[k * 4], ts[k * 4 + 1], ts[k * 4 + 2])).normalized()
				tw = ts[k * 4 + 3]
			else:
				tv = nn.cross(Vector3.UP if absf(nn.y) < 0.95 else Vector3.RIGHT).normalized()
			var o := (k0 + k) * 4
			tout[o] = tv.x
			tout[o + 1] = tv.y
			tout[o + 2] = tv.z
			tout[o + 3] = tw
		var uvs := PackedVector2Array()
		if arr[Mesh.ARRAY_TEX_UV] != null:
			uvs = arr[Mesh.ARRAY_TEX_UV]
		if uvs.size() == count:
			uvout.append_array(uvs)
		else:
			var z := PackedVector2Array()
			z.resize(count)
			uvout.append_array(z)
		var cols := PackedColorArray()
		if arr[Mesh.ARRAY_COLOR] != null:
			cols = arr[Mesh.ARRAY_COLOR]
		if cols.size() == count:
			if tint == Color.WHITE:
				cout.append_array(cols)
			else:
				var c0 := cout.size()
				cout.append_array(cols)
				for k in count:
					var o := cols[k]
					cout[c0 + k] = Color(o.r * tint.r, o.g * tint.g, o.b * tint.b, o.a)
		else:
			var w := PackedColorArray()
			w.resize(count)
			w.fill(Color(tint.r, tint.g, tint.b, 1.0))
			cout.append_array(w)
		var idx := PackedInt32Array()
		if arr[Mesh.ARRAY_INDEX] != null:
			idx = arr[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			idx.resize(count)
			for k in count:
				idx[k] = k
		var i0 := iout.size()
		iout.resize(i0 + idx.size())
		var tri := idx.size() / 3
		for k in tri:
			iout[i0 + k * 3] = idx[k * 3] + sbase
			iout[i0 + k * 3 + 1] = (idx[k * 3 + 2] if flip else idx[k * 3 + 1]) + sbase
			iout[i0 + k * 3 + 2] = (idx[k * 3 + 1] if flip else idx[k * 3 + 2]) + sbase
	var total := v.size()
	var bw := PackedInt32Array()
	bw.resize(total * 4)
	bw.fill(0)
	var ww := PackedFloat32Array()
	ww.resize(total * 4)
	ww.fill(0.0)
	for k in total:
		bw[k * 4] = bone
		ww[k * 4] = 1.0
	return {"v": v, "n": nout, "t": tout, "uv": uvout, "c": cout, "b": bw, "w": ww, "i": iout}


## Copy pivot transforms into bone poses. Call after posing (render frame).
func sync() -> void:
	var n := pivots.size()
	for i in range(1, n):
		var p := pivots[i]
		var xf := p.transform
		if _has_pre[i] != 0:
			xf = pre[i] * xf
		if not p.visible:
			xf.basis = xf.basis.scaled(Vector3.ONE * HIDDEN_SCALE)
		skeleton.set_bone_pose(i, xf)


## Index of the bone driven by `pivot` (-1 if none).
func bone_of(pivot: Node3D) -> int:
	return pivots.find(pivot)


## Wrecked toys: one physical piece per (bone x material), posed like the toy at the moment it broke.
## `spawn` is called with a temporary MeshInstance3D in the tree (freed right after).
func spawn_pieces(spawn: Callable) -> void:
	_spawn(spawn, -1)


## Breaks one part off (the bone of `pivot` and every bone under it) as physical pieces, like
## spawn_pieces (dropped swords, a turret popping off, a hat flying), then hides it on the rig.
func detach(pivot: Node3D, spawn: Callable) -> void:
	var b0 := bone_of(pivot)
	if b0 < 0:
		return
	_spawn(spawn, b0)
	pivot.visible = false


func _in_subtree(b: int, root: int) -> bool:
	while b >= 0:
		if b == root:
			return true
		b = _parents[b] if b < _parents.size() else -1
	return false


func _spawn(spawn: Callable, only_under: int) -> void:
	if skeleton == null or not skeleton.is_inside_tree():
		return
	var deb: Dictionary = data.debris
	if deb.is_empty():
		var groups := {}
		for p in data.parts:
			# x = bone, y = slot, z = colour-batched material (-1: the instance's slot material)
			var vc_mat: Material = p[5] if p.size() > 5 and (p[5] as Material).has_meta("vc_key") else null
			var k := Vector3i(p[0], p[3], _debris_mats.find(vc_mat) if vc_mat else -1)
			if vc_mat and k.z < 0:
				_debris_mats.append(vc_mat)
				k.z = _debris_mats.size() - 1
			if not groups.has(k):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				groups[k] = st
			var mesh: Mesh = p[2]
			for s in mesh.get_surface_count():
				(groups[k] as SurfaceTool).append_from(mesh, s, p[1])
		for k in groups:
			deb[k] = (groups[k] as SurfaceTool).commit()
	var sxf := skeleton.global_transform
	for k: Vector3i in deb:
		if only_under >= 0 and not _in_subtree(k.x, only_under):
			continue
		var bxf := skeleton.get_bone_global_pose(k.x)
		if bxf.basis.get_scale().x < 0.01:
			continue # hidden part
		var mi := MeshInstance3D.new()
		mi.mesh = deb[k]
		mi.material_override = _debris_mats[k.z] if k.z >= 0 else slot_mats[k.y]
		skeleton.add_child(mi)
		mi.global_transform = sxf * bxf
		spawn.call(mi)
		skeleton.remove_child(mi)
		mi.free()


## Render layers for every skinned instance (first-person self-hiding).
func set_layers(layer: int) -> void:
	for mi in instances:
		mi.layers = layer
