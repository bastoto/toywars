extends Node
## Autoload "Dev": scripted test scenarios + screenshots, driven from the command line:
##   godot --path . -- --scenario=room --shots=C:/path/out [--timeout=90]
## Scenario functions live in src/dev/scenarios.gd. The process quits when the scenario ends.

var args := {}
var shots_dir := ""
var scenario := ""
var log_lines: Array[String] = []
var exit_code := 0            ## scenarios may set this (e.g. the memory budget check sets 4 on FAIL)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	scenario = str(args.get("scenario", ""))
	if scenario == "":
		return
	shots_dir = str(args.get("shots", ProjectSettings.globalize_path("res://shots")))
	DirAccess.make_dir_recursive_absolute(shots_dir)
	var timeout := float(args.get("timeout", "120"))
	get_tree().create_timer(timeout, true, false, true).timeout.connect(func() -> void:
		log_line("TIMEOUT after %.0fs" % timeout)
		_finish(2))
	_run.call_deferred()
	var mon := Timer.new()
	mon.wait_time = 2.5
	mon.process_mode = Node.PROCESS_MODE_ALWAYS
	mon.timeout.connect(_monitor)
	add_child(mon)
	mon.start()
	# heartbeat from a thread of its own: a stuck main loop still leaves a trail (budget, story, --heartbeat)
	if scenario.begins_with("budget") or scenario.begins_with("story") or scenario.begins_with("house_story") or args.has("heartbeat"):
		_hb_thread = Thread.new()
		_hb_thread.start(_heartbeat)


## Memory/object census every 2.5 s, so leaks show up in the log. Also an in-process hard limit.
## ws = process working set (Windows, sampled by a background `tasklist`), mem = Godot static allocator.
func _monitor() -> void:
	if _quitting:
		return
	ws_refresh()
	var mem_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var m := Game.match_node
	var fx := m.fx_root.get_child_count() if m else 0
	var pr := m.proj_root.get_child_count() if m else 0
	var pw := m.pawns_root.get_child_count() if m else 0
	log_line("mem=%.0fMB ws=%.0fMB vid=%.0fMB tex=%.0fMB buf=%.0fMB draws=%d prims=%dk objs=%d nodes=%d orphans=%d res=%d pipes=%d | fx=%d proj=%d pawns=%d fps=%d" % [
		mem_mb, ws_mb, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0, Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		snapshot().pipelines, fx, pr, pw, Engine.get_frames_per_second()])
	_track_peaks(mem_mb)
	_hb_note()
	if m and args.has("botlog"):
		for p in m.participants:
			if p.is_bot and p.controller is BotController:
				var bc := p.controller as BotController
				var pos: Vector3 = p.pawn.global_position if p.pawn and is_instance_valid(p.pawn) else Vector3.INF
				log_line("  %s t%d %s pos=%s goal=%s(%s) path=%d/%d tgt=%s" % [p.name, p.team, p.pawn.kind if p.pawn else "dead",
					str(pos.snapped(Vector3.ONE)), bc._goal_kind, str(bc._goal.snapped(Vector3.ONE)), bc._path_i, bc._path.size(),
					bc._target.kind if bc._target and is_instance_valid(bc._target) else "-"])
	if mem_mb > 2000.0:
		log_line("ABORT: static memory above 2 GB")
		_finish(3)


func _run() -> void:
	await frames(3)
	var sc: Node = load("res://src/dev/scenarios.gd").new()
	add_child(sc)
	log_line("scenario: " + scenario)
	var method := "sc_" + scenario
	if not sc.has_method(method):
		log_line("unknown scenario " + method)
		_finish(1)
		return
	await sc.call(method, self)
	log_line("done")
	_finish(exit_code)


