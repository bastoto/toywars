extends Node
## House lane test scenarios (the connected apartment). Entry points: the "# --- house ---" block at the end
## of src/dev/scenarios.gd (kept in its own file so other scenarios never compile the apartment code).

var sc: Node   ## the scenarios node (shared helpers such as _shell_sig)


## Frame-time recorder (hitches while rooms stream).
class HouseFrameProbe extends Node:
	var times: Array[float] = []
	var spikes: Array[String] = []
	var house: Node
	var mute := 0   ## frames to leave out (a screenshot reads the GPU back: a test artefact, not the game)
	var mute_until := 0   ## ...and everything until this time (usec): the PNG is encoded on the main thread
	var _last := 0
	var _pipes := -1.0
	func _process(_dt: float) -> void:
		var now := Time.get_ticks_usec()
		var pipes := Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS) 			+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)
		if mute > 0 or now < mute_until:
			mute = maxi(mute - 1, 0)
			_last = now
			_pipes = pipes
			return
		if _last > 0:
			var ms := (now - _last) / 1000.0
			times.append(ms)   # real wall time (process delta is clamped)
			if ms > 70.0:
				var ev: String = house.events[house.events.size() - 1] if house and not house.events.is_empty() else ""
				spikes.append("%.0f ms at %.2f s: process %.0f ms, physics %.0f ms, +%d pipelines; last stream event: %s" % [ms, now / 1e6,
					Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, int(pipes - _pipes), ev.left(80)])
		_pipes = pipes
		_last = now
	func summary(dev: Node, tag: String) -> void:
		if times.is_empty():
			return
		var s := times.duplicate()
		s.sort()
		var n := s.size()
		var over := s.filter(func(x: float) -> bool: return x > 50.0).size()
		dev.log_line("FRAMES %s: %d frames, median %.1f ms, p99 %.1f ms, max %.1f ms, >50 ms: %d" % [tag, n, s[n / 2], s[mini(n - 1, int(n * 0.99))], s[n - 1], over])
		for sp in spikes:
			dev.log_line("  SPIKE " + sp)
		times.clear()
		spikes.clear()


## Moves a pawn along the nav path to `to` at `speed` units/s (a camera tour: positions are set, no physics).
func _house_walk(dev: Node, m: Match, pawn: Node3D, rc: RemoteController, to: Vector3, speed := 18.0) -> void:
	var pts := m.nav_path(pawn.global_position, to)
	if pts.size() < 2 or pts[pts.size() - 1].distance_to(to) > 4.0:
		pts = PackedVector3Array([pawn.global_position, to])
	for i in range(1, pts.size()):
		var a: Vector3 = pawn.global_position
		var b: Vector3 = pts[i]
		var dist := a.distance_to(b)
		var steps := maxi(1, int(dist / (speed / 60.0)))
		var yaw := atan2(-(b - a).x, -(b - a).z) if Vector2(b.x - a.x, b.z - a.z).length() > 0.1 else rc.aim_yaw
		rc.set_aim(yaw, -0.12)
		for k in steps:
			pawn.global_position = a.lerp(b, float(k + 1) / steps) + Vector3.UP * 0.1
			if pawn is CharacterBody3D:
				(pawn as CharacterBody3D).velocity = Vector3.ZERO
			await get_tree().physics_frame
	pawn.reset_physics_interpolation()


## Waits until a room is loaded and its door to the hallway is open (max `sec`).
func _house_wait_open(dev: Node, h: House, room: String, sec := 8.0) -> bool:
	var t := 0.0
	while t < sec:
		if h.is_loaded(room) and h.is_loaded(Apartment.HUB):
			var open := true
			for g in h._gates:
				if g.door.b == room and g.door.kind == "door" and bool(g.closed):
					open = false
			if open:
				return true
		await dev.wait(0.1)
		t += 0.1
	return false


func _house_mem(dev: Node, h: House, tag: String) -> void:
	dev.ws_now()
	var mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	dev._track_peaks(mem)
	dev.log_line("MEM %s: rooms [%s] ws=%.0f MB static=%.0f MB vid=%.0f MB draws=%d nodes=%d" % [tag, ", ".join(h.rooms_loaded.keys()), dev.ws_mb, mem,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])


var _probe: Node = null


func _house_shot(dev: Node, name: String) -> void:
	if DisplayServer.get_name() != "headless":   # (no frames are drawn headless: dev.shot would wait forever)
		if _probe and is_instance_valid(_probe):
			_probe.set("mute", 4)
		await dev.shot(name)
		if _probe and is_instance_valid(_probe):
			_probe.set("mute", 3)
			_probe.set("mute_until", Time.get_ticks_usec() + 300000)


## Room-local point -> world.
func _house_pt(h: House, room: String, local: Vector3) -> Vector3:
	return (h.recs[room].xform as Transform3D) * local


func sc_apartment(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "time_of_day": str(dev.args.get("tod", "afternoon")),
		"time_limit": 9999.0, "score_limit": 99999})
	var h: House = m.house
	if h == null:
		dev.log_line("FAIL: no house")
		return
	var me := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(me)
	me.trooper.invulnerable_time = 99999.0
	me.camera_fps = false
	var pawn: Node3D = me.trooper
	var probe := HouseFrameProbe.new()
	probe.house = h
	add_child(probe)
	_probe = probe
	dev.log_line("start: loaded [%s]" % ", ".join(h.rooms_loaded.keys()))
	for id in h.stats:
		dev.log_line("LOAD %s at start: %.0f ms" % [id, h.stats[id].ms])
	await dev.wait(1.5)
	_house_mem(dev, h, "start")
	var hall := Apartment.HUB
	var hs: Vector3 = h.recs[hall].size
	# hallway overviews
	dev.camera_at(0, _house_pt(h, hall, Vector3(-40, 52, 24)), _house_pt(h, hall, Vector3(40, 4, -8)))
	await dev.wait(0.6)
	await _house_shot(dev, "hall_overview_w")
	dev.camera_at(0, _house_pt(h, hall, Vector3(30, 56, 18)), _house_pt(h, hall, Vector3(-50, 4, -6)))
	await dev.wait(0.6)
	await _house_shot(dev, "hall_overview_e")
	dev.camera_at(0, _house_pt(h, hall, Vector3(-30, 6, 8)), _house_pt(h, hall, Vector3(-56, 70, -24)))
	await dev.wait(0.4)
	await _house_shot(dev, "hall_cabinet")
	dev.camera_release(0)
	probe.times.clear()
	var order := str(dev.args.get("order", "bedroom+bathroom+living_room+kitchen")).split("+", false)
	for room: String in order:
		var d: Dictionary = {}
		for dd in h.doors:
			if dd.b == room and dd.kind == "door":
				d = dd
		var n: Vector3 = d.normal
		var dp: Vector3 = d.pos
		dev.log_line("--- %s" % room)
		# walk to the hallway side of the door (the room streams in on the way)
		await _house_walk(dev, m, pawn, rc, dp - n * 16.0, 18.0)
		var tw := Time.get_ticks_msec()
		var ok := await _house_wait_open(dev, h, room)
		dev.log_line("door %s open: %s (the player waited %.2f s at the door)" % [room, ok, (Time.get_ticks_msec() - tw) / 1000.0])
		if not ok:
			dev.log_line("  focus %s in %s, want %s, loaded %s, building '%s', queue %s, heading %s" % [str(h.focus.snapped(Vector3.ONE)), h.room_of(h.focus),
				str(h._desired()), str(h.rooms_loaded.keys()), h._building, str(h._queue), str(h._heading.snapped(Vector3.ONE * 0.1))])
		dev.camera_at(0, dp - n * 46.0 + Vector3.UP * 16.0, dp + n * 30.0 + Vector3.UP * 8.0)
		await dev.wait(0.5)
		await _house_shot(dev, "door_%s_from_hall" % room)
		dev.camera_release(0)
		# into the room
		var rs: Vector3 = h.recs[room].size
		await _house_walk(dev, m, pawn, rc, h.marker(room + ".spawn").origin, 18.0)
		await dev.wait(0.6)
		await _house_shot(dev, "%s_player" % room)
		dev.camera_at(0, _house_pt(h, room, Vector3(rs.x * 0.36, rs.y * 0.7, rs.z * 0.38)), _house_pt(h, room, Vector3(-rs.x * 0.15, 6, -rs.z * 0.2)))
		await dev.wait(0.5)
		await _house_shot(dev, "%s_overview" % room)
		dev.camera_at(0, _house_pt(h, room, Vector3(-rs.x * 0.3, 4.0, rs.z * 0.3)), _house_pt(h, room, Vector3(rs.x * 0.2, 6, -rs.z * 0.2)))
		await dev.wait(0.4)
		await _house_shot(dev, "%s_toy" % room)
		_house_mem(dev, h, room)
		# back to the door, looking out into the hallway
		await _house_walk(dev, m, pawn, rc, dp + n * 14.0, 18.0)
		dev.camera_at(0, dp + n * 30.0 + Vector3.UP * 12.0 - (d.tangent as Vector3) * 6.0, dp - n * 30.0 + Vector3.UP * 8.0)
		await dev.wait(0.5)
		await _house_shot(dev, "door_%s_from_room" % room)
		dev.camera_release(0)
		await _house_walk(dev, m, pawn, rc, _house_pt(h, hall, Vector3(0, 0, 0)), 18.0)
		await dev.wait(0.5)
	probe.summary(dev, "walkthrough")
	# fast pass (a racer-speed sweep): streaming must keep up
	await _house_walk(dev, m, pawn, rc, _house_pt(h, hall, Vector3(-70, 0, 0)), 40.0)
	await _house_walk(dev, m, pawn, rc, _house_pt(h, hall, Vector3(70, 0, 0)), 40.0)
	await _house_walk(dev, m, pawn, rc, _house_pt(h, hall, Vector3(-70, 0, 0)), 40.0)
	await dev.wait(2.0)
	probe.summary(dev, "fast sweep")
	_house_mem(dev, h, "end")
	for id in h.stats:
		var st: Dictionary = h.stats[id]
		dev.log_line("LOAD %s: last %.0f ms over %d frames, work %.0f ms, worst frame %.1f ms, loads %d, %d props" % [id, st.ms, st.frames, st.work_ms, st.slice_max_ms, st.loads, st.phys])
	for e in h.events:
		dev.log_line("  stream " + e)
	var names := h.marker_names()
	dev.log_line("markers (%d): %s" % [names.size(), ", ".join(names)])


