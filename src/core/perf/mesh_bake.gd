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
static var _pre := {}            ## path -> bake loaded ahead on the main thread (prefetch)
static var _mx := Mutex.new()
static var _hash := ""
static var _manifest_hash := ""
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
	if OS.has_feature("template"):
		# an exported build has no .gd sources to hash: its baked files were made from this very code
		_hash = _manifest_hash if _manifest_hash != "" else "export_" + str(ProjectSettings.get_setting("application/config/version", "0"))
		return
	var parts := PackedStringArray([Engine.get_version_info().string])
	for dir in ["res://src/map", "res://src/interact/objects", "res://src/interact"]:
		for f in _gd_files(dir, dir != "res://src/interact"):
			parts.append(f + ":" + str(FileAccess.get_file_as_string(f).hash()))
	for f in ["res://src/core/mesh_gen.gd", "res://src/core/mats.gd", "res://src/core/mesh_merge.gd", "res://src/core/perf/mesh_bake.gd"]:
		parts.append(f + ":" + str(FileAccess.get_file_as_string(f).hash()))
	_hash = "%08x" % ("|".join(parts).hash() & 0xFFFFFFFF)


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
static func begin(room: String, kind := "merge") -> void:
	if not enabled() or _hash == "":
		return
	var t0 := Time.get_ticks_usec()
	if kind != "merge":
		room += "_" + kind
	var ctx := {"room": room, "n": 0, "hits": 0, "misses": 0, "baked": null, "index": {},
		"out_tags": [], "out_sigs": [], "out_meshes": []}   # (Arrays: packed arrays are copied on access)
	var path := ""
	if not write_res and _manifest_hash == _hash and ResourceLoader.exists(res_path(room)):
		path = res_path(room)
	elif not write_res and FileAccess.file_exists(user_path(room)):
		path = user_path(room)
	if path != "":
		_mx.lock()
		var pre: Resource = _pre.get(path, null)
		_pre.erase(path)
		_mx.unlock()
		var b: Resource = pre if pre else ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		ctx["why"] = "null" if b == null else "hash %s" % str(b.get_meta("hash_key", "-"))
		if b and str(b.get_meta("hash_key", "")) == _hash:
			ctx.baked = b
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
		var b := Resource.new()
		b.set_meta("hash_key", _hash)
		b.set_meta("tags", PackedStringArray(ctx.out_tags))
		b.set_meta("sigs", PackedStringArray(ctx.out_sigs))
		b.set_meta("meshes", (ctx.out_meshes as Array).duplicate())
		var path := res_path(str(ctx.room)) if write_res else user_path(str(ctx.room))
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
		var err := ResourceSaver.save(b, path, ResourceSaver.FLAG_COMPRESS)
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
	return (b.get_meta("meshes") as Array)[i] as ArrayMesh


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


## Main thread, before a room build starts on a worker: loads its bake file here (ResourceLoader.load
## on the worker came back null now and then while the main thread was loading too). ~10-25 ms.
static func prefetch(room: String, kind := "merge") -> void:
	if not enabled() or _hash == "" or write_res:
		return
	if kind != "merge":
		room += "_" + kind
	var path := ""
	if _manifest_hash == _hash and ResourceLoader.exists(res_path(room)):
		path = res_path(room)
	elif FileAccess.file_exists(user_path(room)):
		path = user_path(room)
	if path == "":
		return
	var b: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if b:
		_mx.lock()
		_pre[path] = b
		_mx.unlock()