func _finish(code: int) -> void:
	_quitting = true
	if _ws_thread and _ws_thread.is_started():
		_ws_thread.wait_to_finish()
	if _hb_thread and _hb_thread.is_started():
		_hb_thread.wait_to_finish()
	var f := FileAccess.open(shots_dir.path_join("log_%s.txt" % scenario), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(log_lines))
	get_tree().quit(code)


func log_line(s: String) -> void:
	print("[dev] ", s)
	log_lines.append(s)


func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		# nothing is drawn headless (frame_post_draw never comes): a scenario that takes pictures on the way,
		# like story_smoke, still runs to the end without a window
		await get_tree().process_frame
		log_line("shot skipped (headless) " + name)
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := shots_dir.path_join(name + ".png")
	img.save_png(path)
	log_line("shot " + path)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func start_match(cfg: Dictionary) -> Match:
	cfg["stay_after_end"] = true
	if not cfg.has("intro"):
		cfg["intro"] = str(args.get("intro", "0")) == "1" # scenarios start straight in the match (--intro=1: with the team intro)
	if args.has("map") and not cfg.has("map"):
		cfg["map"] = str(args.map) # --map=kitchen etc. for any scenario (bots, budget, split...)
	if args.has("interactables") and not cfg.has("interactables"):
		cfg["interactables"] = str(args.interactables) == "1" # household objects on (interact lane)
	Game.start_match(cfg)
	while Game.match_node == null or not Game.match_node.is_node_ready():
		await get_tree().process_frame
	await frames(5)
	if str(args.get("ix_open", "")) == "1":
		Interact.auto_close = false
		Interact.dev_open_all() # every door / drawer open for the whole test (bots must cope)
	return Game.match_node


## Replace a participant's controller with a scriptable one (keeps aim).
func script_controller(p: Participant) -> RemoteController:
	var rc := RemoteController.new()
	rc.participant = p
	rc.set_aim(p.controller.aim_yaw, p.controller.aim_pitch)
	Game.match_node.controllers_root.add_child(rc)
	p.controller = rc
	return rc


## Point a local view's camera at a fixed transform (null = release).
func camera_at(view_index: int, from: Vector3, look_at: Vector3) -> void:
	var m := Game.match_node
	if m == null or view_index >= m.views.size():
		return
	var rig := m.views[view_index].rig
	rig.override_enabled = true
	rig.override_xform = Transform3D(Basis.looking_at(look_at - from, Vector3.UP), from)


func camera_release(view_index: int) -> void:
	var m := Game.match_node
	if m and view_index < m.views.size():
		m.views[view_index].rig.override_enabled = false


# --- performance / memory instrumentation ---------------------------------------------------------
# Used by the perf scenarios (sc_perf, sc_perfsweep, sc_cycle, sc_budget) and docs/PERFORMANCE.md.

var ws_mb := -1.0                 ## process working set in MB (last sample), -1 = unknown
var peaks := {"ws": 0.0, "mem": 0.0, "vid": 0.0, "tex": 0.0, "buf": 0.0, "nodes": 0.0, "objs": 0.0, "draws": 0.0}
var _ws_thread: Thread
var _hb_thread: Thread
var _hb_mx := Mutex.new()
var _hb_state := ""
var _quitting := false
var last_textures: Array[Texture2D] = []   ## textures seen by the last breakdown()


func _exit_tree() -> void:
	_quitting = true
	if _ws_thread and _ws_thread.is_started():
		_ws_thread.wait_to_finish()
	if _hb_thread and _hb_thread.is_started():
		_hb_thread.wait_to_finish()


## Main thread (every census, 2.5 s): what the heartbeat thread prints next to the frame counter.
func _hb_note() -> void:
	var m := Game.match_node
	var st := "menu"
	if m:
		st = "match t=%.1f" % m.get("elapsed") if m.get("elapsed") != null else "match"
		var h: Variant = m.get("house")
		if h != null and is_instance_valid(h) and (h as Object).has_method("debug_state"):
			st += " | " + str((h as Object).call("debug_state"))
	_hb_mx.lock()
	_hb_state = "%s | main frame %d at %.1f s" % [st, Engine.get_process_frames(), Time.get_ticks_msec() / 1000.0]
	_hb_mx.unlock()


