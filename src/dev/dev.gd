extends Node
## Autoload "Dev": scripted test scenarios + screenshots, driven from the command line:
##   godot --path . -- --scenario=room --shots=C:/path/out [--timeout=90]
## Scenario functions live in src/dev/scenarios.gd. The process quits when the scenario ends.

var args := {}
var shots_dir := ""
var scenario := ""
var log_lines: Array[String] = []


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


## Memory/object census every 5 s, so leaks show up in the log. Also an in-process hard limit.
func _monitor() -> void:
	var mem_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var m := Game.match_node
	var fx := m.fx_root.get_child_count() if m else 0
	var pr := m.proj_root.get_child_count() if m else 0
	var pw := m.pawns_root.get_child_count() if m else 0
	log_line("mem=%.0fMB vid=%.0fMB tex=%.0fMB buf=%.0fMB draws=%d objs=%d nodes=%d orphans=%d res=%d | fx=%d proj=%d pawns=%d fps=%d" % [
		mem_mb, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		fx, pr, pw, Engine.get_frames_per_second()])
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
	_finish(0)


func _finish(code: int) -> void:
	var f := FileAccess.open(shots_dir.path_join("log_%s.txt" % scenario), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(log_lines))
	get_tree().quit(code)


func log_line(s: String) -> void:
	print("[dev] ", s)
	log_lines.append(s)


func shot(name: String) -> void:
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
	Game.start_match(cfg)
	while Game.match_node == null or not Game.match_node.is_node_ready():
		await get_tree().process_frame
	await frames(5)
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