## Memory budget with the apartment: the player stands at --at (a room, default the living room: its
## neighbours load around it), --pins=a+b keeps more rooms loaded. Same metrics as `budget`.
func sc_house_budget(dev: Node) -> void:
	var dur := float(dev.args.get("dur", "30"))
	var at := str(dev.args.get("at", "living_room"))
	var m: Match = await dev.start_match({"mode": "tdm", "bots": int(dev.args.get("n", "0")), "map": "apartment", "house_start": at,
		"time_limit": dur + 120.0, "score_limit": 99999})
	var h: House = m.house
	for p in m.local_participants():
		dev.script_controller(p)
		p.trooper.invulnerable_time = 99999.0
	for id in str(dev.args.get("pins", "")).split("+", false):
		h.preload_room(id)
	var t := 0.0
	var pipes_mid := 0
	while t < dur:
		await dev.wait(5.0)
		t += 5.0
		dev.ws_now()
		dev._track_peaks(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
		if t <= dur - 15.0:
			pipes_mid = int(dev.snapshot().pipelines)
	dev.log_line("rooms loaded: %s" % ", ".join(h.rooms_loaded.keys()))
	var bd: Dictionary = dev.breakdown("house_budget")
	var s: Dictionary = dev.snapshot()
	var measured := {
		"ws": dev.peaks.ws, "mem": dev.peaks.mem, "vid": dev.peaks.vid, "tex_res": bd.tex_mb, "nodes": dev.peaks.nodes,
		"objs": dev.peaks.objs, "draws": dev.peaks.draws, "shaders": bd.draw_shaders, "pipelines_late": int(s.pipelines) - pipes_mid, "orphans": s.orphans,
	}
	if not MemBudget.check(dev, MemBudget.profile_name(1), measured):
		dev.exit_code = 4


## The shells of the four rooms against main's monolithic builder (shots/old_map_builder.gd, see roomdiff)
## built with and without the apartment's door openings: without them they must be identical.
func sc_house_diff(dev: Node) -> void:
	var old_path := str(dev.args.get("old", "res://shots/old_map_builder.gd"))
	if not FileAccess.file_exists(old_path):
		dev.log_line("house_diff: missing %s" % old_path)
		return
	var old: Script = load(old_path)
	var total := 0
	for id in ["bedroom", "kitchen", "bathroom", "living_room"]:
		var room: Dictionary = MapLibrary.get_map(id).room
		var size := MapBuilder.v3(room.size)
		var a := Node3D.new()
		var b := Node3D.new()
		get_tree().root.add_child(a)
		get_tree().root.add_child(b)
		old.call("_room", room, size, a)
		MapBuilder._room(room, size, b)
		MeshMerge.merge(a.get_child(0) as Node3D)
		MeshMerge.merge(b.get_child(0) as Node3D)
		var sa: Dictionary = sc._shell_sig(a)
		var sb: Dictionary = sc._shell_sig(b)
		var diffs := 0
		for k in sa:
			if not sb.has(k) or str(sa[k]) != str(sb[k]):
				diffs += 1
				dev.log_line("DIFF %s %s\n  old %s\n  new %s" % [id, k, str(sa[k]), str(sb.get(k, "-"))])
		for k in sb:
			if not sa.has(k):
				diffs += 1
				dev.log_line("DIFF %s %s only in new" % [id, k])
		dev.log_line("house_diff %s: %d groups, %d differences -> %s" % [id, sa.size(), diffs, "IDENTICAL" if diffs == 0 else "DIFFERENT"])
		total += diffs
		a.queue_free()
		b.queue_free()
		await dev.wait(0.2)
	dev.log_line("house_diff RESULT: %s" % ("IDENTICAL" if total == 0 else "DIFFERENT"))


## navcheck for the apartment: every room loaded (pinned), then paths from the hallway spawn to each
## room's floor markers and between every pair of rooms.
func _house_navcheck(dev: Node, m: Match) -> void:
	var h: House = m.house
	for id in h.recs:
		h.preload_room(id)
	var t := 0.0
	while t < 40.0 and not (h.rooms_loaded.size() == h.recs.size() and h.nav_ready_for(h.recs.keys())):
		await dev.wait(0.25)
		t += 0.25
	await dev.wait(0.5)
	dev.log_line("apartment: rooms %s, nav regions ready after %.1f s" % [str(h.rooms_loaded.keys()), t])
	var floor_marks: Array = []
	for name in h.marker_names():
		var xf := h.marker(name)
		# (under_sofa: a crawl hideout, not on the nav; ixc_*: the interact lane's challenge course points,
		# placed on props and pads and checked by its own ixchk)
		if xf.origin.y < 1.0 and not name.contains("under_") and not name.get_file().contains("ixc_"):
			floor_marks.append(name)
	var from := h.marker("hallway.spawn").origin
	var bad := 0
	var total := 0
	for name in floor_marks:
		var to := h.marker(name).origin
		var path := m.nav_path(from, to)
		total += 1
		var end: Vector3 = path[path.size() - 1] if path.size() > 0 else from
		if end.distance_to(to) > 3.0:
			bad += 1
			dev.log_line("  apartment: hallway.spawn -> %s %s ends at %s (miss %.1f)" % [name, str(to.snapped(Vector3.ONE)), str(end.snapped(Vector3.ONE)), end.distance_to(to)])
	for a in ["bedroom", "kitchen", "bathroom", "living_room"]:
		for b in ["bedroom", "kitchen", "bathroom", "living_room"]:
			if a == b:
				continue
			var pa := h.marker(a + ".spawn").origin
			var pb := h.marker(b + ".spawn").origin
			var path := m.nav_path(pa, pb)
			total += 1
			var end: Vector3 = path[path.size() - 1] if path.size() > 0 else pa
			if end.distance_to(pb) > 3.0:
				bad += 1
				dev.log_line("  apartment: %s.spawn -> %s.spawn ends at %s (miss %.1f)" % [a, b, str(end.snapped(Vector3.ONE)), end.distance_to(pb)])
			elif a == "bedroom" and b == "kitchen":
				var rooms_on := {}
				for q in path:
					rooms_on[h.room_of(q)] = true
				dev.log_line("  bedroom -> kitchen: %d points through %s, length %.0f" % [path.size(), str(rooms_on.keys()), _path_len(path)])
	for e in h.events:
		if e.contains("nav "):
			dev.log_line("  " + e)
	dev.log_line("navcheck apartment: %d/%d paths reach their target (%d polys in %d regions)" % [total - bad, total, h.nav_polygons(), h._nav.size()])


func _path_len(p: PackedVector3Array) -> float:
	var l := 0.0
	for i in range(1, p.size()):
		l += p[i - 1].distance_to(p[i])
	return l


## Where a room's shell build time goes (headless): house shell vs decor vs merge, cold and warm.
func sc_house_prof(dev: Node) -> void:
	var recs := Apartment.rooms()
	for pass_i in 2:
		for id in recs:
			var room: Dictionary = recs[id].room
			var size: Vector3 = recs[id].size
			var shell := Node3D.new()
			var t0 := Time.get_ticks_usec()
			MapBuilder._house_shell(room, size, shell)
			var t1 := Time.get_ticks_usec()
			if MapBuilder.theme_of(room) == "bedroom":
				MapBuilder._bedroom_decor(size, shell)
			elif MapBuilder.theme_of(room) == "hallway":
				HallwayRoom.decor(room, size, shell)
			else:
				HouseProps.decor(MapBuilder.theme_of(room), room, size, shell)
			var t2 := Time.get_ticks_usec()
			MeshMerge.merge(shell)
			var t3 := Time.get_ticks_usec()
			dev.log_line("prof pass %d %s: shell %.0f ms, decor %.0f ms, merge %.0f ms, nodes %d" % [pass_i, id, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0, shell.find_children("*", "", true, false).size()])
			shell.free()
		if pass_i == 0:
			WorldBatch.trim_mesh_cache()


## Interactables inside the apartment (interact lane objects): ids carry the right room, the fridge, TV,
## remote, books, tap, toaster and drawers work through the real request path, and their state survives
## the room being unloaded and rebuilt. shot.ps1 -Scenario house_interact [-Low]
func sc_house_interact(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "interactables": true, "house_start": "kitchen",
		"time_limit": 9999.0, "score_limit": 99999})
	var h: House = m.house
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 99999.0
	Interact.dev_ignore_range = true   # requests from wherever the test stands (targeting is the interact lane's test)
	var plan := {"kitchen": ["fridge", "toaster", "tap", "drawer"], "living_room": ["tv", "remote_power", "book_3"]}
	var bad := 0
	for room: String in plan:
		h.teleport(p.pawn, room + ".spawn")
		await dev.wait(1.5)
		var ids: Array = Interact.live_ids().filter(func(x: String) -> bool: return x.begins_with(room + "."))
		var wrong: Array = Interact.live_ids().filter(func(x: String) -> bool:
			var n: Node = Interact.find(x)
			return n != null and h.room_of((n as Node3D).global_position) != x.get_slice(".", 0) and x.get_slice(".", 0) in h.recs)
		dev.log_line("%s: %d live ids (%s)" % [room, ids.size(), ", ".join(ids.slice(0, 40))])
		if not wrong.is_empty():
			bad += 1
			dev.log_line("FAIL ids whose object stands in another room: %s" % str(wrong))
		var after := {}
		for key: String in plan[room]:
			var id := ""
			for x: String in ids:
				if x == room + "." + key or (id == "" and x.begins_with(room + "." + key)):
					id = x
			var n: Interactable = Interact.find(id) if id != "" else null
			if n == null:
				bad += 1
				dev.log_line("FAIL %s.%s not found" % [room, key])
				continue
			var before := Interact.get_state(id).duplicate(true)
			var verb := n.primary_verb()
			Interact.request(p, id, verb)
			await dev.wait(1.0)
			var now := Interact.get_state(id).duplicate(true)
			var changed := str(now) != str(before) or Interact.get_state(n.lock_parent if n.lock_parent != "" else id) != before
			dev.log_line("%s %s '%s': %s -> %s" % ["PASS" if changed else "FAIL", id, verb, str(before), str(now)])
			if not changed:
				bad += 1
			after[id] = now
			var fp := n.focus_global()
			dev.camera_at(0, fp + (n.global_basis.z * 16.0) + Vector3(4, 6, 0), fp)
			await dev.wait(0.3)
			await _house_shot(dev, "ix_%s" % id.replace(".", "_"))
		dev.camera_release(0)
		# leave: the room is freed; come back: rebuilt objects must show the same state
		h.teleport(p.pawn, "bedroom.spawn")
		var t := 0.0
		while h.is_loaded(room) and t < 8.0:
			await dev.wait(0.25)
			t += 0.25
		dev.log_line("%s unloaded: %s (live %s ids now %d)" % [room, not h.is_loaded(room), room, Interact.live_ids().filter(func(x: String) -> bool: return x.begins_with(room + ".") and Interact.find(x) != null).size()])
		if h.is_loaded(room):
			bad += 1
		h.teleport(p.pawn, room + ".spawn")
		await dev.wait(1.5)
		for id: String in after:
			var n: Interactable = Interact.find(id)
			var reg := Interact.get_state(id)
			var ok := n != null and str(n.state) == str(reg)
			dev.log_line("%s %s after reload: node %s registry %s" % ["PASS" if ok else "FAIL", id, str(n.state) if n else "missing", str(reg)])
			if not ok:
				bad += 1
		await _house_shot(dev, "ix_%s_reloaded" % room)
	dev.log_line("house_interact RESULT: %s (%d failures)" % ["PASS" if bad == 0 else "FAIL", bad])
	if bad > 0:
		dev.exit_code = 3