## Heartbeat thread: every 5 s, the process frame count (and STALL when it did not move) + the last note.
func _heartbeat() -> void:
	var last := -1
	var next := Time.get_ticks_msec() + 5000
	while not _quitting:
		OS.delay_msec(100)
		if Time.get_ticks_msec() < next:
			continue
		next += 5000
		var t := Time.get_ticks_msec()
		var f := int(Engine.get_process_frames())
		_hb_mx.lock()
		var note := _hb_state
		_hb_mx.unlock()
		print("[hb] %.0fs frame=%d%s | %s" % [t / 1000.0, f, "  STALL (no frame in 5 s)" if f == last else " (+%d)" % (f - last if last >= 0 else 0), note])
		last = f


## Samples the working set of this process in a background thread (tasklist, ~50 ms, Windows only).
func ws_refresh() -> void:
	if OS.get_name() != "Windows" or _quitting:
		return
	if _ws_thread:
		if _ws_thread.is_alive():
			return
		_ws_thread.wait_to_finish()
	_ws_thread = Thread.new()
	_ws_thread.start(_ws_probe)


func _ws_probe() -> void:
	var out: Array = []
	OS.execute("tasklist", ["/fi", "PID eq %d" % OS.get_process_id(), "/fo", "csv", "/nh"], out)
	if out.is_empty():
		return
	var line := str(out[0]).strip_edges()
	var cols := line.split("\",\"")
	if cols.size() < 5:
		return
	var digits := ""
	for ch in cols[cols.size() - 1]:
		if ch >= "0" and ch <= "9":
			digits += ch
	if digits != "":
		ws_mb = float(digits) / 1024.0  # tasklist reports KB (locale-independent once digits are kept)


## Blocks until a fresh working-set sample is available (perf scenarios only).
func ws_now() -> float:
	if OS.get_name() != "Windows" or _quitting:
		return -1.0
	if _ws_thread and _ws_thread.is_started():
		_ws_thread.wait_to_finish()
	_ws_thread = null
	_ws_probe()
	return ws_mb


func _track_peaks(mem_mb: float) -> void:
	var cur := {"ws": ws_mb, "mem": mem_mb, "vid": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"tex": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, "buf": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "objs": Performance.get_monitor(Performance.OBJECT_COUNT),
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)}
	for k in cur:
		peaks[k] = maxf(float(peaks[k]), float(cur[k]))


## One-line numeric snapshot (all MB unless noted).
func snapshot() -> Dictionary:
	return {
		"ws": ws_mb,
		"mem": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"vid": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"tex": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"buf": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
		"objs": Performance.get_monitor(Performance.OBJECT_COUNT),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"res": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"prims": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"fps": Engine.get_frames_per_second(),
		"pipe_detail": "canvas %d mesh %d surface %d draw %d spec %d" % [Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)],
		"pipelines": Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)
			+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
			+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION),
	}


static func fmt_snapshot(s: Dictionary) -> String:
	return "ws=%.0f mem=%.0f vid=%.0f tex=%.0f buf=%.0f objs=%d nodes=%d res=%d orphans=%d draws=%d prims=%dk pipelines=%d fps=%d" % [
		s.ws, s.mem, s.vid, s.tex, s.buf, s.objs, s.nodes, s.res, s.orphans, s.draws, s.prims / 1000.0, s.pipelines, s.fps]


