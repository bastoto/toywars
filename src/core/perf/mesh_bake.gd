class_name MeshBake
extends RefCounted
## Baked room builds (docs/HOUSE.md, "Baked merges"). A room's build is deterministic, and most of its
## cost is MeshMerge: every merge reads its source meshes back from the GPU (slow, and a +500 MB working
## set peak on High). So each room's merged meshes are saved once, in build order, and later builds load
## them instead of merging:
##   res://assets/baked/q<quality>/<room>.res   made at export time (house_bake scenario, tools/export.ps1)
##   user://bake/<hash>/q<quality>/<room>.res   made on the first build of a room when the above is missing
## Every merged group carries a signature of its sources (vertex / index counts, transforms, colours): a
## group whose signature differs is merged live (the fallback) and the room's file is written again.
## The files are keyed by a hash of the builder sources (src/map, src/interact/objects, mesh_gen, mats,
## mesh_merge) and the engine version: any change to a builder invalidates them. --no-bake: off.
## One context per thread (the House builds rooms on a worker thread while the main thread may merge
## other things): begin() / end() bracket a room build on the thread that runs it.

const RES_DIR := "res://assets/baked/"
const USER_DIR := "user://bake/"

static var _ctx := {}            ## thread id -> context
const PART_BYTES := 4 * 1048576  ## mesh data per part file (see end())
static var _mx := Mutex.new()
static var _hash := ""
static var _manifest_hash := ""
static var _rig_hash := ""
static var _manifest_rig_hash := ""
static var write_res := false    ## house_bake: write res:// (editor) instead of user://
static var stats := {"hits": 0, "misses": 0, "writes": 0, "load_ms": 0.0}


static func enabled() -> bool:
	return not ("--no-bake" in OS.get_cmdline_user_args()) and DisplayServer.get_name() != "headless"


## Main thread, before any threaded build: the source hash (reads files) and the manifest.
static func warm() -> void:
	if _hash != "":
		return
	var mf := RES_DIR + "manifest.json"
	if FileAccess.file_exists(mf):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(mf))
		if d is Dictionary:
			_manifest_hash = str((d as Dictionary).get("hash", ""))
			_manifest_rig_hash = str((d as Dictionary).get("rig_hash", ""))
	if OS.has_feature("template"):
		# an exported build has no .gd sources to hash: its baked files were made from this very code
		_hash = _manifest_hash if _manifest_hash != "" else "export_" + str(ProjectSettings.get_setting("application/config/version", "0"))
		_rig_hash = _manifest_rig_hash if _manifest_rig_hash != "" else "rexport_" + str(ProjectSettings.get_setting("application/config/version", "0"))
		return
	# toy rigs (RigSkin's disk cache): the pawns, the rig baker and what they build with
	var rparts := PackedStringArray([Engine.get_version_info().string])
	for f in _gd_files("res://src/pawns", true):
		rparts.append(f + ":" + str(FileAccess.get_file_as_string(f).hash()))
	for f in ["res://src/anim/rig_skin.gd", "res://src/core/mesh_gen.gd", "res://src/core/mats.gd", "res://src/core/perf/mesh_lod.gd"]:
		rparts.append(f + ":" + str(FileAccess.get_file_as_string(f).hash()))
	_rig_hash = "%08x" % ("|".join(rparts).hash() & 0xFFFFFFFF)
	var parts := PackedStringArray([Engine.get_version_info().string])
	for dir in ["res://src/map", "res://src/interact/objects", "res://src/interact"]:
		for f in _gd_files(dir, dir != "res://src/interact"):
			parts.append(f + ":" + str(FileAccess.get_file_as_string(f).hash()))
	for f in ["res://src/core/mesh_gen.gd", "res://src/core/mats.gd", "res://src/core/mesh_merge.gd", "res://src/core/perf/mesh_bake.gd"]:
		parts.append(f + ":" + str(FileAccess.get_file_as_string(f).hash()))
	_hash = "%08x" % ("|".join(parts).hash() & 0xFFFFFFFF)