## Doors, cat flap, vent and phone (house-lane objects): verbs, locks, what physically fits through
## (shape queries: trooper capsule, vehicle box), the hallway nav rebake after a door change, the cat
## flap / vent routes on the nav, screenshots. shot.ps1 -Scenario house_objects [-Low]
func sc_house_objects(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "interactables": true, "house_start": "hallway",
		"time_limit": 9999.0, "score_limit": 99999})
	var h: House = m.house
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 99999.0
	Interact.dev_ignore_range = true
	var bad := [0]
	var check := func(what: String, ok: bool) -> void:
		dev.log_line("%s %s" % ["PASS" if ok else "FAIL", what])
		if not ok:
			bad[0] += 1
	for id in h.recs:
		h.preload_room(id)
	var t := 0.0
	while t < 60.0 and not (h.rooms_loaded.size() == h.recs.size() and h.nav_ready_for(h.recs.keys())):
		await dev.wait(0.25)
		t += 0.25
	h._open_ready_gates(true)
	await dev.wait(0.5)
	var ids: Array = Interact.live_ids().filter(func(x: String) -> bool: return Interact.find(x) != null and (x.begins_with("hallway.") or x.ends_with("cat_flap") or x.ends_with(".vent")))
	dev.log_line("house objects: %s" % ", ".join(ids))
	for want in ["hallway.door_bedroom", "hallway.door_kitchen", "hallway.door_bathroom", "hallway.door_living_room", "hallway.phone", "kitchen.cat_flap", "bathroom.vent"]:
		check.call("%s registered" % want, Interact.find(want) != null)
	var space := m.get_world_3d().direct_space_state
	var fits := func(center: Vector3, size: Vector3) -> bool:   # true = nothing solid there
		var q := PhysicsShapeQueryParameters3D.new()
		var box := BoxShape3D.new()
		box.size = size
		q.shape = box
		q.transform = Transform3D(Basis.IDENTITY, center + Vector3.UP * (size.y * 0.5 + 0.05))
		q.collision_mask = Layers.WORLD
		return space.intersect_shape(q, 1).is_empty()
	# --- doors ---
	for room in ["bedroom", "kitchen", "bathroom", "living_room"]:
		var did: String = "hallway.door_" + room
		var d: Dictionary = {}
		for dd in h.doors:
			if dd.b == room and dd.kind == "door":
				d = dd
		var c: Vector3 = d.pos
		var st := Interact.get_state(did)
		dev.log_line("%s default %s" % [did, str(st)])
		var trooper := Vector3(1.2, 1.9, 1.2)
		var tank := Vector3(5.0, 4.0, 5.0)
		# shut, crawl gap: the trooper fits under the door (in the hallway, just outside the opening), a tank does not
		Interact.set_state(did, {"open": false, "crawl": true})
		await dev.wait(1.0)
		var under := c - (d.normal as Vector3) * 5.0
		check.call("%s shut + crawl: trooper fits under the leaf" % did, fits.call(under, trooper))
		check.call("%s shut + crawl: a tank does not" % did, not fits.call(under, tank))
		Interact.set_state(did, {"crawl": false})
		await dev.wait(0.3)
		check.call("%s shut tight: trooper blocked" % did, not fits.call(under, trooper))
		# lock: requests refused
		Interact.set_locked(did, true, "It's stuck.")
		Interact.request(p, did, "open")
		await dev.wait(0.3)
		check.call("%s locked: open refused" % did, not bool(Interact.get_state(did).get("open", false)))
		Interact.set_locked(did, false)
		Interact.request(p, did, "open")
		await dev.wait(1.2)
		check.call("%s unlocked: opens" % did, bool(Interact.get_state(did).get("open", false)))
		check.call("%s open: a tank passes the opening" % did, fits.call(c - (d.normal as Vector3) * 2.0, Vector3(5.0, 4.0, 2.0)))
	# shots: bedroom door shut with its crawl gap, the bathroom door shut tight (draught excluder)
	Interact.set_state("hallway.door_bedroom", {"open": false, "crawl": true})
	Interact.set_state("hallway.door_bathroom", {"open": false, "crawl": false})
	await dev.wait(1.2)
	for room in ["bedroom", "bathroom"]:
		var d: Dictionary = {}
		for dd in h.doors:
			if dd.b == room and dd.kind == "door":
				d = dd
		dev.camera_at(0, (d.pos as Vector3) - (d.normal as Vector3) * 22.0 + Vector3.UP * 5.0 + (d.tangent as Vector3) * 6.0, (d.pos as Vector3) + Vector3.UP * 4.0)
		await dev.wait(0.4)
		await _house_shot(dev, "door_%s_shut" % room)
	# nav: the shut-tight bathroom door blocks (after the rebake), the crawl gap does not
	await dev.wait(3.0)
	var path := m.nav_path(h.marker("hallway.start").origin, h.marker("bathroom.start").origin)
	var end: Vector3 = path[path.size() - 1] if path.size() > 0 else Vector3.INF
	check.call("nav: bathroom door shut tight blocks the path (ends %.0f away)" % end.distance_to(h.marker("bathroom.start").origin), end.distance_to(h.marker("bathroom.start").origin) > 6.0)
	var seq: Array = []
	for q in path:
		var r := h.room_of(q)
		if seq.is_empty() or seq[-1] != r:
			seq.append(r)
	dev.log_line("  path rooms %s; %s" % [str(seq), str(h.events.filter(func(e: String) -> bool: return e.contains("nav")))])
	path = m.nav_path(h.marker("hallway.start").origin, h.marker("bedroom.start").origin)
	end = path[path.size() - 1] if path.size() > 0 else Vector3.INF
	check.call("nav: under the bedroom door's crawl gap (ends %.1f away)" % end.distance_to(h.marker("bedroom.start").origin), end.distance_to(h.marker("bedroom.start").origin) < 3.0)
	Interact.set_state("hallway.door_bathroom", {"open": true, "crawl": true})
	# --- cat flap ---
	var flap: Dictionary = {}
	var vent: Dictionary = {}
	for dd in h.doors:
		if dd.kind == "cat_flap":
			flap = dd
		elif dd.kind == "vent":
			vent = dd
	check.call("cat flap: open to a trooper", fits.call(flap.pos, Vector3(1.2, 1.9, 2.0)))
	Interact.set_locked("kitchen.cat_flap", true, "Locked.")
	await dev.wait(0.6)
	var kflap: Vector3 = (flap.pos as Vector3) - (flap.normal as Vector3) * 3.4
	check.call("cat flap: locked = shut", not fits.call(kflap, Vector3(1.2, 1.9, 1.0)))
	Interact.set_locked("kitchen.cat_flap", false)
	await dev.wait(0.6)
	check.call("cat flap: unlocked again", fits.call(kflap, Vector3(1.2, 1.9, 1.0)))
	var before := int(Interact.get_state("kitchen.cat_flap").get("passes", 0))
	_teleport_to(p.trooper, (flap.pos as Vector3) - (flap.normal as Vector3) * 8.0)
	await dev.wait(0.3)
	for k in 40:
		p.trooper.global_position = ((flap.pos as Vector3) - (flap.normal as Vector3) * 8.0).lerp((flap.pos as Vector3) + (flap.normal as Vector3) * 8.0, float(k) / 39.0) + Vector3.UP * 0.1
		await get_tree().physics_frame
	await dev.wait(0.2)
	check.call("cat flap: counted a pass", int(Interact.get_state("kitchen.cat_flap").get("passes", 0)) > before)
	dev.camera_at(0, (flap.pos as Vector3) - (flap.normal as Vector3) * 26.0 + Vector3(0, 7, 0) + (flap.tangent as Vector3) * 8.0, (flap.pos as Vector3) + Vector3.UP * 4.0)
	await dev.wait(0.4)
	await _house_shot(dev, "cat_flap_kitchen")
	dev.camera_at(0, (flap.pos as Vector3) + (flap.normal as Vector3) * 24.0 + Vector3(0, 6, 0) - (flap.tangent as Vector3) * 6.0, (flap.pos as Vector3) + Vector3.UP * 4.0)
	await dev.wait(0.4)
	await _house_shot(dev, "cat_flap_living")
	path = m.nav_path(h.marker("kitchen.cat_flap").origin, h.marker("living_room.cat_flap").origin)
	check.call("nav: through the cat flap (%.0f units)" % _path_len(path), path.size() > 1 and path[path.size() - 1].distance_to(h.marker("living_room.cat_flap").origin) < 3.0 and _path_len(path) < 60.0)
	# --- vent ---
	var vgr: Vector3 = (vent.pos as Vector3) - (vent.normal as Vector3) * (float(vent.depth) * 0.5)
	check.call("vent: grille shut", not fits.call(vgr, Vector3(1.2, 1.9, 0.6)))
	Interact.set_locked("bathroom.vent", true, "It's stuck.")
	Interact.request(p, "bathroom.vent", "push")
	await dev.wait(0.3)
	check.call("vent: locked = push refused", not bool(Interact.get_state("bathroom.vent").get("open", false)))
	Interact.set_locked("bathroom.vent", false)
	dev.camera_at(0, vgr - (vent.normal as Vector3) * 18.0 + Vector3(0, 6, 0) + (vent.tangent as Vector3) * 5.0, vgr + Vector3.UP * 3.0)
	await dev.wait(0.3)
	await _house_shot(dev, "vent_shut")
	Interact.request(p, "bathroom.vent", "push")
	await dev.wait(0.8)
	check.call("vent: pops open", bool(Interact.get_state("bathroom.vent").get("open", false)))
	check.call("vent: a trooper fits in the duct", fits.call(vent.pos, Vector3(1.2, 1.9, 2.0)))
	await _house_shot(dev, "vent_open")
	dev.camera_at(0, (vent.pos as Vector3) + (vent.normal as Vector3) * (float(vent.depth) * 0.5 + 16.0) + Vector3(0, 6, 0), (vent.pos as Vector3) + Vector3.UP * 3.0)
	await dev.wait(0.3)
	await _house_shot(dev, "vent_kitchen_end")
	path = m.nav_path(h.marker("bathroom.vent").origin, h.marker("kitchen.vent").origin)
	check.call("nav: through the vent (%.0f units)" % _path_len(path), path.size() > 1 and path[path.size() - 1].distance_to(h.marker("kitchen.vent").origin) < 3.0 and _path_len(path) < 60.0)
	# --- hall light switch ---
	check.call("hallway.light_switch registered", Interact.find("hallway.light_switch") != null)
	var lamps: Array = (h.rooms_loaded["hallway"] as Node).find_children("CeilingLamp*", "OmniLight3D", true, false)
	var on0 := bool(Interact.get_state("hallway.light_switch").get("on", false))
	Interact.request(p, "hallway.light_switch", "toggle")
	await dev.wait(0.4)
	var lit := lamps.filter(func(l: Node) -> bool: return (l as Node3D).visible).size()
	check.call("hall light: was on %s, toggled -> %d of %d lamps lit" % [on0, lit, lamps.size()], lamps.size() == 3 and on0 and lit == 0)
	var hp: Dictionary = h.light.params["hallway"]
	var hd: Dictionary = h.light._dark("hallway", hp)
	check.call("hall light off: the hallway mood darkens (ambient %.2f -> %.2f, exposure %.2f -> %.2f)" % [hp.amb_e, hd.amb_e, hp.exposure, hd.exposure],
		float(hd.amb_e) < float(hp.amb_e) and float(hd.exposure) < float(hp.exposure))
	if Interact.find("kitchen.curtains") != null:
		Interact.set_state("kitchen.curtains", {"open": false})
		var kd: Dictionary = h.light._dark("kitchen", h.light.params["kitchen"])
		check.call("kitchen curtains shut: its sun is cut (%.2f)" % kd.sun_e, float(kd.sun_e) == 0.0)
		Interact.set_state("kitchen.curtains", {"open": true})
	var sw: Node3D = Interact.find("hallway.light_switch")
	if sw:
		dev.camera_at(0, sw.global_position + Vector3(10, 30, -30), sw.global_position + Vector3(0, 20, 0))
		await dev.wait(0.4)
		await _house_shot(dev, "hall_light_off")
	Interact.request(p, "hallway.light_switch", "toggle")
	await dev.wait(0.4)
	# --- phone ---
	Interact.request(p, "hallway.phone", "press")
	await dev.wait(0.5)
	check.call("phone: message played", int(Interact.get_state("hallway.phone").get("plays", 0)) == 1)
	var ph: Node3D = Interact.find("hallway.phone")
	if ph:
		dev.camera_at(0, ph.global_position + Vector3(6, 9, -14), ph.global_position + Vector3(0, 1, 0))
		await dev.wait(0.3)
		await _house_shot(dev, "phone")
	dev.log_line("house_objects RESULT: %s (%d failures)" % ["PASS" if bad[0] == 0 else "FAIL", bad[0]])
	if bad[0] > 0:
		dev.exit_code = 3