## Bytes per pixel of an Image.Format as stored on the GPU (RGB8 is padded to RGBA8).
static func _bpp(fmt: int) -> float:
	match fmt:
		Image.FORMAT_DXT1, Image.FORMAT_RGTC_R, Image.FORMAT_ETC, Image.FORMAT_ETC2_R11, Image.FORMAT_ETC2_R11S, Image.FORMAT_ETC2_RGB8, Image.FORMAT_ETC2_RGB8A1:
			return 0.5
		Image.FORMAT_DXT3, Image.FORMAT_DXT5, Image.FORMAT_RGTC_RG, Image.FORMAT_BPTC_RGBA, Image.FORMAT_BPTC_RGBF, Image.FORMAT_BPTC_RGBFU, Image.FORMAT_ETC2_RG11, Image.FORMAT_ETC2_RG11S, Image.FORMAT_ETC2_RGBA8, Image.FORMAT_ETC2_RA_AS_RG, Image.FORMAT_DXT5_RA_AS_RG, Image.FORMAT_ASTC_4x4, Image.FORMAT_ASTC_4x4_HDR:
			return 1.0
		Image.FORMAT_ASTC_8x8, Image.FORMAT_ASTC_8x8_HDR:
			return 0.25
		Image.FORMAT_L8, Image.FORMAT_R8:
			return 1.0
		Image.FORMAT_LA8, Image.FORMAT_RG8, Image.FORMAT_RH:
			return 2.0
		Image.FORMAT_RGB8, Image.FORMAT_RGBA8, Image.FORMAT_RF, Image.FORMAT_RGH, Image.FORMAT_RGBA4444, Image.FORMAT_RGB565:
			return 4.0
		Image.FORMAT_RGBH, Image.FORMAT_RGBAH, Image.FORMAT_RGF:
			return 8.0
		Image.FORMAT_RGBF, Image.FORMAT_RGBAF:
			return 16.0
	return 4.0


## Estimated GPU bytes of a texture resource (from size, format and mip count).
static func texture_bytes(t: Texture) -> float:
	if t is Texture2D:
		var t2 := t as Texture2D
		var px := float(t2.get_width() * t2.get_height())
		var mips := 1.333 if t2.has_mipmaps() else 1.0
		return px * _bpp(t2.get_format()) * mips
	return 0.0