static func rig_hash() -> String:
	warm()
	return _rig_hash


## Where a baked toy rig lives (RigSkin): shipped (export, if made from these sources), else user://.
static func rig_res_path(key: String, q := -1) -> String:
	return RES_DIR + "rigs/q%d/%s.res" % [q if q >= 0 else _quality(), key]


static func rig_user_path(key: String) -> String:
	return USER_DIR + "rigs/%s/q%d/%s.res" % [rig_hash(), _quality(), key]


static func rig_load_path(key: String) -> String:
	warm()
	if _manifest_rig_hash != "" and _manifest_rig_hash == _rig_hash and ResourceLoader.exists(rig_res_path(key)):
		return rig_res_path(key)
	if FileAccess.file_exists(rig_user_path(key)):
		return rig_user_path(key)
	return ""


static func source_hash() -> String:
	warm()
	return _hash


static func _gd_files(dir: String, recursive: bool) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	if recursive:
		for sub in d.get_directories():
			out.append_array(_gd_files(dir.path_join(sub), true))
	out.sort()
	return out


static func _tid() -> int:
	return OS.get_thread_caller_id()


static func _key(kind: String) -> String:
	return "%d:%s" % [_tid(), kind]


static func _quality() -> int:
	return int(Settings.quality)


static func res_path(room: String, q := -1) -> String:
	return RES_DIR + "q%d/%s.res" % [q if q >= 0 else _quality(), room]


static func user_path(room: String) -> String:
	return USER_DIR + "%s/q%d/%s.res" % [source_hash(), _quality(), room]