func _teleport_to(pawn: Node3D, pos: Vector3) -> void:
	pawn.global_position = pos + Vector3.UP * 0.1
	pawn.reset_physics_interpolation()


## Memory budget in the story's real config (StoryLaunch: mode story, house_toys false, objects on, the
## chapter's named toys): the player stands at --at marker (default kitchen.cat_flap: kitchen + living
## room loaded). shot.ps1 -Scenario house_story_budget [-Low] [-Extra "--ch=2,--at=kitchen.cat_flap"]
func sc_house_story_budget(dev: Node) -> void:
	sc.call("_bench_seed", dev)
	var slot := 2
	StoryState.delete_slot(slot)
	StoryState.set_current(null)
	var ch := int(dev.args.get("ch", "2"))
	var st := StoryState.new()
	st.slot = slot
	st.chapter = ch
	var c := StoryData.chapter(ch)
	var at := str(dev.args.get("at", "kitchen.cat_flap"))
	st.room = at.get_slice(".", 0)
	st.marker = at   # the match starts right there (no teleport: peaks are the state measured)
	st.save()
	StoryLaunch.start(slot, false)
	while Game.match_node == null or not Game.match_node.is_node_ready():
		await get_tree().process_frame
	await dev.frames(8)
	var m: Match = Game.match_node
	m.config["stay_after_end"] = true
	var h: House = m.house
	var p := m.local_participants()[0]
	dev.script_controller(p)
	p.pawn.set("invulnerable_time", 99999.0)
	if h.marker(at).origin.distance_to(p.pawn.global_position) > 6.0:
		h.teleport(p.pawn, at)
	var dur := float(dev.args.get("dur", "30"))
	var t := 0.0
	var pipes_mid := 0
	while t < dur:
		await dev.wait(5.0)
		t += 5.0
		dev.ws_now()
		dev._track_peaks(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
		if t <= dur - 15.0:
			pipes_mid = int(dev.snapshot().pipelines)
	dev.log_line("rooms loaded: %s, pawns %d" % [", ".join(h.rooms_loaded.keys()), m.pawns_root.get_child_count()])
	var bd: Dictionary = dev.breakdown("house_story_budget")
	var s: Dictionary = dev.snapshot()
	var measured := {
		"ws": dev.peaks.ws, "mem": dev.peaks.mem, "vid": dev.peaks.vid, "tex_res": bd.tex_mb, "nodes": dev.peaks.nodes,
		"objs": dev.peaks.objs, "draws": dev.peaks.draws, "shaders": bd.draw_shaders, "pipelines_late": int(s.pipelines) - pipes_mid, "orphans": s.orphans,
	}
	if not MemBudget.check(dev, MemBudget.profile_name(1), measured):
		dev.exit_code = 4
	StoryState.delete_slot(slot)


## Lock-step passages: crawl kitchen -> living room through the cat flap and back, then bathroom -> kitchen
## through the vent (grille popped first). Logs which rooms are in memory at every step (never two of the
## passage's rooms at once), how long the player waits in the dark tunnel, and the memory.
## shot.ps1 -Scenario house_passages [-Low] [-Extra "--story=1"]
func sc_house_passages(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "interactables": true, "house_start": "kitchen",
		"house_toys": not dev.args.has("story"), "time_limit": 9999.0, "score_limit": 99999})
	var h: House = m.house
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 99999.0
	var pawn: Node3D = p.trooper
	var bad := [0]
	var check_obj := func(what: String, ok: bool) -> void:
		dev.log_line("%s %s" % ["PASS" if ok else "FAIL", what])
		if not ok:
			bad[0] += 1
	var max_rooms := [0, ""]
	var watch := func() -> void:
		if h.rooms_loaded.size() > int(max_rooms[0]):
			max_rooms[0] = h.rooms_loaded.size()
			max_rooms[1] = str(h.rooms_loaded.keys())
	var flap: Dictionary = {}
	var vent: Dictionary = {}
	for dd in h.doors:
		if dd.kind == "cat_flap":
			flap = dd
		elif dd.kind == "vent":
			vent = dd
	h.teleport(pawn, "kitchen.cat_flap")
	await dev.wait(3.0)
	check_obj.call("kitchen.cat_flap is the House's (exists with %s)" % str(h.rooms_loaded.keys()), Interact.find("kitchen.cat_flap") != null)
	_house_mem(dev, h, "at the cat flap (kitchen side)")
	for leg in [[flap, 1.0, "kitchen -> living_room"], [flap, -1.0, "living_room -> kitchen"]]:
		var d: Dictionary = leg[0]
		var sgn: float = leg[1]
		var n: Vector3 = (d.normal as Vector3) * sgn
		var c: Vector3 = d.pos
		var dest: String = str(d.b) if sgn > 0.0 else str(d.a)
		await _house_walk(dev, m, pawn, rc, c - n * (float(d.depth) * 0.5 + 6.0), 14.0)
		await _house_walk(dev, m, pawn, rc, c, 8.0)
		var t0 := Time.get_ticks_msec()
		var waited := 0.0
		while waited < 12.0:
			watch.call()
			var open := false
			for g in h._gates:
				if g.door == d and (g.rooms as Array).has(dest) and not bool(g.closed):
					open = true
			if open:
				break
			await get_tree().process_frame
			waited = (Time.get_ticks_msec() - t0) / 1000.0
		dev.log_line("%s: waited %.2f s in the tunnel, in memory then: %s" % [leg[2], waited, str(h.rooms_loaded.keys())])
		if waited >= 12.0:
			bad[0] += 1
		await _house_shot(dev, "passage_%s" % str(leg[2]).replace(" -> ", "_to_"))
		await _house_walk(dev, m, pawn, rc, c + n * (float(d.depth) * 0.5 + 8.0), 8.0)
		await dev.wait(2.5)
		watch.call()
		_house_mem(dev, h, "after %s" % leg[2])
	# vent, the story's ch.5 way: from the kitchen into the duct, push the bathroom grille open from inside
	Interact.dev_ignore_range = true
	h.teleport(pawn, "kitchen.vent")
	await dev.wait(2.0)
	var vn: Vector3 = vent.normal
	check_obj.call("bathroom.vent exists with only the kitchen side loaded (%s)" % str(h.rooms_loaded.keys()), Interact.find("bathroom.vent") != null)
	await _house_walk(dev, m, pawn, rc, vent.pos, 8.0)
	await dev.wait(0.5)
	Interact.request(p, "bathroom.vent", "push")
	var t2 := Time.get_ticks_msec()
	var w3 := 0.0
	while w3 < 12.0:
		watch.call()
		var open3 := false
		for g in h._gates:
			if g.door == vent and (g.rooms as Array).has("bathroom") and not bool(g.closed):
				open3 = true
		if open3:
			break
		await get_tree().process_frame
		w3 = (Time.get_ticks_msec() - t2) / 1000.0
	dev.log_line("kitchen -> bathroom (vent, grille pushed from inside): open %s, waited %.2f s, in memory then: %s" % [bool(Interact.get_state("bathroom.vent").get("open", false)), w3, str(h.rooms_loaded.keys())])
	if w3 >= 12.0:
		bad[0] += 1
	await _house_walk(dev, m, pawn, rc, (vent.pos as Vector3) - vn * (float(vent.depth) * 0.5 + 8.0), 8.0)
	await dev.wait(2.0)
	watch.call()
	# and back: bathroom -> kitchen through the open duct
	await _house_walk(dev, m, pawn, rc, vent.pos, 8.0)
	var t1 := Time.get_ticks_msec()
	var w2 := 0.0
	while w2 < 12.0:
		watch.call()
		var open2 := false
		for g in h._gates:
			if g.door == vent and (g.rooms as Array).has("kitchen") and not bool(g.closed):
				open2 = true
		if open2:
			break
		await get_tree().process_frame
		w2 = (Time.get_ticks_msec() - t1) / 1000.0
	dev.log_line("bathroom -> kitchen (vent): waited %.2f s in the duct, in memory then: %s" % [w2, str(h.rooms_loaded.keys())])
	await _house_walk(dev, m, pawn, rc, (vent.pos as Vector3) + vn * (float(vent.depth) * 0.5 + 8.0), 8.0)
	await dev.wait(2.0)
	watch.call()
	_house_mem(dev, h, "after the vent")
	dev.log_line("most rooms in memory at once: %d %s" % [max_rooms[0], max_rooms[1]])
	var both := false
	for e in h.events:
		pass
	dev.log_line("house_passages RESULT: %s" % ("PASS" if bad[0] == 0 and int(max_rooms[0]) <= 2 else "FAIL"))
	for e in h.events:
		dev.log_line("  stream " + e)