## Walks every node (all viewports) and estimates memory per category. Returns a dictionary and logs it.
func breakdown(tag := "") -> Dictionary:
	var classes := {}
	var meshes := {}
	var mats := {}
	var texs := {}
	var shaders := {}
	var st := {"verts": 0, "idx": 0, "particles": 0, "particle_systems": 0, "audio_players": 0, "scripted": 0,
		"rigid": 0, "static": 0, "character": 0, "area": 0, "shapes": 0, "lights": 0, "shadow_lights": 0, "mesh_instances": 0, "multimesh_instances": 0}
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children(true):
			stack.append(c)
		var cls := n.get_class()
		classes[cls] = int(classes.get(cls, 0)) + 1
		if n.get_script() != null:
			st.scripted += 1
		if n is RigidBody3D:
			st.rigid += 1
		elif n is StaticBody3D:
			st.static += 1
		elif n is CharacterBody3D:
			st.character += 1
		elif n is Area3D:
			st.area += 1
		elif n is CollisionShape3D:
			st.shapes += 1
		elif n is Light3D:
			st.lights += 1
			if (n as Light3D).shadow_enabled:
				st.shadow_lights += 1
		elif n is AudioStreamPlayer or n is AudioStreamPlayer3D:
			st.audio_players += 1
		if n is GPUParticles3D:
			var gp := n as GPUParticles3D
			st.particle_systems += 1
			st.particles += gp.amount
			_add_mat(gp.process_material, mats, texs, shaders)
			_add_mesh(gp.draw_pass_1, meshes, mats, texs, shaders)
		elif n is MeshInstance3D:
			var mi := n as MeshInstance3D
			st.mesh_instances += 1
			_add_mesh(mi.mesh, meshes, mats, texs, shaders)
			_add_mat(mi.material_override, mats, texs, shaders)
			for s in mi.get_surface_override_material_count():
				_add_mat(mi.get_surface_override_material(s), mats, texs, shaders)
		elif n is MultiMeshInstance3D:
			st.multimesh_instances += 1
			var mm := (n as MultiMeshInstance3D).multimesh
			if mm:
				_add_mesh(mm.mesh, meshes, mats, texs, shaders)
		elif n is GeometryInstance3D:
			_add_mat((n as GeometryInstance3D).material_override, mats, texs, shaders)
	var mesh_bytes := 0.0
	for k in meshes:
		var mesh: Mesh = meshes[k]
		for s in mesh.get_surface_count():
			var v := 0
			var ix := 0
			if mesh is ArrayMesh:
				v = (mesh as ArrayMesh).surface_get_array_len(s)
				ix = (mesh as ArrayMesh).surface_get_array_index_len(s)
			else:
				var arr := mesh.surface_get_arrays(s)
				v = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				ix = (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if arr[Mesh.ARRAY_INDEX] != null else 0
			st.verts += v
			st.idx += ix
			mesh_bytes += v * 32.0 + ix * (2.0 if v < 65536 else 4.0)  # pos+normal+tangent+uv ~32 B/vertex
	var tex_bytes := 0.0
	var tex_list: Array = []
	last_textures.clear()
	for k in texs:
		if texs[k] is Texture2D:
			last_textures.append(texs[k])
		var t: Texture = texs[k]
		var b := texture_bytes(t)
		tex_bytes += b
		if t is Texture2D:
			tex_list.append([b, "%s %dx%d fmt%d" % [t.resource_path.get_file() if t.resource_path != "" else t.get_class(), (t as Texture2D).get_width(), (t as Texture2D).get_height(), (t as Texture2D).get_format()]])
	tex_list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var res := {
		"meshes": meshes.size(), "mesh_mb": mesh_bytes / 1048576.0, "verts": st.verts, "idx": st.idx,
		"materials": mats.size(), "shaders": shaders.size(), "draw_shaders": shaders.keys().filter(func(k: Variant) -> bool: return not str(k).begins_with("process:")).size(), "textures": texs.size(), "tex_mb": tex_bytes / 1048576.0,
		"mesh_instances": st.mesh_instances, "multimesh": st.multimesh_instances,
		"rigid": st.rigid, "static": st.static, "character": st.character, "area": st.area, "shapes": st.shapes,
		"lights": st.lights, "shadow_lights": st.shadow_lights,
		"particle_systems": st.particle_systems, "particles": st.particles, "audio_players": st.audio_players,
		"sfx_streams": _sfx_stream_count(), "scripted_nodes": st.scripted,
		"phys_active": PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_ACTIVE_OBJECTS),
		"phys_pairs": PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_COLLISION_PAIRS),
		"nav_polys": Performance.get_monitor(Performance.NAVIGATION_3D_POLYGON_COUNT),
		"nav_edges": Performance.get_monitor(Performance.NAVIGATION_3D_EDGE_COUNT),
	}
	log_line("breakdown %s: meshes=%d (%.1fMB est, %dk verts, %dk idx) mesh_instances=%d multimesh=%d | materials=%d shaders=%d textures=%d (%.1fMB est) | rigid=%d static=%d char=%d area=%d shapes=%d | lights=%d (shadowed %d) | particles: %d systems / %d | audio players=%d sfx streams=%d | scripted nodes=%d | physics active=%d pairs=%d | nav polys=%d edges=%d" % [
		tag, res.meshes, res.mesh_mb, st.verts / 1000, st.idx / 1000, res.mesh_instances, res.multimesh, res.materials, res.shaders, res.textures, res.tex_mb,
		res.rigid, res.static, res.character, res.area, res.shapes, res.lights, res.shadow_lights, res.particle_systems, res.particles,
		res.audio_players, res.sfx_streams, res.scripted_nodes, res.phys_active, res.phys_pairs, res.nav_polys, res.nav_edges])
	var top: Array[String] = []
	for i in mini(tex_list.size(), 12):
		top.append("%s=%.1fMB" % [tex_list[i][1], tex_list[i][0] / 1048576.0])
	log_line("  textures: " + ", ".join(top))
	var sh_list: Array = []
	for k in shaders:
		sh_list.append([shaders[k], k])
	sh_list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var sh_txt: Array[String] = []
	for e in sh_list:
		sh_txt.append("%s x%d" % [e[1], e[0]])
	log_line("  shader variants (%d): %s" % [sh_list.size(), " | ".join(sh_txt)])
	var cls_list: Array = []
	for k in classes:
		cls_list.append([classes[k], k])
	cls_list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var top_cls: Array[String] = []
	for i in mini(cls_list.size(), 14):
		top_cls.append("%s=%d" % [cls_list[i][1], cls_list[i][0]])
	log_line("  node classes: " + ", ".join(top_cls))
	return res


