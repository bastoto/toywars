class_name SwitchBench
extends Node
## Frame-cost probe for the Switch 1 benchmark (sc_switchbench, docs/PERFORMANCE.md "Switch 1").
## Main-thread CPU time per frame, measured with timestamps (Performance TIME_PROCESS / TIME_PHYSICS_PROCESS
## are the *worst* frame of the last second, so they are not used):
##   proc        idle frame: node _process callbacks + deferred calls (skeleton updates...) until the
##               renderer starts (frame_pre_draw)
##   scene_proc  node _process callbacks only (scripts + engine nodes), bracketed by two probe nodes that run
##               first and last in the process order (process_priority)
##   scene_phys  node _physics_process callbacks, per 60 Hz tick (same bracketing) = "script physics"
##   phys_eng    the rest of a physics tick: Jolt step, navigation, sync, contact callbacks, per tick
##   render_cpu  RenderingServer frame setup + per-viewport CPU render time (culling, draw list submission)
##   cpu         proc + scene_phys + phys_eng + render_cpu = main-thread cost of one 60 Hz frame
## plus GPU time (per-viewport timestamps, summed), draw calls / primitives / objects split into the
## visible pass, shadow passes and canvas.

var _vps: Array[RID] = []
var _proc_t0 := 0
var _proc_scene_us := 0
var _proc_total_us := 0
var _tick_t0 := 0
var _gap_t0 := 0             ## end of the last tick's node callbacks (0 = no tick pending)
var _phys_scene_us := 0      ## summed over the ticks of the current frame
var _phys_eng_us := 0
var _ticks := 0
var frames: Array = []       ## per-frame dictionaries since the last reset()
var ticks_log: Array = []    ## the frames that ran at least one physics tick (physics costs are per tick)
var recording := false


class _Edge extends Node:
	var bench: SwitchBench
	var first := true

	func _process(_d: float) -> void:
		var now := Time.get_ticks_usec()
		if first:
			if bench._gap_t0 > 0:
				bench._phys_eng_us += now - bench._gap_t0
				bench._gap_t0 = 0
			bench._proc_t0 = now
		else:
			bench._proc_scene_us = now - bench._proc_t0

	func _physics_process(_d: float) -> void:
		var now := Time.get_ticks_usec()
		if first:
			if bench._gap_t0 > 0:
				bench._phys_eng_us += now - bench._gap_t0
				bench._gap_t0 = 0
			bench._tick_t0 = now
		else:
			bench._phys_scene_us += now - bench._tick_t0
			bench._gap_t0 = now
			bench._ticks += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for first in [true, false]:
		var e := _Edge.new()
		e.bench = self
		e.first = first
		e.process_priority = -1000000 if first else 1000000
		e.process_physics_priority = -1000000 if first else 1000000
		add_child(e)
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	RenderingServer.frame_post_draw.connect(_on_frame)


func _exit_tree() -> void:
	if RenderingServer.frame_post_draw.is_connected(_on_frame):
		RenderingServer.frame_post_draw.disconnect(_on_frame)
	if RenderingServer.frame_pre_draw.is_connected(_on_pre_draw):
		RenderingServer.frame_pre_draw.disconnect(_on_pre_draw)


func _on_pre_draw() -> void:
	_proc_total_us = Time.get_ticks_usec() - _proc_t0


## The viewports whose render time / render info is summed (split-screen panes + the root window).
func watch(vps: Array) -> void:
	_vps.clear()
	for v: Viewport in vps:
		var rid := v.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		_vps.append(rid)


func reset() -> void:
	frames.clear()
	ticks_log.clear()


func _on_frame() -> void:
	var ticks := maxi(_ticks, 1)
	var f := {
		"proc": _proc_total_us / 1000.0,
		"scene_proc": _proc_scene_us / 1000.0,
		"scene_phys": _phys_scene_us / 1000.0 / ticks,
		"phys_eng": _phys_eng_us / 1000.0 / ticks,
		"ticks": _ticks,
		"setup_cpu": RenderingServer.get_frame_setup_time_cpu(),
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"prims": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"objs": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"phys_active": Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
	}
	var had_tick := _ticks > 0
	_phys_scene_us = 0
	_phys_eng_us = 0
	_ticks = 0
	var cpu := 0.0
	var gpu := 0.0
	var dv := 0
	var ds := 0
	var dc := 0
	var pv := 0
	var ps := 0
	var ov := 0
	var os := 0
	for rid in _vps:
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		dv += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		ds += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		dc += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		pv += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		ps += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		ov += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
		os += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
	f["render_cpu"] = float(f.setup_cpu) + cpu
	f["gpu"] = gpu
	f["d_vis"] = dv
	f["d_shadow"] = ds
	f["d_canvas"] = dc
	f["p_vis"] = pv
	f["p_shadow"] = ps
	f["o_vis"] = ov
	f["o_shadow"] = os
	f["phys"] = float(f.scene_phys) + float(f.phys_eng)
	if recording:
		if had_tick:
			ticks_log.append(f)
		frames.append(f)


static func median(list: Array, key: String) -> float:
	if list.is_empty():
		return 0.0
	var vals: Array = []
	for f: Dictionary in list:
		vals.append(float(f[key]))
	vals.sort()
	var n := vals.size()
	return vals[n / 2] if n % 2 == 1 else (vals[n / 2 - 1] + vals[n / 2]) * 0.5


static func mean(list: Array, key: String) -> float:
	if list.is_empty():
		return 0.0
	var s := 0.0
	for f: Dictionary in list:
		s += float(f[key])
	return s / list.size()


static func peak(list: Array, key: String) -> float:
	var s := 0.0
	for f: Dictionary in list:
		s = maxf(s, float(f[key]))
	return s


## Main-thread CPU of one 60 Hz frame: per-frame medians (process, render) + per-tick physics median.
static func cpu_ms(list: Array, ticks: Array) -> float:
	return median(list, "proc") + median(ticks, "phys") + median(list, "render_cpu")


## One table row (medians for timings, means for counters).
static func row(name: String, list: Array, ticks: Array) -> String:
	return "| %-12s | %5d | %5d | %4d | %4d | %6.0fk | %6.0fk | %5d | %5.2f | %5.2f | %5.2f | %5.2f | %5.2f | %5.2f | %5.2f |" % [name,
		roundi(mean(list, "draws")), roundi(mean(list, "d_vis")), roundi(mean(list, "d_shadow")), roundi(mean(list, "d_canvas")),
		mean(list, "p_vis") / 1000.0, mean(list, "p_shadow") / 1000.0, roundi(mean(list, "o_vis") + mean(list, "o_shadow")),
		cpu_ms(list, ticks), median(list, "proc"), median(list, "scene_proc"), median(ticks, "scene_phys"), median(ticks, "phys_eng"),
		median(list, "render_cpu"), median(list, "gpu")]


const HEADER := "| view         | draws |  vis | shad | canv |  prims v |  prims s |  objs |  cpu  |  proc | scn_p | ph_scr| ph_eng| rcpu  |  gpu  |"