## Which Performance monitors a build reports (release templates drop some): prints them one by one.
func sc_monprobe(dev: Node) -> void:
	for pair in [["MEMORY_STATIC", Performance.MEMORY_STATIC], ["MEMORY_STATIC_MAX", Performance.MEMORY_STATIC_MAX], ["VIDEO_MEM", Performance.RENDER_VIDEO_MEM_USED],
			["TEX", Performance.RENDER_TEXTURE_MEM_USED], ["BUF", Performance.RENDER_BUFFER_MEM_USED], ["OBJECTS", Performance.OBJECT_COUNT],
			["NODES", Performance.OBJECT_NODE_COUNT], ["ORPHANS", Performance.OBJECT_ORPHAN_NODE_COUNT], ["DRAWS", Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME],
			["PIPE_MESH", Performance.PIPELINE_COMPILATIONS_MESH], ["TIME_PROCESS", Performance.TIME_PROCESS]]:
		print("[monprobe] %s = %s" % [pair[0], str(Performance.get_monitor(pair[1]))])
	dev.log_line("monprobe ws_now=%.0f" % dev.ws_now())
	dev.log_line("snapshot: " + str(dev.snapshot()))


## Quit while a room is building on the worker thread (exit must not hang): preload a room, end at once.
func sc_house_quitbuild(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "interactables": true, "house_start": "hallway"})
	var h: House = m.house
	await dev.wait(1.0)
	for id in ["living_room", "kitchen", "bedroom"]:
		if not h.is_loaded(id):
			h.preload_room(id)
			break
	await dev.wait(float(dev.args.get("after", "0.4")))
	dev.log_line("quitting while building '%s' (task %d)" % [h._building, h._task])


## Hallway extras (shot.ps1 -Scenario house_hall): the hall cabinet's drawers and doors, the radiator valve,
## the coat pocket and the shoe rack through Interact; a trooper walks the craft-stick staircase to the top
## of the cabinet with no jump; time of day changed live (whole flat, then one room).
func sc_house_hall(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "interactables": true, "house_start": "hallway",
		"time_limit": 9999.0, "score_limit": 99999})
	var h: House = m.house
	var p := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(p)
	p.trooper.invulnerable_time = 99999.0
	Interact.dev_ignore_range = true
	var bad := [0]
	var check := func(what: String, ok: bool) -> void:
		dev.log_line("%s %s" % ["PASS" if ok else "FAIL", what])
		if not ok:
			bad[0] += 1
	await dev.wait(1.5)
	# --- objects ---
	var ids := ["hallway.cabinet_1", "hallway.cabinet_2", "hallway.cabinet_3", "hallway.cabinet_4", "hallway.radiator_valve", "hallway.coat_pocket", "hallway.shoe_rack"]
	for id: String in ids:
		check.call("%s registered" % id, Interact.find(id) != null)
	dev.camera_at(0, _house_pt(h, "hallway", Vector3(-12, 40, 12)), _house_pt(h, "hallway", Vector3(-46, 30, -24)))
	await dev.wait(0.6)
	await dev.shot("hall_cabinet_closed")
	for id: String in ids:
		if Interact.find(id) == null:
			continue
		var verb := str(Interact.find(id).call("primary_verb"))
		Interact.request(p, id, verb)
		await dev.wait(0.7)
		var st := Interact.get_state(id)
		check.call("%s %s -> %s" % [id, verb, str(st)], bool(st.get("open", st.get("on", false))))
	await dev.wait(0.5)
	await dev.shot("hall_cabinet_open")
	dev.camera_at(0, _house_pt(h, "hallway", Vector3(38, 12, -8)), _house_pt(h, "hallway", Vector3(52, 2, 17)))
	await dev.wait(0.4)
	await dev.shot("hall_coat_pocket")
	dev.camera_at(0, _house_pt(h, "hallway", Vector3(10, 10, 10)), _house_pt(h, "hallway", Vector3(14, 2, 27)))
	await dev.wait(0.4)
	await dev.shot("hall_shoe_rack")
	dev.camera_at(0, _house_pt(h, "hallway", Vector3(0, 10, -14)), _house_pt(h, "hallway", Vector3(9, 4, -29)))
	await dev.wait(0.4)
	await dev.shot("hall_valve")
	# an open drawer is a step: stand in it
	var dr: Node = Interact.find("hallway.cabinet_2")
	if dr:
		var top: Vector3 = (dr.get("box") as Node3D).global_transform * Vector3(0, 0.5, -4.0)
		p.pawn.global_position = top
		p.pawn.velocity = Vector3.ZERO
		await dev.wait(1.0)
		check.call("a toy stands in the open drawer (y %.1f)" % (p.pawn.global_position.y - h.recs.hallway.xform.origin.y), p.pawn.global_position.y > top.y - 4.5)
	for id: String in ids:
		if Interact.find(id):
			Interact.set_state(id, {"on": false} if id.ends_with("valve") else {"open": false})
	await dev.wait(0.8)
	# --- the staircase, walked (no jump input at all) ---
	var hx: Transform3D = h.recs.hallway.xform
	var c := hx * HallwayRoom.STAIRS
	var base := h.marker("hallway.stairs_base")
	p.pawn.global_position = base.origin + Vector3.UP * 0.3
	p.pawn.velocity = Vector3.ZERO
	await dev.wait(0.5)
	dev.camera_at(0, hx * Vector3(-6, 40, 20), hx * Vector3(-40, 30, -24))
	var t0 := Time.get_ticks_msec()
	var best := 0.0
	var shot_mid := false
	while Time.get_ticks_msec() - t0 < 90000:
		var pos := p.pawn.global_position
		var lp := hx.affine_inverse() * pos
		best = maxf(best, lp.y)
		if lp.y > HallwayRoom.CAB_SIZE.y - 0.5 and lp.x < HallwayRoom.STAIRS.x - HallwayRoom.STAIR_R - 1.0:
			break
		var rel := Vector3(lp.x - HallwayRoom.STAIRS.x, 0, lp.z - HallwayRoom.STAIRS.z)
		var to := Vector3.ZERO
		if lp.y > HallwayRoom.CAB_SIZE.y - 1.2 and rel.x < -2.0 and absf(rel.z) < 1.6:
			to = Vector3(-1, 0, 0)      # on the last step (it points west): off it, onto the cabinet
		else:
			var a := atan2(-rel.z, rel.x)  # same angle convention as the sticks (dir = cos a, -sin a)
			var tang := Vector3(-sin(a), 0, -cos(a))
			var r := rel.length()
			to = (tang + rel.normalized() * clampf((5.0 - r) * 0.35, -0.6, 0.6)).normalized()
		var wto := hx.basis * to
		rc.set_aim(atan2(-wto.x, -wto.z), -0.2)
		rc.state.move = Vector2(0, 1)
		if not shot_mid and lp.y > 35.0:
			shot_mid = true
			await dev.shot("hall_stairs_mid")
		await get_tree().physics_frame
	rc.state.move = Vector2.ZERO
	var lp_end := hx.affine_inverse() * p.pawn.global_position
	dev.log_line("stairs: reached y %.1f (best %.1f) in %.1f s, at %s" % [lp_end.y, best, (Time.get_ticks_msec() - t0) / 1000.0, str(lp_end)])
	check.call("trooper walks the staircase to the cabinet top", lp_end.y > HallwayRoom.CAB_SIZE.y - 1.0)
	dev.camera_at(0, hx * Vector3(-20, 84, 14), hx * Vector3(-52, 70, -24))
	await dev.wait(0.6)
	await dev.shot("hall_cabinet_top")
	# --- time of day ---
	dev.camera_at(0, _house_pt(h, "hallway", Vector3(60, 30, 20)), _house_pt(h, "hallway", Vector3(-40, 10, -10)))
	await dev.wait(0.8)
	var e0 := float(h.light.cur.get("sun_e", 0.0)) + float(h.light.cur.get("amb_e", 0.0))
	await dev.shot("hall_tod_before")
	h.set_time_of_day("night")
	await dev.wait(3.0)
	var e1 := float(h.light.cur.get("sun_e", 0.0)) + float(h.light.cur.get("amb_e", 0.0))
	await dev.shot("hall_tod_night")
	dev.log_line("time of day: %s -> %s, sun+ambient energy %.2f -> %.2f" % ["afternoon", h.time_of_day("hallway"), e0, e1])
	check.call("night changes the hallway's mood", absf(e1 - e0) > 0.05 and h.time_of_day("hallway") == "night")
	h.set_time_of_day("golden", "kitchen")
	check.call("per-room time: kitchen golden, hallway night", h.time_of_day("kitchen") == "golden" and h.time_of_day("hallway") == "night")
	dev.log_line("HOUSE HALL RESULT: %s (%d failed)" % ["PASS" if bad[0] == 0 else "FAIL", bad[0]])
	dev.log_line("events: %s" % ", ".join(h.events.slice(maxi(0, h.events.size() - 4))))