func _sfx_stream_count() -> int:
	var n := 0
	for k in Sfx._streams:
		n += (Sfx._streams[k] as Array).size()
	return n


func _add_mesh(mesh: Mesh, meshes: Dictionary, mats: Dictionary, texs: Dictionary, shaders: Dictionary) -> void:
	if mesh == null or meshes.has(mesh.get_instance_id()):
		return
	meshes[mesh.get_instance_id()] = mesh
	for s in mesh.get_surface_count():
		_add_mat(mesh.surface_get_material(s), mats, texs, shaders)


func _add_mat(m: Material, mats: Dictionary, texs: Dictionary, shaders: Dictionary) -> void:
	if m == null or mats.has(m.get_instance_id()):
		return
	mats[m.get_instance_id()] = m
	if m is BaseMaterial3D:
		var bm := m as BaseMaterial3D
		for slot in BaseMaterial3D.TEXTURE_MAX:
			var t := bm.get_texture(slot)
			if t:
				texs[t.get_instance_id()] = t
		var k := "std:" + ShaderKeepAlive.std_key(bm)
		shaders[k] = int(shaders.get(k, 0)) + 1
	elif m is ShaderMaterial:
		var sm := m as ShaderMaterial
		if sm.shader:
			var k := "shader:" + (sm.shader.resource_path.get_file() if sm.shader.resource_path != "" else "inline#%d" % sm.shader.get_instance_id())
			shaders[k] = int(shaders.get(k, 0)) + 1
			for u in sm.shader.get_shader_uniform_list():
				var v: Variant = sm.get_shader_parameter(u.name)
				if v is Texture:
					texs[(v as Texture).get_instance_id()] = v
	elif m is ParticleProcessMaterial:
		var pm := m as ParticleProcessMaterial
		var pk := "process:%s%s%s%s%s%d%s" % [pm.color_ramp != null, pm.scale_curve != null, pm.turbulence_enabled, pm.particle_flag_align_y,
			pm.particle_flag_rotate_y, pm.emission_shape, pm.damping_max > 0.0]
		shaders[pk] = int(shaders.get(pk, 0)) + 1
		for t in [pm.color_ramp, pm.scale_curve, pm.color_initial_ramp, pm.alpha_curve, pm.emission_curve]:
			if t:
				texs[(t as Texture).get_instance_id()] = t
	if m.next_pass:
		_add_mat(m.next_pass, mats, texs, shaders)


## Sizes of the session-wide static caches (they must stop growing after the first match).
static func cache_sizes() -> String:
	return "caches: mats=%d meshgen=%d particle_pm=%d fx_burst=%d fx_mats=%d debris_charred=%d debris_chunk=%d sfx=%d shader_keepalive=%d" % [
		Mats._cache.size(), MeshGen._cache.size(), Particles._pm_cache.size(), Fx._burst_mats.size(), Fx._fx_mats.size(),
		Debris._charred.size(), Debris._chunk_mats.size(), Sfx._streams.size(), ShaderKeepAlive.count()]