## Starts recording / replaying the merges of one room build on this thread.
## kind: "merge" (MeshMerge, in the room's static build) or "batch" (WorldBatch chunks / shadow proxies,
## on the main thread): separate counters and files, so the two never mix their calls.
## job (a worker build, House): its "frame" counter is advanced by the main thread every frame, so the
## baked mesh parts load at most one per frame ("throttle"); "cancel" stops the wait.
static func begin(room: String, kind := "merge", job: Dictionary = {}) -> void:
	if not enabled() or _hash == "":
		return
	var t0 := Time.get_ticks_usec()
	if kind != "merge":
		room += "_" + kind
	var ctx := {"room": room, "n": 0, "hits": 0, "misses": 0, "baked": null, "index": {}, "parts": {},
		"job": job, "path": "", "last_frame": -1,
		"out_tags": [], "out_sigs": [], "out_meshes": []}   # (Arrays: packed arrays are copied on access)
	var path := ""
	if not write_res and _manifest_hash == _hash and ResourceLoader.exists(res_path(room)):
		path = res_path(room)
	elif not write_res and FileAccess.file_exists(user_path(room)):
		path = user_path(room)
	if path != "":
		var b: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if b == null:   # (a worker-thread load came back null now and then: once more)
			OS.delay_msec(5)
			b = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		ctx["why"] = "null" if b == null else "hash %s" % str(b.get_meta("hash_key", "-"))
		if b and str(b.get_meta("hash_key", "")) == _hash:
			ctx.baked = b
			ctx.path = path
			var tags: PackedStringArray = b.get_meta("tags", PackedStringArray())
			for i in tags.size():
				ctx.index[tags[i]] = i
	ctx["load_ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	if path != "" and ctx.baked == null:
		print("[bake] %s: %s did not load as a bake of %s (%s)" % [room, path, _hash, ctx.get("why", "?")])
	elif ctx.baked != null and "--bake-debug" in OS.get_cmdline_user_args():
		print("[bake] %s: %d merges from %s" % [room, (ctx.baked.get_meta("tags") as PackedStringArray).size(), path])
	ctx["src"] = path
	_mx.lock()
	_ctx[_key(kind)] = ctx
	stats.load_ms = float(stats.load_ms) + float(ctx.load_ms)
	_mx.unlock()


## Ends this thread's room build; writes the room's file when anything was merged live. Returns
## {hits, misses, load_ms, wrote, src}.
static func end(kind := "merge") -> Dictionary:
	_mx.lock()
	var ctx: Dictionary = _ctx.get(_key(kind), {})
	_ctx.erase(_key(kind))
	stats.hits = int(stats.hits) + int(ctx.get("hits", 0))
	stats.misses = int(stats.misses) + int(ctx.get("misses", 0))
	_mx.unlock()
	if ctx.is_empty():
		return {}
	var wrote := ""
	if int(ctx.misses) > 0 or (write_res and ctx.n > 0):
		# a plain Resource with metadata (a script resource's exported arrays did not come back on load)
		# the meshes go into parts of ~PART_BYTES each (<room>.p<k>.res), loaded one at a time as the
		# build reaches them: a room's meshes all created at once queued ~100 MB of uploads for one frame
		# (a 700-900 ms frame); a part at a time, a streamed build uploads at most one part per frame.
		# The index (<room>.res) holds the tags, signatures and each tag's part.
		var path := res_path(str(ctx.room)) if write_res else user_path(str(ctx.room))
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
		var part_of := PackedInt32Array()
		var cur: Array = []
		var cur_bytes := 0
		var parts := 0
		var err := OK
		var meshes: Array = ctx.out_meshes
		for i in meshes.size():
			cur.append(meshes[i])
			part_of.append(parts)
			cur_bytes += _bytes_of(meshes[i])
			if cur_bytes >= PART_BYTES or i == meshes.size() - 1:
				var pb := Resource.new()
				pb.set_meta("hash_key", _hash)
				pb.set_meta("meshes", cur)
				err = maxi(err, ResourceSaver.save(pb, path.get_basename() + ".p%d.res" % parts, ResourceSaver.FLAG_COMPRESS))
				parts += 1
				cur = []
				cur_bytes = 0
		var b := Resource.new()
		b.set_meta("hash_key", _hash)
		b.set_meta("tags", PackedStringArray(ctx.out_tags))
		b.set_meta("sigs", PackedStringArray(ctx.out_sigs))
		b.set_meta("part_of", part_of)
		b.set_meta("parts", parts)
		err = maxi(err, ResourceSaver.save(b, path, ResourceSaver.FLAG_COMPRESS))
		wrote = path if err == OK else "error %d" % err
		_mx.lock()
		stats.writes = int(stats.writes) + 1
		_mx.unlock()
	return {"hits": ctx.hits, "misses": ctx.misses, "load_ms": snappedf(float(ctx.load_ms), 0.1), "wrote": wrote, "src": ctx.src}


## MeshMerge: the next merge call of this thread's room build (or {} when not baking).
static func next_call(kind := "merge") -> Dictionary:
	if _ctx.is_empty():
		return {}
	_mx.lock()
	var ctx: Dictionary = _ctx.get(_key(kind), {})
	_mx.unlock()
	if ctx.is_empty():
		return {}
	ctx.n = int(ctx.n) + 1
	return ctx


## The baked mesh of group g of the current call, if its signature matches (else null: merge live).
static func lookup(ctx: Dictionary, g: int, sig: String) -> ArrayMesh:
	if ctx.baked == null:
		return null
	var tag := "%d:%d" % [ctx.n, g]
	var i: int = ctx.index.get(tag, -1)
	if i < 0:
		return null
	var b: Resource = ctx.baked
	if (b.get_meta("sigs") as PackedStringArray)[i] != sig:
		if not ctx.has("told"):
			ctx["told"] = true
			print("[bake] %s: %s signature differs (%s, baked %s): merged live" % [ctx.room, tag, sig, (b.get_meta("sigs") as PackedStringArray)[i]])
		return null
	var part := int((b.get_meta("part_of") as PackedInt32Array)[i])
	if not (ctx.parts as Dictionary).has(part):
		# a streamed build waits for the next frame before each part: its mesh uploads are spread
		var job: Dictionary = ctx.job
		if bool(job.get("throttle", false)):
			while int(job.get("frame", 0)) <= int(ctx.last_frame):
				if bool(job.get("cancel", false)):
					return null
				OS.delay_msec(1)
			ctx.last_frame = int(job.get("frame", 0))
		var pp: Resource = ResourceLoader.load(str(ctx.path).get_basename() + ".p%d.res" % part, "", ResourceLoader.CACHE_MODE_IGNORE)
		ctx.parts[part] = pp
	var pr: Resource = ctx.parts[part]
	if pr == null:
		return null
	# the index of this mesh inside its part: the count of earlier tags in the same part
	var first := (b.get_meta("part_of") as PackedInt32Array).find(part)
	return (pr.get_meta("meshes") as Array)[i - first] as ArrayMesh


## Records group g's merged mesh (baked or live) for the room's file.
static func record(ctx: Dictionary, g: int, sig: String, mesh: ArrayMesh, hit: bool) -> void:
	(ctx.out_tags as Array).append("%d:%d" % [ctx.n, g])
	(ctx.out_sigs as Array).append(sig)
	(ctx.out_meshes as Array).append(mesh)
	if hit:
		ctx.hits = int(ctx.hits) + 1
	else:
		ctx.misses = int(ctx.misses) + 1


## What a merged group is made of, without reading any mesh data back: per source, its surface count,
## vertex / index counts, transform and colour. (ArrayMesh keeps these counts on the CPU.)
static func sig_of(list: Array) -> String:
	var parts := PackedStringArray()
	for item in list:
		var mesh: Mesh = item[0]
		var xf: Transform3D = item[1]
		var s := "%d" % mesh.get_surface_count()
		if mesh is ArrayMesh:
			var am := mesh as ArrayMesh
			for k in am.get_surface_count():
				s += ",%d/%d" % [am.surface_get_array_len(k), am.surface_get_array_index_len(k)]
		else:
			s += "," + mesh.get_class() + str(mesh.get_aabb())   # (primitive meshes: their shape)
		var o := xf.origin.snapped(Vector3.ONE * 0.01)
		var b := xf.basis
		s += "@%s|%s|%s|%s" % [o, b.x.snapped(Vector3.ONE * 0.001), b.y.snapped(Vector3.ONE * 0.001), b.z.snapped(Vector3.ONE * 0.001)]
		if item.size() > 2:
			s += "#" + (item[2] as Color).to_html()
		parts.append(s)
	return "%08x" % (";".join(parts).hash() & 0xFFFFFFFF)


## A build that stopped half-way (match ending): forget it, write nothing.
static func end_discard(kind := "merge") -> void:
	_mx.lock()
	_ctx.erase(_key(kind))
	_mx.unlock()


## WorldBatch items ({mesh, surf, xf}, merged into `inv` space): the same kind of signature as sig_of.
static func sig_items(list: Array, inv: Transform3D, tag := "") -> String:
	var parts := PackedStringArray([tag])
	for it: Dictionary in list:
		var mesh: Mesh = it.mesh
		var k := int(it.surf)
		var s := "%d" % k
		if mesh is ArrayMesh:
			s += ",%d/%d" % [(mesh as ArrayMesh).surface_get_array_len(k), (mesh as ArrayMesh).surface_get_array_index_len(k)]
		else:
			s += "," + mesh.get_class() + str(mesh.get_aabb())
		var xf: Transform3D = inv * (it.xf as Transform3D)
		s += "@%s|%s|%s|%s" % [xf.origin.snapped(Vector3.ONE * 0.01), xf.basis.x.snapped(Vector3.ONE * 0.001), xf.basis.y.snapped(Vector3.ONE * 0.001), xf.basis.z.snapped(Vector3.ONE * 0.001)]
		if it.get("vc", false):
			s += "#vc"
		parts.append(s)
	return "%08x" % (";".join(parts).hash() & 0xFFFFFFFF)



## Rough GPU size of a mesh from its counts (no read-back): ~36 bytes a vertex + 4 an index.
static func _bytes_of(m: Variant) -> int:
	if not (m is ArrayMesh):
		return 0
	var am := m as ArrayMesh
	var n := 0
	for k in am.get_surface_count():
		n += am.surface_get_array_len(k) * 36 + am.surface_get_array_index_len(k) * 4
	return n