## Matches replaced while a room streams in (shot.ps1 -Scenario house_rematch [-Extra "--house_nothread"]):
## a story-style back-to-back relaunch must not run a build step on a House that left the tree
## (house.gd _build: get_tree() on null). n rounds, the replacement at a different moment each time.
func sc_house_rematch(dev: Node) -> void:
	var rounds := int(dev.args.get("n", "8"))
	var hit := 0
	for r in rounds:
		var old := Game.match_node
		Game.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "interactables": true, "house_start": "hallway", "stay_after_end": true})
		while Game.match_node == null or Game.match_node == old or not Game.match_node.is_node_ready():
			await get_tree().process_frame
		var m: Match = Game.match_node
		var h: House = m.house
		await dev.wait(0.3)
		for id in ["living_room", "kitchen", "bedroom", "bathroom"]:
			if not h.is_loaded(id):
				h.preload_room(id)
				break
		# wait until a streamed build is in flight, then a little more (a different step each round)
		var t := 0.0
		while h._building == "" and t < 5.0:
			await get_tree().process_frame
			t += get_process_delta_time()
		for k in r * 3:
			await get_tree().process_frame
		if h._building != "":
			hit += 1
		dev.log_line("round %d: replacing the match while building '%s' (task %d)" % [r + 1, h._building, h._task])
	await dev.wait(1.0)
	dev.log_line("HOUSE REMATCH: %d rounds, %d replaced mid-build (check stderr: no SCRIPT ERROR)" % [rounds, hit])


## Streaming stability (shot.ps1 -Scenario house_circle): the player circles and hovers mid-hallway near the
## hall cabinet for --dur seconds (the ch.7 flight pattern): rooms must not load / free in a loop. Then
## the bedroom and bathroom doors are shut + locked: standing mid-hallway keeps only the hallway (and an
## open room's neighbour). Then quit to the menu while a room builds (must not hang).
func sc_house_circle(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "interactables": true, "house_start": "hallway",
		"time_limit": 9999.0, "score_limit": 99999})
	var h: House = m.house
	var p := m.local_participants()[0]
	dev.script_controller(p)
	p.trooper.invulnerable_time = 99999.0
	var hx: Transform3D = h.recs.hallway.xform
	await dev.wait(1.0)
	var loads0 := 0
	for id in h.stats:
		loads0 += int(h.stats[id].loads)
	var dur := float(dev.args.get("dur", "60"))
	if dev.args.has("skip_circle"):
		dur = 0.0
	var t := 0.0
	while t < dur:
		# a lazy loop over the cabinet end of the hallway, rising and falling (radius 26, 20..60 high)
		var a := t * 0.6
		var lp := Vector3(-40.0 + cos(a) * 26.0, 40.0 + sin(t * 0.37) * 20.0, sin(a) * 22.0)
		p.pawn.global_position = hx * lp
		(p.pawn as CharacterBody3D).velocity = Vector3.ZERO
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	var loads := -loads0
	for id in h.stats:
		loads += int(h.stats[id].loads)
	dev.log_line("circle %.0f s: %d room loads, loaded now %s" % [dur, loads, ", ".join(h.rooms_loaded.keys())])
	dev.log_line("%s no load ping-pong (%d loads in %.0f s, max %d)" % ["PASS" if loads <= int(dur / 20.0) else "FAIL", loads, dur, int(dur / 20.0)])
	for ev in h.events.slice(maxi(0, h.events.size() - 12)):
		dev.log_line("  " + str(ev))
	# locked doors: only the hallway (the kitchen / living room are open: one of them may be prefetched)
	for did in ["hallway.door_bedroom", "hallway.door_bathroom"]:
		Interact.set_state(did, {"open": false, "crawl": true})
		Interact.set_locked(did, true, "")
	p.pawn.global_position = hx * Vector3(-40, 0.5, -10)
	await dev.wait(14.0)
	var barred := h.rooms_loaded.has("bedroom") or h.rooms_loaded.has("bathroom")
	dev.log_line("%s locked doors: rooms loaded mid-hallway %s" % ["FAIL" if barred else "PASS", ", ".join(h.rooms_loaded.keys())])
	# at the bedroom door (the crawl gap): it loads
	p.pawn.global_position = hx * Vector3(-70, 0.5, 0)
	var w := 0.0
	while not h.rooms_loaded.has("bedroom") and w < 15.0:
		await dev.wait(0.25)
		w += 0.25
	dev.log_line("%s at the locked bedroom door: bedroom loads (%.1f s)" % ["PASS" if h.rooms_loaded.has("bedroom") else "FAIL", w])
	for ev in h.events.slice(maxi(0, h.events.size() - 20)):
		dev.log_line("  " + str(ev))
	dev.log_line("  building '%s' task %d queue %s" % [h._building, h._task, str(h._queue)])
	# quit to the menu in the middle of a streamed build
	for did in ["hallway.door_bedroom", "hallway.door_bathroom"]:
		Interact.set_locked(did, false, "")
	p.pawn.global_position = hx * Vector3(36, 0.5, -24)
	w = 0.0
	while h._building == "" and w < 15.0:
		await get_tree().process_frame
		w += get_process_delta_time()
	dev.log_line("quitting to the menu while building '%s' (task %d)" % [h._building, h._task])
	var q0 := Time.get_ticks_msec()
	Game.go_to_menu()
	while Game.match_node != null and Time.get_ticks_msec() - q0 < 20000:
		await get_tree().process_frame
	dev.log_line("%s back at the menu in %d ms" % ["PASS" if Game.match_node == null else "FAIL", Time.get_ticks_msec() - q0])


## Load / unload cycles (shot.ps1 -Scenario house_cycle [-Extra "--n=4,--mode=stream|teleport"]): the player
## goes hallway -> each room -> hallway, n times; working set, private bytes, VRAM and static after each lap.
## A leak outside Godot's tracked memory shows as ws/private growing lap after lap while static stays flat.
func sc_house_cycle(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "interactables": true, "house_start": "hallway",
		"time_limit": 9999.0, "score_limit": 99999, "house_toys": not dev.args.has("notoys")})
	var h: House = m.house
	var p := m.local_participants()[0]
	dev.script_controller(p)
	p.trooper.invulnerable_time = 99999.0
	var n := int(dev.args.get("n", "4"))
	var mode := str(dev.args.get("mode", "teleport"))
	await dev.wait(3.0)
	var lap_line := func(lap: int) -> void:
		dev.ws_refresh()
		await dev.wait(1.5)
		var loads := 0
		for id in h.stats:
			loads += int(h.stats[id].loads)
		dev.log_line("CYCLE lap %d at %.0f s: bake %s ws=%.0f MB static=%.1f MB vid=%.0f MB buf=%.0f MB objs=%d res=%d loads=%d rooms %s" % [lap, Time.get_ticks_msec() / 1000.0, str(MeshBake.stats), dev.ws_mb,
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.OBJECT_COUNT),
			Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), loads, ",".join(h.rooms_loaded.keys())])
	await lap_line.call(0)
	for lap in n:
		for room in ["bedroom", "kitchen", "bathroom", "living_room"]:
			if mode == "teleport":
				h.teleport(p.pawn, room + ".start")
			else:
				await h.teleport_async(p.pawn, room + ".start")
			await dev.wait(4.0)
			while h._building != "":
				await dev.wait(0.5)
			h.teleport(p.pawn, "hallway.start")
			await dev.wait(3.0)
			while h._building != "":
				await dev.wait(0.5)
		await lap_line.call(lap + 1)


## Bakes every room's merged meshes into res://assets/baked/ (MeshBake), for the current quality, with
## and without Interact objects, then writes the manifest (the builder hash). tools/export.ps1 runs it
## (High and -Low) before exporting; never run it headless (meshes need the real renderer).
func sc_house_bake(dev: Node) -> void:
	MeshBake.write_res = true
	MeshBake.warm()
	var t0 := Time.get_ticks_msec()
	for objects in [false, true]:
		var old := Game.match_node
		Game.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "interactables": objects, "house_start": "hallway",
			"time_limit": 9999.0, "score_limit": 99999, "stay_after_end": true})
		while Game.match_node == null or Game.match_node == old or not Game.match_node.is_node_ready():
			await get_tree().process_frame
		var m: Match = Game.match_node
		var h: House = m.house
		await dev.wait(1.0)
		var p := m.local_participants()[0]
		# (the start room and its neighbour were built, and written, with the match) the others one by one
		for id in h.recs:
			if not h.is_loaded(id):
				h.teleport(p.pawn, id + ".start")
				await dev.wait(0.5)
		dev.log_line("baked objects=%s: %s" % [objects, str(MeshBake.stats)])
	_write_manifest({"hash": MeshBake.source_hash()})
	var total := 0
	var files := 0
	for q in ["q0", "q1", "q2"]:
		var d := DirAccess.open(MeshBake.RES_DIR + q)
		if d:
			for fn in d.get_files():
				files += 1
				total += FileAccess.get_file_as_bytes(MeshBake.RES_DIR + q + "/" + fn).size()
	dev.log_line("HOUSE BAKE: hash %s, quality %d, %d files, %.1f MB in %s, %.0f s" % [MeshBake.source_hash(), Settings.quality, files, total / 1048576.0, MeshBake.RES_DIR, (Time.get_ticks_msec() - t0) / 1000.0])



## The baked files' manifest (res://assets/baked/manifest.json): merges `keys` into what is there.
func _write_manifest(keys: Dictionary) -> void:
	var mf := MeshBake.RES_DIR + "manifest.json"
	var d := {}
	if FileAccess.file_exists(mf):
		var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(mf))
		if old is Dictionary:
			d = old
	d.merge(keys, true)
	d["engine"] = Engine.get_version_info().string
	d["made"] = Time.get_datetime_string_from_system()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MeshBake.RES_DIR))
	var f := FileAccess.open(mf, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "  "))
	f.close()


## Bakes every toy kind's rig (skin + skinned meshes + LODs) into res://assets/baked/rigs/q<quality>/
## (RigSkin disk cache), for the current quality; tools/export.ps1 runs it on High and Low. Windowed.
func sc_rig_bake(dev: Node) -> void:
	RigSkin.write_res = true
	MeshBake.warm()
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "time_limit": 9999.0, "score_limit": 99999})
	await dev.wait(1.0)
	var t0 := Time.get_ticks_msec()
	var kinds: Array = ["trooper"]
	kinds.append_array(ToyRegistry.available())
	var done := 0
	for kind in kinds:
		RigSkin._cache.erase(kind)
		var pw: Pawn = Trooper.new() if kind == "trooper" else ToyRegistry.create(kind)
		if pw == null:
			continue
		pw.position = Vector3(0, -500, 0)
		m.pawns_root.add_child(pw)
		await get_tree().process_frame
		dev.log_line("rig %s: %s" % [kind, str(RigSkin.last_bake)])
		pw.queue_free()
		done += 1
		await get_tree().process_frame
	RigSkin.write_res = false
	_write_manifest({"rig_hash": MeshBake.rig_hash()})
	var bytes := 0
	var dir := MeshBake.RES_DIR + "rigs/q%d/" % Settings.quality
	var d := DirAccess.open(dir)
	if d:
		for fn in d.get_files():
			bytes += FileAccess.get_file_as_bytes(dir + fn).size()
	dev.log_line("RIG BAKE: hash %s, quality %d, %d kinds, %.1f MB, %.0f s" % [MeshBake.rig_hash(), Settings.quality, done, bytes / 1048576.0, (Time.get_ticks_msec() - t0) / 1000.0])


## Memory left behind by a story chapter (shot.ps1 -Scenario story_retain -Low [-Extra "--chapters=5,--inplay"]):
## menu static, the chapter (in play), back to the menu, then each session cache dropped one at a time with
## the static memory it held. What is still above the first menu after every cache is gone is a leak.
func sc_story_retain(dev: Node) -> void:
	var data: Variant = load("res://src/story/story_data.gd")
	var state_cls: Variant = load("res://src/story/story_state.gd")
	var launch: Variant = load("res://src/story/story_launch.gd")
	var mb := func() -> float: return Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var objs := func() -> String: return "objs %d res %d nodes %d orphans %d" % [Performance.get_monitor(Performance.OBJECT_COUNT),
		Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)]
	await dev.wait(2.0)
	var base: float = mb.call()
	dev.log_line("RETAIN menu: static %.1f MB  %s" % [base, objs.call()])
	for c in str(dev.args.get("chapters", "5")).split("+"):
		var st: Object = state_cls.new()
		st.set("slot", 2)
		st.set("chapter", 7 if c == "pg" else int(c))
		var ch: Dictionary = data.call("postgame") if c == "pg" else data.call("chapter", int(c))
		if c == "pg":
			st.set("flags", {"story_done": true})
		st.set("room", str(ch.get("start", "hallway.spawn")).get_slice(".", 0))
		st.set("marker", str(ch.get("start", "hallway.spawn")))
		st.set("toys_unlocked", ["teddy", "racer", "monkey", "robot", "dino", "pirate", "doll", "plane", "tank", "ninja", "knight"])
		st.call("save")
		state_cls.call("set_current", null)
		launch.call("start", 2, false)
		await dev.wait(0.5)
		while Game.match_node == null or not Game.match_node.is_node_ready() or Game.match_node.get("story") == null:
			await get_tree().process_frame
		var dir: Node = Game.match_node.get("story")
		var t := 0.0
		while t < 12.0:
			await dev.wait(0.5)
			t += 0.5
			var dlg: Variant = dir.get("dialogue")
			if dlg and dlg.call("is_blocking"):
				dlg.call("dev_advance")
			var cs: Variant = dir.get("cutscene")
			if cs and int(cs.get("_i")) >= 0:
				cs.call("_end")
		if dev.args.has("room"):
			var hero_p: Variant = Game.match_node.local_participants()[0]
			for lap in int(dev.args.get("laps", "1")):
				for stop in str(dev.args.get("room", "")).split("+"):
					dir.call("teleport_to", hero_p.pawn, stop + ".start")
					await dev.wait(8.0)
					dev.log_line("RETAIN lap %d %s: static %.1f MB  %s | Mats %d MeshGen %d Rig %d WB %d Sfx %d rooms %s" % [lap, stop, mb.call(), objs.call(),
						Mats._cache.size(), MeshGen._cache.size(), RigSkin._cache.size(), WorldBatch._class_cache.size(), Sfx._streams.size(), Game.match_node.house.rooms_loaded.keys()])
		if dev.args.has("inplay"):
			var kinds := {}
			var stack: Array = [ch]
			while not stack.is_empty():
				var o: Variant = stack.pop_back()
				if o is Dictionary:
					var od: Dictionary = o
					if od.has("kind") and (str(od.get("do", "")) == "spawn_enemy" or od.has("at")):
						kinds[str(od.kind)] = true
					stack.append_array(od.values())
				elif o is Array:
					stack.append_array(o)
			for k in kinds:
				dir.call("_run_action", {"do": "spawn_enemy", "kind": k, "marker": str(ch.get("start", "hallway.spawn")), "tag": "budget", "count": 1})
			await dev.wait(3.0)
		dev.log_line("RETAIN ch%s in play: static %.1f MB  %s" % [c, mb.call(), objs.call()])
		_retain_sizes(dev)
	Game.go_to_menu()
	await dev.wait(4.0)
	var after: float = mb.call()
	dev.log_line("RETAIN back at the menu: static %.1f MB (+%.1f over the first menu)  %s" % [after, after - base, objs.call()])
	_retain_sizes(dev)
	# drop the session caches one at a time
	var steps := [
		["Sfx streams", func() -> void: Sfx._streams.clear()],
		["StoryVoice/StoryData", func() -> void: load("res://src/story/ui/voice.gd").call("clear_cache"); data.call("clear_cache")],
		["RigSkin", func() -> void: RigSkin.keep_cache = false; RigSkin.trim_unused(); RigSkin._cache.clear(); RigSkin._debris_mats.clear()],
		["WorldBatch mesh cache", func() -> void: WorldBatch.trim_mesh_cache(); WorldBatch._class_cache.clear()],
		["MeshGen", func() -> void: MeshGen._cache.clear()],
		["Mats", func() -> void: Mats._cache.clear()],
		["RoomMats", func() -> void: RoomMats._cache.clear()],
		["Fx/Particles/Debris/Corpse", func() -> void: Fx.clear_caches(); Debris.clear_caches(); Corpse.clear_caches()],
		["Scorch", func() -> void: Scorch._marks.clear()],
		["Lighting", func() -> void: Lighting.clear_caches()],
		["House nav cache", func() -> void: House._nav_cache.clear()],
		["Tap meshes", func() -> void: TapInteract._stream_meshes.clear()],
		["ShaderKeepAlive", func() -> void: ShaderKeepAlive._keep.clear()],
	]
	var prev := after
	for s in steps:
		(s[1] as Callable).call()
		await get_tree().process_frame
		await get_tree().process_frame
		var now: float = mb.call()
		dev.log_line("RETAIN drop %-28s -%.2f MB  (static %.1f)" % [s[0], prev - now, now])
		prev = now
	dev.log_line("RETAIN RESULT: chapter left +%.1f MB at the menu; with every cache dropped +%.1f MB (unexplained)  %s" % [after - base, prev - base, objs.call()])


func _retain_sizes(dev: Node) -> void:
	dev.log_line("  caches: Mats %d MeshGen %d Rig %d (refs %d) RoomMats %d Fx %d/%d/%d Debris %d/%d Corpse %d Sfx %d nav %d keep %d luts %d scorch %d WB class %d" % [
		Mats._cache.size(), MeshGen._cache.size(), RigSkin._cache.size(), RigSkin._refs.size(), RoomMats._cache.size(),
		Fx._burst_mats.size(), Fx._fx_mats.size(), Fx._spark_meshes.size(), Debris._chunk_mats.size(), Debris._charred.size(),
		Corpse._shapes.size(), Sfx._streams.size(), House._nav_cache.size(), ShaderKeepAlive._keep.size(), Lighting._luts.size(),
		Scorch._marks.size(), WorldBatch._class_cache.size()])


## Static memory of compiled scripts (shot.ps1 -Scenario script_mem -Headless -Extra "--dir=C:/...,--files=a+b"):
## each file compiled fresh (no cache) and kept; the static memory it added is logged.
func sc_script_mem(dev: Node) -> void:
	var dir := str(dev.args.get("dir", ""))
	var keep: Array = []
	await dev.wait(0.5)
	for f in str(dev.args.get("files", "")).split("+"):
		var p := dir.path_join(f)
		var before := Performance.get_monitor(Performance.MEMORY_STATIC)
		var s: Resource = ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE)
		keep.append(s)
		var d := (Performance.get_monitor(Performance.MEMORY_STATIC) - before) / 1024.0
		dev.log_line("SCRIPT MEM %s: %.0f KB%s" % [f, d, "" if s else " (failed to load)"])


## The story's "cold" beat in the apartment (shot.ps1 -Scenario house_cold [-Low]): the living room with its
## curtains shut and the lamp / TV off (ch.4, Lumen arrives), before and during StoryMood "cold"; then the
## hallway at night for comparison.
func sc_house_cold(dev: Node) -> void:
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0, "map": "apartment", "interactables": true, "house_start": "living_room", "time_of_day": "golden"})
	var me := m.local_participants()[0]
	var rc: RemoteController = dev.script_controller(me)
	me.trooper.invulnerable_time = 9999.0
	var h: House = m.house
	await dev.wait(3.0)
	Interact.set_state("living_room.curtains", {"open": false})
	Interact.set_state("living_room.light_switch", {"on": false})
	Interact.set_state("living_room.tv", {"on": false})
	var spot := h.marker("living_room.start")
	_teleport_to(me.trooper, spot.origin)
	rc.set_aim(spot.basis.get_euler().y + PI, -0.12)
	await dev.wait(3.0)
	await _house_shot(dev, "cold_0_dark_warm")
	StoryMood.apply(m, "cold", 0.5)
	await dev.wait(4.0)
	dev.log_line("COLD weight %.2f, ambient %s, sun %s" % [h.light.cold, h.light.env.ambient_light_color, h.light.sun.light_color])
	await _house_shot(dev, "cold_1_cold")
	rc.set_aim(spot.basis.get_euler().y, -0.12)
	await dev.wait(1.5)
	await _house_shot(dev, "cold_2_cold_other_way")
	StoryMood.apply(m, "normal", 0.5)
	await dev.wait(4.0)
	dev.log_line("COLD after normal: weight %.2f" % h.light.cold)
	await _house_shot(dev, "cold_3_back")
	h.set_time_of_day("night")
	var hs := h.marker("hallway.start")
	_teleport_to(me.trooper, hs.origin)
	rc.set_aim(hs.basis.get_euler().y + PI, -0.12)
	await dev.wait(5.0)
	await _house_shot(dev, "cold_4_hallway_night")


## Ch.4's dark beat in the real story (shot.ps1 -Scenario house_c4dark): the story starts at ch.4, the hero
## goes to the living room, then the chapter's own actions run (golden + curtains shut, then night, lamp and
## TV off, mood cold); the House light state is logged and filmed before / after.
func sc_house_c4dark(dev: Node) -> void:
	var state_cls: Variant = load("res://src/story/story_state.gd")
	var data: Variant = load("res://src/story/story_data.gd")
	var st: Object = state_cls.new()
	st.set("slot", 2)
	st.set("chapter", 4)
	var ch: Dictionary = data.call("chapter", 4)
	st.set("room", str(dev.args.get("from_room", "living_room")))
	st.set("marker", str(dev.args.get("from_room", "living_room")) + ".start")
	st.set("toys_unlocked", ["teddy", "racer", "monkey", "robot", "dino", "pirate", "doll", "plane", "tank", "ninja", "knight"])
	st.call("save")
	state_cls.call("set_current", null)
	load("res://src/story/story_launch.gd").call("start", 2, false)
	await dev.wait(0.5)
	while Game.match_node == null or not Game.match_node.is_node_ready() or Game.match_node.get("story") == null:
		await get_tree().process_frame
	var m: Match = Game.match_node
	var dir: Node = m.get("story")
	var t := 0.0
	while t < 8.0:
		await dev.wait(0.5)
		t += 0.5
		var dlg: Variant = dir.get("dialogue")
		if dlg and dlg.call("is_blocking"):
			dlg.call("dev_advance")
		var cs: Variant = dir.get("cutscene")
		if cs and int(cs.get("_i")) >= 0:
			cs.call("_end")
	var h: House = m.house
	var hero: Variant = m.local_participants()[0]
	dir.call("teleport_to", hero.pawn, "living_room.start")
	await dev.wait(4.0)
	var log_state := func(tag: String) -> void:
		var hl := h.light
		dev.log_line("C4DARK %s: view room %s, curtains %s, switch %s, lamp %s, time %s | sun_e %.2f amb %s x%.2f exp %.2f cold %.2f | cam %s" % [tag,
			h.room_of(h.view_position()), Interact.get_state("living_room.curtains"), Interact.get_state("living_room.light_switch"),
			Interact.get_state("living_room.lamp"), h.time_of_day("living_room"), hl.sun.light_energy, hl.env.ambient_light_color,
			hl.env.ambient_light_energy, hl.env.tonemap_exposure, hl.cold, h.view_position()])
	log_state.call("before")
	await _house_shot(dev, "c4dark_0_before")
	for a in [{"do": "time_of_day", "value": "golden", "room": "living_room"}, {"do": "set_state", "id": "living_room.curtains", "patch": {"open": false}}]:
		dir.call("_run_action", a)
	await dev.wait(2.0)
	log_state.call("golden+shut")
	await _house_shot(dev, "c4dark_1_golden_shut")
	var lr: Node3D = h.rooms_loaded.get("living_room")
	var cur: Node3D = lr.find_child("Curtains", true, false) as Node3D if lr else null
	if cur:
		var cl: Array = cur.get("cloths")
		dev.log_line("C4DARK curtains node %s, cloths %d, state %s, first cloth parent %s visible %s scale %s" % [cur.get_path(), cl.size(), cur.get("state"),
			(cl[0] as Node).get_parent().name if not cl.is_empty() else "-", (cl[0] as Node3D).is_visible_in_tree() if not cl.is_empty() else false,
			(cl[0] as Node3D).transform.basis.get_scale() if not cl.is_empty() else Vector3.ZERO])
		var f := ((cl[0] as Node3D).global_position + (cl[1] as Node3D).global_position) * 0.5 if cl.size() > 1 else cur.call("focus_global") as Vector3
		dev.camera_at(0, f + lr.global_basis.z * 70.0 + Vector3.UP * 10.0, f + Vector3.UP * 12.0)
		await dev.wait(1.0)
		await _house_shot(dev, "c4dark_1b_window")
		dev.camera_release(0)
	else:
		dev.log_line("C4DARK no Curtains node in the living room")
	for a in [{"do": "time_of_day", "value": "night", "room": "living_room"}, {"do": "set_state", "id": "living_room.lamp", "patch": {"on": false}},
			{"do": "set_state", "id": "living_room.tv", "patch": {"on": false}}, {"do": "mood", "mood": "cold"}]:
		dir.call("_run_action", a)
	if dev.args.has("switch_off"):
		dir.call("_run_action", {"do": "set_state", "id": "living_room.light_switch", "patch": {"on": false}})
	await dev.wait(2.0)
	log_state.call("night+cold")
	await _house_shot(dev, "c4dark_2_night_cold")
	var lr2: Node3D = h.rooms_loaded.get("living_room")
	var cur2: Node3D = lr2.find_child("Curtains", true, false) as Node3D if lr2 else null
	if cur2:
		var cl2: Array = cur2.get("cloths")
		var f2 := ((cl2[0] as Node3D).global_position + (cl2[1] as Node3D).global_position) * 0.5
		dev.camera_at(0, f2 + lr2.global_basis.z * 90.0 + Vector3.UP * 10.0, f2 + Vector3.UP * 12.0)
		await dev.wait(1.0)
		await _house_shot(dev, "c4dark_3_room_night")
		var probes := lr2.find_children("*", "ReflectionProbe", true, false)
		var lights: Array = []
		for l in lr2.find_children("*", "Light3D", true, false):
			if (l as Light3D).is_visible_in_tree() and (l as Light3D).light_energy > 0.01:
				lights.append("%s %.2f %s" % [l.name, (l as Light3D).light_energy, (l as Light3D).light_color.to_html(false)])
		dev.log_line("C4DARK room lights on: %s | probes %s | sdfgi %s x%.2f ssil x%.2f" % [lights, probes.map(func(p: Node) -> String: return "%s vis %s" % [p.name, (p as Node3D).is_visible_in_tree()]),
			h.light.env.sdfgi_enabled, h.light.env.sdfgi_energy, h.light.env.ssil_intensity])
		dev.camera_release(0)
